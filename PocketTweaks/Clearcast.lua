-- Clearcasting: which spell should get the free cast.
--
-- Clearcasting is used up by whichever cast finishes next, so the choice is
-- between the spells you could cast right now: Arcane Blast always, Arcane
-- Wrath and Fire Blast when they are off cooldown. Blast costs more with every
-- stack of its own buff and the other two never change, so the dearest of the
-- three moves around. This puts one line on screen while Clearcasting is up,
-- naming the dearest spell available:
--
--     Clearcasting: Blast (saves 543)        give it to Blast, ahead of
--                                            Fire Blast or a ready Wrath
--     Clearcasting: Wrath (saves 395)        Wrath is ready and is the dearest
--     Clearcasting: Fire Blast (saves 165)   low stacks, Wrath on cooldown
--     ... first, then Missiles               Missile Barrage is up as well: spend
--                                            the free cast before the Missiles,
--                                            which cost nothing anyway
--     Clearcasting: this Blast takes it      the cast in progress will use it
--     Clearcasting: cancel, Blast is free    you are early in a Wrath, Blast is
--                                            at 3+ stacks, a cancel pays (the
--                                            figure is Blast's cost minus Wrath's)
--
-- HOW IT KNOWS
--   costs    read out of combat and kept: Wrath, Fire Blast, and Blast with
--            no stacks. Blast's current cost is that times (1 + stacks).
--   ready    Wrath and Fire Blast cooldowns are timed from your own casts
--            (6 s and 8 s), because this client hides cooldowns in combat.
--   stacks   read from the buff when the client allows; otherwise counted from
--            your own Blast casts (cap 4), cleared when the buff goes or after
--            its window (18 s from the first stack).
--   proc     Clearcasting is looked up by name. In combat this client can
--            hide buff details; a hidden answer still means "it is there".
--            If even that is refused, the line turns into a dim standing hint
--            while you have Blast stacks ("if it procs: Blast"), because the
--            module can no longer see the proc itself.
--
--     /pt clearcast            what it can read right now, costs and stacks
--     /pt clearcast test       show a sample line for a few seconds
--     /pt clearcast y -150     move the line up or down (from screen centre)
--     /pt clearcast cancel 3   stacks from which a Wrath cancel is suggested
--                               (0 turns the cancel line off)
--     /pt clearcast react 0.5  seconds into a Wrath after which a cancel is
--                               no longer suggested
--     /pt clearcast barrage    toggle the "first, then Missiles" wording, for
--                               when you know Barrage Missiles leaves
--                               Clearcasting alone

local _, ns = ...
local M = ns.Module("clearcast", "Clearcasting: Blast or Wrath, and when a cancel pays")
M.class = "MAGE"          -- shown beside its name in the window

local BLAST, WRATH, FIRE, PROC = "Arcane Blast", "Arcane Wrath", "Fire Blast", "Clearcasting"
local BARRAGE, POWER = "Missile Barrage", "Arcane Power"
local MAX_STACKS, WINDOW, MANA = 4, 18, 0
local COOLDOWN = { wrath = 6, fire = 8 }
local LABEL = { blast = "Blast", wrath = "Wrath", fire = "Fire Blast" }
local COLOUR = { blast = "|cff40ff40", wrath = "|cff66b8ee", fire = "|cffffb347" }
local DEFAULTS = { y = -150, cancel = 3, react = 0.5 }

local plain = ns.plain
local frame, text
local stacks, firstAt = 0, nil        -- counted from casts
local casting, castAt                 -- "blast" / "wrath" and when it started
local procState                       -- true up, false down, nil cannot tell
local barrageUp = false
local readyAt = {}                    -- "wrath" / "fire" -> time it comes off cooldown
local readMode = "not tried yet"
local testing

local FILTERS = { "HELPFUL", "HARMFUL" }
local function Lookup(name)
    -- returns present (true/false/nil = cannot tell) and the stack count when readable
    local hidden
    for _, filter in ipairs(FILTERS) do
        local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", name, filter)
        if not ok then
            hidden = "refused"
        elseif not plain(aura) then
            return true, nil, "present, details hidden"
        elseif aura ~= nil then
            local n = aura.applications
            if not plain(n) or type(n) ~= "number" then n = nil end
            return true, n, "readable"
        end
    end
    if hidden then return nil, nil, "refused" end
    return false, nil, "readable"
end

local function ManaCost(name)
    local ok, costs = pcall(C_Spell.GetSpellPowerCost, name)
    if not ok or type(costs) ~= "table" then return end
    for i = 1, #costs do
        local c = costs[i]
        if type(c) == "table" and plain(c.type) and c.type == MANA and plain(c.cost) and type(c.cost) == "number" then
            return c.cost
        end
    end
end

