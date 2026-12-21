-- ForeverUI HUD Edit Mode Window & Layout Manager:
-- Replaces the legacy EditMode control box with the WoW Forever HUD Edit Mode dialog:
-- Layout selector (character-specific, account, Modern/Classic presets, Copy/Rename/Delete,
-- + New Layout, Import, Share), Show Grid + StepSlider, Snap to Elements, Advanced Options,
-- Expand/Collapse options (Frames / Combat / Misc), and transactional Save / Revert All Changes.
local _, ui = ...
local L, W, S = ui.L, ui.Widgets, ui.Style

local EditModeUI = {}
ui.EditModeUI = EditModeUI

local WIDTH, COLLAPSED_H = 456, 212
local modals = {}

local function EM() return ui.EditMode end
local function db() return ui.Settings() end

local function classColor()
    local _, class = UnitClass and UnitClass("player")
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    return c and { c.r, c.g, c.b } or S.accentText
end

local function playerHeader()
    local name = UnitName and UnitName("player") or "Player"
    return L(name .. " (персонаж)", name .. " Specific")
end

---------------------------------------------------------------------------------------------------
-- Modals: New/Copy/Rename Layout, Import, Share, Unsaved Changes
---------------------------------------------------------------------------------------------------
local function closeAllModals()
    for _, m in pairs(modals) do if m and m:IsShown() then m:Hide() end end
end

local function makeModal(name, w, h, title)
    local f = CreateFrame("Frame", name, UIParent)
    f:SetSize(w, h)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetToplevel(true)
    f:EnableMouse(true)
    f:Hide()
    tinsert(UISpecialFrames, name)
    f.chrome = W.DialogChrome(f, { title = title, onClose = function() f:Hide() end })
    return f
end

local function openNameModal(mode, targetName)
    if not modals.name then
        local f = makeModal("ForeverUIEditNameModal", 330, 152, L("Название новой раскладки", "Name the New Layout"))
        local input = CreateFrame("EditBox", nil, f)
        input:SetSize(270, 24)
        input:SetPoint("TOP", 0, -40)
        input:SetFontObject(W.fonts.label)
        input:SetJustifyH("CENTER")
        input:SetAutoFocus(true)
        input:SetTextInsets(8, 8, 0, 0)
        W.StyleInput(input, false)

        local charAccess = {
            get = function() return f.charSpecific and true or false end,
            set = function(v) f.charSpecific = v; f.charBox:Refresh() end,
        }
        local charBox = W.Toggle(f, { label = L("Для этого персонажа", "Character Specific Layout") }, charAccess, 250)
        charBox:SetPoint("TOPLEFT", 42, -72)
        f.charBox = charBox

        local saveBtn = W.Button(f, L("Сохранить", "Save"), 130, function()
            local text = (input:GetText() or ""):match("^%s*(.-)%s*$")
            if text == "" then return end
            if f.mode == "rename" then
                EM().RenameLayout(f.targetName, text)
            elseif f.mode == "saveas" then
                EM().Save(text, f.charSpecific)
            elseif f.mode == "newProfile" then
                if ui.Suite and ui.Suite.NewProfile(text) then ui.Suite.SetProfile(text) end
            elseif f.mode == "copyProfile" then
                if ui.Suite and ui.Suite.NewProfile(text, f.targetName) then ui.Suite.SetProfile(text) end
            else
                EM().CreateLayout(text, f.charSpecific, f.targetName)
            end
            f:Hide()
        end, 24)
        saveBtn:SetPoint("BOTTOMLEFT", 24, 14)

        local cancelBtn = W.Button(f, L("Отмена", "Cancel"), 130, function() f:Hide() end, 24)
        cancelBtn:SetPoint("BOTTOMRIGHT", -24, 14)

        local function syncBtn()
            local text = (input:GetText() or ""):match("^%s*(.-)%s*$")
            if text ~= "" then saveBtn:Enable() else saveBtn:Disable() end
        end
        input:SetScript("OnTextChanged", syncBtn)
        input:SetScript("OnEnterPressed", function() saveBtn:Click() end)
        input:SetScript("OnEscapePressed", function() f:Hide() end)
        f.input, f.syncBtn = input, syncBtn
        modals.name = f
    end
    local f = modals.name
    f.mode, f.targetName, f.charSpecific = mode or "new", targetName, false
    if mode == "rename" then
        f.chrome:SetTitle(L("Переименовать раскладку", "Rename Layout"))
        f.input:SetText(targetName or "")
        f.charBox:Hide()
    elseif mode == "newProfile" then
        f.chrome:SetTitle(L("Новый профиль", "New Profile"))
        f.input:SetText("")
        f.charBox:Hide()
    elseif mode == "copyProfile" then
        f.chrome:SetTitle(L("Копировать профиль", "Copy Profile"))
        f.input:SetText(targetName and (targetName .. " Copy") or "")
        f.charBox:Hide()
    else
        f.chrome:SetTitle(L("Название новой раскладки", "Name the New Layout"))
        f.input:SetText(targetName and (targetName .. " Copy") or "")
        f.charBox:Show()
    end
    f.charBox:Refresh()
    f.syncBtn()
    f:Show()
    f.input:SetFocus()
