-- "+Combat" as a fight starts and "-Combat" as it ends.
--
-- Two short words above the middle of the screen: near-white as you enter combat, grey as you leave it, each
-- fading out. Leaving is the one that matters: it is the moment you can drink, mount or change gear, and the game marks it with nothing.
--
--     /pt combatsay                   the state
--     /pt combatsay enter off         without the +Combat (on brings it back); leave off likewise
--     /pt combatsay test | move | reset | size 14 | hold 2.5

local _, ns = ...
local M = ns.Module("combatsay", "Says +Combat and -Combat as a fight starts and ends")

local line
local listener

local function Say(entering)
    if entering then
        if M.db.enter ~= false then line:Show("+Combat", nil, 0.95, 0.95, 0.95) end
    elseif M.db.leave ~= false then
        line:Show("-Combat", nil, 0.62, 0.62, 0.62)
    end
end

function M:Init()
    line = ns.Line(M, { name = "PocketTweaksCombatSay", at = { "CENTER", 0, 54 }, size = 14, hold = 2.5,
                        sample = function() Say(true); C_Timer.After(1.5, function() Say(false) end) end })
    listener = CreateFrame("Frame")
    listener:SetScript("OnEvent", function(_, event) if M.on then Say(event == "PLAYER_REGEN_DISABLED") end end)
    self:Toggled()
end

-- The two events are listened for only while the tweak is on.
function M:Toggled()
    if not listener then return end
    if M.on then
        listener:RegisterEvent("PLAYER_REGEN_DISABLED")
        listener:RegisterEvent("PLAYER_REGEN_ENABLED")
    else
        listener:UnregisterEvent("PLAYER_REGEN_DISABLED")
        listener:UnregisterEvent("PLAYER_REGEN_ENABLED")
        line:Hide()
    end
end

function M:Status()
    if not M.on then return nil end
    local which = (M.db.enter ~= false and M.db.leave ~= false) and "both" or M.db.enter ~= false and "+Combat only" or M.db.leave ~= false and "-Combat only" or "neither"
    return which .. ", " .. line.shown .. " shown this session"
end

function M:Command(rest)
    local word, more = (rest or ""):lower():match("^(%S*)%s*(.-)%s*$")
    if (word == "enter" or word == "leave") and (more == "on" or more == "off") then
        if more == "on" then M.db[word] = nil else M.db[word] = false end
    elseif line:Command(word, more) then
        return
    end
    ns.say("combatsay: " .. (M.on and "on, " .. M:Status() or "off") .. ". enter | leave on or off, test, move, reset, size 14, hold 2.5")
end

M.name = "+Combat and -Combat"
M.desc = "Two short words above the middle of the screen: +Combat as a fight starts, -Combat in grey the moment it ends and you can drink, mount or change gear."
M.group = "combat"
M.options = {
    { type = "toggle", label = "+Combat as a fight starts", get = function() return M.db.enter ~= false end, set = function(on) M.db.enter = on and true or false end },
    { type = "toggle", label = "-Combat as it ends", get = function() return M.db.leave ~= false end, set = function(on) M.db.leave = on and true or false end },
}
function M:BuildOptions() if #M.options == 2 then line:Options(M.options) end end

M._test = { Line = function() return line end, Listener = function() return listener end }
