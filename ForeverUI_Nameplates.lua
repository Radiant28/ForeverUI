local _, ui = ...
local wfn = ui.wfn
local CreateFrame, GetTime, GetQuestDifficultyColor = CreateFrame, GetTime, GetQuestDifficultyColor
local UnitGUID, UnitName, UnitLevel, UnitClassification = UnitGUID, UnitName, UnitLevel, UnitClassification
local UnitBuff, UnitDebuff = UnitBuff, UnitDebuff
local UnitAffectingCombat, UnitThreatSituation = UnitAffectingCombat, UnitThreatSituation
local pairs, select, tonumber, tostring = pairs, select, tonumber, tostring
local ceil, floor, min, max, exp, abs = math.ceil, math.floor, math.min, math.max, math.exp, math.abs
local cos, sin, pi, sqrt = math.cos, math.sin, math.pi, math.sqrt

local art = [[Interface\AddOns\ForeverUI\Art\]]
local font = [[Fonts\FRIZQT__.TTF]]
local plateBorder = [[Interface\Tooltips\Nameplate-Border]]
local eliteIcon = [[Interface\Tooltips\elitenameplateicon]]
-- Radial aura timer: a half-plane rotated through texture coordinates and clipped by scroll frames,
-- plus a bright ray on the sweep edge (the 3.3.5 Cooldown model cannot draw an edge line).
local radialHalf, radialEdge = art .. [[Nameplates\Aura-Half]], art .. [[Nameplates\Aura-Edge]]
local WIDTH, HEIGHT, INSET = 120, 14, 2
local NAME_INSET, NAME_HEIGHT = 2, 16
-- Names may run past the bar by this share of its width, so long names are not cut to the bar.
local NAME_SPILL = 0.3
-- Aura icons per plate: cfg.auraCount (1..AURA_MAX, normalised by wfn.NormalizeStyle); slots are made on demand.
local AURA_MAX = 16
local INTERVAL = 0.05
local CROWD_INTERVAL = 0.2
local random = math.random
-- grace: how long a blinking native glow keeps its status. [status]: bar colour by ReadThreat status
-- (cfg.threatColour): 1 = yellow native glow (about to pull), 2/3 = orange or red (the mob is on me).
-- Status 0 or nil keeps the client's colour. One table: the main chunk is at the Lua 5.1 limit of 200 locals.
local THREAT = { grace = 0.15, {1, 0.5, 0}, {1, 0.15, 0.85}, {1, 0.15, 0.85} }
wfn.THREAT = THREAT -- the same colours on the top-edge target plate (ForeverUI_NameplateEdge.lua)

local world = WorldFrame
local driver = CreateFrame("Frame")
local known, visible = {}, {}
-- Shown plates (plate -> view) for the top-edge substitutes in ForeverUI_NameplateEdge.lua.
wfn.visiblePlates = visible
wfn.releasePreviewMouse = function()
    for _, view in pairs(visible) do
        for _, box in pairs(view.boxes) do
            box:EnableMouse(false)
            box:SetScript("OnUpdate", nil)
        end
    end
end
-- Health drain: a loss eases the drawn bar down every frame (exponential, independent of the frame rate) and stops
-- within DRAIN_SNAP of the range; gains, a new unit or a new range are drawn at once. Only draining plates are
-- touched per frame. The drawn bar is our own StatusBar, the client's bar is only read.
local DRAIN_RATE, DRAIN_SNAP = 8, 0.002
local draining = {}

local function SetHealth(view, value)
    view.value = value
    local shown = view.shownValue
    if not shown or value >= shown then
        draining[view] = nil
        view.shownValue = value
        view.health:SetValue(value)
    else
        draining[view] = true
    end
end

-- Forgets the drawn value, so the next one is drawn at once (new unit, new range, plate gone).
local function ResetHealth(view)
    view.shownValue, draining[view] = nil, nil
end

local function DrainHealth(delta)
    local keep = exp(-DRAIN_RATE * delta)
    for view in pairs(draining) do
        local target = view.value
        local shown = target + (view.shownValue - target) * keep
        if shown - target <= ((view.high or 1) - (view.low or 0)) * DRAIN_SNAP then
            shown, draining[view] = target, nil
        end
        view.shownValue = shown
        view.health:SetValue(shown)
    end
end

-- The target plate of the top edge (ForeverUI_NameplateEdge.lua) drains through the same table. Fields, not locals:
-- the main chunk is at the Lua 5.1 limit of 200 locals.
wfn.SetHealth, wfn.ResetHealth = SetHealth, ResetHealth

-- Hands the drawn bar over from one plate to another (the real target plate and ours at the top edge, both ways):
-- the receiver drains on from where the other one was instead of jumping. `from` carries shownValue, low and high;
-- ranges may differ, so the share of the bar is carried. Only a loss still being drawn is carried.
function wfn.CarryHealth(view, from)
    local shown, value = from and (from.shownValue or from.value), view.value
    local low, high, fromLow, fromHigh = view.low or 0, view.high, from and from.low or 0, from and from.high
    if not shown or not value or not high or not fromHigh or high <= low or fromHigh <= fromLow then return end
    shown = min(high, low + (shown - fromLow) / (fromHigh - fromLow) * (high - low))
    if shown <= value then return end
    view.shownValue, draining[view] = shown, true
    view.health:SetValue(shown)
end

local auraRevision = { target = 0, mouseover = 0 }
local plateCount = 0
local elapsed, childCount = 0, -1
local pixelToUI = 1
local cfg, pendingCVars
local defaults = {
    barTexture = art .. "UnitBar-Fill", castTexture = ui.foreverCastFill or art .. "CastBar-Fill", showEliteDragon = true,
    targetScale = 1.05, nonTargetScale = 0.92, targetAlpha = 1,
    nonTargetAlpha = 0.88, outOfCombatAlpha = 0.85, fadeDistance = true,
    nearDepth = 20, farDepth = 75,
    headlineOutOfCombat = false, hideFullHealthOutOfCombat = false, combatOnlyEngaged = true, onlyShowCombatMobs = true, combatOtherAlpha = 0.65,
    crowdSaver = true, crowdThreshold = 15,
    hideFriendlyInDungeons = true, hideTotems = false, hideMinions = true,
    stacking = true, stackForever = false, stackNearestFirst = false, stackBehindAlpha = 0.90, verticalSpacing = 0.90, maxDistance = 41,
    edgeFade = true, edgeFadeInner = 150, edgeFadeOuter = 175,
    -- Over the top edge (ForeverUI_NameplateEdge.lua): the target's own plate and markers of the pack.
    edgeTarget = true, edgeMarkers = true,
    plateOffsetX = 0, plateOffsetY = 0,
    widthEnemy = WIDTH, widthFriend = WIDTH, heightEnemy = HEIGHT, heightFriend = HEIGHT,
    outerLine = 0.25, frameThickness = 1, targetGlow = true, targetGlowStrength = 0.85,
    sideGlow = false, sideGlowFriend = {0.30, 1, 0.42}, sideGlowStrength = 0.55,
    glowSize = 1, glowBlend = "light", level = true, threatColour = true,
    cast = true, castWidthEnemy = 120, castWidthFriend = 120, castHeightEnemy = 15, castHeightFriend = 15,
    castX = 15, castY = 4, castTextSize = 8, castTextPlace = "inside", castTextAlign = "left",
    castIcon = true, castIconSize = 15, castColour = true, previewCast = true,
    castColourOpen = {0.29, 0.85, 0.38}, castColourBusy = {0.98, 0.58, 0.16}, castColourShut = {0.56, 0.56, 0.62},
    nameTextColour = {1, 1, 1},
    nameFont = "", castFont = "", nameSizeEnemy = 12, nameSizeFriend = 12,
    nameColour = "white", nameOutline = "soft", namePlace = "above", nameAlign = "center", nameLift = 0, nameX = 0,
    auraDebuffs = true, auraBuffs = false, auraMine = true, auraOthers = true, auraOthersClass = false,
    auraTimerText = true, auraTimerFont = "", auraTimerSize = 0, auraTimerOutline = "thin", auraTimerColour = {1, 1, 1},
    classColourEnemy = true, classColourFriend = true, friendlyNameOnly = true, friendlyNPCNameOnly = true, clickFollowsPlate = true,
    npcTitles = true, playerGuilds = true, subtitleSize = 10, nameReactionColour = true,
    clickWidth = 160, clickHeight = 20, clickShowZone = false, clickExtendDown = 40,
    hideFriendsInCombat = false,
    friendlyShrinkClickboxInCombat = true,
    stackFriends = false,
    hoverGlow = true, hoverGlowStrength = 0.45, hoverGlowColour = {1, 1, 1}, hoverAlpha = 1, hoverScale = 1.08,
}

local function Clamp(value, low, high, fallback)
    if type(value) ~= "number" or value ~= value then return fallback end
    return max(low, min(high, value))
end

