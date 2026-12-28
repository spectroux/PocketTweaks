-- Minimap button dock: the buttons other add-ons put round the minimap, in tidy rows under it.
--
-- Every add-on's minimap button is taken off the map's edge and stood in a flat panel directly under the minimap,
-- as wide as the map, as many to a row as fit. The panel shows while the mouse is over the map or the panel, or
-- always if you like. Switched off, every button goes back where it was, as it was.
--
-- WHICH BUTTONS: the ones made with the usual button library (their names begin LibDBIcon10_), and any other named
-- button on the minimap at least 20 wide that is not one of the game's own. /pt minidock skip <name> leaves one on
-- the map, take <name> brings it back, list names them all.
--
-- WHAT IT CANNOT DO: a button the game protects cannot be moved in a fight, so one that appears mid-fight is docked
-- as the fight ends. While hidden the panel is really hidden, never see-through, so nothing unseen takes a click.
--
-- BESIDE ANOTHER ADD-ON THAT GROUPS MINIMAP BUTTONS: both would want the same buttons. This one takes them and
-- keeps them (it looks once a second, out of a fight). Hide the other add-on's own group button to keep the two
-- apart; /pt minidock says when one is loaded.
--
--     /pt minidock                    the state
--     /pt minidock always on | off    shown all the time, or only under the mouse
--     /pt minidock size 24            the buttons' size, 16 to 36
--     /pt minidock list | skip <name> | take <name>

local _, ns = ...
local M = ns.Module("minidock", "Minimap button dock: add-on buttons in rows under the minimap")

local GAP, PAD, BELOW = 2, 3, 4
local BACK = { 0.03, 0.03, 0.04, 0.8 }
local LINGER = 0.4                     -- seconds the panel stays after the mouse leaves
local FLAT = "Interface\\Buttons\\WHITE8X8"
-- The game's own things on the minimap, and what is no add-on's launcher.
local OWN = {
    MiniMapTracking = true, MiniMapTrackingFrame = true, MiniMapTrackingButton = true, MinimapZoomIn = true, MinimapZoomOut = true,
    MiniMapMailFrame = true, MiniMapWorldMapButton = true, GameTimeFrame = true, TimeManagerClockButton = true,
    MiniMapBattlefieldFrame = true, MiniMapLFGFrame = true, QueueStatusButton = true, QueueStatusMinimapButton = true,
    ExpansionLandingPageMinimapButton = true, AddonCompartmentFrame = true, MinimapBackdrop = true, MinimapToggleButton = true,
    MiniMapInstanceDifficulty = true, MiniMapVoiceChatFrame = true, MinimapZoneTextButton = true, GarrisonLandingPageMinimapButton = true,
}

local dock, zone, driver
local held, order = {}, {}             -- held[button] = what it was before; order = the buttons in the dock, by name
local ours = false                     -- true while this file itself moves, shows or hides a button
local dirty, away = true, 0
local parked = false          -- a protected button could not be moved in a fight: the layout waits for the fight to end
local hooked = {}

local function Size()
    local n = tonumber(M.db.size)
    return n and n >= 16 and n <= 36 and math.floor(n) or 24
end
local function Always() return M.db.always == true end
local function Skipped(name) return type(M.db.skip) == "table" and M.db.skip[name] == true end
local function Fighting() return InCombatLockdown() and true or false end

-- A button's name as a person would say it.
local function Label(name)
    return (name:gsub("^LibDBIcon10_", ""):gsub("^Lib_GPI_Minimap_", ""):gsub("_?MinimapButton$", ""))
end

local function Wanted(b, name)
    if Skipped(name) or Skipped(Label(name)) then return false end
    local st = held[b]
    if st and st.unwanted then return false end
    if type(b.db) == "table" and b.db.hide then return false end           -- the library's own "hide this button"
    return true
end

