-- ForeverUI Cooldown Settings Window:
-- WoW Forever bronze chrome with class portrait medallion, search bar + gear menu, 3 right-side vertical tabs
-- (Cooldowns, Buffs, Options & Alerts), collapsible sections (Essential/Utility/Tracked Buffs/Tracked Bars/
-- Items/Not Displayed), drag-and-drop & right-click spell movement, localized spec dropdown, and Revert.
local _, ui = ...
local L, W, S = ui.L, ui.Widgets, ui.Style

local CSUI = {}
ui.CooldownSettingsUI = CSUI

local WIDTH, HEIGHT = 354, 524
local win, winChrome, searchBox, scroll, revertBtn, specText, sideTabs, addItemBtn
local activeTab = "cooldowns"
local searchNeedle = ""
local showUnlearned = true
local collapsed = {}
local snapshotGroups, snapshotHidden
local viewedClass, viewedTree
local midArt = "Interface\\AddOns\\ForeverUI\\Art\\MidCast\\"
local CLASS_ART = "Interface\\AddOns\\ForeverUI\\Art\\DamageMeter"
local CLASS_SPRITES = {
    DEATHKNIGHT = { 272 / 1024, 400 / 1024, 248 / 512, 376 / 512 },
    DRUID       = { 402 / 1024, 530 / 1024, 248 / 512, 376 / 512 },
    HUNTER      = { 532 / 1024, 660 / 1024, 248 / 512, 376 / 512 },
    MAGE        = { 662 / 1024, 790 / 1024, 248 / 512, 376 / 512 },
    PALADIN     = { 792 / 1024, 920 / 1024, 248 / 512, 376 / 512 },
    PRIEST      = { 0 / 1024, 128 / 1024, 378 / 512, 506 / 512 },
    ROGUE       = { 130 / 1024, 258 / 1024, 378 / 512, 506 / 512 },
    SHAMAN      = { 260 / 1024, 388 / 1024, 378 / 512, 506 / 512 },
    WARLOCK     = { 390 / 1024, 518 / 1024, 378 / 512, 506 / 512 },
    WARRIOR     = { 520 / 1024, 648 / 1024, 378 / 512, 506 / 512 },
}
local ALL_CLASSES = {
    "WARRIOR", "PALADIN", "PRIEST", "DRUID", "SHAMAN",
    "MAGE", "WARLOCK", "HUNTER", "ROGUE", "DEATHKNIGHT",
}
local itemPool, barPool, headerPool, dropZonePool = {}, {}, {}, {}
local dropZones = {}
local dragGhost, dragState

local function CDM() return ui.CooldownManager end
local function Suite() return ui.Suite end

local CLASS_FALLBACK = {
    WARRIOR = L("Воин", "Warrior"), PALADIN = L("Паладин", "Paladin"), HUNTER = L("Охотник", "Hunter"),
    ROGUE = L("Разбойник", "Rogue"), PRIEST = L("Жрец", "Priest"), DEATHKNIGHT = L("Рыцарь смерти", "Death Knight"),
    SHAMAN = L("Шаман", "Shaman"), MAGE = L("Маг", "Mage"), WARLOCK = L("Чернокнижник", "Warlock"), DRUID = L("Друид", "Druid"),
}

local CLASS_ICONS = {
    WARRIOR = "Interface\\Icons\\INV_Sword_27",
    PALADIN = "Interface\\Icons\\Spell_Holy_DevotionAura",
    HUNTER = "Interface\\Icons\\INV_Weapon_Bow_07",
    ROGUE = "Interface\\Icons\\INV_ThrowingKnife_04",
    PRIEST = "Interface\\Icons\\Spell_Holy_WordFortitude",
    DEATHKNIGHT = "Interface\\Icons\\Spell_Deathknight_ClassIcon",
    SHAMAN = "Interface\\Icons\\Spell_Nature_BloodLust",
    MAGE = "Interface\\Icons\\INV_Staff_13",
    WARLOCK = "Interface\\Icons\\Spell_Nature_FaerieFire",
    DRUID = "Interface\\Icons\\Ability_Druid_Maul",
}

local function localizedClass(class)
    local names = LOCALIZED_CLASS_NAMES_MALE
    return (names and names[class]) or CLASS_FALLBACK[class] or class or ""
end

local function setClassPortrait(chrome, classOverride)
    if not chrome then return end
    local class = classOverride or (UnitClass and select(2, UnitClass("player")))
    local sp = class and CLASS_SPRITES[class]
    if sp and chrome.portrait then
        chrome.portrait:SetTexture(CLASS_ART)
        chrome.portrait:SetTexCoord(sp[1], sp[2], sp[3], sp[4])
        chrome.portrait:Show()
    else
        chrome:SetPortrait((class and CLASS_ICONS[class]) or "Interface\\Icons\\INV_Misc_QuestionMark")
    end
end

local function deepCopy(v)
    if type(v) ~= "table" then return v end
    local r = {}
    for k, val in pairs(v) do r[k] = deepCopy(val) end
    return r
end

