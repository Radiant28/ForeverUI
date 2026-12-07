-- Micro menu (MicroMenu.lua) on mocks: in Retail the Store and Adventure Guide buttons get the flat icons of
-- Retail-MicroExtra (also when the client re-sets the store textures later), Classic gives the colour icons back.
-- Run from the addon root (see INDEX.md).
local noop = function() end
local P = {}
P.__index = function(_, k)
    if P[k] then return P[k] end
    if type(k) == "string" and k:match("^%u") then return noop end
end
local function new(name, parent)
    local o = setmetatable({ name = name, parent = parent, points = {}, w = 28, h = 58, alpha = 1, shown = true,
        insets = { 0, 0, 18, 0 } }, P)
    if name then _G[name] = o end
    return o
end
function P:SetPoint(...) self.points[#self.points + 1] = { ... } end
function P:ClearAllPoints() self.points = {} end
function P:GetPoint(i) local p = self.points[i or 1]; if p then return unpack(p, 1, 5) end end
function P:GetNumPoints() return #self.points end
function P:SetAllPoints(r) self.points = { { "ALL", r } } end
function P:SetSize(w, h) self.w, self.h = w, h end
function P:GetSize() return self.w, self.h end
function P:GetName() return self.name end
function P:GetParent() return self.parent end
function P:SetAlpha(a) self.alpha = a end
function P:SetTexture(t) self.texture = t end
function P:GetTexture() return self.texture end
function P:SetTexCoord(...) self.coords = { ... } end
function P:SetDesaturated(d) self.desaturated = d and true or false end
function P:SetVertexColor(...) self.color = { ... } end
function P:GetHitRectInsets() return unpack(self.insets) end
function P:SetHitRectInsets(...) self.insets = { ... } end
function P:CreateTexture() return new(nil, self) end
function P:SetScript(n, fn) self.scripts = rawget(self, "scripts") or {}; self.scripts[n] = fn end
function P:RegisterEvent() end
function P:UnregisterEvent() end
function P:SetHighlightTexture(t) self.highlight = t end
for _, state in ipairs({ "Normal", "Pushed", "Disabled" }) do
    P["Set" .. state .. "Texture"] = function(self, path)
        local key = state:lower()
        self[key] = rawget(self, key) or new(nil, self)
        self[key].texture = path
    end
    P["Get" .. state .. "Texture"] = function(self) return rawget(self, state:lower()) end
end
function CreateFrame(_, name, parent) return new(name, parent) end
function hooksecurefunc(object, method, fn)
    local old = object[method]
    object[method] = function(...) old(...); fn(...) end
end
function InCombatLockdown() return false end
function UnitFactionGroup() return "Alliance" end
SlashCmdList = {}

local settings = { barLayout = "classic" }
local ui = { Settings = function() return settings end, ApplySlotEdge = noop }
UIParent = new("UIParent")
local names = { "Character", "Spellbook", "Talent", "Achievement", "QuestLog", "Socials", "PVP", "LFD",
    "EncounterJournal", "MainMenu", "Help" }
for index, name in ipairs(names) do
    local button = new(name .. "MicroButton", UIParent)
    if index > 1 then button:SetPoint("BOTTOMLEFT", _G[names[index - 1] .. "MicroButton"], "BOTTOMRIGHT", -3, 0) end
end

-- Dead zone: the main menu button carries the client's latency bar frame (mouse on, no scripts); a child with its
-- own OnEnter keeps the mouse.
function P:GetChildren() return unpack(rawget(self, "children") or {}) end
function P:IsMouseEnabled() return self.mouse == true end
function P:EnableMouse(on) self.mouse = on and true or false end
function P:GetScript(n) local s = rawget(self, "scripts"); return s and s[n] end
function P:GetObjectType() return "Frame" end
local perf = new("MainMenuBarPerformanceBarFrame", MainMenuMicroButton)
perf.mouse = true
local tipped = new(nil, MainMenuMicroButton)
tipped.mouse = true
tipped:SetScript("OnEnter", noop)
MainMenuMicroButton.children = { perf, tipped }

local login
local frames = {}
local create = CreateFrame
function CreateFrame(...) local f = create(...); frames[#frames + 1] = f; return f end
assert(loadfile("MicroMenu.lua"))("ForeverUI", ui)
frames[1].scripts.OnEvent(frames[1], "PLAYER_LOGIN")
local watch = frames[2]
assert(perf.mouse == false, "latency bar frame lets the hover through to the main menu button")
assert(tipped.mouse == true, "a child with its own OnEnter keeps the mouse")

-- The Store button appears later (client patch) and is picked up by the watcher.
local store = new("StoreMicroButton", UIParent)
store:SetPoint("BOTTOMLEFT", HelpMicroButton, "BOTTOMRIGHT", -3, 0)
watch.scripts.OnUpdate(watch, 1.1)

local extra = "Retail%-MicroExtra"
settings.barLayout = "retail"
ui.MicroMenu.ApplyLayout()
for _, button in ipairs({ StoreMicroButton, EncounterJournalMicroButton }) do
    local normal = button:GetNormalTexture()
    assert(normal.texture:find(extra), button.name .. ": flat Retail icon")
    assert(not normal.desaturated, button.name .. ": not a desaturated colour icon")
    assert(button.w == 24 and button.h == 32, button.name .. ": Retail size")
    assert(button.highlight.texture:find(extra), button.name .. ": Retail mouse-over")
end
local store1 = StoreMicroButton:GetNormalTexture().coords
assert(store1[3] == 1 / 128 and store1[4] == 53 / 128, "store: first row of the extra sheet")
local guide = EncounterJournalMicroButton:GetPushedTexture().coords
assert(guide[1] == 81 / 256 and guide[3] == 55 / 128, "adventure guide: pressed cell, second row")
-- The client re-sets the store texture later: it stays the Retail icon.
StoreMicroButton:SetNormalTexture("Interface\\Store\\Stock")
assert(StoreMicroButton:GetNormalTexture().texture:find(extra), "late client texture replaced in Retail")
-- Spacing: 4 px chained after the Help button.
local _, relative, _, x = StoreMicroButton:GetPoint(1)
assert(relative == HelpMicroButton and x == 4, "store chained with the Retail spacing")

settings.barLayout = "classic"
ui.MicroMenu.ApplyLayout()
assert(StoreMicroButton:GetNormalTexture().texture:find("Micro%-Color"), "Classic colour icon back")
StoreMicroButton:SetNormalTexture("Interface\\Store\\Stock")
assert(StoreMicroButton:GetNormalTexture().texture:find("Micro%-Color"), "late client texture in Classic")
assert(EncounterJournalMicroButton.w == 28, "Classic size back")
-- Classic spacing: measured between the visible plates (24.47 px of the 27 px plate); 0 = plates touch.
local plate = 27 * 58 / 64
_, relative, _, x = StoreMicroButton:GetPoint(1)
assert(relative == HelpMicroButton and math.abs(x - (plate - 28)) < 1e-6, "Classic plates touch by default")
-- The spacing is fixed now (the sliders are gone, 2026-12-07): an old saved gap changes nothing.
settings.microGapClassic = 2
ui.MicroMenu.ApplyLayout()
_, _, _, x = SpellbookMicroButton:GetPoint(1)
assert(math.abs(x - (plate - 28)) < 1e-6, "Classic gap fixed: an old saved value is ignored")
assert(CharacterMicroButton:GetNumPoints() == 0, "the first button is left to Edit Mode")

-- Size: fixed 110 % written into the micro menu's Edit Mode entry on every login; old keys dropped.
assert(settings.editLayout.CharacterMicroButton.scale == 1.1, "110 % at login")
assert(settings.microScale105 == nil and settings.microScale110 == nil and settings.microSpacing == nil,
    "old size and spacing keys dropped")
settings.editLayout.CharacterMicroButton.scale = 1.5
ui.MicroMenu.ApplyScale()
assert(settings.editLayout.CharacterMicroButton.scale == 1.1, "a changed scale goes back to 110 %")

-- Edit Mode scales the first button a frame after login (or the client moves it back): the row is centred again
-- on the next frame, after combat if needed; the row's own move does not queue another pass.
local recentre = ui.MicroMenu.recentre
local centred, realCentre = 0, ui.MicroMenu.Centre
ui.MicroMenu.Centre = function() centred = centred + 1 end
recentre.scripts.OnUpdate = nil
CharacterMicroButton:SetScale(1.05)
assert(recentre.scripts.OnUpdate, "scale queues a centring pass")
recentre.scripts.OnUpdate(recentre, 0)
assert(centred == 1 and not recentre.scripts.OnUpdate, "centred once on the next frame")
CharacterMicroButton:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 552, 2)
local combat = true
InCombatLockdown = function() return combat end
recentre.scripts.OnUpdate(recentre, 0)
assert(centred == 1, "not in combat")
combat = false
recentre.scripts.OnEvent(recentre, "PLAYER_REGEN_ENABLED")
recentre.scripts.OnUpdate(recentre, 0)
assert(centred == 2, "centred after combat")
ui.MicroMenu.centring = true
CharacterMicroButton:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 560, 2)
assert(not recentre.scripts.OnUpdate, "own move queues nothing")
ui.MicroMenu.centring = false
ui.MicroMenu.Centre = realCentre

