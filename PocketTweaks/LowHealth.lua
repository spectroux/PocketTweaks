-- A low health warning: words in the middle of the screen while your health is low.
--
-- "LOW HEALTH" in red above the middle of the screen while you are under 35%. On Forever your own health is hidden
-- from addons, in a fight and out of one, so nothing here knows the number. The game is handed the line to watch and
-- sets how solid the words are by itself: there under it, gone over it, gone when you are dead. A sound would need
-- the answer, so there is none.
--
-- A suggestion of something defensive to use: beside the words, the icon of one thing
-- you can use now: a Healthstone, else your best healing potion, else a defensive spell of your class. It is only a
-- picture, since an addon may not use anything for you in a fight. The icon shows and goes with the words. Where the game
-- hides a cooldown, the time since you last used it stands in.
--
--     /pt lowhealth               the state
--     /pt lowhealth 35            show under this percentage (5 to 90)
--     /pt lowhealth combat on     in a fight only (off: the usual)
--     /pt lowhealth suggest off   the words alone, without the icon (on brings it back)
--     /pt lowhealth size 22       10 to 50
--     /pt lowhealth move          drag it; the same again locks it. reset: back above the middle
--     /pt lowhealth test          a sample for five seconds

local _, ns = ...
local M = ns.Module("lowhealth", "A warning in red when your health is low")

local AT, UNDER, SIZE, TEST_FOR = { "CENTER", 0, 150 }, 35, 22, 5
local ui, moving, testing, fighting = {}, false, nil, false
local curve, curveAt, working

-- What to suggest, first to last. Items: best first, { id, level }. Spells: { name, seconds of cooldown, ranks best first }.
local STONES = { 9421, 19013, 19012, 5510, 19011, 19010, 5509, 19009, 19008, 5511, 19007, 19006, 5512, 19005, 19004 }
-- Forever's own Discolored Healing Potions come after every plain one: they take back most of the heal afterwards.
-- Where no level is given here the game is asked for the item's own.
local POTIONS = { { 18253, 50 }, { 13446, 45 }, { 18839, 35 }, { 3928, 35 }, { 1710, 21 }, { 929, 12 }, { 858, 3 }, { 118, 1 },
                  { 241650, 60 }, { 247242 }, { 247241 }, { 247240 }, { 247239 }, { 4596, 5 } }
local SPELLS = {
    MAGE = { { "Ice Barrier", 30, 13033, 13032, 13031, 11426 }, { "Ice Block", 300, 11958, 45438 } },
    WARLOCK = { { "Death Coil", 120, 17926, 17925, 6789 } },
    PRIEST = { { "Desperate Prayer", 600, 19243, 19242, 19241, 19240, 19238, 19236, 13908 } },
    PALADIN = { { "Divine Shield", 300, 1020, 642 }, { "Lay on Hands", 3600, 10310, 2800, 633 } },
    WARRIOR = { { "Last Stand", 600, 12975 }, { "Shield Wall", 1800, 871 } },
    ROGUE = { { "Evasion", 300, 5277 }, { "Vanish", 300, 1857, 1856 } },
    HUNTER = { { "Deterrence", 300, 19263 }, { "Feign Death", 30, 5384 } },
    DRUID = { { "Barkskin", 60, 22812 } },
}
local ITEM_WAIT, GCD, LOOK = 120, 1.5, 0.5
local used, lookedAt, pick = {}, nil, nil

local function Num(v) return ns.plain(v) and type(v) == "number" end

local function Held(id)
    local ok, n = pcall((C_Item and C_Item.GetItemCount) or GetItemCount, id)
    return ok and Num(n) and n > 0
end

-- Over, still running, or (hidden) judged by when it was last used.
local function Ready(start, length, key, wait)
    if Num(start) and Num(length) then return length <= GCD or start + length <= GetTime() end
    return not used[key] or GetTime() - used[key] >= wait
end

