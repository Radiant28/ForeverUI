-- ForeverUI own party and raid frames: Edit Mode anchor (ForeverStockUIRaidAnchor), party/raid spot memory,
-- growth pin and drag handle (ForeverStockUIRaidHandle).
local _, ui = ...
local L, Suite, GF = ui.L, ui.Suite, ui.GroupFrames
local floor, max, min, abs = math.floor, math.max, math.min, math.abs
local GetTime, InCombatLockdown = GetTime, InCombatLockdown
local GetNumRaidMembers, GetCursorPosition, GetMouseFocus, MouseIsOver =
    GetNumRaidMembers, GetCursorPosition, GetMouseFocus, MouseIsOver

local anchor = CreateFrame("Frame", "ForeverStockUIRaidAnchor", UIParent)
anchor:SetWidth(220)
anchor:SetHeight(160)
anchor:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 22, -240)
anchor:SetClampedToScreen(true)
anchor:Hide()
GF.anchor = anchor
local attaching

local mock = CreateFrame("Frame", nil, anchor)
mock:SetAllPoints(anchor)
mock.cells = {}
for i = 1, 10 do
    local cell = mock:CreateTexture(nil, "ARTWORK")
    cell:SetTexture(ui.MediaPath and ui.MediaPath("statusbar", "WoW Forever Raid", true) or Suite.art.bar)
    mock.cells[i] = cell
end
local mockLabel = mock:CreateFontString(nil, "OVERLAY", "GameFontNormal")
mockLabel:SetPoint("CENTER")
mockLabel:SetText(L("Фреймы группы и рейда", "Party and raid frames"))
GF.anchorMock = mock

local function editEntry()
    return anchor.editEntry
end

local function savedPosition()
    local entry = editEntry()
    local config = entry and entry.config
    return config and type(config.position) == "table"
end

local function drawMock()
    local width, height = anchor:GetWidth(), anchor:GetHeight()
    local cw, ch = (width - 6) / 2, (height - 12) / 5
    for i, cell in ipairs(mock.cells) do
        local col, row = (i - 1) % 2, floor((i - 1) / 2)
        cell:ClearAllPoints()
        cell:SetPoint("TOPLEFT", anchor, "TOPLEFT", 2 + col * (cw + 2), -2 - row * (ch + 2))
        cell:SetWidth(cw)
        cell:SetHeight(ch)
        local shade = 0.55 + 0.08 * ((i * 3) % 5)
        cell:SetVertexColor(0.2 * shade, 0.75 * shade, 0.3 * shade, 0.8)
    end
end

local function finite(value) return type(value) == "number" and abs(value) < math.huge end

function GF.LeftPinnedOffset(left, width, parentRight)
    return left + width - parentRight
end

function GF.GrowOffset(x, y, savedW, savedH, w, h, mode)
    local dx = finite(savedW) and (w - savedW) or 0
    if mode == "corner" then return x + dx, y end
    return x + dx / 2, y
end

function GF.ResizeAnchor(width, height)
    local entry = editEntry()
    local config = entry and entry.config
    local position = savedPosition() and config.position
    local ratio = anchor:GetEffectiveScale() / UIParent:GetEffectiveScale()
    if ratio <= 0 then ratio = 1 end
    anchor:SetWidth(width / ratio)
    anchor:SetHeight(height / ratio)
    if not position then return end
    local savedWidth = config.width
    local w, h = width, height
    config.width, config.height = w, h
    local parentRight = UIParent:GetRight()
    if not (finite(savedWidth) and finite(position[1]) and finite(position[2]) and parentRight) then return end
    local mode = GF.Settings().rfGrowth == "corner" and "corner" or "center"
    if config.pinMode ~= mode or not finite(config.pinX) or not finite(config.lastX)
        or abs(config.lastX - position[1]) > 0.5 then
        local left = parentRight + position[1] - savedWidth
        config.pinX, config.pinMode = mode == "corner" and left or left + savedWidth / 2, mode
    end
    local left = mode == "corner" and config.pinX or config.pinX - w / 2
    local x = GF.LeftPinnedOffset(left, w, parentRight)
    config.lastX = x
    if abs(x - position[1]) <= 0.5 then return end
    position[1] = x
    attaching = true
    anchor:ClearAllPoints()
    anchor:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", x / ratio, position[2] / ratio)
    attaching = nil
    return x, position[2]
end

