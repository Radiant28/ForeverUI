local _, ui = ...
local midArt = "Interface\\AddOns\\ForeverUI\\Art\\MidCast\\"
local bars, settings = {}
-- Stock dimensions are captured before any skinning so option defaults stay stable.
local stock = {
    width = CastingBarFrame:GetWidth(), height = CastingBarFrame:GetHeight(),
    scale = CastingBarFrame:GetScale() * 100,
}
local kindKeys = { player = "castSkinPlayer", pet = "castSkinPet", target = "castSkinTarget", focus = "castSkinFocus",
    boss = "castSkinBoss", arena = "castSkinArena" }

local function enabledFor(state)
    local key = kindKeys[state.kind or "player"]
    return settings.castMidStyle and settings[key] ~= false
end

local function tint(key, fallback)
    local value = settings[key]
    if type(value) ~= "table" then value = fallback end
    return value[1], value[2], value[3], value[4] or 1
end

local function updateTimer(bar)
    local state = bars[bar]
    if not state.restore then return end
    if settings.castTimer and bar.maxValue and (bar.casting or bar.channeling) then
        local value = bar:GetValue()
        local remaining = bar.channeling and value or bar.maxValue - value
        state.timer:SetFormattedText("%." .. (settings.castTimerDecimals or 1) .. "f", math.max(0, remaining))
    else
        state.timer:SetText("")
    end
end

-- Per-cast record for /fuicast: how often the spark was drawn and why it was not.
local function note(state, active, reason)
    local cast = state.cast
    if active and not state.wasActive then
        cast = { frames = 0, shown = 0, hooks = 0, reasons = {} }
        state.cast = cast
    end
    state.wasActive = active
    if not (active and cast) then return end
    cast.frames = cast.frames + 1
    if reason then
        cast.reasons[reason] = (cast.reasons[reason] or 0) + 1
    else
        cast.shown = cast.shown + 1
    end
end

-- Our own spark on the fill edge plus a bright tail that trails it back over the filled part. The client's spark is
-- not used: on Nozdor it is often hidden or off the edge mid-cast. The tail is cut at the bar's start, keeping its
-- brightest end at the spark. Both show only while the bar casts or channels.
local function updateGlow(bar, state, progress)
    local glow, spark = state.glow, state.edge
    local edge = bar:GetWidth() * progress
    local active = bar.casting or bar.channeling
    local reason = not active and "no cast" or edge < 1 and "at start" or nil
    note(state, active, reason)
    if reason then
        spark:Hide()
        glow:Hide()
        return
    end
    -- Kept whole inside the bar: centred on a full (or freshly opened channel) bar, half of it would flash past the
    -- right end.
    local half = spark:GetWidth() / 2
    spark:ClearAllPoints()
    spark:SetPoint("CENTER", bar, "LEFT", math.max(half, math.min(edge, bar:GetWidth() - half)), 0)
    spark:Show()
    local length = settings.castGlowLength or 60
    local reach = math.min(length, edge)
    if length <= 0 or reach < 1 then
        glow:Hide()
        return
    end
    glow:ClearAllPoints()
    glow:SetPoint("TOPRIGHT", bar, "TOPLEFT", edge, 0)
    glow:SetPoint("BOTTOMRIGHT", bar, "BOTTOMLEFT", edge, 0)
    glow:SetWidth(reach)
    glow:SetTexCoord(1 - reach / length, 1, 0, 1)
    glow:Show()
end

local function updateFillCoords(bar)
    local state = bars[bar]
    if not state.restore then return end
    local minimum, maximum = bar:GetMinMaxValues()
    local progress = maximum > minimum and (bar:GetValue() - minimum) / (maximum - minimum) or 0
    progress = math.max(0, math.min(1, progress))
    bar:GetStatusBarTexture():SetTexCoord(0, progress, 0, 1)
    updateGlow(bar, state, progress)
end

local function rememberNativeColor(bar, state)
    local r, g, b, a = bar:GetStatusBarColor()
    local applied = state.appliedColor
    if not applied or r ~= applied[1] or g ~= applied[2] or b ~= applied[3] or a ~= applied[4] then
        state.nativeColor = { r, g, b, a }
    end
