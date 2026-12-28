-- Trinkets: the right two trinkets for where you are and what you fight, put on before the pull.
--
-- WHAT IT DOES
--   You say which two trinkets you want: a usual pair, and a pair of your own for a boss, a dungeon, a raid, a
--   zone, or a kind of enemy or land (undead, dragonkin, forest, "raid", "dungeon"). Out of a fight the pair for
--   here and now goes on, or a line asks first. A trinket already in the right pair stays in its slot. In a
--   fight nothing can be swapped: a line says what is waiting, and it goes on as the fight ends.
--   It works with any class and with no list at all. Another add-on may add a scored list for a class
--   (PocketTweaks.TrinketData.classes, then PocketTweaks.mods.trinkets.Reindex()): then the best two held are
--   worn where you have said nothing.
--
-- HOW IT KNOWS
--   the place: the zone's name, or the dungeon's or raid's, against the lists in TrinketData.lua.
--   the enemy: your target, where the game lets an add-on read it: its type (Undead, Dragonkin), its family,
--     and a word in its name. A kind stays for two minutes after you last targeted one. Inside a dungeon or
--     raid the game may hide the target, so TrinketData.lua says what each one is full of, and
--     /pt trinkets enemy naga says it by hand until you leave.
--   the boss: a boss you target out of a fight (where the game gives its name), and every pull. Walking in
--     names the first boss of the place's order still alive, and a kill names the next: by the order you set,
--     else what was pulled after it last time, else the order that ships for the raid. So the pair for the
--     next boss goes on minutes before the pull, with nothing targeted.
--
-- WHAT WINS
--   A pinned trinket, then your pair for the boss, then for the place, then for an enemy's kind, then a kind of
--   land, then raid or dungeon, then your usual pair. A trinket you change by hand is left alone until the
--   place, the enemy or the talent set changes. Each talent set keeps its own pairs.
--
--     /pt trinkets                  the trinket window: every boss, place and enemy with its pair (TrinketWindow.lua)
--     /pt trinkets list             in chat: the place, the enemy, the pair and the whole list
--     /pt trinkets buttons everywhere | instances | off     your two trinkets as buttons on screen (TrinketButtons.lua)
--     /pt trinkets auto | ask       swap by itself, or show a line to click
--     /pt trinkets usual <item>     in or out of your usual pair (a link, part of its name, a number); usual none
--     /pt trinkets usual worn       the two you have on become the usual pair of the talent set you are in
--     /pt trinkets here             the two you have on become your pair for this place; here none forgets it
--     /pt trinkets boss             the two you have on become your pair for the boss you have targeted
--     /pt trinkets boss onyxia = rune, eye      by name; = worn takes what is on, = none forgets it
--     /pt trinkets pair undead = rune, eye      a pair for a kind of enemy or land, or for a place by name
--     /pt trinkets pairs            lists them
--     /pt trinkets pin <item>       always keep this one in; unpin <item> | all
--     /pt trinkets enemy naga       say what you are fighting here; enemy none; enemy auto
--     /pt trinkets dungeon set      one pair for a whole dungeon (target: follow the target there too)
--     /pt trinkets hold 120         seconds an enemy's kind is kept after you last targeted one
--     /pt trinkets say on | off     a chat line for each swap
--     /pt trinkets ahead on | off   dress for the next boss as one dies
--     /pt trinkets rooms on | off   dress for a boss as you walk into its room (rooms: what is known here)
--     /pt trinkets order            the boss order here; order a > b > c sets yours; order none goes back
--     /pt trinkets carrot on | off  Carrot on a Stick while riding
--     /pt trinkets pvp on | off | hold 60
--     /pt trinkets toast instances | everywhere | off | test | y -282     the pop-up when the pair changes
--     /pt trinkets target           what the game reports for your target
--     /pt trinkets y -315           where the line sits, from the top of the screen
--
-- NOT SEEN ON EVERY CLIENT: whether a boss's name can be read inside a raid. Where it cannot, the pull names it.

local ADDON = ...
local ns = PocketTweaks
local M = ns.Module("trinkets", "Trinkets: the right pair for each boss, place and enemy, swapped or reminded before the pull")
M.group = "combat"

local D = type(ns.TrinketData) == "table" and ns.TrinketData or {}
local SLOTS = { 13, 14 }
local DEFAULT_HOLD, DEFAULT_Y = 120, -315
local AHEAD_HOLD = 2700                     -- a boss known to come next, or wiped on, counts this long with no word of it
local SETTLE, TRIES, OURS, PIN = 1.5, 2, 5, 1000       -- wait after a swap (s); swaps tried; how long a change counts as ours (s); what a pin adds
local USUAL_OVER, USUAL = 5, "your usual"              -- a usual trinket scores this much over the list's best; why it was picked
local PAIR = 500                                        -- what being one of the player's own pair for here scores: over every condition, under a pin
local CRITTER = 8
local RIDERS = { [11122] = "Carrot on a Stick" }       -- trinkets that speed a mount up: Forever's Carrot on a Stick, 3%
local FOE_HOLD = 30                                     -- seconds the pair stays on after an enemy player was seen
local DEFAULT_PVP_HOLD, SPY_EVERY = 60, 2               -- seconds the PvP trinket stays on after one was seen; how often Spy is read
local plain = ns.plain
-- What a class with no list of its own goes by: nothing is scored, so only what the player has said counts.
local pub = { ANY = { specs = { { key = "any", name = "your own pairs" } }, lists = { any = {} }, any = true } }

pub.NAMELESS = 20                           -- looks put off (one a second) while the game has yet to name the place
-- pub.newHere: no swap made since arriving; pub.agreed: the one the first look asked for; pub.nameless: looks put off
local ev, line, label, hint
local ARRIVE, arriving = 3, nil               -- after a loading screen, wait this long (s) before the first look; true while waiting
local Queue, Swap                           -- defined further down; the line's clicks call them
local shown, shownKind = nil, nil
local seen = {}                             -- [enemy kind] = when a target of that kind was last seen
local said                                  -- the enemy named by hand: a set of kinds, or "none"
local zoneNow                               -- the place at the last look, to tell a new one
local expecting = {}                        -- [slot] = { id, at }: a change of ours on its way
local lastWorn                              -- what the two slots held at the last look
local manual                                -- the context in which the player changed a trinket by hand
local dismissed                             -- the plan put away with a right-click
local tries, triedKey, stuck = 0, nil, false
local queued, tickAt, fightAt = false, nil, nil
local last = {}                             -- the last look, for the line's clicks and the state
local waiting = {}
local placeIndex, instIndex, fightIndex, nameWords
local wingIndex = {}                        -- [raid] = true for one whose rooms are kinds of land of their own
local usualSet, usualAt = {}, 0             -- this character's usual trinkets, and what one scores with nothing special about
local pairSet, pairWhy, pairKey = {}, nil, nil      -- the player's own pair for here and now: its trinkets, why, and the key it is kept under
local kindKnown, placeNames = {}, {}        -- every kind a pair can be kept for; a place's name as the lists write it, by its key
local hinted = {}                           -- [place] = true once /pt trinkets here has been named there
local bossIndex, lowIndex = {}, {}          -- [encounter] = the kinds of that boss; [place] = true where little mana comes from the group
local roomNow                               -- the room at the last look, to tell a new one
local bossNow                               -- the boss ahead: { id, name, sure, at }, from the target out of a fight or from the pull
local toast, toastFor = nil, {}             -- the pop-up; [boss] = when it last showed for that boss
local toastLeft, toastToken = 0, 0          -- seconds it has left; which showing the timer that hides it belongs to
local foeAt                                 -- when an enemy player was last your target, or targeting you (Spy Targeted), or seen by Spy
local spyToken = 0                          -- which loop reading Spy's list is the live one
local TOAST_SHOW, TOAST_FADE, TOAST_AGAIN, TOAST_Y = 6, 1, 180, -282
local QUESTION = 134400                     -- the question mark, for a trinket whose picture the game has not given

local function Str(v) return (type(v) == "string" and plain(v) and v ~= "") and v or nil end
local function Num(v) return (type(v) == "number" and plain(v)) and v or nil end
local function Yes(v) return plain(v) and v and true or false end

-- A place's name as the lists are keyed: small letters, with no "The" in front.
local function Key(name)
    name = Str(name)
    return name and (name:lower():gsub("^the ", "")) or nil
end

local function Call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local r = { pcall(fn, ...) }
    if not r[1] then return nil end
    return r[2], r[3], r[4], r[5]
end

local function BuildIndex()
    placeIndex, instIndex, fightIndex, nameWords = {}, {}, {}, {}
    wingIndex = {}
    kindKnown, placeNames = { raid = true, dungeon = true, pvp = true }, {}
    for tag, names in pairs(type(D.places) == "table" and D.places or {}) do
        kindKnown[tag] = true
        for _, name in ipairs(names) do
            local k = Key(name)
            if k then placeIndex[k] = placeIndex[k] or {}; placeIndex[k][tag] = true; placeNames[k] = placeNames[k] or name end
        end
    end
    for name, rooms in pairs(type(D.wings) == "table" and D.wings or {}) do        -- [raid] = { [room] = the kinds of land it counts as }
        local k = Key(name)
        for room, tags in pairs(rooms) do
            local rk = Key(room)
            if k and rk then
                wingIndex[k] = true
                placeIndex[k .. "/" .. rk] = {}
                for _, tag in ipairs(tags) do placeIndex[k .. "/" .. rk][tag] = true; kindKnown[tag] = true end
            end
        end
    end
    for name, tags in pairs(type(D.instances) == "table" and D.instances or {}) do
        local k = Key(name)
        if k then instIndex[k] = tags; placeNames[k] = placeNames[k] or name end
        for _, kind in ipairs(tags) do kindKnown[kind] = true end
    end
    for _, kind in pairs(type(D.types) == "table" and D.types or {}) do kindKnown[kind] = true end
    for _, kind in ipairs({ "beast", "dragonkin", "demon", "elemental", "giant", "undead", "humanoid", "mechanical" }) do kindKnown[kind] = true end
    for tag in pairs(type(D.names) == "table" and D.names or {}) do kindKnown[tag] = true end
    for _, cd in pairs(type(D.classes) == "table" and D.classes or {}) do
        for _, list in pairs(type(cd.lists) == "table" and cd.lists or {}) do
            for _, e in ipairs(type(list) == "table" and list or {}) do
                for _, when in ipairs({ e.when or {}, e.raidWhen or {} }) do
                    for kind in pairs(when) do kindKnown[kind] = true end
                end
            end
        end
    end
    for name, tags in pairs(type(D.encounters) == "table" and D.encounters or {}) do
        local k = Key(name)
        if k then fightIndex[k] = tags end
    end
    for tag, words in pairs(type(D.names) == "table" and D.names or {}) do nameWords[tag] = words end
    pub.orders, pub.orderNames, pub.orderIds = {}, {}, {}
    for name, list in pairs(type(D.order) == "table" and D.order or {}) do
        local k = Key(name)
        if k and type(list) == "table" then
            pub.orders[k] = list
            for _, row in ipairs(list) do
                if type(row) == "table" and Num(row.id) and Str(row.name) then pub.orderNames[row.id] = row.name; pub.orderIds[Key(row.name)] = row.id end
            end
        end
    end
    -- rooms that ship: [place][room] = the numbers of the bosses fought there
    pub.rooms = {}
    for place, rooms in pairs(type(D.rooms) == "table" and D.rooms or {}) do
        local k = Key(place)
        if k and type(rooms) == "table" then
            pub.rooms[k] = {}
            for room, ids in pairs(rooms) do
                local r = Key(room)
                if r and type(ids) == "table" then pub.rooms[k][r] = ids end
            end
        end
    end
    bossIndex, lowIndex = {}, {}
    for id, kinds in pairs(type(D.bosses) == "table" and D.bosses or {}) do
        if type(id) == "number" and type(kinds) == "table" then
            bossIndex[id] = kinds
            for _, kind in ipairs(kinds) do kindKnown[kind] = true end
        end
    end
    for _, name in ipairs(type(D.lowMana) == "table" and D.lowMana or {}) do
        local k = Key(name)
        if k then lowIndex[k] = true; kindKnown.lowmana = true end
    end
end

local function Hold() return math.max(0, math.floor(tonumber(M.db.hold) or DEFAULT_HOLD)) end
local function OneSet() return M.db.dungeon ~= "target" end       -- one pair for a whole dungeon, unless the player says otherwise
local function Mode() return M.db.mode == "ask" and "ask" or "auto" end

-------------------------------------------------------------------------------
-- The character: its class's lists, its spec, its pins
-------------------------------------------------------------------------------
local function ClassData()
    local _, class = UnitClass("player")
    local cd = type(D.classes) == "table" and Str(class) and D.classes[class]
    return (type(cd) == "table" and type(cd.lists) == "table") and cd or pub.ANY
end

local Set, TwoSets, SetName = ns.TalentSet, ns.TwoTalentSets, ns.TalentSetName      -- which talent set is in use (Core.lua)

-- " in your second talent set", for what is said of a pair kept by talent set.
local function Here() return TwoSets() and (" in your " .. SetName()) or "" end

