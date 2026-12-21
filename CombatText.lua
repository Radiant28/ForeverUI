-- Floating combat text adapted from NiceDamage 2.0.0 by Antigravity.
local _, ui = ...
local CombatText = CreateFrame("Frame", "ForeverUICombatText", UIParent)

local DEFAULTS = {
    enabled = true,
    replace3DFont = true,
    hideBlizzDamage = true,
    hideBlizzHealing = true,

    -- Шрифт и текст
    fontName = "BigNoodleTitling (Overwatch)",
    fontPath = "Interface\\AddOns\\ForeverUI\\Media\\fonts\\BigNoodleTitlingCyr.ttf",
    fontSize = 20,
    critScale = 1.45,
    fontOutline = "OUTLINE", -- "", "OUTLINE", "THICKOUTLINE"
    fontShadow = true,
    shortNumbers = false,
    colorBySchool = true,

    -- Иконки скиллов
    showIcons = true,
    iconSize = 22,
    iconPosition = "LEFT", -- "LEFT" или "RIGHT"
    showSwingIcon = true,

    -- Фильтры (что показывать)
    showOutgoingDamage = true,
    showOutgoingHeal = true,
    showPetDamage = true,
    showIncomingHeal = false,
    showIncomingDamage = false,
    showMisses = true,
    showMana = true,
    onlyOnUnits = false,

    -- Анимация и позиция
    anchorToNameplates = true,
    damageAnimation = "fountain",
    duration = 1.35,
    fallbackOffsetX = 0,
    fallbackOffsetY = 140,
    nameplateOffsetY = 18,

    -- Цвета
    colorNormal = { 1.00, 1.00, 1.00 },
    colorCrit = { 1.00, 0.85, 0.15 },
    colorHeal = { 0.20, 0.92, 0.30 },
    colorHealCrit = { 0.25, 1.00, 0.35 },
    colorPet = { 1.00, 0.65, 0.20 },
    colorMana = { 0.30, 0.69, 1.00 },
}

local function FountainMotion(progress)
    return progress, math.sin(progress * math.pi * 0.85)
end

local function ColumnMotion(progress)
    local arc = math.sin(progress * math.pi)
    return arc, arc
end

local DAMAGE_ANIMATIONS = {
    { "fountain", "Фонтан", "Fountain", FountainMotion },
    { "columns", "Столбики", "Columns", ColumnMotion },
    { "diagonal", "Диагональ", "Diagonal", function(progress) return progress, progress end },
    { "vertical", "Ровное всплытие", "Straight rise", function(progress) return 0, progress end },
    { "lift", "Подъём с паузой", "Rise and hold", function(progress)
        local remaining = 1 - math.min(1, progress / 0.55)
        return 0, 1 - remaining * remaining
    end },
}
local damageMotion = {}
for _, animation in ipairs(DAMAGE_ANIMATIONS) do damageMotion[animation[1]] = animation[4] end

local SCHOOL_COLORS = {
    [1]  = { 1.00, 0.92, 0.25 }, -- Physical (Жёлтый / Золотой)
    [2]  = { 1.00, 0.90, 0.50 }, -- Holy (Свет)
    [4]  = { 1.00, 0.45, 0.10 }, -- Fire (Огонь)
    [8]  = { 0.30, 1.00, 0.30 }, -- Nature (Природа)
    [16] = { 0.40, 0.85, 1.00 }, -- Frost (Лёд)
    [32] = { 0.70, 0.40, 1.00 }, -- Shadow (Тьма)
    [64] = { 1.00, 0.55, 1.00 }, -- Arcane (Тайная магия)
}

for bit, color in pairs(SCHOOL_COLORS) do DEFAULTS["colorSchool" .. bit] = color end

local MISS_TRANSLATIONS = {
    MISS = "Промах",
    DODGE = "Уклонение",
    PARRY = "Парирование",
    BLOCK = "Блок",
    RESIST = "Сопротивление",
    ABSORB = "Поглощение",
    IMMUNE = "Невосприимчивость",
    DEFLECT = "Отклонение",
    EVADE = "Мимо",
    REFLECT = "Отражение",
}


local db
local activeFrames, framePool, layouts, pending = {}, {}, {}, {}
local occupiedText = {}
local MAX_ACTIVE, MAX_PENDING = 120, 40
local TEXT_LEVEL = UIParent:GetFrameLevel() + 1
local CELL_GAP, COMPACT_GAP = 8, 4
local RISE, RISE_TIME = 10, 0.24
local COLUMN_SPREAD, COLUMN_RISE = 14, 28
local COMPACT_COLUMN_SWAY, COMPACT_COLUMN_RISE = 5, 14
local FOUNTAIN_RELEASE = 0.65
local CRITICAL_DURATION_SCALE = 1.15
local CRITICAL_QUEUE_LIFETIMES = 3
local fountainSides = { damage = 1, critical = -1, healing = 1 }
local stockFont = DAMAGE_TEXT_FONT or STANDARD_TEXT_FONT or [[Fonts\FRIZQT__.TTF]]
local originalFont, originalSize, originalFlags

local function GetConfiguredFontPath()
    return ui.MediaPath("font", db.fontName, true) or db.fontPath or stockFont
end

