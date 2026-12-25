-- A sound the moment Missile Barrage procs.
--
-- The client plays it, not this addon: C_UnitAuras.AddAuraSound asks the game
-- to play a file when a given aura lands on a unit. Nothing here reads auras,
-- so it works in combat and costs nothing between procs. SpellActivationOverlay
-- uses the same call for its own (single, shared) proc sound.
--
-- Five sounds ship in Sounds\, each trimmed to start at once and set to the
-- same level. Measured, not auditioned, so try them:
--     bell    a struck bell, full level in 7 ms, about 4.5 kHz, half a second   (default)
--     ping    two quick rising notes made for this, instant, about 2.9 kHz, 0.2 s
--     dink    a thin metallic tick, 2 ms, very bright, 0.27 s
--     chirp   a short whistle, all of it between 1.5 and 5 kHz, 0.2 s
--     bite    a dry snap, lowest of the five, 0.23 s
--
-- Quiet on Frost. As Frost the proc is a filler held until Fingers of Frost is spent, so a sound that asks
-- for a reaction is noise. A Frost build is told by its knowing Ice Lance, a Frost talent on Forever: while you
-- know it nothing is registered with the game, and a change of talents is noticed without a reload.
-- /pt barrage frost on brings the sound back on Frost.
--
-- Quiet on Arcane Fire too, where the proc is fifth on the list and the sound belongs to Heating Up at 3 stacks
-- (HeatSound.lua). It goes by whether that sound is at work, so it comes back by itself where that one is
-- switched off or cannot work. /pt barrage fire on plays both.
--
--     /pt barrage              what is set, and whether the game accepted it
--     /pt barrage frost on|off the sound on Frost too, or quiet there (quiet unless set)
--     /pt barrage fire on|off  the sound beside the Heating Up sound, or quiet while that is at work (quiet unless set)
--     /pt barrage test         play the current sound
--     /pt barrage bell|ping|dink|chirp|bite    switch (plays it once)
--     /pt barrage id 400589    the buff's spell ID, should the game change it

local ADDON, ns = ...
local M = ns.Module("barrage", "Sound when Missile Barrage procs")
M.class = "MAGE"          -- shown beside its name in the window

local SOUNDS = { "bell", "ping", "dink", "chirp", "bite" }
local DEFAULT_ID = 400589   -- Missile Barrage's buff on Forever (the ID SpellActivationOverlay watches)
local ICE_LANCE = 1312002   -- Ice Lance: to know it is to be Frost
local handle, note
local was                  -- why it was quiet when last registered, or nil

local function Frost()
    local ok, yes = pcall(function()
        return (IsPlayerSpell and IsPlayerSpell(ICE_LANCE))
            or (C_SpellBook and C_SpellBook.IsSpellKnown and C_SpellBook.IsSpellKnown(ICE_LANCE))
    end)
    return ok and yes == true
end

local function Valid(name)
    for _, s in ipairs(SOUNDS) do if s == name then return true end end
    return false
end
local function Path()
    local name = Valid(M.db.sound) and M.db.sound or "bell"
    return "Interface\\AddOns\\" .. ADDON .. "\\Sounds\\" .. name .. ".ogg", name
end

-- Why there is to be no sound just now, and in words; nil where there is.
local function Quiet()
    if M.db.frost ~= true and Frost() then
        return "frost", "quiet while Ice Lance is talented (/pt barrage frost on for the sound on Frost too)"
    end
    local heat = ns.mods and ns.mods.heatsound
    if M.db.fire ~= true and heat and heat.Sounding and heat.Sounding() then
        return "fire", "quiet while the Heating Up sound is on (/pt barrage fire on for both)"
    end
end

local function Remove()
    if handle and C_UnitAuras and C_UnitAuras.RemoveAuraSound then pcall(C_UnitAuras.RemoveAuraSound, handle) end
    handle = nil
end

