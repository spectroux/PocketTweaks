-- Trade chat filter.
--
-- Hides, in the Trade channel:
--     repeats       the same player saying the same thing again within a few minutes
--     guilds        guild recruitment
--     boosts        boosts, carries, gold sellers and website adverts
--     ports         other mages selling portals (someone asking for a portal always stays)
--     your words    any line containing a word or phrase you have listed
-- Never hidden: your own lines, your group, friends, guildmates and players you allow.
--
-- Trade spam filters are an old idea. The rules and the code here are this addon's own.
--
-- The game asks a chat filter once for every chat window that shows the channel, so the answer for
-- a line is kept by the line's number, and a line only counts once towards the repeats.
--
--     /pt trade                    what is set, and how many lines it has hidden
--     /pt trade last               the last lines it hid, and why
--     /pt trade hide <words>       add a word or phrase          /pt trade unhide <words>
--     /pt trade allow <name>       never hide this player        /pt trade unallow <name>
--     /pt trade words              both lists
--     /pt trade test <text>        what the rules would do with a line

local ADDON, ns = ...
local M = ns.Module("trade", "Trade chat filter: repeats, guild adverts, boosts")
M.startsOff = true

local DEFAULTS = { repeats = true, minutes = 5, guilds = true, boosts = true, ports = false, others = false }
local TRADE = 2                        -- the game's own number for the Trade channel
local KEEP, MEMORY = 20, 400           -- lines kept for /pt trade last; lines remembered for repeats before a tidy

-- %f[%a] and %f[%A] mark the start and end of a word, so "port" does not match "important".
local GUILD_SURE = { "%f[%a]recruit", "%f[%a]ginv%f[%A]" }
local GUILD_WORD = "%f[%a]guild%f[%A]"
local GUILD_WITH = { "%f[%a]join%f[%A]", "%f[%a]members?%f[%A]", "%f[%a]social%f[%A]", "%f[%a]casual%f[%A]",
                     "%f[%a]raiding%f[%A]", "%f[%a]levell?ing%f[%A]", "%f[%a]discord%f[%A]", "%f[%a]welcome",
                     "%f[%a]active%f[%A]", "all levels", "all classes" }
local BOOSTS = { "%f[%a]boost", "%f[%a]carry%f[%A]", "%f[%a]carries%f[%A]", "%f[%a]power ?levell?ing",
                 "%f[%a]gold for sale%f[%A]", "%f[%a]selling gold%f[%A]", "%f[%a]wts gold%f[%A]", "%f[%a]cheap gold%f[%A]",
                 "www%.", "%.com%f[%A]", "%.net%f[%A]" }
local PORT = { "%f[%a]ports?%f[%A]", "%f[%a]portals?%f[%A]", "%f[%a]teleports?%f[%A]" }
local SELLING = { "%f[%a]wts%f[%A]", "%f[%a]selling%f[%A]", "%f[%a]offering%f[%A]", "%f[%a]tips?%f[%A]", "%f[%a]cheap%f[%A]",
                  "%f[%a]free%f[%A]", "%f[%a]mage here%f[%A]", "%f[%a]open for%f[%A]", "%f[%a]taxi%f[%A]" }
local ASKING = { "%f[%a]wtb%f[%A]", "%f[%a]need", "%f[%a]looking for%f[%A]", "%f[%a]lf a? ?port", "%f[%a]lf a? ?mage",
                 "%f[%a]any mages?%f[%A]", "%f[%a]anyone%f[%A]", "%f[%a]can someone%f[%A]", "%f[%a]paying%f[%A]",
                 "%f[%a]will pay%f[%A]", "%f[%a]will tip%f[%A]" }

local seen, seenCount = {}, 0          -- [player .. line] = when last said
local hidden, total = {}, 0
local lastLine, lastAnswer
local hooked, note

local function Has(text, patterns)
    for _, p in ipairs(patterns) do
        if text:find(p) then return true end
    end
    return false
end

-- Lower case with the colours and icons taken out. Links become the text you see, or vanish:
-- the rules read the line without its links, so an item's name never trips one.
local function Clean(msg, keepLinks)
    msg = msg:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:]+:", ""):gsub("|r", "")
    msg = msg:gsub("|H.-|h(.-)|h", keepLinks and "%1" or " ")
    msg = msg:gsub("|T.-|t", ""):gsub("|A.-|a", ""):gsub("{.-}", "")
    return (msg:lower():gsub("%s+", " "))
end

local function Short(name)
    return (Ambiguate and Ambiguate(name, "none")) or name:match("^[^-]+") or name
end

-- Someone you would want to hear from whatever they say.
local function Known(author, guid)
    local name = Short(author)
    if name == UnitName("player") or M.db.allow[name:lower()] then return true end
    if (UnitInParty and UnitInParty(name)) or (UnitInRaid and UnitInRaid(name)) then return true end
    if type(guid) == "string" and guid ~= "" then
        if C_FriendList and C_FriendList.IsFriend and C_FriendList.IsFriend(guid) then return true end
        if C_BattleNet and C_BattleNet.GetAccountInfoByGUID and C_BattleNet.GetAccountInfoByGUID(guid) then return true end
    end
    if IsInGuild and IsInGuild() and C_GuildInfo and C_GuildInfo.MemberExistsByName and C_GuildInfo.MemberExistsByName(name) then
        return true
    end
    return false
