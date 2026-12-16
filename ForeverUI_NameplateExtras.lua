-- ForeverUI Nameplate Extras: PvP DR tracker, 5-shape Level Box, Boss Energy/Power bar,
-- and NPC Service / Faction / Combat / PvP / Social / Pet Target / Threat % / Creature Type indicators.
local _, ui = ...
ui.wfn = ui.wfn or {}
local wfn = ui.wfn

local Extras = {}
wfn.Extras = Extras
ui.NameplateExtras = Extras

local WHITE = [[Interface\Buttons\WHITE8X8]]
local FONT  = [[Fonts\FRIZQT__.TTF]]
local QUESTION = [[Interface\Icons\INV_Misc_QuestionMark]]
local GENERIC_TOTEM_ICON = [[Interface\Icons\Spell_Totem_WardOfDraining]]
local DEF_LEVEL_ANCHOR = { side = 6, x = 4, y = 0 }

-- WotLK 3.3.5a Shaman totems: spellId + fallback icon + EN/RU names (resolved via GetSpellInfo at runtime too).
local TOTEM_SPELLS = {
    { 8075,  [[Interface\Icons\Spell_Nature_EarthBindTotem]],         "Strength of Earth Totem", "Тотем силы земли" },
    { 8071,  [[Interface\Icons\Spell_Nature_StoneSkinTotem]],         "Stoneskin Totem",         "Тотем каменной кожи" },
    { 2484,  [[Interface\Icons\Spell_Nature_StrengthOfEarthTotem02]], "Earthbind Totem",         "Тотем оков земли" },
    { 5730,  [[Interface\Icons\Spell_Nature_StoneClawTotem]],         "Stoneclaw Totem",         "Тотем каменного когтя" },
    { 8143,  [[Interface\Icons\Spell_Nature_TremorTotem]],            "Tremor Totem",            "Тотем трепета" },
    { 2062,  [[Interface\Icons\Spell_Nature_EarthElemental_Totem]],   "Earth Elemental Totem",   "Тотем элементаля земли" },
    { 3599,  [[Interface\Icons\Spell_Fire_SearingTotem]],             "Searing Totem",           "Опаляющий тотем" },
    { 8190,  [[Interface\Icons\Spell_Fire_SelfDestruct]],             "Magma Totem",             "Тотем магмы" },
    { 8227,  [[Interface\Icons\Spell_Nature_GuardianWard]],           "Flametongue Totem",       "Тотем языка пламени" },
    { 8181,  [[Interface\Icons\Spell_FrostResistanceTotem_01]],       "Frost Resistance Totem",  "Тотем защиты от магии льда" },
    { 30706, [[Interface\Icons\Spell_Fire_TotemOfWrath]],             "Totem of Wrath",          "Тотем гнева" },
    { 2894,  [[Interface\Icons\Spell_Fire_Elemental_Totem]],          "Fire Elemental Totem",    "Тотем элементаля огня" },
    { 5394,  [[Interface\Icons\INV_Spear_04]],                        "Healing Stream Totem",    "Тотем исцеляющего потока" },
    { 5675,  [[Interface\Icons\Spell_Nature_ManaRegenTotem]],         "Mana Spring Totem",       "Тотем источника маны" },
    { 16190, [[Interface\Icons\Spell_Frost_SummonWaterElemental]],    "Mana Tide Totem",         "Тотем прилива маны" },
    { 8170,  [[Interface\Icons\Spell_Nature_DiseaseCleansingTotem]],  "Cleansing Totem",         "Тотем очищения" },
    { 8184,  [[Interface\Icons\Spell_FireResistanceTotem_01]],        "Fire Resistance Totem",   "Тотем защиты от огня" },
    { 8177,  [[Interface\Icons\Spell_Nature_GroundingTotem]],         "Grounding Totem",         "Тотем заземления" },
    { 8512,  [[Interface\Icons\Spell_Nature_Windfury]],               "Windfury Totem",          "Тотем неистовства ветра" },
    { 3738,  [[Interface\Icons\Spell_Nature_SlowingTotem]],           "Wrath of Air Totem",      "Тотем гнева воздуха" },
    { 10595, [[Interface\Icons\Spell_Nature_NatureResistanceTotem]],  "Nature Resistance Totem", "Тотем защиты от сил природы" },
    { 6495,  [[Interface\Icons\Spell_Nature_RemoveCurse]],            "Sentry Totem",            "Сторожевой тотем" },
}

local totemByName

function Extras.GetTotemIcon(name)
    if not totemByName then
        totemByName = {}
        for _, entry in ipairs(TOTEM_SPELLS) do
            local spellName, _, spellIcon = nil, nil, nil
            if GetSpellInfo then
                spellName, _, spellIcon = GetSpellInfo(entry[1])
            end
            local icon = spellIcon or entry[2]
            if type(spellName) == "string" and spellName ~= "" then
                totemByName[spellName:lower()] = icon
            end
            totemByName[entry[3]:lower()] = icon
            totemByName[entry[4]:lower()] = icon
        end
    end
    if type(name) ~= "string" or name == "" then return GENERIC_TOTEM_ICON end
    local clean = name:gsub("%s+[IVX]+$", ""):gsub("^%s+", ""):gsub("%s+$", ""):lower()
    return totemByName[clean] or GENERIC_TOTEM_ICON
