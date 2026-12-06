local _, ui = ...
local L = ui.L

ui.RegisterOptions("micromenu", {
    title = L("Микроменю", "Micro menu"),
    description = L("Цветные значки кнопок меню.", "Coloured micro menu icons."),
    icon = "Interface\\Icons\\INV_Misc_QuestionMark",
    group = "frames", order = 40,
    enable = "microEnabled",
    sections = {
        { options = {
            { "toggle", "microEnabled", L("Значки WoW: Forever", "WoW: Forever icons"), default = true, reload = true },
            -- Stored as the micro menu's Edit Mode scale, so the editor slider and this one are the same value.
            { "range", "scale", L("Размер кнопок", "Button size"), min = 0.4, max = 2, step = 0.05, default = 1,
                noNormalize = true, protected = true,
                db = function()
                    if ui.MicroMenu and ui.MicroMenu.ScaleConfig then return ui.MicroMenu.ScaleConfig() end
                    local settings = ui.Settings()
                    if type(settings.editLayout) ~= "table" then settings.editLayout = {} end
                    if type(settings.editLayout.CharacterMicroButton) ~= "table" then
                        settings.editLayout.CharacterMicroButton = {}
                    end
                    return settings.editLayout.CharacterMicroButton
                end,
                format = function(value) return math.floor(value * 100 + 0.5) .. "%" end,
                apply = function() if ui.MicroMenu and ui.MicroMenu.ApplyScale then ui.MicroMenu.ApplyScale() end end,
                tooltip = L("Масштаб всего микроменю; тот же, что ползунок масштаба в Edit Mode.",
                    "Scale of the whole micro menu; the same value as the Edit Mode scale slider.") },
            { "color", "microHoverColor", L("Подсветка при наведении", "Hover glow"), default = { 1, 0.84, 0.65 },
                apply = function() if ui.MicroMenu then ui.MicroMenu.ApplyColors() end end },
            { "range", "microSpacing", L("Отступ между кнопками (Retail)", "Button spacing (Retail)"), min = 0, max = 20,
                step = 1, default = 4, suffix = " px",
                apply = function() if ui.MicroMenu then ui.MicroMenu.ApplyLayout() end end,
                tooltip = L("Щель между кнопками; действует в раскладке Retail.", "Gap between buttons; applies in the Retail layout.") },
        } },
    },
})
