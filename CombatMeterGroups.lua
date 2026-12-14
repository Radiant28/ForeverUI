local _, ui = ...

-- Pure geometry of docked meter windows. A group is a tree: a leaf is a window (any table without `kids`),
-- a split is { dir = "h" | "v", kids = { ... } }. "h" lays its kids left to right, top edges aligned, and they
-- share one height; "v" lays them top to bottom, left edges aligned, and they share one width. Offsets grow
-- right (x) and down (y) from the top-left corner of the group. No WoW API here: tests/CombatMeterGroups.lua.
local G = {}
ui.CombatMeterGroups = G

local function isSplit(node)
    return type(node) == "table" and type(node.kids) == "table"
end
G.IsSplit = isSplit

function G.Leaves(node, out)
    out = out or {}
    if isSplit(node) then
        for _, kid in ipairs(node.kids) do G.Leaves(kid, out) end
    elseif node ~= nil then
        out[#out + 1] = node
    end
    return out
end

function G.Contains(node, leaf)
    if node == leaf then return true end
    if not isSplit(node) then return false end
    for _, kid in ipairs(node.kids) do
        if G.Contains(kid, leaf) then return true end
    end
    return false
end

-- size(leaf) -> width, height. The kid holding `pinned` (else the first kid) decides the shared size.
function G.Natural(node, size, pinned)
    if not isSplit(node) then return size(node) end
    local horizontal = node.dir == "h"
    local sum, cross, crossSet = 0, 0, false
    for _, kid in ipairs(node.kids) do
        local w, h = G.Natural(kid, size, pinned)
        sum = sum + (horizontal and w or h)
        if not crossSet or (pinned and G.Contains(kid, pinned)) then
            cross, crossSet = horizontal and h or w, true
        end
    end
    if horizontal then return sum, cross end
    return cross, sum
end

-- Gives the subtree the outer size width x height; set(leaf, width, height) stores each window's share.
-- Along the split, kids keep their natural length and one kid (the last one not holding `pinned`) takes the rest.
function G.Fit(node, width, height, size, pinned, set)
    if not isSplit(node) then
        set(node, width, height)
        return
    end
    local horizontal = node.dir == "h"
    local lengths, total = {}, 0
    for i, kid in ipairs(node.kids) do
        local w, h = G.Natural(kid, size, pinned)
        lengths[i] = horizontal and w or h
        total = total + lengths[i]
    end
    local spare = #node.kids
    for i = #node.kids, 1, -1 do
        if not (pinned and G.Contains(node.kids[i], pinned)) then spare = i break end
    end
    lengths[spare] = lengths[spare] + (horizontal and width or height) - total
    for i, kid in ipairs(node.kids) do
        if horizontal then
            G.Fit(kid, lengths[i], height, size, pinned, set)
        else
            G.Fit(kid, width, lengths[i], size, pinned, set)
        end
    end
end

-- shown(leaf) -> the width and height the window has on screen (a collapsed window is only its header).
-- Returns { [leaf] = { x, y, w, h } } and the size of the whole group.
function G.Offsets(node, shown, x, y, out)
    x, y, out = x or 0, y or 0, out or {}
    if not isSplit(node) then
        local w, h = shown(node)
        out[node] = { x = x, y = y, w = w, h = h }
        return out, w, h
    end
    local horizontal = node.dir == "h"
    local along, cross = 0, 0
    for _, kid in ipairs(node.kids) do
        local _, w, h = G.Offsets(kid, shown, horizontal and x + along or x, horizontal and y or y + along, out)
        along = along + (horizontal and w or h)
        cross = math.max(cross, horizontal and h or w)
    end
    if horizontal then return out, along, cross end
    return out, cross, along
end

-- side: where `leaf` goes next to `target` (LEFT, RIGHT, TOP, BOTTOM). The new window spans the whole side.
function G.Join(target, leaf, side)
    local dir = (side == "LEFT" or side == "RIGHT") and "h" or "v"
    local before = side == "LEFT" or side == "TOP"
    local kids = {}
    if isSplit(target) and target.dir == dir then
        for i, kid in ipairs(target.kids) do kids[i] = kid end
    else
        kids[1] = target
    end
    table.insert(kids, before and 1 or #kids + 1, leaf)
    return { dir = dir, kids = kids }
end

-- Rebuilds a tree from rectangles { leaf, x, y, w, h } (y grows down) that touch edge to edge; nil when the
-- windows do not form rows and columns that the layout above would reproduce.
function G.Carve(items, tol)
    tol = tol or 0.5
    if #items == 0 then return end
    if #items == 1 then return items[1].leaf end
    for _, dir in ipairs({ "h", "v" }) do
        local pos, len, crossPos = dir == "h" and "x" or "y", dir == "h" and "w" or "h", dir == "h" and "y" or "x"
        local sorted = {}
        for i, item in ipairs(items) do sorted[i] = item end
        table.sort(sorted, function(a, b)
            if math.abs(a[pos] - b[pos]) > tol then return a[pos] < b[pos] end
            return a[crossPos] < b[crossPos]
        end)
        local parts, current, reach, ok = {}, {}, nil, true
        for _, item in ipairs(sorted) do
            if reach and item[pos] >= reach - tol then
                if item[pos] > reach + tol then ok = false break end
                parts[#parts + 1] = current
                current = {}
            end
            current[#current + 1] = item
            reach = math.max(reach or -math.huge, item[pos] + item[len])
        end
        parts[#parts + 1] = current
        if ok and #parts > 1 then
            local start = math.huge
            for _, item in ipairs(items) do start = math.min(start, item[crossPos]) end
            local kids = {}
            for _, part in ipairs(parts) do
                local first = math.huge
                for _, item in ipairs(part) do first = math.min(first, item[crossPos]) end
                local kid = math.abs(first - start) <= tol and G.Carve(part, tol)
                if not kid then ok = false break end
                -- A kid split the same way as its parent folds into it.
                if isSplit(kid) and kid.dir == dir then
                    for _, grandkid in ipairs(kid.kids) do kids[#kids + 1] = grandkid end
                else
                    kids[#kids + 1] = kid
                end
            end
            if ok then return { dir = dir, kids = kids } end
        end
    end
end

local function touching(a, b, tol)
    local overlapX = math.min(a.x + a.w, b.x + b.w) - math.max(a.x, b.x)
    local overlapY = math.min(a.y + a.h, b.y + b.h) - math.max(a.y, b.y)
    local besideX = math.abs(a.x + a.w - b.x) <= tol or math.abs(b.x + b.w - a.x) <= tol
    local besideY = math.abs(a.y + a.h - b.y) <= tol or math.abs(b.y + b.h - a.y) <= tol
    return (besideX and overlapY > tol) or (besideY and overlapX > tol)
end

-- What is left of a group after a window leaves: the whole set if it still forms a tree, else each touching
-- cluster that does, else single windows. Returns a list of nodes (a lone leaf is a free window).
function G.Split(items, tol)
    tol = tol or 0.5
    local whole = G.Carve(items, tol)
    if whole then return { whole } end
    local cluster, result = {}, {}
    for i = 1, #items do cluster[i] = i end
    local function root(i)
        while cluster[i] ~= i do i = cluster[i] end
        return i
    end
    for i = 1, #items do
        for j = i + 1, #items do
            if touching(items[i], items[j], tol) then cluster[root(j)] = root(i) end
        end
    end
    local sets, order = {}, {}
    for i, item in ipairs(items) do
        local r = root(i)
        if not sets[r] then sets[r] = {} order[#order + 1] = r end
        table.insert(sets[r], item)
    end
    for _, r in ipairs(order) do
        local tree = G.Carve(sets[r], tol)
        if tree then
            result[#result + 1] = tree
        else
            for _, item in ipairs(sets[r]) do result[#result + 1] = item.leaf end
        end
    end
    return result
end

-- Saved form: a leaf is its key, a split is { "h" | "v", kid, kid, ... }.
function G.Serialize(node, keyOf)
    if not isSplit(node) then return keyOf(node) end
    local out = { node.dir }
    for _, kid in ipairs(node.kids) do out[#out + 1] = G.Serialize(kid, keyOf) end
    return out
end

-- leafOf(key) returns the window or nil; missing windows drop out and splits left with one kid dissolve.
function G.Deserialize(saved, leafOf)
    if type(saved) ~= "table" then return leafOf(saved) end
    local dir = saved[1]
    if dir ~= "h" and dir ~= "v" then return end
    local kids = {}
    for i = 2, #saved do
        local kid = G.Deserialize(saved[i], leafOf)
        if isSplit(kid) and kid.dir == dir then
            for _, grandkid in ipairs(kid.kids) do kids[#kids + 1] = grandkid end
        elseif kid ~= nil then
            kids[#kids + 1] = kid
        end
    end
    if #kids == 0 then return end
    if #kids == 1 then return kids[1] end
    return { dir = dir, kids = kids }
end
