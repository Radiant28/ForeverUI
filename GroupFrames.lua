-- ForeverUI own party and raid frames (docs/GroupFrames.md, phase 1): secure group headers of 3.3.5 (party,
-- raid groups 1-8, pets) with every unit button made once out of combat, a central event dispatcher (unit token
-- -> button, a queue of dirty buttons, one pass per frame), bars, statuses, range, threat and target borders,
-- badges, drinking label and hover. The client's own party and raid frames are hidden (gfHide*), only when the
-- headers were really made.
-- Nothing protected (sizes, attributes, header places, state drivers) changes in combat: ui.RunOutOfCombat.
-- The drawing of the button parts is in GroupFramesParts.lua (GF.Build, GF.Style, GF.Draw*).
local _, ui = ...
local L, Suite = ui.L, ui.Suite
local floor, max, min, ceil = math.floor, math.max, math.min, math.ceil
local select = select
local GetTime, UnitGUID, UnitExists, InCombatLockdown = GetTime, UnitGUID, UnitExists, InCombatLockdown
local UnitIsUnit, UnitIsVisible, UnitIsConnected = UnitIsUnit, UnitIsVisible, UnitIsConnected
local UnitInRange, IsSpellInRange, CheckInteractDistance = UnitInRange, IsSpellInRange, CheckInteractDistance
local UnitAffectingCombat, UnitIsAFK, UnitClass = UnitAffectingCombat, UnitIsAFK, UnitClass
local GetNumRaidMembers, GetRaidRosterInfo, GetReadyCheckStatus = GetNumRaidMembers, GetRaidRosterInfo, GetReadyCheckStatus
local UnitHasVehicleUI, MouseIsOver = UnitHasVehicleUI, MouseIsOver

local GF = {}
ui.GroupFrames = GF

---------------------------------------------------------------------------------------------------
-- Settings: gf* keys in the "raid" part of the suite profile (merged into the builder of RaidFrames.lua)
---------------------------------------------------------------------------------------------------
GF.DEFAULTS = {
    gfEnabled = true, gfUseStockFrames = false,
    gfHideParty = true, gfHideRaid = true, gfHideManager = false,
    gfWidth = 90, gfHeight = 50, gfSpacing = 0, gfGroupSpacing = 0, gfOrientation = "groupsInColumns",
    gfShowPlayerInParty = true, gfShowSolo = false, gfPets = false,
    gfSortByRole = false, gfRoleOrder = "TANK,HEALER,DAMAGER",
    gfHealthColor = "class", gfHealthCustom = { 0.2, 0.75, 0.3 }, gfLossColor = { 0.32, 0.06, 0.06, 0.9 },
    gfHealPrediction = true, gfAbsorb = true,
    gfPower = true, gfPowerManaOnly = false,
    gfNameColor = "class", gfNameSize = 10, gfNameMax = 0, gfStatusText = true,
    gfHealthText = true, gfHealthTextFormat = "health_percent", gfHealthTextFormat2 = "none",
    gfHealthTextSep = " ", gfHealthTextShields = "none", gfHealthTextHideFull = false,
    gfHealthTextSize = 9, gfHealthTextColor = "white", gfHealthTextCustom = { 1, 1, 1 },
    gfHealthTextAnchor = "CENTER", gfHealthTextX = 0, gfHealthTextY = 0,
    gfRangeAlpha = 0.4, gfRangeArrow = true, gfRangeArrowSize = 36, gfTooltip = "name", gfAggro = "bar", gfTargetBorder = true,
    gfRaidIcon = true, gfRaidIconSize = 10, gfRaidIconAnchor = "TOP", gfRaidIconX = 0, gfRaidIconY = 6, gfRoleIcon = true,
    gfRoleSet = "blizzard2", gfRoleSize = 11, gfRoleAnchor = "TOPLEFT", gfRoleX = 2, gfRoleY = -5,
    gfLeaderSize = 10, gfLeaderAnchor = "NAME", gfLeaderX = 2, gfLeaderY = 0,
    -- Phases 2 and 3: dispellable debuffs, the indication stack and the buff stack (GroupFramesAuras.lua,
    -- GroupFramesStacks.lua); the lists gfIndications, gfBuffList, gfBossList are seeded by GroupFramesPresets.lua.
    gfDispel = true, gfDispelMine = true, gfDispelHeight = "full", gfDispelAlpha = 0.8, gfDispelIcons = true,
    gfDispelIconSize = 12, gfDispelIconAnchor = "TOPRIGHT", gfDispelIconX = -2, gfDispelIconY = -2,
    gfInd = true, gfIndSize = 14, gfIndFirstScale = 1.25, gfIndMax = 5, gfIndOrder = "newest", gfIndFill = "down", gfIndWarn = "glow",
    gfIndWarnMode = "min", gfIndWarnSec = 3, gfIndWarnPct = 25, gfIndTimer = false, gfIndStacks = true,
    -- Place of the unified stack on the health area (point, offset, growth: LEFT / RIGHT / UP / DOWN / CENTER).
    gfIndAnchor = "BOTTOMLEFT", gfIndX = 2, gfIndY = 2, gfIndGrow = "RIGHT",
    gfMissingBuffs = true, gfMissingOutOfCombat = true, gfBossDebuffs = true,
    gfPws = true, gfPwsShape = "diamond", gfPwsAnim = "radial", gfPwsMine = false,
    gfPwsSize = 15, gfPwsAnchor = "BOTTOMRIGHT", gfPwsX = -2, gfPwsY = 2,
    -- Shared frame & badge keys (stored in the "raid" part of the active suite profile).
    rfHealthTexture = "WoW Forever Raid", rfPowerTexture = "WoW Forever Raid",
    rfPowerColorMode = "light", rfPowerLighten = 25,
    rfPowerColorMana = { 0.28, 0.72, 1 }, rfPowerColorRage = { 0.9, 0.22, 0.22 },
    rfPowerColorEnergy = { 1, 0.88, 0.3 }, rfPowerColorRunic = { 0.25, 0.8, 1 },
    rfPowerHeight = 0, rfPowerGap = 0, rfPowerDivider = false, rfPowerDividerColor = { 0, 0, 0, 0.9 },
    rfPowerBack = false, rfPowerBackColor = { 0.03, 0.06, 0.14, 0.85 },
    rfBackgroundColor = { 0.07, 0.07, 0.08, 0.9 }, rfBackgroundForever = true,
    rfHandle = true, rfGrowth = "center", rfGroupsPerLine = 5,
    rfPartyShow = "client", rfRaidShow = "client",
    rfHover = true, rfHoverStyle = "both", rfHoverColor = { 1, 1, 1, 0.85 },
    rfHideDamagerIcon = true,
    rfDrink = true, rfDrinkStyle = "text", rfDrinkManaOnly = true, rfDrinkAnchor = "BOTTOMLEFT", rfDrinkX = 2, rfDrinkY = 2,
    rfDrinkScale = 1,
    rfLeader = true, rfLeaderAssist = true,
    rfReady = true, rfReadySize = 16, rfReadyAnchor = "CENTER", rfReadyX = 0, rfReadyY = 0,
    rfAfk = true,
}

Suite.RegisterProfilePart("raid", function(db)
    for key, value in pairs(GF.DEFAULTS) do
        if db[key] == nil then db[key] = Suite.Copy(value) end
    end
    db.gfUseStockFrames = not db.gfEnabled
    if db.rfGroupsPerLineV ~= 1 then
        if db.rfGroupsPerLine == 0 then db.rfGroupsPerLine = 5 end
        db.rfGroupsPerLineV = 1
    end
end)

local cfg
do
    local cached
    cfg = function()
        local suite = ui.Settings().suite
        if type(suite) == "table" and cached then
            local chars, profiles = suite.chars, suite.profiles
            local char = type(chars) == "table" and chars[Suite.CharKey()]
            local profile = type(char) == "table" and type(profiles) == "table" and profiles[char.profile]
            if type(profile) == "table" and profile.raid == cached then return cached end
        end
        cached = Suite.Part("raid")
        return cached
    end
    function GF.ForgetSettings() cached = nil end
end
GF.Settings = cfg

GF.TEMPLATE = "ForeverStockUIGroupButtonTemplate"
GF.AURA_INTERVAL, GF.AURA_BUDGET = 0.1, 10    -- aura walks: per button, per frame
GF.AURA_MS = 1.5                               -- and no new walk once the pass took this long (the rest carries)
GF.ROSTER_DELAY, GF.ROSTER_MAX, GF.SYNC_DELAY = 0.15, 0.5, 0.1
GF.state = { created = false, hidden = {}, hooked = {}, counts = {} }
GF.version = 0

-- Before PLAYER_LOGIN the profile builders must not run yet (they read talents and spells): the raid part of the
-- profile the character used last is read as it is stored.
function GF.RawPart()
    local db = ui.Settings and ui.Settings()
    local suite = type(db) == "table" and db.suite
    local name = UnitName and UnitName("player")
    if type(suite) ~= "table" or type(suite.chars) ~= "table" or type(suite.profiles) ~= "table"
        or not name or name == "" or name == UNKNOWNOBJECT or name == "Unknown" then return nil end
    local char = suite.chars[name .. " - " .. (GetRealmName and GetRealmName() or "?")]
    local profile = suite.profiles[type(char) == "table" and char.profile or Suite.DEFAULT_PROFILE]
    return type(profile) == "table" and type(profile.raid) == "table" and profile.raid or nil
end

function GF.Get(key)
    if Suite.ready then return cfg()[key] end
    local part = GF.RawPart()
    local value = part and part[key]
    if value == nil then value = GF.DEFAULTS[key] end
    return value
end

---------------------------------------------------------------------------------------------------
-- Buttons, maps and the dirty queue
---------------------------------------------------------------------------------------------------
local buttons, unitMap, vehicleMap, guidMap = {}, {}, {}, {}
GF.buttons, GF.unitMap, GF.vehicleMap, GF.guidMap = buttons, unitMap, vehicleMap, guidMap

-- Pet (and vehicle) token of each owner token, made once: no string building on events.
local petOf = { player = "pet" }
for i = 1, 4 do petOf["party" .. i] = "partypet" .. i end
for i = 1, 40 do petOf["raid" .. i] = "raidpet" .. i end
GF.petOf = petOf

GF.FLAGS = { "dUnit", "dH", "dHeal", "dP", "dPowType", "dN", "dS", "dT", "dTarget", "dIcon", "dRole", "dLeader",
    "dReady", "dAura" }
local FLAGS = GF.FLAGS

local perf = { on = false, parts = {}, events = {}, started = 0, clock = debugprofilestop, walks = 0, skips = 0,
    budgetOut = 0, delay = 0, delayN = 0, delayMax = 0, frames = 0, worstFrame = 0, kb = 0 }
GF.perf = perf
local function perfStart()
    if perf.on and perf.clock then return perf.clock() end
end
local function perfStop(part, started)
    if not started then return end
    local entry = perf.parts[part]
    if not entry then
        entry = { ms = 0, n = 0, worst = 0 }
        perf.parts[part] = entry
    end
    local spent = perf.clock() - started
    entry.ms, entry.n = entry.ms + spent, entry.n + 1
    if spent > entry.worst then entry.worst = spent end
end
GF.PerfStart, GF.PerfStop = perfStart, perfStop

local queue, auraQueue, auraCarry = {}, {}, {}
local qn, aqn = 0, 0
local shownButtons, shownN = {}, 0
GF.shownButtons = shownButtons
local function addShown(b)
    if b.shownIdx then return end
    shownN = shownN + 1
    shownButtons[shownN] = b
    b.shownIdx = shownN
    GF.shownCount = shownN
end
local function removeShown(b)
    local idx = b.shownIdx
    if not idx then return end
    local last = shownButtons[shownN]
    shownButtons[idx] = last
    if last then last.shownIdx = idx end
    shownButtons[shownN] = nil
    shownN = shownN - 1
    b.shownIdx = nil
    GF.shownCount = shownN
end
-- The loop frame sleeps while nothing is shown, queued or scheduled (GF.Wake shows it again).
GF.awake = false
function GF.Wake()
    if GF.awake or not GF.state.loggedIn then return end
    GF.awake = true
    GF.driver:Show()
