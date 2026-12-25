-- Floating numbers: smaller damage numbers, and the game's own threat words switched off.
--
-- Two things the game draws in the world, over the mobs, both from settings with no control in its
-- options window:
--
-- 1. Damage numbers. A Blizzard's ticks land on the nameplates of the pack and are larger than the
--    plates under them. Their size is one setting (WorldTextScale_v2); this holds it at a percent
--    of full size, 50 unless you move the slider. Out in the world they can have a size of their
--    own: small over a pack in a dungeon, large for a crit while questing.
-- 2. "High Threat" and "Losing Threat". The game floats these words off a mob as your standing on
--    it changes (threatWorldText). They are drawn in the world, so they sit behind the nameplates
--    and the numbers and cannot be raised above them: in a pack they are mostly unreadable. The
--    Threat warning tweak says the same thing in one line by your character, so by default this
--    switches the game's words off. Untick "Hide the game's threat words" to have them back.
--
-- The game keeps both settings for the whole installation (WTF\Config.wtf), so every character on
-- this PC gets them. What they were before this tweak first touched them is remembered, and put
-- back when the tweak is switched off. A setting this client does not have is left alone and named
-- in the state line. Another addon may hold a copy of the number size and put it back at every loading
-- screen, so whoever has asked to be told is told (ns.Agree in Core.lua).
--
--     /pt worldtext            the state
--     /pt worldtext 60         damage numbers at 60% (20 to 150)
--     /pt worldtext open 100   out in the world, at 100% (open off: the same size everywhere)
--     /pt worldtext threat     the game's threat words on or off

local _, ns = ...
local M = ns.Module("worldtext", "Smaller damage numbers, and the game's threat words off")

local DEFAULT_PCT = 50
local SCALE, THREAT = { "WorldTextScale_v2", "WorldTextScale" }, "threatWorldText"
local scaleName, pending

local Get = (C_CVar and C_CVar.GetCVar) or GetCVar
local Set = (C_CVar and C_CVar.SetCVar) or SetCVar

local function Read(name)
    local ok, v = pcall(Get, name)
    return ok and ns.plain(v) and v ~= nil and tostring(v) or nil
end

local function Limit(n)
    return math.max(20, math.min(150, math.floor(n)))
end

local function Pct()
    return Limit(tonumber(M.db.pct) or DEFAULT_PCT)
end

-- out in the world: a size of its own once set, the same as everywhere until then
local function Open()
    local n = tonumber(M.db.open)
    return n and Limit(n) or Pct()
end

local function Now()
    return ns.Inside() and Pct() or Open()
end

local function HideThreat()
    return M.db.threat ~= false
end

-- Write a setting, remembering what it was the first time this tweak changes it.
local function Hold(name, value)
    local now = Read(name)
    if not now then return false end
    ns.Agree(name, value)
    if tonumber(now) == tonumber(value) then return true end
    M.db.was = M.db.was or {}
    if M.db.was[name] == nil then M.db.was[name] = now end
    return (pcall(Set, name, value))
end

local function Restore(name)
    local was = M.db.was and M.db.was[name]
    if was == nil then return end
    if Read(name) then pcall(Set, name, was) end
    ns.Agree(name, was)
    M.db.was[name] = nil
end

local function Apply()
    if InCombatLockdown() then pending = true return end
    pending = false
    scaleName = scaleName or (Read(SCALE[1]) and SCALE[1]) or (Read(SCALE[2]) and SCALE[2]) or nil
    if not M.on then
        if scaleName then Restore(scaleName) end
        Restore(THREAT)
        return
    end
    if scaleName then Hold(scaleName, ("%.2f"):format(Now() / 100)) end
    if HideThreat() then Hold(THREAT, "0") else Restore(THREAT) end
end

function M:Init()
    local ev = CreateFrame("Frame")
    ev:RegisterEvent("PLAYER_ENTERING_WORLD")
    ev:RegisterEvent("PLAYER_REGEN_ENABLED")
    ev:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_ENABLED" and not pending then return end
        Apply()
        if event == "PLAYER_ENTERING_WORLD" then C_Timer.After(3, Apply) end      -- after any other addon that sets them there
    end)
end

function M:Toggled()
    Apply()
end

function M:Status()
    if pending then return "waits for the fight to end" end
    local parts = {}
    if not scaleName then
        parts[#parts + 1] = "this client has no damage number size setting"
    elseif Open() == Pct() then
        parts[#parts + 1] = ("damage numbers at %d%%"):format(Pct())
    else
        parts[#parts + 1] = ("damage numbers at %d%% out in the world and %d%% in dungeons and raids"):format(Open(), Pct())
    end
    if not Read(THREAT) then
        parts[#parts + 1] = "this client has no setting for the threat words"
    else
        parts[#parts + 1] = HideThreat() and "the game's threat words hidden" or "the game's threat words as the game has them"
    end
    return table.concat(parts, "; ")
end

function M:Command(rest)
    local word, more = (rest or ""):lower():match("^(%S*)%s*(%S*)")
    if tonumber(word) then
        M.db.pct = tonumber(word)
        Apply()
    elseif word == "open" then
        if tonumber(more) then M.db.open = tonumber(more) elseif more == "off" then M.db.open = nil end
        Apply()
    elseif word == "threat" then
        M.db.threat = not HideThreat()
        Apply()
    end
    ns.say("worldtext: " .. (M.on and "on" or "off") .. ", " .. M:Status() .. ". /pt worldtext <percent> | open <percent> | open off | threat")
end

M.name = "Damage number size"
M.group = "combat"
M.desc = "Holds the size of the damage numbers that float off mobs, with a size of their own out in the world if you like, and switches off the game's own High Threat and Losing Threat words, which are drawn behind the nameplates where they cannot be read. The Threat warning tweak says the same by your character."
M.options = {
    { type = "slider", label = "Damage number size (percent)", min = 20, max = 150, step = 5,
      tip = "100 is the game's full size. It applies to every character on this PC. Out in the world they are this size too, until you move the slider under it.",
      get = Pct, set = function(v) M.db.pct = v; Apply() end },
    { type = "slider", label = "Out in the world (percent)", min = 20, max = 150, step = 5,
      tip = "The size outside dungeons, raids and battlegrounds. Set it to the same as the one above for one size everywhere.",
      get = Open, set = function(v) M.db.open = v; Apply() end },
    { type = "toggle", label = "Hide the game's threat words",
      tip = "High Threat and Losing Threat, floated off a mob by the game itself. They sit behind the nameplates. Off: as the game has them.",
      get = HideThreat, set = function(v) M.db.threat = v and true or false; Apply() end },
}
