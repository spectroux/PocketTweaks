-- What the Trinkets tweak knows of the world. Data only.
--
--   places     the kinds of land a trinket's tooltip names, each with its zones, dungeons, raids and towns
--   wings      a raid whose rooms are kinds of land of their own
--   types      the game's creature types by number
--   names      kinds the game may not name: told by a word in the enemy's name, where the name can be read
--   instances  what a dungeon or raid is full of, for where the game hides the target
--   encounters, bosses   what a boss is, by the fight's name or number
--   lowMana    raids where little mana comes from the group
--   order      the order a raid's bosses are usually fought in
--   rooms      the room each raid boss is fought in, by the name the game shows for it
--   classes    scored lists by class and spec: empty here (see the end of the file)
--
-- Where the places come from: a community biome guide of December 2026, checked against the game's own tables
-- (AreaGroupMember, WMOAreaTable) for build 1.60.1 on wago.tools. Enemy names and what a dungeon is full of are
-- Classic knowledge and may differ on Forever.

local ns = PocketTweaks

ns.TrinketData = {
    -- The kinds of land a trinket's tooltip names, each with its zones, dungeons, raids and towns.
    places = {
        forest = {      -- "Forest and Grassland areas"
            "Arathi Highlands", "Ashenvale", "Azshara", "Darkshore", "Darkspear Islands", "Dun Morogh", "Duskwood",
            "Dustwallow Marsh", "Eastern Plaguelands", "Elwynn Forest", "Felwood", "Feralas", "Hillsbrad Foothills",
            "Loch Modan", "Moonglade", "Mount Hyjal", "Mulgore", "Redridge Mountains", "Riverglades", "Shen'dralas",
            "Silverpine Forest", "Stonetalon Mountains", "Stranglethorn Vale", "Swamp of Sorrows", "Teldrassil",
            "Thalanaar", "The Hinterlands", "Tirisfal Glades", "Un'Goro Crater", "Western Plaguelands", "Westfall",
            "Wetlands", "Winterspring", "Zephras Isle",
            "Hyjal Summit",
            "Alterac Valley", "Arathi Basin", "Blackmaw Hold", "Booty Bay", "Darnassus", "Dire Maul",
            "Excavation Site: Wetlands", "Gilneas", "Krol'dok Stronghold", "Ruins of Gilneas", "Shadowfang Keep",
            "Stormwind City", "The Shaper's Terrace", "Valanaar", "Warsong Gulch", "Zul'Gurub",
        },
        marsh = {       -- "Marsh and Swamp areas"
            "Darkshore", "Dustwallow Marsh", "Feralas", "Riverglades", "Swamp of Sorrows", "Un'Goro Crater", "Wetlands",
            "Excavation Site: Wetlands", "Maraudon", "The Drowned City", "The Shaper's Terrace",
            "The Temple of Atal'Hakkar", "Sunken Temple", "Wailing Caverns",
        },
        wasteland = {
            "Badlands", "Blasted Lands", "Burning Steppes", "Deadwind Pass", "Desolace", "Durotar", "Eastern Plaguelands",
            "Felwood", "Searing Gorge", "Shen'dralas", "Silithus", "Silverpine Forest", "Tanaris", "The Barrens",
            "Tirisfal Glades", "Western Plaguelands", "Westfall",
            "Orgrimmar", "Razorfen Downs", "Razorfen Kraul", "Ruins of Lordaeron", "Stratholme", "Undercity", "Zul'Farrak",
        },
        haunted = {
            "Deadwind Pass", "Duskwood", "Eastern Plaguelands", "Felwood", "Shen'dralas", "Silverpine Forest",
            "Swamp of Sorrows", "Tirisfal Glades", "Western Plaguelands",
            "Dire Maul", "Gilneas", "Maraudon", "Naxxramas", "Razorfen Downs", "Ruins of Gilneas", "Ruins of Lordaeron",
            "Scarlet Monastery", "Scholomance", "Shadowfang Keep", "Stratholme", "The Drowned City", "The Hall of Thanes",
            "The Temple of Atal'Hakkar", "Sunken Temple", "Undercity", "Zul'Farrak", "Zul'Gurub", "Manor Mistmantle",
            "The Barrow Deeps",
        },
        mountain = {
            "Alterac Mountains", "Arathi Highlands", "Azshara", "Badlands", "Burning Steppes", "Deadwind Pass",
            "Dun Morogh", "Hillsbrad Foothills", "Loch Modan", "Mount Hyjal", "Mulgore", "Redridge Mountains",
            "Searing Gorge", "Stonetalon Mountains", "Stranglethorn Vale", "The Barrens", "The Hinterlands",
            "Thousand Needles", "Winterspring", "Zephras Isle", "Hyjal Summit",
            "Alterac Valley", "Arathi Basin", "Blackmaw Hold", "Blackrock Mountain", "Krol'dok Stronghold", "Thunder Bluff",
        },
        snow = { "Alterac Mountains", "Dun Morogh", "Winterspring", "Alterac Valley" },
        desert = {
            "Badlands", "Blasted Lands", "Desolace", "Durotar", "Silithus", "Tanaris", "The Barrens", "Thousand Needles",
            "Ahn'Qiraj", "Gates of Ahn'Qiraj", "Orgrimmar", "Ruins of Ahn'Qiraj", "Temple of Ahn'Qiraj", "Uldaman", "Zul'Farrak",
        },
        stronghold = {  -- "Strongholds and Cities"
            "Ahn'Qiraj", "Alcaz Prison", "Blackfathom Deeps", "Blackmaw Hold", "Blackrock Depths", "Blackrock Mountain",
            "Blackrock Spire", "Blackwing Lair", "Booty Bay", "City of Dalaran", "Dalaran", "Manor Mistmantle", "Darnassus", "Dire Maul", "Everlook",
            "Gadgetzan", "Gates of Ahn'Qiraj", "Gilneas", "Gnomeregan", "Ironforge", "Krol'dok Stronghold", "Naxxramas",
            "Orgrimmar", "Razorfen Downs", "Razorfen Kraul", "Ruins of Ahn'Qiraj", "Ruins of Gilneas", "Ruins of Lordaeron",
            "Scarlet Monastery", "Scholomance", "Shadowfang Keep", "Stormwind City", "Stratholme", "Temple of Ahn'Qiraj",
            "The Deadmines", "The Drowned City", "The Hall of Thanes", "The Stockade", "The Temple of Atal'Hakkar",
            "Sunken Temple", "Thunder Bluff", "Uldaman", "Undercity", "Valanaar", "Warsong Gulch", "Zul'Farrak", "Zul'Gurub",
        },
        underground = { -- "Cavernous or Underground areas"
            "Alcaz Prison", "Blackmaw Hold", "Blackrock Depths", "Blackrock Spire", "Blackwing Lair", "Gnomeregan",
            "Ironforge", "Maraudon", "Molten Core", "Onyxia's Lair", "Ragefire Chasm", "The Deadmines",
            "The Hall of Thanes", "The Stockade", "Uldaman", "Undercity", "Wailing Caverns", "The Barrow Deeps",
        },
        volcanic = {    -- from the sim's own table of zones; the guide has no such list
            "Burning Steppes", "Searing Gorge", "Blackrock Mountain", "Blackrock Depths", "Blackrock Spire",
            "Blackwing Lair", "Ironforge", "Molten Core", "Onyxia's Lair",
        },
    },

    -- A raid whose rooms are kinds of land of their own: each room by the name the game shows for it, in place of the
    -- raid's own kinds above. A room that is not here counts as the raid does.
    wings = {
        ["The Barrow Deeps"] = {
            ["The Barrow Deeps"] = { "haunted", "underground" },
            ["Blackmaw Den"] = { "forest", "marsh" },
            ["Fungi Forest"] = { "forest", "marsh" },
            ["Lair of the Seer"] = { "forest", "marsh" },
            ["Silken Hollow"] = { "marsh" },
            ["Lucent Grotto"] = { "snow", "underground" },
            ["Shimmering Cavern"] = { "snow", "underground" },
            ["Seat of the Raven"] = { "snow", "stronghold", "underground" },
            ["Vor'danaar Prison"] = { "wasteland", "stronghold", "underground" },
            ["Prison of Desire"] = { "wasteland", "stronghold", "underground" },
            ["Enfeeblement Chamber"] = { "wasteland", "stronghold", "underground" },
            ["Vault of Chains"] = { "wasteland", "stronghold", "underground" },
            ["The Shadow Expanse"] = {},
        },
    },

    -- The enemy's kind, from the number the game gives a creature's type (Classic's numbers). A type
    -- with a name of its own that is not here counts under that name in small letters, so a client
    -- that calls a furbolg a "Furbolg" needs nothing added.
    types = { [1] = "beast", [2] = "dragonkin", [3] = "demon", [4] = "elemental", [5] = "giant", [6] = "undead",
              [7] = "humanoid", [9] = "mechanical" },
    -- Kinds the game may not name at all: told by a word in the enemy's name, where the name can be read.
    names = {
        furbolg = { "furbolg", "deadwood", "winterfall", "thistlefur", "foulweald", "blackwood", "gnarlpine", "barkskin", "blackmaw", "tangleclaw" },
        naga = { "naga", "wrathtail", "spitelash", "daggerspine", "strashaz", "slitherblade", "blindlight", "hatecrest",
                 "myrmidon", "siren", "sea witch" },
        satyr = { "satyr", "jadefire", "haldarr", "legashi", "xavian", "bleakheart", "putridus", "felmusk", "hatefury" },
    },

    -- What a dungeon or raid is full of. A dungeon gets one pair for the whole run from this and its
    -- kind of land, and inside a raid the game is likely to hide the target's kind from
    -- addons, so this stands in. Hyjal Summit and The Barrow Deeps are left out on purpose: each holds
    -- several kinds. Hyjal has undead (Kathris, and the ghouls and banshees
    -- of the Time-Lost Battalion) among night elves, elementals and giants, and the Barrow Deeps has undead ghosts,
    -- furbolgs, satyrs, spiders and elementals. The target says which; /pt trinkets enemy where it cannot.
    -- The game calls the upper half of Blackrock Spire a raid: Trinkets.lua scores it as a dungeon all the same.
    -- Blackrock Spire: the upper half is dragonkin and Blackhand orcs, the lower half has none, and
    -- Classic gives both one name. Counting the lower half as dragonkin costs little. A dungeon of mixed kinds (the Sunken Temple, Dire Maul, Scarlet
    -- Monastery) has no row: /pt trinkets enemy says it there, and is kept for that dungeon.
    instances = {
        ["Blackrock Spire"] = { "dragonkin" },
        ["Upper Blackrock Spire"] = { "dragonkin" },    -- should Forever name the halves apart (a check)
        ["Onyxia's Lair"] = { "dragonkin" },
        ["Blackwing Lair"] = { "dragonkin" },
        ["Scholomance"] = { "undead" },
        ["Stratholme"] = { "undead" },
        ["Naxxramas"] = { "undead" },
        ["Razorfen Downs"] = { "undead" },
    },
    -- A boss fight by the name the game gives it, where the boss is another kind than its dungeon.
    encounters = {
        ["Onyxia"] = { "dragonkin" },
    },
    -- A raid boss by its encounter number: a raid hides the boss's kind from add-ons, so it comes from here. Both Kathris
    -- encounters are fought on Kathris (undead), Nythus is a dragonkin. The Time-Lost Battalion is a quarter dragonkin
    -- (Astraea), too little to change the pair.
    bosses = {
        [3345] = { "undead" },      -- Gharalis the Abyssal, fought on Kathris
        [3346] = { "undead" },      -- Kathris the Haunted
        [3348] = { "dragonkin" },   -- Nythus the Dreambound
        [1084] = { "dragonkin" },   -- Onyxia
    },
    -- Raids where little mana comes from the group: a raid for ten. A trinket can turn on "lowmana" there.
    lowMana = { "The Barrow Deeps" },
    -- The order a raid's bosses are usually fought in, so the pair for the next one can go on as the last one dies,
    -- from the first run. A common order as of December 2026: /pt trinkets order sets another, and what is pulled
    -- after what is learnt and counts before this.
    -- Each row is the fight's number and the boss's name; the game's own name for a fight can differ and is learnt at the pull.
    order = {
        ["Hyjal Summit"] = {
            { id = 3337, name = "Bandalar" },
            { id = 3338, name = "Old Gloomlurker" },
            { id = 3345, name = "Gharalis the Abyssal" },
            { id = 3346, name = "Kathris the Haunted" },
            { id = 3344, name = "Ancient of Decay" },
            { id = 3339, name = "Time-Lost Battalion" },
            { id = 3340, name = "Sylvestris Dusksong" },
            { id = 3341, name = "Anara Chillwind" },
            { id = 3342, name = "Elder Minderel" },
            { id = 3343, name = "Tracker Stillwind" },
            { id = 3347, name = "Council of Thorns" },
            { id = 3348, name = "Nythus the Dreambound" },
            { id = 3349, name = "The Wild King" },
        },
        ["The Barrow Deeps"] = {
            { id = 3483, name = "Well of Sorrow" },
            { id = 3489, name = "Khalith the Dreadspinner" },
            { id = 3491, name = "Chillhowl" },
            { id = 3484, name = "Amethrax" },
            { id = 3486, name = "Elder Tangleclaw" },
            { id = 3485, name = "Ravus and Darlissa" },
            { id = 3487, name = "Del'lynar Songwood" },
            { id = 3490, name = "Sonya Darkhallow" },
            { id = 3488, name = "Umbrinoth" },
        },
    },

    -- The room a raid boss is fought in, by the name the game shows there (the sub-zone), with the fight's number.
    -- English names, as noted at real pulls in December 2026; another language's client learns its own at each pull,
    -- and so do the bosses not here. Open ground that carries only the raid's name is left out: no room tells those apart.
    rooms = {
        ["Hyjal Summit"] = {
            ["The Rootspire"] = { 3337 },           -- Bandalar
            ["The Sunken Monolith"] = { 3345 },     -- Gharalis the Abyssal
            ["Burial Chamber"] = { 3346 },          -- Kathris the Haunted
            ["Verdant Labyrinth"] = { 3340 },       -- Sylvestris Dusksong
            ["Southern Peaks"] = { 3343 },          -- Tracker Stillwind
            ["Emerald Antechamber"] = { 3348 },     -- Nythus the Dreambound
            ["Dreambound Pinnacle"] = { 3349 },     -- The Wild King
        },
        ["The Barrow Deeps"] = {
            ["Fungi Forest"] = { 3483 },            -- Well of Sorrow
            ["Silken Hollow"] = { 3489 },           -- Khalith the Dreadspinner
            ["Shimmering Cavern"] = { 3491 },       -- Chillhowl
            ["Lair of the Seer"] = { 3486 },        -- Elder Tangleclaw
            ["Prison of Desire"] = { 3485 },        -- Ravus and Darlissa
            ["Enfeeblement Chamber"] = { 3487 },    -- Del'lynar Songwood
            ["Seat of the Raven"] = { 3490 },       -- Sonya Darkhallow
            ["Vault of Chains"] = { 3488 },         -- Umbrinoth
        },
    },

    -- A class's scored lists: none ship here. Another add-on may add one (see Trinkets.lua's header):
    --   classes.MAGE = { specs = { { key = "frost", name = "Frost", spell = 12345 }, { key = "arcane", name = "Arcane" } },
    --                    lists = { arcane = { { id = 1, name = "A trinket", score = 100, raid = 90, when = { undead = 130 },
    --                                           group = "worn one at a time", use = true } } } }
    classes = {},
}
