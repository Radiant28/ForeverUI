-- Plates over the top edge of the screen (2026-12-01). The 3.3.5 client hides a nameplate as soon as the point
-- over the unit's head leaves the top of the screen (a debug watch showed: the plate frame was clamped on screen
-- and was hidden all the same), and it has no CVar to keep it. So:
--  * the target gets its own plate at the point where it crossed the top edge or at the edited anchor when
--    it goes off-screen elsewhere. It is filled from the "target" unit (health, name, raid mark, cast) and
--    goes when the client shows the real plate again, the target changes or dies (edgeTarget);
--  * in combat, hostile plates that vanished at the top edge leave a marker there (arrow, raid mark, name) for a
--    few seconds: without a unit token there is no live data for them (edgeMarkers).
-- Nothing here is protected or clickable; the scan of ForeverUI_Nameplates.lua is only read (wfn.targetView,
-- wfn.visiblePlates).
local _, ui = ...
local wfn = ui.wfn
local function L(russian, english) return ui.russian and russian or english end

local E = {
    MARKER_STEP = 0.2,  -- seconds between two looks at the pack (markers); the target is looked at every frame
    LEAVE = 0.15,       -- and goes only after the real one is back this long (the client may blink it at the edge)
    -- Wait through two scans when a target plate has not been found or vanishes away from the top edge.
    UNSEEN_WAIT = 0.12,
    SETTLE_WAIT = 0.4,  -- with namesake plates on screen: the scan's TARGET_SETTLE (0.3 s) and two scans more
    NEAR = 80,          -- screen px used to distinguish a top exit from a side exit
    neutralName = { 1, 1, 0 },
    MARGIN = 2,         -- the pinned plate stays this far under the edge
    TURN = 0.35,        -- radians of turning after which the pinned plate moves to the middle of the edge
    MARKER_LIFE = 6,    -- seconds a marker stays without news
    MAX_MARKERS = 6,
    -- Motion (2026-12-06): moves and fades ease at the plates' speed (wfn.Ease); the step runs only while something
    -- moves (E.animating). A move ends this close to its goal (frame units), a fade this close to its alpha.
    CLOSE = 0.1, ALPHA_CLOSE = 0.01,
    SAME_SPOT = 6,      -- screen px: the real plate came back this close to ours, so ours goes without a fade
    markerElapsed = 0, last = {}, seen = {}, before = {}, markers = {}, pool = {}, list = {}, fading = {},
    ARROW = [[Interface\Buttons\Arrow-Up-Up]],
    RAID = [[Interface\TargetingFrame\UI-RaidTargetingIcons]],
}
wfn.topEdge = E

local function screenTop()
    local top = WorldFrame:GetTop()
    return top and top * WorldFrame:GetEffectiveScale() or nil
end
E.ScreenTop = screenTop

-- Highest drawn point of a plate in screen px: the name (or the bar) and the aura rows over it, as PlacePlate
-- measures it.
function E.DrawnTop(view)
    local scale = view:GetEffectiveScale()
    local top = view.name and view.name:IsShown() and view.name:GetTop() or view:GetTop()
    if not top or scale <= 0 then return nil end
    return (top + (view.auraAbove or 0)) * scale
end

local function pixelSize(scale)
    local height = tonumber((GetCVar("gxResolution") or ""):match("%d+x(%d+)"))
    return (height and height > 0 and 768 / height or 1) / (scale > 0 and scale or 1)
end

---------------------------------------------------------------------------------------------------
-- The target's plate over the top edge
---------------------------------------------------------------------------------------------------
function E.BuildTarget()
    local frame = CreateFrame("Frame", nil, WorldFrame)
    frame.combatTextEdge = true
    frame:SetFrameStrata("LOW")
    frame:EnableMouse(false)
    frame:Hide()
    local health = CreateFrame("StatusBar", nil, frame)
    health:SetAllPoints(frame)
    health:SetMinMaxValues(0, 1)
    health:SetStatusBarTexture([[Interface\Buttons\WHITE8X8]])
    local healthBg = health:CreateTexture(nil, "BACKGROUND")
    healthBg:SetAllPoints(health)
    healthBg:SetTexture(0.08, 0.08, 0.08, 1)
    local top = CreateFrame("Frame", nil, frame)
    top:SetAllPoints(frame)
    top:SetFrameLevel(health:GetFrameLevel() + 4)
    frame.health, frame.healthBg, frame.top = health, healthBg, top
    frame.chrome = wfn.MakeRim(top, health, "bar")
    frame.rim = frame.chrome
    frame.name = top:CreateFontString(nil, "OVERLAY")
    frame.name:SetFont(STANDARD_TEXT_FONT or [[Fonts\FRIZQT__.TTF]], 12, "OUTLINE")
    frame.name:SetWordWrap(false)
    frame.raid = top:CreateTexture(nil, "OVERLAY")
    frame.raid:SetTexture(E.RAID)
    frame.raid:SetPoint("RIGHT", frame, "LEFT", -13, 0)
    frame.boxRow = CreateFrame("Frame", nil, top)
    frame.boxRow:SetAllPoints(frame)
    frame.boxRow:SetFrameLevel(top:GetFrameLevel() + 1)
    frame.boxes = {}
    frame.cast = wfn.MakeCast(frame)
    if wfn.Theme and wfn.Theme.InitView then wfn.Theme.InitView(frame) end
    frame.auraRow = CreateFrame("Frame", nil, top)
    E.target = frame
    return frame
end

