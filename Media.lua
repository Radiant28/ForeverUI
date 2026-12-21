local _, ui = ...
local ru = ui.russian
local fadeLeft = "Interface\\AddOns\\ForeverUI\\Art\\FadeLeft"
local fadeRight = "Interface\\AddOns\\ForeverUI\\Art\\FadeRight"
local foreverUnitFill = "Interface\\AddOns\\ForeverUI\\Art\\UnitBar-Fill"
ui.foreverCastFill = "Interface\\AddOns\\ForeverUI\\Art\\CastBar-Fill"

local builtins = {
    font = {
        names = { "Friz Quadrata", "Arial Narrow", "Morpheus" },
        paths = { STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", "Fonts\\ARIALN.TTF", "Fonts\\MORPHEUS.TTF" },
    },
    statusbar = {
        names = ru and { "Штатная", "WoW: Forever", "Гладкая" } or { "Classic", "WoW: Forever", "Flat" },
        paths = { "Interface\\TargetingFrame\\UI-StatusBar", ui.foreverCastFill, "Interface\\Buttons\\WHITE8X8" },
    },
    swingbar = {
        names = { ru and "Сатин" or "Satin" },
        paths = { "Interface\\AddOns\\ForeverUI\\Art\\SwingTimer\\SatinFill.tga" },
        mediaType = "statusbar",
    },
    unitbar = {
        names = { ru and "Зеркальный градиент" or "Mirrored fade", "WoW: Forever", "Fade Left", "Fade Right" },
        paths = { foreverUnitFill, foreverUnitFill, fadeLeft, fadeRight },
        default = 3,
        mediaType = "statusbar",
    },
    background = {
        names = { "WoW: Forever" },
        paths = { "Interface\\Buttons\\WHITE8X8" },
    },
    meterbackground = {
        names = ru and { "Вертикальный градиент", "Тёмный фон" } or { "Vertical gradient", "Dark background" },
        paths = { "Interface\\AddOns\\ForeverUI\\Art\\Meter-Background", "Interface\\Tooltips\\UI-Tooltip-Background" },
        mediaType = "background",
    },
    meterbar = {
        names = ru and { "Вертикальный градиент", "Гладкая", "Штатная" } or { "Vertical gradient", "Flat", "Classic" },
        paths = { "Interface\\AddOns\\ForeverUI\\Art\\Meter-Bar", "Interface\\Buttons\\WHITE8X8",
            "Interface\\TargetingFrame\\UI-StatusBar" },
        mediaType = "statusbar",
    },
    -- "None" is the first entry (and the default): saved value 1 used to be the WoW: Forever edge, which the unit
    -- frames never drew while the bronze chrome was on, so those settings become "None".
    border = {
        names = { ru and "Нет" or "None", "WoW: Forever" },
        paths = { "", "Interface\\AddOns\\ForeverUI\\Art\\UnitFrame-Edge" },
    },
}

local function bundled(kind)
    return ui.bundledMedia and ui.bundledMedia[kind]
end

function ui.MediaNames(kind)
    local names = {}
    for name in pairs(bundled(kind) or {}) do names[#names + 1] = name end
    table.sort(names)
    return names
end

function ui.MediaPath(kind, selection, exact)
    local media = builtins[kind]
    local catalog = bundled(media.mediaType or kind)
    local path = media.paths[selection] or (catalog and catalog[selection])
    if not path and type(selection) == "string" then
        for index, name in ipairs(media.names) do
            if name == selection then path = media.paths[index]; break end
        end
    end
    if path or exact then return path end
    return media.paths[media.default or 1]
end

function ui.UnitBarFill(frame, selection)
    if selection == 1 then
        if frame == PlayerFrame then
            selection = 3
        elseif frame == TargetFrame then
            selection = 4
        end
    end
    return ui.MediaPath("unitbar", selection)
end

function ui.MediaDefault(kind)
    return builtins[kind].default or 1
end

function ui.MediaHasIndex(kind, value)
    return builtins[kind].names[value] ~= nil
end

-- Dropdown entries { value, label, font = path | texture = path } for the widget factory.
function ui.MediaItems(kind)
    local media = builtins[kind]
    local mediaType = media.mediaType or kind
    local items, seen = {}, {}
    local function add(value, label)
        local path = ui.MediaPath(kind, value, true)
        local item = { value, label }
        if mediaType == "font" then
            item.font = path
        elseif path and path ~= "" then
            item.texture = path
        end
        items[#items + 1] = item
    end
    for index, name in ipairs(media.names) do
        seen[name] = true
        if kind == "unitbar" and index == 1 then
            add(index, ("|T%s:11:28|t|T%s:11:28|t %s"):format(fadeLeft, fadeRight, name))
        else
            add(index, name)
        end
    end
    for _, name in ipairs(ui.MediaNames(mediaType)) do
        if not seen[name] then add(name, name) end
    end
    return items
end

function ui.MediaPreview(kind, value)
    local media = builtins[kind]
    local path = ui.MediaPath(kind, value, true)
    if (media.mediaType or kind) == "font" then return { font = path } end
    if path and path ~= "" then return { texture = path } end
end

function ui.MediaLabel(kind, value)
    local media = builtins[kind]
    if type(value) == "string" and ui.MediaPath(kind, value, true) then return value end
    return media.names[value] or media.names[media.default or 1]
end
