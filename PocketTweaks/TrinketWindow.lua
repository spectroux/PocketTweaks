-- The trinket window: every boss, place and kind of enemy on a line, with the two trinkets worn for it.
--
-- WHAT IT DOES
--   On the left the pages: your usual pair, each raid with its bosses in order, dungeons and places, kinds of enemy
--   and land, PvP. In the middle a line for each, with two pictures: bright is a pair of your own, faint is what
--   would be worn there anyway. Click a picture, then a trinket on the right, and that is the pair from then on.
--   One pair can be copied to other lines, one trinket swapped for another in every pair, and the last change
--   taken back. The pairs are those of the Trinkets tweak (Trinkets.lua), for the talent set in use.
--
--     /pt trinkets          open or close it
--
-- It is a plain window: nothing in it is protected, so it opens, closes and takes changes in a fight as well. What
-- you choose is worn once the fight is over, as always.

local ns = PocketTweaks
local M = ns.mods.trinkets
local K = ns.kit
if not (M and K) then return end

local C, Text, Fill, Edge = K.C, K.Text, K.Fill, K.Edge
local NAME = "PocketTweaksTrinketWindow"
local W, H, HEAD, NAV, SIDE, ROW, ROWS, ITEM, ITEMS = 960, 616, 54, 196, 262, 36, 14, 42, 8
local BLUE = { 0.5, 0.83, 1 }
local QUESTION = 134400

local S = { page = "usual", rows = {}, nav = {}, items = {}, offset = 0, below = 0, slot = 1 }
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
    b.hover = b.paint
    b:RegisterForClicks("LeftButtonUp")
    b:SetScript("OnClick", func)
    if title then Tip(b, title, tip) else
        b:SetScript("OnEnter", function() b.paint(true) end)
        b:SetScript("OnLeave", function() b.paint(false) end)
    end
    return b
end

local function Picture(parent, size, kind)
    local b = CreateFrame(kind or "Button", nil, parent)
    b:SetSize(size, size)
    Fill(b, { 0, 0, 0, 0.65 }):SetAllPoints()
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 1, -1)
    b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    return b
end

local function Quality(id)
    local get = C_Item and C_Item.GetItemQualityByID
    local ok, q = pcall(function() return get and get(id) end)
    return (ok and type(q) == "number" and ns.plain(q)) and q or 1
end

-- A trinket's picture in a box, its edge in the colour of its quality; none for an empty place.
local function Show(b, id, faint, chosen)
    b.item = id
    b.icon:SetTexture(id and M.Icon(id) or QUESTION)
    b.icon:SetShown(id ~= nil)
    b.icon:SetAlpha(faint and 0.38 or 1)
    if chosen then Edge(b, BLUE[1], BLUE[2], BLUE[3])
    elseif id and not faint then Edge(b, K.QColor(Quality(id)))
    else Edge(b, 0.22, 0.23, 0.27) end
end

local function ItemTip(self)
    if not (GameTooltip and self.item) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if not (GameTooltip.SetItemByID and pcall(GameTooltip.SetItemByID, GameTooltip, self.item)) then GameTooltip:SetText(M.Name(self.item), 1, 1, 1) end
    GameTooltip:Show()
end
local function TipOff() if GameTooltip then GameTooltip:Hide() end end

local function Cap(s) return (s:gsub("^%l", string.upper)) end

