-- Character window: a window of its own in place of the game's character window.
--
-- Your gear down both sides of your model, each piece with its name in its quality's colour, its item level and its
-- enchant by its own words in green, or "Missing enchant" in red where a piece that can take one has none; the weapons along the foot. On
-- the right your stats (General and Attributes, then Spell, Melee, Ranged or Defence as you pick, the first look
-- going by class), your gear sets and your titles. Along the bottom the game's own tabs: Reputation, Skills, PvP,
-- Currency and Statistics open the game's window on that tab, and its Character tab brings this one back.
--
-- How it takes the game's place: whenever the game's window comes up on its Character tab (the C key, the micro
-- menu, its own tab) it is put away as it opens and this one shows instead, and a second press of C closes this one.
-- /pt sheet game opens the game's own.
--
-- The stats are worked out as the game's own window works them out: spell damage is the lowest of the six schools,
-- with each school under it; hit is the rating's bonus plus the modifier, beside what a raid boss asks for; mana
-- regeneration is per five seconds, while casting and while not.
--
-- The gear: a click picks a piece up, or puts on the one on the cursor, as the game's slots do; Shift links it, Ctrl
-- tries it on; a right-click (or the game's key for it, Alt) lists what in your bags can go there, and a click on one
-- of those puts it on. Drag the model to turn it, the wheel zooms in. Escape closes it.
--
-- Enchants, oils and armour kits: the click that puts one on a worn piece is one the game takes only from its own
-- code. So while one waits, out of a fight, one of the game's secure buttons lies over the slot under the pointer
-- and its click puts the spell on as the game's own slots do. It sits on UIParent at the slot's place, so nothing of
-- this window becomes protected. In a fight the game's own window (/pt sheet game) is the way.
--
-- In a fight the game's ways of showing and putting away a window may not be asked for by an add-on. So there this
-- window is shown and hidden plainly, where it last stood, and the game's is hidden plainly too; should the game call
-- its window protected just then, it is left open, unseen, under this one and closes with it.
--
-- Behind the model stands one panel of the game's own talent art for your class (the tree with the most points), or
-- the class's dressing room, or nothing. With EllesmereUI loaded the text takes its font; without it, the game's.
--
-- Another add-on may name the enchant to get for each slot (PocketTweaks.EnchantPicks) and offer saving of gear
-- sets (PocketTweaks.SaveGearSet, NewGearSet). Without one, a missing enchant is only said to be missing, and the
-- Sets tab lists and wears the game's sets.
--
--     /pt sheet              open or close it
--     /pt sheet game         the game's own window, on its Character tab
--     /pt sheet replace on | off    whether it takes the game's place (on)
--     /pt sheet name first | full   your first name alone, or with your surname (first)
--     /pt sheet picks on | off      name the enchant to get where another add-on knows one (off)
--     /pt sheet backdrop talents | room | none
--     /pt sheet scale 90     its size, 70 to 130 percent
--     /pt sheet zoom 30      how far the model starts zoomed in, 0 to 85 (the wheel sets it too)
--     /pt sheet shirt show | hide    the shirt slot in sight, or only with Alt held over its place (hide)
--     /pt sheet wide on | off        the picture across the whole space, or behind the model alone (off)
--     /pt sheet fades light | strong thin fades with the picture at full strength (light), or as before
--     /pt sheet floor on | off       a shadow under the model and a glow in the class colour behind it (on)
--     /pt sheet text clean | light | fira | outline | plain     the look of the text (a change takes a /reload)

local ns = PocketTweaks
local M = ns.Module("sheet", "A character window of its own: gear with its enchants, stats, sets and titles")

local plain = ns.plain
local NAME = "PocketTweaksSheet"
local L = { w = 1040, h = 584, head = 50, foot = 44, slot = 40, gap = 54, statw = 254, text = 210, wtext = 180, row = 17 }
local C = {
    bg = { 0, 0, 0, 0.985 }, panel = { 1, 1, 1, 0.035 }, line = { 1, 1, 1, 0.08 },
    dim = { 0.58, 0.6, 0.65 }, words = { 0.79, 0.8, 0.83 }, white = { 0.93, 0.93, 0.95 }, good = { 0.42, 0.86, 0.52 }, bad = { 1, 0.42, 0.42 },
    soft = { 0.78, 0.46, 0.46 }, warn = { 1, 0.78, 0.35 }, empty = { 0.36, 0.36, 0.4 },
}
local LEFT = { 1, 2, 3, 15, 5, 19, 9, 4 }  -- the shirt last, out of sight unless asked for
local RIGHT = { 10, 6, 7, 8, 11, 12, 13, 14 }
local WEAPONS = { 16, 17, 18 }
local SLOT_KEY = { [1] = "HeadSlot", [2] = "NeckSlot", [3] = "ShoulderSlot", [4] = "ShirtSlot", [5] = "ChestSlot",
    [6] = "WaistSlot", [7] = "LegsSlot", [8] = "FeetSlot", [9] = "WristSlot", [10] = "HandsSlot", [11] = "Finger0Slot",
    [12] = "Finger1Slot", [13] = "Trinket0Slot", [14] = "Trinket1Slot", [15] = "BackSlot", [16] = "MainHandSlot",
    [17] = "SecondaryHandSlot", [18] = "RangedSlot", [19] = "TabardSlot" }
local SLOT_WORD = { [1] = "Head", [2] = "Neck", [3] = "Shoulders", [4] = "Shirt", [5] = "Chest", [6] = "Waist",
    [7] = "Legs", [8] = "Feet", [9] = "Wrists", [10] = "Hands", [11] = "Ring", [12] = "Ring", [13] = "Trinket",
    [14] = "Trinket", [15] = "Back", [16] = "Main hand", [17] = "Off hand", [18] = "Ranged", [19] = "Tabard" }
-- Slots where any class can carry an enchant on Forever: the head and legs take an arcanum, the neck a necklace
-- enchant. The ranged slot counts for a hunter only (scopes).
local ENCHANTABLE = { [1] = true, [2] = true, [5] = true, [7] = true, [8] = true, [9] = true, [10] = true, [15] = true,
    [16] = true, [17] = true }
local OFF_HANDS = { INVTYPE_SHIELD = true, INVTYPE_HOLDABLE = true }
local TABS = {
    { "PaperDollFrame", CHARACTER or "Character" }, { "ReputationFrame", REPUTATION or "Reputation" },
    { "SkillsFrame", SKILLS or "Skills" }, { "PVPRankFrame", PVP or "PvP" }, { "TokenFrame", CURRENCY or "Currency" },
    { "StatisticsFrame", STATISTICS or "Statistics" },
}
local ROLES = { "spell", "melee", "ranged", "defence" }
local ROLE_WORD = { spell = "Spell", melee = "Melee", ranged = "Ranged", defence = "Defence" }
local BY_CLASS = { MAGE = "spell", WARLOCK = "spell", PRIEST = "spell", HUNTER = "ranged", WARRIOR = "melee", ROGUE = "melee" }
local PANES = { "stats", "sets", "titles" }
local PANE_WORD = { stats = "Stats", sets = "Sets", titles = "Titles" }
local SCHOOL = { [2] = "Holy", [3] = "Fire", [4] = "Nature", [5] = "Frost", [6] = "Shadow", [7] = "Arcane" }
-- UnitResistance's numbers
local RESIST = { { 6, "Arcane" }, { 2, "Fire" }, { 4, "Frost" }, { 3, "Nature" }, { 5, "Shadow" } }
local SCHOOL_COLOR = { Holy = { 1, 0.9, 0.55 }, Fire = { 1, 0.52, 0.25 }, Nature = { 0.48, 0.9, 0.42 }, Frost = { 0.45, 0.76, 1 },
    Shadow = { 0.72, 0.5, 0.92 }, Arcane = { 0.85, 0.62, 1 } }
local BOSS_HIT = 16                             -- percent of spell hit after which a raid boss is missed no more: 17% of
                                                -- spells miss a creature three levels up with none, less a 1% that
                                                -- always stays
local SHORT = { Arcane = "Arc", Fire = "Fire", Frost = "Frost", Nature = "Nat", Shadow = "Shad", Holy = "Holy" }
-- the schools a class casts in, for the row under Spell damage (any other class: those that differ from the least)
local CASTS = { MAGE = { 7, 3, 5 }, WARLOCK = { 6, 3 }, PRIEST = { 6, 2 }, SHAMAN = { 4, 3, 5 }, DRUID = { 7, 4 }, PALADIN = { 2 } }
local WGAP = 28                                 -- between one weapon's words and the next weapon
local DEFAULTS = { replace = true, scale = 100, backdrop = "talents", zoom = 0.3, shirt = "hide", wide = false, fades = "light", floor = true }
local BACKDROPS = { "talents", "room", "none" }
local BACKDROP_WORD = { talents = "the talent art of your main tree", room = "your class's dressing room", none = "nothing" }
-- How far the picture fades into the window at each side, and how strong it is.
local FADES = { light = { side = 20, top = 36, foot = 60, alpha = 1 }, strong = { side = 44, top = 70, foot = 110, alpha = 0.85 } }
local FADE_LIST = { "light", "strong" }
local VEIL, GLOW = 0.62, 0.32
local SPREAD, SOFT = 60, 100                    -- behind the model alone, the picture reaches this much past the stage and
                                                -- fades over this much at each side
local PAD = 90                                  -- how much wider than its stage the model's frame is, each side
local DOT = "Interface\\AddOns\\PocketTweaks\\Media\\SoftDot.tga"


-- Everything the window holds, so the file keeps few locals of its own.
local S = { slots = {}, rows = {}, tabs = {}, panes = {}, roles = {}, pane = "stats", dirty = true, offset = 0 }

-------------------------------------------------------------------------------
-- Small helpers
-------------------------------------------------------------------------------
local function Pack(ok, ...) if ok then return ... end end
local function Call(fn, ...)
    if type(fn) ~= "function" then return nil end
    return Pack(pcall(fn, ...))
end
local hid = false                           -- a number the game would not show went into the row being made
local function Num(v)
    if type(v) == "number" and plain(v) then return v end
    if v ~= nil and not plain(v) then hid = true end
    return 0
end
local function Hex(c)
    local function b(x) return math.floor(x * 255 + 0.5) end
    return ("|cff%02x%02x%02x"):format(b(c[1]), b(c[2]), b(c[3]))
end
local function Big(n) return (BreakUpLargeNumbers and Call(BreakUpLargeNumbers, n)) or tostring(n) end
local function Pct(n, places) return ("%." .. (places or 2) .. "f%%"):format(Num(n)) end

local function FontPath()
    local E = EllesmereUI
    local p = E and Call(E.GetFontPath, "blizzardSkin")
    return type(p) == "string" and p or STANDARD_TEXT_FONT
end

-- The look of the text. With EllesmereUI loaded each string is set as it sets its own windows' text, in one of these
-- styles; without it, or with "plain", the game's font with no outline. The strings are made once, so a change
-- takes a /reload.
--   clean    its font all through, no outline, a soft shadow
--   light    the same, with the large text (the name and the three figures) in Fira Sans Light
--   fira     as light, with the rest in Fira Sans Medium
--   outline  its font with its outline setting
--   plain    the game's font
local STYLES = { "clean", "light", "fira", "outline", "plain" }
local BIG = 16
local function TextStyle()            -- (Style is the name of the stats rows' own, further down)
    local t = M.db.text
    if t == "ellesmere" then return "outline" end
    for _, s in ipairs(STYLES) do
        if s == t then return s end
    end
    return "clean"
end

-- A font EllesmereUI ships, by its name there; nil where it cannot say (the window's own font then stands in).
local function Shipped(name)
    local E = EllesmereUI
    local p = type(E) == "table" and Call(E.ResolveFontName, name)
    return type(p) == "string" and p ~= "" and p or nil
end

local function Text(parent, size, color, layer)
    local fs = parent:CreateFontString(nil, layer or "OVERLAY")
    local E, style = EllesmereUI, TextStyle()
    local theirs = false
    if style ~= "plain" and type(E) == "table" and type(E.ApplyModuleFont) == "function" then
        local path, flags = nil, ""                 -- "" is no outline: EllesmereUI then gives the string a shadow
        if style == "outline" then
            flags = nil                             -- its own outline setting
        elseif size >= BIG and (style == "light" or style == "fira") then
            path = Shipped("Fira Sans Light")
        elseif style == "fira" then
            path = Shipped("Fira Sans Medium")
        end
        theirs = pcall(E.ApplyModuleFont, fs, path, size, "blizzardSkin", flags)
    end
    if theirs then
        S.font = style
    else
        S.font = "plain"
        fs:SetFont(FontPath(), size, "")
        fs:SetShadowColor(0, 0, 0, 0.9)
        fs:SetShadowOffset(1, -1)
    end
    fs:SetWordWrap(false)
    if color then fs:SetTextColor(color[1], color[2], color[3]) end
    return fs
end

local function Fill(parent, color, layer)
    local t = parent:CreateTexture(nil, layer or "BACKGROUND")
    t:SetColorTexture(color[1], color[2], color[3], color[4] or 1)
    return t
end

-- A one-pixel edge round a frame, coloured again at will.
local EDGES = setmetatable({}, { __mode = "k" })
local function Edge(f, r, g, b, a)
    if not EDGES[f] then
        local e = {}
        for i = 1, 4 do e[i] = f:CreateTexture(nil, "OVERLAY") end
        e[1]:SetPoint("TOPLEFT"); e[1]:SetPoint("TOPRIGHT"); e[1]:SetHeight(1)
        e[2]:SetPoint("BOTTOMLEFT"); e[2]:SetPoint("BOTTOMRIGHT"); e[2]:SetHeight(1)
        e[3]:SetPoint("TOPLEFT"); e[3]:SetPoint("BOTTOMLEFT"); e[3]:SetWidth(1)
        e[4]:SetPoint("TOPRIGHT"); e[4]:SetPoint("BOTTOMRIGHT"); e[4]:SetWidth(1)
        EDGES[f] = e
    end
    for _, t in ipairs(EDGES[f]) do t:SetColorTexture(r, g, b, a or 1) end
end

-- One colour fading from one strength to another: HORIZONTAL from left to right, VERTICAL from the bottom up.
local function Fade(t, dir, c, a1, a2)
    t:SetColorTexture(c[1], c[2], c[3], (a1 + a2) / 2)
    if CreateColor and t.SetGradient then
        t:SetColorTexture(1, 1, 1, 1)
        if not pcall(t.SetGradient, t, dir, CreateColor(c[1], c[2], c[3], a1), CreateColor(c[1], c[2], c[3], a2)) then
            t:SetColorTexture(c[1], c[2], c[3], (a1 + a2) / 2)
        end
    end
end

local function Leave() if GameTooltip then GameTooltip:Hide() end end

local function Class()
    local _, c = Call(UnitClass, "player")
    return (type(c) == "string" and plain(c)) and c or nil
end

local function Accent()
    local c, col = Class(), nil
    if c and C_ClassColor then col = Call(C_ClassColor.GetClassColor, c) end
    col = col or (c and RAID_CLASS_COLORS and RAID_CLASS_COLORS[c])
    if type(col) == "table" and type(col.r) == "number" then return { col.r, col.g, col.b } end
    return { 0.5, 0.83, 1 }
end

local function Me()
    local guid = Call(UnitGUID, "player")
    local key = (type(guid) == "string" and plain(guid)) and guid or "?"
    if type(M.db.chars) ~= "table" then M.db.chars = {} end
    M.db.chars[key] = M.db.chars[key] or {}
    return M.db.chars[key]
end

-------------------------------------------------------------------------------
-- What is worn
-------------------------------------------------------------------------------
local function Link(id)
    local l = Call(GetInventoryItemLink, "player", id)
    return (type(l) == "string" and plain(l)) and l or nil
end

local function QColor(q)
    if C_Item and C_Item.GetItemQualityColor then
        local r, g, b = Call(C_Item.GetItemQualityColor, q)
        if type(r) == "number" then return r, g, b end
    end
    local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if c then return c.r, c.g, c.b end
    return 1, 1, 1
end

local function Quality(id, link)
    local q = Call(GetInventoryItemQuality, "player", id)
    if type(q) ~= "number" and link and C_Item then q = Call(C_Item.GetItemQualityByID, link) end
    return (type(q) == "number" and plain(q)) and q or 1
end

local function ItemName(link)
    local name = C_Item and Call(C_Item.GetItemInfo, link)
    if type(name) ~= "string" or not plain(name) then name = link:match("|h%[(.-)%]|h") end
    return name or "?"
end

local function ItemLevel(link)
    local n = Call((C_Item and C_Item.GetDetailedItemLevelInfo) or GetDetailedItemLevelInfo, link)
    return (type(n) == "number" and plain(n)) and n or nil
end

local function Kind(link)
    local _, _, _, loc = Call(C_Item and C_Item.GetItemInfoInstant, link)
    return type(loc) == "string" and loc or nil
end

-- What the slot's enchant line says, its colour, and the Enchant check's row for it where it has one.
local function Bare(words) return type(words) == "string" and (words:gsub("^Enchanted:%s*", "")) or nil end

-- The words of the enchant on a worn piece, from the game's own tooltip for it ("+16 Spell Power").
local ENCHANT_LINE = (Enum and Enum.TooltipDataLineType and Enum.TooltipDataLineType.ItemEnchantmentPermanent) or 15
local function EnchantWords(id)
    local T = C_TooltipInfo
    if not (T and T.GetInventoryItem) then return nil end
    local data = Call(T.GetInventoryItem, "player", id)
    if type(data) ~= "table" or type(data.lines) ~= "table" then return nil end
    for _, line in ipairs(data.lines) do
        local text = type(line) == "table" and line.type == ENCHANT_LINE and line.leftText
        if type(text) == "string" and plain(text) then
            text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|A.-|a", ""):gsub("^%s+", ""):gsub("%s+$", "")
            if text ~= "" then return text end
        end
    end
end

-- (a missing one is red at 60 and grey before it, there being little to put on gear that lasts a few levels.)
local function EnchantLine(id, link, picks)
    local row = picks and picks[id]
    if row then
        if row.state == "missing" then return row.pick and ("Missing enchant: " .. row.pick) or "Missing enchant", C.bad, row end
        if row.state == "other" then return (Bare(row.text) or "An enchant") .. " (not your pick)", C.warn, row end
        return Bare(row.text) or row.has or "Enchanted", C.good, row
    end
    if (tonumber(link:match("item:%d+:(%d*)")) or 0) > 0 then
        return Bare((ns.EnchantWords and ns.EnchantWords(id)) or EnchantWords(id)) or "Enchanted", C.good
    end
    local can = ENCHANTABLE[id] or (id == 18 and Class() == "HUNTER")
    if can and id == 17 and not OFF_HANDS[Kind(link) or ""] then can = false end
    if can then return "Missing enchant", Num(Call(UnitLevel, "player")) >= 60 and C.bad or C.dim end
end

-- A two-handed weapon in the main hand and nothing in the off hand.
local function TwoHander()
    local main = Link(16)
    return main and not Link(17) and Kind(main) == "INVTYPE_2HWEAPON" or false
end

-- A name's colour on black: the darker qualities (rare, epic) a quarter of the way to white.
local function Readable(r, g, b)
    if 0.3 * r + 0.59 * g + 0.11 * b >= 0.5 then return r, g, b end
    return r + (1 - r) * 0.25, g + (1 - g) * 0.25, b + (1 - b) * 0.25
end

local function Durability(id)
    local cur, most = Call(GetInventoryItemDurability, id)
    if type(cur) == "number" and type(most) == "number" and plain(cur) and most > 0 then return cur / most end
end

-- What the worn gear has left, for the top of the window. The lowest piece is the figure, as a repair is wanted by
-- the first piece to wear out; the tooltip has all of it together and each piece under 100%, lowest first.
local function WornDown()
    local low, cur, most, hurt = nil, 0, 0, {}
    for id = 1, 19 do
        local c, m = Call(GetInventoryItemDurability, id)
        if type(c) == "number" and type(m) == "number" and plain(c) and plain(m) and m > 0 then
            cur, most = cur + c, most + m
            local d = c / m
            if not low or d < low then low = d end
            if d < 1 then hurt[#hurt + 1] = { id = id, d = d } end
        end
    end
    table.sort(hurt, function(a, b) return a.d < b.d end)
    return low, most > 0 and cur / most or nil, hurt
end

-- what the worn gear would cost to repair, where the game's tooltip data gives it (repairCost, as retail's has it: a
-- check on Forever); nil where it gives nothing
local function RepairCost()
    local get = C_TooltipInfo and C_TooltipInfo.GetInventoryItem
    if not get then return nil end
    local sum, any = 0, false
    for id = 1, 19 do
        local ok, data = pcall(get, "player", id)
        local cost = ok and type(data) == "table" and data.repairCost
        if type(cost) == "number" and plain(cost) and cost > 0 then sum, any = sum + cost, true end
    end
    return any and sum or nil
end

local function Coins(c)
    local money = (C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString) or GetCoinTextureString
    if money then
        local ok, s = pcall(money, c)
        if ok and type(s) == "string" then return s end
    end
    local g, s, k = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
    return (g > 0 and g .. "g " or "") .. ((g > 0 or s > 0) and s .. "s " or "") .. k .. "c"
end

-------------------------------------------------------------------------------
-- The stats
-------------------------------------------------------------------------------
-- The item sets worn: { { name, worn, of, bonuses = { { n, text, on } } } }, the most pieces first. Read off
-- each worn piece's own tooltip, where the game writes "Sorcerer's Regalia (6/8)" and then a line a bonus: "Set: ..."
-- for one in force, "(8) Set: ..." for one that needs more pieces.
local function WornSets()
    local T = C_TooltipInfo
    local out, seen = {}, {}
    if not (T and T.GetInventoryItem) then return out end
    for id = 1, 18 do
        local data = Link(id) and Call(T.GetInventoryItem, "player", id)
        local lines = type(data) == "table" and data.lines
        local set
        for _, line in ipairs(type(lines) == "table" and lines or {}) do
            local text = type(line) == "table" and line.leftText
            if type(text) == "string" and plain(text) then
                if not set then
                    local name, worn, of = text:match("^(.-) %((%d+)/(%d+)%)$")
                    if name and name ~= "" then
                        if seen[name] then break end
                        -- just after a reload the game can count only the pieces it has loaded
                        if type(M.db.setOf) ~= "table" then M.db.setOf = {} end
                        M.db.setOf[name] = math.max(tonumber(of), Num(M.db.setOf[name]))
                        set = { name = name, worn = tonumber(worn), of = M.db.setOf[name], bonuses = {} }
                        seen[name] = true
                        out[#out + 1] = set
                    end
                else
                    local n, words = text:match("^%((%d+)%) Set: (.+)$")
                    if n then
                        set.bonuses[#set.bonuses + 1] = { n = tonumber(n), text = words, on = set.worn >= tonumber(n) }
                    else
                        words = text:match("^Set: (.+)$")
                        if words then set.bonuses[#set.bonuses + 1] = { text = words, on = true } end
                    end
                end
            end
        end
    end
    table.sort(out, function(a, b) if a.worn ~= b.worn then return a.worn > b.worn end return a.name < b.name end)
    return out
end

local function Speed()
    local _, run = Call(GetUnitSpeed, "player")
    return Num(run) / (BASE_MOVEMENT_SPEED or 7) * 100
end

local function SpellPower()
    local lo, hi, by = nil, 0, {}
    for school = 2, 7 do
        local v = Num(Call(GetSpellBonusDamage, school))
        by[school] = v
        lo = lo and math.min(lo, v) or v
        hi = math.max(hi, v)
    end
    return lo or 0, hi, by
end

local function SpellCrit()
    local best = Num(Call(GetSpellCritChance))
    for school = 2, 7 do best = math.max(best, Num(Call(GetSpellCritChance, school))) end
    return best
end

local function Rating(cr) return Num(Call(GetCombatRatingBonus, cr)) end

local function Total(fn, ...)
    local base, pos, neg = Call(fn, ...)
    return Num(base) + Num(pos) + Num(neg)
end

local function Role()
    local mine = Me().role
    if ROLE_WORD[mine] then return mine end
    local c = Class()
    if BY_CLASS[c] then return BY_CLASS[c] end
    local _, str = Call(UnitStat, "player", 1)
    local _, agi = Call(UnitStat, "player", 2)
    local _, int = Call(UnitStat, "player", 4)
    return Num(int) > math.max(Num(str), Num(agi)) and "spell" or "melee"
end

-- The rows of the Stats pane: { kind = "head" | "stat" | "roles" | "resist", label, value, color, tip }
local function StatItems()
    local list = {}
    local function head(t) list[#list + 1] = { kind = "head", label = t } end
    -- a row made from a number the game hid shows a dash: a 0 there would read as a fact
    local function stat(label, value, color, tip)
        if hid then value, color, tip, hid = "-", C.dim, nil, false end
        list[#list + 1] = { kind = "stat", label = label, value = value, color = color, tip = tip }
    end
    hid = false
    head("General")
    stat("Health", Big(Num(Call(UnitHealthMax, "player"))))
    local pt, token = Call(UnitPowerType, "player")
    stat((type(token) == "string" and _G[token]) or "Power", Big(Num(Call(UnitPowerMax, "player", pt))))
    stat("Movement speed", ("%d%%"):format(Speed() + 0.5))
    head("Attributes")
    for i, word in ipairs({ "Strength", "Agility", "Stamina", "Intellect", "Spirit" }) do
        local base, eff, pos, neg = Call(UnitStat, "player", i)
        pos, neg = Num(pos), Num(neg)
        stat(word, Num(eff), (neg < 0 and C.bad) or (pos > 0 and C.good) or nil,
            { ("%s %d"):format(word, Num(eff)), ("%d from you, %+d from gear and buffs"):format(Num(base), pos + neg) })
    end
    list[#list + 1] = { kind = "roles" }
    local role = Role()
    if role == "spell" then
        local lo, hi, by = SpellPower()
        local tip = { ("Spell damage %d"):format(lo), "The least of the six schools, as the game counts it." }
        for school = 2, 7 do tip[#tip + 1] = ("%s: %d"):format(SCHOOL[school], by[school]) end
        stat("Spell damage", lo, nil, tip)
        -- school by school, those the class casts in (for another class, those above the least), a row each
        local schools = CASTS[Class() or ""]
        if not schools then
            schools = {}
            for school = 2, 7 do if by[school] > lo then schools[#schools + 1] = school end end
        end
        if hi > lo then
            for _, school in ipairs(schools) do
                stat(SCHOOL[school], by[school], nil, tip)
                list[#list].tint = SCHOOL_COLOR[SCHOOL[school]]
            end
        end
        stat("Healing", Num(Call(GetSpellBonusHealing)))
        -- and what a raid boss asks for, at the level cap
        local hit = Rating(CR_HIT_SPELL or 8) + Num(Call(GetSpellHitModifier))
        if Num(Call(UnitLevel, "player")) >= 60 then
            local short = BOSS_HIT - hit
            stat("Hit", Pct(hit) .. Hex(C.dim) .. (" / %d%%|r"):format(BOSS_HIT), short <= 0 and C.good or nil,
                { ("Spell hit %s"):format(Pct(hit)),
                  ("A raid boss is three levels above you: with no hit %d%% of your spells miss it, and %d%% of hit brings that to the 1%% that always stays."):format(BOSS_HIT + 1, BOSS_HIT),
                  short > 0 and ("You are %s short: about %s of your spells miss a boss."):format(Pct(short), Pct(short + 1))
                      or "You are at the cap: more hit does nothing against a boss." })
        else
            stat("Hit", Pct(hit))
        end
        stat("Crit", Pct(SpellCrit()))
        stat("Haste", Pct(Call(UnitSpellHaste, "player"), 1))
        stat("Penetration", Num(Call(GetSpellPenetration)))
        local base, combat = Call(GetManaRegen)
        if Num(Call(UnitPowerMax, "player", 0)) > 0 then
            -- both figures, each per five seconds
            stat("Mana regen", ("%d casting \194\183 %d not"):format(math.floor(Num(combat) * 5), math.floor(Num(base) * 5)), nil,
                { "Mana regeneration, per 5 seconds", ("%d while you cast, and for five seconds after each spell"):format(math.floor(Num(combat) * 5)),
                  ("%d once you have not cast for five seconds"):format(math.floor(Num(base) * 5)) })
        end
    elseif role == "melee" then
        local lo, hi = Call(UnitDamage, "player")
        local speed = Call(UnitAttackSpeed, "player")
        stat("Damage", ("%d - %d"):format(Num(lo), Num(hi)))
        stat("Speed", ("%.2f"):format(Num(speed)))
        stat("Attack power", Total(UnitAttackPower, "player"))
        stat("Hit", Pct(Rating(CR_HIT_MELEE or 6) + Num(Call(GetHitModifier))))
        stat("Crit", Pct(Call(GetCritChance)))
        stat("Haste", Pct(Call(GetMeleeHaste), 1))
        stat("Expertise", Num(Call(GetExpertise)))
    elseif role == "ranged" then
        local speed, lo, hi = Call(UnitRangedDamage, "player")
        stat("Damage", ("%d - %d"):format(Num(lo), Num(hi)))
        stat("Speed", ("%.2f"):format(Num(speed)))
        stat("Attack power", Total(UnitRangedAttackPower, "player"))
        stat("Hit", Pct(Rating(CR_HIT_RANGED or 7) + Num(Call(GetRangedHitModifier))))
        stat("Crit", Pct(Call(GetRangedCritChance)))
        local base, ammo = Call(GetRangedHaste)
        stat("Haste", Pct(Num(base) + Num(ammo), 1))
    else
        local _, armour = Call(UnitArmor, "player")
        local base, mod = Call(UnitDefense, "player")
        stat("Armour", Big(Num(armour)))
        stat("Defence", Num(base) + Num(mod))
        stat("Dodge", Pct(Call(GetDodgeChance)))
        stat("Parry", Pct(Call(GetParryChance)))
        if C_PaperDollInfo and Call(C_PaperDollInfo.OffhandHasShield) then stat("Block", Pct(Call(GetBlockChance))) end
    end
    head("Resistances")                          -- under a heading, each by its school's name
    list[#list + 1] = { kind = "resist" }
    return list
end

-------------------------------------------------------------------------------
-- Sets and titles
-------------------------------------------------------------------------------
local Pass                                       -- below: hands over to the game's window

local function UseSet(id)
    if InCombatLockdown() then ns.say("sheet: gear sets change out of a fight.") return end
    Call(C_EquipmentSet and C_EquipmentSet.UseEquipmentSet, id)
end

-- Saving and making sets, where another add-on offers it (ns.SaveGearSet, ns.NewGearSet). A save asks first, since
-- it writes over the set.
local SAVE_POPUP, NEW_POPUP = "POCKETTWEAKS_SHEET_SAVESET", "POCKETTWEAKS_SHEET_NEWSET"

local function Saved(ok, word, name, made)
    if ok then
        ns.say(("sheet: %s %s from what you have on%s."):format(made and "made the gear set" or "saved", name, word and (", " .. word) or ""))
    else
        ns.say(("sheet: %s not %s: %s."):format(name, made and "made" or "saved", word or "the game would not"))
    end
    S.dirty = true
    if ns.SheetDraw then ns.SheetDraw() end
end

local function SaveSet(id, name)
    if not ns.SaveGearSet then return end
    local ok, word = Pack(pcall(ns.SaveGearSet, id))
    Saved(ok, word, name)
end

local function NewSet(name)
    if not ns.NewGearSet then return end
    name = type(name) == "string" and name:gsub("^%s+", ""):gsub("%s+$", "") or nil
    local ok, word = Pack(pcall(ns.NewGearSet, name))
    Saved(ok, word, (type(name) == "string" and name ~= "") and name or "the new set", true)
end

local function Box(dialog) return (dialog.GetEditBox and dialog:GetEditBox()) or dialog.editBox or dialog.EditBox end

local function Popups()
    if type(StaticPopupDialogs) ~= "table" then return false end
    StaticPopupDialogs[SAVE_POPUP] = StaticPopupDialogs[SAVE_POPUP] or {
        text = "Save what you have on into your %s set?", button1 = YES or "Yes", button2 = NO or "No",
        OnAccept = function(_, data) if data then SaveSet(data.id, data.name) end end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
    StaticPopupDialogs[NEW_POPUP] = StaticPopupDialogs[NEW_POPUP] or {
        text = "A name for a new gear set of what you have on:", button1 = ACCEPT or "Make it", button2 = CANCEL or "Cancel",
        hasEditBox = true, maxLetters = 16,
        OnShow = function(self) local b = Box(self); if b then b:SetText(""); b:SetFocus() end end,
        OnAccept = function(self) local b = Box(self); NewSet(b and b:GetText()) end,
        EditBoxOnEnterPressed = function(self) local p = self:GetParent(); NewSet(self:GetText()); if p then p:Hide() end end,
        EditBoxOnEscapePressed = function(self) local p = self:GetParent(); if p then p:Hide() end end,
        timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
    }
    return true
end

local function AskSave(id, name)
    if InCombatLockdown() then ns.say("sheet: gear sets are saved out of a fight.") return end
    if Popups() and StaticPopup_Show then StaticPopup_Show(SAVE_POPUP, name, nil, { id = id, name = name }) else SaveSet(id, name) end
end

local function AskNew()
    if InCombatLockdown() then ns.say("sheet: gear sets are made out of a fight.") return end
    if Popups() and StaticPopup_Show then StaticPopup_Show(NEW_POPUP) end
end

local function SetItems()
    local list = {}
    local ids = C_EquipmentSet and Call(C_EquipmentSet.GetEquipmentSetIDs) or {}
    for _, id in ipairs(type(ids) == "table" and ids or {}) do
        local name, icon, _, worn, _, _, _, lost = Call(C_EquipmentSet.GetEquipmentSetInfo, id)
        if type(name) == "string" then
            local value, color = "", nil
            if worn then value, color = "worn", C.good
            elseif Num(lost) > 0 then value, color = ("%d missing"):format(Num(lost)), C.bad end
            list[#list + 1] = { kind = "entry", label = name, icon = icon, value = value, color = color,
                click = function() UseSet(id) end, tip = { name, "A click puts this set on." },
                save = { click = function() AskSave(id, name) end,
                         tip = { "Save " .. name, "Puts what you have on now into this set, after asking." } } }
        end
    end
    if #list == 0 then list[1] = { kind = "note", label = "No gear sets yet." } end
    list[#list + 1] = { kind = "button", label = "New set from what I have on", click = AskNew,
                        tip = { "New gear set", "Makes a gear set of what you have on now, under a name you give it." } }
    list[#list + 1] = { kind = "button", label = "Make or change sets in the game's window", click = function() Pass("PaperDollFrame", 2) end }
    return list
end

local function TitleItems()
    local cur = Num(Call(GetCurrentTitle))
    local list = { { kind = "entry", label = "No title", value = cur <= 0 and "in use" or "", color = C.good,
        click = function() Call(SetCurrentTitle, -1) end } }
    for i = 1, Num(Call(GetNumTitles)) do
        if Call(IsTitleKnown, i) then
            local name = Call(GetTitleName, i)
            if type(name) == "string" then
                name = name:gsub("^%s+", ""):gsub("%s+$", "")
                list[#list + 1] = { kind = "entry", label = name, value = i == cur and "in use" or "", color = C.good,
                    click = function() Call(SetCurrentTitle, i) end }
            end
        end
    end
    return list
end

-------------------------------------------------------------------------------
-- The right-hand panel's rows
-------------------------------------------------------------------------------
local function RowTip(self)
    local tip = self.item and self.item.tip
    if not (tip and GameTooltip) then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText(tip[1], 1, 1, 1)
    for i = 2, #tip do GameTooltip:AddLine(tip[i], C.dim[1], C.dim[2], C.dim[3], true) end
    GameTooltip:Show()
end

local function RowClick(self)
    local click = self.item and self.item.click
    if click then click(); S.dirty = true; if ns.SheetDraw then ns.SheetDraw() end end
end

local function Row(i)
    if S.rows[i] then return S.rows[i] end
    local r = CreateFrame("Button", nil, S.panel)
    r.label = Text(r, 12, C.dim)
    r.value = Text(r, 12, C.white)
    r.value:SetPoint("RIGHT", r, "RIGHT", 0, 0)
    r.value:SetJustifyH("RIGHT")
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(18, 18)
    r.icon:SetPoint("LEFT", r, "LEFT", 0, 0)
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.line = r:CreateTexture(nil, "ARTWORK")
    r.line:SetHeight(1)
    r.line:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 0, 2)
    r.line:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", 0, 2)
    r.hl = r:CreateTexture(nil, "HIGHLIGHT")
    r.hl:SetAllPoints()
    r.hl:SetColorTexture(1, 1, 1, 0.05)
    r:SetScript("OnEnter", RowTip)
    r:SetScript("OnLeave", Leave)
    r:SetScript("OnClick", RowClick)
    -- a small Save at the right of a gear set's row
    local b = CreateFrame("Button", nil, r)
    b:SetSize(44, 18)
    b:SetPoint("RIGHT", r, "RIGHT", 0, 0)
    b.text = Text(b, 11, C.white)
    b.text:SetPoint("CENTER", b, "CENTER", 0, 0)
    b.text:SetText("Save")
    b.bg = Fill(b, { 1, 1, 1, 0.06 }, "BACKGROUND")
    b.bg:SetAllPoints()
    b.hl = b:CreateTexture(nil, "HIGHLIGHT")
    b.hl:SetAllPoints()
    b.hl:SetColorTexture(1, 1, 1, 0.12)
    b:SetScript("OnClick", function() local sv = r.item and r.item.save; if sv and sv.click then sv.click() end end)
    b:SetScript("OnEnter", function(self)
        local sv = r.item and r.item.save
        if not (sv and sv.tip and GameTooltip) then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(sv.tip[1], 1, 1, 1)
        for k = 2, #sv.tip do GameTooltip:AddLine(sv.tip[k], C.dim[1], C.dim[2], C.dim[3], true) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", Leave)
    b:Hide()
    r.save = b
    S.rows[i] = r
    return r
end

local function Style(r, item, accent)
    r.item = item
    r.icon:Hide()
    r.line:Hide()
    r.value:ClearAllPoints()
    if item.save then
        r.save.text:SetTextColor(accent[1], accent[2], accent[3])
        r.save:Show()
        r.value:SetPoint("RIGHT", r.save, "LEFT", -8, 0)
    else
        r.save:Hide()
        r.value:SetPoint("RIGHT", r, "RIGHT", 0, 0)
    end
    r.label:ClearAllPoints()
    r.label:SetPoint("LEFT", r, "LEFT", 0, 0)
    r.label:SetJustifyH("LEFT")
    r.label:SetText(item.label or "")
    r.value:SetText(item.value ~= nil and tostring(item.value) or "")
    local vc = item.color or C.white
    r.value:SetTextColor(vc[1], vc[2], vc[3])
    if item.kind == "head" then
        r.label:SetText((item.label or ""):upper())
        r.label:SetTextColor(accent[1], accent[2], accent[3])
        r.line:SetColorTexture(accent[1], accent[2], accent[3], 0.3)
        r.line:Show()
        return 24
    elseif item.kind == "entry" then
        r.label:SetTextColor(C.white[1], C.white[2], C.white[3])
        if item.icon then
            r.icon:SetTexture(item.icon)
            r.icon:Show()
            r.label:ClearAllPoints()
            r.label:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
        end
        return 24
    elseif item.kind == "button" then
        r.label:ClearAllPoints()
        r.label:SetPoint("CENTER", r, "CENTER", 0, 0)
        r.label:SetJustifyH("CENTER")
        r.label:SetTextColor(accent[1], accent[2], accent[3])
        return 28
    end
    local lc = item.tint or C.words
    r.label:SetTextColor(lc[1], lc[2], lc[3])
    return L.row
end

-- The Spell, Melee, Ranged, Defence switch and the row of resistances live in the list's flow as frames of their own.
local function Bar(kind, y)
    local bar = kind == "roles" and S.roleBar or S.resistBar
    bar:ClearAllPoints()
    bar:SetPoint("TOPLEFT", S.panel, "TOPLEFT", 10, y)
    bar:SetPoint("TOPRIGHT", S.panel, "TOPRIGHT", -10, y)
    bar:Show()
    return kind == "roles" and 30 or 30
end

local function Lay(list, accent)
    local y, used = -40, 0
    local room = (S.panel:GetHeight() or (L.h - L.head - L.foot - 8)) - 40
    S.roleBar:Hide(); S.resistBar:Hide()
    S.offset = math.max(0, math.min(S.offset, #list - 1))
    for i = S.offset + 1, #list do
        local item = list[i]
        local h
        if item.kind == "roles" or item.kind == "resist" then
            h = Bar(item.kind, y)
        else
            used = used + 1
            local r = Row(used)
            h = Style(r, item, accent)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", S.panel, "TOPLEFT", 10, y)
            r:SetPoint("TOPRIGHT", S.panel, "TOPRIGHT", -10, y)
            r:SetHeight(h)
            r:Show()
        end
        y = y - h
        if -y > room + 40 then break end
    end
    for i = used + 1, #S.rows do S.rows[i]:Hide(); S.rows[i].item = false end
    S.shown = list
end

-------------------------------------------------------------------------------
-- Drawing
-------------------------------------------------------------------------------
-- The cooldown on a worn piece, a trinket's above all, as the game's own slots show it.
local function SetCool(cd, start, dur, enable)
    if not cd then return end
    if CooldownFrame_Set then Call(CooldownFrame_Set, cd, start, dur, enable)
    elseif type(start) == "number" and plain(start) and start > 0 then Call(cd.SetCooldown, cd, start, dur) end
end

local function Cool(b)
    if not b.cd then return end
    if Link(b.id) then SetCool(b.cd, Call(GetInventoryItemCooldown, "player", b.id))
    else SetCool(b.cd, 0, 0, 0) end
end

local function DrawSlot(b, picks)
    local id, link = b.id, Link(b.id)
    b.want = false
    b.wear:SetText("")
    b.wearBack:Hide()
    if id == 17 then                             -- no place for an off hand while a two-hander is held
        local on = not TwoHander()
        b:SetShown(on); b.name:SetShown(on); b.info:SetShown(on)
    end
    if not link then
        local _, tex = Call(GetInventorySlotInfo, SLOT_KEY[id])
        b.icon:SetTexture(tex)
        b.icon:SetDesaturated(true)
        b.icon:SetAlpha(0.35)
        Edge(b, 0.2, 0.2, 0.23)
        b.name:SetText(SLOT_WORD[id])
        b.name:SetTextColor(C.empty[1], C.empty[2], C.empty[3])
        b.info:SetText("")
        Cool(b)
        return
    end
    Cool(b)
    b.icon:SetTexture(Call(GetInventoryItemTexture, "player", id))
    b.icon:SetDesaturated(false)
    b.icon:SetAlpha(1)
    local r, g, bl = QColor(Quality(id, link))
    Edge(b, r, g, bl, 0.9)
    b.name:SetText(ItemName(link))
    b.name:SetTextColor(Readable(r, g, bl))
    local parts = {}
    local lvl = id ~= 4 and id ~= 19 and ItemLevel(link)
    if lvl then parts[#parts + 1] = Hex(C.dim) .. lvl .. "|r" end
    local words, color, row = EnchantLine(id, link, picks)
    if words then parts[#parts + 1] = Hex(color) .. words .. "|r" end
    if row and row.state ~= "fine" then b.want = row end
    local d = Durability(id)
    if d and d < 0.5 then                        -- on the icon; the line of words had no room for it
        local c = d < 0.25 and C.bad or C.warn
        b.wear:SetText(math.floor(d * 100 + 0.5) .. "%")
        b.wear:SetTextColor(c[1], c[2], c[3])
        b.wearBack:Show()
    end
    b.info:SetText(table.concat(parts, Hex(C.dim) .. "  \194\183  |r"))
end

-- The name (the first name alone, or with the surname UnitName gives second on Forever, as you choose) and the title in
-- use, on the side the game puts it: UnitPVPName holds both, so whichever comes first there comes first here. Failing
-- that, a title that starts in lower case or with a comma ("the Enchanter", ", Hand of A'dal") goes after the name.
local function FullName()
    local first, surname = Call(UnitName, "player")
    first = (type(first) == "string" and plain(first)) and first or ""
    local name = first
    if M.db.name == "full" and first ~= "" and type(surname) == "string" and plain(surname) and surname ~= "" then
        name = first .. " " .. surname
    end
    local id = Num(Call(GetCurrentTitle))
    local title = id > 0 and Call(GetTitleName, id)
    if not (type(title) == "string" and plain(title)) then return name end
    title = title:gsub("^%s+", ""):gsub("%s+$", "")
    if title == "" then return name end
    local after
    local pvp = Call(UnitPVPName, "player")
    if first ~= "" and type(pvp) == "string" and plain(pvp) then
        local at, tat = pvp:find(first, 1, true), pvp:find(title, 1, true)
        if at and tat then after = tat > at end
    end
    if after == nil then after = title:find("^[%l,]") ~= nil end
    if not after then return title .. " " .. name end
    return name .. (title:find("^,") and "" or " ") .. title
end

local function DrawHead(accent)
    S.title:SetText(FullName())
    S.title:SetTextColor(accent[1], accent[2], accent[3])
    local race = Call(UnitRace, "player")
    local className = Call(UnitClass, "player")
    local sub = ("Level %d %s %s"):format(Num(Call(UnitLevel, "player")), type(race) == "string" and race or "",
        type(className) == "string" and className or "")
    local guild = Call(GetGuildInfo, "player")
    if type(guild) == "string" and plain(guild) and guild ~= "" then sub = sub .. "   <" .. guild .. ">" end
    S.sub:SetText(sub)
    local all, worn = Call(GetAverageItemLevel)
    S.ilvl:SetText(("%.1f"):format(Num(worn) > 0 and Num(worn) or Num(all)))
    S.ilvl:SetTextColor(accent[1], accent[2], accent[3])
    S.ilvlTip = { "Item level", ("%.1f worn, %.1f the best you hold"):format(Num(worn), Num(all)) }
    -- the item set worn, to the left of the durability: the pieces of the one with most, its name under them
    local sets = WornSets()
    S.sets = sets
    if sets[1] then
        S.set:SetText(sets[1].worn .. "/" .. sets[1].of)
        S.set:SetTextColor(accent[1], accent[2], accent[3])
        S.setWord:SetText(sets[1].name .. (#sets > 1 and ("  +" .. (#sets - 1)) or ""))
        S.set:Show(); S.setWord:Show(); S.setHover:Show()
    else
        S.set:Hide(); S.setWord:Hide(); S.setHover:Hide()
    end
    -- durability beside it, the lowest piece's, amber under half and red under a quarter as on the pieces
    local low, whole, hurt = WornDown()
    S.durHurt, S.durWhole = hurt, whole
    if not low then
        S.dur:SetText("")
        S.durWord:Hide()
        return
    end
    local color = (low < 0.25 and C.bad) or (low < 0.5 and C.warn) or accent
    S.dur:SetText(math.floor(low * 100 + 0.5) .. "%")
    S.dur:SetTextColor(color[1], color[2], color[3])
    S.durWord:Show()
end

-- the set figure's tooltip: each set worn, and its bonuses, those in force in green
local function SetTip(owner)
    local sets = S.sets
    if not (GameTooltip and sets and sets[1]) then return end
    GameTooltip:SetOwner(owner, "ANCHOR_BOTTOMLEFT")
    for i, set in ipairs(sets) do
        if i == 1 then GameTooltip:SetText(("%s (%d/%d)"):format(set.name, set.worn, set.of), 1, 1, 1)
        else GameTooltip:AddLine(" "); GameTooltip:AddLine(("%s (%d/%d)"):format(set.name, set.worn, set.of), 1, 1, 1) end
        for _, bonus in ipairs(set.bonuses) do
            local c = bonus.on and C.good or C.dim
            GameTooltip:AddLine((bonus.n and ("(" .. bonus.n .. ") ") or "") .. bonus.text, c[1], c[2], c[3], true)
        end
        if #set.bonuses == 0 then GameTooltip:AddLine("No bonus listed", C.dim[1], C.dim[2], C.dim[3]) end
    end
    GameTooltip:Show()
end

-- the durability figure's tooltip: all of it together, each worn-down piece and the cost of a repair where known
local function DurabilityTip(owner)
    if not (GameTooltip and S.durWhole) then return end
    GameTooltip:SetOwner(owner, "ANCHOR_BOTTOMLEFT")
    GameTooltip:SetText("Durability", 1, 1, 1)
    GameTooltip:AddLine(("%d%% for all your gear together, the figure is the lowest piece"):format(math.floor(S.durWhole * 100 + 0.5)),
        C.dim[1], C.dim[2], C.dim[3], true)
    local hurt = S.durHurt or {}
    for i = 1, math.min(#hurt, 10) do
        local h = hurt[i]
        local color = (h.d < 0.25 and C.bad) or (h.d < 0.5 and C.warn) or C.white
        local link = Link(h.id)
        GameTooltip:AddDoubleLine(link and ItemName(link) or SLOT_WORD[h.id] or "", math.floor(h.d * 100 + 0.5) .. "%",
            C.white[1], C.white[2], C.white[3], color[1], color[2], color[3])
    end
    if #hurt == 0 then GameTooltip:AddLine("Nothing worn down", C.good[1], C.good[2], C.good[3]) end
    local cost = RepairCost()
    if cost then GameTooltip:AddDoubleLine("Repair", Coins(cost), C.dim[1], C.dim[2], C.dim[3], 1, 1, 1) end
    GameTooltip:Show()
end

local function DrawPane(accent)
    for key, t in pairs(S.panes) do t:SetOn(key == S.pane, accent) end
    local list
    if S.pane == "sets" then list = SetItems()
    elseif S.pane == "titles" then list = TitleItems()
    else list = StatItems() end
    local role = Role()
    for key, t in pairs(S.roles) do t:SetOn(key == role, accent) end
    for i, cell in ipairs(S.resistCells) do
        local _, total = Call(UnitResistance, "player", RESIST[i][1])
        cell.n:SetText(Num(total))
    end
    Lay(list, accent)
end

-- The stage behind the model. A texture from the game's atlas list, or nil where this client has no such picture.
local function Atlas(name)
    local info = C_Texture and Call(C_Texture.GetAtlasInfo, name)
    if type(info) == "table" and info.file and type(info.width) == "number" and info.width > 0 and Num(info.height) > 0 then return info end
end

-- Which of the class's three trees has the most points in the talent set in use, as Forever's own talent window
-- counts them (Camelot\ClassTalents\Blizzard_ClassTalentsFrame.lua: the groups of the tree and the currency spent in
-- each), and how many trees there are.
local function Tree()
    local CT, T = C_ClassTalents, C_Traits
    if not (CT and T) then return nil end
    local cfg = Call(CT.GetActiveConfigID)
    local info = cfg and Call(T.GetConfigInfo, cfg)
    local tree = type(info) == "table" and type(info.treeIDs) == "table" and info.treeIDs[1]
    local shown = tree and Call(T.GetGroupDisplayInfoByTreeID, tree)
    if type(shown) ~= "table" or #shown == 0 then return nil end
    local ids, spent = {}, {}
    for i, d in ipairs(shown) do ids[i] = d.groupID end
    for _, g in ipairs(Call(T.GetGroupCurrencyInfo, cfg, ids) or {}) do
        local c = type(g) == "table" and type(g.currencyInfos) == "table" and g.currencyInfos[1]
        if c then spent[g.traitNodeGroupID] = Num(c.spent) end
    end
    local best, most = nil, 0
    for i, d in ipairs(shown) do
        if (spent[d.groupID] or 0) > most then best, most = i, spent[d.groupID] end
    end
    return best, #shown
end
ns.MainTree = Tree

-- Where the picture, its fades, the veils and the floor go, by the options.
local function Layout()
    if not S.art then return end
    local win, f = S.win, FADES[M.db.fades] or FADES.light
    local wide = M.db.wide and true or false
    local x, w = S.stageX, S.stageW
    if wide then x, w = S.wideX, S.wideW else x, w = x - SPREAD, w + 2 * SPREAD end
    S.artW, S.artH, S.wideOn = w, S.stageH, wide
    S.art:ClearAllPoints()
    S.art:SetPoint("TOPLEFT", win, "TOPLEFT", x, -L.head)
    S.art:SetSize(w, S.stageH)
    S.art:SetAlpha(f.alpha)
    local e = S.fades
    local side = wide and f.side or math.max(f.side, SOFT)
    for i, t in ipairs(e) do t:ClearAllPoints() end
    e[1]:SetPoint("TOPLEFT", S.art, "TOPLEFT"); e[1]:SetPoint("BOTTOMLEFT", S.art, "BOTTOMLEFT"); e[1]:SetWidth(side)
    e[2]:SetPoint("TOPRIGHT", S.art, "TOPRIGHT"); e[2]:SetPoint("BOTTOMRIGHT", S.art, "BOTTOMRIGHT"); e[2]:SetWidth(side)
    e[3]:SetPoint("TOPLEFT", S.art, "TOPLEFT"); e[3]:SetPoint("TOPRIGHT", S.art, "TOPRIGHT"); e[3]:SetHeight(f.top)
    e[4]:SetPoint("BOTTOMLEFT", S.art, "BOTTOMLEFT"); e[4]:SetPoint("BOTTOMRIGHT", S.art, "BOTTOMRIGHT"); e[4]:SetHeight(f.foot)
    -- the veils over the names: solid to 40 short of the stage, then fading out over 60
    local v, stageR = S.veils, S.stageX + S.stageW
    local spans = { { S.wideX, S.stageX - 40 }, { S.stageX - 40, S.stageX + 20 }, { stageR - 20, stageR + 40 }, { stageR + 40, S.wideX + S.wideW } }
    for i, t in ipairs(v) do
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", win, "TOPLEFT", spans[i][1], -L.head)
        t:SetSize(spans[i][2] - spans[i][1], S.stageH)
    end
    S.veilOn = wide
    -- the floor: a shadow 30 above the foot of the model, and the glow behind its body
    local floor = M.db.floor and true or false
    local cx = S.stageX + S.stageW / 2
    S.glow:ClearAllPoints()
    S.glow:SetPoint("CENTER", win, "TOPLEFT", cx, -L.head - S.stageH * 0.45)
    S.glow:SetSize(S.stageW * 1.3, S.stageH * 0.9)
    S.floor:ClearAllPoints()
    S.floor:SetPoint("CENTER", win, "TOPLEFT", cx, -L.head - 6 - (L.gap * 8 - 4) + 30)
    S.floor:SetSize(S.stageW * 0.95, 52)
    S.glow:SetShown(floor)
    S.floor:SetShown(floor)
end

local function DrawStage()
    Layout()
    local kind, class = M.db.backdrop, (Class() or "MAGE"):lower()
    local info, i, n
    if kind == "talents" then
        info = Atlas("talent-background-" .. class)
        if info then
            i, n = Tree()
            i, n = i or 1, n or 3
        end
    end
    if not info and kind ~= "none" then info, i, n, kind = Atlas("dressingroom-background-" .. class), 1, 1, "room" end
    for _, t in ipairs(S.stage) do t:SetShown(info ~= nil) end
    for _, t in ipairs(S.veils) do t:SetShown(info ~= nil and S.veilOn) end
    S.stageKey = info and (kind .. " " .. i)
    if not info then return end
    -- one panel of the picture, cut to the stage's shape about its middle
    local pw, ph, want = info.width / n, info.height, S.artW / S.artH
    local x0, y0, w, h = (i - 1) * pw, 0, pw, ph
    if pw / ph > want then w = ph * want; x0 = x0 + (pw - w) / 2 else h = pw / want; y0 = (ph - h) / 2 end
    local l, r, t, b = Num(info.leftTexCoord), Num(info.rightTexCoord), Num(info.topTexCoord), Num(info.bottomTexCoord)
    if r == 0 then r = 1 end
    if b == 0 then b = 1 end
    local function U(px) return l + (r - l) * px / info.width end
    local function V(px) return t + (b - t) * px / info.height end
    S.art:SetTexture(info.file)
    S.art:SetTexCoord(U(x0), U(x0 + w), V(y0), V(y0 + h))
end

local function Over(f) return f and Call(f.IsMouseOver, f) and true or false end
-- The game's own key for its list of what fits (SHOWITEMFLYOUT, Alt unless you have changed it).
local function AltHeld() return IsModifiedClick and Call(IsModifiedClick, "SHOWITEMFLYOUT") and true or false end

-- The pointer on another slot's list (one that lies over this slot): Alt there leaves that list alone.
local function OnList(b)
    local fly = S.fly
    return fly and fly:IsShown() and fly.owner ~= b and (fly.count or 0) > 0 and Over(fly) or false
end

-- The shirt slot: out of sight unless kept in sight, its list is open, or Alt is held over its place.
local function ShirtShown(b)
    if M.db.shirt == "show" then return true end
    if S.fly and S.fly:IsShown() and S.fly.owner == b then return true end
    return Over(b) and AltHeld() and not OnList(b)
end

local function Tidy()
    local b = S.slots and S.slots[4]
    if not b then return end
    local on = ShirtShown(b)
    if b.tidyOn == on then return end
    b.tidyOn = on
    local a = on and 1 or 0
    b:SetAlpha(a)
    b.name:SetAlpha(a)
    b.info:SetAlpha(a)
end
local function Hidden(b) return b.id == 4 and not ShirtShown(b) end

-- the three weapons as one group centred under the model, each as wide as its own words
local function PlaceWeapons()
    if not (S.gearMid and S.weaponY) then return end
    local widths, total, shown = {}, 0, {}
    for _, id in ipairs(WEAPONS) do
        if id ~= 17 or not TwoHander() then shown[#shown + 1] = id end
    end
    for k, id in ipairs(shown) do
        local b = S.slots[id]
        local w = 0
        for _, fs in ipairs({ b.name, b.info }) do
            w = math.max(w, Num(Call(fs.GetUnboundedStringWidth or fs.GetStringWidth, fs)))
        end
        widths[k] = L.slot + 10 + math.max(70, math.min(L.wtext, math.ceil(w)))
        total = total + widths[k]
    end
    total = total + WGAP * (#shown - 1)
    local x = math.floor(S.gearMid - total / 2 + 0.5)
    for k, id in ipairs(shown) do
        local b = S.slots[id]
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", S.win, "TOPLEFT", x, S.weaponY)
        b.at = x
        x = x + widths[k] + WGAP
    end
end

local function Draw()
    if not (S.win and S.win:IsShown()) then S.dirty = true return end
    S.dirty = false
    local accent = Accent()
    S.accentLine:SetColorTexture(accent[1], accent[2], accent[3], 0.8)
    DrawStage()
    S.glow:SetVertexColor(accent[1], accent[2], accent[3], GLOW)
    DrawHead(accent)
    local picks = M.db.picks == true and ns.EnchantPicks and ns.EnchantPicks() or nil
    for _, b in pairs(S.slots) do DrawSlot(b, picks) end
    PlaceWeapons()
    Tidy()
    for i, t in ipairs(S.tabs) do t:SetOn(i == 1, accent) end
    DrawPane(accent)
end
ns.SheetDraw = Draw

local function Soon()
    S.dirty = true
    if S.queued or not (S.win and S.win:IsShown()) then return end
    S.queued = true
    C_Timer.After(0.15, function() S.queued = false; if S.dirty then Draw() end end)
end

-------------------------------------------------------------------------------
-- The slots: clicks, drags and a list of what in the bags can go there
-------------------------------------------------------------------------------
local function HideFlyout() if S.fly then S.fly:Hide(); S.fly.owner = false end; Tidy() end

-- The list goes once the pointer has left both its slot and the list: at once when it holds nothing, after
-- LINGER seconds when it holds something, so the move from the slot onto the list never loses it.
local LINGER = 0.3
local function Linger(dt)
    local fly = S.fly
    if not (fly and fly:IsShown() and fly.owner) then return end
    if Over(fly.owner) or ((fly.count or 0) > 0 and Over(fly)) then fly.away = 0 return end
    fly.away = (fly.away or 0) + (dt or 0)
    if (fly.count or 0) == 0 or fly.away >= LINGER then HideFlyout() end
end

-- An enchant, an oil or a kit waiting for an item: only the game's own code may put it on a piece worn.
local function Flag(fn) return type(fn) == "function" and Call(fn) and true or false end
local function CanItem() return Flag(SpellCanTargetItem) or Flag(SpellCanTargetItemID) end
local function Targeting() return Flag(SpellIsTargeting) or CanItem() end
local function Stamp() return date and date("%d %b %H:%M:%S") or "" end
local function Waiting(slot)
    M.db.lastWait = { at = Stamp(), slot = slot and slot.id, is = Flag(SpellIsTargeting), item = Flag(SpellCanTargetItem),
        itemID = Flag(SpellCanTargetItemID), fight = InCombatLockdown() and true or false, laid = S.apply and S.apply:IsShown() and true or false }
    if InCombatLockdown() then
        ns.say("Character window: in a fight the game takes that only from its own window (/pt sheet game).")
    end
end

-- What goes in each slot by the item's own kind. On Forever GetInventoryItemsForSlot gave nothing in game,
-- for trinkets and a staff alike, so the bags are searched by kind for every slot; the game's answer still counts
-- where it gives one. A one-handed weapon goes in the off hand only for a class that can hold two.
local KINDS = {}
for slot, locs in pairs({
    [1] = { "INVTYPE_HEAD" }, [2] = { "INVTYPE_NECK" }, [3] = { "INVTYPE_SHOULDER" }, [4] = { "INVTYPE_BODY" },
    [5] = { "INVTYPE_CHEST", "INVTYPE_ROBE" }, [6] = { "INVTYPE_WAIST" }, [7] = { "INVTYPE_LEGS" }, [8] = { "INVTYPE_FEET" },
    [9] = { "INVTYPE_WRIST" }, [10] = { "INVTYPE_HAND" }, [11] = { "INVTYPE_FINGER" }, [12] = { "INVTYPE_FINGER" },
    [13] = { "INVTYPE_TRINKET" }, [14] = { "INVTYPE_TRINKET" }, [15] = { "INVTYPE_CLOAK" },
    [16] = { "INVTYPE_WEAPON", "INVTYPE_2HWEAPON", "INVTYPE_WEAPONMAINHAND" },
    [17] = { "INVTYPE_SHIELD", "INVTYPE_HOLDABLE", "INVTYPE_WEAPONOFFHAND" },
    [18] = { "INVTYPE_RANGED", "INVTYPE_RANGEDRIGHT", "INVTYPE_THROWN", "INVTYPE_RELIC" },
    [19] = { "INVTYPE_TABARD" },
}) do
    KINDS[slot] = {}
    for _, loc in ipairs(locs) do KINDS[slot][loc] = true end
end

-- The heaviest armour each class wears; hunters and shamans move up to mail and warriors and paladins to plate at 40.
local ARMOUR = { MAGE = 1, PRIEST = 1, WARLOCK = 1, ROGUE = 2, DRUID = 2, HUNTER = 3, SHAMAN = 3, WARRIOR = 4, PALADIN = 4 }

local function Instant(itemID)
    local get = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local _, _, _, loc, _, classID, subID = Call(get, itemID)
    return type(loc) == "string" and plain(loc) and loc or nil, Num(classID), Num(subID)
end

-- Whether you can put it on: the game's own word where it gives one, else the armour your class wears. A weapon you
-- have no skill in is left to the game to refuse.
local function CanWear(itemID)
    local check = C_PlayerInfo and C_PlayerInfo.CanUseItem
    if check then
        local ok, yes = pcall(check, itemID)
        if ok and type(yes) == "boolean" and plain(yes) then return yes end
    end
    local _, classID, subID = Instant(itemID)
    if classID ~= 4 or subID < 1 or subID > 4 then return true end
    local _, class = Call(UnitClass, "player")
    local top = ARMOUR[class] or 4
    if top >= 3 and Num(Call(UnitLevel, "player")) < 40 then top = top - 1 end
    return subID <= top
end

local function Choices(id)
    local found, t, want = {}, {}, {}
    Call(GetInventoryItemsForSlot, id, t)
    for _, itemID in pairs(t) do if type(itemID) == "number" then want[itemID] = true end end
    local kinds = KINDS[id]
    if not C_Container or (not kinds and not next(want)) then return found end
    local dual = id == 17 and Call(CanDualWield) == true
    for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4 do
        for slot = 1, Num(Call(C_Container.GetContainerNumSlots, bag)) do
            local info = Call(C_Container.GetContainerItemInfo, bag, slot)
            local itemID = type(info) == "table" and plain(info.itemID) and info.itemID
            local fits = itemID and want[itemID]
            if itemID and not fits and kinds then
                local loc = Instant(itemID)
                fits = loc and (kinds[loc] or (dual and loc == "INVTYPE_WEAPON")) and CanWear(itemID)
            end
            if fits then
                found[#found + 1] = { bag = bag, slot = slot, link = info.hyperlink, icon = info.iconFileID or info.iconFile, q = info.quality }
            end
        end
    end
    return found
end

local function PutOn(id, c)
    if InCombatLockdown() or Targeting() then return end
    Call(C_Container.PickupContainerItem, c.bag, c.slot)
    Call(PickupInventoryItem, id)
    HideFlyout()
end

-- Takes off what is in a slot, into the first free place of an ordinary bag (a quiver or a soul bag takes no gear).
local BAG = "Interface\\Icons\\INV_Misc_Bag_08"
local function TakeOff(id)
    HideFlyout()
    if InCombatLockdown() or Targeting() then return end
    for bag = 0, NUM_BAG_SLOTS or 4 do
        local free, family = Call(C_Container.GetContainerNumFreeSlots, bag)
        if Num(free) > 0 and Num(family) == 0 then
            for slot = 1, Num(Call(C_Container.GetContainerNumSlots, bag)) do
                if not Call(C_Container.GetContainerItemInfo, bag, slot) then
                    if Flag(CursorHasItem) then Call(ClearCursor) end
                    Call(PickupInventoryItem, id)
                    Call(C_Container.PickupContainerItem, bag, slot)
                    return
                end
            end
        end
    end
    ns.say("Character window: no room in your bags to take that off.")
end

local function FlyButton(i)
    local fly = S.fly
    if fly.buttons[i] then return fly.buttons[i] end
    local b = CreateFrame("Button", nil, fly)
    b:SetSize(36, 36)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 1, -1)
    b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.hl = b:CreateTexture(nil, "HIGHLIGHT")
    b.hl:SetAllPoints()
    b.hl:SetColorTexture(1, 1, 1, 0.15)
    local ok, cd = pcall(CreateFrame, "Cooldown", nil, b, "CooldownFrameTemplate")
    if ok and cd then cd:SetAllPoints(b.icon); b.cd = cd end
    b:RegisterForClicks("LeftButtonUp")
    b:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if self.c.off then GameTooltip:SetText("Take it off", 1, 1, 1); GameTooltip:AddLine("It goes into your bags.", C.dim[1], C.dim[2], C.dim[3])
        else GameTooltip:SetBagItem(self.c.bag, self.c.slot) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", Leave)
    b:SetScript("OnClick", function(self)
        if self.c.off then TakeOff(fly.owner.id) return end
        if self.c.link and IsModifiedClick and IsModifiedClick("CHATLINK") then Call(HandleModifiedItemClick, self.c.link) return end
        PutOn(fly.owner.id, self.c)
    end)
    fly.buttons[i] = b
    return b
end

local function Flyout(owner, keep)
    if S.fly and S.fly:IsShown() and S.fly.owner == owner then
        if not keep then HideFlyout() end
        return
    end
    if InCombatLockdown() then return end
    local list = Choices(owner.id)
    if C_Container and Link(owner.id) then list[#list + 1] = { off = true, icon = BAG } end     -- last, so what can be put on keeps its place
    if not S.fly then
        local fly = CreateFrame("Frame", nil, S.win)
        fly:SetFrameStrata("DIALOG")
        fly.buttons = {}
        Fill(fly, { 0.05, 0.05, 0.06, 0.97 }):SetAllPoints()
        Edge(fly, 1, 1, 1, 0.12)
        fly.note = Text(fly, 12, C.dim)
        fly.note:SetPoint("CENTER", fly, "CENTER", 0, 0)
        S.fly = fly
    end
    local fly = S.fly
    fly.owner, fly.count, fly.away = owner, #list, 0
    local per = 6
    local cols = math.max(1, math.min(per, #list))
    local rows = math.max(1, math.ceil(#list / per))
    fly:SetSize(#list == 0 and 220 or (cols * 40 + 8), rows * 40 + 8)
    fly:ClearAllPoints()
    if owner.side == "right" then fly:SetPoint("TOPRIGHT", owner, "TOPLEFT", -6, 0)
    elseif owner.side == "weapon" then fly:SetPoint("BOTTOMLEFT", owner, "TOPLEFT", 0, 6)
    else fly:SetPoint("TOPLEFT", owner, "TOPRIGHT", 6, 0) end
    fly.note:SetText(#list == 0 and "Nothing in your bags goes here." or "")
    for i, c in ipairs(list) do
        local b = FlyButton(i)
        b.c = c
        b.icon:SetTexture(c.icon)
        b.icon:SetDesaturated(c.off == true)
        if c.off then SetCool(b.cd, 0, 0, 0); Edge(b, 1, 1, 1, 0.25)
        else
            SetCool(b.cd, Call(C_Container.GetContainerItemCooldown, c.bag, c.slot))
            Edge(b, QColor(Num(c.q)))
        end
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", fly, "TOPLEFT", 4 + ((i - 1) % per) * 40, -4 - math.floor((i - 1) / per) * 40)
        b:Show()
    end
    for i = #list + 1, #fly.buttons do fly.buttons[i]:Hide() end
    fly:Show()
    Tidy()
end

local function SlotClick(self, button)
    if Hidden(self) then return end
    if Targeting() then Waiting(self) return end
    if button == "RightButton" or AltHeld() then Flyout(self, button ~= "RightButton") return end
    HideFlyout()
    local link = Link(self.id)
    if link and IsModifiedClick and (IsModifiedClick("CHATLINK") or IsModifiedClick("DRESSUP")) then
        Call(HandleModifiedItemClick, link)
        return
    end
    Call(PickupInventoryItem, self.id)
end

local function SlotTip(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, self.side == "right" and "ANCHOR_LEFT" or "ANCHOR_RIGHT")
    if Link(self.id) then GameTooltip:SetInventoryItem("player", self.id) else GameTooltip:SetText(SLOT_WORD[self.id], 1, 1, 1) end
    if self.want and self.want.want then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Enchant to put on: " .. self.want.want, C.bad[1], C.bad[2], C.bad[3], true)
    end
    GameTooltip:AddLine(Link(self.id) and "Right-click or hold Alt: change it, or take it off" or "Right-click or hold Alt: what in your bags can go here", C.dim[1], C.dim[2], C.dim[3])
    GameTooltip:Show()
end

-- After a click on it: whether the game took the spell, kept to be read and said if not.
local function Applied(b)
    local slot = b.slot and b.slot.id
    local note = { at = Stamp(), slot = slot, is = Flag(SpellIsTargeting), item = Flag(SpellCanTargetItem), itemID = Flag(SpellCanTargetItemID) }
    M.db.lastApply = note
    C_Timer.After(0.3, function()
        note.after = Targeting()
        local asking = StaticPopup_Visible and Call(StaticPopup_Visible, "REPLACE_ENCHANT")
        note.asking = asking and true or false
        if note.after and not asking and slot then
            ns.say(("Character window: the spell is still waiting; the game did not put it on your %s. The game's own window is /pt sheet game."):format((SLOT_WORD[slot] or "piece"):lower()))
        end
    end)
end

-- The secure button laid over a slot while a spell waits for an item. Made once, on UIParent. It carries the
-- slot as "target-slot" and no action: the game's secure click then calls UseInventoryItem on it when the spell can
-- take an item (OnActionButtonClick in SecureTemplates.lua).
local function Apply()
    if S.apply ~= nil then return S.apply or nil end
    local ok, b = pcall(CreateFrame, "Button", nil, UIParent, "SecureActionButtonTemplate")
    S.apply = ok and b or false
    if not S.apply then return nil end
    b:Hide()
    b:SetFrameStrata("DIALOG")
    b:RegisterForClicks("LeftButtonUp", "LeftButtonDown")
    b:SetAttribute("useOnKeyDown", false)            -- acts on the release, whatever the game's key-down setting
    b.wash = b:CreateTexture(nil, "OVERLAY")
    b.wash:SetAllPoints()
    b.wash:SetColorTexture(C.good[1], C.good[2], C.good[3], 0.28)
    b:SetScript("OnEnter", function(self) if self.slot then SlotTip(self.slot) end end)
    b:SetScript("OnLeave", Leave)
    b:SetScript("PostClick", function(self, _, down) if not down then Applied(self) end end)
    return b
end

local function Unapply()
    local b = S.apply
    if not b or InCombatLockdown() then return end
    if b:IsShown() then b:Hide() end
    if b.slot then
        b:SetAttribute("target-slot", nil)
        b.slot = nil
    end
end

-- Out of a fight: the button goes over the worn piece under the pointer while a spell waits, and away otherwise.
local function Watch()
    if InCombatLockdown() then return end
    local over
    if M.on and S.win and S.win:IsShown() and Targeting() then
        for id, slot in pairs(S.slots) do
            if slot:IsVisible() and not Hidden(slot) and slot:IsMouseOver() and Link(id) then over = slot break end
        end
    end
    if not over then Unapply() return end
    HideFlyout()
    local b = Apply()
    if not b then return end
    if b.slot ~= over then
        b:SetAttribute("target-slot", over.id)
        b.slot = over
    end
    local k = Num(over:GetEffectiveScale()) / math.max(0.01, Num(UIParent:GetEffectiveScale()))
    b:ClearAllPoints()
    b:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", Num(over:GetLeft()) * k, Num(over:GetBottom()) * k)
    b:SetSize(Num(over:GetWidth()) * k, Num(over:GetHeight()) * k)
    if not b:IsShown() then b:Show() end
end

local function SlotButton(id, x, y, side, width)
    local win = S.win
    local b = CreateFrame("Button", nil, win)
    b.id, b.side = id, side
    b:SetSize(L.slot, L.slot)
    b:SetPoint("TOPLEFT", win, "TOPLEFT", x, y)
    Fill(b, { 0, 0, 0, 0.65 }):SetAllPoints()
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 1, -1)
    b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.hl = b:CreateTexture(nil, "HIGHLIGHT")
    b.hl:SetAllPoints()
    b.hl:SetColorTexture(1, 1, 1, 0.12)
    Edge(b, 0.2, 0.2, 0.23)
    local ok, cd = pcall(CreateFrame, "Cooldown", nil, b, "CooldownFrameTemplate")
    if ok and cd then
        cd:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1)
        cd:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 1)
        b.cd = cd
    end
    -- how worn down it is, on a dark strip along its foot
    b.wearBack = b:CreateTexture(nil, "ARTWORK", nil, 1)
    b.wearBack:SetColorTexture(0, 0, 0, 0.7)
    b.wearBack:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 1, 1)
    b.wearBack:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 1)
    b.wearBack:SetHeight(13)
    b.wearBack:Hide()
    b.wear = Text(b, 11)
    b.wear:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -2, 2)
    b.name = Text(S.words, 13)
    b.info = Text(S.words, 11, C.dim)
    b.name:SetWidth(width or L.text)
    b.info:SetWidth(width or L.text)
    if side == "right" then
        b.name:SetPoint("TOPRIGHT", b, "TOPLEFT", -10, -3)
        b.name:SetJustifyH("RIGHT")
        b.info:SetPoint("TOPRIGHT", b.name, "BOTTOMRIGHT", 0, -4)
        b.info:SetJustifyH("RIGHT")
    else
        b.name:SetPoint("TOPLEFT", b, "TOPRIGHT", 10, -3)
        b.name:SetJustifyH("LEFT")
        b.info:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -4)
        b.info:SetJustifyH("LEFT")
    end
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnClick", SlotClick)
    b:SetScript("OnDragStart", function(self) HideFlyout(); if not Targeting() and not Hidden(self) then Call(PickupInventoryItem, self.id) end end)
    b:SetScript("OnReceiveDrag", function(self) if not Targeting() then Call(PickupInventoryItem, self.id) end end)
    b:SetScript("OnEnter", function(self)
        S.over = self
        if not Hidden(self) then SlotTip(self) end
        Watch()
        if AltHeld() and not InCombatLockdown() and not Targeting() and not OnList(self) then Flyout(self, true) end
    end)
    b:SetScript("OnLeave", function(self)
        if S.over == self then S.over = nil end
        if S.fly and S.fly:IsShown() and S.fly.owner == self and (S.fly.count or 0) == 0 then HideFlyout() end
        Tidy()
        Leave()
    end)
    S.slots[id] = b
    return b
end

-------------------------------------------------------------------------------
-- The window
-------------------------------------------------------------------------------
-- A flat text tab with a line under it while it is the one in use.
local function Tab(parent, word, fn)
    local t = CreateFrame("Button", nil, parent)
    t.text = Text(t, 12, C.dim)
    t.text:SetPoint("CENTER", t, "CENTER", 0, 1)
    t.text:SetText(word)
    t.bar = t:CreateTexture(nil, "ARTWORK")
    t.bar:SetHeight(1)
    t.bar:SetPoint("BOTTOMLEFT", t, "BOTTOMLEFT", 6, 0)
    t.bar:SetPoint("BOTTOMRIGHT", t, "BOTTOMRIGHT", -6, 0)
    t.bar:Hide()
    t.hl = t:CreateTexture(nil, "HIGHLIGHT")
    t.hl:SetAllPoints()
    t.hl:SetColorTexture(1, 1, 1, 0.05)
    t:SetScript("OnClick", fn)
    function t:SetOn(on, accent)
        self.on = on
        local c = on and C.white or C.dim
        self.text:SetTextColor(c[1], c[2], c[3])
        self.bar:SetColorTexture(accent[1], accent[2], accent[3], 1)
        self.bar:SetShown(on)
    end
    return t
end

local function Cursor()
    local x = Call(GetCursorPosition)
    return Num(x) / Num(UIParent:GetEffectiveScale() or 1)
end

local function Scale()
    if S.win then S.win:SetScale(math.max(70, math.min(130, tonumber(M.db.scale) or 100)) / 100) end
end

local function Zoom(v) return math.max(0, math.min(0.85, tonumber(v) or DEFAULTS.zoom)) end

-- The model on the player, at the zoom and turn it had: SetUnit may set the camera back, so both go on after it, and
-- again once the model has loaded where the client says so.
local function Dress()
    local m = S.model
    if not m then return end
    Call(m.SetUnit, m, "player")
    Call(m.SetPortraitZoom, m, m.zoom)
    Call(m.SetFacing, m, m.facing)
end

local function BuildModel(win)
    local ok, m = pcall(CreateFrame, "PlayerModel", nil, win)
    if not ok or not m then return end
    -- PAD wider than the stage at each side, so a weapon's glow has room (it was cut off square at the frame's
    -- edge); the mouse still turns the model over the stage alone, and the words lie on a frame above it.
    m:SetPoint("TOPLEFT", win, "TOPLEFT", S.stageX - PAD, -L.head - 6)
    m:SetSize(S.stageW + 2 * PAD, L.gap * 8 - 4)
    Call(m.SetHitRectInsets, m, PAD, PAD, 0, 0)
    Call(S.words.SetFrameLevel, S.words, Num(Call(m.GetFrameLevel, m)) + 5)
    m.zoom, m.facing, m.turning = Zoom(M.db.zoom), 0, false
    pcall(m.SetScript, m, "OnModelLoaded", function(self) Call(self.SetPortraitZoom, self, self.zoom) end)
    m:EnableMouse(true)
    m:EnableMouseWheel(true)
    m:SetScript("OnMouseDown", function(self) HideFlyout(); self.turning = Cursor() end)
    m:SetScript("OnMouseUp", function(self) self.turning = false end)
    m:SetScript("OnUpdate", function(self)
        if not self.turning then return end
        local x = Cursor()
        self.facing = self.facing + (x - self.turning) * 0.02
        self.turning = x
        Call(self.SetFacing, self, self.facing)
    end)
    m:SetScript("OnMouseWheel", function(self, delta)
        self.zoom = Zoom(self.zoom + delta * 0.1)
        M.db.zoom = math.floor(self.zoom * 100 + 0.5) / 100
        Call(self.SetPortraitZoom, self, self.zoom)
    end)
    S.model = m
end

local function BuildPanel(win)
    local p = CreateFrame("Frame", nil, win)
    p:SetPoint("TOPRIGHT", win, "TOPRIGHT", -12, -L.head)
    p:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -12, L.foot + 4)
    p:SetWidth(L.statw)
    Fill(p, C.panel):SetAllPoints()
    Edge(p, 1, 1, 1, 0.06)
    p:EnableMouseWheel(true)
    p:SetScript("OnMouseWheel", function(_, delta)
        if S.pane == "stats" then return end
        S.offset = math.max(0, S.offset - delta * 3)
        Draw()
    end)
    S.panel = p
    local w = (L.statw - 16) / #PANES
    for i, key in ipairs(PANES) do
        local t = Tab(p, PANE_WORD[key], function() S.pane, S.offset = key, 0; HideFlyout(); Draw() end)
        t:SetSize(w, 28)
        t:SetPoint("TOPLEFT", p, "TOPLEFT", 8 + (i - 1) * w, -4)
        S.panes[key] = t
    end
    local divider = Fill(p, C.line, "ARTWORK")
    divider:SetHeight(1)
    divider:SetPoint("TOPLEFT", p, "TOPLEFT", 8, -33)
    divider:SetPoint("TOPRIGHT", p, "TOPRIGHT", -8, -33)
    -- the switch between Spell, Melee, Ranged and Defence
    local bar = CreateFrame("Frame", nil, p)
    bar:SetHeight(24)
    local rw = (L.statw - 20) / #ROLES
    for i, key in ipairs(ROLES) do
        local t = Tab(bar, ROLE_WORD[key], function() Me().role = key; Draw() end)
        t:SetSize(rw, 24)
        t:SetPoint("TOPLEFT", bar, "TOPLEFT", (i - 1) * rw, 0)
        S.roles[key] = t
    end
    S.roleBar = bar
    -- the resistances
    local rbar = CreateFrame("Frame", nil, p)
    rbar:SetHeight(24)
    S.resistCells = {}
    local cw = (L.statw - 20) / #RESIST
    for i, r in ipairs(RESIST) do
        local cell = CreateFrame("Frame", nil, rbar)
        cell:SetSize(cw, 22)
        cell:SetPoint("TOPLEFT", rbar, "TOPLEFT", (i - 1) * cw, -4)
        cell.word = Text(cell, 11, SCHOOL_COLOR[r[2]])      -- (the school's name, where a coloured dot stood)
        cell.word:SetPoint("LEFT", cell, "LEFT", 1, 0)
        cell.word:SetText(SHORT[r[2]] or r[2])
        cell.n = Text(cell, 12, C.white)
        cell.n:SetPoint("LEFT", cell.word, "RIGHT", 4, 0)
        cell:EnableMouse(true)
        cell:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:SetText(r[2] .. " resistance " .. (self.n:GetText() or ""), 1, 1, 1)
            GameTooltip:Show()
        end)
        cell:SetScript("OnLeave", Leave)
        S.resistCells[i] = cell
    end
    S.resistBar = rbar
end

local function Build()
    if S.win then return S.win end
    local win = CreateFrame("Frame", NAME, UIParent)
    S.win = win
    win:SetSize(L.w, L.h)
    win:SetFrameStrata("HIGH")
    win:SetToplevel(true)
    win:SetClampedToScreen(true)
    win:EnableMouse(true)
    win:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 16, -116)
    -- one of the game's windows on the left: the game places it there and moves others along beside it, and Escape
    -- closes it with the rest
    if type(UIPanelWindows) == "table" then UIPanelWindows[NAME] = { area = "left", pushable = 1, whileDead = 1 } end
    Scale()
    win:Hide()
    Fill(win, C.bg):SetAllPoints()
    Edge(win, 1, 1, 1, 0.1)
    local under = Fill(win, C.line, "BORDER")
    under:SetHeight(1)
    under:SetPoint("TOPLEFT", win, "TOPLEFT", 1, 1 - L.head)
    under:SetPoint("TOPRIGHT", win, "TOPRIGHT", -1, 1 - L.head)
    S.accentLine = win:CreateTexture(nil, "ARTWORK")
    S.accentLine:SetHeight(1)
    S.accentLine:SetPoint("TOPLEFT", win, "TOPLEFT", 1, -1)
    S.accentLine:SetPoint("TOPRIGHT", win, "TOPRIGHT", -1, -1)
    -- the stage between the two columns of gear: the picture, dimmed, and fades into the window on every side
    local top = -(L.head + 8)
    local rightX = L.w - L.statw - 12 - 16 - L.slot
    S.stageX = 70 + L.text
    S.stageW = (rightX - 10 - L.text) - S.stageX
    S.stageH = 8 * L.gap + 8
    S.wideX, S.wideW = 12, rightX + L.slot + 8 - 12
    S.art = win:CreateTexture(nil, "BORDER", nil, 1)
    S.stage, S.fades, S.veils = { S.art }, {}, {}
    for i, v in ipairs({ { "HORIZONTAL", 1, 0 }, { "HORIZONTAL", 0, 1 }, { "VERTICAL", 0, 1 }, { "VERTICAL", 1, 0 } }) do
        local t = win:CreateTexture(nil, "BORDER", nil, 2)
        Fade(t, v[1], C.bg, v[2], v[3])
        S.fades[i], S.stage[#S.stage + 1] = t, t
    end
    for i, v in ipairs({ { VEIL, VEIL }, { VEIL, 0 }, { 0, VEIL }, { VEIL, VEIL } }) do
        S.veils[i] = win:CreateTexture(nil, "BORDER", nil, 2)
        Fade(S.veils[i], "HORIZONTAL", C.bg, v[1], v[2])
    end
    S.glow = win:CreateTexture(nil, "BORDER", nil, 3)
    S.floor = win:CreateTexture(nil, "BORDER", nil, 4)
    S.glow:SetTexture(DOT)
    S.floor:SetTexture(DOT)
    S.floor:SetVertexColor(0, 0, 0, 0.75)
    Layout()
    -- the top: name, the line under it, item level, close
    S.title = Text(win, 16)
    S.title:SetPoint("TOPLEFT", win, "TOPLEFT", 20, -9)
    S.sub = Text(win, 12, C.dim)
    S.sub:SetPoint("TOPLEFT", S.title, "BOTTOMLEFT", 0, -5)
    S.ilvl = Text(win, 16)
    S.ilvl:SetPoint("TOPRIGHT", win, "TOPRIGHT", -56, -9)
    S.ilvl:SetJustifyH("RIGHT")
    local word = Text(win, 11, C.dim)
    word:SetPoint("TOPRIGHT", S.ilvl, "BOTTOMRIGHT", 0, -5)
    word:SetText("Item level")
    local hover = CreateFrame("Frame", nil, win)
    hover:SetPoint("TOPRIGHT", win, "TOPRIGHT", -50, -4)
    hover:SetSize(76, 42)
    hover:EnableMouse(true)
    hover:SetScript("OnEnter", function(self)
        if not (GameTooltip and S.ilvlTip) then return end
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
        GameTooltip:SetText(S.ilvlTip[1], 1, 1, 1)
        GameTooltip:AddLine(S.ilvlTip[2], C.dim[1], C.dim[2], C.dim[3])
        GameTooltip:Show()
    end)
    hover:SetScript("OnLeave", Leave)
    -- durability to the left of the item level, in the same form
    S.dur = Text(win, 16)
    S.dur:SetPoint("TOPRIGHT", win, "TOPRIGHT", -146, -9)
    S.dur:SetJustifyH("RIGHT")
    S.durWord = Text(win, 11, C.dim)
    S.durWord:SetPoint("TOPRIGHT", S.dur, "BOTTOMRIGHT", 0, -5)
    S.durWord:SetText("Durability")
    local durHover = CreateFrame("Frame", nil, win)
    durHover:SetPoint("TOPRIGHT", win, "TOPRIGHT", -140, -4)
    durHover:SetSize(76, 42)
    durHover:EnableMouse(true)
    durHover:SetScript("OnEnter", DurabilityTip)
    durHover:SetScript("OnLeave", Leave)
    -- and the item set worn to the left of that
    S.set = Text(win, 16)
    S.set:SetPoint("TOPRIGHT", win, "TOPRIGHT", -238, -9)
    S.set:SetJustifyH("RIGHT")
    S.setWord = Text(win, 11, C.dim)
    S.setWord:SetPoint("TOPRIGHT", S.set, "BOTTOMRIGHT", 0, -5)
    S.setHover = CreateFrame("Frame", nil, win)
    S.setHover:SetPoint("TOPRIGHT", win, "TOPRIGHT", -232, -4)
    S.setHover:SetSize(150, 42)
    S.setHover:EnableMouse(true)
    S.setHover:SetScript("OnEnter", SetTip)
    S.setHover:SetScript("OnLeave", Leave)
    local close = CreateFrame("Button", nil, win)
    close:SetSize(28, 28)
    close:SetPoint("TOPRIGHT", win, "TOPRIGHT", -10, -10)
    close.text = Text(close, 20, C.dim)
    close.text:SetPoint("CENTER", close, "CENTER", 0, 1)
    close.text:SetText("\195\151")
    close:SetScript("OnEnter", function(self) self.text:SetTextColor(1, 1, 1) end)
    close:SetScript("OnLeave", function(self) self.text:SetTextColor(C.dim[1], C.dim[2], C.dim[3]) end)
    close:SetScript("OnClick", function() ns.SheetClose() end)
    -- the gear, the model and the panel
    S.words = CreateFrame("Frame", nil, win)
    S.words:SetAllPoints(win)
    BuildModel(win)
    for k, id in ipairs(LEFT) do SlotButton(id, 20, top - (k - 1) * L.gap, "left") end
    for k, id in ipairs(RIGHT) do SlotButton(id, rightX, top - (k - 1) * L.gap, "right") end
    for k, id in ipairs(WEAPONS) do SlotButton(id, 20 + (k - 1) * (L.slot + 10 + L.wtext + 20), top - 8 * L.gap - 4, "weapon", L.wtext) end
    S.gearMid, S.weaponY = (20 + rightX + L.slot) / 2, top - 8 * L.gap - 4       -- (PlaceWeapons centres them)
    BuildPanel(win)
    -- the game's tabs along the foot
    local foot = Fill(win, C.line, "ARTWORK")
    foot:SetHeight(1)
    foot:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", 12, L.foot - 6)
    foot:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -12, L.foot - 6)
    local tw = (L.w - 24) / #TABS
    for i, t in ipairs(TABS) do
        local b = Tab(win, t[2], function() if i > 1 then Pass(t[1]) end end)
        b:SetSize(tw, 30)
        b:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", 12 + (i - 1) * tw, 6)
        S.tabs[i] = b
    end
    win:SetScript("OnShow", function()
        if SOUNDKIT and PlaySound then Call(PlaySound, SOUNDKIT.IG_CHARACTER_INFO_OPEN) end
    end)
    win:SetScript("OnUpdate", function(_, elapsed)
        S.tick = (S.tick or 0) + (elapsed or 0)
        if S.tick < 0.05 then return end
        local dt = S.tick
        S.tick = 0
        Watch()
        Linger(dt)
        Tidy()
    end)
    win:SetScript("OnHide", function()
        HideFlyout()
        Unapply()
        if SOUNDKIT and PlaySound then Call(PlaySound, SOUNDKIT.IG_CHARACTER_INFO_CLOSE) end
    end)
    return win
end

local function Panel() return type(UIPanelWindows) == "table" and UIPanelWindows[NAME] ~= nil end

-- In a fight this window is shown and hidden plainly, where it last stood, and the game's is hidden plainly too;
-- should the game call its window protected just then, it is left open, unseen, under this one ("veiled") and closes
-- with it. As the fight ends the game's is put away properly and this one handed to the game's left-hand place again.
local function Fighting() return InCombatLockdown and InCombatLockdown() and true or false end

-- Shown plainly, the game's panel code does not know the window, so Escape would pass it by: for that while its
-- name is on the game's list of windows Escape closes, and off it again once the game looks after it.
local function Escape(on)
    if type(UISpecialFrames) ~= "table" then return end
    for i = #UISpecialFrames, 1, -1 do
        if UISpecialFrames[i] == NAME then table.remove(UISpecialFrames, i) end
    end
    if on then UISpecialFrames[#UISpecialFrames + 1] = NAME end
end

local function Open()
    if not M.on then return end
    Build()
    if S.win:IsShown() then Draw() return end
    if Panel() and ShowUIPanel and not Fighting() then ShowUIPanel(S.win) else S.plain = Fighting(); S.win:Show() end
    Escape(S.plain == true)
    Dress()
    Draw()
    C_Timer.After(1.5, Soon)                    -- what the game had yet to load is there by then
end

local function Close()
    if S.veiled then                              -- closed by hand while the game's lies under it: that one shows again
        S.veiled = false
        if CharacterFrame then CharacterFrame:SetAlpha(1) end
    end
    if not (S.win and S.win:IsShown()) then return end
    if Panel() and HideUIPanel and not Fighting() then HideUIPanel(S.win) else S.win:Hide() end
end

-- The fight is over: what was done plainly in it is put right the game's way.
local function AfterFight()
    if S.veiled and CharacterFrame then
        S.veiled = false
        if CharacterFrame:IsShown() then Call(HideUIPanel, CharacterFrame) end
        CharacterFrame:SetAlpha(1)
    end
    if S.plain then
        S.plain = false
        if S.win and S.win:IsShown() and Panel() and ShowUIPanel then
            S.win:Hide()
            ShowUIPanel(S.win)
            Escape(false)
        elseif not (S.win and S.win:IsShown()) then
            Escape(false)
        end
    end
end
ns.SheetClose = Close

local function Toggle() if S.win and S.win:IsShown() then Close() else Open() end end

-------------------------------------------------------------------------------
-- Taking the game's place
-------------------------------------------------------------------------------
-- To the game's window: a tab of its own, or its Character tab (the sets) when asked for by name.
function Pass(sub, sidebar)
    if sub == "PaperDollFrame" then S.passing = true end
    Close()
    Call(ToggleCharacter, sub)
    if sidebar and CharacterFrame and CharacterFrame:IsShown() then Call(PaperDollFrame_SetSidebar, PaperDollFrame, sidebar) end
end

-- The game's window is coming up on its Character tab: put it away as it opens and show this one, or, when this one
-- was already up (a second press of C), close this one.
local function Hijack(_, name)
    if not (M.on and M.db.replace) or S.passing or S.taking or not CharacterFrame then return end
    local sub = (type(name) == "string" and name) or CharacterFrame.activeSubframe
    if sub ~= "PaperDollFrame" or S.veiled then return end
    S.taking = true
    local was = S.win and S.win:IsShown()
    Call(CharacterFrame.SetAlpha, CharacterFrame, 0)       -- refused or not, what follows still runs and S.taking is let go
    C_Timer.After(0, function()
        S.taking = false
        local asked = S.context or Targeting()        -- the game's own opening for an enchant, oil or kit
        S.context = false
        local fight, here = Fighting(), CharacterFrame:IsShown() and CharacterFrame.activeSubframe == "PaperDollFrame"
        if here and not fight then
            Call(HideUIPanel, CharacterFrame)
        elseif here and not Call(CharacterFrame.IsProtected, CharacterFrame) then
            Call(CharacterFrame.Hide, CharacterFrame)         -- in a fight, plainly
        end
        if fight and CharacterFrame:IsShown() and CharacterFrame.activeSubframe == "PaperDollFrame" then
            S.veiled = true                                   -- it cannot be put away just now: unseen, under this one
            Open()
            return
        end
        CharacterFrame:SetAlpha(1)
        if CharacterFrame:IsShown() then return end          -- it stayed: leave it be
        if was and not asked then Close() else Open() end
    end)
end

local function Hook()
    if S.hooked or type(CharacterFrame) ~= "table" then return end
    S.hooked = true
    if type(CharacterFrame.ShowSubFrame) == "function" then hooksecurefunc(CharacterFrame, "ShowSubFrame", Hijack) end
    CharacterFrame:HookScript("OnShow", Hijack)
    CharacterFrame:HookScript("OnHide", function()
        S.passing = false
        if S.veiled then                              -- the game's window, unseen under this one, was closed (C, Escape)
            S.veiled = false
            CharacterFrame:SetAlpha(1)
            Close()
        end
    end)
    -- The game opens its window by itself when a waiting enchant, oil or kit can go on something worn
    -- (ShowCharacterFrameIfMatchesContext, through ToggleCharacter as the C key does). That is no second press
    -- of C: this window stays (or comes) up for the click. Hooked after, which is before Hijack's next frame.
    if type(ShowCharacterFrameIfMatchesContext) == "function" then
        hooksecurefunc("ShowCharacterFrameIfMatchesContext", function() if S.taking then S.context = true end end)
    end
end

-------------------------------------------------------------------------------
-- The tweak
-------------------------------------------------------------------------------
local EVENTS = { "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_EQUIPMENT_CHANGED", "UNIT_INVENTORY_CHANGED", "UNIT_STATS",
    "UNIT_AURA", "UNIT_RESISTANCES", "UNIT_ATTACK_POWER", "UNIT_RANGED_ATTACK_POWER", "UNIT_MAXHEALTH", "UNIT_MAXPOWER",
    "UNIT_MODEL_CHANGED", "SPELL_POWER_CHANGED", "COMBAT_RATING_UPDATE", "PLAYER_DAMAGE_DONE_MODS", "UPDATE_INVENTORY_DURABILITY",
    "GET_ITEM_INFO_RECEIVED", "KNOWN_TITLES_UPDATE", "EQUIPMENT_SETS_CHANGED", "PLAYER_LEVEL_UP", "PLAYER_AVG_ITEM_LEVEL_UPDATE",
    "UNIT_NAME_UPDATE", "PLAYER_GUILD_UPDATE", "TRAIT_CONFIG_UPDATED", "ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
    "BAG_UPDATE_COOLDOWN", "SPELL_UPDATE_COOLDOWN", "MODIFIER_STATE_CHANGED" }

function M:Init()
    if not M.db.flat then                        -- the wide picture was the default and so sits in the saved data
        M.db.flat = true
        M.db.wide = nil
    end
    for k, v in pairs(DEFAULTS) do
        if type(M.db[k]) ~= type(v) then M.db[k] = v end
    end
    local ev = CreateFrame("Frame")
    for _, e in ipairs(EVENTS) do
        if e:find("^UNIT_") and ev.RegisterUnitEvent then pcall(ev.RegisterUnitEvent, ev, e, "player")
        else pcall(ev.RegisterEvent, ev, e) end
    end
    ev:SetScript("OnEvent", function(_, event, unit)
        if event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then Hook() return end
        if event == "PLAYER_REGEN_DISABLED" then HideFlyout(); Unapply() return end
        if event == "PLAYER_REGEN_ENABLED" then AfterFight() return end
        if event == "BAG_UPDATE_COOLDOWN" or event == "SPELL_UPDATE_COOLDOWN" then
            if S.win and S.win:IsShown() then for _, b in pairs(S.slots) do Cool(b) end end
            return
        end
        if event == "MODIFIER_STATE_CHANGED" then
            local b = S.over
            if b and S.win and S.win:IsShown() and b:IsMouseOver() and AltHeld() and not InCombatLockdown() and not Targeting() and not OnList(b) then Flyout(b, true) end
            Tidy()
            return
        end
        if event:find("^UNIT_") and unit ~= "player" then return end
        if not (S.win and S.win:IsShown()) then S.dirty = true return end
        if event == "PLAYER_EQUIPMENT_CHANGED" or event == "UNIT_MODEL_CHANGED" then Dress() end
        Soon()
    end)
    if IsLoggedIn and IsLoggedIn() then Hook() end
end

function M:Toggled()
    if not M.on then Close() end
end

local TEXT_WORD = {
    light = "without an outline, the large text in a light face",
    fira = "without an outline, in Fira Sans: light for the large text, medium for the rest",
    clean = "your EllesmereUI font without an outline",
    outline = "your EllesmereUI font with its outline",
    plain = "the game's font",
}

function M:Status()
    local s = M.db.replace and "it opens in place of the game's character window (the C key)" or "it opens with /pt sheet; C opens the game's window"
    local look = ("%s %s, %s fades%s"):format(BACKDROP_WORD[M.db.backdrop] or "nothing",
        M.db.wide and "across the whole space" or "behind your model", FADES[M.db.fades] and M.db.fades or "light",
        M.db.floor and ", with a floor and glow under the model" or "")
    return s .. ("; %s; %d%% size; zoom %d; the shirt slot %s"):format(look, tonumber(M.db.scale) or 100, math.floor(Zoom(M.db.zoom) * 100 + 0.5), M.db.shirt == "show" and "in sight" or "only with Alt held over its place")
end

function M:Command(rest)
    local word, arg = (rest or ""):lower():match("^%s*(%S*)%s*(%S*)")
    if word == "" then Toggle() return end
    if word == "game" then Pass("PaperDollFrame") return end
    if word == "replace" and (arg == "on" or arg == "off") then
        M.db.replace = arg == "on"
        ns.say("sheet: " .. M:Status() .. ".")
        return
    end
    if word == "name" and (arg == "first" or arg == "full") then
        M.db.name = arg == "full" and "full" or nil
        Draw()
        ns.say("sheet: the window shows your " .. (arg == "full" and "first name and surname." or "first name alone."))
        return
    end
    if word == "picks" and (arg == "on" or arg == "off") then
        if arg == "on" then M.db.picks = true else M.db.picks = nil end
        Draw()
        ns.say("sheet: a missing enchant " .. (arg == "on" and "names the one to get, where another add-on knows one." or "is only said to be missing."))
        return
    end
    if word == "scale" and tonumber(arg) then
        M.db.scale = math.max(70, math.min(130, math.floor(tonumber(arg))))
        Scale()
        ns.say("sheet: " .. M:Status() .. ".")
        return
    end
    if word == "zoom" and tonumber(arg) then
        M.db.zoom = Zoom(math.floor(tonumber(arg)) / 100)
        if S.model then S.model.zoom = M.db.zoom; Call(S.model.SetPortraitZoom, S.model, S.model.zoom) end
        ns.say("sheet: " .. M:Status() .. ".")
        return
    end
    if (word == "wide" or word == "floor") and (arg == "on" or arg == "off") then
        M.db[word] = arg == "on"
        Draw()
        ns.say("sheet: " .. M:Status() .. ".")
        return
    end
    if word == "fades" and FADES[arg] then
        M.db.fades = arg
        Draw()
        ns.say("sheet: " .. M:Status() .. ".")
        return
    end
    if word == "shirt" and (arg == "show" or arg == "hide") then
        M.db.shirt = arg
        Tidy()
        ns.say("sheet: " .. M:Status() .. ".")
        return
    end
    if word == "text" then
        local pick = arg == "ellesmere" and "outline" or arg
        local known = false
        for _, s in ipairs(STYLES) do
            if s == pick then known = true end
        end
        if not known then
            ns.say("sheet: /pt sheet text clean | light | fira | outline | plain. Now: " .. TextStyle() .. ".")
            return
        end
        M.db.text = pick ~= "clean" and pick or nil
        ns.say("sheet: its text is " .. TEXT_WORD[pick] .. ", from the next /reload.")
        return
    end
    if word == "backdrop" and BACKDROP_WORD[arg] then
        M.db.backdrop = arg
        Draw()
        ns.say("sheet: behind your model, " .. BACKDROP_WORD[arg] .. ".")
        return
    end
    ns.say("sheet: " .. M:Status() .. ". /pt sheet | game | replace on|off | name first|full | picks on|off | backdrop talents|room|none | wide on|off | fades light|strong | floor on|off | scale 90 | zoom 30 | shirt show|hide | text clean|light|fira|outline|plain")
end

M.name = "Character window"
M.group = "world"
M.desc = "A character window of its own in place of the game's: your gear down both sides of your model with each piece's item level and enchant (or a red line where a piece that can take one has none), your stats, your gear sets and your titles, and the game's own tabs along the foot. Right-click a slot for what in your bags can go there. It sits on the left as the game's own windows do, with your class's talent art behind your model."
M.options = {
    { type = "toggle", label = "Open it in place of the game's character window", tip = "The C key, the menu button and the game window's own Character tab all bring this one up. Off, /pt sheet opens it.",
      get = function() return M.db.replace end, set = function(v) M.db.replace = v and true or false end },
    { type = "toggle", label = "Show your surname", tip = "Off, the window shows your first name alone, with your title.",
      get = function() return M.db.name == "full" end, set = function(v) M.db.name = v and "full" or nil; Draw() end },
    { type = "toggle", label = "Name the enchant to get", tip = "Where another add-on knows which enchant a slot should have, a missing one is named. Off, the line says Missing enchant.",
      hide = function() return not ns.EnchantPicks end,
      get = function() return M.db.picks == true end, set = function(v) M.db.picks = v and true or nil; Draw() end },
    { type = "slider", label = "Size (percent)", min = 70, max = 130, step = 5,
      get = function() return tonumber(M.db.scale) or 100 end, set = function(v) M.db.scale = v; Scale() end },
    { type = "choice", label = "Behind your model", values = BACKDROPS,
      tip = "talents: the panel of Forever's talent art for the tree you have put most points in. room: your class's dressing room. none: the plain window.",
      get = function() return M.db.backdrop end, set = function(v) M.db.backdrop = v; Draw() end },
    { type = "toggle", label = "Picture across the whole space", tip = "On, the picture spans the space from the gear on the left to the gear on the right, under a veil where the names are. Off, it sits behind your model alone.",
      get = function() return M.db.wide and true or false end, set = function(v) M.db.wide = v and true or false; Draw() end },
    { type = "choice", label = "Fades", values = FADE_LIST, tip = "light: thin fades, the picture at full strength. strong: wide fades and a dimmer picture, as it was.",
      get = function() return FADES[M.db.fades] and M.db.fades or "light" end, set = function(v) M.db.fades = v; Draw() end },
    { type = "toggle", label = "A floor and glow under your model", tip = "A soft shadow under your model and a faint glow in your class colour behind it.",
      get = function() return M.db.floor and true or false end, set = function(v) M.db.floor = v and true or false; Draw() end },
    { type = "slider", label = "Model zoom (percent)", min = 0, max = 85, step = 5,
      tip = "How far the model starts zoomed in. The mouse wheel over the model sets it too.",
      get = function() return math.floor(Zoom(M.db.zoom) * 100 + 0.5) end,
      set = function(v) M.db.zoom = Zoom(v / 100); if S.model then S.model.zoom = M.db.zoom; Call(S.model.SetPortraitZoom, S.model, S.model.zoom) end end },
    { type = "toggle", label = "Show the shirt slot", tip = "Off, it sits out of sight at the foot of the left column and comes into sight while Alt is held over its place.",
      get = function() return M.db.shirt == "show" end, set = function(v) M.db.shirt = v and "show" or "hide"; Tidy() end },
    { type = "choice", label = "Text", values = STYLES, tip = "clean: your EllesmereUI font, no outline. light: the same, the name and the figures in a light face. fira: that, with the rest in Fira Sans Medium. outline: your EllesmereUI font with its outline. plain: the game's font. A change shows after a /reload.",
      get = TextStyle, set = function(v) M.db.text = v ~= "clean" and v or nil end },
    { type = "button", label = "Open it", func = Open },
}

-- A frame on the screen that Shift-drag moves from anywhere on it, its words too, and that is never in the way: a click
-- meets it only while Shift is held out of a fight, and goes through to the game or what is under it otherwise. With `tip`
-- it says so to a pointer resting on it. `held` answers whether it is being dragged, which a Shift let go of early must
-- not break off. Gives back a function that looks again, for when it has been let go of.
local grips = {}
local function Grip(f, held, tip)
    local function Look()
        if (InCombatLockdown and InCombatLockdown()) or (not grips.fight and held()) then return end
        local shift = not grips.fight and IsShiftKeyDown() and true or false
        if f.SetMouseClickEnabled and f.SetMouseMotionEnabled then
            f:SetMouseMotionEnabled(shift or (tip ~= nil and not grips.fight))
            f:SetMouseClickEnabled(shift)
        else
            f:EnableMouse(shift)
        end
    end
    if tip then
        f:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
            GameTooltip:SetText(tip, 1, 1, 1)
            GameTooltip:Show()
        end)
        f:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    end
    grips[#grips + 1] = Look
    Look()
    return Look
end
grips.ev = CreateFrame("Frame")
for _, e in ipairs({ "MODIFIER_STATE_CHANGED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do grips.ev:RegisterEvent(e) end
grips.ev:SetScript("OnEvent", function(_, event)
    if event ~= "MODIFIER_STATE_CHANGED" then grips.fight = event == "PLAYER_REGEN_DISABLED" end      -- told just before the game locks some of them
    for _, look in ipairs(grips) do look() end
end)

-- The parts the trinket window and buttons are drawn with too, so that they look alike.
ns.kit = { C = C, Text = Text, Fill = Fill, Edge = Edge, SetCool = SetCool, QColor = QColor, Grip = Grip }

M._test = { TwoHander = TwoHander, Readable = Readable, C = C, Hex = Hex, FullName = FullName, WornDown = WornDown, DurabilityTip = DurabilityTip, RepairCost = RepairCost, Tree = Tree, S = S, Open = Open, Close = Close, Draw = Draw, StatItems = StatItems, WornSets = WornSets, SetTip = SetTip, PlaceWeapons = PlaceWeapons, BOSS_HIT = BOSS_HIT, SetItems = SetItems, TitleItems = TitleItems, EnchantLine = EnchantLine, Watch = Watch, HideFlyout = HideFlyout, Linger = Linger, LINGER = LINGER }
