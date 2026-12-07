-- Mock harness for EditMode.lua: buff/debuff grids (icons per row, rows) and the "Show" switch
-- of the right-click popup. Run from the addon root.
local noop = function() end
local Region = {}
Region.__index = function(_, k)
    local v = rawget(Region, k)
    if v ~= nil then return v end
    if type(k) == "string" and k:match("^%u") then return noop end
end
local eventFrames = {}
local function new(kind, name, parent)
    local o = setmetatable({ kind = kind, name = name, parent = parent, children = {}, scripts = {},
        w = 30, h = 30, scale = 1, shown = true, points = {}, level = 1 }, Region)
    if parent and parent.children then table.insert(parent.children, o) end
    if name then _G[name] = o end
    return o
end
function Region:SetSize(w, h) self.w, self.h = w, h end
function Region:GetWidth() return self.w end
function Region:GetHeight() return self.h end
function Region:SetPoint(...) self.points[#self.points + 1] = { ... } end
function Region:ClearAllPoints() self.points = {} end
function Region:GetPoint(i) local p = self.points[i or 1]; if p then return unpack(p) end end
function Region:GetNumPoints() return #self.points end
function Region:GetLeft() return 100 end
function Region:GetBottom() return 100 end
function Region:GetRight() return 1024 end
function Region:GetTop() return 768 end
function Region:GetCenter() return 100, 100 end
function Region:SetScale(s) self.scale = s end
function Region:GetScale() return self.scale end
function Region:GetEffectiveScale() return 1 end
function Region:GetParent() return self.parent end
function Region:SetParent(p) self.parent = p end
function Region:GetName() return self.name end
function Region:GetFrameLevel() return self.level end
function Region:SetFrameLevel(l) self.level = l end
function Region:IsProtected() return false end
function Region:Show()
    if not self.shown then self.shown = true; if self.scripts.OnShow then self.scripts.OnShow(self) end end
end
function Region:Hide()
    if self.shown then self.shown = false; if self.scripts.OnHide then self.scripts.OnHide(self) end end
end
function Region:IsShown() return self.shown end
function Region:IsVisible()
    local o = self
    while o do if not o.shown then return false end o = o.parent end
    return true
end
function Region:SetScript(s, f) self.scripts[s] = f end
function Region:HookScript(s, f)
    local old = self.scripts[s]
    self.scripts[s] = old and function(...) old(...); f(...) end or f
end
function Region:CreateTexture(name) return new("Texture", name, self) end
function Region:CreateFontString(name) return new("FontString", name, self) end
function Region:SetText(t) self.text = t end
function Region:GetText() return self.text end
function Region:SetChecked(c) self.checked = c and true or false end
function Region:GetChecked() return self.checked end
function Region:SetMinMaxValues(a, b) self.min, self.max = a, b end
function Region:GetMinMaxValues() return self.min, self.max end
function Region:SetValue(v)
    v = math.max(self.min or v, math.min(self.max or v, v))
    if self.value ~= v then
        self.value = v
        if self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, v) end
    end
end
function Region:GetValue() return self.value or 0 end
function Region:RegisterEvent() eventFrames[self] = true end

function CreateFrame(kind, name, parent, template)
    local frame = new(kind, name, parent)
    if name and template == "OptionsSliderTemplate" then
        for _, suffix in ipairs({ "Low", "High", "Text" }) do new("FontString", name .. suffix, frame) end
    elseif name and template == "InterfaceOptionsCheckButtonTemplate" then
        new("FontString", name .. "Text", frame)
    end
    return frame
end

local hooks = {}
function hooksecurefunc(target, name, fn)
    if type(target) == "table" then
        local old = target[name]
        target[name] = function(...) local a, b, c = old(...); fn(...); return a, b, c end
        return
    end
    name, fn = target, name
    local old = _G[name]
    _G[name] = function(...) local a, b, c = old(...); fn(...); return a, b, c end
end
UIParent = new("Frame", "UIParent")
GameMenuFrame = new("Frame", "GameMenuFrame", UIParent)
GameMenuFrame_AddButton = noop
UISpecialFrames = {}
tinsert = table.insert
InCombatLockdown = function() return false end
SlashCmdList = {}
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
debugstack = function() return "Interface\\FrameXML\\UIParent.lua:100: in function `UIParent_ManageFramePositions'\n" end
PlaySound, HideUIPanel = noop, noop
BUFF_MAX_DISPLAY, DEBUFF_MAX_DISPLAY, BUFFS_PER_ROW = 32, 16, 8

-- Stock aura frames: buffs and debuffs both live under BuffFrame.
new("Frame", "PlayerFrame", UIParent)
new("Frame", "TargetFrameToT", UIParent)
new("Frame", "BuffFrame", UIParent)
new("Frame", "ConsolidatedBuffs", UIParent)
new("Frame", "TemporaryEnchantFrame", UIParent)
for i = 1, 32 do local b = new("Button", "BuffButton" .. i, BuffFrame); b.shown = i <= 12 end
for i = 1, 16 do local b = new("Button", "DebuffButton" .. i, BuffFrame); b.shown = i <= 5 end
-- Pet bar (10 buttons, stock chain 8 px) and totem bar (summon, 4 slots, recall).
new("Frame", "PetActionBarFrame", UIParent)
for i = 1, 10 do
    local b = new("CheckButton", "PetActionButton" .. i, PetActionBarFrame)
    b.w, b.h = 30, 30
    b:SetPoint("LEFT", i == 1 and PetActionBarFrame or _G["PetActionButton" .. (i - 1)], i == 1 and "LEFT" or "RIGHT",
        i == 1 and 36 or 8, 0)