-- Every add-on button there is to dock: on the map, known to the button library, or already held.
local function Find()
    local found, seen = {}, {}
    local function Add(b)
        if type(b) ~= "table" or seen[b] or b == dock or b == zone then return end
        local okName, name = pcall(b.GetName, b)
        if not okName or type(name) ~= "string" or OWN[name] then return end
        local lib = name:find("^LibDBIcon10_") ~= nil
        if not lib then
            if not (b.IsObjectType and b:IsObjectType("Button")) or name:find("%d$") then return end
            local w = b.GetWidth and b:GetWidth() or 0
            if not held[b] and (type(w) ~= "number" or w < 20 or w > 48) then return end
        end
        seen[b] = true
        found[#found + 1] = { b = b, name = name }
    end
    if Minimap and Minimap.GetChildren then
        for _, c in ipairs({ Minimap:GetChildren() }) do Add(c) end
    end
    local stub = _G.LibStub
    local lib = stub and stub.GetLibrary and stub:GetLibrary("LibDBIcon-1.0", true)
    if type(lib) == "table" and type(lib.objects) == "table" then
        for _, b in pairs(lib.objects) do Add(b) end
    end
    local theirs = _G._EBS_CachedAddonButtons               -- another add-on's list of the same buttons, where it keeps one
    if type(theirs) == "table" then
        for _, b in ipairs(theirs) do Add(b) end
    end
    for b in pairs(held) do Add(b) end
    table.sort(found, function(x, y) return Label(x.name):lower() < Label(y.name):lower() end)
    return found
end

local function Locked(b) return Fighting() and b.IsProtected and b:IsProtected() and true or false end

-- What a button was, so that it can be put back.
local function Remember(b)
    local st = { parent = b:GetParent(), points = {}, w = b:GetWidth(), h = b:GetHeight(), scale = b:GetScale(),
                 strata = b:GetFrameStrata(), level = b:GetFrameLevel(), alpha = b:GetAlpha(), shown = b:IsShown() }
    for i = 1, (b.GetNumPoints and b:GetNumPoints() or 0) do st.points[i] = { b:GetPoint(i) } end
    return st
end

-- The library's buttons are a round border over a small icon: flat and square in the dock.
local function Flatten(b, st, on)
    if type(b.icon) ~= "table" or not b.icon.SetTexCoord then return end
    if on then
        if not st.flat then
            st.flat = { coords = { b.icon:GetTexCoord() }, points = {}, w = b.icon:GetWidth(), h = b.icon:GetHeight() }
            for i = 1, (b.icon.GetNumPoints and b.icon:GetNumPoints() or 0) do st.flat.points[i] = { b.icon:GetPoint(i) } end
            for _, key in ipairs({ "border", "background" }) do                -- one its own add-on hid stays hidden after
                st.flat[key] = type(b[key]) == "table" and b[key].IsShown and b[key]:IsShown() == false and "hidden" or nil
            end
        end
        for _, key in ipairs({ "border", "background" }) do
            if type(b[key]) == "table" and b[key].Hide then b[key]:Hide() end
        end
        b.icon:ClearAllPoints()
        b.icon:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1)
        b.icon:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 1)
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    elseif st.flat then
        for _, key in ipairs({ "border", "background" }) do
            if type(b[key]) == "table" and b[key].Show and st.flat[key] ~= "hidden" then b[key]:Show() end
        end
        b.icon:ClearAllPoints()
        for _, p in ipairs(st.flat.points) do b.icon:SetPoint(p[1], p[2], p[3], p[4], p[5]) end
        if st.flat.w and st.flat.h then b.icon:SetSize(st.flat.w, st.flat.h) end
        if #st.flat.coords >= 4 then b.icon:SetTexCoord(unpack(st.flat.coords)) end
        st.flat = nil
    end
end

local function Watch(b)
    if hooked[b] then return end
    hooked[b] = true
    -- an add-on that moves its button back to the map, or hides it for good, is seen here
    hooksecurefunc(b, "SetPoint", function() if not ours and held[b] then dirty = true end end)
    hooksecurefunc(b, "SetParent", function() if not ours and held[b] then dirty = true end end)
    hooksecurefunc(b, "Hide", function() if not ours and held[b] then held[b].unwanted = true; dirty = true end end)
    hooksecurefunc(b, "Show", function() if not ours and held[b] then held[b].unwanted = nil; held[b].shown = true; dirty = true end end)      -- shown since: given back shown
end

local function Release(b)
    local st = held[b]
    if not st or Locked(b) then return false end
    ours = true
    Flatten(b, st, false)
    b:SetParent(st.parent or Minimap)
    b:ClearAllPoints()
    for _, p in ipairs(st.points) do b:SetPoint(p[1], p[2], p[3], p[4], p[5]) end
    if st.w and st.h then b:SetSize(st.w, st.h) end
    if st.scale then b:SetScale(st.scale) end
    if st.strata then b:SetFrameStrata(st.strata) end
    if st.level then b:SetFrameLevel(st.level) end
    b:SetAlpha(st.alpha or 1)
    if st.drag and b.RegisterForDrag then b:RegisterForDrag("LeftButton") end
    b:SetShown(st.shown and not st.unwanted)
    ours = false
    held[b] = nil
    return true
end

