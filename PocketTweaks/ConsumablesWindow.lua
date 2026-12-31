-- The consumables window: your lists along the top, what is on them in the middle, the one you chose on the right.
--
-- WHAT IT DOES
--   Each list (raid night, dungeons, levelling, your own) shows what is on you with the time left, what is missing, and
--   how many you hold of how many you want. Drop an item on it to add it, or take over everything that is on you now,
--   or start from the list for your spec. The shopping list adds up what is short: what to buy at the auction house and
--   what Restock at merchants buys by itself.
--
--     /pt consumables          open or close it
--     /pt consumables shop     open it on the shopping list
--
-- It is a plain window: nothing in it is protected, so it opens, closes and takes changes in a fight as well.

local ADDON, ns = ...
local M = ns.consumables
local K = ns.kit
if not (M and K) then return end

local C, Text, Fill, Edge = K.C, K.Text, K.Fill, K.Edge
local NAME = "PocketTweaksConsumablesWindow"
local W, H, HEAD, TABS, NAV, SIDE, ROW, ROWS, DROP = 960, 664, 54, 36, 196, 262, 34, 14, 34
local TOP = HEAD + TABS
local BLUE, GOLD = { 0.5, 0.83, 1 }, { 1, 0.82, 0.2 }

local S = { page = "all", rows = {}, nav = {}, tabs = {}, offset = 0, length = "mid", untick = {} }
local Draw

local function Tip(f, title, words)
    f:SetScript("OnEnter", function(self)
        if self.hover then self.hover(true) end
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(title, 1, 1, 1)
        if words then GameTooltip:AddLine(words, 0.79, 0.8, 0.83, true) end
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function(self)
        if self.hover then self.hover(false) end
        if GameTooltip then GameTooltip:Hide() end
    end)
end

local function Push(parent, w, words, func, title, tip)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, 26)
    b.bg = Fill(b, { 0.16, 0.17, 0.2 })
    b.bg:SetAllPoints()
    b.label = Text(b, 12, C.white)
    b.label:SetPoint("CENTER", b, "CENTER", 0, 0)
    b.label:SetText(words)
    function b.paint(over)
        if b.lit then b.bg:SetColorTexture(BLUE[1] * 0.45, BLUE[2] * 0.45, BLUE[3] * 0.45)
        elseif over then b.bg:SetColorTexture(0.24, 0.26, 0.31)
        else b.bg:SetColorTexture(0.16, 0.17, 0.2) end
    end
    function b.Light(on) b.lit = on and true or false; b.paint(false) end
    b.hover = b.paint
    b:RegisterForClicks("LeftButtonUp")
    b:SetScript("OnClick", func)
    if title then Tip(b, title, tip) else
        b:SetScript("OnEnter", function() b.paint(true) end)
        b:SetScript("OnLeave", function() b.paint(false) end)
    end
    return b
end

-- "[-] 3 hours [+]": step(by) is called with -1 or 1, or five times that with Shift held.
local function Stepper(parent, wide, step)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(wide, 26)
    local function By(n) return function() step(n * (IsShiftKeyDown and IsShiftKeyDown() and 5 or 1)) end end
    f.less = Push(f, 26, "-", By(-1))
    f.less:SetPoint("LEFT", f, "LEFT", 0, 0)
    f.more = Push(f, 26, "+", By(1))
    f.more:SetPoint("RIGHT", f, "RIGHT", 0, 0)
    f.value = Text(f, 14, C.white)
    f.value:SetPoint("CENTER", f, "CENTER", 0, 0)
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", function(_, d) step(d) end)
    return f
end

local function Colour(fs, c) fs:SetTextColor(c[1], c[2], c[3]) end

