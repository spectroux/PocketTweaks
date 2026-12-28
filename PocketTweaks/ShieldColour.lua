-- Element shields: the shield on your health bar, in the colour of what it is made of or what it stops.
--
-- Frost for Ice Barrier, gold for Power Word: Shield, shadow for a voidwalker's Sacrifice, and the element for the
-- wards and the protection potions, drawn as soft stripes over the shield on your own health bar.
--
-- In a fight the game tells an add-on neither which buffs are on you nor what a shield has left. So each colour sits in a
-- slot of the game's own aura container, which shows it with the buff, and is pinned to the bar that draws the shield,
-- which gives it its length. Nothing is read in a fight.
--
-- A ward or a potion stops one kind of damage only:
--   beside another shield   it colours the far end, as long as the ward's full amount (from the spell's own words, or the
--                           buff itself when that can be read, out of a fight). What it has left isn't known, so this is
--                           an estimate. Alone, or with its amount unknown, it colours all of it.
--   over lost health        it isn't drawn: that part still looks lost, unless a shield that stops everything is there too.
-- Mana Shield is not in the game's total of shields, so there is nothing of it to colour.
--
-- WHERE IT DRAWS
--   EllesmereUI's player frame, where that is in use: over the shield EllesmereUI draws, on any of its profiles, while
--   the shield lies over the health bar (its usual setting) and the bar fills sideways.
--   The game's own player frame otherwise: this draws the shield itself there, from the game's total, over the end
--   of your health, and colours it.
-- Another add-on that colours the same shield goes first: while one says so (a frame named SpectrouxUIShields that
-- is shown), this stands aside, so nothing is drawn twice.
--
--     /pt shieldcolour              the state
--     /pt shieldcolour test         show each colour in turn, out of a fight
--     /pt shieldcolour fire         show one: frost, fire, shadow, holy, nature or arcane

local ADDON, ns = ...
local M = ns.Module("shieldcolour", "Element shields: the shield on your health bar in the colour of its element")
local plain = ns.plain

local TILE = "Interface\\AddOns\\" .. ADDON .. "\\Media\\shield_tile.tga"
local COLOUR = {
    frost = { 0.35, 0.80, 1.00 }, fire = { 1.00, 0.45, 0.10 }, shadow = { 0.65, 0.45, 1.00 },
    holy = { 0.90, 0.72, 0.26 }, nature = { 0.38, 0.76, 0.29 }, arcane = { 0.90, 0.51, 0.95 },
}
local ORDER = { "frost", "fire", "shadow", "holy", "nature", "arcane" }
local DARK, CLASS = 0.70, 0.50                    -- how much of a colour the light stripe keeps: on a dark bar, on a coloured one
local PLAIN = { 0.80, 0.82, 0.86 }                -- the shield this draws itself, before anything colours it
-- colour, the buffs' spell numbers, the class whose own it is, one: it stops one kind of damage only.
local KINDS = {
    { key = "barrier", colour = "frost", ids = { 11426, 13031, 13032, 13033 }, class = "MAGE" },
    { key = "sacrifice", colour = "shadow", ids = { 7812, 19438, 19440, 19441, 19442, 19443 }, class = "WARLOCK" },
    { key = "word", colour = "holy", ids = { 17, 592, 600, 3747, 6065, 6066, 10898, 10899, 10900, 10901 } },
    { key = "fireward", colour = "fire", ids = { 543, 8457, 8458, 10223, 10225 }, class = "MAGE", one = true },
    { key = "frostward", colour = "frost", ids = { 6143, 8461, 8462, 10177, 28609 }, class = "MAGE", one = true },
    { key = "shadowward", colour = "shadow", ids = { 6229, 11739, 11740, 28610 }, class = "WARLOCK", one = true },
    { key = "firepotion", colour = "fire", ids = { 7233, 17543 }, items = { 6049, 13457 }, one = true },
    { key = "frostpotion", colour = "frost", ids = { 7239, 17544 }, items = { 6050, 13456 }, one = true },
    { key = "naturepotion", colour = "nature", ids = { 7254, 17546 }, items = { 6052, 13458 }, one = true },
    { key = "shadowpotion", colour = "shadow", ids = { 7242, 17548 }, items = { 6048, 13459 }, one = true },
    { key = "arcanepotion", colour = "arcane", ids = { 17549 }, items = { 13461 }, one = true },
    { key = "holypotion", colour = "holy", ids = { 7245, 17545 }, items = { 6051, 13460 }, one = true },
}
local Z = { kinds = KINDS, drawn = {}, amount = {} }

