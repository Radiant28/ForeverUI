-- Options page of the damage, healing and threat meters (CombatMeter.lua). List page (spec.layout = "list")
-- like the raid frames: the parts of the meter on the left, the settings of the chosen part on the right and,
-- beside the window, a three-row sample that follows every setting live (spec.preview). Values stay flat in
-- ForeverStockUIDB.
local _, ui = ...
local L, W, S = ui.L, ui.Widgets, ui.Style
local limits = ui.CombatMeterLimits
local function call(name)
    return function() if ui.CombatMeter then ui.CombatMeter[name]() end end
end

---------------------------------------------------------------------------------------------------
-- Preview panel beside the options window (the module draws the sample, the panel only frames it)
---------------------------------------------------------------------------------------------------
local SAMPLE_WIDTH, PANEL_PAD, PANEL_TOP = 260, 16, 56

local function buildPreviewPanel(page)
    local meter = ui.CombatMeter
    if not (meter and meter.BuildPreview) then return nil end
    local host = ForeverUIOptions or page
    local side = CreateFrame("Frame", nil, host)
    side:SetWidth(SAMPLE_WIDTH + PANEL_PAD * 2)
    side:SetPoint("TOPLEFT", host, "TOPRIGHT", 6, 0)
    side:SetFrameStrata(host:GetFrameStrata() or "DIALOG")
    side:SetClampedToScreen(true)
    side:EnableMouse(true)
    W.Skin(side, S.window, S.border)
    local title = W.Text(side, W.fonts.heading)
    title:SetPoint("TOPLEFT", PANEL_PAD, -14)
    title:SetText(L("Предпросмотр", "Preview"))
    local hint = W.Text(side, W.fonts.small)
    hint:SetPoint("TOPLEFT", PANEL_PAD, -34)
    hint:SetWidth(SAMPLE_WIDTH)
    hint:SetJustifyH("LEFT")
    hint:SetText(L("Окно урона: полосы, фон, текст и числа.", "A damage window: bars, background, text and numbers."))
    local holder = CreateFrame("Frame", nil, side)
    holder:SetPoint("TOPLEFT", PANEL_PAD, -PANEL_TOP)
    holder:SetSize(SAMPLE_WIDTH, 1)
    local _, sample = meter.BuildPreview(holder)

    local obj = { side = side }
    -- The sample changes height with the bar height, gap and font: the panel follows it.
    function obj.Refresh()
        local height = sample and sample:GetHeight() or 0
        side:SetHeight(PANEL_TOP + height + PANEL_PAD)
    end
    side:Hide()
    page:HookScript("OnShow", function()
        obj.Refresh()
        side:Show()
    end)
    page:HookScript("OnHide", function() side:Hide() end)
    if page:IsVisible() then side:Show() end
    obj.Refresh()
    return obj
end

local G_MAIN, G_LOOK = L("Основное", "General"), L("Вид", "Look")