end

local function updateColor(bar)
    local state = bars[bar]
    if not state.restore then return end
    local fill = midArt .. (bar.channeling and "uicastingbar-chanel" or "uicastingbar-normal")
    rememberNativeColor(bar, state)
    local fillTex = bar:GetStatusBarTexture()
    if state.fillPath ~= fill then
        bar:SetStatusBarTexture(fill, "BORDER")
        fillTex = bar:GetStatusBarTexture()
        state.fillPath = fill
    end
    if fillTex:GetDrawLayer() ~= "BORDER" then
        fillTex:SetDrawLayer("BORDER")
    end
    updateFillCoords(bar)
    if bar.casting or bar.channeling then
        if state.shield and state.shield:IsShown() then
            bar:SetStatusBarColor(tint("castShieldColor", { 0.64, 0.65, 0.71 }))
        elseif bar.channeling then
            bar:SetStatusBarColor(tint("castChannelColor", { 1, 1, 1 }))
        else
            bar:SetStatusBarColor(tint("castFillColor", { 1, 1, 1 }))
        end
        state.appliedColor = { bar:GetStatusBarColor() }
        -- Near-white, so it still lifts the bright yellow fill (a gold tail saturates into it and is lost); shaded by
        -- the bar's tint so a grey uninterruptible cast gets a grey tail.
        local r, g, b = bar:GetStatusBarColor()
        state.glow:SetVertexColor(r, g * 0.97, b * 0.85, (settings.castGlowAlpha or 70) / 100)
    end
end

local function rememberBounds(region)
    local width, height = region:GetWidth(), region:GetHeight()
    local points = {}
    for i = 1, region:GetNumPoints() do points[i] = { region:GetPoint(i) } end
    return function()
        region:ClearAllPoints()
        region:SetSize(width, height)
        for _, point in ipairs(points) do region:SetPoint(unpack(point, 1, 5)) end
    end
end

local function rememberArt(texture)
    local file = texture:GetTexture()
    local coords = { texture:GetTexCoord() }
    local width, height = texture:GetWidth(), texture:GetHeight()
    local layer = { texture:GetDrawLayer() }
    return function()
        texture:SetTexture(file)
        texture:SetTexCoord(unpack(coords))
        texture:SetSize(width, height)
        if layer[1] then texture:SetDrawLayer(unpack(layer)) end
    end
end

local function enableAlternative(bar, state)
    local width, height, scale = bar:GetWidth(), bar:GetHeight(), bar:GetScale()
    local texture = bar:GetStatusBarTexture()
    local nativeFill = texture:GetTexture()
    local nativeFillLayer = { texture:GetDrawLayer() }
    local nativeFillCoords = { texture:GetTexCoord() }
    state.fillPath, state.appliedColor = nil, nil
    rememberNativeColor(bar, state)

    local spell = state.spell
    local spellBounds = rememberBounds(spell)
    local font = { spell:GetFont() }
    local spellLayer = { spell:GetDrawLayer() }
    local justify, wrap = spell:GetJustifyH(), spell:CanWordWrap()
    local borderAlpha = state.border and state.border:GetAlpha()
    local shieldAlpha = state.shield and state.shield:GetAlpha()
    local sparkArt = state.spark and rememberArt(state.spark)
    local sparkAlpha = state.spark and state.spark:GetAlpha()
    local flashArt = state.flash and rememberArt(state.flash)
    local flashBounds = state.flash and rememberBounds(state.flash)
    local icon = state.icon
    local iconWidth, iconHeight, iconShown
    if icon then iconWidth, iconHeight, iconShown = icon:GetWidth(), icon:GetHeight(), icon:IsShown() end

    state.restore = function()
        rememberNativeColor(bar, state)
        if bar == CastingBarFrame or state.kind == "target" or state.kind == "focus" then
            bar:SetSize(width, height)
        end
        if bar == CastingBarFrame then
            bar:SetScale(scale)
        end
        bar:SetStatusBarTexture(nativeFill)
        local restoredFill = bar:GetStatusBarTexture()
        restoredFill:SetDrawLayer(unpack(nativeFillLayer))
        restoredFill:SetTexCoord(unpack(nativeFillCoords))
        bar:SetStatusBarColor(unpack(state.nativeColor))
        spell:SetFont(unpack(font))
        spell:SetDrawLayer(unpack(spellLayer))
        spell:SetJustifyH(justify)
        spell:SetWordWrap(wrap)
        spellBounds()
        if state.border then state.border:SetAlpha(borderAlpha) end
        if state.shield then state.shield:SetAlpha(shieldAlpha) end
        if sparkArt then
            sparkArt()
            state.spark:SetAlpha(sparkAlpha)
        end
        if flashArt then
            flashArt()
            flashBounds()
        end
        if icon then
            icon:SetSize(iconWidth, iconHeight)
            if iconShown then icon:Show() else icon:Hide() end
        end
        for _, region in ipairs(state.regions) do region:Hide() end
        state.glow:Hide()
        state.edge:Hide()
    end

    if state.border then state.border:SetAlpha(0) end
    if state.shield then state.shield:SetAlpha(0) end
    -- Our spark (state.edge) replaces it; the client keeps moving and toggling its own, unseen.
    if state.spark then state.spark:SetAlpha(0) end
    spell:SetDrawLayer("OVERLAY", 1)
    for _, region in ipairs(state.regions) do region:Show() end
