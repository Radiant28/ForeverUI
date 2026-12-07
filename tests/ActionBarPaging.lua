-- The main bar never changes its page (ActionBarPaging.lua) on mocks: page keys bound to an empty button by override
-- bindings, no loop on UPDATE_BINDINGS, keys the player rebinds are freed, combat, back to page 1, /fuipage.
local forbidden = { "C_Timer", "BackdropTemplate", "FramePool", "SetColorTexture", "SetAtlas", "C_AddOns", "SetShown(",
    ":Click(", "SetBinding(", "SaveBindings" }
local file = assert(io.open("ActionBarPaging.lua", "r"))
local source = file:read("*a")
file:close()
for _, keyword in ipairs(forbidden) do assert(not source:find(keyword, 1, true), "ActionBarPaging.lua: " .. keyword) end

local frames = {}
local function frame(name)
    local f = { name = name, scripts = {}, shown = true }
    function f:SetScript(k, fn) self.scripts[k] = fn end
    function f:Show() self.shown = true end
    function f:Hide() self.shown = false end
    function f:RegisterEvent() self.events = true end
    frames[#frames + 1] = f
    if name then _G[name] = f end
    return f
end
function CreateFrame(_, name) return frame(name) end
UIParent = frame("UIParent")

local combat = false
function InCombatLockdown() return combat end
-- Normal bindings (key -> command) and override bindings (key -> click target).
local bindings = { ["SHIFT-1"] = "ACTIONPAGE1", ["SHIFT-2"] = "ACTIONPAGE2", ["SHIFT-MOUSEWHEELUP"] = "PREVIOUSACTIONPAGE",
    ["SHIFT-MOUSEWHEELDOWN"] = "NEXTACTIONPAGE", ["SHIFT-Ё"] = "ACTIONPAGE1", ["1"] = "ACTIONBUTTON1" }
local overrides, sets, clears = {}, 0, 0
local reportOverrides = false  -- some clients report the override for an overridden key
local function fire(event)
    for _, f in ipairs(frames) do
        if f.events and f.scripts.OnEvent then f.scripts.OnEvent(f, event) end
    end
end
local function tick()
    for _, f in ipairs(frames) do
        if f.shown and f.scripts.OnUpdate then f.scripts.OnUpdate(f, 0.016) end
    end
end
function GetBindingKey(command)
    local list = {}
    for key, action in pairs(bindings) do
        if action == command and not (reportOverrides and overrides[key]) then list[#list + 1] = key end
    end
    table.sort(list)
    return unpack(list)
end
function GetBindingAction(key)
    if reportOverrides and overrides[key] then return "CLICK " .. overrides[key] .. ":LeftButton" end
    return bindings[key]
end
local pendingUpdate = false
function ClearOverrideBindings() overrides = {}; clears = clears + 1; pendingUpdate = true end
function SetOverrideBindingClick(_, priority, key, target, button)
    assert(priority == false and button == "LeftButton")
    overrides[key] = target; sets = sets + 1; pendingUpdate = true
end
local page = 2
function GetActionBarPage() return page end
function ChangeActionBarPage(p) assert(not combat, "page changed in combat"); page = p end
SlashCmdList = {}
local said = {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, t) said[#said + 1] = t end }
local queued = {}
local ui = { L = function(ru) return ru end, RunOutOfCombat = function(token, fn) queued[token] = fn end }
assert(loadfile("ActionBarPaging.lua"))("ForeverUI", ui)
local P = ui.ActionBarPaging

-- Settle: UPDATE_BINDINGS after each change of overrides, a few frames each, as the client does.
local function settle()
    for _ = 1, 20 do
        if pendingUpdate then pendingUpdate = false; fire("UPDATE_BINDINGS") end
        tick(); tick(); tick()
    end
end

fire("PLAYER_LOGIN")
settle()
for _, key in ipairs({ "SHIFT-1", "SHIFT-2", "SHIFT-MOUSEWHEELUP", "SHIFT-MOUSEWHEELDOWN", "SHIFT-Ё" }) do
    assert(overrides[key] == "ForeverStockUIPageKeySink", "page key not blocked: " .. key)
end
assert(overrides["1"] == nil, "action button key touched")
assert(page == 1, "page not back to 1")
assert(bindings["SHIFT-1"] == "ACTIONPAGE1", "player's binding changed")
-- No loop: settling again does not reset the overrides.
local before = sets
settle()
assert(sets == before, "overrides reset on every UPDATE_BINDINGS")

-- A client that reports the override for an overridden key: the keys stay blocked, no flip-flop.
reportOverrides = true
fire("UPDATE_BINDINGS"); settle()
assert(overrides["SHIFT-1"] and overrides["SHIFT-MOUSEWHEELDOWN"], "blocked keys lost when the client reports overrides")
before = sets
fire("UPDATE_BINDINGS"); settle()
assert(sets == before, "flip-flop with reported overrides")
reportOverrides = false

-- The player binds Shift+2 to something else: the key is freed.
bindings["SHIFT-2"] = "TOGGLEBACKPACK"
fire("UPDATE_BINDINGS"); settle()
assert(overrides["SHIFT-2"] == nil and overrides["SHIFT-1"], "rebound key still blocked")
-- A new page key is blocked too.
bindings["CTRL-3"] = "ACTIONPAGE3"
fire("UPDATE_BINDINGS"); settle()
assert(overrides["CTRL-3"] == "ForeverStockUIPageKeySink", "new page key not blocked")

-- Combat: nothing changes, the work waits for the end of combat.
combat = true
bindings["CTRL-4"] = "ACTIONPAGE4"
page = 3
fire("UPDATE_BINDINGS"); settle()
assert(overrides["CTRL-4"] == nil and page == 3, "changed in combat")
assert(queued.ActionBarPaging, "not queued for after combat")
combat = false
queued.ActionBarPaging()
assert(overrides["CTRL-4"] and page == 1, "after combat: key blocked, page 1")

-- /fuipage.
SlashCmdList.FUIPAGE("")
assert(said[#said]:find("SHIFT-1=ACTIONPAGE1", 1, true) and said[#said]:find("страница 1", 1, true), said[#said])

-- The page arrows are hidden in both layouts (StockPanels.lua).
local stock = assert(io.open("StockPanels.lua", "r")):read("*a")
assert(stock:find("local function applyPager%(%)%s*local hidden = true"), "page arrows not hidden in Classic")
print("ActionBarPaging tests passed")
