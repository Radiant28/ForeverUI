-- Options page of the floating combat text (CombatText.lua). List page (spec.layout = "list")
-- like the raid frames: the parts of the text on the left, the settings of the chosen part on the right.
-- Values live in ui.Settings().combatText (spec.db); labels and ranges come from the module's own
-- switch and slider tables, so the page and the module never disagree.
local _, ui = ...
local L = ui.L
local ct = ui.CombatText
local defaults = ct.defaults
local damageAnimations = {}
for _, animation in ipairs(ct.damageAnimations) do
    damageAnimations[#damageAnimations + 1] = { animation[1], L(animation[2], animation[3]) }
end
local function apply() ui.CombatText.Apply() end
-- Everything else is read while the text animates; only these touch the stock font and CVars.
local live = { enabled = true, replace3DFont = true, hideBlizzDamage = true, hideBlizzHealing = true,
    showOutgoingDamage = true, showOutgoingHeal = true }

-- One option from the module tables: { key, russian, english [, min, max, step] }. `extra` adds schema
-- fields (tooltip, depends, suffix). Keys the module does not list are skipped.
local function row(list, kind, key, extra)
    for _, entry in ipairs(list) do
        if entry[1] == key then
            local opt = { kind, key, L(entry[2], entry[3]), default = defaults[key], apply = live[key] and apply or nil }
            if kind == "range" then opt.min, opt.max, opt.step = entry[4], entry[5], entry[6] end
            for field, value in pairs(extra or {}) do opt[field] = value end
            return opt
        end
    end
end
local function switch(key, extra) return row(ct.switches, "toggle", key, extra) end
local function slider(key, extra) return row(ct.sliders, "range", key, extra) end

-- Builds an options list and drops the nil rows of keys the module does not know.
local function options(...)
    local list = {}
    for i = 1, select("#", ...) do
        local opt = select(i, ...)
        if opt then list[#list + 1] = opt end
    end
    return list
end

local schools = {
    { 1, L("Физический", "Physical") }, { 2, L("Свет", "Holy") }, { 4, L("Огонь", "Fire") },
    { 8, L("Природа", "Nature") }, { 16, L("Лёд", "Frost") }, { 32, L("Тьма", "Shadow") }, { 64, L("Тайная магия", "Arcane") },
}
local schoolOptions = {}
for _, school in ipairs(schools) do
    schoolOptions[#schoolOptions + 1] = { "color", "colorSchool" .. school[1], school[2], default = ct.schools[school[1]],
        depends = "colorBySchool" }
end

local G_MAIN, G_TEXT, G_COLOUR = L("Основное", "General"), L("Текст и движение", "Text and motion"), L("Цвета", "Colours")

ui.RegisterOptions("combattext", {
    title = L("Текст боя", "Combat text"),
    description = L("Всплывающие цифры урона и лечения. Предпросмотр — /fuict test.",
        "Floating damage and healing numbers. Preview with /fuict test."),
    icon = "Interface\\Icons\\Spell_Fire_FlameBolt",
    group = "combat", order = 20,
    layout = "list",
    db = function() return ui.Settings().combatText end,
    enable = "enabled",
    unavailable = function()
        if IsAddOnLoaded("NiceDamage") then
            return L("Модуль отключён: загружен аддон NiceDamage.", "The module is off because NiceDamage is loaded.")
        end
        if not ui.CombatText.active then return L("Модуль ещё не загружен.", "The module is not loaded yet.") end
    end,
    sections = {
        { id = "overview", overview = true, title = L("Общий вид", "Overview"), group = G_MAIN,
            description = L("Слева — части текста боя. Точка у пункта — в нём что-то отличается от значений по умолчанию. "
                .. "«Показать пример» выпускает пробные цифры над целью; зоны текста без юнита двигаются в режиме "
                .. "редактирования.", "On the left are the parts of the combat text. A dot marks an item with something "
                .. "changed from the defaults. “Preview” throws sample numbers over the target; the zones of text "
                .. "without a unit move in Edit Mode."),
            options = options(
                switch("enabled", { width = "full" }),
                { "button", L("Показать пример", "Preview combat text"), func = function() ui.CombatText.Test() end },
                { "button", L("Переместить зоны текста", "Move text zones"), func = function()
                    if ui.EditMode then ui.EditMode.Open() end
                end }
            ) },
        { id = "shown", title = L("Что показывать", "What to show"), group = G_MAIN,
            hint = L("Урон, лечение, мана и промахи.", "Damage, healing, mana and misses."),
            options = options(
                switch("showOutgoingDamage"), switch("showOutgoingHeal"), switch("showPetDamage"),
                switch("showIncomingDamage"), switch("showIncomingHeal"), switch("showMana"), switch("showMisses")
            ) },
        { id = "stock", title = L("Штатный текст боя", "Stock combat text"), group = G_MAIN,
            description = L("Цифры, которые рисует сам клиент над головами.", "The numbers the client itself draws over heads."),
            options = options(switch("replace3DFont"), switch("hideBlizzDamage"), switch("hideBlizzHealing")) },
        { id = "font", title = L("Шрифт", "Font"), group = G_TEXT, options = options(
            { "media", "fontName", L("Шрифт текста боя", "Combat text font"), kind = "font", ignoreGlobal = true,
                default = defaults.fontName, apply = apply },
            { "select", "fontOutline", L("Обводка", "Outline"), values = ui.OutlineValues, default = defaults.fontOutline,
                apply = apply },
            slider("fontSize"), slider("critScale"),
            switch("fontShadow"), switch("shortNumbers")
        ) },
        { id = "icons", title = L("Иконки", "Icons"), group = G_TEXT, options = options(
            switch("showIcons"),
            switch("showSwingIcon", { depends = "showIcons" }),
            { "select", "iconPosition", L("Положение иконки", "Icon side"), default = defaults.iconPosition,
                values = { { "LEFT", L("Слева", "Left") }, { "RIGHT", L("Справа", "Right") } }, depends = "showIcons" },
            slider("iconSize", { depends = "showIcons" })
        ) },
        { id = "animation", title = L("Анимация", "Animation"), group = G_TEXT, options = options(
            { "select", "damageAnimation", L("Анимация исходящего урона", "Outgoing damage animation"),
                default = defaults.damageAnimation, values = damageAnimations },
            slider("duration"),
            { "button", L("Показать пример", "Preview combat text"), func = ct.Test }
        ), hint = L("Исходящий урон всплывает сразу. Криты стартуют выше обычных попаданий и тиков.",
            "Outgoing damage appears immediately. Criticals start above ordinary hits and ticks.") },
        { id = "position", title = L("Положение", "Position"), group = G_TEXT,
            description = L("Текст всплывает над неймплейтом цели или её плашкой Nameplate Edge. Без подходящей плашки используется зона на экране.",
                "Text rises over the unit's nameplate or its Nameplate Edge frame. If neither is available it uses the screen zone."),
            options = options(
                switch("anchorToNameplates"),
                slider("nameplateOffsetY", { depends = "anchorToNameplates" }),
                switch("onlyOnUnits", { tooltip = L("Текст без юнита (в верхней части экрана) не показывается. "
                    .. "Входящие цифры не затрагиваются.", "Text without a unit (the upper screen area) is not shown. "
                    .. "Incoming numbers are unaffected.") }),
                slider("fallbackOffsetX"), slider("fallbackOffsetY")
            ) },
        { id = "colours", title = L("Цвета урона и лечения", "Damage and healing colours"), group = G_COLOUR, options = {
            { "color", "colorNormal", L("Обычный урон", "Normal damage"), default = defaults.colorNormal },
            { "color", "colorCrit", L("Критический урон", "Critical damage"), default = defaults.colorCrit },
            { "color", "colorHeal", L("Лечение", "Healing"), default = defaults.colorHeal },
            { "color", "colorHealCrit", L("Критическое лечение", "Critical healing"), default = defaults.colorHealCrit },
            { "color", "colorMana", L("Мана", "Mana"), default = defaults.colorMana },
            { "color", "colorPet", L("Урон питомца", "Pet damage"), default = defaults.colorPet, depends = "!colorBySchool" },
        } },
        { id = "schools", title = L("Школы магии", "Spell schools"), group = G_COLOUR,
            hint = L("Свой цвет у каждой школы, если включено «Цвет по школе магии».",
                "A colour per school while “Colour by spell school” is on."),
            options = options(switch("colorBySchool", { width = "full" }), unpack(schoolOptions)) },
    },
})