-------------------------------------------------------------------------------
-- A small box with a text to copy
-------------------------------------------------------------------------------
local function CopyBox(head, text)
    local f = S.copy
    if not f then
        f = CreateFrame("Frame", "PocketTweaksCopyList", UIParent)
        f:SetSize(560, 84)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 140)
        f:SetFrameStrata("DIALOG")
        f:EnableMouse(true)
        Fill(f, { 0, 0, 0, 0.98 }):SetAllPoints()
        Edge(f, BLUE[1], BLUE[2], BLUE[3], 0.6)
        f.head = Text(f, 13, C.words)
        f.head:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -14)
        local e = CreateFrame("EditBox", nil, f)
        e:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 12, 12)
        e:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 12)
        e:SetHeight(24)
        e:SetAutoFocus(false)
        e:SetFont(STANDARD_TEXT_FONT, 12, "")
        e:SetTextInsets(6, 6, 0, 0)
        Fill(e, { 0.12, 0.13, 0.16 }):SetAllPoints()
        e:SetScript("OnEscapePressed", function() f:Hide() end)
        e:SetScript("OnEnterPressed", function() f:Hide() end)
        e:SetScript("OnTextChanged", function(self, byUser) if byUser then self:SetText(f.text or ""); self:HighlightText() end end)
        e:SetScript("OnKeyUp", function(_, key) if key == "C" and IsControlKeyDown() then f:Hide() end end)
        f.box = e
        if type(UISpecialFrames) == "table" then UISpecialFrames[#UISpecialFrames + 1] = "PocketTweaksCopyList" end
        S.copy = f
    end
    f.text = text
    f.head:SetText(head)
    f.box:SetText(text)
    f:Show()
    f.box:SetFocus()
    f.box:HighlightText()
end

-------------------------------------------------------------------------------
-- Auctionator, where it is there
-------------------------------------------------------------------------------
local function Auctionator()
    local a = _G.Auctionator
    local api = type(a) == "table" and type(a.API) == "table" and a.API.v1
    return type(api) == "table" and type(api.CreateShoppingList) == "function" and api or nil
end

-- One line of its shopping list: the exact name and how many, as it writes it itself.
local function Term(api, row)
    if type(api.ConvertToSearchString) == "function" then
        local ok, s = pcall(api.ConvertToSearchString, ADDON, { searchString = row.name, isExact = true, quantity = row.n })
        if ok and type(s) == "string" and s ~= "" then return s end
    end
    return table.concat({ '"' .. row.name .. '"', "", "", "", "", "", "", "", "", "", "", "#", "", tostring(row.n) }, ";")
end

local function ToBuy()
    local out = {}
    for _, row in ipairs(M.Shopping().auction) do if row.n > 0 and not row.unknown then out[#out + 1] = row end end
    return out
end

local function ListName()
    local who = UnitName("player")
    return M.InUse().name .. (type(who) == "string" and ns.plain(who) and (", " .. who) or "")
end

local function Send()
    local api, terms = Auctionator(), {}
    if not api then return end
    for _, row in ipairs(ToBuy()) do terms[#terms + 1] = Term(api, row) end
    if #terms == 0 then S.note = "Nothing to buy there" Draw() return end
    local ok = pcall(api.CreateShoppingList, ADDON, ListName(), terms)
    S.note = ok and ("In Auctionator as \"" .. ListName() .. "\"") or "Auctionator would not take it"
    Draw()
end

-- The list as text. With Auctionator here it is what the Import box on its Shopping tab takes, for another account.
local function CopyText()
    local api, t = Auctionator(), {}
    for _, row in ipairs(ToBuy()) do t[#t + 1] = api and Term(api, row) or (row.n .. " " .. row.name) end
    if #t == 0 then S.note = "Nothing to buy there" Draw() return end
    if api then CopyBox("Ctrl+C copies it. In Auctionator: Shopping, Import, paste.", ListName() .. "^" .. table.concat(t, "^"))
    else CopyBox("Ctrl+C copies it.", table.concat(t, ", ")) end
end

-------------------------------------------------------------------------------
-- What a page holds
-------------------------------------------------------------------------------
local PARTS = { { "you", "ON YOU" }, { "fight", "IN THE FIGHT" } }
local SAYS = {
    missing = { "missing", GOLD }, none = { "none left", C.bad }, eating = { "eating", GOLD }, stronger = { "a stronger one is on you", C.dim },
    other = { "another flask is on you", C.dim },
}

local function Said(r)
    if r.state == "on" then return r.left and ("on you, " .. M.Left(r.left)) or "on you", C.good end
    if r.state == "level" then return "from level " .. r.needs, C.dim end
    local s = SAYS[r.state]
    if s then return s[1], s[2] end
    if r.charges then return r.charges .. (r.charges == 1 and " charge" or " charges"), C.dim end
    return "", C.dim
end

local function Starters()
    local _, class = UnitClass("player")
    local out = {}
    for _, l in ipairs(ns.starterLists or {}) do if l.class == class then out[#out + 1] = l end end
    return out
end
local function StarterItems(l) return l[S.length] or l.mid or {} end
local function OnList()
    local on = {}
    for _, r in ipairs(M.Lines()) do on[r.it.id] = true end
    return on
end

-- { title } or { r = a line } or { shop = a row } or { start = { id, gain } } or { say = words }
local function Lines()
    local t = {}
    if S.page == "shop" then
        local shop = M.Shopping()
        t[1] = { title = "AUCTION HOUSE" }
        for _, row in ipairs(shop.auction) do t[#t + 1] = { shop = row } end
        if #shop.auction == 0 then t[#t + 1] = { say = "Nothing to buy there." } end
        t[#t + 1] = { title = "MERCHANTS" }
        for _, row in ipairs(shop.goods) do t[#t + 1] = { shop = row, goods = true } end
        if #shop.goods == 0 then t[#t + 1] = { say = M.Selling() and "Nothing short." or "Restock at merchants is off." } end
        return t
    end
    if S.page == "starter" then
        local l = S.starter
        if not l then return { { say = "There is no list for your class yet." } } end
        t[1] = { title = l.name:upper() }
        for _, e in ipairs(StarterItems(l)) do t[#t + 1] = { start = e } end
        return t
    end
    local rows = M.Lines()
    for _, p in ipairs(PARTS) do
        if S.page == "all" or S.page == p[1] then
            local n = #t
            t[n + 1] = { title = p[2] }
            for _, r in ipairs(rows) do if r.sect == p[1] then t[#t + 1] = { r = r } end end
            if #t == n + 1 then if S.page == "all" then t[#t] = nil else t[#t + 1] = { say = "Nothing here yet. Drop an item below." } end end
        end
    end
    if S.page == "all" or S.page == "goods" then
        local goods = M.Goods()
        if #goods > 0 or S.page == "goods" then t[#t + 1] = { title = "FROM MERCHANTS" .. (M.Selling() and "" or " (Restock at merchants is off)") } end
        for _, r in ipairs(goods) do t[#t + 1] = { r = r } end
        if #goods == 0 and S.page == "goods" then t[#t + 1] = { say = "Water, plain food, reagents, ammo. Drop one below." } end
    end
    return t
end

local function KeyOf(r) return r.goods and "g" .. r.listed or "i" .. r.it.id end

-- An item on the mouse goes on the list.
local function Take()
    if type(GetCursorInfo) ~= "function" then return false end
    local kind, id = GetCursorInfo()
    if kind ~= "item" or type(id) ~= "number" then return false end
    ClearCursor()
    local said = M.Add(id)
    S.key = (said == "goods" and "g" or "i") .. id
    S.note = said == "there" and "It is on the list already" or nil
    if S.page ~= "all" and S.page ~= "shop" then S.page = "all" end
    Draw()
    return true
end

-------------------------------------------------------------------------------
-- Building
-------------------------------------------------------------------------------
local function NewRow(i)
    local r = CreateFrame("Button", nil, S.win)
    r:SetSize(W - NAV - SIDE - 24, ROW)
    r:SetPoint("TOPLEFT", S.win, "TOPLEFT", NAV + 12, -(TOP + 10 + (i - 1) * ROW))
    r.bg = Fill(r, { 0, 0, 0, 0 })
    r.bg:SetAllPoints()
    r.line = Fill(r, C.line, "BORDER")
    r.line:SetHeight(1)
    r.line:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 0, 0)
    r.line:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", 0, 0)
    r.title = Text(r, 12, BLUE)
    r.title:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 8, 7)
    local p = CreateFrame("Frame", nil, r)
    p:SetSize(26, 26)
    p:SetPoint("LEFT", r, "LEFT", 8, 0)
    Fill(p, { 0, 0, 0, 0.65 }):SetAllPoints()
    p.icon = p:CreateTexture(nil, "ARTWORK")
    p.icon:SetPoint("TOPLEFT", 1, -1)
    p.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    p.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.pic = p
    r.name = Text(r, 14, C.white)
    r.name:SetPoint("LEFT", r, "LEFT", 44, 0)
    r.name:SetWidth(236)
    r.name:SetJustifyH("LEFT")
    r.say = Text(r, 12, C.dim)
    r.say:SetPoint("RIGHT", r, "RIGHT", -92, 0)
    r.keep = Text(r, 14, C.dim)
    r.keep:SetPoint("RIGHT", r, "RIGHT", -10, 0)
    r.have = Text(r, 14, C.white)
    r.have:SetPoint("RIGHT", r.keep, "LEFT", -4, 0)
    r:RegisterForClicks("LeftButtonUp")
    r:SetScript("OnReceiveDrag", Take)
    r:SetScript("OnClick", function(self)
        if Take() then return end
        local l = self.of
        if not l then return end
        if l.r then S.key = KeyOf(l.r) S.note = nil
        elseif l.start then S.untick[l.start[1]] = not S.untick[l.start[1]] or nil end
        Draw()
    end)
    r:SetScript("OnEnter", function(self)
        local l = self.of
        local id = l and (l.r and l.r.id or l.shop and l.shop.id or l.start and l.start[1])
        if not id then return end
        local words = l.start and { S.untick[id] and "Click to take it as well" or "Click to leave it out" } or l.r and { "Click to change it" } or {}
        if l.shop and l.shop.made then words[#words + 1] = "For " .. M.Name(l.shop.made) .. ": " .. ns.consumeMade[l.shop.made].from end
        M.ItemTip(self, id, words)
    end)
    r:SetScript("OnLeave", M.TipOff)
    S.rows[i] = r
    return r
end

local function NewNav(i)
    local b = CreateFrame("Button", nil, S.win)
    b:SetSize(NAV, 32)
    b:SetPoint("TOPLEFT", S.win, "TOPLEFT", 0, -(TOP + 10 + (i - 1) * 32))
    b.bg = Fill(b, { BLUE[1], BLUE[2], BLUE[3], 0.13 })
    b.bg:SetAllPoints()
    b.bar = Fill(b, BLUE, "ARTWORK")
    b.bar:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
    b.bar:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
    b.bar:SetWidth(2)
    b.label = Text(b, 13, C.words)
    b.label:SetPoint("LEFT", b, "LEFT", 18, 0)
    b.count = Text(b, 11, C.dim)
    b.count:SetPoint("RIGHT", b, "RIGHT", -14, 0)
    b:RegisterForClicks("LeftButtonUp")
    b:SetScript("OnClick", function() S.page, S.offset, S.note = b.page, 0, nil; Draw() end)
    S.nav[i] = b
    return b
end

local function Rename(tab)
    local e = S.edit
    if not e then
        e = CreateFrame("EditBox", nil, S.win)
        e:SetHeight(24)
        e:SetAutoFocus(false)
        e:SetFont(STANDARD_TEXT_FONT, 13, "")
        e:SetMaxLetters(18)
        e:SetTextInsets(8, 8, 0, 0)
        e:SetFrameLevel(S.win:GetFrameLevel() + 20)
        Fill(e, { 0.12, 0.13, 0.16 }):SetAllPoints()
        e:SetScript("OnEscapePressed", function(self) self:Hide() end)
        e:SetScript("OnEnterPressed", function(self) M.RenameList(self.key, self:GetText()); self:Hide(); Draw() end)
        e:SetScript("OnEditFocusLost", function(self) self:Hide() end)
        S.edit = e
    end
    e.key = tab.key
    e:ClearAllPoints()
    e:SetPoint("LEFT", tab, "LEFT", 0, 0)
    e:SetWidth(170)
    e:SetText(tab.name)
    e:Show()
    e:SetFocus()
    e:HighlightText()
end

local function NewTab(i)
    local b = CreateFrame("Button", nil, S.win)
    b:SetHeight(TABS)
    b.label = Text(b, 13, C.words)
    b.label:SetPoint("CENTER", b, "CENTER", 0, 0)
    b.bar = Fill(b, BLUE, "ARTWORK")
    b.bar:SetHeight(2)
    b.bar:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 12, 0)
    b.bar:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -12, 0)
    b:RegisterForClicks("LeftButtonUp")
    b:SetScript("OnDoubleClick", function(self) if self.own then Rename(self) end end)
    b:SetScript("OnClick", function(self)
        S.offset, S.key, S.note = 0, nil, nil
        if self.key then
            if S.page == "starter" then S.page = "all" end
            M.Use(self.key)
        else
            local key = M.NewList()
            Draw()
            for _, t in ipairs(S.tabs) do if key and t.key == key then Rename(t) end end
        end
        Draw()
    end)
    Tip(b, "", nil)
    b:SetScript("OnEnter", function(self)
        self.label:SetTextColor(1, 1, 1)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(self.key and self.name or "A list of your own", 1, 1, 1)
        local words = self.own and "Double-click to rename it." or self.place and ("In " .. self.place .. " this list is used by itself, whichever is chosen here.")
            or self.key and "What you level with. New things on it move up as you do." or "For an alt run, PvP, a world boss."
        GameTooltip:AddLine(words, 0.79, 0.8, 0.83, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function(self) Colour(self.label, self.on and BLUE or C.words); M.TipOff() end)
    S.tabs[i] = b
    return b
end

local function Label(parent, words, at, x, y)
    local t = Text(parent, 12, C.dim)
    t:SetPoint("TOPLEFT", parent, at or "TOPLEFT", x, y)
    t:SetText(words)
    return t
end

local function BuildSide(side)
    local wide = SIDE - 28
    -- one line of the list
    local one = CreateFrame("Frame", nil, side)
    one:SetAllPoints(side)
    S.one = one
    local p = CreateFrame("Frame", nil, one)
    p:SetSize(42, 42)
    p:SetPoint("TOPLEFT", one, "TOPLEFT", 14, -16)
    Fill(p, { 0, 0, 0, 0.65 }):SetAllPoints()
    p.icon = p:CreateTexture(nil, "ARTWORK")
    p.icon:SetPoint("TOPLEFT", 1, -1)
    p.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    p.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    Edge(p, BLUE[1], BLUE[2], BLUE[3])
    one.pic = p
    one.name = Text(one, 14, BLUE)
    one.name:SetPoint("TOPLEFT", p, "TOPRIGHT", 10, -3)
    one.name:SetWidth(SIDE - 82)
    one.name:SetJustifyH("LEFT")
    one.gives = Text(one, 12, C.dim)
    one.gives:SetPoint("TOPLEFT", one.name, "BOTTOMLEFT", 0, -5)
    one.gives:SetWidth(SIDE - 82)
    one.gives:SetJustifyH("LEFT")
    Label(one, "Keep", nil, 14, -76)
    one.keep = Stepper(one, 116, function(by)
        local r = S.sel
        if r then M.SetKeep(r, r.keep + by * (r.goods and r.keep + by >= 20 and 10 or 1)) end
    end)
    one.keep:SetPoint("TOPLEFT", one, "TOPLEFT", 14, -94)
    one.auto = Push(one, wide - 122, "Work it out", function() if S.sel then M.SetKeep(S.sel, nil) end end, "Work it out", "Back to what the hours of this list ask for.")
    one.auto:SetPoint("LEFT", one.keep, "RIGHT", 6, 0)
    one.why = Text(one, 12, C.dim)
    one.why:SetPoint("TOPLEFT", one, "TOPLEFT", 14, -130)
    one.why:SetWidth(wide)
    one.why:SetJustifyH("LEFT")
    one.why:SetWordWrap(true)
    one.askLabel = Label(one, "Remind me when it's missing", nil, 14, -178)
    one.ask = {}
    local third = math.floor((wide - 8) / 3)
    for i, a in ipairs({ { nil, "" }, { "any", "Anywhere" }, { false, "Never" } }) do
        one.ask[i] = Push(one, third, a[2], function() if S.sel then M.SetAsk(S.sel, a[1]) end end)
        one.ask[i]:SetPoint("TOPLEFT", one, "TOPLEFT", 14 + (i - 1) * (third + 4), -196)
    end
    one.upLabel = Label(one, "When a better one comes along", nil, 14, -242)
    local half = math.floor((wide - 4) / 2)
    one.up = {
        Push(one, half, "Move up", function() if S.sel then M.SetUp(S.sel, true) end end, "Move up", "It stands for the best of its kind you can use at your level. What you hold of a lesser one is used first."),
        Push(one, half, "Just this one", function() if S.sel then M.SetUp(S.sel, false) end end),
    }
    one.up[1]:SetPoint("TOPLEFT", one, "TOPLEFT", 14, -260)
    one.up[2]:SetPoint("TOPLEFT", one, "TOPLEFT", 14 + half + 4, -260)
    one.sell = Push(one, wide, "Restock at merchants is off: switch it on", function()
        if ns.mods.restock then ns.SetModule(ns.mods.restock, true) end
        Draw()
    end, "Restock at merchants", "Buys what you are short of as a merchant who sells it opens, up to 5 gold a visit unless you change it.")
    one.sell:SetPoint("TOPLEFT", one, "TOPLEFT", 14, -178)
    S.undo = Push(side, wide, "Undo the last change", function() M.Undo(); S.note = nil end)
    S.undo:SetPoint("BOTTOMLEFT", side, "BOTTOMLEFT", 14, 14)
    one.off = Push(one, wide, "Take it off the list", function() if S.sel then M.Remove(S.sel); S.key = nil end; Draw() end)
    one.off:SetPoint("BOTTOMLEFT", side, "BOTTOMLEFT", 14, 45)
    one.higher = Push(one, half, "Higher", function() if S.sel then M.Move(S.sel, -1) end end)
    one.higher:SetPoint("BOTTOMLEFT", side, "BOTTOMLEFT", 14, 76)
    one.lower = Push(one, half, "Lower", function() if S.sel then M.Move(S.sel, 1) end end)
    one.lower:SetPoint("BOTTOMLEFT", side, "BOTTOMLEFT", 14 + half + 4, 76)

    -- the shopping list
    local shop = CreateFrame("Frame", nil, side)
    shop:SetAllPoints(side)
    S.shop = shop
    shop.head = Text(shop, 14, BLUE)
    shop.head:SetPoint("TOPLEFT", shop, "TOPLEFT", 14, -16)
    shop.words = Text(shop, 12, C.dim)
    shop.words:SetPoint("TOPLEFT", shop.head, "BOTTOMLEFT", 0, -8)
    shop.words:SetWidth(wide)
    shop.words:SetJustifyH("LEFT")
    shop.words:SetWordWrap(true)
    shop.sell = Push(shop, wide, "Switch on Restock at merchants", function()
        if ns.mods.restock then ns.SetModule(ns.mods.restock, true) end
        Draw()
    end)
    shop.sell:SetPoint("BOTTOMLEFT", side, "BOTTOMLEFT", 14, 107)
    shop.send = Push(shop, wide, "Send to Auctionator", Send, "Send to Auctionator", "Makes a shopping list there, on its Shopping tab. One of the same name is replaced.")
    shop.send:SetPoint("BOTTOMLEFT", side, "BOTTOMLEFT", 14, 76)
    shop.copy = Push(shop, wide, "Copy the list", CopyText)
    shop.copy:SetPoint("BOTTOMLEFT", side, "BOTTOMLEFT", 14, 45)

    -- the lists to start from
    local st = CreateFrame("Frame", nil, side)
    st:SetAllPoints(side)
    S.start = st
    Label(st, "Your spec", nil, 14, -16)
    st.specs = {}
    st.lengthLabel = Label(st, "How long your fights last", nil, 14, -16)
    st.length = {}
    for i, l in ipairs({ { "short", "1 to 2 min" }, { "mid", "2 to 4" }, { "long", "over 4" } }) do
        st.length[i] = Push(st, third, l[2], function() S.length = l[1]; Draw() end)
        st.length[i].key = l[1]
    end
    st.words = Text(st, 12, C.dim)
    st.words:SetWidth(wide)
    st.words:SetJustifyH("LEFT")
    st.words:SetWordWrap(true)
    st.add = Push(st, wide, "", function()
        local ids = {}
        for _, e in ipairs(S.starter and StarterItems(S.starter) or {}) do if not S.untick[e[1]] then ids[#ids + 1] = e[1] end end
        local n = M.AddAll(ids)
        S.page, S.key, S.offset = "all", nil, 0
        S.note = n == 0 and "They are on the list already" or ("%d added to %s"):format(n, M.InUse().name:lower())
        Draw()
    end)
    st.add.Light(true)
    st.add:SetPoint("BOTTOMLEFT", side, "BOTTOMLEFT", 14, 45)
end

local function Build()
    local win = CreateFrame("Frame", NAME, UIParent)
    S.win = win
    win:Hide()
    win:SetSize(W, H)
    win:SetFrameStrata("HIGH")
    win:SetToplevel(true)
    win:SetClampedToScreen(true)
    win:SetMovable(true)
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", function(f) f:StartMoving() end)
    win:SetScript("OnDragStop", function(f)
        f:StopMovingOrSizing()
        local point, _, rel, x, y = f:GetPoint(1)
        if point then M.db.window = { point, math.floor((tonumber(x) or 0) + 0.5), math.floor((tonumber(y) or 0) + 0.5), rel or point } end
    end)
    win:SetScript("OnReceiveDrag", Take)
    win:SetScript("OnMouseUp", function() Take() end)
    local at = type(M.db.window) == "table" and M.db.window or { "CENTER", 0, 20, "CENTER" }
    win:SetPoint(at[1] or "CENTER", UIParent, at[4] or at[1] or "CENTER", tonumber(at[2]) or 0, tonumber(at[3]) or 0)
    Fill(win, C.bg):SetAllPoints()
    Edge(win, 1, 1, 1, 0.1)
    local top = Fill(win, BLUE, "ARTWORK")
    top:SetPoint("TOPLEFT", win, "TOPLEFT", 0, 0)
    top:SetPoint("TOPRIGHT", win, "TOPRIGHT", 0, 0)
    top:SetHeight(2)
    if type(UISpecialFrames) == "table" then UISpecialFrames[#UISpecialFrames + 1] = NAME end      -- Escape closes it

    -- the top: how ready you are
    local title = Text(win, 18, BLUE)
    title:SetPoint("LEFT", win, "TOPLEFT", 18, -HEAD / 2)
    title:SetText("Consumables")
    S.ready = Text(win, 12, C.dim)
    S.ready:SetPoint("LEFT", title, "RIGHT", 18, 0)
    S.track = Fill(win, { 1, 1, 1, 0.12 }, "BORDER")
    S.track:SetSize(146, 6)
    S.track:SetPoint("LEFT", S.ready, "RIGHT", 14, 0)
    S.bar = Fill(win, C.good, "ARTWORK")
    S.bar:SetHeight(6)
    S.bar:SetPoint("LEFT", S.track, "LEFT", 0, 0)
    S.of = Text(win, 13, C.white)
    S.of:SetPoint("LEFT", S.track, "RIGHT", 14, 0)
    local close = CreateFrame("Button", nil, win)
    close:SetSize(28, 28)
    close:SetPoint("RIGHT", win, "TOPRIGHT", -10, -HEAD / 2)
    close.text = Text(close, 20, C.dim)
    close.text:SetPoint("CENTER", close, "CENTER", 0, 1)
    close.text:SetText("\195\151")
    close:SetScript("OnEnter", function(self) self.text:SetTextColor(1, 1, 1) end)
    close:SetScript("OnLeave", function(self) Colour(self.text, C.dim) end)
    close:SetScript("OnClick", function() win:Hide() end)
    S.toShop = Push(win, 130, "", function() S.page, S.offset, S.note = S.page == "shop" and "all" or "shop", 0, nil; Draw() end)
    S.toShop:SetPoint("RIGHT", win, "TOPRIGHT", -48, -HEAD / 2)
    S.off = Push(win, 214, "Consumables is off: switch it on", function() ns.SetModule(M, true); Draw() end)
    S.off.Light(true)
    S.off:SetPoint("RIGHT", S.toShop, "LEFT", -6, 0)
    for _, y in ipairs({ HEAD, TOP }) do
        local under = Fill(win, C.line, "ARTWORK")
        under:SetHeight(1)
        under:SetPoint("TOPLEFT", win, "TOPLEFT", 0, -y)
        under:SetPoint("TOPRIGHT", win, "TOPRIGHT", 0, -y)
    end
    for _, x in ipairs({ NAV, W - SIDE }) do
        local v = Fill(win, C.line, "ARTWORK")
        v:SetWidth(1)
        v:SetPoint("TOPLEFT", win, "TOPLEFT", x, -TOP)
        v:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", x, 0)
    end

    -- the foot of the left side, from the bottom up
    local wide = NAV - 28
    local function Foot(y, words, func, title2, tip)
        local b = Push(win, wide, words, func, title2, tip)
        b:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", 14, y)
        return b
    end
    Foot(14, "More settings", function()
        if ns.ToggleUI then ns.ToggleUI(true) end
        if ns.ui and ns.ui.Select then ns.ui.Select(M) end
    end)
    S.put = Foot(45, "Put on what's missing", function() win:Hide(); M.ShowReady() end, "Put on what's missing", "Closes this window and shows what is missing as buttons to click, as a ready check does.")
    S.starters = Foot(76, "Start from my spec's list", function() S.page, S.offset, S.untick, S.note = "starter", 0, {}, nil; Draw() end,
        "Start from my spec's list", "What your spec gets the most from. You choose what to take before anything is added.")
    S.worn = Foot(107, "Add what's on me now", function()
        S.note = "Looking..."
        Draw()
        M.AddWorn(function(names, all)
            S.note = #names > 0 and (#names .. " added") or all > 0 and "They are on the list already" or "Nothing it knows is on you"
            Draw()
        end)
    end, "Add what's on me now", "Every elixir, flask and scroll that is on you goes on the list. So do your food and weapon oil, when there is one kind of each in your bags.")
    S.drop = Foot(138, "Delete this list", function() M.DropList(M.InUse().key); S.key = nil; Draw() end, "Delete this list", "Undo the last change brings it back.")
    S.spareIs = Stepper(win, wide, function(by) M.SetSpare(M.InUse().spare + by) end)
    S.spareIs:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", 14, 176)
    S.spareWords = Text(win, 12, C.dim)
    S.spareWords:SetPoint("BOTTOMLEFT", S.spareIs, "TOPLEFT", 0, 5)
    S.hoursIs = Stepper(win, wide, function(by) M.SetHours(M.InUse().hours + by * 0.5) end)
    S.hoursIs:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", 14, 228)
    S.hoursWords = Text(win, 12, C.dim)
    S.hoursWords:SetPoint("BOTTOMLEFT", S.hoursIs, "TOPLEFT", 0, 5)

    -- the middle
    local box = CreateFrame("Button", nil, win)
    box:SetSize(W - NAV - SIDE - 24, DROP)
    box:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", NAV + 12, 34)
    Edge(box, 1, 1, 1, 0.16)
    box.label = Text(box, 12, C.dim)
    box.label:SetPoint("CENTER", box, "CENTER", 0, 0)
    box.label:SetText("Drop an item here to add it")
    box:SetScript("OnReceiveDrag", Take)
    box:SetScript("OnClick", function() if not Take() then S.note = "Pick an item up from your bags first"; Draw() end end)
    S.box = box
    S.foot = Text(win, 11, C.dim)
    S.foot:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", NAV + 20, 12)
    win:EnableMouseWheel(true)
    win:SetScript("OnMouseWheel", function(_, d) S.offset = (S.offset or 0) - d * 2; Draw() end)

    local side = CreateFrame("Frame", nil, win)
    side:SetPoint("TOPRIGHT", win, "TOPRIGHT", 0, -TOP)
    side:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", 0, 0)
    side:SetWidth(SIDE)
    BuildSide(side)

    win:SetScript("OnShow", function() Draw(); M.Tell() end)
    win:SetScript("OnHide", function() S.note = nil; if S.edit then S.edit:Hide() end; M.Tell() end)
end

function M.WindowUp() return S.win ~= nil and S.win:IsShown() and true or false end

-------------------------------------------------------------------------------
-- Drawing
-------------------------------------------------------------------------------
local PLACE = { raid = "Raids", dungeon = "Dungeons" }

local function DrawOne()
    local one, r = S.one, S.sel
    one:SetShown(r ~= nil)
    if not r then return end
    one.pic.icon:SetTexture(M.Icon(r.buy))
    one.name:SetText((M.Name(r.buy)))
    one.gives:SetText(M.Gives(r.buy))
    one.keep.value:SetText(r.keep)
    one.auto:SetShown(not r.goods and r.it.n ~= nil)
    local use = not r.goods and r.id ~= r.buy and ("You hold " .. r.name .. ", which is used first. ") or ""
    one.why:SetText(use .. M.Why(r))
    local asks = not r.goods and r.sect == "you"
    one.askLabel:SetShown(asks)
    local ask = not r.goods and r.it.ask
    for i, b in ipairs(one.ask) do
        b:SetShown(asks)
        b.Light((i == 1 and r.it and r.it.ask == nil) or (i == 2 and ask == "any") or (i == 3 and r.it and r.it.ask == false))
    end
    one.ask[1].label:SetText(PLACE[r.list] or "Out of town")
    local up = M.CanUp(r)
    one.upLabel:SetShown(up)
    for i, b in ipairs(one.up) do b:SetShown(up); b.Light((i == 1) == (r.it ~= nil and r.it.up == true)) end
    one.sell:SetShown(r.goods and not M.Selling() or false)
    one.higher:SetShown(not r.goods); one.lower:SetShown(not r.goods)
end

local function DrawShop(shop)
    local n, all = 0, 0
    for _, row in ipairs(shop.auction) do if row.n > 0 then n, all = n + 1, all + row.n end end
    S.shop.head:SetText(n == 0 and "Nothing to buy" or ("%d %s to buy, %d in all"):format(n, n == 1 and "thing" or "things", all))
    local words = {}
    if #shop.goods > 0 and M.Selling() then words[1] = "What merchants sell is bought for you when you open one who has it." end
    words[#words + 1] = "At the auction house this list stands beside the window and ticks itself off."
    if shop.loading > 0 then words[#words + 1] = "The game is still loading some names." end
    S.shop.words:SetText(table.concat(words, "\n\n"))
    S.shop.sell:SetShown(not M.Selling() and #M.Goods() > 0)
    S.shop.send:SetShown(Auctionator() ~= nil)
end

local function DrawStart(lists)
    local st, y = S.start, -36
    for i, l in ipairs(lists) do
        local b = st.specs[i]
        if not b then
            b = Push(st, SIDE - 28, "", function(self) S.starter, S.untick, S.offset = self.list, {}, 0; Draw() end)
            st.specs[i] = b
        end
        b.list = l
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", st, "TOPLEFT", 14, y)
        b.label:SetText(l.name)
        b.Light(l == S.starter)
        b:Show()
        y = y - 30
    end
    for i = #lists + 1, #st.specs do st.specs[i]:Hide() end
    local l = S.starter
    local lengths = l and l.short and l.long and true or false
    st.lengthLabel:SetShown(lengths)
    st.lengthLabel:ClearAllPoints()
    st.lengthLabel:SetPoint("TOPLEFT", st, "TOPLEFT", 14, y - 10)
    for i, b in ipairs(st.length) do
        b:SetShown(lengths)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", st, "TOPLEFT", 14 + (i - 1) * (b:GetWidth() + 4), y - 28)
        b.Light(b.key == S.length)
    end
    if lengths then y = y - 64 end
    st.words:ClearAllPoints()
    st.words:SetPoint("TOPLEFT", st, "TOPLEFT", 14, y - 8)
    st.words:SetText(l and (l.words or ("Worked out with the WoWSims simulator, in raid gear with raid buffs. The number is what each one adds.%s"):format(
        l.total and ("\n\nAll of it together: about %d%% more damage."):format(l.total[S.length] or l.total.mid) or "")) or "")
    local n = 0
    for _, e in ipairs(l and StarterItems(l) or {}) do if not S.untick[e[1]] and not S.has[e[1]] then n = n + 1 end end
    st.add.label:SetText(("Add these %d to %s"):format(n, M.InUse().name:lower()))
    st.add:SetShown(n > 0)
end

local function DrawRow(row, l)
    row.of = l
    row:SetShown(l ~= nil)
    if not l then return end
    local e = l.r or l.shop or l.start
    row.title:SetText(l.title or "")
    row.pic:SetShown(e ~= nil)
    row.say:SetText(l.say or "")
    row.say:ClearAllPoints()
    if l.say then row.say:SetPoint("LEFT", row, "LEFT", 8, 0) else row.say:SetPoint("RIGHT", row, "RIGHT", -92, 0) end
    Colour(row.say, C.dim)
    row.name:SetText(""); row.have:SetText(""); row.keep:SetText("")
    Colour(row.name, C.white)
    Colour(row.keep, C.dim)
    row.pic.icon:SetAlpha(1)
    row.bg:SetColorTexture(0, 0, 0, 0)
    if not e then return end
    local id = l.start and e[1] or e.id
    row.pic.icon:SetTexture(M.Icon(id))
    Edge(row.pic, 0.22, 0.23, 0.27)
    if l.r then
        local words, c = Said(e)
        row.name:SetText(e.name)
        row.say:SetText(words)
        Colour(row.say, c)
        row.have:SetText(e.have)
        Colour(row.have, e.short and C.bad or C.white)
        row.keep:SetText("/ " .. e.keep)
        if e.state == "level" then Colour(row.name, C.dim); row.pic.icon:SetAlpha(0.4) end
        if e == S.sel then row.bg:SetColorTexture(BLUE[1], BLUE[2], BLUE[3], 0.1); Edge(row.pic, BLUE[1], BLUE[2], BLUE[3]) end
        if e.state == "missing" then Edge(row.pic, GOLD[1], GOLD[2], GOLD[3]) end
    elseif l.shop then
        row.name:SetText(e.name)
        row.say:SetText(e.owed > 0 and (e.owed .. " in the mail") or e.made and ("for " .. M.Name(e.made)) or ("you have %d of %d"):format(e.have, e.keep))
        row.keep:SetText(e.n > 0 and e.n or "")
        Colour(row.keep, C.white)
        if e.n <= 0 then Colour(row.name, C.dim) end
    else
        local out = S.untick[id]
        row.name:SetText((M.Name(id)))
        row.say:SetText(e[2] and ("+%.1f%% damage"):format(e[2]) or M.Gives(id):match("^[^,]*") or "")
        local has = S.has[id]
        row.keep:SetText(has and "listed" or out and "" or "add")
        Colour(row.keep, has and C.dim or BLUE)
        if has or out then Colour(row.name, C.dim); row.pic.icon:SetAlpha(0.35) end
    end
end

local HOURS = { raid = "How long you raid", dungeon = "How long you run them", level = "How long you play" }

Draw = function()
    if not (S.win and S.win:IsShown()) or S.drawing then return end
    S.drawing = true
    local ok, err = pcall(function()
        local use = M.InUse()
        if not use then S.ready:SetText("waiting for the game to say who you are") return end
        local starters = Starters()
        if S.page == "starter" then
            local known
            for _, l in ipairs(starters) do known = known or l == S.starter end
            if not known then                                   -- the one for the tree you have put most points in
                local tree = ns.MainTree and ns.MainTree()
                S.starter = starters[1]
                for _, l in ipairs(starters) do if tree and l.tree == tree then S.starter = l break end end
            end
        end

        -- the lists along the top
        local x, lists = 6, M.Lists()
        for i = 1, #lists + 1 do
            local b, l = S.tabs[i] or NewTab(i), lists[i]
            b.key, b.name, b.own, b.place, b.on = l and l.key, l and l.name, l and l.own, l and l.place, l and l.key == use.key or false
            b.label:SetText(l and l.name or "+")
            Colour(b.label, b.on and BLUE or C.words)
            b.bar:SetShown(b.on)
            b:SetWidth(math.ceil(b.label:GetStringWidth() or 40) + 26)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", S.win, "TOPLEFT", x, -HEAD)
            b:SetShown(l ~= nil or M.CanAddList())
            x = x + b:GetWidth()
        end
        for i = #lists + 2, #S.tabs do S.tabs[i]:Hide() end

        -- the top
        local ready, all = M.Progress()
        S.ready:SetText("Ready for " .. use.name:lower())
        S.of:SetText(all > 0 and (ready .. " of " .. all) or "nothing on it yet")
        S.bar:SetShown(ready > 0)
        S.bar:SetWidth(math.max(1, 146 * (all > 0 and ready / all or 0)))
        S.off:SetShown(not M.on)
        local shop = M.Shopping()
        S.toShop.label:SetText(S.page == "shop" and "Back to the list" or ("Shopping list (%d)"):format(shop.count))
        S.toShop.Light(S.page == "shop" or shop.count > 0)

        -- the left
        local n = { you = 0, fight = 0, goods = #M.Goods() }
        for _, r in ipairs(M.Lines()) do n[r.sect == "merchant" and "fight" or r.sect] = (n[r.sect] or 0) + 1 end
        local pages = { { "all", "Everything", n.you + n.fight + n.goods }, { "you", "On you", n.you }, { "fight", "In the fight", n.fight },
                        { "goods", "From merchants", n.goods }, { "shop", "Shopping list", shop.count } }
        for i, p in ipairs(pages) do
            local b = S.nav[i] or NewNav(i)
            b.page = p[1]
            b.bg:SetShown(p[1] == S.page); b.bar:SetShown(p[1] == S.page)
            b.label:SetText(p[2])
            Colour(b.label, p[1] == S.page and BLUE or C.words)
            b.count:SetText(p[3] > 0 and p[3] or "")
        end
        S.hoursWords:SetText(HOURS[use.key] or "How long it lasts")
        S.hoursIs.value:SetText(use.hours == 1 and "1 hour" or (("%.1f"):format(use.hours):gsub("%.0$", "")) .. " hours")
        S.spareWords:SetText(use.key == "raid" and "Spare, for wipes" or "Spare")
        S.spareIs.value:SetText(use.spare)
        S.starters:SetShown(#starters > 0)
        S.starters.Light(S.page == "starter")
        S.drop:SetShown(use.own)

        -- the middle
        local lines = Lines()
        S.sel, S.has = nil, S.page == "starter" and OnList() or {}
        if S.page ~= "shop" and S.page ~= "starter" then
            local first
            for _, l in ipairs(lines) do
                if l.r then
                    first = first or l.r
                    if KeyOf(l.r) == S.key then S.sel = l.r end
                end
            end
            S.sel = S.sel or first
            S.key = S.sel and KeyOf(S.sel)
        end
        S.offset = math.max(0, math.min(S.offset or 0, #lines - ROWS))
        for i = 1, ROWS do DrawRow(S.rows[i] or NewRow(i), lines[i + S.offset]) end
        S.box:SetShown(S.page ~= "shop" and S.page ~= "starter")
        S.foot:SetText(S.note or (#lines > ROWS and ("%d to %d of %d: the wheel moves the list"):format(S.offset + 1, S.offset + ROWS, #lines))
            or (S.page == "starter" and "Click one to leave it out. What is listed already stays as it is.") or "")
        Colour(S.foot, S.note and BLUE or C.dim)

        -- the right
        S.shop:SetShown(S.page == "shop")
        S.start:SetShown(S.page == "starter")
        DrawOne()
        if S.page == "shop" then DrawShop(shop) end
        if S.page == "starter" then DrawStart(starters) end
        S.undo:SetShown(M.CanUndo())
    end)
    S.drawing = false
    if not ok then M.err = "window: " .. tostring(err) end
end

-- Opens it (true), closes it (false), or whichever it is not; on a page when one is named.
function ns.ConsumablesWindow(show, page)
    if not S.win then Build() end
    if show == nil then show = not S.win:IsShown() end
    if not show then S.win:Hide() return end
    S.page, S.offset = page or (S.page ~= "starter" and S.page ~= "shop" and S.page) or "all", 0
    if S.win:IsShown() then S.win:Raise() Draw() return end
    local here = M.Here()
    if here == "raid" or here == "dungeon" then if M.Active() == here and M.InUse().key ~= here then M.Use(here) end end
    S.win:Show()
    S.win:Raise()
    Draw()
end

M.watch[#M.watch + 1] = function() Draw() end

M._window = { S = S, Draw = function() Draw() end, Take = Take, Lines = Lines, Send = Send, CopyText = CopyText }
