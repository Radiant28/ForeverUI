local _, ui = ...
local L = ui.L
local function apply() if ui.EditMode then ui.EditMode.Apply() end end

ui.RegisterOptions("editmode", {
    title = L("Режим редактирования", "Edit Mode"),
    description = L("Перемещение и масштаб элементов интерфейса. Меню игры -> «Редактирование».",
        "Move and scale interface elements. Game menu -> Edit Mode."),
    icon = "Interface\\Icons\\INV_Misc_Wrench_01",
    group = "general", order = 20,
    apply = apply,
    unavailable = function()
        if not ui.EditMode then
            return L("Клиент не поддерживает кнопки в меню игры — режим редактирования недоступен.",
                "This client cannot add game menu buttons, so Edit Mode is unavailable.")
        end
    end,
    sections = {
        { options = {
            { "button", L("Открыть режим редактирования", "Open Edit Mode"), func = function()
                if ForeverUIOptions then ForeverUIOptions:Hide() end
                ui.EditMode.Open()
            end },
        } },
        { title = L("Сетка", "Grid"), options = {
            { "toggle", "editGrid", L("Показывать сетку", "Show grid"), default = false },
            { "toggle", "editSnap", L("Прилипание к элементам", "Snap to Elements"), default = true,
                tooltip = L("Магнитное выравнивание к центру экрана, краям и центрам других элементов. Удерживайте Alt для отключения.",
                    "Magnetic snapping to screen center, edges, and centers of other elements. Hold Alt to bypass.") },
            { "range", "editGridSpacing", L("Шаг сетки", "Grid spacing"), min = 16, max = 128, step = 4, default = 32,
                suffix = " px" },
            { "color", "editGridColor", L("Цвет линий", "Line colour"), alpha = true, default = { 0.95, 0.18, 0.18, 0.38 } },
        } },
        { title = L("Рамки элементов", "Element overlays"), options = {
            { "color", "editOverlayColor", L("Цвет подсветки", "Overlay colour"), alpha = true,
                default = { 0.26, 0.64, 0.95, 0.36 } },
        } },
    },
})
