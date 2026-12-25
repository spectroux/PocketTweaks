-- Durability figure: the game's own figure of a character with the worn pieces in orange and red, in place of
-- a line of text pulsing across the middle of the screen.
--
-- The game's own armoured figure (Blizzard_DurabilityFrame) only comes once the game calls a piece nearly worn
-- out, far later than EllesmereUI's line of text (under 40% unless moved). So this draws the same figure, from
-- the game's own picture of it, as soon as the most worn piece is under a line of your choosing: each piece in
-- yellow under 40%, orange under 20% and red once broken, the rest of the figure faint, and the lowest
-- percentage under its feet.
--
-- Where it shows. Out in the open one quiet line of words, "Low durability: 35%", in the colour of the most worn
-- piece; in a rest area (a city or an inn, where it can be acted on) the figure itself, in the same place, half
-- as big again. Both sit above the middle of the screen unless dragged, and neither shows in a fight.
--
-- While it is at work EllesmereUI's text is switched off (its own Low Durability Warning setting, put back as
-- it was when this is switched off) and the game's own figure is kept out of sight, so there is one warning
-- and not three.
--
--     /pt durability               the state
--     /pt durability warn 40       show from under this share of the most worn piece (5 to 100)
--     /pt durability low 20        orange from under this share (1 to 99, under the first)
--     /pt durability figure rest   where the figure shows: rest (rest areas, the usual), always, never
--     /pt durability words off     no line of words where the figure is not shown (on brings it back)
--     /pt durability number off    no percentage under the figure (on brings it back)
--     /pt durability size 150      50 to 200 percent
--     /pt durability move          drag it; the same again locks it. reset: back above the middle
--     /pt durability combat show   shown in a fight too (hide: the usual)
--     /pt durability text keep     leave EllesmereUI's line of text alone (hide: the usual)
--     /pt durability game show     leave the game's own figure alone (hide: the usual)
--     /pt durability test          a sample of the figure for eight seconds (test words: of the line)

local _, ns = ...
local M = ns.Module("durability", "A quiet line for worn gear out in the open and the classic armoured figure in rest areas")

local ART = "Interface\\Durability\\UI-Durability-Icons"
local WARN, LOW, SIZE, TEST_FOR = 40, 20, 150, 8
local AT = { "CENTER", 0, 290 }                      -- above the middle, clear of the portal timer
local TINT = { yellow = { 1, 0.82, 0.18 }, orange = { 1, 0.5, 0.1 }, red = { 0.93, 0.07, 0.07 } }
local SAMPLE = { head = 0.35, chest = 0.12, legs = 0, weapon = 0.3 }
-- key, inventory slot, width, height, the piece's share of the picture, its label
local PARTS = {
    { "head", 1, 18, 22, 0, 0.140625, 0, 0.171875, "Head" },
    { "shoulders", 3, 48, 22, 0.140625, 0.515625, 0, 0.171875, "Shoulders" },
    { "chest", 5, 20, 22, 0.515625, 0.6640625, 0, 0.171875, "Chest" },
    { "wrists", 9, 44, 22, 0.6640625, 1, 0, 0.171875, "Wrists" },
    { "hands", 10, 42, 18, 0, 0.328125, 0.171875, 0.3046875, "Hands" },
    { "waist", 6, 16, 5, 0.328125, 0.46875, 0.171875, 0.203125, "Waist" },
    { "legs", 7, 29, 20, 0.46875, 0.6875, 0.171875, 0.3203125, "Legs" },
    { "feet", 8, 41, 32, 0.6875, 1, 0.171875, 0.4140625, "Feet" },
    { "weapon", 16, 20, 45, 0, 0.140625, 0.3203125, 0.6640625, "Main hand", side = true },
    { "offhand", 17, 25, 31, 0.1875, 0.375, 0.3203125, 0.5546875, "Off hand", side = true },
    { "ranged", 18, 28, 38, 0.1875, 0.3984375, 0.5546875, 0.84375, "Ranged", side = true },
}
local ui = {}                                         -- frame, parts by key, number, words
local state = { shown = false }                       -- what is drawn, for the command and the tests
local moving, testing, pending = false, nil, false

