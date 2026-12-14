local _, ui = ...
local art = "Interface\\AddOns\\ForeverUI\\Art\\"
local timeArt = art .. "Map\\Map-calendar"
local headerTexture = art .. "Map\\Map-top"
local headerIcons = art .. "Map\\Map-HeaderIcons"

local function isRetail()
    return ui.Settings and ui.Settings().barLayout == "retail"
end

-- The Retail layout swaps the bronze rim for DragonUI's silver ring with gold compass marks. In its 256 px file the
-- ring is not centred (centre 128.9, 130.4) and its band spans 107.5..115.7 px, so it is drawn at 194 px and nudged
-- back: the band then starts at 81.4 px and covers the map edge (82.5 px) the way Map-Rim does.
local RETAIL_RIM = { size = 194, x = -0.7, y = 1.8 }
-- Gold compass marks of the Retail ring, {x, y, halfWidth, halfHeight} from the minimap centre.
local retailMarks = {
    { 0, 87.8, 16.5, 8 },      -- top double chevron
    { 0, -86.5, 9, 4.5 },      -- bottom
    { -86.4, -0.8, 4.6, 8.8 }, -- left
    { 86.1, -0.5, 4.3, 9.1 },  -- right
}
local coordinates
local lastRimAngle
local function updateRimRotation()
    if GetCVar and GetCVar("rotateMinimap") == "1" and GetPlayerFacing then
        local angle = GetPlayerFacing() or 0
        if lastRimAngle ~= angle then
            lastRimAngle = angle
            local c = math.cos(-angle)
            local s = math.sin(-angle)
            local function rot(x, y)
                local dx, dy = x - 0.5, y - 0.5
                return 0.5 + dx * c - dy * s, 0.5 + dx * s + dy * c
            end
            local ulx, uly = rot(0, 0)
            local llx, lly = rot(0, 1)
            local urx, wry = rot(1, 0)
            local lrx, lry = rot(1, 1)
            MinimapBorder:SetTexCoord(ulx, uly, llx, lly, urx, wry, lrx, lry)
        end
    elseif lastRimAngle ~= nil then
        lastRimAngle = nil
        MinimapBorder:SetTexCoord(0, 1, 0, 1)
    end
end

local rimRotDriver = CreateFrame("Frame", nil, Minimap)
rimRotDriver:SetScript("OnUpdate", updateRimRotation)

local function applyRim()
    local retail = isRetail()
    -- Classic: the WoW Forever ring (uiminimapc60, band middle scaled to the same 85.5 px radius as Map-Rim).
    MinimapBorder:SetTexture(art .. (retail and "Map\\Retail-Border" or "Forever\\Minimap-Ring"))
    lastRimAngle = nil
    MinimapBorder:SetTexCoord(0, 1, 0, 1)
    updateRimRotation()
    MinimapBorder:ClearAllPoints()
    if retail then
        MinimapBorder:SetSize(RETAIL_RIM.size, RETAIL_RIM.size)
        MinimapBorder:SetPoint("CENTER", Minimap, "CENTER", RETAIL_RIM.x, RETAIL_RIM.y)
    else
        MinimapBorder:SetSize(200, 200)
        MinimapBorder:SetPoint("CENTER", Minimap, "CENTER")
    end
    -- The bottom mark of the Retail ring reaches 91 px; keep the coordinates clear of it.
    if coordinates then
        coordinates:ClearAllPoints()
        coordinates:SetPoint("TOP", Minimap, "BOTTOM", 0, retail and -13 or -10)
    end
end
applyRim()
MinimapBorderTop:SetAlpha(0)

local function anchor(region, point, relative, relativePoint, x, y)
    region:ClearAllPoints()
    region:SetPoint(point, relative, relativePoint, x, y)
end

local header = CreateFrame("Frame", nil, MinimapCluster)
header:SetSize(166, 20)
header:SetPoint("TOP", MinimapCluster, "TOP", 0, -4)
local headerArt = header:CreateTexture(nil, "BACKGROUND")
headerArt:SetTexture(headerTexture)
headerArt:SetTexCoord(0, 388 / 512, 0, 44 / 64)
headerArt:SetAllPoints(header)
-- Classic layout: WoW Forever header from uiminimapc60 (Art/Forever/Minimap-Header.tga, 256x64):
-- zone bar 149x23 at 0,0; calendar 152,0 and tracking 178,0 (23x23); date square 204,0 (18x18);
-- mail envelope 0,26 (29x20). Retail keeps the Map-top art.
local foreverHeader = art .. "Forever\\Minimap-Header"
local function cut(texture, x, y, w, h)
    texture:SetTexture(foreverHeader)
    texture:SetTexCoord(x / 256, (x + w) / 256, y / 64, (y + h) / 64)
end
local foreverBar = header:CreateTexture(nil, "BACKGROUND")
cut(foreverBar, 0, 0, 149, 23)
foreverBar:SetPoint("TOPLEFT", header, "TOPLEFT", 20, 1.5)
foreverBar:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", -20, -1.5)
local headerParts = {}
local buffAnchor = CreateFrame("Frame", nil, header)
buffAnchor:SetSize(1, 1)

MinimapCluster:SetSize(200, 240)
Minimap:SetSize(165, 165)
local headerGap = 34
anchor(Minimap, "TOP", header, "BOTTOM", 0, -headerGap)