end

local function Window()
    return (tonumber(M.db.minutes) or DEFAULTS.minutes) * 60
end

-- Has this player said this within the window? peek asks without noting that they said it now.
local function Repeat(author, text, peek)
    local key = author .. "\1" .. text:gsub("[%s%p]+", "")
    local now, last = GetTime(), seen[key]
    if peek then return last ~= nil and now - last < Window() end
    if not last then
        if seenCount >= MEMORY then                     -- tidy: forget what is too old to be a repeat
            local cut = now - Window()
            for k, at in pairs(seen) do
                if at < cut then seen[k] = nil; seenCount = seenCount - 1 end
            end
            if seenCount >= MEMORY then wipe(seen); seenCount = 0 end
        end
        seenCount = seenCount + 1
    end
    seen[key] = now
    return last ~= nil and now - last < Window()
end

-- Why a line would be hidden, or nil when it is to be shown.
local function Verdict(author, msg, peek)
    local bare, full = Clean(msg), Clean(msg, true)
    if M.db.guilds and (Has(bare, GUILD_SURE) or (bare:find(GUILD_WORD) and Has(bare, GUILD_WITH))) then return "guild advert" end
    if M.db.boosts and Has(bare, BOOSTS) then return "boost or gold seller" end
    if M.db.ports and Has(bare, PORT) and Has(bare, SELLING) and not Has(bare, ASKING) then return "portal seller" end
    for _, w in ipairs(M.db.words) do
        if full:find(w, 1, true) then return "your word \"" .. w .. "\"" end
    end
    if M.db.repeats and Repeat(author, full, peek) then return "repeat" end
end
M.Verdict = Verdict

