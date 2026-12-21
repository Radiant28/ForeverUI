-- ForeverUI Swing Timer: Main Hand, Off Hand, and Ranged auto-attack timing bars.
-- Zero idle CPU: shared OnUpdate runs only while at least one swing timer is actively counting down.
local _, ui = ...
local L, W = ui.L, ui.Widgets
local format, max, min = string.format, math.max, math.min

local ST = {}
ui.SwingTimer = ST

local midArt = "Interface\\AddOns\\ForeverUI\\Art\\MidCast\\"
local swingArt = "Interface\\AddOns\\ForeverUI\\Art\\SwingTimer\\"
local borderOutset = 6
local labelFontSize = 11

local DEFAULTS = { opacity = 100, width = 220, height = 16,
    fillTexture = ui.MediaDefault("swingbar"), showTitle = true, showTime = true, visibility = "combat" }

local firstBarY = -210
local barSpacing = DEFAULTS.height + 2 * borderOutset + 2
local BAR_SPECS = {
    { key = "mh", name = "ForeverStockUISwingMH", title = L("Правая рука", "Main Hand"), color = { 0.88, 0.72, 0.36, 0.85 }, y = firstBarY },
    { key = "oh", name = "ForeverStockUISwingOH", title = L("Левая рука", "Off Hand"), color = { 0.62, 0.78, 0.95, 0.85 }, y = firstBarY - barSpacing },
    { key = "ranged", name = "ForeverStockUISwingRanged", title = L("Дальний бой", "Ranged"), color = { 0.92, 0.56, 0.28, 0.85 }, y = firstBarY - 2 * barSpacing },
}

local bars, editing, inCombat = {}, false, false
local swingDriver = CreateFrame("Frame")
local playerGUID

function ST.DB()
    local s = ui.Settings()
    if type(s.swingTimer) ~= "table" then s.swingTimer = {} end
    local db = s.swingTimer
    if db.enabled == nil then db.enabled = true end
    local sizeVersion = db.standardBarSize
    local layout = type(s.editLayout) == "table" and s.editLayout
    for _, spec in ipairs(BAR_SPECS) do
        if type(db[spec.key]) ~= "table" then db[spec.key] = {} end
        local cfg = db[spec.key]
        if not sizeVersion then
            cfg.width, cfg.height, cfg.scale = DEFAULTS.width, DEFAULTS.height, nil
            -- Edit Mode now owns the bar scale. Reset the live layout to its default scale as well.
            local entryConfig = layout and layout[spec.name]
            if type(entryConfig) == "table" then entryConfig.scale = nil end
        elseif sizeVersion == true and cfg.width == 175 and cfg.height == 20 then
            cfg.width, cfg.height = DEFAULTS.width, DEFAULTS.height
        end
        for k, v in pairs(DEFAULTS) do
            if cfg[k] == nil then cfg[k] = v end
        end
    end
    db.standardBarSize = 2
    return db
end

function ST.BarConfig(key)
    return ST.DB()[key]
end

function ST.DefaultSize()
    return DEFAULTS.width, DEFAULTS.height
end

function ST.IsEnabled()
    return ST.DB().enabled ~= false
end

function ST.SetEnabled(on)
    ST.DB().enabled = on and true or false
    ST.Apply()
end

function ST.Bars()
    return bars
end

local function updateVisibility(bar)
    local db = ST.DB()
    local cfg = db[bar.key]
    if editing then
        bar:Show()
        return
    end
    if not db.enabled then
        bar:Hide()
        return
    end
    local vis = cfg.visibility or "combat"
    local active = bar.running
    if vis == "always" then
        bar:Show()
    elseif vis == "combat" then
        if inCombat or active then bar:Show() else bar:Hide() end
    elseif vis == "ooc" then
        if not inCombat then bar:Show() else bar:Hide() end
    else
        bar:Hide()
    end
end

local function setFillProgress(fill, progress)
    fill:SetValue(progress)
    -- Crop the texture in the same proportion as the visible width.
    fill:GetStatusBarTexture():SetTexCoord(0, progress, 0, 1)
end

local function stopSwing(bar)
    bar.running = false
    setFillProgress(bar.fill, 0)
    bar.timer:SetText("0.0")
    bar.spark:Hide()
    updateVisibility(bar)
end

local function resetSwings()
    swingDriver:SetScript("OnUpdate", nil)
    for _, bar in pairs(bars) do stopSwing(bar) end
end