end
new("Frame", "MultiCastActionBarFrame", UIParent)
new("Button", "MultiCastSummonSpellButton", MultiCastActionBarFrame)
new("Button", "MultiCastRecallSpellButton", MultiCastActionBarFrame)
for i = 1, 4 do
    local b = new("Button", "MultiCastSlotButton" .. i, MultiCastActionBarFrame)
    b:SetPoint("LEFT", i == 1 and MultiCastSummonSpellButton or _G["MultiCastSlotButton" .. (i - 1)], "RIGHT", 6, 0)
end
function BuffFrame_UpdateAllBuffAnchors()
    for i = 1, 32 do
        local b = _G["BuffButton" .. i]
        b:ClearAllPoints()
        b:SetPoint("STOCK")
    end
end
function DebuffButton_UpdateAnchors(_, index)
    local b = _G["DebuffButton" .. index]
    b:ClearAllPoints()
    b:SetPoint("STOCK")
end

local settings = {}
local ui = { russian = true, Settings = function() return settings end }
function ui.Slider(parent) return new("CheckButton", nil, parent) end
-- Like Core/Compat.lua: the row reads and writes settings[key] through row.access, a click flips access.get().
local checkboxes = {}
function ui.Checkbox(parent, key, _, _, default, apply)
    local row = new("CheckButton", nil, parent)
    if type(settings[key]) ~= "boolean" then settings[key] = default end
    row.access = {
        get = function() return settings[key] end,
        set = function(value) settings[key] = value; apply(); row:Refresh() end,
    }
    function row:Refresh() self.checked = self.access.get() and true or false end
    function row:Click() self.access.set(not self.access.get()) end
    row:Refresh()
    checkboxes[key] = row
    return row
end
-- Gryphon holders (StockPanels.lua creates them before EditMode.lua loads).
ui.GryphonHolders = { "ForeverStockUILeftGryphon", "ForeverStockUIRightGryphon" }
for _, name in ipairs(ui.GryphonHolders) do new("Frame", name, UIParent) end
assert(loadfile("EditLayouts.lua"))("ForeverUI", ui)
-- The client's managed frame table (UIParent_ManageFramePositions) and an unprotected frame it moves itself.
new("Frame", "WatchFrame", UIParent)
new("Frame", "ReputationWatchBar", UIParent)
UIPARENT_MANAGED_FRAME_POSITIONS = { PlayerFrame = { baseY = 0 }, PETACTIONBAR_YPOS = { baseY = 0 } }
-- Micro menu: its size is fixed at 110 % (2026-12-07); a scale saved earlier is replaced.
new("Button", "CharacterMicroButton", UIParent).scale = 1
settings.editLayout = { CharacterMicroButton = { scale = 1.5 } }
assert(loadfile("EditMode.lua"))("ForeverUI", ui)
for frame in pairs(eventFrames) do
    if frame.scripts.OnEvent then frame.scripts.OnEvent(frame, "PLAYER_LOGIN") end
end

do
    local micro = ui.EditMode.Entry("CharacterMicroButton")
    assert(micro and micro.frame == CharacterMicroButton, "micro menu entry registered")
    do
        assert(micro.fixedScale == 1.1, "micro menu: fixed scale")
        ui.EditMode.SetScale("CharacterMicroButton", 1.5)
        assert(settings.editLayout.CharacterMicroButton.scale == 1.1 and CharacterMicroButton.scale == 1.1,
            "micro menu: Edit Mode keeps 110 %")
    end
end
local buffs, debuffs = settings.editLayout.ConsolidatedBuffs, settings.editLayout.DebuffButton1
assert(buffs and debuffs, "aura entries registered")

-- Buffs: 4 per row, 2 rows; icons 9-12 are parked, icon 6 sits in the second row.
buffs.columns, buffs.rows = 4, 2
BuffFrame_UpdateAllBuffAnchors()
local hider = BuffButton9:GetParent()
assert(hider ~= BuffFrame and not hider:IsShown(), "icons past the last row are parked")
assert(BuffButton8:GetParent() == BuffFrame, "icons inside the grid stay")
local point, relative, relPoint, x, y = BuffButton6:GetPoint(1)
assert(point == "TOPRIGHT" and relative == BuffButton1 and x == -35 and y == -45, "second row, second column")
assert(BuffButton1:GetPoint(1) == "STOCK", "the first icon keeps the stock anchor")

-- All rows again: the parked icons come back.
buffs.rows = nil
BuffFrame_UpdateAllBuffAnchors()
assert(BuffButton9:GetParent() == BuffFrame, "row limit lifted")
assert(BuffButton12:GetParent() == BuffFrame)

-- Debuffs keep their own grid.
debuffs.columns = 2
DebuffButton_UpdateAnchors("DebuffButton", 1)
point, relative, relPoint, x, y = DebuffButton3:GetPoint(1)
assert(relative == DebuffButton1 and x == 0 and y == -45, "debuff grid")

-- Buffs switched off: buffs, consolidated buffs and weapon enchants go, debuffs stay.
buffs.hidden = true
BuffFrame_UpdateAllBuffAnchors()
assert(BuffButton1:GetParent() == hider and ConsolidatedBuffs:GetParent() == hider
    and TemporaryEnchantFrame:GetParent() == hider, "buffs hidden")
