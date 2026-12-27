-- Leyline: keeps your Attuned buff from quietly running out.
--
-- High Order Skyborne get Read Leyline (spell 1259705). Used next to a
-- leyline it leaves Attuned (buff 1259691) for an hour, which doubles what
-- Read Leyline restores. This module does two things:
--
--  1. Reminds you when Attuned is running low (20 minutes left by default),
--     again at 5 minutes, and when it has gone. Each reminder names the
--     nearest known leyline spot in the zone you are in.
--  2. Tells you when an active leyline is close by and a refresh is worth it:
--     Attuned has less than 30 minutes left (by default), or is not on you.
--
-- Knowing how long is left: the buff is read whenever your auras change and
-- the game allows it (out of combat). The expiry is then kept as a clock
-- time, so the countdown carries on through fights, deaths and reloads.
--
-- Knowing a leyline is close: that comes from the Skyborne Leyline &
-- Convergence Marker addon, which scans the minimap for leyline blips. A
-- blip only shows while the leyline is up, so each one it reports is an
-- active leyline within minimap range. Without that addon (or with its
-- minimap scan switched off) part 2 is idle and part 1 still works. Its list
-- of known spots is where the "nearest known spot" comes from; a known spot
-- is a place leylines appear, with no promise one is up right now.
--
-- Nothing is shown in combat: a reminder waits for the fight to end.
--
--     /pt leyline          state
--     /pt leyline test     show both notices

local ADDON, ns = ...
local M = ns.Module("leyline", "Leyline: reminds you to refresh Attuned")
M.name = "Leyline reminder"
M.desc = "Reminds you when your Attuned buff is running low, and tells you when an active leyline is close enough to refresh it. The second part needs the Skyborne Leyline & Convergence Marker addon."

local ATTUNED, READ = 1259691, 1259705
local FULL = 3600
local DEFAULTS = { remind = 20, near = 30, sound = true, y = -150 }
local LAST_CALL = 5 * 60        -- the second reminder
local NODE_GAP = 10 * 60        -- the same leyline is announced again only after this long
local ANY_GAP = 45              -- and never two announcements closer than this
local SOUND = "Interface\\AddOns\\" .. ADDON .. "\\Sounds\\chirp.ogg"
local COLOUR = "|cffc58cff"

local GetTime, floor, sqrt = GetTime, math.floor, math.sqrt
local frame, waiting                      -- the notice; one held back by combat
local lastNear, nearSeen = -1000, {}
local hooked, readNote = false, "not read yet"

local function Opt(k)
    local v = M.db[k]
    if v == nil then return DEFAULTS[k] end
    return v
end

local function Now()
    return (GetServerTime and GetServerTime()) or time()
end

-- this character's record: expires (clock time), seen (has ever been Attuned), told (reminders given for this expiry)
local function Char()
    local guid = UnitGUID("player") or "?"
    M.db.chars = M.db.chars or {}
    local c = M.db.chars[guid]
    if not c then c = {}; M.db.chars[guid] = c end
    return c
end

local function Left()
    local c = Char()
    if not c.expires then return nil end
    return c.expires - Now()
end

local function CanRead()
    if Char().seen then return true end
    return ns.Knows(READ)
end

