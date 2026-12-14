-- Options page of click-casting: inline binding table (key, type, action with icon, order, remove),
-- spell/macro/item pickers, drag-and-drop, class spell presets, always-targeting, smart resurrection,
-- and the hint panel settings.
local _, ui = ...
local L, W, S = ui.L, ui.Widgets, ui.Style
local max, min = math.max, math.min

local GENERAL_ACTIONS = {
    { "target", L("Выбрать цель", "Target unit") },
    { "focus", L("Сделать фокусом", "Set focus") },
    { "assist", L("Помочь (цель цели)", "Assist") },
    { "menu", L("Меню юнита", "Unit menu") },
    { "menu_nocombat", L("Меню (вне боя)", "Unit menu (out of combat)") },
}

local TYPE_CHOICES = {
    { "general", L("Общее", "General") },
    { "spell", L("Заклинание", "Spell") },
    { "macro", L("Макрос", "Macro") },
    { "macrotext", L("Свой макрос", "Custom macro") },
    { "item", L("Предмет", "Item") },
}

local TYPE_LABELS = {}
for _, t in ipairs(TYPE_CHOICES) do TYPE_LABELS[t[1]] = t[2] end

local function typeOfAction(action)
    if action == "spell" or action == "macro" or action == "macrotext" or action == "item" then return action end
    return "general"
end

local function buildMacroEditor(parent, su)
    local box = CreateFrame("Frame", nil, parent)
    box:SetFrameStrata("DIALOG")
    box:SetFrameLevel(parent:GetFrameLevel() + 40)
    box:SetSize(360, 200)
    box:SetPoint("CENTER", parent, "CENTER", 0, 40)
    W.Skin(box, { 0.06, 0.045, 0.03, 0.96 }, S.accent)
    box:EnableMouse(true)
    box:Hide()
    local title = W.Text(box, W.fonts.heading)
    title:SetPoint("TOPLEFT", 10, -8)
    title:SetText(L("Текст макроса (используйте @fuicc для цели наведения)", "Macro text (use @fuicc for hovered unit)"))
    local textBox = su.TextBox(box, 340, 120)
    textBox:SetPoint("TOPLEFT", 10, -30)
    local ok = W.Button(box, L("Готово", "Done"), 90, function()
        box:Hide()
        if box.onSave then box.onSave(textBox:GetText()) end
    end, 24)
    ok:SetPoint("BOTTOMRIGHT", -10, 10)
    local cancel = W.Button(box, L("Отмена", "Cancel"), 90, function() box:Hide() end, 24)
    cancel:SetPoint("RIGHT", ok, "LEFT", -6, 0)
    local tpl = W.Button(box, L("Шаблон @fuicc", "@fuicc template"), 120, function()
        textBox:SetText("/stopcasting\n/cast [@fuicc] ")
        textBox.edit:SetFocus()
    end, 24)
    tpl:SetPoint("BOTTOMLEFT", 10, 10)
    function box:Open(initial, onSave)
        box.onSave = onSave
        textBox:SetText(initial or "")
        box:Show()
        textBox.edit:SetFocus()
    end
    return box
end