assert(BuffFrame:GetParent() == UIParent and DebuffButton1:GetParent() == BuffFrame, "debuffs untouched")
buffs.hidden = nil
BuffFrame_UpdateAllBuffAnchors()
assert(BuffButton1:GetParent() == BuffFrame and ConsolidatedBuffs:GetParent() == UIParent, "buffs back")

-- The popup: overlays are opened with a right click.
ForeverStockUIEditMode:Show()
local function overlayFor(label)
    for _, child in ipairs(ForeverStockUIEditMode.children) do
        if child.label and child.label.text and child.label.text:find(label, 1, true) == 1 then return child end
    end
end
local shownBox = ForeverStockUIEditShown
overlayFor("Игрок").scripts.OnClick(overlayFor("Игрок"))
assert(shownBox:IsShown() and shownBox:GetChecked(), "Show switch offered and on")
shownBox:SetChecked(false)
shownBox.scripts.OnClick(shownBox)
assert(PlayerFrame:GetParent() == hider and settings.editLayout.PlayerFrame.hidden == true, "player frame off")
assert(overlayFor("Игрок").label.text:find("скрыт"), "overlay marks the hidden frame")
shownBox:SetChecked(true)
shownBox.scripts.OnClick(shownBox)
assert(PlayerFrame:GetParent() == UIParent and settings.editLayout.PlayerFrame.hidden == nil, "player frame on")

overlayFor("Цель цели").scripts.OnClick(overlayFor("Цель цели"))
assert(not shownBox:IsShown(), "target of target cannot be parked")

-- Buff popup sliders: per row and rows.
overlayFor("Бафы").scripts.OnClick(overlayFor("Бафы"))
assert(ForeverStockUIEditCount:IsShown() and ForeverStockUIEditCountText.text:find("В ряду"), "per-row slider")
ForeverStockUIEditCount:SetValue(6)
assert(buffs.columns == 6 and buffs.rows == nil, "per row set, all rows kept")
ForeverStockUIEditRows:SetValue(2)
assert(buffs.rows == 2, "rows set")
assert(BuffButton12:GetParent() == BuffFrame and BuffButton13:GetParent() == BuffFrame, "12 icons fit 6x2")

-- Pet bar grid: up to 10 cells, 5 x 2, the rest parked; the slider stops at 10.
overlayFor("Панель питомца").scripts.OnClick(overlayFor("Панель питомца"))
local count, rowsS = ForeverStockUIEditCount, ForeverStockUIEditRows
assert(count:IsShown() and ForeverStockUIEditCountText.text:find("Ячеек"), "pet bar has the cell slider")
assert(select(2, count:GetMinMaxValues()) == 10, "pet bar: 10 cells at most")
assert(settings.editLayout.PetActionBarFrame.count == nil, "pet stock layout untouched when opened")
count:SetValue(10)
rowsS:SetValue(2)
local pet = settings.editLayout.PetActionBarFrame
assert(pet.count == 10 and pet.rows == 2, "pet grid stored")
point, relative, relPoint, x, y = PetActionButton7:GetPoint(1)
assert(point == "BOTTOMLEFT" and relative == PetActionButton1 and x == 38 and y == 38, "pet cell 7: row 2, column 2")
assert(PetActionButton1:GetPoint(1) == "LEFT" and select(2, PetActionButton1:GetPoint(1)) == PetActionBarFrame,
    "first pet button keeps its stock anchor")
count:SetValue(8)
point, relative = PetActionButton9:GetPoint(1)
assert(point == "RIGHT" and relative == UIParent, "pet cells past the count are parked")

-- Totem bar: the four slots, max 4; summon and recall belong to the outline.
overlayFor("Панель тотемов").scripts.OnClick(overlayFor("Панель тотемов"))
assert(count:IsShown() and select(2, count:GetMinMaxValues()) == 4, "totem bar: 4 slots at most")
count:SetValue(4)
rowsS:SetValue(2)
point, relative, relPoint, x, y = MultiCastSlotButton4:GetPoint(1)
assert(point == "BOTTOMLEFT" and relative == MultiCastSlotButton1 and x == 36 and y == 36, "totem slot 4: 2 x 2")
assert(select(2, MultiCastSlotButton1:GetPoint(1)) == MultiCastSummonSpellButton, "slot 1 stays by the summon button")

-- Retail layout: the Retail look is applied before the frames are measured (the micro menu shrinks).
local lookAt
ui.ActionBars = { Apply = function() lookAt = lookAt or settings.barLayout end }
local repSpot = settings.editLayout.ReputationWatchBar
assert(repSpot, "reputation bar registered")
repSpot.position = { -700, -1000 }
assert(ui.ApplyEditLayout("retail"), "Retail layout started")
assert(settings.barLayout == "retail" and lookAt == "retail", "Retail look applied before measuring")
-- The reputation bar has no Retail spot: it follows the XP bar (StockPanels.lua); Classic keeps a saved spot.
assert(repSpot.position == nil, "Retail layout drops the reputation spot")
repSpot.position = { -700, -1000 }
ui.ApplyEditLayout("classic")
assert(repSpot.position and repSpot.position[1] == -700, "Classic layout keeps the reputation spot")
repSpot.position = nil
ui.ApplyEditLayout("retail")

