-- ForeverUI own group frames: the two icon stacks of a button (docs/GroupFrames.md §8, §14.18, §14.22, §14.27).
-- Indications: centre of the health area, Y -3, grows right symmetric around the centre. Buffs: top right -2/-2,
-- grows left. An icon: spell texture, 1 px border, a desaturated copy clipped by SetTexCoord that grows with the
-- time gone (up or down) with a thin light edge line, stacks and timer digits. Missing buffs: no fill and no timer,
-- a reddish border, 0.7 size in combat. Warning near the end: glow (Suite.SetGlow) or blink on a shared phase.
-- One glowing icon per frame and at most GLOW_LIMIT frames glowing; the rest get a static coloured border until a
-- slot is free. One shared 10 Hz ticker walks only the icons that still change, each at its own next time (fill
-- pixel, warning, timer digit); blinking has its own small driver (an even 0.25 s rhythm, one phase for all).
local _, ui = ...
local Suite, GF = ui.Suite, ui.GroupFrames
local floor, ceil, min = math.floor, math.ceil, math.min
local GetTime = GetTime

local S = {}
GF.Stacks = S

local WHITE = "Interface\\Buttons\\WHITE8X8"
local BEAM = "Interface\\AddOns\\ForeverUI\\Art\\Cursor\\beam-soft"
S.GLOW_LIMIT = 8
S.TICK = 0.1
S.IND_Y = -3
S.MISSING_COMBAT = 0.7
S.glowCount = 0
local RED, GOLD = { 1, 0.25, 0.2, 1 }, { 1, 0.82, 0.25, 1 }
local BORDER, MISSING = { 0, 0, 0, 0.9 }, { 0.85, 0.25, 0.2, 1 }
S.RED, S.GOLD = RED, GOLD
local SHAPE_TEX = {
    square = WHITE,
    diamond = "Interface\\AddOns\\ForeverUI\\Art\\GroupFrames\\Shape-Diamond",
    circle = "Interface\\AddOns\\ForeverUI\\Art\\GroupFrames\\Shape-Circle",
}
S.SHAPES = SHAPE_TEX
local SHAPE_COLOR, HARM_COLOR = { 0.25, 0.85, 0.35, 1 }, { 0.95, 0.25, 0.25, 1 }
S.SHAPE_COLOR, S.HARM_COLOR = SHAPE_COLOR, HARM_COLOR

-- Ready strings: no string building on the ticker.
local NUM, SEC, MINS = {}, {}, {}
for i = 1, 99 do NUM[i] = tostring(i) end
for i = 0, 59 do SEC[i] = tostring(i) end
for i = 1, 60 do MINS[i] = i .. "m" end
function S.Time(secs)
    if secs < 0 then secs = 0 end
    if secs < 60 then return SEC[secs] end
    return MINS[min(60, ceil(secs / 60))]
end

---------------------------------------------------------------------------------------------------
-- Pure helpers (tests)
---------------------------------------------------------------------------------------------------
-- Seconds before the end when the warning starts: sec, pct of the duration, or min = the smaller of both.
function S.WarnLeft(mode, sec, pct, duration)
    local bySec, byPct = sec or 3, (duration or 0) * (pct or 25) / 100
    if mode == "sec" then return bySec end
    if mode == "pct" then return byPct end
    return bySec < byPct and bySec or byPct
end

-- Timer digits: the seconds shown, and when the shown text changes next (seconds below 60, else minutes).
function S.TimerStep(expiration, now)
    local secs = ceil(expiration - now)
    if secs <= 0 then return 0, nil end
    if secs < 60 then return secs, expiration - (secs - 1) end
    local target = (ceil(secs / 60) - 1) * 60
    if target < 60 then target = 59 end
    return secs, expiration - target
end

-- Grey pixels for the time gone, and when the next pixel comes (nil: full).
function S.FillPixels(start, duration, size, now)
    if not duration or duration <= 0 then return 0, nil end
    local frac = (now - start) / duration
    if frac < 0 then frac = 0 end
    local px = floor(frac * size)
    if px >= size then return size, nil end
    return px, start + (px + 1) * duration / size
end

---------------------------------------------------------------------------------------------------
-- Visibility by own flags (no IsShown on the hot paths)
---------------------------------------------------------------------------------------------------
local function vis(region, on)
    on = on and true or false
    if region.vis == on then return end
    region.vis = on
    if on then region:Show() else region:Hide() end
end
S.Vis = vis

---------------------------------------------------------------------------------------------------
-- The ticker
---------------------------------------------------------------------------------------------------
local live, liveN, nextWake = {}, 0, 0
S.live = live
local ticker = CreateFrame("Frame")
S.ticker = ticker
local acc = 0
local function onTick(_, elapsed)
    acc = acc + elapsed
    if acc < S.TICK then return end
    acc = 0
    local now = GetTime()
    if nextWake > 0 and now < nextWake then return end
    GF.Auras.Tick(now)
end
local function busy(icon)
    return icon.nextAt or icon.timerAt or (icon.warnAt and not icon.warned)
end
local function track(icon)
    nextWake = 0
    if icon.live then return end
    icon.live = true
    liveN = liveN + 1
    live[liveN] = icon
    if liveN == 1 then ticker:SetScript("OnUpdate", onTick) end
end
function S.LiveCount() return liveN end
function S.NextWake() return nextWake end

