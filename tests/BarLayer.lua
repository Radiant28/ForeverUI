-- Action bars under windows (BarLayer.lua) on mocks: MEDIUM bar frames and their children go to LOW, other strata are
-- left alone, nothing in combat (queued), again after a bar's own SetFrameStrata / SetParent, /fuilayer.
local forbidden = { "C_Timer", "BackdropTemplate", "FramePool", "SetColorTexture", "SetAtlas", "C_AddOns", "SetShown(",
    "SetPoint(", "SetFrameLevel(" }
local source = assert(io.open("BarLayer.lua", "r")):read("*a")
for _, keyword in ipairs(forbidden) do assert(not source:find(keyword, 1, true), "BarLayer.lua: " .. keyword) end
local toc = assert(io.open("ForeverUI.toc", "r")):read("*a")
assert(toc:find("ActionBarPaging.lua%s+BarLayer.lua"), "BarLayer.lua not in the toc")

local combat = false
function InCombatLockdown() return combat end
local hooks = {}
function hooksecurefunc(obj, method, fn)
    if type(obj) == "string" then
        local old, after = _G[obj], method; _G[obj] = function(...) local r = old(...); after(...); return r end
        return
    end
    hooks[#hooks + 1] = { obj, method }
    local old = obj[method]
    obj[method] = function(...) local r = old(...); fn(...); return r end
end
local frames = {}
local function frame(name, parent, strata)
    local f = { name = name, scripts = {}, shown = true, strata = strata or "MEDIUM", children = {}, level = 3 }
    function f:SetScript(k, fn) self.scripts[k] = fn end
    function f:Show() self.shown = true end
    function f:Hide() self.shown = false end
    function f:RegisterEvent() self.events = true end
    function f:GetFrameStrata() return self.strata end
    function f:SetFrameStrata(s)
        assert(not combat, "strata changed in combat: " .. tostring(self.name)); self.strata = s; self.sets = (self.sets or 0) + 1
    end
    function f:GetFrameLevel() return self.level end
    function f:GetChildren() return unpack(self.children) end
    function f:SetParent(p) self.parent = p; p.children[#p.children + 1] = self end
    function f:IsShown() return self.shown end
    function f:IsProtected() return false end
    function f:HookScript(k, fn)
        local old = self.scripts[k]
        self.scripts[k] = function(...) if old then old(...) end; fn(...) end
    end
    if parent then parent.children[#parent.children + 1] = f end
    frames[#frames + 1] = f
    if name then _G[name] = f end
    return f
end
function CreateFrame(_, name, parent) return frame(name, parent) end
UIParent = frame("UIParent")
local function tick()
    for _, f in ipairs(frames) do
        if f.shown and f.scripts.OnUpdate then f.scripts.OnUpdate(f, 0.016) end
    end
end
local function fire(event)
    for _, f in ipairs(frames) do
        if f.events and f.scripts.OnEvent then f.scripts.OnEvent(f, event) end
    end
end

local bar = frame("MainMenuBar", UIParent)
local art = frame("MainMenuBarArtFrame", bar)
local button = frame("ActionButton1", art)
local micro = frame("CharacterMicroButton", art)
local overlay = frame("SomeOverlay", art, "DIALOG")
local highBar = frame("MultiBarBottomRight", UIParent, "HIGH")
local highButton = frame("MultiBarBottomRightButton1", highBar, "HIGH")
local multi = frame("MultiBarBottomLeft", UIParent)
local multiButton = frame("MultiBarBottomLeftButton1", multi)
local window = frame("PlayerTalentFrame", UIParent)
local lowWindow = frame("SpellBookFrame", UIParent, "LOW")
lowWindow.shown = false
local laterWindow = frame("TalentLaterFrame", UIParent, "BACKGROUND")
UIPanelWindows = { PlayerTalentFrame = {}, SpellBookFrame = {} }
function ShowUIPanel(f) f.shown = true; if f.scripts.OnShow then f.scripts.OnShow(f) end end

SlashCmdList = {}
local said = {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, t) said[#said + 1] = t end }
local queued = {}
local ui = { L = function(ru) return ru end, RunOutOfCombat = function(token, fn) queued[token] = fn end }
assert(loadfile("BarLayer.lua"))("ForeverUI", ui)

fire("PLAYER_LOGIN")
for _, f in ipairs({ bar, art, button, micro, multi, multiButton, highBar, highButton }) do
    assert(f.strata == "LOW", "not lowered: " .. f.name)
end
assert(overlay.strata == "DIALOG", "a popup frame was changed")
assert(window.strata == "MEDIUM", "a MEDIUM window was changed")
-- Windows under MEDIUM go up when shown: watched windows, a load-on-demand one, any shown through ShowUIPanel.
assert(lowWindow.strata == "LOW", "a hidden window was changed")
lowWindow:Show(); lowWindow.scripts.OnShow(lowWindow)
assert(lowWindow.strata == "MEDIUM", "a LOW window not lifted on show")
UIPanelWindows.TalentLaterFrame = {}
fire("ADDON_LOADED")
assert(laterWindow.strata == "MEDIUM", "a shown load-on-demand window not lifted")
local loose = frame("LooseFrame", UIParent, "LOW")
loose.shown = false
ShowUIPanel(loose)
assert(loose.strata == "MEDIUM", "a window shown through ShowUIPanel not lifted")
-- Idempotent: nothing set again.
local before = bar.sets
fire("PLAYER_ENTERING_WORLD"); tick(); tick()
assert(bar.sets == before, "set again although already LOW")

-- The client puts a bar back to MEDIUM: lowered again next frame, no loop.
bar:SetFrameStrata("MEDIUM"); button.strata = "MEDIUM"
tick()
assert(bar.strata == "LOW" and button.strata == "LOW", "not lowered after the client's SetFrameStrata")
before = bar.sets
tick(); tick()
assert(bar.sets == before, "loop after SetFrameStrata")

-- Edit Mode brings a parked bar back: lowered again.
multi.strata, multiButton.strata = "MEDIUM", "MEDIUM"
multi:SetParent(UIParent)
tick()
assert(multi.strata == "LOW" and multiButton.strata == "LOW", "not lowered after SetParent")

-- Combat: nothing changes, queued for the end of combat.
combat = true
local newButton = frame("ActionButton2", art)
fire("UPDATE_BONUS_ACTIONBAR"); tick()
assert(newButton.strata == "MEDIUM", "changed in combat")
assert(queued.BarLayer, "not queued for after combat")
combat = false
queued.BarLayer()
assert(newButton.strata == "LOW", "not lowered after combat")

-- /fuilayer.
SlashCmdList.FUILAYER("")
assert(said[#said]:find("MainMenuBar=LOW/3", 1, true) and said[#said]:find("ActionButton1=LOW", 1, true), said[#said])
assert(said[#said]:find("SpellBookFrame=MEDIUM", 1, true), said[#said])
print("BarLayer tests passed")
