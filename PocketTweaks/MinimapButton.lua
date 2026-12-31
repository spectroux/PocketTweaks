-- The minimap button: a small pocket on the edge of the minimap that opens the window.
--
-- Pointed at, it shows a small menu: the tweaks with a window of their own, how each stands, and all the tweaks. A
-- left-click opens or shuts the window with every tweak in it. A drag moves the button round the minimap's edge, and where it is
-- left is kept. It can be hidden: the box at the foot of the window, a right-click on the button, or
-- /pt minimap, which also brings it back.
--
-- It is made at login only if it is to be shown, its menu the first time it is pointed at, and nothing runs while it
-- sits there: the one OnUpdate is on only for as long as the button is being dragged.

local ADDON, ns = ...

local SIZE = 24
local HAT = "Interface\\AddOns\\" .. ADDON .. "\\Media\\pocket"     -- the pocket with the spanner, cut out from its background
local button

-- What is kept: { hide = true, angle = degrees round from the right, anticlockwise }
local function Saved()
    if type(PocketTweaksDB) ~= "table" then return nil end
    if type(PocketTweaksDB.ui) ~= "table" then PocketTweaksDB.ui = {} end
    if type(PocketTweaksDB.ui.minimap) ~= "table" then PocketTweaksDB.ui.minimap = {} end
    return PocketTweaksDB.ui.minimap
end

-- Where on the edge an angle is. On a square minimap the button runs along the sides and not through the corners.
local function Spot(angle, w, h, square)
    local a = math.rad(angle)
    local x, y = math.cos(a), math.sin(a)
    if square then
        local most = math.max(math.abs(x), math.abs(y))
        if most > 0 then x, y = x / most, y / most end
    end
    return x * w, y * h
end
ns.MinimapSpot = Spot

local function Square()
    if type(GetMinimapShape) ~= "function" then return false end
    local ok, shape = pcall(GetMinimapShape)
    return ok and type(shape) == "string" and shape ~= "ROUND"
end

local function Place()
    if not button or not Minimap then return end
    local s = Saved()
    local w = (tonumber((Minimap:GetWidth())) or 140) / 2 + 4
    local h = (tonumber((Minimap:GetHeight())) or 140) / 2 + 4
    local x, y = Spot(tonumber(s and s.angle) or 215, w, h, Square())
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

-- While it is dragged: the angle from the middle of the minimap to the pointer.
local function Follow()
    local mx, my = Minimap:GetCenter()
    local cx, cy = GetCursorPosition()
    local scale = tonumber((Minimap:GetEffectiveScale())) or 1
    if not (mx and my and cx and cy) or scale <= 0 then return end
    local s = Saved()
    if not s then return end
    local atan2 = math.atan2 or function(y, x) return math.atan(y, x) end
    s.angle = math.deg(atan2(cy / scale - my, cx / scale - mx))
    Place()
end

-------------------------------------------------------------------------------
-- The menu
-------------------------------------------------------------------------------
local LINGER, WIDE, HIGH = 0.25, 250, 34          -- seconds it stays once the pointer has left; a line's size
local menu, dragging

local function Shut() if menu then menu:Hide() end end

-- Shut once the pointer has been off both the button and the menu for a moment, so that it can cross from one to the other.
local function Leaving()
    C_Timer.After(LINGER, function()
        if menu and menu:IsShown() and not menu:IsMouseOver() and not (button and button:IsMouseOver()) then Shut() end
    end)
end

local function MenuLine(y, name, func)
    local K = ns.kit
    local b = CreateFrame("Button", nil, menu)
    b:SetSize(WIDE - 2, HIGH)
    b:SetPoint("TOPLEFT", menu, "TOPLEFT", 1, -y)
    b.lit = K.Fill(b, { 0.498, 0.831, 1, 0.16 })
    b.lit:SetAllPoints()
    b.lit:Hide()
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(22, 22)
    b.icon:SetPoint("LEFT", b, "LEFT", 10, 0)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.name = K.Text(b, 13, K.C.white)
    b.name:SetPoint("LEFT", b, "LEFT", 42, 0)
    b.name:SetText(name)
    b.words = K.Text(b, 11, K.C.dim)
    b.words:SetPoint("RIGHT", b, "RIGHT", -10, 0)
    b.words:SetPoint("LEFT", b.name, "RIGHT", 10, 0)
    b.words:SetJustifyH("RIGHT")
    b.words:SetWordWrap(false)
    b:SetScript("OnEnter", function(self) self.lit:Show() end)
    b:SetScript("OnLeave", function(self) self.lit:Hide(); Leaving() end)
    b:SetScript("OnClick", function() Shut(); func() end)
    return b