-- Base costs can only be trusted with no stacks and no proc up, out of combat.
-- Arcane Power raises every cost by 30%, so nothing is learned under it either.
local function LearnCosts()
    if InCombatLockdown() or procState ~= false or stacks > 0 then return end
    if Lookup(POWER) ~= false then return end
    local b, w, f = ManaCost(BLAST), ManaCost(WRATH), ManaCost(FIRE)
    if b and b > 0 then M.db.blast = b end
    if w and w > 0 then M.db.wrath = w end
    if f and f > 0 then M.db.fire = f end
end

local function Ready(kind)
    local t = readyAt[kind]
    return not t or GetTime() >= t - 0.3
end

local function SyncStacks()
    local present, n = Lookup(BLAST)
    if present == false then
        stacks, firstAt = 0, nil
    elseif present and n then
        stacks = math.min(MAX_STACKS, n)
    end
    -- With the buff unreadable, the count can only expire on the clock.
    if present == nil and firstAt and GetTime() - firstAt > WINDOW then
        stacks, firstAt = 0, nil
    end
end

-- The dearest spell that could be cast right now, and what the free cast saves on it.
local function Target()
    local b, w, f = M.db.blast, M.db.wrath, M.db.fire
    if b and w then
        local best, cost = "blast", b * (1 + stacks)
        if Ready("wrath") and w > cost then best, cost = "wrath", w end
        if f and Ready("fire") and f > cost then best, cost = "fire", f end
        return best, cost
    end
    -- costs never read: from the level 60 numbers, Blast is dearer from two stacks
    if stacks < 2 and Ready("wrath") then return "wrath", nil end
    return "blast", nil
end

local function Line()
    if testing then return "|cff40ff40Clearcasting: Blast (saves 543)|r" end
    if not M.on then return end
    local target, saves = Target()
    local what = LABEL[target]
    local tail = saves and (" (saves " .. math.floor(saves + 0.5) .. ")") or ""
    if barrageUp and M.db.barrage ~= false then what = what .. " first, then Missiles" end
    if procState then
        if casting == "blast" then
            return "|cffa0a0a0Clearcasting: this Blast takes it|r"
        elseif casting == "wrath" then
            local early = castAt and (GetTime() - castAt) <= M.db.react
            if target == "blast" and M.db.cancel > 0 and stacks >= M.db.cancel and early then
                -- what the cancel is worth: the free cast lands on Blast instead of this Wrath
                local net = saves and M.db.wrath and (saves - M.db.wrath)
                local gain = net and (" (+" .. math.floor(net + 0.5) .. " mana)") or ""
                return "|cffff9020Clearcasting: cancel, Blast is free" .. gain .. "|r"
            end
            return "|cffa0a0a0Clearcasting: this Wrath takes it|r"
        end
        return COLOUR[target] .. "Clearcasting: " .. what .. tail .. "|r"
    elseif procState == nil and stacks > 0 and InCombatLockdown() then
        return "|cff808080if Clearcasting procs: " .. what .. "|r"
    end
end

-- Its usual place, for the column of lines that make room for each other; none once you have set your own.
local function Home() return M.db.y == DEFAULTS.y and DEFAULTS.y or nil end

local function Build()
    if frame then return end
    frame = CreateFrame("Frame", "PocketTweaksClearcast", UIParent)
    frame:SetSize(420, 24)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, M.db.y)
    ns.Stack("under", frame, Home)
    frame:SetFrameStrata("HIGH")
    text = frame:CreateFontString(nil, "OVERLAY")
    text:SetFont(STANDARD_TEXT_FONT, 18, "OUTLINE")
    text:SetPoint("CENTER")
    frame:Hide()
end

local function Paint()
    local line = Line()
    if not line then
        if frame then frame:Hide() end
        return
    end
    Build()
    text:SetText(line)
    frame:Show()
end

local function Refresh()
    local present, _, mode = Lookup(PROC)
    procState, readMode = present, mode
    barrageUp = Lookup(BARRAGE) == true
    SyncStacks()
    LearnCosts()
    Paint()
end

local function SpellKind(spellID)
    if not plain(spellID) or spellID == nil then return end
    local ok, name = pcall(C_Spell.GetSpellName, spellID)
    if not ok or not plain(name) then return end
    if name == BLAST then return "blast" elseif name == WRATH then return "wrath" elseif name == FIRE then return "fire" end
end