local function ApplySystemDamageFont()
    local replace = db.enabled and db.replace3DFont
    DAMAGE_TEXT_FONT = replace and GetConfiguredFontPath() or stockFont
    if CombatTextFont and replace then
        if not originalFont then originalFont, originalSize, originalFlags = CombatTextFont:GetFont() end
        CombatTextFont:SetFont(DAMAGE_TEXT_FONT, 24, db.fontOutline)
    elseif CombatTextFont and originalFont then
        CombatTextFont:SetFont(originalFont, originalSize, originalFlags)
    end
    SetCVar("CombatDamage", db.enabled and db.showOutgoingDamage and db.hideBlizzDamage and "0" or "1")
    SetCVar("CombatHealing", db.enabled and db.showOutgoingHeal and db.hideBlizzHealing and "0" or "1")
end

local function FormatAmount(amount)
    if not amount then return "" end
    if db.shortNumbers then
        if amount >= 1000000 then
            return string.format("%.1fM", amount / 1000000)
        elseif amount >= 10000 then
            return string.format("%.1fk", amount / 1000)
        elseif amount >= 1000 then
            return string.format("%.1fk", amount / 1000)
        end
    end
    return tostring(amount)
end

local function Colour(key)
    local c = db[key]
    if type(c) ~= "table" then c = DEFAULTS[key] end
    return c[1], c[2], c[3]
end

local function GetDamageColor(school, isHeal, isCrit, isPet)
    if isHeal then
        if isCrit then
            return Colour("colorHealCrit")
        end
        return Colour("colorHeal")
    end
    if isCrit then
        return Colour("colorCrit")
    end
    if isPet and not db.colorBySchool then
        return Colour("colorPet")
    end
    if db.colorBySchool and school then
        if SCHOOL_COLORS[school] then
            return Colour("colorSchool" .. school)
        end
        -- Комбинированные школы (например Frostfire)
        for bit in pairs(SCHOOL_COLORS) do
            if bit > 1 and math.floor(school / bit) % 2 == 1 then
                return Colour("colorSchool" .. bit)
            end
        end
    end
    return Colour("colorNormal")
end

local function GetSkillIcon(spellId, isSwing, isRange)
    if spellId and spellId > 0 then
        local _, _, icon = GetSpellInfo(spellId)
        if icon then
            return icon
        end
    end
    if isSwing then
        if not db.showSwingIcon then
            return nil
        end
        local weaponTex = GetInventoryItemTexture("player", 16)
        return weaponTex or "Interface\\Icons\\INV_Sword_04"
    end
    if isRange then
        local rangedTex = GetInventoryItemTexture("player", 18)
        return rangedTex or "Interface\\Icons\\INV_Weapon_Bow_07"
    end
    return nil
end

-- ============================================================================
-- Пул фреймов и анимация всплывающего текста с иконкой
-- ============================================================================
-- Two screen zones for text that has no unit to sit on. Both can be moved in Edit Mode.
local ZONE_POINT = "CENTER"
local function CreateZone(name)
    local zone = CreateFrame("Frame", name, UIParent)
    zone:SetSize(150, 44)
    zone.textPoint = ZONE_POINT
    return zone
end
local fallbackAnchor = CreateZone("ForeverUICombatTextOutgoing")
local playerAnchor = CreateZone("ForeverUICombatTextIncoming")

local function PlaceZone(zone, x, y)
    local layout = ui.Settings().editLayout
    local config = type(layout) == "table" and layout[zone:GetName()]
    if type(config) == "table" and config.position then return end -- Edit Mode owns a moved zone
    zone:ClearAllPoints()
    zone:SetPoint("CENTER", UIParent, "CENTER", x, y)
end

local function PlaceZones()
    PlaceZone(fallbackAnchor, db and db.fallbackOffsetX or 0, db and db.fallbackOffsetY or 140)
    PlaceZone(playerAnchor, 0, -90)
end
fallbackAnchor:SetPoint("CENTER", UIParent, "CENTER", 0, 140)
playerAnchor:SetPoint("CENTER", UIParent, "CENTER", 0, -90)

local function AcquireSCTFrame()
    local f = table.remove(framePool)
    if not f then
        f = CreateFrame("Frame", nil, UIParent)
        f:SetFrameStrata("HIGH")
        f:SetFrameLevel(TEXT_LEVEL)
        f:SetWidth(200)
        f:SetHeight(40)

        -- Чёрная окантовка иконки
        f.iconBorder = f:CreateTexture(nil, "BACKGROUND")
        f.iconBorder:SetTexture(0, 0, 0, 0.9)

        -- Иконка заклинания
        f.icon = f:CreateTexture(nil, "ARTWORK")
        f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

        -- Текст урона / хила
        f.text = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f:Hide()
    end
    return f
end

local function ReleaseSCTFrame(f)
    f:Hide()
    f:ClearAllPoints()
    if f.drawLevel then
        f:SetFrameLevel(TEXT_LEVEL)
        f.drawLevel = nil
    end
    table.insert(framePool, f)
end

-- ============================================================================
-- Same-named units (2026-12-02). A 3.3.5 plate has no GUID unless it was the target or under the cursor, so the
-- text falls back to the only visible plate with the unit's name. In a pack of same-named mobs that plate may be
-- another mob (the one hit is behind the camera or out of plate range), so the name is not used while the combat
-- log has shown another unit with that name in the last NAMESAKE_WINDOW seconds.
-- ============================================================================
local NAMESAKE_WINDOW, NAMESAKE_SWEEP = 20, 60
local namesakes, nextSweep = {}, 0
local strbyte = string.byte