end

local function layout(bar, state)
    if not enabledFor(state) then
        local restore = state.restore
        state.restore = nil
        if restore then restore() end
        if bar == CastingBarFrame then bar:SetScale(settings.castScale / 100) end
        return
    end
    if not state.restore then enableAlternative(bar, state) end

    local player = bar == CastingBarFrame
    if player then
        bar:SetSize(settings.castWidth, settings.castHeight)
        bar:SetScale(settings.castScale / 100)
    elseif state.kind == "target" then
        local w = tonumber(settings.castTargetWidth)
        local h = tonumber(settings.castTargetHeight)
        if w and h then bar:SetSize(w, h)
        elseif w then bar:SetWidth(w)
        elseif h then bar:SetHeight(h) end
    elseif state.kind == "focus" then
        local w = tonumber(settings.castFocusWidth)
        local h = tonumber(settings.castFocusHeight)
        if w and h then bar:SetSize(w, h)
        elseif w then bar:SetWidth(w)
        elseif h then bar:SetHeight(h) end
    end

    local font = ui.MediaPath("font", settings.castFont)
    local size = player and settings.castFontSize or math.min(settings.castFontSize, 11)
    local headerHeight = size + 4
    local width = bar:GetWidth()
    local rightPadding = settings.castTimer and size * 3 + 7 or 5
    local timerAbove = settings.castCenterText and settings.castTimer and width - 2 * rightPadding < 2 * size
    state.header:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 0, -headerHeight)
    local outline = settings.castFontOutline or "OUTLINE"
    state.spell:SetFont(font, size, outline)
    state.spell:ClearAllPoints()
    if settings.castCenterText then
        state.spell:SetPoint("CENTER", bar, "BOTTOM", 0, -headerHeight / 2)
        state.spell:SetWidth(math.max(1, width - 2 * (timerAbove and 5 or rightPadding)))
    else
        state.spell:SetPoint("LEFT", bar, "BOTTOMLEFT", 5, -headerHeight / 2)
        state.spell:SetWidth(math.max(1, width - 5 - rightPadding))
    end
    state.spell:SetHeight(size + 3)
    state.spell:SetJustifyH(settings.castCenterText and "CENTER" or "LEFT")
    state.spell:SetWordWrap(false)
    state.timer:SetFont(font, size, outline)
    state.timer:ClearAllPoints()
    if timerAbove then
        state.timer:SetPoint("BOTTOMRIGHT", bar, "TOPRIGHT", -4, 1)
    else
        state.timer:SetPoint("RIGHT", bar, "BOTTOMRIGHT", -4, -headerHeight / 2)
    end

    if state.icon then
        local iconSize = (settings.castIconSize or 0) > 0 and settings.castIconSize or math.max(16, bar:GetHeight())
        state.icon:SetSize(iconSize, iconSize)
        if settings.castIcon then state.icon:Show() else state.icon:Hide() end
    end
    -- Exactly the bar's height: anything taller would stick out past the bar's border.
    state.edge:SetSize(settings.castSparkWidth or 14, bar:GetHeight())
    if state.flash then
        state.flash:SetTexture(midArt .. "uicastingbarborder-atlas")
        state.flash:SetTexCoord(0, 428 / 512, 0.9375, 1)
        state.flash:ClearAllPoints()
        state.flash:SetPoint("TOPLEFT", bar, "TOPLEFT", -2, 2)
        state.flash:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 2, -2)
    end
    updateColor(bar)
    updateTimer(bar)
