-- What the Consumables tweak puts on the screen: buttons for what is missing before a pull, a word at a ready check,
-- one line in a city, and the shopping list beside the auction house.
--
-- The buttons are the game's own secure ones, so out of reach of any add-on in a fight: they are filled, moved and
-- shown only between fights, and the game itself hides them as one starts.

local _, ns = ...
local M = ns.consumables
local K = ns.kit
if not (M and K) then return end

local C, Text, Fill, Edge = K.C, K.Text, K.Fill, K.Edge
local BLUE, GOLD = { 0.5, 0.83, 1 }, { 1, 0.82, 0.2 }
local SIZE, GAP, PAD, MOST = 44, 8, 9, 8
local AT = { "CENTER", 0, 190, "CENTER" }           -- where the buttons start: over the middle, clear of the cast bar
local CITY_Y, SAID = -150, 5
local AH_ROWS, AH_ROW, AH_W = 16, 24, 268

local S = { buttons = {}, away = {}, readyTill = 0, rows = {} }
local Refresh

local function Fighting() return InCombatLockdown and InCombatLockdown() and true or false end
local function Size() return math.max(28, math.min(72, math.floor(tonumber(M.db.size) or SIZE))) end
local function Mode() local m = M.db.show; return (m == "ready" or m == "off") and m or "always" end
local function AtReady() return GetTime() < S.readyTill end
local function Out()                                 -- dead, or on a flight path
    for _, f in ipairs({ UnitIsDeadOrGhost, UnitOnTaxi }) do
        local ok, v = pcall(f, "player")
        if ok and ns.plain(v) and v then return true end
    end
    return false
end

local function Wide(fs)
    local ok, w = pcall(fs.GetStringWidth, fs)
    return ok and type(w) == "number" and ns.plain(w) and w or 0
end

function M.Left(sec)                                 -- "42 min", "1 h 48", "50 sec"
    if sec < 60 then return math.max(1, math.floor(sec)) .. " sec" end
    if sec < 3600 then return math.floor(sec / 60) .. " min" end
    local h, m = math.floor(sec / 3600), math.floor(sec % 3600 / 60)
    return m > 0 and ("%d h %02d"):format(h, m) or (h .. " h")
end

local function Off() if GameTooltip then GameTooltip:Hide() end end
local function ItemTip(self, id, words)
    if not (GameTooltip and id) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if not (GameTooltip.SetItemByID and pcall(GameTooltip.SetItemByID, GameTooltip, id)) then GameTooltip:SetText((M.Name(id)), 1, 1, 1) end
    for i, w in ipairs(words) do
        local c = i == 1 and BLUE or C.dim
        GameTooltip:AddLine(w, c[1], c[2], c[3], true)
    end
    GameTooltip:Show()
end
M.ItemTip, M.TipOff = ItemTip, Off

local function Icon(parent, size, kind, name, template)
    local b = CreateFrame(kind or "Frame", name, parent, template)
    b:SetSize(size, size)
    Fill(b, { 0, 0, 0, 0.8 }):SetAllPoints()
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 1, -1)
    b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    return b
end

-- Shift-drag moves a frame; where it is let go is kept under `key`. A fight that starts under the drag ends it (the
-- buttons cannot be let go of once it has).
local function Drag(handle, frame, key)
    local function Drop()
        if S.drop ~= Drop then return end
        S.drop = nil
        frame:StopMovingOrSizing()
        local point, _, rel, x, y = frame:GetPoint(1)
        if point then M.db[key] = { point, math.floor((tonumber(x) or 0) + 0.5), math.floor((tonumber(y) or 0) + 0.5), rel or point } end
        if S.look then S.look() end
    end
    handle:RegisterForDrag("LeftButton")
    handle:SetScript("OnDragStart", function()
        if IsShiftKeyDown() and not Fighting() then frame:StartMoving(); S.drop = Drop end
    end)
    handle:SetScript("OnDragStop", Drop)
end

local function Put(frame, key, home)
    local at = type(M.db[key]) == "table" and M.db[key] or home
    frame:ClearAllPoints()
    frame:SetPoint(at[1] or home[1], UIParent, at[4] or at[1] or home[4], tonumber(at[2]) or home[2], tonumber(at[3]) or home[3])
end

