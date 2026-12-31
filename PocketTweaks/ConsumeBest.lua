-- The best of each kind: what the items in ConsumeData.lua have in common, and which is the better.
--
-- No tweak of its own, no events, no frames: a few functions on ns.ConsumeBest, for Consumables and Restock at
-- merchants.
--
-- A kind is what an item gives and how: "elixir: Intellect", "scroll: Stamina". An elixir of Intellect with a little
-- critical strike on top is still an elixir of Intellect. Flasks are one kind for B.Ranked, and so is food, since you
-- have one flask and one Well Fed at a time; B.Same keeps them apart by what they give.
--
-- B.Same needs nothing but the table: the items that give the same thing, the biggest first. B.Ranked weighs unlike
-- things against each other as well, by the weights of the Pawn add-on where it is there. Potions, weapon oils, water
-- and plain food rank by size, which is right for steps of one thing.
--
-- Not known, so assumed: that two items of one kind do not stack.

local ns = PocketTweaks
local B = {}
ns.ConsumeBest = B

local SINGLE = { flask = true, food = true }            -- one buff of the kind at a time, whatever it gives
local EXTRA = { CritRating = true, AnyCrit = true, SpellCritRating = true }   -- on top of what the kind is named for
local rows, byId, bySlot = {}, {}, {}
local cache, cacheKey = {}, nil