local function sameValue(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) ~= "table" then return a == b end
    for k, v in pairs(a) do if not sameValue(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end

local function findGroupByKey(key)
    local cdm = CDM()
    if not cdm then return nil end
    for _, g in ipairs(cdm.Groups()) do
        if g.preset == key or g.id == key then return g end
    end
    if key == "essential" then return cdm.Groups()[1] end
    if key == "utility" then return cdm.Groups()[2] end
    if key == "buffs" then return cdm.Groups()[3] end
    if key == "bars" then return cdm.Groups()[4] end
    return nil
end

local function describeSpell(entry)
    local s = Suite()
    local raw = tostring(entry.spell or "")
    if raw:match("^slot:(%d+)$") then
        local slot = tonumber(raw:match("^slot:(%d+)$"))
        local tex = GetInventoryItemTexture and GetInventoryItemTexture("player", slot)
        return L("Слот ", "Slot ") .. slot, tex or "Interface\\Icons\\INV_Misc_QuestionMark"
    elseif raw:match("^item:(%d+)$") then
        local id = tonumber(raw:match("^item:(%d+)$"))
        local name, _, _, _, _, _, _, _, _, tex = GetItemInfo and GetItemInfo(id)
        return name or raw, tex or "Interface\\Icons\\INV_Misc_QuestionMark"
    end
    local first = raw
    if s and s.ParseSpellList then
        first = s.ParseSpellList(raw)[1]
    else
        first = tonumber(raw) or raw
    end
    local name, icon
    if s and s.SpellInfo then
        name, icon = s.SpellInfo(first)
    end
    if not icon and GetSpellInfo and first then
        local sn, _, sic = GetSpellInfo(first)
        name = name or sn
        icon = sic
    end
    return entry.label or name or raw, icon or "Interface\\Icons\\INV_Misc_QuestionMark"
end

local function tabOfKey(key)
    if key == "buffs" or key == "bars" or key == "not_displayed_buff" then return "buffs" end
    return "cooldowns"
end

local function spellKeyOf(entry)
    local s = Suite()
    local first = s and s.ParseSpellList and s.ParseSpellList(entry.spell)[1] or entry.spell
    return tostring(first or "")
end

local function hiddenList(tab)
    local cdm = CDM()
    if not cdm or not cdm.Data then return {} end
    local d = cdm.Data()
    if type(d.hidden) ~= "table" then d.hidden = {} end
    if type(d.hidden[tab]) ~= "table" then d.hidden[tab] = {} end
    return d.hidden[tab]
end

local function collectNotDisplayed(tab)
    local cdm = CDM()
    if not cdm then return {} end
    local class = viewedClass or (cdm.CurrentSpec and cdm.CurrentSpec()) or select(2, UnitClass("player"))
    local preset = cdm.presets and cdm.presets[class]

    local used = {}
    local tabKeys = tab == "buffs" and { "buffs", "bars" } or { "essential", "utility" }
    for _, key in ipairs(tabKeys) do
        local g = findGroupByKey(key)
        if g then
            for _, it in ipairs(g.items or {}) do
                local k = spellKeyOf(it)
                if k ~= "" then used[k] = true end
            end
        end
    end

    local out, seen = {}, {}
    for _, it in ipairs(hiddenList(tab)) do
        local k = spellKeyOf(it)
        if k ~= "" and not used[k] and not seen[k] then
            seen[k] = true
            local copy = deepCopy(it)
            copy._userHidden = true
            out[#out + 1] = copy
        end
    end

    if preset then
        local function scanBucket(bucket)
            if not bucket then return end
            for _, listKey in ipairs(tabKeys) do
                for _, it in ipairs(bucket[listKey] or {}) do
                    local k = spellKeyOf(it)
                    if k ~= "" and not used[k] and not seen[k] then
                        seen[k] = true
                        out[#out + 1] = deepCopy(it)
                    end
                end
            end
        end
        scanBucket(preset.all)
        for i = 1, 3 do scanBucket(preset[i]) end
    end
    return out
end

local function collectItems(tab)
    local cdm = CDM()
    if not cdm then return {} end
    local out = {}
    local targetKeys = tab == "buffs" and { "buffs", "bars" } or { "essential", "utility" }
    for _, key in ipairs(targetKeys) do
        local g = findGroupByKey(key)
        if g then
            for i, it in ipairs(g.items or {}) do
                local sp = tostring(it.spell or "")
                if sp:match("^item:") or sp:match("^slot:") then
                    out[#out + 1] = { groupId = g.id, index = i, entry = it }
                end
            end
        end
    end
    return out
end

local function addHidden(tab, entryData)
    if not entryData then return end
    local k = spellKeyOf(entryData)
    if k == "" then return end
    local list = hiddenList(tab)
    for _, it in ipairs(list) do
        if spellKeyOf(it) == k then return end
    end
    local copy = deepCopy(entryData)
    copy._userHidden = nil
    list[#list + 1] = copy
end

local function removeHidden(tab, entryData)
    if not entryData then return end
    local k = spellKeyOf(entryData)
    if k == "" then return end
    local list = hiddenList(tab)
    for i = #list, 1, -1 do
        if spellKeyOf(list[i]) == k then table.remove(list, i) end
    end
end

function CSUI.MoveSpell(fromGroupId, index, toGroupKey, entryData, insertIndex)
    local cdm = CDM()
    if not cdm then return end
    if toGroupKey == "not_displayed" then
        if fromGroupId and index then
            local src = cdm.Group(fromGroupId)
            local copy = src and src.items and src.items[index] and deepCopy(src.items[index]) or entryData
            local tab = tabOfKey((src and src.preset) or activeTab)
            cdm.RemoveItem(fromGroupId, index)
            addHidden(tab, copy)
        else
            return
        end
    else
        local dst = findGroupByKey(toGroupKey)
        if not dst then return end
        if fromGroupId and index then
            local src = cdm.Group(fromGroupId)
            if src and src.items and src.items[index] then
                entryData = deepCopy(src.items[index])
                cdm.RemoveItem(fromGroupId, index)
                if fromGroupId == dst.id and insertIndex and insertIndex > index then
                    insertIndex = insertIndex - 1
                end
            end
        end
        if entryData then
            local clean = deepCopy(entryData)
            clean._userHidden = nil
            dst.items = dst.items or {}
            local pos = insertIndex and math.max(1, math.min(#dst.items + 1, insertIndex)) or (#dst.items + 1)
            table.insert(dst.items, pos, clean)
            removeHidden(tabOfKey(toGroupKey), clean)
            removeHidden(activeTab, clean)
        end
    end
    cdm.Rebuild()
    CSUI.Refresh()
end

local function isDirty()
    local cdm = CDM()
    if not cdm or not snapshotGroups then return false end
    return not sameValue(cdm.Data().groups, snapshotGroups) or not sameValue(cdm.Data().hidden, snapshotHidden)
end

function CSUI.ApplyClassPreset(class, tree)
    local cdm = CDM()
    if not cdm or not cdm.presets or not cdm.presets[class] then return false end
    local preset = cdm.presets[class]
    tree = tree or 1
    local d = cdm.Data and cdm.Data()
    for _, key in ipairs({ "essential", "utility", "buffs", "bars" }) do
        local g = findGroupByKey(key)
        if g then
            local list = {}
            local function append(src)
                for _, it in ipairs(src or {}) do
                    local copy = deepCopy(it)
                    copy.class, copy.spec = "", 0
                    list[#list + 1] = copy
                end
            end
            if preset[tree] then append(preset[tree][key]) end
            if preset.all then append(preset.all[key]) end
            g.items = list
        end
    end
    if d then d.hidden = {} end
    viewedClass, viewedTree = class, tree
    if winChrome then setClassPortrait(winChrome, class) end
    if cdm.Rebuild then cdm.Rebuild() end
    CSUI.Refresh()
    return true
end

function CSUI.Revert()
    local cdm = CDM()
    if not cdm or not snapshotGroups then return end
    local d = cdm.Data()
    d.groups = deepCopy(snapshotGroups)
    d.hidden = deepCopy(snapshotHidden)
    cdm.Rebuild()
    CSUI.Refresh()
end

local function openSpellMenu(owner, groupId, index, entryData)
    local items = {}
    if groupId then
        items[#items + 1] = { kind = "action", text = L("Переместить выше", "Move Earlier"), onClick = function()
            CDM().MoveItem(groupId, index, -1); CDM().Rebuild(); CSUI.Refresh()
        end }
        items[#items + 1] = { kind = "action", text = L("Переместить ниже", "Move Later"), onClick = function()
            CDM().MoveItem(groupId, index, 1); CDM().Rebuild(); CSUI.Refresh()
        end }
        items[#items + 1] = { kind = "divider" }
    end
    local targets = {
        { "essential", L("В Важные (Essential)", "Move to Essential") },
        { "utility", L("В Утилити (Utility)", "Move to Utility") },
        { "buffs", L("В Отслеживаемые баффы", "Move to Tracked Buffs") },
        { "bars", L("В Отслеживаемые полосы", "Move to Tracked Bars") },
    }
    for _, t in ipairs(targets) do
        local key, label = t[1], t[2]
        local g = findGroupByKey(key)
        if g and g.id ~= groupId then
            items[#items + 1] = { kind = "action", text = label, onClick = function()
                CSUI.MoveSpell(groupId, index, key, deepCopy(entryData))
            end }
        end
    end
    if groupId then
        items[#items + 1] = { kind = "divider" }
        items[#items + 1] = { kind = "action", text = L("Скрыть (в Not Displayed)", "Hide (Not Displayed)"), color = S.danger, onClick = function()
            CSUI.MoveSpell(groupId, index, "not_displayed", nil)
        end }
    end
    W.OpenMenu(owner, items, 200)
end

local function clearPool(pool)
    for _, f in ipairs(pool) do f:Hide() end
end

local function ensureDragGhost()
    if dragGhost then return dragGhost end
    local g = CreateFrame("Frame", nil, UIParent)
    g:SetFrameStrata("FULLSCREEN_DIALOG")
    g:SetSize(36, 36)
    g:EnableMouse(false)
    g:Hide()
    g.icon = g:CreateTexture(nil, "ARTWORK")
    g.icon:SetPoint("TOPLEFT", 2, -2)
    g.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    g.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    g.rim = g:CreateTexture(nil, "OVERLAY")
    W.ApplyUV(g.rim, W.UV.slotRim)
    g.rim:SetAllPoints(g)
    dragGhost = g
    return g
end

local function cursorUIPos()
    local x, y = GetCursorPosition()
    local s = UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale() or 1
    return x / s, y / s
end

local function pointInFrame(f, x, y)
    if not f or not f:IsShown() then return false end
    local l, r, b, t = f:GetLeft(), f:GetRight(), f:GetBottom(), f:GetTop()
    if not (l and r and b and t) then return false end
    return x >= l and x <= r and y >= b and y <= t
end

local function cancelDrag()
    if dragGhost then
        dragGhost:SetScript("OnUpdate", nil)
        dragGhost:Hide()
    end
    for _, z in ipairs(dropZones) do
        if z.hl then z.hl:Hide() end
    end
    if dragState and dragState.sourceBtn then
        dragState.sourceBtn:SetAlpha(1)
    end
    dragState = nil
end

local function updateDragGhost()
    if not dragState or not dragGhost then return end
    local cx, cy = cursorUIPos()
    dragGhost:ClearAllPoints()
    dragGhost:SetPoint("CENTER", UIParent, "BOTTOMLEFT", cx, cy)
    for _, z in ipairs(dropZones) do
        if z.hl then
            if pointInFrame(z.frame, cx, cy) then z.hl:Show() else z.hl:Hide() end
        end
    end
end

local function startDrag(btn)
    local d = btn and btn._dragData
    if not d then return end
    local g = ensureDragGhost()
    dragState = {
        groupId = d.groupId,
        index = d.index,
        secKey = d.secKey,
        targetKey = d.targetKey,
        entry = deepCopy(d.entry),
        sourceBtn = btn,
    }
    g.icon:SetTexture(d.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
    btn:SetAlpha(0.35)
    if GameTooltip_Hide then GameTooltip_Hide() end
    g:Show()
    g:SetScript("OnUpdate", updateDragGhost)
    updateDragGhost()
end

local function finishDrag(overrideX, overrideY)
    if not dragState then return end
    local state = dragState
    local cx, cy = overrideX, overrideY
    if not (cx and cy) then cx, cy = cursorUIPos() end
    local hitZone
    for _, z in ipairs(dropZones) do
        if pointInFrame(z.frame, cx, cy) then
            hitZone = z
            break
        end
    end
    cancelDrag()
    if not hitZone then return end
    local insertIdx
    for _, b in ipairs(hitZone.buttons) do
        if b._dragData and pointInFrame(b, cx, cy) then
            insertIdx = b._dragData.index
            break
        end
    end
    if hitZone.targetKey ~= state.targetKey or (insertIdx and state.groupId and hitZone.groupId == state.groupId and insertIdx ~= state.index) then
        CSUI.MoveSpell(state.groupId, state.index, hitZone.targetKey, state.entry, insertIdx)
    end
end

CSUI._finishDragAt = finishDrag

local function cursorEntryFor(targetKey)
    if not GetCursorInfo then return nil end
    local kind, a, b = GetCursorInfo()
    local entryKind = (targetKey == "buffs" or targetKey == "bars") and "buff" or "cooldown"
    if kind == "spell" then
        local link = GetSpellLink and GetSpellLink(a, b)
        local id = link and tonumber(link:match("spell:(%d+)"))
        local name = GetSpellName and GetSpellName(a, b)
        local sp = id or name
        if not sp then return nil end
        if (targetKey == "essential" or targetKey == "utility") and cdm and cdm.IsDotSpell and cdm.IsDotSpell(sp) then
            return {
                kind = "debuff", spell = sp, unit = "target", warn = 3, showMissing = true,
                glowMissing = true, glowExpire = true, hideUnknown = true, class = "", spec = 0,
            }
        end
        return { kind = entryKind, spell = sp, class = "", spec = 0 }
    elseif kind == "item" and a then
        return { kind = entryKind, spell = "item:" .. tostring(a), class = "", spec = 0 }
    end
    return nil
end

function CSUI.AcceptCursorDrop(targetKey, insertIndex)
    if targetKey == "items_cooldowns" then targetKey = "essential"
    elseif targetKey == "items_buffs" then targetKey = "buffs" end
    if not targetKey or targetKey == "not_displayed" then return false end
    local entry = cursorEntryFor(targetKey)
    if not entry then return false end
    local dst = findGroupByKey(targetKey)
    if not dst then return false end
    local k = spellKeyOf(entry)
    local exists = false
    for _, it in ipairs(dst.items or {}) do
        if spellKeyOf(it) == k then exists = true break end
    end
    if not exists then
        CSUI.MoveSpell(nil, nil, targetKey, entry, insertIndex)
    end
    if ClearCursor then ClearCursor() end
    return true
end

local function getDropZone(parent, idx)
    local dz = dropZonePool[idx]
    if not dz then
        dz = CreateFrame("Frame", nil, parent)
        dz:EnableMouse(true)
        dz:EnableMouseWheel(true)
        dz:SetScript("OnMouseWheel", function(_, delta) scroll:ForeverScroll(delta) end)
        dz:SetScript("OnReceiveDrag", function(self) CSUI.AcceptCursorDrop(self._targetKey) end)
        dz:SetScript("OnMouseUp", function(self, btn)
            if btn == "LeftButton" then CSUI.AcceptCursorDrop(self._targetKey) end
        end)
        dz:SetScript("OnEnter", function(self)
            local k = GetCursorInfo and GetCursorInfo()
            if (k == "spell" or k == "item") and self._targetKey ~= "not_displayed" then
                self.hl:Show()
            end
        end)
        dz:SetScript("OnLeave", function(self)
            if not dragState then self.hl:Hide() end
        end)
        dz.hl = dz:CreateTexture(nil, "BACKGROUND")
        dz.hl:SetTexture("Interface\\Buttons\\WHITE8X8")
        dz.hl:SetVertexColor(0.95, 0.78, 0.25, 0.14)
        dz.hl:SetAllPoints(dz)
        dz.hl:Hide()
        dropZonePool[idx] = dz
    else
        dz:SetParent(parent)
        dz.hl:Hide()
    end
    dz:SetFrameLevel(parent:GetFrameLevel())
    return dz
end

local function getIconBtn(parent, idx)
    local b = itemPool[idx]
    if not b then
        b = CreateFrame("Button", nil, parent)
        b:SetSize(36, 36)
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        b:RegisterForDrag("LeftButton")
        b:SetScript("OnDragStart", startDrag)
        b:SetScript("OnDragStop", function() finishDrag() end)
        b:SetScript("OnReceiveDrag", function(self)
            local d = self._dragData
            if d then CSUI.AcceptCursorDrop(d.targetKey, d.index) end
        end)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetPoint("TOPLEFT", 2, -2)
        b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b.rim = b:CreateTexture(nil, "OVERLAY")
        W.ApplyUV(b.rim, W.UV.slotRim)
        b.rim:SetAllPoints(b)
        b.hl = b:CreateTexture(nil, "HIGHLIGHT")
        b.hl:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
        b.hl:SetBlendMode("ADD")
        b.hl:SetAllPoints(b)
        itemPool[idx] = b
    end
    b:SetParent(parent)
    return b
end

local function getBarBtn(parent, idx)
    local b = barPool[idx]
    if not b then
        b = CreateFrame("Button", nil, parent)
        b:SetHeight(24)
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        b:RegisterForDrag("LeftButton")
        b:SetScript("OnDragStart", startDrag)
        b:SetScript("OnDragStop", function() finishDrag() end)
        b:SetScript("OnReceiveDrag", function(self)
            local d = self._dragData
            if d then CSUI.AcceptCursorDrop(d.targetKey, d.index) end
        end)
        b.iconFrame = CreateFrame("Frame", nil, b)
        b.iconFrame:SetSize(24, 24)
        b.iconFrame:SetPoint("LEFT", 0, 0)
        b.icon = b.iconFrame:CreateTexture(nil, "ARTWORK")
        b.icon:SetPoint("TOPLEFT", 2, -2)
        b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b.rim = b.iconFrame:CreateTexture(nil, "OVERLAY")
        W.ApplyUV(b.rim, W.UV.slotRim)
        b.rim:SetAllPoints(b.iconFrame)
        b.fill = CreateFrame("Frame", nil, b)
        b.fill:SetPoint("LEFT", b.iconFrame, "RIGHT", 6, 0)
        b.fill:SetPoint("RIGHT", b, "RIGHT", 0, 0)
        b.fill:SetHeight(20)
        b.bg = b.fill:CreateTexture(nil, "BACKGROUND")
        b.bg:SetTexture("Interface\\Buttons\\WHITE8X8")
        b.bg:SetVertexColor(0.04, 0.03, 0.02, 0.94)
        b.bg:SetPoint("TOPLEFT", 2, -2)
        b.bg:SetPoint("BOTTOMRIGHT", -2, 2)
        b.barTex = b.fill:CreateTexture(nil, "ARTWORK")
        b.barTex:SetTexture((Suite() and Suite().art and Suite().art.bar) or "Interface\\Buttons\\WHITE8X8")
        b.barTex:SetVertexColor(0.90, 0.45, 0.14, 0.95)
        b.barTex:SetPoint("TOPLEFT", 2, -2)
        b.barTex:SetPoint("BOTTOMRIGHT", -2, 2)
        b.barBorderFrame = CreateFrame("Frame", nil, b.fill)
        b.barBorderFrame:SetAllPoints(b.fill)
        b.barBorderFrame:SetFrameLevel(b.fill:GetFrameLevel() + 2)
        b.barBorder = b.barBorderFrame:CreateTexture(nil, "ARTWORK")
        b.barBorder:SetTexture(midArt .. "uicastingbarborder-atlas")
        b.barBorder:SetTexCoord(0, 428 / 512, 0, 0.0625)
        b.barBorder:SetPoint("TOPLEFT", -2, 2)
        b.barBorder:SetPoint("BOTTOMRIGHT", 2, -2)
        b.text = W.Text(b.barBorderFrame, W.fonts.label)
        b.text:SetPoint("LEFT", 10, 0)
        b.text:SetPoint("RIGHT", -10, 0)
        b.text:SetTextColor(1, 1, 1)
        barPool[idx] = b
    end
    b:SetParent(parent)
    return b
end

local function getHeader(parent, idx, title, key)
    local h = headerPool[idx]
    local onToggle = function(isCol)
        collapsed[key] = isCol
        CSUI.Refresh()
    end
    if not h then
        h = W.CollapsibleSection(parent, title, collapsed[key], onToggle)
        headerPool[idx] = h
    else
        h:SetParent(parent)
        h:Configure(title, collapsed[key], onToggle)
    end
    return h
end

function CSUI.Refresh()
    if not win or not win:IsShown() then return end
    local cdm = CDM()
    if not cdm then return end

    cancelDrag()
    clearPool(itemPool)
    clearPool(barPool)
    clearPool(headerPool)
    clearPool(dropZonePool)
    dropZones = {}
    if addItemBtn then addItemBtn:Hide() end

    local child = scroll.child
    local w = (scroll:GetWidth() or 290) - 8
    local y = -4
    local iconIdx, barIdx, hdrIdx, dzIdx = 0, 0, 0, 0
    local needle = W.Fold(searchNeedle or "")

    local function matchesFilter(entry)
        if needle == "" then return true end
        local name = describeSpell(entry)
        return W.Fold(name):find(needle, 1, true) ~= nil
    end

    local function drawSection(secKey, title, items, groupId, isBars)
        local topY = y
        hdrIdx = hdrIdx + 1
        local hdr = getHeader(child, hdrIdx, title, secKey)
        hdr:ClearAllPoints()
        hdr:SetPoint("TOPLEFT", 2, y)
        hdr:SetWidth(w)
        hdr:Show()
        y = y - 28

        local targetKey = (secKey == "not_displayed_cd" or secKey == "not_displayed_buff") and "not_displayed" or secKey
        hdr:SetScript("OnReceiveDrag", function() CSUI.AcceptCursorDrop(targetKey) end)
        dzIdx = dzIdx + 1
        local dz = getDropZone(child, dzIdx)
        dz._targetKey = targetKey
        local zone = { secKey = secKey, targetKey = targetKey, groupId = groupId, frame = dz, hl = dz.hl, buttons = {} }
        dropZones[#dropZones + 1] = zone

        if collapsed[secKey] then
            dz:ClearAllPoints()
            dz:SetPoint("TOPLEFT", 2, topY)
            dz:SetSize(w, 28)
            dz:Show()
            return
        end

        local shownCount = 0
        local cols = math.max(1, math.floor((w - 4) / 40))
        local startY = y
        for i, entry in ipairs(items or {}) do
            local active = cdm.EntryActive and cdm.EntryActive(entry) or true
            if (showUnlearned or active or entry._userHidden) and matchesFilter(entry) then
                shownCount = shownCount + 1
                local name, tex = describeSpell(entry)
                if isBars then
                    barIdx = barIdx + 1
                    local b = getBarBtn(child, barIdx)
                    b:ClearAllPoints()
                    b:SetPoint("TOPLEFT", 6, y)
                    b:SetWidth(w - 12)
                    b.icon:SetTexture(tex)
                    b.text:SetText(name)
                    b:SetAlpha(1)
                    b._dragData = { groupId = groupId, index = i, secKey = secKey, targetKey = targetKey, entry = entry, icon = tex }
                    zone.buttons[#zone.buttons + 1] = b
                    b:SetScript("OnClick", function(self, btn)
                        if btn == "RightButton" then
                            openSpellMenu(self, groupId, i, entry)
                        elseif CSUI.AcceptCursorDrop(targetKey, i) then
                            return
                        end
                    end)
                    b:SetScript("OnEnter", function(self) W.ShowTooltip(self, name, L("Перетащите ЛКМ для переноса; ПКМ — меню", "Left-drag to move; Right-click for menu")) end)
                    b:SetScript("OnLeave", GameTooltip_Hide)
                    b:Show()
                    y = y - 28
                else
                    iconIdx = iconIdx + 1
                    local b = getIconBtn(child, iconIdx)
                    local col = (shownCount - 1) % cols
                    local row = math.floor((shownCount - 1) / cols)
                    b:ClearAllPoints()
                    b:SetPoint("TOPLEFT", 6 + col * 40, startY - row * 40)
                    b.icon:SetTexture(tex)
                    b.icon:SetDesaturated(not active)
                    b.icon:SetAlpha(active and 1 or 0.55)
                    b:SetAlpha(1)
                    b._dragData = { groupId = groupId, index = i, secKey = secKey, targetKey = targetKey, entry = entry, icon = tex }
                    zone.buttons[#zone.buttons + 1] = b
                    b:SetScript("OnClick", function(self, btn)
                        if btn == "RightButton" then
                            openSpellMenu(self, groupId, i, entry)
                        elseif CSUI.AcceptCursorDrop(targetKey, i) then
                            return
                        elseif not groupId then
                            local dstKey = activeTab == "buffs" and "buffs" or "essential"
                            CSUI.MoveSpell(nil, nil, dstKey, deepCopy(entry))
                        end
                    end)
                    b:SetScript("OnEnter", function(self)
                        local tip = groupId and L("Перетащите ЛКМ для переноса; ПКМ — меню", "Left-drag to move; Right-click for menu")
                            or L("Перетащите ЛКМ в группу или нажмите ЛКМ; ПКМ — меню", "Left-drag to a group or click to add; Right-click for menu")
                        W.ShowTooltip(self, name, tip)
                    end)
                    b:SetScript("OnLeave", GameTooltip_Hide)
                    b:Show()
                end
            end
        end
        if not isBars then
            local rows = math.max(1, math.ceil(shownCount / cols))
            y = startY - rows * 40 - 6
        else
            y = y - 6
        end
        dz:ClearAllPoints()
        dz:SetPoint("TOPLEFT", 2, topY)
        dz:SetSize(w, math.max(68, topY - y))
        dz:Show()
    end

    local function drawItemsSection()
        hdrIdx = hdrIdx + 1
        local hdr = getHeader(child, hdrIdx, L("Предметы (Items)", "Items"), "items_" .. activeTab)
        hdr:ClearAllPoints()
        hdr:SetPoint("TOPLEFT", 2, y)
        hdr:SetWidth(w)
        hdr:Show()
        y = y - 28
        if collapsed["items_" .. activeTab] then return end

        local list = collectItems(activeTab)
        local cols = math.max(1, math.floor((w - 4) / 40))
        local startY = y
        local count = 0
        for _, rec in ipairs(list) do
            count = count + 1
            iconIdx = iconIdx + 1
            local b = getIconBtn(child, iconIdx)
            local col = (count - 1) % cols
            local row = math.floor((count - 1) / cols)
            local name, tex = describeSpell(rec.entry)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", 6 + col * 40, startY - row * 40)
            b.icon:SetTexture(tex)
            b:SetScript("OnClick", function(self, btn)
                if btn == "RightButton" then openSpellMenu(self, rec.groupId, rec.index, rec.entry) end
            end)
            b:SetScript("OnEnter", function(self) W.ShowTooltip(self, name, L("ПКМ — переместить или скрыть", "Right click to move or hide")) end)
            b:SetScript("OnLeave", GameTooltip_Hide)
            b:Show()
        end
        count = count + 1
        local col = (count - 1) % cols
        local row = math.floor((count - 1) / cols)
        if not addItemBtn then
            addItemBtn = CreateFrame("Button", nil, child)
            addItemBtn:SetSize(36, 36)
            W.Skin(addItemBtn, { 0.06, 0.045, 0.032, 0.90 }, { 0.35, 0.27, 0.16, 0.85 })
            local plus = W.Text(addItemBtn, W.fonts.title)
            plus:SetPoint("CENTER", 0, 1)
            plus:SetText("+")
            plus:SetTextColor(0.65, 0.58, 0.48)
            addItemBtn:SetScript("OnReceiveDrag", function()
                CSUI.AcceptCursorDrop(activeTab == "buffs" and "buffs" or "essential")
            end)
            addItemBtn:SetScript("OnClick", function(self)
                local dst = activeTab == "buffs" and "buffs" or "essential"
                if CSUI.AcceptCursorDrop(dst) then return end
                W.OpenMenu(self, {
                    { kind = "action", text = L("Добавить аксессуар 1 (slot:13)", "Add Trinket 1 (slot:13)"),
                        onClick = function() CSUI.MoveSpell(nil, nil, dst, { kind = "cooldown", spell = "slot:13" }) end },
                    { kind = "action", text = L("Добавить аксессуар 2 (slot:14)", "Add Trinket 2 (slot:14)"),
                        onClick = function() CSUI.MoveSpell(nil, nil, dst, { kind = "cooldown", spell = "slot:14" }) end },
                    { kind = "divider" },
                    { kind = "action", text = L("Добавить в /fui...", "Add custom spell in /fui..."),
                        onClick = function() win:Hide(); if ui.OpenOptions then ui.OpenOptions("cooldowns", "spells") end end },
                }, 220)
            end)
        end
        addItemBtn:SetParent(child)
        addItemBtn:ClearAllPoints()
        addItemBtn:SetPoint("TOPLEFT", 6 + col * 40, startY - row * 40)
        addItemBtn:Show()
        local rows = math.max(1, math.ceil(count / cols))
        y = startY - rows * 40 - 6
    end

    if activeTab == "cooldowns" then
        local ess = findGroupByKey("essential")
        local util = findGroupByKey("utility")
        if ess then drawSection("essential", ess.name or "Essential Cooldowns", ess.items, ess.id, false) end
        if util then drawSection("utility", util.name or "Utility Cooldowns", util.items, util.id, false) end
        drawItemsSection()
        drawSection("not_displayed_cd", L("Скрытые (Not Displayed)", "Not Displayed"), collectNotDisplayed("cooldowns"), nil, false)
    elseif activeTab == "buffs" then
        local buffs = findGroupByKey("buffs")
        local bars = findGroupByKey("bars")
        if buffs then drawSection("buffs", buffs.name or "Tracked Buffs", buffs.items, buffs.id, false) end
        if bars then drawSection("bars", bars.name or "Tracked Bars", bars.items, bars.id, true) end
        drawItemsSection()
        drawSection("not_displayed_buff", L("Скрытые (Not Displayed)", "Not Displayed"), collectNotDisplayed("buffs"), nil, false)
    elseif activeTab == "options" then
        hdrIdx = hdrIdx + 1
        local hdr = getHeader(child, hdrIdx, L("Настройки и сигналы", "Options & Alerts"), "opts")
        hdr:ClearAllPoints()
        hdr:SetPoint("TOPLEFT", 2, y)
        hdr:SetWidth(w)
        hdr:Show()
        y = y - 34
        if ui.SwingTimer then
            barIdx = barIdx + 1
            local b = getBarBtn(child, barIdx)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", 6, y)
            b:SetWidth(w - 12)
            b.icon:SetTexture("Interface\\Icons\\INV_Sword_04")
            b.text:SetText((ui.SwingTimer.IsEnabled() and "[ON] " or "[OFF] ") .. L("Таймер автоатак (Swing Timer)", "Enable Swing Timer"))
            b._dragData = nil
            b:SetAlpha(1)
            b:SetScript("OnClick", function()
                ui.SwingTimer.SetEnabled(not ui.SwingTimer.IsEnabled())
                CSUI.Refresh()
            end)
            b:Show()
            y = y - 32
        end
    end

    scroll:SetContentHeight(-y + 12)
    W.Redraw(scroll)

    local class, tree = viewedClass, viewedTree
    if not class then
        class, tree = cdm.CurrentSpec and cdm.CurrentSpec() or select(2, UnitClass("player")), 1
    end
    local tName = cdm.TreeNames and cdm.TreeNames(class)[tree or 1] or ""
    specText:SetText(localizedClass(class) .. (tName ~= "" and (" - " .. tName) or ""))

    if isDirty() then revertBtn:Enable() else revertBtn:Disable() end
end

local function createWindow()
    win = CreateFrame("Frame", "ForeverUICooldownSettings", UIParent)
    win:SetSize(WIDTH, HEIGHT)
    win:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    win:SetFrameStrata("DIALOG")
    win:SetToplevel(true)
    win:SetClampedToScreen(true)
    win:EnableMouse(true)
    win:SetMovable(true)
    win:Hide()
    tinsert(UISpecialFrames, win:GetName())

    local baseLevel = win:GetFrameLevel()
    local chrome = W.BuildBronzeChrome(win, 0.5, true)
    winChrome = chrome
    setClassPortrait(chrome)

    -- Dark recessed Forever interior over Window-InsetGround
    local innerBg = CreateFrame("Frame", nil, win)
    innerBg:SetFrameLevel(baseLevel + 1)
    innerBg:SetPoint("TOPLEFT", 12, -36)
    innerBg:SetPoint("BOTTOMRIGHT", -12, 38)
    W.Skin(innerBg, { 0.075, 0.08, 0.09, 0.82 }, { 0.42, 0.32, 0.19, 0.85 })

    -- Header above bronze chrome (FrameLevel + 8) so title is always visible
    local header = CreateFrame("Frame", nil, win)
    header:SetFrameLevel(baseLevel + 8)
    header:SetPoint("TOPLEFT", 0, 0)
    header:SetPoint("TOPRIGHT", 0, 0)
    header:SetHeight(32)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function() win:StartMoving() end)
    header:SetScript("OnDragStop", function() win:StopMovingOrSizing() end)
    local title = W.Text(header, W.fonts.heading)
    title:SetPoint("CENTER", header, "TOP", 0, chrome.headerY)
    title:SetText(L("Настройки кулдаунов", "Cooldown Settings"))
    win.header = header
    win.titleText = title

    local close = W.CloseButton(win, function() win:Hide() end, 28)
    close:SetFrameLevel(baseLevel + 10)
    close:SetPoint("TOPRIGHT", win, "TOPRIGHT", -2, 0)

    searchBox = CreateFrame("EditBox", nil, win)
    searchBox:SetFrameLevel(baseLevel + 3)
    searchBox:SetSize(WIDTH - 96, 22)
    searchBox:SetPoint("TOPLEFT", 54, -40)
    searchBox:SetFontObject(W.fonts.label)
    searchBox:SetAutoFocus(false)
    local searchHint = W.Text(searchBox, W.fonts.small)
    searchHint:SetPoint("LEFT", 22, 0)
    searchHint:SetText(L("Поиск…", "Enter search text"))
    searchBox:SetScript("OnTextChanged", function(self)
        searchNeedle = self:GetText() or ""
        W.SetVisible(searchHint, searchNeedle == "")
        CSUI.Refresh()
    end)
    searchBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    W.StyleInput(searchBox, true, function()
        searchNeedle = ""
        searchHint:Show()
        CSUI.Refresh()
    end)

    local gearBtn = W.IconButton(win, 18, "Interface\\Buttons\\UI-OptionsButton", function(self)
        W.OpenMenu(self, {
            { kind = "action", text = (showUnlearned and "[v] " or "[ ] ") .. L("Показывать неизученные", "Show Unlearned Spells"),
                onClick = function() showUnlearned = not showUnlearned; CSUI.Refresh() end },
            { kind = "action", text = L("Тест / двигать панели", "Test / Move Panels"),
                onClick = function() if CDM() then CDM().SetTest(not CDM().IsTesting()) end end },
            { kind = "action", text = L("Сбросить раскладку ветки", "Reset Spec Defaults"),
                onClick = function() if CDM() then CDM().ResetSpec(); CSUI.Refresh() end end },
            { kind = "divider" },
            { kind = "action", text = L("Полные настройки /fui", "Open Full /fui Options"),
                onClick = function() win:Hide(); if ui.OpenOptions then ui.OpenOptions("cooldowns") end end },
        }, 210)
    end)
    gearBtn:SetFrameLevel(baseLevel + 3)
    gearBtn:SetPoint("LEFT", searchBox, "RIGHT", 8, 0)

    local scrollBox = CreateFrame("Frame", nil, win)
    scrollBox:SetFrameLevel(baseLevel + 2)
    scrollBox:SetPoint("TOPLEFT", 16, -68)
    scrollBox:SetPoint("BOTTOMRIGHT", -16, 44)
    W.Skin(scrollBox, { 0.05, 0.055, 0.065, 0.78 }, { 0.34, 0.26, 0.16, 0.80 })

    scroll = W.Scroll(scrollBox, 8, 4)
    scroll:SetPoint("TOPLEFT", 4, -4)
    scroll:SetPoint("BOTTOMRIGHT", -18, 4)

    sideTabs = W.SideTabs(win, {
        { id = "cooldowns", icon = "Interface\\Icons\\INV_Misc_PocketWatch_01", tooltip = L("Перезарядки", "Cooldowns") },
        { id = "buffs", icon = "Interface\\Icons\\Spell_Nature_Lightning", tooltip = L("Баффы", "Buffs") },
        { id = "options", icon = "Interface\\Icons\\INV_Misc_Gear_01", tooltip = L("Настройки", "Options") },
    }, function(id)
        activeTab = id
        CSUI.Refresh()
    end)
    sideTabs:SetPoint("TOPLEFT", win, "TOPRIGHT", -1, -52)

    -- Bottom localized spec dropdown
    local specBtn = CreateFrame("Button", nil, win)
    specBtn:SetFrameLevel(baseLevel + 4)
    specBtn:SetSize(204, 22)
    specBtn:SetPoint("BOTTOMLEFT", 14, 12)
    W.ThreeSlice(specBtn, W.UV.ddNormal, "BACKGROUND", 5, 5)
    specText = W.Text(specBtn, W.fonts.label)
    specText:SetPoint("LEFT", 10, 0)
    specText:SetPoint("RIGHT", -22, 0)
    local specArrow = specBtn:CreateTexture(nil, "OVERLAY")
    W.ApplyUV(specArrow, W.UV.ddArrow)
    specArrow:SetSize(12, 5)
    specArrow:SetPoint("RIGHT", -8, 0)
    specArrow:SetVertexColor(0.85, 0.72, 0.45)
    specBtn:SetScript("OnClick", function(self)
        local cdm = CDM()
        local pClass, pTree = cdm and cdm.CurrentSpec and cdm.CurrentSpec() or select(2, UnitClass("player")), 1
        local curClass = viewedClass or pClass
        local curTree = viewedTree or pTree
        local items = {}
        local pTrees = cdm and cdm.TreeNames and cdm.TreeNames(pClass) or {}
        if #pTrees > 0 then
            items[#items + 1] = { kind = "header", text = localizedClass(pClass) }
            for tIdx, tName in ipairs(pTrees) do
                items[#items + 1] = {
                    kind = "radio", text = tName,
                    checked = (curClass == pClass and curTree == tIdx),
                    onClick = function() CSUI.ApplyClassPreset(pClass, tIdx) end,
                }
            end
            items[#items + 1] = { kind = "divider" }
        end
        items[#items + 1] = { kind = "header", text = L("Пресеты всех классов", "All Class Presets") }
        for _, cls in ipairs(ALL_CLASSES) do
            local rc = RAID_CLASS_COLORS and RAID_CLASS_COLORS[cls]
            local col = rc and { rc.r, rc.g, rc.b } or nil
            items[#items + 1] = {
                kind = "radio", text = localizedClass(cls), color = col,
                checked = (curClass == cls),
                onClick = function()
                    local trees = (cdm and cdm.TreeNames and cdm.TreeNames(cls)) or {}
                    if #trees > 0 then
                        local sub = { { kind = "header", text = localizedClass(cls), color = col } }
                        for tIdx, tName in ipairs(trees) do
                            sub[#sub + 1] = {
                                kind = "radio", text = tName,
                                checked = (curClass == cls and curTree == tIdx),
                                onClick = function() CSUI.ApplyClassPreset(cls, tIdx) end,
                            }
                        end
                        W.OpenMenu(self, sub, 204)
                    else
                        CSUI.ApplyClassPreset(cls, 1)
                    end
                end,
            }
        end
        items[#items + 1] = { kind = "divider" }
        items[#items + 1] = { kind = "action", text = L("Сбросить раскладку ветки", "Reset Spec Defaults"),
            onClick = function()
                viewedClass, viewedTree = nil, nil
                setClassPortrait(chrome)
                if cdm then cdm.ResetSpec(); CSUI.Refresh() end
            end }
        items[#items + 1] = { kind = "action", text = L("Полные настройки /fui", "Open Full /fui Options"),
            onClick = function() win:Hide(); if ui.OpenOptions then ui.OpenOptions("cooldowns") end end }
        W.OpenMenu(self, items, 204)
    end)

    revertBtn = W.Button(win, L("Сбросить", "Revert"), 112, CSUI.Revert, 24)
    revertBtn:SetFrameLevel(baseLevel + 4)
    revertBtn:SetPoint("BOTTOMRIGHT", -14, 11)

    win:SetScript("OnShow", function()
        local cdm = CDM()
        viewedClass, viewedTree = nil, nil
        setClassPortrait(chrome)
        if cdm and cdm.Data then
            snapshotGroups = deepCopy(cdm.Data().groups)
            snapshotHidden = deepCopy(cdm.Data().hidden)
        end
        CSUI.Refresh()
    end)
    win:HookScript("OnHide", cancelDrag)
end

function CSUI.Open(tab)
    if ui.EditMode and ui.EditMode.IsOpen and ui.EditMode.IsOpen() and ui.EditMode.Close then
        ui.EditMode.Close()
    end
    if not win then createWindow() end
    if tab then
        activeTab = tab
        if sideTabs then sideTabs:Select(tab) end
    end
    win:Show()
    win:Raise()
end

function CSUI.Close()
    if win then win:Hide() end
end

function CSUI.Toggle()
    if win and win:IsShown() then CSUI.Close() else CSUI.Open() end
end

function CSUI.IsOpen()
    return win and win:IsShown() or false
end

function CSUI.SelectTab(tab)
    activeTab = tab
    if sideTabs then sideTabs:Select(tab) end
    CSUI.Refresh()
end

CSUI._describeSpell = describeSpell

-- SpellBookFrame button: open Cooldown Settings directly from the spellbook.
local spellBookBtn
local function ensureSpellBookButton()
    if spellBookBtn or not SpellBookFrame then return spellBookBtn end
    spellBookBtn = W.Button(SpellBookFrame, L("Кулдауны", "Cooldowns"), 96, function()
        CSUI.Open()
    end, 22)
    spellBookBtn:SetFrameLevel((SpellBookFrame:GetFrameLevel() or 1) + 20)
    -- The unskinned title bar. WindowSkin moves the button with its raised header.
    spellBookBtn:SetPoint("LEFT", SpellBookFrame, "TOPLEFT", 64, -15)
    spellBookBtn:Show()
    return spellBookBtn
end
CSUI.EnsureSpellBookButton = ensureSpellBookButton
if SpellBookFrame then
    SpellBookFrame:HookScript("OnShow", ensureSpellBookButton)
else
    local sbWatcher = CreateFrame("Frame")
    sbWatcher:RegisterEvent("PLAYER_ENTERING_WORLD")
    sbWatcher:SetScript("OnEvent", function(self)
        if SpellBookFrame then
            ensureSpellBookButton()
            SpellBookFrame:HookScript("OnShow", ensureSpellBookButton)
            self:UnregisterAllEvents()
        end
    end)
end

SLASH_FOREVERUICD1 = "/fuicd"
SlashCmdList.FOREVERUICD = CSUI.Toggle