local function Warn()
    local n = tonumber(M.db.warn)
    return n and n >= 5 and n <= 100 and n or WARN
end

local function Low()
    local n = tonumber(M.db.low)
    n = n and n >= 1 and n <= 99 and n or LOW
    return math.min(n, Warn() - 1)
end

local function Size()
    local n = tonumber(M.db.size)
    return n and n >= 50 and n <= 200 and n or SIZE
end

-- where the figure shows: "rest" (rest areas), "always" or "never"
local function Figure()
    local w = M.db.figure
    return (w == "always" or w == "never") and w or "rest"
end

local function Resting()
    if type(IsResting) ~= "function" then return false end
    local ok, r = pcall(IsResting)
    return ok and ns.plain(r) and r and true or false
end

-- A thrown weapon's durability counts its throws on Forever, so it is no sign of wear (EllesmereUI leaves it out too).
local function Thrown()
    local ok, id = pcall(GetInventoryItemID, "player", 18)
    if not ok or type(id) ~= "number" or not (C_Item and C_Item.GetItemInfoInstant) then return false end
    local got, _, _, _, _, _, class, sub = pcall(C_Item.GetItemInfoInstant, id)
    return got and class == 2 and sub == 16
end

-- what a slot has left, 0 to 1, or nil where there is nothing to wear out or the game will not say
local function Left(slot)
    local ok, cur, most = pcall(GetInventoryItemDurability, slot)
    if not ok or type(cur) ~= "number" or type(most) ~= "number" or not ns.plain(cur) or not ns.plain(most) or most <= 0 then return nil end
    if slot == 18 and Thrown() then return nil end
    return cur / most
end

local function TintOf(left)
    if not left then return nil end
    if left <= 0 then return "red" end
    local pct = left * 100
    if pct < Low() then return "orange" end
    if pct < Warn() then return "yellow" end
end

local function Place()
    local f = ui.frame
    if not f then return end
    local at = type(M.db.at) == "table" and M.db.at or AT
    f:ClearAllPoints()
    f:SetPoint(at[1] or AT[1], UIParent, at[1] or AT[1], tonumber(at[2]) or AT[2], tonumber(at[3]) or AT[3])
    f:SetScale(Size() / 100)
end

local function Build()
    if ui.frame then return end
    local f = CreateFrame("Frame", "PocketTweaksDurability", UIParent)
    f:SetSize(96, 92)
    f:SetFrameStrata("LOW")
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
    ui.frame, ui.parts = f, {}
    for _, p in ipairs(PARTS) do
        local t = f:CreateTexture(nil, "ARTWORK")
        t:SetTexture(ART)
        t:SetSize(p[3], p[4])
        t:SetTexCoord(p[5], p[6], p[7], p[8])
        ui.parts[p[1]] = t
    end
    -- laid out as the game's own figure is, the body down the middle of the frame
    local P = ui.parts
    P.head:SetPoint("TOP", f, "TOP", 0, 0)
    P.shoulders:SetPoint("TOP", P.head, "BOTTOM", 0, 16)
    P.chest:SetPoint("TOP", P.shoulders, "TOP", 0, -7)
    P.wrists:SetPoint("TOP", P.shoulders, "BOTTOM", 0, 7)
    P.hands:SetPoint("TOP", P.wrists, "BOTTOM", 0, 15)
    P.waist:SetPoint("TOP", P.chest, "BOTTOM", 0, 6)
    P.legs:SetPoint("TOP", P.waist, "BOTTOM", 0, 2)
    P.feet:SetPoint("TOP", P.legs, "BOTTOM", 0, 8)
    P.weapon:SetPoint("RIGHT", P.wrists, "LEFT", 0, -6)
    P.offhand:SetPoint("LEFT", P.wrists, "RIGHT", 0, 10)
    P.ranged:SetPoint("TOP", P.offhand, "BOTTOM", 0, 5)
    ui.number = f:CreateFontString(nil, "OVERLAY")
    ui.number:SetFont(STANDARD_TEXT_FONT, 13, "OUTLINE")
    ui.number:SetPoint("BOTTOM", f, "BOTTOM", 0, 0)
    ui.words = f:CreateFontString(nil, "OVERLAY")
    ui.words:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
    ui.words:SetPoint("CENTER", f, "CENTER", 0, 0)
    Place()
    f:Hide()
