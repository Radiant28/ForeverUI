-- Combat text zones, mana colour and "only on units". Run from the addon root (see INDEX.md).
local function object(name)
    local o = { name = name, points = {}, scale = 1, alpha = 1, shown = true, scripts = {}, texts = {} }
    function o:GetName() return self.name end
    function o:SetSize() end function o:SetWidth() end function o:SetHeight() end
    function o:SetFrameStrata() end function o:RegisterEvent() end function o:UnregisterEvent() end
    function o:SetScript(n, fn) self.scripts[n] = fn end
    function o:SetPoint(...) self.points[#self.points + 1] = { ... } end
    function o:ClearAllPoints() self.points = {} end
    function o:SetScale(v) self.scale = v end function o:GetScale() return self.scale end
    function o:SetAlpha(v) self.alpha = v end
    function o:Show() self.shown = true end function o:Hide() self.shown = false end
    function o:IsVisible() return self.shown end
    function o:CreateTexture() return object() end
    function o:CreateFontString() return object() end
    function o:SetTexture() end function o:SetTexCoord() end
    function o:SetFont() return true end function o:SetShadowColor() end function o:SetShadowOffset() end
    function o:SetTextColor(r, g, b) self.color = { r, g, b } end
    function o:SetText(t) self.text = t end
    return o
end
local frames = {}
UIParent = object("UIParent")
function CreateFrame(_, name)
    local f = object(name)
    if name then frames[name] = f end
    return f
end
function IsAddOnLoaded() return false end
function SetCVar() end
function UnitGUID(unit) return unit == "player" and "P" or nil end
function UnitExists() return false end
function GetSpellInfo() return "spell", nil, "Interface\\Icons\\X" end
function GetInventoryItemTexture() end
COMBATLOG_OBJECT_AFFILIATION_MINE = 1
local settings = { editLayout = {} }
local plate, asked
local registered = {}
local ui = { russian = false, Settings = function() return settings end,
    MediaPath = function() return "font.ttf" end, OpenOptions = function() end,
    wfn = { FindCombatTextAnchor = function(guid, name) asked = { guid, name }; return plate end },
    RegisterEditFrame = function(frame, label, category) registered[frame:GetName()] = { label, category } end }
SlashCmdList = {}
assert(loadfile("CombatText.lua"))("ForeverUI", ui)
local driver = frames.ForeverUICombatText
assert(driver, "driver frame")
driver.scripts.OnEvent(driver, "PLAYER_LOGIN")

assert(registered.ForeverUICombatTextOutgoing and registered.ForeverUICombatTextIncoming, "zones in Edit Mode")
local db = settings.combatText
assert(db.colorMana[3] == 1 and db.colorMana[1] < db.colorMana[3], "mana colour is blue")

local logTime = 0
local function fire(event, ...)
    driver.scripts.OnEvent(driver, "COMBAT_LOG_EVENT_UNFILTERED", logTime, event, ...)
end

-- mana restored to the player: incoming zone, blue
fire("SPELL_ENERGIZE", "X", "Caster", 0, "P", "Me", 0, 1234, "Replenish", 8, 500, 0)
assert(driver.scripts.OnUpdate, "text spawned")
db.showMana = false
fire("SPELL_ENERGIZE", "X", "Caster", 0, "P", "Me", 0, 1234, "Replenish", 8, 500, 0)

-- outgoing without a plate: shown on the screen zone unless "only on units"
db.showMana, db.onlyOnUnits = true, false
driver.scripts.OnUpdate = nil
fire("SPELL_DAMAGE", "P", "Me", 0, "T", "Target", 0, 1, "Bolt", 4, 100, 0, 4, 0, 0, 0)
assert(driver.scripts.OnUpdate, "screen text shown")
driver.scripts.OnUpdate = nil
db.onlyOnUnits = true
fire("SPELL_DAMAGE", "P", "Me", 0, "T", "Target", 0, 1, "Bolt", 4, 100, 0, 4, 0, 0, 0)
assert(not driver.scripts.OnUpdate, "dropped when only on units and no plate")
plate = object(); plate.identityName = "Target"
fire("SPELL_DAMAGE", "P", "Me", 0, "T", "Target", 0, 1, "Bolt", 4, 100, 0, 4, 0, 0, 0)
assert(driver.scripts.OnUpdate, "still shown on a plate")
assert(asked[1] == "T" and asked[2] == "Target", "a unique name may find its plate")

-- A pack of same-named mobs: the name no longer picks a plate, only the GUID does (2026-12-02).
local wolf1, wolf2 = "0xF130001234000001", "0xF130001234000002"
fire("SPELL_DAMAGE", "P", "Me", 0, wolf1, "Wolf", 0, 1, "Bolt", 4, 100, 0, 4, 0, 0, 0)
assert(asked[1] == wolf1 and asked[2] == "Wolf", "one wolf so far: the name still helps")
logTime = 5
fire("SWING_DAMAGE", wolf2, "Wolf", 0, "P", "Me", 0, 50, 0, 1, 0, 0, 0)
fire("SPELL_DAMAGE", "P", "Me", 0, wolf1, "Wolf", 0, 1, "Bolt", 4, 100, 0, 4, 0, 0, 0)
assert(asked[1] == wolf1 and asked[2] == nil, "another wolf in the log: GUID only")
logTime = 5 + 21
fire("SPELL_DAMAGE", "P", "Me", 0, wolf1, "Wolf", 0, 1, "Bolt", 4, 100, 0, 4, 0, 0, 0)
assert(asked[2] == "Wolf", "the other wolf is forgotten after the window")
-- Players have unique names: never treated as a pack.
fire("SPELL_DAMAGE", "P", "Me", 0, "0x0000000000000011", "Ann", 0, 1, "Bolt", 4, 100, 0, 4, 0, 0, 0)
fire("SPELL_DAMAGE", "P", "Me", 0, "0x0000000000000012", "Ann", 0, 1, "Bolt", 4, 100, 0, 4, 0, 0, 0)
assert(asked[2] == "Ann", "players keep the name")
logTime = 0

-- a moved zone keeps its saved position when offsets are applied
settings.editLayout.ForeverUICombatTextOutgoing = { position = { -10, -10 } }
local outgoing = frames.ForeverUICombatTextOutgoing
outgoing.points = { { "TOPRIGHT", UIParent, "TOPRIGHT", -10, -10 } }
ui.CombatText.Apply()
assert(outgoing.points[1][1] == "TOPRIGHT", "Apply must not override a moved zone")
settings.editLayout.ForeverUICombatTextOutgoing = nil
ui.CombatText.Apply()
assert(outgoing.points[1][1] == "CENTER", "default position without a saved one")
print("CombatText OK")