---------------------------------------------------------------------------
-- Where things are
---------------------------------------------------------------------------
local function World(mapID, x, y)
    if not (C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return nil end
    local ok, _, pos = pcall(C_Map.GetWorldPosFromMapPos, mapID, CreateVector2D(x, y))
    if ok and pos and ns.plain(pos.x) and type(pos.x) == "number" then return pos.x, pos.y end
end

local function Player()
    if not (C_Map and C_Map.GetBestMapForUnit) then return nil end
    local ok, mapID = pcall(C_Map.GetBestMapForUnit, "player")
    if not ok or type(mapID) ~= "number" then return nil end
    local ok2, pos = pcall(C_Map.GetPlayerMapPosition, mapID, "player")
    if not ok2 or not pos or not ns.plain(pos.x) or type(pos.x) ~= "number" then return nil end
    return mapID, pos.x, pos.y
end

local COMPASS = { "north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west" }
-- yards and compass direction from you to a map point, or nil where the game will not say
local function Bearing(mapID, x, y)
    local pm, px, py = Player()
    if pm ~= mapID then return nil end
    local ax, ay = World(mapID, px, py)
    local bx, by = World(mapID, x, y)
    if not (ax and bx) then return nil end
    local north, east = bx - ax, -(by - ay)          -- world x runs north, world y runs west
    local yards = sqrt(north * north + east * east)
    local turn = math.deg(math.atan2(east, north)) % 360
    return yards, COMPASS[floor((turn + 22.5) / 45) % 8 + 1]
end

local function Where(mapID, x, y)
    local yards, dir = Bearing(mapID, x, y)
    if not yards then return nil end
    if yards < 15 then return "right here", yards end
    return ("%d yd %s"):format(floor(yards / 10 + 0.5) * 10, dir), yards
end

-- the nearest place in this zone where leylines are known to appear
local function NearestKnown()
    local data = type(SLLCM_Data) == "table" and SLLCM_Data.LeyLines
    local mapID = Player()
    local list = data and mapID and data[mapID]
    if type(list) ~= "table" then return nil end
    local best, bestYards
    for i = 1, #list do
        local p = list[i]
        if type(p) == "table" and type(p[1]) == "number" and type(p[2]) == "number" then
            local text, yards = Where(mapID, p[1], p[2])
            if text and (not bestYards or yards < bestYards) then best, bestYards = text, yards end
        end
    end
    return best
end

---------------------------------------------------------------------------
-- The notice
---------------------------------------------------------------------------
local function Build()
    if frame then return end
    frame = CreateFrame("Frame", "PocketTweaksLeyline", UIParent)
    frame:SetSize(700, 60)
    frame:SetFrameStrata("HIGH")
    if frame.EnableMouse then frame:EnableMouse(false) end
    frame.title = frame:CreateFontString(nil, "OVERLAY")
    frame.title:SetFont(STANDARD_TEXT_FONT, 22, "OUTLINE")
    frame.title:SetPoint("TOP", frame, "TOP", 0, 0)
    frame.detail = frame:CreateFontString(nil, "OVERLAY")
    frame.detail:SetFont(STANDARD_TEXT_FONT, 15, "OUTLINE")
    frame.detail:SetPoint("TOP", frame.title, "BOTTOM", 0, -4)
    frame.detail:SetTextColor(1, 1, 1)
    frame:Hide()
    frame:SetScript("OnUpdate", function(self)
        local left = (self.till or 0) - GetTime()
        if left <= 0 then self:Hide() return end
        self:SetAlpha(left < 1.5 and left / 1.5 or 1)
    end)
end

local function Place()
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, tonumber(Opt("y")) or DEFAULTS.y)
    ns.Stack("under", frame, function() return (tonumber(Opt("y")) or DEFAULTS.y) == DEFAULTS.y and DEFAULTS.y or nil end)
end

local function Show(title, detail)
    Build()
    Place()
    frame.title:SetText(COLOUR .. title .. "|r")
    frame.detail:SetText(detail or "")
    frame.till = GetTime() + 9
    frame:SetAlpha(1)
    frame:Show()
    if Opt("sound") then pcall(PlaySoundFile, SOUND, "Master") end
    ns.say(title .. (detail and detail ~= "" and (" " .. detail) or ""))
end

-- now, or as soon as the fight is over
local function Notify(title, detail)
    if InCombatLockdown and InCombatLockdown() then
        waiting = { title = title, detail = detail, at = GetTime() }
        return
    end
    Show(title, detail)
end

local function Minutes(seconds)
    local m = floor(seconds / 60 + 0.5)
    if m <= 1 then return "under a minute" end
    return m .. " min"
end

local function ReadReady()
    local ok, cd = pcall(function() return C_Spell and C_Spell.GetSpellCooldown and C_Spell.GetSpellCooldown(READ) end)
    if not ok or type(cd) ~= "table" then return nil end
    local s, d = cd.startTime, cd.duration
    if not (ns.plain(s) and ns.plain(d)) or type(s) ~= "number" or type(d) ~= "number" or d <= 2 then return nil end
    local left = s + d - GetTime()
    if left > 3 then return ("Read Leyline is ready in %d:%02d."):format(floor(left / 60), floor(left % 60)) end
end