end

function Extras.UpdateTotem(view, isTotem, name, friendly, headline, target, hovered)
    if not view then return false end
    local profile = wfn.Data and wfn.Data.GetProfile(wfn.db)
    local enabled = not (profile and profile.behaviour and profile.behaviour.totemIcons == false)
    if isTotem and enabled then
        local ti = view.totemIcon
        if not ti then
            ti = CreateFrame("Frame", nil, view)
            ti:SetFrameLevel((view:GetFrameLevel() or 2) + 8)
            local outer = ti:CreateTexture(nil, "BACKGROUND")
            outer:SetTexture(WHITE)
            outer:SetPoint("TOPLEFT", ti, "TOPLEFT", -1.5, 1.5)
            outer:SetPoint("BOTTOMRIGHT", ti, "BOTTOMRIGHT", 1.5, -1.5)
            local inner = ti:CreateTexture(nil, "BORDER")
            inner:SetTexture(WHITE)
            inner:SetVertexColor(0, 0, 0, 1)
            inner:SetPoint("TOPLEFT", ti, "TOPLEFT", -0.5, 0.5)
            inner:SetPoint("BOTTOMRIGHT", ti, "BOTTOMRIGHT", 0.5, -0.5)
            local tex = ti:CreateTexture(nil, "ARTWORK")
            tex:SetAllPoints(ti)
            tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            ti.outer, ti.tex = outer, tex
            view.totemIcon = ti
        end
        local sz = (profile and profile.behaviour and profile.behaviour.totemIconSize) or 26
        local colKey = (target or hovered) and 3 or (friendly and 2 or 1)
        if ti._tiSize ~= sz then
            ti._tiSize = sz
            ti:SetSize(sz, sz)
        end
        if ti._tiHead ~= (headline and true or false) then
            ti._tiHead = headline and true or false
            ti:ClearAllPoints()
            if headline then
                ti:SetPoint("CENTER", view, "CENTER", 0, 0)
            else
                ti:SetPoint("BOTTOM", view.health or view, "TOP", 0, 3)
            end
        end
        if ti._tiName ~= name then
            ti._tiName = name
            ti.tex:SetTexture(Extras.GetTotemIcon(name))
        end
        if ti._tiColKey ~= colKey then
            ti._tiColKey = colKey
            if colKey == 3 then ti.outer:SetVertexColor(1, 0.84, 0.2, 1)
            elseif colKey == 2 then ti.outer:SetVertexColor(0.1, 0.85, 0.2, 1)
            else ti.outer:SetVertexColor(0.92, 0.15, 0.1, 1) end
        end
        if view.name and view.name:IsShown() then view.name:Hide() end
        view._totemHidName = true
        if not ti:IsShown() then ti:Show() end
        return true
    else
        if view.totemIcon and view.totemIcon:IsShown() then view.totemIcon:Hide() end
        if view._totemHidName then
            view._totemHidName = nil
            view._tNameShown = nil
            if view.name then view.name:Show() end
        end
        return false
    end
end

local DR_RESET = 18
local DR_STEP_LABELS = { "50%", "25%", "IMM" }
local DR_STEP_COLORS = {
    { 1.0, 0.85, 0.20, 1 },
    { 1.0, 0.45, 0.10, 1 },
    { 1.0, 0.15, 0.15, 1 },
}

