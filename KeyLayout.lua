-- ForeverUI: key bindings that work in both keyboard layouts, English (QWERTY) and Russian (ЙЦУКЕН).
-- The 3.3.5 client names a letter key by the character of the current layout, so a binding on Q
-- does not fire while the Russian layout is on (the same key reports Й), and the other way round.
--   * Keys are stored and shown by their English name: KL.Normalize turns Й into Q.
--   * Every binding of an English letter key (stock, Remap, any addon) gets a twin on the Russian
--     letter of the same key, for the same command: KL.Sync on login and on UPDATE_BINDINGS, out of
--     combat. Twins are not saved to the bindings file by this module; they are made again on login.
--     A Russian key the player bound to something else is never touched: only twins this module made
--     (ui.Settings().keyTwins[character][binding set]) are moved or removed.
--   * Click-casting binds both keys itself (KL.Variants in ClickCast.Plan).
-- The setting keyBothLayouts (General page) turns all of it off.
-- Not checked in the client: the name it reports for a Russian key (upper case "Й" is assumed);
-- /fuikeys test prints the bytes of the next key pressed.
local _, ui = ...

local KL = {}
ui.KeyLayout = KL

-- Physical key (English name), Russian letter upper case, lower case. "/" and "\" are left out: in
-- the Russian layout they report "." and "\", names that belong to other keys.
local LETTERS = {
    { "Q", "Й", "й" }, { "W", "Ц", "ц" }, { "E", "У", "у" }, { "R", "К", "к" }, { "T", "Е", "е" },
    { "Y", "Н", "н" }, { "U", "Г", "г" }, { "I", "Ш", "ш" }, { "O", "Щ", "щ" }, { "P", "З", "з" },
    { "[", "Х", "х" }, { "]", "Ъ", "ъ" },
    { "A", "Ф", "ф" }, { "S", "Ы", "ы" }, { "D", "В", "в" }, { "F", "А", "а" }, { "G", "П", "п" },
    { "H", "Р", "р" }, { "J", "О", "о" }, { "K", "Л", "л" }, { "L", "Д", "д" }, { ";", "Ж", "ж" },
    { "'", "Э", "э" },
    { "Z", "Я", "я" }, { "X", "Ч", "ч" }, { "C", "С", "с" }, { "V", "М", "м" }, { "B", "И", "и" },
    { "N", "Т", "т" }, { "M", "Ь", "ь" }, { ",", "Б", "б" }, { ".", "Ю", "ю" }, { "`", "Ё", "ё" },
}
KL.twins = {}       -- English key -> Russian key (upper case)
local toLatin = {}  -- Russian key (either case) or lower-case English letter -> English key
for _, entry in ipairs(LETTERS) do
    KL.twins[entry[1]] = entry[2]
    toLatin[entry[2]], toLatin[entry[3]] = entry[1], entry[1]
    if entry[1]:match("^%u$") then toLatin[entry[1]:lower()] = entry[1] end
end

local MODS = { "", "ALT-", "CTRL-", "SHIFT-", "ALT-CTRL-", "ALT-SHIFT-", "CTRL-SHIFT-", "ALT-CTRL-SHIFT-" }

function KL.Enabled()
    local settings = ui.Settings and ui.Settings()
    return not settings or settings.keyBothLayouts ~= false
end

-- English name of a key: "Й" -> "Q"; anything without a pair stays as it is.
function KL.Normalize(key)
    if type(key) ~= "string" then return key end
    return toLatin[key] or key
end

