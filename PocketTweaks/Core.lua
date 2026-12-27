-- Pocket Tweaks: a home for small tweaks that would otherwise each be
-- their own addon. Every tweak is a module in its own file:
--
--     local M = ns.Module("key", "What it does")
--     function M:Init() ... end          -- once, saved settings are in M.db
--     function M:Toggled() ... end       -- after /pt key on|off
--     function M:Command(rest) ... end   -- /pt key <anything else>
--     function M:Status() return "..." end
--     M.name = "Short name"   M.desc = "A sentence or two for the window"
--     M.options = { ... }                -- controls for the window, see UI.lua
--     function M:BuildOptions() ... end  -- instead: fill M.options each time the window shows the module
--     M.group = "combat"                -- which group of the window it sits in, where UI.lua does not already place it
--
-- Every tweak is off until it is ticked in the window, and a choice once made is kept. A module checks M.on
-- wherever it acts, so switching one needs no reload. An error in one module's Init is caught and shown by
-- /pt, and the other modules carry on.
--
--     /pt                 open the window (UI.lua)
--     /pt list            list the modules in chat
--     /pt key on | off    switch one
--     /pt key ...         a module's own commands
--
-- ANOTHER ADDON CAN ADD TWEAKS. The table every file here shares is the global PocketTweaks. An addon that names
-- Pocket Tweaks as a dependency registers modules the same way (PocketTweaks.Module), and once its own saved
-- settings are in it calls PocketTweaks.Attach(store) with a table of its own: its modules keep their settings
-- and their on or off there, and keep whatever M.startsOff says. They show in the window with the rest.

local ADDON, ns = ...
PocketTweaks = ns

ns.mods, ns.order = {}, {}
ns.startsOff = true       -- every tweak of this addon is off until ticked
ns.aliases = { gfx = "accountgraphics" }      -- other words /pt takes for a module

local db
local started = false     -- this addon's own modules have been started

function ns.Module(key, title)
    local m = { key = key, title = title, on = true, db = {} }
    if started then m.guest = true end        -- another addon's: it waits for ns.Attach
    ns.mods[key] = m
    ns.order[#ns.order + 1] = m
    return m
end

function ns.say(msg)
    print("|cff7fd4ffPocket|r: " .. msg)
end

function ns.plain(v)
    return not (issecretvalue and issecretvalue(v))
end

-- Whether this character (or, with pet, its pet) knows a spell. The game's newer call is asked first: the older
-- two live in a file the game loads only while its "deprecated functions" setting is on. False where it will not say.
function ns.Knows(id, pet)
    local function ask(fn, ...)
        if type(fn) ~= "function" then return false end
        local ok, yes = pcall(fn, ...)
        return ok and ns.plain(yes) and yes == true
    end
    local book = type(C_SpellBook) == "table" and C_SpellBook.IsSpellKnown
    if pet then
        local bank = type(Enum) == "table" and type(Enum.SpellBookSpellBank) == "table" and Enum.SpellBookSpellBank.Pet or 1
        return ask(book, id, bank) or ask(IsSpellKnown, id, true)
    end
    return ask(book, id) or ask(IsPlayerSpell, id) or ask(IsSpellKnown, id)
end

-- In a dungeon, a raid, a battleground or any other instance.
function ns.Inside()
    if type(IsInInstance) ~= "function" then return false end
    local ok, inside = pcall(IsInInstance)
    return ok and ns.plain(inside) and inside and true or false
end

-- In a dungeon and not a raid. Blackrock Spire counts as one whatever the game calls it: its upper half takes
-- ten, and the game speaks of it as a raid there.
local SPIRE = 229
function ns.InDungeon()
    if type(IsInInstance) ~= "function" then return false end
    local ok, inside, kind = pcall(IsInInstance)
    if not ok or not (ns.plain(inside) and ns.plain(kind)) or not inside then return false end
    if kind == "party" or kind == "scenario" then return true end
    if kind ~= "raid" or type(GetInstanceInfo) ~= "function" then return false end
    local read, _, _, _, _, _, _, _, map = pcall(GetInstanceInfo)
    return read and ns.plain(map) and map == SPIRE or false
end

-- A tweak that moves one of the game's settings says so here. Whoever keeps a copy of that setting (another
-- addon that writes its own copy back at loading screens, say) can listen and keep its copy in step.
ns.settingWatchers = {}
function ns.Agree(name, value)
    for _, fn in ipairs(ns.settingWatchers) do pcall(fn, name, value) end
end

-- The talent set in use: 1, or 2 on a character with a second. Anything else the game says, or
-- nothing, is the first.
function ns.TalentSet()
    local get = type(C_SpecializationInfo) == "table" and C_SpecializationInfo.GetActiveSpecGroup
    if type(get) ~= "function" then return 1 end
    local ok, n = pcall(get)
    return ok and ns.plain(n) and n == 2 and 2 or 1
