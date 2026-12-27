-- Crafting cooldowns: a reminder when Mooncloth, a transmute or the Salt Shaker is ready again.
--
-- Mooncloth, an alchemist's transmutes and a leatherworker's Salt Shaker can each be used once every few days, and
-- nothing in the game says when. This keeps the time each comes back, for every character on the account, and says so
-- when one is ready: a line on the screen of the character who makes it, with a soft sound, and a line in chat on
-- whichever character is logged in.
--
-- The game's own tables call none of these a daily craft on Forever, so tools that go by that flag miss them.
--
-- HOW LONG, from the game's tables (build 1.60.1.71346): Mooncloth 95 hours, Arcanite and Legionite 47, the other
-- elemental transmutes 23 (all the transmutes share one cooldown), the Salt Shaker 71. The quick ones (Iron to Gold
-- and Mithril to Truesilver an hour, Onyxia's scale two, Elemental Fire ten minutes) are left out.
--
-- HOW IT KNOWS
--   that you made one: your own cast, and the hours above from then.
--   one made before this was installed: the game's cooldown on the spell, read as you log in and with the profession's
--     window open. Where the game gives none, /pt craftcd made mooncloth 3 says it was made three hours ago.
--   that a character can make it: the recipe is known, or the Salt Shaker is in the bags. Open the profession's window
--     once if a craft does not show up by itself.
-- A saved time is only moved by a cast or by a cooldown the game reports, so no word from the game never brings one
-- forward.
--
-- The line stays away in a fight and in any instance, and a right-click puts it away for twelve hours. In chat a craft
-- is named as it comes ready and again at a login eight hours or more after the last word.
--
-- A left-click on the line makes the craft: it opens the profession (C_TradeSkillUI.OpenTradeSkill) and asks for the
-- recipe (CraftRecipe) on the next click, once its list is in, and the game refuses away from a moonwell in its own words. Short of what it takes, the line
-- says how many you hold, and ns.CraftShopping() lists what is missing for another add-on's shopping list. A
-- middle-click lists every character's.
--
--     /pt craftcd                       every character's, with the time left
--     /pt craftcd made mooncloth 3      it was made three hours ago (no number: just now)
--     /pt craftcd forget mooncloth      this character no longer makes it
--     /pt craftcd line off              chat alone (on brings the line back)
--     /pt craftcd sound off             no sound (on brings it back)
--     /pt craftcd y -315                where the line sits, from the top of the screen
--     /pt craftcd test                  ten seconds of the line, to see where it sits

local _, ns = ...
local M = ns.Module("craftcd", "Says when a crafting cooldown is ready")

local HOUR, DEFAULT_Y, SOUND = 3600, -315, 878           -- 878: the quest list's soft "complete"
local SHORTEST = 900                                     -- seconds: a shorter cooldown is none of these
local WRAP = 2 ^ 32 / 1000                               -- the game's clock runs round at this many seconds
local AWAY, AGAIN, SETTLE = 12 * HOUR, 8 * HOUR, 6       -- put away for; a login says it again after; seconds after a login to look

-- spells: number = the hours it takes. mats: what one takes, how many, its name.
local CRAFTS = {
    { key = "mooncloth", name = "Mooncloth", spells = { [18560] = 95 }, mats = { 14256, 2, "Felcloth" }, where = "at a moonwell",
      cast = 18560, skill = 197 },                         -- 197: Tailoring's skill line
    { key = "transmute", name = "Transmute", spells = { [17187] = 47, [1317279] = 47, [17559] = 23, [17560] = 23, [17561] = 23,
        [17562] = 23, [17563] = 23, [17564] = 23, [17565] = 23, [17566] = 23 } },
    { key = "salt", name = "Salt Shaker", spells = { [19566] = 71 }, item = 15846, mats = { 8150, 1, "Deeprock Salt" } },
}
local BY_SPELL = {}
for _, c in ipairs(CRAFTS) do
    for id in pairs(c.spells) do BY_SPELL[id] = c end
end

local ev, line, label, hint, shown, hinted
local testUntil, ticking, fighting = nil, 0, false

local function Num(v) return type(v) == "number" and ns.plain(v) end
local function Now() return (GetServerTime and GetServerTime()) or (time and time()) or 0 end

-- This character's record, made as it is first asked for with `make`.
local function Me(make)
    local guid = UnitGUID("player")
    if type(guid) ~= "string" or not ns.plain(guid) then return nil end
    local me = type(M.db.chars) == "table" and M.db.chars[guid]
    if type(me) ~= "table" then
        if not make then return nil, guid end
        if type(M.db.chars) ~= "table" then M.db.chars = {} end
        me = {}
        M.db.chars[guid] = me
    end
    if type(me.crafts) ~= "table" then me.crafts = {} end
    local name = UnitName("player")
    if type(name) == "string" and ns.plain(name) then me.name = name end
    return me, guid
end

local function Held(id)
    local get = (C_Item and C_Item.GetItemCount) or GetItemCount
    if type(get) ~= "function" then return 0 end
    local ok, n = pcall(get, id, true)
    return ok and Num(n) and n or 0
end

-------------------------------------------------------------------------------
-- What the game says
-------------------------------------------------------------------------------
-- The seconds left of a cooldown that began at `start` and lasts `length`, or nil for none worth the name.
local function Left(start, length)
    if not (Num(start) and Num(length)) or length < SHORTEST then return nil end
    local now = GetTime()
    if start > now + 1 then start = start - WRAP end                  -- begun before the PC was last started
    local left = start + length - now
    return left >= 60 and left <= length + 1 and left or nil
end

local function SpellLeft(id)
    local get = (C_Spell and C_Spell.GetSpellCooldown) or GetSpellCooldown
    if type(get) ~= "function" then return nil end
    local ok, a, b = pcall(get, id)
    if not ok or not ns.plain(a) then return nil end
    if type(a) == "table" then return Left(a.startTime, a.duration) end
    return Left(a, b)
end

local function ItemLeft(id)
    local get = (C_Container and C_Container.GetItemCooldown) or (C_Item and C_Item.GetItemCooldown) or GetItemCooldown
    if type(get) ~= "function" then return nil end
    local ok, start, length = pcall(get, id)
    return ok and Left(start, length) or nil
end

-- The profession window in front of you is your own: one opened from a link shows somebody else's recipes.
local function OwnWindow()
    local T = C_TradeSkillUI
    if type(T) ~= "table" then return false end
    for _, name in ipairs({ "IsTradeSkillLinked", "IsTradeSkillGuild", "IsTradeSkillGuildMember", "IsNPCCrafting" }) do
        if type(T[name]) == "function" then
            local ok, yes = pcall(T[name])
            if not ok or not ns.plain(yes) or yes then return false end
        end
    end
    return true
end

local function RecipeLeft(id)
    local get = C_TradeSkillUI and C_TradeSkillUI.GetRecipeCooldown
    if type(get) ~= "function" or not OwnWindow() then return nil end
    local ok, left = pcall(get, id)
    return ok and Num(left) and left >= SHORTEST and left or nil
end

-- The longest wait the game reports for a craft.
local function Wait(craft)
    local most = craft.item and ItemLeft(craft.item) or nil
    for id in pairs(craft.spells) do
        for _, left in ipairs({ SpellLeft(id) or 0, RecipeLeft(id) or 0 }) do
            if left > (most or 0) then most = left end
        end
    end
    return most
end

local function Says(fn, id)
    if type(fn) ~= "function" then return false end
    local ok, yes = pcall(fn, id)
    return ok and ns.plain(yes) and yes == true
end

local function Knows(craft)
    if craft.item then return Held(craft.item) > 0 end
    local recipe = C_TradeSkillUI and C_TradeSkillUI.GetRecipeInfo
    local mine = type(recipe) == "function" and OwnWindow()
    for id in pairs(craft.spells) do
        if Says(IsPlayerSpell, id) or Says(C_SpellBook and C_SpellBook.IsSpellKnown, id) then return true end
        if mine then
            local ok, info = pcall(recipe, id)
            if ok and type(info) == "table" and ns.plain(info.learned) and info.learned == true then return true end
        end
    end
    return false
end

-- Sets this character's record against what the game says.
local function Look()
    for _, craft in ipairs(CRAFTS) do
        local me = Me()
        local rec = me and me.crafts[craft.key]
        if not (rec and rec.off) then
            local left = Wait(craft)
            if not rec and (left or Knows(craft)) then
                rec = { ready = 0 }
                Me(true).crafts[craft.key] = rec
            end
            if rec and left then
                local at = math.floor(Now() + left + 0.5)
                if math.abs(at - (rec.ready or 0)) > 60 then rec.ready = at end
            end
        end
    end
end

-------------------------------------------------------------------------------
-- Words
-------------------------------------------------------------------------------
local function Plural(n, word) return ("%d %s%s"):format(n, word, n == 1 and "" or "s") end

local function Span(seconds)
    local m = math.max(1, math.ceil(seconds / 60))
    if m < 60 then return Plural(m, "minute") end
    local h = math.floor(m / 60)
    if h < 24 then return Plural(h, "hour") .. (m % 60 > 0 and (" " .. Plural(m % 60, "minute")) or "") end
    return Plural(math.floor(h / 24), "day") .. (h % 24 > 0 and (" " .. Plural(h % 24, "hour")) or "")
end

local function At(t)
    local ok, s = pcall(date, "%a %d %b at %H:%M", t)
    return ok and type(s) == "string" and s or "later"
end

local function IsReady(rec) return Now() >= (rec.ready or 0) end

local function State(craft, rec)
    if IsReady(rec) then return craft.name .. " is ready" end
    return ("%s in %s (%s)"):format(craft.name, Span(rec.ready - Now()), At(rec.ready))
end

local function Mats(craft)
    local m = craft.mats
    if not m then return nil end
    return ("%d %s%s: you hold %d"):format(m[2], m[3], craft.where and (" " .. craft.where) or "", Held(m[1]))
end

local function Short(craft)
    local m = craft.mats
    return m and math.max(0, m[2] - Held(m[1])) or 0
end

-- Each craft a character makes, in the order of the list above: fn(craft, record).
local function Each(me, fn)
    for _, craft in ipairs(CRAFTS) do
        local rec = me.crafts and me.crafts[craft.key]
        if type(rec) == "table" and not rec.off then fn(craft, rec) end
    end
end

local function Find(word)
    word = (word or ""):lower()
    if word == "" then return nil end
    for _, craft in ipairs(CRAFTS) do
        if craft.key:find(word, 1, true) == 1 or craft.name:lower():find(word, 1, true) == 1 then return craft end
    end
end

-------------------------------------------------------------------------------
-- The line on the screen
-------------------------------------------------------------------------------
local Update

-- Its usual place, for the column of lines that make room for each other; none once you have set your own.
local function Home() return not tonumber(M.db.y) and DEFAULT_Y or nil end

local function Place()
    if not line then return end
    line:ClearAllPoints()
    line:SetPoint("TOP", UIParent, "TOP", 0, tonumber(M.db.y) or DEFAULT_Y)
    ns.Stack("top", line, Home)
end

local function PutAway()
    testUntil = nil
    local me = Me()
    if me then
        Each(me, function(_, rec) if IsReady(rec) then rec.put = Now() end end)
    end
end

local Draw

-- What this character is short of for a craft that is ready, for the auction house's Restock panel: { id, name, buy }.
function ns.CraftShopping()
    local out = {}
    local me = M.on and Me()
    if not me then return out end
    Each(me, function(craft, rec)
        local n = IsReady(rec) and Short(craft) or 0
        if n > 0 then out[#out + 1] = { id = craft.mats[1], name = craft.mats[3], buy = n } end
    end)
    return out
end

-- The first craft on the line that a click can make.
local function Clickable()
    if testUntil and GetTime() < testUntil then return nil end
    local me, found = Me(), nil
    if not me then return nil end
    Each(me, function(craft, rec)
        if not found and craft.cast and IsReady(rec) and not (rec.put and Now() - rec.put < AWAY) then found = craft end
    end)
    return found
end

local function Casting()
    for _, fn in ipairs({ UnitCastingInfo, UnitChannelInfo }) do
        if type(fn) == "function" then
            local ok, name = pcall(fn, "player")
            if ok and name ~= nil then return true end
        end
    end
    return false
end

-- The profession's window is open on this craft's list: opened from here in the last minute, or the game says so.
local opened = {}
local function Open(craft)
    local T = C_TradeSkillUI
    local ok, info = pcall(T.GetBaseProfessionInfo or function() end)
    local line = ok and type(info) == "table" and info.professionID
    local ready = true
    if type(T.IsTradeSkillReady) == "function" then
        local good, yes = pcall(T.IsTradeSkillReady)
        ready = good and ns.plain(yes) and yes == true
    end
    if Num(line) then return ready and line == craft.skill end
    local at = opened[craft.key]
    return at ~= nil and GetTime() - at < 60
end

-- A left-click: buy what is missing with the auction house open, else make it.
local function Make()
    local craft = Clickable()
    if not craft then M:Command("") return end
    local short = Short(craft)
    if short > 0 then
        if ns.ahRestockOpen and ns.ahRestockOpen() then
            ns.ahRestockGo()
        elseif ns.ahRestockGo then
            ns.say(("crafting: %s takes %d %s and you hold %d. With the auction house open, a click here starts the Restock panel buying %d."):format(
                craft.name, craft.mats[2], craft.mats[3], Held(craft.mats[1]), short))
        else
            ns.say(("crafting: %s takes %d %s and you hold %d."):format(craft.name, craft.mats[2], craft.mats[3], Held(craft.mats[1])))
        end
        return
    end
    if InCombatLockdown and InCombatLockdown() then return end
    local T = C_TradeSkillUI
    if type(T) ~= "table" or type(T.CraftRecipe) ~= "function" then
        ns.say("crafting: the game gives no way to make it from here. Open the profession's window.")
        return
    end
    -- The game only makes a recipe whose profession window is open with its list in (seen in game, 24 Dec 2026), and
    -- the list comes a moment after the window, by when the click is over. So the first click opens it and the line
    -- asks for a second.
    if not Open(craft) then
        if type(T.OpenTradeSkill) == "function" then pcall(T.OpenTradeSkill, craft.skill) end
        opened[craft.key] = GetTime()
        pcall(T.CraftRecipe, craft.cast, 1)                 -- costs nothing where the list is already in
        Draw()
        return
    end
    pcall(T.CraftRecipe, craft.cast, 1)
    C_Timer.After(1.5, function()
        local me = Me()
        local rec = me and me.crafts[craft.key]
        if rec and IsReady(rec) and not Casting() then
            ns.say(("crafting: %s has not started. Click the line again%s."):format(craft.name, craft.where and (", " .. craft.where) or ""))
        end
    end)
end

local function Clicked(button)
    if button == "RightButton" then
        PutAway()
        Draw()
    elseif button == "LeftButton" then
        Make()
    else
        M:Command("")
    end
end

local function BuildLine()
    if line then return end
    line = CreateFrame("Button", "PocketTweaksCraftCD", UIParent)
    line:SetSize(360, 40)
    line:SetFrameStrata("HIGH")
    line:RegisterForClicks("AnyUp")
    Place()
    label = line:CreateFontString(nil, "OVERLAY")
    label:SetFont(STANDARD_TEXT_FONT, 20, "OUTLINE")
    label:SetPoint("TOP", line, "TOP", 0, 0)
    label:SetTextColor(0.35, 0.9, 0.4)
    hint = line:CreateFontString(nil, "OVERLAY")
    hint:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
    hint:SetPoint("TOP", label, "BOTTOM", 0, -3)
    hint:SetTextColor(0.85, 0.85, 0.85)
    line:SetScript("OnClick", function(_, button) Clicked(button) end)
    line:Hide()
end

function Draw()
    local names, notes, sample = {}, {}, testUntil and GetTime() < testUntil
    if not fighting and InCombatLockdown and InCombatLockdown() then fighting = true end
    if sample then
        names[1], notes[1] = CRAFTS[1].name, Mats(CRAFTS[1])
    elseif M.on and M.db.line ~= false and not fighting and not ns.Inside() then
        local me = Me()
        if me then
            Each(me, function(craft, rec)
                if IsReady(rec) and not (rec.put and Now() - rec.put < AWAY) then
                    names[#names + 1] = craft.name
                    notes[#notes + 1] = Mats(craft)
                end
            end)
        end
    end
    shown, hinted = nil, nil
    if #names > 0 then
        shown = "Ready to craft: " .. table.concat(names, ", ")
        local craft = not sample and Clickable()
        if craft then
            local short = Short(craft)
            if short == 0 then
                local at = opened[craft.key]
                notes[#notes + 1] = at and GetTime() - at < 60 and "left-click again to make it" or "left-click to make it"
            elseif ns.ahRestockGo then
                notes[#notes + 1] = "left-click at the auction house to buy " .. short
            end
        end
        notes[#notes + 1] = "right-click to put this away"
        hinted = table.concat(notes, ". ")
    end
    -- the bags are only watched while the line is up, for the count of what one takes
    if ev then pcall(shown and ev.RegisterEvent or ev.UnregisterEvent, ev, "BAG_UPDATE_DELAYED") end
    if not shown then
        if line then line:Hide() end
        return
    end
    BuildLine()
    label:SetText(shown)
    hint:SetText(hinted)
    line:SetWidth(math.max(360, (label:GetStringWidth() or 340) + 20, (hint:GetStringWidth() or 340) + 20))
    line:Show()
end

-------------------------------------------------------------------------------
-- Saying it, and looking again
-------------------------------------------------------------------------------
local function Speak(login)
    if not M.on or type(M.db.chars) ~= "table" then return end
    local _, guid = Me()
    local ring = false
    local function One(me, own)
        Each(me, function(craft, rec)
            if not IsReady(rec) then return end
            local fresh = not rec.said or rec.said < (rec.ready or 0)
            if not (fresh or (login and Now() - rec.said >= AGAIN)) then return end
            rec.said = Now()
            if own then
                local mats = Mats(craft)
                ns.say(("crafting: %s is ready%s."):format(craft.name, mats and (" (" .. mats .. ")") or ""))
                ring = true
            else
                ns.say(("crafting: %s is ready on %s."):format(craft.name, me.name or "another character"))
            end
        end)
    end
    if guid and type(M.db.chars[guid]) == "table" then One(M.db.chars[guid], true) end
    for id, me in pairs(M.db.chars) do
        if id ~= guid and type(me) == "table" then One(me, false) end
    end
    if ring and M.db.sound ~= false then pcall(PlaySound, (SOUNDKIT and SOUNDKIT.IG_QUEST_LIST_COMPLETE) or SOUND, "Master") end
end

-- Comes back as the next craft on the account is ready, or in an hour.
local function Schedule()
    ticking = ticking + 1
    local token, wait = ticking, HOUR
    for _, me in pairs(type(M.db.chars) == "table" and M.db.chars or {}) do
        if type(me) == "table" then
            Each(me, function(_, rec)
                local left = (rec.ready or 0) - Now()
                if left > 0 and left + 1 < wait then wait = left + 1 end
            end)
        end
    end
    C_Timer.After(wait, function() if token == ticking then Update() end end)
end

function Update(login)
    Look()
    Speak(login)
    Draw()
    Schedule()
end

local function Made(craft, at)
    local rec = Me(true)
    if not rec then return nil end
    rec = rec.crafts
    rec[craft.key] = { ready = at }
    return rec[craft.key]
end

local asked = false
local function Soon(seconds)                 -- several events in a row make one look
    if asked then return end
    asked = true
    C_Timer.After(seconds, function()
        asked = false
        Update()
    end)
end

function M:Init()
    ev = CreateFrame("Frame")
    for _, name in ipairs({ "PLAYER_ENTERING_WORLD", "UNIT_SPELLCAST_SUCCEEDED", "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_CLOSE",
                            "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do pcall(ev.RegisterEvent, ev, name) end
    local entered = false
    ev:SetScript("OnEvent", function(_, event, unit, _, spellID)
        if event == "PLAYER_ENTERING_WORLD" then
            Draw()
            if not entered then
                entered = true
                C_Timer.After(SETTLE, function() Update(true) end)
            end
        elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
            if not ns.plain(unit) or unit ~= "player" or not Num(spellID) then return end
            local craft = BY_SPELL[spellID]
            local rec = craft and Made(craft, Now() + craft.spells[spellID] * HOUR)
            if not rec then return end
            if M.on then ns.say(("crafting: %s made. The next one is ready on %s."):format(craft.name, At(rec.ready))) end
            Draw()
            Soon(3)                          -- by then the game has the cooldown itself
        elseif event == "TRADE_SKILL_CLOSE" then
            wipe(opened)
            Draw()
        elseif event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_LIST_UPDATE" then
            Soon(1)
        elseif event == "BAG_UPDATE_DELAYED" then
            Draw()
        else
            fighting = event == "PLAYER_REGEN_DISABLED"
            Draw()
        end
    end)
end

function M:Toggled()
    if M.on then Update() else Draw() end
end

-- Everything on record: this character's first, then the others by name.
local function All()
    local out = {}
    local me, guid = Me()
    if me then Each(me, function(craft, rec) out[#out + 1] = State(craft, rec) end) end
    local others = {}
    for id, other in pairs(type(M.db.chars) == "table" and M.db.chars or {}) do
        if id ~= guid and type(other) == "table" then others[#others + 1] = other end
    end
    table.sort(others, function(a, b) return (a.name or "") < (b.name or "") end)
    for _, other in ipairs(others) do
        Each(other, function(craft, rec) out[#out + 1] = (other.name or "another character") .. ": " .. State(craft, rec) end)
    end
    return out
end

function M:Status()
    if not M.on then return nil end
    local all = All()
    if #all == 0 then return "nothing on record yet: open the Tailoring, Alchemy or Leatherworking window once on whoever has one" end
    return table.concat(all, "; ")
end

function M:Command(rest)
    local word, more = (rest or ""):match("^(%S*)%s*(.-)%s*$")
    word, more = word:lower(), more:lower()
    if word == "made" then
        local what, hours = more:match("^(%S+)%s*(%S*)$")
        local craft, ago = Find(what), tonumber(hours) or 0
        if not craft or ago < 0 then
            ns.say("crafting: made what? /pt craftcd made mooncloth | transmute | salt, and how many hours ago if it was not just now.")
            return
        end
        local most = 0
        for _, h in pairs(craft.spells) do most = math.max(most, h) end
        local rec = Made(craft, math.floor(Now() + (most - ago) * HOUR))
        if rec and IsReady(rec) then rec.said = Now() end
        Update()
    elseif word == "forget" then
        local craft = Find(more)
        local me = Me()
        local rec = craft and me and me.crafts[craft.key]
        if not rec then ns.say("crafting: that is not on record for this character.") return end
        rec.off = true
        Draw()
    elseif word == "line" and (more == "on" or more == "off") then
        if more == "on" then M.db.line = nil else M.db.line = false end
        Draw()
    elseif word == "sound" and (more == "on" or more == "off") then
        if more == "on" then M.db.sound = nil else M.db.sound = false end
    elseif word == "y" and tonumber(more) then
        M.db.y = tonumber(more) ~= DEFAULT_Y and tonumber(more) or nil
        Place()
    elseif word == "test" then
        testUntil = GetTime() + 10
        Draw()
        C_Timer.After(10.1, function() Draw() end)
    elseif word == "" then
        Look()
    end
    ns.say("crafting: " .. (M.on and "on" or "off") .. ".")
    local all = All()
    if #all == 0 then print("  nothing on record yet: open the Tailoring, Alchemy or Leatherworking window once on whoever has one") end
    for _, s in ipairs(all) do print("  " .. s) end
    print("  /pt craftcd made mooncloth 3 (three hours ago) | forget mooncloth | line on/off | sound on/off | y " .. DEFAULT_Y .. " | test")
end

M._test = { Shown = function() return shown end, Hint = function() return hinted end, Span = Span, Put = PutAway, Click = function(button) Clicked(button) end }
M.name = "Crafting cooldowns"
M.group = "world"
M.desc = "Mooncloth, an alchemist's transmutes and the Salt Shaker can each be used once every few days. This keeps the time for every character on the account and says when one is ready: a line on the screen of the one who makes it, with a soft sound, and a line in chat on whoever is logged in. A left-click on the line makes Mooncloth (at a moonwell). A right-click puts the line away for twelve hours."
M.options = {
    { type = "toggle", label = "A line on the screen", tip = "Off leaves the line in chat and the sound.", get = function() return M.db.line ~= false end,
      set = function(on) if on then M.db.line = nil else M.db.line = false end Draw() end },
    { type = "toggle", label = "A sound when one is ready", get = function() return M.db.sound ~= false end, set = function(on) if on then M.db.sound = nil else M.db.sound = false end end },
    { type = "button", label = "Show it for ten seconds", tip = "To see where the line sits.", func = function() testUntil = GetTime() + 10; Draw(); C_Timer.After(10.1, function() Draw() end) end },
    { type = "note", label = "/pt craftcd lists every character's. /pt craftcd made mooncloth 3 says one was made three hours ago, for one made before this was watching." },
}