-- Bar colour as the client paints plates: hostile red, neutral yellow, friendly green, players in class colours
-- when those are on, a mob tapped by someone else grey.
-- The client's own colour of this target's plate comes first (2026-12-06): the plates take the colour of the client's
-- bar, so ours takes the one it had when it was last seen (E.last.r/g/b); the colours below are only for a target
-- whose plate was never seen. Class colours and threat go on top, as on the plates.
function E.TargetColour(db)
    local unit = "target"
    if UnitIsTapped(unit) and not UnitIsTappedByPlayer(unit) then return 0.5, 0.5, 0.5 end
    local friendly = UnitIsFriend("player", unit)
    if UnitIsPlayer(unit) and ((friendly and db.classColourFriend) or (not friendly and db.classColourEnemy)) then
        local _, class = UnitClass(unit)
        local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
        if c then return c.r, c.g, c.b end
    end
    local last = E.last
    if last.r and last.guid and last.guid == UnitGUID(unit) then return last.r, last.g, last.b end
    if friendly then
        if UnitIsPlayer(unit) then return 0, 0, 1 end
        return 0, 1, 0
    end
    local reaction = UnitReaction(unit, "player") or 1
    if reaction == 4 then return 1, 1, 0 end
    if reaction >= 5 then return 0, 1, 0 end
    return 1, 0, 0
end

-- The bar colour with threat on top, as the plates paint it: in combat, with "Bar colour on threat" on, orange
-- while you are about to pull and magenta while the target is on you (wfn.THREAT); the client's pure red becomes
-- the plates' darker red.
function E.BarColour(db)
    local r, g, b = E.TargetColour(db)
    local status = db.threatColour and UnitAffectingCombat("player") and UnitThreatSituation("player", "target")
    local alarm = status and wfn.THREAT and wfn.THREAT[status]
    if alarm then r, g, b = alarm[1], alarm[2], alarm[3] end
    if r == 1 and g == 0 and b == 0 then r, g, b = 0.82, 0.07, 0.05 end
    return r, g, b
end

-- Keep the last real bar position when possible. Make room immediately for new rows,
-- then ease back towards the requested spot when a row disappears.
local function positionTarget(frame, snap)
    local topRoom = math.max(frame.topRoom or 0, (E.targetTextRoom or 0) / frame.scale)
    local limit = -E.MARGIN / frame.scale - topRoom
    frame.goalY = math.min(frame.requestedY, limit)
    if snap or not frame.drawX then
        frame.drawX, frame.drawY = frame.goalX, frame.goalY
    else
        frame.drawY = math.min(frame.drawY, limit)
    end
    E.Pin(frame)
    if frame.drawX ~= frame.goalX or frame.drawY ~= frame.goalY then E.animating = true end
end

-- Size, look and spot of the plate (x: horizontal centre in screen px, scale: the effective scale the plate had,
-- so the size matches). Only what changed is touched. The spot is the goal: the plate eases there (E.Animate), or
-- stands there at once with `snap` and after a change of size. It is drawn on whole pixels and set again only when
-- it moves, so the plate never shimmers.
function E.PlaceTarget(x, scale, barTop, snap)
    local db = wfn.db
    local frame = E.target or E.BuildTarget()
    local worldScale = WorldFrame:GetEffectiveScale()
    if worldScale <= 0 or not scale or scale <= 0 then
        frame:Hide()
        return false
    end
    local friendly = UnitIsFriend("player", "target") and true or false
    local isPlayer = UnitIsPlayer and UnitIsPlayer("target") and true or false
    local kind = isPlayer and "player" or "npc"
    local tw, th
    if wfn.Theme and wfn.Theme.GetUnitSize then tw, th = wfn.Theme.GetUnitSize(friendly, isPlayer) end
    local width = tw or (friendly and db.widthFriend or db.widthEnemy)
    local height = th or (friendly and db.heightFriend or db.heightEnemy)
    local pixel = pixelSize(scale)
    width = math.floor(width / pixel + 0.5) * pixel
    height = math.floor(height / pixel + 0.5) * pixel
    local profile = wfn.Data and wfn.Data.GetProfile and wfn.Data.GetProfile(wfn.db)
    local barTex = (profile and profile.style and profile.style.barTexture) or db.barTexture
    local bStyle = (profile and profile.style and profile.style.borderStyle) or "classic"
    local pad = (bStyle == "classic") and 2 or 0
    if frame.scale ~= scale or frame.width ~= width or frame.height ~= height or frame.revision ~= wfn.revision
        or frame.layoutKind ~= kind or frame.friendly ~= friendly or frame.pixel ~= pixel
        or frame._pad ~= pad or frame._barTex ~= barTex or frame._bStyle ~= bStyle then
        frame.scale, frame.width, frame.height, frame.pixel, frame.revision = scale, width, height, pixel, wfn.revision
        frame._pad, frame._barTex, frame._bStyle = pad, barTex, bStyle
        frame.spotX, frame.spotY, snap = nil, nil, true
        frame:SetScale(scale / worldScale)
        frame:SetSize(width, height)
        frame.health:ClearAllPoints()
        frame.health:SetPoint("TOPLEFT", frame, "TOPLEFT", pad, -pad)
        frame.health:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -pad, pad)
        frame.chromeWidth = width
        if bStyle == "classic" then wfn.LayoutRim(frame.rim, frame, width, height, pixel) end
        frame.health:SetStatusBarTexture(barTex)
        if frame.theme and frame.theme.targetOverlay then
            local bTex = frame.health.GetStatusBarTexture and frame.health:GetStatusBarTexture()
            frame.theme.targetOverlay:SetAllPoints(bTex or frame.health)
        end
        frame.chromeHeight = height
        frame.raid:SetSize(wfn.RAID_ICON_SIZE, wfn.RAID_ICON_SIZE)
        frame.topRoom = nil
    end
    frame.friendly, frame.layoutKind, frame.barTop = friendly, kind, barTop
    frame.point, frame.screenX = "TOP", x
    frame.goalX = (x - (WorldFrame:GetLeft() or 0) * worldScale) / scale
    local top = (WorldFrame:GetTop() or 0) * worldScale
    frame.requestedY = barTop and (barTop - top) / scale or 0
    positionTarget(frame, snap)
    return true