end

local function barKind(bar, name)
    if bar == CastingBarFrame then return "player" end
    if bar == PetCastingBarFrame then return "pet" end
    if name:match("^Boss%d") then return "boss" end
    if name:match("^ArenaEnemyFrame") then return "arena" end
    if name:match("^Focus") then return "focus" end
    return "target"
end

local function skin(bar)
    if not bar or not settings or bars[bar] then return end
    local name = bar:GetName()
    local spell = name and _G[name .. "Text"]
    if not spell then return end
    local state = {
        kind = barKind(bar, name),
        spell = spell,
        border = _G[name .. "Border"],
        icon = _G[name .. "Icon"],
        shield = _G[name .. "BorderShield"],
        spark = _G[name .. "Spark"],
        flash = _G[name .. "Flash"],
    }
    bars[bar] = state

    state.header = bar:CreateTexture(nil, "BACKGROUND", nil, 1)
    state.header:SetTexture(midArt .. "uicastingbar-backgrounds")
    state.header:SetTexCoord(0, 421 / 512, 0, 59 / 128)
    state.header:SetPoint("TOPLEFT", bar, "TOPLEFT")
    state.midTrack = bar:CreateTexture(nil, "BACKGROUND", nil, 2)
    state.midTrack:SetTexture(midArt .. "uicastingbar-backgrounds")
    state.midTrack:SetTexCoord(0, 420 / 512, 59 / 128, 83 / 128)
    state.midTrack:SetAllPoints(bar)
    state.progressBorder = bar:CreateTexture(nil, "ARTWORK", nil, 3)
    state.progressBorder:SetTexture(midArt .. "uicastingbarborder-atlas")
    state.progressBorder:SetTexCoord(0, 428 / 512, 0, 0.0625)
    state.progressBorder:SetAllPoints(bar)
    -- Over the fill, under the bar's border; its right edge sits on the fill edge (under the spark).
    state.glow = bar:CreateTexture(nil, "ARTWORK", nil, 1)
    state.glowLoaded = state.glow:SetTexture(midArt .. "uicastingbar-Glow") and true or false
    state.glow:SetBlendMode("ADD")
    state.glow:Hide()
    -- Own spark on the fill edge: over the fill (BORDER) and alongside the tail (ARTWORK ADD), under progressBorder.
    -- Cropped to columns 9-23 of 32 and rows 4-60 of 64: removes empty margins while keeping the fade-to-zero edge.
    state.edge = bar:CreateTexture(nil, "ARTWORK", nil, 2)
    state.edge:SetTexture(midArt .. "uicastingbar-Edge")
    state.edge:SetTexCoord(9 / 32, 23 / 32, 4 / 64, 60 / 64)
    state.edge:SetBlendMode("ADD")
    state.edge:Hide()
    state.timer = bar:CreateFontString(nil, "OVERLAY", nil, 2)
    state.regions = { state.header, state.midTrack, state.progressBorder, state.timer }
    for _, region in ipairs(state.regions) do region:Hide() end

    bar:HookScript("OnValueChanged", function(self)
        local cast = state.cast
        if cast then cast.hooks = cast.hooks + 1 end
        updateFillCoords(self)
    end)
    bar:HookScript("OnUpdate", updateTimer)
    bar:HookScript("OnShow", function(self)
        updateColor(self)
        updateTimer(self)
    end)
    bar:HookScript("OnEvent", function(self, event, unit)
        if unit == self.unit or event == self.updateEvent or event == "PLAYER_ENTERING_WORLD" then
            updateColor(self)
            updateTimer(self)
        end
    end)
    layout(bar, state)
