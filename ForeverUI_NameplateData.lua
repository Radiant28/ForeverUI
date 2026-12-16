-- ForeverUI Nameplate Data Model, Theme Catalogs, Profiles & Safe Serializer (Lua 5.1 / WoW 3.3.5a).
local _, ui = ...
ui.wfn = ui.wfn or {}

local L = ui.L or function(ru, en) return (GetLocale and GetLocale() == "ruRU") and ru or en end
local Data = {}
ui.wfn.Data = Data
ui.NameplateData = Data

local THEME_ART = [[Interface\AddOns\ForeverUI\Art\Nameplates\Theme\]]
local BAR_ART   = [[Interface\AddOns\ForeverUI\Media\statusbar\]]
local LEGACY_BAR = [[Interface\AddOns\ForeverUI\Art\UnitBar-Fill]]
local WHITE8X8  = [[Interface\Buttons\WHITE8X8]]

Data.THEME_ART = THEME_ART
Data.BAR_ART = BAR_ART

-- ---------------------------------------------------------------------------
-- Asset & Style Catalogs
-- ---------------------------------------------------------------------------

Data.BAR_TEXTURES = {
    { key = "Plate Smooth",  label = L("Гладкая", "Smooth"),       path = BAR_ART .. "Plate-Smooth" },
    { key = "Plate Gloss",   label = L("Глянец", "Gloss"),         path = BAR_ART .. "Plate-Gloss" },
    { key = "Plate Crisp",   label = L("Чёткая", "Crisp"),         path = BAR_ART .. "Plate-Crisp" },
    { key = "Plate Brushed", label = L("Шлифованная", "Brushed"),  path = BAR_ART .. "Plate-Brushed" },
    { key = "Plate Bevel",   label = L("Фаска", "Bevel"),          path = BAR_ART .. "Plate-Bevel" },
    { key = "Plate Glass",   label = L("Стекло", "Glass"),         path = BAR_ART .. "Plate-Glass" },
    { key = "Plate Runic",   label = L("Руны", "Runic"),           path = BAR_ART .. "Plate-Runic" },
    { key = "Plate Arcane",  label = L("Тайная магия", "Arcane"),  path = BAR_ART .. "Plate-Arcane" },
    { key = "Plate Scales",  label = L("Чешуя", "Scales"),         path = BAR_ART .. "Plate-Scales" },
    { key = "Plate Silk",    label = L("Шёлк", "Silk"),            path = BAR_ART .. "Plate-Silk" },
    { key = "Plate Stone",   label = L("Камень", "Stone"),         path = BAR_ART .. "Plate-Stone" },
    { key = "Plate Frost",   label = L("Лёд", "Frost"),            path = BAR_ART .. "Plate-Frost" },
    { key = "Plate Ridge",   label = L("Ребро", "Ridge"),          path = BAR_ART .. "Plate-Ridge" },
    { key = "Plate Lines",   label = L("Линии", "Lines"),          path = BAR_ART .. "Plate-Lines" },
    { key = "Plate Gilded",  label = L("Позолота", "Gilded"),      path = BAR_ART .. "Plate-Gilded" },
    { key = "Plate Aurora",  label = L("Аврора", "Aurora"),        path = BAR_ART .. "Plate-Aurora" },
    { key = "Plate Embers",  label = L("Угли", "Embers"),          path = BAR_ART .. "Plate-Embers" },
    { key = "Plate Steel",   label = L("Сталь", "Steel"),          path = BAR_ART .. "Plate-Steel" },
    { key = "Plate Forever", label = L("WoW: Forever", "WoW: Forever"), path = BAR_ART .. "Plate-Forever" },
    { key = "WoW Forever Stat", label = L("Forever Стандарт", "Forever Stat"), path = BAR_ART .. "Forever-StatBar" },
    { key = "Solid",         label = L("Сплошная", "Solid"),       path = WHITE8X8 },
}

Data.BORDER_STYLES = {
    { key = "classic", label = L("Металл WoW: Forever", "WoW: Forever Metal") },
    { key = "pixel",   label = L("Тонкая рамка", "Pixel Border") },
    { key = "rounded", label = L("Скруглённая", "Rounded") },
}

Data.TARGET_MARKERS = {
    { key = "none",         label = L("Нет", "None"),               path = nil },
    { key = "arrow",        label = L("Стрелка", "Arrow"),          path = THEME_ART .. "sel-arrow" },
    { key = "arrowdown",    label = L("Стрелка вниз", "Arrow Down"), path = THEME_ART .. "sel-arrowdown" },
    { key = "bracket",      label = L("Скобки", "Brackets"),        path = THEME_ART .. "sel-bracket" },
    { key = "caret",        label = L("Каретка", "Caret"),          path = THEME_ART .. "sel-caret" },
    { key = "chevron",      label = L("Шеврон", "Chevron"),         path = THEME_ART .. "sel-chevron" },
    { key = "chevrondown",  label = L("Шеврон вниз", "Chevron Down"), path = THEME_ART .. "sel-chevrondown" },
    { key = "chevrons",     label = L("Двойной шеврон", "Chevrons"), path = THEME_ART .. "sel-chevrons" },
    { key = "chevrons3",    label = L("Тройной шеврон", "Triple Chevrons"), path = THEME_ART .. "sel-chevrons3" },
    { key = "dart",         label = L("Дротик", "Dart"),            path = THEME_ART .. "sel-dart" },
    { key = "diamond",      label = L("Ромб", "Diamond"),           path = THEME_ART .. "sel-diamond" },
    { key = "pointer",      label = L("Указатель", "Pointer"),      path = THEME_ART .. "sel-pointer" },
    { key = "thin",         label = L("Тонкая", "Thin"),            path = THEME_ART .. "sel-thin" },
}

Data.FOCUS_PATTERNS = {
    { key = "none",            label = L("Нет", "None"),                path = nil },
    { key = "stripes",         label = L("Полосы", "Stripes"),          path = THEME_ART .. "focus-stripes" },
    { key = "stripes-thin",    label = L("Тонкие полосы", "Thin Stripes"), path = THEME_ART .. "focus-stripes-thin" },
    { key = "stripes-reverse", label = L("Обратные полосы", "Reverse Stripes"), path = THEME_ART .. "focus-stripes-reverse" },
    { key = "dots",            label = L("Точки", "Dots"),              path = THEME_ART .. "focus-dots" },
    { key = "grid",            label = L("Сетка", "Grid"),              path = THEME_ART .. "focus-grid" },
    { key = "checker",         label = L("Шахматка", "Checker"),        path = THEME_ART .. "focus-checker" },
    { key = "chevrons",        label = L("Шевроны", "Chevrons"),        path = THEME_ART .. "focus-chevrons" },
    { key = "edges",           label = L("Края", "Edges"),              path = THEME_ART .. "focus-edges" },
    { key = "shine",           label = L("Блик", "Shine"),              path = THEME_ART .. "focus-shine" },
}

Data.LEVEL_SHAPES = {
    { key = "square",  label = L("Квадрат", "Square"),      path = nil },
    { key = "rounded", label = L("Скруглённый", "Rounded"), path = THEME_ART .. "box-rounded" },
    { key = "bevel",   label = L("Скошенный", "Bevel"),     path = THEME_ART .. "box-bevel" },
    { key = "circle",  label = L("Круг", "Circle"),         path = THEME_ART .. "box-circle" },
    { key = "hex",     label = L("Шестиугольник", "Hex"),   path = THEME_ART .. "box-hex" },
}

Data.UNIT_TYPES = {
    { key = "enemynpc",       label = L("Враждебный NPC", "Enemy NPC") },
    { key = "enemyplayer",    label = L("Враждебный игрок", "Enemy Player") },
    { key = "friendlyplayer", label = L("Союзный игрок", "Friendly Player") },
    { key = "friendlynpc",    label = L("Союзный NPC", "Friendly NPC") },
}

Data.STYLE_PRESETS = {
    { key = "modern",  label = L("Современный", "Modern") },
    { key = "rounded", label = L("Скруглённый", "Rounded") },
    { key = "classic", label = L("Классический WoW", "Classic WoW") },
}