-- Curated WotLK 3.3.5a PvP Diminishing Returns spell table.
local DR_SPELLS = {
    -- Stuns
    [853]   = "stun", [10308] = "stun", -- Hammer of Justice
    [408]   = "stun", [8643]  = "stun", -- Kidney Shot
    [5211]  = "stun", [8983]  = "stun", -- Bash
    [22570] = "stun", [49802] = "stun", -- Maim
    [47481] = "stun",                   -- Gnaw
    [30283] = "stun", [47847] = "stun", -- Shadowfury
    [19577] = "stun", [24394] = "stun", -- Intimidation
    [46968] = "stun",                   -- Shockwave
    [12809] = "stun",                   -- Concussion Blow
    [7922]  = "stun",                   -- Charge Stun
    [20253] = "stun",                   -- Intercept Stun
    [20549] = "stun",                   -- War Stomp
    [44572] = "stun",                   -- Deep Freeze
    -- Opener Stuns
    [1833]  = "opener_stun",            -- Cheap Shot
    [9005]  = "opener_stun", [49803] = "opener_stun", -- Pounce
    -- Incapacitates / Mesmerize
    [118]   = "incap", [28271] = "incap", [28272] = "incap", [61305] = "incap", [61721] = "incap", [61780] = "incap", -- Polymorph
    [51514] = "incap",                  -- Hex
    [6770]  = "incap", [51724] = "incap", -- Sap
    [1776]  = "incap",                  -- Gouge
    [20066] = "incap",                  -- Repentance
    [3355]  = "incap", [14309] = "incap", [60210] = "incap", -- Freezing Trap/Arrow
    [19386] = "incap", [49012] = "incap", -- Wyvern Sting
    [31661] = "incap", [42950] = "incap", -- Dragon's Breath
    [49203] = "incap",                  -- Hungering Cold
    [2637]  = "incap", [18658] = "incap", -- Hibernate
    [19503] = "incap",                  -- Scatter Shot
    -- Fears
    [5782]  = "fear", [6215]  = "fear", -- Fear
    [5484]  = "fear", [17928] = "fear", -- Howl of Terror
    [8122]  = "fear", [10890] = "fear", -- Psychic Scream
    [5246]  = "fear", [20511] = "fear", -- Intimidating Shout
    [2094]  = "fear",                   -- Blind
    [6358]  = "fear",                   -- Seduction
    [1513]  = "fear", [14327] = "fear", -- Scare Beast
    -- Silences
    [47476] = "silence",                -- Strangulate
    [15487] = "silence",                -- Silence
    [1330]  = "silence",                -- Garrote - Silence
    [34490] = "silence",                -- Silencing Shot
    [18469] = "silence", [55021] = "silence", -- Improved Counterspell
    [18425] = "silence",                -- Improved Kick
    [18498] = "silence",                -- Gag Order
    [24259] = "silence",                -- Spell Lock
    [63529] = "silence",                -- Silenced - Shield of the Templar
    -- Roots
    [339]   = "root", [53308] = "root", [19975] = "root", -- Entangling Roots
    [122]   = "root", [42917] = "root", -- Frost Nova
    [33395] = "root",                   -- Freeze
    [12494] = "root",                   -- Frostbite
    [19185] = "root", [64803] = "root", -- Entrapment
    -- Disarms
    [676]   = "disarm",                 -- Disarm
    [51722] = "disarm",                 -- Dismantle
    [64058] = "disarm",                 -- Psychic Horror (Disarm)
    -- Horrors
    [6789]  = "horror", [47860] = "horror", -- Death Coil
    [64044] = "horror",                 -- Psychic Horror
    -- Cyclone
    [33786] = "cyclone",                -- Cyclone
}

local drState = {}

local function onCLEU(_, subEvent, _, _, _, destGUID, _, _, spellId)
    if not destGUID or not spellId then return end
    local cat = DR_SPELLS[spellId]
    if not cat then return end
    local now = GetTime()
    if subEvent == "SPELL_AURA_APPLIED" or subEvent == "SPELL_AURA_REFRESH" then
        local g = drState[destGUID]
        if not g then g = {}; drState[destGUID] = g end
        local entry = g[cat]
        local step = 1
        if entry and entry.expires > now then
            step = math.min(3, (entry.step or 1) + 1)
        end
        local icon = (GetSpellInfo and select(3, GetSpellInfo(spellId))) or QUESTION
        g[cat] = { cat = cat, step = step, expires = now + DR_RESET, icon = icon }
    elseif subEvent == "SPELL_AURA_REMOVED" then
        local g = drState[destGUID]
        local entry = g and g[cat]
        if entry then
            entry.expires = now + DR_RESET
        end
    end
end

Extras._onCLEU = onCLEU

local cleuFrame = CreateFrame("Frame")
cleuFrame:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
cleuFrame:SetScript("OnEvent", function(_, _, ...)
    onCLEU(...)
end)

