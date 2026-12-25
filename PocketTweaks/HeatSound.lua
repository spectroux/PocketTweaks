-- Heating Up sound: a sound the moment Heating Up reaches 3 stacks, when Pyroblast is due.
--
-- On Arcane Fire, Pyroblast at 3 stacks is the top of the list, and until it is cast every further crit builds
-- nothing. Missile Barrage is fifth and lasts 15 seconds, so its sound (Barrage.lua) goes quiet while this one is
-- at work.
--
-- HOW. The game will play a sound as a buff lands or as a stack is added, but not at the third stack, and in combat an
-- addon may not read how many there are. What it can read is how long a spell would take to cast. Each stack takes a
-- quarter off Pyroblast's 6 seconds, so at 3 it is as quick as Scorch (1.5) and at 2 twice as slow, whatever your
-- haste, which speeds both alike. So this compares the two, ten times a second in a fight.
--
-- Should the game hide cast times in a fight, this says so (/pt heatsound) and Missile Barrage's ping comes back.
--
--     /pt heatsound           the state, with what Pyroblast reads now and the least it has read in a fight
--     /pt heatsound test      play the sound
--     /pt heatsound strike    choose the sound (strike, deep, glow, fall, bell, ping, dink, chirp, bite)

local ADDON, ns = ...
local M = ns.Module("heatsound", "Heating Up sound: at 3 stacks, when Pyroblast is due")
M.class = "MAGE"          -- shown beside its name in the window

local SOUNDS = { "strike", "deep", "glow", "fall", "bell", "ping", "dink", "chirp", "bite" }
local PYROBLAST, SCORCH = 11366, 2948             -- any rank: the game is asked by name, which finds the one you have
local NAMES = { [PYROBLAST] = "Pyroblast", [SCORCH] = "Scorch" }
local LEVEL = 1.4                                 -- as quick as Scorch or nearly: 1 at three stacks, 2 at two
local FLAT = 2000                                 -- with no word on Scorch: under this many thousandths of a second
local FIGHT, IDLE = 0.1, 1                        -- how often it looks, in a fight and out of one
local APART = 1                                   -- seconds between two sounds at the least

local looping, known, hidden, ready, reading = false, false, false, nil, nil
local told, lastPlay = nil, 0
local names = {}

local function InCombat() return InCombatLockdown and InCombatLockdown() and true or false end

local function IsMage()
    local _, class = UnitClass("player")
    return class == "MAGE"
end

local function Sound()
    for _, s in ipairs(SOUNDS) do if s == M.db.sound then return s end end
    return SOUNDS[1]
end

local function Path() return "Interface\\AddOns\\" .. ADDON .. "\\Sounds\\" .. Sound() .. ".ogg" end

function M.Play()
    if PlaySoundFile then PlaySoundFile(Path(), "Master") end
end

-- At work: a mage who knows Pyroblast, with the game letting its cast time be read. Barrage.lua asks.
function M.Sounding() return M.on and known and not hidden and IsMage() and true or false end

local function Name(id)
    if not names[id] then
        local get = C_Spell and C_Spell.GetSpellName
        local ok, n = pcall(function() return get and get(id) end)
        names[id] = ok and ns.plain(n) and type(n) == "string" and n ~= "" and n or NAMES[id]
    end
    return names[id]
end

-- How long a spell you know would take to cast, in thousandths of a second; nil for one you do not know, and "hidden"
-- where the game will not say.
local function CastTime(id)
    local get = C_Spell and C_Spell.GetSpellInfo
    if type(get) ~= "function" then return nil end
    local ok, info = pcall(get, Name(id))
    if not ok then return nil end
    if not ns.plain(info) then return "hidden" end
    if type(info) ~= "table" then return nil end
    local t = info.castTime
    if not ns.plain(t) then return "hidden" end
    return type(t) == "number" and t or nil
end

local function Seen()
    if type(M.db.seen) ~= "table" then M.db.seen = {} end
    return M.db.seen
end

-- The ping of Missile Barrage goes by whether this is at work. Told out of a fight, where the game takes such a change.
local function Tell()
    if InCombat() then return end
    local now = M.Sounding()
    if now == told then return end
    told = now
    local barrage = ns.mods.barrage
    if barrage and barrage.Refresh then pcall(barrage.Refresh) end
end

local function Look()
    local t = CastTime(PYROBLAST)
    if t == nil then known, ready, reading = false, nil, nil return end
    known = true
    if t == "hidden" then
        hidden, ready, reading = true, nil, nil
        Seen().hidden = true
        return
    end
    reading = t
    if t <= 0 then return end                     -- Presence of Mind: instant, which says nothing about the stacks
    if InCombat() then
        local seen = Seen()
        if not seen.low or t < seen.low then seen.low = t end
        seen.hidden = nil
    end
    local quick = CastTime(SCORCH)
    local now = t <= (type(quick) == "number" and quick > 0 and quick * LEVEL or FLAT)
    if now and ready == false and GetTime() - lastPlay >= APART then
        lastPlay = GetTime()
        Seen().plays = (Seen().plays or 0) + 1
        M.Play()
    end
    ready = now                                   -- nil until the first look, so stacks already there at login are quiet
end

local function Loop()
    if looping then return end
    looping = true
    local function Go()
        if not M.on then looping = false return end
        local ok, err = pcall(Look)
        if not ok then M.err = tostring(err) end
        Tell()
        C_Timer.After(InCombat() and FIGHT or IDLE, Go)
    end
    C_Timer.After(IDLE, Go)
end

function M:Init()
    if IsMage() and M.on then Loop() end
end

function M:Toggled()
    if not IsMage() then return end
    ready, hidden, told = nil, false, nil
    if M.on then Loop() end
    Tell()
end

local function Seconds(ms) return ("%.1f"):format(ms / 1000) end

function M:Status()
    if not IsMage() then return "idle, not a mage" end
    if hidden then return "silent: the game hides cast times in a fight, so Missile Barrage's sound is back" end
    if not known then return "silent: you do not know Pyroblast" end
    local low = Seen().low
    return Sound() .. " at 3 stacks of Heating Up. Pyroblast reads " .. (reading and Seconds(reading) or "?") .. " seconds now"
        .. (low and (", and the least in a fight was " .. Seconds(low)) or "") .. (Seen().plays and ("; played %d time%s"):format(Seen().plays, Seen().plays == 1 and "" or "s") or "")
end

local function Choose(name)
    M.db.sound = name ~= SOUNDS[1] and name or nil
    M.Play()
end

function M:Command(rest)
    local word = (rest or ""):lower():match("^(%S*)")
    for _, s in ipairs(SOUNDS) do
        if s == word then
            Choose(s)
            ns.say("Heating Up sound: " .. s .. ".")
            return
        end
    end
    if word == "test" then M.Play() return end
    ns.say("Heating Up sound: " .. (M.on and M:Status() or "off") .. ".")
    ns.say("/pt heatsound test | " .. table.concat(SOUNDS, " | "))
end

M.name = "Heating Up sound"
M.desc = "Plays a sound the moment Heating Up reaches 3 stacks, when Pyroblast is due. It goes by how quickly Pyroblast would cast, since the game does not let addons count stacks in a fight. While it is at work, Missile Barrage's sound is quiet. Mage only."
M.group = "combat"
M.options = {
    { type = "choice", label = "Sound", values = SOUNDS, tip = "Picking one plays it.", get = Sound, set = Choose },
    { type = "button", label = "Play it", func = function() M.Play() end },
}

M._test = { Look = Look }
