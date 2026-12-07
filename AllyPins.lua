local _, ui = ...
-- Group and raid members on the minimap and the world map: a class-coloured pin with the name, an arrow on the
-- minimap edge for allies out of its range, and one pin with a tooltip list for allies standing at one spot.
-- WotLK 3.3.5a, Lua 5.1.
--
-- The client draws its own party dots on the minimap and an addon cannot remove only those (SetBlipTexture swaps the
-- whole blip sheet: herbs, ore, quests too), so our pin is drawn exactly over the client dot and covers it.
-- 3.3.5a gives no facing of other players, so the arrow only points from the minimap edge towards an ally.
-- The minimap needs the zone size in yards: taken from Astrolabe (Gatherer) when loaded, otherwise learned from the
-- player's own run speed and kept per map file in ForeverStockUIDB.allyMapWidths.
local L = ui.L
local P = {}
ui.AllyPins = P

local sin, cos, atan2, sqrt, floor = math.sin, math.cos, math.atan2, math.sqrt, math.floor
local art = "Interface\\AddOns\\ForeverUI\\Art\\Map\\"
local DOT, ARROW = art .. "AllyDot", art .. "AllyArrow"

-- Minimap diameter in yards per zoom level (the values every 3.3.5a map library uses).
P.MINIMAP_YARDS = {
    indoor = { [0] = 300, 240, 180, 120, 80, 50 },
    outdoor = { [0] = 466 + 2 / 3, 400, 333 + 1 / 3, 266 + 2 / 3, 200, 133 + 1 / 3 },
}
P.MINIMAP_PIN, P.WORLD_PIN = 12, 16      -- pin size, px
P.MINIMAP_CLUSTER, P.WORLD_CLUSTER = 9, 12 -- allies closer than this many px share one pin
P.CLUSTER_YARDS = 40                     -- ... and allies closer than this many yards (user request 2026-12-07)
P.MAP_ASPECT = 2 / 3                     -- zone maps are 1002x668: height = width * 2/3
-- Names on the minimap only while at most this many allies are drawn on it (dots inside and arrows on the edge);
-- more allies -> no name at all, only the pins (the names covered each other and the dots in a raid).
P.MINIMAP_NAMES_MAX = 8
P.HOVER_PAD = 5                          -- px of mouse zone around a pin icon (the label is in the zone too)

local function option(key)
    local value = ui.GetOption and ui.GetOption("minimap", key)
    if value == nil then return true end
    return value
end

local function shown(region, show)
    if show then region:Show() else region:Hide() end
end

---------------------------------------------------------------------------------------------------------
-- Pure math (tested in tests/AllyPins.lua)

-- Rotate a square texture by `angle` (radians, counter-clockwise) with the 8-value SetTexCoord;
-- the art keeps its shape inside the inscribed circle, so the corners sampled outside stay transparent.
function P.RotationCoords(angle)
    local c, s = cos(angle), sin(angle)
    local function uv(px, py) return 0.5 + px * c + py * s, 0.5 + px * s - py * c end
    local ulx, uly = uv(-0.5, 0.5)
    local llx, lly = uv(-0.5, -0.5)
    local urx, ury = uv(0.5, 0.5)
    local lrx, lry = uv(0.5, -0.5)
    return ulx, uly, llx, lly, urx, ury, lrx, lry
end

-- Angle that turns the up-pointing arrow art towards the screen offset (x right, y up).
function P.ArrowAngle(x, y) return atan2(-x, y) end

-- Map offset (fractions of the zone map, y down) -> minimap offset in px (x right, y up).
-- facing: player facing in radians when the minimap rotates, nil otherwise.
function P.MinimapOffset(dx, dy, width, height, diameter, sizePx, facing)
    local x, y = dx * width, dy * height
    if facing then
        local c, s = cos(facing), sin(facing)
        x, y = x * c - y * s, x * s + y * c
    end
    local scale = sizePx / diameter
    return x * scale, -y * scale
end

-- World map point (fractions, y down) -> offset from the canvas TOPLEFT in the units of a pin with effective scale
-- pinScale. The zoom of the Nozdor world map changes the map's effective scale and the scale of frames on it by
-- different factors (Gatherer had the same drift: GatherMapNotes.lua MapOverlayFrame_OnUpdate), so the map size is
-- taken in screen pixels and divided by the pin's own scale.
function P.WorldOffset(mx, my, width, height, mapScale, pinScale)
    return mx * width * mapScale / pinScale, -my * height * mapScale / pinScale