end

---------------------------------------------------------------------------------------------------
-- Motion: the target plate and the markers ease to their spot and fade in and out (2026-12-06)
---------------------------------------------------------------------------------------------------
-- One step from `value` towards `goal` (`k` from wfn.Ease); nil starts on the goal. Returns the value and whether
-- it still moves.
function E.Approach(value, goal, k, close)
    if value == nil or value == goal then return goal, false end
    value = value + (goal - value) * k
    if math.abs(goal - value) <= close then return goal, false end
    return value, true
end

-- Sets the drawn spot (drawX/drawY, frame units from the screen's top left) on whole pixels, only when it moved.
function E.Pin(region)
    local pixel = region.pixel or 1
    local x = math.floor(region.drawX / pixel + 0.5) * pixel
    local y = math.floor(region.drawY / pixel + 0.5) * pixel
    if region.spotX ~= x or region.spotY ~= y then
        region.spotX, region.spotY = x, y
        region:ClearAllPoints()
        region:SetPoint(region.point, WorldFrame, "TOPLEFT", x, y)
    end
end

-- One step of a plate or a marker: spot and alpha. True while it still moves.
function E.Step(region, k)
    local movesX, movesY, fades
    region.drawX, movesX = E.Approach(region.drawX, region.goalX, k, E.CLOSE)
    region.drawY, movesY = E.Approach(region.drawY, region.goalY, k, E.CLOSE)
    region.drawAlpha, fades = E.Approach(region.drawAlpha, region.alphaGoal or 1, k, E.ALPHA_CLOSE)
    if region:GetAlpha() ~= region.drawAlpha then region:SetAlpha(region.drawAlpha) end
    if region.drawX then E.Pin(region) end
    return movesX or movesY or fades
end

-- Runs from the driver while E.animating; clears it once nothing moves, so a still edge costs nothing more.
function E.Animate(delta)
    local k = wfn.Ease and wfn.Ease(delta) or 1
    local busy = false
    local frame = E.target
    if frame and frame:IsShown() then
        busy = E.Step(frame, k) or busy
        if frame.leaving and frame.drawAlpha == 0 then E.HideTarget(true) end
    end
    for _, marker in pairs(E.markers) do busy = E.Step(marker, k) or busy end
    for marker in pairs(E.fading) do
        busy = E.Step(marker, k) or busy
        if marker.drawAlpha == 0 then E.DropMarker(marker) end
    end
    E.animating = busy
end

-- What the plate shows, from the target; runs every frame while the plate is up, so health and cast move smoothly.
function E.FillTarget(now)
    local frame = E.target
    if not frame or not UnitExists("target") then return end
    local db = wfn.db
    local isPlayer = UnitIsPlayer and UnitIsPlayer("target") and true or false
    local class = isPlayer and UnitClass and select(2, UnitClass("target")) or nil
    local fighting = wfn.groupCombat or UnitAffectingCombat("player")
    local threat = fighting and UnitThreatSituation("player", "target") or nil
    local classification = UnitClassification("target")
    local guid = UnitGUID("target")
    if frame.guid ~= guid then frame.auraUnit = nil end
    frame.guid, frame.identityGUID, frame.identityName = guid, guid, UnitName("target")
    frame.infoFriendly, frame.kind = frame.friendly, isPlayer and "player" or "npc"
    frame.classification = classification
    frame.displayLevel, frame.playerLevel = UnitLevel("target"), UnitLevel("player")
    local boss = classification == "worldboss" or (frame.displayLevel and frame.displayLevel < 0)
    local elite = classification == "elite" or classification == "rareelite" or classification == "rare" or boss
    local profile = wfn.Data and wfn.Data.GetProfile and wfn.Data.GetProfile(wfn.db)
    local bStyle = (profile and profile.style and profile.style.borderStyle) or "classic"
    local barTex = (profile and profile.style and profile.style.barTexture) or db.barTexture
    if frame._bStyle ~= bStyle or frame._barTex ~= barTex or frame.revision ~= wfn.revision
        or frame.layoutKind ~= frame.kind then
        E.PlaceTarget(frame.screenX, frame.scale, frame.barTop, true)
    end
    if bStyle == "classic" then wfn.StyleRim(frame.rim, true, frame.friendly) end
    -- Health as on the plates (2026-12-06): a loss drains smoothly through the plates' own drain (wfn.SetHealth),
    -- a gain or a new range is drawn at once.
    local maxHealth = UnitHealthMax("target") or 0
    local high = maxHealth > 0 and maxHealth or 1
    if frame.low ~= 0 or frame.high ~= high then
        frame.low, frame.high, frame.value = 0, high, nil
        frame.health:SetMinMaxValues(0, high)
        if wfn.ResetHealth then wfn.ResetHealth(frame) end
    end
    local value = UnitHealth("target") or 0
    if value ~= frame.value then
        if wfn.SetHealth then
            wfn.SetHealth(frame, value)
        else
            frame.value = value
            frame.health:SetValue(value)
        end
    end
    local casting = wfn.DrawCast(frame, "target", frame.friendly, now)
    frame.castShown = not not casting
    local reaction = db.nameReactionColour and not isPlayer and UnitReaction("target", "player") == 4
        and E.neutralName or nil
    wfn.SyncName(frame, frame.identityName or "", casting, class, false, reaction)
    local r, g, b
    if wfn.Theme and wfn.Theme.ResolveHealthColor then
        local engaged = fighting and (casting or (wfn.Engaged and wfn.Engaged(frame, "target", threat, value, high))
            or UnitAffectingCombat("target"))
        r, g, b = E.TargetColour(db)
        r, g, b = wfn.Theme.ResolveHealthColor(frame, "target", r, g, b, frame.friendly, isPlayer, class,
            threat, boss, elite, frame.displayLevel, frame.playerLevel, engaged)
        if r == 1 and g == 0 and b == 0 then r, g, b = 0.82, 0.07, 0.05 end
    else
        r, g, b = E.BarColour(db)
    end
    if frame._er ~= r or frame._eg ~= g or frame._eb ~= b then
        frame._er, frame._eg, frame._eb = r, g, b
        frame.health:SetStatusBarColor(r, g, b)
    end
    local mark = GetRaidTargetIndex("target")
    if mark and SetRaidTargetIconTexture then
        if frame.mark ~= mark then
            frame.mark = mark
            SetRaidTargetIconTexture(frame.raid, mark)
        end
        frame.raid:Show()
    else
        frame.mark = nil
        frame.raid:Hide()
    end
    frame.eliteShown = db.showEliteDragon and elite or false
    local above, onBar = frame.auraAbove, frame.aurasOnBar
    wfn.SyncAuras(frame, "target", guid, now)
    if wfn.Theme and wfn.Theme.UpdatePlate then
        wfn.Theme.UpdatePlate(frame, "target", frame.friendly, isPlayer, true, false, now, 0, high, value, class, boss, elite)
    elseif wfn.DrawBoxes then
        wfn.DrawBoxes(frame, nil, "target", true, frame.friendly, now)
    end
    if above ~= frame.auraAbove or onBar ~= frame.aurasOnBar or not frame.topRoom
        or frame.roomUnder ~= frame.nameUnder then
        frame.roomUnder = frame.nameUnder
        local barTop = frame:GetTop()
        local nameTop = frame.name:IsShown() and frame.name:GetTop()
        local size = frame.nameSize or (frame.friendly and db.nameSizeFriend or db.nameSizeEnemy) or 12
        local nameRoom = nameTop and barTop and (nameTop - barTop) or (size + 4 + (db.nameLift or 0))
        if frame.aurasOnBar or frame.nameUnder then nameRoom = 0 end
        frame.topRoom = math.max(0, nameRoom) + math.max(0, frame.auraAbove or 0)
        positionTarget(frame)
    end
end

-- Up and not fading out.
function E.TargetUp()
    local frame = E.target
    return frame and frame:IsShown() and not frame.leaving or false
end

function E.FindCombatTextAnchor(guid, name)
    local db = wfn.db
    if not db then return end
    if db.edgeTarget and E.TargetUp() then
        local frame = E.target
        local targetGUID = UnitGUID("target")
        if targetGUID and frame.identityGUID == targetGUID
            and (guid == targetGUID or not guid and name == frame.identityName) then
            return frame
        end
    end
    if db.edgeMarkers then
        local marker = E.markers[guid] or E.markers[name]
        if marker and marker:IsShown() then return marker end
    end
end

-- Both at once, for the look that brings the plate up. In place of the real plate (`fade` false) it stands on its
-- spot at full alpha at once: it takes over where the real one was, so nothing blinks. Elsewhere (the middle of the
-- edge) it fades in. A plate still fading out comes back from where it is.
function E.DrawTarget(now, x, scale, barTop, fade)
    local fresh = not (E.target and E.target:IsShown())
    if not E.PlaceTarget(x, scale, barTop, fresh or not fade) then return end
    local frame = E.target
    local full = wfn.db.targetAlpha or 1
    frame.leaving, frame.alphaGoal = nil, full
    if fresh then
        frame.drawAlpha = fade and 0 or full
    elseif not fade then
        frame.drawAlpha = full
    end
    frame:SetAlpha(frame.drawAlpha)
    if frame.drawAlpha ~= full then E.animating = true end
    frame.auraUnit = nil
    E.FillTarget(now)
    frame:Show()
end

-- Fades the plate out (its data stands still meanwhile); `instant` hides it at once: a new target (the plate would
-- show the new target's data) or the real plate back on the same spot.
function E.HideTarget(instant)
    local frame = E.target
    if not frame or not frame:IsShown() then return end
    if not instant then
        if not frame.leaving then
            frame.leaving, frame.alphaGoal, E.animating = true, 0, true
            frame.cast:Hide()
        end
        return
    end
    frame:Hide()
    frame.leaving, frame.drawX, frame.drawY, frame.value, frame.fullName, frame._er = nil, nil, nil, nil, nil, nil
    if wfn.Theme and wfn.Theme.ClearView then wfn.Theme.ClearView(frame) end
    if wfn.ResetHealth then wfn.ResetHealth(frame) end
end

---------------------------------------------------------------------------------------------------
-- Markers of pack plates that went over the edge (combat only)
---------------------------------------------------------------------------------------------------
function E.BuildMarker()
    local marker = CreateFrame("Frame", nil, WorldFrame)
    marker.combatTextEdge = true
    marker:SetFrameStrata("LOW")
    marker:EnableMouse(false)
    marker:SetSize(120, 14)
    marker.arrow = marker:CreateTexture(nil, "OVERLAY")
    marker.arrow:SetTexture(E.ARROW)
    marker.arrow:SetSize(12, 12)
    marker.arrow:SetPoint("LEFT", marker, "LEFT", 0, 0)
    marker.raid = marker:CreateTexture(nil, "OVERLAY")
    marker.raid:SetSize(12, 12)
    marker.raid:SetPoint("LEFT", marker.arrow, "RIGHT", 1, 0)
    marker.text = marker:CreateFontString(nil, "OVERLAY")
    marker.text:SetFont(STANDARD_TEXT_FONT or [[Fonts\FRIZQT__.TTF]], 11, "OUTLINE")
    marker.text:SetPoint("LEFT", marker.raid, "RIGHT", 2, 0)
    marker.text:SetTextColor(1, 0.3, 0.25)
    marker.text:SetWordWrap(false)
    marker:Hide()
    return marker
end

-- One snapshot per shown hostile plate: where it was this look, to tell where a vanished one went.
local function snapshot(view, entry)
    entry.guid = view.identityGUID
    entry.name = view.identityName or (view.nativeName and view.nativeName:GetText()) or "?"
    entry.r, entry.g, entry.b = view.r, view.g, view.b
    local x = view:GetCenter()
    entry.x = x and x * view:GetEffectiveScale() or nil
    entry.top = E.DrawnTop(view)
    entry.raid = view.raid and view.raid:IsShown() and view.raid:GetTexture() or nil
    if entry.raid then
        local coords = entry.coords or {}
        coords[1], coords[2], coords[3], coords[4], coords[5], coords[6], coords[7], coords[8] = view.raid:GetTexCoord()
        entry.coords = coords
    end
    return entry
end

local function hostile(view)
    local native = view.nativeHealth
    if not native then return false end
    local r, g = native:GetStatusBarColor()
    return r > 0.9 and g < 0.1
end

-- A marker that goes fades out (E.fading) and only then returns to the pool (E.DropMarker); the others close up.
function E.ForgetMarker(key)
    local marker = E.markers[key]
    if not marker then return end
    E.markers[key] = nil
    E.markersDirty = true
    if marker:IsShown() then
        marker.leaving, marker.alphaGoal = true, 0
        E.fading[marker], E.animating = true, true
    else
        E.DropMarker(marker)
    end
end

function E.DropMarker(marker)
    marker:Hide()
    marker.leaving, marker.drawX, marker.drawY, marker.drawAlpha = nil, nil, nil, nil
    E.fading[marker] = nil
    E.pool[#E.pool + 1] = marker
end

function E.AddMarker(key, entry, now)
    local marker = E.markers[key]
    if not marker then
        local count = 0
        for _ in pairs(E.markers) do count = count + 1 end
        if count >= E.MAX_MARKERS then return end
        marker = table.remove(E.pool) or E.BuildMarker()
        E.markers[key] = marker
        -- New: fades in on its first spot (E.LayoutMarkers).
        marker.point, marker.drawAlpha, marker.alphaGoal = "TOPLEFT", 0, 1
        marker:SetAlpha(0)
    end
    E.markersDirty = true
    marker.until_, marker.x = now + E.MARKER_LIFE, entry.x
    marker.identityGUID, marker.identityName = entry.guid, entry.name
    marker.text:SetFont(wfn.Font(wfn.db.nameFont), 11, "OUTLINE")
    marker.text:SetText(entry.name)
    marker.text:SetTextColor(entry.r or 1, entry.g or 0.3, entry.b or 0.25)
    if entry.raid then
        marker.raid:SetTexture(entry.raid)
        marker.raid:SetTexCoord(unpack(entry.coords))
        marker.raid:Show()
        marker.raid:SetWidth(12)
    else
        marker.raid:Hide()
        marker.raid:SetWidth(1)
    end
end

local function byX(a, b) return (a.x or 0) < (b.x or 0) end

-- Markers along the top edge, left to right; a marker too close to the previous one drops a row. Laid out only
-- when the set changed: they do not move on their own. A new marker starts on its spot, the others ease to theirs.
function E.LayoutMarkers(now, snapTextRoom)
    for key, marker in pairs(E.markers) do
        if now > marker.until_ then E.ForgetMarker(key) end
    end
    if not E.markersDirty then return end
    E.markersDirty = nil
    local list = E.list
    for i = #list, 1, -1 do list[i] = nil end
    for _, marker in pairs(E.markers) do list[#list + 1] = marker end
    table.sort(list, byX)
    local worldScale = WorldFrame:GetEffectiveScale()
    local left = (WorldFrame:GetLeft() or 0) * worldScale
    local row, lastRight = 0, nil
    local pixel = pixelSize(worldScale)
    for _, marker in ipairs(list) do
        local width = 16 + (marker.raid:IsShown() and 13 or 0) + (marker.text:GetStringWidth() or 60)
        marker:SetWidth(width)
        local x = ((marker.x or 0) - left) / worldScale - width / 2
        if lastRight and x < lastRight + 4 then row = row + 1 else row = 0 end
        lastRight = x + width
        marker.pixel, marker.goalX = pixel, x
        marker.goalY = -(E.MARGIN + (E.markerTextRoom or 0)) / worldScale - row * 15
        if not marker.drawX then marker.drawX, marker.drawY = x, marker.goalY end
        if snapTextRoom then marker.drawY = math.min(marker.drawY, marker.goalY) end
        E.Pin(marker)
        marker:Show()
        E.animating = true
    end
    E.registerDeaths(#list > 0)
end

-- Room is in screen pixels, above the bar or the marker. Release it when the last hit fades.
function E.SetCombatTextRoom(targetRoom, markerRoom)
    if (E.targetTextRoom or 0) ~= targetRoom then
        E.targetTextRoom = targetRoom
        if E.TargetUp() then positionTarget(E.target) end
    end
    if (E.markerTextRoom or 0) ~= markerRoom then
        local growing = markerRoom > (E.markerTextRoom or 0)
        E.markerTextRoom = markerRoom
        E.markersDirty = true
        if next(E.markers) then E.LayoutMarkers(GetTime(), growing) end
    end
end

-- A mob that died at the edge leaves no marker: UNIT_DIED from the combat log drops it (by GUID or name).
E.events = CreateFrame("Frame")
E.events:SetScript("OnEvent", function(_, _, _, subEvent, _, _, _, guid, name)
    if subEvent ~= "UNIT_DIED" then return end
    if guid then E.ForgetMarker(guid) end
    if name then E.ForgetMarker(name) end
end)
function E.registerDeaths(on)
    if on == E.listening then return end
    E.listening = on
    if on then E.events:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED") else E.events:UnregisterEvent("COMBAT_LOG_EVENT_UNFILTERED") end
end

function E.ClearMarkers()
    for key in pairs(E.markers) do E.ForgetMarker(key) end
    E.registerDeaths(false)
end

---------------------------------------------------------------------------------------------------
-- Looks at the plates
---------------------------------------------------------------------------------------------------
-- The target plate, every frame. For a top exit, ours takes over the real bar's last spot and stays until the
-- real one has been back for LEAVE seconds (the client may blink it at the edge).
function E.TickTarget(now, top)
    local db, last = wfn.db, E.last
    local guid = db.edgeTarget and UnitGUID("target") or nil
    -- Friendly targets (players and NPCs) get no plate of ours (the user's choice, 2026-12-01).
    if guid and UnitIsFriend("player", "target") then guid = nil end
    local view = wfn.targetView
    -- The scan looks every 0.05 s, this every frame: right after a target change wfn.targetView is still the old
    -- target's plate. Taken for the new target, its spot was remembered as the new one's, so a new target whose
    -- plate was over the edge got ours only after the player turned (2026-12-02). Not until the scan looked for it.
    local scanned = wfn.targetScanGUID
    if view and scanned ~= nil and scanned ~= (UnitGUID("target") or false) then view = nil end
    -- Up and not fading out; a plate fading out is brought back by DrawTarget.
    local shown = E.TargetUp()
    -- Where the player faced when this target was picked (for a target whose plate was never seen).
    if guid ~= E.pickedGUID then
        E.pickedGUID, E.pickedFacing, E.pickedAt = guid, GetPlayerFacing and GetPlayerFacing() or nil, now
        -- A new target starts without ours: the old one belonged to the previous target (at once, also one fading
        -- out: it would show the new target's data).
        E.HideTarget(true)
        shown = false
    end
    if guid and view and view:IsShown() then
        local x = view:GetCenter()
        last.guid, last.top, last.scale = guid, E.DrawnTop(view), view:GetEffectiveScale()
        -- The scale of the plate frame itself (without the target, distance and list scaling of the view).
        E.plateScale = view.plate and view.plate:GetEffectiveScale() or last.scale / (view.drawScale or 1)
        last.x = x and x * last.scale or last.x
        local barTop = view:GetTop()
        last.barTop = barTop and barTop * last.scale or nil
        last.facing = GetPlayerFacing and GetPlayerFacing() or nil
        last.goneSince = nil
        -- The client's bar colour and the drawn health, for ours when the plate goes (E.TargetColour, CarryHealth).
        if view.nativeHealth then last.r, last.g, last.b = view.nativeHealth:GetStatusBarColor() end
        last.shownValue, last.value, last.low, last.high = view.shownValue, view.value, view.low, view.high
        if shown then
            if not last.backSince then
                last.backSince = now
                -- The real bar drains on from ours.
                if wfn.CarryHealth then wfn.CarryHealth(view, E.target) end
            end
            -- Back on our spot: ours stays LEAVE (the client may blink it) and goes at once, both stand there.
            -- Back elsewhere (ours was in the middle): ours fades out now.
            if math.abs((E.target.screenX or last.x) - last.x) > E.SAME_SPOT then
                E.HideTarget()
            elseif now - last.backSince >= E.LEAVE then
                E.HideTarget(true)
            end
        end
        return view
    end
    last.backSince = nil
    if guid and last.guid == guid and last.x and not UnitIsDeadOrGhost("target") then
        local turned = E.TurnedSince(last.facing)
        local nearTop = last.top and last.top > top - E.NEAR
        if nearTop and not turned then
            local scale = WorldFrame:GetEffectiveScale()
            local left = (WorldFrame:GetLeft() or 0) * scale
            local right = left + WorldFrame:GetWidth() * scale
            nearTop = last.x > left + E.NEAR and last.x < right - E.NEAR
        end
        -- Orbiting the camera leaves player facing unchanged. Use sustained plate loss from scans for this
        -- target, and wait if the scanner still sees possible matches.
        local missing = (scanned == nil or scanned == guid) and (wfn.targetMatches or 0) == 0
        last.goneSince = missing and (last.goneSince or now) or nil
        local useAnchor = turned or (not nearTop and last.goneSince and now - last.goneSince >= E.UNSEEN_WAIT)
        if not (nearTop or useAnchor) then
            E.HideTarget()
            return
        end
        local x, barTop = last.x, last.barTop
        if useAnchor then x, barTop = E.TurnedSpot() end
        if shown then
            -- When the spot changes, the bar eases to it (E.Animate).
            E.PlaceTarget(x, E.TargetScale(), barTop)
        else
            E.DrawTarget(now, x, E.TargetScale(), barTop, useAnchor)
            if E.TargetUp() and wfn.CarryHealth then wfn.CarryHealth(E.target, last) end
        end
        return
    end
    if guid ~= last.guid then
        last.guid, last.top, last.x, last.goneSince, last.r, last.shownValue = nil, nil, nil, nil, nil, nil
    end
    -- Picked while its plate was already over the edge (a tall mob targeted with its head off screen) or never on
    -- screen at all: no spot to keep, ours stands in the middle of the top edge, at any distance and whichever way
    -- the player faces (the user's choices, 2026-12-01). Not before UNSEEN_WAIT (the scan finds a new target's
    -- plate a moment later), and only after the scan has looked for this target.
    -- Plates with the target's name on screen (a pack of namesakes): until 2026-12-02 ours waited for a turn, and
    -- in a pack of wolves that was a long delay. The real target plate is the bright one (alpha 1), so the scan
    -- counts it in wfn.targetMatches. Only a bright namesake stamped with another wolf's GUID can be the real plate
    -- unrecognised: the scan does not take it for TARGET_SETTLE after the change; with one on screen ours waits
    -- SETTLE_WAIT, with dim namesakes only (other wolves) just UNSEEN_WAIT.
    if guid and last.guid == nil and not UnitIsDeadOrGhost("target") then
        local waited = now - (E.pickedAt or now)
        local ready = shown or (waited >= E.UNSEEN_WAIT and (scanned == nil or scanned == guid))
        -- Bright plates with the target's name the scan could not tell apart (two or more: one is likely the real one).
        local bright = (scanned == nil or scanned == guid) and (wfn.targetMatches or 0) or 0
        local namesakes, suspects = 0, 0
        if ready and not E.TurnedSince(E.pickedFacing) then
            namesakes, suspects = E.NameOnScreen(UnitName("target"), guid)
        end
        if namesakes > 0 and ((not shown and suspects > 0 and waited < E.SETTLE_WAIT) or bright > 0) then
            ready = false
        end
        if not ready then
            E.HideTarget()
            return
        end
        local scale = E.TargetScale()
        local tx, ty = E.TurnedSpot()
        if shown then
            E.PlaceTarget(tx, scale, ty)
        else
            -- Never seen: nothing to take over, it fades in.
            E.DrawTarget(now, tx, scale, ty, true)
        end
        return
    end
    -- Dead or no eligible target: ours fades out.
    E.HideTarget()
end

-- Our plate is always target size (the user's choice, 2026-12-01): the plate frame's scale times "Target scale",
-- as UpdatePerspective enlarges a target, whatever the real plate had last (smaller in a crowd's list or far away).
function E.TargetScale()
    return (E.plateScale or WorldFrame:GetEffectiveScale()) * (wfn.db and wfn.db.targetScale or 1)
end

-- Middle of the screen width in screen px.
function E.MiddleX()
    -- With the plates' horizontal offset ("Offset X"), as a real plate would stand.
    local offset = wfn.db and wfn.db.plateOffsetX or 0
    return ((WorldFrame:GetLeft() or 0) + WorldFrame:GetWidth() / 2 + offset) * WorldFrame:GetEffectiveScale()
end

---------------------------------------------------------------------------------------------------
-- Edit Mode Anchor & Preview for Turned / Off-Screen Target Plate
---------------------------------------------------------------------------------------------------
function E.EnsureAnchor()
    if E.anchor then return E.anchor end
    local anchor = CreateFrame("Frame", "ForeverStockUINameplateEdgeAnchor", UIParent)
    anchor:SetSize(186, 17)
    anchor:SetPoint("TOP", UIParent, "TOP", 0, -24)
    anchor:SetFrameStrata("LOW")
    anchor:EnableMouse(false)

    local preview = CreateFrame("StatusBar", nil, anchor)
    preview:SetAllPoints(anchor)
    preview:SetMinMaxValues(0, 100)
    preview:SetValue(72)
    preview:SetStatusBarTexture([[Interface\Buttons\WHITE8X8]])
    preview:SetStatusBarColor(0.82, 0.07, 0.05)

    local pBg = preview:CreateTexture(nil, "BACKGROUND")
    pBg:SetAllPoints(preview)
    pBg:SetTexture([[Interface\Buttons\WHITE8X8]])
    pBg:SetVertexColor(0.17, 0.17, 0.17, 0.92)

    local pBorder = preview:CreateTexture(nil, "BORDER")
    pBorder:SetTexture([[Interface\Buttons\WHITE8X8]])
    pBorder:SetVertexColor(0.68, 0.56, 0.36, 1)
    pBorder:SetPoint("TOPLEFT", preview, "TOPLEFT", -1.5, 1.5)
    pBorder:SetPoint("BOTTOMRIGHT", preview, "BOTTOMRIGHT", 1.5, -1.5)

    local pName = preview:CreateFontString(nil, "OVERLAY")
    pName:SetFont(STANDARD_TEXT_FONT or [[Fonts\FRIZQT__.TTF]], 12, "OUTLINE")
    pName:SetPoint("LEFT", preview, "LEFT", 4, 0)
    pName:SetText(L("Цель за экраном", "Off-screen Target"))

    local pHp = preview:CreateFontString(nil, "OVERLAY")
    pHp:SetFont(STANDARD_TEXT_FONT or [[Fonts\FRIZQT__.TTF]], 12, "OUTLINE")
    pHp:SetPoint("RIGHT", preview, "RIGHT", -4, 0)
    pHp:SetText("72%")

    preview:Hide()
    anchor.preview = preview
    anchor.previewBorder = pBorder
    E.anchor = anchor
    return anchor
end

function E.SetEditPreview(on)
    local anchor = E.EnsureAnchor()
    local tw, th
    if wfn.Theme and wfn.Theme.GetUnitSize then tw, th = wfn.Theme.GetUnitSize(false, false) end
    anchor:SetSize(tw or 186, th or 17)
    local enabled = not wfn.db or wfn.db.edgeTarget ~= false
    if on and enabled then
        local profile = wfn.Data and wfn.Data.GetProfile and wfn.Data.GetProfile(wfn.db)
        local barTex = (profile and profile.style and profile.style.barTexture) or [[Interface\Buttons\WHITE8X8]]
        anchor.preview:SetStatusBarTexture(barTex)
        anchor.preview:Show()
    else
        anchor.preview:Hide()
    end
end

function E.TurnedSpot()
    local anchor = E.anchor
    if anchor and anchor.GetCenter and anchor.GetTop and anchor.GetEffectiveScale then
        local cx = anchor:GetCenter()
        local topY = anchor:GetTop()
        local ascale = anchor:GetEffectiveScale()
        if cx and topY and ascale and ascale > 0 then
            return cx * ascale, topY * ascale
        end
    end
    return E.MiddleX(), nil
end

function E.InitEditAnchor()
    local anchor = E.EnsureAnchor()
    if ui.RegisterEditFrame then
        ui.RegisterEditFrame(anchor, L("Неймплейт цели (край)", "Edge Target Plate"), "nameplates")
    end
    if ui.EditMode and ui.EditMode.SetEntryHidden and wfn.db and wfn.db.edgeTarget == false then
        ui.EditMode.SetEntryHidden("ForeverStockUINameplateEdgeAnchor", true)
    end
    if ForeverStockUIEditMode and ForeverStockUIEditMode.HookScript and not E.editHooked then
        E.editHooked = true
        ForeverStockUIEditMode:HookScript("OnShow", function() E.SetEditPreview(true) end)
        ForeverStockUIEditMode:HookScript("OnHide", function() E.SetEditPreview(false) end)
    end
end

local editInit = CreateFrame("Frame")
editInit:RegisterEvent("PLAYER_LOGIN")
editInit:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_LOGIN")
    E.InitEditAnchor()
end)

-- How many shown plates carry this name (the target may be on screen after all), and how many of them are bright
-- (alpha 1, as the target's) but stamped with another unit's GUID: those the scan does not take as the target for
-- TARGET_SETTLE after the change, though one may be the real target plate.
function E.NameOnScreen(name, guid)
    local count, suspects = 0, 0
    if not name then return count, suspects end
    for _, view in pairs(wfn.visiblePlates or {}) do
        if view:IsShown() and view.nativeName and view.nativeName:GetText() == name then
            count = count + 1
            local plate, stamp = view.plate, view.identityGUID
            if plate and stamp and stamp ~= guid and plate:GetAlpha() == 1 then suspects = suspects + 1 end
        end
    end
    return count, suspects
end

-- True when the player turned more than TURN radians since `facing` (nil: unknown, not turned).
function E.TurnedSince(facing)
    local now = GetPlayerFacing and GetPlayerFacing()
    if not (now and facing) then return false end
    local turn = math.abs(now - facing)
    if turn > math.pi then turn = 2 * math.pi - turn end
    return turn > E.TURN
end

-- The pack: hostile plates in combat; the target has its own plate. Only plates near the edge are remembered.
function E.TickMarkers(now, top, targetView)
    local db = wfn.db
    local seen, before = E.before, E.seen
    E.seen, E.before = seen, before
    for key in pairs(seen) do seen[key] = nil end
    if db.edgeMarkers and (wfn.groupCombat or UnitAffectingCombat("player")) then
        local near = top - E.NEAR
        for _, plateView in pairs(wfn.visiblePlates or {}) do
            if plateView.infoActive and plateView ~= targetView and plateView:IsShown() then
                local key = plateView.identityGUID or plateView.identityName
                if key then
                    if E.markers[key] then E.ForgetMarker(key) end
                    local drawn = E.DrawnTop(plateView)
                    if drawn and drawn > near and hostile(plateView) then seen[key] = snapshot(plateView, before[key] or {}) end
                end
            end
        end
        for key, entry in pairs(before) do
            if not seen[key] and entry.x then E.AddMarker(key, entry, now) end
        end
    elseif next(E.markers) then
        E.ClearMarkers()
    end
    for key in pairs(before) do if not seen[key] then before[key] = nil end end
    if next(E.markers) then E.LayoutMarkers(now) else E.registerDeaths(false) end
end

-- One look: the target always, the pack unless markers = false (the driver looks at it less often).
function E.Tick(now, markers)
    local db = wfn.db
    local top = screenTop()
    if not db or not top or top <= 0 then return end
    local view = E.TickTarget(now, top)
    if markers ~= false then E.TickMarkers(now, top, view or wfn.targetView) end
end

E.driver = CreateFrame("Frame")
E.driver:SetScript("OnUpdate", function(_, delta)
    if not wfn.active then return end
    local now = GetTime()
    -- While our target plate is up, health and cast follow every frame (not while it fades out: its data stands).
    if E.TargetUp() then E.FillTarget(now) end
    E.markerElapsed = E.markerElapsed + delta
    local markers = E.markerElapsed >= E.MARKER_STEP
    if markers then E.markerElapsed = 0 end
    E.Tick(now, markers)
    -- Moves and fades, only while something moves.
    if E.animating then E.Animate(delta) end
end)
E.driver:RegisterEvent("PLAYER_REGEN_ENABLED")
E.driver:SetScript("OnEvent", function() E.ClearMarkers() end)
