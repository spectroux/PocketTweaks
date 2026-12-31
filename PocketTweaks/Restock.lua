-- Restock: keeps chosen items topped up at merchants, with a list for each character.
--
-- Each character has its own list of items and how many of each to keep in the bags. When a
-- merchant opens and sells something on the list that you are short of, the difference is bought.
--
-- A mage gets Rune of Teleportation at level 20 and Rune of Portals at level 40, ten of each, put
-- on the list once. Take one off and it stays off. Arcane Powder goes on the same way, twenty
-- of it, once the mage knows Arcane Brilliance, its only use (learnt at 56 on Forever).
--
-- What it will not do:
--     spend more in one visit than the cap (5g unless you change it), or more than you have
--     buy anything priced in tokens or other currencies
--     buy while you hold Shift as the merchant opens
--     count the bank: only what is in your bags
--
-- An item sold several at a time (five for one price) is bought in whole lots, so you can end a
-- little over the number you asked for. The chat line reports what actually arrived, counted from
-- your bags a moment later.
--
-- Forever refuses some calls to addons that retail allows. If it refuses a purchase made as the
-- merchant opens, the tweak stops trying and the state line says to use the Buy now button, which
-- acts on your own click.
--
-- The reminder: while you are resting, which is any city or inn, a line near the top of the
-- screen names what you hold less than half of ("Restock: Rune of Portals 3/10"). It goes once you
-- are back to half or leave, a right-click dismisses it until you next come to rest or run low
-- again, and a left click prints the list. Your bags are only looked at while you are resting.
--
-- Water and food that step up (ns.ConsumeBest): a vendor's water or plain food on the list stands for its kind. At a merchant the best
-- water (or food) it sells that you can use is bought, and what you hold of any water still worth half of the best
-- for your level counts towards the number kept. So Ice Cold Milk listed at 5 becomes Melon Juice at 15 and
-- Sweet Nectar at 25 with no change to the list, and a merchant who sells only water you have outgrown is left
-- alone. Mark an item exact to buy that very one, or switch the kinds off for every item.
--
-- The idea is the Restocker addon's. The code is this addon's own.
--
--     /pt restock                        this character's list
--     /pt restock add <item> <count>     shift-click an item into the chat box, or give its number
--     /pt restock remove <item>
--     /pt restock exact <item> [off]     a water or food listed: buy this very one (off: stand for its kind)
--     /pt restock kinds off|on           off: every item is bought as it is listed
--     /pt restock now                    buy at the open merchant
--     /pt restock cap 5                  the most gold to spend in one visit
--     /pt restock y -215                 where the reminder sits, from the top of the screen
-- At a merchant, Alt-click an item to put it on the list.

local ADDON, ns = ...
local M = ns.Module("restock", "Restock: keeps chosen items topped up at merchants")

local RUNES = {
    { id = 17031, level = 20, flag = "tele" },      -- Rune of Teleportation
    { id = 17032, level = 40, flag = "port" },      -- Rune of Portals
    -- Arcane Powder once Arcane Brilliance (spell 23028) is known. Going by the
    -- spell and not the level, since a mage of 56 may not have trained it yet.
    { id = 17020, spell = 23028, flag = "powder", count = 20 },
}
local RUNE_COUNT, DEFAULT_CAP = 10, 5
local CHECK_AFTER = 1.5                             -- seconds before the bags are counted again
local DEFAULT_Y = -215                              -- the reminder, from the top of the screen
local open, lastRun = false, 0
local spent, held = 0, false            -- this visit: copper spent so far; Shift was down as the merchant opened
local refusedAuto, refusedClick
local ev, line, label, hint, showing, dismissed
local Remind                                        -- defined further down; the list calls it when it changes

local function Number(v) return type(v) == "number" and ns.plain(v) end

-- This character's record, or nil while the game does not yet know who you are.
local function Me()
    local guid = UnitGUID("player")
    if type(guid) ~= "string" or not ns.plain(guid) then return nil end
    if type(M.db.chars) ~= "table" then M.db.chars = {} end
    local me = M.db.chars[guid]
    if type(me) ~= "table" then me = {}; M.db.chars[guid] = me end
    if type(me.items) ~= "table" then me.items = {} end
    if type(me.seeded) ~= "table" then me.seeded = {} end
    local name = UnitName("player")
    if type(name) == "string" and ns.plain(name) and name ~= "" and name ~= UNKNOWNOBJECT then me.name = name end
    return me
