-- Guild names in the open: shown out in the world, hidden in instances, with no switch to remember.
--
-- The game has one setting for the guild names under players' names (UnitNamePlayerGuild), on or off wherever
-- you are. This switches it as you go through a loading screen: on out in the world, off in a dungeon, a raid
-- or a battleground, where they only add to the pile over a pack.
--
-- Another addon may hold a copy of the same setting and put it back at every loading screen, so whoever has
-- asked to be told is told (ns.Agree in Core.lua), and the setting is looked at again a few seconds after a
-- loading screen. What the setting was before this tweak first touched it is remembered and put back when the
-- tweak is switched off.
--
--     /pt guildnames           the state
--     /pt guildnames on | off

local _, ns = ...
local M = ns.Module("guildnames", "Guild names out in the world, none in dungeons and raids")

local NAME, AGAIN = "UnitNamePlayerGuild", 3
local pending

local Get = (C_CVar and C_CVar.GetCVar) or GetCVar
local Set = (C_CVar and C_CVar.SetCVar) or SetCVar

local function Read()
    local ok, v = pcall(Get, NAME)
    return ok and ns.plain(v) and v ~= nil and tostring(v) or nil
end

local function Write(value)
    if Read() ~= value then pcall(Set, NAME, value) end
    ns.Agree(NAME, value)
end

local function Apply()
    if InCombatLockdown() then pending = true return end
    pending = false
    local now = Read()
    if not now then return end                       -- this client has no such setting
    if not M.on then
        if M.db.was ~= nil then Write(M.db.was) end
        M.db.was = nil
        return
    end
    if M.db.was == nil then M.db.was = now end
    Write(ns.Inside() and "0" or "1")
end

function M:Init()
    local ev = CreateFrame("Frame")
    ev:RegisterEvent("PLAYER_ENTERING_WORLD")
    ev:RegisterEvent("PLAYER_REGEN_ENABLED")
    ev:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_ENABLED" and not pending then return end
        Apply()
        if event == "PLAYER_ENTERING_WORLD" then C_Timer.After(AGAIN, Apply) end
    end)
end

function M:Toggled()
    Apply()
end

function M:Status()
    if not Read() then return "inactive: this client has no setting for guild names" end
    if not M.on then return nil end
    if pending then return "waits for the fight to end" end
    return ns.Inside() and "hidden in here" or "shown out here"
end

function M:Command()
    local s = M:Status()
    ns.say("guildnames: " .. (M.on and "on" or "off") .. (s and (", " .. s) or "") .. ". /pt guildnames on | off")
end

M.name = "Guild names in the open"
M.group = "world"
M.desc = "Shows the guild under a player's name out in the world, and hides it in dungeons, raids and battlegrounds. The game has one switch for both; this flips it as you go through a loading screen."
M.options = {
    { type = "note", label = "Switch it off in the list on the left and guild names go back to what they were before." },
}
