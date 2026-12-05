-- Run with Lua 5.1 from the addon directory.
local methods, created = {}, 0
local function object(kind, parent)
    created = created + 1
    return setmetatable({ kind = kind, parent = parent, shown = true, alpha = 1,
        children = {}, regions = {}, scripts = {}, events = {} }, { __index = methods })
end

function CreateFrame(kind, name, parent, template)
    if template == "UIPanelScrollFrameTemplate" then assert(name, "WotLK scroll templates need a name") end
    local frame = object(kind, parent)
    frame.name = name
    if template == "GameTooltipTemplate" then
        for i = 1, 3 do _G[name .. "TextLeft" .. i] = object("FontString", frame) end
    end
    if parent then table.insert(parent.children, frame) end
    if name then _G[name] = frame end
    return frame
end

local function region(frame, kind)
    local value = object(kind, frame)
    table.insert(frame.regions, value)
    return value
end

for _, key in ipairs({ "SetShadowColor", "SetShadowOffset", "SetJustifyH", "SetJustifyV", "SetWordWrap",
    "RegisterForDrag", "SetBackdrop", "SetBackdropColor", "SetBackdropBorderColor", "SetAutoFocus", "SetMaxLetters", "ClearFocus", "EnableMouseWheel" }) do
    methods[key] = function() end
end
function methods:SetSize(w, h) self.width, self.height = w, h end
function methods:SetWidth(w) self.width = w end
function methods:SetHeight(h) self.height = h end
function methods:GetWidth() return self.width or (self.parent.width - 4) end
function methods:GetHeight() return self.height or (self.parent.height - 4) end
function methods:SetFont(...) self.font = {...} end
function methods:ClearAllPoints() self.points = nil end
function methods:SetAllPoints(relative) self.allPoints = relative end
function methods:SetTexCoord(...) self.uv = {...} end
function methods:GetTexCoord() return unpack(self.uv or {0, 1, 0, 1}) end
function methods:SetScrollChild(value) self.scrollChild = value end
function methods:SetCooldown(start, length) self.start, self.length = start, length end
function methods:SetPoint(point, ...)
    self.points = self.points or {}
    for i, anchor in ipairs(self.points) do
        if anchor[1] == point then self.points[i] = {point, ...}; return end
    end
    table.insert(self.points, {point, ...})
end
function methods:CreateFontString() return region(self, "FontString") end
function methods:CreateTexture(_, layer, _, sublevel)
    local texture = region(self, "Texture")
    texture.layer, texture.sublevel = layer, sublevel
    return texture
end
function methods:GetObjectType() return self.kind end
function methods:GetChildren() return unpack(self.children) end
function methods:GetNumChildren() return #self.children end
function methods:GetRegions() return unpack(self.regions) end
function methods:GetFrameStrata() return self.strata or "BACKGROUND" end
function methods:SetFrameStrata(value)
    assert(value ~= "UNKNOWN", "SetFrameStrata(): Unknown frame strata: UNKNOWN")
    self.strata = value
end
function methods:GetFrameLevel() return self.frameLevel or 1 end
function methods:SetFrameLevel(value) self.frameLevel = value end
function methods:SetScale(value) self.scale = value end
function methods:GetEffectiveScale() return (self.scale or 1) * (self.parent and self.parent:GetEffectiveScale() or 1) end
function methods:GetEffectiveDepth() return self.depth or (self.parent and self.parent:GetEffectiveDepth()) or 0 end
function methods:GetCenter() return self.centerX, self.centerY end
function methods:GetLeft() return self.rect and self.rect[1] end
function methods:GetRight() return self.rect and self.rect[2] end
function methods:GetBottom() return self.rect and self.rect[4] end
function methods:GetRect()
    local r = self.rect
    if r then return r[1], r[4], r[2] - r[1], r[3] - r[4] end
end
function methods:SetHitRectInsets(...) self.hitInsets = { ... } end
-- Hidden scanning tooltip: links resolve through `tooltipLines`, units through `tooltipUnits`.
local tooltipLines, tooltipUnits = {}, {}
local function fillTooltip(self, lines)
    self.lines = lines or {}
    for i = 1, 3 do
        local line = _G[self.name .. "TextLeft" .. i]
        if line then line:SetText(self.lines[i]) end
    end
end
function methods:SetOwner() end
function methods:ClearLines() fillTooltip(self, {}) end
function methods:NumLines() return #(self.lines or {}) end
function methods:SetHyperlink(link) fillTooltip(self, tooltipLines[link]) end
function methods:SetUnit(unit) fillTooltip(self, tooltipUnits[unit]) end
function methods:SetClampRectInsets(...) self.clampInsets = { ... } end
function methods:SetClampedToScreen(value) self.clamped = value end
function methods:IsClampedToScreen() return self.clamped end
function methods:GetPoint(index)
    local anchor = self.points and self.points[index or 1]
    if anchor then return unpack(anchor) end
end
function methods:GetTop()
    if self.rect then return self.rect[3] end
    return self.centerY and self.centerY + self:GetHeight() / 2 end
function methods:EnableDrawLayer(layer) self.enabledLayer = layer end
function methods:SetAlpha(value) self.alpha = value end
function methods:GetAlpha() return self.alpha end
function methods:GetEffectiveAlpha() return self.alpha * (self.parent and self.parent:GetEffectiveAlpha() or 1) end
function methods:EnableMouse(value) self.mouse = value end
function methods:SetScript(name, fn) self.scripts[name] = fn end
function methods:Disable() self.disabled = true end
function methods:Enable() self.disabled = false end
methods.HookScript = methods.SetScript
function methods:RegisterEvent(name) self.events[name] = true end
function methods:UnregisterEvent(name) self.events[name] = nil end
function methods:IsShown() return self.shown end
function methods:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
function methods:Show()
    self.shown = true
    -- A secure OnShow wrap runs its snippet with `self` (the frame) and `owner` (the header).
    if self.wrap and self.wrap.script == "OnShow" then
        local snippet = assert(loadstring(self.wrap.body))
        setfenv(snippet, { self = self, owner = self.wrap.header })
        snippet()
    end
    if self.scripts.OnShow then self.scripts.OnShow(self) end
end
function methods:SetAttribute(key, value) self.attributes = self.attributes or {}; self.attributes[key] = value end
function methods:GetAttribute(key) return self.attributes and self.attributes[key] end
function methods:SetFrameRef(key, frame) self.refs = self.refs or {}; self.refs[key] = frame end
function methods:GetFrameRef(key) return self.refs and self.refs[key] end
function methods:IsProtected() return self.protected end
UIPanelWindows = {}
function ToggleFrame() end
-- The resizer wraps itself; ToggleFrame is a no-op, so its own snippet never runs here.
function SecureHandlerWrapScript(frame, script, header, body)
    frame.wrap = { script = script, header = header, body = body }
    frame.wraps = (frame.wraps or 0) + 1
end
function methods:Hide()
    self.shown = false
    if self.scripts.OnHide then self.scripts.OnHide(self) end
end
function methods:SetTexture(value, ...)
    self.texture = value
    if type(value) == "number" then self.solid = {value, ...} end
end
function methods:GetTexture() return self.texture end
function methods:SetBlendMode(value) self.blend = value end
function methods:SetVertexColor(...) self.vertex = {...} end
function methods:GetVertexColor() return unpack(self.vertex or {1, 1, 1}) end
methods.SetStatusBarTexture = methods.SetTexture
function methods:SetText(value)
    self.text = tostring(value)
    if self.kind == "EditBox" and self.scripts.OnTextChanged then self.scripts.OnTextChanged(self) end
end
function methods:GetText() return self.text end
function methods:GetStringWidth() return #self.text:gsub("[\128-\191]", "") * 7 end
function methods:SetTextColor(...) self.color = {...} end
methods.SetStatusBarColor = methods.SetTextColor
function methods:GetStatusBarColor() return unpack(self.color) end
function methods:SetMinMaxValues(low, high) self.low, self.high = low, high end
function methods:GetMinMaxValues() return self.low, self.high end
function methods:SetValue(value) self.value = value end
function methods:GetValue() return self.value end