local function Build()
    if dock then return end
    -- the place, always there and never taking the mouse: it says where the mouse must be for the panel to show
    zone = CreateFrame("Frame", "PocketTweaksMiniDockZone", UIParent)
    zone:EnableMouse(false)
    dock = CreateFrame("Frame", "PocketTweaksMiniDock", UIParent)
    dock:SetAllPoints(zone)
    dock:SetFrameStrata("MEDIUM")
    dock:EnableMouse(false)
    local back = dock:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(BACK[1], BACK[2], BACK[3], BACK[4])
    for _, side in ipairs({ { "TOPLEFT", "TOPRIGHT", "SetHeight" }, { "BOTTOMLEFT", "BOTTOMRIGHT", "SetHeight" },
                            { "TOPLEFT", "BOTTOMLEFT", "SetWidth" }, { "TOPRIGHT", "BOTTOMRIGHT", "SetWidth" } }) do
        local t = dock:CreateTexture(nil, "BORDER")
        t:SetColorTexture(0, 0, 0, 1)
        t:SetPoint(side[1])
        t:SetPoint(side[2])
        t[side[3]](t, 1)
    end
    dock:Hide()
end

-- The panel's own showing and hiding. With a protected button in it the game locks that in a fight: it stays as it is.
local function Reveal(show)
    if not dock or dock:IsShown() == show then return end
    if Fighting() and dock.IsProtected and dock:IsProtected() then return end
    dock:SetShown(show)
end

