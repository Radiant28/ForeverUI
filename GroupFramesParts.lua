-- ForeverUI own party and raid frames: the click-through parts of one unit button and their drawing
-- (docs/GroupFrames.md §5, phase 1). GroupFrames.lua makes the buttons and calls GF.BuildButton once per button,
-- GF.StyleButton after a settings change and GF.Draw* from its one pass per frame. Every draw sets a texture,
-- text, colour or alpha only when it changed (cached on the button); no tables or strings on the hot paths.
-- Layers, bottom up: background; health and the lost part; incoming heal; absorb; power bar and divider;
-- target (outer) and threat (inner) lines; name and status; badges (leader, ready, raid mark, role); hover.
local _, ui = ...
local L, Suite, GF = ui.L, ui.Suite, ui.GroupFrames
local floor, ceil, abs, max, min = math.floor, math.ceil, math.abs, math.max, math.min
local UnitHealth, UnitHealthMax = UnitHealth, UnitHealthMax
local UnitPower, UnitPowerMax, UnitPowerType = UnitPower, UnitPowerMax, UnitPowerType
local UnitMana, UnitManaMax = UnitMana, UnitManaMax
local UnitIsConnected, UnitIsDeadOrGhost, UnitIsGhost, UnitIsAFK = UnitIsConnected, UnitIsDeadOrGhost, UnitIsGhost, UnitIsAFK
local UnitName, UnitIsUnit, UnitExists, UnitCanAttack, UnitIsDead = UnitName, UnitIsUnit, UnitExists, UnitCanAttack, UnitIsDead
local UnitThreatSituation, UnitDetailedThreatSituation, GetThreatStatusColor, GetRaidTargetIndex =
    UnitThreatSituation, UnitDetailedThreatSituation, GetThreatStatusColor, GetRaidTargetIndex
local sin, cos, atan2, GetTime = math.sin, math.cos, math.atan2, GetTime

local WHITE = "Interface\\Buttons\\WHITE8X8"
local RANGE_ARROW = "Interface\\AddOns\\ForeverUI\\Art\\GroupFrames\\RangeArrow"
local ROLE_TEXTURE = "Interface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES"
local ROLE_COORDS = { TANK = { 0, 19 / 64, 22 / 64, 41 / 64 }, HEALER = { 20 / 64, 39 / 64, 1 / 64, 20 / 64 },
    DAMAGER = { 20 / 64, 39 / 64, 22 / 64, 41 / 64 } }
local RAID_ICONS = "Interface\\TargetingFrame\\UI-RaidTargetingIcons"
local POWER_TOKENS = { [0] = "MANA", [1] = "RAGE", [2] = "FOCUS", [3] = "ENERGY", [4] = "HAPPINESS", [6] = "RUNIC_POWER" }
local POWER_KEYS = { MANA = "rfPowerColorMana", RAGE = "rfPowerColorRage", ENERGY = "rfPowerColorEnergy",
    RUNIC_POWER = "rfPowerColorRunic" }
local POWER_FALLBACK = { MANA = { 0, 0, 1 }, RAGE = { 1, 0, 0 }, FOCUS = { 1, 0.5, 0.25 }, ENERGY = { 1, 1, 0 },
    HAPPINESS = { 0, 1, 1 }, RUNIC_POWER = { 0, 0.82, 1 } }
GF.MANA_CLASSES = { PRIEST = true, MAGE = true, WARLOCK = true, DRUID = true, SHAMAN = true, PALADIN = true, HUNTER = true }
GF.STATUS = { offline = L("Не в сети", "Offline"), dead = L("Мёртв", "Dead"), ghost = L("Призрак", "Ghost"),
    afk = L("АФК", "AFK"), res = L("Воскрешение", "Resurrecting") }
local PET_COLOR, DARK, GREY = { 0.3, 0.75, 0.35 }, { 0.16, 0.16, 0.18 }, { 0.32, 0.32, 0.32 }

local function shown(region, on)
    on = on and true or false
    if region.vis == on then return end
    region.vis = on
    if on then region:Show() else region:Hide() end
end
GF.Shown = shown

---------------------------------------------------------------------------------------------------
-- Pure helpers (tests)
---------------------------------------------------------------------------------------------------
-- Value and max of the health bar. An offline member (the client reports 1/1) and the dead read as empty.
function GF.HealthValues(cur, most, connected, dead)
    most = tonumber(most) or 0
    if most <= 0 then return 0, 1 end
    if not connected or dead then return 0, most end
    cur = tonumber(cur) or 0
    if cur > most then cur = most elseif cur < 0 then cur = 0 end
    return cur, most
end

-- Bar colour by mode: class, custom, dark (the lost part carries the class colour), gradient (green to red).
function GF.HealthColor(mode, class, pct, s, isPet)
    if mode == "custom" then
        local c = s.gfHealthCustom or GF.DEFAULTS.gfHealthCustom
        return c[1], c[2], c[3]
    elseif mode == "dark" then
        return DARK[1], DARK[2], DARK[3]
    elseif mode == "gradient" then
        pct = pct < 0 and 0 or pct > 1 and 1 or pct
        if pct > 0.5 then return (1 - pct) * 2, 1, 0 end
        return 1, pct * 2, 0
    end
    local c = not isPet and class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c then return c.r, c.g, c.b end
    return PET_COLOR[1], PET_COLOR[2], PET_COLOR[3]
end

function GF.StatusText(connected, dead, ghost, afk, s, res)
    if not s.gfStatusText then return nil end
    if not connected then return GF.STATUS.offline end
    if (dead or ghost) and res then return GF.STATUS.res end
    if ghost then return GF.STATUS.ghost end
    if dead then return GF.STATUS.dead end
    if afk and s.rfAfk ~= false then return GF.STATUS.afk end
    return nil
end

local function round(n, decimals)
    local mult = decimals and decimals > 0 and (10 ^ decimals) or 1
    local v = n * mult
    v = v >= 0 and floor(v + 0.5) or ceil(v - 0.5)
    v = v / mult
    return v == 0 and 0 or v
end

function GF.ShortNumber(n)
    n = tonumber(n) or 0
    local a = abs(n)
    if a >= 1000000000 then return round(n / 1000000000, 2) .. "B"
    elseif a >= 1000000 then return round(n / 1000000, 2) .. "M"
    elseif a >= 1000 then return round(n / 1000, 1) .. "K"
    else return tostring(round(n)) end
end

local function formatHealthPart(kind, cur, most, absorb, hideFull)
    if not kind or kind == "none" then return "" end
    if kind == "effective" or kind == "effective_short" or kind == "effective_percent"
        or kind == "effective_percent_no_sign" then
        if hideFull and (cur == 0 or cur == most) and absorb == 0 then return "" end
        local eff = cur + absorb
        if kind == "effective" then return tostring(round(eff))
        elseif kind == "effective_short" then return GF.ShortNumber(eff)
        elseif kind == "effective_percent" then return round(eff / most * 100) .. "%"
        else return tostring(round(eff / most * 100)) end
    end
    if kind == "deficit" or kind == "deficit_short" or kind == "deficit_percent"
        or kind == "deficit_percent_no_sign" then
        local diff = cur - most
        if diff >= 0 or (hideFull and cur == 0) then return "" end
        if kind == "deficit" then
            local v = round(diff)
            return v == 0 and "" or tostring(v)
        elseif kind == "deficit_short" then
            return round(diff) == 0 and "" or GF.ShortNumber(diff)
        else
            local pct = round(diff / most * 100)
            if pct == 0 then return "" end
            return kind == "deficit_percent" and (pct .. "%") or tostring(pct)
        end
    end
    if hideFull and (cur == 0 or cur == most) then return "" end
    if kind == "health" then return tostring(round(cur))
    elseif kind == "health_short" then return GF.ShortNumber(cur)
    elseif kind == "health_percent" then return round(cur / most * 100) .. "%"
    elseif kind == "health_percent_no_sign" then return tostring(round(cur / most * 100)) end
    return ""
end

local function formatShieldPart(kind, most, absorb)
    if not kind or kind == "none" or absorb <= 0 then return "" end
    if kind == "shields" then return "|cff40ff40+" .. round(absorb) .. "|r"
    elseif kind == "shields_short" then return "|cff40ff40+" .. GF.ShortNumber(absorb) .. "|r"
    elseif kind == "shields_percent" then return "|cff40ff40+" .. round(absorb / most * 100) .. "%|r"
    elseif kind == "shields_percent_no_sign" then return "|cff40ff40+" .. round(absorb / most * 100) .. "|r" end
    return ""
end