-- Map-Rim.tga is drawn at 200 px; its opaque band spans 81..89 px from the centre.
local rimRadius = 85.5
local eyeAngle = 215
local eyeX = math.cos(math.rad(eyeAngle)) * rimRadius
local eyeY = math.sin(math.rad(eyeAngle)) * rimRadius
local battlefieldX, battlefieldY = -35, -43
local moonX, moonY = 47, 73.4

local BUTTON_RIM, BUTTON_ICON, BUTTON_DISC, BUTTON_REACH = 32, 19, 24, 14

local queue = MiniMapLFGFrame
local pinningQueue
local function pinQueue()
    if not queue or pinningQueue then return end
    pinningQueue = true
    anchor(queue, "CENTER", Minimap, "CENTER", eyeX, eyeY)
    if queue.RegisterForDrag then queue:RegisterForDrag() end
    if queue.SetMovable then queue:SetMovable(false) end
    if queue.SetScript then
        queue:SetScript("OnDragStart", nil)
        queue:SetScript("OnDragStop", nil)
    end
    pinningQueue = nil
end
if queue and queue.eye and queue.eye.texture then
    queue:SetSize(42, 42)
    -- Sit on the rim at the lower left, clear of the map and the PvP queue icon.
    pinQueue()
    if queue.HookScript then queue:HookScript("OnShow", pinQueue) end
    if hooksecurefunc then hooksecurefunc(queue, "SetPoint", pinQueue) end
    if MiniMapLFGFrameBorder then MiniMapLFGFrameBorder:SetAlpha(0) end
    queue.eye:SetSize(42, 42)
    anchor(queue.eye, "CENTER", queue, "CENTER", 0, 0)
    queue.eye.texture:SetTexture(art .. "Map\\uigroupfinderflipbookeye")
    queue.eye.texture:SetTexCoord(0, 0.125, 0, 0.25)
end
if MiniMapBattlefieldFrame then
    anchor(MiniMapBattlefieldFrame, "CENTER", Minimap, "CENTER", battlefieldX, battlefieldY)
end

MinimapZoneTextButton:SetSize(90, 13)
anchor(MinimapZoneTextButton, "LEFT", header, "LEFT", 24, 0)
MinimapZoneText:ClearAllPoints()
MinimapZoneText:SetAllPoints(MinimapZoneTextButton)
MinimapZoneText:SetJustifyH("LEFT")
MinimapZoneText:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")

if MiniMapTracking then
    MiniMapTracking:SetSize(18, 18)
    MiniMapTrackingButton:ClearAllPoints()
    MiniMapTrackingButton:SetAllPoints(MiniMapTracking)
    MiniMapTrackingIcon:SetAlpha(0)
    if MiniMapTrackingIconOverlay then MiniMapTrackingIconOverlay:SetAlpha(0) end
    MiniMapTrackingButtonShine:SetSize(18, 18)
    anchor(MiniMapTrackingButtonShine, "CENTER", MiniMapTrackingButton, "CENTER", 0, 0)
    MiniMapTrackingBackground:SetAlpha(0)
    MiniMapTrackingButtonBorder:SetAlpha(0)
    local filter = MiniMapTrackingButton:CreateTexture(nil, "ARTWORK")
    filter:SetTexture(headerIcons)
    filter:SetTexCoord(0, 0.5, 0, 1)
    filter:SetSize(15, 15)
    filter:SetPoint("CENTER", MiniMapTrackingButton, "CENTER")
    local forever = MiniMapTrackingButton:CreateTexture(nil, "ARTWORK")
    cut(forever, 178, 0, 23, 23)
    forever:SetSize(21, 21)
    forever:SetPoint("CENTER", MiniMapTrackingButton, "CENTER")
    headerParts.tracking = { classic = forever, retail = filter }
end
if GameTimeFrame then
    GameTimeFrame:SetSize(18, 18)
    GameTimeFrame:SetHitRectInsets(0, 0, 0, 0)
    GameTimeFrame:GetNormalTexture():SetAlpha(0)
    GameTimeFrame:GetPushedTexture():SetAlpha(0)

    local calendar = GameTimeFrame:CreateTexture(nil, "ARTWORK")
    calendar:SetTexture(headerIcons)
    calendar:SetTexCoord(0.5, 1, 0, 1)
    calendar:SetSize(15, 15)
    calendar:SetPoint("CENTER", GameTimeFrame, "CENTER")

    local dateBadge = header:CreateTexture(nil, "BACKGROUND")
    dateBadge:SetTexture(headerTexture)
    dateBadge:SetTexCoord(344 / 512, 387 / 512, 1 / 64, 43 / 64)
    dateBadge:SetSize(16, 16)
    dateBadge:SetPoint("TOP", header, "BOTTOMRIGHT", -9.4, -2)
    local foreverCalendar = GameTimeFrame:CreateTexture(nil, "ARTWORK")
    cut(foreverCalendar, 152, 0, 23, 23)
    foreverCalendar:SetSize(21, 21)
    foreverCalendar:SetPoint("CENTER", GameTimeFrame, "CENTER")
    headerParts.calendar = { classic = foreverCalendar, retail = calendar }
    local foreverBadge = header:CreateTexture(nil, "BACKGROUND")
    cut(foreverBadge, 204, 0, 18, 18)
    foreverBadge:SetSize(16, 16)
    foreverBadge:SetPoint("TOP", header, "BOTTOMRIGHT", -9.4, -2)
    headerParts.badge = { classic = foreverBadge, retail = dateBadge }
    local dateText = GameTimeFrame:GetFontString()
    dateText:SetFont(STANDARD_TEXT_FONT, 9, "OUTLINE")
    anchor(dateText, "CENTER", dateBadge, "CENTER", 0, 0)
