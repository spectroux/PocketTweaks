-- Hitch log: notes each frame that took far too long, and which addons were slow in it.
--
-- /pt perf gives averages over a session, which hide a stutter. This watches the time between
-- frames and, when one takes much longer than usual, asks the game's addon profiler what each
-- addon spent in that frame and writes a line:
--     23:41:07  180 ms  addons 151 ms: TradeSkillMaster 140, Baganator 8  in Elwynn Forest    an addon did it
--     23:44:52  210 ms  addons 2 ms  in Stormwind City                                        no addon did
-- The second kind matters as much as the first: a long frame in which the addons were quick is
-- the game, the graphics card or something else on the PC, and no addon change will cure it.
--
-- A long frame is one over the limit (100 ms unless you change it) and over three times the
-- usual frame of the last few seconds, so a game window held to a few frames a second in the
-- background does not fill the log. Loading screens and the first seconds after one are left out.
--
-- What it costs: a few sums each frame, and every five seconds one count read for each loaded
-- addon. The per-addon detail is read only when a long frame has just happened.
--
-- Each line also says which zone you were in, and /pt hitch counts the lines by zone, to tell a
-- fault of one place (a capital city, say) from one that follows you everywhere.
--
-- Each line ends with the usual frame just before it, and says so when that was the rate
-- the game holds a window in the background to: a long frame in a window you were not looking at.
--
-- The log is kept in the saved settings (the newest 80), so it can be read after a /reload.
--
--     /pt hitch            a summary and the last ten
--     /pt hitch all        every line kept
--     /pt hitch freezes    the freezes of 3 seconds or more, kept apart (the newest 60)
--     /pt hitch clear      empty the log
--     /pt hitch limit 80   the limit in ms (50 to 500)

local ADDON, ns = ...
local M = ns.Module("hitch", "Hitch log: notes each long frame and the addons that were slow in it")

local KEEP, DEFAULT_LIMIT, TIMES_USUAL = 80, 100, 3
local FREEZE, KEEP_FREEZES = 3000, 60       -- ms: a frame this long is a freeze, kept apart (the newest 60)
local QUIET_AFTER_LOAD, BASELINE_EVERY, NAMES_EVERY = 8, 5, 60
local SHOW_FROM = 5                     -- ms: an addon under this in the long frame is not named
local usual, quietUntil, sinceBase, sinceNames = nil, 0, 0, 0
local names, base, session = {}, {}, 0
local driver

local function Num(fn, ...)
    if not fn then return nil end
    local ok, v = pcall(fn, ...)
    return ok and type(v) == "number" and ns.plain(v) and v or nil
end

local function Profiler()
    local P, E = C_AddOnProfiler, Enum and Enum.AddOnProfilerMetric
    if not (P and P.GetAddOnMetric and E) then return nil end
    if P.IsEnabled and not P.IsEnabled() then return nil end
    return P, E
end

local function Limit()
    local l = tonumber(M.db.limit) or DEFAULT_LIMIT
    return math.max(50, math.min(500, l))
end

