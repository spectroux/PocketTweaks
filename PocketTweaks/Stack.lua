-- Lines that share a spot make room for each other.
--
-- Several tweaks put a line on the screen, and some of their usual places touch. A line that stands at its usual
-- place joins a column here. While two of a column are up and would touch, the later one steps along just far enough
-- to clear the first, and steps back when the first goes. A line you have placed yourself (its own "y" or "move")
-- has left the column and stays exactly where you put it. Nothing here is a tweak: there is nothing to tick.
--
--     ns.Stack(column, frame, home)    column: "top" (from the top edge, stepping down),
--                                              "under" (below the middle, stepping down),
--                                              "over" (above the middle, stepping up)
--                                      home(): the usual y of the line, or nil once the player has placed it
--                                      (call it again whenever the tweak has placed its line itself)

local _, ns = ...

local GAP = 4
local COLUMNS = {
    top = { point = "TOP", step = -1, half = 0 },
    under = { point = "CENTER", step = -1, half = 0.5 },
    over = { point = "CENTER", step = 1, half = 0.5 },
}
local lines, busy = { top = {}, under = {}, over = {} }, false

local function High(frame)
    local ok, h = pcall(frame.GetHeight, frame)
    return ok and ns.plain(h) and type(h) == "number" and h or 0
end

function ns.Restack(column)
    local col, list = COLUMNS[column], lines[column]
    if not col or busy then return end
    local up = {}
    for _, e in ipairs(list) do
        local y = e.frame:IsShown() and e.home() or nil
        if y then up[#up + 1] = { e = e, y = y } end
    end
    table.sort(up, function(a, b)
        if a.y ~= b.y then return (a.y - b.y) * col.step < 0 end
        return a.e.order < b.e.order
    end)
    busy = true
    local edge
    for _, u in ipairs(up) do
        local h, y = High(u.e.frame), u.y
        local near = y - col.step * h * col.half              -- the side that faces the line before it
        if edge and (near - edge) * col.step < GAP then
            y = y + (edge + col.step * GAP - near)
            near = edge + col.step * GAP
        end
        edge = near + col.step * h
        u.e.frame:ClearAllPoints()
        u.e.frame:SetPoint(col.point, UIParent, col.point, 0, y)
    end
    busy = false
end

function ns.Stack(column, frame, home)
    local list = lines[column]
    if not list or not frame or type(home) ~= "function" then return end
    for _, e in ipairs(list) do if e.frame == frame then return ns.Restack(column) end end
    list[#list + 1] = { frame = frame, home = home, order = #list + 1 }
    if frame.HookScript then
        local function Again() ns.Restack(column) end
        frame:HookScript("OnShow", Again)
        frame:HookScript("OnHide", Again)
    end
    ns.Restack(column)
end
