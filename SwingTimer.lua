-- ForeverUI Swing Timer: Main Hand, Off Hand, and Ranged auto-attack timing bars in WoW Forever style.
-- Zero idle CPU: shared OnUpdate runs only while at least one swing timer is actively counting down.
local _, ui = ...
local L, W, S = ui.L, ui.Widgets, ui.Style
local format, max, min = string.format, math.max, math.min

local ST = {}
ui.SwingTimer = ST

local midArt = "Interface\\AddOns\\ForeverUI\\Art\\MidCast\\"

local DEFAULTS = {
    enabled = true,
    mh = { scale = 100, opacity = 100, width = 220, height = 18, showTitle = true, showTime = true, visibility = "combat" },
    oh = { scale = 100, opacity = 100, width = 220, height = 16, showTitle = true, showTime = true, visibility = "combat" },
    ranged = { scale = 100, opacity = 100, width = 220, height = 18, showTitle = true, showTime = true, visibility = "combat" },
}

local BAR_SPECS = {
    { key = "mh", name = "ForeverStockUISwingMH", title = L("Правая рука", "Main Hand"), color = { 0.88, 0.72, 0.36, 0.85 }, y = -210 },
    { key = "oh", name = "ForeverStockUISwingOH", title = L("Левая рука", "Off Hand"), color = { 0.62, 0.78, 0.95, 0.85 }, y = -230 },
    { key = "ranged", name = "ForeverStockUISwingRanged", title = L("Дальний бой", "Ranged"), color = { 0.92, 0.56, 0.28, 0.85 }, y = -250 },
}

local bars, editing, inCombat = {}, false, false
local swingDriver = CreateFrame("Frame")
local playerGUID

function ST.DB()
    local s = ui.Settings()
    if type(s.swingTimer) ~= "table" then s.swingTimer = {} end
    local db = s.swingTimer
    if db.enabled == nil then db.enabled = DEFAULTS.enabled end
    for _, spec in ipairs(BAR_SPECS) do
        if type(db[spec.key]) ~= "table" then db[spec.key] = {} end
        for k, v in pairs(DEFAULTS[spec.key]) do
            if db[spec.key][k] == nil then db[spec.key][k] = v end
        end
    end
    return db
end

function ST.BarConfig(key)
    return ST.DB()[key]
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
    if not db.enabled then
        bar:Hide()
        return
    end
    if editing then
        bar:Show()
        return
    end
    local vis = cfg.visibility or "combat"
    local active = bar.running
    if vis == "always" then
        bar:Show()
    elseif vis == "combat" then
        if inCombat or active then bar:Show() else bar:Hide() end
    elseif vis == "ooc" then
        if not inCombat or active then bar:Show() else bar:Hide() end
    else
        bar:Hide()
    end
end

function ST.Apply()
    local db = ST.DB()
    local tex = (ui.Suite and ui.Suite.art and ui.Suite.art.bar) or "Interface\\Buttons\\WHITE8X8"
    for _, bar in pairs(bars) do
        local cfg = db[bar.key]
        local h = cfg.height or 18
        bar:SetSize(cfg.width or 220, h)
        bar:SetScale((cfg.scale or 100) / 100)
        bar:SetAlpha((cfg.opacity or 100) / 100)
        bar.fill:SetStatusBarTexture(tex)
        bar.spark:SetSize(12, max(12, h - 2))
        if W then
            W.SetVisible(bar.title, cfg.showTitle ~= false)
            W.SetVisible(bar.timer, cfg.showTime ~= false)
        else
            if cfg.showTitle ~= false then bar.title:Show() else bar.title:Hide() end
            if cfg.showTime ~= false then bar.timer:Show() else bar.timer:Hide() end
        end
        updateVisibility(bar)
    end
end

local function tickSwings()
    local now = GetTime()
    local anyRunning = false
    for _, bar in pairs(bars) do
        if bar.running then
            local left = bar.endTime - now
            if left <= 0 then
                bar.running = false
                bar.fill:SetValue(0)
                bar.timer:SetText("0.0")
                bar.spark:Hide()
                updateVisibility(bar)
            else
                anyRunning = true
                local frac = min(1, max(0, 1 - (left / bar.duration)))
                bar.fill:SetValue(frac)
                bar.timer:SetText(format("%.1f", left))
                bar.spark:Show()
            end
        end
    end
    if not anyRunning then
        swingDriver:SetScript("OnUpdate", nil)
    end
end

function ST.StartSwing(key, duration)
    local bar = bars[key]
    if not bar or not ST.IsEnabled() or not duration or duration <= 0 then return end
    bar.duration = duration
    bar.endTime = GetTime() + duration
    bar.running = true
    bar.fill:SetMinMaxValues(0, 1)
    bar.fill:SetValue(0)
    bar.timer:SetText(format("%.1f", duration))
    updateVisibility(bar)
    swingDriver:SetScript("OnUpdate", tickSwings)
end

function ST.SetEditing(on)
    editing = on and true or false
    for _, bar in pairs(bars) do
        if editing then
            bar.fill:SetValue(0)
            bar.timer:SetText("0.0")
            bar.spark:Hide()
        end
        updateVisibility(bar)
    end
end