end
-- Day/night badge of the Classic layout: WoW Forever bronze ring with a sun or moon disc
-- (uiminimapc60 cut into Art/Forever/Minimap-DayNight.tga, 128x64: ring 0..40, sun 44..79, moon 84..119).
if GameTimeTexture then GameTimeTexture:Hide() end
local dayNightArt = art .. "Forever\\Minimap-DayNight"
local dayNight = CreateFrame("Frame", nil, Minimap)
dayNight:SetSize(BUTTON_RIM, BUTTON_RIM)
dayNight:SetPoint("CENTER", Minimap, "CENTER", moonX, moonY)
dayNight:SetFrameLevel(Minimap:GetFrameLevel() + 6)
dayNight:EnableMouse(true)
dayNight.disc = dayNight:CreateTexture(nil, "ARTWORK")
dayNight.disc:SetTexture(dayNightArt)
dayNight.disc:SetSize(BUTTON_RIM * 0.8, BUTTON_RIM * 0.8)
dayNight.disc:SetPoint("CENTER")
dayNight.ring = dayNight:CreateTexture(nil, "OVERLAY")
dayNight.ring:SetTexture(dayNightArt)
dayNight.ring:SetTexCoord(0, 40 / 128, 0, 40 / 64)
dayNight.ring:SetAllPoints(dayNight)

-- Same day bounds as the stock calendar button (minutes since midnight, server time).
local function isDay()
    local hour, minute = GetGameTime()
    local now = hour * 60 + minute
    local dawn, dusk = GAMETIME_DAWN or 330, GAMETIME_DUSK or 1260
    return now >= dawn and now < dusk
end

local function updateDayNight()
    local retail = ui.Settings and ui.Settings().barLayout == "retail"
    if retail then
        dayNight:Hide()
        return
    end
    local day = isDay()
    if dayNight.day ~= day then
        dayNight.day = day
        local left = day and 44 or 84
        dayNight.disc:SetTexCoord(left / 128, (left + 35) / 128, 2 / 64, 37 / 64)
    end
    dayNight:Show()
end
dayNight:SetScript("OnEnter", function(self)
    local hour, minute = GetGameTime()
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText(("%02d:%02d"):format(hour, minute), 1, 0.82, 0)
    GameTooltip:AddLine(isDay() and (ui.russian and "День" or "Day") or (ui.russian and "Ночь" or "Night"), 1, 1, 1)
    GameTooltip:Show()
end)
dayNight:SetScript("OnLeave", GameTooltip_Hide)
updateDayNight()
if MiniMapMailFrame then
    MiniMapMailFrame:SetScale(0.65)
    anchor(MiniMapMailFrame, "TOPLEFT", header, "BOTTOMLEFT", 10, 0)
    if MiniMapMailIcon then
        MiniMapMailIcon:SetTexture(art .. "Map\\Mail-Envelope")
        MiniMapMailIcon:SetTexCoord(0, 1, 0, 1)
        MiniMapMailIcon:SetSize(30, 30)
        anchor(MiniMapMailIcon, "CENTER", MiniMapMailFrame, "CENTER", 0, 0)
    end
    if MiniMapMailBorder then MiniMapMailBorder:SetAlpha(0) end
end

-- Switches the header pieces between the WoW Forever art (Classic) and the Map-top art (Retail).
local function applyHeader()
    local classic = not (ui.Settings and ui.Settings().barLayout == "retail")
    if classic then headerArt:Hide() else headerArt:Show() end
    if classic then foreverBar:Show() else foreverBar:Hide() end
    for _, part in pairs(headerParts) do
        if classic then
            part.classic:Show()
            part.retail:Hide()
        else
            part.classic:Hide()
            part.retail:Show()
        end
    end
    if MiniMapMailIcon then
        if classic then
            cut(MiniMapMailIcon, 0, 26, 29, 20)
            MiniMapMailIcon:SetSize(30, 21)
        else
            MiniMapMailIcon:SetTexture(art .. "Map\\Mail-Envelope")
            MiniMapMailIcon:SetTexCoord(0, 1, 0, 1)
            MiniMapMailIcon:SetSize(30, 30)
        end
    end
    if dayNight then updateDayNight() end
end
applyHeader()

if MinimapNorthTag then MinimapNorthTag:SetAlpha(0) end
if MinimapCompassTexture then MinimapCompassTexture:SetAlpha(0) end
if MiniMapWorldMapButton then MiniMapWorldMapButton:Hide() end
MinimapZoomIn:Hide()
MinimapZoomOut:Hide()
Minimap:EnableMouseWheel(true)
Minimap:SetScript("OnMouseWheel", function(_, delta)
    if delta > 0 then MinimapZoomIn:Click() end
    if delta < 0 then MinimapZoomOut:Click() end
end)