-- Gryphons: own overlays, one saved spot per layout.
assert(overlayFor("Левый грифон") and overlayFor("Правый грифон"), "each gryphon has its own overlay")
local leftSpot = settings.editLayout.ForeverStockUILeftGryphon
leftSpot.position = { -800, -600 } -- dragged in Retail before per-layout spots existed
ui.ApplyEditLayout("classic")
assert(leftSpot.position == nil, "Classic has no saved spot: default place")
assert(leftSpot.positions.retail[1] == -800 and leftSpot.positions.retail[2] == -600, "Retail spot kept")
leftSpot.position, leftSpot.positions.classic = { -100, -900 }, { -100, -900 }
ui.ApplyEditLayout("retail")
assert(leftSpot.position[1] == -800 and leftSpot.position[2] == -600, "Retail spot back")
ui.ApplyEditLayout("classic")
assert(leftSpot.position[1] == -100, "Classic spot back")

-- Hidden gryphons have no outline; "Show gryphons" is ticked only while both ends show and brings both back.
local function runOnce()
    for frame in pairs(eventFrames) do
        local update = frame.scripts.OnUpdate
        if update then update(frame, 0.02) end
    end
end
local gryphonBox, artBox = checkboxes.showGryphons, checkboxes.barArtHidden
local leftOverlay, rightOverlay = overlayFor("Левый грифон"), overlayFor("Правый грифон")
local leftHolder = ForeverStockUILeftGryphon
runOnce()
assert(leftOverlay:IsShown() and rightOverlay:IsShown() and gryphonBox:GetChecked(), "both ends shown")
gryphonBox:Click()
runOnce()
assert(settings.showGryphons == false and not gryphonBox:GetChecked(), "gryphons switched off")
assert(not leftOverlay:IsShown() and not rightOverlay:IsShown(), "no outlines for switched off gryphons")
gryphonBox:Click()
runOnce()
assert(leftOverlay:IsShown() and rightOverlay:IsShown(), "outlines back")
artBox:Click()
runOnce()
assert(not leftOverlay:IsShown() and not rightOverlay:IsShown(), "no outlines without bar art")
assert(gryphonBox:GetChecked(), "the bar art switch leaves the gryphon switch alone")
artBox:Click()
runOnce()
assert(leftOverlay:IsShown(), "outlines back with bar art")
-- One end off with its own "Show" switch: its outline goes, the gryphon switch unticks.
leftOverlay.scripts.OnClick(leftOverlay)
assert(shownBox:IsShown() and shownBox:GetChecked(), "gryphon end has the Show switch")
shownBox:SetChecked(false)
shownBox.scripts.OnClick(shownBox)
runOnce()
assert(leftSpot.hidden == true and leftHolder:GetParent() == hider, "left end parked")
assert(not leftOverlay:IsShown() and rightOverlay:IsShown(), "only the hidden end loses its outline")
assert(settings.showGryphons ~= false and not gryphonBox:GetChecked(), "gryphon switch unticked for one end off")
gryphonBox:Click()
runOnce()
assert(leftSpot.hidden == nil and leftHolder:GetParent() == UIParent, "ticking the switch brings the end back")
assert(leftOverlay:IsShown() and gryphonBox:GetChecked() and settings.showGryphons == true, "both ends shown again")
-- Reopened editor: the switch follows a gryphon hidden elsewhere (setup wizard, profile).
ForeverStockUIEditMode:Hide()
settings.editLayout.ForeverStockUIRightGryphon.hidden = true
ForeverStockUIEditMode:Show()
assert(not gryphonBox:GetChecked() and not rightOverlay:IsShown(), "state read again on open")
settings.editLayout.ForeverStockUIRightGryphon.hidden = nil
ForeverStockUIEditMode:Hide()
ForeverStockUIEditMode:Show()

-- Setup wizard API: a spot by point, a layout loaded in place, the stock spot back for frames without a position.
local function runUpdates()
    for _ = 1, 2 do
        for frame in pairs(eventFrames) do
            local update = frame.scripts.OnUpdate
            if update then update(frame, 0.02) end
        end
    end
end
UIParent.w, UIParent.h = 1024, 768
local EM = ui.EditMode
local playerConfig = settings.editLayout.PlayerFrame
PlayerFrame.points = { { "TOPLEFT", UIParent, "TOPLEFT", -19, -4 } }
assert(EM.Place("PlayerFrame", "RIGHT", "CENTER", -170, -120), "player placed")
-- 30 x 30 frame, its right edge 170 left of the centre, its middle 120 under it: TOPRIGHT offset -682, -489.
assert(playerConfig.position[1] == -682 and playerConfig.position[2] == -489, "spot in Edit Mode format")
local px, py = ui.ComputeEditPosition("TOPLEFT", "TOPLEFT", 20, -200, 220, 160, 1024, 768)
assert(px == 20 + 220 - 1024 and py == -200, "top-left spot")
px, py = ui.ComputeEditPosition("BOTTOMRIGHT", "BOTTOMRIGHT", -8, 108, 300, 120, 1024, 768)
assert(px == -8 and py == 108 + 120 - 768, "bottom-right spot")
runUpdates()
assert(PlayerFrame:GetPoint(1) == "TOPRIGHT", "frame moved to the spot")

local leftGryphon = settings.editLayout.ForeverStockUILeftGryphon
EM.LoadLayout({ PlayerFrame = { position = { -500, -300 }, scale = 1.2 }, SomeTracker = { position = { 1, 2 } } },
    function(name) return name == "ForeverStockUILeftGryphon" end)