end

local function Find(me, id)
    for i, it in ipairs(me.items) do if it.id == id then return i end end
end

local function Name(id)
    local get = C_Item and C_Item.GetItemNameByID
    local ok, name = pcall(get or GetItemInfo, id)
    if ok and type(name) == "string" and name ~= "" then return name end
    if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    return "item " .. id
end

local function Have(id)
    local ok, n = pcall((C_Item and C_Item.GetItemCount) or GetItemCount, id)
    return ok and Number(n) and n or nil
end

local function StackOf(id)
    local get = C_Item and C_Item.GetItemMaxStackSizeByID
    local ok, n = pcall(get or function() end, id)
    return ok and Number(n) and n > 0 and n or RUNE_COUNT
end

local function Cap()
    local c = tonumber(M.db.cap) or DEFAULT_CAP
    return c > 0 and c or 0
end

local function Money(copper)
    copper = math.floor(copper + 0.5)
    local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    local out = {}
    if g > 0 then out[#out + 1] = g .. "g" end
    if s > 0 then out[#out + 1] = s .. "s" end
    if c > 0 or #out == 0 then out[#out + 1] = c .. "c" end
    return table.concat(out, " ")
end

local function Redraw()
    local ui = ns.ui
    if ui and ui.frame and ui.frame:IsShown() and ui.Selected and ui.Selected() == M then ui.Select(M) end
end

-------------------------------------------------------------------------------
-- Water and food by kind (ns.ConsumeBest ranks them)
-------------------------------------------------------------------------------
local function Level()
    local level = UnitLevel("player")
    return Number(level) and level > 0 and level or nil
end

-- What a listed item stands for: its kind, the items of it you can use at your level (best first),
-- and the best one's size, what a drink restores or a meal heals. nil for anything else: an item the
-- table does not know, one that is not water or plain food, one marked exact, or with kinds off.
local function KindOf(it)
    local B = ns.ConsumeBest
    if not B or M.db.kinds == false or it.exact then return nil end
    local row = B.Row(it.id)
    if not row or (row.kind ~= "drink" and row.kind ~= "meal") then return nil end
    local level = Level()
    local ranked = level and B.Ranked(row.slot, level)
    if not ranked or #ranked == 0 then return nil end
    return row.slot, ranked, ranked[1].size
end

local function KindWord(slot) return slot:sub(1, 5) == "drink" and "water" or "food" end

-- What you hold of a kind that still counts: anything worth half of the best for your level (the
-- line the consumables list draws between kept and outgrown). And the best of it you hold.
local function Held(ranked, top)
    local n, best = 0, nil
    for _, m in ipairs(ranked) do
        if m.size * 2 < top then break end
        local have = Have(m.id) or 0
        if have > 0 then
            n = n + have
            best = best or m.id
        end
    end
    return n, best
end

-- What you hold of a kind that is as good as an item on offer, or better. Where a lower tier goes once a better
-- one is held (ns.SurplusStrict), this is what decides whether to buy: twenty Melon Juice no longer stand in the way of
-- Sweet Nectar at the first merchant who sells it.
local function HeldFrom(ranked, size)
    local n = 0
    for _, m in ipairs(ranked) do
        if m.size < size then break end
        n = n + (Have(m.id) or 0)
    end
    return n
end
local function Strict() return ns.SurplusStrict and ns.SurplusStrict() or false end

-- How many of an item to keep; 0 takes it off the list.
local function SetWant(id, want)
    local me = Me()
    if not me then return false end
    local i = Find(me, id)
    want = math.floor(tonumber(want) or 0)
    if want <= 0 then
        if i then table.remove(me.items, i) end
    elseif i then
        me.items[i].want = want
    else
        me.items[#me.items + 1] = { id = id, want = want }
    end
    Redraw()
    Remind()
    if ns.consumables then ns.consumables.Soon() end
    return true
end

-- Whether this character knows a spell. Nothing is known where the game will not say.
local function Knows(spell)
    return ns.Knows(spell)
end

-- A mage's runes, each put on the list once, when the level for it is reached; and Arcane Powder,
-- once Arcane Brilliance is known.
local function Seed()
    local me = Me()
    if not me then return end
    local _, class = UnitClass("player")
    local level = UnitLevel("player")
    if class ~= "MAGE" or not Number(level) then return end
    for _, r in ipairs(RUNES) do
        local due = (r.level and level >= r.level) or (r.spell and Knows(r.spell))
        if due and not me.seeded[r.flag] then
            me.seeded[r.flag] = true
            if not Find(me, r.id) then
                local count = r.count or RUNE_COUNT
                me.items[#me.items + 1] = { id = r.id, want = count }
                ns.say(("restock: %s is on this mage's list, %d to keep. /pt restock to change it."):format(Name(r.id), count))
            end
        end
    end
end

-- What the open merchant sells for gold, by item: { index, price for one lot, lot, avail (-1: no limit), per call }.
local function Stock()
    local out = {}
    local n = GetMerchantNumItems and GetMerchantNumItems()
    if not Number(n) then return out end
    for i = 1, n do
        local id = GetMerchantItemID and GetMerchantItemID(i)
        local price, lot, avail, canBuy, tokens
        local info = C_MerchantFrame and C_MerchantFrame.GetItemInfo and C_MerchantFrame.GetItemInfo(i)
        if type(info) == "table" then
            price, lot, avail, canBuy, tokens = info.price, info.stackCount, info.numAvailable, info.isPurchasable, info.hasExtendedCost
        elseif GetMerchantItemInfo then
            local _
            _, _, price, lot, avail, canBuy, _, tokens = GetMerchantItemInfo(i)
        end
        if Number(id) and not out[id] and Number(price) and price > 0 and Number(lot) and Number(avail)
           and ns.plain(canBuy) and canBuy ~= false and ns.plain(tokens) and not tokens then
            local per = GetMerchantItemMaxStack and GetMerchantItemMaxStack(i)
            out[id] = { index = i, price = price, lot = math.max(1, lot), avail = avail, per = Number(per) and per > 0 and per or nil }
        end
    end
    return out
end

-- Count the bags again and say what arrived.
local function Report(bought, byClick)
    local refused = ns.Refused("BuyMerchantItem")
    if refused then
        if byClick then refusedClick = true else refusedAuto = true end
        for name in pairs(ns.refused) do
            if name:find("BuyMerchantItem", 1, true) then ns.refused[name] = nil end      -- so that a click can still be tried
        end
    end
    for _, b in ipairs(bought) do
        local now = Have(b.id)
        local gained = now and (now - b.had) or 0
        if gained > 0 then
            ns.say(("restock: bought %d %s for %s."):format(gained, Name(b.id), Money(b.cost * math.min(1, gained / b.asked))))
        elseif refused then
            ns.say(byClick and "restock: the game does not let an addon buy for you." or "restock: the game refused a purchase made by itself. Use Buy now in /pt, or /pt restock now.")
            break
        else
            ns.say(("restock: %s did not arrive. Are your bags full?"):format(Name(b.id)))
        end
    end
end

local function Buy(byClick)
    if not open then
        if byClick then ns.say("restock: open a merchant first.") end
        return
    end
    if byClick and refusedClick then ns.say("restock: the game does not let an addon buy for you.") return end
    local me, money = Me(), GetMoney()
    if not me or not Number(money) then return end
    if GetTime() - lastRun < 1 then return end
    lastRun = GetTime()
    local budget = math.max(0, math.min(money, Cap() * 10000 - spent))      -- the cap is for the visit, however often this runs
    local stock, bought, short, done = Stock(), {}, nil, {}
    for _, it in ipairs(me.items) do
        local id, have = it.id, Have(it.id)
        local slot, ranked, top = KindOf(it)
        if slot then
            -- the best of the kind this merchant sells, if it is still worth half of the best for you;
            -- one entry of a kind does the buying, should two be listed
            id, have = nil, nil
            if not done[slot] then
                done[slot] = true
                have = Held(ranked, top)
                for _, m in ipairs(ranked) do
                    if m.size * 2 < top then break end
                    if stock[m.id] then
                        id = m.id
                        if Strict() then have = HeldFrom(ranked, m.size) end
                        break
                    end
                end
            end
        end
        local row = id and stock[id]
        if row and have and have < it.want then
            local lots = math.ceil((it.want - have) / row.lot)
            if row.avail >= 0 then lots = math.min(lots, row.avail) end
            local afford = math.floor(budget / row.price)
            if afford < lots then short = short or id; lots = afford end
            if lots > 0 then
                local had, left = Have(id) or 0, lots * row.lot
                local perCall = math.max(row.lot, math.floor((row.per or row.lot) / row.lot) * row.lot)
                while left > 0 do
                    local q = math.min(left, perCall)
                    BuyMerchantItem(row.index, q)
                    left = left - q
                end
                budget = budget - lots * row.price
                spent = spent + lots * row.price
                bought[#bought + 1] = { id = id, had = had, asked = lots * row.lot, cost = lots * row.price }
            end
        end
    end
    if short then
        ns.say(("restock: not enough for all of the %s: the cap is %s a visit and you have %s."):format(Name(short), Money(Cap() * 10000), Money(money)))
    end
    if #bought > 0 then
        C_Timer.After(CHECK_AFTER, function() Report(bought, byClick) end)
    elseif byClick and not short then
        ns.say("restock: nothing to buy here.")
    end
end

-------------------------------------------------------------------------------
-- The reminder in a city
-------------------------------------------------------------------------------
local function Resting()
    local r = IsResting and IsResting()
    return ns.plain(r) and r and true or false
end

-- What is on the list and how much of it you hold: { id, listed, have, want, name }, in the list's order. A water or
-- food that stands for its kind is named by the best of it you hold, or as water or food when none. And, of those,
-- what you hold less than half of.
local function Rows()
    local out, me, done = {}, Me(), {}
    for _, it in ipairs(me and me.items or {}) do
        local slot, ranked, top = KindOf(it)
        if slot then
            if not done[slot] then
                done[slot] = true
                local have, best = Held(ranked, top)
                out[#out + 1] = { id = best or it.id, listed = it.id, have = have, want = it.want, name = best and Name(best) or KindWord(slot) }
            end
        else
            local have = Have(it.id)
            if have then out[#out + 1] = { id = it.id, listed = it.id, have = have, want = it.want } end
        end
    end
    return out
end
local function Short()
    local out = {}
    for _, r in ipairs(Rows()) do if r.have * 2 < r.want then out[#out + 1] = r end end
    return out
end

-- Its usual place, for the column of lines that make room for each other; none once you have set your own.
local function Home() return not tonumber(M.db.y) and DEFAULT_Y or nil end

local function BuildLine()
    if line then return end
    line = CreateFrame("Button", "PocketTweaksRestock", UIParent)
    line:SetSize(360, 44)
    line:SetPoint("TOP", UIParent, "TOP", 0, tonumber(M.db.y) or DEFAULT_Y)
    ns.Stack("top", line, Home)
    line:SetFrameStrata("HIGH")
    line:RegisterForClicks("AnyUp")
    label = line:CreateFontString(nil, "OVERLAY")
    label:SetFont(STANDARD_TEXT_FONT, 20, "OUTLINE")
    label:SetPoint("TOP", line, "TOP", 0, 0)
    label:SetTextColor(1, 0.82, 0.2)
    hint = line:CreateFontString(nil, "OVERLAY")
    hint:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
    hint:SetPoint("TOP", label, "BOTTOM", 0, -4)
    hint:SetTextColor(0.85, 0.85, 0.85)
    hint:SetText("click for the list, right-click to dismiss")
    line:SetScript("OnClick", function(_, button)
        if button == "RightButton" then
            dismissed = true
            Remind()
        else
            M:Command("")
        end
    end)
    line:Hide()
end

-- Listen to the bags only while resting with the reminder wanted.
local function Listen()
    if not ev then return end
    if M.on and M.db.remind ~= false and Resting() then
        ev:RegisterEvent("BAG_UPDATE_DELAYED")
    else
        ev:UnregisterEvent("BAG_UPDATE_DELAYED")
    end
end

function Remind()
    local text
    if M.on and M.db.remind ~= false and Resting() then
        local short = Short()
        if #short == 0 then
            dismissed = nil                         -- stocked again: the next shortage reminds afresh
        elseif not dismissed then
            local parts = {}
            for i = 1, math.min(2, #short) do
                parts[i] = ("%s %d/%d"):format(short[i].name or Name(short[i].id), short[i].have, short[i].want)
            end
            text = "Restock: " .. table.concat(parts, ", ") .. (#short > 2 and (" and %d more"):format(#short - 2) or "")
        end
    else
        dismissed = nil                             -- left the city (or switched off): armed for next time
    end
    showing = text
    if not text or (ns.consumables and ns.consumables.Speaks and ns.consumables.Speaks()) then      -- its line in a city says this too
        if line then line:Hide() end
        return
    end
    BuildLine()
    label:SetText(text)
    line:SetWidth(math.max(360, (label:GetStringWidth() or 340) + 20))
    line:Show()
end

local function MerchantOpened()
    open = true
    spent, held = 0, (IsShiftKeyDown and IsShiftKeyDown()) and true or false
    if not M.on then return end
    Seed()
    if M.db.auto == false or refusedAuto or held then return end
    C_Timer.After(0.5, function()               -- after any selling and repairing other addons do as it opens
        if open and M.on then Buy(false) end
    end)
end

-- Alt-click an item in the merchant's window to put it on the list.
local function MerchantClick(button, mouse)
    if not (M.on and open) or mouse ~= "LeftButton" or not (IsAltKeyDown and IsAltKeyDown()) then return end
    if MerchantFrame and MerchantFrame.selectedTab and MerchantFrame.selectedTab ~= 1 then return end      -- not the buyback tab
    local index = button and button.GetID and button:GetID()
    local id = index and GetMerchantItemID and GetMerchantItemID(index)
    local me = Me()
    if not (me and Number(id)) then return end
    if Find(me, id) then
        ns.say(("restock: %s is already on the list."):format(Name(id)))
    else
        SetWant(id, StackOf(id))
        ns.say(("restock: %s is on the list, %d to keep. Change the number in /pt."):format(Name(id), StackOf(id)))
        M.SayKind(id)
    end
end

-- Said when a water or food goes on the list: what it stands for.
function M.SayKind(id)
    local me = Me()
    local i = me and Find(me, id)
    local slot = i and KindOf(me.items[i])
    if slot then
        ns.say(("restock: it stands for the best %s a merchant sells at your level. /pt restock exact %d to buy only this one."):format(KindWord(slot), id))
    end
end

function M:Init()
    if type(M.db.chars) ~= "table" then M.db.chars = {} end
    ev = CreateFrame("Frame")
    ev:RegisterEvent("PLAYER_LOGIN")
    ev:RegisterEvent("MERCHANT_SHOW")
    ev:RegisterEvent("MERCHANT_CLOSED")
    ev:RegisterEvent("PLAYER_UPDATE_RESTING")
    ev:RegisterEvent("PLAYER_ENTERING_WORLD")
    pcall(ev.RegisterEvent, ev, "SPELLS_CHANGED")             -- a spell learnt at the trainer
    ev:SetScript("OnEvent", function(_, event)
        if event == "MERCHANT_SHOW" then MerchantOpened()
        elseif event == "MERCHANT_CLOSED" then open = false
        elseif (event == "PLAYER_LOGIN" or event == "SPELLS_CHANGED") and M.on then Seed() end
        if event ~= "BAG_UPDATE_DELAYED" then Listen() end
        local ok, err = pcall(Remind)
        if not ok then M.err = tostring(err) end
    end)
    if type(MerchantItemButton_OnModifiedClick) == "function" then
        hooksecurefunc("MerchantItemButton_OnModifiedClick", MerchantClick)
    end
end

function M:Toggled()
    Listen()
    Remind()
end

function M:Status()
    local me = Me()
    if not me then return "waiting for the game to say who you are" end
    if refusedClick then return "inactive: the game does not let an addon buy for you" end
    local n, who = #me.items, me.name or "this character"
    if n == 0 then return "nothing listed for " .. who .. " yet. /pt restock add <item> <count>" end
    local s = ("%d %s kept stocked on %s"):format(n, n == 1 and "item" or "items", who)
    if refusedAuto then s = s .. ". The game only allows a purchase on your click: use Buy now at a merchant"
    elseif M.db.auto == false then s = s .. ", bought only when you press Buy now" end
    return s
end

local function List()
    local me = Me()
    if not me then ns.say("restock: " .. M:Status() .. ".") return end
    ns.say(("restock: %s. Cap %s a visit."):format(M:Status(), Money(Cap() * 10000)))
    for _, it in ipairs(me.items) do
        local slot, ranked, top = KindOf(it)
        if slot then
            print(("  keep %d  %s, any %s: the best for your level is %s  (you have %d)"):format(it.want, Name(it.id), KindWord(slot), Name(ranked[1].id), (Held(ranked, top))))
        else
            print(("  keep %d  %s%s  (you have %s)"):format(it.want, Name(it.id), it.exact and ", exact" or "", tostring(Have(it.id) or "?")))
        end
    end
    ns.say("/pt restock add <item> <count> | remove <item> | exact <item> [off] | kinds on|off | now | cap <gold> | y <offset>")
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
    if word == "add" or word == "remove" then
        local id, count = ItemAndCount(arg)
        if not id then
            ns.say("restock: which item? Shift-click it into the chat box, or give its number: /pt restock " .. word .. " 17031" .. (word == "add" and " 10" or ""))
        elseif not Me() then
            ns.say("restock: " .. M:Status() .. ".")
        elseif word == "remove" then
            SetWant(id, 0)
            ns.say(("restock: %s is off the list."):format(Name(id)))
        else
            count = count and count > 0 and count or StackOf(id)
            SetWant(id, count)
            ns.say(("restock: keeping %d %s on this character."):format(count, Name(id)))
            M.SayKind(id)
        end
    elseif word == "exact" then
        local id = ItemAndCount(arg:gsub("%s+off$", ""))
        local me = Me()
        local i = id and me and Find(me, id)
        local off = arg:match("%soff$") ~= nil
        if not i then
            ns.say("restock: which item on the list? /pt restock exact <item> [off]")
        else
            me.items[i].exact = (not off) or nil
            ns.say(off and ("restock: %s stands for its kind again, where it has one."):format(Name(id))
                       or ("restock: %s is bought as it is, never a better one."):format(Name(id)))
            Redraw()
            Remind()
        end
    elseif word == "kinds" and (arg == "on" or arg == "off") then
        if arg == "on" then M.db.kinds = nil else M.db.kinds = false end
        ns.say(arg == "on" and "restock: a water or food listed stands for the best of its kind for your level."
                           or "restock: every item is bought as it is listed.")
        Redraw()
        Remind()
    elseif word == "now" then
        Buy(true)
    elseif word == "cap" and tonumber(arg) then
        M.db.cap = math.max(0, tonumber(arg))
        ns.say(("restock: spends at most %s in one visit."):format(Money(Cap() * 10000)))
    elseif word == "y" and tonumber(arg) then
        M.db.y = math.floor(tonumber(arg))
        if line then
            line:ClearAllPoints()
            line:SetPoint("TOP", UIParent, "TOP", 0, M.db.y)
            ns.Stack("top", line, Home)
        end
        ns.say("restock: the reminder sits " .. -M.db.y .. " from the top.")
    else
        List()
    end
end

M.name = "Restock at merchants"
M.desc = "Keeps the items you list topped up from merchants, with a list for each character. A mage's teleport and portal runes go on by themselves. At a merchant, Alt-click an item to add it, or use /pt restock add."
M.options = {}

-- The window asks for this each time the tweak is selected: the list is the character's own.
function M:BuildOptions()
    local o = M.options
    wipe(o)
    o[1] = { type = "toggle", label = "Buy as a merchant opens", tip = "Off: nothing is bought until you press Buy now. Holding Shift as a merchant opens skips that visit either way.",
             get = function() return M.db.auto ~= false end, set = function(on) M.db.auto = on and true or false end }
    o[2] = { type = "toggle", label = "Remind me in a city when under half", tip = "A line near the top of the screen while you are resting (a city or an inn) and hold less than half of something on the list. Right-click it to dismiss.",
             get = function() return M.db.remind ~= false end, set = function(on) M.db.remind = on and true or false; Listen(); Remind() end }
    o[3] = { type = "number", label = "Most to spend in one visit (gold)",
             get = Cap, set = function(v) M.db.cap = math.max(0, v) end }
    o[4] = { type = "button", label = "Buy now", tip = "Buys what you are short of from the merchant that is open.", func = function() Buy(true) end }
    -- The list itself: every item, each with how many to keep and an x.
    local me = Me()
    local n = me and #me.items or 0
    o[#o + 1] = { type = "header", label = ("%s list (%d)"):format((me and me.name) and (me.name .. "'s") or "This character's", n) }
    if n == 0 then o[#o + 1] = { type = "note", label = "Nothing is listed yet. Drop an item a merchant sells on the box below." } end
    for _, it in ipairs(me and me.items or {}) do
        local id = it.id
        local slot = KindOf(it)
        local row = ns.ConsumeBest and ns.ConsumeBest.Row(id)
        local kindly = M.db.kinds ~= false and row and (row.kind == "drink" or row.kind == "meal")
        o[#o + 1] = { type = "item", id = id, label = Name(id) .. (slot and ("  (any " .. KindWord(slot) .. ")") or ""),
                      amount = { min = 1, max = 1000, tip = "How many to keep in your bags.",
                                 get = function() local j = Find(me, id); return j and me.items[j].want or 0 end,
                                 set = function(v) SetWant(id, v) end },
                      -- "exact" where the item is a water or food that could stand for its kind
                      flag = kindly and {
                                 label = "exact",
                                 tip = "Lit: this very item is the one bought. Unlit: it stands for its kind, and the best water or food a merchant sells at your level is bought, counting any you hold that is still worth half of the best.",
                                 get = function() return it.exact == true end,
                                 set = function(on) it.exact = on and true or nil; Redraw(); Remind() end } or nil,
                      remove = function() SetWant(id, 0) end }
    end
    o[#o + 1] = { type = "drop", label = "Drop an item here to keep it stocked from merchants",
                  tip = "Pick the item up from your bags, then click here with it. One stack's worth is kept until you change the number.",
                  func = function(id) SetWant(id, StackOf(id)); M.SayKind(id) end }
    o[#o + 1] = { type = "header", label = "Less often needed" }
    o[#o + 1] = { type = "slider", label = "Reminder: distance from the top", min = 0, max = 800, step = 5,
                  tip = "Where the line that reminds you in a city sits, down from the top of the screen.",
                  get = function() return -(tonumber(M.db.y) or DEFAULT_Y) end,
                  set = function(v)
                      M.db.y = -v
                      if line then
                          line:ClearAllPoints()
                          line:SetPoint("TOP", UIParent, "TOP", 0, M.db.y)
                          ns.Stack("top", line, Home)
                      end
                  end }
end

M._test = { Buy = Buy, Seed = Seed, Reminder = function() return showing end,
            Dismiss = function() dismissed = true; Remind() end }

-- For the ammo reminder (Ammo.lua), which keeps the ammo in use on this character's list.
ns.restockList = {
    Want = function(id)
        local me = Me()
        local i = me and Find(me, id)
        return i and me.items[i].want or nil
    end,
    Set = SetWant,                                                  -- 0 takes the item off
    -- For a tweak that clears out what is outgrown, which leaves alone what this list keeps: an item on it, and
    -- an item of a water or food kind on it that is above your level or still worth half of the best.
    -- And, where a lower tier goes once a better one is held, not one of a tier under what you hold. That goes
    -- for the listed item too, when it stands for its kind (Ice Cold Milk on the list is "water").
    Keeps = function(id)
        local me = Me()
        if not me then return false end
        local i = Find(me, id)
        local strict = Strict()
        if i and not (strict and KindOf(me.items[i])) then return true end
        local row = ns.ConsumeBest and ns.ConsumeBest.Row(id)
        if not row then return i and true or false end
        for _, it in ipairs(me.items) do
            local slot, ranked, top = KindOf(it)
            if slot == row.slot then
                if row.level > (Level() or 0) then return true end
                if row.size * 2 < top then return false end
                if strict then
                    for _, m in ipairs(ranked) do
                        if m.size <= row.size then break end
                        if (Have(m.id) or 0) > 0 then return false end
                    end
                end
                return true
            end
        end
        return i and true or false
    end,
    -- Whether an entry on this character's list stands for the kind of water or food this item is
    Kind = function(id)
        local me = Me()
        local row = ns.ConsumeBest and ns.ConsumeBest.Row(id)
        if not (me and row) then return false end
        for _, it in ipairs(me.items) do
            if KindOf(it) == row.slot then return true end
        end
        return false
    end,
    Buying = function() return M.on and M.db.auto ~= false and not refusedAuto end,
    -- For the ammo reminder, which puts ammo on the list while a merchant is open (after this has
    -- bought as it opened) and wants it bought on the same visit.
    BuyNow = function()
        if not (open and M.on and M.db.auto ~= false) or refusedAuto or held then return end      -- Shift at the door means buy nothing
        lastRun = 0
        Buy(false)
    end,
    Showing = function() return showing end,
    Rows = Rows,
    Refresh = function() Remind() end,
}
