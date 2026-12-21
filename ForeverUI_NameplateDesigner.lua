-- ForeverUI Nameplate Designer: bronze-styled interactive preview editor with click-to-edit,
-- drag-to-move, 4 unit-type presets, 8 configuration tabs, custom debuffs, and profile import/export.
local _, ui = ...
ui.wfn = ui.wfn or {}
local wfn = ui.wfn

local L = ui.L or function(ru, en) return (GetLocale and GetLocale() == "ruRU") and ru or en end
local W = ui.Widgets

local Designer = {}
ui.NameplateDesigner = Designer
wfn.Designer = Designer

local WIN_W, WIN_H = 880, 652
local BODY_W, STAGE_H, SIDE_W = WIN_W - 28, 182, 190
local PANEL_Y = STAGE_H + 46
local THEME_ART = [[Interface\AddOns\ForeverUI\Art\Nameplates\Theme\]]
local WHITE = [[Interface\Buttons\WHITE8X8]]
local FONT = [[Fonts\FRIZQT__.TTF]]

local TABS = {
    { key = "designer",  label = L("Мастерская", "Workshop"),     w = 110 },
    { key = "colors",    label = L("Цвета", "Colors"),            w = 72 },
    { key = "world",     label = L("Открытый мир", "Open World"), w = 122 },
    { key = "behaviour", label = L("Поведение", "Behaviour"),     w = 104 },
    { key = "sizing",    label = L("Размеры", "Sizing"),          w = 90 },
    { key = "general",   label = L("Общие", "General"),           w = 84 },
    { key = "custom",    label = L("Свои дебаффы", "Debuffs"),    w = 128 },
    { key = "profiles",  label = L("Профили", "Profiles"),        w = 96 },
}

local PARTS = {
    { key = "health",       label = L("Полоса здоровья", "Health Bar"),      shortLabel = L("Здоровье", "Health") },
    { key = "name",         label = L("Имя", "Name"),                        shortLabel = L("Имя", "Name") },
    { key = "healthText",   label = L("Текст здоровья", "Health Text"),      shortLabel = L("Текст ХП", "HP Text") },
    { key = "level",        label = L("Уровень", "Level"),                   shortLabel = L("Уровень", "Level") },
    { key = "cast",         label = L("Полоса каста", "Cast Bar"),           shortLabel = L("Кастбар", "Castbar") },
    { key = "targetMarker", label = L("Указатели цели", "Target Markers"),   shortLabel = L("Цель", "Target") },
    { key = "focusOverlay", label = L("Фокус", "Focus"),                     shortLabel = L("Фокус", "Focus") },
    { key = "raidMark",     label = L("Метка рейда", "Raid Mark"),           shortLabel = L("Метка", "Mark") },
    { key = "icons",        label = L("Иконки", "Icons"),                    shortLabel = L("Иконки", "Icons") },
    { key = "auras",        label = L("Дебаффы", "Debuffs"),                 shortLabel = L("Дебаффы", "Debuffs") },
}

-- Synthetic views never carry a GUID, a live unit token or a quest-log name.
local SAMPLES = {
    { key = "hostile",  label = L("Обычный", "Normal"),      name = L("Страж", "Guard") },
    { key = "elite",    label = L("Элита", "Elite"),          name = L("Защитник", "Defender"), classification = "elite" },
    { key = "miniboss", label = L("Мини-босс", "Miniboss"),   name = L("Командир", "Commander"), classification = "rareelite", level = 82 },
    { key = "boss",     label = L("Босс", "Boss"),            name = L("Владыка", "Overlord"), classification = "worldboss", level = -1 },
    { key = "caster",   label = L("Заклинатель", "Caster"),   name = L("Чародей", "Sorcerer"), casterCast = true },
    { key = "quest",    label = L("Цель задания", "Quest"),   name = L("Разведчик", "Scout"), isQuest = true },
}
local SCENARIOS = {
    { label = L("Вне боя", "Out of combat"), threat = 0, engaged = false },
    { label = L("Агро на мне", "Aggro on me"), threat = 3, engaged = true },
    { label = L("Агро на союзнике", "Aggro on ally"), threat = 0, engaged = true },
}

local state = {
    tab = "designer",
    sample = SAMPLES[1],
    unit = "enemynpc",
    selectedPart = "health",
    preview = {
        isTarget = true,
        isFocus = false,
        isCasting = true,
        kickOnCD = true,
        showDebuffs = true,
        isExecute = false,
    },
}
Designer._state = state

local win, chrome, tabButtons, tabPages, partButtons, presetButtons = nil, nil, {}, {}, {}, {}
local unitPicker, sampleButtons, comparisons = nil, {}, {}
local previewScene, inspectorScroll, inspectorChild, navFrame, backBtnFrame, stripFrame
local partHandles = {}
local recycleBin = CreateFrame("Frame", nil, UIParent)
recycleBin:Hide()

local function getData() return wfn.Data end

local function getProfile()
    local Data = getData()
    if Data and Data.GetProfile then
        return Data.GetProfile(wfn.db)
    end
    return nil
end

local function commit()
    local Data = getData()
    local p = getProfile()
    if Data and Data.SyncLegacyConfig and p and wfn.db then
        Data.SyncLegacyConfig(p, wfn.db)
    end
    if wfn.Changed then wfn.Changed() end
    if wfn.ApplyCVars then wfn.ApplyCVars() end
    Designer.RefreshPreview()
end

local function makeAccess(getFn, setFn, defaultVal, onRefresh)
    return {
        get = getFn,
        set = function(v)
            setFn(v)
            commit()
            if onRefresh then onRefresh() end
        end,
        reset = function()
            if defaultVal ~= nil then
                setFn(defaultVal)
                commit()
                if onRefresh then onRefresh() end
            end
        end,
        isDefault = function()
            if defaultVal == nil then return true end
            if ui.SameValue then return ui.SameValue(getFn(), defaultVal) end
            return getFn() == defaultVal
        end,
    }
end

local function findByKey(list, key)
    if not list or not key then return nil end
    for _, item in ipairs(list) do
        if item.key == key then return item end
    end
    return nil
end