-- Blinking: one driver for every blinking icon, the same phase for all, 1 <-> 0.35 every 0.25 s.
local blinkers, blinkN, phase = {}, 0, nil
local blinkDriver = CreateFrame("Frame")
S.blinkDriver = blinkDriver
local function onBlink()
    local p = floor(GetTime() * 4)
    if p == phase then return end
    phase = p
    local alpha = p % 2 == 0 and 1 or 0.35
    local i = 1
    while i <= blinkN do
        local icon = blinkers[i]
        if icon.on and icon.blink then
            if icon.alphaShown ~= alpha then
                icon.alphaShown = alpha
                icon:SetAlpha(alpha)
            end
            i = i + 1
        else
            icon.inBlink = false
            blinkers[i] = blinkers[blinkN]
            blinkers[blinkN] = nil
            blinkN = blinkN - 1
        end
    end
    if blinkN == 0 then
        blinkDriver:SetScript("OnUpdate", nil)
        phase = nil
    end
end
local function setBlink(icon, on)
    if (icon.blink or false) == on then return end
    icon.blink = on
    if on then
        if not icon.inBlink then
            icon.inBlink = true
            blinkN = blinkN + 1
            blinkers[blinkN] = icon
            if blinkN == 1 then blinkDriver:SetScript("OnUpdate", onBlink) end
        end
    elseif icon.alphaShown ~= 1 then
        icon.alphaShown = 1
        icon:SetAlpha(1)
    end
end
function S.BlinkCount() return blinkN end

local function paint(icon)
    local c = icon.static and (icon.harm and RED or GOLD) or icon.missing and MISSING or BORDER
    if icon.borderColor ~= c then
        icon.borderColor = c
        icon.border:SetVertexColor(c[1], c[2], c[3], c[4])
    end
end

function S.Fill(icon, now)
    local px, nextAt = S.FillPixels(icon.start, icon.dur, icon.size, now)
    icon.nextAt = nextAt
    if px == icon.px then return end
    icon.px = px
    if px <= 0 then
        vis(icon.grey, false)
        vis(icon.edge, false)
        return
    end
    local k = px / icon.size
    icon.grey:SetHeight(px)
    if icon.shape then
        if icon.fillDown then
            icon.grey:SetTexCoord(0, 1, 0, k)
        else
            icon.grey:SetTexCoord(0, 1, 1 - k, 1)
        end
    elseif icon.fillDown then
        icon.grey:SetTexCoord(0.08, 0.92, 0.08, 0.08 + 0.84 * k)
    else
        icon.grey:SetTexCoord(0.08, 0.92, 0.92 - 0.84 * k, 0.92)
    end
    vis(icon.grey, true)
    vis(icon.edge, px < icon.size and (not icon.shape or icon.shape == "square"))
end

function S.Timer(icon, now)
    local secs, at = S.TimerStep(icon.exp, now)
    icon.timerAt = at
    local text = S.Time(secs)
    if text ~= icon.timeText then
        icon.timeText = text
        icon.timer:SetText(text)
    end
end

local function warned(icon)
    icon.warned = true
    if icon.warn == "glow" then
        icon.warnGlow, icon.wantGlow = true, true
        S.Glow(icon.owner)
    elseif icon.warn == "blink" then
        setBlink(icon, true)
    end
end

function S.Tick(now)
    local started = GF.PerfStart()
    local i, wake = 1, nil
    while i <= liveN do
        local icon = live[i]
        if icon.on then
            if icon.nextAt and now >= icon.nextAt then S.Fill(icon, now) end
            if icon.warnAt and not icon.warned and now >= icon.warnAt then warned(icon) end
            if icon.timerAt and now >= icon.timerAt then S.Timer(icon, now) end
        end
        if icon.on and busy(icon) then
            local t = icon.nextAt
            if icon.warnAt and not icon.warned and (not t or icon.warnAt < t) then t = icon.warnAt end
            if icon.timerAt and (not t or icon.timerAt < t) then t = icon.timerAt end
            if t and (not wake or t < wake) then wake = t end
            i = i + 1
        else
            icon.live = false
            live[i] = live[liveN]
            live[liveN] = nil
            liveN = liveN - 1
        end
    end
    nextWake = wake or 0
    if liveN == 0 then
        ticker:SetScript("OnUpdate", nil)
        acc = 0
        nextWake = 0
    end
    GF.PerfStop("ticker", started)
end
GF.Auras.Tick = S.Tick

---------------------------------------------------------------------------------------------------
-- Icons
---------------------------------------------------------------------------------------------------
local function setFillSide(icon, down)
    icon.fillDown = down
    icon.px = nil
    icon.grey:ClearAllPoints()
    icon.edge:ClearAllPoints()
    local side = down and "TOP" or "BOTTOM"
    local edgeSide = down and "BOTTOM" or "TOP"
    icon.grey:SetPoint(side .. "LEFT", icon, side .. "LEFT", 0, 0)
    icon.grey:SetPoint(side .. "RIGHT", icon, side .. "RIGHT", 0, 0)
    icon.edge:SetPoint("LEFT", icon.grey, edgeSide .. "LEFT", 0, 0)
    icon.edge:SetPoint("RIGHT", icon.grey, edgeSide .. "RIGHT", 0, 0)
end

