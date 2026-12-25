-- Real reminder: a line on screen when a dungeon boss that gives Tarnished Undermine Reals
-- dies, which stays until the Real is in your purse.
--
-- WHY: every boss of the level 50 and up dungeons gives a Real once a day, and Pix Xizzix in
-- Stranglethorn sells a best cloak, ring and trinket for them. The Real is in the boss's loot, so
-- a group that runs on before you have looted costs you one, and nothing says so.
--
-- WHICH BOSSES: the 79 known to drop the currency on Forever,
-- by the name the game gives the encounter. Small bosses with no Real (Lord Roccor, The Seven) are
-- left out. A boss on no list that turns out to give one is remembered, by its encounter number,
-- the first time a Real arrives within three minutes of its death.
--
-- HOW IT KNOWS
--   a kill: ENCOUNTER_END (with success) or BOSS_KILL. Both fire on Forever with plain numbers and
--     names, inside an instance too.
--   the Real arriving: the currency's count going up (3469), read when the game says a currency
--     changed and once a second while a reminder is up.
--   once a day: a boss that has paid this character since the game's daily reset is left out.
--     Whether the Reals turn over with that reset is a check: /pt real says if a boss left out
--     this way gave one after all, and the tick box takes the rule off.
--
-- WHAT IT SHOWS
--     Loot the Real: Vectus
--     Loot 4 Reals: Overlord Wyrmthalak, Halycon
-- with a coin sound as it comes up and once more after 20 seconds. It goes when the Real arrives,
-- after two minutes, on a click, or as you leave the dungeon. Nothing shows with a full purse.
--
--     /pt real            the purse, and what it has done this session
--     /pt real test       a sample for five seconds, with the sound

local _, ns = ...
local M = ns.Module("real", "A reminder to loot the Real from a dungeon boss")
M.group = "world"

local CURRENCY = 3469
local DEFAULTS = { y = 160, size = 20, sound = true, daily = true }
local HOLD, AGAIN, LEARN, SAME = 120, 20, 180, 10
local GOLD = "|cffffd100"

