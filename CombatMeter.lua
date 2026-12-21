local _, ui = ...
local ru = ui.russian
local data = ui.CombatMeterData
local art = "Interface\\AddOns\\ForeverUI\\Art\\DamageMeter"
local sprites = {
    -- rows 47-55 of the sheet are a fading shadow: cut off so the bars start right under the header
    header = { 0, 560, 0, 47 },
    row = { 272, 536, 64, 102 },
    mode = { 272, 326, 150, 204 },
    modePressed = { 328, 382, 150, 204 },
    modeHover = { 384, 438, 150, 204 },
    gear = { 440, 494, 150, 204 },
    gearPressed = { 496, 550, 150, 204 },
    gearHover = { 552, 606, 150, 204 },
    session = { 620, 698, 0, 78 },
    sessionPressed = { 700, 778, 0, 78 },
    sessionHover = { 780, 858, 0, 78 },
    collapse = { 272, 308, 207, 245 },
    collapsePressed = { 310, 346, 207, 245 },
    expand = { 348, 384, 207, 245 },
    expandPressed = { 386, 422, 207, 245 },
    collapseHover = { 424, 460, 207, 245 },
    DEATHKNIGHT = { 272, 400, 248, 376 },
    DRUID = { 402, 530, 248, 376 },
    HUNTER = { 532, 660, 248, 376 },
    MAGE = { 662, 790, 248, 376 },
    PALADIN = { 792, 920, 248, 376 },
    PRIEST = { 0, 128, 378, 506 },
    ROGUE = { 130, 258, 378, 506 },
    SHAMAN = { 260, 388, 378, 506 },
    WARLOCK = { 390, 518, 378, 506 },
    WARRIOR = { 520, 648, 378, 506 },
}
-- { data kind (1 damage, 2 healing, 3 threat), title, show the rate first, icon of the metric menu }
local THREAT = 3
local modes = {
    { 1, ru and "Урона нанесено" or "Damage done", nil, "Interface\\Icons\\Ability_MeleeDamage" },
    { 1, ru and "Урона в сек." or "Damage per second", true, "Interface\\Icons\\Spell_Fire_FlameBolt" },
    { 2, ru and "Исцелено" or "Healing done", nil, "Interface\\Icons\\Spell_Holy_FlashHeal" },
    { 2, ru and "Ед. здоровья в сек." or "Healing per second", true, "Interface\\Icons\\Spell_Holy_Renew" },
    { THREAT, ru and "Угроза" or "Threat", nil, "Interface\\Icons\\Ability_Physical_Taunt" },
}
local demoDamage = {
    { name = "Jamato Stormcaller", class = "SHAMAN", total = 2647 },
    { name = "Emillus Ustabilius", class = "HUNTER", total = 1684 },
    { name = "Bift Lance", class = "MAGE", total = 1057 },
    { name = "Zoro Santoryo", class = "PALADIN", total = 886 },
    { name = "Pavlo Vodianiy", class = "PALADIN", total = 60 },
}
local demo = { demoDamage, {
    { name = demoDamage[5].name, class = "PALADIN", total = 2622 },
    { name = demoDamage[4].name, class = "PALADIN", total = 36 },
}, {
    { name = demoDamage[4].name, class = "PALADIN", total = 18420, percent = 100, tanking = true },
    { name = demoDamage[1].name, class = "SHAMAN", total = 15110, percent = 82 },
    { name = demoDamage[3].name, class = "MAGE", total = 9870, percent = 54 },
} }
local headerHeight = 29
-- Declared before rowGap: a later declaration made it read a global `settings` that never exists.
local settings, options, dropdown
local function rowGap() return settings and settings.meterRowGap or 1 end
local rowInset, fillInset = 2, 1
local rowPadding = rowInset * 2
local headerButtonLift = 2
local minWidth, maxWidth, minRows, maxRows = 145, 600, 1, 15
ui.CombatMeterLimits = { minWidth = minWidth, maxWidth = maxWidth, minRows = minRows, maxRows = maxRows }
local minHeight = headerHeight + 18
-- Windows dock when brought edge to edge or dropped across each other; overlapMin is how much the sides
-- must line up.
local snapDistance = 3
local overlapMin = 14
local maxWindows = 10
-- Sides of the old pair docks (where the docked window sat next to its anchor), read once to migrate them.
local dockPoints = { LEFT = true, RIGHT = true, TOP = true, BOTTOM = true }
-- Active windows in creation order; removed ones wait in the pool so a new window can reuse the frame.
local windows, pool, byKey = {}, {}, {}
local editor = ForeverStockUIEditMode
local listeners = {}
-- The spell breakdown window (one, built on the first click on a player's bar).
local breakdown, openBreakdown

local function shown(region, visible)
    if visible then region:Show() else region:Hide() end
end

local function notify()
    for _, listener in ipairs(listeners) do listener() end
end

local function sprite(texture, key)
    local rect = sprites[key]
    texture:SetTexture(art)
    texture:SetTexCoord(rect[1] / 1024, rect[2] / 1024, rect[3] / 512, rect[4] / 512)
end

local function button(parent, width, height, texture, action, hint)
    local control = CreateFrame("Button", nil, parent)
    control:SetSize(width, height)
    -- The arrow and gear sprites have more transparent padding below their artwork.
    local y = (texture == "mode" or texture == "gear") and -3.5 or 0
    for _, kind in ipairs({ "Normal", "Pushed", "Highlight" }) do
        local region = control:CreateTexture(nil, "ARTWORK")
        control["Set" .. kind .. "Texture"](control, region)
        region:SetPoint("TOPLEFT", control, "TOPLEFT", 0, y)
        region:SetPoint("BOTTOMRIGHT", control, "BOTTOMRIGHT", 0, y)
    end
    sprite(control:GetNormalTexture(), texture)
    sprite(control:GetPushedTexture(), texture .. "Pressed")
    sprite(control:GetHighlightTexture(), texture .. "Hover")
    control:SetScript("OnClick", action)
    control:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(hint)
        GameTooltip:Show()
    end)
    control:SetScript("OnLeave", GameTooltip_Hide)
    return control
end

-- Number style (settings): meterNumberFormat = full | tens | hundreds | short, meterDecimals 0-2 for
-- rates and short values, meterTrimZeros drops ",0", meterSeparator groups thousands ("12 345").
local suffixes = ru and { "к", "м", "млрд" } or { "k", "m", "b" }

local function fixed(value, decimals)
    local text = ("%." .. decimals .. "f"):format(value)
    local options = settings or {}
    if decimals > 0 and options.meterTrimZeros ~= false then text = text:gsub("%.?0+$", "") end
    local sign, int, fraction = text:match("^(%-?)(%d+)(.*)$")
    if not int then return text end
    if options.meterSeparator then
        int = int:reverse():gsub("(%d%d%d)", "%1 "):reverse():gsub("^ ", "")
    end
    if ru then fraction = fraction:gsub("%.", ",") end
    return sign .. int .. fraction
end

local function numberText(amount, rate)
    amount = amount or 0
    local style = settings and settings.meterNumberFormat or "full"
    local decimals = math.max(0, math.min(2, settings and settings.meterDecimals or 1))
    if style == "short" then
        local magnitude, value, suffix = math.abs(amount), amount, ""
        if magnitude >= 1e9 then
            value, suffix = amount / 1e9, suffixes[3]
        elseif magnitude >= 1e6 then
            value, suffix = amount / 1e6, suffixes[2]
        elseif magnitude >= 1e3 then
            value, suffix = amount / 1e3, suffixes[1]
        end
        return fixed(value, (suffix ~= "" or rate) and decimals or 0) .. suffix
    end
    local step = style == "tens" and 10 or style == "hundreds" and 100 or 1
    if step > 1 then return fixed(math.floor(amount / step + 0.5) * step, 0) end
    return fixed(amount, rate and decimals or 0)
end
ui.CombatMeterNumber = numberText

local function formatValues(total, duration, rateFirst)
    local amount = numberText(total)
    local rate = numberText(total / math.max(1, duration), true)
    local second = settings and settings.meterSecondary
    if second == "none" then return rateFirst and rate or amount end
    if rateFirst then return rate .. " (" .. amount .. ")" end
    return amount .. " (" .. rate .. ")"
end

local function threatText(actor)
    return numberText(actor.total) .. " (" .. math.floor((actor.percent or 0) + 0.5) .. "%)"
end

