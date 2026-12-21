local _, ui = ...
local L = ui.L

ui.RegisterOptions("micromenu", {
    title = L("Микроменю", "Micro menu"),
    description = L("Цветные значки кнопок меню.", "Coloured micro menu icons."),
    -- WoW emblem, cell 42 on the C60 sheet, cropped to a square.
    icon = "Interface\\AddOns\\ForeverUI\\Art\\Micro-C60",
    iconCoords = { 463 / 1024, 527 / 1024, 10 / 512, 74 / 512 },
    group = "frames", order = 40,
    enable = "microEnabled",
    sections = {
        { options = {
            { "toggle", "microEnabled", L("Значки WoW: Forever", "WoW: Forever icons"), default = true, reload = true },
            -- MicroMenu.lua owns the Classic pitch and the separate Retail scale and spacing.
            { "color", "microHoverColor", L("Подсветка при наведении", "Hover glow"), default = { 1, 1, 1 },
                apply = function() if ui.MicroMenu then ui.MicroMenu.ApplyColors() end end },
        } },
    },
})