local now, conflict, inCombat = 100, false, false
local resolution = "1600x900"
local locked, instance = false, "none"
local cvars = { nameplateAllowOverlap = "1", nameplateDistance = "30" }
local options = {}
local media = {}
local mediaPaths = {
    font = { ["Test Font"] = "test-font.ttf", ["Тестовая гарнитура"] = "cyrillic-font.ttf" },
    statusbar = { ["Test Stripes"] = "test-stripes.tga", ["Test Gloss"] = "test-gloss.tga" },
}
local fontNames = { "Test Font", "Тестовая гарнитура" }
for i = 1, 6 do
    local name = "Example font " .. i
    fontNames[#fontNames + 1] = name
    mediaPaths.font[name] = "example-font-" .. i .. ".ttf"
end
function media:HashTable(kind) return mediaPaths[kind] end
function media:List(kind)
    if kind == "font" then return fontNames end
    return { "Test Gloss", "Test Stripes" }
end
function LibStub(name) if name == "LibSharedMedia-3.0" then return media end end
local mainOptions, openedCategory
local ui = {
    Options = function()
        mainOptions = CreateFrame("Frame")
        mainOptions:Hide()
        return mainOptions
    end,
    Checkbox = function(_, key, _, _, _, apply) options[key] = { apply = apply } end,
    Slider = function(_, key, _, _, _, apply, _, settings)
        local slider = { apply = apply, Disable = function(self) self.disabled = true end }
        slider.select = function(value) settings[key] = value; apply() end
        options[key] = slider
        return slider
    end,
}
function InterfaceOptionsFrame_OpenToCategory(panel) openedCategory = panel; panel:Show() end
local longName = string.rep("Я", 30)
local units = { player = { level = 25 }, target = { guid = "A", name = longName, level = 23, kind = "elite",
    debuffs = { { "poison", 3, 102, "player" }, { "curse", 1, 130 } }, buffs = { { "ward", 1, 0 } } } }
function IsAddOnLoaded(name) return name == "!!RefinedBlizzPlates" and conflict end
function GetCVar(name) return name == "gxResolution" and resolution or cvars[name] end
function SetCVar(name, value) assert(cvars[name] and not locked); cvars[name] = value end
function InCombatLockdown() return locked end
function IsInInstance() return instance ~= "none", instance end
function GetTime() return now end
function GetQuestDifficultyColor(level) return { r = level / units.player.level, g = 1, b = 0 } end
function UnitGUID(unit) return units[unit] and units[unit].guid end
function UnitName(unit) return units[unit].name end
function UnitLevel(unit) return units[unit].level end
function UnitClassification(unit) return units[unit].kind end
function UnitAffectingCombat(unit) return unit == "player" and inCombat or units[unit].combat end
function UnitThreatSituation(_, unit) return units[unit].threat end
function UnitCreatureType(unit) return units[unit].creature end
function UnitIsPlayer(unit) return units[unit].player end
function UnitPlayerControlled(unit) return units[unit].controlled end
function UnitIsFriend(_, unit) return units[unit].friendly end
function UnitExists(unit) return units[unit] ~= nil end
function UnitIsVisible(unit) return units[unit] ~= nil and units[unit].visible ~= false end
function UnitClass(unit) local class = units[unit] and units[unit].class return class, class end
function GetNumRaidMembers() return 0 end
function UnitIsUnit(a, b) return a == b end
function UnitInParty() end
function UnitInRaid() end
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
function GetNumPartyMembers() return 0 end
RAID_CLASS_COLORS = { MAGE = { r = 0.41, g = 0.8, b = 0.94 } }
function UnitReaction(unit) return units[unit].reaction end
function UnitCastingInfo(unit)
    local cast = units[unit].cast
    if cast then return cast.name, nil, cast.name, cast.icon, cast.start, cast.finish, nil, 1, cast.shield end
end
function UnitChannelInfo() end
function IsSpellKnown(id) return id == 1766 end
function GetSpellInfo() return "Kick" end
local spellCooldown = 0
function GetSpellCooldown() return spellCooldown > 0 and now or 0, spellCooldown, 1 end
local cursorX, cursorY = 0, 0
function GetCursorPosition() return cursorX, cursorY end
local mouseFocus
function GetMouseFocus() return mouseFocus end
function GetRaidTargetIndex(unit) return units[unit] and units[unit].icon end
function UnitHealth(unit) return units[unit] and units[unit].health or 0 end
function UnitHealthMax(unit) return units[unit] and units[unit].healthMax or 0 end
local function aura(unit, key, index)
    local entry = units[unit][key] and units[unit][key][index]
    if entry then return entry[1], nil, entry[1], entry[2], nil, 30, entry[3], entry[4] end
end
function UnitDebuff(unit, index) return aura(unit, "debuffs", index) end
function UnitBuff(unit, index) return aura(unit, "buffs", index) end

WorldFrame = CreateFrame("Frame")
WorldFrame:SetSize(1600, 900)
UIParent = CreateFrame("Frame")
SlashCmdList, UISpecialFrames = {}, {}
local stockBorder = [[Interface\Tooltips\Nameplate-Border]]
local stockThreat = [[Interface\TargetingFrame\UI-TargetingFrame-Flash]]
local function plate(name)
    local frame = CreateFrame("Frame", nil, WorldFrame)
    frame.strata = "UNKNOWN"
    frame.depth = 20
    local health = CreateFrame("StatusBar", nil, frame)
    health.centerX, health.centerY = 503.25, 310.5
    health:SetHeight(8)
    health:SetMinMaxValues(0, 100)
    health:SetValue(35)
    health:SetStatusBarColor(1, 0, 0)
    local cast = CreateFrame("StatusBar", nil, frame)
    cast:SetMinMaxValues(0, 10)
    cast:SetValue(4)
    region(cast, "FontString"):SetText("Native cast")
    cast:Hide()
    for i = 1, 11 do region(frame, (i == 7 or i == 8) and "FontString" or "Texture") end
    frame.regions[1]:SetTexture(stockThreat)
    frame.regions[2]:SetTexture(stockBorder)
    frame.regions[5]:SetTexture("cast-icon")
    frame.regions[7]:SetText(name)
    frame.regions[8]:SetText(23)
    frame.regions[10]:SetTexture("raid-marker")
    region(frame, "FontString"):SetText("Extra native label")
    for _, i in ipairs({1, 4, 6, 9, 11}) do frame.regions[i]:Hide() end
    return frame
end

local a, b = plate(longName), plate(longName)
b:SetAlpha(0.6)
local unrelated = plate("Not a nameplate")
unrelated.regions[2]:SetTexture("other border")
local create = CreateFrame
local driver
function CreateFrame(...)
    local frame = create(...)
    driver = driver or frame
    return frame
end

local forbidden = {"CreateMaskTexture", "AddMaskTexture", "SetColorTexture", "SetShown", "C_NamePlate",
    "C_Timer", "C_AddOns", "BackdropTemplate", "SetAtlas", "SetIgnoreParentScale", "SetSnapToPixelGrid"}
for _, suffix in ipairs({"NameplateBoxes", "NameplateStyle", "NameplateGroup", "NameplateOptions", "Nameplates", "NameplateEdge"}) do
    local filename = "ForeverUI_" .. suffix .. ".lua"
    local file = assert(io.open(filename, "r"))
    local source = file:read("*a")
    file:close()
    for _, keyword in ipairs(forbidden) do assert(not source:find(keyword, 1, true), filename .. ": " .. keyword) end
    assert(loadfile(filename))("ForeverUI", ui)
end
assert(WoWForeverNameplates:RegisterBox("early", { update = function() end }))
assert(WoWForeverNameplates:SetBoxEnabled("early", false))
-- Level lines were once cached as NPC titles: the login drops them and keeps real titles.
ForeverUI_NameplatesDB = { npcTitleCache = { ["Волк"] = "<Животное 80-го уровня (элита)>",
    ["Страж"] = "<Нежить ??-го уровня (босс)>", ["Брам"] = "<Банкир>" },
    edgeFadeInner = 100, edgeFadeOuter = 160, edgeFadeDefault100 = true, clickExtendDown = 0,
    clickMatchBar = true, clickWidth = 100 }   -- the removed bar mode and the old default width (checked further down)
driver.scripts.OnEvent(driver, "PLAYER_LOGIN")
assert(ForeverUI_NameplatesDB.clickMatchBar == nil and ForeverUI_NameplatesDB.clickWidth == 160,
    "the bar mode is dropped, the old default width moves to 160 once")
assert(ForeverUI_NameplatesDB.edgeFadeInner == 150 and ForeverUI_NameplatesDB.edgeFadeOuter == 175
    and ForeverUI_NameplatesDB.edgeFadeDefault150 and ForeverUI_NameplatesDB.edgeFadeDefault100 == nil
    and ForeverUI_NameplatesDB.edgeFade and ForeverUI_NameplatesDB.fadeDistance,
    "the old edge-fade default moves to 150/175 once")
assert(ForeverUI_NameplatesDB.npcTitleCache["Волк"] == nil and ForeverUI_NameplatesDB.npcTitleCache["Страж"] == nil)
assert(ForeverUI_NameplatesDB.npcTitleCache["Брам"] == "<Банкир>" and ForeverUI_NameplatesDB.nameSizeEnemy == 12)
-- The layout checks below use the native anchoring; the clickbox mode is tested on its own further down.
ForeverUI_NameplatesDB.clickFollowsPlate = false
ForeverUI_NameplatesDB.combatOnlyEngaged = false
assert(not WoWForeverNameplatesOptionsScroll)
SlashCmdList.WOWFOREVERNAMEPLATES("")
assert(openedCategory == mainOptions and WoWForeverNameplatesOptionsScroll.parent == mainOptions)
assert(not WoWForeverNameplatesOptions)
-- Forever stacking is off by default, so native stacking runs when stacking = true.
assert(not ForeverUI_NameplatesDB.stackForever and cvars.nameplateAllowOverlap == "0"
    and cvars.nameplateDistance == "41" and options.verticalSpacing.disabled)
local cfg = ForeverUI_NameplatesDB
assert(cfg.plateOffsetX == 0 and cfg.plateOffsetY == 0 and cfg.modelLowerSet and cfg.modelLower == nil
    and cfg.modelGapCache == nil, "no lift by default; the removed learning left no data")
local API = WoWForeverNameplates
assert(WoWForeverNameplatesDB == cfg and API:IsBoxEnabled("wfn-level"))
assert(not API:IsBoxEnabled("early") and cfg.boxOff.early)
assert(API:UnregisterBox("early"))
locked, cfg.maxDistance = true, 30
options.maxDistance.apply()
assert(cvars.nameplateDistance == "41")
locked = false
driver.scripts.OnEvent(driver, "PLAYER_REGEN_ENABLED")
assert(cvars.nameplateDistance == "30")
local function tick() driver.scripts.OnUpdate(driver, 0.05) end
tick()
local view, second = a.children[3], b.children[3]
assert(view:IsShown() and view.mouse == false and unrelated.children[3] == nil)
assert(a.scale == nil and a.points == nil and a.width == nil)
-- The target is drawn over the other plates (2026-12-02): its own strata, the client frame untouched.
assert(view:GetFrameStrata() == "LOW" and view.priority == "target" and a:GetFrameStrata() == "UNKNOWN")
assert(view.scale == 1.15 and view:GetEffectiveAlpha() == 1 and second:GetEffectiveAlpha() == 0.5)
assert(a.children[1].alpha == 0 and a.children[2].alpha == 1 and a.regions[10].alpha == 0)
-- The target halo, the threat glow and the dark foundation sit on a frame one level below the bar, so the bar
-- background covers them by frame level, not by texture sublevel (the client can reorder one layer on /reload).
local under = view.chrome.under
assert(under and under.parent == view.health and under:GetFrameLevel() < view.health:GetFrameLevel())
assert(view.chrome.halo.parent == under and view.chrome.fill.parent == under and view.threatGlow.parent == under)
assert(view.cast.art.under and view.cast.art.under:GetFrameLevel() < view.cast.status:GetFrameLevel())
assert(view.raid:IsShown() and view.raid:GetTexture() == "raid-marker")
assert(view.raid.width == 28 and view.raid.height == 28, "larger raid marks (2026-12-06)")
assert(a.regions[2]:GetTexture() == nil and not a.regions[2]:IsShown())
assert(a.regions[5]:GetTexture() == "cast-icon" and a.regions[10]:GetTexture() == "raid-marker")
for _, i in ipairs({7, 8, 12}) do
    assert(a.regions[i]:GetAlpha() == 0 and not a.regions[i]:IsShown())
    a.regions[i]:SetAlpha(1)
    a.regions[i]:Show()
end
a.regions[2]:SetTexture(stockBorder)
a.regions[2]:Show()
tick()
assert(a.regions[2]:GetTexture() == nil and not a.regions[2]:IsShown())
for _, i in ipairs({7, 8, 12}) do
    assert(a.regions[i]:GetAlpha() == 0 and not a.regions[i]:IsShown())
end

local function assertAnchor(region, index, point, relative, relativePoint, x, y)
    local anchor = region.points[index]
    assert(anchor and anchor[1] == point and anchor[2] == relative and anchor[3] == relativePoint
        and anchor[4] == x and anchor[5] == y, "anchor " .. tostring(anchor and anchor[1]) .. " "
        .. tostring(anchor and anchor[3]) .. " " .. tostring(anchor and anchor[4]) .. " " .. tostring(anchor and anchor[5])
        .. (anchor and anchor[2] == relative and " (same relative)" or " (other relative)"))
end
-- Centred names run 30% of the bar width (36 px of 120) past the bar, half on each side. The name sits on
-- the plate's top edge (2 px above the health bar): the box bottom 2 px under it, the letters on it (2026-11-30).
assert(cfg.nameLift == 0 and cfg.auraOffsetY == 4 and cfg.plateList and cfg.auraAboveSet, "name default moved once, auras 4 px above it")
assertAnchor(view.name, 1, "BOTTOMLEFT", view.health, "TOPLEFT", 2 - 18, 0)
assertAnchor(view.name, 2, "BOTTOMRIGHT", view.health, "TOPRIGHT", -2 + 18, 0)
-- Auras above the name, from its left edge to the right.
local auraRow = view[1].parent
assertAnchor(auraRow, 1, "BOTTOMLEFT", view.name, "TOPLEFT", 0, 4)
assertAnchor(view[2], 1, "BOTTOMLEFT", auraRow, "BOTTOMLEFT", 18, 0)
local levelBox = view.boxes["wfn-level"]
assertAnchor(levelBox.text, 1, "CENTER", levelBox, "CENTER", 0, 0)
local function assertPixel(value, pixel)
    local pixels = value / pixel
    assert(math.abs(pixels - math.floor(pixels + 0.5)) < 0.000001)
end
local function assertChromePixels(pixel, overlay)
    overlay = overlay or view
    pixel = pixel / overlay:GetEffectiveScale()
    local native = overlay.nativeHealth
    local anchor = overlay.points[1]
    local ratio = native:GetEffectiveScale() / overlay:GetEffectiveScale()
    assert(anchor[1] == "BOTTOM" and anchor[2] == native and anchor[3] == "TOP")
    assert(math.abs(anchor[4] - cfg.plateOffsetX * ratio) <= pixel / 2 + 0.000001)
    assert(math.abs(anchor[5] - cfg.plateOffsetY * ratio - (overlay.stackOffset or 0)) <= pixel / 2 + 0.000001)
    assertPixel(native.centerX * ratio + anchor[4] - overlay.width / 2, pixel)
    assertPixel(native:GetTop() * ratio + anchor[5], pixel)
    assertPixel(overlay.width, pixel)
    assertPixel(overlay.height, pixel)
end
assertChromePixels(768 / 900)
-- One screen pixel right of the bar (in the view's units at the scale the box was laid out with;
-- boxes refresh every 0.2 s).
do
    local p = levelBox.points[1]
    assert(p[1] == "LEFT" and p[2] == view and p[3] == "RIGHT" and p[4] > 0 and p[4] <= 768 / 900 and p[5] == 0)
end
options.plateOffsetX.select(-12)
options.plateOffsetY.select(21)
tick()
assert(view.points[1][4] < 0 and view.points[1][5] > 0)
assertChromePixels(768 / 900)
resolution = "1920x1080"
driver.scripts.OnEvent(driver, "DISPLAY_SIZE_CHANGED")
tick()
assertChromePixels(768 / 1080)
assert(view.health.value == 35 and view.health.color[1] == 0.82)
assert(levelBox.text.text == "23" and levelBox.text.color[1] == 23 / 25 and view.dragon:IsShown())
assert(view.name.text:match("%.%.%.$") and #view.name.text < #longName)
-- Buffs are off by default: only the two debuffs show. The checks below are written with buffs on.
assert(cfg.auraBuffs == false and view[1]:IsShown() and view[2]:IsShown() and not view[3]:IsShown(), "no buffs by default")
cfg.auraBuffs = true
ui.wfn.Changed()
driver.scripts.OnEvent(driver, "UNIT_AURA", "target")
tick()
assert(view[1].time.text == "2" and view[1].count.text == "3" and view[3].time.text == "")
assert(view[3].icon.texture == "ward" and not view[4]:IsShown() and not second[1]:IsShown())
-- The WoW: Forever radial fill is the default: elapsed 28 of 30 s shows both halves and the edge ray.
local radial = view[1].radial
assert(cfg.auraTimerAnimation == "forever" and not view[1].cooldown and radial:IsShown())
assert(radial.left:IsShown() and radial.right:IsShown() and radial.edge.uv and #radial.edge.uv == 8)
assert(radial.right.points[1][3] == "TOP" and radial.left.points[2][3] == "BOTTOM" and radial.edge.allPoints == radial)
for _, uv in ipairs({ radial.right.uv, radial.left.uv, radial.edge.uv }) do
    for i = 1, 8 do assert(uv[i] >= -0.000001 and uv[i] <= 1.000001, "sampling stays inside the texture") end
end
assert(view[1].time.frameLevel == nil or view[1].time.parent.frameLevel > radial.frameLevel)
assert(not view[3].radial, "auras without a duration get no fill")
options.auraSize.select(24)
options.auraGap.select(5)
options.auraOffsetX.select(-9)
options.auraOffsetY.select(12)
tick()
-- Four 24 px icons fit the 120 px bar; three auras stay in one row.
assert(view.auraPerRow == 4 and auraRow.width == 4 * 29 - 5 and auraRow.height == 24 and view[1].width == 24)
assertAnchor(auraRow, 1, "BOTTOMLEFT", view.name, "TOPLEFT", -9, 12)
assertAnchor(view[2], 1, "BOTTOMLEFT", auraRow, "BOTTOMLEFT", 29, 0)
assert(view[1].regions[2].allPoints == view[1] and view[1].time.font[2] == 17 and view[1].count.font[2] == 12)

local function ChooseAuraAnimation(label)
    for _, child in ipairs(WoWForeverNameplatesOptionsScroll.scrollChild.children) do
        if child.text == label or child.text == "[x] " .. label then
            child.scripts.OnClick(child)
            return
        end
    end
    error("missing aura animation " .. label)
end
ChooseAuraAnimation("Cooldown sweep")
tick()
assert(not radial:IsShown())
local sweep = view[1].cooldown
assert(cfg.auraTimerAnimation == "sweep" and sweep:IsShown() and sweep.start == 72 and sweep.length == 30)
assert(sweep.frameLevel < view[1].time.parent.frameLevel and not view[3].cooldown)
ChooseAuraAnimation("Expiry pulse")
now = 100.5
tick()
assert(not sweep:IsShown() and view[1].time:GetAlpha() == 0.5 and view[2].time:GetAlpha() == 1)
ChooseAuraAnimation("Sweep and pulse")
tick()
assert(view[1].cooldown == sweep and sweep:IsShown() and view[1].time:GetAlpha() == 0.5)
ChooseAuraAnimation("No animation")
tick()
assert(not sweep:IsShown() and view[1].time:GetAlpha() == 1 and not radial:IsShown())
now = 100

-- Timer font settings.
cfg.auraTimerSize, cfg.auraTimerOutline, cfg.auraTimerFont, cfg.auraTimerColour = 13, "thick", "Test Font", { 1, 0.5, 0 }
ui.wfn.Changed()
tick()
assert(view[1].time.font[1] == "test-font.ttf" and view[1].time.font[2] == 13 and view[1].time.font[3] == "THICKOUTLINE")
assert(view[1].time.color[2] == 0.5 and view[1].count.font[3] == "THICKOUTLINE")
cfg.auraTimerSize, cfg.auraTimerOutline, cfg.auraTimerFont, cfg.auraTimerColour = 0, "thin", "", { 1, 1, 1 }
ui.wfn.Changed()

-- The timer text can be switched off; the next tick restores it.
cfg.auraTimerText = false
ui.wfn.Changed()
tick()
assert(view[1].time.text == "" and view[2].time.text == "")
cfg.auraTimerText = true
ui.wfn.Changed()
tick()
assert(view[1].time.text == "2")

-- Aura filters: poison is mine, curse has no visible caster, ward is a buff.
local function shownAuras()
    driver.scripts.OnEvent(driver, "UNIT_AURA", "target")
    tick()
    local list = {}
    for i = 1, 4 do if view[i]:IsShown() then list[#list + 1] = view[i].icon.texture end end
    return table.concat(list, ",")
end
assert(shownAuras() == "poison,curse,ward")
cfg.auraOthers = false
assert(shownAuras() == "poison,ward", "only my debuffs")
cfg.auraOthers, cfg.auraMine = true, false
assert(shownAuras() == "curse,ward", "only other debuffs")
cfg.auraOthersClass = true
local knows = GetSpellInfo
GetSpellInfo = function() return nil end
assert(shownAuras() == "ward", "other casters outside my class are hidden")
GetSpellInfo = knows
assert(shownAuras() == "curse,ward", "a debuff I can cast counts as my class")
cfg.auraMine, cfg.auraOthersClass, cfg.auraBuffs = true, false, false
assert(shownAuras() == "poison,curse", "buffs hidden")
cfg.auraDebuffs, cfg.auraBuffs = false, true
assert(shownAuras() == "ward", "debuffs hidden")
cfg.auraBuffs = false
assert(shownAuras() == "", "everything hidden")
cfg.auraDebuffs, cfg.auraBuffs = true, true
assert(shownAuras() == "poison,curse,ward")

-- Number of auras: debuffs first, buffs take the places left; slots are made on demand up to 12.
local function allAuras()
    driver.scripts.OnEvent(driver, "UNIT_AURA", "target")
    tick()
    local list, i = {}, 1
    while view[i] do
        if view[i]:IsShown() then list[#list + 1] = view[i].icon.texture end
        i = i + 1
    end
    return table.concat(list, ","), i - 1
end
assert(cfg.auraCount == 16 and options.auraCount, "sixteen auras by default")
options.auraCount.select(8)
local debuffs = units.target.debuffs
for _, name in ipairs({ "fire", "frost", "shadow", "nature", "arcane", "holy" }) do debuffs[#debuffs + 1] = { name, 1, 140, "player" } end
local shown, slots = allAuras()
assert(shown == "poison,curse,fire,frost,shadow,nature,arcane,holy" and slots == 16, "eight auras shown, the buff pushed out")
-- Too many for one row: the first row climbs up, the later icons take the bottom row above the name.
assert(auraRow.width == 4 * 29 - 5 and auraRow.height == 2 * 29 - 5, "two rows of four")
assertAnchor(view[1], 1, "BOTTOMLEFT", auraRow, "BOTTOMLEFT", 0, 29)
assertAnchor(view[4], 1, "BOTTOMLEFT", auraRow, "BOTTOMLEFT", 3 * 29, 29)
assertAnchor(view[5], 1, "BOTTOMLEFT", auraRow, "BOTTOMLEFT", 0, 0)
assertAnchor(view[8], 1, "BOTTOMLEFT", auraRow, "BOTTOMLEFT", 3 * 29, 0)
assert(view.auraAbove == cfg.auraOffsetY + 2 * 29 - 5, "the block's reach above the name, for the plate list")
options.auraCount.select(2)
shown, slots = allAuras()
assert(shown == "poison,curse" and auraRow.width == 2 * 29 - 5 and auraRow.height == 24, "fewer slots shrink the row")
assertAnchor(view[1], 1, "BOTTOMLEFT", auraRow, "BOTTOMLEFT", 0, 0)
options.auraCount.select(16)
shown, slots = allAuras()
assert(shown == "poison,curse,fire,frost,shadow,nature,arcane,holy,ward" and slots == 16)
options.auraCount.select(12)
shown, slots = allAuras()
assert(shown == "poison,curse,fire,frost,shadow,nature,arcane,holy,ward" and slots == 16)
assert(auraRow.width == 4 * 29 - 5 and auraRow.height == 3 * 29 - 5, "three rows")
assertAnchor(view[1], 1, "BOTTOMLEFT", auraRow, "BOTTOMLEFT", 0, 58)
assertAnchor(view[9], 1, "BOTTOMLEFT", auraRow, "BOTTOMLEFT", 0, 0)
assert(view[12].width == 24 and view[12].time.font[2] == 17, "new slots get the current layout")
-- An aura gone: the block drops back to two rows.
debuffs[#debuffs] = nil
shown = allAuras()
assert(shown == "poison,curse,fire,frost,shadow,nature,arcane,ward" and auraRow.height == 2 * 29 - 5)
assertAnchor(view[1], 1, "BOTTOMLEFT", auraRow, "BOTTOMLEFT", 0, 29)
-- Smaller icons fit more per row: six 16 px icons with a 2 px gap in 120 px.
options.auraSize.select(16)
options.auraGap.select(2)
tick()
assert(view.auraPerRow == 6 and auraRow.width == 6 * 18 - 2 and auraRow.height == 2 * 18 - 2)
assertAnchor(view[6], 1, "BOTTOMLEFT", auraRow, "BOTTOMLEFT", 5 * 18, 18)
assertAnchor(view[7], 1, "BOTTOMLEFT", auraRow, "BOTTOMLEFT", 0, 0)
options.auraSize.select(24)
options.auraGap.select(5)
-- Lowering the count with no new aura event still hides the extra icons at once.
options.auraCount.select(3)
tick()
assert(view[3]:IsShown() and not view[4]:IsShown() and not view[9]:IsShown())
assert(auraRow.height == 24, "one row again")
assertAnchor(view[1], 1, "BOTTOMLEFT", auraRow, "BOTTOMLEFT", 0, 0)
cfg.auraCount = 99
ui.wfn.NormalizeStyle()
assert(cfg.auraCount == 16)
cfg.auraCount = "x"
ui.wfn.NormalizeStyle()
assert(cfg.auraCount == 16)
for i = #debuffs, 3, -1 do debuffs[i] = nil end
ui.wfn.Changed()
assert(allAuras() == "poison,curse,ward")

-- Friendly players: class colours and the name-only mode.
local target = units.target
target.player, target.friendly, target.class = true, true, "MAGE"
tick()
assert(cfg.friendlyNameOnly == true, "allied players show the name only by default")
assert(not view.health:IsShown() and view.name:IsShown() and view.name.color[1] == 0.41, "name only in class colour")
-- The name sits on the hidden bar, inside the click area, centred on it.
local namePoints = view.name.points
assert(#namePoints == 2 and namePoints[1][1] == "LEFT" and namePoints[1][2] == view and namePoints[1][3] == "LEFT"
    and namePoints[1][5] == 0 and namePoints[2][1] == "RIGHT" and namePoints[2][3] == "RIGHT", "name on the bar spot")
cfg.classColourFriend = false
tick()
assert(view.name.color[1] == 1, "plain name without class colours")
cfg.friendlyNameOnly, cfg.classColourFriend = false, true
tick()
assert(view.health:IsShown() and view.health.color[1] == 0.41, "friendly class colour on the bar when switched off")
namePoints = view.name.points
assert(namePoints[1][1] == "BOTTOMLEFT" and namePoints[1][2] == view.health and namePoints[1][3] == "TOPLEFT",
    "with the bar the name goes back onto its top edge")
cfg.friendlyNameOnly = true
target.player, target.friendly, target.class = nil, nil, nil
tick()
assert(view.health:IsShown() and view.health.color[1] == 0.82, "enemy NPC keeps the native colour")

local base, glow = view.chrome.rim, view.threatGlow
local steelTint = base.vertex
assert(base.layer == "BORDER" and base:GetTexture():match("PlateFrame$") and steelTint[2] == 0.84)
assert(view.chrome.outline:GetTexture():match("PlateMask$") and view.chrome.outline.vertex[1] == 0)
assert(view.chrome.halo:IsShown() and view.chrome.halo:GetTexture():match("PlateGlow$"))
assert(levelBox.art.rim:GetTexture():match("PlateBoxes30300$") and levelBox.art.rim.uv[1] == 2 / 256)
assert(view.health.regions[1].solid[1] == 0.08)
assert(glow.layer == "BACKGROUND" and glow.blend == "ADD" and not glow:IsShown() and a.regions[1].alpha == 0)
assert(a.regions[1]:GetTexture() == nil)
assert(glow.sublevel < view.chrome.fill.sublevel and glow.parent.frameLevel < base.parent.frameLevel)
local function assertThreatAnchor(overlay)
    local threat, rim = overlay.threatGlow, overlay.chrome.rim
    local point = threat.points[1]
    assert(point[1] == "CENTER" and point[2] == rim and point[3] == "CENTER")
    assert(threat.width == overlay.chrome.halo.width and threat.height == overlay.chrome.halo.height)
end
assertThreatAnchor(view)

inCombat = true
a.regions[1]:SetVertexColor(1, 1, 0.47)
a.regions[1]:Show()
units.target.threat = 0
tick()
assert(not glow:IsShown())
for status = 1, 3 do
    units.target.threat = status
    tick()
    assert(glow:IsShown() and glow.vertex[2] == (status == 1 and 0.8 or 0.1))
    assert(base.vertex == steelTint)
    -- Threat colour: orange at yellow threat, magenta once the mob is on me.
    assert(view.health.color[1] == 1 and view.health.color[2] == (status == 1 and 0.5 or 0.15), "threat bar colour")
end
cfg.threatColour = false
tick()
assert(view.health.color[1] == 0.82, "threat colour off keeps the native colour")
cfg.threatColour = true
units.target.threat = 0
tick()
assert(not glow:IsShown())
assert(view.health.color[1] == 0.82, "no threat brings the native colour back")
units.target.threat = 3
tick()

local native = b.regions[1]
b.depth = 75
b:SetAlpha(0.95)
native:Show()
native:SetAlpha(1)
native:SetVertexColor(1, 1, 0.47)
assert(native:GetTexture() == nil)
tick()
assert(native:IsShown() and native:GetAlpha() == 0)
assert(second.threatGlow:IsShown() and second.threatGlow.vertex[2] == 0.8)
assert(second.scale > 0.8 and second.scale < 1)
for _ = 1, 25 do tick() end
-- The second plate is behind the first one in the column, so its distance fade is also scaled by stackBehindAlpha.
local behind = second.stackBehind and cfg.stackBehindAlpha or 1
assert(math.abs(second.scale - 0.8) < 0.0001 and math.abs(second:GetEffectiveAlpha() - 0.65 * behind) < 0.0001)
assertChromePixels(768 / 1080, second)
assertThreatAnchor(second)
native:SetVertexColor(1, 0.6, 0)
tick()
assert(second.threatGlow:IsShown() and second.threatGlow.vertex[2] == 0.1)
local beforeBlink = now
native:Hide()
now = beforeBlink + 0.05
tick()
assert(second.threatGlow:IsShown())
native:Show()
tick()
native:SetVertexColor(1, 1, 1)
tick()
assert(second.threatGlow:IsShown())
now = beforeBlink + 0.25
tick()
assert(not second.threatGlow:IsShown())
now = beforeBlink
inCombat = false
tick()
assert(not glow:IsShown() and base.vertex == steelTint)
a.regions[1]:Hide()

now = 102
a.children[1]:SetMinMaxValues(0, 80)
a.children[1]:SetValue(14)
a.children[1]:SetStatusBarColor(0.25, 0.75, 0.9)
units.player.level = 26
tick()
assert(view[1].icon.texture == "curse" and view[1].time.text == "28" and view[2].icon.texture == "ward")
assert(view.health.high == 80 and view.health.value == 14 and view.health.color[3] == 0.9)
assert(levelBox.text.color[1] == 23 / 26)
units.target.debuffs[2][2] = 2
driver.scripts.OnEvent(driver, "UNIT_AURA", "target")
tick()
assert(view[1].count.text == "2")

ChooseAuraAnimation("Sweep and pulse")
tick()
assert(view[1].cooldown:IsShown())
b:SetAlpha(1)
tick()
assert(not view[1]:IsShown() and not second[1]:IsShown())
assert(not view[1].cooldown:IsShown() and view[1].cooldown.length == 0 and view[1].time:GetAlpha() == 1)
ChooseAuraAnimation("No animation")
-- Both native plates are opaque now, so neither counts as the target and both are drawn at the bottom.
assert(view.strata == "BACKGROUND" and second.strata == "BACKGROUND", "no plate raised without target or hover")
units.mouseover = { guid = "B", name = longName, level = 23, kind = "rare", buffs = { { "other", 1, 0 } } }
b.regions[6]:Show()
tick()
assert(second[1].icon.texture == "other" and second[1]:IsShown() and second.dragon:IsShown())
-- The hovered plate is drawn over the others.
assert(view.strata == "BACKGROUND" and second.strata == "LOW", "hovered plate raised: " .. tostring(second.strata))
units.mouseover.buffs[1][2] = 4
now = now + 0.25
tick()
assert(second[1].count.text == "4")

local allocated = created
inCombat = true
native:SetVertexColor(1, 0, 0)
tick()
assert(second.threatGlow:IsShown())
b:Hide()
assert(not second:IsShown() and not second[1]:IsShown() and not second.threatGlow:IsShown())
native:Hide()
b.regions[6]:Hide()
b.regions[7]:SetText("Recycled")
b.regions[7]:SetAlpha(1)
b.regions[7]:Show()
b.regions[9]:Show()
units.target, units.mouseover = nil, nil
b:Show()
assert(not b.regions[7]:IsShown() and b.regions[7]:GetAlpha() == 0)
tick()
assert(second.name.text == "Recycled" and second.boxes["wfn-level"].text.text == "??" and second.dragon:IsShown())
assert(b.children[3] == second and created == allocated and not second[1]:IsShown() and not second.threatGlow:IsShown())

local neutral, friend, pet, totem = plate("Neutral beast"), plate("Friendly NPC"), plate("Wolf"), plate("Searing Totem")
neutral.children[1]:SetStatusBarColor(1, 1, 0)
friend.children[1]:SetStatusBarColor(0, 1, 0)
for _, frame in ipairs({neutral, friend, pet, totem}) do frame.children[1]:SetValue(100) end
function NozdorActionNative(command, frame)
    assert(command == "plateguid")
    if frame == pet then return "0xF140000001000001" end
    return ""
end
instance = "party"
tick()
local neutralView, petView, totemView = neutral.children[3], pet.children[3], totem.children[3]
assert(neutralView:IsShown() and neutralView.name:IsShown() and not neutralView.health:IsShown())
assert(neutral.regions[10]:GetAlpha() == 0)
assert(not friend.children[3]:IsShown() and not petView:IsShown())
assert(pet.regions[5]:GetAlpha() == 0)
assert(totemView:IsShown() and not totemView.health:IsShown())
neutral.children[1]:SetValue(99)
cfg.hideTotems = true
units.target = { guid = "0xF140000001000001", name = "Wolf", level = 20, controlled = true }
tick()
assert(neutralView.health:IsShown() and not totemView:IsShown())
assert(neutral.regions[10]:GetAlpha() == 0 and neutralView.raid:IsShown())
assert(petView:IsShown() and petView.health:IsShown() and petView.priority == "target")
assert(pet.regions[5]:GetAlpha() == 1)
units.target = nil
neutral.children[1]:SetValue(100)
cfg.hideFullHealthOutOfCombat = true
tick()
assert(not neutralView:IsShown() and not petView:IsShown())
neutral.children[2]:Show()
tick()
assert(neutralView:IsShown() and neutralView.health:IsShown() and neutralView.cast:IsShown())

local requestedBox = { icon = "test-icon", start = now, length = 30 }
assert(not API:RegisterBox("invalid", {}))
assert(API:RegisterBox("test-box", {
    owner = "Test", side = "above", places = { dungeon = true, arena = false },
    update = function(box, _, plateFrame)
        assert(box.cooldown and API:GetPlateInfo(plateFrame))
        return requestedBox
    end,
}))
local offered, active = API:BoxPlaces("test-box")
assert(#offered == 2 and active.dungeon and active.arena == false and active.world == nil)
assert(not API:SetBoxPlace("test-box", "world", true))
assert(API:SetBoxOffset("test-box", 4, -2))
local dx, dy = API:BoxOffset("test-box")
assert(dx == 4 and dy == -2)
tick()
local box = neutralView.boxes["test-box"]
assert(box:IsShown() and not box.mouse and box.icon:GetTexture() == "test-icon" and box.cooldown.length == 30)
assert(API:SetBoxPlace("test-box", "dungeon", false))
tick()
assert(not box:IsShown())

SlashCmdList.WOWFOREVERNAMEPLATES("")
assert(openedCategory == mainOptions and mainOptions:IsShown())
SlashCmdList.WOWFOREVERNAMEPLATES("preview enemy")
tick()
assert(API:IsPreviewing() and API:GetPlateInfo(neutral).previewing and box:IsShown() and box.mouse)
box.scripts.OnDragStart(box)
cursorX, cursorY = 3 * box:GetEffectiveScale(), -box:GetEffectiveScale()
box.scripts.OnUpdate(box)
dx, dy = API:BoxOffset("test-box")
assert(dx == 7 and dy == -3)
box.scripts.OnDragStop(box)
API:ResetBoxOffsets()
assert(API:BoxOffset("test-box") == 0)
SlashCmdList.WOWFOREVERNAMEPLATES("preview enemy")
assert(not box.mouse)
tick()
assert(not API:IsPreviewing() and not box:IsShown())
assert(API:SetBoxEnabled("test-box", false) and not API:IsBoxEnabled("test-box"))
assert(API:UnregisterBox("test-box") and not API:UnregisterBox("test-box"))

units.target = { guid = "A", name = longName, level = 23, cast = {
    name = "Test spell", icon = "spell-icon", start = 101000, finish = 104000, shield = true,
} }
cfg.namePlace = "undercast"
local search = WoWForeverNameplatesMediaSearch
local browser = search.parent
local function FindRow(label)
    for _, child in ipairs(browser.children) do
        if child.entry and child.entry.label == label and child:IsShown() then return child end
    end
end
local function ClickMediaButton(label)
    for _, child in ipairs(browser.children) do
        if child.text == label or child.text == "[x] " .. label then
            child.scripts.OnClick(child)
            return
        end
    end
    error("missing media control " .. label)
end
local function ChooseRow(label)
    local row = assert(FindRow(label), label)
    row.scripts.OnClick(row)
    return row
end
search:SetText("ТЕСТОВАЯ")
assert(not FindRow("Test Font") and FindRow("Тестовая гарнитура").sample.font[1] == "cyrillic-font.ttf")
search:SetText("")
ClickMediaButton(">")
assert(FindRow("Example font 6").sample.font[1] == "example-font-6.ttf" and not FindRow("Test Font"))
ClickMediaButton("<")
local chosenFont = ChooseRow("Test Font")
assert(chosenFont.sample.font[1] == "test-font.ttf" and chosenFont.background.solid[1] == 0.17)
ClickMediaButton("Cast font")
ChooseRow("Test Font")
ClickMediaButton("Health texture")
assert(ChooseRow("Test Stripes").swatch:GetTexture() == "test-stripes.tga")
ui.wfn.Changed()
tick()
assert(view.cast:IsShown() and view.cast.BorderShield:IsShown() and view.cast.text.text == "Test spell")
assert(view.cast.status:GetTexture():match("CastBar%-Fill$") and view.cast.status.high == 3)
assert(view.cast.iconArt.rim.uv[1] == 134 / 256 and view.cast.status.color[1] == cfg.castColourShut[1])
assert(view.name.points[1][1] == "TOPLEFT")
assert(view.name.font[1] == "test-font.ttf" and view.cast.text.font[1] == "test-font.ttf")
assert(view.health:GetTexture() == "test-stripes.tga" and view.health.color[3] == 0.9)
ClickMediaButton("Cast texture")
assert(ChooseRow("Test Gloss").swatch:GetTexture() == "test-gloss.tga")
tick()
assert(view.cast.status:GetTexture() == "test-gloss.tga" and view.cast.status.color[1] == cfg.castColourShut[1])
units.target.cast.shield = false
tick()
assert(not view.cast.BorderShield:IsShown() and view.cast.status.color[1] == cfg.castColourOpen[1])
spellCooldown = 5
tick()
assert(view.cast.status.color[1] == cfg.castColourBusy[1])
cfg.cast = false
a.children[2]:Show()
tick()
assert(not view.cast:IsShown() and a.children[2]:GetAlpha() == 1)

-- The /wfn debug commands are gone (2026-12-03): only preview and the options are left.
SlashCmdList.WOWFOREVERNAMEPLATES("perf")
assert(ui.wfn.profile == nil and ui.wfn.RecordPerf == nil and ui.wfn.edge == nil and ui.wfn.DebugElite == nil
    and ui.wfn.DebugClasses == nil and ui.wfn.PrintGroupRoster == nil and ui.wfn.tabs.Report == nil
    and ui.wfn.topEdge.Report == nil, "no /wfn debug left")

-- Two plates at the same spot form a column: the first stays, the second rises by one plate footprint.
cfg.stackForever = true
options.stacking.apply()
for _ = 1, 40 do tick() end
assert(cfg.stackForever and (view.stackOffset or 0) == 0, "lowest plate stays " .. tostring(view.stackOffset))
local lift = second.stackOffset
-- The second unit is the farthest (depth 75), so it rises above every nearer plate of the column.
assert(lift and lift > 0 and second.stackY >= view.stackY + view.stackHeight - 0.001, "second plate stacked")
assert(math.abs(second.points[1][5] - (cfg.plateOffsetY * second.nativeHealth:GetEffectiveScale()
    / second:GetEffectiveScale() + lift)) <= 1, "stack offset reaches the anchor")
cfg.stackForever = false
cfg.stacking = true
options.stacking.apply()
tick()
assert(second.stackOffset == nil and cvars.nameplateAllowOverlap == "0", "native stacking takes over without our offsets")
cfg.stackForever = true
options.stacking.apply()
assert(cvars.nameplateAllowOverlap == "1")

-- Nearest first: when the second unit is nearer it keeps its spot, the first one is lifted and drawn fainter.
local depthB = b.depth
b.depth = 5
for _ = 1, 40 do tick() end
assert((second.stackOffset or 0) == 0 and (view.stackOffset or 0) > 0, "nearest plate stays, the one behind rises")
assert(view.stackBehind and not second.stackBehind, "only the lifted plate is marked as behind")
assert(cfg.stackNearestFirst == true and cfg.stackBehindAlpha == 0.7, "stack defaults")
-- Hovering the plate behind (client highlight and the mouseover unit) raises it and drops the behind fade.
assert(view.strata == "LOW" and view.priority == "target", "the target is drawn over the other plates")
local savedTarget = units.target
units.target = nil
for _ = 1, 40 do tick() end
assert(view.strata == "BACKGROUND" and view.stackBehind)
local fadedAlpha, plainScale = view.drawAlpha, view.drawScale
assert(fadedAlpha < 0.9 and not view.chrome.halo:IsShown(), "faded behind, no halo before the hover")
assert(cfg.hoverGlow and cfg.hoverGlowStrength == 0.45 and cfg.hoverAlpha == 1 and cfg.hoverScale == 1.08, "hover defaults")
-- The client sets the mouseover unit for the plate under the cursor; the plate is the old target "A".
-- A global, not a local: the main chunk of the test is at the 200-local limit of Lua 5.1.
hoverCase = { mouse = { guid = "A", name = longName, level = 23, buffs = {} } }
units.mouseover = hoverCase.mouse
a.regions[6]:Show()
for _ = 1, 40 do tick() end
assert(view.strata == "LOW" and second.strata == "BACKGROUND", "the highlighted plate is raised")
-- Hovered: full opacity whatever the fades, a soft white halo, and enlarged in a plate list too (2026-12-02): its
-- slot is measured at that size, so the neighbours make room.
assert(math.abs(view.drawAlpha - cfg.hoverAlpha) < 0.001, "hovered plate drawn at the hover opacity")
assert(view.inList and second.inList, "the two plates form a list")
assert(math.abs(view.drawScale - plainScale * cfg.hoverScale) < 0.001, "enlarged in the list")
assert(math.abs(view.listScale - view.baseScale * cfg.hoverScale) < 0.001 and second.listScale == second.baseScale,
    "the hovered slot is measured enlarged")
local halo = view.chrome.halo
assert(halo:IsShown() and halo.vertex[1] == 1 and halo.vertex[3] == 1 and halo.vertex[4] == cfg.hoverGlowStrength, "hover halo")
assert(not second.chrome.halo:IsShown(), "only the hovered plate glows")
cfg.hoverAlpha, cfg.hoverScale, cfg.hoverGlow = 0.5, 1, false
ui.wfn.Changed()
for _ = 1, 40 do tick() end
assert(math.abs(view.drawAlpha - 0.5) < 0.001 and math.abs(view.drawScale - plainScale) < 0.001 and not halo:IsShown(),
    "hover opacity, size and halo follow the settings")
cfg.hoverAlpha, cfg.hoverScale, cfg.hoverGlow = 1, 1.08, true
ui.wfn.Changed()
a.regions[6]:Hide()
units.mouseover = nil
for _ = 1, 40 do tick() end
assert(view.strata == "BACKGROUND" and math.abs(view.drawAlpha - fadedAlpha) < 0.001, "back down after the cursor leaves")
assert(math.abs(view.drawScale - plainScale) < 0.001 and not halo:IsShown(), "size and halo back after the cursor leaves")

-- Stuck hover (2026-12-02, the user's report: after a /reload or a new zone a name stays lit as if hovered). The client
-- leaves its highlight on a plate that was under the cursor when it was hidden (loading screen, unit out of range)
-- and shows it again on the reused frame. Without a mouseover unit of that name the highlight is stale.
a.regions[6]:Show()
for _ = 1, 40 do tick() end
assert(view.strata == "BACKGROUND" and not halo:IsShown(),
    "a client highlight without a mouseover unit lights nothing")
assert(math.abs(view.drawAlpha - fadedAlpha) < 0.001 and math.abs(view.drawScale - plainScale) < 0.001, "no hover size or opacity")
units.mouseover = { guid = "X", name = "Другой", level = 23, buffs = {} }
for _ = 1, 40 do tick() end
assert(view.strata == "BACKGROUND" and not halo:IsShown(), "nor with the mouseover on a unit of another name")
-- After a loading screen (PLAYER_ENTERING_WORLD) nothing lights until the cursor moves: a mouseover left from before
-- the loading screen, or a unit under a cursor nobody touched, is no hover.
units.mouseover = hoverCase.mouse
driver.scripts.OnEvent(driver, "PLAYER_ENTERING_WORLD")
for _ = 1, 40 do tick() end
assert(view.strata == "BACKGROUND" and not halo:IsShown(), "after a loading screen nothing lights before the cursor moves")
cursorX = cursorX + 5
for _ = 1, 40 do tick() end
assert(view.strata == "LOW" and halo:IsShown(), "the cursor moved: the hover is back")
cursorX = cursorX - 5
a.regions[6]:Hide()
units.mouseover = nil
for _ = 1, 40 do tick() end
assert(view.strata == "BACKGROUND" and not halo:IsShown())

-- The cursor on a unit's model in the world: no plate highlight, the plate is found from the mouseover unit.
local health = a.children[1]
local bName, bHealth = b.regions[7]:GetText(), b.children[1]
units.mouseover = { guid = "W", name = longName, level = 23, icon = 8, buffs = {},
    health = health.value - health.low, healthMax = health.high - health.low }
mouseFocus = UIParent
for _ = 1, 5 do tick() end
assert(view.strata == "BACKGROUND", "a mouseover from a unit frame lights no plate")
mouseFocus = WorldFrame
-- The plate was the target "A" and still knows it: it is not the plate of another unit "W" (2026-12-02).
assert(view.identityGUID == "A")
for _ = 1, 5 do tick() end
assert(view.strata == "BACKGROUND", "a plate known as another unit is not guessed for the model")
view.identityGUID = nil
for _ = 1, 40 do tick() end
assert(view.strata == "LOW" and view.chrome.halo:IsShown() and math.abs(view.drawAlpha - 1) < 0.001, "model hover lights its plate")
assert(second.strata == "BACKGROUND", "other plates stay down")
assert(view.identityGUID == nil, "a guessed plate does not take the unit's GUID")
-- Two plates with the same name: health, level and raid icon tell them apart, then the cursor.
b.regions[7]:SetText(longName)
local bValue, bLow, bHigh = bHealth.value, bHealth.low, bHealth.high
bHealth:SetMinMaxValues(health.low, health.high)
bHealth:SetValue(health.value)
bHealth.centerX = 700
cursorX = 510
for _ = 1, 40 do tick() end
assert(view.strata == "LOW" and second.strata == "BACKGROUND", "nearest to the cursor wins between twins")
cursorX = 600
for _ = 1, 5 do tick() end
assert(view.strata == "BACKGROUND" and second.strata == "BACKGROUND", "no clear winner: nothing lights up")
-- A plate that already holds the unit's GUID (from a target or a plate highlight) is no guess.
view.identityGUID = "W"
for _ = 1, 40 do tick() end
assert(view.strata == "LOW" and second.strata == "BACKGROUND" and view.identityGUID == "W", "known GUID wins between twins")
view.identityGUID = nil
for _ = 1, 40 do tick() end
assert(view.strata == "BACKGROUND", "no clear winner again")
bHealth:SetValue(health.value + 10)
for _ = 1, 40 do tick() end
assert(view.strata == "LOW" and second.strata == "BACKGROUND", "health tells twins apart")
bHealth:SetValue(health.value)
b.regions[10]:Hide()
for _ = 1, 40 do tick() end
assert(view.strata == "LOW", "raid icon tells twins apart")
b.regions[10]:Show()
units.mouseover.level = 24
for _ = 1, 5 do tick() end
assert(view.strata == "BACKGROUND", "level mismatch: no plate")
b.regions[7]:SetText(bName)
bHealth:SetMinMaxValues(bLow, bHigh)
bHealth:SetValue(bValue)
bHealth.centerX, cursorX = 503.25, 0
units.mouseover, mouseFocus = nil, nil
for _ = 1, 40 do tick() end
assert(view.strata == "BACKGROUND" and not view.chrome.halo:IsShown(), "back down when the cursor leaves the model")
units.target = savedTarget
cfg.stackNearestFirst = false
for _ = 1, 40 do tick() end
assert((view.stackOffset or 0) == 0 and (second.stackOffset or 0) > 0, "screen order when nearest-first is off")
cfg.stackNearestFirst = true
b.depth = depthB
for _ = 1, 40 do tick() end

-- Clickbox mode (after RefinedBlizzPlates): the native frame is resized to the drawn plate, the drawn
-- plate sits on its bottom, and offsets lift the real frame through clamp insets.
local plateWidth0, plateHeight0 = a:GetWidth(), a:GetHeight()
WorldFrame.rect = { 0, 1600, 900, 0 }
a.points = { { "BOTTOM", WorldFrame, "BOTTOMLEFT", 505, 300 } }
cfg.clickFollowsPlate = true
assert(cfg.clickExtendDown == 40 and cfg.clickExtendDefault40 and cfg.clickExtendDefault60 == nil and cfg.clickExtendDefault30 == nil,
    "a profile on the 0 forced since 2026-11-29 moves to the new default 40 once")
-- Without the area below the bar (tested on its own further down).
cfg.clickExtendDown = 0
ui.wfn.Changed()
tick(); tick()
-- The click area is always the set width x height ("click area = health bar" removed 2026-12-02), 160 x 20.
assert(cfg.clickMatchBar == nil and cfg.clickWidth == 160 and cfg.clickHeight == 20 and cfg.clickWidthDefault160,
    "click area defaults")
-- The click area: the set size, never narrower than the bar with its side boxes, grown up to the top of the name
-- and out to its ends (2026-12-02), at the plate's scale.
local function barSize(v)
    local nameWidth, nameTop = ui.wfn.NameReach(v)
    local boxLeft, boxRight = ui.wfn.BoxReach(v)
    return math.max(cfg.clickWidth, v.chromeWidth + boxLeft + boxRight, nameWidth) * v.drawScale,
        math.max(cfg.clickHeight, nameTop) * v.drawScale
end
local clickWidth, clickHeight = barSize(view)
assert(math.abs(a.width - clickWidth) <= 0.5 and math.abs(a.height - clickHeight) <= 0.5, "plate frame sized to the set area")
assert(view.drawScale ~= 1 and math.abs(a.height - clickHeight) <= 0.5, "follows the plate scale: " .. tostring(view.drawScale))
clickWidth, clickHeight = a.width, a.height
assert(not view.clickZone, "no outline unless asked")
assert(view.points[1][1] == "BOTTOM" and view.points[1][2] == a and view.points[1][3] == "BOTTOM", "drawn plate on the frame")
assert(a.clamped == true and a.clampInsets, "frame clamped")
local insets = a.clampInsets
local left = 505 - clickWidth / 2
local lift = cfg.plateOffsetY + (view.stackRaise or 0)
assert(insets[2] == 1600 - (left + clickWidth + cfg.plateOffsetX), "negative X offset pushes from the right")
assert(insets[4] == -(300 + lift), "Y offset lifts the frame from the bottom")
assert(insets[1] == 10000 and insets[3] == -10000)
-- The column lifts the real frame of the second plate, not just its picture.
b.points = { { "BOTTOM", WorldFrame, "BOTTOMLEFT", 505, 300 } }
for _ = 1, 40 do tick() end
assert(second.stackRaise and second.stackRaise > 0 and second.stackOffset == nil)
assert(math.abs(b.clampInsets[4] + 300 + cfg.plateOffsetY + second.stackRaise / b:GetEffectiveScale()) < 0.001)
local secondWidth, secondHeight = barSize(second)
assert(math.abs(b.width - secondWidth) <= 0.5 and math.abs(b.height - secondHeight) <= 0.5, "each plate fits its own bar")
-- In combat the frames are protected: nothing is resized until combat ends; the outline still follows.
clickWidth, clickHeight = a.width, a.height
locked = true
cfg.clickWidth, cfg.clickHeight, cfg.clickShowZone = 80, 16, true
ui.wfn.Changed()
tick()
assert(a.width == clickWidth and a.height == clickHeight, "no resize in combat")
assert(view.clickZone and view.clickZone:IsShown() and view.clickZone.allPoints == a, "outline on the plate frame")
assert(view.clickZone.parent == a and not view.clickZone.mouse and a.children[3] == view, "outline takes no clicks")
locked = false
driver.scripts.OnEvent(driver, "PLAYER_REGEN_ENABLED")
do
    local nameWidth, nameTop = ui.wfn.NameReach(view)
    local scale = view.drawScale or 1
    assert(math.abs(a.width - math.max(80, nameWidth) * scale) <= 0.01 and math.abs(a.height - math.max(16, nameTop) * scale) <= 0.01,
        "resized after combat: " .. a.width .. " x " .. a.height)
end
cfg.clickShowZone = false
ui.wfn.Changed()
tick()
assert(not view.clickZone:IsShown(), "outline hidden again")
cfg.clickWidth, cfg.clickHeight = 160, 20
ui.wfn.Changed()
tick()
assert(math.abs(a.width - barSize(view)) <= 0.5, "back to the default size")

-- The area below the bar: the frame grows down toward the model, the bar stays where it was.
local function viewLift()
    local ratio = a:GetEffectiveScale() / view:GetEffectiveScale()
    return view.points[1][5] / ratio
end
local function insetLift(plate, height, bottom)
    local i = plate.clampInsets
    if i[4] ~= 10000 then return -i[4] - bottom end
    if i[3] ~= -10000 then return 900 - i[3] - bottom - height end
    return 0
end
local barWidth, barHeight = barSize(view)
local baseBefore = view.stackBase
local liftBefore = insetLift(a, a.height, 300)
cfg.clickExtendDown = 20
ui.wfn.Changed()
tick()
-- The area below scales with the plate; the target is enlarged in the list too (2026-12-02).
assert(view.inList and view.drawScale == cfg.targetScale, "the target keeps its size in the list")
assert(math.abs(a.width - barWidth) <= 0.5 and math.abs(a.height - (barHeight + 20 * view.drawScale)) <= 0.5, "frame 20 taller")
listK = view.drawScale   -- global: the main chunk is at the 200-local limit
assert(math.abs(viewLift() - 20 * listK) < 0.6, "drawn plate 20 above the frame bottom: " .. viewLift())
assert(math.abs(insetLift(a, a.height, 300) - (liftBefore - 20 * listK)) < 0.001, "frame pushed 20 down, bar in place")
assert(view.stackBase == baseBefore, "the column measures the bar, not the taller frame")
-- The plate list (like stacked tabs, 2026-11-29): a slot is the bar plus the name standing on its top
-- edge, never less than the click frame, so plates touch without covering and click areas never overlap.
cfg.clickExtendDown = 0
ui.wfn.Changed()
for _ = 1, 40 do tick() end
assert(view.inList and second.inList, "a list")
assert((view.auraAbove or 0) == 0, "no auras on the target yet")
-- The target's slot is measured at its own (enlarged) size, the others' at the distance scale (2026-12-02).
assert(view.listScale == cfg.targetScale and second.listScale == second.baseScale, "list scales")
local function listFootprint(v)
    local geom = v:GetEffectiveScale() / v.drawScale * v.listScale
    local foot = (v.chromeHeight + v.nameSize + 2 + cfg.nameLift + (v.auraAbove or 0) + 2) * geom * cfg.verticalSpacing
    return math.max(foot, v.chromeHeight * geom + 1)
end
assert(math.abs(view.stackHeight - listFootprint(view)) < 0.001, "list footprint: " .. view.stackHeight)
assert(second.stackHeight < 26, "tight list without auras: " .. second.stackHeight)
-- The target's auras sit above its name: the list makes room for their rows.
local plainSlot, savedDebuffs = view.stackHeight, units.target.debuffs
units.target.debuffs = { { "poison", 1, 0, "player" } }
driver.scripts.OnEvent(driver, "UNIT_AURA", "target")
for _ = 1, 40 do tick() end
assert(view[1]:IsShown() and view.auraAbove == cfg.auraOffsetY + view.auraSize, "one aura row above the name")
assert(math.abs(view.stackHeight - listFootprint(view)) < 0.001 and view.stackHeight > plainSlot, "room for the auras")
units.target.debuffs = savedDebuffs
driver.scripts.OnEvent(driver, "UNIT_AURA", "target")
for _ = 1, 40 do tick() end
assert(view.auraAbove == 0 and math.abs(view.stackHeight - plainSlot) < 0.001, "back without auras")
local raised, belowBefore = second.stackRaise, second.stackBelow
-- A cast on the plate above opens room for its WoW Forever cast row under its bar.
local castWasOn = cfg.cast
cfg.cast = true
b.children[2]:Show()
for _ = 1, 40 do tick() end
local castRow = cfg.castY + second.cast.height + (cfg.castTextPlace == "below" and cfg.castTextSize + 2 or 0)
    + (cfg.namePlace == "undercast" and cfg.nameLift + second.nameSize + 4 or 0)
assert(second.cast:IsShown() and second.castBelow == castRow, "cast row under the bar (and the name under it): "
    .. tostring(second.castBelow))
assert(math.abs((second.stackRaise - raised) - (second.stackBelow - belowBefore)) < 0.5, "the plate rises by the cast row")
b.children[2]:Hide()
cfg.cast = castWasOn
for _ = 1, 40 do tick() end
assert(math.abs(second.stackRaise - raised) < 0.5, "and settles back after the cast")
do
    -- Top edge (2026-12-01, /wfn edge: the client hides a plate as soon as it reaches the top of the screen).
    -- A column that would leave the screen hangs from the edge: it moves down whole, order and gaps kept.
    local worldRect = WorldFrame.rect
    WorldFrame.rect = { 0, 1600, 900, 0 }
    a.points = { { "BOTTOM", WorldFrame, "BOTTOMLEFT", 505, 880 } }
    b.points = { { "BOTTOM", WorldFrame, "BOTTOMLEFT", 505, 880 } }
    for _ = 1, 60 do tick() end
    assert(view.inList and second.inList and second.stackY > view.stackY, "still one column, same order")
    assert(math.max(view.stackY + view.stackHeight, second.stackY + second.stackHeight) <= 898.01,
        "the column stays under the top edge")
    assert(view.stackRaise < 0 and second.stackBehind, "the whole column moved down; the upper plate stays faded")
    a.points = { { "BOTTOM", WorldFrame, "BOTTOMLEFT", 505, 300 } }
    b.points = { { "BOTTOM", WorldFrame, "BOTTOMLEFT", 505, 300 } }
    for _ = 1, 60 do tick() end
    assert(math.abs(second.stackRaise - raised) < 0.5 and math.abs(view.stackRaise or 0) < 0.5, "back in the middle")
    -- The frame is clamped so that it and the name and auras drawn over it stay 2 px under the edge.
    local edgeRectA, edgeRectName = a.rect, view.name.rect
    a.rect, view.name.rect = { 480, 530, 310, 300 }, { 480, 530, 330, 318 }
    tick()
    local edgeRatio = view:GetEffectiveScale() / a:GetEffectiveScale()
    assert(math.abs(a.clampInsets[3] - ((330 + (view.auraAbove or 0)) * edgeRatio - 310 + 2)) < 0.001,
        "top inset reaches the name: " .. tostring(a.clampInsets[3]))
    a.rect, view.name.rect, WorldFrame.rect = edgeRectA, edgeRectName, worldRect
    for _ = 1, 40 do tick() end
end
-- Draw order: where frames overlap the lower plate is drawn on top, the whole view with it. The client's
-- plate frames are left alone (it resets their levels and picks the clicked plate itself).
local tabs = ui.wfn.tabs
assert(tabs.header == nil and tabs.Wrap == nil and not a.wrap, "no secure order: plates get no OnEnter on this client")
local rectA, rectB = a.rect, b.rect
local plateLevelA, plateLevelB = a:GetFrameLevel(), b:GetFrameLevel()
a.rect = { 440, 560, 330, 250 }  -- left, right, top, bottom: the front plate, lower on screen
b.rect = { 440, 560, 362, 282 }
tick()
assert(view.tabDepth == 0 and second.tabDepth == 1, "lower plate in front")
-- `view` is the target: one step above the whole order (2026-12-02), the others by their depth.
assert(view.priority == "target" and view:GetFrameLevel() == tabs.VIEW_BASE + (tabs.CAP + 1) * tabs.VIEW_STEP
    and second:GetFrameLevel() == tabs.VIEW_BASE + (tabs.CAP - 1) * tabs.VIEW_STEP, "drawn in tab order, the target on top")
assert(view.health:GetFrameLevel() == view:GetFrameLevel() + 1 and second.health:GetFrameLevel() == second:GetFrameLevel() + 1,
    "the whole view moves with it")
assert(view[1]:GetFrameLevel() > second.health:GetFrameLevel(), "even the aura icons stay above the plate behind")
assert(a:GetFrameLevel() == plateLevelA and b:GetFrameLevel() == plateLevelB, "client plate levels untouched")
-- Side by side, not overlapping: both are front plates.
b.rect = { 600, 720, 330, 250 }
tick()
assert(view.tabDepth == 0 and second.tabDepth == 0)
-- In combat the views still follow.
locked = true
b.rect = { 440, 560, 300, 220 }
tick()
assert(second.tabDepth == 0 and view.tabDepth == 1, "views reorder in combat")
assert(view:GetFrameLevel() > second:GetFrameLevel() and view:GetFrameStrata() == "LOW",
    "the target behind a lower plate is still drawn over it")
locked = false
a.rect, b.rect = rectA, rectB
cfg.clickExtendDown = 20
ui.wfn.Changed()
for _ = 1, 40 do tick() end
-- A client that anchors plates by their centre: the taller frame already hangs half the extension lower.
a.points = { { "CENTER", WorldFrame, "BOTTOMLEFT", 505, 300 } }
tick()
local centreBottom = 300 - a.height / 2
-- The part over the name (wfn.PlateTop) is left out of the bar spot: the bar stays where a frame without it would
-- put it, so the frame, half of that part taller below the centre, is pushed up by that half.
-- (The area below scales with the plate: the target keeps its enlarged size, listK.)
assert(math.abs(insetLift(a, a.height, centreBottom) - (liftBefore - 10 * listK + ui.wfn.PlateTop(a) / 2)) < 0.001,
    "centre anchor: 10 more down, the name part left out")
assert(math.abs(centreBottom + insetLift(a, a.height, centreBottom) - liftBefore + 20 * listK
    - (300 - (a.height - 20 * listK - ui.wfn.PlateTop(a)) / 2)) < 0.001, "the bar spot is the client's spot for the bar part alone")
-- The list spot is taken at the distance scale: the enlarged target frame (centre anchor) must not move it,
-- or the target flips in and out of the list and blinks (2026-11-30).
local pointsB = b.points
b.points = { { "BOTTOM", WorldFrame, "BOTTOMLEFT", 1100, 300 } }
tick(); tick()
assert(view.infoTarget and not view.inList and view.drawScale > view.baseScale, "the enlarged target alone")
local enlargedBase, savedTargetScale = view.stackBase, cfg.targetScale
cfg.targetScale = view.baseScale
tick(); tick()
assert(view.drawScale == view.baseScale and math.abs(view.stackBase - enlargedBase) < 0.001,
    "same list spot without the enlargement: " .. view.stackBase .. " vs " .. enlargedBase)
cfg.targetScale = savedTargetScale
b.points = pointsB
tick(); tick()
a.points = { { "BOTTOM", WorldFrame, "BOTTOMLEFT", 505, 300 } }
tick()
-- The set size plus the area below.
do
    local width, height = barSize(view)
    assert(math.abs(a.width - width) <= 0.5 and math.abs(a.height - (height + 20 * view.drawScale)) <= 0.5,
        "the set size plus the area below")
end
-- Changed in combat: nothing moves until combat ends, then the frame and the drawn plate change together.
locked = true
cfg.clickExtendDown = 30
ui.wfn.Changed()
tick()
assert(math.abs(a.height - (barHeight + 20 * listK)) <= 0.5 and math.abs(viewLift() - 20 * listK) < 0.6, "combat keeps the old area")
locked = false
driver.scripts.OnEvent(driver, "PLAYER_REGEN_ENABLED")
tick()
assert(math.abs(a.height - (barHeight + 30 * listK)) <= 0.5 and math.abs(viewLift() - 30 * listK) < 0.6, "applied after combat")
cfg.clickExtendDown = 20
ui.wfn.Changed()
tick()
assert(math.abs(a.height - (barHeight + 20 * listK)) <= 0.5)
-- In combat the list slot counts the real frame, but not the area below the bar: the column stays compact.
locked = true
tick()
assert(view.stackHeight < a.height * a:GetEffectiveScale(), "the area below the bar does not raise the column in combat")
locked = false
tick()
-- The whole name is clickable (2026-12-02): the area reaches the top of the name box and the ends of the text.
do
    local savedPlace, savedAlign, savedX = view.namePlaced, cfg.nameAlign, cfg.nameX
    local savedLeft, savedRight = view.boxReachLeft, view.boxReachRight
    local h, size = view.chromeHeight, view.nameSize or 12
    view.namePlaced, cfg.nameAlign, cfg.nameX = "above", "center", 0
    view.boxReachLeft, view.boxReachRight = 0, 0
    local width, top = ui.wfn.NameReach(view)
    assert(top == h + size + 2 + cfg.nameLift, "a name standing on the bar: up to its top")
    local box = view.chromeWidth - 4 + (view.nameSpill or 0)
    assert(math.abs(width - (math.min(view.name:GetStringWidth(), box) + 4)) < 0.001, "the text and 2 px each side: " .. width)
    view.namePlaced = "bar"
    assert(select(2, ui.wfn.NameReach(view)) == (h + size + 4) / 2, "a name on the bar spot (name only)")
    view.namePlaced = "under"
    assert(select(2, ui.wfn.NameReach(view)) == 0, "a name under the cast is left out")
    cfg.nameAlign, cfg.nameX = "left", 10
    view.namePlaced = "above"
    width = ui.wfn.NameReach(view)
    local textRight = 2 + 10 + math.min(view.name:GetStringWidth(), box)
    assert(math.abs(width - 2 * (math.max(math.abs(12 - view.chromeWidth / 2), math.abs(textRight - view.chromeWidth / 2)) + 2)) < 0.001,
        "a left-aligned, shifted name: the area stays centred and reaches the far end")
    -- With a box on the right the plate moves left by half of it: the name is measured from the area's centre.
    cfg.nameAlign, cfg.nameX, view.boxReachRight = "center", 0, 20
    assert(ui.wfn.PlateShift(view) == -10, "half the box to the left")
    width = ui.wfn.NameReach(view)
    assert(math.abs(width - (math.min(view.name:GetStringWidth(), box) + 4 + 20)) <= 1,
        "the name off the centre by the shift: " .. width)
    view.namePlaced, cfg.nameAlign, cfg.nameX = savedPlace, savedAlign, savedX
    view.boxReachLeft, view.boxReachRight = savedLeft, savedRight
    for _ = 1, 3 do tick() end
end
-- A plate with side boxes (the level box) is centred with them on the client's spot, and the click area covers
-- the bar and the boxes (2026-12-02).
do
    for _ = 1, 3 do tick() end
    local left, right = ui.wfn.BoxReach(view)
    assert(right > 0, "the level box reaches past the bar's right end: " .. right)
    local shift = ui.wfn.PlateShift(view)
    assert(shift == (left - right) / 2 and math.abs(view.points[1][4] - shift) <= 1, "drawn plate moved by half the boxes: "
        .. view.points[1][4] .. " vs " .. shift)
    assert(a.width >= (view.chromeWidth + left + right) * view.drawScale - 0.5, "the area covers the bar and the boxes")
    -- The boxes go (the level box is hidden at the player's own level): the plate is centred on the bar again
    -- in the same scan.
    local spec = ui.wfn.specs["wfn-level"]
    assert(spec, "the level box is registered")
    local update = spec.update
    spec.update = function() return nil end
    view.boxAt = nil
    tick()
    do
        assert(ui.wfn.BoxReach(view) == 0 and select(2, ui.wfn.BoxReach(view)) == 0, "no boxes")
        assert(math.abs(view.points[1][4]) <= 1, "centred on the bar again: " .. view.points[1][4])
        spec.update = update
    end
    view.boxAt = nil
    for _ = 1, 3 do tick() end
end
-- The area below the bar follows the plate's scale (2026-12-02): a far plate has a smaller area.
do
    local far, farPlate, otherPlate = view, a, b
    if view.infoTarget then far, farPlate, otherPlate = second, b, a end
    local savedDepth, savedScale = far.depth, cfg.nonTargetScale
    -- The other plate stands aside, out of the column.
    local otherPoints = otherPlate.points
    otherPlate.points = { { "BOTTOM", WorldFrame, "BOTTOMLEFT", 1300, 300 } }
    cfg.nonTargetScale, far.depth = 0.6, cfg.farDepth + 10
    for _ = 1, 60 do tick() end
    assert(far.drawScale < 0.7, "far plate drawn smaller: " .. far.drawScale)
    assert(math.abs(ui.wfn.PlateExt(farPlate) - 20 * far.drawScale) <= 0.5
        and math.abs(farPlate.height - (select(2, barSize(far)) + 20 * far.drawScale)) <= 0.5,
        "the area below the bar scales with the plate: " .. ui.wfn.PlateExt(farPlate) .. ", " .. farPlate.height)
    -- The set size follows the plate's scale too.
    local nameWidth, nameTop = ui.wfn.NameReach(far)
    local boxLeft, boxRight = ui.wfn.BoxReach(far)
    assert(math.abs(farPlate.width - math.max(cfg.clickWidth, far.chromeWidth + boxLeft + boxRight, nameWidth) * far.drawScale) <= 0.5
        and math.abs(farPlate.height - (math.max(cfg.clickHeight, nameTop) + 20) * far.drawScale) <= 0.5, "fixed size scales: " .. farPlate.width .. " x " .. farPlate.height .. " at " .. far.drawScale .. ", ext " .. ui.wfn.PlateExt(farPlate) .. ", " .. cfg.clickHeight)
    cfg.nonTargetScale, far.depth = savedScale, savedDepth
    otherPlate.points = otherPoints
    ui.wfn.Changed()
    for _ = 1, 60 do tick() end
end
-- Overlapping areas are not cut, as in RefinedBlizzPlates (2026-12-02): over the plate in front the area keeps
-- its size, and the drawn plate stays on its spot, also right after the area changed (names once jumped).
do
    local savedB = b.points
    local function lift() return second.points[1][5] * second:GetEffectiveScale() / b:GetEffectiveScale() end
    b.points = { { "BOTTOM", WorldFrame, "BOTTOMLEFT", 520, 400 } }
    for _ = 1, 10 do tick() end
    local full = ui.wfn.PlateExt(b)
    assert(math.abs(full - 20 * second.drawScale) < 0.6, "the full area far above")
    b.points = { { "BOTTOM", WorldFrame, "BOTTOMLEFT", 520, 330 } }
    tick()
    assert(ui.wfn.PlateExt(b) == full and ui.wfn.TrimClickExt == nil, "no cut over the front plate")
    local height = b.height
    for _ = 1, 10 do
        tick()
        assert(ui.wfn.PlateExt(b) == full and b.height == height and math.abs(lift() - full) < 0.6, "stays put")
    end
    -- A new scale changes the area: the drawn plate follows in the same scan.
    local savedDepth, savedScale = second.depth, cfg.nonTargetScale
    cfg.nonTargetScale, second.depth = 0.6, cfg.farDepth + 10
    for _ = 1, 3 do
        tick()
        assert(math.abs(lift() - ui.wfn.PlateExt(b)) < 0.6, "the drawn plate follows the new area in the same scan")
    end
    cfg.nonTargetScale, second.depth = savedScale, savedDepth
    b.points = savedB
    for _ = 1, 60 do tick() end
end
-- A plate the secure code resized in combat has the plain area again.
a.fuiSetHeight = a.height + 5
assert(ui.wfn.PlateExt(a) == 20, "plain area after a secure resize")
tick()

-- Allies lose their click area for the combat. Unprotected frames are never wrapped or shrunk.
assert(cfg.hideFriendsInCombat == true and cfg.friendlyClickOffInCombat == nil and ui.wfn.friends.Fallback(),
    "without the client CVar the click areas of allies are dropped instead")
local barColour = { b.children[1]:GetStatusBarColor() }
b.children[1]:SetStatusBarColor(0, 1, 0)
tick()
driver.scripts.OnEvent(driver, "PLAYER_REGEN_DISABLED")
assert(not b.wrap and not second.clickOff and b.width > 1, "no secure wrap, no shrinking")
a.protected, b.protected = true, true
second.showWrapped = nil
driver.scripts.OnEvent(driver, "PLAYER_REGEN_DISABLED")
assert(b.width < 1 and b.height < 1 and second.clickOff, "ally clickbox dropped at combat start")
assert(math.abs(a.width - barSize(view)) <= 0.5 and not view.clickOff and not a.wrap, "enemy keeps its clickbox")
assert(b.wraps == 1 and b.wrap.script == "OnShow" and b.wrap.header, "ally plate wrapped once")
locked = true
for _ = 1, 5 do tick() end
assert(b.width < 1, "stays dropped in combat")
-- A new plate frame in combat runs the secure resizer over every shown plate (ResizeInCombat; 2026-12-02, the
-- user's report: allies stayed clickable in combat). It must leave the shrunk ally alone; enemies get the size.
do
    local resizerFrame = b.wrap.header
    local snippet = assert(loadstring(resizerFrame.wrap.body))
    setfenv(snippet, { self = resizerFrame, pairs = pairs, newtable = function(...) return { ... } end })
    a:SetSize(30, 10)
    snippet()
    assert(b.width < 1 and b.height < 1, "the secure resizer keeps a shrunk ally plate shrunk")
    assert(a.width == resizerFrame:GetAttribute("plateWidth") and a.height == resizerFrame:GetAttribute("plateHeight"),
        "the secure resizer sizes the enemy plate")
    -- Typed in the Russian layout ("зкумшуц" is "preview" on the same keys): read by the keys (2026-12-03, the user
    -- got only the help line). An unknown command is named in the reply.
    assert(loadfile("KeyLayout.lua"))("ForeverUI", ui)
    local printed, realPrint = {}, print
    print = function(message) printed[#printed + 1] = tostring(message) end
    local wasPreviewing = ui.wfn.previewing
    SlashCmdList.WOWFOREVERNAMEPLATES("зкумшуц")
    local previewed = ui.wfn.previewing
    SlashCmdList.WOWFOREVERNAMEPLATES("зкумшуц")
    SlashCmdList.WOWFOREVERNAMEPLATES("ЩЫЫ")
    print = realPrint
    local text = table.concat(printed, "\n")
    assert(previewed ~= wasPreviewing and ui.wfn.previewing == wasPreviewing,
        "/wfn in the Russian layout runs the command: " .. text)
    assert(text:find('unknown command "ЩЫЫ"', 1, true) or text:find('неизвестная команда "ЩЫЫ"', 1, true),
        "an unknown command is named: " .. text)
end
-- The client reuses the frame for an enemy: the secure OnShow gives it the plain clickbox back.
b:Hide()
b.children[1]:SetStatusBarColor(1, 0, 0)
b:Show()
local header = b.wrap.header
-- Without a view: the set size, up to the top of a name standing above the bar, and the area below it.
nameTopNoView = math.max(cfg.heightEnemy, cfg.heightFriend) + math.max(cfg.nameSizeEnemy, cfg.nameSizeFriend) + 2
    + cfg.nameLift   -- global: the main chunk is at the 200-local limit
assert(header:GetAttribute("plateWidth") == cfg.clickWidth
    and header:GetAttribute("plateHeight") == math.max(cfg.clickHeight, nameTopNoView) + 20
    and ui.wfn.clickTop == math.max(0, nameTopNoView - cfg.clickHeight),
    "resizer holds the set size, the name above it and the area below it")
assert(b.width == header:GetAttribute("plateWidth") and b.height == header:GetAttribute("plateHeight"), "reused frame clickable")
for _ = 1, 5 do tick() end
assert(b.width > 1, "nothing shrinks it again in combat")
-- As in the game: out of combat when PLAYER_REGEN_ENABLED fires (the player's own combat state counts since
-- 2026-12-02: while my group fights, allies stay dropped). Back to combat after the party case below.
locked, inCombat = false, false
driver.scripts.OnEvent(driver, "PLAYER_REGEN_ENABLED")
tick()
assert(not second.clickOff and math.abs(b.width - barSize(second)) <= 0.5, "sizes back after combat")
-- Switched off: allies keep their clickbox.
b.children[1]:SetStatusBarColor(0, 1, 0)
cfg.hideFriendsInCombat = false
-- The plate must be drawn: a friendly NPC hidden in a dungeon takes no clicks anyway (allyClicks.Hide).
local savedDungeonHide = cfg.hideFriendlyInDungeons
cfg.hideFriendlyInDungeons = false
tick()
driver.scripts.OnEvent(driver, "PLAYER_REGEN_DISABLED")
assert(not second.clickOff and b.width > 1, "setting off keeps allies clickable")
cfg.hideFriendsInCombat = true
-- My party fights while I am out of combat (2026-12-02): allies lose their click area too, and get it back after.
do
    local partyCount = GetNumPartyMembers
    GetNumPartyMembers = function() return 1 end
    units.party1 = { name = "Друг", combat = true }
    tick()
    assert(b.width < 1 and second.clickOff, "an ally loses its click area while my party fights, me out of combat")
    assert(math.abs(a.width - barSize(view)) <= 0.5 and not view.clickOff, "the enemy keeps its click area")
    units.party1.combat = false
    tick()
    tick()
    assert(not second.clickOff and math.abs(b.width - barSize(second)) <= 0.5, "back when the party's fight ends")
    units.party1 = nil
    GetNumPartyMembers = partyCount
end
inCombat = true
cfg.hideFriendlyInDungeons = savedDungeonHide
b.children[1]:SetStatusBarColor(unpack(barColour))
a.protected, b.protected = nil, nil
tick()

-- Ally plates are hidden for the fight through the client's switch, CVar nameplateShowFriends (2026-12-03, the
-- user's choice: shrinking ally click areas could not hold when a plate showed again in combat).
do
    local friends, partyCount = ui.wfn.friends, GetNumPartyMembers
    cvars.nameplateShowFriends = "1"
    assert(not friends.Fallback(), "with the CVar the ally click areas are left alone")
    locked, inCombat = false, false
    tick()
    assert(cvars.nameplateShowFriends == "1", "out of combat ally plates stay")
    inCombat = true
    driver.scripts.OnEvent(driver, "PLAYER_REGEN_DISABLED")
    assert(cvars.nameplateShowFriends == "0" and cfg.friendsHiddenWas == "1", "hidden just before the lockdown")
    locked = true
    for _ = 1, 5 do tick() end
    assert(cvars.nameplateShowFriends == "0", "stay hidden through the fight")
    locked, inCombat = false, false
    driver.scripts.OnEvent(driver, "PLAYER_REGEN_ENABLED")
    assert(cvars.nameplateShowFriends == "1" and cfg.friendsHiddenWas == nil, "back after the fight")
    -- My party fights, I do not: hidden too, back when their fight ends.
    GetNumPartyMembers = function() return 1 end
    units.party1 = { name = "Друг", combat = true }
    tick()
    assert(cvars.nameplateShowFriends == "0", "hidden while my party fights")
    units.party1.combat = false
    tick()
    assert(cvars.nameplateShowFriends == "1", "back when my party's fight ends")
    units.party1 = nil
    GetNumPartyMembers = partyCount
    -- The player has ally plates off already: nothing is touched, nothing turned on after the fight.
    cvars.nameplateShowFriends = "0"
    inCombat = true
    driver.scripts.OnEvent(driver, "PLAYER_REGEN_DISABLED")
    inCombat = false
    driver.scripts.OnEvent(driver, "PLAYER_REGEN_ENABLED")
    assert(cvars.nameplateShowFriends == "0" and cfg.friendsHiddenWas == nil, "the player's own choice stays")
    cvars.nameplateShowFriends = "1"
    -- The setting off: ally plates stay in combat.
    cfg.hideFriendsInCombat = false
    inCombat = true
    driver.scripts.OnEvent(driver, "PLAYER_REGEN_DISABLED")
    tick()
    assert(cvars.nameplateShowFriends == "1", "setting off: ally plates stay in combat")
    inCombat = false
    driver.scripts.OnEvent(driver, "PLAYER_REGEN_ENABLED")
    cfg.hideFriendsInCombat = true
    -- A /reload during a fight left them hidden: shown again out of combat.
    cvars.nameplateShowFriends, cfg.friendsHiddenWas = "0", "1"
    tick()
    assert(cvars.nameplateShowFriends == "1" and cfg.friendsHiddenWas == nil, "restored after a reload in combat")
    cvars.nameplateShowFriends = nil
    inCombat = true
end

-- A plate hidden by a filter takes no clicks (2026-12-02, as in RefinedBlizzPlates): out of combat its frame
-- shrinks, and the size comes back once the plate is drawn again.
do
    local savedName, savedHide = b.regions[7]:GetText(), cfg.hideTotems
    -- No secure OnShow restore on this plate yet (an unprotected frame cannot get one).
    b.protected, second.showWrapped = nil, nil
    cfg.hideTotems = true
    b.regions[7]:SetText("Searing Totem")
    tick(); tick()
    assert(not second:IsShown() and b.width < 1 and b.height < 1 and second.clickHidden == "fixed",
        "hidden totem: no click area")
    -- Combat entry: without the secure OnShow restore the area comes back for the fight.
    driver.scripts.OnEvent(driver, "PLAYER_REGEN_DISABLED")
    assert(b.width > 1 and second.clickHidden == nil, "unwrapped: area back for the fight")
    tick()
    assert(b.width < 1, "small again out of combat")
    -- With the restore a filter that stays for the unit keeps the plate small through the fight.
    b.protected, second.showWrapped = true, nil
    driver.scripts.OnEvent(driver, "PLAYER_REGEN_DISABLED")
    assert(b.width < 1 and second.clickHidden == "fixed" and b.wrap, "wrapped totem stays small")
    locked = true
    for _ = 1, 3 do tick() end
    assert(b.width < 1, "nothing changes in combat")
    locked = false
    driver.scripts.OnEvent(driver, "PLAYER_REGEN_ENABLED")
    -- A filter that can end during the fight (full health, far away) gives the area back at combat entry.
    second.clickHidden = "temp"
    driver.scripts.OnEvent(driver, "PLAYER_REGEN_DISABLED")
    assert(b.width > 1 and second.clickHidden == nil, "temporary filter: area back for the fight")
    -- Drawn again: the size comes back.
    cfg.hideTotems = false
    tick(); tick()
    assert(second:IsShown() and math.abs(b.width - barSize(second)) <= 0.5 and second.clickHidden == nil,
        "drawn again: area back")
    cfg.hideTotems = savedHide
    b.regions[7]:SetText(savedName)
    b.protected, second.showWrapped = nil, nil
    for _ = 1, 5 do tick() end
end
cfg.clickFollowsPlate = false
ui.wfn.Changed()
tick()
assert(a.width == plateWidth0 and a.height == plateHeight0 and a.clampInsets[4] == 0, "native frame restored")
assert(view.points[1][2] == view.nativeHealth and view.points[1][3] == "TOP")
a.points, b.points, WorldFrame.rect = nil, nil, nil

-- Side fade (horizontal only): the second plate sits 296.75 px left of the centre, 66% of half the screen height.
WorldFrame.centerX, WorldFrame.centerY = 800, 450
cfg.edgeFadeInner, cfg.edgeFadeOuter = 50, 60
for _ = 1, 30 do tick() end
assert(second:GetEffectiveAlpha() < 0.001, "plate beyond the vanishing border is hidden")
assert(view:GetEffectiveAlpha() == 1, "the target never fades")
cfg.edgeFadeOuter = 200
for _ = 1, 30 do tick() end
local sideAlpha = second:GetEffectiveAlpha()
assert(sideAlpha > 0.3 and sideAlpha < 1, "inside the gradient the plate shows again")
-- Its height on screen changes nothing: far above or below the centre, the same fade.
WorldFrame.centerY = 2000
for _ = 1, 30 do tick() end
assert(math.abs(second:GetEffectiveAlpha() - sideAlpha) < 0.001, "no vertical fade")
-- Straight above or below the centre: fully visible however far.
WorldFrame.centerX = 503.25
cfg.edgeFadeInner, cfg.edgeFadeOuter = 10, 20
for _ = 1, 30 do tick() end
local centredAlpha = second:GetEffectiveAlpha()
cfg.edgeFade = false
for _ = 1, 30 do tick() end
assert(math.abs(second:GetEffectiveAlpha() - centredAlpha) < 0.001, "centred horizontally: not faded")
cfg.edgeFade = true
WorldFrame.centerY = 450
cfg.edgeFadeInner, cfg.edgeFadeOuter = 60, 120
WorldFrame.centerX, WorldFrame.centerY = nil, nil

-- A friendly player is class coloured without being targeted: the Nozdor client reports its class.
-- These checks read the bar colour, so allied players get their bars back (name-only is the default).
cfg.friendlyNameOnly = false
local ally = plate("Ally")
ally.children[1]:SetStatusBarColor(0, 0, 1)
ally.children[1]:SetValue(100)
local nativeQuery = NozdorActionNative
function NozdorActionNative(command, frame)
    if command == "plateguid" then return frame == ally and "0x0000000000000042" or "" end
    if command == "unitinfo" then return frame == "0x0000000000000042" and 8 or nil end
end
instance = "none"
tick()
local allyView = ally.children[3]
assert(allyView:IsShown() and allyView.health.color[1] == 0.41 and allyView.health.color[3] == 0.94, "ally in mage colour")
NozdorActionNative = nativeQuery

-- A blue bar is a friendly player even when the plate GUID does not look like a player's.
local stranger = plate("Stranger")
stranger.children[1]:SetStatusBarColor(0, 0, 1)
stranger.children[1]:SetValue(100)
function NozdorActionNative(command, frame)
    if command == "plateguid" then return frame == stranger and "F13000ABCDEF" or "" end
    if command == "unitinfo" then return frame == "F13000ABCDEF" and 8 or nil end
end
tick()
local strangerView = stranger.children[3]
assert(strangerView.kind == "player" and strangerView.health.color[1] == 0.41, "class colour without a player-shaped GUID")

-- Without any native client help, classes are learnt from the combat log and chat, and saved.
NozdorActionNative = nil
local passer = plate("Passer")
passer.children[1]:SetStatusBarColor(0, 0, 1)
passer.children[1]:SetValue(100)
tick()
local passerView = passer.children[3]
assert(passerView.health.color[3] == 1, "unknown ally stays blue")
function GetPlayerInfoByGUID(guid)
    if guid == "0x0000000000000099" then return "Маг", "MAGE" end
    if guid == "0x0000000000000100" then return "Воин", "WARRIOR" end
end
RAID_CLASS_COLORS.WARRIOR = { r = 0.78, g = 0.61, b = 0.43 }
driver.scripts.OnEvent(driver, "COMBAT_LOG_EVENT_UNFILTERED", 0, "SPELL_HEAL", "0x0000000000000099", "Passer", 0x511,
    "0x0000000000000099", "Passer", 0x511)
tick()
assert(passerView.health.color[1] == 0.41, "class learnt from the combat log")
driver.scripts.OnEvent(driver, "CHAT_MSG_SAY", "hi", "Talker-Realm", "", "", "", "", 0, 0, "", 0, 1, "0x0000000000000100")
assert(cfg.classCache.Passer == "MAGE" and cfg.classCache.Talker == "WARRIOR", "classes saved by name")
cfg.friendlyNameOnly = true

-- Party and raid members' names glow in the party and raid chat colours; other players never do.
do
    local function glowing(view) return view.groupGlow and view.groupGlow:IsShown() end
    local saved = { GetNumPartyMembers, GetNumRaidMembers, GetRaidRosterInfo, UnitIsUnit }
    tick()
    assert(not glowing(passerView) and not glowing(strangerView), "no group, no glow")
    function GetNumPartyMembers() return 1 end
    units.party1 = { name = "Passer", player = true, class = "MAGE" }
    driver.scripts.OnEvent(driver, "PARTY_MEMBERS_CHANGED")
    tick()
    local glow = passerView.groupGlow
    assert(glowing(passerView) and glow.blend == "ADD" and glow.vertex[1] == 0.667 and glow.vertex[3] == 1
        and glow.vertex[4] == cfg.groupNameGlowStrength, "party member glows in the party colour")
    assert(glow.layer == "BACKGROUND", "the glow sits under the health bar")
    assert(not glowing(strangerView) and not glowing(allyView), "strangers do not glow")
    -- In a raid my own subgroup keeps the party colour, the rest of the raid gets the raid colour.
    function GetNumPartyMembers() return 0 end
    function GetNumRaidMembers() return 3 end
    local roster = { {"Me", 0, 1}, {"Passer", 0, 2}, {"Stranger-Other", 0, 1} }
    function GetRaidRosterInfo(i) return roster[i][1], roster[i][2], roster[i][3] end
    function UnitIsUnit(a, b) if b == "player" then return a == "raid1" end return a == b end
    driver.scripts.OnEvent(driver, "RAID_ROSTER_UPDATE")
    tick()
    assert(glowing(passerView) and passerView.groupGlow.vertex[1] == 1 and passerView.groupGlow.vertex[2] == 0.498,
        "raid member of another subgroup glows in the raid colour")
    assert(glowing(strangerView) and strangerView.groupGlow.vertex[1] == 0.667, "my subgroup, realm cut off")
    assert(ui.wfn.groupRoster.Me == nil, "never myself")
    cfg.groupNameGlow = false
    tick()
    assert(not glowing(passerView) and not glowing(strangerView), "switched off")
    cfg.groupNameGlow = true
    GetNumPartyMembers, GetNumRaidMembers, GetRaidRosterInfo, UnitIsUnit = saved[1], saved[2], saved[3], saved[4]
    driver.scripts.OnEvent(driver, "RAID_ROSTER_UPDATE")
    tick()
    assert(not glowing(passerView) and not glowing(strangerView), "left the group")
    units.party1 = nil
end

NozdorActionNative = nativeQuery

-- The stock cast bar has no spell text: the name comes from the combat log, matched by the icon.
local castWas = cfg.cast
cfg.cast = true
local caster = plate("Caster")
caster.children[2].regions[1]:SetText("")
caster.children[2]:Show()
local spellInfo = GetSpellInfo
function GetSpellInfo(id) if id == 133 then return "Огненный шар", nil, "Cast-Icon" end return spellInfo(id) end
driver.scripts.OnEvent(driver, "COMBAT_LOG_EVENT_UNFILTERED", 0, "SPELL_CAST_START", "0xF130000000000123", "Caster", 0xa48,
    "", nil, 0, 133, "Огненный шар", 4)
tick()
local casterView = caster.children[3]
assert(casterView.cast:IsShown() and casterView.cast.text.text == "Огненный шар", tostring(casterView.cast.text.text))
GetSpellInfo = spellInfo
cfg.cast = castWas

-- In combat players and the units fighting me or my group stay as they are; every other mob is dimmed to
-- combatOtherAlpha but stays shown, whatever its distance (2026-12-02, the user's request: they used to vanish
-- beyond the combat radius, which is gone).
-- A global, not a local: the main chunk of the test is at the 200-local limit of Lua 5.1.
combatCase = {}
function combatCase.Settle() for _ = 1, 40 do tick() end end
-- Dimmed: shown, at most combatOtherAlpha (the distance and stack fades still multiply it); plain: clearly above.
function combatCase.Dimmed(view)
    return view:IsShown() and view.drawAlpha > 0 and view.drawAlpha <= cfg.combatOtherAlpha + 0.001
end
function combatCase.Plain(view)
    return view:IsShown() and view.drawAlpha > cfg.combatOtherAlpha + 0.1
end
assert(cfg.combatOtherAlpha == 0.25 and cfg.combatKeepFriends == nil and cfg.combatNearDepth == nil,
    "dimming default, the old keys (combat radius included) dropped")
cfg.combatOtherAlpha = 0.1   -- well below the other fades, so dimmed and plain plates differ clearly
cfg.combatOnlyEngaged = true
inCombat = true
caster.depth = 20
combatCase.Settle()
assert(combatCase.Dimmed(casterView), "a near mob nobody fights is dimmed in combat: " .. tostring(casterView.drawAlpha))
caster.depth = 100
combatCase.Settle()
assert(combatCase.Dimmed(casterView), "a distant mob nobody fights is dimmed, not hidden")
cfg.combatOtherAlpha = 0.05
combatCase.Settle()
assert(combatCase.Dimmed(casterView), "the dimming follows the setting")
cfg.combatOtherAlpha = 0.1
driver.scripts.OnEvent(driver, "COMBAT_LOG_EVENT_UNFILTERED", 0, "SWING_DAMAGE", "0x0000000000000001", "Me", 0x511,
    "0xF130000000000123", "Caster", 0xa48)
combatCase.Settle()
assert(combatCase.Plain(casterView), "a distant unit I hit is not dimmed")
inCombat = false
driver.scripts.OnEvent(driver, "PLAYER_REGEN_ENABLED")
inCombat = true
combatCase.Settle()
assert(combatCase.Dimmed(casterView), "combat memory cleared when combat ends")
-- A distant mob fighting my group is not dimmed.
driver.scripts.OnEvent(driver, "COMBAT_LOG_EVENT_UNFILTERED", 0, "SWING_DAMAGE", "0xF130000000000123", "Caster", 0xa48,
    "0x0000000000000002", "Friend", 0x512)
combatCase.Settle()
assert(combatCase.Plain(casterView), "a distant mob hitting my party is not dimmed")
inCombat = false
driver.scripts.OnEvent(driver, "PLAYER_REGEN_ENABLED")
combatCase.Settle()
assert(combatCase.Plain(casterView), "out of combat nothing is dimmed")
-- My party fights while I am out of combat (2026-12-02, the user's report: plates reacted only to my own combat).
combatCase.partyCount = GetNumPartyMembers
GetNumPartyMembers = function() return 1 end
units.party1 = { name = "Друг", combat = true }
combatCase.Settle()
assert(combatCase.Dimmed(casterView), "a mob nobody fights is dimmed while my party fights")
driver.scripts.OnEvent(driver, "COMBAT_LOG_EVENT_UNFILTERED", 0, "SWING_DAMAGE", "0xF130000000000123", "Caster", 0xa48,
    "0x0000000000000002", "Friend", 0x512)
combatCase.Settle()
assert(combatCase.Plain(casterView), "a mob hitting my party is not dimmed while only my party fights")
units.party1.visible = false
combatCase.Settle()
assert(combatCase.Plain(casterView), "a party member fighting out of sight is no group fight")
units.party1.visible = nil
combatCase.Settle()
assert(combatCase.Dimmed(casterView), "combat memory cleared when the party's fight ends")
units.party1 = nil
GetNumPartyMembers = combatCase.partyCount
inCombat = true
-- Players are never dimmed: friendly (blue bar), hostile (class colour), or a known name.
local health = caster.children[1]
health:SetStatusBarColor(0, 0, 1)
combatCase.Settle()
assert(combatCase.Plain(casterView), "a friendly player is not dimmed")
local rival = plate("Соперник")
rival.children[1]:SetStatusBarColor(0.41, 0.8, 0.94)
rival.depth = 100
combatCase.Settle()
assert(combatCase.Plain(rival.children[3]), "a hostile player with a class-coloured bar is not dimmed")
rival:Hide()
-- A friendly NPC nobody fights is dimmed like a mob.
local friendlyNPC = plate("Стражник")
friendlyNPC.children[1]:SetStatusBarColor(0, 1, 0)
friendlyNPC.depth = 100
combatCase.Settle()
assert(combatCase.Dimmed(friendlyNPC.children[3]), "a friendly NPC is dimmed in combat")
friendlyNPC:Hide()
inCombat = false
combatCase.Settle()
assert(casterView:IsShown())
cfg.combatOnlyEngaged, cfg.combatOtherAlpha = false, 0.25
caster.depth = 20
caster:Hide()
tick()

-- Friendly NPCs show the name only; their title is learnt from a world mouseover and saved by name.
NozdorActionNative = nil
local hideFull = cfg.hideFullHealthOutOfCombat
cfg.hideFullHealthOutOfCombat = false
local banker = plate("Казначей")
banker.children[1]:SetStatusBarColor(0, 1, 0)
banker.children[1]:SetValue(100)
tick()
local bankerView = banker.children[3]
assert(bankerView:IsShown() and not bankerView.health:IsShown(), "friendly NPC shows the name only")
assert(not bankerView.subtitle:IsShown(), "no title before the NPC was ever seen")
assert(bankerView.name.color[1] == 0 and bankerView.name.color[2] == 1 and bankerView.name.color[3] == 0,
    "friendly NPC name is green")
cfg.nameReactionColour = false
tick()
assert(bankerView.name.color[1] == 1 and bankerView.name.color[2] == 1 and bankerView.name.color[3] == 1,
    "reaction colour can be turned off")
cfg.nameReactionColour = true
-- A neutral NPC (yellow bar) stays yellow, also when hovered and UnitIsFriend calls it a friend.
local trader = plate("Торговец")
trader.children[1]:SetStatusBarColor(1, 1, 0)
trader.children[1]:SetValue(100)
tick()
local traderView = trader.children[3]
assert(traderView.name.color[1] == 1 and traderView.name.color[2] == 1 and traderView.name.color[3] == 0,
    "neutral NPC name is yellow")
units.mouseover = { name = "Торговец", level = 80, friendly = true, reaction = 4 }
tick()
assert(traderView.name.color[1] == 1 and traderView.name.color[3] == 0, "hovered neutral NPC stays yellow")
units.mouseover = nil
trader:Hide()
tick()
units.mouseover = { name = "Казначей", level = 80, friendly = true }
tooltipUnits.mouseover = { "Казначей", "Хранилище аккаунта" }
tick()
units.mouseover = nil
tick()
assert(bankerView.subtitle:IsShown() and bankerView.subtitle.text == "<Хранилище аккаунта>", tostring(bankerView.subtitle.text))
assert(cfg.npcTitleCache["Казначей"] == "<Хранилище аккаунта>", "title saved by name")
cfg.friendlyNPCNameOnly = false
tick()
assert(bankerView.health:IsShown())
cfg.friendlyNPCNameOnly, cfg.hideFullHealthOutOfCombat = true, hideFull
banker:Hide()
tick()

-- Another faction's pet in a sanctuary has no unit token: its learnt minion title or a pet seen on
-- mouseover marks it, and it is hidden like other pets. Outside a sanctuary the name alone does nothing.
local zonePVP = "sanctuary"
function GetZonePVPInfo() return zonePVP end
assert(cfg.hideMinions, "pets are hidden by default")
cfg.npcTitleCache["Камнегрыз"] = "<Прислужник Карла>"
local pet = plate("Камнегрыз")
tick()
assert(not pet.children[3]:IsShown(), "a pet known by its minion title is hidden in a sanctuary")
zonePVP = "contested"
tick()
assert(pet.children[3]:IsShown(), "outside a sanctuary the same name keeps its plate")
zonePVP = "sanctuary"
cfg.hideMinions = false
tick()
assert(pet.children[3]:IsShown(), "pets stay when hiding them is off")
cfg.hideMinions = true
pet:Hide()
-- A guardian-style title of a real NPC keeps the plate.
cfg.npcTitleCache["Всадник"] = "<Страж Даларана>"
local rider = plate("Всадник")
tick()
assert(rider.children[3]:IsShown(), "an NPC titled <Страж Даларана> keeps its plate")
rider:Hide()
-- A pet seen on mouseover is remembered by name for the session, also without a title.
units.mouseover = { name = "Гримдак", level = 80, controlled = true }
tooltipUnits.mouseover = { "Гримдак" }
tick()
units.mouseover, tooltipUnits.mouseover = nil, nil
local imp = plate("Гримдак")
tick()
assert(not imp.children[3]:IsShown(), "a pet seen on mouseover is hidden later without a unit token")
imp:Hide()
-- A known player name never counts as a pet (a mage's mirror images carry the mage's name).
units.mouseover = { name = "Зеркальщик", level = 80, controlled = true }
tick()
units.mouseover = nil
ForeverUI_NameplatesDB.classCache["Зеркальщик"] = "MAGE"
local mage = plate("Зеркальщик")
tick()
assert(mage.children[3]:IsShown(), "a known player's plate stays although images with the name were pets")
mage:Hide()
GetZonePVPInfo = nil
tick()
NozdorActionNative = nativeQuery

-- A player's guild is learnt from a world mouseover (no plate hover, no target) and saved by name.
NozdorActionNative = nil
local guildie = plate("Ямамба")
guildie.children[1]:SetStatusBarColor(0, 0, 1)
guildie.children[1]:SetValue(100)
tick()
local guildieView = guildie.children[3]
assert(guildieView:IsShown() and not guildieView.subtitle:IsShown(), "no guild before the player was ever seen")
local guildInfo = GetGuildInfo
function GetGuildInfo(unit) if unit == "mouseover" then return "Банки на опыт всем" end return guildInfo(unit) end
units.mouseover = { name = "Ямамба", level = 80, player = true, friendly = true, class = "MAGE" }
tick()
units.mouseover = nil
GetGuildInfo = guildInfo
tick()
assert(guildieView.subtitle:IsShown() and guildieView.subtitle.text == "<Банки на опыт всем>", tostring(guildieView.subtitle.text))
assert(cfg.guildCache["Ямамба"] == "<Банки на опыт всем>", "guild saved by name")
guildie:Hide()
tick()
NozdorActionNative = nativeQuery

-- A crowd of namesakes: one column without overlaps, and quiet plates refresh at the slower rate.
local snakes = {}
for i = 1, 20 do
    snakes[i] = plate("Змея")
    snakes[i].children[1]:SetValue(50)
end
for _ = 1, 3 do tick() end
local column = {}
for i = 1, 20 do
    local v = snakes[i].children[3]
    assert(v:IsShown() and v.stackY, "snake " .. i .. " stacked")
    column[#column + 1] = v
end
table.sort(column, function(x, y) return x.stackY < y.stackY end)
for i = 2, #column do
    assert(column[i].stackY >= column[i - 1].stackY + column[i - 1].stackHeight - 0.001, "column has no overlaps")
end
local quietView = snakes[1].children[3]
snakes[1].children[1]:SetValue(20)
tick()
-- The refresh is checked on the read value (`view.value`); the drawn bar then drains to it (tested below).
assert(quietView.value == 50 and quietView.health.value == 50, "a quiet plate in a crowd waits for its slower refresh")
now = now + 0.3
tick()
assert(quietView.value == 20, "and refreshes after it")
cfg.crowdSaver = false
snakes[1].children[1]:SetValue(30)
tick()
assert(quietView.value == 30, "without the saver every scan refreshes")
cfg.crowdSaver = true
for i = 1, 20 do snakes[i]:Hide() end
tick()

-- Health drain: a loss eases down every frame and stops at the read value; a gain, a new range and a recycled
-- plate are drawn at once; only draining plates are touched per frame.
local wolf = plate("Волк")
local wolfBar = wolf.children[1]
wolfBar:SetValue(80)
tick()
local wolfView = wolf.children[3]
assert(wolfView.health.value == 80, "a new plate draws its health at once")
wolfBar:SetValue(40)
tick()
assert(wolfView.health.value == 80 and wolfView.value == 40, "the loss is read; it drains from the next frame")
tick()
local drained = wolfView.health.value
assert(drained < 80 and drained > 40, "a loss starts to drain: " .. tostring(drained))
driver.scripts.OnUpdate(driver, 0.01)
assert(wolfView.health.value < drained and wolfView.health.value > 40, "and keeps draining between scans")
for _ = 1, 30 do tick() end
assert(wolfView.health.value == 40, "and stops exactly at the read value")
local touched = 0
local setValue = wolfView.health.SetValue
wolfView.health.SetValue = function(self, value) touched = touched + 1; return setValue(self, value) end
driver.scripts.OnUpdate(driver, 0.01)
assert(touched == 0, "a settled plate is not touched per frame")
wolfBar:SetValue(70)
tick()
assert(wolfView.health.value == 70 and touched == 1, "a gain is drawn at once")
wolfBar:SetValue(10)
tick(); tick()
assert(wolfView.health.value > 10 and wolfView.health.value < 70, "draining again")
wolfBar:SetMinMaxValues(0, 200)
wolfBar:SetValue(150)
tick()
assert(wolfView.health.value == 150, "a new range is drawn at once")
wolfBar:SetValue(20)
tick(); tick()
assert(wolfView.health.value > 20 and wolfView.health.value < 150)
wolf.regions[7]:SetText("Медведь")
wolfBar:SetValue(5)
tick()
assert(wolfView.health.value == 5, "a recycled plate does not drain from the last unit")
wolfView.health.SetValue = nil
wolf:Hide()
tick()

-- Name text colour (players fall back to it when class colours are not used for names; name-only uses the class).
cfg.friendlyNameOnly = false
cfg.nameTextColour = { 1, 0.8, 0.2 }
ui.wfn.Changed()
tick()
assert(strangerView.name.color[2] == 0.8 and strangerView.name.color[3] == 0.2, "custom name colour")
cfg.friendlyNameOnly = true
cfg.nameTextColour = { 1, 1, 1 }
ui.wfn.Changed()
tick()

-- Name letter limit (0 keeps the whole name).
cfg.nameMaxLetters = 3
ui.wfn.Changed()
tick()
assert(strangerView.name.text:sub(1, 3) == "Str" and strangerView.name.text:sub(-3) == "...", strangerView.name.text)
cfg.nameMaxLetters = 0
ui.wfn.Changed()
tick()
assert(not strangerView.name.text:find("...", 1, true))

-- NPC titles read from the creature cache by GUID; a guild for a targeted player.
local merchant = plate("Brom")
merchant.children[1]:SetStatusBarColor(0, 1, 0)
merchant.children[1]:SetValue(90)
tooltipLines["unit:0xF130000000000077"] = { "Brom", "Торговец оружием" }
function NozdorActionNative(command, frame)
    if command == "plateguid" then return frame == merchant and "0xF130000000000077" or "" end
end
tick()
local merchantView = merchant.children[3]
assert(merchantView.subtitle:IsShown() and merchantView.subtitle.text == "<Торговец оружием>", tostring(merchantView.subtitle.text))
cfg.npcTitles = false
tick()
assert(not merchantView.subtitle:IsShown())
cfg.npcTitles = true
function GetGuildInfo(unit) if unit == "target" then return "Гильдия Тестов" end end
units.target.player, units.target.friendly, units.target.class = true, true, "MAGE"
tick()
assert(view.subtitle:IsShown() and view.subtitle.text == "<Гильдия Тестов>", tostring(view.subtitle.text))
units.target.player, units.target.friendly, units.target.class = nil, nil, nil

-- A level line is no title, but its mark in brackets shows the elite dragon on plates without a unit;
-- a title above the level line stays. The player's own level shows no level box, unless the mob is elite.
local beast, keeper, chick = plate("Блестящая вечерница"), plate("Аркил"), plate("Ветроперый птенец")
chick.regions[8]:SetText(units.player.level)
local targetUnit = units.target
beast.regions[8]:SetText(units.player.level)
tooltipLines["unit:0xF130000000000088"] = { "Блестящая вечерница", "Животное 80-го уровня (элита)" }
tooltipLines["unit:0xF130000000000099"] = { "Аркил", "Страж Даларана", "Нежить ??-го уровня (босс)" }
tooltipLines["unit:0xF1300000000000AA"] = { "Ветроперый птенец", "Животное 80-го уровня" }
function NozdorActionNative(command, frame)
    if command ~= "plateguid" then return end
    return frame == merchant and "0xF130000000000077" or frame == beast and "0xF130000000000088"
        or frame == keeper and "0xF130000000000099" or frame == chick and "0xF1300000000000AA" or ""
end
-- Two tooltip scans per plate scan: three new NPCs need two scans, the dragon one more (the mark is read after
-- the dragon is drawn).
tick(); tick(); tick()
local beastView, keeperView = beast.children[3], keeper.children[3]
assert(beastView:IsShown() and not beastView.subtitle:IsShown(), "a level line is not a title")
assert(cfg.npcTitleCache["Блестящая вечерница"] == "" and cfg.npcEliteCache["Блестящая вечерница"] == true)
assert(beastView.dragon:IsShown(), "the elite mark of the level line shows the dragon")
-- An elite keeps its level box at the player's level: the dragon wraps it like the client's ring (46x34 at 14).
local beastLevel = beastView.boxes["wfn-level"]
assert(beastLevel:IsShown() and beastLevel.text.text == tostring(units.player.level), "an elite keeps its level box")
local ring = beastView.dragon
assert(ring.points[1][1] == "CENTER" and ring.points[1][2] == beastLevel and ring.points[1][3] == "CENTER")
assert(math.abs(ring.width / ring.height - 46 / 34) < 0.001 and ring.uv[1] == 0 and ring.uv[2] == 0.578125,
    "the ring keeps the client's cell, not mirrored")
-- In a plate list the ring is cut down to about the bar height (the level box + 4), same shape; out of a list
-- it is the client's 46x34 at a 14 px box.
local wasInList = beastView.inList
beastView.inList = nil
ui.wfn.PlaceDragon(beastView)
local fullRing = ring.height
assert(math.abs(fullRing - 34 * beastLevel:GetHeight() / 14) < 0.001, "full ring out of a list: " .. fullRing)
beastView.inList = true
ui.wfn.PlaceDragon(beastView)
assert(math.abs(ring.height - (beastLevel:GetHeight() + 4)) < 0.001 and ring.height < fullRing
    and math.abs(ring.width / ring.height - 46 / 34) < 0.001, "smaller ring in the list: " .. ring.height)
beastView.inList = wasInList
ui.wfn.PlaceDragon(beastView)
assert(keeperView.subtitle.text == "<Страж Даларана>" and keeperView.dragon:IsShown())
assert(keeperView.boxes["wfn-level"]:IsShown() and keeperView.boxes["wfn-level"].text.text == "23")
local chickView = chick.children[3]
assert(cfg.npcEliteCache["Ветроперый птенец"] == false and not chickView.dragon:IsShown()
    and not chickView.boxes["wfn-level"]:IsShown(), "a normal mob at the player's level shows no level box")
assert(not merchantView.dragon:IsShown() and cfg.npcEliteCache["Brom"] == nil)
-- The target plate draws its own dragon over the client's (hidden) elite icon; without a target the elite
-- plates keep theirs.
for _, frame in ipairs({ a, b, beast, keeper }) do frame.regions[11]:SetSize(64, 32) end
local eliteTarget = ui.wfn.targetView
assert(eliteTarget and tostring(eliteTarget.dragon:GetTexture()):lower():find("elitenameplateicon", 1, true)
    and not eliteTarget.nativeElite:IsShown(), "the target plate has the dragon texture, the client icon hidden")
units.target = nil
tick()
assert(beastView.dragon:IsShown() and keeperView.dragon:IsShown(), "without a target the elite plates keep the dragon")
units.target = targetUnit
tick()
beast:Hide(); keeper:Hide(); merchant:Hide(); chick:Hide()
tick()
NozdorActionNative = nativeQuery

-- With the ForeverUI options core present the module registers a declarative schema instead of a page.
local schema
ui.RegisterOptions = function(id, spec) schema = { id = id, spec = spec } end
ui.wfn.CreateOptions(function() end, cfg)
assert(schema and schema.id == "nameplates" and schema.spec.db() == cfg)
local keys, customs = {}, 0
for _, section in ipairs(schema.spec.sections) do
    for _, opt in ipairs(section.options) do
        if opt[2] and opt[1] ~= "custom" then keys[opt[2]] = opt end
        if opt[1] == "custom" then
            customs = customs + 1
            assert(opt.build(CreateFrame("Frame")) > 0)
        end
    end
end
assert(customs == 1 and keys.plateOffsetY.default == cfg.plateOffsetY and keys.auraTimerAnimation.values[2][1] == "forever")
for _, key in ipairs({ "auraDebuffs", "auraBuffs", "auraMine", "auraOthers", "auraOthersClass", "auraTimerText", "auraTimerFont",
    "auraTimerSize", "auraTimerOutline", "auraTimerColour", "classColourEnemy", "classColourFriend", "friendlyNameOnly", "friendlyNPCNameOnly", "crowdSaver", "crowdThreshold", "edgeFade", "edgeFadeInner", "edgeFadeOuter", "npcTitles", "playerGuilds", "subtitleSize",
    "nameMaxLetters", "nameTextColour", "nameReactionColour", "stackNearestFirst", "stackBehindAlpha",
    "clickWidth", "clickHeight", "clickShowZone", "auraCount", "hideFriendsInCombat",
    "hoverGlow", "hoverGlowStrength", "hoverGlowColour", "hoverAlpha", "hoverScale", "groupNameGlow",
    "groupNameGlowStrength" }) do
    assert(keys[key], "schema option " .. key)
end
-- The harness passes cfg as the defaults table, so only the ranges are checked here.
assert(keys.clickExtendDown and keys.clickExtendDown.min == 0 and keys.clickExtendDown.max == 60 and keys.auraCount.max == 16,
    "the click area below the bar is back in the options (2026-12-02)")
assert(keys.clickMatchBar == nil, "no \"click area = health bar\" option (removed 2026-12-02)")
assert(keys.clickFollowsPlate == nil and keys.verticalSpacing.default == 0.9 and cfg.spacingDefault090)
assert(#keys.auraTimerFont.values() >= 3 and keys.auraOthersClass.depends(function() return true end))
assert(keys.castColourOpen[1] == "color" and keys.nameOutline.values[1][1] == "soft" and keys.targetGlow.default == true)
ui.RegisterOptions = nil

-- Top edge substitutes (2026-12-01): the client hides a plate once the head is over the top of the screen.
do
    local wfn, E = ui.wfn, ui.wfn.topEdge
    assert(E and E.Tick, "the edge module is loaded")
    UnitIsTapped = UnitIsTapped or function() return false end
    UnitIsTappedByPlayer = UnitIsTappedByPlayer or function() return false end
    UnitIsDeadOrGhost = UnitIsDeadOrGhost or function() return false end
    SetRaidTargetIconTexture = SetRaidTargetIconTexture or function(texture, index) texture.raidIndex = index end
    local facing = 1
    GetPlayerFacing = function() return facing end
    CheckInteractDistance = function() return true end
    methods.SetReverse = methods.SetReverse or function(self, value) self.reverse = value end
    methods.SetCooldown = methods.SetCooldown or function(self, start, duration) self.cooldownStart, self.cooldownDuration = start, duration end
    local saved = { target = units.target, rect = WorldFrame.rect, view = wfn.targetView, plates = wfn.visiblePlates,
        combat = inCombat, animation = cfg.auraTimerAnimation, targetScale = cfg.targetScale,
        scanned = wfn.targetScanGUID, matches = wfn.targetMatches }
    cfg.auraTimerAnimation, cfg.targetScale, wfn.targetScanGUID, wfn.targetMatches = "forever", 1, nil, 0
    WorldFrame.rect = { 0, 1600, 900, 0 }
    local function fake(top, x)
        local v = { top = top, x = x, shown = true, auraAbove = 0, infoActive = true }
        function v:GetTop() return self.top end
        function v:GetCenter() return self.x, self.top - 7 end
        function v:GetEffectiveScale() return self.effective or 1 end
        function v:IsShown() return self.shown end
        v.name = { IsShown = function() return true end, GetTop = function() return v.top + 14 end }
        v.raid = { IsShown = function() return false end }
        v.nativeHealth = { GetStatusBarColor = function() return 1, 0, 0 end }
        return v
    end
    units.target = { guid = "TALL", name = "Ветроперка", health = 600, healthMax = 1000, reaction = 2, icon = 8 }
    -- Seen at the top edge: remembered, nothing drawn.
    local tall = fake(870, 420)
    wfn.targetView = tall
    E.Tick(now)
    assert(E.last.guid == "TALL" and E.last.top == 884 and E.last.x == 420 and not (E.target and E.target:IsShown()))
    -- The client hid it: ours comes up in the same frame, on the pixels the real bar stood on, filled from the target.
    wfn.targetView = nil
    tall.shown = false
    E.Tick(now)
    local frame = E.target
    assert(frame and frame:IsShown() and math.abs(frame.points[1][5] + 30) <= 1,
        "at once, bar top where the real bar was (870 under the screen top 900): " .. tostring(frame.points[1][5]))
    tall.shown = true
    assert(frame and frame:IsShown() and frame.health.value == 600 and frame.name.text == "Ветроперка",
        "the target's own plate at the edge")
    assert(frame.points[1][1] == "TOP" and frame.points[1][2] == WorldFrame and frame.points[1][3] == "TOPLEFT"
        and math.abs(frame.points[1][4] - 420) <= 1 and frame.points[1][5] < 0, "pinned under the top edge, same x")
    assert(frame.raid.raidIndex == 8 and frame.raid:IsShown() and frame.raid.width == 28, "raid mark, as large as on the plates")
    -- Health and cast follow every frame while it is up (the driver fills it between looks); since 2026-12-06 the
    -- loss drains as on the plates (the drain itself is checked in the block after this one).
    units.target.health = 300
    E.driver.scripts.OnUpdate(E.driver, 0.01)
    assert(frame.value == 300 and frame.health.value == 600, "health read every frame, the loss drains")
    -- Moves and fades run on E.Animate; a global helper: no new locals in this block (Lua limit of 200).
    function settleEdge() for _ = 1, 80 do ui.wfn.topEdge.Animate(0.05) end end
    -- Threat colours as on the plates: the client's red becomes the plates' red; in combat orange while about to
    -- pull, magenta while the target is on you; off with "Bar colour on threat".
    -- (no new locals here: the test's main chunk is at the Lua limit of 200)
    assert(frame.health.color[1] == 0.82 and frame.health.color[2] == 0.07 and frame.health.color[3] == 0.05,
        "the plates' red")
    inCombat, units.target.threat = true, 1
    E.driver.scripts.OnUpdate(E.driver, 0.01)
    assert(frame.health.color[1] == 1 and frame.health.color[2] == 0.5 and frame.health.color[3] == 0,
        "orange: about to pull")
    units.target.threat = 3
    E.driver.scripts.OnUpdate(E.driver, 0.01)
    assert(frame.health.color[1] == 1 and frame.health.color[2] == 0.15 and frame.health.color[3] == 0.85,
        "magenta: on you")
    cfg.threatColour = false
    E.driver.scripts.OnUpdate(E.driver, 0.01)
    assert(frame.health.color[1] == 0.82, "threat colour off")
    cfg.threatColour, inCombat, units.target.threat = true, false, nil
    -- Debuffs of the target under the bar, with the plate filter and timer; read again on UNIT_AURA.
    units.target.debuffs = { { "poison", 2, now + 9.5, "player" } }
    E.auraEvents.scripts.OnEvent(E.auraEvents, "UNIT_AURA", "target")
    E.driver.scripts.OnUpdate(E.driver, 0.01)
    local debuff = frame.debuffs[1]
    assert(debuff and debuff:IsShown() and debuff.icon.texture == "poison" and debuff.count.text == "2"
        and debuff.time.text == "10", "a debuff under the plate: " .. tostring(debuff and debuff.time.text))
    assert(debuff.cooldown:IsShown() and debuff.cooldown.start == now + 9.5 - 30
        and debuff.cooldown.length == 30, "the cooldown sweep runs over the icon")
    assert(frame.debuffRow.points[1][1] == "TOPLEFT" and frame.debuffRow.points[1][2] == frame
        and frame.debuffRow.points[1][3] == "BOTTOMLEFT" and frame.debuffRow.points[1][5] < 0, "under the bar")
    units.target.debuffs = nil
    E.auraEvents.scripts.OnEvent(E.auraEvents, "UNIT_AURA", "target")
    E.driver.scripts.OnUpdate(E.driver, 0.01)
    assert(not debuff:IsShown(), "gone with the debuff")
    -- The plate settings apply (2026-12-01): buffs after debuffs with "Show buffs", no sweep with "No animation",
    -- the aura row's X offset, the name's letter limit, colour and place, the level box. No new locals here.
    cfg.auraBuffs, cfg.auraTimerAnimation, cfg.auraOffsetX = true, "static", 7
    units.target.buffs = { { "shield", 1, now + 20, "raid1" } }
    E.auraEvents.scripts.OnEvent(E.auraEvents, "UNIT_AURA", "target")
    E.driver.scripts.OnUpdate(E.driver, 0.01)
    assert(frame.debuffs[1]:IsShown() and frame.debuffs[1].icon.texture == "shield", "a buff with Show buffs")
    assert(not frame.debuffs[1].cooldown:IsShown(), "no sweep with No animation")
    assert(frame.debuffRow.points[1][4] == 7, "the aura row's X offset")
    cfg.auraBuffs, cfg.auraTimerAnimation, cfg.auraOffsetX, units.target.buffs = false, "forever", 0, nil
    cfg.nameMaxLetters, cfg.nameTextColour = 4, { 0.5, 0.6, 0.7 }
    wfn.Changed()
    E.driver.scripts.OnUpdate(E.driver, 0.01)
    assert(frame.name.text == "Ветр...", "the letter limit: " .. tostring(frame.name.text))
    assert(frame.name.color[1] == 0.5 and frame.name.color[3] == 0.7, "the name text colour")
    assert(frame.name.points[1][1] == "BOTTOMLEFT" and frame.name.points[1][2] == frame, "the name on the bar")
    cfg.nameMaxLetters, cfg.nameTextColour = 16, { 1, 1, 1 }
    units.target.level = 83
    wfn.Changed()
    E.driver.scripts.OnUpdate(E.driver, 0.01)
    assert(frame.boxes["wfn-level"] and frame.boxes["wfn-level"]:IsShown()
        and frame.boxes["wfn-level"].text.text == "83", "the level box of the plates")
    units.target.level = nil
    -- Always target size: the real plate was small in a crowd's list (0.8, no target enlargement), ours takes the plate
    -- frame's scale times "Target scale".
    -- (the fake view's numbers are in its own units: 1105 x 0.8 puts it at the top edge again)
    wfn.targetView, tall.shown, tall.effective, tall.drawScale, tall.top = tall, true, 0.8, 0.8, 1105
    tall.plate = { GetEffectiveScale = function() return 1 end }
    E.Tick(now)
    wfn.targetView, tall.shown = nil, false
    cfg.targetScale = 1.3
    E.Tick(now)
    assert(frame:IsShown() and math.abs(frame.scale - 1.3) < 0.001, "target size: " .. tostring(frame.scale))
    cfg.targetScale, tall.effective, tall.drawScale, tall.shown, tall.top, tall.plate = 1, nil, nil, true, 870, nil
    wfn.targetView = tall
    E.Tick(now)
    wfn.targetView, tall.shown = nil, false
    E.Tick(now)
    tall.shown = true
    -- After a clear turn the old spot is wrong: the middle of the edge.
    facing = 1 + 0.6
    E.Tick(now)
    assert(math.abs(frame.points[1][4] - 420) <= 1, "after a turn it does not jump (2026-12-06)")
    settleEdge()
    assert(math.abs(frame.points[1][4] - (800 + cfg.plateOffsetX)) <= 1, "middle of the edge after a turn")
    facing = 1
    -- The client shows the real plate again away from ours (ours stood in the middle): ours fades out at once.
    -- (The same spot, LEAVE seconds and then gone at once, is checked in the block after this one.)
    wfn.targetView = tall
    E.Tick(now)
    assert(frame:IsShown() and frame.leaving and not E.TargetUp(), "no gap while the real plate comes back, ours fades")
    now = now + E.LEAVE
    E.Tick(now)
    settleEdge()
    assert(not frame:IsShown(), "the real plate is back")
    -- A plate that vanished away from the edge (behind the camera, out of range) gets no substitute.
    tall.top = 400
    E.Tick(now)
    wfn.targetView = nil
    E.Tick(now)
    assert(not frame:IsShown(), "not at the edge: no substitute")
    -- ...until the player turns away from the target: then ours stands in the middle of the top edge.
    facing = 1 + 0.6
    E.Tick(now)
    assert(frame:IsShown() and math.abs(frame.points[1][4] - (800 + cfg.plateOffsetX)) <= 1, "turned away: in the middle")
    facing = 1
    E.Tick(now)
    assert(not E.TargetUp() and frame.leaving, "facing it again, away from the edge: fades out")
    settleEdge()
    assert(not frame:IsShown(), "faded out: gone")
    -- Picked right after a target whose plate was on screen (2026-12-02): until the next scan wfn.targetView is
    -- still the old target's plate; its spot must not become the new target's (ours then waited for a turn).
    units.target = { guid = "UNSEEN", name = "Высокий", health = 5, healthMax = 10, reaction = 2 }
    wfn.targetView, wfn.targetScanGUID, tall.shown, tall.top = tall, "TALL", true, 400
    E.Tick(now)
    assert(E.last.guid == nil and not frame:IsShown(), "the old target's plate is not taken for the new one")
    wfn.targetView, wfn.targetScanGUID = nil, "UNSEEN"
    -- Picked while its plate was already over the edge: never seen, so ours stands in the middle of the edge,
    -- at any distance, whichever way the player faces.
    units.target = { guid = "UNSEEN", name = "Высокий", health = 5, healthMax = 10, reaction = 2 }
    wfn.targetView = nil
    E.Tick(now)
    assert(not frame:IsShown(), "not in the moment before the scan finds the new target's plate")
    -- A bright namesake stamped with another unit's GUID: the scan does not take it for TARGET_SETTLE, it may be
    -- the real plate, so ours waits SETTLE_WAIT.
    wfn.visiblePlates = { namesake = { IsShown = function() return true end, identityGUID = "OTHER",
        plate = { GetAlpha = function() return 1 end }, nativeName = { GetText = function() return "Высокий" end } } }
    now = now + E.UNSEEN_WAIT + 0.01
    E.Tick(now)
    assert(not frame:IsShown(), "not at once while a bright namesake stamped as another unit is on screen")
    -- A pack of namesakes (wolves, 2026-12-02): two bright plates with the name, one is likely the real one; only
    -- dim ones after the settle wait, the target has no plate on screen and ours comes up without a turn.
    wfn.targetMatches, now = 2, now + E.SETTLE_WAIT
    E.Tick(now)
    assert(not frame:IsShown(), "two bright namesakes: ours waits")
    wfn.targetMatches = 0
    E.Tick(now)
    assert(frame:IsShown() and math.abs(frame.points[1][4] - (800 + cfg.plateOffsetX)) <= 1 and frame.name.text == "Высокий",
        "a never-seen target gets ours in the middle of the edge, dim namesakes on screen")
    wfn.targetMatches = 2
    E.Tick(now)
    assert(not E.TargetUp(), "two bright namesakes appear: ours steps aside (fades out)")
    wfn.targetMatches = 0
    E.Tick(now)
    assert(frame:IsShown(), "back once they are dim")
    facing = 1 + 0.6
    wfn.visiblePlates = { namesake = { IsShown = function() return true end,
        nativeName = { GetText = function() return "Высокий" end } } }
    E.Tick(now)
    assert(frame:IsShown() and math.abs(frame.points[1][4] - (800 + cfg.plateOffsetX)) <= 1,
        "turned away: still in the middle, a namesake on screen does not matter then")
    facing = 1
    -- Only dim namesakes (other wolves of the pack): no settle wait, ours after UNSEEN_WAIT.
    wfn.visiblePlates = { namesake = { IsShown = function() return true end, identityGUID = "OTHER",
        plate = { GetAlpha = function() return 0.5 end }, nativeName = { GetText = function() return "Высокий" end } } }
    E.pickedGUID = nil
    E.Tick(now)
    assert(not frame:IsShown(), "picked again: waits")
    now = now + E.UNSEEN_WAIT + 0.01
    E.Tick(now)
    assert(frame:IsShown(), "dim namesakes only: ours after UNSEEN_WAIT")
    wfn.visiblePlates = {}
    -- A friendly target never gets ours (the user's choice, 2026-12-01).
    units.target.friendly = true
    E.Tick(now)
    assert(not frame:IsShown(), "no plate of ours for a friendly target")
    units.target.friendly = nil
    E.pickedGUID = nil
    E.Tick(now)
    now = now + E.UNSEEN_WAIT + 0.01
    E.Tick(now)
    assert(frame:IsShown(), "hostile again: back")
    -- Far away (no distance limit since 2026-12-01): a newly picked one still gets it after the wait.
    CheckInteractDistance = function() return false end
    E.pickedGUID = nil
    E.Tick(now)
    now = now + E.UNSEEN_WAIT + 0.01
    E.Tick(now)
    assert(frame:IsShown(), "no distance limit")
    CheckInteractDistance = function() return true end
    -- Another target: the old one is forgotten (and the new one waits).
    units.target = { guid = "OTHER", name = "Other", health = 1, healthMax = 1, reaction = 2 }
    E.Tick(now)
    assert(E.last.guid == nil and not frame:IsShown())
    -- The pack: in combat a hostile plate that vanished at the edge leaves a marker; it goes when the mob dies.
    inCombat = true
    units.target = nil
    local mob = fake(876, 300)
    mob.identityGUID, mob.identityName = "MOB1", "Мотылёк"
    wfn.visiblePlates = { mobPlate = mob }
    E.Tick(now)
    assert(next(E.markers) == nil, "a shown plate needs no marker")
    wfn.visiblePlates = {}
    E.Tick(now)
    local marker = E.markers.MOB1
    assert(marker and marker:IsShown() and marker.text.text == "Мотылёк", "marker at the edge")
    assert(E.listening, "deaths are watched while markers are up")
    E.events.scripts.OnEvent(E.events, "COMBAT_LOG_EVENT_UNFILTERED", 0, "UNIT_DIED", nil, nil, 0, "MOB1", "Мотылёк")
    assert(E.markers.MOB1 == nil and marker.leaving and E.fading[marker], "a dead mob leaves no marker (it fades)")
    settleEdge()
    assert(not marker:IsShown() and not E.fading[marker], "faded out and back in the pool")
    wfn.visiblePlates = { mobPlate = mob }
    E.Tick(now)
    wfn.visiblePlates = {}
    E.Tick(now)
    assert(E.markers.MOB1)
    E.driver.scripts.OnEvent(E.driver, "PLAYER_REGEN_ENABLED")
    assert(next(E.markers) == nil and not E.listening, "markers go after combat")
    -- Turned off: nothing.
    cfg.edgeMarkers = false
    wfn.visiblePlates = { mobPlate = mob }
    E.Tick(now)
    wfn.visiblePlates = {}
    E.Tick(now)
    assert(next(E.markers) == nil, "markers off")
    settleEdge()
    assert(next(E.fading) == nil and not E.animating, "nothing moves: no animation step")
    cfg.edgeMarkers = true
    units.target, WorldFrame.rect, wfn.targetView, wfn.visiblePlates, inCombat =
        saved.target, saved.rect, saved.view, saved.plates, saved.combat
    cfg.auraTimerAnimation, cfg.targetScale, wfn.targetScanGUID = saved.animation, saved.targetScale, saved.scanned
    wfn.targetMatches = saved.matches
    settleEdge()
end

-- Top edge motion (2026-12-06): the edge plates move like the plates. The client's bar colour, the health draining
-- on through both handovers, the slide to the middle, fades in and out, the markers closing up, no step at rest.
-- A function of its own: the main chunk is at the Lua limit of 200 locals.
;(function()
    local wfn, E = ui.wfn, ui.wfn.topEdge
    local saved = { target = units.target, rect = WorldFrame.rect, view = wfn.targetView, plates = wfn.visiblePlates,
        combat = inCombat, targetScale = cfg.targetScale, targetAlpha = cfg.targetAlpha, dead = UnitIsDeadOrGhost,
        facing = GetPlayerFacing, scanned = wfn.targetScanGUID, matches = wfn.targetMatches }
    local facing = 1
    GetPlayerFacing = function() return facing end
    UnitIsDeadOrGhost = function(unit) return units[unit] and units[unit].dead or false end
    cfg.targetScale, cfg.targetAlpha, wfn.targetScanGUID, wfn.targetMatches = 1, 0.8, nil, 0
    WorldFrame.rect = { 0, 1600, 900, 0 }
    local function fake(top, x, r, g, b)
        local v = { top = top, x = x, shown = true, auraAbove = 0, infoActive = true, low = 0, high = 1000 }
        function v:GetTop() return self.top end
        function v:GetCenter() return self.x, self.top - 7 end
        function v:GetEffectiveScale() return 1 end
        function v:IsShown() return self.shown end
        v.name = { IsShown = function() return true end, GetTop = function() return v.top + 14 end }
        v.raid = { IsShown = function() return false end }
        v.nativeHealth = { GetStatusBarColor = function() return r or 1, g or 0, b or 0 end }
        v.health = { SetValue = function(self, value) self.value = value end }
        return v
    end
    local function settle(steps) for _ = 1, steps or 80 do E.Animate(0.05) end end
    local function drain(steps)
        for _ = 1, steps do tick() end
        wfn.targetScanGUID, wfn.targetMatches = nil, 0
    end
    wfn.visiblePlates = {}
    units.target = { guid = "EDGE2", name = "Скальный змей", health = 500, healthMax = 1000, reaction = 2 }
    -- Seen at the top edge in the client's own (not the stock) colour, its bar still draining from 800 to 500.
    local real = fake(870, 420, 0.9, 0.2, 0.1)
    real.value, real.shownValue = 500, 800
    wfn.targetView = real
    E.Tick(now)
    wfn.targetView, real.shown = nil, false
    E.Tick(now)
    local frame = E.target
    assert(E.TargetUp() and frame.drawAlpha == 0.8 and frame.alpha == 0.8, "in place of the real plate: at once, at the target alpha")
    assert(frame.health.color[1] == 0.9 and frame.health.color[2] == 0.2 and frame.health.color[3] == 0.1,
        "the client's colour of this plate, as on the plates")
    -- Health: ours drains on from where the real bar was.
    assert(frame.value == 500 and frame.health.value == 800, "the drawn health is carried over: " .. tostring(frame.health.value))
    drain(1)
    local mid = frame.health.value
    assert(mid < 800 and mid > 500, "drains smoothly: " .. tostring(mid))
    drain(60)
    assert(frame.health.value == 500, "the drain ends on the value")
    units.target.health = 900
    E.driver.scripts.OnUpdate(E.driver, 0.01)
    assert(frame.health.value == 900, "a gain is drawn at once")
    units.target.health = 600
    E.driver.scripts.OnUpdate(E.driver, 0.01)
    assert(frame.health.value == 900 and frame.value == 600, "a loss drains")
    -- Threat goes on top of the client's colour.
    inCombat, units.target.threat = true, 3
    E.driver.scripts.OnUpdate(E.driver, 0.01)
    assert(frame.health.color[1] == 1 and frame.health.color[2] == 0.15, "threat over the client's colour")
    inCombat, units.target.threat = false, nil
    -- The real plate comes back on our spot: its bar drains on from ours; ours goes after LEAVE, at once.
    real.shown, real.value, real.shownValue = true, 600, 600
    wfn.targetView = real
    E.Tick(now)
    assert(real.shownValue == 900 and real.health.value == 900, "the real bar takes over ours: " .. tostring(real.shownValue))
    assert(E.TargetUp(), "ours stays while the client may blink the real one")
    now = now + E.LEAVE
    E.Tick(now)
    assert(not frame:IsShown() and not frame.leaving, "the same spot: gone at once, no fade")
    drain(60)
    wfn.targetView = real
    E.Tick(now)
    -- Gone again, then the player turns: ours slides to the middle on whole pixels instead of jumping.
    wfn.targetView, real.shown = nil, false
    E.Tick(now)
    assert(E.TargetUp() and math.abs(frame.points[1][4] - 420) <= 1)
    facing = 1.6
    E.Tick(now)
    assert(math.abs(frame.points[1][4] - 420) <= 1 and E.animating, "no jump")
    E.Animate(0.05)
    local x, pixel = frame.points[1][4], frame.pixel
    local middle = 800 + cfg.plateOffsetX
    assert(middle > 440 and x > 421 and x < middle - 1, "on its way: " .. tostring(x) .. " to " .. middle)
    assert(math.abs(x / pixel - math.floor(x / pixel + 0.5)) < 1e-6, "on whole pixels")
    settle()
    assert(math.abs(frame.points[1][4] - (800 + cfg.plateOffsetX)) <= 1 and not E.animating, "in the middle, at rest")
    -- Death: ours fades out, its data stands still meanwhile.
    units.target.dead, units.target.health = true, 0
    E.Tick(now)
    assert(frame:IsShown() and frame.leaving and not E.TargetUp(), "a dead target fades out")
    E.driver.scripts.OnUpdate(E.driver, 0.01)
    assert(frame.value == 600 and frame.drawAlpha < 0.8 and frame.drawAlpha > 0, "frozen while it fades: " .. tostring(frame.drawAlpha))
    settle()
    assert(not frame:IsShown() and not E.animating, "faded out")
    -- A never-seen target in the middle fades in; another target cuts a fading plate at once.
    units.target = { guid = "EDGE3", name = "Гарпия", health = 50, healthMax = 100, reaction = 2 }
    facing = 1
    E.Tick(now)
    now = now + E.UNSEEN_WAIT + 0.01
    E.Tick(now)
    assert(frame:IsShown() and frame.drawAlpha == 0 and math.abs(frame.points[1][4] - (800 + cfg.plateOffsetX)) <= 1,
        "a never-seen target starts transparent in the middle")
    E.Animate(0.05)
    assert(frame.drawAlpha > 0 and frame.drawAlpha < 0.8, "fades in")
    settle()
    assert(frame.drawAlpha == 0.8, "to the target alpha")
    units.target.dead = true
    E.Tick(now)
    assert(frame.leaving)
    units.target = { guid = "EDGE4", name = "Другой", health = 1, healthMax = 1, reaction = 2 }
    E.Tick(now)
    assert(not frame:IsShown() and not frame.leaving, "a new target: the old plate goes at once")
    units.target = nil
    E.Tick(now)
    settle()
    -- Markers: a new one fades in on its spot; when one goes, the other slides up a row instead of jumping.
    inCombat = true
    local a, b = fake(876, 300), fake(876, 330)
    a.identityGUID, a.identityName, b.identityGUID, b.identityName = "MOBA", "Волк", "MOBB", "Волчица"
    wfn.visiblePlates = { a = a, b = b }
    E.Tick(now)
    wfn.visiblePlates = {}
    E.Tick(now)
    local ma, mb = E.markers.MOBA, E.markers.MOBB
    assert(ma and mb and ma:IsShown() and mb:IsShown() and ma.drawAlpha == 0 and mb.drawAlpha == 0, "markers start transparent")
    local rowY = mb.points[1][5]
    assert(rowY < ma.points[1][5], "the second one a row lower")
    E.Animate(0.05)
    assert(ma.drawAlpha > 0 and ma.drawAlpha < 1 and mb.points[1][5] == rowY, "fade in on their spot")
    settle()
    assert(ma.drawAlpha == 1 and not E.animating)
    E.events.scripts.OnEvent(E.events, "COMBAT_LOG_EVENT_UNFILTERED", 0, "UNIT_DIED", nil, nil, 0, "MOBA", "Волк")
    E.Tick(now)
    assert(ma.leaving and E.fading[ma] and mb.points[1][5] == rowY, "the dead one fades, the other has not jumped")
    E.Animate(0.05)
    assert(mb.points[1][5] > rowY and mb.points[1][5] < ma.points[1][5], "slides up: " .. tostring(mb.points[1][5]))
    settle()
    assert(math.abs(mb.points[1][5] - ma.points[1][5]) < 1e-6 and not ma:IsShown() and not E.fading[ma],
        "up on the first row; the dead one back in the pool")
    -- At rest no animation step runs.
    E.ClearMarkers()
    settle()
    local steps, animate = 0, E.Animate
    E.Animate = function(...) steps = steps + 1; return animate(...) end
    for _ = 1, 5 do E.driver.scripts.OnUpdate(E.driver, 0.02) end
    E.Animate = animate
    assert(steps == 0 and not E.animating, "nothing moves: no step")
    units.target, WorldFrame.rect, wfn.targetView, wfn.visiblePlates, inCombat =
        saved.target, saved.rect, saved.view, saved.plates, saved.combat
    cfg.targetScale, cfg.targetAlpha, UnitIsDeadOrGhost, GetPlayerFacing = saved.targetScale, saved.targetAlpha, saved.dead, saved.facing
    wfn.targetScanGUID, wfn.targetMatches = saved.scanned, saved.matches
end)()

-- A pack of same-named mobs (2026-12-02): plates find their GUID from the target only when it is safe, and one
-- GUID is never on two plates, so combat text goes to the mob that was hit.
do
    local wfn = ui.wfn
    local saved = { target = units.target, mouseover = units.mouseover, focus = mouseFocus }
    units.mouseover, mouseFocus = nil, nil
    local c, d = plate("Волк"), plate("Волк")
    c:SetAlpha(1); d:SetAlpha(0.5)
    units.target = { guid = "WOLF1", name = "Волк", level = 23 }
    for _ = 1, 3 do tick() end
    local cv, dv = c.children[3], d.children[3]
    assert(cv.identityGUID == "WOLF1" and dv.identityGUID == nil, "the target plate takes the target's GUID")
    -- Tab to the other wolf: the client dims the old plate a scan late.
    units.target = { guid = "WOLF2", name = "Волк", level = 23 }
    tick()
    assert(cv.identityGUID == "WOLF1" and dv.identityGUID == nil, "the old plate does not take the new target's GUID")
    c:SetAlpha(0.5); d:SetAlpha(1)
    tick()
    assert(cv.identityGUID == "WOLF1" and dv.identityGUID == "WOLF2", "the new target plate takes it once dimmed")
    assert(wfn.FindCombatTextAnchor("WOLF1", "Волк") == cv and wfn.FindCombatTextAnchor("WOLF2", "Волк") == dv)
    -- A wrong stamp left on a plate leaves it as soon as the right plate takes the GUID.
    cv.identityGUID, dv.identityGUID = "WOLF2", nil
    tick()
    assert(dv.identityGUID == "WOLF2" and cv.identityGUID == nil, "one GUID, one plate")
    assert(wfn.FindCombatTextAnchor("WOLF2", "Волк") == dv)
    -- The settle window ends: a plate holding another GUID can be the target again if it stays bright.
    units.target = { guid = "WOLF3", name = "Волк", level = 23 }
    tick()
    assert(dv.identityGUID == "WOLF2", "within the window")
    now = now + wfn.TARGET_SETTLE + 0.01
    tick()
    assert(dv.identityGUID == "WOLF3", "after the window the bright plate is the target")
    c:Hide(); d:Hide()
    for _ = 1, 3 do tick() end
    units.target, units.mouseover, mouseFocus = saved.target, saved.mouseover, saved.focus
end

conflict, driver = true, nil
assert(loadfile("ForeverUI_Nameplates.lua"))("ForeverUI", ui)
driver.scripts.OnEvent(driver, "PLAYER_LOGIN")
assert(driver.scripts.OnUpdate == nil)
print("Nameplates OK: embedded options, media previews and live selection, CVars, boxes, cast, filters, threat, auras, recycling")
