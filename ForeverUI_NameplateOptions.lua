local addonName, ui = ...
local wfn, API = ui.wfn, WoWForeverNameplates
local ru = ui.russian
local function L(russian, english) return ru and russian or english end

local numbers = {
    {"widthEnemy", "Ширина врага", "Enemy width", 50, 250, 1, 120},
    {"widthFriend", "Ширина союзника", "Friendly width", 50, 250, 1, 120},
    {"heightEnemy", "Высота врага", "Enemy height", 8, 35, 1, 14},
    {"heightFriend", "Высота союзника", "Friendly height", 8, 35, 1, 14},
    {"outerLine", "Чёрный кант", "Black outer line", 0, 4, 0.25, 0.25},
    {"frameThickness", "Толщина рамки", "Frame thickness", 0, 5, 0.25, 1},
    {"targetGlowStrength", "Яркость ореола цели", "Target halo strength", 0, 1, 0.05, 0.85},
    {"sideGlowStrength", "Яркость ореола союзника", "Friendly halo strength", 0, 1, 0.05, 0.55},
    {"glowSize", "Размер ореола", "Halo size", 0.5, 3, 0.1, 1},
    {"castWidthEnemy", "Ширина каста врага (0 = авто)", "Enemy cast width (0 = auto)", 0, 250, 1, 120},
    {"castWidthFriend", "Ширина каста союзника (0 = авто)", "Friendly cast width (0 = auto)", 0, 250, 1, 120},
    {"castHeightEnemy", "Высота каста врага", "Enemy cast height", 7, 35, 1, 15},
    {"castHeightFriend", "Высота каста союзника", "Friendly cast height", 7, 35, 1, 15},
    {"castX", "Смещение каста X", "Cast offset X", -80, 80, 1, 15},
    {"castY", "Смещение каста Y", "Cast offset Y", 0, 80, 1, 4},
    {"castIconSize", "Размер иконки заклинания", "Cast icon size", 8, 36, 1, 15},
    {"castTextSize", "Размер текста заклинания", "Cast text size", 6, 24, 1, 8},
    {"nameSizeEnemy", "Размер имени врага", "Enemy name size", 8, 26, 1, 12},
    {"nameSizeFriend", "Размер имени союзника", "Friendly name size", 8, 26, 1, 12},
    {"nameLift", "Подъём имени над краем полосы", "Name lift above the bar edge", 0, 24, 1, 0},
    {"nameX", "Смещение имени X", "Name offset X", -80, 80, 1, 0},
    {"nameMaxLetters", "Букв в имени (0 = все)", "Name letters (0 = all)", 0, 40, 1, 16},
}
local auraNumbers = {
    {"auraCount", "Количество аур", "Number of auras", 1, 12, 1, 8},
    {"auraSize", "Размер значка ауры", "Aura icon size", 10, 32, 1, 16},
    {"auraGap", "Промежуток между значками", "Aura icon spacing", 0, 8, 1, 2},
    {"auraOffsetX", "Смещение ряда X (вправо)", "Aura row offset X (right)", -60, 60, 1, 0},
    {"auraOffsetY", "Смещение ряда Y (вверх)", "Aura row offset Y (up)", -60, 60, 1, 4},
}
local auraModes = {
    {"static", "Без анимации", "No animation"},
    {"forever", "Заливка с яркой линией (Forever)", "Radial fill with a bright edge (Forever)"},
    {"foreverPulse", "Заливка с линией и пульс", "Radial fill, edge and pulse"},
    {"sweep", "Круговая заливка (штатная)", "Cooldown sweep"},
    {"pulse", "Пульс перед спадом", "Expiry pulse"},
    {"both", "Заливка и пульс", "Sweep and pulse"},
}
local choices = {
    {"glowBlend", "Смешивание ореола", "Halo blending", {"light", "colour"}, {"свет", "цвет"}},
    {"castTextPlace", "Текст заклинания", "Cast text position", {"inside", "below"}, {"внутри", "снизу"}},
    {"castTextAlign", "Выравнивание заклинания", "Cast text alignment", {"left", "center", "right"}, {"слева", "центр", "справа"}},
    {"nameColour", "Цвет имени", "Name colour", {"white", "class"}, {"свой цвет", "класс"}},
    {"nameOutline", "Обводка имени", "Name outline", {"soft", "softer", "thin", "thick"}, {"тень", "мягкая тень", "тонкая", "толстая"}},
    {"namePlace", "Положение имени", "Name position", {"above", "undercast"}, {"над полосой", "под кастом"}},
    {"nameAlign", "Выравнивание имени", "Name alignment", {"center", "left", "right"}, {"центр", "слева", "справа"}},
}
local checks = {
    {"targetGlow", "Золотой ореол цели", "Gold target halo", true},
    {"sideGlow", "Ореол дружественных игроков", "Friendly player halo", false},
    {"threatColour", "Цвет полосы при угрозе", "Bar colour on threat", true},
    {"level", "Бокс уровня", "Level box", true},
    {"cast", "Кастбар Forever", "Forever cast bar", true},
    {"castIcon", "Иконка заклинания", "Cast icon", true},
    {"castColour", "Цвет по доступности прерывания", "Colour casts by interrupt readiness", true},
    {"previewCast", "Пример каста в предпросмотре", "Example cast in preview", true},
}
local colours = {
    {"sideGlowFriend", "Ореол союзника", "Friendly halo colour"},
    {"castColourOpen", "Прерывание готово", "Interrupt ready"},
    {"castColourBusy", "Прерывание недоступно", "Interrupt unavailable"},
    {"castColourShut", "Каст непрерываемый", "Uninterruptible cast"},
    {"nameTextColour", "Цвет шрифта имени", "Name text colour"},
}

local media = LibStub and LibStub("LibSharedMedia-3.0", true)
function wfn.Font(key)
    local fonts = media and media:HashTable("font")
    return fonts and fonts[key] or [[Fonts\FRIZQT__.TTF]]
end

local function NormalizeNumbers(db, rows)
    for _, row in ipairs(rows) do
        local key, low, high, fallback = row[1], row[4], row[5], row[7]
        local v = db[key]
        db[key] = type(v) == "number" and v == v and math.max(low, math.min(high, v)) or fallback
    end
end

function wfn.NormalizeStyle()
    local db = wfn.db
    NormalizeNumbers(db, numbers)
    NormalizeNumbers(db, auraNumbers)
    local animation = "forever"
    for _, mode in ipairs(auraModes) do if db.auraTimerAnimation == mode[1] then animation = mode[1]; break end end
    db.auraTimerAnimation = animation
    for _, row in ipairs(choices) do
        local valid
        for _, item in ipairs(row[4]) do if db[row[1]] == item then valid = true; break end end
        if not valid then db[row[1]] = row[4][1] end
    end
end

-- The ForeverUI widget factory styles these controls in game; the test harness has no factory.
local function Button(parent, label, x, y, width, click)
    local button
    if ui.Widgets then
        button = ui.Widgets.Button(parent, label, width, nil, 22)
    else
        button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
        button:SetSize(width, 22)
        button:SetText(label)
    end
    button:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    button:SetScript("OnClick", click)
    return button
end

local function Label(parent, label, x, y)
    local text
    if ui.Widgets then
        text = ui.Widgets.Text(parent, ui.Widgets.fonts.label)
    else
        text = parent:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    end
    text:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    text:SetText(label)
    return text
end