end

-- The game's own figure, out of sight while this one does its job.
local function Theirs()
    local f = _G.DurabilityFrame
    if type(f) ~= "table" or type(f.SetAlpha) ~= "function" then return end
    local hide = M.on and M.db.game ~= "show"
    if hide then
        if not ui.gameHidden then ui.gameHidden = true; pcall(f.SetAlpha, f, 0) end
    elseif ui.gameHidden then
        ui.gameHidden = nil
        pcall(f.SetAlpha, f, 1)
    end
end

-- EllesmereUI's line of text: off while this is at work, by its own setting, and back as it was afterwards.
local function Text()
    local E = _G.EllesmereUI
    if type(E) ~= "table" or type(E.QoLExtrasGet) ~= "function" or type(E.QoLExtrasSet) ~= "function" then return nil end
    local ok, cur = pcall(E.QoLExtrasGet, "repairWarning")
    if not ok then return nil end
    local theirsOn, wantOff = cur ~= false, M.on and M.db.text ~= "keep"
    local function Sync()
        if type(E._syncDurWarnEvents) == "function" then pcall(E._syncDurWarnEvents) end
        if type(E._durWarnHidePreview) == "function" and wantOff then pcall(E._durWarnHidePreview) end
    end
    if wantOff and theirsOn then
        if pcall(E.QoLExtrasSet, "repairWarning", false) then M.db.textWas = true; Sync() end
    elseif not wantOff and M.db.textWas then
        M.db.textWas = nil
        if not theirsOn and pcall(E.QoLExtrasSet, "repairWarning", true) then Sync() end
    end
    return wantOff
end

local function Draw()
    pending = false
    local left, tints, worst, worstKey = {}, {}, nil, nil
    if testing then
        for k, v in pairs(SAMPLE) do left[k] = v end
    elseif M.on then
        for _, p in ipairs(PARTS) do left[p[1]] = Left(p[2]) end
    end
    for _, p in ipairs(PARTS) do
        local d = left[p[1]]
        tints[p[1]] = TintOf(d)
        if d and (not worst or d < worst) then worst, worstKey = d, p[1] end
    end
    -- the figure or the words: a sample or a drag shows what was asked for, else it goes by where you are
    local mode
    if testing then
        mode = testing.words and "words" or "figure"
    elseif moving then
        mode = "figure"
    elseif M.on and worst and worst * 100 < Warn() and not (M.db.combat ~= "show" and InCombatLockdown and InCombatLockdown()) then
        local where = Figure()
        if where == "always" or (where == "rest" and Resting()) then mode = "figure"
        elseif M.db.words ~= false then mode = "words" end
    end
    state.shown, state.mode, state.left, state.tints = mode and true or false, mode, left, tints
    state.low = worst and math.floor(worst * 100) or nil
    state.worst = worstKey
    state.text, state.words = nil, nil
    if not mode then
        if ui.frame then ui.frame:Hide() end
        return
    end
    Build()
    local c = TINT[tints[worstKey or ""] or ""] or { 1, 1, 1 }
    for _, p in ipairs(PARTS) do
        local t, tint = ui.parts[p[1]], TINT[tints[p[1]] or ""]
        if mode == "words" then
            t:Hide()
        elseif tint then
            t:SetVertexColor(tint[1], tint[2], tint[3], 1)
            t:Show()
        elseif p.side then
            t:Hide()                                  -- a sound weapon is not drawn, as on the game's figure
        else
            t:SetVertexColor(1, 1, 1, 0.5)
            t:Show()
        end
    end
    if mode == "words" then
        state.words = state.low and ("Low durability: %d%%"):format(state.low) or "Low durability"
        ui.words:SetText(state.words)
        ui.words:SetTextColor(c[1], c[2], c[3])
        ui.words:Show()
        ui.number:Hide()
    else
        state.text = M.db.number ~= false and state.low and (state.low .. "%") or nil
        ui.number:SetText(state.text or "")
        ui.number:SetTextColor(c[1], c[2], c[3])
        ui.number:Show()
        ui.words:Hide()
    end
    ui.frame:EnableMouse(moving and true or false)    -- in the middle of the screen it must never take the mouse
    ui.frame:Show()
