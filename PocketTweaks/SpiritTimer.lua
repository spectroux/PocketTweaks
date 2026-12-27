-- A countdown to the next resurrection in a battleground.
--
-- The spirit healer at a battleground's graveyard brings everybody near it back at once, on a fixed beat. While you
-- are a ghost within its reach, one line above the middle of the screen counts the seconds to the next one, in
-- larger words than the game's own small window. It goes when you are alive again or walk out of reach.
-- Nothing is shown anywhere else.
--
--     /pt spirit            the state
--     /pt spirit size 22    10 to 40
--     /pt spirit y 110      up from the middle of the screen (-400 to 400)
--     /pt spirit test       a sample for five seconds

local _, ns = ...
local M = ns.Module("spirit", "A countdown to the next resurrection in a battleground")

local Y, SIZE, EVERY, TEST_FOR = 110, 22, 0.1, 5
local frame, text, near, testTill, shown = nil, nil, false, nil, 0

local function Size()
    local n = tonumber(M.db.size)
    return n and n >= 10 and n <= 40 and math.floor(n) or SIZE
end

local function At()
    local n = tonumber(M.db.y)
    return n and n >= -400 and n <= 400 and math.floor(n) or nil
end

-- Seconds to the next one, or nil where the game has none to give.
local function Left()
    if type(GetAreaSpiritHealerTime) ~= "function" then return nil end
    local ok, t = pcall(GetAreaSpiritHealerTime)
    if ok and ns.plain(t) and type(t) == "number" and t > 0 then return t end
end

local function Place()
    if not frame then return end
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, At() or Y)
    text:SetFont(STANDARD_TEXT_FONT, Size(), "OUTLINE")
    frame:SetSize(360, Size() + 8)
    ns.Stack("over", frame, function() return not At() and Y or nil end)
end

local function Words(t) return ("Resurrection in |cffffffff%d|r"):format(math.ceil(t)) end

local function Tick(self, elapsed)
    self.since = (self.since or 0) + elapsed
    if self.since < EVERY then return end
    self.since = 0
    local now = GetTime()
    if testTill then
        if now >= testTill then testTill = nil else text:SetText(Words(testTill - now + 12)) return end
    end
    if not (M.on and near) then self:Hide() return end
    local t = Left()
    -- the game reads nothing for a moment as each wave goes: the line is blank until the next count starts
    text:SetText(t and Words(t) or "")
end

local function Build()
    if frame then return end
    frame = CreateFrame("Frame", "PocketTweaksSpirit", UIParent)
    frame:SetFrameStrata("HIGH")
    if frame.EnableMouse then frame:EnableMouse(false) end
    text = frame:CreateFontString(nil, "OVERLAY")
    text:SetPoint("CENTER")
    text:SetTextColor(0.5, 0.83, 1)
    frame:Hide()
    Place()
    frame:SetScript("OnUpdate", Tick)
end

local function Up()
    Build()
    if not frame:IsShown() then
        frame.since = EVERY
        frame:Show()
    end
end

local function Event(_, event)
    if event == "AREA_SPIRIT_HEALER_IN_RANGE" then
        near = true
        if M.on then
            if Left() then shown = shown + 1 end
            Up()
        end
    else
        near = false                       -- out of reach, alive again, or somewhere new
    end
end

function M:Init()
    local ev = CreateFrame("Frame")
    for _, e in ipairs({ "AREA_SPIRIT_HEALER_IN_RANGE", "AREA_SPIRIT_HEALER_OUT_OF_RANGE", "PLAYER_UNGHOST", "PLAYER_ALIVE",
                         "PLAYER_ENTERING_WORLD" }) do
        pcall(ev.RegisterEvent, ev, e)
    end
    ev:SetScript("OnEvent", Event)
end

function M:Toggled()
    if not M.on then testTill = nil; if frame then frame:Hide() end end
end

function M:Status()
    if not M.on then return nil end
    if type(GetAreaSpiritHealerTime) ~= "function" then return "idle: this client has no spirit healer timer to read" end
    return shown == 1 and "1 wait counted this session" or (shown .. " waits counted this session")
end

local function Sample()
    testTill = GetTime() + TEST_FOR
    Up()
end

function M:Command(rest)
    local word, more = (rest or ""):lower():match("^(%S*)%s*(.-)%s*$")
    local n = tonumber(more)
    if word == "test" then return Sample() end
    if word == "size" and n then
        if n >= 10 and n <= 40 then M.db.size = n ~= SIZE and math.floor(n) or nil; Place() else ns.say("spirit: between 10 and 40.") end
    elseif word == "y" and n then
        if n >= -400 and n <= 400 then M.db.y = n ~= Y and math.floor(n) or nil; Place() else ns.say("spirit: between -400 and 400.") end
    elseif word == "reset" then
        M.db.y = nil
        Place()
    end
    ns.say("spirit: " .. (M.on and "on, " .. M:Status() or "off") .. ". size 22, y 110, reset, test")
end

M._test = { Frame = function() return frame end, Text = function() return text end, Near = function() return near end }
M.name = "Spirit healer countdown"
M.group = "combat"
M.desc = "In a battleground, while you are a ghost near the spirit healer, one line above the middle of the screen counts the seconds to the next resurrection."
M.options = {
    { type = "number", label = "Text size", get = Size,
      set = function(n) n = tonumber(n); if n and n >= 10 and n <= 40 then M.db.size = n ~= SIZE and math.floor(n) or nil; Place() end end },
    { type = "number", label = "Up from the middle of the screen", get = function() return At() or Y end,
      set = function(n) n = tonumber(n); if n and n >= -400 and n <= 400 then M.db.y = n ~= Y and math.floor(n) or nil; Place() end end },
    { type = "button", label = "Show a sample", func = Sample },
}
