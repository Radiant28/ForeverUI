-- Options page of the Cooldown Manager. Simplified list page (spec.layout = "list") with five
-- beginner-friendly items: general mode/sound + quick actions, group look/size, combat cues,
-- group list, and spell list with quick per-entry toggles. The edited group is shown on screen
-- as a live preview while the page is open.
local _, ui = ...
local L, W, S = ui.L, ui.Widgets, ui.Style

local function CDM() return ui.CooldownManager end
local function SU() return ui.SuiteUI end
local function main() return ui.Settings() end
local function cdmData()
    local cdm, suite = CDM(), ui.Suite
    if cdm and suite and suite.ready then return cdm.Data() end
end

local classFallback = {
    WARRIOR = L("Воин", "Warrior"), PALADIN = L("Паладин", "Paladin"), HUNTER = L("Охотник", "Hunter"),
    ROGUE = L("Разбойник", "Rogue"), PRIEST = L("Жрец", "Priest"), DEATHKNIGHT = L("Рыцарь смерти", "Death Knight"),
    SHAMAN = L("Шаман", "Shaman"), MAGE = L("Маг", "Mage"), WARLOCK = L("Чернокнижник", "Warlock"), DRUID = L("Друид", "Druid"),
}
local function className(class)
    local names = LOCALIZED_CLASS_NAMES_MALE
    return names and names[class] or classFallback[class] or class
end
local function treeName(class, tree)
    return tree and tree > 0 and CDM().TreeNames(class)[tree] or L("без талантов", "no talents")
end
local function soundItems() return ui.Suite and ui.Suite.SoundItems() or { { "", L("Без звука", "None") } } end
local inheritToggleValues = {
    { "", L("Как у группы", "As the group") },
    { "on", L("Показывать", "Show") },
    { "off", L("Скрыть", "Hide") },
}
local glowWhenValues = {
    { "", L("Нет", "Off") },
    { "ready", L("Когда готово", "When ready") },
    { "active", L("Когда активно", "When active") },
    { "expiring", L("Когда заканчивается", "When expiring") },
    { "missing", L("Когда отсутствует", "When missing") },
    { "aura", L("По ауре / стакам", "By aura / stacks") },
}

