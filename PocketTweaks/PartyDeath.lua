-- Someone in your group has died.
--
-- In a fight, the name of a party or raid member in their class colour, with a red "died" under it and a sound,
-- the moment they go down. Never for yourself, and a hunter feigning death is left out. Two a ten seconds at
-- most, so a wipe does not fill the screen. It can be kept to the characters of yours that can do something
-- about it (druid, warlock, paladin, shaman, priest), or shown on every one.
--
-- HOW: the game says whether a unit is dead in plain terms even where it hides names and health, so a group
-- member is asked as their health or flags change. Those events are listened for only while the tweak is on,
-- you are in a group and you are in a fight: on the four party units alone in a party, and in a raid on every
-- unit, where one that is not a raid member is turned away by its name before anything is asked.
--
--     /pt partydeath                  the state
--     /pt partydeath sound off        without the sound (on brings it back)
--     /pt partydeath classes res      only on a character that can bring someone back (all: on every one)
--     /pt partydeath test | move | reset | size 14 | hold 3

local _, ns = ...
local M = ns.Module("partydeath", "Says when someone in your group dies in a fight")

local PARTY = { "party1", "party2", "party3", "party4" }
local RES = { DRUID = true, WARLOCK = true, PALADIN = true, SHAMAN = true, PRIEST = true }
local SOUND, MOST, SPAN = 8959, 2, 10          -- the game's raid warning sound; two alerts in ten seconds
local line, fight, listener
local dead = {}                 -- [unit] = true while that unit is down
local listening = false
local times = {}                -- when the last alerts were shown

local function Plain(f, ...)
    local ok, v = pcall(f, ...)
    if ok and ns.plain(v) then return v end
    return nil
end

local function Colour(unit)
    local ok, _, class = pcall(UnitClass, unit)
    local c = ok and ns.plain(class) and type(RAID_CLASS_COLORS) == "table" and RAID_CLASS_COLORS[class]
    if c then return c.r, c.g, c.b end
    return 1, 1, 1
end

-- Whether this character is one the alert is for.
local function Mine()
    if M.db.classes ~= "res" then return true end
    local ok, _, class = pcall(UnitClass, "player")
    return ok and ns.plain(class) and RES[class] or false
end

-- The units the alert listens to: the raid's own in a raid, the party's otherwise. In a raid the game may name
-- someone of your own group both ways; only the raid's name counts there, so one death is one alert.
local RAID, IN_PARTY, units = {}, {}, nil
for i = 1, 40 do RAID["raid" .. i] = true end
for _, unit in ipairs(PARTY) do IN_PARTY[unit] = true end
local function Member(unit)
    return (units or IN_PARTY)[unit] == true
end