end

local function openImportModal()
    if not modals.import then
        local f = makeModal("ForeverUIEditImportModal", 360, 194, L("Импорт раскладки", "Import Layout"))
        local strInput = CreateFrame("EditBox", nil, f)
        strInput:SetSize(310, 24)
        strInput:SetPoint("TOP", 0, -40)
        strInput:SetFontObject(W.fonts.small)
        strInput:SetAutoFocus(true)
        strInput:SetTextInsets(8, 8, 0, 0)
        W.StyleInput(strInput, false)

        local nameInput = CreateFrame("EditBox", nil, f)
        nameInput:SetSize(310, 24)
        nameInput:SetPoint("TOP", 0, -74)
        nameInput:SetFontObject(W.fonts.label)
        nameInput:SetAutoFocus(false)
        nameInput:SetTextInsets(8, 8, 0, 0)
        W.StyleInput(nameInput, false)

        local charAccess = {
            get = function() return f.charSpecific and true or false end,
            set = function(v) f.charSpecific = v; f.charBox:Refresh() end,
        }
        local charBox = W.Toggle(f, { label = L("Для этого персонажа", "Character Specific Layout") }, charAccess, 250)
        charBox:SetPoint("TOPLEFT", 26, -106)
        f.charBox = charBox

        local importBtn = W.Button(f, L("Импорт", "Import"), 140, function()
            local ok = EM().ImportLayout(strInput:GetText() or "", nameInput:GetText() or "", f.charSpecific)
            if ok then f:Hide() end
        end, 24)
        importBtn:SetPoint("BOTTOMLEFT", 24, 14)

        local cancelBtn = W.Button(f, L("Отмена", "Cancel"), 140, function() f:Hide() end, 24)
        cancelBtn:SetPoint("BOTTOMRIGHT", -24, 14)

        strInput:SetScript("OnEscapePressed", function() f:Hide() end)
        nameInput:SetScript("OnEscapePressed", function() f:Hide() end)
        f.strInput, f.nameInput = strInput, nameInput
        modals.import = f
    end
    local f = modals.import
    f.charSpecific = false
    f.strInput:SetText("")
    f.nameInput:SetText("")
    f.charBox:Refresh()
    f:Show()
    f.strInput:SetFocus()
end

local function openShareModal()
    if not modals.share then
        local f = makeModal("ForeverUIEditShareModal", 360, 146, L("Поделиться раскладкой", "Share Layout"))
        local box = CreateFrame("EditBox", nil, f)
        box:SetSize(310, 24)
        box:SetPoint("TOP", 0, -44)
        box:SetFontObject(W.fonts.small)
        box:SetAutoFocus(true)
        box:SetTextInsets(8, 8, 0, 0)
        W.StyleInput(box, false)
        box:SetScript("OnEscapePressed", function() f:Hide() end)

        local hint = W.Text(f, W.fonts.small)
        hint:SetPoint("TOP", box, "BOTTOM", 0, -8)
        hint:SetText(L("Нажмите Ctrl+C, чтобы скопировать строку.", "Press Ctrl+C to copy the layout string."))

        local closeBtn = W.Button(f, L("Закрыть", "Close"), 140, function() f:Hide() end, 24)
        closeBtn:SetPoint("BOTTOM", 0, 14)
        f.box = box
        modals.share = f
    end
    local f = modals.share
    f.box:SetText(EM().ExportLayout() or "")
    f:Show()
    f.box:SetFocus()
    f.box:HighlightText()