local function SlotOf(kind, stats)
    if SINGLE[kind] then return kind end
    local names = {}
    for stat in pairs(stats) do
        if not EXTRA[stat] then names[#names + 1] = stat end
    end
    if #names == 0 then for stat in pairs(stats) do names[#names + 1] = stat end end
    table.sort(names)
    return kind .. ": " .. table.concat(names, " and ")
end

for _, d in ipairs(ns.consumeData or {}) do
    local r = { id = d[1], kind = d[2], level = d[3], minutes = d[4], stats = d[5], name = d[6], skill = d[7] }
    r.slot = SlotOf(r.kind, r.stats)
    r.size = 0
    for _, n in pairs(r.stats) do r.size = r.size + n end
    rows[#rows + 1] = r
    byId[r.id] = r
    bySlot[r.slot] = bySlot[r.slot] or {}
    table.insert(bySlot[r.slot], r)
end

-- The other items that give a stat this one gives: of its own kind (elixir against elixir), or of
-- any kind with `anyKind`. For telling which buff the game meant by "a more powerful spell is
-- already active".
function B.Sharing(id, anyKind)
    local r, out = byId[id], {}
    if not r then return out end
    for _, o in ipairs(rows) do
        if o.id ~= id and (anyKind or o.kind == r.kind) then
            for stat in pairs(o.stats) do
                if r.stats[stat] and not EXTRA[stat] then
                    out[#out + 1] = o.id
                    break
                end
            end
        end
    end
    return out
end

function B.Row(id) return byId[id] end

-- The items that give the same thing in the same way as this one (elixirs of Intellect, food for Strength), usable at
-- `level` and with `skill` in First Aid, best first. Nothing is weighed against anything unlike it.
local alike
function B.Same(id, level, skill)
    local r, out = byId[id], {}
    if not r then return out end
    if not alike then
        alike = {}
        for _, o in ipairs(rows) do
            local slot = SINGLE[o.kind] and (o.kind .. " " .. SlotOf("", o.stats)) or o.slot
            if o.kind == "special" or o.kind == "bomb" then slot = "special " .. o.id end      -- these stack with one another
            o.alike = slot
            alike[slot] = alike[slot] or {}
            table.insert(alike[slot], o)
        end
        for _, list in pairs(alike) do
            table.sort(list, function(a, b)
                if a.size ~= b.size then return a.size > b.size end
                if a.minutes ~= b.minutes then return a.minutes > b.minutes end
                if a.level ~= b.level then return a.level > b.level end
                return a.id < b.id
            end)
        end
    end
    for _, o in ipairs(alike[r.alike]) do
        if o.level <= level and (not o.skill or o.skill <= (skill or 0)) then out[#out + 1] = o end
    end
    return out
end

-- Kinds kept in stock and never asked for by a reminder. Takes a kind ("potion: Heal") or a row's kind ("potion").
local STOCK = { potion = true, bandage = true, oil = true, drink = true, meal = true, stone = true, special = true, bomb = true }
function B.Stock(kind) return STOCK[(tostring(kind):match("^[^:]+"))] == true end
function B.Slot(id) local r = byId[id]; return r and r.slot end
function B.Count() return #rows end

-- The Pawn scales to judge on: those shown for this character, narrowed to the ones whose name
-- holds `pick` when given. { { name, label } }, or nil without Pawn.
function B.Scales(pick)
    local all, value = _G.PawnGetAllScalesEx, _G.PawnGetStatValue
    if type(all) ~= "function" or type(value) ~= "function" then return nil end
    local ok, list = pcall(all)
    if not ok or type(list) ~= "table" then return nil end
    local shown, picked = {}, {}
    pick = type(pick) == "string" and pick ~= "" and pick:lower() or nil
    for _, s in ipairs(list) do
        if type(s) == "table" and s.IsVisible and type(s.Name) == "string" then
            local one = { name = s.Name, label = s.LocalizedName or s.Name }
            shown[#shown + 1] = one
            if pick and tostring(one.label):lower():find(pick, 1, true) then picked[#picked + 1] = one end
        end
    end
    if #picked > 0 then return picked end
    return #shown > 0 and shown or nil
end

local function Weight(scale, stat)
    local ok, w = pcall(_G.PawnGetStatValue, scale, stat)
    return ok and type(w) == "number" and w or nil
end

-- What one point of a stat is worth on a scale. Pawn has no word on a few, so: critical strike of
-- no stated sort is the better of melee and spell, health is a tenth of stamina, mana a fifteenth
-- of intellect (what a point of each gives).
local function StatWorth(scale, stat)
    if stat == "AnyCrit" then
        return math.max(Weight(scale, "CritRating") or 0, Weight(scale, "SpellCritRating") or 0)
    end
    local w = Weight(scale, stat)
    if w then return w end
    if stat == "Health" then return (Weight(scale, "Stamina") or 0) / 10 end
    if stat == "Mana" then return (Weight(scale, "Intellect") or 0) / 15 end
    return 0
end

local function Value(r, scales)
    if not scales then return nil end
    local total = 0
    for _, s in ipairs(scales) do
        for stat, n in pairs(r.stats) do total = total + n * StatWorth(s.name, stat) end
    end
    return total / #scales
end

local function Better(a, b)
    if (a.value or 0) ~= (b.value or 0) then return (a.value or 0) > (b.value or 0) end
    if a.size ~= b.size then return a.size > b.size end
    if a.minutes ~= b.minutes then return a.minutes > b.minutes end
    if a.level ~= b.level then return a.level > b.level end
    return a.id < b.id
end

-- Forget what was worked out: the level, the scale or Pawn's weights may have changed.
function B.Forget() cache, cacheKey = {}, nil end

-- The items of a kind usable at `level`, best first: { { id, value, size, minutes, level } }.
-- value is nil without Pawn. Returns nil for flasks and food without Pawn (nothing to compare by),
-- and for bandages when `skill` (your First Aid) is not known: a bandage needs skill, and no level.
function B.Ranked(slot, level, pick, skill)
    local list = bySlot[slot]
    if not list then return nil end
    local key = tostring(level) .. "\1" .. tostring(pick or "") .. "\1" .. tostring(skill or "")
    if key ~= cacheKey then cache, cacheKey = {}, key end
    local hit = cache[slot]
    if hit ~= nil then return hit or nil end
    local scales = B.Scales(pick)
    local out
    local needsSkill = list[1].skill ~= nil
    if (scales or not SINGLE[slot]) and (skill or not needsSkill) then
        out = {}
        for _, r in ipairs(list) do
            if r.level <= level and (not r.skill or r.skill <= skill) then
                out[#out + 1] = { id = r.id, value = Value(r, scales), size = r.size, minutes = r.minutes, level = r.level }
            end
        end
        table.sort(out, Better)
    end
    cache[slot] = out or false
    return out
end

-- Every kind with the best item usable at `level`, the most valuable kind first:
-- { { slot, id, value, level, stats } }. Empty without Pawn.
function B.Kinds(level, pick)
    local out = {}
    if not B.Scales(pick) then return out end
    for slot in pairs(bySlot) do
        -- potions are stock for a moment of need, not upkeep: 30 seconds of spell damage does not
        -- belong in a list beside an hour of it.
        local stock = B.Stock(slot)
        local ranked = not stock and B.Ranked(slot, level, pick)
        local top = ranked and ranked[1]
        if top and (top.value or 0) > 0 then
            out[#out + 1] = { slot = slot, id = top.id, value = top.value, level = top.level, stats = byId[top.id].stats }
        end
    end
    table.sort(out, function(a, b)
        if a.value ~= b.value then return a.value > b.value end
        return a.slot < b.slot
    end)
    return out
end
