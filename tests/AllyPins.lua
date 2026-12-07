-- Mock check for AllyPins.lua: group pins with names on the minimap and the world map, edge arrows, clusters
-- with a tooltip list, zone size from Astrolabe or learned from run speed, /fuiallies.
local function near(a, b, eps) return math.abs(a - b) <= (eps or 1e-6) end

-- Forbidden APIs (INDEX.md)
do
    local f = assert(io.open("AllyPins.lua", "r"))
    local src = f:read("*a")
    f:close()
    for _, bad in ipairs({ "C_Timer", "SetShown%(", "SetColorTexture", "SetAtlas", "C_NamePlate", "SetRotation",
        "BackdropTemplate", "CreateMaskTexture", "goto " }) do
        assert(not src:find(bad), "forbidden API in AllyPins.lua: " .. bad)
    end
end

local frames = {}
-- Nozdor world map zoom: the map and the frames on it change scale by different factors (Gatherer test values).
local mapScale, pinScale = 0.48692619800568, 0.70000004768372
function scaleOf(f)
    if f == WorldMapButton then return mapScale end
    if f.parent == WorldMapButton or (f.parent and f.parent.parent == WorldMapButton) then return pinScale end
    return 1
end
local function region()
    local r = { shown = true, points = {} }
    function r:SetPoint(p, rel, rp, x, y) self.points[#self.points + 1] = { p, rel, rp, x or 0, y or 0 } end
    function r:ClearAllPoints() self.points = {} end
    function r:SetAllPoints(rel) self.all = rel end
    function r:Show() self.shown = true end
    function r:Hide() self.shown = false end
    function r:IsShown() return self.shown end
    function r:SetAlpha(a) self.alpha = a end
    return r
end
local function newFrame(kind, name, parent)
    local f = region()
    f.kind, f.parent, f.scripts, f.level, f.events = kind, parent, {}, parent and parent.level + 1 or 1, {}
    f.shown = true
    function f:SetSize(w, h) self.w, self.h = w, h end
    function f:GetWidth() return self.w or 0 end
    function f:GetHeight() return self.h or 0 end
    function f:GetEffectiveScale() return scaleOf(self) end
    function f:EnableMouse(on) self.mouse = on end
    function f:SetHitRectInsets(l, r, t, b) self.hit = { l, r, t, b } end
    function f:SetScript(event, fn) self.scripts[event] = fn end
    function f:RegisterEvent(e) self.events[e] = true end
    function f:SetFrameLevel(l) self.level = l end
    function f:GetFrameLevel() return self.level end
    function f:Fire(event, ...) if self.scripts[event] then self.scripts[event](self, ...) end end
    function f:CreateTexture()
        local t = region()
        function t:SetTexture(p) self.texture = p end
        function t:SetTexCoord(...) self.coords = { ... } end
        function t:SetVertexColor(r, g, b) self.colour = { r, g, b } end
        return t
    end
    function f:CreateFontString()
        local s = region()
        function s:SetFont() end
        function s:SetText(t) self.text = t end
        function s:GetText() return self.text end
        function s:GetStringWidth() return #(self.text or "") * 5 end
        function s:SetTextColor(r, g, b) self.colour = { r, g, b } end
        return s
    end
    if name then _G[name] = f end
    frames[#frames + 1] = f
    return f
end
local mapTip   -- our tooltip on WorldMapFrame (GameTooltip is hidden with UIParent over the full-screen map)
function CreateFrame(kind, name, parent, template)
    if kind == "GameTooltip" then
        assert(name == "ForeverStockUIAllyMapTooltip", "tooltip name " .. tostring(name))
        assert(parent == WorldMapFrame and template == "GameTooltipTemplate", "map tooltip on WorldMapFrame")
        mapTip = { lines = {}, made = true }
        function mapTip:SetOwner(o) self.owner = o; self.lines = {} end
        function mapTip:AddLine(t) self.lines[#self.lines + 1] = t end
        function mapTip:Show() self.visible = true end
        function mapTip:Hide() self.visible = false end
        function mapTip:SetFrameStrata(s) self.strata = s end
        _G[name] = mapTip
        return mapTip
    end
    return newFrame(kind, name, parent)
end

STANDARD_TEXT_FONT = "font"
RAID_CLASS_COLORS = { MAGE = { r = 0.4, g = 0.8, b = 1 }, PRIEST = { r = 1, g = 1, b = 1 }, ROGUE = { r = 1, g = 0.96, b = 0.41 } }
SlashCmdList = {}
local said = {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, t) said[#said + 1] = t end }
local now = 100
function GetTime() return now end

Minimap = newFrame("Frame", "Minimap")
Minimap:SetSize(140, 140)
local zoom = 0
function Minimap:GetZoom() return zoom end
function Minimap:SetZoom(z) zoom = z end
local cvars = { minimapZoom = "0", minimapInsideZoom = "3", rotateMinimap = "0" }
function GetCVar(k) return cvars[k] end
WorldMapFrame = newFrame("Frame", "WorldMapFrame")
WorldMapFrame.shown = false
WorldMapButton = newFrame("Frame", "WorldMapButton", WorldMapFrame)
WorldMapButton:SetSize(1002, 668)
for i = 1, 4 do newFrame("Button", "WorldMapParty" .. i, WorldMapButton) end
for i = 1, 40 do newFrame("Button", "WorldMapRaid" .. i, WorldMapButton) end

local tip = { lines = {} }
GameTooltip = tip
function tip:SetOwner(o) self.owner = o; self.lines = {} end
function tip:AddLine(t, r, g, b) self.lines[#self.lines + 1] = t end
function tip:Show() self.visible = true end
function tip:Hide() self.visible = false end

-- World state
local pos = { player = { 0.5, 0.5 } }
local roster = {}   -- unit -> { name, class, dead, group }
local raid = 0
local facing = 0
local speed, flying = 0, false
local mapC, mapZ, mapName = 1, 5, "Elwynn"
function GetPlayerMapPosition(u) local p = pos[u]; if p then return p[1], p[2] end; return 0, 0 end
function GetNumRaidMembers() return raid end
function GetNumPartyMembers() local n = 0; for i = 1, 4 do if roster["party" .. i] then n = i end end; return n end
function UnitExists(u) return roster[u] ~= nil or u == "player" end
function UnitIsUnit(a, b) return a == b end
function UnitName(u) return roster[u] and roster[u].name end
function UnitClass(u) local c = roster[u] and roster[u].class; return c, c end
function UnitIsDeadOrGhost(u) return roster[u] and roster[u].dead or false end
function UnitIsConnected(u) return roster[u] ~= nil end
function GetRaidRosterInfo(i) local r = roster["raid" .. i]; return r and r.name, 0, r and r.group end
function GetPlayerFacing() return facing end
function GetUnitSpeed() return speed end
function IsFlying() return flying end
function IsFalling() return false end
function UnitOnTaxi() return false end
function GetCurrentMapContinent() return mapC end
function GetCurrentMapZone() return mapZ end
function GetMapInfo() return mapName end
local setMapCalls = 0
function SetMapToCurrentZone() setMapCalls = setMapCalls + 1 end

-- Addon table
local db = {}
local opts = { mapAllyPins = true, mapAllyWorld = true, mapAllyNames = true }
local ui = {
    russian = true,
    L = function(ru) return ru end,
    Settings = function() return db end,
    GetOption = function(id, key) assert(id == "minimap"); return opts[key] end,
    SafeCall = function(fn, ...) local ok, err = pcall(fn, ...); if not ok then error(err, 0) end end,
}

-- Astrolabe from Gatherer: DongleStub("Astrolabe-0.4").WorldMapSize[C][Z]
local astro = { WorldMapSize = { [1] = { [5] = { width = 3000, height = 2000 } } } }
DongleStub = setmetatable({}, { __call = function(_, major)
    if major == "Astrolabe-0.4" and astro then return astro end
    error("no " .. tostring(major))
end })

function hooksecurefunc(t, name, fn)
    local orig = t[name]
    t[name] = function(...) local r = { orig(...) }; fn(...); return unpack(r) end
end
assert(loadfile("AllyPins.lua"))("ForeverUI", ui)
local P = ui.AllyPins
assert(P, "ui.AllyPins published")
local driver
for _, f in ipairs(frames) do if f.scripts.OnUpdate and f.events.MINIMAP_UPDATE_ZOOM then driver = f end end
assert(driver, "driver frame")
local function step(dt) now = now + (dt or 0.06); driver:Fire("OnUpdate", dt or 0.06) end

-- 1. Pure math --------------------------------------------------------------------------------------
local c = { P.RotationCoords(0) }
local want = { 0, 0, 0, 1, 1, 0, 1, 1 }
for i = 1, 8 do assert(near(c[i], want[i]), "identity coords " .. i .. " " .. c[i]) end
-- 90 degrees counter-clockwise: the top-left corner of the quad shows the image's top-right.
c = { P.RotationCoords(math.pi / 2) }
assert(near(c[1], 1) and near(c[2], 0), "rotated UL samples image UR")
assert(near(P.ArrowAngle(0, 1), 0), "arrow up")
assert(near(P.ArrowAngle(-1, 0), math.pi / 2), "arrow left = +90")
assert(near(P.ArrowAngle(1, 0), -math.pi / 2), "arrow right = -90")
-- 20 yards north, zoom 0 outdoor (466.67 yd across 140 px): 6 px up
local x, y = P.MinimapOffset(0, -0.01, 3000, 2000, 466 + 2 / 3, 140, nil)
assert(near(x, 0) and near(y, 6, 1e-3), ("north offset %f %f"):format(x, y))
-- facing west (pi/2): north is on the right of a rotating minimap
x, y = P.MinimapOffset(0, -0.01, 3000, 2000, 466 + 2 / 3, 140, math.pi / 2)
assert(near(x, 6, 1e-3) and near(y, 0, 1e-6), ("rotated offset %f %f"):format(x, y))
local ex, ey, edge = P.ClampToEdge(300, 400, 60)
assert(edge and near(ex, 36) and near(ey, 48), "clamped to edge")
assert(not select(3, P.ClampToEdge(10, 10, 60)), "inside stays")
local cl = P.Cluster({ { x = 0, y = 0, name = "Cid", edge = false }, { x = 3, y = 4, name = "Ann", edge = false },
    { x = 30, y = 0, name = "Bob", edge = false }, { x = 2, y = 0, name = "Dan", edge = true } }, 9)
assert(#cl == 3, "clusters: " .. #cl)
assert(cl[1].members[1].name == "Ann" and #cl[1].members == 2 and cl[1].members[2].name == "Cid", "Ann+Cid together")
assert(P.Median({ 5, 1, 900, 3, 4 }) == 4, "median")
assert(near(P.WidthSample(0.003, 0, 6), 2000), "width sample")

-- 2. Party on the minimap ----------------------------------------------------------------------------
roster.party1 = { name = "Ann", class = "MAGE" }
roster.party2 = { name = "Bob", class = "PRIEST" }
roster.party3 = { name = "Cid", class = "ROGUE" }
pos.party1 = { 0.5, 0.49 }        -- 20 yd north
pos.party2 = { 0.5002, 0.4901 }   -- next to Ann
pos.party3 = { 0.9, 0.5 }         -- 1200 yd east: edge arrow
driver:Fire("OnEvent", "PLAYER_ENTERING_WORLD")
assert(P.IsOutdoor(), "outdoor (zoom matches minimapZoom)")
step()
local layer
for _, f in ipairs(frames) do if f.parent == Minimap and f.kind == "Frame" then layer = f end end
assert(layer and layer.shown, "minimap layer")
local pins = {}
for _, f in ipairs(frames) do if f.parent == layer and f.shown then pins[#pins + 1] = f end end
assert(#pins == 2, "two pins (Ann+Bob cluster, Cid arrow): " .. #pins)
local cluster, arrow
for _, p in ipairs(pins) do if p.cluster.edge then arrow = p else cluster = p end end
-- a cluster shows only the count: the names are in its list
assert(cluster.label.text == "2", "cluster label " .. tostring(cluster.label.text))
assert(cluster.label.colour[1] == 1 and cluster.label.colour[2] == 0.82, "count in gold")
assert(cluster.icon.texture:find("AllyDot"), "dot inside")
local pt = cluster.points[1]
assert(pt[1] == "CENTER" and pt[3] == "CENTER" and near(pt[4], 0) and near(pt[5], 6, 1e-3), "cluster at Ann")
assert(arrow.icon.texture:find("AllyArrow") and arrow.label.text == "Cid", "edge arrow with name")
local ap = arrow.points[1]
assert(near(ap[4], 70 - 6 - 1, 1e-6) and near(ap[5], 0), "arrow on the right rim " .. ap[4])
assert(arrow.label.points[1][1] == "RIGHT", "edge name towards the centre")
-- mouse zone: icon + HOVER_PAD on every side + the label ("2" = 5 px wide on the right, "Cid" = 15 px on the left)
local pad = P.HOVER_PAD
assert(pad == 5, "hover pad")
local h = cluster.hit
assert(h[1] == -pad and h[2] == -6 and h[3] == -pad and h[4] == -pad, ("cluster hit %s %s %s %s"):format(h[1], h[2], h[3], h[4]))
h = arrow.hit
assert(h[1] == -16 and h[2] == -pad, ("arrow hit over its name on the left %s %s"):format(h[1], h[2]))
-- the client world map list is closed when ours opens
WorldMapTooltip = { visible = true, Hide = function(self) self.visible = false end }
assert(near(arrow.icon.coords[1], P.RotationCoords(-math.pi / 2)), "arrow turned right")
assert(arrow.icon.colour[1] == 1 and arrow.icon.colour[3] == 0.41, "class colour")
-- hover: list of names
cluster:Fire("OnEnter")
assert(tip.owner == cluster and #tip.lines == 3, "tooltip header + 2 names: " .. #tip.lines)
assert(not WorldMapTooltip.visible, "client list hidden")
WorldMapTooltip = nil
assert(tip.lines[2]:find("^Ann") and tip.lines[2]:find("20 ярд"), "Ann with distance: " .. tip.lines[2])
assert(tip.lines[3]:find("^Bob"), "Bob listed")
-- tooltip follows changes while hovered
roster.party2.dead = true
step()
assert(tip.lines[3]:find("мёртв"), "dead mark refreshed")
roster.party2.dead = nil
cluster:Fire("OnLeave")
assert(not tip.visible, "tooltip hidden")

-- names off: count only
opts.mapAllyNames = false
step()
assert(cluster.label.text == "2" and arrow.label.text == "", "names off -> count only")
assert(arrow.hit[1] == -pad, "no label -> pad only")
opts.mapAllyNames = true

-- zoom: the pin moves in the same frame (hook on Minimap:SetZoom), no timer wait
local function annY() return cluster.points[#cluster.points][5] end
assert(near(annY(), 6, 1e-3), "zoom 0: 6 px")
local writes = #cluster.points
Minimap:SetZoom(3)
assert(near(annY(), 20 * 140 / (266 + 2 / 3), 1e-3), "zoom 3 at once: " .. annY())
-- MINIMAP_UPDATE_ZOOM while the client has not yet written the CVar: still outdoor, no jump to the indoor table
cvars.minimapZoom = "0"
driver:Fire("OnEvent", "MINIMAP_UPDATE_ZOOM")
assert(P.IsOutdoor() and near(annY(), 20 * 140 / (266 + 2 / 3), 1e-3), "zoom event does not flip indoor")
-- unchanged place: no new anchor every frame
local anchors, setPoint = 0, cluster.SetPoint
cluster.SetPoint = function(...) anchors = anchors + 1; return setPoint(...) end
step(0.016); step(0.016)
assert(anchors == 0, "same place is not re-anchored: " .. anchors)
cluster.SetPoint = setPoint
Minimap:SetZoom(0); cvars.minimapZoom = "0"
assert(near(annY(), 6, 1e-3), "zoom back")

-- rotating minimap, facing west: Ann (north) now to the right
cvars.rotateMinimap = "1"; facing = math.pi / 2
step()
for _, p in ipairs(pins) do
    if not p.cluster.edge then assert(near(p.points[1][4], 6, 1e-3) and near(p.points[1][5], 0, 1e-3), "rotated pin") end
end
cvars.rotateMinimap = "0"; facing = 0

-- indoor: CVars equal -> probe by nudging the zoom
cvars.minimapZoom, cvars.minimapInsideZoom = "2", "2"
zoom = 2
now = now + 1
P.DetectIndoor()
-- the client stores the nudged zoom in minimapInsideZoom when indoors: emulate by leaving minimapZoom at 2
assert(zoom == 2, "zoom restored after probe")
assert(not P.IsOutdoor(), "indoor when nudged zoom differs from minimapZoom")
cvars.minimapZoom, cvars.minimapInsideZoom = "0", "3"; zoom = 0
now = now + 1
P.DetectIndoor()
assert(P.IsOutdoor(), "back outdoor")

-- option off hides the minimap pins
opts.mapAllyPins = false
step()
assert(not layer.shown and not cluster.shown, "minimap pins off")
opts.mapAllyPins = true

-- 3. World map ------------------------------------------------------------------------------------
WorldMapPlayer = newFrame("Frame", "WorldMapPlayer", WorldMapButton)
WorldMapPlayer:SetFrameLevel(40)
WorldMapFrame.shown = true
step()
assert(_G.WorldMapParty1.alpha == 0 and _G.WorldMapParty1.mouse == false and _G.WorldMapRaid7.alpha == 0, "stock icons hidden")
local wlayer
for _, f in ipairs(frames) do if f.parent == WorldMapButton and f.kind == "Frame" then wlayer = f end end
assert(wlayer and wlayer.shown, "world layer")
assert(wlayer.level > WorldMapPlayer.level, "world pins above the client player arrow: " .. wlayer.level)
local wpins = {}
for _, f in ipairs(frames) do if f.parent == wlayer and f.shown then wpins[#wpins + 1] = f end end
assert(#wpins == 2, "world: Ann+Bob cluster and Cid: " .. #wpins)
local function checkWorld()
    for _, p in ipairs(wpins) do
        local q = p.points[1]
        assert(q[2] == WorldMapButton and q[3] == "TOPLEFT", "world pins from the map's top left")
        local mx, my = 0.5, 0.49
        if p.label.text == "Cid" then mx, my = 0.9, 0.5 end
        -- on screen: offset * pin scale == map fraction * map size * map scale
        assert(near(q[4] * pinScale, mx * 1002 * mapScale, 1e-6), ("screen x %s %f"):format(p.label.text, q[4] * pinScale))
        assert(near(q[5] * pinScale, -my * 668 * mapScale, 1e-6), ("screen y %s"):format(p.label.text))
    end
end
checkWorld()
-- hover on the world map: the list goes into our tooltip on WorldMapFrame, not into GameTooltip
local wcluster
for _, p in ipairs(wpins) do if #p.cluster.members == 2 then wcluster = p end end
assert(wcluster and wcluster.label.text == "2", "world cluster shows the count")
assert(wcluster.hit and wcluster.hit[3] == -P.HOVER_PAD, "world pin hover zone")
tip.lines, tip.visible = {}, false
wcluster:Fire("OnEnter")
assert(mapTip and mapTip.strata == "TOOLTIP" and mapTip.visible and mapTip.owner == wcluster, "world list in the map tooltip")
assert(#mapTip.lines == 3 and mapTip.lines[2]:find("^Ann"), "world list lines: " .. #mapTip.lines)
assert(not tip.visible and #tip.lines == 0, "GameTooltip not used on the world map")
assert(P.stats.worldEnter == 1, "world hover counted")
wcluster:Fire("OnLeave")
assert(not mapTip.visible, "world list hidden on leave")
-- closing the map while hovered hides the list too
wcluster:Fire("OnEnter")
-- zoom in (values from Gatherer's world_map_scale.lua): pins move with the map, the cluster stays one
mapScale, pinScale = 1.4607784748077, 0.8400000333786
driver:Fire("OnUpdate", 0.001)   -- every frame while the map is open, not only on the 0.05 s tick
wpins = {}
for _, f in ipairs(frames) do if f.parent == wlayer and f.shown then wpins[#wpins + 1] = f end end
assert(#wpins == 2, "still two world pins after zoom: " .. #wpins)
checkWorld()
assert(near(P.WorldOffset(0.5, 0.5, 1000, 600, 2, 0.5), 2000), "WorldOffset")
SlashCmdList.FUIALLIES("")
mapScale, pinScale = 0.48692619800568, 0.70000004768372
opts.mapAllyWorld = false
step()
assert(_G.WorldMapParty1.alpha == 1 and _G.WorldMapParty1.mouse == true, "stock icons back")
assert(not wlayer.shown, "world pins off")
opts.mapAllyWorld = true
WorldMapFrame.shown = false
step()
assert(not wlayer.shown, "world pins hidden with the map")
assert(not mapTip.visible, "world list hidden with the map")

-- 4. Raid: player excluded, group number in the tooltip ------------------------------------------
for k in pairs(roster) do roster[k] = nil end
raid = 3
roster.raid1 = { name = "Me", class = "MAGE", group = 1 }
roster.raid2 = { name = "Eve", class = "PRIEST", group = 2 }
roster.raid3 = { name = "Fay", class = "MAGE", group = 4 }
pos.raid2 = { 0.5, 0.49 }; pos.raid3 = { 0.5, 0.49 }
local realIsUnit = UnitIsUnit
UnitIsUnit = function(a, b) return (a == "raid1" and b == "player") or realIsUnit(a, b) end
step()
pins = {}
for _, f in ipairs(frames) do if f.parent == layer and f.shown then pins[#pins + 1] = f end end
assert(#pins == 1 and pins[1].label.text == "2", "raid cluster without the player")
pins[1]:Fire("OnEnter")
assert(tip.lines[2]:find("гр%. 2") and tip.lines[3]:find("гр%. 4"), "raid groups listed")
pins[1]:Fire("OnLeave")
-- offline ally (no position) is skipped
pos.raid3 = nil
step()
assert(pins[1].label.text == "Eve", "ally without position dropped")

-- 4b. More than MINIMAP_NAMES_MAX (8) allies on the minimap: no names, only the pins; arrows still work
assert(P.MINIMAP_NAMES_MAX == 8, "name limit 8")
for k in pairs(roster) do roster[k] = nil end
for k in pairs(pos) do if k ~= "player" then pos[k] = nil end end
roster.raid1 = { name = "Me", class = "MAGE", group = 1 }
-- 8 allies on a 40 px circle around the player (27 px apart: no clusters), one far east (edge arrow)
for i = 1, 8 do
    local a = (i - 1) * math.pi / 4
    roster["raid" .. (i + 1)] = { name = "Ally" .. i, class = "PRIEST", group = 2 }
    pos["raid" .. (i + 1)] = { 0.5 + 40 * 10 / 3 / 3000 * math.cos(a), 0.5 + 40 * 10 / 3 / 2000 * math.sin(a) }
end
roster.raid10 = { name = "Far", class = "ROGUE", group = 3 }
pos.raid10 = { 0.9, 0.5 }
raid = 10
local function shownPins()
    local out = {}
    for _, f in ipairs(frames) do if f.parent == layer and f.shown then out[#out + 1] = f end end
    return out
end
step()
pins = shownPins()
assert(#pins == 9, "9 allies -> 9 pins: " .. #pins)
local dots, arrows = 0, 0
for _, p in ipairs(pins) do
    assert(p.label.text == "", "9 allies -> no name: " .. tostring(p.label.text))
    if p.icon.texture:find("AllyArrow") then arrows = arrows + 1 else dots = dots + 1 end
end
assert(dots == 8 and arrows == 1, ("dots %d arrows %d"):format(dots, arrows))
-- the tooltip still lists the name
for _, p in ipairs(pins) do
    if p.cluster.edge then
        p:Fire("OnEnter")
        assert(tip.lines[1]:find("^Far"), "tooltip name without a label: " .. tostring(tip.lines[1]))
        p:Fire("OnLeave")
    end
end
said = {}
SlashCmdList.FUIALLIES("")
assert(table.concat(said, "\n"):find("minimap allies=9 names=off"), table.concat(said, "\n"))
-- the world map keeps its names
WorldMapFrame.shown = true
step()
local named = 0
for _, f in ipairs(frames) do
    if f.parent == wlayer and f.shown and f.label.text ~= "" then named = named + 1 end
end
assert(named == 9, "world map names stay: " .. named)
WorldMapFrame.shown = false
step()
-- 8 allies (7 dots + the arrow): names come back on all of them
roster.raid9, pos.raid9 = nil, nil
step()
pins = shownPins()
assert(#pins == 8, "8 allies -> 8 pins: " .. #pins)
for _, p in ipairs(pins) do
    local want = p.cluster.members[1].name
    assert(p.label.text == want, ("8 allies -> name %s, got %s"):format(want, tostring(p.label.text)))
end
-- 4c. Cluster zone 40 yards: an ally 35 yd from another shares its pin (10.5 px at zoom 0, more than 9 px),
-- 45 yd stays apart; zoomed in (zoom 5: 40 yd = 42 px) the same 35 yd still share one pin
assert(P.CLUSTER_YARDS == 40, "cluster yards")
for k in pairs(roster) do roster[k] = nil end
for k in pairs(pos) do if k ~= "player" then pos[k] = nil end end
raid = 3
roster.raid1 = { name = "Me", class = "MAGE", group = 1 }
roster.raid2 = { name = "Eve", class = "PRIEST", group = 2 }
roster.raid3 = { name = "Fay", class = "MAGE", group = 4 }
pos.raid2 = { 0.5, 0.49 }
pos.raid3 = { 0.5 + 35 / 3000, 0.49 }
step()
pins = shownPins()
assert(#pins == 1 and pins[1].label.text == "2", "35 yd -> one cluster: " .. #pins)
pos.raid3 = { 0.5 + 45 / 3000, 0.49 }
step()
pins = shownPins()
assert(#pins == 2, "45 yd -> two pins: " .. #pins)
pos.raid3 = { 0.5 + 35 / 3000, 0.49 }
Minimap:SetZoom(5)
pins = shownPins()
assert(#pins == 1, "zoomed in, 35 yd still one cluster: " .. #pins)
Minimap:SetZoom(0)
-- world map: 35 yd share one pin there too
WorldMapFrame.shown = true
step()
local wshown = {}
for _, f in ipairs(frames) do if f.parent == wlayer and f.shown then wshown[#wshown + 1] = f end end
assert(#wshown == 1 and wshown[1].label.text == "2", "world: 35 yd -> one cluster: " .. #wshown)
WorldMapFrame.shown = false
step()
-- back to the section 4 raid for the next sections
for k in pairs(roster) do roster[k] = nil end
for k in pairs(pos) do if k ~= "player" then pos[k] = nil end end
raid = 3
roster.raid1 = { name = "Me", class = "MAGE", group = 1 }
roster.raid2 = { name = "Eve", class = "PRIEST", group = 2 }
roster.raid3 = { name = "Fay", class = "MAGE", group = 4 }
pos.raid2 = { 0.5, 0.49 }
step()
pins = shownPins()
assert(#pins == 1 and pins[1].label.text == "Eve", "back to one ally")
UnitIsUnit = realIsUnit

-- 5. Zone size: Astrolabe, else learned from run speed ---------------------------------------------
local w, h, src = P.ZoneSize()
assert(w == 3000 and h == 2000 and src == "astrolabe", "astrolabe size")
astro = nil
mapName = "TimelessIsle"; mapC, mapZ = -1, 0
assert(not P.ZoneSize(), "unknown custom map")
step()
assert(not pins[1].shown, "no size -> no minimap pins")
speed = 7
local px = 0.3
for i = 1, 12 do
    px = px + 7 * 0.5 / 2400       -- island 2400 yd wide
    pos.player = { px, 0.5 }
    step(0.5)
end
w, h, src = P.ZoneSize()
assert(src == "learned" and near(w, 2400, 1) and near(h, 1600, 1), ("learned %s %s"):format(tostring(w), tostring(src)))
assert(db.allyMapWidths.TimelessIsle.n >= 3, "saved per map file")
-- flying samples are ignored
local before = db.allyMapWidths.TimelessIsle.w
flying = true
for i = 1, 4 do px = px + 0.01; pos.player = { px, 0.5 }; step(0.5) end
assert(db.allyMapWidths.TimelessIsle.w == before, "flying does not teach")
flying = false; speed = 0
step()
assert(pins[1].shown, "pins back with the learned size")

-- 6. /fuiallies ------------------------------------------------------------------------------------
said = {}
SlashCmdList.FUIALLIES("")
local all = table.concat(said, "\n")
assert(all:find("world hover: enters=2") and all:find("ForeverStockUIAllyMapTooltip"), all)
assert(all:find("TimelessIsle") and all:find("learned") and all:find("WorldMapParty1=yes") and all:find("raid2 Eve"),
    all)
SlashCmdList.FUIALLIES("reset")
assert(db.allyMapWidths.TimelessIsle == nil, "reset forgets the map")

-- 7. Map left on another zone by someone else: positions 0,0 -> SetMapToCurrentZone
local calls = setMapCalls
pos.player = nil
step(2.5)
assert(setMapCalls > calls, "map put back to the current zone")

print("AllyPins tests passed")
