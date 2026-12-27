-- Waylaid crates: fill them a press at a time, materials and all, and hand sealed ones in by talking to
-- Marcy Baker. For anyone earning the Azeroth Commerce Authority's Merchant's Favor.
--
-- Filling. A crate's own tooltip lists what it takes ("Fill the crate with any bundle from the following
-- list: - 40 Runecloth - 20 Thick Leather ..."). The list is read from the tooltip, so a crate added later
-- works too. Using a crate leaves the cursor waiting for the materials to go in, which would still be yours
-- to pick. Using an item needs a click or a key press, so this keeps one button pointed at
-- the next crate the bags can fill and at a stack of what goes in: the game's secure button aims at that
-- stack (`target-bag`, `target-slot`) only when the item it has just used is waiting for one, so each press
-- fills one crate and does nothing more if a crate ever fills without asking. With two or more of a crate's
-- bundles in the bags, the first in the crate's own list goes in, and the tooltip says which. The largest
-- stack is the one aimed at (a check: whether a stack smaller than the bundle is made up from the others).
-- Shift-drag moves the button; a Shift-click fills nothing.
-- The button shows only while Marcy Baker (or Dokimi) is the focus, unless told otherwise, so it is out of the
-- way everywhere else and on characters that never fill a crate.
-- The game drops an NPC from focus out of its sight and may not say so, so while there are
-- crates in the bags the focus is looked at every two seconds. Hidden, its key does nothing either.
-- The bags are read on every change only while an empty crate is in them; otherwise once at login, on coming
-- to rest, on closing the mailbox, the bank or a trade, and when chat says a crate was looted.
--
-- Handing in. Marcy Baker takes sealed crates as repeatable quests: "A Sealed Crate" (91899 to 91902 and
-- 91904 to 91907, by tier and quality) and "Crate Return" (93862, a crate sent back with a Forged Delivery
-- Receipt). Dokimi, the Horde's quartermaster, takes the same quests. Opening her window accepts and
-- completes each one in turn while Shift is up; hold Shift to talk to her as usual. A quest that offers a
-- choice of reward is left for you.
--
-- Still to be confirmed in game: the crate quests' own steps (whether her window comes back after each one, or
-- each crate needs a word with her) and the names a filled crate goes by (Sealed Apprentice Crate and so on).
--
--     /pt crates          what the bags can fill now, and what is sealed
--     /pt crates reset    the button back to the middle of the screen
--     /pt crates where focus | redridge | always    where the button shows (focus: Marcy Baker as your focus)
--     key binding          Options, Keybindings, AddOns: Fill the next Waylaid crate

local ADDON, ns = ...
local M = ns.Module("crates", "Waylaid crates: a button fills them one press at a time, Marcy Baker takes sealed ones as you talk to her")

local plain = ns.plain
local BUTTON = "PocketTweaksCrateFill"
local CRATE = "Waylaid Crate:"                       -- an empty crate's name starts so
local SEALED = "^Sealed .+ Crate$"                   -- a filled one's: Sealed Apprentice Crate and the like
local QUESTS = { [91899] = true, [91900] = true, [91901] = true, [91902] = true,
                 [91904] = true, [91905] = true, [91906] = true, [91907] = true, [93862] = true }
local DESKS = { [256390] = "Marcy Baker", [256386] = "Dokimi" }
local WHERE = { "focus", "redridge", "always" }
local WHERE_WORDS = { focus = "only while Marcy Baker is your focus", redridge = "only in Redridge Mountains", always = "everywhere" }
local REDRIDGE, REDRIDGE_MAP = "Redridge Mountains", 1433
local LOOK = 2                       -- seconds between looks at the focus, while there are crates to fill
local DEFAULTS = { button = true, turnin = true, where = "focus" }
local PER_VISIT = 60                 -- quests one visit may step through, so a loop can never run away
local TIP_TRIES = 5                  -- seconds to wait for a crate's tooltip to arrive from the server

local bundles = {}                   -- crate item ID -> { { n, name }, ... }, read once from its tooltip
local button, pending, tries = nil, false, 0
local ev, watching = nil, false      -- every change to the bags is watched only while an empty crate is held
local visit = { at = -100, steps = 0, done = 0 }
local stats = { handed = 0 }
local survey = { ready = {}, fills = 0, crates = 0, sealed = 0 }
local wasHere, looking = nil, false  -- whether the button was wanted here at the last refresh; a look is on its way

local function Strip(text)
    return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