-- Takes, places and gives back. Out of a fight for anything the game protects.
local function Layout()
    if not (Minimap and Minimap.GetWidth) then return end
    Build()
    dirty, parked = false, false
    local size, width = Size(), Minimap:GetWidth() or 140
    if type(width) ~= "number" or width < 60 then width = 140 end
    local per = math.max(1, math.floor((width - 2 * PAD + GAP) / (size + GAP)))
    local found = Find()
    wipe(order)
    for _, f in ipairs(found) do
        local b = f.b
        if M.on and Wanted(b, f.name) then
            if not held[b] and not Locked(b) then
                local st = Remember(b)
                st.lib = f.name:find("^LibDBIcon10_") ~= nil
                -- one its own add-on keeps hidden stays out. Where another add-on has hidden them all, its note of
                -- which ones were wanted is used; the library's buttons say so themselves (Wanted).
                local theirs = _G._EBS_AddonVisible
                if type(theirs) == "table" and theirs[b] ~= nil then
                    st.unwanted = theirs[b] == false or nil
                elseif not st.lib and not st.shown then
                    st.unwanted = true
                end
                held[b] = st
                Watch(b)
            end
            if held[b] and not held[b].unwanted then order[#order + 1] = b end
        elseif held[b] and (not M.on or not held[b].unwanted) then      -- one its add-on hid stays noted, and untouched
            if not Release(b) then if Fighting() then parked = true else dirty = true end end
        end
    end
    local rows = math.max(1, math.ceil(#order / per))
    if not Fighting() or not (zone.IsProtected and zone:IsProtected()) then
        zone:ClearAllPoints()
        zone:SetPoint("TOPRIGHT", Minimap, "BOTTOMRIGHT", 0, -BELOW)
        zone:SetSize(width, 2 * PAD + rows * size + (rows - 1) * GAP)
    end
    for i, b in ipairs(order) do
        if Locked(b) then
            if Fighting() then parked = true else dirty = true end      -- placed as the fight ends
        else
            local st = held[b]
            local col, row = (i - 1) % per, math.floor((i - 1) / per)
            ours = true
            if b:GetParent() ~= dock then b:SetParent(dock) end
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", dock, "TOPLEFT", PAD + col * (size + GAP), -(PAD + row * (size + GAP)))
            b:SetSize(size, size)
            b:SetScale(1)
            b:SetFrameStrata("MEDIUM")
            b:SetFrameLevel((dock:GetFrameLevel() or 1) + 2)
            if st.lib and b.RegisterForDrag and not st.drag then st.drag = true; b:RegisterForDrag() end      -- dragging would pull it back to the map's edge
            Flatten(b, st, true)
            if not b:IsShown() then b:Show() end
            b:SetAlpha(1)               -- after the Show: another add-on's hook on it may have made it see-through
            ours = false
        end
    end
    if not M.on or #order == 0 then Reveal(false) end
end

local function Over()
    if Always() then return true end
    if zone and zone.IsMouseOver and zone:IsMouseOver() then return true end
    return Minimap and Minimap.IsMouseOver and Minimap:IsMouseOver() and true or false
end

local acc, slow = 0, 0
local function Tick(_, dt)
    acc, slow = acc + dt, slow + dt
    if acc < 0.1 then return end
    local step = acc
    acc = 0
    if slow >= 1 then
        slow = 0
        -- once a second: a new button, or one that something else has taken, hidden or made see-through
        if not dirty and not (parked and Fighting()) then
            local n = 0
            for _, f in ipairs(Find()) do
                if not held[f.b] then
                    if Wanted(f.b, f.name) then dirty = true end
                elseif Wanted(f.b, f.name) then
                    n = n + 1
                    if f.b:GetParent() ~= dock or f.b:GetAlpha() < 1 or not f.b:IsShown() then dirty = true end
                end
            end
            if n ~= #order then dirty = true end
        end
    end
    if dirty then Layout() end
    if not M.on and not dirty then driver:SetScript("OnUpdate", nil) return end      -- switched off and all given back
    if #order == 0 then return end
    if Over() then
        away = 0
        Reveal(true)
    else
        away = away + step
        if away >= LINGER then Reveal(false) end
    end
end

function M:Init()
    driver = CreateFrame("Frame")
    driver:RegisterEvent("PLAYER_REGEN_ENABLED")
    driver:RegisterEvent("PLAYER_ENTERING_WORLD")
    driver:SetScript("OnEvent", function()
        dirty = true
        if not M.on then
            if next(held) == nil then dirty = false return end       -- never been on: nothing is made or touched
            driver:SetScript("OnUpdate", Tick)                       -- buttons still held are given back now
        end
    end)
    M:Toggled()
end

function M:Toggled()
    if not driver then return end
    if M.on then
        dirty = true
        driver:SetScript("OnUpdate", Tick)
    else
        driver:SetScript("OnUpdate", nil)
        if next(held) == nil then dirty = false return end        -- never been on: nothing is made or touched
        Layout()                        -- gives every button back
        if dirty then driver:SetScript("OnUpdate", Tick) end      -- a protected one waits for the fight to end
    end
end

local function Other()
    local loaded = C_AddOns and C_AddOns.IsAddOnLoaded
    return loaded and loaded("EllesmereUIMinimap") and "EllesmereUI's minimap also groups buttons: hide its group button so the two keep apart" or nil
end

function M:Status()
    local other = Other()
    return ("%d buttons docked, %s"):format(#order, Always() and "always shown" or "shown under the mouse") .. (other and ("; " .. other) or "")
end

function M:Command(rest)
    local word, arg = (rest or ""):match("^(%S*)%s*(.-)%s*$")
    word = word:lower()
    if word == "always" and (arg == "on" or arg == "off") then
        M.db.always = arg == "on" or nil
        ns.say("minidock: " .. (Always() and "always shown." or "shown while the mouse is over the minimap or the dock."))
    elseif word == "size" and tonumber(arg) then
        M.db.size = math.max(16, math.min(36, math.floor(tonumber(arg))))
        dirty = true
        ns.say("minidock: buttons " .. Size() .. " wide.")
    elseif (word == "skip" or word == "take") and arg ~= "" then
        if type(M.db.skip) ~= "table" then M.db.skip = {} end
        M.db.skip[arg] = word == "skip" or nil
        dirty = true
        ns.say(("minidock: %s %s."):format(arg, word == "skip" and "stays on the minimap" or "goes in the dock"))
    elseif word == "list" then
        ns.say("minidock: the buttons it knows of:")
        for _, f in ipairs(Find()) do
            print(("  %s%s"):format(Label(f.name), held[f.b] and "" or (Wanted(f.b, f.name) and " (waiting)" or " (left alone)")))
        end
    else
        ns.say("minidock: " .. (M.on and "on" or "off") .. ", " .. M:Status() .. ". /pt minidock always on|off | size 24 | list | skip <name> | take <name>")
    end
end

M.name = "Minimap button dock"
M.group = "world"
M.desc = "Takes the buttons other add-ons put round the minimap and stands them in tidy rows in a flat panel directly under it, as wide as the map. The panel shows while the mouse is over the minimap or the panel, or always. Switched off, every button goes back where it was. A button the game protects waits for the end of a fight to move."
M.options = {
    { type = "toggle", label = "Always shown", tip = "Off, the dock shows while the mouse is over the minimap or the dock, and goes a moment after it leaves.",
      get = Always, set = function(on) M.db.always = on or nil end },
    { type = "slider", label = "Button size", min = 16, max = 36, step = 1,
      get = Size, set = function(v) M.db.size = v; dirty = true end },
}
M._test = { Layout = Layout, Tick = Tick, held = held, order = order, Find = Find, Dock = function() return dock end, Zone = function() return zone end }