local function Cycle(items, current)
    for i, item in ipairs(items) do if item == current then return items[i % #items + 1] end end
    return items[1]
end

local function Fold(value)
    -- Lower only ASCII bytes before folding Cyrillic, regardless of the client's C locale.
    local ascii = value:gsub("[A-Z]", string.lower)
    return ascii:gsub("\208([\129\144-\175])", function(byte)
        local n = byte:byte()
        if n == 129 then return "\209\145" end
        if n >= 160 then return "\209" .. string.char(n - 32) end
        return "\208" .. string.char(n + 32)
    end)
end

local function BuildMedia(parent, y, defaults)
    local db = wfn.db
    local browser = CreateFrame("Frame", nil, parent)
    browser:SetSize(386, 300)
    browser:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
    Label(browser, L("Шрифты и текстуры", "Fonts and textures"), 16, -4)
    local tabs = {
        {"nameFont", "font", L("Шрифт имени", "Name font")},
        {"castFont", "font", L("Шрифт каста", "Cast font")},
        {"barTexture", "statusbar", L("Текстура здоровья", "Health texture")},
        {"castTexture", "statusbar", L("Текстура каста", "Cast texture")},
    }
    local selected, page, switching = 1, 1, false
    local entries, matches, rows, buttons = {}, {}, {}, {}
    local pageSize = 6
    Label(browser, L("Поиск", "Search"), 16, -82)
    local search = CreateFrame("EditBox", "WoWForeverNameplatesMediaSearch", browser, "InputBoxTemplate")
    search:SetSize(288, 22)
    search:SetPoint("TOPLEFT", browser, "TOPLEFT", 79, -78)
    search:SetAutoFocus(false)
    search:SetMaxLetters(80)
    search:SetScript("OnEscapePressed", search.ClearFocus)
    search:SetScript("OnEnterPressed", search.ClearFocus)

    local function Draw()
        local tab = tabs[selected]
        for i, row in ipairs(rows) do
            local entry = matches[(page - 1) * pageSize + i]
            row.entry = entry
            if entry then
                local active = db[tab[1]] == entry.value
                row.background:SetTexture(active and 0.17 or 0.07, active and 0.29 or 0.09, active and 0.40 or 0.12, 1)
                row.label:SetText(entry.label)
                row.label:SetTextColor(active and 1 or 0.85, active and 0.87 or 0.85, active and 0.53 or 0.85)
                if tab[2] == "font" then
                    row.sample:SetFont(wfn.Font(""), 13)
                    row.sample:SetFont(entry.path, 13)
                else
                    row.swatch:SetTexture(entry.path)
                end
                wfn.Visible(row.sample, tab[2] == "font")
                wfn.Visible(row.swatch, tab[2] == "statusbar")
            end
            wfn.Visible(row, entry ~= nil)
        end
    end

    for i = 1, pageSize do
        local row = CreateFrame("Button", nil, browser)
        row:SetSize(357, 24)
        row:SetPoint("TOPLEFT", browser, "TOPLEFT", 16, -108 - (i - 1) * 26)
        row.background = row:CreateTexture(nil, "BACKGROUND")
        row.background:SetAllPoints(row)
        local highlight = row:CreateTexture(nil, "HIGHLIGHT")
        highlight:SetAllPoints(row)
        highlight:SetTexture(0.42, 0.64, 0.9, 0.22)
        row.label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        row.label:SetPoint("LEFT", row, "LEFT", 8, 0)
        row.label:SetWidth(208)
        row.label:SetJustifyH("LEFT")
        row.label:SetWordWrap(false)
        row.sample = row:CreateFontString(nil, "ARTWORK")
        row.sample:SetPoint("RIGHT", row, "RIGHT", -8, 0)
        row.sample:SetFont(wfn.Font(""), 13)
        row.sample:SetText(L("Аа Бб 123", "Aa Bb 123"))
        row.swatch = row:CreateTexture(nil, "ARTWORK")
        row.swatch:SetSize(124, 13)
        row.swatch:SetPoint("RIGHT", row, "RIGHT", -8, 0)
        row:SetScript("OnClick", function(self)
            if not self.entry then return end
            db[tabs[selected][1]] = self.entry.value
            Draw()
            wfn.Changed()
        end)
        rows[i] = row
    end

    local indicator = Label(browser, "", 66, -271)
    local empty = Label(browser, L("Ничего не найдено", "No matches"), 22, -115)
    local previous, nextPage
    local function Refresh()
        local pages = math.max(1, math.ceil(#matches / pageSize))
        page = math.max(1, math.min(page, pages))
        indicator:SetText(page .. " / " .. pages)
        if page == 1 then previous:Disable() else previous:Enable() end
        if page == pages then nextPage:Disable() else nextPage:Enable() end
        wfn.Visible(empty, #matches == 0)
        Draw()
    end
    previous = Button(browser, "<", 16, -267, 38, function() page = page - 1; Refresh() end)
    nextPage = Button(browser, ">", 119, -267, 38, function() page = page + 1; Refresh() end)

    local function Filter(revealSelection)
        local needle = Fold(search:GetText() or "")
        for i = #matches, 1, -1 do matches[i] = nil end
        for _, entry in ipairs(entries) do
            if entry.search:find(needle, 1, true) then matches[#matches + 1] = entry end
        end
        page = 1
        if revealSelection then
            for i, entry in ipairs(matches) do
                if entry.value == db[tabs[selected][1]] then page = math.ceil(i / pageSize); break end
            end
        end
        Refresh()
    end

    local function List()
        local key, kind = tabs[selected][1], tabs[selected][2]
        entries = {}
        local seen = {}
        local function Add(label, value, path)
            if not path or path == "" or seen[value] then return end
            seen[value] = true
            entries[#entries + 1] = { label = label, value = value, path = path, search = Fold(label) }
        end
        if kind == "font" then
            Add("Friz Quadrata", "", wfn.Font(""))
        else
            Add("WoW: Forever", defaults[key], defaults[key])
            local classic = [[Interface\TargetingFrame\UI-StatusBar]]
            local flat = [[Interface\Buttons\WHITE8X8]]
            Add(L("Классическая", "Classic"), classic, classic)
            Add(L("Сплошная", "Flat"), flat, flat)
        end
        local paths = media and media:HashTable(kind)
        for _, name in ipairs(paths and media:List(kind) or {}) do
            local path = paths[name]
            Add(name, kind == "font" and name or path, path)
        end
        local value = db[key]
        if kind == "statusbar" then
            Add(value:match("[^\\/]+$") or value, value, value)
        elseif value ~= "" and not seen[value] then
            Add(value, value, wfn.Font(value))
        end
        for i, button in ipairs(buttons) do
            button:SetText((selected == i and "[x] " or "") .. tabs[i][3])
        end
        Filter(true)
    end
    for i, tab in ipairs(tabs) do
        local index = i
        buttons[i] = Button(browser, tab[3], 16 + (i - 1) % 2 * 182, -23 - math.floor((i - 1) / 2) * 25, 175, function()
            selected = index
            switching = true
            search:SetText("")
            switching = false
            List()
        end)
    end
    search:SetScript("OnTextChanged", function() if not switching then Filter() end end)
    if media and media.RegisterCallback then
        media.RegisterCallback(browser, "LibSharedMedia_Registered", function(_, kind)
            if kind == tabs[selected][2] then List() end
        end)
    end
    List()
    return y - 300
end

local general = {
    {"hideTotems", "Скрывать тотемы", "Hide totems"},
    {"hideMinions", "Скрывать питомцев и прислужников", "Hide pets and minions"},
    {"hideFriendlyInDungeons", "Скрывать дружественных NPC в подземельях и рейдах", "Hide friendly NPCs in dungeons and raids"},
    {"hideFullHealthOutOfCombat", "Скрывать мобов с полным здоровьем вне боя", "Hide full-health mobs out of combat"},
    {"headlineOutOfCombat", "Только имя для обычных мобов вне боя", "Name only for normal mobs out of combat"},
    {"combatOnlyEngaged", "В бою скрывать далёких мобов, не участвующих в бою", "In combat hide distant mobs nobody fights"},
    {"crowdSaver", "Экономный режим при скоплении", "Saver mode when crowded"},
    {"fadeDistance", "Затухание по дистанции", "Fade by distance"},
    {"showEliteDragon", "Показывать элитного дракона", "Show elite dragon"},
}

local function Build(panel, applyCVars, defaults)
    local scroll = CreateFrame("ScrollFrame", "WoWForeverNameplatesOptionsScroll", panel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -40)
    scroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -30, 8)
    scroll:EnableMouseWheel(true)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetWidth(386)
    local db = wfn.db
    local y = BuildMedia(content, -4, defaults)
    Label(content, L("Видимость и расположение", "Visibility and positioning"), 16, y)
    ui.Slider(content, "plateOffsetX", L("Смещение неймплейта X (вправо)", "Nameplate offset X (right)"), y - 36,
        {-60, 60, 1, defaults.plateOffsetX}, wfn.Changed, nil, db)
    ui.Slider(content, "plateOffsetY", L("Смещение неймплейта Y (вверх)", "Nameplate offset Y (up)"), y - 81,
        {-60, 60, 1, defaults.plateOffsetY}, wfn.Changed, nil, db)
    y = y - 119
    for _, row in ipairs(general) do
        ui.Checkbox(content, row[1], L(row[2], row[3]), y, defaults[row[1]], wfn.Changed, db)
        y = y - 24
        if row[1] == "combatOnlyEngaged" then
            ui.Slider(content, "combatNearDepth", L("Радиус видимости мобов в бою", "Mob radius in combat"), y - 18,
                {5, 200, 1, defaults.combatNearDepth}, wfn.Changed, nil, db)
            y = y - 45
        end
    end
    ui.Checkbox(content, "stacking", L("Нативное размещение в стек", "Native stacking"), y, defaults.stacking, applyCVars, db)
    local unavailable = L(" (недоступно в клиенте)", " (unavailable on this client)")
    local canSpace = GetCVar("nameplateOverlapV") ~= nil
    local spacing = ui.Slider(content, "verticalSpacing", L("Вертикальный интервал", "Vertical spacing") .. (canSpace and "" or unavailable), y - 42, {0.5, 2, 0.05, 0.9}, applyCVars, nil, db)
    if not canSpace then spacing:Disable() end
    local canRange = GetCVar("nameplateMaxDistance") ~= nil or GetCVar("nameplateDistance") ~= nil
    local range = ui.Slider(content, "maxDistance", L("Радиус неймплейтов", "Nameplate range") .. (canRange and "" or unavailable), y - 87, {30, 41, 1, 41}, applyCVars, L(" ярд.", " yd"), db)
    if not canRange then range:Disable() end
    y = y - 138
    Label(content, L("Ауры на неймплейте", "Nameplate auras"), 16, y)
    y = y - 36
    for _, row in ipairs(auraNumbers) do
        ui.Slider(content, row[1], L(row[2], row[3]), y, {row[4], row[5], row[6], row[7]}, wfn.Changed, nil, db)
        y = y - 44
    end
    Label(content, L("Анимация таймера", "Timer animation"), 16, y + 8)
    local auraButtons = {}
    for i, mode in ipairs(auraModes) do
        local key = mode[1]
        auraButtons[i] = Button(content, "", 16 + (i - 1) % 2 * 182, y - 12 - math.floor((i - 1) / 2) * 26, 175, function()
            db.auraTimerAnimation = key
            wfn.Changed()
        end)
    end
    y = y - 68
    Label(content, L("Боксы", "Boxes"), 16, y)
    y = y - 21
    Button(content, L("Предпросмотр", "Toggle preview"), 16, y, 170, function() wfn.Preview("all") end)
    Button(content, L("Сбросить позиции боксов", "Reset box offsets"), 198, y, 175, function() API:ResetBoxOffsets() end)
    y = y - 32

    local selected
    local boxLabel = Label(content, "", 16, y - 30)
    local boxButton = Button(content, "", 16, y, 226, function()
        selected = Cycle(wfn.order, selected)
        wfn.refreshOptions()
    end)
    local enabledButton = Button(content, "", 249, y, 124, function()
        if selected then API:SetBoxEnabled(selected, not API:IsBoxEnabled(selected)) end
    end)
    y = y - 53
    local placeButtons = {}
    for i, place in ipairs(wfn.places) do
        local key = place.key
        placeButtons[i] = Button(content, "", 16 + ((i - 1) % 2) * 182, y - math.floor((i - 1) / 2) * 26, 175, function()
            if selected then
                local _, on = API:BoxPlaces(selected)
                if on and on[key] ~= nil then API:SetBoxPlace(selected, key, not on[key]) end
            end
        end)
    end
    y = y - 62
    Label(content, L("Оформление", "Appearance"), 16, y)
    y = y - 22
    local choiceButtons = {}
    for i, row in ipairs(choices) do
        local option = row
        choiceButtons[i] = Button(content, "", 16, y, 357, function()
            db[option[1]] = Cycle(option[4], db[option[1]]); wfn.Changed()
        end)
        y = y - 26
    end
    for _, row in ipairs(colours) do
        local key = row[1]
        Button(content, L(row[2], row[3]), 16, y, 357, function()
            local color = db[key]
            local r, g, b = unpack(color)
            ColorPickerFrame.hasOpacity = false
            ColorPickerFrame.func = function() color[1], color[2], color[3] = ColorPickerFrame:GetColorRGB(); wfn.Changed() end
            ColorPickerFrame.cancelFunc = function() color[1], color[2], color[3] = r, g, b; wfn.Changed() end
            ColorPickerFrame:SetColorRGB(r, g, b)
            ColorPickerFrame:Show()
        end)
        y = y - 26
    end
    for _, row in ipairs(checks) do
        ui.Checkbox(content, row[1], L(row[2], row[3]), y, row[4], wfn.Changed, db)
        y = y - 25
    end
    y = y - 16
    for _, row in ipairs(numbers) do
        ui.Slider(content, row[1], L(row[2], row[3]), y, {row[4], row[5], row[6], row[7]}, wfn.Changed, nil, db)
        y = y - 45
    end
    content:SetHeight(-y + 10)
    scroll:SetScrollChild(content)

    function wfn.refreshOptions()
        for i, mode in ipairs(auraModes) do
            auraButtons[i]:SetText((db.auraTimerAnimation == mode[1] and "[x] " or "") .. L(mode[2], mode[3]))
        end
        if not wfn.specs[selected] then selected = wfn.order[1] end
        local spec = selected and wfn.specs[selected]
        boxButton:SetText(spec and spec.label or L("Нет боксов", "No boxes"))
        local x, y = API:BoxOffset(selected)
        boxLabel:SetText(spec and (spec.owner .. " / " .. spec.side .. " — " .. x .. ", " .. y) or "")
        enabledButton:SetText(API:IsBoxEnabled(selected) and L("Включён", "Enabled") or L("Выключен", "Disabled"))
        local _, on = API:BoxPlaces(selected)
        for i, place in ipairs(wfn.places) do
            local active = on and on[place.key]
            wfn.Visible(placeButtons[i], active ~= nil)
            placeButtons[i]:SetText((active and "[x] " or "[ ] ") .. place.label)
        end
        for i, row in ipairs(choices) do
            local value = db[row[1]]
            if ru then for j, option in ipairs(row[4]) do if option == value then value = row[5][j]; break end end end
            choiceButtons[i]:SetText(L(row[2], row[3]) .. ": " .. value)
        end
    end
    wfn.refreshOptions()
end

---------------------------------------------------------------------------------------------------
-- Schema for the ForeverUI options window. List page (spec.layout = "list") like the raid frames: the
-- parts of a plate on the left, the settings of the chosen part on the right. Every row comes from the
-- same tables as the legacy page (numbers, auraNumbers, choices, checks, colours, general), so keys,
-- ranges and defaults stay shared; only the grouping lives here.
---------------------------------------------------------------------------------------------------
local function Row(list, key)
    for _, row in ipairs(list) do if row[1] == key then return row end end
    error("nameplate option row missing: " .. key)
end

-- Adds schema fields (tooltip, depends, apply, width) to a generated option.
local function With(opt, extra)
    for field, value in pairs(extra or {}) do opt[field] = value end
    return opt
end

local function Range(key, extra)
    local row = Row(numbers, key)
    return With({ "range", key, L(row[2], row[3]), min = row[4], max = row[5], step = row[6], default = row[7] }, extra)
end

local function AuraRange(key, extra)
    local row = Row(auraNumbers, key)
    return With({ "range", key, L(row[2], row[3]), min = row[4], max = row[5], step = row[6], default = row[7] }, extra)
end

local function Choice(key, extra)
    local row = Row(choices, key)
    local values = {}
    for i, value in ipairs(row[4]) do values[i] = { value, ru and row[5][i] or value } end
    return With({ "select", key, L(row[2], row[3]), values = values, default = row[4][1] }, extra)
end

local function Check(key, extra)
    local row = Row(checks, key)
    return With({ "toggle", key, L(row[2], row[3]), default = row[4] }, extra)
end

-- Fonts and bar textures as dropdowns of the widget factory: the list shows a sample of every font and a
-- swatch of every texture and has its own search. Values stay as before: a LibSharedMedia font name ("" is
-- Friz Quadrata) or a texture path; the current value is always offered, so a file that is no longer
-- registered is kept rather than reset.
local function MediaValues(key, kind, defaults)
    return function()
        local values, seen = {}, {}
        local function Add(label, value, path)
            if type(value) ~= "string" or seen[value] or not path or path == "" then return end
            seen[value] = true
            local item = { value, label }
            if kind == "font" then item.font = path else item.texture = path end
            values[#values + 1] = item
        end
        if kind == "font" then
            Add("Friz Quadrata", "", wfn.Font(""))
        else
            Add("WoW: Forever", defaults[key], defaults[key])
            Add(L("Классическая", "Classic"), [[Interface\TargetingFrame\UI-StatusBar]], [[Interface\TargetingFrame\UI-StatusBar]])
            Add(L("Сплошная", "Flat"), [[Interface\Buttons\WHITE8X8]], [[Interface\Buttons\WHITE8X8]])
        end
        local paths = media and media:HashTable(kind)
        for _, name in ipairs(paths and media:List(kind) or {}) do
            Add(name, kind == "font" and name or paths[name], paths[name])
        end
        local current = wfn.db and wfn.db[key]
        if type(current) == "string" and current ~= "" then
            if kind == "font" then
                Add(current, current, wfn.Font(current))
            else
                Add(current:match("[^\\/]+$") or current, current, current)
            end
        end
        return values
    end
end

local function Media(key, kind, label, defaults, extra)
    return With({ "select", key, label, values = MediaValues(key, kind, defaults), default = defaults[key] }, extra)
end

-- Box editor: the boxes are registered by other addons through the public API (ForeverUI_NameplateBoxes.lua),
-- so they are edited through access objects on the API rather than schema keys.
local function BuildBoxEditor(parent, width)
    local su = ui.SuiteUI
    if not (su and ui.Widgets) then return 1 end
    width = width or 360
    local state = {}
    local function selected()
        if not (state.id and wfn.specs[state.id]) then state.id = wfn.order[1] end
        return state.id
    end
    local function hasBox() return selected() ~= nil end
    local refresh
    local grid = su.Grid(parent, 0, 0, width, width >= 470 and 2 or 1)
    grid:Add({ "select", L("Бокс", "Box"), values = function()
        local values = {}
        for _, id in ipairs(wfn.order) do values[#values + 1] = { id, wfn.specs[id].label } end
        if #values == 0 then values[1] = { "", L("Нет боксов", "No boxes") } end
        return values
    end }, {
        get = function() return selected() or "" end,
        set = function(value)
            state.id = value ~= "" and value or nil
            refresh()
        end,
    }, true)
    local info = grid:Text(" ")
    grid:Add({ "toggle", L("Бокс включён", "Box enabled") }, {
        get = function() local id = selected() return id and API:IsBoxEnabled(id) or false end,
        set = function(value) local id = selected() if id then API:SetBoxEnabled(id, value) end end,
    }, false, hasBox)
    for _, place in ipairs(wfn.places) do
        local key = place.key
        local function offered()
            local id = selected()
            local _, on = id and API:BoxPlaces(id)
            return on and on[key] ~= nil
        end
        grid:Add({ "toggle", place.label, tooltip = L("Показывать выбранный бокс здесь. Недоступно, если бокс сам не "
            .. "работает в этом месте.", "Show the chosen box here. Unavailable when the box does not work there.") }, {
            get = function()
                local id = selected()
                local _, on = id and API:BoxPlaces(id)
                return on and on[key] or false
            end,
            set = function(value) local id = selected() if id then API:SetBoxPlace(id, key, value) end end,
        }, false, offered)
    end
    grid:Add({ "button", L("Сбросить позиции боксов", "Reset box offsets"), func = function() API:ResetBoxOffsets() end,
        tooltip = L("Боксы перетаскиваются мышью на плашке в предпросмотре; кнопка возвращает их на места.",
            "Boxes are dragged on a plate in the preview; the button puts them back.") }, {}, true)
    refresh = function()
        local id = selected()
        local spec = id and wfn.specs[id]
        local x, y = API:BoxOffset(id)
        info.label:SetText(spec and (spec.owner .. " / " .. spec.side .. " — " .. x .. ", " .. y)
            or L("Аддоны с боксами не загружены.", "No addon with boxes is loaded."))
        grid:Refresh()
    end
    parent.refreshBoxes = refresh
    wfn.refreshOptions = refresh
    refresh()
    return grid:Height()
end

local function RegisterSchema(applyCVars, defaults)
    local canSpace = GetCVar("nameplateOverlapV") ~= nil
    local canRange = GetCVar("nameplateMaxDistance") ~= nil or GetCVar("nameplateDistance") ~= nil
    local unavailable = L(" (недоступно в клиенте)", " (unavailable on this client)")
    local function cvarApply() applyCVars(); wfn.Changed() end
    local function Toggle(key, extra)
        local row = Row(general, key)
        return With({ "toggle", key, L(row[2], row[3]), default = defaults[key] }, extra)
    end
    local function Colour(key, extra)
        local row = Row(colours, key)
        return With({ "color", key, L(row[2], row[3]), default = defaults[key] }, extra)
    end

    local modes = {}
    for i, mode in ipairs(auraModes) do modes[i] = { mode[1], L(mode[2], mode[3]) } end
    local timerFonts = function()
        local values = { { "", "Friz Quadrata", font = wfn.Font("") } }
        local seen = { [""] = true }
        for _, name in ipairs(media and media:List("font") or {}) do
            if not seen[name] then seen[name] = true; values[#values + 1] = { name, name, font = wfn.Font(name) } end
        end
        local current = wfn.db and wfn.db.auraTimerFont
        if type(current) == "string" and not seen[current] then values[#values + 1] = { current, current } end
        return values
    end
    local function preview(side, label)
        return { "button", label, func = function() wfn.Preview(side) end }
    end
    
    local G_MAIN, G_BAR, G_TEXT = L("Основное", "General"), L("Полоса", "Bar"), L("Имя и каст", "Name and cast")
    local G_AURA, G_BOX = L("Ауры", "Auras"), L("Боксы", "Boxes")

    ui.RegisterOptions("nameplates", {
        title = L("Неймплейты", "Nameplates"),
        description = L("Полосы над головами в стиле WoW: Forever. Команда: /wfn.", "WoW: Forever nameplates. Command: /wfn."),
        icon = "Interface\\Icons\\Ability_Hunter_SniperShot",
        group = "combat", order = 10,
        layout = "list",
        db = function() return wfn.db end,
        apply = function() wfn.Changed() end,
        sections = {
            { id = "overview", overview = true, title = L("Общий вид", "Overview"), group = G_MAIN,
                description = L("Слева — части плашки. Точка у пункта — в нём что-то отличается от значений по умолчанию. "
                    .. "Предпросмотр показывает плашки над вашим персонажем, пока его не выключат. Включить или выключить "
                    .. "неймплейты целиком — на странице «Общие».", "On the left are the parts of a plate. A dot marks an "
                    .. "item with something changed from the defaults. The preview draws plates over your character until "
                    .. "it is turned off. Nameplates as a whole are turned on and off on the General page."),
                options = {
                preview("all", L("Предпросмотр: все", "Preview: all")),
                preview("enemy", L("Предпросмотр: враги", "Preview: enemies")),
                preview("friend", L("Предпросмотр: союзники", "Preview: allies")),
                Check("previewCast"),
            } },
            { id = "visibility", title = L("Видимость", "Visibility"), group = G_MAIN,
                hint = L("Какие плашки скрывать и в каком радиусе.", "Which plates to hide and within which range."),
                options = {
                Toggle("hideTotems"), Toggle("hideMinions"),
                Toggle("hideFriendlyInDungeons", { width = "full" }),
                Toggle("hideFullHealthOutOfCombat", { width = "full" }),
                Toggle("headlineOutOfCombat", { width = "full" }),
                Toggle("combatOnlyEngaged", { width = "full",
                    tooltip = L("В бою всегда видны цель, игроки и мобы, которые бьются с вами или с группой. Остальные мобы видны рядом и плавно гаснут дальше радиуса.",
                        "In combat the target, players and the mobs fighting you or your group always stay. Other mobs stay near you and fade out beyond the radius.") }),
                { "range", "combatNearDepth", L("Радиус видимости мобов в бою", "Mob radius in combat"),
                    min = 5, max = 200, step = 1, default = defaults.combatNearDepth, depends = "combatOnlyEngaged",
                    tooltip = L("Расстояние от камеры, в пределах которого мобы видны в бою полностью; дальше они гаснут и исчезают. При отдалении камеры радиус в мире уменьшается.",
                        "Distance from the camera within which mobs stay fully visible in combat; beyond it they fade out. Zooming the camera out shrinks the radius in the world.") },
                { "range", "maxDistance", L("Радиус неймплейтов", "Nameplate range") .. (canRange and "" or unavailable),
                    min = 30, max = 41, step = 1, default = defaults.maxDistance, suffix = L(" ярд.", " yd"),
                    apply = applyCVars, protected = true, depends = function() return canRange end },
            } },
            { id = "fade", title = L("Затухание", "Fading"), group = G_MAIN, options = {
                Toggle("fadeDistance", { width = "full" }),
                { "toggle", "edgeFade", L("Затухание к бокам экрана", "Fade towards the screen sides"),
                    default = defaults.edgeFade, width = "full",
                    tooltip = L("Плашки по центру экрана видны полностью и плавно гаснут к левому и правому краю, то есть чем сильнее моб в стороне от направления камеры. Высота плашки на экране не влияет. Цель не гаснет.",
                        "Plates near the middle of the screen stay solid and fade towards the left and right edges, the further a mob is off the camera's direction. The plate's height on screen does not matter. The target never fades.") },
                { "range", "edgeFadeInner", L("Граница полной видимости", "Fully visible up to"),
                    min = 10, max = 190, step = 5, default = defaults.edgeFadeInner, suffix = "%", depends = "edgeFade",
                    tooltip = L("Влево и вправо от центра экрана, в процентах от половины высоты экрана.",
                        "Left and right of the screen centre, in percent of half the screen height.") },
                { "range", "edgeFadeOuter", L("Граница исчезновения", "Hidden beyond"),
                    min = 20, max = 200, step = 5, default = defaults.edgeFadeOuter, suffix = "%", depends = "edgeFade",
                    tooltip = L("Дальше этой границы по горизонтали плашки не видны; между границами — плавный градиент.",
                        "Beyond this horizontal distance plates are hidden; between the two they fade smoothly.") },
            } },
            { id = "stacking", title = L("Положение и ряд", "Position and column"), group = G_MAIN,
                hint = L("Смещение плашек и столбик при скоплении.", "Plate offset and the column in a crowd."),
                options = {
                { "range", "plateOffsetX", L("Смещение X (вправо)", "Offset X (right)"), min = -60, max = 60, step = 1,
                    default = defaults.plateOffsetX },
                { "range", "plateOffsetY", L("Смещение Y (вверх)", "Offset Y (up)"), min = -60, max = 60, step = 1,
                    default = defaults.plateOffsetY },
                { "toggle", "stackForever", L("Вертикальный ряд при скоплении", "Vertical column when crowded"),
                    default = defaults.stackForever, apply = cvarApply, width = "full",
                    tooltip = L("Плашки в одной точке выстраиваются столбиком снизу вверх и не перекрывают друг друга. Штатное раздвигание клиента при этом выключается, чтобы плашки не двигались дважды.",
                        "Plates gathered at one spot line up in a column from the bottom and never cover each other. The client's own spreading is turned off so plates do not move twice.") },
                { "toggle", "stackNearestFirst", L("Ближайший остаётся на месте", "Nearest stays in place"),
                    default = defaults.stackNearestFirst, apply = cvarApply, depends = "stackForever",
                    tooltip = L("В ряду не поднимается плашка ближайшего юнита: поднимаются те, кто стоит позади него.",
                        "In the column the nearest unit's plate does not move; the plates of units behind it are lifted instead.") },
                { "range", "stackBehindAlpha", L("Непрозрачность плашек позади", "Opacity of plates behind"),
                    min = 0.1, max = 1, step = 0.05, default = defaults.stackBehindAlpha, apply = cvarApply,
                    depends = "stackForever",
                    tooltip = L("Плашки, поднятые над более близкой в ряду, рисуются прозрачнее. Цель не затрагивается. 1 — без изменений.",
                        "Plates lifted over a nearer one in the column are drawn fainter. The target is never affected. 1 keeps them as they are.") },
                { "toggle", "stacking", L("Нативное размещение в стек", "Native stacking"),
                    default = defaults.stacking, apply = applyCVars, protected = true,
                    depends = function(get) return not get("stackForever") end },
                { "range", "verticalSpacing", L("Вертикальный интервал", "Vertical spacing"),
                    min = 0.5, max = 2, step = 0.05, default = defaults.verticalSpacing, apply = cvarApply,
                    depends = function(get) return get("stackForever") or (canSpace and get("stacking")) end },
            } },
            { id = "click", title = L("Зона клика", "Click area"), group = G_MAIN, options = {
                { "range", "clickWidth", L("Ширина зоны клика", "Click area width"), min = 20, max = 250, step = 1,
                    default = defaults.clickWidth,
                    tooltip = L("Ширина области, по которой плашку можно выбрать кликом и навести курсор, у плашки в полный размер: дальние плашки мельче, и зона у них меньше. Отсчитывается от центра полосы. В бою новый размер применится после боя.",
                        "Width of the area that selects and hovers the plate, at full plate size: far plates are smaller and so is their area. Centred on the bar. In combat the new size applies after combat.") },
                { "range", "clickHeight", L("Высота зоны клика", "Click area height"), min = 4, max = 80, step = 1,
                    default = defaults.clickHeight,
                    tooltip = L("Высота области клика от нижнего края полосы вверх. Полоса — 14. Имя кликается всегда: если оно выше этой высоты, зона дотягивается до его верха. Меньше — плашки в толпе меньше перекрывают друг друга.",
                        "Height of the click area from the bottom of the bar up. The bar is 14. The name is always clickable: if it reaches higher, the area reaches its top. Smaller means less overlap in a crowd.") },
                { "range", "clickExtendDown", L("Зона клика вниз", "Click area below the bar"), min = 0, max = 60, step = 1,
                    default = defaults.clickExtendDown,
                    tooltip = L("Зона клика продолжается вниз от полосы на это число пикселей, к модели моба, как в RefinedBlizzPlates. Полоса остаётся на месте. 0 — выключено, по умолчанию 40. Число — для плашки в полный размер: у дальних плашек зона меньше. В паке зоны могут перекрываться, как в RefinedBlizzPlates: между перекрытыми плашками клиент выбирает сам и при повторных кликах может переключаться между ними. В бою новое значение применится после боя. Подбирайте с «Показать зону клика».",
                        "The click area goes this many pixels down from the bar, towards the mob's model, as in RefinedBlizzPlates. The bar stays in place. 0 turns it off, 40 by default. The value is for a plate at full size: far plates get a smaller area. In a pack the areas may overlap, as in RefinedBlizzPlates: the client picks among overlapping plates itself and may switch between them on repeated clicks. In combat a new value applies after combat. Tune it with \"Show the click area\".") },
                { "toggle", "clickShowZone", L("Показать зону клика", "Show the click area"), default = defaults.clickShowZone,
                    tooltip = L("Голубая рамка вокруг области клика каждой плашки, чтобы подобрать размер. Потом выключите.",
                        "A blue outline around each plate's click area for tuning its size. Turn it off afterwards.") },
                { "toggle", "friendlyClickOffInCombat", L("Союзники в бою не кликаются", "Allies not clickable in combat"),
                    default = defaults.friendlyClickOffInCombat,
                    tooltip = L("При входе в бой у плашек союзников (игроков и NPC) пропадает зона клика, чтобы клик попадал во врага. Плашки союзников, появившиеся уже в бою, остаются кликабельными: в бою плашки защищены. После боя зона возвращается.",
                        "On entering combat ally plates (players and NPCs) lose their click area, so clicks reach enemies. Ally plates that appear during combat stay clickable, as plates are protected in combat. The area returns after combat.") },
            } },
            { id = "hover", title = L("Наведение", "Hover"), group = G_MAIN,
                hint = L("Плашка под курсором.", "The plate under the cursor."), options = {
                { "toggle", "hoverGlow", L("Ореол плашки под курсором", "Halo on the hovered plate"), default = defaults.hoverGlow,
                    width = "full", tooltip = L("Мягкий светлый ореол вокруг полосы, на которую наведён курсор. У цели остаётся золотой.",
                        "A soft light halo around the bar under the cursor. The target keeps its gold halo.") },
                { "range", "hoverGlowStrength", L("Яркость ореола под курсором", "Hover halo strength"), min = 0, max = 1, step = 0.05,
                    default = defaults.hoverGlowStrength, depends = "hoverGlow" },
                { "color", "hoverGlowColour", L("Цвет ореола под курсором", "Hover halo colour"), default = defaults.hoverGlowColour,
                    depends = "hoverGlow" },
                { "range", "hoverAlpha", L("Непрозрачность плашки под курсором", "Hovered plate opacity"), min = 0.1, max = 1,
                    step = 0.05, default = defaults.hoverAlpha,
                    tooltip = L("Плашка под курсором рисуется с этой непрозрачностью, без затухания по дистанции, вне боя и в ряду.",
                        "The plate under the cursor is drawn at this opacity, ignoring the distance, out-of-combat and column fades.") },
                { "range", "hoverScale", L("Увеличение плашки под курсором", "Hovered plate enlargement"), min = 1, max = 1.5,
                    step = 0.01, default = defaults.hoverScale,
                    tooltip = L("Множитель к размеру плашки, пока на неё наведён курсор. 1 — без увеличения.",
                        "Size multiplier while the cursor is over the plate. 1 keeps its size.") },
            } },
            { id = "performance", title = L("Производительность", "Performance"), group = G_MAIN, options = {
                Toggle("crowdSaver", { width = "full" }),
                { "range", "crowdThreshold", L("Скопление: больше плашек, чем", "Crowded above plates"),
                    min = 5, max = 60, step = 1, default = defaults.crowdThreshold, depends = "crowdSaver",
                    tooltip = L("Если на экране больше плашек, спокойные (без каста, угрозы и не цель) обновляются 5 раз в секунду вместо 20. Цель, наведение, касты и угроза — всегда без задержки.",
                        "With more plates on screen, quiet ones (no cast, no threat, not the target) refresh 5 times a second instead of 20. Target, hover, casts and threat always refresh at full rate.") },
            } },
            { id = "topEdge", title = L("У верхнего края", "At the top edge"), group = G_MAIN,
                hint = L("Высокие мобы, чья плашка ушла за верх экрана.", "Tall mobs whose plate went over the top of the screen."),
                description = L("Клиент прячет плашку, как только точка над головой моба уходит за верх экрана (так "
                    .. "бывает у высоких мобов), и вернуть её нельзя. Вместо неё аддон рисует свою: у цели — "
                    .. "полноценную плашку под краем, у остальных мобов в бою — короткие метки. Проверка: /wfn top.",
                    "The client hides a plate as soon as the point over the mob's head leaves the top of the screen (tall "
                    .. "mobs) and it cannot be brought back. The addon draws its own instead: a full plate under the edge "
                    .. "for the target, short markers for other mobs in combat. Check: /wfn top."),
                options = {
                { "toggle", "edgeTarget", L("Своя плашка цели у верхнего края", "Own target plate at the top edge"),
                    default = defaults.edgeTarget, width = "full",
                    tooltip = L("Там, где плашка цели была в последний раз; если вы отвернулись от цели или её "
                        .. "плашки не было видно с момента выбора — в центре верхнего края: "
                        .. "здоровье, имя, метка рейда, каст и дебаффы цели (под полосой, по фильтру и размеру "
                        .. "аур плашек). Только у враждебных и нейтральных целей. Пропадает, когда клиент снова показывает "
                        .. "плашку, цель меняется или умирает.",
                        "Where the target's plate was last seen; in the middle of the top edge once you turn away from "
                        .. "the target or when its plate was never seen since you picked it: health, name, raid "
                        .. "mark, cast and debuffs of the target (under the bar, with the plates' aura filter and size). Goes "
                        .. "when the client shows the plate again, the target changes or dies. Hostile and neutral targets "
                        .. "only.") },
                { "toggle", "edgeMarkers", L("Метки мобов за верхним краем (в бою)", "Markers of mobs over the top edge (in combat)"),
                    default = defaults.edgeMarkers, width = "full",
                    tooltip = L("Стрелка, метка рейда и имя враждебного моба, чья плашка ушла за верх. Здоровья нет: "
                        .. "у мобов без цели и наведения клиент его не даёт. Держится 6 с, пропадает раньше, если "
                        .. "плашка вернулась или моб умер, и после боя.",
                        "An arrow, the raid mark and the name of a hostile mob whose plate went over the top. No health: "
                        .. "the client gives none for mobs that are not targeted or hovered. Stays 6 s, goes sooner when "
                        .. "the plate is back or the mob dies, and after combat.") },
            } },
            { id = "bar", title = L("Размеры и текстура", "Size and texture"), group = G_BAR, options = {
                Media("barTexture", "statusbar", L("Текстура здоровья", "Health texture"), defaults),
                Range("widthEnemy"), Range("widthFriend"), Range("heightEnemy"), Range("heightFriend"),
                Range("outerLine"), Range("frameThickness"),
            } },
            { id = "colours", title = L("Цвет полосы", "Bar colour"), group = G_BAR, options = {
                { "toggle", "classColourEnemy", L("Цвет класса у врагов", "Class colours on enemies"),
                    default = defaults.classColourEnemy, apply = cvarApply,
                    tooltip = L("Полоса здоровья вражеских игроков в цвет класса.", "Enemy player health bars in class colours.") },
                { "toggle", "classColourFriend", L("Цвет класса у союзников", "Class colours on allies"),
                    default = defaults.classColourFriend, apply = cvarApply },
                Check("threatColour", { width = "full" }),
            } },
            { id = "glow", title = L("Ореолы", "Halos"), group = G_BAR,
                hint = L("Золотой ореол цели и ореол дружественных игроков.", "The gold target halo and the friendly player halo."),
                options = {
                Check("targetGlow"), Range("targetGlowStrength", { depends = "targetGlow" }),
                Check("sideGlow"), Range("sideGlowStrength", { depends = "sideGlow" }),
                Colour("sideGlowFriend", { depends = "sideGlow" }),
                Range("glowSize"), Choice("glowBlend"),
            } },
            { id = "name", title = L("Имя", "Name"), group = G_TEXT, options = {
                Media("nameFont", "font", L("Шрифт имени", "Name font"), defaults),
                Choice("nameOutline"),
                Range("nameSizeEnemy"), Range("nameSizeFriend"),
                Choice("nameColour"), Colour("nameTextColour"),
                { "toggle", "nameReactionColour", L("Имена NPC по отношению", "NPC names by reaction"),
                    default = defaults.nameReactionColour,
                    tooltip = L("Как в оригинале: дружественные NPC — зелёным, нейтральные — жёлтым. Имена враждебных не меняются.",
                        "As in the original: friendly NPCs green, neutral yellow. Hostile names keep their colour.") },
                Choice("namePlace"), Choice("nameAlign"),
                Range("nameLift"), Range("nameX"), Range("nameMaxLetters"),
                { "toggle", "groupNameGlow", L("Свечение имён группы и рейда", "Party and raid name glow"),
                    default = defaults.groupNameGlow, width = "full",
                    tooltip = L("Имя игрока из вашей группы светится цветом чата группы, из рейда — цветом чата рейда "
                        .. "(в рейде ваша подгруппа — цветом группы). Цвета берутся из настроек чата. Проверка: /wfn group.",
                        "Names of players in your party glow in the party chat colour, raid members in the raid chat "
                        .. "colour (in a raid your own subgroup uses the party colour). Colours follow the chat settings. "
                        .. "Check: /wfn group.") },
                { "range", "groupNameGlowStrength", L("Яркость свечения имён", "Name glow strength"), min = 0, max = 1,
                    step = 0.05, default = defaults.groupNameGlowStrength, depends = "groupNameGlow" },
            } },
            { id = "subtitles", title = L("Подписи и «только имя»", "Subtitles and name only"), group = G_TEXT,
                hint = L("Титулы NPC, гильдии игроков и плашки без полосы.", "NPC titles, player guilds and plates without a bar."),
                options = {
                { "toggle", "npcTitles", L("Титул NPC под именем", "NPC title under the name"), default = defaults.npcTitles,
                    tooltip = L("Что продаёт торговец, чему учит учитель, «Распорядитель полётов» и т. п. — как на плашках оригинальной игры.",
                        "What a merchant sells, what a trainer teaches, flight masters and so on, as on the original game plates.") },
                { "toggle", "playerGuilds", L("Гильдия игрока под именем", "Player guild under the name"), default = defaults.playerGuilds },
                { "range", "subtitleSize", L("Размер подписи", "Subtitle size"), min = 6, max = 18, step = 1,
                    default = defaults.subtitleSize, depends = function(get) return get("npcTitles") or get("playerGuilds") end },
                { "toggle", "friendlyNPCNameOnly", L("Дружественные NPC: только имя", "Friendly NPCs: name only"),
                    default = defaults.friendlyNPCNameOnly, width = "full",
                    tooltip = L("Скрывает полосу здоровья дружественных NPC (торговцы, стража, учителя) и оставляет имя с титулом.",
                        "Hides friendly NPC health bars (merchants, guards, trainers) and keeps the name and title.") },
                { "toggle", "friendlyNameOnly", L("Союзные игроки: только имя", "Allied players: name only"),
                    default = defaults.friendlyNameOnly, width = "full",
                    tooltip = L("Скрывает полосу здоровья дружественных игроков и оставляет имя (в цвет класса, если он включён).",
                        "Hides friendly player health bars and keeps the name (class coloured when class colours are on).") },
            } },
            { id = "cast", title = L("Полоса каста", "Cast bar"), group = G_TEXT, options = {
                Check("cast", { width = "full" }),
                Media("castTexture", "statusbar", L("Текстура каста", "Cast texture"), defaults, { depends = "cast" }),
                Range("castWidthEnemy", { depends = "cast" }), Range("castWidthFriend", { depends = "cast" }),
                Range("castHeightEnemy", { depends = "cast" }), Range("castHeightFriend", { depends = "cast" }),
                Range("castX", { depends = "cast" }), Range("castY", { depends = "cast" }),
            } },
            { id = "castText", title = L("Текст и иконка каста", "Cast text and icon"), group = G_TEXT, depends = "cast",
                options = {
                Media("castFont", "font", L("Шрифт каста", "Cast font"), defaults),
                Range("castTextSize"), Choice("castTextPlace"), Choice("castTextAlign"),
                Check("castIcon"), Range("castIconSize", { depends = function(get) return get("cast") and get("castIcon") end }),
            } },
            { id = "castColours", title = L("Цвета каста", "Cast colours"), group = G_TEXT, depends = "cast",
                hint = L("Цвет по готовности вашего прерывания.", "Colour by the readiness of your interrupt."), options = {
                Check("castColour", { width = "full" }),
                Colour("castColourOpen", { depends = function(get) return get("cast") and get("castColour") end }),
                Colour("castColourBusy", { depends = function(get) return get("cast") and get("castColour") end }),
                Colour("castColourShut"),
            } },
            { id = "auras", title = L("Значки аур", "Aura icons"), group = G_AURA,
                description = L("Ауры видны только на плашках цели и под курсором: у остальных плашек клиент 3.3.5 их не даёт.",
                    "Auras show only on the target and mouseover plates: the 3.3.5 client gives none for other plates."),
                options = {
                AuraRange("auraCount", { tooltip = L("Сколько значков в ряду. Сначала идут дебаффы, оставшиеся места занимают баффы.",
                    "Icons in the row. Debuffs come first and buffs take the places left.") }),
                AuraRange("auraSize"), AuraRange("auraGap"), AuraRange("auraOffsetX"), AuraRange("auraOffsetY"),
            } },
            { id = "auraFilter", title = L("Фильтр аур", "Aura filter"), group = G_AURA, options = {
                { "toggle", "auraDebuffs", L("Показывать дебаффы", "Show debuffs"), default = defaults.auraDebuffs },
                { "toggle", "auraBuffs", L("Показывать баффы", "Show buffs"), default = defaults.auraBuffs },
                { "toggle", "auraMine", L("Мои дебаффы", "My debuffs"), default = defaults.auraMine, depends = "auraDebuffs",
                    tooltip = L("Наложенные вами, вашим питомцем или транспортом.", "Cast by you, your pet or your vehicle.") },
                { "toggle", "auraOthers", L("Чужие дебаффы", "Other debuffs"), default = defaults.auraOthers,
                    depends = "auraDebuffs", tooltip = L("Выключите вместе с включёнными «Моими», чтобы видеть только свои.",
                        "Turn off with “My debuffs” on to see only your own.") },
                { "toggle", "auraOthersClass", L("Чужие — только моего класса", "Others — my class only"),
                    default = defaults.auraOthersClass, width = "full",
                    depends = function(get) return get("auraDebuffs") and get("auraOthers") end,
                    tooltip = L("Дебаффы других игроков вашего класса. Если заклинателя не видно, считается дебафф, который вы умеете накладывать сами.",
                        "Debuffs from other players of your class. When the caster is unknown, a debuff you can cast yourself counts.") },
            } },
            { id = "auraTimer", title = L("Таймер аур", "Aura timer"), group = G_AURA, options = {
                { "select", "auraTimerAnimation", L("Анимация таймера", "Timer animation"), values = modes,
                    default = "forever", width = "full", tooltip = L("Заливка с яркой линией затемняет прошедшую часть по часовой стрелке.",
                        "The radial fill darkens the elapsed part clockwise, led by a bright edge.") },
                { "toggle", "auraTimerText", L("Показывать таймер", "Show the timer"), default = defaults.auraTimerText,
                    width = "full", tooltip = L("Цифры оставшегося времени на значках аур. Анимации работают и без них.",
                        "Remaining-time numbers on aura icons. The animations work without them.") },
                { "select", "auraTimerFont", L("Шрифт таймера", "Timer font"), values = timerFonts, default = defaults.auraTimerFont,
                    depends = "auraTimerText" },
                { "select", "auraTimerOutline", L("Обводка таймера", "Timer outline"), default = defaults.auraTimerOutline,
                    depends = "auraTimerText",
                    values = { { "none", L("нет", "none") }, { "thin", L("тонкая", "thin") }, { "thick", L("толстая", "thick") } } },
                { "range", "auraTimerSize", L("Размер таймера (0 = авто)", "Timer size (0 = auto)"), min = 0, max = 24, step = 1,
                    default = defaults.auraTimerSize, depends = "auraTimerText" },
                { "color", "auraTimerColour", L("Цвет таймера", "Timer colour"), default = defaults.auraTimerColour,
                    depends = "auraTimerText" },
            } },
            { id = "boxes", title = L("Боксы", "Boxes"), group = G_BOX,
                description = L("Бокс уровня, дракон элиты и боксы других аддонов. Боксы перетаскиваются мышью на плашке "
                    .. "в предпросмотре.", "The level box, the elite dragon and the boxes of other addons. Boxes are "
                    .. "dragged on a plate in the preview."), options = {
                Check("level"), Toggle("showEliteDragon"),
                { "custom", build = BuildBoxEditor, refresh = function(holder)
                    if holder.refreshBoxes then holder.refreshBoxes() end
                end },
            } },
        },
    })
end

local panel
function wfn.CreateOptions(applyCVars, defaults)
    if ui.RegisterOptions then
        RegisterSchema(applyCVars, defaults)
        return
    end
    panel = ui.Options(L("Неймплейты", "Nameplates"))
    panel:SetScript("OnShow", function(self)
        self:SetScript("OnShow", nil)
        Build(self, applyCVars, defaults)
    end)
end

function wfn.OpenOptions()
    if not panel and ui.OpenOptions then
        ui.OpenOptions("nameplates")
        return
    end
    InterfaceOptionsFrame_OpenToCategory(panel)
    InterfaceOptionsFrame_OpenToCategory(panel)
end

function wfn.Preview(side)
    side = (side == "friend" or side == "enemy") and side or "all"
    if wfn.previewing == side then wfn.previewing = nil else wfn.previewing = side end
    if wfn.releasePreviewMouse then wfn.releasePreviewMouse() end
    wfn.Changed()
    wfn.Print(wfn.previewing and L("Предпросмотр включён", "Preview on") or L("Предпросмотр выключен", "Preview off"))
end

local perf, scans, total, worst, frames, since = nil, 0, 0, 0, 0, 0
wfn.Clock = debugprofilestop or function() return GetTime() * 1000 end
local report = L("Нет замеров. Включите /wfn perf.", "No samples yet. Start /wfn perf.")

function wfn.RecordPerf(start, count)
    local cost = wfn.Clock() - start
    scans, total, worst, frames = scans + 1, total + cost, math.max(worst, cost), count
    local now = GetTime()
    if now - since < 1 then return end
    report = (L("Плашки %d, циклы %d, среднее %.3f мс, пик %.3f мс", "Plates %d, scans %d, mean %.3f ms, peak %.3f ms"))
        :format(frames, scans, total / scans, worst)
    perf.text:SetText(report)
    scans, total, worst, since = 0, 0, 0, now
end

local function TogglePerf()
    if not perf then
        perf = CreateFrame("Frame", nil, UIParent)
        perf:SetSize(420, 26)
        perf:SetPoint("TOP", UIParent, "TOP", 0, -100)
        perf:SetFrameStrata("DIALOG")
        perf.text = Label(perf, "WoW Forever Nameplates", 4, -4)
        perf:Hide()
    end
    wfn.profile = not perf:IsShown()
    wfn.Visible(perf, wfn.profile)
    scans, total, worst, since = 0, 0, 0, GetTime()
end

---------------------------------------------------------------------------------------------------
-- /wfn edge: why the plate of a tall target goes missing at the top of the screen. It prints whether the
-- client has a top inset CVar (later clients clamp plates with it) and, while on, watches the target plate:
--  * "above"  - the plate is still shown but drawn past the top edge (a clamp in PlacePlate can fix it);
--  * "hidden" - the client hid the plate frame while the target is the same unit (only a substitute helps);
--  * "lost"   - the plate is still shown but not recognised as the target (same name in a pack).
-- Every line also goes to ForeverUI_NameplatesDB.edgeLog (the last 40), so it can be read after a /reload.
---------------------------------------------------------------------------------------------------
local edge = { on = false, elapsed = 0, STEP = 0.1, NEAR = 80, MAX_LOG = 40,
    CVARS = { "nameplateOtherTopInset", "nameplateOtherBottomInset", "nameplateLargeTopInset", "nameplateTopInset" } }
wfn.edge = edge

-- Top of a region in screen pixels (nil when it has no position yet).
function edge.Top(region)
    local top = region and region.GetTop and region:GetTop()
    return top and top * region:GetEffectiveScale() or nil
end

-- The highest drawn part of a plate: the bar, the name above it, the aura row above the name.
function edge.DrawnTop(view)
    local best = edge.Top(view)
    local function take(region)
        if not (region and region.IsShown and region:IsShown()) then return end
        local top = edge.Top(region)
        if top and (not best or top > best) then best = top end
    end
    take(view.name)
    -- Aura slots are view[1..view.auraSlots] (auraSlots is how many were made, MakeAuraSlot).
    for i = 1, tonumber(view.auraSlots) or 0 do take(view[i]) end
    return best
end

function edge.Log(text)
    wfn.Print("edge: " .. text)
    local db = wfn.db
    if not db then return end
    if type(db.edgeLog) ~= "table" then db.edgeLog = {} end
    local log = db.edgeLog
    log[#log + 1] = date("%H:%M:%S") .. " " .. text
    while #log > edge.MAX_LOG do table.remove(log, 1) end
end

local function round(value) return value and math.floor(value + 0.5) or "?" end

function edge.Step()
    local screen = edge.Top(WorldFrame)
    local guid = UnitGUID("target")
    if guid ~= edge.guid then
        -- A new target (or none): start over without a line.
        edge.guid, edge.plate, edge.state, edge.drawn = guid, nil, nil, nil
    end
    if not guid or not screen then return end
    local view = wfn.targetView
    if view and view.plate then
        local drawn, bar = edge.DrawnTop(view), edge.Top(view)
        local state = "inside"
        if bar and bar > screen then state = "above" elseif drawn and drawn > screen then state = "partly" end
        if edge.state ~= state then
            if state ~= "inside" or (edge.state and edge.state ~= "inside") then
                edge.Log(("%s: %s, bar top %s, drawn top %s, screen top %s"):format(UnitName("target") or "?",
                    state == "above" and "SHOWN ABOVE the screen (bar off screen)"
                        or state == "partly" and "shown, name/auras past the top edge"
                        or (edge.state == "hidden" or edge.state == "lost" or edge.state == "none") and "plate is back"
                        or "back inside the screen",
                    round(bar), round(drawn), round(screen)))
            end
            edge.state = state
        end
        edge.plate, edge.drawn = view.plate, drawn or bar
        return
    end
    -- The same target has no plate this scan.
    if UnitIsDeadOrGhost("target") then return end
    if not edge.plate then
        -- Targeted while its plate was already missing: one line, then wait for the plate.
        if edge.state ~= "none" then
            edge.state = "none"
            edge.Log(("%s: no plate since it was targeted (plates with this name %s; %s)"):format(UnitName("target") or "?",
                tostring(wfn.targetMatches or 0), edge.Describe()))
        end
        return
    end
    if edge.state == "hidden" or edge.state == "lost" then return end
    local hidden = not edge.plate:IsShown()
    local near = edge.drawn and edge.drawn > screen - edge.NEAR
    edge.state = hidden and "hidden" or "lost"
    edge.Log(("%s: %s; last drawn top %s, screen top %s%s; plates with this name %s, distance %s"):format(
        UnitName("target") or "?",
        hidden and "HIDDEN by the client" or "plate still shown but not recognised as the target",
        round(edge.drawn), round(screen), near and " (at the top edge)" or " (away from the top edge)",
        tostring(wfn.targetMatches or 0), edge.Describe()))
end

-- What decides whether the client gives the target a plate at all: its reaction, the plate switches and range.
function edge.Describe()
    local reaction = UnitReaction("target", "player")
    return ("reaction %s, distance %s, enemy plates %s, friendly plates %s"):format(tostring(reaction or "?"),
        CheckInteractDistance("target", 4) and "< 28 yd" or ">= 28 yd", tostring(GetCVar("nameplateShowEnemies")),
        tostring(GetCVar("nameplateShowFriends")))
end

-- Chat text cannot be copied in the 3.3.5 client: the log goes into a selected text box instead (Ctrl+C).
function edge.Copy()
    local log = wfn.db and wfn.db.edgeLog
    local text = type(log) == "table" and #log > 0 and table.concat(log, "\n") or L("Журнал пуст.", "The log is empty.")
    local W, su = ui.Widgets, ui.SuiteUI
    if not (W and su and su.TextBox) then
        wfn.Print(text)
        return
    end
    local window = edge.window
    if not window then
        window = CreateFrame("Frame", "ForeverStockUIEdgeCopy", UIParent)
        window:SetSize(560, 340)
        window:SetPoint("CENTER")
        window:SetFrameStrata("DIALOG")
        window:SetToplevel(true)
        window:SetClampedToScreen(true)
        window:EnableMouse(true)
        window:SetMovable(true)
        window:RegisterForDrag("LeftButton")
        window:SetScript("OnDragStart", window.StartMoving)
        window:SetScript("OnDragStop", window.StopMovingOrSizing)
        W.Skin(window, ui.Style.window, ui.Style.border)
        local title = W.Text(window, W.fonts.heading)
        title:SetPoint("TOPLEFT", 16, -14)
        title:SetText(L("Журнал /wfn edge", "/wfn edge log"))
        local hint = W.Text(window, W.fonts.small)
        hint:SetPoint("TOPLEFT", 16, -34)
        hint:SetText(L("Текст выделен: Ctrl+C — скопировать, Esc — закрыть.", "The text is selected: Ctrl+C copies, Esc closes."))
        local close = W.CloseButton(window, function() window:Hide() end)
        close:SetPoint("TOPRIGHT", -8, -8)
        window.box = su.TextBox(window, 528, 270)
        window.box:SetPoint("TOPLEFT", 16, -56)
        window.box.edit:SetScript("OnEscapePressed", function() window:Hide() end)
        tinsert(UISpecialFrames, "ForeverStockUIEdgeCopy")
        edge.window = window
    end
    window.box:SetText(text)
    window:Show()
    window.box.edit:SetFocus()
    window.box.edit:HighlightText()
end

function edge.Toggle(arg)
    if arg == "clear" then
        if wfn.db then wfn.db.edgeLog = nil end
        wfn.Print("edge: log cleared")
        return
    end
    if arg == "copy" then
        edge.Copy()
        return
    end
    local parts = {}
    for _, name in ipairs(edge.CVARS) do
        local value = GetCVar(name)
        parts[#parts + 1] = name .. "=" .. (value ~= nil and tostring(value) or "-")
    end
    edge.on = not edge.on
    if edge.on then edge.Log("client CVars " .. table.concat(parts, ", ")) end
    if not edge.frame then
        edge.frame = CreateFrame("Frame")
        edge.frame:SetScript("OnUpdate", function(_, delta)
            edge.elapsed = edge.elapsed + delta
            if edge.elapsed < edge.STEP then return end
            edge.elapsed = 0
            edge.Step()
        end)
    end
    edge.guid, edge.plate, edge.state, edge.drawn = nil, nil, nil, nil
    wfn.Visible(edge.frame, edge.on)
    wfn.Print(edge.on and L("edge: слежу за плашкой цели. Возьмите высокого моба в цель и наклоните камеру так, "
        .. "чтобы плашка ушла за верхний край; затем снова /wfn edge. Журнал — ForeverUI_NameplatesDB.edgeLog.",
        "edge: watching the target plate. Target a tall mob and tilt the camera so the plate leaves the top edge; "
        .. "then /wfn edge again. The log is in ForeverUI_NameplatesDB.edgeLog.")
        or L("edge: выключено, журнал открыт для копирования (/wfn edge copy — открыть снова).",
            "edge: off, the log is open for copying (/wfn edge copy opens it again)."))
    -- Turning the watch off opens the log for copying right away.
    if not edge.on then edge.Copy() end
end

function wfn.RegisterSlash()
    SLASH_WOWFOREVERNAMEPLATES1 = "/wfn"
    SlashCmdList.WOWFOREVERNAMEPLATES = function(input)
        local cmd, arg = (input or ""):lower():match("^%s*(%S*)%s*(%S*)")
        if cmd == "preview" then wfn.Preview(arg)
        elseif cmd == "boxes" then
            for _, id in ipairs(wfn.order) do
                local spec = wfn.specs[id]
                wfn.Print(id .. " — " .. spec.owner .. " / " .. spec.side .. (API:IsBoxEnabled(id) and " [+]" or " [-]"))
            end
        elseif (cmd == "perf" or cmd == "cost") and arg == "dump" then wfn.Print(report)
        elseif cmd == "perf" or cmd == "cost" then TogglePerf()
        elseif cmd == "class" and wfn.DebugClasses then wfn.DebugClasses()
        elseif cmd == "elite" and wfn.DebugElite then wfn.DebugElite()
        elseif cmd == "tabs" and wfn.tabs then wfn.tabs.Report()
        elseif cmd == "edge" then edge.Toggle(arg)
        elseif cmd == "top" and wfn.topEdge then wfn.topEdge.Report()
        elseif cmd == "group" and wfn.PrintGroupRoster then wfn.PrintGroupRoster()
        elseif cmd == "check" then
            local hostVersion = GetAddOnMetadata and GetAddOnMetadata(addonName, "Version")
            wfn.Print(L("Сканер WorldFrame активен", "WorldFrame scanner active") .. " — " .. API.Version
                .. (hostVersion and " (Forever UI " .. hostVersion .. ")" or ""))
            local unavailable = L("недоступно", "unavailable")
            wfn.Print("nameplateAllowOverlap=" .. (GetCVar("nameplateAllowOverlap") or unavailable)
                .. ", nameplateOverlapV=" .. (GetCVar("nameplateOverlapV") or unavailable)
                .. ", nameplateMaxDistance=" .. (GetCVar("nameplateMaxDistance") or GetCVar("nameplateDistance") or unavailable))
        elseif cmd == "" then wfn.OpenOptions()
        else wfn.Print("/wfn: preview [friend|enemy], boxes, check, class, elite, tabs, edge [copy|clear], top, group, perf [dump]") end
    end
end