end
local function markAura(b)
    b.dAura = true
    if not b.auraQueued then
        b.auraQueued = true
        aqn = aqn + 1
        auraQueue[aqn] = b
        local due = b.auraAt or 0
        if not GF.sched.auraDue or due < GF.sched.auraDue then GF.sched.auraDue = due end
        if not GF.awake then GF.Wake() end
    end
end
local function mark(b, field)
    if field == "dAura" then
        markAura(b)
        return
    end
    b[field] = true
    if not b.queued then
        b.queued = true
        qn = qn + 1
        queue[qn] = b
        if not GF.awake then GF.Wake() end
    end
end
GF.Mark = mark
function GF.QueueSize() return qn + aqn end

function GF.MarkAll(field)
    for i = 1, shownN do
        local b = shownButtons[i]
        if b.unit then mark(b, field) end
    end
end

function GF.ClearFlags(b)
    for i = 1, #FLAGS do b[FLAGS[i]] = nil end
end

local function unmap(b)
    local unit = b.mapped
    if unit then
        if unitMap[unit] == b then unitMap[unit] = nil end
        local pet = petOf[unit]
        if pet and vehicleMap[pet] == b then vehicleMap[pet] = nil end
        b.mapped = nil
    end
    if b.guid and guidMap[b.guid] == b then guidMap[b.guid] = nil end
end

-- Only shown buttons are in the maps (a hidden button of a header keeps its last unit attribute).
local function map(b)
    unmap(b)
    local unit = b.unit
    if not (unit and b.shownFlag) then return end
    unitMap[unit] = b
    b.mapped = unit
    if not b.isPet and petOf[unit] then vehicleMap[petOf[unit]] = b end
    if b.guid then guidMap[b.guid] = b end
end
GF.Map, GF.Unmap = map, unmap

-- OnAttributeChanged("unit"): ignore redundant same-unit updates; otherwise unmap old link and redraw.
function GF.SetUnit(b, unit)
    if b.unit == unit and b.mapped == (b.shownFlag and unit or nil) then return end
    unmap(b)
    b.unit = unit
    map(b)
    if unit and b.shownFlag then mark(b, "dUnit") end
end

-- The unit a button shows: the owner's vehicle while the owner sits in one (toggleForVehicle).
function GF.RefreshUnit(b)
    b.dUnit = nil
    local unit = b.unit
    local pet = not b.isPet and petOf[unit]
    local vehicle = pet and UnitHasVehicleUI and UnitHasVehicleUI(unit) and UnitExists(pet) and true or false
    b.inVehicle = vehicle
    b.disp = vehicle and pet or unit
    local _, class = UnitClass(unit)
    b.class = class
    local guid = UnitGUID(unit)
    if b.guid ~= guid then
        if b.guid and guidMap[b.guid] == b then guidMap[b.guid] = nil end
        b.guid, b.drinking, b.auraAt = guid, nil, nil
        if GF.Auras then GF.Auras.Reset(b, b.shownFlag and guid ~= nil) end
    end
    if guid and b.shownFlag then guidMap[guid] = b end
    for i = 2, #FLAGS do
        local f = FLAGS[i]
        if f == "dAura" then markAura(b) else b[f] = true end
    end
    if b == GF.hovered and GF.UpdateTooltip then GF.UpdateTooltip() end
end

-- One button: every non-aura flag, once.
function GF.Update(b, now)
    if not (b.shownFlag and b.unit) then
        GF.ClearFlags(b)
        return
    end
    if b.dUnit then GF.RefreshUnit(b) end
    local s = GF.s
    if b.dPowType then
        b.dPowType, b.dP = nil, true
        GF.DrawPowerType(b, s)
    end
    if b.dH then
        local started = perfStart()
        b.dH, b.dHeal = nil, true
        GF.DrawHealth(b, s)   -- raises dS itself when connected or dead changed
        perfStop("health", started)
    end
    if b.dHeal then
        local started = perfStart()
        b.dHeal = nil
        GF.DrawHeal(b, s)
        perfStop("heal", started)
    end
    if b.dP then
        local started = perfStart()
        b.dP = nil
        GF.DrawPower(b, s)
        perfStop("power", started)
    end
    if b.dS then b.dS = nil GF.DrawStatus(b, s) end
    if b.dN then b.dN = nil GF.DrawName(b, s) end
    if b.dT then b.dT = nil GF.DrawThreat(b, s) end
    if b.dTarget then b.dTarget = nil GF.DrawTarget(b, s) end
    if b.dIcon then b.dIcon = nil GF.DrawRaidIcon(b, s) end
    if b.dRole then b.dRole = nil GF.DrawRole(b, s) end
    if b.dLeader then b.dLeader = nil GF.DrawLeader(b, s) end
    if b.dReady then b.dReady = nil GF.DrawReady(b, s) end
    if b.dAura and not b.auraQueued then markAura(b) end
end

local function process(now)
    local started = perfStart()
    local i = 1
    while i <= qn do
        local b = queue[i]
        queue[i] = nil
        b.queued = nil
        GF.Update(b, now)
        i = i + 1
    end
    qn = 0
    perfStop("pass", started)
end
GF.Process = process

local function processAuras(now)
    local started = perfStart()
    local clock = debugprofilestop
    local t0 = (perf.on and clock) and clock() or nil
    GF.walks, GF.budgetHit = 0, false
    local s, cn, nextDue, i = GF.s, 0, nil, 1
    while i <= aqn do
        local b = auraQueue[i]
        auraQueue[i] = nil
        b.auraQueued = nil
        if b.shownFlag and b.unit and b.dAura then
            if b.auraAt and now < b.auraAt then
                cn = cn + 1
                auraCarry[cn] = b
                if not nextDue or b.auraAt < nextDue then nextDue = b.auraAt end
                if perf.on then perf.skips = perf.skips + 1 end
            else
                if not t0 and GF.walks >= 4 and clock then t0 = clock() end
                local over = GF.walks >= GF.AURA_BUDGET or (GF.walks > 0 and t0 and clock and clock() - t0 > GF.AURA_MS)
                if over then
                    cn = cn + 1
                    auraCarry[cn] = b
                    nextDue = 0
                    if perf.on then
                        perf.skips = perf.skips + 1
                        GF.budgetHit = true
                    end
                else
                    b.dAura = nil
                    local aStart = perfStart()
                    if GF.Auras.Walk(b, s, now) then
                        b.auraAt = now + GF.AURA_INTERVAL
                        GF.walks = GF.walks + 1
                        if aStart then
                            perf.walks = perf.walks + 1
                            if b.auraSince then
                                local delay = now - b.auraSince
                                perf.delay, perf.delayN = perf.delay + delay, perf.delayN + 1
                                if delay > perf.delayMax then perf.delayMax = delay end
                            end
                        end
                    end
                    b.auraSince = nil
                    perfStop("auras", aStart)
                end
            end
        else
            b.dAura = nil
            b.auraSince = nil
        end
        i = i + 1
    end
    aqn = 0
    if GF.budgetHit then perf.budgetOut = perf.budgetOut + 1 end
    for j = 1, cn do
        local b = auraCarry[j]
        auraCarry[j] = nil
        b.auraQueued = true
        aqn = aqn + 1
        auraQueue[aqn] = b
    end
    GF.sched.auraDue = aqn > 0 and nextDue or nil
    perfStop("pass", started)
end
GF.ProcessAuras = processAuras

---------------------------------------------------------------------------------------------------
-- Headers and buttons: made once (ConfigLoaded, out of combat), every button at once
---------------------------------------------------------------------------------------------------
local function unitMenu(self, unit)
    local CC = ui.ClickCast
    if CC and CC.UnitMenu then CC.UnitMenu(self, unit) end
end

local function onAttribute(self, name, value)
    if name == "unit" then GF.SetUnit(self, value) end
end
GF.shownCount = 0
local function onShow(self)
    if self.shownFlag then return end
    self.shownFlag = true
    addShown(self)
    map(self)
    if self.unit then mark(self, "dUnit") end
    GF.sched.syncDue = GF.sched.syncDue or GetTime() + GF.SYNC_DELAY
    GF.Wake()
end
local function onHide(self)
    if not self.shownFlag then return end
    self.shownFlag = false
    removeShown(self)
    self.connected, self.dead, self.inRange, self.outTicks = nil, nil, nil, nil
    unmap(self)
    GF.SetHover(self, false)
    if GF.ClearThreatBlink then GF.ClearThreatBlink(self) end
    GF.Auras.Reset(self)
    GF.sched.syncDue = GF.sched.syncDue or GetTime() + GF.SYNC_DELAY
    GF.Wake()
end