-- encounter name in small letters = how many Reals (Wowhead's "Dropped by" list for the currency)
local BOSSES = {
    -- Blackrock Spire
    ["general drakkisath"] = 3, ["overlord wyrmthalak"] = 3, ["warchief rend blackhand"] = 1, ["urok doomhowl"] = 1,
    ["the beast"] = 1, ["pyroguard emberseer"] = 1, ["highlord omokk"] = 1, ["shadow hunter vosh'gajin"] = 1,
    ["war master voone"] = 1, ["gizrul the slavener"] = 1, ["mother smolderweb"] = 1, ["halycon"] = 1,
    -- Scholomance
    ["darkmaster gandling"] = 1, ["vectus"] = 1, ["ras frostwhisper"] = 1, ["kirtonos the herald"] = 1,
    ["jandice barov"] = 1, ["marduk blackpool"] = 1, ["doctor theolen krastinov"] = 1, ["rattlegore"] = 1,
    ["lord alexei barov"] = 1, ["instructor malicia"] = 1, ["the ravenian"] = 1, ["lorekeeper polkelt"] = 1,
    ["lady illucia barov"] = 1,
    -- Stratholme (the game may name Dathrohan's fight after what he turns into)
    ["baron rivendare"] = 2, ["grand crusader dathrohan"] = 1, ["balnazzar"] = 1, ["cannon master willey"] = 1,
    ["the unforgiven"] = 1, ["magistrate barthilas"] = 1, ["ramstein the gorger"] = 1, ["ezra grimm"] = 1,
    ["timmy the cruel"] = 1, ["baroness anastari"] = 1, ["archivist galford"] = 1, ["postmaster malown"] = 1,
    ["maleki the pallid"] = 1, ["nerub'enkan"] = 1, ["malor the zealous"] = 1,
    -- Blackrock Depths
    ["emperor dagran thaurissan"] = 2, ["golem lord argelmach"] = 1, ["magmus"] = 1, ["ambassador flamelash"] = 1,
    ["lord incendius"] = 1, ["general angerforge"] = 1, ["fineous darkvire"] = 1, ["phalanx"] = 1, ["bael'gar"] = 1,
    ["hurley blackbreath"] = 1,
    -- Dire Maul
    ["pusillin"] = 1, ["zevrim thornhoof"] = 1, ["prince tortheldrin"] = 1, ["immol'thar"] = 1,
    ["alzzin the wildshaper"] = 1, ["illyanna ravenoak"] = 1, ["king gordok"] = 3, ["tendris warpwood"] = 1,
    ["magister kalendris"] = 1, ["hydrospawn"] = 1, ["lethtendris"] = 1,
    -- Sunken Temple (Wowhead has the Shade of Hakkar; the game calls the fight Avatar of Hakkar)
    ["shade of eranikus"] = 1, ["jammal'an the prophet"] = 1, ["morphaz"] = 1, ["atal'alarion"] = 1,
    ["shade of hakkar"] = 1, ["avatar of hakkar"] = 1, ["dreamscythe"] = 1,
    -- Blackmaw Hold
    ["impaan the imprisoner"] = 1, ["unbound spirit"] = 1, ["bonesnout the unbroken"] = 1, ["blackmaw behemoth"] = 1,
    ["withermaw"] = 1, ["varrox bleakhoof"] = 1, ["elder shaman bloodmane"] = 1,
    -- The Shaper's Terrace
    ["nanaya"] = 1, ["thunderhoof"] = 1, ["direhorn matriarch"] = 1, ["tor'rel"] = 1, ["titanosaur"] = 1,
    ["venomridge"] = 1,
}

local plain = ns.plain
local frame, text
local pending = {}                 -- bosses whose Real is not in yet, oldest first: { id, name, n, at, rung }
local lastKill = {}                -- [encounter number] = when, so the two kill events count once
local shown, have, polling, sample = nil, nil, false, nil
local other, left                  -- the last boss on no list, and the last one left out as paid today: { id, name, at }
local reminded, got, skipped, full = 0, 0, 0, false

local function Now() return (GetServerTime and GetServerTime()) or time() end

-- how many Reals you hold, and the most you can
local function Purse()
    local get = C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo
    if not get then return nil end
    local ok, info = pcall(get, CURRENCY)
    if not ok or type(info) ~= "table" then return nil end
    local q, cap = info.quantity, info.maxQuantity
    if not (plain(q) and type(q) == "number") then return nil end
    return q, (plain(cap) and type(cap) == "number" and cap > 0) and cap or nil
end

-- this character's record: [encounter number] = when it last paid
local function Mine()
    local guid = UnitGUID("player")
    if not (plain(guid) and type(guid) == "string") then return nil end
    M.db.got = type(M.db.got) == "table" and M.db.got or {}
    M.db.got[guid] = M.db.got[guid] or {}
    return M.db.got[guid]
end

-- when today began, by the game's daily reset. With no word from the game, only the last few hours count.
local function DayStart()
    local now, togo = Now(), GetQuestResetTime and GetQuestResetTime()
    if plain(togo) and type(togo) == "number" and togo > 0 and togo <= 86400 then return now + togo - 86400 end
    return now - 4 * 3600
end

local function PaidToday(id)
    local mine = Mine()
    local at = mine and mine[id]
    return (at and at >= DayStart()) or false
end

local function Paid(id)
    local mine = Mine()
    if mine then mine[id] = Now() end
    got = got + 1
end

local function Ring()
    if not M.db.sound then return end
    pcall(PlaySound, (SOUNDKIT and SOUNDKIT.LOOT_WINDOW_COIN_SOUND) or 120, "Master")
end

local function Line()
    if sample then return sample end
    if #pending == 0 then return nil end
    local names, n = {}, 0
    for i, p in ipairs(pending) do names[i] = p.name; n = n + p.n end
    if n == 1 then return GOLD .. "Loot the Real|r: " .. names[1] end
    return ("%sLoot %d Reals|r: %s"):format(GOLD, n, table.concat(names, ", "))
end

local Draw

local function Dismiss()
    wipe(pending)
    sample = nil
    Draw()
end

-- Its usual place, for the column of lines that make room for each other; none once you have set your own.
local function Home() return M.db.y == DEFAULTS.y and DEFAULTS.y or nil end

local function Build()
    if frame then return end
    frame = CreateFrame("Frame", "PocketTweaksReal", UIParent)
    frame:SetSize(420, 28)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, M.db.y)
    ns.Stack("over", frame, Home)
    frame:SetFrameStrata("HIGH")
    frame:EnableMouse(true)
    frame:SetScript("OnMouseUp", Dismiss)
    text = frame:CreateFontString(nil, "OVERLAY")
    text:SetFont(STANDARD_TEXT_FONT, M.db.size, "OUTLINE")
    text:SetPoint("CENTER")
    frame:Hide()
end

local function Place()
    if not frame then return end
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, M.db.y)
    ns.Stack("over", frame, Home)
    text:SetFont(STANDARD_TEXT_FONT, M.db.size, "OUTLINE")