end

local function apply()
    for bar, state in pairs(bars) do layout(bar, state) end
end

local function skinArena()
    for index = 1, 5 do skin(_G["ArenaEnemyFrame" .. index .. "CastingBar"]) end
end

-- Fill, spark and tail are redrawn every frame by our own driver, so they do not depend on the client still running
-- the bar's OnValueChanged hook (another addon's SetScript would silently drop it and freeze them mid-cast).
local driver = CreateFrame("Frame")
driver:SetScript("OnUpdate", function()
    for bar, state in pairs(bars) do
        if state.restore and bar:IsVisible() then updateFillCoords(bar) end
    end
end)

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, event, addon)
    if event == "ADDON_LOADED" then
        if addon == "Blizzard_ArenaUI" then skinArena() end
        return
    end
    self:UnregisterEvent("PLAYER_LOGIN")
    settings = ui.Settings()
    if ui.RegisterEditFrame then
        ui.RegisterEditFrame(CastingBarFrame, nil, "castbar", ui.OptionBinding("castbar", "castScale"))
    end

    skin(CastingBarFrame)
    skin(PetCastingBarFrame)
    skin(TargetFrameSpellBar)
    skin(FocusFrameSpellBar)
    for index = 1, 4 do skin(_G["Boss" .. index .. "TargetFrameSpellBar"]) end
    skinArena()
    if TargetFrame_CreateSpellbar then
        hooksecurefunc("TargetFrame_CreateSpellbar", function(frame) skin(frame.spellbar) end)
    end
    if CastingBarFrame_SetLook then
        hooksecurefunc("CastingBarFrame_SetLook", function(bar)
            local state = bars[bar]
            if state then layout(bar, state) end
        end)
    end
end)

-- /fuicast: sparks and tail of the player's cast bar (layers, visibility, whether the tail texture loaded).
local function describe(region)
    if not region then return "none" end
    local layer, sub = region:GetDrawLayer()
    return (region:IsShown() and "shown" or "hidden") .. " " .. tostring(layer) .. " " .. tostring(sub)
end

local function report()
    local bar = CastingBarFrame
    local state = bars[bar]
    if not state then
        ui.Print("cast bar: not skinned")
        return
    end
    ui.Print(("cast bar: skin %s, casting %s, channeling %s"):format(tostring(state.restore ~= nil),
        tostring(bar.casting), tostring(bar.channeling)))
    ui.Print("client spark: " .. describe(state.spark) .. ", alpha " .. tostring(state.spark and state.spark:GetAlpha()))
    local minimum, maximum = bar:GetMinMaxValues()
    ui.Print(("own spark: %s, value %s of %s..%s, width %s"):format(describe(state.edge), tostring(bar:GetValue()),
        tostring(minimum), tostring(maximum), tostring(bar:GetWidth())))
    ui.Print("fill: " .. describe(bar:GetStatusBarTexture()))
    ui.Print(("tail: %s, texture loaded %s, length %s, alpha %s"):format(describe(state.glow),
        tostring(state.glowLoaded), tostring(settings.castGlowLength), tostring(settings.castGlowAlpha)))
    local cast = state.cast
    if cast then
        local reasons = {}
        for reason, count in pairs(cast.reasons) do reasons[#reasons + 1] = reason .. " " .. count end
        ui.Print(("last cast: %d frames, spark drawn %d, hidden %s, client value hooks %d"):format(cast.frames,
            cast.shown, #reasons > 0 and table.concat(reasons, ", ") or "never", cast.hooks))
    end
end

SLASH_FOREVERUICAST1 = "/fuicast"
SlashCmdList.FOREVERUICAST = report

ui.CastBar = { stock = stock, Apply = function() if settings then apply() end end, Report = report }