end

function ns.TwoTalentSets()
    if type(GetNumSpecGroups) == "function" then
        local ok, n = pcall(GetNumSpecGroups)
        if ok and ns.plain(n) and n == 2 then return true end
    end
    return ns.TalentSet() == 2
end

function ns.TalentSetName(n) return (n or ns.TalentSet()) == 2 and "second talent set" or "first talent set" end

-- Calls the game has refused this addon, by the name the game gives them. Forever refuses some that
-- retail allows, so a module that makes such a call looks here and stops trying once it has been refused.
ns.refused = {}
ns.guests = {}            -- [addon name] = true for an addon that has attached modules of its own
function ns.Refused(func)
    for name in pairs(ns.refused) do
        if name:find(func, 1, true) then return true end
    end
    return false
end
local guard = CreateFrame("Frame")
guard:RegisterEvent("ADDON_ACTION_FORBIDDEN")
guard:RegisterEvent("ADDON_ACTION_BLOCKED")
guard:SetScript("OnEvent", function(_, _, name, func)
    if (name == ADDON or ns.guests[name]) and type(func) == "string" then ns.refused[func] = true end
end)

-- A store is where modules keep their settings and their on or off: this addon's saved settings, or the table
-- another addon hands to ns.Attach.
local function Shape(store)
    if type(store.off) ~= "table" then store.off = {} end
    if type(store.mod) ~= "table" then store.mod = {} end
    if type(store.met) ~= "table" then store.met = {} end
    return store
end

local function Start(m, store, shy)
    if (m.startsOff or shy) and not store.met[m.key] then store.off[m.key] = true end     -- only the first time this account meets it
    store.met[m.key] = true
    m.on = not store.off[m.key]
    if type(store.mod[m.key]) ~= "table" then store.mod[m.key] = {} end
    m.db, m.store, m.started = store.mod[m.key], store, true
    if m.Init then
        local ok, err = pcall(m.Init, m)
        if not ok then m.err = tostring(err) end
    end
end

local function Load()
    if type(PocketTweaksDB) ~= "table" then PocketTweaksDB = {} end
    db = Shape(PocketTweaksDB)
    started = true
    for _, m in ipairs(ns.order) do
        if not m.started then Start(m, db, ns.startsOff) end
    end
end

-- Another addon's modules, registered since this addon started: begun now, with their settings in `store`.
-- `addon` is its name, so that a call the game refuses it is noted too. Returns how many were begun.
function ns.Attach(store, addon)
    if type(store) ~= "table" then return 0 end
    Shape(store)
    if type(addon) == "string" then ns.guests[addon] = true end
    local n = 0
    for _, m in ipairs(ns.order) do
        if m.guest and not m.started then Start(m, store, false); n = n + 1 end
    end
    if n > 0 and ns.ui and ns.ui.Changed then ns.ui.Changed() end
    return n
end

-- A module's one-line state, or nil when it has nothing to report.
function ns.StatusOf(m)
    if m.err then return "error: " .. m.err end
    if m.Status then
        local ok, s = pcall(m.Status, m)
        return ok and s or ("error: " .. tostring(s))
    end
end

-- Switch a module on or off (the slash command and the window both come here). Whoever wants to know of a
-- switch adds a function to ns.toggleWatchers; it is given the module.
ns.toggleWatchers = {}
function ns.SetModule(m, on)
    m.on = on and true or false
    local store = m.store or db
    if store then store.off[m.key] = (not m.on) or nil end
    if m.Toggled then
        local ok, err = pcall(m.Toggled, m)
        if not ok then m.err = tostring(err) end
    end
    for _, fn in ipairs(ns.toggleWatchers) do pcall(fn, m) end
end

local function List()
    ns.say("modules (/pt <name> on|off)")
    for _, m in ipairs(ns.order) do
        local state = m.on and "|cff40ff40on|r" or "|cffff5050off|r"
        local line = ("  %s  %s: %s"):format(state, m.key, m.title)
        local status = ns.StatusOf(m)
        if status then line = line .. " (" .. status .. ")" end
        print(line)
    end
end

