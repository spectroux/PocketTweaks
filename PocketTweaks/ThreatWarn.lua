-- Threat warning: one line by your character that says how close you are to pulling
-- your target, shown only once it matters, with a sound as it gets close.
--
-- WHY: the threat meter and the number on the nameplate both have to be read, in a corner or
-- among the plates, and both show everybody. A damage dealer needs one thing from them: am I
-- about to take this mob off the tank. This says that where the eyes already are and stays
-- out of the way the rest of the time.
--
-- WHAT IT READS
--   your target (or, with a friend targeted, what that friend is fighting):
--     UnitDetailedThreatSituation("player", mob). Its scaled percent is your threat against
--     your own pull line: 100 is the point where the mob turns to you, whatever your distance.
--   every other mob: this client hides threat read through a nameplate, so a mob you are not
--     targeting cannot be measured. UnitThreatSituation("player") gives the worst standing you
--     have on anything: 1 is above the tank on some mob and not yet pulled, 2 and 3 are aggro.
--     That is the late warning for area damage.
-- Either may come back hidden; /pt threatwarn says which this client lets through.
--
-- WHAT IT SHOWS (nothing below the first line)
--     Threat 74%                yellow, from "show from" (70)
--     Threat 93%                orange, from "sound from" (90), with the sound
--     Close on another mob      orange, with the sound: above the tank on a mob you are not targeting
--     AGGRO                     pink (the colour the plates use for "on you"), with the sound
--     AGGRO on another mob
-- The sound plays when the line gets worse, never while it holds or eases, and at most once in
-- three seconds.
--
-- WHEN: in combat, in a group or with a pet out, inside a dungeon or raid (anywhere, with "in
-- the open world too"). Never for a tank.
--
--     /pt threatwarn            what it can read, and the settings
--     /pt threatwarn test       a sample for five seconds, with the sound

local _, ns = ...
local M = ns.Module("threatwarn", "Threat warning: one line as you get close to pulling")

local DEFAULTS = { y = -115, size = 20, showAt = 70, soundAt = 90, sound = true, soundName = "warning" }
-- the game's own sounds, by the name the game gives them, with the number should the name go
local SOUNDS = { "warning", "alarm", "ready", "whisper" }
local KIT = { warning = { "RAID_WARNING", 8959 }, alarm = { "ALARM_CLOCK_WARNING_3", 12889 },
              ready = { "READY_CHECK", 8960 }, whisper = { "TELL_MESSAGE", 3081 } }
local SOUND_GAP, TICK = 3, 0.25
local YELLOW, ORANGE, PINK = "|cffffeb4d", "|cffff9e26", "|cffff8ce6"

local plain = ns.plain
local frame, text
local shown, rank, soundAt, ticking, sample = nil, 0, -100, false, nil
local fighting = false  -- kept from the two combat events: InCombatLockdown still says no while the first of them is handled
local can = {}          -- target = "readable" | "hidden", others = the same: what this client lets through

local function PlayIt()
    local kit = KIT[M.db.soundName] or KIT.warning
    local id = (SOUNDKIT and SOUNDKIT[kit[1]]) or kit[2]
    pcall(PlaySound, id, "Master")
end

-- the mob to measure: your target, or what a friendly target is fighting
local function Mob()
    if UnitExists("target") then
        if UnitCanAttack("player", "target") then return "target" end
        if UnitExists("targettarget") and UnitCanAttack("player", "targettarget") then return "targettarget" end
    end
end

local function Tank()
    return UnitGroupRolesAssigned and UnitGroupRolesAssigned("player") == "TANK"
end

local function Wanted()
    if not M.on or not fighting or Tank() then return false end
    if not (IsInGroup() or UnitExists("pet")) then return false end
    if M.db.everywhere then return true end
    local inside, kind = IsInInstance()
    return (inside and (kind == "party" or kind == "raid")) and true or false
end

-- The line to show and how bad it is: 0 nothing, 1 rising, 2 close, 3 aggro.
local function Read()
    if not Wanted() then return nil, 0 end
    local mob = Mob()
    local tanking, pct
    if mob then
        local t, _, scaled = UnitDetailedThreatSituation("player", mob)
        if plain(t) and plain(scaled) then
            can.target = "readable"
            tanking, pct = t and true or false, type(scaled) == "number" and scaled or nil
        else
            can.target = "hidden"
        end
    end
    local worst = UnitThreatSituation("player")
    if plain(worst) then
        can.others = "readable"
        if type(worst) ~= "number" then worst = nil end
    else
        can.others, worst = "hidden", nil
    end
    local measured = tanking ~= nil         -- a mob of your own was read, so trouble elsewhere is "another mob"
    if tanking then return PINK .. "AGGRO|r", 3 end
    if worst and worst >= 2 then return PINK .. (measured and "AGGRO on another mob|r" or "AGGRO|r"), 3 end
    if pct and pct >= M.db.soundAt then return ("%sThreat %d%%|r"):format(ORANGE, math.floor(pct + 0.5)), 2 end
    if worst == 1 and not (pct and pct >= M.db.showAt) then return ORANGE .. (measured and "Close on another mob|r" or "Close to pulling|r"), 2 end
    if pct and pct >= M.db.showAt then return ("%sThreat %d%%|r"):format(YELLOW, math.floor(pct + 0.5)), 1 end
    return nil, 0
end

-- Its usual place, for the column of lines that make room for each other; none once you have set your own.
local function Home() return M.db.y == DEFAULTS.y and DEFAULTS.y or nil end

local function Build()
    if frame then return end
    frame = CreateFrame("Frame", "PocketTweaksThreatWarn", UIParent)
    frame:SetSize(420, 28)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, M.db.y)
    ns.Stack("under", frame, Home)
    frame:SetFrameStrata("HIGH")
    if frame.EnableMouse then frame:EnableMouse(false) end
    text = frame:CreateFontString(nil, "OVERLAY")
    text:SetFont(STANDARD_TEXT_FONT, M.db.size, "OUTLINE")
    text:SetPoint("CENTER")
    frame:Hide()