-- Hints by setting key: what the option is for. hinted() makes a grid attach them as tooltips.
local hints = {
    enabled = L("Выключенная группа не показывается нигде, но её настройки сохраняются.",
        "A disabled group is shown nowhere, its settings are kept."),
    sort = L("«По роли» ставит вперёд важное для вашей роли. «Как в списке» — строго ваш порядок.",
        "“By role” puts key skills first. “As listed” keeps your order."),
    stackCooldowns = L("Переносит способности на перезарядке в правый конец ряда, а срочные и готовые держит слева. "
        .. "Когда скилл откатился, он возвращается на своё место по порядку.",
        "Moves skills on cooldown to the right tail of the row while keeping ready and urgent skills on the left."),
    showKeybind = L("Показывает назначенную клавишу в правом верхнем углу иконки.",
        "Shows the bound key in the top-right corner of the icon."),
    animateMove = L("Плавное скольжение иконок при смене позиции в стеке.",
        "Smoothly slides icons when their position in the stack changes."),
    pressAnim = L("Короткое тактильное нажатие и вспышка на иконке, когда вы применяете заклинание.",
        "A brief tactile push and flash on the icon when you cast the spell."),
    showGCD = L("Показывает полупрозрачную тёмную спираль общего ГКД (~1,5 с) без цифр в центре.",
        "Shows a translucent dark global cooldown sweep (~1.5 s) without centre numbers."),
    executeAlert = L("Подсвечивает добивающие способности алым свечением, когда здоровья цели хватает на убийство.",
        "Highlights lethal finisher skills in crimson when the target's health is within lethal damage."),
    size = L("Сторона иконки в пикселях.", "Side of an icon in pixels."),
    barWidth = L("Ширина полосы прогресса в пикселях.", "Width of a progress bar in pixels."),
    barHeight = L("Высота полосы прогресса в пикселях.", "Height of a progress bar in pixels."),
    perRow = L("Сколько элементов в ряду до переноса.", "How many elements fit a row before it wraps."),
    spacing = L("Расстояние между элементами.", "Distance between elements."),
    timerSize = L("Размер цифр таймера.", "Size of the timer numbers."),
    showSwipe = L("Тёмная спираль перезарядки поверх иконки.", "The dark sweep over the icon while it recharges."),
    showTimer = L("Цифры оставшегося времени на иконке.", "Remaining time as numbers on the icon."),
    alpha = L("Прозрачность группы в бою.", "Opacity of the group in combat."),
    oocAlpha = L("Прозрачность группы вне боя: уменьшите, чтобы панели не отвлекали.",
        "Opacity of the group out of combat: lower it to keep the panels out of the way."),
    cooldownDim = L("Яркость иконки на перезарядке (1 — как у готовой). За 3 секунды до готовности иконка плавно "
        .. "просыпается, а цифры таймера всегда остаются на полной яркости.",
        "Brightness of an icon on cooldown (1 = same as ready). In the last 3 seconds it smoothly wakes up while "
        .. "the timer numbers stay at full opacity."),
    popReady = L("Короткий импульс масштаба и вспышка на самой иконке при откате КД (длиннее ГКД), проке, наборе "
        .. "стаков или срабатывании боевого триггера.",
        "A brief scale pulse and flash on the icon itself when a real cooldown finishes, a proc lands or a combat "
        .. "trigger fires."),
    interruptAlert = L("Когда враждебная цель читает прерываемое заклинание и способность прерывания готова и в "
        .. "радиусе, иконка получает фиолетовое свечение и импульс.",
        "When a hostile target casts an interruptible spell and your interrupt is ready and in range, its icon gets "
        .. "a violet glow and pop."),
    defensiveAlert = L("В бою, когда ваше здоровье падает ниже порога, готовые защитные КД получают голубое свечение "
        .. "и импульс.",
        "In combat, when your health drops below the threshold, ready defensive cooldowns get a sky-blue glow and pop."),
    defensiveHp = L("Процент здоровья игрока в бою, при котором подсвечиваются защитные способности.",
        "Player health percentage in combat at which defensive cooldowns highlight."),
    timerColors = L("Белый > жёлтый (10 с) > ярко-золотой (последние 3 с); у активного баффа — цвет «Активно», у "
        .. "истекающего дебаффа — красный.",
        "White > yellow (10 s) > bright gold (last 3 s); the “Active” colour while the buff is up, red when warning."),
    rangeTint = L("Лёгкий красный оттенок, когда цель вне радиуса заклинания, синий — не хватает ресурса.",
        "A light red tint when the target is out of range, blue when out of resource."),
    spell = L("ID или название; несколько вариантов через запятую; item:ID — предмет, slot:13 — аксессуар.",
        "An id or a name; several alternatives separated by commas; item:ID — an item, slot:13 — a trinket."),
    unit = L("На ком отслеживать бафф или дебафф.", "Which unit to track the buff or debuff on."),
    glowWhen = L("Условие свечения иконки: когда заклинание готово, активно (идёт бафф/ДоТа), скоро закончится, "
        .. "отсутствует или активна указанная аура/стаки.",
        "Condition for the icon glow: when ready, active, expiring soon, missing or matching an aura/stacks."),
    condAura = L("ID или название баффа (на вас) / дебаффа (на цели), чьи стаки и наличие проверяются и выводятся на иконку.",
        "ID or name of the buff (on you) / debuff (on target) whose stacks and presence show on this icon."),
    condUnit = L("Где искать указанную ауру: на игроке (бафф) или на цели (дебафф).",
        "Where to check the aura: on player (buff) or on target (debuff)."),
    condStacks = L("Сколько стаков ауры нужно для подсветки (0 — достаточно самого наличия ауры, >0 — от X стаков и выше).",
        "Minimum stacks required to glow (0 = aura present, >0 = X stacks or more)."),
    executeGlow = L("Подсвечивать этот скилл, когда здоровья цели хватает для моментального убийства.",
        "Highlight this spell when target health is low enough to kill in one hit."),
    warn = L("За сколько секунд до спадания рамка становится красной.", "How many seconds before fading the border turns red."),
    showMissing = L("Показывает иконку с красной подсветкой, когда именно вашего дебаффа нет на враждебной цели "
        .. "(чужой дебафф не считается).",
        "Shows the icon with a red glow when your own debuff is missing on a hostile target (other players' copies "
        .. "do not count)."),
    onlyCombat = L("Показывать это заклинание только во время боя.", "Show this entry only while in combat."),
}
local function hinted(grid)
    local add = grid.Add
    function grid:Add(opt, access, full, enabled)
        if access and access.hint and not opt.tooltip then opt.tooltip = hints[access.hint] end
        return add(self, opt, access, full, enabled)
    end
    return grid