Data.ANCHOR_SIDES = {
    [1]  = { "BOTTOMLEFT",  "TOPLEFT",     L("Сверху слева", "Top Left (out)") },
    [2]  = { "RIGHT",       "LEFT",        L("Слева", "Left (out)") },
    [3]  = { "TOPLEFT",     "BOTTOMLEFT",  L("Снизу слева", "Bottom Left (out)") },
    [4]  = { "TOP",         "BOTTOM",      L("Снизу", "Bottom (out)") },
    [5]  = { "TOPRIGHT",    "BOTTOMRIGHT", L("Снизу справа", "Bottom Right (out)") },
    [6]  = { "LEFT",        "RIGHT",       L("Справа", "Right (out)") },
    [7]  = { "BOTTOMRIGHT", "TOPRIGHT",    L("Сверху справа", "Top Right (out)") },
    [8]  = { "BOTTOM",      "TOP",         L("Сверху", "Top (out)") },
    [9]  = { "CENTER",      "CENTER",      L("Центр", "Center") },
    [10] = { "LEFT",        "LEFT",        L("Внутри слева", "Left (in)") },
    [11] = { "RIGHT",       "RIGHT",       L("Внутри справа", "Right (in)") },
    [12] = { "TOP",         "TOP",         L("Внутри сверху", "Top (in)") },
    [13] = { "BOTTOM",      "BOTTOM",      L("Внутри снизу", "Bottom (in)") },
}

Data.JUSTIFY_FOR_SIDE = {
    [1] = "LEFT", [2] = "RIGHT", [3] = "LEFT", [4] = "CENTER", [5] = "RIGHT", [6] = "LEFT",
    [7] = "RIGHT", [8] = "CENTER", [9] = "CENTER", [10] = "LEFT", [11] = "RIGHT", [12] = "CENTER", [13] = "CENTER",
}

Data.ICONS = {
    class = {
        WARRIOR     = THEME_ART .. "class-WARRIOR",
        PALADIN     = THEME_ART .. "class-PALADIN",
        HUNTER      = THEME_ART .. "class-HUNTER",
        ROGUE       = THEME_ART .. "class-ROGUE",
        PRIEST      = THEME_ART .. "class-PRIEST",
        DEATHKNIGHT = THEME_ART .. "class-DEATHKNIGHT",
        SHAMAN      = THEME_ART .. "class-SHAMAN",
        MAGE        = THEME_ART .. "class-MAGE",
        WARLOCK     = THEME_ART .. "class-WARLOCK",
        DRUID       = THEME_ART .. "class-DRUID",
    },
    type = {
        boss     = THEME_ART .. "type-boss",
        miniboss = THEME_ART .. "type-miniboss",
        elite    = THEME_ART .. "type-elite",
        caster   = THEME_ART .. "type-caster",
        idle     = THEME_ART .. "type-idle",
    },
    quest = {
        exclamation = THEME_ART .. "quest-exclamation",
        kill        = THEME_ART .. "quest-kill",
        loot        = THEME_ART .. "quest-loot",
    },
    faction = {
        Alliance = THEME_ART .. "faction-Alliance",
        Horde    = THEME_ART .. "faction-Horde",
    },
    service = {
        auction = THEME_ART .. "service-auction",
        bank    = THEME_ART .. "service-bank",
        flight  = THEME_ART .. "service-flight",
        inn     = THEME_ART .. "service-inn",
        stable  = THEME_ART .. "service-stable",
        trainer = THEME_ART .. "service-trainer",
        vendor  = THEME_ART .. "service-vendor",
    },
    social = {
        friend = THEME_ART .. "social-friend",
        group  = THEME_ART .. "social-group",
        guild  = THEME_ART .. "social-guild",
    },
    pet = {
        a = THEME_ART .. "pet-a",
        b = THEME_ART .. "pet-b",
        c = THEME_ART .. "pet-c",
        d = THEME_ART .. "pet-d",
        e = THEME_ART .. "pet-e",
        f = THEME_ART .. "pet-f",
    },
    misc = {
        combat       = THEME_ART .. "combat-sword",
        pvpFlag      = THEME_ART .. "pvp-flag",
        pvpIcon      = THEME_ART .. "pvp-icon",
        classDisc    = THEME_ART .. "class-disc",
        classDiscSoft = THEME_ART .. "class-disc-soft",
        glow         = THEME_ART .. "glow",
        glowRound    = THEME_ART .. "glow-round",
        spark        = THEME_ART .. "spark",
        execRing     = THEME_ART .. "execglow-ring",
        execSquare   = THEME_ART .. "execglow-square",
        designerRoom = THEME_ART .. "designer-room",
    },
    elite = {
        gold   = THEME_ART .. "elite-gold",
        silver = THEME_ART .. "elite-silver",
    },
}

-- ---------------------------------------------------------------------------
-- Utilities
-- ---------------------------------------------------------------------------

function Data.DeepCopy(src)
    if type(src) ~= "table" then return src end
    local dst = {}
    for k, v in pairs(src) do
        dst[Data.DeepCopy(k)] = Data.DeepCopy(v)
    end
    return dst
end

function Data.MergeDefaults(target, defaults)
    if type(target) ~= "table" then target = {} end
    for k, v in pairs(defaults) do
        if type(v) == "table" then
            if type(target[k]) ~= "table" then
                target[k] = Data.DeepCopy(v)
            else
                Data.MergeDefaults(target[k], v)
            end
        elseif target[k] == nil then
            target[k] = v
        end
    end
    return target
end

-- ---------------------------------------------------------------------------
-- Default Profile Schema (4 Unit Types)
-- ---------------------------------------------------------------------------

local function makeUnitDefaults(overrides)
    local u = {
        mode = "full",
        healthWidth = 186,
        healthHeight = 17,
        castWidth = 186,
        castHeight = 10,
        castOffsetX = 0,
        castOffsetY = -2,
        useClassColor = false,
        name = {
            enabled = true, font = "", size = 12, outline = "OUTLINE",
            color = { 1, 1, 1, 1 }, useClassColor = false,
            anchor = { side = 10, x = 4, y = 0 },
        },
        guild = {
            enabled = false, font = "", size = 10, outline = "OUTLINE",
            color = { 0.85, 0.85, 0.85, 1 },
            anchor = { side = 4, x = 0, y = -2 },
        },
        healthText = {
            enabled = true, showPercent = true, showValue = false,
            font = "", size = 12, outline = "OUTLINE",
            color = { 0.92, 0.92, 0.92, 1 },
            anchor = { side = 11, x = -4, y = 0 },
        },
        level = {
            enabled = false, font = "", size = 10, outline = "OUTLINE",
            color = { 1, 0.85, 0.25, 1 },
            box = false, boxShape = "square", boxWidth = 22, boxHeight = 15,
            anchor = { side = 6, x = 4, y = 0 },
        },
        castName = { enabled = true, size = 10, color = { 1, 1, 1, 1 }, anchor = { side = 3, x = 0, y = -2 } },
        castTimer = { enabled = true, size = 9, color = { 1, 1, 1, 1 }, anchor = { side = 11, x = -3, y = 0 } },
        castTarget = { enabled = true, size = 10, color = { 0.96, 0.99, 1, 1 }, anchor = { side = 5, x = 0, y = -2 } },
        castOnYou = { enabled = false, color = { 1, 0.18, 0.12, 1 }, pulse = true },
        raidMark = { enabled = true, size = 20, anchor = { side = 7, x = 0, y = 4 } },
        questIcon = { enabled = true, size = 18, anchor = { side = 6, x = 4, y = 0 } },
        eliteIcon = { enabled = false, showRare = true, flip = false, size = 22, anchor = { side = 7, x = 11, y = -11 } },
        typeIcon = { enabled = false, size = 16, anchor = { side = 2, x = -4, y = 0 } },
        classIcon = { enabled = false, size = 20, anchor = { side = 2, x = -4, y = 0 } },
        factionIcon = { enabled = false, size = 16, anchor = { side = 2, x = -26, y = 0 } },
        combatIcon = { enabled = false, size = 14, anchor = { side = 6, x = 4, y = 0 } },
        pvpIcon = { enabled = false, size = 14, anchor = { side = 6, x = 4, y = 0 } },
        groupIcon = { enabled = false, size = 14, anchor = { side = 1, x = 0, y = 2 } },
        serviceIcon = { enabled = false, size = 16, anchor = { side = 8, x = 0, y = 4 } },
        executeIcon = { enabled = false, threshold = 20, size = 18, anchor = { side = 6, x = 4, y = 0 } },
        threatText = { enabled = false, size = 10, anchor = { side = 7, x = 0, y = 4 } },
        dr = { enabled = false, size = 20, spacing = 2, anchor = { side = 2, x = -6, y = 0 } },
        creatureType = { enabled = false, size = 10, anchor = { side = 4, x = 0, y = -14 } },
        petTarget = { enabled = false, style = "a", size = 24, anchor = { side = 8, x = 0, y = 16 } },
        energy = { enabled = false, height = 4 },
    }
    if overrides then
        for k, v in pairs(overrides) do
            if type(v) == "table" and type(u[k]) == "table" then
                Data.MergeDefaults(u[k], v)
                for k2, v2 in pairs(v) do u[k][k2] = Data.DeepCopy(v2) end
            else
                u[k] = Data.DeepCopy(v)
            end
        end
    end
    return u