coordinates = Minimap:CreateFontString(nil, "OVERLAY")
coordinates:SetFont(STANDARD_TEXT_FONT, 9, "OUTLINE")
applyRim()
local clock = header:CreateFontString(nil, "OVERLAY")
clock:SetFont(STANDARD_TEXT_FONT, 9, "OUTLINE")
clock:SetPoint("RIGHT", header, "RIGHT", -23, 0)

local function placeClock()
    if not TimeManagerClockButton or not TimeManagerClockTicker then return end
    clock:Hide()
    TimeManagerClockButton:SetSize(29, 13)
    anchor(TimeManagerClockButton, "RIGHT", header, "RIGHT", -23, 0)
    TimeManagerClockTicker:SetFont(STANDARD_TEXT_FONT, 9, "OUTLINE")
    for _, region in ipairs({ TimeManagerClockButton:GetRegions() }) do
        if region:GetObjectType() == "Texture" and region ~= TimeManagerAlarmFiredTexture then
            region:SetAlpha(0)
        end
    end
end

local refreshZone = true
local elapsed = 0.25
header:SetScript("OnUpdate", function(_, delta)
    elapsed = elapsed + delta
    if elapsed < 0.25 then return end
    elapsed = 0
    if clock:IsShown() then clock:SetFormattedText("%02d:%02d", GetGameTime()) end
    -- Sun by day, moon by night; the Retail layout has no day/night mark on the ring.
    updateDayNight()
    if WorldMapFrame and WorldMapFrame:IsShown() then
        refreshZone = true
        return
    end
    if refreshZone then
        refreshZone = false
        SetMapToCurrentZone()
    end
    local x, y = GetPlayerMapPosition("player")
    if x and y and (x ~= 0 or y ~= 0) then
        coordinates:SetFormattedText("%.1f, %.1f", x * 100, y * 100)
    else
        coordinates:SetText("")
    end
end)

local row = CreateFrame("Frame", nil, Minimap)
row:SetFrameLevel(Minimap:GetFrameLevel())
row:SetBackdrop({
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Buttons\\WHITE8X8",
    edgeSize = 1,
})
row:Hide()

local events = CreateFrame("Frame")
local legacy = { Gatherer_MinimapOptionsButton = true, XPerl_MinimapButton_Frame = true }
-- Named minimap children owned by the client, never gathered as addon buttons.
local stock = {
    Minimap = true, MinimapBackdrop = true, MiniMapTracking = true, MiniMapTrackingButton = true,
    MiniMapMailFrame = true, MiniMapBattlefieldFrame = true, MiniMapLFGFrame = true, MiniMapWorldMapButton = true,
    MinimapZoomIn = true, MinimapZoomOut = true, GameTimeFrame = true, TimeManagerClockButton = true,
    MiniMapVoiceChatFrame = true, MinimapZoneTextButton = true, MiniMapInstanceDifficulty = true,
    MinimapPing = true, MiniMapRecordingButton = true, MinimapToggleButton = true, MiniMapCompassRing = true,
}
-- Map pins and markers of gathering, quest and note addons are children of Minimap too.
local ignored = { "pin", "poi", "note", "node", "blip", "arrow", "ping", "gathermate", "handynotes", "tomtom",
    "routes", "questhelper", "cartographer", "carbonite", "nxmap" }