local function ItemReady(id)
    local get = (C_Container and C_Container.GetItemCooldown) or (C_Item and C_Item.GetItemCooldown) or GetItemCooldown
    local ok, start, length = pcall(get or function() end, id)
    if not ok then start, length = nil, nil end
    return Ready(start, length, id, ITEM_WAIT)
end

local function SpellReady(id, wait)
    local ok, cd = pcall((C_Spell and C_Spell.GetSpellCooldown) or function() end, id)
    local seen = ok and ns.plain(cd) and type(cd) == "table"
    return Ready(seen and cd.startTime or nil, seen and cd.duration or nil, id, wait)
end

local function Art(get, id)
    local ok, art = pcall(get or function() end, id)
    return ok and art or nil
end

local function Knows(id)
    return ns.Knows(id)
end

-- The level a potion asks for: the list's, else the game's own once it has loaded the item, else none.
local function LevelOf(p)
    if p[2] then return p[2] end
    local ok, _, _, _, _, min = pcall((C_Item and C_Item.GetItemInfo) or GetItemInfo or function() end, p[1])
    if ok and Num(min) then p[2] = min return min end
    return 0
end

-- The icon of the first thing on the lists that is held or known, and ready.
local function Pick()
    if M.db.suggest == false then return nil end
    local icon = C_Item and C_Item.GetItemIconByID
    for _, id in ipairs(STONES) do
        if Held(id) then
            if ItemReady(id) then return Art(icon, id), id end
            break
        end
    end
    local okLevel, level = pcall(UnitLevel, "player")
    level = okLevel and Num(level) and level or 0
    for _, p in ipairs(POTIONS) do
        if Held(p[1]) and level >= LevelOf(p) then
            if ItemReady(p[1]) then return Art(icon, p[1]), p[1] end
            break
        end
    end
    local okClass, _, class = pcall(UnitClass, "player")
    for _, s in ipairs(okClass and SPELLS[class] or {}) do
        for i = 3, #s do
            if Knows(s[i]) then
                if SpellReady(s[i], s[2]) then return Art(C_Spell and C_Spell.GetSpellTexture, s[i]), s[i] end
                break
            end
        end
    end
end

-- The spell of each stone and potion, asked of the game once. One it has yet to load is asked for again after the bags
-- change, so a cast costs a look in a table and nothing more.
local family, asked, unasked = {}, {}, true
local function AskSpells()
    unasked = false
    local get = C_Item and C_Item.GetItemSpell
    if not get then return end
    local function Note(id, what)
        if asked[id] then return end
        local ok, _, s = pcall(get, id)
        if ok and Num(s) then asked[id] = true; family[s] = family[s] or what end
    end
    for _, id in ipairs(STONES) do Note(id, "stone") end
    for _, p in ipairs(POTIONS) do Note(p[1], "potion") end
end

-- The spells a suggestion may name, whatever the class.
local mine = {}
for _, list in pairs(SPELLS) do for _, s in ipairs(list) do for i = 3, #s do mine[s[i]] = true end end end

-- A use of one of the items is told by the item's own spell. True when the cast was something this suggests.
local function Used(spell)
    if not Num(spell) then return false end
    if mine[spell] then used[spell] = GetTime() return true end
    if unasked then AskSpells() end
    local what, now = family[spell], GetTime()
    if what == "stone" then for _, id in ipairs(STONES) do used[id] = now end
    elseif what == "potion" then for _, p in ipairs(POTIONS) do used[p[1]] = now end end
    return what ~= nil
end

local function Under()
    local n = tonumber(M.db.under)
    return n and n >= 5 and n <= 90 and n or UNDER
end

local function Size()
    local n = tonumber(M.db.size)
    return n and n >= 10 and n <= 50 and n or SIZE
end

local function Place()
    if not ui.frame then return end
    local at = type(M.db.at) == "table" and M.db.at or AT
    ui.frame:ClearAllPoints()
    ui.frame:SetPoint(at[1] or AT[1], UIParent, at[1] or AT[1], tonumber(at[2]) or AT[2], tonumber(at[3]) or AT[3])
    ns.Stack("over", ui.frame, function() return M.on and not moving and type(M.db.at) ~= "table" and AT[3] or nil end)
    ui.words:SetFont(STANDARD_TEXT_FONT, Size(), "OUTLINE")
    ui.icon:SetSize(Size() + 8, Size() + 8)