end

function Draw()
    local line = Line()
    if line then
        Build()
        if line ~= shown then
            text:SetText(line)
            local w = text:GetStringWidth()
            frame:SetSize(((plain(w) and type(w) == "number" and w > 0) and w or 400) + 24, 28)   -- no wider than the words: it takes clicks
        end
        frame:Show()
    elseif frame then
        frame:Hide()
    end
    shown = line
end

-- The purse against what it held at the last look. A rise pays off the oldest reminders first.
local function Check()
    local q = Purse()
    if not q then return end
    local rise = have and (q - have) or 0
    have = q
    if rise <= 0 then return end
    local now = GetTime()
    if #pending == 0 then
        if left and now - left.at <= LEARN then
            -- a boss left out as paid today gave a Real after all: the daily rule is not what was assumed
            M.db.dailyWrong = (tonumber(M.db.dailyWrong) or 0) + 1
            Paid(left.id)
            left = nil
        elseif other and now - other.at <= LEARN then
            M.db.learnt = type(M.db.learnt) == "table" and M.db.learnt or {}
            M.db.learnt[other.id] = other.name or true
            Paid(other.id)
            other = nil
        end
        return
    end
    while rise > 0 and pending[1] do
        local p = table.remove(pending, 1)
        rise = rise - p.n
        Paid(p.id)
    end
    Draw()
end

local function Poll()
    if #pending == 0 then polling = false return end
    Check()
    local now = GetTime()
    for i = #pending, 1, -1 do
        local p = pending[i]
        if now - p.at >= HOLD then
            table.remove(pending, i)
        elseif not p.rung and now - p.at >= AGAIN then
            p.rung = true
            Ring()
        end
    end
    Draw()
    if #pending == 0 then polling = false return end
    C_Timer.After(1, Poll)
end