-- "ALT-SHIFT-Й" -> "ALT-SHIFT-", "Й". A lone "-" (the minus key) is a key, not a modifier.
function KL.Split(full)
    local mods, rest = "", full or ""
    local changed = true
    while changed do
        changed = false
        for _, prefix in ipairs({ "ALT-", "CTRL-", "SHIFT-" }) do
            if #rest > #prefix and rest:sub(1, #prefix) == prefix then
                mods, rest = mods .. prefix, rest:sub(#prefix + 1)
                changed = true
            end
        end
    end
    return mods, rest
end

-- Full binding with the English key name: "SHIFT-Й" -> "SHIFT-Q".
function KL.NormalizeFull(full)
    local mods, key = KL.Split(full)
    return mods .. KL.Normalize(key)
end

-- The key names to bind for one key: { "Q", "Й" } (only "Q" when the setting is off or there is no pair).
function KL.Variants(key)
    local latin = KL.Normalize(key)
    local twin = KL.Enabled() and KL.twins[latin]
    if twin then return { latin, twin } end
    return { latin }
end

---------------------------------------------------------------------------------------------------
-- Twins of the normal key bindings
---------------------------------------------------------------------------------------------------
local function action(key)
    local command = GetBindingAction and GetBindingAction(key)
    if command == nil then return "" end
    return command
end

local function record()
    local settings = ui.Settings()
    if type(settings.keyTwins) ~= "table" then settings.keyTwins = {} end
    local char = (UnitName("player") or "?") .. " - " .. (GetRealmName and GetRealmName() or "?")
    if type(settings.keyTwins[char]) ~= "table" then settings.keyTwins[char] = {} end
    local set = tostring(GetCurrentBindingSet and GetCurrentBindingSet() or 1)
    if type(settings.keyTwins[char][set]) ~= "table" then settings.keyTwins[char][set] = {} end
    return settings.keyTwins[char][set]
end

local syncing = false
KL.stats = { made = 0, refused = 0, kept = 0 }

-- Makes the Russian twin of every English letter binding follow it. Returns the number of changes.
function KL.Sync()
    if not (SetBinding and GetBindingAction) or not ui.Settings then return 0 end
    if InCombatLockdown() then
        ui.RunOutOfCombat("keyLayoutSync", KL.Sync)
        return 0
    end
    local ours, enabled = record(), KL.Enabled()
    local changes, made, refused, kept = 0, 0, 0, 0
    syncing = true
    for _, mods in ipairs(MODS) do
        for latin, twin in pairs(KL.twins) do
            local key = mods .. twin
            local want = enabled and action(mods .. latin) or ""
            local have, mine = action(key), ours[key]
            if want ~= "" then
                if have == want then
                    ours[key] = want
                    made = made + 1
                elseif have == "" or have == mine then
                    if SetBinding(key, want) then
                        ours[key] = want
                        changes, made = changes + 1, made + 1
                    else
                        ours[key] = nil
                        refused = refused + 1
                    end
                else
                    ours[key] = nil          -- the player's own binding on the Russian key
                    kept = kept + 1
                end
            elseif mine then
                if have == mine then
                    SetBinding(key)
                    changes = changes + 1
                end
                ours[key] = nil
            end
        end
    end
    syncing = false
    KL.stats.made, KL.stats.refused, KL.stats.kept = made, refused, kept
    return changes
end

-- UPDATE_BINDINGS comes for every change (ours too): one sync on the next frame.
local events = CreateFrame("Frame")
local pending, loggedIn = false, false
events:SetScript("OnUpdate", function(self)
    self:Hide()
    if pending and loggedIn then
        pending = false
        KL.Sync()
    end
end)
events:Hide()
local function queue()
    pending = true
    events:Show()
end
KL.Queue = queue
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("UPDATE_BINDINGS")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then loggedIn = true end
    if event == "UPDATE_BINDINGS" and syncing then return end
    queue()
end)

-- The setting changed: twins of the normal bindings and the click-casting keys.
function KL.Apply()
    KL.Sync()
    if ui.ClickCast and ui.ClickCast.Apply then ui.ClickCast.Apply() end
end

---------------------------------------------------------------------------------------------------
-- /fuikeys test: the next key press is printed as ASCII (this client's chat shows Cyrillic from
-- addon prints as "?"), with the bytes of its name and the English key it maps to.
---------------------------------------------------------------------------------------------------
local catcher = CreateFrame("Frame", "ForeverStockUIKeyLayoutTest", UIParent)
catcher:Hide()
local function bytes(text)
    local list = {}
    for i = 1, #text do list[#list + 1] = tostring(text:byte(i)) end
    return table.concat(list, ",")
end
function KL.Describe(key)
    local latin = KL.Normalize(key)
    local ascii = key:find("[\128-\255]") and "non-ascii" or key
    return ("FUI key: name=%s bytes=%s english=%s twin=%s"):format(ascii, bytes(key),
        latin:find("[\128-\255]") and "?" or latin, KL.twins[latin] and bytes(KL.twins[latin]) or "none")
end
catcher:SetScript("OnKeyDown", function(self, key)
    if key == "LSHIFT" or key == "RSHIFT" or key == "LCTRL" or key == "RCTRL" or key == "LALT" or key == "RALT" then
        return
    end
    self:EnableKeyboard(false)
    self:Hide()
    print(KL.Describe(key))
end)
function KL.StartTest()
    if InCombatLockdown() then return end
    catcher:Show()
    catcher:EnableKeyboard(true)
    print("FUI key test: press a key (it does nothing else this time).")
end