function GF.FormatHealthText(cur, most, absorb, s)
    most = tonumber(most) or 0
    if most <= 0 then most = 1 end
    cur = tonumber(cur) or 0
    absorb = tonumber(absorb) or 0
    local hideFull = s.gfHealthTextHideFull and true or false
    local p1 = formatHealthPart(s.gfHealthTextFormat or "health_percent", cur, most, absorb, hideFull)
    local p2 = formatHealthPart(s.gfHealthTextFormat2, cur, most, absorb, hideFull)
    local sh = formatShieldPart(s.gfHealthTextShields, most, absorb)
    local out = p1
    if p1 ~= "" and p2 ~= "" then
        out = p1 .. (s.gfHealthTextSep or " ") .. p2
    elseif p2 ~= "" then
        out = p2
    end
    if sh ~= "" then out = out .. sh end
    return out
end

-- The first `letters` letters of a UTF-8 name (0 or nil: all).
function GF.CutName(name, letters)
    letters = tonumber(letters) or 0
    if not name or letters <= 0 then return name end
    local count, i, len = 0, 1, #name
    while i <= len do
        count = count + 1
        if count > letters then return name:sub(1, i - 1) end
        local c = name:byte(i)
        i = i + (c >= 240 and 4 or c >= 224 and 3 or c >= 192 and 2 or 1)
    end
    return name
end

-- Power colour from the rfPower* keys (the old module's "light", "custom" and "client" modes).
function GF.PowerColor(s, token, r, g, b)
    local mode = s.rfPowerColorMode
    if mode == "client" then return r, g, b end
    if mode == "custom" then
        local c = s[POWER_KEYS[token] or ""]
        if type(c) == "table" then return c[1], c[2], c[3] end
    end
    if token == "MANA" then r, g, b = 0.05, 0.55, 1 end
    local k = min(1, max(0, (tonumber(s.rfPowerLighten) or 0) / 100))
    return r + (1 - r) * k, g + (1 - g) * k, b + (1 - b) * k
end

-- Incoming heals on a unit: combine UnitGetIncomingHeals and LibHealComm-4.0 (casts + 3s HoT window)
-- without double-counting, so local/raid casts appear immediately even if server prediction lags.
function GF.IncomingHeal(unit, guid)
    local apiMine, apiOther = 0, 0
    if UnitGetIncomingHeals then
        local total = UnitGetIncomingHeals(unit) or 0
        if total > 0 then
            apiMine = UnitGetIncomingHeals(unit, "player") or 0
            if apiMine < 0 then apiMine = 0 elseif apiMine > total then apiMine = total end
            apiOther = total - apiMine
        end
    end
    local libMine, libOther = 0, 0
    local lib = GF.healComm
    if lib and guid then
        local casted = lib.CASTED_HEALS or ((lib.DIRECT_HEALS or 1) + (lib.CHANNEL_HEALS or 2))
        local hot = lib.OVERTIME_AND_BOMB_HEALS or lib.HOT_HEALS or 4
        local horizon = (GetTime and GetTime() or 0) + 3
        local playerGUID = UnitGUID and UnitGUID("player")
        if playerGUID and lib.GetOthersHealAmount then
            libMine = (lib:GetHealAmount(guid, casted, nil, playerGUID) or 0)
                + (lib:GetHealAmount(guid, hot, horizon, playerGUID) or 0)
            libOther = (lib:GetOthersHealAmount(guid, casted, nil) or 0)
                + (lib:GetOthersHealAmount(guid, hot, horizon) or 0)
        else
            libOther = (lib:GetHealAmount(guid, casted, nil) or 0)
                + (lib:GetHealAmount(guid, hot, horizon) or 0)
        end
        local mod = lib.GetHealModifier and (lib:GetHealModifier(guid) or 1) or 1
        if mod ~= 1 then libMine, libOther = libMine * mod, libOther * mod end
    end
    local mine = apiMine > libMine and apiMine or libMine
    local other = apiOther > libOther and apiOther or libOther
    return mine + other, mine, other
end

function GF.IncomingRes(unit, name)
    if UnitHasIncomingResurrection and unit and UnitHasIncomingResurrection(unit) then return true end
    local lib = GF.resComm
    if lib and name and lib.IsUnitBeingRessed then
        return lib:IsUnitBeingRessed(name) and true or false
    end
    return false
end

---------------------------------------------------------------------------------------------------
-- Building (once per button) and styling (after a settings change)
---------------------------------------------------------------------------------------------------
local function edges(parent)
    local e = {}
    for i = 1, 4 do
        local t = parent:CreateTexture(nil, "OVERLAY")
        t:SetTexture(WHITE)
        t:Hide()
        e[i] = t
    end
    return e
end

-- Four lines around a frame: out = 1 just outside it, out = 0 just inside.
function GF.PlaceEdges(e, frame, out, size)
    local inner = out - size
    e[1]:ClearAllPoints()
    e[1]:SetPoint("TOPLEFT", frame, "TOPLEFT", -out, out)
    e[1]:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", out, -inner)
    e[2]:ClearAllPoints()
    e[2]:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", -out, inner)
    e[2]:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", out, -out)
    e[3]:ClearAllPoints()
    e[3]:SetPoint("TOPLEFT", frame, "TOPLEFT", -out, out)
    e[3]:SetPoint("BOTTOMRIGHT", frame, "BOTTOMLEFT", -inner, -out)
    e[4]:ClearAllPoints()
    e[4]:SetPoint("TOPLEFT", frame, "TOPRIGHT", inner, out)
    e[4]:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", out, -out)
end

local function paintEdges(e, on, r, g, b, a)
    for i = 1, 4 do
        if on then e[i]:SetVertexColor(r, g, b, a or 1) end
        shown(e[i], on)
    end
end
GF.PaintEdges = paintEdges

function GF.BuildButton(b)
    local level = b:GetFrameLevel()
    b.back = b:CreateTexture(nil, "BACKGROUND")
    b.back:SetAllPoints(b)
    local health = CreateFrame("StatusBar", nil, b)
    health:EnableMouse(false)
    health:SetFrameLevel(level + 1)
    health:SetMinMaxValues(0, 1)
    health:SetValue(0)
    b.health = health
    b.loss = health:CreateTexture(nil, "BACKGROUND")
    b.loss:SetAllPoints(health)
    b.loss:SetTexture(WHITE)
    b.heal = health:CreateTexture(nil, "ARTWORK")
    b.heal:Hide()
    b.healOther = health:CreateTexture(nil, "ARTWORK")
    b.healOther:Hide()
    b.absorb = health:CreateTexture(nil, "ARTWORK")
    b.absorb:SetTexture(WHITE)
    b.absorb:Hide()
    b.hoverFill = health:CreateTexture(nil, "OVERLAY")
    b.hoverFill:SetAllPoints(health)
    b.hoverFill:SetTexture(WHITE)
    b.hoverFill:Hide()
    local power = CreateFrame("StatusBar", nil, b)
    power:EnableMouse(false)
    power:SetFrameLevel(level + 1)
    power:SetMinMaxValues(0, 1)
    b.power = power
    b.powerBack = power:CreateTexture(nil, "BACKGROUND")
    b.powerBack:SetAllPoints(power)
    b.powerBack:SetTexture(WHITE)
    local over = CreateFrame("Frame", nil, b)
    over:EnableMouse(false)
    over:SetAllPoints(b)
    over:SetFrameLevel(level + 8)
    b.over = over
    b.divider = over:CreateTexture(nil, "ARTWORK")
    b.divider:SetTexture(WHITE)
    b.divider:Hide()
    b.aggro, b.target, b.hoverEdge = edges(over), edges(over), edges(over)
    local bar = CreateFrame("StatusBar", nil, over)
    bar:EnableMouse(false)
    bar:SetMinMaxValues(0, 100)
    bar:SetValue(0)
    bar:SetStatusBarTexture(WHITE)
    bar:Hide()
    b.aggroBarBorder = bar:CreateTexture(nil, "BACKGROUND")
    b.aggroBarBorder:SetTexture(WHITE)
    b.aggroBarBorder:SetVertexColor(0, 0, 0, 0.95)
    b.aggroBarBorder:SetPoint("TOPLEFT", bar, "TOPLEFT", -1, 1)
    b.aggroBarBorder:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 1, -1)
    b.aggroBarBack = bar:CreateTexture(nil, "BORDER")
    b.aggroBarBack:SetAllPoints(bar)
    b.aggroBarBack:SetTexture(WHITE)
    b.aggroBarBack:SetVertexColor(0.08, 0.08, 0.09, 0.9)
    b.aggroBar = bar
    local blink = CreateFrame("Frame", nil, over)
    blink:EnableMouse(false)
    blink:Hide()
    b.aggroBlinkBorder = blink:CreateTexture(nil, "BACKGROUND")
    b.aggroBlinkBorder:SetTexture(WHITE)
    b.aggroBlinkBorder:SetVertexColor(0, 0, 0, 1)
    b.aggroBlinkBorder:SetPoint("TOPLEFT", blink, "TOPLEFT", -1, 1)
    b.aggroBlinkBorder:SetPoint("BOTTOMRIGHT", blink, "BOTTOMRIGHT", 1, -1)
    b.aggroBlinkFill = blink:CreateTexture(nil, "ARTWORK")
    b.aggroBlinkFill:SetAllPoints(blink)
    b.aggroBlinkFill:SetTexture(WHITE)
    b.aggroBlink = blink
    b.nameText = over:CreateFontString(nil, "OVERLAY")
    b.nameText:SetJustifyH("LEFT")
    b.statusText = over:CreateFontString(nil, "OVERLAY")
    b.statusText:SetJustifyH("CENTER")
    b.statusText:Hide()
    b.healthText = over:CreateFontString(nil, "OVERLAY")
    b.healthText:SetJustifyH("CENTER")
    b.healthText:SetJustifyV("MIDDLE")
    b.healthText:Hide()
    b.raidIcon = over:CreateTexture(nil, "OVERLAY")
    b.raidIcon:SetTexture(RAID_ICONS)
    b.raidIcon:Hide()
    b.roleIcon = over:CreateTexture(nil, "OVERLAY")
    b.roleIcon:SetTexture(ROLE_TEXTURE)
    b.roleIcon:Hide()
    b.leader = over:CreateTexture(nil, "OVERLAY")
    b.leader:Hide()
    b.ready = over:CreateTexture(nil, "OVERLAY")
    b.ready:Hide()
    local drink = CreateFrame("Frame", nil, over)
    drink:EnableMouse(false)
    drink:Hide()
    b.drink = drink
    b.drinkBack = drink:CreateTexture(nil, "BACKGROUND")
    b.drinkBack:SetAllPoints(drink)
    b.drinkBack:SetTexture(WHITE)
    b.drinkBack:SetGradientAlpha("HORIZONTAL", 0, 0, 0, 0.75, 0, 0, 0, 0)
    b.drinkText = drink:CreateFontString(nil, "OVERLAY")
    b.drinkText:SetPoint("LEFT", drink, "LEFT", 2, 0)
    -- Dispel gradient and type icons, the two aura stacks (GroupFramesAuras.lua, GroupFramesStacks.lua).
    GF.Auras.Build(b)
    GF.Stacks.Build(b)
