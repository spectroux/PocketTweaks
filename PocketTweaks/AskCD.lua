-- Ask for a cooldown: a click on a ForeverCDs row whispers that player for the spell.
--
-- ForeverCDs (another author's add-on, which this one works beside and copies nothing from) lists the cooldowns
-- your group can give you: the spells ticked in /fcds, Blessing of Protection, Innervate and the like. With this
-- on, a left click on one of its rows, or on one of its icons beside a party frame, whispers that player:
-- "Blessing of Protection on me please!". Without ForeverCDs loaded it does nothing.
--
-- Inside dungeons and raids the game drops any chat an addon sends, so the click does not come from this addon:
-- each row gets a button of the game's own kind laid over it, which sends "/w Name words" as a macro when you
-- click it, as a macro you pressed yourself would. The game lets such a button be set up only out of a fight.
-- Out of a fight every button follows its row at once. In a fight each keeps the player it had when the fight
-- began, and ForeverCDs moves a player down its list once they have used the spell, so with two players of the
-- same spell a row can come to stand under the other name. A button whose row has moved shows, in orange at its
-- right, whom a click would whisper, and its tooltip says so.
--
-- Your own row, a name the game hides and ForeverCDs' test rows whisper nobody; the tooltip says what a click on
-- a test row would send. One click is one whisper.
--
-- Everyone at once: Shift and a click asks every player whose row for that spell shows it ready (or assumed
-- ready), and says the same words aloud (a yell unless set otherwise, or not at all), so the ask stands above
-- your head in a fight. Blessing of Protection works the other way round, a plain click asking everyone and Shift
-- the one player: Forbearance lets only one land, so asking all of them costs nothing. One macro carries 255
-- letters, so in a big raid it whispers as many as fit beside the yell (four or five); the yell reaches the rest.
-- Like a row, it holds who it asks from the start of a fight.
--
-- The names: a Forever character has a first name and a surname, and the game gives the surname where it used to
-- give the realm, so ForeverCDs joins the two with a dash. A whisper goes to "First Surname". The player whose row
-- you click is whispered first and the yell comes last, so if the game lets only one line of a macro through
-- while a boss is up, it is the one that matters.
--
--     /pt askcd                 the state, and the whisper as it will be sent
--     /pt askcd text <words>    your own words; SPELL stands for the spell's name
--     /pt askcd reset           the standard words again
--     /pt askcd shout yell | say | group | off    how everyone else hears the ask (group: raid or party chat)
--     /pt askcd bop all | one   what a plain click on Blessing of Protection does (all unless set)

local _, ns = ...
local M = ns.Module("askcd", "Click a ForeverCDs row to whisper that player for the spell")

local STANDARD = "SPELL on me please!"
local LIMIT = 255                    -- the most one chat line carries, and one macro
local BOP = "blessingofprotection"   -- ForeverCDs' key for Blessing of Protection
local SHOUTS = { "yell", "say", "group", "off" }
local EVERY = 0.2                    -- seconds between looks at ForeverCDs
local STRIPS_EVERY = 2               -- seconds between looks for its icons beside party frames
local ORANGE = { 1, 0.55, 0.1 }

local covers, spare = {}, {}         -- covers[row] = the button laid over it
local strips = {}
local acc, stripAcc, driver = 0, STRIPS_EVERY, nil

local function Words()
    local t = M.db.text
    return type(t) == "string" and t ~= "" and t or STANDARD
end

-- The words for one spell, or nil and how far over the limit they run.
local function Message(spell)
    local msg = Words():gsub("SPELL", function() return spell end)
    if #msg > LIMIT then return nil, #msg - LIMIT end
    return msg
end

local function Readable(v)
    return type(v) == "string" and ns.plain(v) and v ~= "" and v ~= "?"
end

-- A name /w takes: "Name Surname". ForeverCDs writes the surname after a dash, where retail has the realm.
local function Whom(e)
    if not Readable(e.name) then return nil end
    local full = e.fullName
    if Readable(full) then
        local name, surname = full:match("^([^-]+)%-(.+)$")
        if name then return name:find(" ", 1, true) and name or (name .. " " .. surname) end
        return full
    end
    return e.name
end

-- With surnames in use the game takes the first two words after /w for the name, so a first name alone would
-- send the whisper to "Ann Blessing".
local function NoSurname(whom)
    return RegionalUniqueNamesEnabled and RegionalUniqueNamesEnabled() and not whom:find(" ", 1, true)
end

-- What a click on a ForeverCDs row or icon sends: the macro, or nil and why it sends nothing.
local function Plan(t)
    local e, spell = t.entry, t.spell
    if type(e) ~= "table" or type(spell) ~= "table" then return nil, nil end
    local spellName = Readable(spell.name) and spell.name or nil
    local whom = Whom(e)
    if not spellName then return nil, "ForeverCDs gives this spell no name", whom end
    local msg, over = Message(spellName)
    if not msg then return nil, ("your words run %d characters past what one whisper carries"):format(over), whom end
    if e.test then
        return nil, ('Test mode: for a real player a click would whisper %s "%s"'):format(tostring(e.name), msg), whom, msg
    end
    if not whom then return nil, "The game hides this player's name here, so a click whispers nobody", nil, msg end
    if NoSurname(whom) then return nil, "The game gives no surname for " .. whom .. ", so a click whispers nobody", whom, msg end
    local me = UnitGUID and UnitGUID("player")
    if e.guid and ns.plain(e.guid) and e.guid == me then return nil, "Your own: a click whispers nobody", whom, msg end
    if e.unavailable then return nil, whom .. " is dead or offline, so a click whispers nobody", whom, msg end
    return "/w " .. whom .. " " .. msg, nil, whom, msg
end

-- How the ask for everyone is shouted, as a chat command, or nil for none. Group is raid or party chat, as you are
-- in one now (looked at out of a fight, with the buttons).
local function ShoutWay()
    local w = M.db.shout
    return (w == "say" or w == "group" or w == "off") and w or "yell"
end
local function Shout()
    local w = ShoutWay()
    if w == "off" then return nil end
    if w == "say" then return "/s " end
    if w == "group" then
        if IsInRaid and IsInRaid() then return "/raid " end
        if IsInGroup and IsInGroup() then return "/p " end
        return nil
    end
    return "/y "
end
local SAID = { ["/y "] = "yell", ["/s "] = "say", ["/raid "] = "say in raid chat", ["/p "] = "say in party chat" }

local function BopAll() return M.db.bop ~= "one" end

-- Whom the ask for everyone goes to, for each spell the rows show: every player whose row shows the spell ready or
-- assumed ready (ready first).
local function Everyone(targets)
    local by = {}
    for _, t in ipairs(targets) do
        local e, sp = t.entry, t.spell
        if type(e) == "table" and type(sp) == "table" and not e.test then
            local key = tostring(sp.key or sp.name)
            local body, _, whom, msg = Plan(t)
            local g = by[key]
            if not g and msg then g = { list = {}, seen = {}, msg = msg }; by[key] = g end
            if g and body and e.state ~= "cooldown" and not g.seen[whom] then
                g.seen[whom] = true
                g.list[#g.list + 1] = { whom = whom, ready = e.state ~= "assumed" }
            end
        end
    end
    for _, g in pairs(by) do
        table.sort(g.list, function(a, b)
            if a.ready ~= b.ready then return a.ready end
            return a.whom < b.whom
        end)
    end
    return by
end

-- The ask for everyone as a macro: a whisper to each of them, the one whose row it is first, as many as one macro
-- carries beside the shout, then the shout. Nil when nobody has it ready.
local function AskAll(g, first)
    if not g then return nil end
    local order = {}
    for _, p in ipairs(g.list) do
        if p.whom == first then table.insert(order, 1, p.whom) else order[#order + 1] = p.whom end
    end
    local slash = Shout()
    local shout = slash and (slash .. g.msg) or nil
    local len, left, lines, names = shout and #shout or 0, 0, {}, {}
    for _, whom in ipairs(order) do
        local line = "/w " .. whom .. " " .. g.msg
        local add = #line + (len > 0 and 1 or 0)
        if len + add <= LIMIT then
            lines[#lines + 1], names[#names + 1], len = line, whom, len + add
        else
            left = left + 1
        end
    end
    if #names == 0 then return nil end
    lines[#lines + 1] = shout
    return { body = table.concat(lines, "\n"), names = names, shout = slash, msg = g.msg, left = left }
end

-- What the ask for everyone says, for a tooltip.
local function EveryoneLine(g)
    local shout = g.shout and (' and %s "%s"'):format(SAID[g.shout] or "shout", g.msg) or ""
    return ("whisper %s%s"):format(table.concat(g.names, ", "), shout)
end

-- ForeverCDs' rows and icons that show just now.
local function Targets()
    local out = {}
    local f = _G.ForeverCDsWindow
    if f and f.GetChildren and f:IsVisible() then
        for _, r in ipairs({ f:GetChildren() }) do
            if rawget(r, "entry") and rawget(r, "spell") and r:IsVisible() then out[#out + 1] = r end
        end
    end
    for _, s in ipairs(strips) do
        if s:IsVisible() then
            for _, b in ipairs(rawget(s, "icons") or {}) do
                if rawget(b, "entry") and rawget(b, "spell") and b:IsVisible() then out[#out + 1] = b end
            end
        end
    end
    return out
end

-- Its strips of icons beside party frames, made only in its party-frame mode.
local function FindStrips()
    wipe(strips)
    local cfg = type(ForeverCDsDB) == "table" and type(ForeverCDsDB.party) == "table" and ForeverCDsDB.party
    if not (cfg and cfg.mode == "frames") then return end
    if not (IsInGroup and IsInGroup()) or (IsInRaid and IsInRaid()) then return end
    for _, s in ipairs({ UIParent:GetChildren() }) do
        local ok, mine = pcall(rawget, s, "isForeverCDs")
        if ok and mine and type(rawget(s, "icons")) == "table" then strips[#strips + 1] = s end
    end
end

local function Num(v) return type(v) == "number" and ns.plain(v) and v or nil end

local function KeyOf(t)
    local e, sp = rawget(t, "entry"), rawget(t, "spell")
    local now = type(e) == "table" and type(sp) == "table" and Whom(e)
    return now and (now .. "\0" .. tostring(sp.key or sp.name)) or nil
end

-- 3.99.8: ForeverCDs hands its row frames out afresh at each refresh, so the frame a button was laid over may come to
-- draw another player while the same player still stands in the same place, drawn by another frame (and with the UI
-- pack's fixed order a name keeps its place for the whole fight). So a button goes by what is drawn where it lies: the
-- visible row for its player and spell, at its own place to within a pixel or two. Returns that row, or nil.
local function RowOf(b, rows)
    if not b.key then return nil end
    local u = Num(UIParent:GetEffectiveScale()) or 1
    for _, t in ipairs(rows or Targets()) do
        if KeyOf(t) == b.key then
            local l, bottom = Num(t:GetLeft()), Num(t:GetBottom())
            if not (l and bottom and b.x and b.y) then return t end       -- no place to go by: the name is enough
            local k = (Num(t:GetEffectiveScale()) or 1) / u
            if math.abs(l * k - b.x) <= 1.5 and math.abs(bottom * k - b.y) <= 1.5 then return t end
        end
    end
    return nil
end

local function Enter(self)
    local t = RowOf(self) or self.target
    local own = t and t:IsVisible() and t.GetScript and t:GetScript("OnEnter")
    if own then pcall(own, t) else GameTooltip:SetOwner(self, "ANCHOR_RIGHT") end
    local one = self.one and ('whisper %s "%s"'):format(self.whom, self.msg)
    local all = self.all and EveryoneLine(self.all)
    local first, second
    if self.allFirst then first, second = all, one else first, second = one, all end
    if first then
        GameTooltip:AddLine("Click: " .. first, 0.5, 0.85, 1, true)
    elseif self.why then
        GameTooltip:AddLine(self.why, 0.6, 0.6, 0.6, true)
    end
    if second then GameTooltip:AddLine("Shift-click: " .. second, 0.5, 0.85, 1, true) end
    if all and self.all.left > 0 then
        GameTooltip:AddLine(("%d more with it ready do not fit in one macro: the %s reaches them."):format(self.all.left,
            self.all.shout == "/y " and "yell" or "shout"), 0.6, 0.6, 0.6, true)
    end
    if self.one and self.moved then
        GameTooltip:AddLine(("The list has moved in this fight: %s still whispers %s."):format(self.allFirst and "Shift and a click" or "a click", self.whom),
            ORANGE[1], ORANGE[2], ORANGE[3], true)
    end
    GameTooltip:Show()
end

local function NewCover()
    local b = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
    b:RegisterForClicks("AnyUp", "AnyDown")
    b.glow = b:CreateTexture(nil, "HIGHLIGHT")
    b.glow:SetAllPoints()
    b.glow:SetColorTexture(1, 1, 1, 0.12)
    b.wash = b:CreateTexture(nil, "OVERLAY")
    b.wash:SetAllPoints()
    b.wash:SetColorTexture(ORANGE[1], ORANGE[2], ORANGE[3], 0.25)
    b.wash:Hide()
    b.label = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    b.label:SetPoint("RIGHT", b, "RIGHT", -3, 0)
    b.label:SetTextColor(ORANGE[1], ORANGE[2], ORANGE[3])
    b.label:Hide()
    b:SetScript("OnEnter", Enter)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:Hide()
    return b
end

local function Set(b, prefix, body)
    local was = b["sent" .. prefix]
    if was == body then return end
    b:SetAttribute(prefix .. "type1", body and "macro" or nil)
    b:SetAttribute(prefix .. "macrotext1", body)
    b["sent" .. prefix] = body
end

-- Lay b over t, and tell it what a click sends: a plain click and Shift. Out of a fight only.
local function Cover(b, t, group)
    local body, why, whom, msg = Plan(t)
    local all = AskAll(group, whom)
    local allBody = all and all.body
    local allFirst = allBody and tostring(t.spell.key) == BOP and BopAll() or false
    if allFirst then
        Set(b, "", allBody)
        Set(b, "shift-", body or allBody)
    else
        Set(b, "", body)
        Set(b, "shift-", allBody or body)
    end
    b.body, b.one, b.all, b.allFirst = body or allBody, body, all, allFirst
    b.target, b.why, b.whom, b.msg, b.moved = t, why, whom, msg, false
    b.key = whom and (whom .. "\0" .. tostring(t.spell.key or t.spell.name)) or nil
    b.wash:Hide()
    b.label:Hide()
    local l, bottom, w, h = Num(t:GetLeft()), Num(t:GetBottom()), Num(t:GetWidth()), Num(t:GetHeight())
    if not (l and bottom and w and h) then b:Hide() return end
    local k = (Num(t:GetEffectiveScale()) or 1) / (Num(UIParent:GetEffectiveScale()) or 1)
    local x, y, ww, hh = l * k, bottom * k, w * k, h * k
    if b.x ~= x or b.y ~= y or b.w ~= ww or b.h ~= hh then
        b.x, b.y, b.w, b.h = x, y, ww, hh
        b:ClearAllPoints()
        b:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x, y)
        b:SetSize(ww, hh)
    end
    local strata, level = t:GetFrameStrata(), Num(t:GetFrameLevel())
    if strata and b.strata ~= strata then b.strata = strata; b:SetFrameStrata(strata) end
    if level and b.level ~= level + 5 then b.level = level + 5; b:SetFrameLevel(level + 5) end
    if not b:IsShown() then b:Show() end
end

-- Out of a fight: a button over every row that shows, and none over anything else.
local function Sync()
    if InCombatLockdown() then return end
    local want = M.on and Targets() or {}
    local every = Everyone(want)
    local keep = {}
    for _, t in ipairs(want) do
        local b = covers[t] or table.remove(spare) or NewCover()
        covers[t], keep[t] = b, true
        Cover(b, t, every[tostring(t.spell.key or t.spell.name)])
    end
    for t, b in pairs(covers) do
        if not keep[t] then
            covers[t] = nil
            b.target, b.why = nil, nil
            b:Hide()
            spare[#spare + 1] = b
        end
    end
end

-- In a fight: mark each button with no row for its player and spell under it any more.
local function Mark()
    local rows = Targets()
    for _, b in pairs(covers) do
        local moved = false
        if b.one then moved = RowOf(b, rows) == nil end
        if moved ~= b.moved then
            b.moved = moved
            if moved then
                b.label:SetText(b.whom)
                b.label:Show()
                b.wash:Show()
            else
                b.label:Hide()
                b.wash:Hide()
            end
        end
    end
end

local function Tick(elapsed)
    acc = acc + elapsed
    if acc < EVERY then return end
    acc = 0
    if not M.on and next(covers) == nil then driver:SetScript("OnUpdate", nil) return end      -- off, nothing left to put away
    if InCombatLockdown() then Mark() return end
    stripAcc = stripAcc + EVERY
    if stripAcc >= STRIPS_EVERY then
        stripAcc = 0
        FindStrips()
    end
    Sync()
end

local function OnTick(_, elapsed) Tick(elapsed or 0) end

function M:Init()
    driver = CreateFrame("Frame")
    if M.on then driver:SetScript("OnUpdate", OnTick) end        -- switched off, nothing runs
    for _, e in ipairs({ "PLAYER_REGEN_DISABLED", "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD" }) do
        pcall(driver.RegisterEvent, driver, e)
    end
    driver:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_DISABLED" then          -- the last moment a button can be told anything before the fight
            if M.on then FindStrips() end
            Sync()
        else
            stripAcc = STRIPS_EVERY                        -- look for icons at the next tick
        end
    end)
end

function M:Toggled()
    if driver then driver:SetScript("OnUpdate", OnTick) end     -- on: it runs; off: it runs until the covers are put away
    Sync()
end

local function Shown()
    local n = 0
    for _, b in pairs(covers) do if b.body then n = n + 1 end end
    return n
end

function M:Status()
    if not M.on then return nil end
    if not _G.ForeverCDsWindow then return "ForeverCDs is not loaded" end
    if InCombatLockdown() then return "in a fight: each row keeps the player it had when the fight began" end
    local n = Shown()
    if n == 0 then return "no row of ForeverCDs to click just now" end
    return ("%d %s of ForeverCDs whisper%s on a click"):format(n, n == 1 and "row" or "rows", n == 1 and "s" or "")
end

local function Show()
    ns.say("askcd: " .. (M.on and "on" or "off") .. ", " .. (M:Status() or "no rows are clicked") .. ".")
    local msg, over = Message("Blessing of Protection")
    if msg then
        print("  a click on Blessing of Protection whispers: " .. msg)
    else
        print(("  your words run %d characters past what one whisper carries, so a click whispers nothing"):format(over))
    end
    local way = ShoutWay()
    print(("  asking everyone: %s, with %s; %s"):format(
        BopAll() and "a click on Blessing of Protection, Shift and a click on the rest" or "Shift and a click on any row",
        way == "off" and "no shout" or way == "group" and "a line in raid or party chat" or ("a " .. way),
        BopAll() and "Shift and a click on Blessing of Protection asks the one player" or "a plain click asks the one player"))
    print("  /pt askcd text <words with SPELL> | reset | shout yell|say|group|off | bop all|one")
end

function M:Command(rest)
    rest = rest or ""
    local word, more = rest:match("^(%S*)%s*(.-)%s*$")
    word = word:lower()
    if word == "text" and more ~= "" then
        M.db.text = more
        Sync()
    elseif word == "reset" then
        M.db.text = nil
        Sync()
    elseif word == "shout" then
        local w = more:lower()
        if w == "yell" or w == "say" or w == "group" or w == "off" then
            M.db.shout = w ~= "yell" and w or nil
            Sync()
        end
    elseif word == "bop" then
        local w = more:lower()
        if w == "all" or w == "one" then
            M.db.bop = w == "one" and "one" or nil
            Sync()
        end
    end
    Show()
end

M._test = { Tick = Tick, covers = covers, spare = spare, Whom = Whom, Everyone = Everyone }

M.name = "Ask for a cooldown"
M.group = "combat"
M.desc = "Needs the ForeverCDs add-on. A left click on a ForeverCDs row, or on one of its icons beside a party frame, whispers that player for the spell: \"Blessing of Protection on me please!\". Shift and a click asks everyone with it ready, and yells it too; on Blessing of Protection that is the plain click (Forbearance lets only one land) and Shift asks the one player. It works in dungeons and raids, where the game drops chat sent by addons, because the click runs the whisper as a macro. In a fight each row keeps the player it had when the fight began; one that has moved since says in orange whom it whispers."
M.options = {
    { type = "text", label = "The whisper (SPELL is the spell's name)", letters = 200,
      tip = "What a click whispers. The word SPELL is replaced by the spell's name. Type it and press Enter.",
      get = Words, set = function(text) if text ~= "" then M.db.text = text; Sync() end end },
    { type = "choice", label = "Asking everyone: shout it as", values = SHOUTS,
      tip = "Besides the whispers, the ask for everyone is said aloud: a yell (and its speech bubble), a say, a line in raid or party chat (group), or nothing.",
      get = ShoutWay, set = function(v) M.db.shout = v ~= "yell" and v or nil; Sync() end },
    { type = "toggle", label = "A click on Blessing of Protection asks everyone",
      tip = "Forbearance lets only one Blessing of Protection land, so asking every paladin with it ready costs nothing. Unticked, a click asks the one player and Shift asks everyone, as on other spells.",
      get = BopAll, set = function(v) M.db.bop = (not v) and "one" or nil; Sync() end },
    { type = "button", label = "Say the whisper in chat", tip = "Only you see it: the state, and the whisper as it will be sent.", func = Show },
    { type = "button", label = "Back to the standard words", confirm = true, func = function() M.db.text = nil; Sync() end },
    { type = "note", label = "ForeverCDs lists only the spells ticked in its own settings (/fcds): tick Blessing of Protection there for it to have a row." },
}