local function LoadedNames()
    wipe(names)
    local A = C_AddOns
    if not (A and A.GetNumAddOns and A.GetAddOnInfo and A.IsAddOnLoaded) then return end
    for i = 1, A.GetNumAddOns() do
        local ok, name = pcall(A.GetAddOnInfo, i)
        if ok and type(name) == "string" and A.IsAddOnLoaded(name) then names[#names + 1] = name end
    end
end

-- How many frames over 50 ms each addon has had so far, to compare against at the next long frame.
local function Baseline(P, E)
    local key = E.CountTimeOver50Ms
    if not key then return end
    for _, name in ipairs(names) do base[name] = Num(P.GetAddOnMetric, name, key) or base[name] end
end

local function Record(ms)
    local P, E = Profiler()
    if not P then return end
    if #names == 0 then LoadedNames() end
    local slow, total = {}, nil
    local last, over = E.LastTime, E.CountTimeOver50Ms
    for _, name in ipairs(names) do
        local spent = last and Num(P.GetAddOnMetric, name, last) or 0
        local now = over and Num(P.GetAddOnMetric, name, over)
        local jumped = now and base[name] and now > base[name]
        if now then base[name] = now end
        if spent >= SHOW_FROM or jumped then slow[#slow + 1] = { n = name, ms = math.floor(spent + 0.5), over = jumped and true or nil } end
    end
    table.sort(slow, function(a, b) return a.ms > b.ms end)
    for i = #slow, 6, -1 do slow[i] = nil end
    if last and P.GetOverallMetric then total = Num(P.GetOverallMetric, last) end
    local okZone, zone = pcall(GetRealZoneText or function() end)
    if not (okZone and type(zone) == "string" and ns.plain(zone) and zone ~= "") then zone = nil end
    local log = M.db.log
    local line = { at = date and date("%d/%m %H:%M:%S") or "", ms = math.floor(ms + 0.5), addons = total and math.floor(total + 0.5) or nil,
                   slow = slow, fight = (InCombatLockdown and InCombatLockdown()) and true or nil, zone = zone }
    -- The usual frame just before, and whether that is the rate the game holds a window in the
    -- background to. With two clients open, a long frame in the one you are not looking at is one
    -- you never saw, and the log should tell those from the rest.
    if usual then
        line.usual = math.floor(usual + 0.5)
        local cap = tonumber(GetCVar and GetCVar("maxFPSBk"))
        if cap and cap > 0 and usual >= 850 / cap then line.bg = true end
    end
    log[#log + 1] = line
    while #log > KEEP do table.remove(log, 1) end
    -- A freeze of seconds is a different animal (a graphics card hanging shows as "Device Removed
    -- Reason: GPU Hung" in the game's Logs\gx.log). Those are kept in a
    -- list of their own, so that a busy evening of ordinary long frames does not push them out.
    if ms >= FREEZE then
        if type(M.db.freezes) ~= "table" then M.db.freezes = {} end
        local f = M.db.freezes
        f[#f + 1] = { at = line.at, ms = line.ms, addons = line.addons, zone = zone }
        while #f > KEEP_FREEZES do table.remove(f, 1) end
    end
    session = session + 1
end

local function OnUpdate(_, dt)
    if not M.on or type(dt) ~= "number" then return end
    local now = GetTime()
    if now < quietUntil then usual = nil return end
    local ms = dt * 1000
    if usual and ms >= usual * TIMES_USUAL and ms >= Limit() then          -- the cheaper test first: it fails on every ordinary frame
        local ok, err = pcall(Record, ms)
        if not ok then M.err = tostring(err) end
    end
    usual = usual and (usual + (math.min(ms, 1000) - usual) * 0.05) or ms          -- a slow-moving average of the frame time
    sinceBase, sinceNames = sinceBase + dt, sinceNames + dt
    if sinceNames >= NAMES_EVERY or #names == 0 then sinceNames = 0; LoadedNames() end
    if sinceBase >= BASELINE_EVERY then
        sinceBase = 0
        local P, E = Profiler()
        if P then Baseline(P, E) end
    end
end

function M:Init()
    if type(M.db.log) ~= "table" then M.db.log = {} end
    driver = CreateFrame("Frame")
    driver:RegisterEvent("PLAYER_ENTERING_WORLD")
    driver:RegisterEvent("PLAYER_LEAVING_WORLD")
    driver:SetScript("OnEvent", function() quietUntil = GetTime() + QUIET_AFTER_LOAD end)
    quietUntil = GetTime() + QUIET_AFTER_LOAD
    M:Toggled()
end

-- Frames are only watched while this is on: switched off, nothing of it runs.
function M:Toggled()
    if driver then driver:SetScript("OnUpdate", M.on and OnUpdate or nil) end
end

local function Line(h)
    local parts = {}
    -- "over 50": the game counted a frame of over 50 ms against the addon, though the time it gave for this frame was less
    for _, s in ipairs(h.slow or {}) do parts[#parts + 1] = s.n .. " " .. ((s.over and s.ms < 50) and "over 50" or s.ms) end
    local who = #parts > 0 and (": " .. table.concat(parts, ", ")) or ""
    return ("  %s  %d ms  addons %s%s%s%s%s%s"):format(h.at, h.ms, h.addons and (h.addons .. " ms") or "?", who,
        h.zone and ("  in " .. h.zone) or "", h.fight and "  (in combat)" or "",
        h.usual and ("  usual " .. h.usual .. " ms") or "", h.bg and "  (window in the background)" or "")
end

-- Where the long frames kept happened, most first: "Stormwind City 5, Elwynn Forest 1".
local function Places()
    local count, order = {}, {}
    for _, h in ipairs(M.db.log) do
        if h.zone then count[h.zone] = (count[h.zone] or 0) + 1 end
    end
    for zone, n in pairs(count) do order[#order + 1] = { z = zone, c = n } end
    table.sort(order, function(a, b) return a.c > b.c or (a.c == b.c and a.z < b.z) end)
    local parts = {}
    for i = 1, math.min(5, #order) do parts[i] = order[i].z .. " " .. order[i].c end
    return table.concat(parts, ", ")
end

-- Of the lines kept: how many, how many an addon caused (half the frame or more), and the addons named most.
local function Summary()
    local log, byAddon, addonMade = M.db.log, {}, 0
    for _, h in ipairs(log) do
        local made = h.addons and h.addons * 2 >= h.ms
        for _, s in ipairs(h.slow or {}) do
            byAddon[s.n] = (byAddon[s.n] or 0) + 1
            if s.over then made = true end
        end
        if made then addonMade = addonMade + 1 end
    end
    local order = {}
    for name, n in pairs(byAddon) do order[#order + 1] = { n = name, c = n } end
    table.sort(order, function(a, b) return a.c > b.c or (a.c == b.c and a.n < b.n) end)
    return #log, addonMade, order
end

local function Freezes()
    return type(M.db.freezes) == "table" and M.db.freezes or {}
end

function M:Status()
    if not Profiler() then return "inactive: the game's addon profiler is off or missing" end
    local n, addonMade = Summary()
    local f = Freezes()
    return ("%d long frames this session, %d kept; an addon took half or more of %d of those kept. Freezes of 3 seconds or more: %d%s"):format(
        session, n, addonMade, #f, #f > 0 and (", the last at " .. f[#f].at) or "")
end

function M:Command(rest)
    local word, arg = (rest or ""):lower():match("^(%S*)%s*(%S*)")
    if word == "freezes" then
        local f = Freezes()
        ns.say(("hitch: %d freezes of 3 seconds or more kept."):format(#f))
        for _, h in ipairs(f) do
            print(("  %s  %.1f s  addons %s%s"):format(h.at, h.ms / 1000, h.addons and (h.addons .. " ms") or "?", h.zone and ("  in " .. h.zone) or ""))
        end
    elseif word == "clear" then
        wipe(M.db.log); session = 0
        ns.say("hitch: log emptied. The freezes are kept; /pt hitch clear freezes empties those too.")
        if arg == "freezes" then M.db.freezes = {}; ns.say("hitch: freezes emptied.") end
    elseif word == "limit" and tonumber(arg) then
        M.db.limit = tonumber(arg)
        ns.say(("hitch: a long frame is one over %d ms."):format(Limit()))
    else
        local n, addonMade, order = Summary()
        ns.say("hitch: " .. M:Status() .. ".")
        local top = {}
        for i = 1, math.min(5, #order) do top[i] = order[i].n .. " " .. order[i].c end
        if #top > 0 then print("  named most: " .. table.concat(top, ", ")) end
        local places = Places()
        if places ~= "" then print("  where: " .. places) end
        local from = word == "all" and 1 or math.max(1, n - 9)
        for i = from, n do print(Line(M.db.log[i])) end
        if n == 0 then print("  nothing logged yet. Limit " .. Limit() .. " ms.") end
    end
end

M.name = "Stutter log"
M.desc = "Notes each frame that takes far too long and what each addon spent in it, so a stutter can be traced to an addon or shown to be none of them. /pt hitch prints the log, and it is kept across a /reload."
M.options = {
    { type = "slider", label = "A long frame is over (ms)", min = 50, max = 500, step = 10,
      tip = "100 ms is a tenth of a second, a stutter you would notice. It must also be three times the usual frame of the moment.",
      get = Limit, set = function(v) M.db.limit = v end },
    { type = "button", label = "Print the log", tip = "A summary and the last ten long frames, in chat.", func = function() M:Command("") end },
    { type = "button", label = "Print every line kept", func = function() M:Command("all") end },
    { type = "button", label = "Print the freezes", tip = "The freezes of three seconds or more, which are kept apart.", func = function() M:Command("freezes") end },
    { type = "button", label = "Empty the log", confirm = true, func = function() M:Command("clear") end },
}

M._test = { Tick = OnUpdate }
