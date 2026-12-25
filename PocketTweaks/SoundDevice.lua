-- Sound follows your output device.
--
-- When Windows moves its sound to another device (headphones plugged in, a headset switched on),
-- the game carries on playing to the old one until its sound is restarted. This restarts it for
-- you when the game reports that the list of devices has changed.
--
-- It only helps while the game's own output is set to "System default": set to one named device,
-- the game stays on that device whatever Windows does. The tweak never changes that setting by
-- itself. The state line says when it is in the way, and a button sets it for you.
--
-- It does nothing during a cinematic, for the first seconds after logging in, or straight after
-- its own restart (a restart can make the game report its devices again).
--
-- The behaviour is Leatrix Plus's "Keep audio synced"; the code is this addon's own.
--
--     /pt sound            the state
--     /pt sound restart    restart the game's sound now
--     /pt sound default    set the game's output to System default

local ADDON, ns = ...
local M = ns.Module("sound", "Sound follows your output device")

local CVAR = "Sound_OutputDriverIndex"      -- "0" is System default
local QUIET_AFTER_LOGIN, QUIET_AFTER_RESTART, WAIT = 15, 5, 1
local restarts, quietUntil, pending, listening, note = 0, 0, false, false, nil

local function Output()
    local get = (C_CVar and C_CVar.GetCVar) or GetCVar
    local ok, v = pcall(get, CVAR)
    return ok and v ~= nil and tostring(v) or nil
end

local function InCinematic()
    return (CinematicFrame and CinematicFrame:IsShown()) or (MovieFrame and MovieFrame:IsShown()) or false
end

local function Restart()
    if type(Sound_GameSystem_RestartSoundSystem) ~= "function" then
        note = "inactive: this client has no call to restart its sound"
        return false
    end
    local ok, err = pcall(Sound_GameSystem_RestartSoundSystem)
    if not ok then note = "the restart failed: " .. tostring(err) return false end
    restarts = restarts + 1
    quietUntil = GetTime() + QUIET_AFTER_RESTART
    return true
end

local function DevicesChanged()
    if not M.on or pending or GetTime() < quietUntil then return end
    pending = true
    C_Timer.After(WAIT, function()          -- the game often reports a change several times over
        pending = false
        if M.on and Output() == "0" and not InCinematic() then Restart() end
    end)
end

local function UseDefault()
    local now = Output()
    if now == "0" then return end
    if now and M.db.was == nil then M.db.was = now end
    local set = (C_CVar and C_CVar.SetCVar) or SetCVar
    pcall(set, CVAR, "0")
    Restart()
end

function M:Init()
    local ev = CreateFrame("Frame")
    listening = pcall(ev.RegisterEvent, ev, "VOICE_CHAT_OUTPUT_DEVICES_UPDATED")
    ev:SetScript("OnEvent", DevicesChanged)
    quietUntil = GetTime() + QUIET_AFTER_LOGIN
end

function M:Status()
    if note then return note end
    if not listening then return "inactive: this client does not report a change of sound device" end
    if Output() ~= "0" then return "inactive: the game's output is set to one device. Set it to System default (button below)" end
    return "following the system default, " .. restarts .. (restarts == 1 and " restart" or " restarts") .. " this session"
end

function M:Command(rest)
    local word = (rest or ""):lower()
    if word:match("^restart") then
        if Restart() then ns.say("sound: restarted.") else ns.say("sound: " .. tostring(note)) end
    elseif word:match("^default") then
        UseDefault()
        ns.say("sound: the game's output is " .. (Output() == "0" and "System default." or "unchanged, the game did not take the setting."))
    else
        ns.say("sound: " .. M:Status() .. ". /pt sound restart | default")
    end
end

M.name = "Follow the sound device"
M.desc = "When Windows switches to another sound device (headphones plugged in, a headset switched on), the game's sound is restarted so that it follows. Needs the game's output set to System default, under Options, Audio."
M.options = {
    { type = "button", label = "Use the system default device", tip = "Sets the game's sound output to System default and restarts its sound. Needed once, and only if the state line asks for it.",
      func = UseDefault },
    { type = "button", label = "Restart the sound now", tip = "For when the sound is on the wrong device and the game did not notice.",
      func = function() Restart() end },
}