local function newIcon(b, st)
    local icon = CreateFrame("Frame", nil, b.auraLayer)
    icon:EnableMouse(false)
    icon:SetFrameLevel(b.auraLayer:GetFrameLevel() + 1)
    icon.owner = b
    icon.vis, icon.alphaShown = true, 1
    icon.border = icon:CreateTexture(nil, "BACKGROUND")
    icon.border:SetTexture(WHITE)
    icon.border:SetPoint("TOPLEFT", icon, "TOPLEFT", -1, 1)
    icon.border:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 1, -1)
    icon.tex = icon:CreateTexture(nil, "ARTWORK")
    icon.tex:SetAllPoints(icon)
    icon.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon.grey = icon:CreateTexture(nil, "OVERLAY")
    icon.grey:Hide()
    icon.grey.vis = false
    local top = CreateFrame("Frame", nil, icon)
    top:EnableMouse(false)
    top:SetAllPoints(icon)
    top:SetFrameLevel(icon:GetFrameLevel() + 3)   -- above the glow (owner + 2)
    icon.top = top
    icon.edge = top:CreateTexture(nil, "ARTWORK")
    icon.edge:SetTexture(BEAM)
    icon.edge:SetBlendMode("ADD")
    icon.edge:SetHeight(2)
    icon.edge:SetVertexColor(1, 1, 1, 0.9)
    icon.edge:Hide()
    icon.edge.vis = false
    icon.countCenter = st.countCenter and true or false
    icon.count = top:CreateFontString(nil, "OVERLAY")
    if icon.countCenter then
        icon.count:SetPoint("CENTER", icon, "CENTER", 0, 0)
        icon.count:SetJustifyH("CENTER")
        icon.count:SetJustifyV("MIDDLE")
    else
        icon.count:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 1, -1)
    end
    icon.timer = top:CreateFontString(nil, "OVERLAY")
    icon.timer:SetPoint("CENTER", icon, "CENTER", 0, 0)
    icon.timer:Hide()
    icon.timer.vis = false
    setFillSide(icon, st.conf and st.conf.fill == "down")
    S.StyleIcon(icon, st)
    return icon
end

function S.CountFontSize(size, centered, twoDigits)
    if not centered then return math.max(6, floor(size * 0.6 + 0.5)) end
    local ratio = twoDigits and 0.62 or 0.8
    return math.max(6, math.min(math.max(6, size - 2), floor(size * ratio + 0.5)))
end

function S.StyleIcon(icon, st)
    local size = st.conf and st.conf.size or 12
    local font = Suite.art.font
    icon.fontSize = size
    local cSize = S.CountFontSize(size, icon.countCenter, icon.countTwo)
    icon.countFontSize = cSize
    icon.count:SetFont(font, cSize, "OUTLINE")
    icon.timer:SetFont(font, math.max(6, floor(size * 0.55 + 0.5)), "OUTLINE")
    local down = st.conf and st.conf.fill == "down" or false
    if down ~= icon.fillDown then setFillSide(icon, down) end
    icon.size, icon.placedX, icon.placedY, icon.warnAt, icon.warn = nil, nil, nil, nil, nil
end

local function clearTimed(icon)
    icon.start, icon.dur, icon.exp, icon.nextAt, icon.warnAt, icon.timerAt = 0, 0, 0, nil, nil, nil
    icon.warned, icon.warnGlow, icon.timerOn = false, false, false
    setBlink(icon, false)
    icon.px = 0
    vis(icon.grey, false)
    vis(icon.edge, false)
end

local function iconOff(icon)
    if not icon.on then return end
    icon.on = false
    icon.wantGlow, icon.static = false, false
    clearTimed(icon)
    if icon.glowing then
        icon.glowing, icon.glowColor, icon.glowSize = false, nil, nil
        Suite.SetGlow(icon, false)
    end
    vis(icon, false)
end

-- One entry of the walk onto an icon. The fill, warning and blink state stay when the aura did not change.
local function setIcon(icon, e, conf, now, size)
    icon.on = true
    local resized = icon.size ~= size
    if resized then
        icon.size = size
        icon:SetWidth(size)
        icon:SetHeight(size)
        if icon.fontSize ~= size then
            icon.fontSize = size
            icon.timer:SetFont(Suite.art.font, math.max(6, floor(size * 0.55 + 0.5)), "OUTLINE")
        end
    end
    local shape = e.shape and SHAPE_TEX[e.shape] and e.shape or nil
    local texPath = shape and SHAPE_TEX[shape] or e.icon
    local c = shape and (type(e.color) == "table" and e.color or (e.harm and HARM_COLOR or SHAPE_COLOR))
    local cr, cg, cb, ca = c and (c[1] or 1) or 1, c and (c[2] or 1) or 1, c and (c[3] or 1) or 1,
        c and (c[4] or 1) or 1
    if icon.shape ~= shape or icon.texPath ~= texPath then
        icon.shape, icon.texPath, icon.px = shape, texPath, nil
        icon.tex:SetTexture(texPath)
        icon.grey:SetTexture(texPath)
        icon.border:SetTexture(shape and texPath or WHITE)
        if shape then
            icon.tex:SetTexCoord(0, 1, 0, 1)
            icon.grey:SetDesaturated(false)
            icon.grey:SetVertexColor(0.15, 0.15, 0.15, 0.7 * ca)
        else
            icon.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            -- desaturated and a little darker; a client without desaturation gets a plain grey tint
            if icon.grey:SetDesaturated(true) then
                icon.grey:SetVertexColor(0.7, 0.7, 0.7)
                S.desaturated = true
            else
                icon.grey:SetVertexColor(0.5, 0.5, 0.5)
                S.desaturated = false
            end
        end
    end
    if icon.cr ~= cr or icon.cg ~= cg or icon.cb ~= cb or icon.ca ~= ca then
        icon.cr, icon.cg, icon.cb, icon.ca = cr, cg, cb, ca
        icon.tex:SetVertexColor(cr, cg, cb, ca)
        if shape then icon.grey:SetVertexColor(0.15, 0.15, 0.15, 0.7 * ca) end
    end
    icon.harm, icon.id, icon.key = e.harm, e.id, e.key
    if icon.missing ~= e.missing then
        icon.missing = e.missing
        paint(icon)
    end
    local count = not e.missing and conf.stacks and e.count and e.count > 1 and NUM[min(99, e.count)] or nil
    if icon.countShown ~= count then
        icon.countShown = count
        icon.count:SetText(count or "")
    end
    local two = (e.count and e.count >= 10) and true or false
    local cSize = S.CountFontSize(size, icon.countCenter, two)
    if icon.countFontSize ~= cSize then
        icon.countFontSize = cSize
        icon.countTwo = two
        icon.count:SetFont(Suite.art.font, cSize, "OUTLINE")
    end
    local timed = not e.missing and e.duration > 0 and e.expiration > 0
    if timed then
        local expDiff = e.expiration - (icon.exp or 0)
        if expDiff < 0 then expDiff = -expDiff end
        local changed = resized or expDiff > 0.25 or icon.dur ~= e.duration
        if changed then
            icon.start, icon.dur, icon.exp = e.expiration - e.duration, e.duration, e.expiration
            icon.px = nil
            nextWake = 0
        end
        S.Fill(icon, now)
        local warnAt = conf.warn ~= "off" and (icon.exp - S.WarnLeft(conf.mode, conf.sec, conf.pct, icon.dur))
            or nil
        if warnAt ~= icon.warnAt or conf.warn ~= icon.warn then
            icon.warnAt, icon.warn = warnAt, conf.warn
            icon.warned, icon.warnGlow = false, false
            setBlink(icon, false)
            if warnAt and now >= warnAt then
                icon.warned = true
                if conf.warn == "glow" then icon.warnGlow = true elseif conf.warn == "blink" then setBlink(icon, true) end
            end
        end
        if conf.timer then
            if changed or not icon.timerOn then
                icon.timerOn = true
                S.Timer(icon, now)
            end
        else
            icon.timerOn, icon.timerAt = false, nil
        end
        -- the options preview is a still picture: its icons stay off the ticker
        if busy(icon) and not icon.owner.preview then track(icon) end
    elseif icon.dur ~= 0 or icon.warn ~= nil or icon.px ~= 0 then
        clearTimed(icon)
        icon.warn = nil
    end
    icon.wantGlow = (e.harm and e.glow ~= false) or e.glow == true or icon.warnGlow or false
    vis(icon.timer, icon.timerOn and true or false)
    if not icon.timerOn then icon.timeText = nil end
    vis(icon, true)
