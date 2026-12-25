-- Runecloth hand-in: the runecloth quest in Stormwind handed in for you, for the long road to exalted (some 377
-- hand-ins of twenty for a human's horse).
--
-- Talk to Clavicus Knavingham in Stormwind with runecloth in your bags and the whole hand-in is done for you: the
-- quest is picked, continued and completed. It knows the two runecloth quests by number (the first sixty, then
-- twenty at a time) and touches no other quest. Hold Shift as you talk to him and it keeps out of the way. It
-- stops by itself when the cloth runs out and when Stormwind is exalted. What twenty earns is fifty until the first
-- visit says otherwise (some characters earn a tenth more reputation), and each character keeps its own.
--
-- An addon may not start a conversation, so each hand-in wants one press of yours. While you are at it, the mouse
-- wheel is the key: a notch either way talks to whoever is under the pointer, or failing that to whoever the
-- game's interact key would pick. The wheel goes back to what it was once the cloth is gone, when a fight starts,
-- or after twenty seconds with nothing handed in.
--
--     /pt cloth              the state: the cloth held, and what is left to exalted
--     /pt cloth wheel off    leave the mouse wheel alone (on brings it back)

local _, ns = ...
local M = ns.Module("cloth", "Hands runecloth in for Stormwind reputation when you talk to the cloth collector")

local RUNECLOTH, STORMWIND, EXALTED, STACK = 14047, 72, 42000, 20
local NEEDS = { [7795] = 60, [7796] = STACK }         -- A Donation of Runecloth, Additional Runecloth: the cloth each takes
local EARNS = 50                                      -- reputation for twenty, until a visit has shown what it is
local KEYS, AGAIN, IDLE = { "MOUSEWHEELUP", "MOUSEWHEELDOWN" }, "INTERACTMOUSEOVER", 20
local owner, bound, visit                             -- the wheel's holder; whether it holds it; the cloth and the standing as a visit began
local run = 0                                         -- a newer hand-in stops the older idle timer

local function Commas(n)
    local s = tostring(math.floor(n + 0.5))
    local more
    repeat s, more = s:gsub("^(%d+)(%d%d%d)", "%1,%2") until more == 0
    return s
end

local function Held()
    local get = (C_Item and C_Item.GetItemCount) or GetItemCount
    if type(get) ~= "function" then return 0 end
    local ok, n = pcall(get, RUNECLOTH)
    return ok and ns.plain(n) and tonumber(n) or 0
end

-- the reputation left to exalted: 0 once there, nil when the game will not say
local function Left()
    local get = C_Reputation and C_Reputation.GetFactionDataByID
    if type(get) ~= "function" then return nil end
    local ok, d = pcall(get, STORMWIND)
    if not ok or type(d) ~= "table" then return nil end
    local now = d.currentStanding
    if not ns.plain(now) or type(now) ~= "number" then return nil end
    return math.max(0, EXALTED - now)
end

local function Fighting() return InCombatLockdown and InCombatLockdown() and true or false end

-- what twenty runecloth earns this character
local function Rates()
    if type(M.db.earns) ~= "table" then M.db.earns = {} end
    return M.db.earns, (UnitGUID and UnitGUID("player")) or "?"
end

local function Earns()
    local rates, me = Rates()
    return tonumber(rates[me]) or EARNS
end

-- Learnt from a visit: the reputation gained over the cloth given. Out of reason (cloth fetched from the mail in
-- the middle, say) it is passed over.
local function Learn(gained, given)
    local per = math.floor(gained / given * STACK + 0.5)
    if per < 40 or per > 80 then return end
    local rates, me = Rates()
    rates[me] = per ~= EARNS and per or nil
end

-- the runecloth it takes to cover so much reputation, in whole hand-ins
local function ClothFor(left) return math.ceil(left / Earns()) * STACK end

local function Takes(questID)
    if not M.on or not ns.plain(questID) then return false end
    local need = NEEDS[questID]
    if not need or Held() < need or Left() == 0 then return false end
    return not (IsShiftKeyDown and IsShiftKeyDown())
end

local function FreeWheel()
    if not bound or Fighting() then return end
    bound = nil
    pcall(ClearOverrideBindings, owner)
end

local function ToGo(left)
    if left == 0 then return "Stormwind is exalted." end
    return ("%s to exalted: %s more runecloth."):format(Commas(left), Commas(ClothFor(left)))
end

local function Finish()
    run = run + 1
    FreeWheel()
    local v = visit
    visit = nil
    local given = v and v.cloth - Held() or 0
    if given <= 0 then return end
    local left = Left()
    local line = ("cloth: %s runecloth handed in"):format(Commas(given))
    if left and v.left and v.left > left then
        line = line .. (" for %s reputation"):format(Commas(v.left - left))
        if left > 0 then Learn(v.left - left, given) end
    end
    ns.say(line .. "." .. (left and (" " .. ToGo(left)) or ""))
end

-- A hand-in is under way: note where things stood, take the wheel, and wait for the next one.
local function Busy()
    visit = visit or { cloth = Held(), left = Left() }
    run = run + 1
    local mine = run
    C_Timer.After(IDLE, function() if mine == run then Finish() end end)
    if bound or M.db.wheel == false or Fighting() or not SetOverrideBinding then return end
    owner = owner or CreateFrame("Frame")
    for _, key in ipairs(KEYS) do pcall(SetOverrideBinding, owner, true, key, AGAIN) end
    bound = true
end

local function FromGossip()
    local g = C_GossipInfo
    if not g then return end
    for _, way in ipairs({ { g.GetActiveQuests, g.SelectActiveQuest }, { g.GetAvailableQuests, g.SelectAvailableQuest } }) do
        for _, q in ipairs(way[1] and way[1]() or {}) do
            if Takes(q.questID) then
                Busy()
                way[2](q.questID)
                return
            end
        end
    end
end

-- The plainer list of quests, from somebody with nothing else to say.
local function FromGreeting()
    for i = 1, GetNumActiveQuests and GetNumActiveQuests() or 0 do
        if GetActiveQuestID and Takes(GetActiveQuestID(i)) then
            Busy()
            SelectActiveQuest(i)
            return
        end
    end
    for i = 1, GetNumAvailableQuests and GetNumAvailableQuests() or 0 do
        if GetAvailableQuestInfo and Takes((select(5, GetAvailableQuestInfo(i)))) then
            Busy()
            SelectAvailableQuest(i)
            return
        end
    end
end

local DO = {
    GOSSIP_SHOW = FromGossip,
    QUEST_GREETING = FromGreeting,
    QUEST_DETAIL = function()
        if Takes(GetQuestID()) then Busy(); AcceptQuest() end
    end,
    QUEST_PROGRESS = function()
        if Takes(GetQuestID()) and IsQuestCompletable() then Busy(); CompleteQuest() end
    end,
    QUEST_COMPLETE = function()
        local choices = GetNumQuestChoices()
        if choices <= 1 and Takes(GetQuestID()) then Busy(); GetQuestReward(choices) end
    end,
    QUEST_FINISHED = function()                       -- the window has closed: is there anything left to hand in?
        if not visit then return end
        C_Timer.After(1, function() if visit and (Held() < STACK or Left() == 0) then Finish() end end)
    end,
    PLAYER_REGEN_DISABLED = function() if visit then Finish() end end,       -- the last moment the wheel can be given back
    PLAYER_REGEN_ENABLED = function() if not visit then FreeWheel() end end,
    PLAYER_ENTERING_WORLD = function() if visit then Finish() end end,
}

function M:Init()
    local ev = CreateFrame("Frame")
    for event in pairs(DO) do pcall(ev.RegisterEvent, ev, event) end
    ev:SetScript("OnEvent", function(_, event) DO[event]() end)
end

function M:Toggled()
    if not M.on then Finish() end
end

function M:Status()
    if not M.on then return nil end
    local left = Left()
    if left == 0 then return "Stormwind is exalted, so nothing is handed in" end
    local line = ("%s runecloth in your bags"):format(Commas(Held()))
    if left then line = line .. ("; %s to exalted, which takes %s"):format(Commas(left), Commas(ClothFor(left))) end
    return line
end

local function SetWheel(on)
    if on then M.db.wheel = nil else M.db.wheel = false; FreeWheel() end
end

function M:Command(rest)
    local word, more = (rest or ""):lower():match("^(%S*)%s*(.-)%s*$")
    if word == "wheel" and (more == "on" or more == "off") then SetWheel(more == "on") end
    ns.say("cloth: " .. (M.on and "on" or "off") .. (M.on and (", " .. M:Status()) or "") .. ".")
    print("  the mouse wheel talks to him again while you hand cloth in: " .. (M.db.wheel ~= false and "on" or "off") .. "; /pt cloth wheel on | wheel off")
end

M.name = "Runecloth hand-in (Stormwind)"
M.group = "world"
M.desc = "Talk to Clavicus Knavingham in Stormwind with runecloth in your bags and it is handed in for you, twenty at a time. Each hand-in wants one press of yours: leave the pointer on him and turn the mouse wheel. Hold Shift as you talk to him to leave it alone. It stops when the cloth runs out or Stormwind is exalted."
M.options = {
    { type = "toggle", label = "Mouse wheel talks to him again", tip = "Only while you are handing cloth in. The wheel goes back to normal when the cloth runs out, when a fight starts, or after twenty seconds.",
      get = function() return M.db.wheel ~= false end, set = SetWheel },
    { type = "note", label = "/pt cloth says how much runecloth it still takes to reach exalted." },
}
