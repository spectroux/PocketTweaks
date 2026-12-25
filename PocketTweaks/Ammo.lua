-- Ammo: a warning before the arrows or bullets run out.
--
-- A hunter can run out of arrows with nothing having said a word first: a count on a data bar is easy to miss.
--
-- For a character whose ranged slot holds a bow, a crossbow or a gun:
--   - a line near the top of the screen once the ammo in the ammo slot is under 200 (amber), red
--     under 50 and when it is out, with how long it lasts at the rate you have been shooting;
--   - the same line in red when the ammo slot is empty or holds the wrong kind (bullets with a
--     bow), naming what in your bags would do;
--   - the ammo in use goes on this character's Restock list (1000 to keep), so a merchant who sells
--     it tops you up; new ammo of the same kind takes its place there, and a change of kind (a bow
--     for a gun) takes it off. Take it off by hand and it stays off;
--   - at a merchant, a word when it sells better ammo than yours that you can use, or sells yours
--     while you are short and Restock is not buying it;
--   - going into a dungeon or a raid with under half of what you keep, a word in chat.
-- A sound plays once as the line turns red. A right-click puts the line away until the count
-- crosses the next mark or you stock up again; a left click prints the details. While you are
-- resting and Restock's own line already names the ammo, the amber line leaves it to Restock.
--
-- With the wrong kind in the ammo slot, or none (a new gun, say, with the arrows thrown away), words alone are
-- not much help. So, with nothing to shoot in the ammo slot:
--   - a merchant who sells ammo your weapon takes has the best of it you can use put on the Restock list and
--     bought there and then (Restock's cap and its own switch still rule);
--   - ammo of the right kind in the bags is put in the ammo slot for you, out of combat (/pt ammo load off).
--
-- The time left comes from your last 20 fights: the ammo used against the seconds in combat, once
-- a minute of fighting has been seen. Melee fights count too, so it is time as you fight.
--
--     /pt ammo                    the state and the details
--     /pt ammo low 200            the amber line from under this many
--     /pt ammo urgent 50          red, with the sound, from under this many
--     /pt ammo keep 1000          how many to keep on the Restock list
--     /pt ammo restock on | off   keep the ammo in use on the Restock list
--     /pt ammo load on | off      put ammo from the bags into an ammo slot that has none to shoot
--     /pt ammo sound on | off
--     /pt ammo y -265             where the line sits, from the top of the screen

local ADDON, ns = ...
local M = ns.Module("ammo", "Ammo: a warning before the arrows or bullets run out")

local E = type(Enum) == "table" and Enum or {}
local CLASSES = type(E.ItemClass) == "table" and E.ItemClass or {}
local WEAPONS = type(E.ItemWeaponSubclass) == "table" and E.ItemWeaponSubclass or {}
local PROJECTILE, WEAPON = CLASSES.Projectile or 6, CLASSES.Weapon or 2
local BOWS, GUNS, CROSSBOWS = WEAPONS.Bows or 2, WEAPONS.Guns or 3, WEAPONS.Crossbow or 18
local ARROW, BULLET = 2, 3                                  -- the Projectile subclasses
local KIND_WORD = { [ARROW] = "arrows", [BULLET] = "bullets" }
local RANGED_CLASSES = { HUNTER = true, ROGUE = true, WARRIOR = true }
local DEFAULT_LOW, DEFAULT_URGENT, DEFAULT_KEEP, DEFAULT_Y = 200, 50, 1000, -265
local FIGHTS, SHORTEST, MEASURED = 20, 3, 60                -- fights kept; shortest counted (s); fighting needed for a rate (s)
local SOUND = 8959                                          -- the raid warning
local RANK = { ok = 0, low = 1, urgent = 2, out = 3, none = 3, wrong = 3 }

local ev, line, label, hint
local Draw                                                  -- defined with the line; its click calls it
local state, grade, dismissed, shown, looked = {}, nil, nil, nil, false
local fight, wasInside, waiting = nil, false, {}
local tried, loading = {}, nil                              -- ammo this tried to load, and the one on its way in
local LOAD_TRIES, LOAD_GAP = 2, 2                           -- tries for one ammo; seconds between them

local function Num(v) return type(v) == "number" and ns.plain(v) end

local function Low() return math.max(0, math.floor(tonumber(M.db.low) or DEFAULT_LOW)) end
local function Urgent() return math.min(Low(), math.max(0, math.floor(tonumber(M.db.urgent) or DEFAULT_URGENT))) end
local function Keep() return math.max(1, math.floor(tonumber(M.db.keep) or DEFAULT_KEEP)) end

-- This character's record: the fights measured and the ammo put on the Restock list.
local function Me()
    local guid = UnitGUID("player")
    if type(guid) ~= "string" or not ns.plain(guid) then return nil end
    if type(M.db.chars) ~= "table" then M.db.chars = {} end
    local me = M.db.chars[guid]
    if type(me) ~= "table" then me = {}; M.db.chars[guid] = me end
    if type(me.fights) ~= "table" then me.fights = {} end
    return me
end

local function Name(id)
    local get = C_Item and C_Item.GetItemNameByID
    local ok, name = pcall(get or GetItemInfo, id)
    if ok and type(name) == "string" and name ~= "" then return name end
    if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    waiting[id] = true
    return "item " .. tostring(id)
end

local function Slot(name, fallback)
    if type(GetInventorySlotInfo) ~= "function" then return fallback end
    local ok, id = pcall(GetInventorySlotInfo, name)
    return ok and Num(id) and id or fallback
end

-- An item's class and subclass, from the game's data on this PC (no wait for the server).
local function Info(id)
    if not Num(id) then return end
    local get = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if type(get) ~= "function" then return end
    local r = { pcall(get, id) }
    if r[1] and Num(r[7]) and Num(r[8]) then return r[7], r[8] end
end

-- An item's level and the level it needs, or nil while the game has yet to send them.
local function Levels(id)
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not Num(id) or type(get) ~= "function" then return end
    local r = { pcall(get, id) }
    if r[1] and Num(r[5]) then return r[5], Num(r[6]) and r[6] or 0 end
    if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    waiting[id] = true
end

local function Usable(id)
    local ilvl, need = Levels(id)
    if not ilvl then return nil end
    local level = UnitLevel("player")
    if Num(level) and need > level then return false, ilvl end
    return true, ilvl
end

-- What the ranged weapon shoots: ARROW, BULLET or nil (none, a wand, a thrown weapon, not known yet).
local function WeaponKind()
    local id = GetInventoryItemID and GetInventoryItemID("player", Slot("RangedSlot", 18))
    if not Num(id) then return nil end
    local class, sub = Info(id)
    if class ~= WEAPON then return nil end
    if sub == BOWS then return ARROW, "bow" end
    if sub == CROSSBOWS then return ARROW, "crossbow" end
    if sub == GUNS then return BULLET, "gun" end
end

-- The ammo slot: the item, and how many of it the bags hold (the game counts them for the slot).
local function Equipped()
    local slot = Slot("AmmoSlot", 0)
    local id = GetInventoryItemID and GetInventoryItemID("player", slot)
    if not Num(id) then return nil, 0 end
    local n = GetInventoryItemCount and GetInventoryItemCount("player", slot)
    return id, Num(n) and n or 0
end

-- Ammo of one kind in the bags (a quiver or ammo pouch is a bag), by item.
local function InBags(kind)
    local out, C = {}, C_Container
    if type(C) ~= "table" or not (C.GetContainerNumSlots and C.GetContainerItemID) then return out end
    for bag = 0, tonumber(NUM_BAG_SLOTS) or 4 do
        local ok, n = pcall(C.GetContainerNumSlots, bag)
        for s = 1, (ok and Num(n)) and n or 0 do
            local id = C.GetContainerItemID(bag, s)
            if Num(id) then
                local class, sub = Info(id)
                if class == PROJECTILE and sub == kind then
                    local info = C.GetContainerItemInfo and C.GetContainerItemInfo(bag, s)
                    local count = type(info) == "table" and Num(info.stackCount) and info.stackCount or 1
                    out[id] = (out[id] or 0) + count
                end
            end
        end
    end
    return out
end

-- The best ammo in a list that this character can use, leaving one item out.
local function Best(list, except)
    local best, bestLevel
    for id, n in pairs(list) do
        if id ~= except and n > 0 then
            local ok, ilvl = Usable(id)
            if ok ~= false and (not best or (ilvl or 0) > bestLevel) then best, bestLevel = id, ilvl or 0 end
        end
    end
    return best
end

local function Look()
    local s = {}
    local _, class = UnitClass("player")
    if not RANGED_CLASSES[class] then return s end
    s.kind, s.weapon = WeaponKind()
    if not s.kind then return s end
    s.id, s.count = Equipped()
    if s.id then
        local c, sub = Info(s.id)
        s.wrong = c == PROJECTILE and sub ~= s.kind
    end
    if not s.id or s.wrong or s.count <= 0 then s.spare = Best(InBags(s.kind), s.id) end
    return s
end

local function Grade(s)
    if not s.kind then return nil end
    if s.wrong then return "wrong" end
    if not s.id then return "none" end
    if s.count <= 0 then return "out" end
    if s.count < Urgent() then return "urgent" end
    if s.count < Low() then return "low" end
    return "ok"
end

-------------------------------------------------------------------------------
-- How long it lasts
-------------------------------------------------------------------------------
local function Rate(me)
    local used, secs = 0, 0
    for _, f in ipairs(me and me.fights or {}) do used, secs = used + f[1], secs + f[2] end
    if secs < MEASURED or used <= 0 then return nil, secs end
    return used / secs, secs
end

local function Minutes(m)
    if m < 1 then return "under a minute" end
    m = math.floor(m + 0.5)
    return m .. (m == 1 and " minute" or " minutes")
end

local function Lasts(count)
    local rate = Rate(Me())
    if not rate then return "" end
    return (", about %s of fighting"):format(Minutes(count / rate / 60))
end

local function FightStarts()
    if not state.kind then return end
    local id, n = Equipped()
    fight = id and { id = id, n = n, at = GetTime() } or nil
end

local function FightEnds()
    local f, me = fight, Me()
    fight = nil
    if not (f and me and state.kind) then return end
    local id, n = Equipped()
    local secs = GetTime() - f.at
    if id ~= f.id or n > f.n or secs < SHORTEST then return end    -- other ammo, or more of it: not a fight's use
    me.fights[#me.fights + 1] = { f.n - n, secs }
    while #me.fights > FIGHTS do table.remove(me.fights, 1) end
end

-------------------------------------------------------------------------------
-- The Restock list
-------------------------------------------------------------------------------
local function Restocking()
    local r = ns.mods.restock
    return M.db.restock ~= false and r and r.on and ns.restockList ~= nil
end

local function Unseed(me, why)
    local R, old = ns.restockList, me and me.seeded
    if not old then return end
    me.seeded = nil
    if R and R.Want(old.id) then
        R.Set(old.id, 0)
        if why then ns.say(("ammo: %s is off the Restock list, %s."):format(Name(old.id), why)) end
    end
end

-- Keeps the ammo in use on this character's Restock list.
local function Seed(s)
    local me, R = Me(), ns.restockList
    if not (me and R and Restocking() and s.kind) then return end
    local old = me.seeded
    if old and old.kind ~= s.kind then
        Unseed(me, ("since your %s takes %s"):format(s.weapon or "weapon", KIND_WORD[s.kind]))
        old = nil
    end
    if not s.id or s.wrong or (old and old.id == s.id) then return end
    local c, sub = Info(s.id)
    if c ~= PROJECTILE or sub ~= s.kind then return end
    local carry = old and R.Want(old.id)
    if carry then R.Set(old.id, 0) end
    me.seeded = { id = s.id, kind = s.kind }
    if R.Want(s.id) then return end                            -- already there, at a count of your own
    R.Set(s.id, carry or Keep())
    local who = me.name or UnitName("player")
    ns.say(("ammo: %s is on %s's Restock list, %d to keep%s, so a merchant who sells it tops you up. /pt ammo restock off to stop that."):format(
        Name(s.id), (type(who) == "string" and ns.plain(who)) and who or "this character", R.Want(s.id) or Keep(), old and (", in place of " .. Name(old.id)) or ""))
end

-- Puts an ammo on the Restock list as the one in use, before it is in the slot (a merchant sells it and the
-- slot has nothing to shoot). One taken off the list by hand since stays off, as with Seed.
local function Adopt(id, kind)
    local me, R = Me(), ns.restockList
    if not (me and R) then return false end
    local old = me.seeded
    if old and old.id == id then return R.Want(id) ~= nil end
    local carry = old and R.Want(old.id)
    if carry then R.Set(old.id, 0) end
    me.seeded = { id = id, kind = kind }
    if not R.Want(id) then R.Set(id, carry or Keep()) end
    return true
end

-------------------------------------------------------------------------------
-- Loading the slot
-------------------------------------------------------------------------------
local function Empty(s) return s.kind ~= nil and (s.wrong or not s.id or s.count <= 0) end

-- With nothing to shoot in the ammo slot and ammo of the right kind in the bags, puts that in. Not in a
-- fight (the game may refuse an addon there), and only so many times for one ammo: if the game will not
-- do it, the line still says which to right-click.
local function Load(s)
    if M.db.load == false or not (Empty(s) and s.spare) then return end
    if InCombatLockdown and InCombatLockdown() then return end
    local equip = (C_Item and C_Item.EquipItemByName) or EquipItemByName
    if type(equip) ~= "function" or ns.Refused("EquipItemByName") then return end
    local t, now = tried[s.spare], GetTime()
    if t and (t.n >= LOAD_TRIES or now - t.at < LOAD_GAP) then return end
    tried[s.spare] = { n = (t and t.n or 0) + 1, at = now }
    loading = s.spare
    pcall(equip, s.spare)
end

-- Called with each look: says so once the ammo this loaded is in, and forgets its tries once the slot is right.
local function Loaded(s)
    if Empty(s) or not s.kind then return end
    if loading and s.id == loading then ns.say(("ammo: %s is in the ammo slot."):format(Name(s.id))) end
    loading = nil
    if next(tried) then tried = {} end
end

-------------------------------------------------------------------------------
-- The line
-------------------------------------------------------------------------------
local function Text(g, s)
    local kind = KIND_WORD[s.kind]
    local spare = s.spare and (": right-click the %s in your bags"):format(Name(s.spare)) or ""
    if g == "wrong" then
        return ("Your %s takes %s, and %s is in the ammo slot%s"):format(s.weapon or "weapon", kind, Name(s.id), spare)
    elseif g == "none" then
        return s.spare and ("No %s in the ammo slot%s"):format(kind, spare) or ("Out of %s"):format(kind)
    elseif g == "out" then
        return ("Out of %s%s"):format(kind, spare)
    end
    return ("%s: %d left%s"):format(Name(s.id), s.count, Lasts(s.count))
end

local function Resting()
    local r = IsResting and IsResting()
    return ns.plain(r) and r and true or false
end

-- Restock's own line already names this ammo (in a city or an inn): the amber line leaves it to that.
local function RestockSaysIt(s)
    local R = ns.restockList
    local said = R and R.Showing and R.Showing()
    return type(said) == "string" and s.id ~= nil and Resting() and said:find(Name(s.id), 1, true) ~= nil
end

-- Its usual place, for the column of lines that make room for each other; none once you have set your own.
local function Home() return not tonumber(M.db.y) and DEFAULT_Y or nil end

local function Place()
    if not line then return end
    line:ClearAllPoints()
    line:SetPoint("TOP", UIParent, "TOP", 0, tonumber(M.db.y) or DEFAULT_Y)
    ns.Stack("top", line, Home)
end

local function BuildLine()
    if line then return end
    line = CreateFrame("Button", "PocketTweaksAmmo", UIParent)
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
    hint:SetText("click for the details, right-click to put it away")
    line:SetScript("OnClick", function(_, button)
        if button == "RightButton" then
            dismissed = grade
            Draw()
        else
            M:Command("")
        end
    end)
    line:Hide()
end

function Draw()
    local text
    if M.on and grade and grade ~= "ok" and not (dismissed and RANK[grade] <= RANK[dismissed])
       and not (grade == "low" and RestockSaysIt(state)) then
        text = Text(grade, state)
    end
    shown = text
    if not text then
        if line then line:Hide() end
        return
    end
    BuildLine()
    label:SetText(text)
    if grade == "low" then label:SetTextColor(1, 0.82, 0.2) else label:SetTextColor(1, 0.3, 0.25) end
    line:SetWidth(math.max(360, (label:GetStringWidth() or 340) + 20))
    line:Show()
end

local function Update()
    state = M.on and Look() or {}
    if M.on then
        Seed(state)
        Loaded(state)
        Load(state)
    end
    local g = Grade(state)
    if g ~= grade then
        if not g or g == "ok" or (grade and RANK[g] < RANK[grade]) then dismissed = nil end   -- better than when put away: it speaks afresh
        if g and RANK[g] > RANK[grade or "ok"] then
            if looked and g ~= "low" and M.db.sound ~= false then pcall(PlaySound, (SOUNDKIT and SOUNDKIT.RAID_WARNING) or SOUND, "Master") end
        end
        grade = g
    end
    looked = true
    Draw()
end

-------------------------------------------------------------------------------
-- Merchants and dungeons
-------------------------------------------------------------------------------
local function AtMerchant()
    if not M.on then return end
    Update()
    local s = state
    if not s.kind or type(GetMerchantNumItems) ~= "function" then return end
    local n = GetMerchantNumItems()
    if not Num(n) then return end
    local mine = (s.id and not s.wrong) and s.id or s.spare
    local mineOk, mineLevel
    if mine then mineOk, mineLevel = Usable(mine) end
    local sellsMine, better, betterLevel, betterNeeds
    local sold, soldLevel, sells = nil, nil, {}                  -- the best this merchant sells that you can use; all it sells
    for i = 1, n do
        local id = GetMerchantItemID and GetMerchantItemID(i)
        if Num(id) then
            local class, sub = Info(id)
            if class == PROJECTILE and sub == s.kind then
                if id == mine then sellsMine = true end
                sells[id] = true
                local ok, ilvl = Usable(id)
                if ok and (not sold or ilvl > soldLevel) then sold, soldLevel = id, ilvl end
                if ok and id ~= mine and (not mine or (mineOk ~= nil and ilvl > mineLevel)) and (not better or ilvl > betterLevel) then
                    local _, need = Levels(id)
                    better, betterLevel, betterNeeds = id, ilvl, need
                end
            end
        end
    end
    local R = ns.restockList
    -- Nothing to shoot in the slot. Ammo in the bags comes first: it is loaded, and topped up if this
    -- merchant sells it. The right kind in the slot with none left is Restock's already, if sold here. Else
    -- the best the merchant sells that you can use goes on the Restock list and is bought now.
    if Empty(s) and sold and Restocking() and R.Buying and R.Buying() and R.BuyNow then
        local held = (s.id and not s.wrong) and s.id or nil
        local pick
        if s.spare then
            if sells[s.spare] then pick = s.spare end
        elseif not (held and sells[held]) then
            pick = sold
        end
        if pick and Adopt(pick, s.kind) then
            ns.say(("ammo: no %s for your %s, so %s goes on the Restock list (%d to keep) and is bought here."):format(
                KIND_WORD[s.kind], s.weapon or "weapon", Name(pick), R.Want(pick) or Keep()))
            R.BuyNow()
            return
        end
    end
    if better then
        if mine then
            ns.say(("ammo: this merchant sells %s%s, better than your %s. Buy some, then right-click it in your bags to use it."):format(
                Name(better), (betterNeeds and betterNeeds > 1) and (" (level " .. betterNeeds .. ")") or "", Name(mine)))
        else
            ns.say(("ammo: this merchant sells %s. Buy some, then right-click it in your bags to use it."):format(Name(better)))
        end
    end
    local restockBuys = Restocking() and R.Want(mine or 0) and R.Buying and R.Buying()
    if sellsMine and not restockBuys and mine == s.id and s.count < Keep() then
        ns.say(("ammo: this merchant sells your %s, and you have %d."):format(Name(mine), s.count))
    end
end

local function Inside()
    if type(IsInInstance) ~= "function" then return false end
    local ok, inside, kind = pcall(IsInInstance)
    if not ok or not (ns.plain(inside) and ns.plain(kind)) then return false end
    return kind == "party" or kind == "raid"
end

local function Entered()
    local inside = Inside()
    if inside and not wasInside and M.on then
        local s = state
        if s.kind and s.id and not s.wrong and s.count < Keep() / 2 then
            ns.say(("ammo: %d %s left as you go in%s, and no merchant inside."):format(s.count, Name(s.id), Lasts(s.count)))
        end
    end
    wasInside = inside
end

-------------------------------------------------------------------------------
local FREQUENT = { "BAG_UPDATE_DELAYED", "UNIT_INVENTORY_CHANGED", "PLAYER_EQUIPMENT_CHANGED", "PLAYER_REGEN_DISABLED",
                   "PLAYER_REGEN_ENABLED", "MERCHANT_SHOW", "PLAYER_UPDATE_RESTING", "PLAYER_LEVEL_UP", "GET_ITEM_INFO_RECEIVED" }

-- Only a class that can shoot hears the bags and the fights.
local function Listen()
    if not ev then return end
    local _, class = UnitClass("player")
    for _, e in ipairs(FREQUENT) do
        if M.on and RANGED_CLASSES[class] then pcall(ev.RegisterEvent, ev, e) else ev:UnregisterEvent(e) end
    end
end

local function OnEvent(_, event, arg)
    if event == "UNIT_INVENTORY_CHANGED" and arg ~= "player" then return end
    if event == "GET_ITEM_INFO_RECEIVED" then
        if not waiting[arg] then return end
        waiting[arg] = nil
    end
    if event == "PLAYER_LOGIN" then Listen() end
    if event == "PLAYER_REGEN_DISABLED" then FightStarts() return end
    if event == "PLAYER_REGEN_ENABLED" then FightEnds() end
    if event == "MERCHANT_SHOW" then
        C_Timer.After(1, function()                     -- after Restock has bought what it buys
            local ok, err = pcall(AtMerchant)
            if not ok then M.err = tostring(err) end
        end)
        return
    end
    Update()
    if event == "PLAYER_ENTERING_WORLD" then Entered() end
end

function M:Init()
    if type(M.db.chars) ~= "table" then M.db.chars = {} end
    ev = CreateFrame("Frame")
    ev:RegisterEvent("PLAYER_LOGIN")
    ev:RegisterEvent("PLAYER_ENTERING_WORLD")
    ev:SetScript("OnEvent", function(...)
        local ok, err = pcall(OnEvent, ...)
        if not ok then M.err = tostring(err) end
    end)
    if IsLoggedIn and IsLoggedIn() then Listen() end
end

function M:Toggled()
    Listen()
    if not M.on then dismissed = nil end
    Update()
end

function M:Status()
    local _, class = UnitClass("player")
    if not RANGED_CLASSES[class] then return "idle, this class shoots no ammo" end
    local s = M.on and state or Look()
    if not s.kind then return "idle, no bow, crossbow or gun in the ranged slot" end
    local g = Grade(s)
    local now
    if g == "ok" or g == "low" or g == "urgent" then
        now = ("%s %d in the ammo slot%s"):format(Name(s.id), s.count, Lasts(s.count))
    else
        now = Text(g, s)
    end
    local R, me = ns.restockList, Me()
    local kept = (Restocking() and me and me.seeded and R.Want(me.seeded.id)) and ("; Restock keeps %d"):format(R.Want(me.seeded.id)) or ""
    return ("%s; amber under %d, red under %d%s"):format(now, Low(), Urgent(), kept)
end

function M:Command(rest)
    local word, arg = (rest or ""):lower():match("^(%S*)%s*(%S*)")
    local n = tonumber(arg)
    if word == "low" and n then
        M.db.low = math.max(0, math.floor(n)); Update()
        ns.say(("ammo: amber under %d."):format(Low()))
    elseif word == "urgent" and n then
        M.db.urgent = math.max(0, math.floor(n)); Update()
        ns.say(("ammo: red under %d%s."):format(Urgent(), Urgent() < math.floor(n) and " (no more than the amber mark)" or ""))
    elseif word == "keep" and n and n >= 1 then
        M.db.keep = math.floor(n)
        local me, R = Me(), ns.restockList
        if me and me.seeded and R and R.Want(me.seeded.id) then R.Set(me.seeded.id, Keep()) end
        ns.say(("ammo: keeps %d on the Restock list."):format(Keep()))
    elseif word == "restock" and (arg == "on" or arg == "off") then
        M.db.restock = arg == "on"
        if arg == "off" then Unseed(Me()) end
        Update()
        ns.say("ammo: " .. (arg == "on" and "the ammo in use is kept on the Restock list." or "the ammo is off the Restock list, and stays off."))
    elseif word == "load" and (arg == "on" or arg == "off") then
        M.db.load = arg == "on"
        tried, loading = {}, nil
        Update()
        ns.say("ammo: " .. (arg == "on" and "ammo in your bags is put into an ammo slot that has none to shoot."
            or "the ammo slot is left to you."))
    elseif word == "sound" and (arg == "on" or arg == "off") then
        M.db.sound = arg == "on"
        ns.say("ammo: the sound is " .. arg .. ".")
    elseif word == "y" and n then
        M.db.y = math.floor(n); Place()
        ns.say("ammo: the line sits " .. -M.db.y .. " from the top.")
    else
        ns.say("ammo: " .. M:Status() .. ".")
        local rate, secs = Rate(Me())
        if rate then
            print(("  %.0f a minute of fighting, from your last %d fights (%s)"):format(rate * 60, #Me().fights, Minutes(secs / 60)))
        elseif state.kind then
            print(("  how long it lasts shows after a minute of fighting (%d seconds so far)"):format(math.floor(secs or 0)))
        end
        print("  /pt ammo low <n> | urgent <n> | keep <n> | restock on|off | load on|off | sound on|off | y <offset>")
    end
end

M.name = "Ammo reminder"
M.desc = "For a bow, crossbow or gun: a line near the top of the screen once the ammo runs low (amber), red with a sound when nearly out, out, or the wrong kind for the weapon, with how long it lasts at the rate you shoot. The ammo in use goes on your Restock list, so a merchant who sells it tops you up, and a merchant who sells better ammo you can use says so. With nothing to shoot in the ammo slot, a merchant's ammo for your weapon is bought and ammo in your bags is put in the slot for you."
M.options = {
    { type = "slider", label = "Amber line when under", min = 0, max = 1000, step = 25, tip = "The line comes up once the ammo in the ammo slot is under this many.",
      get = Low, set = function(v) M.db.low = v; Update() end },
    { type = "slider", label = "Red, with a sound, when under", min = 0, max = 500, step = 10, tip = "Never more than the amber mark. Empty, out, or the wrong kind of ammo is always red.",
      get = Urgent, set = function(v) M.db.urgent = v; Update() end },
    { type = "toggle", label = "Sound as the line turns red", tip = "The raid warning, once each time it gets worse.",
      get = function() return M.db.sound ~= false end, set = function(on) M.db.sound = on and true or false end },
    { type = "toggle", label = "Keep the ammo in use on the Restock list", tip = "So any merchant who sells it tops you up, within Restock's spending cap. New ammo of the same kind takes its place.",
      get = function() return M.db.restock ~= false end,
      set = function(on) M.db.restock = on and true or false; if not on then Unseed(Me()) end; Update() end },
    { type = "slider", label = "How many to keep (Restock)", min = 200, max = 3000, step = 100,
      get = Keep, set = function(v) M:Command("keep " .. v) end },
    { type = "toggle", label = "Load the ammo slot from the bags", tip = "With no ammo your weapon can shoot in the ammo slot (empty, out, or the wrong kind), the best of the right kind in your bags is put in, out of combat.",
      get = function() return M.db.load ~= false end,
      set = function(on) M.db.load = on and true or false; tried, loading = {}, nil; Update() end },
    { type = "header", label = "Less often needed" },
    { type = "slider", label = "Line: distance from the top", min = 0, max = 800, step = 5,
      get = function() return -(tonumber(M.db.y) or DEFAULT_Y) end, set = function(v) M.db.y = -v; Place() end },
}

M._test = { Update = Update, Draw = Draw, Shown = function() return shown end, Grade = function() return grade end,
            Dismiss = function() dismissed = grade; Draw() end, Frame = function() return ev end }
