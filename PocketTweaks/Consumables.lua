-- Consumables: a list of what you bring to a raid, a dungeon or a levelling session, how much of it, and what is short.
--
-- WHAT IT DOES
--   You make a list for each: raid night, dungeons, levelling, and lists of your own. Each keeps enough for its hours:
--   an elixir that lasts an hour is wanted three times for three hours, plus the spares you set for wipes. The window
--   (ConsumablesWindow.lua) shows what is on you, what is missing and what is short; the shopping list adds it up.
--   On the screen (ConsumablesScreen.lua) what is missing before a pull stands as buttons to click, a ready check
--   brings them up, and one line in a city says that you are short.
--
--     /pt consumables                    open or close the window
--     /pt consumables shop               the shopping list
--     /pt consumables ready              show what is missing now, as a ready check does
--     /pt consumables add <item> [n]     put an item on the list in use (and keep n of it)
--     /pt consumables remove <item>
--     /pt consumables show always | ready | off
--
-- What merchants sell (water, plain food, reagents, ammo) is the list of Restock at merchants, shown in the same
-- window: that tweak buys it, and this one only adds it up.
--
-- HOW IT KNOWS WHAT IS ON YOU
--   The game's own list of your buffs, out of a fight. In an instance the game may keep a buff from add-ons, so each
--   elixir, flask or scroll you use is noted with the time it lasts, and a note counts where the game shows nothing.
--   In a fight nothing is asked for.
--
-- This file is the lists and the sums; it draws nothing.

local _, ns = ...
local M = ns.Module("consumables", "Consumables for raids, dungeons and levelling: what is on you, what is short, what to buy")
M.watch = {}                                    -- functions called when anything here may have changed

local B = ns.ConsumeBest
local plain = ns.plain
local OIL_CHARGES = 5                           -- on a full oil, until its tooltip has been read
local GUARD = 1.6                               -- seconds after a click in which the same thing is not asked for again
local HOLD = 600                                -- an item the game refused for a stronger one is left alone this long
local RECENT = 5
local OWED = 24 * 3600                          -- what was bought at the auction house is expected in the bags for this long
local READY_LEFT = 5                            -- minutes left that count as nearly out at a ready check
local FOOD_CLASS = 0

local HOME = {                                  -- the three every character has, with what each starts at
    { key = "raid", name = "Raid night", hours = 3, spare = 2, place = "raids" },
    { key = "dungeon", name = "Dungeons", hours = 1.5, spare = 1, place = "dungeons" },
    { key = "level", name = "Levelling", hours = 1, spare = 0 },
}
local HOME_OF = {}
for _, h in ipairs(HOME) do HOME_OF[h.key] = h end
local MOST_LISTS = 6

local usedAt = {}                               -- [buff] = when a click used an item for it
local heldBack = {}                             -- [item] = until when it is not asked for
local lastUse                                   -- { id, at }: the button clicked last
local undo                                      -- the lists as they were before the last change
local charges = {}                              -- [oil] = the charges on each one held, until the bags change
local pending                                   -- items whose use the game has not told us yet
local spells = {}                               -- [spell] = the table's row for the item that casts it

local function Number(v) return type(v) == "number" and plain(v) end
local function Clock() return (GetServerTime and GetServerTime()) or (time and time()) or GetTime() end
local function Fighting() return InCombatLockdown and InCombatLockdown() and true or false end

-------------------------------------------------------------------------------
-- The record
-------------------------------------------------------------------------------
local function Me()
    local guid = UnitGUID("player")
    if type(guid) ~= "string" or not plain(guid) then return nil end
    if type(M.db.chars) ~= "table" then M.db.chars = {} end
    local me = M.db.chars[guid]
    if type(me) ~= "table" then me = {}; M.db.chars[guid] = me end
    if type(me.lists) ~= "table" then me.lists = {} end
    for i, h in ipairs(HOME) do
        local l = me.lists[i]
        if type(l) ~= "table" or l.key ~= h.key then
            l = { key = h.key, items = {} }
            table.insert(me.lists, i, l)
        end
    end
    for _, l in ipairs(me.lists) do if type(l.items) ~= "table" then l.items = {} end end
    local name = UnitName("player")
    if type(name) == "string" and plain(name) and name ~= "" and name ~= UNKNOWNOBJECT then me.name = name end
    return me
end

-- A list by its key; the one in use when none is given.
local function List(key)
    local me = Me()
    if not me then return nil end
    key = key or me.list
    for _, l in ipairs(me.lists) do if l.key == key then return l, me end end
    return me.lists[1], me
end

local function Find(l, id)
    for i, it in ipairs(l.items) do if it.id == id then return i, it end end
end

local function Tell()
    for _, f in ipairs(M.watch) do
        local ok, err = pcall(f)
        if not ok then M.err = tostring(err) end
    end
end
M.Tell = Tell

local function Copy(t)
    if type(t) ~= "table" then return t end
    local out = {}
    for k, v in pairs(t) do out[k] = Copy(v) end
    return out
end

-- Every change you make goes through here, so that the last one can be taken back.
local function Edit(change, id, want)
    local me = Me()
    if not me then return false end
    local before = { lists = Copy(me.lists), list = me.list, id = id, want = want }
    if change(me) == false then return false end
    undo = before
    Tell()
    return true
end
function M.CanUndo() return undo ~= nil end
function M.Undo()
    local me = Me()
    if not (me and undo) then return end
    me.lists, me.list = undo.lists, undo.list
    if undo.id and ns.restockList then ns.restockList.Set(undo.id, undo.want or 0) end
    undo = nil
    Tell()
end

-------------------------------------------------------------------------------
-- What the game says of an item
-------------------------------------------------------------------------------
local function Load(id) if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end end

-- An item's name, and true where the game has not loaded it and the table does not know it either.
local function Name(id)
    local ok, name = pcall((C_Item and C_Item.GetItemNameByID) or function() end, id)
    if ok and type(name) == "string" and name ~= "" then return name end
    Load(id)
    local row = B.Row(id) or (ns.consumeMade and ns.consumeMade[id])
    return row and row.name or ("item " .. id), row == nil
end