end

local function openUnsavedModal(editor)
    if not modals.unsaved then
        local f = makeModal("ForeverUIEditUnsavedModal", 360, 132, L("Несохранённые изменения", "Unsaved Changes"))
        local msg = W.Text(f, W.fonts.label)
        msg:SetPoint("TOP", 0, -40)
        msg:SetWidth(320)
        msg:SetJustifyH("CENTER")
        msg:SetText(L("Сохранить изменения перед выходом?", "Save your changes before exiting Edit Mode?"))

        local saveBtn = W.Button(f, L("Сохранить", "Save"), 102, function()
            f:Hide()
            local active = EM().ActiveLayoutName()
            if active == "Modern (Preset)" or active == "Classic (Preset)" then
                openNameModal("saveas", active)
            else
                EM().Save()
                editor:Hide()
            end
        end, 24)
        saveBtn:SetPoint("BOTTOMLEFT", 16, 14)

        local discardBtn = W.Button(f, L("Отменить", "Discard"), 102, function()
            f:Hide()
            EM().RevertAll()
            editor:Hide()
        end, 24)
        discardBtn:SetPoint("BOTTOM", 0, 14)

        local cancelBtn = W.Button(f, L("Назад", "Cancel"), 102, function() f:Hide() end, 24)
        cancelBtn:SetPoint("BOTTOMRIGHT", -16, 14)
        modals.unsaved = f
    end
    modals.unsaved:Show()
end

---------------------------------------------------------------------------------------------------
-- Expandable HUD Checklist
---------------------------------------------------------------------------------------------------
local CHECKLIST = {
    { heading = L("Фреймы", "Frames"), items = {
        { label = L("Цель и фокус", "Target and Focus"), frames = { "TargetFrame", "FocusFrame" } },
        { label = L("Питомец", "Pet Frame"), frames = { "PetFrame" } },
        { label = L("Рейд и группа", "Party / Raid Frames"), frames = { "ForeverStockUIRaidAnchor" } },
        { label = L("Неймплейт цели (край)", "Edge Target Plate"), edgeTarget = true, frames = { "ForeverStockUINameplateEdgeAnchor" } },
    } },
    { heading = L("Бой", "Combat"), items = {
        { label = L("Бафы и дебафы", "Buffs and Debuffs"), frames = { "ConsolidatedBuffs", "DebuffButton1" } },
        { label = L("Полоса заклинаний", "Cast Bar"), frames = { "CastingBarFrame" } },
        { label = L("Стойки и формы", "Stance Bar"), frames = { "ShapeshiftBarFrame" } },
        { label = L("Панель питомца", "Pet Bar"), frames = { "PetActionBarFrame" } },
        { label = L("Панель тотемов", "Totem Bar"), frames = { "MultiCastActionBarFrame" } },
        { label = L("Панель ресурсов", "Personal Resource"), frames = { "ForeverStockUIPersonalResource" } },
        { label = L("Счётчик урона", "Damage Meter"), module = "meter", match = "^ForeverStockUI.*Meter$", frames = { "ForeverStockUIDamageMeter", "ForeverStockUIHealingMeter" } },
        { label = L("Мана хила", "Healer Mana"), module = "healermana", frames = { "ForeverStockUIHealerManaBanner" } },
        { label = L("Таймер атак", "Swing Timer"), frames = { "ForeverStockUISwingMH", "ForeverStockUISwingOH", "ForeverStockUISwingRanged" } },
        { label = L("Важные КД", "Essential Cooldowns"), cdmPreset = "essential", cdmName = "Essential Cooldowns", cdmKind = "icons", module = "cooldowns", frames = { "ForeverStockUICDM1" } },
        { label = L("Доп. КД", "Utility Cooldowns"), cdmPreset = "utility", cdmName = "Utility Cooldowns", cdmKind = "icons", module = "cooldowns", frames = { "ForeverStockUICDM2" } },
        { label = L("Бафы КД", "Tracked Buffs"), cdmPreset = "buffs", cdmName = "Tracked Buffs", cdmKind = "icons", module = "cooldowns", frames = { "ForeverStockUICDM3" } },
        { label = L("Полосы КД", "Tracked Bars"), cdmPreset = "bars", cdmName = "Tracked Bars", cdmKind = "bars", module = "cooldowns", frames = { "ForeverStockUICDM4" } },
    } },
    { heading = L("Разное", "Misc"), items = {
        { label = L("Полоса опыта", "Status / XP Bar"), frames = { "MainMenuExpBar", "ReputationWatchBar" } },
        { label = L("Выход из транспорта", "Vehicle Exit Button"), frames = { "MainMenuBarVehicleLeaveButton" } },
        { label = L("Подсказка HUD", "HUD Tooltip"), frames = { "ForeverStockUITooltipAnchor" } },
        { label = L("Подсказки клавиш", "Key Binding Hints"), frames = { "ForeverStockUIClickHints" }, clickHints = true },
        { label = L("Прочность", "Equipment Durability"), frames = { "DurabilityFrame" } },
        { label = L("Миникарта", "Minimap"), frames = { "MinimapCluster" } },
        { label = L("Микроменю", "Micro Menu"), frames = { "CharacterMicroButton" } },
        { label = L("Кнопки сумок", "Bag Buttons"), frames = { "MainMenuBarBackpackButton" } },
        { label = L("Без фона панелей", "Hide Bar Art"), key = "barArtHidden" },
    } },
}

