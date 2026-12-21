-- ForeverUI Edit Mode Per-Frame Right-Click Popups:
-- Unified Blizzard Dialog-styled settings popups for every Edit Mode frame.
-- Includes local snapshot & Revert Changes, Reset To Default Position, and dynamic rebuild.
local _, ui = ...
local L, W, S = ui.L, ui.Widgets, ui.Style

local Popups = {}
ui.EditModePopups = Popups

local WIDTH, PAD_X = 352, 20
local INNER_W = WIDTH - PAD_X * 2
local popup, currentEntry, currentSchema, snapshot
local controlRows, actionButtons = {}, {}

local function EM() return ui.EditMode end
local function db() return ui.Settings() end

local function deepCopy(v)
    if type(v) ~= "table" then return v end
    local r = {}
    for k, val in pairs(v) do r[k] = deepCopy(val) end
    return r
end

local function sameValue(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) ~= "table" then return a == b end
    for k, v in pairs(a) do if not sameValue(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end

local function optGet(id, key, fallback)
    if ui.GetOption then
        local v = ui.GetOption(id, key)
        if v ~= nil then return v end
    end
    local s = db()
    if s and s[key] ~= nil then return s[key] end
    return fallback
end

local function optSet(id, key, val)
    if ui.SetOption then
        ui.SetOption(id, key, val)
    elseif db() then
        db()[key] = val
    end
end

local function openOptions(id)
    if InCombatLockdown() then return end
    Popups.Close()
    if EM() and EM().Close then EM().Close() end
    if ui.OpenOptions then ui.OpenOptions(id) end
end

---------------------------------------------------------------------------------------------------
-- Inline Dropdown Row (label left, Forever dropdown right)
---------------------------------------------------------------------------------------------------
local function createDropdownRow(parent, opt, width)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(width, 24)
    local label = W.Text(row, W.fonts.label)
    label:SetPoint("LEFT", 0, 0)
    label:SetWidth(104)
    label:SetText(opt.label or "")

    local box = CreateFrame("Button", nil, row)
    box:SetSize(width - 108, 22)
    box:SetPoint("RIGHT", 0, 0)
    local art = W.ThreeSlice(box, W.UV.ddNormal, "BACKGROUND", 5, 5)
    local text = W.Text(box, W.fonts.label)
    text:SetPoint("LEFT", 8, 0)
    text:SetPoint("RIGHT", -22, 0)
    local arrow = box:CreateTexture(nil, "OVERLAY")
    W.ApplyUV(arrow, W.UV.ddArrow)
    arrow:SetSize(12, 5)
    arrow:SetPoint("RIGHT", -8, 0)
    arrow:SetVertexColor(0.85, 0.72, 0.45)

    local function items()
        return type(opt.values) == "function" and opt.values() or (opt.values or {})
    end

    function row:Refresh()
        local val = opt.get()
        local shown = tostring(val or "")
        for _, item in ipairs(items()) do
            if item[1] == val then shown = item[2] break end
        end
        text:SetText(shown)
    end

    box:SetScript("OnEnter", function() art:SetUV(W.UV.ddHover) end)
    box:SetScript("OnLeave", function() art:SetUV(W.UV.ddNormal) end)
    box:SetScript("OnClick", function(self)
        W.OpenList(self, items(), opt.get(), function(val)
            opt.set(val)
            row:Refresh()
            Popups.RefreshState()
        end)
    end)
    row:Refresh()
    return row
end

---------------------------------------------------------------------------------------------------
-- Per-frame Schemas
---------------------------------------------------------------------------------------------------
local function buildSchema(entry)
    local name = entry.name or ""
    local controls, actions = {}, {}
    local snap = { config = deepCopy(entry.config), keys = {} }

    local function snapKey(id, key)
        snap.keys[#snap.keys + 1] = { id = id, key = key, val = deepCopy(optGet(id, key)) }
    end

    local function addScale(label, minScale)
        controls[#controls + 1] = {
            kind = "step", label = label or L("Размер", "Size"), min = minScale or 40, max = 200, step = 5, suffix = "%",
            get = function() return EM().GetScale(entry) end,
            set = function(v) EM().SetEntryScale(entry, v) end,
        }
    end

    local function addResetPos()
        actions[#actions + 1] = {
            label = L("Сбросить позицию", "Reset To Default Position"),
            enabled = function() return EM().HasCustomPosition(entry) end,
            onClick = function() EM().ResetEntry(entry) end,
        }
    end

    -- 1. Action Bars & Pet / Totem Bars
    if entry.bar then
        local maxB = EM().BarMax(entry)
        controls[#controls + 1] = {
            kind = "dropdown", label = L("Ориентация", "Orientation"),
            values = { { "horizontal", L("Горизонтально", "Horizontal") }, { "vertical", L("Вертикально", "Vertical") } },
            get = function() return entry.config.orientation or (entry.bar.vertical and "vertical" or "horizontal") end,
            set = function(v) entry.config.orientation = v; EM().ApplyBarEntry(entry) end,
        }
        controls[#controls + 1] = {
            kind = "step", label = L("Рядов", "# of Rows"), min = 1, max = maxB, step = 1,
            get = function() return EM().BarRows(entry) end,
            set = function(v) entry.config.rows = math.min(EM().BarCount(entry), v); EM().ApplyBarEntry(entry) end,
        }
        if name ~= "PetActionBarFrame" then
            controls[#controls + 1] = {
                kind = "step", label = L("Иконок", "# of Icons"), min = 1, max = maxB, step = 1,
                get = function() return EM().BarCount(entry) end,
                set = function(v)
                    entry.config.count = v
                    if entry.config.rows and entry.config.rows > v then entry.config.rows = v end
                    EM().ApplyBarEntry(entry)
                end,
            }
        end
        addScale(L("Размер иконок", "Icon Size"))
        controls[#controls + 1] = {
            kind = "step", label = L("Отступ иконок", "Icon Padding"), min = 0, max = 16, step = 1,
            get = function() return tonumber(entry.config.padding) or entry.bar.gap or 6 end,
            set = function(v) entry.config.padding = v; EM().ApplyBarEntry(entry) end,
        }
        if name ~= "PetActionBarFrame" then
            controls[#controls + 1] = {
                kind = "dropdown", label = L("Видимость", "Bar Visible"),
                values = {
                    { "always", L("Всегда", "Always Visible") },
                    { "combat", L("В бою", "In Combat") },
                    { "ooc", L("Вне боя", "Out of Combat") },
                    { "hidden", L("Скрыта", "Hidden") },
                },
                get = function()
                    if entry.config.hidden then return "hidden" end
                    return entry.config.visibility or "always"
                end,
                set = function(v)
                    entry.config.visibility = v
                    EM().SetEntryHidden(name, v == "hidden")
                end,
            }
        end
        controls[#controls + 1] = {
            kind = "toggle", label = L("Всегда показывать кнопки", "Always Show Buttons"),
            get = function() return entry.config.alwaysShow == true end,
            set = function(v) entry.config.alwaysShow = v; EM().MarkDirty() end,
        }
        if name == "MainMenuBar" then
            snapKey("actionbars", "barArtHidden")
            snapKey("actionbars", "barScrollingHidden")
            controls[#controls + 1] = {
                kind = "toggle", label = L("Скрыть фон панели", "Hide Bar Art"),
                get = function() return optGet("actionbars", "barArtHidden", false) end,
                set = function(v) optSet("actionbars", "barArtHidden", v); EM().MarkDirty() end,
            }
            controls[#controls + 1] = {
                kind = "toggle", label = L("Скрыть прокрутку панели", "Hide Bar Scrolling"),
                get = function() return optGet("actionbars", "barScrollingHidden", true) end,
                set = function(v)
                    optSet("actionbars", "barScrollingHidden", v)
                    if ui.ActionBarPaging then ui.ActionBarPaging.Apply() end
                    EM().MarkDirty()
                end,
            }
        end
        addResetPos()
        if ui.KeyBinder then
            actions[#actions + 1] = {
                label = L("Быстрое назначение клавиш", "Quick Keybind Mode"),
                onClick = function() Popups.Close(); if EM() then EM().Close() end; ui.KeyBinder.Start() end,
            }
        end
        if name ~= "PetActionBarFrame" then
            actions[#actions + 1] = { label = L("Настройки панелей", "Action Bar Settings"), onClick = function() openOptions("actionbars") end }
        end

    -- 2. Personal Resource Display
    elseif name == "ForeverStockUIPersonalResource" then
        for _, k in ipairs({ "prdScale", "prdWidth", "prdHealthHeight", "prdPowerHeight", "prdPowerGap", "prdAlphaCombat",
            "prdFade", "prdShowHealth", "prdShowPower", "prdDruidMana", "prdShowClass", "prdHealthText", "prdPowerText" }) do
            snapKey("prd", k)
        end
        controls[#controls + 1] = {
            kind = "step", label = L("Размер", "Size"), min = 50, max = 200, step = 5, suffix = "%",
            get = function() return optGet("prd", "prdScale", 100) end,
            set = function(v) optSet("prd", "prdScale", v) end,
        }
        controls[#controls + 1] = {
            kind = "step", label = L("Ширина полос", "Bar Width"), min = 80, max = 400, step = 4,
            lowText = L("Узкая", "Narrow"), highText = L("Широкая", "Wide"),
            get = function() return optGet("prd", "prdWidth", 220) end,
            set = function(v) optSet("prd", "prdWidth", v) end,
        }
        controls[#controls + 1] = {
            kind = "step", label = L("Высота здоровья", "Health Bar Height"), min = 4, max = 36, step = 1,
            lowText = L("Низкая", "Short"), highText = L("Высокая", "Tall"),
            get = function() return optGet("prd", "prdHealthHeight", 14) end,
            set = function(v) optSet("prd", "prdHealthHeight", v) end,
        }
        controls[#controls + 1] = {
            kind = "step", label = L("Высота ресурса", "Power Bar Height"), min = 2, max = 28, step = 1,
            lowText = L("Низкая", "Short"), highText = L("Высокая", "Tall"),
            get = function() return optGet("prd", "prdPowerHeight", 14) end,
            set = function(v) optSet("prd", "prdPowerHeight", v) end,
        }
        controls[#controls + 1] = {
            kind = "step", label = L("Отступ", "Padding"), min = -1, max = 12, step = 1,
            get = function() return optGet("prd", "prdPowerGap", 2) end,
            set = function(v) optSet("prd", "prdPowerGap", v) end,
        }
        controls[#controls + 1] = {
            kind = "step", label = L("Прозрачность", "Opacity"), min = 10, max = 100, step = 5, suffix = "%",
            get = function() return optGet("prd", "prdAlphaCombat", 100) end,
            set = function(v) optSet("prd", "prdAlphaCombat", v) end,
        }
        local prdTextValues = {
            { "split", L("Слева число / справа %", "Left value / right %") },
            { "both", L("Число | %", "Value | %") },
            { "current", L("Текущее значение", "Current value") },
            { "full", L("Текущее / макс.", "Current / max") },
            { "percent", L("Только %", "Percent only") },
            { "none", L("Скрыть текст", "Hide text") },
        }
        controls[#controls + 1] = {
            kind = "dropdown", label = L("Текст здоровья", "Health Text"),
            values = prdTextValues,
            get = function() return optGet("prd", "prdHealthText", "split") end,
            set = function(v) optSet("prd", "prdHealthText", v) end,
        }
        controls[#controls + 1] = {
            kind = "dropdown", label = L("Текст ресурса", "Power Text"),
            values = prdTextValues,
            get = function() return optGet("prd", "prdPowerText", "split") end,
            set = function(v) optSet("prd", "prdPowerText", v) end,
        }
        controls[#controls + 1] = {
            kind = "toggle", label = L("Скрыть полосу здоровья", "Hide Health Bar"),
            get = function() return not optGet("prd", "prdShowHealth", true) end,
            set = function(v) optSet("prd", "prdShowHealth", not v) end,
        }
        controls[#controls + 1] = {
            kind = "toggle", label = L("Скрыть полосу ресурса", "Hide Power Bar"),
            get = function() return not optGet("prd", "prdShowPower", true) end,
            set = function(v) optSet("prd", "prdShowPower", not v) end,
        }
        controls[#controls + 1] = {
            kind = "toggle", label = L("Скрыть классовый ресурс", "Hide Class Resources"),
            get = function() return not optGet("prd", "prdShowClass", true) end,
            set = function(v) optSet("prd", "prdShowClass", not v) end,
        }
        addResetPos()
        actions[#actions + 1] = { label = L("Настройки панели ресурсов", "Personal Resource Settings"), onClick = function() openOptions("prd") end }

    -- 3. Cooldown Manager Groups
    elseif name:find("^ForeverStockUICDM") and ui.CooldownManager and entry.frame and entry.frame.groupId then
        local group = ui.CooldownManager.Group(entry.frame.groupId)
        if group then
            snap.cdmGroup = deepCopy(group)
            local function rebuildCDM() ui.CooldownManager.Rebuild(); EM().MarkDirty() end
            controls[#controls + 1] = {
                kind = "step", label = L("Элементов в ряду", "# Columns"), min = 1, max = 20, step = 1,
                get = function() return group.perRow or 8 end,
                set = function(v) group.perRow = v; rebuildCDM() end,
            }
            controls[#controls + 1] = {
                kind = "dropdown", label = L("Направление", "Icon Direction"),
                values = { { "RIGHT", L("Вправо", "Right") }, { "LEFT", L("Влево", "Left") }, { "CENTER", L("По центру", "Center") } },
                get = function() return group.grow or "RIGHT" end,
                set = function(v) group.grow = v; rebuildCDM() end,
            }
            if group.kind == "bars" then
                controls[#controls + 1] = {
                    kind = "step", label = L("Ширина полос", "Bar Width"), min = 80, max = 400, step = 4,
                    get = function() return group.barWidth or 200 end,
                    set = function(v) group.barWidth = v; rebuildCDM() end,
                }
            else
                controls[#controls + 1] = {
                    kind = "step", label = L("Размер иконок", "Icon Size"), min = 16, max = 80, step = 2,
                    get = function() return group.size or 36 end,
                    set = function(v) group.size = v; rebuildCDM() end,
                }
            end
            controls[#controls + 1] = {
                kind = "step", label = L("Отступ", "Icon Padding"), min = 0, max = 24, step = 1,
                get = function() return group.spacing or 4 end,
                set = function(v) group.spacing = v; rebuildCDM() end,
            }
            controls[#controls + 1] = {
                kind = "step", label = L("Прозрачность", "Opacity"), min = 10, max = 100, step = 5, suffix = "%",
                get = function() return math.floor((group.alpha or 1) * 100 + 0.5) end,
                set = function(v) group.alpha = v / 100; rebuildCDM() end,
            }
            controls[#controls + 1] = {
                kind = "toggle", label = L("Показывать таймер", "Show Timer"),
                get = function() return group.showTimer ~= false end,
                set = function(v) group.showTimer = v; rebuildCDM() end,
            }
            controls[#controls + 1] = {
                kind = "toggle", label = L("Скрывать вне боя", "Hide Out of Combat"),
                get = function() return group.load and (group.load.when == "combat_or_hostile" or group.load.when == "combat") or false end,
                set = function(v)
                    group.load = group.load or {}
                    group.load.when = v and "combat_or_hostile" or "always"
                    rebuildCDM()
                end,
            }
            controls[#controls + 1] = {
                kind = "toggle", label = L("Скрыть панель", "Hide Panel"),
                get = function() return entry.config.hidden == true or group.enabled == false end,
                set = function(v)
                    group.enabled = not v
                    EM().SetEntryHidden(name, v)
                    rebuildCDM()
                end,
            }
            addResetPos()
            actions[#actions + 1] = {
                label = L("Элементы (вкл / выкл)", "Toggle Elements..."),
                onClick = function(btn)
                    local items = {}
                    for _, it in ipairs(group.items or {}) do
                        if not ui.CooldownManager.EntryActive or ui.CooldownManager.EntryActive(it) then
                            local spName = (ui.Suite and ui.Suite.SpellInfo and ui.Suite.SpellInfo(it.spell)) or tostring(it.spell)
                            local itemRef = it
                            items[#items + 1] = {
                                kind = "action",
                                text = (itemRef.disabled and "[ ] " or "[v] ") .. spName,
                                onClick = function()
                                    itemRef.disabled = not itemRef.disabled or nil
                                    rebuildCDM()
                                end,
                            }
                        end
                    end
                    if #items == 0 then
                        items[1] = { kind = "header", text = L("Нет элементов", "No elements") }
                    end
                    W.OpenMenu(btn or popup, items, 230)
                end,
            }
            if ui.CooldownSettingsUI then
                actions[#actions + 1] = { label = L("Расширенные настройки КД", "Advanced Cooldown Settings"), onClick = function()
                    Popups.Close()
                    if ui.EditMode and ui.EditMode.Close then ui.EditMode.Close() end
                    ui.CooldownSettingsUI.Open()
                end }
            end
            actions[#actions + 1] = { label = L("Настройки Cooldown Manager", "Cooldown Manager Options"), onClick = function() openOptions("cooldowns") end }
        end

    -- 4. Player Frame
    elseif name == "PlayerFrame" then
        snapKey("unitframes", "healthClassColor")
        snap.castLock = EM().IsCastLockedToPlayer()
        controls[#controls + 1] = {
            kind = "toggle", label = L("Полоса каста снизу", "Cast Bar Underneath"),
            get = function() return EM().IsCastLockedToPlayer() end,
            set = function(v) EM().SetCastLockedToPlayer(v) end,
        }
        addScale(L("Размер рамки", "Frame Size"))
        controls[#controls + 1] = {
            kind = "toggle", label = L("Цвет класса", "Class Color"),
            get = function() return optGet("unitframes", "healthClassColor", false) end,
            set = function(v) optSet("unitframes", "healthClassColor", v) end,
        }
        addResetPos()
        actions[#actions + 1] = { label = L("Настройки рамок", "Unit Frame Settings"), onClick = function() openOptions("unitframes") end }

    -- 5. Target & Focus Frames
    elseif name == "TargetFrame" or name == "FocusFrame" then
        if name == "FocusFrame" and FocusFrame_SetSmallSize then
            controls[#controls + 1] = {
                kind = "toggle", label = L("Большая рамка", "Use Larger Frame"),
                get = function() return not (FocusFrame and FocusFrame.smallSize) end,
                set = function(v) FocusFrame_SetSmallSize(not v) end,
            }
        end
        if entry.castBar then
            controls[#controls + 1] = {
                kind = "toggle", label = L("Отделить полосу каста", "Detach Cast Bar"),
                get = function() return EM().IsCastDetached(entry) end,
                set = function(v) EM().SetCastDetached(entry, v) end,
            }
        end
        addScale(L("Размер рамки", "Frame Size"))
        addResetPos()
        actions[#actions + 1] = { label = L("Настройки рамок", "Unit Frame Settings"), onClick = function() openOptions("unitframes") end }

    -- 6. Party / Raid Frames (Dynamic rebuild)
    elseif name == "ForeverStockUIRaidAnchor" then
        snapKey("groupframes", "gfEnabled")
        snapKey("groupframes", "gfWidth")
        snapKey("groupframes", "gfHeight")
        snapKey("groupframes", "gfSortByRole")
        snapKey("groupframes", "gfOrientation")
        snapKey("groupframes", "gfTargetBorder")
        snapKey("groupframes", "gfPwsSize")
        snapKey("groupframes", "gfIndSize")
        snapKey("groupframes", "gfDispelIconSize")
        local raidStyle = optGet("groupframes", "gfEnabled", true)
        controls[#controls + 1] = {
            kind = "toggle", label = L("Рейдовый стиль группы", "Use Raid-Style Party Frames"), rebuild = true,
            get = function() return optGet("groupframes", "gfEnabled", true) end,
            set = function(v) optSet("groupframes", "gfEnabled", v) end,
        }
        if raidStyle then
            controls[#controls + 1] = {
                kind = "step", label = L("Ширина рамки", "Frame Width"), min = 50, max = 180, step = 2,
                lowText = L("Узкая", "Narrow"), highText = L("Широкая", "Wide"),
                get = function() return optGet("groupframes", "gfWidth", 90) end,
                set = function(v) optSet("groupframes", "gfWidth", v) end,
            }
            controls[#controls + 1] = {
                kind = "step", label = L("Высота рамки", "Frame Height"), min = 24, max = 110, step = 2,
                lowText = L("Низкая", "Short"), highText = L("Высокая", "Tall"),
                get = function() return optGet("groupframes", "gfHeight", 50) end,
                set = function(v) optSet("groupframes", "gfHeight", v) end,
            }
            controls[#controls + 1] = {
                kind = "dropdown", label = L("Сортировка", "Sort By"),
                values = { { "group", L("Группа", "Group") }, { "role", L("Роль", "Role") } },
                get = function() return optGet("groupframes", "gfSortByRole", false) and "role" or "group" end,
                set = function(v) optSet("groupframes", "gfSortByRole", v == "role") end,
            }
            controls[#controls + 1] = {
                kind = "toggle", label = L("Горизонтально", "Use Horizontal Layout"),
                get = function()
                    local ori = optGet("groupframes", "gfOrientation", "groupsInColumns")
                    return ori == "groupsInRows" or ori == "horizontal"
                end,
                set = function(v) optSet("groupframes", "gfOrientation", v and "groupsInRows" or "groupsInColumns") end,
            }
            controls[#controls + 1] = {
                kind = "toggle", label = L("Показать рамку", "Display Border"),
                get = function() return optGet("groupframes", "gfTargetBorder", true) end,
                set = function(v) optSet("groupframes", "gfTargetBorder", v) end,
            }
        end
        addScale(L("Размер рамки", "Frame Size"))
        if raidStyle then
            controls[#controls + 1] = {
                kind = "dropdown", label = L("Шаблон", "Template"),
                values = {
                    { "party", L("Группа (5)", "Party (5)") },
                    { "raid10", L("Рейд (10)", "Raid (10)") },
                    { "raid25", L("Рейд (25)", "Raid (25)") },
                },
                get = function()
                    return (ui.GroupFrames and ui.GroupFrames.GetEditPreviewTemplate and ui.GroupFrames.GetEditPreviewTemplate()) or "party"
                end,
                set = function(v)
                    if ui.GroupFrames and ui.GroupFrames.SetEditPreviewTemplate then
                        ui.GroupFrames.SetEditPreviewTemplate(v)
                    end
                end,
            }
            controls[#controls + 1] = {
                kind = "step", label = L("Прозрачность", "Opacity"), min = 20, max = 100, step = 5, suffix = "%",
                get = function() return (entry.config and entry.config.opacity) or 100 end,
                set = function(v)
                    if entry.config then entry.config.opacity = v end
                    if entry.frame and entry.frame.SetAlpha then entry.frame:SetAlpha(v / 100) end
                    if ForeverStockUIGroupPreview and ForeverStockUIGroupPreview.SetAlpha then ForeverStockUIGroupPreview:SetAlpha(v / 100) end
                end,
            }
            controls[#controls + 1] = {
                kind = "step", label = L("Размер защитных", "Big Defensive Size"), min = 50, max = 150, step = 5, suffix = "%",
                get = function() return math.floor((optGet("groupframes", "gfPwsSize", 15) / 15) * 100 + 0.5) end,
                set = function(v) optSet("groupframes", "gfPwsSize", math.floor(15 * v / 100 + 0.5)) end,
            }
            controls[#controls + 1] = {
                kind = "step", label = L("Размер бафов", "Buff Size"), min = 50, max = 150, step = 5, suffix = "%",
                get = function() return math.floor((optGet("groupframes", "gfIndSize", 14) / 14) * 100 + 0.5) end,
                set = function(v) optSet("groupframes", "gfIndSize", math.floor(14 * v / 100 + 0.5)) end,
            }
            controls[#controls + 1] = {
                kind = "step", label = L("Размер иконок", "Icon Size"), min = 50, max = 150, step = 5, suffix = "%",
                get = function() return math.floor((optGet("groupframes", "gfDispelIconSize", 12) / 12) * 100 + 0.5) end,
                set = function(v) optSet("groupframes", "gfDispelIconSize", math.floor(12 * v / 100 + 0.5)) end,
            }
        end
        addResetPos()
        actions[#actions + 1] = { label = L("Настройки фреймов", "Frame Settings"), onClick = function() openOptions("groupframes") end }
        actions[#actions + 1] = { label = L("Настройки индикаций", "Indication Settings"), onClick = function() openOptions("groupframes", "indications") end }
        actions[#actions + 1] = { label = L("Назначение клавиш", "Click-Casting"), onClick = function() openOptions("groupframes", "clickcast") end }

    -- 7. Cast Bar
    elseif name == "CastingBarFrame" or entry.castOwner then
        addScale(L("Размер полосы", "Bar Size"))
        if name == "CastingBarFrame" then
            snapKey("castbar", "castWidth")
            snapKey("castbar", "castHeight")
            snapKey("castbar", "castTimer")
            snapKey("castbar", "castIcon")
            controls[#controls + 1] = {
                kind = "step", label = L("Ширина", "Width"), min = 100, max = 420, step = 2, suffix = " px",
                lowText = L("Узкая", "Narrow"), highText = L("Широкая", "Wide"),
                get = function() return optGet("castbar", "castWidth", ui.CastBar and ui.CastBar.stock.width or 195) end,
                set = function(v)
                    optSet("castbar", "castWidth", v)
                    if ui.RefreshEditLayout then ui.RefreshEditLayout() end
                end,
            }
            controls[#controls + 1] = {
                kind = "step", label = L("Высота", "Height"), min = 8, max = 40, step = 1, suffix = " px",
                lowText = L("Низкая", "Short"), highText = L("Высокая", "Tall"),
                get = function() return optGet("castbar", "castHeight", ui.CastBar and ui.CastBar.stock.height or 13) end,
                set = function(v)
                    optSet("castbar", "castHeight", v)
                    if ui.RefreshEditLayout then ui.RefreshEditLayout() end
                end,
            }
            controls[#controls + 1] = {
                kind = "toggle", label = L("Прикрепить к игроку", "Lock To Player Frame"),
                get = function() return EM().IsCastLockedToPlayer() end,
                set = function(v) EM().SetCastLockedToPlayer(v) end,
            }
            controls[#controls + 1] = {
                kind = "toggle", label = L("Показывать время", "Show Cast Time"),
                get = function() return optGet("castbar", "castTimer", true) end,
                set = function(v) optSet("castbar", "castTimer", v) end,
            }
            controls[#controls + 1] = {
                kind = "toggle", label = L("Значок заклинания", "Show Spell Icon"),
                get = function() return optGet("castbar", "castIcon", false) end,
                set = function(v) optSet("castbar", "castIcon", v) end,
            }
        else
            local isTarget = (name == "TargetFrameSpellBar")
            local wKey = isTarget and "castTargetWidth" or "castFocusWidth"
            local hKey = isTarget and "castTargetHeight" or "castFocusHeight"
            local s = ui.Settings and ui.Settings()
            snap.castSize = { wKey = wKey, hKey = hKey, w = s and s[wKey], h = s and s[hKey] }
            local defW = math.floor((entry.frame and entry.frame:GetWidth() or 150) + 0.5)
            local defH = math.floor((entry.frame and entry.frame:GetHeight() or 12) + 0.5)
            controls[#controls + 1] = {
                kind = "step", label = L("Ширина", "Width"), min = 100, max = 420, step = 2, suffix = " px",
                lowText = L("Узкая", "Narrow"), highText = L("Широкая", "Wide"),
                get = function() return tonumber(s and s[wKey]) or defW end,
                set = function(v)
                    if s then s[wKey] = v end
                    if ui.CastBar and ui.CastBar.Apply then ui.CastBar.Apply()
                    elseif entry.frame then entry.frame:SetWidth(v) end
                    EM().MarkDirty()
                    if ui.RefreshEditLayout then ui.RefreshEditLayout() end
                end,
            }
            controls[#controls + 1] = {
                kind = "step", label = L("Высота", "Height"), min = 8, max = 40, step = 1, suffix = " px",
                lowText = L("Низкая", "Short"), highText = L("Высокая", "Tall"),
                get = function() return tonumber(s and s[hKey]) or defH end,
                set = function(v)
                    if s then s[hKey] = v end
                    if ui.CastBar and ui.CastBar.Apply then ui.CastBar.Apply()
                    elseif entry.frame then entry.frame:SetHeight(v) end
                    EM().MarkDirty()
                    if ui.RefreshEditLayout then ui.RefreshEditLayout() end
                end,
            }
        end
        addResetPos()
        actions[#actions + 1] = { label = L("Настройки полосы каста", "Cast Bar Settings"), onClick = function() openOptions("castbar") end }

    -- 8. Minimap
    elseif name == "MinimapCluster" then
        snapKey("addonbar", "mapButtonsScale")
        if GetCVar and SetCVar then
            controls[#controls + 1] = {
                kind = "toggle", label = L("Вращать миникарту", "Rotate Minimap"),
                get = function() return GetCVar("rotateMinimap") == "1" end,
                set = function(v) SetCVar("rotateMinimap", v and "1" or "0") end,
            }
        end
        addScale(L("Размер", "Size"))
        controls[#controls + 1] = {
            kind = "step", label = L("Масштаб иконок", "Icon Scale"), min = 50, max = 180, step = 5, suffix = "%",
            get = function() return optGet("addonbar", "mapButtonsScale", 100) end,
            set = function(v) optSet("addonbar", "mapButtonsScale", v) end,
        }
        addResetPos()
        actions[#actions + 1] = { label = L("Настройки миникарты", "Minimap Settings"), onClick = function() openOptions("minimap") end }

    -- 9. Buff & Debuff Frames
    elseif entry.aura then
        local maxA = entry.aura.max()
        controls[#controls + 1] = {
            kind = "dropdown", label = L("Ориентация", "Orientation"),
            values = { { "horizontal", L("Горизонтально", "Horizontal") }, { "vertical", L("Вертикально", "Vertical") } },
            get = function() return entry.config.orientation or "horizontal" end,
            set = function(v) entry.config.orientation = v; EM().ApplyAuraEntry(entry) end,
        }
        controls[#controls + 1] = {
            kind = "dropdown", label = L("Перенос", "Icon Wrap"),
            values = { { "down", L("Вниз", "Down") }, { "up", L("Вверх", "Up") } },
            get = function() return entry.config.wrap or "down" end,
            set = function(v) entry.config.wrap = v; EM().ApplyAuraEntry(entry) end,
        }
        controls[#controls + 1] = {
            kind = "dropdown", label = L("Направление", "Icon Direction"),
            values = { { "left", L("Влево", "Left") }, { "right", L("Вправо", "Right") } },
            get = function() return entry.config.direction or "left" end,
            set = function(v) entry.config.direction = v; EM().ApplyAuraEntry(entry) end,
        }
        addScale(L("Размер иконок", "Icon Size"))
        controls[#controls + 1] = {
            kind = "step", label = L("Отступ иконок", "Icon Padding"), min = 0, max = 20, step = 1,
            get = function() return tonumber(entry.config.padding) or 5 end,
            set = function(v) entry.config.padding = v; EM().ApplyAuraEntry(entry) end,
        }
        controls[#controls + 1] = {
            kind = "step", label = L("Лимит иконок", "Icon Limit"), min = 1, max = maxA, step = 1,
            get = function() return tonumber(entry.config.limit) or maxA end,
            set = function(v) entry.config.limit = v; EM().ApplyAuraEntry(entry) end,
        }
        if name == "DebuffButton1" then
            controls[#controls + 1] = {
                kind = "toggle", label = L("Тип рассеивания", "Show Dispel Type"),
                get = function() return entry.config.showDispel ~= false end,
                set = function(v) entry.config.showDispel = v; EM().ApplyAuraEntry(entry) end,
            }
        end
        addResetPos()

    -- 10. Micro Menu
    elseif name == "CharacterMicroButton" then
        controls[#controls + 1] = {
            kind = "dropdown", label = L("Ориентация", "Orientation"),
            values = { { "horizontal", L("Горизонтально", "Horizontal") }, { "vertical", L("Вертикально", "Vertical") } },
            get = function() return entry.config.orientation or "horizontal" end,
            set = function(v) entry.config.orientation = v; EM().MarkDirty() end,
        }
        addScale(L("Размер меню", "Menu Size"))
        addResetPos()
        actions[#actions + 1] = { label = L("Настройки микроменю", "Micro Menu Settings"), onClick = function() openOptions("micromenu") end }

    -- 11. End Caps (Gryphons)
    elseif name == "ForeverStockUILeftGryphon" or name == "ForeverStockUIRightGryphon" then
        controls[#controls + 1] = {
            kind = "toggle", label = L("Скрыть", "Hidden"),
            get = function() return entry.config.hidden == true end,
            set = function(v) EM().SetEntryHidden(name, v) end,
        }
        addResetPos()

    -- 12. Status Bars (XP / Rep / MaxLevel)
    elseif name == "MainMenuExpBar" or name == "MainMenuBarMaxLevelBar" or name == "ReputationWatchBar" then
        addScale(L("Ширина", "Width"))
        addResetPos()

    -- 13. Chat Frame
    elseif name == "ForeverStockUINameplateEdgeAnchor" then
        controls[#controls + 1] = {
            kind = "toggle",
            label = L("Показывать неймплейт цели (край)", "Show Edge Target Plate"),
            get = function() return not (ui.wfn and ui.wfn.db and ui.wfn.db.edgeTarget == false) end,
            set = function(v)
                if ui.wfn and ui.wfn.db then ui.wfn.db.edgeTarget = v and true or false end
                if ui.wfn and ui.wfn.topEdge then
                    if not v and ui.wfn.topEdge.HideTarget then ui.wfn.topEdge.HideTarget(true) end
                    if ui.wfn.topEdge.SetEditPreview then ui.wfn.topEdge.SetEditPreview(v) end
                end
                if EM() and EM().SetEntryHidden then EM().SetEntryHidden("ForeverStockUINameplateEdgeAnchor", not v) end
            end,
        }
        actions[#actions + 1] = {
            label = L("Дизайнер неймплейтов", "Nameplate Designer"),
            func = function()
                if InCombatLockdown() then return end
                Popups.Close()
                if EM() and EM().Close then EM().Close() end
                if ui.NameplateDesigner and ui.NameplateDesigner.Open then ui.NameplateDesigner.Open() end
            end,
        }
    elseif name == "ChatFrame1" then
        controls[#controls + 1] = {
            kind = "step", label = L("Ширина", "Width"), min = 200, max = 800, step = 10,
            get = function() return math.floor((ChatFrame1 and ChatFrame1:GetWidth() or 430) + 0.5) end,
            set = function(v) if ChatFrame1 then ChatFrame1:SetWidth(v); EM().MarkDirty() end end,
        }
        controls[#controls + 1] = {
            kind = "step", label = L("Высота", "Height"), min = 80, max = 500, step = 10,
            get = function() return math.floor((ChatFrame1 and ChatFrame1:GetHeight() or 170) + 0.5) end,
            set = function(v) if ChatFrame1 then ChatFrame1:SetHeight(v); EM().MarkDirty() end end,
        }
        addResetPos()
        actions[#actions + 1] = { label = L("Настройки чата", "Chat Settings"), onClick = function() openOptions("chat") end }

    -- 13b. Swing Timer Bars (Main Hand / Off Hand / Ranged)
    elseif (name == "ForeverStockUISwingMH" or name == "ForeverStockUISwingOH" or name == "ForeverStockUISwingRanged") and ui.SwingTimer then
        local key = name == "ForeverStockUISwingMH" and "mh" or name == "ForeverStockUISwingOH" and "oh" or "ranged"
        local cfg = ui.SwingTimer.BarConfig(key)
        if cfg then
            snap.swingCfg = deepCopy(cfg)
            local function applySwing() ui.SwingTimer.Apply(); EM().MarkDirty() end
            addScale(L("Масштаб", "Scale"), 50)
            controls[#controls + 1] = {
                kind = "step", label = L("Прозрачность", "Opacity"), min = 10, max = 100, step = 5, suffix = "%",
                get = function() return cfg.opacity or 100 end,
                set = function(v) cfg.opacity = v; applySwing() end,
            }
            controls[#controls + 1] = {
                kind = "step", label = L("Ширина", "Width"), min = 100, max = 400, step = 5,
                lowText = L("Узкая", "Narrow"), highText = L("Широкая", "Wide"),
                get = function() return cfg.width end,
                set = function(v) cfg.width = v; applySwing() end,
            }
            controls[#controls + 1] = {
                kind = "step", label = L("Высота", "Height"), min = 8, max = 36, step = 1,
                lowText = L("Низкая", "Short"), highText = L("Высокая", "Tall"),
                get = function() return cfg.height end,
                set = function(v) cfg.height = v; applySwing() end,
            }
            controls[#controls + 1] = {
                kind = "dropdown", label = L("Текстура заливки", "Fill Texture"),
                values = ui.MediaItems("swingbar"),
                get = function()
                    return ui.MediaPath("swingbar", cfg.fillTexture, true) and cfg.fillTexture or ui.MediaDefault("swingbar")
                end,
                set = function(v) cfg.fillTexture = v; applySwing() end,
            }
            controls[#controls + 1] = {
                kind = "toggle", label = L("Показывать название", "Show Bar Title"),
                get = function() return cfg.showTitle ~= false end,
                set = function(v) cfg.showTitle = v; applySwing() end,
            }
            controls[#controls + 1] = {
                kind = "toggle", label = L("Показывать время", "Show Time"),
                get = function() return cfg.showTime ~= false end,
                set = function(v) cfg.showTime = v; applySwing() end,
            }
            controls[#controls + 1] = {
                kind = "dropdown", label = L("Видимость", "Visibility"),
                values = {
                    { "always", L("Всегда", "Always Visible") },
                    { "combat", L("В бою", "In Combat") },
                    { "ooc", L("Вне боя", "Out of Combat") },
                },
                get = function() return cfg.visibility or "combat" end,
                set = function(v) cfg.visibility = v; applySwing() end,
            }
            local defaultWidth, defaultHeight = ui.SwingTimer.DefaultSize()
            actions[#actions + 1] = {
                label = L("Сбросить размер", "Reset Size"),
                enabled = function() return cfg.width ~= defaultWidth or cfg.height ~= defaultHeight end,
                onClick = function()
                    cfg.width, cfg.height = defaultWidth, defaultHeight
                    applySwing()
                end,
            }
            addResetPos()
        end

    -- 14. Generic fallback for all other frames
    else
        addScale(name == "WatchFrame" and L("Ширина", "Width") or L("Размер", "Size"))
        if not entry.noToggle then
            controls[#controls + 1] = {
                kind = "toggle", label = L("Показывать", "Show"),
                get = function() return entry.config.hidden ~= true end,
                set = function(v) EM().SetEntryHidden(name, not v) end,
            }
        end
        addResetPos()
        if entry.panel then
            actions[#actions + 1] = { label = L("Все настройки", "More Settings"), onClick = function() openOptions(entry.panel) end }
        end
    end

    return { title = entry.label or name, controls = controls, actions = actions, snap = snap }
end

---------------------------------------------------------------------------------------------------
-- Popup Window, Snapshot & Revert
---------------------------------------------------------------------------------------------------
local function isDirty()
    if not currentEntry or not snapshot then return false end
    if not sameValue(currentEntry.config, snapshot.config) then return true end
    if snapshot.cdmGroup and ui.CooldownManager then
        local group = ui.CooldownManager.Group(currentEntry.frame.groupId)
        if group and not sameValue(group, snapshot.cdmGroup) then return true end
    end
    for _, item in ipairs(snapshot.keys or {}) do
        if not sameValue(optGet(item.id, item.key), item.val) then return true end
    end
    if snapshot.swingCfg and ui.SwingTimer then
        local key = currentEntry.name == "ForeverStockUISwingMH" and "mh" or currentEntry.name == "ForeverStockUISwingOH" and "oh" or "ranged"
        if not sameValue(ui.SwingTimer.BarConfig(key), snapshot.swingCfg) then return true end
    end
    if snapshot.castSize and ui.Settings then
        local s = ui.Settings()
        if not sameValue(s[snapshot.castSize.wKey], snapshot.castSize.w)
            or not sameValue(s[snapshot.castSize.hKey], snapshot.castSize.h) then
            return true
        end
    end
    return false
end

local function revertChanges()
    if not currentEntry or not snapshot or InCombatLockdown() then return end
    for k in pairs(currentEntry.config) do currentEntry.config[k] = nil end
    for k, v in pairs(snapshot.config or {}) do currentEntry.config[k] = deepCopy(v) end
    for _, item in ipairs(snapshot.keys or {}) do optSet(item.id, item.key, deepCopy(item.val)) end
    if currentSchema and snapshot.cdmGroup and ui.CooldownManager and currentEntry.frame and currentEntry.frame.groupId then
        local g = ui.CooldownManager.Group(currentEntry.frame.groupId)
        if g then
            for k in pairs(g) do g[k] = nil end
            for k, v in pairs(snapshot.cdmGroup) do g[k] = deepCopy(v) end
            ui.CooldownManager.Rebuild()
        end
    end
    if snapshot.swingCfg and ui.SwingTimer then
        local key = currentEntry.name == "ForeverStockUISwingMH" and "mh" or currentEntry.name == "ForeverStockUISwingOH" and "oh" or "ranged"
        local cfg = ui.SwingTimer.BarConfig(key)
        if cfg then
            for k in pairs(cfg) do cfg[k] = nil end
            for k, v in pairs(snapshot.swingCfg) do cfg[k] = deepCopy(v) end
            ui.SwingTimer.Apply()
        end
    end
    if snapshot.castSize and ui.Settings then
        local s = ui.Settings()
        s[snapshot.castSize.wKey] = snapshot.castSize.w
        s[snapshot.castSize.hKey] = snapshot.castSize.h
        if ui.CastBar and ui.CastBar.Apply then ui.CastBar.Apply() end
        if ui.RefreshEditLayout then ui.RefreshEditLayout() end
    end
    if currentEntry.bar then EM().ApplyBarEntry(currentEntry) end
    if currentEntry.aura then EM().ApplyAuraEntry(currentEntry) end
    EM().SetEntryScale(currentEntry, math.floor(((currentEntry.config.scale or currentEntry.defaultScale or 1) * 100) + 0.5), true)
    Popups.Open(currentEntry)
end

function Popups.RefreshState()
    if not popup or not popup:IsShown() then return end
    for _, r in ipairs(controlRows) do if r.Refresh then r:Refresh() end end
    if popup.revertBtn then
        if isDirty() then popup.revertBtn:Enable() else popup.revertBtn:Disable() end
    end
    for i, b in ipairs(actionButtons) do
        local act = currentSchema and currentSchema.actions and currentSchema.actions[i]
        if act and act.enabled then
            if act.enabled() then b:Enable() else b:Disable() end
        else
            b:Enable()
        end
    end
end

local savedPoint
local function ensurePopup()
    if popup then return popup end
    popup = CreateFrame("Frame", "ForeverUIEditModePopup", UIParent)
    popup:SetSize(WIDTH, 160)
    popup:SetFrameStrata("DIALOG")
    popup:SetToplevel(true)
    popup:SetClampedToScreen(true)
    popup:EnableMouse(true)
    popup:SetMovable(true)
    popup:RegisterForDrag("LeftButton")
    popup:SetScript("OnDragStart", function(self) self:StartMoving() end)
    popup:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local l, t = self:GetLeft(), self:GetTop()
        if l and t then
            savedPoint = { l, t }
            self:ClearAllPoints()
            self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l, t)
        end
    end)
    popup:Hide()
    tinsert(UISpecialFrames, popup:GetName())

    popup.chrome = W.DialogChrome(popup, { title = "", onClose = Popups.Close })
    popup.revertBtn = W.Button(popup, L("Отменить изменения", "Revert Changes"), 152, revertChanges, 24)
    popup.div = W.Divider(popup)
    return popup
end

local function clearRows()
    for _, r in ipairs(controlRows) do r:Hide() end
    for _, b in ipairs(actionButtons) do b:Hide() end
    controlRows, actionButtons = {}, {}
end

function Popups.Open(entry)
    if not entry or InCombatLockdown() then return end
    ensurePopup()
    clearRows()
    currentEntry = entry
    currentSchema = buildSchema(entry)
    snapshot = currentSchema.snap
    popup.chrome:SetTitle(currentSchema.title)

    local y = -42
    for _, opt in ipairs(currentSchema.controls) do
        local row
        if opt.kind == "dropdown" then
            row = createDropdownRow(popup, opt, INNER_W)
        elseif opt.kind == "step" then
            row = W.StepSlider(popup, opt, { get = opt.get, set = function(v) opt.set(v); Popups.RefreshState() end }, INNER_W)
        elseif opt.kind == "toggle" then
            row = W.Toggle(popup, { label = opt.label }, {
                get = opt.get,
                set = function(v)
                    opt.set(v)
                    if opt.rebuild then Popups.Open(currentEntry) else Popups.RefreshState() end
                end,
            }, INNER_W)
        end
        if row then
            row:SetPoint("TOPLEFT", PAD_X, y)
            y = y - row:GetHeight() - 6
            controlRows[#controlRows + 1] = row
        end
    end

    y = y - 4
    popup.revertBtn:ClearAllPoints()
    popup.revertBtn:SetPoint("TOPLEFT", PAD_X, y)
    y = y - 32

    popup.div:ClearAllPoints()
    popup.div:SetPoint("TOPLEFT", PAD_X, y)
    popup.div:SetPoint("TOPRIGHT", -PAD_X, y)
    y = y - 10

    for i, act in ipairs(currentSchema.actions) do
        local btn = W.Button(popup, act.label, INNER_W, function()
            act.onClick()
            Popups.RefreshState()
        end, 24)
        btn:SetPoint("TOPLEFT", PAD_X, y)
        actionButtons[i] = btn
        y = y - 28
    end

    popup:SetHeight(-y + 12)
    popup:ClearAllPoints()
    if savedPoint then
        popup:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", savedPoint[1], savedPoint[2])
    else
        popup:SetPoint("TOP", UIParent, "TOP", 0, -245)
    end
    popup:Show()
    Popups.RefreshState()
end

function Popups.Close()
    if popup and popup:IsShown() then popup:Hide() end
    currentEntry, currentSchema, snapshot = nil, nil, nil
end

function Popups.IsOpen()
    return popup and popup:IsShown() or false
end
