-- The window: /pt
--
-- One narrow column. Under the search box and the two tiles, a heading for each group of tweaks: its name, a few
-- words on what is in it, and how many of it are switched on. A click on a heading opens or folds it, and what is
-- open is remembered. Each tweak is listed once, in its group, with a tick box to switch it on or off, and a click
-- on its name opens it in place: what it does, its state right now, and its settings. Beside the search box, "On"
-- shows only what is switched on. The whole column scrolls with the mouse wheel. With nothing switched on yet the
-- top of it says so, and offers three to start with.
--
-- What "On" lists is settled as it is pressed (and as the window opens) and stays put after that, so that a tweak
-- does not jump out from under the pointer as it is unticked.
--
-- A module describes its own controls and this file only draws them:
-- An entry with hide = function() ... end is left out while that returns true.
--     M.name = "Short name"     M.desc = "A sentence or two."     M.class = "MAGE" (a class it is for, if only one)
--     M.options = {
--       { type = "toggle", label = "...", get = function() end, set = function(on) end },
--       { type = "slider", label = "...", min = 0, max = 4, step = 1, get = ..., set = function(n) end },
--       { type = "choice", label = "...", values = { "a", "b" }, get = ..., set = function(value) end },
--       { type = "picks", values = { { key = "a", text = "A" }, { key = "b", text = "B", small = true } }, get = ..., set = function(key) end },
--       { type = "number", label = "...", get = ..., set = function(n) end },
--       { type = "text", label = "...", get = ..., set = function(text) end, rebuild = true },   -- rebuild: draw the page again after; letters = 200 for more than 60
--       { type = "button", label = "...", func = function() end, confirm = true },   -- confirm: click twice
--       { type = "header", label = "..." },          -- a heading over the rows that follow
--       { type = "note", label = "..." },            -- a line or two of quiet text
--       -- one line of a list of items. Every part but the label is optional:
--       { type = "item", id = 13931, label = "...",
--         on = { get = ..., set = function(on) end },                  -- a tick box
--         amount = { min = 1, max = 200, get = ..., set = function(n) end,   -- a number, with - and + beside it
--                    own = function() return true end,     -- false: drawn grey, as a default nobody set
--                    reset = function() end,               -- a right-click on - or + goes back to that default
--                    words = function(n) return "all" end, -- what to show for a value (get may give nil)
--                    start = function() return 20 end },   -- where - and + begin when get gives nil
--         flag = { label = "all", get = ..., set = function(on) end, tip = "..." },   -- a small button that stays lit
--         remove = function() end },                                   -- an x, clicked twice
--       -- a box an item is dropped on, or clicked with an item on the cursor:
--       { type = "drop", label = "Drop an item here ...", func = function(itemID) end },
--     }
-- Any entry may carry tip = "..." for a tooltip. A module with no options
-- shows its description and state only. A module with M:BuildOptions() has it
-- called each time it is opened, to fill M.options for the character you are on.
--
-- A tweak with a window of its own has M.Open = function() end and M:Tile(), which gives its state in a word or two, the
-- colour for it and the tile's picture. TILES below says which get a tile at the top of the window and a line in the minimap button's menu.
--
-- Which group a tweak sits in is set in GROUPS below; one that is not named there may say M.group = "tools" itself
-- (or one of the four names from before 0.12, see WAS), and otherwise lands in a group called Other.
--
-- Everything is drawn from plain frames and flat textures, no Blizzard
-- templates, so a client update that drops a template cannot break it.
-- Built on first open; nothing runs while it is closed.

local ADDON, ns = ...

local W, H, PAD, ROW = 460, 664, 12, 30
local BAR, FOOT, LINE = 34, 26, 24               -- the title bar, the footer, one tweak's line in the column
local INSET = 30                                 -- how far a tweak's settings sit in from the left
local RW = W - INSET - PAD - 8                   -- a settings row: the column less the inset and room for the scroll bar
local TILE = 54                                  -- a tile: the way into a tweak that has a window of its own
local TOP = BAR + 8 + 24 + 8 + TILE + 8          -- where the column starts: under the title bar, the search box and the tiles
local VIEWH = H - TOP - FOOT                     -- the height of the column on screen
local ACC = { 0.498, 0.831, 1 }          -- the accent: a light blue
local FIRST = { "camera", "trade", "stacktip" }  -- offered while nothing is switched on
local TILES = { "trinkets", "consumables" }       -- the big ones, in this order
local LINK = "discord.gg/4pSBaJEktU"             -- where bugs and ideas go; shown in the footer, to be copied
local frame, selected, shownGroup
local rows, used, pools = {}, {}, {}
local rowOf, groups, groupOf = {}, {}, {}        -- [module] = its line; the groups in order; [module] = its group
local sections = {}                              -- [name] = a section and its groups
local scroll = { offset = 0, height = 0, view = 0 }
local lines = {}                                 -- everything laid in the column, top to bottom
local offered = {}                               -- [module] = true while it is one of the three offered on first open
local OPENED, FOLDED = 32, 44                    -- a group's heading: open, and folded with its few words under it
local SHEET = "Interface\\AddOns\\" .. ADDON .. "\\Media\\groups"
local remembered = false                         -- the groups left open last time have been read
local home, open, query = {}, {}, ""             -- [module] = true where "On" lists it; [group key] = it is open; what is searched for
local onlyOn, folded = false, {}                 -- "On" is pressed; [group key] = folded while it is
local fresh = false                              -- nothing was switched on as the window opened
local ui = { rows = rows, pools = pools, used = used, groups = groups, scroll = scroll, lines = lines, home = home, open = open }
ns.ui = ui

-- icon is a cell of Media\groups.tga, counted from 0 along its rows of four; it is white there, and tint colours it.
local GROUPS = {
    { key = "alerts", label = "Fight alerts", line = "Words on screen when something happens", icon = 0, tint = { 1, 0.7, 0.28 },
      mods = { "threatwarn", "lowhealth", "partydeath", "interrupted", "dispelsay", "combatsay" } },
    { key = "tools", label = "Fight tools", line = "Lists, buttons and bars you use", icon = 1, tint = { 1, 0.56, 0.56 },
      mods = { "trinkets", "castlist", "dispels", "askcd", "shieldcolour", "worldtext" } },
    { key = "pvp", label = "PvP", line = "Battlegrounds and enemy players", icon = 2, tint = { 0.84, 0.61, 1 },
      mods = { "pvpfocus", "release", "spirit" } },
    { key = "gear", label = "Gear and supplies", line = "What you wear and carry", icon = 3, tint = { 0.5, 0.83, 1 },
      mods = { "consumables", "restock", "ammo", "durability", "sheet" } },
    { key = "loot", label = "Loot and crafting", line = "Crates, cooldowns, Reals, stacks", icon = 4, tint = { 0.94, 0.78, 0.31 },
      mods = { "crates", "craftcd", "real", "stacktip" } },
    { key = "chat", label = "World and chat", line = "Out in the open, and the Trade channel", icon = 5, tint = { 0.5, 0.86, 0.6 },
      mods = { "leyline", "trade", "guildnames" } },
    { key = "screen", label = "Screen and sound", line = "Camera, minimap, graphics, audio", icon = 6, tint = { 0.72, 0.75, 0.82 },
      mods = { "camera", "minidock", "graphics", "sound" } },
}
local WAS = { combat = "tools", consumables = "gear", world = "chat", account = "screen" }      -- the groups before 0.12, which a tweak may still name
ui.GROUPS = GROUPS        -- an addon that adds tweaks may add their keys to a group's list, or a group of its own
-- An addon with many tweaks may keep its groups together in a section, which has a heading of its own and comes after
-- everything else: ui.SECTIONS.name = { label =, line =, tint = }, and section = "name" on each of its groups.
local SECTIONS = {}
ui.SECTIONS = SECTIONS

