-- A line of words that shows for a moment: shared by the combat, dispel and death messages.
--
-- Each of those tweaks has one line of its own: large words, and smaller words under them where there is more to
-- say. A line is made the first time it is shown, hides itself after its hold, and runs nothing in between. Words
-- the game will not let an addon read can still be handed to it, and are drawn all the same.
--
-- The three start stacked in one spot above the middle of the screen (98, 76 and 54 up), 14 high, and each can be
-- dragged elsewhere.
--
-- What a line keeps in its tweak's settings: at = { point, x, y }, size, hold.
-- The commands every line answers, after its tweak's key:  test | move | reset | size 18 | hold 1.5

local _, ns = ...

local Line = {}
Line.__index = Line

-- M: the tweak. d: { name = a frame name, at = { "CENTER", 0, 150 }, size = 18, hold = 1.5, sample = function(line) end }
function ns.Line(M, d)
    return setmetatable({ M = M, d = d, shown = 0 }, Line)
end

function Line:Size()
    local n = tonumber(self.M.db.size)
    return n and n >= 10 and n <= 40 and n or self.d.size
end

function Line:Hold()
    local n = tonumber(self.M.db.hold)
    return n and n >= 0.5 and n <= 6 and n or self.d.hold
end

function Line:Place()
    local f = self.frame
    if not f then return end
    local at = type(self.M.db.at) == "table" and self.M.db.at or self.d.at
    f:ClearAllPoints()
    f:SetPoint(at[1] or "CENTER", UIParent, at[1] or "CENTER", tonumber(at[2]) or 0, tonumber(at[3]) or 0)
    local size = self:Size()
    self.words:SetFont(STANDARD_TEXT_FONT, size, "OUTLINE")
    self.under:SetFont(STANDARD_TEXT_FONT, math.max(10, math.floor(size * 0.72 + 0.5)), "OUTLINE")
    self.under:ClearAllPoints()
    self.under:SetPoint("TOP", f, "CENTER", 0, 4 - size / 2)
end

function Line:Build()
    if self.frame then return end
    local f = CreateFrame("Frame", self.d.name, UIParent)
    self.frame = f
    f:SetSize(320, 30)
    f:SetFrameStrata("HIGH")
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:EnableMouse(false)                 -- a line of words in the middle of the screen: the mouse only while it is being moved
    f:SetScript("OnDragStart", function(frame) if self.moving then frame:StartMoving() end end)
    f:SetScript("OnDragStop", function(frame)
        frame:StopMovingOrSizing()
        local point, _, _, x, y = frame:GetPoint(1)
        if point then self.M.db.at = { point, math.floor((tonumber(x) or 0) + 0.5), math.floor((tonumber(y) or 0) + 0.5) } end
    end)
    self.words = f:CreateFontString(nil, "OVERLAY")
    self.words:SetPoint("CENTER")
    self.under = f:CreateFontString(nil, "OVERLAY")
    self:Place()
    f:Hide()
end

-- Shows the line. words and under may be values the game will not let an addon read; under may be nil.
function Line:Show(words, under, r, g, b, ur, ug, ub)
    self:Build()
    self.words:SetText(words)
    self.words:SetTextColor(r or 1, g or 1, b or 1)
    if under == nil then self.under:SetText("") else self.under:SetText(under) end
    self.under:SetTextColor(ur or 0.85, ug or 0.85, ub or 0.85)
    if type(UIFrameFadeRemoveFrame) == "function" then pcall(UIFrameFadeRemoveFrame, self.frame) end
    self.frame:SetAlpha(1)
    self.frame:Show()
    self.shown = self.shown + 1
    local hold = self:Hold()
    if type(UIFrameFadeOut) == "function" and not self.moving then      -- it fades over the last half of its time
        local mine = {}
        self.fading = mine
        C_Timer.After(hold / 2, function()
            if self.fading == mine and self.token and not self.moving then pcall(UIFrameFadeOut, self.frame, hold / 2, 1, 0) end
        end)
    end
    local mine = {}
    self.token = mine
    C_Timer.After(hold, function()
        if self.token == mine and not self.moving then self.frame:Hide() end
    end)
end

function Line:Hide()
    self.token = nil
    self.moving = false
    if self.frame then self.frame:EnableMouse(false); self.frame:Hide() end
end

function Line:Move()
    self.moving = not self.moving
    self:Build()
    if self.moving then
        if type(UIFrameFadeRemoveFrame) == "function" then pcall(UIFrameFadeRemoveFrame, self.frame) end
        self.frame:SetAlpha(1)
        self.words:SetText(self.M.name or self.M.key)
        self.words:SetTextColor(1, 1, 1)
        self.under:SetText("drag me")
    end
    self.frame:EnableMouse(self.moving)
    self.frame:SetShown(self.moving)
    return self.moving
end

function Line:Sample()
    if self.d.sample then self.d.sample(self) end
    self.shown = self.shown - 1
end

-- The commands every line shares. true: the word was one of them.
function Line:Command(word, more)
    local M, key, n = self.M, self.M.key, tonumber(more)
    if word == "test" then
        self:Sample()
    elseif word == "move" then
        ns.say(key .. ": " .. (self:Move() and ("drag it where you want it, then /pt " .. key .. " move again to lock it.") or "locked there."))
    elseif word == "reset" then
        M.db.at = nil
        self:Place()
        ns.say(key .. ": back where it started.")
    elseif word == "size" and n then
        if n >= 10 and n <= 40 then M.db.size = n ~= self.d.size and math.floor(n) or nil; self:Place() else ns.say(key .. ": a size between 10 and 40.") end
    elseif word == "hold" and n then
        if n >= 0.5 and n <= 6 then M.db.hold = n ~= self.d.hold and n or nil else ns.say(key .. ": between 0.5 and 6 seconds.") end
    else
        return false
    end
    return true
end

-- The rows every line shares in the window.
function Line:Options(list)
    local M = self.M
    list[#list + 1] = { type = "number", label = "Text size", get = function() return self:Size() end,
                        set = function(n) if n >= 10 and n <= 40 then M.db.size = n ~= self.d.size and math.floor(n) or nil; self:Place() end end }
    list[#list + 1] = { type = "number", label = "Seconds it stays", get = function() return self:Hold() end,
                        set = function(n) if n >= 0.5 and n <= 6 then M.db.hold = n ~= self.d.hold and n or nil end end }
    list[#list + 1] = { type = "button", label = "Show a sample", func = function() self:Sample() end }
    list[#list + 1] = { type = "button", label = "Move it (click again to lock)", func = function() self:Move() end }
    list[#list + 1] = { type = "button", label = "Back where it started", func = function() M.db.at = nil; self:Place() end }
    return list
end
