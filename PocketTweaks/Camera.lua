-- Camera: zoom out as far as the game allows.
--
-- The game keeps how far the camera may pull back in one setting, cameraDistanceMaxZoomFactor, and
-- its own slider stops short of what the setting can hold. Which top value Forever takes is not
-- known from outside the game (4 as in Classic, or 2.6 as in retail), so this asks for 4, reads
-- back what the game kept, and asks for 2.6 if that was not 4. The state line shows the result.
--
-- It is set again each time you enter the world, since the game's own options can put it back.
-- Switching the tweak off restores the value from before it was first switched on.
--
-- Leatrix Plus has the same tweak ("Max camera zoom", fixed at 2.6); the code is this addon's own.
--
--     /pt camera          the state
--     /pt camera out      pull the camera all the way back now

local ADDON, ns = ...
local M = ns.Module("camera", "Camera: zoom out as far as the game allows")

local CVAR = "cameraDistanceMaxZoomFactor"
local WANTED = { 4, 2.6 }                   -- 4 first; 2.6 if the game keeps nothing above it
local got, waiting, note

local function Read()
    local get = (C_CVar and C_CVar.GetCVar) or GetCVar
    local ok, v = pcall(get, CVAR)
    return ok and tonumber(v) or nil
end

local function Write(v)
    local set = (C_CVar and C_CVar.SetCVar) or SetCVar
    return pcall(set, CVAR, tostring(v))
end

local function Apply()
    if not M.on then return end
    if InCombatLockdown and InCombatLockdown() then waiting = true return end      -- some settings are locked in a fight
    waiting = false
    local before = Read()
    if before == nil then note = "inactive: this client has no camera distance setting" return end
    if M.db.was == nil then M.db.was = before end
    Write(WANTED[1])
    got = Read()
    if not (got and got > WANTED[2] + 0.01) then        -- not kept, and not held at some limit of the game's above 2.6
        Write(WANTED[2])
        got = Read()
    end
    note = nil
end

local function Restore()
    local was = tonumber(M.db.was)
    if not was then
        local def = C_CVar and C_CVar.GetCVarDefault
        local ok, v = pcall(def or function() end, CVAR)
        was = ok and tonumber(v) or nil
    end
    if was then Write(was) end
    M.db.was = nil
    got = nil
end

local function ZoomOut()
    if type(CameraZoomOut) == "function" then pcall(CameraZoomOut, 50) end
end

function M:Init()
    local ev = CreateFrame("Frame")
    ev:RegisterEvent("PLAYER_ENTERING_WORLD")
    ev:RegisterEvent("PLAYER_REGEN_ENABLED")
    ev:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_ENABLED" and not waiting then return end
        Apply()
    end)
    if IsLoggedIn and IsLoggedIn() then Apply() end
end

function M:Toggled()
    if M.on then Apply() else Restore() end
end

function M:Status()
    if note then return note end
    if waiting then return "waiting for the fight to end" end
    local now = Read()
    if not now then return "inactive: this client has no camera distance setting" end
    if not got then return ("the game's limit is %s"):format(tostring(now)) end
    local s = ("limit set to %s"):format(tostring(now))
    if now < WANTED[1] - 0.01 then s = s .. (", the most the game takes (asked for %s)"):format(tostring(WANTED[1])) end
    return s
end

function M:Command(rest)
    if (rest or ""):lower():match("^out") then
        ZoomOut()
    else
        ns.say("camera: " .. M:Status() .. ". /pt camera out")
    end
end

M.name = "Camera distance"
M.desc = "Lets the camera pull back as far as the game allows, further than the game's own slider goes. Scroll out as usual once it is on. Switching it off puts the old limit back."
M.options = {
    { type = "button", label = "Pull the camera all the way back", func = ZoomOut },
}
