-- The minimap button: a small pocket on the edge of the minimap that opens the window.
--
-- A left-click opens or shuts the window. A drag moves the button round the minimap's edge, and where it is
-- left is kept. It can be hidden: the box at the foot of the window, a right-click on the button, or
-- /pt minimap, which also brings it back.
--
-- It is made at login only if it is to be shown, and nothing runs while it sits there: the one OnUpdate is on
-- only for as long as the button is being dragged.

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
        if which == "RightButton" then
            ns.MinimapButton(false)
            ns.say("minimap button hidden. /pt minimap brings it back.")
        elseif ns.ToggleUI then
            ns.ToggleUI()
        end
    end)
    button:SetScript("OnDragStart", function(self) self:SetScript("OnUpdate", Follow) end)
    button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    button:SetScript("OnEnter", function(self)
        lit:Show()
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Pocket Tweaks", 1, 1, 1)
        GameTooltip:AddLine("Click to open. Drag to move.", 0.8, 0.8, 0.8)
        GameTooltip:AddLine("Right-click to hide; /pt minimap brings it back.", 0.6, 0.6, 0.63)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function()
        lit:Hide()
        if GameTooltip then GameTooltip:Hide() end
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