ui.RegisterOptions("meter", {
    title = L("Урон и лечение", "Damage and healing"),
    description = L("Встроенные измерители урона, лечения и угрозы.", "Built-in damage, healing and threat meters."),
    icon = "Interface\\Icons\\Ability_DualWield",
    group = "combat", order = 30,
    layout = "list",
    enable = "meterEnabled",
    apply = call("Apply"),
    preview = { build = buildPreviewPanel, refresh = function(obj) obj.Refresh() end },
    sections = {
        { id = "overview", overview = true, title = L("Общий вид", "Overview"), group = G_MAIN,
            description = L("Слева — части измерителя. Точка у пункта — в нём что-то отличается от значений по "
                .. "умолчанию. Предпросмотр справа от окна повторяет настройки на лету; окна добавляются и удаляются "
                .. "в пункте «Окна», двигаются и склеиваются мышью или в режиме редактирования.", "On the left are the "
                .. "parts of the meter. A dot marks an item with something changed from the defaults. The preview beside "
                .. "the window follows the settings live; windows are added and deleted in the “Windows” item and moved "
                .. "and docked with the mouse or in Edit Mode."),
            options = {
            { "toggle", "meterEnabled", L("Показывать измерители", "Show meters"), default = true, width = "full" },
            { "range", "meterInterval", L("Частота обновления", "Update interval"), min = 0.1, max = 2, step = 0.05,
                default = 0.25, suffix = L(" с", " s"), apply = false,
                tooltip = L("Как часто перерисовываются числа в окнах. Меньше — плавнее, больше — дешевле.",
                    "How often the numbers in the windows are redrawn. Lower is smoother, higher is cheaper.") },
            { "select", "meterRateTime", L("Время для «в секунду»", "Time for per-second values"), default = "fight",
                values = {
                    { "fight", L("Длина боя (как Details)", "Fight length (like Details)") },
                    { "active", L("Активное время игрока (как Skada, Recount)", "Player's active time (like Skada, Recount)") } },
                tooltip = L("Длина боя: урон каждого делится на одно и то же время, и в окнах «в секунду» порядок тот же, "
                    .. "что по итогу. Активное время (как в Details): от первого удара или лечения игрока до конца боя, "
                    .. "пауза от 10 с (на полях боя и аренах от 3 с) считается за 1 с, не меньше 10 с (3 с); кто вступил "
                    .. "поздно или рано умер, может встать выше. Пока вы на поле боя или арене, все бои (и «Всё») "
                    .. "считаются по активному времени, как в Details.", "Fight length: everyone's damage is divided by the "
                    .. "same time, so per-second windows rank as the totals do. Active time (as in Details): from the "
                    .. "player's first hit or heal to the end of the fight, a pause of 10 s or more (3 s in battlegrounds "
                    .. "and arenas) counts as 1 s, at least 10 s (3 s); a late joiner or an early death may rank higher. While you are "
                    .. "in a battleground or an arena every fight (and overall) uses the active time, as in Details.") },
            { "range", "meterReportLines", L("Строк при выводе в чат", "Lines in chat reports"), min = 1, max = 25,
                step = 1, default = 5, apply = false,
                tooltip = L("Сколько игроков отправляет пункт «Отправить в чат» в меню шестерёнки окна.",
                    "How many players the “Report to chat” item of a window's gear menu sends.") },
        } },
        { id = "windows", title = L("Окна", "Windows"), group = G_MAIN,
            hint = L("Добавить или удалить окна урона, лечения и угрозы.", "Add or delete damage, healing and threat windows."),
            description = L("Добавляйте сколько угодно окон (до 10) или удалите все. Показатель окна (урон, лечение, "
                .. "угроза) выбирается стрелкой в его заголовке. Угроза считается по враждебной цели, а без неё — по "
                .. "фокусу.", "Add as many windows as you like (up to 10) or delete them all. Pick each window's metric "
                .. "(damage, healing, threat) with the arrow in its header. Threat follows your hostile target, or your "
                .. "focus without one."),
            options = {
            { "custom", build = function(parent, width)
                if not ui.CombatMeter or not ui.CombatMeter.BuildWindowList then return 0 end
                return ui.CombatMeter.BuildWindowList(parent, width)
            end },
        } },
        { id = "size", title = L("Размеры", "Dimensions"), group = G_LOOK,
            hint = L("Ширина окон, высота полос и число строк.", "Window width, bar height and number of rows."),
            description = L("Ширина и строки — для всех окон сразу; размер окна уголком меняется в самом окне.",
                "Width and rows apply to every window at once; the corner of a window resizes it on its own."),
            options = {
            { "range", "meterWidth", L("Ширина окон", "Window width"), min = limits.minWidth,
                max = limits.maxWidth, step = 5, default = 385, suffix = " px", apply = call("ResetWidth") },
            { "range", "meterRowHeight", L("Высота полосы", "Bar height"), min = 12, max = 40, step = 1, default = 20,
                suffix = " px" },
            { "range", "meterDamageRows", L("Строки окон урона и угрозы", "Damage and threat window rows"),
                min = limits.minRows, max = limits.maxRows, step = 1, default = 5, apply = call("ResetDamageRows") },
            { "range", "meterHealingRows", L("Строки окон лечения", "Healing window rows"), min = limits.minRows,
                max = limits.maxRows, step = 1, default = 7, apply = call("ResetHealingRows") },
            { "range", "meterRowGap", L("Промежуток между полосами", "Gap between bars"), min = 0, max = 8, step = 1,
                default = 1, suffix = " px" },
        } },
        { id = "appearance", title = L("Фон и полосы", "Background and bars"), group = G_LOOK, options = {
            { "range", "meterBackground", L("Непрозрачность фона", "Background opacity"), min = 0, max = 100, step = 5,
                default = 80, suffix = "%" },
            { "media", "meterBackgroundTexture", L("Текстура фона", "Background texture"), kind = "meterbackground",
                ignoreGlobal = true, default = 1 },
            { "media", "meterBarTexture", L("Текстура полосы", "Bar texture"), kind = "meterbar", ignoreGlobal = true,
                default = 1 },
            { "color", "meterRowColor", L("Фон полос (сплошной)", "Bar background (solid)"), alpha = true,
                default = { 0.06, 0.06, 0.07, 1 } },
        } },
        { id = "numbers", title = L("Текст и числа", "Text and numbers"), group = G_LOOK,
            description = L("Пример: 1 234 567 урона и 4 321,5 в секунду.", "Example: 1,234,567 damage and 4,321.5 per second."),
            options = {
            { "range", "meterTextSize", L("Размер шрифта", "Font size"), min = 10, max = 20, step = 1, default = 15 },
            { "select", "meterNumberFormat", L("Вид чисел", "Number style"), default = "full", values = {
                { "full", L("Полностью (1234567)", "Full (1234567)") },
                { "tens", L("Без единиц (1234570)", "No ones (1234570)") },
                { "hundreds", L("Без десятков (1234600)", "No tens (1234600)") },
                { "short", L("Сокращённо (1,2м / 4,3к)", "Short (1.2m / 4.3k)") } } },
            { "range", "meterDecimals", L("Цифр после запятой", "Decimal places"), min = 0, max = 2, step = 1, default = 1,
                tooltip = L("Для «в секунду» и сокращённых чисел.", "For per-second and short values.") },
            { "select", "meterSecondary", L("Второе число в скобках", "Second value in brackets"), default = "show",
                values = { { "show", L("Показывать", "Show") }, { "none", L("Скрыть", "Hide") } } },
            { "toggle", "meterTrimZeros", L("Убирать нули после запятой", "Drop trailing zeros"), default = true },
            { "toggle", "meterSeparator", L("Разделять разряды (1 234 567)", "Group digits (1 234 567)"), default = false },
        } },
    },
})
