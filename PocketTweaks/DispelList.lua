-- Dispel list: who near you has something you can remove, as a short list of names.
--
-- A row shows only while that person has a debuff you can take off: its icon, their name in their class colour and the
-- time left. Rows close up as people are cleansed. Click a row to cast your dispel on them, or point at it and press a
-- mouseover macro. A class with two dispels has the second on the right button.
--
-- HOW: addons are not told who has what in a fight, so the game does the work. Each person has an aura container of
-- the game's, filtered to what you can remove, which shows, fills and hides its own row. A container is as tall as the
-- row in it, or nothing, and the next one hangs from its foot: that is what closes the list up. A secure button lies on
-- each container, so it moves and shrinks with it, and an empty list takes no clicks. Tried in a fight on Forever,
-- 24 December 2026: the rows closed up and a click cast on the right person.
--
-- WHAT IT CANNOT DO: say how many there are, put the worst first, or play a sound: each needs what the game keeps back.
-- One debuff is shown for each person. Someone who joins in the middle of a fight is named when it ends.
--
-- WHAT IT COSTS: nothing while off. On, the game's own aura work for each person, and a look at who is in range four
-- times a second while in a group. The raid's forty rows are made the first time you are in a raid, one a frame.
--
--     /pt dispels                     the state
--     /pt dispels test | move | reset
--     /pt dispels size 100            50 to 200
--     /pt dispels range off           do not fade people out of range (on brings it back)

local _, ns = ...
local M = ns.Module("dispels", "Dispel list: who has something you can remove, to click or point at")

local W, H, GAP, ICON, FADED = 190, 26, 3, 22, 0.35
local X, Y = -480, 80                  -- the list's top left corner, from the middle of the screen
local PURPLE, GREY = { 0.6, 0, 1 }, { 0.75, 0.75, 0.8 }
-- Your dispels by class: each button's are in order of choice, and any rank says the spell is known.
local SPELLS = {
    MAGE = { { { 475 } } },
    DRUID = { { { 2782 } }, { { 2893 }, { 8946 } } },
    PALADIN = { { { 4987 }, { 1152 } } },
    PRIEST = { { { 527, 988 } }, { { 552 }, { 528 } } },
    SHAMAN = { { { 526 } }, { { 2870 } } },
}

local root, sample, listener, ticker, formatter
local halves = {}                      -- the party's rows and the raid's: { holder, rows, units, made }
local class
local casts = {}                       -- the names of the dispels on the left and right buttons
local late, moving, untilTime = {}, false, nil

local function Fighting() return InCombatLockdown() and true or false end

local function Size()
    local n = tonumber(M.db.size)
    return n and n >= 50 and n <= 200 and n or 100
end

-- Runs fn now, or once the fight is over: what holds a secure button cannot be changed in one.
local function Calm(key, fn)
    if Fighting() then late[key] = fn return false end
    late[key] = nil
    fn()
    return true
end

local function Known(id)
    return ns.Knows(id)
end