local function LoadConfig()
    local previous = WoWForeverNameplatesDB
    if type(ForeverUI_NameplatesDB) ~= "table" then ForeverUI_NameplatesDB = {} end
    cfg = ForeverUI_NameplatesDB
    if type(previous) == "table" and previous ~= cfg then
        for key, value in pairs(previous) do if cfg[key] == nil then cfg[key] = value end end
    end
    WoWForeverNameplatesDB = cfg
    if not cfg.castSplit then
        cfg.castWidthEnemy, cfg.castWidthFriend = cfg.castWidthEnemy or cfg.castWidth, cfg.castWidthFriend or cfg.castWidth
        cfg.castHeightEnemy, cfg.castHeightFriend = cfg.castHeightEnemy or cfg.castHeight, cfg.castHeightFriend or cfg.castHeight
        cfg.castSplit = true
    end
    -- "Allies not clickable in combat" became "hide ally plates in combat" (2026-12-03, the user's choice): a player
    -- who had turned the old one off keeps allies in combat.
    if cfg.hideFriendsInCombat == nil and cfg.friendlyClickOffInCombat == false then cfg.hideFriendsInCombat = false end
    cfg.friendlyClickOffInCombat = nil
    for key, value in pairs(defaults) do
        if type(value) == "table" then
            if type(cfg[key]) ~= "table" then cfg[key] = {} end
            for i = 1, #value do cfg[key][i] = Clamp(cfg[key][i], 0, 1, value[i]) end
        elseif type(cfg[key]) ~= type(value) then
            cfg[key] = value
        end
    end
    if cfg.barTexture == "" then cfg.barTexture = defaults.barTexture end
    cfg.stackNearestFirst = false
    if not cfg.visTuningV2 then
        if cfg.nonTargetAlpha <= 0.66 then cfg.nonTargetAlpha = 0.88 end
        if cfg.outOfCombatAlpha <= 0.51 then cfg.outOfCombatAlpha = 0.85 end
        if cfg.stackBehindAlpha <= 0.71 then cfg.stackBehindAlpha = 0.90 end
        if cfg.combatOtherAlpha <= 0.26 then cfg.combatOtherAlpha = 0.65 end
        if cfg.targetScale >= 1.14 then cfg.targetScale = 1.05 end
        if cfg.nonTargetScale <= 0.81 then cfg.nonTargetScale = 0.92 end
        cfg.visTuningV2 = true
    end
    if cfg.castTexture == "" then cfg.castTexture = defaults.castTexture end
    cfg.targetScale = Clamp(cfg.targetScale, 1, 1.5, defaults.targetScale)
    if wfn.Data and wfn.Data.InitDB then
        wfn.Data.InitDB(cfg)
        wfn.Data.SyncLegacyConfig(wfn.Data.GetProfile(cfg), cfg)
    end
    cfg.nonTargetScale = Clamp(cfg.nonTargetScale, 0.75, 1, defaults.nonTargetScale)
    cfg.targetAlpha = defaults.targetAlpha
    cfg.nonTargetAlpha = Clamp(cfg.nonTargetAlpha, 0.1, 1, defaults.nonTargetAlpha)
    cfg.stackBehindAlpha = Clamp(cfg.stackBehindAlpha, 0.1, 1, defaults.stackBehindAlpha)
    cfg.outOfCombatAlpha = Clamp(cfg.outOfCombatAlpha, 0.1, 1, defaults.outOfCombatAlpha)
    cfg.nearDepth = Clamp(cfg.nearDepth, 0, 500, defaults.nearDepth)
    cfg.farDepth = Clamp(cfg.farDepth, cfg.nearDepth + 1, 501, max(defaults.farDepth, cfg.nearDepth + 1))
    cfg.verticalSpacing = Clamp(cfg.verticalSpacing, 0.5, 2, defaults.verticalSpacing)
    cfg.combatOtherAlpha = Clamp(cfg.combatOtherAlpha, 0.05, 0.8, defaults.combatOtherAlpha)
    -- The combat radius went with the hiding of distant mobs (2026-12-02): they are dimmed now (combatOtherAlpha).
    cfg.combatNearDepth = nil
    -- Players now always stay in combat and friendly NPCs follow the distance rule.
    cfg.combatKeepFriends = nil
    if type(cfg.classCache) ~= "table" then cfg.classCache = {} end
    if type(cfg.npcTitleCache) ~= "table" then cfg.npcTitleCache = {} end
    if type(cfg.npcEliteCache) ~= "table" then cfg.npcEliteCache = {} end
    if type(cfg.guildCache) ~= "table" then cfg.guildCache = {} end
    -- Learning the gap to the model and lowering plates by it (2026-11-29) were removed the same day at the
    -- user's request; their saved data goes.
    cfg.modelGapCache, cfg.modelLower = nil, nil
    -- Removed 2026-11-28 with the other-faction investigation (client behaviour): faction cache and plate dumps.
    cfg.factionCache, cfg.platesDump, cfg.whyDump = nil, nil, nil
    -- The /wfn debug commands were removed 2026-12-03 at the user's request; their saved reports go.
    cfg.eliteDump, cfg.edgeLog = nil, nil
    cfg.crowdThreshold = Clamp(cfg.crowdThreshold, 5, 60, defaults.crowdThreshold)
    cfg.subtitleSize = Clamp(cfg.subtitleSize, 6, 18, defaults.subtitleSize)
    cfg.edgeFadeInner = Clamp(cfg.edgeFadeInner, 10, 190, defaults.edgeFadeInner)
    cfg.edgeFadeOuter = Clamp(cfg.edgeFadeOuter, 20, 200, defaults.edgeFadeOuter)
    -- The edge-fade defaults moved from 60/120 to 100/160 and on 2026-12-01 to 150/175; profiles still on an old
    -- default follow the new one once, values set by hand stay.
    if not cfg.edgeFadeDefault150 then
        local inner, outer = cfg.edgeFadeInner, cfg.edgeFadeOuter
        if (inner == 60 and outer == 120) or (inner == 100 and outer == 160) then
            cfg.edgeFadeInner, cfg.edgeFadeOuter = defaults.edgeFadeInner, defaults.edgeFadeOuter
        end
        cfg.edgeFadeDefault150 = true
    end
    cfg.edgeFadeDefault100 = nil
    -- The default spacing moved from 1.10 to 0.90; profiles still on the old default follow it once.
    if not cfg.spacingDefault090 then
        if abs(cfg.verticalSpacing - 1.10) < 0.001 then cfg.verticalSpacing = defaults.verticalSpacing end
        cfg.spacingDefault090 = true
    end
    -- The default name size moved from 14 to 12; profiles still on the old default follow it once.
    if not cfg.nameSizeDefault12 then
        if cfg.nameSizeEnemy == 14 then cfg.nameSizeEnemy = defaults.nameSizeEnemy end
        if cfg.nameSizeFriend == 14 then cfg.nameSizeFriend = defaults.nameSizeFriend end
        cfg.nameSizeDefault12 = true
    end
    -- The clickbox that follows the drawn plate is built in.
    cfg.clickFollowsPlate = true
    -- "Click area = health bar" was removed on 2026-12-02 at the user's request: the area is always the set
    -- width x height (grown to the bar with its boxes and to the name). Profiles on the old default width 100
    -- (unused while the bar mode was on, the default) move to the new default 160 once.
    cfg.clickMatchBar = nil
    if not cfg.clickWidthDefault160 then
        if cfg.clickWidth == 100 then cfg.clickWidth = defaults.clickWidth end
        cfg.clickWidthDefault160 = true
    end
    cfg.clickWidth = Clamp(cfg.clickWidth, 20, 250, defaults.clickWidth)
    cfg.clickHeight = Clamp(cfg.clickHeight, 4, 80, defaults.clickHeight)
    -- The click area below the bar (wfn.PlateExt): removed with the plate list on 2026-11-29, back on 2026-12-02
    -- at the user's request, off by default. The list stays compact: in a pack the area of an upper plate may
    -- lie on the bar of the plate below it, and the client picks among overlapping plates itself.
    -- 40 by default since 2026-12-02 (user's choice). Profiles still on the 0 forced from 2026-11-29 move once.
    if cfg.clickExtendDown == 0 and not cfg.clickExtendDefault40 then cfg.clickExtendDown = 40 end
    cfg.clickExtendDefault40 = true
    cfg.clickExtendDown = Clamp(cfg.clickExtendDown, 0, 60, defaults.clickExtendDown)
    cfg.clickExtendDefault30, cfg.clickExtendDefault60 = nil, nil
    if not InCombatLockdown() then wfn.clickExt = cfg.clickExtendDown end
    cfg.hoverGlowStrength = Clamp(cfg.hoverGlowStrength, 0, 1, defaults.hoverGlowStrength)
    cfg.hoverAlpha = Clamp(cfg.hoverAlpha, 0.1, 1, defaults.hoverAlpha)
    cfg.hoverScale = Clamp(cfg.hoverScale, 1, 1.5, defaults.hoverScale)
    cfg.maxDistance = Clamp(cfg.maxDistance, 30, 41, defaults.maxDistance)
    cfg.plateOffsetX = Clamp(cfg.plateOffsetX, -60, 60, defaults.plateOffsetX)
    cfg.plateOffsetY = Clamp(cfg.plateOffsetY, -60, 60, defaults.plateOffsetY)
    cfg.auraTimerSize = Clamp(cfg.auraTimerSize, 0, 24, defaults.auraTimerSize)
    if cfg.auraTimerOutline ~= "none" and cfg.auraTimerOutline ~= "thick" then cfg.auraTimerOutline = "thin" end
    wfn.LoadBoxes(cfg)
    wfn.NormalizeStyle()
    -- The plate list (2026-11-29): the name sits on the bar's top edge and the auras left of the bar. Profiles
    -- still on the old defaults (name 6 px above the bar, aura row 4 px above the name) follow once.
    -- The default lift moved from 8 px to 0 (plates closer to the model); profiles still on 8 follow once.
    if not cfg.modelLowerSet then
        if cfg.plateOffsetY == 8 then cfg.plateOffsetY = 0 end
        cfg.modelLowerSet = true
    end
    if not cfg.plateList then
        if cfg.nameLift == 6 then cfg.nameLift = 0 end
        cfg.plateList = true
    end
    -- The auras went back above the name the same day; a profile moved from 4 to 0 for the row left of the bar
    -- gets its 4 back once.
    if not cfg.auraAboveSet then
        if cfg.plateList and cfg.auraOffsetY == 0 then cfg.auraOffsetY = 4 end
        cfg.auraAboveSet = true
    end
end

local function SetSupportedCVar(name, value)
    local current = GetCVar(name)
    if current ~= nil and tonumber(current) ~= value then
        pcall(SetCVar, name, tostring(value))
    end
end

local function ApplyCVars()
    pendingCVars = InCombatLockdown()
    if pendingCVars then return end
    -- Our own vertical stacking needs the native plates at their real positions: if the client spread
    -- them too, every plate would move twice and jump between the two layouts.
    local native = cfg.stacking and not cfg.stackForever
    SetSupportedCVar("nameplateAllowOverlap", native and 0 or 1)
    if native then SetSupportedCVar("nameplateOverlapV", cfg.verticalSpacing) end
    local distanceCVar = GetCVar("nameplateMaxDistance") ~= nil and "nameplateMaxDistance" or "nameplateDistance"
    SetSupportedCVar(distanceCVar, cfg.maxDistance)
    -- The client then paints enemy player bars in class colours, even on plates without a unit token.
    SetSupportedCVar("ShowClassColorInNameplate", cfg.classColourEnemy and 1 or 0)
end
wfn.ApplyCVars = ApplyCVars

local function MakeText(parent, size)
    local text = parent:CreateFontString(nil, "OVERLAY")
    text:SetFont(font, size, "OUTLINE")
    text:SetShadowColor(0, 0, 0, 1)
    text:SetShadowOffset(1, -1)
    text:SetTextColor(1, 1, 1)
    return text
end

local measure = MakeText(driver, 12)
measure:Hide()

-- Keeps the first `limit` UTF-8 letters of a name (0 keeps all).
local function CutLetters(name, limit)
    if not limit or limit <= 0 then return name end
    local count, i = 0, 1
    while i <= #name do
        count = count + 1
        if count > limit then return name:sub(1, i - 1) .. "..." end
        local byte = name:byte(i)
        i = i + (byte >= 240 and 4 or byte >= 224 and 3 or byte >= 192 and 2 or 1)
    end
    return name
end
wfn.CutLetters = CutLetters

-- Fitted names are cached by name, font and width: a pack of namesakes is measured once, not per plate.
local fitted, fittedCount = {}, 0

local function SetName(view, name)
    view.fullName = name
    local key = name .. "\1" .. tostring(view.nameFont) .. "\1" .. tostring(view.nameSize) .. "\1"
        .. tostring(view.nameFlags) .. "\1" .. view.nameWidth .. "\1" .. (cfg.nameMaxLetters or 0)
    local text = fitted[key]
    if not text then
        text = CutLetters(name, cfg.nameMaxLetters)
        measure:SetFont(view.nameFont, view.nameSize, view.nameFlags)
        measure:SetText(text)
        if measure:GetStringWidth() > view.nameWidth then
            local last = #text
            repeat
                -- Back up to the first byte of the final UTF-8 character before cutting it.
                while text:byte(last) >= 128 and text:byte(last) < 192 do last = last - 1 end
                last = last - 1
                measure:SetText(text:sub(1, last) .. "...")
            until last == 0 or measure:GetStringWidth() <= view.nameWidth
            text = measure:GetText()
        end
        if fittedCount >= 500 then wipe(fitted); fittedCount = 0 end
        fitted[key], fittedCount = text, fittedCount + 1
    end
    if view.name:GetText() ~= text then view.name:SetText(text) end
end

local function Chrome(parent, x, y, width, height, layer, sublevel)
    local texture = parent:CreateTexture(nil, layer or "ARTWORK", nil, sublevel or 0)
    texture:SetTexture(art .. "Nameplate-Chrome")
    texture:SetTexCoord(x / 512, (x + width) / 512, y / 128, (y + height) / 128)
    texture:SetSize(width / 2, height / 2)
    return texture
end

local function RefreshPixelSize()
    local height = tonumber((GetCVar("gxResolution") or ""):match("[xX](%d+)"))
    pixelToUI = height and height > 0 and 768 / height or 1
end

local function Snap(value, pixel)
    return floor(value / pixel + 0.5) * pixel
end

-- Click area below the bar (`clickExtendDown`, plate units): the real frame is that much taller and the drawn
-- plate sits that much above its bottom, so the bar stays where it was. `wfn.clickExt` is the value the plates
-- were last sized with (it changes only out of combat, when plates can be resized); an ally plate shrunk for
-- combat (`allyClicks`) has no extension. On `wfn`, not a local: the main chunk is at the 200-local limit.
-- Since 2026-12-02 the area scales with the plate (FitClickbox), so a plate sized by this file keeps its own value
-- (`plate.fuiExt`) while its height is the one set here (`plate.fuiSetHeight`). A plate the secure code resized
-- in combat has the plain area. Overlapping areas are not cut, as in RefinedBlizzPlates: cutting compared every
-- pair of plates on every pass (removed the same day for its cost).
function wfn.PlateExt(plate)
    local own = plate.fuiExt
    if own and plate.fuiSetHeight and abs(plate:GetHeight() - plate.fuiSetHeight) <= 0.5 then return own end
    local ext = wfn.clickExt or 0
    return ext > 0 and plate:GetHeight() > ext and ext or 0
end

-- Side boxes (the level box and the like, wfn.DrawBoxes): how far they reach past the bar's left and right ends,
-- in view units; none while the bar is hidden (name only, headline).
function wfn.BoxReach(view)
    if not view or view.fullBar == false then return 0, 0 end
    return view.boxReachLeft or 0, view.boxReachRight or 0
end

-- The plate is centred with its side boxes on the client's spot (2026-12-02): the bar moves by half the difference
-- of the two reaches (view units, negative = left). The click area is centred on the same spot.
function wfn.PlateShift(view)
    local left, right = wfn.BoxReach(view)
    return (left - right) / 2
end

-- The part of the click area above the bar spot that only covers the name (2026-12-02: the whole name must be
-- clickable; a name standing above the bar stuck out of the area). Like PlateExt it is the plate's own value
-- while its height is the one set here, otherwise the plain value the secure resizer uses (`wfn.clickTop`).
-- It is left out wherever the bar spot is measured, so covering the name never moves the bar or the name.
function wfn.PlateTop(plate)
    if plate.fuiTop and plate.fuiSetHeight and abs(plate:GetHeight() - plate.fuiSetHeight) <= 0.5 then
        return plate.fuiTop
    end
    local top = wfn.clickTop or 0
    return top > 0 and plate:GetHeight() > top + wfn.PlateExt(plate) and top or 0
end

local function SnapChrome(view, friendly, isPlayer)
    local scale = view:GetEffectiveScale()
    if scale <= 0 then return end
    local pixel = pixelToUI / scale
    local pw, ph
    if wfn.Theme and wfn.Theme.GetUnitSize then pw, ph = wfn.Theme.GetUnitSize(friendly, isPlayer) end
    local width = Snap(pw or (friendly and cfg.widthFriend or cfg.widthEnemy), pixel)
    local height = Snap(ph or (friendly and cfg.heightFriend or cfg.heightEnemy), pixel)
    if pixel ~= view.pixel or width ~= view.chromeWidth or height ~= view.chromeHeight or view.layoutRevision ~= wfn.revision then
        view.pixel, view.chromeWidth, view.chromeHeight, view.layoutRevision = pixel, width, height, wfn.revision
        view:SetSize(width, height)
        if view.health then
            local p = wfn.Data and wfn.Data.GetProfile and wfn.Data.GetProfile(wfn.db)
            local pad = (p and p.style and p.style.borderStyle == "classic") and INSET or 0
            view.health:ClearAllPoints()
            view.health:SetPoint("TOPLEFT", view, "TOPLEFT", pad, -pad)
            view.health:SetPoint("BOTTOMRIGHT", view, "BOTTOMRIGHT", -pad, pad)
        end
        local haloWidth, haloHeight = wfn.LayoutRim(view.chrome, view, width, height, pixel)
        view.threatGlow:SetSize(haloWidth, haloHeight)
        view.threatGlow:SetBlendMode(cfg.glowBlend == "colour" and "BLEND" or "ADD")
    end

    -- Clickbox mode: the real frame carries offsets and the column, the drawn plate sits on its bottom.
    local clickbox = cfg.clickFollowsPlate and view.plate
    local native = clickbox or view.nativeHealth
    local point = clickbox and "BOTTOM" or "TOP"
    -- Convert offsets from the native scale so the gap stays steady as the overlay shrinks.
    local ratio = native:GetEffectiveScale() / scale
    local dx, dy = 0, 0
    if not clickbox then
        dx, dy = cfg.plateOffsetX * ratio, cfg.plateOffsetY * ratio + (view.stackOffset or 0) + (not cfg.stackForever and (view.drawCastLift or 0) or 0)
    else
        dx, dy = wfn.PlateShift(view), wfn.PlateExt(clickbox) * ratio
    end
    local x, y = native:GetCenter(), clickbox and native:GetBottom() or native:GetTop()
    if x and y then
        local left = x * ratio + dx - width / 2
        local bottom = y * ratio + dy
        dx, dy = dx + Snap(left, pixel) - left, dy + Snap(bottom, pixel) - bottom
    end
    if dx ~= view.snapX or dy ~= view.snapY or native ~= view.snapAnchor then
        view.snapX, view.snapY, view.snapAnchor = dx, dy, native
        view:ClearAllPoints()
        view:SetPoint("BOTTOM", native, point, dx, dy)
    end
end

local function ReadThreat(view, unit, inCombat, now)
    if not inCombat and not wfn.groupCombat then view.threatUntil, view.lastThreat = nil, nil; return end
    local status = unit and UnitThreatSituation("player", unit)
    local native = view.nativeThreat
    if status == nil and native:IsShown() then
        local r, g, b = native:GetVertexColor()
        -- WotLK paints the first region yellow, orange or red as threat rises.
        if r > 0.5 and b < 0.5 then status = g >= 0.9 and 1 or (g >= 0.35 and 2 or 3) end
    end
    if status ~= nil then
        view.lastThreat = status
        view.threatUntil = now + THREAT.grace
        return status
    end
    -- The native indicator can disappear for one scan while the client updates it.
    if view.lastThreat ~= nil and view.threatUntil and now < view.threatUntil then
        return view.lastThreat
    end
end

local function UpdateBorderGlow(view, status)
    status = status or 0
    if wfn.Theme and wfn.Data and wfn.Data.GetProfile then
        local p = wfn.Data.GetProfile(wfn.db)
        if p and p.style and p.style.borderStyle ~= "classic" then
            view.threatStatus = 0
            view.threatGlow:Hide()
            return
        end
    end
    if view.threatStatus == status then return end
    view.threatStatus = status
    local glow = view.threatGlow
    if status == 1 then
        glow:SetVertexColor(1, 0.8, 0, 0.8)
        glow:Show()
    elseif status == 2 or status == 3 then
        glow:SetVertexColor(1, 0.1, 0.1, 0.85)
        glow:Show()
    else
        glow:Hide()
    end
end

-- Maps the icon sub-rectangle x0..x1 (icon units: centre at 0, edges at +-0.5, y down) onto the texture
-- turned clockwise by angle. The texture spans the icon diagonal, so every icon pixel samples inside it
-- and no clipping frame is needed: each half is an ordinary texture covering exactly that half.
local SPAN = 1 / 1.42
local function MapRotated(texture, angle, x0, x1)
    local c, s = cos(angle) * SPAN, sin(angle) * SPAN
    texture:SetTexCoord(
        0.5 + x0 * c - 0.5 * s, 0.5 - x0 * s - 0.5 * c,
        0.5 + x0 * c + 0.5 * s, 0.5 - x0 * s + 0.5 * c,
        0.5 + x1 * c - 0.5 * s, 0.5 - x1 * s - 0.5 * c,
        0.5 + x1 * c + 0.5 * s, 0.5 - x1 * s + 0.5 * c)
end

local function MakeRadial(slot)
    local radial = CreateFrame("Frame", nil, slot)
    radial:SetFrameLevel(slot:GetFrameLevel() + 1)
    radial:SetAllPoints(slot.icon)
    local function Shade(left)
        local texture = radial:CreateTexture(nil, "ARTWORK")
        texture:SetTexture(radialHalf)
        texture:SetVertexColor(0, 0, 0, 0.62)
        texture:SetPoint("TOPLEFT", radial, left and "TOPLEFT" or "TOP")
        texture:SetPoint("BOTTOMRIGHT", radial, left and "BOTTOM" or "BOTTOMRIGHT")
        return texture
    end
    radial.right, radial.left = Shade(false), Shade(true)
    local ray = radial:CreateTexture(nil, "OVERLAY")
    ray:SetTexture(radialEdge)
    ray:SetBlendMode("ADD")
    ray:SetVertexColor(1, 0.92, 0.62, 1)
    ray:SetAllPoints(radial)
    radial.edge = ray
    slot.radial = radial
    return radial
end

local function HideRadial(slot)
    local radial = slot.radial
    if radial and radial:IsShown() then radial:Hide() end
end

-- The elapsed part darkens clockwise from twelve, led by a bright ray.
local function UpdateRadial(slot, now, enabled)
    if not enabled or slot.expires <= 0 or slot.duration <= 0 then
        HideRadial(slot)
        return
    end
    local radial = slot.radial or MakeRadial(slot)
    local progress = min(1, max(0, 1 - (slot.expires - now) / slot.duration))
    local angle = floor(progress * 720 + 0.5) / 720 * 2 * pi
    if radial.angle ~= angle then
        radial.angle = angle
        if angle > 0 then
            MapRotated(radial.right, min(angle, pi), 0, 0.5)
            radial.right:Show()
        else
            radial.right:Hide()
        end
        if angle > pi then
            MapRotated(radial.left, angle, -0.5, 0)
            radial.left:Show()
        else
            radial.left:Hide()
        end
        MapRotated(radial.edge, angle, -0.5, 0.5)
    end
    if not radial:IsShown() then radial:Show() end
end

local function MakeAuraSlot(view, i)
    local slot = CreateFrame("Frame", nil, view.auraRow)
    slot:Hide()
    slot.icon = slot:CreateTexture(nil, "BACKGROUND")
    slot.icon:SetPoint("TOPLEFT", slot, "TOPLEFT", 1, -1)
    slot.icon:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", -1, 1)
    slot.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    Chrome(slot, 56, 40, 32, 32):SetAllPoints(slot)
    -- Keep both numbers above the cooldown sweep.
    local text = CreateFrame("Frame", nil, slot)
    text:SetAllPoints(slot)
    text:SetFrameLevel(slot:GetFrameLevel() + 5)
    slot.time = MakeText(text, 11)
    slot.time:SetPoint("CENTER", text, "CENTER")
    slot.count = MakeText(text, 8)
    slot.count:SetPoint("BOTTOMRIGHT", text, "BOTTOMRIGHT", -1, 1)
    view[i] = slot
    view.auraSlots = i
end

local function AuraCount()
    local count = tonumber(cfg.auraCount) or 16
    return max(1, min(AURA_MAX, floor(count)))
end

-- Auras sit above the name, from its left edge to the right (back there 2026-11-29 at the user's request after
-- a day left of the bar). Icons wrap into rows as wide as the bar (`view.auraPerRow`); the block grows upward:
-- the first icons (debuffs) climb to the top rows and the later ones take the bottom row just above the name.
-- `view.auraAbove` is how far the block reaches above the name, for the plate list (StackPlates makes room).
-- On `wfn`, not a local: the main chunk is at the 200-local limit of Lua 5.1.
function wfn.PlaceAuras(view, used)
    if used == view.auraPlaced then return end
    view.auraPlaced = used
    local perRow = view.auraPerRow
    local stepX, stepY = view.auraStepX or view.auraStep, view.auraStepY or view.auraStep
    local rows = max(1, ceil(used / perRow))
    view.auraRow:SetSize(perRow * stepX - view.auraGap, rows * stepY - view.auraGap)
    view.auraAbove = used > 0 and view.auraY + rows * stepY - view.auraGap or 0
    for i = 1, used do
        local slot = view[i]
        slot:ClearAllPoints()
        slot:SetPoint("BOTTOMLEFT", view.auraRow, "BOTTOMLEFT", (i - 1) % perRow * stepX, (rows - ceil(i / perRow)) * stepY)
    end
end

local function LayoutAuras(view)
    local aw = cfg.auraWidth or cfg.auraSize or 21
    local ah = cfg.auraHeight or cfg.auraSize or 19
    local gap, x, y, count = cfg.auraGap, cfg.auraOffsetX, cfg.auraOffsetY, AuraCount()
    local width = view.chromeWidth or WIDTH
    local onBar = not view.name:IsShown() or (wfn.Theme and wfn.Theme.IsNameInside
        and wfn.Theme.IsNameInside(view.infoFriendly, view.kind == "player")) or false
    if onBar == view.aurasOnBar and aw == view.auraW and ah == view.auraH and gap == view.auraGap and x == view.auraX and y == view.auraY
        and count == view.auraCount and width == view.auraWidth and view.auraRevision == wfn.revision then return end
    if count ~= view.auraCount or view.auraRevision ~= wfn.revision then view.auraEventRevision = nil end
    view.aurasOnBar = onBar
    view.auraW, view.auraH, view.auraSize, view.auraGap, view.auraX, view.auraY, view.auraRevision = aw, ah, max(aw, ah), gap, x, y, wfn.revision
    view.auraCount, view.auraWidth, view.auraStepX, view.auraStepY = count, width, aw + gap, ah + gap
    view.auraPerRow = max(1, min(count, floor((width + gap) / (aw + gap))))
    for i = (view.auraSlots or 0) + 1, count do MakeAuraSlot(view, i) end
    local minS = min(aw, ah)
    local timerFont = wfn.Font(cfg.auraTimerFont)
    local outline = cfg.auraTimerOutline
    local flags = outline == "thick" and "THICKOUTLINE" or outline == "none" and "" or "OUTLINE"
    local timerSize = cfg.auraTimerSize > 0 and cfg.auraTimerSize or max(7, floor(minS * 11 / 16 + 0.5))
    local tint = cfg.auraTimerColour
    view.auraRow:ClearAllPoints()
    if onBar then
        view.auraRow:SetPoint("BOTTOMLEFT", view.health, "TOPLEFT", x, y)
    else
        view.auraRow:SetPoint("BOTTOMLEFT", view.name, "TOPLEFT", x, y)
    end
    local shown = 0
    for i = 1, view.auraSlots do
        local slot = view[i]
        slot:SetSize(aw, ah)
        if slot.icon and slot.icon.SetTexCoord then
            local crop = 0.42 * min(aw, ah) / max(aw, ah)
            local dx, dy = aw >= ah and 0.42 or crop, ah >= aw and 0.42 or crop
            slot.icon:SetTexCoord(0.5 - dx, 0.5 + dx, 0.5 - dy, 0.5 + dy)
        end
        slot.time:SetFont(timerFont, timerSize, flags)
        slot.time:SetTextColor(tint[1], tint[2], tint[3])
        slot.count:SetFont(timerFont, max(6, floor(minS / 2 + 0.5)), flags)
        slot.seconds = nil
        if i > count then slot:Hide() elseif slot:IsShown() then shown = i end
    end
    view.auraPlaced = nil
    wfn.PlaceAuras(view, shown)
end

local function ClearAuraSweep(slot)
    if slot.sweepStart == nil then return end
    slot.sweepStart, slot.sweepDuration = nil, nil
    slot.cooldown:SetCooldown(0, 0)
    slot.cooldown:Hide()
end

local function UpdateAuraSweep(slot, enabled)
    if not enabled or slot.expires <= 0 or slot.duration <= 0 then
        ClearAuraSweep(slot)
        return
    end
    local start = slot.expires - slot.duration
    if slot.sweepStart == start and slot.sweepDuration == slot.duration then return end
    local cooldown = slot.cooldown
    if not cooldown then
        cooldown = CreateFrame("Cooldown", nil, slot, "CooldownFrameTemplate")
        cooldown:SetAllPoints(slot.icon)
        cooldown:SetFrameLevel(slot:GetFrameLevel() + 1)
        cooldown:EnableMouse(false)
        cooldown.noCooldownCount = true
        if cooldown.SetDrawEdge then cooldown:SetDrawEdge(false) end
        if cooldown.SetHideCountdownNumbers then cooldown:SetHideCountdownNumbers(true) end
        slot.cooldown = cooldown
    end
    slot.sweepStart, slot.sweepDuration = start, slot.duration
    cooldown:SetCooldown(start, slot.duration)
    cooldown:Show()
end

local function UpdateAuraPulse(slot, remaining, enabled)
    if enabled and slot.expires > 0 and remaining <= 3 then
        slot.pulsing = true
        slot.time:SetAlpha(0.5 + 0.5 * abs((remaining * 2) % 2 - 1))
    elseif slot.pulsing then
        slot.pulsing = nil
        slot.time:SetAlpha(1)
    end
end

local playerClass
-- Debuffs: mine (player, pet or vehicle) and other casters, optionally only those of my class. A caster
-- without a unit token falls back to the spellbook: a debuff I can cast myself counts as my class.
local function AuraAllowed(debuff, name, caster)
    if not debuff then return cfg.auraBuffs end
    if not cfg.auraDebuffs then return false end
    if caster == "player" or caster == "pet" or caster == "vehicle" then return cfg.auraMine end
    if not cfg.auraOthers then return false end
    if not cfg.auraOthersClass then return true end
    if caster and UnitIsPlayer(caster) then
        if not playerClass then playerClass = select(2, UnitClass("player")) end
        return select(2, UnitClass(caster)) == playerClass
    end
    return GetSpellInfo(name) ~= nil
end
wfn.AuraAllowed = AuraAllowed

local function UpdateAuras(view, unit, now)
    local readAura, index, used, limit = UnitDebuff, 1, 0, min(AuraCount(), view.auraSlots or 0)
    if unit and not (cfg.auraDebuffs and (cfg.auraMine or cfg.auraOthers)) then readAura = UnitBuff end
    if not cfg.auraBuffs and readAura == UnitBuff then unit = nil end
    while unit and used < limit do
        local name, _, icon, count, _, duration, expires, caster, _, _, spellId = readAura(unit, index)
        if not name then
            if readAura == UnitBuff or not cfg.auraBuffs then break end
            readAura, index = UnitBuff, 1
        else
            index = index + 1
            local allowed = wfn.Theme and wfn.Theme.FilterAura(readAura == UnitDebuff, name, spellId, caster)
            if allowed == nil then allowed = AuraAllowed(readAura == UnitDebuff, name, caster) end
            if icon and (not expires or expires == 0 or expires > now) and allowed then
                used = used + 1
                local slot = view[used]
                slot.icon:SetTexture(icon)
                slot.count:SetText(count and count > 1 and count or "")
                slot.expires, slot.duration = expires or 0, duration or 0
                slot:Show()
            end
        end
    end
    for i = used + 1, view.auraSlots or 0 do
        local slot = view[i]
        ClearAuraSweep(slot)
        HideRadial(slot)
        UpdateAuraPulse(slot, 0, false)
        slot:Hide()
    end
    if view.auraPerRow then wfn.PlaceAuras(view, used) end
end

local function UpdateTimers(view, now)
    local mode = cfg.auraTimerAnimation
    local sweep, pulse = mode == "sweep" or mode == "both", mode == "pulse" or mode == "both" or mode == "foreverPulse"
    local radial = mode == "forever" or mode == "foreverPulse"
    for i = 1, view.auraSlots or 0 do
        local slot = view[i]
        if slot:IsShown() then
            local remaining = slot.expires > 0 and slot.expires - now or 0
            local seconds = ceil(remaining)
            if slot.expires > 0 and seconds <= 0 then
                return true
            end
            UpdateAuraSweep(slot, sweep)
            UpdateRadial(slot, now, radial)
            UpdateAuraPulse(slot, remaining, pulse)
            if not cfg.auraTimerText then
                if slot.seconds ~= false then
                    slot.seconds = false
                    slot.time:SetText("")
                end
            elseif slot.seconds ~= seconds then
                slot.seconds = seconds
                if slot.expires == 0 then
                    slot.time:SetText("")
                elseif seconds >= 60 then
                    slot.time:SetText(ceil(seconds / 60) .. "m")
                else
                    slot.time:SetText(seconds)
                end
            end
            if wfn.Theme then wfn.Theme.StyleAuraTimer(slot, remaining, slot.duration) end
        end
    end
end

-- Live and pinned targets share the same slots, filters, event counter and timer animations.
function wfn.SyncAuras(view, unit, guid, now)
    LayoutAuras(view)
    local revision = unit and auraRevision[unit]
    -- Mouseover is transient and does not reliably receive UNIT_AURA on legacy clients.
    local refreshHover = unit == "mouseover" and now >= (view.nextAuraRefresh or 0)
    if view.guid ~= guid or view.auraUnit ~= unit or view.auraEventRevision ~= revision or refreshHover then
        view.guid, view.auraUnit, view.auraEventRevision = guid, unit, revision
        view.nextAuraRefresh = now + 0.2
        UpdateAuras(view, unit, now)
    end
    if unit and UpdateTimers(view, now) then
        UpdateAuras(view, unit, now)
        UpdateTimers(view, now)
    end
end

local function CollectNativeLabels(...)
    local labels = {}
    for i = 1, select("#", ...) do
        local region = select(i, ...)
        if region:GetObjectType() == "FontString" then labels[#labels + 1] = region end
    end
    return labels
end

local function SuppressRegion(region, keepShown)
    if region:GetAlpha() ~= 0 then region:SetAlpha(0) end
    if not keepShown and region:IsShown() then region:Hide() end
end

local function SuppressNative(view)
    local labels = view.nativeLabels
    for i = 1, #labels do
        SuppressRegion(labels[i])
    end

    local border = view.nativeBorder
    if border:GetTexture() then border:SetTexture(nil) end
    SuppressRegion(border)

    -- These regions still report native health, threat, hover and classification.
    SuppressRegion(view.nativeHealth, true)
    local threat = view.nativeThreat
    -- The client can restore opacity between scans. Keep its visibility and colour as signals only.
    if threat:GetTexture() then threat:SetTexture(nil) end
    SuppressRegion(threat, true)
    SuppressRegion(view.nativeHover, true)
    SuppressRegion(view.nativeBoss, true)
    SuppressRegion(view.nativeElite, true)
    if view.nativeRaid then SuppressRegion(view.nativeRaid, true) end
end

local function MuteNativeDetails(view, muted)
    if not muted and not view.nativeDetailsMuted then return end
    view.nativeDetailsMuted = muted
    local saved = view.nativeDetailAlpha
    for i, region in pairs(view.nativeDetails) do
        local alpha = region:GetAlpha()
        if muted then
            if saved[i] == nil or alpha ~= 0 then saved[i] = alpha end
            if alpha ~= 0 then region:SetAlpha(0) end
        elseif saved[i] ~= nil then
            if alpha == 0 then region:SetAlpha(saved[i]) end
            saved[i] = nil
        end
    end
end

local function ShowPlate(plate)
    local view = known[plate]
    SuppressNative(view)
    visible[plate] = view
end

---------------------------------------------------------------------------------------------------
-- Click area: the native plate takes clicks and drives mouseover, but the client keeps it at the
-- unit. Its hit rectangle is stretched over the drawn plate (bar and name), so offsets, scaling and
-- vertical stacking keep targeting and mouseover where the plate is seen.
---------------------------------------------------------------------------------------------------
---------------------------------------------------------------------------------------------------
-- Clickbox, after RefinedBlizzPlates: the native plate frame is the click and mouseover area.
--  * Size: the frame is resized to the drawn plate (bar and name). Out of combat directly; in combat
--    plates are protected, so a secure handler resizes new plates (shown through the UI panel manager,
--    which may run secure code in combat).
--  * Position: the client places the frame every frame; offsets and the vertical column push the real
--    frame with clamp-to-screen insets, so the click area moves with what is drawn.
--  * The drawn plate is anchored to the bottom of the frame, so resizing never shifts it.
---------------------------------------------------------------------------------------------------
local BIG = 10000
local clickPending, clickRevision, resizer

local function PointOf(point, left, right, top, bottom)
    local x = point:find("LEFT") and left or point:find("RIGHT") and right or (left + right) / 2
    local y = point:find("TOP") and top or point:find("BOTTOM") and bottom or (top + bottom) / 2
    return x, y
end

-- Clickbox size. The drawn plate sits on the bottom of the frame, so the box starts at the bottom of the
-- bar and grows up and to both sides from its centre. It used to cover the bar plus the name above it
-- (36 px tall by default), which overlapped the plate above in a crowd.
-- It is `clickWidth` x `clickHeight` (the "click area = health bar" mode was removed on 2026-12-02), never
-- narrower than the bar with its side boxes. It adds the area below the bar (`wfn.clickExt`, see PlateExt): the gap down to the model, the plate's own
-- cast bar and subtitle. It does not scale with the plate.
-- Since 2026-12-02 everything, the area below the bar and the fixed size included, follows the plate's scale:
-- a far plate has a smaller area. The third value is that area below the bar.
-- The fourth value is the part above the bar spot that covers the name (wfn.NameReach, wfn.PlateTop); the width
-- also grows to a name wider than the area, evenly on both sides, so the bar does not move.
local function ClickSize(view)
    local ext = wfn.clickExt or 0
    local scale = view and view.drawScale or 1
    local width, height = cfg.clickWidth, cfg.clickHeight
    local nameWidth, nameTop = wfn.NameReach(view)
    local top = max(0, nameTop - height)
    -- The bar with its side boxes, centred on the client's spot (wfn.PlateShift), so their whole width.
    local boxLeft, boxRight = wfn.BoxReach(view)
    if view then width = max(width, (view.chromeWidth or WIDTH) + boxLeft + boxRight) end
    return max(width, nameWidth) * scale, (height + ext + top) * scale, ext * scale, top * scale
end

-- How wide the click area must be to cover the name text (centred on the plate) and how high the name box
-- reaches above the bottom of the drawn plate, in view units, after the anchors StyleName gives the name:
-- "above" stands on the bar's top edge, "bar" (name only) is centred on the bar spot, "under" hangs under the
-- cast and is left out. Without a view (the secure resizer in combat) the name is taken as standing above.
function wfn.NameReach(view)
    if not view then
        return 0, max(cfg.heightEnemy, cfg.heightFriend) + max(cfg.nameSizeEnemy, cfg.nameSizeFriend) + 2 + cfg.nameLift
    end
    local place, name = view.namePlaced, view.name
    if not place or place == "under" or not name:IsShown() then return 0, 0 end
    local height, size = view.chromeHeight or HEIGHT, view.nameSize or 12
    if place == "bar" then
        local text = min(name:GetStringWidth() or 0, view.nameWidth)
        return text + 4, (height + size + 4) / 2
    end
    local top = height + size + 2 + cfg.nameLift
    local width, spill, align = view.chromeWidth or WIDTH, view.nameSpill or 0, cfg.nameAlign
    local leftOut = align == "left" and 0 or align == "right" and spill or floor(spill / 2)
    local boxLeft = NAME_INSET + cfg.nameX - leftOut
    local boxRight = width - NAME_INSET + cfg.nameX + spill - leftOut
    local text = min(name:GetStringWidth() or 0, boxRight - boxLeft)
    local textLeft = align == "left" and boxLeft or align == "right" and boxRight - text
        or (boxLeft + boxRight - text) / 2
    -- Measured from the centre of the click area: the client's spot, which the bar sits off by wfn.PlateShift.
    local centre = width / 2 - wfn.PlateShift(view)
    local half = max(abs(textLeft - centre), abs(textLeft + text - centre)) + 2
    return 2 * half, top
end

-- Out of combat the box follows the drawn bar as it scales; in combat the plates are protected and keep
-- their last size.
local function FitClickbox(view, plate)
    if not cfg.clickFollowsPlate or view.clickOff or InCombatLockdown() then return end
    view.clickHidden = nil
    local width, height, ext, top = ClickSize(view)
    local resized = abs(plate:GetWidth() - width) > 0.5 or abs(plate:GetHeight() - height) > 0.5
    if resized then plate:SetSize(width, height) end
    -- Within the 0.5 px tolerance the frame keeps its height: the area is what it really is.
    local before = plate.fuiExt
    plate.fuiExt, plate.fuiTop, plate.fuiSetHeight = max(0, ext + plate:GetHeight() - height), top, plate:GetHeight()
    return resized or before ~= plate.fuiExt
end

-- Optional outline of the click area (`clickShowZone`), for tuning its size. It is a plain child of the
-- native plate (not protected, no mouse), so showing it is fine in combat.
local function ShowClickZone(view, plate)
    local zone = view.clickZone
    if not cfg.clickShowZone or not cfg.clickFollowsPlate then
        if zone then zone:Hide() end
        return
    end
    if not zone then
        zone = CreateFrame("Frame", nil, plate)
        zone:SetAllPoints(plate)
        zone:SetFrameStrata("MEDIUM")
        zone:SetBackdrop({ bgFile = [[Interface\Buttons\WHITE8X8]], edgeFile = [[Interface\Buttons\WHITE8X8]], edgeSize = 1 })
        zone:SetBackdropColor(0.2, 0.8, 1, 0.18)
        zone:SetBackdropBorderColor(0.2, 0.8, 1, 0.9)
        view.clickZone = zone
    end
    zone:Show()
end

local function CreateResizer()
    if resizer or not SecureHandlerWrapScript or type(UIPanelWindows) ~= "table" then return end
    local name = "ForeverUINameplateClickbox"
    resizer = CreateFrame("Frame", name, UIParent, "SecureHandlerShowHideTemplate")
    resizer:SetFrameRef("WorldFrame", world)
    SecureHandlerWrapScript(resizer, "OnShow", resizer, [[
        local width, height = self:GetAttribute("plateWidth"), self:GetAttribute("plateHeight")
        if not width or not height then return end
        for _, plate in pairs(newtable(self:GetFrameRef("WorldFrame"):GetChildren())) do
            -- A plate shrunk out of combat (an ally for the fight, a plate hidden by a filter) stays shrunk: its
            -- secure OnShow gives it the size back when the client reuses the frame for another unit.
            if plate:IsShown() and plate:IsProtected() and plate:GetWidth() > 1 then
                plate:SetWidth(width)
                plate:SetHeight(height)
            end
        end
    ]])
    UIPanelWindows[name] = { area = "left", pushable = 8, whileDead = 1 }
    resizer:SetAttribute("UIPanelLayout-defined", true)
    for key, value in pairs(UIPanelWindows[name]) do resizer:SetAttribute("UIPanelLayout-" .. key, value) end
    resizer:SetAttribute("UIPanelLayout-enabled", true)
end

-- Resizes protected plates in combat through the secure handler: on a new plate frame (AddPlate) and on a
-- settings change. Until 2026-12-02 it also gave the full size back to allies shrunk for the fight (allyClicks),
-- so after the first new frame in combat allies were clickable again; plates narrower than 1 px are skipped now.
local function ResizeInCombat()
    if not resizer or not ToggleFrame or not resizer:GetAttribute("plateWidth") then return end
    ToggleFrame(resizer)
    ToggleFrame(resizer)
end

local function SizePlate(view, plate)
    view.plateWidth0 = view.plateWidth0 or plate:GetWidth()
    view.plateHeight0 = view.plateHeight0 or plate:GetHeight()
    local width, height = view.plateWidth0, view.plateHeight0
    local ext, top = 0, 0
    if cfg.clickFollowsPlate then width, height, ext, top = ClickSize(view) end
    plate:SetSize(width, height)
    plate.fuiExt, plate.fuiTop, plate.fuiSetHeight = ext, top, plate:GetHeight()
    if not cfg.clickFollowsPlate then
        plate:SetClampRectInsets(0, 0, 0, 0)
        if view.plateClamped0 ~= nil then plate:SetClampedToScreen(view.plateClamped0) end
        view.clampSet = nil
    end
end

-- Applies the clickbox size to every plate; deferred to the end of combat when plates are protected.
local function ApplyClickSize()
    clickRevision = wfn.revision
    for plate, view in pairs(known) do ShowClickZone(view, plate) end
    if InCombatLockdown() then
        clickPending = true
        if cfg.clickFollowsPlate then ResizeInCombat() end
        return
    end
    clickPending = nil
    wfn.clickExt = cfg.clickExtendDown
    if resizer then
        if cfg.clickFollowsPlate then
            local width, height, _, top = ClickSize()
            wfn.clickTop = top
            resizer:SetAttribute("plateWidth", width)
            resizer:SetAttribute("plateHeight", height)
        else
            resizer:SetAttribute("plateWidth", nil)
            resizer:SetAttribute("plateHeight", nil)
        end
    end
    for plate, view in pairs(known) do SizePlate(view, plate) end
end

-- Where the client put the frame this frame, before clamping (plate units).
local function NativeRect(plate, width, height)
    if not plate.GetPoint then return end
    local point, relative, relativePoint, x, y = plate:GetPoint(1)
    if type(point) ~= "string" or not relative or type(x) ~= "number" then return end
    local plateScale = plate:GetEffectiveScale()
    local left, right, top, bottom = relative:GetLeft(), relative:GetRight(), relative:GetTop(), relative:GetBottom()
    if not left or plateScale <= 0 then return end
    local ratio = relative:GetEffectiveScale() / plateScale
    local ax, ay = PointOf(relativePoint or point, left * ratio, right * ratio, top * ratio, bottom * ratio)
    ax, ay = ax + x, ay + y
    left = point:find("LEFT") and ax or point:find("RIGHT") and ax - width or ax - width / 2
    bottom = point:find("BOTTOM") and ay or point:find("TOP") and ay - height or ay - height / 2
    return left, bottom
end

-- Pushes the real frame by the X/Y offset and the column lift with clamp insets (every frame).
local function PlacePlate(view, plate)
    if not plate.SetClampRectInsets then return end
    if not view.infoActive then
        if view.clampSet then
            view.clampSet = nil
            plate:SetClampRectInsets(0, 0, 0, 0)
        end
        return
    end
    local width, height = plate:GetWidth(), plate:GetHeight()
    local left, bottom = NativeRect(plate, width, height)
    if not left then return end
    -- With the area below the bar the frame is taller: its bottom goes that far under the spot where the
    -- client would put a bar-only frame, whatever point the client anchors it by.
    local ext = wfn.PlateExt(plate)
    local _, barBottom = NativeRect(plate, width, height - ext - wfn.PlateTop(plate))
    local plateScale = plate:GetEffectiveScale()
    local screenScale = world:GetEffectiveScale() / plateScale
    local screenRight, screenTop = (world:GetRight() or 0) * screenScale, (world:GetTop() or 0) * screenScale
    local dx = cfg.plateOffsetX
    local dy = cfg.plateOffsetY + (view.stackRaise or 0) / plateScale + (barBottom - ext - bottom)
    local insetLeft, insetRight, insetTop, insetBottom = BIG, -BIG, -BIG, BIG
    if dx > 0 then insetLeft = -(left + dx) elseif dx < 0 then insetRight = screenRight - (left + width + dx) end
    if dy > 0 then insetBottom = -(bottom + dy) elseif dy < 0 then insetTop = screenTop - (bottom + height + dy) end
    -- Top edge (2026-12-01): a tall mob's plate must not leave the screen upwards; the client hides it as soon as
    -- the bar reaches the edge (/wfn edge). The clamp rect reaches above the frame by what is drawn over it (the
    -- name and the aura rows, measured on the plate as it is now), so all of it stays 2 px under the edge.
    local frameTop, viewScale = plate:GetTop(), view:GetEffectiveScale()
    local drawnTop = (view.name:IsShown() and view.name:GetTop() or view:GetTop())
    if frameTop and drawnTop and viewScale > 0 then
        local above = (drawnTop + (view.auraAbove or 0)) * viewScale / plateScale - frameTop
        insetTop = max(insetTop, max(0, above) + 2)
    end
    if view.plateClamped0 == nil then view.plateClamped0 = plate:IsClampedToScreen() and true or false end
    if not view.clampSet then
        view.clampSet = true
        plate:SetClampedToScreen(true)
    end
    plate:SetClampRectInsets(insetLeft, insetRight, insetTop, insetBottom)
end

local function HidePlate(plate)
    local view = visible[plate]
    if view then
        view:Hide()
        MuteNativeDetails(view, false)
        view.infoActive, view.boxAt = nil, nil
        view.threatGlow:Hide()
        view.threatStatus, view.threatUntil, view.lastThreat = 0, nil, nil
        view.guid, view.auraUnit, view.auraEventRevision = nil, nil, nil
        view.identityName, view.identityGUID, view.kind, view.classification = nil, nil, nil, nil
        view.drawScale, view.drawAlpha, view.clickHidden = nil, nil, nil
        view.stackOffset, view.stackY, view.stackRaise = nil, nil, nil
        view.value = nil
        view._tNameRev = nil
        if wfn.Theme and wfn.Theme.ClearView then wfn.Theme.ClearView(view) end
        ResetHealth(view)
        UpdateAuras(view)
        visible[plate] = nil
    end
end

---------------------------------------------------------------------------------------------------
-- Ally plates are hidden for the fight (`hideFriendsInCombat`, 2026-12-03, the user's choice): shrinking their click
-- areas could not hold, since the secure OnShow gives a plate shown again in combat its size back. The client's own
-- switch, CVar `nameplateShowFriends`, is turned off out of the lockdown only: on PLAYER_REGEN_DISABLED (just before
-- it) and every scan while my group fights and I do not (wfn.UpdateGroupCombat); it is turned back after the fight.
-- `cfg.friendsHiddenWas` keeps the player's value while ForeverUI holds it off, saved, so a /reload in combat
-- restores it at the next chance. If the player has friendly plates off already, nothing changes; if they turn
-- them on during the fight (Shift+V), ForeverUI does not turn them off again until the next fight.
-- Fallback: on a client without that CVar the old shrinking of ally click areas (allyClicks below) runs instead.
---------------------------------------------------------------------------------------------------
wfn.friends = {}

function wfn.friends.Fallback()
    return cfg.friendlyShrinkClickboxInCombat or (cfg.hideFriendsInCombat and GetCVar("nameplateShowFriends") == nil)
end

function wfn.friends.Hide()
    if cfg.friendsHiddenWas or InCombatLockdown() then return end
    local value = GetCVar("nameplateShowFriends")
    if value == nil or tostring(value) == "0" then return end
    cfg.friendsHiddenWas = tostring(value)
    SetCVar("nameplateShowFriends", "0")
end

function wfn.friends.Show()
    if not cfg.friendsHiddenWas or InCombatLockdown() then return end
    if GetCVar("nameplateShowFriends") ~= nil then SetCVar("nameplateShowFriends", cfg.friendsHiddenWas) end
    cfg.friendsHiddenWas = nil
end

-- Out of the lockdown: hidden while I or my group fight, shown otherwise.
function wfn.friends.Update(inCombat)
    if InCombatLockdown() then return end
    if cfg.hideFriendsInCombat and (inCombat or wfn.groupCombat) then wfn.friends.Hide() else wfn.friends.Show() end
end

---------------------------------------------------------------------------------------------------
-- Fallback for a client without `nameplateShowFriends` (wfn.friends.Fallback): allies are not clickable in combat. Plates are protected in combat and
-- secure code cannot tell an ally from an enemy, so:
--  * PLAYER_REGEN_DISABLED fires just before the lockdown: the clickbox of every shown ally plate
--    (green or blue native bar) shrinks to CLICK_OFF there (`view.clickOff`).
--  * The client reuses plate frames. A shrunk frame shown again in combat may belong to an enemy, so
--    a secure OnShow wrap (header `resizer`) gives every plate the plain clickbox when it shows.
--    Ally plates that first show during combat therefore stay clickable.
--  * After combat every shrunk plate gets its size back (`RestoreFriendlyClicks`).
-- A plate is shrunk only when the wrap is in place, so an enemy can never inherit a dead clickbox.
-- One table instead of locals: the main chunk is close to the 200-local limit of Lua 5.1.
---------------------------------------------------------------------------------------------------
local allyClicks = {
    OFF = 0.1,
    RESTORE_ON_SHOW = [[
        if not owner then return end
        local width, height = owner:GetAttribute("plateWidth"), owner:GetAttribute("plateHeight")
        if width and height then
            self:SetWidth(width)
            self:SetHeight(height)
        end
    ]],
}

function allyClicks.Friendly(view)
    local r, g, b = view.nativeHealth:GetStatusBarColor()
    return r and r < 0.01 and ((g > 0.99 and b < 0.01) or (g < 0.01 and b > 0.99)) or false
end

-- Installs the secure OnShow restore on a plate (out of combat only).
function allyClicks.Wrap(view, plate)
    if view.showWrapped ~= nil or not resizer or InCombatLockdown() then return end
    if not plate.IsProtected or not plate:IsProtected() then return end
    view.showWrapped = pcall(SecureHandlerWrapScript, plate, "OnShow", resizer, allyClicks.RESTORE_ON_SHOW) and true or false
    if view.showWrapped and view.hooked then
        -- The wrap sets a new script, which may drop the HookScript hooks; both hooks are safe to run twice.
        plate:HookScript("OnShow", ShowPlate)
        plate:HookScript("OnHide", HidePlate)
    end
end

-- On PLAYER_REGEN_DISABLED and, while my group fights and I am not locked down (wfn.UpdateGroupCombat), every scan:
-- allies shown later in the group's fight are shrunk too, and a dropped frame the client reused for an enemy (its
-- secure OnShow gave the size back) is fitted again.
function allyClicks.Drop()
    if not cfg.clickFollowsPlate or not wfn.friends.Fallback() or InCombatLockdown() then return end
    for plate, view in pairs(visible) do
        if allyClicks.Friendly(view) then
            -- Also when something gave a dropped plate its size back (ApplyClickSize after a settings change).
            if not view.clickOff or plate:GetWidth() > allyClicks.OFF + 0.01 then
                allyClicks.Wrap(view, plate)
                if view.showWrapped then
                    plate:SetSize(allyClicks.OFF, allyClicks.OFF)
                    view.clickOff = true
                end
            end
        elseif view.clickOff then
            view.clickOff = nil
        end
    end
end

-- Plates hidden by a filter (2026-12-02, after RefinedBlizzPlates): out of combat their frame shrinks to OFF, so
-- an invisible plate cannot take a click; FitClickbox gives the size back once the plate is drawn again.
-- `view.clickHidden`: "fixed" for filters that stay for the unit (totems, pets, friendly NPCs in dungeons),
-- "temp" for those that can end in combat (full health).
function allyClicks.Hide(view, plate, fixed)
    if not cfg.clickFollowsPlate or view.clickOff or InCombatLockdown() then return end
    view.clickHidden = fixed and "fixed" or "temp"
    if plate:GetWidth() > allyClicks.OFF + 0.01 or plate:GetHeight() > allyClicks.OFF + 0.01 then
        plate:SetSize(allyClicks.OFF, allyClicks.OFF)
    end
end

-- Combat entry, before the lockdown: in combat the size cannot change, so a plate that may show again during the
-- fight gets its area back now. Only a "fixed" plate with the secure OnShow restore stays small: when the client
-- reuses its frame for another unit, the wrap gives the frame its size.
function allyClicks.Unhide()
    if not cfg.clickFollowsPlate or InCombatLockdown() then return end
    for plate, view in pairs(known) do
        if view.clickHidden then
            if view.clickHidden == "fixed" then allyClicks.Wrap(view, plate) end
            if view.clickHidden ~= "fixed" or not view.showWrapped then
                view.clickHidden = nil
                SizePlate(view, plate)
            end
        end
    end
end

function allyClicks.Restore()
    for plate, view in pairs(known) do
        if view.clickOff then
            view.clickOff = nil
            SizePlate(view, plate)
        end
    end
end

local function AddPlate(plate)
    local nativeHealth, nativeCast = plate:GetChildren()
    if not nativeHealth or nativeHealth:GetObjectType() ~= "StatusBar"
        or not nativeCast or nativeCast:GetObjectType() ~= "StatusBar" then return end

    -- The WotLK border identifies the native frame among other WorldFrame children.
    local threat, border, castBorder, castShield, castIcon, hover, name, level, boss, raid, elite = plate:GetRegions()
    if not border or border:GetObjectType() ~= "Texture" or border:GetTexture() ~= plateBorder
        or not name or name:GetObjectType() ~= "FontString"
        or not level or level:GetObjectType() ~= "FontString"
        or not threat or threat:GetObjectType() ~= "Texture" or not hover or not boss or not elite then return end

    local view = CreateFrame("Frame", nil, plate)
    plateCount = plateCount + 1
    view.stackId = plateCount
    view:Hide()
    -- Native nameplates can report UNKNOWN, which SetFrameStrata rejects.
    view:SetFrameStrata("BACKGROUND")
    view:SetFrameLevel(plate:GetFrameLevel() + 1)
    view:SetSize(WIDTH, HEIGHT)
    view.nameSpill = floor(WIDTH * NAME_SPILL + 0.5)
    view.nameWidth = WIDTH - 2 * (INSET + NAME_INSET) + view.nameSpill
    view:SetPoint("BOTTOM", nativeHealth, "TOP")
    view:EnableMouse(false)
    view.nativeHealth, view.nativeName, view.nativeLevel = nativeHealth, name, level
    view.nativeCast, view.nativeCastIcon, view.nativeCastShield = nativeCast, castIcon, castShield
    view.nativeCastText = CollectNativeLabels(nativeCast:GetRegions())[1]
    view.nativeDetails, view.nativeDetailAlpha = {castBorder, castShield, castIcon, nativeCast}, {}
    view.nativeRaid = raid
    view.nativeHover, view.nativeBoss, view.nativeElite = hover, boss, elite
    view.nativeThreat, view.nativeBorder = threat, border
    view.nativeLabels = CollectNativeLabels(plate:GetRegions())

    local health = CreateFrame("StatusBar", nil, view)
    health:SetFrameLevel(view:GetFrameLevel() + 1)
    health:SetPoint("TOPLEFT", view, "TOPLEFT", INSET, -INSET)
    health:SetPoint("BOTTOMRIGHT", view, "BOTTOMRIGHT", -INSET, INSET)
    health:SetStatusBarTexture(cfg.barTexture)
    view.barTexture = cfg.barTexture
    local background = health:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints(health)
    background:SetTexture(0.08, 0.08, 0.08, 1)
    view.health = health
    view.healthBg = background

    local top = CreateFrame("Frame", nil, view)
    top:SetAllPoints(view)
    top:SetFrameLevel(health:GetFrameLevel() + 1)
    view.chrome = wfn.MakeRim(top, health, "bar")
    -- The opaque chamfered foundation masks the centre of the donor halo. The threat glow sits with the target
    -- halo on the frame under the bar (MakeRim), so the bar background always covers it.
    local glow = wfn.Sprite(view.chrome.under, "PlateGlow", "BACKGROUND", -8)
    glow:SetPoint("CENTER", view.chrome.rim, "CENTER")
    glow:SetBlendMode("ADD")
    glow:Hide()
    view.threatGlow, view.threatStatus = glow, 0

    view.boxRow = CreateFrame("Frame", nil, top)
    view.boxes = {}
    view.cast = wfn.MakeCast(view)
    if wfn.Theme then wfn.Theme.InitView(view) end

    -- On `top`, below the box row: the level box and its number stay above the ring (PlaceDragon).
    local dragon = top:CreateTexture(nil, "OVERLAY")
    dragon:SetTexture(eliteIcon)
    dragon:SetTexCoord(0, 0.578125, 0, 0.84375)
    dragon:Hide()
    view.dragon = dragon

    local raidIcon = top:CreateTexture(nil, "OVERLAY")
    raidIcon:SetSize(wfn.RAID_ICON_SIZE, wfn.RAID_ICON_SIZE)
    raidIcon:SetPoint("RIGHT", view, "LEFT", -13, 0)
    raidIcon:Hide()
    view.raid = raidIcon

    local customName = MakeText(top, 12)
    customName:SetHeight(NAME_HEIGHT)
    customName:SetJustifyH("LEFT")
    customName:SetJustifyV("MIDDLE")
    customName:SetWordWrap(false)
    customName:SetPoint("BOTTOMLEFT", health, "TOPLEFT", NAME_INSET, 4)
    customName:SetPoint("BOTTOMRIGHT", health, "TOPRIGHT", -NAME_INSET, 4)
    view.name = customName

    -- NPC title or player guild under the name, as on the stock plates of later clients.
    local subtitle = MakeText(top, 10)
    subtitle:SetJustifyH("CENTER")
    subtitle:SetWordWrap(false)
    subtitle:Hide()
    view.subtitle = subtitle

    local auraRow = CreateFrame("Frame", nil, top)
    view.auraRow = auraRow

    LayoutAuras(view)

    known[plate] = view
    view.plate = plate
    if cfg.clickFollowsPlate then
        if InCombatLockdown() then ResizeInCombat() else SizePlate(view, plate) end
    end
    if wfn.friends.Fallback() then allyClicks.Wrap(view, plate) end
    ShowClickZone(view, plate)
    plate:HookScript("OnShow", ShowPlate)
    plate:HookScript("OnHide", HidePlate)
    view.hooked = true
    if plate:IsVisible() then ShowPlate(plate) else SuppressNative(view) end
end

local function DiscoverPlates(...)
    for i = 1, select("#", ...) do
        local frame = select(i, ...)
        if not known[frame] then AddPlate(frame) end
    end
end

local function IsPetGUID(guid)
    return guid and guid:find("^0[xX][Ff]140") ~= nil
end

local function NativePlateGUID(plate)
    if type(NozdorActionNative) ~= "function" then return end
    local ok, id = pcall(NozdorActionNative, "plateguid", plate)
    if ok and type(id) == "string" and id ~= "" then return id end
end

---------------------------------------------------------------------------------------------------
-- Player classes. A 3.3.5 plate has no unit token, so a friendly player's class is learnt wherever
-- the client reveals it (group, guild, mouseover in the world, target of target, focus, combat log and
-- chat GUIDs) and remembered by name in the saved variables, so it is known on the next login too.
---------------------------------------------------------------------------------------------------
local classByName = {}
local playerFlag = COMBATLOG_OBJECT_TYPE_PLAYER or 0x400

local function Learn(name, class)
    if type(name) ~= "string" or not class or not RAID_CLASS_COLORS[class] then return end
    name = name:match("^[^%-]+") or name
    classByName[name] = class
end

-- Player guilds by name ("<Guild>"), saved between sessions as cfg.guildCache. Only a found guild is
-- stored: GetGuildInfo returns nothing until the client has the data, so "no guild" is never cached.
local guildByName = {}
wfn.guildByName = guildByName

local function LearnGuild(name, guild)
    if type(name) ~= "string" or type(guild) ~= "string" or guild == "" then return end
    name = name:match("^[^%-]+") or name
    guildByName[name] = "<" .. guild .. ">"
end

local function LearnUnit(unit)
    if UnitExists(unit) and UnitIsPlayer(unit) then
        local name = UnitName(unit)
        Learn(name, select(2, UnitClass(unit)))
        if GetGuildInfo then LearnGuild(name, (GetGuildInfo(unit))) end
    end
end

local function LearnGUID(guid, name)
    if type(name) ~= "string" or type(guid) ~= "string" or guid == "" or classByName[name] or not GetPlayerInfoByGUID then
        return
    end
    local ok, _, class = pcall(GetPlayerInfoByGUID, guid)
    if ok then Learn(name, class) end
end

local function RememberRoster()
    for i = 1, GetNumRaidMembers() do LearnUnit("raid" .. i) end
    for i = 1, GetNumPartyMembers() do LearnUnit("party" .. i) end
    wfn.RefreshGroupRoster()
end

local function RememberGuild()
    if not GetNumGuildMembers or not GetGuildRosterInfo then return end
    local guild = GetGuildInfo and GetGuildInfo("player")
    for i = 1, GetNumGuildMembers(true) do
        local name, _, _, _, _, _, _, _, _, _, class = GetGuildRosterInfo(i)
        Learn(name, class)
        LearnGuild(name, guild)
    end
end

-- Chat events whose twelfth argument is the sender GUID on 3.3.5.
local chatEvents = { "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_EMOTE", "CHAT_MSG_TEXT_EMOTE", "CHAT_MSG_CHANNEL",
    "CHAT_MSG_WHISPER", "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER", "CHAT_MSG_PARTY", "CHAT_MSG_RAID",
    "CHAT_MSG_RAID_LEADER", "CHAT_MSG_BATTLEGROUND", "CHAT_MSG_BATTLEGROUND_LEADER" }
local isChat = {}
for _, event in ipairs(chatEvents) do isChat[event] = true end

---------------------------------------------------------------------------------------------------
-- Combat log memory. Plates have no unit token, so two things are read from the combat log:
--  * who fights us: units that hit or were hit by me, my pet, party or raid (until combat ends);
--  * what is being cast: the native 3.3.5 cast bar has no spell text, only an icon.
---------------------------------------------------------------------------------------------------
local ours = bit.bor(COMBATLOG_OBJECT_AFFILIATION_MINE or 1, COMBATLOG_OBJECT_AFFILIATION_PARTY or 2,
    COMBATLOG_OBJECT_AFFILIATION_RAID or 4)
local friendlyFlag = COMBATLOG_OBJECT_REACTION_FRIENDLY or 0x10
local engagedGUID, engagedName = {}, {}
local castByGUID, castByName, spellByIcon = {}, {}, {}
local CAST_MEMORY = 15
local endings = { UNIT_DIED = true, UNIT_DESTROYED = true, PARTY_KILL = true }

local function Ours(flags) return type(flags) == "number" and bit.band(flags, ours) ~= 0 end
local function Foe(flags) return type(flags) == "number" and bit.band(flags, ours) == 0 and bit.band(flags, friendlyFlag) == 0 end

local function Forget(guid, name)
    if guid then engagedGUID[guid], castByGUID[guid] = nil, nil end
    if name then castByName[name] = nil end
end

local function TrackCast(subevent, guid, name, spellId, spellName)
    if subevent == "SPELL_CAST_START" or subevent == "SPELL_CAST_SUCCESS" then
        if type(spellName) ~= "string" then return end
        local record = guid and castByGUID[guid]
        -- A finished cast clears its record; a success without a start is most likely a channel.
        if subevent == "SPELL_CAST_SUCCESS" and record and record.start and record.spell == spellName then
            Forget(nil, name); castByGUID[guid] = nil
            return
        end
        local icon = spellId and select(3, GetSpellInfo(spellId))
        if type(icon) == "string" then icon = icon:lower(); spellByIcon[icon] = spellName end
        record = { spell = spellName, icon = icon, at = GetTime(), start = subevent == "SPELL_CAST_START" }
        if guid then castByGUID[guid] = record end
        if name then castByName[name] = record end
    elseif subevent == "SPELL_CAST_FAILED" then
        Forget(nil, name); if guid then castByGUID[guid] = nil end
    end
end

local function TrackCombat(subevent, sourceGUID, sourceName, sourceFlags, destGUID, destName, destFlags)
    if endings[subevent] then
        Forget(destGUID, nil)
        if destName then engagedName[destName] = nil end
        return
    end
    local foeGUID, foeName
    if Ours(sourceFlags) and Foe(destFlags) then foeGUID, foeName = destGUID, destName
    elseif Ours(destFlags) and Foe(sourceFlags) then foeGUID, foeName = sourceGUID, sourceName
    elseif wfn.groupCombat and Foe(sourceFlags) and type(destFlags) == "number"
        and bit.band(destFlags, friendlyFlag) ~= 0 and bit.band(destFlags, playerFlag) ~= 0 then
        -- Nearby friendly players can also take aggro without being in our party.
        foeGUID, foeName = sourceGUID, sourceName
    end
    if foeGUID then engagedGUID[foeGUID] = true end
    if foeName then engagedName[foeName] = true end
end

-- The spell a plate without a unit token is casting: by GUID, then by name, then by the native icon.
function wfn.CastLabel(view, icon)
    local now = GetTime()
    icon = type(icon) == "string" and icon:lower() or nil
    local guid, name = view.identityGUID, view.identityName
    local record = guid and castByGUID[guid]
    if not record or now - record.at > CAST_MEMORY or icon and record.icon and record.icon ~= icon then
        record = name and castByName[name]
    end
    if record and now - record.at <= CAST_MEMORY and not (icon and record.icon and record.icon ~= icon) then
        return record.spell
    end
    return icon and spellByIcon[icon]
end

-- Whether a plate belongs to a unit fighting me or my group (including newly aggroed mobs running in).
function wfn.Engaged(view, unit, threat, value, high)
    local guid = view.identityGUID
    local active = threat ~= nil
        or (view.nativeThreat and view.nativeThreat:IsShown())
        or (view.nativeCast and view.nativeCast:IsShown())
        or (unit and UnitAffectingCombat and UnitAffectingCombat(unit))
        or (unit and UnitExists(unit .. "target") and (UnitIsUnit(unit .. "target", "player")
            or UnitIsUnit(unit .. "target", "pet")
            or UnitInParty(unit .. "target") or UnitInRaid(unit .. "target")
            or (UnitIsPlayer(unit .. "target") and UnitIsFriend("player", unit .. "target"))))
    if active then
        if guid then engagedGUID[guid] = true end
        return true
    end
    if guid then return engagedGUID[guid] == true end
    -- A full-health attacker without a plate GUID is identifiable only if its name is unique.
    local name = view.identityName
    return name ~= nil and engagedName[name] and (value < high or wfn.plateCounts[name] == 1) or false
end

-- Whether a native bar colour is a class colour (hostile players with ShowClassColorInNameplate).
local function ClassBar(r, g, b)
    for _, color in pairs(RAID_CLASS_COLORS) do
        if abs(color.r - r) < 0.02 and abs(color.g - g) < 0.02 and abs(color.b - b) < 0.02 then return true end
    end
    return false
end

local function LearnFromEvent(event, ...)
    if event == "COMBAT_LOG_EVENT_UNFILTERED" then
        local _, subevent, sourceGUID, sourceName, sourceFlags, destGUID, destName, destFlags, spellId, spellName = ...
        TrackCombat(subevent, sourceGUID, sourceName, sourceFlags, destGUID, destName, destFlags)
        if subevent == "SPELL_INTERRUPT" then TrackCast("SPELL_CAST_FAILED", destGUID, destName)
        else TrackCast(subevent, sourceGUID, sourceName, spellId, spellName) end
        if type(sourceFlags) == "number" and bit.band(sourceFlags, playerFlag) ~= 0 then LearnGUID(sourceGUID, sourceName) end
        if type(destFlags) == "number" and bit.band(destFlags, playerFlag) ~= 0 then LearnGUID(destGUID, destName) end
    elseif event == "UPDATE_MOUSEOVER_UNIT" then
        LearnUnit("mouseover")
    elseif event == "GUILD_ROSTER_UPDATE" then
        RememberGuild()
    elseif isChat[event] then
        local _, author = ...
        LearnGUID(select(12, ...), author)
    else
        return false
    end
    return true
end

-- Class of a player plate: from the unit token, the native plate GUID, or names seen in the group,
-- as target or as mouseover.
local classTokens = { [1] = "WARRIOR", [2] = "PALADIN", [3] = "HUNTER", [4] = "ROGUE", [5] = "PRIEST",
    [6] = "DEATHKNIGHT", [7] = "SHAMAN", [8] = "MAGE", [9] = "WARLOCK", [11] = "DRUID" }

-- Nozdor client: class of any unit the client sees, straight from the plate (as RefinedBlizzPlates does).
-- Works without targeting, unlike GetPlayerInfoByGUID, which knows only players already cached.
local function NativeClass(plate, guid)
    if NozdorAction and NozdorAction.GetNameplateClass then
        local ok, class = pcall(NozdorAction.GetNameplateClass, plate)
        if ok and type(class) == "string" then return class end
    end
    guid = guid or NativePlateGUID(plate)
    if guid and type(NozdorActionNative) == "function" then
        local ok, id = pcall(NozdorActionNative, "unitinfo", guid)
        if ok and type(id) == "number" then return classTokens[id] end
    end
end

local function PlayerClass(view, unit, plate)
    if view.playerClass then return view.playerClass end
    local class
    if unit and UnitIsPlayer(unit) then class = select(2, UnitClass(unit)) end
    local guid = view.identityGUID
    class = class or NativeClass(plate, guid)
    if not class and guid and GetPlayerInfoByGUID and guid:find("^0[xX]0000") then
        local ok, _, english = pcall(GetPlayerInfoByGUID, guid)
        if ok then class = english end
    end
    if class and view.identityName then classByName[view.identityName] = class end
    class = class or classByName[view.identityName]
    view.playerClass = class
    return class
end

---------------------------------------------------------------------------------------------------
-- Subtitles: an NPC title (merchant goods, trainer profession, flight master...) or a player's guild.
-- With a unit token they come from the tooltip and GetGuildInfo; otherwise a hidden tooltip reads the
-- creature cache through a "unit:<GUID>" link. Results are kept per GUID and per name.
---------------------------------------------------------------------------------------------------
local titleByGUID = {}
local scanner
local levelWord = LEVEL or "Level"
-- The tooltip line with the creature type and level: "Level 80 Beast (Elite)", "Животное 80-го уровня (элита)",
-- "Нежить ??-го уровня (босс)". The ruRU line writes "уровня" in lower case, so LEVEL alone misses it.
local levelPatterns = { "[%d%?]+%-го уровня" }
if type(TOOLTIP_UNIT_LEVEL) == "string" and TOOLTIP_UNIT_LEVEL:find("%s", 1, true) then
    levelPatterns[2] = TOOLTIP_UNIT_LEVEL:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"):gsub("%%%%s", "[%%d%%?]+")
end

local function IsLevelLine(text)
    if text:find(levelWord, 1, true) then return true end
    for i = 1, #levelPatterns do
        if text:find(levelPatterns[i]) then return true end
    end
    return false
end

-- Line 2 is the NPC title unless it is already the level line. The level line ends in a mark in brackets
-- ("(элита)", "(босс)", "(редкий)") for elites, bosses and rares, so it also tells the plate to show the dragon.
local function ScanLines()
    local title, elite = "", nil
    for i = 2, min(scanner:NumLines(), 3) do
        local line = _G["ForeverUINameplateScanTextLeft" .. i]
        local text = line and line:GetText()
        if text and text ~= "" then
            if IsLevelLine(text) then
                elite = text:find("(", 1, true) ~= nil
                break
            end
            if i == 2 then title = text end
        end
    end
    return title, elite
end

local function ScanTooltip(unit, guid)
    if not scanner then
        scanner = CreateFrame("GameTooltip", "ForeverUINameplateScan", nil, "GameTooltipTemplate")
    end
    if not scanner.SetOwner then return end
    scanner:SetOwner(world, "ANCHOR_NONE")
    scanner:ClearLines()
    local ok
    if unit then
        ok = pcall(scanner.SetUnit, scanner, unit)
    else
        ok = pcall(scanner.SetHyperlink, scanner, "unit:" .. guid)
    end
    local first = _G.ForeverUINameplateScanTextLeft1
    -- An empty first line means the client has not cached this creature yet: try again later.
    local title, elite
    if ok and first and (first:GetText() or "") ~= "" then title, elite = ScanLines() end
    scanner:Hide()
    return title, elite
end

-- NPC titles by name, saved between sessions (cfg.npcTitleCache); "" means "no title".
local npcTitleByName = {}
-- Elite, boss or rare by NPC name (cfg.npcEliteCache): plates without a unit token show the dragon from it.
local eliteByName, eliteTried = {}, {}
local eliteClasses = { elite = true, worldboss = true, rare = true, rareelite = true }

-- Tooltip scans are expensive: at most `SCAN_BUDGET` per plate scan, retries back off, and a GUID that
-- never resolves (no creature cache entry, or a client without "unit:" links) is given up on.
local SCAN_BUDGET, SCAN_TRIES = 2, 5
local scanBudget, scanTries, learnRetry = SCAN_BUDGET, {}, {}

-- Pets without a unit token, in sanctuaries only (Dalaran, Shattrath: wfn.sanctuary). There the client
-- draws the plate of another faction's pet but no plate of its owner. A plate counts as a pet when its
-- name was a pet on a mouseover, target or focus this session, or its learnt title is the client's pet or
-- minion title ("<Прислужник Карла>"). Guardian titles are left out: "<Страж Даларана>" is a real NPC title.
-- Sanctuaries only, because an unrenamed hunter pet shares its name with wild beasts that keep their plates.
local minion = { names = {}, titles = {} }
for _, format in ipairs({ UNITNAME_TITLE_PET or false, UNITNAME_TITLE_MINION or false,
    "Питомец %s", "Прислужник %s", "%s's Pet", "%s's Minion" }) do
    -- ruRU wraps the owner in a declension code: "Прислужник |3-1(%s)".
    local text = type(format) == "string" and (format:gsub("|3%-%d+%((.-)%)", "%1"))
    local first, last
    if text then first, last = text:find("%s", 1, true) end
    if first then
        local prefix, suffix = text:sub(1, first - 1), text:sub(last + 1)
        if (prefix .. suffix):find("%S") then
            local escape = "[%^%$%(%)%%%.%[%]%*%+%-%?]"
            minion.titles["^<" .. prefix:gsub(escape, "%%%0") .. ".+" .. suffix:gsub(escape, "%%%0") .. ">$"] = true
        end
    end
end

function minion.Named(name)
    if not name or classByName[name] then return false end
    if minion.names[name] then return true end
    local title = npcTitleByName[name]
    if not title or title == "" then return false end
    for pattern in pairs(minion.titles) do
        if title:find(pattern) then return true end
    end
    return false
end
wfn.IsMinionName = minion.Named

-- Reads the title of an NPC unit (mouseover in the world, target, focus) once per name.
local function LearnTitle(unit, now)
    if not UnitExists(unit) or UnitIsPlayer(unit) then return end
    local name = UnitName(unit)
    if not name then return end
    if UnitPlayerControlled(unit) then minion.names[name] = true end
    local classification = UnitClassification(unit)
    if classification then eliteByName[name] = eliteClasses[classification] or false end
    if not cfg.npcTitles or scanBudget <= 0 or npcTitleByName[name] or now < (learnRetry[name] or 0) then return end
    scanBudget = scanBudget - 1
    local line = ScanTooltip(unit)
    if line then
        npcTitleByName[name], learnRetry[name] = line ~= "" and ("<" .. line .. ">") or "", nil
    else
        learnRetry[name] = now + 1
    end
end

local function Subtitle(view, unit, kind, now)
    local player = kind == "player"
    if player and not cfg.playerGuilds or not player and (not cfg.npcTitles or kind ~= "npc" and kind ~= "unknown") then
        return
    end
    local guid, name = view.identityGUID, view.identityName
    if player then
        -- Guilds are learnt from every player unit the client shows (LearnUnit) and saved by name.
        if unit and GetGuildInfo then LearnGuild(name, (GetGuildInfo(unit))) end
        return name and guildByName[name]
    end
    local cached = guid and titleByGUID[guid] or name and npcTitleByName[name]
    -- Titles cached before the elite mark was read get one more scan for it.
    if cached and (unit or not name or eliteByName[name] ~= nil or eliteTried[name]) then return cached end
    local line, elite
    if unit then
        if now < (view.titleRetry or 0) or scanBudget <= 0 then return end
        scanBudget = scanBudget - 1
        line, elite = ScanTooltip(unit)
        if not line then view.titleRetry = now + 0.5 end
    elseif guid and now >= (view.titleRetry or 0) and scanBudget > 0 then
        scanBudget = scanBudget - 1
        local tries = (scanTries[guid] or 0) + 1
        scanTries[guid] = tries
        view.titleRetry = now + min(tries, 10)
        line, elite = ScanTooltip(nil, guid)
        if not line and tries >= SCAN_TRIES then
            if name then eliteTried[name] = true end
            if not cached then titleByGUID[guid] = "" end
        end
    end
    if name and elite ~= nil then eliteByName[name] = elite end
    if name and line then eliteTried[name] = true end
    if cached then return cached end
    local title = line and (line ~= "" and ("<" .. line .. ">") or "") or nil
    if title then
        if guid then titleByGUID[guid] = title end
        if name then npcTitleByName[name] = title end
    end
    return title
end

local function DrawSubtitle(view, title, headline, castShown, friendly, isPlayer)
    local subtitle = view.subtitle
    local subEnabled, subSize = true, cfg.subtitleSize
    if wfn.Theme and wfn.Theme.GetSubtitleConfig then
        local en, sz = wfn.Theme.GetSubtitleConfig(friendly, isPlayer)
        subEnabled = en
        if sz then subSize = sz end
    end
    if not subEnabled or not title or title == "" or castShown then
        if subtitle:IsShown() then subtitle:Hide() end
        return
    end
    if view.subtitleRevision ~= wfn.revision or view.subtitleHeadline ~= headline or view.subtitleSize ~= subSize then
        view.subtitleRevision, view.subtitleHeadline, view.subtitleSize = wfn.revision, headline, subSize
        subtitle:SetFont(view.nameFont or font, subSize, view.nameFlags or "OUTLINE")
        subtitle:ClearAllPoints()
        -- Under the name when only the name shows, otherwise under the bar.
        if headline then
            subtitle:SetPoint("TOP", view.name, "BOTTOM", 0, 1)
        else
            subtitle:SetPoint("TOP", view, "BOTTOM", cfg.nameX, -2)
        end
    end
    if subtitle:GetText() ~= title then subtitle:SetText(title) end
    subtitle:SetTextColor(0.86, 0.86, 0.86)
    if not subtitle:IsShown() then subtitle:Show() end
end

-- One GUID belongs to one plate (2026-12-02). A plate that wrongly took a unit's GUID (the target's alpha seen a
-- frame late, a guessed model hover) kept it until it hid, and combat text for that unit went to it.
function wfn.ClaimGUID(owner, guid)
    for _, view in pairs(visible) do
        if view ~= owner and view.identityGUID == guid then view.identityGUID = nil end
    end
end

-- `guessed`: the unit was matched to this plate by a guess (model hover by level, health and cursor), so the plate
-- shows it but does not take its GUID.
local function UpdateIdentity(view, plate, name, unit, guid, guessed)
    local stamp = not guessed and guid or nil
    if view.identityName ~= name or (stamp and stamp ~= view.identityGUID) then
        if stamp then wfn.ClaimGUID(view, stamp) end
        view.identityName, view.identityGUID = name, stamp
        view.titleRetry = nil
        view.kind, view.classification, view.playerClass = nil, nil, nil
        view.boxAt = nil
        view.threatUntil = nil
        -- A recycled plate shows another unit: its health is drawn at once, not drained from the last one.
        view.value = nil
        view._tNameRev = nil
        if wfn.Theme and wfn.Theme.ClearView then wfn.Theme.ClearView(view) end
        ResetHealth(view)
    end
    if unit then
        local creature = UnitCreatureType(unit)
        if UnitIsPlayer(unit) then
            view.kind = "player"
        elseif creature == "Totem" or creature == "Тотем" or (creature and creature == CREATURE_TYPE_TOTEM) then
            view.kind = "totem"
        elseif IsPetGUID(guid) or (not guid or not guid:find("^0[xX][Ff]150")) and UnitPlayerControlled(unit) then
            view.kind = "minion"
        else
            view.kind = "npc"
        end
        view.classification = UnitClassification(unit)
    elseif not view.kind then
        local id = NativePlateGUID(plate)
        if id then wfn.ClaimGUID(view, id) end
        view.identityGUID = id
        -- shortcut: off-target totems use enUS/ruRU names when no unit token is available.
        if name:find("%f[%a]Totem%f[%A]") or name:find("Тотем ", 1, true) or name:find(" тотем", 1, true) then
            view.kind = "totem"
        elseif IsPetGUID(id) then
            view.kind = "minion"
        elseif id and id:find("^0[xX]0000") then
            view.kind = "player"
        else
            view.kind = id and "npc" or "unknown"
        end
    end
end

-- Screen-edge fade, as in WoW: Forever: plates near the centre stay solid and fade out towards the
-- periphery. Radii are percentages of half the screen height, measured from the screen centre.
-- Horizontal only (2026-11-29, at the user's request): how far left or right of the screen centre the plate is,
-- i.e. how far it is turned away from the camera's direction. Its height on screen never fades it. The radii
-- stay in percent of half the screen height, so the horizontal fade is the same as before.
local function EdgeFade(view)
    local x = view.nativeHealth:GetCenter()
    local centreX = world:GetCenter()
    local height = world:GetHeight()
    if not x or not centreX or not height or height <= 0 then return 1 end
    local scale, worldScale = view.nativeHealth:GetEffectiveScale(), world:GetEffectiveScale()
    local radius = abs(x * scale - centreX * worldScale) / (height * worldScale / 2) * 100
    local inner = cfg.edgeFadeInner
    local outer = max(cfg.edgeFadeOuter, inner + 1)
    if radius <= inner then return 1 end
    if radius >= outer then return 0 end
    local t = (radius - inner) / (outer - inner)
    return 1 - t * t * (3 - 2 * t)
end

-- Draw order: the target on top, then the plate under the cursor; the rest lower plates over higher ones
-- where they overlap (wfn.tabs below).
-- Since 2026-12-02 (the user's choice) the target is drawn over every other plate: a nearer plate's name no
-- longer lies on its bar. It shares the LOW strata with the hovered plate and stands above it too (wfn.tabs).
-- Only the drawing changes: the client still picks the plate under the cursor itself.
local PRIORITY_STRATA = { target = "LOW", hover = "LOW" }

local function UpdatePerspective(view, plate, target, engaged, blend, combatDim, hovered)
    local depth = view:GetEffectiveDepth()
    local t = depth and depth > 0 and min(1, max(0, (depth - cfg.nearDepth) / (cfg.farDepth - cfg.nearDepth))) or 0
    t = t * t * (3 - 2 * t)
    local base = 1 + (cfg.nonTargetScale - 1) * t
    -- The target and the hovered plate are enlarged in the plate list too (2026-12-02, the user's request): their
    -- list slot is measured at that size (`listScale`, StackPlates), so the neighbours make room instead of being
    -- covered. A hovered plate keeps its own spot (it depends only on the plates below it); the plates above move
    -- away from the cursor, so the hover does not jump. `baseScale` is the distance scale alone (the list spot).
    view.baseScale = base
    view.listScale = (target and cfg.targetScale or base) * (hovered and cfg.hoverScale or 1)
    local scale = target and cfg.targetScale or base
    local alpha = target and cfg.targetAlpha or (cfg.fadeDistance and 1 + (cfg.nonTargetAlpha - 1) * t or 1)
    if not target and not engaged then alpha = min(alpha, cfg.outOfCombatAlpha) end
    -- A mob nobody of us fights in combat: at most `combatOtherAlpha` (SyncPlate), never hidden.
    if combatDim and not target then alpha = min(alpha, combatDim) end
    if cfg.edgeFade and not target then alpha = alpha * EdgeFade(view) end
    -- Plates lifted over a nearer one in the column (see StackPlates) are drawn fainter.
    if view.stackBehind and not target then alpha = alpha * cfg.stackBehindAlpha end
    -- The plate under the cursor (never the target) is drawn at its own opacity, whatever the fades above,
    -- and slightly larger than its distance scale. Both ease in and out with the blend below.
    if hovered then
        alpha = cfg.hoverAlpha
        scale = scale * cfg.hoverScale
    end
    if not target and view.drawScale then
        scale = view.drawScale + (scale - view.drawScale) * blend
        alpha = view.drawAlpha + (alpha - view.drawAlpha) * blend
    end
    if view.drawScale ~= scale then view:SetScale(scale) end
    view.drawScale, view.drawAlpha = scale, alpha

    -- The native alpha remains available for target identification and caps inherited opacity.
    local parentAlpha = plate:GetEffectiveAlpha()
    local localAlpha = parentAlpha > 0 and min(1, alpha / parentAlpha) or 0
    if view:GetAlpha() ~= localAlpha then view:SetAlpha(localAlpha) end
    local priority = target and "target" or hovered and "hover" or nil
    if view.priority ~= priority then
        view.priority = priority
        view:SetFrameStrata(PRIORITY_STRATA[priority] or "BACKGROUND")
    end
end

local function SetVisible(region, shown)
    if shown then region:Show() else region:Hide() end
end

local function SetBarMode(view, full)
    if view.fullBar == full then return end
    view.fullBar = full
    SetVisible(view.health, full)
    local showRim = full
    if full and wfn.Theme and wfn.Data and wfn.Data.GetProfile then
        local p = wfn.Data.GetProfile(wfn.db)
        if p and p.style and p.style.borderStyle ~= "classic" then showRim = false end
    end
    SetVisible(view.chrome.rim, showRim)
    SetVisible(view.boxRow, full)
    SetVisible(view.auraRow, full)
    if not full then view.dragon:Hide(); view.raid:Hide(); view.cast:Hide(); view.boxAt = nil end
end

-- The client's elite dragon (EliteNameplateIcon, a 37x27 texel cell) is a ring around the level number: the client
-- draws it 46x34 with its centre 4.7 right and 1.6 below the level text (/wfn elite). It wraps the level box the
-- same way, scaled to the box height (the client's level sits on a bar about as tall as ours, 14).
local DRAGON_WIDTH, DRAGON_HEIGHT, DRAGON_DX, DRAGON_DY, DRAGON_BASE = 46, 34, 4.7, -1.6, 14

local function PlaceDragon(view)
    local box = view.boxes["wfn-level"]
    local anchor = box and box:IsShown() and box or nil
    local height = anchor and anchor:GetHeight() or view.chromeHeight or HEIGHT
    local small = view.inList or nil
    if view.dragonAnchor == anchor and view.dragonBase == height and view.dragonSmall == small then return end
    view.dragonAnchor, view.dragonBase, view.dragonSmall = anchor, height, small
    -- In the plate list the ring is cut down to about the bar height, so it stays off the neighbours.
    local k = small and (height + 4) / DRAGON_HEIGHT or height / DRAGON_BASE
    local dragon = view.dragon
    dragon:SetSize(DRAGON_WIDTH * k, DRAGON_HEIGHT * k)
    dragon:ClearAllPoints()
    -- Without a level box the ring sits where the box would be, at the right end of the bar.
    if anchor then
        dragon:SetPoint("CENTER", anchor, "CENTER", DRAGON_DX * k, DRAGON_DY * k)
    else
        dragon:SetPoint("CENTER", view, "RIGHT", (height * 0.65 + 1) + DRAGON_DX * k, DRAGON_DY * k)
    end
end
wfn.PlaceDragon = PlaceDragon -- for tests

-- Name colours of non-hostile NPCs, as the stock client paints them by reaction.
local REACTION_FRIENDLY, REACTION_NEUTRAL = { 0, 1, 0 }, { 1, 1, 0 }

-- Reaction of an NPC plate: UnitReaction when a unit token exists (UnitIsFriend also counts neutral units
-- as friends), otherwise the native bar colour (green friendly, yellow neutral, red hostile).
local function NameReaction(unit, r, g, b)
    local reaction = unit and UnitReaction(unit, "player")
    if reaction then
        if reaction == 4 then return REACTION_NEUTRAL end
        if reaction >= 5 then return REACTION_FRIENDLY end
        return
    end
    if g > 0.9 and b < 0.2 then
        if r > 0.9 then return REACTION_NEUTRAL end
        if r < 0.2 then return REACTION_FRIENDLY end
    end
end

-- `onBar`: plates without a visible bar put the name where the hidden bar would be, which is
-- the plate's click area, so the name itself selects the plate.
local function StyleName(view, friendly, castShown, class, reaction, onBar, isPlayer)
    if wfn.Theme and wfn.Theme.StyleName and wfn.Theme.StyleName(view, friendly, isPlayer, class, reaction, onBar) then
        view.namePlaced = onBar and "bar" or nil
        view.nameUnder = false
        return
    end
    local under = castShown and cfg.namePlace == "undercast"
    local place = under and "under" or onBar and "bar" or "above"
    view.nameUnder = under
    local size = friendly and cfg.nameSizeFriend or cfg.nameSizeEnemy
    local name = view.name
    if view.nameRevision ~= wfn.revision or view.nameSize ~= size then
        local outline = cfg.nameOutline
        view.nameRevision, view.nameSize, view.namePlaced = wfn.revision, size, nil
        view.nameFont = wfn.Font(cfg.nameFont)
        view.nameFlags = outline == "thick" and "THICKOUTLINE" or outline == "thin" and "OUTLINE" or ""
        name:SetFont(view.nameFont, size, view.nameFlags)
        name:SetHeight(size + 4)
        name:SetShadowColor(0, 0, 0, outline == "softer" and 0.6 or 0.95)
        name:SetShadowOffset(1, -1)
        view.fullName, view.nameR = nil, nil
    end
    -- A cast moving the name under the bar only re-anchors it; the text keeps its measured cut.
    if view.namePlaced ~= place then
        view.namePlaced = place
        name:ClearAllPoints()
        -- The spill past the bar goes to the side the text grows to: both sides when centred.
        local spill, align = view.nameSpill or 0, onBar and "center" or cfg.nameAlign
        local offset = onBar and 0 or cfg.nameX
        local leftOut = onBar and spill / 2
            or (align == "left" and 0 or align == "right" and spill or floor(spill / 2))
        local left, right = NAME_INSET + offset - leftOut, -NAME_INSET + offset + spill - leftOut
        name:SetJustifyH(align:upper())
        if under then
            name:SetPoint("TOPLEFT", view, "BOTTOMLEFT", left, -cfg.castY - view.cast.height - cfg.nameLift)
            name:SetPoint("TOPRIGHT", view, "BOTTOMRIGHT", right, -cfg.castY - view.cast.height - cfg.nameLift)
        elseif onBar then
            name:SetPoint("LEFT", view, "LEFT", left, 0)
            name:SetPoint("RIGHT", view, "RIGHT", right, 0)
        else
            -- Standing on the bar's top edge (the plate's edge, INSET above the health bar; 2026-11-30): the
            -- box is 2 px taller than the font on each side, so its bottom goes 2 px under the edge and the
            -- letters start at the edge. `nameLift` lifts it from there.
            name:SetPoint("BOTTOMLEFT", view.health, "TOPLEFT", left, INSET - 2 + cfg.nameLift)
            name:SetPoint("BOTTOMRIGHT", view.health, "TOPRIGHT", right, INSET - 2 + cfg.nameLift)
        end
    end
    local color = class and RAID_CLASS_COLORS[class]
    local r, g, b
    if color then
        r, g, b = color.r, color.g, color.b
    else
        local tint = reaction or cfg.nameTextColour
        r, g, b = tint[1], tint[2], tint[3]
    end
    if view.nameR ~= r or view.nameG ~= g or view.nameB ~= b then
        view.nameR, view.nameG, view.nameB = r, g, b
        name:SetTextColor(r, g, b)
    end
end

-- The same font, alignment, overhang and UTF-8 truncation apply at the screen edge.
function wfn.SyncName(view, name, castShown, class, onBar, reaction)
    local width = view.chromeWidth or WIDTH
    local friendly, isPlayer = view.infoFriendly, view.kind == "player"
    onBar = not not onBar
    if view.nameBarWidth ~= width or view.nameLayoutRevision ~= wfn.revision
        or view.nameFriendly ~= friendly or view.namePlayer ~= isPlayer or view.nameOnBar ~= onBar then
        view.nameBarWidth, view.nameLayoutRevision = width, wfn.revision
        view.nameFriendly, view.namePlayer, view.nameOnBar = friendly, isPlayer, onBar
        local spill = floor(width * NAME_SPILL + 0.5)
        -- A new spill re-anchors the name (StyleName); pixel changes alone keep the anchors.
        if spill ~= view.nameSpill then view.nameSpill, view.namePlaced = spill, nil end
        if wfn.Theme and wfn.Theme.IsNameInside then
            view.nameWidth = onBar and max(240, width + 80)
                or (wfn.Theme.IsNameInside(friendly, isPlayer) and max(60, width - 44) or max(width + 60, 220))
        else
            view.nameWidth = width - 2 * (INSET + NAME_INSET) + spill
        end
        view.fullName = nil
    end
    local nameClass = (wfn.Theme or cfg.nameColour == "class" or (onBar and cfg.classColourFriend)) and class or nil
    StyleName(view, friendly, castShown, nameClass, reaction, onBar, isPlayer)
    if view.fullName ~= name then
        if view.name:IsShown() then SetName(view, name) else view.fullName = name end
    end
end

local function DrawRaid(view)
    local native = view.nativeRaid
    local texture = native and native:IsShown() and native:GetTexture()
    if texture then
        view.raid:SetTexture(texture)
        view.raid:SetTexCoord(native:GetTexCoord())
        view.raid:Show()
    else
        view.raid:Hide()
    end
end

wfn.infoFor = function(plate)
    local view = known[plate]
    if not view or not view.infoActive then return end
    return { unit = view.infoUnit, bar = view.health, width = view.health:GetWidth(), height = view.health:GetHeight(),
        friendly = view.infoFriendly, target = view.infoTarget, previewing = not not view.previewing }
end

function wfn.FindCombatTextAnchor(guid, name)
    local match
    for _, view in pairs(visible) do
        if view.infoActive and view:IsVisible() then
            if guid and guid == view.identityGUID then return view end
            if name and name == view.identityName and not (guid and view.identityGUID) then
                if match == nil then match = view else match = false end
            end
        end
    end
    return match or nil
end

local function SyncPlate(view, plate, unit, guid, playerLevel, inCombat, inDungeon, now, blend, guessed)
    SuppressNative(view)
    local name = view.nativeName:GetText()
    if not name or name == "" then view.infoActive = nil; view:Hide(); return end
    local native = view.nativeHealth
    local low, high = native:GetMinMaxValues()
    local value = native:GetValue()
    local r, g, b = native:GetStatusBarColor()
    local target = unit == "target"
    UpdateIdentity(view, plate, name, unit, guid, guessed)
    local threat = ReadThreat(view, unit, inCombat, now)
    local engaged = (inCombat or wfn.groupCombat) and wfn.Engaged(view, unit, threat, value, high)
        or (unit and UnitAffectingCombat(unit)) or (view.nativeCast and view.nativeCast:IsShown())
    local idle = not engaged and value >= high
    local kind, classification = view.kind, view.classification
    -- A blue native bar only ever belongs to a friendly player (RefinedBlizzPlates relies on the same rule),
    -- so the plate counts as a player even when the plate GUID does not look like one.
    local blue = r < 0.01 and g < 0.01 and b > 0.99
    if blue and not unit and kind ~= "player" then kind, view.kind = "player", "player" end
    -- Another faction's pet in a sanctuary, known by name or title (minion.Named); view.kind stays, so the
    -- plate is an NPC again outside the sanctuary.
    if kind == "unknown" and not unit and wfn.sanctuary and minion.Named(name) then kind = "minion" end
    local neutral = unit and UnitReaction(unit, "player") == 4 or (not unit and r > 0.99 and g > 0.99 and b < 0.01)
    local friendly
    if unit then
        friendly = not not UnitIsFriend("player", unit)
    elseif r < 0.01 and ((g > 0.99 and b < 0.01) or (g < 0.01 and b > 0.99)) then
        friendly = true
    elseif neutral or (r > 0.99 and g < 0.01 and b < 0.01) then
        friendly = false
    end
    local friendlyNPC = kind == "npc" and unit and UnitIsFriend("player", unit)
        or (not unit and kind ~= "player" and r < 0.01 and g > 0.99 and b < 0.01)
    local npc = kind ~= "player" and (kind ~= "unknown" or neutral or friendlyNPC or (r > 0.99 and g < 0.01 and b < 0.01))
    local secondary = kind == "totem" or kind == "minion" or classification == "minus"
    local elite = view.nativeBoss:IsShown() or view.nativeElite:IsShown() or classification == "elite"
        or classification == "worldboss" or classification == "rare" or classification == "rareelite"
        or (not classification and kind ~= "player" and eliteByName[name])
    local preview = wfn.previewing == "all" or (wfn.previewing == "friend" and friendly)
        or (wfn.previewing == "enemy" and not friendly)
    view.previewing = not not preview
    local team = friendly and (kind == "player" or blue)
    local class = (kind == "player" or team) and PlayerClass(view, unit, plate) or nil
    -- In my or my group's combat players and the mobs fighting me or my group stay as they are; every other mob
    -- is dimmed to `combatOtherAlpha`, still seen and clickable (2026-12-02, the user's request: they used to fade
    -- out with the camera distance and vanish beyond `combatNearDepth`, both removed).
    local combatDim
    if cfg.combatOnlyEngaged and (inCombat or wfn.groupCombat) and not preview and not target then
        local player = kind == "player" or blue
            or (kind == "unknown" and (classByName[name] ~= nil or ClassBar(r, g, b)))
        if not player and not engaged then combatDim = cfg.combatOtherAlpha end
    end
    if not preview and not target and ((cfg.hideTotems and kind == "totem") or (cfg.hideMinions and kind == "minion")
        or (cfg.hideFriendlyInDungeons and inDungeon and friendlyNPC)
        or (cfg.hideFullHealthOutOfCombat and npc and idle)
        or (cfg.onlyShowCombatMobs and (inCombat or wfn.groupCombat) and not friendly and kind ~= "player" and kind ~= "totem"
            and not (kind == "unknown" and (classByName[name] ~= nil or ClassBar(r, g, b)))
            and not engaged)) then
        MuteNativeDetails(view, true)
        view.infoActive, view.boxAt = nil, nil
        view:Hide()
        -- A plate nobody sees takes no clicks either, as in RefinedBlizzPlates (out of combat only).
        allyClicks.Hide(view, plate, (cfg.hideTotems and kind == "totem") or (cfg.hideMinions and kind == "minion")
            or (cfg.hideFriendlyInDungeons and inDungeon and friendlyNPC))
        return
    end

    -- The hovered plate: the mouseover unit's plate, or a client highlight whose name is the mouseover unit's
    -- (wfn.HoverSource; a highlight left on a hidden or reused plate lights nothing, 2026-12-02).
    local hovered = not target and wfn.HoverSource(view, unit, guessed, name) ~= nil
    UpdatePerspective(view, plate, target, engaged, blend, combatDim, hovered)
    SnapChrome(view, friendly, kind == "player")
    view.infoActive, view.infoUnit, view.infoFriendly, view.infoTarget = true, unit, friendly, target
    -- Friendly players can show the name alone, coloured by class when class colours are on.
    local nameOnly = (cfg.friendlyNameOnly and team or cfg.friendlyNPCNameOnly and friendlyNPC) and not preview
    local headline = nameOnly or not preview and not target and idle
        and (neutral or secondary or (cfg.headlineOutOfCombat and npc and not elite))
    SetBarMode(view, not headline)
    local castShown = not headline and wfn.DrawCast(view, unit, friendly, now)
    MuteNativeDetails(view, headline or castShown)
    -- Friendly NPCs green, neutral yellow; hostile names keep the configured colour.
    local reaction = cfg.nameReactionColour and kind ~= "player" and not team and not blue
        and NameReaction(unit, r, g, b) or nil
    wfn.SyncName(view, name, castShown, class, headline, reaction)
    -- The click area follows the bar and the name, so it is fitted once the name is placed. A resize moves the
    -- frame: place it and the drawn plate again in this same scan, or the plate shows one scan off its spot.
    if FitClickbox(view, plate) then
        PlacePlate(view, plate)
        SnapChrome(view, friendly, kind == "player")
    end
    -- Party and raid members' names glow (ForeverUI_NameplateGroup.lua); totems, pets and NPCs never do.
    DrawSubtitle(view, Subtitle(view, unit, kind, now), headline, castShown, friendly, kind == "player" or blue)
    -- What hangs below the bar, for the plate list (StackPlates): the WoW Forever cast row with its text
    -- (and the name, when it goes under the cast), or the subtitle.
    local below = 0
    if castShown then
        below = cfg.castY + (view.cast.height or cfg.castHeightEnemy)
            + (cfg.castTextPlace == "below" and cfg.castTextSize + 2 or 0)
            + (cfg.namePlace == "undercast" and cfg.nameLift + (view.nameSize or 12) + 4 or 0)
    elseif view.subtitle:IsShown() then
        below = 2 + cfg.subtitleSize
    end
    view.castBelow = below
    view.castShown = castShown and true or false
    view.castLiftTarget = castShown and (below > 0 and below or (cfg.castY + (view.cast.height or cfg.castHeightEnemy))) or 0
    if headline then
        UpdateBorderGlow(view)
        if wfn.Theme then wfn.Theme.ClearView(view) end
        if wfn.Extras and wfn.Extras.UpdateSocialIcon then
            wfn.Extras.UpdateSocialIcon(view, unit, name, friendly, kind == "player" or blue, true)
        end
        if wfn.Extras and wfn.Extras.UpdateTotem then wfn.Extras.UpdateTotem(view, kind == "totem", name, friendly, true, target, hovered) end
        view:Show()
        return
    end
    if low ~= view.low or high ~= view.high then
        view.low, view.high, view.value = low, high, nil
        view.health:SetMinMaxValues(low, high)
        ResetHealth(view)
    end
    if value ~= view.value then SetHealth(view, value) end

    if view.barTexture ~= cfg.barTexture then
        view.health:SetStatusBarTexture(cfg.barTexture)
        view.barTexture, view.r = cfg.barTexture, nil
    end
    local boss = view.nativeBoss:IsShown()
    local level = unit and UnitLevel(unit) or (not boss and tonumber(view.nativeLevel:GetText()) or -1)
    if wfn.Theme then
        r, g, b = wfn.Theme.ResolveHealthColor(view, unit, r, g, b, friendly, kind == "player", class,
            threat, boss, elite, level, playerLevel, (inCombat or wfn.groupCombat) and engaged)
    else
        local classColour = class and cfg[friendly and "classColourFriend" or "classColourEnemy"] and RAID_CLASS_COLORS[class]
        if classColour then r, g, b = classColour.r, classColour.g, classColour.b end
        local alarm = cfg.threatColour and threat and THREAT[threat]
        if alarm then r, g, b = alarm[1], alarm[2], alarm[3] end
    end
    if r ~= view.r or g ~= view.g or b ~= view.b then
        view.r, view.g, view.b = r, g, b
        if r == 1 and g == 0 and b == 0 then r, g, b = 0.82, 0.07, 0.05 end
        view.health:SetStatusBarColor(r, g, b)
    end
    if level ~= view.levelNumber or playerLevel ~= view.playerLevel then
        view.levelNumber, view.playerLevel, view.boxAt = level, playerLevel, nil
    end
    view.displayLevel = level or (preview and playerLevel)
    -- The level box shows the player's own level too when the dragon wraps it (see the wfn-level box).
    local dragon = cfg.showEliteDragon and elite or false
    if view.eliteShown ~= dragon then view.eliteShown, view.boxAt = dragon, nil end
    DrawRaid(view)
    local classicRim = not (wfn.Theme and wfn.Data and wfn.Data.GetProfile)
    if not classicRim then
        local p = wfn.Data.GetProfile(wfn.db)
        classicRim = not (p and p.style and p.style.borderStyle ~= "classic")
    end
    if classicRim then
        if view.rimTarget ~= target or view.rimTeam ~= team or view.rimHover ~= hovered or view.rimRevision ~= wfn.revision then
            view.rimTarget, view.rimTeam, view.rimHover, view.rimRevision = target, team, hovered, wfn.revision
            wfn.StyleRim(view.chrome, target, team, hovered)
        end
    else
        if view.rimTarget ~= nil or view.rimTeam ~= nil or view.rimHover ~= nil or view.rimRevision ~= nil then
            view.rimTarget, view.rimTeam, view.rimHover, view.rimRevision = nil, nil, nil, nil
        end
        if view.chrome then
            if view.chrome.rim and view.chrome.rim:IsShown() then view.chrome.rim:SetAlpha(0); view.chrome.rim:Hide() end
            if view.chrome.outline and view.chrome.outline:IsShown() then view.chrome.outline:SetAlpha(0); view.chrome.outline:Hide() end
            if view.chrome.fill and view.chrome.fill:IsShown() then view.chrome.fill:SetAlpha(0); view.chrome.fill:Hide() end
            if view.chrome.halo and view.chrome.halo:IsShown() then view.chrome.halo:Hide() end
        end
    end
    if not wfn.Theme then
        wfn.DrawBoxes(view, plate, unit, target, team, now)
        if view.boxReachChanged then
            view.boxReachChanged = nil
            FitClickbox(view, plate)
            PlacePlate(view, plate)
            SnapChrome(view, friendly, kind == "player")
        end
        if dragon then PlaceDragon(view) end
        SetVisible(view.dragon, dragon)
    else
        SetVisible(view.dragon, false)
    end
    UpdateBorderGlow(view, threat)

    wfn.SyncAuras(view, unit, guid, now)
    if wfn.Theme then
        wfn.Theme.UpdatePlate(view, unit, friendly, kind == "player", target, hovered, now, low, high, value, class, boss, elite)
    end
    if wfn.Extras and wfn.Extras.UpdateTotem then wfn.Extras.UpdateTotem(view, kind == "totem", name, friendly, false, target, hovered) end
    view:Show()
    -- A plate that just came back (not clamped yet) is placed in this same frame: otherwise it shows one frame
    -- at the client's raw spot (over the top edge) and jumps (2026-12-01).
    if cfg.clickFollowsPlate and not view.clampSet then PlacePlate(view, plate) end
end

---------------------------------------------------------------------------------------------------
-- Vertical stacking: plates gathered at one spot are lifted into a column, lowest first, so names,
-- bars and casts never cover each other. Works in screen pixels and eases each plate to its slot.
---------------------------------------------------------------------------------------------------
local stackList, stackPlaced, stacked = {}, {}, false

-- With `stackNearestFirst` the nearest unit (smallest depth) is placed first and keeps its spot; plates behind
-- it that overlap are lifted above it. Without a usable depth the order falls back to the screen height.
local function StackOrder(a, b)
    local da, db = a.stackDepth, b.stackDepth
    if da and db and abs(da - db) > 0.01 then return da < db end
    if a.stackBase ~= b.stackBase then return a.stackBase < b.stackBase end
    if a.stackX ~= b.stackX then return a.stackX < b.stackX end
    return a.stackId < b.stackId
end

local function StackPlates(blend)
    local count = 0
    local clickbox = cfg.clickFollowsPlate
    for plate, view in pairs(visible) do
        local native = clickbox and plate or view.nativeHealth
        local nativeScale = native:GetEffectiveScale()
        local x, top = native:GetCenter(), native:GetTop()
        if clickbox then
            local width, height = plate:GetWidth(), plate:GetHeight() - wfn.PlateExt(plate) - wfn.PlateTop(plate)
            -- Out of combat the frame follows the plate's scale (FitClickbox), target and hover enlargement
            -- included, and a client that anchors it by its centre would drop the spot as the plate grows
            -- (blinking in and out of the list, 2026-11-30). So the spot is taken at the distance scale.
            if not view.clickOff and not InCombatLockdown() and view.baseScale and view.drawScale
                and view.drawScale > 0 then
                local k = view.baseScale / view.drawScale
                width, height = width * k, height * k
            end
            local left, bottom = NativeRect(plate, width, height)
            x, top = left and left + width / 2, bottom
        end
        local scale = view:GetEffectiveScale()
        view.inList = nil
        if view.infoActive and view:IsShown() and not (view.infoFriendly and not cfg.stackFriends) and x and top and scale > 0 then
            count = count + 1
            stackList[count] = view
            view.stackX = x * nativeScale
            view.stackBase = (top + cfg.plateOffsetY) * nativeScale + (view.castLiftTarget or 0) * scale
            view.stackDepth = nil
            -- Measured at the list scale: the distance scale, for the target and the hovered plate their enlarged
            -- size (enlarged whether in the list or not, so measuring with it cannot flip a plate in and out).
            local geom = scale
            local listScale = view.listScale or view.baseScale
            if view.drawScale and listScale and view.drawScale > 0 then geom = scale / view.drawScale * listScale end
            -- The bar with its side boxes, centred on the client's spot (wfn.PlateShift) like the plate itself.
            local boxLeft, boxRight = wfn.BoxReach(view)
            view.stackWidth = ((view.chromeWidth or WIDTH) + boxLeft + boxRight) * geom
            -- The plate list (2026-11-29, like stacked tabs): the bar plus the name standing on its top edge
            -- (the name box less its 2 px under the edge) and the aura rows over the name (view.auraAbove,
            -- target and mouseover only); below it the cast row or the subtitle (view.castBelow). Plates touch
            -- without covering.
            local above = view.fullBar ~= false
                and (view.nameSize or 12) + 2 + cfg.nameLift + (view.auraAbove or 0) or 0
            view.stackHeight = ((view.chromeHeight or HEIGHT) + above + 2) * geom * cfg.verticalSpacing
            view.stackBelow = (view.castBelow or 0) * geom
            -- Click areas never overlap: the client itself picks among overlapping plates (wfn.tabs). In combat
            -- the frames keep their size, so their real height counts; out of combat they follow the bar.
            -- The area below the bar (wfn.PlateExt) is left out: the list stays compact with it.
            local frame = clickbox and InCombatLockdown()
                and (plate:GetHeight() - wfn.PlateExt(plate) - wfn.PlateTop(plate)) * nativeScale
                or (view.chromeHeight or HEIGHT) * geom
            view.stackHeight = max(view.stackHeight, frame + 1)
        else
            view.stackOffset, view.stackY, view.stackRaise, view.stackBehind = nil, nil, nil, nil
            if not (view.infoActive and view:IsShown()) then
                view.drawCastLift, view.castLiftTarget, view.castShown = nil, nil, nil
            end
        end
    end
    for i = #stackList, count + 1, -1 do stackList[i] = nil end
    table.sort(stackList, StackOrder)
    -- One pass per plate: placed plates are kept sorted by their slot, so climbing over them in order
    -- finds the first free slot without re-scanning the column (quadratic instead of cubic in a crowd).
    local placed, placedCount = stackPlaced, 0
    for i = 1, count do
        local view = stackList[i]
        local y = view.stackBase
        view.stackRoot = view
        for k = 1, placedCount do
            local other = placed[k]
            if abs(other.stackX - view.stackX) < (other.stackWidth + view.stackWidth) / 2
                and y - view.stackBelow < other.stackY + other.stackHeight
                and y + view.stackHeight > other.stackY - other.stackBelow then
                y = other.stackY + other.stackHeight + view.stackBelow
                view.inList, other.inList = true, true
                -- One column: the plates that climbed over each other share a root (union by walking up).
                local a, b = view.stackRoot, other.stackRoot
                while a.stackRoot ~= a do a = a.stackRoot end
                while b.stackRoot ~= b do b = b.stackRoot end
                if a ~= b then a.stackRoot = b end
            end
        end
        view.stackY = y
        -- Lifted over a nearer plate (drawn fainter); decided before the column may move down from the edge.
        view.stackBehind = y > view.stackBase + 0.5 or nil
        local k = placedCount
        while k > 0 and placed[k].stackY > y do placed[k + 1] = placed[k]; k = k - 1 end
        placed[k + 1], placedCount = view, placedCount + 1
    end
    -- Top edge (2026-12-01): the client hides a plate as soon as it reaches the top of the screen, so a column
    -- that would leave the screen hangs from the edge instead; the whole column moves down, its order and gaps stay.
    local screenTop = (world:GetTop() or 0) * world:GetEffectiveScale()
    for i = 1, count do
        local root = stackList[i]
        while root.stackRoot ~= root do root = root.stackRoot end
        stackList[i].stackRoot = root
        local top = stackList[i].stackY + stackList[i].stackHeight
        if not root.stackTop or top > root.stackTop then root.stackTop = top end
    end
    for i = 1, count do
        local view = stackList[i]
        local over = view.stackRoot.stackTop - (screenTop - 2)
        if screenTop > 0 and over > 0 then view.stackY = view.stackY - over end
    end
    for i = 1, count do stackList[i].stackTop = nil end
    for i = 1, count do
        local view = stackList[i]
        local y = view.stackY
        -- In screen pixels; the real frame is lifted in clickbox mode, otherwise only the drawn plate. A plate that
        -- just appeared (or came back over the top edge) starts on its slot instead of sliding into it.
        local raise = view.stackRaise or (y - view.stackBase)
        raise = raise + (y - view.stackBase - raise) * blend
        if abs(y - view.stackBase - raise) < 0.1 then raise = y - view.stackBase end
        view.stackRaise = raise
        view.stackOffset = not clickbox and raise / view:GetEffectiveScale() or nil
    end
    for i = #placed, placedCount + 1, -1 do placed[i] = nil end
    stacked = true
end

local function ClearStack()
    if not stacked then return end
    stacked = false
    for _, view in pairs(visible) do
        view.stackOffset, view.stackY, view.stackRaise, view.stackBehind, view.inList = nil, nil, nil, nil, nil
    end
end

local learnTokens = { "target", "mouseover", "focus", "targettarget", "focustarget", "mouseovertarget" }

-- The cursor on a unit's model in the world (mouse focus on WorldFrame) gives a mouseover unit but no
-- highlight on its plate, so the plate is found from what the unit and the plate both show: the name,
-- then (when several plates share it) the plate GUID if the client gives one, the raid icon, the level and
-- the health. Plates still alike go to the one nearest the cursor horizontally, only when it is clearly
-- nearer than the next; otherwise no plate lights up. The target's own plate is never a candidate.
-- On `wfn`, not a local: the main chunk is close to the 200-local limit of Lua 5.1.
wfn.worldHoverList = {}

-- After a target change the client may dim the old target's plate a scan late, so for a moment the old plate
-- still looks like the target (alpha 1) and would take the new target's GUID (2026-12-02: damage on one mob of a
-- same-named pack shown over another). Within TARGET_SETTLE seconds of the change a plate that already holds
-- another unit's GUID is not taken as the target.
wfn.TARGET_SETTLE = 0.3
function wfn.TargetFits(view, guid, now)
    local known = view.identityGUID
    return not known or known == guid or now >= (wfn.targetSince or 0) + wfn.TARGET_SETTLE
end

function wfn.MatchWorldHover(name, guid, target)
    if not GetMouseFocus or GetMouseFocus() ~= world then return end
    local list, count = wfn.worldHoverList, 0
    local icon = GetRaidTargetIndex and GetRaidTargetIndex("mouseover")
    local level = UnitLevel("mouseover")
    local health = UnitHealth and UnitHealth("mouseover")
    local healthMax = UnitHealthMax and UnitHealthMax("mouseover")
    for plate, view in pairs(visible) do
        if view ~= target and view.infoActive and view.nativeName:GetText() == name then
            local nativeGUID = NativePlateGUID(plate)
            if nativeGUID then
                if nativeGUID == guid then return view end
            elseif view.identityGUID == guid then
                -- Known from an earlier target or plate highlight: not a guess (2026-12-02).
                for i = 1, count do list[i] = nil end
                return view
            elseif not view.identityGUID then
                -- A plate already known as another unit is not this one.
                local fits = (not view.nativeRaid or not not icon == not not view.nativeRaid:IsShown())
                local plateLevel = tonumber(view.nativeLevel:GetText())
                if fits and plateLevel and level and level > 0 and plateLevel ~= level then fits = false end
                if fits and health and healthMax and healthMax > 0 then
                    local low, high = view.nativeHealth:GetMinMaxValues()
                    local value = view.nativeHealth:GetValue()
                    if high and value and high > (low or 0) then
                        local share = (value - (low or 0)) / (high - (low or 0))
                        if abs(share - health / healthMax) > 0.02 then fits = false end
                    end
                end
                if fits then count = count + 1; list[count] = view end
            end
        end
    end
    local found = count == 1 and list[1] or nil
    if count > 1 and GetCursorPosition then
        local cursorX = GetCursorPosition()
        local best, bestGap, nextGap
        for i = 1, count do
            local view = list[i]
            local x = view.nativeHealth:GetCenter()
            local gap = x and cursorX and abs(x * view.nativeHealth:GetEffectiveScale() - cursorX)
            if gap and (not bestGap or gap < bestGap) then
                best, nextGap, bestGap = view, bestGap, gap
            elseif gap and (not nextGap or gap < nextGap) then
                nextGap = gap
            end
        end
        if best and (not nextGap or nextGap > bestGap * 1.5 + 10) then found = best end
    end
    for i = 1, count do list[i] = nil end
    -- Second value: matched by level, health and cursor, so the plate must not take the unit's GUID.
    return found, found and true or nil
end

---------------------------------------------------------------------------------------------------
-- Stuck hover (2026-12-02, the user's report: "rarely after a /reload or a new zone, and by itself, a name stays
-- lit as if the cursor were on it"). Up to then the client's plate highlight alone marked a hovered plate. The
-- client shows that highlight on the plate under the cursor, but a plate hidden while highlighted (loading screen,
-- unit out of range or dead) can come back, as the same reused frame, with the highlight still shown. So now:
--  * the highlight counts only while a mouseover unit of the plate's name exists (the client sets the mouseover
--    for the plate under the cursor; `wfn.hoverName`, set by every scan);
--  * after a loading screen (PLAYER_ENTERING_WORLD: login, /reload, every zone change through a loading screen)
--    no plate is hovered until the cursor moves (`wfn.hoverWake`): a mouseover kept from before the loading
--    screen, or a unit that walked under a cursor nobody touched, is no hover.
-- wfn.HoverSource returns where the hover comes from: "mouseover" (the plate of the mouseover unit), "guess" (the
-- cursor on the unit's model, wfn.MatchWorldHover), "highlight" (the client highlight of a plate with the
-- mouseover's name, when the scan did not single it out, e.g. two plates of one name), or nil.
---------------------------------------------------------------------------------------------------
function wfn.HoverSource(view, unit, guessed, name)
    if unit == "mouseover" then return guessed and "guess" or "mouseover" end
    if name and wfn.hoverName == name and view.nativeHover:IsShown() then return "highlight" end
end

function wfn.HoverSleep()
    local x, y = GetCursorPosition()
    wfn.hoverWake = { x or 0, y or 0 }
end

function wfn.HoverAwake()
    local wake = wfn.hoverWake
    if not wake then return true end
    local x, y = GetCursorPosition()
    if x and y and abs(x - wake[1]) + abs(y - wake[2]) > 2 then
        wfn.hoverWake = nil
        return true
    end
    return false
end

---------------------------------------------------------------------------------------------------
-- Group combat (2026-12-02, the user's report: plates reacted to combat only when I myself started it, not when
-- my group did). `wfn.groupCombat`: I or a party/raid member in sight (UnitIsVisible: a member fighting elsewhere
-- does not count) is in combat. It drives what used to follow my own combat only:
--  * the "dim mobs nobody fights in combat" filter (combatOnlyEngaged, SyncPlate) and the combat log memory of mobs
--    fighting us (TrackCombat), cleared when the group's fight is over;
--  * ally plates hidden for the fight (hideFriendsInCombat, wfn.friends); on a client without the CVar, allies'
--    click areas instead (allyClicks): while the group fights and I am not locked down, ally plates
--    are shrunk every scan (allyClicks.Drop), and they get their size back when the fight is over.
---------------------------------------------------------------------------------------------------
wfn.plateCounts = {}
function wfn.GroupInCombat()
    local fighting = UnitAffectingCombat("player") and true or false
    local function markTarget(t)
        if UnitExists(t) and not UnitIsFriend("player", t) then
            local g = UnitGUID(t)
            local n = UnitName(t)
            if g then engagedGUID[g] = true end
            if n then engagedName[n] = true end
        end
    end
    if UnitExists("pet") and UnitAffectingCombat("pet") then fighting = true; markTarget("pettarget") end
    if UnitExists("focus") and not UnitIsFriend("player", "focus") and UnitAffectingCombat("focus") then
        markTarget("focus")
    end
    for b = 1, 4 do
        local bu = "boss" .. b
        if UnitExists(bu) and UnitAffectingCombat(bu) then markTarget(bu) end
    end
    local seen = UnitIsVisible
    local raid = GetNumRaidMembers()
    local prefix, count = raid > 0 and "raid" or "party", raid > 0 and raid or GetNumPartyMembers()
    for i = 1, count do
        local unit = prefix .. i
        if (not seen or seen(unit)) and UnitAffectingCombat(unit) then
            fighting = true
            markTarget(unit .. "target")
        end
        local pet = prefix .. "pet" .. i
        if (not seen or seen(pet)) and UnitAffectingCombat(pet) then
            fighting = true
            markTarget(pet .. "target")
        end
    end
    return fighting
end

function wfn.UpdateGroupCombat(inCombat)
    local fighting = wfn.GroupInCombat()
    if fighting ~= wfn.groupCombat then
        wfn.groupCombat = fighting
        if not fighting then
            if not inCombat then wipe(engagedGUID); wipe(engagedName) end
            if not InCombatLockdown() then allyClicks.Restore() end
        end
    end
    if fighting and not InCombatLockdown() then allyClicks.Drop() end
    wfn.friends.Update(inCombat)
end

---------------------------------------------------------------------------------------------------
-- Draw order of overlapping plates (2026-11-29). Where plate frames overlap, the plate lower on screen is
-- drawn on top, like the front tab of a stack.
--  * Depth: plates sorted by the bottom of their real frame; each one is one deeper than the deepest
--    lower plate it overlaps (capped at CAP). Front plates have depth 0.
--  * View frame levels VIEW_BASE + (CAP - depth) * VIEW_STEP; the whole view subtree moves with it
--    (SetViewLevel). In and out of combat (views are not protected).
--  * The plate under the cursor is still drawn on top (strata LOW): the client gives it the click.
-- Clicks are not ordered here: in 3.3.5 the engine picks the plate under the cursor itself. Plates take
-- no Lua mouse events (no OnEnter, mouse focus stays WorldFrame) and the client resets their frame levels
-- (seen in game with `/wfn tabs`, 2026-11-29). So click areas must not overlap at all: in the column an
-- enemy with a bar keeps a slot of its bar plus the click area below it (StackPlates).
-- On `wfn`, not locals: the main chunk is at the 200-local limit of Lua 5.1.
---------------------------------------------------------------------------------------------------
wfn.tabs = { CAP = 4, VIEW_BASE = 10, VIEW_STEP = 16, list = {}, walk = {} }

-- Collects a frame's descendants with their level offsets (before anything moves).
function wfn.tabs.Collect(frame, base, walk, n)
    for i = 1, select("#", frame:GetChildren()) do
        local child = select(i, frame:GetChildren())
        n = n + 1
        walk[n] = walk[n] or {}
        walk[n][1], walk[n][2] = child, child:GetFrameLevel() - base
        n = wfn.tabs.Collect(child, base, walk, n)
    end
    return n
end

-- Moves a view and its whole subtree, keeping every offset whatever the client does to children.
function wfn.tabs.SetViewLevel(view, level)
    local old = view:GetFrameLevel()
    if old == level then return end
    local walk = wfn.tabs.walk
    local n = wfn.tabs.Collect(view, old, walk, 0)
    view:SetFrameLevel(level)
    for i = 1, n do walk[i][1]:SetFrameLevel(max(0, level + walk[i][2])) end
    for i = 1, n do walk[i][1] = nil end
end

function wfn.tabs.Lower(a, b)
    if a.b ~= b.b then return a.b < b.b end
    return a.view.stackId < b.view.stackId
end

-- Every scan: depth from the real frames, then view levels.
function wfn.tabs.Update()
    local T = wfn.tabs
    local list, n = T.list, 0
    for plate, view in pairs(visible) do
        if view.infoActive and plate:IsShown() then
            local left, bottom, width, height = plate:GetRect()
            if left then
                n = n + 1
                local e = list[n] or {}
                list[n] = e
                e.plate, e.view, e.l, e.b, e.r, e.t = plate, view, left, bottom, left + width, bottom + height
            end
        end
    end
    for i = #list, n + 1, -1 do list[i] = nil end
    table.sort(list, T.Lower)
    for i = 1, n do
        local e, d = list[i], 0
        for j = 1, i - 1 do
            local o = list[j]
            if e.l < o.r and o.l < e.r and e.b < o.t and o.b < e.t and o.depth + 1 > d then d = o.depth + 1 end
        end
        if d > T.CAP then d = T.CAP end
        e.depth, e.view.tabDepth = d, d
        -- The target over all: one step above the highest level of the order (also over the hovered plate).
        local level = e.view.priority == "target" and T.VIEW_BASE + (T.CAP + 1) * T.VIEW_STEP
            or T.VIEW_BASE + (T.CAP - d) * T.VIEW_STEP
        T.SetViewLevel(e.view, level)
    end
end

local function ScanWorldFrame(_, delta)
    -- The client moves plates every frame, so the clamp that carries offsets runs every frame too.
    if clickRevision ~= wfn.revision and not clickPending then ApplyClickSize() end
    if cfg.clickFollowsPlate then
        for plate, view in pairs(visible) do PlacePlate(view, plate) end
    end
    if next(draining) ~= nil then DrainHealth(delta) end
    elapsed = elapsed + delta
    if elapsed < INTERVAL then return end
    local blend = wfn.Ease(elapsed)
    elapsed = 0
    local count = world:GetNumChildren()
    if count ~= childCount then
        childCount = count
        DiscoverPlates(world:GetChildren())
    end

    local targetGUID, hoverGUID = UnitGUID("target"), UnitGUID("mouseover")
    -- After a loading screen the mouseover lights nothing until the cursor moves (wfn.HoverAwake).
    if hoverGUID and not wfn.HoverAwake() then hoverGUID = nil end
    local targetName = targetGUID and UnitName("target")
    local hoverName = hoverGUID and UnitName("mouseover")
    wfn.hoverName = hoverName
    local target, hover, targetCount, hoverCount, shown = nil, nil, 0, 0, 0
    local scanTime = GetTime()
    if targetGUID ~= wfn.lastTargetGUID then wfn.lastTargetGUID, wfn.targetSince = targetGUID, scanTime end
    wipe(wfn.plateCounts)
    for plate, view in pairs(visible) do
        if view.infoActive then shown = shown + 1 end
        local name = view.nativeName:GetText()
        if name then wfn.plateCounts[name] = (wfn.plateCounts[name] or 0) + 1 end
        -- WotLK has no plate unit token. Match the native target alpha or mouseover region, plus the name.
        local targetCandidate = targetName and name == targetName
        local hoverCandidate = hoverName and name == hoverName and view.nativeHover:IsShown()
        local nativeGUID = (targetCandidate or hoverCandidate) and NativePlateGUID(plate)
        if targetCandidate and (nativeGUID == targetGUID
            or (not nativeGUID and plate:GetAlpha() == 1 and wfn.TargetFits(view, targetGUID, scanTime))) then
            target, targetCount = view, targetCount + 1
        end
        if hoverCandidate and (not nativeGUID or nativeGUID == hoverGUID) then
            hover, hoverCount = view, hoverCount + 1
        end
    end
    if targetCount ~= 1 then target = nil end
    -- No highlighted plate: the cursor may be on the unit's model in the world.
    wfn.hoverGuessed = nil
    if hoverCount == 0 and hoverName and hoverGUID ~= targetGUID then
        hover, wfn.hoverGuessed = wfn.MatchWorldHover(hoverName, hoverGUID, target)
        if hover then hoverCount = 1 end
    end
    if hoverCount ~= 1 then hover = nil end
    if hover and targetGUID == hoverGUID then
        target, hover = hover, nil
    elseif hover and target == hover then
        target = nil
    end
    -- For the top edge (ForeverUI_NameplateEdge.lua): the plate recognised as the target this scan and how many
    -- plates matched its name.
    -- targetScanGUID: the target this scan looked for, so the edge module (every frame) does not take the old
    -- target's plate for the new one in the frames before the next scan (2026-12-02).
    wfn.targetView, wfn.targetMatches, wfn.targetScanGUID = target, targetCount, targetGUID or false

    for _, token in ipairs(learnTokens) do LearnUnit(token) end
    local now, playerLevel, inCombat = GetTime(), UnitLevel("player"), UnitAffectingCombat("player")
    wfn.UpdateGroupCombat(inCombat)
    scanBudget = SCAN_BUDGET
    LearnTitle("target", now); LearnTitle("mouseover", now); LearnTitle("focus", now)
    local _, instanceType = IsInInstance()
    wfn.place = wfn.Place(instanceType)
    wfn.sanctuary = GetZonePVPInfo and GetZonePVPInfo() == "sanctuary" or false
    local inDungeon = instanceType == "party" or instanceType == "raid"
    if cfg.stacking and cfg.stackForever then StackPlates(blend) else ClearStack() end
    -- Crowd saver: with many plates on screen, quiet ones (no unit, no cast, no threat, not the old
    -- target) refresh every CROWD_INTERVAL instead of every scan, spread over time so no frame spikes.
    local crowded = cfg.crowdSaver and shown > cfg.crowdThreshold
    for plate, view in pairs(visible) do
        local targetLift = view.castLiftTarget or 0
        local prevLift = view.drawCastLift or 0
        if prevLift ~= targetLift then
            local nextLift = prevLift + (targetLift - prevLift) * (blend or 1)
            if abs(targetLift - nextLift) < 0.1 then nextLift = targetLift end
            view.drawCastLift = nextLift
            if not (cfg.stacking and cfg.stackForever) then PlacePlate(view, plate) end
        end
        local unit = view == target and "target" or view == hover and "mouseover" or nil
        local guid = unit == "target" and targetGUID or unit == "mouseover" and hoverGUID or nil
        local quiet = crowded and not unit and view.infoActive and not view.infoUnit and now < (view.nextSync or 0)
            and (view.threatStatus or 0) == 0 and not view.nativeCast:IsShown()
            and not view.priority and not view.nativeHover:IsShown()
        if not quiet then
            local last = view.syncedAt
            view.syncedAt = now
            view.nextSync = crowded and now + CROWD_INTERVAL * (0.75 + random() * 0.5) or nil
            local viewBlend = last and now - last > INTERVAL * 1.5 and wfn.Ease(now - last) or blend
            SyncPlate(view, plate, unit, guid, playerLevel, inCombat, inDungeon, now, viewBlend,
                unit == "mouseover" and wfn.hoverGuessed)
        end
    end
    wfn.tabs.Update()
end

driver:RegisterEvent("PLAYER_LOGIN")
driver:SetScript("OnEvent", function(self, event, unit, ...)
    if LearnFromEvent(event, unit, ...) then return end
    if event == "PLAYER_LOGIN" then
        self:UnregisterEvent(event)
        if IsAddOnLoaded("!!RefinedBlizzPlates") then return end
        -- Switched off in the setup wizard or on the General page (account-wide, applies after /reload).
        if ui.Settings and ui.Settings().nameplatesEnabled == false then return end
        LoadConfig()
        -- A /reload or a crash during a fight left ally plates hidden: show them again (out of combat).
        wfn.friends.Update(false)
        wfn.CreateOptions(ApplyCVars, defaults)
        wfn.RegisterSlash()
        ApplyCVars()
        RefreshPixelSize()
        self:RegisterEvent("DISPLAY_SIZE_CHANGED")
        self:RegisterEvent("PLAYER_REGEN_ENABLED")
        self:RegisterEvent("PLAYER_REGEN_DISABLED")
        self:RegisterEvent("UNIT_AURA")
        self:RegisterEvent("SPELLS_CHANGED")
        self:RegisterEvent("PLAYER_TALENT_UPDATE")
        self:RegisterEvent("PARTY_MEMBERS_CHANGED")
        self:RegisterEvent("RAID_ROSTER_UPDATE")
        self:RegisterEvent("PLAYER_ENTERING_WORLD")
        self:RegisterEvent("QUEST_LOG_UPDATE")
        self:RegisterEvent("QUEST_WATCH_UPDATE")
        -- Learnt classes persist between sessions; the cache table becomes the live lookup.
        for name, class in pairs(cfg.classCache) do if RAID_CLASS_COLORS[class] then classByName[name] = class end end
        cfg.classCache = classByName
        -- Level lines ("<Животное 80-го уровня (элита)>") were once cached as titles; they are dropped here.
        for name, title in pairs(cfg.npcTitleCache) do
            if type(title) == "string" and not IsLevelLine(title) then npcTitleByName[name] = title end
        end
        cfg.npcTitleCache = npcTitleByName
        for name, elite in pairs(cfg.npcEliteCache) do
            if type(elite) == "boolean" then eliteByName[name] = elite end
        end
        cfg.npcEliteCache = eliteByName
        for name, guild in pairs(cfg.guildCache) do
            if type(guild) == "string" then guildByName[name] = guild end
        end
        cfg.guildCache = guildByName
        for _, event in ipairs(chatEvents) do self:RegisterEvent(event) end
        self:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
        self:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
        self:RegisterEvent("GUILD_ROSTER_UPDATE")
        if IsInGuild and IsInGuild() and GuildRoster then GuildRoster() end
        RememberRoster()
        CreateResizer()
        -- ChatBubbles.lua draws its own bubbles above the plates only while this scanner runs.
        wfn.active = true
        self:SetScript("OnUpdate", ScanWorldFrame)
    elseif event == "DISPLAY_SIZE_CHANGED" then
        RefreshPixelSize()
        wfn.Changed()
    elseif event == "PLAYER_REGEN_ENABLED" then
        -- While my group still fights, the memory and the dropped allies stay (wfn.UpdateGroupCombat ends them).
        local groupFights = wfn.GroupInCombat()
        if not groupFights then wipe(engagedGUID); wipe(engagedName) end
        if pendingCVars then ApplyCVars() end
        if clickPending then ApplyClickSize() end
        if not groupFights then allyClicks.Restore(); wfn.friends.Show() end
    elseif event == "PLAYER_REGEN_DISABLED" then
        -- Just before the lockdown, while the CVar can still change.
        if cfg.hideFriendsInCombat then wfn.friends.Hide() end
        allyClicks.Unhide()
        allyClicks.Drop()
    elseif event == "SPELLS_CHANGED" or event == "PLAYER_TALENT_UPDATE" then
        wfn.ResetInterrupt()
    elseif event == "PARTY_MEMBERS_CHANGED" or event == "RAID_ROSTER_UPDATE" then
        RememberRoster()
    elseif event == "PLAYER_ENTERING_WORLD" or event == "QUEST_LOG_UPDATE" or event == "QUEST_WATCH_UPDATE" then
        if event == "PLAYER_ENTERING_WORLD" then wfn.HoverSleep() end
        if wfn.Theme then wfn.Theme.InvalidateQuestTargets() end
    elseif unit and auraRevision[unit] then
        auraRevision[unit] = auraRevision[unit] + 1
    end
end)