function ST.Apply()
    local db = ST.DB()
    if not db.enabled then resetSwings() end
    for _, bar in pairs(bars) do
        local cfg = db[bar.key]
        local w, h = cfg.width, cfg.height
        local progress = bar.fill:GetValue()
        bar:SetSize(w, h)
        local fillPath = ui.MediaPath("swingbar", cfg.fillTexture)
        if bar.fillPath ~= fillPath then
            bar.fill:SetStatusBarTexture(fillPath)
            bar.fill:SetStatusBarColor(unpack(bar.fillColor))
            bar.spark:ClearAllPoints()
            bar.spark:SetPoint("CENTER", bar.fill:GetStatusBarTexture(), "RIGHT", 0, 0)
            bar.fillPath = fillPath
        end
        -- The background and fill extend under the frame so the edges stay flush when resized.
        local outerHeight = h + 2 * borderOutset
        local fillOutset = borderOutset - 3
        bar.fill:ClearAllPoints()
        bar.fill:SetPoint("TOPLEFT", bar, "TOPLEFT", -fillOutset, borderOutset - outerHeight * 0.140)
        bar.fill:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", fillOutset, outerHeight * 0.106 - borderOutset)
        setFillProgress(bar.fill, progress)
        local fillWidth = w + 2 * fillOutset
        bar.titleShade:SetWidth(fillWidth * 0.4)
        bar:SetAlpha((cfg.opacity or 100) / 100)
        bar.spark:SetSize(h * 0.45, h * 1.4)
        local size = min(labelFontSize, max(7, h - 4))
        bar.title:SetFont(STANDARD_TEXT_FONT, size, "OUTLINE")
        bar.timer:SetFont(STANDARD_TEXT_FONT, size, "OUTLINE")
        bar.title:SetWidth(fillWidth - (cfg.showTime ~= false and 44 or 8))
        if W then
            W.SetVisible(bar.title, cfg.showTitle ~= false)
            W.SetVisible(bar.timer, cfg.showTime ~= false)
        else
            if cfg.showTitle ~= false then bar.title:Show() else bar.title:Hide() end
            if cfg.showTime ~= false then bar.timer:Show() else bar.timer:Hide() end
        end
        updateVisibility(bar)
        if editing and ui.EditMode then ui.EditMode.RefreshEntry(bar:GetName()) end
    end
end

local function tickSwings()
    local now = GetTime()
    local anyRunning = false
    for _, bar in pairs(bars) do
        if bar.running then
            local left = bar.endTime - now
            if left <= 0 then
                stopSwing(bar)
            else
                anyRunning = true
                local frac = min(1, max(0, 1 - (left / bar.duration)))
                setFillProgress(bar.fill, frac)
                bar.timer:SetText(format("%.1f", left))
                bar.spark:Show()
            end
        end
    end
    if not anyRunning then
        swingDriver:SetScript("OnUpdate", nil)
    end
end

local function changeSpeed(bar, speed)
    if not bar.running then return end
    local now = GetTime()
    local left = bar.endTime - now
    if not speed or speed <= 0 or left <= 0 then
        stopSwing(bar)
    else
        bar.endTime = now + left / bar.duration * speed
        bar.duration = speed
    end
end

function ST.StartSwing(key, duration)
    local bar = bars[key]
    if not bar or not ST.IsEnabled() or not duration or duration <= 0 then return end
    bar.duration = duration
    bar.endTime = GetTime() + duration
    bar.running = true
    setFillProgress(bar.fill, 0)
    bar.spark:Hide()
    bar.timer:SetText(format("%.1f", duration))
    updateVisibility(bar)
    swingDriver:SetScript("OnUpdate", tickSwings)
end

function ST.SetEditing(on)
    editing = on and true or false
    for _, bar in pairs(bars) do
        updateVisibility(bar)
    end
end