local function Register()
    Remove()
    local _, class = UnitClass("player")
    if class ~= "MAGE" then note = "idle, not a mage" return end
    if not M.on then note = "switched off" return end
    local why, words = Quiet()
    was = why
    if why then note = words return end
    local trigger = Enum and Enum.UnitAuraSoundTrigger and Enum.UnitAuraSoundTrigger.Added
    if not (C_UnitAuras and C_UnitAuras.AddAuraSound and trigger) then
        note = "this client has no aura sound call, nothing registered"
        return
    end
    local ok, id = pcall(C_UnitAuras.AddAuraSound, trigger, {
        unitToken = "player",
        spellID = tonumber(M.db.id) or DEFAULT_ID,
        soundFileName = (Path()),
        outputChannel = "Master",
    })
    if ok and id then
        handle = id
        note = "registered"
    else
        note = "the game refused it: " .. tostring(id)
    end
end

function M:Init()
    local ev = CreateFrame("Frame")
    ev:RegisterEvent("PLAYER_LOGIN")
    pcall(ev.RegisterEvent, ev, "SPELLS_CHANGED")
    ev:SetScript("OnEvent", function(_, event)
        -- the game says "spells changed" often: only a change of build is acted on
        if event == "SPELLS_CHANGED" and (Quiet()) == was then return end
        Register()
    end)
    if IsLoggedIn and IsLoggedIn() then Register() end
end

function M:Toggled() Register() end

function M.Refresh() if (Quiet()) ~= was then Register() end end           -- HeatSound.lua: it has come to work, or stopped

function M:Status()
    local _, name = Path()
    return name .. ", " .. tostring(note or "waiting for login")
end

M.Path = Path          -- for another tweak that wants to play this beside a sound of its own

function M.SetSound(name)
    if not Valid(name) then return end
    M.db.sound = name
    Register()
    PlaySoundFile((Path()), "Master")
end

function M:Command(rest)
    local word, arg = rest:match("^(%S*)%s*(%S*)")
    word = (word or ""):lower()
    if word == "test" then
        PlaySoundFile((Path()), "Master")
    elseif Valid(word) then
        M.SetSound(word)
        ns.say("barrage: sound is now " .. word .. ".")
    elseif word == "frost" and (arg == "on" or arg == "off") then
        M.db.frost = arg == "on"
        Register()
        ns.say("barrage: " .. (M.db.frost and "the sound plays on Frost too." or "quiet while Ice Lance is talented."))
    elseif word == "fire" and (arg == "on" or arg == "off") then
        M.db.fire = arg == "on"
        Register()
        ns.say("barrage: " .. (M.db.fire and "the sound plays beside the Heating Up sound." or "quiet while the Heating Up sound is on."))
    elseif word == "id" and tonumber(arg) then
        M.db.id = tonumber(arg)
        Register()
        ns.say("barrage: watching spell " .. M.db.id .. ". " .. tostring(note))
    else
        ns.say("barrage: " .. M:Status() .. " (spell " .. (tonumber(M.db.id) or DEFAULT_ID) .. ")")
        ns.say("/pt barrage test | " .. table.concat(SOUNDS, " | ") .. " | frost on|off | fire on|off | id <spellID>")
    end
end

M.name = "Missile Barrage sound"
M.desc = "The game plays a sound the moment Missile Barrage lands on you. It is registered with the client, so it works in combat and reads nothing. Quiet on Frost, and while the Heating Up sound is on, unless you tick the boxes. Mage only."
M.options = {
    { type = "choice", label = "Sound", values = SOUNDS, tip = "Picking one plays it.",
      get = function() local _, name = Path(); return name end, set = function(v) M.SetSound(v) end },
    { type = "button", label = "Play it", func = function() M:Command("test") end },
    { type = "toggle", label = "Play it on Frost too", tip = "Unticked, there is no sound while Ice Lance is talented: on Frost the proc is a filler, and the Arcane Missiles icon glows for it.",
      get = function() return M.db.frost == true end, set = function(v) M.db.frost = v and true or false; Register() end },
    { type = "toggle", label = "Play it beside the Heating Up sound", tip = "Unticked, there is no sound while the Heating Up sound is at work: on Arcane Fire that one asks for a Pyroblast now, and Missile Barrage can wait.",
      get = function() return M.db.fire == true end, set = function(v) M.db.fire = v and true or false; Register() end },
    { type = "number", label = "Buff spell ID", tip = "400589 on Forever. Change it only if the game changes the buff.",
      get = function() return tonumber(M.db.id) or DEFAULT_ID end,
      set = function(v) M.db.id = math.floor(v); Register() end },
}
