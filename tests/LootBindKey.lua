-- Space accepts the "becomes soulbound" dialog (LootBindKey.lua) on mocks: override binding on the dialog's own
-- Button1 while LOOT_BIND is shown, "Space" label, other dialogs untouched, combat, the settings toggle.
local forbidden = { "C_Timer", "BackdropTemplate", "FramePool", "SetColorTexture", "SetAtlas", "C_AddOns", "SetShown(",
    "StaticPopup_Hide", ":Click(" }
local file = assert(io.open("LootBindKey.lua", "r"))
local source = file:read("*a")
file:close()
for _, keyword in ipairs(forbidden) do assert(not source:find(keyword, 1, true), "LootBindKey.lua: " .. keyword) end

local eventFrames = {}
local function region(kind, name)
    local r = { kind = kind, name = name, shown = true, alpha = 1, scripts = {}, points = {} }
    function r:SetScript(k, fn) self.scripts[k] = fn end
    function r:Show() self.shown = true end
    function r:Hide() self.shown = false end
    function r:IsShown() return self.shown end
    function r:RegisterEvent() eventFrames[self] = true end
    function r:GetName() return self.name end
    function r:SetAlpha(a) self.alpha = a end
    function r:GetAlpha() return self.alpha end
    function r:SetText(t) self.text = t end
    function r:GetText() return self.text end
    function r:GetFont() return "Fonts\\FRIZQT__.TTF", 12, "" end
    function r:SetFont(f, s) self.font, self.size = f, s end
    function r:SetFontObject(o) self.fontObject = o end
    -- Like the client: a font string's alpha is the alpha of its text colour.
    function r:GetTextColor() return 1, 0.82, 0, self.alpha end
    function r:SetTextColor(red, g, b, a) self.color = { red, g, b }; self.alpha = a or 1 end
    function r:ClearAllPoints() self.points = {} end
    function r:SetPoint(...) self.points[#self.points + 1] = { ... } end
    function r:CreateFontString()
        local fs = region("FontString")
        self.created = fs
        self.regions = self.regions or {}
        self.regions[#self.regions + 1] = fs
        return fs
    end
    function r:GetRegions() return unpack(self.regions or {}) end
    function r:GetObjectType() return self.kind end
    function r:HookScript(k, fn)
        local old = self.scripts[k]
        self.scripts[k] = function(...) if old then old(...) end fn(...) end
    end
    return r
end
function CreateFrame(kind, name)
    local f = region(kind, name)
    if name then _G[name] = f end
    return f
end
UIParent = region("Frame", "UIParent")
local combat = false
function InCombatLockdown() return combat end
local overrides, clears = {}, 0
function ClearOverrideBindings() overrides = {}; clears = clears + 1 end
function SetOverrideBindingClick(_, _, key, target, button) overrides[key] = { target, button } end
local hooked
function hooksecurefunc(name, fn) assert(name == "StaticPopup_Show"); hooked = fn end
function StaticPopup_Show() end
STATICPOPUP_NUMDIALOGS = 4
OKAY = "ОК"
LOOT_NO_DROP = "Предмет \"%s\" станет персональным, если вы его поднимете."
SlashCmdList = {}
local said = {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, text) said[#said + 1] = text end }

-- Two client dialogs (they exist before login), the second one used for the loot dialog.
for i = 1, 2 do
    local popup = CreateFrame("Frame", "StaticPopup" .. i)
    popup.shown = false
    CreateFrame("FontString", "StaticPopup" .. i .. "Text")
    local button = CreateFrame("Button", "StaticPopup" .. i .. "Button1")
    local text = region("FontString")
    text.text = "ОК"
    function button:GetFontString() return text end
    button.textRegion = text
    -- A second text region with the word (a client that draws "OK" in its own region).
    local extra = region("FontString")
    extra.text = "ОК"
    button.regions = { text, extra }
    button.extraText = extra
end

local settings = {}
local ui = { Settings = function() return settings end, L = function(ru) return ru end }
assert(loadfile("LootBindKey.lua"))("ForeverUI", ui)
local K = ui.LootBindKey
local function fire(event)
    for frame in pairs(eventFrames) do
        if frame.scripts.OnEvent then frame.scripts.OnEvent(frame, event) end
    end
end
fire("PLAYER_LOGIN")
assert(hooked, "StaticPopup_Show hooked (hooksecurefunc, no replacement)")

assert(StaticPopup1.scripts.OnShow and StaticPopup2.scripts.OnShow, "every client dialog wakes the watcher on show")
local popup, button = StaticPopup2, StaticPopup2Button1
popup.which, popup.shown = "LOOT_BIND", true
hooked("LOOT_BIND")
K.Update()
assert(overrides.SPACE and overrides.SPACE[1] == "StaticPopup2Button1" and overrides.SPACE[2] == "LeftButton",
    "Space bound to the dialog's own OK button")
local label = button.created
assert(label and label.shown and label.text == "Space", "OK button reads 'Space'")
assert(button.textRegion.alpha == 0, "client's OK text faded under the label")
assert(button.extraText.alpha == 0, "every client text region on the button faded")
-- The client sets the alpha back: the next pass fades it again; our own label stays.
button.extraText.alpha = 1
K.Update()
assert(button.extraText.alpha == 0 and label.alpha == 1 and label.shown, "alpha set back by the client: faded again")
-- Many passes with the client's text faded: "Space" keeps full alpha (the faded colour is not copied).
for _ = 1, 3 do K.Update() end
assert(label.alpha == 1 and button.textRegion.alpha == 0, "label stays visible over the faded client text")

-- The dialog closes: binding and label go, the watcher stops.
popup.shown = false
K.Update()
assert(overrides.SPACE == nil and K.Bound() == nil, "binding dropped when the dialog closes")
assert(not label.shown and button.textRegion.alpha == 1 and button.extraText.alpha == 1, "label gone, client's text back")

-- Another dialog in the same frame: nothing happens.
popup.which, popup.shown = "DELETE_ITEM", true
K.Update()
assert(overrides.SPACE == nil and not label.shown, "other dialogs untouched")
popup.shown = false
K.Update()
-- The roll confirmation on a bind-on-pickup item (the window seen in game): bound by its name.
popup.which, popup.shown = "CONFIRM_LOOT_ROLL", true
K.Update()
assert(overrides.SPACE and overrides.SPACE[1] == "StaticPopup2Button1" and label.shown, "roll confirmation: Space works")
popup.shown = false

-- Combat: the binding goes on PLAYER_REGEN_DISABLED and does not come back until combat ends.
popup.which, popup.shown = "LOOT_BIND", true
K.Update()
assert(overrides.SPACE, "bound again")
fire("PLAYER_REGEN_DISABLED")
combat = true
assert(overrides.SPACE == nil and K.Bound() == nil, "binding dropped before combat")
K.Update()
assert(overrides.SPACE == nil and not label.shown and button.textRegion.alpha == 1, "no key and no hint in combat")
combat = false
K.Update()
assert(overrides.SPACE and label.shown, "after combat the key and the hint are back")

-- A dialog of another name (the Nozdor client) with the soulbound text: recognised by its text.
popup.shown = false
K.Update()
popup.which, popup.shown = "NOZDOR_LOOT_PICKUP", true
StaticPopup2Text.text = "Предмет \"Вневременная монета\" станет персональным, если вы его поднимете."
StaticPopup2.scripts.OnShow(StaticPopup2)
K.Update()
assert(overrides.SPACE and overrides.SPACE[1] == "StaticPopup2Button1" and label.shown, "recognised by the text")
-- Without LOOT_NO_DROP the built-in phrase still matches.
local template = LOOT_NO_DROP
LOOT_NO_DROP = nil
popup.shown = false
K.Update()
popup.shown = true
K.Update()
assert(overrides.SPACE and label.shown, "recognised by the built-in phrase")
LOOT_NO_DROP = template
-- /fuibind reports the dialog.
SlashCmdList.FUIBIND("")
local report = table.concat(said, " | ")
assert(report:find("StaticPopup2 which=NOZDOR_LOOT_PICKUP match=true", 1, true) and report:find("bound=StaticPopup2Button1", 1, true),
    "/fuibind: state and dialog")

-- The settings toggle.
settings.lootBindSpace = false
K.Apply()
assert(overrides.SPACE == nil and not label.shown, "switched off: no key, no hint")
settings.lootBindSpace = nil
K.Apply()
assert(overrides.SPACE and label.shown, "switched on again")

print("LootBindKey tests passed")
