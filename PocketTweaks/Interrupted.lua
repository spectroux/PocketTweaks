-- "Interrupted" when your kick stops a cast.
--
-- Above the middle of the screen for a second and a half: the spell's icon, "Interrupted: Frostbolt", and under it, smaller,
-- whose cast it was. The game says who
-- stopped a cast. In a dungeon that name can be one an addon may not read, so there your own kick is looked at
-- instead: a cast stopped within 0.4 seconds of it is taken as yours. Now and then that could be somebody else's.
--
--     /pt interrupted             the state
--     /pt interrupted name off    the word alone, without the spell (on brings it back)
--     /pt interrupted icon off    without the icon
--     /pt interrupted target off  without whose cast it was
--     /pt interrupted hold 2      seconds it stays (0.5 to 5)
--     /pt interrupted size 20     10 to 40
--     /pt interrupted move        drag it; the same again locks it. reset: back above the middle
--     /pt interrupted test        a sample

local _, ns = ...
local M = ns.Module("interrupted", "Says \"Interrupted\" when your kick stops a cast")

local AT, HOLD, SIZE, WINDOW, SAME = { "CENTER", 0, 180 }, 1.5, 18, 0.4, 0.3
local KICKS = {}
for _, id in ipairs({
    2139,                                                -- Counterspell
    19244, 19647,                                        -- Spell Lock
    1766, 1767, 1768, 1769,                              -- Kick
    6552, 6554, 72, 1671, 1672,                          -- Pummel, Shield Bash
    8042, 8044, 8045, 8046, 10412, 10413, 10414,         -- Earth Shock
    15487,                                               -- Silence
    16979,                                               -- Feral Charge
}) do KICKS[id] = true end

local ui, state = {}, { shown = 0 }
local kickAt, waiting, lastAt, moving, token

local function Hold()
    local n = tonumber(M.db.hold)
    return n and n >= 0.5 and n <= 5 and n or HOLD
end

local function Size()
    local n = tonumber(M.db.size)
    return n and n >= 10 and n <= 40 and n or SIZE
end

local function Place()
    if not ui.frame then return end
    local at = type(M.db.at) == "table" and M.db.at or AT
    ui.frame:ClearAllPoints()
    ui.frame:SetPoint(at[1] or AT[1], UIParent, at[1] or AT[1], tonumber(at[2]) or AT[2], tonumber(at[3]) or AT[3])
    ns.Stack("over", ui.frame, function() return not moving and type(M.db.at) ~= "table" and AT[3] or nil end)
    local size = Size()
    ui.words:SetFont(STANDARD_TEXT_FONT, size, "OUTLINE")
    ui.whose:SetFont(STANDARD_TEXT_FONT, math.max(10, math.floor(size * 0.72 + 0.5)), "OUTLINE")
    ui.whose:ClearAllPoints()
    ui.whose:SetPoint("TOP", ui.frame, "CENTER", 0, 4 - size / 2)
    ui.icon:SetSize(size + 4, size + 4)
end

local function Build()
    if ui.frame then return end
    local f = CreateFrame("Frame", "PocketTweaksInterrupted", UIParent)
    f:SetSize(320, 26)
    f:SetFrameStrata("HIGH")
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(false)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) if moving then self:StartMoving() end end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, _, x, y = self:GetPoint(1)
        if point then M.db.at = { point, math.floor((tonumber(x) or 0) + 0.5), math.floor((tonumber(y) or 0) + 0.5) } end
        Place()
    end)
    ui.frame = f
    ui.words = f:CreateFontString(nil, "OVERLAY")
    ui.whose = f:CreateFontString(nil, "OVERLAY")
    ui.icon = f:CreateTexture(nil, "ARTWORK")
    ui.icon:SetPoint("RIGHT", ui.words, "LEFT", -5, 0)
    ui.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    ui.edge = f:CreateTexture(nil, "BACKGROUND")
    ui.edge:SetPoint("TOPLEFT", ui.icon, "TOPLEFT", -1, 1)
    ui.edge:SetPoint("BOTTOMRIGHT", ui.icon, "BOTTOMRIGHT", 1, -1)
    ui.edge:SetColorTexture(0, 0, 0, 1)
    Place()
    ui.words:SetTextColor(0.6, 0.8, 1)
    ui.whose:SetTextColor(0.9, 0.9, 0.9)
    f:Hide()