end

local function badgeSpot(b, region, prefix, s, fallback)
    local size = tonumber(s[prefix .. "Size"]) or fallback
    local point = s[prefix .. "Anchor"] or "CENTER"
    region:SetWidth(size)
    region:SetHeight(size)
    region:ClearAllPoints()
    region:SetPoint(point, b.health, point, tonumber(s[prefix .. "X"]) or 0, tonumber(s[prefix .. "Y"]) or 0)
end

-- Every cache of the button is cleared: the next pass draws everything again from the settings.
local CACHES = { "hMax", "hCur", "hr", "hg", "hb", "lr", "lg", "lb", "healW", "absorbW", "absorbX", "powerOn",
    "pMax", "pCur", "pr", "pg", "pb", "nameRaw", "nameShown", "nameLeft", "nameTop", "nameW", "nameH",
    "nr", "ng", "nb", "statusShown", "offline", "threat",
    "threatPct", "threatMode", "threatBlink",
    "htCur", "htMax", "htAbs", "htText", "htShown", "htr", "htg", "htb", "absTotal",
    "la", "targeted", "raidIndex", "role", "leaderShown", "leaderX", "leaderY", "readyShown", "drinkShown", "drinkPct",
    "inRange", "connected", "dead" }

function GF.LayoutNameRow(b, s)
    if not b.nameText then return end
    local size = tonumber(s.gfNameSize) or 10
    local hasTopBar = s.gfAggro == "bar" or s.gfAggro == "bar+border"
    local nameTop = hasTopBar and -5 or -2
    local nameH = size + 2
    local barW = b.barW or max(1, (tonumber(s.gfWidth) or 90) - 2)
    local nameLeft = 2
    local roleShown = b.roleIcon and (b.roleIcon.vis == true or (b.preview and b.roleIcon:IsShown()))
    if roleShown and (s.gfRoleAnchor or "TOPLEFT") == "TOPLEFT" then
        local rx = tonumber(s.gfRoleX)
        local ry = tonumber(s.gfRoleY)
        rx = rx ~= nil and rx or 2
        ry = ry ~= nil and ry or -5
        if rx >= -4 and rx <= 16 and ry >= -14 and ry <= 4 then
            local roleSize = tonumber(s.gfRoleSize) or 11
            nameLeft = max(2, rx + roleSize + 2)
        end
    end
    local rightPad = 2
    local indW = b.indStack and b.indStack.width or 0
    local conf = b.indStack and b.indStack.conf
    local topStack = conf and conf.anchor and conf.anchor:find("^TOP") ~= nil
    if indW > 0 and topStack then rightPad = rightPad + indW + 2 end
    local leaderInline = (s.gfLeaderAnchor or "NAME") == "NAME"
    local leaderShown = b.leader and (b.leader.vis == true or (b.preview and b.leader:IsShown()))
    local leaderSize = tonumber(s.gfLeaderSize) or 10
    local leaderX = tonumber(s.gfLeaderX)
    leaderX = leaderX ~= nil and leaderX or 2
    local leaderY = tonumber(s.gfLeaderY)
    leaderY = leaderY ~= nil and leaderY or 0
    if leaderInline and leaderShown then
        rightPad = rightPad + leaderSize + max(0, leaderX)
    end
    local availW = max(1, barW - nameLeft - rightPad)
    if b.nameLeft ~= nameLeft or b.nameTop ~= nameTop then
        b.nameLeft, b.nameTop = nameLeft, nameTop
        b.nameText:ClearAllPoints()
        b.nameText:SetPoint("TOPLEFT", b.health, "TOPLEFT", nameLeft, nameTop)
    end
    if b.nameW ~= availW then
        b.nameW = availW
        b.nameText:SetWidth(availW)
    end
    if b.nameH ~= nameH then
        b.nameH = nameH
        b.nameText:SetHeight(nameH)
    end
    if leaderInline and leaderShown then
        local textW = min(availW, b.nameText.GetStringWidth and (b.nameText:GetStringWidth() or 0) or 0)
        local lx = floor(nameLeft + textW + leaderX + 0.5)
        local ly = floor(nameTop - nameH / 2 + leaderY + 0.5)
        if b.leaderX ~= lx or b.leaderY ~= ly then
            b.leaderX, b.leaderY = lx, ly
            b.leader:ClearAllPoints()
            b.leader:SetPoint("LEFT", b.health, "TOPLEFT", lx, ly)
        end
    end
end