function Extras.GetDR(guid, now)
    local g = guid and drState[guid]
    if not g then return nil end
    now = now or GetTime()
    local out = {}
    for cat, entry in pairs(g) do
        if entry.expires <= now then
            g[cat] = nil
        else
            out[#out + 1] = entry
        end
    end
    if #out == 0 then return nil end
    table.sort(out, function(a, b) return a.expires < b.expires end)
    return out
end

-- ---------------------------------------------------------------------------
-- NPC Service Matcher (RU + EN)
-- ---------------------------------------------------------------------------

local SERVICE_PATTERNS = {
    { "auction", { "аукцион", "Аукцион", "auction" } },
    { "bank",    { "банк", "Банк", "bank" } },
    { "flight",  { "полет", "Полет", "полёт", "Полёт", "гриффон", "Гриффон", "виверн", "Виверн", "flight", "wind rider", "gryphon", "hippogryph", "bat handler" } },
    { "inn",     { "таверн", "Таверн", "хозяин", "Хозяин", "innkeeper" } },
    { "stable",  { "стойл", "Стойл", "stable" } },
    { "trainer", { "учитель", "Учитель", "наставник", "Наставник", "тренер", "Тренер", "trainer" } },
    { "vendor",  { "торгов", "Торгов", "продавец", "Продавец", "ремонт", "Ремонт", "кузнец", "Кузнец", "merchant", "vendor", "repair", "goods", "supplies", "armorer", "weaponsmith" } },
}

function Extras.MatchService(subtitle)
    if type(subtitle) ~= "string" or subtitle == "" then return nil end
    local low = subtitle:lower()
    for _, rule in ipairs(SERVICE_PATTERNS) do
        local key, patterns = rule[1], rule[2]
        for _, pat in ipairs(patterns) do
            if low:find(pat, 1, true) then return key end
        end
    end
    return nil
end

-- ---------------------------------------------------------------------------
-- View Initialization & Cleanup
-- ---------------------------------------------------------------------------

local function unitKey(friendly, isPlayer)
    if friendly then return isPlayer and "friendlyplayer" or "friendlynpc" end
    return isPlayer and "enemyplayer" or "enemynpc"
end

function Extras.InitView(view)
    if not view or view.extras then return view and view.extras end
    local health = view.health
    local top = (view.theme and view.theme.top) or health
    if not (health and top) then return nil end

    -- 5-shape Level Box with styled borders (classic metal, pixel square, or shaped silhouette)
    local levelBox = CreateFrame("Frame", nil, top)
    levelBox:SetSize(22, 16)
    levelBox:Hide()
    local lbOutline = levelBox:CreateTexture(nil, "BACKGROUND")
    lbOutline:SetPoint("TOPLEFT", levelBox, "TOPLEFT", -1.5, 1.5)
    lbOutline:SetPoint("BOTTOMRIGHT", levelBox, "BOTTOMRIGHT", 1.5, -1.5)
    lbOutline:SetVertexColor(0, 0, 0, 1)
    lbOutline:Hide()
    local lbBg = levelBox:CreateTexture(nil, "BORDER")
    lbBg:SetAllPoints(levelBox)
    local boxAtlas = [[Interface\AddOns\ForeverUI\Art\Nameplates\PlateBoxes30300]]
    local lbClassicOut = levelBox:CreateTexture(nil, "BACKGROUND")
    lbClassicOut:SetTexture(boxAtlas)
    lbClassicOut:SetTexCoord(68 / 256, 132 / 256, 2 / 64, 50 / 64)
    lbClassicOut:SetVertexColor(0, 0, 0, 1)
    lbClassicOut:SetPoint("TOPLEFT", levelBox, "TOPLEFT", -1, 1)
    lbClassicOut:SetPoint("BOTTOMRIGHT", levelBox, "BOTTOMRIGHT", 1, -1)
    lbClassicOut:Hide()
    local lbClassicFill = levelBox:CreateTexture(nil, "BORDER")
    lbClassicFill:SetTexture(boxAtlas)
    lbClassicFill:SetTexCoord(68 / 256, 132 / 256, 2 / 64, 50 / 64)
    lbClassicFill:SetVertexColor(0.05, 0.05, 0.05, 1)
    lbClassicFill:SetAllPoints(levelBox)
    lbClassicFill:Hide()
    local lbClassicRim = levelBox:CreateTexture(nil, "ARTWORK")
    lbClassicRim:SetTexture(boxAtlas)
    lbClassicRim:SetTexCoord(2 / 256, 66 / 256, 2 / 64, 50 / 64)
    lbClassicRim:SetAllPoints(levelBox)
    lbClassicRim:Hide()
    local lbPixel = {}
    for _, side in ipairs({ "top", "bottom", "left", "right" }) do
        local pe = levelBox:CreateTexture(nil, "ARTWORK")
        pe:SetTexture(WHITE)
        pe:SetVertexColor(0, 0, 0, 1)
        pe:Hide()
        lbPixel[side] = pe
    end
    local lbText = levelBox:CreateFontString(nil, "OVERLAY")
    lbText:SetFont(FONT, 10, "OUTLINE")
    lbText:SetPoint("CENTER", levelBox, "CENTER", 1, 0)
    levelBox.bg, levelBox.text = lbBg, lbText
    levelBox.shapeOutline = lbOutline
    levelBox.classicOut, levelBox.classicFill, levelBox.classicRim = lbClassicOut, lbClassicFill, lbClassicRim
    levelBox.pixelEdges = lbPixel

    -- Boss / Unit Energy Bar
    local energyBar = CreateFrame("StatusBar", nil, health)
    energyBar:SetPoint("TOPLEFT", health, "BOTTOMLEFT", 0, -1)
    energyBar:SetPoint("TOPRIGHT", health, "BOTTOMRIGHT", 0, -1)
    energyBar:SetHeight(4)
    energyBar:SetStatusBarTexture(WHITE)
    local eBg = energyBar:CreateTexture(nil, "BACKGROUND")
    eBg:SetAllPoints(energyBar)
    eBg:SetTexture(0.05, 0.05, 0.05, 0.9)
    energyBar:Hide()

    -- PvP DR Slots (up to 3)
    local drSlots = {}
    for i = 1, 3 do
        local f = CreateFrame("Frame", nil, top)
        f:SetSize(20, 20)
        f:Hide()
        local icon = f:CreateTexture(nil, "ARTWORK")
        icon:SetAllPoints(f)
        local stepText = f:CreateFontString(nil, "OVERLAY")
        stepText:SetFont(FONT, 8, "OUTLINE")
        stepText:SetPoint("BOTTOM", f, "BOTTOM", 0, 1)
        local timerText = f:CreateFontString(nil, "OVERLAY")
        timerText:SetFont(FONT, 9, "OUTLINE")
        timerText:SetPoint("TOP", f, "TOP", 0, -1)
        f.icon, f.stepText, f.timerText = icon, stepText, timerText
        drSlots[i] = f
    end

    local factionIcon = top:CreateTexture(nil, "OVERLAY"); factionIcon:Hide()
    local combatIcon  = top:CreateTexture(nil, "OVERLAY"); combatIcon:Hide()
    local pvpIcon     = top:CreateTexture(nil, "OVERLAY"); pvpIcon:Hide()
    local np = view.name and view.name.GetParent and view.name:GetParent()
    local nameParent = (np and np.CreateTexture and np) or (view.CreateTexture and view) or top
    local groupIcon   = nameParent:CreateTexture(nil, "OVERLAY"); groupIcon:Hide()
    local serviceIcon = top:CreateTexture(nil, "OVERLAY"); serviceIcon:Hide()
    local petIcon     = top:CreateTexture(nil, "OVERLAY"); petIcon:Hide()

    local threatText = top:CreateFontString(nil, "OVERLAY")
    threatText:SetFont(FONT, 10, "OUTLINE")
    threatText:Hide()

    local creatureText = top:CreateFontString(nil, "OVERLAY")
    creatureText:SetFont(FONT, 9, "OUTLINE")
    creatureText:Hide()

    view.extras = {
        levelBox = levelBox,
        energyBar = energyBar,
        drSlots = drSlots,
        factionIcon = factionIcon,
        combatIcon = combatIcon,
        pvpIcon = pvpIcon,
        groupIcon = groupIcon,
        serviceIcon = serviceIcon,
        petIcon = petIcon,
        threatText = threatText,
        creatureText = creatureText,
    }
    return view.extras
end

function Extras.ClearView(view)
    if view and view.totemIcon then
        view.totemIcon:Hide()
        view.totemIcon._tiName = nil
        view.totemIcon._tiHead = nil
        view.totemIcon._tiSize = nil
        view.totemIcon._tiColKey = nil
    end
    if view and view._totemHidName then
        view._totemHidName = nil
        view._tNameShown = nil
    end
    local e = view and view.extras
    if not e then return end
    e._lvlRev, e._lvlShown = nil, false
    e.levelBox:Hide()
    e.energyBar:Hide()
    for _, f in ipairs(e.drSlots) do f:Hide() end
    e.factionIcon:Hide()
    e.combatIcon:Hide()
    e.pvpIcon:Hide()
    e.groupIcon:Hide()
    e.serviceIcon:Hide()
    e.petIcon:Hide()
    e.threatText:Hide()
    e.creatureText:Hide()
end

-- ---------------------------------------------------------------------------
-- Plate Update
-- ---------------------------------------------------------------------------

function Extras.UpdateSocialIcon(view, unit, name, friendly, isPlayer, headline)
    local e = Extras.InitView(view)
    local Data = wfn.Data
    if not (e and e.groupIcon and Data and Data.ICONS and Data.ICONS.social) then return end
    local profile = Data.GetProfile(wfn.db)
    local uCfg = profile and profile.units and profile.units[unitKey(friendly, isPlayer)]
    local gi = uCfg and uCfg.groupIcon
    if not (gi and gi.enabled and friendly and isPlayer) then
        e.groupIcon:Hide()
        return
    end
    local shortName = type(name) == "string" and (name:match("^[^%-]+") or name) or nil
    local key
    if (unit and UnitInParty and (UnitInParty(unit) or (UnitInRaid and UnitInRaid(unit))))
        or (shortName and wfn.groupRoster and wfn.groupRoster[shortName] ~= nil) then
        key = "group"
    elseif IsInGuild and IsInGuild() and GetGuildInfo then
        local myGuild = GetGuildInfo("player")
        if myGuild and ((unit and GetGuildInfo(unit) == myGuild)
            or (shortName and wfn.guildByName and wfn.guildByName[shortName] == ("<" .. myGuild .. ">"))) then
            key = "guild"
        end
    end
    local path = key and Data.ICONS.social[key]
    if not path then
        e.groupIcon:Hide()
        return
    end
    e.groupIcon:SetTexture(path)
    e.groupIcon:SetSize(gi.size or 14, gi.size or 14)
    local setAnchor = wfn.Theme and wfn.Theme.SetAnchor
    if headline then
        local tw = (view.name and view.name.GetStringWidth and view.name:GetStringWidth()) or 0
        e.groupIcon:ClearAllPoints()
        if tw > 0 then
            e.groupIcon:SetPoint("RIGHT", view.name, "CENTER", -(tw / 2) - 4, 0)
        else
            e.groupIcon:SetPoint("RIGHT", view.name or view, "LEFT", -4, 0)
        end
    elseif setAnchor and gi.anchor then
        setAnchor(e.groupIcon, gi.anchor, view.health)
    else
        e.groupIcon:ClearAllPoints()
        e.groupIcon:SetPoint("RIGHT", view.health, "LEFT", -4, 0)
    end
    e.groupIcon:Show()
end

function Extras.UpdatePlate(view, unit, friendly, isPlayer, boss, level, now, isTarget)
    local e = Extras.InitView(view)
    local Data = wfn.Data
    if not (e and Data) then return end
    local profile = Data.GetProfile(wfn.db)
    local uCfg = profile and profile.units and profile.units[unitKey(friendly, isPlayer)]
    if not uCfg then return end

    -- 1. 5-shape Level Box (or plain level text when box == false)
    local lv = uCfg.level
    local rev = wfn.revision or 0
    local uKey = unitKey(friendly, isPlayer)
    local bMode = (profile.style and profile.style.borderStyle) or "pixel"
    local tOn = isTarget and true or false
    local shape = (lv and lv.boxShape) or "square"
    if lv and lv.enabled then
        if e._lvlRev ~= rev or e._lvlUKey ~= uKey or e._lvlVal ~= level or e._lvlBoss ~= (boss and true or false)
            or e._lvlMode ~= bMode or e._lvlTarget ~= tOn or e._lvlShape ~= shape then
            e._lvlRev, e._lvlUKey, e._lvlVal, e._lvlBoss, e._lvlMode, e._lvlTarget, e._lvlShape = rev, uKey, level, (boss and true or false), bMode, tOn, shape
            local lb = e.levelBox
            if lv.box then
                local bw, bh = lv.boxWidth or 22, lv.boxHeight or 16
                if bMode == "classic" and shape == "square" then
                    lb:SetSize(bw, bh)
                    lb.bg:Hide(); lb.shapeOutline:Hide()
                    for _, pe in pairs(lb.pixelEdges) do pe:Hide() end
                    lb.classicOut:Show(); lb.classicFill:Show()
                    lb.classicRim:SetVertexColor(tOn and 1 or 1, tOn and 0.84 or 1, tOn and 0.30 or 1, 1)
                    lb.classicRim:Show()
                elseif shape == "square" then
                    lb:SetSize(bw, bh)
                    lb.classicOut:Hide(); lb.classicFill:Hide(); lb.classicRim:Hide(); lb.shapeOutline:Hide()
                    lb.bg:SetTexture(WHITE)
                    lb.bg:SetVertexColor(0.10, 0.10, 0.12, 0.92)
                    lb.bg:Show()
                    local pe = lb.pixelEdges
                    pe.top:ClearAllPoints(); pe.top:SetPoint("TOPLEFT", lb, "TOPLEFT", -1, 1); pe.top:SetPoint("TOPRIGHT", lb, "TOPRIGHT", 1, 1); pe.top:SetHeight(1)
                    pe.bottom:ClearAllPoints(); pe.bottom:SetPoint("BOTTOMLEFT", lb, "BOTTOMLEFT", -1, -1); pe.bottom:SetPoint("BOTTOMRIGHT", lb, "BOTTOMRIGHT", 1, -1); pe.bottom:SetHeight(1)
                    pe.left:ClearAllPoints(); pe.left:SetPoint("TOPLEFT", lb, "TOPLEFT", -1, 0); pe.left:SetPoint("BOTTOMLEFT", lb, "BOTTOMLEFT", -1, 0); pe.left:SetWidth(1)
                    pe.right:ClearAllPoints(); pe.right:SetPoint("TOPRIGHT", lb, "TOPRIGHT", 1, 0); pe.right:SetPoint("BOTTOMRIGHT", lb, "BOTTOMRIGHT", 1, 0); pe.right:SetWidth(1)
                    for _, tex in pairs(pe) do tex:Show() end
                else
                    if shape == "circle" or shape == "hex" then
                        local s = math.max(bw, bh)
                        lb:SetSize(s, s)
                    else
                        lb:SetSize(bw, bh)
                    end
                    lb.classicOut:Hide(); lb.classicFill:Hide(); lb.classicRim:Hide()
                    for _, pe in pairs(lb.pixelEdges) do pe:Hide() end
                    local shapePath = WHITE
                    for _, sh in ipairs(Data.LEVEL_SHAPES) do
                        if sh.key == shape and sh.path then shapePath = sh.path; break end
                    end
                    lb.shapeOutline:SetTexture(shapePath)
                    if bMode == "classic" then
                        lb.shapeOutline:SetVertexColor(tOn and 1 or 0.72, tOn and 0.84 or 0.58, tOn and 0.30 or 0.34, 1)
                    elseif tOn then
                        lb.shapeOutline:SetVertexColor(1, 0.804, 0, 1)
                    else
                        lb.shapeOutline:SetVertexColor(0, 0, 0, 1)
                    end
                    lb.shapeOutline:Show()
                    lb.bg:SetTexture(shapePath)
                    lb.bg:SetVertexColor(0.12, 0.12, 0.15, 0.94)
                    lb.bg:Show()
                end
            else
                lb.bg:Hide(); lb.shapeOutline:Hide()
                lb.classicOut:Hide(); lb.classicFill:Hide(); lb.classicRim:Hide()
                for _, pe in pairs(lb.pixelEdges) do pe:Hide() end
                lb:SetSize(24, 14)
            end
            if wfn.Theme and wfn.Theme.SetAnchor then
                wfn.Theme.SetAnchor(lb, lv.anchor or DEF_LEVEL_ANCHOR, view.health)
            else
                lb:ClearAllPoints()
                lb:SetPoint("LEFT", view.health, "RIGHT", (lv.anchor and lv.anchor.x) or 4, (lv.anchor and lv.anchor.y) or 0)
            end
            lb.text:SetFont(FONT, lv.size or 10, lv.outline or "OUTLINE")
            lb.text:SetText((boss or (level and level < 0)) and "??" or tostring(level or ""))
            local c = lv.color or { 1, 0.85, 0.25, 1 }
            if level and level > 0 and GetQuestDifficultyColor then
                local dc = GetQuestDifficultyColor(level)
                if dc then c = { dc.r, dc.g, dc.b, 1 } end
            end
            lb.text:SetTextColor(c[1], c[2], c[3], c[4] or 1)
        end
        if not e._lvlShown then e._lvlShown = true; e.levelBox:Show() end
    elseif e._lvlShown ~= false then
        e._lvlShown = false
        e.levelBox:Hide()
    end

    -- 2. Boss / Unit Power Bar
    local en = uCfg.energy
    if en and en.enabled and unit and UnitPowerMax and UnitPower then
        local maxP = UnitPowerMax(unit) or 0
        if maxP > 0 then
            local curP = UnitPower(unit) or 0
            local pType = UnitPowerType and UnitPowerType(unit) or 0
            local pc = PowerBarColor and PowerBarColor[pType]
            e.energyBar:SetHeight(en.height or 4)
            e.energyBar:SetMinMaxValues(0, maxP)
            e.energyBar:SetValue(curP)
            if pc then
                e.energyBar:SetStatusBarColor(pc.r, pc.g, pc.b)
            else
                e.energyBar:SetStatusBarColor(0.25, 0.55, 1)
            end
            e.energyBar:Show()
        else
            e.energyBar:Hide()
        end
    else
        e.energyBar:Hide()
    end

    -- 3. PvP DR Tracker
    local hasColSolver = wfn.Theme and wfn.Theme.LayoutPlateIcons
    local drCfg = uCfg.dr
    local activeDR = (not friendly and isPlayer and drCfg and drCfg.enabled and view.guid)
        and Extras.GetDR(view.guid, now) or nil
    for i = 1, 3 do
        local slot = e.drSlots[i]
        local entry = activeDR and activeDR[i]
        if entry then
            local sz = drCfg.size or 20
            local sp = drCfg.spacing or 2
            slot:SetSize(sz, sz)
            if not hasColSolver then
                slot:ClearAllPoints()
                slot:SetPoint("RIGHT", view.health, "LEFT", -6 - (i - 1) * (sz + sp), 0)
            end
            slot.icon:SetTexture(entry.icon or QUESTION)
            local sc = DR_STEP_COLORS[entry.step] or DR_STEP_COLORS[1]
            slot.stepText:SetText(DR_STEP_LABELS[entry.step] or "50%")
            slot.stepText:SetTextColor(sc[1], sc[2], sc[3], sc[4])
            local rem = math.max(0, entry.expires - (now or GetTime()))
            slot.timerText:SetText(string.format("%.0f", math.ceil(rem)))
            slot:Show()
        else
            slot:Hide()
        end
    end

    -- 4. Faction Icon
    local setAnchor = wfn.Theme and wfn.Theme.SetAnchor
    local fi = uCfg.factionIcon
    if fi and fi.enabled and unit and UnitFactionGroup then
        local fac = UnitFactionGroup(unit)
        local path = fac and Data.ICONS.faction[fac]
        if path then
            e.factionIcon:SetTexture(path)
            e.factionIcon:SetSize(fi.size or 16, fi.size or 16)
            if setAnchor and fi.anchor then setAnchor(e.factionIcon, fi.anchor, view.health)
            else e.factionIcon:ClearAllPoints(); e.factionIcon:SetPoint("RIGHT", view.health, "LEFT", -4, 0) end
            e.factionIcon:Show()
        else e.factionIcon:Hide() end
    else e.factionIcon:Hide() end

    -- 5. Combat Icon
    local ci = uCfg.combatIcon
    if ci and ci.enabled and unit and UnitAffectingCombat and UnitAffectingCombat(unit) then
        e.combatIcon:SetTexture(Data.ICONS.misc.combat)
        e.combatIcon:SetSize(ci.size or 14, ci.size or 14)
        if not hasColSolver then
            if setAnchor and ci.anchor then setAnchor(e.combatIcon, ci.anchor, view.health)
            else e.combatIcon:ClearAllPoints(); e.combatIcon:SetPoint("LEFT", view.health, "RIGHT", 4, 0) end
        end
        e.combatIcon:Show()
    else e.combatIcon:Hide() end

    -- 6. PvP Icon
    local pi = uCfg.pvpIcon
    if pi and pi.enabled and unit and UnitIsPVP and UnitIsPVP(unit) then
        e.pvpIcon:SetTexture(Data.ICONS.misc.pvpIcon)
        e.pvpIcon:SetSize(pi.size or 14, pi.size or 14)
        if not hasColSolver then
            if setAnchor and pi.anchor then setAnchor(e.pvpIcon, pi.anchor, view.health)
            else e.pvpIcon:ClearAllPoints(); e.pvpIcon:SetPoint("LEFT", view.health, "RIGHT", 4, 0) end
        end
        e.pvpIcon:Show()
    else e.pvpIcon:Hide() end

    -- 7. Group / Guild / Friend Social Icon
    Extras.UpdateSocialIcon(view, unit, view.fullName, friendly, isPlayer, false)

    -- 8. NPC Service Icon
    local si = uCfg.serviceIcon
    if si and si.enabled and friendly and not isPlayer then
        local sub = view.subtitle and view.subtitle.GetText and view.subtitle:GetText()
        local sKey = Extras.MatchService(sub)
        local path = sKey and Data.ICONS.service[sKey]
        if path then
            e.serviceIcon:SetTexture(path)
            e.serviceIcon:SetSize(si.size or 16, si.size or 16)
            if not hasColSolver then
                if setAnchor and si.anchor then setAnchor(e.serviceIcon, si.anchor, view.health)
                else e.serviceIcon:ClearAllPoints(); e.serviceIcon:SetPoint("BOTTOM", view.health, "TOP", 0, 18) end
            end
            e.serviceIcon:Show()
        else e.serviceIcon:Hide() end
    else e.serviceIcon:Hide() end

    -- 9. Pet Target Icon
    local pt = uCfg.petTarget
    if pt and pt.enabled and not friendly and unit and UnitExists and UnitExists("pettarget") and UnitIsUnit and UnitIsUnit(unit, "pettarget") then
        e.petIcon:SetTexture(Data.ICONS.pet[pt.style or "a"] or Data.ICONS.pet.a)
        e.petIcon:SetSize(pt.size or 24, pt.size or 24)
        if not hasColSolver then
            if setAnchor and pt.anchor then setAnchor(e.petIcon, pt.anchor, view.health)
            else e.petIcon:ClearAllPoints(); e.petIcon:SetPoint("BOTTOM", view.health, "TOP", 0, 14) end
        end
        e.petIcon:Show()
    else e.petIcon:Hide() end

    -- 10. Threat % Text
    local tt = uCfg.threatText
    if tt and tt.enabled and not friendly and unit and UnitDetailedThreatSituation then
        local _, _, scaledPct = UnitDetailedThreatSituation("player", unit)
        if scaledPct and scaledPct > 0 then
            e.threatText:SetText(string.format("%d%%", math.floor(scaledPct + 0.5)))
            if not hasColSolver then
                if setAnchor and tt.anchor then setAnchor(e.threatText, tt.anchor, view.health)
                else e.threatText:ClearAllPoints(); e.threatText:SetPoint("RIGHT", view.health, "LEFT", -4, 0) end
            end
            e.threatText:Show()
        else e.threatText:Hide() end
    else e.threatText:Hide() end

    -- 11. Creature Type Text
    local ct = uCfg.creatureType
    if ct and ct.enabled and not isPlayer and unit and UnitCreatureType then
        local cType = UnitCreatureType(unit)
        if cType and cType ~= "" then
            e.creatureText:SetText(cType)
            if setAnchor and ct.anchor then setAnchor(e.creatureText, ct.anchor, view.health)
            else e.creatureText:ClearAllPoints(); e.creatureText:SetPoint("TOP", view.health, "BOTTOM", 0, -2) end
            e.creatureText:Show()
        else e.creatureText:Hide() end
    else e.creatureText:Hide() end
end
