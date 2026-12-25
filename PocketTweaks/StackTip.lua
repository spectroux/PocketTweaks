-- Stack size on the tooltip: hold Shift or Alt over an item and its tooltip says how many go in a stack.
--
-- With Shift or Alt held over an item, its tooltip gains a line: "Stacks to 20" (or "Does not stack"), and where you
-- carry some, how many bag slots they take: "Stacks to 5 (your 40 fill 8 bag slots)". The line comes and goes as the
-- key goes down and up. How far an item stacks is the game's own answer (C_Item.GetItemMaxStackSizeByID, else the
-- stack count from GetItemInfo); an item the game has not loaded yet gets no line until it has. The comparison
-- tooltips beside it are left alone, and nothing is read that the game hides.
--
--     /pt stacktip                              the state
--     /pt stacktip shift | alt | either | always which key shows it (either, unless set)

local _, ns = ...
local M = ns.Module("stacktip", "Shows how far an item stacks in its tooltip while Shift or Alt is held")

local WHENS = { "either", "shift", "alt", "always" }
local SAID = { either = "Shift or Alt", shift = "Shift", alt = "Alt", always = "always" }
local COLOUR = { 0.55, 0.8, 1 }
local SKIP = { ShoppingTooltip1 = true, ShoppingTooltip2 = true, ItemRefShoppingTooltip1 = true, ItemRefShoppingTooltip2 = true }
local hooked                                   -- how the line gets on: "post" (TooltipDataProcessor) or "script"
local plain = ns.plain

local function When()
    local w = M.db.when
    return SAID[w] and w or "either"
end

local function Down(fn)
    if type(fn) ~= "function" then return false end
    local ok, v = pcall(fn)
    return ok and v and true or false
end

-- whether the key that shows the line is held just now
local function Held()
    local w = When()
    if w == "always" then return true end
    local shift, alt = Down(IsShiftKeyDown), Down(IsAltKeyDown)
    if w == "shift" then return shift end
    if w == "alt" then return alt end
    return shift or alt
end

local function MaxStack(id)
    local get = C_Item and C_Item.GetItemMaxStackSizeByID
    if type(get) == "function" then
        local ok, n = pcall(get, id)
        if ok and plain(n) and type(n) == "number" and n > 0 then return n end
    end
    local info = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if type(info) == "function" then
        local ok, _, _, _, _, _, _, _, n = pcall(info, id)          -- the stack count is GetItemInfo's eighth answer
        if ok and plain(n) and type(n) == "number" and n > 0 then return n end
    end
end

-- how many are in the bags (not the bank)
local function Carried(id)
    local get = (C_Item and C_Item.GetItemCount) or GetItemCount
    if type(get) ~= "function" then return 0 end
    local ok, n = pcall(get, id)
    return ok and plain(n) and type(n) == "number" and n > 0 and n or 0
end

local function ItemOf(tt, data)
    if type(data) == "table" and plain(data.id) and type(data.id) == "number" and data.id > 0 then return data.id end
    if tt and tt.GetItem then
        local ok, _, link = pcall(tt.GetItem, tt)
        if ok and plain(link) and type(link) == "string" then return tonumber(link:match("item:(%d+)")) end
    end
end

-- the words for an item, or nil while the game has no answer
local function Line(id)
    local n = MaxStack(id)
    if not n then return nil end
    local words = n > 1 and ("Stacks to %d"):format(n) or "Does not stack"
    local have = Carried(id)
    if have > 0 then
        local slots = math.ceil(have / n)
        words = words .. ("  (your %d %s %d bag slot%s)"):format(have, have == 1 and "fills" or "fill", slots, slots == 1 and "" or "s")
    end
    return words
end

local function Add(tt, data)
    if not M.on or not tt or not Held() then return end
    local ok, name = pcall(function() return tt.GetName and tt:GetName() end)
    if ok and plain(name) and name and SKIP[name] then return end
    local id = ItemOf(tt, data)
    if not id then return end
    local words = Line(id)
    if not words then return end
    tt:AddLine(words, COLOUR[1], COLOUR[2], COLOUR[3])
    if hooked == "script" and tt.Show then tt:Show() end
end

-- draws the item tooltip in view again, so the line comes or goes with the key; a tooltip of anything else is left alone
local function Redraw()
    local tt = GameTooltip
    if not (tt and tt.IsShown and tt:IsShown() and tt.RefreshData and tt.GetItem) then return end
    local ok, _, link = pcall(tt.GetItem, tt)
    if not ok or not plain(link) or type(link) ~= "string" or not link:find("item:", 1, true) then return end
    pcall(tt.RefreshData, tt)
end

function M:Init()
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt, data) pcall(Add, tt, data) end)
        hooked = "post"
    else
        for _, tt in ipairs({ GameTooltip, ItemRefTooltip }) do
            if tt and tt.HookScript then
                tt:HookScript("OnTooltipSetItem", function(self) pcall(Add, self) end)
                hooked = "script"
            end
        end
    end
    local ev = CreateFrame("Frame")
    pcall(ev.RegisterEvent, ev, "MODIFIER_STATE_CHANGED")
    ev:SetScript("OnEvent", function(_, _, key)
        if not M.on or not plain(key) or type(key) ~= "string" then return end
        local w = When()
        if w == "always" then return end
        local shift, alt = key:find("SHIFT", 1, true) ~= nil, key:find("ALT", 1, true) ~= nil
        if (shift and w ~= "alt") or (alt and w ~= "shift") then Redraw() end
    end)
end

function M:Toggled() Redraw() end

function M:Status()
    if not M.on then return nil end
    if not hooked then return "idle: this client gives no item tooltips to add to" end
    if When() == "always" then return "shows how far an item stacks on every item tooltip" end
    return ("shows how far an item stacks while %s is held over an item"):format(SAID[When()])
end

function M:Command(rest)
    local word = ((rest or ""):match("^(%S*)") or ""):lower()
    if SAID[word] then
        M.db.when = word ~= "either" and word or nil
        Redraw()
    elseif word ~= "" then
        ns.say("stacktip: shift, alt, either or always.")
    end
    ns.say("stacktip: " .. (M.on and "on" or "off") .. (M.on and (", " .. M:Status()) or "") .. ".")
    print("  /pt stacktip shift | alt | either | always")
end

M._test = { Line = Line, Held = Held, Hooked = function() return hooked end }
M.name = "Stack size on tooltips"
M.group = "world"
M.desc = "Hold Shift or Alt over an item and its tooltip says how far it stacks (\"Stacks to 20\", or \"Does not stack\"), and, where you carry some, how many bag slots they take."
M.options = {
    { type = "choice", label = "Show it", values = WHENS, tip = "either: while Shift or Alt is held. always: on every item tooltip.",
      get = When, set = function(v) M.db.when = v ~= "either" and SAID[v] and v or nil; Redraw() end },
    { type = "note", label = "Only your bags count for the bag slots, not the bank." },
}