-------------------------------------------------------------------------------
-- What is missing, as buttons
-------------------------------------------------------------------------------
local function Ready(id)                             -- false while the item is on a cooldown: a click would use nothing
    local get = (C_Container and C_Container.GetItemCooldown) or (C_Item and C_Item.GetItemCooldown) or GetItemCooldown
    local ok, start, length = pcall(get or function() end, id)
    if not ok or type(start) ~= "number" or type(length) ~= "number" or not (ns.plain(start) and ns.plain(length)) then return true end
    return start == 0 or length == 0 or start + length <= GetTime()
end

local function Before(self, button, down)
    if button == "LeftButton" and down and self.r then self.ready = Ready(self.r.id) end
end

local function After(self, button, down)
    if down or not self.r or Fighting() then return end
    if button == "RightButton" then
        S.away[self.r.it.id] = true
        Refresh()
    elseif button == "LeftButton" and not IsShiftKeyDown() then
        if self.ready == false then return end
        self:SetAttribute("type1", "none")           -- a second click uses nothing more; the next look fills it again
        self.icon:SetAlpha(0.35)
        self.words:SetText(self.r.kind == "food" and "eating" or "")
        M.Clicked(self.r)
    end
end

local function Button(i)
    local b = S.buttons[i]
    if b then return b end
    b = Icon(S.root, Size(), "Button", "PocketTweaksConsumable" .. i, "SecureActionButtonTemplate")
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetAttribute("useOnKeyDown", false)
    b:SetAttribute("shift-type1", "none")            -- a Shift-drag uses nothing
    b.hl = b:CreateTexture(nil, "HIGHLIGHT")
    b.hl:SetAllPoints()
    b.hl:SetColorTexture(1, 1, 1, 0.12)
    b.count = Text(b, 12, C.white)
    b.count:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -3, 2)
    b.words = Text(b, 12, GOLD)
    b.words:SetPoint("TOP", b, "BOTTOM", 0, -4)
    b:SetScript("PreClick", Before)
    b:SetScript("PostClick", function(...)
        local ok, err = pcall(After, ...)
        if not ok then M.err = "buttons: " .. tostring(err) end
    end)
    b:SetScript("OnEnter", function(self)
        if self.r then ItemTip(self, self.r.id, { "Click to use it", "Right-click: put it away until the next ready check", "Shift-drag: move these" }) end
    end)
    b:SetScript("OnLeave", Off)
    Drag(b, S.root, "at")
    S.buttons[i] = b
    return b
end

local function Build()
    if S.root then return true end
    if Fighting() then return false end
    -- the game hides the holder as a fight starts and shows it again after, whatever this does with what is in it
    local holder = CreateFrame("Frame", "PocketTweaksConsumables", UIParent, "SecureHandlerStateTemplate")
    holder:SetAllPoints(UIParent)
    if RegisterStateDriver then RegisterStateDriver(holder, "visibility", "[combat] hide; show") end
    local root = CreateFrame("Frame", nil, holder)
    root:SetFrameStrata("MEDIUM")
    root:SetMovable(true)
    root:SetClampedToScreen(true)
    Fill(root, { 0.03, 0.035, 0.045, 0.88 }):SetAllPoints()
    Edge(root, 1, 1, 1, 0.1)
    root.gone = Text(root, 11, C.bad)
    root.gone:SetPoint("TOP", root, "BOTTOM", 0, -4)
    root:Hide()
    S.root = root
    Drag(root, root, "at")                           -- the words and the edges move them as well as the buttons
    S.look = K.Grip(root, function() return S.drop ~= nil end)
    Put(root, "at", AT)
    return true
end

