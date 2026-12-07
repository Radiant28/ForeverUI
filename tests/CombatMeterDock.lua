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

-- Spell breakdown: a click on a player's bar opens their spells as bars, the biggest first, with the share of the
-- player's total; the per-second value uses the player's row divisor (Alpha: 20 s of activity).
local tip = { lines = {} }
GameTooltip = tip
function tip:SetOwner() self.lines = {} end
function tip:SetText(text) self.lines[#self.lines + 1] = text end
function tip:AddLine(text) self.lines[#self.lines + 1] = text end
function tip:AddDoubleLine(a, b) self.lines[#self.lines + 1] = a .. " = " .. b end
tip.Show = noop
local function tipHas(line)
    for _, l in ipairs(tip.lines) do if l == line then return true end end
end
segment[1].A.spells = {
    [0] = { name = "Melee", id = 0, total = 300, hits = 3, crits = 0, max = 120 },
    [133] = { name = "Fireball", id = 133, total = 700, hits = 7, crits = 2, max = 150 },
}
local alphaRow = damage.rows[1]
alphaRow.scripts.OnEnter(alphaRow)
check(tipHas("Click: every spell"), "the player's tooltip tells about the click")
alphaRow.scripts.OnClick(alphaRow)
local bd = _G.ForeverStockUIMeterBreakdown
check(bd and bd:IsShown(), "a click opens the breakdown")
check(bd.title.text == "Alpha: Damage done", "breakdown title")
check(bd.rows[1].name.text == "1. Fireball" and bd.rows[2].name.text == "2. Melee", "spells from the biggest")
check(bd.rows[1].value.text == "700  70%" and bd.rows[2].value.text == "300  30%", "spell totals and shares")
check(near(bd.rows[2].fill.w * 7, bd.rows[1].fill.w * 3), "spell bars follow the totals")
check(bd.summary.text == "Total: 1k, time: 20 s", "breakdown summary")
check(near(bd:GetHeight(), 29 + 20 + 2 * 16 + 4), "breakdown fits its spells")
check(near(bd:GetRight(), damage:GetLeft() - 4) or near(bd:GetLeft(), damage:GetRight() + 4), "beside the meter")
bd.rows[1].scripts.OnEnter(bd.rows[1])
check(tipHas("Hits = 7") and tipHas("Critical = 2 (28.6%)") and tipHas("Average = 100") and tipHas("Biggest = 150"),
    "spell tooltip: hits, crits, average, biggest")
-- The DPS mode shows the per-second value: 700 / 20 s = 35.
damage.config.mode = 2
tick()
check(bd.rows[1].value.text == "35  70%", "breakdown follows the rate mode")
-- It follows the fight the meter window shows.
local nextFight = { {
    A = { name = "Alpha", class = "MAGE", total = 500, spells = {
        [116] = { name = "Frostbolt", id = 116, total = 500, hits = 2, crits = 1, max = 300 } },
        activity = { time = 20 } },
}, {} }
stub.GetSegment = function() return nextFight end
tick()
check(bd.rows[1].name.text == "1. Frostbolt" and not bd.rows[2]:IsShown(), "breakdown follows the next fight")
-- A second click on the same player closes it; a player without spells shows an empty window.
damage.rows[1].scripts.OnClick(damage.rows[1])
check(not bd:IsShown(), "a second click closes the breakdown")
nextFight[1].B = { name = "Bravo", class = "ROGUE", total = 100, spells = {}, activity = { time = 20 } }
tick()
damage.rows[2].scripts.OnClick(damage.rows[2])
check(bd:IsShown() and bd.title.text == "Bravo: Damage done" and bd.empty.shown, "empty breakdown")
-- Turning the meters off hides it.
settings.meterEnabled = false
ui.CombatMeter.Apply()
check(not bd:IsShown(), "meters off hide the breakdown")
settings.meterEnabled = true
ui.CombatMeter.Apply()

-- Gear menu: every item has an icon; "Report to chat" sends the title and the top rows into the chosen channel.
local menu
EasyMenu = function(items) menu = items end
local sent, printed = {}, {}
SendChatMessage = function(text, channel, _, target) sent[#sent + 1] = { text, channel, target } end
ui.Print = function(text) printed[#printed + 1] = text end
local party, guild, targetPlayer = 0, false, false
GetNumPartyMembers = function() return party end
GetNumRaidMembers = function() return 0 end
IsInGuild = function() return guild end
IsInInstance = function() return false, "none" end
UnitIsPlayer = function(unit) return unit == "target" and targetPlayer end
UnitIsUnit = function() return false end
UnitName = function(unit) if unit == "target" and targetPlayer then return "Friend" end end
local function find(items, label)
    for _, item in ipairs(items or {}) do
        if type(item.text) == "string" and item.text:find(label, 1, true) then return item end
    end
end
nextFight.name = "Boss"
local overallSegment = { {}, {} }
stub.GetSegment = function(id) if id == -1 then return overallSegment end return nextFight end
damage.config.mode = 1
tick()
damage.gear.scripts.OnClick(damage.gear)
local allIcons = #menu > 0
for _, item in ipairs(menu) do allIcons = allIcons and item.text:sub(1, 2) == "|T" end
check(allIcons, "every gear menu item has an icon")
local report = find(menu, "Report to chat")
check(report and report.hasArrow and report.menuList, "gear menu has Report to chat")
-- The metric menu has an icon on every item too, and still switches the metric.
damage.modeButton.scripts.OnClick(damage.modeButton)
local metricIcons = #menu == 5
for _, item in ipairs(menu) do metricIcons = metricIcons and item.text:match("^|T[^|]+|t ") ~= nil end
check(metricIcons and menu[1].text:find("Damage done", 1, true) and menu[1].checked, "every metric has an icon")
menu[2].func()
check(damage.config.mode == 2 and damage.title.text == "Damage per second", "the title stays without the icon")
damage.config.mode = 1
tick()
damage.gear.scripts.OnClick(damage.gear)
report = find(menu, "Report to chat")
check(find(report.menuList, "Party").disabled and find(report.menuList, "Guild").disabled
    and not find(report.menuList, "Say").disabled and find(report.menuList, "Whisper target").disabled,
    "channels without a group, guild or target are off")
settings.meterReportLines = 5
find(report.menuList, "Say").func()
check(#sent == 3 and sent[1][1] == "ForeverUI: Damage done — Boss [01:40]" and sent[1][2] == "SAY",
    "report title: metric, fight and its length")
check(sent[2][1] == "1. Alpha 500, 83.3%" and sent[3][1] == "2. Bravo 100, 16.7%", "report rows: value and share")
-- How many lines: the setting cuts the list.
check(find(report.menuList, "How many lines").isTitle and find(report.menuList, "5").checked, "lines count list")
local ten = find(report.menuList, "10")
ten.func()
check(settings.meterReportLines == 10, "lines count from the menu")
settings.meterReportLines = 1
party, guild, targetPlayer = 2, true, true
damage.gear.scripts.OnClick(damage.gear)
report = find(menu, "Report to chat")
check(not find(report.menuList, "Party").disabled and not find(report.menuList, "Officers").disabled,
    "channels open in a group and a guild")
sent = {}
find(report.menuList, "Whisper target").func()
check(#sent == 2 and sent[2][1] == "1. Alpha 500, 83.3%" and sent[2][2] == "WHISPER" and sent[2][3] == "Friend",
    "whisper to the target with one line")
-- Overall is named so; an empty window sends nothing and says why.
damage.config.session = -1
overallSegment[1].A = { name = "Alpha", class = "MAGE", total = 50, spells = {}, activity = { time = 20 } }
tick()
sent = {}
damage.gear.scripts.OnClick(damage.gear)
find(find(menu, "Report to chat").menuList, "Say").func()
check(sent[1] and sent[1][1]:find("— Overall [", 1, true), "overall report title")
overallSegment[1].A = nil
sent = {}
find(find(menu, "Report to chat").menuList, "Say").func()
check(#sent == 0 and printed[#printed] and printed[#printed]:find("Nothing to report", 1, true), "empty window: no report")
damage.config.session = 0

-- Fight list: the fight going on is number 1, then the ended ones, 10 in all, so the oldest leaves the list when a
-- fight starts; a picked fight keeps its number up to date and drops back to the current fight once it leaves.
local history = {}
for i = 1, 10 do history[i] = { {}, {}, name = "Old" .. i, len = 30 + i } end
stub.history = history
local liveFight
stub.IsLive = function(segment) return segment ~= nil and segment == liveFight end
stub.GetSegment = function(id)
    if id == -1 then return overallSegment end
    return liveFight or history[1]
end
stub.GetDuration = function(segment) return segment and segment.len or 0 end
local function sessionItems()
    damage.sessionButton.scripts.OnClick(damage.sessionButton)
    local fightsShown = {}
    for _, item in ipairs(menu) do
        if item.text:match("^%d+%. ") then fightsShown[#fightsShown + 1] = item end
    end
    return fightsShown
end
local listed = sessionItems()
check(#listed == 10 and listed[1].text == "1. Old1 [00:31]" and listed[10].text == "10. Old10 [00:40]",
    "ten ended fights, newest first, with their length")
check(find(menu, "Recent fights") and find(menu, "Recent fights").isTitle, "fight list title")
listed[1].func()
local pinned = history[1]
check(damage.segment == pinned and damage.sessionText.text == "1", "a picked fight")
local oldest = listed[10]
liveFight = { {}, {}, name = "Boss", len = 5 }
listed = sessionItems()
check(#listed == 10 and listed[1].text == "1. Boss [00:05] — in progress" and listed[2].text == "2. Old1 [00:31]"
    and listed[10].text == "10. Old9 [00:39]", "a new fight is number 1 and the oldest leaves")
tick()
check(damage.segment == pinned and damage.sessionText.text == "2", "the picked fight's number follows")
check(oldest.text == "10. Old10 [00:40]", "the oldest was in the list before the fight")
listed[1].func()
check(damage.segment == liveFight, "the live fight can be picked")
tick()
check(damage.segment == liveFight and damage.sessionText.text == "1", "a picked live fight stays")
-- A fight that left the list drops the window back to the current fight.
damage.segment = history[10]
tick()
check(damage.segment == nil and damage.sessionText.text == "C", "a fight out of the list goes back to current")

-- Header menus close on a mouse press anywhere outside them; presses on the menu or on its own button do not.
local list1 = CreateFrame("Frame", "DropDownList1")
list1:Hide()
local overList, closed = false, 0
function list1:IsMouseOver() return overList end
EasyMenu = function(items) menu = items list1:Show() end
CloseDropDownMenus = function()
    closed = closed + 1
    list1:Hide()
end
local pressed = {}
IsMouseButtonDown = function(button) return pressed[button] end
local function press(button)
    pressed[button] = true
    tick()
    pressed[button] = nil
    tick()
end
for _, opener in ipairs({ damage.gear, damage.modeButton, damage.sessionButton }) do
    opener.scripts.OnClick(opener)
    check(list1:IsShown(), "menu opens")
    tick()
    check(list1:IsShown(), "menu stays without a press")
    overList = true
    press("LeftButton")
    overList = false
    check(list1:IsShown() and closed == 0, "a press on the menu keeps it")
    press("LeftButton")
    check(not list1:IsShown() and closed == 1, "a press outside closes the menu")
    closed = 0
end
-- The right button outside closes it too; a button still held from the opening click does not.
pressed.LeftButton = true
damage.gear.scripts.OnClick(damage.gear)
tick()
check(list1:IsShown(), "the press held while opening does not close")
pressed.LeftButton = nil
tick()
press("RightButton")
check(not list1:IsShown(), "a right press outside closes")
-- A press on the button that opened it is left to the button: its second click closes the menu, a third opens it.
for _, opener in ipairs({ damage.gear, damage.modeButton, damage.sessionButton }) do
    opener.scripts.OnClick(opener)
    function opener:IsMouseOver() return true end
    closed = 0
    press("LeftButton")
    check(list1:IsShown() and closed == 0, "a press on the opening button is the button's own")
    opener.scripts.OnClick(opener)
    check(not list1:IsShown() and closed == 1, "a second click on the button closes its menu")
    press("LeftButton")
    opener.scripts.OnClick(opener)
    check(list1:IsShown(), "a third click opens it again")
    opener.IsMouseOver = nil
    list1:Hide()
    tick()
end
-- Another button's click while a menu is open opens that button's menu.
damage.gear.scripts.OnClick(damage.gear)
damage.modeButton.scripts.OnClick(damage.modeButton)
check(list1:IsShown() and menu[1].text:find("Damage done", 1, true), "another button opens its own menu")
list1:Hide()

if failures > 0 then error(failures .. " check(s) failed") end
print("CombatMeterDock: all checks passed")