local function NoteUnit(guid, name, now)
    -- Players have unique names; creatures, pets and vehicles (0xF...) do not.
    if type(guid) ~= "string" or type(name) ~= "string" or strbyte(guid, 3) ~= 70 then return end
    local seen = namesakes[name]
    if not seen then seen = {}; namesakes[name] = seen end
    seen[guid] = now
end

local function Sweep(now)
    nextSweep = now + NAMESAKE_SWEEP
    for name, seen in pairs(namesakes) do
        for guid, at in pairs(seen) do
            if now - at > NAMESAKE_WINDOW then seen[guid] = nil end
        end
        if next(seen) == nil then namesakes[name] = nil end
    end
end

local function HasNamesake(guid, name, now)
    local seen = name and namesakes[name]
    if not seen then return false end
    for other, at in pairs(seen) do
        if other ~= guid and now - at <= NAMESAKE_WINDOW then return true end
    end
    return false
end

local function FindAnchor(destGUID, destName, isIncomingOnPlayer, requireEdge)
    if isIncomingOnPlayer then return playerAnchor end
    local wfn = ui.wfn
    if db.anchorToNameplates and wfn then
        local now = CombatText.logTime or 0
        local byName = not (destGUID and HasNamesake(destGUID, destName, now)) and destName or nil
        local edge = wfn.topEdge
        local edgePlate = edge and edge.FindCombatTextAnchor and edge.FindCombatTextAnchor(destGUID, byName)
        if not requireEdge or edgePlate then
            local plate = wfn.FindCombatTextAnchor and wfn.FindCombatTextAnchor(destGUID, byName)
            if plate or edgePlate then return plate or edgePlate end
        end
    end
    if not db.onlyOnUnits then return fallbackAnchor end
end

local function UsesDamageColumns(anchor)
    return anchor == fallbackAnchor or (not anchor.textPoint and not anchor.infoFriendly)
end

local function FindRow(anchor, isCrit)
    local layout = layouts[anchor]
    if not layout then
        local useColumns = UsesDamageColumns(anchor)
        layout = { normal = { useColumns = useColumns }, critical = { useColumns = useColumns } }
        layouts[anchor] = layout
    end
    return isCrit and layout.critical or layout.normal
end

-- Other zones fit each entry into the nearest free gap.
local function FindCell(row, width)
    local half = width / 2
    local function fits(x)
        for _, other in ipairs(row) do
            if math.abs(x - other.x) < half + other.width / 2 + CELL_GAP - 0.01 then return false end
        end
        return true
    end
    if fits(0) then return 0 end
    local best
    for _, other in ipairs(row) do
        local step = half + other.width / 2 + CELL_GAP
        local left, right = other.x - step, other.x + step
        if (not best or math.abs(left) < math.abs(best)) and fits(left) then best = left end
        if (not best or math.abs(right) < math.abs(best)) and fits(right) then best = right end
    end
    return best or 0
end

