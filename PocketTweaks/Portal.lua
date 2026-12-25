-- Portal timer: says when you can safely leave a group after casting a portal.
--
-- A mage's portal only takes the people in the mage's own group, and it stands for a minute. Leave the group
-- while it is still there and whoever has not stepped through yet is left behind. So after a portal is cast
-- a small line counts the minute down while you are in a group, and when the portal has gone it turns green
-- and says you can leave, with a soft sound and one line in chat.
--
-- A portal is known by its name ("Portal: Stormwind"), so any portal Forever adds counts; the six Classic
-- ones are also known by number, for a client that will not give a spell's name. Nothing shows for a portal
-- cast on your own. A right-click on the line puts it away.
--
--     /pt portal             the state
--     /pt portal 60          how many seconds a portal stands (60 unless set; 10 to 600)
--     /pt portal sound off   no sound when it has gone (on brings it back)
--     /pt portal y -365      where the line sits, from the top of the screen
--     /pt portal test        ten seconds of it, grouped or not, to see where it sits

local _, ns = ...
local M = ns.Module("portal", "Says when a portal you cast has gone, so you can leave the group")

local LASTS, DONE_FOR, DEFAULT_Y, SOUND = 60, 10, -365, 878       -- 878: the quest list's soft "complete"
local KNOWN = { [10059] = "Stormwind", [11416] = "Ironforge", [11419] = "Darnassus",
                [11417] = "Orgrimmar", [11418] = "Undercity", [11420] = "Thunder Bluff" }
local line, label, shown
local where, untilAt, doneAt, forced            -- the portal's place; when it goes; when it went; a test, shown ungrouped
local run = 0                                   -- a newer portal, or putting the line away, stops the older ticks

local function Lasts()
    local n = tonumber(M.db.lasts)
    return n and n >= 10 and n <= 600 and n or LASTS
end

local function Grouped()
    return forced or (IsInGroup and IsInGroup()) and true or false
end

-- where a spell's portal leads, or nil when it is no portal
local function PortalOf(spellID)
    if spellID == nil or not ns.plain(spellID) then return nil end
    local get = (C_Spell and C_Spell.GetSpellName) or GetSpellInfo
    local ok, name = pcall(get, spellID)
    if ok and type(name) == "string" and ns.plain(name) then local to = name:match("^Portal: (.+)$"); if to then return to end end
    return KNOWN[spellID]      -- by number where the name is in another language
end

local function State(now)
    if untilAt and now < untilAt then return "open", untilAt - now end
    if doneAt and now < doneAt + DONE_FOR then return "gone" end
end

local function Text(state, left)
    if state == "open" then
        left = math.ceil(left - 0.001)
        return ("Portal to %s: %d:%02d left. Stay in the group."):format(where, math.floor(left / 60), left % 60)
    end
    return ("The portal to %s has gone: you can leave the group."):format(where)
end

local Stop

-- Its usual place, for the column of lines that make room for each other; none once you have set your own.
local function Home() return not tonumber(M.db.y) and DEFAULT_Y or nil end

local function Place()
    if not line then return end
    line:ClearAllPoints()
    line:SetPoint("TOP", UIParent, "TOP", 0, tonumber(M.db.y) or DEFAULT_Y)
    ns.Stack("top", line, Home)
end

local function BuildLine()
    if line then return end
    line = CreateFrame("Button", "PocketTweaksPortal", UIParent)
    line:SetSize(360, 22)
    line:SetFrameStrata("HIGH")
    line:RegisterForClicks("AnyUp")
    Place()
    label = line:CreateFontString(nil, "OVERLAY")
    label:SetFont(STANDARD_TEXT_FONT, 16, "OUTLINE")
    label:SetPoint("TOP", line, "TOP", 0, 0)
    line:SetScript("OnClick", function(_, button) if button == "RightButton" then Stop() end end)
    line:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Portal timer")
        GameTooltip:AddLine("A portal only takes people in your group. Right-click to put this away.", 0.85, 0.85, 0.85, true)
        GameTooltip:Show()
    end)
    line:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    line:Hide()
end

local function Draw()
    local state, left = nil, nil
    if M.on and where and Grouped() then state, left = State(GetTime()) end
    shown = state and Text(state, left) or nil
    if not shown then
        if line then line:Hide() end
        return
    end
    BuildLine()
    label:SetText(shown)
    if state == "open" then label:SetTextColor(1, 0.82, 0.2) else label:SetTextColor(0.35, 0.9, 0.4) end
    line:SetWidth(math.max(360, (label:GetStringWidth() or 340) + 20))
    line:Show()
end