local notMage
function M:Init()
    for k, v in pairs(DEFAULTS) do
        if type(M.db[k]) ~= "number" then M.db[k] = v end
    end
    local _, class = UnitClass("player")
    if class ~= "MAGE" then notMage = true return end
    local ev = CreateFrame("Frame")
    for _, name in ipairs({ "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED",
        "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_SUCCEEDED", "UNIT_AURA" }) do
        pcall(ev.RegisterUnitEvent, ev, name, "player")
    end
    for _, name in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "SPELLS_CHANGED" }) do
        pcall(ev.RegisterEvent, ev, name)
    end
    ev:SetScript("OnEvent", function(_, event, unit, _, spellID)
        if event == "UNIT_SPELLCAST_START" then
            casting, castAt = SpellKind(spellID), GetTime()
            if casting == "wrath" then
                -- the cancel line has a deadline: repaint once it has passed
                C_Timer.After(M.db.react + 0.05, Paint)
            end
        elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
            local kind = SpellKind(spellID)
            if kind == "blast" then
                if stacks == 0 then firstAt = GetTime() end
                stacks = math.min(MAX_STACKS, stacks + 1)
            elseif kind then
                readyAt[kind] = GetTime() + COOLDOWN[kind]
                -- the dearest available spell changes when this comes back
                C_Timer.After(COOLDOWN[kind] - 0.25, Paint)
            end
            casting, castAt = nil, nil
        elseif event == "UNIT_SPELLCAST_STOP" or event == "UNIT_SPELLCAST_FAILED" or event == "UNIT_SPELLCAST_INTERRUPTED" then
            casting, castAt = nil, nil
        end
        if not (M.on or testing) then return end        -- switched off: the casts are still counted, nothing is read or drawn
        local ok, err = pcall(Refresh)
        if not ok then M.err = tostring(err) end
    end)
end

function M:Toggled() if not notMage then Paint() end end

-- For a tweak that shows every warning at once to place them: shown until it is put away, with no sound and nothing said.
function M.Sample(on)
    if notMage then return end
    testing = on and true or nil
    Paint()
end

function M:Status()
    if notMage then return "idle, not a mage" end
    local b, w = M.db.blast, M.db.wrath
    local costs = (b and w) and ("Blast " .. b .. " x (1 + stacks), Wrath " .. w .. (M.db.fire and (", Fire Blast " .. M.db.fire) or "")) or "costs not read yet"
    return "proc " .. tostring(readMode) .. "; " .. costs .. "; stacks " .. stacks
end

function M:Command(rest)
    local word, arg = rest:lower():match("^(%S*)%s*(.-)$")
    local n = tonumber(arg)
    if word == "test" then
        testing = true
        Paint()
        C_Timer.After(5, function() testing = nil; Paint() end)
    elseif word == "y" and n then
        M.db.y = math.floor(n)
        Build()
        frame:ClearAllPoints()
        frame:SetPoint("CENTER", UIParent, "CENTER", 0, M.db.y)
        ns.Stack("under", frame, Home)
        ns.say("clearcast line at " .. M.db.y .. " from the centre.")
    elseif word == "cancel" and n and n >= 0 and n <= MAX_STACKS then
        M.db.cancel = math.floor(n)
        ns.say(M.db.cancel == 0 and "clearcast will not suggest cancelling." or ("clearcast suggests a Wrath cancel from " .. M.db.cancel .. " stacks."))
    elseif word == "barrage" then
        M.db.barrage = M.db.barrage == false
        ns.say(M.db.barrage and "clearcast says \"first, then Missiles\" when Barrage is up too." or "clearcast ignores Barrage.")
        Paint()
    elseif word == "react" and n and n > 0 and n <= 3 then
        M.db.react = n
        ns.say("clearcast suggests a cancel up to " .. n .. " s into a Wrath.")
    else
        pcall(Refresh)
        ns.say("clearcast " .. M:Status())
        ns.say("/pt clearcast test | y <offset> | cancel <stacks> | react <seconds> | barrage")
    end
end

M.name = "Clearcasting"
M.desc = "While Clearcasting is up, one line names the dearest spell you could give the free cast to (Blast, Wrath or Fire Blast), and suggests cancelling an early Wrath when Blast would save more."
M.options = {
    { type = "slider", label = "Height (from screen centre)", min = -400, max = 400, step = 10,
      get = function() return M.db.y end,
      set = function(v) M.db.y = v; Build(); frame:ClearAllPoints(); frame:SetPoint("CENTER", UIParent, "CENTER", 0, v); ns.Stack("under", frame, Home) end },
    { type = "slider", label = "Suggest a Wrath cancel from stacks", min = 0, max = 4, step = 1,
      tip = "Blast stacks from which cancelling an early Wrath is suggested. 0 never suggests it.",
      get = function() return M.db.cancel end, set = function(v) M.db.cancel = v end },
    { type = "slider", label = "Cancel window (seconds into Wrath)", min = 0.1, max = 3, step = 0.1,
      tip = "After this long into a Wrath cast the cancel is no longer suggested.",
      get = function() return M.db.react end, set = function(v) M.db.react = v end },
    { type = "toggle", label = "Say \"first, then Missiles\" with Barrage up",
      get = function() return M.db.barrage ~= false end, set = function(v) M.db.barrage = v; Paint() end },
    { type = "button", label = "Show a sample for 5 seconds", func = function() M:Command("test") end },
}