---------------------------------------------------------------------------
-- Reading the buff
---------------------------------------------------------------------------
-- "up" with the game-time it ends (or nil where that is hidden), "none", or nil when the game will not say
local function ReadAura()
    local A = C_UnitAuras
    if not A then return nil end
    local function ends(a)
        local e = a.expirationTime
        if ns.plain(e) and type(e) == "number" and e > 0 then return e end
    end
    if A.GetPlayerAuraBySpellID then
        local ok, a = pcall(A.GetPlayerAuraBySpellID, ATTUNED)
        if ok and type(a) == "table" then return "up", ends(a) end
    end
    -- nil there can mean "absent" or "not telling": walk the buff list, which settles it when it is readable
    if not A.GetAuraDataByIndex then return nil end
    for i = 1, 80 do
        local ok, a = pcall(A.GetAuraDataByIndex, "player", i, "HELPFUL")
        if not ok then return nil end
        if type(a) ~= "table" then return "none" end
        if not ns.plain(a.spellId) then return nil end
        if a.spellId == ATTUNED then return "up", ends(a) end
    end
    return "none"
end

local function Sync()
    local c = Char()
    local state, ends = ReadAura()
    if state == "up" then
        c.seen = true
        local was = c.expires
        if ends then
            c.expires = floor(Now() + (ends - GetTime()) + 0.5)
        elseif not was or was <= Now() then
            c.expires = Now() + FULL          -- on you, length hidden: a fresh hour is the best guess
        end
        -- refreshed (noticeably later than before): the reminders start over
        if not was or c.expires - was > 60 then c.told = nil end
        readNote = "read"
    elseif state == "none" then
        if not (InCombatLockdown and InCombatLockdown()) then
            -- gone early (a raid entrance strips it): no reminders owed for it
            -- run out by itself (a few seconds either way): the time stays for Check, which says so and clears it
            if c.expires and c.expires - Now() > 5 then
                c.told = 3
                c.expires = nil
            elseif c.expires then
                c.expires = math.min(c.expires, Now())
            end
        end
        readNote = "read"
    else
        readNote = "hidden just now (in combat?), counting from the last reading"
    end
end

---------------------------------------------------------------------------
-- 1. Running low
---------------------------------------------------------------------------
local function Check()
    if not M.on then return end
    local c = Char()
    if not c.expires then return end
    local left = c.expires - Now()
    local told = c.told or 0
    local stage
    if left <= 0 then stage = 3
    elseif left <= LAST_CALL then stage = 2
    elseif left <= (tonumber(Opt("remind")) or DEFAULTS.remind) * 60 then stage = 1 end
    if not stage or stage <= told then
        if left <= 0 then c.expires = nil end
        return
    end
    if InCombatLockdown and InCombatLockdown() then return end       -- next check, after the fight
    c.told = stage
    local spot = NearestKnown()
    local tail = spot and ("Nearest known leyline spot: " .. spot .. ".") or ""
    if stage == 3 then
        c.expires = nil
        Notify("Attuned has run out", tail)
    else
        Notify("Attuned: " .. Minutes(left) .. " left", tail)
    end
end

---------------------------------------------------------------------------
-- 2. An active leyline close by
---------------------------------------------------------------------------
local function OnSighting(mapID, x, y)
    if not M.on or type(mapID) ~= "number" or type(x) ~= "number" or type(y) ~= "number" then return end
    if not CanRead() then return end
    local left = Left()
    local limit = (tonumber(Opt("near")) or DEFAULTS.near) * 60
    if left and left > limit then return end
    local now = GetTime()
    local key = mapID .. ":" .. floor(x * 200 + 0.5) .. ":" .. floor(y * 200 + 0.5)
    if now - lastNear < ANY_GAP or (nearSeen[key] and now - nearSeen[key] < NODE_GAP) then return end
    lastNear, nearSeen[key] = now, now
    local where = Where(mapID, x, y)
    local title = "Leyline nearby" .. (where and (": " .. where) or "")
    local detail = (left and left > 0) and ("Attuned has " .. Minutes(left) .. " left. Worth a refresh.") or "You are not Attuned. Read Leyline here."
    local cd = ReadReady()
    if cd then detail = detail .. " " .. cd end
    Notify(title, detail)
end

local function HookMarker()
    if hooked or type(SLLCM_ReportSighting) ~= "function" then return end
    hooked = true
    hooksecurefunc("SLLCM_ReportSighting", function(mapID, x, y)
        local ok, err = pcall(OnSighting, mapID, x, y)
        if not ok then M.err = tostring(err) end
    end)