local function Icon(id)
    local ok, icon = pcall((C_Item and C_Item.GetItemIconByID) or function() end, id)
    return ok and icon or 134400
end

local function Count(id, bank)
    local ok, n = pcall((C_Item and C_Item.GetItemCount) or GetItemCount, id, bank)
    return ok and Number(n) and n or 0
end

local function Level()
    local level = UnitLevel("player")
    return Number(level) and level > 0 and level or 60
end

-- The level an item asks for: the game's word, or the table's while the game has not loaded it.
local function Needs(id)
    local ok, _, _, _, _, needs = pcall((C_Item and C_Item.GetItemInfo) or function() end, id)
    if ok and Number(needs) then return needs end
    local row = B.Row(id)
    return row and row.level or 0
end

local function ItemSpell(id)
    local ok, name, spell = pcall((C_Item and C_Item.GetItemSpell) or function() end, id)
    if ok and type(name) == "string" and type(spell) == "number" then return name, spell end
    Load(id)
end

-- "elixir", "flask", "scroll", "special", "food", "oil", "stone", "bomb", "potion", "bandage", "drink", "meal"; for an item the table does not know,
-- the game's own word: "food" (food and drink), "goods" (reagents, ammo) or "other".
local function Kind(id)
    local row = B.Row(id)
    if row then return row.kind end
    local ok, _, _, _, _, _, class, sub = pcall((C_Item and C_Item.GetItemInfoInstant) or function() end, id)
    if not ok then return "other" end
    if class == FOOD_CLASS and sub == 5 then return "food" end
    if class == 5 or class == 6 or class == 7 then return "goods" end
    return "other"
end
local ON_YOU = { elixir = true, flask = true, scroll = true, special = true, food = true, oil = true, stone = true }
local COAT = { oil = true, stone = true }               -- goes on a weapon
local SOLD = { drink = true, meal = true, goods = true }
local function Section(id)
    local kind = Kind(id)
    return ON_YOU[kind] and "you" or SOLD[kind] and "merchant" or "fight", kind
end

-- First Aid, for telling which bandage you can use. The game leaves a skill out of its list while the heading above
-- it is folded shut, so what was read last is remembered.
local function FirstAid()
    local me = Me()
    local count = (C_SkillInfo and C_SkillInfo.GetNumSkillLines) or GetNumSkillLines
    local info = (C_SkillInfo and C_SkillInfo.GetSkillLineInfo) or GetSkillLineInfo
    local wanted = PROFESSIONS_FIRST_AID or "First Aid"
    if type(count) == "function" and type(info) == "function" then
        local ok, n = pcall(count)
        for i = 1, (ok and Number(n) and n) or 0 do
            local ok2, name, header, _, rank = pcall(info, i)
            if ok2 and not header and name == wanted and Number(rank) then
                if me then me.firstAid = rank end
                return rank
            end
        end
    end
    return me and tonumber(me.firstAid)
end

-------------------------------------------------------------------------------
-- Oils, by the charges left on each
-------------------------------------------------------------------------------
-- The charges a tooltip names. The game hands the text over with its grammar marks still in: "2 |4Charge:Charges;".
local function ChargesIn(tip)
    local found
    for _, line in ipairs(type(tip) == "table" and type(tip.lines) == "table" and tip.lines or {}) do
        local text = type(line) == "table" and line.leftText
        if type(text) == "string" and plain(text) then
            text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|4", "")
            found = tonumber(text:match("^%s*(%d+)[^%d]-Charge")) or found
        end
    end
    return found
end