function GF.RestoreAnchor()
    local entry = editEntry()
    local config = entry and entry.config
    if not (config and savedPosition()) then return end
    local position = config.position
    if not (finite(position[1]) and finite(position[2])) then return end
    local ratio = anchor:GetEffectiveScale() / UIParent:GetEffectiveScale()
    if ratio <= 0 then ratio = 1 end
    if finite(config.width) and config.width > 20 then anchor:SetWidth(config.width / ratio) end
    if finite(config.height) and config.height > 20 then anchor:SetHeight(config.height / ratio) end
    anchor:ClearAllPoints()
    anchor:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", position[1] / ratio, position[2] / ratio)
end

local reapplyTimer = CreateFrame("Frame")
function GF.ReapplyPosition(delayed)
    local entry = editEntry()
    local config = entry and entry.config
    if config then config.pinX, config.lastX, config.pinMode = nil, nil, nil end
    local function run()
        if InCombatLockdown() then
            ui.RunOutOfCombat("gfReapply", run)
            return
        end
        GF.RestoreAnchor()
        GF.SyncAnchor()
        if GF.PinRoot then GF.PinRoot() end
    end
    run()
    if delayed == false then return end
    local waited, marks = 0, { 0.3, 1.5 }
    reapplyTimer:SetScript("OnUpdate", function(self, elapsed)
        waited = waited + elapsed
        if waited < marks[1] then return end
        table.remove(marks, 1)
        if #marks == 0 then self:SetScript("OnUpdate", nil) end
        run()
    end)
end

function GF.SpotKind()
    local raid = GetNumRaidMembers and GetNumRaidMembers() or 0
    return raid > 0 and "raid" or "party"
end

function GF.SpotBorrowed(config)
    return config.spotBorrowed == true and type(config.position) == "table" and rawequal(config.position, GF.borrowedSpot)
end

function GF.SwitchSpot(kind)
    local entry = editEntry()
    local config = entry and entry.config
    if not config then return false end
    kind = kind or GF.SpotKind()
    local current = config.spotKind
    if current == kind then return false end
    if current ~= "party" and current ~= "raid" then
        config.spotKind = kind
        return false
    end
    if InCombatLockdown() or GF.IsHandleDragging() or (ui.EditMode and ui.EditMode.IsDragging and ui.EditMode.IsDragging()) then
        return false
    end
    local spots = type(config.spots) == "table" and config.spots or {}
    config.spots = spots
    local position = config.position
    if type(position) == "table" and not GF.SpotBorrowed(config) then
        spots[current] = { position = { position[1], position[2] }, width = config.width, height = config.height }
    elseif not GF.SpotBorrowed(config) then
        spots[current] = nil
    end
    local wanted = spots[kind]
    spots[kind] = nil
    if type(wanted) == "table" and type(wanted.position) == "table" and finite(wanted.position[1])
        and finite(wanted.position[2]) then
        config.position = { wanted.position[1], wanted.position[2] }
        config.width, config.height = wanted.width, wanted.height
        config.spotBorrowed, GF.borrowedSpot = nil, nil
    elseif type(position) == "table" then
        config.position = { position[1], position[2] }
        config.spotBorrowed, GF.borrowedSpot = true, config.position
    else
        config.spotBorrowed, GF.borrowedSpot = nil, nil
    end
    if next(spots) == nil then config.spots = nil end
    config.spotKind = kind
    GF.spotSwitches = (GF.spotSwitches or 0) + 1
    GF.ReapplyPosition()
    if ui.RefreshEditLayout then ui.RefreshEditLayout() end
    return true
end

function GF.CheckSpot()
    local entry = editEntry()
    local config = entry and entry.config
    if config and config.spotKind ~= GF.SpotKind() then return GF.SwitchSpot() end
    return false
end

function GF.ForgetSpots(config)
    if type(config) ~= "table" then return end
    config.spots, config.spotKind, config.spotBorrowed = nil, nil, nil
    GF.borrowedSpot = nil
end

