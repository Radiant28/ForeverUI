-- ForeverUI click-casting (Clique style) on the party and raid buttons (the own group frames or the client's) and,
-- optionally, on the stock unit frames. Mouse buttons 1-5 with Shift/Ctrl/Alt become secure
-- attributes of the button itself; the mouse wheel and keyboard keys become override bindings that
-- a secure wrapper sets on OnEnter and clears on OnLeave/OnHide (SetBindingClick with a virtual
-- button "fuiccN"), a pattern known to work on this client. Only one button owns bindings at a time,
-- and a secure OnClick guard cancels a binding that fires with the cursor off the button, so a key
-- can never cast on the unit of a frame the cursor has left. Every child layer added by ForeverUI is
-- click-through, so the bar, the power bar and the shield line all reach the button.
-- Attributes of protected frames can only change out of combat: changes wait in ui.RunOutOfCombat.
-- Bindings per talent group (dual spec) or one common set, stored in the suite profile.
local _, ui = ...
local L, Suite = ui.L, ui.Suite

local CC = {}
ui.ClickCast = CC

CC.actions = {
    { "spell", L("Заклинание", "Spell") },
    { "macro", L("Макрос (по имени)", "Macro (by name)") },
    { "macrotext", L("Текст макроса", "Macro text") },
    { "item", L("Предмет", "Item") },
    { "target", L("Выбрать цель", "Target unit") },
    { "focus", L("Сделать фокусом", "Set focus") },
    { "assist", L("Помочь (цель цели)", "Assist") },
    { "menu", L("Меню юнита", "Unit menu") },
    { "menu_nocombat", L("Меню (вне боя)", "Unit menu (out of combat)") },
}
CC.actionNames = {}
for _, entry in ipairs(CC.actions) do CC.actionNames[entry[1]] = entry[2] end

Suite.RegisterProfilePart("clicks", function(db)
    if db.enabled == nil then db.enabled = true end
    if db.useCommon == nil then db.useCommon = false end
    if db.stockFrames == nil then db.stockFrames = false end
    -- Clicks and keys act when pressed (2026-12-02). On release ("AnyUp") a click was lost whenever the cursor
    -- slid onto the next frame between press and release, which happens all the time while healing.
    if db.downClick == nil then db.downClick = true end
    if db.alwaysTarget == nil then db.alwaysTarget = "off" end
    if db.smartRes == nil then db.smartRes = "off" end
    if type(db.common) ~= "table" then db.common = {} end
    for group = 1, 2 do
        if type(db[group]) ~= "table" then db[group] = {} end
    end
    -- Keys captured in the Russian layout ("Й") are kept by their English name ("Q").
    if ui.KeyLayout then
        for _, list in ipairs({ db.common, db[1], db[2] }) do
            for _, binding in ipairs(list) do
                if type(binding) == "table" then binding.key = ui.KeyLayout.Normalize(binding.key) end
            end
        end
    end
    if type(db.hints) ~= "table" then db.hints = {} end
    Suite.Merge(db.hints, { enabled = true, show = "group", background = { 0.04, 0.04, 0.05, 0.55 },
        border = { 0.85, 0.72, 0.45, 0.5 }, scale = 1, fontSize = 11, iconSize = 16, keyColor = { 1, 0.82, 0.48 },
        columns = 1, title = true, alpha = 1 })
end)

-- Two ways to read the clicks part. Suite.Part runs the builders of every profile part (this one normalises
-- every bound key through KeyLayout and merges the hint settings; cdm merges every group) on each call: about
-- 0.23 ms in a raid. data() is that full read: edits, the options page and the public CC.RefreshHints keep
-- it, so the builder still repairs what they changed. live() is for the hot paths (hovering a raid frame,
-- roster and combat events, attaching frames): it returns the same table without the builders while that
-- table is still the clicks part of the active profile. A profile switch, import or new SavedVariables give
-- another table (full read again); CC.Apply and CC.RefreshHints forget it. Every full read refreshes it.
local data, live
do
    local cached
    data = function()
        cached = Suite.Part("clicks")
        return cached
    end
    live = function()
        if cached then
            local suite = ui.Settings().suite
            local chars, profiles = type(suite) == "table" and suite.chars, type(suite) == "table" and suite.profiles
            local char = type(chars) == "table" and chars[Suite.CharKey()]
            local profile = type(char) == "table" and type(profiles) == "table" and profiles[char.profile]
            if type(profile) == "table" and profile.clicks == cached and type(cached.hints) == "table" then
                return cached
            end
        end
        return data()
    end
    function CC.ForgetSettings() cached = nil end
end
CC.Data = data
CC.Live = live

-- Bindings in force, read through live() (CC.List repairs a missing list with a full read).
local function liveList()
    local db = live()
    local list = db[db.useCommon and "common" or Suite.TalentGroup()]
    if type(list) == "table" then return list end
    return CC.List()
end

function CC.ListKey()
    return data().useCommon and "common" or Suite.TalentGroup()
end

function CC.List(key)
    local db = data()
    key = key or CC.ListKey()
    if type(db[key]) ~= "table" then db[key] = {} end
    return db[key]
end

---------------------------------------------------------------------------------------------------
-- Keys: { key = "BUTTON1".."BUTTON5" | "MOUSEWHEELUP" | "MOUSEWHEELDOWN" | keyboard key, mods = "alt-ctrl-shift-" }
---------------------------------------------------------------------------------------------------
local mouseIndex = { LeftButton = 1, RightButton = 2, MiddleButton = 3 }
for i = 1, 31 do
    mouseIndex["BUTTON" .. i] = i
    if i >= 4 then mouseIndex["Button" .. i] = i end
end

function CC.NormalizeMods(alt, ctrl, shift)
    return (alt and "alt-" or "") .. (ctrl and "ctrl-" or "") .. (shift and "shift-" or "")
end

local keyNames = {
    BUTTON1 = L("ЛКМ", "Left click"), BUTTON2 = L("ПКМ", "Right click"), BUTTON3 = L("Средняя кнопка", "Middle click"),
    BUTTON4 = L("Кнопка 4", "Button 4"), BUTTON5 = L("Кнопка 5", "Button 5"),
    MOUSEWHEELUP = L("Колесо вверх", "Wheel up"), MOUSEWHEELDOWN = L("Колесо вниз", "Wheel down"),
}
function CC.FormatKey(binding)
    if not binding or not binding.key then return L("Не задана", "Unbound") end
    local mods = binding.mods or ""
    local text = mods:gsub("alt%-", "Alt+"):gsub("ctrl%-", "Ctrl+"):gsub("shift%-", "Shift+")
    local key = binding.key
    if keyNames[key] then return text .. keyNames[key] end
    local btnNum = key:match("^BUTTON(%d+)$")
    if btnNum then return text .. L("Кнопка ", "Button ") .. btnNum end
    return text .. (_G["KEY_" .. key] or key)
end

function CC.Describe(binding)
    local action = CC.actionNames[binding.action] or binding.action or "?"
    if binding.value and binding.value ~= "" and binding.action ~= "target" and binding.action ~= "menu"
        and binding.action ~= "menu_nocombat" and binding.action ~= "focus" and binding.action ~= "assist" then
        if binding.action == "item" then
            local slot = tonumber(binding.value)
            if slot and CC.SLOT_NAMES[slot] then return CC.SLOT_NAMES[slot] end
        end
        return tostring(binding.value)
    end
    return action
end

-- English key name in both layouts ("Й" -> "Q"); the Russian twin is bound by CC.Plan.
local function normalize(key)
    return ui.KeyLayout and ui.KeyLayout.Normalize(key) or key
end

-- Same key and modifiers already bound in the list? Returns the index.
function CC.Find(list, key, mods)
    key = normalize(key)
    for index, binding in ipairs(list) do
        if normalize(binding.key) == key and (binding.mods or "") == (mods or "") then return index end
    end
end

function CC.Add(listKey, key, mods, action, value)
    key = normalize(key)
    local list = CC.List(listKey)
    local index = CC.Find(list, key, mods)
    local binding = { key = key, mods = mods or "", action = action or "spell", value = value or "" }
    if index then list[index] = binding else list[#list + 1] = binding end
    CC.Apply()
    return index or #list
end

-- Gives the binding at `index` a new key (and the action and value from the page). Another binding that already
-- sits on that key is dropped: the key now belongs to this one. Returns the binding's index after that.
function CC.Replace(listKey, index, key, mods, action, value)
    local list = CC.List(listKey)
    if not list[index] then return CC.Add(listKey, key, mods, action, value) end
    key = normalize(key)
    local other = CC.Find(list, key, mods)
    list[index] = { key = key, mods = mods or "", action = action or "spell", value = value or "" }
    if other and other ~= index then
        table.remove(list, other)
        if other < index then index = index - 1 end
    end
    CC.Apply()
    return index
end

function CC.Remove(listKey, index)
    local list = CC.List(listKey)
    if list[index] then
        table.remove(list, index)
        CC.Apply()
    end
end

function CC.AddEmpty(listKey)
    local list = CC.List(listKey)
    list[#list + 1] = { key = nil, mods = "", action = "target", value = "" }
    ui.Fire("ClickCastChanged")
    return #list
end

function CC.Move(listKey, index, delta)
    local list = CC.List(listKey)
    local target = index + (delta or 0)
    if not list[index] or not list[target] then return index end
    list[index], list[target] = list[target], list[index]
    CC.Apply()
    return target
end

function CC.Update(listKey, index, patch)
    local list = CC.List(listKey)
    local b = list[index]
    if not b or type(patch) ~= "table" then return index end
    local keyChanged = patch.key ~= nil or patch.mods ~= nil
    if patch.key ~= nil then b.key = patch.key and normalize(patch.key) or nil end
    if patch.mods ~= nil then b.mods = patch.mods or "" end
    if patch.action ~= nil then b.action = patch.action end
    if patch.value ~= nil then b.value = patch.value end
    if keyChanged and b.key then
        local other = CC.Find(list, b.key, b.mods)
        if other and other ~= index then
            table.remove(list, other)
            if other < index then index = index - 1 end
        end
    end
    CC.Apply()
    return index
end

---------------------------------------------------------------------------------------------------
-- WotLK 3.3.5a class spells, resurrections and equipment slots
---------------------------------------------------------------------------------------------------
CC.RES_NORMAL = { PRIEST = 2006, PALADIN = 7328, DRUID = 50769, SHAMAN = 2008 }
CC.RES_COMBAT = { DRUID = 20484, DEATHKNIGHT = 61999 }
CC.RES_IDS = { [2006] = true, [7328] = true, [50769] = true, [2008] = true, [20484] = true, [61999] = true }
CC.SOULSTONE_ID = 20707

CC.SLOT_NAMES = {
    [1] = _G.INVTYPE_HEAD or L("Голова", "Head"),
    [2] = _G.INVTYPE_NECK or L("Шея", "Neck"),
    [3] = _G.INVTYPE_SHOULDER or L("Плечо", "Shoulder"),
    [4] = _G.INVTYPE_BODY or L("Рубашка", "Shirt"),
    [5] = _G.INVTYPE_CHEST or L("Грудь", "Chest"),
    [6] = _G.INVTYPE_WAIST or L("Пояс", "Waist"),
    [7] = _G.INVTYPE_LEGS or L("Ноги", "Legs"),
    [8] = _G.INVTYPE_FEET or L("Ступни", "Feet"),
    [9] = _G.INVTYPE_WRIST or L("Запястья", "Wrist"),
    [10] = _G.INVTYPE_HAND or L("Кисти рук", "Hands"),
    [11] = (_G.INVTYPE_FINGER or L("Палец", "Finger")) .. " 1",
    [12] = (_G.INVTYPE_FINGER or L("Палец", "Finger")) .. " 2",
    [13] = (_G.INVTYPE_TRINKET or L("Аксессуар", "Trinket")) .. " 1",
    [14] = (_G.INVTYPE_TRINKET or L("Аксессуар", "Trinket")) .. " 2",
    [15] = _G.INVTYPE_CLOAK or L("Спина", "Back"),
    [16] = _G.INVTYPE_WEAPONMAINHAND or L("Правая рука", "Main Hand"),
    [17] = _G.INVTYPE_WEAPONOFFHAND or L("Левая рука", "Off Hand"),
}
CC.QUICK_SLOTS = { 13, 14, 6, 10, 15 }

CC.CLASS_SPELLS = {
    DEATHKNIGHT = { 61999, 49893, 49016 },
    DRUID = { 774, 8936, 5185, 33763, 50464, 18562, 48438, 29166, 26992, 8946, 2893, 2782, 20484, 50769, 1126, 21849 },
    HUNTER = { 34477, 53271 },
    MAGE = { 475, 130, 54646, 1008, 604, 1459, 23028 },
    PALADIN = { 635, 19750, 633, 53601, 20473, 53563, 31789, 1044, 1038, 6940, 1022, 4987, 1152, 7328, 19752, 20217, 25898, 19740, 25782, 19742, 25894, 20911, 25899 },
    PRIEST = { 17, 47540, 2061, 2050, 2054, 2060, 32546, 139, 33076, 596, 34861, 47788, 527, 552, 528, 2006, 10060, 6346, 1243, 21562, 14752, 27681, 976, 27683 },
    ROGUE = { 57934 },
    SHAMAN = { 546, 131, 974, 51886, 526, 49273, 49276, 55459, 61295, 2008 },
    WARLOCK = { 5697, 132, 20707 },
    WARRIOR = { 3411, 50720 },
}

function CC.ClassSpells(class)
    if not class and UnitClass then _, class = UnitClass("player") end
    local ids = CC.CLASS_SPELLS[class or ""] or {}
    local out, seen = {}, {}
    for _, id in ipairs(ids) do
        local name, _, icon = GetSpellInfo(id)
        if name and not seen[name] then
            seen[name] = true
            out[#out + 1] = { id = id, name = name, icon = icon }
        end
    end
    return out
end

local function isResSpell(spellName)
    if not spellName or not GetSpellInfo then return false end
    for id in pairs(CC.RES_IDS) do
        if GetSpellInfo(id) == spellName then return true end
    end
    return false
end

local function isSoulstoneSpell(spellName)
    if not spellName or not GetSpellInfo then return false end
    return GetSpellInfo(CC.SOULSTONE_ID) == spellName
end

function CC.ApplyBasics(listKey)
    local list = CC.List(listKey)
    local added = 0
    local function addIfFree(key, mods, action, value)
        if not CC.Find(list, key, mods) then
            list[#list + 1] = { key = key, mods = mods, action = action, value = value }
            added = added + 1
        end
    end
    addIfFree("BUTTON1", "", "target", "")
    addIfFree("BUTTON2", "", "menu_nocombat", "")
    local _, class = UnitClass and UnitClass("player")
    local resId = class and (CC.RES_NORMAL[class] or CC.RES_COMBAT[class])
    if resId and GetSpellInfo then
        local resName = GetSpellInfo(resId)
        if resName and resName ~= "" then addIfFree("BUTTON2", "shift-", "spell", resName) end
    end
    if added > 0 then CC.Apply() end
    return added
end

---------------------------------------------------------------------------------------------------
-- Attribute plan: binding list -> { attribute = value }, { binding key -> virtual button }
---------------------------------------------------------------------------------------------------
function CC.BuildSpellMacro(value, isLeft, opts)
    local num = tonumber(value)
    local spellName = (num and GetSpellInfo and GetSpellInfo(num)) or tostring(value or "")
    if isSoulstoneSpell(spellName) then
        return "/tar [@fuicc]\n/cast [@fuicc] " .. spellName .. "\n/targetlasttarget"
    end
    local res = isResSpell(spellName)
    local cond = res and ",dead" or ",nodead"
    local smart = ""
    local smartMode = opts and opts.smartRes or "off"
    if not res and (smartMode == "normal" or smartMode == "normal+combat") and UnitClass and GetSpellInfo then
        local _, class = UnitClass("player")
        local normalId = class and CC.RES_NORMAL[class]
        local normalName = normalId and GetSpellInfo(normalId)
        if normalName and normalName ~= "" then
            smart = smart .. ";[@fuicc,dead,nocombat] " .. normalName
        end
        if smartMode == "normal+combat" then
            local combatId = class and CC.RES_COMBAT[class]
            local combatName = combatId and GetSpellInfo(combatId)
            if combatName and combatName ~= "" then
                smart = smart .. ";[@fuicc,dead,combat] " .. combatName
            end
        end
    end
    local targetMode = opts and opts.alwaysTarget or "off"
    local prefix = ((targetMode == "left" and isLeft) or targetMode == "any") and "/tar [@fuicc]\n" or ""
    return prefix .. "/cast [@fuicc" .. cond .. "] " .. spellName .. smart
end

-- Pure: returns the attributes to set and the secure snippet that installs the override bindings.
-- Keyboard keys are bound in both layouts: "Q" and "Й" click the same virtual button.
function CC.Plan(list, opts)
    opts = opts or live()
    local attrs, lines, virtual, seen = {}, { "self:ClearBindings()" }, 0, {}
    local unitAttrs, oocMenus = {}, {}
    for _, binding in ipairs(list or {}) do
        local key, mods = binding.key and normalize(binding.key), binding.mods or ""
        local valid = binding.action and (binding.value ~= "" or (binding.action ~= "spell" and binding.action ~= "macro"
            and binding.action ~= "macrotext" and binding.action ~= "item"))
        if key and valid then
            local index = mouseIndex[key]
            local typeKey, suffixFn
            if index then
                typeKey = mods .. "type" .. index
                suffixFn = function(name) return mods .. name .. index end
            else
                virtual = virtual + 1
                local button = "fuicc" .. virtual
                typeKey = "type-" .. button
                suffixFn = function(name) return name .. "-" .. button end
                local variants = ui.KeyLayout and ui.KeyLayout.Variants(key) or { key }
                for _, name in ipairs(variants) do
                    local bindKey = mods:upper() .. name
                    if not seen[bindKey] then
                        seen[bindKey] = true
                        bindKey = bindKey:gsub("\\", "\\\\"):gsub("\"", "\\\"")
                        lines[#lines + 1] = ("self:SetBindingClick(true, \"%s\", self, \"%s\")"):format(bindKey, button)
                    end
                end
            end
            local action = binding.action
            if action == "spell" then
                local attr = suffixFn("macrotext")
                attrs[typeKey] = "macro"
                attrs[attr] = CC.BuildSpellMacro(binding.value, index == 1 and mods == "", opts)
                unitAttrs[#unitAttrs + 1] = attr
            elseif action == "menu_nocombat" then
                attrs[typeKey] = "menu"
                oocMenus[#oocMenus + 1] = typeKey
            elseif action == "macro" then
                attrs[typeKey] = "macro"
                attrs[suffixFn("macro")] = binding.value
            elseif action == "macrotext" then
                local attr = suffixFn("macrotext")
                attrs[typeKey] = "macro"
                attrs[attr] = binding.value
                if tostring(binding.value):find("@fuicc", 1, true) then
                    unitAttrs[#unitAttrs + 1] = attr
                end
            elseif action == "item" then
                attrs[typeKey] = "item"
                local slot = tonumber(binding.value)
                attrs[suffixFn("item")] = slot or tostring(binding.value)
            else
                attrs[typeKey] = action
            end
        end
    end
    if #unitAttrs > 0 then attrs["fuicc-attrs"] = table.concat(unitAttrs, "|") end
    if #oocMenus > 0 then attrs["fuicc-oocmenu"] = table.concat(oocMenus, "|") end
    return attrs, table.concat(lines, "\n")
end

---------------------------------------------------------------------------------------------------
-- Frames
---------------------------------------------------------------------------------------------------
local header = CreateFrame("Frame", "ForeverStockUIClickWrap", UIParent, "SecureHandlerStateTemplate")
if RegisterStateDriver then
    header:SetAttribute("_onstate-combatstate", [[
        COMBAT = (newstate == "true")
        if HOVER then
            local menus = HOVER:GetAttribute("fuicc-oocmenu")
            if menus then
                local val = COMBAT and nil or "menu"
                while menus do
                    local sep = strfind(menus, "|")
                    local k = sep and strsub(menus, 1, sep - 1) or menus
                    menus = sep and strsub(menus, sep + 1) or nil
                    if k and k ~= "" then HOVER:SetAttribute(k, val) end
                end
            end
        end
    ]])
    RegisterStateDriver(header, "combatstate", "[combat] true; false")
end
local frames = {}           -- frame -> { original = { attr = value|false }, applied = { attr = true } }
local stockNames = { "PlayerFrame", "PetFrame", "TargetFrame", "FocusFrame", "TargetFrameToT",
    "PartyMemberFrame1", "PartyMemberFrame2", "PartyMemberFrame3", "PartyMemberFrame4" }

local unitMenu = CreateFrame("Frame", "ForeverStockUIClickMenu", UIParent, "UIDropDownMenuTemplate")
local function showUnitMenu(self, unit)
    unit = unit or (self.GetAttribute and self:GetAttribute("unit"))
    if not unit or not UnitExists(unit) then return end
    local menu, name, id
    if UnitIsUnit(unit, "player") then
        menu = "SELF"
    elseif UnitIsUnit(unit, "pet") then
        menu = "PET"
    elseif UnitIsPlayer(unit) then
        id = UnitInRaid(unit)
        if id then
            menu, name = "RAID_PLAYER", GetRaidRosterInfo(id + 1)
        elseif UnitInParty(unit) then
            menu = "PARTY"
        else
            menu = "PLAYER"
        end
    else
        menu, name = "TARGET", RAID_TARGET_ICON
    end
    UIDropDownMenu_Initialize(unitMenu, function() UnitPopup_ShowMenu(unitMenu, menu, unit, name, id) end, "MENU")
    ToggleDropDownMenu(1, nil, unitMenu, "cursor", 0, 0)
end
CC.UnitMenu = showUnitMenu   -- the own group frames (GroupFrames.lua) open the same unit menu

-- Secure snippets. They all run in the environment of `header`, so HOVER (the button that owns the
-- key and wheel bindings right now) is shared by every wrapped button.
--   OnEnter: the previous owner loses its bindings first, even when the client never sent its
--            OnLeave (the grid was rebuilt under the cursor, the button was re-parented, ...).
--   OnLeave / OnHide: the button drops its own bindings and forgets itself.
--   OnClick: a key or wheel binding ("fuiccN") that fires while the cursor is not over the button is
--            a stale binding. The click is cancelled (no cast on the old unit) and the binding is
--            removed, so the next press of the key does what the key normally does.
local UNIT_SNIPPET = [[
    local unit = self:GetAttribute("unit")
    if not unit and self:GetAttribute("useparent-unit") then
        unit = self:GetParent():GetAttribute("unit")
        local suffix = self:GetAttribute("unitsuffix")
        if unit == "player" and suffix == "pet" then
            unit = "pet"
        elseif unit and suffix then
            unit = string.gsub(unit .. suffix, "^([^%d]+)([%d]+)[pP][eE][tT]", "%1pet%2")
        end
    end
    local vehicle
    if unit and UnitHasVehicleUI and UnitHasVehicleUI(unit) then
        if unit == "player" then
            vehicle = "pet"
        elseif strfind(unit, "^party%d+$") then
            vehicle = string.gsub(unit, "party", "partypet")
        elseif strfind(unit, "^raid%d+$") then
            vehicle = string.gsub(unit, "raid", "raidpet")
        end
    end
    local targetUnit = vehicle or unit
    if not targetUnit then
        self:ClearBindings()
        return false
    end
    local attrs = self:GetAttribute("fuicc-attrs")
    if attrs then
        while attrs do
            local sep = strfind(attrs, "|")
            local k = sep and strsub(attrs, 1, sep - 1) or attrs
            attrs = sep and strsub(attrs, sep + 1) or nil
            if k and k ~= "" then
                local value = self:GetAttribute(k)
                if value then
                    local updated = string.gsub(value, "@%w+", "@" .. targetUnit)
                    if value ~= updated then self:SetAttribute(k, updated) end
                end
            end
        end
    end
    return true
]]
local ENTER_SNIPPET = [[
    if HOVER and HOVER ~= self then HOVER:ClearBindings() end
    HOVER = self
    local menus = self:GetAttribute("fuicc-oocmenu")
    if menus then
        local val = COMBAT and nil or "menu"
        while menus do
            local sep = strfind(menus, "|")
            local k = sep and strsub(menus, 1, sep - 1) or menus
            menus = sep and strsub(menus, sep + 1) or nil
            if k and k ~= "" then self:SetAttribute(k, val) end
        end
    end
    local code = self:GetAttribute("fuicc-bind")
    if code then control:RunFor(self, code) end
    local unitCode = self:GetAttribute("fuicc-unit")
    if unitCode then control:RunFor(self, unitCode) end
]]
local LEAVE_SNIPPET = [[
    self:ClearBindings()
    if HOVER == self then HOVER = nil end
]]
local SHOW_SNIPPET = [[
    if HOVER == self and self:IsUnderMouse() then
        local code = self:GetAttribute("fuicc-bind")
        if code then control:RunFor(self, code) end
        local unitCode = self:GetAttribute("fuicc-unit")
        if unitCode then control:RunFor(self, unitCode) end
    end
]]
local ATTR_SNIPPET = [[
    if name == "unit" or name == "useparent-unit" or name == "unitsuffix" then
        if HOVER and HOVER:IsVisible() and HOVER:IsUnderMouse()
            and (HOVER == self or (HOVER:GetAttribute("useparent-unit") and HOVER:GetParent() == self)) then
            local code = HOVER:GetAttribute("fuicc-bind")
            if code then control:RunFor(HOVER, code) end
            local unitCode = HOVER:GetAttribute("fuicc-unit")
            if unitCode then control:RunFor(HOVER, unitCode) end
        end
    end
]]
local CLICK_SNIPPET = [[
    if type(button) == "string" and strsub(button, 1, 5) == "fuicc" and not self:IsUnderMouse() then
        self:ClearBindings()
        if HOVER == self then HOVER = nil end
        return false
    end
    local unitCode = self:GetAttribute("fuicc-unit")
    if unitCode and not control:RunFor(self, unitCode) then
        return false
    end
]]
CC.snippets = { enter = ENTER_SNIPPET, leave = LEAVE_SNIPPET, click = CLICK_SNIPPET, show = SHOW_SNIPPET,
    attr = ATTR_SNIPPET, unit = UNIT_SNIPPET }

-- The click guard needs IsUnderMouse in the restricted environment; asked once, out of combat.
local guardKnown, guardSupported = false, false
local function clickGuardSupported()
    if guardKnown then return guardSupported end
    if InCombatLockdown() or not header.Execute then return false end
    guardKnown = true
    pcall(header.Execute, header, [[ self:SetAttribute("fuicc-um", self.IsUnderMouse and 1 or 0) ]])
    guardSupported = header:GetAttribute("fuicc-um") == 1
    return guardSupported
end

-- For /fuikeys debug and the tests.
function CC.Support()
    clickGuardSupported()
    return { probed = guardKnown, guard = guardSupported }
end

-- Insecure safety net, only out of combat (in combat the secure snippets above do the work): drops
-- the override bindings of a button the cursor is not over.
-- Each ClearOverrideBindings makes the client fire UPDATE_BINDINGS, and every action button redraws its key
-- text on it (KeyLayout syncs too). So it is called only for a button the cursor entered since the last
-- release (state.bound, set by the plain OnEnter hook, which runs with the secure OnEnter that binds).
local function releaseBindings(frame, all)
    if InCombatLockdown() or not ClearOverrideBindings then return end
    local state = frames[frame]
    if state and not state.bound and not all then return end
    if state then state.bound = nil end
    ClearOverrideBindings(frame)
end

local function underCursor(frame)
    if not frame.IsVisible or not frame:IsVisible() then return false end
    if MouseIsOver then return MouseIsOver(frame) and true or false end
    return GetMouseFocus and GetMouseFocus() == frame or false
end

-- Clears bindings left on buttons the cursor is not over (all of them with `all`). Called right
-- before combat lockdown, after combat and on roster changes.
function CC.ReleaseStale(all)
    if InCombatLockdown() or not ClearOverrideBindings then return end
    for frame, state in pairs(frames) do
        if (all or state.bound) and (all or not underCursor(frame)) then releaseBindings(frame, all) end
    end
end

-- The client may register the clicks of its buttons again (its setup of a button): ours go back at once,
-- or after combat (RegisterForClicks is protected then). No cost while nobody calls it.
CC.stats = { reregistered = 0 }
function CC.ReassertClicks()
    if InCombatLockdown() then return end
    for frame, state in pairs(frames) do
        if state.clicks and frame.RegisterForClicks then
            state.registering = true
            frame:RegisterForClicks(state.clicks)
            state.registering = nil
        end
    end
end

local mouseoverUpdater = CreateFrame("Frame")
local function updateMouseover(self)
    self:SetScript("OnUpdate", nil)
    if InCombatLockdown() then
        self:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    self:UnregisterEvent("PLAYER_REGEN_ENABLED")
    if not (GetMouseFocus and header.SetFrameRef and header.Execute) then return end
    local frame = GetMouseFocus()
    if not frame or not frames[frame] or not frame:IsVisible() then frame = nil end
    if frame then
        header:SetFrameRef("fuicc-hover", frame)
        header:Execute([[
            local f = self:GetFrameRef("fuicc-hover")
            if f then
                if HOVER and HOVER ~= f then HOVER:ClearBindings() end
                HOVER = f
                local code = f:GetAttribute("fuicc-bind")
                if code then self:RunFor(f, code) end
                local unitCode = f:GetAttribute("fuicc-unit")
                if unitCode then self:RunFor(f, unitCode) end
            end
        ]])
    end
end
local function queueMouseoverUpdate()
    if InCombatLockdown() then
        mouseoverUpdater:RegisterEvent("PLAYER_REGEN_ENABLED")
    else
        mouseoverUpdater:SetScript("OnUpdate", updateMouseover)
    end
end
mouseoverUpdater:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_REGEN_ENABLED")
    queueMouseoverUpdate()
end)

local function wrap(frame)
    local state = frames[frame]
    if state.wrapped then return end
    state.wrapped = true
    if frame.RegisterForClicks then
        hooksecurefunc(frame, "RegisterForClicks", function(self)
            local own = frames[self]
            if not own or own.registering or not own.clicks then return end
            CC.stats.reregistered = CC.stats.reregistered + 1
            if InCombatLockdown() then
                ui.RunOutOfCombat("clickCastClicks", CC.ReassertClicks)
            else
                own.registering = true
                self:RegisterForClicks(own.clicks)
                own.registering = nil
            end
        end)
    end
    header:WrapScript(frame, "OnEnter", ENTER_SNIPPET)
    header:WrapScript(frame, "OnLeave", LEAVE_SNIPPET)
    header:WrapScript(frame, "OnHide", LEAVE_SNIPPET)
    header:WrapScript(frame, "OnShow", SHOW_SNIPPET)
    header:WrapScript(frame, "OnAttributeChanged", ATTR_SNIPPET)
    if clickGuardSupported() and frame:GetScript("OnClick") then
        header:WrapScript(frame, "OnClick", CLICK_SNIPPET)
        state.guarded = true
    end
    -- Plain (insecure) hooks: the hint panel learns that a unit frame is under the cursor, and the
    -- bindings are dropped once more out of combat in case the secure OnLeave was lost.
    frame:HookScript("OnEnter", function(self)
        local own = frames[self]
        if own then own.bound = true end
        if CC.SetHovered then CC.SetHovered(true) end
    end)
    frame:HookScript("OnLeave", function(self)
        if CC.SetHovered then CC.SetHovered(false) end
        releaseBindings(self)
    end)
    frame:HookScript("OnHide", function(self)
        if CC.SetHovered then CC.SetHovered(false) end
        releaseBindings(self)
        queueMouseoverUpdate()
    end)
    frame:HookScript("OnShow", queueMouseoverUpdate)
    frame:HookScript("OnAttributeChanged", function(_, name)
        if name == "unit" or name == "useparent-unit" or name == "unitsuffix" then queueMouseoverUpdate() end
    end)
end

local function applyTo(frame, attrs, snippet)
    local state = frames[frame]
    -- Restore what we changed before, then write the new plan.
    for attr in pairs(state.applied) do
        local original = state.original[attr]
        frame:SetAttribute(attr, original or nil)
        state.applied[attr] = nil
    end
    local enabled = live().enabled
    if enabled then
        for attr, value in pairs(attrs) do
            if state.original[attr] == nil then state.original[attr] = frame:GetAttribute(attr) or false end
            frame:SetAttribute(attr, value)
            state.applied[attr] = true
        end
        if not frame.menu then frame.menu = showUnitMenu end
        state.clicks = live().downClick == false and "AnyUp" or "AnyDown"
        state.registering = true
        frame:RegisterForClicks(state.clicks)
        state.registering = nil
    else
        state.clicks = nil
    end
    local bindCode = enabled and snippet or "self:ClearBindings()"
    frame:SetAttribute("fuicc-unit", UNIT_SNIPPET)
    frame:SetAttribute("fuicc-bind", bindCode)
    frame:SetAttribute("_onleave", "self:ClearBindings()")
    frame:SetAttribute("_onhide", "self:ClearBindings()")
    wrap(frame)
    -- The old set must not stay bound on a button that is under the cursor right now.
    releaseBindings(frame)
end

function CC.Attach(frame)
    if type(frame) ~= "table" or not frame.SetAttribute then return end
    if not frames[frame] then frames[frame] = { original = {}, applied = {} } end
    if InCombatLockdown() then
        ui.RunOutOfCombat("clickCastApply", CC.Apply)
        return
    end
    local attrs, snippet = CC.Plan(liveList())
    applyTo(frame, attrs, snippet)
end

function CC.Apply()
    if InCombatLockdown() then
        ui.RunOutOfCombat("clickCastApply", CC.Apply)
        return
    end
    CC.ForgetSettings()     -- the builder runs once for this pass (keys of new bindings, defaults)
    -- The own group frames (GroupFrames.lua): every pre-created button.
    if ui.GroupFrames and ui.GroupFrames.EachButton then
        ui.GroupFrames.EachButton(function(frame)
            if not frames[frame] then frames[frame] = { original = {}, applied = {} } end
        end)
    end
    local stock = live().stockFrames
    for _, name in ipairs(stockNames) do
        local frame = _G[name]
        if frame and (stock or frames[frame]) then
            if not frames[frame] then frames[frame] = { original = {}, applied = {} } end
            frames[frame].stock = true
        end
    end
    local attrs, snippet = CC.Plan(liveList())
    local empty = {}
    for frame, state in pairs(frames) do
        if state.stock and not stock then
            applyTo(frame, empty, "self:ClearBindings()")
        else
            applyTo(frame, attrs, snippet)
        end
    end
    queueMouseoverUpdate()
    ui.Fire("ClickCastChanged")
end

---------------------------------------------------------------------------------------------------
-- Hint panel: a translucent list "key combination — icon — name" of the active binding set.
-- Moves in Edit Mode (right click opens the click-casting page); shown always, in a group, only out
-- of combat or only while the cursor is over a unit frame.
---------------------------------------------------------------------------------------------------
local hints = CreateFrame("Frame", "ForeverStockUIClickHints", UIParent)
hints:SetWidth(200)
hints:SetHeight(40)
hints:SetPoint("LEFT", UIParent, "LEFT", 20, 120)
hints:SetClampedToScreen(true)
hints:EnableMouse(false)
hints:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1,
    insets = { left = 1, right = 1, top = 1, bottom = 1 } })
hints.title = hints:CreateFontString(nil, "OVERLAY")
hints.title:SetPoint("TOPLEFT", 8, -6)
hints.rows = {}
hints:Hide()
CC.hints = hints

local hovered, editing, inCombat = false, false, false
local keyOrder = { BUTTON1 = 1, BUTTON2 = 2, BUTTON3 = 3, BUTTON4 = 4, BUTTON5 = 5, MOUSEWHEELUP = 6, MOUSEWHEELDOWN = 7 }

local function hintRow(index)
    local row = hints.rows[index]
    if not row then
        row = CreateFrame("Frame", nil, hints)
        row.key = row:CreateFontString(nil, "OVERLAY")
        row.key:SetPoint("LEFT", 0, 0)
        row.key:SetJustifyH("RIGHT")
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        row.name = row:CreateFontString(nil, "OVERLAY")
        row.name:SetJustifyH("LEFT")
        hints.rows[index] = row
    end
    return row
end

-- Icon and readable name of a binding: spell, macro, item or a unit action.
function CC.BindingVisual(binding)
    local action, value = binding.action, binding.value or ""
    if action == "spell" then
        local name, icon = Suite.SpellInfo(value)
        return icon or (GetSpellTexture and GetSpellTexture(value)), name or value
    elseif action == "macro" then
        local index = GetMacroIndexByName and GetMacroIndexByName(value)
        if index and index > 0 then
            local _, icon = GetMacroInfo(index)
            return icon, value
        end
        return nil, value
    elseif action == "item" then
        local slot = tonumber(value)
        if slot and CC.SLOT_NAMES[slot] then
            local icon = GetInventoryItemTexture and GetInventoryItemTexture("player", slot)
            return icon or "Interface\\Icons\\INV_Misc_Bag_08", CC.SLOT_NAMES[slot]
        end
        local name, _, _, _, _, _, _, _, _, icon = GetItemInfo(value)
        return icon, name or value
    elseif action == "macrotext" then
        local spell = value:match("/cast%s+%b[]%s*([^\n;]+)") or value:match("/cast%s+([^\n;]+)")
        if spell then
            local name, icon = Suite.SpellInfo(spell:match("^%s*(.-)%s*$"))
            return icon or "Interface\\Icons\\INV_Misc_Note_01", name or spell
        end
        return "Interface\\Icons\\INV_Misc_Note_01", L("Макрос", "Macro")
    end
    local icons = { target = "Interface\\Icons\\Ability_Hunter_SniperShot", focus = "Interface\\Icons\\Ability_Hunter_MarkedForDeath",
        assist = "Interface\\Icons\\Ability_Warrior_Rampage", menu = "Interface\\Icons\\INV_Misc_Book_09",
        menu_nocombat = "Interface\\Icons\\INV_Misc_Book_09" }
    return icons[action], CC.actionNames[action] or action
end

local function sortedBindings()
    local list = {}
    for _, binding in ipairs(liveList()) do
        if binding.key then list[#list + 1] = binding end
    end
    table.sort(list, function(a, b)
        local ka, kb = keyOrder[a.key] or 50, keyOrder[b.key] or 50
        if ka ~= kb then return ka < kb end
        if (a.mods or "") ~= (b.mods or "") then return #(a.mods or "") < #(b.mods or "") end
        return tostring(a.key) < tostring(b.key)
    end)
    return list
end

local function hintsWanted()
    local db = live()
    local cfg = db.hints
    if editing then return true end
    if not cfg.enabled or not db.enabled then return false end
    local show = cfg.show
    if show == "hover" then return hovered end
    if show == "ooc" then return not inCombat end
    if show == "group" then return Suite.GroupType() ~= "solo" end
    return true
end

-- refreshHints() reads through live() (hover, combat and roster events); CC.RefreshHints() — options, edits,
-- callbacks — reads the settings in full first, as before.
local function refreshHints()
    local cfg = live().hints
    local list = sortedBindings()
    if not hintsWanted() or (#list == 0 and not editing) then
        hints:Hide()
        return
    end
    local font, size, icon = STANDARD_TEXT_FONT, cfg.fontSize, cfg.iconSize
    local bg, edge, keyColor = cfg.background, cfg.border, cfg.keyColor
    hints:SetScale(cfg.scale)
    hints:SetAlpha(editing and math.max(0.5, cfg.alpha or 1) or (cfg.alpha or 1))
    hints:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 0.55)
    hints:SetBackdropBorderColor(edge[1], edge[2], edge[3], edge[4] or 0.5)
    local top = 6
    if cfg.title then
        hints.title:SetFont(font, size, "OUTLINE")
        hints.title:SetTextColor(keyColor[1], keyColor[2], keyColor[3])
        hints.title:SetText(L("Назначенные клавиши", "Key bindings") .. (live().useCommon and ""
            or (" — " .. L("таланты ", "spec ") .. Suite.TalentGroup())))
        hints.title:Show()
        top = top + size + 6
    else
        hints.title:Hide()
    end
    if #list == 0 then
        list = { { key = "BUTTON1", mods = "shift-", action = "spell", value = L("Пример", "Example"), sample = true } }
    end
    -- Measure the key column so names line up.
    local keyWidth, nameWidth = 0, 0
    local rowHeight = math.max(icon, size + 2)
    for index, binding in ipairs(list) do
        local row = hintRow(index)
        row.key:SetFont(font, size, "OUTLINE")
        row.name:SetFont(font, size, "OUTLINE")
        row.key:SetText(CC.FormatKey(binding))
        local texture, name = CC.BindingVisual(binding)
        row.icon:SetTexture(texture or "Interface\\Icons\\INV_Misc_QuestionMark")
        row.name:SetText(name or "")
        keyWidth = math.max(keyWidth, row.key:GetStringWidth())
        nameWidth = math.max(nameWidth, row.name:GetStringWidth())
    end
    local columns = math.max(1, math.min(3, cfg.columns or 1))
    local perColumn = math.ceil(#list / columns)
    local columnWidth = keyWidth + 6 + icon + 6 + nameWidth + 12
    for index, row in ipairs(hints.rows) do
        if list[index] then
            local column, line = math.floor((index - 1) / perColumn), (index - 1) % perColumn
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", hints, "TOPLEFT", 8 + column * columnWidth, -top - line * (rowHeight + 2))
            row:SetWidth(columnWidth)
            row:SetHeight(rowHeight)
            row.key:SetWidth(keyWidth)
            row.key:SetTextColor(keyColor[1], keyColor[2], keyColor[3])
            row.icon:SetWidth(icon)
            row.icon:SetHeight(icon)
            row.icon:ClearAllPoints()
            row.icon:SetPoint("LEFT", row, "LEFT", keyWidth + 6, 0)
            row.name:ClearAllPoints()
            row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
            row.name:SetTextColor(1, 1, 1)
            row:Show()
        else
            row:Hide()
        end
    end
    hints:SetWidth(math.max(120, 16 + columns * columnWidth - 12))
    local titleWidth = cfg.title and hints.title:GetStringWidth() + 16 or 0
    if titleWidth > hints:GetWidth() then hints:SetWidth(titleWidth) end
    hints:SetHeight(top + perColumn * (rowHeight + 2) + 6)
    hints:Show()
end
function CC.RefreshHints()
    CC.ForgetSettings()
    -- On/off of the panel belongs to the talent set on screen (options, /fuikeys, the key). Not while a talent
    -- switch is pending: a profile bound to the new set is already in force then (CC.SwitchHintSet comes next).
    local group = CC.TalentGroup()
    if CC.liveSet == group then CC.HintSet(group).enabled = data().hints.enabled and true or false end
    return refreshHints()
end

-- On/off and place of the hint panel per talent set (2026-12-09): kept per character in
-- ForeverStockUIDB.clickHintSets["Name - Realm"][1|2] = { enabled, position, placed } (outside the suite profile:
-- a profile bound to a talent set switches before the panel does). CC.liveSet is the set whose state is on
-- screen. A talent switch (SuiteTalentsChanged) stores the panel's Edit Mode place for the old set and puts the
-- new set's on/off and place on screen; a set seen for the first time keeps what is shown. Login loads the set
-- in force (editLayout is shared by the characters that skipped the setup wizard); logout stores the place.
-- "placed" marks a stored place, so a place reset in Edit Mode (position nil) comes back as the stock place.
CC.HINTS_FRAME = "ForeverStockUIClickHints"
function CC.TalentGroup()
    return GetActiveTalentGroup and GetActiveTalentGroup() or 1
end

function CC.HintSet(group)
    local s = ui.Settings()
    if type(s.clickHintSets) ~= "table" then s.clickHintSets = {} end
    local key = Suite.CharKey()
    if type(s.clickHintSets[key]) ~= "table" then s.clickHintSets[key] = {} end
    local sets = s.clickHintSets[key]
    if type(sets[group]) ~= "table" then sets[group] = {} end
    return sets[group]
end

local function hintsConfig()
    local entry = CC.hintsEntry
    return entry and entry.config
end

-- The place on screen goes to the set's record.
function CC.StoreHintPlace(group)
    local config = hintsConfig()
    if not (config and group) then return end
    local set = CC.HintSet(group)
    local position = config.position
    set.position = type(position) == "table" and { position[1], position[2] } or nil
    set.placed = true
end

-- Returns true when another set came on screen.
function CC.SwitchHintSet(group)
    group = group or CC.TalentGroup()
    local old = CC.liveSet
    if old == group then return false end
    if old then CC.StoreHintPlace(old) end
    CC.liveSet = group
    local set = CC.HintSet(group)
    local cfg = data().hints
    if set.enabled == nil then
        set.enabled = cfg.enabled and true or false   -- first time: what is shown now
    else
        cfg.enabled = set.enabled
    end
    local config = hintsConfig()
    if config and set.placed then
        if type(set.position) == "table" then
            config.position = { set.position[1], set.position[2] }
            if ui.RefreshEditLayout then ui.RefreshEditLayout() end
        elseif config.position ~= nil and ui.EditMode and ui.EditMode.Reset then
            ui.EditMode.Reset(CC.HINTS_FRAME)   -- reset in Edit Mode while this set was on screen
        end
    end
    CC.RefreshHints()
    ui.Fire("ClickCastHintsToggled", cfg.enabled)
    return true
end

-- Quick on/off of the panel: /fuikeys, the key binding in Key Bindings → Forever UI, or the options.
function CC.ToggleHints(state)
    local cfg = data().hints
    if state == nil then state = not cfg.enabled end
    cfg.enabled = state and true or false
    CC.RefreshHints()
    ui.Fire("ClickCastHintsToggled", cfg.enabled)
    ui.Print(cfg.enabled and L("Подсказки клавиш включены.", "Key binding hints on.")
        or L("Подсказки клавиш выключены.", "Key binding hints off."))
end

-- /fuikeys debug: what the client supports and which button owns the key bindings now. ASCII only
-- (the chat of this client shows Cyrillic from addon prints as "?").
function CC.PrintDebug()
    local support = CC.Support()
    local owner = "?"
    if not InCombatLockdown() and header.Execute then
        pcall(header.Execute, header, [[ self:SetAttribute("fuicc-hover", HOVER and (HOVER:GetName() or "unnamed") or "none") ]])
        owner = tostring(header:GetAttribute("fuicc-hover"))
    end
    local count, guarded = 0, 0
    for _, state in pairs(frames) do
        count = count + 1
        if state.guarded then guarded = guarded + 1 end
    end
    local keys = {}
    for _, binding in ipairs(CC.List()) do
        if binding.key and not mouseIndex[binding.key] then keys[#keys + 1] = (binding.mods or ""):upper() .. binding.key end
    end
    print(("FUI click-cast: guard=%s probed=%s frames=%d guarded=%d owner=%s stock=%s"):format(
        tostring(support.guard), tostring(support.probed), count, guarded, owner, tostring(live().stockFrames)))
    if GetMouseFocus then
        local focus = GetMouseFocus()
        local fname = focus and focus.GetName and focus:GetName() or (focus and "unnamed" or "nil")
        local funit = focus and focus.GetAttribute and focus:GetAttribute("unit") or "-"
        local fbound = focus and frames[focus] and frames[focus].bound or false
        print(("FUI click-cast focus: %s wrapped=%s bound=%s unit=%s"):format(
            tostring(fname), tostring(focus ~= nil and frames[focus] ~= nil), tostring(fbound), tostring(funit)))
    end
    print(("FUI click-cast clicks: %s, re-registered by the client %d times"):format(
        live().downClick == false and "on release (AnyUp)" or "on press (AnyDown)", CC.stats.reregistered))
    print("FUI click-cast keys: " .. (#keys > 0 and table.concat(keys, ", ") or "none"))
    if GetBindingAction and #keys > 0 then
        local eff = {}
        for i = 1, math.min(3, #keys) do
            eff[#eff + 1] = keys[i] .. "=" .. tostring(GetBindingAction(keys[i], true))
        end
        print("FUI click-cast effective: " .. table.concat(eff, ", "))
    end
    local KL = ui.KeyLayout
    if KL then
        print(("FUI both layouts: %s, twins=%d refused=%d kept=%d (player's own Russian keys)"):format(
            KL.Enabled() and "on" or "off", KL.stats.made, KL.stats.refused, KL.stats.kept))
    end
end

-- Key binding hook (Bindings.xml) and slash command.
BINDING_HEADER_FOREVERUI = "Forever UI"
BINDING_NAME_FOREVERUI_TOGGLE_KEYHINTS = L("Подсказки назначения клавиш: вкл/выкл", "Key binding hints: on/off")
function ForeverStockUI_ToggleKeyHints() CC.ToggleHints() end
SLASH_FOREVERUIKEYS1 = "/fuikeys"
SlashCmdList.FOREVERUIKEYS = function(input)
    local arg = (input or ""):lower():match("^%s*(%S*)")
    if arg == "on" or arg == "вкл" then
        CC.ToggleHints(true)
    elseif arg == "off" or arg == "выкл" then
        CC.ToggleHints(false)
    elseif arg == "debug" then
        CC.PrintDebug()
    elseif arg == "test" and ui.KeyLayout then
        ui.KeyLayout.StartTest()
    else
        CC.ToggleHints()
    end
end

function CC.SetHovered(state)
    if hovered == state then return end
    hovered = state
    if live().hints.show == "hover" then refreshHints() end
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_LOGIN", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PARTY_MEMBERS_CHANGED",
    "RAID_ROSTER_UPDATE", "PLAYER_LOGOUT" }) do
    events:RegisterEvent(event)
end
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        CC.Apply()
        if ui.RegisterEditFrame then
            local entry = ui.RegisterEditFrame(hints, L("Подсказки клавиш", "Key binding hints"), "clickcast")
            if entry then entry.onRightClick = function() ui.OpenOptions("clickcast") end end
            CC.hintsEntry = entry
        end
        -- On/off and place of the talent set in force.
        CC.liveSet = nil
        CC.SwitchHintSet()
    elseif event == "PLAYER_LOGOUT" then
        CC.StoreHintPlace(CC.liveSet)
        return
    elseif event == "PLAYER_REGEN_DISABLED" then
        inCombat = true
        CC.ReleaseStale()
    elseif event == "PLAYER_REGEN_ENABLED" then
        inCombat = false
        CC.ReleaseStale()
    else
        -- Roster events come in bursts (several per player who leaves or joins): one pass on the next frame.
        CC.QueueRoster()
        return
    end
    refreshHints()
end)

local rosterPending = false
function CC.QueueRoster()
    if rosterPending then return end
    rosterPending = true
    events:SetScript("OnUpdate", function(self)
        self:SetScript("OnUpdate", nil)
        rosterPending = false
        CC.ReleaseStale()
        refreshHints()
    end)
end
if ForeverStockUIEditMode then
    ForeverStockUIEditMode:HookScript("OnShow", function()
        editing = true
        CC.RefreshHints()
        if ui.RefreshEditLayout then ui.RefreshEditLayout() end
    end)
    ForeverStockUIEditMode:HookScript("OnHide", function()
        editing = false
        CC.RefreshHints()
    end)
end
ui.RegisterCallback("ClickCastChanged", function() CC.RefreshHints() end, "ClickCastHints")
ui.RegisterCallback("SuiteSpellsChanged", function() CC.RefreshHints() end, "ClickCastHintsSpells")
ui.RegisterCallback("SuiteProfileChanged", function() CC.Apply() end, "ClickCastProfile")
ui.RegisterCallback("SuiteTalentsChanged", function()
    if not data().useCommon then CC.Apply() else CC.RefreshHints() end
    -- Another talent set: its on/off and place of the hint panel.
    CC.SwitchHintSet()
end, "ClickCastTalents")