end

-- Draws the first conf.max entries of a sorted list; moves icons only when their place changed.
function S.Draw(b, st, list, n, conf, now)
    st.conf = conf
    local count = conf.on and min(n, conf.max) or 0
    local combat = GF.inCombat
    local total = 0
    for i = 1, count do
        local e = list[i]
        local size = conf.size
        local fsc = i == 1 and tonumber(conf.firstScale) or nil
        if fsc and fsc > 0 and fsc ~= 1 then size = floor(size * fsc + 0.5) end
        local sc = tonumber(e.scale)
        if sc and sc > 0 and sc ~= 1 then size = floor(size * sc + 0.5) end
        if e.missing and combat then size = floor(size * S.MISSING_COMBAT + 0.5) end
        if size < 4 then size = 4 end
        local icon = st.icons[i]
        if not icon then
            icon = newIcon(b, st)
            st.icons[i] = icon
        end
        setIcon(icon, e, conf, now, size)
        total = total + size + (i > 1 and 1 or 0)
    end
    for i = count + 1, #st.icons do iconOff(st.icons[i]) end
    st.n, st.width = count, total
    -- places: every icon hangs on the stack's point of the health area; the cursor walks the growth direction
    S.Place(b, st, conf, count, total)
end

-- Growth "CENTER" spreads the row sideways around the point: the icons hang by their middle on that line.
local centrePoint = { TOPLEFT = "TOP", LEFT = "CENTER", BOTTOMLEFT = "BOTTOM", TOPRIGHT = "TOP", RIGHT = "CENTER",
    BOTTOMRIGHT = "BOTTOM" }
local leftPoint = { TOPLEFT = "TOPLEFT", TOP = "TOPLEFT", TOPRIGHT = "TOPLEFT", LEFT = "LEFT", CENTER = "LEFT",
    RIGHT = "LEFT", BOTTOMLEFT = "BOTTOMLEFT", BOTTOM = "BOTTOMLEFT", BOTTOMRIGHT = "BOTTOMLEFT" }
local rightPoint = { TOPLEFT = "TOPRIGHT", TOP = "TOPRIGHT", TOPRIGHT = "TOPRIGHT", LEFT = "RIGHT", CENTER = "RIGHT",
    RIGHT = "RIGHT", BOTTOMLEFT = "BOTTOMRIGHT", BOTTOM = "BOTTOMRIGHT", BOTTOMRIGHT = "BOTTOMRIGHT" }
local bottomPoint = { TOPLEFT = "BOTTOMLEFT", LEFT = "BOTTOMLEFT", BOTTOMLEFT = "BOTTOMLEFT", TOP = "BOTTOM",
    CENTER = "BOTTOM", BOTTOM = "BOTTOM", TOPRIGHT = "BOTTOMRIGHT", RIGHT = "BOTTOMRIGHT", BOTTOMRIGHT = "BOTTOMRIGHT" }
local topPoint = { TOPLEFT = "TOPLEFT", LEFT = "TOPLEFT", BOTTOMLEFT = "TOPLEFT", TOP = "TOP", CENTER = "TOP",
    BOTTOM = "TOP", TOPRIGHT = "TOPRIGHT", RIGHT = "TOPRIGHT", BOTTOMRIGHT = "TOPRIGHT" }