function GF.StyleButton(b, s)
    for i = 1, #CACHES do b[CACHES[i]] = nil end
    if GF.ClearThreatBlink then GF.ClearThreatBlink(b) end
    local media = ui.MediaPath
    local healthTexture = media and media("statusbar", s.rfHealthTexture, true) or Suite.art.bar
    local powerTexture = media and media("statusbar", s.rfPowerTexture, true) or Suite.art.bar
    b.health:SetStatusBarTexture(healthTexture)
    b.fill = b.health:GetStatusBarTexture()
    b.power:SetStatusBarTexture(powerTexture)
    local bg = s.rfBackgroundColor or { 0.07, 0.07, 0.08, 0.9 }
    b.back:SetTexture(s.rfBackgroundForever and Suite.art.raidBackground or WHITE)
    b.back:SetVertexColor(bg[1], bg[2], bg[3], bg[4] or 1)
    local pb = s.rfPowerBackColor or { 0.03, 0.06, 0.14, 0.85 }
    b.powerBack:SetVertexColor(pb[1], pb[2], pb[3], pb[4] or 1)
    shown(b.powerBack, s.rfPowerBack and true or false)
    local dc = s.rfPowerDividerColor or { 0, 0, 0, 0.9 }
    b.divider:SetVertexColor(dc[1], dc[2], dc[3], dc[4] or 1)
    -- Incoming heal (mine / others) and absorb: anchored to b.health at fillW in GF.DrawHeal.
    b.heal:SetTexture(healthTexture)
    b.heal:SetVertexColor(0.15, 0.95, 0.35, 0.65)
    b.healOther:SetTexture(healthTexture)
    b.healOther:SetVertexColor(0.25, 0.72, 0.42, 0.45)
    b.absorb:SetVertexColor(1, 1, 1, 0.45)
    b.healX, b.healOtherX, b.absorbX = nil, nil, nil
    b.barW = max(1, (tonumber(s.gfWidth) or 90) - 2)
    -- Name: top left, one line, as wide as the frame (pushed down slightly when top threat bar is active).
    local size = tonumber(s.gfNameSize) or 10
    b.nameText:SetFont(Suite.art.font, size, "OUTLINE")
    b.aggroBar:ClearAllPoints()
    b.aggroBar:SetPoint("TOPLEFT", b.health, "TOPLEFT", 1, -1)
    b.aggroBar:SetWidth(min(24, max(12, b.barW - 4)))
    b.aggroBar:SetHeight(3)
    b.aggroBlink:ClearAllPoints()
    b.aggroBlink:SetPoint("TOPLEFT", b.health, "TOPLEFT", 1, -1)
    b.aggroBlink:SetWidth(9)
    b.aggroBlink:SetHeight(9)
    b.statusText:SetFont(Suite.art.font, max(7, size - 1), "OUTLINE")
    b.statusText:ClearAllPoints()
    b.statusText:SetPoint("CENTER", b.health, "CENTER", 0, -3)
    b.statusText:SetTextColor(0.85, 0.85, 0.85)
    b.statusResColor = nil
    local htSize = tonumber(s.gfHealthTextSize) or 9
    b.healthText:SetFont(Suite.art.font, htSize, "OUTLINE")
    local htAnchor = s.gfHealthTextAnchor or "CENTER"
    b.healthText:SetJustifyH(htAnchor:find("LEFT") and "LEFT" or htAnchor:find("RIGHT") and "RIGHT" or "CENTER")
    b.healthText:SetJustifyV("MIDDLE")
    b.healthText:ClearAllPoints()
    local htX, htY = tonumber(s.gfHealthTextX), tonumber(s.gfHealthTextY)
    b.healthText:SetPoint(htAnchor, b.health, htAnchor, htX ~= nil and htX or 0, htY ~= nil and htY or 0)
    if not s.gfHealthText then shown(b.healthText, false) end
    badgeSpot(b, b.raidIcon, "gfRaidIcon", s, 10)
    badgeSpot(b, b.roleIcon, "gfRole", s, 11)
    if (s.gfLeaderAnchor or "NAME") == "NAME" then
        local lSize = tonumber(s.gfLeaderSize) or 10
        b.leader:SetWidth(lSize)
        b.leader:SetHeight(lSize)
    else
        badgeSpot(b, b.leader, "gfLeader", s, 10)
    end
    badgeSpot(b, b.ready, "rfReady", s, 16)
    GF.LayoutNameRow(b, s)
    -- Drinking label (rfDrink* keys of the old module).
    local drinkSize = max(6, floor(9 * (tonumber(s.rfDrinkScale) or 1) + 0.5))
    b.drinkText:SetFont(Suite.art.font, drinkSize, "OUTLINE")
    b.drinkText:SetTextColor(0.55, 0.8, 1)
    b.drink:SetHeight(drinkSize + 4)
    b.drink:ClearAllPoints()
    local point = s.rfDrinkAnchor or "BOTTOMLEFT"
    b.drink:SetPoint(point, b.health, point, tonumber(s.rfDrinkX) or 0, tonumber(s.rfDrinkY) or 0)
    -- Lines: target outside, threat inside, hover inside.
    GF.PlaceEdges(b.target, b, 1, 1)
    GF.PlaceEdges(b.aggro, b, 0, 1)
    GF.PlaceEdges(b.hoverEdge, b, 0, 1)
    local hc = s.rfHoverColor or { 1, 1, 1, 0.85 }
    b.hoverFill:SetVertexColor(hc[1], hc[2], hc[3], (hc[4] or 1) * 0.25)
    b.readyAlpha = nil
    GF.LayoutBars(b, s)
    GF.Auras.Style(b, s)
    if b.hovered then GF.SetHover(b, true) end
end

-- Health above, power at the bottom (rfPowerHeight, 0 = 4 px; rfPowerGap). Click-through children only.
function GF.LayoutBars(b, s)
    local height = tonumber(s.rfPowerHeight) or 0
    if height <= 0 then height = 4 end
    local gap = tonumber(s.rfPowerGap) or 0
    local on = b.powerOn and true or false
    b.power:ClearAllPoints()
    b.power:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 1, 1)
    b.power:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 1)
    b.power:SetHeight(height)
    shown(b.power, on)
    b.health:ClearAllPoints()
    b.health:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1)
    b.health:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, on and (1 + height + gap) or 1)
    b.divider:ClearAllPoints()
    b.divider:SetPoint("BOTTOMLEFT", b.power, "TOPLEFT", 0, 0)
    b.divider:SetPoint("BOTTOMRIGHT", b.power, "TOPRIGHT", 0, 0)
    b.divider:SetHeight(max(1, gap))
    shown(b.divider, on and s.rfPowerDivider and true or false)
end