end

---------------------------------------------------------------------------

local tick

function M:Init()
    for k, v in pairs(DEFAULTS) do if M.db[k] == nil then M.db[k] = v end end
    local ev = CreateFrame("Frame")
    pcall(ev.RegisterUnitEvent, ev, "UNIT_AURA", "player")
    ev:RegisterEvent("PLAYER_LOGIN")
    ev:RegisterEvent("PLAYER_ENTERING_WORLD")
    ev:RegisterEvent("PLAYER_REGEN_ENABLED")
    local pending
    local function Later()
        pending = nil
        if not M.on then return end
        local ok, err = pcall(Sync)
        if not ok then M.err = tostring(err) end
    end
    ev:SetScript("OnEvent", function(_, event)
        if not M.on and event ~= "PLAYER_LOGIN" then return end
        if event == "UNIT_AURA" then
            -- auras change many times a second in a fight and the reading there settles nothing: it is read once
            -- a frame at most, out of a fight, and again as the fight ends
            if pending or (InCombatLockdown and InCombatLockdown()) then return end
            if C_Timer and C_Timer.After then pending = true; C_Timer.After(0, Later) return end
        end
        local ok, err = pcall(function()
            if event == "PLAYER_LOGIN" then HookMarker() end
            if not M.on then return end            -- switched off: nothing is read and no record is made
            Sync()
            if event == "PLAYER_REGEN_ENABLED" and waiting then
                local w = waiting
                waiting = nil
                if M.on and GetTime() - w.at < 120 then Show(w.title, w.detail) end
            end
        end)
        if not ok then M.err = tostring(err) end
    end)
    tick = CreateFrame("Frame")
    M:Toggled()
end

-- The buff's time is looked at every five seconds, and only while this is on: switched off, nothing of it runs.
local acc = 0
local function Every(_, dt)
    acc = acc + dt
    if acc < 5 then return end
    acc = 0
    local ok, err = pcall(Check)
    if not ok then M.err = tostring(err) end
end
function M:Toggled()
    if tick then tick:SetScript("OnUpdate", M.on and Every or nil) end
    if M.on and tick then pcall(Sync) end
end

function M:Status()
    local left = Left()
    local s
    if left and left > 0 then s = "Attuned, " .. Minutes(left) .. " left"
    elseif CanRead() then s = "not Attuned"
    else s = "idle: this character has not been Attuned" end
    local marker
    if not hooked then marker = "nearby leylines: off (Skyborne Leyline & Convergence Marker not loaded)"
    elseif type(SLLCM_MinimapDetection) == "function" and not SLLCM_MinimapDetection() then marker = "nearby leylines: off (the marker's minimap scan is not running)"
    else marker = "nearby leylines: watching" end
    return s .. "; " .. marker .. "; buff " .. readNote
end

local function Test()
    Show("Attuned: 20 min left", "Nearest known leyline spot: " .. (NearestKnown() or "340 yd north-west") .. ".")
    C_Timer.After(4, function() if M.on then Show("Leyline nearby: 120 yd east", "Attuned has 24 min left. Worth a refresh.") end end)
end

function M:Command(rest)
    if (rest or ""):lower():match("^test") then Test() return end
    ns.say("leyline: " .. M:Status() .. ". /pt leyline test")
end

M.options = {
    { type = "button", label = "Show both notices", func = Test },
    { type = "slider", label = "Remind me with this many minutes left", min = 5, max = 45, step = 5,
      get = function() return Opt("remind") end, set = function(v) M.db.remind = v; Char().told = nil end },
    { type = "slider", label = "Near a leyline, suggest a refresh below (minutes)", min = 10, max = 55, step = 5,
      get = function() return Opt("near") end, set = function(v) M.db.near = v end },
    { type = "slider", label = "Height (from screen centre)", min = -400, max = 400, step = 10,
      get = function() return Opt("y") end, set = function(v) M.db.y = v; if frame then Place() end end },
    { type = "toggle", label = "Sound", get = function() return Opt("sound") end, set = function(v) M.db.sound = v end },
}

M._test = { Sync = Sync, Check = Check, OnSighting = OnSighting, Char = Char, Frame = function() return frame end, Hook = HookMarker }