local function DamageColumn(row, width)
    local occupied = {}
    for _, hit in ipairs(row) do occupied[hit.column] = true end
    row.pitch = math.max(#row > 0 and row.pitch or 0, width + COMPACT_GAP)
    if not occupied[0] then return 0 end
    return not occupied[-1] and -1 or 1
end

local function Detach(f, keepLayout)
    if not f.row then return end
    local layout = layouts[f.anchorFrame]
    for index, other in ipairs(f.row) do
        if other == f then table.remove(f.row, index); break end
    end
    if not keepLayout and #layout.normal == 0 and #layout.critical == 0 then layouts[f.anchorFrame] = nil end
end

local function BindAnchor(f, anchor)
    f.anchorFrame = anchor
    f.anchorPoint = anchor.textPoint or "TOP"
    f.anchorName, f.anchorGUID = anchor.identityName, anchor.identityGUID
end

local function PlaceFountain(f, anchor)
    BindAnchor(f, anchor)
    f.y = anchor.textPoint and 0 or db.nameplateOffsetY
    if f.motion == ColumnMotion then
        if f.isCrit then
            f.y = f.y + f.normalHeight + f.fountainHeight + COMPACT_GAP + f.height / 2
        else
            f.y = f.y + f.normalHeight / 2
        end
    elseif anchor ~= playerAnchor and f.isCrit then
        f.y = f.y + (f.normalHeight + f.height) / 2 + CELL_GAP
    end
end

local function PlaceCompactColumn(f)
    if f.isCrit then
        f.column, f.x = 0, 0
        return
    end
    local occupants = { [0] = 0, [-1] = 0, [1] = 0 }
    local pitch
    for _, hit in ipairs(activeFrames) do
        if hit.motion == ColumnMotion and not hit.isCrit and hit.anchorFrame == f.anchorFrame
            and hit.anchorGUID == f.anchorGUID and hit.anchorName == f.anchorName then
            occupants[hit.column] = occupants[hit.column] + 1
            pitch = hit.columnPitch
        end
    end
    local column = 0
    if occupants[-1] < occupants[column] then column = -1 end
    if occupants[1] < occupants[column] then column = 1 end
    f.column, f.columnPitch = column, pitch or f.width + COMPACT_GAP
    f.x = column * f.columnPitch
end

local function Attach(f, anchor, row)
    BindAnchor(f, anchor)
    f.row = row
    f.column, f.x = nil, 0
    if not f.isCrit then
        if row.useColumns then
            f.column = DamageColumn(row, f.width)
        else
            f.x = FindCell(row, f.width)
        end
    end
    local baseY = anchor.textPoint and 0 or db.nameplateOffsetY
    f.y = baseY + f.normalHeight / 2
    f.fountainSpread, f.fountainHeight = nil, nil
    if row.useColumns then
        f.fountainSpread = (f.column or 0) * COLUMN_SPREAD
        f.fountainHeight = math.max(COLUMN_RISE, f.height + 5)
    end
    if f.isCrit then
        local lowerRise = row.useColumns and math.max(COLUMN_RISE, f.normalHeight + 7) or RISE
        f.y = baseY + f.normalHeight + lowerRise + 6 + f.height / 2
    end
    row[#row + 1] = f
end

local function ReserveTextSpace(f, xOffset, yOffset)
    if f.freeFountain then return true end
    local anchor = f.anchorFrame
    local x, y = anchor:GetCenter()
    if f.anchorPoint == "TOP" then y = anchor:GetTop() end
    if not x or not y then return true end
    local anchorScale, scale = anchor:GetEffectiveScale(), UIParent:GetEffectiveScale()
    x, y = x * anchorScale + xOffset * scale, y * anchorScale + yOffset * scale
    local halfWidth, halfHeight = f.width * scale / 2, f.height * scale / 2
    local left, right, bottom, top = x - halfWidth, x + halfWidth, y - halfHeight, y + halfHeight
    for _, other in ipairs(occupiedText) do
        if left < other.textRight and right > other.textLeft and bottom < other.textTop and top > other.textBottom then
            return false
        end
    end
    f.textLeft, f.textRight, f.textBottom, f.textTop = left, right, bottom, top
    occupiedText[#occupiedText + 1] = f
    return true
end

local function EdgeTextOffset(anchor, scale)
    return (anchor.topRoom or 0) * anchor:GetEffectiveScale() / scale
end

local function UpdateEdgeTextRoom()
    local edge = ui.wfn and ui.wfn.topEdge
    if not edge or not edge.SetCombatTextRoom then return end
    local scale = UIParent:GetEffectiveScale()
    local targetRoom, markerRoom = 0, 0
    for _, f in ipairs(activeFrames) do
        local anchor = f.anchorFrame
        if anchor.combatTextEdge then
            local rise = f.fountainHeight or RISE
            local pixels = (f.y + EdgeTextOffset(anchor, scale) + f.height / 2 + rise + 4) * scale
            if anchor == edge.target then
                targetRoom = math.max(targetRoom, pixels)
            else
                markerRoom = math.max(markerRoom, pixels)
            end
        end
    end
    edge.SetCombatTextRoom(targetRoom, markerRoom)
end

local function DrawHit(f, progress)
    local alpha = progress <= 0.70 and 1 or (1 - progress) / 0.30
    local x = f.column and f.row and f.column * f.row.pitch or f.x
    local y = f.y
    if f.fountainHeight then
        local dx, dy = f.motion(progress)
        x = x + f.fountainSpread * dx
        y = y + f.fountainHeight * dy
    else
        local rise = 1 - math.min(1, f.elapsed / RISE_TIME)
        y = y + RISE * (1 - rise * rise)
    end
    if f.anchorFrame.combatTextEdge then
        y = y + EdgeTextOffset(f.anchorFrame, UIParent:GetEffectiveScale())
    end
    f.obstructed = not ReserveTextSpace(f, x, y)
    if f.obstructed then
        f:Hide()
        return
    end
    f:SetAlpha(alpha)
    f:ClearAllPoints()
    f:SetPoint("CENTER", f.anchorFrame, f.anchorPoint, x, y)
    f:Show()
    f.hasDrawn = true
end

local function ShowHit(anchorFrame, row, textStr, iconTex, r, g, b, isCrit, destGUID, destName)
    local f = AcquireSCTFrame()
    local fontPath = GetConfiguredFontPath()
    local scale = anchorFrame.textPoint and anchorFrame:GetScale() or 1
    local critScale = isCrit and db.critScale or 1
    local finalSize = math.max(1, math.floor(db.fontSize * scale * critScale + 0.5))
    local outline = db.fontOutline or "OUTLINE"
    local stream, motion = nil, FountainMotion
    if not row then
        stream = anchorFrame == playerAnchor and "healing" or (isCrit and "critical" or "damage")
        if stream ~= "healing" then motion = damageMotion[db.damageAnimation] or FountainMotion end
    end

    local ok = f.text:SetFont(fontPath, finalSize, outline)
    if not ok then
        f.text:SetFont("Fonts\\FRIZQT__.TTF", finalSize, outline)
    end

    if db.fontShadow then
        f.text:SetShadowColor(0, 0, 0, 0.9)
        f.text:SetShadowOffset(1.5, -1.5)
    else
        f.text:SetShadowOffset(0, 0)
    end

    f.text:SetTextColor(r or 1, g or 1, b or 1)
    f.text:SetText(textStr)

    f.icon:ClearAllPoints()
    f.iconBorder:ClearAllPoints()
    f.text:ClearAllPoints()

    local iconWidth, iconHeight = 0, 0
    if db.showIcons and iconTex then
        local iSize = math.floor(db.iconSize * scale * math.min(critScale, 1.35) + 0.5)
        iconWidth, iconHeight = iSize + 7, iSize + 3
        f.icon:SetTexture(iconTex)
        f.icon:SetWidth(iSize)
        f.icon:SetHeight(iSize)
        f.icon:Show()

        f.iconBorder:SetPoint("TOPLEFT", f.icon, "TOPLEFT", -1.5, 1.5)
        f.iconBorder:SetPoint("BOTTOMRIGHT", f.icon, "BOTTOMRIGHT", 1.5, -1.5)
        f.iconBorder:Show()

        if isCrit and motion == ColumnMotion then
            -- Align icons to the column so a different number width cannot shift them sideways.
            local right = db.iconPosition == "RIGHT"
            local iconEdge, textEdge = right and "LEFT" or "RIGHT", right and "RIGHT" or "LEFT"
            f.icon:SetPoint(iconEdge, f, "CENTER", right and 2 or -2, 0)
            f.text:SetPoint(textEdge, f.icon, iconEdge, right and -4 or 4, 0)
        elseif db.iconPosition == "RIGHT" then
            f.text:SetPoint("CENTER", f, "CENTER", -(iSize * 0.5 + 2), 0)
            f.icon:SetPoint("LEFT", f.text, "RIGHT", 4, 0)
        else
            f.text:SetPoint("CENTER", f, "CENTER", (iSize * 0.5 + 2), 0)
            f.icon:SetPoint("RIGHT", f.text, "LEFT", -4, 0)
        end
    else
        f.icon:Hide()
        f.iconBorder:Hide()
        f.text:SetPoint("CENTER", f, "CENTER", 0, 0)
    end

    f.width = f.text:GetStringWidth() + iconWidth + 4
    local textHeight = f.text.GetStringHeight and f.text:GetStringHeight() or finalSize
    f.height = math.max(finalSize, textHeight) + 4
    f.height = math.max(f.height, iconHeight + 2)
    f.normalHeight = math.max(db.fontSize * scale + 4, db.showIcons and db.iconSize * scale + 3 or 0)
    f.elapsed = 0
    f.destGUID, f.destName = destGUID, destName
    f.obstructed, f.obstructedTime, f.retiring, f.hasDrawn = nil, 0, nil, nil
    f.duration = db.duration * (isCrit and CRITICAL_DURATION_SCALE or 1)
    f.isCrit = isCrit
    f.freeFountain = not row
    f.motion = motion
    if row then
        Attach(f, anchorFrame, row)
    else
        f.fountainHeight = (f.motion == ColumnMotion and COMPACT_COLUMN_RISE or 58) * scale
        PlaceFountain(f, anchorFrame)
        f.row = nil
        f.column = nil
        if f.motion == ColumnMotion then
            PlaceCompactColumn(f)
            f.fountainSpread = f.column * COMPACT_COLUMN_SWAY * scale
        else
            f.x = math.random(-6, 6) * scale
            fountainSides[stream] = -fountainSides[stream]
            f.fountainSpread = fountainSides[stream] * math.random(28, 52) * scale
        end
    end
    activeFrames[#activeFrames + 1] = f
end

local function RowLimit(row, isCrit)
    if isCrit then return 1 end
    if row.useColumns then return 3 end
    return 5
end

local function OpenCell(row, isCrit)
    if #row < RowLimit(row, isCrit) then return true end
    if isCrit then return false end
    local oldest = row[1]
    if row.useColumns then
        if not oldest.hasDrawn or oldest.elapsed < oldest.duration * FOUNTAIN_RELEASE then return false end
        if oldest.column then oldest.x = oldest.column * row.pitch end
        Detach(oldest, true)
        oldest.row, oldest.retiring = nil, true
        return true
    else
        oldest.duration = math.min(oldest.duration, math.max(oldest.elapsed, 0.30) + 0.20)
    end
    return false
end

local function SpawnCombatText(textStr, iconTex, r, g, b, isCrit, destGUID, destName, isIncomingOnPlayer, fountain)
    if not db or not db.enabled then return end
    local anchor = FindAnchor(destGUID, destName, isIncomingOnPlayer)
    if not anchor or #activeFrames >= MAX_ACTIVE then return end
    local row = not fountain and FindRow(anchor, isCrit) or nil
    if not row or OpenCell(row, isCrit) then
        ShowHit(anchor, row, textStr, iconTex, r, g, b, isCrit, destGUID, destName)
    elseif #pending < MAX_PENDING then
        pending[#pending + 1] = {
            text = textStr, icon = iconTex, r = r, g = g, b = b, isCrit = isCrit,
            guid = destGUID, name = destName, incoming = isIncomingOnPlayer, age = 0,
        }
    end
    CombatText:SetScript("OnUpdate", CombatText.OnUpdate)
end

function CombatText:OnUpdate(elapsed)
    for i = #activeFrames, 1, -1 do
        local f = activeFrames[i]
        if f.obstructed and not f.retiring and not (f.isCrit and f.hasDrawn) then
            f.obstructedTime = f.obstructedTime + elapsed
        elseif not f.isCrit or f.hasDrawn then
            f.elapsed = f.elapsed + elapsed
        end
        local anchor = f.anchorFrame
        local done = not db.enabled or f.elapsed >= f.duration
            or f.obstructedTime > db.duration * CRITICAL_DURATION_SCALE + 0.25
        if not done and anchor ~= playerAnchor then
            local unavailable = not anchor.textPoint and (not db.anchorToNameplates or not anchor:IsVisible()
                or anchor.identityName ~= f.anchorName or anchor.identityGUID ~= f.anchorGUID)
            if unavailable or anchor.combatTextEdge or anchor == fallbackAnchor then
                local nextAnchor = FindAnchor(f.destGUID, f.destName, false, anchor == fallbackAnchor)
                if unavailable and nextAnchor == anchor then
                    nextAnchor = not db.onlyOnUnits and fallbackAnchor or nil
                end
                if nextAnchor ~= anchor then
                    if not nextAnchor or f.retiring then
                        done = true
                    elseif f.freeFountain then
                        PlaceFountain(f, nextAnchor)
                    else
                        local row = FindRow(nextAnchor, f.isCrit)
                        if #row < RowLimit(row, f.isCrit) then
                            Detach(f)
                            Attach(f, nextAnchor, row)
                        else
                            done = true
                        end
                    end
                end
            end
        end
        if done then
            Detach(f)
            table.remove(activeFrames, i)
            ReleaseSCTFrame(f)
        end
    end

    local i = 1
    while i <= #pending do
        local hit = pending[i]
        hit.age = hit.age + elapsed
        local maxAge = hit.isCrit and db.duration * CRITICAL_DURATION_SCALE * CRITICAL_QUEUE_LIFETIMES
            or math.max(db.duration, 1)
        local anchor = db.enabled and hit.age <= maxAge
            and FindAnchor(hit.guid, hit.name, hit.incoming)
        if not anchor then
            table.remove(pending, i)
        elseif #activeFrames < MAX_ACTIVE then
            local row = FindRow(anchor, hit.isCrit)
            if OpenCell(row, hit.isCrit) then
                ShowHit(anchor, row, hit.text, hit.icon, hit.r, hit.g, hit.b, hit.isCrit, hit.guid, hit.name)
                table.remove(pending, i)
            else
                i = i + 1
            end
        else
            i = i + 1
        end
    end
    UpdateEdgeTextRoom()
    -- Existing criticals keep their space. Departing normal hits yield to fresh numbers.
    local criticalLevel = TEXT_LEVEL
    for _, f in ipairs(activeFrames) do
        if f.isCrit then
            -- Active hits are in spawn order, even when their frames came from the pool.
            if f.motion == ColumnMotion then
                criticalLevel = criticalLevel + 1
                if f.drawLevel ~= criticalLevel then
                    f:SetFrameLevel(criticalLevel)
                    f.drawLevel = criticalLevel
                end
            end
            DrawHit(f, f.elapsed / f.duration)
        end
    end
    for _, f in ipairs(activeFrames) do
        if not f.isCrit and not f.retiring then DrawHit(f, f.elapsed / f.duration) end
    end
    for _, f in ipairs(activeFrames) do
        if f.retiring then DrawHit(f, f.elapsed / f.duration) end
    end
    wipe(occupiedText)
    if #activeFrames == 0 and #pending == 0 then self:SetScript("OnUpdate", nil) end
end

-- ============================================================================
-- Обработка COMBAT_LOG_EVENT_UNFILTERED (WotLK 3.3.5a)
-- ============================================================================
local COMBATLOG_OBJECT_AFFILIATION_MINE = COMBATLOG_OBJECT_AFFILIATION_MINE or 0x00000001
local bit_band = bit.band

function CombatText:COMBAT_LOG_EVENT_UNFILTERED(timestamp, eventType, sourceGUID, sourceName, sourceFlags, destGUID, destName, destFlags, ...)
    if not db or not db.enabled then return end

    local now = type(timestamp) == "number" and timestamp or 0
    self.logTime = now
    NoteUnit(sourceGUID, sourceName, now)
    NoteUnit(destGUID, destName, now)
    if now >= nextSweep then Sweep(now) end

    local playerGUID = UnitGUID("player")
    local petGUID = UnitGUID("pet")
    local isPlayerSource = (sourceGUID == playerGUID)
    local isPetSource = (petGUID and sourceGUID == petGUID) or (sourceFlags and bit_band(sourceFlags, COMBATLOG_OBJECT_AFFILIATION_MINE) ~= 0 and not isPlayerSource)
    local isPlayerDest = (destGUID == playerGUID)

    -- 1. ИСХОДЯЩИЙ УРОН (Игрок или Питомец)
    if isPlayerSource or (isPetSource and db.showPetDamage) then
        if db.showOutgoingDamage then
            if eventType == "SWING_DAMAGE" then
                local amount, overkill, school, resisted, blocked, absorbed, critical = ...
                if amount and amount > 0 then
                    local icon = GetSkillIcon(nil, true, false)
                    local r, g, b = GetDamageColor(school or 1, false, critical, isPetSource)
                    local text = FormatAmount(amount)
                    SpawnCombatText(text, icon, r, g, b, critical, destGUID, destName, false, true)
                end
                return
            elseif eventType == "RANGE_DAMAGE" or eventType == "SPELL_DAMAGE" or eventType == "SPELL_PERIODIC_DAMAGE" or eventType == "DAMAGE_SHIELD" or eventType == "DAMAGE_SPLIT" then
                local spellId, spellName, spellSchool, amount, overkill, school, resisted, blocked, absorbed, critical = ...
                if amount and amount > 0 then
                    local icon = GetSkillIcon(spellId, false, eventType == "RANGE_DAMAGE")
                    local r, g, b = GetDamageColor(spellSchool or school or 1, false, critical, isPetSource)
                    local text = FormatAmount(amount)
                    SpawnCombatText(text, icon, r, g, b, critical, destGUID, destName, false, true)
                end
                return
            end
        end

        -- ПРОМАХИ / УКЛОНЕНИЯ / ПОГЛОЩЕНИЯ
        if db.showMisses and isPlayerSource then
            if eventType == "SWING_MISSED" then
                local missType, amountMissed = ...
                local label = ui.russian and MISS_TRANSLATIONS[missType] or missType
                if label then
                    local icon = GetSkillIcon(nil, true, false)
                    SpawnCombatText(label, icon, 0.85, 0.85, 0.85, false, destGUID, destName, false, true)
                end
                return
            elseif eventType == "RANGE_MISSED" or eventType == "SPELL_MISSED" or eventType == "SPELL_PERIODIC_MISSED" then
                local spellId, spellName, spellSchool, missType, amountMissed = ...
                local label = ui.russian and MISS_TRANSLATIONS[missType] or missType
                if label then
                    local icon = GetSkillIcon(spellId, false, eventType == "RANGE_MISSED")
                    SpawnCombatText(label, icon, 0.85, 0.85, 0.85, false, destGUID, destName, false, true)
                end
                return
            end
        end

        -- 2. ИСХОДЯЩЕЕ ИСЦЕЛЕНИЕ (Игрок)
        if isPlayerSource and db.showOutgoingHeal then
            if eventType == "SPELL_HEAL" or eventType == "SPELL_PERIODIC_HEAL" then
                local spellId, spellName, spellSchool, amount, overhealing, absorbed, critical = ...
                if amount and amount > 0 then
                    local icon = GetSkillIcon(spellId, false, false)
                    local r, g, b = GetDamageColor(spellSchool, true, critical, false)
                    local text = "+" .. FormatAmount(amount)
                    SpawnCombatText(text, icon, r, g, b, critical, destGUID, destName, isPlayerDest, isPlayerDest)
                end
                return
            end
        end
    end

    -- Mana restored to the player (powerType 0 is mana).
    if isPlayerDest and db.showMana and (eventType == "SPELL_ENERGIZE" or eventType == "SPELL_PERIODIC_ENERGIZE") then
        local spellId, spellName, spellSchool, amount, powerType = ...
        if powerType == 0 and amount and amount > 0 then
            local r, g, b = Colour("colorMana")
            SpawnCombatText("+" .. FormatAmount(amount), GetSkillIcon(spellId, false, false), r, g, b, false,
                destGUID, destName, true)
        end
        return
    end

    -- 3. ВХОДЯЩЕЕ ИСЦЕЛЕНИЕ / УРОН ПО ИГРОКУ
    if isPlayerDest then
        if db.showIncomingHeal and (eventType == "SPELL_HEAL" or eventType == "SPELL_PERIODIC_HEAL") then
            local spellId, spellName, spellSchool, amount, overhealing, absorbed, critical = ...
            if amount and amount > 0 then
                local icon = GetSkillIcon(spellId, false, false)
                local r, g, b = GetDamageColor(spellSchool, true, critical, false)
                local text = "+" .. FormatAmount(amount)
                SpawnCombatText(text, icon, r, g, b, critical, destGUID, destName, true, true)
            end
        elseif not isPlayerSource and db.showIncomingDamage and (eventType == "SPELL_DAMAGE" or eventType == "SPELL_PERIODIC_DAMAGE" or eventType == "RANGE_DAMAGE" or eventType == "SWING_DAMAGE") then
            local spellId, amount, critical, spellSchool
            if eventType == "SWING_DAMAGE" then
                amount, _, spellSchool, _, _, _, critical = ...
            else
                spellId, _, spellSchool, amount, _, _, _, _, _, critical = ...
            end
            if amount and amount > 0 then
                local icon = GetSkillIcon(spellId, eventType == "SWING_DAMAGE", false)
                SpawnCombatText("-" .. FormatAmount(amount), icon, 1.0, 0.25, 0.25, critical, destGUID, destName, true)
            end
        end
    end
end

-- ============================================================================
-- Демо-тест урона и исцеления
-- ============================================================================
local TEST_SPELLS = {
    { id = 48158, amount = 2360, school = 32 }, -- Shadow Word: Death
    { id = 48127, amount = 7840, school = 32, crit = true }, -- Mind Blast
    { id = 48158, amount = 6120, school = 32, crit = true }, -- Shadow Word: Death
    { id = 48125, amount = 2480, school = 32, crit = true, columnsOnly = true }, -- Shadow Word: Pain
    { id = 48160, amount = 1920, school = 32, crit = true, columnsOnly = true }, -- Vampiric Touch
    { id = 48300, amount = 1430, school = 32, crit = true, columnsOnly = true }, -- Devouring Plague
    { id = 48125, amount = 1240, school = 32 }, -- Shadow Word: Pain
    { id = 48160, amount = 960, school = 32 }, -- Vampiric Touch
    { id = 48300, amount = 715, school = 32 }, -- Devouring Plague
    { id = 47811, amount = 580, school = 4 }, -- Immolate
    { id = 48156, amount = 1130, school = 32 }, -- Mind Flay
}

local function RunTestBurst()
    local targetGUID = UnitExists("target") and UnitGUID("target") or nil
    local targetName = UnitExists("target") and UnitName("target") or nil
    for _, sample in ipairs(TEST_SPELLS) do
        if not sample.columnsOnly or db.damageAnimation == "columns" then
            local _, _, icon = GetSpellInfo(sample.id)
            local r, g, b = GetDamageColor(sample.school, false, sample.crit, false)
            local txt = FormatAmount(sample.amount)
            SpawnCombatText(txt, icon or "Interface\\Icons\\Spell_Fire_FlameBolt", r, g, b, sample.crit, targetGUID, targetName, false, true)
        end
    end
    -- Samples for the incoming zone, including the healing fountain.
    local r, g, b = Colour("colorMana")
    SpawnCombatText("-1520", "Interface\\Icons\\Spell_Fire_FlameBolt", 1.0, 0.25, 0.25, false, nil, nil, true)
    SpawnCombatText("+3200", select(3, GetSpellInfo(29166)) or "Interface\\Icons\\Spell_Nature_Lightning", r, g, b,
        false, nil, nil, true)
    r, g, b = Colour("colorHeal")
    local healIcon = GetSkillIcon(48071, false, false)
    SpawnCombatText("+4800", healIcon, r, g, b, false, nil, nil, true, true)
    SpawnCombatText("+2150", healIcon, r, g, b, false, nil, nil, true, true)
end


local function L(ru, en) return ui.russian and ru or en end
local switches = {
    {"enabled", "Показывать текст боя", "Enable combat text"},
    {"showOutgoingDamage", "Исходящий урон", "Outgoing damage"},
    {"showOutgoingHeal", "Исходящее лечение", "Outgoing healing"},
    {"showPetDamage", "Урон питомца", "Pet damage"},
    {"showIncomingDamage", "Входящий урон", "Incoming damage"},
    {"showIncomingHeal", "Входящее лечение", "Incoming healing"},
    {"showMisses", "Промахи и уклонения", "Misses and dodges"},
    {"showMana", "Восстановление маны", "Mana restored"},
    {"onlyOnUnits", "Только на юнитах (без текста на экране)", "On units only (no screen text)"},
    {"showIcons", "Иконки заклинаний", "Spell icons"},
    {"showSwingIcon", "Иконки автоатак", "Auto-attack icons"},
    {"fontShadow", "Тень текста", "Text shadow"},
    {"shortNumbers", "Сокращать числа", "Abbreviate amounts"},
    {"colorBySchool", "Цвет по школе магии", "Colour by spell school"},
    {"anchorToNameplates", "Текст над неймплейтами", "Anchor text to nameplates"},
    {"replace3DFont", "Шрифт штатных цифр урона", "Change the native damage font"},
    {"hideBlizzDamage", "Скрывать штатные цифры урона", "Hide native damage numbers"},
    {"hideBlizzHealing", "Скрывать штатные цифры лечения", "Hide native healing numbers"},
}
local sliders = {
    {"fontSize", "Размер шрифта", "Font size", 12, 38, 1},
    {"critScale", "Размер критического удара", "Critical hit scale", 1.1, 2.2, 0.05},
    {"iconSize", "Размер иконки", "Icon size", 12, 42, 1},
    {"duration", "Длительность анимации", "Animation duration", 0.6, 2.5, 0.05},
    {"nameplateOffsetY", "Отступ над неймплейтом", "Nameplate offset", -50, 100, 1},
    {"fallbackOffsetX", "Смещение по X без неймплейта", "Screen offset X", -300, 300, 1},
    {"fallbackOffsetY", "Смещение по Y без неймплейта", "Screen offset Y", -200, 350, 1},
}

CombatText:RegisterEvent("PLAYER_LOGIN")
CombatText:SetScript("OnEvent", function(self, event, ...)
    if event == "COMBAT_LOG_EVENT_UNFILTERED" then
        self:COMBAT_LOG_EVENT_UNFILTERED(...)
        return
    end
    self:UnregisterEvent("PLAYER_LOGIN")
    if IsAddOnLoaded("NiceDamage") then return end

    local settings = ui.Settings()
    if type(settings.combatText) ~= "table" then settings.combatText = {} end
    db = settings.combatText
    for key, value in pairs(DEFAULTS) do
        if type(db[key]) ~= type(value) and not (key == "fontName" and type(db[key]) == "number") then db[key] = value end
    end
    if not damageMotion[db.damageAnimation] then db.damageAnimation = DEFAULTS.damageAnimation end
    for _, option in ipairs(sliders) do
        local key, v = option[1], db[option[1]]
        db[key] = v == v and math.max(option[4], math.min(option[5], v)) or DEFAULTS[key]
    end
    ApplySystemDamageFont()
    self:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
    PlaceZones()
    if ui.RegisterEditFrame then
        ui.RegisterEditFrame(fallbackAnchor, L("Текст боя: исходящий", "Combat text: outgoing"), "combattext")
        ui.RegisterEditFrame(playerAnchor, L("Текст боя: входящий", "Combat text: incoming"), "combattext")
    end

    ui.CombatText.active = true
    SLASH_FOREVERUICOMBAT1 = "/fuict"
    SLASH_FOREVERUICOMBAT2 = "/nd"
    SLASH_FOREVERUICOMBAT3 = "/nicedamage"
    SlashCmdList.FOREVERUICOMBAT = function(input)
        if (input or ""):match("^%s*test%s*$") then RunTestBurst(); return end
        ui.OpenOptions("combattext")
    end
end)

ui.CombatText = {
    defaults = DEFAULTS, switches = switches, sliders = sliders, schools = SCHOOL_COLORS,
    damageAnimations = DAMAGE_ANIMATIONS,
    Apply = function() if db then ApplySystemDamageFont(); PlaceZones() end end,
    Test = function() if db then RunTestBurst() end end,
}