local function FindCasts()
    local found = {}
    for _, choices in ipairs(SPELLS[class] or {}) do
        local name
        for _, ranks in ipairs(choices) do
            for _, id in ipairs(ranks) do
                if not name and Known(id) then
                    local ok, n = pcall(C_Spell.GetSpellName, id)
                    if ok and ns.plain(n) and type(n) == "string" and n ~= "" then name = n end
                end
            end
        end
        if name then found[#found + 1] = name end
    end
    casts = found
end

-- Whole seconds, then minutes. The game writes the time itself, by these rules.
local function Formatter()
    if formatter ~= nil then return formatter or nil end
    formatter = false
    pcall(function()
        local up = Enum.NumericRuleFormatRounding.Up
        local f = C_StringUtil.CreateNumericRuleFormatter()
        f:SetBreakpoints({
            { threshold = 0, format = "%d", step = 1, rounding = up },
            { threshold = 90, format = "%dm", step = 60, rounding = up, components = { { div = 60 } } },
        })
        formatter = f
    end)
    return formatter or nil
end

local function Words(parent, colour)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFont(STANDARD_TEXT_FONT, 14, "OUTLINE")
    fs:SetTextColor(colour[1], colour[2], colour[3])
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    return fs
end

-- For a UI pack: a place of its own for the list, and a hand in each row's look. Neither changes a row's size or
-- its button, and a place the player dragged the list to still wins.
local home, look, drawn = nil, nil, {}
local function Look(row)
    if not look then return end
    local ok, err = pcall(look, row)
    if not ok then M.lookErr = tostring(err) end
end

-- A row's look, from the top left corner of `host`. Returns its icon, name and time.
local function Draw(host)
    local back = host:CreateTexture(nil, "BACKGROUND")
    back:SetPoint("TOPLEFT")
    back:SetSize(W, H)
    back:SetColorTexture(0.05, 0.05, 0.06, 0.88)
    local c = class == "MAGE" and PURPLE or GREY
    local edge = host:CreateTexture(nil, "BORDER")
    edge:SetPoint("TOPLEFT")
    edge:SetSize(3, H)
    edge:SetColorTexture(c[1], c[2], c[3], 1)
    local icon = host:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 5, -(H - ICON) / 2)
    icon:SetSize(ICON, ICON)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local time = Words(host, { 1, 1, 1 })
    time:SetPoint("TOPRIGHT", host, "TOPLEFT", W - 5, -6)
    local name = Words(host, { 1, 1, 1 })
    name:SetPoint("TOPLEFT", ICON + 11, -6)
    name:SetWidth(W - ICON - 11 - 38)
    name:SetJustifyH("LEFT")
    local row = { host = host, back = back, edge = edge, icon = icon, name = name, time = time, w = W, h = H }
    drawn[#drawn + 1] = row
    Look(row)
    return icon, name, time
end

-- Who a row is for. Words in the game's button cannot be changed while auras are hidden: false if it was refused.
local function Name(row)
    local name, kind
    local ok = pcall(function()
        if UnitExists(row.unit) then name, kind = UnitName(row.unit), select(2, UnitClass(row.unit)) end
    end)
    if not ok or not ns.plain(name) or not ns.plain(kind) then return false end
    local c = kind and RAID_CLASS_COLORS and RAID_CLASS_COLORS[kind]
    local key = (name or "") .. "/" .. (kind or "")
    if row.named == key then return true end
    local fine = true
    for _, fs in ipairs(row.texts) do
        if not pcall(function()
            fs:SetText(name or "")
            fs:SetTextColor(c and c.r or 1, c and c.g or 1, c and c.b or 1)
        end) then fine = false end
    end
    row.named = fine and key or nil
    return fine
end

local function Arm(row)
    local b = row.button
    for i = 1, 2 do
        b:SetAttribute("type" .. i, casts[i] and "spell" or nil)
        b:SetAttribute("spell" .. i, casts[i])
    end
end

local function Make(half, unit)
    local row = { unit = unit, texts = {} }
    local above = half.rows[#half.rows]
    local c = CreateFrame("AuraContainer", nil, half.holder, "CustomAuraContainerTemplate")
    c:SetSize(1, 1)
    -- The group goes in before the container is hung from another, and the secure button is made as its child: the game
    -- refuses to hang a frame from a container that shows groups unless that frame already has the container's limits.
    c:AddAuraGroup("PocketTweaksDispel_" .. unit, "HARMFUL|RAID_PLAYER_DISPELLABLE", {
        maxFrameCount = 1,
        layout = { elementWidth = W, elementHeight = H + GAP },
        initializeFrame = function(button)
            -- an error in here would undo the game's own work on the row, so it is caught and kept
            local ok, err = pcall(function()
                button:SetSize(W, H + GAP)
                if button.SetMouseClickEnabled then button:SetMouseClickEnabled(false) end
                if button.SetMouseMotionEnabled then button:SetMouseMotionEnabled(false) end
                local icon, name, time = Draw(button)
                row.texts[#row.texts + 1] = name
                button:SetIcon(icon)
                local f = Formatter()
                button:SetDurationText(time, f and { textFormatter = f } or nil)
            end)
            if not ok then M.rowErr = tostring(err) end
        end,
    })
    if above then c:SetPoint("TOPLEFT", above.container, "BOTTOMLEFT") else c:SetPoint("TOPLEFT", half.holder, "TOPLEFT") end
    local b = CreateFrame("Button", "PocketTweaksDispel_" .. unit, c, "SecureActionButtonTemplate")
    b:SetAllPoints(c)
    b:SetFrameLevel(c:GetFrameLevel() + 20)
    b:RegisterForClicks("AnyDown", "AnyUp")
    b:SetAttribute("unit", unit)
    row.container, row.button = c, b
    half.rows[#half.rows + 1] = row
    Arm(row)
    c:SetUnit(unit)
    if not Name(row) then M.nameless = true end
end

local function Live() return M.on and #casts > 0 end

-- The game shows one half or the other by itself, in a fight too.
local function Drive()
    if not root then return end
    local on = Live() and not moving
    for key, half in pairs(halves) do
        local rule = key == "raid" and "[group:raid] show; hide" or "[group:raid] hide; show"
        rule = on and rule or "hide"
        if half.rule ~= rule then
            RegisterStateDriver(half.holder, "visibility", rule)
            half.rule = rule
        end
    end
end

local function Place()
    local s = Size() / 100
    for _, f in pairs({ root = root, sample = sample }) do       -- the sample is there before the list has ever been on
        f:SetScale(s)
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", UIParent, "CENTER", (tonumber(M.db.x) or (home and home.x) or X) / s, (tonumber(M.db.y) or (home and home.y) or Y) / s)
    end
end

local function Build(half)
    if Fighting() then late[half] = function() Build(half) end return end
    late[half] = nil
    half.building = nil
    if half.failed or not Live() then return end
    local unit = half.units[#half.rows + 1]
    if not unit then return end
    local ok, err = pcall(Make, half, unit)
    if not ok then half.failed = true; M.rowErr = tostring(err) return end
    if half.units[#half.rows + 1] then
        half.building = true
        C_Timer.After(0, function() Build(half) end)
    end
end

local function Half(key, units)
    local holder = CreateFrame("Frame", nil, root, "SecureHandlerStateTemplate")
    holder:SetPoint("TOPLEFT")
    holder:SetSize(W, 1)
    halves[key] = { holder = holder, rows = {}, units = units }
end

local function InRaid()
    local ok, yes = pcall(IsInRaid)
    return ok and ns.plain(yes) and yes and true or false
end

local function Current() return halves[InRaid() and "raid" or "party"] end

-- The people have changed, or the list has just come on: the rows are made if need be, named and read again.
local function Refresh()
    if not root or not Live() then return end
    local half = Current()
    if not half.building and #half.rows < #half.units then Build(half) end
    M.nameless = nil
    for _, row in ipairs(half.rows) do
        if not Name(row) then M.nameless = true end
        if row.container.UpdateAllAuras then pcall(row.container.UpdateAllAuras, row.container) end
    end
end

local function Fade()
    if not root or not Live() then return end
    for _, row in ipairs(Current().rows) do
        local c = row.container
        pcall(function()
            local me = UnitIsUnit(row.unit, "player")
            if M.db.range == false or (ns.plain(me) and me) or not c.SetAlphaFromBoolean then
                c:SetAlpha(1)
            else
                c:SetAlphaFromBoolean(UnitInRange(row.unit), 1, FADED)       -- the answer may be hidden: the game reads it
            end
        end)
    end
end

-- The fade is looked at four times a second while it is wanted. Without it every row is made solid once, and nothing runs.
local function Range()
    if M.on and M.db.range ~= false then
        if not ticker then ticker = C_Timer.NewTicker(0.25, Fade) end
        Fade()
        return
    end
    if ticker then ticker:Cancel(); ticker = nil end
    for _, half in pairs(halves) do
        for _, row in ipairs(half.rows) do pcall(row.container.SetAlpha, row.container, 1) end
    end
end

local function Sampling()
    local on = moving or (untilTime ~= nil)
    sample:SetShown(on)
    sample:EnableMouse(moving)
    sample.hint:SetShown(moving)
end

local function BuildSample()
    sample = CreateFrame("Frame", "PocketTweaksDispelSample", UIParent)
    sample:SetSize(W, 3 * (H + GAP))
    sample:SetFrameStrata("HIGH")
    sample:SetMovable(true)
    sample:SetClampedToScreen(true)
    sample:RegisterForDrag("LeftButton")
    local people = { { "Tank", "WARRIOR", 136139, "8" }, { "Healer", "PRIEST", 136162, "6" }, { "Friend", "HUNTER", 136138, "5" } }
    for i, p in ipairs(people) do
        local host = CreateFrame("Frame", nil, sample)
        host:SetPoint("TOPLEFT", 0, -(i - 1) * (H + GAP))
        host:SetSize(W, H)
        local icon, name, time = Draw(host)
        icon:SetTexture(p[3])
        name:SetText(p[1])
        time:SetText(p[4])
        local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[p[2]]
        if c then name:SetTextColor(c.r, c.g, c.b) end
        if i == 3 then host:SetAlpha(FADED) end
    end
    sample.hint = Words(sample, { 1, 0.82, 0.2 })
    sample.hint:SetPoint("BOTTOMLEFT", sample, "TOPLEFT", 0, 4)
    sample.hint:SetText("Drag me")
    sample:SetScript("OnDragStart", function(self) if moving then self:StartMoving() end end)
    sample:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local s, left, top = Size() / 100, self:GetLeft(), self:GetTop()
        local ux, uy = UIParent:GetCenter()
        if left and top and ux then M.db.x, M.db.y = math.floor(left * s - ux + 0.5), math.floor(top * s - uy + 0.5) end
        Calm("place", Place)
    end)
    Sampling()
end

local function Test()
    untilTime = GetTime() + 5
    Sampling()
    C_Timer.After(5.1, function()
        if untilTime and GetTime() >= untilTime then untilTime = nil; Sampling() end
    end)
end

function M.Sample(on)
    if not sample then return end
    untilTime = on and GetTime() + 3600 or nil
    Sampling()
end

-- Where the list stands until the player moves it: x and y as X and Y above. SetHome() goes back to those.
function M.SetHome(x, y)
    x, y = tonumber(x), tonumber(y)
    home = x and y and { x = x, y = y } or nil
    Calm("place", Place)
end

-- fn(row) is called for every row there is and every one made later: { host, back, edge, icon, name, time, w, h }.
function M.SetLook(fn)
    look = type(fn) == "function" and fn or nil
    if look then Calm("look", function() for _, row in ipairs(drawn) do Look(row) end end) end
end

local function Move()
    if Fighting() then ns.say("dispels: after the fight.") return end
    moving = not moving
    Sampling()
    Drive()
end

local function Reset()
    M.db.x, M.db.y, M.db.size = nil, nil, nil
    Calm("place", Place)
end

local EVENTS = { "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "SPELLS_CHANGED" }

-- Your spells are looked up again: a dispel just learned brings the list, on the right buttons.
local function Learn()
    local was = table.concat(casts, "/")
    FindCasts()
    if was == table.concat(casts, "/") then return end
    for _, half in pairs(halves) do for _, row in ipairs(half.rows) do Arm(row) end end
end

local function Begin()
    if not M.on then return end
    if not root then
        root = CreateFrame("Frame", "PocketTweaksDispelList", UIParent)
        root:SetSize(W, 1)
        root:SetFrameStrata("MEDIUM")
        local raid = {}
        for i = 1, 40 do raid[i] = "raid" .. i end
        Half("party", { "player", "party1", "party2", "party3", "party4" })
        Half("raid", raid)
        Place()
    end
    Learn()
    Drive()
    Refresh()
end

local function OnEvent(_, event)
    if event == "PLAYER_REGEN_DISABLED" then
        -- the game's lock on secure frames falls just after this, so the list can still be brought back
        if moving then moving = false; Sampling(); Calm("drive", Drive) end
        return
    elseif event == "PLAYER_REGEN_ENABLED" then
        local todo = late
        late = {}
        for _, fn in pairs(todo) do fn() end
        if M.nameless then C_Timer.After(1, Refresh) end
        return
    elseif event == "GROUP_ROSTER_UPDATE" and root then
        Refresh()
        return
    end
    Calm("begin", Begin)
end

function M:Init()
    class = select(2, UnitClass("player"))
    BuildSample()
    Place()
    listener = CreateFrame("Frame")
    listener:SetScript("OnEvent", OnEvent)
    self:Toggled()
end

function M:Toggled()
    if not listener then return end
    if M.on then
        for _, e in ipairs(EVENTS) do listener:RegisterEvent(e) end
        Range()
        if IsLoggedIn and IsLoggedIn() then Calm("begin", Begin) end
    else
        Range()
        moving = false
        Sampling()
        if Fighting() then
            late.off = function() Drive(); if not M.on then listener:UnregisterAllEvents() end end
        else
            listener:UnregisterAllEvents()
            Drive()
        end
    end
end

function M:Status()
    if not M.on then return nil end
    if M.rowErr then return "stopped on an error: " .. M.rowErr end
    if not SPELLS[class] then return "your class has no dispel" end
    if #casts == 0 then return "no dispel learned yet" end
    local s = "click for " .. casts[1]
    if casts[2] then s = s .. ", right-click for " .. casts[2] end
    return s
end

function M:Command(rest)
    local word, more = (rest or ""):lower():match("^(%S*)%s*(.-)%s*$")
    if word == "test" then Test() return end
    if word == "move" then
        Move()
        if moving then ns.say("dispels: drag the list, then /pt dispels move again to lock it.") end
        return
    elseif word == "reset" then Reset()
    elseif word == "size" and tonumber(more) then
        M.db.size = math.max(50, math.min(200, tonumber(more)))
        Calm("place", Place)
    elseif word == "range" and (more == "on" or more == "off") then
        M.db.range = more ~= "off"
        Range()
    end
    ns.say("dispels: " .. (M.on and "on, " .. M:Status() or "off") .. ". test, move, reset, size 100, range on or off")
end

M.name = "Dispel list"
M.desc = "A short list of the people in your party or raid who have something you can remove, with its icon and time left. Click a name to cast your dispel on them, or point at it and press a mouseover macro. A second dispel, if your class has one, is on the right button. Names go as people are cleansed, and people out of range are faded."
M.group = "combat"
M.options = {
    { type = "button", label = "Show it for 5 seconds", func = Test },
    { type = "button", label = "Move it (click again to lock)", func = Move },
    { type = "button", label = "Back to its first place and size", func = Reset },
    { type = "slider", label = "Size (%)", min = 50, max = 200, step = 5,
      get = Size, set = function(v) M.db.size = v; Calm("place", Place) end },
    { type = "toggle", label = "Fade people out of range", get = function() return M.db.range ~= false end, set = function(v) M.db.range = v and true or false; Range() end },
}

M._test = { Halves = function() return halves end, Casts = function() return casts end, Late = function() return late end,
            Sample = function() return sample end, Root = function() return root end, Fade = Fade }
