-- ForeverCDs' window in a flat look: one column, class-coloured rows, and each player kept in one place.
--
-- ForeverCDs is another author's add-on (MIT licence). This works beside it and holds none of its files: with
-- ForeverCDs not loaded it does nothing. ForeverCDs has settings for the size of its rows, the spells and where
-- the window stands, and those are used as they are. What it has no setting for is done here, on its frames:
--   fixed order it moves a player down the list once they have used the spell, so rows shift under the mouse;
--               here each spell's players stay in name order
--   the look    ready is a class-coloured row, on cooldown is grey with the time and a thin line running down
-- Its row frames are handed out afresh at each refresh, ten times a second, so the places are gone over after each.
--
-- Switching it off takes a /reload, since the rows cannot be undressed.
--
--     /pt cdlook on | off

local _, ns = ...
local M = ns.Module("cdlook", "A flat, class-coloured look for the ForeverCDs window, with each player kept in one place")

local GAP = 8           -- between one spell's rows and the next heading
local ROW_GAP = 2       -- between rows
local HEADINGS = false  -- the spell's name above its rows
local MARKS = false     -- ForeverCDs' "?" on a ready row: it has not seen that player cast the spell yet
local HEAD = 20         -- a heading's height
local UNDER = 3         -- from a heading to its first row
local LINE = 3          -- the line that runs down on a cooldown
local PAD = 4           -- inside the window, as ForeverCDs has it
local FLAT = "Interface\\Buttons\\WHITE8X8"
local BACK = { 0.059, 0.059, 0.071, 0.92 }

local window, dirty, children, shown = nil, true, 0, {}

local function Mark() dirty = true end

local function Plain(v) return not (issecretvalue and issecretvalue(v)) end

local function Bigger(fs, size)
    local font, _, flags = fs:GetFont()
    if font then fs:SetFont(font, size, flags) end
end

local function Edges(row)
    for _, side in ipairs({ { "TOPLEFT", "TOPRIGHT", "SetHeight" }, { "BOTTOMLEFT", "BOTTOMRIGHT", "SetHeight" },
                            { "TOPLEFT", "BOTTOMLEFT", "SetWidth" }, { "TOPRIGHT", "BOTTOMRIGHT", "SetWidth" } }) do
        local t = row:CreateTexture(nil, "OVERLAY")
        t:SetColorTexture(0, 0, 0, 1)
        t:SetPoint(side[1])
        t:SetPoint(side[2])
        t[side[3]](t, 1)
    end
end

local function OnCooldown(row) return type(row.entry) == "table" and row.entry.state == "cooldown" end

local function Colour(row)
    local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[row.entry.class]
    if not c then return 0.6, 0.6, 0.6 end
    return c.r, c.g, c.b
end

-- The bar fills the row when the spell is ready and is a line along the foot of it on cooldown.
local function BarShape(row, line)
    if row.ptLine == line then return end
    row.ptLine = line
    row.bar:ClearAllPoints()
    row.bar:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -1, 1)
    if line then
        row.bar:SetPoint("BOTTOMLEFT", row.icon, "BOTTOMRIGHT", 0, 1)
        row.bar:SetHeight(LINE)
    else
        row.bar:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 0, -1)
    end
end