end

-- Clamp an offset to a circle; returns x, y, onEdge.
function P.ClampToEdge(x, y, radius)
    local dist = sqrt(x * x + y * y)
    if dist <= radius then return x, y, false end
    local k = radius / dist
    return x * k, y * k, true
end

-- Greedy clustering of {x, y, edge, name} points; points on the edge only join other edge points.
function P.Cluster(points, radius)
    table.sort(points, function(a, b) return (a.name or "") < (b.name or "") end)
    local clusters, r2 = {}, radius * radius
    for _, p in ipairs(points) do
        local hit
        for _, c in ipairs(clusters) do
            local dx, dy = p.x - c.x, p.y - c.y
            if c.edge == p.edge and dx * dx + dy * dy <= r2 then hit = c; break end
        end
        if hit then
            hit.members[#hit.members + 1] = p
        else
            clusters[#clusters + 1] = { x = p.x, y = p.y, edge = p.edge, members = { p } }
        end
    end
    return clusters
end

-- Zone width from a run: yards run / map distance (map height counted as width * 2/3).
function P.WidthSample(dx, dy, yards)
    local dist = sqrt(dx * dx + (dy * P.MAP_ASPECT) ^ 2)
    if dist <= 0 then return end
    return yards / dist
end

local function median(list)
    local copy = {}
    for i, v in ipairs(list) do copy[i] = v end
    table.sort(copy)
    return copy[floor((#copy + 1) / 2)]
end
P.Median = median

---------------------------------------------------------------------------------------------------------
-- Zone size

local function astrolabe()
    local stub = rawget(_G, "DongleStub")
    if not stub then return end
    local ok, lib = pcall(stub, "Astrolabe-0.4")
    if ok and type(lib) == "table" and lib.WorldMapSize then return lib end
end

local function astrolabeSize(C, Z)
    local lib = astrolabe()
    if not lib or not C then return end
    if C < 0 and lib.ResolveMap then
        local ok, rc, rz = pcall(lib.ResolveMap, C, Z)
        if ok and rc then C, Z = rc, rz end
    end
    local zone = lib.WorldMapSize[C]
    if zone and Z and Z ~= 0 then zone = zone[Z] end
    if zone and tonumber(zone.width) and zone.width > 0 and tonumber(zone.height) and zone.height > 0 then
        return zone.width, zone.height
    end
end

local function learnedDB()
    local db = ui.Settings()
    if type(db.allyMapWidths) ~= "table" then db.allyMapWidths = {} end
    return db.allyMapWidths
end

local function mapFile()
    local file = GetMapInfo and GetMapInfo()
    return file
end

-- Returns width, height (yards) and where they came from, or nil.
function P.ZoneSize()
    local w, h = astrolabeSize(GetCurrentMapContinent(), GetCurrentMapZone())
    if w then return w, h, "astrolabe" end
    local file = mapFile()
    local entry = file and learnedDB()[file]
    if entry and entry.w and (entry.n or 0) >= 3 then return entry.w, entry.w * P.MAP_ASPECT, "learned" end
end

-- Learning: every 0.5 s of steady running the map distance is compared with speed * time.
local learn = { samples = {}, t = 0 }
local function learnStep(elapsed)
    learn.t = learn.t + elapsed
    if learn.t < 0.5 then return end
    local dt = learn.t
    learn.t = 0
    local x, y = GetPlayerMapPosition("player")
    local file = mapFile()
    local speed = GetUnitSpeed and GetUnitSpeed("player") or 0
    local steady = speed > 0 and speed == learn.speed and file == learn.file and x and (x ~= 0 or y ~= 0)
        and not (IsFlying and IsFlying()) and not (IsFalling and IsFalling()) and not UnitOnTaxi("player")
    if steady and learn.x then
        local width = P.WidthSample(x - learn.x, y - learn.y, speed * dt)
        -- Bumping into a wall gives a short map distance and a huge width: the median drops such samples.
        if width and width > 50 and width < 40000 then
            local samples = learn.samples
            samples[#samples + 1] = width
            if #samples > 15 then table.remove(samples, 1) end
            if #samples >= 3 and not astrolabeSize(GetCurrentMapContinent(), GetCurrentMapZone()) then
                learnedDB()[file] = { w = median(samples), n = #samples }
            end
        end
    end
    if file ~= learn.file then learn.samples = {} end
    learn.x, learn.y, learn.file, learn.speed = x, y, file, speed
end

---------------------------------------------------------------------------------------------------------
-- Group members

local function members()
    local list = {}
    local raid = GetNumRaidMembers and GetNumRaidMembers() or 0
    if raid > 0 then
        for i = 1, raid do
            local unit = "raid" .. i
            if UnitExists(unit) and not UnitIsUnit(unit, "player") then
                local _, _, group = GetRaidRosterInfo(i)
                list[#list + 1] = { unit = unit, group = group }
            end
        end
    else
        for i = 1, (GetNumPartyMembers and GetNumPartyMembers() or 0) do
            local unit = "party" .. i
            if UnitExists(unit) then list[#list + 1] = { unit = unit } end
        end
    end
    return list
end
P.Members = members

local function colour(unit)
    if UnitIsDeadOrGhost(unit) then return 0.55, 0.55, 0.55 end
    local _, class = UnitClass(unit)
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c then return c.r, c.g, c.b end
    return 0.4, 0.75, 1
end

-- Fills m.x, m.y (map fractions) and name; drops allies the current map has no position for.
local function positioned()
    local out = {}
    for _, m in ipairs(members()) do
        local x, y = GetPlayerMapPosition(m.unit)
        if x and y and (x ~= 0 or y ~= 0) and UnitIsConnected(m.unit) then
            m.mx, m.my = x, y
            m.name = UnitName(m.unit) or "?"
            m.r, m.g, m.b = colour(m.unit)
            out[#out + 1] = m
        end
    end
    return out
end

---------------------------------------------------------------------------------------------------------
-- Pins

local hovered
P.stats = { worldEnter = 0, minimapEnter = 0 }

-- Over the big world map UIParent (and GameTooltip with it) is hidden, so the list of a world map pin goes into our
-- own tooltip on WorldMapFrame, the way Gatherer does it (Gatherer_WorldMapTooltip).
local mapTip
local function worldTooltip()
    if mapTip then return mapTip end
    if not WorldMapFrame then return GameTooltip end
    mapTip = CreateFrame("GameTooltip", "ForeverStockUIAllyMapTooltip", WorldMapFrame, "GameTooltipTemplate")
    mapTip:SetFrameStrata("TOOLTIP")
    if mapTip.SetBackdropBorderColor and TOOLTIP_DEFAULT_COLOR and TOOLTIP_DEFAULT_BACKGROUND_COLOR then
        local e, b = TOOLTIP_DEFAULT_COLOR, TOOLTIP_DEFAULT_BACKGROUND_COLOR
        mapTip:SetBackdropBorderColor(e.r, e.g, e.b)
        mapTip:SetBackdropColor(b.r, b.g, b.b)
    end
    return mapTip
end
P.WorldTooltip = worldTooltip

local function tipOf(pin) return pin.onWorld and worldTooltip() or GameTooltip end

local function hideTip(pin)
    if hovered == pin then hovered = nil end
    tipOf(pin):Hide()
end

local function showTooltip(pin)
    local cluster = pin.cluster
    if not cluster then return end
    local tip = tipOf(pin)
    tip:SetOwner(pin, "ANCHOR_RIGHT")
    if #cluster.members > 1 then
        tip:AddLine(L("Союзники здесь: ", "Allies here: ") .. #cluster.members, 1, 0.82, 0)
    end
    for _, m in ipairs(cluster.members) do
        local text = m.name
        if m.group then text = text .. L(" (гр. ", " (gr. ") .. m.group .. ")" end
        if m.yards then text = text .. ("  %d %s"):format(floor(m.yards + 0.5), L("ярд.", "yd")) end
        if UnitIsDeadOrGhost(m.unit) then text = text .. L(" — мёртв", " — dead") end
        tip:AddLine(text, m.r, m.g, m.b)
    end
    tip:Show()
end

-- Mouse zone of a pin: the icon plus HOVER_PAD px on every side plus its label (name or count), so the list opens
-- without aiming at the 12-16 px icon. Changed only when the label or its side changes.
local function fitHover(pin, labelLeft)
    local text = pin.label:GetText() or ""
    if pin.hitText == text and pin.hitLeft == labelLeft then return end
    pin.hitText, pin.hitLeft = text, labelLeft
    local pad = P.HOVER_PAD
    local reach = text ~= "" and pin.label:GetStringWidth() + 1 or 0
    local left, right = pad, pad
    if labelLeft then left = math.max(pad, reach) else right = math.max(pad, reach) end
    pin:SetHitRectInsets(-left, -right, -pad, -pad)
end
P.FitHover = fitHover

local function newPin(layer, size)
    local pin = CreateFrame("Button", nil, layer)
    pin:SetSize(size, size)
    pin:EnableMouse(true)
    pin.icon = pin:CreateTexture(nil, "ARTWORK")
    pin.icon:SetAllPoints(pin)
    pin.label = pin:CreateFontString(nil, "OVERLAY")
    pin.label:SetFont(STANDARD_TEXT_FONT, 9, "OUTLINE")
    pin:SetScript("OnEnter", function(self)
        hovered = self
        if self.onWorld then P.stats.worldEnter = P.stats.worldEnter + 1 else P.stats.minimapEnter = P.stats.minimapEnter + 1 end
        -- The client's own list of the world map (hover over the player arrow) is not ours: it goes away.
        if WorldMapTooltip and WorldMapTooltip.Hide then WorldMapTooltip:Hide() end
        showTooltip(self)
    end)
    pin:SetScript("OnLeave", hideTip)
    pin:Hide()
    return pin
end

-- canvas: world map only; cluster.x/y are then screen pixels from the canvas top left and are turned into the pin's
-- own units here (the zoom of the Nozdor map scales the map and the pins differently, see P.WorldOffset).
-- quiet: no label on any pin (too many allies on the minimap); the tooltip still lists the names.
local function drawPins(layer, pins, size, clusters, centreX, canvas, quiet)
    for i, cluster in ipairs(clusters) do
        local pin = pins[i] or newPin(layer, size)
        pins[i] = pin
        pin.cluster = cluster
        pin.onWorld = canvas ~= nil
        local first = cluster.members[1]
        -- Drawn every frame: the anchor is set only when the place changed.
        local x, y, relative = cluster.x, cluster.y, canvas or layer
        if canvas then
            local scale = pin:GetEffectiveScale()
            x, y = x / scale, y / scale
        end
        if pin.placedX ~= x or pin.placedY ~= y or pin.placedOn ~= relative then
            pin.placedX, pin.placedY, pin.placedOn = x, y, relative
            pin:ClearAllPoints()
            pin:SetPoint("CENTER", relative, (canvas or not centreX) and "TOPLEFT" or "CENTER", x, y)
        end
        if cluster.edge then
            pin.icon:SetTexture(ARROW)
            pin.icon:SetTexCoord(P.RotationCoords(P.ArrowAngle(cluster.x, cluster.y)))
        else
            pin.icon:SetTexture(DOT)
            pin.icon:SetTexCoord(0, 1, 0, 1)
        end
        pin.icon:SetVertexColor(first.r, first.g, first.b)
        -- A cluster shows only how many allies stand there: their names are in its list (user request 2026-12-07).
        local count = #cluster.members
        local text
        if quiet then
            text = nil
        elseif count > 1 then
            text = tostring(count)
        elseif option("mapAllyNames") then
            text = first.name
        end
        pin.label:SetText(text or "")
        if count > 1 then
            pin.label:SetTextColor(1, 0.82, 0)
        else
            pin.label:SetTextColor(first.r, first.g, first.b)
        end
        pin.label:ClearAllPoints()
        -- On the minimap the name goes towards the map centre, so edge names stay inside the ring.
        local labelLeft = centreX and cluster.x > 0
        if labelLeft then
            pin.label:SetPoint("RIGHT", pin, "LEFT", -1, 0)
        else
            pin.label:SetPoint("LEFT", pin, "RIGHT", 1, 0)
        end
        fitHover(pin, labelLeft)
        pin:Show()
        if hovered == pin then showTooltip(pin) end
    end
    for i = #clusters + 1, #pins do
        if hovered == pins[i] then hideTip(pins[i]) end
        pins[i].cluster = nil
        pins[i]:Hide()
    end
end

local function hideAll(layer, pins)
    for _, pin in ipairs(pins) do
        if hovered == pin then hideTip(pin) end
        pin:Hide()
    end
    if layer then layer:Hide() end
end

---------------------------------------------------------------------------------------------------------
-- Minimap

local mini = { pins = {} }
local outdoor = true
local probing

-- 3.3.5a has no indoor flag: the zoom saved for the current kind of place equals the minimap zoom.
-- When both saved zooms match, the zoom is nudged and read back (the same trick Astrolabe uses).
local function detectIndoor()
    if probing or not Minimap.GetZoom then return end
    -- Our own SetZoom may fire MINIMAP_UPDATE_ZOOM a frame later: one probe per half second at most.
    local now = GetTime()
    if P.probedAt and now - P.probedAt < 0.5 then return end
    P.probedAt = now
    probing = true
    local zoom = Minimap:GetZoom()
    if GetCVar("minimapZoom") == GetCVar("minimapInsideZoom") then
        Minimap:SetZoom(zoom < 2 and zoom + 1 or zoom - 1)
    end
    outdoor = tonumber(GetCVar("minimapZoom")) == Minimap:GetZoom()
    Minimap:SetZoom(zoom)
    probing = false
end
P.DetectIndoor = detectIndoor
function P.IsOutdoor() return outdoor end

local function minimapState()
    local px, py = GetPlayerMapPosition("player")
    if not px or (px == 0 and py == 0) then return nil, "no player position" end
    local width, height, source = P.ZoneSize()
    if not width then return nil, "zone size unknown" end
    local zoom = Minimap:GetZoom()
    local diameter = (outdoor and P.MINIMAP_YARDS.outdoor or P.MINIMAP_YARDS.indoor)[zoom] or 466 + 2 / 3
    local facing = GetCVar("rotateMinimap") == "1" and GetPlayerFacing and GetPlayerFacing() or nil
    return { px = px, py = py, width = width, height = height, source = source, zoom = zoom,
        diameter = diameter, facing = facing, size = Minimap:GetWidth() }
end
P.MinimapState = minimapState

function P.UpdateMinimap()
    if not option("mapAllyPins") then return hideAll(mini.layer, mini.pins) end
    local state = minimapState()
    local list = state and positioned()
    if not state or #list == 0 then return hideAll(mini.layer, mini.pins) end
    if not mini.layer then
        mini.layer = CreateFrame("Frame", nil, Minimap)
        mini.layer:SetAllPoints(Minimap)
        mini.layer:SetFrameLevel(Minimap:GetFrameLevel() + 2)
    end
    mini.layer:Show()
    local radius = state.size / 2 - P.MINIMAP_PIN / 2 - 1
    for _, m in ipairs(list) do
        local dx, dy = m.mx - state.px, m.my - state.py
        m.yards = sqrt((dx * state.width) ^ 2 + (dy * state.height) ^ 2)
        local x, y = P.MinimapOffset(dx, dy, state.width, state.height, state.diameter, state.size, state.facing)
        m.x, m.y, m.edge = P.ClampToEdge(x, y, radius)
    end
    -- Every ally in the list gets a pin here (a dot inside or an arrow on the edge), so all of them count.
    mini.count = #list
    mini.quiet = #list > P.MINIMAP_NAMES_MAX
    -- Cluster radius: CLUSTER_YARDS in minimap px at this zoom, never less than the px that keeps pins apart.
    local cluster = math.max(P.MINIMAP_CLUSTER, P.CLUSTER_YARDS * state.size / state.diameter)
    drawPins(mini.layer, mini.pins, P.MINIMAP_PIN, P.Cluster(list, cluster), true, nil, mini.quiet)
end

---------------------------------------------------------------------------------------------------------
-- World map

local world = { pins = {} }

-- Client party and raid icons of the world map (WorldMapFrame.xml); hidden while our pins are on.
local function stockIcons(fn)
    for i = 1, 4 do
        local f = _G["WorldMapParty" .. i]
        if f then fn(f) end
    end
    for i = 1, 40 do
        local f = _G["WorldMapRaid" .. i]
        if f then fn(f) end
    end
end

local stockHidden
local function hideStock(hide)
    if stockHidden == hide then return end
    stockHidden = hide
    stockIcons(function(f)
        f:SetAlpha(hide and 0 or 1)
        f:EnableMouse(not hide)
    end)
end

function P.UpdateWorld()
    local canvas = WorldMapButton
    if not canvas or not option("mapAllyWorld") then
        hideStock(false)
        return hideAll(world.layer, world.pins)
    end
    hideStock(true)
    if not world.layer then
        world.layer = CreateFrame("Frame", nil, canvas)
        world.layer:SetAllPoints(canvas)
        world.layer:SetFrameLevel(canvas:GetFrameLevel() + 5)
    end
    -- Above the client's player arrow: its hover opens the client list of everyone there instead of ours.
    local arrow = rawget(_G, "WorldMapPlayer")
    if arrow and arrow.GetFrameLevel and arrow:GetFrameLevel() >= world.layer:GetFrameLevel() then
        world.layer:SetFrameLevel(arrow:GetFrameLevel() + 1)
    end
    world.layer:Show()
    local w, h = canvas:GetWidth(), canvas:GetHeight()
    local mapScale = canvas:GetEffectiveScale()
    local zw, zh = P.ZoneSize()
    local px, py = GetPlayerMapPosition("player")
    local list = positioned()
    for _, m in ipairs(list) do
        m.x, m.y = P.WorldOffset(m.mx, m.my, w, h, mapScale, 1)
        m.edge = false
        if zw and px and (px ~= 0 or py ~= 0) then
            m.yards = sqrt(((m.mx - px) * zw) ^ 2 + ((m.my - py) * zh) ^ 2)
        end
    end
    -- Clustering in screen pixels: pins that overlap on screen share one, whatever the zoom.
    local radius = P.WORLD_CLUSTER * world.layer:GetEffectiveScale()
    -- ... and CLUSTER_YARDS in screen px when the zone size is known (zone maps keep yards square: height = 2/3 w).
    if zw and zw > 0 then radius = math.max(radius, P.CLUSTER_YARDS * w * mapScale / zw) end
    drawPins(world.layer, world.pins, P.WORLD_PIN, P.Cluster(list, radius), false, canvas)
end

---------------------------------------------------------------------------------------------------------
-- Driver

local driver = CreateFrame("Frame")
local zoneCheck, probeIn = 0, nil
driver:SetScript("OnUpdate", function(_, elapsed)
    zoneCheck = zoneCheck + elapsed
    local mapOpen = WorldMapFrame and WorldMapFrame:IsShown()
    if not mapOpen then
        learnStep(elapsed)
        -- Another addon may have left the map on another zone; positions then read 0,0.
        if zoneCheck > 2 then
            zoneCheck = 0
            local x, y = GetPlayerMapPosition("player")
            if x == 0 and y == 0 then SetMapToCurrentZone() end
        end
    end
    -- Second indoor check a moment after a zone change: the client switches the zoom CVars around it.
    if probeIn then
        probeIn = probeIn - elapsed
        if probeIn <= 0 then probeIn = nil; P.probedAt = nil; detectIndoor() end
    end
    -- Both maps are redrawn every frame: a pin that waits for a timer jumps when the map zooms or the player
    -- turns with a rotating minimap.
    if mapOpen then
        ui.SafeCall(P.UpdateWorld)
    elseif world.layer and world.layer:IsShown() then
        hideAll(world.layer, world.pins)
    end
    ui.SafeCall(P.UpdateMinimap)
end)
-- The zoom changes the yards per pixel at once: redraw in the same frame (the mouse wheel of Minimap.lua and the
-- zoom buttons both end in Minimap:SetZoom). Our own probe in detectIndoor is skipped.
if hooksecurefunc and Minimap.SetZoom then
    hooksecurefunc(Minimap, "SetZoom", function()
        if not probing then ui.SafeCall(P.UpdateMinimap) end
    end)
end
driver:RegisterEvent("PLAYER_ENTERING_WORLD")
driver:RegisterEvent("ZONE_CHANGED_NEW_AREA")
driver:RegisterEvent("MINIMAP_UPDATE_ZOOM")
driver:RegisterEvent("ZONE_CHANGED_INDOORS")
driver:RegisterEvent("ZONE_CHANGED")
driver:SetScript("OnEvent", function(_, event)
    if event == "MINIMAP_UPDATE_ZOOM" then
        -- A zoom by the player does not change indoor/outdoor: no probe here (it read the CVars while the client
        -- was still writing them and flipped the yard table for a moment), only an immediate redraw.
        if not probing then ui.SafeCall(P.UpdateMinimap) end
        return
    end
    if not (WorldMapFrame and WorldMapFrame:IsShown()) then SetMapToCurrentZone() end
    P.probedAt = nil
    detectIndoor()
    probeIn = 0.3
end)

function P.Refresh()
    if not option("mapAllyWorld") then hideStock(false) end
end

---------------------------------------------------------------------------------------------------------
-- /fuiallies prints what the pins see, to check the client guesses in game. /fuiallies reset forgets the
-- learned size of the current map.
SLASH_FUIALLIES1 = "/fuiallies"
SlashCmdList["FUIALLIES"] = function(msg)
    local function say(text) DEFAULT_CHAT_FRAME:AddMessage("|cffffd100ForeverUI allies:|r " .. text) end
    local file = mapFile()
    if msg and msg:lower():match("reset") then
        if file then learnedDB()[file] = nil end
        learn.samples = {}
        say(L("размер карты забыт: ", "map size forgotten: ") .. tostring(file))
        return
    end
    say(("minimap=%s world=%s names=%s"):format(tostring(option("mapAllyPins")), tostring(option("mapAllyWorld")),
        tostring(option("mapAllyNames"))))
    local w, h, source = P.ZoneSize()
    say(("map=%s C=%s Z=%s size=%s x %s (%s) astrolabe=%s learnSamples=%d"):format(tostring(file),
        tostring(GetCurrentMapContinent()), tostring(GetCurrentMapZone()), w and floor(w) or "?", h and floor(h) or "?",
        tostring(source), astrolabe() and "yes" or "no", #learn.samples))
    local state, why = minimapState()
    if state then
        say(("zoom=%d outdoor=%s diameter=%.0f yd minimap=%.0f px rotate=%s"):format(state.zoom, tostring(outdoor),
            state.diameter, state.size, state.facing and "yes" or "no"))
        say(("minimap allies=%d names=%s (up to %d)"):format(mini.count or 0, mini.quiet and "off" or "on",
            P.MINIMAP_NAMES_MAX))
    else
        say("minimap: " .. tostring(why))
    end
    if WorldMapButton then
        local pin = world.pins[1]
        say(("world map: %.0fx%.0f scale=%.3f layer=%.3f pin=%s (open the map and zoom: the pins must stay put)"):format(
            WorldMapButton:GetWidth(), WorldMapButton:GetHeight(), WorldMapButton:GetEffectiveScale(),
            world.layer and world.layer:GetEffectiveScale() or 0,
            pin and ("%.3f"):format(pin:GetEffectiveScale()) or "-"))
        say(("world hover: enters=%d minimap enters=%d layer lvl=%s player arrow lvl=%s list=%s"):format(
            P.stats.worldEnter, P.stats.minimapEnter, world.layer and world.layer:GetFrameLevel() or "-",
            WorldMapPlayer and WorldMapPlayer.GetFrameLevel and WorldMapPlayer:GetFrameLevel() or "-",
            mapTip and "ForeverStockUIAllyMapTooltip" or "not made yet"))
    end
    say(("WorldMapButton=%s WorldMapParty1=%s WorldMapRaid1=%s SetBlipTexture=%s"):format(
        WorldMapButton and "yes" or "no", _G.WorldMapParty1 and "yes" or "no", _G.WorldMapRaid1 and "yes" or "no",
        Minimap.SetBlipTexture and "yes" or "no"))
    local list = members()
    if #list == 0 then say(L("нет группы", "no group")) end
    for _, m in ipairs(list) do
        local x, y = GetPlayerMapPosition(m.unit)
        local line = ("%s %s map=%.3f,%.3f"):format(m.unit, tostring(UnitName(m.unit)), x or 0, y or 0)
        if state and x and (x ~= 0 or y ~= 0) then
            local dx, dy = x - state.px, y - state.py
            local ox, oy = P.MinimapOffset(dx, dy, state.width, state.height, state.diameter, state.size, state.facing)
            line = line .. (" yards=%.0f px=%.1f,%.1f"):format(sqrt((dx * state.width) ^ 2 + (dy * state.height) ^ 2),
                ox, oy)
        end
        say(line)
    end
end