local function Fighting() return InCombatLockdown and InCombatLockdown() and true or false end

-- The first plain answer of a call that may not be there, may fail, or may answer with what can't be read.
local function Ask(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, v = pcall(fn, ...)
    if ok and v ~= nil and plain(v) then return v end
end

-------------------------------------------------------------------------------
-- The bar the shield is drawn on
-------------------------------------------------------------------------------
-- EllesmereUI's settings for its player frame, on whichever profile is in use.
local function Settings()
    local db = _G.EllesmereUIDB
    local p = type(db) == "table" and type(db.profiles) == "table" and db.profiles[db.activeProfile]
    local uf = type(p) == "table" and type(p.addons) == "table" and p.addons.EllesmereUIUnitFrames
    if type(uf) == "table" and type(uf.player) == "table" then return uf.player end
end

-- EllesmereUI's player frame, its health bar and the two bars it draws the shield with, each with the frame that cuts it:
-- `over` lies on the health you have, `lost` on the health you lack.
local function TheirBars()
    local f = _G.EllesmereUIUnitFrames_Player
    local hp = type(f) == "table" and type(f.HealthPrediction) == "table" and f.HealthPrediction.damageAbsorb
    if type(hp) ~= "table" or type(hp._forward) ~= "table" or type(hp._curClip) ~= "table" or type(hp._missClip) ~= "table" or type(f.Health) ~= "table" then return nil end
    local s = Settings()
    if s and (s.healthVerticalFill or (s.absorbEdgeMode or "overlay") ~= "overlay") then return nil, "EllesmereUI's shield is not laid over the health bar on this profile" end
    return f, f.Health, { bar = hp, clip = hp._curClip }, { bar = hp._forward, clip = hp._missClip }
end

-- The game's own player frame's health bar, by the names it has had.
local function GameHealth()
    local p = _G.PlayerFrame
    if type(p) ~= "table" or Ask(p.IsShown, p) ~= true then return nil end
    local bar = type(p.healthbar) == "table" and p.healthbar or _G.PlayerFrameHealthBar
    if type(bar) ~= "table" then
        local c = type(p.PlayerFrameContent) == "table" and p.PlayerFrameContent.PlayerFrameContentMain
        local h = type(c) == "table" and type(c.HealthBarsContainer) == "table" and c.HealthBarsContainer.HealthBar
        bar = type(h) == "table" and h or nil
    end
    if type(bar) == "table" and type(bar.GetStatusBarTexture) == "function" and bar:GetStatusBarTexture() then return p, bar end
end

-- A shield of this add-on's own on the game's bar: a bar fed the game's total, laid over the end of your health.
local function Feed()
    local b = Z.own
    if not b then return end
    pcall(b.SetMinMaxValues, b, 0, UnitHealthMax("player"))           -- the game lets a bar take figures it hides from add-ons
    pcall(b.SetValue, b, UnitGetTotalAbsorbs("player"))
end

local function OwnBars()
    if type(UnitGetTotalAbsorbs) ~= "function" then return nil, "this client gives no shield total" end
    local frame, health = GameHealth()
    if not frame then return nil end
    if Z.ownOn ~= health then
        if Fighting() then return nil end
        local fill = health:GetStatusBarTexture()
        local clip = CreateFrame("Frame", nil, health)
        clip:SetAllPoints(health)
        clip:SetFrameLevel(health:GetFrameLevel() + 1)
        if clip.SetClipsChildren then clip:SetClipsChildren(true) end
        clip:EnableMouse(false)
        local b = CreateFrame("StatusBar", nil, clip)
        b:SetPoint("TOPRIGHT", fill, "TOPRIGHT")
        b:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT")
        b:SetWidth(math.max(1, Ask(health.GetWidth, health) or 120))
        b:SetStatusBarTexture(TILE)
        local t = b:GetStatusBarTexture()
        if t then
            if t.SetHorizTile then t:SetHorizTile(true) end
            if t.SetVertTile then t:SetVertTile(true) end
        end
        b:SetStatusBarColor(PLAIN[1] * DARK, PLAIN[2] * DARK, PLAIN[3] * DARK, 1)
        if b.SetReverseFill then b:SetReverseFill(true) end
        b:EnableMouse(false)
        if Z.ownClip then Z.ownClip:Hide() end
        Z.own, Z.ownClip, Z.ownOn = b, clip, health
        Feed()
    end
    Z.ownClip:Show()
    return frame, health, { bar = Z.own, clip = Z.ownClip }, nil
end

-- frame, health bar, the shield over your health, the shield over lost health (EllesmereUI's only); else nil and why.
local function Bars()
    local f, health, over, lost = TheirBars()
    if f then
        if Z.ownClip then Z.ownClip:Hide() end
        return f, health, over, lost, "EllesmereUI's player frame"
    end
    local why = health
    if _G.EllesmereUIUnitFrames_Player then return nil, why or "EllesmereUI's player frame has no shield bar" end
    local g, bar, mine = OwnBars()
    if g then return g, bar, mine, nil, "the game's own player frame" end
    return nil, bar or "no player frame to draw on"
end

-- Another add-on colouring the same shield goes first.
local function Theirs()
    local f = _G.SpectrouxUIShields
    return type(f) == "table" and Ask(f.IsShown, f) == true
end

local function Wanted() return M.on and not Theirs() end
function Z.Active() return Wanted() and Z.holder ~= nil and Z.where ~= nil end
ns.ElementShields = Z

-- The light stripe's colour on this bar, and that of the line at the shield's start.
local function Shades(name)
    local s, c = Settings(), COLOUR[name]
    local k = (Z.where ~= "EllesmereUI's player frame" or (s and s.darkTheme)) and DARK or CLASS
    return c[1] * k, c[2] * k, c[3] * k, 0.25 + 0.75 * c[1], 0.25 + 0.75 * c[2], 0.25 + 0.75 * c[3]
end

-- What lost health looks like on EllesmereUI's bar.
local function LostColour()
    local s, E = Settings(), _G.EllesmereUI
    if s and s.darkTheme and type(E) == "table" and type(E.GetDarkModeBg) == "function" then
        local ok, r, g, b = pcall(E.GetDarkModeBg)
        if ok and type(r) == "number" and type(g) == "number" and type(b) == "number" then return r, g, b end
    end
    local c = s and s.customBgColor
    if type(c) == "table" then return c.r or 0.07, c.g or 0.07, c.b or 0.07 end
    return 0.07, 0.07, 0.07
end

-------------------------------------------------------------------------------
-- How long a ward's part is
-------------------------------------------------------------------------------
local function Knows(id)
    return ns.Knows(id)
end

-- "Absorbs 920 Fire damage." of the highest rank you know. A potion's amount is rolled as it is drunk.
local function Worded(kind)
    if kind.items then return nil end
    for i = #kind.ids, 1, -1 do
        if Knows(kind.ids[i]) then
            local text = Ask(C_Spell and C_Spell.GetSpellDescription, kind.ids[i])
            return type(text) == "string" and tonumber((text:gsub(",", "")):match("[Aa]bsorbs (%d+)")) or nil
        end
    end
end

-- What the buff itself says, out of a fight. The larger of the two, so a ward never reads as less than it may be.
local function Learn()
    if Fighting() then return end
    Z.health = Ask(UnitHealthMax, "player") or Z.health
    local class = select(2, UnitClass("player"))
    for _, kind in ipairs(KINDS) do
        if kind.one and (not kind.class or kind.class == class) then      -- another class's ward is never on you
            local most = Worded(kind)
            for _, id in ipairs(kind.ids) do
                local aura = Ask(C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID, id)
                local points = type(aura) == "table" and aura.points
                local v = plain(points) and type(points) == "table" and points[1]
                if plain(v) and type(v) == "number" and v > (most or 0) then most = v end
            end
            Z.amount[kind.key] = most
        end
    end
end

-- The buff a potion gives, asked of the game, since this client may number it anew. True when there was a new one.
local function PotionBuffs()
    local get, new = C_Item and C_Item.GetItemSpell or GetItemSpell, false
    if type(get) ~= "function" then return false end
    for _, kind in ipairs(KINDS) do
        for _, item in ipairs(kind.items or {}) do
            local ok, _, id = pcall(get, item)
            if ok and plain(id) and type(id) == "number" and id > 0 then
                local have = false
                for _, known in ipairs(kind.ids) do have = have or known == id end
                if not have then kind.ids[#kind.ids + 1] = id new = true end
            end
        end
    end
    return new
end

local function Lengths()
    for _, d in ipairs(Z.drawn) do
        if d.part then
            local w = Ask(d.health.GetWidth, d.health)
            local amount = Z.amount[d.kind.key]
            local len = amount and w and Z.health and w > 0 and Z.health > 0 and math.max(1, amount / Z.health * w) or nil
            if d.len ~= (len or 0) then
                d.len = len or 0
                d.wash:ClearAllPoints()
                if len then
                    local far = d.reversed and "RIGHT" or "LEFT"       -- a shield over your health grows inwards from the bar's end
                    d.wash:SetPoint("TOP" .. far, d.fill, "TOP" .. far)
                    d.wash:SetPoint("BOTTOM" .. far, d.fill, "BOTTOM" .. far)
                    d.wash:SetWidth(len)
                else
                    d.wash:SetAllPoints(d.fill)
                end
            end
        end
    end
end

-------------------------------------------------------------------------------
-- Drawing
-------------------------------------------------------------------------------
-- A shield bar that is hidden keeps its length as it was, so what lies over it follows it. One hook a bar.
local follow = setmetatable({}, { __mode = "k" })
local function Follow(bar, clip)
    local list = follow[bar]
    if not list then
        list = setmetatable({}, { __mode = "k" })
        follow[bar] = list
        local function Sync()
            local on = Ask(bar.IsShown, bar) and true or false
            for c in pairs(list) do pcall(c.SetShown, c, on) end
        end
        for _, m in ipairs({ "Show", "Hide", "SetShown" }) do
            if type(bar[m]) == "function" then hooksecurefunc(bar, m, Sync) end
        end
    end
    list[clip] = true
    clip:SetShown(Ask(bar.IsShown, bar) and true or false)
end

local function Cut(parent, health, over, up)
    local c = CreateFrame("Frame", nil, parent)
    c:SetAllPoints(over)
    c:SetFrameStrata(health:GetFrameStrata())
    c:SetFrameLevel(health:GetFrameLevel() + 2 + (up or 0))
    if c.SetClipsChildren then c:SetClipsChildren(true) end
    c:EnableMouse(false)
    return c
end

local function Striped(c, layer, r, g, b)
    local t = c:CreateTexture(nil, "ARTWORK", nil, layer)
    t:SetTexture(TILE, "REPEAT", "REPEAT")
    if t.SetHorizTile then t:SetHorizTile(true) end
    if t.SetVertTile then t:SetVertTile(true) end
    t:SetVertexColor(r, g, b, 1)
    return t
end

-- EllesmereUI's rounded corners, on its own frame.
local function Round(frame, t)
    local E = _G.EllesmereUI
    if frame == _G.EllesmereUIUnitFrames_Player and type(E) == "table" and type(E.RoundedAttach) == "function" then pcall(E.RoundedAttach, frame, t) end
end

-- One kind's colour, in its slot.
local function Dress(button, kind)
    local frame, health, over, lost = Bars()
    if not frame then return end
    local r, g, b, lr, lg, lb = Shades(kind.colour)
    for i, on in ipairs({ over, lost or false }) do
        if on then
            local fill = on.bar:GetStatusBarTexture()
            local reversed = Ask(on.bar.GetReverseFill, on.bar) == true
            -- Bottom to top: a ward's lost health, the shields that stop everything, a ward's own part. So a ward never
            -- hides the barrier beside it.
            local c = Cut(button, health, on.clip, not kind.one and 1 or i == 1 and 2 or 0)
            local near = i == 1 and (reversed and "LEFT" or "RIGHT") or (reversed and "RIGHT" or "LEFT")
            if i == 2 and kind.one then
                local t = c:CreateTexture(nil, "ARTWORK", nil, 1)
                t:SetAllPoints(fill)
                t:SetColorTexture(LostColour())
                Round(frame, t)
            else
                local t = Striped(c, 1, r, g, b)
                t:SetAllPoints(fill)
                Round(frame, t)
                -- The line where the shield starts: over your health its inner end, over lost health where the health ends.
                local line = c:CreateTexture(nil, "ARTWORK", nil, 3)
                line:SetColorTexture(lr, lg, lb, 1)
                line:SetWidth(1)
                line:SetPoint("TOP" .. near, fill, "TOP" .. near)
                line:SetPoint("BOTTOM" .. near, fill, "BOTTOM" .. near)
                Z.drawn[#Z.drawn + 1] = { kind = kind, wash = t, line = line, fill = fill, health = health, reversed = not reversed, part = i == 1 and kind.one or nil }
            end
            Follow(on.bar, c)
        end
    end
end

-- The game's aura container: it shows a slot's frame while a buff from the slot's list is on the unit, by itself.
local function Container(parent)
    if C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.LoadAddOn and not C_AddOns.IsAddOnLoaded("Blizzard_AuraContainer") then
        pcall(C_AddOns.LoadAddOn, "Blizzard_AuraContainer")
    end
    local ok, c = pcall(CreateFrame, "AuraContainer", nil, parent, "CustomAuraContainerTemplate")
    if not ok or type(c) ~= "table" or type(c.AddAuraSlot) ~= "function" then return nil end
    c:SetPoint("CENTER")
    c:SetSize(1, 1)                 -- the container works only while it has a place on the screen
    return c
end

-- What the drawing hangs on: the bars may be turned round, or given a new fill, after this has built.
local function Signature()
    local frame, _, over, lost, where = Bars()
    if not frame then return nil end
    local s = Settings()
    local r, g, b = LostColour()
    return table.concat({ tostring(where), tostring(s and s.darkTheme), tostring(Ask(over.bar.GetReverseFill, over.bar)), tostring(over.bar:GetStatusBarTexture()),
        tostring(lost and lost.bar:GetStatusBarTexture()), r, g, b }, "|")
end

-- True once there is nothing more to do. In a fight nothing is built.
local function Build(again)
    if Fighting() then Z.owed = true return false end
    Z.owed = nil
    if not Wanted() then
        if Z.holder then Z.holder:Hide() end
        if Z.ownClip then Z.ownClip:Hide() end
        Z.note = M.on and "standing aside: spectroux UI is colouring the shield" or nil
        return true
    end
    local frame, why, _, _, where = Bars()
    if not frame then Z.where, Z.note = nil, why return false end
    Z.where, Z.note = where, nil
    local sig = Signature()
    if not Z.holder then
        Z.holder = CreateFrame("Frame", "PocketTweaksShields", UIParent)
        Z.holder:SetSize(1, 1)
        Z.holder:SetPoint("CENTER")
        Z.holder:EnableMouse(false)
    end
    if again or Z.sig ~= sig then
        if Z.container then pcall(Z.container.Hide, Z.container) end
        Z.container, Z.err, Z.drawn = nil, nil, {}
        local c = Container(Z.holder)
        if not c then Z.note = "this client has no aura container, which the colours need" return true end
        local class = select(2, UnitClass("player"))
        local ok, err = pcall(function()
            for _, kind in ipairs(KINDS) do
                if not kind.class or kind.class == class then
                    local ids = {}
                    for _, id in ipairs(kind.ids) do ids[id] = true end
                    c:AddAuraSlot("ptshield" .. kind.key, "HELPFUL", {
                        candidateFilters = { includeSpellIDs = ids },
                        initializeFrame = function(button)        -- an error in here would stop the container's whole batch
                            local fine, e2 = pcall(function()
                                button:SetAllPoints(Z.holder)
                                if button.SetMouseClickEnabled then button:SetMouseClickEnabled(false) end
                                if button.SetMouseMotionEnabled then button:SetMouseMotionEnabled(false) end
                                Dress(button, kind)
                            end)
                            if not fine then Z.err = tostring(e2) end
                        end,
                    })
                end
            end
            c:SetUnit("player")
            c:UpdateAllAuras()
        end)
        Z.container, Z.sig = c, sig
        if not ok then Z.err = tostring(err) return true end
    end
    Learn()
    Lengths()
    Feed()
    Z.holder:Show()
    return true
end
Z.Build = Build

-- Unit frames are made a little after the login.
local token = 0
local function Try(left)
    token = token + 1
    local mine = token
    local function Go(n)
        if mine ~= token or Build() or Z.owed or n <= 0 then return end
        C_Timer.After(2, function() Go(n - 1) end)
    end
    Go(left or 10)
end

-------------------------------------------------------------------------------
-- A look at the colours: a stretch at the end of the bar, as at full health
-------------------------------------------------------------------------------
local show = {}
local function Show(name)
    local frame, health = Bars()
    if not frame or Fighting() then return false end
    if show.frame then show.frame:Hide() end
    if not name then return true end
    show.made = show.made or {}
    local s = Settings()
    local id = name .. tostring(Z.where) .. tostring(s and s.darkTheme)
    local f = show.made[id]
    if not f then
        f = Cut(UIParent, health, health, 1)
        local r, g, b, lr, lg, lb = Shades(name)
        local t = Striped(f, 1, r, g, b)
        t:SetPoint("TOPRIGHT")
        t:SetPoint("BOTTOMRIGHT")
        Round(frame, t)
        local line = f:CreateTexture(nil, "ARTWORK", nil, 3)
        line:SetColorTexture(lr, lg, lb, 1)
        line:SetWidth(1)
        line:SetPoint("TOPLEFT", t)
        line:SetPoint("BOTTOMLEFT", t)
        f.wash = t
        show.made[id] = f
    end
    f.wash:SetWidth(math.max(1, (Ask(health.GetWidth, health) or 260) * 0.34))
    f:Show()
    show.frame = f
    return true
end
Z.Show, Z.shown = Show, show

local turn = 0
local function Play(names, each)
    turn = turn + 1
    local mine = turn
    local function Go(i)
        if mine ~= turn then return end
        if Show(names[i]) and names[i] then C_Timer.After(each, function() Go(i + 1) end) end
    end
    if not M.on then ns.say("shieldcolour: tick Element shields first.") return end
    if Fighting() then ns.say("shieldcolour: wait until you are out of the fight.") return end
    Build()
    local frame, why = Bars()
    if not frame then ns.say("shieldcolour: " .. tostring(why or "no player frame to draw on") .. ".") return end
    Go(1)
end

-- Buffs come and go in bursts, a group's worth at a time: one read for the lot, a moment after the first.
local reading = false
local function Read()
    reading = false
    if not (M.on and Z.container) or Fighting() then return end
    Learn()
    Lengths()
end

local ev
local function OnEvent(_, event)
    -- switched off in a fight: what could not be put away then is put away as the fight ends
    if not M.on and event == "PLAYER_REGEN_ENABLED" and Z.owed then Try() return end
    if not M.on then return end
    if event == "UNIT_ABSORB_AMOUNT_CHANGED" or event == "UNIT_HEALTH" then Feed() return end
    if event == "UNIT_MAXHEALTH" then Feed() end
    if event == "PLAYER_REGEN_DISABLED" then turn = turn + 1 if show.frame then show.frame:Hide() end return end
    if Fighting() then return end
    if event == "PLAYER_ENTERING_WORLD" then
        PotionBuffs()
        Try()
    elseif event == "PLAYER_REGEN_ENABLED" then
        if Z.owed then Try() end
    elseif Z.container then
        if event == "SPELLS_CHANGED" and PotionBuffs() then Build(true) return end
        if event == "UNIT_AURA" then
            if not reading then reading = true; C_Timer.After(0.2, Read) end
            return
        end
        Learn()
        Lengths()
    end
end

-- A profile switched, a frame add-on's bars remade, or the other add-on starting or stopping, without a reload.
local function Watch()
    if Fighting() then return end
    if type(ns.shieldsYield) == "function" then pcall(ns.shieldsYield) end      -- another add-on that marks the wards hears of a change
    if not M.on then return end
    local on = Wanted()
    local shown = Z.holder ~= nil and Ask(Z.holder.IsShown, Z.holder) == true
    if on ~= shown or (on and Z.sig ~= Signature()) then Build() end
end

function M:Init()
    ev = CreateFrame("Frame")
    for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "SPELLS_CHANGED" }) do ev:RegisterEvent(e) end
    if ev.RegisterUnitEvent then
        for _, e in ipairs({ "UNIT_AURA", "UNIT_MAXHEALTH", "UNIT_HEALTH", "UNIT_ABSORB_AMOUNT_CHANGED" }) do pcall(ev.RegisterUnitEvent, ev, e, "player") end
    end
    ev:SetScript("OnEvent", OnEvent)
    if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(3, Watch) end
    if M.on then PotionBuffs() Try() end
end

function M:Toggled()
    turn = turn + 1
    if show.frame then show.frame:Hide() end
    if M.on then PotionBuffs() end
    Try()
end

function M:Status()
    if not M.on then return "off" end
    if Z.err then return "an error while drawing: " .. Z.err end
    if Z.note then return Z.note end
    if Z.owed then return "waiting for the fight to end" end
    if Z.where then return "colouring the shield on " .. Z.where end
    return "waiting for a player frame"
end

function M:Command(rest)
    rest = (rest or ""):lower():match("^%s*(%S*)") or ""
    if rest == "test" then
        Play(ORDER, 3)
    elseif COLOUR[rest] then
        Play({ rest }, 20)
    else
        ns.say("shieldcolour: " .. M:Status() .. ". /pt shieldcolour test, or one of " .. table.concat(ORDER, ", "))
    end
end

M.name = "Element shields"
M.desc = "The shield on your own health bar in the colour of what it is: frost for Ice Barrier, gold for Power Word: Shield, shadow for Sacrifice, and each element for the wards and protection potions. A ward that stops one kind of damage colours only its own part. On the game's own player frame or EllesmereUI's."
M.options = {
    { type = "button", label = "Show the six colours", tip = "Each colour in turn at the end of your health bar, three seconds each. Not in a fight.", func = function() Play(ORDER, 3) end },
}

M._test = { Z = Z, Bars = Bars, Build = Build, Show = Show, Feed = Feed }