-- The bundles in a crate's tooltip text, or nil when the text holds no list.
local function Parse(text)
    if type(text) ~= "string" then return nil end
    text = Strip(text)
    local at = text:find("following list", 1, true)
    if not at then return nil end
    local list = {}
    for qty, name in text:sub(at):gmatch("%-%s*(%d+)%s+([^\n]+)") do
        name = name:gsub("%s+$", ""):gsub("%.$", "")
        list[#list + 1] = { n = tonumber(qty), name = name }
    end
    return #list > 0 and list or nil
end

local function LineText(line)
    if type(line) ~= "table" then return nil end
    local t = line.leftText
    if t == nil and type(line.args) == "table" then
        for _, a in ipairs(line.args) do
            if type(a) == "table" and a.field == "leftText" then t = a.stringVal end
        end
    end
    return type(t) == "string" and plain(t) and t or nil
end

local function BundlesOf(bag, slot, id)
    if bundles[id] then return bundles[id] end
    local get = C_TooltipInfo and C_TooltipInfo.GetBagItem
    if not get then return nil end
    local ok, data = pcall(get, bag, slot)
    if not ok or type(data) ~= "table" or type(data.lines) ~= "table" then return nil end
    local parts = {}
    for _, line in ipairs(data.lines) do
        local t = LineText(line)
        if t then parts[#parts + 1] = t end
    end
    bundles[id] = Parse(table.concat(parts, "\n"))
    return bundles[id]
end

local function NameOf(info)
    local name = info.itemName
    if not (type(name) == "string" and plain(name)) then
        local get = C_Item and C_Item.GetItemNameByID
        name = get and get(info.itemID)
    end
    if not (type(name) == "string" and plain(name)) and type(info.hyperlink) == "string" and plain(info.hyperlink) then
        name = info.hyperlink:match("|h%[(.-)%]|h")
    end
    return type(name) == "string" and name ~= "" and name or nil
end

-- Reads the bags: what each crate could take now, and how many crates the bags can fill one after another
-- (taking each crate's first bundle in hand, in the order its tooltip lists them). Each bundle that can go
-- in carries the bag and slot of the largest stack of it.
local function Survey()
    local counts, crates, sealed, unread = {}, {}, 0, false
    local biggest = {}                                   -- name -> the largest stack of it
    local last = NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
    local C = C_Container
    for bag = 0, last do
        local slots = C and C.GetContainerNumSlots and C.GetContainerNumSlots(bag) or 0
        for slot = 1, (plain(slots) and slots or 0) do
            local info = C.GetContainerItemInfo(bag, slot)
            if type(info) == "table" and plain(info.itemID) and info.itemID then
                local name = NameOf(info)
                local n = (plain(info.stackCount) and info.stackCount) or 1
                if name then
                    counts[name] = (counts[name] or 0) + n
                    if not biggest[name] or n > biggest[name].n then biggest[name] = { bag = bag, slot = slot, n = n } end
                    if name:sub(1, #CRATE) == CRATE then
                        crates[#crates + 1] = { bag = bag, slot = slot, id = info.itemID, name = name, count = n }
                    elseif name:match(SEALED) then
                        sealed = sealed + n
                    end
                end
            end
        end
    end
    local ready, byId, left, fills = {}, {}, {}, 0
    for k, v in pairs(counts) do left[k] = v end
    for _, c in ipairs(crates) do
        local list = BundlesOf(c.bag, c.slot, c.id)
        if not list then unread = true end
        local can = {}
        for _, b in ipairs(list or {}) do
            if (counts[b.name] or 0) >= b.n then
                local at = biggest[b.name]
                can[#can + 1] = { n = b.n, name = b.name, have = counts[b.name], bag = at.bag, slot = at.slot }
            end
        end
        if #can > 0 then
            local r = byId[c.id]
            if not r then
                r = { id = c.id, name = c.name, count = 0, can = can, all = list }
                byId[c.id] = r
                ready[#ready + 1] = r
            end
            r.count = r.count + c.count
        end
        for _ = 1, c.count do                            -- one crate after another, as the bags run down
            for _, b in ipairs(list or {}) do
                if (left[b.name] or 0) >= b.n then
                    left[b.name] = left[b.name] - b.n
                    fills = fills + 1
                    break
                end
            end
        end
    end
    local total = 0
    for _, c in ipairs(crates) do total = total + c.count end
    survey = { ready = ready, fills = fills, crates = total, sealed = sealed }
    return survey, unread
end

local function Icon(id)
    local get = C_Item and C_Item.GetItemIconByID
    return (get and get(id)) or 134400
end

local function Place(b)
    b:ClearAllPoints()
    if type(M.db.x) == "number" and type(M.db.y) == "number" then
        b:SetPoint("CENTER", UIParent, "BOTTOMLEFT", M.db.x, M.db.y)
    else
        b:SetPoint("CENTER", UIParent, "CENTER", 0, -160)
    end
end

local function Tip(self)
    local GT = GameTooltip
    if not GT then return end
    GT:SetOwner(self, "ANCHOR_RIGHT")
    GT:AddLine("Fill a Waylaid crate")
    local r = survey.ready[1]
    if r then
        GT:AddLine(r.name, 1, 1, 1)
        GT:AddLine(("Puts in %d %s (you have %d)"):format(r.can[1].n, r.can[1].name, r.can[1].have), 1, 1, 1)
        if #r.can > 1 then
            GT:AddLine("It could take these instead:", 1, 1, 1)
            for i = 2, #r.can do
                local b = r.can[i]
                GT:AddLine(("  %d %s (you have %d)"):format(b.n, b.name, b.have), 1, 1, 1)
            end
            GT:AddLine("The first in the crate's list goes in. Bank it to keep it.", 0.6, 0.6, 0.6)
        end
    end
    GT:AddLine(("%d %s can be filled now"):format(survey.fills, survey.fills == 1 and "crate" or "crates"))
    GT:AddLine("Shift-drag to move it. A key for it: Options, Keybindings, AddOns.", 0.6, 0.6, 0.6)
    GT:Show()
end

local function Button()
    if button then return button end
    local ok, b = pcall(CreateFrame, "Button", BUTTON, UIParent, "SecureActionButtonTemplate")
    if not ok or not b then return nil end
    b:SetSize(40, 40)
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetAttribute("useOnKeyDown", false)            -- acts on the key's release only, so a press fills one crate
    b:SetAttribute("type1", "item")
    b:SetAttribute("shift-type1", "none")            -- no such action: a Shift-click or Shift-drag fills nothing
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    b.count:SetPoint("BOTTOMRIGHT", -2, 2)
    b:SetMovable(true)
    b:SetClampedToScreen(true)
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnDragStart", function(self)
        if IsShiftKeyDown() and not InCombatLockdown() then self:StartMoving() end
    end)
    b:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local x, y = self:GetCenter()
        if type(x) == "number" and type(y) == "number" then M.db.x, M.db.y = x, y end
    end)
    b:SetScript("OnEnter", Tip)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    Place(b)
    b:Hide()
    button = b
    return b
end

-- The bags change all the time while looting, so they are read on each change only while an empty crate is
-- held and the button is wanted. Otherwise they are read once at login, on coming to rest, on closing the
-- mailbox, the bank or a trade, and when a crate is looted.
local function Watch(on)
    on = on and true or false
    if not ev or on == watching then return end
    watching = on
    if on then pcall(ev.RegisterEvent, ev, "BAG_UPDATE_DELAYED") else ev:UnregisterEvent("BAG_UPDATE_DELAYED") end
end

-- The NPC a unit is, when she takes crates.
local function DeskOf(unit)
    local guid = UnitGUID(unit)
    if not plain(guid) or type(guid) ~= "string" then return nil end
    local id = tonumber(guid:match("^%a+%-%d+%-%d+%-%d+%-%d+%-(%d+)"))
    return id and DESKS[id]
end

local function Where()
    return WHERE_WORDS[M.db.where] and M.db.where or "focus"
end

local function InRedridge()
    local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    if plain(map) and map == REDRIDGE_MAP then return true end
    local zone = GetRealZoneText and GetRealZoneText()
    return plain(zone) and zone == REDRIDGE
end

-- Whether this is a place to show the button.
local function Here()
    local w = Where()
    if w == "always" then return true end
    if w == "redridge" then return InRedridge() end
    return DeskOf("focus") ~= nil
end

local Refresh
local function Look()
    if looking or not (M.on and M.db.button and survey.crates > 0 and Where() ~= "always") then return end
    looking = true
    C_Timer.After(LOOK, function()
        looking = false
        if Here() ~= wasHere then Refresh() end
        Look()
    end)
end

function Refresh()
    if InCombatLockdown() then pending = true return end
    pending = false
    if not M.on then                                 -- switched off: the bags are not read, and the button is put away
        Watch(false)
        local b = Button()
        if b then
            b:SetAttribute("item", nil)
            b:SetAttribute("target-bag", nil)
            b:SetAttribute("target-slot", nil)
            b:Hide()
        end
        return
    end
    local s, unread = Survey()
    local here = Here()
    wasHere = here
    Watch(M.on and M.db.button and here and s.crates > 0)
    Look()
    if unread and tries < TIP_TRIES then             -- a tooltip not yet sent by the server: look again shortly
        tries = tries + 1
        C_Timer.After(1, Refresh)
    elseif not unread then
        tries = 0
    end
    local b = Button()
    if not b then return end
    local first = s.ready[1]
    if M.on and M.db.button and here and first then
        b:SetAttribute("item", "item:" .. first.id)
        b:SetAttribute("target-bag", first.can[1].bag)   -- used only while the crate waits for its materials
        b:SetAttribute("target-slot", first.can[1].slot)
        b.icon:SetTexture(Icon(first.id))
        b.count:SetText(tostring(s.fills))
        b:Show()
    else
        b:SetAttribute("item", nil)
        b:SetAttribute("target-bag", nil)
        b:SetAttribute("target-slot", nil)
        b:Hide()
    end
end

local queued = false
local function Soon()
    if queued then return end
    queued = true
    C_Timer.After(0.2, function() queued = false; Refresh() end)
end

local function Acting()
    return M.on and M.db.turnin and not IsShiftKeyDown() and DeskOf("npc") ~= nil
end

local function Step()
    if visit.steps >= PER_VISIT then return false end
    visit.steps, visit.at = visit.steps + 1, GetTime()
    return true
end

local function OnGossip()
    if not Acting() then return end
    if GetTime() - visit.at > 30 then visit.steps = 0 end
    local G = C_GossipInfo
    if not G then return end
    for _, q in ipairs((G.GetActiveQuests and G.GetActiveQuests()) or {}) do
        if type(q) == "table" and QUESTS[q.questID] and q.isComplete and Step() then G.SelectActiveQuest(q.questID) return end
    end
    for _, q in ipairs((G.GetAvailableQuests and G.GetAvailableQuests()) or {}) do
        if type(q) == "table" and QUESTS[q.questID] and Step() then G.SelectAvailableQuest(q.questID) return end
    end
end

-- The older kind of quest window, a list of quests with no gossip.
local function OnGreeting()
    if not Acting() then return end
    if GetTime() - visit.at > 30 then visit.steps = 0 end
    for i = 1, (GetNumActiveQuests and GetNumActiveQuests() or 0) do
        local id = GetActiveQuestID and GetActiveQuestID(i)
        local _, done = GetActiveTitle(i)
        if QUESTS[id] and done and Step() then SelectActiveQuest(i) return end
    end
    for i = 1, (GetNumAvailableQuests and GetNumAvailableQuests() or 0) do
        local id = GetAvailableQuestInfo and select(5, GetAvailableQuestInfo(i))
        if QUESTS[id] and Step() then SelectAvailableQuest(i) return end
    end
end

local function Ours()
    return Acting() and QUESTS[GetQuestID and GetQuestID()] == true
end

local function Said()
    if visit.done == 0 then return end
    ns.say(("crates: handed in %d sealed %s."):format(visit.done, visit.done == 1 and "crate" or "crates"))
    visit.done = 0
end

local function OnTurnedIn(id)
    if not QUESTS[id] then return end
    stats.handed = stats.handed + 1
    visit.done = visit.done + 1
    C_Timer.After(3, function() if GetTime() - visit.at >= 2.9 then Said() end end)
end

function M:Init()
    for k, v in pairs(DEFAULTS) do
        if type(M.db[k]) ~= type(v) then M.db[k] = v end
    end
    _G["BINDING_NAME_CLICK " .. BUTTON .. ":LeftButton"] = "Fill the next Waylaid crate"
    Button()
    ev = CreateFrame("Frame")
    for _, name in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_UPDATE_RESTING", "PLAYER_REGEN_ENABLED",
                            "MAIL_CLOSED", "BANKFRAME_CLOSED", "TRADE_CLOSED", "CHAT_MSG_LOOT",
                            "GOSSIP_SHOW", "QUEST_GREETING", "QUEST_DETAIL", "QUEST_PROGRESS", "QUEST_COMPLETE",
                            "QUEST_TURNED_IN", "PLAYER_FOCUS_CHANGED", "ZONE_CHANGED_NEW_AREA" }) do
        pcall(ev.RegisterEvent, ev, name)
    end
    ev:SetScript("OnEvent", function(_, event, ...)
        local ok, err = true, nil
        if not M.on and not (event == "PLAYER_REGEN_ENABLED" and pending) then return end      -- switched off, nothing runs
        if event == "CHAT_MSG_LOOT" then
            local msg = ...
            if type(msg) == "string" and plain(msg) and msg:find(CRATE, 1, true) then Soon() end
        elseif event == "GOSSIP_SHOW" then ok, err = pcall(OnGossip)
        elseif event == "QUEST_GREETING" then ok, err = pcall(OnGreeting)
        elseif event == "QUEST_DETAIL" then
            if Ours() then ok, err = pcall(AcceptQuest) end
        elseif event == "QUEST_PROGRESS" then
            if Ours() and IsQuestCompletable() then ok, err = pcall(CompleteQuest) end
        elseif event == "QUEST_COMPLETE" then
            if Ours() then
                local n = GetNumQuestChoices() or 0
                if n <= 1 then ok, err = pcall(GetQuestReward, n) end
            end
        elseif event == "QUEST_TURNED_IN" then ok, err = pcall(OnTurnedIn, (...))
        elseif event == "PLAYER_REGEN_ENABLED" then
            if pending then Refresh() end
        elseif event == "PLAYER_FOCUS_CHANGED" or event == "ZONE_CHANGED_NEW_AREA" then
            if M.on and M.db.button and Here() ~= wasHere then Soon() end
        else
            Soon()
        end
        if not ok then M.err = tostring(err) end
    end)
    if IsLoggedIn and IsLoggedIn() then Soon() end
end

function M:Toggled() Refresh() end

function M:Status()
    local s = survey
    local parts = { ("%d %s in your bags, %d can be filled now"):format(s.crates, s.crates == 1 and "crate" or "crates", s.fills),
                    ("%d sealed to hand in"):format(s.sealed),
                    ("%d handed in this session"):format(stats.handed) }
    if not M.db.button then parts[#parts + 1] = "the button is switched off"
    elseif not Here() then parts[#parts + 1] = "the button shows " .. WHERE_WORDS[Where()] end
    if not M.db.turnin then parts[#parts + 1] = "handing in is switched off" end
    return table.concat(parts, "; ")
end

function M:Command(rest)
    local word, arg = (rest or ""):lower():match("^%s*(%S*)%s*(%S*)")
    if word == "where" then
        if not WHERE_WORDS[arg] then ns.say("crates: /pt crates where focus | redridge | always. The button shows " .. WHERE_WORDS[Where()] .. ".") return end
        M.db.where = arg
        Refresh()
        ns.say("crates: the button shows " .. WHERE_WORDS[arg] .. ".")
        return
    end
    if word == "reset" then
        M.db.x, M.db.y = nil, nil
        if button and not InCombatLockdown() then Place(button) end
        ns.say("crates: the button is back in the middle of the screen.")
        return
    end
    if not InCombatLockdown() then Refresh() end
    ns.say("crates: " .. M:Status() .. ".")
    for _, r in ipairs(survey.ready) do
        local can = {}
        for _, b in ipairs(r.can) do can[#can + 1] = ("%d %s"):format(b.n, b.name) end
        print(("  %d x %s: %s"):format(r.count, r.name:sub(#CRATE + 2), table.concat(can, " or ")))
    end
end

M.name = "Waylaid crates"
M.desc = "A button that fills the next Waylaid crate your bags can fill, one press a crate with the materials picked for you, and its tooltip saying what goes in. It shows only while Marcy Baker is your focus, unless you pick somewhere else below. Talking to Marcy Baker hands in every sealed crate (hold Shift to talk to her as usual). A key for the button: Options, Keybindings, AddOns."
local function Toggle(key, label, tip)
    return { type = "toggle", label = label, tip = tip, get = function() return M.db[key] end,
             set = function(v) M.db[key] = v and true or false; if key == "button" then Refresh() end end }
end
M.options = {
    Toggle("button", "Show a button that fills the next crate", "It shows while your bags can fill a crate, and each press fills one, materials and all. Shift-drag to move it."),
    { type = "choice", label = "Show it", values = WHERE,
      tip = "focus: only while Marcy Baker, who takes the crates, is your focus. redridge: anywhere in Redridge Mountains. always: everywhere.",
      get = Where, set = function(v) M.db.where = v; Refresh() end },
    Toggle("turnin", "Hand sealed crates in at Marcy Baker", "Talking to her accepts and completes each sealed crate. Hold Shift to talk to her as usual."),
    { type = "button", label = "List what your bags can fill", func = function() M:Command("") end },
    { type = "button", label = "Put the button back in the middle", func = function() M:Command("reset") end },
    { type = "note", label = "With two of a crate's bundles in your bags, the first in the crate's list goes in. Bank what you want to keep." },
}

M._test = { Parse = Parse, bundles = bundles, stats = stats, visit = visit, Survey = Survey, Watching = function() return watching end }