local function DressRow(row)
    row.ptDressed = true
    row.bg:SetAlpha(0)
    local back = row:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(BACK[1], BACK[2], BACK[3], BACK[4])
    Edges(row)
    local split = row:CreateTexture(nil, "OVERLAY")
    split:SetColorTexture(0, 0, 0, 1)
    split:SetPoint("TOPRIGHT", row.icon, "TOPRIGHT")
    split:SetPoint("BOTTOMRIGHT", row.icon, "BOTTOMRIGHT")
    split:SetWidth(1)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.bar:SetStatusBarTexture(FLAT)
    -- The words go by the row, since the bar changes its height.
    row.time:ClearAllPoints()
    row.time:SetPoint("RIGHT", row, "RIGHT", -5, 0)
    row.name:ClearAllPoints()
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 5, 0)
    row.name:SetPoint("RIGHT", row.time, "LEFT", -4, 0)
    Bigger(row.name, 13)
    Bigger(row.time, 13)
    if not MARKS then row.mark:SetAlpha(0) end
    local busy = false
    -- ForeverCDs colours the name, then the time, then the bar. Each is put right as it is set.
    local function Guard(fn)
        return function()
            if busy or type(row.entry) ~= "table" then return end
            busy = true
            fn()
            busy = false
        end
    end
    local Bar = Guard(function()
        local cooling, away = OnCooldown(row), row.entry.unavailable
        local r, g, b = Colour(row)
        BarShape(row, cooling and true or false)
        if cooling then
            local k = away and 0.35 or 0.75
            row.bar:SetStatusBarColor(r * k, g * k, b * k, 1)
        elseif away then
            row.bar:SetStatusBarColor(0, 0, 0, 0)
        else
            row.bar:SetStatusBarColor(r * 0.4, g * 0.4, b * 0.4, 0.92)
        end
        row.icon:SetAlpha((cooling or away) and 0.55 or 1)
    end)
    local Title = Guard(function()
        if OnCooldown(row) or row.entry.unavailable then
            row.name:SetTextColor(0.53, 0.53, 0.56)
        else
            row.name:SetTextColor(1, 1, 1)
        end
    end)
    local Time = Guard(function()
        if not OnCooldown(row) then row.time:SetText("") end
    end)
    hooksecurefunc(row.bar, "SetStatusBarColor", Bar)
    hooksecurefunc(row.name, "SetTextColor", Title)
    hooksecurefunc(row.time, "SetText", Time)
    hooksecurefunc(row.name, "SetText", Mark)
    Bar()
    Title()
    Time()
end

local function DressHeading(head)
    head.ptDressed = true
    head.icon:SetAlpha(0)
    if not HEADINGS then head:SetAlpha(0) end     -- ForeverCDs shows it again at each refresh, so it is made clear
    local back = head:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(BACK[1], BACK[2], BACK[3], BACK[4])
    local line = head:CreateTexture(nil, "ARTWORK")
    line:SetPoint("BOTTOMLEFT")
    line:SetPoint("BOTTOMRIGHT")
    line:SetHeight(1)
    local _, class = UnitClass("player")
    local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c then line:SetColorTexture(c.r, c.g, c.b, 1) else line:SetColorTexture(1, 1, 1, 0.6) end
    head:SetHeight(HEAD)
    head.ptCount = head:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    head.ptCount:SetPoint("RIGHT", head, "RIGHT", -5, 0)
    head.ptCount:SetTextColor(0.63, 0.63, 0.66)
    head.text:ClearAllPoints()
    head.text:SetPoint("LEFT", head, "LEFT", 5, 0)
    head.text:SetTextColor(0.92, 0.92, 0.93)
    local font, _, flags = head.text:GetFont()
    if font then
        head.text:SetFont(font, 12, flags)
        head.ptCount:SetFont(font, 12, flags)
    end
end

local function Name(row)
    local n = row.entry.name
    return type(n) == "string" and Plain(n) and n or ""
end
local function Guid(row)
    local g = row.entry.guid
    return type(g) == "string" and Plain(g) and g or ""
end
local function ByName(a, b)
    local an, bn = Name(a), Name(b)
    if an ~= bn then return an < bn end
    return Guid(a) < Guid(b)
end

-- ForeverCDs only moves a frame when its own place for it changes, so a frame stays where it is put here until then,
-- and its call is seen by the hook below.
local moving = false
local function Put(frame, x, y)
    if frame.ptX == x and frame.ptY == y then return end
    frame.ptX, frame.ptY = x, y
    moving = true
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", window, "TOPLEFT", x, -y)
    moving = false
end
local function Watch(frame)
    hooksecurefunc(frame, "SetPoint", function()
        if moving then return end
        frame.ptX, frame.ptY = nil, nil
        dirty = true
    end)
end

