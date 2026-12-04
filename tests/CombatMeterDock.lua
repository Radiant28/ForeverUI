-- Docking of meter windows on the real CombatMeter.lua with mock frames: groups, crossing, leaving, saving.
-- Frames resolve their own rectangles from SetPoint (UIParent is 1920x1080, every scale 1).
local function noop() end
local frames = {}

local Frame = {}
local function newFrame(name, parent)
    local f = setmetatable({ name = name, parent = parent, points = {}, scripts = {}, hooks = {},
        w = 0, h = 0, scale = 1, shown = true }, Frame)
    frames[#frames + 1] = f
    if name then _G[name] = f end
    return f
end
Frame.__index = function(_, key)
    if Frame[key] then return Frame[key] end
    if type(key) == "string" and key:match("^%u") then return noop end
end
function Frame:GetName() return self.name end
function Frame:SetSize(w, h) self.w, self.h = w, h end
function Frame:SetWidth(w) self.w = w end
function Frame:SetHeight(h) self.h = h end
function Frame:GetWidth() return self.w end
function Frame:GetHeight() return self.h end
function Frame:GetSize() return self.w, self.h end
function Frame:SetScale(s) self.scale = s end
function Frame:GetScale() return self.scale end
function Frame:GetEffectiveScale() return self.scale end
function Frame:Show() self.shown = true end
function Frame:Hide()
    self.shown = false
    for _, hook in ipairs(self.hooks.OnHide or {}) do hook(self) end
end
function Frame:IsShown() return self.shown end
function Frame:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
function Frame:SetScript(event, fn) self.scripts[event] = fn end
function Frame:GetScript(event) return self.scripts[event] end
function Frame:HookScript(event, fn)
    self.hooks[event] = self.hooks[event] or {}
    table.insert(self.hooks[event], fn)
end
function Frame:ClearAllPoints() self.points = {} end
function Frame:SetPoint(point, rel, relPoint, x, y)
    if type(rel) == "number" then rel, relPoint, x, y = nil, point, rel, relPoint end
    if type(rel) == "string" then rel = _G[rel] end
    self.points[#self.points + 1] = { point, rel or self.parent, relPoint or point, x or 0, y or 0 }
end
function Frame:SetAllPoints(rel) self.points = { { "TOPLEFT", rel or self.parent, "TOPLEFT", 0, 0 } } end
function Frame:GetPoint(i)
    local p = self.points[i or 1]
    if p then return p[1], p[2], p[3], p[4], p[5] end
end
function Frame:GetNumPoints() return #self.points end
function Frame:GetFrameLevel() return 1 end
function Frame:GetStringWidth() return 40 end
function Frame:GetText() return self.text end
function Frame:SetText(t) self.text = t end
function Frame:CreateTexture() return newFrame(nil, self) end
function Frame:CreateFontString() return newFrame(nil, self) end
local function child(f, field)
    f.kids = f.kids or {}
    f.kids[field] = f.kids[field] or newFrame(nil, f)
    return f.kids[field]
end
function Frame:GetNormalTexture() return child(self, "normal") end
function Frame:GetPushedTexture() return child(self, "pushed") end
function Frame:GetHighlightTexture() return child(self, "highlight") end

local function anchorAt(f, which)
    local l, r, t, b = f:Rect()
    if not l then return end
    local x = which:find("LEFT") and l or which:find("RIGHT") and r or (l + r) / 2
    local y = which:find("TOP") and t or which:find("BOTTOM") and b or (t + b) / 2
    return x, y
end
function Frame:Rect()
    if self.fixed then return unpack(self.fixed) end
    local p = self.points[1]
    if not p or not p[2] then return end
    local ax, ay = anchorAt(p[2], p[3])
    if not ax then return end
    ax, ay = ax + p[4], ay + p[5]
    local w, h = self.w, self.h
    local left = p[1]:find("LEFT") and ax or p[1]:find("RIGHT") and ax - w or ax - w / 2
    local top = p[1]:find("TOP") and ay or p[1]:find("BOTTOM") and ay + h or ay + h / 2
    return left, left + w, top, top - h
end
function Frame:GetLeft() return (self:Rect()) end
function Frame:GetRight() local _, r = self:Rect() return r end
function Frame:GetTop() local _, _, t = self:Rect() return t end
function Frame:GetBottom() local _, _, _, b = self:Rect() return b end

UIParent = newFrame("UIParent")
UIParent.fixed = { 0, 1920, 1080, 0 }
UIParent.w, UIParent.h = 1920, 1080
function CreateFrame(_, name, parent) return newFrame(name, parent) end
EasyMenu, StaticPopup_Show = noop, noop
StaticPopupDialogs = {}
GetCursorPosition = function() return 0, 0 end
local shift = false
IsShiftKeyDown = function() return shift end
UnitName, UnitExists, UnitCanAttack, UnitIsDead = noop, noop, noop, noop
STANDARD_TEXT_FONT, NUMBERFONT = "font", "font"
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end

local settings = {
    meterEnabled = true, meterWidth = 240, meterDamageRows = 6, meterHealingRows = 6, meterRowHeight = 16,
    meterTextSize = 12, meterInterval = 0.25, meterBackground = 80, meterRowGap = 1, meterDecimals = 1,
    meterNumberFormat = "short", meterSecondary = true, combatMeters = {}, editLayout = {},
}
local ui = {
    russian = false,
    Settings = function() return settings end,
    MediaPath = function() return "texture" end,
    CombatMeterData = {
        history = {}, GetDuration = function() return 0 end, GetLiveDuration = function() end,
        GetSegment = function() end, Reset = noop, Update = noop,
    },
}
assert(loadfile("CombatMeterGroups.lua"))("ForeverUI", ui)
assert(loadfile("CombatMeter.lua"))("ForeverUI", ui)

local failures = 0
local function check(cond, label)
    if not cond then
        failures = failures + 1
        print("FAIL: " .. label)
    end
end
local function near(a, b) return a and b and math.abs(a - b) < 0.01 end

local function login()
    for _, f in ipairs(frames) do
        local handler = f.scripts.OnEvent
        if handler then handler(f, "PLAYER_LOGIN") end
    end
end
login()
local CM = ui.CombatMeter
local damage, healing = _G.ForeverStockUIDamageMeter, _G.ForeverStockUIHealingMeter

-- Drags a window by its header so that its top-left corner lands at x, y.
local function drag(window, x, y)
    window.header.scripts.OnDragStart()
    window:ClearAllPoints()
    window:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
    window.header.scripts.OnDragStop()
end

check(damage and healing and not damage.group and not healing.group, "two free windows after login")
local dw, dh = damage:GetWidth(), damage:GetHeight()

-- Edge to edge: healing right of damage.
drag(damage, 300, 700)
drag(healing, 300 + dw + 2, 700)
check(damage.group and damage.group == healing.group, "edge to edge glues a pair")
check(near(healing:GetLeft(), damage:GetRight()) and near(healing:GetTop(), damage:GetTop()), "pair sits flush")
check(near(healing:GetHeight(), dh), "pair shares the height")
check(type(settings.combatMeters.groups[1]) == "table" and settings.combatMeters.groups[1][1] == "h",
    "group is saved")
check(CM.Docked("Healing") and not CM.Docked("Damage"), "only the lead has a position of its own")

-- Too far: no glue.
drag(healing, 300 + dw + 20, 700)
check(not damage.group and not healing.group, "a gap of 20 pulls the pair apart")
check(near(healing:GetLeft(), 300 + dw + 20), "the window stays where it was dropped")

-- Crossing: dropped across the other window, it goes to the side it entered least.
drag(healing, 300 + dw - 40, 690)
check(damage.group and damage.group == healing.group, "crossing glues")
check(near(healing:GetLeft(), damage:GetRight()), "crossing from the right docks on the right")
local pairWidth = damage:GetWidth() + healing:GetWidth()

-- A third window on top spans the whole pair.
local key = CM.Create(5)
local third = _G["ForeverStockUI" .. key .. "Meter"]
drag(third, 300, 700 + 3 + 50)
check(third.group and third.group == damage.group and #third.group.members == 3, "third window joins the pair")
check(near(third:GetWidth(), pairWidth), "top window spans both windows")
check(near(third:GetLeft(), 300) and near(third:GetBottom(), damage:GetTop()), "top window sits on the pair")
check(near(damage:GetLeft(), 300) and near(damage:GetTop(), 700), "the pair did not move")
check(third.group.lead == third and CM.Docked("Damage"), "the top window leads the group")

-- Crossing the group from below puts a fourth window under the whole group.
local key4 = CM.Create(1)
local fourth = _G["ForeverStockUI" .. key4 .. "Meter"]
drag(fourth, 320, damage:GetBottom() + 10)
check(fourth.group == third.group and #fourth.group.members == 4, "fourth window joins by crossing")
check(near(fourth:GetTop(), damage:GetBottom()) and near(fourth:GetWidth(), pairWidth),
    "fourth window spans the bottom")

-- Pulling the bottom-left window out: the top and bottom no longer form one block with the right window.
drag(damage, 900, 300)
check(not damage.group, "dragged window is free")
check(near(damage:GetLeft(), 900), "dragged window lands where dropped")
check(not third.group and not healing.group and not fourth.group, "the rest no longer lines up: all free")
check(near(third:GetLeft(), 300) and near(healing:GetLeft(), 300 + dw), "the rest stays in place")
check(third:GetWidth() <= 600, "a free window is back within the single-window width")

-- Rebuild a stack and take its middle out: top and bottom part.
drag(healing, 1200, 900)
drag(fourth, 1200, 900 - healing:GetHeight() - 1)
check(fourth.group and fourth.group == healing.group, "stack of two")
drag(third, 1200, fourth:GetBottom() - 1)
check(third.group and #third.group.members == 3, "stack of three")
local before = third:GetTop()
drag(fourth, 100, 400)
check(healing.group == nil and third.group == nil, "taking the middle out frees both ends")
check(near(third:GetTop(), before), "bottom window keeps its place")

-- Saved groups load back.
drag(fourth, 1200, third:GetBottom() - 2)
check(fourth.group == third.group, "glued again")
local saved = settings.combatMeters.groups
check(#saved == 1 and saved[1][1] == "v", "saved column")

-- Shift + drag on any header carries the whole group; a plain drag still pulls one window out.
local lead = third.group.lead
local offset = fourth:GetTop() - lead:GetTop()
shift = true
fourth.header.scripts.OnDragStart()
check(fourth.group and fourth.group.lead == lead, "shift keeps the group together")
lead:ClearAllPoints()
lead:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", 500, 800)
fourth.header.scripts.OnDragStop()
shift = false
check(fourth.group == third.group and #third.group.members == 2, "group survives the carry")
check(near(lead:GetLeft(), 500) and near(lead:GetTop(), 800), "lead lands where dropped")
check(near(fourth:GetTop() - lead:GetTop(), offset) and near(fourth:GetLeft(), 500), "members follow the lead")
check(near(lead.placement.position[2], 800 - 1080), "lead position is saved")
check(not fourth.interaction and not fourth.carried, "carry ends cleanly")
-- Old pair docks migrate to groups.
settings.combatMeters.groups = nil
settings.combatMeters.docks = { Healing = { "Damage", "BOTTOM" } }
for _, f in ipairs(frames) do local n = rawget(f, "name") if type(n) == "string" and n:match("Meter$") then _G[n] = nil end end
frames = {}
assert(loadfile("CombatMeter.lua"))("ForeverUI", ui)
login()
damage, healing = _G.ForeverStockUIDamageMeter, _G.ForeverStockUIHealingMeter
check(damage.group and damage.group == healing.group, "old pair dock becomes a group")
check(settings.combatMeters.docks == nil and settings.combatMeters.groups[1][1] == "v", "old docks are rewritten")
check(near(healing:GetTop(), damage:GetBottom()), "migrated pair is stacked")

-- The gap between bars follows its setting (rowGap once read a global that never existed).
local function rowSpacing(window)
    local first, second = window.rows[1], window.rows[2]
    return first and second and first.points[1][5] - second.points[1][5]
end
settings.meterRowGap = 6
ui.CombatMeter.Apply()
check(near(rowSpacing(damage), math.max(settings.meterRowHeight, settings.meterTextSize) + 6), "gap of 6 between bars")
settings.meterRowGap = 0
ui.CombatMeter.Apply()
check(near(rowSpacing(damage), math.max(settings.meterRowHeight, settings.meterTextSize)), "no gap between bars")

-- DPS divides by the fight time by default (as Details) and ranks as the totals do; with meterRateTime =
-- "active" it divides by each player's active time, at least 10 s or the whole segment when shorter (as Details),
-- and ranks by the rate. The damage mode ranks by the total.
local stub = ui.CombatMeterData
local segment = { {
    A = { name = "Alpha", class = "MAGE", total = 1000, spells = {}, activity = { time = 20 } },
    B = { name = "Bravo", class = "ROGUE", total = 600, spells = {}, activity = { time = 3 } },
}, {} }
stub.GetSegment = function() return segment end
stub.GetDuration = function() return 100 end
stub.ActorTime = function(actor) return actor.activity and actor.activity.time end
settings.meterSecondary = "none"
RAID_CLASS_COLORS = RAID_CLASS_COLORS or {}
local function tick()
    for _, f in ipairs(frames) do
        local update = f.scripts.OnUpdate
        if update and f.name == nil and not f.parent then update(f, 1) end
    end
end
damage.config.collapsed = nil
damage.config.mode = 2
tick()
check(damage.rows[1].name.text == "1. Alpha" and damage.rows[2].name.text == "2. Bravo",
    "fight-time DPS ranks as the totals")
check(damage.rows[1].value.text == "10" and damage.rows[2].value.text == "6",
    "fight-time DPS divides by the fight time")
check(near(damage.rows[2].fill.w * 10, damage.rows[1].fill.w * 6), "fight-time DPS bars follow the rate")
settings.meterRateTime = "active"
tick()
-- Alpha 1000 / 20 s = 50; Bravo was active 3 s, divided by the 10 s floor: 600 / 10 = 60.
check(damage.rows[1].name.text == "1. Bravo" and damage.rows[2].name.text == "2. Alpha", "DPS ranks by the rate")
check(damage.rows[1].value.text == "60" and damage.rows[2].value.text == "50",
    "DPS divides by the active time with the 10 s floor, not the fight time")
check(near(damage.rows[2].fill.w * 6, damage.rows[1].fill.w * 5), "DPS bars follow the rate")
-- A live 5 s fight is shorter than the floor: Bravo is divided by the fight so far, 600 / 5 = 120 (as Details).
local live = true
stub.IsLive = function() return live end
stub.GetDuration = function() return 5 end
tick()
check(damage.rows[1].value.text == "120" and damage.rows[2].value.text == "50",
    "a live fight shorter than the floor divides by the fight time")
-- Once that fight has ended, Details divides by the 10 s floor: 600 / 10 = 60.
live = false
tick()
check(damage.rows[1].value.text == "60" and damage.rows[2].value.text == "50",
    "an ended short fight divides by the 10 s floor")
-- In a battleground or an arena the floor is 3 s (as Details): 600 / 3 = 200.
segment.pvp = true
tick()
check(damage.rows[1].value.text == "200" and damage.rows[2].value.text == "50", "PvP floor of 3 s")
-- In a battleground or an arena every fight uses the active time even with "fight", by the current zone as
-- Details does; outside it the same PvP fight uses the 5 s fight time.
settings.meterRateTime = "fight"
local inPvP = true
stub.InPvP = function() return inPvP end
tick()
check(damage.rows[1].value.text == "200" and damage.rows[2].value.text == "50", "PvP zone switches to the active time")
inPvP = false
tick()
check(damage.rows[1].name.text == "1. Alpha" and damage.rows[1].value.text == "200"
    and damage.rows[2].value.text == "120", "the PvP fight outside PvP: the fight time")
-- A PvE fight seen in a battleground: the active time with the PvE floor of 10 s.
inPvP, segment.pvp = true, nil
tick()
check(damage.rows[1].value.text == "60" and damage.rows[2].value.text == "50", "a PvE fight seen in PvP: active time")
stub.InPvP = nil
settings.meterRateTime = "active"
stub.GetDuration = function() return 100 end
damage.config.mode = 1
tick()
check(damage.rows[1].name.text == "1. Alpha" and damage.rows[1].value.text == "1k", "damage ranks by the total")

if failures > 0 then error(failures .. " check(s) failed") end
print("CombatMeterDock: all checks passed")