function S.Place(b, st, conf, count, total)
    local anchor, grow = conf.anchor or "BOTTOMLEFT", conf.grow or "RIGHT"
    local ox, oy = conf.x or 0, conf.y or 0
    local maxSz = 0
    for i = 1, count do
        local sz = st.icons[i].size or 0
        if sz > maxSz then maxSz = sz end
    end
    local point = anchor
    local baseX, baseY = ox, oy
    if grow == "CENTER" then
        point = centrePoint[anchor] or anchor
    elseif grow == "RIGHT" then
        point = leftPoint[anchor] or "LEFT"
        baseX = anchor:find("LEFT") and ox or (anchor:find("RIGHT") and (ox - maxSz) or (ox - maxSz / 2))
    elseif grow == "LEFT" then
        point = rightPoint[anchor] or "RIGHT"
        baseX = anchor:find("RIGHT") and ox or (anchor:find("LEFT") and (ox + maxSz) or (ox + maxSz / 2))
    elseif grow == "UP" then
        point = bottomPoint[anchor] or "BOTTOM"
        baseY = anchor:find("^BOTTOM") and oy or (anchor:find("^TOP") and (oy - maxSz) or (oy - maxSz / 2))
    else
        point = topPoint[anchor] or "TOP"
        baseY = anchor:find("^TOP") and oy or (anchor:find("^BOTTOM") and (oy + maxSz) or (oy + maxSz / 2))
    end
    local leftFirst = grow == "LEFT" and st.leftFirst
    local cursor = grow == "CENTER" and -total / 2 or (leftFirst and total or 0)
    for i = 1, count do
        local icon = st.icons[i]
        local size = icon.size
        local x, y = baseX, baseY
        if grow == "CENTER" then
            x = ox + cursor + size / 2
            cursor = cursor + size + 1
        elseif grow == "RIGHT" then
            x = baseX + cursor
            cursor = cursor + size + 1
        elseif leftFirst then
            cursor = cursor - size
            x = baseX - cursor
            cursor = cursor - 1
        elseif grow == "LEFT" then
            x = baseX - cursor
            cursor = cursor + size + 1
        elseif grow == "UP" then
            y = baseY + cursor
            cursor = cursor + size + 1
        else
            y = baseY - cursor
            cursor = cursor + size + 1
        end
        if icon.placedX ~= x or icon.placedY ~= y or icon.placedP ~= point or icon.placedA ~= anchor then
            icon.placedX, icon.placedY, icon.placedP, icon.placedA = x, y, point, anchor
            icon:ClearAllPoints()
            icon:SetPoint(point, b.health, anchor, x, y)
        end
    end
end

-- One glowing icon per frame: the first that wants it (indications first). Over GLOW_LIMIT glowing frames, and
-- for the other icons that want it, a static coloured border. Frames held at the limit (S.starved) get a freed
-- slot as soon as one is free.
S.starved = {}
local feed = {}
function S.Glow(b)
    local chosen
    for _, st in ipairs(b.stacks) do
        for i = 1, st.n or 0 do
            if not chosen and st.icons[i].wantGlow then chosen = st.icons[i] end
        end
    end
    local wasReal = b.glowReal
    local real
    if b.preview then
        -- the options preview glows without taking a slot of the real frames
        real, wasReal = chosen ~= nil, false
    else
        if wasReal then S.glowCount = S.glowCount - 1 end
        real = chosen ~= nil and S.glowCount < S.GLOW_LIMIT
        if real then S.glowCount = S.glowCount + 1 end
        b.glowReal = real
        S.starved[b] = (chosen ~= nil and not real) or nil
    end
    for _, st in ipairs(b.stacks) do
        for i = 1, st.n or 0 do
            local icon = st.icons[i]
            local glow = real and icon == chosen
            local color = icon.harm and RED or GOLD
            if icon.glowing ~= glow or (glow and (icon.glowColor ~= color or icon.glowSize ~= icon.size)) then
                icon.glowing = glow
                icon.glowColor = glow and color or nil
                icon.glowSize = glow and icon.size or nil
                Suite.SetGlow(icon, glow, color)
            end
            local static = icon.wantGlow and not glow or false
            if icon.static ~= static then
                icon.static = static
                paint(icon)
            end
        end
    end
    if wasReal and not real then S.Feed() end
end

function S.Feed()
    if S.feeding or not next(S.starved) then return end
    S.feeding = true
    local n = 0
    for wb in pairs(S.starved) do
        n = n + 1
        feed[n] = wb
    end
    for i = 1, n do
        local wb = feed[i]
        feed[i] = nil
        if S.glowCount < S.GLOW_LIMIT then S.Glow(wb) end
    end
    S.feeding = false
end

-- The name gives room to the shown stack when anchored at the top (§14.22).
function S.FitName(b, s)
    if GF.LayoutNameRow then
        GF.LayoutNameRow(b, s)
        return
    end
    local width = (tonumber(s.gfWidth) or 90) - 6
    local indW = b.indStack.width or 0
    local conf = b.indStack.conf
    local top = conf and conf.anchor and conf.anchor:find("^TOP") ~= nil
    if indW > 0 and top then width = width - indW - 2 end
    if width < 1 then width = 1 end
    if b.nameW ~= width then
        b.nameW = width
        b.nameText:SetWidth(width)
    end
end