end

local function Soon()
    if pending then return end
    pending = true
    C_Timer.After(0.1, Draw)
end

local function Sample(words)
    local token = { words = words and true or false }
    testing = token
    Draw()
    C_Timer.After(TEST_FOR, function() if testing == token then testing = nil; Draw() end end)
end

function M:Init()
    local ev = CreateFrame("Frame")
    for _, name in ipairs({ "PLAYER_ENTERING_WORLD", "UPDATE_INVENTORY_DURABILITY", "UPDATE_INVENTORY_ALERTS", "PLAYER_EQUIPMENT_CHANGED",
                            "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_UPDATE_RESTING", "ZONE_CHANGED_NEW_AREA" }) do
        pcall(ev.RegisterEvent, ev, name)
    end
    ev:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_ENTERING_WORLD" then
            C_Timer.After(2, function() Text(); Theirs() end)      -- EllesmereUI's settings go by its profile, which is ready by then
        end
        Soon()
    end)
end

function M:Toggled()
    if not M.on then moving, testing = false, nil end
    Text(); Theirs(); Draw()
end

function M:Status()
    if not M.on then return nil end
    if state.shown and state.low and not testing and not moving then
        local name
        for _, p in ipairs(PARTS) do if p[1] == state.worst then name = p[9] end end
        return ("showing the %s: the most worn piece is at %d%% (%s)"):format(state.mode == "words" and "words" or "figure", state.low, name or "?")
    end
    if state.low and state.low < Warn() then return ("the most worn piece is at %d%%, and nothing shows just now"):format(state.low) end
    if state.low then return ("nothing worn is under %d%% (the most worn piece is at %d%%)"):format(Warn(), state.low) end
    return ("nothing worn is under %d%%"):format(Warn())
end

function M:Command(rest)
    rest = rest or ""
    local word, more = rest:match("^(%S*)%s*(.-)%s*$")
    word, more = word:lower(), more:lower()
    local n = tonumber(more)
    if word == "warn" and n then
        if n >= 5 and n <= 100 then M.db.warn = n ~= WARN and math.floor(n) or nil else ns.say("durability: between 5 and 100.") end
    elseif word == "low" and n then
        if n >= 1 and n <= 99 then M.db.low = n ~= LOW and math.floor(n) or nil else ns.say("durability: between 1 and 99.") end
    elseif word == "size" and n then
        if n >= 50 and n <= 200 then M.db.size = n ~= SIZE and math.floor(n) or nil; Place() else ns.say("durability: between 50 and 200.") end
    elseif word == "figure" and (more == "rest" or more == "always" or more == "never") then
        M.db.figure = more ~= "rest" and more or nil
    elseif word == "words" and (more == "on" or more == "off") then
        if more == "on" then M.db.words = nil else M.db.words = false end
    elseif word == "number" and (more == "on" or more == "off") then
        if more == "on" then M.db.number = nil else M.db.number = false end
    elseif word == "combat" and (more == "hide" or more == "show") then
        M.db.combat = more == "show" and "show" or nil
    elseif word == "text" and (more == "keep" or more == "hide") then
        M.db.text = more == "keep" and "keep" or nil
        Text()
    elseif word == "game" and (more == "show" or more == "hide") then
        M.db.game = more == "show" and "show" or nil
        Theirs()
    elseif word == "move" then
        moving = not moving
        ns.say("durability: " .. (moving and "drag the figure where you want it, then /pt durability move again to lock it. The words sit in the same place." or "locked there."))
    elseif word == "reset" then
        M.db.at, moving = nil, false
        Place()
    elseif word == "test" then
        Sample(more == "words")
        return
    end
    Draw()
    local where = Figure()
    ns.say("durability: " .. (M.on and "on" or "off") .. (M.on and (", " .. M:Status()) or "") .. ".")
    print(("  the figure shows %s; the words elsewhere are %s; yellow under %d%%, orange under %d%%, red once broken; %s; in a fight it is %s"):format(
        where == "rest" and "in rest areas" or (where == "always" and "everywhere" or "nowhere"), M.db.words ~= false and "on" or "off", Warn(), Low(),
        type(M.db.at) == "table" and "where you dragged it" or "above the middle of the screen", M.db.combat == "show" and "shown" or "out of sight"))
    if type(_G.EllesmereUI) == "table" then
        print(("  EllesmereUI's text is %s"):format(M.db.text == "keep" and "left alone" or "switched off while this is on"))
    end
    print(("  the game's own figure is %s"):format(M.db.game == "show" and "left alone" or "out of sight"))
    print("  /pt durability figure rest | always | never | words on | off | warn 40 | low 20 | number on | off | size 150 | move | reset | combat hide | show | text keep | hide | game show | hide | test | test words")