-- /pt perf: what this addon costs, from the game's addon profiler.
-- Times are milliseconds of script time per frame. /pt perf all ranks every
-- loaded addon instead. The last report is kept in PocketTweaksDB.perf.
-- ns.perfNames is the list looked at; an addon that attaches modules may add itself.
ns.perfNames = { ADDON }
local OURS = ns.perfNames
local function Perf(all)
    local P, E = C_AddOnProfiler, Enum and Enum.AddOnProfilerMetric
    if not (P and P.GetAddOnMetric and E) then ns.say("perf: this client has no addon profiler.") return end
    if P.IsEnabled and not P.IsEnabled() then ns.say("perf: the game's addon profiler is switched off.") return end
    local function num(fn, ...)
        if not fn then return nil end
        local ok, v = pcall(fn, ...)
        return ok and type(v) == "number" and ns.plain(v) and v or nil
    end
    local function metric(name, key) return E[key] and num(P.GetAddOnMetric, name, E[key]) end
    local loaded = C_AddOns and C_AddOns.IsAddOnLoaded
    pcall(UpdateAddOnMemoryUsage)
    local function row(name)
        return { name = name, avg = metric(name, "SessionAverageTime") or 0, recent = metric(name, "RecentAverageTime") or 0,
                 peak = metric(name, "PeakTime") or 0, over5 = metric(name, "CountTimeOver5Ms"), over50 = metric(name, "CountTimeOver50Ms"),
                 mem = num(GetAddOnMemoryUsage, name) }
    end
    local ours, rows = {}, {}
    for _, n in ipairs(OURS) do ours[n] = true end
    if all then
        for i = 1, (C_AddOns.GetNumAddOns and C_AddOns.GetNumAddOns() or 0) do
            local ok, n = pcall(C_AddOns.GetAddOnInfo, i)
            if ok and type(n) == "string" and loaded(n) then rows[#rows + 1] = row(n) end
        end
        table.sort(rows, function(a, b) return a.avg > b.avg end)
        for i = #rows, 13, -1 do rows[i] = nil end
    else
        for _, n in ipairs(OURS) do if loaded(n) then rows[#rows + 1] = row(n) end end
    end
    ns.say(all and "perf: the 12 heaviest addons this session (ms per frame; * is one of ours)" or "perf: our addons this session (ms per frame)")
    local sum, sumRecent, spikes = 0, 0, 0
    for _, r in ipairs(rows) do
        sum, sumRecent, spikes = sum + r.avg, sumRecent + r.recent, spikes + (r.over50 or 0)
        print(("  %s%s  avg %.3f  recent %.3f  peak %.1f  frames over 5 ms: %s  over 50 ms: %s%s"):format(
            (all and ours[r.name]) and "*" or "", r.name, r.avg, r.recent, r.peak,
            r.over5 and tostring(r.over5) or "?", r.over50 and tostring(r.over50) or "?",
            r.mem and ("  memory %.0f KB"):format(r.mem) or ""))
    end
    local overall = E.SessionAverageTime and num(P.GetOverallMetric, E.SessionAverageTime)
    local fps = num(GetFramerate) or 0
    local budget = fps > 0 and 1000 / fps or nil
    if not all then
        local line = ("  together: %.3f ms per frame"):format(sum)
        if budget then line = line .. (", %.1f%% of a frame at %d fps"):format(sum / budget * 100, fps + 0.5) end
        if overall then line = line .. ("; every addon combined: %.2f ms"):format(overall) end
        print(line)
    end
    if PocketTweaksDB then
        PocketTweaksDB.perf = { at = date and date("%Y-%m-%d %H:%M") or "", all = all or false, fps = fps, sum = sum, sumRecent = sumRecent,
                                  overall = overall, spikes50 = spikes, rows = rows }
    end
    return rows, sum
end
ns.Perf = Perf

SLASH_POCKETTWEAKS1 = "/pt"
SLASH_POCKETTWEAKS2 = "/pocket"
SlashCmdList.POCKETTWEAKS = function(msg)
    local key, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
    key = key:lower()
    if key == "" or key == "ui" then
        if ns.ToggleUI then ns.ToggleUI() else List() end
        return
    end
    if key == "list" then List() return end
    if key == "perf" then Perf(rest:lower():match("^all") ~= nil) return end
    if key == "minimap" and ns.MinimapButton then
        local word = rest:lower()
        ns.MinimapButton(word == "on" or word == "show" or (word ~= "off" and word ~= "hide" and not ns.MinimapShown()))
        ns.say("minimap button " .. (ns.MinimapShown() and "shown. Drag it round the minimap." or "hidden. /pt minimap brings it back."))
        return
    end
    local m = ns.mods[key] or ns.mods[ns.aliases[key] or ""]
    if not m then
        ns.say("no module called \"" .. key .. "\".")
        List()
        return
    end
    local word = rest:lower()
    if word == "on" or word == "off" then
        ns.SetModule(m, word == "on")
        ns.say(m.key .. " is " .. word .. ".")
    elseif m.Command then
        local ok, err = pcall(m.Command, m, rest)
        if not ok then ns.say(m.key .. " error: " .. tostring(err)) end
    else
        ns.say(m.key .. " is " .. (m.on and "on" or "off") .. ". It has no commands of its own.")
    end
end

ns.Slash = SlashCmdList.POCKETTWEAKS      -- for an addon that wants a slash command of its own to come here

BINDING_HEADER_POCKETTWEAKS = "Pocket Tweaks"

local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:SetScript("OnEvent", function(_, _, name)
    if name == ADDON then Load() end
end)
