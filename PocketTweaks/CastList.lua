-- Enemy casts: a list of what the mobs near you are casting.
--
-- In a five-man dungeon, a short stack of bars, one for each enemy on a nameplate that is in the fight and
-- casting: its raid marker, the spell's icon and name, who the cast is at, and the bar running (filling for a
-- cast, draining for a channel). Five at most, the oldest at the top.
--
-- The colour says what you can do about it: green while your interrupt is ready, orange-red while it is on
-- cooldown, amber on a character with no interrupt, grey for a cast that cannot be interrupted. A cast that is
-- interrupted turns pale blue and says so for a second. A bar goes as its cast ends or its mob dies or leaves
-- the screen.
--
-- HOW: an addon may be refused the name of a spell or a mob in a dungeon, but it may still hand those to the
-- screen. So nothing here reads them. Each nameplate in sight gets a listener of its own for that one unit's
-- cast events (the game then says which unit by which listener it calls). The spell's name and icon go straight
-- to the text and the picture, and the game runs the bar itself from the cast's own timer, so no code of this
-- tweak's runs per frame however many mobs are casting. Your interrupt is timed from your own cast of it.
--
-- WHO IT IS AT: the target's name is written in its class colour, and a cast at you says YOU in red with a red
-- edge on the bar. The game keeps both answers from addons in a dungeon but will draw by them: the class goes
-- to the game's own colour table and the "is it me" answer sets which of the two words is seen.
--
-- WHAT IT CANNOT DO: show the seconds left as a number, shorten a long name, or fade a mob that is out of
-- range. Each needs a value the game keeps from addons in a dungeon.
--
-- WHAT IT COSTS: nothing out of a dungeon: the nameplate events are listened for only inside one (or everywhere,
-- if you ask). Inside, a few lines of Lua each time a mob starts or stops a cast, or a nameplate comes or goes.
--
--     /pt castlist                    the state
--     /pt castlist everywhere on      out in the world too (off: five-man dungeons only)
--     /pt castlist rows 5             how many bars at most (1 to 10)
--     /pt castlist width 268          120 to 400
--     /pt castlist test | move | reset

local _, ns = ...
local M = ns.Module("castlist", "Enemy casts: what the mobs near you are casting, in dungeons")

local AT, WIDE, HIGH, GAP, MOST = { "TOP", 381, 176, "CENTER" }, 268, 24, 1, 5
local KICKS = {}                       -- the interrupts, by spell: yours is found among them
for _, id in ipairs({ 2139, 19244, 19647, 1766, 1767, 1768, 1769, 6552, 6554, 72, 1671, 1672, 8042, 8044, 8045, 8046, 10412, 10413, 10414, 15487, 16979 }) do KICKS[id] = true end
local READY, WAIT, PLAINC, LOCKED, DONE = { 0.3, 0.85, 0.35 }, { 0.95, 0.4, 0.2 }, { 0.95, 0.7, 0.2 }, { 0.55, 0.55, 0.6 }, { 0.6, 0.8, 1 }
local MARKS = "Interface\\TargetingFrame\\UI-RaidTargetingIcons"
local STARTS = { UNIT_SPELLCAST_START = true, UNIT_SPELLCAST_CHANNEL_START = true, UNIT_SPELLCAST_DELAYED = true,
                 UNIT_SPELLCAST_CHANNEL_UPDATE = true, UNIT_SPELLCAST_INTERRUPTIBLE = true, UNIT_SPELLCAST_NOT_INTERRUPTIBLE = true }
local ENDS = { UNIT_SPELLCAST_STOP = true, UNIT_SPELLCAST_CHANNEL_STOP = true, UNIT_SPELLCAST_INTERRUPTED = true, UNIT_SPELLCAST_FAILED = true }
local LONGEST = 45                     -- a bar still up after this long is taken down, whatever became of its cast

local frame, plates, zone, own
local hasKick, readyAt = false, 0       -- whether this character has an interrupt, and when it is next ready
local listeners, spare = {}, {}        -- [unit] = its listener; listeners not in use
local rows, pool, order = {}, {}, {}   -- [unit] = its bar; bars not in use; the units with a bar, oldest first
local active, moving, sampling = false, false, false
local Unsample
local state = { shown = 0 }

local function Width()
    local n = tonumber(M.db.width)
    return n and n >= 120 and n <= 400 and n or WIDE