local function Judge(msg, author, zone, base, guid)
    local trade = zone == TRADE or (type(base) == "string" and base:find("^Trade") ~= nil)
    if not (trade or M.db.others) then return nil end
    if Known(author, guid) then return nil end
    local why = Verdict(author, msg)
    if why then
        total = total + 1
        if #hidden >= KEEP then table.remove(hidden, 1) end
        hidden[#hidden + 1] = { at = date and date("%H:%M") or "", who = Short(author), msg = msg, why = why }
    end
    return why
end

-- CHAT_MSG_CHANNEL: text, player, language, channel, target, flags, the channel's own number, its
-- place in your list, its plain name, language number, line number, the player's GUID.
local function Filter(_, _, msg, author, _, _, _, _, zone, _, base, _, line, guid)
    if not M.on then return false end
    if not (ns.plain(msg) and ns.plain(author) and ns.plain(zone) and ns.plain(base) and ns.plain(line) and ns.plain(guid)) then return false end
    if type(msg) ~= "string" or type(author) ~= "string" then return false end
    if line ~= nil and line == lastLine then return lastAnswer end
    local ok, why = pcall(Judge, msg, author, zone, base, guid)
    if not ok then note = "problem: " .. tostring(why) end
    local hide = ok and why ~= nil
    if line ~= nil then lastLine, lastAnswer = line, hide end
    return hide
end
M.Filter = Filter

local function Hook()
    local util = ChatFrameUtil
    local add = (util and util.AddMessageEventFilter) or ChatFrame_AddMessageEventFilter
    local remove = (util and util.RemoveMessageEventFilter) or ChatFrame_RemoveMessageEventFilter
    if not add then note = "inactive: this client has no chat filter call" return end
    if M.on and not hooked then
        add("CHAT_MSG_CHANNEL", Filter)
        hooked = true
    elseif not M.on and hooked and remove then
        remove("CHAT_MSG_CHANNEL", Filter)
        hooked = false
        wipe(seen); seenCount = 0
        lastLine = nil
    end
end

function M:Init()
    for k, v in pairs(DEFAULTS) do if M.db[k] == nil then M.db[k] = v end end
    if type(M.db.words) ~= "table" then M.db.words = {} end
    if type(M.db.allow) ~= "table" then M.db.allow = {} end
    Hook()
end

function M:Toggled() Hook() end

function M:Status()
    if note then return note end
    return (M.db.others and "watching every channel" or "watching Trade") .. ", " .. total .. " hidden this session"
end

local function ShowHidden()
    if #hidden == 0 then ns.say("trade: nothing hidden yet this session.") return end
    ns.say(("trade: %d hidden this session. The last %d:"):format(total, #hidden))
    for _, h in ipairs(hidden) do
        print(("  |cff8a8d94%s|r [%s] %s: %s"):format(h.at, h.why, h.who, h.msg))
    end
end

local function Names(set)
    local out = {}
    for name in pairs(set) do out[#out + 1] = name end
    table.sort(out)
    return #out > 0 and table.concat(out, ", ") or "none"
end

local function Index(list, value)
    for i, v in ipairs(list) do if v == value then return i end end
end

function M:Command(rest)
    local word, arg = (rest or ""):match("^(%S*)%s*(.-)%s*$")
    word, arg = word:lower(), arg:lower()
    if word == "last" then
        ShowHidden()
    elseif word == "hide" and arg ~= "" then
        if not Index(M.db.words, arg) then table.insert(M.db.words, arg) end
        ns.say("trade: hiding lines that contain \"" .. arg .. "\".")
    elseif word == "unhide" and arg ~= "" then
        local i = Index(M.db.words, arg)
        if i then table.remove(M.db.words, i) end
        ns.say("trade: \"" .. arg .. "\" " .. (i and "is off your list." or "was not on your list."))
    elseif word == "allow" and arg ~= "" then
        M.db.allow[arg] = true
        ns.say("trade: " .. arg .. " is never hidden.")
    elseif word == "unallow" and arg ~= "" then
        M.db.allow[arg] = nil
        ns.say("trade: " .. arg .. " is treated like anyone else.")
    elseif word == "words" then
        ns.say("trade: your words: " .. (#M.db.words > 0 and table.concat(M.db.words, ", ") or "none"))
        ns.say("trade: never hidden: " .. Names(M.db.allow))
    elseif word == "test" and arg ~= "" then
        local why = Verdict("someone", arg, true)
        ns.say("trade: that line would be " .. (why and ("hidden (" .. why .. ").") or "shown."))
    else
        ns.say("trade: " .. (M.on and "on" or "off") .. ", " .. M:Status() .. ".")
        ns.say("/pt trade last | hide <words> | unhide <words> | allow <name> | unallow <name> | words | test <text>")
    end
end

local function Toggle(key, label, tip)
    return { type = "toggle", label = label, tip = tip,
             get = function() return M.db[key] end, set = function(on) M.db[key] = on and true or false; lastLine = nil end }
end

M.name = "Trade chat filter"
M.desc = "Hides adverts in the Trade channel: the same line repeated, guild recruitment, boosts and gold sellers. Your group, friends and guildmates are never hidden. Your own words to hide, and players never to hide, are listed at the foot of this page."
M.options = {
    Toggle("repeats", "Repeats", "The same player saying the same thing again within the time below. The first time is always shown."),
    { type = "slider", label = "Counts as a repeat within (minutes)", min = 1, max = 30, step = 1,
      get = function() return M.db.minutes end, set = function(v) M.db.minutes = v end },
    Toggle("guilds", "Guild recruitment", "Guilds looking for members."),
    Toggle("boosts", "Boosts and gold sellers", "Boosts, carries, gold for sale and website adverts."),
    Toggle("ports", "Other mages selling portals", "Lines offering portals. Someone asking for a portal is always shown."),
    Toggle("others", "Other channels too", "General, LookingForGroup and any channel you have joined, as well as Trade."),
    { type = "button", label = "Show what was hidden", tip = "Prints the last 20 hidden lines in chat, with the reason for each.", func = ShowHidden },
}
local FIXED_OPTIONS = #M.options

-- The window asks for this each time the tweak is selected: the words you hide and the
-- players you never hide are lists to add to and take from, where they used to need commands.
function M:BuildOptions()
    local o = M.options
    for i = #o, FIXED_OPTIONS + 1, -1 do o[i] = nil end
    local words = type(M.db.words) == "table" and M.db.words or {}
    o[#o + 1] = { type = "header", label = ("Your words (%d)"):format(#words) }
    o[#o + 1] = { type = "note", label = "A line with any of these in it is hidden, whoever says it." }
    for _, w in ipairs(words) do
        o[#o + 1] = { type = "item", label = w, remove = function() M:Command("unhide " .. w) end }
    end
    o[#o + 1] = { type = "text", label = "Hide lines that say", rebuild = true, tip = "A word or a phrase. Type it and press Enter.",
                  get = function() return "" end,
                  set = function(text) if text ~= "" then M:Command("hide " .. text) end end }
    local names = {}
    for name in pairs(type(M.db.allow) == "table" and M.db.allow or {}) do names[#names + 1] = name end
    table.sort(names)
    o[#o + 1] = { type = "header", label = ("Players never hidden (%d)"):format(#names) }
    o[#o + 1] = { type = "note", label = "Your own lines, your group, friends and guildmates are always shown. So are these players." }
    for _, name in ipairs(names) do
        o[#o + 1] = { type = "item", label = name, remove = function() M:Command("unallow " .. name) end }
    end
    o[#o + 1] = { type = "text", label = "Never hide this player", rebuild = true, tip = "A character's name. Type it and press Enter.",
                  get = function() return "" end,
                  set = function(text) if text ~= "" then M:Command("allow " .. text) end end }
    o[#o + 1] = { type = "header", label = "Try a line" }
    o[#o + 1] = { type = "text", label = "What would the rules do with",
                  tip = "Type a line as somebody might say it in Trade and press Enter. Chat says whether it would be hidden, and why.",
                  get = function() return "" end,
                  set = function(text) if text ~= "" then M:Command("test " .. text) end end }
end