end

local function Build()
    if ui.frame then return end
    local f = CreateFrame("Frame", "PocketTweaksLowHealth", UIParent)
    f:SetSize(220, 30)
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
    ui.words:SetPoint("CENTER", f, "CENTER", 0, 0)
    ui.icon = f:CreateTexture(nil, "ARTWORK")
    ui.icon:SetPoint("LEFT", ui.words, "RIGHT", 7, 0)
    ui.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    ui.edge = f:CreateTexture(nil, "BACKGROUND")
    ui.edge:SetPoint("TOPLEFT", ui.icon, "TOPLEFT", -1, 1)
    ui.edge:SetPoint("BOTTOMRIGHT", ui.icon, "BOTTOMRIGHT", 1, -1)
    ui.edge:SetColorTexture(0, 0, 0, 1)
    Place()
    ui.words:SetText("LOW HEALTH")
    ui.words:SetTextColor(1, 0.2, 0.2)
    ui.words:SetAlpha(0)
    ui.icon:SetAlpha(0)
    ui.edge:SetAlpha(0)
end

-- What the game goes by: nothing when dead, the words under the line, nothing from the line up.
local function Curve()
    local at = Under()
    if curve and curveAt == at then return curve end
    local step = Enum and Enum.LuaCurveType and Enum.LuaCurveType.Step
    if not (C_CurveUtil and C_CurveUtil.CreateCurve and step ~= nil) then return nil end
    curve, curveAt = C_CurveUtil.CreateCurve(), at
    curve:SetType(step)
    curve:AddPoint(0, 0)
    curve:AddPoint(0.0001, 1)
    curve:AddPoint(at / 100, 0)
    return curve
end

local function Ghost()
    if type(UnitIsGhost) ~= "function" then return false end
    local ok, g = pcall(UnitIsGhost, "player")
    return ok and ns.plain(g) and g and true or false
end

-- How solid all of it is. The number may be a hidden one, so it is only handed on.
local function Solid(a)
    ui.words:SetAlpha(a)
    ui.icon:SetAlpha(a)
    ui.edge:SetAlpha(a)
end

-- Bags and cooldowns are looked at twice a second at most.
local function Suggest(fresh)
    local now = GetTime()
    if fresh or not lookedAt or now - lookedAt >= LOOK then
        lookedAt = now
        local art, id = Pick()
        pick = art and id or nil
        if pick then ui.icon:SetTexture(art) end
        ui.icon:SetShown(pick ~= nil)
        ui.edge:SetShown(pick ~= nil)
    end
end

local function Draw()
    if testing or moving then
        Build()
        Suggest(true)
        Solid(1)
        return
    end
    if not M.on or (M.db.combat and not fighting) or Ghost() then
        if ui.frame then Solid(0) end
        return
    end
    Build()
    Suggest()
    local c = Curve()
    working = c ~= nil and type(UnitHealthPercent) == "function"
              and pcall(function() Solid(UnitHealthPercent("player", false, c)) end) or false
    if not working then Solid(0) end
end

local function Sample()
    local mine = {}
    testing = mine
    Draw()
    C_Timer.After(TEST_FOR, function() if testing == mine then testing = nil; Draw() end end)
end