local function Names(rows, most)
    local t = {}
    for i, r in ipairs(rows) do
        if i > most then t[#t + 1] = (#rows - most) .. " more" break end
        t[#t + 1] = r.name
    end
    return table.concat(t, ", ")
end

local function DrawButtons(list, gone)
    if #list == 0 then if S.root then S.root:Hide() end return end
    if not Build() then return end
    local size, n = Size(), math.min(MOST, #list)
    S.root:SetSize(PAD * 2 + n * size + (n - 1) * GAP, PAD * 2 + size + 16)
    for i = 1, n do
        local b, r = Button(i), list[i]
        b.r = r
        b:SetSize(size, size)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", S.root, "TOPLEFT", PAD + (i - 1) * (size + GAP), -PAD)
        b.icon:SetTexture(M.Icon(r.id))
        b.icon:SetAlpha(1)
        Edge(b, GOLD[1], GOLD[2], GOLD[3])
        b.count:SetText(r.charges or r.have)
        b.words:SetText(r.left and M.Left(r.left) or "missing")
        local kind, what = M.Press(r)
        b:SetAttribute("type1", kind)
        b:SetAttribute("item1", kind == "item" and what or nil)
        b:SetAttribute("unit1", kind == "item" and "player" or nil)     -- a scroll goes on you, whoever is targeted
        b:SetAttribute("macrotext1", kind == "macro" and what or nil)
        b:Show()
    end
    for i = n + 1, #S.buttons do S.buttons[i]:Hide(); S.buttons[i].r = nil end
    S.root.gone:SetText(#gone > 0 and ("none left: " .. Names(gone, 2)) or "")
    S.root:Show()
end

-- "Ready. Everything on your list is on you", for a few seconds.
local function Say(head, words, color)
    if not S.said then
        local f = CreateFrame("Frame", nil, UIParent)
        f:SetFrameStrata("MEDIUM")
        f:SetHeight(36)
        Fill(f, { 0.03, 0.035, 0.045, 0.88 }):SetAllPoints()
        Edge(f, 1, 1, 1, 0.1)
        f.head = Text(f, 14, C.good)
        f.head:SetPoint("LEFT", f, "LEFT", 14, 0)
        f.words = Text(f, 14, C.words)
        f.words:SetPoint("LEFT", f.head, "RIGHT", 10, 0)
        S.said = f
    end
    local f = S.said
    Put(f, "at", AT)
    f.head:SetText(head)
    f.head:SetTextColor(color[1], color[2], color[3])
    f.words:SetText(words)
    f:SetWidth(math.ceil(Wide(f.head) + Wide(f.words)) + 38)
    f:Show()
    S.sayTill = GetTime() + SAID
    C_Timer.After(SAID + 0.1, function() if GetTime() >= S.sayTill then f:Hide() end end)
end

local function DrawMissing()
    if Fighting() then S.readyTill = 0; if S.said then S.said:Hide() end return end      -- the game has hidden the buttons
    local ready = AtReady()
    if not M.on or (Mode() == "off" and not (S.asked and ready)) or (Mode() == "ready" and not ready) or Out()
       or (not ready and M.Here() == "city") then DrawButtons({}) return end
    local list, gone, all, soonest = M.Missing(ready)
    for i = #list, 1, -1 do if S.away[list[i].it.id] then table.remove(list, i) end end
    DrawButtons(list, gone)
    if ready and S.report and #list == 0 and all > 0 then
        S.report = nil
        if #gone == 0 then Say("Ready.", "Everything on your list is on you", C.good)
        else Say("Nearly.", "None left: " .. Names(gone, 3), GOLD) end
    end
    -- look again when the next buff is about to run out, or as the ready check ends
    local wait = ready and S.readyTill - GetTime() or soonest
    if wait then
        local token = {}
        S.next = token
        C_Timer.After(math.max(1, math.min(wait + 0.5, 600)), function() if S.next == token then Refresh() end end)
    end
end

local function ReadyCheck(seconds, asked)
    S.readyTill, S.report, S.asked = GetTime() + seconds, true, asked
    wipe(S.away)
    Refresh()
end
function M.ShowReady()
    if Fighting() then ns.say("consumables: after the fight.") return end
    ReadyCheck(60, true)
    local list, gone, all = M.Missing(true)
    if all == 0 then ns.say("consumables: nothing on the list for " .. M.InUse().name:lower() .. " is put on beforehand.")
    elseif #list == 0 and #gone > 0 then ns.say("consumables: none left: " .. Names(gone, 6) .. ".") end
end

-------------------------------------------------------------------------------
-- One line in a city
-------------------------------------------------------------------------------
function M.Speaks() return M.on and M.db.city ~= false end       -- Restock at merchants leaves the reminding to this
local function Home() return not tonumber(M.db.cityY) and CITY_Y or nil end

local function BuildCity()
    local f = CreateFrame("Button", "PocketTweaksStockUp", UIParent)
    f:SetHeight(52)
    f:SetFrameStrata("MEDIUM")
    f:SetPoint("TOP", UIParent, "TOP", 0, tonumber(M.db.cityY) or CITY_Y)
    Fill(f, { 0.03, 0.035, 0.045, 0.9 }):SetAllPoints()
    Edge(f, 1, 1, 1, 0.1)
    f.pics = {}
    for i = 1, 3 do
        local p = Icon(f, 28)
        p:SetPoint("LEFT", f, "LEFT", 12 + (i - 1) * 32, 0)
        Edge(p, C.bad[1], C.bad[2], C.bad[3])
        f.pics[i] = p
    end
    f.head = Text(f, 14, C.white)
    f.sub = Text(f, 12, C.dim)
    f.sub:SetPoint("TOPLEFT", f.head, "BOTTOMLEFT", 0, -3)
    local b = CreateFrame("Button", nil, f)
    b:SetSize(96, 28)
    b:SetPoint("RIGHT", f, "RIGHT", -12, 0)
    b.bg = Fill(b, { BLUE[1] * 0.45, BLUE[2] * 0.45, BLUE[3] * 0.45 })
    b.bg:SetAllPoints()
    b.label = Text(b, 12, C.white)
    b.label:SetPoint("CENTER", b, "CENTER", 0, 0)
    b.label:SetText("Shopping list")
    f.go = b
    local function Click(_, button)
        if button == "RightButton" then S.leave = true; Refresh()
        elseif ns.ConsumablesWindow then ns.ConsumablesWindow(true, "shop") end
    end
    for _, x in ipairs({ f, b }) do
        x:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        x:SetScript("OnClick", Click)
        x:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:SetText("Short of", 1, 1, 1)
            for i, r in ipairs(S.lows or {}) do
                if i > 12 then GameTooltip:AddLine("and more", 0.6, 0.6, 0.6) break end
                GameTooltip:AddLine(("%s  %d / %d"):format(r.name, r.have, r.keep), 0.79, 0.8, 0.83)
            end
            GameTooltip:AddLine("Right-click: put this away until your next visit", C.dim[1], C.dim[2], C.dim[3])
            GameTooltip:Show()
        end)
        x:SetScript("OnLeave", Off)
    end
    f:Hide()
    S.city = f
    ns.Stack("top", f, Home)
    return f
end

local function DrawCity()
    local here = M.Here()
    if here ~= "city" then S.leave = nil end                   -- left the city: it speaks afresh next time
    local show = M.Speaks() and here == "city" and not S.leave and not Fighting() and not Out()
        and not (S.ah and S.ah:IsShown()) and not (M.WindowUp and M.WindowUp())
    local ready, all, low, lows
    if show then ready, all, low, lows = M.Progress() end
    if not show or low == 0 then
        if S.city then S.city:Hide() end
        return
    end
    local f = S.city or BuildCity()
    S.lows = lows
    for i, p in ipairs(f.pics) do
        p:SetShown(lows[i] ~= nil)
        if lows[i] then p.icon:SetTexture(M.Icon(lows[i].buy)) end
    end
    local x, short, l = 12 + math.min(3, #lows) * 32 + 6, all - ready, M.InUse()
    f.head:ClearAllPoints()
    f.head:SetPoint("TOPLEFT", f, "TOPLEFT", x, -10)
    f.head:SetText("Stock up before you go")
    f.sub:SetText(("%d %s short for %s"):format(short, short == 1 and "thing" or "things", l.name:lower()))
    f:SetWidth(x + math.ceil(math.max(Wide(f.head), Wide(f.sub))) + 24 + 96)
    f:Show()
end

-------------------------------------------------------------------------------
-- Beside the auction house
-------------------------------------------------------------------------------
-- Types the name into the auction house's own search and presses its button.
local function Search(name)
    local f, bar = AuctionHouseFrame, AuctionHouseFrame and AuctionHouseFrame.SearchBar
    local ok = f and f:IsShown() and bar and pcall(function()
        if f.SetDisplayMode and AuctionHouseFrameDisplayMode then f:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy) end
        bar.SearchBox:SetText(name)
        bar:StartSearch()
    end)
    if not ok then ns.say("consumables: open the game's own auction window to search for " .. name .. ".") end
end

local function BuildAH()
    local f = CreateFrame("Frame", "PocketTweaksShopping", UIParent)
    f:SetWidth(AH_W)
    f:SetFrameStrata("HIGH")
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    Drag(f, f, "ahAt")
    Fill(f, { 0, 0, 0, 0.92 }):SetAllPoints()
    Edge(f, 1, 1, 1, 0.1)
    f.head = Text(f, 13, BLUE)
    f.head:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -11)
    f.foot = Text(f, 11, C.dim)
    f.foot:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 14, 10)
    local x = CreateFrame("Button", nil, f)
    x:SetSize(28, 28)
    x:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, -3)
    x.label = Text(x, 14, C.dim)
    x.label:SetPoint("CENTER", x, "CENTER", 0, 0)
    x.label:SetText("x")
    x:SetScript("OnClick", function() S.ahAway = true; f:Hide() end)
    f:Hide()
    S.ah = f
    return f
