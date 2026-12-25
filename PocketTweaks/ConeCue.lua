-- Cone of Cold sound: a sound as the fifth Winter's Chill lands on your target, when Cone of Cold is due.
--
-- Sims of a Frost mage (20,000 fights each at 2, 3, 5 and 8 minutes) put Cone of Cold at 5 stacks of Winter's Chill
-- every time, with Fingers of Frost or without: at 4 or 3 with Fingers of Frost is up to 2 and 3% behind, and holding at
-- 5 for it about 5%. A glow on the Cone of Cold tile while Winter's Chill is at exactly 5 (EllesmereUI's Bar Glow can do
-- it) is that rule already. Glows have no sound, though, and in a fight the game draws that glow through a gate of its
-- own, so no addon learns when it lights.
--
-- HOW. The game keeps auras from addons in a fight, so the stacks are counted from your own casts, which read plainly:
-- each Frostbolt adds one as it lands (it flies at 28 yards a second, so half a second at Cone of Cold's reach), each Ice
-- Lance with Fingers of Frost up adds one (38 yards a second), and Cone of Cold takes them all; they last 15 seconds from
-- the last one (Forever's tables: SpellMisc and SpellDuration). With 5 points in Winter's Chill and the top rank of
-- Frostbolt every bolt adds one (a lower rank only sometimes). Where the game lets the target's debuffs be read (out of a
-- fight, a target dummy) it reads the real count instead. The count is kept for each target whose GUID can be read; where
-- it cannot (a raid), for whatever you are targeting. If Cone of Cold is cooling down as the fifth lands, the sound waits
-- for it. Should the game ever glow Cone of Cold by itself (SPELL_ACTIVATION_OVERLAY_GLOW_SHOW), that is noted, to look
-- at in /pt conecue: what such a glow would mean on Forever is not known, so it rings nothing.
--
-- Limits: a Frostbolt that misses or is resisted still counts, and so does an Ice Lance on Fingers of Frost where the game
-- will not say whether Fingers of Frost was up (it is cast for little else), so now and then the sound comes a stack early;
-- the glow on the tile is the true count. A Cone of Cold that misses is taken to have used them.
--
--     /pt conecue            the state, and what it heard since the reload
--     /pt conecue test       play the sound
--     /pt conecue chirp      choose the sound
--     /pt conecue again 3    play it again after 3 seconds while Cone of Cold waits (0: once)

local ADDON, ns = ...
local M = ns.Module("conecue", "Cone of Cold sound: at 5 Winter's Chill, when it is due")
M.class = "MAGE"          -- shown beside its name in the window

local SOUNDS = { "chirp", "glow", "dink", "ping", "bell", "bite", "deep", "drop", "fall", "strike", "throb", "null" }
local FROSTBOLT = { [116] = true, [205] = true, [837] = true, [7322] = true, [8406] = true, [8407] = true, [8408] = true,
                    [10179] = true, [10180] = true, [10181] = true, [25304] = true }
local CONE = { [120] = true, [8492] = true, [10159] = true, [10160] = true, [10161] = true }
local LANCE = { [1240047] = true }
local COLD_SNAP = 12472
local CHILL, TALENT, FINGERS = 12579, 11180, 400669
local BARRIER = { 11426, 13031, 13032, 13033 }    -- Ice Barrier, deep in the frost tree: a frost build if the talent will not say
local MOST, LASTS = 5, 15                         -- stacks, and the seconds they stand from the last one
local BOLT_FLIES, LANCE_FLIES = 0.5, 0.35         -- seconds to land from Cone of Cold's reach, with room to spare
local CONE_CD = 10                                -- its cooldown, for when the game will not say
local APART = 1                                   -- seconds between two sounds at the least
local AGAIN_MOST = 10

local slots = {}                                  -- by target: { n, till, rung, again }
local sent = {}                                   -- cast GUID -> { key, fingers }
local coneAt = nil                                -- your last Cone of Cold, for its cooldown where the game hides it
local lastPlay = -10
M.seen = { counted = 0, read = 0, hidden = 0, plays = 0, overlay = 0 }

local function IsMage()
    local _, class = UnitClass("player")
    return class == "MAGE"
end

local function Knows(id)
    if type(IsPlayerSpell) ~= "function" then return false end
    local ok, yes = pcall(IsPlayerSpell, id)
    return ok and ns.plain(yes) and yes == true
end

local function KnowsCone()
    for id in pairs(CONE) do if Knows(id) then return true end end
    return false
end

-- Winter's Chill in the talents: the talent known, or, should the game not count a talent as known, Ice Barrier.
local function Chilling()
    if Knows(TALENT) then return true end
    for _, id in ipairs(BARRIER) do if Knows(id) then return true end end
    return false
end

-- At work: a mage with Winter's Chill in the talents and Cone of Cold known.
local function Working() return M.on and IsMage() and Chilling() and KnowsCone() end

local function Sound()
    for _, s in ipairs(SOUNDS) do if s == M.db.sound then return s end end
    return SOUNDS[1]
end

local function Path() return "Interface\\AddOns\\" .. ADDON .. "\\Sounds\\" .. Sound() .. ".ogg" end

function M.Play()
    if PlaySoundFile then PlaySoundFile(Path(), "Master") end
end

local function Again()
    local v = tonumber(M.db.again)
    return v and v > 0 and math.min(v, AGAIN_MOST) or 0
end

-- Which count a cast belongs to: the target's GUID where it can be read, else the target as such.
local function KeyOf(unit)
    if type(UnitGUID) ~= "function" then return "target" end
    local ok, g = pcall(UnitGUID, unit or "target")
    if ok and g ~= nil and ns.plain(g) and type(g) == "string" and g ~= "" then return g end
    return "target"
end

local function Slot(key)
    local s = slots[key]
    if not s then s = { n = 0 }; slots[key] = s end
    if s.till and GetTime() > s.till then s.n, s.till, s.rung = 0, nil, nil end
    return s
end

-- Whether the game lets auras be read just now: false where it says they are secret.
local function Readable()
    local should = C_Secrets and C_Secrets.ShouldAurasBeSecret
    if type(should) ~= "function" then return true end
    local ok, hide = pcall(should)
    return ok and ns.plain(hide) and not hide
end

-- The real count on the target, where the game lets it be read: the stacks and when they go. nil where hidden.
-- With note, what it found goes into the counts /pt conecue gives (only as a stack lands: UNIT_AURA comes all the time).
local function Read(note)
    local function Hid() if note then M.seen.hidden = M.seen.hidden + 1 end return nil end
    local get = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    if type(get) ~= "function" or not Readable() then return Hid() end
    for i = 1, 40 do
        local ok, a = pcall(get, "target", i, "HARMFUL|PLAYER")
        if not ok or not ns.plain(a) then return Hid() end
        if a == nil then if note then M.seen.read = M.seen.read + 1 end return 0 end
        if type(a) ~= "table" then return nil end
        local id = a.spellId
        if not ns.plain(id) then return Hid() end
        if id == CHILL then
            local n, till = a.applications, a.expirationTime
            if not (ns.plain(n) and ns.plain(till)) then return Hid() end
            if note then M.seen.read = M.seen.read + 1 end
            return math.max(1, tonumber(n) or 1), tonumber(till)
        end
    end
    return nil
end

-- Seconds until Cone of Cold can be cast: the game's cooldown where it says, else your own last cast's.
local function ConeWait()
    local get = C_Spell and C_Spell.GetSpellCooldown
    if type(get) == "function" then
        local ok, info = pcall(get, 10161)
        if ok and type(info) == "table" and ns.plain(info.startTime) and ns.plain(info.duration) then
            local start, dur = tonumber(info.startTime) or 0, tonumber(info.duration) or 0
            if dur <= 1.5 then return 0 end                         -- ready, or only the global cooldown
            return math.max(0, start + dur - GetTime())
        end
    end
    if coneAt then return math.max(0, coneAt + CONE_CD - GetTime()) end
    return 0
end

local Check
local function Ring(key)
    local s = slots[key]
    if not s or s.n < MOST then return end
    if GetTime() - lastPlay >= APART then
        lastPlay = GetTime()
        M.seen.plays = M.seen.plays + 1
        M.Play()
    end
    local again = Again()
    if again > 0 then
        s.again = (s.again or 0) + 1
        local token = s.again
        C_Timer.After(again, function()
            local now = slots[key]
            if now == s and s.rung and s.again == token and s.n >= MOST and not (s.till and GetTime() > s.till) then Ring(key) end
        end)
    end
end

-- At 5 on the target in hand and not yet rung: ring, once Cone of Cold is ready.
Check = function(key)
    if not Working() then return end
    local s = slots[key]
    if not s or s.n < MOST then if s then s.rung = nil end return end
    if s.rung or s.waiting then return end
    if key ~= KeyOf("target") then return end
    local wait = ConeWait()
    if wait > 0.05 then
        s.waiting = true
        C_Timer.After(wait, function() s.waiting = nil; Check(key) end)
        return
    end
    s.rung = true
    Ring(key)
end

-- The count for a target as it stands: the game's own where it can be read.
local function Look(key, note)
    if key ~= KeyOf("target") then return false end
    local n, till = Read(note)
    if n == nil then return false end
    local s = Slot(key)
    if n < MOST then s.rung = nil end
    s.n = n
    s.till = n > 0 and till or nil
    return true
end

-- A stack of yours landing on a target.
local function Land(key)
    if Look(key, true) then Check(key) return end
    local s = Slot(key)
    s.n = math.min(MOST, s.n + 1)
    s.till = GetTime() + LASTS
    M.seen.counted = M.seen.counted + 1
    Check(key)
end

-- Fingers of Frost up, as an Ice Lance is sent: true, false, or nil where the game will not say (it is counted then).
local function Fingers()
    local get = C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID
    if type(get) ~= "function" then return nil end
    local ok, a = pcall(get, FINGERS)
    if not ok or not ns.plain(a) then return nil end
    if a ~= nil then return true end
    if Readable() and not ns.Inside() then return false end      -- in an instance a miss is no proof
    return nil
end

local function Sent(unit, castGUID, spellID)
    if unit ~= "player" or castGUID == nil or not ns.plain(castGUID) or not ns.plain(spellID) then return end
    if not (FROSTBOLT[spellID] or LANCE[spellID] or CONE[spellID]) then return end
    local rec = { key = KeyOf("target") }
    if LANCE[spellID] then rec.fingers = Fingers() end         -- false kept as false (an `x and false or nil` gives nil)
    sent[castGUID] = rec
end

local function Cast(unit, castGUID, spellID)
    if unit ~= "player" or spellID == nil or not ns.plain(spellID) then return end
    if spellID == COLD_SNAP then coneAt = nil return end
    if not (FROSTBOLT[spellID] or LANCE[spellID] or CONE[spellID]) then return end
    local was = castGUID ~= nil and ns.plain(castGUID) and sent[castGUID]
    if was then sent[castGUID] = nil end
    local key = was and was.key or KeyOf("target")
    if CONE[spellID] then
        coneAt = GetTime()
        local s = Slot(key)
        s.n, s.till, s.rung, s.waiting, s.again = 0, nil, nil, nil, nil
        return
    end
    if LANCE[spellID] and was and was.fingers == false then return end
    C_Timer.After(FROSTBOLT[spellID] and BOLT_FLIES or LANCE_FLIES, function() Land(key) end)
end

local function Targeted()
    for k, s in pairs(slots) do
        if s.till and GetTime() > s.till then slots[k] = nil end
    end
    local key = KeyOf("target")
    Look(key)
    Check(key)
end

local function Glowed(spellID)
    if spellID == nil or not ns.plain(spellID) or not CONE[spellID] then return end
    local s = slots[KeyOf("target")]
    M.seen.overlay = M.seen.overlay + 1
    M.seen.overlayAt = s and s.n or 0                -- what the count said as it came
end

function M:Init()
    local f = CreateFrame("Frame")
    for _, name in ipairs({ "UNIT_SPELLCAST_SENT", "UNIT_SPELLCAST_SUCCEEDED", "PLAYER_TARGET_CHANGED", "PLAYER_DEAD",
                            "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW" }) do pcall(f.RegisterEvent, f, name) end
    if f.RegisterUnitEvent then pcall(f.RegisterUnitEvent, f, "UNIT_AURA", "target") else pcall(f.RegisterEvent, f, "UNIT_AURA") end
    f:SetScript("OnEvent", function(_, event, a, b, c, d)
        if not (M.on and IsMage()) then return end
        local ok, err = true, nil
        if event == "UNIT_SPELLCAST_SENT" then
            ok, err = pcall(Sent, a, c, d)                         -- (unit, target name, cast GUID, spell)
        elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
            ok, err = pcall(Cast, a, b, c)                         -- (unit, cast GUID, spell)
        elseif event == "PLAYER_TARGET_CHANGED" then
            ok, err = pcall(Targeted)
        elseif event == "UNIT_AURA" then
            if a == "target" then ok, err = pcall(Targeted) end
        elseif event == "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW" then
            ok, err = pcall(Glowed, a)
        elseif event == "PLAYER_DEAD" then
            wipe(slots); wipe(sent)
        end
        if not ok then M.err = tostring(err) end
    end)
end

function M:Toggled()
    wipe(slots); wipe(sent)
end

function M:Status()
    if not IsMage() then return "idle, not a mage" end
    if not Chilling() then return "silent: these talents have no Winter's Chill" end
    if not KnowsCone() then return "silent: you do not know Cone of Cold" end
    local s = slots[KeyOf("target")]
    local now = s and not (s.till and GetTime() > s.till) and s.n or 0
    local again = Again()
    return Sound() .. " as the fifth Winter's Chill lands on your target" .. (again > 0 and (", and again every " .. again .. " seconds until you Cone") or "")
        .. ". Your target has " .. now .. " now, as counted"
end

local function Choose(name)
    M.db.sound = name ~= SOUNDS[1] and name or nil
    M.Play()
end

local function SetAgain(v)
    v = tonumber(v)
    if not v or v < 0 or v > AGAIN_MOST then return false end
    M.db.again = v > 0 and v or nil
    return true
end

function M:Command(rest)
    local word, arg = (rest or ""):lower():match("^(%S*)%s*(.-)%s*$")
    for _, s in ipairs(SOUNDS) do
        if s == word then
            Choose(s)
            ns.say("Cone of Cold sound: " .. s .. ".")
            return
        end
    end
    if word == "test" then M.Play() return end
    if word == "again" then
        if SetAgain(arg) then
            ns.say(Again() > 0 and ("Cone of Cold sound: again every " .. Again() .. " seconds until you Cone.") or "Cone of Cold sound: once.")
        else
            ns.say("/pt conecue again 0-" .. AGAIN_MOST .. " (0: once)")
        end
        return
    end
    ns.say("Cone of Cold sound: " .. (M.on and M:Status() or "off") .. ".")
    local s = M.seen
    print(("  since the last reload: %d stacks counted from your casts; the game let them be read %d times and hid them %d times; played %d time%s%s"):format(
        s.counted, s.read, s.hidden, s.plays, s.plays == 1 and "" or "s", s.overlay > 0 and ("; the game glowed Cone of Cold itself " .. s.overlay .. " times, the last at a count of " .. (s.overlayAt or 0)) or ""))
    print("  /pt conecue test | again 0-" .. AGAIN_MOST .. " | " .. table.concat(SOUNDS, " | "))
end

M.name = "Cone of Cold sound"
M.desc = "Plays a sound as the fifth Winter's Chill lands on your target, when Cone of Cold is due: the sims put it at 5 stacks every time, with Fingers of Frost or without. The game hides the stacks in a fight, so they are counted from your own casts (each Frostbolt, and each Ice Lance on Fingers of Frost, adds one as it lands; Cone of Cold takes them; they last 15 seconds), and read from the game where it allows. If Cone of Cold is cooling down, the sound waits for it. Mage only, with Winter's Chill in the talents."
M.group = "combat"
M.options = {
    { type = "choice", label = "Sound", values = SOUNDS, tip = "Picking one plays it.", get = Sound, set = Choose },
    { type = "number", label = "Again after (seconds, 0 for once)", tip = "0 to 10; once unless changed. Plays it again while Cone of Cold waits.",
      get = Again, set = SetAgain },
    { type = "button", label = "Play it", func = function() M.Play() end },
}

M._test = { Slots = slots, Count = function()
    local s = slots[KeyOf("target")]
    if not s or (s.till and GetTime() > s.till) then return 0 end
    return s.n
end }
