-- Plates over the top edge of the screen (2026-12-01). The 3.3.5 client hides a nameplate as soon as the point
-- over the unit's head leaves the top of the screen (/wfn edge: the plate frame was clamped on screen and was
-- hidden all the same), and it has no CVar to keep it. So:
--  * the target gets its own plate pinned under the top edge, where its plate was last seen, filled from the
--    "target" unit (health, name, raid mark, cast); it goes as soon as the client shows the real plate again,
--    the target changes or dies (edgeTarget);
--  * in combat, hostile plates that vanished at the top edge leave a marker there (arrow, raid mark, name) for a
--    few seconds: without a unit token there is no live data for them (edgeMarkers).
-- Nothing here is protected or clickable; the scan of ForeverUI_Nameplates.lua is only read (wfn.targetView,
-- wfn.visiblePlates).
local _, ui = ...
local wfn = ui.wfn
local function L(russian, english) return ui.russian and russian or english end

local E = {
    MARKER_STEP = 0.2,  -- seconds between two looks at the pack (markers); the target is looked at every frame
    APPEAR = 0,         -- ours comes up in the frame the real plate goes: it stands where the real one stood
    LEAVE = 0.15,       -- and goes only after the real one is back this long (the client may blink it at the edge)
    -- A target without any plate this long after it was picked counts as over the edge: two scans of the plates
    -- (0.05 s each; the client may light the new target's plate a scan late). Was 0.3 s, a visible delay (2026-12-02).
    UNSEEN_WAIT = 0.12,
    SETTLE_WAIT = 0.4,  -- with namesake plates on screen: the scan's TARGET_SETTLE (0.3 s) and two scans more
    NEAR = 80,          -- a plate last seen this close (screen px) to the top edge went over it
    MARGIN = 2,         -- the pinned plate stays this far under the edge
    TURN = 0.35,        -- radians of turning after which the pinned plate moves to the middle of the edge
    MARKER_LIFE = 6,    -- seconds a marker stays without news
    MAX_MARKERS = 6,
    markerElapsed = 0, last = {}, seen = {}, before = {}, markers = {}, pool = {}, list = {},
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
    frame:SetFrameStrata("LOW")
    frame:EnableMouse(false)
    frame:Hide()
    local health = CreateFrame("StatusBar", nil, frame)
    health:SetAllPoints(frame)
    health:SetMinMaxValues(0, 1)
    local top = CreateFrame("Frame", nil, frame)
    top:SetAllPoints(frame)
    top:SetFrameLevel(health:GetFrameLevel() + 2)
    frame.health, frame.top = health, top
    frame.rim = wfn.MakeRim(top, health, "bar")
    frame.name = top:CreateFontString(nil, "OVERLAY")
    frame.name:SetWordWrap(false)
    frame.raid = top:CreateTexture(nil, "OVERLAY")
    frame.raid:SetTexture(E.RAID)
    frame.raid:SetPoint("RIGHT", frame, "LEFT", -3, 0)
    -- The plates' boxes (level and the boxes of other addons), drawn by wfn.DrawBoxes as on a plate.
    frame.boxRow = CreateFrame("Frame", nil, top)
    frame.boxRow:SetAllPoints(frame)
    frame.boxRow:SetFrameLevel(top:GetFrameLevel() + 1)
    frame.boxes = {}
    frame.cast = wfn.MakeCast(frame)
    -- Debuffs of the target under the bar (under the cast while it runs); slots are made as needed.
    frame.debuffRow = CreateFrame("Frame", nil, frame)
    frame.debuffRow:SetSize(1, 1)
    frame.debuffs = {}
    E.target = frame
    return frame
end

-- Bar colour as the client paints plates: hostile red, neutral yellow, friendly green, players in class colours
-- when those are on, a mob tapped by someone else grey.
function E.TargetColour(db)
    local unit = "target"
    if UnitIsTapped(unit) and not UnitIsTappedByPlayer(unit) then return 0.5, 0.5, 0.5 end
    local friendly = UnitIsFriend("player", unit)
    if UnitIsPlayer(unit) and ((friendly and db.classColourFriend) or (not friendly and db.classColourEnemy)) then
        local _, class = UnitClass(unit)
        local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
        if c then return c.r, c.g, c.b end
    end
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

-- The name as the plates draw it (StyleName in ForeverUI_Nameplates.lua): font, size, outline (soft and softer
-- are shadows), alignment, the 30% spill past the bar towards the side the text grows to, `nameX` and `nameLift`.
-- Standing on the bar's top edge, or under the cast while one runs with "Name position: under the cast".
E.NAME_SPILL, E.NAME_INSET = 0.3, 2
function E.StyleName(frame, db, size, width)
    local name, outline = frame.name, db.nameOutline
    name:SetFont(wfn.Font(db.nameFont), size, outline == "thick" and "THICKOUTLINE" or outline == "thin" and "OUTLINE" or "")
    name:SetHeight(size + 4)
    name:SetJustifyH((db.nameAlign or "center"):upper())
    name:SetShadowColor(0, 0, 0, outline == "softer" and 0.6 or 0.95)
    name:SetShadowOffset(1, -1)
    local spill, align = math.floor(width * E.NAME_SPILL + 0.5), db.nameAlign
    local leftOut = align == "left" and 0 or align == "right" and spill or math.floor(spill / 2)
    frame.nameLeft = E.NAME_INSET + (db.nameX or 0) - leftOut
    frame.nameRight = -E.NAME_INSET + (db.nameX or 0) + spill - leftOut
    frame.namePlaced = nil
end

function E.PlaceName(frame, db, under)
    local place = under and "under" or "above"
    if frame.namePlaced == place then return end
    frame.namePlaced = place
    local name, lift = frame.name, db.nameLift or 0
    name:ClearAllPoints()
    if under then
        local down = -(db.castY or 0) - (frame.cast.height or 0) - lift
        name:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", frame.nameLeft, down)
        name:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", frame.nameRight, down)
    else
        name:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", frame.nameLeft, lift)
        name:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", frame.nameRight, lift)
    end
end

-- Name colour: class colour for players with "Name colour: class", the reaction colour for neutral NPCs with
-- "NPC names by reaction", otherwise "Name text colour".
function E.NameColour(db)
    if UnitIsPlayer("target") and db.nameColour == "class" then
        local _, class = UnitClass("target")
        local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
        if c then return c.r, c.g, c.b end
    end
    if not UnitIsPlayer("target") and db.nameReactionColour and UnitReaction("target", "player") == 4 then
        return 1, 1, 0
    end
    local tint = db.nameTextColour or { 1, 1, 1 }
    return tint[1], tint[2], tint[3]
end

-- Size, look and spot of the plate (x: horizontal centre in screen px, scale: the effective scale the plate had,
-- so the size matches). Only what changed is touched: the spot is snapped to whole pixels and set again only
-- when it moves, so the plate never shimmers.
function E.PlaceTarget(x, scale, barTop)
    local db = wfn.db
    local frame = E.target or E.BuildTarget()
    local worldScale = WorldFrame:GetEffectiveScale()
    if worldScale <= 0 or not scale or scale <= 0 then
        frame:Hide()
        return false
    end
    local friendly = UnitIsFriend("player", "target") and true or false
    local width = friendly and db.widthFriend or db.widthEnemy
    local height = friendly and db.heightFriend or db.heightEnemy
    local pixel = pixelSize(scale)
    local nameSize = friendly and db.nameSizeFriend or db.nameSizeEnemy
    if frame.scale ~= scale or frame.width ~= width or frame.height ~= height or frame.revision ~= wfn.revision then
        frame.scale, frame.width, frame.height, frame.pixel, frame.revision = scale, width, height, pixel, wfn.revision
        frame.spotX, frame.spotY = nil, nil
        frame:SetScale(scale / worldScale)
        frame:SetSize(width, height)
        frame.chromeWidth = width
        wfn.LayoutRim(frame.rim, frame, width, height, pixel)
        frame.health:SetStatusBarTexture(db.barTexture)
        frame.chromeHeight = height
        frame.raid:SetSize(height + 4, height + 4)
        E.StyleName(frame, db, nameSize, width)
    end
    frame.friendly = friendly
    -- Pinned under the edge: the name (and its gap) over the bar must stay on screen too. Offsets are in the
    -- frame's own units, so screen px are divided by its effective scale.
    local left = (WorldFrame:GetLeft() or 0) * worldScale
    local spotX = math.floor((x - left) / scale / pixel + 0.5) * pixel
    -- The bar stands where the real bar stood last (it was clamped under the edge there, auras included), never
    -- higher than the name allows.
    local top = (WorldFrame:GetTop() or 0) * worldScale
    local highest = top - E.MARGIN - (nameSize + 2 + (db.nameLift or 0)) * scale
    local bar = barTop and math.min(barTop, highest) or highest
    local spotY = math.floor((bar - top) / scale / pixel + 0.5) * pixel
    if frame.spotX ~= spotX or frame.spotY ~= spotY then
        frame.spotX, frame.spotY = spotX, spotY
        frame:ClearAllPoints()
        frame:SetPoint("TOP", WorldFrame, "TOPLEFT", spotX, spotY)
    end
    return true
end

-- What the plate shows, from the target; runs every frame while the plate is up, so health and cast move smoothly.
function E.FillTarget(now)
    local frame = E.target
    if not frame or not UnitExists("target") then return end
    local db = wfn.db
    wfn.StyleRim(frame.rim, true, frame.friendly)
    local maxHealth = UnitHealthMax("target") or 0
    frame.health:SetMinMaxValues(0, maxHealth > 0 and maxHealth or 1)
    frame.health:SetValue(UnitHealth("target") or 0)
    frame.health:SetStatusBarColor(E.BarColour(db))
    local cut = wfn.CutLetters and wfn.CutLetters(UnitName("target") or "", db.nameMaxLetters) or UnitName("target")
    frame.name:SetText(cut or "")
    frame.name:SetTextColor(E.NameColour(db))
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
    local casting = wfn.DrawCast(frame, "target", frame.friendly, now)
    E.PlaceName(frame, db, casting and db.namePlace == "undercast")
    -- Boxes: the level box hides the player's own level unless the target is elite, as on the plates.
    local classification = UnitClassification("target")
    frame.displayLevel = UnitLevel("target")
    frame.playerLevel = UnitLevel("player")
    frame.eliteShown = db.showEliteDragon and (classification == "elite" or classification == "rareelite"
        or classification == "worldboss") or false
    frame.auraRow, frame.nameUnder = frame.name, frame.namePlaced == "under"
    if wfn.DrawBoxes then wfn.DrawBoxes(frame, nil, "target", true, frame.friendly, now) end
    -- Read again on UNIT_AURA, when the cast starts or ends (the row moves) and when a plate setting changed.
    if E.auraDirty or casting ~= frame.casting or frame.auraRevision ~= wfn.revision then
        frame.casting, frame.auraRevision = casting, wfn.revision
        E.auraDirty = nil
        E.ScanDebuffs(frame, now)
    end
    if now >= (frame.nextTimer or 0) then
        frame.nextTimer = now + 0.1
        E.DebuffTimers(frame, now)
    end
end

-- Both at once, for the look that brings the plate up.
function E.DrawTarget(now, x, scale, barTop)
    if not E.PlaceTarget(x, scale, barTop) then return end
    E.auraDirty = true
    E.WatchAuras(true)
    E.FillTarget(now)
    E.target:Show()
end

function E.HideTarget()
    if E.target and E.target:IsShown() then
        E.target:Hide()
        E.WatchAuras(false)
    end
end

---------------------------------------------------------------------------------------------------
-- Debuffs under the target plate: the plate filter (wfn.AuraAllowed: mine, others, others of my class), the aura
-- size, gap, count and timer settings of the plates. Read again only on UNIT_AURA of the target (subscribed only
-- while our plate is up); the timer text runs at 10 Hz.
---------------------------------------------------------------------------------------------------
E.CHROME = [[Interface\AddOns\ForeverUI\Art\Nameplate-Chrome]]

function E.DebuffSlot(frame, i)
    local slot = frame.debuffs[i]
    if slot then return slot end
    slot = CreateFrame("Frame", nil, frame.debuffRow)
    slot.icon = slot:CreateTexture(nil, "BACKGROUND")
    slot.icon:SetPoint("TOPLEFT", slot, "TOPLEFT", 1, -1)
    slot.icon:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", -1, 1)
    slot.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    -- The aura frame of the plates (Nameplate-Chrome, the same cell as MakeAuraSlot).
    slot.chrome = slot:CreateTexture(nil, "ARTWORK")
    slot.chrome:SetTexture(E.CHROME)
    slot.chrome:SetTexCoord(56 / 512, 88 / 512, 40 / 128, 72 / 128)
    slot.chrome:SetAllPoints(slot)
    -- The time running out as a dark sweep over the icon (the stock cooldown spiral), numbers above it.
    slot.cooldown = CreateFrame("Cooldown", nil, slot)
    slot.cooldown:SetAllPoints(slot.icon)
    slot.cooldown:SetReverse(true)
    local numbers = CreateFrame("Frame", nil, slot)
    numbers:SetAllPoints(slot)
    numbers:SetFrameLevel(slot.cooldown:GetFrameLevel() + 2)
    slot.time = numbers:CreateFontString(nil, "OVERLAY")
    slot.time:SetPoint("CENTER", slot, "CENTER", 0, 0)
    slot.count = numbers:CreateFontString(nil, "OVERLAY")
    slot.count:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", -1, 1)
    slot:Hide()
    frame.debuffs[i] = slot
    return slot
end

function E.ScanDebuffs(frame, now)
    local db = wfn.db
    local size, gap = db.auraSize or 16, db.auraGap or 2
    local limit = math.max(1, math.min(12, math.floor(tonumber(db.auraCount) or 8)))
    local width = frame.width or db.widthEnemy
    local perRow = math.max(1, math.floor((width + gap) / (size + gap)))
    local outline = db.auraTimerOutline
    local flags = outline == "thick" and "THICKOUTLINE" or outline == "none" and "" or "OUTLINE"
    local font = wfn.Font(db.auraTimerFont)
    local timerSize = (db.auraTimerSize or 0) > 0 and db.auraTimerSize or math.max(7, math.floor(size * 11 / 16 + 0.5))
    local tint = db.auraTimerColour or { 1, 1, 1 }
    local allowed = wfn.AuraAllowed
    -- "Timer animation": no animation and the expiry pulse alone draw no sweep; every other one does (the radial
    -- fill of the plates is drawn as the stock sweep here).
    local sweep = db.auraTimerAnimation ~= "static" and db.auraTimerAnimation ~= "pulse"
    local used = 0
    -- Debuffs first, then buffs with "Show buffs", as on the plates.
    for pass = 1, 2 do
        local harmful = pass == 1
        local read, index = harmful and UnitDebuff or UnitBuff, 1
        while used < limit and ((harmful and db.auraDebuffs) or (not harmful and db.auraBuffs)) do
            local name, _, icon, count, _, duration, expires, caster = read("target", index)
            if not name then break end
            index = index + 1
            if icon and (not expires or expires == 0 or expires > now) and (not allowed or allowed(harmful, name, caster)) then
                used = used + 1
                local slot = E.DebuffSlot(frame, used)
                if slot.size ~= size or slot.revision ~= wfn.revision then
                    slot.size, slot.revision = size, wfn.revision
                    slot:SetSize(size, size)
                    slot.time:SetFont(font, timerSize, flags)
                    slot.time:SetTextColor(tint[1], tint[2], tint[3])
                    slot.count:SetFont(font, math.max(6, math.floor(size / 2 + 0.5)), flags)
                end
                slot.icon:SetTexture(icon)
                slot.count:SetText(count and count > 1 and count or "")
                slot.expires, slot.duration = expires or 0, duration or 0
                slot.shownText = nil
                local start = sweep and slot.duration > 0 and slot.expires > 0 and slot.expires - slot.duration or 0
                if slot.cdStart ~= start or slot.cdDuration ~= slot.duration then
                    slot.cdStart, slot.cdDuration = start, slot.duration
                    if start > 0 then
                        slot.cooldown:SetCooldown(start, slot.duration)
                        slot.cooldown:Show()
                    else
                        slot.cooldown:Hide()
                    end
                end
                local column, row = (used - 1) % perRow, math.floor((used - 1) / perRow)
                slot:ClearAllPoints()
                slot:SetPoint("TOPLEFT", frame.debuffRow, "TOPLEFT", column * (size + gap), -row * (size + gap))
                slot:Show()
            end
        end
    end
    for i = used + 1, #frame.debuffs do frame.debuffs[i]:Hide() end
    frame.debuffCount = used
    -- Under the bar, or under the cast while it runs (the cast hangs castY under the bar).
    local below = 3
    if frame.casting and frame.cast.height then below = db.castY + frame.cast.height + 3 end
    -- The name moved under the cast ("Name position: under the cast") stands between the cast and the auras.
    if frame.namePlaced == "under" then below = below + (db.nameLift or 0) + (frame.name:GetHeight() or 16) end
    frame.debuffRow:ClearAllPoints()
    frame.debuffRow:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", db.auraOffsetX or 0, -below)
    E.DebuffTimers(frame, now)
end

function E.DebuffTimers(frame, now)
    local show = wfn.db.auraTimerText
    for i = 1, frame.debuffCount or 0 do
        local slot = frame.debuffs[i]
        local text = ""
        if show and slot.expires > 0 then
            local left = slot.expires - now
            if left > 0 then
                local seconds = math.ceil(left)
                text = seconds >= 60 and (math.ceil(seconds / 60) .. "m") or tostring(seconds)
            end
        end
        if slot.shownText ~= text then
            slot.shownText = text
            slot.time:SetText(text)
        end
    end
end

E.auraEvents = CreateFrame("Frame")
E.auraEvents:SetScript("OnEvent", function(_, event, unit)
    if event == "PLAYER_TARGET_CHANGED" or unit == "target" then E.auraDirty = true end
end)
function E.WatchAuras(on)
    if on == E.auraWatch then return end
    E.auraWatch = on
    if on then
        E.auraEvents:RegisterEvent("UNIT_AURA")
        E.auraEvents:RegisterEvent("PLAYER_TARGET_CHANGED")
    else
        E.auraEvents:UnregisterEvent("UNIT_AURA")
        E.auraEvents:UnregisterEvent("PLAYER_TARGET_CHANGED")
    end
end

---------------------------------------------------------------------------------------------------
-- Markers of pack plates that went over the edge (combat only)
---------------------------------------------------------------------------------------------------
function E.BuildMarker()
    local marker = CreateFrame("Frame", nil, WorldFrame)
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
    marker.text:SetPoint("LEFT", marker.raid, "RIGHT", 2, 0)
    marker.text:SetTextColor(1, 0.3, 0.25)
    marker.text:SetWordWrap(false)
    marker:Hide()
    return marker
end

-- One snapshot per shown hostile plate: where it was this look, to tell where a vanished one went.
local function snapshot(view, entry)
    entry.name = view.identityName or (view.nativeName and view.nativeName:GetText()) or "?"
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

function E.ForgetMarker(key)
    local marker = E.markers[key]
    if not marker then return end
    marker:Hide()
    E.markers[key] = nil
    E.pool[#E.pool + 1] = marker
    E.markersDirty = true
end

function E.AddMarker(key, entry, now)
    local marker = E.markers[key]
    if not marker then
        local count = 0
        for _ in pairs(E.markers) do count = count + 1 end
        if count >= E.MAX_MARKERS then return end
        marker = table.remove(E.pool) or E.BuildMarker()
        E.markers[key] = marker
    end
    E.markersDirty = true
    marker.until_, marker.x = now + E.MARKER_LIFE, entry.x
    marker.text:SetFont(wfn.Font(wfn.db.nameFont), 11, "OUTLINE")
    marker.text:SetText(entry.name)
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
-- when the set changed: they do not move on their own.
function E.LayoutMarkers(now)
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
    for _, marker in ipairs(list) do
        local width = 16 + (marker.raid:IsShown() and 13 or 0) + (marker.text:GetStringWidth() or 60)
        marker:SetWidth(width)
        local x = ((marker.x or 0) - left) / worldScale - width / 2
        if lastRight and x < lastRight + 4 then row = row + 1 else row = 0 end
        lastRight = x + width
        marker:ClearAllPoints()
        marker:SetPoint("TOPLEFT", WorldFrame, "TOPLEFT", x, -(E.MARGIN / worldScale) - row * 15)
        marker:Show()
    end
    E.registerDeaths(#list > 0)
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
-- The target plate, every frame. Ours comes up in the frame the real one goes, on the real bar's last pixels, and
-- goes only after the real one has been back LEAVE seconds (the client may show and hide it several times in a
-- row at the edge); meanwhile both stand on the same spot, so nothing jumps either way.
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
    local shown = E.target and E.target:IsShown()
    -- Where the player faced when this target was picked (for a target whose plate was never seen).
    if guid ~= E.pickedGUID then
        E.pickedGUID, E.pickedFacing, E.pickedAt = guid, GetPlayerFacing and GetPlayerFacing() or nil, now
        -- A new target starts without ours: the old one belonged to the previous target.
        if shown then
            E.HideTarget()
            shown = false
        end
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
        if shown then
            last.backSince = last.backSince or now
            if now - last.backSince >= E.LEAVE then E.HideTarget() end
        end
        return view
    end
    last.backSince = nil
    -- Seen before and gone: at the top edge it went over the edge (ours keeps its spot); anywhere, once the player
    -- has turned away from the target (the user's choice, 2026-12-01), ours stands in the middle of the top edge.
    local turned = last.facing and E.TurnedSince(last.facing)
    if guid and last.guid == guid and last.x and not UnitIsDeadOrGhost("target")
        and ((last.top and last.top > top - E.NEAR) or turned) then
        last.goneSince = last.goneSince or now
        if not shown and now - last.goneSince < E.APPEAR then return end
        local x, barTop = last.x, last.barTop
        if turned then x, barTop = E.MiddleX(), nil end
        if shown then
            E.PlaceTarget(x, E.TargetScale(), barTop)
        else
            E.DrawTarget(now, x, E.TargetScale(), barTop)
            E.NoteShown(now, turned and "turned away from it" or "its plate went over the top edge", last.goneSince)
        end
        return
    end
    if guid ~= last.guid then last.guid, last.top, last.x, last.goneSince = nil, nil, nil, nil end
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
            if waited >= E.SETTLE_WAIT then E.NoteWithheld(namesakes) end
        end
        if not ready then
            E.HideTarget()
            return
        end
        local scale = E.TargetScale()
        if shown then
            E.PlaceTarget(E.MiddleX(), scale)
        else
            E.DrawTarget(now, E.MiddleX(), scale)
            E.NoteShown(now, "no plate since it was targeted")
        end
        return
    end
    E.HideTarget()
end

-- For /wfn edge: ours held back because a namesake plate is bright (once per target).
function E.NoteWithheld(namesakes)
    local edge = wfn.edge
    if not (edge and edge.on and edge.Log) or E.withheldGUID == E.pickedGUID then return end
    E.withheldGUID = E.pickedGUID
    edge.Log(("%s: own plate withheld, plates with this name on screen %d, bright (target-like) %d"):format(
        UnitName("target") or "?", namesakes, wfn.targetMatches or 0))
end

-- For /wfn edge: how long ours took to come up, and why (2026-12-02, delay reports): from the moment the real
-- plate went (`since`), or from the moment the target was picked.
function E.NoteShown(now, why, since)
    local edge = wfn.edge
    if not (edge and edge.on and edge.Log and E.target and E.target:IsShown()) then return end
    edge.Log(("%s: own plate shown %.2f s after %s (%s)"):format(UnitName("target") or "?",
        now - (since or E.pickedAt or now), since and "the real plate went" or "it was targeted", why))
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
    if db.edgeMarkers and UnitAffectingCombat("player") then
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
    -- While our target plate is up, health and cast follow every frame.
    if E.target and E.target:IsShown() then E.FillTarget(now) end
    E.markerElapsed = E.markerElapsed + delta
    local markers = E.markerElapsed >= E.MARKER_STEP
    if markers then E.markerElapsed = 0 end
    E.Tick(now, markers)
end)
E.driver:RegisterEvent("PLAYER_REGEN_ENABLED")
E.driver:SetScript("OnEvent", function() E.ClearMarkers() end)

-- For /wfn: what the edge plates do now.
function E.Report()
    local count = 0
    for _ in pairs(E.markers) do count = count + 1 end
    wfn.Print(("top edge: target plate %s, markers %d, last target top %s"):format(
        E.target and E.target:IsShown() and L("показана", "shown") or L("нет", "none"), count,
        tostring(E.last.top and math.floor(E.last.top + 0.5) or "-")))
end