-- A button the header made: attributes and clicks out of combat, the click-through parts, the hooks.
function GF.Adopt(b, header)
    b.gfButton, b.header, b.isPet = true, header, header == GF.pets
    buttons[#buttons + 1] = b
    b:SetAttribute("type1", "target")
    b:SetAttribute("type2", "menu")
    b:SetAttribute("toggleForVehicle", not b.isPet)
    b:RegisterForClicks("AnyUp")
    b.menu = unitMenu
    GF.BuildButton(b)
    GF.StyleButton(b, GF.early)
    b:HookScript("OnAttributeChanged", onAttribute)
    b:HookScript("OnShow", onShow)
    b:HookScript("OnHide", onHide)
    b:HookScript("OnEnter", function(self) GF.SetHover(self, true) end)
    b:HookScript("OnLeave", function(self) GF.SetHover(self, false) end)
    b.unit = b:GetAttribute("unit")
    b.shownFlag = b:IsVisible() and true or false
    if b.shownFlag then addShown(b) end
    map(b)
end

local function newWrap(name)
    local wrap = CreateFrame("Frame", name, GF.root, "SecureFrameTemplate")
    wrap:SetAllPoints(GF.root)
    wrap:Show()
    return wrap
end

local function newHeader(name, template, count, parent)
    local header = CreateFrame("Frame", name, parent or GF.root, template)
    if header.UnregisterEvent then header:UnregisterEvent("UNIT_NAME_UPDATE") end
    header:SetAttribute("template", GF.TEMPLATE)
    header:SetAttribute("templateType", "Button")
    header.count = count
    return header
end

-- Settings before PLAYER_LOGIN (the first look of the buttons): read through GF.Get.
GF.early = setmetatable({}, { __index = function(_, key) return GF.Get(key) end })

-- Every button at once: startingIndex -(N-1) on a shown header makes N buttons for no units, then 1 again.
local function precreate(header)
    header:SetAttribute("startingIndex", -(header.count - 1))
    header:Show()
    header:SetAttribute("startingIndex", 1)
    local name = header:GetName()
    for i = 1, header.count do
        local b = header:GetAttribute("child" .. i) or _G[name .. "UnitButton" .. i]
        if not b then error(("%s made %d of %d buttons"):format(name, i - 1, header.count), 0) end
        GF.Adopt(b, header)
    end
    GF.state.counts[name] = header.count
end

function GF.HeaderList()
    local list = { GF.party }
    for g = 1, 8 do list[#list + 1] = GF.raid[g] end
    if GF.pets then list[#list + 1] = GF.pets end
    return list
end

local function setAttr(h, k, v)
    if h:GetAttribute(k) ~= v then h:SetAttribute(k, v) end
end
-- Filters and growth of the headers (protected: out of combat).
function GF.ConfigureHeaders()
    local rows = GF.Get("gfOrientation") == "groupsInRows"
    local spacing = tonumber(GF.Get("gfSpacing")) or 0
    local solo = GF.Visibility()
    for _, header in ipairs(GF.HeaderList()) do
        local pets = header == GF.pets
        setAttr(header, "point", rows and "LEFT" or "TOP")
        setAttr(header, "xOffset", rows and spacing or 0)
        setAttr(header, "yOffset", rows and 0 or -spacing)
        setAttr(header, "columnAnchorPoint", rows and "TOP" or "LEFT")
        setAttr(header, "columnSpacing", spacing)
        setAttr(header, "unitsPerColumn", 5)
        setAttr(header, "maxColumns", pets and 5 or 1)
        if header == GF.party or pets then
            setAttr(header, "showParty", true)
            setAttr(header, "showPlayer", pets or GF.Get("gfShowPlayerInParty") and true or false)
            setAttr(header, "showSolo", solo)
            setAttr(header, "showRaid", pets and true or nil)
        else
            setAttr(header, "showRaid", true)
            if not GF.Get("gfSortByRole") then setAttr(header, "groupFilter", header.groupFilter) end
        end
    end
end

-- Force headers to re-run SecureGroupHeader_Update via SetAttribute (never call SecureGroupHeader_Update
-- directly from addon code, or Blizzard's sortingTable becomes tainted in combat).
function GF.RefreshHeaders()
    if not GF.state.created then return end
    if InCombatLockdown() then
        ui.RunOutOfCombat("gfRefreshHeaders", GF.RefreshHeaders)
        return
    end
    local solo = GF.Visibility()
    for _, header in ipairs(GF.HeaderList()) do
        if header == GF.party or header == GF.pets then
            header:SetAttribute("showSolo", not solo)
            header:SetAttribute("showSolo", solo)
        else
            header:SetAttribute("showRaid", false)
            header:SetAttribute("showRaid", true)
        end
    end
end

-- The "Visibility" choices of the raid page (rfPartyShow / rfRaidShow: client / always / hidden) also drive the
-- own frames: "always" on either shows the own frame alone outside a group (as gfShowSolo does), "hidden" keeps
-- that kind of frame off. Returns solo, partyOff, raidOff.
function GF.Visibility()
    local party, raid = GF.Get("rfPartyShow"), GF.Get("rfRaidShow")
    local solo = (GF.Get("gfShowSolo") or party == "always" or raid == "always") and true or false
    return solo, party == "hidden", raid == "hidden"
end

-- The state drivers work in combat. Party: never in a raid; pets: only with gfPets.
function GF.DriverText(kind, solo, pets, off)
    if off then return "hide" end
    local last = solo and "show" or "hide"
    if kind == "party" then return "[@raid1,exists] hide; [@party1,exists] show; " .. last end
    if kind == "raid" then return "[@raid1,exists] show; hide" end
    if not pets then return "hide" end
    return "[@raid1,exists] show; [@party1,exists] show; " .. last
end

-- Visibility state drivers live on wrapper frames, not on SecureGroupHeaderTemplate directly:
-- in 3.3.5a SecureStateDriver polls every 0.2 s and calls SetAttribute("state-visibility", ...),
-- which would fire SecureGroupHeader_Update -> Hide/Show on every button and clear click-cast bindings.
function GF.Drivers()
    local solo, partyOff, raidOff = GF.Visibility()
    local pets = GF.Get("gfPets") and true or false
    RegisterStateDriver(GF.partyWrap, "visibility", GF.DriverText("party", solo, nil, partyOff))
    RegisterStateDriver(GF.raidWrap, "visibility", GF.DriverText("raid", nil, nil, raidOff))
    if GF.pets and GF.petsWrap then RegisterStateDriver(GF.petsWrap, "visibility", GF.DriverText("pets", solo, pets)) end
    GF.state.drivers = true
end

function GF.Build()
    if type(RegisterStateDriver) ~= "function" then error("RegisterStateDriver missing", 0) end
    local root = CreateFrame("Frame", "ForeverStockUIGroupRoot", UIParent)
    GF.root = root
    root:SetWidth(1)
    root:SetHeight(1)
    -- Not anchored to the Edit Mode anchor (that would put the anchor into the protected chain of the headers):
    -- the anchor's top-left corner is copied out of combat (GF.PinRoot).
    root:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, 0)
    root:Show()
    GF.partyWrap = newWrap("ForeverStockUIGroupPartyWrap")
    GF.raidWrap = newWrap("ForeverStockUIGroupRaidWrap")
    GF.petsWrap = newWrap("ForeverStockUIGroupPetsWrap")
    GF.party = newHeader("ForeverStockUIGroupParty", "SecureGroupHeaderTemplate", 5, GF.partyWrap)
    GF.raid = {}
    for g = 1, 8 do
        GF.raid[g] = newHeader("ForeverStockUIGroupRaid" .. g, "SecureGroupHeaderTemplate", 5, GF.raidWrap)
        GF.raid[g].groupFilter = tostring(g)
    end
    -- Pets are optional: a client without the pet header still gets the party and raid frames.
    local ok, pets = pcall(newHeader, "ForeverStockUIGroupPets", "SecureGroupPetHeaderTemplate", 25, GF.petsWrap)
    if ok then GF.pets = pets else GF.state.petsReason = tostring(pets) end
    GF.ConfigureHeaders()
    for _, header in ipairs(GF.HeaderList()) do
        if header == GF.pets then
            local made, err = pcall(precreate, header)
            if not made then
                GF.state.petsReason = tostring(err)
                header:Hide()
                GF.petsWrap:Hide()
                GF.pets = nil
            end
        else
            precreate(header)
        end
    end
    GF.Drivers()
end

-- Made once, when the saved variables are there (ConfigLoaded). If the headers fail, nothing hides the client's
-- frames (no empty screen), and /fuigroup tells why.
function GF.Create()
    local state = GF.state
    if state.created then return true end
    -- gfEnabled is also written by setup and profile import. The stock toggle mirrors it.
    state.startedWith = GF.Get("gfEnabled") and true or false
    if not state.startedWith then
        state.reason = "off (gfEnabled)"
        GF.Quiet()
        return false
    end
    if InCombatLockdown() then
        state.reason = "waiting for the end of combat"
        ui.RunOutOfCombat("gfCreate", GF.Create)
        return false
    end
    local ok, err = pcall(GF.Build)
    if not ok then
        state.reason = "headers failed: " .. tostring(err)
        if GF.root then pcall(GF.root.Hide, GF.root) end
        state.startedWith = false
        GF.Quiet()
        return false
    end
    state.created, state.reason = true, nil
    if GF.anchor then
        hooksecurefunc(GF.anchor, "SetPoint", GF.AnchorMoved)
        hooksecurefunc(GF.anchor, "SetWidth", GF.AnchorMoved)
        hooksecurefunc(GF.anchor, "SetHeight", GF.AnchorMoved)
    end
    GF.Layout()
    if Suite.ready then GF.Login() end
    return true
end

---------------------------------------------------------------------------------------------------
-- Layout of the raid groups (protected: out of combat only)
---------------------------------------------------------------------------------------------------
-- Slots: occupied groups first by number, then the empty ones (reserved: someone joining in combat lands
-- there, never on another group). Pure.
function GF.GroupSlots(occupied, out)
    local slot = 0
    for g = 1, 8 do
        if occupied[g] then
            slot = slot + 1
            out[g] = slot
        end
    end
    for g = 1, 8 do
        if not occupied[g] then
            slot = slot + 1
            out[g] = slot
        end
    end
    return out
end

-- Top-left offset of a slot. Columns: each group a column, perLine side by side, lines downwards; rows: each
-- group a row, perLine one under another, lines to the right. Pure.
function GF.SlotOffset(slot, perLine, w, h, spacing, groupSpacing, rows)
    perLine = (perLine and perLine > 0) and perLine or 8
    local line, place = floor((slot - 1) / perLine), (slot - 1) % perLine
    if rows then
        return line * (5 * w + 4 * spacing + groupSpacing), -place * (h + groupSpacing)
    end
    return place * (w + groupSpacing), -line * (5 * h + 4 * spacing + groupSpacing)
end

-- The pets' slot: the first place of the line after the 8 group slots. Pure.
function GF.PetSlot(perLine)
    perLine = (perLine and perLine > 0) and perLine or 8
    return ceil(8 / perLine) * perLine + 1
end

local occupied, slots = {}, {}
function GF.ReadOccupied()
    local sig = 0
    for g = 1, 8 do occupied[g] = false end
    local raid = GetNumRaidMembers and GetNumRaidMembers() or 0
    for i = 1, raid do
        local _, _, sub = GetRaidRosterInfo(i)
        if sub and sub >= 1 and sub <= 8 and not occupied[sub] then
            occupied[sub] = true
            sig = sig + 2 ^ (sub - 1)
        end
    end
    return occupied, sig
end

local roleRanks = {}
function GF.SortMembersByRole(members, order)
    for k in pairs(roleRanks) do roleRanks[k] = nil end
    local idx = 0
    for token in tostring(order or "TANK,HEALER,DAMAGER"):gmatch("[^,]+") do
        token = token:match("^%s*(.-)%s*$")
        if token ~= "" and not roleRanks[token] then
            idx = idx + 1
            roleRanks[token] = idx
        end
    end
    table.sort(members, function(a, b)
        local ra = roleRanks[a.role or "NONE"] or 4
        local rb = roleRanks[b.role or "NONE"] or 4
        if ra ~= rb then return ra < rb end
        if a.role == "TANK" then
            local aa = a.assign == "MAINTANK" and 1 or (a.assign == "MAINASSIST" and 2 or 3)
            local ab = b.assign == "MAINTANK" and 1 or (b.assign == "MAINASSIST" and 2 or 3)
            if aa ~= ab then return aa < ab end
        end
        return (a.name or "") < (b.name or "")
    end)
    return members
end

local function applyHeaderSort(header, groupFilter, nameList)
    if header:GetAttribute("groupBy") == nil
        and header:GetAttribute("groupingOrder") == ""
        and header:GetAttribute("sortMethod") == "INDEX"
        and header:GetAttribute("groupFilter") == groupFilter
        and header:GetAttribute("nameList") == nameList then
        return
    end
    local wasShown = header:IsShown()
    if wasShown then header:Hide() end
    header:SetAttribute("groupBy", nil)
    header:SetAttribute("groupingOrder", "")
    header:SetAttribute("sortMethod", "INDEX")
    header:SetAttribute("groupFilter", groupFilter)
    header:SetAttribute("nameList", nameList)
    if wasShown then header:Show() end
end

local function unitFullName(u)
    local name, realm = UnitName(u)
    if not name or name == UNKNOWNOBJECT then return nil end
    return (realm and realm ~= "") and (name .. "-" .. realm) or name
end

function GF.ApplyRoleSort()
    if not GF.state.created then return end
    if InCombatLockdown() then
        ui.RunOutOfCombat("gfRoleSort", GF.ApplyRoleSort)
        return
    end
    local sortOn = GF.Get("gfSortByRole") and true or false
    if not sortOn then
        applyHeaderSort(GF.party, nil, nil)
        for g = 1, 8 do applyHeaderSort(GF.raid[g], GF.raid[g].groupFilter, nil) end
        return
    end
    local order = GF.Get("gfRoleOrder") or "TANK,HEALER,DAMAGER"
    local raidN = GetNumRaidMembers and GetNumRaidMembers() or 0
    if raidN > 0 then
        local list = {}
        for i = 1, raidN do
            local name, _, _, _, _, _, _, _, _, assign = GetRaidRosterInfo(i)
            if not name or name == UNKNOWNOBJECT then return end
            list[#list + 1] = {
                name = name,
                role = Suite.UnitRole and Suite.UnitRole("raid" .. i) or nil,
                assign = assign,
            }
        end
        GF.SortMembersByRole(list, order)
        for g = 1, 8 do
            local first, last = (g - 1) * 5 + 1, min(g * 5, #list)
            local chunk = {}
            for i = first, last do chunk[#chunk + 1] = list[i].name end
            applyHeaderSort(GF.raid[g], nil, table.concat(chunk, ","))
        end
    else
        local list = {}
        local partyN = GetNumPartyMembers and GetNumPartyMembers() or 0
        if (GF.Get("gfShowPlayerInParty") or partyN == 0) and UnitExists("player") then
            local name = unitFullName("player")
            if not name then return end
            list[#list + 1] = { name = name, role = Suite.UnitRole and Suite.UnitRole("player") or nil }
        end
        for i = 1, partyN do
            local u = "party" .. i
            if UnitExists(u) then
                local name = unitFullName(u)
                if not name then return end
                list[#list + 1] = { name = name, role = Suite.UnitRole and Suite.UnitRole(u) or nil }
            end
        end
        GF.SortMembersByRole(list, order)
        local names = {}
        for i = 1, #list do names[i] = list[i].name end
        applyHeaderSort(GF.party, nil, table.concat(names, ","))
        for g = 1, 8 do applyHeaderSort(GF.raid[g], nil, "") end
    end
end

function GF.PlaceGroups(force)
    if not GF.state.created or InCombatLockdown() then return end
    local sortOn = GF.Get("gfSortByRole") and true or false
    local _, sig = GF.ReadOccupied()
    if sortOn then sig = -1 end
    if not force and sig == GF.layoutSig then return end
    local started = perfStart()
    GF.layoutSig = sig
    local w, h = tonumber(GF.Get("gfWidth")) or 90, tonumber(GF.Get("gfHeight")) or 50
    local spacing, gap = tonumber(GF.Get("gfSpacing")) or 0, tonumber(GF.Get("gfGroupSpacing")) or 0
    local rows = GF.Get("gfOrientation") == "groupsInRows"
    local perLine = tonumber(GF.Get("rfGroupsPerLine")) or 5
    if perLine <= 0 then perLine = 8 end
    if sortOn then
        for g = 1, 8 do slots[g] = g end
    else
        GF.GroupSlots(occupied, slots)
    end
    local root = GF.root
    for g = 1, 8 do
        local x, y = GF.SlotOffset(slots[g], perLine, w, h, spacing, gap, rows)
        GF.raid[g]:ClearAllPoints()
        GF.raid[g]:SetPoint("TOPLEFT", root, "TOPLEFT", x, y)
    end
    GF.party:ClearAllPoints()
    GF.party:SetPoint("TOPLEFT", root, "TOPLEFT", 0, 0)
    if GF.pets then
        -- After all 8 slots: the reserved places of empty groups stay free for joiners in combat.
        local x, y = GF.SlotOffset(GF.PetSlot(perLine), perLine, w, h, spacing, gap, rows)
        GF.pets:ClearAllPoints()
        GF.pets:SetPoint("TOPLEFT", root, "TOPLEFT", x, y)
    end
    GF.sched.syncDue = GetTime() + GF.SYNC_DELAY
    perfStop("layout", started)
end

-- Sizes, header attributes, drivers and places. In combat: after combat (the last call wins).
function GF.Layout()
    if not GF.state.created then return end
    if InCombatLockdown() then
        ui.RunOutOfCombat("gfLayout", GF.Layout)
        return
    end
    local w, h = tonumber(GF.Get("gfWidth")) or 90, tonumber(GF.Get("gfHeight")) or 50
    for i = 1, #buttons do
        local b = buttons[i]
        b:SetWidth(w)
        b:SetHeight(h)
    end
    GF.ConfigureHeaders()
    GF.ApplyRoleSort()
    GF.Drivers()
    GF.PlaceGroups(true)
    GF.PinRoot()
end

-- The root takes the anchor's top-left corner, relative to UIParent, out of combat only.
function GF.PinRoot()
    local root, anchor = GF.root, GF.anchor
    if not (root and anchor) then return end
    if InCombatLockdown() then
        ui.RunOutOfCombat("gfPinRoot", GF.PinRoot)
        return
    end
    local anchorScale = anchor.GetScale and anchor:GetScale() or 1
    if root.GetScale and root:GetScale() ~= anchorScale then
        root:SetScale(anchorScale)
        root.pinX, root.pinY = nil, nil
    end
    local left, top = anchor:GetLeft(), anchor:GetTop()
    if not (left and top) then return end
    local k = anchor:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local rootK = root:GetEffectiveScale() / UIParent:GetEffectiveScale()
    left, top = left * k / rootK, top * k / rootK
    if root.pinX == left and root.pinY == top then return end
    root.pinX, root.pinY = left, top
    root:ClearAllPoints()
    root:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
end

-- The anchor moved or changed size (Edit Mode, the drag handle, RF.SyncAnchor, RF.ReapplyPosition).
function GF.AnchorMoved()
    if GF.pinning then return end
    GF.pinning = true
    GF.PinRoot()
    GF.pinning = nil
end

---------------------------------------------------------------------------------------------------
-- Live apply
---------------------------------------------------------------------------------------------------
GF.POWER_EVENTS = { "UNIT_MANA", "UNIT_RAGE", "UNIT_ENERGY", "UNIT_FOCUS", "UNIT_RUNIC_POWER", "UNIT_HAPPINESS",
    "UNIT_MAXMANA", "UNIT_MAXRAGE", "UNIT_MAXENERGY", "UNIT_MAXFOCUS", "UNIT_MAXRUNIC_POWER", "UNIT_MAXHAPPINESS" }
GF.MANA_EVENTS = { "UNIT_MANA", "UNIT_MAXMANA" }
GF.NONMANA_POWER_EVENTS = { "UNIT_RAGE", "UNIT_ENERGY", "UNIT_RUNIC_POWER", "UNIT_MAXRAGE", "UNIT_MAXENERGY",
    "UNIT_MAXRUNIC_POWER" }
GF.PET_POWER_EVENTS = { "UNIT_FOCUS", "UNIT_HAPPINESS", "UNIT_MAXFOCUS", "UNIT_MAXHAPPINESS" }

-- Power events only for resource types that can actually be drawn; aura events while stacks or dispel want them.
local function setEvents(events, list, on)
    for _, event in ipairs(list) do
        if on then events:RegisterEvent(event) else events:UnregisterEvent(event) end
    end
end
function GF.WatchEvents()
    local s, events = GF.s, GF.events
    GF.drinkMana = s.rfDrink and s.rfDrinkStyle == "mana" and true or false
    local mana = (s.gfPower or GF.drinkMana) and true or false
    local nonMana = (s.gfPower and not s.gfPowerManaOnly) and true or false
    local petPow = (nonMana and s.gfPets) and true or false
    setEvents(events, GF.MANA_EVENTS, mana)
    setEvents(events, GF.NONMANA_POWER_EVENTS, nonMana)
    setEvents(events, GF.PET_POWER_EVENTS, petPow)
    GF.watchPower = mana or nonMana
    GF.watchThreatBar = (s.gfAggro == "bar" or s.gfAggro == "bar+border") and true or false
    for _, ev in ipairs({ "UNIT_THREAT_LIST_UPDATE", "PLAYER_FOCUS_CHANGED", "UNIT_TARGET" }) do
        if GF.watchThreatBar then pcall(events.RegisterEvent, events, ev) else events:UnregisterEvent(ev) end
    end
    if GF.WantAuras() then events:RegisterEvent("UNIT_AURA") else events:UnregisterEvent("UNIT_AURA") end
end

-- Drinking does not matter in combat: drink-only walks stay off there (PLAYER_REGEN_DISABLED/ENABLED).
function GF.WantAuras()
    return GF.Auras.wanted or (GF.s and GF.s.rfDrink and not GF.inCombat) and true or false
end

-- GF.s: the settings table of the loop, read again here only (and on a profile switch, which comes here).
function GF.Apply()
    if not GF.state.created then return end
    GF.ForgetSettings()
    GF.version = GF.version + 1
    local s = cfg()
    GF.s = s
    GF.healSource = (UnitGetIncomingHeals or GF.healComm) and true or false
    if Suite.ready then
        local _, class = UnitClass("player")
        GF.Presets.Seed(s, class)
        GF.Auras.Rebuild(s)
        GF.Auras.builtFor = GF.version
    end
    for i = 1, #buttons do
        local b = buttons[i]
        GF.StyleButton(b, s)
        if b.shownFlag and b.unit then mark(b, "dUnit") end
    end
    if Suite.ready then GF.WatchEvents() end
    GF.Layout()
    if GF.UpdateRangeArrow then GF.UpdateRangeArrow() end
    if GF.UpdateTooltip then GF.UpdateTooltip() end
    if ForeverStockUIEditMode and ForeverStockUIEditMode:IsShown() and GF.SetEditPreview then
        GF.SetEditPreview(true)
    end
end

---------------------------------------------------------------------------------------------------
-- Roster
---------------------------------------------------------------------------------------------------
GF.sched = { range = 0, sweep = 0 }
local sched = GF.sched

function GF.QueueRoster()
    local now = GetTime()
    sched.rosterLatest = sched.rosterLatest or now + GF.ROSTER_MAX
    local due = now + GF.ROSTER_DELAY
    sched.rosterDue = due < sched.rosterLatest and due or sched.rosterLatest
    GF.Wake()
end

function GF.RosterPass()
    sched.rosterDue, sched.rosterLatest = nil, nil
    local started = perfStart()
    GF.ReadRanks()
    for i = 1, shownN do
        local b = shownButtons[i]
        if b.unit then
            if UnitGUID(b.unit) ~= b.guid then mark(b, "dUnit") end
            mark(b, "dLeader")
            mark(b, "dRole")
        end
    end
    if not InCombatLockdown() then
        GF.ApplyRoleSort()
        GF.PlaceGroups(false)
    end
    GF.CheckSpot()
    sched.syncDue = sched.syncDue or GetTime() + GF.SYNC_DELAY
    perfStop("roster", started)
end

-- Bounds of the shown buttons in UIParent units, for the Edit Mode anchor and the drag handle (RF.BoundsSource).
function GF.Bounds()
    local parentScale = UIParent:GetEffectiveScale()
    if editPreview and editPreview:IsShown() then
        local l, bo, r, t = editPreview:GetLeft(), editPreview:GetBottom(), editPreview:GetRight(), editPreview:GetTop()
        if l and bo and r and t then
            local k = editPreview:GetEffectiveScale() / parentScale
            return l * k, bo * k, r * k, t * k
        end
    end
    local left, bottom, right, top
    for i = 1, shownN do
        local b = shownButtons[i]
        local l, bo, r, t = b:GetLeft(), b:GetBottom(), b:GetRight(), b:GetTop()
        if l and bo and r and t then
            local k = b:GetEffectiveScale() / parentScale
            l, bo, r, t = l * k, bo * k, r * k, t * k
            left = left and min(left, l) or l
            bottom = bottom and min(bottom, bo) or bo
            right = right and max(right, r) or r
            top = top and max(top, t) or t
        end
    end
    return left, bottom, right, top
end

function GF.AnyShown()
    return shownN > 0
end
-- Strata and level of the shown buttons, for the drag handle (RF.GroupLevel, placeHandle in RaidFrames.lua).
function GF.Level()
    local strata, level = GF.root and GF.root:GetFrameStrata(), nil
    for i = 1, shownN do
        level = max(level or 0, shownButtons[i]:GetFrameLevel() or 0)
    end
    return strata, level
end

function GF.EachButton(fn)
    for i = 1, #buttons do fn(buttons[i]) end
end

---------------------------------------------------------------------------------------------------
-- Range (4 times a second over the shown buttons) and the half-second sweep
---------------------------------------------------------------------------------------------------
-- Friendly 40-yard spells (the same distance as UnitInRange): only for pets and vehicles, which UnitInRange
-- does not answer for.
GF.rangeSpells = {
    PRIEST = { 2050, 2061 }, DRUID = { 5185, 774 }, PALADIN = { 635, 19750 }, SHAMAN = { 331, 8004 },
    MAGE = { 475 },
}
function GF.PickRangeSpell()
    GF.rangeSpell, GF.rangeSpellId = nil, nil
    local _, class = UnitClass("player")
    for _, id in ipairs(GF.rangeSpells[class] or {}) do
        local name = GetSpellInfo and GetSpellInfo(id)
        if name and Suite.IsKnown(id) then
            GF.rangeSpell, GF.rangeSpellId = name, id
            return name
        end
    end
end

-- In range? The player always; offline or out of sight never. A group member (not a pet, not in a vehicle):
-- UnitInRange, which on 3.3.5 gives 1 within 40 yards and nil beyond. Pets and vehicles (UnitInRange does not
-- answer for them): a 40-yard class spell, else the interact distance out of combat; nil: unknown, the last
-- state stays.
function GF.InRange(unit, owner, combat, other)
    if UnitIsUnit(unit, "player") then return true end
    if (owner and UnitIsConnected and not UnitIsConnected(owner)) or (UnitIsVisible and not UnitIsVisible(unit)) then
        return false
    end
    if not other and UnitInRange then
        local inRange, checked = UnitInRange(unit)
        if checked ~= nil then
            if checked then return inRange and true or false end
        elseif inRange then
            return true
        else
            local spell = GF.rangeSpell and IsSpellInRange and IsSpellInRange(GF.rangeSpell, unit)
            if spell ~= nil then return spell == 1 end
            return false
        end
    end
    local spell = GF.rangeSpell and IsSpellInRange and IsSpellInRange(GF.rangeSpell, unit)
    if spell ~= nil then return spell == 1 end
    if other and not combat and CheckInteractDistance then return CheckInteractDistance(unit, 4) and true or false end
    return nil
end

local rangeCursor = 1
function GF.PollRange(full)
    if shownN == 0 then return end
    local started = perfStart()
    local combat = UnitAffectingCombat and UnitAffectingCombat("player") and true or false
    local alpha = tonumber(GF.s.gfRangeAlpha) or 0.4
    local count = (not full and shownN > 8) and ceil(shownN / 5) or shownN
    if rangeCursor > shownN then rangeCursor = 1 end
    for _ = 1, count do
        local b = shownButtons[rangeCursor]
        rangeCursor = rangeCursor < shownN and (rangeCursor + 1) or 1
        if b and b.unit and b.disp then
            local inRange = GF.InRange(b.disp, not b.isPet and b.unit or nil, combat, b.isPet or b.inVehicle)
            if inRange == true then
                b.outTicks = 0
                if b.inRange ~= true then
                    b.inRange = true
                    b:SetAlpha(1)
                    if b == GF.hovered and GF.UpdateRangeArrow then GF.UpdateRangeArrow() end
                end
            elseif inRange == false then
                if b.inRange == true then
                    local ticks = (b.outTicks or 0) + 1
                    b.outTicks = ticks
                    if ticks >= 2 then
                        b.inRange, b.outTicks = false, 0
                        b:SetAlpha(alpha)
                        if b == GF.hovered and GF.UpdateRangeArrow then GF.UpdateRangeArrow() end
                    end
                elseif b.inRange ~= false then
                    b.inRange, b.outTicks = false, 0
                    b:SetAlpha(alpha)
                    if b == GF.hovered and GF.UpdateRangeArrow then GF.UpdateRangeArrow() end
                end
            end
        end
    end
    perfStop("range", started)
end

function GF.Sweep(now)
    local started = perfStart()
    if GF.hovered and MouseIsOver and not (GF.hovered.shownFlag and MouseIsOver(GF.hovered)) then
        GF.SetHover(GF.hovered, false)
    end
    GF.CheckSpot()
    local check = GF.readyCheck
    local poll = check.active and (check.canSee or check.confirmed) and GetReadyCheckStatus
    for i = 1, shownN do
        local b = shownButtons[i]
        if b.unit then
            if (b.healW or 0) > 0 or (b.healOtherW or 0) > 0 or (b.absorbW or 0) > 0 then
                mark(b, "dHeal")
            end
            if not b.isPet then
                if UnitIsAFK and (UnitIsAFK(b.unit) and true or false) ~= (b.afkSeen or false) then mark(b, "dS") end
                if (b.dead or b.resSeen) and (GF.IncomingRes(b.unit, b.nameRaw) ~= (b.resSeen or false)) then
                    mark(b, "dS")
                end
                if poll and b.guid then
                    local value = GetReadyCheckStatus(b.unit)
                    if (value == "ready" or value == "notready") and check.status[b.guid] ~= value then
                        check.status[b.guid] = value
                        mark(b, "dReady")
                    end
                end
            end
        end
    end
    perfStop("sweep", started)
end

local driver = CreateFrame("Frame")
driver:Hide()
GF.driver = driver
driver:SetScript("OnUpdate", function(_, elapsed)
    local now = GetTime()
    if shownN <= 0 and qn == 0 and aqn == 0 and not sched.rosterDue and not sched.syncDue and not sched.healCheck
        and not GF.readyCheck.hideAt then
        GF.awake = false
        driver:Hide()
        return
    end
    if not InCombatLockdown() and ui.EditMode and ui.EditMode.IsDragging and ui.EditMode.IsDragging() then
        GF.PinRoot()
    end
    if sched.rosterDue and now >= sched.rosterDue then GF.RosterPass() end
    if sched.healCheck and now >= sched.healCheck then
        sched.healCheck = nil
        for i = 1, shownN do
            local b = shownButtons[i]
            if b.unit and not b.dead and b.connected ~= false
                and ((b.hCur or 0) < (b.hMax or 1) or (b.healW or 0) > 0 or (b.healOtherW or 0) > 0) then
                mark(b, "dHeal")
            end
        end
    end
    if qn > 0 then process(now) end
    if aqn > 0 and (not sched.auraDue or now >= sched.auraDue) then processAuras(now) end
    if sched.syncDue and now >= sched.syncDue then
        sched.syncDue = nil
        if not InCombatLockdown() then
            local started = perfStart()
            GF.SyncAnchor(true)
            perfStop("layout", started)
        end
    end
    if GF.readyCheck.hideAt then GF.TickReady(now) end
    sched.range, sched.sweep = sched.range + elapsed, sched.sweep + elapsed
    local rangeStep = shownN > 8 and 0.05 or 0.25
    if sched.range >= rangeStep then
        sched.range = 0
        GF.PollRange()
    end
    if sched.sweep >= 0.5 then
        sched.sweep = 0
        GF.Sweep(now)
    end
end)

---------------------------------------------------------------------------------------------------
-- Events: one dispatcher. Unit events find the button through the token map (and the vehicle map).
---------------------------------------------------------------------------------------------------
local unitFields = {
    UNIT_HEALTH = "dH", UNIT_MAXHEALTH = "dH", UNIT_HEAL_PREDICTION = "dHeal",
    UNIT_ABSORB_AMOUNT_CHANGED = "dHeal", UNIT_DISPLAYPOWER = "dPowType", UNIT_NAME_UPDATE = "dN",
    UNIT_THREAT_SITUATION_UPDATE = nil, PLAYER_FLAGS_CHANGED = "dS", INCOMING_RESURRECT_CHANGED = "dS", UNIT_AURA = "dAura",
    UNIT_ENTERED_VEHICLE = "dUnit", UNIT_EXITED_VEHICLE = "dUnit", UNIT_PET = "dUnit",
}
for _, event in ipairs(GF.POWER_EVENTS) do unitFields[event] = "dP" end
GF.unitFields = unitFields

local function onUnit(field, unit)
    if not unit then return end
    local b = unitMap[unit]
    if b then mark(b, field) end
    b = vehicleMap[unit]
    if b and b.inVehicle then mark(b, field) end
end
GF.OnUnit = onUnit

local function markDrinking()
    for i = 1, shownN do
        local b = shownButtons[i]
        if b.drinking then mark(b, "dAura") end
    end
end

local handlers = {
    PLAYER_TARGET_CHANGED = function()
        GF.MarkAll("dTarget")
        if GF.watchThreatBar then GF.MarkAll("dT") end
    end,
    UNIT_THREAT_SITUATION_UPDATE = function(unit)
        if unit then onUnit("dT", unit) else GF.MarkAll("dT") end
    end,
    UNIT_THREAT_LIST_UPDATE = function() if GF.watchThreatBar then GF.MarkAll("dT") end end,
    PLAYER_FOCUS_CHANGED = function() if GF.watchThreatBar then GF.MarkAll("dT") end end,
    UNIT_TARGET = function(unit) if GF.watchThreatBar and unit == "target" then GF.MarkAll("dT") end end,
    RAID_TARGET_UPDATE = function() GF.MarkAll("dIcon") end,
    PLAYER_ROLES_ASSIGNED = function()
        GF.MarkAll("dRole")
        if GF.Get("gfSortByRole") then GF.QueueRoster() end
    end,
    LFG_ROLE_UPDATE = function()
        GF.MarkAll("dRole")
        if GF.Get("gfSortByRole") then GF.QueueRoster() end
    end,
    PARTY_MEMBER_ENABLE = function() GF.MarkAll("dH") end,
    PARTY_MEMBER_DISABLE = function() GF.MarkAll("dH") end,
    PLAYER_REGEN_DISABLED = function()
        GF.inCombat = true
        if GF.hovered and GF.UpdateTooltip then GF.UpdateTooltip() end
        if not GF.WantAuras() then GF.events:UnregisterEvent("UNIT_AURA") end
        if GF.Auras.combatSensitive then
            -- missing buffs shrink or go (out of combat only): every frame again
            GF.MarkAll("dAura")
        else
            markDrinking()   -- the drink label goes
        end
    end,
    UNIT_CONNECTION = function(unit)
        onUnit("dH", unit)
        onUnit("dS", unit)
    end,
    UNIT_FLAGS = function(unit)
        onUnit("dS", unit)
        local b = unit and unitMap[unit]
        if b and b.drinking then mark(b, "dAura") end
    end,
    PLAYER_LOGIN = function() GF.Login() end,
    PLAYER_ENTERING_WORLD = function()
        GF.HookHealComm()
        GF.HookResComm()
        if GF.state.created then
            if not GF.state.enteredWorld then
                GF.state.enteredWorld = true
                if shownN == 0 then GF.RefreshHeaders() end
            end
            GF.PinRoot()
        end
        GF.QueueRoster()
    end,
    UI_SCALE_CHANGED = function()
        if GF.state.created then GF.PinRoot() end
    end,
}
for _, event in ipairs({ "PARTY_MEMBERS_CHANGED", "RAID_ROSTER_UPDATE", "PARTY_LEADER_CHANGED" }) do
    handlers[event] = GF.QueueRoster
end
handlers.PLAYER_REGEN_ENABLED = function()
    GF.inCombat = false
    if GF.WantAuras() then GF.events:RegisterEvent("UNIT_AURA") end
    -- Only missing buffs change with the end of combat (drinking starts later, with its own aura event).
    if GF.Auras.combatSensitive then GF.MarkAll("dAura") end
    GF.QueueRoster()
end
for _, event in ipairs({ "READY_CHECK", "READY_CHECK_CONFIRM", "READY_CHECK_FINISHED" }) do
    handlers[event] = function(unit, ready) GF.ReadyEvent(event, unit, ready) end
end
local function markDamagedHeals()
    for i = 1, shownN do
        local b = shownButtons[i]
        if b.unit and not b.dead and b.connected ~= false
            and ((b.hCur or 0) < (b.hMax or 1) or (b.healW or 0) > 0 or (b.healOtherW or 0) > 0) then
            mark(b, "dHeal")
        end
    end
end
for _, event in ipairs({ "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_SUCCEEDED",
    "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP" }) do
    local isStart = event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_CHANNEL_START"
    handlers[event] = function(unit)
        if not (UnitGetIncomingHeals and not GF.healPredictionSeen and unit and (unit == "player" or unitMap[unit])) then
            return
        end
        markDamagedHeals()
        if isStart and unit == "player" then
            sched.healCheck = GetTime() + 0.12
            if not GF.awake then GF.Wake() end
        end
    end
end
GF.handlers = handlers

local events = CreateFrame("Frame")
GF.events = events
local manaEvents = { UNIT_MANA = true, UNIT_MAXMANA = true }
events:SetScript("OnEvent", function(_, event, unit, arg2)
    -- Without the own frames (off, or headers failed) only the login is wanted here.
    if not GF.state.created and event ~= "PLAYER_LOGIN" then return end
    local started = perfStart()
    local field = unitFields[event]
    if field then
        if event == "UNIT_HEAL_PREDICTION" then GF.healPredictionSeen = true end
        onUnit(field, unit)
        if manaEvents[event] and GF.drinkMana then
            local b = unit and unitMap[unit]
            if b and b.drinking then mark(b, "dAura") end
        elseif started and field == "dAura" then
            local b = unit and unitMap[unit]
            if b and not b.auraSince then b.auraSince = GetTime() end
        end
    else
        local handler = handlers[event]
        if handler then handler(unit, arg2) end
    end
    if started then
        perf.events[event] = (perf.events[event] or 0) + 1
        perfStop("dispatch", started)
    end
end)
-- pcall: some of these events may be unknown to this client (UNIT_CONNECTION, UNIT_HEAL_PREDICTION, ...).
-- Power and aura events are registered by GF.WatchEvents only while something draws them.
local watched = { UNIT_AURA = true, UNIT_THREAT_LIST_UPDATE = true, PLAYER_FOCUS_CHANGED = true, UNIT_TARGET = true }
for _, event in ipairs(GF.POWER_EVENTS) do watched[event] = true end
for event in pairs(unitFields) do
    if not watched[event] then pcall(events.RegisterEvent, events, event) end
end
for event in pairs(handlers) do pcall(events.RegisterEvent, events, event) end

-- No own frames: only PLAYER_LOGIN stays (the anchor and the client setting are looked after there).
function GF.Quiet()
    events:UnregisterAllEvents()
    events:RegisterEvent("PLAYER_LOGIN")
end

function GF.ReadyEvent(event, unit, ready)
    GF.ReadyCheckEvent(event, unit, ready)
    if event == "READY_CHECK" then GF.SetReadyAlpha(1) end
    GF.MarkAll("dReady")
end

---------------------------------------------------------------------------------------------------
-- Incoming heals: the client's UnitGetIncomingHeals, else LibHealComm-4.0 when another addon loaded it
---------------------------------------------------------------------------------------------------
local function healTargets(_, _, _, _, _, ...)
    for i = 1, select("#", ...) do
        local b = guidMap[(select(i, ...))]
        if b then mark(b, "dHeal") end
    end
end
local function healModifier(_, guid)
    local b = guid and guidMap[guid]
    if b then mark(b, "dHeal") end
end

function GF.HookHealComm()
    if GF.healComm or not LibStub or not GF.state.created then return end
    local lib = LibStub("LibHealComm-4.0", true)
    if not (lib and lib.RegisterCallback) then return end
    GF.healComm = lib
    GF.healSource = true
    for _, name in ipairs({ "HealComm_HealStarted", "HealComm_HealUpdated", "HealComm_HealDelayed", "HealComm_HealStopped" }) do
        lib.RegisterCallback(GF, name, healTargets)
    end
    lib.RegisterCallback(GF, "HealComm_ModifierChanged", healModifier)
    lib.RegisterCallback(GF, "HealComm_GUIDDisappeared", healModifier)
end

local function markResByName(name)
    for i = 1, shownN do
        local b = shownButtons[i]
        if b.unit and not b.isPet and (not name or b.nameRaw == name or UnitName(b.unit) == name) then
            if b.dead or b.resSeen then mark(b, "dS") end
        end
    end
end
local function resStartEnd(_, _, arg2, arg3)
    markResByName(type(arg3) == "string" and arg3 or (type(arg2) == "string" and arg2 or nil))
end
local function resBySender(_, sender)
    markResByName(sender)
end

function GF.HookResComm()
    if GF.resComm or not LibStub or not GF.state.created then return end
    local lib = LibStub("LibResComm-1.0", true)
    if not (lib and lib.RegisterCallback) then return end
    GF.resComm = lib
    lib.RegisterCallback(GF, "ResComm_ResStart", resStartEnd)
    lib.RegisterCallback(GF, "ResComm_ResEnd", resStartEnd)
    lib.RegisterCallback(GF, "ResComm_Ressed", resBySender)
    lib.RegisterCallback(GF, "ResComm_ResExpired", resBySender)
end

---------------------------------------------------------------------------------------------------
-- The client's party and raid frames: hidden only when our headers exist, out of combat, back only by /reload
---------------------------------------------------------------------------------------------------
local hider = CreateFrame("Frame")
hider:Hide()
GF.hider = hider

local function quietOne(f)
    if type(f) == "table" and f.UnregisterAllEvents then f:UnregisterAllEvents() end
end
local function bury(frame, kind)
    if not frame then return end
    quietOne(frame)
    quietOne(frame.healthBar)
    quietOne(frame.healthbar)
    quietOne(frame.manabar)
    quietOne(frame.castBar)
    quietOne(frame.spellbar)
    quietOne(frame.BuffFrame)
    quietOne(frame.PetFrame)
    frame:Hide()
    if frame.GetParent and frame:GetParent() ~= hider then frame:SetParent(hider) end
    GF.state.hidden[kind] = true
end

-- The client's buttons already made stop listening (new ones: after the hooked client updates).
local function quietEach(...)
    for i = 1, select("#", ...) do quietOne(select(i, ...)) end
end
local function quietChildren(frame)
    if frame and frame.GetChildren then quietEach(frame:GetChildren()) end
end

function GF.StockTouched()
    if GF.state.hiding then return end
    ui.RunOutOfCombat("gfHideStock", GF.HideStock)
end

function GF.HookStock()
    for _, name in ipairs({ "CompactRaidFrameContainer_TryUpdate", "CompactRaidFrameManager_UpdateContainerVisibility" }) do
        if not GF.state.hooked[name] and type(_G[name]) == "function" then
            GF.state.hooked[name] = true
            hooksecurefunc(name, GF.StockTouched)
        end
    end
end

function GF.HideStock()
    local state = GF.state
    if not state.created or state.hiding then return end
    if InCombatLockdown() then
        ui.RunOutOfCombat("gfHideStock", GF.HideStock)
        return
    end
    state.hiding = true
    local s = cfg()
    if s.gfHideParty then
        for i = 1, 4 do
            bury(_G["PartyMemberFrame" .. i], "party")
            bury(_G["PartyMemberFrame" .. i .. "PetFrame"], "party")
        end
        bury(_G.PartyMemberBackground, "party")
        quietChildren(_G.CompactPartyFrame)
        bury(_G.CompactPartyFrame, "party")
    end
    if s.gfHideRaid then
        local set = _G.CompactRaidFrameManager_SetSetting
        if type(set) == "function" and not state.clientSetting then
            local saved = GF.ClientSettingStore(true)
            local before = saved.before or GF.ClientIsShown()
            state.clientSetting = pcall(set, "IsShown", "0") and "set" or "failed"
            if state.clientSetting == "set" then saved.before = before or "1" end
        end
        quietChildren(_G.CompactRaidFrameContainer)
        bury(_G.CompactRaidFrameContainer, "raid")
    end
    if s.gfHideManager then bury(_G.CompactRaidFrameManager, "manager") end
    GF.HookStock()
    state.hiding = nil
end

-- The client's own "shown" setting of its raid frames: what it was before ForeverUI set "0" is kept per character
-- (ForeverStockUIDB.gfClientRaid["Name - Realm"].before) and goes back when the client frames are wanted again.
function GF.ClientSettingStore(create)
    local db = ui.Settings()
    local key = Suite.CharKey and Suite.CharKey() or ((UnitName("player") or "?") .. " - " .. (GetRealmName() or "?"))
    db.gfClientRaidHidden = nil   -- the account-wide flag of the first build
    if not db.gfClientRaid then
        if not create then return nil end
        db.gfClientRaid = {}
    end
    local saved = db.gfClientRaid[key]
    if not saved and create then
        saved = {}
        db.gfClientRaid[key] = saved
    end
    return saved, db.gfClientRaid, key
end

-- The client's value now (nil when the client has no getter).
function GF.ClientIsShown()
    local get = _G.CompactRaidFrameManager_GetSetting
    if type(get) ~= "function" then return nil end
    local ok, value = pcall(get, "IsShown")
    if ok and value ~= nil then return tostring(value) end
end

function GF.RestoreClientSetting()
    local saved, all, key = GF.ClientSettingStore(false)
    if not (saved and saved.before) then return end
    if GF.state.created and GF.Get("gfHideRaid") then return end
    local set = _G.CompactRaidFrameManager_SetSetting
    if type(set) ~= "function" then return end
    if InCombatLockdown() then
        ui.RunOutOfCombat("gfRestoreClient", GF.RestoreClientSetting)
        return
    end
    if pcall(set, "IsShown", saved.before) then
        all[key] = nil
    end
end

-- Toggle switch to Blizzard's stock party and raid frames (takes /reload to restore un-registered events).
function GF.UseStockFrames()
    local s = cfg()
    if s.gfEnabled then
        s.gfBeforeStock = { party = s.gfHideParty, raid = s.gfHideRaid, manager = s.gfHideManager }
    end
    s.gfUseStockFrames = true
    s.gfEnabled = false
    s.gfHideParty = false
    s.gfHideRaid = false
    s.gfHideManager = false
    local saved = GF.ClientSettingStore(true)
    if not saved.before or saved.before == "0" then saved.before = "1" end
    GF.state.askedFor = false
    if not GF.state.created then GF.RestoreClientSetting() end
    ui.Fire("OptionsRefresh", "groupframes")
    GF.AskReload(false)
    return true
end

-- Switch back to ForeverUI's own party and raid frames.
function GF.UseOwnFrames()
    local s = cfg()
    s.gfEnabled = true
    GF.ApplyEnabled()
    ui.Fire("OptionsRefresh", "groupframes")
    if GF.state.created then
        GF.ApplyHiding()
    end
    return true
end

-- Checkbox handler for gfUseStockFrames (toggleable both ways, stays active via ignoreEnable).
function GF.ApplyStockToggle(_, value)
    if value == nil then value = GF.Get("gfUseStockFrames") and true or false end
    if value then
        return GF.UseStockFrames()
    else
        return GF.UseOwnFrames()
    end
end

GF.RELOAD_TEXT = {
    stock = L("Нужна перезагрузка интерфейса, чтобы вернуть фреймы клиента.",
        "A UI reload is needed to bring the client's frames back."),
    module = L("Нужна перезагрузка интерфейса, чтобы включить или выключить свои фреймы группы и рейда.",
        "A UI reload is needed to turn the own party and raid frames on or off."),
}
function GF.AskReload(module)
    if not StaticPopupDialogs then return end
    local dialog = StaticPopupDialogs.FOREVERUI_GROUP_RELOAD or {
        button1 = L("Перезагрузить", "Reload"), button2 = L("Позже", "Later"),
        OnAccept = function() ReloadUI() end, timeout = 0, whileDead = 1, hideOnEscape = 1,
    }
    dialog.text = module and GF.RELOAD_TEXT.module or GF.RELOAD_TEXT.stock
    StaticPopupDialogs.FOREVERUI_GROUP_RELOAD = dialog
    StaticPopup_Show("FOREVERUI_GROUP_RELOAD")
end

-- Option apply of gfHideParty/Raid/Manager: hiding works now, bringing back needs /reload.
function GF.ApplyHiding()
    local s, hidden = cfg(), GF.state.hidden
    if (hidden.party and not s.gfHideParty) or (hidden.raid and not s.gfHideRaid)
        or (hidden.manager and not s.gfHideManager) then
        GF.AskReload()
    end
    if GF.state.created then ui.RunOutOfCombat("gfHideStock", GF.HideStock) end
end

-- Option apply of gfEnabled (and every profile switch): the switch between the modules takes a reload. Asked
-- once per wanted value; nothing is asked when the value matches what is on screen (state.startedWith: own frames
-- made or not; a failed creation counts as "not").
function GF.ApplyEnabled()
    local state = GF.state
    if state.startedWith == nil then return end   -- before ConfigLoaded
    local want = GF.Get("gfEnabled") and true or false
    local s = cfg()
    if want and type(s.gfBeforeStock) == "table" then
        local previous = s.gfBeforeStock
        s.gfHideParty, s.gfHideRaid = previous.party ~= false, previous.raid ~= false
        s.gfHideManager, s.gfBeforeStock = previous.manager == true, nil
    elseif want and s.gfUseStockFrames and not s.gfHideRaid and not s.gfHideParty then
        s.gfHideParty, s.gfHideRaid = true, true
    end
    s.gfUseStockFrames = not want
    if want == state.startedWith then
        state.askedFor = nil
        return
    end
    if state.askedFor == want then return end
    if want and state.reason and state.reason:find("headers failed", 1, true) then return end
    state.askedFor = want
    GF.AskReload(true)
end

---------------------------------------------------------------------------------------------------
-- Login
---------------------------------------------------------------------------------------------------
function GF.Login()
    GF.InitAnchor()
    GF.state.clientReady = true
    GF.RestoreClientSetting()
    if not GF.state.created or GF.state.loggedIn then return end
    GF.state.loggedIn = true
    GF.Wake()   -- the pass, range poll and sweep read the profile: only after login
    GF.PickRangeSpell()
    GF.HookHealComm()
    GF.HookResComm()
    if Suite.HookGroupTalents then Suite.HookGroupTalents() end
    GF.Apply()
    GF.RefreshHeaders()
    local CC = ui.ClickCast
    if CC and CC.Attach then
        for i = 1, #buttons do CC.Attach(buttons[i]) end
    end
    GF.ReadRanks()
    ui.RunOutOfCombat("gfHideStock", GF.HideStock)
    GF.QueueRoster()
end

ui.RegisterCallback("ConfigLoaded", function() GF.Create() end, "GroupFramesCreate")
ui.RegisterCallback("SuiteProfileChanged", function()
    -- Always: a profile switched at login may want the other module (gfEnabled) -> reload.
    GF.ApplyEnabled()
    if not GF.state.created then return end
    GF.Apply()
    GF.ApplyHiding()
end, "GroupFramesProfile")
ui.RegisterCallback("SuiteSpellsChanged", function() GF.PickRangeSpell() end, "GroupFramesSpells")
-- Spells and talents change what I dispel and the spell names: only rebuild if tree or dispels changed.
local function aurasAgain()
    if not (GF.state.created and GF.state.loggedIn and GF.s) then return end
    if GF.Auras.specKey == GF.Auras.SpecKey() then return end
    GF.Auras.Rebuild(GF.s)
    GF.Auras.builtFor = GF.version
    GF.WatchEvents()
    GF.MarkAll("dAura")
end
-- The suite may log in after the frames did (event order): a full apply then seeds the lists, makes the look-up
-- tables and the events with the profile builders done.
ui.RegisterCallback("SuiteReady", function()
    if GF.state.created and GF.state.loggedIn then GF.Apply() end
end, "GroupFramesAurasReady")
ui.RegisterCallback("SuiteTalentsChanged", aurasAgain, "GroupFramesAurasTalents")
ui.RegisterCallback("SuiteRoleChanged", function(unit, guid)
    if not GF.state.created then return end
    local b = (unit and unitMap[unit]) or (guid and guidMap[guid])
    if b then
        mark(b, "dRole")
        if GF.Get("gfSortByRole") then GF.QueueRoster() end
    elseif guid then
        for i = 1, shownN do
            local btn = shownButtons[i]
            if btn.guid == guid then mark(btn, "dRole") end
        end
    end
end, "GroupFramesRole")

local late = CreateFrame("Frame")
late:RegisterEvent("ADDON_LOADED")
late:SetScript("OnEvent", function()
    if GF.state.clientReady then GF.RestoreClientSetting() end
    if not GF.state.created then return end
    GF.HookHealComm()
    GF.HookResComm()
    if Suite.HookGroupTalents then Suite.HookGroupTalents() end
    if GF.state.hidden.raid or GF.state.hidden.party then GF.HookStock() end
end)

---------------------------------------------------------------------------------------------------
-- /fuigroup: state, API, the button under the cursor; /fuigroup perf: timing (ASCII)
---------------------------------------------------------------------------------------------------
local function yes(value) return value and "yes" or "no" end

function GF.ButtonUnder()
    local frame = GetMouseFocus and GetMouseFocus()
    for _ = 1, 6 do
        if not frame then return nil end
        if frame.gfButton then return frame end
        frame = frame.GetParent and frame:GetParent()
    end
end

function GF.Report()
    local state, lines = GF.state, {}
    lines[1] = ("state: gfEnabled=%s created=%s reason=%s logged in=%s"):format(
        yes(GF.Get("gfEnabled")), yes(state.created), tostring(state.reason or "-"), yes(state.loggedIn))
    local parts = {}
    if state.created then
        for _, header in ipairs(GF.HeaderList()) do
            local shown = 0
            for i = 1, #buttons do
                if buttons[i].header == header and buttons[i].shownFlag then shown = shown + 1 end
            end
            parts[#parts + 1] = ("%s %d/%d%s"):format(header:GetName():gsub("ForeverStockUIGroup", ""), shown,
                header.count, header:IsVisible() and "" or " hidden")
        end
    end
    lines[2] = "headers: " .. (#parts > 0 and table.concat(parts, ", ") or "none")
        .. (state.petsReason and (" | pets: " .. state.petsReason) or "")
    lines[3] = ("client frames hidden: party=%s raid=%s manager=%s client setting=%s, hooks=%d"):format(
        yes(state.hidden.party), yes(state.hidden.raid), yes(state.hidden.manager), tostring(state.clientSetting or "-"),
        (function() local n = 0 for _ in pairs(state.hooked) do n = n + 1 end return n end)())
    lines[4] = ("api: UnitGetIncomingHeals=%s UnitGetTotalAbsorbs=%s LibHealComm=%s LibGroupTalents=%s UnitInRange=%s "
        .. "UnitHasVehicleUI=%s range spell=%s pet header=%s"):format(yes(UnitGetIncomingHeals), yes(UnitGetTotalAbsorbs),
        yes(GF.healComm), yes(Suite.GroupTalents and Suite.GroupTalents()), yes(UnitInRange), yes(UnitHasVehicleUI),
        tostring(GF.rangeSpellId or (GF.rangeSpell and "?") or "-"), yes(GF.pets))
    local b = GF.ButtonUnder()
    if b then
        local disp = b.disp or b.unit
        lines[5] = ("button %s: unit=%s shows=%s guid=%s vehicle=%s health=%s/%s power=%s inRange=%s UnitInRange=%s "
            .. "threat=%s role=%s queued=%s"):format(tostring(b:GetName()), tostring(b.unit), tostring(disp),
            tostring(b.guid), yes(b.inVehicle), tostring(b.hCur), tostring(b.hMax), yes(b.powerOn), tostring(b.inRange),
            tostring(disp and UnitInRange and UnitInRange(disp)), tostring(disp and UnitThreatSituation
            and UnitThreatSituation(disp)), tostring(b.role or "-"), yes(b.queued))
        lines[6] = GF.Auras.Describe(b)
    else
        lines[5] = "button under the cursor: none (hover a group frame and type /fuigroup again)"
    end
    lines[#lines + 1] = GF.Stacks.Describe()
    for _, line in ipairs(lines) do ui.Print(line) end
    return lines
end

local perfTimer = CreateFrame("Frame")
GF.PERF_LIMIT = 60
function GF.PerfReport()
    local seconds = max(0.001, GetTime() - perf.started)
    local lines = { ("perf: %.1f s, %d buttons, %d shown"):format(seconds, #buttons,
        (function() local n = 0 for i = 1, #buttons do if buttons[i].shownFlag then n = n + 1 end end return n end)()) }
    lines[#lines + 1] = ("  fps %.1f, worst frame %.1f ms, garbage %.1f KB/s"):format(perf.frames / seconds,
        perf.worstFrame * 1000, perf.kb / seconds)
    lines[#lines + 1] = ("  aura walks %d (%.1f/s), skipped %d, frames out of budget %d, aura delay avg %.0f ms max %.0f ms")
        :format(perf.walks, perf.walks / seconds, perf.skips, perf.budgetOut,
        perf.delayN > 0 and perf.delay / perf.delayN * 1000 or 0, perf.delayMax * 1000)
    for _, part in ipairs({ "dispatch", "pass", "health", "heal", "power", "auras", "dispel", "stacks", "ticker", "range",
        "roster", "layout", "sweep" }) do
        local entry = perf.parts[part]
        if entry then
            lines[#lines + 1] = ("  %s: %.2f ms/s, %d calls, worst %.3f ms"):format(part, entry.ms / seconds, entry.n,
                entry.worst)
        end
    end
    local list = {}
    for event, count in pairs(perf.events) do list[#list + 1] = { event, count } end
    table.sort(list, function(a, c) return a[2] > c[2] end)
    for i = 1, math.min(8, #list) do lines[#lines + 1] = ("  %s: %.1f/s"):format(list[i][1], list[i][2] / seconds) end
    return lines
end

function GF.TogglePerf()
    if perf.on then
        perf.on = false
        perfTimer:SetScript("OnUpdate", nil)
        perf.kb = max(0, collectgarbage("count") - perf.kbStart)
        for _, line in ipairs(GF.PerfReport()) do ui.Print(line) end
        return false
    end
    perf.on, perf.started = true, GetTime()
    for k in pairs(perf.parts) do perf.parts[k] = nil end
    for k in pairs(perf.events) do perf.events[k] = nil end
    perf.walks, perf.skips, perf.budgetOut, perf.delay, perf.delayN, perf.delayMax = 0, 0, 0, 0, 0, 0
    perf.frames, perf.worstFrame, perf.kb, perf.kbStart = 0, 0, 0, collectgarbage("count")
    ui.Print(("perf: measuring for %d s (/fuigroup perf again stops)"):format(GF.PERF_LIMIT))
    perfTimer:SetScript("OnUpdate", function(_, elapsed)
        perf.frames = perf.frames + 1
        if elapsed > perf.worstFrame then perf.worstFrame = elapsed end
        if GetTime() - perf.started >= GF.PERF_LIMIT then GF.TogglePerf() end
    end)
    return true
end

-- Edit Mode live preview for GroupFrames using real GF.BuildButton / GF.StyleButton / GF.Stacks
local editPreview, savedSoloAlpha
GF.editPreviewMode = "party"

function GF.GetEditPreviewTemplate()
    return GF.editPreviewMode or "party"
end

function GF.SetEditPreviewTemplate(mode)
    GF.editPreviewMode = mode or "party"
    if ForeverStockUIEditMode and ForeverStockUIEditMode:IsShown() then
        GF.SetEditPreview(true)
    end
end

local PREVIEW_ROSTER = {
    { name = "Танк", en = "Tank", class = "WARRIOR", hp = 1.0, role = "TANK", leader = true, target = true, pws = true },
    { name = "Лекарь", en = "Healer", class = "PRIEST", hp = 0.84, role = "HEALER", dispel = 1, drink = true },
    { name = "Маг", en = "Mage", class = "MAGE", hp = 0.62, role = "DAMAGER", heal = 0.16, aggro = 3, mark = true },
    { name = "Разбойник", en = "Rogue", class = "ROGUE", hp = 0.95, role = "DAMAGER", dispel = 8 },
    { name = "Охотник", en = "Hunter", class = "HUNTER", hp = 0.48, role = "DAMAGER", debuff = true },
    { name = "Паладин", en = "Paladin", class = "PALADIN", hp = 1.0, role = "TANK", pws = true },
    { name = "Друид", en = "Druid", class = "DRUID", hp = 0.91, role = "HEALER", dispel = 2 },
    { name = "Чернокнижник", en = "Warlock", class = "WARLOCK", hp = 0.76, role = "DAMAGER" },
    { name = "Шаман", en = "Shaman", class = "SHAMAN", hp = 0.88, role = "HEALER" },
    { name = "Рыцарь", en = "DK", class = "DEATHKNIGHT", hp = 0.72, role = "DAMAGER", aggro = 2 },
    { name = "Воин", en = "Warrior", class = "WARRIOR", hp = 0.94, role = "DAMAGER" },
    { name = "Жрец", en = "Priest", class = "PRIEST", hp = 0.85, role = "HEALER" },
    { name = "Маг", en = "Mage", class = "MAGE", hp = 0.67, role = "DAMAGER", debuff = true },
    { name = "Паладин", en = "Paladin", class = "PALADIN", hp = 0.98, role = "DAMAGER" },
    { name = "Друид", en = "Druid", class = "DRUID", hp = 0.59, role = "DAMAGER", heal = 0.12 },
    { name = "Охотник", en = "Hunter", class = "HUNTER", hp = 0.82, role = "DAMAGER" },
    { name = "Разбойник", en = "Rogue", class = "ROGUE", hp = 0.90, role = "DAMAGER" },
    { name = "Шаман", en = "Shaman", class = "SHAMAN", hp = 0.74, role = "DAMAGER" },
    { name = "Чернокнижник", en = "Warlock", class = "WARLOCK", hp = 0.81, role = "DAMAGER" },
    { name = "Рыцарь", en = "DK", class = "DEATHKNIGHT", hp = 0.92, role = "DAMAGER" },
    { name = "Воин", en = "Warrior", class = "WARRIOR", hp = 0.79, role = "DAMAGER" },
    { name = "Жрец", en = "Priest", class = "PRIEST", hp = 0.96, role = "HEALER" },
    { name = "Друид", en = "Druid", class = "DRUID", hp = 0.65, role = "DAMAGER" },
    { name = "Маг", en = "Mage", class = "MAGE", hp = 0.87, role = "DAMAGER" },
    { name = "Паладин", en = "Paladin", class = "PALADIN", hp = 0.93, role = "HEALER" },
}
local PREVIEW_IND_LIST = {
    { key = "buff1", id = 1243, order = 1, icon = "Interface\\Icons\\Spell_Holy_WordFortitude", duration = 1800, expiration = 0, start = 0, count = 0, harm = false, isMine = true },
    { key = "buff2", id = 139, order = 2, icon = "Interface\\Icons\\Spell_Holy_Renew", duration = 15, expiration = 0, start = 0, count = 0, harm = false, isMine = true },
    { key = "buff3", id = 33076, order = 3, icon = "Interface\\Icons\\Spell_Holy_PrayerOfMendingtga", duration = 30, expiration = 0, start = 0, count = 5, harm = false, isMine = true },
}
local PREVIEW_IND_DEBUFF_LIST = {
    { key = "deb1", id = 589, order = 1, icon = "Interface\\Icons\\Spell_Shadow_ShadowWordPain", duration = 18, expiration = 0, start = 0, count = 0, harm = true, glow = true, dispelType = "Magic" },
    { key = "buff1", id = 1243, order = 2, icon = "Interface\\Icons\\Spell_Holy_WordFortitude", duration = 1800, expiration = 0, start = 0, count = 0, harm = false, isMine = true },
    { key = "buff2", id = 139, order = 3, icon = "Interface\\Icons\\Spell_Holy_Renew", duration = 15, expiration = 0, start = 0, count = 0, harm = false, isMine = true },
}

local previewing
function GF.SetEditPreview(on)
    if previewing then return end
    local inRealGroup = ((GetNumPartyMembers and GetNumPartyMembers() or 0) > 0)
        or ((GetNumRaidMembers and GetNumRaidMembers() or 0) > 0)
    local emEntry = ui.EditMode and ui.EditMode.Entry and ui.EditMode.Entry("ForeverStockUIRaidAnchor")
    if not GF.Get("gfEnabled") or not on or not ForeverStockUIRaidAnchor
        or not (GF.BuildButton and GF.StyleButton and GF.LayoutBars) or inRealGroup then
        if editPreview then editPreview:Hide() end
        if emEntry then emEntry.boundsOnly = nil; emEntry.bounds = nil end
        if savedSoloAlpha ~= nil and GF.party and GF.party.SetAlpha then
            GF.party:SetAlpha(savedSoloAlpha)
            savedSoloAlpha = nil
        end
        return
    end
    previewing = true
    if GF.party and GF.party.SetAlpha then
        if savedSoloAlpha == nil then savedSoloAlpha = GF.party:GetAlpha() or 1 end
        GF.party:SetAlpha(0)
    end
    if not editPreview then
        editPreview = CreateFrame("Frame", "ForeverStockUIGroupPreview", UIParent)
        editPreview:SetFrameStrata("LOW")
        editPreview:EnableMouse(false)
        editPreview.cells = {}
    end
    local s = GF.Settings()
    local w = tonumber(s.gfWidth) or 90
    local h = tonumber(s.gfHeight) or 50
    local gap = tonumber(s.gfSpacing) or 0
    local gGap = tonumber(s.gfGroupSpacing) or 0
    local horiz = s.gfOrientation == "groupsInRows" or s.gfOrientation == "horizontal"
    local mode = GF.editPreviewMode or "party"
    local totalCount = mode == "raid25" and 25 or mode == "raid10" and 10 or 5
    local numGroups = math.ceil(totalCount / 5)
    local now = GetTime()
    local rf = RF
    if GF.Auras and GF.Auras.builtFor == nil and GF.Auras.Rebuild then
        GF.Auras.Rebuild(s)
        GF.Auras.builtFor = GF.version
    end

    local anchor = ForeverStockUIRaidAnchor
    local ratio = anchor:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local oldLeft = anchor:GetLeft() and (anchor:GetLeft() * ratio)
    local oldTop = anchor:GetTop() and (anchor:GetTop() * ratio)
    local groupW = horiz and (5 * w + 4 * gap) or w
    local groupH = horiz and h or (5 * h + 4 * gap)
    local totalW = horiz and groupW or (numGroups * groupW + math.max(0, numGroups - 1) * gGap)
    local totalH = horiz and (numGroups * groupH + math.max(0, numGroups - 1) * gGap) or groupH

    anchor:SetSize(max(1, totalW), max(1, totalH))
    if oldLeft and oldTop then
        local newRight = oldLeft + totalW * ratio
        local px = newRight - (UIParent:GetRight() or 1024)
        local py = oldTop - (UIParent:GetTop() or 768)
        if emEntry and emEntry.config and emEntry.config.position then
            emEntry.config.position = { px, py }
            anchor:ClearAllPoints()
            anchor:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", px / ratio, py / ratio)
        else
            local pt = anchor:GetPoint(1)
            if pt == "TOPRIGHT" or pt == "RIGHT" or pt == "BOTTOMRIGHT" then
                anchor:ClearAllPoints()
                anchor:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", oldLeft / ratio, oldTop / ratio)
            end
        end
    end

    editPreview:SetScale(anchor.GetScale and anchor:GetScale() or 1)
    editPreview:ClearAllPoints()
    editPreview:SetPoint("TOPLEFT", anchor, "TOPLEFT", 0, 0)
    editPreview:SetSize(max(1, totalW), max(1, totalH))
    if emEntry then
        emEntry.boundsOnly = true
        emEntry.bounds = { "ForeverStockUIGroupPreview" }
    end

    for i = 1, totalCount do
        local m = PREVIEW_ROSTER[i]
        local b = editPreview.cells[i]
        if not b then
            b = CreateFrame("Frame", nil, editPreview)
            b.unit, b.disp, b.preview = "player", "player", true
            GF.BuildButton(b)
            editPreview.cells[i] = b
        end
        b.class = m.class
        local grp = math.floor((i - 1) / 5)
        local idx = (i - 1) % 5
        local x = horiz and (idx * (w + gap)) or (grp * (groupW + gGap))
        local y = horiz and -(grp * (groupH + gGap)) or -(idx * (h + gap))
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", editPreview, "TOPLEFT", x, y)
        b:SetSize(w, h)
        GF.StyleButton(b, s)
        b.powerOn = s.gfPower and (not s.gfPowerManaOnly or (GF.MANA_CLASSES and GF.MANA_CLASSES[m.class])) and true or false
        GF.LayoutBars(b, s)

        local cur, most = GF.HealthValues(floor(36000 * m.hp), 36000, true, false)
        b.health:SetMinMaxValues(0, most)
        b.health:SetValue(cur)
        local r, g, bl = GF.HealthColor(s.gfHealthColor, m.class, cur / most, s, false)
        b.health:SetStatusBarColor(r, g, bl)
        local lr, lg, lb, la
        if s.gfHealthColor == "dark" then
            lr, lg, lb = GF.HealthColor("class", m.class, 1, s, false)
            lr, lg, lb, la = lr * 0.7, lg * 0.7, lb * 0.7, 0.9
        else
            local c = s.gfLossColor or GF.DEFAULTS.gfLossColor
            lr, lg, lb, la = c[1], c[2], c[3], c[4] or 1
        end
        b.loss:SetVertexColor(lr, lg, lb, la)
        if b.powerOn and b.power then
            b.power:SetMinMaxValues(0, 100)
            b.power:SetValue(80)
            b.power:SetStatusBarColor(0.18, 0.48, 0.92)
        end
        if b.nameText then b.nameText:SetText(L(m.name, m.en)) end
        if b.healthText and GF.DrawHealthText then
            b.hCur, b.hMax, b.hAbs = cur, most, 0
            GF.DrawHealthText(b, s)
        end
        if b.roleIcon then
            if s.gfRoleIcon and GF.SetRoleTexture then
                GF.SetRoleTexture(b.roleIcon, m.role, s.gfRoleSet)
            end
            GF.Shown(b.roleIcon, s.gfRoleIcon and true or false)
        end
        if b.leader then
            local ltex = m.leader and s.rfLeader and GF.leaderTextures and GF.leaderTextures[2]
            if ltex then b.leader:SetTexture(ltex) end
            GF.Shown(b.leader, ltex and true or false)
        end
        if b.raidIcon then
            if m.mark and s.gfRaidIcon then b.raidIcon:SetTexCoord(0.75, 1, 0.25, 0.5) end
            GF.Shown(b.raidIcon, (m.mark and s.gfRaidIcon) and true or false)
        end
        if GF.ApplyThreat then
            GF.ApplyThreat(b, s.gfAggro or "bar", m.aggro or 0, 80, false, true)
        end
        if GF.PaintEdges and b.target then
            GF.PaintEdges(b.target, (m.target and s.gfTargetBorder) and true or false, 1, 1, 1, 1)
        end
        if GF.DrawDrink then
            GF.DrawDrink(b, s, m.drink and true or false)
        end
        if GF.Auras and GF.Auras.DrawDispel then
            GF.Auras.DrawDispel(b, s, m.dispel or 0)
        end
        if GF.Stacks and GF.Auras and GF.Auras.StackConf and b.indStack then
            local indConf = GF.Auras.StackConf(s, "gfInd", {})
            if m.debuff or m.dispel then
                PREVIEW_IND_DEBUFF_LIST[1].expiration = now + 11
                PREVIEW_IND_DEBUFF_LIST[1].start = now - 7
                PREVIEW_IND_DEBUFF_LIST[2].expiration = now + 1200
                PREVIEW_IND_DEBUFF_LIST[2].start = now - 600
                PREVIEW_IND_DEBUFF_LIST[3].expiration = now + 9
                PREVIEW_IND_DEBUFF_LIST[3].start = now - 6
                GF.Stacks.Draw(b, b.indStack, PREVIEW_IND_DEBUFF_LIST, 3, indConf, now)
            else
                PREVIEW_IND_LIST[1].expiration = now + 1200
                PREVIEW_IND_LIST[1].start = now - 600
                PREVIEW_IND_LIST[2].expiration = now + 9
                PREVIEW_IND_LIST[2].start = now - 6
                PREVIEW_IND_LIST[3].expiration = now + 22
                PREVIEW_IND_LIST[3].start = now - 8
                GF.Stacks.Draw(b, b.indStack, PREVIEW_IND_LIST, 3, indConf, now)
            end
            if GF.Stacks.Glow then GF.Stacks.Glow(b) end
            if GF.Stacks.FitName then GF.Stacks.FitName(b, s) end
            if GF.Stacks.DrawPws then
                GF.Stacks.DrawPws(b, m.pws and 15 or 0, m.pws and (now + 12) or 0, 0, 0, now, true, true)
            end
        end
        if GF.LayoutNameRow then GF.LayoutNameRow(b, s) end
        b:Show()
    end
    for i = totalCount + 1, #editPreview.cells do
        editPreview.cells[i]:Hide()
    end
    if GF.anchorMock then Suite.Shown(GF.anchorMock, false) end
    editPreview:Show()
    if ui.EditMode and ui.EditMode.RefreshEntry then ui.EditMode.RefreshEntry("ForeverStockUIRaidAnchor") end
    if ui.RefreshEditLayout then ui.RefreshEditLayout() end
    previewing = nil
end

function GF.SyncScale()
    GF.PinRoot()
    if editPreview and editPreview:IsShown() and ForeverStockUIRaidAnchor then
        editPreview:SetScale(ForeverStockUIRaidAnchor.GetScale and ForeverStockUIRaidAnchor:GetScale() or 1)
    end
    if ui.EditMode and ui.EditMode.RefreshEntry then ui.EditMode.RefreshEntry("ForeverStockUIRaidAnchor") end
end

if ForeverStockUIEditMode then
    ForeverStockUIEditMode:HookScript("OnShow", function() GF.SetEditPreview(true) end)
    ForeverStockUIEditMode:HookScript("OnHide", function() GF.SetEditPreview(false) end)
end

SLASH_FOREVERUIGROUP1 = "/fuigroup"
SlashCmdList.FOREVERUIGROUP = function(input)
    local command = ((input or ""):match("^%s*(%S*)") or ""):lower()
    if command == "perf" then
        GF.TogglePerf()
        return
    elseif command == "stock" then
        GF.UseStockFrames()
        ui.Print(L("Включён возврат штатных фреймов группы и рейда. Выполните /reload.",
            "Restoring stock party and raid frames. Run /reload."))
        return
    elseif command == "own" then
        GF.UseOwnFrames()
        ui.Print(L("Включены фреймы группы и рейда ForeverUI. При необходимости выполните /reload.",
            "ForeverUI party and raid frames enabled. Run /reload if prompted."))
        return
    end
    GF.Report()
end