local function createBar(spec)
    local f = CreateFrame("Frame", spec.name, UIParent)
    f:SetSize(220, 18)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, spec.y)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f.key = spec.key

    local bgFill = f:CreateTexture(nil, "BACKGROUND", nil, 1)
    bgFill:SetTexture("Interface\\Buttons\\WHITE8X8")
    bgFill:SetVertexColor(0.03, 0.024, 0.018, 0.94)
    bgFill:SetPoint("TOPLEFT", 2, -2)
    bgFill:SetPoint("BOTTOMRIGHT", -2, 2)
    f.bgFill = bgFill

    local bgTrack = f:CreateTexture(nil, "BACKGROUND", nil, 2)
    bgTrack:SetTexture(midArt .. "uicastingbar-backgrounds")
    bgTrack:SetTexCoord(0, 420 / 512, 59 / 128, 83 / 128)
    bgTrack:SetVertexColor(0.14, 0.11, 0.09, 0.55)
    bgTrack:SetAllPoints(f)
    f.bgTrack = bgTrack

    local fill = CreateFrame("StatusBar", nil, f)
    fill:SetFrameLevel(f:GetFrameLevel() + 1)
    fill:SetPoint("TOPLEFT", 2, -2)
    fill:SetPoint("BOTTOMRIGHT", -2, 2)
    fill:SetMinMaxValues(0, 1)
    fill:SetValue(0)
    fill:SetStatusBarColor(spec.color[1], spec.color[2], spec.color[3], spec.color[4])
    f.fill = fill

    local spark = fill:CreateTexture(nil, "OVERLAY")
    spark:SetTexture(midArt .. "uicastingbar-Edge")
    spark:SetTexCoord(9 / 32, 23 / 32, 4 / 64, 60 / 64)
    spark:SetBlendMode("ADD")
    spark:SetSize(12, 16)
    spark:SetPoint("CENTER", fill:GetStatusBarTexture(), "RIGHT", 0, 0)
    spark:Hide()
    f.spark = spark

    local borderFrame = CreateFrame("Frame", nil, f)
    borderFrame:SetAllPoints(f)
    borderFrame:SetFrameLevel(fill:GetFrameLevel() + 2)
    f.borderFrame = borderFrame

    local borderTex = borderFrame:CreateTexture(nil, "ARTWORK")
    borderTex:SetTexture(midArt .. "uicastingbarborder-atlas")
    borderTex:SetTexCoord(0, 428 / 512, 0, 0.0625)
    borderTex:SetPoint("TOPLEFT", -2, 2)
    borderTex:SetPoint("BOTTOMRIGHT", 2, -2)
    f.borderTex = borderTex

    local title = borderFrame:CreateFontString(nil, "OVERLAY")
    title:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
    title:SetPoint("LEFT", borderFrame, "LEFT", 10, 0)
    title:SetText(spec.title)
    f.title = title

    local timer = borderFrame:CreateFontString(nil, "OVERLAY")
    timer:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
    timer:SetPoint("RIGHT", borderFrame, "RIGHT", -10, 0)
    timer:SetText("0.0")
    f.timer = timer

    f:Hide()
    bars[spec.key] = f
    if ui.RegisterEditFrame then
        ui.RegisterEditFrame(f, spec.title, "cooldowns")
    end
    return f
end

for _, spec in ipairs(BAR_SPECS) do
    createBar(spec)
end

local events = CreateFrame("Frame")
for _, ev in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "COMBAT_LOG_EVENT_UNFILTERED" }) do
    events:RegisterEvent(ev)
end
events:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
        playerGUID = UnitGUID and UnitGUID("player")
        inCombat = InCombatLockdown and InCombatLockdown() or false
        ST.Apply()
    elseif event == "PLAYER_REGEN_DISABLED" then
        inCombat = true
        ST.Apply()
    elseif event == "PLAYER_REGEN_ENABLED" then
        inCombat = false
        ST.Apply()
    elseif event == "COMBAT_LOG_EVENT_UNFILTERED" then
        if not ST.IsEnabled() then return end
        local _, subEvent, sourceGUID = ...
        if not playerGUID then playerGUID = UnitGUID and UnitGUID("player") end
        if sourceGUID ~= playerGUID then return end
        if subEvent == "SWING_DAMAGE" or subEvent == "SWING_MISSED" then
            local mhSpeed, ohSpeed = UnitAttackSpeed and UnitAttackSpeed("player")
            if ohSpeed and ohSpeed > 0 and bars.oh and bars.mh then
                local now = GetTime()
                local mhLeft = bars.mh.running and (bars.mh.endTime - now) or 0
                local ohLeft = bars.oh.running and (bars.oh.endTime - now) or 0
                if ohLeft <= mhLeft then
                    ST.StartSwing("oh", ohSpeed)
                else
                    ST.StartSwing("mh", mhSpeed or 2.0)
                end
            else
                ST.StartSwing("mh", mhSpeed or 2.0)
            end
        elseif subEvent == "RANGE_DAMAGE" or subEvent == "RANGE_MISSED" then
            local rSpeed = UnitRangedDamage and UnitRangedDamage("player")
            ST.StartSwing("ranged", rSpeed or 2.0)
        end
    end
end)

if ForeverStockUIEditMode then
    ForeverStockUIEditMode:HookScript("OnShow", function() ST.SetEditing(true) end)
    ForeverStockUIEditMode:HookScript("OnHide", function() ST.SetEditing(false) end)
end