function S.Build(b)
    local layer = CreateFrame("Frame", nil, b)
    layer:EnableMouse(false)
    layer:SetAllPoints(b)
    layer:SetFrameLevel(b:GetFrameLevel() + 3)
    b.auraLayer = layer
    b.indStack = { icons = {}, n = 0, width = 0, centred = true, leftFirst = true, countCenter = true }
    b.stacks = { b.indStack }
    local pws = CreateFrame("Frame", nil, b.over)
    pws:EnableMouse(false)
    pws:SetFrameLevel(b.over:GetFrameLevel() + 1)
    pws:Hide()
    pws.owner = b
    pws.vis = false
    pws.bg = pws:CreateTexture(nil, "BACKGROUND")
    pws.bg:SetAllPoints(pws)
    pws.bg:SetVertexColor(0, 0, 0, 0.78)
    pws.outer = pws:CreateTexture(nil, "ARTWORK")
    pws.outer:SetPoint("TOPLEFT", pws, "TOPLEFT", 1, -1)
    pws.outer:SetPoint("BOTTOMRIGHT", pws, "BOTTOMRIGHT", -1, 1)
    pws.outer:SetVertexColor(1, 0.9, 0.1, 1)
    local inner = CreateFrame("Frame", nil, pws)
    inner:EnableMouse(false)
    inner:SetPoint("CENTER", pws, "CENTER", 0, 0)
    inner:SetFrameLevel(pws:GetFrameLevel() + 1)
    pws.inner = inner
    pws.innerBg = inner:CreateTexture(nil, "BACKGROUND")
    pws.innerBg:SetPoint("CENTER", inner, "CENTER", 0, 0)
    pws.innerBg:SetVertexColor(0, 0, 0, 0.95)
    pws.innerSoul = inner:CreateTexture(nil, "OVERLAY")
    pws.innerSoul:SetAllPoints(inner)
    pws.innerSoul:SetVertexColor(1, 0.15, 0.15, 1)
    b.pws = pws
end

S.PWS_ATLAS = {
    diamond = "Interface\\AddOns\\ForeverUI\\Art\\GroupFrames\\Swipe-Diamond",
    circle = "Interface\\AddOns\\ForeverUI\\Art\\GroupFrames\\Swipe-Circle",
    square = "Interface\\AddOns\\ForeverUI\\Art\\GroupFrames\\Swipe-Square",
}

function S.SetSwipeFrame(tex, progress)
    if progress < 0 then progress = 0 elseif progress > 1 then progress = 1 end
    local idx = floor(progress * 255 + 0.5)
    if tex.atlasIdx == idx then return end
    tex.atlasIdx = idx
    local col, row = idx % 16, floor(idx / 16)
    tex:SetTexCoord((col * 32 + 1) / 512, ((col + 1) * 32 - 1) / 512, (row * 32 + 1) / 512, ((row + 1) * 32 - 1) / 512)
end

function S.SetPwsProgress(tex, anim, fullH, progress)
    if anim == "up" or anim == "down" then
        if progress < 0 then progress = 0 elseif progress > 1 then progress = 1 end
        local px = floor(fullH * progress + 0.5)
        if px <= 0 then
            tex.linPx = 0
            return false
        end
        if tex.linPx ~= px then
            tex.linPx = px
            local k = px / fullH
            tex:SetHeight(px)
            if anim == "up" then
                tex:SetTexCoord(0, 1, 0, k)
            else
                tex:SetTexCoord(0, 1, 1 - k, 1)
            end
        end
        return true
    end
    S.SetSwipeFrame(tex, progress)
    return true
end

local pwsLive, pwsLiveN, pwsPos = {}, 0, {}
local pwsTicker = CreateFrame("Frame")
pwsTicker:Hide()
S.pwsTicker = pwsTicker
local pwsAcc = 0

local function pwsTrack(pws, on)
    local idx = pwsPos[pws]
    if on then
        if not idx then
            pwsLiveN = pwsLiveN + 1
            pwsLive[pwsLiveN] = pws
            pwsPos[pws] = pwsLiveN
            if pwsLiveN == 1 then pwsAcc = 0; pwsTicker:Show() end
        end
    elseif idx then
        local last = pwsLive[pwsLiveN]
        pwsLive[idx] = last
        if last then pwsPos[last] = idx end
        pwsLive[pwsLiveN] = nil
        pwsPos[pws] = nil
        pwsLiveN = pwsLiveN - 1
        if pwsLiveN == 0 then pwsTicker:Hide() end
    end
end

local function updatePwsFrames(pws, now)
    local hasPws = pws.pwsStatic or (pws.pwsDur and pws.pwsDur > 0 and pws.pwsExp and pws.pwsExp > now) or false
    local hasWs = (pws.wsDur and pws.wsDur > 0 and pws.wsExp and pws.wsExp > now) or false
    if not (hasPws or hasWs) then
        pwsTrack(pws, false)
        vis(pws, false)
        return false
    end
    local anim = pws.anim or "radial"
    local showOuter, showSoul = false, false
    if hasPws then
        local prog = pws.pwsStatic and 1 or ((pws.pwsExp - now) / pws.pwsDur)
        showOuter = S.SetPwsProgress(pws.outer, anim, pws.outerH or 16, prog)
    end
    if hasWs then
        showSoul = S.SetPwsProgress(pws.innerSoul, anim, pws.innerH or 10, (pws.wsExp - now) / pws.wsDur)
    end
    local mine = pws.isMine ~= false
    if pws.paintedMine ~= mine then
        pws.paintedMine = mine
        if mine then
            pws.bg:SetVertexColor(0, 0, 0, 0.78)
            pws.outer:SetVertexColor(1, 0.9, 0.1, 1)
        else
            pws.bg:SetVertexColor(0, 0, 0, 0.35)
            pws.outer:SetVertexColor(0.68, 0.62, 0.25, 0.55)
        end
    end
    vis(pws.bg, showOuter)
    vis(pws.outer, showOuter)
    vis(pws.innerBg, showSoul)
    vis(pws.innerSoul, showSoul)
    vis(pws, true)
    return true
end