local function rowTooltip(row)
    local actor = row.actor
    if not actor then return end
    GameTooltip:SetOwner(row, "ANCHOR_TOPLEFT")
    GameTooltip:SetText(actor.name, 1, 0.82, 0)
    GameTooltip:AddLine(row.value:GetText(), 1, 1, 1)
    if actor.tanking then GameTooltip:AddLine(ru and "Удерживает цель" or "Holding aggro", 1, 0.3, 0.2) end
    if actor.spells then
        local spells = {}
        for _, spell in pairs(actor.spells) do spells[#spells + 1] = spell end
        table.sort(spells, function(a, b) return a.total > b.total end)
        for i = 1, math.min(6, #spells) do
            local spell = spells[i]
            GameTooltip:AddDoubleLine(spell.name, numberText(spell.total), 1, 1, 1, 1, 1, 1)
        end
        if #spells > 0 then
            GameTooltip:AddLine(ru and "Щелчок — все заклинания" or "Click: every spell", 0.6, 0.6, 0.6)
        end
    end
    GameTooltip:Show()
end

local function makeRow(parent)
    local row = CreateFrame("Button", nil, parent)
    row.icon = row:CreateTexture(nil, "OVERLAY")
    row.icon:SetWidth(26)
    row.icon:SetPoint("LEFT")
    -- Solid track (the old sprite had a translucent gradient and a transparent strip below it).
    row.track = row:CreateTexture(nil, "BACKGROUND")
    row.track:SetTexture("Interface\\Buttons\\WHITE8X8")
    row.track:SetAllPoints(row)
    row.fill = row:CreateTexture(nil, "ARTWORK")
    row.fill:SetPoint("TOPLEFT", row, "TOPLEFT", fillInset, -fillInset)
    row.pinLine = row:CreateTexture(nil, "OVERLAY")
    row.pinLine:SetTexture("Interface\\Buttons\\WHITE8X8")
    row.pinLine:SetVertexColor(1, 0.82, 0.35, 0.65)
    row.pinLine:SetHeight(1)
    row.pinLine:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    row.pinLine:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, 0)
    row.pinLine:Hide()
    row.value = row:CreateFontString(nil, "OVERLAY")
    row.value:SetPoint("RIGHT", -5, 0)
    row.value:SetJustifyH("RIGHT")
    row.name = row:CreateFontString(nil, "OVERLAY")
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.name:SetPoint("RIGHT", row.value, "LEFT", -6, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row:SetScript("OnEnter", rowTooltip)
    row:SetScript("OnClick", function(self) openBreakdown(self) end)
    row:SetScript("OnLeave", GameTooltip_Hide)
    row:Hide()
    return row
end

local function playerIcon(texture, class)
    if sprites[class] then
        sprite(texture, class)
    else
        texture:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
        texture:SetTexCoord(0.06, 0.94, 0.06, 0.94)
    end
end

-- The DPS/HPS divisor (meterRateTime). "fight" (default, as Details): the segment time, the same for everyone,
-- so the per-second windows rank as the totals do. "active": the player's own active time, never under
-- MIN_ACTIVE seconds (MIN_ACTIVE_PVP in battlegrounds and arenas), exactly as Details' activity time: while the
-- fight goes on and is still shorter than that, the fight time; once it has ended, the floor even for a shorter
-- fight (the number drops after the fight, as in Details). Rows without activity (demo rows) fall back to the
-- segment time.
-- While the player is in a battleground or an arena every window uses the active time, past fights and "overall"
-- included, as Details switches to it by the current zone. The 3 s floor follows the fight's own zone (Details
-- marks the players created there).
local MIN_ACTIVE, MIN_ACTIVE_PVP = 10, 3
local function actorTime(actor, window)
    local pvpZone = data.InPvP and data.InPvP()
    local active = (pvpZone or settings and settings.meterRateTime == "active") and data.ActorTime
        and data.ActorTime(actor)
    if not active then return window.duration end
    local floor = window.combat and window.combat.pvp and MIN_ACTIVE_PVP or MIN_ACTIVE
    if data.IsLive and data.IsLive(window.combat) then floor = math.min(floor, window.duration) end
    return math.max(active, floor)
end

local function rateOf(actor, window)
    return actor.total / math.max(1, actorTime(actor, window))
end

-- The bar's value: the rate in the per-second modes, else the total.
local function barValue(actor, window, rated)
    if rated then return rateOf(actor, window) end
    return actor.total
end

local function renderRows(window)
    local mode = modes[window.config.mode]
    local threat = mode[1] == THREAT
    local rated = mode[3] and not threat
    local rows, actors = window.rows, window.actors
    local limit, count = window.visibleRows, #actors
    local offset = math.min(math.max(0, count - limit), math.max(0, window.offset))
    window.offset = offset
    local pinnedRank
    if rated and window.combat and limit > 0 and offset + limit < count then
        local player = window.combat[mode[1]][UnitGUID("player")]
        if player then
            for rank = offset + limit + 1, count do
                if actors[rank] == player then
                    pinnedRank = rank
                    break
                end
            end
        end
    end
    local max = actors[1] and barValue(actors[1], window, rated) or 1
    if max <= 0 then max = 1 end
    local fillWidth = window:GetWidth() - 2 * (rowInset + fillInset)
    for i, row in ipairs(rows) do
        local pinned = i == limit and pinnedRank ~= nil
        local rank = pinned and pinnedRank or i + offset
        local actor = i <= limit and actors[rank]
        row.actor = actor or nil
        shown(row.pinLine, pinned)
        if actor then
            local color = RAID_CLASS_COLORS[actor.class]
            local r, g, b = color and color.r or 0.72, color and color.g or 0.64, color and color.b or 0.43
            if pinned then
                row.name:SetText(("%d/%d  %s"):format(rank, count, actor.name))
            else
                row.name:SetText(("%d. %s"):format(rank, actor.name))
            end
            if threat then
                row.value:SetText(threatText(actor))
                if actor.tanking then row.value:SetTextColor(1, 0.35, 0.25) else row.value:SetTextColor(1, 1, 1) end
            else
                row.value:SetText(formatValues(actor.total, actorTime(actor, window), mode[3]))
                row.value:SetTextColor(1, 1, 1)
            end
            playerIcon(row.icon, actor.class)
            row.fill:SetVertexColor(r, g, b)
            row.fill:SetWidth(math.max(1, fillWidth * barValue(actor, window, rated) / max))
            row:Show()
        else
            row:Hide()
        end
    end
end

local function render(window)
    renderRows(window)
    shown(window.empty, window.visibleRows > 0 and #window.actors == 0)
end

local function updateHeader(window)
    local width = window:GetWidth()
    local live = data.GetLiveDuration()
    local showClock = width >= 225 and live ~= nil
    if showClock then
        local seconds = math.floor(live)
        window.clock:SetFormattedText("[%02d:%02d]", math.floor(seconds / 60), seconds % 60)
    end
    if window.headerWidth == width and window.headerClock == showClock then return end
    window.headerWidth, window.headerClock = width, showClock
    shown(window.clock, showClock)
    shown(window.title, width >= 180)
    window.sessionButton:SetWidth(width < 180 and 36 or 50)
    window.modeButton:ClearAllPoints()
    if showClock then
        window.modeButton:SetPoint("LEFT", window.clock, "RIGHT", 4, headerButtonLift)
    else
        window.modeButton:SetPoint("LEFT", window.header, "LEFT", 4, headerButtonLift)
    end
end

local function sessionLabel(id)
    if id == -1 then return ru and "В" or "O" end
    return ru and "Т" or "C"
end

-- The fight list of the session menu: the fight going on first, then the ended ones, newest first; 10 at most, so
-- when a fight starts the oldest one leaves the list and the new one is number 1.
local HISTORY = 10
local fights = {}
local function fightList()
    wipe(fights)
    local live = data.GetSegment(0)
    if live and data.IsLive and data.IsLive(live) then fights[1] = live end
    for _, segment in ipairs(data.history) do
        if #fights >= HISTORY then break end
        if segment ~= fights[1] then fights[#fights + 1] = segment end
    end
    return fights
end

local function currentSegment(window)
    if window.segment then
        for i, segment in ipairs(fightList()) do
            if segment == window.segment then
                -- The button shows the fight's number, which grows as new fights come.
                local label = tostring(i)
                if window.sessionText:GetText() ~= label then window.sessionText:SetText(label) end
                return segment
            end
        end
        window.segment, window.offset = nil, 0
        window.sessionText:SetText(sessionLabel(window.config.session))
    end
    return data.GetSegment(window.config.session)
end

---------------------------------------------------------------------------------------------------
-- Threat: read live from the client for the hostile target (or focus) against every group member.
---------------------------------------------------------------------------------------------------
local threatSeen = {}
local function threatUnit(actors, pool, unit, mob)
    if not UnitExists(unit) then return end
    local guid = UnitGUID(unit)
    if not guid or threatSeen[guid] then return end
    threatSeen[guid] = true
    local tanking, _, scaled, _, value = UnitDetailedThreatSituation(unit, mob)
    if type(value) ~= "number" or value <= 0 then return end
    local _, class = UnitClass(unit)
    local index = #actors + 1
    local actor = pool[index] or {}
    pool[index] = actor
    actor.name, actor.class = UnitName(unit) or "?", UnitIsPlayer(unit) and class or nil
    actor.total, actor.percent, actor.tanking = value / 100, scaled or 0, tanking and true or nil
    actors[index] = actor
end

local function collectThreat(actors, pool)
    local mob
    for _, unit in ipairs({ "target", "focus" }) do
        if UnitExists(unit) and UnitCanAttack("player", unit) and not UnitIsDead(unit) then mob = unit break end
    end
    if not mob then return end
    wipe(threatSeen)
    local raid = GetNumRaidMembers()
    if raid > 0 then
        for i = 1, raid do
            threatUnit(actors, pool, "raid" .. i, mob)
            threatUnit(actors, pool, "raidpet" .. i, mob)
        end
    else
        threatUnit(actors, pool, "player", mob)
        threatUnit(actors, pool, "pet", mob)
        for i = 1, GetNumPartyMembers() do
            threatUnit(actors, pool, "party" .. i, mob)
            threatUnit(actors, pool, "partypet" .. i, mob)
        end
    end
    return UnitName(mob)
end

local function sortActors(a, b)
    if a.total == b.total then return a.name < b.name end
    return a.total > b.total
end

local sortWindow
local function sortByRate(a, b)
    local ra, rb = rateOf(a, sortWindow), rateOf(b, sortWindow)
    if ra == rb then return sortActors(a, b) end
    return ra > rb
end

-- Fills window.actors with the window's rows sorted as shown (never the demo rows); returns the threat target's name.
local function collect(window)
    local mode = modes[window.config.mode]
    local actors = window.actors
    wipe(actors)
    local mob
    if mode[1] == THREAT then
        window.threatPool = window.threatPool or {}
        mob = collectThreat(actors, window.threatPool)
    else
        local combat = currentSegment(window)
        if combat ~= window.combat then window.combat, window.offset = combat, 0 end
        window.duration = data.GetDuration(combat)
        if combat then
            for _, actor in pairs(combat[mode[1]]) do actors[#actors + 1] = actor end
        end
    end
    if mode[3] and mode[1] ~= THREAT then
        sortWindow = window
        table.sort(actors, sortByRate)
        sortWindow = nil
    else
        table.sort(actors, sortActors)
    end
    return mob
end

local function refresh(window)
    if not window:IsShown() then return end
    updateHeader(window)
    if window.config.collapsed then return end
    local mode = modes[window.config.mode]
    local actors = window.actors
    local mob = collect(window)
    if mode[1] == THREAT then
        local title = mob and (mode[2] .. ": " .. mob) or mode[2]
        if window.titleText ~= title then
            window.titleText = title
            window.title:SetText(title)
        end
        window.empty:SetText(mob and (ru and "Нет угрозы" or "No threat")
            or (ru and "Нет враждебной цели" or "No hostile target"))
    else
        window.empty:SetText(ru and "Нет данных о бое" or "No combat data")
    end
    if #actors == 0 and editor and editor:IsShown() then
        window.duration = 29
        for i, actor in ipairs(demo[mode[1]]) do actors[i] = actor end
    end
    render(window)
end

local function rowStep()
    return math.max(settings.meterRowHeight, settings.meterTextSize) + rowGap()
end

local function heightForRows(rows)
    return headerHeight + rows * rowStep() + rowPadding
end

local function updateRows(window, previewRows)
    local step, height = rowStep(), settings.meterRowHeight
    local limit = previewRows or math.max(0,
        math.min(maxRows, math.floor((window:GetHeight() - headerHeight - rowPadding + 0.001) / step)))
    window.visibleRows = limit
    for i = #window.rows + 1, limit do
        local row = makeRow(window.content)
        if previewRows then row:EnableMouse(false) end
        window.rows[i] = row
    end
    local font = type(NUMBERFONT) == "string" and NUMBERFONT or STANDARD_TEXT_FONT
    local fill = ui.MediaPath("meterbar", settings.meterBarTexture, true) or ui.MediaPath("meterbar", 1, true)
    for index, row in ipairs(window.rows) do
        row.owner = window
        local y = -rowInset - (index - 1) * step - (step - rowGap() - height) / 2
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", window.content, "TOPLEFT", rowInset, y)
        row:SetPoint("TOPRIGHT", window.content, "TOPRIGHT", -rowInset, y)
        row:SetHeight(height)
        -- Class sprites are square: the icon follows the row height in both directions.
        local iconSize = math.min(26, height)
        row.icon:SetSize(iconSize, iconSize)
        row.fill:SetHeight(height - 2 * fillInset)
        row.fill:SetTexture(fill)
        local track = settings.meterRowColor or { 0.06, 0.06, 0.07, 1 }
        row.track:SetVertexColor(track[1], track[2], track[3], track[4] or 1)
        row.name:SetFont(font, settings.meterTextSize, "OUTLINE")
        row.value:SetFont(font, settings.meterTextSize, "OUTLINE")
    end
end

local function updateBackground(texture)
    texture:SetTexture(ui.MediaPath("meterbackground", settings.meterBackgroundTexture, true)
        or ui.MediaPath("meterbackground", 1, true))
    texture:SetAlpha(settings.meterBackground / 100)
end

local function bounded(value, low, high, fallback)
    if type(value) ~= "number" or value ~= value then return fallback end
    return math.max(low, math.min(high, value))
end

-- Windows inside a group may stretch past the single-window limits to span their neighbours.
local spanLimit = 1600

local function expandedHeight(window)
    return bounded(window.config.height, minHeight, spanLimit, heightForRows(settings[window.rowsKey]))
end

-- The size a window asks for, and the size it shows (a collapsed window is only its header).
local function configSize(window)
    return bounded(window.config.width, minWidth, spanLimit, settings.meterWidth), expandedHeight(window)
end

local function shownSize(window)
    local width, height = configSize(window)
    return width, window.config.collapsed and headerHeight or height
end

local function ratioToParent(window)
    return window:GetEffectiveScale() / UIParent:GetEffectiveScale()
end

local function windowPosition(window)
    local right, top = window:GetRight(), window:GetTop()
    if not right or not top then return end
    local ratio = ratioToParent(window)
    return { right * ratio - UIParent:GetRight(), top * ratio - UIParent:GetTop() }
end

local function placeWindow(window)
    local position = window.placement.position
    if type(position) ~= "table" or type(position[1]) ~= "number" or type(position[2]) ~= "number"
        or math.abs(position[1]) == math.huge or math.abs(position[2]) == math.huge
        or position[1] ~= position[1] or position[2] ~= position[2] then return end
    local ratio = ratioToParent(window)
    window:ClearAllPoints()
    window:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", position[1] / ratio, position[2] / ratio)
end

local function preserveDefaultPosition(window)
    local entry = window.editEntry
    if entry and not entry.points then entry.points = { { window:GetPoint() } } end
end

-- Top-left corner of a window in UIParent units.
local function topLeft(window)
    local left, top = window:GetLeft(), window:GetTop()
    if not left or not top then return end
    local ratio = ratioToParent(window)
    return left * ratio, top * ratio
end

-- The same corner read from the saved placement (frames may not be measured yet right after login).
local function placedTopLeft(window)
    local position = window.placement.position
    if type(position) ~= "table" or type(position[1]) ~= "number" or type(position[2]) ~= "number" then
        return topLeft(window)
    end
    local width = shownSize(window)
    return position[1] + UIParent:GetRight() - width * ratioToParent(window), position[2] + UIParent:GetTop()
end

-- Saves a placement that puts the window's top-left corner at x, y (UIParent units).
local function moveTo(window, x, y)
    if not x or not y then return placeWindow(window) end
    local width = shownSize(window)
    window.placement.position = { x + width * ratioToParent(window) - UIParent:GetRight(), y - UIParent:GetTop() }
    placeWindow(window)
end

---------------------------------------------------------------------------------------------------
-- Docking: windows glue into groups of rows and columns (tree in CombatMeterGroups.lua). The first window of
-- the tree (the top-left one) is the lead: it keeps the placement and every other member hangs off it.
---------------------------------------------------------------------------------------------------
local G = ui.CombatMeterGroups
local groups = {}

local function saveGroups()
    local saved = {}
    for i, group in ipairs(groups) do
        saved[i] = G.Serialize(group.tree, function(window) return window.key end)
    end
    settings.combatMeters.groups = saved
end

local function freeWindow(window)
    window.group = nil
    if window.editEntry then window.editEntry.docked = nil end
    window:SetClampRectInsets(0, 0, 0, 0)
    window:SetClampedToScreen(true)
end

-- A free window goes back to the single-window limits.
local function clampSingle(window)
    local config = window.config
    if type(config.width) == "number" then config.width = math.min(config.width, maxWidth) end
    if type(config.height) == "number" then config.height = math.min(config.height, heightForRows(maxRows)) end
end

local function dropGroup(group)
    for i, active in ipairs(groups) do
        if active == group then table.remove(groups, i) break end
    end
    for _, window in ipairs(group.members) do window.group = nil end
end

-- Makes a group of a tree; a lone window is set free and nil returned.
local function adopt(tree)
    local members = G.Leaves(tree)
    if #members < 2 then
        if members[1] then freeWindow(members[1]) end
        return
    end
    local group = { tree = tree, members = members, lead = members[1] }
    groups[#groups + 1] = group
    for i, window in ipairs(members) do
        window.group = group
        if window.editEntry then window.editEntry.docked = i > 1 or nil end
    end
    return group
end

-- Shares sizes along rows and columns; the subtree holding `pinned` keeps its size, the others follow.
local function refit(group, pinned)
    pinned = pinned or group.lead
    local width, height = G.Natural(group.tree, configSize, pinned)
    G.Fit(group.tree, width, height, configSize, pinned, function(window, w, h)
        window.config.width = bounded(w, minWidth, spanLimit, w)
        window.config.height = bounded(h, minHeight, spanLimit, h)
    end)
end

-- Hangs every member off the lead; x, y (UIParent units) moves the group's top-left corner there.
local function placeGroup(group, x, y)
    local lead = group.lead
    local spots, width, height = G.Offsets(group.tree, shownSize)
    for _, window in ipairs(group.members) do
        if window ~= lead then
            local spot = spots[window]
            window:SetClampRectInsets(0, 0, 0, 0)
            window:SetClampedToScreen(false)
            window:ClearAllPoints()
            window:SetPoint("TOPLEFT", lead, "TOPLEFT", spot.x, -spot.y)
        end
    end
    lead:SetClampRectInsets(0, width - spots[lead].w, 0, -(height - spots[lead].h))
    lead:SetClampedToScreen(true)
    if x and y then moveTo(lead, x, y) else placeWindow(lead) end
end

local function layout(window)
    local config = window.config
    local width, height = shownSize(window)
    window:SetMaxResize(maxWidth, heightForRows(maxRows))
    window:SetSize(width, height)
    shown(window.content, not config.collapsed)
    local collapse = config.collapsed and "expand" or "collapse"
    sprite(window.collapse:GetNormalTexture(), collapse)
    sprite(window.collapse:GetPushedTexture(), collapse .. "Pressed")
    updateBackground(window.background)
    updateHeader(window)
    updateRows(window)
    shown(window, settings.meterEnabled)
    refresh(window)
    local group = window.group
    if group and not group.busy then placeGroup(group) end
    if ui.RefreshEditLayout then ui.RefreshEditLayout() end
end

-- Lays out every member, then puts `keep` (a member) with its top-left at kx, ky.
local function settle(group, keep, kx, ky)
    group.busy = true
    for _, window in ipairs(group.members) do layout(window) end
    group.busy = nil
    local x, y
    if kx and ky then
        local spots = G.Offsets(group.tree, shownSize)
        local ratio = ratioToParent(group.lead)
        x, y = kx - spots[keep].x * ratio, ky + spots[keep].y * ratio
    end
    placeGroup(group, x, y)
end

-- Takes a window out of its group. The rest stay where they are and regroup by what still touches.
local function undock(window)
    local group = window and window.group
    if not group then return end
    local spots = G.Offsets(group.tree, shownSize)
    local lx, ly = topLeft(group.lead)
    local ratio = ratioToParent(group.lead)
    local wx, wy = topLeft(window)
    dropGroup(group)
    local items = {}
    for _, member in ipairs(group.members) do
        if member ~= window then
            local spot = spots[member]
            items[#items + 1] = { leaf = member, x = spot.x, y = spot.y, w = spot.w, h = spot.h }
        end
    end
    local function free(member, x, y)
        freeWindow(member)
        clampSingle(member)
        layout(member)
        moveTo(member, x, y)
    end
    free(window, wx, wy)
    for _, tree in ipairs(G.Split(items)) do
        local first = G.Leaves(tree)[1]
        local spot = spots[first]
        local x, y = lx and lx + spot.x * ratio, ly and ly - spot.y * ratio
        local rest = adopt(tree)
        if rest then settle(rest, first, x, y) else free(first, x, y) end
    end
    saveGroups()
end

-- target: a free window or a group; side: where the window goes next to it. The window spans that whole side.
local function attach(window, target, side, keep, kx, ky)
    local group = target.members and target
    keep = keep or (group and group.lead or target)
    if not kx then kx, ky = topLeft(keep) end
    if group then dropGroup(group) end
    local scale = keep:GetScale()
    window.placement.scale = scale
    window:SetScale(scale)
    local joined = adopt(G.Join(group and group.tree or target, window, side))
    refit(joined, keep)
    settle(joined, keep, kx, ky)
    saveGroups()
end

local function edges(window)
    local left, right, top, bottom = window:GetLeft(), window:GetRight(), window:GetTop(), window:GetBottom()
    if not left or not right or not top or not bottom then return end
    local ratio = ratioToParent(window)
    return left * ratio, right * ratio, top * ratio, bottom * ratio
end

-- Outer box of a free window or of a whole group.
local function unitEdges(unit)
    if not unit.members then return edges(unit) end
    local left, right, top, bottom
    for _, window in ipairs(unit.members) do
        local l, r, t, b = edges(window)
        if not l then return end
        left, right = math.min(left or l, l), math.max(right or r, r)
        top, bottom = math.max(top or t, t), math.min(bottom or b, b)
    end
    return left, right, top, bottom
end

local function unitReady(unit)
    for _, window in ipairs(unit.members or { unit }) do
        if not window:IsVisible() or window.interaction then return false end
    end
    return true
end

local function snapWindow(window)
    if window.group or not window:IsVisible() then return end
    local left, right, top, bottom = edges(window)
    if not left then return end
    local units = {}
    for _, group in ipairs(groups) do units[#units + 1] = group end
    for _, peer in ipairs(windows) do
        if peer ~= window and not peer.group then units[#units + 1] = peer end
    end
    local side, target, nearest = nil, nil, snapDistance
    for _, unit in ipairs(units) do
        local peerLeft, peerRight, peerTop, peerBottom
        if unitReady(unit) then peerLeft, peerRight, peerTop, peerBottom = unitEdges(unit) end
        if peerLeft then
            -- How far the window reaches into the peer from each side (negative = gap between them).
            local depth = {
                LEFT = right - peerLeft, RIGHT = peerRight - left,
                TOP = peerTop - bottom, BOTTOM = top - peerBottom,
            }
            local function consider(candidate, distance)
                if distance <= nearest then side, target, nearest = candidate, unit, distance end
            end
            if depth.LEFT > 0 and depth.RIGHT > 0 and depth.TOP > 0 and depth.BOTTOM > 0 then
                -- Dropped across the peer: dock on the side it went in least.
                local best
                for _, candidate in ipairs({ "LEFT", "RIGHT", "TOP", "BOTTOM" }) do
                    if not best or depth[candidate] < depth[best] then best = candidate end
                end
                consider(best, 0)
            else
                local overlapY = math.min(overlapMin, (top - bottom) / 2, (peerTop - peerBottom) / 2)
                local function near(candidate)
                    local gap = -depth[candidate]
                    if gap >= 0 then consider(candidate, gap) end
                end
                if math.min(top, peerTop) - math.max(bottom, peerBottom) >= overlapY then
                    near("LEFT")
                    near("RIGHT")
                end
                if math.min(right, peerRight) - math.max(left, peerLeft) >= overlapMin then
                    near("TOP")
                    near("BOTTOM")
                end
            end
        end
    end
    if side then attach(window, target, side) end
end

-- Grip drag of a docked window: its neighbours follow and the group's top-left corner stays put.
local function resizeDock(window)
    local drag, group = window.dockResize, window.group
    if not group then return end
    local x, y = GetCursorPosition()
    local scale = window:GetEffectiveScale()
    local width = bounded(drag.width + (x - drag.x) / scale, minWidth, spanLimit)
    local height = bounded(drag.height - (y - drag.y) / scale, minHeight, spanLimit)
    if math.abs(width - window:GetWidth()) < 0.01 and math.abs(height - window:GetHeight()) < 0.01 then return end
    window.config.width, window.config.height = width, height
    refit(group, window)
    settle(group, group.lead, drag.left, drag.top)
end

local function groupBusy(window)
    for _, member in ipairs(window.group and window.group.members or { window }) do
        if member.interaction then return true end
    end
    return false
end

local function startInteraction(window, sizing)
    if groupBusy(window) or (sizing and window.config.collapsed) then return end
    local group = window.group
    local left, top
    if sizing and group then
        left, top = topLeft(group.lead)
        if not left then return end
    end
    -- Shift + drag on any header carries the whole group: the lead moves and the others hang off it.
    if not sizing and group and IsShiftKeyDown() then
        local lead = group.lead
        preserveDefaultPosition(lead)
        if lead.editEntry then lead.editEntry.moving = true end
        window.interaction, window.carried = "group", lead
        lead:StartMoving()
        return
    end
    preserveDefaultPosition(window)
    if window.editEntry then window.editEntry.moving = true end
    window.interaction = sizing and "size" or "move"
    if left then
        local x, y = GetCursorPosition()
        window.dockResize = { x = x, y = y, width = window:GetWidth(), height = window:GetHeight(),
            left = left, top = top }
        window:SetScript("OnUpdate", resizeDock)
    elseif sizing then
        window:StartSizing("BOTTOMRIGHT")
    else
        undock(window)
        window:StartMoving()
    end
end

local function stopInteraction(window)
    local interaction = window.interaction
    if not interaction then return end
    local resizedDock = window.dockResize
    if interaction == "group" then
        local lead = window.carried
        window.carried = nil
        lead:StopMovingOrSizing()
        lead:SetUserPlaced(false)
        lead.placement.position = windowPosition(lead) or lead.placement.position
        placeWindow(lead)
        if lead.editEntry then lead.editEntry.moving = nil end
    elseif resizedDock then
        if window:IsVisible() then resizeDock(window) end
        window:SetScript("OnUpdate", nil)
        window.dockResize = nil
        local lead = window.group and window.group.lead
        if lead then
            lead.placement.position = windowPosition(lead) or lead.placement.position
            placeWindow(lead)
        end
    else
        window:StopMovingOrSizing()
        window:SetUserPlaced(false)
        if interaction == "size" then
            window.config.width, window.config.height = window:GetWidth(), window:GetHeight()
        end
        window.placement.position = windowPosition(window) or window.placement.position
        placeWindow(window)
        if interaction == "move" then snapWindow(window) end
    end
    window.interaction = nil
    if window.editEntry then window.editEntry.moving = nil end
    if ui.RefreshEditLayout then ui.RefreshEditLayout() end
end

-- A group shares one scale; the lead's top-right corner stays where it is.
local function setWindowScale(window, value)
    local group = window.group
    local lead = group and group.lead or window
    preserveDefaultPosition(lead)
    lead.placement.position = windowPosition(lead) or lead.placement.position
    for _, member in ipairs(group and group.members or { window }) do
        member.placement.scale = value
        member:SetScale(value)
    end
    placeWindow(lead)
    if group then placeGroup(group) end
    if ui.RefreshEditLayout then ui.RefreshEditLayout() end
end

---------------------------------------------------------------------------------------------------
-- Spell breakdown, as Details' player window: a click on a player's bar opens their spells as bars, the biggest
-- first, with the total, the per-second value (same divisor as the player's row) and the share of the player's
-- total; the tooltip of a spell shows hits, critical hits, the average and the biggest hit. The window follows the
-- fight its meter window shows and refreshes with it.
---------------------------------------------------------------------------------------------------
local BREAKDOWN_WIDTH, BREAKDOWN_ROWS, BREAKDOWN_SUMMARY = 340, 12, 20
local meleeIcon = "Interface\\Icons\\INV_Sword_04"

local function spellIcon(id)
    if id == 0 then return meleeIcon end
    local icon = id and GetSpellInfo and select(3, GetSpellInfo(id))
    return icon or "Interface\\Icons\\INV_Misc_QuestionMark"
end

local function percentText(part, whole)
    return fixed(whole > 0 and part / whole * 100 or 0, 1) .. "%"
end

local function spellTooltip(row)
    local spell = row.spell
    if not spell then return end
    GameTooltip:SetOwner(row, "ANCHOR_TOPLEFT")
    GameTooltip:SetText(spell.name, 1, 0.82, 0)
    GameTooltip:AddLine(row.value:GetText(), 1, 1, 1)
    local hits = spell.hits or 0
    if hits > 0 then
        local healing = breakdown and breakdown.kind == 2
        GameTooltip:AddDoubleLine(healing and (ru and "Исцелений" or "Heals") or (ru and "Попаданий" or "Hits"),
            tostring(hits), 1, 0.82, 0, 1, 1, 1)
        GameTooltip:AddDoubleLine(ru and "Критических" or "Critical",
            (spell.crits or 0) .. " (" .. percentText(spell.crits or 0, hits) .. ")", 1, 0.82, 0, 1, 1, 1)
        GameTooltip:AddDoubleLine(ru and "В среднем" or "Average", numberText(spell.total / hits), 1, 0.82, 0, 1, 1, 1)
        GameTooltip:AddDoubleLine(ru and "Самое большое" or "Biggest", numberText(spell.max or 0), 1, 0.82, 0, 1, 1, 1)
    end
    GameTooltip:Show()
end

local function renderBreakdown(b)
    local list, limit = b.list, b.visible or 0
    b.offset = math.min(math.max(0, #list - limit), math.max(0, b.offset))
    local top = list[1] and list[1].total or 1
    if top <= 0 then top = 1 end
    local whole = b.actor and b.actor.total or 0
    local color = b.actor and RAID_CLASS_COLORS and RAID_CLASS_COLORS[b.actor.class]
    local r, g, bl = color and color.r or 0.72, color and color.g or 0.64, color and color.b or 0.43
    local fillWidth = b:GetWidth() - 2 * (rowInset + fillInset)
    for i, row in ipairs(b.rows) do
        local rank = i + b.offset
        local spell = i <= limit and list[rank]
        row.spell = spell or nil
        if spell then
            row.name:SetText(("%d. %s"):format(rank, spell.name))
            row.value:SetText(formatValues(spell.total, b.time, b.rated) .. "  " .. percentText(spell.total, whole))
            row.value:SetTextColor(1, 1, 1)
            row.icon:SetTexture(spellIcon(spell.id))
            row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            row.fill:SetVertexColor(r, g, bl)
            row.fill:SetWidth(math.max(1, fillWidth * spell.total / top))
            row:Show()
        else
            row:Hide()
        end
    end
    shown(b.empty, #list == 0)
end

local function refreshBreakdown()
    local b = breakdown
    if not b or not b:IsShown() then return end
    -- Follows the fight its meter window shows while that window still shows the same kind.
    local source = b.source
    local mode = source and not source.removed and modes[source.config.mode]
    if mode and mode[1] == b.kind then
        if source.combat then b.segment = source.combat end
        b.rated = mode[3]
    end
    local segment = b.segment
    local actor = segment and segment[b.kind] and segment[b.kind][b.guid]
    b.actor = actor
    wipe(b.list)
    if actor and actor.spells then
        for _, spell in pairs(actor.spells) do b.list[#b.list + 1] = spell end
    end
    table.sort(b.list, sortActors)
    local clock = b.clock
    clock.combat, clock.duration = segment, data.GetDuration(segment)
    b.time = actor and actorTime(actor, clock) or 0
    if actor then
        b.summary:SetText((ru and "Всего: " or "Total: ") .. formatValues(actor.total, b.time, b.rated)
            .. (ru and ", время: " or ", time: ") .. math.floor(b.time + 0.5) .. (ru and " с" or " s"))
    else
        b.summary:SetText("")
    end
    local want = math.max(1, math.min(BREAKDOWN_ROWS, #b.list))
    if b.visible ~= want then
        b.visible = want
        b:SetHeight(headerHeight + BREAKDOWN_SUMMARY + want * rowStep() + rowPadding)
        updateRows(b, want)
        for _, row in ipairs(b.rows) do
            if not row.spellRow then
                row.spellRow = true
                row:EnableMouse(true)
                row:SetScript("OnEnter", spellTooltip)
                row:SetScript("OnClick", nil)
            end
        end
    end
    renderBreakdown(b)
end

local function buildBreakdown()
    local b = CreateFrame("Frame", "ForeverStockUIMeterBreakdown", UIParent)
    b:SetFrameStrata("MEDIUM")
    b:SetClampedToScreen(true)
    b:SetMovable(true)
    b:EnableMouse(true)
    b:EnableMouseWheel(true)
    b:SetWidth(BREAKDOWN_WIDTH)
    b:Hide()
    b.rows, b.list, b.offset, b.clock = {}, {}, 0, {}
    local header = CreateFrame("Frame", nil, b)
    header:SetPoint("TOPLEFT")
    header:SetPoint("TOPRIGHT")
    header:SetHeight(headerHeight)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function() b:StartMoving() end)
    header:SetScript("OnDragStop", function()
        b:StopMovingOrSizing()
        b:SetUserPlaced(false)
    end)
    local art = header:CreateTexture(nil, "ARTWORK")
    sprite(art, "header")
    art:SetAllPoints(header)
    local W = ui.Widgets
    local close
    if W and W.CloseButton then
        close = W.CloseButton(header, function() b:Hide() end, 20)
    else
        close = CreateFrame("Button", nil, header)
        close:SetSize(20, 20)
        close:SetScript("OnClick", function() b:Hide() end)
    end
    close:SetPoint("RIGHT", header, "RIGHT", -6, headerButtonLift)
    b.close = close
    b.title = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    b.title:SetPoint("LEFT", header, "LEFT", 8, 0)
    b.title:SetPoint("RIGHT", close, "LEFT", -4, -headerButtonLift)
    b.title:SetJustifyH("LEFT")
    b.title:SetWordWrap(false)
    local body = CreateFrame("Frame", nil, b)
    body:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, 0)
    body:SetPoint("BOTTOMRIGHT")
    b.background = body:CreateTexture(nil, "BACKGROUND")
    b.background:SetAllPoints(body)
    b.summary = body:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.summary:SetPoint("TOPLEFT", 6, -4)
    b.summary:SetPoint("TOPRIGHT", -6, -4)
    b.summary:SetJustifyH("LEFT")
    b.summary:SetWordWrap(false)
    b.content = CreateFrame("Frame", nil, body)
    b.content:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -BREAKDOWN_SUMMARY)
    b.content:SetPoint("BOTTOMRIGHT")
    b.empty = b.content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    b.empty:SetPoint("CENTER")
    b.empty:SetText(ru and "В этом бою у игрока нет данных" or "No data for this player in this fight")
    b:SetScript("OnMouseWheel", function(self, delta)
        self.offset = self.offset - delta
        renderBreakdown(self)
    end)
    -- Escape closes it, as other windows.
    if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, b:GetName()) end
    updateBackground(b.background)
    breakdown = b
    return b
end

-- Beside the meter window (or its whole group): on the left when there is room, else on the right.
local function placeBreakdown(b, window)
    local left, right, top = unitEdges(window.group or window)
    b:ClearAllPoints()
    if not left then
        b:SetPoint("CENTER", UIParent, "CENTER")
        return
    end
    local ratio = ratioToParent(b)
    if left - BREAKDOWN_WIDTH * ratio - 4 >= 0 then
        b:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", (left - 4) / ratio, top / ratio)
    else
        b:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", (right + 4) / ratio, top / ratio)
    end
end

-- A click on a player's bar; a second click on the same player closes the window. Threat and demo rows have no
-- spells: the click only shows their tooltip, as before.
function openBreakdown(row)
    local actor, window = row.actor, row.owner
    local mode = window and window.config and modes[window.config.mode]
    local combat = window and window.combat
    if not actor or not actor.spells or not mode or mode[1] == THREAT or not combat then return rowTooltip(row) end
    local kind, guid = mode[1], nil
    for key, candidate in pairs(combat[kind]) do
        if candidate == actor then guid = key break end
    end
    if not guid then return rowTooltip(row) end
    local b = breakdown or buildBreakdown()
    if b:IsShown() and b.guid == guid and b.kind == kind and b.segment == combat then
        b:Hide()
        return
    end
    b.guid, b.kind, b.segment, b.source, b.rated, b.offset, b.visible = guid, kind, combat, window, mode[3], 0, nil
    local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[actor.class]
    b.title:SetText(actor.name .. ": " .. modes[kind == 2 and 3 or 1][2])
    b.title:SetTextColor(color and color.r or 1, color and color.g or 0.82, color and color.b or 0)
    b:SetScale(window:GetScale())
    b:Show()
    placeBreakdown(b, window)
    refreshBreakdown()
end

---------------------------------------------------------------------------------------------------
-- Report to chat (as Details): a title with the metric and the fight, then the window's top rows (rank, name,
-- value as shown and the share of the whole), meterReportLines of them, into the chosen chat channel.
---------------------------------------------------------------------------------------------------
local REPORT_COUNTS = { 3, 5, 10, 15, 25 }
local reportChannels = {
    { "SAY", ru and "Сказать" or "Say" },
    { "PARTY", ru and "Группа" or "Party" },
    { "RAID", ru and "Рейд" or "Raid" },
    { "BATTLEGROUND", ru and "Поле боя" or "Battleground" },
    { "GUILD", ru and "Гильдия" or "Guild" },
    { "OFFICER", ru and "Офицеры" or "Officers" },
    { "WHISPER", ru and "Шёпот цели" or "Whisper target" },
}

local function clockText(seconds)
    seconds = math.floor(seconds or 0)
    return ("%02d:%02d"):format(math.floor(seconds / 60), seconds % 60)
end

local function channelReady(channel)
    if channel == "PARTY" then return GetNumPartyMembers() > 0 or GetNumRaidMembers() > 0 end
    if channel == "RAID" then return GetNumRaidMembers() > 0 end
    if channel == "BATTLEGROUND" then
        local _, kind
        if IsInInstance then _, kind = IsInInstance() end
        return kind == "pvp"
    end
    if channel == "GUILD" or channel == "OFFICER" then return IsInGuild() and true or false end
    if channel == "WHISPER" then
        return UnitIsPlayer("target") and not UnitIsUnit("target", "player") and true or false
    end
    return true
end

local function reportCount()
    return math.max(1, math.min(25, math.floor(tonumber(settings.meterReportLines) or 5)))
end

local function reportLines(window, count)
    local mode = modes[window.config.mode]
    local mob = collect(window)
    local actors, lines = window.actors, {}
    if #actors == 0 then return lines end
    if mode[1] == THREAT then
        lines[1] = ("ForeverUI: %s — %s"):format(mode[2], mob or "?")
    else
        local fight = window.combat == data.GetSegment(-1) and (ru and "Все бои" or "Overall")
            or window.combat.name or (ru and "Бой" or "Fight")
        lines[1] = ("ForeverUI: %s — %s [%s]"):format(mode[2], fight, clockText(window.duration))
    end
    local whole = 0
    for _, actor in ipairs(actors) do whole = whole + actor.total end
    for i = 1, math.min(count, #actors) do
        local actor = actors[i]
        local value
        if mode[1] == THREAT then
            value = threatText(actor)
        else
            value = formatValues(actor.total, actorTime(actor, window), mode[3]) .. ", "
                .. percentText(actor.total, whole)
        end
        lines[#lines + 1] = ("%d. %s %s"):format(i, actor.name, value)
    end
    return lines
end

local function sendReport(window, channel)
    local lines = reportLines(window, reportCount())
    -- collect() dropped the demo rows of Edit Mode: draw the window again.
    refresh(window)
    local say = ui.Print or print
    if #lines == 0 then
        say(ru and "Нечего отправить: в окне нет данных." or "Nothing to report: the window has no data.")
        return
    end
    if not channelReady(channel) then
        say(ru and "Этот канал сейчас недоступен." or "That channel is not available now.")
        return
    end
    local target = channel == "WHISPER" and UnitName("target") or nil
    for _, line in ipairs(lines) do SendChatMessage(line, channel, nil, target) end
end

local function setReportCount(count)
    if ui.SetOption then ui.SetOption("meter", "meterReportLines", count) end
    settings.meterReportLines = count
end

-- Submenu (the client menu has two levels only): the channels, then how many lines.
local function reportMenu(window)
    local list = { { text = ru and "Куда" or "Where", isTitle = true, notCheckable = true } }
    for _, channel in ipairs(reportChannels) do
        local key = channel[1]
        list[#list + 1] = { text = channel[2], notCheckable = true, disabled = not channelReady(key),
            func = function() sendReport(window, key) end }
    end
    list[#list + 1] = { text = ru and "Сколько строк" or "How many lines", isTitle = true, notCheckable = true }
    local current = reportCount()
    for _, count in ipairs(REPORT_COUNTS) do
        list[#list + 1] = { text = tostring(count), checked = current == count,
            func = function() setReportCount(count) end }
    end
    return list
end

-- A menu line with an icon before its text.
local function iconText(icon, text)
    return "|T" .. icon .. ":16:16:0:0|t " .. text
end

-- Menus of the header buttons close on a mouse press anywhere outside them (the 3.3.5 menu only closes on its own
-- timer). A watcher polls the buttons while the menu is shown, as the bag search box does; a press on the button that
-- opened the menu is left to the button itself (its click closes the menu in openMenu).
local menuWatch = CreateFrame("Frame")
menuWatch:Hide()
local menuAnchor, menuWasDown

local function mouseDown()
    if not IsMouseButtonDown then return false end
    return (IsMouseButtonDown("LeftButton") or IsMouseButtonDown("RightButton")
        or IsMouseButtonDown("MiddleButton")) and true or false
end

local function mouseOn(frame)
    if not frame or not frame:IsVisible() then return false end
    if frame.IsMouseOver then return frame:IsMouseOver() and true or false end
    return MouseIsOver and MouseIsOver(frame) and true or false
end

local function overMenu()
    for level = 1, UIDROPDOWNMENU_MAXLEVELS or 2 do
        if mouseOn(_G["DropDownList" .. level]) then return true end
    end
    return mouseOn(menuAnchor)
end

menuWatch:SetScript("OnUpdate", function(self)
    local list = DropDownList1
    if not list or not list:IsShown() then
        self:Hide()
        return
    end
    local down = mouseDown()
    if down and not menuWasDown and not overMenu() then
        CloseDropDownMenus()
        self:Hide()
    end
    menuWasDown = down
end)

-- A second click on the button that opened the menu closes it (the client's own toggle does not on Nozdor).
local function openMenu(items, anchor)
    local list = DropDownList1
    if list and list:IsShown() and menuAnchor == anchor and menuWatch:IsShown() then
        CloseDropDownMenus()
        menuWatch:Hide()
        menuAnchor = nil
        return
    end
    EasyMenu(items, dropdown, anchor, 0, 0, "MENU")
    menuAnchor, menuWasDown = anchor, mouseDown()
    menuWatch:Show()
end

local function changeMode(window, index)
    window.config.mode, window.offset = index, 0
    window.titleText = modes[index][2]
    window.title:SetText(window.titleText)
    refresh(window)
    notify()
end

local function modeMenu(window, anchor)
    local items = {}
    for i, mode in ipairs(modes) do
        items[i] = { text = iconText(mode[4], mode[2]), checked = i == window.config.mode,
            func = function() changeMode(window, i) end }
    end
    openMenu(items, anchor)
end

local function sessionMenu(window, anchor)
    local function item(label, short, id, segment)
        return { text = label, checked = segment and window.segment == segment
            or not segment and not window.segment and window.config.session == id,
            func = function()
                window.segment, window.offset = segment, 0
                if not segment then window.config.session = id end
                window.sessionText:SetText(short)
                refresh(window)
            end }
    end
    local items = {
        item(ru and "Текущий бой" or "Current fight", sessionLabel(0), 0),
        item(ru and "Все бои" or "Overall", sessionLabel(-1), -1),
    }
    local list = fightList()
    if #list > 0 then
        items[#items + 1] = { text = ru and "Последние бои" or "Recent fights", isTitle = true, notCheckable = true }
    end
    for i, combat in ipairs(list) do
        local label = ("%d. %s [%s]"):format(i, combat.name or (ru and "Бой" or "Fight"),
            clockText(data.GetDuration(combat)))
        if data.IsLive(combat) then label = label .. (ru and " — идёт" or " — in progress") end
        items[#items + 1] = item(label, tostring(i), nil, combat)
    end
    openMenu(items, anchor)
end

---------------------------------------------------------------------------------------------------
-- Window lifecycle
---------------------------------------------------------------------------------------------------
local createMeter, removeMeter

local function windowLabel(key)
    if key == "Damage" then return ru and "Измеритель урона" or "Damage meter" end
    if key == "Healing" then return ru and "Измеритель лечения" or "Healing meter" end
    return (ru and "Измеритель " or "Meter ") .. (key:match("%d+") or key)
end

local function buildFrame(key)
    local name = "ForeverStockUI" .. key .. "Meter"
    local window = CreateFrame("Frame", name, UIParent)
    window:SetFrameStrata("LOW")
    window:SetClampedToScreen(true)
    window:SetMovable(true)
    window:SetResizable(true)
    window:SetMinResize(minWidth, minHeight)
    window:EnableMouseWheel(true)
    window:Hide()
    window.key = key
    window.rows, window.actors, window.offset, window.duration = {}, {}, 0, 0

    local header = CreateFrame("Frame", nil, window)
    window.header = header
    header:SetPoint("TOPLEFT")
    header:SetPoint("TOPRIGHT")
    header:SetHeight(headerHeight)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function() startInteraction(window, false) end)
    header:SetScript("OnDragStop", function() stopInteraction(window) end)
    local headerArt = header:CreateTexture(nil, "ARTWORK")
    sprite(headerArt, "header")
    headerArt:SetAllPoints(header)
    local content = CreateFrame("Frame", nil, window)
    content:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, 0)
    content:SetPoint("BOTTOMRIGHT")
    window.content = content
    window.background = content:CreateTexture(nil, "BACKGROUND")
    window.background:SetAllPoints(content)
    window.empty = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    window.empty:SetPoint("CENTER")
    window.empty:SetText(ru and "Нет данных о бое" or "No combat data")

    local grip = CreateFrame("Button", nil, content)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -2, 2)
    grip:SetFrameLevel(content:GetFrameLevel() + 2)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:RegisterForDrag("LeftButton")
    grip:SetScript("OnDragStart", function() startInteraction(window, true) end)
    grip:SetScript("OnDragStop", function() stopInteraction(window) end)

    window.collapse = button(header, 22, 23, "collapse", function()
        window.config.collapsed = not window.config.collapsed
        layout(window)
    end, ru and "Свернуть или развернуть" or "Collapse or expand")
    window.collapse:SetPoint("RIGHT", header, "RIGHT", -4, headerButtonLift)
    local gear = button(header, 28, 28, "gear", function(self)
        local scales = {}
        for _, percent in ipairs({ 60, 75, 90, 100, 110, 125, 150, 175, 200 }) do
            scales[#scales + 1] = { text = percent .. "%", checked = window:GetScale() == percent / 100,
                func = function() setWindowScale(window, percent / 100) end }
        end
        openMenu({
            { text = iconText("Interface\\Icons\\INV_Misc_Gear_01", ru and "Настройки" or "Settings"),
                notCheckable = true, func = function() ui.OpenOptions(options) end },
            { text = iconText("Interface\\ChatFrame\\UI-ChatIcon-Chat-Up", ru and "Отправить в чат" or "Report to chat"),
                hasArrow = true, notCheckable = true, menuList = reportMenu(window) },
            { text = iconText("Interface\\Icons\\INV_Misc_Spyglass_02", ru and "Масштаб окна" or "Window scale"),
                hasArrow = true, notCheckable = true, menuList = scales },
            { text = iconText("Interface\\Icons\\Spell_ChargePositive", ru and "Новое окно" or "New window"),
                notCheckable = true, disabled = #windows >= maxWindows,
                func = function() createMeter(window.config.mode) end },
            { text = iconText("Interface\\Buttons\\UI-GroupLoot-Pass-Up", ru and "Удалить это окно" or "Delete this window"),
                notCheckable = true, func = function() removeMeter(window.key) end },
            { text = iconText("Interface\\PaperDollInfoFrame\\UI-GearManager-Undo",
                ru and "Сбросить статистику" or "Reset statistics"), notCheckable = true, func = function()
                data.Reset()
                if breakdown then breakdown:Hide() end
                for _, meter in ipairs(windows) do refresh(meter) end
            end },
        }, self)
    end, ru and "Настройки измерителя" or "Meter settings")
    window.gear = gear
    gear:SetPoint("RIGHT", window.collapse, "LEFT", -1, 0)
    local session = button(header, 50, 32, "session", function(self) sessionMenu(window, self) end,
        ru and "Выбрать бой" or "Select a fight")
    window.sessionButton = session
    session:SetPoint("RIGHT", gear, "LEFT", -1, 0)
    window.sessionText = session:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    window.sessionText:SetPoint("CENTER")

    window.clock = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    window.clock:SetPoint("LEFT", header, "LEFT", 4, 0)
    window.clock:SetWordWrap(false)
    window.clock:SetText("[00:00]")
    local selectMode = button(header, 29, 29, "mode", function(self) modeMenu(window, self) end,
        ru and "Выбрать показатель" or "Select a metric")
    window.modeButton = selectMode
    window.title = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    window.title:SetPoint("LEFT", selectMode, "RIGHT", 2, -headerButtonLift)
    window.title:SetPoint("RIGHT", session, "LEFT", -2, -headerButtonLift)
    window.title:SetJustifyH("LEFT")
    window.title:SetWordWrap(false)

    window:SetScript("OnMouseWheel", function(self, delta)
        if self.config.collapsed then return end
        self.offset = self.offset - delta
        render(self)
    end)
    window:SetScript("OnSizeChanged", function(self)
        -- Docked windows are resized through layout(), which redraws them itself.
        if self.interaction ~= "size" or self.dockResize then return end
        updateHeader(self)
        updateRows(self)
        render(self)
    end)
    window:HookScript("OnHide", stopInteraction)
    return window
end

-- Binds a frame to its saved config and placement (creating fresh ones for a new window).
local function setupWindow(window, mode, fresh, slot)
    local key, name = window.key, window:GetName()
    if fresh or type(settings.editLayout[name]) ~= "table" then settings.editLayout[name] = {} end
    window.placement = settings.editLayout[name]
    if fresh or type(settings.combatMeters[key]) ~= "table" then settings.combatMeters[key] = {} end
    local config = settings.combatMeters[key]
    window.config = config
    if not modes[config.mode] then config.mode = mode end
    if config.session ~= -1 then config.session = 0 end
    config.collapsed = config.collapsed == true
    if key == "Damage" then
        config.rowsKey = "meterDamageRows"
    elseif key == "Healing" then
        config.rowsKey = "meterHealingRows"
    elseif config.rowsKey ~= "meterDamageRows" and config.rowsKey ~= "meterHealingRows" then
        config.rowsKey = modes[config.mode][1] == 2 and "meterHealingRows" or "meterDamageRows"
    end
    window.rowsKey = config.rowsKey
    window.segment, window.combat, window.offset, window.removed = nil, nil, 0, nil
    window.sessionText:SetText(sessionLabel(config.session))
    window.titleText = modes[config.mode][2]
    window.title:SetText(window.titleText)
    window.headerWidth = nil

    window:SetScale(1)
    window:ClearAllPoints()
    if key == "Damage" then
        window:SetPoint("TOPRIGHT", UIParent, "BOTTOMRIGHT", -27, 492)
    elseif key == "Healing" then
        window:SetPoint("TOPRIGHT", UIParent, "BOTTOMRIGHT", -27, 332)
    else
        -- New windows open near the screen centre, staggered so they never cover each other exactly.
        local step = ((slot or 0) % 6) * 24
        window:SetPoint("TOPRIGHT", UIParent, "CENTER", 190 + step, 120 - step)
    end
    if ui.RegisterEditFrame then
        local entry = window.editEntry
        if entry then entry.points, entry.removed, entry.docked, entry.moving = nil, nil, nil, nil end
        entry = ui.RegisterEditFrame(window, windowLabel(key), options)
        window.editEntry = entry
        if entry then
            entry.onDragStart = function() undock(window) end
            entry.onDragStop = function() snapWindow(window) end
            entry.beforeResetPosition = function() undock(window) end
            entry.changeScale = function(value)
                if not window.group then return end
                setWindowScale(window, value)
                return true
            end
            preserveDefaultPosition(window)
        end
    end
    window:SetScale(bounded(window.placement.scale, 0.4, 2, 1))
    placeWindow(window)
    windows[#windows + 1] = window
    byKey[key] = window
end

local function saveOrder()
    local order = {}
    for i, window in ipairs(windows) do order[i] = window.key end
    settings.combatMeters.order = order
end

local function nextKey()
    local used = {}
    for key in pairs(byKey) do used[key] = true end
    for key in pairs(settings.combatMeters) do used[key] = true end
    local id = 1
    while used["Window" .. id] do id = id + 1 end
    return "Window" .. id
end

-- mode: an index into modes; the new window copies the shared size defaults.
function createMeter(mode)
    if #windows >= maxWindows then return end
    mode = modes[mode] and mode or 1
    local window = table.remove(pool)
    if not window then window = buildFrame(nextKey()) end
    setupWindow(window, mode, true, #windows)
    saveOrder()
    layout(window)
    notify()
    return window.key
end

function removeMeter(key)
    local window = byKey[key]
    if not window then return end
    stopInteraction(window)
    undock(window)
    window:Hide()
    window.removed = true
    if window.editEntry then
        window.editEntry.removed = true
        if window.editEntry.overlay then window.editEntry.overlay:Hide() end
    end
    for i, active in ipairs(windows) do
        if active == window then table.remove(windows, i) break end
    end
    byKey[key] = nil
    settings.combatMeters[key] = nil
    settings.editLayout[window:GetName()] = nil
    pool[#pool + 1] = window
    saveOrder()
    if ui.RefreshEditLayout then ui.RefreshEditLayout() end
    notify()
end

local function removeAll()
    for i = #windows, 1, -1 do removeMeter(windows[i].key) end
end

---------------------------------------------------------------------------------------------------
-- Options: the list of windows with add and delete buttons, rebuilt whenever the set changes.
---------------------------------------------------------------------------------------------------
local function confirmRemoveAll()
    StaticPopupDialogs.FOREVERUI_METER_REMOVE_ALL = StaticPopupDialogs.FOREVERUI_METER_REMOVE_ALL or {
        text = ru and "Удалить все окна измерителя? Новые окна можно добавить в настройках."
            or "Delete every meter window? New ones can be added in the settings.",
        button1 = YES, button2 = NO, timeout = 0, whileDead = 1, hideOnEscape = 1,
        OnAccept = function() removeAll() end,
    }
    StaticPopup_Show("FOREVERUI_METER_REMOVE_ALL")
end

-- Window list of the options page. Buttons two per row above the list (as the raid indicator editor), so it
-- fits a narrow page; the block keeps room for every window it can hold, so the page never has to grow.
local function buildWindowList(parent, width)
    local W, S = ui.Widgets, ui.Style
    local lineHeight, gap = 30, 8
    local listWidth = math.min(width or 420, 420)
    local buttonWidth = math.floor((listWidth - gap) / 2)
    local count = 0
    local function button(text, onClick)
        local b = W.Button(parent, text, buttonWidth, onClick, 24)
        b:SetPoint("TOPLEFT", (count % 2) * (buttonWidth + gap), -math.floor(count / 2) * 30)
        count = count + 1
        return b
    end
    local addDamage = button(ru and "+ Окно урона" or "+ Damage window", function() createMeter(1) end)
    local addHealing = button(ru and "+ Окно лечения" or "+ Healing window", function() createMeter(3) end)
    local addThreat = button(ru and "+ Окно угрозы" or "+ Threat window", function() createMeter(5) end)
    local clear = button(ru and "Удалить все" or "Delete all", confirmRemoveAll)
    clear.text:SetTextColor(W.rgba(S.danger))
    local top = -math.ceil(count / 2) * 30 - 4
    local empty = W.Text(parent, W.fonts.small)
    empty:SetPoint("TOPLEFT", 0, top)
    empty:SetText(ru and "Окон нет. Добавьте новое кнопками выше." or "No windows. Add one with the buttons above.")
    local lines = {}

    local function line(index)
        local row = lines[index]
        if row then return row end
        row = CreateFrame("Frame", nil, parent)
        row:SetSize(listWidth, lineHeight - 4)
        row:SetPoint("TOPLEFT", 0, top - (index - 1) * lineHeight)
        W.Skin(row, S.surface, S.border)
        row.delete = W.Button(row, ru and "Удалить" or "Delete", 90, function(self)
            if self.key then removeMeter(self.key) end
        end, 20)
        row.delete:SetPoint("RIGHT", -3, 0)
        row.mode = W.Text(row, W.fonts.small)
        row.mode:SetPoint("RIGHT", row.delete, "LEFT", -8, 0)
        row.label = W.Text(row, W.fonts.label)
        row.label:SetPoint("LEFT", 10, 0)
        row.label:SetPoint("RIGHT", row.mode, "LEFT", -8, 0)
        row.label:SetJustifyH("LEFT")
        lines[index] = row
        return row
    end

    local function update()
        for i, window in ipairs(windows) do
            local row = line(i)
            row.label:SetText(i .. ". " .. windowLabel(window.key))
            row.mode:SetText(modes[window.config.mode][2])
            row.delete.key = window.key
            row:Show()
        end
        for i = #windows + 1, #lines do lines[i]:Hide() end
        shown(empty, #windows == 0)
        if #windows >= maxWindows then
            addDamage:Disable() addHealing:Disable() addThreat:Disable()
        else
            addDamage:Enable() addHealing:Enable() addThreat:Enable()
        end
        if #windows > 0 then clear:Enable() else clear:Disable() end
    end
    listeners[#listeners + 1] = update
    update()
    return -top + maxWindows * lineHeight
end

local driver = CreateFrame("Frame")
driver:RegisterEvent("PLAYER_LOGIN")
driver:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_LOGIN")
    settings = ui.Settings()
    options = "meter"
    dropdown = CreateFrame("Frame", "ForeverStockUIMeterDropdown", UIParent, "UIDropDownMenuTemplate")
    local preview
    local function apply()
        for _, window in ipairs(windows) do layout(window) end
        if breakdown then
            if settings.meterEnabled then
                -- Bar height, font, textures and background follow the meter settings.
                breakdown.visible = nil
                updateBackground(breakdown.background)
                refreshBreakdown()
            else
                breakdown:Hide()
            end
        end
        if preview then
            preview:SetHeight(heightForRows(#preview.actors) - headerHeight)
            updateBackground(preview.background)
            updateRows(preview, #preview.actors)
            renderRows(preview)
        end
    end
    local function resetDimension(field, key)
        return function()
            local pins = {}
            for _, window in ipairs(windows) do
                if not key or window.rowsKey == key then
                    window.config[field] = nil
                    -- In a group the first reset window sets the shared size.
                    local group = window.group
                    if group and not pins[group] then pins[group] = window end
                end
            end
            for _, group in ipairs(groups) do refit(group, pins[group]) end
            apply()
        end
    end
    -- Built lazily by the options window: a three-row sample that follows every setting live.
    local function buildPreview(parent)
        preview = CreateFrame("Frame", nil, parent)
        preview:SetPoint("TOPLEFT", 0, 0)
        preview:SetWidth(260)
        preview.content, preview.rows = preview, {}
        preview.config, preview.offset, preview.duration = { mode = 1 }, 0, 29
        preview.actors = {
            { name = ru and "Шаман" or "Shaman", class = "SHAMAN", total = 2647 },
            { name = ru and "Охотник" or "Hunter", class = "HUNTER", total = 1684 },
            { name = ru and "Маг" or "Mage", class = "MAGE", total = 1057 },
        }
        preview.background = preview:CreateTexture(nil, "BACKGROUND")
        preview.background:SetAllPoints(preview)
        apply()
        return preview:GetHeight(), preview
    end
    ui.CombatMeter = {
        Apply = apply,
        ResetWidth = resetDimension("width"),
        ResetDamageRows = resetDimension("height", "meterDamageRows"),
        ResetHealingRows = resetDimension("height", "meterHealingRows"),
        BuildPreview = buildPreview,
        BuildWindowList = buildWindowList,
        Create = createMeter,
        Remove = removeMeter,
        RemoveAll = removeAll,
        Count = function() return #windows end,
        -- True for a window that hangs off another one of its group (it has no position of its own).
        Docked = function(key)
            local window = byKey[key]
            return window and window.group and window.group.lead ~= window or false
        end,
    }
    if type(settings.combatMeters) ~= "table" then settings.combatMeters = {} end
    if type(settings.editLayout) ~= "table" then settings.editLayout = {} end
    local meters = settings.combatMeters
    -- Profiles from before windows could be added kept a single dock between the damage and healing meters.
    if type(meters.dock) == "table" and type(meters.dock[1]) == "string" and dockPoints[meters.dock[2]] then
        local key = meters.dock[1]
        if type(meters.docks) ~= "table" then meters.docks = {} end
        meters.docks[key] = { key == "Damage" and "Healing" or "Damage", meters.dock[2] }
    end
    meters.dock = nil
    local order = type(meters.order) == "table" and meters.order or { "Damage", "Healing" }
    for _, key in ipairs(order) do
        if type(key) == "string" and key:match("^%w+$") and not byKey[key] and #windows < maxWindows then
            local mode = key == "Healing" and 4 or 1
            setupWindow(buildFrame(key), mode, false, #windows)
        end
    end
    saveOrder()
    local used = {}
    local function leafOf(key)
        local window = type(key) == "string" and byKey[key]
        if window and not used[window] then
            used[window] = true
            return window
        end
    end
    for _, saved in ipairs(type(meters.groups) == "table" and meters.groups or {}) do
        local group = adopt(G.Deserialize(saved, leafOf))
        if group then refit(group) end
    end
    -- Pairs docked before groups existed (docks[docked] = { anchor, side }): the anchor kept the placement.
    local migrated = {}
    if type(meters.docks) == "table" then
        for key, record in pairs(meters.docks) do
            local window = byKey[key]
            local anchor = type(record) == "table" and type(record[1]) == "string" and byKey[record[1]]
            if window and anchor and window ~= anchor and not window.group and not anchor.group
                and dockPoints[record[2]] then
                local x, y = placedTopLeft(anchor)
                window.placement.scale = anchor.placement.scale
                window:SetScale(anchor:GetScale())
                local group = adopt(G.Join(anchor, window, record[2]))
                refit(group, anchor)
                migrated[#migrated + 1] = { group, anchor, x, y }
            end
        end
    end
    meters.docks = nil
    saveGroups()
    apply()
    for _, move in ipairs(migrated) do settle(move[1], move[2], move[3], move[4]) end

    local function refreshWindows()
        for _, window in ipairs(windows) do refresh(window) end
        refreshBreakdown()
    end
    if editor then
        editor:HookScript("OnShow", refreshWindows)
        editor:HookScript("OnHide", refreshWindows)
    end
    local elapsed = 0
    self:SetScript("OnUpdate", function(_, delta)
        elapsed = elapsed + delta
        if elapsed < (settings.meterInterval or 0.25) then return end
        elapsed = 0
        data.Update()
        if settings.meterEnabled then refreshWindows() end
    end)
end)