function M:Init()
    local health, ev, own = CreateFrame("Frame"), CreateFrame("Frame"), CreateFrame("Frame")
    health:RegisterUnitEvent("UNIT_HEALTH", "player")
    health:RegisterUnitEvent("UNIT_MAXHEALTH", "player")
    health:SetScript("OnEvent", Draw)
    for _, name in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do
        ev:RegisterEvent(name)
    end
    for _, name in ipairs({ "BAG_UPDATE_DELAYED", "BAG_UPDATE_COOLDOWN", "SPELL_UPDATE_COOLDOWN" }) do ev:RegisterEvent(name) end
    own:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    own:SetScript("OnEvent", function(_, _, _, _, spell)
        if not M.on or not Used(spell) then return end       -- any other cast changes nothing here
        lookedAt = nil
        Draw()
    end)
    ev:SetScript("OnEvent", function(_, event)
        if event == "BAG_UPDATE_DELAYED" or event == "PLAYER_ENTERING_WORLD" then unasked = true end
        if event == "PLAYER_REGEN_DISABLED" then fighting = true
        elseif event == "PLAYER_REGEN_ENABLED" then fighting = false
        elseif event == "PLAYER_ENTERING_WORLD" then fighting = InCombatLockdown() and true or false end
        Draw()
    end)
end

function M:Toggled()
    if not M.on then
        moving, testing = false, nil
        if ui.frame then ui.frame:EnableMouse(false) end
    end
    Draw()
end

function M:Status()
    if not M.on then return nil end
    if working == false then return "idle: this client won't say how low your health is" end
    return ("shows under %d%%%s"):format(Under(), M.db.combat and ", in a fight only" or "")
end

function M:Command(rest)
    local word, more = (rest or ""):lower():match("^(%S*)%s*(.-)%s*$")
    local n, size = tonumber(word), tonumber(more)
    if word == "test" then return Sample() end
    if n then
        if n >= 5 and n <= 90 then M.db.under = n ~= UNDER and math.floor(n) or nil else ns.say("lowhealth: between 5 and 90.") end
    elseif word == "combat" and (more == "on" or more == "off") then
        M.db.combat = more == "on" or nil
    elseif word == "suggest" and (more == "on" or more == "off") then
        if more == "on" then M.db.suggest = nil else M.db.suggest = false end
        lookedAt = nil
    elseif word == "size" and size then
        if size >= 10 and size <= 50 then M.db.size = size ~= SIZE and math.floor(size) or nil; Place() else ns.say("lowhealth: between 10 and 50.") end
    elseif word == "move" then
        moving = not moving
        Build()
        ui.frame:EnableMouse(moving)
        ns.say("lowhealth: " .. (moving and "drag it where you want it, then /pt lowhealth move again to lock it." or "locked there."))
        return Draw()
    elseif word == "reset" then
        M.db.at = nil
        Place()
    end
    Draw()
    ns.say("lowhealth: " .. (M.on and "on, " .. M:Status() or "off") .. ". 35, combat on | off, suggest on | off, size 22, move, reset, test")
end

M._test = { Frame = function() return ui end, Pick = function() return pick end }
M.name = "Low health warning"
M.group = "combat"
M.desc = "LOW HEALTH in red above the middle of the screen while you are under 35% health, with the icon of something to use: a Healthstone, a healing potion, or a defensive spell that is ready. The game hides your health from addons on Forever, so it decides for itself when the words show. That also means this can't make a sound."
M.options = {
    { type = "number", label = "Show under (percent)", get = Under,
      set = function(n) n = tonumber(n); if n and n >= 5 and n <= 90 then M.db.under = n ~= UNDER and math.floor(n) or nil; Draw() end end },
    { type = "toggle", label = "In a fight only", get = function() return M.db.combat == true end,
      set = function(on) M.db.combat = on and true or nil; Draw() end },
    { type = "toggle", label = "Suggest something to use", get = function() return M.db.suggest ~= false end,
      set = function(on) if on then M.db.suggest = nil else M.db.suggest = false end lookedAt = nil; Draw() end },
    { type = "number", label = "Text size", get = Size,
      set = function(n) n = tonumber(n); if n and n >= 10 and n <= 50 then M.db.size = n ~= SIZE and math.floor(n) or nil; Place() end end },
    { type = "button", label = "Show it for five seconds", func = Sample },
    { type = "button", label = "Back above the middle of the screen", func = function() M.db.at = nil; Place() end },
    { type = "note", label = "/pt lowhealth move lets you drag it; the same again locks it." },
}