function GF.DescribeSpots()
    local entry = editEntry()
    local config = entry and entry.config or {}
    local function spot(position)
        if type(position) ~= "table" then return "none" end
        return ("%s %s"):format(tostring(position[1]), tostring(position[2]))
    end
    local spots = type(config.spots) == "table" and config.spots or {}
    local lines = {}
    for _, kind in ipairs({ "party", "raid" }) do
        local text
        if config.spotKind == kind then
            text = spot(config.position) .. (GF.SpotBorrowed(config) and " (borrowed)" or "") .. " in use"
        else
            text = spot(type(spots[kind]) == "table" and spots[kind].position)
        end
        lines[#lines + 1] = kind .. "=" .. text
    end
    return ("Spots: group now=%s, saved for=%s, %s, switches=%d"):format(GF.SpotKind(), tostring(config.spotKind),
        table.concat(lines, ", "), GF.spotSwitches or 0)
end

function GF.SyncAnchor(afterLayout)
    if InCombatLockdown() then return end
    local left, bottom, right, top = GF.Bounds()
    local last = GF.lastBounds
    if afterLayout and left and last and abs(left - last[1]) < 0.5 and abs(bottom - last[2]) < 0.5
        and abs(right - last[3]) < 0.5 and abs(top - last[4]) < 0.5 then
        return
    end
    GF.lastBounds = left and { left, bottom, right, top } or nil
    if left and right - left > 20 and top - bottom > 20 then
        GF.ResizeAnchor(right - left, top - bottom)
        if not savedPosition() then
            attaching = true
            anchor:ClearAllPoints()
            anchor:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
            attaching = nil
        end
    end
    drawMock()
end

---------------------------------------------------------------------------------------------------
-- Drag handle: a small label above the shown buttons while the cursor is over them
---------------------------------------------------------------------------------------------------
local handle = CreateFrame("Button", "ForeverStockUIRaidHandle", UIParent)
handle:SetWidth(84)
handle:SetHeight(16)
handle:SetFrameStrata("LOW")
handle:SetClampedToScreen(true)
handle:EnableMouse(true)
handle:Hide()
GF.handle = handle
handle.back = handle:CreateTexture(nil, "BACKGROUND")
handle.back:SetAllPoints(handle)
handle.back:SetTexture(0, 0, 0, 0.55)
handle.icon = handle:CreateTexture(nil, "OVERLAY")
handle.icon:SetTexture("Interface\\CURSOR\\UI-Cursor-Move")
handle.icon:SetWidth(12)
handle.icon:SetHeight(12)
handle.icon:SetPoint("LEFT", handle, "LEFT", 2, 0)
handle.text = handle:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
handle.text:SetPoint("LEFT", handle.icon, "RIGHT", 2, 0)
handle.text:SetText(L("Группа", "Group"))
local dragging

function GF.ClampPosition(x, y, width, height, parentWidth, parentHeight)
    return max(width - parentWidth, min(0, x)), max(height - parentHeight, min(0, y))
end

function GF.HandleEnabled()
    local settings = GF.Settings()
    return GF.state.created and settings.rfHandle ~= false and not InCombatLockdown()
        and not (ForeverStockUIEditMode and ForeverStockUIEditMode:IsShown())
end

function GF.CursorOverGroup(cx, cy)
    local left, bottom, right, top = GF.Bounds()
    if not left then return false end
    return cx >= left and cx <= right and cy >= bottom and cy <= top + 20
end

local function cursor()
    local x, y = GetCursorPosition()
    local scale = UIParent:GetEffectiveScale()
    return x / scale, y / scale
end

local function stopHandleDrag()
    if not dragging then return end
    dragging = nil
    handle:SetScript("OnUpdate", nil)
    if ui.RefreshEditLayout then ui.RefreshEditLayout() end
    GF.SyncAnchor()
end

function GF.DragStep(entry, cx, cy)
    local d = dragging
    if not (d and entry and entry.config) then return end
    local ratio = anchor:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local width, height = anchor:GetWidth() * ratio, anchor:GetHeight() * ratio
    local x, y = GF.ClampPosition(d.x + cx - d.cx, d.y + cy - d.cy, width, height,
        UIParent:GetRight(), UIParent:GetTop())
    entry.config.position = { x, y }
    entry.config.width, entry.config.height = width, height
    anchor:ClearAllPoints()
    anchor:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", x / ratio, y / ratio)
    handle:ClearAllPoints()
    handle:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT", 0, 2)
end

function GF.StartHandleDrag()
    local entry = editEntry()
    if not GF.HandleEnabled() or not (entry and entry.config) then return end
    GF.SyncAnchor()
    local position = entry.config.position
    if type(position) ~= "table" or type(position[1]) ~= "number" or type(position[2]) ~= "number" then
        local right, top = anchor:GetRight(), anchor:GetTop()
        if not (right and top and UIParent:GetRight() and UIParent:GetTop()) then return end
        local ratio = anchor:GetEffectiveScale() / UIParent:GetEffectiveScale()
        position = { right * ratio - UIParent:GetRight(), top * ratio - UIParent:GetTop() }
    end
    local cx, cy = cursor()
    dragging = { x = position[1], y = position[2], cx = cx, cy = cy }
    handle:SetScript("OnUpdate", function()
        if not GF.HandleEnabled() then
            stopHandleDrag()
            return
        end
        GF.DragStep(editEntry(), cursor())
    end)
end

function GF.IsHandleDragging() return dragging ~= nil end

handle:SetScript("OnMouseDown", function(_, button)
    if button == "LeftButton" then GF.StartHandleDrag() end
end)
handle:SetScript("OnMouseUp", stopHandleDrag)
handle:SetScript("OnHide", stopHandleDrag)

local function placeHandle()
    local left, _, _, top = GF.Bounds()
    if not left then return false end
    handle:ClearAllPoints()
    handle:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left, top + 2)
    local strata, level = GF.Level()
    if strata and handle:GetFrameStrata() ~= strata then handle:SetFrameStrata(strata) end
    if level and handle:GetFrameLevel() ~= level + 5 then handle:SetFrameLevel(level + 5) end
    return true