local function Killed(id, name)
    if not M.on then return end
    if not (plain(id) and type(id) == "number") then return end
    if not (plain(name) and type(name) == "string" and name ~= "") then name = nil end
    local now = GetTime()
    if lastKill[id] and now - lastKill[id] < SAME then return end
    lastKill[id] = now
    local n = (name and BOSSES[name:lower()]) or (type(M.db.learnt) == "table" and M.db.learnt[id] and 1)
    if not n then other = { id = id, name = name, at = now } return end
    local q, cap = Purse()
    full = (q and cap and q >= cap) or false
    if full then return end
    if M.db.daily and PaidToday(id) then
        skipped = skipped + 1
        left = { id = id, name = name, at = now }
        if #pending == 0 then have = q or have end
        return
    end
    if #pending == 0 then have = q or have end
    pending[#pending + 1] = { id = id, name = name or "the boss", n = n, at = now }
    reminded = reminded + 1
    Ring()
    Draw()
    if not polling then polling = true C_Timer.After(1, Poll) end
end

local function Inside()
    local inside = IsInInstance()
    return plain(inside) and inside or false
end

local function Sample()
    sample = GOLD .. "Loot the Real|r: a sample"
    Ring()
    Draw()
    C_Timer.After(5, function() sample = nil Draw() end)
end

function M:Init()
    for k, v in pairs(DEFAULTS) do
        if type(M.db[k]) ~= type(v) then M.db[k] = v end
    end
    -- a boss's last payment is of no use after two days
    if type(M.db.got) == "table" then
        local old = Now() - 2 * 86400
        for _, mine in pairs(M.db.got) do
            if type(mine) == "table" then
                for id, at in pairs(mine) do
                    if type(at) ~= "number" or at < old then mine[id] = nil end
                end
            end
        end
    end
    local ev = CreateFrame("Frame")
    for _, name in ipairs({ "ENCOUNTER_END", "BOSS_KILL", "CURRENCY_DISPLAY_UPDATE", "PLAYER_ENTERING_WORLD" }) do
        pcall(ev.RegisterEvent, ev, name)
    end
    ev:SetScript("OnEvent", function(_, event, id, name, _, _, success)
        if event == "ENCOUNTER_END" then
            if plain(success) and (success == 1 or success == true) then Killed(id, name) end
        elseif event == "BOSS_KILL" then
            Killed(id, name)
        elseif event == "CURRENCY_DISPLAY_UPDATE" then
            if M.on then Check() end
        else
            have = Purse() or have
            if not Inside() and #pending > 0 then Dismiss() end
        end
    end)
end

function M:Toggled()
    if not M.on then Dismiss() end
end

function M:Status()
    local q, cap = Purse()
    local s
    if not q then
        s = "the purse cannot be read here"
    elseif cap and q >= cap then
        s = ("%d of %d Reals: full, so no reminders"):format(q, cap)
    else
        s = cap and ("%d of %d Reals"):format(q, cap) or (q .. " Reals")
    end
    s = s .. ("; this session %d reminded, %d looted"):format(reminded, got)
    if skipped > 0 then s = s .. (", %d left out as paid today"):format(skipped) end
    local wrong = tonumber(M.db.dailyWrong) or 0
    if wrong > 0 then
        s = s .. ("; %d %s left out as paid today gave a Real all the same, so the once a day rule may be off"):format(wrong, wrong == 1 and "boss" or "bosses")
    end
    return s
end

function M:Command(rest)
    local word = (rest or ""):lower():match("^(%S*)")
    if word == "test" then
        Sample()
    else
        ns.say("real: " .. M:Status() .. ". /pt real test shows a sample.")
    end
end

M.name = "Undermine Real reminder"
M.desc = "A line on screen when a dungeon boss that gives Tarnished Undermine Reals dies. It stays until the Real is in your purse, for two minutes at most, and a click puts it away. Nothing shows for a boss that has already paid you today, or with a full purse."
M.options = {
    { type = "toggle", label = "Sound",
      tip = "A coin sound as the line comes up, and once more after 20 seconds if the Real is still not looted.",
      get = function() return M.db.sound end, set = function(on) M.db.sound = on and true or false end },
    { type = "toggle", label = "Leave out a boss that has paid today",
      tip = "Each boss gives its Real once a day. Untick this if a boss you had already looted today turns out to give another.",
      get = function() return M.db.daily end, set = function(on) M.db.daily = on and true or false end },
    { type = "slider", label = "Height (from screen centre)", min = -400, max = 400, step = 5,
      get = function() return M.db.y end, set = function(v) M.db.y = v Place() end },
    { type = "slider", label = "Text size", min = 12, max = 40, step = 1,
      get = function() return M.db.size end, set = function(v) M.db.size = v Place() end },
    { type = "button", label = "Show a sample for 5 seconds", func = Sample },
}

M._test = { Shown = function() return shown end, Frame = function() return frame end, pending = pending, bosses = BOSSES }
