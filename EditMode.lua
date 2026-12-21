local _, ui = ...
if not GameMenuFrame_AddButton then return end

local ru = ui.russian
local settings, layout, selected, dragging, draggingDetached
local entries, byName = {}, {}
local nativeUnits = { PlayerFrame = true, TargetFrame = true, FocusFrame = true }
local windows = NozdorWindowState
local editor = CreateFrame("Frame", "ForeverStockUIEditMode", UIParent)
local driver = CreateFrame("Frame")
local grid = CreateFrame("Frame", nil, UIParent)
grid:SetAllPoints(UIParent)
grid:SetFrameStrata("LOW")
grid:Hide()
local gridLines = {}
local guides = CreateFrame("Frame", nil, editor)
guides:SetAllPoints(UIParent)
guides:SetFrameStrata("HIGH")
guides:SetFrameLevel(120)
guides:EnableMouse(false)
guides:Hide()
local guideV = guides:CreateTexture(nil, "OVERLAY")
guideV:SetTexture("Interface\\Buttons\\WHITE8X8")
guideV:SetVertexColor(1, 0.15, 0.15, 0.95)
guideV:SetWidth(1)
guideV:Hide()
local guideH = guides:CreateTexture(nil, "OVERLAY")
guideH:SetTexture("Interface\\Buttons\\WHITE8X8")
guideH:SetVertexColor(1, 0.15, 0.15, 0.95)
guideH:SetHeight(1)
guideH:Hide()
local function hideGuides()
    guideV:Hide()
    guideH:Hide()
    guides:Hide()
end
local backdrop = {
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\AddOns\\ForeverUI\\Art\\UnitBar-Edge",
    edgeSize = 8,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
}
local overlayBackdrop = { bgFile = backdrop.bgFile, edgeFile = backdrop.bgFile, edgeSize = 1 }
-- Frames switched off in the editor are parented here: the stock UI may Show() them again,
-- but a frame under a hidden parent stays invisible and takes no clicks.
local hider = CreateFrame("Frame", nil, UIParent)
hider:Hide()

local function panel(frame, width, height)
    frame:SetSize(width, height)
    if ui.Widgets then
        ui.Widgets.Skin(frame, ui.Style.window, ui.Style.borderHover)
    else
        frame:SetBackdrop(backdrop)
        frame:SetBackdropColor(0.10, 0.071, 0.045, 0.96)
    end
    frame:EnableMouse(true)
end

editor:SetFrameStrata("DIALOG")
editor:SetFrameLevel(5)
editor:SetPoint("TOP", UIParent, "TOP", 0, -26)
panel(editor, 408, 236)
editor:Hide()
tinsert(UISpecialFrames, editor:GetName())

-- The panel itself is dragged with the left button; its spot is kept in editPanelPosition.
-- A right click on the panel returns it to the default spot under the top of the screen.
local function placeEditor()
    local spot = settings and settings.editPanelPosition
    editor:ClearAllPoints()
    if type(spot) == "table" and type(spot[2]) == "number" and type(spot[3]) == "number" then
        editor:SetPoint(spot[1] or "CENTER", UIParent, spot[1] or "CENTER", spot[2], spot[3])
    else
        editor:SetPoint("TOP", UIParent, "TOP", 0, -26)
    end
end
editor:SetMovable(true)
editor:SetClampedToScreen(true)
editor:RegisterForDrag("LeftButton")
editor:SetScript("OnDragStart", function(self) self:StartMoving() end)
editor:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, _, x, y = self:GetPoint(1)
    if settings and point then settings.editPanelPosition = { point, x, y } end
    -- StartMoving can leave the frame anchored to the screen; keep it anchored to UIParent.
    placeEditor()
end)
editor:SetScript("OnMouseUp", function(_, mouseButton)
    if mouseButton == "RightButton" and settings then
        settings.editPanelPosition = nil
        placeEditor()
    end
end)

local instructions = editor:CreateFontString(nil, "OVERLAY", "GameFontNormal")
instructions:SetPoint("TOP", 0, -13)
instructions:SetText(ru and "ЛКМ — перетащить, ПКМ — настройки элемента"
    or "Left drag to move, Right click for settings")

local function button(parent, width, text, action)
    if ui.Widgets then return ui.Widgets.Button(parent, text, width, action, 24) end
    local control = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    control:SetSize(width, 24)
    control:SetText(text)
    control:SetScript("OnClick", action)
    return control
end

local done = button(editor, 105, ru and "Готово" or "Done", function() editor:Hide() end)
done:SetPoint("BOTTOMRIGHT", -16, 10)

local function settingColor(key, fallback)
    local value = settings and settings[key]
    if type(value) ~= "table" then value = fallback end
    return value[1], value[2], value[3], value[4] or fallback[4] or 1
end

local function redrawGrid()
    if editor:IsShown() and settings and settings.editGrid then grid:Show() else grid:Hide() end
    if not grid:IsShown() then return end
    local used, step = 0, settings.editGridSpacing
    local c = settings and settings.editGridColor
    if type(c) == "table" and math.abs((c[1] or 0) - 0.92) < 0.02 and math.abs((c[2] or 0) - 0.75) < 0.02 and math.abs((c[3] or 0) - 0.48) < 0.02 then
        settings.editGridColor = { 0.95, 0.18, 0.18, 0.38 }
    end
    local r, g, b, alpha = settingColor("editGridColor", { 0.95, 0.18, 0.18, 0.38 })
    local function draw(point, opposite, span, vertical)
        for i = -math.floor(span / (2 * step)), math.floor(span / (2 * step)) do
            used = used + 1
            local line = gridLines[used]
            if not line then
                line = grid:CreateTexture(nil, "ARTWORK")
                line:SetTexture("Interface\\Buttons\\WHITE8X8")
                gridLines[used] = line
            end
            local x, y = vertical and i * step or 0, vertical and 0 or i * step
            line:ClearAllPoints()
            line:SetPoint(point, grid, point, x, y)
            line:SetPoint(opposite, grid, opposite, x, y)
            if vertical then line:SetWidth(1) else line:SetHeight(1) end
            line:SetVertexColor(r, g, b, i == 0 and math.min(1, alpha * 2.4) or alpha)
            line:Show()
        end
    end
    draw("TOP", "BOTTOM", UIParent:GetWidth(), true)
    draw("LEFT", "RIGHT", UIParent:GetHeight(), false)
    for i = used + 1, #gridLines do gridLines[i]:Hide() end
end

local options = CreateFrame("Frame", nil, editor)
options:SetPoint("TOP", editor, "BOTTOM", 0, -6)
panel(options, 282, 128)
options:Hide()

local title = options:CreateFontString(nil, "OVERLAY", "GameFontNormal")
title:SetPoint("TOP", 0, -13)

local detach = CreateFrame("CheckButton", "ForeverStockUIEditDetached", options, "InterfaceOptionsCheckButtonTemplate")
detach:SetPoint("TOPLEFT", 12, -77)
ForeverStockUIEditDetachedText:SetText(ru and "Отделить полосу заклинаний" or "Detach cast bar")
detach:Hide()

-- "Show": switches the selected frame off or on right in the editor (config.hidden).
local shown = CreateFrame("CheckButton", "ForeverStockUIEditShown", options, "InterfaceOptionsCheckButtonTemplate")
shown:SetPoint("BOTTOMLEFT", 12, 38)
ForeverStockUIEditShownText:SetText(ru and "Показывать" or "Show")
shown:Hide()

local scale = CreateFrame("Slider", "ForeverStockUIEditScale", options, "OptionsSliderTemplate")
scale:SetPoint("TOP", 0, -54)
scale:SetWidth(232)
scale:SetValueStep(1)

local countSlider = CreateFrame("Slider", "ForeverStockUIEditCount", options, "OptionsSliderTemplate")
countSlider:SetPoint("TOP", 0, -94)
countSlider:SetWidth(232)
countSlider:SetValueStep(1)
countSlider:SetMinMaxValues(1, 12)
ForeverStockUIEditCountLow:SetText("1")
ForeverStockUIEditCountHigh:SetText("12")
countSlider:Hide()

local rowsSlider = CreateFrame("Slider", "ForeverStockUIEditRows", options, "OptionsSliderTemplate")
rowsSlider:SetPoint("TOP", 0, -132)
rowsSlider:SetWidth(232)
rowsSlider:SetValueStep(1)
rowsSlider:SetMinMaxValues(1, 12)
ForeverStockUIEditRowsLow:SetText("1")
rowsSlider:Hide()

local function number(value)
    return type(value) == "number" and math.abs(value) < math.huge
end

local function points(frame)
    local saved = {}
    for i = 1, frame:GetNumPoints() do saved[i] = { frame:GetPoint(i) } end
    return saved
end

local function restorePoints(entry)
    if not entry.points then return end
    entry.frame:ClearAllPoints()
    for _, point in ipairs(entry.points) do entry.frame:SetPoint(unpack(point, 1, 5)) end
    entry.points = nil
end

local function held(entry)
    return entry.holder and UnitFrameMove_GetHolder and UnitFrameMove_GetHolder(entry.holder)
end

local function resetPosition(entry)
    if entry.beforeResetPosition then entry.beforeResetPosition() end
    entry.config.position = nil
    if entry.legacy then settings[entry.legacy] = nil end
    if held(entry) then
        entry.points = nil
        return
    end
    restorePoints(entry)
    if entry.resetPosition then entry.resetPosition() end
    return true
end

local function screenScale(frame)
    return frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
end

local function widthOnly(entry)
    return entry.name == "MainMenuExpBar" or entry.name == "ReputationWatchBar"
        or entry.name == "MainMenuBarMaxLevelBar" or entry.name == "WatchFrame"
end

local function displayedScale(entry)
    if widthOnly(entry) then
        local xp = entry.name == "ReputationWatchBar" and settings and settings.barLayout == "retail"
            and byName.MainMenuExpBar
        return (entry.config and entry.config.scale) or (xp and xp.config and xp.config.scale) or 1
    end
    return entry.castOwner and screenScale(entry.frame) or entry.frame:GetScale()
end

local function rect(frame)
    local left, bottom = frame:GetLeft(), frame:GetBottom()
    if not left or not bottom then return end
    local ratio = screenScale(frame)
    return left * ratio, bottom * ratio, frame:GetWidth() * ratio, frame:GetHeight() * ratio
end

local function getPosition(entry)
    local position = entry.config.position
    if entry.legacy then position = settings[entry.legacy] end
    if type(position) == "table" and number(position[1]) and number(position[2]) then return position end
end

-- True while Edit Mode itself sets a point (the SetPoint watch of the unit frames ignores it).
local placing = false

local function move(entry, x, y)
    local frame = entry.frame
    local ratio = screenScale(frame)
    x, y = x / ratio, y / ratio
    local point, relative, relativePoint, currentX, currentY = frame:GetPoint()
    if frame:GetNumPoints() == 1 and point == "TOPRIGHT" and relative == UIParent and relativePoint == "TOPRIGHT"
        and math.abs((currentX or 0) - x) < 0.001 and math.abs((currentY or 0) - y) < 0.001 then return end
    if not entry.points then
        entry.points = points(frame)
        -- The client can size the tracker by opposing anchors. Keep its dimensions on a single point.
        if entry.name == "WatchFrame" and #entry.points > 1 then
            local w, h = frame:GetSize()
            if w and h and w > 0 and h > 0 then frame:SetSize(w, h) end
        end
    end
    placing = true
    frame:ClearAllPoints()
    frame:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", x, y)
    placing = false
end

-- UIParent_ManageFramePositions re-anchors every frame of UIPARENT_MANAGED_FRAME_POSITIONS, also in combat, and
-- schedule() can put a protected one back only after combat. A form change in combat moved MultiBarBottomLeft
-- 8 px up, along with ShapeshiftBarFrame, MultiCastActionBarFrame, PossessBarFrame, MultiBarRight and the cast
-- bar (/fuimoves, 2026-11-26). So a frame placed by Edit Mode leaves that table. Its key is only removed, never
-- written back: a value written by the addon would be read in the client's loop and taint it. After a reset
-- the client manages the frame again from the next /reload.
local unmanaged = {}
local function unmanage(entry)
    local managed = UIPARENT_MANAGED_FRAME_POSITIONS
    if type(managed) == "table" and managed[entry.name] ~= nil then
        managed[entry.name] = nil
        unmanaged[entry.name] = true
    end
end

local function groupMembers(names, visit)
    for _, name in ipairs(names or {}) do
        local member = type(name) ~= "string" and name or _G[name]
        if member then visit(member) end
    end
end

local function setScale(entry, value)
    local frame = entry.frame
    if widthOnly(entry) then
        if frame:GetScale() ~= entry.defaultScale then frame:SetScale(entry.defaultScale) end
        if entry.name ~= "WatchFrame" and ui.ActionBars and ui.ActionBars.ResizeProgress then
            ui.ActionBars.ResizeProgress(entry.name)
        else
            -- Preserve native height, font size and row spacing. Never compound a previous width.
            local factor = entry.config and entry.config.scale or 1
            if factor ~= 1 and not entry.baseWidth and frame:GetWidth() > 0 then entry.baseWidth = frame:GetWidth() end
            if entry.baseWidth then
                local width = entry.baseWidth * factor
                if math.abs(frame:GetWidth() - width) > 0.01 then frame:SetWidth(width) end
                if factor == 1 then entry.baseWidth = nil end
            end
        end
        return
    end
    if entry.castOwner then value = value / screenScale(entry.castOwner.frame) end
    if frame:GetScale() ~= value then frame:SetScale(value) end
    groupMembers(entry.members, function(member)
        if member:GetScale() ~= value then member:SetScale(value) end
    end)
end

-- Action bar grids: rows and button count per bar, stored in the entry config (config.rows, config.count).
-- `max` is the number of cells of the bar (12 by default), `gap` the stock space between them (6 by default).
-- The totem bar lays out its four slots: the client anchors each totem action button (three pages of four) to
-- its slot, so the buttons follow; the summon button stays left of the first slot, the recall button is put
-- after the last active slot by the client.
local barSpecs = {
    -- `mirror`: the bonus bar (shadowform, stances, forms) shows its buttons in place of the main ones; they
    -- take the same grid.
    MainMenuBar = { prefix = "ActionButton", rows = 1, mirror = "BonusActionButton" },
    MultiBarBottomLeft = { prefix = "MultiBarBottomLeftButton", rows = 1 },
    MultiBarBottomRight = { prefix = "MultiBarBottomRightButton", rows = 1 },
    MultiBarLeft = { prefix = "MultiBarLeftButton", rows = 12, vertical = true },
    MultiBarRight = { prefix = "MultiBarRightButton", rows = 12, vertical = true, leftward = true },
    PetActionBarFrame = { prefix = "PetActionButton", rows = 1, max = 10, gap = 8 },
    MultiCastActionBarFrame = { prefix = "MultiCastSlotButton", rows = 1, max = 4,
        extra = { "MultiCastSummonSpellButton", "MultiCastRecallSpellButton" } },
}

local function barMax(entry)
    return entry.bar.max or 12
end

local function barCount(entry)
    local max = barMax(entry)
    return math.max(1, math.min(max, math.floor(tonumber(entry.config.count) or max)))
end

local function barRows(entry)
    return math.max(1, math.min(barCount(entry), math.floor(tonumber(entry.config.rows) or entry.bar.rows)))
end

