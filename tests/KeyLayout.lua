-- KeyLayout.lua: keys in both keyboard layouts. Run from the addon root (see INDEX.md).
local combat = false
local settings = {}
local bindings = {}          -- key -> command
local refuse = {}            -- keys SetBinding fails on
local events, frames = {}, {}
local queued = {}

local function frame(name)
    local f = { shown = true, scripts = {}, keyboard = false }
    function f:SetScript(n, fn) self.scripts[n] = fn end
    function f:RegisterEvent(e) events[e] = self end
    function f:Show() self.shown = true end
    function f:Hide() self.shown = false end
    function f:EnableKeyboard(on) self.keyboard = on end
    if name then _G[name] = f end
    frames[#frames + 1] = f
    return f
end
UIParent = frame()
function CreateFrame(_, name) return frame(name) end
function InCombatLockdown() return combat end
function UnitName() return "Hero" end
function GetRealmName() return "Nozdor" end
function GetCurrentBindingSet() return 2 end
function GetBindingAction(key) return bindings[key] or "" end
function SetBinding(key, command)
    if refuse[key] then return nil end
    bindings[key] = command
    if events.UPDATE_BINDINGS then events.UPDATE_BINDINGS.scripts.OnEvent(events.UPDATE_BINDINGS, "UPDATE_BINDINGS") end
    return 1
end
local printed = {}
function print(text) printed[#printed + 1] = text end

local ui = {
    Settings = function() return settings end,
    RunOutOfCombat = function(token, fn) queued[token] = fn end,
}
local file = assert(io.open("KeyLayout.lua", "r"))
local source = file:read("*a")
file:close()
for _, keyword in ipairs({ "C_Timer", "SetShown(", "BackdropTemplate", "goto " }) do
    assert(not source:find(keyword, 1, true), "forbidden: " .. keyword)
end
assert(loadfile("KeyLayout.lua"))("ForeverUI", ui)
local KL = ui.KeyLayout
local driver = events.PLAYER_LOGIN

local function frameStep()
    if driver.shown and driver.scripts.OnUpdate then driver.scripts.OnUpdate(driver, 0.016) end
end
local function count(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end

-- Names
assert(KL.Normalize("Й") == "Q" and KL.Normalize("й") == "Q" and KL.Normalize("Ё") == "`", "Russian -> English")
assert(KL.Normalize("Q") == "Q" and KL.Normalize("q") == "Q" and KL.Normalize("F5") == "F5" and KL.Normalize("-") == "-")
assert(KL.NormalizeFull("ALT-SHIFT-Ж") == "ALT-SHIFT-;", "modifiers stay")
local mods, key = KL.Split("CTRL--")
assert(mods == "CTRL-" and key == "-", "the minus key is a key")
assert(#KL.Variants("F") == 2 and KL.Variants("F")[2] == "А" and #KL.Variants("1") == 1, "variants")
assert(KL.twins["/"] == nil and KL.twins["\\"] == nil, "keys that report another key's name are left out")
local seen = {}
for latin, twin in pairs(KL.twins) do
    assert(not seen[twin], "twins are unique")
    seen[twin] = true
    assert(not latin:find("[\128-\255]") and twin:find("[\128-\255]"))
end
assert(count(KL.twins) == 33, "33 letter keys")

-- Login: every English letter binding gets its twin; digits and F keys do not need one.
bindings = { Q = "ACTIONBUTTON1", ["SHIFT-E"] = "ACTIONBUTTON3", ["1"] = "ACTIONBUTTON4", W = "MOVEFORWARD",
    A = "OPENALLBAGS", ["Ф"] = "TOGGLEBACKPACK" }   -- the player's own, different binding on the Russian letter
KL.Sync()
assert(bindings["Й"] == "ACTIONBUTTON1" and bindings["SHIFT-У"] == "ACTIONBUTTON3" and bindings["Ц"] == "MOVEFORWARD",
    "twins on the Russian letters")
assert(bindings["Ф"] == "TOGGLEBACKPACK", "the player's own Russian binding is kept")
local record = settings.keyTwins["Hero - Nozdor"]["2"]
assert(record["Й"] == "ACTIONBUTTON1" and record["Ф"] == nil, "only twins are recorded")
assert(KL.stats.kept == 1 and KL.stats.made == 3, "stats")
assert(KL.Sync() == 0, "a second pass changes nothing")

-- The English key moves to another command: the twin follows; unbound: the twin goes.
bindings.Q = "ACTIONBUTTON2"
KL.Sync()
assert(bindings["Й"] == "ACTIONBUTTON2", "the twin follows")
bindings.W = nil
KL.Sync()
assert(bindings["Ц"] == nil and record["Ц"] == nil, "the twin of an unbound key is removed")

-- The player rebinds a twin key to something else: it becomes theirs.
bindings["Й"] = "TOGGLEWORLDMAP"
bindings.Q = "ACTIONBUTTON5"
KL.Sync()
assert(bindings["Й"] == "TOGGLEWORLDMAP" and record["Й"] == nil, "a rebound Russian key is not taken back")

-- The client refuses a key name: nothing is recorded.
refuse["Р"] = true
bindings.H = "TOGGLECHARACTER0"
KL.Sync()
assert(bindings["Р"] == nil and record["Р"] == nil and KL.stats.refused == 1, "a refused twin")
refuse["Р"] = nil

-- UPDATE_BINDINGS (the stock key binding window) syncs on the next frame, after login only.
bindings.T = "ACTIONBUTTON6"
events.UPDATE_BINDINGS.scripts.OnEvent(events.UPDATE_BINDINGS, "UPDATE_BINDINGS")
frameStep()
assert(bindings["Е"] == nil, "nothing before PLAYER_LOGIN")
events.PLAYER_LOGIN.scripts.OnEvent(events.PLAYER_LOGIN, "PLAYER_LOGIN")
frameStep()
assert(bindings["Е"] == "ACTIONBUTTON6", "the twin after login")
assert(not driver.shown, "the frame sleeps again")

-- Combat: queued, not touched.
combat = true
bindings.Y = "ACTIONBUTTON7"
KL.Sync()
assert(bindings["Н"] == nil and queued.keyLayoutSync, "no binding changes in combat")
combat = false
queued.keyLayoutSync()
assert(bindings["Н"] == "ACTIONBUTTON7")

-- Setting off: twins made by the module go, the player's own Russian keys stay; on again: back.
settings.keyBothLayouts = false
KL.Apply()
assert(bindings["Е"] == nil and bindings["Н"] == nil and bindings["У"] == nil, "twins removed")
assert(bindings["Ф"] == "TOGGLEBACKPACK" and bindings["Й"] == "TOGGLEWORLDMAP", "own Russian keys kept")
assert(#KL.Variants("F") == 1, "one variant when off")
settings.keyBothLayouts = true
KL.Apply()
assert(bindings["Е"] == "ACTIONBUTTON6" and bindings["SHIFT-У"] == "ACTIONBUTTON3")

-- /fuikeys test: the next key is described in ASCII.
KL.StartTest()
local catcher = _G.ForeverStockUIKeyLayoutTest
assert(catcher.shown and catcher.keyboard)
catcher.scripts.OnKeyDown(catcher, "LSHIFT")
assert(catcher.shown, "modifiers alone wait")
catcher.scripts.OnKeyDown(catcher, "Й")
assert(not catcher.shown and not catcher.keyboard, "one key only")
local line = printed[#printed]
assert(line:find("bytes=208,153", 1, true) and line:find("english=Q", 1, true), line)
for _, text in ipairs(printed) do assert(not text:find("[\128-\255]"), "ASCII output") end

print = nil
io.write("KeyLayout OK: names, variants, twins (made, kept, follow, removed, refused), events, combat, setting, key test\n")
