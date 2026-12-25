-- Bags to the bank and back: everything in the bags goes into the bank (but for what you leave out in the
-- window), and the same things come back to the same slots on your return, quest items and the like included.
--
-- At the bank a small panel has two buttons. Empty bags puts every stack in the bags into the bank: quest items,
-- bound items, anything the bank will take, but not the items on the keep list (the Hearthstone to begin with) and
-- never the key ring. The reagent bag goes too unless switched off. Put back brings each of those stacks back to the
-- bag and slot it came from, so the bags look as they did. A stack whose slot has been taken since goes to an empty
-- slot in the same bag, else in another, and the line in chat says how many did.
--
-- How it moves. Item by item is slow, so every stack is first given an empty bank slot of its own,
-- then every move is made at once, each picked up from its slot and put down on its bank slot
-- (C_Container.PickupContainerItem twice, as the game's own bank buttons do) with no wait for the server in between, so
-- the bank never merges it into a stack of its own. Only then does it wait for the server's word (the slots unlock),
-- look at what landed, and try again what was sent back or locked; no slot takes two moves in one pass. Coming back, a stack that has been split or merged in the bank since (a
-- bank sort, or a hand of yours) is gathered by count: from the slot it went to first, then any bank slot holding the
-- same item, split off with C_Container.SplitContainerItem where a bank stack holds more than is owed, and put down
-- on the slot it came from (merged there, never swapped with something else). An item is the same item when its
-- item string matches less the level and spec it was linked at, which a ding changes; so a suffix green comes back
-- as that suffix and never as another copy's.
--
-- Coming back works in passes too: one move into each bag slot and out of each bank slot a pass, so a stack gathered
-- from two bank stacks, or two stacks bound for one slot, take a pass each.
--
-- It stops, and says why in its one line, for: the bank closing, a fight, something put on the cursor, and the button
-- pressed again (it reads Stop while moving). A full bank, or full bags coming back, passes over the stacks with no
-- room and carries on with the rest (a herb can still go in a herb bag, a stack whose own slot is free still goes
-- home). A stack that stays locked for five seconds is passed over. A put the game refuses (the item stays on the
-- cursor) is put back where it was, and one the server sends back afterwards is taken off the record (and tried once
-- more). The bank's own
-- word on what it takes (C_Bank.IsItemAllowedInBankType) keeps out what it never would.
--
-- The record: per character, every stack that went in (item, count, link, the bag and slot it came from, the bank
-- slot it went to), saved, and kept until it has all come back. A stack no longer in the bank at all (taken out by
-- hand, or used) is said once and dropped. Emptying again before putting back adds to the record.
--
-- /pt bankall after a run says what it did.
--
--     /pt bankall             at the bank: empty the bags into it; elsewhere, what is in the bank and the keep list
--     /pt bankall back        at the bank: put them back
--     /pt bankall stop        stop moving
--     /pt bankall keep <item> keep an item in the bags (a shift-clicked link or its number); keep alone lists them
--     /pt bankall unkeep <item>
--     /pt bankall list        what of yours is in the bank, and where it came from
--     /pt bankall forget      forget what went in (once you have taken it all out by hand)
--     /pt bankall reagent on | off    empty the reagent bag too, or leave it

local _, ns = ...
local M = ns.Module("bankall", "Empties your bags into the bank and puts it all back where it was")

local BATCH, FRAME = 40, 0.05                     -- moves made at once; the wait before the next lot where a pass has more
local POLL, LOCK_SECS, TRIES, PASSES = 0.1, 5, 2, 60   -- how often the server's word is looked for; seconds a locked stack is waited
                                                  -- for; tries for a stack the server sends back; passes at most
local HEARTHSTONE = 6948
local AT = { "TOP", 0, -190 }                     -- where the panel sits until dragged
local bankOpen, run, panel = false, nil, nil      -- run: the moving in hand

local function Plural(n, one, many) return n == 1 and one or (many or (one .. "s")) end
local function Num(v) return ns.plain(v) and tonumber(v) or nil end
local function Now() return type(time) == "function" and time() or 0 end

-------------------------------------------------------------------------------
-- Bags, slots and items
-------------------------------------------------------------------------------
local function Slots(bag)
    local C = C_Container
    if not (C and C.GetContainerNumSlots and bag) then return 0 end
    local ok, n = pcall(C.GetContainerNumSlots, bag)
    return ok and Num(n) or 0
end

-- What is in a slot, or nil when it is empty. A slot the game says anything about counts as taken, whatever it says.
local function Raw(bag, slot)
    local C = C_Container
    if not (C and C.GetContainerItemInfo) then return nil end
    local ok, info = pcall(C.GetContainerItemInfo, bag, slot)
    return ok and type(info) == "table" and info or nil
end

local function Locked(bag, slot)
    local info = Raw(bag, slot)
    return info ~= nil and info.isLocked == true
end

-- An item as it is told apart from others: its item string, less the level and spec it was linked at.
local function Key(link, id)
    local s = type(link) == "string" and ns.plain(link) and link:match("item:([%-%d:]+)")
    if not s then return "item:" .. tostring(id) end
    local parts, i = {}, 0
    for field in (s .. ":"):gmatch("([^:]*):") do
        i = i + 1
        if i == 9 or i == 10 then parts[i] = "" else parts[i] = field end
    end
    while i > 1 and parts[i] == "" do parts[i] = nil; i = i - 1 end
    return "item:" .. table.concat(parts, ":")
end

local function KeyOf(info)
    if not info then return nil end
    local id = info.itemID
    if not (id and ns.plain(id)) then return nil end
    return Key(info.hyperlink, id)
end

local function Count(info) return info and Num(info.stackCount) or 1 end

local function NameOf(id, link)
    if type(link) == "string" and ns.plain(link) then
        local n = link:match("|h%[(.-)%]|h")
        if n then return n end
    end
    local get = C_Item and C_Item.GetItemNameByID
    if get then
        local ok, n = pcall(get, id)
        if ok and type(n) == "string" and ns.plain(n) then return n end
    end
    if GetItemInfo then
        local ok, n = pcall(GetItemInfo, id)
        if ok and type(n) == "string" and ns.plain(n) then return n end
    end
    return "item " .. tostring(id)
end

local function MaxStack(id)
    local get = C_Item and C_Item.GetItemMaxStackSizeByID
    if get then
        local ok, n = pcall(get, id)
        n = ok and Num(n)
        if n and n > 0 then return n end
    end
    if GetItemInfo then
        local ok, _, _, _, _, _, _, _, n = pcall(GetItemInfo, id)
        n = ok and Num(n)
        if n and n > 0 then return n end
    end
    return 1
end

-- A bag made for one kind of thing (a quiver, a herb bag, a soul bag) takes only that kind.
local function Fits(id, bag)
    local get = C_Container and C_Container.GetContainerNumFreeSlots
    local fam = 0
    if get then
        local ok, _, f = pcall(get, bag)
        fam = ok and Num(f) or 0
    end
    if fam == 0 then return true end
    local band = type(bit) == "table" and bit.band
    local itemFam = (C_Item and C_Item.GetItemFamily) or GetItemFamily
    if not (band and itemFam) then return false end
    local ok, f = pcall(itemFam, id)
    return ok and band(Num(f) or 0, fam) ~= 0 or false
end

local function ReagentBag() return Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag end

-- The bags carried: the backpack and its four, and the reagent bag where asked. Never the key ring.
local function OwnBags(reagent)
    local t = {}
    for bag = 0, tonumber(NUM_BAG_SLOTS) or 4 do t[#t + 1] = bag end
    local r = ReagentBag()
    if reagent and r and Slots(r) > 0 then t[#t + 1] = r end
    return t
end

-- The bank's tabs this character has bought.
local function BankBags()
    local t = {}
    local B, kind = C_Bank, Enum and Enum.BankType and Enum.BankType.Character
    if B and kind ~= nil then
        if B.FetchPurchasedBankTabIDs then
            local ok, ids = pcall(B.FetchPurchasedBankTabIDs, kind)
            if ok and type(ids) == "table" then
                for _, id in ipairs(ids) do if Num(id) then t[#t + 1] = id end end
            end
        end
        if #t == 0 and B.FetchPurchasedBankTabData then
            local ok, tabs = pcall(B.FetchPurchasedBankTabData, kind)
            if ok and type(tabs) == "table" then
                for _, tab in ipairs(tabs) do if type(tab) == "table" and Num(tab.ID) then t[#t + 1] = tab.ID end end
            end
        end
    end
    if #t == 0 and Enum and Enum.BagIndex then
        for i = 1, 9 do
            local id = Enum.BagIndex["CharacterBankTab_" .. i]
            if id and Slots(id) > 0 then t[#t + 1] = id end
        end
    end
    return t
end

-- The bank's own word on whether it takes the item in a slot. No word is taken as yes, and the game decides.
local function Allowed(bag, slot)
    local B, kind = C_Bank, Enum and Enum.BankType and Enum.BankType.Character
    local L = ItemLocation
    if not (B and B.IsItemAllowedInBankType and kind ~= nil and type(L) == "table" and L.CreateFromBagAndSlot) then return true end
    local okL, loc = pcall(L.CreateFromBagAndSlot, L, bag, slot)
    if not okL or not loc then return true end
    local ok, yes = pcall(B.IsItemAllowedInBankType, kind, loc)
    if not ok or not ns.plain(yes) or yes == nil then return true end
    return yes and true or false
end

-------------------------------------------------------------------------------
-- What is kept, and the record of what went in
-------------------------------------------------------------------------------
local function Keeps()
    if type(M.db.keep) ~= "table" then M.db.keep = {} end
    return M.db.keep
end
local function Kept(id) return Keeps()[id] == true end

local function KeptList()
    local t = {}
    for id, on in pairs(Keeps()) do if on == true and tonumber(id) then t[#t + 1] = tonumber(id) end end
    table.sort(t)
    return t
end

local function Me(make)
    local guid = UnitGUID and UnitGUID("player")
    if not (guid and ns.plain(guid)) then return nil end
    if type(M.db.chars) ~= "table" then
        if not make then return nil end
        M.db.chars = {}
    end
    local me = M.db.chars[guid]
    if not me then
        if not make then return nil end
        me = { stacks = {} }
        M.db.chars[guid] = me
    end
    if type(me.stacks) ~= "table" then me.stacks = {} end
    local name = UnitName and UnitName("player")
    if type(name) == "string" and ns.plain(name) then me.name = name end
    return me
end

local function Away()
    local me = Me()
    return me and me.stacks or {}
end

-- A character with nothing left in the bank keeps no entry.
local function Tidy()
    local guid = UnitGUID and UnitGUID("player")
    local me = Me()
    if me and #me.stacks == 0 and type(M.db.chars) == "table" then M.db.chars[guid] = nil end
end

local function Drop(e)
    local list = Away()
    for i = #list, 1, -1 do
        if list[i] == e then table.remove(list, i) return end
    end
end

-------------------------------------------------------------------------------
-- What would go in
-------------------------------------------------------------------------------
-- go: { bag, slot, id, n, link, key } in bag order. stay: how many stacks are left, and why.
local function PlanIn()
    local go, stay = {}, { kept = 0, nobank = 0, locked = 0, names = {} }
    for _, bag in ipairs(OwnBags(M.db.reagent ~= false)) do
        for slot = 1, Slots(bag) do
            local info = Raw(bag, slot)
            local id = info and info.itemID
            if id and ns.plain(id) then
                local link = type(info.hyperlink) == "string" and ns.plain(info.hyperlink) and info.hyperlink or nil
                if Kept(id) then
                    stay.kept = stay.kept + 1
                elseif info.isLocked == true then
                    stay.locked = stay.locked + 1
                elseif not Allowed(bag, slot) then
                    stay.nobank = stay.nobank + 1
                    stay.names[#stay.names + 1] = NameOf(id, link)
                else
                    go[#go + 1] = { bag = bag, slot = slot, id = id, n = Count(info), link = link, key = Key(link, id) }
                end
            elseif info then
                stay.locked = stay.locked + 1            -- the game hides what it is: left alone
            end
        end
    end
    return go, stay
end

-------------------------------------------------------------------------------
-- The bank: open or not
-------------------------------------------------------------------------------
local function BankerTypes()
    local T = Enum and Enum.PlayerInteractionType
    local t = {}
    if T then
        if T.Banker then t[#t + 1] = T.Banker end
        if T.CharacterBanker then t[#t + 1] = T.CharacterBanker end
    end
    return t
end

-- The events say when it opens; the game is asked whether it still is, since a closing can go unheard.
local function Open()
    if not bankOpen then return false end
    local P = C_PlayerInteractionManager
    local types = BankerTypes()
    if P and P.IsInteractingWithNpcOfType and #types > 0 then
        local asked, yes = false, false
        for _, t in ipairs(types) do
            local ok, at = pcall(P.IsInteractingWithNpcOfType, t)
            if ok and ns.plain(at) then
                asked = true
                if at then yes = true end
            end
        end
        if asked and not yes then
            bankOpen = false
            return false
        end
    end
    return true
end

local function Cursor()
    if type(GetCursorInfo) ~= "function" then return nil end
    return GetCursorInfo()
end

local function Pick(bag, slot) pcall(C_Container.PickupContainerItem, bag, slot) end

-------------------------------------------------------------------------------
-- The panel at the bank
-------------------------------------------------------------------------------
local Draw          -- below

local function Words(list, field)
    local sums, order = {}, {}
    for _, x in ipairs(list) do
        local name = NameOf(x.id, x.link)
        if not sums[name] then order[#order + 1] = name; sums[name] = 0 end
        sums[name] = sums[name] + (x[field or "n"] or 0)
    end
    local parts = {}
    for _, name in ipairs(order) do parts[#parts + 1] = sums[name] > 1 and (name .. " x" .. sums[name]) or name end
    return parts
end

-------------------------------------------------------------------------------
-- How a run moves, as TSM's Empty bags does it: every stack is given a slot of its own first, then every
-- move is made at once (a pick-up and a put-down each, with no wait for the server in between), and only then does it
-- wait for the server's word and look at what landed. What did not land, or was locked, goes again in the next pass.
-- No slot takes two moves in one pass, so no move ever waits on another.
-------------------------------------------------------------------------------
local Step, Finish, Wait

local function At(bag, slot) return bag .. ":" .. slot end

-- Why a run cannot go on, or nil.
local function Halt(r)
    if r.stop then return "Stopped as asked" end
    if not Open() then return "The bank closed before the rest could move" end
    if InCombatLockdown and InCombatLockdown() then return "A fight started" end
    if Cursor() then return "Something went on the cursor" end
end

-------------------------------------------------------------------------------
-- Into the bank
-------------------------------------------------------------------------------
local function FreeBankSlot(id, taken)
    for _, bag in ipairs(BankBags()) do
        if Fits(id, bag) then
            for slot = 1, Slots(bag) do
                if not taken[At(bag, slot)] and not Raw(bag, slot) then return bag, slot end
            end
        end
    end
end

-- One stack into the bank: picked up, put down on its own empty bank slot, and on the record at once (one the server
-- sends back comes off it again once its word is in).
local function MoveIn(r, j, info, bag, slot)
    local n = Count(info)
    Pick(j.bag, j.slot)
    local kind, held = Cursor()
    if kind ~= "item" or (held and ns.plain(held) and held ~= j.id) then
        if kind then ClearCursor() end
        j.state = "refused"
        return false
    end
    Pick(bag, slot)
    if Cursor() then                                     -- the game would not put it there: back where it was
        ClearCursor()
        j.state = "refused"
        return false
    end
    r.taken[At(bag, slot)] = true
    local me = Me(true)
    local e = { id = j.id, n = n, link = j.link, key = j.key, bag = j.bag, slot = j.slot, tb = bag, ts = slot }
    me.stacks[#me.stacks + 1] = e
    me.at = r.stamp
    r.done[#r.done + 1] = e
    j.state, j.e = "went", e
    r.moved[#r.moved + 1] = j
    return true
end

-- Up to a lot of this pass's moves; true once the pass is all made. A stack gone from its slot since is passed over; a
-- locked one waits for the next pass, five seconds at most.
local function FireIn(r)
    local fired = 0
    while fired < BATCH do
        local j = r.queue[r.at]
        if not j then return true end
        r.at = r.at + 1
        local info = Raw(j.bag, j.slot)
        if KeyOf(info) ~= j.key then
            j.state = "changed"                                     -- used, or moved by hand
        elseif info.isLocked == true then
            j.since = j.since or GetTime()
            if GetTime() - j.since > LOCK_SECS then j.state = "locked" else r.next[#r.next + 1] = j end
        else
            local bag, slot = FreeBankSlot(j.id, r.taken)
            if not bag then
                j.state = "nowhere"                                 -- no room for it: the others may still fit (a herb bag)
            elseif MoveIn(r, j, info, bag, slot) then
                fired = fired + 1
                r.fired = r.fired + 1
            end
        end
    end
    return r.queue[r.at] == nil
end

-- The server's word on this pass: a stack back in its own bag slot and not in the bank was sent back. It goes again
-- once, unless the run is over.
local function CheckIn(r, last)
    for _, j in ipairs(r.moved) do
        local e = j.e
        if e and KeyOf(Raw(e.tb, e.ts)) ~= e.key and KeyOf(Raw(e.bag, e.slot)) == e.key then
            Drop(e)
            for i = #r.done, 1, -1 do if r.done[i] == e then table.remove(r.done, i) end end
            r.taken[At(e.tb, e.ts)] = nil
            j.e, j.tries = nil, (j.tries or 0) + 1
            if not last and j.tries < TRIES then
                j.state = nil
                r.next[#r.next + 1] = j
            else
                j.state = "refused"
            end
        end
    end
    r.moved = {}
end

local function Empty(byHand)
    if not M.on then
        if byHand then ns.say("bankall: switch it on first, with /pt bankall on.") end
        return
    end
    if run then
        if byHand then ns.say("bankall: still moving; press again once it is done, or /pt bankall stop.") end
        return
    end
    if not Open() then ns.say("bankall: open the bank first.") return end
    if InCombatLockdown and InCombatLockdown() then ns.say("bankall: not in a fight.") return end
    if not (C_Container and C_Container.PickupContainerItem and C_Timer and C_Timer.After) then
        ns.say("bankall: this client has no way to move a bag item.")
        return
    end
    if Cursor() then ns.say("bankall: something is on the cursor: put it down first.") return end
    if #BankBags() == 0 then ns.say("bankall: this character has no bank tab yet: buy one from the banker first.") return end
    local go, stay = PlanIn()
    if #go == 0 then
        ns.say("bankall: nothing in your bags to put in the bank" .. (stay.kept > 0 and (" (%d kept)"):format(stay.kept) or "") .. ".")
        return
    end
    run = { kind = "in", all = go, queue = go, at = 1, next = {}, moved = {}, taken = {}, done = {}, stay = stay,
            stamp = Now(), pass = 1, fired = 0 }
    Draw()
    Step(run)
end

-------------------------------------------------------------------------------
-- Back to the bags
-------------------------------------------------------------------------------
-- Where a stack goes: its own slot, if that is empty or holds the same with room and no other move of this pass goes
-- there; else an empty slot, in the same bag first, never one another stack still to come back came from (unless
-- nothing else is free), and the reagent bag only for what came from it.
local function Target(j, r)
    local e = j.e
    local home = At(e.bag, e.slot)
    if Slots(e.bag) >= e.slot and not r.full[home] and not r.taken[home] then
        local info = Raw(e.bag, e.slot)
        if not info or (KeyOf(info) == e.key and info.isLocked ~= true and Count(info) < MaxStack(e.id)) then return e.bag, e.slot end
        if info and KeyOf(info) == e.key and info.isLocked == true then return e.bag, e.slot end      -- ours, still settling: wait for it
    end
    local homes = {}
    for _, o in ipairs(r.list) do
        if o ~= j and o.left > 0 and not o.final then homes[At(o.e.bag, o.e.slot)] = true end
    end
    local reagent = ReagentBag()
    local order = { e.bag }
    for _, bag in ipairs(OwnBags(false)) do if bag ~= e.bag then order[#order + 1] = bag end end
    for pass = 1, 2 do
        for _, bag in ipairs(order) do
            if bag == e.bag or (bag ~= reagent and Fits(e.id, bag)) then
                for slot = 1, Slots(bag) do
                    local k = At(bag, slot)
                    if not r.taken[k] and not r.full[k] and not Raw(bag, slot) and (pass == 2 or not homes[k]) then return bag, slot end
                end
            end
        end
    end
end

-- Where it is in the bank: the slot it went to first, then any bank slot with the same item. One locked, or already
-- the source of a move this pass, is waited for.
local function Source(e, used)
    local waiting = false
    local function Try(bag, slot)
        local info = Raw(bag, slot)
        if KeyOf(info) ~= e.key then return nil end
        if info.isLocked == true or used[At(bag, slot)] then waiting = true return nil end
        return { bag = bag, slot = slot, n = Count(info) }
    end
    if e.tb and e.ts then
        local s = Try(e.tb, e.ts)
        if s then return s end
    end
    for _, bag in ipairs(BankBags()) do
        for slot = 1, Slots(bag) do
            if not (bag == e.tb and slot == e.ts) then
                local s = Try(bag, slot)
                if s then return s end
            end
        end
    end
    return nil, waiting
end

-- One move back: the whole bank stack, or as much of it as is owed split off, put down on the bag slot.
local function MoveBack(r, j, src, bag, slot, there)
    local room = MaxStack(j.e.id) - (there and Count(there) or 0)
    local amount = math.min(j.left, src.n, room)
    if amount < src.n and C_Container.SplitContainerItem then
        pcall(C_Container.SplitContainerItem, src.bag, src.slot, amount)
    else
        amount = src.n
        Pick(src.bag, src.slot)
    end
    local kind, held = Cursor()
    if kind ~= "item" or (held and ns.plain(held) and held ~= j.e.id) or amount > j.left or amount > room then
        if kind then ClearCursor() end
        j.stuck, j.left, j.final = true, 0, true
        return false
    end
    Pick(bag, slot)
    if Cursor() then                                     -- the game would not put it there: back where it was
        ClearCursor()
        j.stuck, j.left, j.final = true, 0, true
        return false
    end
    r.taken[At(bag, slot)], r.used[At(src.bag, src.slot)] = true, true
    r.moved[#r.moved + 1] = { j = j, bag = bag, slot = slot, sb = src.bag, ss = src.slot,
                              before = there and Count(there) or 0, amount = amount }
    j.left, j.back = j.left - amount, j.back + amount
    if bag ~= j.e.bag or slot ~= j.e.slot then j.elsewhere = true end
    return true
end

local function FireBack(r)
    local fired = 0
    while fired < BATCH do
        local j = r.list[r.at]
        if not j then return true end
        r.at = r.at + 1
        if j.left > 0 and not j.final then
            local bag, slot = Target(j, r)
            while bag do                                                  -- a full stack of it there already: the next slot
                local there = Raw(bag, slot)
                if not (there and KeyOf(there) == j.e.key and there.isLocked ~= true and Count(there) >= MaxStack(j.e.id)) then break end
                r.full[At(bag, slot)] = true
                bag, slot = Target(j, r)
            end
            if not bag then
                j.final, r.bagsFull = true, true                          -- no room for it: the others may still go home
            else
                local there = Raw(bag, slot)
                local src, waiting = Source(j.e, r.used)
                if (there and there.isLocked == true) or (not src and waiting) then
                    j.since = j.since or GetTime()                        -- the next pass
                    if GetTime() - j.since > LOCK_SECS then j.left, j.final, r.locked = 0, true, r.locked + 1 end
                elseif not src then
                    j.missing, j.left, j.final = j.left, 0, true          -- no longer in the bank
                elseif MoveBack(r, j, src, bag, slot, there) then
                    j.since = nil
                    fired = fired + 1
                    r.fired = r.fired + 1
                end
            end
        end
    end
    return r.list[r.at] == nil
end

-- The server's word on this pass: a stack that did not arrive is owed again, and given up after a second try.
local function CheckBack(r, last)
    for _, m in ipairs(r.moved) do
        local info = Raw(m.bag, m.slot)
        local have = KeyOf(info) == m.j.e.key and Count(info) or 0
        if have < m.before + m.amount then
            local j = m.j
            j.left, j.back = j.left + m.amount, j.back - m.amount
            j.tries = (j.tries or 0) + 1
            if not last and j.tries >= TRIES then j.stuck, j.left, j.final = true, 0, true end
        end
    end
    r.moved = {}
end

local function Back(byHand)
    if not M.on then
        if byHand then ns.say("bankall: switch it on first, with /pt bankall on.") end
        return
    end
    if run then
        if byHand then ns.say("bankall: still moving; press again once it is done, or /pt bankall stop.") end
        return
    end
    if not Open() then ns.say("bankall: open the bank first.") return end
    if InCombatLockdown and InCombatLockdown() then ns.say("bankall: not in a fight.") return end
    if not (C_Container and C_Container.PickupContainerItem and C_Timer and C_Timer.After) then
        ns.say("bankall: this client has no way to move a bag item.")
        return
    end
    if Cursor() then ns.say("bankall: something is on the cursor: put it down first.") return end
    local away = Away()
    if #away == 0 then ns.say("bankall: nothing of yours is waiting in the bank.") return end
    local list = {}
    for _, e in ipairs(away) do list[#list + 1] = { e = e, left = tonumber(e.n) or 1, back = 0 } end
    run = { kind = "back", list = list, at = 1, taken = {}, used = {}, full = {}, moved = {}, locked = 0, pass = 1, fired = 0 }
    Draw()
    Step(run)
end

-------------------------------------------------------------------------------
-- Each lot, each pass, the end of a run, and what it says
-------------------------------------------------------------------------------
function Step(r)
    if run ~= r then return end
    local why = Halt(r)
    if why then return Finish(r, why) end
    local ok, made = pcall(r.kind == "in" and FireIn or FireBack, r)
    if not ok then
        M.err = tostring(made)
        if run == r then Finish(r, "An error stopped it") end
        return
    end
    if run ~= r then return end
    Draw()
    if made then Wait(r, 0) else C_Timer.After(FRAME, function() Step(r) end) end
end

-- Whether a slot this pass touched is still waiting for the server.
local function Busy(r)
    for _, m in ipairs(r.moved) do
        if r.kind == "in" then
            if m.e and (Locked(m.e.bag, m.e.slot) or Locked(m.e.tb, m.e.ts)) then return true end
        elseif Locked(m.bag, m.slot) or Locked(m.sb, m.ss) then
            return true
        end
    end
    return false
end

-- The next pass, if anything is left to try.
local function NextPass(r)
    if r.pass >= PASSES then return false end
    if r.kind == "in" then
        if #r.next == 0 then return false end
        r.queue, r.next = r.next, {}
    else
        local any = false
        for _, j in ipairs(r.list) do if j.left > 0 and not j.final then any = true break end end
        if not any then return false end
        r.taken, r.used = {}, {}
    end
    r.at, r.pass = 1, r.pass + 1
    return true
end

-- After a pass: wait for every slot it touched to settle, then look at what landed, and start the next pass or finish.
function Wait(r, polls)
    if run ~= r then return end
    local why = Halt(r)
    if why then return Finish(r, why) end
    if Busy(r) and polls * POLL < LOCK_SECS then
        C_Timer.After(POLL, function() Wait(r, polls + 1) end)
        return
    end
    local fired = r.fired
    local ok, err = pcall(r.kind == "in" and CheckIn or CheckBack, r)
    if not ok then
        M.err = tostring(err)
        return Finish(r, "An error stopped it")
    end
    r.fired = 0
    if not NextPass(r) then return Finish(r) end
    Draw()
    -- a pass that moved nothing waits on locks: give them a moment
    C_Timer.After(fired > 0 and 0 or 0.2, function() Step(r) end)
end

local function Pending(r)
    local n = 0
    if r.kind == "in" then
        for _, j in ipairs(r.all) do if j.state ~= nil then n = n + 1 end end
        return n, #r.all
    end
    for _, j in ipairs(r.list) do if j.left <= 0 or j.final then n = n + 1 end end
    return n, #r.list
end

local function SayIn(r)
    local went = #r.done
    local stay = r.stay
    local locked, refused, left, nowhere = stay.locked, 0, 0, false
    for _, j in ipairs(r.all) do
        if j.state == "locked" then locked = locked + 1
        elseif j.state == "refused" then refused = refused + 1
        elseif j.state == nil or j.state == "nowhere" then
            left = left + 1
            if j.state == "nowhere" then nowhere = true end
        end
    end
    local note = r.note or (nowhere and "The bank is full") or nil
    local line = went > 0 and ("bankall: %d %s went into the bank"):format(went, Plural(went, "stack"))
        or "bankall: nothing went into the bank"
    local kept = {}
    if stay.kept > 0 then kept[#kept + 1] = ("%d kept"):format(stay.kept) end
    if stay.nobank > 0 then kept[#kept + 1] = ("%d the bank will not take (%s)"):format(stay.nobank, table.concat(stay.names, ", ")) end
    if locked > 0 then kept[#kept + 1] = ("%d locked"):format(locked) end
    if refused > 0 then kept[#kept + 1] = ("%d the game would not move"):format(refused) end
    if #kept > 0 then line = line .. "; left in your bags: " .. table.concat(kept, ", ") end
    line = line .. "."
    if note and left > 0 then
        line = line .. (" %s: %d more %s still in your bags."):format(note, left, Plural(left, "stack is", "stacks are"))
    elseif note == "An error stopped it" then
        line = line .. " " .. note .. "."
    end
    if went > 0 then line = line .. " /pt bankall back, or the button here, puts them back." end
    ns.say(line)
end

local function SayBack(r)
    local back, elsewhere, still, gone, stuck = 0, 0, 0, {}, 0
    for _, j in ipairs(r.list) do
        if j.back > 0 and j.left <= 0 and not j.missing and not j.stuck then
            back = back + 1
            if j.elsewhere then elsewhere = elsewhere + 1 end
        end
        if j.missing then gone[#gone + 1] = { id = j.e.id, link = j.e.link, n = j.missing } end
        if j.stuck then stuck = stuck + 1 end
        if j.left > 0 then still = still + 1 end
    end
    local line = back > 0 and ("bankall: %d %s back in your bags"):format(back, Plural(back, "stack is", "stacks are"))
        or "bankall: nothing came back"
    if elsewhere > 0 then
        line = line .. (", %d of them in other slots (%s had been taken)"):format(elsewhere, elsewhere == 1 and "its own" or "theirs")
    end
    line = line .. "."
    if #gone > 0 then
        line = line .. (" No longer in the bank, and off the list: %s."):format(table.concat(Words(gone), ", "))
    end
    if stuck > 0 then line = line .. (" %d the game would not move %s still in the bank."):format(stuck, stuck == 1 and "is" or "are") end
    if r.locked > 0 then line = line .. (" %d stayed locked and %s still in the bank."):format(r.locked, r.locked == 1 and "is" or "are") end
    if still > 0 then
        line = line .. (" %s: %d %s still in the bank."):format(r.note or (r.bagsFull and "Your bags are full") or "Not all of it came",
            still, Plural(still, "stack is", "stacks are"))
    elseif r.note == "An error stopped it" then
        line = line .. " " .. r.note .. "."
    end
    ns.say(line)
end

-- The end of a run: wait for what is still on its way, take the server's last word, put the record right and say one
-- line.
local function Settle(r, polls)
    if Busy(r) and polls * POLL < LOCK_SECS then
        C_Timer.After(POLL, function() Settle(r, polls + 1) end)
        return
    end
    if r.kind == "in" then
        CheckIn(r, true)
        SayIn(r)
    else
        CheckBack(r, true)
        for _, j in ipairs(r.list) do
            if j.missing or (j.back >= (tonumber(j.e.n) or 1)) then
                Drop(j.e)
            elseif j.back > 0 then
                j.e.n = (tonumber(j.e.n) or 1) - j.back              -- part of it came back; the rest waits
            end
        end
        SayBack(r)
        Tidy()
    end
    Draw()
end

function Finish(r, note)
    if run ~= r then return end
    run = nil
    r.note = note
    Settle(r, 0)
    Draw()
end

local function Stop()
    if not run then ns.say("bankall: nothing is moving.") return end
    run.stop = true
    Step(run)
end

-------------------------------------------------------------------------------
-- The panel
-------------------------------------------------------------------------------
local function Flat(parent, w, h, text, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.bg:SetColorTexture(0.14, 0.14, 0.16, 1)
    b.label = b:CreateFontString(nil, "OVERLAY")
    b.label:SetFont(STANDARD_TEXT_FONT, 12, "")
    b.label:SetPoint("CENTER")
    b.words = text
    b.label:SetText(text)
    b:RegisterForClicks("LeftButtonUp")
    b:SetScript("OnClick", function()
        local ok, err = pcall(onClick)
        if not ok then M.err = tostring(err) end
    end)
    b:SetScript("OnLeave", function(self)
        self.bg:SetColorTexture(0.14, 0.14, 0.16, 1)
        if GameTooltip then GameTooltip:Hide() end
    end)
    return b
end

local function Say(b, text, dim)
    b.words = text
    b.label:SetText(text)
    if dim then b.label:SetTextColor(0.55, 0.57, 0.62) else b.label:SetTextColor(1, 1, 1) end
end

local function Tip(b, title, lines, foot)
    b:SetScript("OnEnter", function(self)
        self.bg:SetColorTexture(0.22, 0.22, 0.26, 1)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine(title, 1, 1, 1)
        local list = lines()
        for i, text in ipairs(list) do
            if i > 14 then GameTooltip:AddLine(("and %d more"):format(#list - 14), 0.6, 0.6, 0.6) break end
            GameTooltip:AddLine(text, 0.85, 0.85, 0.85, true)
        end
        if foot then GameTooltip:AddLine(foot, 0.6, 0.6, 0.6, true) end
        GameTooltip:Show()
    end)
end

local function Place(f)
    local at = type(M.db.at) == "table" and M.db.at or AT
    f:ClearAllPoints()
    f:SetPoint(at[1] or "TOP", UIParent, at[1] or "TOP", tonumber(at[2]) or 0, tonumber(at[3]) or -190)
end

local function MakePanel()
    local f = CreateFrame("Frame", "PocketTweaksBankAll", UIParent)
    f:SetSize(300, 62)
    f:SetFrameStrata("HIGH")
    Place(f)
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.05, 0.05, 0.06, 0.95)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, _, x, y = self:GetPoint()
        if point and tonumber(x) and tonumber(y) then M.db.at = { point, math.floor(x + 0.5), math.floor(y + 0.5) } end
    end)
    f.title = f:CreateFontString(nil, "OVERLAY")
    f.title:SetFont(STANDARD_TEXT_FONT, 12, "")
    f.title:SetPoint("TOPLEFT", 10, -8)
    f.title:SetText("|cff7fd4ffPocket|r  your bags and the bank")
    f.line = f:CreateFontString(nil, "OVERLAY")
    f.line:SetFont(STANDARD_TEXT_FONT, 11, "")
    f.line:SetPoint("TOPRIGHT", -10, -9)
    f.line:SetTextColor(0.6, 0.62, 0.66)
    f.empty = Flat(f, 138, 22, "Empty bags", function() if run and run.kind == "in" then Stop() else Empty(true) end end)
    f.empty:SetPoint("BOTTOMLEFT", 8, 8)
    Tip(f.empty, "Into the bank: every stack in your bags", function()
        local go, stay = PlanIn()
        local t = Words(go)
        if stay.kept > 0 then t[#t + 1] = ("|cff999999%d kept in your bags (this tweak's page lists them)|r"):format(stay.kept) end
        return t
    end, "Each comes back to the slot it came from with Put back.")
    f.back = Flat(f, 138, 22, "Put back", function() if run and run.kind == "back" then Stop() else Back(true) end end)
    f.back:SetPoint("BOTTOMRIGHT", -8, 8)
    Tip(f.back, "Back to your bags, each to the slot it came from", function() return Words(Away()) end)
    return f
end

function Draw()
    if not (M.on and M.db.panel ~= false and Open()) then
        if panel then panel:Hide() end
        return
    end
    panel = panel or MakePanel()
    local away = #Away()
    if run then
        local at, total = Pending(run)
        panel.lineWords = (run.kind == "in" and "Into the bank: %d of %d" or "Back to your bags: %d of %d"):format(at, total)
        Say(panel.empty, run.kind == "in" and "Stop" or "Empty bags", run.kind ~= "in")
        Say(panel.back, run.kind == "back" and "Stop" or "Put back", run.kind ~= "back")
    else
        local go = PlanIn()
        panel.lineWords = away > 0 and ("%d %s of yours in the bank"):format(away, Plural(away, "stack")) or "nothing of yours in the bank"
        Say(panel.empty, ("Empty bags (%d)"):format(#go), #go == 0)
        Say(panel.back, ("Put back (%d)"):format(away), away == 0)
    end
    panel.line:SetText(panel.lineWords)
    panel:Show()
end

-------------------------------------------------------------------------------
-- Commands, state and the page
-------------------------------------------------------------------------------
local function ItemOf(text)
    text = text or ""
    local id = tonumber(text:match("item:(%d+)")) or tonumber(text:match("^%s*(%d+)%s*$"))
    return id, text:match("|h%[(.-)%]|h")
end

local function Keep(id, on)
    if not id then return end
    if on then Keeps()[id] = true else Keeps()[id] = nil end
    if Open() then Draw() end
end

local function When(t)
    if not (t and date) then return nil end
    local ok, s = pcall(date, "%H:%M on %d %b", t)
    return ok and s or nil
end

function M:Status()
    local away = #Away()
    local me = Me()
    local kept = #KeptList()
    local where = away > 0 and ("%d %s from your bags %s in the bank%s"):format(away, Plural(away, "stack"), away == 1 and "is" or "are",
        (me and When(me.at)) and (" (put in at " .. When(me.at) .. ")") or "")
        or "nothing of yours waiting in the bank"
    local s = ("%s; %d %s kept in your bags"):format(where, kept, Plural(kept, "item"))
    if run then s = s .. (run.kind == "in" and "; moving into the bank now" or "; putting back now") end
    return s
end

local function List()
    local away = Away()
    if #away == 0 then ns.say("bankall: nothing of yours is waiting in the bank.") return end
    ns.say(("bankall: %d %s of yours in the bank:"):format(#away, Plural(#away, "stack")))
    for _, e in ipairs(away) do
        print(("  %s%s, from bag %d slot %d"):format(NameOf(e.id, e.link), (tonumber(e.n) or 1) > 1 and (" x" .. e.n) or "", e.bag, e.slot))
    end
end

function M:Command(rest)
    local word, more = (rest or ""):match("^(%S*)%s*(.-)%s*$")
    word = (word or ""):lower()
    if word == "" or word == "empty" or word == "in" then
        if word == "" and not Open() then
            ns.say("bankall: " .. M:Status() .. ".")
            print("  At the bank: /pt bankall empties your bags into it, /pt bankall back puts them back. Also: keep <item> | unkeep <item> | list | stop | forget | reagent on | off")
            return
        end
        Empty(true)
    elseif word == "back" or word == "out" then
        Back(true)
    elseif word == "stop" then
        Stop()
    elseif word == "list" then
        List()
    elseif word == "keep" or word == "unkeep" then
        local id, name = ItemOf(more)
        if not id then
            if word == "unkeep" then ns.say("bankall: which item? /pt bankall unkeep <shift-click it, or its number>.") return end
            local t = {}
            for _, k in ipairs(KeptList()) do t[#t + 1] = NameOf(k) end
            ns.say(#t > 0 and ("bankall: kept in your bags: %s."):format(table.concat(t, ", "))
                or "bankall: nothing is kept; /pt bankall keep <shift-click an item> keeps one.")
            return
        end
        Keep(id, word == "keep")
        ns.say(("bankall: %s %s."):format(name or NameOf(id), word == "keep" and "stays in your bags when they are emptied" or "goes into the bank with the rest"))
    elseif word == "forget" then
        local n = #Away()
        local me = Me()
        if me then me.stacks = {} end
        Tidy()
        ns.say(("bankall: forgotten: %d %s. Put back has nothing to bring now."):format(n, Plural(n, "stack")))
        Draw()
    elseif word == "reagent" and (more == "on" or more == "off") then
        if more == "on" then M.db.reagent = nil else M.db.reagent = false end
        ns.say(more == "on" and "bankall: the reagent bag is emptied with the rest." or "bankall: the reagent bag is left as it is.")
        Draw()
    elseif word == "panel" and (more == "on" or more == "off") then
        if more == "on" then M.db.panel = nil else M.db.panel = false end
        ns.say(more == "on" and "bankall: the panel shows at the bank." or "bankall: no panel at the bank; the commands still work.")
        Draw()
    elseif word == "reset" then
        M.db.at = nil
        if panel then Place(panel) end
        ns.say("bankall: the panel is back in its first place.")
    else
        ns.say("bankall: " .. M:Status() .. ".")
        print("  /pt bankall | back | stop | list | keep <item> | unkeep <item> | forget | reagent on | off | panel on | off | reset")
    end
end

local watched, listener = 0, nil
local function Watch(self, elapsed)
    watched = watched + (tonumber(elapsed) or 0)
    if watched < 0.5 then return end
    watched = 0
    if not Open() then
        self:SetScript("OnUpdate", nil)
        self:UnregisterEvent("BAG_UPDATE_DELAYED")
        Draw()
    end
end

function M:Init()
    if not M.db.seeded then                                       -- the first time: the Hearthstone stays in the bags
        Keeps()[HEARTHSTONE] = true
        M.db.seeded = true
    end
    local ev = CreateFrame("Frame")
    listener = ev
    for _, event in ipairs({ "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "PLAYER_INTERACTION_MANAGER_FRAME_SHOW", "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" }) do
        pcall(ev.RegisterEvent, ev, event)
    end
    ev:SetScript("OnEvent", function(self, event, kind)
        if event == "BAG_UPDATE_DELAYED" then
            if not run then Draw() end
            return
        end
        local banker = false
        for _, t in ipairs(BankerTypes()) do if kind == t then banker = true end end
        if event == "BANKFRAME_OPENED" or (event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" and banker) then
            bankOpen = true
        elseif event == "BANKFRAME_CLOSED" or (event == "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" and banker) then
            bankOpen = false
        else
            return
        end
        if Open() then
            self:RegisterEvent("BAG_UPDATE_DELAYED")
            watched = 0
            self:SetScript("OnUpdate", Watch)
        else
            self:UnregisterEvent("BAG_UPDATE_DELAYED")
            self:SetScript("OnUpdate", nil)
        end
        Draw()
    end)
end

function M:Toggled()
    if not M.on and run then run.stop = true; Step(run) end
    Draw()
end

M.name = "Bags to the bank and back"
M.group = "world"
M.desc = "At the bank, one press puts everything in your bags into the bank, quest items and bound items too, but not what you keep here. Another press, on any later visit, brings every stack back to the bag and slot it came from. A slot taken since gets the nearest empty one, and chat says so. The key ring is never touched."
M.options = {
    { type = "toggle", label = "Show the buttons at the bank",
      tip = "A small panel while the bank is open, with Empty bags and Put back. Off, /pt bankall and /pt bankall back still work.",
      get = function() return M.db.panel ~= false end,
      set = function(on) if on then M.db.panel = nil else M.db.panel = false end; Draw() end },
    { type = "toggle", label = "Empty the reagent bag too",
      tip = "Off: the reagent bag is left as it is, whatever it holds.",
      get = function() return M.db.reagent ~= false end,
      set = function(on) if on then M.db.reagent = nil else M.db.reagent = false end; Draw() end },
    { type = "button", label = "Empty my bags into the bank", tip = "At the bank.", func = function() Empty(true) end },
    { type = "button", label = "Put them back", tip = "At the bank: each stack to the bag and slot it came from.", func = function() Back(true) end },
}
local FIXED = #M.options

-- The window asks for this each time the tweak is selected: the keep list, and what is in the bank now.
function M:BuildOptions()
    local o = M.options
    for i = #o, FIXED + 1, -1 do o[i] = nil end
    local kept = KeptList()
    o[#o + 1] = { type = "header", label = ("Kept in your bags (%d)"):format(#kept) }
    o[#o + 1] = { type = "note", lines = 2,
                  label = "These stay in your bags when they are emptied, on every character of this account. Every stack of the item is kept." }
    for _, id in ipairs(kept) do
        o[#o + 1] = { type = "item", id = id, label = NameOf(id), remove = function() Keep(id, false) end }
    end
    o[#o + 1] = { type = "drop", label = "Drop an item here to keep it in your bags",
                  tip = "Pick the item up from your bags, then click here with it.",
                  func = function(id) Keep(id, true) end }
    local away = #Away()
    o[#o + 1] = { type = "header", label = "In the bank" }
    o[#o + 1] = { type = "note", label = away > 0 and ("%d %s of this character's %s waiting there to come back."):format(away, Plural(away, "stack"), away == 1 and "is" or "are")
                  or "Nothing of this character's is waiting there." }
    if away > 0 then
        o[#o + 1] = { type = "button", label = "Forget what went in", confirm = true,
                      tip = "Once you have taken it all out by hand. Nothing in the bank is moved.",
                      func = function() M:Command("forget") end }
    end
end

M._test = { Key = Key, PlanIn = PlanIn, Open = Open, Away = Away, Panel = function() return panel end, Batch = function(n) BATCH = n end,
            Running = function() return run end, BankBags = BankBags, Watch = function() watched = 1; Watch(listener, 0) end }