-- { { bag, slot, left } } for each one of an oil in your bags whose tooltip names its charges, and their sum.
local function Charges(id)
    if charges[id] then return charges[id], charges[id].total end
    local C, T, out = C_Container, C_TooltipInfo, { total = 0 }
    if C and C.GetContainerNumSlots and C.GetContainerItemID and T and T.GetBagItem and Count(id) > 0 then
        for bag = 0, tonumber(NUM_BAG_SLOTS) or 4 do
            local ok, slots = pcall(C.GetContainerNumSlots, bag)
            for slot = 1, (ok and Number(slots) and slots) or 0 do
                local ok2, held = pcall(C.GetContainerItemID, bag, slot)
                if ok2 and held == id then
                    local ok3, tip = pcall(T.GetBagItem, bag, slot)
                    local n = ok3 and ChargesIn(tip)
                    if n then
                        out[#out + 1] = { bag = bag, slot = slot, left = n }
                        out.total = out.total + n
                        if n > (tonumber(M.db.full and M.db.full[id]) or 1) then
                            M.db.full = M.db.full or {}
                            M.db.full[id] = n
                        end
                    end
                end
            end
        end
    end
    charges[id] = out
    return out, out.total
end

local function FullOil(id) return tonumber(M.db.full and M.db.full[id]) or OIL_CHARGES end

-- What a click on an oil does: the opened one first, so that part-used ones do not pile up in the bags.
local function OilMacro(id, hand)
    local least
    for _, one in ipairs((Charges(id))) do
        if not least or one.left < least.left then least = one end
    end
    return (least and ("/use %d %d"):format(least.bag, least.slot) or ("/use item:" .. id)) .. "\n/use " .. hand
end

-- Whether a weapon in this hand takes an oil: "main" always when there is one, the off hand only for a weapon.
local function Armed(hand)
    local ok, id = pcall(GetInventoryItemID, "player", hand)
    if not (ok and Number(id)) then return false end
    if hand == 16 then return true end
    local ok2, _, _, _, equip = pcall((C_Item and C_Item.GetItemInfoInstant) or function() end, id)
    return ok2 and (equip == "INVTYPE_WEAPON" or equip == "INVTYPE_WEAPONOFFHAND") or false
end

-- Is anything on this weapon? true and the seconds left, false, or "hidden".
local function Coated(hand)
    local get, slots = C_Item and C_Item.GetWeaponEnchantInfo, Enum and Enum.WeaponSlot
    local slot = slots and (hand == 16 and slots.MainHand or slots.OffHand)
    if get and slot then
        local ok, list = pcall(get, slot)
        if ok and plain(list) and type(list) == "table" then
            local kinds = Enum.ItemEnchantType or {}
            for _, e in ipairs(list) do
                if type(e) == "table" and plain(e.hasEnchant) and e.hasEnchant and Number(e.timeLeft) and e.timeLeft > 0
                   and (not plain(e.enchantType) or kinds.Imbue == nil or e.enchantType ~= kinds.Imbue) then
                    return true, e.timeLeft / 1000
                end
            end
            return false
        end
        return "hidden"
    end
    if type(GetWeaponEnchantInfo) ~= "function" then return "hidden" end
    local ok, main, mainLeft, _, _, off, offLeft = pcall(GetWeaponEnchantInfo)
    if not ok then return "hidden" end
    local on, left = main, mainLeft
    if hand == 17 then on, left = off, offLeft end
    if not plain(on) then return "hidden" end
    if not on then return false end
    return true, Number(left) and left / 1000 or nil
end

-------------------------------------------------------------------------------
-- Buffs
-------------------------------------------------------------------------------
local function Notes()
    local me = Me()
    if not me then return {} end
    if type(me.drunk) ~= "table" then me.drunk = {} end
    return me.drunk
end

-- The table's row for the item whose use casts `spell`. Items the game has not loaded are asked again, at most once
-- in a minute and only those.
local askedAt = -1e9
local function Learn(now)
    if not pending then
        pending = {}
        for _, d in ipairs(ns.consumeData or {}) do
            if (d[2] == "elixir" or d[2] == "flask" or d[2] == "scroll" or d[2] == "special") and Number(d[4]) and d[4] > 0 then pending[#pending + 1] = d[1] end
        end
    end
    if #pending == 0 or (not now and GetTime() - askedAt < 60) then return end
    askedAt = GetTime()
    for i = #pending, 1, -1 do
        local _, spell = ItemSpell(pending[i])
        if spell then
            spells[spell] = B.Row(pending[i])
            table.remove(pending, i)
        end
    end
end
local function RowFor(spell)
    if not spells[spell] then Learn() end
    return spells[spell]
end

-- Whether the game may be keeping this buff from add-ons just now: then finding nothing proves nothing.
local function MayHide(spell)
    if IsInInstance then
        local inside, kind = IsInInstance()
        if inside and (kind == "raid" or kind == "party") then return true end
    end
    local S = C_Secrets
    for name, arg in pairs({ ShouldAurasBeSecret = false, ShouldSpellAuraBeSecret = spell }) do
        if S and S[name] then
            local ok, v = pcall(S[name], arg or nil)
            if not ok or not plain(v) or v then return true end
        end
    end
    return false
end

-- Is a buff up? true and the seconds left (nil where the game gives none), false, or "hidden" when the game will not
-- say.
local function BuffUp(name, spell)
    local d, now = Notes(), Clock()
    local note = d[name]
    if note and not (type(note) == "table" and Number(note.till) and note.till > now) then d[name], note = nil, nil end
    local A, aura = C_UnitAuras, nil
    if not A then return note and true or "hidden", note and note.till - now or nil end
    if spell and A.GetPlayerAuraBySpellID then
        local ok, a = pcall(A.GetPlayerAuraBySpellID, spell)
        if not ok then
            if note then return true, note.till - now end
            return "hidden"
        end
        aura = a
    end
    if aura == nil and A.GetAuraDataBySpellName then
        local ok, a = pcall(A.GetAuraDataBySpellName, "player", name, "HELPFUL")
        if ok then aura = a end
    end
    if aura == nil then
        if not note then return Fighting() and "hidden" or false end
        if now - (note.at or 0) < RECENT or MayHide(spell) then return true, note.till - now end
        d[name] = nil                                   -- the game would have shown it: it has gone
        return false
    end
    if not plain(aura) then return note and true or "hidden", note and note.till - now or nil end
    local expires = aura.expirationTime
    if Number(expires) and expires > 0 then
        local left = expires - GetTime()
        if note then note.till = now + left end
        return true, left
    end
    return true, note and note.till - now or nil
end

local function SpellName(id, fallback)
    local ok, name = pcall((C_Spell and C_Spell.GetSpellName) or function() end, id)
    return ok and type(name) == "string" and plain(name) and name ~= "" and name or fallback
end

-- Well Fed: true and the seconds left, false, "hidden", or "eating" while a meal is under way.
local function Fed()
    local up, left = BuffUp(SpellName(19705, "Well Fed"))
    if up then return up, left end
    for _, name in ipairs({ SpellName(433, "Food"), "Food & Drink", "Refreshment" }) do
        if BuffUp(name) == true then return "eating" end
    end
    return false
end

-- Your own use of an item: a note of its buff and when it ends.
local function Used(spell)
    if not Number(spell) then return end
    local row = RowFor(spell)
    local name = row and ItemSpell(row.id)
    if not name then return end
    local now = Clock()
    Notes()[name] = { at = now, till = now + row.minutes * 60, flask = row.kind == "flask" or nil }
end

-------------------------------------------------------------------------------
-- How much to keep
-------------------------------------------------------------------------------
local function Hours(l) return tonumber(l.hours) or (HOME_OF[l.key] or HOME[3]).hours end
local function Spare(l) return tonumber(l.spare) or (HOME_OF[l.key] or HOME[3]).spare end

-- What the list's hours ask for: how many in all, how many of those for the hours, how many spare.
local function Auto(l, id)
    local row = B.Row(id)
    local kind = Kind(id)
    if ns.consumeMade and ns.consumeMade[id] and ns.consumeMade[id].unique then return 1, 1, 0 end      -- you can hold only one
    if row and ON_YOU[kind] and row.minutes > 0 then
        local minutes = row.minutes * (kind == "oil" and FullOil(id) or 1)
        local n = math.max(1, math.ceil(Hours(l) * 60 / minutes))
        if COAT[kind] and Armed(17) then n = math.max(1, math.ceil(Hours(l) * 120 / minutes)) end
        local spare = (kind == "flask" or COAT[kind]) and 0 or Spare(l)      -- a flask stays on through a death, and so does an oil
        return n + spare, n, spare
    end
    if kind == "bandage" then return 20 end
    if kind == "food" then return math.max(1, math.ceil(Hours(l) * 4)) + Spare(l) end
    return l.key == "raid" and 10 or 5
end

local function Keep(l, it) return math.max(1, math.floor(tonumber(it.n) or (Auto(l, it.id)))) end

-------------------------------------------------------------------------------
-- The lines of a list
-------------------------------------------------------------------------------
-- What an entry stands for: the item to show and use, the one to buy, how many count. With `up` set it stands for
-- everything that gives the same thing, as far as your level goes; what is worth half of the best still counts.
local function Resolve(it)
    local id = it.id
    if not it.up then
        return id, id, Count(id), { id }
    end
    local same = B.Same(id, Level(), FirstAid())
    if #same == 0 then return id, id, Count(id), { id } end
    local top, buy = same[1].size, same[1].id
    for _, o in ipairs(same) do if o.size == top and o.id == id then buy = id end end      -- of equals, the one you listed
    local use, have, ids = nil, 0, {}
    for _, o in ipairs(same) do
        if o.size * 2 < top then break end
        local n = Count(o.id)
        have = have + n
        ids[#ids + 1] = o.id
        if n > 0 and (not use or (o.id == id and o.size == B.Row(use).size)) then use = o.id end
    end
    return use or buy, buy, have, ids
end

local function Low(have, keep) return have * 2 < keep or (keep <= 3 and have < keep) end

-- One line: { it, id, buy, kind, sect, name, have, keep, left, state, low, usable, needs }.
-- state: "on", "missing", "none", "eating", "hidden", "stronger", "level" or nil for something with no buff to look for.
local function Line(l, it, once)
    local use, buy, have, ids = Resolve(it)
    local sect, kind = Section(it.id)
    local r = { it = it, id = use, buy = buy, kind = kind, sect = sect, name = Name(use), have = have, keep = Keep(l, it), list = l.key }
    r.needs = Needs(use)
    r.usable = r.needs <= Level()
    if kind == "oil" then
        local _, total = Charges(use)
        r.charges = total > 0 and total or nil
    end
    r.short = r.usable and have < r.keep
    r.low = r.usable and Low(have, r.keep)
    if not r.usable then r.state = "level" return r end
    if sect ~= "you" then r.state = have == 0 and "none" or nil return r end
    local up, left
    if kind == "food" then
        if once.food == nil then once.food, once.foodLeft = Fed() end
        up, left = once.food, once.foodLeft
        r.buff = "food"
    elseif COAT[kind] then
        up, left = Coated(16)
        r.buff, r.hand = "oil16", 16
        if up == true and Armed(17) then
            local off, offLeft = Coated(17)
            if off == false or (off == true and offLeft and left and offLeft < left) then
                up, left, r.buff, r.hand = off, offLeft, "oil17", 17
            end
        end
    else
        up = false
        for _, id in ipairs(ids) do
            local name, spell = ItemSpell(id)
            if name then
                if id == use then r.buff = name end
                local one, t = BuffUp(name, spell)
                if one == true then up, left = true, t break end
                if one == "hidden" then up = "hidden" end
            elseif id == use then
                up = "hidden"                               -- not loaded yet: the next look will know
            end
        end
        if kind == "flask" and up == true then once.flask = r.name end
    end
    r.left = left
    if up == true then r.state = "on"
    elseif up == "eating" or up == "hidden" then r.state = up
    elseif (heldBack[use] or 0) > GetTime() then r.state = "stronger"
    else r.state = have > 0 and "missing" or "none" end
    return r
end

-- A list's own lines, in its order.
function M.Lines(key)
    local l = List(key)
    local out, once = {}, {}
    for _, it in ipairs(l and l.items or {}) do out[#out + 1] = Line(l, it, once) end
    if once.flask then                                      -- one flask at a time: with one on you no other is missing
        for _, r in ipairs(out) do
            if r.kind == "flask" and (r.state == "missing" or r.state == "none") then r.state = "other" end
        end
    end
    return out
end

-- What merchants sell, from Restock at merchants: the same shape.
function M.Goods()
    local out, R = {}, ns.restockList
    for _, g in ipairs(R and R.Rows and R.Rows() or {}) do
        out[#out + 1] = { id = g.id, buy = g.id, listed = g.listed, goods = true, sect = "merchant", kind = Kind(g.id), name = g.name or Name(g.id), have = g.have,
                          keep = g.want, short = g.have < g.want, low = g.have * 2 < g.want, usable = true, state = g.have == 0 and "none" or nil }
    end
    return out
end
function M.Selling() return ns.mods.restock ~= nil and ns.mods.restock.on and true or false end

-------------------------------------------------------------------------------
-- What was bought and is still in the mailbox
-------------------------------------------------------------------------------
local function Owed(id)
    local me = Me()
    local o = me and type(me.owed) == "table" and me.owed[id]
    local n = 0
    if type(o) == "table" then
        if Clock() - (o.at or 0) > OWED then me.owed[id] = nil else n = o.n or 0 end
    end
    if ns.ahOwed then n = math.max(n, tonumber(ns.ahOwed(id)) or 0) end
    return n
end

local function Bought(id, n)
    local me = Me()
    if not (me and Number(id) and Number(n) and n > 0) then return end
    if type(me.owed) ~= "table" then me.owed = {} end
    local o = me.owed[id] or { n = 0, had = Count(id, true) }
    o.n, o.at = o.n + n, Clock()
    me.owed[id] = o
    Tell()
end

-- The bags have changed: what has come in is no longer owed.
local function Settle()
    local me = Me()
    for id, o in pairs(me and type(me.owed) == "table" and me.owed or {}) do
        local now = Count(id, true)
        if now > (o.had or 0) then o.n = (o.n or 0) - (now - (o.had or 0)) end
        o.had = now
        if o.n <= 0 then me.owed[id] = nil end
    end
end

-------------------------------------------------------------------------------
-- The shopping list
-------------------------------------------------------------------------------
-- { auction = { { id, name, n, have, keep, owed, made } }, goods = { the same }, count = lines in both }, for a list. Things
-- handed out for other things are replaced by their parts.
function M.Shopping(key)
    local out, byId = { auction = {}, goods = {}, loading = 0 }, {}
    local function Add(id, n, r, made, name)
        local row = byId[id]
        if not row then
            local own, unknown = Name(id)
            if unknown and not name then out.loading = out.loading + 1 end
            row = { id = id, name = unknown and name or own, unknown = unknown and not name or nil, n = 0, have = r.have, keep = r.keep, made = made, owed = 0 }
            byId[id] = row
            out.auction[#out.auction + 1] = row
        end
        row.n = row.n + n
    end
    for _, r in ipairs(M.Lines(key)) do
        if r.short then
            local n, made = r.keep - r.have, ns.consumeMade and ns.consumeMade[r.buy]
            if made then
                if made.unique then n = math.min(n, 1) end
                for _, p in ipairs(made.parts) do
                    Add(p.id, n * p.n - (byId[p.id] and 0 or Count(p.id)), { have = Count(p.id), keep = n * p.n }, r.buy, p.name)
                end
            else
                Add(r.buy, n, r)
            end
        end
    end
    for i = #out.auction, 1, -1 do
        local row = out.auction[i]
        row.owed = math.min(math.max(row.n, 0), Owed(row.id))
        row.n = row.n - row.owed
        if row.n <= 0 and row.owed == 0 then table.remove(out.auction, i) end
    end
    for _, r in ipairs(M.Goods()) do
        if r.short then out.goods[#out.goods + 1] = { id = r.id, name = r.name, n = r.keep - r.have, have = r.have, keep = r.keep, owed = 0 } end
    end
    out.count = #out.goods
    for _, row in ipairs(out.auction) do if row.n > 0 then out.count = out.count + 1 end end
    return out
end

-- How far a list is: lines with enough in the bags, lines in all, and what is on the way to running out.
function M.Progress(key)
    local ready, all, low, lows = 0, 0, 0, {}
    for _, rows in ipairs({ M.Lines(key), M.Goods() }) do
        for _, r in ipairs(rows) do
            if r.usable then
                all = all + 1
                local enough = r.have + (r.goods and 0 or Owed(r.buy)) >= r.keep
                if enough then ready = ready + 1
                elseif r.low then low = low + 1; lows[#lows + 1] = r end
            end
        end
    end
    return ready, all, low, lows
end

-------------------------------------------------------------------------------
-- What to put on now
-------------------------------------------------------------------------------
-- "raid", "dungeon", "city" or "world".
local function Here()
    if IsInInstance then
        local inside, kind = IsInInstance()
        if inside and kind == "raid" then return "raid" end
        if inside and kind == "party" then return "dungeon" end
        if inside then return "battle" end
    end
    local r = IsResting and IsResting()
    if plain(r) and r then return "city" end
    return "world"
end
M.Here = Here

-- The list that counts where you stand: a raid's or a dungeon's own when it has anything on it, else the one in use.
function M.Active()
    local here, me = Here(), Me()
    if not me then return nil end
    for _, key in ipairs({ "raid", "dungeon" }) do
        if here == key then
            local l = List(key)
            if #l.items > 0 then return key end
        end
    end
    return (List()).key
end

local function Asked(it, key, here)
    if it.ask == false then return false end
    if it.ask == "any" then return here ~= "city" and here ~= "battle" end
    if key == "raid" or key == "dungeon" then return here == key end
    return here ~= "city" and here ~= "battle"
end

-- What is missing or nearly out and can be used now: the lines, the lines with none left, and how many are looked after
-- in all. `ready`: at a ready check, wherever you are.
function M.Missing(ready)
    local out, gone, all, soonest = {}, {}, 0, nil
    local key = M.Active()
    if not key then return out, gone, 0 end
    local here, now, seen = Here(), GetTime(), {}
    local below = math.max(0, tonumber(M.db.below) or 2)
    local warn = (ready and math.max(READY_LEFT, below) or below) * 60
    for _, r in ipairs(M.Lines(key)) do
        if r.sect == "you" and r.usable and r.it.ask ~= false and (ready or Asked(r.it, key, here)) then
            all = all + 1
            local soon = r.state == "on" and r.left and r.left <= warn and r.have > 0
            if r.state == "on" and r.left and not soon then soonest = math.min(soonest or r.left - warn, r.left - warn) end
            local one = r.kind == "food" and "food" or r.kind == "flask" and "flask" or r.buff or r.id
            if (r.state == "missing" or soon) and not seen[one] and now - (usedAt[r.buff or r.id] or -100) >= GUARD then
                seen[one] = true
                out[#out + 1] = r
            elseif r.state == "none" and not seen[one] then
                gone[#gone + 1] = r
            end
        end
    end
    for i = #gone, 1, -1 do                                 -- another food or flask on the list stands in for it
        if seen[gone[i].kind] then table.remove(gone, i) end
    end
    return out, gone, all, soonest
end

-- What a click on a line's button does: { type, item, unit } or { type, macrotext }.
function M.Press(r)
    if COAT[r.kind] then return "macro", OilMacro(r.id, r.hand or 16) end
    return "item", "item:" .. r.id
end

-- A button has been clicked and the item used: not asked for again until the game has had time to show the buff.
function M.Clicked(r)
    lastUse = { id = r.id, buff = r.buff or r.id, at = GetTime() }
    usedAt[lastUse.buff] = GetTime()
    C_Timer.After(GUARD + 0.1, Tell)
end

-- The game refused what was clicked a moment ago. Refused for a stronger buff, it is left alone for ten minutes.
local function GiveBack(stronger)
    local use = lastUse
    if not use or GetTime() - use.at > GUARD then return end
    lastUse, usedAt[use.buff] = nil, nil
    if stronger then heldBack[use.id] = GetTime() + HOLD end
    Tell()
end

-------------------------------------------------------------------------------
-- Changing the lists
-------------------------------------------------------------------------------
function M.Lists()
    local me, out = Me(), {}
    for _, l in ipairs(me and me.lists or {}) do
        out[#out + 1] = { key = l.key, name = l.name or HOME_OF[l.key] and HOME_OF[l.key].name or "My list", own = HOME_OF[l.key] == nil,
                          n = #l.items, hours = Hours(l), spare = Spare(l), place = HOME_OF[l.key] and HOME_OF[l.key].place }
    end
    return out
end
function M.InUse()
    local l = List()
    for _, one in ipairs(M.Lists()) do if l and one.key == l.key then return one end end
end
function M.Use(key)
    local me = Me()
    if not me then return end
    me.list = key
    Tell()
end
function M.NewList(name)
    local made
    Edit(function(me)
        if #me.lists >= MOST_LISTS then return false end
        local n = 1
        local function Taken(k) for _, l in ipairs(me.lists) do if l.key == k then return true end end end
        while Taken("own" .. n) do n = n + 1 end
        made = "own" .. n
        me.lists[#me.lists + 1] = { key = made, name = name or "My list", items = {} }
        me.list = made
    end)
    return made
end
function M.CanAddList() local me = Me(); return me ~= nil and #me.lists < MOST_LISTS end
function M.RenameList(key, name)
    name = tostring(name or ""):gsub("|", ""):match("^%s*(.-)%s*$"):sub(1, 18)
    if name == "" then return end
    Edit(function() local l = List(key); l.name = name end)
end
function M.DropList(key)
    Edit(function(me)
        if HOME_OF[key] then return false end
        for i, l in ipairs(me.lists) do if l.key == key then table.remove(me.lists, i) break end end
        me.list = nil
    end)
end
function M.SetHours(h) Edit(function() List().hours = math.max(0.5, math.min(12, h)) end) end
function M.SetSpare(n) Edit(function() List().spare = math.max(0, math.min(20, math.floor(n))) end) end

-- Puts an item on a list (or on Restock's, for what merchants sell). Returns "added", "there" or "goods".
local function Put(l, id, n, up)
    if Find(l, id) then
        if n then select(2, Find(l, id)).n = n end
        return "there"
    end
    if up == nil then up = l.key ~= "raid" and l.key ~= "dungeon" and B.Row(id) ~= nil end    -- levelling: it moves up with you
    l.items[#l.items + 1] = { id = id, n = n, up = up or nil }
    return "added"
end
function M.Add(id, n)
    id = tonumber(id)
    if not id then return end
    if Section(id) == "merchant" and ns.restockList then
        local want = ns.restockList.Want(id)
        if want and not n then return "there" end
        Edit(function() ns.restockList.Set(id, n or 20) end, id, want)
        return "goods"
    end
    local said
    Edit(function()
        said = Put(List(), id, n)
        if said == "there" and not n then return false end
    end)
    return said
end
function M.Remove(r)
    if r.goods then
        local want = ns.restockList.Want(r.listed)
        Edit(function() ns.restockList.Set(r.listed, 0) end, r.listed, want)
        return
    end
    Edit(function() local l = List(); table.remove(l.items, (Find(l, r.it.id))) end)
end
local function Change(r, field, value)
    Edit(function()
        local _, it = Find(List(), r.it.id)
        if not it then return false end
        it[field] = value
    end)
end
function M.SetKeep(r, n)                                    -- nil: back to what the hours ask for
    if r.goods then
        local want = ns.restockList.Want(r.listed)
        Edit(function() ns.restockList.Set(r.listed, math.max(1, n or 20)) end, r.listed, want)
    else
        Change(r, "n", n and math.max(1, math.min(500, math.floor(n))) or nil)
    end
end
function M.SetAsk(r, ask) Change(r, "ask", ask) end         -- nil: in the list's own place; "any"; false
function M.SetUp(r, up) Change(r, "up", up or nil) end
function M.CanUp(r)
    if r.goods or not B.Row(r.it.id) then return false end
    return #B.Same(r.it.id, 99, 999) > 1
end
-- Moves a line up (-1) or down (1) among those of its part of the list.
function M.Move(r, by)
    Edit(function()
        local l = List()
        local i = Find(l, r.it.id)
        local j = i and i + by
        while j and l.items[j] and Section(l.items[j].id) ~= r.sect do j = j + by end
        if not (j and l.items[j]) then return false end
        l.items[i], l.items[j] = l.items[j], l.items[i]
    end)
end

-- Several at once (a starter list): what was not there yet is added, in one change to undo. Returns how many.
function M.AddAll(ids)
    local n = 0
    Edit(function()
        for _, id in ipairs(ids) do if Put(List(), id) == "added" then n = n + 1 end end
        if n == 0 then return false end
    end)
    return n
end

-- Everything the table knows whose buff is on you now. Food and an oil cannot be told from their buff: the only one
-- of its kind in your bags is taken for it. Calls done(names) once the game has told what each item does.
function M.AddWorn(done, tries)
    Learn(true)
    if #(pending or {}) > 0 and (tries or 0) < 3 and C_Timer then
        C_Timer.After(0.6, function() M.AddWorn(done, (tries or 0) + 1) end)
        return
    end
    local found = {}
    local A = C_UnitAuras
    for spell, row in pairs(spells) do
        local ok, a = pcall(A and A.GetPlayerAuraBySpellID or function() end, spell)
        local name = ItemSpell(row.id)
        if (ok and a ~= nil) or (name and Notes()[name] and BuffUp(name, spell) == true) then found[#found + 1] = row.id end
    end
    local function Only(kind, other)
        local one
        for _, d in ipairs(ns.consumeData or {}) do
            if (d[2] == kind or d[2] == other) and Count(d[1]) > 0 then
                if one then return end
                one = d[1]
            end
        end
        found[#found + 1] = one
    end
    if Fed() == true then Only("food") end
    if Coated(16) == true then Only("oil", "stone") end
    local order = { flask = 1, elixir = 2, scroll = 3, special = 4, food = 5, oil = 6, stone = 7 }
    table.sort(found, function(x, y)
        local a, b = B.Row(x), B.Row(y)
        if order[a.kind] ~= order[b.kind] then return order[a.kind] < order[b.kind] end
        return a.name < b.name
    end)
    local names = {}
    Edit(function()
        for _, id in ipairs(found) do if Put(List(), id) == "added" then names[#names + 1] = Name(id) end end
        if #names == 0 then return false end
    end)
    if done then done(names, #found) end
end

-- A list brought over from another tweak, once: { { id, n, ask, up } }, onto the raid night's.
function M.Import(items)
    local l, n = List("raid"), 0
    for _, e in ipairs(l and items or {}) do
        if Section(e.id) == "merchant" then
            if ns.restockList and not ns.restockList.Want(e.id) then ns.restockList.Set(e.id, e.n or 20); n = n + 1 end
        elseif not Find(l, e.id) then
            l.items[#l.items + 1] = { id = e.id, n = e.n, ask = e.ask, up = e.up or nil }
            n = n + 1
        end
    end
    if n > 0 then Tell() end
    return n
end

-- Whether an item is on any of this character's lists, or stands under an entry that moves up.
function M.Listed(id)
    local me, row = Me(), B.Row(id)
    for _, l in ipairs(me and me.lists or {}) do
        for _, it in ipairs(l.items) do
            if it.id == id then return true end
            if it.up and row then
                local _, _, _, ids = Resolve(it)
                for _, one in ipairs(ids) do if one == id then return true end end
            end
        end
    end
    return false
end

-- The tile in the Pocket Tweaks window: how the list in use stands, and the picture of the first thing on it.
function M:Tile()
    local lines = M.Lines()
    local icon = lines[1] and Icon(lines[1].buy) or "Interface\\Icons\\INV_Potion_41"
    if #lines == 0 and #M.Goods() == 0 then return "Make a list", nil, icon end
    local short = M.Shopping().count
    if short > 0 then return short .. " to buy", { 1, 0.82, 0.2 }, icon end
    return "Ready for " .. M.InUse().name:lower(), nil, icon
end
function M.Open() if ns.ConsumablesWindow then ns.ConsumablesWindow(true) end end

-------------------------------------------------------------------------------
-- What an item gives, in words
-------------------------------------------------------------------------------
local WORDS = {
    Agility = "agility", Strength = "strength", Intellect = "intellect", Spirit = "spirit", Stamina = "stamina", Armor = "armour",
    Ap = "attack power", SpellDamage = "spell damage", Healing = "healing", Health = "health", Mana = "mana", Mp5 = "mana every 5 sec",
    Hp5 = "health every 5 sec", AnyCrit = "% critical strike", CritRating = "% critical strike", SpellCritRating = "% spell critical strike",
    FireSpellDamage = "fire damage", ShadowSpellDamage = "shadow damage", NatureSpellDamage = "nature damage", HolySpellDamage = "holy damage",
    AllResist = "all resistances", ArcaneAbsorb = "arcane absorbed", FireAbsorb = "fire absorbed", FrostAbsorb = "frost absorbed",
    NatureAbsorb = "nature absorbed", ShadowAbsorb = "shadow absorbed", HolyAbsorb = "holy absorbed", Heal = "health back", ManaRestore = "mana back",
    Bandage = "health back", Rage = "to 75 rage", Energy = "energy", Rune = "mana back, for some health", ShadowResist = "shadow resistance", Blast = "damage around it",
    PhysicalDamage = "physical damage", SharpDamage = "damage for a blade", BluntDamage = "damage for a blunt weapon", WeaponCrit = "% critical strike",
    HyjalHit = "% hit in Hyjal and the Barrow Deeps", HyjalCrit = "% critical strike in Hyjal and the Barrow Deeps",
    HyjalHaste = "% haste in Hyjal and the Barrow Deeps", HyjalExpertise = "% less dodged or parried in Hyjal and the Barrow Deeps",
}
local SAYS = { Flames = "breathes fire now and then at what you hit" }
function M.Gives(id)
    local row, parts = B.Row(id), {}
    if not row then return "" end
    for stat, n in pairs(row.stats) do
        local w = WORDS[stat]
        if w then parts[#parts + 1] = n .. (w:sub(1, 1) == "%" and "" or " ") .. w end
        if SAYS[stat] then parts[#parts + 1] = SAYS[stat] end
    end
    table.sort(parts, function(a, b)
        local x, y = tonumber(a:match("^%d+")) or 0, tonumber(b:match("^%d+")) or 0
        if x ~= y then return x > y end
        return a < b
    end)
    local s = table.concat(parts, ", ")
    if row.minutes > 0 then
        local long = row.minutes >= 60 and (row.minutes / 60 .. (row.minutes == 60 and " hour" or " hours")) or (row.minutes .. " min")
        s = s .. (s ~= "" and ", " or "") .. long .. (row.kind == "oil" and " a charge" or "")
    end
    return s
end

-- "3 for a 3 hour raid night, and 2 spare for wipes"
local function HourWords(h) return (h % 1 == 0 and ("%d"):format(h) or ("%.1f"):format(h)) .. " hour" end
function M.Why(r)
    if r.goods then return "Bought for you when you open a merchant who sells it." end
    local l = List()
    local made = ns.consumeMade and ns.consumeMade[r.buy]
    if made then
        return ("From %s. %s"):format(made.from, #made.parts > 0 and "The shopping list has what is asked for it." .. (made.unique and " You can hold one at a time." or "")
            or "It can't be bought, so the shopping list leaves it out.")
    end
    if r.it.n then return "Your own number." end
    local _, n, spare = Auto(l, r.it.id)
    if not n then return "" end
    local what = { raid = " raid night", dungeon = " dungeon run" }
    return ("%d for a %s%s%s"):format(n, HourWords(Hours(l)), what[l.key] or " session", spare > 0 and (", and %d spare%s"):format(spare, l.key == "raid" and " for wipes" or "") or "")
end

-------------------------------------------------------------------------------
-- Listening
-------------------------------------------------------------------------------
local ev, uses, queued
local function Soon()                                       -- several events in a row are one look
    if queued then return end
    queued = true
    C_Timer.After(0.2, function() queued = nil; Tell() end)
end
M.Soon = Soon

-- Your buffs and bags are only listened to out of a fight, and only while this is on.
local function Hear(fight)
    if not ev then return end
    local on = M.on and not fight
    if ev.RegisterUnitEvent and on then pcall(ev.RegisterUnitEvent, ev, "UNIT_AURA", "player") else pcall(ev.UnregisterEvent, ev, "UNIT_AURA") end
    for _, e in ipairs({ "BAG_UPDATE_DELAYED", "WEAPON_ENCHANT_CHANGED", "PLAYER_EQUIPMENT_CHANGED" }) do pcall(on and ev.RegisterEvent or ev.UnregisterEvent, ev, e) end
    for _, e in ipairs({ "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_FAILED_QUIET" }) do
        if M.on and uses.RegisterUnitEvent then pcall(uses.RegisterUnitEvent, uses, e, "player") else pcall(uses.UnregisterEvent, uses, e) end
    end
    pcall(M.on and uses.RegisterEvent or uses.UnregisterEvent, uses, "UI_ERROR_MESSAGE")
end

function M:Init()
    if type(M.db.chars) ~= "table" then M.db.chars = {} end
    ev, uses = CreateFrame("Frame"), CreateFrame("Frame")
    for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_UPDATE_RESTING", "PLAYER_LEVEL_UP", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
        "ZONE_CHANGED_NEW_AREA", "COMMODITY_PURCHASE_SUCCEEDED", "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST" }) do
        pcall(ev.RegisterEvent, ev, e)
    end
    ev:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_DEAD" then                      -- a death ends all but a flask
            local d = Notes()
            for name, n in pairs(d) do if not (type(n) == "table" and n.flask) then d[name] = nil end end
        end
        if not M.on then return end
        if event == "PLAYER_REGEN_DISABLED" then Hear(true) return Tell()
        elseif event == "PLAYER_REGEN_ENABLED" then wipe(charges); Hear(false)
        elseif event == "BAG_UPDATE_DELAYED" then wipe(charges); Settle()
        elseif event == "COMMODITY_PURCHASE_SUCCEEDED" then
            if M.buying then Bought(M.buying.id, M.buying.n); M.buying = nil end
        end
        Soon()
    end)
    uses:SetScript("OnEvent", function(_, event, a, b, spell)
        local ok, err = true, nil
        if event == "UI_ERROR_MESSAGE" then
            if lastUse then
                local said = type(b) == "string" and b or a
                if type(said) ~= "string" or not plain(said) then return end
                if said == (SPELL_FAILED_AURA_BOUNCED or "A more powerful spell is already active") then ok, err = pcall(GiveBack, true)
                elseif said == (ERR_ITEM_COOLDOWN or "Item is not ready yet.") then ok, err = pcall(GiveBack) end
            end
        elseif event == "UNIT_SPELLCAST_SUCCEEDED" then ok, err = pcall(Used, spell)
        elseif lastUse and Number(spell) then
            local _, its = ItemSpell(lastUse.id)
            if its == spell then ok, err = pcall(GiveBack) end
        end
        if not ok then M.err = tostring(err) end
    end)
    -- What you buy at the auction house is counted, so that the list knows it is on its way.
    if hooksecurefunc and C_AuctionHouse and C_AuctionHouse.ConfirmCommoditiesPurchase then
        hooksecurefunc(C_AuctionHouse, "ConfirmCommoditiesPurchase", function(id, n) if M.on then M.buying = { id = id, n = n } end end)
    end
    Hear(Fighting())
end

function M:Toggled()
    Hear(Fighting())
    if ns.restockList and ns.restockList.Refresh then ns.restockList.Refresh() end
    Tell()
end

function M:Status()
    local l = M.InUse()
    if not l then return "waiting for the game to say who you are" end
    if l.n == 0 then return "nothing on the list for " .. l.name:lower() .. " yet. /pt consumables opens the window" end
    local ready, all = M.Progress()
    return ("%s: enough of %d of %d"):format(l.name:lower(), ready, all)
end

-- "17031 10", "17031", or an item link followed by a count.
local function ItemAndCount(text)
    local id, count = text:match("item:(%d+)"), text:match("|r%s*(%d+)%s*$")
    if not id then id, count = text:match("^(%d+)%s*(%d*)$") end
    return tonumber(id), tonumber(count)
end

function M:Command(rest)
    local word, arg = (rest or ""):match("^(%S*)%s*(.-)%s*$")
    word = word:lower()
    if word == "shop" or word == "shopping" then
        if ns.ConsumablesWindow then ns.ConsumablesWindow(true, "shop") end
    elseif word == "ready" then
        if not M.on then ns.say("consumables: off. /pt consumables on") elseif M.ShowReady then M.ShowReady() end
    elseif word == "add" or word == "remove" then
        local id, n = ItemAndCount(arg)
        if not id then
            ns.say("consumables: which item? Shift-click it into the chat box, or give its number: /pt consumables " .. word .. " 13512")
        elseif word == "add" then
            M.Add(id, n)
            ns.say(("consumables: %s is on the list for %s."):format(Name(id), M.InUse().name:lower()))
        else
            for _, r in ipairs(M.Lines()) do if r.it.id == id then M.Remove(r) end end
            ns.say(("consumables: %s is off the list for %s."):format(Name(id), M.InUse().name:lower()))
        end
    elseif word == "show" and (arg == "always" or arg == "ready" or arg == "off") then
        M.db.show = arg ~= "always" and arg or nil
        ns.say("consumables: " .. (arg == "off" and "nothing is shown before a pull." or arg == "ready" and "what is missing is shown at a ready check." or "what is missing is shown as soon as it is."))
        Tell()
    elseif word == "reset" and M.ResetPlace then
        M.ResetPlace()
    elseif word == "list" then
        ns.say("consumables: " .. M:Status() .. ".")
        for _, r in ipairs(M.Lines()) do print(("  %s  %d / %d%s"):format(r.name, r.have, r.keep, r.state and ("  (" .. r.state .. ")") or "")) end
    elseif ns.ConsumablesWindow then
        ns.ConsumablesWindow()
    end
end

M.Name, M.Icon, M.Section, M.Kind, M.Count = Name, Icon, Section, Kind, Count
ns.consumables = M
M.name = "Consumables"
M.desc = "Lists of what you bring to a raid, a dungeon or a levelling session, with how much worked out from the hours. The window shows what is on you, what is missing and what to buy. Before a pull what is missing stands on the screen as buttons to click, and one line in a city says when you are short."
M._test = { Auto = Auto, Asked = Asked, Used = Used, GiveBack = GiveBack, Bought = Bought, Settle = Settle, Owed = Owed, Me = Me, List = List,
            Coated = Coated, Fed = Fed, BuffUp = BuffUp, OilMacro = OilMacro, Learn = Learn, heldBack = heldBack }
