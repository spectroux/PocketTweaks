-- Your two trinkets as buttons on the screen, with what is on, why, and who is next.
--
-- WHAT IT DOES
--   Click one to use it, in a fight as well. Hover one and the trinkets in your bags open beside it: a click puts one
--   on, or, in a fight, keeps it for the moment the fight ends. The words beside them say which pair is on and
--   what for; they turn gold when another pair is waiting, and a small picture shows the trinket that will come. A pair
--   you chose yourself says so, and a right-click hands the choice back.
--
--     /pt trinkets buttons everywhere | instances | off
--     /pt trinkets buttons size 40        their size, 26 to 64
--     /pt trinkets buttons reset          back where they started (Shift-drag moves them, out of a fight)
--
-- The two are the game's own secure buttons, so out of reach of any add-on in a fight: they are shown, hidden,
-- moved and told what a click does only between fights. The words stand on a frame of their own that is free to
-- change at any time.

local ns = PocketTweaks
local M = ns.mods.trinkets
local K = ns.kit
if not (M and K) then return end

local C, Text, Fill, Edge = K.C, K.Text, K.Fill, K.Edge
local BLUE, GOLD = { 0.5, 0.83, 1 }, { 1, 0.82, 0.2 }
local SIZE, GAP, PER, LINGER = 40, 4, 8, 0.25
local AT = { "CENTER", 190, -150, "CENTER" }
local QUESTION = 134400
local SLOTS = { 13, 14 }

local B = { slots = {}, fly = nil }
local Refresh

local function Fighting() return InCombatLockdown and InCombatLockdown() and true or false end
local function Size() return math.max(26, math.min(64, math.floor(tonumber(M.db.buttonSize) or SIZE))) end

-- Where they show: "everywhere", "instances" or "off" (off until asked for). Given a word it is set.
function M.ButtonsWhere(set)
    if set then M.db.buttons = set ~= "off" and set or nil; Refresh() end
    local w = M.db.buttons
    return (w == "everywhere" or w == "instances") and w or "off"
end
local function Wanted()
    local w = M.ButtonsWhere()
    return M.on and (w == "everywhere" or (w == "instances" and ns.Inside())) or false
end
function M.ButtonsUp() return B.root ~= nil and B.root:IsShown() and true or false end

-------------------------------------------------------------------------------
-- The trinkets to pick from
-------------------------------------------------------------------------------
local function Over(f) local ok, on = pcall(f.IsMouseOver, f); return ok and ns.plain(on) and on and true or false end
local function HideFly() if B.fly then B.fly:Hide(); B.fly.slot = nil end end