local function build(parent, width)
    local cc, su = ui.ClickCast, ui.SuiteUI
    if not cc or not su or not ui.Suite then return su and su.Unavailable(parent, width) or 20 end
    local state = { listKey = nil, offset = 0 }
    local refresh, macroEditor
    local function data() return cc.Data() end
    local function listKey() return state.listKey or cc.ListKey() end
    local function changed()
        cc.Apply()
        if refresh then refresh() end
    end

    local y = 0
    su.Anchor(parent, L("Привязки", "Bindings"), 0)
    local grid = su.Grid(parent, 0, y, width, 2)
    grid:Add({ "toggle", L("Включить назначение клавиш", "Enable click-casting") }, su.Access(data, "enabled", true, changed))
    grid:Add({ "toggle", L("Также на стандартных рамках", "Also on the stock unit frames") },
        su.Access(data, "stockFrames", false, changed))
    grid:Add({ "toggle", L("Срабатывать при нажатии (не при отпускании)", "Act on press (not on release)"),
        tooltip = L("Клик и клавиша срабатывают сразу при нажатии. При отпускании клик теряется, если курсор успел сойти на соседний фрейм.",
            "Clicks and keys act as soon as they are pressed. On release a click is lost when the cursor has slid onto the next frame.") },
        su.Access(data, "downClick", true, changed))
    grid:Add({ "toggle", L("Один набор для обоих наборов талантов", "One set for both talent specs") },
        su.Access(data, "useCommon", false, function() state.listKey = nil changed() end))
    grid:Add({ "select", L("Всегда брать в цель", "Always target"), values = {
        { "off", L("Выключено", "Off") }, { "left", L("Только ЛКМ", "Left click only") },
        { "any", L("Любые заклинания", "Any spell") } } }, su.Access(data, "alwaysTarget", "off", changed))
    grid:Add({ "select", L("Умное воскрешение", "Smart resurrection"), values = {
        { "off", L("Выключено", "Off") }, { "normal", L("Обычное", "Normal") },
        { "normal+combat", L("Обычное + в бою", "Normal + Combat") } } }, su.Access(data, "smartRes", "off", changed))
    grid:Add({ "select", L("Редактировать набор", "Edit the set"), values = function()
        local current = ui.Suite.TalentGroup()
        return {
            { "common", L("Общий", "Common") },
            { 1, L("Основные таланты", "Primary talents") .. (current == 1 and L(" (активны)", " (active)") or "") },
            { 2, L("Дополнительные таланты", "Secondary talents") .. (current == 2 and L(" (активны)", " (active)") or "") },
        }
    end }, {
        get = function() return listKey() end,
        set = function(value) state.listKey = value; state.offset = 0; refresh() end,
    }, true)
    y = y - grid:Height() - 4

    -- SELFCAST conflict warning
    local conflictText = W.Text(parent, W.fonts.small)
    conflictText:SetPoint("TOPLEFT", 0, y)
    conflictText:SetTextColor(1, 0.35, 0.3)
    local clearSelfCast = W.Button(parent, L("Убрать конфликт", "Clear conflict"), 130, function()
        if not InCombatLockdown() and SetModifiedClick and SaveBindings and GetCurrentBindingSet then
            SetModifiedClick("SELFCAST", "NONE")
            SaveBindings(GetCurrentBindingSet())
        end
        refresh()
    end, 20)
    clearSelfCast:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, y + 2)
    local hasConflict = GetModifiedClick and GetModifiedClick("SELFCAST") and GetModifiedClick("SELFCAST") ~= "NONE"
    if hasConflict then
        conflictText:SetText(L("Конфликт: клавиша самоприменения клиента (", "Conflict: client self-cast key (")
            .. tostring(GetModifiedClick("SELFCAST")) .. ")")
        y = y - 24
    else
        conflictText:Hide()
        clearSelfCast:Hide()
    end

    local listHeader = W.Header(parent, L("Привязки набора (ПКМ по строке — удалить)", "Bindings (right-click a row to remove)"), width)
    listHeader:SetPoint("TOPLEFT", 0, y)
    y = y - 28

    -- Inline binding table
    local VISIBLE, ROW_H = 10, 26
    local tableH = VISIBLE * ROW_H + 4
    local tbl = CreateFrame("Frame", nil, parent)
    tbl:SetPoint("TOPLEFT", 0, y)
    tbl:SetWidth(width)
    tbl:SetHeight(tableH)
    W.Skin(tbl, { 0.045, 0.032, 0.022, 0.68 }, S.border)
    tbl:EnableMouseWheel(true)
    local thumb = tbl:CreateTexture(nil, "OVERLAY")
    thumb:SetTexture("Interface\\Buttons\\WHITE8X8")
    thumb:SetVertexColor(W.rgba(S.accent, 0.72))
    thumb:SetWidth(2)

    local keyW = max(115, math.floor(width * 0.27))
    local typeW = max(86, math.floor(width * 0.19))
    local ctrlW = 68
    local actW = max(120, width - keyW - typeW - ctrlW - 18)

    local function openSpellMenu(owner, idx, b)
        local items = { { "__custom__", "|cffffd27a" .. L("Ввести ID или название…", "Enter ID or name…") .. "|r" } }
        local seen = {}
        for _, sp in ipairs(cc.ClassSpells()) do
            seen[sp.name] = true
            items[#items + 1] = { sp.name, ("|T%s:16:16:0:0|t %s"):format(sp.icon or "", sp.name) }
        end
        for _, sp in ipairs(su.SpellbookItems()) do
            if not seen[sp[1]] then items[#items + 1] = sp end
        end
        W.OpenList(owner, items, b.value, function(val)
            if val == "__custom__" then
                su.Prompt(L("ID или название заклинания", "Spell ID or name"), tostring(b.value or ""), function(text)
                    local id = tonumber(text)
                    local name = id and GetSpellInfo and GetSpellInfo(id) or text
                    cc.Update(listKey(), idx, { action = "spell", value = name })
                    refresh()
                end)
            else
                cc.Update(listKey(), idx, { action = "spell", value = val })
                refresh()
            end
        end, 260)
    end

    local function openItemMenu(owner, idx, b)
        local items = { { "__custom__", "|cffffd27a" .. L("Ввести название или ID…", "Enter item name or ID…") .. "|r" } }
        for _, slot in ipairs(cc.QUICK_SLOTS or { 13, 14, 6, 10, 15 }) do
            local tex = GetInventoryItemTexture and GetInventoryItemTexture("player", slot) or "Interface\\Icons\\INV_Misc_Bag_08"
            items[#items + 1] = { tostring(slot), ("|T%s:16:16:0:0|t %s"):format(tex, cc.SLOT_NAMES[slot] or ("Slot " .. slot)) }
        end
        if GetInventoryItemID and IsUsableItem then
            for slot = 1, 17 do
                local id = GetInventoryItemID("player", slot)
                if id and IsUsableItem(id) then
                    local link = GetInventoryItemLink and GetInventoryItemLink("player", slot) or ("item:" .. id)
                    local name = link:gsub("[%[%]]", "")
                    local tex = GetInventoryItemTexture and GetInventoryItemTexture("player", slot) or ""
                    items[#items + 1] = { tostring(slot), ("|T%s:16:16:0:0|t %s"):format(tex, name) }
                end
            end
        end
        W.OpenList(owner, items, tostring(b.value or ""), function(val)
            if val == "__custom__" then
                su.Prompt(L("Название или ID предмета", "Item name or ID"), tostring(b.value or ""), function(text)
                    cc.Update(listKey(), idx, { action = "item", value = text })
                    refresh()
                end)
            else
                cc.Update(listKey(), idx, { action = "item", value = val })
                refresh()
            end
        end, 260)
    end

    local function openActionMenu(owner, idx, b)
        local kind = typeOfAction(b.action)
        if kind == "general" then
            W.OpenList(owner, GENERAL_ACTIONS, b.action, function(val)
                cc.Update(listKey(), idx, { action = val, value = "" })
                refresh()
            end, 220)
        elseif kind == "spell" then
            openSpellMenu(owner, idx, b)
        elseif kind == "macro" then
            local items = { { "__custom__", "|cffffd27a" .. L("Ввести имя макроса…", "Enter macro name…") .. "|r" } }
            for _, m in ipairs(su.MacroItems()) do items[#items + 1] = m end
            W.OpenList(owner, items, b.value, function(val)
                if val == "__custom__" then
                    su.Prompt(L("Имя макроса", "Macro name"), tostring(b.value or ""), function(text)
                        cc.Update(listKey(), idx, { action = "macro", value = text })
                        refresh()
                    end)
                else
                    cc.Update(listKey(), idx, { action = "macro", value = val })
                    refresh()
                end
            end, 240)
        elseif kind == "macrotext" then
            if not macroEditor then macroEditor = buildMacroEditor(parent, su) end
            macroEditor:Open(b.value, function(text)
                cc.Update(listKey(), idx, { action = "macrotext", value = text })
                refresh()
            end)
        elseif kind == "item" then
            openItemMenu(owner, idx, b)
        end
    end

    local function cellButton(row, w, onClick)
        local btn = CreateFrame("Button", nil, row)
        btn:SetWidth(w)
        btn:SetHeight(ROW_H - 4)
        btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        local bg = btn:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(btn)
        bg:SetTexture("Interface\\Buttons\\WHITE8X8")
        bg:SetVertexColor(0.08, 0.06, 0.04, 0.55)
        local hl = btn:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints(btn)
        hl:SetTexture("Interface\\Buttons\\WHITE8X8")
        hl:SetVertexColor(1, 0.85, 0.4, 0.14)
        btn.text = W.Text(btn, W.fonts.label)
        btn.text:SetPoint("LEFT", 5, 0)
        btn.text:SetPoint("RIGHT", -5, 0)
        btn.text:SetHeight(ROW_H - 4)
        btn:SetScript("OnClick", function(self, mouse)
            if not row.index then return end
            if mouse == "RightButton" then
                cc.Remove(listKey(), row.index)
                refresh()
            else
                onClick(self, row.index)
            end
        end)
        return btn
    end

    local rows = {}
    for i = 1, VISIBLE do
        local row = CreateFrame("Frame", nil, tbl)
        row:SetHeight(ROW_H)
        row:SetPoint("TOPLEFT", 2, -2 - (i - 1) * ROW_H)
        row:SetPoint("RIGHT", tbl, "RIGHT", -6, 0)

        row.keyBtn = cellButton(row, keyW, function(_, idx)
            su.CaptureKey(function(key, mods)
                cc.Update(listKey(), idx, { key = key, mods = mods })
                refresh()
            end)
        end)
        row.keyBtn:SetPoint("LEFT", 2, 0)
        row.keyBtn.text:SetTextColor(1, 0.82, 0.48)

        row.typeBtn = cellButton(row, typeW, function(btn, idx)
            local b = cc.List(listKey())[idx]
            if not b then return end
            W.OpenList(btn, TYPE_CHOICES, typeOfAction(b.action), function(kind)
                if kind == "general" then
                    cc.Update(listKey(), idx, { action = "target", value = "" })
                elseif typeOfAction(b.action) ~= kind then
                    cc.Update(listKey(), idx, { action = kind, value = "" })
                end
                refresh()
            end, 160)
        end)
        row.typeBtn:SetPoint("LEFT", row.keyBtn, "RIGHT", 3, 0)

        row.actionBtn = cellButton(row, actW, function(btn, idx)
            local b = cc.List(listKey())[idx]
            if b then openActionMenu(btn, idx, b) end
        end)
        row.actionBtn:SetPoint("LEFT", row.typeBtn, "RIGHT", 3, 0)
        row.actionBtn.icon = row.actionBtn:CreateTexture(nil, "ARTWORK")
        row.actionBtn.icon:SetSize(16, 16)
        row.actionBtn.icon:SetPoint("LEFT", 4, 0)
        row.actionBtn.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        row.actionBtn.text:ClearAllPoints()
        row.actionBtn.text:SetPoint("LEFT", row.actionBtn.icon, "RIGHT", 5, 0)
        row.actionBtn.text:SetPoint("RIGHT", -4, 0)
        row.actionBtn:SetScript("OnReceiveDrag", function()
            if not (row.index and GetCursorInfo) then return end
            local kind, a, b = GetCursorInfo()
            if kind == "spell" and GetSpellName then
                local name = GetSpellName(a, b)
                if name then cc.Update(listKey(), row.index, { action = "spell", value = name }) end
            elseif kind == "macro" and GetMacroInfo then
                local name = GetMacroInfo(a)
                if name then cc.Update(listKey(), row.index, { action = "macro", value = name }) end
            elseif kind == "item" and GetItemInfo then
                local name = GetItemInfo(a)
                if name then cc.Update(listKey(), row.index, { action = "item", value = name }) end
            end
            if ClearCursor then ClearCursor() end
            refresh()
        end)

        row.upBtn = W.Button(row, "▲", 20, function()
            if row.index then cc.Move(listKey(), row.index, -1); refresh() end
        end, ROW_H - 6)
        row.upBtn:SetPoint("LEFT", row.actionBtn, "RIGHT", 3, 0)
        row.downBtn = W.Button(row, "▼", 20, function()
            if row.index then cc.Move(listKey(), row.index, 1); refresh() end
        end, ROW_H - 6)
        row.downBtn:SetPoint("LEFT", row.upBtn, "RIGHT", 2, 0)
        row.delBtn = W.Button(row, "X", 20, function()
            if row.index then cc.Remove(listKey(), row.index); refresh() end
        end, ROW_H - 6)
        row.delBtn:SetPoint("LEFT", row.downBtn, "RIGHT", 2, 0)
        row.delBtn.text:SetTextColor(W.rgba(S.danger))

        rows[i] = row
    end

    local function scrollTable(delta)
        local list = cc.List(listKey())
        local maxOff = max(0, #list - VISIBLE)
        state.offset = max(0, min(maxOff, state.offset - delta))
        refresh()
    end
    tbl:SetScript("OnMouseWheel", function(_, delta) scrollTable(delta) end)

    y = y - tableH - 8
    local addBtn = W.Button(parent, L("+ Добавить", "+ Add"), 110, function()
        local idx = cc.AddEmpty(listKey())
        state.offset = max(0, idx - VISIBLE)
        refresh()
    end, 24)
    addBtn:SetPoint("TOPLEFT", 0, y)
    local basicsBtn = W.Button(parent, L("Базовые", "Basics"), 95, function()
        cc.ApplyBasics(listKey())
        refresh()
    end, 24)
    basicsBtn:SetPoint("LEFT", addBtn, "RIGHT", 6, 0)
    local copyBtn = W.Button(parent, L("Копировать из…", "Copy from…"), 130, function(self)
        local items = {}
        for _, key in ipairs({ "common", 1, 2 }) do
            if key ~= listKey() then
                items[#items + 1] = { key, key == "common" and L("Общий", "Common") or (L("Таланты ", "Talents ") .. key) }
            end
        end
        W.OpenList(self, items, nil, function(source)
            local target = cc.List(listKey())
            for i = #target, 1, -1 do target[i] = nil end
            for _, binding in ipairs(cc.List(source)) do target[#target + 1] = ui.CopyTable(binding) end
            state.offset = 0
            changed()
        end, 200)
    end, 24)
    copyBtn:SetPoint("LEFT", basicsBtn, "RIGHT", 6, 0)
    local clearBtn = W.Button(parent, L("Очистить", "Clear"), 95, function()
        su.Confirm(L("Удалить все привязки этого набора?", "Remove every binding of this set?"), function()
            local list = cc.List(listKey())
            for i = #list, 1, -1 do list[i] = nil end
            state.offset = 0
            changed()
        end)
    end, 24)
    clearBtn:SetPoint("LEFT", copyBtn, "RIGHT", 6, 0)
    clearBtn.text:SetTextColor(W.rgba(S.danger))
    y = y - 34

    -- Hint panel settings
    local function hintsTable() return data().hints end
    local function hintsChanged() if cc.RefreshHints then cc.RefreshHints() end end
    local function h(key, default) return su.Access(hintsTable, key, default, hintsChanged) end
    local hintsGrid = su.Grid(parent, 0, y, width, 2)
    hintsGrid:Header(L("Панель подсказок клавиш", "Key binding hint panel"), L("Панель подсказок", "Hint panel"))
    hintsGrid:Add({ "toggle", L("Подсказки назначения клавиш", "Key binding hints"),
        tooltip = L("Также: /fuikeys или клавиша в «Назначении клавиш» -> Forever UI.",
            "Also: /fuikeys or a key in Key Bindings -> Forever UI.") }, h("enabled", true))
    hintsGrid:Add({ "range", L("Прозрачность панели", "Panel opacity"), min = 0.1, max = 1, step = 0.05 }, h("alpha", 1))
    hintsGrid:Add({ "select", L("Когда показывать", "When to show"), values = {
        { "always", L("Всегда", "Always") }, { "group", L("В группе или рейде", "In a party or raid") },
        { "ooc", L("Только вне боя", "Out of combat only") },
        { "hover", L("При наведении на фрейм", "While hovering a unit frame") } } }, h("show", "group"))
    hintsGrid:Add({ "color", L("Фон (с прозрачностью)", "Background (with opacity)"), alpha = true },
        h("background", { 0.04, 0.04, 0.05, 0.55 }))
    hintsGrid:Add({ "color", L("Рамка", "Border"), alpha = true }, h("border", { 0.85, 0.72, 0.45, 0.5 }))
    hintsGrid:Add({ "color", L("Цвет сочетаний", "Key colour") }, h("keyColor", { 1, 0.82, 0.48 }))
    hintsGrid:Add({ "toggle", L("Заголовок", "Title") }, h("title", true))
    hintsGrid:Add({ "range", L("Столбцов", "Columns"), min = 1, max = 3, step = 1 }, h("columns", 1))
    hintsGrid:Text(L("Панель перемещается в режиме редактирования; ПКМ по ней открывает эту страницу.",
        "Move the panel in Edit Mode; right click it there to open this page."))
    y = y - hintsGrid:Height()

    refresh = function()
        local list = cc.List(listKey())
        local maxOff = max(0, #list - VISIBLE)
        if state.offset > maxOff then state.offset = maxOff end
        for i, row in ipairs(rows) do
            local idx = state.offset + i
            local b = list[idx]
            row.index = b and idx or nil
            if b then
                row.keyBtn.text:SetText(cc.FormatKey(b))
                row.typeBtn.text:SetText(TYPE_LABELS[typeOfAction(b.action)] or "")
                local icon, label = cc.BindingVisual(b)
                row.actionBtn.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
                row.actionBtn.text:SetText((label and label ~= "") and label or L("Выбрать…", "Choose…"))
                row:Show()
            else
                row:Hide()
            end
        end
        if #list > VISIBLE then
            local hThumb = tableH - 4
            local sz = max(16, hThumb * VISIBLE / #list)
            thumb:ClearAllPoints()
            thumb:SetHeight(sz)
            thumb:SetPoint("TOPRIGHT", -2, -2 - (hThumb - sz) * state.offset / (#list - VISIBLE))
            thumb:Show()
        else
            thumb:Hide()
        end
        grid:Refresh()
        hintsGrid:Refresh()
    end
    parent.refreshClicks = refresh
    parent.clickRows = rows
    parent:SetScript("OnShow", refresh)
    ui.RegisterCallback("SuiteProfileChanged", function() state.offset = 0; refresh() end, "ClickCastOptionsProfile")
    ui.RegisterCallback("SuiteTalentsChanged", function() refresh() end, "ClickCastOptionsTalents")
    ui.RegisterCallback("ClickCastHintsToggled", function() refresh() end, "ClickCastOptionsHints")
    refresh()
    return -y
end

ui.RegisterOptions("clickcast", {
    title = L("Назначение клавиш (Click-Casting)", "Click-casting"),
    hidden = true,
    description = L("Заклинания по наведению на фреймы группы и рейда: мышь, колесо, клавиши, модификаторы.",
        "Spells on hovered party and raid frames: mouse, wheel, keys, modifiers."),
    icon = "Interface\\Icons\\Spell_Holy_FlashHeal",
    group = "combat",
    order = 6,
    sections = {
        { options = {
            { "custom", build = build, refresh = function(holder)
                if holder.refreshClicks then holder.refreshClicks() end
            end },
        } },
    },
})

local gfSpec = ui.GetModule and ui.GetModule("groupframes")
if gfSpec and gfSpec.sections then
    local clickOpt = {
        "custom",
        type = "custom",
        build = build,
        refresh = function(holder)
            if holder.refreshClicks then holder.refreshClicks() end
        end,
    }
    local clickSec = {
        id = "clickcast",
        title = L("Назначение клавиш", "Click-Casting"),
        group = L("Управление", "Controls"),
        options = { clickOpt },
    }
    clickOpt.section = clickSec
    clickOpt.module = gfSpec
    gfSpec.sections[#gfSpec.sections + 1] = clickSec
    if gfSpec.options then
        gfSpec.options[#gfSpec.options + 1] = clickOpt
    end
end
