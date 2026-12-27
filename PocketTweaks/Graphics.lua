-- Graphics presets: one click sets the game's graphics for speed, with your own settings kept to go back to.
--
-- Three presets, each a list of limits on the settings that cost the most frames:
--   Balanced            the costly effects one or two steps down from the top, the picture at full size
--   Best performance    those effects low, the picture drawn at 90% of its size
--   Lowest              for a weaker PC: every costly effect off, the picture drawn at 75%
-- A preset only ever lowers a setting. One that is already at or under the limit is left as it is, so a preset
-- never makes the game heavier than you had it. Each also switches on the game's own raid settings, a step lower
-- again, with spell effects from other players cut to the essential ones.
--
-- Before anything changes the page lists every setting the preset would move, from what to what. The first preset
-- applied keeps a copy of the settings as they were, and "Put my settings back" restores that copy. Switching the
-- tweak off does the same.
--
-- What it leaves alone: the window and its size, the monitor, the graphics API, vertical sync, the frame rate
-- caps and texture resolution. Those belong to the PC or need a restart.
--
-- Nothing is changed in a fight. A setting this client does not have is skipped, and one the game refuses is
-- named in chat.
--
-- Which settings cost the most is taken from public tests of Forever on a fast PC. What a preset gains on your
-- own PC only your own frame rate can say: the page shows it. In a raid or a city the processor is often the
-- limit, and these settings mostly ease the graphics card.
--
--     /pt graphics                              the state
--     /pt graphics balanced | best | lowest     apply a preset
--     /pt graphics back                         put your settings back

local ADDON, ns = ...
local M = ns.Module("graphics", "Graphics presets: one click for speed, one click to go back")

local LEVELS = {
    shadow = { [0] = "Low", "Fair", "Good", "High", "Ultra", "Ultra High" },
    effect = { [0] = "Off", "Low", "Good", "High", "Ultra" },
}
-- The settings a preset may move: the name the game keeps it under, its name on the page, and how its levels read.
-- The raid twin of a "graphics..." setting is the same name with "raidGraphics" in front.
local SETTINGS = {
    { cvar = "RenderScale", label = "Picture size", percent = true },
    { cvar = "graphicsShadowQuality", label = "Shadows", names = LEVELS.shadow, raid = true },
    { cvar = "graphicsLightMode", label = "Torch and lantern light", raid = true },
    { cvar = "graphicsComputeEffects", label = "Fog and mist", names = LEVELS.effect, raid = true },
    { cvar = "graphicsSSAO", label = "Shading in corners", names = LEVELS.effect, raid = true },
    { cvar = "MSAAQuality", label = "Multisample anti-aliasing" },
    { cvar = "shadowRt", label = "Ray traced shadows" },
    { cvar = "graphicsDepthEffects", label = "Depth effects", raid = true },
    { cvar = "sunShafts", label = "Sun shafts" },
    { cvar = "graphicsLiquidDetail", label = "Water", raid = true },
    { cvar = "graphicsPBRLiquidDetail", label = "Water reflections", raid = true },
    { cvar = "graphicsParticleDensity", label = "Particles", raid = true },
    { cvar = "graphicsGroundClutter", label = "Grass", raid = true },
    { cvar = "graphicsEnvironmentDetail", label = "Scenery detail", raid = true },
    { cvar = "graphicsViewDistance", label = "View distance", raid = true },
    { cvar = "graphicsSpellDensity", label = "Other players' spell effects", raid = true },
    { cvar = "physicsLevel", label = "Physics" },
    { cvar = "weatherDensity", label = "Rain and snow" },
}
local BY = {}
for _, s in ipairs(SETTINGS) do BY[s.cvar] = s end

-- Each preset: the most a setting may be. A setting not named is left alone.
local PRESETS = {
    balanced = { name = "Balanced", word = "fast, still good looking",
        max = { graphicsShadowQuality = 2, graphicsLightMode = 2, graphicsComputeEffects = 3, graphicsSSAO = 2,
                MSAAQuality = 0, shadowRt = 0, physicsLevel = 1 },
        raid = { graphicsSpellDensity = 0 } },
    best = { name = "Best performance", word = "the costly effects low",
        max = { RenderScale = 0.9, graphicsShadowQuality = 1, graphicsLightMode = 1, graphicsComputeEffects = 2,
                graphicsSSAO = 0, MSAAQuality = 0, shadowRt = 0, graphicsDepthEffects = 0, sunShafts = 0,
                graphicsLiquidDetail = 1, graphicsPBRLiquidDetail = 1, graphicsParticleDensity = 2,
                graphicsGroundClutter = 3, graphicsEnvironmentDetail = 5, graphicsViewDistance = 7,
                graphicsSpellDensity = 0, physicsLevel = 1, weatherDensity = 1 } },
    lowest = { name = "Lowest", word = "weaker PCs", small = true,
        max = { RenderScale = 0.75, graphicsShadowQuality = 0, graphicsLightMode = 0, graphicsComputeEffects = 0,
                graphicsSSAO = 0, MSAAQuality = 0, shadowRt = 0, graphicsDepthEffects = 0, sunShafts = 0,
                graphicsLiquidDetail = 0, graphicsPBRLiquidDetail = 0, graphicsParticleDensity = 1,
                graphicsGroundClutter = 0, graphicsEnvironmentDetail = 3, graphicsViewDistance = 5,
                graphicsSpellDensity = 0, physicsLevel = 0, weatherDensity = 0 } },
}
local ORDER = { "best", "balanced", "lowest" }
local CMAA2 = 4             -- ffxAntiAliasingMode: the cheap anti-aliasing put in place of multisampling
local picked                -- the preset being looked at on the page, not yet applied
local fps = {}              -- the frame rate reading: { before, after, left }