-------------------------------------------------------------------------------
-- What a page holds
-------------------------------------------------------------------------------
-- A line: { key = the pair's, name = , ask = what M.Previewer is asked, title = a heading instead, num, dead, next }.
local function Pages()
    local out = { { key = "usual", name = "Usual pair" } }
    for _, r in ipairs(M.Raids()) do out[#out + 1] = { key = "raid:" .. r.key, name = r.name, raid = r } end
    out[#out + 1] = { key = "places", name = "Dungeons and places" }
    out[#out + 1] = { key = "kinds", name = "Enemies and lands" }
    out[#out + 1] = { key = "pvp", name = "PvP" }
    return out
end

local function Lines(page)
    local t = {}
    if page.key == "usual" then
        t[1] = { key = "usual", name = "Your usual pair", say = "worn wherever nothing else is set" }
    elseif page.raid then
        local r = page.raid
        for i, b in ipairs(r.bosses) do
            t[#t + 1] = { key = M.BossPairKey(b), name = b.name, num = i, dead = b.dead, next = b.next, ask = { zone = r.key, boss = b, inside = true } }
        end
        t[#t + 1] = { key = r.key, name = "Everywhere else in here", keep = r.name, ask = { zone = r.key, inside = true } }
    elseif page.key == "places" then
        for _, p in ipairs(M.Places()) do
            t[#t + 1] = { key = p.key, name = p.name, here = p.here, ask = { zone = p.key, inside = p.inside } }
        end
    elseif page.key == "kinds" then
        local enemies, lands = M.Kinds()
        t[#t + 1] = { title = "ENEMIES" }
        for _, k in ipairs(enemies) do t[#t + 1] = { key = "@" .. k, name = Cap(k), ask = { kind = k } } end
        t[#t + 1] = { title = "LANDS" }
        for _, k in ipairs(lands) do t[#t + 1] = { key = "@" .. k, name = Cap(k), ask = { kind = k } } end
        t[#t + 1] = { key = "@raid", name = "Any raid", ask = { kind = "raid" } }
        t[#t + 1] = { key = "@dungeon", name = "Any dungeon", ask = { kind = "dungeon" } }
    elseif page.key == "pvp" then
        t[1] = { key = "@pvp", name = "An enemy player about", ask = { kind = "pvp" } }
    end
    return t
end

local FOOT = {
    usual = "Click a picture, then choose a trinket on the right.",
    places = "Anywhere else: go there and it stands at the top of this list.",
    kinds = "A boss's or a place's own pair comes before these.",
    pvp = "Worn while an enemy player is about out of dungeons and raids, and always in a battleground or arena.",
}

-- Where a pair under this key comes from, in a few words, when it is not the line's own.
local function Whence(key, why, tag)
    if key and why then return (why:gsub("^your pair for ", "as ")) end
    if tag then return "best for " .. tag end
    return next(M.Usual()) and "usual pair" or "best of what you have"
end

-- The pair a line shows: its own, or what would be worn there.
local function PairFor(line, preview)
    if line.key == "usual" then return M.Usual(), true end
    local own = M.PairOf(line.key)
    if own then return own, true end
    local ids, why, key, tag = preview(line.ask)
    return ids, false, ids[1] and Whence(key, why, tag) or "nothing set"
end

-------------------------------------------------------------------------------
-- Clicks
-------------------------------------------------------------------------------
local function Select(line, slot)
    S.key, S.slot, S.swap = line.key, slot or S.slot or 1, nil
    S.below = 0
    Draw()
end

local function Paste(line)
    if M.SetPair(line.key, line.keep or line.name, S.copy[1], S.copy[2]) then S.key = line.key end
    Draw()
end

local function Choose(id)
    if S.swap then
        local n = M.Replace(S.swap, id)
        S.note = n == 0 and "Nothing to change" or ("Changed in %d %s"):format(n, n == 1 and "pair" or "pairs")
        S.swap = nil
        Draw()
        return
    end
    local line = S.line
    if not line then return end
    local now = S.pair or {}
    local a, b = now[1], now[2]
    if S.slot == 1 then
        if id == b then b = a end               -- the two change places
        a = id
    else
        if id == a then a = b end
        b = id
    end
    if not M.TogetherOK(a, b) then
        if S.slot == 1 then b = nil else a = nil end      -- the two cannot be worn together: the one picked now stays
        S.note = "Those two can't be worn together"
    else
        S.note = nil
    end
    M.SetPair(line.key, line.keep or line.name, a, b)
    if line.key == "usual" then                 -- the usual two are kept in no order: stay on the one just chosen
        for i, have in ipairs(M.Usual()) do if have == id then S.slot = i end end
    end
    Draw()
end

-------------------------------------------------------------------------------
-- Building
-------------------------------------------------------------------------------
local function NewRow(i)
    local r = CreateFrame("Button", nil, S.win)
    r:SetSize(W - NAV - SIDE - 24, ROW)
    r:SetPoint("TOPLEFT", S.win, "TOPLEFT", NAV + 12, -(HEAD + 34 + (i - 1) * ROW))
    r.bg = Fill(r, { 0, 0, 0, 0 })
    r.bg:SetAllPoints()
    local line = Fill(r, C.line, "BORDER")
    line:SetHeight(1)
    line:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 0, 0)
    line:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", 0, 0)
    r.num = Text(r, 12, C.dim)
    r.num:SetPoint("LEFT", r, "LEFT", 8, 0)
    r.name = Text(r, 14, C.white)
    r.tag = Text(r, 12, BLUE)
    r.tag:SetPoint("LEFT", r.name, "RIGHT", 10, 0)
    r.pics = {}
    for n = 1, 2 do
        local b = Picture(r, 28)
        b:SetPoint("RIGHT", r, "RIGHT", n == 1 and -42 or -8, 0)
        b:RegisterForClicks("LeftButtonUp")
        b:SetScript("OnClick", function() if S.copy then Paste(r.line) else Select(r.line, n) end end)
        b:SetScript("OnEnter", ItemTip)
        b:SetScript("OnLeave", TipOff)
        r.pics[n] = b
    end
    r.why = Text(r, 11, C.dim)
    r.why:SetPoint("RIGHT", r, "RIGHT", -82, 0)
    r.why:SetJustifyH("RIGHT")
    r:RegisterForClicks("LeftButtonUp")
    r:SetScript("OnClick", function() if r.line and r.line.key then if S.copy then Paste(r.line) else Select(r.line) end end end)
    S.rows[i] = r
    return r
end

local function NewNav(i)
    local b = CreateFrame("Button", nil, S.win)
    b:SetSize(NAV, 32)
    b:SetPoint("TOPLEFT", S.win, "TOPLEFT", 0, -(HEAD + 10 + (i - 1) * 32))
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
    b:SetScript("OnClick", function() S.page, S.offset, S.key, S.slot, S.swap, S.note, S.below = b.page, 0, nil, 1, nil, nil, 0; Draw() end)
    S.nav[i] = b
    return b
end

local function NewItem(i)
    local b = CreateFrame("Button", nil, S.side)
    b:SetSize(SIDE - 24, ITEM)
    b:SetPoint("TOPLEFT", S.side, "TOPLEFT", 12, -(62 + (i - 1) * ITEM))
    b.bg = Fill(b, { 0, 0, 0, 0 })
    b.bg:SetAllPoints()
    b.pic = Picture(b, 32, "Frame")
    b.pic:SetPoint("LEFT", b, "LEFT", 6, 0)
    b.name = Text(b, 13, C.white)
    b.name:SetPoint("TOPLEFT", b.pic, "TOPRIGHT", 9, -1)
    b.name:SetWidth(SIDE - 24 - 56)
    b.name:SetJustifyH("LEFT")
    b.say = Text(b, 11, C.dim)
    b.say:SetPoint("BOTTOMLEFT", b.pic, "BOTTOMRIGHT", 9, 1)
    b:RegisterForClicks("LeftButtonUp")
    b:SetScript("OnClick", function() if b.item then Choose(b.item) end end)
    b:SetScript("OnEnter", function(self) if not self.on then self.bg:SetColorTexture(1, 1, 1, 0.05) end; ItemTip(self) end)
    b:SetScript("OnLeave", function(self) if not self.on then self.bg:SetColorTexture(0, 0, 0, 0) end; TipOff() end)
    S.items[i] = b
    return b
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
    local at = type(M.db.window) == "table" and M.db.window or { "CENTER", 0, 20, "CENTER" }
    win:SetPoint(at[1] or "CENTER", UIParent, at[4] or at[1] or "CENTER", tonumber(at[2]) or 0, tonumber(at[3]) or 0)
    Fill(win, C.bg):SetAllPoints()
    Edge(win, 1, 1, 1, 0.1)
    local top = Fill(win, BLUE, "ARTWORK")
    top:SetPoint("TOPLEFT", win, "TOPLEFT", 0, 0)
    top:SetPoint("TOPRIGHT", win, "TOPRIGHT", 0, 0)
    top:SetHeight(2)
    if type(UISpecialFrames) == "table" then UISpecialFrames[#UISpecialFrames + 1] = NAME end      -- Escape closes it

    -- the top: what is on, and what happens when a better pair is waiting
    local title = Text(win, 18, BLUE)
    title:SetPoint("LEFT", win, "TOPLEFT", 18, -HEAD / 2)
    title:SetText("Trinkets")
    local on = Text(win, 12, C.dim)
    on:SetPoint("LEFT", title, "RIGHT", 18, 0)
    on:SetText("Worn now")
    S.worn = {}
    for i = 1, 2 do
        S.worn[i] = Picture(win, 30)
        S.worn[i]:SetPoint("LEFT", on, "RIGHT", 10 + (i - 1) * 36, 0)
        S.worn[i]:SetScript("OnEnter", ItemTip)
        S.worn[i]:SetScript("OnLeave", TipOff)
    end
    S.set = Text(win, 12, C.dim)
    S.set:SetPoint("LEFT", S.worn[2], "RIGHT", 14, 0)
    local close = CreateFrame("Button", nil, win)
    close:SetSize(28, 28)
    close:SetPoint("RIGHT", win, "TOPRIGHT", -10, -HEAD / 2)
    close.text = Text(close, 20, C.dim)
    close.text:SetPoint("CENTER", close, "CENTER", 0, 1)
    close.text:SetText("\195\151")
    close:SetScript("OnEnter", function(self) self.text:SetTextColor(1, 1, 1) end)
    close:SetScript("OnLeave", function(self) self.text:SetTextColor(C.dim[1], C.dim[2], C.dim[3]) end)
    close:SetScript("OnClick", function() win:Hide() end)
    S.remind = Push(win, 92, "Remind me", function() M:Command("ask"); Draw() end, "Remind me", "When a better pair is waiting you are shown it, and one click puts it on.")
    S.remind:SetPoint("RIGHT", win, "TOPRIGHT", -48, -HEAD / 2)
    S.auto = Push(win, 100, "Swap for me", function() M:Command("auto"); Draw() end, "Swap for me", "The better pair goes on by itself out of a fight. In a fight it waits until the end.")
    S.auto:SetPoint("RIGHT", S.remind, "LEFT", -6, 0)
    S.off = Push(win, 198, "Trinkets is off: switch it on", function() ns.SetModule(M, true); Draw() end)
    S.off:SetPoint("RIGHT", win, "TOPRIGHT", -48, -HEAD / 2)
    local under = Fill(win, C.line, "ARTWORK")
    under:SetHeight(1)
    under:SetPoint("TOPLEFT", win, "TOPLEFT", 0, -HEAD)
    under:SetPoint("TOPRIGHT", win, "TOPRIGHT", 0, -HEAD)
    for _, x in ipairs({ NAV, W - SIDE }) do
        local v = Fill(win, C.line, "ARTWORK")
        v:SetWidth(1)
        v:SetPoint("TOPLEFT", win, "TOPLEFT", x, -HEAD)
        v:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", x, 0)
    end

    -- the foot of the left side
    S.more = Push(win, NAV - 28, "More settings", function()
        if ns.ToggleUI then ns.ToggleUI(true) end
        if ns.ui and ns.ui.Select then ns.ui.Select(M) end
    end)
    S.more:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", 14, 14)
    S.buttons = Push(win, NAV - 28, "Buttons on screen", function()
        if M.ButtonsWhere then M.ButtonsWhere(M.ButtonsWhere() == "off" and "everywhere" or "off") end
        Draw()
    end, "Buttons on screen", "Your two trinkets as buttons you can click, with what is on, why, and who is next. Hover one to pick another trinket. Shift-drag moves them.")
    S.buttons:SetPoint("BOTTOMLEFT", S.more, "TOPLEFT", 0, 6)

    -- the middle
    S.heading = Text(win, 13, BLUE)
    S.heading:SetPoint("TOPLEFT", win, "TOPLEFT", NAV + 20, -(HEAD + 12))
    S.foot = Text(win, 11, C.dim)
    S.foot:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", NAV + 20, 10)
    win:EnableMouseWheel(true)
    win:SetScript("OnMouseWheel", function(_, d) S.offset = (S.offset or 0) - d * 2; Draw() end)

    -- the right side: the trinkets to choose from
    local side = CreateFrame("Frame", nil, win)
    S.side = side
    side:SetPoint("TOPRIGHT", win, "TOPRIGHT", 0, -HEAD)
    side:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", 0, 0)
    side:SetWidth(SIDE)
    side:EnableMouseWheel(true)
    side:SetScript("OnMouseWheel", function(_, d) S.below = (S.below or 0) - d; Draw() end)
    S.who = Text(side, 14, BLUE)
    S.who:SetPoint("TOPLEFT", side, "TOPLEFT", 18, -12)
    S.who:SetWidth(SIDE - 30)
    S.who:SetJustifyH("LEFT")
    S.what = Text(side, 12, C.dim)
    S.what:SetPoint("TOPLEFT", S.who, "BOTTOMLEFT", 0, -6)
    S.undo = Push(side, SIDE - 28, "Undo the last change", function() M.UndoEdit(); S.note = nil; Draw() end)
    S.undo:SetPoint("BOTTOMLEFT", side, "BOTTOMLEFT", 14, 14)
    S.forget = Push(side, SIDE - 28, "Forget this pair", function() if S.key then M.ForgetPair(S.key) end; Draw() end)
    S.forget:SetPoint("BOTTOMLEFT", S.undo, "TOPLEFT", 0, 5)
    S.every = Push(side, SIDE - 28, "", function()
        if S.swap then S.swap = nil else S.swap = S.pair and S.pair[S.slot] end
        S.copy, S.note = nil, nil
        Draw()
    end, "Swap this trinket everywhere", "Got something better? Press this, then choose what takes its place in your usual pair and in every pair that has it.")
    S.every:SetPoint("BOTTOMLEFT", S.forget, "TOPLEFT", 0, 5)
    S.copyto = Push(side, SIDE - 28, "", function()
        if S.copy then S.copy = nil elseif S.pair and S.pair[1] then S.copy, S.swap = { S.pair[1], S.pair[2] }, nil end
        S.note = nil
        Draw()
    end, "Copy this pair", "Press this, then click every line that should have the same pair. Press it again when you are done.")
    S.copyto:SetPoint("BOTTOMLEFT", S.every, "TOPLEFT", 0, 5)

    win:SetScript("OnShow", function() Draw() end)
    win:SetScript("OnHide", function() S.copy, S.swap, S.note = nil, nil, nil end)
end

-------------------------------------------------------------------------------
-- Drawing
-------------------------------------------------------------------------------
local function DrawSide(line, ids, own)
    S.line, S.pair = line, ids
    S.who:SetText(S.swap and ("Instead of " .. M.Name(S.swap)) or line and (line.keep or line.name) or "")
    S.what:SetText(S.note or (S.swap and "choose what takes its place, in every pair") or (S.copy and "click each line that should have this pair")
        or (line and (S.slot == 1 and "first trinket: choose one" or "second trinket: choose one")) or "")
    local c = S.note and C.warn or (S.swap or S.copy) and BLUE or C.dim
    S.what:SetTextColor(c[1], c[2], c[3])
    local list, held = {}, {}
    for _, e in ipairs(M.Choices()) do list[#list + 1] = e; held[e.id] = true end
    for i = 1, 2 do                                 -- one of the pair that is in the bank, or gone
        local id = ids and own and ids[i]
        if id and not held[id] then held[id] = true; list[#list + 1] = { id = id, name = M.Name(id), away = true } end
    end
    S.below = math.max(0, math.min(S.below or 0, #list - ITEMS))
    for i = 1, ITEMS do
        local b, e = S.items[i] or NewItem(i), line and list[i + S.below]
        b:SetShown(e ~= nil and e ~= false)
        if e then
            b.item = e.id
            b.on = not S.swap and ids and ids[S.slot] == e.id or false
            Show(b.pic, e.id, e.away)
            b.name:SetText(e.name)
            local cr, cg, cb = K.QColor(Quality(e.id))      -- a little lighter than the game's, to read on black
            b.name:SetTextColor(cr + (1 - cr) * 0.3, cg + (1 - cg) * 0.3, cb + (1 - cb) * 0.3)
            b.say:SetText((b.on and (own and "chosen" or "worn here as things stand")) or (ids and ids[3 - S.slot] == e.id and not S.swap and "the other one of this pair")
                or (e.away and "not on you") or (e.usable == false and "above your level") or (e.slot and "worn now") or "in your bags")
            if b.on then b.bg:SetColorTexture(BLUE[1], BLUE[2], BLUE[3], 0.13) else b.bg:SetColorTexture(0, 0, 0, 0) end
        end
    end
    if line and #list == 0 then S.what:SetText("you have no trinkets on you") end
    S.copyto.label:SetText(S.copy and "Done copying" or "Copy this pair to other lines")
    S.copyto.lit = S.copy ~= nil
    S.copyto.paint(false)
    S.copyto:SetShown(ids ~= nil and ids[1] ~= nil)
    S.every.label:SetText(S.swap and "Never mind" or "Swap this trinket everywhere")
    S.every.lit = S.swap ~= nil
    S.every.paint(false)
    S.every:SetShown(S.swap ~= nil or (own and ids ~= nil and ids[S.slot] ~= nil) or false)
    S.forget:SetShown(line ~= nil and own and ids ~= nil and ids[1] ~= nil or false)
    S.undo:SetShown(M.CanUndoEdit())
end

Draw = function()
    if not (S.win and S.win:IsShown()) or S.drawing then return end
    S.drawing = true
    local ok, err = pcall(function()
        for i, slot in ipairs({ 13, 14 }) do
            local good, id = pcall(GetInventoryItemID, "player", slot)
            Show(S.worn[i], good and type(id) == "number" and ns.plain(id) and id or nil)
        end
        S.set:SetText(ns.TwoTalentSets() and ns.TalentSetName() or "")
        S.off:SetShown(not M.on); S.auto:SetShown(M.on); S.remind:SetShown(M.on)
        S.auto.lit, S.remind.lit = M.Mode() == "auto", M.Mode() == "ask"
        S.auto.paint(false); S.remind.paint(false)
        local where = M.ButtonsWhere and M.ButtonsWhere() or "off"
        S.buttons.label:SetText("Buttons on screen: " .. (where == "off" and "off" or "on"))
        S.buttons.lit = where ~= "off"
        S.buttons.paint(false)

        local pages, page = Pages(), nil
        for _, p in ipairs(pages) do if p.key == S.page then page = p end end
        page = page or pages[1]
        S.page = page.key
        for i, p in ipairs(pages) do
            local b = S.nav[i] or NewNav(i)
            b.page = p.key
            b:Show()
            b.bg:SetShown(p == page); b.bar:SetShown(p == page)
            local c = p == page and BLUE or C.words
            b.label:SetText(p.name)
            b.label:SetTextColor(c[1], c[2], c[3])
            local n = 0
            if p.key ~= "usual" then for _, l in ipairs(Lines(p)) do if l.key and M.PairOf(l.key) then n = n + 1 end end end
            b.count:SetText(n > 0 and n or "")
        end
        for i = #pages + 1, #S.nav do S.nav[i]:Hide() end

        local lines, preview = Lines(page), M.Previewer()
        S.heading:SetText(page.raid and (page.name:upper() .. ", IN ORDER") or page.name:upper())
        S.offset = math.max(0, math.min(S.offset or 0, #lines - ROWS))
        S.foot:SetText(#lines > ROWS and ("%d to %d of %d: the wheel moves the list"):format(S.offset + 1, S.offset + ROWS, #lines) or FOOT[page.key] or "")
        local chosen
        for _, l in ipairs(lines) do if l.key and l.key == S.key then chosen = l end end
        if not chosen then                          -- the next boss, else the first line that is one
            for _, l in ipairs(lines) do if l.next then chosen = l break end end
            for _, l in ipairs(chosen and {} or lines) do if l.key then chosen = l break end end
            S.key = chosen and chosen.key
        end
        for i = 1, ROWS do
            local r, l = S.rows[i] or NewRow(i), lines[i + S.offset]
            r.line = l
            r:SetShown(l ~= nil)
            if l then
                local sel = l == chosen
                local ids, own, why
                if l.key then ids, own, why = PairFor(l, preview) end
                r.num:SetText(l.num or "")
                r.name:ClearAllPoints()
                r.name:SetPoint("LEFT", r, "LEFT", l.num and 34 or 8, 0)
                r.name:SetText(l.title or l.name)
                local c = l.title and BLUE or (l.dead and C.dim) or C.white
                r.name:SetTextColor(c[1], c[2], c[3])
                r.tag:SetText(l.next and "next up" or l.dead and "down" or l.here and "you are here" or "")
                local tc = l.dead and not l.next and C.dim or BLUE
                r.tag:SetTextColor(tc[1], tc[2], tc[3])
                r.why:SetText(l.key and (l.say or not own and why) or "")
                for n = 1, 2 do
                    r.pics[n]:SetShown(l.key ~= nil)
                    if l.key then Show(r.pics[n], ids[n], not own, sel and n == S.slot and not S.copy) end
                end
                if sel then r.bg:SetColorTexture(BLUE[1], BLUE[2], BLUE[3], 0.1) else r.bg:SetColorTexture(0, 0, 0, 0) end
            end
        end
        if chosen then
            local ids, own = PairFor(chosen, preview)
            DrawSide(chosen, ids, own)
        else
            DrawSide(nil)
        end
    end)
    S.drawing = false
    if not ok then M.err = "window: " .. tostring(err) end
end

-- Opens it (true), closes it (false), or whichever it is not. It opens on the raid you are in.
function ns.TrinketWindow(show)
    if not S.win then Build() end
    if show == nil then show = not S.win:IsShown() end
    if not show then S.win:Hide() return end
    if S.win:IsShown() then S.win:Raise() Draw() return end
    local zone = M.Zone()
    for _, r in ipairs(M.Raids()) do
        if r.key == zone then S.page, S.key, S.offset, S.slot = "raid:" .. r.key, nil, 0, 1 end
    end
    if not next(M.Usual()) and S.page == "usual" then S.key = "usual" end
    S.win:Show()
    S.win:Raise()
    Draw()
end

M.watch[#M.watch + 1] = function() Draw() end

M._window = { S = S, Draw = function() Draw() end, Choose = Choose, Select = Select, Paste = Paste, Lines = Lines, Pages = Pages }
