-- "Dispelled" and "Purged" when your dispel goes off.
--
-- One line above the middle of the screen as a dispel of yours (or your pet's) lands: the word (gold for a
-- dispel, light purple for a purge), and under it who it was cast on. "Purged" for magic taken off an enemy, "Spellstolen" for a mage's Spellsteal, "Dispelled" for
-- anything taken off a friend.
--
-- WHAT IT CANNOT SAY: which buff or debuff came off, or whether anything did. On this client the combat log is
-- closed to addons, so the only thing known is that your spell was cast and at whom. A dispel that finds nothing to
-- remove still shows the line.
--
-- HOW: your own casts are told in plain terms. UNIT_SPELLCAST_SENT names the target as the cast leaves, and
-- UNIT_SPELLCAST_SUCCEEDED says it went off. Both are listened for on you and your pet only, and only while on.
-- The spells are known by name, so every rank counts.
--
--     /pt dispelsay                   the state
--     /pt dispelsay test | move | reset | size 14 | hold 2.5

local _, ns = ...
local M = ns.Module("dispelsay", "Says \"Dispelled\" or \"Purged\" when your dispel goes off")

-- "foe": always cast at an enemy. "friend": always at a friend. "either": goes by who the target is.
local SPELLS = {
    ["Purge"] = "foe", ["Spellsteal"] = "steal", ["Tranquilizing Shot"] = "foe", ["Devour Magic"] = "either",
    ["Dispel Magic"] = "either", ["Mass Dispel"] = "either",
    ["Cleanse"] = "friend", ["Purify"] = "friend", ["Remove Curse"] = "friend", ["Remove Lesser Curse"] = "friend",
    ["Cure Poison"] = "friend", ["Abolish Poison"] = "friend", ["Cure Disease"] = "friend", ["Abolish Disease"] = "friend",
    ["Cleanse Spirit"] = "friend", ["Remove Corruption"] = "friend",
}
local line, listener
local sent = {}                 -- [castGUID] = the target's name, for the casts on their way
local kinds = {}                -- [spellID] = its kind, or false: looked up once

local function Kind(spell)
    if not ns.plain(spell) or type(spell) ~= "number" then return nil end
    local k = kinds[spell]
    if k == nil then
        local name
        if type(C_Spell) == "table" and type(C_Spell.GetSpellName) == "function" then
            local ok, n = pcall(C_Spell.GetSpellName, spell)
            if ok and ns.plain(n) then name = n end
        end
        k = name and SPELLS[name] or false
        kinds[spell] = k
    end
    return k or nil
end

local function Foe(unit)
    local ok, foe = pcall(UnitCanAttack, "player", unit)
    if ok and ns.plain(foe) then return foe and true or false end
    return nil
end

local function Went(unit, cast, spell)
    local kind = Kind(spell)
    if not kind then return end
    local whom = ns.plain(cast) and cast ~= nil and sent[cast] or nil
    if ns.plain(cast) and cast ~= nil then sent[cast] = nil end
    local word
    if kind == "steal" then
        word = "Spellstolen"
    elseif kind == "foe" or (kind == "either" and Foe(unit == "pet" and "pettarget" or "target")) then
        word = "Purged"
    else
        word = "Dispelled"
    end
    if whom == nil or whom == "" then whom = nil end
    if word == "Dispelled" then
        line:Show(word, whom, 1, 0.82, 0.2)
    else
        line:Show(word, whom, 0.8, 0.62, 1)
    end
end

local function Sent(unit, target, cast, spell)
    if not Kind(spell) or not ns.plain(cast) or cast == nil then return end
    if next(sent) then wipe(sent) end                      -- one cast is on its way at a time: nothing piles up
    sent[cast] = ns.plain(target) and target or nil
end

function M:Init()
    line = ns.Line(M, { name = "PocketTweaksDispelSay", at = { "CENTER", 0, 76 }, size = 14, hold = 2.5,
                        sample = function(l) l:Show("Purged", "Whoever had it", 0.8, 0.62, 1) end })
    listener = CreateFrame("Frame")
    listener:SetScript("OnEvent", function(_, event, unit, a, b, c)
        if not M.on then return end
        if event == "UNIT_SPELLCAST_SENT" then Sent(unit, a, b, c) else Went(unit, a, b) end
    end)
    self:Toggled()
end

function M:Toggled()
    if not listener then return end
    if M.on then
        listener:RegisterUnitEvent("UNIT_SPELLCAST_SENT", "player")
        listener:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "pet")
    else
        listener:UnregisterEvent("UNIT_SPELLCAST_SENT")
        listener:UnregisterEvent("UNIT_SPELLCAST_SUCCEEDED")
        wipe(sent)
        line:Hide()
    end
end

function M:Status()
    if not M.on then return nil end
    return line.shown .. " shown this session"
end

function M:Command(rest)
    local word, more = (rest or ""):lower():match("^(%S*)%s*(.-)%s*$")
    if line:Command(word, more) then return end
    ns.say("dispelsay: " .. (M.on and "on, " .. M:Status() or "off") .. ". test, move, reset, size 14, hold 2.5")
end

M.name = "Dispel and purge messages"
M.desc = "One line as a dispel of yours or your pet's goes off: Purged for an enemy, Spellstolen for Spellsteal, Dispelled for a friend, with who it was cast on. The game does not tell addons what came off, or whether anything did, so the line shows for every cast."
M.group = "combat"
M.options = {}
function M:BuildOptions() if #M.options == 0 then line:Options(M.options) end end

M._test = { Line = function() return line end, Sent = function() return sent end, SPELLS = SPELLS }
