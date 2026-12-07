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
    local r, g, b, alpha = settingColor("editGridColor", { 0.92, 0.75, 0.48, 0.23 })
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

local undockEntry
local function resetPosition(entry)
    if undockEntry then undockEntry(entry) end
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

local function displayedScale(entry)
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
    if not entry.points then entry.points = points(frame) end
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
        local member = _G[name]
        if member then visit(member) end
    end
end

local function setScale(entry, value)
    local frame = entry.frame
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
    local custom = config.count ~= nil or config.rows ~= nil
    local signature = custom and (barCount(entry) .. ":" .. barRows(entry)) or "stock"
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
    local _, offsets, count = ui.ComputeBarGrid(barCount(entry), barRows(entry), spec.vertical, spec.leftward,
        first:GetWidth() + (spec.gap or 6))
    local corner = spec.vertical and (spec.leftward and "TOPRIGHT" or "TOPLEFT") or "BOTTOMLEFT"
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

local function layoutAuras(entry)
    local spec, config = entry and entry.aura, entry and entry.config
    if not spec or not config then return end
    local hidden = config.hidden == true
    for _, name in ipairs(spec.extra or {}) do park(_G[name], hidden) end
    local custom = config.columns ~= nil or config.rows ~= nil
    local list = {}
    for index = 1, spec.max() do
        local button = _G[spec.prefix .. index]
        -- Consolidated buffs live in the stock tooltip container and keep its layout.
        if button and button:IsShown() and not button.consolidated then list[#list + 1] = button end
    end
    local first = list[1]
    local columns, rows = auraColumns(entry), auraRows(entry)
    local stepX = first and first:GetWidth() + 5
    local stepY = first and first:GetHeight() + 15
    for k, button in ipairs(list) do
        local slot = k - 1
        local row = math.floor(slot / columns)
        park(button, hidden or (custom and row >= rows))
        if custom and k > 1 and row < rows then
            button:ClearAllPoints()
            button:SetPoint("TOPRIGHT", first, "TOPRIGHT", -(slot % columns) * stepX, -row * stepY)
        end
    end
    -- Icons the stock UI no longer shows go back to their parent, ready for the next aura.
    if not hidden then
        for index = 1, spec.max() do
            local button = _G[spec.prefix .. index]
            if button and not button:IsShown() then park(button, false) end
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

local function boundsRect(entry)
    local left, bottom, right, top
    groupMembers(entry.bounds, function(member)
        if member.GetParent and member:GetParent() == hider then return end
        local x, y, w, h = rect(member)
        if not x then return end
        left, bottom = math.min(left or x, x), math.min(bottom or y, y)
        right, top = math.max(right or x + w, x + w), math.max(top or y + h, y + h)
    end)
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

-- Frame-to-frame docking: directed parent-child attachment with preserved alignment
-- (CENTER / START / END / OFFSET) and CombatMeter-style edge/crossing snap + Shift-drag cluster move.
local DOCK_SNAP, DOCK_OVERLAP, ALIGN_TOL = 6, 16, 6
local refreshOverlay

local function canDock(entry)
    return entry and entry.frame and not entry.removed and not held(entry) and not entry.frame.group
        and not entry.docked and not (entry.castOwner and entry.config and entry.config.detached ~= true)
end

local function dockRoot(entry)
    local seen = {}
    while entry and entry.dockParent and not seen[entry] do
        seen[entry] = true
        entry = entry.dockParent
    end
    return entry
end

local function dockChildren(parent)
    local kids = {}
    for _, entry in ipairs(entries) do
        if entry.dockParent == parent then kids[#kids + 1] = entry end
    end
    return kids
end

local function dockCluster(root)
    local list, seen, i = {}, {}, 1
    if root then
        list[1] = root
        seen[root] = true
    end
    while i <= #list do
        local cur = list[i]
        for _, entry in ipairs(entries) do
            if entry.dockParent == cur and not seen[entry] then
                seen[entry] = true
                list[#list + 1] = entry
            end
        end
        i = i + 1
    end
    return list
end

local function isDescendant(node, ancestor)
    local seen = {}
    while node and not seen[node] do
        if node == ancestor then return true end
        seen[node] = true
        node = node.dockParent
    end
    return false
end

-- True when `frame` is `ancestor`, a WoW child/descendant of `ancestor`, or anchored (directly or
-- transitively) to `ancestor` or one of its descendants. Anchoring `ancestor` to such a `frame` creates
-- a C++ CSimpleFrame layout cycle in 3.3.5a that hangs the client (AppHangB1).
local function dependsOnFrame(frame, ancestor, seen)
    if not frame or not ancestor then return false end
    seen = seen or {}
    if seen[frame] then return false end
    seen[frame] = true
    if frame == ancestor then return true end
    if frame == UIParent then return false end
    local parent = frame.GetParent and frame:GetParent()
    if parent and dependsOnFrame(parent, ancestor, seen) then return true end
    if frame.GetNumPoints then
        for i = 1, frame:GetNumPoints() do
            local rel = select(2, frame:GetPoint(i))
            if rel and dependsOnFrame(rel, ancestor, seen) then return true end
        end
    end
    return false
end

local function anchorCoord(l, b, r, t, point)
    local x = point:find("LEFT") and l or point:find("RIGHT") and r or (l + r) / 2
    local y = point:find("TOP") and t or point:find("BOTTOM") and b or (b + t) / 2
    return x, y
end

local function dockAnchorPair(side, align)
    if side == "BOTTOM" then
        if align == "CENTER" then return "TOP", "BOTTOM" end
        if align == "END" then return "TOPRIGHT", "BOTTOMRIGHT" end
        return "TOPLEFT", "BOTTOMLEFT"
    elseif side == "TOP" then
        if align == "CENTER" then return "BOTTOM", "TOP" end
        if align == "END" then return "BOTTOMRIGHT", "TOPRIGHT" end
        return "BOTTOMLEFT", "TOPLEFT"
    elseif side == "LEFT" then
        if align == "CENTER" then return "RIGHT", "LEFT" end
        if align == "END" then return "BOTTOMRIGHT", "BOTTOMLEFT" end
        return "TOPRIGHT", "TOPLEFT"
    else
        if align == "CENTER" then return "LEFT", "RIGHT" end
        if align == "END" then return "BOTTOMLEFT", "BOTTOMRIGHT" end
        return "TOPLEFT", "TOPRIGHT"
    end
end

local function placeEntryAtTopLeft(entry, left, top)
    if not entry or not left or not top then return end
    local boxL, boxB, boxR, boxT = entryBox(entry)
    local frameL, frameB, frameW, frameH = rect(entry.frame)
    local width = boxL and (boxR - boxL) or (frameW or 0)
    local height = boxL and (boxT - boxB) or (frameH or 0)
    local ox = (boxL and frameL) and (boxL - frameL) or 0
    local oy = (boxT and frameB) and (boxT - (frameB + frameH)) or 0
    local px = left - ox + (frameW or width) - UIParent:GetRight()
    local py = top - oy - UIParent:GetTop()
    if entry.config then
        if entry.legacy then settings[entry.legacy] = { px, py } else entry.config.position = { px, py } end
    end
    move(entry, px, py)
    unmanage(entry)
end

local function placeDockChild(entry)
    local parent, dock = entry and entry.dockParent, entry and entry.dock
    if not parent or not dock then return end
    if dependsOnFrame(parent.frame, entry.frame) then
        entry.dockParent, entry.dock = nil, nil
        return
    end
    local myPoint, relPoint = dockAnchorPair(dock.side, dock.align)
    local ratio = screenScale(entry.frame)
    local dx, dy = 0, 0
    if not parent.members and not parent.bounds and not entry.members and not entry.bounds then
        if dock.align == "OFFSET" and type(dock.offset) == "number" then
            if dock.side == "TOP" or dock.side == "BOTTOM" then
                dx = dock.offset / ratio
            else
                dy = -dock.offset / ratio
            end
        end
    else
        local pL, pB, pR, pT = entryBox(parent)
        local pfL, pfB, pfW, pfH = rect(parent.frame)
        local eL, eB, eR, eT = entryBox(entry)
        local efL, efB, efW, efH = rect(entry.frame)
        if not pfL or not efL then return end
        pL, pB, pR, pT = pL or pfL, pB or pfB, pR or (pfL + pfW), pT or (pfB + pfH)
        eL, eB, eR, eT = eL or efL, eB or efB, eR or (efL + efW), eT or (efB + efH)
        local px, py = anchorCoord(pL, pB, pR, pT, relPoint)
        if dock.align == "OFFSET" and type(dock.offset) == "number" then
            if dock.side == "TOP" or dock.side == "BOTTOM" then
                px = px + dock.offset
            else
                py = py - dock.offset
            end
        end
        local ecx, ecy = anchorCoord(eL, eB, eR, eT, myPoint)
        local efx, efy = anchorCoord(efL, efB, efL + efW, efB + efH, myPoint)
        local pfx, pfy = anchorCoord(pfL, pfB, pfL + pfW, pfB + pfH, relPoint)
        dx = (px - (ecx - efx) - pfx) / ratio
        dy = (py - (ecy - efy) - pfy) / ratio
    end
    if not entry.points then entry.points = points(entry.frame) end
    placing = true
    entry.frame:ClearAllPoints()
    entry.frame:SetPoint(myPoint, parent.frame, relPoint, dx, dy)
    placing = false
    unmanage(entry)
end

local function placeDockSubtree(root)
    local cluster = dockCluster(root)
    for i = 2, #cluster do placeDockChild(cluster[i]) end
end

local function placeAllDocks()
    for _, entry in ipairs(entries) do
        if not entry.dockParent then
            for _, child in ipairs(dockChildren(entry)) do
                placeDockSubtree(entry)
                break
            end
        end
    end
end

local function saveDocks()
    if not settings then return end
    local saved, count = {}, 0
    -- Preserve saved docks whose frames have not registered yet (late modules).
    if type(settings.editDocks) == "table" then
        for name, rec in pairs(settings.editDocks) do
            if type(name) == "string" and type(rec) == "table" and type(rec.target) == "string"
                and (not byName[name] or not byName[rec.target]) then
                saved[name] = {
                    target = rec.target, side = rec.side,
                    align = rec.align, offset = rec.offset,
                }
                count = count + 1
            end
        end
    end
    for _, entry in ipairs(entries) do
        if entry.dockParent and entry.dock then
            saved[entry.name] = {
                target = entry.dock.target, side = entry.dock.side,
                align = entry.dock.align, offset = entry.dock.offset,
            }
            count = count + 1
        end
    end
    settings.editDocks = count > 0 and saved or nil
end

local function refreshClusterOverlays(list)
    if not editor:IsShown() or not refreshOverlay or not list then return end
    for _, member in ipairs(list) do
        if member ~= dragging then refreshOverlay(member) end
    end
end

undockEntry = function(entry)
    if not entry then return end
    local children = dockChildren(entry)
    if not entry.dockParent and #children == 0 then return end
    for _, child in ipairs(children) do
        local cL, _, _, cT = entryBox(child)
        child.dockParent, child.dock = nil, nil
        if cL and cT then placeEntryAtTopLeft(child, cL, cT) end
        placeDockSubtree(child)
        if editor:IsShown() and refreshOverlay then refreshOverlay(child) end
    end
    if entry.dockParent then
        local eL, _, _, eT = entryBox(entry)
        entry.dockParent, entry.dock = nil, nil
        if eL and eT then placeEntryAtTopLeft(entry, eL, eT) end
        if editor:IsShown() and refreshOverlay then refreshOverlay(entry) end
    end
    saveDocks()
end

local function attachEntry(entry, target, side)
    if not entry or not target or not side or entry == target or isDescendant(target, entry)
        or dependsOnFrame(target.frame, entry.frame) then
        return
    end
    local eL, eB, eR, eT = entryBox(entry)
    local pL, pB, pR, pT = entryBox(target)
    if not eL or not pL then return end
    local align, offset = "START", nil
    if side == "TOP" or side == "BOTTOM" then
        local dCenter = math.abs((eL + eR) / 2 - (pL + pR) / 2)
        local dStart = math.abs(eL - pL)
        local dEnd = math.abs(eR - pR)
        local bestD = ALIGN_TOL + 0.001
        if dCenter < bestD then align, bestD = "CENTER", dCenter end
        if dStart < bestD then align, bestD = "START", dStart end
        if dEnd < bestD then align, bestD = "END", dEnd end
        if bestD > ALIGN_TOL then
            align, offset = "OFFSET", math.floor(eL - pL + 0.5)
        end
    else
        local dCenter = math.abs((eB + eT) / 2 - (pB + pT) / 2)
        local dStart = math.abs(eT - pT)
        local dEnd = math.abs(eB - pB)
        local bestD = ALIGN_TOL + 0.001
        if dCenter < bestD then align, bestD = "CENTER", dCenter end
        if dStart < bestD then align, bestD = "START", dStart end
        if dEnd < bestD then align, bestD = "END", dEnd end
        if bestD > ALIGN_TOL then
            align, offset = "OFFSET", math.floor(pT - eT + 0.5)
        end
    end
    entry.dockParent = target
    entry.dock = { target = target.name, side = side, align = align, offset = offset }
    placeDockChild(entry)
    saveDocks()
    if editor:IsShown() and refreshOverlay then refreshOverlay(entry) end
end

local function findDockTarget(entry)
    if entry.dockParent or not canDock(entry) then return end
    local left, bottom, right, top = entryBox(entry)
    if not left then return end
    local side, target, nearest = nil, nil, DOCK_SNAP
    for _, peer in ipairs(entries) do
        if peer ~= entry and canDock(peer) and not isDescendant(peer, entry)
            and not dependsOnFrame(peer.frame, entry.frame)
            and (not peer.isActive or peer.isActive())
            and ((peer.overlay and peer.overlay:IsShown()) or peer.frame:IsVisible()) then
            local peerLeft, peerBottom, peerRight, peerTop = entryBox(peer)
            if peerLeft then
                local depth = {
                    LEFT = right - peerLeft, RIGHT = peerRight - left,
                    TOP = peerTop - bottom, BOTTOM = top - peerBottom,
                }
                local function consider(candidate, distance)
                    if distance <= nearest then side, target, nearest = candidate, peer, distance end
                end
                if depth.LEFT > 0 and depth.RIGHT > 0 and depth.TOP > 0 and depth.BOTTOM > 0 then
                    local best
                    for _, candidate in ipairs({ "LEFT", "RIGHT", "TOP", "BOTTOM" }) do
                        if not best or depth[candidate] < depth[best] then best = candidate end
                    end
                    consider(best, 0)
                else
                    local overlapY = math.min(DOCK_OVERLAP, (top - bottom) / 2, (peerTop - peerBottom) / 2)
                    local overlapX = math.min(DOCK_OVERLAP, (right - left) / 2, (peerRight - peerLeft) / 2)
                    local function near(candidate)
                        local gap = -depth[candidate]
                        if gap >= 0 then consider(candidate, gap) end
                    end
                    if math.min(top, peerTop) - math.max(bottom, peerBottom) >= overlapY then
                        near("LEFT")
                        near("RIGHT")
                    end
                    if math.min(right, peerRight) - math.max(left, peerLeft) >= overlapX then
                        near("TOP")
                        near("BOTTOM")
                    end
                end
            end
        end
    end
    return side, target
end

local validSides = { LEFT = true, RIGHT = true, TOP = true, BOTTOM = true }
local validAligns = { CENTER = true, START = true, END = true, OFFSET = true }

local function linkSavedDocks()
    if not settings or type(settings.editDocks) ~= "table" then return end
    for name, rec in pairs(settings.editDocks) do
        if type(name) == "string" and type(rec) == "table" then
            local entry = byName[name]
            local target = type(rec.target) == "string" and byName[rec.target]
            if entry and not entry.dockParent and target and entry ~= target and canDock(entry) and canDock(target)
                and validSides[rec.side] and validAligns[rec.align]
                and not isDescendant(target, entry) and not dependsOnFrame(target.frame, entry.frame) then
                entry.dockParent = target
                entry.dock = {
                    target = target.name,
                    side = rec.side,
                    align = rec.align,
                    offset = rec.align == "OFFSET" and tonumber(rec.offset) or nil,
                }
            end
        end
    end
end

local function resetAllDocks()
    for _, entry in ipairs(entries) do entry.dockParent, entry.dock = nil, nil end
    if settings then settings.editDocks = nil end
end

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
    if position and not entry.dockParent then
        move(entry, position[1], position[2])
        unmanage(entry)
    end
end

refreshOverlay = function(entry)
    local overlay = entry.overlay
    if not overlay or dragging == entry then return end
    -- entry.isActive: the module says the frame is switched off right now (hidden gryphon ends); no outline then.
    if entry.removed or (entry.isActive and not entry.isActive()) then
        overlay:Hide()
        return
    end
    local left, bottom, width, height = trimmedRect(entry, entry.frame)
    if not left or held(entry) or (entry.castOwner and entry.config.detached ~= true) then
        overlay:Hide()
        return
    end
    local right, top = left + width, bottom + height
    local off = entry.config and entry.config.hidden == true
    if overlay.label then
        overlay.label:SetText(off and (entry.label .. (ru and " (скрыт)" or " (hidden)")) or entry.label)
        overlay.label:SetAlpha(off and 0.6 or 1)
    end
    local visible = entry.frame:IsVisible()
    local function include(member)
        if not member:IsShown() then return end
        local x, y, w, h = trimmedRect(entry, member)
        if not x then return end
        left, bottom = math.min(left, x), math.min(bottom, y)
        right, top = math.max(right, x + w), math.max(top, y + h)
        visible = visible or member:IsVisible()
    end
    groupMembers(entry.members, include)
    if entry.boundsOnly then
        local x, y, w, h = boundsRect(entry)
        if x then left, bottom, right, top = x, y, x + w, y + h end
    else
        groupMembers(entry.bounds, include)
    end
    overlay:SetFrameLevel((visible and 80 or 40) + ((right - left) * (top - bottom) < 6500 and 10 or 0))
    overlay:ClearAllPoints()
    overlay:SetSize(math.max(26, right - left), math.max(19, top - bottom))
    overlay:SetPoint("CENTER", UIParent, "BOTTOMLEFT", (left + right) / 2, (bottom + top) / 2)
    overlay:Show()
end

local function schedule()
    if not settings then return end
    driver:SetScript("OnUpdate", function(self)
        self:SetScript("OnUpdate", nil)
        if InCombatLockdown() then return end
        for _, entry in ipairs(entries) do
            if entry ~= dragging and not entry.moving then apply(entry) end
        end
        placeAllDocks()
        if ui.ActionBars and ui.ActionBars.LayoutForeverBars then ui.ActionBars.LayoutForeverBars() end
        if editor:IsShown() then
            for _, entry in ipairs(entries) do refreshOverlay(entry) end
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
        -- The stock layout comes back with the next anchor update.
        if entry.aura.prefix == "BuffButton" and BuffFrame_UpdateAllBuffAnchors then BuffFrame_UpdateAllBuffAnchors()
        elseif DebuffButton_UpdateAnchors then
            for index = 1, entry.aura.max() do
                local button = _G["DebuffButton" .. index]
                if button and button:IsShown() then DebuffButton_UpdateAnchors("DebuffButton", index) end
            end
        end
        layoutAuras(entry)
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

local function snap(value, origin, low, high)
    local step = settings.editGridSpacing
    local first = math.ceil((low - origin) / step)
    local last = math.floor((high - origin) / step)
    if first > last then return value end
    local nearest = math.floor((value - origin) / step + 0.5)
    return origin + math.max(first, math.min(last, nearest)) * step
end

local CENTER_TOL = 4
local dockHover, draggingRoot, draggingCluster

local function setDockHighlight(target, on)
    local ov = target and target.overlay
    if not ov then return end
    if on then
        ov:SetBackdropBorderColor(1, 0.82, 0.2, 0.95)
    elseif ov.paint then
        ov.paint(false)
    end
end

local function clearDockHighlight()
    if dockHover then
        setDockHighlight(dockHover, false)
        dockHover = nil
    end
end

local function updateCenterGuides(entry, target, left, bottom, width, height)
    if not editor:IsShown() then
        hideGuides()
        return
    end
    local cx, cy = left + width / 2, bottom + height / 2
    local ux, uy = UIParent:GetCenter()
    local bestX, bestXD = nil, CENTER_TOL
    local bestY, bestYD = nil, CENTER_TOL
    local spanVLow, spanVHigh, spanVFull
    local spanHLow, spanHHigh, spanHFull
    if ux and math.abs(cx - ux) <= bestXD then
        bestX, bestXD, spanVFull = ux, math.abs(cx - ux), true
    end
    if uy and math.abs(cy - uy) <= bestYD then
        bestY, bestYD, spanHFull = uy, math.abs(cy - uy), true
    end
    local skip = {}
    if draggingCluster then
        for _, member in ipairs(draggingCluster) do skip[member] = true end
    end
    skip[entry] = true
    skip[target] = true
    for _, other in ipairs(entries) do
        if not skip[other] and other.overlay and other.overlay:IsShown() then
            local ol, ob, ow, oh = rect(other.overlay)
            if ol and ow and oh then
                local ocx, ocy = ol + ow / 2, ob + oh / 2
                local dx = math.abs(cx - ocx)
                if dx <= bestXD and not (spanVFull and ux and math.abs(ocx - ux) <= 0.5) then
                    bestX, bestXD = ocx, dx
                    spanVLow = math.min(bottom, ob)
                    spanVHigh = math.max(bottom + height, ob + oh)
                    spanVFull = ux and math.abs(ocx - ux) <= 0.5
                end
                local dy = math.abs(cy - ocy)
                if dy <= bestYD and not (spanHFull and uy and math.abs(ocy - uy) <= 0.5) then
                    bestY, bestYD = ocy, dy
                    spanHLow = math.min(left, ol)
                    spanHHigh = math.max(left + width, ol + ow)
                    spanHFull = uy and math.abs(ocy - uy) <= 0.5
                end
            end
        end
    end
    local snapDX, snapDY = 0, 0
    if bestX then
        if settings and settings.editSnap then snapDX = bestX - cx end
        guideV:ClearAllPoints()
        if spanVFull or not spanVLow then
            guideV:SetPoint("TOP", guides, "TOP", 0, 0)
            guideV:SetPoint("BOTTOM", guides, "BOTTOM", 0, 0)
        else
            guideV:SetPoint("TOP", guides, "BOTTOM", bestX - (ux or 0), spanVHigh)
            guideV:SetPoint("BOTTOM", guides, "BOTTOM", bestX - (ux or 0), spanVLow)
        end
        guideV:Show()
    else
        guideV:Hide()
    end
    if bestY then
        if settings and settings.editSnap then snapDY = bestY - cy end
        guideH:ClearAllPoints()
        if spanHFull or not spanHLow then
            guideH:SetPoint("LEFT", guides, "LEFT", 0, 0)
            guideH:SetPoint("RIGHT", guides, "RIGHT", 0, 0)
        else
            guideH:SetPoint("LEFT", guides, "LEFT", spanHLow, bestY - (uy or 0))
            guideH:SetPoint("RIGHT", guides, "LEFT", spanHHigh, bestY - (uy or 0))
        end
        guideH:Show()
    else
        guideH:Hide()
    end
    if bestX or bestY then guides:Show() else guides:Hide() end
    return snapDX, snapDY, bestX ~= nil, bestY ~= nil
end

local function preview(entry)
    local target = draggingRoot or entry
    local left, bottom = entry.overlay:GetCenter()
    if not left or not bottom or InCombatLockdown() then return end
    local width, height = entry.overlay:GetSize()
    entry.x = entry.startX + left - entry.handleX
    entry.y = entry.startY + bottom - entry.handleY
    local boxLeft, boxBottom = left - width / 2, bottom - height / 2
    local cdx, cdy, hasCenterX, hasCenterY = updateCenterGuides(entry, target, boxLeft, boxBottom, width, height)
    if settings.editSnap then
        local x, y = UIParent:GetCenter()
        if hasCenterX then
            entry.x = entry.x + cdx
        else
            local edgeX = boxLeft
            entry.x = entry.x + snap(edgeX, x, UIParent:GetLeft(), UIParent:GetRight() - width) - edgeX
        end
        if hasCenterY then
            entry.y = entry.y + cdy
        else
            local edgeY = boxBottom + height
            entry.y = entry.y + snap(edgeY, y, UIParent:GetBottom() + height, UIParent:GetTop()) - edgeY
        end
    end
    move(target, entry.x, entry.y)
    if ui.ActionBars and ui.ActionBars.LayoutForeverBars then ui.ActionBars.LayoutForeverBars() end
    if draggingCluster then
        refreshClusterOverlays(draggingCluster)
    elseif canDock(entry) then
        local _, dockTarget = findDockTarget(entry)
        if dockTarget ~= dockHover then
            clearDockHighlight()
            if dockTarget then
                dockHover = dockTarget
                setDockHighlight(dockHover, true)
            end
        end
    end
end

local function stopDrag(commit)
    local entry = dragging
    if not entry then return end
    local root, cluster, detached = draggingRoot, draggingCluster, draggingDetached
    local target = root or entry
    entry.overlay:StopMovingOrSizing()
    entry.overlay:SetScript("OnUpdate", nil)
    hideGuides()
    clearDockHighlight()
    if commit and not InCombatLockdown() then
        preview(entry)
        hideGuides()
        clearDockHighlight()
        if entry.x then
            local position = { entry.x, entry.y }
            if target.legacy then
                settings[target.legacy] = position
            else
                target.config.position = position
            end
            if target.onDragStop then target.onDragStop() end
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
        if root then
            placeDockSubtree(root)
            refreshClusterOverlays(cluster)
        elseif canDock(entry) then
            local side, dockTarget = findDockTarget(entry)
            if side and dockTarget then attachEntry(entry, dockTarget, side) end
        end
    else
        for _, item in ipairs(detached or {}) do
            restorePoints(item.entry)
            refreshOverlay(item.entry)
        end
        target.cancelled = true
    end
    dragging, draggingRoot, draggingCluster, draggingDetached = nil, nil, nil, nil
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
    resetAllDocks()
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

local function createOverlay(entry)
    local overlay = CreateFrame("Button", nil, editor)
    overlay:SetFrameStrata("HIGH")
    overlay:SetMovable(true)
    overlay:SetClampedToScreen(true)
    overlay:EnableMouse(true)
    overlay:RegisterForDrag("LeftButton")
    overlay:RegisterForClicks("RightButtonUp")
    overlay:SetBackdrop(overlayBackdrop)
    local function paint(hover)
        local r, g, b, a = settingColor("editOverlayColor", { 0.26, 0.64, 0.95, 0.36 })
        overlay:SetBackdropColor(r, g, b, hover and math.min(1, a + 0.14) or a)
        overlay:SetBackdropBorderColor(math.min(1, r + 0.3), math.min(1, g + 0.18), math.min(1, b + 0.05), 0.60)
    end
    overlay.paint = paint
    paint(false)
    local label = overlay:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("CENTER")
    label:SetText(entry.label)
    overlay.label = label
    overlay:SetScript("OnEnter", function() paint(true) end)
    overlay:SetScript("OnLeave", function() paint(false) end)
    overlay:SetScript("OnClick", function()
        if InCombatLockdown() or held(entry) then return end
        -- Frames with their own settings page (tracker groups, raid frames) open it at once.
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
        local inCluster = entry.dockParent ~= nil or #dockChildren(entry) > 0
        if inCluster and IsShiftKeyDown and IsShiftKeyDown() then
            draggingRoot = dockRoot(entry)
            draggingCluster = dockCluster(draggingRoot)
        else
            undockEntry(entry)
            draggingRoot, draggingCluster = nil, nil
        end
        local target = draggingRoot or entry
        local left, bottom, width, height = rect(target.frame)
        if not left then draggingRoot, draggingCluster = nil, nil return end
        entry.startX = left + width - UIParent:GetRight()
        entry.startY = bottom + height - UIParent:GetTop()
        entry.handleX, entry.handleY = self:GetCenter()
        if not entry.handleX then draggingRoot, draggingCluster = nil, nil return end
        dragging = entry
        draggingDetached = not draggingCluster and detachClientDependents(target) or nil
        entry.x, entry.y = nil, nil
        if target.onDragStart then target.onDragStart() end
        self:StartMoving()
        self:SetScript("OnUpdate", function() preview(entry) end)
    end)
    overlay:SetScript("OnDragStop", function() stopDrag(true) end)
    entry.overlay = overlay
end

function ui.RegisterEditFrame(frame, label, category, slider, legacyPosition)
    local name = frame and frame:GetName()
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
        linkSavedDocks()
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
add("ShapeshiftBarFrame", "Стойки и формы", "Stances and forms")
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
-- After a reset the stock point is back; the micro menu centres its (wider) row again. Its size is fixed at
-- 110 % (user's request 2026-12-07): the scale slider stands still and a reset or a saved layout keeps it.
if micro then
    micro.fixedScale = 1.1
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
-- StockPanels.lua). A hidden end has no outline; the "Show gryphons" switch brings both ends back.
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
        entry.isActive = function() return gryphonShown(entry) end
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
pinBack(add("WatchFrame", "Отслеживание заданий", "Quest tracker"))
pinBack(add("DurabilityFrame", "Прочность", "Durability"))

for name, spec in pairs(barSpecs) do
    if byName[name] then byName[name].bar = spec end
end
if byName.ConsolidatedBuffs then byName.ConsolidatedBuffs.aura = auraSpecs.ConsolidatedBuffs end
-- Stock code reads the unit of these frames from their parent, so they cannot be parked.
for _, name in ipairs({ "TargetFrameToT", "FocusFrameToT" }) do
    if byName[name] then byName[name].noToggle = true end
end
if BuffFrame_UpdateAllBuffAnchors then
    hooksecurefunc("BuffFrame_UpdateAllBuffAnchors", function() layoutAuras(byName.ConsolidatedBuffs) end)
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

local debuffs = {}
for i = 2, DEBUFF_MAX_DISPLAY or 16 do debuffs[#debuffs + 1] = "DebuffButton" .. i end
local function registerDebuffs()
    if DebuffButton1 and not byName.DebuffButton1 then
        local entry = add("DebuffButton1", "Дебафы", "Debuffs", debuffs)
        if entry then entry.aura = auraSpecs.DebuffButton1 end
        if editor:IsShown() then createOverlay(byName.DebuffButton1) end
    end
end
registerDebuffs()
if DebuffButton_UpdateAnchors then
    hooksecurefunc("DebuffButton_UpdateAnchors", function(_, index)
        layoutAuras(byName.DebuffButton1)
        if index ~= 1 then return end
        registerDebuffs()
        layoutAuras(byName.DebuffButton1)
        schedule()
    end)
end

editor:SetScript("OnShow", function()
    placeEditor()
    redrawGrid()
    refreshGryphonBox()
    for _, entry in ipairs(entries) do
        if not entry.overlay then createOverlay(entry) end
        refreshOverlay(entry)
    end
end)
editor:SetScript("OnHide", function()
    stopDrag(not InCombatLockdown())
    hideGuides()
    clearDockHighlight()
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
local function deepCopy(value)
    if type(value) ~= "table" then return value end
    local result = {}
    for k, v in pairs(value) do result[k] = deepCopy(v) end
    return result
end

local function loadLayout(source, skip)
    if not settings then return false end
    resetAllDocks()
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

ui.EditMode = {
    Open = openEditor,
    ApplyLayout = function(name) return ui.ApplyEditLayout(name) end,
    Apply = function()
        redrawGrid()
        for _, entry in ipairs(entries) do
            if entry.overlay then entry.overlay.paint(false) end
        end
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
    Docked = function(name)
        local entry = byName[name]
        return entry and entry.dockParent ~= nil or false
    end,
    IsOpen = function() return editor:IsShown() end,
    IsDragging = function() return dragging ~= nil end,
    Close = function() editor:Hide() end,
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
        linkSavedDocks()
        ui.Checkbox(editor, "editGrid", ru and "Показывать сетку" or "Show grid", -34, false, redrawGrid, nil, 166)
        local snapControl = ui.Checkbox(editor, "editSnap", ru and "Прилипание к сетке" or "Snap to grid",
            -34, false, function() end, nil, 196)
        snapControl:ClearAllPoints()
        snapControl:SetPoint("TOPLEFT", 196, -38)
        ui.Slider(editor, "editGridSpacing", ru and "Шаг сетки" or "Grid spacing", -81,
            { 8, 64, 4, 24 }, redrawGrid)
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