end

function Data.MakeDefaults()
    return {
        preset = "modern",
        units = {
            enemynpc       = makeUnitDefaults({ useClassColor = false }),
            enemyplayer    = makeUnitDefaults({
                useClassColor = true,
                classIcon = { enabled = true, size = 20, anchor = { side = 2, x = -4, y = 0 } },
                raidMark = { enabled = true, size = 18, anchor = { side = 7, x = 0, y = 4 } },
            }),
            friendlyplayer = makeUnitDefaults({
                mode = "nameonly",
                useClassColor = true,
                name = { enabled = true, size = 16, outline = "OUTLINE", color = { 1, 1, 1, 1 }, useClassColor = true, anchor = { side = 9, x = 0, y = 0 } },
                guild = { enabled = true, size = 10, outline = "OUTLINE", color = { 0.86, 0.86, 0.86, 1 }, anchor = { side = 4, x = 0, y = -2 } },
                groupIcon = { enabled = true, size = 14, anchor = { side = 2, x = -4, y = 0 } },
                classIcon = { enabled = true, size = 18, anchor = { side = 2, x = -4, y = 0 } },
                raidMark = { enabled = true, size = 20, anchor = { side = 8, x = 0, y = 14 } },
            }),
            friendlynpc    = makeUnitDefaults({
                mode = "nameonly",
                useClassColor = false,
                name = { enabled = true, size = 12, outline = "OUTLINE", color = { 1, 1, 1, 1 }, useClassColor = false, anchor = { side = 9, x = 0, y = 0 } },
                guild = { enabled = true, size = 10, outline = "OUTLINE", color = { 1, 0.96, 0, 1 }, anchor = { side = 4, x = 0, y = -2 } },
                raidMark = { enabled = true, size = 20, anchor = { side = 8, x = 0, y = 14 } },
            }),
        },
        style = {
            barTextureKey  = "Solid",
            barTexture     = WHITE8X8,
            castTextureKey = "Solid",
            castTexture    = WHITE8X8,
            healthBgColor  = { 0.17, 0.17, 0.17, 0.92 },
            castBgColor    = { 0.16, 0.16, 0.16, 1 },
            borderStyle    = "pixel",
            borderSize     = 1.5,
            borderColor    = { 0, 0, 0, 1 },
            roundRadius    = 5,
            castBorderSize = 1.0,
            castShowIcon   = false,
            castSpark      = true,
            gradient       = true,
            gradientAlpha  = 0.50,
            executeLine    = false,
            executeThreshold = 20,
        },
        indicators = {
            targetMarker  = { enabled = false, style = "chevron", size = 15, color = { 1, 0.84, 0.30, 1 }, offset = 2 },
            targetBorder  = { enabled = true, color = { 1, 0.804, 0, 1 }, size = 1.5 },
            targetOverlay = { enabled = true, color = { 1, 1, 1, 0.14 } },
            targetGlow    = { enabled = true, strength = 0.85, color = { 1, 0.78, 0.12, 0.55 } },
            focusBorder   = { enabled = true, color = { 0, 1, 0.94, 1 }, size = 1.5 },
            focusOverlay  = { enabled = true, texture = "stripes", color = { 0, 0, 0, 0.48 }, size = 16, additive = false },
            mouseoverGlow = { enabled = true, strength = 0.45, color = { 1, 1, 1, 1 } },
        },
        colors = {
            hostile  = { 0.918, 0.129, 0.071, 1 },
            neutral  = { 0.925, 0.80, 0.267, 1 },
            friendly = { 0.024, 0.824, 0.024, 1 },
            tapped   = { 0.74, 0.74, 0.74, 1 },
            caster   = { enabled = true, color = { 1, 0, 0.839, 1 } },
            boss     = { enabled = true, color = { 0.64, 0.21, 0.93, 1 } },
            miniboss = { enabled = true, color = { 0.16, 0.72, 0.96, 1 } },
            elite    = { enabled = true, color = { 0.96, 0.62, 0.14, 1 } },
            quest    = { enabled = true, color = { 1, 0.369, 0, 1 } },
            threat   = {
                enabled = true,
                none  = { 0.14, 0.76, 0.38, 1 },
                low   = { 1.0,  0.84, 0.0,  1 },
                high  = { 1.0,  0.46, 0.0,  1 },
                aggro = { 0.96, 0.08, 0.08, 1 },
            },
            cast     = { open = { 1, 0.729, 0, 1 }, busy = { 1, 0.553, 0, 1 }, shut = { 0.631, 0.631, 0.631, 1 }, kickReady = { 0.118, 1, 0, 1 } },
            debuffColors = { enabled = false, list = {} },
        },
        auras = {
            debuffs = true,
            buffs = false,
            cc = true,
            mineOnly = true,
            width = 21,
            height = 19,
            pandemicColor = { 1, 0.25, 0.25, 1 },
            pandemicThreshold = 30,
            customTrack = {},
            customHide = {},
        },
        behaviour = {
            nonTargetAlpha         = 0.55,
            outOfCombatAlpha       = 0.85,
            targetAlpha            = 1.0,
            castHighlight          = true,
            hideFriendsInCombat    = false,
            friendlyShrinkClickboxInCombat = true,
            groupNameGlow          = true,
            partyNameGlow          = true,
            raidNameGlow           = true,
            groupNameGlowStrength  = 0.8,
            hideFriendlyInDungeons = true,
            onlyShowCombatMobs     = true,
            hideTotems             = false,
            totemIcons             = true,
            totemIconSize          = 26,
            hideMinions            = true,
            mouseoverFullAlpha     = true,
        },
        sizing = {
            targetScale     = 1.15,
            nonTargetScale  = 0.95,
            stacking        = true,
            stackFriends    = false,
            stackForever    = true,
            verticalSpacing = 1.05,
            clickWidth      = 190,
            clickHeight     = 26,
            smallPlates     = { enabled = false, scale = 0.72, minions = true },
        },
    }
end

local function makePresetBlock(presetKey)
    local fresh = Data.MakeDefaults()
    if presetKey == "rounded" then
        fresh.style.borderStyle = "rounded"
        fresh.style.roundRadius = 5
        fresh.style.borderSize = 2.0
        fresh.style.barTextureKey = "Plate Forever"
        fresh.style.barTexture = BAR_ART .. "Plate-Forever"
        fresh.style.castTextureKey = "Plate Forever"
        fresh.style.castTexture = BAR_ART .. "Plate-Forever"
        for _, k in ipairs({ "enemynpc", "enemyplayer" }) do
            fresh.units[k].healthHeight = 16
            fresh.units[k].castWidth = 182
            fresh.units[k].castHeight = 9
        end
        fresh.indicators.targetMarker.enabled = true
        fresh.indicators.targetMarker.style = "chevron"
        fresh.indicators.targetBorder.size = 2.5
    elseif presetKey == "classic" then
        fresh.style.borderStyle = "classic"
        fresh.style.barTextureKey = "WoW Forever Stat"
        fresh.style.barTexture = BAR_ART .. "Forever-StatBar"
        fresh.style.castTextureKey = "WoW Forever Stat"
        fresh.style.castTexture = BAR_ART .. "Forever-StatBar"
        fresh.style.gradient = false
        fresh.style.healthBgColor = { 0, 0, 0, 0.85 }
        fresh.style.castShowIcon = true
        fresh.indicators.targetMarker.enabled = false
        fresh.indicators.targetOverlay.enabled = false
        fresh.colors.caster.enabled = false
        for _, k in ipairs({ "enemynpc", "enemyplayer" }) do
            local u = fresh.units[k]
            u.healthWidth = 156
            u.healthHeight = 14
            u.castWidth = 156
            u.castHeight = 11
            u.name.anchor = { side = 8, x = 0, y = 3 }
            u.name.size = 13
            u.healthText.anchor = { side = 9, x = 0, y = 0 }
            u.healthText.showPercent = false
            u.healthText.showValue = true
            u.healthText.size = 11
            u.level.enabled = true
            u.level.box = true
            u.level.boxShape = "square"
            u.level.boxWidth = 22
            u.level.boxHeight = 16
            u.level.anchor = { side = 6, x = 3, y = 0 }
            u.raidMark.anchor = { side = 7, x = 0, y = 4 }
            u.raidMark.size = 18
            u.eliteIcon.enabled = true
            u.eliteIcon.size = 22
            u.eliteIcon.anchor = { side = 7, x = 11, y = -11 }
            u.castName.anchor = { side = 10, x = 4, y = 0 }
            u.castName.size = 9
        end
    end
    return {
        units = fresh.units,
        style = fresh.style,
        indicators = fresh.indicators,
        colors = fresh.colors,
    }