assert(settings.editLayout.PlayerFrame == playerConfig, "layout loaded in place: modules keep their table")
assert(playerConfig.position[1] == -500 and playerConfig.scale == 1.2, "saved values copied")
assert(settings.editLayout.SomeTracker.position[2] == 2, "new frames added")
assert(settings.editLayout.ForeverStockUILeftGryphon == leftGryphon and leftGryphon.positions, "skipped entry untouched")
assert(next(settings.editLayout.PetActionBarFrame) == nil, "frames missing from the layout lose their settings")
runUpdates()
assert(PlayerFrame.scale == 1.2, "scale applied")
-- The client re-anchors a unit frame after login: the saved spot wins on the next pass.
PlayerFrame:ClearAllPoints()
PlayerFrame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -19, -4)
runUpdates()
assert(PlayerFrame:GetPoint(1) == "TOPRIGHT" and select(4, PlayerFrame:GetPoint(1)) == -500, "saved spot back after the client moved it")
EM.LoadLayout({})
assert(playerConfig.position == nil, "no position")
assert(PlayerFrame:GetPoint(1) == "TOPLEFT" and select(4, PlayerFrame:GetPoint(1)) == -19, "stock spot back")
assert(PlayerFrame.scale == 1, "stock scale back")
assert(EM.SetBarStyle("retail") and settings.barLayout == "retail", "bar look without moving bars")
EM.SetBarStyle("classic")

-- A frame placed by Edit Mode leaves the client's managed table; other keys stay.
assert(UIPARENT_MANAGED_FRAME_POSITIONS.PlayerFrame == nil, "placed frame out of the client layout")
assert(UIPARENT_MANAGED_FRAME_POSITIONS.PETACTIONBAR_YPOS, "other managed keys kept")
-- The quest tracker moved by the client in combat goes back to its spot at once.
local watchConfig = settings.editLayout.WatchFrame
watchConfig.position = { -50, -300 }
runUpdates()
InCombatLockdown = function() return true end
WatchFrame:ClearAllPoints()
WatchFrame:SetPoint("TOPRIGHT", MinimapCluster, "BOTTOMRIGHT", 0, -14)
local wp, wrel, _, wx, wy = WatchFrame:GetPoint(1)
assert(wp == "TOPRIGHT" and wrel == UIParent and wx == -50 and wy == -300 and WatchFrame:GetNumPoints() == 1,
    "tracker pinned back in combat")
InCombatLockdown = function() return false end

-- /fuimoves: frames the client moves in combat, by caller, and their shift from the start of combat.
local function fireAll(event)
    for frame in pairs(eventFrames) do
        if frame.scripts and frame.scripts.OnEvent then frame.scripts.OnEvent(frame, event) end
    end