end

local function AHRow(i)
    local r = S.rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, S.ah)
    r:SetSize(AH_W - 12, AH_ROW)
    r:SetPoint("TOPLEFT", S.ah, "TOPLEFT", 6, -(34 + (i - 1) * AH_ROW))
    r.hl = r:CreateTexture(nil, "HIGHLIGHT")
    r.hl:SetAllPoints()
    r.hl:SetColorTexture(1, 1, 1, 0.08)
    r.tick = r:CreateTexture(nil, "ARTWORK")
    r.tick:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
    r.tick:SetSize(14, 14)
    r.tick:SetPoint("LEFT", r, "LEFT", 6, 0)
    r.name = Text(r, 13, C.white)
    r.name:SetPoint("LEFT", r, "LEFT", 26, 0)
    r.name:SetWidth(AH_W - 100)
    r.name:SetJustifyH("LEFT")
    r.n = Text(r, 13, C.white)
    r.n:SetPoint("RIGHT", r, "RIGHT", -8, 0)
    r:SetScript("OnClick", function(self) if self.row then Search(self.row.name) end end)
    r:SetScript("OnEnter", function(self) if self.row then ItemTip(self, self.row.id, { "Click to search for it", ("%d in your bags, %d to keep"):format(M.Count(self.row.id), self.row.keep) }) end end)
    r:SetScript("OnLeave", Off)
    S.rows[i] = r
    return r