end

local function Most()
    local n = tonumber(M.db.rows)
    return n and n >= 1 and n <= 10 and math.floor(n) or MOST
end

local function Place()
    if not frame then return end
    local at = type(M.db.at) == "table" and M.db.at or AT
    frame:ClearAllPoints()
    frame:SetPoint(at[1] or AT[1], UIParent, at[4] or at[1] or AT[4], tonumber(at[2]) or AT[2], tonumber(at[3]) or AT[3])
    frame:SetSize(Width(), HIGH)
end

local function Build()
    if frame then return end
    frame = CreateFrame("Frame", "PocketTweaksCastList", UIParent)
    frame:SetFrameStrata("MEDIUM")
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(f) if moving then f:StartMoving() end end)
    frame:SetScript("OnDragStop", function(f)
        f:StopMovingOrSizing()
        local point, _, rel, x, y = f:GetPoint(1)
        if point then M.db.at = { point, math.floor((tonumber(x) or 0) + 0.5), math.floor((tonumber(y) or 0) + 0.5), rel or point } end
    end)
    Place()
    frame:Hide()
end

local function NewRow()
    local r = CreateFrame("Frame", nil, frame)
    r:SetHeight(HIGH)
    r.edge = r:CreateTexture(nil, "BACKGROUND")
    r.edge:SetColorTexture(0, 0, 0, 1)
    r.edge:SetAllPoints()
    r.mark = r:CreateTexture(nil, "ARTWORK")
    r.mark:SetSize(21, 21)
    r.mark:SetPoint("RIGHT", r, "LEFT", -3, 0)
    r.mark:SetTexture(MARKS)
    r.mark:Hide()
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(HIGH - 2, HIGH - 2)
    r.icon:SetPoint("TOPLEFT", 1, -1)
    if r.icon.SetTexCoord then r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
    r.bar = CreateFrame("StatusBar", nil, r)
    r.bar:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 1, 0)
    r.bar:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", -1, 1)
    r.back = r.bar:CreateTexture(nil, "BACKGROUND")
    r.back:SetColorTexture(0.06, 0.06, 0.07, 0.92)
    r.back:SetAllPoints()
    r.fill = r.bar:CreateTexture(nil, "ARTWORK")
    r.fill:SetColorTexture(1, 1, 1, 1)
    r.bar:SetStatusBarTexture(r.fill)
    r.bar:SetMinMaxValues(0, 1)
    -- The name and YOU stand in the same place, each in a frame of its own: the game shows one or the other by an
    -- answer an addon cannot read, and it does that for frames (SetAlphaFromBoolean).
    r.nameBox = CreateFrame("Frame", nil, r.bar)
    r.nameBox:SetAllPoints(r.bar)
    r.youBox = CreateFrame("Frame", nil, r.bar)
    r.youBox:SetAllPoints(r.bar)
    r.youBox:SetAlpha(0)
    r.at = r.nameBox:CreateFontString(nil, "OVERLAY")        -- who the cast is at, on the right
    r.at:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
    r.at:SetPoint("RIGHT", r.bar, "RIGHT", -4, 0)
    r.at:SetWidth(96)
    r.at:SetJustifyH("RIGHT")
    r.at:SetWordWrap(false)
    r.at:SetTextColor(1, 0.86, 0.45)
    r.you = r.youBox:CreateFontString(nil, "OVERLAY")        -- YOU, in place of the name, for a cast at you
    r.you:SetFont(STANDARD_TEXT_FONT, 14, "OUTLINE")
    r.you:SetPoint("RIGHT", r.bar, "RIGHT", -6, 0)
    r.you:SetTextColor(1, 0.2, 0.15)
    r.you:SetText("YOU")
    r.mine = r.youBox:CreateTexture(nil, "OVERLAY")          -- and a red edge down the bar's right side
    r.mine:SetColorTexture(1, 0.2, 0.15, 1)
    r.mine:SetPoint("TOPRIGHT", r.bar, "TOPRIGHT", 0, 0)
    r.mine:SetPoint("BOTTOMRIGHT", r.bar, "BOTTOMRIGHT", 0, 0)
    r.mine:SetWidth(3)
    r.spell = r.bar:CreateFontString(nil, "OVERLAY")
    r.spell:SetFont(STANDARD_TEXT_FONT, 13, "OUTLINE")
    r.spell:SetPoint("LEFT", 4, 0)
    r.spell:SetPoint("RIGHT", r.at, "LEFT", -4, 0)
    r.spell:SetJustifyH("LEFT")
    r.spell:SetWordWrap(false)
    return r