end

local PRESERVED_UNIT_FIELDS = {
    "classIcon", "typeIcon", "executeIcon", "factionIcon", "combatIcon", "pvpIcon",
    "groupIcon", "serviceIcon", "petTarget", "threatText", "creatureType", "dr",
    "questIcon", "energy", "castOnYou", "guild",
}

function Data.ApplyPreset(profile, presetKey, resetToDefaults)
    if type(profile) ~= "table" then return end
    presetKey = presetKey or "modern"
    profile.savedStyles = nil
    local src = makePresetBlock(presetKey)
    if not resetToDefaults then
        if type(profile.units) == "table" then
            for uk, newU in pairs(src.units) do
                local oldU = profile.units[uk]
                if type(oldU) == "table" then
                    for _, field in ipairs(PRESERVED_UNIT_FIELDS) do
                        if oldU[field] ~= nil then
                            newU[field] = Data.DeepCopy(oldU[field])
                        end
                    end
                    if oldU.level and oldU.level.boxShape and newU.level then
                        newU.level.boxShape = oldU.level.boxShape
                    end
                end
            end
        end
        if type(profile.style) == "table" then
            if profile.style.borderColor ~= nil then src.style.borderColor = Data.DeepCopy(profile.style.borderColor) end
            if profile.style.executeLine ~= nil then src.style.executeLine = profile.style.executeLine end
            if profile.style.executeThreshold ~= nil then src.style.executeThreshold = profile.style.executeThreshold end
        end
    else
        profile.colors = src.colors
    end
    profile.units = src.units
    profile.style = src.style
    profile.indicators = src.indicators
    profile.preset = presetKey
end

function Data.ResetPresetDefaults(profile, presetKey)
    if type(profile) ~= "table" then return end
    Data.ApplyPreset(profile, presetKey or profile.preset or "modern", true)
end

-- ---------------------------------------------------------------------------
-- Profile Store & Legacy Compatibility
-- ---------------------------------------------------------------------------

function Data.SyncLegacyConfig(profile, db)
    if type(profile) ~= "table" or type(db) ~= "table" then return end
    local uEnemy = profile.units and profile.units.enemynpc
    local uFriend = profile.units and profile.units.friendlyplayer
    local uFriendNpc = profile.units and profile.units.friendlynpc
    local st = profile.style or {}
    local bh = profile.behaviour or {}
    local sz = profile.sizing or {}

    if st.barTexture then db.barTexture = st.barTexture end
    if st.castTexture then db.castTexture = st.castTexture end
    if uEnemy then
        db.widthEnemy = uEnemy.healthWidth
        db.heightEnemy = uEnemy.healthHeight
        db.castWidthEnemy = uEnemy.castWidth
        db.castHeightEnemy = uEnemy.castHeight
        db.castX = uEnemy.castOffsetX or 0
        db.castY = math.abs(uEnemy.castOffsetY or 2)
        db.showEliteDragon = uEnemy.eliteIcon and uEnemy.eliteIcon.enabled and true or false
        db.level = uEnemy.level and uEnemy.level.enabled and true or false
        db.nameSizeEnemy = uEnemy.name and uEnemy.name.size or 12
        db.classColourEnemy = profile.units.enemyplayer and profile.units.enemyplayer.useClassColor or false
    end
    if uFriend then
        db.widthFriend = uFriend.healthWidth
        db.heightFriend = uFriend.healthHeight
        db.castWidthFriend = uFriend.castWidth
        db.castHeightFriend = uFriend.castHeight
        db.nameSizeFriend = uFriend.name and uFriend.name.size or 16
        db.classColourFriend = uFriend.useClassColor
        db.friendlyNameOnly = (uFriend.mode == "nameonly")
        if uFriend.guild and uFriend.guild.enabled ~= nil then db.playerGuilds = uFriend.guild.enabled end
    end
    if uFriendNpc then
        db.friendlyNPCNameOnly = (uFriendNpc.mode == "nameonly")
        if uFriendNpc.guild and uFriendNpc.guild.enabled ~= nil then db.npcTitles = uFriendNpc.guild.enabled end
    end
    if uFriend and uFriend.guild and uFriend.guild.size then
        db.subtitleSize = uFriend.guild.size
    elseif uFriendNpc and uFriendNpc.guild and uFriendNpc.guild.size then
        db.subtitleSize = uFriendNpc.guild.size
    end
    db.castIcon = st.castShowIcon and true or false
    if profile.auras then
        db.auraDebuffs = profile.auras.debuffs
        db.auraBuffs = profile.auras.buffs
        db.auraMine = profile.auras.mineOnly
        db.auraWidth = profile.auras.width or 21
        db.auraHeight = profile.auras.height or 19
        db.auraSize = math.max(db.auraWidth, db.auraHeight)
    end
    if bh then
        if bh.hideTotems ~= nil then db.hideTotems = bh.hideTotems end
        if bh.totemIcons ~= nil then db.totemIcons = bh.totemIcons end
        if bh.totemIconSize then db.totemIconSize = bh.totemIconSize end
        if bh.hideMinions ~= nil then db.hideMinions = bh.hideMinions end
        if bh.onlyShowCombatMobs ~= nil then db.onlyShowCombatMobs = bh.onlyShowCombatMobs end
    end
    if sz.targetScale then db.targetScale = sz.targetScale end
    if sz.nonTargetScale then db.nonTargetScale = sz.nonTargetScale end
    if sz.stacking ~= nil then db.stacking = sz.stacking end
    if sz.stackFriends ~= nil then db.stackFriends = sz.stackFriends end
    if sz.stackForever ~= nil then db.stackForever = sz.stackForever end
    if sz.verticalSpacing then db.verticalSpacing = sz.verticalSpacing end
    if sz.clickWidth then db.clickWidth = sz.clickWidth end
    if sz.clickHeight then db.clickHeight = sz.clickHeight end
    if bh.nonTargetAlpha then db.nonTargetAlpha = bh.nonTargetAlpha end
    if bh.outOfCombatAlpha then db.outOfCombatAlpha = bh.outOfCombatAlpha end
    if bh.hideFriendsInCombat ~= nil then db.hideFriendsInCombat = bh.hideFriendsInCombat end
    if bh.friendlyShrinkClickboxInCombat ~= nil then db.friendlyShrinkClickboxInCombat = bh.friendlyShrinkClickboxInCombat end
    if bh.partyNameGlow ~= nil then db.partyNameGlow = bh.partyNameGlow end
    if bh.raidNameGlow ~= nil then db.raidNameGlow = bh.raidNameGlow end
    if bh.groupNameGlow ~= nil or bh.partyNameGlow ~= nil or bh.raidNameGlow ~= nil then
        db.groupNameGlow = (bh.groupNameGlow ~= false) and ((bh.partyNameGlow ~= false) or (bh.raidNameGlow ~= false))
    end
    if bh.groupNameGlowStrength ~= nil then db.groupNameGlowStrength = bh.groupNameGlowStrength end
    if bh.hideFriendlyInDungeons ~= nil then db.hideFriendlyInDungeons = bh.hideFriendlyInDungeons end