---------------------------------------------------------------------------------------------------
-- Build main HUD Edit Mode window on `editor`
---------------------------------------------------------------------------------------------------
function EditModeUI.Build(editor)
    if editor.uiBuilt then return end
    editor.uiBuilt = true
    editor:SetSize(WIDTH, COLLAPSED_H)

    local chrome = W.DialogChrome(editor, {
        title = L("Режим редактирования HUD", "HUD Edit Mode"),
        infoTitle = L("Режим редактирования HUD", "HUD Edit Mode"),
        infoText = L("ЛКМ — перетащить элемент (Alt — отключить прилипание).\nПКМ по элементу — его настройки.",
            "Left drag moves elements (hold Alt to bypass snap).\nRight click an element for its settings."),
        onClose = function()
            if EM().IsDirty() then
                openUnsavedModal(editor)
            else
                editor:Hide()
            end
        end,
    })

    -- Layout label + half-width dropdown (matching Retail/Forever HUD Edit Mode)
    local layoutLbl = W.Text(editor, W.fonts.small)
    layoutLbl:SetPoint("TOPLEFT", 24, -36)
    layoutLbl:SetTextColor(W.rgba(S.gold))
    layoutLbl:SetText(L("Раскладка:", "Layout:"))

    local ddBtn = CreateFrame("Button", nil, editor)
    ddBtn:SetSize(212, 24)
    ddBtn:SetPoint("TOPLEFT", 24, -52)
    local ddArt = W.ThreeSlice(ddBtn, W.UV.ddNormal, "BACKGROUND", 6, 6)
    local ddText = W.Text(ddBtn, W.fonts.label)
    ddText:SetPoint("LEFT", 10, 0)
    ddText:SetPoint("RIGHT", -24, 0)
    local ddArrow = ddBtn:CreateTexture(nil, "OVERLAY")
    W.ApplyUV(ddArrow, W.UV.ddArrow)
    ddArrow:SetSize(12, 5)
    ddArrow:SetPoint("RIGHT", -9, 0)
    ddArrow:SetVertexColor(0.85, 0.72, 0.45)

    ddBtn:SetScript("OnEnter", function() ddArt:SetUV(W.UV.ddHover) end)
    ddBtn:SetScript("OnLeave", function() ddArt:SetUV(W.UV.ddNormal) end)
    ddBtn:SetScript("OnClick", function(self)
        local lists = EM().ListLayouts()
        local active = EM().ActiveLayoutName()
        local items = {}
        if #lists.char > 0 then
            items[#items + 1] = { kind = "header", text = playerHeader(), color = classColor() }
            for _, name in ipairs(lists.char) do
                local n = name
                items[#items + 1] = {
                    kind = "radio", text = n, checked = active == n,
                    onClick = function() EM().SelectLayout(n) end,
                    gearTooltip = L("Копировать", "Copy Layout"),
                    onGearClick = function() openNameModal("copy", n) end,
                    deleteTooltip = L("Удалить раскладку", "Delete Layout"),
                    onDeleteClick = function() EM().DeleteLayout(n) end,
                }
            end
            items[#items + 1] = { kind = "divider" }
        end
        if #lists.account > 0 then
            for _, name in ipairs(lists.account) do
                local n = name
                items[#items + 1] = {
                    kind = "radio", text = n, checked = active == n,
                    onClick = function() EM().SelectLayout(n) end,
                    gearTooltip = L("Копировать", "Copy Layout"),
                    onGearClick = function() openNameModal("copy", n) end,
                    deleteTooltip = L("Удалить раскладку", "Delete Layout"),
                    onDeleteClick = function() EM().DeleteLayout(n) end,
                }
            end
            items[#items + 1] = { kind = "divider" }
        end
        for _, name in ipairs(lists.presets) do
            local n = name
            items[#items + 1] = {
                kind = "radio", text = n, checked = active == n,
                onClick = function() EM().SelectLayout(n) end,
                gearTooltip = L("Копировать раскладку", "Copy Layout"),
                onGearClick = function() openNameModal("copy", n) end,
            }
            items[#items + 1] = {
                kind = "action",
                text = L("Сбросить %s", "Reset %s to Default"):format((n:gsub(" %(Preset%)$", ""))),
                onClick = function() EM().ResetPreset(n) end,
            }
        end
        if ui.Layouts then
            items[#items + 1] = { kind = "divider" }
            items[#items + 1] = { kind = "header", text = L("Пресеты ролей", "Role Presets") }
            local roles = {
                { "TANK", L("Танк", "Tank") },
                { "HEALER", L("Лекарь", "Healer") },
                { "MELEE", L("Боец ближнего боя", "Melee DPS") },
                { "RANGED", L("Боец дальнего боя", "Ranged DPS") },
            }
            for _, r in ipairs(roles) do
                local roleKey = r[1]
                items[#items + 1] = {
                    kind = "action", text = r[2],
                    onClick = function() ui.Layouts.Apply(roleKey) end,
                }
            end
        end
        if ui.Suite then
            items[#items + 1] = { kind = "divider" }
            items[#items + 1] = { kind = "header", text = L("Профили", "Profiles") }
            local activeProfile = ui.Suite.ActiveProfileName()
            local pNames = ui.Suite.ProfileNames()
            local canDelete = #pNames > 1
            for _, pName in ipairs(pNames) do
                local targetName = pName
                items[#items + 1] = {
                    kind = "radio", text = targetName, checked = (targetName == activeProfile),
                    onClick = function() ui.Suite.SetProfile(targetName) end,
                    gearTooltip = L("Копировать профиль", "Copy Profile"),
                    onGearClick = function() openNameModal("copyProfile", targetName) end,
                    deleteTooltip = canDelete and L("Удалить профиль", "Delete Profile") or nil,
                    onDeleteClick = canDelete and function() ui.Suite.DeleteProfile(targetName) end or nil,
                }
            end
            items[#items + 1] = {
                kind = "action", text = L("+ Новый профиль", "+ New Profile"), color = S.success,
                onClick = function() openNameModal("newProfile") end,
            }
            items[#items + 1] = {
                kind = "action", text = L("Копировать профиль", "Copy Profile"),
                onClick = function() openNameModal("copyProfile", activeProfile) end,
            }
            if canDelete then
                items[#items + 1] = {
                    kind = "action", text = L("Удалить профиль", "Delete Profile"), color = { 0.95, 0.35, 0.30 },
                    onClick = function() ui.Suite.DeleteProfile(activeProfile) end,
                }
            end
        end
        items[#items + 1] = { kind = "divider" }
        items[#items + 1] = {
            kind = "action", text = L("+ Новая раскладка", "+ New Layout"), color = S.success,
            onClick = function() openNameModal("new") end,
        }
        items[#items + 1] = {
            kind = "action", text = L("Импорт", "Import"),
            onClick = openImportModal,
        }
        items[#items + 1] = {
            kind = "action", text = L("Поделиться", "Share"),
            onClick = openShareModal,
        }
        W.OpenMenu(self, items, 224)
    end)

    -- Show Grid + inline StepSlider
    local gridSlider
    local gridToggle = W.Toggle(editor, { label = L("Сетка", "Show Grid") }, {
        get = function() return db().editGrid and true or false end,
        set = function(v)
            db().editGrid = v
            EM().RedrawGrid()
            gridSlider:SetEnabled(v)
        end,
    }, 118)
    gridToggle:SetPoint("TOPLEFT", 24, -84)

    gridSlider = W.StepSlider(editor, { noLabel = true, min = 16, max = 128, step = 4 }, {
        get = function() return db().editGridSpacing or 32 end,
        set = function(v)
            db().editGridSpacing = v
            EM().RedrawGrid()
        end,
    }, WIDTH - 170)
    gridSlider:SetPoint("TOPLEFT", 146, -84)

    -- Snap to Elements & Advanced Options
    local snapToggle = W.Toggle(editor, { label = L("Прилипание к элементам", "Snap to Elements") }, {
        get = function() return db().editSnap ~= false end,
        set = function(v) db().editSnap = v end,
    }, 196)
    snapToggle:SetPoint("TOPLEFT", 24, -114)

    local advToggle = W.Toggle(editor, { label = L("Расширенные настройки", "Advanced Options") }, {
        get = function() return db().editAdvanced ~= false end,
        set = function(v) db().editAdvanced = v end,
    }, 196)
    advToggle:SetPoint("TOPLEFT", 236, -114)

    -- Divider + Expand/Collapse button
    local div = W.Divider(editor)
    div:SetPoint("TOPLEFT", 24, -142)
    div:SetPoint("TOPRIGHT", -24, -142)

    local expanded = false
    local expandPanel = CreateFrame("Frame", nil, editor)
    expandPanel:SetPoint("TOPLEFT", 22, -144)
    expandPanel:SetWidth(WIDTH - 44)
    W.Skin(expandPanel, { 0, 0, 0, 0.35 }, { 0.42, 0.32, 0.18, 0.70 })
    expandPanel:Hide()

    local function findCDMGroup(item)
        local cdm = ui.CooldownManager
        if not cdm then return nil end
        if cdm.Groups then
            for _, g in ipairs(cdm.Groups()) do
                if (item.cdmPreset and g.preset == item.cdmPreset) or (item.cdmName and g.name == item.cdmName) then
                    return g
                end
            end
        end
        if cdm.Group and item.frames and item.frames[1] then
            local id = tonumber(item.frames[1]:match("%d+$"))
            if id then return cdm.Group(id) end
        end
    end

    local function resolveFrames(item)
        local list, seen = {}, {}
        for _, fn in ipairs(item.frames or {}) do
            if not seen[fn] then seen[fn] = true; list[#list + 1] = fn end
        end
        if item.match and EM().Entries then
            for _, e in ipairs(EM().Entries()) do
                if e.name and e.name:match(item.match) and not seen[e.name] then
                    seen[e.name] = true
                    list[#list + 1] = e.name
                end
            end
        end
        return list
    end

    local function setModuleEnabled(modId, on)
        local spec = modId and ui.optionModules and ui.optionModules[modId]
        if spec and spec.enable and ui.SetOption then
            ui.SetOption(modId, spec.enable, on)
        end
    end

    local checkRows = {}
    local ey = -8
    for _, sec in ipairs(CHECKLIST) do
        local hdr = W.Text(expandPanel, W.fonts.heading)
        hdr:SetPoint("TOPLEFT", 10, ey)
        hdr:SetText(sec.heading)
        ey = ey - 20
        local col = 0
        for _, item in ipairs(sec.items) do
            local row
            row = W.Toggle(expandPanel, { label = item.label }, {
                get = function()
                    if item.key then return db()[item.key] and true or false end
                    if item.edgeTarget then
                        local on = not (ui.wfn and ui.wfn.db and ui.wfn.db.edgeTarget == false)
                        return on and not EM().IsEntryHidden("ForeverStockUINameplateEdgeAnchor")
                    end
                    if item.clickHints then
                        if ui.ClickCast and ui.ClickCast.Data then
                            local d = ui.ClickCast.Data()
                            return (d and d.hints and d.hints.enabled and true or false) and not EM().IsEntryHidden("ForeverStockUIClickHints")
                        end
                        return EM().Entry("ForeverStockUIClickHints") and not EM().IsEntryHidden("ForeverStockUIClickHints")
                    end
                    if item.module and ui.IsModuleEnabled and not ui.IsModuleEnabled(item.module) then return false end
                    if item.cdmPreset and ui.CooldownManager then
                        local g = findCDMGroup(item)
                        if g then
                            local fn = "ForeverStockUICDM" .. g.id
                            return (g.enabled ~= false) and not EM().IsEntryHidden(fn)
                        end
                    end
                    for _, fn in ipairs(resolveFrames(item)) do
                        if EM().Entry(fn) and not EM().IsEntryHidden(fn) then return true end
                    end
                    return false
                end,
                set = function(v)
                    if item.key then
                        db()[item.key] = v
                        if ui.ActionBars and ui.ActionBars.Apply then ui.ActionBars.Apply() end
                        EM().MarkDirty()
                    elseif item.edgeTarget then
                        if ui.wfn and ui.wfn.db then ui.wfn.db.edgeTarget = v and true or false end
                        if ui.wfn and ui.wfn.topEdge then
                            if not v and ui.wfn.topEdge.HideTarget then ui.wfn.topEdge.HideTarget(true) end
                            if ui.wfn.topEdge.SetEditPreview then ui.wfn.topEdge.SetEditPreview(v) end
                        end
                        if EM().Entry("ForeverStockUINameplateEdgeAnchor") then
                            EM().SetEntryHidden("ForeverStockUINameplateEdgeAnchor", not v)
                        end
                        EM().MarkDirty()
                    elseif item.clickHints then
                        if ui.ClickCast and ui.ClickCast.Data then
                            local d = ui.ClickCast.Data()
                            if d and d.hints then d.hints.enabled = v and true or false end
                            if ui.ClickCast.RefreshHints then ui.ClickCast.RefreshHints() end
                            if ui.Fire then ui.Fire("ClickCastHintsToggled", v and true or false) end
                        elseif ui.ClickCast and ui.ClickCast.ToggleHints then
                            ui.ClickCast.ToggleHints(v)
                        end
                        if EM().Entry("ForeverStockUIClickHints") then EM().SetEntryHidden("ForeverStockUIClickHints", not v) end
                        EM().MarkDirty()
                    elseif item.cdmPreset and ui.CooldownManager then
                        if v and item.module and ui.IsModuleEnabled and not ui.IsModuleEnabled(item.module) then
                            setModuleEnabled(item.module, true)
                        end
                        local g = findCDMGroup(item)
                        if not g and v and ui.CooldownManager.AddGroup then
                            local created = ui.CooldownManager.AddGroup(item.cdmName, item.cdmKind)
                            g = type(created) == "number" and ui.CooldownManager.Group and ui.CooldownManager.Group(created) or created
                            if type(g) == "table" then g.preset = item.cdmPreset end
                        end
                        if type(g) == "table" then
                            g.enabled = v
                            if ui.CooldownManager.Rebuild then ui.CooldownManager.Rebuild() end
                            local fn = "ForeverStockUICDM" .. g.id
                            if EM().Entry(fn) then EM().SetEntryHidden(fn, not v) end
                            EM().MarkDirty()
                        else
                            for _, fn in ipairs(resolveFrames(item)) do
                                if EM().Entry(fn) then EM().SetEntryHidden(fn, not v) end
                            end
                        end
                    else
                        if v and item.module and ui.IsModuleEnabled and not ui.IsModuleEnabled(item.module) then
                            setModuleEnabled(item.module, true)
                        end
                        local matched = false
                        for _, fn in ipairs(resolveFrames(item)) do
                            if EM().Entry(fn) then
                                matched = true
                                EM().SetEntryHidden(fn, not v)
                            end
                        end
                        if item.module and not v and not matched then
                            setModuleEnabled(item.module, false)
                        end
                    end
                    if row and row.Refresh then row:Refresh() end
                end,
            }, 182)
            row:SetPoint("TOPLEFT", 10 + col * 190, ey)
            checkRows[#checkRows + 1] = row
            col = col + 1
            if col >= 2 then
                col = 0
                ey = ey - 24
            end
        end
        if col > 0 then ey = ey - 24 end
        ey = ey - 4
    end
    local expandH = -ey + 6
    expandPanel:SetHeight(expandH)

    local expandBtn = CreateFrame("Button", nil, editor)
    expandBtn:SetSize(180, 20)
    expandBtn:SetPoint("TOP", 0, -148)
    local expandText = W.Text(expandBtn, W.fonts.label)
    expandText:SetPoint("CENTER", -8, 0)
    expandText:SetTextColor(1, 1, 1)
    local expandArrow = expandBtn:CreateTexture(nil, "OVERLAY")
    W.ApplyUV(expandArrow, W.UV.ddArrow)
    expandArrow:SetSize(10, 6)
    expandArrow:SetPoint("LEFT", expandText, "RIGHT", 6, 0)
    expandArrow:SetVertexColor(W.rgba(S.gold))

    local function syncExpand()
        W.SetVisible(expandPanel, expanded)
        expandBtn:ClearAllPoints()
        if expanded then
            expandBtn:SetPoint("TOP", expandPanel, "BOTTOM", 0, -4)
            expandText:SetText(L("Свернуть настройки", "Collapse options"))
            local u = W.UV.ddArrow
            expandArrow:SetTexCoord(u[2], u[3], u[5], u[4])
            editor:SetHeight(expandH + 214)
        else
            expandBtn:SetPoint("TOP", 0, -146)
            expandText:SetText(L("Развернуть настройки", "Expand options"))
            W.ApplyUV(expandArrow, W.UV.ddArrow)
            editor:SetHeight(COLLAPSED_H)
        end
    end
    expandBtn:SetScript("OnClick", function()
        PlaySound("igMainMenuOptionCheckBoxOn")
        expanded = not expanded
        syncExpand()
    end)

    -- Footer: Revert All Changes & Save
    local btnW = 196
    local revertBtn = W.Button(editor, L("Отменить изменения", "Revert All Changes"), btnW, function()
        EM().RevertAll()
    end, 24)
    revertBtn:SetPoint("BOTTOMLEFT", 24, 14)

    local saveBtn = W.Button(editor, L("Сохранить", "Save"), btnW, function()
        local active = EM().ActiveLayoutName()
        if active == "Modern (Preset)" or active == "Classic (Preset)" then
            openNameModal("saveas", active)
        else
            EM().Save()
        end
    end, 24)
    saveBtn:SetPoint("BOTTOMRIGHT", -24, 16)

    local function refreshUI()
        ddText:SetText(EM().ActiveLayoutName() or "Modern (Preset)")
        gridToggle:Refresh()
        gridSlider:Refresh()
        gridSlider:SetEnabled(db().editGrid and true or false)
        snapToggle:Refresh()
        advToggle:Refresh()
        for _, r in ipairs(checkRows) do r:Refresh() end
        local dirty = EM().IsDirty()
        if dirty then
            revertBtn:Enable()
            saveBtn:Enable()
        else
            revertBtn:Disable()
            saveBtn:Disable()
        end
    end

    EM()._onStateChanged = refreshUI
    editor:HookScript("OnShow", refreshUI)
    editor:HookScript("OnHide", closeAllModals)
    syncExpand()
    refreshUI()

    EditModeUI.chrome = chrome
    EditModeUI.refresh = refreshUI
end