local function applyBar(entry)
    local spec, config = entry.bar, entry.config
    local first = _G[spec.prefix .. "1"]
    if not first or not config then return end
    local custom = config.count ~= nil or config.rows ~= nil or config.orientation ~= nil or config.padding ~= nil
    local vert = config.orientation and (config.orientation == "vertical") or spec.vertical
    local pad = tonumber(config.padding) or spec.gap or 6
    local signature = custom and (barCount(entry) .. ":" .. barRows(entry) .. ":" .. (vert and "v" or "h") .. ":" .. pad) or "stock"
    if entry.barSignature == signature or (signature == "stock" and not entry.barStock) then return end
    local prefixes = { spec.prefix }
    if spec.mirror and _G[spec.mirror .. "1"] then prefixes[2] = spec.mirror end
    if not entry.barStock then
        entry.barStock = {}
        for _, prefix in ipairs(prefixes) do
            local saved = {}
            for index = 1, barMax(entry) do
                local button = _G[prefix .. index]
                if button then saved[index] = points(button) end
            end
            entry.barStock[prefix] = saved
        end
    end
    entry.barSignature = signature
    local function restore(button, saved)
        if not button or not saved then return end
        button:ClearAllPoints()
        for _, point in ipairs(saved) do button:SetPoint(unpack(point, 1, 5)) end
    end
    if not custom then
        for prefix, stock in pairs(entry.barStock) do
            for index, saved in pairs(stock) do restore(_G[prefix .. index], saved) end
        end
        entry.bounds, entry.boundsOnly = nil, nil
        if ui.ApplyGryphons and entry.frame == MainMenuBar then ui.ApplyGryphons() end
        return
    end
    local _, offsets, count = ui.ComputeBarGrid(barCount(entry), barRows(entry), vert, spec.leftward,
        first:GetWidth() + pad)
    local corner = vert and (spec.leftward and "TOPRIGHT" or "TOPLEFT") or "BOTTOMLEFT"
    local bounds = {}
    for _, prefix in ipairs(prefixes) do
        local stock, head = entry.barStock[prefix] or {}, _G[prefix .. "1"]
        for index = 1, barMax(entry) do
            local button = _G[prefix .. index]
            if button then
                if index == 1 then
                    restore(button, stock[1])
                elseif offsets[index] then
                    button:ClearAllPoints()
                    button:SetPoint(corner, head, corner, offsets[index].x, offsets[index].y)
                else
                    -- Parked off screen: a hidden protected button cannot be kept hidden by addon code.
                    button:ClearAllPoints()
                    button:SetPoint("RIGHT", UIParent, "LEFT", -500, 0)
                end
                -- Only the main bar's own buttons make its outline.
                if prefix == spec.prefix and index <= count then bounds[#bounds + 1] = button:GetName() end
            end
        end
    end
    -- Buttons that stay chained to the grid (totem summon and recall) belong to the bar's outline too.
    for _, name in ipairs(spec.extra or {}) do
        if _G[name] then bounds[#bounds + 1] = name end
    end
    entry.bounds, entry.boundsOnly = bounds, true
    if ui.ApplyGryphons and entry.frame == MainMenuBar then ui.ApplyGryphons() end
end

-- Union of the counted buttons of a bar, whatever their shown state (empty slots may be hidden by the stock UI).
-- Parks a frame under the hidden parent or brings it back to the parent it had before.
local function park(frame, hide)
    if not frame or (InCombatLockdown() and frame:IsProtected()) then return end
    local parent = frame:GetParent()
    if hide and parent ~= hider then
        frame.foreverParent, frame.foreverLevel = parent, frame:GetFrameLevel()
        frame:SetParent(hider)
    elseif not hide and parent == hider then
        frame:SetParent(frame.foreverParent or UIParent)
        if frame.foreverLevel then frame:SetFrameLevel(frame.foreverLevel) end
    end
end

-- Buff and debuff grids: icons per row (config.columns) and rows (config.rows, nil = all).
local auraSpecs = {
    ConsolidatedBuffs = { prefix = "BuffButton", max = function() return BUFF_MAX_DISPLAY or 32 end,
        extra = { "ConsolidatedBuffs", "TemporaryEnchantFrame" } },
    DebuffButton1 = { prefix = "DebuffButton", max = function() return DEBUFF_MAX_DISPLAY or 16 end },
}

local function auraColumns(entry)
    local max = entry.aura.max()
    return math.max(1, math.min(max, math.floor(tonumber(entry.config.columns) or BUFFS_PER_ROW or 8)))
end

local function auraMaxRows(entry)
    return math.ceil(entry.aura.max() / auraColumns(entry))
end

local function auraRows(entry)
    local rows = tonumber(entry.config.rows)
    return rows and math.max(1, math.min(auraMaxRows(entry), math.floor(rows))) or auraMaxRows(entry)
end

-- Keep the latest client anchor for reset, even if the client rewrites it during a drag.
local function placeDebuff(button, relative, x, y, scale)
    if InCombatLockdown() and button:IsProtected() then return end
    if scale then
        button.foreverDebuffScale = button.foreverDebuffScale or button:GetScale()
        local value = scale / screenScale(button:GetParent())
        if math.abs(button:GetScale() - value) > 0.001 then button:SetScale(value) end
    elseif button.foreverDebuffScale then
        button:SetScale(button.foreverDebuffScale)
        button.foreverDebuffScale = nil
    end
    local saved = button.foreverDebuffPlacement
    if not relative and not saved then return end
    local point, target, corner, dx, dy = button:GetPoint(1)
    local ours = saved and point == "TOPRIGHT" and target == saved.target and corner == "TOPRIGHT"
        and dx == saved.x and dy == saved.y and button:GetNumPoints() == 1
    if not relative then
        if ours then restorePoints(saved) end
        button.foreverDebuffPlacement = nil
        return
    end
    if not saved then
        saved = { frame = button }
        button.foreverDebuffPlacement = saved
    end
    if not ours then saved.points = points(button) end
    if ours and target == relative and dx == x and dy == y then return end
    saved.target, saved.x, saved.y = relative, x, y
    button:ClearAllPoints()
    button:SetPoint("TOPRIGHT", relative, "TOPRIGHT", x, y)
end

local function layoutAuras(entry)
    local spec, config = entry and entry.aura, entry and entry.config
    if not spec or not config then return end
    local hidden = config.hidden == true
    for _, name in ipairs(spec.extra or {}) do park(_G[name], hidden) end
    local debuff = spec == auraSpecs.DebuffButton1
    local pinned = debuff and (dragging == entry or getPosition(entry) ~= nil)
    local scale = debuff and config.scale
    if not number(scale) or scale < 0.4 or scale > 2 then scale = nil end
    local custom = pinned or scale ~= nil or config.columns ~= nil or config.rows ~= nil or config.orientation ~= nil
        or config.padding ~= nil or config.direction ~= nil or config.wrap ~= nil or config.limit ~= nil
    if debuff and custom and not scale then scale = entry.defaultScale end
    local list = {}
    for index = 1, spec.max() do
        local button = _G[spec.prefix .. index]
        -- Consolidated buffs live in the stock tooltip container and keep its layout.
        if button and button:IsShown() and not button.consolidated then list[#list + 1] = button end
    end
    local first = list[1]
    local columns, rows = auraColumns(entry), auraRows(entry)
    local limit = tonumber(config.limit)
    local pad = tonumber(config.padding) or 5
    local stepX = first and first:GetWidth() + pad
    local stepY = first and first:GetHeight() + (pad + 10)
    local dirX = (config.direction == "right") and 1 or -1
    local dirY = (config.wrap == "up") and 1 or -1
    local vert = config.orientation == "vertical"
    for k, button in ipairs(list) do
        local slot = k - 1
        local row = math.floor(slot / columns)
        local col = slot % columns
        local overLimit = limit and k > limit
        park(button, hidden or overLimit or (custom and row >= rows))
        if custom and k > 1 and row < rows and not overLimit then
            local ox = vert and (row * stepX * dirX) or (col * stepX * dirX)
            local oy = vert and (col * stepY * dirY) or (row * stepY * dirY)
            if debuff then
                placeDebuff(button, first, ox, oy, scale)
            else
                button:ClearAllPoints()
                button:SetPoint("TOPRIGHT", first, "TOPRIGHT", ox, oy)
            end
        elseif debuff then
            placeDebuff(button, pinned and k == 1 and entry.frame or nil, 0, 0, scale)
        end
        if debuff then
            local border = _G[button:GetName() .. "Border"] or button.border or rawget(button, "Border")
            if border then
                if config.showDispel == false then border:Hide() else border:Show() end
            end
        end
    end
    -- Mirror the unmodified stock position without linking the anchor back to a live icon.
    if debuff and not pinned and first and editor:IsShown() then
        local left, bottom, width, height = rect(first)
        if left then
            local ratio = screenScale(entry.frame)
            entry.frame:ClearAllPoints()
            entry.frame:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", (left + width) / ratio, (bottom + height) / ratio)
        end
    end
    -- Icons the stock UI no longer shows go back to their parent, ready for the next aura.
    if not hidden then
        for index = 1, spec.max() do
            local button = _G[spec.prefix .. index]
            if button and not button:IsShown() then
                park(button, false)
                if debuff then placeDebuff(button) end
            end
        end
    end
end

-- The frame and its members, parked or restored by the "Show" switch of the editor.
local function applyShown(entry)
    if not entry.config or entry.noToggle then return end
    if entry.aura then layoutAuras(entry) return end
    local hidden = entry.config.hidden == true
    park(entry.frame, hidden)
    groupMembers(entry.members, function(member) park(member, hidden) end)
end

local function trimmedRect(entry, frame)
    local left, bottom, width, height = rect(frame)
    if not left then return end
    if entry and entry.useHitInsets and frame.GetHitRectInsets then
        local il, ir, it, ib = frame:GetHitRectInsets()
        local ratio = screenScale(frame)
        il, ir, it, ib = (il or 0) * ratio, (ir or 0) * ratio, (it or 0) * ratio, (ib or 0) * ratio
        if width - il - ir > 1 and height - it - ib > 1 then
            left, bottom = left + il, bottom + ib
            width, height = width - il - ir, height - it - ib
        end
    end
    return left, bottom, width, height
end

-- RetailArt follows the last loot page. Its rows can extend past the border when
-- the client lays them out later, or when the editor substitutes sample items.
local function lootBounds(frame)
    local left, bottom, right, top
    local level = frame:GetFrameLevel()
    local scale, count = screenScale(frame), LOOTFRAME_NUMBUTTONS or 4
    -- Allow the header, paging controls and a full page of generously spaced
    -- rows. A screen-sized placeholder is not a usable loot window.
    local rowHeight, gap = 64 * scale, 24 * scale
    local pageHeight = 80 * scale + count * rowHeight
    local function include(region, base)
        if not region or not region:IsVisible() then return end
        local x, y = region:GetLeft(), region:GetBottom()
        local w, h = region:GetWidth(), region:GetHeight()
        if not x or not y or not w or not h or w <= 0 or h <= 0 then return end
        local ratio = screenScale(region.GetEffectiveScale and region or region:GetParent())
        if h * ratio > (base and pageHeight or rowHeight) then return end
        local r, t = (x + w) * ratio, (y + h) * ratio
        x, y = x * ratio, y * ratio
        -- Ignore detached buttons and stale card coordinates until they actually
        -- touch the window or sit within one normal inter-row gap.
        if left and (x > right + gap or r < left - gap or y > top + gap or t < bottom - gap
            or math.max(top, t) - math.min(bottom, y) > pageHeight) then return end
        if region.GetFrameLevel then level = math.max(level, region:GetFrameLevel()) end
        left, bottom = math.min(left or x, x), math.min(bottom or y, y)
        right, top = math.max(right or r, r), math.max(top or t, t)
    end
    include(ForeverStockUILootChrome, true)
    if not left then include(frame.RetailArt, true) end
    if not left then include(frame, true) end
    for i = 1, count do
        local button = _G["LootButton" .. i]
        if button and button:IsVisible() then
            -- When the panel is still sizing, start at the first usable row.
            if not left then include(button) end
            local card = button.RetailCard
            if left and card then
                include(card.Bg)
                include(card.Border)
            end
            if left then
                include(button)
                include(button.foreverIconRim)
                include(_G["LootButton" .. i .. "IconTexture"])
            end
        end
    end
    if not left then return end
    include(LootFrameCloseButton)
    include(LootFrameUpButton)
    include(LootFrameDownButton)
    return left, bottom, right - left, top - bottom, level
end

local function boundsRect(entry)
    if entry.name == "LootFrame" then return lootBounds(entry.frame) end
    local left, bottom, right, top
    local function include(member, rim)
        if member.GetParent and member:GetParent() == hider then return end
        local x, y, w, h = rect(member)
        if not x then return end
        if rim and rim:IsShown() then
            -- StockPanels centers the stance rim on the button, outside its hit box.
            local ratio = screenScale(member)
            local rw = math.max(w, rim:GetWidth() * ratio)
            local rh = math.max(h, rim:GetHeight() * ratio)
            x, y, w, h = x + (w - rw) / 2, y + (h - rh) / 2, rw, rh
        end
        left, bottom = math.min(left or x, x), math.min(bottom or y, y)
        right, top = math.max(right or x + w, x + w), math.max(top or y + h, y + h)
    end
    if entry.name == "ShapeshiftBarFrame" then
        -- The stock container includes empty margins and space for unused forms.
        local count = GetNumShapeshiftForms and GetNumShapeshiftForms() or 10
        for i = 1, math.min(count, 10) do
            local button = _G["ShapeshiftButton" .. i]
            if button and button:IsShown() then include(button, button.foreverStockRim) end
        end
        if not left and ShapeshiftButton1 then include(ShapeshiftButton1) end
    else
        groupMembers(entry.bounds, include)
    end
    if left then return left, bottom, right - left, top - bottom end
end

local function entryBox(entry)
    local left, bottom, width, height = trimmedRect(entry, entry.frame)
    if not left then return end
    local right, top = left + width, bottom + height
    local function include(member)
        if not member:IsShown() then return end
        local x, y, w, h = trimmedRect(entry, member)
        if not x then return end
        left, bottom = math.min(left, x), math.min(bottom, y)
        right, top = math.max(right, x + w), math.max(top, y + h)
    end
    groupMembers(entry.members, include)
    if entry.boundsOnly then
        local x, y, w, h = boundsRect(entry)
        if x then left, bottom, right, top = x, y, x + w, y + h end
    else
        groupMembers(entry.bounds, include)
    end
    return left, bottom, right, top
end

-- Show real native/ForeverUI frames while Edit Mode is open and restore them on close
local editOpened = {}

local BUFF_PREVIEW_ICONS = {
    "Interface\\Icons\\Spell_Holy_WordFortitude",
    "Interface\\Icons\\Spell_Holy_PrayerofSpirit",
    "Interface\\Icons\\Spell_Holy_PrayerOfShadowProtection",
    "Interface\\Icons\\Spell_Nature_Regeneration",
    "Interface\\Icons\\Spell_Holy_GreaterBlessingofKings",
    "Interface\\Icons\\Spell_Holy_GreaterBlessingofWisdom",
    "Interface\\Icons\\Spell_Holy_GreaterBlessingofSanctuary",
    "Interface\\Icons\\Spell_Magic_MageArmor",
    "Interface\\Icons\\Spell_Holy_MagicalSentry",
    "Interface\\Icons\\Spell_Shadow_AntiMagicShell",
    "Interface\\Icons\\Spell_Holy_PowerWordShield",
    "Interface\\Icons\\Spell_Holy_Renew",
    "Interface\\Icons\\Spell_Nature_Rejuvenation",
    "Interface\\Icons\\Spell_Nature_ResistNature",
    "Interface\\Icons\\Spell_Holy_FlashHeal",
    "Interface\\Icons\\Spell_Nature_BloodLust",
}
local DEBUFF_PREVIEW_ICONS = {
    "Interface\\Icons\\Spell_Shadow_ShadowWordPain",
    "Interface\\Icons\\Spell_Shadow_CurseOfSargeras",
    "Interface\\Icons\\Ability_Rogue_DeadlyPoison",
    "Interface\\Icons\\Ability_Warrior_Sunder",
    "Interface\\Icons\\Spell_Frost_Frostbolt02",
    "Interface\\Icons\\Spell_Fire_Immolation",
    "Interface\\Icons\\Spell_Shadow_AbominationExplosion",
    "Interface\\Icons\\Spell_Nature_StrangleVines",
}
local PREVIEW_DURATIONS = { "28m", "15m", "12m", "8m", "45s", "22s", "14s", "6s" }
local DISPEL_COLORS = {
    { 0.20, 0.60, 1.00 },
    { 0.60, 0.00, 1.00 },
    { 0.60, 0.40, 0.00 },
    { 0.00, 0.60, 0.00 },
    { 0.80, 0.00, 0.00 },
}

local function ensureAuraPreview(entry)
    if entry.auraPreview then return entry.auraPreview end
    local spec = entry.aura
    local isDebuff = spec.prefix == "DebuffButton"
    local icons = isDebuff and DEBUFF_PREVIEW_ICONS or BUFF_PREVIEW_ICONS
    local preview = CreateFrame("Frame", nil, editor)
    preview:SetFrameStrata("MEDIUM")
    preview:SetFrameLevel(20)
    preview:EnableMouse(false)
    preview.icons = {}
    local maxA = spec.max()
    for k = 1, maxA do
        local btn = CreateFrame("Frame", nil, preview)
        btn:SetSize(30, 30)
        btn:EnableMouse(false)
        local tex = btn:CreateTexture(nil, "ARTWORK")
        tex:SetAllPoints(btn)
        tex:SetTexture(icons[((k - 1) % #icons) + 1])
        tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        local border = btn:CreateTexture(nil, "OVERLAY")
        if isDebuff then
            border:SetTexture("Interface\\Buttons\\UI-Debuff-Overlays")
            border:SetTexCoord(0.296875, 0.5703125, 0, 0.515625)
            local c = DISPEL_COLORS[((k - 1) % #DISPEL_COLORS) + 1]
            border:SetVertexColor(c[1], c[2], c[3], 1)
            border:SetPoint("TOPLEFT", -1, 1)
            border:SetPoint("BOTTOMRIGHT", 1, -1)
        else
            border:SetTexture("Interface\\AddOns\\ForeverUI\\Art\\Forever\\Icon-Frame")
            border:SetPoint("TOPLEFT", -2, 2)
            border:SetPoint("BOTTOMRIGHT", 2, -2)
        end
        local dur = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        dur:SetPoint("TOP", btn, "BOTTOM", 0, -1)
        dur:SetTextColor(1, 0.82, 0)
        dur:SetText(PREVIEW_DURATIONS[((k - 1) % #PREVIEW_DURATIONS) + 1])
        btn.icon, btn.border, btn.duration = tex, border, dur
        preview.icons[k] = btn
    end
    preview:Hide()
    entry.auraPreview = preview
    return preview
end

local function layoutAuraPreview(entry)
    if not entry or not entry.aura or not entry.config then return end
    if not editor:IsShown() or entry.config.hidden == true then
        if entry.auraPreview then entry.auraPreview:Hide() end
        return
    end
    local spec, config = entry.aura, entry.config
    local preview = ensureAuraPreview(entry)
    local maxA = spec.max()
    local columns, rows = auraColumns(entry), auraRows(entry)
    local limit = tonumber(config.limit) or maxA
    local count = math.max(1, math.min(maxA, limit, columns * rows))
    local pad = tonumber(config.padding) or 5
    local iconW, iconH = 30, 30
    local stepX, stepY = iconW + pad, iconH + pad + 10
    local dirX = (config.direction == "right") and 1 or -1
    local dirY = (config.wrap == "up") and 1 or -1
    local vert = config.orientation == "vertical"
    local ratio = screenScale(entry.frame)
    preview:SetScale(ratio)
    preview:ClearAllPoints()
    preview:SetPoint("TOPRIGHT", entry.frame, "TOPRIGHT", 0, 0)
    preview:SetSize(iconW, iconH)
    local minX, maxX, minY, maxY
    local isDebuff = spec.prefix == "DebuffButton"
    for k = 1, maxA do
        local btn = preview.icons[k]
        if k <= count then
            local slot = k - 1
            local row = math.floor(slot / columns)
            local col = slot % columns
            local ox = vert and (row * stepX * dirX) or (col * stepX * dirX)
            local oy = vert and (col * stepY * dirY) or (row * stepY * dirY)
            btn:ClearAllPoints()
            btn:SetPoint("TOPRIGHT", preview, "TOPRIGHT", ox, oy)
            if isDebuff and btn.border then
                if config.showDispel == false then btn.border:Hide() else btn.border:Show() end
            end
            btn:Show()
            minX = math.min(minX or (ox - iconW), ox - iconW)
            maxX = math.max(maxX or ox, ox)
            minY = math.min(minY or (oy - iconH - 10), oy - iconH - 10)
            maxY = math.max(maxY or oy, oy)
        else
            btn:Hide()
        end
    end
    preview.count = count
    preview.extents = { minX = minX, maxX = maxX, minY = minY, maxY = maxY }
    preview:Show()
end

local function setArrowDir(tex, dir)
    if dir == "right" then
        tex:SetTexCoord(0, 0, 0, 1, 1, 0, 1, 1)
    elseif dir == "left" then
        tex:SetTexCoord(1, 0, 1, 1, 0, 0, 0, 1)
    elseif dir == "down" then
        tex:SetTexCoord(0, 1, 1, 1, 0, 0, 1, 0)
    elseif dir == "up" then
        tex:SetTexCoord(1, 0, 0, 0, 1, 1, 0, 1)
    end
end

local function updateAuraArrows(entry)
    local overlay = entry and entry.overlay
    if not entry or not entry.aura or not overlay then return end
    if not overlay.dirArrow then
        local d = overlay:CreateTexture(nil, "OVERLAY")
        d:SetTexture("Interface\\MoneyFrame\\Arrow-Right-Up")
        d:SetSize(16, 16)
        d:SetVertexColor(1.0, 0.85, 0.20, 1.0)
        overlay.dirArrow = d
    end
    if not overlay.wrapArrow then
        local w = overlay:CreateTexture(nil, "OVERLAY")
        w:SetTexture("Interface\\MoneyFrame\\Arrow-Right-Up")
        w:SetSize(12, 12)
        w:SetVertexColor(0.78, 0.90, 1.0, 0.92)
        overlay.wrapArrow = w
    end
    local config = entry.config or {}
    if config.hidden == true then
        overlay.dirArrow:Hide()
        overlay.wrapArrow:Hide()
        return
    end
    local vert = config.orientation == "vertical"
    local dir = (config.direction == "right") and "right" or "left"
    local wrap = (config.wrap == "up") and "up" or "down"
    local anchorH = (dir == "right") and "LEFT" or "RIGHT"
    local anchorV = (wrap == "up") and "BOTTOM" or "TOP"
    local pDir = vert and wrap or dir
    local wDir = vert and dir or wrap
    local function placeEdge(tex, edgeDir)
        tex:ClearAllPoints()
        if edgeDir == "left" then
            tex:SetPoint("LEFT", overlay, anchorV .. "RIGHT", 3, anchorV == "TOP" and -10 or 10)
        elseif edgeDir == "right" then
            tex:SetPoint("RIGHT", overlay, anchorV .. "LEFT", -3, anchorV == "TOP" and -10 or 10)
        elseif edgeDir == "down" then
            tex:SetPoint("BOTTOM", overlay, "TOP" .. anchorH, anchorH == "RIGHT" and -10 or 10, 3)
        elseif edgeDir == "up" then
            tex:SetPoint("TOP", overlay, "BOTTOM" .. anchorH, anchorH == "RIGHT" and -10 or 10, -3)
        end
    end
    setArrowDir(overlay.dirArrow, pDir)
    placeEdge(overlay.dirArrow, pDir)
    overlay.dirArrow.dir = pDir
    overlay.dirArrow:Show()

    setArrowDir(overlay.wrapArrow, wDir)
    placeEdge(overlay.wrapArrow, wDir)
    overlay.wrapArrow.dir = wDir
    overlay.wrapArrow:Show()
end

local function enterEditPreviews()
    if InCombatLockdown() then return end
    for _, auraName in ipairs({ "ConsolidatedBuffs", "DebuffButton1" }) do
        local entry = byName[auraName]
        if entry and entry.frame and not (entry.config and entry.config.hidden == true) then
            if auraName == "DebuffButton1" then
                layoutAuras(entry)
            elseif not entry.frame:IsShown() then
                local origAlpha = (entry.frame.GetAlpha and entry.frame:GetAlpha()) or 1
                editOpened[entry.frame] = { kind = "auraanchor", origAlpha = origAlpha }
                if entry.frame.SetAlpha then entry.frame:SetAlpha(0) end
                entry.frame:Show()
            end
            layoutAuraPreview(entry)
        end
    end
    for _, name in ipairs({ "TargetFrame", "FocusFrame", "TargetFrameToT", "FocusFrameToT", "PetFrame" }) do
        local f = _G[name]
        local entry = byName[name]
        if f and not f:IsShown() and not (entry and entry.config and entry.config.hidden == true) then
            local origOnUpdate
            if name == "TargetFrameToT" or name == "FocusFrameToT" then
                origOnUpdate = f.GetScript and f:GetScript("OnUpdate") or nil
                if f.SetScript then f:SetScript("OnUpdate", nil) end
            end
            local wasWatched = UnitWatchRegistered and UnitWatchRegistered(f) or false
            editOpened[f] = { kind = "unit", name = name, unit = f.unit, origOnUpdate = origOnUpdate, wasWatched = wasWatched }
            if wasWatched and UnregisterUnitWatch then UnregisterUnitWatch(f) end
            local port = f.portrait or _G[name .. "Portrait"]
            if port and SetPortraitTexture then SetPortraitTexture(port, "player") end
            local nm = f.name or _G[name .. "TextureFrameName"]
            if nm and nm.SetText then nm:SetText((entry and entry.label) or name) end
            local hb = f.healthbar or _G[name .. "HealthBar"]
            if hb and hb.SetMinMaxValues then hb:SetMinMaxValues(0, 100); hb:SetValue(100) end
            local mb = f.manabar or _G[name .. "ManaBar"]
            if mb and mb.SetMinMaxValues then mb:SetMinMaxValues(0, 100); mb:SetValue(100) end
            local lvl = _G[name .. "TextureFrameLevelText"]
            if lvl and lvl.SetText then lvl:SetText("80"); lvl:Show() end
            f:Show()
        end
    end

    local anyCast = false
    for _, name in ipairs({ "CastingBarFrame", "TargetFrameSpellBar", "FocusFrameSpellBar" }) do
        local bar = _G[name]
        local entry = byName[name]
        local ok = (name == "CastingBarFrame") or (entry and entry.config and entry.config.detached == true)
        if bar and ok and not bar:IsShown() and not (entry and entry.config and entry.config.hidden == true) then
            editOpened[bar] = { kind = "cast", name = name }
            bar.casting, bar.channeling, bar.fadeOut, bar.flash, bar.holdTime = nil, nil, nil, nil, 9999
            if bar.SetMinMaxValues then bar:SetMinMaxValues(0, 100); bar:SetValue(65) end
            if bar.SetAlpha then bar:SetAlpha(1) end
            local txt = _G[name .. "Text"]
            if txt and txt.SetText then txt:SetText(ru and "Огненный шар" or "Fireball") end
            local icon = _G[name .. "Icon"]
            if icon and icon.SetTexture then icon:SetTexture("Interface\\Icons\\Spell_Fire_FlameBolt") end
            bar:Show()
            anyCast = true
        end
    end
    if anyCast and ui.CastBar and ui.CastBar.Apply then ui.CastBar.Apply() end

    if LootFrame and not LootFrame:IsShown() then
        editOpened[LootFrame] = { kind = "loot", name = "LootFrame" }
        local sampleLoot = {
            { icon = "Interface\\Icons\\INV_Sword_39", text = ru and "Клинок предпросмотра" or "Preview Blade" },
            { icon = "Interface\\Icons\\INV_Misc_Gem_Bloodstone_01", text = ru and "Самоцвет" or "Gemstone" },
        }
        for i = 1, 2 do
            local btn = _G["LootButton" .. i]
            if btn then
                local it = _G["LootButton" .. i .. "IconTexture"]
                if it and it.SetTexture then it:SetTexture(sampleLoot[i].icon) end
                local tx = _G["LootButton" .. i .. "Text"]
                if tx and tx.SetText then tx:SetText(sampleLoot[i].text) end
                btn:Show()
            end
        end
        for i = 3, LOOTFRAME_NUMBUTTONS or 4 do
            local btn = _G["LootButton" .. i]
            if btn then btn:Hide() end
        end
        LootFrame:Show()
        if ui.Loot and ui.Loot.Apply then ui.Loot.Apply() end
    end

    local durEntry = byName.DurabilityFrame
    if DurabilityFrame and not DurabilityFrame:IsShown() and not (durEntry and durEntry.config and durEntry.config.hidden == true) then
        editOpened[DurabilityFrame] = { kind = "durability", name = "DurabilityFrame" }
        DurabilityFrame:Show()
    end
end

local function exitEditPreviews()
    for _, auraName in ipairs({ "ConsolidatedBuffs", "DebuffButton1" }) do
        local entry = byName[auraName]
        if entry and entry.auraPreview then entry.auraPreview:Hide() end
    end
    for f, info in pairs(editOpened) do
        editOpened[f] = nil
        if info.origOnUpdate and f.SetScript then f:SetScript("OnUpdate", info.origOnUpdate) end
        local function restore()
            if info.kind == "auraanchor" then
                if f.SetAlpha and info.origAlpha ~= nil then f:SetAlpha(info.origAlpha) end
                f:Hide()
                if BuffFrame_UpdateAllBuffAnchors then BuffFrame_UpdateAllBuffAnchors() end
            elseif info.kind == "unit" then
                if info.wasWatched and RegisterUnitWatch then RegisterUnitWatch(f) end
                if not (UnitExists and info.unit and UnitExists(info.unit)) then
                    f:Hide()
                elseif UnitFrame_Update then
                    UnitFrame_Update(f)
                end
            elseif info.kind == "cast" then
                if not f.casting and not f.channeling then f:Hide() end
            elseif info.kind == "loot" then
                if not (GetNumLootItems and GetNumLootItems() > 0) then
                    f.foreverClosingPreview = true
                    f:Hide()
                    f.foreverClosingPreview = nil
                end
            else
                f:Hide()
            end
        end
        if InCombatLockdown() and info.kind == "unit" and ui.RunOutOfCombat then
            ui.RunOutOfCombat("editPreview_" .. info.name, restore)
        else
            restore()
        end
    end
end

-- Free positioning: no forced auto-docking or overlap push-out.
local refreshOverlay

local function apply(entry)
    if entry.bar and not InCombatLockdown() then applyBar(entry) end
    applyShown(entry)
    if entry.removed or entry.docked or held(entry) then return end
    if entry.castOwner and entry.config.detached ~= true then return end
    local saved = entry.config.scale
    if entry.castOwner and not number(saved) then
        saved = displayedScale(entry)
        entry.config.scale = saved
    end
    if entry.fixedScale then
        entry.config.scale = entry.fixedScale
        saved = entry.fixedScale
    end
    if not entry.slider and number(saved) and saved >= 0.4 and saved <= 2 then setScale(entry, saved) end
    local position = getPosition(entry)
    if entry.castOwner and not position then
        local left, bottom, width, height = rect(entry.frame)
        if not left then
            left, bottom = rect(entry.castOwner.frame)
            if not left then return end
            left, height = left + 25, 7
            width = entry.frame:GetWidth() * screenScale(entry.frame)
        end
        position = { left + width - UIParent:GetRight(), bottom + height - UIParent:GetTop() }
        entry.config.position = position
    end
    if position then
        move(entry, position[1], position[2])
        unmanage(entry)
    end
end

refreshOverlay = function(entry)
    local overlay = entry.overlay
    if not overlay or dragging == entry then return end
    if entry.removed or (entry.isActive and not entry.isActive()) then
        overlay:Hide()
        return
    end
    if not entry.artShown and entry.config and entry.config.hidden == true then
        overlay:Hide()
        if entry.auraPreview then entry.auraPreview:Hide() end
        return
    end
    local left, bottom, width, height = trimmedRect(entry, entry.frame)
    if not left or held(entry) or (entry.castOwner and entry.config.detached ~= true) then
        overlay:Hide()
        return
    end
    local right, top = left + width, bottom + height
    local off = entry.artShown and not entry.artShown()
    if overlay.label then
        overlay.label:SetText(off and (entry.label .. (ru and " (скрыт)" or " (hidden)")) or entry.label)
        overlay.label:SetAlpha(off and 0.6 or 1)
    end
    local visible = entry.artShown ~= nil or entry.frame:IsVisible()
    local contentLevel
    local function include(member)
        if not member:IsShown() then return end
        local x, y, w, h = trimmedRect(entry, member)
        if not x then return end
        left, bottom = math.min(left, x), math.min(bottom, y)
        right, top = math.max(right, x + w), math.max(top, y + h)
        visible = visible or member:IsVisible()
    end
    groupMembers(entry.members, include)
    if entry.aura and entry.auraPreview and entry.auraPreview:IsShown() and entry.auraPreview.extents then
        local ext = entry.auraPreview.extents
        local fl, fb, fw, fh = rect(entry.frame)
        if fl then
            local ratio = screenScale(entry.frame)
            local ax, ay = fl + fw, fb + fh
            left, right = ax + ext.minX * ratio, ax + ext.maxX * ratio
            bottom, top = ay + ext.minY * ratio, ay + ext.maxY * ratio
            visible = true
        end
    elseif entry.boundsOnly or entry.name == "ShapeshiftBarFrame" then
        local x, y, w, h, level = boundsRect(entry)
        if not x and entry.name == "LootFrame" then overlay:Hide() return end
        contentLevel = level
        if x then left, bottom, right, top = x, y, x + w, y + h end
    else
        groupMembers(entry.bounds, include)
    end
    local level = (visible and 80 or 40) + ((right - left) * (top - bottom) < 6500 and 10 or 0)
    overlay:SetFrameLevel(contentLevel and math.max(level, contentLevel + 1) or level)
    overlay:ClearAllPoints()
    overlay:SetSize(math.max(26, right - left), math.max(22, top - bottom))
    overlay:SetPoint("CENTER", UIParent, "BOTTOMLEFT", (left + right) / 2, (bottom + top) / 2)
    overlay:Show()
    if entry.aura then updateAuraArrows(entry) end
end

local function schedule()
    if not settings then return end
    driver:SetScript("OnUpdate", function(self)
        self:SetScript("OnUpdate", nil)
        if InCombatLockdown() then return end
        for _, entry in ipairs(entries) do
            if entry ~= dragging and not entry.moving then apply(entry) end
        end
        if ui.ActionBars and ui.ActionBars.LayoutForeverBars then ui.ActionBars.LayoutForeverBars() end
        if editor:IsShown() then
            for _, entry in ipairs(entries) do
                if entry.aura then layoutAuraPreview(entry) end
                refreshOverlay(entry)
            end
        end
    end)
end
ui.RefreshEditLayout = schedule

local function showValue(value)
    ForeverStockUIEditScaleText:SetText((ru and "Масштаб" or "Scale") .. "  " .. value .. "%")
end

local function configureScale(entry)
    selected = nil
    local low, high, step = 40, 200, 1
    local value = math.floor(displayedScale(entry) * 100 + 0.5)
    -- A fixed scale (the micro menu): the slider stands still at that value.
    if entry.fixedScale then
        value = math.floor(entry.fixedScale * 100 + 0.5)
        low, high = value, value
    end
    if entry.slider then
        low, high = entry.slider:GetMinMaxValues()
        step = entry.slider:GetValueStep()
        value = entry.slider:GetValue()
    end
    scale:SetMinMaxValues(low, high)
    scale:SetValueStep(step)
    ForeverStockUIEditScaleLow:SetText(low .. "%")
    ForeverStockUIEditScaleHigh:SetText(high .. "%")
    scale:SetValue(value)
    showValue(value)
    selected = entry
end

local settingBar = false

local function showBarValues(entry)
    settingBar = true
    if entry.aura then
        local max, columns, maxRows, rows = entry.aura.max(), auraColumns(entry), auraMaxRows(entry), auraRows(entry)
        countSlider:SetMinMaxValues(1, max)
        ForeverStockUIEditCountHigh:SetText(max)
        countSlider:SetValue(columns)
        rowsSlider:SetMinMaxValues(1, maxRows)
        rowsSlider:SetValue(rows)
        ForeverStockUIEditRowsHigh:SetText(maxRows)
        ForeverStockUIEditCountText:SetText((ru and "В ряду" or "Per row") .. "  " .. columns)
        ForeverStockUIEditRowsText:SetText((ru and "Рядов" or "Rows") .. "  " .. rows)
        settingBar = false
        return
    end
    local count, rows = barCount(entry), barRows(entry)
    local max = barMax(entry)
    countSlider:SetMinMaxValues(1, max)
    ForeverStockUIEditCountHigh:SetText(max)
    countSlider:SetValue(count)
    rowsSlider:SetMinMaxValues(1, count)
    rowsSlider:SetValue(rows)
    ForeverStockUIEditRowsHigh:SetText(count)
    ForeverStockUIEditCountText:SetText((ru and "Ячеек" or "Buttons") .. "  " .. count)
    ForeverStockUIEditRowsText:SetText((ru and "Рядов" or "Rows") .. "  " .. rows)
    settingBar = false
end

local function configureBar(entry)
    if (entry.bar or entry.aura) and entry.config then
        showBarValues(entry)
        countSlider:Show()
        rowsSlider:Show()
    else
        countSlider:Hide()
        rowsSlider:Hide()
    end
end

local function barChanged(slider)
    local entry = selected
    if settingBar or not entry or InCombatLockdown() then return end
    if entry.aura then
        local value = math.floor(slider:GetValue() + 0.5)
        if slider == countSlider then
            -- "All rows" stays all rows when the row width changes.
            local all = entry.config.rows == nil
            entry.config.columns = value
            if not all and auraRows(entry) >= auraMaxRows(entry) then entry.config.rows = nil end
        else
            entry.config.columns = auraColumns(entry)
            entry.config.rows = value < auraMaxRows(entry) and value or nil
        end
        layoutAuras(entry)
        showBarValues(entry)
        schedule()
        return
    end
    if not entry.bar then return end
    entry.config.count = math.floor(countSlider:GetValue() + 0.5)
    entry.config.rows = math.min(entry.config.count, math.floor(rowsSlider:GetValue() + 0.5))
    applyBar(entry)
    showBarValues(entry)
    schedule()
end
countSlider:SetScript("OnValueChanged", barChanged)
rowsSlider:SetScript("OnValueChanged", barChanged)

scale:SetScript("OnValueChanged", function(_, value)
    if not selected or InCombatLockdown() or held(selected) then return end
    value = math.floor(value + 0.5)
    if selected.fixedScale then
        value = math.floor(selected.fixedScale * 100 + 0.5)
        setScale(selected, selected.fixedScale)
    elseif selected.slider then
        selected.slider:SetValue(value)
        value = selected.slider:GetValue()
    elseif not selected.changeScale or not selected.changeScale(value / 100) then
        selected.config.scale = value / 100
        setScale(selected, value / 100)
        if selected.native and not getPosition(selected) then windows.Apply(selected.frame) end
    end
    showValue(value)
    schedule()
end)

local reset = button(options, 104, ru and "Сбросить" or "Reset", function()
    if not selected or InCombatLockdown() or held(selected) then return end
    local entry = selected
    entry.config.scale = nil
    if entry.bar then
        entry.config.count, entry.config.rows = nil, nil
        applyBar(entry)
    elseif entry.aura then
        entry.config.columns, entry.config.rows = nil, nil
        entry.config.orientation, entry.config.wrap, entry.config.direction = nil, nil, nil
        entry.config.padding, entry.config.limit, entry.config.showDispel = nil, nil, nil
        if entry.aura.prefix == "BuffButton" and BuffFrame_UpdateAllBuffAnchors then BuffFrame_UpdateAllBuffAnchors() end
        layoutAuras(entry)
        layoutAuraPreview(entry)
    end
    resetPosition(entry)
    if entry.slider then
        entry.slider:SetValue(entry.slider.foreverDefault)
    elseif entry.castOwner then
        entry.frame:SetScale(entry.nativeScale)
        if Target_Spellbar_AdjustPosition then Target_Spellbar_AdjustPosition(entry.frame) end
    elseif entry.fixedScale then
        entry.config.scale = entry.fixedScale
        setScale(entry, entry.fixedScale)
    else
        setScale(entry, entry.defaultScale)
    end
    if entry.native then windows.Apply(entry.frame) end
    if UIParent_ManageFramePositions then UIParent_ManageFramePositions() end
    configureScale(entry)
    configureBar(entry)
    schedule()
end)
reset:SetPoint("BOTTOMLEFT", 12, 10)

local function openCategory(category)
    ui.OpenOptions(category)
end

local extra = button(options, 142, ru and "Все настройки" or "More settings", function()
    local category = selected and selected.panel
    if not category or InCombatLockdown() then return end
    editor:Hide()
    openCategory(category)
end)
extra:SetPoint("BOTTOMRIGHT", -12, 10)

local close = ui.Widgets and ui.Widgets.CloseButton(options, function() options:Hide() end)
    or CreateFrame("Button", nil, options, "UIPanelCloseButton")
close:SetPoint("TOPRIGHT", -4, -4)
close:SetScript("OnClick", function() options:Hide() end)

shown:SetScript("OnClick", function(self)
    local entry = selected
    if not entry or not entry.config or entry.noToggle or InCombatLockdown() then
        self:SetChecked(not (entry and entry.config and entry.config.hidden))
        return
    end
    entry.config.hidden = not self:GetChecked() or nil
    applyShown(entry)
    refreshOverlay(entry)
    if entry.onShownChanged then entry.onShownChanged() end
    schedule()
end)

detach:SetScript("OnClick", function(self)
    local entry = selected and selected.castBar
    if not entry or InCombatLockdown() then return end
    entry.config.detached = self:GetChecked() and true or false
    if entry.config.detached then
        apply(entry)
    else
        restorePoints(entry)
        entry.frame:SetScale(entry.nativeScale)
        if Target_Spellbar_AdjustPosition then Target_Spellbar_AdjustPosition(entry.frame) end
    end
    schedule()
end)

local SNAP_TOL = 7
local selectedEntry, sessionSnapshot, sessionDirty

local function markDirty()
    sessionDirty = true
    if ui.EditMode and ui.EditMode._onStateChanged then ui.EditMode._onStateChanged() end
end

local function selectEntry(entry)
    if selectedEntry == entry then return end
    local prev = selectedEntry
    selectedEntry = entry
    if prev and prev.overlay and prev.overlay.paint then prev.overlay.paint(false) end
    if entry and entry.overlay and entry.overlay.paint then entry.overlay.paint(false) end
    if ui.EditMode and ui.EditMode._onSelectionChanged then ui.EditMode._onSelectionChanged(entry) end
end

local function computeSnap(entry, boxLeft, boxBottom, width, height)
    if (IsAltKeyDown and IsAltKeyDown()) or not (settings and settings.editSnap) then
        return 0, 0, nil, nil
    end
    local boxRight, boxTop = boxLeft + width, boxBottom + height
    local cx, cy = boxLeft + width / 2, boxBottom + height / 2
    local ux, uy = UIParent:GetCenter()
    local screenL, screenB = UIParent:GetLeft() or 0, UIParent:GetBottom() or 0
    local screenR, screenT = UIParent:GetRight() or UIParent:GetWidth(), UIParent:GetTop() or UIParent:GetHeight()

    local bestDX, bestXAbs, xGuide = 0, SNAP_TOL + 0.001, nil
    local bestDY, bestYAbs, yGuide = 0, SNAP_TOL + 0.001, nil

    local function tryX(dx, xCoord, low, high, isFull, isCenter)
        local adx = math.abs(dx)
        if adx <= SNAP_TOL and adx < bestXAbs then
            bestDX, bestXAbs = dx, adx
            xGuide = { x = xCoord, low = low, high = high, full = isFull, center = isCenter }
        end
    end
    local function tryY(dy, yCoord, low, high, isFull, isCenter)
        local ady = math.abs(dy)
        if ady <= SNAP_TOL and ady < bestYAbs then
            bestDY, bestYAbs = dy, ady
            yGuide = { y = yCoord, low = low, high = high, full = isFull, center = isCenter }
        end
    end

    -- 1. Screen center & edges
    if ux then tryX(ux - cx, ux, screenB, screenT, true, true) end
    if uy then tryY(uy - cy, uy, screenL, screenR, true, true) end
    tryX(screenL - boxLeft, screenL, screenB, screenT, true, false)
    tryX(screenR - boxRight, screenR, screenB, screenT, true, false)
    tryY(screenB - boxBottom, screenB, screenL, screenR, true, false)
    tryY(screenT - boxTop, screenT, screenL, screenR, true, false)

    -- 2. Other visible elements: flush edges, aligned edges, aligned centers
    for _, other in ipairs(entries) do
        if other ~= entry and other.overlay and other.overlay:IsShown() then
            local ol, ob, ow, oh = rect(other.overlay)
            if ol and ow and oh then
                local oright, otop = ol + ow, ob + oh
                local ocx, ocy = ol + ow / 2, ob + oh / 2
                local spanVLow, spanVHigh = math.min(boxBottom, ob), math.max(boxTop, otop)
                local spanHLow, spanHHigh = math.min(boxLeft, ol), math.max(boxRight, oright)
                tryX(oright - boxLeft, oright, spanVLow, spanVHigh, false, false)
                tryX(ol - boxRight, ol, spanVLow, spanVHigh, false, false)
                tryX(ol - boxLeft, ol, spanVLow, spanVHigh, false, false)
                tryX(oright - boxRight, oright, spanVLow, spanVHigh, false, false)
                tryX(ocx - cx, ocx, spanVLow, spanVHigh, false, false)

                tryY(otop - boxBottom, otop, spanHLow, spanHHigh, false, false)
                tryY(ob - boxTop, ob, spanHLow, spanHHigh, false, false)
                tryY(ob - boxBottom, ob, spanHLow, spanHHigh, false, false)
                tryY(otop - boxTop, otop, spanHLow, spanHHigh, false, false)
                tryY(ocy - cy, ocy, spanHLow, spanHHigh, false, false)
            end
        end
    end

    -- 3. Grid line fallback when Show Grid is enabled and no element/screen snap matched
    if settings.editGrid then
        local step = settings.editGridSpacing or 32
        if not xGuide and ux then
            local k = math.floor((boxLeft - ux) / step + 0.5)
            local gx = ux + k * step
            tryX(gx - boxLeft, gx, screenB, screenT, true, false)
        end
        if not yGuide and uy then
            local k = math.floor((boxTop - uy) / step + 0.5)
            local gy = uy + k * step
            tryY(gy - boxTop, gy, screenL, screenR, true, false)
        end
    end

    return bestDX, bestDY, xGuide, yGuide
end

local function updateGuides(xGuide, yGuide)
    if not editor:IsShown() then
        hideGuides()
        return
    end
    local ux, uy = UIParent:GetCenter()
    if xGuide then
        guideV:ClearAllPoints()
        if xGuide.center then
            guideV:SetVertexColor(1, 0.20, 0.20, 0.95)
            guideV:SetPoint("TOP", guides, "TOP", 0, 0)
            guideV:SetPoint("BOTTOM", guides, "BOTTOM", 0, 0)
        elseif xGuide.full then
            guideV:SetVertexColor(1, 0.18, 0.18, 0.95)
            guideV:SetPoint("TOP", guides, "TOP", xGuide.x - (ux or 0), 0)
            guideV:SetPoint("BOTTOM", guides, "BOTTOM", xGuide.x - (ux or 0), 0)
        else
            guideV:SetVertexColor(1, 0.18, 0.18, 0.95)
            guideV:SetPoint("TOP", guides, "BOTTOM", xGuide.x - (ux or 0), xGuide.high)
            guideV:SetPoint("BOTTOM", guides, "BOTTOM", xGuide.x - (ux or 0), xGuide.low)
        end
        guideV:Show()
    else
        guideV:Hide()
    end
    if yGuide then
        guideH:ClearAllPoints()
        if yGuide.center then
            guideH:SetVertexColor(1, 0.20, 0.20, 0.95)
            guideH:SetPoint("LEFT", guides, "LEFT", 0, 0)
            guideH:SetPoint("RIGHT", guides, "RIGHT", 0, 0)
        elseif yGuide.full then
            guideH:SetVertexColor(1, 0.18, 0.18, 0.95)
            guideH:SetPoint("LEFT", guides, "LEFT", 0, yGuide.y - (uy or 0))
            guideH:SetPoint("RIGHT", guides, "RIGHT", 0, yGuide.y - (uy or 0))
        else
            guideH:SetVertexColor(1, 0.18, 0.18, 0.95)
            guideH:SetPoint("LEFT", guides, "LEFT", yGuide.low, yGuide.y - (uy or 0))
            guideH:SetPoint("RIGHT", guides, "LEFT", yGuide.high, yGuide.y - (uy or 0))
        end
        guideH:Show()
    else
        guideH:Hide()
    end
    if xGuide or yGuide then guides:Show() else guides:Hide() end
end

local function preview(entry)
    local left, bottom = entry.overlay:GetCenter()
    if not left or not bottom or InCombatLockdown() then return end
    local width, height = entry.overlay:GetSize()
    entry.x = entry.startX + left - entry.handleX
    entry.y = entry.startY + bottom - entry.handleY
    local boxLeft, boxBottom = left - width / 2, bottom - height / 2
    local dx, dy, xGuide, yGuide = computeSnap(entry, boxLeft, boxBottom, width, height)
    entry.x = entry.x + dx
    entry.y = entry.y + dy
    updateGuides(xGuide, yGuide)
    move(entry, entry.x, entry.y)
    if ui.ActionBars and ui.ActionBars.LayoutForeverBars then ui.ActionBars.LayoutForeverBars() end
end

local function stopDrag(commit)
    local entry = dragging
    if not entry then return end
    local detached = draggingDetached
    entry.overlay:StopMovingOrSizing()
    if entry.name == "LootFrame" then entry.overlay:SetClampedToScreen(false) end
    entry.overlay:SetScript("OnUpdate", nil)
    hideGuides()
    if commit and not InCombatLockdown() then
        preview(entry)
        hideGuides()
        if entry.x then
            local position = { entry.x, entry.y }
            if entry.legacy then
                settings[entry.legacy] = position
            else
                entry.config.position = position
            end
            if entry.onDragStop then entry.onDragStop() end
            markDirty()
        end
        for _, item in ipairs(detached or {}) do
            if item.entry.legacy then
                settings[item.entry.legacy] = { item.x, item.y }
            elseif item.entry.config then
                item.entry.config.position = { item.x, item.y }
            end
            unmanage(item.entry)
            if item.entry.onDragStop then item.entry.onDragStop() end
            refreshOverlay(item.entry)
        end
    else
        for _, item in ipairs(detached or {}) do
            restorePoints(item.entry)
            refreshOverlay(item.entry)
        end
        entry.cancelled = true
    end
    dragging, draggingDetached = nil, nil
    schedule()
end

local layoutLabel = editor:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
layoutLabel:SetPoint("TOPLEFT", 16, -174) -- under the "No bar background or gryphons" row
layoutLabel:SetText(ru and "Раскладка панелей:" or "Bar layout:")
local layoutClassic = button(editor, 112, ru and "Классика" or "Classic", function() ui.ApplyEditLayout("classic") end)
layoutClassic:SetPoint("LEFT", layoutLabel, "RIGHT", 10, 0)
local layoutRetail = button(editor, 112, "Retail", function() ui.ApplyEditLayout("retail") end)
layoutRetail:SetPoint("LEFT", layoutClassic, "RIGHT", 6, 0)

local resetAll = button(editor, 172, ru and "Сбросить все позиции" or "Reset all positions", function()
    if InCombatLockdown() then return end
    stopDrag(true)
    for name, config in pairs(layout) do
        if not byName[name] and type(config) == "table" then config.position = nil end
    end
    for _, entry in ipairs(entries) do
        if resetPosition(entry) then
            if entry.native then windows.Apply(entry.frame) end
            if entry.castOwner and Target_Spellbar_AdjustPosition then Target_Spellbar_AdjustPosition(entry.frame) end
        end
    end
    if UIParent_ManageFramePositions then UIParent_ManageFramePositions() end
    markDirty()
    schedule()
end)
resetAll:SetPoint("BOTTOMLEFT", 16, 10)

-- Layout presets ------------------------------------------------------------------------------------------------
-- "classic" gives the stock positions back; "retail" stacks the bars in the bottom centre (see EditLayouts.lua).
local layoutKeys = {
    xp = "MainMenuExpBar", xpMax = "MainMenuBarMaxLevelBar", main = "MainMenuBar", bl = "MultiBarBottomLeft",
    br = "MultiBarBottomRight", stance = "ShapeshiftBarFrame", pet = "PetActionBarFrame",
    totem = "MultiCastActionBarFrame", micro = "CharacterMicroButton", bags = "MainMenuBarBackpackButton",
}
local layoutWait = CreateFrame("Frame")

local function contentRect(entry, buttonPrefix)
    local left, bottom, width, height = rect(entry.frame)
    if not left then return end
    local frameLeft, frameBottom = left, bottom
    local right, top = left + width, bottom + height
    local function include(frame, reset)
        local x, y, w, h = rect(frame)
        if not x then return end
        if reset then
            left, bottom, right, top = x, y, x + w, y + h
            reset = false
        else
            left, bottom = math.min(left, x), math.min(bottom, y)
            right, top = math.max(right, x + w), math.max(top, y + h)
        end
        return true
    end
    if entry.boundsOnly then
        local x, y, w, h = boundsRect(entry)
        if not x then return end
        left, bottom, right, top = x, y, x + w, y + h
    elseif buttonPrefix then
        local found
        for i = 1, 12 do
            local button = _G[buttonPrefix .. i]
            if button and include(button, not found) then found = true end
        end
        if not found then return end
    else
        groupMembers(entry.members, include)
        groupMembers(entry.bounds, include)
    end
    return left, bottom, right - left, top - bottom, frameLeft, frameBottom, width, height
end

local function measureLayout()
    local measures = {}
    for key, name in pairs(layoutKeys) do
        local entry = byName[name]
        if entry and entry.config then
            local left, bottom, width, height, frameLeft, frameBottom, frameWidth, frameHeight =
                contentRect(entry, key == "main" and "ActionButton" or nil)
            if left then
                measures[key] = { shown = entry.frame:IsShown(), w = width, h = height, ox = left - frameLeft,
                    oy = bottom - frameBottom, fw = frameWidth, fh = frameHeight, scale = entry.frame:GetScale() }
                -- The Retail XP bar is a fixed 10 px high once restyled.
                if key == "xp" or key == "xpMax" then measures[key].h = 10 end
            end
        end
    end
    return measures
end

-- The Retail look hides the stock bar art; the gryphons move to the button row. The winged slot backdrops of
-- the main bar stay in both layouts.
local swapGryphonSpots -- defined with the gryphon entries below
local function setBarArt(classic)
    local previous = settings.barLayout == "retail" and "retail" or "classic"
    settings.barLayout = classic and "classic" or "retail"
    if swapGryphonSpots and previous ~= settings.barLayout then swapGryphonSpots(previous) end
    settings.showGryphons = true
    settings.barSlotBackgrounds = true
    if ui.ActionBars then ui.ActionBars.Apply() end
    if ui.UnitFrames and ui.UnitFrames.ApplyLayout then ui.UnitFrames.ApplyLayout() end
    if ui.Minimap and ui.Minimap.ApplyLayout then ui.Minimap.ApplyLayout() end
    if ui.Chat and ui.Chat.ApplyLayout then ui.Chat.ApplyLayout() end
    if ui.Performance and ui.Performance.Apply then ui.Performance.Apply() end
end

local function resetLayoutFrames()
    for _, name in pairs(layoutKeys) do
        local entry = byName[name]
        if entry and entry.config then
            entry.config.scale = nil
            resetPosition(entry)
            setScale(entry, entry.defaultScale)
        end
    end
    if UIParent_ManageFramePositions then UIParent_ManageFramePositions() end
end

local function applyRetailLayout()
    settings.fpsPosition = nil
    settings.pingPosition = nil
    for _, pName in ipairs({ "ForeverStockUI_fps", "ForeverStockUI_ping" }) do
        if byName[pName] then resetPosition(byName[pName]) end
    end
    local result = ui.ComputeRetailLayout(measureLayout(), UIParent:GetWidth())
    local right, top = UIParent:GetRight(), UIParent:GetTop()
    for key, place in pairs(result) do
        local entry = byName[layoutKeys[key]]
        if entry then
            if place.scale then entry.config.scale = place.scale end
            if place.resizeWidth then settings.barXpWidth = place.resizeWidth end
            entry.config.position = { place.left + place.width - right, place.bottom + place.height - top }
        end
    end
    setBarArt(false)
    schedule()
end

function ui.ApplyEditLayout(name)
    if InCombatLockdown() or not settings then return false end
    stopDrag(true)
    resetLayoutFrames()
    layoutWait:SetScript("OnUpdate", nil)
    if name == "retail" then
        -- The Retail look first (smaller micro buttons with their own spacing, the big backpack), so the frames
        -- are measured as they will be shown; then measure once the layout has settled after the reset.
        -- The reputation bar has no Retail spot of its own: it follows the XP bar (applyRepBar in StockPanels.lua).
        local rep = byName.ReputationWatchBar
        if rep and rep.config then resetPosition(rep) end
        setBarArt(false)
        local frames = 0
        layoutWait:SetScript("OnUpdate", function(self)
            frames = frames + 1
            if frames < 2 then return end
            self:SetScript("OnUpdate", nil)
            if not InCombatLockdown() then applyRetailLayout() end
        end)
    else
        setBarArt(true)
        schedule()
    end
    return true
end

local ROUNDED_ART = "Interface\\AddOns\\ForeverUI\\Art\\Forever\\EditMode-Rounded"

local function createOverlay(entry)
    local overlay = CreateFrame("Button", nil, editor)
    overlay:SetFrameStrata("HIGH")
    overlay:SetMovable(true)
    -- Clamping just the handle shifts it away from the loot window at screen edges.
    overlay:SetClampedToScreen(entry.name ~= "LootFrame")
    overlay:EnableMouse(true)
    overlay:RegisterForDrag("LeftButton")
    overlay:RegisterForClicks("RightButtonUp")
    local useSmooth = ui.Widgets and ui.Widgets.NineSliceOverlay
    local roundedSlice
    if useSmooth then
        roundedSlice = ui.Widgets.NineSliceOverlay(overlay, ROUNDED_ART, 10, 16 / 64)
    else
        overlay:SetBackdrop(overlayBackdrop)
    end
    local function paint(hover)
        local isSel = selectedEntry == entry
        local r, g, b, a = settingColor("editOverlayColor", { 0.26, 0.64, 0.95, 0.36 })
        if useSmooth then
            if isSel then
                roundedSlice:SetVertexColor(1.0, 0.88, 0.30, 0.98)
            elseif hover then
                roundedSlice:SetVertexColor(math.min(1, r + 0.28), math.min(1, g + 0.24), math.min(1, b + 0.05), 0.98)
            else
                roundedSlice:SetVertexColor(math.min(1, r + 0.12), math.min(1, g + 0.14), math.min(1, b + 0.05), 0.88)
            end
        else
            if isSel then
                overlay:SetBackdropColor(0.95, 0.78, 0.25, 0.32)
                overlay:SetBackdropBorderColor(1, 0.85, 0.30, 0.95)
            else
                overlay:SetBackdropColor(r, g, b, hover and math.min(1, a + 0.14) or a)
                overlay:SetBackdropBorderColor(math.min(1, r + 0.3), math.min(1, g + 0.18), math.min(1, b + 0.05), 0.60)
            end
        end
    end
    overlay.paint = paint
    paint(false)
    local label = overlay:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("CENTER")
    label:SetTextColor(1, 1, 1)
    label:SetText(entry.label)
    overlay.label = label
    overlay:SetScript("OnEnter", function() paint(true) end)
    overlay:SetScript("OnLeave", function() paint(false) end)
    overlay:SetScript("OnClick", function()
        if InCombatLockdown() or held(entry) then return end
        selectEntry(entry)
        -- Frames with their own settings page (tracker groups, raid frames) open it at once,
        -- unless EditModePopups handles all frames uniformly.
        if ui.EditModePopups and ui.EditModePopups.Open then
            options:Hide()
            ui.EditModePopups.Open(entry)
            return
        end
        if entry.onRightClick then
            options:Hide()
            entry.onRightClick()
            return
        end
        configureScale(entry)
        title:SetText(entry.label)
        configureBar(entry)
        local height = entry.castBar and 156 or ((entry.bar or entry.aura) and 204 or 128)
        if entry.config and not entry.noToggle then
            shown:SetChecked(entry.config.hidden ~= true)
            shown:Show()
            height = height + 28
        else
            shown:Hide()
        end
        options:SetHeight(height)
        if entry.castBar then
            detach:Show()
            detach:SetChecked(entry.castBar.config.detached == true)
        else
            detach:Hide()
        end
        if entry.panel ~= nil then extra:Show() else extra:Hide() end
        options:Show()
    end)
    local function isAnchoredTo(frame, ancestor)
        if not frame or not ancestor or not frame.GetNumPoints then return false end
        for i = 1, frame:GetNumPoints() do
            local rel = select(2, frame:GetPoint(i))
            local seen = {}
            while rel and rel ~= UIParent and not seen[rel] do
                if rel == ancestor then return true end
                seen[rel] = true
                rel = rel.GetParent and rel:GetParent() or nil
            end
        end
        return false
    end
    local function detachClientDependents(target)
        local list = {}
        for _, peer in ipairs(entries) do
            if peer ~= target and peer.frame and not peer.removed and not held(peer)
                and not peer.dockParent and not getPosition(peer) and not peer.castOwner
                and not (peer.config and peer.config.hidden == true)
                and peer.frame:IsShown() and isAnchoredTo(peer.frame, target.frame) then
                local left, bottom, width, height = rect(peer.frame)
                if left then
                    local px = left + width - UIParent:GetRight()
                    local py = bottom + height - UIParent:GetTop()
                    move(peer, px, py)
                    list[#list + 1] = { entry = peer, x = px, y = py }
                end
            end
        end
        return list
    end
    overlay:SetScript("OnDragStart", function(self)
        if InCombatLockdown() or held(entry) then return end
        selectEntry(entry)
        local left, bottom, width, height = rect(entry.frame)
        if not left then return end
        entry.startX = left + width - UIParent:GetRight()
        entry.startY = bottom + height - UIParent:GetTop()
        entry.handleX, entry.handleY = self:GetCenter()
        if not entry.handleX then return end
        dragging = entry
        draggingDetached = detachClientDependents(entry)
        entry.x, entry.y = nil, nil
        if entry.onDragStart then entry.onDragStart() end
        if entry.name == "LootFrame" then self:SetClampedToScreen(true) end
        self:StartMoving()
        self:SetScript("OnUpdate", function() preview(entry) end)
    end)
    overlay:SetScript("OnDragStop", function() stopDrag(true) end)
    entry.overlay = overlay
end

function ui.RegisterEditFrame(frame, label, category, slider, legacyPosition, layoutKey)
    local name = layoutKey or (frame and frame:GetName())
    if not name then return end
    local entry = byName[name]
    if not entry then
        entry = { frame = frame, label = label, name = name, defaultScale = frame:GetScale() }
        byName[name] = entry
        entries[#entries + 1] = entry
        frame:HookScript("OnShow", schedule)
    end
    entry.label = label or entry.label
    entry.panel, entry.slider, entry.legacy = category, slider, legacyPosition
    if layout then
        if type(layout[name]) ~= "table" then layout[name] = {} end
        entry.config = layout[name]
        schedule()
    end
    -- Frames registered while the editor is open (a newly added meter window) get their overlay at once.
    if editor:IsShown() and not entry.overlay then createOverlay(entry) end
    return entry
end

-- The saved spot of a stock unit frame goes back to the client (its own mover took the frame). Said in the chat,
-- with the reason, so a spot that disappears can be traced.
local function releaseToClient(entry, reason)
    if not entry.config or not getPosition(entry) then return end
    entry.config.position, entry.points = nil, nil
    if ui.Print then
        ui.Print((ru and "позиция «%s» передана клиенту (%s)." or "the spot of \"%s\" went back to the client (%s)."):format(
            entry.label or entry.name, reason))
    end
end

local function add(name, russian, english, members)
    local entry = ui.RegisterEditFrame(_G[name], ru and russian or english)
    if not entry then return end
    entry.members = members
    entry.native = nativeUnits[name] and windows and windows.Apply
    entry.holder = nativeUnits[name] and name or name == "CastingBarFrame" and "castbar"
    if entry.native then
        -- A frame the player really dragged with the client's own mover (drag start and stop) is the client's
        -- again; a stray OnDragStop without a drag keeps the saved spot.
        entry.frame:HookScript("OnDragStart", function() entry.clientDrag = true end)
        entry.frame:HookScript("OnDragStop", function()
            if not entry.clientDrag then return end
            entry.clientDrag = nil
            releaseToClient(entry, "drag")
        end)
    end
    -- After login the Nozdor client puts the player, target and focus frames back on its own spot later than Edit
    -- Mode places them (the target frame went back to the stock place after a relog). A saved spot wins: whenever
    -- someone else re-anchors the frame, the next pass puts it back (out of combat; the pass waits for that).
    if nativeUnits[name] and hooksecurefunc then
        hooksecurefunc(entry.frame, "SetPoint", function()
            if placing or dragging == entry or not entry.config or held(entry) then return end
            if getPosition(entry) and ui.RefreshEditLayout then ui.RefreshEditLayout() end
        end)
    end
    return entry
end

local mainBar = add("MainMenuBar", "Главная панель", "Main action bar")
if mainBar then
    mainBar.bounds = {
        "ActionButton1", "ActionButton2", "ActionButton3", "ActionButton4",
        "ActionButton5", "ActionButton6", "ActionButton7", "ActionButton8",
        "ActionButton9", "ActionButton10", "ActionButton11", "ActionButton12",
    }
    mainBar.boundsOnly = true
end
add("MultiBarBottomLeft", "Нижняя левая панель", "Bottom left bar")
add("MultiBarBottomRight", "Нижняя правая панель", "Bottom right bar")
add("MultiBarLeft", "Левая боковая панель", "Left side bar")
add("MultiBarRight", "Правая боковая панель", "Right side bar")
do
    local stance = add("ShapeshiftBarFrame", "Стойки и формы", "Stances and forms")
    if stance then
        -- Wait for the client to finish showing and positioning the new buttons.
        local watcher = CreateFrame("Frame", nil, editor)
        local function update(self)
            self:SetScript("OnUpdate", nil)
            refreshOverlay(stance)
        end
        local function queueUpdate()
            if editor:IsShown() then watcher:SetScript("OnUpdate", update) end
        end
        watcher:RegisterEvent("UPDATE_SHAPESHIFT_FORMS")
        watcher:RegisterEvent("UPDATE_SHAPESHIFT_FORM")
        watcher:SetScript("OnEvent", queueUpdate)
        stance.frame:HookScript("OnSizeChanged", queueUpdate)
        for i = 1, 10 do
            local button = _G["ShapeshiftButton" .. i]
            if button then
                button:HookScript("OnShow", queueUpdate)
                button:HookScript("OnHide", queueUpdate)
            end
        end
    end
end
add("PetActionBarFrame", "Панель питомца", "Pet action bar")
add("PossessBarFrame", "Управление", "Possess bar")
add("MultiCastActionBarFrame", "Панель тотемов", "Totem bar")
add("MainMenuExpBar", "Опыт", "Experience")
add("MainMenuBarMaxLevelBar", "Полоса статуса", "Status bar")
add("ReputationWatchBar", "Репутация", "Reputation")
add("VehicleMenuBar", "Панель транспорта", "Vehicle bar")
add("VehicleMenuBarLeaveButton", "Выход из транспорта", "Leave vehicle")
add("MainMenuBarVehicleLeaveButton", "Покинуть транспорт", "Exit vehicle")
local micro = add("CharacterMicroButton", "Микроменю", "Micro menu", {
    "SpellbookMicroButton", "TalentMicroButton", "AchievementMicroButton", "QuestLogMicroButton",
    "SocialsMicroButton", "PVPMicroButton", "LFDMicroButton", "MainMenuMicroButton", "HelpMicroButton",
    -- Buttons of the Nozdor client patch (they may appear after login; names are looked up when used).
    "EncounterJournalMicroButton", "StoreMicroButton", "CollectionsMicroButton", "CollectionMicroButton",
})
-- MicroMenu.ApplyScale updates the fixed scale when switching layouts or fitting the Classic row.
if micro then
    micro.fixedScale = 1
    micro.useHitInsets = true
    micro.resetPosition = function()
        if ui.MicroMenu and ui.MicroMenu.Centre then ui.MicroMenu.Centre() end
    end
end
-- Gryphons: each end cap moves on its own (holder frames from StockPanels.lua). Classic and Retail keep separate
-- spots in config.positions.classic/retail; config.position is the spot of the current layout (swapGryphonSpots).
local gryphonEntries = {}
local gryphonBox -- the "Show gryphons" switch of the editor panel (PLAYER_LOGIN)
-- An end is shown when both editor switches allow it and its own "Show" switch is on (capAlpha in
-- StockPanels.lua). The outline remains selectable even when the artwork is hidden.
local function gryphonShown(entry)
    return settings ~= nil and settings.showGryphons ~= false and settings.barArtHidden ~= true
        and not (entry.config and entry.config.hidden == true)
end
local function anyGryphonHidden()
    for _, entry in ipairs(gryphonEntries) do
        if entry.config and entry.config.hidden == true then return true end
    end
    return false
end
local function refreshGryphonBox()
    if gryphonBox and gryphonBox.Refresh then gryphonBox:Refresh() end
end
local function barLayoutKey()
    return settings and settings.barLayout == "retail" and "retail" or "classic"
end
local function gryphonSpots(entry)
    if type(entry.config.positions) ~= "table" then entry.config.positions = {} end
    return entry.config.positions
end
for index, name in ipairs(ui.GryphonHolders or {}) do
    local entry = _G[name] and add(name, index == 1 and "Левый грифон" or "Правый грифон",
        index == 1 and "Left gryphon" or "Right gryphon")
    if entry then
        entry.resetPosition = function() if ui.ApplyGryphons then ui.ApplyGryphons() end end
        entry.beforeResetPosition = function()
            if entry.config then gryphonSpots(entry)[barLayoutKey()] = nil end
        end
        entry.onDragStop = function()
            local position = entry.config and entry.config.position
            if type(position) == "table" then gryphonSpots(entry)[barLayoutKey()] = { position[1], position[2] } end
        end
        entry.artShown = function() return gryphonShown(entry) end
        entry.onShownChanged = refreshGryphonBox
        gryphonEntries[#gryphonEntries + 1] = entry
    end
end
-- Called once settings.barLayout holds the new layout, before the caps are placed for it.
swapGryphonSpots = function(previous)
    for _, entry in ipairs(gryphonEntries) do
        local config = entry.config
        if config then
            local spots = gryphonSpots(entry)
            -- Spots saved before the per-layout table existed belong to the layout they were made in.
            if type(config.position) == "table" and spots[previous] == nil then
                spots[previous] = { config.position[1], config.position[2] }
            end
            local spot = spots[barLayoutKey()]
            if type(spot) == "table" and number(spot[1]) and number(spot[2]) then
                config.position = { spot[1], spot[2] }
            else
                config.position = nil
                restorePoints(entry)
            end
        end
    end
end

add("MainMenuBarBackpackButton", "Кнопки сумок", "Bag buttons", {
    "CharacterBag0Slot", "CharacterBag1Slot", "CharacterBag2Slot", "CharacterBag3Slot",
})
add("PlayerFrame", "Игрок", "Player")
add("TargetFrame", "Цель", "Target")
add("TargetFrameToT", "Цель цели", "Target of target")
add("FocusFrame", "Фокус", "Focus")
add("FocusFrameToT", "Цель фокуса", "Focus target")
add("PetFrame", "Питомец", "Pet")
-- Unprotected frames that UIParent_ManageFramePositions moves by its own code (not only through the managed
-- table): pinned back to the saved spot at once, in combat too, since schedule() does not run in combat.
-- The cast bar got its own BOTTOM point without ClearAllPoints, which stretched it next to the saved TOPRIGHT
-- point; DurabilityFrame and WatchFrame were moved in combat (/fuimoves, 2026-11-26).
local function pinBack(entry)
    if not entry then return end
    hooksecurefunc(entry.frame, "SetPoint", function(frame)
        if placing or dragging == entry or not entry.config or entry.removed or entry.docked or held(entry) then return end
        if frame:IsProtected() and InCombatLockdown() then return end
        local position = getPosition(entry)
        if position then move(entry, position[1], position[2]) end
    end)
end
pinBack(add("CastingBarFrame", "Полоса заклинаний", "Cast bar"))
add("MinimapCluster", "Миникарта", "Minimap")
local buffs = add("ConsolidatedBuffs", "Бафы", "Buffs", { "TemporaryEnchantFrame", "BuffFrame" })
if buffs then
    buffs.bounds = { "TempEnchant1", "TempEnchant2", "TempEnchant3" }
    for i = 1, BUFF_MAX_DISPLAY or 32 do buffs.bounds[#buffs.bounds + 1] = "BuffButton" .. i end
end
do
    local watch = add("WatchFrame", "Отслеживание заданий", "Quest tracker")
    pinBack(watch)
    if watch then
        local function checkWidth(frame)
            local saved = watch.config and watch.config.scale
            if number(saved) and (math.abs(frame:GetScale() - watch.defaultScale) > 0.001
                or (watch.baseWidth and math.abs(frame:GetWidth() - watch.baseWidth * saved) > 0.01)) then
                schedule()
            end
        end
        hooksecurefunc(watch.frame, "SetScale", checkWidth)
        watch.frame:HookScript("OnSizeChanged", function()
            checkWidth(watch.frame)
            if editor:IsShown() and not dragging then refreshOverlay(watch) end
        end)
    end
end
pinBack(add("DurabilityFrame", "Прочность", "Durability"))
if ChatFrame1 then
    local cf = add("ChatFrame1", "Окно чата", "Chat Frame")
    if cf then
        cf.noToggle = true
        cf.bounds = {
            "ChatFrame1Background", "ChatFrame1Tab", "ChatFrame2Tab", "ChatFrame3Tab", "ChatFrame4Tab", "ChatFrame5Tab",
            "GeneralDockManager", "ChatFrame1ButtonFrame", "ChatFrameMenuButton",
            "ChatFrame1UpButton", "ChatFrame1DownButton", "ChatFrame1BottomButton", "FriendsMicroButton",
            "ForeverStockUISmileyButton", "ForeverStockUIChatCopyButton1",
            "ChatFrame1EditBox", "ChatFrameEditBox", "ChatFrame1ResizeButton",
        }
    end
end
if LootFrame then
    local lf = add("LootFrame", "Окно добычи", "Loot Window")
    if lf then
        lf.noToggle = true
        lf.boundsOnly = true
        -- Position-only changes do not fire OnSizeChanged. Track the final client
        -- layout only while editing and leave the moving handle to the drag code.
        editor:HookScript("OnUpdate", function()
            local overlay = lf.overlay
            if not overlay or dragging == lf or not LootFrame:IsVisible() then return end
            local x, y, w, h, level = lootBounds(LootFrame)
            if not x then overlay:Hide() return end
            local _, _, _, cx, cy = overlay:GetPoint(1)
            if not overlay:IsShown() or overlay:GetFrameLevel() <= level or not cx or not cy
                or math.abs(cx - x - w / 2) > 0.01 or math.abs(cy - y - h / 2) > 0.01
                or math.abs(overlay:GetWidth() - math.max(26, w)) > 0.01
                or math.abs(overlay:GetHeight() - math.max(22, h)) > 0.01 then
                refreshOverlay(lf)
            end
        end)
    end
end

for name, spec in pairs(barSpecs) do
    if byName[name] then byName[name].bar = spec end
end
if byName.ConsolidatedBuffs then byName.ConsolidatedBuffs.aura = auraSpecs.ConsolidatedBuffs end
-- Stock code reads the unit of these frames from their parent, so they cannot be parked.
for _, name in ipairs({ "TargetFrameToT", "FocusFrameToT" }) do
    if byName[name] then byName[name].noToggle = true end
end
if BuffFrame_UpdateAllBuffAnchors then
    hooksecurefunc("BuffFrame_UpdateAllBuffAnchors", function()
        layoutAuras(byName.ConsolidatedBuffs)
        layoutAuras(byName.DebuffButton1)
    end)
end

local function pinCastBar(bar)
    local entry = byName[bar:GetName()]
    if not entry or not entry.castOwner or not entry.config or entry.config.detached ~= true then return end
    if InCombatLockdown() and bar:IsProtected() then return end
    local position = getPosition(entry)
    if entry == dragging and entry.x then
        move(entry, entry.x, entry.y)
    elseif position then
        move(entry, position[1], position[2])
    end
end

local function registerCastBar(frame)
    if not frame or (frame ~= TargetFrame and frame ~= FocusFrame) then return end
    local owner = byName[frame:GetName()]
    local bar = frame.spellbar or _G[owner.name .. "SpellBar"]
    if not bar or owner.castBar then return end
    local label = frame == TargetFrame and (ru and "Полоса заклинаний цели" or "Target cast bar")
        or (ru and "Полоса заклинаний фокуса" or "Focus cast bar")
    local entry = ui.RegisterEditFrame(bar, label)
    -- Stock cast and aura handling still reads the original unit frame via GetParent().
    entry.castOwner, entry.nativeScale, entry.noToggle = owner, bar:GetScale(), true
    owner.castBar = entry
    -- The XML OnShow script holds a direct reference to the stock positioning function.
    bar:HookScript("OnShow", pinCastBar)
    if editor:IsShown() then createOverlay(entry) end
end

registerCastBar(TargetFrame)
registerCastBar(FocusFrame)
if TargetFrame_CreateSpellbar then hooksecurefunc("TargetFrame_CreateSpellbar", registerCastBar) end
if Target_Spellbar_AdjustPosition then hooksecurefunc("Target_Spellbar_AdjustPosition", pinCastBar) end
if FocusFrame_SetSmallSize and FocusFrame then
    local small = FocusFrame.smallSize and true or false
    hooksecurefunc("FocusFrame_SetSmallSize", function()
        local nextSmall = FocusFrame.smallSize and true or false
        local entry = byName.FocusFrame.castBar
        if entry and nextSmall ~= small then entry.nativeScale = entry.frame:GetScale() end
        small = nextSmall
        schedule()
    end)
end

-- Keep the saved layout key even when the client has not created a single debuff yet.
if BuffFrame then
    local anchor = CreateFrame("Frame", "ForeverStockUIDebuffAnchor", UIParent)
    anchor:SetSize(30, 30)
    anchor:EnableMouse(false)
    anchor:SetPoint("TOPRIGHT", ConsolidatedBuffs or BuffFrame, "BOTTOMRIGHT", 0, -148)
    local entry = ui.RegisterEditFrame(anchor, ru and "Дебафы" or "Debuffs", nil, nil, nil, "DebuffButton1")
    entry.aura = auraSpecs.DebuffButton1
    local function refreshDebuffs() layoutAuras(entry) end
    entry.onDragStart = refreshDebuffs
    entry.resetPosition = refreshDebuffs
    if DebuffButton_UpdateAnchors then
        hooksecurefunc("DebuffButton_UpdateAnchors", refreshDebuffs)
    end
    -- The client may show new buttons or update borders after it finishes anchoring.
    local watcher = CreateFrame("Frame")
    watcher:RegisterEvent("UNIT_AURA")
    local function afterUpdate(self)
        self:SetScript("OnUpdate", nil)
        refreshDebuffs()
        if editor:IsShown() then refreshOverlay(entry) end
    end
    watcher:SetScript("OnEvent", function(self, _, unit)
        if unit == "player" or unit == "vehicle" then self:SetScript("OnUpdate", afterUpdate) end
    end)
end

local function deepCopy(value)
    if type(value) ~= "table" then return value end
    local result = {}
    for k, v in pairs(value) do result[k] = deepCopy(v) end
    return result
end

local function captureSession(activeProfile)
    local swingBars = {}
    if ui.SwingTimer then
        for key in pairs(ui.SwingTimer.Bars()) do
            swingBars[key] = deepCopy(ui.SwingTimer.BarConfig(key))
        end
    end
    return {
        editLayout = deepCopy(settings.editLayout),
        barLayout = settings.barLayout,
        showGryphons = settings.showGryphons,
        barArtHidden = settings.barArtHidden,
        activeProfile = activeProfile,
        swingBars = swingBars,
    }
end

editor:SetScript("OnShow", function()
    placeEditor()
    redrawGrid()
    refreshGryphonBox()
    if settings and not sessionSnapshot then
        sessionSnapshot = captureSession(settings.editProfiles and settings.editProfiles.active)
        sessionDirty = false
    end
    if ui.SwingTimer then ui.SwingTimer.SetEditing(true) end
    enterEditPreviews()
    for _, entry in ipairs(entries) do
        if not entry.overlay then createOverlay(entry) end
        refreshOverlay(entry)
    end
    if ui.EditMode and ui.EditMode._onStateChanged then ui.EditMode._onStateChanged() end
end)
editor:SetScript("OnHide", function()
    stopDrag(not InCombatLockdown())
    hideGuides()
    selectEntry(nil)
    exitEditPreviews()
    if ui.SwingTimer then ui.SwingTimer.SetEditing(false) end
    if ui.EditModePopups and ui.EditModePopups.Close then ui.EditModePopups.Close() end
    options:Hide()
    grid:Hide()
end)

local function openEditor()
    if InCombatLockdown() then
        UIErrorsFrame:AddMessage(ru and "Редактирование доступно вне боя." or "Edit Mode is available out of combat.", 1, 0.2, 0.2)
        return
    end
    editor:Show()
end

-- Setup wizard and per-character layouts (Setup/Profile.lua) -----------------------------------------------------
-- Every entry is put back on its saved spot, or on the stock spot when it has none (a layout loaded in place may
-- have dropped the position the frame stands on now).
local function reapplyAll()
    if InCombatLockdown() or not settings then return false end
    stopDrag(true)
    for _, entry in ipairs(entries) do
        if entry.config and not entry.removed and not entry.docked and not held(entry) then
            if not getPosition(entry) and entry.points then
                restorePoints(entry)
                if entry.resetPosition then entry.resetPosition() end
            end
            if not entry.slider and not number(entry.config.scale) and entry.defaultScale
                and not entry.castOwner then
                setScale(entry, entry.defaultScale)
            end
        end
    end
    if UIParent_ManageFramePositions then UIParent_ManageFramePositions() end
    schedule()
    return true
end

-- Copies a saved layout into the live table in place: every module keeps its reference to layout[name].
-- skip(name) leaves an entry as it is (the Cooldown Manager swaps its own spots per talent tree).
local function loadLayout(source, skip)
    if not settings then return false end
    layoutWait:SetScript("OnUpdate", nil)
    if type(settings.editLayout) ~= "table" then settings.editLayout = {} end
    local live = settings.editLayout
    source = type(source) == "table" and source or {}
    for name, config in pairs(live) do
        if type(config) == "table" and not (skip and skip(name)) and type(source[name]) ~= "table" then
            for key in pairs(config) do config[key] = nil end
        end
    end
    for name, config in pairs(source) do
        if type(config) == "table" and not (skip and skip(name)) then
            if type(live[name]) ~= "table" then live[name] = {} end
            local target = live[name]
            for key in pairs(target) do target[key] = nil end
            for key, value in pairs(config) do target[key] = deepCopy(value) end
        end
    end
    layout = live
    for _, entry in ipairs(entries) do
        if type(layout[entry.name]) ~= "table" then layout[entry.name] = {} end
        entry.config = layout[entry.name]
    end
    return reapplyAll()
end

-- Size of a frame as Edit Mode measures it (UIParent units), members included.
local function entrySize(entry)
    local left, bottom, width, height = rect(entry.frame)
    if not left then
        local ratio = screenScale(entry.frame)
        return (entry.frame:GetWidth() or 0) * ratio, (entry.frame:GetHeight() or 0) * ratio
    end
    local right, top = left + width, bottom + height
    local function include(member)
        if not member:IsShown() then return end
        local x, y, w, h = rect(member)
        if not x then return end
        left, bottom = math.min(left, x), math.min(bottom, y)
        right, top = math.max(right, x + w), math.max(top, y + h)
    end
    groupMembers(entry.members, include)
    return right - left, top - bottom
end

-- Saves a spot for the named frame and moves it there on the next pass. size = { w, h } overrides the measure.
local function place(name, point, relativePoint, x, y, size)
    local entry = byName[name]
    if not entry or not entry.config or not settings then return false end
    local w, h = entrySize(entry)
    if size then w, h = size[1] or w, size[2] or h end
    local px, py = ui.ComputeEditPosition(point, relativePoint, x, y, w, h, UIParent:GetWidth(), UIParent:GetHeight())
    -- The "Show" switch stays as the player left it.
    entry.config.position = { px, py }
    schedule()
    return true
end

local function charKey()
    local name = UnitName and UnitName("player") or "Player"
    local realm = GetRealmName and GetRealmName() or "Realm"
    return name .. " - " .. realm
end

local function ensureProfiles()
    if not settings then return nil end
    if type(settings.editProfiles) ~= "table" then settings.editProfiles = {} end
    local ep = settings.editProfiles
    if type(ep.layouts) ~= "table" then ep.layouts = {} end
    if not ep.active then
        ep.active = settings.barLayout == "classic" and "Classic (Preset)" or "Modern (Preset)"
    end
    return ep
end

local function serializeVal(v)
    local t = type(v)
    if t == "number" then return tostring(v) end
    if t == "boolean" then return v and "true" or "false" end
    if t == "string" then return string.format("%q", v) end
    if t == "table" then
        local parts = {}
        local isArr = #v > 0
        if isArr then
            for i = 1, #v do parts[#parts + 1] = serializeVal(v[i]) end
        else
            for k, val in pairs(v) do
                if type(k) == "string" or type(k) == "number" then
                    parts[#parts + 1] = "[" .. serializeVal(k) .. "]=" .. serializeVal(val)
                end
            end
        end
        return "{" .. table.concat(parts, ",") .. "}"
    end
    return "nil"
end

local function parseVal(str, pos)
    pos = pos or 1
    local function skipWs()
        while pos <= #str and str:sub(pos, pos):match("%s") do pos = pos + 1 end
    end
    skipWs()
    local ch = str:sub(pos, pos)
    if ch == "{" then
        pos = pos + 1
        local tbl, arrIdx = {}, 1
        while pos <= #str do
            skipWs()
            if str:sub(pos, pos) == "}" then return tbl, pos + 1 end
            if str:sub(pos, pos) == "[" then
                pos = pos + 1
                local k, np = parseVal(str, pos)
                if k == nil then return nil, pos end
                pos = np
                skipWs()
                if str:sub(pos, pos) ~= "]" then return nil, pos end
                pos = pos + 1
                skipWs()
                if str:sub(pos, pos) ~= "=" then return nil, pos end
                pos = pos + 1
                local v, vp = parseVal(str, pos)
                tbl[k] = v
                pos = vp
            else
                local v, vp = parseVal(str, pos)
                tbl[arrIdx] = v
                arrIdx = arrIdx + 1
                pos = vp
            end
            skipWs()
            if str:sub(pos, pos) == "," then pos = pos + 1 end
        end
        return nil, pos
    elseif ch == '"' then
        local i = pos + 1
        while i <= #str do
            local c = str:sub(i, i)
            if c == "\\" then
                i = i + 2
            elseif c == '"' then
                local raw = str:sub(pos + 1, i - 1):gsub('\\"', '"'):gsub("\\\\", "\\")
                return raw, i + 1
            else
                i = i + 1
            end
        end
        return nil, pos
    elseif str:sub(pos, pos + 3) == "true" then
        return true, pos + 4
    elseif str:sub(pos, pos + 4) == "false" then
        return false, pos + 5
    else
        local num = str:sub(pos):match("^%-?%d+%.?%d*")
        if num then return tonumber(num), pos + #num end
    end
    return nil, pos
end

ui.EditMode = {
    Open = openEditor,
    ApplyLayout = function(name)
        local ok = ui.ApplyEditLayout(name)
        if ok then markDirty() end
        return ok
    end,
    Apply = function()
        redrawGrid()
        for _, entry in ipairs(entries) do
            if entry.overlay then entry.overlay.paint(false) end
        end
    end,
    RedrawGrid = redrawGrid,
    EditorFrame = function() return editor end,
    Select = selectEntry,
    Selected = function() return selectedEntry end,
    ComputeSnap = computeSnap,
    IsDirty = function() return sessionDirty and true or false end,
    MarkDirty = markDirty,
    HasUnsavedChanges = function() return sessionDirty and true or false end,
    Save = function(newName, charSpecific)
        if not settings then return false end
        local ep = ensureProfiles()
        if newName and newName ~= "" then
            ep.layouts[newName] = {
                charKey = charSpecific and charKey() or nil,
                barLayout = settings.barLayout or "retail",
                layout = deepCopy(settings.editLayout),
            }
            ep.active = newName
        elseif ep.active and ep.layouts[ep.active] then
            ep.layouts[ep.active].layout = deepCopy(settings.editLayout)
            ep.layouts[ep.active].barLayout = settings.barLayout or "retail"
        end
        sessionSnapshot = captureSession(ep.active)
        sessionDirty = false
        if ui.EditMode._onStateChanged then ui.EditMode._onStateChanged() end
        return true
    end,
    RevertAll = function()
        if not settings or not sessionSnapshot or InCombatLockdown() then return false end
        stopDrag(false)
        settings.barLayout = sessionSnapshot.barLayout
        settings.showGryphons = sessionSnapshot.showGryphons
        settings.barArtHidden = sessionSnapshot.barArtHidden
        local ep = ensureProfiles()
        if ep and sessionSnapshot.activeProfile then ep.active = sessionSnapshot.activeProfile end
        if ui.EditModePopups then ui.EditModePopups.Close() end
        if ui.SwingTimer then
            for key, savedBar in pairs(sessionSnapshot.swingBars) do
                local config = ui.SwingTimer.BarConfig(key)
                for field in pairs(config) do config[field] = nil end
                for field, value in pairs(savedBar) do config[field] = deepCopy(value) end
            end
            ui.SwingTimer.Apply()
        end
        loadLayout(sessionSnapshot.editLayout)
        if ui.ActionBars and ui.ActionBars.Apply then ui.ActionBars.Apply() end
        if editor:IsShown() then
            for _, entry in ipairs(entries) do
                if not InCombatLockdown() then apply(entry) end
                refreshOverlay(entry)
            end
        end
        sessionDirty = false
        if ui.EditMode._onStateChanged then ui.EditMode._onStateChanged() end
        return true
    end,
    ActiveLayoutName = function()
        local ep = ensureProfiles()
        return ep and ep.active or "Modern (Preset)"
    end,
    ListLayouts = function()
        local ep = ensureProfiles()
        local ck = charKey()
        local charList, accList = {}, {}
        for name, rec in pairs(ep and ep.layouts or {}) do
            if type(rec) == "table" then
                if rec.charKey == ck then
                    charList[#charList + 1] = name
                elseif not rec.charKey then
                    accList[#accList + 1] = name
                end
            end
        end
        table.sort(charList)
        table.sort(accList)
        return { char = charList, account = accList, presets = { "Modern (Preset)", "Classic (Preset)" } }
    end,
    SelectLayout = function(name)
        if InCombatLockdown() or not settings then return false end
        local ep = ensureProfiles()
        if name == "Modern (Preset)" then
            ep.active = name
            ui.ApplyEditLayout("retail")
            sessionDirty = false
            if ui.EditMode._onStateChanged then ui.EditMode._onStateChanged() end
            return true
        elseif name == "Classic (Preset)" then
            ep.active = name
            ui.ApplyEditLayout("classic")
            sessionDirty = false
            if ui.EditMode._onStateChanged then ui.EditMode._onStateChanged() end
            return true
        elseif ep.layouts[name] then
            local rec = ep.layouts[name]
            ep.active = name
            if rec.barLayout then
                setBarArt(rec.barLayout == "classic")
            end
            loadLayout(rec.layout or {})
            sessionDirty = false
            if ui.EditMode._onStateChanged then ui.EditMode._onStateChanged() end
            return true
        end
        return false
    end,
    ResetPreset = function(name)
        if InCombatLockdown() or not settings then return false end
        if name ~= "Modern (Preset)" and name ~= "Classic (Preset)" then return false end
        stopDrag(false)
        settings.barArtHidden = nil
        settings.barXpWidth = nil
        settings.fpsPosition = nil
        settings.pingPosition = nil
        loadLayout({})
        return ui.EditMode.SelectLayout(name)
    end,
    CreateLayout = function(name, charSpecific, copyFromName)
        if not settings or not name or name == "" then return false end
        local ep = ensureProfiles()
        local srcLayout = settings.editLayout
        local srcBar = settings.barLayout or "retail"
        if copyFromName == "Modern (Preset)" then
            srcBar = "retail"
        elseif copyFromName == "Classic (Preset)" then
            srcBar = "classic"
        elseif copyFromName and ep.layouts[copyFromName] then
            srcLayout = ep.layouts[copyFromName].layout or {}
            srcBar = ep.layouts[copyFromName].barLayout or "retail"
        end
        ep.layouts[name] = {
            charKey = charSpecific and charKey() or nil,
            barLayout = srcBar,
            layout = deepCopy(srcLayout),
        }
        ep.active = name
        sessionDirty = false
        if ui.EditMode._onStateChanged then ui.EditMode._onStateChanged() end
        return true
    end,
    RenameLayout = function(oldName, newName)
        local ep = ensureProfiles()
        if not ep or not ep.layouts[oldName] or not newName or newName == "" or ep.layouts[newName] then return false end
        ep.layouts[newName] = ep.layouts[oldName]
        ep.layouts[oldName] = nil
        if ep.active == oldName then ep.active = newName end
        if ui.EditMode._onStateChanged then ui.EditMode._onStateChanged() end
        return true
    end,
    DeleteLayout = function(name)
        local ep = ensureProfiles()
        if not ep or not ep.layouts[name] then return false end
        ep.layouts[name] = nil
        if ep.active == name then ep.active = "Modern (Preset)" end
        if ui.EditMode._onStateChanged then ui.EditMode._onStateChanged() end
        return true
    end,
    ExportLayout = function(name)
        if not settings then return "" end
        local ep = ensureProfiles()
        local data = (name and ep.layouts[name] and ep.layouts[name].layout) or settings.editLayout
        local bar = (name and ep.layouts[name] and ep.layouts[name].barLayout) or settings.barLayout or "retail"
        return "FUI1:" .. serializeVal({ barLayout = bar, layout = data })
    end,
    ImportLayout = function(str, name, charSpecific)
        if type(str) ~= "string" or not str:match("^FUI1:") then return false, "Invalid format" end
        local parsed = parseVal(str:sub(6), 1)
        if type(parsed) ~= "table" or type(parsed.layout) ~= "table" then return false, "Corrupt data" end
        local targetName = (name and name ~= "") and name or ("Imported " .. date("%H:%M"))
        local ep = ensureProfiles()
        ep.layouts[targetName] = {
            charKey = charSpecific and charKey() or nil,
            barLayout = parsed.barLayout == "classic" and "classic" or "retail",
            layout = parsed.layout,
        }
        ep.active = targetName
        setBarArt(ep.layouts[targetName].barLayout == "classic")
        loadLayout(parsed.layout)
        sessionDirty = false
        if ui.EditMode._onStateChanged then ui.EditMode._onStateChanged() end
        return true, targetName
    end,
    SetEntryHidden = function(name, hidden)
        local entry = byName[name]
        if not entry or not entry.config or entry.noToggle or InCombatLockdown() then return false end
        entry.config.hidden = hidden and true or nil
        applyShown(entry)
        if hidden then
            if selectedEntry == entry then
                selectEntry(nil)
                if ui.EditModePopups and ui.EditModePopups.Close then ui.EditModePopups.Close() end
            end
            if entry.auraPreview then entry.auraPreview:Hide() end
            if name == "ForeverStockUIRaidAnchor" and ui.GroupFrames and ui.GroupFrames.SetEditPreview then
                ui.GroupFrames.SetEditPreview(false)
            end
        elseif editor:IsShown() then
            if entry.aura then layoutAuraPreview(entry) end
            if name == "ForeverStockUIRaidAnchor" and ui.GroupFrames and ui.GroupFrames.SetEditPreview then
                ui.GroupFrames.SetEditPreview(true)
            end
            enterEditPreviews()
        end
        refreshOverlay(entry)
        if entry.onShownChanged then entry.onShownChanged() end
        markDirty()
        schedule()
        return true
    end,
    IsEntryHidden = function(name)
        local entry = byName[name]
        return entry and entry.config and entry.config.hidden == true or false
    end,
    -- Switches the bar look (Classic / Retail art) without moving the bars.
    SetBarStyle = function(style)
        if not settings then return false end
        setBarArt(style ~= "retail")
        schedule()
        return true
    end,
    LoadLayout = loadLayout,
    Reapply = reapplyAll,
    -- Back to the frame's stock spot (the saved position is dropped), as "Reset position" in the editor does.
    Reset = function(name)
        local entry = byName[name]
        if not entry or not entry.config or not settings then return false end
        resetPosition(entry)
        schedule()
        return true
    end,
    Place = place,
    -- Scale of an entry and its members, as the editor's scale slider sets it (value: 1 = 100%).
    SetScale = function(name, value)
        local entry = byName[name]
        if not entry or not entry.config or not settings or InCombatLockdown() or held(entry) then return false end
        if entry.slider or entry.changeScale then return false end
        if entry.fixedScale then value = entry.fixedScale end
        entry.config.scale = value
        setScale(entry, value)
        schedule()
        return true
    end,
    Size = function(name)
        local entry = byName[name]
        if entry then return entrySize(entry) end
    end,
    Entry = function(name) return byName[name] end,
    Entries = function() return entries end,
    RefreshEntry = function(name)
        local e = byName[name]
        if e and editor:IsShown() then refreshOverlay(e) end
    end,
    Docked = function() return false end,
    IsOpen = function() return editor:IsShown() end,
    IsDragging = function() return dragging ~= nil end,
    Close = function() editor:Hide() end,
    GetScale = function(entry)
        if not entry then return 100 end
        if entry.slider then return entry.slider:GetValue() end
        return math.floor(displayedScale(entry) * 100 + 0.5)
    end,
    SetEntryScale = function(entry, pct, restoring)
        if not entry or InCombatLockdown() or held(entry) then return false end
        local val = math.floor((pct or 100) + 0.5)
        if entry.slider then
            entry.slider:SetValue(val)
        elseif not entry.changeScale or not entry.changeScale(val / 100) then
            local left, bottom, width, height = rect(entry.frame)
            local hadPos = getPosition(entry)
            if not restoring and not hadPos and left and entry.name == "WatchFrame" then
                -- Detach before scaling so opposing client anchors cannot shrink the tracker's local size.
                hadPos = { left + width - UIParent:GetRight(), bottom + height - UIParent:GetTop() }
                entry.config.position = hadPos
                move(entry, hadPos[1], hadPos[2])
                unmanage(entry)
            end
            if not restoring then entry.config.scale = val / 100 end
            setScale(entry, val / 100)
            if hadPos then
                move(entry, hadPos[1], hadPos[2])
            elseif restoring and not entry.native and not entry.castOwner then
                restorePoints(entry)
                if entry.name == "ReputationWatchBar" and ui.ActionBars and ui.ActionBars.ResizeProgress then
                    ui.ActionBars.ResizeProgress(entry.name)
                end
            elseif left and not entry.native and not entry.castOwner and not widthOnly(entry) then
                local cx, cy = left + width / 2, bottom + height / 2
                local ratio = screenScale(entry.frame)
                local w2 = (entry.frame:GetWidth() or 0) * ratio
                local h2 = (entry.frame:GetHeight() or 0) * ratio
                local x = (cx + w2 / 2) - UIParent:GetRight()
                local y = (cy + h2 / 2) - UIParent:GetTop()
                entry.config.position = { x, y }
                move(entry, x, y)
                unmanage(entry)
            elseif entry.native and not hadPos and windows then
                windows.Apply(entry.frame)
            end
        end
        if entry.name == "ForeverStockUIRaidAnchor" and ui.GroupFrames and ui.GroupFrames.SyncScale then
            ui.GroupFrames.SyncScale()
        end
        if entry.aura == auraSpecs.DebuffButton1 then layoutAuras(entry) end
        if editor:IsShown() then
            if entry.aura then layoutAuraPreview(entry) end
            refreshOverlay(entry)
        end
        markDirty()
        schedule()
        return true
    end,
    ApplyBarEntry = function(entry)
        if not entry or InCombatLockdown() then return end
        if entry.bar then applyBar(entry) end
        markDirty()
        schedule()
    end,
    ApplyAuraEntry = function(entry)
        if not entry or InCombatLockdown() then return end
        if entry.aura then
            layoutAuras(entry)
            layoutAuraPreview(entry)
            if editor:IsShown() then refreshOverlay(entry) end
        end
        markDirty()
        schedule()
    end,
    HasCustomPosition = function(entry)
        return entry and getPosition(entry) ~= nil or false
    end,
    ResetEntry = function(entry)
        if not entry or InCombatLockdown() or held(entry) then return false end
        resetPosition(entry)
        if entry.native and windows then windows.Apply(entry.frame) end
        if entry.castOwner and Target_Spellbar_AdjustPosition then Target_Spellbar_AdjustPosition(entry.frame) end
        if UIParent_ManageFramePositions then UIParent_ManageFramePositions() end
        markDirty()
        schedule()
        return true
    end,
    SetCastDetached = function(ownerEntry, detached)
        local cb = ownerEntry and ownerEntry.castBar
        if not cb or InCombatLockdown() then return end
        cb.config.detached = detached and true or false
        if cb.config.detached then
            apply(cb)
        else
            restorePoints(cb)
            cb.frame:SetScale(cb.nativeScale)
            if Target_Spellbar_AdjustPosition then Target_Spellbar_AdjustPosition(cb.frame) end
        end
        markDirty()
        schedule()
    end,
    IsCastDetached = function(ownerEntry)
        return ownerEntry and ownerEntry.castBar and ownerEntry.castBar.config.detached == true or false
    end,
    SetCastLockedToPlayer = function(locked)
        if not settings or InCombatLockdown() then return end
        settings.castLockToPlayer = locked and true or false
        if CastingBarFrame and PlayerFrame then
            if settings.castLockToPlayer then
                CastingBarFrame:ClearAllPoints()
                CastingBarFrame:SetPoint("TOP", PlayerFrame, "BOTTOM", 0, -6)
            elseif UIParent_ManageFramePositions then
                UIParent_ManageFramePositions()
            end
        end
        markDirty()
        schedule()
    end,
    IsCastLockedToPlayer = function()
        return settings and settings.castLockToPlayer == true or false
    end,
    BarMax = barMax,
    BarCount = barCount,
    BarRows = barRows,
}

local menu = CreateFrame("Button", "ForeverStockUIEditModeButton", GameMenuFrame, "GameMenuButtonTemplate")
menu:SetText(ru and "Редактирование" or "Edit Mode")
menu:SetScript("OnClick", function()
    PlaySound("igMainMenuOption")
    if not InCombatLockdown() then HideUIPanel(GameMenuFrame) end
    openEditor()
end)
GameMenuFrame_AddButton(menu:GetName(), "GameMenuButtonOptions")

local settingsMenu = CreateFrame("Button", "ForeverStockUISettingsButton", GameMenuFrame, "GameMenuButtonTemplate")
settingsMenu:SetText("ForeverUI")
settingsMenu:SetScript("OnClick", function()
    PlaySound("igMainMenuOption")
    HideUIPanel(GameMenuFrame)
    ui.OpenOptions()
end)
GameMenuFrame_AddButton(settingsMenu:GetName(), menu:GetName())

for _, event in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_DISABLED",
    "PLAYER_REGEN_ENABLED", "DISPLAY_SIZE_CHANGED", "UNIT_ENTERED_VEHICLE", "UNIT_EXITED_VEHICLE" }) do
    driver:RegisterEvent(event)
end
driver:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_LOGIN" then
        self:UnregisterEvent(event)
        settings = ui.Settings()
        if type(settings.editLayout) ~= "table" then settings.editLayout = {} end
        layout = settings.editLayout
        for _, entry in ipairs(entries) do
            if type(layout[entry.name]) ~= "table" then layout[entry.name] = {} end
            entry.config = layout[entry.name]
        end
        if ui.EditModeUI and ui.EditModeUI.Build then
            instructions:Hide()
            done:Hide()
            resetAll:Hide()
            layoutLabel:Hide()
            layoutClassic:Hide()
            layoutRetail:Hide()
            if settings.editSnap == nil then settings.editSnap = true end
            if settings.editGrid == nil then settings.editGrid = false end
            if settings.editGridSpacing == nil then settings.editGridSpacing = 32 end
            if settings.editAdvanced == nil then settings.editAdvanced = true end
            ui.EditModeUI.Build(editor)
        else
            ui.Checkbox(editor, "editGrid", ru and "Показывать сетку" or "Show grid", -34, false, redrawGrid, nil, 166)
            local snapControl = ui.Checkbox(editor, "editSnap", ru and "Прилипание к элементам" or "Snap to Elements",
                -34, true, function() end, nil, 196)
            snapControl:ClearAllPoints()
            snapControl:SetPoint("TOPLEFT", 196, -38)
            ui.Slider(editor, "editGridSpacing", ru and "Шаг сетки" or "Grid spacing", -81,
                { 16, 128, 4, 32 }, redrawGrid)
            -- Ticked only while both ends are shown; ticking it also brings back an end switched off with its own
            -- "Show" switch (config.hidden).
            gryphonBox = ui.Checkbox(editor, "showGryphons", ru and "Показывать грифонов" or "Show gryphons", -105,
                true, function()
                    if settings.showGryphons ~= false then
                        for _, entry in ipairs(gryphonEntries) do
                            if entry.config and entry.config.hidden == true then
                                entry.config.hidden = nil
                                applyShown(entry)
                            end
                        end
                    end
                    if ui.ApplyGryphons then ui.ApplyGryphons() end
                    schedule()
                end, nil, 188)
            if gryphonBox and gryphonBox.access then
                local access = gryphonBox.access
                access.get = function() return settings.showGryphons ~= false and not anyGryphonHidden() end
                access.isDefault = function() return access.get() end
                refreshGryphonBox()
            end
            -- Only the buttons: no stock bar backgrounds and no gryphons (`barArtHidden`, StockPanels.lua).
            ui.Checkbox(editor, "barArtHidden", ru and "Без фона панелей и грифонов" or "No bar background or gryphons",
                -133, false, function()
                    if ui.ActionBars then ui.ActionBars.Apply() end
                    schedule()
                end, nil, 250)
            -- Gryphon look: each click moves to the next style (by faction, gryphon, wyvern, the earlier lions).
            local styleNames = {
                faction = ru and "по фракции" or "by faction", gryphon = ru and "грифон" or "gryphon",
                wyvern = ru and "виверна" or "wyvern", lion = ru and "львы" or "lions",
            }
            local styles = ui.GryphonStyles or { "faction", "gryphon", "wyvern", "lion" }
            local styleButton
            local function styleText()
                local current = settings.barGryphonStyle or "faction"
                styleButton:SetText((ru and "Вид: " or "Look: ") .. (styleNames[current] or styleNames.faction))
            end
            styleButton = button(editor, 180, "", function()
                local current, nextIndex = settings.barGryphonStyle or "faction", 1
                for index, style in ipairs(styles) do
                    if style == current then nextIndex = index % #styles + 1 end
                end
                settings.barGryphonStyle = styles[nextIndex]
                styleText()
                if ui.ApplyGryphons then ui.ApplyGryphons() end
            end)
            styleButton:SetPoint("TOPLEFT", editor, "TOPLEFT", 214, -108) -- level with the gryphon checkbox
            styleText()
        end
    elseif event == "PLAYER_REGEN_DISABLED" then
        stopDrag(false)
        editor:Hide()
        return
    elseif event == "PLAYER_REGEN_ENABLED" then
        for _, entry in ipairs(entries) do
            if entry.cancelled then
                restorePoints(entry)
                entry.cancelled = nil
            end
        end
    elseif event == "DISPLAY_SIZE_CHANGED" then
        redrawGrid()
    end
    schedule()
end)

for _, name in ipairs({ "UIParent_ManageFramePositions", "MainMenuBar_UnlockAB", "MainMenuBar_ToPlayerArt",
    "MainMenuBarVehicleLeaveButton_Update", "VehicleMenuBar_MoveMicroButtons",
    "MultiActionBar_Update", "BuffFrame_UpdateAllBuffAnchors" }) do
    if _G[name] then hooksecurefunc(name, schedule) end
end
if UnitFrameMove_Do then
    hooksecurefunc("UnitFrameMove_Do", function(name, command)
        local entry = byName[name]
        if command == "reset" and entry then releaseToClient(entry, "UnitFrameMove_Do reset") end
    end)
end

-- /fuimoves: which Edit Mode frames the client moves in combat (schedule() puts them back only after combat).
-- In combat every SetPoint on a registered frame is counted by frame and caller (debugstack), and the screen spot
-- of each frame at the start of combat is compared with the one at its end, before schedule() moves it back.
local moveCounts, moveOrder, shifts, spotsAtStart, moveHooked = {}, {}, {}, {}, {}
local function shortStack()
    if not debugstack then return "?" end
    local parts = {}
    for line in debugstack(3, 3, 0):gmatch("[^\n]+") do
        line = line:gsub("^Interface.FrameXML.", ""):gsub("^Interface.AddOns.", ""):gsub(": in function ", " ")
        parts[#parts + 1] = line:sub(1, 70)
    end
    return table.concat(parts, " < ")
end
local function hookMoves()
    for _, entry in ipairs(entries) do
        local frame = entry.frame
        if frame and not moveHooked[frame] then
            moveHooked[frame] = true
            hooksecurefunc(frame, "SetPoint", function()
                if not InCombatLockdown() then return end
                local key = entry.name .. " | " .. shortStack()
                if not moveCounts[key] and #moveOrder < 40 then moveOrder[#moveOrder + 1] = key end
                moveCounts[key] = (moveCounts[key] or 0) + 1
            end)
        end
    end
end
local moveWatch = CreateFrame("Frame")
moveWatch:RegisterEvent("PLAYER_REGEN_DISABLED")
moveWatch:RegisterEvent("PLAYER_REGEN_ENABLED")
moveWatch:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_DISABLED" then
        hookMoves()
        wipe(spotsAtStart)
        for _, entry in ipairs(entries) do
            local x, y = entry.frame:GetLeft(), entry.frame:GetBottom()
            if x and y then spotsAtStart[entry.name] = { x, y } end
        end
        return
    end
    wipe(shifts)
    for _, entry in ipairs(entries) do
        local start, x, y = spotsAtStart[entry.name], entry.frame:GetLeft(), entry.frame:GetBottom()
        if start and x and y and (math.abs(x - start[1]) > 0.5 or math.abs(y - start[2]) > 0.5) then
            shifts[#shifts + 1] = string.format("%s %+.1f %+.1f", entry.name, x - start[1], y - start[2])
        end
    end
end)
SLASH_FOREVERUIMOVES1 = "/fuimoves"
SlashCmdList.FOREVERUIMOVES = function(arg)
    if arg == "reset" then
        wipe(moveCounts); wipe(moveOrder); wipe(shifts)
        print("FUI moves: cleared")
        return
    end
    print("FUI moves: shifted in the last combat:", #shifts > 0 and table.concat(shifts, "; ") or "none")
    for _, key in ipairs(moveOrder) do print("FUI moves:", moveCounts[key] .. "x", key) end
    if #moveOrder == 0 then print("FUI moves: no SetPoint in combat yet") end
    local names = {}
    for name in pairs(unmanaged) do names[#names + 1] = name end
    table.sort(names)
    print("FUI moves: out of the client layout:", #names > 0 and table.concat(names, ", ") or "none")
end