pwsTicker:SetScript("OnUpdate", function(_, elapsed)
    pwsAcc = pwsAcc + elapsed
    if pwsAcc < 0.05 then return end
    pwsAcc = 0
    local now = GetTime()
    local i = 1
    while i <= pwsLiveN do
        if updatePwsFrames(pwsLive[i], now) then i = i + 1 end
    end
end)

function S.ClearPws(b)
    local pws = b and b.pws
    if not pws then return end
    pws.pwsStatic, pws.pwsDur, pws.pwsExp, pws.wsDur, pws.wsExp = nil, nil, nil, nil, nil
    pwsTrack(pws, false)
    vis(pws, false)
end

function S.StylePws(b, s)
    local pws = b and b.pws
    if not pws then return end
    local shape = s.gfPwsShape or "diamond"
    local anim = s.gfPwsAnim or "radial"
    local linear = anim == "up" or anim == "down"
    local tex = linear and (SHAPE_TEX[shape] or SHAPE_TEX.diamond) or (S.PWS_ATLAS[shape] or S.PWS_ATLAS.diamond)
    if pws.atlasTex ~= tex or pws.anim ~= anim then
        pws.atlasTex = tex
        pws.anim = anim
        for _, t in ipairs({ pws.bg, pws.outer, pws.innerBg, pws.innerSoul }) do
            t:SetTexture(tex)
            t.atlasIdx = nil
            t.linPx = nil
        end
    end
    if linear then
        pws.bg:SetTexCoord(0, 1, 0, 1)
        pws.innerBg:SetTexCoord(0, 1, 0, 1)
    else
        S.SetSwipeFrame(pws.bg, 1)
        S.SetSwipeFrame(pws.innerBg, 1)
    end
    local size = tonumber(s.gfPwsSize) or 15
    local innerSize = math.max(4, floor(size * 0.42 + 0.5))
    local outerH = math.max(2, size - 2)
    pws.outerH, pws.innerH = outerH, innerSize
    pws.outer.linPx, pws.innerSoul.linPx = nil, nil
    pws:SetWidth(size)
    pws:SetHeight(size)
    pws.inner:SetWidth(innerSize)
    pws.inner:SetHeight(innerSize)
    pws.innerBg:SetWidth(innerSize + 2)
    pws.innerBg:SetHeight(innerSize + 2)
    pws.outer:ClearAllPoints()
    pws.innerSoul:ClearAllPoints()
    if anim == "up" then
        pws.outer:SetPoint("TOPLEFT", pws, "TOPLEFT", 1, -1)
        pws.outer:SetPoint("TOPRIGHT", pws, "TOPRIGHT", -1, -1)
        pws.innerSoul:SetPoint("TOPLEFT", pws.inner, "TOPLEFT", 0, 0)
        pws.innerSoul:SetPoint("TOPRIGHT", pws.inner, "TOPRIGHT", 0, 0)
    elseif anim == "down" then
        pws.outer:SetPoint("BOTTOMLEFT", pws, "BOTTOMLEFT", 1, 1)
        pws.outer:SetPoint("BOTTOMRIGHT", pws, "BOTTOMRIGHT", -1, 1)
        pws.innerSoul:SetPoint("BOTTOMLEFT", pws.inner, "BOTTOMLEFT", 0, 0)
        pws.innerSoul:SetPoint("BOTTOMRIGHT", pws.inner, "BOTTOMRIGHT", 0, 0)
    else
        pws.outer:SetPoint("TOPLEFT", pws, "TOPLEFT", 1, -1)
        pws.outer:SetPoint("BOTTOMRIGHT", pws, "BOTTOMRIGHT", -1, 1)
        pws.innerSoul:SetAllPoints(pws.inner)
    end
    local anchor = s.gfPwsAnchor or "BOTTOMRIGHT"
    pws:ClearAllPoints()
    pws:SetPoint(anchor, b.health, anchor, tonumber(s.gfPwsX) or -2, tonumber(s.gfPwsY) or 2)
    if not s.gfPws then S.ClearPws(b) end
end

function S.DrawPws(b, pwsDur, pwsExp, wsDur, wsExp, now, preview, isMine)
    local pws = b and b.pws
    if not pws then return end
    local hasPws = pwsDur and ((pwsDur > 0 and pwsExp and pwsExp > now) or pwsDur == -1) or false
    local hasWs = wsDur and wsDur > 0 and wsExp and wsExp > now or false
    if not (hasPws or hasWs) then
        S.ClearPws(b)
        return
    end
    pws.isMine = isMine ~= false
    if pwsDur == -1 then
        pws.pwsStatic, pws.pwsDur, pws.pwsExp = true, nil, nil
    else
        pws.pwsStatic, pws.pwsDur, pws.pwsExp = nil, pwsDur, pwsExp
    end
    pws.wsDur, pws.wsExp = wsDur, wsExp
    if updatePwsFrames(pws, now) and not preview and not b.preview and ((hasPws and not pws.pwsStatic) or hasWs) then
        pwsTrack(pws, true)
    else
        pwsTrack(pws, false)
    end
end

function S.Style(b, s)
    b.nameW = nil
    b.indStack.conf = GF.Auras.indConf
    for _, st in ipairs(b.stacks) do
        for _, icon in ipairs(st.icons) do S.StyleIcon(icon, st) end
    end
    S.StylePws(b, s)
end

-- /fuigroup perf and report
function S.Describe()
    local starved, blinking = 0, 0
    for _ in pairs(S.starved) do starved = starved + 1 end
    for i = 1, blinkN do
        if not blinkers[i].owner.preview then blinking = blinking + 1 end
    end
    return ("stacks: ticker icons %d, blinking %d, glowing frames %d/%d (waiting %d), desaturation %s"):format(liveN,
        blinking, S.glowCount, S.GLOW_LIMIT, starved,
        S.desaturated == nil and "-" or S.desaturated and "yes" or "no (grey tint)")