local function Check(unit)
    local down = Plain(UnitIsDeadOrGhost, unit)
    if down == nil then return end                                   -- the game would not say: leave it as it was
    if not down then dead[unit] = nil return end
    if dead[unit] then return end
    if type(UnitIsFeignDeath) == "function" and Plain(UnitIsFeignDeath, unit) then return end
    dead[unit] = true
    if Plain(UnitIsUnit, unit, "player") then return end             -- in a raid you are one of its units too
    local now = GetTime()
    while times[1] and now - times[1] > SPAN do table.remove(times, 1) end
    if #times >= MOST then return end
    times[#times + 1] = now
    local ok, name = pcall(UnitName, unit)                           -- a name the game hides is still drawn
    local r, g, b = Colour(unit)
    line:Show(ok and name or "Someone", "died", r, g, b, 1, 0.25, 0.2)
    if M.db.sound ~= false and type(PlaySound) == "function" then pcall(PlaySound, SOUND, "Master") end
end

-- Notes who is down already, without a word: someone dead as the fight starts is not news.
local function Mark()
    wipe(dead)
    local raid = type(IsInRaid) == "function" and Plain(IsInRaid)
    units = raid and RAID or IN_PARTY
    if raid then
        for i = 1, 40 do
            local unit = "raid" .. i
            if Plain(UnitIsDeadOrGhost, unit) then dead[unit] = true end
        end
    else
        for _, unit in ipairs(PARTY) do
            if Plain(UnitIsDeadOrGhost, unit) then dead[unit] = true end
        end
    end
    return raid
end

local function Stop()
    if not listening then return end
    listening = false
    listener:UnregisterEvent("UNIT_HEALTH")
    listener:UnregisterEvent("UNIT_FLAGS")
end

local function Start()
    if listening or not M.on or not Mine() then return end
    if type(IsInGroup) == "function" and not Plain(IsInGroup) then return end
    listening = true
    if Mark() then
        listener:RegisterEvent("UNIT_HEALTH")
        listener:RegisterEvent("UNIT_FLAGS")
    else
        listener:RegisterUnitEvent("UNIT_HEALTH", unpack(PARTY))
        listener:RegisterUnitEvent("UNIT_FLAGS", unpack(PARTY))
    end
end

function M:Init()
    line = ns.Line(M, { name = "PocketTweaksPartyDeath", at = { "CENTER", 0, 110 }, size = 18, hold = 3,
                        sample = function(l) l:Show("Whoever it was", "died", 0.25, 0.78, 0.92, 1, 0.25, 0.2) end })
    listener = CreateFrame("Frame")
    listener:SetScript("OnEvent", function(_, _, unit)
        if listening and ns.plain(unit) and Member(unit) then Check(unit) end
    end)
    fight = CreateFrame("Frame")
    fight:SetScript("OnEvent", function(_, event) if event == "PLAYER_REGEN_DISABLED" then Start() else Stop() end end)
    self:Toggled()
end

function M:Toggled()
    if not fight then return end
    if M.on then
        fight:RegisterEvent("PLAYER_REGEN_DISABLED")
        fight:RegisterEvent("PLAYER_REGEN_ENABLED")
        if type(InCombatLockdown) == "function" and InCombatLockdown() then Start() end
    else
        fight:UnregisterEvent("PLAYER_REGEN_DISABLED")
        fight:UnregisterEvent("PLAYER_REGEN_ENABLED")
        Stop()
        line:Hide()
    end
end

function M:Status()
    if not M.on then return nil end
    local who = M.db.classes == "res" and (Mine() and "on this character (it can bring someone back)" or "idle on this character (it cannot bring anyone back)") or "on every character"
    return who .. (listening and ", watching the group" or "") .. ", " .. line.shown .. " shown this session"
end

function M:Command(rest)
    local word, more = (rest or ""):lower():match("^(%S*)%s*(.-)%s*$")
    if word == "sound" and (more == "on" or more == "off") then
        M.db.sound = more == "on"
    elseif word == "classes" and (more == "res" or more == "all") then
        M.db.classes = more == "res" and "res" or nil
        if not Mine() then Stop() end
    elseif line:Command(word, more) then
        return
    end
    ns.say("partydeath: " .. (M.on and "on, " .. M:Status() or "off") .. ". sound on or off, classes res or all, test, move, reset, size 14, hold 3")
end

M.name = "Group death alert"
M.desc = "In a fight, the name of a party or raid member in their class colour with a red \"died\" under it and a sound, the moment they go down. Never for yourself. Two in ten seconds at most. Nothing is listened for out of a fight."
M.group = "combat"
M.options = {
    { type = "toggle", label = "Play a sound", get = function() return M.db.sound ~= false end, set = function(on) M.db.sound = on and true or false end },
    { type = "toggle", label = "Only on a character that can bring someone back", tip = "Druid, warlock, paladin, shaman and priest. Off: on every character.",
      get = function() return M.db.classes == "res" end, set = function(on) M.db.classes = on and "res" or nil; if not Mine() then Stop() end end },
}
function M:BuildOptions() if #M.options == 2 then line:Options(M.options) end end

M._test = { Line = function() return line end, Dead = function() return dead end, Listening = function() return listening end }