function Stop()
    run = run + 1
    where, untilAt, doneAt, forced = nil, nil, nil, nil
    Draw()
end

local function Tick(token)
    if token ~= run then return end
    local now = GetTime()
    if untilAt and now >= untilAt - 0.001 then
        untilAt, doneAt = nil, now
        if M.on and Grouped() then
            if M.db.sound ~= false then pcall(PlaySound, (SOUNDKIT and SOUNDKIT.IG_QUEST_LIST_COMPLETE) or SOUND, "Master") end
            ns.say("portal: the portal to " .. where .. " has gone, so you can leave the group.")
        end
        Draw()
        C_Timer.After(DONE_FOR, function() if token == run then Stop() end end)
        return
    end
    Draw()
    C_Timer.After(math.max(0.05, math.min(1, untilAt - now)), function() Tick(token) end)
end

local function Start(to, seconds, test)
    run = run + 1
    where, untilAt, doneAt, forced = to, GetTime() + (seconds or Lasts()), nil, test or nil
    Tick(run)
end

function M:Init()
    local ev = CreateFrame("Frame")
    if not pcall(ev.RegisterUnitEvent, ev, "UNIT_SPELLCAST_SUCCEEDED", "player") then pcall(ev.RegisterEvent, ev, "UNIT_SPELLCAST_SUCCEEDED") end
    for _, name in ipairs({ "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD" }) do pcall(ev.RegisterEvent, ev, name) end
    ev:SetScript("OnEvent", function(_, event, unit, _, spellID)
        if event == "UNIT_SPELLCAST_SUCCEEDED" then
            if not M.on or not ns.plain(unit) or unit ~= "player" then return end
            local ok, to = pcall(PortalOf, spellID)
            if ok and to then Start(to) end
        elseif where then
            Draw()                -- joined or left a group, or a loading screen, with a portal standing
        end
    end)
end

function M:Toggled()
    if not M.on then Stop() end
end

function M:Status()
    if not M.on then return nil end
    local state, left = nil, nil
    if where then state, left = State(GetTime()) end
    if state == "open" then
        left = math.ceil(left - 0.001)
        return ("the portal to %s has %d:%02d left%s"):format(where, math.floor(left / 60), left % 60, Grouped() and "" or " (you are in no group, so nothing shows)")
    elseif state == "gone" then
        return "the portal to " .. where .. " has gone"
    end
    return ("waits for you to cast a portal in a group; a portal stands for %d seconds"):format(Lasts())
end

function M:Command(rest)
    rest = rest or ""
    local word, more = rest:match("^(%S*)%s*(.-)%s*$")
    word = word:lower()
    local n = tonumber(word)
    if n then
        if n >= 10 and n <= 600 then
            M.db.lasts = n ~= LASTS and math.floor(n) or nil
        else
            ns.say("portal: between 10 and 600 seconds.")
        end
    elseif word == "sound" and (more == "on" or more == "off") then
        if more == "on" then M.db.sound = nil else M.db.sound = false end
    elseif word == "y" and tonumber(more) then
        M.db.y = tonumber(more) ~= DEFAULT_Y and tonumber(more) or nil
        Place()
    elseif word == "test" then
        Start("Stormwind", 10, true)
    end
    ns.say("portal: " .. (M.on and "on" or "off") .. (M.on and (", " .. M:Status()) or "") .. ".")
    print("  the sound when it has gone is " .. (M.db.sound ~= false and "on" or "off") .. "; /pt portal 60 | sound on | sound off | y " .. DEFAULT_Y .. " | test")
end

M._test = { Shown = function() return shown end }
M.name = "Portal timer"
M.group = "world"
M.desc = "A portal only takes the people in your group, and it stands for a minute. After you cast one in a group, a small line counts that minute down, then turns green and says you can leave the group, with a soft sound and a line in chat. A right-click on the line puts it away."
M.options = {
    { type = "number", label = "Seconds a portal stands", tip = "60 on Classic. Change it if Forever's portals turn out to last longer or shorter.",
      get = Lasts, set = function(n) n = tonumber(n); if n and n >= 10 and n <= 600 then M.db.lasts = n ~= LASTS and math.floor(n) or nil end end },
    { type = "toggle", label = "A sound when the portal has gone", get = function() return M.db.sound ~= false end, set = function(on) if on then M.db.sound = nil else M.db.sound = false end end },
    { type = "button", label = "Show it for ten seconds", tip = "A test, grouped or not, to see where the line sits.", func = function() Start("Stormwind", 10, true) end },
    { type = "note", label = "The line sits under the other reminders. /pt portal y -365 moves it up or down, counted from the top of the screen." },
}