local function Layout()
    dirty = false
    local heads, columns, by = {}, {}, {}
    children = window:GetNumChildren()
    -- Frames come in the order they were made, which is the order ForeverCDs fills them in: the first heading that
    -- shows is the first spell's, and so on.
    for _, c in ipairs({ window:GetChildren() }) do
        local row, head = c.bar and c.time, c.text and c.icon and not c.bar
        if row or head then
            if not c.ptDressed then
                if row then DressRow(c) else DressHeading(c) end
                Watch(c)
            end
            if c:IsShown() then
                if head then
                    heads[#heads + 1] = c
                elseif type(c.entry) == "table" and type(c.spell) == "table" then
                    local key = c.spell.key or c.spell
                    local column = by[key]
                    if not column then
                        column = {}
                        by[key], columns[#columns + 1] = column, column
                    end
                    column[#column + 1] = c
                end
            end
        end
    end
    if #columns == 0 then return end
    shown = columns
    local width, height = columns[1][1]:GetWidth(), columns[1][1]:GetHeight()
    local y = PAD
    for i, column in ipairs(columns) do
        column.head = heads[i]
        if heads[i] then Put(heads[i], PAD, y) end
        if HEADINGS then y = y + HEAD + UNDER end
        table.sort(column, ByName)
        for _, row in ipairs(column) do
            Put(row, PAD, y)
            y = y + height + ROW_GAP
        end
        y = y - ROW_GAP + GAP
    end
    window:SetSize(2 * PAD + width, y - GAP + PAD)
end

local function Count()
    for _, column in ipairs(shown) do
        local ready = 0
        for _, row in ipairs(column) do
            if type(row.entry) == "table" and not OnCooldown(row) and not row.entry.unavailable then ready = ready + 1 end
        end
        local head = column.head
        if head and (head.ptReady ~= ready or head.ptOf ~= #column) then
            head.ptReady, head.ptOf = ready, #column
            head.ptCount:SetText(ready .. "/" .. #column)
        end
    end
end

local function Start()
    window = _G.ForeverCDsWindow
    -- ForeverCDs makes the window as tall as one long list for a moment at each refresh. Held inside the screen, that
    -- would push it up.
    window:SetClampedToScreen(false)
    local driver = CreateFrame("Frame", nil, window)
    driver:SetScript("OnUpdate", function()
        if dirty or window:GetNumChildren() ~= children then Layout() end
        if HEADINGS then Count() end
    end)
end


-- Another add-on that already dresses the window (it sets this flag) goes first: two would fight over the rows.
local function Theirs()
    local loaded = C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("SpectrouxTextures")
    return loaded and not (type(SpectrouxTexturesDB) == "table" and SpectrouxTexturesDB.cds == false) and true or false
end

local function Begin()
    if window or not M.on or Theirs() then return end
    if _G.ForeverCDsWindow then Start() end
end

function M:Init()
    local ev = CreateFrame("Frame")
    ev:RegisterEvent("PLAYER_ENTERING_WORLD")
    ev:SetScript("OnEvent", function(self)
        self:UnregisterEvent("PLAYER_ENTERING_WORLD")
        -- ForeverCDs makes its window at login; the wait lets fonts settle first.
        C_Timer.After(1, Begin)
    end)
end

function M:Toggled()
    if M.on then
        Begin()
    elseif window then
        ns.say("cdlook: ForeverCDs goes back to its own look at the next /reload.")
    end
end

function M:Status()
    if not _G.ForeverCDsWindow then return "ForeverCDs is not loaded" end
    if Theirs() then return "another add-on is dressing the window already" end
    return window and "dressing the ForeverCDs window" or "waiting"
end

function M:Command() ns.say("cdlook: " .. (M.on and "on" or "off") .. ", " .. M:Status() .. ". /pt cdlook on | off") end

M.name = "ForeverCDs look"
M.group = "combat"
M.desc = "Needs the ForeverCDs add-on. Its window becomes one flat column: a class-coloured row for a cooldown that is ready, grey with the time and a thin line for one that is not, and each player kept in the same place so rows stay still under the mouse. ForeverCDs' own settings for size, spells and position still apply. Switching this off takes a /reload."
M._test = { Theirs = Theirs, Window = function() return window end }