end

-- The spell's name may be one an addon cannot read. It is only handed on to be drawn.
local function Words(spell)
    if M.db.name ~= false and type(spell) ~= "nil" then
        local get = C_Spell and C_Spell.GetSpellName
        local ok, name = pcall(function() return get(spell) end)
        if ok and type(name) ~= "nil" and pcall(ui.words.SetFormattedText, ui.words, "Interrupted: %s", name) then return end
    end
    ui.words:SetText("Interrupted")
end

-- The picture and the mob's name can be hidden too, and are only handed on. Either one missing just leaves its place empty.
local function Extras(spell, whose)
    local get, drawn = C_Spell and C_Spell.GetSpellTexture, false
    if M.db.icon ~= false and get and type(spell) ~= "nil" then
        local ok, art = pcall(function() return (get(spell)) end)
        drawn = ok and type(art) ~= "nil" and pcall(ui.icon.SetTexture, ui.icon, art)
    end
    ui.icon:SetShown(drawn)
    ui.edge:SetShown(drawn)
    ui.words:ClearAllPoints()
    ui.words:SetPoint("CENTER", ui.frame, "CENTER", drawn and (Size() + 9) / 2 or 0, 6)
    if M.db.target == false or type(whose) == "nil" or not pcall(ui.whose.SetText, ui.whose, whose) then ui.whose:SetText("") end
end

local function NameOf(unit)
    local ok, name = pcall(UnitName, unit)
    if ok then return name end
end

local function Show(spell, whose)
    local now = GetTime()
    if lastAt and now - lastAt < SAME then return end    -- the same cast, told once for each frame that shows the mob
    lastAt, kickAt, waiting = now, nil, nil
    state.shown = state.shown + 1
    Build()
    Words(spell)
    Extras(spell, whose)
    ui.frame:Show()
    local mine = {}
    token = mine
    C_Timer.After(Hold(), function() if token == mine and not moving then ui.frame:Hide() end end)
end

-- true: you or your pet. false: somebody else, or nobody. nil: the game will not say.
local function Yours(by)
    if not ns.plain(by) then return nil end
    if by == nil or by == "" then return false end
    for _, unit in ipairs({ "player", "pet" }) do
        local ok, guid = pcall(UnitGUID, unit)
        if ok and ns.plain(guid) and guid == by then return true end
    end
    return false
end

local function Friend(unit)
    local ok, foe = pcall(UnitCanAttack, "player", unit)
    return ok and ns.plain(foe) and foe == false
end

local function Stopped(event, unit, spell, by)
    local nobody = ns.plain(by) and (by == nil or by == "")
    if nobody and event == "UNIT_SPELLCAST_CHANNEL_STOP" then return end      -- a channel that ran out
    local yours = Yours(by)
    if yours then return Show(spell, NameOf(unit)) end
    if (yours == false and not nobody) or Friend(unit) then return end
    local now = GetTime()
    if kickAt and now - kickAt <= WINDOW then return Show(spell, NameOf(unit)) end
    waiting = { at = now, spell = spell, whose = NameOf(unit) }                -- your kick may be told a moment after the cast it stopped
end

local function Kicked(spell)
    if not ns.plain(spell) or not KICKS[spell] then return end
    local now = GetTime()
    if waiting and now - waiting.at <= WINDOW then return Show(waiting.spell, waiting.whose) end
    if lastAt and now - lastAt <= WINDOW then return end                       -- this kick has had its message
    kickAt = now
end