-- Centre with geometry: 12 buttons 28 px wide every 25 px from the first button's x; the page number ends at 100,
-- the bags start at 500. The row's centre lands one screen pixel (768 / 1080) left of 300, the first button one
-- pixel below its client y, and repeated passes or a client reset do not add the nudge twice.
local pixel = 768 / 1080
function GetCVar(name) if name == "gxResolution" then return "1920x1080" end end
function P:IsShown() return self.shown end
function P:GetEffectiveScale() return 1 end
local order = {}
for index, name in ipairs(names) do order[_G[name .. "MicroButton"]] = index end
order[StoreMicroButton] = #names + 1
local function firstX() local p = CharacterMicroButton.points[1]; return p and p[4] or 0 end
function P:GetLeft() local i = order[self]; if i then return firstX() + (i - 1) * 25 end end
function P:GetRight() local i = order[self]; if i then return firstX() + (i - 1) * 25 + 28 end end
MainMenuBarPageNumber = { GetRight = function() return 100 end, GetEffectiveScale = function() return 1 end }
CharacterBag3Slot = { GetLeft = function() return 500 end, GetEffectiveScale = function() return 1 end }
local function rowCentre() return (CharacterMicroButton:GetLeft() + StoreMicroButton:GetRight()) / 2 end
CharacterMicroButton:ClearAllPoints()
CharacterMicroButton:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 552, 2)
for _ = 1, 3 do
    ui.MicroMenu.Centre()
    assert(math.abs(rowCentre() - (300 - 2 * pixel)) < 1e-6, "row two pixels left of the centre")
    local _, _, _, _, y = CharacterMicroButton:GetPoint(1)
    assert(CharacterMicroButton:GetNumPoints() == 1 and math.abs(y - (2 - pixel)) < 1e-6, "one pixel down, once")
end
CharacterMicroButton:ClearAllPoints()
CharacterMicroButton:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 552, 2)
ui.MicroMenu.Centre()
local _, _, _, _, resetY = CharacterMicroButton:GetPoint(1)
assert(math.abs(rowCentre() - (300 - 2 * pixel)) < 1e-6 and math.abs(resetY - (2 - pixel)) < 1e-6,
    "client reset: nudged again from the new point")

print("MicroMenu OK: Retail Store and Adventure Guide icons, late store texture, spacing, Classic restore, fixed Classic gap, fixed 110 %, re-centre after scale, 2 px left, 1 px down, no dead zone on the main menu button")