end

function GF.FocusOnGroup(focus)
    if focus == nil or focus == WorldFrame or focus == UIParent then return true end
    if focus == handle or focus == anchor or (GF.root and focus == GF.root) or focus.gfButton then return true end
    local frame, depth = focus, 0
    while frame and frame ~= UIParent and depth < 20 do
        if frame == handle or frame == anchor or (GF.root and frame == GF.root) or frame.gfButton then return true end
        frame = frame.GetParent and frame:GetParent()
        depth = depth + 1
    end
    return false
end

local poll, pollElapsed, lastOver = CreateFrame("Frame"), 0, 0
function GF.UpdateHandle(now)
    if dragging then return end
    if not GF.HandleEnabled() then
        if handle:IsShown() then handle:Hide() end
        return
    end
    local cx, cy = cursor()
    local focus = GetMouseFocus and GetMouseFocus()
    if not GF.FocusOnGroup(focus) then
        if handle:IsShown() then handle:Hide() end
        lastOver = 0
        return
    end
    if GF.CursorOverGroup(cx, cy) or MouseIsOver(handle) then lastOver = now end
    if now - lastOver < 0.6 then
        if placeHandle() and not handle:IsShown() then handle:Show() end
    elseif handle:IsShown() then
        handle:Hide()
    end
end
poll:SetScript("OnUpdate", function(_, elapsed)
    pollElapsed = pollElapsed + elapsed
    if pollElapsed < 0.25 then return end
    pollElapsed = 0
    GF.UpdateHandle(GetTime())
end)
poll:RegisterEvent("PLAYER_REGEN_DISABLED")
poll:SetScript("OnEvent", function()
    stopHandleDrag()
    handle:Hide()
end)

function GF.InitAnchor(again)
    if GF.anchorReady and not again then return end
    GF.anchorReady = true
    if ui.RegisterEditFrame then
        local entry = ui.RegisterEditFrame(anchor, L("Фреймы группы и рейда", "Party and raid frames"), "groupframes")
        if entry then
            entry.onRightClick = function()
                ui.OpenOptions("groupframes", "general")
            end
            entry.resetPosition = function()
                if entry.config then entry.config.width, entry.config.height = nil, nil end
                GF.ForgetSpots(entry.config)
                GF.SyncAnchor()
                if GF.PinRoot then GF.PinRoot() end
            end
            anchor.editEntry = entry
            if entry.config and entry.config.spotBorrowed then GF.borrowedSpot = entry.config.position end
            GF.RestoreAnchor()
            GF.CheckSpot()
        end
    end
end

if ForeverStockUIEditMode then
    ForeverStockUIEditMode:HookScript("OnShow", function()
        GF.SyncAnchor()
        anchor:Show()
        local hasReal = GF.AnyShown() or (ForeverStockUIGroupPreview and ForeverStockUIGroupPreview:IsShown())
        Suite.Shown(mock, not hasReal)
        if ui.RefreshEditLayout then ui.RefreshEditLayout() end
    end)
    ForeverStockUIEditMode:HookScript("OnHide", function()
        anchor:Hide()
    end)
end