local function Get(name)
    local get = (C_CVar and C_CVar.GetCVar) or GetCVar
    if type(get) ~= "function" then return nil end
    local ok, v = pcall(get, name)
    if ok and v ~= nil and ns.plain(v) then return tonumber(v) end
end

local function Set(name, value)
    local set = (C_CVar and C_CVar.SetCVar) or SetCVar
    if type(set) ~= "function" then return false end
    return (pcall(set, name, tostring(value)))
end

local function Same(a, b) return a ~= nil and b ~= nil and math.abs(a - b) < 0.005 end

local function RaidName(cvar) return (cvar:gsub("^graphics", "raidGraphics")) end

local function Reads(s, v, raid)
    local label = s.label .. (raid and " in raids" or "")
    local function word(n)
        if s.percent then return ("%d%%"):format(math.floor(n * 100 + 0.5)) end
        return s.names and s.names[n] or tostring(n)
    end
    return label, word(v)
end

-- What a preset would change now: a list of { cvar, from, to, text }, in the page's order.
local function Plan(key)
    local p = PRESETS[key]
    local out = {}
    if not p then return out end
    local function add(cvar, to, s, raid)
        local now = Get(cvar)
        if now == nil or Same(now, to) then return end
        local label, was = Reads(s, now, raid)
        local _, will = Reads(s, to, raid)
        out[#out + 1] = { cvar = cvar, from = now, to = to, text = ("%s: %s to %s"):format(label, was, will) }
    end
    for _, s in ipairs(SETTINGS) do
        local cap = p.max[s.cvar]
        local now = Get(s.cvar)
        if cap and now and now > cap + 0.005 then add(s.cvar, cap, s) end
        if s.raid then
            -- raids: a step under the open world's limit, and whatever the preset names for raids alone
            local rcap = (p.raid and p.raid[s.cvar]) or (cap and math.max(0, cap - 1)) or nil
            local rname = RaidName(s.cvar)
            local rnow = Get(rname)
            if rcap and rnow and rnow > rcap + 0.005 then add(rname, rcap, s, true) end
        end
    end
    -- multisampling off leaves the edges bare unless a cheap anti-aliasing takes its place
    local msaa, ffx = Get("MSAAQuality"), Get("ffxAntiAliasingMode")
    if msaa and msaa > 0 and ffx == 0 then
        out[#out + 1] = { cvar = "ffxAntiAliasingMode", from = ffx, to = CMAA2, text = "Anti-aliasing: multisample to CMAA2" }
    end
    local raidOn = Get("RAIDsettingsEnabled")
    if raidOn == 0 then
        out[#out + 1] = { cvar = "RAIDsettingsEnabled", from = 0, to = 1, text = "The game's separate raid settings: off to on" }
    end
    return out
end

local function Fighting() return InCombatLockdown and InCombatLockdown() and true or false end

local function Redraw()
    local ui = ns.ui
    if ui and ui.frame and ui.frame:IsShown() and ui.Selected and ui.Selected() == M then ui.Select(M) end
end

local function Apply(key)
    local p = PRESETS[key]
    if not p then return false end
    if not M.on then ns.say("graphics: tick Graphics presets first.") return false end
    if Fighting() then ns.say("graphics: not in a fight. Try again when it is over.") return false end
    local plan = Plan(key)
    if #plan == 0 then
        ns.say(("graphics: %s changes nothing: every setting is already at or under its limits."):format(p.name))
        return false
    end
    if type(M.db.was) ~= "table" then M.db.was = {} end
    local refused = {}
    for _, c in ipairs(plan) do
        if M.db.was[c.cvar] == nil then M.db.was[c.cvar] = c.from end       -- the first value seen is the player's own
        Set(c.cvar, c.to)
        if not Same(Get(c.cvar), c.to) then refused[#refused + 1] = c.text end
    end
    M.db.preset = key
    picked = nil
    ns.say(("graphics: %s is on, %d setting%s changed.%s Put my settings back undoes it."):format(p.name, #plan - #refused,
        (#plan - #refused) == 1 and "" or "s", #refused > 0 and (" The game did not take %d:"):format(#refused) or ""))
    for _, line in ipairs(refused) do print("  not taken: " .. line) end
    Redraw()
    return true
end

local function Back(quiet)
    if type(M.db.was) ~= "table" or next(M.db.was) == nil then
        if not quiet then ns.say("graphics: nothing to put back: no preset has changed your settings.") end
        return false
    end
    if Fighting() then if not quiet then ns.say("graphics: not in a fight. Try again when it is over.") end return false end
    local n = 0
    for cvar, v in pairs(M.db.was) do
        if not Same(Get(cvar), v) then Set(cvar, v); n = n + 1 end
    end
    M.db.was, M.db.preset = nil, nil
    picked = nil
    if not quiet then ns.say(("graphics: your own settings are back (%d put back)."):format(n)) end
    Redraw()
    return true
end

-- The frame rate over a few seconds, read from the game's own counter.
local READ = 10
local function Measure(slot)
    if type(GetFramerate) ~= "function" or not (C_Timer and C_Timer.After) then return end
    if fps.left then return end
    local sum, n = 0, 0
    fps.left = READ
    local function step()
        local ok, v = pcall(GetFramerate)
        if ok and type(v) == "number" then sum, n = sum + v, n + 1 end
        fps.left = fps.left - 1
        if fps.left > 0 then
            C_Timer.After(1, step)
        else
            fps.left = nil
            fps[slot] = n > 0 and math.floor(sum / n + 0.5) or nil
            Redraw()
        end
        if fps.left and fps.left % 3 == 0 then Redraw() end
    end
    C_Timer.After(1, step)
    Redraw()
end

function M:Status()
    local p = M.db and PRESETS[M.db.preset or ""]
    if p then return p.name .. " is on, and your own settings are kept to go back to" end
    return "your own settings are in use"
end

-- Unticked in a fight, where the game takes no settings: your own go back as the fight ends.
local after
function M:Toggled()
    if M.on then return end
    if Fighting() and type(M.db.was) == "table" and next(M.db.was) ~= nil then
        if not after then
            after = CreateFrame("Frame")
            after:SetScript("OnEvent", function(self)
                self:UnregisterEvent("PLAYER_REGEN_ENABLED")
                if not M.on then Back(true) end
            end)
        end
        after:RegisterEvent("PLAYER_REGEN_ENABLED")
        ns.say("graphics: your own settings go back as this fight ends.")
        return
    end
    Back(true)
end

function M:Command(rest)
    local word = (rest or ""):lower():match("^(%S*)") or ""
    if word == "best" or word == "balanced" or word == "lowest" then
        Apply(word)
    elseif word == "back" then
        Back()
    else
        ns.say("graphics: " .. M:Status() .. ". /pt graphics balanced | best | lowest | back")
    end
end

M.name = "Graphics presets"
M.desc = "One click sets the game's graphics for speed, or for a balance of speed and looks. A preset only lowers settings, shows what it will change first, and keeps your own settings so that one click puts them back."
M.options = {}

function M:BuildOptions()
    local o = M.options
    wipe(o)
    local values = {}
    for _, key in ipairs(ORDER) do
        local p = PRESETS[key]
        values[#values + 1] = { key = key, text = p.name, small = p.small, tip = p.name .. ": " .. p.word .. "." }
    end
    o[#o + 1] = { type = "picks", values = values,
                  get = function() return picked or M.db.preset end,
                  set = function(key) picked = key; fps.before, fps.after = nil, nil; Redraw() end }
    if picked then
        local p, plan = PRESETS[picked], Plan(picked)
        if #plan == 0 then
            o[#o + 1] = { type = "note", label = p.name .. " would change nothing: every setting is already at or under its limits." }
        else
            local lines = { ("%s will change %d setting%s:"):format(p.name, #plan, #plan == 1 and "" or "s") }
            for _, c in ipairs(plan) do lines[#lines + 1] = c.text end
            o[#o + 1] = { type = "note", label = table.concat(lines, "\n"), lines = #lines }
            o[#o + 1] = { type = "button", label = "Apply " .. p.name, tip = "Not in a fight. Your settings as they are now are kept to go back to.",
                          func = function() Apply(picked) end }
        end
    else
        o[#o + 1] = { type = "note", label = "Pick one to see what it would change. Nothing changes until you press Apply." }
    end
    if type(M.db.was) == "table" and next(M.db.was) ~= nil then
        o[#o + 1] = { type = "button", label = "Put my settings back", tip = "Restores every setting a preset changed to what it was before.",
                      func = function() Back() end }
    end
    o[#o + 1] = { type = "header", label = "Your frame rate" }
    local reading = fps.left and ("reading, %d seconds left"):format(fps.left)
        or (fps.before and fps.after and ("%d before, %d after"):format(fps.before, fps.after))
        or (fps.before and ("%d before. Apply a preset, stand in the same spot and read it again."):format(fps.before))
        or "Stand still somewhere busy and read it before and after a preset: that is what it gains on this PC."
    o[#o + 1] = { type = "note", label = reading }
    o[#o + 1] = { type = "button", label = fps.before and "Read it again (after)" or "Read my frame rate (10 seconds)",
                  func = function() Measure(fps.before and "after" or "before") end }
end

M._test = { Plan = Plan, Apply = Apply, Back = Back, PRESETS = PRESETS, Pick = function(k) picked = k end }
