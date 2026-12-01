-- Groups of docked meter windows (CombatMeterGroups.lua): pure tree geometry, no WoW API.
local ui = {}
assert(loadfile("CombatMeterGroups.lua"))("ForeverUI", ui)
local G = ui.CombatMeterGroups

local failures = 0
local function check(cond, label)
    if not cond then
        failures = failures + 1
        print("FAIL: " .. label)
    end
end
local function near(a, b) return math.abs(a - b) < 0.001 end

local function win(name, w, h, collapsed)
    return { name = name, w = w, h = h, collapsed = collapsed }
end
local function size(leaf) return leaf.w, leaf.h end
local function shown(leaf) return leaf.w, leaf.collapsed and 29 or leaf.h end
local function set(leaf, w, h) leaf.w, leaf.h = w, h end
local function refit(tree, pinned)
    local w, h = G.Natural(tree, size, pinned)
    G.Fit(tree, w, h, size, pinned, set)
end
local function names(tree)
    if not G.IsSplit(tree) then return tree.name end
    local parts = {}
    for i, kid in ipairs(tree.kids) do parts[i] = names(kid) end
    return tree.dir .. "(" .. table.concat(parts, ",") .. ")"
end
local function items(tree, skip)
    local spots, list = G.Offsets(tree, shown), {}
    for _, leaf in ipairs(G.Leaves(tree)) do
        if leaf ~= skip then
            local s = spots[leaf]
            list[#list + 1] = { leaf = leaf, x = s.x, y = s.y, w = s.w, h = s.h }
        end
    end
    return list
end

-- A pair side by side shares the height of the window it docked to.
local damage, healing = win("D", 240, 160), win("H", 200, 120)
local pair = G.Join(damage, healing, "RIGHT")
check(names(pair) == "h(D,H)", "pair joins left to right")
refit(pair, damage)
check(healing.h == 160 and healing.w == 200, "docked window takes the anchor height, keeps its width")
local spots, width, height = G.Offsets(pair, shown)
check(near(spots[healing].x, 240) and near(spots[healing].y, 0), "right window starts at the anchor's right edge")
check(near(width, 440) and near(height, 160), "pair size")

-- A window docked on top of the pair spans both windows.
local top = win("T", 300, 100)
local tree = G.Join(pair, top, "TOP")
check(names(tree) == "v(T,h(D,H))", "window on top wraps the pair")
refit(tree, damage)
check(near(top.w, 440) and near(top.h, 100), "top window spans the pair")
spots = G.Offsets(tree, shown)
check(near(spots[top].x, 0) and near(spots[top].y, 0), "top window is the corner")
check(near(spots[damage].y, 100) and near(spots[healing].x, 240) and near(spots[healing].y, 100),
    "pair sits under the top window")
check(G.Leaves(tree)[1] == top, "the top-left window leads the group")

-- A window on the right of a stack becomes a column next to the whole stack.
local threat = win("X", 180, 90)
local wide = G.Join(tree, threat, "RIGHT")
check(names(wide) == "h(v(T,h(D,H)),X)", "window on the right of a stack")
refit(wide, top)
check(near(threat.h, 260), "right window spans the stack height")
check(near(top.w, 440), "stack keeps its width")

-- The same direction folds instead of nesting.
local row = G.Join(G.Join(win("A", 100, 50), win("B", 100, 50), "RIGHT"), win("C", 100, 50), "RIGHT")
check(names(row) == "h(A,B,C)", "row of three is flat")
check(names(G.Join(row, win("Z", 100, 50), "LEFT")) == "h(Z,A,B,C)", "left side goes first")

-- Resizing a member: the resized window keeps its size and the rest follow.
refit(tree, damage)
damage.w = 300
refit(tree, damage)
check(near(top.w, 500) and near(healing.w, 200), "wider bottom window stretches the top one")
top.w = 560
refit(tree, top)
check(near(damage.w, 300) and near(healing.w, 260), "wider top window: the last bottom window takes the rest")
healing.h = 200
refit(tree, healing)
check(near(damage.h, 200), "taller right window: its row neighbour follows")

-- Collapsed windows show only their header; windows under them move up.
local stack = G.Join(win("U", 200, 150, true), win("L", 200, 150), "BOTTOM")
spots, width, height = G.Offsets(stack, shown)
check(near(spots[stack.kids[2]].y, 29) and near(height, 179), "window under a collapsed one moves up")

-- Leaving a group: what still forms rows and columns stays together.
local left = G.Leaves(tree)[2]
local rest = G.Split(items(tree, top))
check(#rest == 1 and names(rest[1]) == "h(D,H)", "the pair survives when the top window leaves")
rest = G.Split(items(tree, left))
check(#rest == 2 and rest[1].name and rest[2].name, "top and right windows part when the bottom-left one leaves")
local three = G.Join(G.Join(win("P", 100, 50), win("Q", 100, 50), "RIGHT"), win("R", 100, 50), "RIGHT")
rest = G.Split(items(three, three.kids[2]))
check(#rest == 2 and not G.IsSplit(rest[1]) and not G.IsSplit(rest[2]), "row of three without the middle: two singles")
rest = G.Split(items(three, three.kids[1]))
check(#rest == 1 and names(rest[1]) == "h(Q,R)", "row of three without the first: pair")

-- A 2x2 grid without one corner keeps the full row and column it can.
local a, b, c, d = win("a", 100, 60), win("b", 100, 60), win("c", 100, 60), win("d", 100, 60)
local grid = G.Join(G.Join(a, b, "RIGHT"), G.Join(c, d, "RIGHT"), "BOTTOM")
check(names(grid) == "v(h(a,b),h(c,d))", "grid")
rest = G.Split(items(grid, b))
check(#rest == 1 and names(rest[1]) == "v(a,h(c,d))", "grid without the top-right corner")

-- Saved form round trip; missing windows drop out.
local byKey = { T = top, D = damage, H = healing }
local saved = G.Serialize(tree, function(leaf) return leaf.name end)
check(saved[1] == "v" and saved[2] == "T" and type(saved[3]) == "table" and saved[3][1] == "h", "saved form")
local back = G.Deserialize(saved, function(key) return byKey[key] end)
check(names(back) == "v(T,h(D,H))", "loads back")
byKey.H = nil
back = G.Deserialize(saved, function(key) return byKey[key] end)
check(names(back) == "v(T,D)", "missing window dissolves its row")
check(G.Deserialize({ "h", "nope" }, function() end) == nil, "nothing left: no group")
check(G.Deserialize({ "x", "T" }, function(key) return top end) == nil, "unknown split is ignored")

if failures > 0 then error(failures .. " check(s) failed") end
print("CombatMeterGroups: all checks passed")