end
local function tagged(access, path)
    access.hint = type(path) == "table" and path[#path] or path
    return access
end

---------------------------------------------------------------------------------------------------
-- Shared state of the page: the chosen group and entry, and the refresh of every block.
---------------------------------------------------------------------------------------------------
local shared = { group = nil, item = nil, add = { spell = "", kind = "cooldown" }, notes = {} }
local blocks = {}

local function selectedGroup()
    local cdm = CDM()
    if not cdm then return nil end
    if shared.group and cdm.Group(shared.group) then return cdm.Group(shared.group) end
    local first = cdm.Groups()[1]
    shared.group = first and first.id
    return first
end
local function selectedItem()
    local group = selectedGroup()
    return group and shared.item and group.items[shared.item]
end
local function hasGroup() return selectedGroup() ~= nil end
local function hasItem() return selectedItem() ~= nil end
local function isBars() local group = selectedGroup() return group ~= nil and group.kind == "bars" end
local function isIcons() local group = selectedGroup() return group ~= nil and group.kind ~= "bars" end
local function itemKind(...)
    local kinds = { ... }
    return function()
        local entry = selectedItem()
        if not entry then return false end
        for _, kind in ipairs(kinds) do if entry.kind == kind then return true end end
        return false
    end
end

local function refreshAll()
    for _, refresh in ipairs(blocks) do refresh() end
    local cdm, page = CDM(), shared.page
    if cdm and page and page:IsVisible() then
        local group = selectedGroup()
        cdm.SetPreview(true, group and group.id)
    end
end
local function changed()
    CDM().Rebuild()
    refreshAll()
end
local function itemChanged()
    local cdm = CDM()
    cdm.RefreshCombatLog()
    cdm.Rebuild()
    refreshAll()
end
local function settingsChanged()
    if CDM() then CDM().SettingsChanged() end
    refreshAll()
end
local function selectGroup(id, item)
    shared.group, shared.item = id, item
    refreshAll()
end

local function addBlock(parent, page, refresh)
    if shared.page ~= page then shared.page, blocks = page, {} end
    blocks[#blocks + 1] = refresh
    parent.refreshBlock = refresh
end
local function refreshBlock(holder) if holder.refreshBlock then holder.refreshBlock() end end

local function g(key, default)
    if default == nil then default = CDM().groupDefaults[key] end
    return tagged(SU().Access(selectedGroup, key, default, changed), key)
end
local function it(key, default)
    if default == nil then default = CDM().itemDefaults[key] end
    return tagged(SU().Access(selectedItem, key, default, itemChanged), key)
end

-- Name and icon of an entry as the lists show it.
local function describeItem(entry)
    local cdm = CDM()
    local name, icon = ui.Suite.SpellInfo(ui.Suite.ParseSpellList(entry.spell)[1])
    local spell = tostring(entry.spell or "")
    if spell:match("^item:%d+$") then
        local itemName, _, _, _, _, _, _, _, _, itemIcon = GetItemInfo(tonumber(spell:match("%d+")))
        name, icon = itemName or spell, itemIcon
    elseif spell:match("^slot:%d+$") then
        local slot = tonumber(spell:match("%d+"))
        name, icon = L("Слот ", "Slot ") .. slot, GetInventoryItemTexture("player", slot)
    elseif entry.kind == "missing" and entry.missingType ~= "aura" then
        for _, value in ipairs(cdm.missingTypes) do if value[1] == entry.missingType then name = value[2] end end
    elseif entry.kind == "totem" and tonumber(entry.spell) and tonumber(entry.spell) <= 4 then
        name = L("Тотем, слот ", "Totem slot ") .. entry.spell
    end
    local text = entry.label and entry.label ~= "" and entry.label or name or spell
    if (entry.spec or 0) > 0 then
        text = text .. " |cff8f8f96(" .. (cdm.TreeNames(entry.class)[entry.spec] or ("#" .. entry.spec)) .. ")|r"
    end
    return text, icon or "Interface\\Icons\\INV_Misc_QuestionMark"
end

---------------------------------------------------------------------------------------------------
-- Group picker and group section builder
---------------------------------------------------------------------------------------------------
local function groupPicker(grid)
    grid:Add({ "select", L("Группа", "Group"), tooltip = L("Какую группу трекеров редактирует этот пункт. Выбор "
        .. "общий для всех пунктов, она же показана на экране.", "The tracker group this item edits. The choice is "
        .. "shared by every item; that group is shown on screen."), values = function()
        local values = {}
        for _, group in ipairs(CDM().Groups()) do values[#values + 1] = { group.id, group.name or "?" } end
        if #values == 0 then values[1] = { 0, L("Нет групп", "No groups") } end
        return values
    end }, {
        get = function() local group = selectedGroup() return group and group.id or 0 end,
        set = function(id) if id ~= 0 then selectGroup(id, nil) end end,
    }, true)
end

local function groupSection(fill)
    return function(parent, width, _, page)
        local cdm, su = CDM(), SU()
        if not (cdm and su and ui.Suite) then return su and su.Unavailable(parent, width) or 20 end
        local grid = hinted(su.Grid(parent, 0, 0, width, width >= 470 and 2 or 1))
        groupPicker(grid)
        fill(grid, cdm)
        addBlock(parent, page, function() grid:Refresh() end)
        grid:Refresh()
        return grid:Height()
    end
end

---------------------------------------------------------------------------------------------------
-- 1. Overview: quick actions and status
---------------------------------------------------------------------------------------------------
local function buildOverview(parent, width, _, page)
    local cdm, su = CDM(), SU()
    if not (cdm and su and ui.Suite) then return su and su.Unavailable(parent, width) or 20 end
    local grid = su.Grid(parent, 0, 0, width, width >= 470 and 2 or 1)
    grid:Text(L("Панели сами подстраиваются под класс, ветку талантов и роль — ничего настраивать с нуля не нужно. "
        .. "Нажмите «Тест / двигать панели», чтобы перетащить группы мышью, или настройте размер и боевую индикацию "
        .. "в пунктах ниже.",
        "Panels adapt to your class, talent tree and role automatically. Click “Test / move panels” to drag groups "
        .. "with the mouse, or tune size and combat cues in the items below."))
    local testRow = grid:Add({ "button", L("Тест / двигать панели", "Test / move panels"),
        func = function() cdm.SetTest(not cdm.IsTesting()) end,
        tooltip = L("Показывает заклинания текущей ветки с учебными таймерами и разрешает перетаскивать группы мышью. "
            .. "Выход: эта кнопка, кнопка режима на экране или вход в бой.",
            "Shows your spec spells with fake timers and lets you drag groups with the mouse. Leave with this "
            .. "button, the mode button on screen or by entering combat.") })
    grid:Add({ "button", L("Режим редактирования", "Edit Mode"), func = function()
        if ui.EditMode and ui.EditMode.Open then
            if ForeverUIOptions then ForeverUIOptions:Hide() end
            ui.EditMode.Open()
        end
    end })
    grid:Add({ "button", L("Сбросить раскладку ветки", "Reset spec layout"),
        func = function()
            su.Confirm(L("Вернуть заводскую раскладку текущей ветки талантов? Её элементы и позиции групп сбросятся.",
                "Restore the factory layout of the current talent tree? Its entries and group positions will reset."),
                function()
                    local addedGroups, addedItems = cdm.ResetSpec()
                    shared.notes.reset = (L("Ветка сброшена: групп %d, элементов %d.", "Tree reset: %d groups, %d entries."))
                        :format(addedGroups or 0, addedItems or 0)
                    refreshAll()
                end)
        end })
    local status = grid:Text(" \n ")
    addBlock(parent, page, function()
        local class, tree = cdm.CurrentSpec()
        local mode = cdm.ActiveMode()
        local modeText = cdm.modeNames[mode] or mode
        local db = cdmData()
        if db and db.mode == "auto" then modeText = cdm.modeNames.auto .. " > " .. modeText end
        local text = (L("Сейчас: %s (%s), режим: %s.", "Now: %s (%s), mode: %s.")):format(
            className(class or ""), treeName(class, tree), modeText)
        if shared.notes.reset then text = text .. " " .. shared.notes.reset end
        status.label:SetText("|cffd9b873" .. text .. "|r")
        testRow.button:SetText(cdm.IsTesting() and L("Закончить тест", "Finish test")
            or L("Тест / двигать панели", "Test / move panels"))
        grid:Refresh()
    end)
    parent.refreshBlock()
    return grid:Height()
end

---------------------------------------------------------------------------------------------------
-- 2. Look and size
---------------------------------------------------------------------------------------------------
local function fillLook(grid)
    grid:Add({ "toggle", L("Группа включена", "Group enabled") }, g("enabled"), false, hasGroup)
    grid:Add({ "select", L("Порядок иконок", "Icon order"), values = {
        { "manual", L("Как в списке", "As listed") },
        { "role", L("По роли: важное вперёд", "By role: key ones first") } }, tooltip = hints.sort }, {
        get = function()
            local group = selectedGroup()
            if not group then return "manual" end
            return group.sort == "role" and "role" or "manual"
        end,
        set = function(value)
            local group = selectedGroup()
            if not group then return end
            group.sort = value
            changed()
        end,
    }, false, isIcons)
    grid:Add({ "toggle", L("Уводить КД в конец ряда", "Move cooldowns to tail") }, g("stackCooldowns"), false, isIcons)
    grid:Add({ "toggle", L("Клавиша на иконке", "Keybind on icon") }, g("showKeybind"), false, isIcons)
    grid:Add({ "range", L("Размер иконки", "Icon size"), min = 12, max = 96, step = 1 }, g("size"), false, isIcons)
    grid:Add({ "range", L("Ширина полосы", "Bar width"), min = 60, max = 500, step = 1 }, g("barWidth"), false, isBars)
    grid:Add({ "range", L("Высота полосы", "Bar height"), min = 8, max = 60, step = 1 }, g("barHeight"), false, isBars)
    grid:Add({ "range", L("Элементов в ряду", "Per row"), min = 1, max = 40, step = 1 }, g("perRow"), false, hasGroup)
    grid:Add({ "range", L("Отступ", "Spacing"), min = 0, max = 40, step = 1 }, g("spacing"), false, hasGroup)
    grid:Add({ "range", L("Размер цифр таймера", "Timer font size"), min = 7, max = 30, step = 1 }, g("timerSize"), false, hasGroup)
    grid:Add({ "toggle", L("Спираль перезарядки", "Cooldown spiral") }, g("showSwipe"), false, isIcons)
    grid:Add({ "toggle", L("Цифры таймера", "Timer numbers") }, g("showTimer"), false, isIcons)
    grid:Add({ "range", L("Прозрачность в бою", "Opacity in combat"), min = 0.1, max = 1, step = 0.05 }, g("alpha"), false, hasGroup)
    grid:Add({ "range", L("Прозрачность вне боя", "Opacity out of combat"), min = 0, max = 1, step = 0.05 },
        g("oocAlpha"), false, hasGroup)
end

---------------------------------------------------------------------------------------------------
-- 3. Combat cues
---------------------------------------------------------------------------------------------------
local function fillCombat(grid)
    grid:Text(L("Готово — яркая иконка. На КД — приглушена и просыпается за 3 с. Прок — золото, сейв — голубой, "
        .. "прерывание — фиолетовый, добивание — алый, истекает — красный.",
        "Ready — bright icon. On CD — dimmed and wakes up over 3 s. Proc — gold, defensive — blue, interrupt — "
        .. "violet, lethal — crimson, expiring — red."))
    grid:Add({ "range", L("Яркость на перезарядке", "Cooldown brightness"), min = 0.2, max = 1, step = 0.05 },
        g("cooldownDim"), false, isIcons)
    grid:Add({ "toggle", L("Импульс и вспышка при событии", "Pop and flash on ready/trigger") },
        g("popReady"), false, isIcons)
    grid:Add({ "toggle", L("Плавный переезд иконок", "Smooth icon sliding") }, g("animateMove"), false, isIcons)
    grid:Add({ "toggle", L("Анимация нажатия скилла", "Skill press animation") }, g("pressAnim"), false, isIcons)
    grid:Add({ "toggle", L("Полупрозрачная спираль ГКД", "Translucent GCD spiral") }, g("showGCD"), false, isIcons)
    grid:Add({ "toggle", L("Подсветка добивания цели", "Highlight lethal finisher") }, g("executeAlert"), false, hasGroup)
    grid:Add({ "toggle", L("Подсветка прерывания по касту цели", "Highlight interrupt on target cast") },
        g("interruptAlert"), false, hasGroup)
    grid:Add({ "toggle", L("Подсветка сейвов при низком HP", "Highlight defensives on low HP") },
        g("defensiveAlert"), false, hasGroup)
    grid:Add({ "range", L("Порог HP для сейвов", "Defensive HP threshold"), min = 10, max = 80, step = 5,
        suffix = "%" }, g("defensiveHp"), false, function()
            local group = selectedGroup()
            return group and group.defensiveAlert ~= false
        end)
    grid:Add({ "toggle", L("Цвет таймера по времени", "Timer colour by time left") }, g("timerColors"), false, isIcons)
    grid:Add({ "toggle", L("Оттенок «вне радиуса / нет ресурса»", "Out-of-range / no-resource tint") },
        g("rangeTint"), false, isIcons)
end

---------------------------------------------------------------------------------------------------
-- 4. Group list
---------------------------------------------------------------------------------------------------
local function buildGroups(parent, width, _, page)
    local cdm, su = CDM(), SU()
    if not (cdm and su and ui.Suite) then return su and su.Unavailable(parent, width) or 20 end
    local gap = 8
    local listWidth = math.min(width, 420)
    local buttonWidth = math.floor((listWidth - gap) / 2)
    local count = 0
    local function button(text, fn)
        local b = W.Button(parent, text, buttonWidth, fn, 24)
        b:SetPoint("TOPLEFT", (count % 2) * (buttonWidth + gap), -math.floor(count / 2) * 30)
        count = count + 1
        return b
    end
    button(L("+ Иконки", "+ Icons"), function() selectGroup(cdm.CreateGroup(nil, "icons"), nil) end)
    button(L("+ Полосы", "+ Bars"), function() selectGroup(cdm.CreateGroup(nil, "bars"), nil) end)
    local rename = button(L("Переименовать", "Rename"), function()
        local group = selectedGroup()
        if not group then return end
        su.Prompt(L("Новое имя группы:", "New group name:"), group.name, function(name)
            group.name = name
            changed()
        end)
    end)
    local delete = button(L("Удалить", "Delete"), function()
        local group = selectedGroup()
        if not group then return end
        su.Confirm((L("Удалить группу «%s»?", "Delete the group “%s”?")):format(group.name or "?"), function()
            cdm.DeleteGroup(group.id)
            selectGroup(nil, nil)
        end)
    end)
    delete.text:SetTextColor(W.rgba(S.danger))
    local reset = button(L("Сбросить всё", "Reset all"), function()
        su.Confirm(L("Заменить все группы стандартным набором вашего класса? Свои группы и изменения пропадут.",
            "Replace all groups with your class defaults? Your own groups and changes will be lost."), function()
            cdm.RestoreDefaults("all")
            selectGroup(nil, nil)
        end)
    end)
    reset.text:SetTextColor(W.rgba(S.danger))
    local y = -math.ceil(count / 2) * 30 - 4

    local list = su.List(parent, listWidth, 8, 24, function(_, group) selectGroup(group.id, nil) end)
    list:SetPoint("TOPLEFT", 0, y)
    for _, row in ipairs(list.rows) do
        local cb = CreateFrame("Button", nil, row)
        cb:SetWidth(18)
        cb:SetHeight(18)
        cb:SetPoint("LEFT", 4, 0)
        cb.box = cb:CreateTexture(nil, "ARTWORK")
        W.ApplyUV(cb.box, W.UV.checkBox)
        cb.box:SetAllPoints(cb)
        cb.box:SetVertexColor(0.92, 0.88, 0.82)
        cb.mark = cb:CreateTexture(nil, "OVERLAY")
        W.ApplyUV(cb.mark, W.UV.checkMark)
        cb.mark:SetSize(16, 16)
        cb.mark:SetPoint("CENTER", cb, "CENTER", 0, 0)
        cb:SetScript("OnClick", function(self)
            local group = self.group
            if not group then return end
            group.enabled = not group.enabled
            PlaySound(group.enabled and "igMainMenuOptionCheckBoxOn" or "igMainMenuOptionCheckBoxOff")
            changed()
            if ui.RefreshEditLayout then ui.RefreshEditLayout() end
        end)
        row.toggle = cb
        row.icon:ClearAllPoints()
        row.icon:SetPoint("LEFT", cb, "RIGHT", 4, 0)
    end
    y = y - (8 * 24 + 4) - 8
    local hint = W.Description(parent, L("Выберите группу в списке, чтобы настроить её вид, боевую индикацию или "
        .. "заклинания.", "Pick a group in the list to edit its look, combat cues or spells."), listWidth)
    hint:SetPoint("TOPLEFT", 0, y)
    y = y - math.ceil(hint:GetHeight() or 0) - 4

    local function render(row, group)
        if row.toggle then
            row.toggle.group = group
            W.SetVisible(row.toggle.mark, group.enabled)
        end
        row.text:SetText(group.name or "?")
        row.text:SetTextColor(W.rgba(group.enabled and S.text or S.muted))
        row.icon:SetTexture(group.kind == "bars" and "Interface\\Icons\\INV_Misc_PocketWatch_01"
            or "Interface\\Icons\\Spell_Nature_TimeStop")
        row.icon:SetDesaturated(not group.enabled)
        row.sub:SetText((group.enabled and "" or L("выкл, ", "off, ")) .. #(group.items or {}))
    end
    addBlock(parent, page, function()
        local groups, group = cdm.Groups(), selectedGroup()
        local index
        for i, entry in ipairs(groups) do if group and entry.id == group.id then index = i end end
        list:SetItems(groups, render)
        list:Select(index)
        for _, b in ipairs({ rename, delete }) do
            if group then b:Enable() else b:Disable() end
        end
    end)
    parent.refreshBlock()
    return -y
end

---------------------------------------------------------------------------------------------------
-- 5. Spells of the group + compact selected entry settings
---------------------------------------------------------------------------------------------------
local function buildSpells(parent, width, _, page)
    local cdm, su = CDM(), SU()
    if not (cdm and su and ui.Suite) then return su and su.Unavailable(parent, width) or 20 end
    local gap = 8
    local listWidth = math.min(width, 420)
    local addAccess = function() return shared.add end
    local form = su.Grid(parent, 0, 0, width, width >= 470 and 2 or 1)
    groupPicker(form)
    local addSpell = form:Add({ "text", L("ID, название, item:ID или slot:13", "ID, name, item:ID or slot:13"),
        spellDrop = { items = true }, tooltip = hints.spell }, su.Access(addAccess, "spell", nil, nil), false, hasGroup)
    local addKind = form:Add({ "select", L("Тип отслеживания", "Tracking type"), values = cdm.kinds },
        su.Access(addAccess, "kind", nil, function() refreshAll() end), false, hasGroup)
    local y = -form:Height()

    local function addBox()
        for _, child in ipairs({ addSpell:GetChildren() }) do
            if child.GetText and child.SetAutoFocus then return child end
        end
    end
    local function addText()
        local box = addBox()
        local text = box and box:GetText() or shared.add.spell
        return (text or ""):match("^%s*(.-)%s*$")
    end
    local function addCurrent()
        local text, group = addText(), selectedGroup()
        if not group then return end
        if shared.add.kind ~= "missing" and shared.add.kind ~= "totem" and (text == nil or text == "") then return end
        shared.item = cdm.AddItem(group.id, shared.add.kind, tonumber(text) or text)
        shared.add.spell = ""
        itemChanged()
    end
    local halfWidth = math.floor((listWidth - gap) / 2)
    local addButton = W.Button(parent, L("Добавить", "Add"), halfWidth, addCurrent, 24)
    addButton:SetPoint("TOPLEFT", 0, y)
    local book = W.Button(parent, L("Из книги заклинаний", "From spellbook"), halfWidth, function(self)
        W.OpenList(self, su.SpellbookItems(), nil, function(value)
            shared.add.spell = value
            addSpell:Refresh()
        end, 260)
    end, 24)
    book:SetPoint("TOPLEFT", halfWidth + gap, y)
    y = y - 30

    local preview = CreateFrame("Frame", nil, parent)
    preview:SetWidth(listWidth)
    preview:SetHeight(22)
    preview:SetPoint("TOPLEFT", 0, y)
    preview.icon = preview:CreateTexture(nil, "ARTWORK")
    preview.icon:SetWidth(20)
    preview.icon:SetHeight(20)
    preview.icon:SetPoint("LEFT", 0, 0)
    preview.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    preview.text = W.Text(preview, W.fonts.small)
    preview.text:SetPoint("LEFT", preview.icon, "RIGHT", 6, 0)
    preview.text:SetPoint("RIGHT", preview, "RIGHT", 0, 0)
    preview.text:SetJustifyH("LEFT")
    local function updatePreview()
        local first = ui.Suite.ParseSpellList(addText())[1]
        local name, icon, note
        if type(first) == "string" and first:match("^item:%d+$") then
            local itemName, _, _, _, _, _, _, _, _, itemIcon = GetItemInfo(tonumber(first:match("%d+")))
            name, icon = itemName, itemIcon
        elseif type(first) == "string" and first:match("^slot:%d+$") then
            local slot = tonumber(first:match("%d+"))
            name, icon = L("Слот ", "Slot ") .. slot, GetInventoryItemTexture and GetInventoryItemTexture("player", slot)
        elseif first then
            name, icon = ui.Suite.SpellInfo(first)
            if type(first) == "number" and not name then
                note = L("такого заклинания нет", "no such spell")
            elseif name then
                local category = cdm.CategoryOf({ spell = first })
                note = category and cdm.categoryNames[category] or nil
                if shared.add.kind == "cooldown" and not ui.Suite.IsKnown(first) then
                    note = (note and note .. ", " or "") .. L("не изучено — будет скрыто", "not learned — will hide")
                end
            end
        end
        preview.icon:SetTexture(first and (icon or "Interface\\Icons\\INV_Misc_QuestionMark") or nil)
        if not first then
            preview.text:SetText(L("Введите ID или название — здесь появится иконка.", "Type an id or a name — the icon shows here."))
        else
            preview.text:SetText((name or tostring(first)) .. (note and " |cff8f8f96(" .. note .. ")|r" or ""))
        end
    end
    local box = addBox()
    if box and box.HookScript then box:HookScript("OnTextChanged", updatePreview) end
    y = y - 28

    local itemList = su.List(parent, listWidth, 8, 24, function(index)
        shared.item = index
        refreshAll()
    end)
    itemList:SetPoint("TOPLEFT", 0, y)
    y = y - (8 * 24 + 4) - 8

    local thirdWidth = math.floor((listWidth - gap * 2) / 3)
    local function move(delta)
        local group = selectedGroup()
        if group and shared.item then shared.item = cdm.MoveItem(group.id, shared.item, delta) end
        refreshAll()
    end
    local up = W.Button(parent, L("Выше", "Up"), thirdWidth, function() move(-1) end, 24)
    up:SetPoint("TOPLEFT", 0, y)
    local down = W.Button(parent, L("Ниже", "Down"), thirdWidth, function() move(1) end, 24)
    down:SetPoint("TOPLEFT", thirdWidth + gap, y)
    local remove = W.Button(parent, L("Удалить", "Remove"), thirdWidth, function()
        local group = selectedGroup()
        if group and shared.item then
            cdm.RemoveItem(group.id, shared.item)
            shared.item = nil
        end
        itemChanged()
    end, 24)
    remove:SetPoint("TOPLEFT", (thirdWidth + gap) * 2, y)
    remove.text:SetTextColor(W.rgba(S.danger))
    y = y - 34

    local entryGrid = hinted(su.Grid(parent, 0, y, width, width >= 470 and 2 or 1))
    entryGrid:Header(L("Выбранное заклинание", "Selected spell"))
    entryGrid:Add({ "select", L("На ком отслеживать", "Track on"), values = {
        { "player", L("Игрок", "Player") }, { "target", L("Цель", "Target") },
        { "focus", L("Фокус", "Focus") } } }, it("unit"), false, itemKind("buff", "debuff"))
    entryGrid:Add({ "select", L("Свечение", "Glow"), values = glowWhenValues, tooltip = hints.glowWhen }, {
        get = function()
            local entry = selectedItem()
            if not entry then return "" end
            if entry.glowWhen and entry.glowWhen ~= "" then return entry.glowWhen end
            return entry.glowReady and "ready" or ""
        end,
        set = function(value)
            local entry = selectedItem()
            if not entry then return end
            entry.glowWhen = value or ""
            entry.glowReady = value == "ready"
            itemChanged()
        end,
    }, false, hasItem)
    local isCondAura = function()
        local entry = selectedItem()
        return entry and entry.glowWhen == "aura"
    end
    entryGrid:Add({ "text", L("Аура условия (ID или имя)", "Condition aura (ID or name)"), spellDrop = true },
        it("condAura"), false, isCondAura)
    entryGrid:Add({ "select", L("Где искать ауру", "Aura unit"), values = {
        { "player", L("Бафф на игроке", "Player buff") },
        { "target", L("Дебафф на цели", "Target debuff") } } }, it("condUnit"), false, isCondAura)
    entryGrid:Add({ "range", L("Стаков ауры (>= X, 0 = любая)", "Aura stacks (>= X, 0 = any)"), min = 0, max = 20, step = 1 },
        it("condStacks"), false, isCondAura)
    entryGrid:Add({ "toggle", L("Подсвечивать на добивание", "Highlight when lethal") },
        it("executeGlow"), false, itemKind("cooldown"))
    entryGrid:Add({ "range", L("Предупреждать за, с", "Warn before fade, s"), min = 0, max = 15, step = 0.5 },
        it("warn"), false, itemKind("debuff", "buff"))
    entryGrid:Add({ "toggle", L("Показывать при отсутствии на цели", "Show when missing on target") },
        it("showMissing"), false, itemKind("debuff"))
    entryGrid:Add({ "select", L("Спираль перезарядки", "Cooldown spiral"), values = inheritToggleValues },
        it("showSwipe"), false, function() return hasItem() and isIcons() end)
    entryGrid:Add({ "select", L("Цифры таймера", "Timer numbers"), values = inheritToggleValues },
        it("showTimer"), false, function() return hasItem() and isIcons() end)
    entryGrid:Add({ "toggle", L("Только в бою", "Only in combat") }, it("onlyCombat"), false, hasItem)
    y = y - entryGrid:Height()

    local function render(row, entry)
        local text, icon = describeItem(entry)
        row.icon:SetTexture(icon)
        row.text:SetText(text)
        local active = cdm.EntryActive(entry)
        row.text:SetTextColor(W.rgba(active and S.text or S.muted))
        row.icon:SetDesaturated(not active)
        row.icon:SetAlpha(active and 1 or 0.5)
        row.sub:SetText(cdm.kindNames[entry.kind] and cdm.kindNames[entry.kind]:match("^[^%s]+") or entry.kind)
    end
    addBlock(parent, page, function()
        local group = selectedGroup()
        local items = group and group.items or {}
        if shared.item and not items[shared.item] then shared.item = nil end
        itemList:SetItems(items, render)
        itemList:Select(shared.item)
        form:Refresh()
        entryGrid:Refresh()
        updatePreview()
        for _, b in ipairs({ addButton, book }) do
            if group then b:Enable() else b:Disable() end
        end
        for _, b in ipairs({ up, down, remove }) do
            if shared.item then b:Enable() else b:Disable() end
        end
        addKind:Refresh()
    end)
    parent.refreshBlock()
    return -y
end

---------------------------------------------------------------------------------------------------
-- Live preview on screen: the chosen group is drawn while the page is open.
---------------------------------------------------------------------------------------------------
local jumper = CreateFrame("Frame")
jumper:Hide()
jumper:SetScript("OnUpdate", function(self)
    self:Hide()
    local page = shared.page
    if page and page.SelectItemById and page:IsVisible() then page:SelectItemById("look") end
end)

local function buildPreview(page)
    local obj = { page = page }
    page:HookScript("OnShow", function() refreshAll() end)
    page:HookScript("OnHide", function() if CDM() then CDM().SetPreview(false) end end)
    if page:IsVisible() then refreshAll() end
    return obj
end

ui.RegisterCallback("CooldownManagerSelect", function(id)
    selectGroup(id, nil)
    jumper:Show()
end, "CooldownManagerOptions")
ui.RegisterCallback("SuiteProfileChanged", function()
    selectGroup(nil, nil)
    ui.Fire("OptionsRefresh", "cooldowns")
end, "CooldownManagerOptionsProfile")
ui.RegisterCallback("CooldownManagerTest", refreshAll, "CooldownManagerOptionsTest")
ui.RegisterCallback("CooldownManagerMode", refreshAll, "CooldownManagerOptionsMode")
ui.RegisterCallback("SuiteReady", function() ui.NormalizeModule("cooldowns") end, "CooldownManagerOptionsReady")

local G_MAIN, G_GROUPS = L("Основное", "General"), L("Настройка групп", "Group setup")

ui.RegisterOptions("cooldowns", {
    title = "Cooldown Manager",
    description = L("Перезарядки, баффы и полосы в стиле WoW Forever: сами подстраиваются под класс, ветку талантов "
        .. "и тип контента.", "Cooldowns, buffs and bars in the WoW Forever style that adapt to your class, talent "
        .. "tree and content by themselves."),
    icon = "Interface\\Icons\\Spell_Nature_TimeStop",
    group = "combat",
    order = 5,
    layout = "list",
    enable = "cdmEnabled",
    db = cdmData,
    apply = function() if CDM() then CDM().Rebuild() end end,
    preview = { build = buildPreview },
    sections = {
        { id = "overview", overview = true, title = L("Основное", "Overview"), group = G_MAIN,
            apply = settingsChanged, options = {
            { "toggle", "cdmEnabled", L("Включить Cooldown Manager", "Enable Cooldown Manager"), default = true,
                db = main, width = "full" },
            { "select", "mode", L("Режим показа", "Display mode"), default = "auto", values = function()
                local values = { { "auto", L("Авто (по типу зоны)", "Auto (by zone)") } }
                for _, entry in ipairs(CDM() and CDM().modes or {}) do values[#values + 1] = entry end
                return values
            end, tooltip = L("«Авто» сам подбирает режим под мир, подземелье, рейд или PvP.",
                "“Auto” picks the mode for world, dungeon, raid or PvP automatically.") },
            { "toggle", "modeButton", L("Кнопка режима на экране", "Mode button on screen"), default = true,
                tooltip = L("Маленькая кнопка над панелями: ЛКМ — следующий режим, ПКМ — авто.",
                    "A small button above the panels: left click — next mode, right click — auto.") },
            -- Sounds registered late by other addons must not be reset, so the stored value is never normalized.
            { "select", "soundReady", L("Звук отката", "Cooldown ready sound"), default = "",
                values = soundItems, noNormalize = true },
            { "toggle", "soundCombatOnly", L("Звук только в бою", "Sound in combat only"), default = false },
            { "button", L("Прослушать звук", "Play sound"), func = function()
                local db = cdmData()
                if ui.Suite then ui.Suite.PlayAlert(db and db.soundReady) end
            end },
            { "custom", build = buildOverview, refresh = refreshBlock },
        } },
        { id = "look", title = L("Вид и размер", "Look and size"), group = G_GROUPS,
            options = { { "custom", build = groupSection(fillLook), refresh = refreshBlock } } },
        { id = "combat", title = L("Боевая индикация", "Combat cues"), group = G_GROUPS,
            options = { { "custom", build = groupSection(fillCombat), refresh = refreshBlock } } },
        { id = "groups", title = L("Список групп", "Groups"), group = G_GROUPS,
            hint = L("Создать, переименовать, удалить или сбросить группу.", "Create, rename, delete or reset a group."),
            options = { { "custom", build = buildGroups, refresh = refreshBlock } } },
        { id = "spells", title = L("Заклинания", "Spells"), group = G_GROUPS,
            hint = L("Добавить, упорядочить и удалить заклинания.", "Add, order and remove spells."),
            options = { { "custom", build = buildSpells, refresh = refreshBlock } } },
    },
})