local function createBar(spec)
    local f = CreateFrame("Frame", spec.name, UIParent)
    f:SetSize(DEFAULTS.width, DEFAULTS.height)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, spec.y)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f.key = spec.key

    local fill = CreateFrame("StatusBar", nil, f)
    fill:SetFrameLevel(f:GetFrameLevel() + 1)
    fill:SetMinMaxValues(0, 1)
    -- The spark must anchor to an existing texture, even before PLAYER_LOGIN.
    f.fillPath = ui.MediaPath("swingbar", DEFAULTS.fillTexture)
    f.fillColor = spec.color
    fill:SetStatusBarTexture(f.fillPath)
    setFillProgress(fill, 0)
    fill:SetStatusBarColor(unpack(f.fillColor))
    f.fill = fill

    local bgTrack = f:CreateTexture(nil, "BACKGROUND")
    bgTrack:SetTexture(swingArt .. "GraphiteTrack.tga")
    bgTrack:SetAllPoints(fill)
    f.bgTrack = bgTrack

    local spark = fill:CreateTexture(nil, "OVERLAY")
    spark:SetTexture(midArt .. "uicastingbar-Edge")
    spark:SetTexCoord(9 / 32, 23 / 32, 4 / 64, 60 / 64)
    spark:SetBlendMode("ADD")
    spark:SetPoint("CENTER", fill:GetStatusBarTexture(), "RIGHT", 0, 0)
    spark:Hide()
    f.spark = spark

    local borderFrame = CreateFrame("Frame", nil, f)
    borderFrame:SetPoint("TOPLEFT", f, "TOPLEFT", -borderOutset, borderOutset)
    borderFrame:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", borderOutset, -borderOutset)
    borderFrame:SetFrameLevel(fill:GetFrameLevel() + 2)
    f.borderFrame = borderFrame

    -- Preserve the two bevels at every editor width. Only the straight section stretches.
    local function rim(u1, u2)
        local t = borderFrame:CreateTexture(nil, "ARTWORK")
        t:SetTexture(swingArt .. "BronzeRim.tga")
        t:SetTexCoord(u1, u2, 0, 1)
        return t
    end
    local capUV = 24 / 512
    local left, center, right = rim(0, capUV), rim(capUV, 1 - capUV), rim(1 - capUV, 1)
    left:SetWidth(10)
    left:SetPoint("TOPLEFT", 0, 0)
    left:SetPoint("BOTTOMLEFT", 0, 0)
    right:SetWidth(10)
    right:SetPoint("TOPRIGHT", 0, 0)
    right:SetPoint("BOTTOMRIGHT", 0, 0)
    center:SetPoint("TOPLEFT", left, "TOPRIGHT", 0, 0)
    center:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT", 0, 0)
    f.borderTex = center

    -- Shade the inner lip behind the labels.
    for _, side in ipairs({ "LEFT", "RIGHT" }) do
        local shade = borderFrame:CreateTexture(nil, "BACKGROUND")
        shade:SetTexture("Interface\\Buttons\\WHITE8X8")
        shade:SetPoint("TOP" .. side, fill, "TOP" .. side, 0, 0)
        shade:SetPoint("BOTTOM" .. side, fill, "BOTTOM" .. side, 0, 0)
        if side == "LEFT" then
            f.titleShade = shade
            shade:SetGradientAlpha("HORIZONTAL", 0, 0, 0, 0.35, 0, 0, 0, 0)
        else
            shade:SetWidth(10)
            shade:SetGradientAlpha("HORIZONTAL", 0, 0, 0, 0, 0, 0, 0, 0.45)
        end
    end

    local title = borderFrame:CreateFontString(nil, "OVERLAY")
    title:SetFont(STANDARD_TEXT_FONT, labelFontSize, "OUTLINE")
    title:SetPoint("LEFT", fill, "LEFT", 4, 0)
    title:SetJustifyH("LEFT")
    title:SetWordWrap(false)
    title:SetTextColor(1, 1, 1)
    title:SetText(spec.title)
    f.title = title

    local timer = borderFrame:CreateFontString(nil, "OVERLAY")
    timer:SetFont(STANDARD_TEXT_FONT, labelFontSize, "OUTLINE")
    timer:SetPoint("RIGHT", fill, "RIGHT", -4, 0)
    timer:SetTextColor(1, 1, 1)
    timer:SetText("0.0")
    f.timer = timer

    f:Hide()
    bars[spec.key] = f
    if ui.RegisterEditFrame then
        local entry = ui.RegisterEditFrame(f, spec.title, "cooldowns")
        entry.bounds, entry.boundsOnly = { borderFrame }, true
    end
    return f
end

for _, spec in ipairs(BAR_SPECS) do
    createBar(spec)
end

local events = CreateFrame("Frame")
for _, ev in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
    "PLAYER_DEAD", "UNIT_ATTACK_SPEED", "UNIT_RANGEDDAMAGE", "COMBAT_LOG_EVENT_UNFILTERED" }) do
    events:RegisterEvent(ev)
end
events:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
        playerGUID = UnitGUID and UnitGUID("player")
        inCombat = InCombatLockdown and InCombatLockdown() or false
        resetSwings()
        ST.Apply()
    elseif event == "PLAYER_DEAD" then
        resetSwings()
    elseif event == "UNIT_ATTACK_SPEED" then
        if (...) ~= "player" then return end
        local main, off = UnitAttackSpeed("player")
        changeSpeed(bars.mh, main)
        changeSpeed(bars.oh, off)
    elseif event == "UNIT_RANGEDDAMAGE" then
        if (...) == "player" then changeSpeed(bars.ranged, UnitRangedDamage("player")) end
    elseif event == "PLAYER_REGEN_DISABLED" then
        inCombat = true
        ST.Apply()
    elseif event == "PLAYER_REGEN_ENABLED" then
        inCombat = false
        ST.Apply()
    elseif event == "COMBAT_LOG_EVENT_UNFILTERED" then
        local _, subEvent, sourceGUID = ...
        local melee = subEvent == "SWING_DAMAGE" or subEvent == "SWING_MISSED"
        if not melee and subEvent ~= "RANGE_DAMAGE" and subEvent ~= "RANGE_MISSED" then return end
        if not playerGUID then playerGUID = UnitGUID and UnitGUID("player") end
        if not playerGUID or sourceGUID ~= playerGUID then return end
        if melee then
            -- 3.3.5 does not identify the hand. Prefer the earliest ready
            -- weapon, starting with main hand when both are idle.
            local mhSpeed, ohSpeed = UnitAttackSpeed("player")
            if ohSpeed and ohSpeed > 0 and bars.mh.running
                and (not bars.oh.running or bars.oh.endTime < bars.mh.endTime) then
                ST.StartSwing("oh", ohSpeed)
            else
                ST.StartSwing("mh", mhSpeed)
            end
        else
            ST.StartSwing("ranged", UnitRangedDamage("player"))
        end
    end
end)