end

-- Stacks the bars, oldest at the top, and shows the list only while it has one.
local function Layout()
    if not frame then return end
    for i, unit in ipairs(order) do
        local r = rows[unit]
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -(i - 1) * (HIGH + GAP))
        r:SetHeight(HIGH)
        r:SetPoint("RIGHT", frame, "RIGHT", 0, 0)
        r:Show()
    end
    frame:SetShown(#order > 0 or moving)
end

local function Drop(unit)
    local r = rows[unit]
    if not r then return end
    rows[unit] = nil
    r.token = nil
    r:Hide()
    pool[#pool + 1] = r
    for i, u in ipairs(order) do
        if u == unit then table.remove(order, i) break end
    end
    Layout()
end

-- What a unit is casting, as the game gives it: is it a channel, then the cast's own values. Nothing: not casting.
-- The count of values is plain even where the values are not, so it is what says whether there is a cast.
local function Count(...) return select("#", ...), ... end
local function Cast(unit)
    local n, ok, name, _, icon, _, _, _, _, locked = Count(pcall(UnitCastingInfo, unit))
    if ok and n > 1 and not (ns.plain(name) and name == nil) then return false, name, icon, locked end
    local stuck
    n, ok, name, _, icon, _, _, _, stuck = Count(pcall(UnitChannelInfo, unit))
    if ok and n > 1 and not (ns.plain(name) and name == nil) then return true, name, icon, stuck end
    return nil
end

-- Who a bar's cast is at. `me` is whether it is you: true, false, or the game's own answer that an addon cannot
-- read but a font string can be shown by. `class` is the target's class, plain or not, or nil.
local NAME = { 1, 0.86, 0.45 }
local function Aim(r, me, class)
    local c
    if type(class) ~= "nil" and type(C_ClassColor) == "table" and type(C_ClassColor.GetClassColor) == "function" then
        local ok, colour = pcall(C_ClassColor.GetClassColor, class)
        if ok and type(colour) == "table" and type(colour.GetRGB) == "function" then c = colour end
    end
    if not (c and pcall(function() r.at:SetTextColor(c:GetRGB()) end)) then r.at:SetTextColor(NAME[1], NAME[2], NAME[3]) end
    r.aimed = c ~= nil
    if type(me) == "nil" or ns.plain(me) then
        local yes = me and true or false
        r.nameBox:SetAlpha(yes and 0 or 1)
        r.youBox:SetAlpha(yes and 1 or 0)
        r.isMe = yes
        return
    end
    r.isMe = nil                                             -- only the game knows
    local done = r.youBox.SetAlphaFromBoolean and pcall(function()
        r.youBox:SetAlphaFromBoolean(me, 1, 0)
        r.nameBox:SetAlphaFromBoolean(me, 0, 1)
    end)
    if not done then r.nameBox:SetAlpha(1); r.youBox:SetAlpha(0) end
end

-- The colour of a bar: by whether its cast can be interrupted, and whether your interrupt is ready.
local colours = {}
local function Mixin(c)
    if not colours[c] then colours[c] = CreateColor(c[1], c[2], c[3]) end
    return colours[c]
end
local function Tint(r)
    if r.done then r.fill:SetVertexColor(DONE[1], DONE[2], DONE[3]) return end
    local base = not hasKick and PLAINC or (GetTime() >= readyAt and READY or WAIT)
    local locked = r.locked
    if ns.plain(locked) then
        local c = locked and LOCKED or base
        r.fill:SetVertexColor(c[1], c[2], c[3])
        return
    end
    -- the game will not say in terms an addon can read, but will colour by it
    r.fill:SetVertexColor(base[1], base[2], base[3])
    if r.fill.SetVertexColorFromBoolean and type(CreateColor) == "function" then
        pcall(r.fill.SetVertexColorFromBoolean, r.fill, locked, Mixin(LOCKED), Mixin(base))
    end
end

local function Recolour()
    for _, r in pairs(rows) do Tint(r) end
end

-- Your interrupt went off: the bars turn orange-red until it is back.
local function Kicked(spell)
    if not ns.plain(spell) or not KICKS[spell] then return end
    local wait
    if type(GetSpellBaseCooldown) == "function" then
        local ok, ms = pcall(GetSpellBaseCooldown, spell)
        if ok and ns.plain(ms) and tonumber(ms) and ms > 0 then wait = ms / 1000 end
    end
    wait = wait or 24
    hasKick = true
    readyAt = GetTime() + wait
    Recolour()
    local at = readyAt
    C_Timer.After(wait + 0.05, function() if readyAt == at then Recolour() end end)
end

-- Whether this character, or its pet, knows one of the interrupts.
local function FindKick()
    hasKick = false
    for id in pairs(KICKS) do
        for _, pet in ipairs({ false, true }) do
            local ok, known = pcall(IsSpellKnown, id, pet)
            if ok and ns.plain(known) and known then hasKick = true return end
        end
    end
end

-- Hands the cast's own timer to the bar, so that the game moves it: up for a cast, down for a channel. Where
-- it will not, the bar stands full.
local function Run(r, unit, channel)
    r.bar:SetValue(1)
    local get = channel and UnitChannelDuration or UnitCastingDuration
    if type(get) ~= "function" or not r.bar.SetTimerDuration then return end
    local n, ok, duration = Count(pcall(get, unit))
    if not ok or n < 2 then return end
    local way = type(Enum) == "table" and type(Enum.StatusBarTimerDirection) == "table"
        and (channel and Enum.StatusBarTimerDirection.RemainingTime or Enum.StatusBarTimerDirection.ElapsedTime)
    local smooth = type(Enum) == "table" and type(Enum.StatusBarInterpolation) == "table" and Enum.StatusBarInterpolation.Immediate
    if not (way ~= nil and way ~= false and pcall(r.bar.SetTimerDuration, r.bar, duration, smooth or nil, way)) then
        pcall(r.bar.SetTimerDuration, r.bar, duration)
    end
end

local function Mark(r, unit)
    local ok, index = pcall(GetRaidTargetIndex, unit)
    if ok and ns.plain(index) and tonumber(index) and type(SetRaidTargetIconTexture) == "function" then
        SetRaidTargetIconTexture(r.mark, index)
        r.mark:Show()
    else
        r.mark:Hide()
    end
end

local function Begin(unit)
    local channel, name, icon, locked = Cast(unit)
    if channel == nil then return Drop(unit) end
    local ok, foe = pcall(UnitCanAttack, "player", unit)
    if ok and ns.plain(foe) and not foe then return end              -- a friend's cast is no business of this list
    local okFight, fighting = pcall(UnitAffectingCombat, unit)
    if okFight and ns.plain(fighting) and not fighting and not rows[unit] then return end      -- nor is a mob nobody has pulled
    local r = rows[unit]
    if not r then
        if #order >= Most() then return end
        Build()
        r = table.remove(pool) or NewRow()
        rows[unit] = r
        order[#order + 1] = unit
        state.shown = state.shown + 1
    end
    r.icon:SetTexture(icon)
    r.spell:SetText(name)
    r.done = nil
    r.locked = locked
    Mark(r, unit)
    r.at:SetText("")
    r.at:SetWidth(math.max(96, math.floor(Width() * 0.42)))
    local me, class
    if type(UnitSpellTargetName) == "function" then
        local n, okAt, whom = Count(pcall(UnitSpellTargetName, unit))
        if okAt and n > 1 then
            r.at:SetText(whom)
            if type(UnitSpellTargetClass) == "function" then
                local m, okClass, token = Count(pcall(UnitSpellTargetClass, unit))
                if okClass and m > 1 then class = token end
            end
            if type(PlayerIsSpellTarget) == "function" then
                local m, okMe, yes = Count(pcall(PlayerIsSpellTarget, unit))
                if okMe and m > 1 then me = yes end
            end
        end
    end
    Aim(r, me, class)
    Tint(r)
    Run(r, unit, channel)
    local mine = {}
    r.token = mine
    C_Timer.After(LONGEST, function() if r.token == mine and rows[unit] == r then Drop(unit) end end)
    Layout()
end

-- A cast event of one unit. An end is checked against what the unit is doing now: a mob may start its next cast
-- in the same moment, and a failed second spell does not end the first.
local function Event(unit, event)
    if not active then return end
    if STARTS[event] then
        Begin(unit)
    elseif ENDS[event] then
        local r = rows[unit]
        if Cast(unit) ~= nil then return Begin(unit) end
        if not r or r.done then return end                    -- a stopped cast is told more than once; the first is enough
        if event ~= "UNIT_SPELLCAST_INTERRUPTED" then return Drop(unit) end
        -- interrupted: pale blue, the word, a second, then gone
        r.done = true
        if r.bar.SetTimerDuration then pcall(r.bar.SetTimerDuration, r.bar, nil) end
        r.bar:SetValue(1)
        r.spell:SetText("Interrupted")
        r.at:SetText("")
        Aim(r, false, nil)
        Tint(r)
        local mine = {}
        r.token = mine
        C_Timer.After(1, function() if r.token == mine and rows[unit] == r then Drop(unit) end end)
    end
end

local function Listen(unit)
    if listeners[unit] then return end
    local l = table.remove(spare)
    if not l then
        l = CreateFrame("Frame")
        l:SetScript("OnEvent", function(self, event) Event(self.unit, event) end)
    end
    l.unit = unit
    listeners[unit] = l
    for event in pairs(STARTS) do l:RegisterUnitEvent(event, unit) end
    for event in pairs(ENDS) do l:RegisterUnitEvent(event, unit) end
    Begin(unit)                                   -- it may be mid-cast as its nameplate appears
end

local function Unlisten(unit)
    local l = listeners[unit]
    if not l then return end
    listeners[unit] = nil
    l:UnregisterAllEvents()
    spare[#spare + 1] = l
    Drop(unit)
end

local function Clear()
    for unit in pairs(listeners) do Unlisten(unit) end
    for i = #order, 1, -1 do Drop(order[i]) end
end

-- Whether the list is wanted where you stand: in a five-man dungeon, or anywhere if asked.
local function Wanted()
    if not M.on then return false end
    if M.db.everywhere then return true end
    local ok, inside, kind = pcall(IsInInstance)
    return ok and inside and kind == "party" or false
end

local function Switch()
    local want = Wanted()
    if want == active then return end
    active = want
    if want then
        FindKick()
        own:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "pet")
        plates:RegisterEvent("NAME_PLATE_UNIT_ADDED")
        plates:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
        for i = 1, 40 do                          -- the nameplates already in sight
            local unit = "nameplate" .. i
            local ok, there = pcall(UnitExists, unit)
            if ok and ns.plain(there) and there then Listen(unit) end
        end
    else
        own:UnregisterEvent("UNIT_SPELLCAST_SUCCEEDED")
        plates:UnregisterEvent("NAME_PLATE_UNIT_ADDED")
        plates:UnregisterEvent("NAME_PLATE_UNIT_REMOVED")
        Clear()
    end
end

function M:Init()
    plates = CreateFrame("Frame")
    plates:SetScript("OnEvent", function(_, event, unit)
        if not ns.plain(unit) or type(unit) ~= "string" then return end
        if event == "NAME_PLATE_UNIT_ADDED" then Listen(unit) else Unlisten(unit) end
    end)
    own = CreateFrame("Frame")
    own:SetScript("OnEvent", function(_, _, _, _, spell) Kicked(spell) end)
    zone = CreateFrame("Frame")
    zone:SetScript("OnEvent", Switch)
    self:Toggled()
end

function M:Toggled()
    if not zone then return end
    if M.on then
        zone:RegisterEvent("PLAYER_ENTERING_WORLD")
        zone:RegisterEvent("ZONE_CHANGED_NEW_AREA")
    else
        zone:UnregisterEvent("PLAYER_ENTERING_WORLD")
        zone:UnregisterEvent("ZONE_CHANGED_NEW_AREA")
        Unsample()
        moving = false
        if frame then frame:EnableMouse(false) end
    end
    Switch()
    if not M.on and frame then frame:Hide() end
end

function M:Status()
    if not M.on then return nil end
    local n = 0
    for _ in pairs(listeners) do n = n + 1 end
    if not active then return "idle, not in a five-man dungeon" end
    return ("watching %d nameplate%s, %d cast%s shown this session"):format(n, n == 1 and "" or "s", state.shown, state.shown == 1 and "" or "s")
end

-- Four made-up bars to see where the list sits: for six seconds, or for as long as it is being moved.
local SAMPLES = { "sample1", "sample2", "sample3", "sample4" }
local sampleRun = 0
Unsample = function()
    if not sampling then return end
    sampling = false
    for _, unit in ipairs(SAMPLES) do Drop(unit) end
end
local function Sample()
    Build()
    sampling = true
    local made = { { "sample1", "Shadow Bolt Volley", "", "You", false, true }, { "sample2", "Heal", "", "", false },
                   { "sample3", "Terrify", "", "The tank", true, false, "WARRIOR" }, { "sample4", "Frostbolt", "", "The healer", false, false, "PRIEST" } }
    for _, s in ipairs(made) do
        local unit = s[1]
        local r = rows[unit]
        if not r then
            r = table.remove(pool) or NewRow()
            rows[unit] = r
            order[#order + 1] = unit
        end
        r.icon:SetTexture(136243)
        r.spell:SetText(s[2])
        r.done = nil
        r.locked = s[5]
        r.mark:Hide()
        r.at:SetText(s[4])
        r.at:SetWidth(math.max(96, math.floor(Width() * 0.42)))
        Aim(r, s[6] or false, s[7])
        Tint(r)
        r.bar:SetValue(0.6)
    end
    Layout()
    sampleRun = sampleRun + 1
    local mine = sampleRun
    C_Timer.After(6, function()
        if mine ~= sampleRun or moving then return end       -- while it is being moved the bars stay, so the frame is never empty and clickable
        Unsample()
    end)
end

local function Move()
    moving = not moving
    Build()
    frame:EnableMouse(moving)
    if moving then Sample() else Unsample() end
    Layout()
end

function M:Command(rest)
    local word, more = (rest or ""):lower():match("^(%S*)%s*(.-)%s*$")
    local n = tonumber(more)
    if word == "test" then return Sample() end
    if word == "move" then
        Move()
        ns.say("castlist: " .. (moving and "drag the list where you want it, then /pt castlist move again to lock it." or "locked there."))
        return
    elseif word == "reset" then
        M.db.at = nil
        Place()
    elseif word == "everywhere" and (more == "on" or more == "off") then
        M.db.everywhere = more == "on" or nil
        Switch()
    elseif word == "rows" and n then
        if n >= 1 and n <= 10 then M.db.rows = math.floor(n) ~= MOST and math.floor(n) or nil else ns.say("castlist: between 1 and 10 bars.") end
    elseif word == "width" and n then
        if n >= 120 and n <= 400 then M.db.width = math.floor(n) ~= WIDE and math.floor(n) or nil; Place() else ns.say("castlist: a width between 120 and 400.") end
    end
    ns.say("castlist: " .. (M.on and "on, " .. M:Status() or "off") .. ". everywhere on or off, rows 5, width 268, test, move, reset")
end

M.name = "Enemy cast list"
M.desc = "In a five-man dungeon, a short stack of bars for the enemies in the fight that are casting: raid marker, the spell and its icon, who it is at (in class colour, or YOU in red when it is you), and the bar running. Green while your interrupt is ready, orange-red while it is on cooldown, grey if the cast cannot be stopped, pale blue as it is interrupted. Nothing runs outside a dungeon."
M.group = "combat"
M.options = {
    { type = "toggle", label = "Out in the world too", tip = "Off: five-man dungeons only.",
      get = function() return M.db.everywhere and true or false end, set = function(on) M.db.everywhere = on or nil; Switch() end },
    { type = "slider", label = "Bars at most", min = 1, max = 10, step = 1, get = Most, set = function(n) M.db.rows = n ~= MOST and n or nil end },
    { type = "slider", label = "Width", min = 120, max = 400, step = 10, get = Width, set = function(n) M.db.width = n ~= WIDE and n or nil; Place() end },
    { type = "button", label = "Show a sample", func = Sample },
    { type = "button", label = "Move it (click again to lock)", func = Move },
    { type = "button", label = "Back where it started", func = function() M.db.at = nil; Place() end },
}

M._test = { Kick = function() return hasKick, readyAt end, Rows = function() return rows end, Order = function() return order end, Listeners = function() return listeners end,
            Active = function() return active end, State = function() return state end, Frame = function() return frame end }