end

local function seedFromFlat(profile, db)
    if type(db) ~= "table" then return end
    if type(db.barTexture) == "string" and db.barTexture ~= "" then profile.style.barTexture = db.barTexture end
    if type(db.castTexture) == "string" and db.castTexture ~= "" then profile.style.castTexture = db.castTexture end
    if type(db.widthEnemy) == "number" then profile.units.enemynpc.healthWidth = db.widthEnemy; profile.units.enemyplayer.healthWidth = db.widthEnemy end
    if type(db.heightEnemy) == "number" then profile.units.enemynpc.healthHeight = db.heightEnemy; profile.units.enemyplayer.healthHeight = db.heightEnemy end
    if type(db.widthFriend) == "number" then profile.units.friendlyplayer.healthWidth = db.widthFriend; profile.units.friendlynpc.healthWidth = db.widthFriend end
    if type(db.heightFriend) == "number" then profile.units.friendlyplayer.healthHeight = db.heightFriend; profile.units.friendlynpc.healthHeight = db.heightFriend end
    if type(db.targetScale) == "number" then profile.sizing.targetScale = db.targetScale end
    if type(db.nonTargetScale) == "number" then profile.sizing.nonTargetScale = db.nonTargetScale end
    if type(db.nonTargetAlpha) == "number" then profile.behaviour.nonTargetAlpha = db.nonTargetAlpha end
    if type(db.outOfCombatAlpha) == "number" then profile.behaviour.outOfCombatAlpha = db.outOfCombatAlpha end
    if db.hideFriendsInCombat ~= nil then profile.behaviour.hideFriendsInCombat = db.hideFriendsInCombat end
    if db.friendlyShrinkClickboxInCombat ~= nil then profile.behaviour.friendlyShrinkClickboxInCombat = db.friendlyShrinkClickboxInCombat end
    if db.groupNameGlow ~= nil then profile.behaviour.groupNameGlow = db.groupNameGlow end
    if db.partyNameGlow ~= nil then profile.behaviour.partyNameGlow = db.partyNameGlow end
    if db.raidNameGlow ~= nil then profile.behaviour.raidNameGlow = db.raidNameGlow end
    if type(db.groupNameGlowStrength) == "number" then profile.behaviour.groupNameGlowStrength = db.groupNameGlowStrength end
    if db.hideFriendlyInDungeons ~= nil then profile.behaviour.hideFriendlyInDungeons = db.hideFriendlyInDungeons end
    if db.friendlyNameOnly ~= nil then profile.units.friendlyplayer.mode = db.friendlyNameOnly and "nameonly" or "full" end
    if db.friendlyNPCNameOnly ~= nil then profile.units.friendlynpc.mode = db.friendlyNPCNameOnly and "nameonly" or "full" end
    if db.stackFriends ~= nil then profile.sizing.stackFriends = db.stackFriends end
end

function Data.InitDB(db)
    if type(db) ~= "table" then return nil end
    if type(db.profiles) ~= "table" then db.profiles = {} end
    if type(db.activeProfile) ~= "string" or db.activeProfile == "" then
        db.activeProfile = "Default"
    end
    if not db.themePresetV2 then
        db.profiles.Default = Data.MakeDefaults()
        db.activeProfile = "Default"
        db.themePresetV2 = true
        db.themeExecLineOffV1 = true
        db.themeRaidMarkPosV1 = true
        db.themeStackForeverV1 = true
        db.themeBorderColorV1 = true
        db.themeBorderBlackV1 = true
        db.themeClassicLayoutRestoreV1 = true
        db.themeServicePosV1 = true
        db.themeCombatFilterV1 = true
        db.themeElitePosV1 = true
        db.themeEliteArtV2 = true
        db.themeEliteSizeV3 = true
        db.themeElitePosV4 = true
        db.themeThreatColorsV1 = true
        db.themeFriendlyGroupIconV1 = true
        db.themeFriendlyClickboxV1 = true
        Data.SyncLegacyConfig(db.profiles.Default, db)
        return db.profiles.Default
    end
    local name = db.activeProfile
    if type(db.profiles[name]) ~= "table" then
        db.profiles[name] = Data.MakeDefaults()
    else
        Data.MergeDefaults(db.profiles[name], Data.MakeDefaults())
    end
    if not db.themeExecLineOffV1 then
        db.themeExecLineOffV1 = true
        for _, prof in pairs(db.profiles) do
            if type(prof) == "table" and type(prof.style) == "table" then
                prof.style.executeLine = false
            end
        end
    end
    if not db.themeRaidMarkPosV1 then
        db.themeRaidMarkPosV1 = true
        for _, prof in pairs(db.profiles) do
            if type(prof) == "table" and type(prof.units) == "table" then
                for _, uk in ipairs({ "enemynpc", "enemyplayer" }) do
                    local rm = prof.units[uk] and prof.units[uk].raidMark
                    if rm and rm.anchor and ((rm.anchor.side == 2 and rm.anchor.x == -8 and rm.anchor.y == 0)
                        or (rm.anchor.side == 8 and rm.anchor.x == 0 and rm.anchor.y == 18)) then
                        rm.anchor = { side = 7, x = 0, y = 4 }
                    end
                end
            end
        end
    end
    if not db.themeStackForeverV1 then
        db.themeStackForeverV1 = true
        for _, prof in pairs(db.profiles) do
            if type(prof) == "table" and type(prof.sizing) == "table" then
                prof.sizing.stackForever = true
            end
        end
        Data.SyncLegacyConfig(db.profiles[name], db)
    end
    if not db.themeBorderColorV1 then
        db.themeBorderColorV1 = true
    end
    if not db.themeBorderBlackV1 then
        db.themeBorderBlackV1 = true
        for _, prof in pairs(db.profiles) do
            local st = type(prof) == "table" and prof.style
            local bc = st and st.borderColor
            if type(bc) == "table"
                and math.abs((bc[1] or 0) - 0.68) < 0.02
                and math.abs((bc[2] or 0) - 0.56) < 0.02
                and math.abs((bc[3] or 0) - 0.36) < 0.02 then
                st.borderColor = { 0, 0, 0, 1 }
            end
        end
    end
    if not db.themeServicePosV1 then
        db.themeServicePosV1 = true
        for _, prof in pairs(db.profiles) do
            if type(prof) == "table" and type(prof.units) == "table" then
                for _, u in pairs(prof.units) do
                    local si = type(u) == "table" and u.serviceIcon
                    if si and si.anchor and si.anchor.side == 8 and si.anchor.x == 0 and si.anchor.y == 16 then
                        si.anchor.y = 4
                    end
                end
            end
        end
    end
    if not db.themeClassicLayoutRestoreV1 then
        db.themeClassicLayoutRestoreV1 = true
        for _, prof in pairs(db.profiles) do
            if type(prof) == "table" then
                prof.savedStyles = nil
                local en = prof.units and prof.units.enemynpc
                if prof.preset == "classic" and en
                    and en.level and en.level.enabled == false and en.name and en.name.anchor and en.name.anchor.side == 10 then
                    Data.ResetPresetDefaults(prof, "classic")
                end
            end
        end
        Data.SyncLegacyConfig(db.profiles[name], db)
    end
    if not db.themeCombatFilterV1 then
        db.themeCombatFilterV1 = true
        for _, prof in pairs(db.profiles) do
            if type(prof) == "table" and type(prof.behaviour) == "table" then
                prof.behaviour.onlyShowCombatMobs = true
            end
        end
        Data.SyncLegacyConfig(db.profiles[name], db)
    end
    if not db.themeElitePosV1 then
        db.themeElitePosV1 = true
        for _, prof in pairs(db.profiles) do
            if type(prof) == "table" and type(prof.units) == "table" then
                for _, u in pairs(prof.units) do
                    local el = type(u) == "table" and u.eliteIcon
                    if el and el.anchor then
                        if el.anchor.side == 6 and el.anchor.x == 4 and el.anchor.y == 0 then
                            el.anchor.x = -16; el.size = 24
                        elseif el.anchor.side == 6 and el.anchor.x == 22 and el.anchor.y == 0 then
                            el.anchor.x = 1; el.anchor.y = -1; el.size = 30
                        end
                    end
                end
            end
        end
    end
    if not db.themeEliteArtV2 then
        db.themeEliteArtV2 = true
        for _, prof in pairs(db.profiles) do
            if type(prof) == "table" and type(prof.units) == "table" then
                for _, u in pairs(prof.units) do
                    local el = type(u) == "table" and u.eliteIcon
                    if el and el.anchor then
                        if el.anchor.side == 6 and el.anchor.x == -16 and el.anchor.y == 0 and el.size == 24 then
                            el.anchor.x = -10; el.anchor.y = 7; el.size = 20
                        elseif el.anchor.side == 6 and el.anchor.x == 1 and el.anchor.y == -1 and el.size == 30 then
                            el.anchor.x = 14; el.anchor.y = 8; el.size = 22
                        end
                    end
                end
            end
        end
    end
    if not db.themeEliteSizeV3 then
        db.themeEliteSizeV3 = true
        for _, prof in pairs(db.profiles) do
            if type(prof) == "table" and type(prof.units) == "table" then
                for _, u in pairs(prof.units) do
                    local el = type(u) == "table" and u.eliteIcon
                    if el and (el.size == 20 or el.size == 22 or el.size == 24) then
                        el.size = 28
                    end
                end
            end
        end
    end
    if not db.themeFriendlyClickboxV1 then
        db.themeFriendlyClickboxV1 = true
        for _, prof in pairs(db.profiles) do
            if type(prof) == "table" and type(prof.behaviour) == "table" then
                prof.behaviour.hideFriendsInCombat = false
                prof.behaviour.friendlyShrinkClickboxInCombat = true
            end
        end
        Data.SyncLegacyConfig(db.profiles[name], db)
    end
    if not db.themeElitePosV4 then
        db.themeElitePosV4 = true
        for _, prof in pairs(db.profiles) do
            if type(prof) == "table" and type(prof.units) == "table" then
                for _, u in pairs(prof.units) do
                    local el = type(u) == "table" and u.eliteIcon
                    if el and (el.size == 28 or (el.anchor and el.anchor.side == 6)) then
                        el.size = 22
                        el.anchor = { side = 7, x = 11, y = -11 }
                    end
                end
            end
        end
    end
    if not db.themeThreatColorsV1 then
        db.themeThreatColorsV1 = true
        for _, prof in pairs(db.profiles) do
            local th = type(prof) == "table" and type(prof.colors) == "table" and prof.colors.threat
            if th then
                th.none  = th.none  or { 0.14, 0.76, 0.38, 1 }
                th.low   = th.low   or { 1.0,  0.84, 0.0,  1 }
                th.high  = { 1.0, 0.46, 0.0, 1 }
                th.aggro = th.aggro or { 0.96, 0.08, 0.08, 1 }
            end
        end
    end
    if not db.themeFriendlyGroupIconV1 then
        db.themeFriendlyGroupIconV1 = true
        for _, prof in pairs(db.profiles) do
            local fp = type(prof) == "table" and type(prof.units) == "table" and prof.units.friendlyplayer
            if fp then
                fp.groupIcon = fp.groupIcon or { size = 14, anchor = { side = 2, x = -4, y = 0 } }
                fp.groupIcon.enabled = true
            end
        end
    end
    return db.profiles[name]
