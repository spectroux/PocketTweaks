-- Quick buyout: one press buys the cheapest listing in the game's own auction house, with no confirmation.
--
-- For buying a great many of one thing where each is an auction of its own (the item level 30 scrolls, say), so
-- each is one buyout. The game's
-- Buy Now buys the row picked in its list and asks first (StaticPopup "BUYOUT_AUCTION", whose Accept calls
-- C_AuctionHouse.PlaceBid with the auction and its buyout), and once that auction has sold the row picked, and the
-- price beside Buy Now, can still be the one that has gone.
--
-- So a button sits at the top right of the game's list of one item's auctions (AuctionHouseFrame.ItemBuyFrame,
-- beside Back). Each press works the cheapest out afresh from what the house has sent (GetItemSearchResultInfo):
-- your own auctions, ones with no buyout and ones already bought or refused this visit left out. It sends one buyout (PlaceBid, as the game's Accept does) and waits for the
-- house's answer (AUCTION_HOUSE_PURCHASE_COMPLETED for that auction, or AUCTION_HOUSE_SHOW_ERROR) before the next
-- press may send another: the house drops a second request sent before the first is answered. A press while it
-- waits does nothing.
--
-- Across items: the search that led here (the game's browse list, C_AuctionHouse.GetBrowseResults) gives each
-- item's cheapest. When another item of the same item level, class and subclass among those results is cheaper
-- than the cheapest left here, the button says so and a press goes there instead (SelectBrowseResult, the game's
-- own way into an item's list, a search of that one item). What it has seen of an item's own list is kept until
-- the next search of the browse list, so an item bought up past its browse price is not gone back to. Search
-- "Scroll:", open one of the level 30 scrolls, and keep pressing: it buys the cheapest level 30 scroll each time.
--
-- TSM keeps the game's window open while its own is up, shrunk and moved off the screen (SetDefaultUIOffScreen in
-- its Move.lua), so a press and the key only act while that window is on the screen at a sensible size.
--
-- With nothing left anywhere it looks at this item's list again (one search). A right-click does that at any time.
-- A key of its own (none unless set) presses it while the list is up: an override binding, taken off as the list
-- goes. Pick one that no other addon uses for buying on that character.
--
-- What a row is. In the game's list a row is a price and a count (9s 0c x3, 14s 70c x26), and a buyout of the row
-- pays that price for one, after which the row comes back with the next of its auctions. So the row's price is
-- taken as it is, and never divided by the count. The button sits just right of Back, as wide as its words, clear
-- of the game's "480 Available" and refresh button, and the count of what was bought sits at the bottom right of
-- the item's name panel.
--
-- Going on to another item. The game sends an item's search when its list is shown
-- (AuctionHouseItemListMixin:OnShow calls the list's refresh, RefreshSearchResults), and SelectBrowseResult only
-- shows the list when coming from the browse list. Going from one item's list to another's the list is shown
-- already, so no search would go out and nothing would ever come, while the list went on showing the last item's
-- rows under the new name. So a press that goes to another item sends that item's search itself
-- (RefreshSearchResults, a search or a refresh of it, as the list's own refresh button does), and a list with
-- nothing come after 5 seconds offers to look again.
--
-- Not on gear, and not dear. It is meant for consumables, and across items makes no sense for gear (another item
-- of the same level and armour type is a different piece), and nobody wants to buy a 700g pair of trousers with
-- the space bar.
-- So on weapons and armour (item class 2 and 4) there is no button and no key unless /pt quickbuy gear on.
-- And the key pays at most 10g a press unless /pt quickbuy cap says otherwise: dearer, the key does nothing and says
-- so, and a click on the button still buys. The key presses a hidden button of its own, so the two can be told apart.
--
--     /pt quickbuy                 the state
--     /pt quickbuy key SPACE       a key that presses it while the item list is up; key off for none
--     /pt quickbuy across on|off   go to a cheaper item of the same level from your search
--     /pt quickbuy cap 10 | off    the most the key pays in one press, in gold (a click is not held to it)
--     /pt quickbuy gear on|off     the button on weapons and armour too (off unless set)

local ADDON, ns = ...
local M = ns.Module("quickbuy", "Buy the cheapest listing in the game's auction house with one press")

local WAIT = 6                     -- seconds to wait for the house's answer before a press may send another
local STUCK = 5                    -- seconds a list may take to come before the button offers to look again
local TICK = 0.3                   -- how often the button looks again while it shows
local NAME = "PocketTweaksQuickBuy"
local KEYNAME = "PocketTweaksQuickBuyKey"   -- the key presses this one, so a key can be told from a click
local CAP = 10                     -- gold: the most the key pays in one press unless set

local button, keyButton, line, owner, built
local saidCap = 0
local busy                         -- the buyout on its way: { id, price, at }
local gone = {}                    -- auctions bought or refused this visit
local left = {}                    -- item -> the cheapest one left in its own list when last seen (false: none)
local bought, spent = 0, 0
local bound, plan, since = nil, nil, 0
local waitFor, waitAt              -- the item whose list is awaited, and since when

local function Frame()
    local ah = _G.AuctionHouseFrame
    return type(ah) == "table" and ah.ItemBuyFrame or nil
end

-- The game's window as you see it: shown, on the screen and not shrunk away by TSM.
local function OnScreen()
    local ah, f = _G.AuctionHouseFrame, Frame()
    if not (f and f.IsVisible and f:IsVisible()) then return false end
    local s, u = ah:GetEffectiveScale(), UIParent:GetEffectiveScale()
    if type(s) ~= "number" or type(u) ~= "number" or s < u * 0.3 then return false end
    local x, y = ah:GetCenter()
    if type(x) ~= "number" or type(y) ~= "number" then return false end
    x, y = x * s / u, y * s / u
    return x > 0 and y > 0 and x < (UIParent:GetWidth() or 0) and y < (UIParent:GetHeight() or 0)
end

local function Key()
    local k = M.db.key
    return type(k) == "string" and k ~= "" and k or nil
end

local function Across() return M.db.across ~= false end

-- The most the key pays in one press, in copper; nil for no limit.
local function Cap()
    local c = M.db.cap
    if c == false then return nil end
    if type(c) ~= "number" or c < 0 then c = CAP end
    return math.floor(c * 10000 + 0.5)
end

local function Money(c)
    c = math.floor((c or 0) + 0.5)
    if GetMoneyString then return GetMoneyString(c, true) end
    local g, s, cu = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
    local t = {}
    if g > 0 then t[#t + 1] = g .. "g" end
    if s > 0 then t[#t + 1] = s .. "s" end
    if cu > 0 or #t == 0 then t[#t + 1] = cu .. "c" end
    return table.concat(t, " ")
end

local function Info(id)
    if not (C_Item and C_Item.GetItemInfo) then return nil end
    local name, _, _, level, _, _, _, _, _, _, _, class, sub = C_Item.GetItemInfo(id)
    return name, level, class, sub
end

-- Weapons and armour (item class 2 and 4), where it never acts unless asked to. An item the game cannot yet name the
-- class of counts as gear, so it is never bought by mistake.
local function Gear(id)
    if M.db.gear then return false end
    local _, _, class = Info(id)
    if class == nil and C_Item and C_Item.GetItemInfoInstant then class = select(6, C_Item.GetItemInfoInstant(id)) end
    return class == nil or class == 2 or class == 4
end

-- "Scroll: THAW WORDS" reads as "THAW WORDS" on the button.
local function Short(id)
    local name = Info(id) or (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or ("item " .. id)
    return name:match("^[^:]+:%s*(.+)$") or name
end

-- The cheapest auction to buy in this item's list, and how many rows the house has sent. A row's buyout is the price
-- of one press, one item, however many it counts.
local function Cheapest(itemKey)
    local AH = C_AuctionHouse
    local n = AH.GetNumItemSearchResults and AH.GetNumItemSearchResults(itemKey) or 0
    local best
    for i = 1, n do
        local r = AH.GetItemSearchResultInfo(itemKey, i)
        if r and r.auctionID and not gone[r.auctionID] and type(r.buyoutAmount) == "number" and r.buyoutAmount > 0
            and not r.containsOwnerItem and not r.containsAccountItem then
            if not best or r.buyoutAmount < best.each then best = { id = r.auctionID, price = r.buyoutAmount, each = r.buyoutAmount } end
        end
    end
    return best, n
end

-- The cheapest other item of the same item level, class and subclass among the browse list's results.
local function Rival(itemKey)
    if not Across() or not C_AuctionHouse.GetBrowseResults then return nil end
    local _, level, class, sub = Info(itemKey.itemID)
    if not level then return nil end
    local best
    for _, b in ipairs(C_AuctionHouse.GetBrowseResults() or {}) do
        local k = b.itemKey
        local id = k and k.itemID
        if id and id ~= itemKey.itemID and type(b.minPrice) == "number" and b.minPrice > 0 and left[id] ~= false then
            local _, l2, c2, s2 = Info(id)
            if l2 == level and c2 == class and s2 == sub then
                local price = math.max(b.minPrice, left[id] or 0)
                if not best or price < best.price then best = { result = b, price = price, id = id } end
            end
        end
    end
    return best
end

-- What a press would do now.
local function Plan()
    local f = Frame()
    local key = f and f.IsVisible and f:IsVisible() and f.itemKey
    if not key or not key.itemID then return { act = "idle" } end
    if Gear(key.itemID) then return { act = "gear", key = key } end
    local AH = C_AuctionHouse
    local here, n = Cheapest(key)
    local full = AH.HasFullItemSearchResults and AH.HasFullItemSearchResults(key)
    if n == 0 and not full then
        if waitFor ~= key.itemID then waitFor, waitAt = key.itemID, GetTime() end
        if GetTime() - waitAt >= STUCK then return { act = "again", key = key, stuck = true } end
        return { act = "wait", key = key }
    end
    waitFor = nil
    if here then left[key.itemID] = here.each elseif full then left[key.itemID] = false end
    local rival = Rival(key)
    if here and not (rival and rival.price < here.each) then return { act = "buy", pick = here, key = key } end
    if rival then return { act = "go", rival = rival, key = key } end
    if not full then return { act = "more", key = key } end
    return { act = "again", key = key }
end

local Bind

local function Draw()
    if not button then return end
    plan = M.on and Plan() or { act = "idle" }
    local show = M.on and plan.act ~= "gear"
    button:SetShown(show and true or false)
    if line then line:SetShown(show and true or false) end
    Bind()
    if not show then return end
    if busy and GetTime() - busy.at >= WAIT then busy = nil end           -- no answer: the next press may go
    local text
    if busy then text = "Buying at " .. Money(busy.price) .. "..."
    elseif plan.act == "buy" then text = "Buy cheapest: " .. Money(plan.pick.price)
    elseif plan.act == "go" then text = "Cheaper: " .. Short(plan.rival.id) .. " " .. Money(plan.rival.price)
    elseif plan.act == "more" then text = "Load more"
    elseif plan.act == "again" then text = plan.stuck and "Not loaded: look again" or "None left: look again"
    else text = "Loading..." end
    button:SetText(text)
    local fs = button.GetFontString and button:GetFontString()
    local w = fs and fs.GetStringWidth and fs:GetStringWidth()
    if type(w) == "number" and w > 0 then button:SetWidth(math.max(150, math.min(300, w + 30))) end
    if line then line:SetText(bought > 0 and ("Bought " .. bought .. " for " .. Money(spent)) or "") end
end

function Bind()
    if not owner or InCombatLockdown() then return end
    local f = Frame()
    local open = f and f.itemKey
    local want = M.on and OnScreen() and not (open and open.itemID and Gear(open.itemID)) and Key() or nil
    if want == bound then return end
    if bound then ClearOverrideBindings(owner) end
    bound = nil
    if want then
        SetOverrideBindingClick(owner, true, want, KEYNAME, "LeftButton")
        bound = want
    end
end

local function Press(_, mouse, fromKey)
    if not M.on or not OnScreen() then return end
    local now = GetTime()
    if busy and now - busy.at < WAIT then return end      -- the last one is still on its way: the house would drop this
    busy = nil
    local p = Plan()
    if p.act == "gear" then return end
    if mouse == "RightButton" then p = { act = "again", key = p.key } end
    if p.act == "buy" then
        local cap = Cap()
        if fromKey and cap and p.pick.price > cap then
            if now - saidCap >= 3 then
                saidCap = now
                ns.say("Quick buyout: " .. Money(p.pick.price) .. " is over the key's limit of " .. Money(cap) .. ". Click the button to buy it.")
            end
            return
        end
        if (GetMoney() or 0) < p.pick.price then
            ns.say("Quick buyout: not enough gold for " .. Money(p.pick.price) .. ".")
            return
        end
        busy = { id = p.pick.id, price = p.pick.price, at = now }
        C_AuctionHouse.PlaceBid(p.pick.id, p.pick.price)
        C_Timer.After(WAIT + 0.05, Draw)
    elseif p.act == "go" then
        local key = p.rival.result.itemKey
        AuctionHouseFrame:SelectBrowseResult(p.rival.result)
        AuctionHouseFrame:RefreshSearchResults(AuctionHouseSearchContext.BuyItems, key)    -- the list is up already, so it sends none
        waitFor, waitAt = key.itemID, now
    elseif p.act == "more" then
        C_AuctionHouse.RequestMoreItemSearchResults(p.key)
    elseif p.act == "again" and p.key then
        AuctionHouseFrame:RefreshSearchResults(AuctionHouseSearchContext.BuyItems, p.key)
        waitFor, waitAt = p.key.itemID, now
    end
    Draw()
end

-- The house's errors that mean "try again" rather than "that auction is gone".
local function Again(err)
    local E = Enum and Enum.AuctionHouseError
    if not E or err == nil then return false end
    return err == E.DatabaseError or err == E.Unavailable or err == E.IsBusy
end

local function Build()
    local f = Frame()
    if built or not f then return end
    built = true
    button = CreateFrame("Button", NAME, f, "UIPanelButtonTemplate")
    button:SetSize(200, 22)
    if f.BackButton then button:SetPoint("LEFT", f.BackButton, "RIGHT", 10, 0)       -- clear of "N Available" at the right
    else button:SetPoint("TOPLEFT", f, "TOPLEFT", 131, -9) end
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:SetScript("OnClick", Press)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Quick buyout")
        GameTooltip:AddLine("Buys the cheapest auction in this list, with no confirmation, one a press.", 1, 1, 1, true)
        if Across() then GameTooltip:AddLine("When another item of the same item level from your search is cheaper, a press goes there first.", 1, 1, 1, true) end
        GameTooltip:AddLine("Right-click: look at this list again.", 1, 1, 1, true)
        GameTooltip:AddLine(Key() and ("Key: " .. Key() .. (Cap() and (", up to " .. Money(Cap()) .. " a press; click for dearer") or "")) or "/pt quickbuy key SPACE gives it a key.", 0.6, 0.8, 1, true)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    button:SetScript("OnUpdate", function(_, elapsed)
        since = since + (elapsed or 0)
        if since >= TICK then since = 0; Draw() end
    end)
    line = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    if f.ItemDisplay then line:SetPoint("BOTTOMRIGHT", f.ItemDisplay, "BOTTOMRIGHT", -16, 12)
    else line:SetPoint("LEFT", button, "RIGHT", 10, 0) end
    line:SetJustifyH("RIGHT")
    owner = CreateFrame("Frame")
    keyButton = CreateFrame("Button", KEYNAME, UIParent)
    if keyButton.RegisterForClicks then keyButton:RegisterForClicks("LeftButtonUp") end
    keyButton:SetScript("OnClick", function() Press(nil, "LeftButton", true) end)
    f:HookScript("OnShow", function() Bind(); Draw() end)
    f:HookScript("OnHide", function() Bind(); Draw() end)
    if C_AuctionHouse.SendBrowseQuery then
        hooksecurefunc(C_AuctionHouse, "SendBrowseQuery", function() wipe(left) end)   -- a new search: each item's own list is news again
    end
    Bind()
    Draw()
end

function M:Init()
    local ev = CreateFrame("Frame")
    for _, e in ipairs({ "ADDON_LOADED", "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "AUCTION_HOUSE_PURCHASE_COMPLETED",
        "AUCTION_HOUSE_SHOW_ERROR", "ITEM_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_ADDED",
        "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED" }) do
        ev:RegisterEvent(e)
    end
    ev:SetScript("OnEvent", function(_, event, a)
        if event == "PLAYER_REGEN_DISABLED" then          -- a key held through a fight could not be given back until it ended
            if bound then ClearOverrideBindings(owner); bound = nil end
            return
        end
        if event == "ADDON_LOADED" or event == "AUCTION_HOUSE_SHOW" then Build()
        elseif event == "AUCTION_HOUSE_CLOSED" then
            busy, bought, spent = nil, 0, 0
            wipe(gone); wipe(left)
        elseif event == "AUCTION_HOUSE_PURCHASE_COMPLETED" then
            if busy and a == busy.id then
                bought, spent = bought + 1, spent + busy.price
                gone[busy.id] = true
                busy = nil
            end
        elseif event == "AUCTION_HOUSE_SHOW_ERROR" then
            if busy then
                if not Again(a) then gone[busy.id] = true end
                busy = nil
            end
        elseif event == "PLAYER_REGEN_ENABLED" then Bind() end
        Draw()
    end)
    Build()
end

function M:Toggled()
    Bind()
    Draw()
end

function M:Status()
    if not built then return "the auction house has not been opened yet" end
    if busy and GetTime() - busy.at >= WAIT then busy = nil end
    local words = bought > 0 and ("bought " .. bought .. " this visit for " .. Money(spent)) or nil
    if Key() then words = (words and words .. "; " or "") .. "key " .. Key() .. (Cap() and (" up to " .. Money(Cap()) .. " a press") or " with no limit") end
    if M.db.gear then words = (words and words .. "; " or "") .. "on weapons and armour too" end
    return words
end

function M:Command(rest)
    rest = rest or ""
    local key = rest:match("^%s*[Kk][Ee][Yy]%s+(%S+)%s*$")
    local across = rest:lower():match("^%s*across%s+(o[nf]f?)%s*$")
    local gear = rest:lower():match("^%s*gear%s+(o[nf]f?)%s*$")
    local cap = rest:lower():match("^%s*cap%s+(%S+)%s*$")
    if cap then
        local n = tonumber((cap:gsub("g$", "")))
        if cap == "off" or cap == "none" then M.db.cap = false
        elseif n and n >= 0 then M.db.cap = n
        else ns.say("Quick buyout: /pt quickbuy cap 10 (gold) or cap off."); return end
        Draw()
        ns.say("Quick buyout: " .. (Cap() and ("the key pays at most " .. Money(Cap()) .. " a press; a click is not held to it.") or "the key pays any price."))
    elseif gear then
        M.db.gear = gear == "on" or nil
        Draw()
        ns.say("Quick buyout: " .. (M.db.gear and "on weapons and armour too." or "not on weapons and armour."))
    elseif key then
        key = key:upper()
        M.db.key = (key ~= "OFF" and key ~= "NONE") and key or nil
        Bind()
        Draw()
        ns.say("Quick buyout: " .. (Key() and ("the key is " .. Key() .. " while an item's list is up.") or "no key."))
    elseif across then
        if across == "off" then M.db.across = false else M.db.across = nil end
        Draw()
        ns.say("Quick buyout: " .. (Across() and "goes to a cheaper item of the same level from your search." or "stays on the item you opened."))
    else
        ns.say("Quick buyout: " .. (M.on and (M:Status() or "on") or "off") .. ". /pt quickbuy key SPACE | key off | across on|off | cap 10 | cap off | gear on|off")
    end
end

M.name = "Quick buyout"
M.group = "world"
M.desc = "A button beside Back on the game's own list of one item's auctions buys the cheapest with no confirmation, one a press, and works the cheapest out again each time, so it never tries an auction that has gone. When another item of the same item level from your search is cheaper, a press goes there first: search \"Scroll:\", open a level 30 scroll and keep pressing. Right-click looks at the list again. It does nothing in TSM's window: use the WoW UI button there. Not on weapons and armour unless switched on, and the key pays at most 10g a press unless set: a click on the button still buys dearer."
M.options = {
    { type = "text", label = "Key while an item's list is up", tip = "A key that presses the button, such as SPACE or F. Leave it empty for none. Pick one that no other addon uses for buying on this character.",
      get = function() return Key() or "" end,
      set = function(text) text = (text or ""):gsub("%s", ""):upper(); M.db.key = text ~= "" and text or nil; Bind(); Draw() end },
    { type = "toggle", label = "Go to a cheaper item of the same level from your search",
      tip = "Among the results of the search that led to this item, another of the same item level, class and subclass that is cheaper than what is left here is gone to first.",
      get = Across, set = function(on) if on then M.db.across = nil else M.db.across = false end; Draw() end },
    { type = "text", label = "Most the key pays in one press (gold)", tip = "The key does nothing over this and says so; a click on the button still buys. Empty for no limit.",
      get = function() local c = Cap(); return c and tostring(c / 10000) or "" end,
      set = function(text) text = (text or ""):gsub("[%sgG]", ""); local n = tonumber(text); if text == "" then M.db.cap = false elseif n and n >= 0 then M.db.cap = n end; Draw() end },
    { type = "toggle", label = "On weapons and armour too",
      tip = "Off: the game's own lists of weapons and armour get no button and no key, so a piece of gear is never bought by a stray press.",
      get = function() return M.db.gear and true or false end, set = function(on) M.db.gear = on or nil; Draw() end },
}
M._test = { Plan = Plan, Draw = Draw, Press = Press, KeyPress = function() Press(nil, "LeftButton", true) end, OnScreen = OnScreen, gone = gone, left = left, Button = function() return button end, Line = function() return line end }

-- For an addon that buys through the same house: the sums and the list of what has gone.
M.share = { Money = Money, Cheapest = Cheapest, Again = Again, Key = Key, gone = gone, Bound = function() return bound end }