end

---------------------------------------------------------------------------------------------------
-- Places of a whole stack (the options page preview drags them; pure, in pixels of the health area, origin at
-- its bottom left, y up)
---------------------------------------------------------------------------------------------------
S.SNAPS = { "TOPLEFT", "TOP", "TOPRIGHT", "LEFT", "CENTER", "RIGHT", "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT" }
S.SNAP_RADIUS = 6                          -- a drop this close to a point's resting place snaps onto it
S.RANGE_X, S.RANGE_Y = 60, 40              -- the X / Y offsets the options allow

-- Where a point of a w x h area lies.
function S.PointXY(point, w, h)
    local x, y = w / 2, h / 2
    if point:find("LEFT") then x = 0 elseif point:find("RIGHT") then x = w end
    if point:find("^TOP") then y = h elseif point:find("^BOTTOM") then y = 0 end
    return x, y
end

-- The resting offset of a snapped stack: 2 px in from the edges of its point (0 in the middle).
function S.Inset(point)
    local x, y = 0, 0
    if point:find("LEFT") then x = 2 elseif point:find("RIGHT") then x = -2 end
    if point:find("^TOP") then y = -2 elseif point:find("^BOTTOM") then y = 2 end
    return x, y
end

-- The spot a stack hangs on: its point plus the offset.
function S.SpotOf(anchor, x, y, w, h)
    local px, py = S.PointXY(anchor or "CENTER", w, h)
    return px + (tonumber(x) or 0), py + (tonumber(y) or 0)
end

local function clamp(v, limit)
    v = math.floor(v + 0.5)
    if v > limit then return limit elseif v < -limit then return -limit end
    return v
end

-- A dropped spot -> the nearest of the 9 points and the offset from it. Snapped (free = false, no Shift): within
-- S.SNAP_RADIUS of the point's resting place the offset becomes that resting inset.
function S.Snap(w, h, sx, sy, free)
    local best, bestD
    for _, point in ipairs(S.SNAPS) do
        local px, py = S.PointXY(point, w, h)
        local d = (sx - px) * (sx - px) + (sy - py) * (sy - py)
        if not bestD or d < bestD then best, bestD = point, d end
    end
    local px, py = S.PointXY(best, w, h)
    local ox, oy = sx - px, sy - py
    if not free then
        local ix, iy = S.Inset(best)
        if (ox - ix) * (ox - ix) + (oy - iy) * (oy - iy) <= S.SNAP_RADIUS * S.SNAP_RADIUS then ox, oy = ix, iy end
    end
    return best, clamp(ox, S.RANGE_X), clamp(oy, S.RANGE_Y)
end

-- Arrow keys move a stack by 1 px.
local NUDGE = { UP = { 0, 1 }, DOWN = { 0, -1 }, LEFT = { -1, 0 }, RIGHT = { 1, 0 } }
function S.Nudge(x, y, key)
    local step = NUDGE[key]
    if not step then return x, y, false end
    return clamp((tonumber(x) or 0) + step[1], S.RANGE_X), clamp((tonumber(y) or 0) + step[2], S.RANGE_Y), true
end

-- The box of one region hung by its `point` on the spot (sx, sy): left, bottom, right, top.
function S.BoxAt(point, sx, sy, w, h)
    local l, b = sx - w / 2, sy - h / 2
    if point:find("LEFT") then l = sx elseif point:find("RIGHT") then l = sx - w end
    if point:find("^TOP") then b = sy - h elseif point:find("^BOTTOM") then b = sy end
    return l, b, l + w, b + h
end

-- The box of a whole stack placed as S.Place does: `count` icons `size` px (total = their row length), or, with a
-- table as the 4th argument, the real sizes of the drawn icons (missing buffs are smaller in combat).
function S.StackRect(conf, w, h, count, size, total)
    local anchor, grow = conf.anchor or "BOTTOMLEFT", conf.grow or "RIGHT"
    local sx, sy = S.SpotOf(anchor, conf.x, conf.y, w, h)
    if type(count) == "table" then
        local sizes = count
        count, size, total = #sizes, 0, 0
        for i, v in ipairs(sizes) do
            if v > size then size = v end
            total = total + v + (i > 1 and 1 or 0)
        end
    end
    if (count or 0) < 1 then return sx, sy, sx, sy end
    total = total or (count * size + (count - 1))
    if grow == "CENTER" then
        local point = anchor:find("^TOP") and "TOP" or anchor:find("^BOTTOM") and "BOTTOM" or "CENTER"
        local _, b, _, t = S.BoxAt(point, sx, sy, size, size)
        return sx - total / 2, b, sx + total / 2, t
    end
    local l, b, r, t = S.BoxAt(anchor, sx, sy, size, size)
    local extra = total - size
    if grow == "RIGHT" then r = r + extra elseif grow == "LEFT" then l = l - extra
    elseif grow == "UP" then t = t + extra else b = b - extra end
    return l, b, r, t
end

-- The sizes of the icons a stack shows now.
function S.Sizes(st, out)
    out = out or {}
    for i = #out, 1, -1 do out[i] = nil end
    for i = 1, st.n or 0 do out[i] = st.icons[i].size or 0 end
    return out
end

-- Two boxes share an area (touching edges do not count); slack: a shared strip this thin or thinner does not count.
function S.Overlaps(a, b, slack)
    slack = slack or 0
    return min(a[3], b[3]) - math.max(a[1], b[1]) > slack and min(a[4], b[4]) - math.max(a[2], b[2]) > slack
end