end
InCombatLockdown = function() return true end
fireAll("PLAYER_REGEN_DISABLED")
PlayerFrame.GetBottom = function() return 112 end
PlayerFrame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, 12)
InCombatLockdown = function() return false end
fireAll("PLAYER_REGEN_ENABLED")
PlayerFrame.GetBottom = nil
PlayerFrame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, 0) -- out of combat: not counted
local lines, realPrint = {}, print
print = function(...) lines[#lines + 1] = table.concat({ ... }, " ") end
SlashCmdList.FOREVERUIMOVES("")
print = realPrint
local report = table.concat(lines, "\n")
assert(report:find("PlayerFrame %+0%.0 %+12%.0"), "shift over the combat: " .. report)
assert(report:find("1x PlayerFrame | UIParent%.lua:100 `UIParent_ManageFramePositions'"), "caller counted once: " .. report)

-- Frame-to-frame docking and red center alignment guides:
-- Give UIParent and two test frames real geometry derived from their SetPoint anchors.
function UIParent:GetLeft() return 0 end
function UIParent:GetBottom() return 0 end
function UIParent:GetRight() return self.w end
function UIParent:GetTop() return self.h end
function UIParent:GetCenter() return self.w / 2, self.h / 2 end
local function makeGeomFrame(name, w, h)
    local f = new("Frame", name, UIParent)
    f.w, f.h = w, h
    local function resolve(self)
        local p = self.points[1]
        if not p or not p[2] then return 0, 0, self.w, self.h end
        local rel, rp, x, y = p[2], p[3], p[4] or 0, p[5] or 0
        local rl, rb, rr, rt
        if rel == UIParent then
            rl, rb, rr, rt = 0, 0, UIParent.w, UIParent.h
        else
            rl = rel:GetLeft()
            rb = rel:GetBottom()
            rr = rel:GetRight()
            rt = rel:GetTop()
        end
        local ax = rp:find("LEFT") and rl or rp:find("RIGHT") and rr or (rl + rr) / 2
        local ay = rp:find("TOP") and rt or rp:find("BOTTOM") and rb or (rb + rt) / 2
        ax, ay = ax + x, ay + y
        local pt = p[1]
        local left = pt:find("LEFT") and ax or pt:find("RIGHT") and ax - self.w or ax - self.w / 2
        local top = pt:find("TOP") and ay or pt:find("BOTTOM") and ay + self.h or ay + self.h / 2
        return left, top - self.h, self.w, self.h
    end
    function f:GetLeft() local l = resolve(self) return l end
    function f:GetBottom() local _, b = resolve(self) return b end
    function f:GetRight() local l, _, w = resolve(self) return l + w end
    function f:GetTop() local _, b, _, h = resolve(self) return b + h end
    function f:GetCenter() local l, b, w, h = resolve(self) return l + w / 2, b + h / 2 end
    return f
end
local shiftDown = false
IsShiftKeyDown = function() return shiftDown end
local dockA = makeGeomFrame("DockTestA", 100, 40)
local dockB = makeGeomFrame("DockTestB", 80, 40)
dockA:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", 200, 500)
dockB:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", 400, 500)
local eA = ui.RegisterEditFrame(dockA, "Dock A")
local eB = ui.RegisterEditFrame(dockB, "Dock B")
ForeverStockUIEditMode:Show()
runUpdates()
local ovA, ovB = eA.overlay, eB.overlay
local function addOverlayGeom(ov)
    function ov:GetLeft()
        local p = self.points[1]
        if p and p[1] == "CENTER" and p[2] == UIParent and p[3] == "BOTTOMLEFT" then return p[4] - self.w / 2 end
        return 0
    end
    function ov:GetBottom()
        local p = self.points[1]
        if p and p[1] == "CENTER" and p[2] == UIParent and p[3] == "BOTTOMLEFT" then return p[5] - self.h / 2 end
        return 0
    end
    function ov:GetRight() return self:GetLeft() + self.w end
    function ov:GetTop() return self:GetBottom() + self.h end
    function ov:GetCenter() return self:GetLeft() + self.w / 2, self:GetBottom() + self.h / 2 end
    function ov:GetSize() return self.w, self.h end
end
addOverlayGeom(ovA)
addOverlayGeom(ovB)

-- Helper to simulate dragging an overlay so its center moves to (cx, cy).
local function dragOverlay(ov, cx, cy)
    ov.scripts.OnDragStart(ov)
    ov:ClearAllPoints()
    ov:SetPoint("CENTER", UIParent, "BOTTOMLEFT", cx, cy)
    if ov.scripts.OnUpdate then ov.scripts.OnUpdate(ov, 0.016) end
    ov.scripts.OnDragStop(ov)
    runUpdates()
end

-- 1) Edge-to-edge docking: drag DockTestB 2px right of DockTestA (A is [200..300] x [460..500], B width 80 -> center at 342, 480)
dragOverlay(ovB, 342, 480)
assert(EM.Docked("DockTestB"), "DockTestB docked to DockTestA")
assert(math.abs(dockB:GetLeft() - dockA:GetRight()) < 0.01, "DockTestB sits flush on the right of DockTestA")
assert(type(settings.editDocks) == "table" and settings.editDocks.DockTestB and settings.editDocks.DockTestB.target == "DockTestA", "dock saved")

-- 2) Shift + drag moves the whole docked group together.
shiftDown = true
local oldALeft = dockA:GetLeft()
dragOverlay(ovB, 440, 480)
shiftDown = false
assert(EM.Docked("DockTestB"), "Shift-drag keeps the group docked")
assert(math.abs(dockA:GetLeft() - (oldALeft + 100)) < 0.01, "lead moved with the group")
assert(math.abs(dockB:GetLeft() - dockA:GetRight()) < 0.01, "docked member stayed flush")

-- 3) Plain drag pulls the frame out of the group.
dragOverlay(ovB, 700, 300)
assert(not EM.Docked("DockTestB"), "plain drag undocks the frame")
assert(settings.editDocks == nil, "saved docks cleared when empty")

-- 3b) Alignment-preserving docking: centered, arbitrary offset, and right-edge alignment between wide and narrow frames.
local dockWide = makeGeomFrame("DockWide", 200, 40)
local dockNarrow = makeGeomFrame("DockNarrow", 80, 40)
dockWide:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", 200, 600)   -- [200..400] x [560..600], center x = 300
dockNarrow:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", 600, 600)
local eWide = ui.RegisterEditFrame(dockWide, "Dock Wide")
local eNarrow = ui.RegisterEditFrame(dockNarrow, "Dock Narrow")
runUpdates()
local ovWide, ovNarrow = eWide.overlay, eNarrow.overlay
addOverlayGeom(ovWide)
addOverlayGeom(ovNarrow)

-- Centered under DockWide (center x = 300, top y = 558 -> center y = 538)
dragOverlay(ovNarrow, 300, 538)
assert(EM.Docked("DockNarrow"), "narrow frame docked under wide frame")
assert(settings.editDocks.DockNarrow.align == "CENTER", "centered alignment detected")
assert(dockNarrow:GetPoint(1) == "TOP" and select(3, dockNarrow:GetPoint(1)) == "BOTTOM", "TOP->BOTTOM anchor used")
assert(math.abs((dockNarrow:GetLeft() + dockNarrow:GetRight()) / 2 - 300) < 0.01, "narrow frame stays centered")
assert(math.abs(dockNarrow:GetTop() - dockWide:GetBottom()) < 0.01, "narrow frame sits flush below wide frame")

-- Shift + drag on centered child moves the whole cluster while keeping centered alignment.
shiftDown = true
local oldWideLeft = dockWide:GetLeft()
dragOverlay(ovNarrow, 380, 538)
shiftDown = false
assert(EM.Docked("DockNarrow"), "Shift-drag keeps centered dock")
assert(math.abs(dockWide:GetLeft() - (oldWideLeft + 80)) < 0.01, "wide parent moved with Shift-drag")
assert(math.abs((dockNarrow:GetLeft() + dockNarrow:GetRight()) / 2 - (dockWide:GetLeft() + dockWide:GetRight()) / 2) < 0.01,
    "centered alignment preserved during Shift-drag")