-- Sorts the tweaks that are loaded into their groups. An empty group is left out.
local function Sort()
    wipe(groups)
    wipe(groupOf)
    local placed = {}
    for _, g in ipairs(GROUPS) do
        local one = { key = g.key, label = g.label, line = g.line, icon = g.icon, tint = g.tint, list = {},
            section = SECTIONS[g.section or ""] and g.section or nil }
        for _, key in ipairs(g.mods) do
            local m = ns.mods[key]
            if m and not placed[m] then
                one.list[#one.list + 1] = m
                placed[m] = true
            end
        end
        groups[#groups + 1] = one
    end
    local other
    for _, m in ipairs(ns.order) do
        if not placed[m] then
            local home
            for _, g in ipairs(groups) do
                if g.key == m.group then home = g end
            end
            for _, g in ipairs(groups) do
                if not home and g.key == WAS[m.group or ""] then home = g end
            end
            if not home then
                if not other then
                    other = { key = "other", label = "Other", line = "Everything else", icon = 11, list = {} }
                    groups[#groups + 1] = other
                end
                home = other
            end
            home.list[#home.list + 1] = m
        end
    end
    for i = #groups, 1, -1 do
        if #groups[i].list == 0 then table.remove(groups, i) end
    end
    wipe(sections)
    local inOrder = {}
    for _, g in ipairs(groups) do                 -- the groups in no section first, then each section's together
        if not g.section then inOrder[#inOrder + 1] = g end
    end
    for _, g in ipairs(groups) do
        local name = g.section
        if name and not sections[name] then
            local c = SECTIONS[name]
            sections[name] = { key = "section:" .. name, label = c.label or name, line = c.line, tint = c.tint, groups = {} }
            for _, one in ipairs(groups) do
                if one.section == name then
                    inOrder[#inOrder + 1] = one
                    table.insert(sections[name].groups, one)
                end
            end
        end
    end
    for i, g in ipairs(inOrder) do groups[i] = g end
    for _, g in ipairs(groups) do
        for _, m in ipairs(g.list) do groupOf[m] = g end
    end
end

local function Saved()
    if not PocketTweaksDB then return nil end
    PocketTweaksDB.ui = PocketTweaksDB.ui or {}
    return PocketTweaksDB.ui
end

ui.Saved = Saved

local function Tex(parent, layer, r, g, b, a)
    local t = parent:CreateTexture(nil, layer or "BACKGROUND")
    t:SetColorTexture(r, g, b, a or 1)
    return t
end

-- One screen pixel, in the units a frame is measured in. At most interface scales that is not a whole number of
-- them, and a line drawn 1 unit thick then falls between pixels: some edges of a box come out thick, some not at all.
local function Pixel(f)
    local scale = f.GetEffectiveScale and tonumber((f:GetEffectiveScale())) or 1
    if PixelUtil and PixelUtil.GetNearestPixelSize and scale and scale > 0 then
        local ok, px = pcall(PixelUtil.GetNearestPixelSize, 1, scale, 1)
        if ok and tonumber(px) and px > 0 then return px end
    end
    return 1
end
ui.Pixel = Pixel

-- A thin line that keeps to that pixel: the game is told not to nudge it onto its own grid.
local function Hair(t)
    if t.SetSnapToPixelGrid then pcall(t.SetSnapToPixelGrid, t, false) end
    if t.SetTexelSnappingBias then pcall(t.SetTexelSnappingBias, t, 0) end
    return t
end

local function Border(f, r, g, b, a)
    local e, px = {}, Pixel(f)
    for i = 1, 4 do e[i] = Hair(Tex(f, "BORDER", r or 0, g or 0, b or 0, a or 1)) end
    e[1]:SetPoint("TOPLEFT"); e[1]:SetPoint("TOPRIGHT"); e[1]:SetHeight(px)
    e[2]:SetPoint("BOTTOMLEFT"); e[2]:SetPoint("BOTTOMRIGHT"); e[2]:SetHeight(px)
    e[3]:SetPoint("TOPLEFT"); e[3]:SetPoint("BOTTOMLEFT"); e[3]:SetWidth(px)
    e[4]:SetPoint("TOPRIGHT"); e[4]:SetPoint("BOTTOMRIGHT"); e[4]:SetWidth(px)
    f.edges = e
end

local function Text(parent, size, r, g, b)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFont(STANDARD_TEXT_FONT, size or 13, "")
    fs:SetTextColor(r or 1, g or 1, b or 1)
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    return fs
end

local function ShowTip(owner)
    if not owner.tip or not GameTooltip then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(owner.tip, 1, 1, 1, 1, true)
    if owner.typed then GameTooltip:AddLine("Type, then press Enter to apply.", 0.6, 0.6, 0.63) end
    GameTooltip:Show()
end
local function HideTip()
    if GameTooltip then GameTooltip:Hide() end
end

local function Button(parent, w, h)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    b.bg = Tex(b, "BACKGROUND", 0.16, 0.17, 0.2)
    b.bg:SetAllPoints()
    Border(b)
    b.label = Text(b, 12)
    b.label:SetPoint("CENTER")
    b:SetScript("OnEnter", function(self)
        if not self.lit then self.bg:SetColorTexture(0.24, 0.26, 0.31) end
        ShowTip(self)
    end)
    b:SetScript("OnLeave", function(self)
        if not self.lit then self.bg:SetColorTexture(0.16, 0.17, 0.2) end
        HideTip()
    end)
    return b
end
-- a button drawn as the chosen one of a set
local function Lit(b, on)
    b.lit = on or nil
    if on then
        b.bg:SetColorTexture(ACC[1] * 0.55, ACC[2] * 0.55, ACC[3] * 0.55)
    else
        b.bg:SetColorTexture(0.16, 0.17, 0.2)
    end
end

local function Box(parent)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(16, 16)
    b.bg = Tex(b, "BACKGROUND", 0.07, 0.07, 0.09)
    b.bg:SetAllPoints()
    Border(b, 0.35, 0.37, 0.42)
    b.fill = Tex(b, "ARTWORK", ACC[1], ACC[2], ACC[3])
    b.fill:SetPoint("TOPLEFT", 3, -3)
    b.fill:SetPoint("BOTTOMRIGHT", -3, 3)
    return b
end

-- a box to type in, drawn like the rest
local function Edit(parent, w, letters)
    local e = CreateFrame("EditBox", nil, parent)
    e:SetSize(w, 22)
    e:SetAutoFocus(false)
    e:SetFont(STANDARD_TEXT_FONT, 12, "")
    e:SetTextInsets(6, 6, 0, 0)
    e:SetMaxLetters(letters or 12)
    e.bg = Tex(e, "BACKGROUND", 0.07, 0.07, 0.09)
    e.bg:SetAllPoints()
    Border(e, 0.35, 0.37, 0.42)
    return e
end

-------------------------------------------------------------------------------
-- Option rows. One pool per type; a row is rebuilt for whichever option it
-- is handed (row.opt) each time a module is selected.
-------------------------------------------------------------------------------
local function Snap(v, o)
    local step = o.step or 1
    v = math.floor(v / step + 0.5) * step
    v = math.floor(v * 1000 + 0.5) / 1000     -- 0.3, never 0.30000000000000004
    if v < o.min then v = o.min elseif v > o.max then v = o.max end
    return v
end
local function Shown(v, o)
    if o.fmt then return o.fmt:format(v) end
    return ((o.step or 1) < 1) and ("%.1f"):format(v) or ("%d"):format(v)
end

local make = {}

function make.toggle(parent)
    local row = CreateFrame("Button", nil, parent)
    row.box = Box(row)
    row.box:SetPoint("LEFT", 0, 0)
    row.box:EnableMouse(false)
    row.label = Text(row, 13)
    row.label:SetPoint("LEFT", row.box, "RIGHT", 8, 0)
    row:SetScript("OnClick", function(self)
        local o = self.opt
        local on = not (o.get() and true or false)
        o.set(on)
        self.box.fill:SetShown(o.get() and true or false)
    end)
    row:SetScript("OnEnter", ShowTip)
    row:SetScript("OnLeave", HideTip)
    function row:Fill(o)
        self.label:SetText(o.label)
        self.box.fill:SetShown(o.get() and true or false)
    end
    return row
end

function make.slider(parent)
    local row = CreateFrame("Frame", nil, parent)
    row.label = Text(row, 13)
    row.label:SetPoint("LEFT", 0, 0)
    row.label:SetWidth(RW - 190)
    row.value = Text(row, 13, ACC[1], ACC[2], ACC[3])
    row.value:SetPoint("RIGHT", 0, 0)
    row.value:SetWidth(44)
    row.value:SetJustifyH("RIGHT")
    local s = CreateFrame("Slider", nil, row)
    row.slider = s
    s:SetOrientation("HORIZONTAL")
    s:SetSize(120, 16)
    s:SetPoint("RIGHT", row.value, "LEFT", -8, 0)
    s.track = Tex(s, "BACKGROUND", 1, 1, 1, 0.16)          -- light enough to see against the panel
    s.track:SetPoint("LEFT"); s.track:SetPoint("RIGHT"); s.track:SetHeight(4)
    local thumb = s:CreateTexture(nil, "OVERLAY")
    thumb:SetColorTexture(ACC[1], ACC[2], ACC[3])
    thumb:SetSize(8, 16)
    s:SetThumbTexture(thumb)
    s:SetObeyStepOnDrag(true)
    s:SetScript("OnValueChanged", function(self, v)
        if row.lock or type(v) ~= "number" then return end
        local o = row.opt
        v = Snap(v, o)
        row.value:SetText(Shown(v, o))
        if v ~= row.last then
            row.last = v
            o.set(v)
        end
    end)
    s:SetScript("OnEnter", function() ShowTip(row) end)
    s:SetScript("OnLeave", HideTip)
    row:EnableMouse(true)
    row:SetScript("OnEnter", ShowTip)
    row:SetScript("OnLeave", HideTip)
    function row:Fill(o)
        local v = Snap(tonumber(o.get()) or o.min, o)
        self.lock = true
        s:SetMinMaxValues(o.min, o.max)
        s:SetValueStep(o.step or 1)
        s:SetValue(v)
        self.lock = nil
        self.last = v
        self.label:SetText(o.label)
        self.value:SetText(Shown(v, o))
    end
    return row
end

function make.choice(parent)
    local row = CreateFrame("Frame", nil, parent)
    row.label = Text(row, 13)
    row.label:SetPoint("LEFT", 0, 0)
    row.buttons = {}
    row:EnableMouse(true)
    row:SetScript("OnEnter", ShowTip)
    row:SetScript("OnLeave", HideTip)
    function row:Mark()
        local now = self.opt.get()
        for _, b in ipairs(self.buttons) do Lit(b, b:IsShown() and b.value == now) end
    end
    function row:Fill(o)
        self.label:SetText(o.label)
        local n = #o.values
        local w = math.min(70, math.floor((RW - 110 - (n - 1) * 4) / n))
        for i, value in ipairs(o.values) do
            local b = self.buttons[i]
            if not b then
                b = Button(self, w, 22)
                self.buttons[i] = b
                b:SetScript("OnClick", function(btn)
                    row.opt.set(btn.value)
                    row:Mark()
                end)
            end
            b:SetSize(w, 22)
            b:ClearAllPoints()
            b:SetPoint("RIGHT", self, "RIGHT", -(n - i) * (w + 4), 0)
            b.value = value
            b.tip = o.tip
            b.label:SetText(tostring(value))
            b:Show()
        end
        for i = n + 1, #self.buttons do self.buttons[i]:Hide() end
        self:Mark()
    end
    return row
end

-- A row of buttons across the page, one of them lit: a set of presets. A value is { key =, text =, tip =, small = },
-- and a small one is narrower and dimmer than the rest: there, but not the first thing the eye lands on.
function make.picks(parent)
    local row = CreateFrame("Frame", nil, parent)
    row.buttons = {}
    function row:Mark()
        local now = self.opt.get()
        for _, b in ipairs(self.buttons) do Lit(b, b:IsShown() and b.value == now) end
    end
    function row:Fill(o)
        local n, weight = #o.values, 0
        for _, v in ipairs(o.values) do weight = weight + (v.small and 0.6 or 1) end
        local unit = (RW - (n - 1) * 4) / math.max(weight, 0.6)
        local x = 0
        for i, v in ipairs(o.values) do
            local b = self.buttons[i]
            if not b then
                b = Button(self, 10, 26)
                self.buttons[i] = b
                b:SetScript("OnClick", function(btn) row.opt.set(btn.value) row:Mark() end)
            end
            local w = math.floor(unit * (v.small and 0.6 or 1))
            b:SetSize(w, 26)
            b:ClearAllPoints()
            b:SetPoint("LEFT", self, "LEFT", x, 0)
            x = x + w + 4
            b.value, b.tip = v.key, v.tip
            b.label:SetText(tostring(v.text))
            if v.small then b.label:SetTextColor(0.62, 0.61, 0.66) else b.label:SetTextColor(1, 1, 1) end
            b:Show()
        end
        for i = n + 1, #self.buttons do self.buttons[i]:Hide() end
        self.h = 32
        self:Mark()
    end
    return row
end

function make.number(parent)
    local row = CreateFrame("Frame", nil, parent)
    row.label = Text(row, 13)
    row.label:SetPoint("LEFT", 0, 0)
    local e = Edit(row, 96)
    row.edit = e
    e:SetPoint("RIGHT", 0, 0)
    local function Reset() e:SetText(tostring(row.opt.get())) end
    e:SetScript("OnEnterPressed", function(self)
        local n = tonumber(self:GetText())
        if n then row.opt.set(n) end
        Reset()
        self:ClearFocus()
    end)
    e:SetScript("OnEscapePressed", function(self) Reset(); self:ClearFocus() end)
    e:SetScript("OnEnter", function() ShowTip(row) end)
    e:SetScript("OnLeave", HideTip)
    row.typed = true
    row.label:SetWidth(RW - 96 - 8)
    function row:Fill(o)
        self.label:SetText(o.label)
        Reset()
    end
    return row
end

-- a name or a phrase to type
function make.text(parent)
    local row = CreateFrame("Frame", nil, parent)
    row.label = Text(row, 13)
    row.label:SetPoint("LEFT", 0, 0)
    local e = Edit(row, 180, 60)
    row.edit = e
    e:SetPoint("RIGHT", 0, 0)
    local function Reset() e:SetText(tostring(row.opt.get() or "")) end
    function row:Apply(text)
        if type(text) == "string" then
            text = text:gsub("^%s+", ""):gsub("%s+$", "")
            local o = self.opt
            o.set(text)
            if o.rebuild and ui.Rebuild then ui.Rebuild() return end        -- a word added to a list: the page has a line more
        end
        Reset()
        if ui.Refresh then ui.Refresh() end
    end
    e:SetScript("OnEnterPressed", function(self)
        row:Apply(self:GetText())
        self:ClearFocus()
    end)
    e:SetScript("OnEscapePressed", function(self) Reset(); self:ClearFocus() end)
    e:SetScript("OnEnter", function() ShowTip(row) end)
    e:SetScript("OnLeave", HideTip)
    row:EnableMouse(true)
    row:SetScript("OnEnter", ShowTip)
    row:SetScript("OnLeave", HideTip)
    row.typed = true
    row.label:SetWidth(RW - 180 - 8)
    function row:Fill(o)
        self.label:SetText(o.label)
        e:SetMaxLetters(o.letters or 60)        -- a sentence may ask for more room than a name
        Reset()
    end
    return row
end

function make.button(parent)
    local row = CreateFrame("Frame", nil, parent)
    local b = Button(row, 270, 24)
    row.button = b
    b:SetPoint("LEFT", 0, 0)
    b:SetScript("OnClick", function(self)
        local o = row.opt
        if o.confirm and not self.armed then
            self.armed = true
            self.label:SetText("Click again to confirm")
            C_Timer.After(4, function()
                if self.armed then
                    self.armed = nil
                    if row.opt == o then self.label:SetText(o.label) end
                end
            end)
            return
        end
        self.armed = nil
        self.label:SetText(o.label)
        local ok, err = pcall(o.func)
        if not ok then ns.say("error: " .. tostring(err)) end
        if ui.Refresh then ui.Refresh() end
    end)
    function row:Fill(o)
        b.armed = nil
        b.tip = o.tip
        b.label:SetText(o.label)
    end
    return row
end

-- a heading over the rows that follow
function make.header(parent)
    local row = CreateFrame("Frame", nil, parent)
    row.label = Text(row, 12, ACC[1], ACC[2], ACC[3])
    row.label:SetPoint("BOTTOMLEFT", 0, 5)
    row.rule = Tex(row, "ARTWORK", 1, 1, 1, 0.08)
    row.rule:SetPoint("BOTTOMLEFT"); row.rule:SetPoint("BOTTOMRIGHT"); row.rule:SetHeight(1)
    function row:Fill(o)
        self.label:SetText(o.label)
    end
    return row
end

-- a line or two of quiet text
function make.note(parent)
    local row = CreateFrame("Frame", nil, parent)
    row.label = Text(row, 11, 0.6, 0.62, 0.66)
    row.label:SetPoint("TOPLEFT", 0, -3)
    row.label:SetWidth(RW)
    row.label:SetWordWrap(true)
    row.label:SetSpacing(2)
    function row:Fill(o)
        self.label:SetText(o.label)
        local h = tonumber((self.label:GetStringHeight())) or 14 * (o.lines or 1)
        self.h = math.max(20, math.floor(h + 10))
        self:SetHeight(self.h - 2)
    end
    return row
end

-- The game's own tooltip for an item row, with the row's tip under it.
local function ItemTip(row)
    local o = row.opt
    if not GameTooltip or not o then return end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    local done = false
    if o.id and GameTooltip.SetItemByID then done = pcall(GameTooltip.SetItemByID, GameTooltip, o.id) end
    if not done then
        if not o.tip then return end
        GameTooltip:SetText(o.tip, 1, 1, 1, 1, true)
    elseif o.tip then
        GameTooltip:AddLine(o.tip, 0.8, 0.8, 0.8, true)
    end
    GameTooltip:Show()
end

local STEP_TIP = "Click - or + for one more or less, Shift-click for ten, or type a number and press Enter."

-- One line of a list of items: a tick, the item, how many, and an x to take it off.
function make.item(parent)
    local row = CreateFrame("Frame", nil, parent)
    row:EnableMouse(true)
    row:SetScript("OnEnter", ItemTip)
    row:SetScript("OnLeave", HideTip)
    row.box = Box(row)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(18, 18)
    row.label = Text(row, 13)
    row.x = Button(row, 20, 20)
    row.x.label:SetText("x")
    row.x.armed = false
    row.plus = Button(row, 20, 20)
    row.plus.label:SetText("+")
    row.minus = Button(row, 20, 20)
    row.minus.label:SetText("-")
    row.edit = Edit(row, 44, 5)
    row.edit:SetTextInsets(2, 2, 0, 0)
    row.edit:SetJustifyH("CENTER")
    row.flag = Button(row, 40, 20)

    function row:Amount()
        local a = self.opt.amount
        if not a then return end
        local v = a.get()
        self.edit:SetText(a.words and a.words(v) or (type(v) == "number" and ("%d"):format(v) or tostring(v or "")))
        if a.own == nil or a.own() then
            self.edit:SetTextColor(1, 1, 1)
        else
            self.edit:SetTextColor(0.55, 0.57, 0.62)
        end
        if self.opt.flag then Lit(self.flag, self.opt.flag.get() and true or false) end
    end
    local function Changed()
        row:Amount()
        if ui.Refresh then ui.Refresh() end
    end
    local function Clamp(a, v)
        v = math.floor(v + 0.5)
        if v < (a.min or 1) then v = a.min or 1 elseif v > (a.max or 1000) then v = a.max or 1000 end
        return v
    end
    function row:Step(dir, button)
        local a = self.opt.amount
        if not a then return end
        if button == "RightButton" then
            if a.reset then a.reset() end
        else
            local v = tonumber(a.get())
            if v then
                v = v + dir * ((IsShiftKeyDown and IsShiftKeyDown()) and 10 or 1)
            else
                v = tonumber(a.start and a.start()) or a.min or 1
            end
            a.set(Clamp(a, v))
        end
        Changed()
    end
    for _, b in ipairs({ row.minus, row.plus }) do
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    end
    row.minus:SetScript("OnClick", function(_, button) row:Step(-1, button) end)
    row.plus:SetScript("OnClick", function(_, button) row:Step(1, button) end)
    function row:Typed(text)
        local a = self.opt.amount
        local n = a and tonumber(text)
        if n then a.set(Clamp(a, n)) end
        Changed()
    end
    row.edit:SetScript("OnEnterPressed", function(self)
        row:Typed(self:GetText())
        self:ClearFocus()
    end)
    row.edit:SetScript("OnEscapePressed", function(self) row:Amount(); self:ClearFocus() end)
    row.edit:SetScript("OnEnter", function(self) ShowTip(self) end)
    row.edit:SetScript("OnLeave", HideTip)
    row.box:SetScript("OnClick", function()
        local o = row.opt
        if not o.on then return end
        o.on.set(not (o.on.get() and true or false))
        row:Tick()
        if ui.Refresh then ui.Refresh() end
    end)
    row.box:SetScript("OnEnter", ShowTip)
    row.box:SetScript("OnLeave", HideTip)
    row.flag:SetScript("OnClick", function()
        local f = row.opt.flag
        if not f then return end
        f.set(not (f.get() and true or false))
        Changed()
    end)
    -- the x: once to arm it, again within four seconds to take the line off
    row.x:SetScript("OnClick", function(self)
        local o = row.opt
        if not o.remove then return end
        if not self.armed then
            self.armed = true
            self.label:SetText("?")
            self.bg:SetColorTexture(0.55, 0.16, 0.16)
            self.lit = true
            C_Timer.After(4, function()
                if self.armed and row.opt == o then row:Disarm() end
            end)
            return
        end
        row:Disarm()
        local ok, err = pcall(o.remove)
        if not ok then ns.say("error: " .. tostring(err)) end
        if ui.Rebuild then ui.Rebuild() end
    end)
    function row:Disarm()
        self.x.armed = false
        self.x.lit = nil
        self.x.label:SetText("x")
        self.x.bg:SetColorTexture(0.16, 0.17, 0.2)
    end
    function row:Tick()
        local o = self.opt
        local on = (not o.on) or (o.on.get() and true or false)
        self.box.fill:SetShown(on)
        if on then self.label:SetTextColor(1, 1, 1) else self.label:SetTextColor(0.5, 0.5, 0.53) end
    end
    function row:Fill(o)
        self:Disarm()
        -- from the right: the x, the number with its - and +, the flag
        local right = 0
        self.x:SetShown(o.remove and true or false)
        if o.remove then
            self.x:ClearAllPoints()
            self.x:SetPoint("RIGHT", self, "RIGHT", -right, 0)
            self.x.tip = "Take it off the list. Click twice."
            right = right + 20 + 10
        end
        local a = o.amount
        self.plus:SetShown(a and true or false)
        self.minus:SetShown(a and true or false)
        self.edit:SetShown(a and true or false)
        if a then
            local tip = (a.tip or STEP_TIP) .. (a.reset and " Right-click - or + to go back to the default." or "")
            self.plus:ClearAllPoints()
            self.plus:SetPoint("RIGHT", self, "RIGHT", -right, 0)
            self.edit:ClearAllPoints()
            self.edit:SetPoint("RIGHT", self, "RIGHT", -right - 22, 0)
            self.minus:ClearAllPoints()
            self.minus:SetPoint("RIGHT", self, "RIGHT", -right - 68, 0)
            self.plus.tip, self.minus.tip, self.edit.tip = tip, tip, tip
            right = right + 88 + 10
        end
        local f = o.flag
        self.flag:SetShown(f and true or false)
        if f then
            self.flag:ClearAllPoints()
            self.flag:SetPoint("RIGHT", self, "RIGHT", -right, 0)
            self.flag.label:SetText(f.label)
            self.flag.tip = f.tip
            right = right + 40 + 10
        end
        -- from the left: the tick, the icon, the name
        local left = 0
        self.box:SetShown(o.on and true or false)
        if o.on then
            self.box:ClearAllPoints()
            self.box:SetPoint("LEFT", self, "LEFT", 0, 0)
            self.box.tip = o.on.tip
            left = 16 + 8
        end
        local icon = o.id and C_Item and C_Item.GetItemIconByID and select(2, pcall(C_Item.GetItemIconByID, o.id))
        self.icon:SetShown(icon and true or false)
        if icon then
            self.icon:SetTexture(icon)
            self.icon:ClearAllPoints()
            self.icon:SetPoint("LEFT", self, "LEFT", left, 0)
            left = left + 18 + 6
        end
        self.label:ClearAllPoints()
        self.label:SetPoint("LEFT", self, "LEFT", left, 0)
        self.label:SetWidth(math.max(40, RW - left - right))
        self.label:SetText(o.label)
        self:Tick()
        self:Amount()
    end
    return row
end

-- A box an item is dropped on: pick the item up from the bags and click here, or drag it over.
function make.drop(parent)
    local row = CreateFrame("Frame", nil, parent)
    local b = Button(row, RW, 24)
    row.button = b
    b:SetPoint("LEFT", 0, 0)
    b.bg:SetColorTexture(0.1, 0.11, 0.13)
    function row:Take()
        local o = self.opt
        local kind, id
        if type(GetCursorInfo) == "function" then kind, id = GetCursorInfo() end
        if kind ~= "item" or type(id) ~= "number" then
            ns.say("pick an item up from your bags first, then click the box with it.")
            return false
        end
        if ClearCursor then ClearCursor() end
        local ok, err = pcall(o.func, id)
        if not ok then ns.say("error: " .. tostring(err)) end
        if ui.Rebuild then ui.Rebuild() end
        return ok
    end
    b:SetScript("OnClick", function() row:Take() end)
    b:SetScript("OnReceiveDrag", function() row:Take() end)
    b:SetScript("OnLeave", function(self)
        self.bg:SetColorTexture(0.1, 0.11, 0.13)
        HideTip()
    end)
    function row:Fill(o)
        b.tip = o.tip or "Pick the item up from your bags, then click here with it."
        b.label:SetText(o.label)
    end
    return row
end

local function Acquire(kind, parent)
    pools[kind] = pools[kind] or {}
    for _, row in ipairs(pools[kind]) do
        if not row.busy then row.busy = true return row end
    end
    local row = make[kind](parent)
    row:SetSize(RW, ROW - 4)
    row.busy = true
    table.insert(pools[kind], row)
    return row
end

-------------------------------------------------------------------------------
-- The column
-------------------------------------------------------------------------------
local body = {}
ui.body = body
ui.pane = body          -- the name it had when the settings were a pane of their own

local function State(m)
    local s = ns.StatusOf(m)
    if not m.on then return "Switched off" .. (s and (". " .. s:gsub("^%l", string.upper)) or ""), 0.6, 0.6, 0.63 end
    if m.err or (s and s:find("^error")) then return s, 1, 0.35, 0.35 end
    if s and s:find("^inactive") then return s, 1, 0.7, 0.3 end
    return s or "On", ACC[1], ACC[2], ACC[3]
end

local function Matches(m)
    if query == "" then return true end
    local hay = ((m.name or "") .. " " .. m.key .. " " .. (m.title or "") .. " " .. (m.desc or "")):lower()
    return hay:find(query, 1, true) ~= nil
end

-- How many tweaks are on.
local function Counts()
    local on = 0
    for _, m in ipairs(ns.order) do if m.on then on = on + 1 end end
    return on
end

-- The tweaks with a tile, in order: those of TILES that are loaded.
function ui.Big()
    local mods = {}
    for _, key in ipairs(TILES) do
        local m = ns.mods[key]
        if m and m.Open and m.Tile then mods[#mods + 1] = m end
    end
    return mods
end

-- Puts a tweak's state and picture on a tile, or on its line in the minimap button's menu: { mod, words, icon }.
local function FillTile(t)
    local ok, words, c, icon = pcall(t.mod.Tile, t.mod)
    if not ok then words, c, icon = "", nil, nil end
    if not t.mod.on then words, c = "Switched off", nil end
    c = c or { 0.66, 0.67, 0.71 }
    t.words:SetText(words or "")
    t.words:SetTextColor(c[1], c[2], c[3])
    t.icon:SetTexture(icon or 134400)
    t.icon:SetDesaturated(not t.mod.on)
end
ui.FillTile = FillTile

function ui.Refresh()
    if not frame or not frame:IsShown() then return end
    for _, r in ipairs(rows) do
        local m = r.mod
        r.box.fill:SetShown(m.on)
        if m.err then
            r.label:SetTextColor(1, 0.35, 0.35)
        elseif m.on or m == selected then
            r.label:SetTextColor(1, 1, 1)
        else
            r.label:SetTextColor(0.79, 0.78, 0.81)
        end
    end
    body.only.label:SetText("On " .. Counts())
    for _, t in ipairs(body.tiles) do
        FillTile(t)
        t.name:SetTextColor(t.mod.on and 1 or 0.79, t.mod.on and 1 or 0.78, t.mod.on and 1 or 0.81)
    end
    if body.mini then body.mini.box.fill:SetShown(ns.MinimapShown and ns.MinimapShown() or false) end
    for _, g in ipairs(groups) do
        local h = body.heads[g.key]
        if h then
            local n, all = 0, 0
            for _, m in ipairs(g.list) do
                if not offered[m] then all = all + 1; if m.on then n = n + 1 end end      -- the three offered at the top are not under it
            end
            h.count:SetText(n .. " of " .. all .. " on")
        end
    end
    for _, sec in pairs(sections) do
        local h = body.heads[sec.key]
        if h then
            local n, all = 0, 0
            for _, g in ipairs(sec.groups) do
                for _, m in ipairs(g.list) do all = all + 1; if m.on then n = n + 1 end end
            end
            h.count:SetText(n .. " of " .. all .. " on")
        end
    end
    if selected then
        local text, r, g, b = State(selected)
        body.status:SetText(text or "")
        body.status:SetTextColor(r, g, b)
    end
end

-- Moves the column to where the wheel has put it. A line wholly out of sight is hidden, so that nothing can be
-- clicked where it cannot be seen.
local function Place()
    local most = math.max(0, scroll.height - scroll.view)
    if scroll.offset > most then scroll.offset = most end
    if scroll.offset < 0 then scroll.offset = 0 end
    body.content:ClearAllPoints()
    body.content:SetPoint("TOPLEFT", body.view, "TOPLEFT", 0, scroll.offset)
    for _, f in ipairs(lines) do
        local top, bottom = f.y - scroll.offset, f.y + f.h - scroll.offset
        if ui.clips then
            f:SetShown(bottom > 0 and top < scroll.view)
        else
            f:SetShown(top >= 0 and bottom <= scroll.view + 4)       -- with no clipping, only what fits whole
        end
    end
    body.thumb:SetShown(most > 0)
    if most > 0 then
        local h = math.max(24, scroll.view * scroll.view / scroll.height)
        body.thumb:SetHeight(h)
        body.thumb:ClearAllPoints()
        body.thumb:SetPoint("TOPRIGHT", body.view, "TOPRIGHT", -2, -(scroll.view - h) * scroll.offset / most)
    end
end

function ui.ScrollBy(pixels)
    scroll.offset = scroll.offset + pixels
    Place()
end

-- The height a line of wrapped text takes: the game's word where it gives one, else a guess from its length.
local function Tall(fs, text, width, size)
    local h = tonumber((fs:GetStringHeight()))
    if h and h > 0 then return math.floor(h + 0.5) end
    local perLine = math.max(1, math.floor(width / (size * 0.5)))
    return math.ceil(#(text or "") / perLine) * (size + 4)
end

local Select

local function MakeRow(m)
    local r = CreateFrame("Button", nil, body.content)
    rows[#rows + 1] = r
    rowOf[m] = r
    r.mod = m
    r:SetSize(W - 2, LINE)
    r.hover = Tex(r, "BACKGROUND", 1, 1, 1, 0.05)
    r.hover:SetAllPoints()
    r.hover:Hide()
    r.box = Box(r)
    r.box:SetPoint("LEFT", PAD - 2, 0)
    r.box.tip = "Switch this tweak on or off. No reload needed."
    r.box:SetScript("OnClick", function()
        ns.SetModule(m, not m.on)
        ui.Refresh()
    end)
    r.box:SetScript("OnEnter", ShowTip)
    r.box:SetScript("OnLeave", HideTip)
    r.tag = Text(r, 11, 0.55, 0.54, 0.58)
    r.tag:SetPoint("RIGHT", -PAD - 6, 0)
    r.tag:SetJustifyH("RIGHT")
    r.tag:SetText(type(m.class) == "string" and m.class:lower() or "")
    r.label = Text(r, 13)
    r.label:SetPoint("LEFT", r.box, "RIGHT", 8, 0)
    r.label:SetWidth(W - PAD * 2 - 24 - 60)
    r.label:SetText(m.name or m.key)
    r:SetScript("OnClick", function()
        if selected == m then ui.Close() else Select(m) end
    end)
    -- under the mouse the row says what a click on its name opens
    r:SetScript("OnEnter", function(self)
        self.hover:Show()
        self.tag:SetText(selected == m and "close" or ((m.options or m.BuildOptions) and "settings" or "about"))
    end)
    r:SetScript("OnLeave", function(self)
        self.hover:Hide()
        self.tag:SetText(type(m.class) == "string" and m.class:lower() or "")
    end)
    r:Hide()
    return r
end

-- The tiles under the search box: a click opens the tweak's own window.
local function MakeTiles()
    body.tiles = {}
    local mods = ui.Big()
    local w = (W - PAD * 2 - 8 * (#mods - 1)) / math.max(1, #mods)
    for i, m in ipairs(mods) do
        local t = CreateFrame("Button", nil, frame)
        body.tiles[i] = t
        t.mod = m
        t:SetSize(w, TILE)
        t:SetPoint("TOPLEFT", PAD + (i - 1) * (w + 8), -(BAR + 8 + 24 + 8))
        t.bg = Tex(t, "BACKGROUND", 1, 1, 1, 0.05)
        t.bg:SetAllPoints()
        Border(t, 1, 1, 1, 0.12)
        t.lit = Tex(t, "BORDER", ACC[1], ACC[2], ACC[3], 0.14)
        t.lit:SetAllPoints()
        t.lit:Hide()
        t.icon = t:CreateTexture(nil, "ARTWORK")
        t.icon:SetSize(34, 34)
        t.icon:SetPoint("LEFT", 10, 0)
        t.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        t.name = Text(t, 14)
        t.name:SetPoint("TOPLEFT", t.icon, "TOPRIGHT", 10, -1)
        t.name:SetText(m.name or m.key)
        t.words = Text(t, 12)
        t.words:SetPoint("BOTTOMLEFT", t.icon, "BOTTOMRIGHT", 10, 1)
        t.words:SetWidth(w - 64)
        t.words:SetWordWrap(false)
        t:SetScript("OnClick", function() frame:Hide(); m.Open() end)
        t:SetScript("OnEnter", function(self) self.lit:Show() end)
        t:SetScript("OnLeave", function(self) self.lit:Hide() end)
    end
end

-- A small heading in the column, with a count at its right.
local function MakeHead(text)
    local h = CreateFrame("Frame", nil, body.content)
    h:SetSize(W - 2, 26)
    h.label = Text(h, 11, 0.55, 0.54, 0.58)
    h.label:SetPoint("BOTTOMLEFT", PAD, 5)
    h.label:SetText(text)
    h.count = Text(h, 11, 0.55, 0.54, 0.58)
    h.count:SetPoint("BOTTOMRIGHT", -PAD - 6, 5)
    h.count:SetJustifyH("RIGHT")
    h:Hide()
    return h
end

-- One picture of Media\groups.tga on a texture.
local function Cell(t, n)
    local x, y = (n % 4) / 4, math.floor(n / 4) / 4
    t:SetTexCoord(x, x + 0.25, y, y + 0.25)
end
local RIGHT, DOWN = 12, 13          -- the two arrows in it

local function IsOpen(g)
    if onlyOn then return not folded[g.key] end
    return open[g.key] and true or false
end

local function Holds(g, m)                       -- whether a group, or a section, has this tweak in it
    local at = groupOf[m]
    return at ~= nil and (at == g or (at.section ~= nil and sections[at.section] == g))
end

-- Opens the group a tweak is in, and the section that group is in.
local function Unfold(g)
    local sec = g.section and sections[g.section]
    for _, one in ipairs({ g, sec }) do
        if onlyOn then folded[one.key] = nil else open[one.key] = true end
    end
end

-- A click on a heading: opens or folds its group, keeps that for next time, and brings what it opened into sight.
local function Fold(g)
    local now = not IsOpen(g)
    if onlyOn then
        folded[g.key] = (not now) or nil          -- "On" starts with every group open, each time
    else
        open[g.key] = now or nil
        local s = Saved()
        if s then
            s.open = {}
            for key in pairs(open) do s.open[key] = true end
        end
    end
    if not now and selected and Holds(g, selected) and not offered[selected] then selected = nil end
    ui.Layout()
    local h = body.heads[g.key]
    if now and h and h.bottom and h.bottom > scroll.offset + scroll.view then
        scroll.offset = math.min(h.y, h.bottom - scroll.view)
        Place()
    end
end

-- A group's heading: its picture and name, a few words on what is in it while it is folded, how many are on, an arrow.
local function Heading(g)
    local h = body.heads[g.key]
    if h then return h end
    h = CreateFrame("Button", nil, body.content)
    body.heads[g.key] = h
    h:SetSize(W - 2, OPENED)
    h.bg = Tex(h, "BACKGROUND", 0.067, 0.067, 0.086)
    h.bg:SetAllPoints()
    h.rule = Tex(h, "BORDER", 1, 1, 1, 0.08)
    h.rule:SetPoint("TOPLEFT"); h.rule:SetPoint("TOPRIGHT"); h.rule:SetHeight(1)
    h.hover = Tex(h, "ARTWORK", 1, 1, 1, 0.05)
    h.hover:SetAllPoints()
    h.hover:Hide()
    local c = g.tint or { 0.72, 0.75, 0.82 }
    h.icon = h:CreateTexture(nil, "OVERLAY")
    h.icon:SetTexture(SHEET)
    h.icon:SetSize(18, 18)
    h.icon:SetPoint("LEFT", PAD - 2, 0)
    h.icon:SetVertexColor(c[1], c[2], c[3])
    Cell(h.icon, tonumber(g.icon) or 11)
    h.arrow = h:CreateTexture(nil, "OVERLAY")
    h.arrow:SetTexture(SHEET)
    h.arrow:SetSize(14, 14)
    h.arrow:SetPoint("RIGHT", -PAD - 2, 0)
    h.arrow:SetVertexColor(0.6, 0.6, 0.64)
    h.count = Text(h, 12, 0.6, 0.6, 0.64)
    h.count:SetPoint("RIGHT", h.arrow, "LEFT", -6, 0)
    h.count:SetJustifyH("RIGHT")
    h.label = Text(h, 14)
    h.label:SetText(g.label)
    h.inset = PAD + 24
    if g.groups then                             -- a section's: its colour behind it and down its edge, and no picture
        h.icon:Hide()
        h.inset = PAD
        h.bg:SetColorTexture(0.067 + c[1] * 0.09, 0.067 + c[2] * 0.09, 0.086 + c[3] * 0.09)
        h.edge = Tex(h, "ARTWORK", c[1], c[2], c[3])
        h.edge:SetPoint("TOPLEFT"); h.edge:SetPoint("BOTTOMLEFT"); h.edge:SetWidth(3)
        h.label:SetTextColor(c[1], c[2], c[3])
    end
    h.line = Text(h, 12, 0.6, 0.6, 0.64)
    h.line:SetPoint("TOPLEFT", h.inset, -23)
    h.line:SetWidth(W - PAD * 2 - 24 - 100)
    h.line:SetText(g.line or "")
    h:SetScript("OnClick", function() Fold(h.group) end)
    h:SetScript("OnEnter", function(self) self.hover:Show() end)
    h:SetScript("OnLeave", function(self) self.hover:Hide() end)
    h:Hide()
    return h
end

-- Draws a heading open or folded, and returns its height.
local function Dress(h, g, isOpen)
    h.group = g
    local words = not isOpen and type(g.line) == "string" and g.line ~= ""
    local tall = words and FOLDED or OPENED
    h:SetHeight(tall)
    h.label:ClearAllPoints()
    if words then h.label:SetPoint("TOPLEFT", h.inset, -6) else h.label:SetPoint("LEFT", h.inset, 0) end
    h.line:SetShown(words and true or false)
    Cell(h.arrow, isOpen and DOWN or RIGHT)
    return tall
end

-- Lays the column out afresh: the headings, the tweaks under the open ones, and the open tweak's settings under its
-- line. Called when a tweak is opened or shut, a heading is clicked, the search changes, or the window opens.
function ui.Layout()
    if not frame then return end
    for _, f in ipairs(lines) do f:Hide() end
    wipe(lines)
    for _, row in ipairs(used) do row.busy = nil; row:Hide() end
    wipe(used)
    local y = 0
    local function Put(f, h, x)
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", body.content, "TOPLEFT", x or 0, -y)
        f.y, f.h = y, h
        f:Show()
        lines[#lines + 1] = f
        y = y + h
    end
    local function Words(fs, text, size, gap)            -- a block of wrapped text at the settings' inset
        fs:SetText(text)
        Put(fs, Tall(fs, text, RW, size) + (gap or 6), INSET)
    end
    local function Detail(m)
        local from = y - LINE
        Words(body.desc, m.desc or m.title or "", 12, 8)
        local state = State(m)
        body.status:SetText(state or "")
        Put(body.status, math.min(32, Tall(body.status, state or "", RW, 12)) + 10, INSET)     -- two lines at most
        local opts = m.options
        if not opts or #opts == 0 then Put(body.none, 22, INSET) end
        for _, o in ipairs(opts or {}) do
            if make[o.type] and not (type(o.hide) == "function" and o.hide()) then
                local row = Acquire(o.type, body.content)
                row.opt = o
                row.tip = o.tip
                row.h = ROW             -- a note says otherwise as it is filled
                local ok, err = pcall(row.Fill, row, o)
                if ok then
                    used[#used + 1] = row
                    Put(row, row.h, INSET)
                else
                    row.busy = nil
                    row:Hide()
                    m.err = "options: " .. tostring(err)
                end
            end
        end
        body.key:SetText("In chat: /pt " .. m.key)
        Put(body.key, 24, INSET)
        -- the panel behind the open tweak, with the accent down its left edge
        body.panel:ClearAllPoints()
        body.panel:SetPoint("TOPLEFT", body.content, "TOPLEFT", 0, -from)
        body.panel:SetSize(W - 2, y - from)
        body.panel.y, body.panel.h = from, y - from
        body.Panel(true)
    end
    local function Tweak(m)
        Put(rowOf[m] or MakeRow(m), LINE)
        if m == selected then Detail(m) end
    end

    body.Panel(false)
    body.panel.y, body.panel.h = 0, 0
    Lit(body.all, not onlyOn)
    Lit(body.only, onlyOn)
    if query ~= "" then
        local n = 0
        Put(body.found, 26)
        for _, g in ipairs(groups) do
            for _, m in ipairs(g.list) do
                if Matches(m) then n = n + 1; Tweak(m) end
            end
        end
        body.found.count:SetText(tostring(n))
        if n == 0 then
            body.nothing:SetText("Nothing matches. Try a shorter word.")
            Put(body.nothing, 30, PAD)
        end
    else
        if fresh and not onlyOn then
            -- nothing switched on as the window opened: say so, and offer three to start with
            y = y + 14
            Put(body.empty, 30, PAD + 4)
            body.emptyWords:SetText("Every tweak starts switched off. Tick one and it works straight away, with no reload. Untick it and it is gone again.")
            Put(body.emptyWords, Tall(body.emptyWords, body.emptyWords:GetText() or "", W - PAD * 2 - 16, 13) + 10, PAD + 4)
            Put(body.first, 26)
            body.first.count:SetText("")
            for _, key in ipairs(FIRST) do
                local m = ns.mods[key]
                if m and offered[m] then Tweak(m) end
            end
            y = y + 8
        end
        local any, last, shut = false, nil, false            -- last: the section being laid out; shut: it is folded
        for _, g in ipairs(groups) do
            local list = {}
            for _, m in ipairs(g.list) do
                if onlyOn then
                    if home[m] or m.on then list[#list + 1] = m end
                elseif not offered[m] then
                    list[#list + 1] = m
                end
            end
            local sec = g.section and sections[g.section]
            if #list > 0 and sec and sec ~= last then
                any, last = true, sec
                shut = not IsOpen(sec)
                local h = Heading(sec)
                Put(h, Dress(h, sec, not shut))
                h.bottom = y
            end
            if #list > 0 and not (sec and shut) then
                any = true
                local h, isOpen = Heading(g), IsOpen(g)
                Put(h, Dress(h, g, isOpen))
                if isOpen then
                    y = y + 3
                    for _, m in ipairs(list) do Tweak(m) end
                    y = y + 6
                end
                h.bottom = y
                if sec then body.heads[sec.key].bottom = y end
            end
        end
        if not any then
            body.nothing:SetText("Nothing is switched on. All shows every tweak there is.")
            Put(body.nothing, 30, PAD)
        end
    end
    if query == "" and ns.MinimapButton then              -- last, the one setting that is the window's own
        Put(body.window, 34)
        Put(body.mini, LINE)
    end
    scroll.height = y + 8
    body.content:SetSize(W - 2, math.max(10, scroll.height))
    Place()
    ui.Refresh()
end

-- Settles what "On" lists: the tweaks that are on now.
local function Arrange()
    for _, m in ipairs(ns.order) do home[m] = m.on or nil end
end

-- As the window opens: also whether nothing is on yet, which brings out the three to start with.
local function Opened()
    Arrange()
    wipe(offered)
    fresh = Counts() == 0
    if fresh then
        for _, key in ipairs(FIRST) do
            local m = ns.mods[key]
            if m then offered[m] = true end
        end
    end
end

-- The two buttons beside the search box: every tweak, or only those that are on.
function ui.OnlyOn(on)
    onlyOn = on and true or false
    wipe(folded)
    Arrange()
    query = ""
    if body.search then body.search:SetText("") end
    if onlyOn and selected and not selected.on then selected = nil end
    scroll.offset = 0
    ui.Layout()
end

-- Opens a tweak in place: its line, and under it what it does, its state and its settings.
Select = function(m)
    if not m or not frame then return end
    local same = m == selected
    selected = m
    if onlyOn and not (home[m] or m.on) then onlyOn = false end      -- one that is off is not in the list of those that are on
    local g = groupOf[m]
    shownGroup = g or shownGroup
    if query ~= "" and not Matches(m) then
        query = ""
        if body.search then body.search:SetText("") end
    end
    if g and (onlyOn or not offered[m]) then Unfold(g) end
    local s = Saved()
    if s then
        s.last = m.key
        if g then
            s.group = g.key
            if type(s.lastIn) ~= "table" then s.lastIn = {} end
            s.lastIn[g.key] = m.key
        end
    end
    if m.BuildOptions then                      -- a tweak whose settings depend on the character draws them afresh
        local ok, err = pcall(m.BuildOptions, m)
        if not ok then m.err = "options: " .. tostring(err) end
    end
    ui.Layout()
    if not same then                            -- the same tweak drawn again (a line added or taken off) stays where it was
        local r = rowOf[m]
        local top, bottom = r.y, body.panel.y + body.panel.h
        if top < scroll.offset or bottom > scroll.offset + scroll.view then
            scroll.offset = math.max(0, top - LINE)       -- its line near the top, with the one above it still in sight
            Place()
        end
    end
end
ui.Select = Select
function ui.Selected() return selected end

-- Shuts the open tweak.
function ui.Close()
    selected = nil
    ui.Layout()
end

-- Draws the open tweak's settings again, where a click has changed what there is to show.
function ui.Rebuild()
    if frame and frame:IsShown() and selected then Select(selected) end
end

-- Opens a group by its key or its table, and the tweak last looked at in that group.
function ui.Group(g)
    if type(g) == "string" then
        for _, one in ipairs(groups) do
            if one.key == g then g = one end
        end
    end
    if type(g) ~= "table" then return end
    shownGroup = g
    Unfold(g)
    local s = Saved()
    if s then s.group = g.key end
    local last = s and type(s.lastIn) == "table" and ns.mods[s.lastIn[g.key] or ""]
    Select((last and groupOf[last] == g and last) or g.list[1])
end
function ui.GroupShown() return shownGroup end

-- Shows only the tweaks whose name or description holds these letters; nothing, or "", shows them all again.
function ui.Search(text)
    text = type(text) == "string" and text:lower():gsub("^%s+", ""):gsub("%s+$", "") or ""
    if text == query then return end
    query = text
    if selected and not Matches(selected) then selected = nil end
    scroll.offset = 0
    ui.Layout()
end
function ui.Query() return query end

-- The tweaks there are have changed (another addon has added its own): sorted again where the window is built.
function ui.Changed()
    if not frame then return end
    Sort()
    ui.Layout()
end

-------------------------------------------------------------------------------
-- The window
-------------------------------------------------------------------------------
local function Build()
    Sort()
    frame = CreateFrame("Frame", "PocketTweaksWindow", UIParent)
    ui.frame = frame
    frame:SetSize(W, H)
    frame:SetFrameStrata("DIALOG")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:SetMovable(true)
    local pos = PocketTweaksDB and PocketTweaksDB.ui
    if pos and pos.point and tonumber(pos.x) and tonumber(pos.y) then
        frame:SetPoint(pos.point, UIParent, pos.rel or pos.point, pos.x, pos.y)
    else
        frame:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    end
    Tex(frame, "BACKGROUND", 0.043, 0.043, 0.055, 0.97):SetAllPoints()
    Border(frame)
    if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, "PocketTweaksWindow") end   -- Escape closes it

    -- title bar, which is also the drag handle
    local bar = CreateFrame("Frame", nil, frame)
    bar:SetPoint("TOPLEFT"); bar:SetPoint("TOPRIGHT"); bar:SetHeight(BAR)
    local under = Tex(bar, "ARTWORK", 1, 1, 1, 0.1)
    under:SetPoint("BOTTOMLEFT"); under:SetPoint("BOTTOMRIGHT"); under:SetHeight(1)
    bar:EnableMouse(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", function() frame:StartMoving() end)
    bar:SetScript("OnDragStop", function()
        frame:StopMovingOrSizing()
        local point, _, rel, x, y = frame:GetPoint(1)
        local s = Saved()
        if s and point then
            s.point, s.rel, s.x, s.y = point, rel, x, y
        end
    end)
    local hat = bar:CreateTexture(nil, "ARTWORK")      -- the propeller hat beside the title
    hat:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\Media\\hat")
    hat:SetSize(26, 26)
    hat:SetPoint("LEFT", PAD - 6, 0)
    ui.hat = hat
    local title = Text(bar, 15)
    title:SetPoint("LEFT", PAD + 26, 0)
    title:SetText("Pocket Tweaks")
    local close = Button(bar, 22, 22)
    close:SetPoint("RIGHT", -6, 0)
    close.label:SetText("x")
    close:SetScript("OnClick", function() frame:Hide() end)

    -- the search box
    local search = Edit(frame, W - PAD * 2 - 8 - 44 - 60, 40)
    body.search = search
    search:SetPoint("TOPLEFT", PAD, -(BAR + 8))
    search:SetHeight(24)
    search.hint = Text(search, 12, 0.55, 0.54, 0.58)
    search.hint:SetPoint("LEFT", 8, 0)
    search.hint:SetText("Search tweaks")
    search:SetScript("OnTextChanged", function(self)
        local text = self:GetText() or ""
        self.hint:SetShown(text == "")
        ui.Search(text)
    end)
    search:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus(); ui.Search("") end)
    search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)

    -- beside it: every tweak, or only those that are on
    body.only = Button(frame, 60, 24)
    body.only:SetPoint("TOPRIGHT", -PAD, -(BAR + 8))
    body.only.tip = "Only the tweaks that are switched on."
    body.only:SetScript("OnClick", function() ui.OnlyOn(true) end)
    body.all = Button(frame, 44, 24)
    body.all:SetPoint("RIGHT", body.only, "LEFT", 0, 0)
    body.all.label:SetText("All")
    body.all.tip = "Every tweak, on or off."
    body.all:SetScript("OnClick", function() ui.OnlyOn(false) end)

    MakeTiles()

    -- the column: a window onto a strip of lines that the mouse wheel moves
    local view = CreateFrame("Frame", nil, frame)
    body.view = view
    view:SetPoint("TOPLEFT", 1, -TOP)
    view:SetSize(W - 2, VIEWH)
    scroll.view = VIEWH
    ui.clips = view.SetClipsChildren and pcall(view.SetClipsChildren, view, true) and true or false
    view:EnableMouseWheel(true)
    view:SetScript("OnMouseWheel", function(_, delta) ui.ScrollBy(-(tonumber(delta) or 0) * ROW * 2) end)
    body.content = CreateFrame("Frame", nil, view)
    body.content:SetSize(W - 2, 10)
    -- on a frame of its own over the column, or the headings would cover it
    local above = CreateFrame("Frame", nil, view)
    above:SetAllPoints()
    above:SetFrameLevel((tonumber((view:GetFrameLevel())) or 1) + 20)
    body.thumb = Tex(above, "OVERLAY", 1, 1, 1, 0.22)
    body.thumb:SetWidth(3)
    body.thumb:Hide()

    -- behind the open tweak: drawn on the strip itself, so that every line sits over it
    local panel = Tex(body.content, "BACKGROUND", 0.071, 0.071, 0.09)
    body.panel = panel
    local edge = Tex(body.content, "BORDER", ACC[1], ACC[2], ACC[3])
    edge:SetPoint("TOPLEFT", panel); edge:SetPoint("BOTTOMLEFT", panel); edge:SetWidth(2)
    local above = Tex(body.content, "BORDER", 1, 1, 1, 0.08)
    above:SetPoint("TOPLEFT", panel); above:SetPoint("TOPRIGHT", panel); above:SetHeight(1)
    local below = Tex(body.content, "BORDER", 1, 1, 1, 0.08)
    below:SetPoint("BOTTOMLEFT", panel); below:SetPoint("BOTTOMRIGHT", panel); below:SetHeight(1)
    panel.parts = { panel, edge, above, below }
    function body.Panel(on) for _, t in ipairs(panel.parts) do t:SetShown(on) end end
    body.Panel(false)

    body.found = MakeHead("MATCHES")
    body.first = MakeHead("THREE THAT SUIT MOST CHARACTERS")
    body.heads = {}
    local function Line(size, r, g, b, width, wrap)
        local fs = Text(body.content, size, r, g, b)
        fs:SetWidth(width)
        if wrap then fs:SetWordWrap(true); fs:SetSpacing(2); fs:SetJustifyV("TOP") end
        fs:Hide()
        return fs
    end
    body.empty = Line(20, 1, 1, 1, W - PAD * 2 - 16)
    body.empty:SetText("Nothing in your pocket yet.")
    body.emptyWords = Line(13, 0.79, 0.78, 0.81, W - PAD * 2 - 16, true)
    body.nothing = Line(12, 0.6, 0.6, 0.63, W - PAD * 2)
    body.desc = Line(12, 0.79, 0.78, 0.81, RW, true)
    body.status = Line(12, 1, 1, 1, RW, true)
    body.status:SetMaxLines(2)
    body.none = Line(12, 0.55, 0.57, 0.62, RW)
    body.none:SetText("No settings. It is either on or off.")
    body.key = Line(11, 0.55, 0.54, 0.58, RW)

    for _, m in ipairs(ns.order) do MakeRow(m) end

    body.window = MakeHead("THIS WINDOW")
    local mini = CreateFrame("Button", nil, body.content)
    body.mini = mini
    mini:SetSize(W - 2, LINE)
    mini.box = Box(mini)
    mini.box:SetPoint("LEFT", PAD - 2, 0)
    mini.label = Text(mini, 13, 0.79, 0.78, 0.81)
    mini.label:SetPoint("LEFT", mini.box, "RIGHT", 8, 0)
    mini.label:SetText("Minimap button")
    mini.tip = "A small button on the minimap that opens this window. Drag it round the edge. /pt minimap does the same as this box."
    local function Flip()
        if ns.MinimapButton then ns.MinimapButton(not ns.MinimapShown()) end
        ui.Refresh()
    end
    mini:SetScript("OnClick", Flip)
    mini.box:SetScript("OnClick", Flip)
    mini:SetScript("OnEnter", ShowTip)
    mini:SetScript("OnLeave", HideTip)
    mini:Hide()

    -- the footer: whose it is, and where bugs and ideas go
    local foot = CreateFrame("Frame", nil, frame)
    foot:SetPoint("BOTTOMLEFT"); foot:SetPoint("BOTTOMRIGHT"); foot:SetHeight(FOOT)
    local over = Tex(foot, "ARTWORK", 1, 1, 1, 0.1)
    over:SetPoint("TOPLEFT"); over:SetPoint("TOPRIGHT"); over:SetHeight(1)
    local version = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version")
    local by = Text(foot, 11, 0.55, 0.54, 0.58)
    by:SetPoint("LEFT", PAD, 0)
    by:SetText("pocket tweaks" .. (type(version) == "string" and (" " .. version) or "") .. ", by spectroux")
    -- the link is a box to type in only so that it can be selected and copied; whatever is typed is put back
    local link = CreateFrame("EditBox", nil, foot)
    body.link = link
    link:SetSize(150, 18)
    link:SetPoint("RIGHT", -PAD, 0)
    link:SetAutoFocus(false)
    link:SetFont(STANDARD_TEXT_FONT, 11, "")
    link:SetTextColor(0.55, 0.54, 0.58)
    link:SetJustifyH("RIGHT")
    link:SetText(LINK)
    link.tip = "Bugs and ideas go here. Click, then Ctrl+C to copy."
    link:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    link:SetScript("OnTextChanged", function(self, byUser) if byUser then self:SetText(LINK); self:HighlightText() end end)
    link:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    link:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    link:SetScript("OnEnter", ShowTip)
    link:SetScript("OnLeave", HideTip)

    -- the state line can change under you (entering a dungeon, a proc): keep it current while open
    local acc = 0
    frame:SetScript("OnUpdate", function(_, dt)
        acc = acc + (dt or 0)
        if acc >= 1 then
            acc = 0
            ui.Refresh()
        end
    end)
    frame:Hide()
end

function ns.ToggleUI(show)
    if not frame then
        local ok, err = pcall(Build)
        if not ok then
            ns.say("the window could not be built: " .. tostring(err) .. ". /pt list still works.")
            frame = nil
            return
        end
    end
    if show == nil then show = not frame:IsShown() end
    if not show then frame:Hide() return end
    local was = frame:IsShown()
    frame:Show()
    frame:Raise()
    if not was then                           -- what "On" lists is settled as the window opens, from the top
        Opened()
        scroll.offset = 0
        if not remembered then                -- the first time since logging in: the groups left open last time
            remembered = true
            local s = Saved()
            if s and type(s.open) == "table" then
                for key, yes in pairs(s.open) do if yes then open[key] = true end end
            elseif not fresh and groups[1] then
                open[groups[1].key] = true
            end
        end
    end
    if onlyOn and selected and not selected.on then selected = nil end      -- unticked last time: no longer in the list "On" shows
    if selected then Select(selected) else ui.Layout() end
end

-- the addon compartment button on the minimap, where the client has one
function PocketTweaks_Open() ns.ToggleUI() end

-- an entry under Options > AddOns that opens the window
local reg = CreateFrame("Frame")
reg:RegisterEvent("PLAYER_LOGIN")
reg:SetScript("OnEvent", function()
    pcall(function()
        if not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then return end
        local p = CreateFrame("Frame")
        local t = Text(p, 13)
        t:SetPoint("TOPLEFT", 16, -16)
        t:SetText("Pocket Tweaks has its own window. /pt opens it too.")
        local b = Button(p, 220, 26)
        b:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -12)
        b.label:SetText("Open Pocket Tweaks")
        b:SetScript("OnClick", function() ns.ToggleUI(true) end)
        Settings.RegisterAddOnCategory(Settings.RegisterCanvasLayoutCategory(p, "Pocket Tweaks"))
    end)
end)