local firstAngle = 135
local tracked = {}
local skinned = {}
-- Ring buttons (2026-12-07, user's report: icons went missing, square or shifted; make them bigger, no gaps):
-- the bronze ring of the day/night badge (Minimap-DayNight.tga, 0..40 px, opaque band 0.73..0.85 of the radius)
-- is drawn OVER the icon at BUTTON_RIM px, so it hides the square corners of a BUTTON_ICON px icon; buttons are
-- packed by BUTTON_REACH (the visible outer edge of the ring), with no extra gap.
local BUTTON_REACH_OLD = BUTTON_REACH -- constant moved above queue/dayNight
local ICON_CROP = 0.07
local spots = {}  -- [button] = {x, y} offsets from the minimap centre the layout gave it (button units)
local hooked = {}
local dragUpdates = {}
local libraryHooks = {}
local placing
local scheduleLayout

local function isAddonButton(button, name)
    if legacy[name] or name:match("^LibDBIcon10_") then return true end
    if stock[name] or not button:IsObjectType("Button") then return false end
    local lower = name:lower()
    if not lower:find("minimap", 1, true) and not lower:find("button", 1, true) then return false end
    for _, word in ipairs(ignored) do
        if lower:find(word, 1, true) then return false end
    end
    local width, height = button:GetWidth(), button:GetHeight()
    return width >= 14 and width <= 48 and height >= 14 and height <= 48
end

local function savedAngle(name)
    local angle = ui.Settings().mapButtonAngles[name]
    if type(angle) == "number" and angle == angle and math.abs(angle) ~= math.huge then return angle % 360 end
end

local function ringRadius()
    return Minimap:GetWidth() / 2 + (ui.Settings().mapRingOffset or 2)
end

-- Radius of a ring button in minimap units; a skinned button reaches BUTTON_REACH px from its centre.
local function buttonRadius(button)
    local size = skinned[button] and BUTTON_REACH * 2 or math.max(button:GetWidth(), button:GetHeight())
    return size * button:GetEffectiveScale() / Minimap:GetEffectiveScale() / 2
end

-- Stock elements around the rim as {x, y, halfWidth, halfHeight} from the minimap centre.
local function stockBlocks()
    local half = Minimap:GetWidth() / 2
    local top = half + headerGap
    local retail = isRetail()
    local blocks = {
        { 0, top + 10, 83, 10 },             -- header: tracking, zone, clock, calendar
        { 73.6, top - 10, 8, 8 },            -- date badge
        { -65.8, top - 10.7, 10.7, 10.7 },   -- mail at 0.65 scale
        { battlefieldX, battlefieldY, 18, 18 },
        { 0, -half - (retail and 17.5 or 14.5), 24, 5 }, -- coordinates
    }
    if queue then blocks[#blocks + 1] = { eyeX, eyeY, 17.5, 17.5 } end
    if retail then
        -- No day/night badge in Retail, but the gold compass marks must stay visible.
        local k = half / 82.5
        for _, mark in ipairs(retailMarks) do
            blocks[#blocks + 1] = { mark[1] * k, mark[2] * k, mark[3] * k, mark[4] * k }
        end
    else
        blocks[#blocks + 1] = { moonX, moonY, 12, 12 }
    end
    return blocks
end

-- Smallest gap between a button at this angle and everything around it; negative means overlap.
local function clearance(angle, radius, size, blocks, placed)
    local x, y = math.cos(math.rad(angle)) * radius, math.sin(math.rad(angle)) * radius
    local worst = math.huge
    for _, block in ipairs(blocks) do
        local dx = math.max(math.abs(x - block[1]) - block[3], 0)
        local dy = math.max(math.abs(y - block[2]) - block[4], 0)
        worst = math.min(worst, math.sqrt(dx * dx + dy * dy) - size)
    end
    for _, other in ipairs(placed) do
        local dx, dy = x - other[1], y - other[2]
        worst = math.min(worst, math.sqrt(dx * dx + dy * dy) - size - other[3])
    end
    return worst
end

-- Nearest free angle from start (counter-clockwise only unless both), or the roomiest one on a full ring.
local function findAngle(start, radius, size, blocks, placed, both)
    local best, bestGap = start, -math.huge
    for step = 0, 719 do
        for sign = 1, both and -1 or 1, -2 do
            local angle = (start + sign * step / 2) % 360
            local gap = clearance(angle, radius, size, blocks, placed)
            if gap >= 0 then return angle end
            if gap > bestGap then best, bestGap = angle, gap end
        end
    end
    return best
end

local function occupy(placed, button, angle, radius)
    local radians = math.rad(angle)
    placed[#placed + 1] = { math.cos(radians) * radius, math.sin(radians) * radius, buttonRadius(button) }
end

local function placeOnRing(button, angle)
    local radius = ringRadius() * Minimap:GetEffectiveScale() / button:GetEffectiveScale()
    local radians = math.rad(angle)
    local x, y = math.cos(radians) * radius, math.sin(radians) * radius
    placing = true
    anchor(button, "CENTER", Minimap, "CENTER", x, y)
    placing = nil
    spots[button] = { x, y }
end

local function updateRingDrag(button, elapsed)
    local native = dragUpdates[button]
    if native then native(button, elapsed) end
    local settings = ui.Settings()
    if not settings.mapButtonsCircle or InCombatLockdown() then return end
    local x, y = GetCursorPosition()
    local mx, my = Minimap:GetCenter()
    if not mx or not my then return end
    local scale = Minimap:GetEffectiveScale()
    local angle = math.deg(math.atan2(y / scale - my, x / scale - mx)) % 360
    settings.mapButtonAngles[button:GetName()] = angle
    placeOnRing(button, angle)
end

-- A dropped button slides to the nearest spot that covers no stock element and no other button; the others stay.
local function settleDropped(button)
    local settings = ui.Settings()
    local angle = savedAngle(button:GetName())
    if not settings.mapButtonsCircle or not angle or InCombatLockdown() then return end
    local radius, placed = ringRadius(), {}
    for other in pairs(tracked) do
        local otherAngle = other ~= button and other:IsShown() and spots[other]
            and math.deg(math.atan2(spots[other][2], spots[other][1])) % 360
        if otherAngle then occupy(placed, other, otherAngle, radius) end
    end
    settings.mapButtonAngles[button:GetName()] =
        findAngle(angle, radius, buttonRadius(button), stockBlocks(), placed, true)
end

local function stopRingDrag(button)
    local dragging = dragUpdates[button] ~= nil
    if dragging and button:GetScript("OnUpdate") == updateRingDrag then
        button:SetScript("OnUpdate", dragUpdates[button] or nil)
    end
    dragUpdates[button] = nil
    if dragging then settleDropped(button) end
    scheduleLayout()
end

local function startRingDrag(button)
    if not ui.Settings().mapButtonsCircle or InCombatLockdown() or (button.db and button.db.lock) then return end
    dragUpdates[button] = button:GetScript("OnUpdate") or false
    button:SetScript("OnUpdate", updateRingDrag)
    updateRingDrag(button, 0)
end

-- LibDBIcon:Refresh and other addons move buttons back with SetPoint; put them back on the next frame.
local function onMoved(button)
    if not placing and dragUpdates[button] == nil then scheduleLayout() end
end

-- SetScript (LibDBIcon Lock, Unlock and Refresh) drops earlier hooks, so they are checked on every layout.
local function hookScript(button, script, handler)
    local marks = hooked[button]
    local current = button:GetScript(script)
    if current and marks[script] == current then return end
    button:HookScript(script, handler)
    marks[script] = button:GetScript(script)
end

local function findIcon(button)
    if button.icon then return button.icon end
    if button == XPerl_MinimapButton_Frame then return XPerl_MinitmapButton_Icon end
    -- A plain button in the stock style: tracking border plus an icon on the ARTWORK layer.
    local border, icon
    for _, region in ipairs({ button:GetRegions() }) do
        if region:IsObjectType("Texture") then
            local texture = region:GetTexture()
            local path = type(texture) == "string" and texture:lower() or ""
            if path:find("minimap-trackingborder", 1, true) then
                border = true
            elseif not icon and region:GetDrawLayer() == "ARTWORK" and region ~= button:GetHighlightTexture()
                and not path:find("ui-minimap-background", 1, true) then
                icon = region
            end
        end
    end
    return border and icon
end

-- Icon coordinates: the data object's own (LibDBIcon iconCoords) or the whole file, minus the icon's edge.
local function iconCoords(button)
    local base = button.dataObject and type(button.dataObject.iconCoords) == "table" and button.dataObject.iconCoords
    local l, r, t, b = 0, 1, 0, 1
    if base and base[4] then l, r, t, b = base[1], base[2], base[3], base[4] end
    local dx, dy = (r - l) * ICON_CROP, (b - t) * ICON_CROP
    return l + dx, r - dx, t + dy, b - dy
end

-- Size, centre and coordinates of a skinned icon. Re-applied on every layout; the coordinates also right after
-- anyone sets them (LibDBIcon and Gatherer switch them on mouse down/up and drag, which showed the square edge).
local pinningIcon
local function fitIcon(button)
    local icon = skinned[button]
    if not icon or icon == true then return end
    icon:SetSize(BUTTON_ICON, BUTTON_ICON)
    anchor(icon, "CENTER", button, "CENTER", 0, 0)
    pinningIcon = true
    icon:SetTexCoord(iconCoords(button))
    pinningIcon = nil
end

local function skinAddonButton(button)
    local icon = findIcon(button)
    if not icon then return end
    for _, region in ipairs({button:GetRegions()}) do
        local texture = region.GetTexture and region:GetTexture()
        if type(texture) == "string" then
            local path = texture:lower()
            if path:find("minimap-trackingborder", 1, true) or path:find("ui-minimap-background", 1, true) then
                region:SetAlpha(0)
            end
        end
    end
    -- Dark round disc under the icon, bronze ring over it.
    local disc = button:CreateTexture(nil, "BACKGROUND", nil, -8)
    disc:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    disc:SetSize(BUTTON_DISC, BUTTON_DISC)
    disc:SetPoint("CENTER", button, "CENTER")
    local rim = button:CreateTexture(nil, "OVERLAY", nil, 7)
    rim:SetTexture(art .. "Forever\\Minimap-DayNight")
    rim:SetTexCoord(0, 40 / 128, 0, 40 / 64)
    rim:SetSize(BUTTON_RIM, BUTTON_RIM)
    rim:SetPoint("CENTER", button, "CENTER")
    button.foreverRim, button.foreverDisc = rim, disc
    skinned[button] = icon
    if icon.SetTexCoord then
        hooksecurefunc(icon, "SetTexCoord", function()
            if not pinningIcon then fitIcon(button) end
        end)
    end
    fitIcon(button)
end

local function collect(container, visible)
    if not container then return end
    for _, button in ipairs({ container:GetChildren() }) do
        local name = button:GetName()
        if name and (tracked[button] or isAddonButton(button, name)) then
            if not tracked[button] then
                tracked[button] = button:GetScale()
                hooked[button] = {}
                hooksecurefunc(button, "SetPoint", onMoved)
                if not name:match("^LibDBIcon10_") then button:RegisterForDrag("LeftButton") end
            end
            -- A button seen before its icon was set is skinned on a later layout (it stayed square before).
            if not skinned[button] then skinAddonButton(button) end
            hookScript(button, "OnShow", scheduleLayout)
            hookScript(button, "OnHide", stopRingDrag)
            hookScript(button, "OnDragStart", startRingDrag)
            hookScript(button, "OnDragStop", stopRingDrag)
            if button:IsShown() then visible[#visible + 1] = button end
        end
    end
end

-- Later LibDBIcon versions replace these methods, so the hooks are renewed when the function changes.
local function hookLibrary()
    local library = LibStub and LibStub("LibDBIcon-1.0", true)
    if not library then return end
    for _, method in ipairs({ "Register", "Refresh", "Show", "EnableLibrary" }) do
        if type(library[method]) == "function" and libraryHooks[method] ~= library[method] then
            hooksecurefunc(library, method, scheduleLayout)
            libraryHooks[method] = library[method]
        end
    end
end

local placeButtons
local function layout()
    local settings = ui.Settings()
    if type(settings.mapButtonAngles) ~= "table" then settings.mapButtonAngles = {} end
    -- Addon buttons are plain frames: in combat they are still put back (LibDBIcon moving one there left it off
    -- the ring until combat ended); the map, header and buffs wait.
    if InCombatLockdown() then
        if settings.mapButtonsEnabled ~= false then placeButtons(settings) end
        return
    end
    local mapScale = (settings.mapScale or 100) / 100
    local panelScale = (settings.mapButtonsScale or 100) / 100
    MinimapCluster:SetScale(mapScale)
    if MiniMapTracking then
        -- The client can restore an old position on the minimap ring when entering the world.
        anchor(MiniMapTracking, "CENTER", header, "LEFT", 9.4, 0)
        MiniMapTrackingButton:RegisterForDrag()
    end
    pinQueue()
    if GameTimeFrame then
        GameTimeFrame:SetScale(header:GetEffectiveScale() / GameTimeFrame:GetParent():GetEffectiveScale())
        anchor(GameTimeFrame, "CENTER", header, "RIGHT", -9.4, 0)
        GameTimeFrame:RegisterForDrag()
    end
    if ConsolidatedBuffs and TemporaryEnchantFrame and BuffFrame then
        local gap = (settings.mapBuffGap or 10) / mapScale
        local y = (settings.mapBuffY or 0) / mapScale
        anchor(buffAnchor, "TOPRIGHT", header, "TOPLEFT", -18 - gap, y)
        anchor(ConsolidatedBuffs, "TOPRIGHT", buffAnchor, "TOPRIGHT", 0, 0)
        anchor(TemporaryEnchantFrame, "TOPRIGHT", ConsolidatedBuffs, "TOPRIGHT", 0, 0)
        anchor(BuffFrame, "TOPRIGHT", ConsolidatedBuffs, "TOPRIGHT", 0, 0)
    end
    -- Keep the panel attached to the minimap without inheriting its size setting.
    row:SetScale(panelScale / mapScale)
    row:ClearAllPoints()
    row:SetPoint("RIGHT", Minimap, "LEFT", (settings.mapButtonsX or -14) / panelScale,
        (settings.mapButtonsY or -34) / panelScale)
    local background = settings.mapButtonsBackground ~= false
    local fill = type(settings.mapButtonsBgColor) == "table" and settings.mapButtonsBgColor or { 0.08, 0.065, 0.05, 0.88 }
    local edge = type(settings.mapButtonsBorderColor) == "table" and settings.mapButtonsBorderColor
        or { 0.48, 0.34, 0.17, 0.95 }
    row:SetBackdropColor(fill[1], fill[2], fill[3], background and (fill[4] or 0.88) or 0)
    row:SetBackdropBorderColor(edge[1], edge[2], edge[3], background and (edge[4] or 0.95) or 0)
    if settings.mapButtonsEnabled == false then
        row:Hide()
        return
    end
    placeButtons(settings)
end

placeButtons = function(settings)
    local combat = InCombatLockdown()
    local spacing = settings.mapButtonsSpacing or 2
    hookLibrary()

    local found = {}
    collect(Minimap, found)
    collect(MinimapBackdrop, found)
    collect(MinimapCluster, found)
    local buttons = {}
    for _, button in ipairs(found) do
        -- A secure button of some addon cannot be moved in combat.
        if not (combat and button.IsProtected and button:IsProtected()) then buttons[#buttons + 1] = button end
    end
    table.sort(buttons, function(a, b) return a:GetName() < b:GetName() end)

    local ring = settings.mapButtonsCircle
    -- On the ring buttons follow the minimap scale; in the bar they follow the bar scale.
    local effectiveScale = ring and Minimap:GetEffectiveScale() or row:GetEffectiveScale()
    local level = Minimap:GetFrameLevel() + 8
    for _, button in ipairs(buttons) do
        button:SetScale(tracked[button] * effectiveScale / button:GetParent():GetEffectiveScale())
        button:ClearAllPoints()
        -- Above the map ring and the day/night badge (Minimap + 6), whatever strata the addon gave it.
        button:SetFrameStrata("MEDIUM")
        if (button:GetFrameLevel() or 0) < level then button:SetFrameLevel(level) end
        fitIcon(button)
    end
    spots = {}

    if ring then
        -- Every button with a saved angle stands where it was dropped (moved one by one, user's wish
        -- 2026-12-07); only an overlap or a stock element moves it to the nearest free spot. Buttons without a
        -- saved angle fill in after the last one, right next to each other.
        local radius, blocks, placed, free = ringRadius(), stockBlocks(), {}, {}
        local previous
        for _, button in ipairs(buttons) do
            local angle = savedAngle(button:GetName())
            if angle then
                angle = findAngle(angle, radius, buttonRadius(button), blocks, placed, true)
                placeOnRing(button, angle)
                occupy(placed, button, angle, radius)
            else
                free[#free + 1] = button
            end
        end
        for _, button in ipairs(free) do
            local angle = findAngle(previous or firstAngle, radius, buttonRadius(button), blocks, placed)
            placeOnRing(button, angle)
            occupy(placed, button, angle, radius)
            previous = angle
        end
        row:Hide()
        return
    end

    local length, breadth = 3, 0
    local vertical = settings.mapButtonsVertical
    placing = true
    for _, button in ipairs(buttons) do
        local scale = tracked[button]
        if vertical then
            button:SetPoint("TOP", row, "TOP", 0, -length / scale)
            length = length + button:GetHeight() * scale + spacing
            breadth = math.max(breadth, button:GetWidth() * scale)
        else
            button:SetPoint("LEFT", row, "LEFT", length / scale, 0)
            length = length + button:GetWidth() * scale + spacing
            breadth = math.max(breadth, button:GetHeight() * scale)
        end
    end
    placing = nil
    if #buttons > 0 then
        if vertical then row:SetSize(breadth + 4, length + 1) else row:SetSize(length + 1, breadth + 4) end
        row:Show()
    else
        row:Hide()
    end
end

-- Buttons created later by timers or load-on-demand addons show up as new minimap children.
local watcher = CreateFrame("Frame")
local watchElapsed, childCount = 0, -1
watcher:SetScript("OnUpdate", function(_, delta)
    watchElapsed = watchElapsed + delta
    if watchElapsed < 1 then return end
    watchElapsed = 0
    local count = Minimap:GetNumChildren() + MinimapCluster:GetNumChildren()
        + (MinimapBackdrop and MinimapBackdrop:GetNumChildren() or 0)
    if count ~= childCount then
        childCount = count
        scheduleLayout()
        return
    end
    -- A ring button that lost its place without SetPoint (ClearAllPoints, a parent change) drew nowhere: the
    -- icon "went missing". Any button off its spot is put back.
    for button, spot in pairs(spots) do
        if button:IsShown() then
            local point, relative, _, x, y = button:GetPoint(1)
            if point ~= "CENTER" or relative ~= Minimap or math.abs((x or 0) - spot[1]) > 0.5
                or math.abs((y or 0) - spot[2]) > 0.5 then
                scheduleLayout()
                return
            end
        end
    end
end)

scheduleLayout = function()
    events:SetScript("OnUpdate", function(self)
        self:SetScript("OnUpdate", nil)
        layout()
        if ui.RefreshEditLayout then ui.RefreshEditLayout() end
    end)
end

events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("VARIABLES_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("ZONE_CHANGED_NEW_AREA")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("DISPLAY_SIZE_CHANGED")
if MinimapRingButtons_Reset then hooksecurefunc("MinimapRingButtons_Reset", scheduleLayout) end
events:SetScript("OnEvent", function(_, event, name)
    if event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
        refreshZone = true
    end
    if event == "PLAYER_LOGIN" or name == "Blizzard_TimeManager" then placeClock() end
    if event == "PLAYER_LOGIN" and ui.RegisterEditFrame then
        ui.RegisterEditFrame(MinimapCluster, nil, "minimap", ui.OptionBinding("minimap", "mapScale"))
    end
    if event == "PLAYER_LOGIN" then
        -- The file runs before SavedVariables load, so the Retail ring and header are only known from here on.
        applyRim()
        applyHeader()
        -- WoW Forever arrows for the quest/guide and corpse pointers. Each setter is used only if the client has
        -- it; the player's own arrow is a model in 3.3.5 and stays as it is.
        local arrows = {
            SetPOIArrowTexture = "Forever\\Minimap-GuideArrow",
            SetStaticPOIArrowTexture = "Forever\\Minimap-GuideArrow",
            SetCorpsePOIArrowTexture = "Forever\\Minimap-CorpseArrow",
        }
        for method, file in pairs(arrows) do
            if type(Minimap[method]) == "function" then pcall(Minimap[method], Minimap, art .. file) end
        end
    end
    scheduleLayout()
end)

ui.Minimap = { Layout = function() scheduleLayout() end, ApplyLayout = function()
    applyRim()
    applyHeader()
    -- Ring buttons move off the compass marks of the Retail ring (and back onto them in Classic).
    scheduleLayout()
end }

-- /fuimap: every gathered addon button (what to look at when one goes missing, square or off its place).
SLASH_FUIMAP1 = "/fuimap"
SlashCmdList = SlashCmdList or {}
SlashCmdList["FUIMAP"] = function()
    local function say(text) DEFAULT_CHAT_FRAME:AddMessage("|cffffd100ForeverUI map:|r " .. text) end
    local names = {}
    for button in pairs(tracked) do names[#names + 1] = button end
    table.sort(names, function(a, b) return a:GetName() < b:GetName() end)
    say(("buttons=%d, ring=%s, combat=%s"):format(#names, tostring(ui.Settings().mapButtonsCircle and true or false),
        tostring(InCombatLockdown() and true or false)))
    for _, button in ipairs(names) do
        local point, relative, _, x, y = button:GetPoint(1)
        local icon = skinned[button]
        local iconText = "not skinned"
        if icon and icon ~= true then
            local w, h = icon:GetWidth(), icon:GetHeight()
            iconText = ("icon %.0fx%.0f %s alpha=%.2f"):format(w or 0, h or 0, tostring((icon:GetTexture())),
                icon:GetAlpha() or 0)
        end
        say(("%s shown=%s alpha=%.2f %s/%d point=%s %s %.1f,%.1f angle=%s, %s"):format(button:GetName(),
            tostring(button:IsShown() and true or false), button:GetAlpha() or 0, tostring((button:GetFrameStrata())),
            button:GetFrameLevel() or 0, tostring(point), relative and relative.GetName and tostring((relative:GetName()))
            or "-", x or 0, y or 0, tostring((savedAngle(button:GetName()))), iconText))
    end
end