-- Plain drag undocks, then arbitrary offset (+35px from DockWide left):
dragOverlay(ovNarrow, 700, 150)
assert(not EM.Docked("DockNarrow"), "plain drag undocks narrow frame")
local wLeft, wBot = dockWide:GetLeft(), dockWide:GetBottom()
dragOverlay(ovNarrow, wLeft + 35 + 40, wBot - 22)
assert(EM.Docked("DockNarrow") and settings.editDocks.DockNarrow.align == "OFFSET", "arbitrary offset preserved")
assert(math.abs(dockNarrow:GetLeft() - (wLeft + 35)) < 0.01, "narrow frame stays at +35px offset")

-- Plain drag undocks, then right-edge alignment (END):
dragOverlay(ovNarrow, 700, 150)
dragOverlay(ovNarrow, dockWide:GetRight() - 40, dockWide:GetBottom() - 22)
assert(EM.Docked("DockNarrow") and settings.editDocks.DockNarrow.align == "END", "right-edge alignment detected")
assert(math.abs(dockNarrow:GetRight() - dockWide:GetRight()) < 0.01, "narrow frame flush with right edge")
dragOverlay(ovNarrow, 700, 150)
assert(not EM.Docked("DockNarrow") and settings.editDocks == nil, "undocked cleanly")

-- 4) Red center alignment guides: locate the guides frame (overlay child of editor with 2 textures).
local guidesFrame, guideV, guideH
for _, child in ipairs(ForeverStockUIEditMode.children) do
    if #child.children == 2 and child.children[1].kind == "Texture" then
        guidesFrame = child
        guideV, guideH = child.children[1], child.children[2]
        break
    end
end
assert(guidesFrame and guideV and guideH, "center guide lines created")
assert(not guideV:IsShown() and not guideH:IsShown(), "guides hidden at rest")

-- Drag DockTestA to screen center (512, 384) without releasing yet: both red lines light up,
-- anchored identically to the grid center lines; center snap wins over grid-edge snap.
settings.editSnap = true
settings.editGridSpacing = 24
ovA.scripts.OnDragStart(ovA)
ovA:ClearAllPoints()
ovA:SetPoint("CENTER", UIParent, "BOTTOMLEFT", 513, 383)
ovA.scripts.OnUpdate(ovA, 0.016)
assert(guidesFrame:IsShown() and guideV:IsShown() and guideH:IsShown(), "red center lines light up on screen center")
local gp1, grel1, grp1, gx1, gy1 = guideV:GetPoint(1)
assert(gp1 == "TOP" and grel1 == guidesFrame and grp1 == "TOP" and gx1 == 0 and gy1 == 0,
    "vertical screen center guide aligns with grid center")
local hp1, hrel1, hrp1, hx1, hy1 = guideH:GetPoint(1)
assert(hp1 == "LEFT" and hrel1 == guidesFrame and hrp1 == "LEFT" and hx1 == 0 and hy1 == 0,
    "horizontal screen center guide aligns with grid center")
ovA.scripts.OnDragStop(ovA)
runUpdates()
local acx, acy = dockA:GetCenter()
assert(math.abs(acx - 512) < 0.01 and math.abs(acy - 384) < 0.01,
    "center snap places 100px frame on exact screen center despite 24px grid")
settings.editSnap = false
assert(not guideV:IsShown() and not guideH:IsShown(), "guides hide after drag stop")
runUpdates()

-- Drag DockTestB to align its vertical center (y) with DockTestA's center (away from screen center): horizontal red line lights up.
local _, ay = ovA:GetCenter()
ovB.scripts.OnDragStart(ovB)
ovB:ClearAllPoints()
ovB:SetPoint("CENTER", UIParent, "BOTTOMLEFT", 200, ay + 1)
ovB.scripts.OnUpdate(ovB, 0.016)
assert(guidesFrame:IsShown() and guideH:IsShown(), "red line lights up when frame centers align")
ovB.scripts.OnDragStop(ovB)
assert(not guidesFrame:IsShown(), "guides hide on drop")
ForeverStockUIEditMode:Hide()

-- Late-registered frames (e.g. CooldownManager) keep their saved docks across reload and link on registration.
settings.editDocks = {
    LateChild = { target = "LateParent", side = "BOTTOM", align = "CENTER" },
}
-- Docking/undocking another pair must not wipe unregistered LateChild from settings.editDocks.
ForeverStockUIEditMode:Show()
runUpdates()
dragOverlay(ovB, dockA:GetRight() + 42, dockA:GetBottom() + 20)
dragOverlay(ovB, 700, 150)
assert(settings.editDocks and settings.editDocks.LateChild and settings.editDocks.LateChild.target == "LateParent",
    "unregistered late dock preserved when saving other docks")
local lateParent = makeGeomFrame("LateParent", 180, 40)
local lateChild = makeGeomFrame("LateChild", 80, 40)
lateParent:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", 300, 600)
ui.RegisterEditFrame(lateParent, "Late Parent")
ui.RegisterEditFrame(lateChild, "Late Child")
runUpdates()
assert(EM.Docked("LateChild"), "late-registered child links to its saved parent")
local lp, lrel, lrp, ldx, ldy = lateChild:GetPoint(1)
assert(lp == "TOP" and lrel == lateParent and lrp == "BOTTOM" and ldx == 0 and ldy == 0,
    "late-registered child anchors cleanly without offset drift")