end

local function Menu()
    if not (ns.ui and ns.ui.Big and ns.kit) then return end
    if not menu then
        local K = ns.kit
        menu = CreateFrame("Frame", "PocketTweaksMinimapMenu", UIParent)
        menu:Hide()
        menu:SetFrameStrata("DIALOG")
        menu:SetClampedToScreen(true)
        menu:EnableMouse(true)
        K.Fill(menu, { 0.043, 0.043, 0.055, 0.97 }):SetAllPoints()
        K.Edge(menu, 1, 1, 1, 0.14)
        menu.lines = {}
        local y = 5
        for _, m in ipairs(ns.ui.Big()) do
            local b = MenuLine(y, m.name or m.key, m.Open)
            b.mod = m
            menu.lines[#menu.lines + 1] = b
            y = y + HIGH
        end
        local all = MenuLine(y, "All tweaks", function() ns.ToggleUI(true) end)
        all.icon:SetTexture(HAT)
        all.icon:SetTexCoord(0, 1, 0, 1)
        menu.all = all
        y = y + HIGH + 4
        local hint = K.Text(menu, 11, K.C.dim)
        hint:SetPoint("TOPLEFT", menu, "TOPLEFT", 11, -y)
        hint:SetText("Drag to move, right-click to hide")
        menu:SetSize(WIDE, y + 20)
        menu:SetScript("OnLeave", Leaving)
    end
    for _, b in ipairs(menu.lines) do ns.ui.FillTile(b) end
    -- on the side of the button that has the room
    local x, y = button:GetCenter()
    local w, h = UIParent:GetWidth(), UIParent:GetHeight()
    local scale = (button:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
    local right, high = (tonumber(x) or 0) * scale > (tonumber(w) or 0) / 2, (tonumber(y) or 0) * scale > (tonumber(h) or 0) / 2
    menu:ClearAllPoints()
    menu:SetPoint((high and "TOP" or "BOTTOM") .. (right and "RIGHT" or "LEFT"), button, (high and "BOTTOM" or "TOP") .. (right and "RIGHT" or "LEFT"), 0, high and -2 or 2)
    menu:Show()
end
ns.MinimapMenu = function() return menu end

local function Make()
    if button or not Minimap then return end
    button = CreateFrame("Button", "PocketTweaksMinimapButton", Minimap)
    button:SetSize(SIZE, SIZE)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    local hat = button:CreateTexture(nil, "ARTWORK")
    hat:SetTexture(HAT)
    hat:SetAllPoints()
    local lit = button:CreateTexture(nil, "OVERLAY")          -- the same picture again, added over itself while pointed at
    lit:SetTexture(HAT)
    lit:SetAllPoints()
    lit:SetBlendMode("ADD")
    lit:SetAlpha(0.3)
    lit:Hide()
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetScript("OnClick", function(_, which)
        Shut()
        if which == "RightButton" then
            ns.MinimapButton(false)
            ns.say("minimap button hidden. /pt minimap brings it back.")
        elseif ns.ToggleUI then
            ns.ToggleUI()
        end
    end)
    button:SetScript("OnDragStart", function(self) dragging = true; Shut(); self:SetScript("OnUpdate", Follow) end)
    button:SetScript("OnDragStop", function(self) dragging = nil; self:SetScript("OnUpdate", nil) end)
    button:SetScript("OnEnter", function()
        lit:Show()
        if not dragging then Menu() end
    end)
    button:SetScript("OnLeave", function()
        lit:Hide()
        Leaving()
    end)
    Place()
end

function ns.MinimapShown()
    local s = Saved()
    return not (s and s.hide)
end

-- Shows or hides the button, and keeps the choice.
function ns.MinimapButton(show)
    local s = Saved()
    if s then s.hide = (not show) or nil end
    if show then
        Make()
        if button then button:Show(); Place() end
    elseif button then
        Shut()
        button:Hide()
    end
    if ns.ui and ns.ui.Refresh then ns.ui.Refresh() end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function()
    if ns.MinimapShown() then
        local ok, err = pcall(Make)
        if not ok then ns.say("the minimap button could not be made: " .. tostring(err) .. ". /pt still opens the window.") end
    end
end)