end

local function DrawAH()
    local other = ns.mods.ahrestock and ns.mods.ahrestock.on          -- a panel that does the buying stands there already
    if not (S.open and M.on and M.db.auction ~= false) or S.ahAway or other then
        if S.ah then S.ah:Hide() end
        return
    end
    -- the lines are those that were short as it opened, so that a line bought is ticked where it stood
    local now, shop = {}, M.Shopping()
    for _, row in ipairs(shop.auction) do
        now[row.id] = row
        local known
        for _, was in ipairs(S.wanted) do known = known or was.id == row.id end
        if not known then S.wanted[#S.wanted + 1] = row end
    end
    if #S.wanted == 0 then if S.ah then S.ah:Hide() end return end
    local f = S.ah or BuildAH()
    local n, left = math.min(AH_ROWS, #S.wanted), 0
    for i = 1, n do
        local r, was = AHRow(i), S.wanted[i]
        local row = now[was.id]
        local need = row and row.n or 0
        r.row = row or was
        r.name:SetText(r.row.name)
        r.tick:SetShown(need <= 0)
        r.n:SetText(need > 0 and need or (row and row.owed > 0 and "in the mail" or ""))
        local c = need > 0 and C.white or C.dim
        r.name:SetTextColor(c[1], c[2], c[3])
        r.n:SetTextColor(c[1], c[2], c[3])
        r:Show()
        if need > 0 then left = left + 1 end
    end
    for i = n + 1, #S.rows do S.rows[i]:Hide() end
    f.head:SetText("For " .. M.InUse().name:lower())
    f.foot:SetText(left == 0 and "All bought" or "Click a line to search for it")
    f:SetHeight(34 + n * AH_ROW + 30)
    f:ClearAllPoints()
    if type(M.db.ahAt) == "table" then Put(f, "ahAt", AT)
    elseif AuctionHouseFrame and AuctionHouseFrame:IsShown() then f:SetPoint("TOPLEFT", AuctionHouseFrame, "TOPRIGHT", 6, 0)
    else f:SetPoint("RIGHT", UIParent, "RIGHT", -60, 40) end
    f:Show()
end

-------------------------------------------------------------------------------
-- Listening
-------------------------------------------------------------------------------
function Refresh()
    for what, f in pairs({ buttons = DrawMissing, city = DrawCity, auction = DrawAH }) do
        local ok, err = pcall(f)
        if not ok then M.err = what .. ": " .. tostring(err) end
    end
end
M.watch[#M.watch + 1] = Refresh

local ev = CreateFrame("Frame")
for _, e in ipairs({ "READY_CHECK", "READY_CHECK_FINISHED", "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_DISABLED" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, event, _, seconds)
    if event == "PLAYER_REGEN_DISABLED" then
        if S.drop then S.drop() end
        return
    end
    if not M.on then return end
    if event == "READY_CHECK" then
        if Mode() ~= "off" and not Fighting() then ReadyCheck((type(seconds) == "number" and ns.plain(seconds) and seconds or 30) + 10) end
        return
    elseif event == "READY_CHECK_FINISHED" then
        S.readyTill = math.min(S.readyTill, GetTime() + 15)       -- long enough to press the last of them
    elseif event == "AUCTION_HOUSE_SHOW" then
        S.open, S.ahAway, S.wanted = true, nil, {}
        C_Timer.After(0.1, Refresh)                               -- once the game's window stands
        return
    elseif event == "AUCTION_HOUSE_CLOSED" then
        S.open = nil
    elseif event == "PLAYER_ENTERING_WORLD" then
        wipe(S.away)
        S.asked = nil
    end
    Refresh()
end)

-------------------------------------------------------------------------------
-- Settings
-------------------------------------------------------------------------------
local SHOW = { always = "as soon as one is missing", ready = "at a ready check", off = "off" }

function M.ResetPlace()
    M.db.at, M.db.ahAt, M.db.cityY = nil, nil, nil
    if S.root and not Fighting() then Put(S.root, "at", AT) end
    if S.city then S.city:ClearAllPoints(); S.city:SetPoint("TOP", UIParent, "TOP", 0, CITY_Y); ns.Stack("top", S.city, Home) end
    Refresh()
end

M.options = {}
function M:BuildOptions()
    local o = M.options
    wipe(o)
    o[1] = { type = "button", label = "Open the consumables window", func = function() if ns.ConsumablesWindow then ns.ConsumablesWindow(true) end end }
    o[2] = { type = "choice", label = "Buttons for what is missing", values = { SHOW.always, SHOW.ready, SHOW.off },
             tip = "Before a pull, what is missing or nearly out stands on the screen: click one to use it. In a raid for the raid night list, in a dungeon for the dungeon list. They are never there in a fight. Shift-drag moves them.",
             get = function() return SHOW[Mode()] end,
             set = function(v) M.db.show = v == SHOW.off and "off" or v == SHOW.ready and "ready" or nil; S.asked = nil; Refresh() end }
    o[3] = { type = "slider", label = "Nearly out: minutes left", min = 0, max = 10, step = 1, tip = "A buff with this little left counts as missing. At a ready check it is at least five.",
             get = function() return tonumber(M.db.below) or 2 end, set = function(v) M.db.below = v; Refresh() end }
    o[4] = { type = "slider", label = "Size of the buttons", min = 28, max = 72, step = 2, get = Size, set = function(v) M.db.size = v; Refresh() end }
    o[5] = { type = "toggle", label = "One line in a city when you are short", tip = "Consumables, what merchants sell and ammo share the one line. Right-click it to put it away until your next visit.",
             get = function() return M.db.city ~= false end,
             set = function(on) if on then M.db.city = nil else M.db.city = false end; Refresh(); if ns.restockList then ns.restockList.Refresh() end end }
    o[6] = { type = "slider", label = "That line: distance from the top", min = 0, max = 800, step = 5,
             get = function() return -(tonumber(M.db.cityY) or CITY_Y) end,
             set = function(v)
                 M.db.cityY = -v
                 if S.city then S.city:ClearAllPoints(); S.city:SetPoint("TOP", UIParent, "TOP", 0, -v); ns.Stack("top", S.city, Home) end
             end }
    o[7] = { type = "toggle", label = "The list beside the auction house", tip = "What is still to buy, ticked off as it is bought. Click a line to search for it. Shift-drag moves it.",
             get = function() return M.db.auction ~= false end, set = function(on) if on then M.db.auction = nil else M.db.auction = false end; Refresh() end }
    o[8] = { type = "button", label = "Put everything back where it started", func = M.ResetPlace }
end

M._screen = { S = S, Refresh = Refresh, Search = Search, ReadyCheck = ReadyCheck }