---------------------------------------------------------------------------------------------------
-- Draws (one pass per frame, GF.Update)
---------------------------------------------------------------------------------------------------
function GF.DrawHealth(b, s)
    local unit = b.disp
    -- Pets have no connection state of their own (their owner's button shows it).
    local connected = (b.isPet or not UnitIsConnected or UnitIsConnected(b.unit)) and true or false
    local dead = UnitIsDeadOrGhost and UnitIsDeadOrGhost(unit) and true or false
    -- The status text is drawn again only when one of the two changed (not on every health tick).
    if connected ~= b.connected or dead ~= b.dead then
        b.connected, b.dead = connected, dead
        b.dS = true
    end
    local cur, most = GF.HealthValues(UnitHealth(unit), UnitHealthMax(unit), connected, dead)
    if b.hMax ~= most then
        b.hMax = most
        b.health:SetMinMaxValues(0, most)
    end
    if b.hCur ~= cur then
        b.hCur = cur
        b.health:SetValue(cur)
    end
    local mode = s.gfHealthColor
    local class = b.class
    local r, g, bl = GF.HealthColor(mode, class, cur / most, s, b.isPet)
    if b.hr ~= r or b.hg ~= g or b.hb ~= bl then
        b.hr, b.hg, b.hb = r, g, bl
        b.health:SetStatusBarColor(r, g, bl)
    end
    -- The lost part: own colour; class colour in the dark mode; grey while offline.
    local lr, lg, lb, la
    if not connected then
        lr, lg, lb, la = GREY[1], GREY[2], GREY[3], 0.9
    elseif mode == "dark" then
        lr, lg, lb = GF.HealthColor("class", class, 1, s, b.isPet)
        lr, lg, lb, la = lr * 0.7, lg * 0.7, lb * 0.7, 0.9
    else
        local c = s.gfLossColor or GF.DEFAULTS.gfLossColor
        lr, lg, lb, la = c[1], c[2], c[3], c[4] or 1
    end
    if b.lr ~= lr or b.lg ~= lg or b.lb ~= lb or b.la ~= la then
        b.lr, b.lg, b.lb, b.la = lr, lg, lb, la
        b.loss:SetVertexColor(lr, lg, lb, la)
    end
    GF.DrawHealthText(b, s)
end

function GF.DrawHealthText(b, s)
    if not s.gfHealthText or not b.connected or b.dead then
        if b.htShown ~= false then
            b.htShown = false
            shown(b.healthText, false)
        end
        return
    end
    local mode = s.gfHealthTextColor
    local r, g, bl = 1, 1, 1
    if mode == "class" then
        local c = not b.isPet and b.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[b.class]
        if c then r, g, bl = c.r, c.g, c.b end
    elseif mode == "custom" then
        local c = s.gfHealthTextCustom or GF.DEFAULTS.gfHealthTextCustom
        r, g, bl = c[1], c[2], c[3]
    end
    if b.htr ~= r or b.htg ~= g or b.htb ~= bl then
        b.htr, b.htg, b.htb = r, g, bl
        b.healthText:SetTextColor(r, g, bl)
    end
    local cur, most, absorb = b.hCur or 0, b.hMax or 1, b.absTotal or 0
    if cur == b.htCur and most == b.htMax and absorb == b.htAbs and b.htShown ~= nil then return end
    b.htCur, b.htMax, b.htAbs = cur, most, absorb
    local text = GF.FormatHealthText(cur, most, absorb, s)
    local show = text ~= ""
    if show and text ~= b.htText then
        b.htText = text
        b.healthText:SetText(text)
    end
    if show ~= b.htShown then
        b.htShown = show
        shown(b.healthText, show)
    end
end

-- Incoming heal (mine / others) and absorb after the fill, anchored to b.health (in 3.3.5a b.fill stays
-- at its old right edge when SetValue(0) hides it) and cut at 100% health.
local function placeSegment(b, region, x, w, xKey, wKey)
    if w < 1 then
        if b[wKey] ~= 0 then
            b[wKey] = 0
            shown(region, false)
        end
        return
    end
    if b[xKey] ~= x then
        b[xKey] = x
        region:ClearAllPoints()
        region:SetPoint("TOPLEFT", b.health, "TOPLEFT", x, 0)
        region:SetPoint("BOTTOMLEFT", b.health, "BOTTOMLEFT", x, 0)
    end
    if b[wKey] ~= w then
        b[wKey] = w
        region:SetWidth(w)
    end
    shown(region, true)
end

function GF.DrawHeal(b, s)
    -- No heal source and no absorb API on this client: nothing to draw, ever (GF.healSource, set by GF.Apply).
    if not GF.healSource and not UnitGetTotalAbsorbs then return end
    if b.dead or b.connected == false then
        b.absTotal = 0
        placeSegment(b, b.heal, 0, 0, "healX", "healW")
        placeSegment(b, b.healOther, 0, 0, "healOtherX", "healOtherW")
        placeSegment(b, b.absorb, 0, 0, "absorbX", "absorbW")
        return
    end
    local cur, most = b.hCur or 0, b.hMax or 1
    local missing = most - cur
    local rawAbsorb = UnitGetTotalAbsorbs and (UnitGetTotalAbsorbs(b.disp) or 0) or 0
    if rawAbsorb ~= b.absTotal then
        b.absTotal = rawAbsorb
        if s.gfHealthText then GF.DrawHealthText(b, s) end
    end
    local mine, other, absorb = 0, 0, 0
    if missing > 0 and s.gfHealPrediction then
        local _, rawMine, rawOther = GF.IncomingHeal(b.disp, b.guid)
        mine = min(missing, rawMine or 0)
        other = min(missing - mine, rawOther or 0)
    end
    if missing > mine + other and s.gfAbsorb and rawAbsorb > 0 then
        absorb = min(missing - mine - other, rawAbsorb)
    end
    local barW = b.barW or 1
    local fillW = min(barW, max(0, floor(cur / most * barW + 0.5)))
    local freeW = barW - fillW
    local myW = mine > 0 and min(freeW, floor(mine / most * barW + 0.5)) or 0
    local otherW = other > 0 and min(freeW - myW, floor(other / most * barW + 0.5)) or 0
    local absorbW = absorb > 0 and min(freeW - myW - otherW, floor(absorb / most * barW + 0.5)) or 0
    placeSegment(b, b.heal, fillW, myW, "healX", "healW")
    placeSegment(b, b.healOther, fillW + myW, otherW, "healOtherX", "healOtherW")
    placeSegment(b, b.absorb, fillW + myW + otherW, absorbW, "absorbX", "absorbW")
end

-- Power type: whether the bar shows (gfPower, gfPowerManaOnly: classes with mana) and its colour.
function GF.DrawPowerType(b, s)
    local unit = b.disp
    local index, token = UnitPowerType(unit)
    token = token or POWER_TOKENS[index or 0]
    local on = s.gfPower and true or false
    if on and s.gfPowerManaOnly then
        if b.isPet or b.inVehicle then
            on = index == 0
        else
            on = GF.MANA_CLASSES[b.class] or false
        end
    end
    if on ~= b.powerOn then
        b.powerOn = on
        GF.LayoutBars(b, s)
    end
    if not on then return end
    local c = PowerBarColor and PowerBarColor[token]
    local r, g, bl
    if c and c.r then
        r, g, bl = c.r, c.g, c.b
    else
        c = POWER_FALLBACK[token] or POWER_FALLBACK.MANA
        r, g, bl = c[1], c[2], c[3]
    end
    r, g, bl = GF.PowerColor(s, token, r, g, bl)
    if b.pr ~= r or b.pg ~= g or b.pb ~= bl then
        b.pr, b.pg, b.pb = r, g, bl
        b.power:SetStatusBarColor(r, g, bl)
    end
end

function GF.DrawPower(b)
    if not b.powerOn then return end
    local unit = b.disp
    local most = UnitPowerMax(unit) or 0
    if most <= 0 then most = 1 end
    local cur = UnitPower(unit) or 0
    if b.pMax ~= most then
        b.pMax = most
        b.power:SetMinMaxValues(0, most)
    end
    if b.pCur ~= cur then
        b.pCur = cur
        b.power:SetValue(cur)
    end
end

function GF.DrawName(b, s)
    local name = UnitName(b.unit)   -- the owner's name, also in a vehicle
    if name ~= b.nameRaw then
        b.nameRaw = name
        local text = GF.CutName(name, s.gfNameMax) or ""
        if text ~= b.nameShown then
            b.nameShown = text
            b.nameText:SetText(text)
            GF.LayoutNameRow(b, s)
        end
    end
    local r, g, bl = 1, 1, 1
    if b.offline then
        r, g, bl = 0.55, 0.55, 0.55
    elseif s.gfNameColor ~= "white" and not b.isPet then
        local class = b.class
        local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
        if c then r, g, bl = c.r, c.g, c.b end
        -- A class coloured bar under a class coloured name: the name turns white.
        if s.gfHealthColor == "class" then r, g, bl = 1, 1, 1 end
    end
    if b.nr ~= r or b.ng ~= g or b.nb ~= bl then
        b.nr, b.ng, b.nb = r, g, bl
        b.nameText:SetTextColor(r, g, bl)
    end
end

function GF.DrawStatus(b, s)
    local unit = b.unit
    local connected = b.isPet or not UnitIsConnected or UnitIsConnected(unit) and true or false
    local dead = UnitIsDeadOrGhost and UnitIsDeadOrGhost(b.disp) and true or false
    if connected ~= b.connected or dead ~= b.dead then
        b.connected, b.dead = connected, dead
        GF.DrawHeal(b, s)
    end
    local ghost = UnitIsGhost and UnitIsGhost(unit) and true or false
    local afk = not b.isPet and UnitIsAFK and UnitIsAFK(unit) and true or false
    b.afkSeen = afk
    local res = (dead or ghost) and GF.IncomingRes(unit, b.nameRaw or UnitName(unit)) or false
    b.resSeen = res
    local text = GF.StatusText(connected, dead, ghost, afk, s, res)
    local isRes = text == GF.STATUS.res
    if isRes ~= b.statusResColor then
        b.statusResColor = isRes
        b.statusText:SetTextColor(isRes and 0.35 or 0.85, isRes and 1 or 0.85, isRes and 0.55 or 0.85)
    end
    if text ~= b.statusShown then
        b.statusShown = text
        if text then b.statusText:SetText(text) end
        shown(b.statusText, text ~= nil)
    end
    local offline = not connected
    if offline ~= b.offline then
        b.offline = offline
        GF.DrawName(b, s)
    end
end

-- Shared sleeping blink driver for threat bar / square (0 CPU when idle).
local blinkers, blinkN, blinkPos = {}, 0, {}
local threatBlinkDriver = CreateFrame("Frame")
threatBlinkDriver:Hide()
GF.threatBlinkDriver = threatBlinkDriver
threatBlinkDriver:SetScript("OnUpdate", function()
    local a = 0.3 + 0.7 * (0.5 + 0.5 * cos((GetTime and GetTime() or 0) * 8))
    for i = 1, blinkN do blinkers[i]:SetAlpha(a) end
end)

function GF.SetThreatBlink(widget, on)
    if not widget then return end
    local idx = blinkPos[widget]
    if on then
        if not idx then
            blinkN = blinkN + 1
            blinkers[blinkN] = widget
            blinkPos[widget] = blinkN
            if blinkN == 1 then threatBlinkDriver:Show() end
        end
    elseif idx then
        local last = blinkers[blinkN]
        blinkers[idx] = last
        if last then blinkPos[last] = idx end
        blinkers[blinkN] = nil
        blinkPos[widget] = nil
        blinkN = blinkN - 1
        widget:SetAlpha(1)
        if blinkN == 0 then threatBlinkDriver:Hide() end
    end
end

function GF.ClearThreatBlink(b)
    if not b then return end
    GF.SetThreatBlink(b.aggroBar, false)
    GF.SetThreatBlink(b.aggroBlink, false)
end

local THREAT_FALLBACK = { [1] = { 1, 1, 0.47 }, [2] = { 1, 0.6, 0 }, [3] = { 1, 0, 0 } }
function GF.ThreatColor(status)
    if GetThreatStatusColor then
        local r, g, bl = GetThreatStatusColor(status)
        if r then return r, g, bl end
    end
    local c = THREAT_FALLBACK[status] or THREAT_FALLBACK[3]
    return c[1], c[2], c[3]
end

function GF.ThreatMob()
    if not (UnitExists and UnitCanAttack) then return nil end
    for _, mob in ipairs({ "target", "targettarget", "focus" }) do
        if UnitExists(mob) and UnitCanAttack("player", mob) and not (UnitIsDead and UnitIsDead(mob)) then
            return mob
        end
    end
    return nil
end

function GF.ThreatInfo(unit, mob)
    local anyStatus = (unit and UnitThreatSituation and UnitThreatSituation(unit)) or 0
    local mobStatus, scaled
    if mob and unit and UnitDetailedThreatSituation then
        _, mobStatus, scaled = UnitDetailedThreatSituation(unit, mob)
    end
    local status = max(anyStatus, mobStatus or 0)
    if status < 1 then return 0, 0, false end
    local pct = (mobStatus and mobStatus >= 1 and type(scaled) == "number" and scaled > 0)
        and min(100, max(10, floor(scaled + 0.5))) or 100
    local blink = (status >= 2) or (not mob)
    return status, pct, blink
end

function GF.ApplyThreat(b, mode, status, pct, blink, preview)
    local showBar = status > 0 and (mode == "bar" or mode == "bar+border")
    local showBlink = status > 0 and mode == "blink"
    local showBorder = status > 0 and (mode == "border" or mode == "bar+border")
    local r, g, bl = 1, 0, 0
    if status > 0 then r, g, bl = GF.ThreatColor(status) end
    if showBar then
        b.aggroBar:SetStatusBarColor(r, g, bl)
        b.aggroBar:SetValue(pct)
    end
    shown(b.aggroBar, showBar)
    if showBlink then b.aggroBlinkFill:SetVertexColor(r, g, bl, 1) end
    shown(b.aggroBlink, showBlink)
    paintEdges(b.aggro, showBorder, r, g, bl, 1)
    if not preview then
        GF.SetThreatBlink(b.aggroBar, showBar and blink)
        GF.SetThreatBlink(b.aggroBlink, showBlink)
    end
end

function GF.DrawThreat(b, s)
    local mode = s.gfAggro or "bar"
    local status, pct, blink = 0, 0, false
    if mode ~= "off" then
        local mob = (mode == "bar" or mode == "bar+border") and GF.ThreatMob() or nil
        status, pct, blink = GF.ThreatInfo(b.disp, mob)
    end
    if status == b.threat and pct == b.threatPct and mode == b.threatMode and blink == b.threatBlink then return end
    b.threat, b.threatPct, b.threatMode, b.threatBlink = status, pct, mode, blink
    GF.ApplyThreat(b, mode, status, pct, blink, false)
end

function GF.DrawTarget(b, s)
    local on = s.gfTargetBorder and (UnitIsUnit(b.unit, "target") or (b.inVehicle and UnitIsUnit(b.disp, "target")))
        and true or false
    if on == b.targeted then return end
    b.targeted = on
    paintEdges(b.target, on, 1, 1, 1, 1)
end

function GF.DrawRaidIcon(b, s)
    local index = s.gfRaidIcon and GetRaidTargetIndex and GetRaidTargetIndex(b.disp) or 0
    if index == b.raidIndex then return end
    b.raidIndex = index
    if index and index > 0 then
        local col, row = (index - 1) % 4, floor((index - 1) / 4)
        b.raidIcon:SetTexCoord(col / 4, (col + 1) / 4, row / 4, (row + 1) / 4)
    end
    shown(b.raidIcon, index and index > 0)
end

-- Role icon sets (Art/Roles)
local ROLE_PATH = "Interface\\AddOns\\ForeverUI\\Art\\Roles\\"
local bigCoords = { TANK = { 0, 67 / 256, 67 / 256, 134 / 256 }, HEALER = { 67 / 256, 134 / 256, 0, 67 / 256 },
    DAMAGER = { 67 / 256, 134 / 256, 67 / 256, 134 / 256 } }
local smallCoords = { TANK = { 0, 19 / 64, 22 / 64, 41 / 64 }, HEALER = { 20 / 64, 39 / 64, 1 / 64, 20 / 64 },
    DAMAGER = { 20 / 64, 39 / 64, 22 / 64, 41 / 64 } }
GF.roleSets = {
    { "blizzard2", "Blizzard", sheet = "Blizzard2_ROLES", coords = bigCoords },
    { "blizzard", L("Blizzard (круглые)", "Blizzard (round)"), sheet = "Blizzard_ROLES", coords = smallCoords },
    { "blizzard3", "Blizzard 3", prefix = "Blizzard3_" },
    { "blizzard4", "Blizzard 4", prefix = "Blizzard4_" },
    { "ffxiv", "FFXIV", prefix = "FFXIV_" },
    { "miirgui", "MiirGui", prefix = "MiirGui_" },
    { "mattui", "MattUI", sheet = "MattUI_ROLES", coords = smallCoords },
    { "midui", "MidUI", sheet = "MidUI-Roles", coords = smallCoords },
}
local roleSetById = {}
for _, set in ipairs(GF.roleSets) do roleSetById[set[1]] = set end

function GF.SetRoleTexture(texture, role, setId)
    local set = roleSetById[setId] or GF.roleSets[1]
    if role ~= "TANK" and role ~= "HEALER" and role ~= "DAMAGER" then return false end
    if set.prefix then
        texture:SetTexture(ROLE_PATH .. set.prefix .. role)
        texture:SetTexCoord(0, 1, 0, 1)
    else
        local c = set.coords[role]
        texture:SetTexture(ROLE_PATH .. set.sheet)
        texture:SetTexCoord(c[1], c[2], c[3], c[4])
    end
    return true
end

function GF.DrinkLabel(style, pct)
    if style == "mana" and pct then return L("Пьёт", "Drinking") .. " " .. pct .. "%" end
    return L("Пьёт", "Drinking") .. " - - -"
end

GF.ranks = {}
GF.leaderTextures = { [2] = "Interface\\GroupFrame\\UI-Group-LeaderIcon",
    [1] = "Interface\\GroupFrame\\UI-Group-AssistantIcon" }
GF.readyCheck = { status = {} }
GF.READY_FADE = 1.5

local groupTokens = { "player" }
for i = 1, 4 do groupTokens[#groupTokens + 1] = "party" .. i end
for i = 1, 40 do groupTokens[#groupTokens + 1] = "raid" .. i end

function GF.PartyLeaderUnit()
    if GetPartyLeaderIndex then
        local index = tonumber(GetPartyLeaderIndex())
        if index and index > 0 then return "party" .. index end
        if IsPartyLeader and IsPartyLeader() then return "player" end
    end
    if UnitIsPartyLeader then
        for i = 1, 5 do
            local unit = groupTokens[i]
            if UnitExists(unit) and UnitIsPartyLeader(unit) then return unit end
        end
    end
end

function GF.ReadRanks()
    local ranks = GF.ranks
    for guid in pairs(ranks) do ranks[guid] = nil end
    local raid = GetNumRaidMembers and GetNumRaidMembers() or 0
    if raid > 0 and GetRaidRosterInfo then
        for i = 1, raid do
            local _, rank = GetRaidRosterInfo(i)
            local guid = UnitGUID("raid" .. i)
            if guid and type(rank) == "number" and rank > 0 then ranks[guid] = rank end
        end
        return
    end
    if (GetNumPartyMembers and GetNumPartyMembers() or 0) == 0 then return end
    local unit = GF.PartyLeaderUnit()
    local guid = unit and UnitExists(unit) and UnitGUID(unit)
    if guid then ranks[guid] = 2 end
end

function GF.ReadyStay()
    return tonumber(_G.DEFAULT_READY_CHECK_STAY_TIME) or 10
end

function GF.ReadyTexture(status)
    if status == "ready" then return _G.READY_CHECK_READY_TEXTURE or "Interface\\RaidFrame\\ReadyCheck-Ready" end
    if status == "notready" then return _G.READY_CHECK_NOT_READY_TEXTURE or "Interface\\RaidFrame\\ReadyCheck-NotReady" end
    if status == "waiting" then return _G.READY_CHECK_WAITING_TEXTURE or "Interface\\RaidFrame\\ReadyCheck-Waiting" end
end

function GF.CanSeeReadyCheck()
    local raid = GetNumRaidMembers and GetNumRaidMembers() or 0
    if raid > 0 then
        if IsRaidLeader or IsRaidOfficer then
            return ((IsRaidLeader and IsRaidLeader()) or (IsRaidOfficer and IsRaidOfficer())) and true or false
        end
        return true
    end
    local party = GetNumPartyMembers and GetNumPartyMembers() or 0
    if party > 0 then
        if GetPartyLeaderIndex then
            local idx = tonumber(GetPartyLeaderIndex())
            if idx and idx > 0 then return false end
        end
        if IsPartyLeader then return IsPartyLeader() and true or false end
        return true
    end
    return false
end

local function syncReadyStatuses(status, keepWaiting)
    if not GetReadyCheckStatus then return false end
    local changed = false
    for _, token in ipairs(groupTokens) do
        local guid = UnitExists(token) and UnitGUID(token)
        if guid then
            local value = GetReadyCheckStatus(token)
            if value == "ready" or value == "notready" or (keepWaiting and value == "waiting") then
                if status[guid] ~= value then
                    status[guid] = value
                    changed = true
                end
            end
        end
    end
    return changed
end

function GF.ReadyCheckEvent(event, unit, isReady)
    local check = GF.readyCheck
    local status = check.status
    if event == "READY_CHECK" then
        for guid in pairs(status) do status[guid] = nil end
        local canSee = GF.CanSeeReadyCheck()
        check.active, check.shown, check.finished, check.client, check.hideAt = true, canSee and true or nil, nil, nil, nil
        check.canSee, check.confirmed = canSee, nil
        local initiator = type(unit) == "string" and (unit:gsub("%-.*$", "")) or nil
        check.initiator = initiator
        if canSee then
            syncReadyStatuses(status, true)
            for _, token in ipairs(groupTokens) do
                local guid = UnitExists(token) and UnitGUID(token)
                if guid and status[guid] == nil and (not UnitIsConnected or UnitIsConnected(token)) then
                    local name = UnitName and UnitName(token)
                    status[guid] = (initiator and name and name == initiator) and "ready" or "waiting"
                end
            end
        end
        GF.SetReadyAlpha(1)
        GF.MarkAll("dReady")
    elseif event == "READY_CHECK_CONFIRM" then
        check.confirmed = true
        local changed = syncReadyStatuses(status, check.canSee)
        local targetUnit
        if type(unit) == "string" and UnitExists(unit) then
            targetUnit = unit
        elseif type(unit) == "number" then
            if unit == 0 then
                targetUnit = "player"
            else
                local inRaid = GetNumRaidMembers and GetNumRaidMembers() or 0
                targetUnit = (inRaid > 0 and "raid" or "party") .. unit
            end
        end
        local guid = targetUnit and UnitGUID(targetUnit)
        if guid then
            local value = GetReadyCheckStatus and GetReadyCheckStatus(targetUnit)
            if value ~= "ready" and value ~= "notready" then
                local fallback
                if isReady == true or isReady == 1 then
                    fallback = "ready"
                elseif isReady == false or isReady == 0 then
                    fallback = "notready"
                end
                if fallback and status[guid] ~= fallback then
                    status[guid] = fallback
                    changed = true
                end
            end
        end
        if changed or (guid and status[guid]) or check.shown then
            if not check.shown then GF.SetReadyAlpha(1) end
            check.active = check.active or not check.finished
            check.shown, check.hideAt = true, nil
            GF.MarkAll("dReady")
        end
    elseif event == "READY_CHECK_FINISHED" then
        if check.canSee or check.confirmed then
            syncReadyStatuses(status, false)
        end
        for guid, value in pairs(status) do
            if value == "waiting" then
                status[guid] = check.canSee and "notready" or nil
            end
        end
        check.active, check.finished = nil, true
        if check.shown and next(status) ~= nil then
            check.hideAt = GetTime() + GF.ReadyStay()
        else
            check.shown, check.hideAt = nil, nil
        end
        GF.MarkAll("dReady")
    end
end

-- Group role (Suite.UnitRole: assigned role, main tank or talent spec; no pets). rfHideDamagerIcon leaves damage dealers bare.
function GF.DrawRole(b, s)
    local role = s.gfRoleIcon and not b.isPet and Suite.UnitRole(b.unit) or false
    if role == "DAMAGER" and s.rfHideDamagerIcon then role = false end
    if role == b.role then return end
    b.role = role
    local ok = false
    if role then
        ok = GF.SetRoleTexture(b.roleIcon, role, s.gfRoleSet)
    end
    shown(b.roleIcon, ok)
    GF.LayoutNameRow(b, s)
end

local function drawBadge(b, region, texture, cacheKey)
    if b[cacheKey] == texture then return end
    b[cacheKey] = texture
    if texture then region:SetTexture(texture) end
    shown(region, texture and true or false)
end

function GF.DrawLeader(b, s)
    local rank = b.guid and GF.ranks[b.guid]
    local texture
    if s.rfLeader and (rank == 2 or (rank == 1 and s.rfLeaderAssist)) then texture = GF.leaderTextures[rank] end
    drawBadge(b, b.leader, texture or false, "leaderShown")
    GF.LayoutNameRow(b, s)
end

function GF.DrawReady(b, s)
    local check = GF.readyCheck
    local status = check.shown and b.guid and check.status[b.guid]
    local texture = s.rfReady and status and GF.ReadyTexture(status) or false
    drawBadge(b, b.ready, texture, "readyShown")
end

function GF.SetReadyAlpha(alpha)
    local buttons = GF.buttons
    for i = 1, #buttons do
        local b = buttons[i]
        if b.readyAlpha ~= alpha then
            b.readyAlpha = alpha
            b.ready:SetAlpha(alpha)
        end
    end
end

-- A finished check is held GF.ReadyStay() seconds and fades over the last GF.READY_FADE (state in GF.readyCheck).
function GF.TickReady(now)
    local check = GF.readyCheck
    local hideAt = check.hideAt
    if not hideAt then return end
    if now >= hideAt then
        check.shown, check.hideAt, check.finished, check.client = nil, nil, nil, nil
        for guid in pairs(check.status) do check.status[guid] = nil end
        GF.SetReadyAlpha(1)
        GF.MarkAll("dReady")
        return
    end
    local left = hideAt - now
    if left < GF.READY_FADE then GF.SetReadyAlpha(floor(left / GF.READY_FADE * 20 + 0.5) / 20) end
end

-- Drinking label. The buff is found by the one aura walk (GF.Auras.Walk: owner only, alive, the unit out of combat,
-- mana users by rfDrinkManaOnly). Hidden while the dispel type icons show (they sit in the same corner).
function GF.DrawDrink(b, s, drinking)
    local pct
    local unit = b.unit
    local sameCorner = (s.gfDispelIconAnchor or "TOPRIGHT") == (s.rfDrinkAnchor or "BOTTOMLEFT")
    drinking = drinking and s.rfDrink and not (b.typesShown and sameCorner) and true or false
    if drinking and s.rfDrinkStyle == "mana" and UnitPowerType(unit) == 0 then
        local most = UnitManaMax(unit) or 0
        if most > 0 then pct = floor((UnitMana(unit) or 0) / most * 100 + 0.5) end
    end
    if drinking ~= b.drinkShown or pct ~= b.drinkPct then
        b.drinkShown, b.drinkPct = drinking, pct
        if drinking then
            b.drinkText:SetText(GF.DrinkLabel(s.rfDrinkStyle, pct))
            b.drink:SetWidth(max(1, (b.drinkText:GetStringWidth() or 0) + 8))
        end
        shown(b.drink, drinking)
    end
end

-- Hover highlight (rfHover*) and out-of-range direction arrow (gfRangeArrow*): one button at a time.
local ARROW_COLS, ARROW_ROWS, ARROW_FRAMES, TWO_PI = 8, 8, 64, 2 * math.pi

function GF.RangeArrowCoords(angle)
    local norm = (angle or 0) % TWO_PI
    local idx = floor(norm / TWO_PI * ARROW_FRAMES + 0.5) % ARROW_FRAMES
    local col = idx % ARROW_COLS
    local row = floor(idx / ARROW_COLS)
    local u0 = col / ARROW_COLS
    local v0 = row / ARROW_ROWS
    return u0, u0 + 1 / ARROW_COLS, v0, v0 + 1 / ARROW_ROWS
end

function GF.RangeArrowColor(angle)
    local a = abs(atan2(sin(angle or 0), cos(angle or 0))) / math.pi
    if a <= 0.5 then
        local t = a * 2
        return 0.22 + (1.00 - 0.22) * t, 0.95 + (0.84 - 0.95) * t, 0.30 + (0.14 - 0.30) * t
    else
        local t = (a - 0.5) * 2
        return 1.00, 0.84 + (0.24 - 0.84) * t, 0.14 + (0.18 - 0.14) * t
    end
end

function GF.RotationCoords(angle)
    local c, s = cos(angle), sin(angle)
    local ulx, uly = 0.5 - 0.5 * c + 0.5 * s, 0.5 - 0.5 * s - 0.5 * c
    local llx, lly = 0.5 - 0.5 * c - 0.5 * s, 0.5 - 0.5 * s + 0.5 * c
    local urx, ury = 0.5 + 0.5 * c + 0.5 * s, 0.5 + 0.5 * s - 0.5 * c
    local lrx, lry = 0.5 + 0.5 * c - 0.5 * s, 0.5 + 0.5 * s + 0.5 * c
    return ulx, uly, llx, lly, urx, ury, lrx, lry
end

function GF.RangeArrowAngle(px, py, ux, uy, facing)
    if not (px and py and ux and uy) then return nil end
    if (px == 0 and py == 0) or (ux == 0 and uy == 0) then return nil end
    local dx, dy = ux - px, (uy - py) * (2 / 3)
    if dx == 0 and dy == 0 then return nil end
    local c, s = cos(facing or 0), sin(facing or 0)
    local rx, ry = dx * c - dy * s, dx * s + dy * c
    return atan2(-rx, -ry)
end

local lastMapSync = 0
local function arrowEligible(b, s)
    return b and b.shownFlag ~= false and b.unit and s and s.gfRangeArrow ~= false and b.inRange == false
        and b.connected ~= false and not b.isPet and not UnitIsUnit(b.unit, "player")
end

local function refreshArrow(arrow)
    local b = GF.hovered
    local s = GF.s or GF.early
    if not arrowEligible(b, s) then
        arrow:Hide()
        arrow.target = nil
        return false
    end
    if not GetPlayerMapPosition then
        shown(arrow.tex, false)
        return true
    end
    local px, py = GetPlayerMapPosition("player")
    if (not px or (px == 0 and py == 0)) and SetMapToCurrentZone
        and not (WorldMapFrame and WorldMapFrame:IsShown()) then
        local now = GetTime()
        if now - lastMapSync >= 1 then
            lastMapSync = now
            SetMapToCurrentZone()
            px, py = GetPlayerMapPosition("player")
        end
    end
    local ux, uy = GetPlayerMapPosition(b.unit)
    local angle = GF.RangeArrowAngle(px, py, ux, uy, GetPlayerFacing and GetPlayerFacing() or 0)
    if not angle then
        shown(arrow.tex, false)
        return true
    end
    arrow.tex:SetTexCoord(GF.RangeArrowCoords(angle))
    arrow.tex:SetVertexColor(GF.RangeArrowColor(angle))
    shown(arrow.tex, true)
    return true
end

function GF.UpdateRangeArrow()
    local b = GF.hovered
    local s = GF.s or GF.early
    if not arrowEligible(b, s) then
        if GF.rangeArrow then
            GF.rangeArrow:Hide()
            GF.rangeArrow.target = nil
        end
        return
    end
    local arrow = GF.rangeArrow
    if not arrow then
        arrow = CreateFrame("Frame", nil, UIParent)
        arrow:EnableMouse(false)
        arrow:Hide()
        arrow.tex = arrow:CreateTexture(nil, "OVERLAY")
        arrow.tex:SetAllPoints(arrow)
        arrow.tex:SetTexture(RANGE_ARROW)
        arrow:SetScript("OnUpdate", function(self, elapsed)
            self.elapsed = (self.elapsed or 0) + (elapsed or 0)
            if self.elapsed < 0.05 then return end
            self.elapsed = 0
            refreshArrow(self)
        end)
        GF.rangeArrow = arrow
    end
    local size = tonumber(s.gfRangeArrowSize) or 36
    arrow:SetWidth(size)
    arrow:SetHeight(size)
    arrow:SetFrameStrata(b:GetFrameStrata() or "MEDIUM")
    arrow:SetFrameLevel((b.over and b.over:GetFrameLevel() or b:GetFrameLevel() + 8) + 4)
    arrow:ClearAllPoints()
    arrow:SetPoint("CENTER", b.health, "CENTER", 0, 0)
    arrow.target = b
    arrow.elapsed = 0
    refreshArrow(arrow)
    arrow:Show()
end

local function placeCursorTooltip(tooltip)
    if not (tooltip and GetCursorPosition and UIParent) then return end
    local x, y = GetCursorPosition()
    local scale = tooltip.GetEffectiveScale and tooltip:GetEffectiveScale() or 1
    if not (x and y and scale and scale > 0) then return end
    tooltip:ClearAllPoints()
    tooltip:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x / scale + 10, y / scale + 10)
end

local tooltipWatch = CreateFrame("Frame")
tooltipWatch:Hide()
GF.tooltipWatch = tooltipWatch
tooltipWatch:SetScript("OnUpdate", function(self, elapsed)
    if GF.tooltipOwner and GameTooltip and GameTooltip:IsShown() then
        placeCursorTooltip(GameTooltip)
    end
    self.elapsed = (self.elapsed or 0) + (elapsed or 0)
    if self.elapsed < 0.05 then return end
    self.elapsed = 0
    if not GF.hovered then
        self:Hide()
        GF.UpdateTooltip()
        return
    end
    GF.UpdateTooltip()
end)

local function hideUnitTooltip()
    local owner = GF.tooltipOwner
    if not owner then return end
    GF.tooltipOwner, GF.tooltipUnit = nil, nil
    if GameTooltip and (not GameTooltip.IsOwned or GameTooltip:IsOwned(owner)) then
        if GameTooltip_Hide then GameTooltip_Hide() else GameTooltip:Hide() end
    end
end

function GF.UpdateTooltip()
    local b = GF.hovered
    local s = GF.s or GF.early
    local mode = s and s.gfTooltip or "name"
    local eligible = b and b.shownFlag ~= false and b.unit and mode ~= "off"
    if not eligible then
        tooltipWatch:Hide()
        hideUnitTooltip()
        return
    end
    if mode == "name" then
        tooltipWatch:Show()
    else
        tooltipWatch:Hide()
    end
    local show = false
    if mode == "outOfCombat" then
        show = not (InCombatLockdown and InCombatLockdown())
    elseif mode == "name" then
        show = b.nameText and MouseIsOver and MouseIsOver(b.nameText, 3, -2, -3, 0) and true or false
    elseif mode == "frame" then
        show = true
    end
    if not show or not GameTooltip then
        hideUnitTooltip()
        return
    end
    local unit = b.disp or b.unit
    if GF.tooltipOwner == b and GF.tooltipUnit == unit and GameTooltip:IsShown()
        and (not GameTooltip.IsOwned or GameTooltip:IsOwned(b)) then
        if mode == "name" then placeCursorTooltip(GameTooltip) end
        return
    end
    GF.tooltipOwner, GF.tooltipUnit = b, unit
    if mode == "name" then
        GameTooltip:SetOwner(b, "ANCHOR_NONE")
        placeCursorTooltip(GameTooltip)
    elseif GameTooltip_SetDefaultAnchor then
        GameTooltip_SetDefaultAnchor(GameTooltip, b)
    else
        GameTooltip:SetOwner(b, "ANCHOR_NONE")
    end
    if GameTooltip.SetUnit then GameTooltip:SetUnit(unit) end
    GameTooltip:Show()
    if mode == "name" then placeCursorTooltip(GameTooltip) end
end

function GF.SetHover(b, on)
    local s = GF.s or GF.early   -- before login: the stored values (the profile builders wait for login)
    on = on and true or false
    b.hovered = on or nil
    if on then
        if GF.hovered and GF.hovered ~= b then GF.SetHover(GF.hovered, false) end
        GF.hovered = b
    elseif GF.hovered == b then
        GF.hovered = nil
    end
    local vis = on and s.rfHover and true or false
    local style = s.rfHoverStyle or "both"
    local c = s.rfHoverColor or { 1, 1, 1, 0.85 }
    paintEdges(b.hoverEdge, vis and style ~= "fill", c[1], c[2], c[3], c[4] or 1)
    shown(b.hoverFill, vis and style ~= "border")
    GF.UpdateRangeArrow()
    GF.UpdateTooltip()
end