local function Filled(me)
    if type(me.pins) ~= "table" then me.pins = {} end
    if type(me.usual) ~= "table" then me.usual = {} end
    if type(me.pairs) ~= "table" then me.pairs = {} end        -- [a place's key, or "@" and a kind] = { item, item, name = "Blackrock Spire" }
    return me
end

-- What this character has said for the talent set in use: its usual pair, its pins and the spec set
-- by hand. The first set's are the character's own entry, as they have always been; the second
-- set's sit inside it, begun as a copy.
local function Me()
    local guid = UnitGUID("player")
    if not Str(guid) then return nil end
    if type(M.db.chars) ~= "table" then M.db.chars = {} end
    local me = M.db.chars[guid]
    if type(me) ~= "table" then me = {}; M.db.chars[guid] = me end
    Filled(me)
    if Set() == 1 then return me end
    if type(me.second) ~= "table" then
        me.second = { usual = {}, pins = {}, spec = me.spec }
        for id in pairs(me.usual) do me.second.usual[id] = true end
        for id in pairs(me.pins) do me.second.pins[id] = true end
    end
    return Filled(me.second)
end

local function Knows(spell)
    return Yes(Call(IsPlayerSpell, spell)) or Yes(Call(C_SpellBook and C_SpellBook.IsSpellKnown, spell)) or Yes(Call(IsSpellKnown, spell))
end

-- The spec whose list is used, and its name: the one set by hand, else the first whose spell is known.
local function Spec(cd)
    local me = Me()
    local picked, fallback
    for _, s in ipairs(cd.specs or {}) do
        if me and me.spec == s.key then return s.key, s.name or s.key, true end
        if not picked and s.spell and Knows(s.spell) then picked = s end
        if not fallback and not s.spell then fallback = s end
    end
    local s = picked or fallback or (cd.specs or {})[1]
    if s then return s.key, s.name or s.key, false end
end

local function ListOf(cd, key)
    local list = key and cd.lists[key]
    if type(list) == "string" then list = cd.lists[list] end
    return type(list) == "table" and list or nil
end

local function Name(id)
    if not id then return "nothing" end
    local cd = ClassData()
    for _, list in pairs(cd and cd.lists or {}) do
        if type(list) == "table" then
            for _, e in ipairs(list) do if e.id == id and e.name then return e.name end end
        end
    end
    local name = Str(Call(C_Item and C_Item.GetItemNameByID, id)) or Str(Call(C_Item and C_Item.GetItemInfo, id)) or Str(Call(GetItemInfo, id))
    if name then return name end
    Call(C_Item and C_Item.RequestLoadItemDataByID, id)
    waiting[id] = true
    return "item " .. tostring(id)
end

-- Every trinket worn or in the bags, by its number (looked at again a second later at the soonest).
-- Every item in the bags: { id, bag, slot }. Read afresh out of a fight, where a swap goes by it. In one nothing can
-- be swapped and every change of target looks again, so the list is kept until a bag changes.
function pub.Bags()
    local fight = Yes(Call(InCombatLockdown))
    if fight and pub.bags then return pub.bags end
    local out, C = {}, C_Container
    if type(C) == "table" and C.GetContainerNumSlots and C.GetContainerItemID then
        for bag = 0, tonumber(NUM_BAG_SLOTS) or 4 do
            for s = 1, Num(Call(C.GetContainerNumSlots, bag)) or 0 do
                local id = Num(Call(C.GetContainerItemID, bag, s))
                if id then out[#out + 1] = { id, bag, s } end
            end
        end
    end
    pub.bags = fight and out or nil
    return out
end

function pub.Owned()
    local now = GetTime()
    if pub.owned and pub.ownedAt and now - pub.ownedAt < 1 and now >= pub.ownedAt then return pub.owned end
    if pub.owned and pub.bags and pub.ownedFrom == pub.bags and Yes(Call(InCombatLockdown)) then return pub.owned end
    local out = {}
    local function take(id)
        id = Num(id)
        if not id or out[id] or RIDERS[id] then return end
        local _, _, _, loc = Call((C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant, id)
        if Str(loc) == "INVTYPE_TRINKET" then out[id] = true end
    end
    for _, slot in ipairs(SLOTS) do
        local id = Num(Call(GetInventoryItemID, "player", slot))
        if id and not RIDERS[id] then out[id] = true end
    end
    local bags = pub.Bags()
    for _, b in ipairs(bags) do take(b[1]) end
    pub.owned, pub.ownedAt, pub.ownedFrom = out, now, bags
    return out
end

-- The list with a row added for each trinket held, pinned, usual or in a pair that is not on it. It also notes the
-- usual trinkets and what one scores: just over the best on the list, and so under every condition.
local function Entries(list)
    local me = Me()
    local out, on, top = {}, {}, 0
    for i, e in ipairs(list) do
        out[i] = e; on[e.id] = true
        top = math.max(top, e.score or 0, e.raid or 0)
    end
    usualSet, usualAt = me and me.usual or {}, top + USUAL_OVER
    local sets = { me and me.pins or {}, usualSet }
    for _, pr in pairs(me and me.pairs or {}) do                -- the player's own pairs, wherever they are for: looked for in the bags like the rest
        local ids = {}
        for i = 1, 2 do if pr[i] then ids[pr[i]] = true end end
        sets[#sets + 1] = ids
    end
    sets[#sets + 1] = pub.Owned()
    for _, set in ipairs(sets) do
        local ids = {}
        for id in pairs(set) do if not on[id] then ids[#ids + 1] = id end end
        table.sort(ids)                                         -- the same order at every look
        for _, id in ipairs(ids) do on[id] = true; out[#out + 1] = { id = id, score = 0 } end
    end
    return out
end

-------------------------------------------------------------------------------
-- What is held
-------------------------------------------------------------------------------
-- held[id] = { slot = 13 } for one worn, { bag, s } for one in the bags; worn[slot] = the item there.
local function Held(entries)
    local ids, held, worn = {}, {}, {}
    for _, e in ipairs(entries) do ids[e.id] = true end
    for _, slot in ipairs(SLOTS) do
        local id = Num(Call(GetInventoryItemID, "player", slot))
        worn[slot] = id
        if id and ids[id] and not held[id] then held[id] = { slot = slot } end
    end
    for _, b in ipairs(pub.Bags()) do
        if ids[b[1]] and not held[b[1]] then held[b[1]] = { bag = b[2], s = b[3] } end
    end
    return held, worn
end

-- False for a trinket above your level; true when it is not, or the game has yet to say.
local function Usable(id)
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if type(get) ~= "function" then return true end
    local r = { pcall(get, id) }
    local need, level = r[1] and Num(r[6]), Num(UnitLevel("player"))
    return not (need and level and need > level)
end

-------------------------------------------------------------------------------
-- The place
-------------------------------------------------------------------------------
local function Inside()
    if type(IsInInstance) ~= "function" then return false end
    local ok, inside, kind = pcall(IsInInstance)
    if not ok or not (plain(inside) and plain(kind)) then return false end
    -- the game calls the upper half of Blackrock Spire a raid: its bosses are a dungeon's, so it is scored as one
    if kind == "raid" and ns.InDungeon and ns.InDungeon() then return "party" end
    return (kind == "party" or kind == "raid") and kind or false
end

-- The names the place goes by, the dungeon's or raid's first.
local function Zones()
    local out, has = {}, {}
    local function add(name)
        local k = Key(name)
        if k and not has[k] then has[k] = true; out[#out + 1] = k end
    end
    if Inside() then add(Call(GetInstanceInfo)) end
    add(Call(GetRealZoneText))
    add(Call(GetZoneText))
    return out
end

-- The key the kind of land is kept under: the place's, or the room's in a raid whose rooms differ. A room the list
-- does not have counts as the raid does.
local function LandKey(zones)
    local z = zones[1]
    if not (z and wingIndex[z] and Inside()) then return z, nil end
    for _, get in ipairs({ GetSubZoneText or false, GetMinimapZoneText or false }) do
        local room = get and Str(Call(get))
        local k = Key(room)
        if k and placeIndex[z .. "/" .. k] then return z .. "/" .. k, room end
    end
    return z, nil
end

local function TipLines(at)
    local T = C_TooltipInfo
    if type(T) ~= "table" then return nil end
    local data
    if at.slot then data = Call(T.GetInventoryItem, "player", at.slot) else data = Call(T.GetBagItem, at.bag, at.s) end
    return (type(data) == "table" and type(data.lines) == "table") and data.lines or nil
end

-- What a trinket's own tooltip says of the place: true with the bigger number on its line about
-- "areas", false with the smaller, nil when it says neither.
local function TipSays(e, at)
    for _, l in ipairs(TipLines(at) or {}) do
        local text = type(l) == "table" and Str(l.leftText)
        if text and text:lower():find("areas", 1, true) then
            text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            if text:find("%f[%d]" .. e.tip.lifted .. "%f[%D]") then return true end
            if text:find("%f[%d]" .. e.tip.base .. "%f[%D]") then return false end
        end
    end
end

-- A held trinket's tooltip settles what the place is. The smaller number only counts once the
-- same sort of tooltip (worn, or in the bags) has shown the bigger one somewhere: until then a
-- tooltip that never changes would talk a forest out of being one.
local function Learn(entries, held, zone)
    if not zone then return end
    for _, e in ipairs(entries) do
        local at = held[e.id]
        if at and type(e.tip) == "table" and e.tip.tag and e.tip.base and e.tip.lifted then
            local says, route = TipSays(e, at), at.slot and "worn" or "bags"
            if type(M.db.tipSeen) ~= "table" then M.db.tipSeen = {} end
            if says == true then M.db.tipSeen[route] = true end
            if says == true or (says == false and M.db.tipSeen[route]) then
                if type(M.db.places) ~= "table" then M.db.places = {} end
                local was = placeIndex[zone] and placeIndex[zone][e.tip.tag] or false
                M.db.places[zone] = M.db.places[zone] or {}
                if says == was then M.db.places[zone][e.tip.tag] = nil else M.db.places[zone][e.tip.tag] = says end
                if next(M.db.places[zone]) == nil then M.db.places[zone] = nil end
            end
        end
    end
end

-------------------------------------------------------------------------------
-- The enemy
-------------------------------------------------------------------------------
-- The kinds your target counts as, or nil for no target worth counting (none, dead, friendly, a
-- player, a critter) and for one the game hides.
local function TargetKinds()
    if not Yes(Call(UnitExists, "target")) or not Yes(Call(UnitCanAttack, "player", "target")) then return nil end
    if Yes(Call(UnitIsDead, "target")) or Yes(Call(UnitIsPlayer, "target")) then return nil end
    local kinds, any = {}, false
    local typeName, typeID = Call(UnitCreatureType, "target")
    typeName, typeID = Str(typeName), Num(typeID)
    if typeID == CRITTER then return nil end
    local known = typeID and type(D.types) == "table" and D.types[typeID]
    if known then kinds[known] = true; any = true end
    if typeName then kinds[typeName:lower()] = true; any = true end
    local family = Str(Call(UnitCreatureFamily, "target"))
    if family then kinds[family:lower()] = true; any = true end
    local name = Str(Call(UnitName, "target"))
    if name then
        name = name:lower()
        for tag, words in pairs(nameWords) do
            for _, w in ipairs(words) do
                if name:find(w, 1, true) then kinds[tag] = true; any = true break end
            end
        end
    end
    return any and kinds or nil
end

-- A boss's name as its pair is kept: "!" and the name in small letters.
function pub.BossKey(name)
    local k = Key(name)
    return k and ("!" .. k) or nil
end

-- The boss the target is, read here: out of a fight, in a dungeon or raid, something hostile the game marks as a
-- boss (a skull for a level, or the boss kind), where it gives the name. Its number is not known before the pull,
-- so the name stands in for it.
function pub.TargetBoss()
    if not Inside() or Yes(Call(InCombatLockdown)) then return nil end
    if not Yes(Call(UnitExists, "target")) or not Yes(Call(UnitCanAttack, "player", "target")) then return nil end
    if Yes(Call(UnitIsDead, "target")) or Yes(Call(UnitIsPlayer, "target")) then return nil end
    local kind, level = Str(Call(UnitClassification, "target")), Num(Call(UnitLevel, "target"))
    if not (kind == "worldboss" or level == -1) then return nil end
    local name = Str(Call(UnitName, "target"))
    if not name then return nil end
    local known = (type(M.db.bossIds) == "table" and M.db.bossIds[Key(name)]) or (pub.orderIds and pub.orderIds[Key(name)])
    return Num(known) or pub.BossKey(name), true, name
end

-- The boss ahead: another add-on's word first where one gives it (ns.targetBoss), else the target read here.
local function SeeBoss(now)
    local get = ns.targetBoss
    local ok, id, sure, name
    if type(get) == "function" then ok, id, sure, name = pcall(get) end
    if not (ok and Num(id)) then id, sure, name = pub.TargetBoss() end
    if not id then return end
    if not bossNow or bossNow.id ~= id then bossNow = { id = id, name = Str(name), sure = sure and true or false } end
    bossNow.at = now
end

-- What a pull teaches: the boss's number for its name, and which boss was pulled after which in this place.
function pub.Pulled(id, name)
    id, name = Num(id), Str(name)
    if not id then return end
    if type(M.db.bossNames) ~= "table" then M.db.bossNames = {} end
    if type(M.db.bossIds) ~= "table" then M.db.bossIds = {} end
    if name then M.db.bossNames[id] = name; M.db.bossIds[Key(name)] = id end
    local z = zoneNow or "?"
    if pub.killed and pub.killedIn == z and pub.killed ~= id then
        if type(M.db.bossNext) ~= "table" then M.db.bossNext = {} end
        M.db.bossNext[pub.killed] = id
    end
end

-- The order a place's bosses are fought in, as names: the one set by hand (/pt trinkets order), else the one that
-- ships in TrinketData.lua. The second answer is true for one set by hand.
function pub.Order(zone)
    local mine = zone and type(M.db.order) == "table" and M.db.order[zone]
    if type(mine) == "table" and #mine > 0 then return mine, true end
    return zone and pub.orders and pub.orders[zone] or nil
end

-- A row of an order: a name typed by hand, or { id = the fight's number, name = } from the list that ships. The
-- game's name for a fight is often not the boss's own ("Priestess of the Eclipse" is Anara Chillwind), so a row
-- with a number is told by the number.
local function RowName(row) return type(row) == "table" and Str(row.name) or Str(row) end
local function RowId(row) return type(row) == "table" and Num(row.id) or nil end
local function RowIs(row, id, name)
    local rid = RowId(row)
    if rid and Num(id) then return rid == id end
    local k = Key(name)
    if not k then return false end
    if Key(RowName(row)) == k then return true end
    return rid ~= nil and type(M.db.bossNames) == "table" and Key(M.db.bossNames[rid]) == k
end

-- A boss's kills are remembered for twelve hours, by place, so that walking back in after a break or a reload
-- starts at the right boss. Kept under the fight's number and under its name.
local function Clock() return Num(Call(GetServerTime)) or Num(Call(time)) or 0 end
local function KillKeys(id, name)
    local t = {}
    if Num(id) then t[#t + 1] = "#" .. id end
    if Key(name) then t[#t + 1] = Key(name) end
    return t
end
function pub.Killed(zone, id, name)
    local kills = zone and type(M.db.kills) == "table" and M.db.kills[zone]
    if type(kills) ~= "table" then return false end
    local now = Clock()
    for _, k in ipairs(KillKeys(id, name)) do
        local at = Num(kills[k])
        if at and now >= at and now - at < 12 * 3600 then return true end
    end
    return false
end
function pub.Kill(zone, id, name)
    if not zone then return end
    if type(M.db.kills) ~= "table" then M.db.kills = {} end
    if type(M.db.kills[zone]) ~= "table" then M.db.kills[zone] = {} end
    for _, k in ipairs(KillKeys(id, name)) do M.db.kills[zone][k] = Clock() end
end

-- A row as the boss ahead: its number where the list or a pull gives it, else its name stands in.
function pub.Named(row)
    local name = RowName(row)
    local id = RowId(row) or (type(M.db.bossIds) == "table" and Num(M.db.bossIds[Key(name) or ""])) or pub.BossKey(name)
    return id, name
end

-- The next boss in a place's order that is not dead: after the one given, or from the start.
function pub.NextIn(zone, afterId, afterName)
    local order = pub.Order(zone)
    if not order then return nil end
    local from = 0
    if afterId or afterName then
        for i, row in ipairs(order) do if RowIs(row, afterId, afterName) then from = i break end end
        if from == 0 then return nil end
    end
    for i = from + 1, #order do
        local id, name = pub.Named(order[i])
        if not pub.Killed(zone, Num(id), name) then return id, name end
    end
end

function pub.Names(order)
    local t = {}
    for i, row in ipairs(order) do t[i] = RowName(row) or "?" end
    return t
end

-- Every name a boss goes by: the one given, the one a pull taught for its number, and the one on the list that ships.
function pub.NamesOf(b)
    local t = {}
    if not b then return t end
    if Str(b.name) then t[#t + 1] = b.name end
    local learnt = type(M.db.bossNames) == "table" and Str(M.db.bossNames[b.id])
    if learnt then t[#t + 1] = learnt end
    local shipped = pub.orderNames and pub.orderNames[b.id]
    if shipped then t[#t + 1] = shipped end
    if Str(b.name) and pub.orderIds and pub.orderIds[Key(b.name)] then
        local id = pub.orderIds[Key(b.name)]
        local more = type(M.db.bossNames) == "table" and Str(M.db.bossNames[id])
        if more then t[#t + 1] = more end
    end
    return t
end

-- The boss that comes after this one: by an order set by hand, else what was pulled after it last time, else the
-- order that ships.
function pub.After(id, name)
    local zone = zoneNow
    name = Str(name) or (type(M.db.bossNames) == "table" and Str(M.db.bossNames[id])) or nil
    local order, mine = pub.Order(zone)
    if mine and (name or id) then
        local nid, nname = pub.NextIn(zone, id, name)
        if nid then return nid, nname end
    end
    local nxt = type(M.db.bossNext) == "table" and Num(M.db.bossNext[id])
    if nxt and nxt ~= id then return nxt, type(M.db.bossNames) == "table" and Str(M.db.bossNames[nxt]) or nil end
    if order then return pub.NextIn(zone, id, name) end
end

-- Walking into a place with an order: the first boss of it still alive is the boss ahead. Left to another add-on
-- where one names the boss itself.
function pub.Arrive()
    if type(ns.bossAfter) == "function" or bossNow or not Inside() or M.db.ahead == false then return end
    local id, name = pub.NextIn(zoneNow)
    if id then bossNow = { id = id, name = name, ahead = true, nextUp = true, at = GetTime() } end
end

-- The boss ahead after a kill or a wipe. A trinket with a use waits 30 seconds after it is put on, and a boss is often
-- only targeted as it is pulled, which is too late. So a kill names the boss that comes next (another add-on's word
-- through ns.bossAfter, else what was pulled after it last time) and the pair for it goes on as that fight ends, minutes
-- before the next pull; a wipe keeps the boss. Either counts for 45 minutes, until another boss is targeted or pulled, or the raid
-- is left. /pt trinkets ahead off goes back to the target and the pull alone.
local function AheadOn() return M.db.ahead ~= false end
local function BossHold(b) return (b and b.ahead and AheadOn()) and AHEAD_HOLD or Hold() end
local function AfterFight(id, won, now, fought)
    if won then manual = nil end                    -- a trinket changed by hand was for that fight: the tweak takes over again
    if won then pub.Kill(zoneNow, id, Str(fought) or (type(M.db.bossNames) == "table" and M.db.bossNames[id])) end
    if not (AheadOn() and id) then return end
    if won then
        pub.killed, pub.killedIn = id, zoneNow or "?"
        local get = ns.bossAfter
        local ok, nxt, name
        if type(get) == "function" then ok, nxt, name = pcall(get, id) end   -- another add-on's word first
        if not (ok and nxt) then ok, nxt, name = true, pub.After(id, fought) end
        if ok and nxt then
            bossNow = { id = nxt, name = Str(name), ahead = true, nextUp = true, at = now }
        elseif bossNow and bossNow.id == id then
            bossNow = nil                           -- nothing known to come next: the usual pair, at once
        end
    elseif bossNow and bossNow.id == id then
        bossNow.ahead, bossNow.at = true, now       -- a wipe: the same boss again
    end
end

-- Rooms ------------------------------------------------------------------------------------------------------------
-- Inside a raid the game names the room you stand in, and most bosses have one to themselves. So walking into a room
-- whose boss is alive names that boss as the one ahead, whatever order the raid takes its bosses in, and its pair
-- goes on before anything is targeted. The game gives the room's name and no number, in the client's language, so
-- each pull teaches the room it began in; the English names that ship are a head start. Open ground that only
-- carries the raid's own name is no room, and bosses there go by the order as before.
local function RoomsOn() return M.db.rooms ~= false and AheadOn() end

-- The room: its key and its name as the game writes it, or nil where there is none of its own.
function pub.Room()
    if not Inside() or not zoneNow then return nil end
    for _, get in ipairs({ GetSubZoneText or false, GetMinimapZoneText or false }) do
        local room = get and Str(Call(get))
        local k = Key(room)
        if k then
            if k == zoneNow then return nil end
            return k, room
        end
    end
end

-- What a pull teaches: the room it began in.
function pub.LearnRoom(id)
    id = Num(id)
    local k = pub.Room()
    if not (id and k) then return end
    if type(M.db.bossRooms) ~= "table" then M.db.bossRooms = {} end
    if type(M.db.bossRooms[zoneNow]) ~= "table" then M.db.bossRooms[zoneNow] = {} end
    local rooms = M.db.bossRooms[zoneNow]
    if type(rooms[k]) ~= "table" then rooms[k] = {} end
    rooms[k][id] = true
end

local function BossName(id)
    return (type(M.db.bossNames) == "table" and Str(M.db.bossNames[id])) or (pub.orderNames and pub.orderNames[id]) or nil
end

-- The bosses of a room, learnt and shipped: every one, or only those still alive; in the place's order where it has them.
function pub.RoomBosses(zone, room, alive)
    local set, out = {}, {}
    local learnt = zone and type(M.db.bossRooms) == "table" and type(M.db.bossRooms[zone]) == "table" and M.db.bossRooms[zone][room]
    for id in pairs(type(learnt) == "table" and learnt or {}) do if Num(id) then set[id] = true end end
    for _, id in ipairs(zone and pub.rooms and pub.rooms[zone] and pub.rooms[zone][room] or {}) do if Num(id) then set[id] = true end end
    local function take(id)
        if not set[id] then return end
        set[id] = nil
        if not (alive and pub.Killed(zone, id, BossName(id))) then out[#out + 1] = id end
    end
    for _, row in ipairs(pub.Order(zone) or {}) do take((pub.Named(row))) end
    local rest = {}
    for id in pairs(set) do rest[#rest + 1] = id end
    table.sort(rest)
    for _, id in ipairs(rest) do take(id) end
    return out
end

-- Walking into a room: its boss, if one is alive, is the boss ahead. A boss targeted or pulled a moment ago keeps its
-- word, and nothing changes in a fight: the room is looked at again when the fight is over.
function pub.EnterRoom(now)
    if Yes(Call(InCombatLockdown)) then return end
    local k, room = pub.Room()
    if k == roomNow then return end
    roomNow = k
    if not (k and RoomsOn()) then return end
    if bossNow and bossNow.sure and not bossNow.ahead and bossNow.at and now - bossNow.at <= Hold() then return end
    local alive = pub.RoomBosses(zoneNow, k, true)
    if #alive == 0 then return end
    for _, id in ipairs(alive) do
        if bossNow and bossNow.id == id then bossNow.at = now return end
    end
    bossNow = { id = alive[1], name = BossName(alive[1]), ahead = true, room = room, at = now }
end

-- Whether the boss ahead still counts: two minutes after it was last targeted, and through a fight begun inside them.
local function BossFresh(now)
    if not (bossNow and bossNow.at) then return nil end
    local hold = BossHold(bossNow)
    if now - bossNow.at <= hold or (fightAt and bossNow.at + hold >= fightAt) then return bossNow end
end

-- Riding -----------------------------------------------------------------------------------------------------------
local function Riding() return Yes(Call(IsMounted)) and not Yes(Call(UnitOnTaxi, "player")) end
local function RideOn() return M.db.ride ~= "off" end
local function FoeOn() return M.db.rideFoe ~= false end
local function FoeNear(now) return FoeOn() and foeAt ~= nil and now - foeAt < FOE_HOLD end

-- The PvP trinket ---------------------------------------------------------------------------------------------------
local function PvpOn() return M.db.pvp ~= false end
local function PvpHold() return math.max(0, math.floor(tonumber(M.db.pvpHold) or DEFAULT_PVP_HOLD)) end

-- An enemy player seen within the hold, or before a fight begun inside it.
local function PvpAbout(now)
    if not (PvpOn() and foeAt) then return false end
    local hold = PvpHold()
    return now - foeAt < hold or (fightAt ~= nil and foeAt + hold >= fightAt)
end

-- A battleground or an arena: enemy players all round.
local function Battle()
    if type(IsInInstance) ~= "function" then return false end
    local ok, _, kind = pcall(IsInInstance)
    if not (ok and plain(kind)) then return false end
    return kind == "pvp" or kind == "arena"
end

-- Whether the PvP trinket is in the pair for an enemy player about.
local function PvpIn(want, tags)
    if not tags.pvp then return false end
    for _, w in ipairs(want or {}) do
        if type(w.e.when) == "table" and w.e.when.pvp then return true end
    end
    return false
end

-- The newest sighting in Spy's list of the enemy players it has seen itself (Spy.ActiveList: a name and the time() it
-- was last seen; one heard of from a guildmate's Spy goes to another list), on GetTime's clock, or nil.
local function SpySaw()
    local spy = _G.Spy
    local list = type(spy) == "table" and type(spy.ActiveList) == "table" and spy.ActiveList or nil
    if not list then return nil end
    local newest
    for _, t in pairs(list) do
        if type(t) == "number" and plain(t) and (not newest or t > newest) then newest = t end
    end
    local clock = type(time) == "function" and Num(Call(time)) or nil
    if not (newest and clock) then return nil end
    return GetTime() - math.max(0, clock - newest)
end

-- A new sighting counts as an enemy player about, and brings a look if none was before.
local function SpyLook()
    if not (M.on and (PvpOn() or FoeOn())) then return end
    local at = SpySaw()
    if not at or (foeAt and at <= foeAt + 1) then return end       -- time() is whole seconds: a second's give
    local now = GetTime()
    local before = FoeNear(now) and PvpAbout(now)
    foeAt = math.max(foeAt or 0, at)
    if not before then Queue() end
end

-- An enemy player as your target: a fight may be about to start.
local function SeeFoe(now)
    if not (Yes(Call(UnitExists, "target")) and Yes(Call(UnitIsPlayer, "target")) and Yes(Call(UnitCanAttack, "player", "target"))) then return end
    if Yes(Call(UnitIsDead, "target")) then return end
    foeAt = now
end

local function SeeTarget()
    local now = GetTime()
    SeeBoss(now)
    SeeFoe(now)
    local kinds = TargetKinds()
    if not kinds then return end
    for kind in pairs(kinds) do seen[kind] = now end
end

-- Everything true of here and now that a trinket could turn on, and why.
local function Context(zones)
    local c = { tags = {}, zones = zones, zone = zones[1], place = {}, enemy = {} }
    c.boss = BossFresh(GetTime())
    c.land, c.room = LandKey(zones)
    for i, z in ipairs(zones) do
        for tag in pairs(placeIndex[i == 1 and c.land or z] or {}) do c.place[tag] = true end
    end
    for tag, on in pairs((type(M.db.places) == "table" and c.land and M.db.places[c.land]) or {}) do
        c.place[tag] = on or nil
    end
    local inside = Inside()
    local kept = inside == "party" and c.zone and type(M.db.dungeons) == "table" and M.db.dungeons[c.zone]
    c.oneSet = inside == "party" and OneSet()
    if said == "none" then
        c.enemyFrom = "said"
    elseif said then
        for kind in pairs(said) do c.enemy[kind] = true end
        c.enemyFrom = "said"
    elseif type(kept) == "table" then              -- what was said of this dungeon, on this visit or an earlier one
        for _, kind in ipairs(kept) do c.enemy[kind] = true end
        c.enemyFrom = "kept"
    else
        for _, z in ipairs(zones) do
            for _, kind in ipairs(instIndex[z] or {}) do c.enemy[kind] = true end
        end
        for _, kind in ipairs(c.boss and bossIndex[c.boss.id] or {}) do c.enemy[kind] = true end
        if not c.oneSet then                       -- one pair for a dungeon: its targets change nothing
            local now, hold = GetTime(), Hold()
            for kind, at in pairs(seen) do
                -- nothing that was counted as a fight began runs out in the middle of it
                if now - at <= hold or (fightAt and at + hold >= fightAt) then c.enemy[kind] = true end
            end
        end
    end
    for tag in pairs(c.place) do c.tags[tag] = true end
    for kind in pairs(c.enemy) do c.tags[kind] = true end
    if inside == "raid" then c.tags.raid = true end       -- bosses three levels up and long fights: the lists score for it apart
    for _, z in ipairs(zones) do if inside and lowIndex[z] then c.tags.lowmana = true end end
    if inside == "party" then c.tags.dungeon = true end   -- no list turns on it: a pair of the player's own can
    if PvpOn() and not inside then                        -- an enemy player about, or a battleground: the PvP trinket
        c.battle = Battle()
        if c.battle or PvpAbout(GetTime()) then c.tags.pvp = true end
    end
    c.inside = inside
    return c
end

-- What a pair is kept for, in words: "Blackrock Spire", "undead", "a raid".
local function PairName(key, pr)
    local kind = key:match("^@(.+)$")
    if kind then return (kind == "raid" or kind == "dungeon") and ("a " .. kind) or kind end
    if key:sub(1, 1) == "!" then return (type(pr) == "table" and Str(pr.name)) or key:sub(2) end
    return (type(pr) == "table" and Str(pr.name)) or placeNames[key] or key
end

-- The player's own pair for here and now, in the talent set in use: the place's first (the dungeon or raid, then the zone),
-- then an enemy's kind, then a kind of land, then "raid" or "dungeon". Of two kinds at once, the first by name.
local function PairFor(c)
    local me = Me()
    local mine = me and me.pairs
    if type(mine) ~= "table" or next(mine) == nil then return nil end
    for _, name in ipairs(pub.NamesOf(c.boss)) do                -- the boss's own name or the fight's: a pair kept under either
        local bk = pub.BossKey(name)
        if bk and type(mine[bk]) == "table" then return mine[bk], bk end
    end
    for _, z in ipairs(c.zones) do
        if type(mine[z]) == "table" then return mine[z], z end
    end
    for _, group in ipairs({ { pvp = c.tags.pvp }, c.enemy, c.place, { raid = c.tags.raid, dungeon = c.tags.dungeon } }) do
        local kinds = {}
        for kind, on in pairs(group) do
            if on and type(mine["@" .. kind]) == "table" then kinds[#kinds + 1] = kind end
        end
        table.sort(kinds)
        if kinds[1] then return mine["@" .. kinds[1]], "@" .. kinds[1] end
    end
end

-- Notes the pair for this look, for Score.
local function TakePair(c)
    local pr, key = PairFor(c)
    pairSet, pairWhy, pairKey = {}, nil, key
    if not pr then return end
    for i = 1, 2 do if pr[i] then pairSet[pr[i]] = true end end
    pairWhy = "your pair for " .. PairName(key, pr)
end

-------------------------------------------------------------------------------
-- The pair
-------------------------------------------------------------------------------
-- A trinket's conditions here: inside a raid its raid ones where it has them.
local function When(e, tags) return (tags.raid and e.raidWhen) or e.when or {} end

-- A trinket's score here and now, and why where it is not its plain one. Inside a raid its raid
-- score stands in for the plain one. One of the usual pair sits over every plain score, and the two
-- keep their own order, so the list still says which of them gives way.
local function Score(e, tags)
    local s, why = (tags.raid and e.raid) or e.score or 0, nil
    if usualSet[e.id] and usualAt > s then s, why = usualAt + s / 1000, USUAL end
    for tag, v in pairs(When(e, tags)) do
        if tags[tag] and v > s then s, why = v, tag end
    end
    if pairSet[e.id] then s, why = PAIR + s / 1000, pairWhy end        -- the player's own pair for here: over every condition
    return s, why
end

-- The best two held, no two from one group. Equal scores keep what is worn.
local function Pick(entries, tags, held, worn)
    local me = Me()
    local pins = me and me.pins or {}
    local c = {}
    for i, e in ipairs(entries) do
        if held[e.id] and Usable(e.id) then
            local s, why = Score(e, tags)
            if pins[e.id] then s, why = s + PIN, "pinned" end
            if s > 0 then
                c[#c + 1] = { e = e, s = s, i = i, why = why, worn = (worn[13] == e.id or worn[14] == e.id) }
            end
        end
    end
    table.sort(c, function(a, b)
        if a.s ~= b.s then return a.s > b.s end
        if a.worn ~= b.worn then return a.worn end
        return a.i < b.i
    end)
    local want = {}
    for _, x in ipairs(c) do
        if #want == 0 then
            want[1] = x
        elseif (x.e.group or x.e.id) ~= (want[1].e.group or want[1].e.id) then
            want[2] = x
            break
        end
    end
    return want
end

-- The trinket to ride with here and now, found among what is held (and noted there for the swap), or nil. With an enemy
-- player about it stays off, unless the PvP trinket is in the pair: then the two ride together.
local function RideFor(ctx, held, now, want)
    if not RideOn() or ctx.inside or not Riding() then return nil end
    if #want < 2 then return nil end            -- with no pair to come back to, the carrot would stay on after the ride
    if FoeNear(now) and not PvpIn(want, ctx.tags) then ctx.foe = true return nil end
    local list = {}
    for id in pairs(RIDERS) do list[#list + 1] = { id = id } end
    table.sort(list, function(a, b) return a.id < b.id end)
    local found = Held(list)
    for _, e in ipairs(list) do
        if found[e.id] and Usable(e.id) then held[e.id] = held[e.id] or found[e.id]; return e.id end
    end
end

-- The pair while riding: the rider takes the place of the one that loses least by coming off. A use trinket put back on
-- waits 30 seconds before it can be used, so one with no use gives way first; of two alike the second, which scores
-- less; a pinned one never. Gives back nil where both are pinned.
local function Mount(want, id, worn)
    local r = { e = { id = id, name = RIDERS[id] }, s = 0, why = "riding", worn = (worn[13] == id or worn[14] == id) }
    if #want < 2 then
        local out = { want[1], r }
        if not want[1] then out = { r } end
        return out
    end
    local me = Me()
    local pins = me and me.pins or {}
    local a, b = want[1], want[2]
    local pa, pb = pins[a.e.id], pins[b.e.id]
    if pa and pb then return nil end
    local give = 2
    if pa then give = 2
    elseif pb then give = 1
    elseif (a.e.use and true or false) ~= (b.e.use and true or false) then give = a.e.use and 2 or 1 end
    return { give == 1 and b or a, r }
end

-- Only the rider coming or going: no chat line and no pop-up for it.
local function RideOnly(plan)
    if #plan == 0 then return false end
    for _, p in ipairs(plan) do
        if not (RIDERS[p.id] or (p.out and RIDERS[p.out])) then return false end
    end
    return true
end

-- What has to go where: { id, slot, out, why } for each wanted trinket that is not worn.
local function Plan(want, worn, entries, tags)
    local wanted, kept, free, plan = {}, {}, {}, {}
    for _, w in ipairs(want) do wanted[w.e.id] = true end
    for _, slot in ipairs(SLOTS) do
        if worn[slot] and wanted[worn[slot]] and not kept[worn[slot]] then kept[worn[slot]] = slot else free[#free + 1] = slot end
    end
    if #free == 2 then
        -- one to put on and both slots open to it: the emptier or weaker slot gives way
        local function rank(slot)
            local id = worn[slot]
            if not id then return -1 end
            for _, e in ipairs(entries) do if e.id == id then return (Score(e, tags)) end end
            return 0
        end
        if rank(free[2]) < rank(free[1]) then free[1], free[2] = free[2], free[1] end
    end
    for _, w in ipairs(want) do
        if not kept[w.e.id] then
            local slot = table.remove(free, 1)
            if slot then plan[#plan + 1] = { id = w.e.id, slot = slot, out = worn[slot], why = w.why } end
        end
    end
    return plan
end

local function PlanKey(plan)
    local t = {}
    for i, p in ipairs(plan) do t[i] = p.id .. ">" .. p.slot end
    return table.concat(t, ",")
end

local function PlanText(plan)
    local t = {}
    for i, p in ipairs(plan) do t[i] = p.out and ("%s for %s"):format(Name(p.id), Name(p.out)) or Name(p.id) end
    return table.concat(t, ", ")
end

-- The context a change by hand is good for: the place, and the kinds here that some trinket turns on.
local function ContextKey(c, entries)
    local cares, t = {}, {}
    for _, e in ipairs(entries) do
        for tag in pairs(When(e, c.tags)) do cares[tag] = true end
    end
    local me = Me()
    for key in pairs(me and me.pairs or {}) do                 -- a kind the player keeps a pair for counts, though no list turns on it
        local kind = key:match("^@(.+)$")
        if kind then cares[kind] = true end
    end
    for tag in pairs(c.tags) do if cares[tag] then t[#t + 1] = tag end end
    table.sort(t)
    return Set() .. "|" .. (c.zone or "") .. "|" .. table.concat(t, ",") .. "|" .. (pairKey or "")
end

-------------------------------------------------------------------------------
-- Swapping
-------------------------------------------------------------------------------
-- Why nothing can be swapped just now, or nil.
local function Busy()
    if fightAt or Yes(Call(InCombatLockdown)) or Yes(Call(UnitAffectingCombat, "player")) then return "fight" end
    if Yes(Call(UnitIsDead, "player")) or Yes(Call(UnitIsGhost, "player")) then return "dead" end
    if Call(GetCursorInfo) ~= nil then return "cursor" end
    -- an enchant, an oil or a stone waiting for an item: a swap now could take it
    if Yes(Call(SpellIsTargeting)) or Yes(Call(SpellCanTargetItem)) or Yes(Call(SpellCanTargetItemID)) then return "cursor" end
    if Call(UnitCastingInfo, "player") ~= nil or Call(UnitChannelInfo, "player") ~= nil then return "cast" end
end

local function CanEquip()
    local C = C_Container
    return type(C) == "table" and type(C.PickupContainerItem) == "function" and type(EquipCursorItem) == "function"
       and not ns.Refused("EquipCursorItem") and not ns.Refused("PickupContainerItem")
end

function Swap(plan, held)
    local now, done = GetTime(), 0
    for _, p in ipairs(plan) do
        local at = held[p.id]
        if at and at.bag and Call(GetCursorInfo) == nil then
            C_Container.PickupContainerItem(at.bag, at.s)
            EquipCursorItem(p.slot)
            if Call(GetCursorInfo) ~= nil then Call(ClearCursor) end       -- it would not go on: back to the bags, not left on the cursor
            expecting[p.slot] = { id = p.id, at = now }
            done = done + 1
        end
    end
    return done
end

local KIND_WORDS = { lowmana = "little mana from the group", raid = "a raid", dungeon = "a dungeon", pvp = "an enemy player about" }
local function Why(plan)
    local t, has = {}, {}
    for _, p in ipairs(plan) do
        local w = p.why and (KIND_WORDS[p.why] or p.why)
        if w and not has[w] then has[w] = true; t[#t + 1] = w end
    end
    return #t > 0 and (" (" .. table.concat(t, ", ") .. ")") or ""
end

-------------------------------------------------------------------------------
-- The line
-------------------------------------------------------------------------------
local HINTS = {
    fight = "trinkets cannot be changed in a fight",
    ask = "click to swap, right-click to leave them",
    askfight = "click to swap once the fight is over, right-click to leave them",
    hand = "the game would not let the addon do it. Right-click to put this away",
}

-- Its usual place, for the column of lines that make room for each other; none once you have set your own.
local function Home() return not tonumber(M.db.y) and DEFAULT_Y or nil end

local function Place()
    if not line then return end
    line:ClearAllPoints()
    line:SetPoint("TOP", UIParent, "TOP", 0, tonumber(M.db.y) or DEFAULT_Y)
    ns.Stack("top", line, Home)
end

local function Click(_, button)
    if button == "RightButton" then
        dismissed = triedKey
        Queue()
    elseif shownKind == "ask" and last.plan and not Busy() and CanEquip() then
        local held = last.entries and Held(last.entries) or last.held      -- read again: a trinket may have moved since
        if Swap(last.plan, held) > 0 then tries = tries + 1 end
        C_Timer.After(SETTLE, Queue)
    else
        M:Command("")
    end
end

local function BuildLine()
    if line then return end
    line = CreateFrame("Button", "PocketTweaksTrinkets", UIParent)
    line:SetSize(360, 44)
    line:SetFrameStrata("HIGH")
    line:RegisterForClicks("AnyUp")
    Place()
    label = line:CreateFontString(nil, "OVERLAY")
    label:SetFont(STANDARD_TEXT_FONT, 20, "OUTLINE")
    label:SetPoint("TOP", line, "TOP", 0, 0)
    hint = line:CreateFontString(nil, "OVERLAY")
    hint:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
    hint:SetPoint("TOP", label, "BOTTOM", 0, -4)
    hint:SetTextColor(0.85, 0.85, 0.85)
    line:SetScript("OnClick", function(...)
        local ok, err = pcall(Click, ...)
        if not ok then M.err = tostring(err) end
    end)
    line:Hide()
end

local function Draw(kind, plan)
    local text
    if kind == "fight" then
        text = "Trinkets after this fight: " .. PlanText(plan)
    elseif kind == "ask" or kind == "askfight" then
        text = "Better trinkets here: " .. PlanText(plan)
    elseif kind == "hand" then
        text = "Put on " .. PlanText(plan)
    end
    shown, shownKind = text, text and kind or nil
    if not text then
        if line then line:Hide() end
        return
    end
    if M.ButtonsUp and M.ButtonsUp() then          -- the buttons on screen say the same: no line beside them
        if line then line:Hide() end
        return
    end
    BuildLine()
    label:SetText(text)
    if kind == "hand" then label:SetTextColor(1, 0.3, 0.25) else label:SetTextColor(1, 0.82, 0.2) end
    hint:SetText(HINTS[kind] or "")
    line:SetWidth(math.max(360, (Num(label:GetStringWidth()) or 340) + 20))
    line:Show()
end

-------------------------------------------------------------------------------
-- The pop-up
-------------------------------------------------------------------------------
local WHERE = { "in dungeons and raids", "everywhere", "off" }
local WHERE_KEY = { ["in dungeons and raids"] = "instances", everywhere = "everywhere", off = "off" }
local function ToastWhere()
    local w = M.db.toast
    return (w == "everywhere" or w == "off") and w or "instances"
end
local function ToastHere(ctx)
    local w = ToastWhere()
    if w == "off" then return false end
    return w == "everywhere" or (ctx and ctx.inside) and true or false
end

local function Icon(id)
    local get = C_Item and C_Item.GetItemIconByID
    local ok, pic = pcall(function() return (get and get(id)) or (GetItemIcon and GetItemIcon(id)) end)
    return (ok and plain(pic) and pic) or QUESTION
end

local function ToastPlace()
    if not toast then return end
    toast:ClearAllPoints()
    toast:SetPoint("TOP", UIParent, "TOP", 0, tonumber(M.db.toastY) or TOAST_Y)
end

local function BuildToast()
    if toast then return end
    toast = CreateFrame("Frame", "PocketTweaksTrinketToast", UIParent)
    toast:SetSize(460, 78)
    toast:SetFrameStrata("HIGH")
    ToastPlace()
    local function fill(layer, r, g, b, a)
        local t = toast:CreateTexture(nil, layer)
        t:SetColorTexture(r, g, b, a)
        return t
    end
    fill("BACKGROUND", 0.03, 0.035, 0.045, 0.92):SetAllPoints(toast)
    local top = fill("BORDER", 0.5, 0.83, 1, 0.9)           -- a thin line along the top, in the add-on's own blue
    top:SetPoint("TOPLEFT", toast, "TOPLEFT", 0, 0)
    top:SetPoint("TOPRIGHT", toast, "TOPRIGHT", 0, 0)
    top:SetHeight(2)
    toast.icons = {}
    for i = 1, 2 do
        local t = toast:CreateTexture(nil, "ARTWORK")
        t:SetSize(52, 52)
        t:SetPoint("LEFT", toast, "LEFT", 13 + (i - 1) * 58, -1)
        t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        toast.icons[i] = t
    end
    local function text(size, r, g, b)
        local t = toast:CreateFontString(nil, "OVERLAY")
        t:SetFont(STANDARD_TEXT_FONT, size, "OUTLINE")
        t:SetJustifyH("LEFT")
        t:SetWordWrap(false)
        t:SetTextColor(r, g, b)
        return t
    end
    toast.head = text(18, 0.5, 0.83, 1)
    toast.head:SetPoint("TOPLEFT", toast, "TOPLEFT", 132, -11)
    toast.title = text(14, 1, 1, 1)
    toast.title:SetPoint("TOPLEFT", toast.head, "BOTTOMLEFT", 0, -4)
    toast.sub = text(12, 0.75, 0.77, 0.81)
    toast.sub:SetPoint("TOPLEFT", toast.title, "BOTTOMLEFT", 0, -3)
    local undo = CreateFrame("Button", nil, toast)
    undo:SetSize(54, 24)
    undo:SetPoint("RIGHT", toast, "RIGHT", -12, 0)
    undo.bg = undo:CreateTexture(nil, "BACKGROUND")
    undo.bg:SetAllPoints(undo)
    undo.bg:SetColorTexture(0.16, 0.17, 0.2, 1)
    undo.label = undo:CreateFontString(nil, "OVERLAY")
    undo.label:SetFont(STANDARD_TEXT_FONT, 12, "")
    undo.label:SetPoint("CENTER", undo, "CENTER", 0, 0)
    undo.label:SetText("Undo")
    undo:RegisterForClicks("LeftButtonUp")
    undo:SetScript("OnEnter", function(self) self.bg:SetColorTexture(0.26, 0.28, 0.33, 1) end)
    undo:SetScript("OnLeave", function(self) self.bg:SetColorTexture(0.16, 0.17, 0.2, 1) end)
    undo:SetScript("OnClick", function() M.Undo() end)
    toast.undo = undo
    toast:EnableMouse(true)
    toast:SetScript("OnMouseUp", function(self, button) if button == "RightButton" then self:Hide() end end)
    toast:SetScript("OnUpdate", function(self, elapsed)
        if Yes(Call(self.IsMouseOver, self)) then        -- it waits while the pointer is on it
            toastLeft = math.max(toastLeft, TOAST_FADE)
            self:SetAlpha(1)
            return
        end
        toastLeft = toastLeft - (elapsed or 0)
        if toastLeft <= 0 then self:Hide() return end
        self:SetAlpha(math.min(1, toastLeft / TOAST_FADE))
    end)
    toast:Hide()
end

-- The pair (two trinket numbers), who or what it is for, and why. was: the pair it took the place of, for Undo.
local function ShowToast(ids, sub, head, short, was)
    BuildToast()
    local names = {}
    for i = 1, 2 do
        local id = ids[i]
        toast.icons[i]:SetTexture(id and Icon(id) or QUESTION)
        toast.icons[i]:SetShown(id ~= nil)
        if id then names[#names + 1] = Name(id) end
    end
    local title = table.concat(names, " + ")
    toast.head:SetText(head or "Trinkets")
    toast.title:SetText(title)
    toast.sub:SetText(short or sub or "")
    toast.was = was
    toast.undo:SetShown(was ~= nil)
    local wide = 0
    for _, t in ipairs({ toast.head, toast.title, toast.sub }) do wide = math.max(wide, Num(t:GetStringWidth()) or 0) end
    toast:SetWidth(math.max(360, math.ceil(132 + wide + (was and 82 or 18))))
    toast.shownTitle, toast.shownSub, toast.shownHead, toast.shownShort = title, sub, head or "Trinkets", short or sub
    toastLeft = TOAST_SHOW + TOAST_FADE
    toastToken = toastToken + 1
    local token = toastToken
    toast:SetAlpha(1)
    toast:Show()
    local function away()
        if not (toast and toastToken == token) then return end
        if toast:IsShown() and Yes(Call(toast.IsMouseOver, toast)) then C_Timer.After(TOAST_FADE, away) return end
        toast:Hide()
    end
    C_Timer.After(TOAST_SHOW + TOAST_FADE, away)
end

-- A boss in words, with its kinds and any other reasons in brackets: "Kathris the Haunted (undead)".
local function BossWords(b, more)
    local t, has = {}, {}
    for _, w in ipairs(bossIndex[b.id] or {}) do if not has[w] then has[w] = true; t[#t + 1] = w end end
    for _, w in ipairs(more or {}) do if not has[w] then has[w] = true; t[#t + 1] = w end end
    return (b.name or "this boss") .. (#t > 0 and (" (" .. table.concat(t, ", ") .. ")") or "")
        .. ((b.room and (", by the room: " .. b.room)) or (b.nextUp and ", next in line") or (b.sure == false and ", taken from the lockout and the room") or "")
end

-- The same for the pop-up, whose top line has the boss's name already: "undead, next in line".
function pub.Short(b, more)
    local t, has = {}, {}
    local function add(w) if w and not has[w] then has[w] = true; t[#t + 1] = w end end
    for _, w in ipairs(more or {}) do add(w:find("^your pair for ") and "your pair" or w) end
    if b then
        for _, w in ipairs(bossIndex[b.id] or {}) do add(w) end
        add((b.room and "by the room") or (b.nextUp and "next in line") or nil)
    end
    return table.concat(t, ", ")
end

-- Why a plan's trinkets go on, each reason once.
function pub.Reasons(plan)
    local t, has = {}, {}
    for _, p in ipairs(plan) do
        local w = p.why and (KIND_WORDS[p.why] or p.why)
        if w and not has[w] then has[w] = true; t[#t + 1] = w end
    end
    return t
end

-- A pair put on by itself: why, in a few words.
local function SwapWords(plan, ctx)
    local t = pub.Reasons(plan)
    if ctx.boss then return "on for " .. BossWords(ctx.boss, t) end
    local where = ctx.room or (ctx.zone and (placeNames[ctx.zone] or Str(Call(GetInstanceInfo)))) or nil
    return "on" .. (#t > 0 and (" for " .. table.concat(t, ", ")) or "") .. (where and (", " .. where) or "")
end

-- The pair as it will be worn, slot by slot, so it reads as the pop-up for a pair already on does.
local function ToastSwap(plan, ctx, worn)
    if not ToastHere(ctx) then return end
    local ids = { worn[13], worn[14] }
    for _, p in ipairs(plan) do ids[p.slot == 13 and 1 or 2] = p.id end
    if ctx.boss then toastFor[ctx.boss.id] = GetTime() end
    local short = pub.Short(ctx.boss, pub.Reasons(plan))
    ShowToast(ids, SwapWords(plan, ctx), (ctx.boss and (ctx.boss.name or "The next boss")) or ctx.room or (ctx.zone and placeNames[ctx.zone]) or nil,
        "on now" .. (short ~= "" and (": " .. short) or ""), { [13] = worn[13], [14] = worn[14] })
end

-- A raid boss targeted with the right pair already on: said once in three minutes for each boss.
local function ToastBoss(ctx, worn)
    local b = ctx.boss
    if not (b and ctx.inside == "raid" and ToastHere(ctx)) then return end
    local now = GetTime()
    if toastFor[b.id] and now - toastFor[b.id] < TOAST_AGAIN then return end
    toastFor[b.id] = now
    local short = pub.Short(b)
    ShowToast({ worn[13], worn[14] }, "already on for " .. BossWords(b), b.name, "already on" .. (short ~= "" and (": " .. short) or ""))
end

-------------------------------------------------------------------------------
-- One look
-------------------------------------------------------------------------------
-- Comes back when the oldest kind of enemy still counted runs out.
local function Tick()
    local now, hold, soonest = GetTime(), Hold(), nil
    local ends = {}
    for _, at in pairs(seen) do ends[#ends + 1] = at + hold end
    if bossNow and bossNow.at then ends[#ends + 1] = bossNow.at + BossHold(bossNow) end
    if foeAt and FoeOn() then ends[#ends + 1] = foeAt + FOE_HOLD end       -- the carrot back once an enemy player is gone
    if foeAt and PvpOn() then ends[#ends + 1] = foeAt + PvpHold() end      -- and the pair back after the PvP trinket
    for _, e in ipairs(ends) do
        if e > now and (not soonest or e < soonest) then soonest = e end
    end
    if not soonest or (tickAt and tickAt > now and tickAt <= soonest + 0.2) then return end
    tickAt = soonest + 0.1
    C_Timer.After(tickAt - now, function() tickAt = nil; Queue() end)
end

local function Look()
    queued = false
    -- Just in: the game has not named the place yet and tooltips still read as they did elsewhere. A swap now
    -- would be undone a moment later, and each one starts the trinket's wait. Look once it has settled.
    if arriving then return end                    -- pub.Settle looks when it is done
    local cd = M.on and ClassData() or nil
    local key, specName = nil, nil
    if cd then key, specName = Spec(cd) end
    local list = cd and ListOf(cd, key)
    if not list then
        last = {}
        Draw(nil)
        return
    end
    local me = Me()
    if me and Set() == 2 and not me.told then      -- once: that the second set's pair is its own from here on
        me.told = true
        ns.say("trinkets: your second talent set has a usual pair of its own now, a copy of the first's to begin with. Put on the two you want for it and type /pt trinkets usual worn.")
    end
    local entries = Entries(list)
    local held, worn = Held(entries)
    if pub.TakePicks(worn) then return end         -- one picked by hand goes on first; the next look sees it as yours
    local zones = Zones()
    if pub.newHere and not zones[1] and pub.nameless < pub.NAMELESS then      -- nowhere yet: every place's own trinkets would come off
        pub.nameless = pub.nameless + 1
        C_Timer.After(1, Queue)
        return
    end
    if zones[1] ~= zoneNow then                    -- a new place: what was targeted and what was said belong to the old one
        if zoneNow ~= nil then wipe(seen); said = nil; bossNow = nil end
        zoneNow = zones[1]
        roomNow = nil
        pub.Arrive()
    end
    pub.EnterRoom(GetTime())
    SeeTarget()                                    -- a target kept for a long while goes on counting
    Learn(entries, held, (LandKey(zones)))
    local ctx = Context(zones)
    TakePair(ctx)
    local want = Pick(entries, ctx.tags, held, worn)
    ctx.ride = RideFor(ctx, held, GetTime(), want)
    ctx.key = ContextKey(ctx, entries) .. (ctx.ride and "|riding" or "")
    if ctx.ride then
        local mounted = Mount(want, ctx.ride, worn)
        if mounted then want = mounted else ctx.ride = nil end
    end
    local plan = Plan(want, worn, entries, ctx.tags)

    local now, byHand = GetTime(), false
    -- the first look after a /reload: a pair put on by hand here, and still on, is still the player's choice
    if not lastWorn and not manual and me and type(me.hand) == "table" and me.hand.key == ctx.key then
        local same = true
        for _, slot in ipairs(SLOTS) do same = same and me.hand[slot] == worn[slot] end
        if same then manual = ctx.key end
    end
    if lastWorn then
        for _, slot in ipairs(SLOTS) do
            if worn[slot] ~= lastWorn[slot] then
                local x = expecting[slot]
                if not (x and x.id == worn[slot] and now - x.at <= OURS) then manual = ctx.key; byHand = true end
                expecting[slot] = nil
            end
        end
    end
    lastWorn = worn
    if manual and manual ~= ctx.key then manual = nil end
    if me then                                     -- kept with the character, so that a /reload does not undo it
        if manual then
            me.hand = { key = manual }
            for _, slot in ipairs(SLOTS) do me.hand[slot] = worn[slot] end
        else
            me.hand = nil
        end
    end
    -- changed by hand inside a dungeon or raid, against what would be worn: say once how to keep it for the place
    if byHand and manual and #plan > 0 and ctx.inside and ctx.zone and not hinted[ctx.zone] and M.db.say ~= false then
        hinted[ctx.zone] = true
        ns.say(("trinkets: left as you set them until the next boss dies or you leave. /pt trinkets here makes these two your pair for %s%s."):format(
            Str(Call(GetInstanceInfo)) or placeNames[ctx.zone] or ctx.zone, Here()))
    end

    local planKey = PlanKey(plan)
    if planKey ~= triedKey then tries, triedKey, stuck = 0, planKey, false end
    if dismissed and dismissed ~= planKey then dismissed = nil end
    last = { ctx = ctx, want = want, plan = plan, held = held, worn = worn, spec = specName, entries = entries, pairWhy = pairWhy }

    if #plan == 0 or manual then
        pub.newHere, pub.agreed = false, nil
        if #plan == 0 and not manual and not Busy() then
            local ok, err = pcall(ToastBoss, ctx, worn)
            if not ok then M.err = tostring(err) end
        end
        Draw(nil)
        Tick()
        return
    end
    local busy = Busy()
    if not CanEquip() or tries >= TRIES then stuck = true end
    if stuck then
        Draw(dismissed ~= planKey and "hand" or nil, plan)
    elseif Mode() == "auto" then
        if busy == "fight" then
            pub.newHere, pub.agreed = false, nil           -- long enough here by now
            Draw(dismissed ~= planKey and "fight" or nil, plan)
        elseif busy then
            Draw(nil)
            C_Timer.After(1, Queue)                 -- dead, casting, something on the cursor: look again shortly
        elseif pub.newHere and pub.agreed ~= planKey then   -- the first swap after a loading screen: two looks have to agree on it
            pub.agreed = planKey
            Draw(nil)
            C_Timer.After(SETTLE, Queue)
        else
            pub.newHere, pub.agreed = false, nil
            local quiet = RideOnly(plan)            -- the carrot coming and going says nothing
            if tries == 0 and M.db.say ~= false and not quiet then
                ns.say(("trinkets: put on %s%s."):format(PlanText(plan), Why(plan)))
            end
            if tries == 0 and not quiet then     -- the pop-up never stands in the way of the swap
                local ok, err = pcall(ToastSwap, plan, ctx, worn)
                if not ok then M.err = tostring(err) end
            end
            Swap(plan, held)
            tries = tries + 1
            Draw(nil)
            C_Timer.After(SETTLE, Queue)            -- see that it landed
        end
    elseif dismissed == planKey then
        Draw(nil)
    else
        Draw(busy == "fight" and "askfight" or "ask", plan)
    end
    Tick()
end

-- After a loading screen: ARRIVE seconds, a tenth at a time. The game's clock can jump by seconds in the first frame
-- drawn, and a single timer would be up at once; a tenth of a second here is at least one frame.
local settling = 0
function pub.Settle()
    settling = settling + 1
    if ARRIVE <= 0 then arriving = nil; return end
    local mine, left = settling, math.floor(ARRIVE * 10 + 0.5)
    arriving, pub.newHere, pub.agreed, pub.nameless = true, true, nil, 0
    local function Step()
        if mine ~= settling then return end
        left = left - 1
        if left > 0 then C_Timer.After(0.1, Step) return end
        arriving = nil
        Queue()
    end
    C_Timer.After(0.1, Step)
end

function Queue()
    if queued then return end
    queued = true
    C_Timer.After(0.3, function()
        local ok, err = pcall(Look)
        if not ok then queued = false; M.err = tostring(err) end
        pub.Tell()
    end)
end

-- The trinket window and the buttons on screen add a function here to hear that something may have changed.
M.watch = {}
function pub.Tell()
    for _, fn in ipairs(M.watch) do
        local ok, err = pcall(fn)
        if not ok then M.err = tostring(err) end
    end
end

-- For another add-on that names the boss ahead: it asks for another look here.
function ns.trinketsLook() if M.on then Queue() end end

-- For Spy Targeted: an enemy player has you targeted. While riding, the pair goes back on; the PvP trinket.
function ns.trinketsFoe()
    if not (M.on and (FoeOn() or PvpOn())) then return end
    local now = GetTime()
    local was = FoeNear(now) and PvpAbout(now)
    foeAt = now
    if not was then Queue() end
end

-------------------------------------------------------------------------------
-- The bags bring no look: they are read at each one (in a fight, once until they change), and a new target, a new place or the end of
-- a fight brings one soon enough after a trinket lands in them.
local FREQUENT = { "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "PLAYER_TARGET_CHANGED", "PLAYER_REGEN_DISABLED",
                   "PLAYER_REGEN_ENABLED", "PLAYER_EQUIPMENT_CHANGED", "ENCOUNTER_START", "ENCOUNTER_END", "PLAYER_LEVEL_UP",
                   "SPELLS_CHANGED", "ACTIVE_TALENT_GROUP_CHANGED", "GET_ITEM_INFO_RECEIVED", "PLAYER_UNGHOST", "PLAYER_ALIVE",
                   "PLAYER_MOUNT_DISPLAY_CHANGED" }

-- Only a class with a list hears the targets and the bags.
-- Spy's list read every two seconds while the tweak is at work and Spy is loaded.
local function SpyLoop(token)
    if token ~= spyToken then return end
    local ok, err = pcall(SpyLook)
    if not ok then M.err = tostring(err) end
    C_Timer.After(SPY_EVERY, function() SpyLoop(token) end)
end

local function Listen()
    if not ev then return end
    local active = M.on and ClassData() ~= nil
    for _, e in ipairs(FREQUENT) do
        if active then pcall(ev.RegisterEvent, ev, e) else pcall(ev.UnregisterEvent, ev, e) end
    end
    spyToken = spyToken + 1                         -- any loop already running stops at its next turn
    if active and type(_G.Spy) == "table" then
        local token = spyToken
        C_Timer.After(SPY_EVERY, function() SpyLoop(token) end)
    end
end

local function OnEvent(_, event, a, b, _, _, e)
    if event == "PLAYER_LOGIN" then Listen() end
    if event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" or event == "LOADING_SCREEN_DISABLED" then pub.Settle() end
    if event == "ACTIVE_TALENT_GROUP_CHANGED" and ns.ui and ns.ui.Rebuild then ns.ui.Rebuild() end      -- the page lists this set's pairs
    if event == "GET_ITEM_INFO_RECEIVED" then
        if not waiting[a] then return end
        waiting[a] = nil
    elseif event == "PLAYER_TARGET_CHANGED" then
        if M.on then SeeTarget() end
    elseif event == "PLAYER_REGEN_DISABLED" then
        fightAt = GetTime()
        if M.on then SeeTarget() end
    elseif event == "PLAYER_REGEN_ENABLED" then
        -- what was being fought counts from the end of the fight, however long it ran
        local now, hold = GetTime(), Hold()
        for kind, at in pairs(seen) do
            if fightAt and at + hold >= fightAt then seen[kind] = now end
        end
        if bossNow and bossNow.at and fightAt and bossNow.at + BossHold(bossNow) >= fightAt then bossNow.at = now end
        fightAt = nil
    elseif event == "ENCOUNTER_START" then
        local now = GetTime()
        for _, kind in ipairs(fightIndex[Key(b) or ""] or {}) do seen[kind] = now end
        pub.Pulled(a, b)
        pub.LearnRoom(a)
        if Num(a) then bossNow = { id = a, name = Str(b), sure = true, at = now } end      -- after a wipe it still counts
    elseif event == "ENCOUNTER_END" then
        AfterFight(Num(a), Num(e) == 1 or e == true, GetTime(), b)                              -- the next boss, or this one again
    end
    Queue()
end

function M:Init()
    BuildIndex()
    if type(M.db.chars) ~= "table" then M.db.chars = {} end
    if not M.db.usualFix then
        -- an early version's tick boxes pinned, where a usual pair was meant
        for _, me in pairs(M.db.chars) do
            if type(me) == "table" and type(me.pins) == "table" and next(me.pins) then
                if type(me.usual) ~= "table" then me.usual = {} end
                for id in pairs(me.pins) do me.usual[id] = true end
                me.pins = {}
            end
        end
        M.db.usualFix = true
    end
    ev = CreateFrame("Frame")
    ev:RegisterEvent("PLAYER_LOGIN")
    ev:RegisterEvent("PLAYER_ENTERING_WORLD")
    pcall(ev.RegisterEvent, ev, "LOADING_SCREEN_DISABLED")
    local bags = CreateFrame("Frame")              -- only forgets the list kept in a fight: it brings no look
    for _, e in ipairs({ "BAG_UPDATE", "PLAYER_EQUIPMENT_CHANGED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do pcall(bags.RegisterEvent, bags, e) end
    bags:SetScript("OnEvent", function() pub.bags = nil end)
    ev:SetScript("OnEvent", function(...)
        local ok, err = pcall(OnEvent, ...)
        if not ok then M.err = tostring(err) end
    end)
    if IsLoggedIn and IsLoggedIn() then Listen() end
end

function M:Toggled()
    fightAt = Yes(Call(InCombatLockdown)) and (fightAt or GetTime()) or nil      -- off through the end of a fight, it never heard the fight end
    Listen()
    if not M.on then
        manual, dismissed, said = nil, nil, nil
        wipe(seen)
        Draw(nil)
    else
        lastWorn = nil                              -- a pair changed while this was off is not a change to respect
        Queue()
    end
end

-------------------------------------------------------------------------------
-- The state and the commands
-------------------------------------------------------------------------------
-- Whether this tweak is choosing the trinkets here, for an add-on that keeps gear sets and should leave them out.
-- With no list for the class that is so only once the player has said something: a usual trinket, a pin or a pair.
function pub.Said()
    local me = M.db and type(M.db.chars) == "table" and M.db.chars[Str(UnitGUID("player")) or ""]
    for _, of in ipairs({ me or {}, me and me.second or {} }) do
        for _, key in ipairs({ "usual", "pins", "pairs" }) do
            if type(of[key]) == "table" and next(of[key]) ~= nil then return true end
        end
    end
    return false
end
function M.Dresses()
    if not M.on then return false end
    local cd = ClassData()
    return cd ~= nil and (not cd.any or pub.Said())
end

-- For other add-ons: whether a trinket is one this character may be put in, on either talent set: on its class's
-- list, or ticked, pinned or in a pair by hand. PocketTweaks_Wears(id) asks the same from outside.
function M.Wears(id)
    local cd = ClassData()
    if not cd or type(id) ~= "number" then return false end
    if RIDERS[id] and RideOn() then return true end
    for _, list in pairs(cd.lists) do
        for _, e in ipairs(type(list) == "table" and list or {}) do if e.id == id then return true end end
    end
    local me = M.db and type(M.db.chars) == "table" and M.db.chars[Str(UnitGUID("player")) or ""]
    for _, of in ipairs({ me or {}, me and me.second or {} }) do
        for _, key in ipairs({ "usual", "pins" }) do
            if type(of[key]) == "table" and of[key][id] then return true end
        end
        for _, pr in pairs(type(of.pairs) == "table" and of.pairs or {}) do
            if type(pr) == "table" and (pr[1] == id or pr[2] == id) then return true end
        end
    end
    return false
end

function _G.PocketTweaks_Wears(id) return M.Wears(id) end

-- Lists added or changed by another add-on after this file was read: the kinds and places are indexed again.
function M.Reindex()
    BuildIndex()
    if M.on then Queue() end
end

local function Kinds(set)
    local t = {}
    for k in pairs(set or {}) do t[#t + 1] = k end
    table.sort(t)
    return #t > 0 and table.concat(t, ", ") or nil
end

function M:Status()
    local cd = ClassData()
    if not cd then return "idle" end
    local l = last
    if not (M.on and l.ctx) then return "ready; nothing looked at yet" end
    local a, b = l.worn[13], l.worn[14]
    local s = ("%s: %s and %s on"):format(TwoSets() and ("%s, %s"):format(l.spec or "?", SetName()) or l.spec or "?", Name(a), Name(b))
    if manual then
        s = s .. ", as you set them (left alone until the next boss dies, or the place, the enemy or your talent set changes; a pin keeps one in for good)"
    elseif #l.plan > 0 then
        s = s .. (stuck and "; could not put on " or "; waiting to put on ") .. PlanText(l.plan)
    end
    s = s .. ("; %s"):format(l.ctx.zone or "a place with no name") .. (l.ctx.room and (", " .. l.ctx.room) or "")
    local place, enemy = Kinds(l.ctx.place), Kinds(l.ctx.enemy)
    if place then s = s .. " (" .. place .. ")" end
    if l.ctx.enemyFrom == "said" then
        s = s .. "; enemy as you said: " .. (enemy or "none")
    elseif l.ctx.enemyFrom == "kept" then
        s = s .. "; enemy as you said of this dungeon: " .. (enemy or "none")
    elseif enemy then
        s = s .. "; enemy: " .. enemy
    end
    if l.pairWhy then s = s .. "; " .. l.pairWhy end
    if l.ctx.ride then s = s .. "; riding: " .. (RIDERS[l.ctx.ride] or Name(l.ctx.ride)) .. " in"
    elseif l.ctx.foe then s = s .. "; riding with an enemy player about: the pair stays on" end
    if l.ctx.tags and l.ctx.tags.pvp then
        s = s .. (l.ctx.battle and "; a battleground or arena: the PvP trinket's turn" or "; an enemy player about: the PvP trinket's turn")
    end
    if l.ctx.oneSet then s = s .. "; one pair for this dungeon" end
    return s .. (Mode() == "ask" and "; asks before swapping" or "; swaps by itself")
end

-- An item from what was typed: a number, a link, or part of a name on the class's lists.
local function Find(text)
    text = (text or ""):match("^%s*(.-)%s*$")
    local id = tonumber(text) or tonumber(text:match("item:(%d+)"))
    if id then return id end
    if text == "" then return nil end
    -- of several that fit ("insignia"), the one named in full, then one held or worn at the last look, then the first
    local want, cd = text:lower(), ClassData()
    local best, rank = nil, 0
    for _, list in pairs(cd and cd.lists or {}) do
        if type(list) == "table" then
            for _, e in ipairs(list) do
                local name = e.name and e.name:lower()
                if name and name:find(want, 1, true) then
                    local have = (last.held and last.held[e.id]) or (last.worn and (last.worn[13] == e.id or last.worn[14] == e.id))
                    local r = (name == want and 3) or (have and 2) or 1
                    if r > rank then best, rank = e.id, r end
                end
            end
        end
    end
    if best then return best end
    local ids = {}
    for id in pairs(pub.Owned()) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do                                  -- any trinket held, by the game's name for it
        local name = (Str(Call(C_Item and C_Item.GetItemNameByID, id)) or Str(Call(C_Item and C_Item.GetItemInfo, id)) or Str(Call(GetItemInfo, id)) or ""):lower()
        if name ~= "" and name:find(want, 1, true) then
            local r = (name == want and 3) or 2
            if r > rank then best, rank = id, r end
        end
    end
    return best
end

local function Count(id, bank)
    return Num(Call(C_Item and C_Item.GetItemCount, id, bank)) or Num(Call(GetItemCount, id, bank)) or 0
end

local function PrintList()
    local l = last
    if not l.entries then return end
    local me = Me()
    for _, e in ipairs(l.entries) do
        local s, why = Score(e, l.ctx.tags)
        local where
        if l.worn[13] == e.id or l.worn[14] == e.id then
            where = "|cff40ff40on|r"
        elseif l.held[e.id] then
            where = "in your bags"
        elseif Count(e.id, true) > Count(e.id, false) then
            where = "in your bank"
        else
            where = "|cff808080not held|r"
        end
        local turns = Kinds(When(e, l.ctx.tags))
        if why == USUAL then why = nil end
        print(("  %3d  %s: %s%s%s%s%s"):format(math.floor(s), Name(e.id), where, why and (why:find("^your pair") and (" (" .. why .. ")") or (" (" .. why .. " here)")) or "",
            usualSet[e.id] and ", usual" or "", (me and me.pins[e.id]) and ", pinned" or "",
            (turns and not why) and ("  [better against or in: " .. turns .. "]") or ""))
    end
end

-- The player's own pairs ---------------------------------------------------------------------------------------------
local function PairText(pr)
    local t = {}
    for i = 1, 2 do if pr[i] then t[#t + 1] = Name(pr[i]) end end
    return table.concat(t, " and ")
end

-- The place the player is in, as a pair is kept for it: its key, and its name as the game gives it.
local function HerePlace()
    local raw = (Inside() and Str(Call(GetInstanceInfo))) or Str(Call(GetRealZoneText)) or Str(Call(GetZoneText))
    local k = Key(raw)
    if k then return k, raw end
end

-- What was typed as a place or a kind: the key a pair is kept under and its name, or nil (and "several" where a part of
-- a name fits more than one place).
local function Where(text)
    text = (text or ""):lower():match("^%s*(.-)%s*$")
    if text == "" then return nil end
    if text == "here" then return HerePlace() end
    if text == "target" or text == "my target" then
        if not Yes(Call(UnitExists, "target")) or not Yes(Call(UnitCanAttack, "player", "target")) then return nil end
        local kind = Str(Call(UnitCreatureType, "target"))
        if not kind then return nil end
        kind = kind:lower()
        kindKnown[kind] = true
        return "@" .. kind, kind
    end
    local kind = text:gsub("^an? ", ""):gsub("^the ", "")
    for _, k in ipairs({ kind, (kind:gsub("s$", "")) }) do
        if kindKnown[k] then return "@" .. k, PairName("@" .. k) end
    end
    local me, k = Me(), Key(text)
    if me and type(me.pairs[k]) == "table" then return k, PairName(k, me.pairs[k]) end
    if placeNames[k] then return k, placeNames[k] end
    local hk, hn = HerePlace()
    if hk and hk == k then return hk, hn end
    local found, n = nil, 0
    for key in pairs(placeNames) do
        if key:find(k, 1, true) then found, n = key, n + 1 end
    end
    if n == 1 then return found, placeNames[found] end
    return nil, n > 1 and "several" or nil
end

-- The trinkets typed, apart by a comma, "and" or a plus: their numbers, and the first that could not be found.
local function Items(text)
    local ids, bad = {}, nil
    text = ((text or "") .. ","):gsub("%s+and%s+", ","):gsub("%s*%+%s*", ",")
    for part in text:gmatch("%s*(.-)%s*,") do
        if part ~= "" then
            local id = Find(part)
            if id then ids[#ids + 1] = id else bad = bad or part end
        end
    end
    return ids, bad
end

local function GroupOf(id)
    local cd = ClassData()
    for _, list in pairs(cd and cd.lists or {}) do
        for _, e in ipairs(type(list) == "table" and list or {}) do
            if e.id == id then return e.group end
        end
    end
end

-- Keeps, shows or forgets a pair. what: nil or "" shows it, "none" forgets it, "worn" takes the two that are on,
-- anything else names them.
local function KeepPair(key, name, what)
    local me = Me()
    if not me then return end
    local undo = (key:match("^@") and ("/pt trinkets pair %s = none"):format(key:sub(2)))
        or (key:match("^!") and ("/pt trinkets boss %s = none"):format(key:sub(2)))
        or ("/pt trinkets pair %s = none"):format(key)
    what = (what or ""):match("^%s*(.-)%s*$")
    local low = what:lower()
    if low == "" then
        local pr = me.pairs[key]
        ns.say(pr and ("trinkets: your pair for %s%s: %s. %s forgets it."):format(name, Here(), PairText(pr), undo)
            or ("trinkets: no pair of your own for %s%s; the usual choice applies there."):format(name, Here()))
        return
    end
    if low == "none" or low == "clear" or low == "forget" then
        local had = me.pairs[key]
        me.pairs[key] = nil
        manual = nil
        ns.say(had and ("trinkets: no pair of your own for %s%s any more; the usual choice applies there."):format(name, Here())
            or ("trinkets: there was no pair of your own for %s%s."):format(name, Here()))
        return
    end
    local ids, bad
    if low == "worn" then
        ids = {}
        for _, slot in ipairs(SLOTS) do
            local on = Num(Call(GetInventoryItemID, "player", slot))
            if on then ids[#ids + 1] = on end
        end
        if #ids == 0 then ns.say("trinkets: you have no trinket on to make a pair of.") return end
    else
        ids, bad = Items(what)
        if bad or #ids == 0 then
            ns.say(("trinkets: which trinket is \"%s\"? A link, part of its name, or its number; two with a comma between."):format(bad or what))
            return
        end
    end
    if #ids > 2 then ns.say("trinkets: a pair is two trinkets at the most.") return end
    if ids[2] and (ids[1] == ids[2] or (GroupOf(ids[1]) and GroupOf(ids[1]) == GroupOf(ids[2]))) then
        ns.say(("trinkets: %s and %s cannot be worn together."):format(Name(ids[1]), Name(ids[2])))
        return
    end
    me.pairs[key] = { ids[1], ids[2], name = (not key:match("^@")) and name or nil }
    manual = nil
    ns.say(("trinkets: your pair for %s%s: %s. Worn there over the usual choice. %s forgets it."):format(name, Here(), PairText(me.pairs[key]), undo))
end

-- Every pair of the talent set in use, the places first.
local function PairLines()
    local me, t = Me(), {}
    for key, pr in pairs(me and me.pairs or {}) do
        if type(pr) == "table" then t[#t + 1] = { key = key, text = ("%s: %s"):format(PairName(key, pr), PairText(pr)) } end
    end
    table.sort(t, function(a, b)
        local ak, bk = a.key:sub(1, 1) == "@", b.key:sub(1, 1) == "@"
        if ak ~= bk then return bk end
        return a.key < b.key
    end)
    return t
end

local function Shown(v)
    if v == nil then return "nothing" end
    if not plain(v) then return "hidden from addons" end
    return tostring(v)
end

local function AboutTarget()
    if not Yes(Call(UnitExists, "target")) then ns.say("trinkets: no target.") return end
    local typeName, typeID = Call(UnitCreatureType, "target")
    ns.say(("trinkets: your target is %s; type %s (number %s); family %s; rank %s."):format(
        Shown(Call(UnitName, "target")), Shown(typeName), Shown(typeID), Shown(Call(UnitCreatureFamily, "target")), Shown(Call(UnitClassification, "target"))))
    local data = Call(C_TooltipInfo and C_TooltipInfo.GetUnit, "target")
    for i, l in ipairs((type(data) == "table" and type(data.lines) == "table") and data.lines or {}) do
        if i > 5 then break end
        print(("  its tooltip, line %d: %s"):format(i, Shown(type(l) == "table" and l.leftText or nil)))
    end
    print("  counted as: " .. (Kinds(TargetKinds()) or "nothing a trinket turns on (or it cannot be read)"))
end

function M:Command(rest)
    rest = rest or ""
    local word, arg = rest:match("^(%S*)%s*(.-)%s*$")
    word = word:lower()
    local low, n = arg:lower(), tonumber(arg)
    local me = Me()
    if (word == "" or word == "open") and ns.TrinketWindow then
        ns.TrinketWindow(word == "open" or nil)
        return
    elseif word == "buttons" and M.ButtonsCommand then
        M.ButtonsCommand(low)
        return
    elseif word == "undo" then
        M.Undo()
        return
    elseif word == "auto" or word == "ask" then
        M.db.mode = word
        dismissed = nil
        ns.say(word == "auto" and "trinkets: swaps by itself, out of a fight." or "trinkets: shows a line to click when a better pair is waiting.")
    elseif (word == "pin" or word == "unpin") and me then
        if word == "unpin" and low == "all" then
            wipe(me.pins)
            ns.say("trinkets: nothing is pinned" .. Here() .. ".")
        else
            local id = Find(arg)
            if not id then ns.say("trinkets: which one? A link, part of its name, or its number.") return end
            me.pins[id] = (word == "pin") or nil
            manual = nil
            ns.say(word == "pin" and ("trinkets: %s stays in%s whenever you hold it, whatever the place or the enemy."):format(Name(id), Here()) or ("trinkets: %s is no longer pinned%s."):format(Name(id), Here()))
        end
    elseif word == "usual" and me then
        if low == "none" or low == "clear" then
            wipe(me.usual)
            ns.say("trinkets: no usual pair" .. Here() .. ".")
        elseif low == "worn" then
            local names = {}
            wipe(me.usual)
            for _, slot in ipairs(SLOTS) do
                local on = Num(Call(GetInventoryItemID, "player", slot))
                if on then me.usual[on] = true; names[#names + 1] = Name(on) end
            end
            manual = nil
            if #names == 0 then ns.say("trinkets: you have none on, so there is no usual pair" .. Here() .. ".")
            else ns.say(("trinkets: your usual pair%s: %s."):format(Here(), table.concat(names, " and "))) end
        else
            local id = Find(arg)
            if not id then ns.say("trinkets: which one? A link, part of its name, or its number. /pt trinkets usual none clears them.") return end
            me.usual[id] = (not me.usual[id]) or nil
            manual = nil
            ns.say(me.usual[id] and ("trinkets: %s is one of your usual pair" .. Here() .. ". A trinket made better by the place or the enemy still takes the weaker one's slot."):format(Name(id))
                or ("trinkets: %s is no longer one of your usual pair" .. Here() .. "."):format(Name(id)))
        end
    elseif word == "here" and me then
        local key, name = HerePlace()
        if not key then ns.say("trinkets: the game gives this place no name, so no pair can be kept for it.") return end
        KeepPair(key, name, arg == "" and "worn" or arg)
    elseif word == "boss" and me then
        local name, items = arg:match("^(.-)%s*=%s*(.*)$")
        if not name then
            if low == "" then name, items = "", "worn"
            elseif low == "none" or low == "clear" or low == "forget" then name, items = "", low
            else name, items = arg, "" end
        end
        if name == "" then
            local bo = BossFresh(GetTime())
            name = bo and (bo.name or (type(M.db.bossNames) == "table" and Str(M.db.bossNames[bo.id]))) or nil
            if not name then
                ns.say("trinkets: no boss in sight. Target it out of a fight, or name it: /pt trinkets boss onyxia = worn.")
                return
            end
        else
            -- a part of a name already known (a boss pulled before, or one with a pair) stands for the whole of it
            local want, found, n = name:lower(), nil, 0
            local known = {}
            for _, full in pairs(type(M.db.bossNames) == "table" and M.db.bossNames or {}) do if Str(full) then known[full] = true end end
            for key, pr in pairs(me.pairs) do if key:sub(1, 1) == "!" and type(pr) == "table" and Str(pr.name) then known[pr.name] = true end end
            for full in pairs(known) do
                if full:lower() == want then found, n = full, 1 break end
                if full:lower():find(want, 1, true) then found, n = full, n + 1 end
            end
            if n > 1 then ns.say(("trinkets: more than one boss has \"%s\" in its name. Type more of it."):format(name)) return end
            name = found or name
        end
        KeepPair(pub.BossKey(name), name, items)
    elseif (word == "pair" or word == "pairs") and me then
        local what, items = arg:match("^(.-)%s*=%s*(.*)$")
        what = what or arg
        if what == "" then
            local lines = PairLines()
            if #lines == 0 then
                ns.say(("trinkets: no pairs of your own%s. Put two on where you want them and type /pt trinkets here, or name a kind: /pt trinkets pair undead = rune, eye."):format(Here()))
            else
                ns.say(("trinkets: your own pairs%s, worn there over the usual choice:"):format(Here()))
                for _, l in ipairs(lines) do print("  " .. l.text) end
            end
            return
        end
        local key, name = Where(what)
        if not key then
            ns.say(name == "several" and ("trinkets: more than one place has \"%s\" in its name. Type more of it."):format(what)
                or ("trinkets: no place or kind called \"%s\" that the lists know. Go there with the two on and type /pt trinkets here."):format(what))
            return
        end
        KeepPair(key, name, items)
    elseif word == "enemy" then
        -- in a dungeon what is said is kept for that dungeon: it is one pair for the run, this visit and the next
        local dungeon = Inside() == "party" and Zones()[1] or nil
        if dungeon and type(M.db.dungeons) ~= "table" then M.db.dungeons = {} end
        if low == "" or low == "auto" then
            said = nil
            if dungeon then M.db.dungeons[dungeon] = nil end
            ns.say(dungeon and "trinkets: this dungeon goes by its own list again." or "trinkets: the enemy is read from your target and the place again.")
        else
            local set, list = {}, {}
            if low ~= "none" then
                for kind in low:gmatch("%a+") do set[(kind:gsub("s$", ""))] = true end
            end
            for kind in pairs(set) do list[#list + 1] = kind end
            table.sort(list)
            if dungeon then
                said = nil
                M.db.dungeons[dungeon] = list
                ns.say((#list == 0 and "trinkets: no special enemy in this dungeon, now and when you come back. /pt trinkets enemy auto forgets it."
                    or "trinkets: fighting %s in this dungeon, now and when you come back. /pt trinkets enemy auto forgets it."):format(table.concat(list, ", ")))
            elseif #list == 0 then
                said = "none"
                ns.say("trinkets: no special enemy here, until you leave.")
            else
                said = set
                ns.say(("trinkets: fighting %s here, until you leave. /pt trinkets enemy auto to go back."):format(table.concat(list, ", ")))
            end
        end
        manual = nil
    elseif word == "dungeon" and (low == "set" or low == "target") then
        M.db.dungeon = low == "target" and "target" or nil
        ns.say(low == "set" and "trinkets: one pair for a whole dungeon, put on as you walk in. Targets there change nothing."
            or "trinkets: in a dungeon the pair follows your target, as it does outside.")
    elseif word == "spec" and me then
        local cd, found = ClassData(), nil
        for _, s in ipairs(cd and cd.specs or {}) do if s.key == low then found = s end end
        if low == "auto" or low == "" then
            me.spec = nil
            ns.say("trinkets: the list follows your talents.")
        elseif found then
            me.spec = found.key
            ns.say(("trinkets: uses the %s list whatever the talents."):format(found.name or found.key))
        else
            ns.say("trinkets: no list called \"" .. low .. "\" for this class.")
            return
        end
    elseif word == "hold" and n then
        M.db.hold = math.max(0, math.floor(n))
        ns.say(("trinkets: an enemy's kind is kept for %d seconds after you last targeted one."):format(Hold()))
    elseif word == "toast" then
        local w, y = low:match("^(%S*)%s*(.-)$")
        if w == "instances" or w == "everywhere" or w == "off" then
            M.db.toast = w ~= "instances" and w or nil
        elseif w == "y" and tonumber(y) then
            M.db.toastY = tonumber(y) ~= TOAST_Y and tonumber(y) or nil
            ToastPlace()
        elseif w == "test" then
            local l = last.worn or {}
            ShowToast({ l[13] or Num(Call(GetInventoryItemID, "player", 13)), l[14] or Num(Call(GetInventoryItemID, "player", 14)) }, "a test of the pop-up: right-click puts it away")
        end
        local where = ToastWhere()
        ns.say("trinkets: the pop-up when the pair changes is " .. (where == "off" and "off" or (where == "everywhere" and "on everywhere" or "on in dungeons and raids"))
            .. "; with a raid boss targeted it also says when the pair is already right. /pt trinkets toast instances | everywhere | off | test | y " .. TOAST_Y)
    elseif word == "say" and (low == "on" or low == "off") then
        M.db.say = low == "on"
        ns.say("trinkets: a chat line for each swap is " .. low .. ".")
    elseif word == "order" then
        local zone = Inside() and Zones()[1] or nil
        if not zone then ns.say("trinkets: a boss order belongs to a dungeon or raid. Type this inside one.") return end
        local where = Str(Call(GetInstanceInfo)) or zone
        if low == "none" or low == "clear" or low == "default" then
            if type(M.db.order) == "table" then M.db.order[zone] = nil end
        elseif arg ~= "" then
            local list = {}
            for name in (arg .. ">"):gmatch("%s*([^>,]-)%s*[>,]") do if name ~= "" then list[#list + 1] = name end end
            if #list < 2 then ns.say("trinkets: name the bosses in the order you fight them, with > between: /pt trinkets order first boss > second boss > third boss.") return end
            if type(M.db.order) ~= "table" then M.db.order = {} end
            M.db.order[zone] = list
        end
        local order, mine = pub.Order(zone)
        if arg ~= "" then bossNow = nil; pub.Arrive(); Queue() end
        if not order then
            ns.say(("trinkets: no boss order for %s yet. It learns one from your pulls, or set it: /pt trinkets order first boss > second boss."):format(where))
        else
            ns.say(("trinkets: the order for %s (%s): %s. /pt trinkets order none goes back to %s."):format(where, mine and "yours" or "the usual one",
                table.concat(pub.Names(order), " > "), "the usual one and what your pulls teach"))
        end
    elseif word == "rooms" then
        if low == "on" or low == "off" then
            if low == "off" then M.db.rooms = false else M.db.rooms = nil end
            if bossNow and bossNow.room and not RoomsOn() then bossNow = nil end
            roomNow = nil
            Queue()
        end
        local k, room = pub.Room()
        local known = {}
        for _, id in ipairs(k and pub.RoomBosses(zoneNow, k) or {}) do known[#known + 1] = BossName(id) or ("fight " .. id) end
        ns.say("trinkets: dressing for a boss as you walk into its room is " .. (RoomsOn() and "on" or (AheadOn() and "off" or "off, as dressing ahead is"))
            .. (room and ("; this room is " .. room .. (#known > 0 and (", where " .. table.concat(known, ", ") .. " is fought") or ", with no boss known yet: a pull here teaches it"))
                or "; no room of its own here") .. ". /pt trinkets rooms on | off")
    elseif word == "ahead" then
        if low == "on" or low == "off" then
            if low == "off" then M.db.ahead = false else M.db.ahead = nil end
            if bossNow and bossNow.ahead and not AheadOn() then bossNow = nil end
            Queue()
        end
        local b = AheadOn() and BossFresh(GetTime())
        ns.say("trinkets: dressing for the next boss as soon as one is dead, and for the same boss after a wipe, is " .. (AheadOn() and "on" or "off")
            .. ((b and b.ahead) and ("; just now that is " .. (b.name or "a boss")) or "") .. ". /pt trinkets ahead on | off")
    elseif word == "carrot" then
        local w, v = low:match("^(%S*)%s*(.-)$")
        if w == "on" or w == "off" then
            M.db.ride = w == "off" and "off" or nil
        elseif w == "foe" and (v == "on" or v == "off") then
            if v == "off" then M.db.rideFoe = false else M.db.rideFoe = nil end
        end
        manual = nil
        ns.say("trinkets: the Carrot on a Stick while riding out of dungeons and raids is " .. (RideOn() and "on" or "off")
            .. (RideOn() and ("; with an enemy player about it " .. (FoeOn() and "stays off for " .. FOE_HOLD .. " seconds" or "stays on")) or "")
            .. ". /pt trinkets carrot on | off, carrot foe on | off")
    elseif word == "pvp" then
        local w, v = low:match("^(%S*)%s*(.-)$")
        if w == "on" or w == "off" then
            if w == "off" then M.db.pvp = false else M.db.pvp = nil end
        elseif w == "hold" and tonumber(v) then
            M.db.pvpHold = math.max(0, math.min(600, math.floor(tonumber(v))))
        end
        manual = nil
        ns.say("trinkets: the PvP trinket with an enemy player about is "
            .. (PvpOn() and ("on, for " .. PvpHold() .. " seconds after the last one seen, and always in a battleground or arena") or "off")
            .. (type(_G.Spy) == "table" and "" or "; Spy is not loaded, so only your target tells of one")
            .. ". /pt trinkets pvp on | off | hold <seconds>")
    elseif word == "y" and n then
        M.db.y = math.floor(n); Place()
        ns.say("trinkets: the line sits " .. -M.db.y .. " from the top.")
    elseif word == "target" then
        AboutTarget()
        return
    else
        local ok, err = pcall(Look)
        if not ok then M.err = tostring(err) end
        ns.say("trinkets: " .. M:Status() .. ".")
        PrintList()
        local lines = PairLines()
        if #lines > 0 then
            local t = {}
            for i, l in ipairs(lines) do t[i] = l.text end
            print(("  your own pairs%s: %s"):format(Here(), table.concat(t, "; ")))
        end
        print("  /pt trinkets | list | buttons | auto | ask | usual <item> | usual worn | here | pair <place or kind> = <item>, <item> | pin <item> | unpin <item> | enemy <kind> | dungeon set or target | spec <name> | hold <seconds> | carrot on | off | pvp on | off | target")
        return
    end
    Queue()
end

M.name = "Trinkets"
M.desc = "Puts the right two trinkets on before the pull, or reminds you to. Open the trinket window, click a picture and choose: a usual pair, then a pair of your own for any boss, dungeon, raid, zone or kind of enemy. Your two trinkets can also stand on screen as buttons that say what is on, why, and who is next. Out of a fight the pair for where you are goes on by itself, or a line asks first; in a fight it waits and swaps as the fight ends. A pop-up names the pair when it changes and when you target a raid boss. Once a raid's bosses have been pulled in order, the pair for the next boss goes on as the last one dies. It also puts Carrot on a Stick on while you ride, and a pair of your choice on with an enemy player about. Each talent set keeps its own pairs, and a trinket you change by hand is left alone until the place, the enemy or the talent set changes. Works for every class."

-- Asked afresh each time: the page can be open while the talent set changes.
local function Mine(what, id)
    local me = Me()
    return me and me[what][id] == true or false
end

local function Keep(what, id, on)
    local me = Me()
    if not me then return end
    me[what][id] = on and true or nil
    manual = nil
    Queue()
end

local MODES = { "Swap for me", "Remind me (click to swap)" }
function M:BuildOptions()
    local o = {}
    if ns.TrinketWindow then
        o[#o + 1] = { type = "button", label = "Open the trinket window", tip = "Every boss, place and kind of enemy with its pair. Click a trinket's picture to change it. Also /pt trinkets.",
                      func = function() ns.TrinketWindow(true) end }
    end
    for _, c in ipairs(M.ButtonOptions and M.ButtonOptions() or {}) do o[#o + 1] = c end
    for _, c in ipairs({
        { type = "choice", label = "When a better pair is waiting", values = MODES, tip = "The reminder is a line on screen naming the pair, which swaps it when clicked and goes away with a right-click. Either way nothing is swapped in a fight: it waits and goes on as the fight ends.",
          get = function() return Mode() == "ask" and MODES[2] or MODES[1] end,
          set = function(v) M:Command(v == MODES[2] and "ask" or "auto") end },
        { type = "toggle", label = "Say each swap in chat",
          get = function() return M.db.say ~= false end, set = function(on) M.db.say = on and true or false end },
        { type = "choice", label = "Pop-up when the pair changes", values = WHERE,
          tip = "The two trinkets with their pictures and why, for six seconds, near the top of the screen. With a raid boss targeted and the pair already right it says so too. Right-click puts it away.",
          get = function() local w = ToastWhere(); return w == "instances" and WHERE[1] or w end,
          set = function(v) local w = WHERE_KEY[v] or "instances"; M.db.toast = w ~= "instances" and w or nil end },
        { type = "button", label = "Show the pop-up", func = function() M:Command("toast test") end },
        { type = "toggle", label = "Carrot on a Stick while riding",
          tip = "Mounted out of dungeons and raids, it takes the slot of the trinket that loses least (one with no use first; a pinned one never), and the pair comes back as you get down. It needs a pair to come back to, so it waits until you have ticked your usual two. Nothing is said in chat for it.",
          get = RideOn, set = function(on) M.db.ride = (not on) and "off" or nil; manual = nil; Queue() end },
        { type = "toggle", label = "Not with an enemy player about",
          tip = "While an enemy player is your target (or, with the Spy add-on, one is seen or targets you), and for 30 seconds after, the carrot stays off and your pair is on. With your PvP trinket on for them, the carrot rides beside it.",
          get = FoeOn, set = function(on) if on then M.db.rideFoe = nil else M.db.rideFoe = false end; Queue() end },
        { type = "toggle", label = "PvP trinket with an enemy player about",
          tip = "Out of dungeons and raids, as soon as an enemy player is your target (or, with the Spy add-on, one is seen or targets you), your pair for them goes on and stays while they are about. In a battleground or arena it is always on. Set the pair with /pt trinkets pair pvp = <trinket>, <trinket>.",
          get = PvpOn, set = function(on) if on then M.db.pvp = nil else M.db.pvp = false end; manual = nil; Queue() end },
        { type = "slider", label = "Keep it on after the last one seen (seconds)", min = 0, max = 600, step = 15,
          tip = "A trinket with a use waits 30 seconds after it goes on, so it goes on at the first sight and is not taken off at once.",
          get = PvpHold, set = function(v) M.db.pvpHold = v; Queue() end },
        { type = "toggle", label = "Dress for a boss as you walk into its room",
          tip = "In a raid, most bosses have a room of their own. Walking into one whose boss is alive puts that boss's pair on, whatever order your raid goes in. Each pull teaches the room it began in. Off, the boss order and your target decide.",
          get = function() return M.db.rooms ~= false end, set = function(on) if on then M.db.rooms = nil else M.db.rooms = false end; roomNow = nil; Queue() end },
        { type = "toggle", label = "One pair for a whole dungeon",
          tip = "Put on as you walk in, from the dungeon's kind of land and what it is full of, and left alone until you leave. Off, the pair follows your target there too. A raid always follows the target.",
          get = OneSet, set = function(on) M.db.dungeon = (not on) and "target" or nil; Queue() end },
        { type = "slider", label = "Keep the enemy's kind for (seconds)", min = 0, max = 600, step = 30,
          tip = "After you last targeted one, so the pair does not go back and forth between pulls.",
          get = Hold, set = function(v) M.db.hold = v; Queue() end },
    }) do o[#o + 1] = c end
    local cd, me = ClassData(), Me()
    local key = cd and Spec(cd)
    local list = cd and ListOf(cd, key)
    if list and me then
        local entries = Entries(list)
        local held = Held(entries)
        local any, window = false, ns.TrinketWindow ~= nil      -- the window has the usual pair and the rest: not twice
        for _, e in ipairs(window and {} or entries) do
            if (held[e.id] or me.usual[e.id]) and not RIDERS[e.id] then
                if not any then
                    any = true
                    o[#o + 1] = { type = "header", label = TwoSets() and ("Your usual pair: %s"):format(SetName()) or "Your usual pair" }
                end
                local id = e.id
                o[#o + 1] = { type = "toggle", label = Name(id),
                              tip = "Worn when nothing special applies. A trinket made better by the place or the enemy still takes the weaker one's slot, and this one comes back after." .. (TwoSets() and " The other talent set has a pair of its own: switch to it and tick that one there." or ""),
                              get = function() return Mine("usual", id) end,
                              set = function(on) Keep("usual", id, on) end }
            end
        end
        if any then
            o[#o + 1] = { type = "button", label = "Make the two I have on my usual pair" .. (TwoSets() and " for this talent set" or ""), func = function() M:Command("usual worn") end }
        end
        if not window then
        o[#o + 1] = { type = "header", label = TwoSets() and ("Your own pairs: %s"):format(SetName()) or "Your own pairs" }
        local built = Set()                        -- the talent set these lines were written for
        for _, l in ipairs(PairLines()) do
            local key, kept = l.key, me.pairs[l.key]
            o[#o + 1] = { type = "toggle", label = l.text,
                          tip = "Worn there over the usual choice; only a pinned trinket is harder. Untick to forget it." .. (TwoSets() and " The other talent set has pairs of its own." or ""),
                          get = function() local now = Me(); return now ~= nil and now.pairs[key] ~= nil end,
                          set = function(on)
                              local now = Me()
                              if not now then return end
                              -- the talent set changed with this page open: its lines are the other set's
                              if Set() ~= built then
                                  if ns.ui and ns.ui.Rebuild then ns.ui.Rebuild() end
                                  return
                              end
                              now.pairs[key] = on and kept or nil
                              manual = nil
                              Queue()
                          end }
        end
        o[#o + 1] = { type = "button", label = "Make the two I have on my pair for this place" .. (TwoSets() and ", in this talent set" or ""),
                      tip = "For the dungeon, raid or zone you are in.",
                      func = function() M:Command("here") end }
        o[#o + 1] = { type = "button", label = "Make them my pair for the boss I have targeted",
                      tip = "Target the boss out of a fight first. Where the game hides a boss's name the first pull teaches it; by name: /pt trinkets boss onyxia = worn.",
                      func = function() M:Command("boss") end }
        o[#o + 1] = { type = "button", label = "Make them my pair for my target's kind",
                      tip = "Undead, dragonkin, demon and so on, as the game names your target. For a kind of land or a place by name: /pt trinkets pair forest = worn.",
                      func = function() M:Command("pair target = worn") end }
        end
        any = false
        for _, e in ipairs(entries) do
            if me.pins[e.id] then
                if not any then any = true; o[#o + 1] = { type = "header", label = "Pinned: always in" } end
                local id = e.id
                o[#o + 1] = { type = "toggle", label = Name(id) .. " (pinned)", tip = "Pinned with /pt trinkets pin: it stays in whatever the place or the enemy. Untick to let it go.",
                              get = function() return Mine("pins", id) end,
                              set = function(on) Keep("pins", id, on) end }
            end
        end
    end
    o[#o + 1] = { type = "header", label = "Less often needed" }
    o[#o + 1] = { type = "slider", label = "Line: distance from the top", min = 0, max = 800, step = 5,
                  get = function() return -(tonumber(M.db.y) or DEFAULT_Y) end, set = function(v) M.db.y = -v; Place() end }
    M.options = o
end

-------------------------------------------------------------------------------
-- For the trinket window (TrinketWindow.lua) and the buttons on screen (TrinketButtons.lua)
-------------------------------------------------------------------------------
M.Name, M.Icon, M.Mode = Name, Icon, Mode

-- Picking by hand ---------------------------------------------------------------------------------------------------
pub.pick = {}                               -- [slot] = a trinket picked while nothing could be swapped

-- Puts one on in a slot now. One worn in the other slot changes places with it.
function pub.PutOn(slot, id)
    if Num(Call(GetInventoryItemID, "player", slot)) == id or not CanEquip() then return false end
    if Num(Call(GetInventoryItemID, "player", slot == 13 and 14 or 13)) == id then
        Call(PickupInventoryItem, slot == 13 and 14 or 13)
        Call(PickupInventoryItem, slot)
    else
        local at = Held({ { id = id } })[id]
        if not (at and at.bag) then return false end
        C_Container.PickupContainerItem(at.bag, at.s)
        EquipCursorItem(slot)
    end
    if Call(GetCursorInfo) ~= nil then Call(ClearCursor) end
    return true
end

-- The picks waiting, as soon as nothing stands in the way. True where any went on. What was worn is noted first, so
-- that the next look sees a change by hand and leaves it alone.
function pub.TakePicks(worn)
    if next(pub.pick) == nil then return false end
    local busy = Busy()
    if busy then
        if busy ~= "fight" then C_Timer.After(1, Queue) end
        return false
    end
    local picks, any = pub.pick, false
    pub.pick = {}
    lastWorn = worn
    for _, slot in ipairs(SLOTS) do
        if picks[slot] and pub.PutOn(slot, picks[slot]) then expecting[slot] = nil; any = true end
    end
    if any then C_Timer.After(SETTLE, Queue) end
    return any
end

-- The player's own choice for a slot: on at once, or as the fight ends. Picking the same one again in a fight takes it back.
function M.Wear(slot, id)
    if pub.pick[slot] == id then
        pub.pick[slot] = nil
    else
        local other = slot == 13 and 14 or 13
        if pub.pick[other] == id then pub.pick[other] = nil end
        pub.pick[slot] = Num(Call(GetInventoryItemID, "player", slot)) ~= id and id or nil
    end
    if M.on then Queue() else pub.TakePicks(lastWorn) end
    pub.Tell()
end

-- The pair that was on before the last swap, put back and left alone like any change by hand.
function M.Undo()
    local was = toast and toast.was
    if not was then ns.say("trinkets: no swap to undo.") return end
    toast.was = nil
    toast:Hide()
    for _, slot in ipairs(SLOTS) do
        if was[slot] and Num(Call(GetInventoryItemID, "player", slot)) ~= was[slot] then pub.pick[slot] = was[slot] end
    end
    Queue()
end

-- The pair that is waiting: put on, or left for now. And the player's own choice let go.
function M.Take()
    if not (last.plan and #last.plan > 0) or Busy() or not CanEquip() then return end
    if Swap(last.plan, last.entries and Held(last.entries) or last.held) > 0 then tries = tries + 1 end
    C_Timer.After(SETTLE, Queue)
end
function M.Leave() dismissed = triedKey; Queue() end
function M.Release() manual = nil; pub.pick = {}; Queue(); pub.Tell() end

-- What the buttons show: what is on, what waits and why.
function M.State()
    local l, s = last, { fight = Busy() == "fight", pick = pub.pick, worn = {}, want = {} }
    for _, slot in ipairs(SLOTS) do
        s.worn[slot] = Num(Call(GetInventoryItemID, "player", slot))
        s.want[slot] = s.worn[slot]
    end
    local plan = l.plan or {}
    s.picked = next(pub.pick) ~= nil
    s.manual = manual ~= nil and #plan > 0
    s.waiting = #plan > 0 and not manual and dismissed ~= PlanKey(plan) and not RideOnly(plan)
    s.stuck = s.waiting and stuck
    s.ask = Mode() == "ask"
    s.inside = l.ctx and l.ctx.inside or false
    if s.waiting then
        for _, p in ipairs(plan) do s.want[p.slot] = p.id end
        s.why = pub.Reasons(plan)[1]
    end
    local want = l.want or {}
    if l.ctx and l.ctx.ride then s.label = "Riding"
    elseif l.pairWhy and want[1] and pairSet[want[1].e.id] then s.label = (l.pairWhy:gsub("^your pair", "Your pair"))
    elseif want[1] and (want[1].why == USUAL or (want[2] and want[2].why == USUAL)) then s.label = "Your usual pair"
    elseif want[1] then s.label = "Best for here" end
    local b = l.ctx and l.ctx.boss
    if b and (b.name or BossName(b.id)) then s.boss, s.nextUp = b.name or BossName(b.id), b.ahead and true or false end
    return s
end

-- Every trinket worn or in the bags, by name.
function M.Choices()
    local ids, out = {}, {}
    pub.ownedAt, pub.ownedFrom = nil, nil
    for id in pairs(pub.Owned()) do ids[#ids + 1] = { id = id } end
    local held = Held(ids)
    for _, e in ipairs(ids) do
        out[#out + 1] = { id = e.id, name = Name(e.id), slot = held[e.id] and held[e.id].slot, usable = Usable(e.id) }
    end
    table.sort(out, function(a, b) if a.name ~= b.name then return a.name < b.name end return a.id < b.id end)
    return out
end

-- The pairs kept ----------------------------------------------------------------------------------------------------
-- Raids on Forever and before it, so that a pair is shown for a place as it would be worn inside.
local RAIDS = { ["hyjal summit"] = true, ["barrow deeps"] = true, ["onyxia's lair"] = true, ["molten core"] = true, ["blackwing lair"] = true,
    ["naxxramas"] = true, ["zul'gurub"] = true, ["ruins of ahn'qiraj"] = true, ["temple of ahn'qiraj"] = true, ["ahn'qiraj"] = true }

-- Answers what would be worn for a boss, a place or a kind with the trinkets held now: { id, id }, why, and the key
-- of the player's own pair where one decides it. One of these serves a whole page: the bags are read once.
function M.Previewer()
    local cd = ClassData()
    local list = ListOf(cd, (Spec(cd)))
    if not list then return function() return {} end end
    local entries = Entries(list)
    local held, worn = Held(entries)
    return function(p)
        local c = { tags = {}, zones = { p.zone }, zone = p.zone, place = {}, enemy = {}, boss = p.boss }
        for tag in pairs(p.zone and placeIndex[p.zone] or {}) do c.place[tag] = true end
        for tag, on in pairs((p.zone and type(M.db.places) == "table" and M.db.places[p.zone]) or {}) do c.place[tag] = on or nil end
        for _, kind in ipairs(p.zone and instIndex[p.zone] or {}) do c.enemy[kind] = true end
        for _, kind in ipairs(p.boss and bossIndex[p.boss.id] or {}) do c.enemy[kind] = true end
        if p.kind then c[(kindKnown[p.kind] and type(D.places) == "table" and D.places[p.kind]) and "place" or "enemy"][p.kind] = true end
        for tag in pairs(c.place) do c.tags[tag] = true end
        for kind in pairs(c.enemy) do c.tags[kind] = true end
        if p.zone and RAIDS[p.zone] then c.tags.raid = true elseif p.zone and p.inside then c.tags.dungeon = true end
        if p.zone and lowIndex[p.zone] then c.tags.lowmana = true end
        local a, b, k = pairSet, pairWhy, pairKey                -- the look's own, put back after
        TakePair(c)
        local want, why, key = Pick(entries, c.tags, held, worn), pairWhy, pairKey
        pairSet, pairWhy, pairKey = a, b, k
        local tag                                               -- a condition that decided it, with no pair of the player's own
        for i = 1, 2 do
            local w = not key and want[i] and want[i].why
            if w and w ~= USUAL and w ~= "pinned" then tag = tag or KIND_WORDS[w] or w end
        end
        return { want[1] and want[1].e.id, want[2] and want[2].e.id }, why, key, tag
    end
end

-- The player's own pair under a key, and the usual pair, as { id, id }.
function M.PairOf(key)
    local me = Me()
    local pr = me and me.pairs[key]
    if type(pr) == "table" then return { pr[1], pr[2] } end
end
function M.Usual()
    local me, ids = Me(), {}
    for id in pairs(me and me.usual or {}) do ids[#ids + 1] = id end
    table.sort(ids, function(a, b) local x, y = Name(a), Name(b) if x ~= y then return x < y end return a < b end)
    return ids
end

-- The key a boss's pair is under: the one it has under any of its names, else its own name's.
function M.BossPairKey(b)
    local me = Me()
    for _, name in ipairs(pub.NamesOf(b)) do
        local k = pub.BossKey(name)
        if k and me and type(me.pairs[k]) == "table" then return k end
    end
    return pub.BossKey(b.name)
end

-- Every change made in the window can be taken back once.
local function Note(me)
    local old = { me = me, pairs = {}, usual = {} }
    for k, pr in pairs(me.pairs) do old.pairs[k] = type(pr) == "table" and { pr[1], pr[2], name = pr.name } or pr end
    for id in pairs(me.usual) do old.usual[id] = true end
    pub.old = old
end
local function Changed() manual = nil; Queue(); pub.Tell() end
function M.CanUndoEdit() return pub.old ~= nil and pub.old.me == Me() end
function M.UndoEdit()
    local me, old = Me(), pub.old
    if not (me and old and old.me == me) then return end
    me.pairs, me.usual, pub.old = old.pairs, old.usual, nil
    Changed()
end

function M.TogetherOK(a, b)
    if not (a and b) then return true end
    return a ~= b and not (GroupOf(a) and GroupOf(a) == GroupOf(b))
end
-- Keeps a pair under a key ("usual" is the usual pair). False where the two cannot be worn together.
function M.SetPair(key, name, a, b)
    local me = Me()
    if not me or not (a or b) or not M.TogetherOK(a, b) then return false end
    if not a then a, b = b, nil end
    Note(me)
    if key == "usual" then
        me.usual = { [a] = true }
        if b then me.usual[b] = true end
    else
        me.pairs[key] = { a, b, name = (not key:match("^@")) and name or nil }
    end
    Changed()
    return true
end
function M.ForgetPair(key)
    local me = Me()
    if not me then return end
    Note(me)
    if key == "usual" then me.usual = {} else me.pairs[key] = nil end
    Changed()
end

-- One trinket for another in the usual pair and every pair kept. A pair that has the new one already, or could not
-- hold it beside its other, stays as it is. Returns how many changed.
function M.Replace(out, into)
    local me = Me()
    if not me or out == into then return 0 end
    Note(me)
    local n = 0
    if me.usual[out] and not me.usual[into] then
        local fits = true
        for id in pairs(me.usual) do if id ~= out and not M.TogetherOK(id, into) then fits = false end end
        if fits then me.usual[out] = nil; me.usual[into] = true; n = n + 1 end
    end
    for _, pr in pairs(me.pairs) do
        for i = 1, 2 do
            if type(pr) == "table" and pr[i] == out and M.TogetherOK(pr[3 - i], into) then pr[i] = into; n = n + 1 end
        end
    end
    if n == 0 then pub.old = nil end
    Changed()
    return n
end

-- The pages ---------------------------------------------------------------------------------------------------------
-- Every raid with a boss order, shipped, set by hand or learnt from pulls: { key, name, bosses = { { id, name, dead, next } } }.
function M.Raids()
    local keys, names, out = {}, {}, {}
    for name in pairs(type(D.order) == "table" and D.order or {}) do names[Key(name)] = name; keys[Key(name)] = true end
    for _, from in ipairs({ M.db.order or {}, M.db.bossRooms or {} }) do for k in pairs(from) do keys[k] = true end end
    for k in pairs(keys) do
        local r, had = { key = k, name = names[k] or placeNames[k] or (k:gsub("^%l", string.upper)), bosses = {} }, {}
        local function add(id, name)
            if not name or had[id] then return end
            had[id] = true
            r.bosses[#r.bosses + 1] = { id = id, name = name, dead = pub.Killed(k, Num(id), name),
                next = zoneNow == k and bossNow ~= nil and (bossNow.id == id or (Key(bossNow.name) ~= nil and Key(bossNow.name) == Key(name))) or false }
        end
        for _, row in ipairs(pub.Order(k) or {}) do add(pub.Named(row)) end
        if #r.bosses == 0 then
            local rooms = {}
            for room in pairs(type(M.db.bossRooms) == "table" and type(M.db.bossRooms[k]) == "table" and M.db.bossRooms[k] or {}) do rooms[#rooms + 1] = room end
            table.sort(rooms)
            for _, room in ipairs(rooms) do for _, id in ipairs(pub.RoomBosses(k, room)) do add(id, BossName(id)) end end
        end
        if #r.bosses > 0 then out[#out + 1] = r end
    end
    table.sort(out, function(a, b) return (a.name:gsub("^The ", "")) < (b.name:gsub("^The ", "")) end)
    return out
end
function M.Zone() return zoneNow or (Zones() or {})[1] end

-- Places with a pair or a kind of their own, the one you are in first: { key, name, here, inside }.
function M.Places()
    local out, had = {}, {}
    local function add(k, name, here)
        if not k or had[k] then return end
        had[k] = true
        out[#out + 1] = { key = k, name = name or placeNames[k] or k, here = here, inside = instIndex[k] ~= nil }
    end
    local hk, hn = HerePlace()
    add(hk, hn, true)
    local rest, me = {}, Me()
    for k, pr in pairs(me and me.pairs or {}) do
        if not k:match("^[@!]") then rest[#rest + 1] = { k, type(pr) == "table" and pr.name or placeNames[k] or k } end
    end
    for k in pairs(instIndex) do rest[#rest + 1] = { k, placeNames[k] } end
    table.sort(rest, function(a, b) return (tostring(a[2]):gsub("^The ", "")) < (tostring(b[2]):gsub("^The ", "")) end)
    for _, r in ipairs(rest) do add(r[1], r[2]) end
    return out
end

-- The kinds of enemy, then the kinds of land, as words.
function M.Kinds()
    local enemies, lands, t = {}, {}, {}
    for _, kind in pairs(type(D.types) == "table" and D.types or {}) do t[kind] = true end
    for kind in pairs(type(D.names) == "table" and D.names or {}) do t[kind] = true end
    for kind in pairs(t) do enemies[#enemies + 1] = kind end
    for kind in pairs(type(D.places) == "table" and D.places or {}) do lands[#lands + 1] = kind end
    table.sort(enemies); table.sort(lands)
    return enemies, lands
end

M._test = { Pub = pub, Look = Look, Short = function() if toast and toast:IsShown() then return toast.shownHead, toast.shownShort, toast.was ~= nil end end, Reloaded = function() manual, lastWorn = nil, nil end, Arrive = function(n) ARRIVE = n; settling = settling + 1; arriving, pub.newHere, pub.agreed = nil, false, nil end, Shown = function() return shown end, Kind = function() return shownKind end,
            Toast = function() if toast and toast:IsShown() then return toast.shownTitle, toast.shownSub end end,
            Boss = function() return bossNow end, AHEAD_HOLD = AHEAD_HOLD, ToastFrame = function() return toast end, Foe = function() return foeAt end,
            Click = function(button) Click(nil, button) end, Frame = function() return ev end,
            Last = function() return last end, Seen = function() return seen end }