end

function Data.GetProfile(db)
    if type(db) == "table" and db.themePresetV2 and db.profiles and db.activeProfile then
        local p = db.profiles[db.activeProfile]
        if p then return p end
    end
    if type(db) ~= "table" then return Data.MakeDefaults() end
    return Data.InitDB(db)
end

function Data.ListProfiles(db)
    if type(db) ~= "table" or type(db.profiles) ~= "table" then return { "Default" } end
    local out = {}
    for k in pairs(db.profiles) do out[#out + 1] = k end
    table.sort(out)
    return out
end

function Data.SetProfile(db, name)
    if type(db) ~= "table" or type(name) ~= "string" or name == "" then return nil end
    Data.InitDB(db)
    if type(db.profiles[name]) ~= "table" then
        db.profiles[name] = Data.MakeDefaults()
    else
        Data.MergeDefaults(db.profiles[name], Data.MakeDefaults())
    end
    db.activeProfile = name
    Data.SyncLegacyConfig(db.profiles[name], db)
    if not db.themeCombatFilterV1 then
        db.themeCombatFilterV1 = true
        for _, prof in pairs(db.profiles) do
            if type(prof) == "table" and type(prof.behaviour) == "table" then
                prof.behaviour.onlyShowCombatMobs = true
            end
        end
        Data.SyncLegacyConfig(db.profiles[name], db)
    end
    if not db.themeElitePosV1 then
        db.themeElitePosV1 = true
        for _, prof in pairs(db.profiles) do
            if type(prof) == "table" and type(prof.units) == "table" then
                for _, u in pairs(prof.units) do
                    local el = type(u) == "table" and u.eliteIcon
                    if el and el.anchor then
                        if el.anchor.side == 6 and el.anchor.x == 4 and el.anchor.y == 0 then
                            el.anchor.x = -16; el.size = 24
                        elseif el.anchor.side == 6 and el.anchor.x == 22 and el.anchor.y == 0 then
                            el.anchor.x = 1; el.anchor.y = -1; el.size = 30
                        end
                    end
                end
            end
        end
    end
    if not db.themeEliteArtV2 then
        db.themeEliteArtV2 = true
        for _, prof in pairs(db.profiles) do
            if type(prof) == "table" and type(prof.units) == "table" then
                for _, u in pairs(prof.units) do
                    local el = type(u) == "table" and u.eliteIcon
                    if el and el.anchor then
                        if el.anchor.side == 6 and el.anchor.x == -16 and el.anchor.y == 0 and el.size == 24 then
                            el.anchor.x = -10; el.anchor.y = 7; el.size = 20
                        elseif el.anchor.side == 6 and el.anchor.x == 1 and el.anchor.y == -1 and el.size == 30 then
                            el.anchor.x = 14; el.anchor.y = 8; el.size = 22
                        end
                    end
                end
            end
        end
    end
    if not db.themeEliteSizeV3 then
        db.themeEliteSizeV3 = true
        for _, prof in pairs(db.profiles) do
            if type(prof) == "table" and type(prof.units) == "table" then
                for _, u in pairs(prof.units) do
                    local el = type(u) == "table" and u.eliteIcon
                    if el and (el.size == 20 or el.size == 22 or el.size == 24) then
                        el.size = 28
                    end
                end
            end
        end
    end
    if not db.themeFriendlyClickboxV1 then
        db.themeFriendlyClickboxV1 = true
        for _, prof in pairs(db.profiles) do
            if type(prof) == "table" and type(prof.behaviour) == "table" then
                prof.behaviour.hideFriendsInCombat = false
                prof.behaviour.friendlyShrinkClickboxInCombat = true
            end
        end
        Data.SyncLegacyConfig(db.profiles[name], db)
    end
    if not db.themeElitePosV4 then
        db.themeElitePosV4 = true
        for _, prof in pairs(db.profiles) do
            if type(prof) == "table" and type(prof.units) == "table" then
                for _, u in pairs(prof.units) do
                    local el = type(u) == "table" and u.eliteIcon
                    if el and (el.size == 28 or (el.anchor and el.anchor.side == 6)) then
                        el.size = 22
                        el.anchor = { side = 7, x = 11, y = -11 }
                    end
                end
            end
        end
    end
    if not db.themeThreatColorsV1 then
        db.themeThreatColorsV1 = true
        for _, prof in pairs(db.profiles) do
            local th = type(prof) == "table" and type(prof.colors) == "table" and prof.colors.threat
            if th then
                th.none  = th.none  or { 0.14, 0.76, 0.38, 1 }
                th.low   = th.low   or { 1.0,  0.84, 0.0,  1 }
                th.high  = { 1.0, 0.46, 0.0, 1 }
                th.aggro = th.aggro or { 0.96, 0.08, 0.08, 1 }
            end
        end
    end
    if not db.themeFriendlyGroupIconV1 then
        db.themeFriendlyGroupIconV1 = true
        for _, prof in pairs(db.profiles) do
            local fp = type(prof) == "table" and type(prof.units) == "table" and prof.units.friendlyplayer
            if fp then
                fp.groupIcon = fp.groupIcon or { size = 14, anchor = { side = 2, x = -4, y = 0 } }
                fp.groupIcon.enabled = true
            end
        end
    end
    return db.profiles[name]
end

function Data.CreateProfile(db, name, copyFrom)
    if type(db) ~= "table" or type(name) ~= "string" or name == "" then return nil end
    Data.InitDB(db)
    local src = copyFrom and db.profiles[copyFrom]
    if type(src) == "table" then
        db.profiles[name] = Data.MergeDefaults(Data.DeepCopy(src), Data.MakeDefaults())
    else
        db.profiles[name] = Data.MakeDefaults()
    end
    db.activeProfile = name
    Data.SyncLegacyConfig(db.profiles[name], db)
    if not db.themeCombatFilterV1 then
        db.themeCombatFilterV1 = true
        for _, prof in pairs(db.profiles) do
            if type(prof) == "table" and type(prof.behaviour) == "table" then
                prof.behaviour.onlyShowCombatMobs = true
            end
        end
        Data.SyncLegacyConfig(db.profiles[name], db)
    end
    if not db.themeElitePosV1 then
        db.themeElitePosV1 = true
        for _, prof in pairs(db.profiles) do
            if type(prof) == "table" and type(prof.units) == "table" then
                for _, u in pairs(prof.units) do
                    local el = type(u) == "table" and u.eliteIcon
                    if el and el.anchor then
                        if el.anchor.side == 6 and el.anchor.x == 4 and el.anchor.y == 0 then
                            el.anchor.x = -16; el.size = 24
                        elseif el.anchor.side == 6 and el.anchor.x == 22 and el.anchor.y == 0 then
                            el.anchor.x = 1; el.anchor.y = -1; el.size = 30
                        end
                    end
                end
            end
        end
    end
    if not db.themeEliteArtV2 then
        db.themeEliteArtV2 = true
        for _, prof in pairs(db.profiles) do
            if type(prof) == "table" and type(prof.units) == "table" then
                for _, u in pairs(prof.units) do
                    local el = type(u) == "table" and u.eliteIcon
                    if el and el.anchor then
                        if el.anchor.side == 6 and el.anchor.x == -16 and el.anchor.y == 0 and el.size == 24 then
                            el.anchor.x = -10; el.anchor.y = 7; el.size = 20
                        elseif el.anchor.side == 6 and el.anchor.x == 1 and el.anchor.y == -1 and el.size == 30 then
                            el.anchor.x = 14; el.anchor.y = 8; el.size = 22
                        end
                    end
                end
            end
        end
    end
    if not db.themeEliteSizeV3 then
        db.themeEliteSizeV3 = true
        for _, prof in pairs(db.profiles) do
            if type(prof) == "table" and type(prof.units) == "table" then
                for _, u in pairs(prof.units) do
                    local el = type(u) == "table" and u.eliteIcon
                    if el and (el.size == 20 or el.size == 22 or el.size == 24) then
                        el.size = 28
                    end
                end
            end
        end
    end
    if not db.themeFriendlyClickboxV1 then
        db.themeFriendlyClickboxV1 = true
        for _, prof in pairs(db.profiles) do
            if type(prof) == "table" and type(prof.behaviour) == "table" then
                prof.behaviour.hideFriendsInCombat = false
                prof.behaviour.friendlyShrinkClickboxInCombat = true
            end
        end
        Data.SyncLegacyConfig(db.profiles[name], db)
    end
    if not db.themeElitePosV4 then
        db.themeElitePosV4 = true
        for _, prof in pairs(db.profiles) do
            if type(prof) == "table" and type(prof.units) == "table" then
                for _, u in pairs(prof.units) do
                    local el = type(u) == "table" and u.eliteIcon
                    if el and (el.size == 28 or (el.anchor and el.anchor.side == 6)) then
                        el.size = 22
                        el.anchor = { side = 7, x = 11, y = -11 }
                    end
                end
            end
        end
    end
    if not db.themeThreatColorsV1 then
        db.themeThreatColorsV1 = true
        for _, prof in pairs(db.profiles) do
            local th = type(prof) == "table" and type(prof.colors) == "table" and prof.colors.threat
            if th then
                th.none  = th.none  or { 0.14, 0.76, 0.38, 1 }
                th.low   = th.low   or { 1.0,  0.84, 0.0,  1 }
                th.high  = { 1.0, 0.46, 0.0, 1 }
                th.aggro = th.aggro or { 0.96, 0.08, 0.08, 1 }
            end
        end
    end
    if not db.themeFriendlyGroupIconV1 then
        db.themeFriendlyGroupIconV1 = true
        for _, prof in pairs(db.profiles) do
            local fp = type(prof) == "table" and type(prof.units) == "table" and prof.units.friendlyplayer
            if fp then
                fp.groupIcon = fp.groupIcon or { size = 14, anchor = { side = 2, x = -4, y = 0 } }
                fp.groupIcon.enabled = true
            end
        end
    end
    return db.profiles[name]
end

function Data.DeleteProfile(db, name)
    if type(db) ~= "table" or type(db.profiles) ~= "table" or type(name) ~= "string" then return false end
    if not db.profiles[name] then return false end
    local count = 0
    for _ in pairs(db.profiles) do count = count + 1 end
    if count <= 1 then return false end
    db.profiles[name] = nil
    if db.activeProfile == name then
        local list = Data.ListProfiles(db)
        Data.SetProfile(db, list[1] or "Default")
    end
    return true
end

function Data.ResetProfile(db)
    if type(db) ~= "table" then return nil end
    Data.InitDB(db)
    local name = db.activeProfile
    db.profiles[name] = Data.MakeDefaults()
    Data.SyncLegacyConfig(db.profiles[name], db)
    if not db.themeCombatFilterV1 then
        db.themeCombatFilterV1 = true
        for _, prof in pairs(db.profiles) do
            if type(prof) == "table" and type(prof.behaviour) == "table" then
                prof.behaviour.onlyShowCombatMobs = true
            end
        end
        Data.SyncLegacyConfig(db.profiles[name], db)
    end
    if not db.themeElitePosV1 then
        db.themeElitePosV1 = true
        for _, prof in pairs(db.profiles) do
            if type(prof) == "table" and type(prof.units) == "table" then
                for _, u in pairs(prof.units) do
                    local el = type(u) == "table" and u.eliteIcon
                    if el and el.anchor then
                        if el.anchor.side == 6 and el.anchor.x == 4 and el.anchor.y == 0 then
                            el.anchor.x = -16; el.size = 24
                        elseif el.anchor.side == 6 and el.anchor.x == 22 and el.anchor.y == 0 then
                            el.anchor.x = 1; el.anchor.y = -1; el.size = 30
                        end
                    end
                end
            end
        end
    end
    if not db.themeEliteArtV2 then
        db.themeEliteArtV2 = true
        for _, prof in pairs(db.profiles) do
            if type(prof) == "table" and type(prof.units) == "table" then
                for _, u in pairs(prof.units) do
                    local el = type(u) == "table" and u.eliteIcon
                    if el and el.anchor then
                        if el.anchor.side == 6 and el.anchor.x == -16 and el.anchor.y == 0 and el.size == 24 then
                            el.anchor.x = -10; el.anchor.y = 7; el.size = 20
                        elseif el.anchor.side == 6 and el.anchor.x == 1 and el.anchor.y == -1 and el.size == 30 then
                            el.anchor.x = 14; el.anchor.y = 8; el.size = 22
                        end
                    end
                end
            end
        end
    end
    if not db.themeEliteSizeV3 then
        db.themeEliteSizeV3 = true
        for _, prof in pairs(db.profiles) do
            if type(prof) == "table" and type(prof.units) == "table" then
                for _, u in pairs(prof.units) do
                    local el = type(u) == "table" and u.eliteIcon
                    if el and (el.size == 20 or el.size == 22 or el.size == 24) then
                        el.size = 28
                    end
                end
            end
        end
    end
    if not db.themeFriendlyClickboxV1 then
        db.themeFriendlyClickboxV1 = true
        for _, prof in pairs(db.profiles) do
            if type(prof) == "table" and type(prof.behaviour) == "table" then
                prof.behaviour.hideFriendsInCombat = false
                prof.behaviour.friendlyShrinkClickboxInCombat = true
            end
        end
        Data.SyncLegacyConfig(db.profiles[name], db)
    end
    if not db.themeElitePosV4 then
        db.themeElitePosV4 = true
        for _, prof in pairs(db.profiles) do
            if type(prof) == "table" and type(prof.units) == "table" then
                for _, u in pairs(prof.units) do
                    local el = type(u) == "table" and u.eliteIcon
                    if el and (el.size == 28 or (el.anchor and el.anchor.side == 6)) then
                        el.size = 22
                        el.anchor = { side = 7, x = 11, y = -11 }
                    end
                end
            end
        end
    end
    if not db.themeThreatColorsV1 then
        db.themeThreatColorsV1 = true
        for _, prof in pairs(db.profiles) do
            local th = type(prof) == "table" and type(prof.colors) == "table" and prof.colors.threat
            if th then
                th.none  = th.none  or { 0.14, 0.76, 0.38, 1 }
                th.low   = th.low   or { 1.0,  0.84, 0.0,  1 }
                th.high  = { 1.0, 0.46, 0.0, 1 }
                th.aggro = th.aggro or { 0.96, 0.08, 0.08, 1 }
            end
        end
    end
    if not db.themeFriendlyGroupIconV1 then
        db.themeFriendlyGroupIconV1 = true
        for _, prof in pairs(db.profiles) do
            local fp = type(prof) == "table" and type(prof.units) == "table" and prof.units.friendlyplayer
            if fp then
                fp.groupIcon = fp.groupIcon or { size = 14, anchor = { side = 2, x = -4, y = 0 } }
                fp.groupIcon.enabled = true
            end
        end
    end
    return db.profiles[name]
end

-- ---------------------------------------------------------------------------
-- Pure Lua 5.1 Serializer / Deserializer (safe recursive parser)
-- ---------------------------------------------------------------------------

local function serializeVal(v, buf)
    local t = type(v)
    if t == "nil" then
        buf[#buf + 1] = "nil"
    elseif t == "boolean" then
        buf[#buf + 1] = v and "true" or "false"
    elseif t == "number" then
        if v ~= v or v == math.huge or v == -math.huge then
            buf[#buf + 1] = "0"
        else
            buf[#buf + 1] = tostring(v)
        end
    elseif t == "string" then
        buf[#buf + 1] = string.format("%q", v)
    elseif t == "table" then
        buf[#buf + 1] = "{"
        local first = true
        for k, val in pairs(v) do
            if type(val) ~= "function" and type(val) ~= "userdata" and type(val) ~= "thread" then
                if not first then buf[#buf + 1] = "," end
                first = false
                if type(k) == "string" and k:match("^[%a_][%w_]*$") then
                    buf[#buf + 1] = k .. "="
                else
                    buf[#buf + 1] = "["
                    serializeVal(k, buf)
                    buf[#buf + 1] = "]="
                end
                serializeVal(val, buf)
            end
        end
        buf[#buf + 1] = "}"
    end
end

function Data.Serialize(val)
    local buf = {}
    serializeVal(val, buf)
    return table.concat(buf)
end

function Data.Deserialize(str)
    if type(str) ~= "string" then return false, "expected string" end
    local pos, len = 1, #str

    local function skipWS()
        while pos <= len and str:sub(pos, pos):match("%s") do pos = pos + 1 end
    end

    local parseVal

    local function parseString()
        local quote = str:sub(pos, pos)
        pos = pos + 1
        local out = {}
        while pos <= len do
            local c = str:sub(pos, pos)
            if c == quote then
                pos = pos + 1
                return true, table.concat(out)
            elseif c == "\\" then
                pos = pos + 1
                local esc = str:sub(pos, pos)
                pos = pos + 1
                if esc == "n" then out[#out + 1] = "\n"
                elseif esc == "r" then out[#out + 1] = "\r"
                elseif esc == "t" then out[#out + 1] = "\t"
                elseif esc == "\\" or esc == "\"" or esc == "'" then out[#out + 1] = esc
                elseif esc:match("%d") then
                    local digits = esc
                    for _ = 1, 2 do
                        local d = str:sub(pos, pos)
                        if d:match("%d") then digits = digits .. d; pos = pos + 1 else break end
                    end
                    out[#out + 1] = string.char(tonumber(digits) % 256)
                else
                    out[#out + 1] = esc
                end
            else
                out[#out + 1] = c
                pos = pos + 1
            end
        end
        return false, "unterminated string"
    end

    local function parseTable()
        pos = pos + 1 -- skip '{'
        local tbl = {}
        local idx = 1
        while pos <= len do
            skipWS()
            local c = str:sub(pos, pos)
            if c == "}" then
                pos = pos + 1
                return true, tbl
            end
            local key, ok, err
            if c == "[" then
                pos = pos + 1
                ok, key = parseVal()
                if not ok then return false, key end
                skipWS()
                if str:sub(pos, pos) ~= "]" then return false, "expected ']'" end
                pos = pos + 1
                skipWS()
                if str:sub(pos, pos) ~= "=" then return false, "expected '='" end
                pos = pos + 1
                ok, err = parseVal()
                if not ok then return false, err end
                tbl[key] = err
            elseif c:match("[%a_]") and str:sub(pos):match("^[%a_][%w_]*%s*=") then
                local ident = str:match("^([%a_][%w_]*)", pos)
                pos = pos + #ident
                skipWS()
                pos = pos + 1 -- skip '='
                ok, err = parseVal()
                if not ok then return false, err end
                tbl[ident] = err
            else
                ok, err = parseVal()
                if not ok then return false, err end
                tbl[idx] = err
                idx = idx + 1
            end
            skipWS()
            local sep = str:sub(pos, pos)
            if sep == "," then
                pos = pos + 1
            elseif sep ~= "}" then
                return false, "expected ',' or '}'"
            end
        end
        return false, "unterminated table"
    end

    parseVal = function()
        skipWS()
        if pos > len then return false, "unexpected end" end
        local c = str:sub(pos, pos)
        if c == "{" then
            return parseTable()
        elseif c == "\"" or c == "'" then
            return parseString()
        elseif str:sub(pos, pos + 3) == "true" and not str:sub(pos + 4, pos + 4):match("[%w_]") then
            pos = pos + 4; return true, true
        elseif str:sub(pos, pos + 4) == "false" and not str:sub(pos + 5, pos + 5):match("[%w_]") then
            pos = pos + 5; return true, false
        elseif str:sub(pos, pos + 2) == "nil" and not str:sub(pos + 3, pos + 3):match("[%w_]") then
            pos = pos + 3; return true, nil
        else
            local numStr = str:match("^%-?%d+%.?%d*[eE]?[%+%-]?%d*", pos)
            if numStr and #numStr > 0 then
                local n = tonumber(numStr)
                if n ~= nil then
                    pos = pos + #numStr
                    return true, n
                end
            end
        end
        return false, "invalid token at " .. pos
    end

    local ok, val = parseVal()
    if not ok then return false, val end
    skipWS()
    if pos <= len then return false, "trailing data" end
    return true, val
end

local EXPORT_PREFIX = "FUINP1:"

function Data.ExportProfile(db, name)
    local profile = (name and db and db.profiles and db.profiles[name]) or Data.GetProfile(db)
    return EXPORT_PREFIX .. Data.Serialize(profile)
end

function Data.ImportProfile(db, encoded, targetName)
    if type(db) ~= "table" or type(encoded) ~= "string" then
        return false, L("Неверный формат строки", "Invalid import string")
    end
    local trimmed = encoded:match("^%s*(.-)%s*$")
    if trimmed:sub(1, #EXPORT_PREFIX) ~= EXPORT_PREFIX then
        return false, L("Неверный префикс профиля", "Invalid profile prefix")
    end
    local ok, parsed = Data.Deserialize(trimmed:sub(#EXPORT_PREFIX + 1))
    if not ok or type(parsed) ~= "table" then
        return false, L("Ошибка разбора данных профиля", "Failed to parse profile data")
    end
    local name = (type(targetName) == "string" and targetName ~= "") and targetName or "Imported"
    Data.InitDB(db)
    db.profiles[name] = Data.MergeDefaults(parsed, Data.MakeDefaults())
    db.activeProfile = name
    Data.SyncLegacyConfig(db.profiles[name], db)
    return true, name
end