-- 5) Bottom bar separation: MainMenuBar uses ActionButton boundsOnly, CharacterMicroButton uses hit insets,
-- and plain-dragging a parent frame without Shift detaches Blizzard-anchored children in place instead of
-- dragging them along.
if EM.Entry("MainMenuBar") then
    assert(EM.Entry("MainMenuBar").boundsOnly == true, "MainMenuBar uses button boundsOnly")
end
assert(EM.Entry("CharacterMicroButton").useHitInsets == true, "CharacterMicroButton trims invisible top padding")

local clientParent = makeGeomFrame("ClientBarParent", 200, 40)
local clientChild = makeGeomFrame("ClientBarChild", 100, 40)
clientParent:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", 200, 120)
clientChild:SetPoint("LEFT", clientParent, "RIGHT", 20, 0)
local eCP = ui.RegisterEditFrame(clientParent, "Client Parent")
local eCC = ui.RegisterEditFrame(clientChild, "Client Child")
runUpdates()
local childStartLeft, childStartBottom = clientChild:GetLeft(), clientChild:GetBottom()
assert(math.abs(childStartLeft - 420) < 0.01 and math.abs(childStartBottom - 80) < 0.01, "child starts anchored to parent")

-- Cancelled plain drag restores child's original anchor to clientParent.
local ovCP = overlayFor("Client Parent")
addOverlayGeom(ovCP)
ovCP.scripts.OnDragStart(ovCP)
ovCP:ClearAllPoints()
ovCP:SetPoint("CENTER", UIParent, "BOTTOMLEFT", 300, 300)
ovCP.scripts.OnUpdate(ovCP, 0.016)
assert(math.abs(clientChild:GetLeft() - childStartLeft) < 0.01, "child stays put during plain drag")
InCombatLockdown = function() return true end
EM.Close() -- cancels active drag via editor OnHide -> stopDrag(false)
InCombatLockdown = function() return false end
assert(select(2, clientChild:GetPoint(1)) == clientParent, "cancelled drag restores Blizzard anchor")

-- Committed plain drag pins child at its own UIParent spot and saves its position.
clientParent:ClearAllPoints()
clientParent:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", 200, 120)
ForeverStockUIEditMode:Show()
runUpdates()
childStartLeft, childStartBottom = clientChild:GetLeft(), clientChild:GetBottom()
dragOverlay(ovCP, 400, 300)
assert(math.abs(clientParent:GetLeft() - 200) > 10, "parent moved to new spot")
assert(math.abs(clientChild:GetLeft() - childStartLeft) < 0.01 and math.abs(clientChild:GetBottom() - childStartBottom) < 0.01,
    "child stayed at its original screen spot after plain drag")
assert(type(settings.editLayout.ClientBarChild.position) == "table", "child position saved independently")

-- 6) Parent-child cycle guard: a parent frame must never auto-dock or link via editDocks onto one of its
-- own WoW child frames (prevents CSimpleFrame layout cycles / AppHangB1 in 3.3.5a).
local cycleParent = makeGeomFrame("ParentChildCycleParent", 200, 40)
local cycleChild = makeGeomFrame("ParentChildCycleChild", 80, 40)
cycleChild:SetParent(cycleParent)
cycleParent:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", 600, 700)
cycleChild:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", 900, 700)
ui.RegisterEditFrame(cycleParent, "Cycle Parent")
ui.RegisterEditFrame(cycleChild, "Cycle Child")
ForeverStockUIEditMode:Show()
runUpdates()
local ovCycle = overlayFor("Cycle Parent")
addOverlayGeom(ovCycle)
-- Drag cycleParent right next to cycleChild (within DOCK_SNAP = 6 px): must NOT dock onto its child.
dragOverlay(ovCycle, 798, 680)
assert(not EM.Docked("ParentChildCycleParent"), "parent must not dock onto its own child")
assert(select(2, cycleParent:GetPoint(1)) ~= cycleChild, "parent not anchored to its child")
-- Saved editDocks attempting to dock parent onto child must also be rejected.
settings.editDocks = {
    ParentChildCycleParent = { target = "ParentChildCycleChild", side = "LEFT", align = "CENTER" },
}
local lateCycle = makeGeomFrame("ParentChildCycleParent2", 120, 40)
local lateCycleChild = makeGeomFrame("ParentChildCycleChild2", 60, 40)
lateCycleChild:SetParent(lateCycle)
settings.editDocks.ParentChildCycleParent2 = { target = "ParentChildCycleChild2", side = "LEFT", align = "CENTER" }
ui.RegisterEditFrame(lateCycle, "Cycle Parent 2")
ui.RegisterEditFrame(lateCycleChild, "Cycle Child 2")
runUpdates()
assert(not EM.Docked("ParentChildCycleParent2"), "saved dock from parent onto child rejected")
settings.editDocks = nil

ForeverStockUIEditMode:Hide()

print("EditModeFrames OK: Retail look before measuring, pet and totem grids, buff and debuff grids, row limit, hiding auras, Show switch, popup sliders, hidden gryphons without outlines, setup API (place, load in place, stock spots back), docking, red center guides")