local function catalogValues(list)
    local out = {}
    for _, item in ipairs(list or {}) do
        out[#out + 1] = { item.key, item.label }
    end
    return out
end

local function textureValues(list)
    local out = {}
    for _, item in ipairs(list or {}) do
        out[#out + 1] = { item.key, item.label, texture = item.path }
    end
    return out
end

-- ---------------------------------------------------------------------------
-- Layout Helper for Scrollable Option Columns
-- ---------------------------------------------------------------------------

local function buildRows(parent, width, defs)
    local y = -6
    local rows = {}
    local function refreshAll()
        for _, r in ipairs(rows) do
            if r.Refresh then r:Refresh() end
        end
    end
    for _, def in ipairs(defs) do
        local kind = def.kind
        local row
        if kind == "header" then
            row = W.Header(parent, def.label, width)
            row:SetPoint("TOPLEFT", 0, y)
            y = y - (row:GetHeight() or 22) - 4
        elseif kind == "toggle" then
            if def.swatch then
                local color = W.Color(parent, { label = L("Цвет", "Color") },
                    makeAccess(def.swatch.get, def.swatch.set, def.swatch.default, refreshAll), 110)
                color:SetPoint("TOPLEFT", width - 110, y)
                rows[#rows + 1] = color
            end
            row = W.Toggle(parent, { label = def.label, tooltip = def.tooltip },
                makeAccess(def.get, def.set, def.default, refreshAll), def.swatch and width - 120 or width)
            row:SetPoint("TOPLEFT", 0, y)
            y = y - (row:GetHeight() or 24) - 4
        elseif kind == "range" then
            row = W.Range(parent, { label = def.label, min = def.min, max = def.max, step = def.step or 1, suffix = def.suffix },
                makeAccess(def.get, def.set, def.default, refreshAll), width)
            row:SetPoint("TOPLEFT", 0, y)
            y = y - (row:GetHeight() or 38) - 4
        elseif kind == "select" then
            row = W.Select(parent, { label = def.label, values = def.values, blizzardRow = true },
                makeAccess(def.get, def.set, def.default, refreshAll), width)
            row:SetPoint("TOPLEFT", 0, y)
            y = y - (row:GetHeight() or 28) - 4
        elseif kind == "color" then
            row = W.Color(parent, { label = def.label, alpha = def.alpha }, makeAccess(def.get, def.set, def.default, refreshAll), width)
            row:SetPoint("TOPLEFT", 0, y)
            y = y - (row:GetHeight() or 24) - 4
        elseif kind == "button" then
            row = W.Button(parent, def.label, def.w or width, def.func, 24)
            row:SetPoint("TOPLEFT", 0, y)
            y = y - 28
        elseif kind == "editbox" then
            row = CreateFrame("Frame", nil, parent)
            row:SetSize(width, 46)
            row:SetPoint("TOPLEFT", 0, y)
            local lbl = W.Text(row, W.fonts.label)
            lbl:SetPoint("TOPLEFT", 0, -2)
            lbl:SetText(def.label or "")
            local eb = CreateFrame("EditBox", nil, row)
            eb:SetHeight(24)
            eb:SetPoint("BOTTOMLEFT", 0, 0)
            eb:SetPoint("BOTTOMRIGHT", 0, 0)
            eb:SetFontObject(W.fonts.label)
            eb:SetAutoFocus(false)
            eb:SetTextInsets(8, 8, 0, 0)
            if W.StyleInput then W.StyleInput(eb, false) end
            if def.initialText then eb:SetText(def.initialText) end
            if def.onCreated then def.onCreated(eb) end
            y = y - 50
        elseif kind == "inputButton" then
            row = CreateFrame("Frame", nil, parent)
            row:SetSize(width, 46)
            row:SetPoint("TOPLEFT", 0, y)
            local lbl = W.Text(row, W.fonts.label)
            lbl:SetPoint("TOPLEFT", 0, -2)
            lbl:SetText(def.label or "")
            local bw = def.btnWidth or 140
            local eb = CreateFrame("EditBox", nil, row)
            eb:SetHeight(24)
            eb:SetPoint("BOTTOMLEFT", 0, 0)
            eb:SetPoint("BOTTOMRIGHT", -(bw + 8), 0)
            eb:SetFontObject(W.fonts.label)
            eb:SetAutoFocus(false)
            eb:SetTextInsets(8, 8, 0, 0)
            if W.StyleInput then W.StyleInput(eb, false) end
            local btn = W.Button(row, def.btnLabel or L("Добавить", "Add"), bw, function()
                if def.func then def.func(eb:GetText() or "", eb) end
            end, 24)
            btn:SetPoint("BOTTOMRIGHT", 0, 0)
            eb:SetScript("OnEnterPressed", function(self)
                if def.func then def.func(self:GetText() or "", self) end
                self:ClearFocus()
            end)
            y = y - 50
        end
        if row then rows[#rows + 1] = row end
    end
    parent._rows = rows
    parent.refreshRows = refreshAll
    local totalH = math.max(40, -y + 12)
    parent:SetHeight(totalH)
    return totalH
end

local function clearChildren(frame)
    if not frame then return end
    if frame._rows then
        for _, child in ipairs(frame._rows) do
            child:Hide()
            child:ClearAllPoints()
            child:SetParent(recycleBin)
        end
        frame._rows = nil
    else
        for _, child in ipairs({ frame:GetChildren() }) do
            child:Hide()
            child:ClearAllPoints()
            child:SetParent(recycleBin)
        end
    end
end

-- ---------------------------------------------------------------------------
-- Workshop stage and combat comparisons
-- ---------------------------------------------------------------------------

local function makeBorder4(parent, layer)
    local b = {}
    for _, side in ipairs({ "top", "bottom", "left", "right" }) do
        local tex = parent:CreateTexture(nil, layer or "BORDER")
        tex:SetTexture(WHITE)
        tex:Hide()
        b[side] = tex
    end
    return b
end

local function showBorder4(b, anchor, sz, r, g, bl, a, pad)
    sz = math.max(1, sz or 1)
    pad = pad or 0
    local out = sz + pad
    b.top:ClearAllPoints(); b.top:SetPoint("TOPLEFT", anchor, "TOPLEFT", -out, out); b.top:SetPoint("TOPRIGHT", anchor, "TOPRIGHT", out, out); b.top:SetHeight(sz)
    b.bottom:ClearAllPoints(); b.bottom:SetPoint("BOTTOMLEFT", anchor, "BOTTOMLEFT", -out, -out); b.bottom:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", out, -out); b.bottom:SetHeight(sz)
    b.left:ClearAllPoints(); b.left:SetPoint("TOPLEFT", anchor, "TOPLEFT", -out, pad); b.left:SetPoint("BOTTOMLEFT", anchor, "BOTTOMLEFT", -out, -pad); b.left:SetWidth(sz)
    b.right:ClearAllPoints(); b.right:SetPoint("TOPRIGHT", anchor, "TOPRIGHT", out, pad); b.right:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", out, -pad); b.right:SetWidth(sz)
    for _, tex in pairs(b) do tex:SetVertexColor(r or 0, g or 0, bl or 0, a or 1); tex:Show() end
end

local function hideBorder4(b)
    for _, tex in pairs(b) do tex:Hide() end
end

local function makePartHandle(parent, partKey, dragGetSet)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetFrameLevel((parent:GetFrameLevel() or 2) + 6)
    local sel = makeBorder4(btn, "OVERLAY")
    btn.sel = sel
    btn:SetScript("OnClick", function()
        Designer.SelectPart(partKey)
    end)
    if dragGetSet then
        btn:SetMovable(true)
        btn:RegisterForDrag("LeftButton")
        btn:SetScript("OnDragStart", function(self)
            Designer.SelectPart(partKey)
            local cx, cy = GetCursorPosition()
            local sc = self:GetEffectiveScale() or 1
            local ax, ay = dragGetSet.get()
            self._drag = { cx = cx / sc, cy = cy / sc, ax = ax or 0, ay = ay or 0 }
            self:SetScript("OnUpdate", function(s)
                local nx, ny = GetCursorPosition()
                local nsc = s:GetEffectiveScale() or 1
                local dx = math.floor(s._drag.ax + (nx / nsc - s._drag.cx) + 0.5)
                local dy = math.floor(s._drag.ay + (ny / nsc - s._drag.cy) + 0.5)
                dragGetSet.set(dx, dy)
                commit()
            end)
        end)
        btn:SetScript("OnDragStop", function(self)
            self:SetScript("OnUpdate", nil)
            self._drag = nil
            inspectorChild.refreshRows()
        end)
    end
    partHandles[partKey] = btn
    return btn
end

local function buildStage(parent)
    local room = CreateFrame("Frame", nil, parent)
    room:SetPoint("TOPLEFT", 0, 0)
    room:SetSize(BODY_W, STAGE_H)
    local top = W.Divider(room)
    top:SetPoint("TOPLEFT", 0, 0)
    top:SetPoint("TOPRIGHT", 0, 0)
    local bottom = W.Divider(room)
    bottom:SetPoint("BOTTOMLEFT", 0, 0)
    bottom:SetPoint("BOTTOMRIGHT", 0, 0)
    return room
end

local function buildPreviewPlate(room, interactive)
    local plate = CreateFrame("Frame", nil, room)
    plate:SetPoint("CENTER", room, "CENTER", 0, interactive and 12 or 0)
    plate:SetSize(186, 17)

    local targetGlow = plate:CreateTexture(nil, "BACKGROUND")
    targetGlow:SetTexture(THEME_ART .. "glow-round")
    targetGlow:SetBlendMode("ADD")
    targetGlow:Hide()

    local health = CreateFrame("StatusBar", nil, plate)
    health:SetAllPoints(plate)
    health:SetMinMaxValues(0, 100)
    health:SetValue(72)

    local hBg = health:CreateTexture(nil, "BACKGROUND")
    hBg:SetAllPoints(health)
    hBg:SetTexture(WHITE)
    hBg:SetVertexColor(0.17, 0.17, 0.17, 0.92)

    local grad = health:CreateTexture(nil, "ARTWORK")
    grad:SetTexture(WHITE)
    grad:SetAllPoints(health)
    if grad.SetGradientAlpha then grad:SetGradientAlpha("VERTICAL", 0, 0, 0, 0.50, 0, 0, 0, 0) end

    local targetOverlay = health:CreateTexture(nil, "ARTWORK")
    targetOverlay:SetTexture(WHITE)
    targetOverlay:SetBlendMode("ADD")
    local barTex = health.GetStatusBarTexture and health:GetStatusBarTexture()
    targetOverlay:SetAllPoints(barTex or health)
    targetOverlay:Hide()

    local focusTex = health:CreateTexture(nil, "OVERLAY")
    focusTex:SetAllPoints(health)
    focusTex:Hide()

    local borderFrame = CreateFrame("Frame", nil, health)
    borderFrame:SetAllPoints(health)
    borderFrame:SetFrameLevel((health:GetFrameLevel() or 2) + 1)

    local top = CreateFrame("Frame", nil, health)
    top:SetAllPoints(health)
    top:SetFrameLevel((health:GetFrameLevel() or 2) + 3)

    local classicRim = borderFrame:CreateTexture(nil, "BORDER")
    classicRim:SetTexture([[Interface\AddOns\ForeverUI\Art\Nameplates\PlateFrame]])
    classicRim:SetPoint("TOPLEFT", health, "TOPLEFT", -2, 2)
    classicRim:SetPoint("BOTTOMRIGHT", health, "BOTTOMRIGHT", 2, -2)

    local pixelBorder = makeBorder4(borderFrame, "BORDER")
    local roundRing = wfn.Theme and wfn.Theme.CreateRing8 and wfn.Theme.CreateRing8(borderFrame, "BORDER")

    local execLine = top:CreateTexture(nil, "OVERLAY")
    execLine:SetTexture(WHITE)
    execLine:SetWidth(2)
    execLine:Hide()

    local leftMark = top:CreateTexture(nil, "OVERLAY")
    local rightMark = top:CreateTexture(nil, "OVERLAY")
    rightMark:SetTexCoord(1, 0, 0, 1)

    local nameText = top:CreateFontString(nil, "OVERLAY")
    nameText:SetFont(FONT, 12, "OUTLINE")
    local guildText = top:CreateFontString(nil, "OVERLAY")
    guildText:SetFont(FONT, 10, "OUTLINE")
    guildText:SetTextColor(0.86, 0.86, 0.86)
    guildText:Hide()
    local hpText = top:CreateFontString(nil, "OVERLAY")
    hpText:SetFont(FONT, 12, "OUTLINE")

    local lvlBox = CreateFrame("Frame", nil, top)
    lvlBox:SetSize(22, 16)
    lvlBox:Hide()
    local lvlOutline = lvlBox:CreateTexture(nil, "BACKGROUND")
    lvlOutline:SetPoint("TOPLEFT", lvlBox, "TOPLEFT", -1.5, 1.5)
    lvlOutline:SetPoint("BOTTOMRIGHT", lvlBox, "BOTTOMRIGHT", 1.5, -1.5)
    lvlOutline:SetVertexColor(0, 0, 0, 1)
    lvlOutline:Hide()
    local lvlBg = lvlBox:CreateTexture(nil, "BORDER")
    lvlBg:SetAllPoints(lvlBox)
    local boxAtlas = [[Interface\AddOns\ForeverUI\Art\Nameplates\PlateBoxes30300]]
    local lvlClassicOut = lvlBox:CreateTexture(nil, "BACKGROUND")
    lvlClassicOut:SetTexture(boxAtlas)
    lvlClassicOut:SetTexCoord(68 / 256, 132 / 256, 2 / 64, 50 / 64)
    lvlClassicOut:SetVertexColor(0, 0, 0, 1)
    lvlClassicOut:SetPoint("TOPLEFT", lvlBox, "TOPLEFT", -1, 1)
    lvlClassicOut:SetPoint("BOTTOMRIGHT", lvlBox, "BOTTOMRIGHT", 1, -1)
    lvlClassicOut:Hide()
    local lvlClassicFill = lvlBox:CreateTexture(nil, "BORDER")
    lvlClassicFill:SetTexture(boxAtlas)
    lvlClassicFill:SetTexCoord(68 / 256, 132 / 256, 2 / 64, 50 / 64)
    lvlClassicFill:SetVertexColor(0.05, 0.05, 0.05, 1)
    lvlClassicFill:SetAllPoints(lvlBox)
    lvlClassicFill:Hide()
    local lvlClassicRim = lvlBox:CreateTexture(nil, "ARTWORK")
    lvlClassicRim:SetTexture(boxAtlas)
    lvlClassicRim:SetTexCoord(2 / 256, 66 / 256, 2 / 64, 50 / 64)
    lvlClassicRim:SetAllPoints(lvlBox)
    lvlClassicRim:Hide()
    local lvlPixel = makeBorder4(lvlBox, "ARTWORK")
    local lvlText = lvlBox:CreateFontString(nil, "OVERLAY")
    lvlText:SetFont(FONT, 10, "OUTLINE")
    lvlText:SetPoint("CENTER", lvlBox, "CENTER", 1, 0)
    lvlBox.bg, lvlBox.text = lvlBg, lvlText
    lvlBox.shapeOutline = lvlOutline
    lvlBox.classicOut, lvlBox.classicFill, lvlBox.classicRim = lvlClassicOut, lvlClassicFill, lvlClassicRim
    lvlBox.pixelEdges = lvlPixel

    local raidMark = top:CreateTexture(nil, "OVERLAY")
    raidMark:SetTexture([[Interface\TargetingFrame\UI-RaidTargetingIcons]])
    raidMark:SetTexCoord(0, 0.25, 0, 0.25)

    local classIcon = top:CreateTexture(nil, "OVERLAY"); classIcon:Hide()
    local execIcon = top:CreateTexture(nil, "OVERLAY")
    execIcon:SetTexture(THEME_ART .. "execglow-ring"); execIcon:Hide()
    local typeIcon = top:CreateTexture(nil, "OVERLAY"); typeIcon:Hide()
    local eliteLayer = CreateFrame("Frame", nil, top)
    eliteLayer:SetAllPoints(top)
    eliteLayer:SetFrameLevel((top:GetFrameLevel() or 4) + 4)
    local eliteIcon = eliteLayer:CreateTexture(nil, "OVERLAY")
    eliteIcon:SetTexture(THEME_ART .. "elite-gold"); eliteIcon:Hide()
    local factionIcon = top:CreateTexture(nil, "OVERLAY"); factionIcon:Hide()
    local combatIcon = top:CreateTexture(nil, "OVERLAY"); combatIcon:Hide()
    local pvpIcon = top:CreateTexture(nil, "OVERLAY"); pvpIcon:Hide()
    local groupIcon = top:CreateTexture(nil, "OVERLAY"); groupIcon:Hide()
    local serviceIcon = top:CreateTexture(nil, "OVERLAY"); serviceIcon:Hide()
    local petIcon = top:CreateTexture(nil, "OVERLAY"); petIcon:Hide()
    local threatText = top:CreateFontString(nil, "OVERLAY")
    threatText:SetFont(FONT, 10, "OUTLINE")
    threatText:SetTextColor(1, 0.45, 0.15)
    threatText:SetText("110%")
    threatText:Hide()
    local creatureText = top:CreateFontString(nil, "OVERLAY")
    creatureText:SetFont(FONT, 10, "OUTLINE")
    creatureText:SetTextColor(0.85, 0.85, 0.85)
    creatureText:SetText(L("Гуманоид", "Humanoid"))
    creatureText:Hide()

    local drSlots = {}
    local drIcons = { [[Interface\Icons\Spell_Frost_Stun]], [[Interface\Icons\Spell_Nature_Polymorph]] }
    local drSteps = { "50%", "25%" }
    local drTimes = { "14", "9" }
    for i = 1, 2 do
        local f = CreateFrame("Frame", nil, top)
        f:SetSize(20, 20)
        f:Hide()
        local dbg = f:CreateTexture(nil, "BACKGROUND")
        dbg:SetTexture(WHITE)
        dbg:SetVertexColor(0, 0, 0, 1)
        dbg:SetPoint("TOPLEFT", -1, 1)
        dbg:SetPoint("BOTTOMRIGHT", 1, -1)
        local dtex = f:CreateTexture(nil, "ARTWORK")
        dtex:SetAllPoints(f)
        dtex:SetTexture(drIcons[i])
        dtex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        local dst = f:CreateFontString(nil, "OVERLAY")
        dst:SetFont(FONT, 8, "OUTLINE")
        dst:SetPoint("BOTTOM", f, "BOTTOM", 0, 1)
        dst:SetText(drSteps[i])
        if i == 1 then dst:SetTextColor(1, 0.85, 0.2) else dst:SetTextColor(1, 0.5, 0.15) end
        local dtm = f:CreateFontString(nil, "OVERLAY")
        dtm:SetFont(FONT, 9, "OUTLINE")
        dtm:SetPoint("TOP", f, "TOP", 0, -1)
        dtm:SetText(drTimes[i])
        drSlots[i] = f
    end

    local buffRow = CreateFrame("Frame", nil, top)
    buffRow:SetSize(42, 19)
    buffRow:SetPoint("RIGHT", health, "LEFT", -4, 0)
    buffRow:Hide()
    local buffSamples = {
        { [[Interface\Icons\Spell_Holy_PowerWordShield]], { 0.35, 0.85, 1, 1 } },
        { [[Interface\Icons\Spell_Shadow_UnholyFrenzy]], { 1, 0.25, 0.2, 1 } },
    }
    for i = 1, 2 do
        local bf = CreateFrame("Frame", nil, buffRow)
        bf:SetSize(19, 19)
        bf:SetPoint("RIGHT", buffRow, "RIGHT", -(i - 1) * 21, 0)
        local bbg = bf:CreateTexture(nil, "BACKGROUND")
        bbg:SetTexture(WHITE)
        local bc = buffSamples[i][2]
        bbg:SetVertexColor(bc[1], bc[2], bc[3], bc[4])
        bbg:SetPoint("TOPLEFT", -1, 1)
        bbg:SetPoint("BOTTOMRIGHT", 1, -1)
        local btex = bf:CreateTexture(nil, "ARTWORK")
        btex:SetAllPoints(bf)
        btex:SetTexture(buffSamples[i][1])
        btex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end

    local castBar = CreateFrame("StatusBar", nil, plate)
    castBar:SetPoint("TOP", health, "BOTTOM", 0, -2)
    castBar:SetMinMaxValues(0, 100)
    castBar:SetValue(62)
    local cBg = castBar:CreateTexture(nil, "BACKGROUND")
    cBg:SetAllPoints(castBar)
    cBg:SetTexture(WHITE)
    cBg:SetVertexColor(0.16, 0.16, 0.16, 1)
    local cTop = CreateFrame("Frame", nil, castBar)
    cTop:SetAllPoints(castBar)
    cTop:SetFrameLevel((castBar:GetFrameLevel() or 2) + 3)
    local cBorder = makeBorder4(cTop, "BORDER")
    local cClassicRim = cTop:CreateTexture(nil, "BORDER")
    cClassicRim:SetTexture([[Interface\AddOns\ForeverUI\Art\Nameplates\PlateFrame]])
    cClassicRim:SetPoint("TOPLEFT", castBar, "TOPLEFT", -2, 2)
    cClassicRim:SetPoint("BOTTOMRIGHT", castBar, "BOTTOMRIGHT", 2, -2)
    cClassicRim:Hide()
    local cSpark = cTop:CreateTexture(nil, "OVERLAY")
    cSpark:SetTexture(THEME_ART .. "spark")
    cSpark:SetBlendMode("ADD")
    cSpark:SetWidth(10)
    local cIcon = cTop:CreateTexture(nil, "ARTWORK")
    cIcon:SetSize(14, 14)
    cIcon:SetPoint("RIGHT", castBar, "LEFT", -2, 0)
    cIcon:SetTexture([[Interface\Icons\Spell_Fire_FireBolt02]])
    cIcon:Hide()
    local cTick = cTop:CreateTexture(nil, "OVERLAY")
    cTick:SetTexture(WHITE)
    cTick:SetWidth(2)
    cTick:SetVertexColor(0.45, 1, 0.45, 0.95)
    local cName = cTop:CreateFontString(nil, "OVERLAY")
    cName:SetFont(FONT, 10, "OUTLINE")
    cName:SetText(L("Огненный шар", "Fireball"))
    local cTimer = cTop:CreateFontString(nil, "OVERLAY")
    cTimer:SetFont(FONT, 9, "OUTLINE")
    cTimer:SetText("1.4")
    local cTarget = cTop:CreateFontString(nil, "OVERLAY")
    cTarget:SetFont(FONT, 10, "OUTLINE")
    cTarget:SetText(L("Архимаг", "Archmage"))

    local auraRow = CreateFrame("Frame", nil, top)
    auraRow:SetSize(68, 19)
    auraRow:SetPoint("BOTTOMLEFT", health, "TOPLEFT", 0, 4)
    local auraIcons = {}
    local sampleIcons = { [[Interface\Icons\Spell_Shadow_ShadowWordPain]], [[Interface\Icons\Spell_Frost_FrostBolt02]], [[Interface\Icons\Spell_Fire_FlameBolt]] }
    for i = 1, 3 do
        local f = CreateFrame("Frame", nil, auraRow)
        f:SetSize(21, 19)
        f:SetPoint("LEFT", auraRow, "LEFT", (i - 1) * 22, 0)
        local abg = f:CreateTexture(nil, "BACKGROUND")
        abg:SetTexture(WHITE)
        abg:SetVertexColor(0, 0, 0, 1)
        abg:SetPoint("TOPLEFT", -1, 1)
        abg:SetPoint("BOTTOMRIGHT", 1, -1)
        local tex = f:CreateTexture(nil, "ARTWORK")
        tex:SetAllPoints(f)
        tex:SetTexture(sampleIcons[i])
        tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        local tm = f:CreateFontString(nil, "OVERLAY")
        tm:SetFont(FONT, 10, "OUTLINE")
        tm:SetPoint("CENTER", f, "CENTER", 0, 0)
        tm:SetText(i == 1 and "2.4" or tostring(6 + i * 3))
        if i == 1 then tm:SetTextColor(1, 0.25, 0.25) else tm:SetTextColor(1, 1, 1) end
        auraIcons[i] = f
    end

    -- Only the workshop owns drag handles. Comparison plates are read-only.
    if interactive then
        makePartHandle(top, "health"):SetAllPoints(health)
        makePartHandle(top, "name", {
            get = function() local u = getProfile().units[state.unit]; return u.name.anchor.x, u.name.anchor.y end,
            set = function(x, y) local u = getProfile().units[state.unit]; u.name.anchor.x, u.name.anchor.y = x, y end,
        }):SetAllPoints(nameText)
        makePartHandle(top, "healthText", {
            get = function() local u = getProfile().units[state.unit]; return u.healthText.anchor.x, u.healthText.anchor.y end,
            set = function(x, y) local u = getProfile().units[state.unit]; u.healthText.anchor.x, u.healthText.anchor.y = x, y end,
        }):SetAllPoints(hpText)
        makePartHandle(top, "level", {
            get = function() local u = getProfile().units[state.unit]; return u.level.anchor.x, u.level.anchor.y end,
            set = function(x, y) local u = getProfile().units[state.unit]; u.level.anchor.x, u.level.anchor.y = x, y end,
        }):SetAllPoints(lvlBox)
        makePartHandle(cTop, "cast"):SetAllPoints(castBar)
        makePartHandle(top, "raidMark", {
            get = function() local u = getProfile().units[state.unit]; return u.raidMark.anchor.x, u.raidMark.anchor.y end,
            set = function(x, y) local u = getProfile().units[state.unit]; u.raidMark.anchor.x, u.raidMark.anchor.y = x, y end,
        }):SetAllPoints(raidMark)
        makePartHandle(top, "auras"):SetAllPoints(auraRow)
    end

    return {
        room = room, plate = plate, health = health, hBg = hBg, grad = grad,
        targetOverlay = targetOverlay, targetGlow = targetGlow, focusTex = focusTex,
        classicRim = classicRim, pixelBorder = pixelBorder, roundRing = roundRing, execLine = execLine,
        leftMark = leftMark, rightMark = rightMark, nameText = nameText, guildText = guildText, hpText = hpText,
        lvlBox = lvlBox, lvlText = lvlText, raidMark = raidMark, classIcon = classIcon, execIcon = execIcon,
        typeIcon = typeIcon, eliteIcon = eliteIcon, factionIcon = factionIcon, combatIcon = combatIcon, pvpIcon = pvpIcon,
        groupIcon = groupIcon, serviceIcon = serviceIcon, petIcon = petIcon,
        threatText = threatText, creatureText = creatureText, drSlots = drSlots, buffRow = buffRow,
        castBar = castBar, cBg = cBg, cBorder = cBorder, cClassicRim = cClassicRim, cSpark = cSpark, cIcon = cIcon,
        cTick = cTick, cName = cName, cTimer = cTimer, cTarget = cTarget, auraRow = auraRow, auraIcons = auraIcons,
    }
end

local function renderPlate(previewScene, p, unit, pv, scenario)
    local u = p.units[unit] or p.units.enemynpc
    local st, ind = p.style or {}, p.indicators or {}
    local sample = scenario and state.sample
    local Data = getData()

    local Theme = ui.wfn and ui.wfn.Theme
    local setAnchor = Theme and Theme.SetAnchor

    local nameOnly = (u.mode == "nameonly")
    local w, h = u.healthWidth or 186, u.healthHeight or 17
    local scale
    if scenario then
        scale = math.min(1, (BODY_W / #SCENARIOS - 80) / w)
    else
        -- Reserve space above the bar for tall auras and a name above the plate.
        local above = h / 2 + 6
        if not nameOnly and pv.showDebuffs then above = above + (p.auras.height or 19) end
        if u.name.enabled and (u.name.anchor.side or 10) < 9 then
            above = above + (u.name.size or 12) + math.max(0, u.name.anchor.y or 0)
        end
        scale = math.min(1.15, (STAGE_H / 2 - 18) / above)
    end
    previewScene.plate:SetScale(scale)
    previewScene.plate:SetSize(w, h)
    previewScene.health:SetStatusBarTexture(st.barTexture or WHITE)

    local hr, hg, hb = 0.918, 0.129, 0.071
    if Theme and Theme.ResolveHealthColor then
        local friendly = unit == "friendlyplayer" or unit == "friendlynpc"
        local player = unit == "enemyplayer" or unit == "friendlyplayer"
        local class = unit == "friendlyplayer" and "PALADIN" or "MAGE"
        local view = sample or {}
        hr, hg, hb = Theme.ResolveHealthColor(view, nil, hr, hg, hb, friendly, player, class,
            scenario and scenario.threat, false, false, view.level or 80, 80, scenario and scenario.engaged)
    end
    previewScene.health:SetStatusBarColor(hr, hg, hb)
    previewScene.health:SetValue(pv.isExecute and 15 or 72)

    if nameOnly then
        previewScene.health:SetAlpha(0.15)
        previewScene.hBg:Hide()
        previewScene.classicRim:Hide()
        previewScene.targetOverlay:Hide()
        previewScene.targetGlow:Hide()
        previewScene.execLine:Hide()
        hideBorder4(previewScene.pixelBorder)
        if wfn.Theme and wfn.Theme.HideRing8 then wfn.Theme.HideRing8(previewScene.roundRing) end
    else
        previewScene.health:SetAlpha(1)
        local hbc = st.healthBgColor or { 0.17, 0.17, 0.17, 0.92 }
        previewScene.hBg:SetVertexColor(hbc[1] or 0.17, hbc[2] or 0.17, hbc[3] or 0.17, hbc[4] or 0.92)
        previewScene.hBg:Show()
        if st.gradient ~= false then
            local ga = st.gradientAlpha or 0.50
            if previewScene.grad.SetGradientAlpha then
                previewScene.grad:SetGradientAlpha("VERTICAL", 0, 0, 0, ga, 0, 0, 0, 0)
            end
            previewScene.grad:Show()
        else
            previewScene.grad:Hide()
        end
        local bc = st.borderColor or { 0, 0, 0, 1 }
        local bSize = st.borderSize or 1.5
        if pv.isTarget and ind.targetBorder and ind.targetBorder.enabled then
            bc, bSize = ind.targetBorder.color or bc, ind.targetBorder.size or bSize
        elseif pv.isFocus and ind.focusBorder and ind.focusBorder.enabled then
            bc, bSize = ind.focusBorder.color or bc, ind.focusBorder.size or bSize
        end
        if st.borderStyle == "pixel" then
            previewScene.classicRim:Hide()
            if wfn.Theme and wfn.Theme.HideRing8 then wfn.Theme.HideRing8(previewScene.roundRing) end
            showBorder4(previewScene.pixelBorder, previewScene.health, bSize, bc[1], bc[2], bc[3], bc[4] or 1)
        elseif st.borderStyle == "rounded" then
            previewScene.classicRim:Hide(); hideBorder4(previewScene.pixelBorder)
            local rad = (st.roundRadius == 3 and 3) or (st.roundRadius == 8 and 8) or 5
            if wfn.Theme and wfn.Theme.LayoutRing8 then
                wfn.Theme.LayoutRing8(previewScene.roundRing, previewScene.health, THEME_ART .. "round-ring-" .. rad .. "-2", 8, 2, bc[1], bc[2], bc[3], bc[4] or 1)
            end
        else
            hideBorder4(previewScene.pixelBorder)
            if wfn.Theme and wfn.Theme.HideRing8 then wfn.Theme.HideRing8(previewScene.roundRing) end
            previewScene.classicRim:SetVertexColor(1, pv.isTarget and 0.84 or 1, pv.isTarget and 0.30 or 1, 1)
            previewScene.classicRim:Show()
        end

        if st.borderStyle ~= "classic" and pv.isTarget and ind.targetOverlay and ind.targetOverlay.enabled then
            local oc = ind.targetOverlay.color or { 1, 1, 1, 0.14 }
            previewScene.targetOverlay:SetVertexColor(oc[1], oc[2], oc[3], oc[4] or 0.14)
            previewScene.targetOverlay:Show()
        else
            previewScene.targetOverlay:Hide()
        end
        if st.borderStyle ~= "classic" and pv.isTarget and ind.targetGlow and ind.targetGlow.enabled then
            local gc = ind.targetGlow.color or { 1, 0.78, 0.12, 0.55 }
            previewScene.targetGlow:SetTexture(THEME_ART .. "glow-round")
            previewScene.targetGlow:SetVertexColor(gc[1], gc[2], gc[3], gc[4] or 0.55)
            previewScene.targetGlow:ClearAllPoints()
            previewScene.targetGlow:SetPoint("TOPLEFT", previewScene.health, "TOPLEFT", -12, 7)
            previewScene.targetGlow:SetPoint("BOTTOMRIGHT", previewScene.health, "BOTTOMRIGHT", 12, -7)
            previewScene.targetGlow:Show()
        else
            previewScene.targetGlow:Hide()
        end
        if st.executeLine == true then
            local thr = st.executeThreshold or 20
            previewScene.execLine:ClearAllPoints()
            previewScene.execLine:SetPoint("LEFT", previewScene.health, "LEFT", (thr / 100) * w, 0)
            previewScene.execLine:SetHeight(h)
            if pv.isExecute then
                previewScene.execLine:SetVertexColor(1, 0.25, 0.25, 0.95)
            else
                previewScene.execLine:SetVertexColor(1, 1, 1, 0.55)
            end
            previewScene.execLine:Show()
        else
            previewScene.execLine:Hide()
        end
    end

    -- Focus overlay
    local fo = ind.focusOverlay
    if not nameOnly and pv.isFocus and fo and fo.enabled and Data then
        local sp = findByKey(Data.FOCUS_PATTERNS, fo.texture)
        if sp and sp.path then
            previewScene.focusTex:SetTexture(sp.path)
            previewScene.focusTex:SetVertexColor(fo.color[1], fo.color[2], fo.color[3], fo.color[4] or 0.55)
            previewScene.focusTex:Show()
        else previewScene.focusTex:Hide() end
    else previewScene.focusTex:Hide() end

    -- Target markers
    local tm = ind.targetMarker
    if not nameOnly and pv.isTarget and tm and tm.enabled and Data then
        local sp = findByKey(Data.TARGET_MARKERS, tm.style)
        if sp and sp.path then
            local sz, off = tm.size or 16, tm.offset or 2
            previewScene.leftMark:SetTexture(sp.path); previewScene.leftMark:SetSize(sz, sz)
            previewScene.leftMark:SetVertexColor(tm.color[1], tm.color[2], tm.color[3], 1)
            previewScene.leftMark:ClearAllPoints(); previewScene.leftMark:SetPoint("RIGHT", previewScene.health, "LEFT", -off, 0); previewScene.leftMark:Show()
            previewScene.rightMark:SetTexture(sp.path); previewScene.rightMark:SetSize(sz, sz)
            previewScene.rightMark:SetVertexColor(tm.color[1], tm.color[2], tm.color[3], 1)
            previewScene.rightMark:ClearAllPoints(); previewScene.rightMark:SetPoint("LEFT", previewScene.health, "RIGHT", off, 0); previewScene.rightMark:Show()
        else previewScene.leftMark:Hide(); previewScene.rightMark:Hide() end
    else previewScene.leftMark:Hide(); previewScene.rightMark:Hide() end

    -- Name, HP Text, Level, RaidMark
    local sampleName = sample and sample.name or unit == "enemynpc" and L("Страж Штормграда", "Stormwind Guard")
        or unit == "enemyplayer" and L("Архимаг", "Archmage")
        or unit == "friendlyplayer" and L("Паладин", "Paladin")
        or L("Торговец", "Merchant")
    if wfn.CutLetters and wfn.db and wfn.db.nameMaxLetters and wfn.db.nameMaxLetters > 0 then
        sampleName = wfn.CutLetters(sampleName, wfn.db.nameMaxLetters)
    end
    previewScene.nameText:SetFont(FONT, u.name.size or 12, "OUTLINE")
    previewScene.nameText:SetText(sampleName)
    if nameOnly then
        previewScene.nameText:ClearAllPoints()
        previewScene.nameText:SetPoint("CENTER", previewScene.health, "CENTER", 0, 0)
        if previewScene.nameText.SetJustifyH then previewScene.nameText:SetJustifyH("CENTER") end
    elseif setAnchor then
        setAnchor(previewScene.nameText, u.name.anchor, previewScene.health)
    else
        previewScene.nameText:ClearAllPoints()
        previewScene.nameText:SetPoint("BOTTOM", previewScene.health, "TOP", u.name.anchor.x or 0, u.name.anchor.y or 4)
    end
    W.SetVisible(previewScene.nameText, u.name.enabled ~= false)

    if previewScene.guildText then
        local showGuild = u.guild and u.guild.enabled and (nameOnly or not pv.isCasting)
        if showGuild then
            local gLabel = (unit == "friendlyplayer" or unit == "enemyplayer")
                and L("<Гильдия>", "<Guild>") or L("<Торговец товарами>", "<General Goods>")
            previewScene.guildText:SetFont(FONT, u.guild.size or 10, "OUTLINE")
            previewScene.guildText:SetText(gLabel)
            previewScene.guildText:ClearAllPoints()
            if nameOnly then
                previewScene.guildText:SetPoint("TOP", previewScene.nameText, "BOTTOM", 0, -1)
            else
                previewScene.guildText:SetPoint("TOP", previewScene.health, "BOTTOM", 0, -2)
            end
            previewScene.guildText:Show()
        else
            previewScene.guildText:Hide()
        end
    end

    if not nameOnly and u.healthText.enabled then
        local txt = pv.isExecute and "15%" or "72%"
        if u.healthText.showValue and u.healthText.showPercent then
            txt = pv.isExecute and "1.5k (15%)" or "7.2k (72%)"
        elseif u.healthText.showValue then
            txt = pv.isExecute and "1.5k" or "7.2k"
        end
        previewScene.hpText:SetFont(FONT, u.healthText.size or 12, "OUTLINE")
        previewScene.hpText:SetText(txt)
        if setAnchor then
            setAnchor(previewScene.hpText, u.healthText.anchor, previewScene.health)
        else
            previewScene.hpText:ClearAllPoints()
            previewScene.hpText:SetPoint("RIGHT", previewScene.health, "RIGHT", -4, 0)
        end
        previewScene.hpText:Show()
    else previewScene.hpText:Hide() end

    if not nameOnly and u.level.enabled then
        local lb = previewScene.lvlBox
        local shape = u.level.boxShape or "square"
        if u.level.box then
            local bw, bh = u.level.boxWidth or 22, u.level.boxHeight or 16
            if st.borderStyle == "classic" and shape == "square" then
                lb:SetSize(bw, bh)
                lb.bg:Hide(); lb.shapeOutline:Hide(); hideBorder4(lb.pixelEdges)
                lb.classicOut:Show(); lb.classicFill:Show()
                lb.classicRim:SetVertexColor(pv.isTarget and 1 or 1, pv.isTarget and 0.84 or 1, pv.isTarget and 0.30 or 1, 1)
                lb.classicRim:Show()
            elseif shape == "square" then
                lb:SetSize(bw, bh)
                lb.classicOut:Hide(); lb.classicFill:Hide(); lb.classicRim:Hide(); lb.shapeOutline:Hide()
                lb.bg:SetTexture(WHITE)
                lb.bg:SetVertexColor(0.10, 0.10, 0.12, 0.92)
                lb.bg:Show()
                showBorder4(lb.pixelEdges, lb, 1, 0, 0, 0, 1)
            else
                if shape == "circle" or shape == "hex" then
                    local s = math.max(bw, bh)
                    lb:SetSize(s, s)
                else
                    lb:SetSize(bw, bh)
                end
                lb.classicOut:Hide(); lb.classicFill:Hide(); lb.classicRim:Hide(); hideBorder4(lb.pixelEdges)
                local shapePath = WHITE
                if Data and Data.LEVEL_SHAPES then
                    for _, sh in ipairs(Data.LEVEL_SHAPES) do
                        if sh.key == shape and sh.path then shapePath = sh.path; break end
                    end
                end
                lb.shapeOutline:SetTexture(shapePath)
                if st.borderStyle == "classic" then
                    lb.shapeOutline:SetVertexColor(pv.isTarget and 1 or 0.72, pv.isTarget and 0.84 or 0.58, pv.isTarget and 0.30 or 0.34, 1)
                elseif pv.isTarget then
                    lb.shapeOutline:SetVertexColor(1, 0.804, 0, 1)
                else
                    lb.shapeOutline:SetVertexColor(0, 0, 0, 1)
                end
                lb.shapeOutline:Show()
                lb.bg:SetTexture(shapePath)
                lb.bg:SetVertexColor(0.12, 0.12, 0.15, 0.94)
                lb.bg:Show()
            end
        else
            lb.bg:Hide(); lb.shapeOutline:Hide(); hideBorder4(lb.pixelEdges)
            lb.classicOut:Hide(); lb.classicFill:Hide(); lb.classicRim:Hide()
            lb:SetSize(24, 14)
        end
        previewScene.lvlText:SetFont(FONT, u.level.size or 10, "OUTLINE")
        previewScene.lvlText:SetText(sample and sample.level == -1 and "??" or tostring(sample and sample.level or 80))
        if setAnchor then
            setAnchor(lb, u.level.anchor, previewScene.health)
        else
            lb:ClearAllPoints()
            lb:SetPoint("LEFT", previewScene.health, "RIGHT", 4, 0)
        end
        lb:Show()
    else previewScene.lvlBox:Hide() end

    if u.raidMark.enabled then
        previewScene.raidMark:SetSize(u.raidMark.size or 22, u.raidMark.size or 22)
        if setAnchor then
            setAnchor(previewScene.raidMark, u.raidMark.anchor, previewScene.health)
        else
            previewScene.raidMark:ClearAllPoints()
            previewScene.raidMark:SetPoint("BOTTOM", previewScene.health, "TOP", 0, 18)
        end
        previewScene.raidMark:Show()
    else previewScene.raidMark:Hide() end

    -- All 12 optional icons & indicators (always preview immediately when toggled)
    local function placePreviewIcon(tex, cfg, path, fallbackSide, fallbackX, fallbackY)
        if cfg and cfg.enabled and Data and path then
            tex:SetTexture(path)
            local sz = cfg.size or 16
            tex:SetSize(sz, sz)
            if setAnchor and cfg.anchor then
                setAnchor(tex, cfg.anchor, previewScene.health)
            else
                tex:ClearAllPoints()
                tex:SetPoint(fallbackSide or "RIGHT", previewScene.health, "LEFT", fallbackX or -4, fallbackY or 0)
            end
            tex:Show()
        else
            tex:Hide()
        end
    end

    local clsTex = Data and ((unit == "enemyplayer" or unit == "friendlyplayer") and Data.ICONS.class.MAGE or Data.ICONS.class.WARRIOR)
    placePreviewIcon(previewScene.classIcon, u.classIcon, clsTex, "RIGHT", -4, 0)
    placePreviewIcon(previewScene.typeIcon, u.typeIcon, Data and Data.ICONS.type[sample and sample.key or "caster"], "RIGHT", -4, 0)
    if u.eliteIcon and u.eliteIcon.enabled and (not sample or sample.classification) then
        local esz = u.eliteIcon.size or 22
        previewScene.eliteIcon:SetTexture((Data and Data.ICONS.elite and Data.ICONS.elite.gold) or (THEME_ART .. "elite-gold"))
        previewScene.eliteIcon:SetSize(esz, esz)
        previewScene.eliteIcon:SetVertexColor(1, 1, 1, 1)
        if u.eliteIcon.flip then
            previewScene.eliteIcon:SetTexCoord(1, 0, 0, 1)
        else
            previewScene.eliteIcon:SetTexCoord(0, 1, 0, 1)
        end
        local useLvlBox = u.level and u.level.enabled and u.level.box and previewScene.lvlBox and previewScene.lvlBox:IsShown()
        local eliteAnchorTo = useLvlBox and previewScene.lvlBox or previewScene.health
        if Theme and Theme.AnchorElite then
            Theme.AnchorElite(previewScene.eliteIcon, u.eliteIcon.anchor, previewScene.health, useLvlBox and previewScene.lvlBox)
        elseif setAnchor and u.eliteIcon.anchor then
            setAnchor(previewScene.eliteIcon, u.eliteIcon.anchor, eliteAnchorTo)
        else
            previewScene.eliteIcon:ClearAllPoints(); previewScene.eliteIcon:SetPoint("CENTER", eliteAnchorTo, "TOPRIGHT", 0, 0)
        end
        previewScene.eliteIcon:Show()
    else previewScene.eliteIcon:Hide() end
    if u.executeIcon and u.executeIcon.enabled then
        previewScene.execIcon:SetSize(u.executeIcon.size or 18, u.executeIcon.size or 18)
        previewScene.execIcon:SetAlpha(pv.isExecute and 1 or 0.85)
        if setAnchor and u.executeIcon.anchor then
            setAnchor(previewScene.execIcon, u.executeIcon.anchor, previewScene.health)
        else
            previewScene.execIcon:ClearAllPoints(); previewScene.execIcon:SetPoint("LEFT", previewScene.health, "RIGHT", 6, 0)
        end
        previewScene.execIcon:Show()
    else previewScene.execIcon:Hide() end
    placePreviewIcon(previewScene.factionIcon, u.factionIcon, Data and Data.ICONS.faction.Horde, "RIGHT", -24, 0)
    placePreviewIcon(previewScene.combatIcon, (not scenario or scenario.engaged) and u.combatIcon, Data and Data.ICONS.misc.combat, "LEFT", 4, 0)
    placePreviewIcon(previewScene.pvpIcon, u.pvpIcon, Data and Data.ICONS.misc.pvpIcon, "LEFT", 22, 0)
    if nameOnly and u.groupIcon and u.groupIcon.enabled and Data and Data.ICONS and Data.ICONS.social then
        local gsz = u.groupIcon.size or 14
        previewScene.groupIcon:SetTexture(Data.ICONS.social.group)
        previewScene.groupIcon:SetSize(gsz, gsz)
        local tw = (previewScene.nameText and previewScene.nameText.GetStringWidth and previewScene.nameText:GetStringWidth()) or 0
        previewScene.groupIcon:ClearAllPoints()
        if tw > 0 then
            previewScene.groupIcon:SetPoint("RIGHT", previewScene.nameText, "CENTER", -(tw / 2) - 4, 0)
        else
            previewScene.groupIcon:SetPoint("RIGHT", previewScene.nameText, "LEFT", -4, 0)
        end
        previewScene.groupIcon:Show()
    else
        placePreviewIcon(previewScene.groupIcon, u.groupIcon, Data and Data.ICONS.social.group, "BOTTOMLEFT", 0, 2)
    end
    placePreviewIcon(previewScene.serviceIcon, u.serviceIcon, Data and Data.ICONS.service.vendor, "BOTTOM", 0, 16)
    placePreviewIcon(previewScene.petIcon, u.petTarget, Data and Data.ICONS.pet[(u.petTarget and u.petTarget.style) or "a"], "BOTTOM", 0, 16)

    if u.threatText and u.threatText.enabled and (not scenario or scenario.engaged) then
        previewScene.threatText:SetText(scenario and scenario.threat == 0 and "0%" or "110%")
        previewScene.threatText:SetFont(FONT, u.threatText.size or 10, "OUTLINE")
        if setAnchor and u.threatText.anchor then
            setAnchor(previewScene.threatText, u.threatText.anchor, previewScene.health)
        else
            previewScene.threatText:ClearAllPoints(); previewScene.threatText:SetPoint("BOTTOMRIGHT", previewScene.health, "TOPRIGHT", -24, 4)
        end
        previewScene.threatText:Show()
    else previewScene.threatText:Hide() end

    if u.creatureType and u.creatureType.enabled then
        previewScene.creatureText:SetFont(FONT, u.creatureType.size or 10, "OUTLINE")
        if setAnchor and u.creatureType.anchor then
            setAnchor(previewScene.creatureText, u.creatureType.anchor, previewScene.health)
        else
            previewScene.creatureText:ClearAllPoints(); previewScene.creatureText:SetPoint("TOP", previewScene.health, "BOTTOM", 0, -14)
        end
        previewScene.creatureText:Show()
    else previewScene.creatureText:Hide() end

    if u.dr and u.dr.enabled and previewScene.drSlots then
        local sz, sp = u.dr.size or 20, u.dr.spacing or 2
        for i, slot in ipairs(previewScene.drSlots) do
            slot:SetSize(sz, sz)
            slot:ClearAllPoints()
            slot:SetPoint("RIGHT", previewScene.health, "LEFT", -6 - (i - 1) * (sz + sp), 0)
            slot:Show()
        end
    elseif previewScene.drSlots then
        for _, slot in ipairs(previewScene.drSlots) do slot:Hide() end
    end

    W.SetVisible(previewScene.buffRow, not nameOnly and p.auras and p.auras.buffs)

    -- Castbar
    if not nameOnly and pv.isCasting then
        local cw, ch = u.castWidth or 186, u.castHeight or 10
        previewScene.castBar:SetSize(cw, ch)
        previewScene.castBar:ClearAllPoints()
        previewScene.castBar:SetPoint("TOP", previewScene.health, "BOTTOM", u.castOffsetX or 0, u.castOffsetY or -2)
        previewScene.castBar:SetStatusBarTexture(st.castTexture or WHITE)
        previewScene.castBar:SetStatusBarColor(1, 0.729, 0)
        local cbc = st.castBgColor or { 0.16, 0.16, 0.16, 1 }
        previewScene.cBg:SetVertexColor(cbc[1], cbc[2], cbc[3], cbc[4] or 1)
        if pv.kickOnCD then
            if st.borderStyle == "classic" then
                hideBorder4(previewScene.cBorder)
                previewScene.cClassicRim:Show()
            else
                previewScene.cClassicRim:Hide()
                showBorder4(previewScene.cBorder, previewScene.castBar, st.castBorderSize or 1, 0, 0, 0, 1)
            end
            previewScene.cTick:ClearAllPoints()
            previewScene.cTick:SetPoint("LEFT", previewScene.castBar, "LEFT", cw * 0.72, 0)
            previewScene.cTick:SetHeight(ch)
            previewScene.cTick:Show()
        else
            previewScene.cClassicRim:Hide()
            previewScene.cTick:Hide()
            showBorder4(previewScene.cBorder, previewScene.castBar, 1.5, 0.118, 1, 0, 1)
        end
        if st.castSpark ~= false then
            previewScene.cSpark:ClearAllPoints()
            previewScene.cSpark:SetPoint("CENTER", previewScene.castBar, "LEFT", cw * 0.62, 0)
            previewScene.cSpark:SetHeight(ch * 1.8)
            previewScene.cSpark:Show()
        else
            previewScene.cSpark:Hide()
        end
        W.SetVisible(previewScene.cIcon, st.castShowIcon)
        previewScene.cName:SetFont(FONT, (u.castName and u.castName.size) or 10, "OUTLINE")
        if setAnchor and u.castName and u.castName.anchor then
            setAnchor(previewScene.cName, u.castName.anchor, previewScene.castBar)
        end
        previewScene.cTimer:SetFont(FONT, (u.castTimer and u.castTimer.size) or 9, "OUTLINE")
        if setAnchor and u.castTimer and u.castTimer.anchor then
            setAnchor(previewScene.cTimer, u.castTimer.anchor, previewScene.castBar)
        end
        W.SetVisible(previewScene.cTimer, u.castTimer.enabled ~= false)
        previewScene.cTarget:SetFont(FONT, (u.castTarget and u.castTarget.size) or 10, "OUTLINE")
        if setAnchor and u.castTarget and u.castTarget.anchor then
            setAnchor(previewScene.cTarget, u.castTarget.anchor, previewScene.castBar)
        end
        W.SetVisible(previewScene.cTarget, u.castTarget and u.castTarget.enabled ~= false)
        previewScene.castBar:Show()
    else
        previewScene.castBar:Hide()
    end

    local aw = (p.auras and p.auras.width) or 21
    local ah = (p.auras and p.auras.height) or 19
    local agap = 2
    if previewScene.auraIcons then
        previewScene.auraRow:SetSize(3 * aw + 2 * agap, ah)
        for i, af in ipairs(previewScene.auraIcons) do
            af:SetSize(aw, ah)
            af:ClearAllPoints()
            af:SetPoint("LEFT", previewScene.auraRow, "LEFT", (i - 1) * (aw + agap), 0)
        end
    end
    previewScene.auraRow:ClearAllPoints()
    if (u.name.anchor and (u.name.anchor.side or 10) >= 9) or u.name.enabled == false then
        previewScene.auraRow:SetPoint("BOTTOMLEFT", previewScene.health, "TOPLEFT", 0, 4)
    else
        previewScene.auraRow:SetPoint("BOTTOMLEFT", previewScene.nameText, "TOPLEFT", 0, 4)
    end
    W.SetVisible(previewScene.auraRow, not nameOnly and pv.showDebuffs)

    -- Collision avoidance in preview: static icons stay fixed, dynamic icons shift outward
    if Theme and Theme.ResolveIconCollisions and not nameOnly then
        local ps = previewScene
        local pvItems = {}
        local function addPv(reg, anchor, dynamic, pw, ph)
            if reg and anchor and reg:IsShown() then
                pvItems[#pvItems + 1] = { region = reg, anchor = anchor, dynamic = dynamic, w = pw, h = ph }
            end
        end
        local nameSide = u.name and u.name.anchor and u.name.anchor.side or 10
        local nameAbove = u.name and u.name.enabled ~= false and nameSide < 9
        if nameAbove and ps.nameText and ps.nameText:IsShown() then
            addPv(ps.nameText, u.name.anchor, false, w * 0.65, (u.name.size or 12) + 2)
        end
        if ps.auraRow and ps.auraRow:IsShown() then
            local auraY = nameAbove and ((u.name.anchor.y or 3) + (u.name.size or 12) + 6) or 4
            addPv(ps.auraRow, { side = 1, x = 0, y = auraY }, false, 3 * aw + 2 * agap, ah)
        end
        addPv(ps.lvlBox, u.level and u.level.anchor, false, ps.lvlBox:GetWidth(), ps.lvlBox:GetHeight())
        addPv(ps.raidMark, u.raidMark and u.raidMark.anchor, false)
        addPv(ps.classIcon, u.classIcon and u.classIcon.anchor, false)
        addPv(ps.typeIcon, u.typeIcon and u.typeIcon.anchor, false)
        if u.eliteIcon then
            local esz = u.eliteIcon.size or 22
            addPv(ps.eliteIcon, u.eliteIcon.anchor, false, esz, esz)
        end
        addPv(ps.factionIcon, u.factionIcon and u.factionIcon.anchor, false)
        addPv(ps.groupIcon, u.groupIcon and u.groupIcon.anchor, false)
        addPv(ps.creatureText, u.creatureType and u.creatureType.anchor, false)
        if tm and tm.enabled then
            local off = tm.offset or 2
            local msz = tm.size or 16
            addPv(ps.leftMark, { side = 2, x = -off, y = 0 }, true, msz, msz)
            addPv(ps.rightMark, { side = 6, x = off, y = 0 }, true, msz, msz)
        end
        addPv(ps.execIcon, u.executeIcon and u.executeIcon.anchor, true)
        addPv(ps.serviceIcon, u.serviceIcon and u.serviceIcon.anchor, true)
        addPv(ps.combatIcon, u.combatIcon and u.combatIcon.anchor, true)
        addPv(ps.pvpIcon, u.pvpIcon and u.pvpIcon.anchor, true)
        addPv(ps.petIcon, u.petTarget and u.petTarget.anchor, true)
        addPv(ps.threatText, u.threatText and u.threatText.anchor, true, 30, 12)
        if u.dr and ps.drSlots then
            local dAnchor = u.dr.anchor or { side = 2, x = -6, y = 0 }
            for _, slot in ipairs(ps.drSlots) do
                addPv(slot, dAnchor, true, u.dr.size or 20, u.dr.size or 20)
            end
        end
        addPv(ps.buffRow, { side = 2, x = -4, y = 0 }, true, 42, 19)
        Theme.ResolveIconCollisions(pvItems, ps.health, w, h, 2)
    end

end

function Designer.RefreshPreview()
    if not previewScene or not win or not win:IsShown() then return end
    local p = getProfile()
    if not p then return end
    if state.tab == "colors" then
        for i, scene in ipairs(comparisons) do
            renderPlate(scene, p, "enemynpc", {}, SCENARIOS[i])
        end
        return
    end
    if state.tab ~= "designer" then return end
    renderPlate(previewScene, p, state.unit, state.preview)
    -- Hidden regions can still have a hit rectangle when anchored with SetAllPoints.
    W.SetVisible(partHandles.name, previewScene.nameText:IsShown())
    W.SetVisible(partHandles.healthText, previewScene.hpText:IsShown())
    W.SetVisible(partHandles.level, previewScene.lvlBox:IsShown())
    W.SetVisible(partHandles.raidMark, previewScene.raidMark:IsShown())
    W.SetVisible(partHandles.auras, previewScene.auraRow:IsShown())
    -- Selection highlight on handles (outward offset so it never covers the plate border)
    for k, btn in pairs(partHandles) do
        if k == state.selectedPart then
            showBorder4(btn.sel, btn, 1, 1, 0.77, 0.36, 0.80, 5)
        else
            hideBorder4(btn.sel)
        end
    end
end

-- ---------------------------------------------------------------------------
-- Right Inspector (Contextual Controls for Selected Part)
-- ---------------------------------------------------------------------------

function Designer.RebuildInspector()
    if not inspectorChild then return end
    local p = getProfile()
    if not p then return end
    local u = p.units[state.unit] or p.units.enemynpc
    local st, ind = p.style, p.indicators
    local Data = getData()
    local part = state.selectedPart
    -- Re-entering the workshop should keep the scroll position but never retain a previous preset.
    if inspectorChild.unitConfig == u and inspectorChild.part == part
        and inspectorChild.styleConfig == st and inspectorChild.indicators == ind then
        inspectorChild.refreshRows()
        W.Redraw(inspectorScroll)
        return
    end
    clearChildren(inspectorChild)
    inspectorChild.unitConfig, inspectorChild.part = u, part
    inspectorChild.styleConfig, inspectorChild.indicators = st, ind
    local partInfo = findByKey(PARTS, part)
    local defs = { { kind = "header", label = (partInfo and partInfo.label or part) } }

    local anchorValues = {}
    for idx = 1, 13 do
        local s = Data.ANCHOR_SIDES and Data.ANCHOR_SIDES[idx]
        if s then anchorValues[#anchorValues + 1] = { idx, s[3] } end
    end

    if part == "health" then
        defs[#defs + 1] = { kind = "toggle", label = L("Показывать полосу здоровья", "Show health bar"),
            get = function() return u.mode ~= "nameonly" end,
            set = function(v) u.mode = v and "full" or "nameonly" end, default = (state.unit == "enemynpc" or state.unit == "enemyplayer") }
        defs[#defs + 1] = { kind = "range", label = L("Ширина полосы", "Health width"), min = 60, max = 260, step = 1,
            get = function() return u.healthWidth end, set = function(v) u.healthWidth = v end, default = 186 }
        defs[#defs + 1] = { kind = "range", label = L("Высота полосы", "Health height"), min = 6, max = 36, step = 1,
            get = function() return u.healthHeight end, set = function(v) u.healthHeight = v end, default = 17 }
        defs[#defs + 1] = { kind = "toggle", label = L("Цвет класса", "Use class color"),
            get = function() return u.useClassColor end, set = function(v) u.useClassColor = v end, default = true }
        defs[#defs + 1] = { kind = "select", label = L("Стиль оправы", "Border style"), values = catalogValues(Data.BORDER_STYLES),
            get = function() return st.borderStyle end, set = function(v) st.borderStyle = v end, default = "pixel" }
        defs[#defs + 1] = { kind = "color", label = L("Цвет рамки", "Border color"),
            get = function() return st.borderColor end, set = function(v) st.borderColor = v end }
        defs[#defs + 1] = { kind = "select", label = L("Текстура полосы", "Bar texture"), values = textureValues(Data.BAR_TEXTURES),
            get = function() return st.barTextureKey or "Solid" end,
            set = function(v) st.barTextureKey = v; local item = findByKey(Data.BAR_TEXTURES, v); if item then st.barTexture = item.path end end }
        defs[#defs + 1] = { kind = "toggle", label = L("Линия добивания (20%)", "Execute line (20%)"),
            get = function() return st.executeLine == true end, set = function(v) st.executeLine = v end, default = false }
        defs[#defs + 1] = { kind = "toggle", label = L("Полоса ресурса / энергии", "Energy / Power bar"),
            get = function() return u.energy.enabled end, set = function(v) u.energy.enabled = v end, default = false }
        defs[#defs + 1] = { kind = "range", label = L("Высота полосы ресурса", "Power bar height"), min = 2, max = 12, step = 1,
            get = function() return u.energy.height end, set = function(v) u.energy.height = v end, default = 4 }
    elseif part == "name" then
        defs[#defs + 1] = { kind = "toggle", label = L("Показывать имя", "Show name"),
            get = function() return u.name.enabled end, set = function(v) u.name.enabled = v end, default = true }
        defs[#defs + 1] = { kind = "select", label = L("Привязка", "Anchor"), values = anchorValues,
            get = function() return u.name.anchor.side or 10 end, set = function(v) u.name.anchor.side = v end, default = 10 }
        defs[#defs + 1] = { kind = "range", label = L("Размер шрифта", "Font size"), min = 8, max = 28, step = 1,
            get = function() return u.name.size end, set = function(v) u.name.size = v end, default = 12 }
        defs[#defs + 1] = { kind = "range", label = L("Букв в имени (0 = все)", "Name letters (0 = all)"), min = 0, max = 40, step = 1,
            get = function() return (wfn.db and wfn.db.nameMaxLetters) or 0 end,
            set = function(v) if wfn.db then wfn.db.nameMaxLetters = v end end, default = 16 }
        defs[#defs + 1] = { kind = "toggle", label = L("Показывать гильдию / титул", "Show guild / title"),
            get = function() return u.guild and u.guild.enabled end,
            set = function(v) u.guild = u.guild or { size = 10, anchor = { side = 4, x = 0, y = -2 } }; u.guild.enabled = v end, default = true }
        defs[#defs + 1] = { kind = "range", label = L("Размер шрифта гильдии / титула", "Guild / title font size"), min = 6, max = 22, step = 1,
            get = function() return (u.guild and u.guild.size) or 10 end,
            set = function(v) u.guild = u.guild or { enabled = true, anchor = { side = 4, x = 0, y = -2 } }; u.guild.size = v end, default = 10 }
        defs[#defs + 1] = { kind = "range", label = L("Смещение X", "Offset X"), min = -80, max = 80, step = 1,
            get = function() return u.name.anchor.x end, set = function(v) u.name.anchor.x = v end, default = 4 }
        defs[#defs + 1] = { kind = "range", label = L("Смещение Y", "Offset Y"), min = -40, max = 40, step = 1,
            get = function() return u.name.anchor.y end, set = function(v) u.name.anchor.y = v end, default = 0 }
    elseif part == "healthText" then
        defs[#defs + 1] = { kind = "toggle", label = L("Показывать текст ХП", "Show health text"),
            get = function() return u.healthText.enabled end, set = function(v) u.healthText.enabled = v end, default = true }
        defs[#defs + 1] = { kind = "select", label = L("Привязка", "Anchor"), values = anchorValues,
            get = function() return u.healthText.anchor.side or 11 end, set = function(v) u.healthText.anchor.side = v end, default = 11 }
        defs[#defs + 1] = { kind = "toggle", label = L("Показывать %", "Show %"),
            get = function() return u.healthText.showPercent end, set = function(v) u.healthText.showPercent = v end, default = true }
        defs[#defs + 1] = { kind = "toggle", label = L("Показывать число", "Show value"),
            get = function() return u.healthText.showValue end, set = function(v) u.healthText.showValue = v end, default = false }
        defs[#defs + 1] = { kind = "color", label = L("Цвет текста", "Text color"),
            get = function() return u.healthText.color end, set = function(v) u.healthText.color = v end }
    elseif part == "level" then
        defs[#defs + 1] = { kind = "toggle", label = L("Показывать уровень", "Show level"),
            get = function() return u.level.enabled end, set = function(v) u.level.enabled = v end, default = false }
        defs[#defs + 1] = { kind = "select", label = L("Привязка", "Anchor"), values = anchorValues,
            get = function() return u.level.anchor.side or 6 end, set = function(v) u.level.anchor.side = v end, default = 6 }
        defs[#defs + 1] = { kind = "toggle", label = L("Бокс уровня", "Level box"),
            get = function() return u.level.box end, set = function(v) u.level.box = v end, default = false }
        defs[#defs + 1] = { kind = "select", label = L("Форма бокса", "Box shape"), values = catalogValues(Data.LEVEL_SHAPES),
            get = function() return u.level.boxShape end, set = function(v) u.level.boxShape = v end, default = "square" }
    elseif part == "cast" then
        defs[#defs + 1] = { kind = "range", label = L("Ширина полосы каста", "Cast width"), min = 60, max = 260, step = 1,
            get = function() return u.castWidth end, set = function(v) u.castWidth = v end, default = 186 }
        defs[#defs + 1] = { kind = "range", label = L("Высота полосы каста", "Cast height"), min = 6, max = 32, step = 1,
            get = function() return u.castHeight end, set = function(v) u.castHeight = v end, default = 10 }
        defs[#defs + 1] = { kind = "toggle", label = L("Иконка заклинания", "Spell icon"),
            get = function() return st.castShowIcon end, set = function(v) st.castShowIcon = v end, default = false }
        defs[#defs + 1] = { kind = "toggle", label = L("Таймер каста", "Cast timer"),
            get = function() return u.castTimer.enabled end, set = function(v) u.castTimer.enabled = v end, default = true }
        defs[#defs + 1] = { kind = "toggle", label = L("Цель каста", "Cast target"),
            get = function() return u.castTarget.enabled end, set = function(v) u.castTarget.enabled = v end, default = true }
        defs[#defs + 1] = { kind = "toggle", label = L("Предупреждение «НА ТЕБЕ!»", "Cast on you warning"),
            get = function() return u.castOnYou.enabled end, set = function(v) u.castOnYou.enabled = v end, default = false }
    elseif part == "targetMarker" then
        defs[#defs + 1] = { kind = "toggle", label = L("Свечение цели", "Target glow"),
            get = function() return ind.targetGlow and ind.targetGlow.enabled end, set = function(v) ind.targetGlow.enabled = v end, default = true }
        defs[#defs + 1] = { kind = "toggle", label = L("Подсветка полосы цели", "Target bar overlay"),
            get = function() return ind.targetOverlay and ind.targetOverlay.enabled end, set = function(v) ind.targetOverlay.enabled = v end, default = true }
        defs[#defs + 1] = { kind = "toggle", label = L("Указатели по бокам цели", "Target side markers"),
            get = function() return ind.targetMarker.enabled end, set = function(v) ind.targetMarker.enabled = v end, default = false }
        defs[#defs + 1] = { kind = "select", label = L("Стиль указателя", "Marker style"), values = catalogValues(Data.TARGET_MARKERS),
            get = function() return ind.targetMarker.style end, set = function(v) ind.targetMarker.style = v end, default = "chevron" }
        defs[#defs + 1] = { kind = "range", label = L("Размер указателя", "Marker size"), min = 8, max = 36, step = 1,
            get = function() return ind.targetMarker.size end, set = function(v) ind.targetMarker.size = v end, default = 15 }
        defs[#defs + 1] = { kind = "color", label = L("Цвет указателя", "Marker color"),
            get = function() return ind.targetMarker.color end, set = function(v) ind.targetMarker.color = v end }
    elseif part == "focusOverlay" then
        defs[#defs + 1] = { kind = "toggle", label = L("Паттерн поверх фокуса", "Focus pattern overlay"),
            get = function() return ind.focusOverlay.enabled end, set = function(v) ind.focusOverlay.enabled = v end, default = false }
        defs[#defs + 1] = { kind = "select", label = L("Текстура фокуса", "Focus pattern"), values = catalogValues(Data.FOCUS_PATTERNS),
            get = function() return ind.focusOverlay.texture end, set = function(v) ind.focusOverlay.texture = v end, default = "stripes" }
        defs[#defs + 1] = { kind = "color", label = L("Цвет фокуса", "Focus color"), alpha = true,
            get = function() return ind.focusOverlay.color end, set = function(v) ind.focusOverlay.color = v end }
    elseif part == "raidMark" then
        defs[#defs + 1] = { kind = "toggle", label = L("Метка рейда", "Raid mark"),
            get = function() return u.raidMark.enabled end, set = function(v) u.raidMark.enabled = v end, default = true }
        defs[#defs + 1] = { kind = "select", label = L("Привязка", "Anchor"), values = anchorValues,
            get = function() return (u.raidMark.anchor and u.raidMark.anchor.side) or 7 end,
            set = function(v) u.raidMark.anchor = u.raidMark.anchor or {}; u.raidMark.anchor.side = v end, default = 7 }
        defs[#defs + 1] = { kind = "range", label = L("Размер метки", "Mark size"), min = 12, max = 40, step = 1,
            get = function() return u.raidMark.size end, set = function(v) u.raidMark.size = v end, default = 20 }
        defs[#defs + 1] = { kind = "range", label = L("Смещение X", "Offset X"), min = -80, max = 80, step = 1,
            get = function() return (u.raidMark.anchor and u.raidMark.anchor.x) or 0 end,
            set = function(v) u.raidMark.anchor = u.raidMark.anchor or {}; u.raidMark.anchor.x = v end, default = 0 }
        defs[#defs + 1] = { kind = "range", label = L("Смещение Y", "Offset Y"), min = -40, max = 40, step = 1,
            get = function() return (u.raidMark.anchor and u.raidMark.anchor.y) or 4 end,
            set = function(v) u.raidMark.anchor = u.raidMark.anchor or {}; u.raidMark.anchor.y = v end, default = 4 }
    elseif part == "icons" then
        defs[#defs + 1] = { kind = "toggle", label = L("Иконка класса", "Class icon"),
            get = function() return u.classIcon.enabled end, set = function(v) u.classIcon.enabled = v end, default = false }
        defs[#defs + 1] = { kind = "toggle", label = L("Иконка типа моба", "Unit type icon"),
            get = function() return u.typeIcon.enabled end, set = function(v) u.typeIcon.enabled = v end, default = false }
        defs[#defs + 1] = { kind = "toggle", label = L("Иконка элиты / редкого (дракон)", "Elite / Rare icon (dragon)"),
            get = function() return u.eliteIcon.enabled end, set = function(v) u.eliteIcon.enabled = v end, default = false }
        defs[#defs + 1] = { kind = "toggle", label = L("Отразить дракона элиты", "Flip elite dragon"),
            get = function() return u.eliteIcon.flip == true end, set = function(v) u.eliteIcon.flip = v end, default = false }
        defs[#defs + 1] = { kind = "range", label = L("Размер дракона элиты", "Elite dragon size"), min = 12, max = 48, step = 1,
            get = function() return u.eliteIcon.size or 22 end, set = function(v) u.eliteIcon.size = v end, default = 22 }
        defs[#defs + 1] = { kind = "select", label = L("Привязка дракона", "Dragon anchor"), values = anchorValues,
            get = function() return (u.eliteIcon.anchor and u.eliteIcon.anchor.side) or 7 end,
            set = function(v) u.eliteIcon.anchor = u.eliteIcon.anchor or {}; u.eliteIcon.anchor.side = v end, default = 7 }
        defs[#defs + 1] = { kind = "range", label = L("Дракон X", "Dragon X"), min = -80, max = 80, step = 1,
            get = function() return (u.eliteIcon.anchor and u.eliteIcon.anchor.x) or 11 end,
            set = function(v) u.eliteIcon.anchor = u.eliteIcon.anchor or {}; u.eliteIcon.anchor.x = v end, default = 11 }
        defs[#defs + 1] = { kind = "range", label = L("Дракон Y", "Dragon Y"), min = -40, max = 40, step = 1,
            get = function() return (u.eliteIcon.anchor and u.eliteIcon.anchor.y) or -11 end,
            set = function(v) u.eliteIcon.anchor = u.eliteIcon.anchor or {}; u.eliteIcon.anchor.y = v end, default = -11 }
        defs[#defs + 1] = { kind = "toggle", label = L("Иконка добивания", "Execute icon"),
            get = function() return u.executeIcon.enabled end, set = function(v) u.executeIcon.enabled = v end, default = false }
        defs[#defs + 1] = { kind = "range", label = L("Порог добивания (%)", "Execute threshold (%)"), min = 5, max = 35, step = 1,
            get = function() return u.executeIcon.threshold end, set = function(v) u.executeIcon.threshold = v end, default = 20 }
        defs[#defs + 1] = { kind = "toggle", label = L("Иконка фракции", "Faction icon"),
            get = function() return u.factionIcon.enabled end, set = function(v) u.factionIcon.enabled = v end, default = false }
        defs[#defs + 1] = { kind = "toggle", label = L("Иконка боя", "Combat icon"),
            get = function() return u.combatIcon.enabled end, set = function(v) u.combatIcon.enabled = v end, default = false }
        defs[#defs + 1] = { kind = "toggle", label = L("Иконка PvP", "PvP icon"),
            get = function() return u.pvpIcon.enabled end, set = function(v) u.pvpIcon.enabled = v end, default = false }
        defs[#defs + 1] = { kind = "toggle", label = L("Иконка группы / гильдии", "Group / Guild icon"),
            get = function() return u.groupIcon.enabled end, set = function(v) u.groupIcon.enabled = v end, default = state.unit == "friendlyplayer" }
        defs[#defs + 1] = { kind = "toggle", label = L("Иконка сервиса NPC", "NPC service icon"),
            get = function() return u.serviceIcon.enabled end, set = function(v) u.serviceIcon.enabled = v end, default = false }
        defs[#defs + 1] = { kind = "toggle", label = L("Метка цели питомца", "Pet target mark"),
            get = function() return u.petTarget.enabled end, set = function(v) u.petTarget.enabled = v end, default = false }
        defs[#defs + 1] = { kind = "toggle", label = L("% угрозы", "Threat %"),
            get = function() return u.threatText.enabled end, set = function(v) u.threatText.enabled = v end, default = false }
        defs[#defs + 1] = { kind = "toggle", label = L("Тип существа", "Creature type"),
            get = function() return u.creatureType.enabled end, set = function(v) u.creatureType.enabled = v end, default = false }
        defs[#defs + 1] = { kind = "toggle", label = L("DR-трекер в PvP", "PvP DR tracker"),
            get = function() return u.dr.enabled end, set = function(v) u.dr.enabled = v end, default = false }
    elseif part == "auras" then
        defs[#defs + 1] = { kind = "range", label = L("Ширина иконки дебаффа", "Debuff icon width"), min = 12, max = 44, step = 1,
            get = function() return p.auras.width or 21 end, set = function(v) p.auras.width = v end, default = 21 }
        defs[#defs + 1] = { kind = "range", label = L("Высота иконки дебаффа", "Debuff icon height"), min = 12, max = 44, step = 1,
            get = function() return p.auras.height or 19 end, set = function(v) p.auras.height = v end, default = 19 }
        defs[#defs + 1] = { kind = "range", label = L("Порог пандемика (%)", "Pandemic threshold (%)"), min = 10, max = 50, step = 1,
            get = function() return p.auras.pandemicThreshold end, set = function(v) p.auras.pandemicThreshold = v end, default = 30 }
        defs[#defs + 1] = { kind = "color", label = L("Цвет пандемика", "Pandemic color"),
            get = function() return p.auras.pandemicColor end, set = function(v) p.auras.pandemicColor = v end }
    end

    local totalH = buildRows(inspectorChild, inspectorChild:GetWidth(), defs)
    if inspectorScroll then
        inspectorScroll:SetContentHeight(totalH)
        inspectorScroll:ScrollTo(0)
        inspectorScroll:Update()
        W.Redraw(inspectorScroll)
    end
end

-- ---------------------------------------------------------------------------
-- Tab Page Builders
-- ---------------------------------------------------------------------------

local function syncActiveButtons()
    local p = getProfile()
    local activePreset = (p and p.preset) or "modern"
    for k, b in pairs(tabButtons) do
        if b.SetActive then b:SetActive(k == state.tab) end
    end
    if unitPicker then
        W.SetVisible(unitPicker, state.tab == "designer")
        unitPicker:SetText(findByKey(getData().UNIT_TYPES, state.unit).label)
    end
    for k, b in pairs(sampleButtons) do b:SetActive(k == state.sample.key) end
    for k, b in pairs(partButtons) do
        if b.SetActive then b:SetActive(k == state.selectedPart) end
    end
    for k, b in pairs(presetButtons) do
        if b.SetActive then b:SetActive(k == activePreset) end
    end
end

local function partButton(parent, label, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(SIDE_W - 12, 28)
    local activeBg = b:CreateTexture(nil, "BACKGROUND")
    W.ApplyUV(activeBg, W.UV.listActive)
    activeBg:SetAllPoints(b)
    local hover = b:CreateTexture(nil, "HIGHLIGHT")
    W.ApplyUV(hover, W.UV.listHover)
    hover:SetAllPoints(b)
    local text = W.Text(b, W.fonts.label)
    text:SetPoint("LEFT", 12, 0)
    text:SetPoint("RIGHT", -6, 0)
    text:SetText(label)
    b.text = text
    function b:SetActive(active)
        self.active = active
        W.SetVisible(activeBg, active)
        if active then text:SetTextColor(1, 1, 1) else text:SetTextColor(W.rgba(ui.Style.accentText)) end
    end
    b:SetScript("OnClick", onClick)
    b:SetActive(false)
    return b
end

local function settingsPanel(page, split)
    local panel = W.InnerFrame(page, split)
    panel:SetPoint("TOPLEFT", 0, -PANEL_Y)
    panel:SetPoint("BOTTOMRIGHT", 0, 0)
    return panel
end

local function toolbar(page)
    local bar = CreateFrame("Frame", nil, page)
    bar:SetPoint("TOPLEFT", 0, -STAGE_H)
    bar:SetSize(BODY_W, 40)
    return bar
end

local function buildDesignerTab(page)
    local room = buildStage(page)
    previewScene = buildPreviewPlate(room, true)
    Designer._preview = previewScene
    local presetBar = toolbar(page)
    local presets = getData().STYLE_PRESETS
    local pw = 180
    for i, pr in ipairs(presets) do
        local pb = W.Button(presetBar, pr.label, pw - 4, function()
            local p = getProfile()
            if p and p.preset ~= pr.key then
                getData().ApplyPreset(p, pr.key)
                commit()
                syncActiveButtons()
                Designer.RebuildInspector()
            end
        end)
        pb:SetPoint("LEFT", (BODY_W - #presets * pw) / 2 + (i - 1) * pw + 2, 0)
        presetButtons[pr.key] = pb
    end

    local strip = CreateFrame("Frame", nil, room)
    strip:SetPoint("BOTTOMLEFT", 1, 1)
    strip:SetSize(BODY_W - 2, 30)
    stripFrame = strip
    local pvItems = {
        { "isTarget", L("Цель", "Target") },
        { "isFocus", L("Фокус", "Focus") },
        { "isCasting", L("Каст", "Cast") },
        { "kickOnCD", L("Кик КД", "Kick CD") },
        { "showDebuffs", L("Дебаффы", "Debuffs") },
        { "isExecute", L("Добивание", "Execute") },
    }
    for i, it in ipairs(pvItems) do
        local cb
        cb = W.Toggle(strip, { label = it[2] }, {
            get = function() return state.preview[it[1]] end,
            set = function(v)
                state.preview[it[1]] = v
                if cb and cb.Refresh then cb:Refresh() end
                Designer.RefreshPreview()
            end,
        }, 136)
        cb:SetPoint("LEFT", 18 + (i - 1) * 136, 0)
    end

    local panel = settingsPanel(page, SIDE_W)
    local sidebar = CreateFrame("Frame", nil, panel)
    sidebar:SetPoint("TOPLEFT", 0, 0)
    sidebar:SetPoint("BOTTOMLEFT", 0, 0)
    sidebar:SetWidth(SIDE_W)
    for i, info in ipairs(PARTS) do
        local b = partButton(sidebar, info.label, function()
            Designer.SelectPart(info.key)
        end)
        b:SetPoint("TOPLEFT", 6, -6 - (i - 1) * 29)
        partButtons[info.key] = b
    end
    page.colors = partButton(sidebar, L("Цвета в бою", "Combat colors"), function()
        Designer.SelectTab("colors")
    end)
    page.colors:SetPoint("BOTTOMLEFT", 6, 6)

    local inspBox = CreateFrame("Frame", nil, panel)
    inspBox:SetPoint("TOPLEFT", SIDE_W + 6, 0)
    inspBox:SetPoint("BOTTOMRIGHT", 0, 0)
    inspectorScroll = W.Scroll(inspBox)
    inspectorScroll:SetPoint("TOPLEFT", inspBox, "TOPLEFT", 16, -8)
    inspectorScroll:SetPoint("BOTTOMRIGHT", inspBox, "BOTTOMRIGHT", -28, 10)
    inspectorChild = inspectorScroll.child
    inspectorChild:SetWidth(BODY_W - SIDE_W - 6 - 44)
    page.rebuild = Designer.RebuildInspector
end

local function buildComparisons(page)
    local room = buildStage(page)
    local width = BODY_W / #SCENARIOS
    for i, scenario in ipairs(SCENARIOS) do
        local cell = CreateFrame("Frame", nil, room)
        cell:SetSize(width, STAGE_H)
        cell:SetPoint("TOPLEFT", (i - 1) * width, 0)
        local title = W.Text(cell, W.fonts.heading)
        title:SetPoint("TOP", 0, -16)
        title:SetText(scenario.label)
        title:SetShadowColor(0, 0, 0, 1)
        title:SetShadowOffset(1, -1)
        if i > 1 then
            local line = W.Line(cell)
            line:SetPoint("TOPLEFT", 0, -10)
            line:SetSize(1, STAGE_H - 20)
        end
        comparisons[i] = buildPreviewPlate(cell, false)
    end
    local bar = toolbar(page)
    local bw = (BODY_W - 12) / #SAMPLES
    for i, sample in ipairs(SAMPLES) do
        local b = W.Button(bar, sample.label, bw - 4, function()
            state.sample = sample
            syncActiveButtons()
            Designer.RefreshPreview()
        end)
        b:SetPoint("LEFT", 8 + (i - 1) * bw, 0)
        sampleButtons[sample.key] = b
    end
end

local function makeScrollTab(page, builderFn, panel, left)
    local box = CreateFrame("Frame", nil, panel or page)
    box:SetPoint("TOPLEFT", left or 0, 0)
    box:SetPoint("BOTTOMRIGHT", 0, 0)
    if not panel then
        local divider = W.Divider(box)
        divider:SetPoint("TOPLEFT", 0, 0)
        divider:SetPoint("TOPRIGHT", 0, 0)
    end
    local width = BODY_W - (left or 0) - 48
    local sc = W.Scroll(box)
    sc:SetPoint("TOPLEFT", box, "TOPLEFT", 14, -16)
    sc:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -28, 16)
    sc.child:SetWidth(width)
    page.scroll = sc
    page.rebuild = function()
        clearChildren(sc.child)
        local totalH = builderFn(sc.child, width) or 40
        sc:SetContentHeight(totalH)
        sc:ScrollTo(0)
        sc:Update()
        W.Redraw(sc)
    end
end

local function buildWindow()
    if win then return end
    win = CreateFrame("Frame", "ForeverStockUINameplateDesigner", UIParent)
    win:SetSize(WIN_W, WIN_H)
    win:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    win:SetFrameStrata("DIALOG")
    win:SetToplevel(true)
    win:SetClampedToScreen(true)
    win:SetMovable(true)
    win:EnableMouse(true)
    win:Hide()
    if UISpecialFrames then table.insert(UISpecialFrames, "ForeverStockUINameplateDesigner") end

    chrome = W.OptionsChrome(win, 0.5)

    local baseLevel = win:GetFrameLevel()
    local header = CreateFrame("Frame", nil, win)
    header:SetFrameLevel(baseLevel + 8)
    header:SetPoint("TOPLEFT", 0, 0)
    header:SetPoint("TOPRIGHT", 0, 0)
    header:SetHeight(32)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function() win:StartMoving() end)
    header:SetScript("OnDragStop", function() win:StopMovingOrSizing() end)

    local title = W.BrandTitle(header, L("Дизайнер неймплейтов", "Nameplate Designer"))
    title:SetPoint("LEFT", header, "TOPLEFT", 18, chrome.headerY)
    win.brand = title

    local close = W.CloseButton(win, function() Designer.Close() end, 28)
    close:SetFrameLevel(baseLevel + 10)
    close:SetPoint("TOPRIGHT", win, "TOPRIGHT", -2, 0)

    local backBtn = W.Button(header, L("Главное меню", "Main Menu"), 112, function()
        Designer.Close()
        if ui.OpenOptions then ui.OpenOptions("general") end
    end, 20)
    backBtn:SetPoint("RIGHT", close, "LEFT", -6, -1)
    backBtnFrame = backBtn

    unitPicker = W.Button(header, "", 192, function(self)
        W.OpenList(self, catalogValues(getData().UNIT_TYPES), state.unit, Designer.SelectUnit)
    end, 22)
    unitPicker:SetPoint("RIGHT", backBtn, "LEFT", -10, 0)
    local arrow = unitPicker:CreateTexture(nil, "OVERLAY")
    arrow:SetTexture([[Interface\ChatFrame\UI-ChatIcon-ScrollDown-Up]])
    arrow:SetSize(16, 16)
    arrow:SetPoint("RIGHT", -4, 0)

    -- 8 top navigation tabs (plain bronze header, no top-left medallion)
    local nav = CreateFrame("Frame", nil, win)
    nav:SetFrameLevel(baseLevel + 4)
    nav:SetPoint("TOPLEFT", 16, -38)
    nav:SetSize(WIN_W - 32, 26)
    navFrame = nav
    local x = 0
    for _, tab in ipairs(TABS) do
        local tw = tab.w or 100
        local b = W.Button(nav, tab.label, tw, function() Designer.SelectTab(tab.key) end, 24)
        b:SetPoint("TOPLEFT", x, 0)
        tabButtons[tab.key] = b
        x = x + tw + 6
    end

    local body = CreateFrame("Frame", nil, win)
    body:SetFrameLevel(baseLevel + 3)
    body:SetPoint("TOPLEFT", 14, -70)
    body:SetPoint("BOTTOMRIGHT", -14, 16)

    for _, tab in ipairs(TABS) do
        local p = CreateFrame("Frame", nil, body)
        p:SetAllPoints(body)
        p:Hide()
        tabPages[tab.key] = p
    end

    buildDesignerTab(tabPages.designer)

    local colorsPage = tabPages.colors
    buildComparisons(colorsPage)
    local colorsPanel = settingsPanel(colorsPage, 306)
    local threatBox = CreateFrame("Frame", nil, colorsPanel)
    threatBox:SetPoint("TOPLEFT", 0, 0)
    threatBox:SetPoint("BOTTOMLEFT", 0, 0)
    threatBox:SetWidth(306)
    local threatRows = CreateFrame("Frame", nil, threatBox)
    threatRows:SetPoint("TOPLEFT", 14, -10)
    threatRows:SetWidth(278)
    colorsPage.threatRows = threatRows
    local defaults = getData().MakeDefaults().colors
    makeScrollTab(colorsPage, function(c, w)
        local colors = getProfile().colors
        colorsPage.boundColors = colors
        local threat = colors.threat
        local function swatch(target, key, default, label)
            return { kind = "color", label = label, default = default,
                get = function() return target[key] end, set = function(v) target[key] = v end }
        end
        clearChildren(threatRows)
        buildRows(threatRows, 278, {
            { kind = "header", label = L("Угроза", "Threat") },
            { kind = "toggle", label = L("Окраска по угрозе", "Use threat colors"),
                get = function() return threat.enabled end, set = function(v) threat.enabled = v end, default = true },
            swatch(threat, "aggro", defaults.threat.aggro, SCENARIOS[2].label),
            swatch(threat, "none", defaults.threat.none, SCENARIOS[3].label),
            swatch(threat, "low", defaults.threat.low, L("Угроза растёт", "Rising threat")),
            swatch(threat, "high", defaults.threat.high, L("Высокая угроза", "High threat")),
            { kind = "header", label = L("Базовые цвета", "Reaction colors") },
            swatch(colors, "hostile", defaults.hostile, L("Враждебные", "Hostile")),
            swatch(colors, "neutral", defaults.neutral, L("Нейтральные", "Neutral")),
            swatch(colors, "friendly", defaults.friendly, L("Союзники", "Friendly")),
        })
        local defs = { { kind = "header", label = L("Тип противника", "Enemy type") } }
        for i = 2, #SAMPLES do
            local sample = SAMPLES[i]
            local rule = colors[sample.key]
            defs[#defs + 1] = { kind = "toggle", label = sample.label, default = true,
                get = function() return rule.enabled end, set = function(v) rule.enabled = v end,
                swatch = swatch(rule, "color", defaults[sample.key].color) }
        end
        local dc = colors.debuffColors
        local list = dc.list
        defs[#defs + 1] = { kind = "header", label = L("Свои дебаффы (до 5)", "Own debuffs (up to 5)") }
        defs[#defs + 1] = { kind = "toggle", label = L("Окраска по дебаффам", "Use debuff colors"),
            get = function() return dc.enabled end, set = function(v) dc.enabled = v end, default = false }
        if #list < 5 then
            defs[#defs + 1] = { kind = "inputButton", label = L("Добавить дебафф (ID или название)", "Add debuff (ID or name)"),
                btnLabel = L("Добавить", "Add"), btnWidth = 130,
                func = function(text, eb)
                    text = (text or ""):gsub("^%s+", ""):gsub("%s+$", "")
                    if text == "" then return end
                    local id = tonumber(text)
                    list[#list + 1] = { id = id, name = id and nil or text, color = { 0.72, 0.28, 0.92 } }
                    if eb then eb:SetText("") end
                    commit()
                    tabPages.colors.rebuild()
                end }
        end
        for idx, entry in ipairs(list) do
            defs[#defs + 1] = { kind = "color", label = (entry.name or tostring(entry.id or idx)),
                get = function() return entry.color end, set = function(v) entry.color = v end }
            defs[#defs + 1] = { kind = "button", label = L("Удалить: ", "Remove: ") .. (entry.name or tostring(entry.id)), w = 220, func = function()
                table.remove(list, idx); commit(); tabPages.colors.rebuild()
            end }
        end
        return buildRows(c, w, defs)
    end, colorsPanel, 312)
    colorsPage.onSelect = function()
        if colorsPage.boundColors ~= getProfile().colors then
            colorsPage.rebuild()
        else
            threatRows.refreshRows()
            colorsPage.scroll.child.refreshRows()
            W.Redraw(colorsPage.scroll)
        end
    end

    makeScrollTab(tabPages.world, function(c, w)
        local p = getProfile()
        return buildRows(c, w, {
            { kind = "header", label = L("Открытый мир и подземелья", "Open World & Dungeons") },
            { kind = "toggle", label = L("Скрывать тотемы", "Hide totems"),
                get = function() return p.behaviour.hideTotems end, set = function(v) p.behaviour.hideTotems = v end, default = false },
            { kind = "toggle", label = L("Иконка вместо имени у тотемов", "Show icon instead of name for totems"),
                get = function() return p.behaviour.totemIcons ~= false end, set = function(v) p.behaviour.totemIcons = v end, default = true },
            { kind = "range", label = L("Размер иконки тотема", "Totem icon size"), min = 16, max = 44, step = 1,
                get = function() return p.behaviour.totemIconSize or 26 end, set = function(v) p.behaviour.totemIconSize = v end, default = 26 },
            { kind = "toggle", label = L("Скрывать прислужников", "Hide minions"),
                get = function() return p.behaviour.hideMinions end, set = function(v) p.behaviour.hideMinions = v end, default = true },
            { kind = "toggle", label = L("Скрывать союзников в подземельях", "Hide friendly in dungeons"),
                get = function() return p.behaviour.hideFriendlyInDungeons end, set = function(v) p.behaviour.hideFriendlyInDungeons = v end, default = true },
        })
    end)

    makeScrollTab(tabPages.behaviour, function(c, w)
        local p = getProfile()
        return buildRows(c, w, {
            { kind = "header", label = L("Прозрачность и поведение", "Alpha & Behaviour") },
            { kind = "range", label = L("Прозрачность не-цели", "Non-target alpha"), min = 0.1, max = 1.0, step = 0.05,
                get = function() return p.behaviour.nonTargetAlpha end, set = function(v) p.behaviour.nonTargetAlpha = v end, default = 0.88 },
            { kind = "range", label = L("Прозрачность вне боя", "Out-of-combat alpha"), min = 0.1, max = 1.0, step = 0.05,
                get = function() return p.behaviour.outOfCombatAlpha end, set = function(v) p.behaviour.outOfCombatAlpha = v end, default = 0.85 },
            { kind = "toggle", label = L("Скрывать союзников в бою", "Hide friendly in combat"),
                get = function() return p.behaviour.hideFriendsInCombat end, set = function(v) p.behaviour.hideFriendsInCombat = v end, default = false },
            { kind = "toggle", label = L("Уменьшать клик-зону союзников в бою до минимума", "Shrink ally clickbox to minimum in combat"),
                tooltip = L("Неймплейты союзников остаются видимыми в бою, но их кликабельная область сжимается до минимума, чтобы не мешать кликать по врагам.", "Keeps ally nameplates visible in combat while shrinking their clickable area to minimum so they never block enemy clicks."),
                get = function() return p.behaviour.friendlyShrinkClickboxInCombat ~= false end, set = function(v) p.behaviour.friendlyShrinkClickboxInCombat = v end, default = true },
            { kind = "toggle", label = L("Полная яркость при наведении", "Full alpha on mouseover"),
                get = function() return p.behaviour.mouseoverFullAlpha end, set = function(v) p.behaviour.mouseoverFullAlpha = v end, default = true },
            { kind = "toggle", label = L("В бою скрывать NPC не в бою (враг. игроки всегда)", "In combat, hide unengaged NPCs (enemy players always)"),
                get = function() return p.behaviour.onlyShowCombatMobs ~= false end, set = function(v) p.behaviour.onlyShowCombatMobs = v end, default = true },
            { kind = "header", label = L("Союзные неймплейты и шрифты", "Friendly Nameplates & Fonts") },
            { kind = "toggle", label = L("Показывать полосу здоровья у союзных игроков", "Show health bar for friendly players"),
                get = function() return p.units.friendlyplayer.mode ~= "nameonly" end,
                set = function(v) p.units.friendlyplayer.mode = v and "full" or "nameonly" end, default = false },
            { kind = "toggle", label = L("Показывать полосу здоровья у союзных NPC", "Show health bar for friendly NPCs"),
                get = function() return p.units.friendlynpc.mode ~= "nameonly" end,
                set = function(v) p.units.friendlynpc.mode = v and "full" or "nameonly" end, default = false },
            { kind = "toggle", label = L("Иконка группы / гильдии у союзных игроков", "Group / guild icon for friendly players"),
                get = function() return p.units.friendlyplayer.groupIcon and p.units.friendlyplayer.groupIcon.enabled end,
                set = function(v) p.units.friendlyplayer.groupIcon = p.units.friendlyplayer.groupIcon or { size = 14, anchor = { side = 2, x = -4, y = 0 } }; p.units.friendlyplayer.groupIcon.enabled = v end, default = true },
            { kind = "range", label = L("Размер шрифта имени союзных игроков", "Friendly player name size"), min = 8, max = 28, step = 1,
                get = function() return p.units.friendlyplayer.name.size or 12 end,
                set = function(v) p.units.friendlyplayer.name.size = v end, default = 12 },
            { kind = "range", label = L("Размер шрифта гильдии союзных игроков", "Friendly player guild size"), min = 6, max = 22, step = 1,
                get = function() return (p.units.friendlyplayer.guild and p.units.friendlyplayer.guild.size) or 10 end,
                set = function(v) p.units.friendlyplayer.guild = p.units.friendlyplayer.guild or { enabled = true }; p.units.friendlyplayer.guild.size = v end, default = 10 },
            { kind = "range", label = L("Размер шрифта имени союзных NPC", "Friendly NPC name size"), min = 8, max = 28, step = 1,
                get = function() return p.units.friendlynpc.name.size or 12 end,
                set = function(v) p.units.friendlynpc.name.size = v end, default = 12 },
            { kind = "range", label = L("Размер шрифта титула союзных NPC", "Friendly NPC title size"), min = 6, max = 22, step = 1,
                get = function() return (p.units.friendlynpc.guild and p.units.friendlynpc.guild.size) or 10 end,
                set = function(v) p.units.friendlynpc.guild = p.units.friendlynpc.guild or { enabled = true }; p.units.friendlynpc.guild.size = v end, default = 10 },
        })
    end)

    makeScrollTab(tabPages.sizing, function(c, w)
        local p = getProfile()
        return buildRows(c, w, {
            { kind = "header", label = L("Масштаб и стекинг", "Scale & Stacking") },
            { kind = "range", label = L("Масштаб цели", "Target scale"), min = 1.0, max = 1.5, step = 0.05,
                get = function() return p.sizing.targetScale end, set = function(v) p.sizing.targetScale = v end, default = 1.05 },
            { kind = "range", label = L("Масштаб не-цели", "Non-target scale"), min = 0.6, max = 1.2, step = 0.05,
                get = function() return p.sizing.nonTargetScale end, set = function(v) p.sizing.nonTargetScale = v end, default = 0.92 },
            { kind = "toggle", label = L("Стекинг союзных неймплейтов и имён", "Stack friendly nameplates & names"),
                tooltip = L("Если выключено (по умолчанию), союзные неймплейты и имена не участвуют в стекинге и не смешиваются в одну колонку с вражескими.", "When off (default), friendly nameplates and names do not stack and will not mix into the enemy stacking column."),
                get = function() return p.sizing.stackFriends == true end, set = function(v) p.sizing.stackFriends = v end, default = false },
            { kind = "toggle", label = L("Стекинг неймплейтов (ёлочка)", "Stacking (prevent overlap)"),
                get = function() return p.sizing.stacking end, set = function(v) p.sizing.stacking = v end, default = true },
            { kind = "toggle", label = L("Отключить нативный стекинг (стекинг ForeverUI)", "Disable native stacking (ForeverUI column)"),
                tooltip = L("Отключает встроенный стекинг WoW и включает вертикальную ёлочку ForeverUI. Если выключить — используется стандартный стекинг игры.", "Disables WoW native stacking and uses ForeverUI vertical column stacking. Turn off to use native stacking."),
                get = function() return p.sizing.stackForever ~= false end, set = function(v) p.sizing.stackForever = v end, default = true },
            { kind = "range", label = L("Вертикальный интервал", "Vertical spacing"), min = 0.4, max = 2.0, step = 0.05,
                get = function() return p.sizing.verticalSpacing end, set = function(v) p.sizing.verticalSpacing = v end, default = 0.90 },
            { kind = "range", label = L("Ширина клик-зоны", "Clickbox width"), min = 80, max = 260, step = 5,
                get = function() return p.sizing.clickWidth end, set = function(v) p.sizing.clickWidth = v end, default = 160 },
            { kind = "range", label = L("Высота клик-зоны", "Clickbox height"), min = 12, max = 60, step = 2,
                get = function() return p.sizing.clickHeight end, set = function(v) p.sizing.clickHeight = v end, default = 20 },
        })
    end)

    makeScrollTab(tabPages.general, function(c, w)
        local p, Data = getProfile(), getData()
        local curPreset = p.preset or "modern"
        local presetInfo = findByKey(Data.STYLE_PRESETS, curPreset)
        local presetLabel = (presetInfo and presetInfo.label) or curPreset
        return buildRows(c, w, {
            { kind = "header", label = L("Общее оформление", "General Styling") },
            { kind = "select", label = L("Вариация стиля", "Style preset"), values = catalogValues(Data.STYLE_PRESETS),
                get = function() return curPreset end,
                set = function(v) Data.ApplyPreset(p, v); syncActiveButtons(); Designer.RebuildInspector(); tabPages.general.rebuild() end, default = "modern" },
            { kind = "button", label = L("Сбросить настройки вида: ", "Reset style defaults: ") .. presetLabel, w = 340, func = function()
                if Data.ResetPresetDefaults then Data.ResetPresetDefaults(p, p.preset or "modern") end
                commit(); syncActiveButtons(); Designer.RebuildInspector(); tabPages.general.rebuild()
            end },
            { kind = "select", label = L("Текстура полос", "Bar texture"), values = textureValues(Data.BAR_TEXTURES),
                get = function() return p.style.barTextureKey or "Solid" end,
                set = function(v) p.style.barTextureKey = v; local it = findByKey(Data.BAR_TEXTURES, v); if it then p.style.barTexture = it.path end end },
            { kind = "select", label = L("Стиль оправы", "Border style"), values = catalogValues(Data.BORDER_STYLES),
                get = function() return p.style.borderStyle end, set = function(v) p.style.borderStyle = v end, default = "pixel" },
            { kind = "range", label = L("Толщина рамки", "Border thickness"), min = 0, max = 6, step = 0.5,
                get = function() return p.style.borderSize end, set = function(v) p.style.borderSize = v end, default = 1.5 },
            { kind = "color", label = L("Цвет рамки", "Border color"),
                get = function() return p.style.borderColor end, set = function(v) p.style.borderColor = v end },
            { kind = "color", label = L("Фон полосы здоровья", "Health background color"), alpha = true,
                get = function() return p.style.healthBgColor end, set = function(v) p.style.healthBgColor = v end },
            { kind = "toggle", label = L("Градиент на полосе", "Bar gradient"),
                get = function() return p.style.gradient end, set = function(v) p.style.gradient = v end, default = true },
        })
    end)

    makeScrollTab(tabPages.custom, function(c, w)
        local p = getProfile()
        local defs = {
            { kind = "header", label = L("Свои дебаффы (показать / скрыть)", "Custom Debuffs (Track / Hide)") },
            { kind = "toggle", label = L("Показывать дебаффы", "Show debuffs"),
                get = function() return p.auras.debuffs end, set = function(v) p.auras.debuffs = v end, default = true },
            { kind = "toggle", label = L("Показывать баффы", "Show buffs"),
                get = function() return p.auras.buffs end, set = function(v) p.auras.buffs = v end, default = false },
            { kind = "toggle", label = L("Только мои ауры", "Only my auras"),
                get = function() return p.auras.mineOnly end, set = function(v) p.auras.mineOnly = v end, default = true },
            { kind = "range", label = L("Ширина иконки дебаффа", "Debuff icon width"), min = 12, max = 44, step = 1,
                get = function() return p.auras.width or 21 end, set = function(v) p.auras.width = v end, default = 21 },
            { kind = "range", label = L("Высота иконки дебаффа", "Debuff icon height"), min = 12, max = 44, step = 1,
                get = function() return p.auras.height or 19 end, set = function(v) p.auras.height = v end, default = 19 },
            { kind = "inputButton", label = L("Всегда показывать ауру (ID или название)", "Always track aura (ID or name)"),
                btnLabel = L("Добавить", "Add"), btnWidth = 130,
                func = function(text, eb)
                    text = (text or ""):gsub("^%s+", ""):gsub("%s+$", "")
                    if text == "" then return end
                    p.auras.customTrack[tonumber(text) or text] = true
                    if eb then eb:SetText("") end
                    commit(); tabPages.custom.rebuild()
                end },
            { kind = "inputButton", label = L("Всегда скрывать ауру (ID или название)", "Always hide aura (ID or name)"),
                btnLabel = L("Скрыть", "Hide"), btnWidth = 130,
                func = function(text, eb)
                    text = (text or ""):gsub("^%s+", ""):gsub("%s+$", "")
                    if text == "" then return end
                    p.auras.customHide[tonumber(text) or text] = true
                    if eb then eb:SetText("") end
                    commit(); tabPages.custom.rebuild()
                end },
        }
        for k in pairs(p.auras.customTrack or {}) do
            defs[#defs + 1] = { kind = "button", label = L("Убрать из показа: ", "Untrack: ") .. tostring(k), w = 260, func = function()
                p.auras.customTrack[k] = nil; commit(); tabPages.custom.rebuild()
            end }
        end
        for k in pairs(p.auras.customHide or {}) do
            defs[#defs + 1] = { kind = "button", label = L("Убрать из скрытия: ", "Unhide: ") .. tostring(k), w = 260, func = function()
                p.auras.customHide[k] = nil; commit(); tabPages.custom.rebuild()
            end }
        end
        return buildRows(c, w, defs)
    end)

    makeScrollTab(tabPages.profiles, function(c, w)
        local Data = getData()
        local active = (wfn.db and wfn.db.activeProfile) or "Default"
        local ebRef
        local defs = {
            { kind = "header", label = L("Управление профилями", "Profile Management") },
            { kind = "select", label = L("Активный профиль", "Active profile"),
                values = function()
                    local out = {}
                    for _, name in ipairs(Data.ListProfiles(wfn.db)) do out[#out + 1] = { name, name } end
                    return out
                end,
                get = function() return (wfn.db and wfn.db.activeProfile) or "Default" end,
                set = function(v) Data.SetProfile(wfn.db, v); commit(); tabPages.profiles.rebuild() end },
            { kind = "inputButton", label = L("Новый профиль", "New profile"),
                btnLabel = L("Создать", "Create"), btnWidth = 130,
                func = function(text, eb)
                    text = (text or ""):gsub("^%s+", ""):gsub("%s+$", "")
                    if text == "" then return end
                    Data.SetProfile(wfn.db, text)
                    if eb then eb:SetText("") end
                    commit(); tabPages.profiles.rebuild()
                end },
            { kind = "button", label = L("Сбросить профиль", "Reset Profile"), w = 180, func = function()
                Data.ResetProfile(wfn.db); commit(); Designer.RebuildInspector()
            end },
            { kind = "button", label = L("Сбросить настройки текущего вида", "Reset current style defaults"), w = 320, func = function()
                local p = getProfile()
                if p and Data.ResetPresetDefaults then Data.ResetPresetDefaults(p, p.preset or "modern") end
                commit(); syncActiveButtons(); Designer.RebuildInspector()
            end },
        }
        if active ~= "Default" then
            defs[#defs + 1] = { kind = "button", label = L("Удалить профиль", "Delete Profile"), w = 180, func = function()
                if wfn.db and wfn.db.profiles then wfn.db.profiles[active] = nil end
                Data.SetProfile(wfn.db, "Default")
                commit(); tabPages.profiles.rebuild()
            end }
        end
        defs[#defs + 1] = { kind = "header", label = L("Импорт и экспорт", "Import & Export") }
        defs[#defs + 1] = { kind = "editbox", label = L("Строка профиля (FUINP1:)", "Profile string (FUINP1:)"),
            onCreated = function(eb) ebRef = eb end }
        defs[#defs + 1] = { kind = "button", label = L("Экспортировать (FUINP1:)", "Export (FUINP1:)"), w = 200, func = function()
            if ebRef then
                ebRef:SetText(Data.ExportProfile(wfn.db))
                if ebRef.HighlightText then ebRef:HighlightText() end
            end
        end }
        defs[#defs + 1] = { kind = "button", label = L("Импортировать из строки", "Import from String"), w = 200, func = function()
            if ebRef then
                local ok = Data.ImportProfile(wfn.db, ebRef:GetText() or "", "Imported")
                if ok then commit(); tabPages.profiles.rebuild() end
            end
        end }
        return buildRows(c, w, defs)
    end)

    Designer._ui = {
        win = win,
        chrome = chrome,
        nav = navFrame,
        backBtn = backBtnFrame,
        inspectorScroll = inspectorScroll,
        inspectorChild = inspectorChild,
        tabPages = tabPages,
        tabButtons = tabButtons,
        unitPicker = unitPicker,
        presetButtons = presetButtons,
        sampleButtons = sampleButtons,
        comparisons = comparisons,
        partButtons = partButtons,
        strip = stripFrame,
    }
end

-- ---------------------------------------------------------------------------
-- Public API
-- ---------------------------------------------------------------------------

function Designer.SelectTab(tabKey)
    state.tab = tabKey or "designer"
    for k, page in pairs(tabPages) do
        W.SetVisible(page, k == state.tab)
        if k == state.tab then
            if page.onSelect then page.onSelect() else page.rebuild() end
        end
    end
    syncActiveButtons()
    Designer.RefreshPreview()
end

function Designer.SelectUnit(unitKey)
    state.unit = findByKey(getData().UNIT_TYPES, unitKey) and unitKey or "enemynpc"
    syncActiveButtons()
    Designer.RebuildInspector()
    Designer.RefreshPreview()
end

function Designer.SelectPart(partKey)
    state.selectedPart = partKey or "health"
    syncActiveButtons()
    Designer.RebuildInspector()
    Designer.RefreshPreview()
end

function Designer.Open(tabKey)
    if not win then buildWindow() end
    win:SetScale(math.min(1, UIParent:GetWidth() / (WIN_W + 24), UIParent:GetHeight() / (WIN_H + 24)))
    win:Show()
    Designer.SelectTab(tabKey or state.tab)
end

function Designer.Close()
    if win then win:Hide() end
end

function Designer.IsOpen()
    return win and win:IsShown() or false
end

function Designer.Toggle()
    if Designer.IsOpen() then Designer.Close() else Designer.Open() end
end