end

M._test = { State = function() return state end, Text = Text, PARTS = PARTS }
M.name = "Durability figure"
M.group = "world"
M.desc = "Once the most worn piece of your gear is under 40%: out in the open a quiet line of words above the middle of the screen, and in a rest area (a city or an inn) the game's armoured figure in its place, each piece yellow, then orange under 20%, then red once broken, with the lowest percentage under its feet. Neither shows in a fight. While it is on, the game's own figure is kept out of sight, and EllesmereUI's Low Durability text is switched off where you have EllesmereUI, so you get one warning."
local ALL = {
    { type = "toggle", label = "The figure everywhere, not only in rest areas", get = function() return Figure() == "always" end,
      set = function(on) M.db.figure = on and "always" or nil; Draw() end },
    { type = "toggle", label = "A line of words where the figure is not shown", get = function() return M.db.words ~= false end,
      set = function(on) if on then M.db.words = nil else M.db.words = false end; Draw() end },
    { type = "number", label = "Show from under (percent)", tip = "The most worn piece decides.",
      get = Warn, set = function(n) n = tonumber(n); if n and n >= 5 and n <= 100 then M.db.warn = n ~= WARN and math.floor(n) or nil; Draw() end end },
    { type = "number", label = "Orange from under (percent)", get = Low,
      set = function(n) n = tonumber(n); if n and n >= 1 and n <= 99 then M.db.low = n ~= LOW and math.floor(n) or nil; Draw() end end },
    { type = "toggle", label = "The lowest percentage under the figure", get = function() return M.db.number ~= false end,
      set = function(on) if on then M.db.number = nil else M.db.number = false end; Draw() end },
    { type = "toggle", label = "Shown in a fight too", get = function() return M.db.combat == "show" end,
      set = function(on) M.db.combat = on and "show" or nil; Draw() end },
    { type = "toggle", label = "Switch EllesmereUI's Low Durability text off", theirs = true, tip = "Its own setting, put back as it was when this tweak is switched off.",
      get = function() return M.db.text ~= "keep" end, set = function(on) M.db.text = (not on) and "keep" or nil; Text() end },
    { type = "toggle", label = "Keep the game's own figure out of sight", get = function() return M.db.game ~= "show" end,
      set = function(on) M.db.game = (not on) and "show" or nil; Theirs() end },
    { type = "number", label = "Size (percent)", get = Size,
      set = function(n) n = tonumber(n); if n and n >= 50 and n <= 200 then M.db.size = n ~= SIZE and math.floor(n) or nil; Place() end end },
    { type = "button", label = "Show the figure for eight seconds", func = function() Sample(false) end },
    { type = "button", label = "Show the words for eight seconds", func = function() Sample(true) end },
    { type = "button", label = "Back above the middle of the screen", func = function() M.db.at, moving = nil, false; Place(); Draw() end },
    { type = "note", label = "/pt durability move lets you drag the figure; the same again locks it. The words sit in the same place." },
}

-- The page: the switch for EllesmereUI's text is offered only where EllesmereUI is there to take it.
function M:BuildOptions()
    local E = _G.EllesmereUI
    local has = type(E) == "table" and type(E.QoLExtrasGet) == "function" and type(E.QoLExtrasSet) == "function"
    local o = {}
    for _, row in ipairs(ALL) do
        if has or not row.theirs then o[#o + 1] = row end
    end
    M.options = o
end
M:BuildOptions()