end

local function Place()
    if not frame then return end
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, M.db.y)
    ns.Stack("under", frame, Home)
    text:SetFont(STANDARD_TEXT_FONT, M.db.size, "OUTLINE")
end

local function Update()
    local line, now = Read()
    if sample then line, now = sample, rank end
    if line then
        Build()
        if line ~= shown then text:SetText(line) end
        frame:Show()
    elseif frame then
        frame:Hide()
    end
    if not sample then
        if now > rank and now >= 2 and M.db.sound and GetTime() - soundAt >= SOUND_GAP then
            soundAt = GetTime()
            PlayIt()
        end
        rank = now
    end
    shown = line
end

local function Safe()
    local ok, err = pcall(Update)
    if not ok then M.err = tostring(err) end
end

-- Threat on a friend's target has no event of its own, and the standing on other mobs is not
-- always announced: read four times a second while a fight is on, and not at all otherwise.
local function Tick()
    Safe()
    if fighting and M.on then
        C_Timer.After(TICK, Tick)
    else
        ticking = false
    end
end
local function Start()
    if ticking then return end
    ticking = true
    Tick()
end

function M:Init()
    for k, v in pairs(DEFAULTS) do
        if type(M.db[k]) ~= type(v) then M.db[k] = v end
    end
    local ev = CreateFrame("Frame")
    for _, name in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_TARGET_CHANGED", "PLAYER_ENTERING_WORLD", "GROUP_ROSTER_UPDATE" }) do
        pcall(ev.RegisterEvent, ev, name)
    end
    pcall(ev.RegisterUnitEvent, ev, "UNIT_THREAT_LIST_UPDATE", "target")
    pcall(ev.RegisterUnitEvent, ev, "UNIT_THREAT_SITUATION_UPDATE", "player")
    ev:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_DISABLED" then
            fighting = true
            Start()
        else
            if event == "PLAYER_REGEN_ENABLED" then fighting = false end
            Safe()
        end
    end)
    fighting = InCombatLockdown() and true or false
    if fighting then Start() end
end

function M:Toggled()
    if M.on and fighting then Start() else Safe() end
end

function M:Status()
    return ("your target's threat: %s; other mobs: %s"):format(can.target or "not read yet", can.others or "not read yet")
end

local function Sample()
    sample = ORANGE .. "Threat 93%|r"
    Safe()
    if M.db.sound then PlayIt() end
    C_Timer.After(5, function() sample = nil; Safe() end)
end

-- For a tweak that shows every warning at once to place them: shown until it is put away, with no sound and nothing said.
function M.Sample(on)
    sample = on and (ORANGE .. "Threat 93%|r") or nil
    Safe()
end

function M:Command(rest)
    local word = (rest or ""):lower():match("^(%S*)")
    if word == "test" then
        Sample()
    else
        ns.say("threat warning: " .. M:Status() .. ".")
        ns.say(("shows from %d%%, sound %s from %d%%. /pt threatwarn test"):format(M.db.showAt, M.db.sound and ("\"" .. M.db.soundName .. "\"") or "off", M.db.soundAt))
    end
end

M._test = { Update = Update, Shown = function() return shown end, Rank = function() return rank end, can = can }

M.name = "Threat warning"
M.desc = "One line by your character as you get close to pulling: \"Threat 85%\" in yellow, orange with a sound from 90%, and AGGRO in pink once the mob is on you. 100% is the point where it turns to you. It also warns when you are above the tank on a mob you are not targeting. In combat, grouped, inside a dungeon or raid; nothing shows below the first line."
M.options = {
    { type = "slider", label = "Show from (% of the way to pulling)", min = 30, max = 100, step = 5,
      tip = "Below this the line stays hidden. 100% is the point where the mob turns to you.",
      get = function() return M.db.showAt end, set = function(v) M.db.showAt = v; Safe() end },
    { type = "toggle", label = "Sound as it gets close",
      tip = "Plays when the line turns orange or says AGGRO. Never while it holds or eases, and at most once in three seconds.",
      get = function() return M.db.sound end, set = function(v) M.db.sound = v and true or false end },
    { type = "slider", label = "Orange, and the sound, from (%)", min = 50, max = 100, step = 5,
      get = function() return M.db.soundAt end, set = function(v) M.db.soundAt = v; Safe() end },
    { type = "choice", label = "Sound", values = SOUNDS, tip = "The game's own sounds. Picking one plays it.",
      get = function() return KIT[M.db.soundName] and M.db.soundName or "warning" end,
      set = function(v) if KIT[v] then M.db.soundName = v; PlayIt() end end },
    { type = "slider", label = "Height (from screen centre)", min = -400, max = 400, step = 5,
      get = function() return M.db.y end, set = function(v) M.db.y = v; Build(); Place() end },
    { type = "slider", label = "Text size", min = 12, max = 40, step = 1,
      get = function() return M.db.size end, set = function(v) M.db.size = v; Build(); Place() end },
    { type = "toggle", label = "In the open world too",
      tip = "Off: only inside a dungeon or raid. On: anywhere you are in a group or have a pet out.",
      get = function() return M.db.everywhere == true end, set = function(v) M.db.everywhere = v or nil; Safe() end },
    { type = "button", label = "Show a sample for 5 seconds", func = Sample },
}