function M:Init()
    local own, casts = CreateFrame("Frame"), CreateFrame("Frame")
    own:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "pet")
    own:SetScript("OnEvent", function(_, _, _, _, spell) if M.on then Kicked(spell) end end)
    casts:RegisterEvent("UNIT_SPELLCAST_INTERRUPTED")
    casts:RegisterEvent("UNIT_SPELLCAST_CHANNEL_STOP")
    casts:SetScript("OnEvent", function(_, event, unit, _, spell, by) if M.on then Stopped(event, unit, spell, by) end end)
end

function M:Toggled()
    kickAt, waiting = nil, nil
    if not M.on then
        moving = false
        if ui.frame then ui.frame:EnableMouse(false); ui.frame:Hide() end
    end
end

function M:Status()
    if not M.on then return nil end
    return state.shown == 1 and "1 shown this session" or (state.shown .. " shown this session")
end

local function Sample()
    lastAt = nil
    Show(116, "Whoever you stopped")
    state.shown = state.shown - 1
end

local function Move()
    moving = not moving
    Build()
    ui.words:SetText("Interrupted")
    Extras()
    ui.frame:EnableMouse(moving)
    ui.frame:SetShown(moving)
end

function M:Command(rest)
    local word, more = (rest or ""):lower():match("^(%S*)%s*(.-)%s*$")
    local n = tonumber(more)
    if word == "test" then return Sample() end
    if (word == "name" or word == "icon" or word == "target") and (more == "on" or more == "off") then
        if more == "on" then M.db[word] = nil else M.db[word] = false end
    elseif word == "hold" and n then
        if n >= 0.5 and n <= 5 then M.db.hold = n ~= HOLD and n or nil else ns.say("interrupted: between 0.5 and 5 seconds.") end
    elseif word == "size" and n then
        if n >= 10 and n <= 40 then M.db.size = n ~= SIZE and math.floor(n) or nil; Place() else ns.say("interrupted: between 10 and 40.") end
    elseif word == "move" then
        Move()
        ns.say("interrupted: " .. (moving and "drag it where you want it, then /pt interrupted move again to lock it." or "locked there."))
        return
    elseif word == "reset" then
        M.db.at = nil
        Place()
    end
    ns.say("interrupted: " .. (M.on and "on, " .. M:Status() or "off") .. ". name | icon | target on or off, hold 1.5, size 18, move, reset, test")
end

M._test = { State = function() return state end, Frame = function() return ui end }
M.name = "Interrupted message"
M.group = "combat"
M.desc = "One line above the middle of the screen when you or your pet stop a cast, with the spell's icon and name, and whose cast it was under it. In dungeons the game can hide who did it, so a cast that stops as you kick is taken as yours."
M.options = {
    { type = "toggle", label = "Name the spell that was stopped", get = function() return M.db.name ~= false end,
      set = function(on) if on then M.db.name = nil else M.db.name = false end end },
    { type = "toggle", label = "Show the spell's icon", get = function() return M.db.icon ~= false end,
      set = function(on) if on then M.db.icon = nil else M.db.icon = false end end },
    { type = "toggle", label = "Show whose cast it was", get = function() return M.db.target ~= false end,
      set = function(on) if on then M.db.target = nil else M.db.target = false end end },
    { type = "number", label = "Seconds it stays", get = Hold,
      set = function(n) n = tonumber(n); if n and n >= 0.5 and n <= 5 then M.db.hold = n ~= HOLD and n or nil end end },
    { type = "number", label = "Text size", get = Size,
      set = function(n) n = tonumber(n); if n and n >= 10 and n <= 40 then M.db.size = n ~= SIZE and math.floor(n) or nil; Place() end end },
    { type = "button", label = "Show a sample", func = Sample },
    { type = "button", label = "Back above the middle of the screen", func = function() M.db.at = nil; Place() end },
    { type = "note", label = "/pt interrupted move lets you drag it; the same again locks it." },
}