local function Pick(i)
    local fly = B.fly
    if fly.picks[i] then return fly.picks[i] end
    local b = CreateFrame("Button", nil, fly)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 1, -1)
    b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.hl = b:CreateTexture(nil, "HIGHLIGHT")
    b.hl:SetAllPoints()
    b.hl:SetColorTexture(1, 1, 1, 0.15)
    b:RegisterForClicks("LeftButtonUp")
    b:SetScript("OnClick", function(self)
        local slot = fly.slot
        if slot and self.item then M.Wear(slot, self.item) end
        HideFly()
        if GameTooltip then GameTooltip:Hide() end
    end)
    b:SetScript("OnEnter", function(self)
        if not (GameTooltip and self.item) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if not (GameTooltip.SetItemByID and pcall(GameTooltip.SetItemByID, GameTooltip, self.item)) then GameTooltip:SetText(M.Name(self.item), 1, 1, 1) end
        GameTooltip:AddLine(Fighting() and "Click: on as the fight ends" or "Click to put it on", BLUE[1], BLUE[2], BLUE[3])
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    fly.picks[i] = b
    return b
end

local function OpenFly(owner)
    local list = {}
    for _, e in ipairs(M.Choices()) do
        if not e.slot and e.usable ~= false then list[#list + 1] = e end
    end
    if not B.fly then
        local fly = CreateFrame("Frame", nil, UIParent)
        fly:SetFrameStrata("DIALOG")
        fly.picks = {}
        fly:SetClampedToScreen(true)
        Fill(fly, { 0.03, 0.035, 0.045, 0.94 }):SetAllPoints()
        Edge(fly, 1, 1, 1, 0.12)
        fly:EnableMouse(true)
        fly:SetScript("OnUpdate", function(self, dt)
            if (self.owner and Over(self.owner)) or Over(self) then self.away = 0 return end
            self.away = (self.away or 0) + (dt or 0)
            if self.away >= LINGER then HideFly() end
        end)
        fly:Hide()
        B.fly = fly
    end
    local fly = B.fly
    if #list == 0 then HideFly() return end
    fly.owner, fly.slot, fly.away = owner, owner.slot, 0
    local size = Size()
    local cols, rows = math.min(PER, #list), math.ceil(#list / PER)
    fly:SetSize(cols * (size + GAP) + GAP, rows * (size + GAP) + GAP)
    fly:ClearAllPoints()
    local _, y = owner:GetCenter()
    local _, mid = UIParent:GetCenter()
    if type(y) == "number" and type(mid) == "number" and y > mid then fly:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", -GAP, -GAP - 2)
    else fly:SetPoint("BOTTOMLEFT", owner, "TOPLEFT", -GAP, GAP + 2) end
    local picked = M.State().pick[owner.slot]
    for i, e in ipairs(list) do
        local b = Pick(i)
        b.item = e.id
        b:SetSize(size, size)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", fly, "TOPLEFT", GAP + ((i - 1) % PER) * (size + GAP), -GAP - math.floor((i - 1) / PER) * (size + GAP))
        b.icon:SetTexture(M.Icon(e.id))
        if picked == e.id then Edge(b, GOLD[1], GOLD[2], GOLD[3]) else
            local q = C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(e.id)
            Edge(b, K.QColor(type(q) == "number" and ns.plain(q) and q or 1))
        end
        b:Show()
    end
    for i = #list + 1, #fly.picks do fly.picks[i]:Hide() end
    fly:Show()
end

-------------------------------------------------------------------------------
-- The buttons
-------------------------------------------------------------------------------
local function Place()
    if not B.root or Fighting() then return end
    local at = type(M.db.buttonsAt) == "table" and M.db.buttonsAt or AT
    B.root:ClearAllPoints()
    B.root:SetPoint(at[1] or AT[1], UIParent, at[4] or at[1] or AT[4], tonumber(at[2]) or AT[2], tonumber(at[3]) or AT[3])
    local size = Size()
    B.root:SetSize(size * 2 + GAP, size)
    for i, slot in ipairs(SLOTS) do
        local b = B.slots[slot]
        b:SetSize(size, size)
        b:ClearAllPoints()
        b:SetPoint("LEFT", B.root, "LEFT", (i - 1) * (size + GAP), 0)
        local mark = math.floor(size * 0.5)
        b.next:SetSize(mark, mark)
    end
end

-- The click that is not the game's own: a pair waiting is put on or left, your own choice is handed back.
local function Clicked(self, button, down)
    if down or IsShiftKeyDown() then return end
    if button == "LeftButton" then
        if self.swaps and not Fighting() then M.Take() end
    elseif button == "RightButton" then
        local s = M.State()
        if s.picked or s.manual then M.Release()
        elseif s.waiting then M.Leave()
        elseif ns.TrinketWindow then ns.TrinketWindow() end
    end
end

local function SlotTip(self)
    if GameTooltip then
        local s = M.State()
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
        if not (s.worn[self.slot] and pcall(GameTooltip.SetInventoryItem, GameTooltip, "player", self.slot)) then GameTooltip:SetText("Trinket", 1, 1, 1) end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(self.swaps and not s.fight and "Click: put the waiting pair on" or "Click: use it", BLUE[1], BLUE[2], BLUE[3])
        GameTooltip:AddLine("Right-click: " .. ((s.picked or s.manual) and "back to swapping by itself" or s.waiting and "leave these on" or "the trinket window"), C.dim[1], C.dim[2], C.dim[3])
        GameTooltip:AddLine("Shift-drag: move them", C.dim[1], C.dim[2], C.dim[3])
        GameTooltip:Show()
    end
    OpenFly(self)
end

-- Let go of after a Shift-drag, or a fight has started under it: after that the game would refuse.
local function Drop()
    if not B.moving then return end
    B.moving = nil
    B.root:StopMovingOrSizing()
    local point, _, rel, x, y = B.root:GetPoint(1)
    if point then M.db.buttonsAt = { point, math.floor((tonumber(x) or 0) + 0.5), math.floor((tonumber(y) or 0) + 0.5), rel or point } end
    B.look()
end
local function Lift()
    if IsShiftKeyDown() and not Fighting() then HideFly(); B.root:StartMoving(); B.moving = true end
end

local function Build()
    if B.root or Fighting() then return B.root ~= nil end
    local root = CreateFrame("Frame", "PocketTweaksTrinketButtons", UIParent)
    root:SetFrameStrata("MEDIUM")
    root:SetFrameLevel(20)
    root:SetMovable(true)
    root:SetClampedToScreen(true)
    root:Hide()
    B.root = root
    for i, slot in ipairs(SLOTS) do
        local b = CreateFrame("Button", "PocketTweaksTrinketButton" .. i, root, "SecureActionButtonTemplate")
        b.slot = slot
        b:RegisterForClicks("AnyUp", "AnyDown")
        b:SetAttribute("useOnKeyDown", false)
        b:SetAttribute("type1", "macro")
        b:SetAttribute("macrotext1", "/use " .. slot)
        b:SetAttribute("shift-type1", "none")        -- a Shift-drag uses nothing
        Fill(b, { 0, 0, 0, 0.8 }):SetAllPoints()
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetPoint("TOPLEFT", 1, -1)
        b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b.hl = b:CreateTexture(nil, "HIGHLIGHT")
        b.hl:SetAllPoints()
        b.hl:SetColorTexture(1, 1, 1, 0.12)
        local ok, cd = pcall(CreateFrame, "Cooldown", nil, b, "CooldownFrameTemplate")
        if ok and cd then
            cd:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1)
            cd:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 1)
            b.cd = cd
        end
        -- the trinket that will come here, small in the corner, over the cooldown
        b.next = CreateFrame("Frame", nil, b)
        b.next:SetFrameLevel(40)
        b.next:SetPoint("TOPRIGHT", b, "TOPRIGHT", 5, 5)
        b.next.icon = b.next:CreateTexture(nil, "ARTWORK")
        b.next.icon:SetAllPoints()
        b.next.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        Edge(b.next, GOLD[1], GOLD[2], GOLD[3])
        b.next:Hide()
        b:RegisterForDrag("LeftButton")
        b:SetScript("OnDragStart", Lift)
        b:SetScript("OnDragStop", Drop)
        b:SetScript("OnEnter", SlotTip)
        b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        b:SetScript("PostClick", function(...)
            local good, err = pcall(Clicked, ...)
            if not good then M.err = tostring(err) end
        end)
        B.slots[slot] = b
    end
    -- the words, on a plain frame of its own: it may change its text, colour and width in a fight
    local plate = CreateFrame("Frame", nil, UIParent)
    plate:SetFrameStrata("MEDIUM")
    plate:SetFrameLevel(10)
    plate:SetPoint("TOPLEFT", root, "TOPLEFT", -5, 5)
    plate:SetPoint("BOTTOMLEFT", root, "BOTTOMLEFT", -5, -5)
    Fill(plate, { 0.03, 0.035, 0.045, 0.88 }):SetAllPoints()
    plate.head = Text(plate, 14, C.white)
    plate.head:SetPoint("BOTTOMLEFT", root, "RIGHT", 10, 2)
    plate.sub = Text(plate, 12, C.dim)
    plate.sub:SetPoint("TOPLEFT", root, "RIGHT", 10, -3)
    plate:RegisterForDrag("LeftButton")
    plate:SetScript("OnDragStart", Lift)
    plate:SetScript("OnDragStop", Drop)
    B.look = K.Grip(plate, function() return B.moving end, "Shift-drag: move these")
    plate:Hide()
    B.plate = plate
    Place()
    return true
end

-------------------------------------------------------------------------------
-- What they say
-------------------------------------------------------------------------------
-- The two lines, their colour, the pair the pictures show and the trinkets still to come.
local function Words(s)
    if s.picked then
        local t = {}
        for _, slot in ipairs(SLOTS) do if s.pick[slot] then t[#t + 1] = M.Name(s.pick[slot]) end end
        return s.fight and "After this fight" or "In a moment", table.concat(t, ", "), GOLD, s.worn, s.pick
    end
    if s.waiting then
        local come, names = {}, {}
        for _, slot in ipairs(SLOTS) do
            if s.want[slot] ~= s.worn[slot] then come[slot] = s.want[slot]; names[#names + 1] = M.Name(s.want[slot]) end
        end
        names = table.concat(names, ", ")
        if s.stuck then return "Put on by hand", names, C.bad, s.worn, come end
        if s.fight then return "After this fight", names, GOLD, s.worn, come end
        if s.ask then return "Click to put on", s.why or names, GOLD, s.want, {} end
        return "In a moment", names, GOLD, s.worn, come
    end
    local ahead = s.boss and ((s.nextUp and "next: " or "for ") .. s.boss) or nil
    if s.manual then return "Your choice", s.inside and "kept until the next boss dies" or "kept until the place or enemy changes", BLUE, s.worn, {} end
    if not s.label then return "No pair set", "right-click to set one", C.dim, s.worn, {} end
    if ahead and s.label:find(s.boss, 1, true) then return s.boss, s.nextUp and "next, your own pair is on" or "your own pair is on", C.white, s.worn, {} end
    return s.label, ahead or "", C.white, s.worn, {}
end

-- The tile in the Pocket Tweaks window: the same words, and the picture of the first trinket.
function M:Tile()
    local s = M.State()
    local head, _, color, show = Words(s)
    if not s.label and not s.picked and not s.waiting and not s.manual then head = "No pair set" end
    local id = show[SLOTS[1]] or show[SLOTS[2]]
    return head, color ~= C.white and color or nil, id and M.Icon(id) or nil
end
function M.Open() if ns.TrinketWindow then ns.TrinketWindow(true) end end

function Refresh()
    local want = Wanted()
    if want and not B.root and not Build() then return end          -- made as the fight ends
    if not B.root then return end
    if not Fighting() then
        B.root:SetShown(want)
        if not want then HideFly() end
    end
    B.plate:SetShown(B.root:IsShown())
    if not B.root:IsShown() then return end
    local s = M.State()
    local head, sub, color, show, come = Words(s)
    local swaps = s.waiting and s.ask and not s.stuck and not s.picked or false
    for _, slot in ipairs(SLOTS) do
        local b = B.slots[slot]
        local id = show[slot]
        b.icon:SetTexture(id and M.Icon(id) or QUESTION)
        b.icon:SetDesaturated(id == nil)
        b.icon:SetAlpha(id and 1 or 0.35)
        local q = id and C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(id)
        if color == GOLD and show == s.want then Edge(b, GOLD[1], GOLD[2], GOLD[3])
        else Edge(b, K.QColor(type(q) == "number" and ns.plain(q) and q or 1)) end
        b.next:SetShown(come[slot] ~= nil)
        if come[slot] then b.next.icon:SetTexture(M.Icon(come[slot])) end
        if b.cd then pcall(function() K.SetCool(b.cd, GetInventoryItemCooldown("player", slot)) end) end
        if not Fighting() and not B.fighting and b.swaps ~= swaps then     -- a click swaps while a pair waits for one, and uses the trinket otherwise
            b.swaps = swaps
            b:SetAttribute("type1", swaps and "none" or "macro")
        end
    end
    local p = B.plate
    p.head:SetText(head)
    p.head:SetTextColor(color[1], color[2], color[3])
    p.sub:SetText(sub)
    if color == GOLD or color == BLUE then Edge(p, color[1], color[2], color[3], 0.8) else Edge(p, 1, 1, 1, 0.1) end
    local wide = 0
    for _, t in ipairs({ p.head, p.sub }) do
        local ok, w = pcall(t.GetStringWidth, t)
        if ok and type(w) == "number" and ns.plain(w) then wide = math.max(wide, w) end
    end
    p:SetWidth(5 + Size() * 2 + GAP + 10 + math.ceil(wide) + 12)
    B.said = { head, sub }
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_EQUIPMENT_CHANGED",
    "BAG_UPDATE_COOLDOWN", "ZONE_CHANGED_NEW_AREA" }) do pcall(ev.RegisterEvent, ev, e) end
local function Safe()
    local ok, err = pcall(Refresh)
    if not ok then M.err = "buttons: " .. tostring(err) end
end
ev:SetScript("OnEvent", function(_, event)
    if not B.root and M.ButtonsWhere() == "off" then return end
    if event == "PLAYER_REGEN_DISABLED" and B.root then              -- the last moment before the game locks them: a click uses, whatever waits
        Drop()
        for _, slot in ipairs(SLOTS) do
            local b = B.slots[slot]
            if b.swaps and not Fighting() then b:SetAttribute("type1", "macro") end
            b.swaps = false
        end
        B.fighting = true
    elseif event == "PLAYER_REGEN_ENABLED" then
        B.fighting = nil
        if B.root then Place() end
    end
    Safe()
end)
M.watch[#M.watch + 1] = Safe
ns.toggleWatchers[#ns.toggleWatchers + 1] = function(m) if m == M then Safe() end end

-------------------------------------------------------------------------------
-- Settings
-------------------------------------------------------------------------------
local WHERE = { "off", "in dungeons and raids", "everywhere" }
local KEY = { off = "off", ["in dungeons and raids"] = "instances", everywhere = "everywhere" }

local function Reset() M.db.buttonsAt = nil; Place(); Safe() end

function M.ButtonsCommand(rest)
    local word, n = (rest or ""):match("^(%S*)%s*(.-)$")
    if KEY[word] or word == "instances" then M.ButtonsWhere(word)
    elseif word == "on" then M.ButtonsWhere("everywhere")
    elseif word == "size" and tonumber(n) then M.db.buttonSize = math.max(26, math.min(64, math.floor(tonumber(n)))); Place(); Safe()
    elseif word == "reset" then Reset() end
    local w = M.ButtonsWhere()
    ns.say("trinkets: the buttons on screen are " .. (w == "off" and "off" or w == "instances" and "on in dungeons and raids" or "on everywhere")
        .. ", size " .. Size() .. ". /pt trinkets buttons everywhere | instances | off | size 40 | reset. Shift-drag moves them.")
end

function M.ButtonOptions()
    return {
        { type = "choice", label = "Buttons on screen", values = WHERE,
          tip = "Your two trinkets as buttons: click one to use it, hover one to pick another. The words beside them say what is on, why, and who is next. Shift-drag moves them, out of a fight.",
          get = function() local w = M.ButtonsWhere(); return w == "instances" and WHERE[2] or w end,
          set = function(v) M.ButtonsWhere(KEY[v] or "off") end },
        { type = "slider", label = "Size of the buttons", min = 26, max = 64, step = 2, get = Size, set = function(v) M.db.buttonSize = v; Place(); Safe() end },
        { type = "button", label = "Put the buttons back where they started", func = Reset },
    }
end

M._buttons = { B = B, Refresh = Safe, Words = Words, OpenFly = OpenFly, Clicked = Clicked }
