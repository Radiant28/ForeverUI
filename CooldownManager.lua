-- ForeverUI Cooldown Manager: any number of tracker groups (icon grids or progress bars) in the
-- WoW Forever look. Tracks spell, item and trinket cooldowns (GCD filtered), present and missing
-- buffs, weapon enchants, food and flasks, own debuffs on target/focus, internal cooldowns,
-- totems and summons. Data lives in the active suite profile (Suite.Part("cdm")).
-- One event frame marks the state dirty; the display is rebuilt at most 20 times a second and the
-- timers tick at 10 Hz only while something is running. Bars move smoothly per frame only while
-- they are animated. WotLK 3.3.5a, Lua 5.1.
local _, ui = ...
local L, Suite = ui.L, ui.Suite
local floor, max, min, format = math.floor, math.max, math.min, string.format
local GetTime = GetTime

local CDM = {}
ui.CooldownManager = CDM

CDM.kinds = {
    { "cooldown", L("Перезарядка", "Cooldown") },
    { "buff", L("Активный бафф", "Active buff") },
    { "missing", L("Отсутствующий бафф", "Missing buff") },
    { "debuff", L("Дебафф / ДоТ", "Debuff / DoT") },
    { "icd", L("Внутренняя перезарядка (ICD)", "Internal cooldown (ICD)") },
    { "totem", L("Тотем", "Totem") },
    { "summon", L("Призванное существо", "Summon") },
}
CDM.kindNames = {}
for _, entry in ipairs(CDM.kinds) do CDM.kindNames[entry[1]] = entry[2] end

CDM.missingTypes = {
    { "aura", L("Бафф или аура", "Buff or aura") },
    { "form", L("Стойка, форма, аура паладина", "Stance, form, paladin aura") },
    { "weapon_mh", L("Чары правой руки", "Main hand enchant") },
    { "weapon_oh", L("Чары левой руки", "Off hand enchant") },
    { "food", L("Еда (сытость)", "Food (Well Fed)") },
    { "flask", L("Настой / эликсир", "Flask / elixir") },
}

local FLASKS = { 53755, 53758, 53760, 54212, 62380, 67016, 67017, 67018, 17628, 17627, 17626, 28518, 28519,
    28520, 28521, 28540, 33721, 53747, 53748, 53749, 53751, 53752, 53763, 53764, 60340, 60341, 60343,
    60344, 60345, 60346, 60347 }
local WELL_FED = { 57399, 57079, 57097, 57102, 57107, 57111, 57139, 57286, 57291, 57325, 57327, 57329,
    57332, 57334, 57356, 57358, 57360, 57363, 57365, 57367, 57371, 57373, 59230, 65247, 66623, 46899, 19705 }

---------------------------------------------------------------------------------------------------
-- Defaults and presets
---------------------------------------------------------------------------------------------------
local GROUP_DEFAULTS = {
    enabled = true, kind = "icons",
    size = 36, spacing = 4, perRow = 8, grow = "RIGHT", wrap = "DOWN", alpha = 1, inactiveAlpha = 0.45,
    layout = "dynamic", cdShow = "always", desaturate = true, showGCD = true, showSwipe = true,
    showTimer = true, showCount = true, fontSize = 12, timerSize = 13,
    borderColor = { 0.85, 0.72, 0.45, 1 },
    barWidth = 200, barHeight = 20, barFormat = "full", barTexture = "WoW Forever Raid",
    barColor = { 0.86, 0.62, 0.24, 1 }, barBackground = { 0, 0, 0, 0.55 },
    -- state clarity: buff of the spell itself on the icon, timer colours, range tint, look of the border
    showActive = true, activeColor = { 0.35, 1, 0.45, 1 }, timerColors = true, rangeTint = true,
    borderStyle = "forever", categoryBorder = false, oocAlpha = 1, sort = "manual",
    -- combat clarity: dimmed cooldowns waking up in the last 3 s, pop + flash on ready/proc/trigger,
    -- defensive low-HP, target-interrupt, lethal execute triggers, stack move, slide/press anims, keybinds
    cooldownDim = 0.55, popReady = true,
    defensiveAlert = true, defensiveHp = 40, interruptAlert = true, executeAlert = true,
    stackCooldowns = true, animateMove = true, pressAnim = true, showKeybind = true,
    -- sound when a cooldown of the group comes back (an entry's own sound wins; "none" on the entry mutes it)
    soundReady = "", soundCombatOnly = false,
    load = { when = "always", group = "any", talentGroup = 0, tree = 0, form = 0, class = "",
        zone = { none = true, party = true, raid = true, pvp = true, arena = true } },
}
CDM.groupDefaults = GROUP_DEFAULTS

local ITEM_DEFAULTS = {
    kind = "cooldown", spell = "", unit = "player", mine = true, missingType = "aura",
    duration = 45, warn = 3, procAura = "", glowUsable = false, hideUnknown = true,
    onlyCombat = false, onlyGroup = false, requires = "", class = "", spec = 0,
    glowReady = false, soundReady = "", stacks = 0, glowStacks = true, soundStacks = "",
    expire = 0, glowExpire = true, soundExpire = "", glowMissing = true,
    category = "", showActive = true, activeAura = "", showMissing = false, showSwipe = "", showTimer = "", glowWhen = "",
    condAura = "", condUnit = "player", condStacks = 0, condShowStacks = true, executeGlow = false,
}
CDM.itemDefaults = ITEM_DEFAULTS

local function item(kind, spell, extra)
    local entry = { kind = kind, spell = spell }
    for k, v in pairs(extra or {}) do entry[k] = v end
    return entry
end
local function cds(list)
    local t = {}
    for i, id in ipairs(list) do t[i] = type(id) == "table" and id or item("cooldown", id) end
    return t
end
local function buffs(list)
    local t = {}
    for i, id in ipairs(list) do t[i] = type(id) == "table" and id or item("buff", id) end
    return t
end
local function dots(list, unit)
    local t = {}
    for i, id in ipairs(list) do
        t[i] = type(id) == "table" and id or item("debuff", id, { unit = unit or "target", warn = 3, showMissing = true })
    end
    return t
end
local function procCd(spell, aura, stacks, unit, extra)
    local opts = {
        condAura = tostring(aura), condUnit = unit or "player",
        condStacks = stacks or 0, condShowStacks = true, glowWhen = (stacks and stacks > 0) and "stacks" or "aura",
    }
    for k, v in pairs(extra or {}) do opts[k] = v end
    return item("cooldown", spell, opts)
end
local function stackBuff(spell, stacks, extra)
    local opts = { stacks = stacks or 0, glowStacks = true }
    for k, v in pairs(extra or {}) do opts[k] = v end
    return item("buff", spell, opts)
end
local function debuff(spell, unit, extra)
    local opts = { unit = unit or "target", warn = 3 }
    for k, v in pairs(extra or {}) do opts[k] = v end
    return item("debuff", spell, opts)
end

local PASSIVE_DEBUFF_DOTS = { [55078] = true, [55095] = true }
local DOT_SPELLS = {
    [589] = true, [2944] = true, [34914] = true,
    [172] = true, [980] = true, [30108] = true, [348] = true, [603] = true,
    [8921] = true, [5570] = true, [1079] = true, [1822] = true, [33745] = true,
    [772] = true,
    [1943] = true, [703] = true,
    [1978] = true,
    [8050] = true,
    [44457] = true,
    [55078] = true, [55095] = true,
}
local dotNames
function CDM.IsDotSpell(spell)
    if not spell then return false end
    local id = tonumber(spell)
    if id and DOT_SPELLS[id] then return true end
    if not dotNames and GetSpellInfo then
        dotNames = {}
        for sid in pairs(DOT_SPELLS) do
            local n = GetSpellInfo(sid)
            if n then dotNames[n] = true end
        end
    end
    return dotNames and dotNames[tostring(spell)] or false
end

local function dot(id)
    return item("debuff", id, {
        unit = "target", warn = 3, showMissing = true,
        glowMissing = true, glowExpire = true,
        hideUnknown = not PASSIVE_DEBUFF_DOTS[id],
    })
end

-- Class presets (WotLK spell ids; unknown spells hide themselves). For each class: `all` holds what every
-- spec tracks, [1]..[3] what only that talent tree (in the order of the talent tabs) tracks. Starting
-- groups put the spec entries first, then the common ones; every entry is tagged with its class and
-- tree, so the groups change with the primary talent tree. A spell may repeat in several trees.
local presets = {
    WARRIOR = {
        trees = { L("Оружие", "Arms"), L("Неистовство", "Fury"), L("Защита", "Protection") },
        all = { essential = cds({ 1719, 871 }),
            utility = cds({ 6552, 100, 20252, 5246, 23920, 3411, 18499, 57755, 55694, 64382, 20230, 676, 2687 }),
            buffs = buffs({ 18499, 23920, 1719 }),
            bars = { item("buff", 6673, { warn = 10 }), item("buff", 469, { warn = 10 }) },
            missing = { item("missing", "6673, 469", { onlyCombat = true }), item("missing", "", { missingType = "form" }) } },
        { essential = cds({ 12294, procCd(7384, 60503), procCd(5308, 52437), 46924, 12328, dot(772) }),
            buffs = buffs({ 52437, 60503, 46924, 12328, 57519 }),
            bars = dots({ 772, 12294 }) },
        { essential = cds({ 23881, 1680, procCd(1464, 46916), 5308, 12292, 60970 }),
            utility = cds({ 12323 }),
            buffs = buffs({ 46916, 12292, 29801, 12966, 12880 }),
            bars = { item("buff", 12292), item("debuff", 7386, { unit = "target", warn = 3, showMissing = true }) } },
        { essential = cds({ procCd(23922, 50227), 6572, 46968, 12809, 12975, 2565 }),
            utility = cds({ 355, 694, 1161, 72, 50720 }),
            buffs = buffs({ 50227, 2565, 871, 12975, 58374 }),
            bars = dots({ 7386, 6343, 1160 }) },
    },
    PALADIN = {
        trees = { L("Свет", "Holy"), L("Защита", "Protection"), L("Воздаяние", "Retribution") },
        all = { essential = cds({ 31884, 642, 498 }),
            utility = cds({ 853, 1022, 633, 1044, 6940, 1038, 4987, 10326, 54428, 53601 }),
            buffs = buffs({ 31884, 54428, debuff(25771, "player") }),
            missing = { item("missing", "20166, 20165, 21084, 20375, 31801, 53736"),
                item("missing", "20217, 25898, 19740, 25782, 19742, 25894, 20911, 25899", { onlyGroup = true }),
                item("missing", "", { missingType = "form" }) } },
        { essential = cds({ 20473, procCd(19750, 54149), 31842, 54428, 31821, 20216, 53563 }),
            buffs = buffs({ 54149, 31842, 53601, 53655, 31821 }),
            bars = { item("buff", 53601), item("buff", 54428), item("buff", 53655, { warn = 5 }) } },
        { essential = cds({ 31935, 53595, 20925, 26573, 53600, 20271 }),
            utility = cds({ 62124, 31789, 64205 }),
            buffs = buffs({ 20925, 53601, 64205 }),
            bars = { item("buff", 20925), item("buff", 53601), item("debuff", 20185, { unit = "target", warn = 3, showMissing = true }) },
            missing = { item("missing", 25780, { onlyCombat = true }) } },
        { essential = cds({ 35395, 53385, 20271, procCd(879, 59578), 26573, 24275 }),
            utility = cds({ 20066 }),
            buffs = buffs({ 59578, stackBuff(20050, 3) }),
            bars = dots({ 31803, 53742 }) },
    },
    PRIEST = {
        trees = { L("Послушание", "Discipline"), L("Свет", "Holy"), L("Тьма", "Shadow") },
        all = { essential = { dot(589), dot(2944) },
            utility = cds({ 6346, 8122, 586, 34433, 64843, 64901, 32375, 988 }),
            buffs = buffs({ debuff(6788, "player") }),
            missing = { item("missing", 588), item("missing", "1243, 21562", { onlyGroup = true }),
                item("missing", "14752, 27681", { onlyGroup = true }) } },
        { essential = cds({ 47540, 17, 33206, 10060, 14751 }),
            utility = cds({ 19236 }),
            buffs = buffs({ 59889, 14751, 10060, 47753, 45241 }),
            bars = { item("buff", 10060), item("buff", 59889) } },
        { essential = cds({ 34861, 33076, 47788, procCd(2061, 33151), procCd(596, 63735, 3), 724, 14751 }),
            utility = cds({ 19236 }),
            buffs = buffs({ 33151, stackBuff(63735, 3), 47788 }),
            bars = { item("buff", 63735) } },
        { essential = cds({ 8092, 32379, 47585, 64044, 14751, dot(34914) }),
            utility = cds({ 15487 }),
            buffs = buffs({ stackBuff(15258, 5), 47585 }),
            bars = dots({ 589, 34914, 2944 }),
            missing = { item("missing", 15473), item("missing", 15286) } },
    },
    DRUID = {
        trees = { L("Баланс", "Balance"), L("Сила зверя", "Feral Combat"), L("Исцеление", "Restoration") },
        all = { essential = cds({ 22812, 29166 }),
            utility = cds({ 1850, 20484, 33786, 2782, 2893, 16689 }),
            buffs = buffs({ 16870, 22812, 29166 }),
            missing = { item("missing", "1126, 21849", { onlyGroup = true }), item("missing", "", { missingType = "form" }) } },
        { essential = cds({ 48505, 33831, 50516, procCd(5176, 48517), procCd(2912, 48518), dot(8921), dot(5570) }),
            buffs = buffs({ 48517, 48518, 48505, 48391 }),
            bars = dots({ 8921, 5570, 770 }) },
        { essential = cds({ 5217, 50334, 33878, 33876, 61336, 5229, procCd(5185, 69369), dot(1079), dot(1822), dot(33745) }),
            utility = cds({ 5211, 22842, 16979, 49376, 6795, 5209, 16857, 22570 }),
            buffs = buffs({ 52610, 50334, 69369, 5217, 61336 }),
            bars = { item("buff", 52610, { warn = 3 }),
                item("debuff", 1079, { unit = "target", warn = 3, showMissing = true }),
                item("debuff", 1822, { unit = "target", warn = 3, showMissing = true }),
                item("debuff", 33745, { unit = "target", warn = 3, showMissing = true }),
                item("debuff", 16857, { unit = "target", warn = 3, showMissing = true }) } },
        { essential = cds({ 18562, 17116, 48438, 740 }),
            buffs = buffs({ 17116, 48438 }),
            bars = { item("buff", 29166) } },
    },
    SHAMAN = {
        trees = { L("Стихии", "Elemental"), L("Совершенствование", "Enhancement"), L("Исцеление", "Restoration") },
        all = { utility = cds({ 57994, 51514, 8177, 32182, 2825, 2484, 2894, 2062, 8143, 370, 526, 51886 }),
            bars = { item("totem", 1), item("totem", 2), item("totem", 3), item("totem", 4) },
            missing = { item("missing", "", { missingType = "weapon_mh" }) } },
        { essential = cds({ procCd(51505, 8050, 0, "target"), dot(8050), 16166, 51490 }),
            buffs = buffs({ 16246, 16166, 324 }),
            bars = dots({ 8050 }),
            missing = { item("missing", "324, 52127") } },
        { essential = cds({ 17364, 60103, procCd(403, 53817, 5), 51533, 30823, 8042, 1535, dot(8050) }),
            buffs = buffs({ stackBuff(53817, 5), 30823, 16280 }),
            bars = dots({ 8050, 17364 }),
            missing = { item("missing", 324), item("missing", "", { missingType = "weapon_oh" }) } },
        { essential = cds({ 61295, procCd(8004, 53390), 16188, 16190, 55198 }),
            buffs = buffs({ 53390, 55198, 16188, 52127, 974 }),
            bars = { item("buff", 53390) },
            missing = { item("missing", 52127) } },
    },
    MAGE = {
        trees = { L("Тайная магия", "Arcane"), L("Огонь", "Fire"), L("Лёд", "Frost") },
        all = { essential = cds({ 12051, 55342, 45438 }),
            utility = cds({ 1953, 2139, 122, 66, 30449, 475, 118 }),
            buffs = buffs({ 45438, 12536, debuff(41425, "player") }),
            missing = { item("missing", "1459, 23028, 61316", { onlyGroup = true }),
                item("missing", "30482, 6117, 7302, 168") } },
        { essential = cds({ 12042, 12043, procCd(44425, 36032, 4), procCd(5143, 44401) }),
            utility = cds({ 31589 }),
            buffs = buffs({ 44401, 12042, 12043, debuff(36032, "player", { stacks = 4, glowStacks = true }) }),
            bars = { item("buff", 12042), item("buff", 44401) } },
        { essential = cds({ 11129, procCd(11366, 48108), dot(44457), 31661, 11113, 2136 }),
            buffs = buffs({ 48108, 11129, 64343, 54741 }),
            bars = dots({ 44457, 12654, 22959 }) },
        { essential = cds({ 12472, 11958, 31687, procCd(44572, 44544), procCd(44614, 57761), 120, 11426 }),
            buffs = buffs({ 44544, 57761, 12472, 11426 }),
            bars = { item("buff", 11426), item("buff", 12472), item("debuff", 12579, { unit = "target", warn = 3, showMissing = true }) } },
    },
    WARLOCK = {
        trees = { L("Колдовство", "Affliction"), L("Демонология", "Demonology"), L("Разрушение", "Destruction") },
        all = { utility = cds({ 29858, 18708, 698, 29893, 6789, 5484, 48020, 19647, 6229 }),
            buffs = buffs({ 6229, 63321 }),
            bars = { item("buff", 63321, { warn = 5 }) },
            missing = { item("missing", "28176, 706, 687") } },
        { essential = cds({ 48181, procCd(686, 17941), 18220, dot(172), dot(980), dot(30108) }),
            buffs = buffs({ 17941, 64371 }),
            bars = dots({ 172, 980, 30108, 48181 }) },
        { essential = cds({ 47193, 47241, 50589, 54785, procCd(6353, 63167), procCd(29722, 71165), dot(172), dot(348), dot(603) }),
            buffs = buffs({ 63167, 71165, 47241, 47193 }),
            bars = dots({ 172, 348, 603 }) },
        { essential = cds({ 17962, 50796, procCd(29722, "34936, 54277"), 17877, 30283, dot(348), dot(980) }),
            buffs = buffs({ 54277, 34936, 47283 }),
            bars = dots({ 348, 1490, 980 }) },
    },
    HUNTER = {
        trees = { L("Чувство зверя", "Beast Mastery"), L("Стрельба", "Marksmanship"), L("Выживание", "Survival") },
        all = { essential = cds({ 3045, 53351, 2643, dot(1978) }),
            utility = cds({ 34477, 5384, 781, 19263, 1499, 13813, 60192, 19503, 53271, 19801, 5116, 1543 }),
            buffs = buffs({ 3045, 19263, 34477 }),
            bars = dots({ 1978, 1130 }),
            missing = { item("missing", "61846, 13165, 34074, 13163, 13161") } },
        { essential = cds({ 19574, 34026, 19577, 3044 }),
            buffs = buffs({ 19574, 34471, 53257 }),
            bars = { item("buff", 136, { unit = "pet" }), item("buff", 19574) } },
        { essential = cds({ 53209, 19434, 3044, 23989, 34490 }),
            buffs = buffs({ 53220, 6150, 35098 }) },
        { essential = cds({ procCd(53301, 56453), 3674, 19306 }),
            utility = cds({ 19386 }),
            buffs = buffs({ 56453, 34837, 64420 }),
            bars = { item("debuff", 3674, { unit = "target", warn = 3, showMissing = true }), item("buff", 64420, { warn = 2 }) } },
    },
    ROGUE = {
        trees = { L("Ликвидация", "Assassination"), L("Бой", "Combat"), L("Скрытность", "Subtlety") },
        all = { essential = { dot(1943) },
            utility = cds({ 1766, 5277, 31224, 1856, 2094, 408, 57934, 2983, 1776, 1966, 51722, 5938 }),
            buffs = buffs({ 5171, 5277, 31224, 57934 }),
            bars = { item("buff", 5171, { warn = 3 }), item("debuff", 1943, { unit = "target", warn = 3, showMissing = true }) },
            missing = { item("missing", "", { missingType = "weapon_mh" }), item("missing", "", { missingType = "weapon_oh" }) } },
        { essential = cds({ 14177, 51662, procCd(32645, 2818, 5, "target") }),
            buffs = buffs({ 51662, 32645, 14177, 58427 }),
            bars = { item("buff", 51662, { warn = 5 }), item("debuff", 2818, { unit = "target", warn = 3, showMissing = true }) } },
        { essential = cds({ 13750, 13877, 51690 }),
            buffs = buffs({ 13750, 13877, 51690 }),
            bars = { item("debuff", 8647, { unit = "target", warn = 3, showMissing = true }), item("buff", 13750) } },
        { essential = cds({ 14185, 51713, 36554, 14183, dot(703) }),
            buffs = buffs({ 51713, 36554, 31665 }),
            bars = { item("debuff", 703, { unit = "target", warn = 3, showMissing = true }),
                item("debuff", 16511, { unit = "target", warn = 3, showMissing = true }), item("buff", 51713) } },
    },
    DEATHKNIGHT = {
        trees = { L("Кровь", "Blood"), L("Лёд", "Frost"), L("Нечестивость", "Unholy") },
        all = { essential = cds({ 48792, 48707, 47568, 42650, dot(55078), dot(55095) }),
            utility = cds({ 47528, 47476, 49576, 56222, 48743, 46584, 49039, 43265, 57330, 45529 }),
            buffs = buffs({ 53365, 48792, 48707, 49039 }),
            bars = dots({ 55078, 55095 }),
            missing = { item("missing", 57330, { onlyCombat = true }), item("missing", "", { missingType = "form" }) } },
        { essential = cds({ 55233, 49028, 48982, 49005, 49016 }),
            buffs = buffs({ 55233, 49016, stackBuff(50449, 3) }),
            bars = { item("buff", 55233), item("buff", 49016) } },
        { essential = cds({ procCd(49184, "59052, 51124"), procCd(49143, 51124), 51271, 49203, 49796 }),
            buffs = buffs({ 51124, 59052, 51271, 55610 }),
            bars = { item("buff", 51271) } },
        { essential = cds({ 49206, 43265, 49222, 51052 }),
            buffs = buffs({ 49222, 66803 }),
            bars = { item("buff", 49222), item("buff", 66803, { warn = 3 }) } },
    },
}
CDM.presets = presets

---------------------------------------------------------------------------------------------------
-- Categories, roles and display modes
---------------------------------------------------------------------------------------------------
-- What a cooldown is for. Drives the order inside a group (by role), the optional border colour and
-- what a display mode hides. An entry may override it (entry.category); "" = from this table.
CDM.categories = {
    { "offensive", L("Бурст", "Offensive"), { 1.00, 0.55, 0.15 } },
    { "defensive", L("Защита / иммунитет", "Defensive / immunity"), { 0.35, 0.75, 1.00 } },
    { "control", L("Прерывание и контроль", "Interrupt and control"), { 0.80, 0.50, 1.00 } },
    { "utility", L("Мобильность и утилити", "Mobility and utility"), { 0.60, 0.85, 0.50 } },
    { "raid", L("На группу / рейд", "Externals / raid"), { 1.00, 0.85, 0.30 } },
}
CDM.categoryColors, CDM.categoryNames = {}, {}
for _, entry in ipairs(CDM.categories) do
    CDM.categoryNames[entry[1]], CDM.categoryColors[entry[1]] = entry[2], entry[3]
end

local CATEGORY_SPELLS = {
    offensive = { 1719, 12292, 46924, 12328, 31884, 20216, 31842, 10060, 14751, 34433, 48505, 33831, 50334, 5217,
        17116, 16166, 51533, 16188, 2894, 12042, 12043, 11129, 12472, 55342, 31687, 47241, 3045, 19574, 23989,
        34026, 14177, 13750, 13877, 51690, 51713, 14185, 49016, 49028, 49206, 47568, 42650 },
    defensive = { 871, 12975, 2565, 23920, 55694, 20230, 642, 498, 633, 47585, 586, 19236, 22812, 61336, 22842,
        30823, 45438, 11426, 6229, 19263, 5384, 5277, 31224, 1856, 1966, 48792, 48707, 55233, 48982, 49222,
        51271, 49039, 48743 },
    control = { 6552, 72, 5246, 676, 12323, 46968, 12809, 853, 20066, 10326, 8122, 15487, 64044, 33786, 5211, 16979,
        50516, 57994, 51514, 8177, 2139, 122, 118, 31589, 44572, 31661, 19647, 6789, 5484, 30283, 34490, 19577,
        1499, 19503, 19386, 19801, 5116, 1766, 2094, 408, 1776, 51722, 47528, 47476, 49203, 49576 },
    utility = { 100, 20252, 3411, 18499, 57755, 2687, 355, 694, 1161, 1044, 62124, 31789, 4987, 1038, 6346, 32375,
        988, 1850, 2782, 2893, 16689, 49376, 6795, 5209, 2484, 2062, 8143, 370, 526, 51886, 1953, 66, 30449, 475,
        12051, 11958, 18708, 698, 29893, 48020, 34477, 781, 13813, 60192, 1543, 57934, 2983, 36554, 5938, 56222,
        46584, 29858, 53271, 45529, 57330 },
    raid = { 6940, 1022, 31821, 64205, 33206, 47788, 64843, 64901, 724, 29166, 20484, 740, 2825, 32182, 16190,
        51052, 20707, 50720 },
}
local categoryById, categoryByName = {}, nil
for category, ids in pairs(CATEGORY_SPELLS) do
    for _, id in ipairs(ids) do categoryById[id] = category end
end
CDM.categoryById = categoryById

local INTERRUPT_SPELLS = { 6552, 72, 57994, 2139, 19647, 1766, 47528, 47476, 16979, 15487, 34490 }
local interruptById, interruptByName = {}, nil
for _, id in ipairs(INTERRUPT_SPELLS) do interruptById[id] = true end

local EXECUTE_SPELLS = { 32379, 5308, 24275, 53351, 17877, 6353 }
local executeById, executeByName = {}, nil
for _, id in ipairs(EXECUTE_SPELLS) do executeById[id] = true end

local GLOW_COLORS = {
    proc      = { 1.00, 0.85, 0.25, 1 },
    defensive = { 0.30, 0.82, 1.00, 1 },
    interrupt = { 0.90, 0.45, 1.00, 1 },
    execute   = { 1.00, 0.12, 0.28, 1 },
    warn      = { 1.00, 0.25, 0.20, 1 },
    stacks    = { 0.55, 0.78, 1.00, 1 },
    active    = { 0.35, 1.00, 0.45, 1 },
}
CDM.glowColors = GLOW_COLORS

-- Role of each talent tree (order of the talent tabs). Feral druids and death knights are resolved at
-- run time: see resolveRole().
local ROLES = {
    WARRIOR = { "MELEE", "MELEE", "TANK" }, PALADIN = { "HEALER", "TANK", "MELEE" },
    PRIEST = { "HEALER", "HEALER", "RANGED" }, DRUID = { "RANGED", "MELEE", "HEALER" },
    SHAMAN = { "RANGED", "MELEE", "HEALER" }, MAGE = { "RANGED", "RANGED", "RANGED" },
    WARLOCK = { "RANGED", "RANGED", "RANGED" }, HUNTER = { "RANGED", "RANGED", "RANGED" },
    ROGUE = { "MELEE", "MELEE", "MELEE" }, DEATHKNIGHT = { "MELEE", "MELEE", "MELEE" },
}
CDM.treeRoles = ROLES
CDM.roles = {
    { "auto", L("Авто (по талантам)", "Auto (from talents)") },
    { "TANK", L("Танк", "Tank") }, { "HEALER", L("Лекарь", "Healer") },
    { "MELEE", L("Ближний бой", "Melee DPS") }, { "RANGED", L("Дальний бой", "Ranged DPS") },
}
CDM.roleNames = {}
for _, entry in ipairs(CDM.roles) do CDM.roleNames[entry[1]] = entry[2] end

-- Order of the categories inside a group sorted by role (lower first); entries without a category
-- (rotation spells) sit after the two leading categories.
local ROLE_ORDER = {
    TANK = { defensive = 1, control = 2, offensive = 3, raid = 4, utility = 5 },
    HEALER = { raid = 1, defensive = 2, offensive = 3, control = 4, utility = 5 },
    MELEE = { offensive = 1, control = 2, defensive = 3, utility = 4, raid = 5 },
}
ROLE_ORDER.RANGED = ROLE_ORDER.MELEE
local UNCATEGORISED_RANK = 2.5

-- Display modes: which starting groups a mode shows ("custom" = the user's own groups) and which
-- cooldown categories it hides. A group may override its own visibility per mode (group.modes).
local ALL_GROUPS = { essential = true, utility = true, buffs = true, bars = true, missing = true, custom = true }
CDM.modes = {
    { "full", L("Полный", "Full") }, { "combat", L("Только бой", "Combat") }, { "raid", L("Рейд", "Raid") },
    { "dungeon", L("Подземелье", "Dungeon") }, { "pvp", "PvP" }, { "minimal", L("Минимум", "Minimal") },
}
CDM.modeNames = { auto = L("Авто", "Auto") }
for _, entry in ipairs(CDM.modes) do CDM.modeNames[entry[1]] = entry[2] end
local MODE_RULES = {
    full = { groups = ALL_GROUPS },
    combat = { groups = { essential = true, utility = true, buffs = true, bars = true, custom = true }, combatOnly = true },
    raid = { groups = ALL_GROUPS, hide = { utility = true } },
    dungeon = { groups = ALL_GROUPS },
    pvp = { groups = { essential = true, utility = true, buffs = true, custom = true }, hide = { raid = true } },
    minimal = { groups = { essential = true }, hide = { utility = true, raid = true, control = true } },
}
CDM.modeRules = MODE_RULES
local AUTO_MODES = { none = "full", party = "dungeon", raid = "raid", pvp = "pvp", arena = "pvp" }
CDM.autoModeDefaults = AUTO_MODES

-- The five starting groups; `preset` marks a group as one of them, so a deleted group can be restored.
local PRESET_GROUPS = {
    { key = "essential", name = "Essential Cooldowns", kind = "icons",
        extra = { size = 42, perRow = 8, sort = "manual", grow = "CENTER" } },
    { key = "utility", name = "Utility Cooldowns", kind = "icons",
        extra = { size = 30, perRow = 10, sort = "role", grow = "CENTER" } },
    { key = "buffs", name = "Tracked Buffs", kind = "icons", extra = { size = 32, perRow = 8, cdShow = "always", grow = "CENTER" } },
    { key = "bars", name = "Tracked Bars", kind = "bars", extra = { perRow = 1, grow = "DOWN" } },
    { key = "missing", name = L("Напоминания", "Reminders"), names = { "Напоминания", "Reminders" }, kind = "icons",
        extra = { size = 34, perRow = 6, grow = "CENTER" }, zone = { none = true, party = true, raid = true, pvp = false, arena = false },
        -- class-free entries every character gets
        tail = { item("missing", "", { missingType = "flask", onlyGroup = true }),
            item("missing", "", { missingType = "food", onlyGroup = true }) } },
}
CDM.presetGroups = PRESET_GROUPS

local function playerClass()
    local _, class = UnitClass("player")
    return class
end

-- Talent tree names of a class: the client's own names for the player's class, the preset names otherwise.
function CDM.TreeNames(class)
    class = class and class ~= "" and class or playerClass()
    if class == playerClass() and Suite.TreeNames then
        local names = Suite.TreeNames()
        if #names > 0 then return names end
    end
    return presets[class] and presets[class].trees or {}
end

-- Default entries of one preset group for a class, tagged with class and tree: spec entries first
-- (tree 1, 2, 3; only one of them is ever shown), then the common ones, then the class-free tail.
local function presetItems(key, class)
    local preset, list = presets[class or ""], {}
    local function add(source, spec, tagClass)
        for _, entry in ipairs(source or {}) do
            local copy = Suite.Copy(entry)
            copy.class, copy.spec = tagClass or "", spec
            list[#list + 1] = copy
        end
    end
    if preset then
        for tree = 1, 3 do add(preset[tree] and preset[tree][key], tree, class) end
        add(preset.all and preset.all[key], 0, class)
    end
    for _, def in ipairs(PRESET_GROUPS) do
        if def.key == key then add(def.tail, 0, nil) end
    end
    return list
end
CDM.PresetItems = presetItems

local function newGroup(name, kind, extra)
    local group = Suite.Copy(GROUP_DEFAULTS)
    group.name, group.kind, group.items = name, kind or "icons", {}
    for k, v in pairs(extra or {}) do group[k] = v end
    return group
end

local function presetGroup(def, class)
    local extra = Suite.Copy(def.extra or {})
    extra.items, extra.preset = presetItems(def.key, class), def.key
    local group = newGroup(def.name, def.kind, extra)
    if def.zone then group.load.zone = Suite.Copy(def.zone) end
    return group
end

local function starterGroups(class)
    local list = {}
    for _, def in ipairs(PRESET_GROUPS) do list[#list + 1] = presetGroup(def, class or playerClass()) end
    return list
end

-- Identity of an entry for restoring defaults: what is tracked, not how it looks.
local function entryKey(entry)
    return (entry.kind or "") .. "|" .. tostring(entry.spell or "") .. "|"
        .. (entry.kind == "missing" and (entry.missingType or "aura") or "")
end
CDM.EntryKey = entryKey

local function insertGroup(db, group, position)
    local id = db.nextId
    db.nextId = id + 1
    group.id = id
    db.groups[id] = group
    table.insert(db.order, min(position or #db.order + 1, #db.order + 1), id)
    return id
end

local function presetGroupOf(db, key)
    for _, id in ipairs(db.order) do
        local group = db.groups[id]
        if group and group.preset == key then return group end
    end
end

-- Profiles from before the spec split: the starting groups are found by name and their default
-- entries get the class and tree tags of the matching preset entries; the user's own entries stay
-- for every spec. Runs once per class and profile.
local function tagLegacy(db, class)
    for _, def in ipairs(PRESET_GROUPS) do
        if not presetGroupOf(db, def.key) then
            for _, id in ipairs(db.order) do
                local group = db.groups[id]
                local names = def.names or { def.name }
                local matches = false
                for _, name in ipairs(names) do if group and group.name == name then matches = true end end
                if matches and not group.preset then group.preset = def.key break end
            end
        end
        local group = presetGroupOf(db, def.key)
        if group then
            local byKey = {}
            for _, entry in ipairs(presetItems(def.key, class)) do
                byKey[entryKey(entry)] = byKey[entryKey(entry)] or entry
            end
            for _, entry in ipairs(group.items or {}) do
                local default = byKey[entryKey(entry)]
                if default and (entry.class or "") == "" and (entry.spec or 0) == 0 then
                    entry.class, entry.spec = default.class, default.spec
                    byKey[entryKey(entry)] = nil
                end
            end
        end
    end
end

Suite.RegisterProfilePart("cdm", function(db)
    if type(db.specTagged) ~= "table" then db.specTagged = {} end
    if type(db.groups) ~= "table" then
        db.groups, db.order, db.nextId = {}, {}, 1
        local class = playerClass()
        for _, group in ipairs(starterGroups(class)) do insertGroup(db, group) end
        if class then db.specTagged[class] = true end
    end
    if type(db.order) ~= "table" then db.order = {} end
    db.nextId = tonumber(db.nextId) or 1
    for id, group in pairs(db.groups) do
        if type(group) == "table" then
            group.id = id
            Suite.Merge(group, GROUP_DEFAULTS)
            if type(group.items) ~= "table" then group.items = {} end
            for _, entry in ipairs(group.items) do Suite.Merge(entry, ITEM_DEFAULTS) end
            if id >= db.nextId then db.nextId = id + 1 end
        else
            db.groups[id] = nil
        end
    end
    -- Order holds every group once.
    local seen, order = {}, {}
    for _, id in ipairs(db.order) do
        if db.groups[id] and not seen[id] then seen[id] = true order[#order + 1] = id end
    end
    for id in pairs(db.groups) do if not seen[id] then order[#order + 1] = id end end
    db.order = order
    local class = playerClass()
    if class and not db.specTagged[class] then
        tagLegacy(db, class)
        db.specTagged[class] = true
    end
    -- Auto-adaptation, role, display mode and per-spec positions.
    if db.autoAdapt == nil then db.autoAdapt = true end
    if db.modeButton == nil then db.modeButton = true end
    if type(db.soundReady) ~= "string" then db.soundReady = "" end
    if db.soundCombatOnly == nil then db.soundCombatOnly = false end
    if not CDM.roleNames[db.role or ""] then db.role = "auto" end
    if not CDM.modeNames[db.mode or ""] then db.mode = "auto" end
    if type(db.autoModes) ~= "table" then db.autoModes = {} end
    for zone, mode in pairs(AUTO_MODES) do
        if not MODE_RULES[db.autoModes[zone] or ""] then db.autoModes[zone] = mode end
    end
    if type(db.specSpots) ~= "table" then db.specSpots = {} end
    -- Profiles from before the role sort: the two cooldown groups get it once.
    if (tonumber(db.version) or 0) < 2 then
        for _, group in pairs(db.groups) do
            if group.preset == "essential" or group.preset == "utility" then group.sort = "role" end
        end
        db.version = 2
    end
    -- Starting icon groups still growing to the right are centred: the visible icons then sit in the
    -- middle of the box placed in Edit Mode, however many of them are hidden.
    if db.version < 3 then
        for _, group in pairs(db.groups) do
            if group.preset and group.kind == "icons" and group.grow == "RIGHT" then group.grow = "CENTER" end
        end
        db.version = 3
    end
    -- Debuffs in Tracked Bars default to showing a missing reminder on a live hostile target.
    if db.version < 4 then
        for _, group in pairs(db.groups) do
            if group.preset == "bars" or group.kind == "bars" then
                for _, entry in ipairs(group.items or {}) do
                    if entry.kind == "debuff" and (entry.unit or "target") ~= "player" then
                        entry.showMissing = true
                    end
                end
            end
        end
        db.version = 4
    end
    -- Existing preset items get proc/stack glow metadata unless the user already configured custom rules.
    if db.version < 5 then
        if class then
            for _, group in pairs(db.groups) do
                if group.preset then
                    local defaults = presetItems(group.preset, class)
                    local byKey = {}
                    for _, def in ipairs(defaults) do
                        local k = entryKey(def) .. "|" .. tostring(def.spec or 0)
                        byKey[k] = def
                    end
                    for _, entry in ipairs(group.items or {}) do
                        local def = byKey[entryKey(entry) .. "|" .. tostring(entry.spec or 0)]
                        if def and (entry.condAura or "") == "" and (entry.glowWhen or "") == ""
                            and (entry.stacks or 0) == 0 then
                            for _, field in ipairs({ "condAura", "condUnit", "condStacks", "condShowStacks",
                                "glowWhen", "stacks", "glowStacks" }) do
                                if def[field] ~= nil then entry[field] = def[field] end
                            end
                        end
                    end
                end
            end
        end
        db.version = 5
    end
    -- Translucent GCD spiral and cooldown tail-stacking are enabled by default.
    if db.version < 6 then
        for _, group in pairs(db.groups) do
            if group.kind == "icons" then
                group.showGCD = true
                group.stackCooldowns = true
            end
        end
        db.version = 6
    end
    -- Essential Cooldowns keeps exact manual order and tracks class DoTs as target debuffs.
    if db.version < 7 then
        for _, group in pairs(db.groups) do
            if group.preset == "essential" then
                group.sort = "manual"
                local seen = {}
                for _, entry in ipairs(group.items or {}) do
                    local spId = tonumber(entry.spell)
                    if entry.kind == "cooldown" and CDM.IsDotSpell(entry.spell) then
                        entry.kind = "debuff"
                        entry.unit = "target"
                        entry.warn = 3
                        entry.showMissing = true
                        entry.glowMissing = true
                        entry.glowExpire = true
                        entry.hideUnknown = not PASSIVE_DEBUFF_DOTS[spId or 0]
                    end
                    if spId then seen[spId] = true end
                    local sname = Suite.SpellInfo(entry.spell)
                    if sname then seen[sname] = true end
                end
                if class then
                    for _, def in ipairs(presetItems("essential", class)) do
                        if def.kind == "debuff" then
                            local defId = tonumber(def.spell)
                            local defName = Suite.SpellInfo(def.spell)
                            if not (defId and seen[defId]) and not (defName and seen[defName]) then
                                local copy = Suite.Copy(def)
                                Suite.Merge(copy, ITEM_DEFAULTS)
                                group.items[#group.items + 1] = copy
                                if defId then seen[defId] = true end
                                if defName then seen[defName] = true end
                            end
                        end
                    end
                end
            end
        end
        db.version = 7
    end
end)

-- Two ways to read the cdm part. Suite.Part runs the builders of every profile part (this one merges each
-- group and item with the defaults and rebuilds the order; clicks normalises keys) on each call: about
-- 0.23 ms in a raid. data() is that full read: edits, the options page and other rare paths keep it, so the
-- builder still repairs whatever they changed. live() is for the hot paths (redraw up to 20 times a second,
-- every combat log event, ready sounds, form changes): it returns the same table without the builders while
-- that table is still the cdm part of the active profile. A profile switch, import or new SavedVariables
-- gives another table (full read again); CDM.Refresh and CDM.Rebuild, which every edit calls, forget it,
-- so the next redraw after an edit runs the builder like before. Every full read refreshes the cache.
local data, live
do
    local cached
    data = function()
        cached = Suite.Part("cdm")
        return cached
    end
    live = function()
        if cached then
            local suite = ui.Settings().suite
            local chars, profiles = type(suite) == "table" and suite.chars, type(suite) == "table" and suite.profiles
            local char = type(chars) == "table" and chars[Suite.CharKey()]
            local profile = type(char) == "table" and type(profiles) == "table" and profiles[char.profile]
            if type(profile) == "table" and profile.cdm == cached
                and type(cached.groups) == "table" and type(cached.order) == "table" then
                return cached
            end
        end
        return data()
    end
    function CDM.ForgetSettings() cached = nil end
end
CDM.Data = data
CDM.Live = live

-- Groups in display order (ids without a group are skipped, as the builder drops them anyway).
local function groupList(db)
    local list, groups = {}, db.groups
    for _, id in ipairs(db.order) do
        local group = groups[id]
        if group then list[#list + 1] = group end
    end
    return list
end

---------------------------------------------------------------------------------------------------
-- Group and item operations (used by the options page)
---------------------------------------------------------------------------------------------------
function CDM.Groups() return groupList(data()) end

function CDM.Group(id) return data().groups[id] end

function CDM.CreateGroup(name, kind)
    local db = data()
    local id = db.nextId
    db.nextId = id + 1
    local group = newGroup(name or (L("Группа ", "Group ") .. id), kind)
    if kind == "bars" then group.perRow, group.grow = 1, "DOWN" end
    group.id = id
    db.groups[id] = group
    db.order[#db.order + 1] = id
    CDM.Rebuild()
    return id
end

function CDM.DuplicateGroup(id)
    local db = data()
    local source = db.groups[id]
    if not source then return end
    local newId = db.nextId
    db.nextId = newId + 1
    local group = Suite.Copy(source)
    group.id, group.name = newId, (source.name or "") .. L(" (копия)", " (copy)")
    db.groups[newId] = group
    for index, existing in ipairs(db.order) do
        if existing == id then table.insert(db.order, index + 1, newId) break end
    end
    CDM.Rebuild()
    return newId
end

function CDM.DeleteGroup(id)
    local db = data()
    if not db.groups[id] then return end
    db.groups[id] = nil
    for index, existing in ipairs(db.order) do
        if existing == id then table.remove(db.order, index) break end
    end
    CDM.Rebuild()
end

function CDM.MoveGroup(id, delta)
    local order = data().order
    for index, existing in ipairs(order) do
        if existing == id then
            local target = index + delta
            if target >= 1 and target <= #order then
                order[index], order[target] = order[target], order[index]
            end
            return
        end
    end
end

function CDM.AddItem(groupId, kind, spell)
    local group = CDM.Group(groupId)
    if not group then return end
    local entry = Suite.Merge({ kind = kind or "cooldown", spell = spell or "" }, ITEM_DEFAULTS)
    if kind == "debuff" then
        entry.unit = "target"
        if group.kind == "bars" or group.preset == "bars" then entry.showMissing = true end
    end
    -- With auto-adaptation the user's own entries belong to the spec they were added on.
    if data().autoAdapt and CDM.CurrentSpec then
        local class, tree = CDM.CurrentSpec()
        entry.class, entry.spec = class or "", tree or 0
    end
    group.items[#group.items + 1] = entry
    CDM.Refresh()
    return #group.items
end

function CDM.RemoveItem(groupId, index)
    local group = CDM.Group(groupId)
    if group and group.items[index] then
        table.remove(group.items, index)
        CDM.Refresh()
    end
end

function CDM.MoveItem(groupId, index, delta)
    local group = CDM.Group(groupId)
    if not group then return end
    local target = index + delta
    if group.items[index] and group.items[target] then
        group.items[index], group.items[target] = group.items[target], group.items[index]
        CDM.Refresh()
        return target
    end
    return index
end

-- Restores the starting groups. mode "missing": deleted starting groups come back where they were
-- and deleted default entries return into the starting groups (the user's own groups and entries stay);
-- mode "all": every group is replaced by the starting set. Returns groups and entries added.
function CDM.RestoreDefaults(mode)
    local db, class = data(), playerClass()
    if mode == "all" then
        db.groups, db.order, db.nextId = {}, {}, 1
        for _, group in ipairs(starterGroups(class)) do insertGroup(db, group) end
        if class then db.specTagged[class] = true end
        CDM.selectedGroup = nil
        if CDM.RefreshCombatLog then CDM.RefreshCombatLog() end
        CDM.Rebuild()
        return #db.order, 0
    end
    local addedGroups, addedItems = 0, 0
    local position = 0          -- order index of the last starting group seen
    for _, def in ipairs(PRESET_GROUPS) do
        local group = presetGroupOf(db, def.key)
        if not group then
            local id = insertGroup(db, presetGroup(def, class), position + 1)
            addedGroups, addedItems = addedGroups + 1, addedItems + #db.groups[id].items
            position = position + 1
        else
            for index, id in ipairs(db.order) do if id == group.id then position = index end end
            -- An entry is present when it tracks the same thing for the same tree, or for every tree.
            local cursor = 0
            for _, default in ipairs(presetItems(def.key, class)) do
                local key, found = entryKey(default), nil
                for index, entry in ipairs(group.items) do
                    local sameSpec = (entry.spec or 0) == 0 or (entry.spec == default.spec
                        and ((entry.class or "") == "" or entry.class == default.class))
                    if entryKey(entry) == key and sameSpec then found = index break end
                end
                if found then
                    cursor = max(cursor, found)
                else
                    cursor = min(cursor, #group.items) + 1
                    table.insert(group.items, cursor, Suite.Merge(Suite.Copy(default), ITEM_DEFAULTS))
                    addedItems = addedItems + 1
                end
            end
        end
    end
    if CDM.RefreshCombatLog then CDM.RefreshCombatLog() end
    CDM.Rebuild()
    return addedGroups, addedItems
end

---------------------------------------------------------------------------------------------------
-- Aura cache: one scan per UNIT_AURA per unit, then O(1) lookups by name and id.
---------------------------------------------------------------------------------------------------
local auraCache = {}
local auraDirty = {}
local recordPool = {}
-- Aura slots the 3.3.5 protocol can carry on one unit. A raid boss easily has more than 40 debuffs (every
-- player's own DoTs), so the scan goes to the end of the list, not to a fixed 40.
local AURA_SCAN_MAX = 255

local function cacheFor(unit)
    local cache = auraCache[unit]
    if not cache then
        cache = { help = { name = {}, id = {}, mineName = {}, mineId = {} },
            harm = { name = {}, id = {}, mineName = {}, mineId = {} }, records = {} }
        auraCache[unit] = cache
    end
    return cache
end

local function wipeIndex(index)
    for _, map in pairs(index) do for k in pairs(map) do map[k] = nil end end
end

local function scanUnit(unit)
    local cache = cacheFor(unit)
    for i = #cache.records, 1, -1 do
        recordPool[#recordPool + 1] = cache.records[i]
        cache.records[i] = nil
    end
    wipeIndex(cache.help)
    wipeIndex(cache.harm)
    auraDirty[unit] = nil
    if not UnitExists(unit) then return end
    for pass = 1, 2 do
        local filter = pass == 1 and "HELPFUL" or "HARMFUL"
        local index = pass == 1 and cache.help or cache.harm
        for i = 1, AURA_SCAN_MAX do
            local name, _, icon, count, debuffType, duration, expiration, caster, _, _, spellId = UnitAura(unit, i, filter)
            if not name then break end
            local record = table.remove(recordPool) or {}
            record.name, record.icon, record.count, record.type = name, icon, count or 0, debuffType
            record.duration, record.expiration, record.caster, record.id = duration or 0, expiration or 0, caster, spellId
            cache.records[#cache.records + 1] = record
            local mine = caster == "player" or caster == "pet" or caster == "vehicle"
            if not index.name[name] then index.name[name] = record end
            if spellId and not index.id[spellId] then index.id[spellId] = record end
            if mine then
                if not index.mineName[name] then index.mineName[name] = record end
                if spellId and not index.mineId[spellId] then index.mineId[spellId] = record end
            end
        end
    end
end

local function findAura(unit, list, harmful, mine)
    if auraDirty[unit] or not auraCache[unit] then scanUnit(unit) end
    local index = harmful and auraCache[unit].harm or auraCache[unit].help
    local byName = mine and index.mineName or index.name
    local byId = mine and index.mineId or index.id
    for _, spell in ipairs(list) do
        local record
        if type(spell) == "number" then
            record = byId[spell]
            if not record then
                local name = GetSpellInfo(spell)
                record = name and byName[name]
            end
        else
            record = byName[spell]
        end
        if record then return record end
    end
end
CDM.FindAura = findAura

-- Debuffs a target carries once for everybody: the last player to apply one owns it, so "mine only" would lose
-- it although the effect is up. Base spell ids; every rank is matched by name (GetSpellInfo).
local SHARED_DEBUFFS = {
    7386, 6343, 1160, 12294,            -- Sunder Armor, Thunder Clap, Demoralizing Shout, Mortal Strike
    8647,                               -- Expose Armor
    770, 16857, 99, 33876, 33878,       -- Faerie Fire, Faerie Fire (Feral), Demoralizing Roar, Mangle (Cat / Bear)
    1490, 702, 1714,                    -- Curse of the Elements, of Weakness, of Tongues
    22959, 12579,                       -- Improved Scorch, Winter's Chill
    1130, 3043,                         -- Hunter's Mark, Scorpid Sting
    20185, 20186, 20184,                -- Judgement of Light, of Wisdom, of Justice
}
CDM.sharedDebuffs = SHARED_DEBUFFS
local OTHERS_ALPHA = 0.6        -- a shared debuff that another player owns now
local sharedNames = {}
local function isShared(list)
    if not next(sharedNames) then
        for _, id in ipairs(SHARED_DEBUFFS) do
            local name = GetSpellInfo(id)
            if name then sharedNames[name] = true end
        end
    end
    for _, spell in ipairs(list) do
        local name = type(spell) == "number" and GetSpellInfo(spell) or spell
        if name and sharedNames[name] then return true end
    end
    return false
end
CDM.IsSharedDebuff = isShared

local function auraFromIds(unit, ids)
    for _, id in ipairs(ids) do
        local record = findAura(unit, { id }, false, false)
        if record then return record end
    end
end

---------------------------------------------------------------------------------------------------
-- Runtime state per item (never saved)
---------------------------------------------------------------------------------------------------
local runtime = setmetatable({}, { __mode = "k" })
local function stateOf(entry)
    local state = runtime[entry]
    if not state then
        state = {}
        runtime[entry] = state
    end
    return state
end

-- Parsed spell lists are cached by the source text.
local parsedCache = {}
local function spellList(text)
    local key = tostring(text)
    local list = parsedCache[key]
    if not list then
        list = Suite.ParseSpellList(text)
        parsedCache[key] = list
    end
    return list
end

local icdStarts, summonStarts = {}, {}
local playerGUID

local function itemKey(entry)
    return tostring(entry.spell or "")
end

local inCombat = false

-- Class and primary talent tree of the player, cached: entries and groups are checked many times a
-- second. Without talent points (low level) the tree is 0 and entries of every tree are allowed.
local currentClass, currentTree, currentRole
local autoAdapt = true

-- Role of the current spec. A feral druid is a tank with Protector of the Pack or in bear form, a
-- death knight in Frost Presence; the user's choice (db.role) wins over all of it.
local function resolveRole()
    local db = live()
    autoAdapt = db.autoAdapt ~= false
    if db.role and db.role ~= "auto" then return db.role end
    local class, tree = currentClass, currentTree or 0
    local role = ROLES[class or ""] and ROLES[class][tree] or (class and ROLES[class] and ROLES[class][1]) or "MELEE"
    if tree == 0 and (class == "PALADIN" or class == "PRIEST") then role = "MELEE" end
    local form = GetShapeshiftForm and GetShapeshiftForm() or 0
    if class == "DRUID" and tree == 2 then
        local talent = GetSpellInfo(57877)
        if form == 1 or (talent and Suite.TalentRank(talent) > 0) then role = "TANK" end
    elseif class == "DEATHKNIGHT" and form == 2 then
        role = "TANK"
    end
    return role
end

local function refreshSpec()
    currentClass, currentTree = playerClass(), Suite.PrimaryTree()
    currentRole = resolveRole()
end
local function specNow()
    if currentTree == nil then refreshSpec() end
    return currentClass, currentTree
end
function CDM.Role()
    if currentTree == nil then refreshSpec() end
    return currentRole
end
-- Key of the per-spec data ("PRIEST-2"; tree 0 = no talent points yet).
local function specKey()
    local class, tree = specNow()
    return (class or "?") .. "-" .. (tree or 0)
end
CDM.SpecKey = specKey

-- Whether an entry belongs to the current class and talent tree. With auto-adaptation switched off
-- the tree is ignored: every entry of the class is allowed.
local function entryActive(entry)
    local class, tree = specNow()
    if (entry.class or "") ~= "" and entry.class ~= class then return false end
    local spec = entry.spec or 0
    if autoAdapt and spec > 0 and tree > 0 and spec ~= tree then return false end
    return true
end
CDM.EntryActive = entryActive
function CDM.CurrentSpec() return specNow() end

-- Category of an entry: its own choice, else the table by spell id, else by spell name (other ranks).
local function categoryOf(entry)
    local own = entry.category
    if own and own ~= "" then return own ~= "none" and own or nil end
    local state = stateOf(entry)
    if state.catKey ~= entry.spell then
        state.catKey = entry.spell
        local first = spellList(entry.spell)[1]
        local category = type(first) == "number" and categoryById[first] or nil
        if not category and first then
            if not categoryByName then
                categoryByName = {}
                for id, value in pairs(categoryById) do
                    local name = GetSpellInfo(id)
                    if name then categoryByName[name] = value end
                end
            end
            local name = Suite.SpellInfo(first)
            category = name and categoryByName[name] or nil
        end
        state.cat = category or false
    end
    return state.cat or nil
end
CDM.CategoryOf = categoryOf

local function isInterrupt(entry)
    local state = stateOf(entry)
    if state.intKey ~= entry.spell then
        state.intKey = entry.spell
        local hit = false
        for _, spell in ipairs(spellList(entry.spell)) do
            if type(spell) == "number" and interruptById[spell] then hit = true break end
            if not interruptByName then
                interruptByName = {}
                for id in pairs(interruptById) do
                    local name = GetSpellInfo(id)
                    if name then interruptByName[name] = true end
                end
            end
            local name = Suite.SpellInfo(spell)
            if name and interruptByName[name] then hit = true break end
        end
        state.int = hit
    end
    return state.int
end
CDM.IsInterrupt = isInterrupt

local function targetInterruptible()
    if not (UnitExists("target") and UnitCanAttack("player", "target")) then return false end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("target") then return false end
    if UnitCastingInfo then
        local name, _, _, _, _, _, _, _, notInterruptible = UnitCastingInfo("target")
        if name then return not notInterruptible end
    end
    if UnitChannelInfo then
        local name, _, _, _, _, _, _, notInterruptible = UnitChannelInfo("target")
        if name then return not notInterruptible end
    end
    return false
end
CDM.TargetInterruptible = targetInterruptible

local function playerLowHp(threshold)
    if not inCombat then return false end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return false end
    local hp, maxHp = UnitHealth("player"), UnitHealthMax("player")
    if not maxHp or maxHp <= 0 then return false end
    return (hp / maxHp) * 100 <= threshold
end
CDM.PlayerLowHp = playerLowHp

local function isExecuteSpell(entry)
    local state = stateOf(entry)
    if state.exeKey ~= entry.spell then
        state.exeKey = entry.spell
        local hit = false
        for _, spell in ipairs(spellList(entry.spell)) do
            if type(spell) == "number" and executeById[spell] then hit = true break end
            if not executeByName then
                executeByName = {}
                for id in pairs(executeById) do
                    local name = GetSpellInfo(id)
                    if name then executeByName[name] = true end
                end
            end
            local name = Suite.SpellInfo(spell)
            if name and executeByName[name] then hit = true break end
        end
        state.exe = hit
    end
    return state.exe
end
CDM.IsExecuteSpell = isExecuteSpell

-- Hybrid lethal damage estimator: conservative tooltip lower bound (0.85x) refined by actual non-crit
-- SPELL_DAMAGE hits from the combat log. Guarded against percentage-only targets (maxHp <= 100).
local observedDamage = {}
local tooltipCache, tooltipCacheStamp = {}, 0
local scanTip

local function recordDamage(spellName, amount)
    if not spellName or not amount or amount <= 0 then return end
    local old = observedDamage[spellName]
    observedDamage[spellName] = old and (old * 0.6 + amount * 0.4) or amount
end
CDM.RecordDamage = recordDamage

local function parseTooltipDamage(text)
    if not text or text == "" then return nil end
    local clean = text:gsub("(%d)[%s,](%d%d%d)", "%1%2")
    local lo = clean:match("(%d+)%s*[%-%–]%s*%d+%s*ед%.?%s*урон")
        or clean:match("(%d+)%s*[%-%–]%s*%d+%s*%a*%s*[Dd]amage")
        or clean:match("от%s+(%d+)%s+до%s+%d+")
        or clean:match("(%d+)%s+to%s+%d+")
        or clean:match("(%d+)%s*[%-%–]%s*%d+")
        or clean:match("(%d+)%s+ед%.?%s+урон")
        or clean:match("(%d+)%s+%a*%s*[Dd]amage")
    local num = tonumber(lo)
    return num and floor(num * 0.85) or nil
end
CDM.ParseTooltipDamage = parseTooltipDamage

local function tooltipDamage(spellName, spellId)
    local key = spellId or spellName
    if not key then return nil end
    local cached = tooltipCache[key]
    if cached and cached.stamp == tooltipCacheStamp then return cached.dmg or nil end
    local dmg
    if spellId and GetSpellLink and CreateFrame then
        if not scanTip then
            scanTip = CreateFrame("GameTooltip", "ForeverStockUICDMScanTip", nil, "GameTooltipTemplate")
        end
        if scanTip and scanTip.SetHyperlink then
            scanTip:SetOwner(WorldFrame or UIParent, "ANCHOR_NONE")
            scanTip:ClearLines()
            local link = GetSpellLink(spellId)
            if link then
                scanTip:SetHyperlink(link)
                local tipName = scanTip:GetName()
                for i = 2, (scanTip:NumLines() or 0) do
                    local line = _G[tipName .. "TextLeft" .. i]
                    local text = line and line:GetText()
                    dmg = parseTooltipDamage(text)
                    if dmg then break end
                end
            end
        end
    end
    tooltipCache[key] = { stamp = tooltipCacheStamp, dmg = dmg or false }
    return dmg
end

local function estimateDamage(spellName, spellId)
    return (spellName and observedDamage[spellName]) or tooltipDamage(spellName, spellId)
end
CDM.EstimateDamage = estimateDamage

local function isTargetLethal(entry, spellName, spellId)
    if not (UnitExists("target") and UnitCanAttack("player", "target")) then return false end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("target") then return false end
    local hp, maxHp = UnitHealth("target"), UnitHealthMax("target")
    if not hp or hp <= 0 or not maxHp or maxHp <= 100 then return false end
    local dmg = estimateDamage(spellName, spellId)
    return dmg and dmg > 0 and hp <= dmg or false
end
CDM.IsTargetLethal = isTargetLethal

-- Keybind cache from action slots 1..120, rebuilt lazily when bindings or bars change.
local keybindBySpell, keybindByItem, keybindDirty = {}, {}, true

local function shortKey(key)
    if not key or key == "" then return "" end
    local s = key:upper()
    s = s:gsub("SHIFT%-", "S-"):gsub("CTRL%-", "C-"):gsub("ALT%-", "A-")
    s = s:gsub("BUTTON(%d+)", "M%1")
    s = s:gsub("MOUSEWHEELUP", "MWU"):gsub("MOUSEWHEELDOWN", "MWD")
    s = s:gsub("NUMPAD(%d)", "N%1")
    s = s:gsub("SPACE", "Sp"):gsub("BACKSPACE", "BS"):gsub("CAPSLOCK", "Cap")
    s = s:gsub("DELETE", "Del"):gsub("INSERT", "Ins"):gsub("PAGEUP", "PU"):gsub("PAGEDOWN", "PD")
    return s
end
CDM.ShortKey = shortKey

local function slotBinding(slot)
    if slot <= 12 then return "ACTIONBUTTON" .. slot end
    if slot >= 25 and slot <= 36 then return "MULTIACTIONBAR3BUTTON" .. (slot - 24) end
    if slot >= 37 and slot <= 48 then return "MULTIACTIONBAR4BUTTON" .. (slot - 36) end
    if slot >= 49 and slot <= 60 then return "MULTIACTIONBAR2BUTTON" .. (slot - 48) end
    if slot >= 61 and slot <= 72 then return "MULTIACTIONBAR1BUTTON" .. (slot - 60) end
    if slot >= 73 and slot <= 120 then return "ACTIONBUTTON" .. ((slot - 1) % 12 + 1) end
end

local function rebuildKeybinds()
    keybindDirty = false
    for k in pairs(keybindBySpell) do keybindBySpell[k] = nil end
    for k in pairs(keybindByItem) do keybindByItem[k] = nil end
    if not (GetActionInfo and GetBindingKey) then return end
    for slot = 1, 120 do
        local cmd = slotBinding(slot)
        local key = cmd and GetBindingKey(cmd)
        if key and key ~= "" then
            local kind, id, _, globalID = GetActionInfo(slot)
            local label = shortKey(key)
            if kind == "spell" then
                local sid = globalID or id
                local name = sid and GetSpellInfo(sid)
                if not name and id and GetSpellName then name = GetSpellName(id, BOOKTYPE_SPELL) end
                if name and not keybindBySpell[name] then keybindBySpell[name] = label end
            elseif kind == "macro" and GetMacroSpell then
                local name = GetMacroSpell(id)
                if name and not keybindBySpell[name] then keybindBySpell[name] = label end
            elseif kind == "item" and id then
                local itemKey = "item:" .. id
                if not keybindByItem[itemKey] then keybindByItem[itemKey] = label end
                local name = GetItemInfo and GetItemInfo(id)
                if name and not keybindByItem[name] then keybindByItem[name] = label end
            end
        end
    end
end

local function lookupKeybind(entry, r)
    if keybindDirty then rebuildKeybinds() end
    local spec = spellList(entry.spell)[1]
    if type(spec) == "string" and spec:match("^item:%d+$") then
        return keybindByItem[spec] or (r and r.name and keybindByItem[r.name]) or ""
    end
    if r and r.name and keybindBySpell[r.name] then return keybindBySpell[r.name] end
    if spec then
        local name = Suite.SpellInfo(spec)
        if name and keybindBySpell[name] then return keybindBySpell[name] end
    end
    return ""
end
CDM.KeybindFor = lookupKeybind
function CDM.InvalidateKeybinds() keybindDirty = true end

-- Display mode: the user's choice, or the mode bound to the kind of zone ("auto").
local currentMode
function CDM.ActiveMode()
    local db = live()
    local mode = db.mode
    if mode == "auto" or not MODE_RULES[mode or ""] then
        mode = db.autoModes[Suite.ZoneType()] or "full"
    end
    return MODE_RULES[mode] and mode or "full"
end
local function modeNow()
    if not currentMode then currentMode = CDM.ActiveMode() end
    return currentMode
end
-- Whether a mode shows a group: the group's own choice, else the rule of the mode.
function CDM.ModeShows(group, mode)
    local own = group.modes and group.modes[mode]
    if own ~= nil then return own and true or false end
    local rule = MODE_RULES[mode] or MODE_RULES.full
    return rule.groups[group.preset or "custom"] and true or false
end

local function conditionsBlock(entry)
    if entry.disabled or not entryActive(entry) then return true end
    if entry.kind == "cooldown" then
        local hide = MODE_RULES[modeNow()].hide
        if hide then
            local category = categoryOf(entry)
            if category and hide[category] then return true end
        end
    end
    if entry.onlyCombat and not inCombat then return true end
    if entry.onlyGroup and Suite.GroupType() == "solo" then return true end
    if entry.requires and entry.requires ~= "" then
        for _, spell in ipairs(spellList(entry.requires)) do
            if not Suite.IsKnown(spell) then return true end
        end
    end
end

-- Resolves an item into a display result. r is reused per element.
-- r: show, icon, name, start, duration, count, desaturate, tint, glow, ready, expiration, missing
local oneName = {}
local needPoll = false     -- something on screen depends on the range to the target: no event for that

local function applyCondAura(entry, r)
    if not r.show or r.inactive then return end
    local text = entry.condAura
    if not text or text == "" then return end
    local unit = entry.condUnit == "target" and "target" or "player"
    local harmful = unit == "target"
    local rec = findAura(unit, spellList(text), harmful, harmful)
    if not rec and unit == "player" then
        rec = findAura("player", spellList(text), true, false)
    end
    if not rec then return end
    if entry.condShowStacks or entry.glowWhen == "stacks" then
        if (rec.count or 0) > 0 then r.count = rec.count end
    end
    local need = entry.condStacks or 0
    local cnt = (rec.count and rec.count > 0) and rec.count or 1
    if entry.glowWhen == "aura" then
        if need <= 0 or cnt >= need then
            r.condMet = true
            r.glow = true
            r.glowColor = r.glowColor or GLOW_COLORS.proc
            r.urgent = true
            if not r.trigger then r.trigger = "aura" end
        end
    elseif entry.glowWhen == "stacks" then
        local req = max(1, need)
        if cnt >= req then
            r.condMet = true
            r.glow = true
            r.glowColor = r.glowColor or GLOW_COLORS.stacks
            r.urgent = true
            if not r.trigger then r.trigger = "aura" end
        end
    end
end

local function evaluate(group, entry, r, now)
    r.show, r.icon, r.name, r.start, r.duration, r.count = false, nil, nil, nil, nil, nil
    r.desaturate, r.tint, r.glow, r.ready, r.expiration, r.inactive, r.warn = false, nil, false, false, nil, false, false
    r.active, r.gcd, r.others = false, false, false
    r.glowColor, r.urgent, r.trigger, r.pop, r.condMet = nil, false, nil, false, false
    local kind = entry.kind
    if conditionsBlock(entry) then return r end
    local list = spellList(entry.spell)

    if kind == "cooldown" then
        local spec = list[1]
        local start, duration, enabled
        local spellName, spellId, recharging
        if type(spec) == "string" and spec:match("^item:%d+$") then
            local id = tonumber(spec:match("%d+"))
            local name, _, _, _, _, _, _, _, _, icon = GetItemInfo(id)
            r.name, r.icon = name or spec, icon or GetItemIcon and GetItemIcon(id)
            start, duration, enabled = GetItemCooldown(id)
            local count = GetItemCount(id, nil, true)
            if count and count > 1 then r.count = count end
            if entry.hideUnknown and (GetItemCount(id) or 0) == 0 and not IsEquippedItem(id) then return r end
        elseif type(spec) == "string" and spec:match("^slot:%d+$") then
            local slot = tonumber(spec:match("%d+"))
            local id = GetInventoryItemID("player", slot)
            if not id then return r end
            r.icon = GetInventoryItemTexture("player", slot)
            r.name = GetItemInfo(id)
            start, duration, enabled = GetInventoryItemCooldown("player", slot)
            if entry.hideUnknown and enabled == 0 and (duration or 0) == 0 then
                local _, spell = GetItemSpell(id)
                if not spell then return r end
            end
        else
            local chosen
            for _, spell in ipairs(list) do
                if Suite.IsKnown(spell) then chosen = spell break end
            end
            if not chosen then
                if entry.hideUnknown then return r end
                chosen = spec
            end
            local name, icon = Suite.SpellInfo(chosen)
            if not name then return r end
            r.name, r.icon = name, icon
            spellName = name
            spellId = type(chosen) == "number" and chosen or nil
            start, duration, enabled = GetSpellCooldown(name)
            -- Charges exist only on clients that have the API (not stock 3.3.5a): with a charge left
            -- the spell is ready and the spiral shows the next charge coming back.
            if GetSpellCharges then
                local charges, maxCharges, chargeStart, chargeDuration = GetSpellCharges(name)
                if maxCharges and maxCharges > 1 then
                    r.count = charges
                    if charges and charges > 0 and charges < maxCharges then
                        start, duration, recharging = chargeStart, chargeDuration, true
                    end
                end
            end
            local usable, noMana = IsUsableSpell(name)
            if noMana then
                r.tint = 1
            elseif not usable then
                r.tint = 2
            end
            if group.rangeTint and IsSpellInRange and UnitExists("target") then
                local inRange = IsSpellInRange(name, "target")
                if inRange ~= nil then needPoll = true end
                if inRange == 0 then r.tint = 3 end
            end
            if entry.glowUsable and usable then
                r.glow = true
                r.glowColor = GLOW_COLORS.proc
            end
        end
        duration = duration or 0
        local isGCD = duration > 0 and duration <= 1.51
        if isGCD and not group.showGCD and not recharging then duration = 0 end
        r.gcd = isGCD and not recharging and duration > 0
        if enabled == 0 then duration = 0 end
        local running = duration > 0 and (start or 0) + duration > now
        r.ready = not running or recharging or false
        if running then
            r.start, r.duration = start, duration
            r.expiration = start + duration
            if not recharging and not r.gcd then
                if group.desaturate then r.desaturate = true end
                r.glow = false
                r.glowColor = nil
            end
        end
        if entry.procAura and entry.procAura ~= "" and findAura("player", spellList(entry.procAura), false, false) then
            r.glow = true
            r.glowColor = GLOW_COLORS.proc
            r.urgent = true
            r.trigger = "proc"
        end
        -- Active: while the spell's own buff is on the player the icon counts the buff down, bright
        -- and with the active border; the cooldown takes over when the buff ends.
        if group.showActive and entry.showActive ~= false then
            local auras
            if entry.activeAura and entry.activeAura ~= "" then
                auras = spellList(entry.activeAura)
            elseif spellName then
                oneName[1] = spellName
                auras = oneName
            end
            local record = auras and findAura("player", auras, false, true)
            if record and record.duration > 0 and record.expiration > now then
                r.active, r.desaturate = true, false
                r.start, r.duration, r.expiration = record.expiration - record.duration, record.duration, record.expiration
            end
        end
        if r.ready and not r.active and r.tint == nil then
            if group.interruptAlert ~= false and isInterrupt(entry) and targetInterruptible() then
                r.glow, r.glowColor, r.urgent, r.trigger = true, GLOW_COLORS.interrupt, true, "interrupt"
            elseif group.executeAlert ~= false and (entry.executeGlow or isExecuteSpell(entry))
                and isTargetLethal(entry, spellName, spellId) then
                r.glow, r.glowColor, r.urgent, r.trigger = true, GLOW_COLORS.execute, true, "execute"
            elseif group.defensiveAlert ~= false and categoryOf(entry) == "defensive" and playerLowHp(group.defensiveHp or 40) then
                r.glow, r.glowColor, r.urgent, r.trigger = true, GLOW_COLORS.defensive, true, "defensive"
            end
        end
        if not r.active then
            if group.cdShow == "ready" and not r.ready then return r end
            if group.cdShow == "cooldown" and r.ready then return r end
        end
        r.show = true
        applyCondAura(entry, r)
        return r

    elseif kind == "buff" or kind == "debuff" then
        local unit = entry.unit or (kind == "debuff" and "target" or "player")
        local strictMissing = kind == "debuff" and entry.showMissing
        if strictMissing and group.kind == "icons" then
            local spId = tonumber(list[1])
            if entry.hideUnknown ~= false and not PASSIVE_DEBUFF_DOTS[spId or 0] then
                local sname = Suite.SpellInfo(list[1])
                if not (sname and GetSpellInfo and GetSpellInfo(sname)) then
                    return r
                end
            end
            if unit ~= "player" and (not UnitExists(unit) or not UnitCanAttack("player", unit)
                or (UnitIsDeadOrGhost and UnitIsDeadOrGhost(unit))) then
                local name, icon = Suite.SpellInfo(list[1])
                r.name, r.icon, r.show, r.ready = name, icon or "Interface\\Icons\\INV_Misc_QuestionMark", true, true
                return r
            end
        end
        if unit ~= "player" and not UnitExists(unit) then
            if group.layout == "fixed" and group.kind == "icons" then
                local name, icon = Suite.SpellInfo(list[1])
                r.name, r.icon, r.show, r.inactive = name, icon, true, true
            end
            return r
        end
        local record = findAura(unit, list, kind == "debuff", strictMissing and true or entry.mine)
        -- A shared debuff another player re-applied is not "mine" any more, but the effect is up: show
        -- theirs, faded (r.others), instead of an empty slot (unless strictMissing is on).
        if not record and not strictMissing and entry.mine and kind == "debuff" and isShared(list) then
            record = findAura(unit, list, true, false)
            r.others = record ~= nil
        end
        if record then
            r.show, r.name, r.icon = true, record.name, record.icon
            if record.count and record.count > 1 then r.count = record.count end
            if record.duration and record.duration > 0 then
                r.start, r.duration = record.expiration - record.duration, record.duration
                r.expiration = record.expiration
                local remaining = record.expiration - now
                if kind == "debuff" and entry.warn and entry.warn > 0 and remaining <= entry.warn then
                    r.warn = true
                    r.urgent = true
                    if entry.glowExpire ~= false then
                        r.glow = true
                        r.glowColor = GLOW_COLORS.warn
                    end
                end
            end
        elseif strictMissing and UnitCanAttack("player", unit)
            and not (UnitIsDeadOrGhost and UnitIsDeadOrGhost(unit)) then
            local name, icon = Suite.SpellInfo(list[1])
            r.show, r.name, r.icon = true, name, icon or "Interface\\Icons\\INV_Misc_QuestionMark"
            r.warn, r.urgent, r.trigger = true, true, "missingDebuff"
            if entry.glowMissing ~= false then
                r.glow, r.glowColor = true, GLOW_COLORS.warn
            end
        elseif group.layout == "fixed" then
            local name, icon = Suite.SpellInfo(list[1])
            r.name, r.icon, r.show, r.inactive = name, icon, true, true
        end
        return r

    elseif kind == "missing" then
        local present, icon, name = false, nil, nil
        local mtype = entry.missingType or "aura"
        if mtype == "aura" then
            present = findAura("player", list, false, false) ~= nil
            name, icon = Suite.SpellInfo(list[1])
        elseif mtype == "form" then
            local form = GetShapeshiftForm and GetShapeshiftForm() or 0
            present = form and form > 0
            if #list > 0 and present then
                local _, formName = GetShapeshiftFormInfo(form)
                present = false
                for _, spell in ipairs(list) do
                    if Suite.SpellInfo(spell) == formName then present = true end
                end
            end
            if (GetNumShapeshiftForms() or 0) == 0 then return r end
            local _, firstName = GetShapeshiftFormInfo(1)
            icon = GetShapeshiftFormInfo(1)
            name = L("Нет стойки / ауры", "No stance / aura")
            if #list > 0 then name, icon = Suite.SpellInfo(list[1]) end
            if firstName == nil then return r end
        elseif mtype == "weapon_mh" or mtype == "weapon_oh" then
            local mh, _, _, oh = GetWeaponEnchantInfo()
            local slot = mtype == "weapon_mh" and 16 or 17
            if not GetInventoryItemID("player", slot) then return r end
            if mtype == "weapon_oh" then
                local id = GetInventoryItemID("player", 17)
                local _, _, _, _, _, _, _, _, equip = GetItemInfo(id)
                if equip == "INVTYPE_SHIELD" or equip == "INVTYPE_HOLDABLE" then return r end
            end
            present = (mtype == "weapon_mh" and mh) or (mtype == "weapon_oh" and oh)
            icon = GetInventoryItemTexture("player", slot)
            name = mtype == "weapon_mh" and L("Чары правой руки", "Main hand enchant") or L("Чары левой руки", "Off hand enchant")
        elseif mtype == "food" then
            present = auraFromIds("player", WELL_FED) ~= nil
            name, icon = L("Нет еды", "No food buff"), "Interface\\Icons\\INV_Misc_Food_14"
        elseif mtype == "flask" then
            present = auraFromIds("player", FLASKS) ~= nil or (#list > 0 and findAura("player", list, false, false) ~= nil)
            name, icon = L("Нет настоя", "No flask"), "Interface\\Icons\\INV_Alchemy_EndlessFlask_06"
        end
        if present then return r end
        r.show, r.name, r.icon, r.glow = true, name, icon or "Interface\\Icons\\INV_Misc_QuestionMark", entry.glowMissing
        r.urgent = true
        if r.glow then r.glowColor = GLOW_COLORS.warn end
        return r

    elseif kind == "icd" then
        local name, icon = Suite.SpellInfo(list[1])
        r.name, r.icon, r.show = name, icon, true
        local started = icdStarts[entry]
        if started and started + (entry.duration or 0) > now then
            r.start, r.duration, r.expiration = started, entry.duration, started + entry.duration
            r.desaturate = group.desaturate
        else
            r.ready = true
        end
        return r

    elseif kind == "totem" then
        for slot = 1, 4 do
            local have, name, start, duration, icon = GetTotemInfo(slot)
            local match = false
            if type(list[1]) == "number" and list[1] >= 1 and list[1] <= 4 then
                match = slot == list[1]
            else
                for _, spell in ipairs(list) do
                    local wanted = Suite.SpellInfo(spell)
                    if wanted and name and name ~= "" and name:find(wanted, 1, true) then match = true end
                end
            end
            if match and have and name and name ~= "" and duration and duration > 0 then
                r.show, r.name, r.icon = true, name, icon
                r.start, r.duration, r.expiration = start, duration, start + duration
                return r
            end
        end
        return r

    elseif kind == "summon" then
        local started = summonStarts[entry]
        if started and started + (entry.duration or 0) > now then
            local name, icon = Suite.SpellInfo(list[1])
            r.show, r.name, r.icon = true, name, icon
            r.start, r.duration, r.expiration = started, entry.duration, started + entry.duration
        end
        return r
    end
    return r
end
CDM.Evaluate = evaluate

---------------------------------------------------------------------------------------------------
-- Display: containers, icons and bars
---------------------------------------------------------------------------------------------------
local containers = {}
local previewing, editing = false, false
local dirty, elapsedSinceDraw, tickElapsed = true, 0, 0
local focusGroup

local function mediaPath(name)
    return ui.MediaPath and ui.MediaPath("statusbar", name, true) or Suite.art.bar
end

local function createBar(parent)
    local bar = CreateFrame("Frame", nil, parent)
    bar:EnableMouse(false)
    bar.icon = Suite.CreateIcon(bar, 20)
    bar.icon:SetPoint("LEFT", 0, 0)
    bar.status = CreateFrame("StatusBar", nil, bar)
    bar.status:SetMinMaxValues(0, 1)
    bar.back = bar.status:CreateTexture(nil, "BACKGROUND")
    bar.back:SetPoint("TOPLEFT", 1, -1)
    bar.back:SetPoint("BOTTOMRIGHT", -1, 1)
    bar.back:SetTexture(Suite.art.white)
    bar.edge = CreateFrame("Frame", nil, bar.status)
    bar.edge:SetAllPoints(bar.status)
    bar.edge:SetFrameLevel(bar.status:GetFrameLevel() + 2)
    bar.edgeTex = bar.edge:CreateTexture(nil, "ARTWORK")
    bar.edgeTex:SetTexture("Interface\\AddOns\\ForeverUI\\Art\\MidCast\\uicastingbarborder-atlas")
    bar.edgeTex:SetTexCoord(0, 428 / 512, 0, 0.0625)
    bar.edgeTex:SetPoint("TOPLEFT", -2, 2)
    bar.edgeTex:SetPoint("BOTTOMRIGHT", 2, -2)
    bar.label = bar.edge:CreateFontString(nil, "OVERLAY")
    bar.label:SetPoint("LEFT", 8, 0)
    bar.label:SetJustifyH("LEFT")
    bar.time = bar.edge:CreateFontString(nil, "OVERLAY")
    bar.time:SetPoint("RIGHT", -8, 0)
    bar.time:SetJustifyH("RIGHT")
    bar.label:SetPoint("RIGHT", bar.time, "LEFT", -4, 0)
    return bar
end

local function styleElement(group, element)
    local font = Suite.art.font
    if group.kind == "bars" then
        local height, width = group.barHeight, group.barWidth
        element:SetWidth(width)
        element:SetHeight(height)
        local format = group.barFormat
        local showIcon = format ~= "bar"
        element.icon:SetWidth(height)
        element.icon:SetHeight(height)
        Suite.Shown(element.icon, showIcon)
        element.status:ClearAllPoints()
        element.status:SetPoint("TOPLEFT", showIcon and (height + 2) or 0, 0)
        element.status:SetPoint("BOTTOMRIGHT", 0, 0)
        element.status:SetStatusBarTexture(mediaPath(group.barTexture))
        local back = group.barBackground
        element.back:SetVertexColor(back[1], back[2], back[3], back[4] or 1)
        element.label:SetFont(font, group.fontSize, "OUTLINE")
        element.time:SetFont(font, group.timerSize, "OUTLINE")
        Suite.Shown(element.label, format ~= "icon")
        element.icon.border:SetVertexColor(unpack(group.borderColor))
    else
        element:SetWidth(group.size)
        element:SetHeight(group.size)
        element.count:SetFont(font, group.fontSize, "OUTLINE")
        element.timer:SetFont(font, group.timerSize, "OUTLINE")
        Suite.Shown(element.cooldown, group.showSwipe)
        if element.cooldown.SetDrawEdge then element.cooldown:SetDrawEdge(false) end
        -- Border: the WoW Forever icon frame, or a flat one-pixel line around the full icon.
        local pixel = group.borderStyle == "pixel"
        if pixel and not element.pixel then
            element.pixel = CreateFrame("Frame", nil, element)
            element.pixel:SetAllPoints(element)
            element.pixel:SetBackdrop({ edgeFile = Suite.art.white, edgeSize = 1 })
            element.pixel:SetFrameLevel(element.cooldown:GetFrameLevel() + 1)
        end
        if element.pixel then Suite.Shown(element.pixel, pixel) end
        Suite.Shown(element.border, not pixel)
        if not element.shade then
            element.shade = element.overlay:CreateTexture(nil, "BACKGROUND")
            element.shade:SetTexture(Suite.art.white)
            element.shade:SetVertexColor(0, 0, 0, 1)
            element.shade:Hide()
        end
        if not element.keybind then
            element.keybind = element.overlay:CreateFontString(nil, "OVERLAY")
            element.keybind:SetPoint("TOPRIGHT", -1, -1)
            element.keybind:SetJustifyH("RIGHT")
            element.keybind:SetTextColor(0.92, 0.90, 0.84)
        end
        element.keybind:SetFont(font, max(8, min(11, floor(group.size * 0.28))), "OUTLINE")
        local inset = pixel and 1 or 2
        for _, region in ipairs({ element.texture, element.cooldown, element.shade }) do
            region:ClearAllPoints()
            region:SetPoint("TOPLEFT", inset, -inset)
            region:SetPoint("BOTTOMRIGHT", -inset, inset)
        end
        element.pixelBorder = pixel
    end
end

local function setBorder(el, r, g, b, a)
    if el.pixelBorder then
        el.pixel:SetBackdropBorderColor(r, g, b, a or 1)
    else
        el.border:SetVertexColor(r, g, b, a or 1)
    end
end

local function getContainer(group)
    local container = containers[group.id]
    if not container then
        container = CreateFrame("Frame", "ForeverStockUICDM" .. group.id, UIParent)
        container:SetMovable(true)
        container:SetClampedToScreen(true)
        container:SetWidth(40)
        container:SetHeight(40)
        -- The real default spot comes from placeDefaults() once the group has its size.
        container:SetPoint("TOP", UIParent, "CENTER", 0, -110)
        container.elements = {}
        container.results = {}
        container.placeholder = container:CreateTexture(nil, "BACKGROUND")
        container.placeholder:SetAllPoints(container)
        container.placeholder:SetTexture(Suite.art.editHighlight)
        container.placeholder:SetVertexColor(0.9, 0.75, 0.45, 0.35)
        container.placeholder:Hide()
        containers[group.id] = container
    end
    container.groupId = group.id
    local registered = container.editEntry
    if ui.RegisterEditFrame and (not registered or registered.removed) then
        local entry = ui.RegisterEditFrame(container, group.name, "cooldowns")
        if entry then
            entry.removed = nil
            entry.onRightClick = function() CDM.OpenGroup(container.groupId) end
            entry.isActive = function()
                local g = CDM.Group(container.groupId)
                return g and g.enabled and ui.IsModuleEnabled and ui.IsModuleEnabled("cooldowns") and true or false
            end
            -- After "reset position" in Edit Mode the group goes back into the default stack.
            entry.resetPosition = function()
                container.defaultSpot = nil
                dirty = true
            end
            container.editEntry = entry
        end
    end
    return container
end

local function element(container, group, index)
    local list = container.elements
    local el = list[index]
    local wanted = group.kind == "bars" and "bar" or "icon"
    if el and el.kind ~= wanted then
        el:Hide()
        container.spare = container.spare or {}
        container.spare[#container.spare + 1] = el
        el = nil
    end
    if not el then
        if container.spare then
            for i, spare in ipairs(container.spare) do
                if spare.kind == wanted then
                    el = table.remove(container.spare, i)
                    break
                end
            end
        end
        el = el or (wanted == "bar" and createBar(container) or Suite.CreateIcon(container, group.size))
        el.kind = wanted
        list[index] = el
    end
    return el
end

local function loadAllowed(group)
    if not group.enabled then return false end
    local mode = modeNow()
    if MODE_RULES[mode].combatOnly and not inCombat then return false end
    if not CDM.ModeShows(group, mode) then return false end
    local load = group.load or {}
    local when = load.when or "always"
    if when == "combat" and not inCombat then return false end
    if when == "combat_or_hostile" and not inCombat
        and not (UnitExists("target") and UnitCanAttack("player", "target")) then
        return false
    end
    if when == "ooc" and inCombat then return false end
    if when == "target" and not UnitExists("target") then return false end
    if when == "hostile" and not (UnitExists("target") and UnitCanAttack("player", "target")) then return false end
    local groupType = Suite.GroupType()
    local wantGroup = load.group or "any"
    if wantGroup == "solo" and groupType ~= "solo" then return false end
    if wantGroup == "group" and groupType == "solo" then return false end
    if wantGroup == "party" and groupType ~= "party" then return false end
    if wantGroup == "raid" and groupType ~= "raid" then return false end
    local zone = Suite.ZoneType()
    if type(load.zone) == "table" and load.zone[zone] == false then return false end
    if (load.talentGroup or 0) > 0 and Suite.TalentGroup() ~= load.talentGroup then return false end
    local class, tree = specNow()
    if (load.class or "") ~= "" and load.class ~= class then return false end
    if (load.tree or 0) > 0 and tree ~= load.tree then return false end
    if (load.form or 0) > 0 and (GetShapeshiftForm() or 0) ~= load.form - 1 then return false end
    return true
end
CDM.LoadAllowed = loadAllowed

-- Sound for "ready again", from the closest level that sets one: the entry, its group, then the sound for
-- every skill (profile part cdm.soundReady). "" = take the next level, "none" = silent from here down.
local function soundLevel(value)
    if value == "none" then return "" end
    if type(value) == "string" and value ~= "" then return value end
end
function CDM.ReadySound(group, entry)
    local sound = soundLevel(entry and entry.soundReady) or soundLevel(group and group.soundReady)
    if sound then return sound end
    local db = live()
    return db and soundLevel(db.soundReady) or ""
end

-- Ready sounds only in combat: for every skill (cdm.soundCombatOnly) or for this group.
function CDM.SoundCombatOnly(group)
    local db = live()
    return (db and db.soundCombatOnly) or (group and group.soundCombatOnly) or false
end

-- "One sound for every skill": the groups and entries drop their own ready sounds (muted ones too).
function CDM.ClearOwnSounds()
    local db = data()
    local count = 0
    for _, group in pairs(db and db.groups or {}) do
        if group.soundReady ~= "" then group.soundReady, count = "", count + 1 end
        for _, entry in ipairs(group.items or {}) do
            if entry.soundReady ~= "" then entry.soundReady, count = "", count + 1 end
        end
    end
    return count
end

-- Edge-triggered alerts: glow while the condition holds, a sound when it starts.
-- The ready edge is followed even while the icon is hidden ("only when ready" / "only on cooldown"
-- groups), so the sound still plays when the icon appears.
local function alerts(group, entry, r, now)
    local state = stateOf(entry)
    local glow, glowColor, pop = false, nil, false
    local tracksReady = (entry.kind == "cooldown" or entry.kind == "icd") and not r.inactive
        and (r.show or r.name ~= nil or r.icon ~= nil)
    if tracksReady then
        -- Only the global cooldown running (shown with "Show the GCD"): still ready for the sound.
        local ready = (r.ready or r.gcd) and true or false
        if ready and state.ready == false then
            local sound = CDM.ReadySound(group, entry)
            if sound ~= "" and not (CDM.SoundCombatOnly(group) and not InCombatLockdown()) then
                Suite.PlayAlert(sound)
            end
            if state.realCd and r.show and group.popReady ~= false then
                pop = true
            end
        end
        if ready then
            state.realCd = nil
        elseif (r.duration or 0) >= 2.5 and not r.gcd then
            state.realCd = true
        end
        state.ready = ready
    else
        state.ready, state.realCd = nil, nil
    end
    if r.show and not r.inactive then
        local glowMode = (entry.glowWhen and entry.glowWhen ~= "") and entry.glowWhen or (entry.glowReady and "ready" or "")
        if glowMode == "ready" then
            if r.ready and (entry.kind == "cooldown" or entry.kind == "icd") and r.tint == nil then
                glow = true
                glowColor = glowColor or GLOW_COLORS.proc
            end
        elseif glowMode == "active" then
            local isActive = (entry.kind == "cooldown" and r.active)
                or ((entry.kind == "buff" or entry.kind == "debuff" or entry.kind == "totem" or entry.kind == "summon")
                    and r.trigger ~= "missingDebuff")
            if isActive then
                glow = true
                glowColor = glowColor or group.activeColor or GLOW_COLORS.active
                if not state.glowActive and group.popReady ~= false then pop = true end
            end
            state.glowActive = isActive and true or nil
        elseif glowMode == "expiring" then
            local thresh = (entry.expire or 0) > 0 and entry.expire or ((entry.warn or 0) > 0 and entry.warn or 3)
            local isExpiring = r.expiration and r.expiration > now and (r.expiration - now) <= thresh
                and (r.active or entry.kind == "buff" or entry.kind == "debuff" or entry.kind == "totem" or entry.kind == "summon")
            if isExpiring then
                glow = true
                glowColor = GLOW_COLORS.warn
                r.urgent = true
                if not state.glowExpiring and group.popReady ~= false then pop = true end
            end
            state.glowExpiring = isExpiring and true or nil
        elseif glowMode == "missing" then
            if r.trigger == "missingDebuff" or entry.kind == "missing" then
                glow = true
                glowColor = GLOW_COLORS.warn
            end
        end
        if glowMode ~= "active" then state.glowActive = nil end
        if glowMode ~= "expiring" then state.glowExpiring = nil end
        local stacks = (entry.stacks or 0) > 0 and (r.count or 0) >= entry.stacks
        if stacks and not state.stacks then
            Suite.PlayAlert(entry.soundStacks)
            if entry.glowStacks and group.popReady ~= false then pop = true end
        end
        state.stacks = stacks
        if stacks and entry.glowStacks then
            glow = true
            glowColor = glowColor or GLOW_COLORS.stacks
            r.urgent = true
        end
        local expiring = (entry.expire or 0) > 0 and r.expiration and r.expiration - now <= entry.expire
            and r.expiration > now
        if expiring and not state.expiring then
            Suite.PlayAlert(entry.soundExpire)
            if entry.glowExpire and group.popReady ~= false then pop = true end
        end
        state.expiring = expiring
        if expiring and entry.glowExpire then
            glow = true
            glowColor = GLOW_COLORS.warn
            r.urgent = true
        end
        if r.trigger and state.trigger ~= r.trigger and group.popReady ~= false then
            pop = true
        end
        state.trigger = r.trigger
    else
        state.stacks, state.expiring, state.trigger, state.glowActive, state.glowExpiring = nil, nil, nil, nil, nil
    end
    return glow, glowColor, pop
end
CDM.Alerts = alerts

local POP_DURATION = 0.30
local SLIDE_DURATION = 0.20
local PRESS_DURATION = 0.16
local WAKE_WINDOW = 3
local SWEEP_BEAM = "Interface\\AddOns\\ForeverUI\\Art\\Cursor\\beam-soft.tga"
local animating, popping, sliding, pressing, sweeping = {}, {}, {}, {}, {}

local function triggerPress(el)
    if not el or not el.texture then return end
    if not el.pressFlash then
        local flash = el.overlay:CreateTexture(nil, "ARTWORK")
        flash:SetTexture(Suite.art.white)
        flash:SetBlendMode("ADD")
        flash:Hide()
        el.pressFlash = flash
    end
    local inset = el.pixelBorder and 1 or 2
    el.pressFlash:ClearAllPoints()
    el.pressFlash:SetPoint("TOPLEFT", inset, -inset)
    el.pressFlash:SetPoint("BOTTOMRIGHT", -inset, inset)
    el.pressFlash:SetVertexColor(1, 0.95, 0.8, 0.45)
    el.pressFlash:Show()
    pressing[el] = { elapsed = 0, inset = inset }
end
CDM.TriggerPress = triggerPress

local function triggerPressForSpell(spellName)
    if not spellName or spellName == "" then return end
    local groups = live().groups
    for id, container in pairs(containers) do
        local group = groups[id]
        if group and group.enabled and group.kind ~= "bars" and group.pressAnim ~= false and container:IsVisible() then
            for _, el in ipairs(container.elements) do
                if el.kind == "icon" and el:IsShown() and el.spellName == spellName then
                    triggerPress(el)
                end
            end
        end
    end
end

local function triggerPop(el, iconPath, color)
    if not el or not el.texture then return end
    local pop = el.popFrame
    if not pop then
        pop = CreateFrame("Frame", nil, el)
        pop:EnableMouse(false)
        pop:SetPoint("CENTER", el, "CENTER", 0, 0)
        pop.icon = pop:CreateTexture(nil, "ARTWORK")
        pop.icon:SetPoint("TOPLEFT", 2, -2)
        pop.icon:SetPoint("BOTTOMRIGHT", -2, 2)
        pop.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        pop.flash = pop:CreateTexture(nil, "OVERLAY")
        pop.flash:SetTexture(Suite.art.iconFrame)
        pop.flash:SetAllPoints(pop)
        pop.flash:SetBlendMode("ADD")
        pop:Hide()
        el.popFrame = pop
    end
    local baseLevel = (el.overlay and el.overlay:GetFrameLevel()) or (el:GetFrameLevel() + 2)
    pop:SetFrameLevel(baseLevel + 5)
    pop.icon:SetTexture(iconPath or el.texture:GetTexture())
    local c = color or GLOW_COLORS.proc
    pop.flash:SetVertexColor(c[1], c[2], c[3], 1)
    local base = el:GetWidth()
    pop:SetWidth(base)
    pop:SetHeight(el:GetHeight())
    pop.icon:SetAlpha(0.85)
    pop.flash:SetAlpha(0.9)
    pop:Show()
    popping[el] = { elapsed = 0, base = base }
end
CDM.TriggerPop = triggerPop

local function entryFlag(entry, group, key)
    local own = entry and entry[key]
    if own == "on" or own == true then return true end
    if own == "off" or own == false then return false end
    return group[key] and true or false
end

local function sweepColor(group, entry, r)
    local cat = r.category or (entry and entry.kind == "cooldown" and categoryOf(entry) or nil)
    local c = cat and CDM.categoryColors[cat]
    if c then
        return min(1, c[1] * 0.78 + 0.25), min(1, c[2] * 0.78 + 0.25), min(1, c[3] * 0.78 + 0.25)
    end
    return 1.00, 0.88, 0.35
end

local function drawSweepEdge(el, s, now)
    local p = (now - s.start) / s.duration
    if p <= 0.002 or p >= 0.998 or not el:IsVisible() then
        if el.cdEdge then el.cdEdge:Hide() end
        return false
    end
    local tex = el.cdEdge
    if not tex then
        local parent = el.overlay or el
        tex = parent:CreateTexture(nil, "BORDER")
        tex:SetTexture(SWEEP_BEAM)
        tex:SetBlendMode("ADD")
        el.cdEdge = tex
    end
    local theta = 2 * math.pi * p
    local c, sy = math.sin(theta), math.cos(theta)
    local length = s.half / max(math.abs(c), math.abs(sy))
    local rem = s.start + s.duration - now
    local boost = rem <= WAKE_WINDOW and max(0, min(1, 1 - rem / WAKE_WINDOW)) or 0
    local width = 5 + 2.5 * boost
    local alpha = 0.72 + 0.28 * boost
    local w = math.abs(c) * length + math.abs(sy) * width
    local h = math.abs(sy) * length + math.abs(c) * width
    local ux, uy = c * w / (2 * length), sy * h / (2 * length)
    local vx, vy = sy * w / (2 * width), c * h / (2 * width)
    tex:SetSize(w, h)
    tex:ClearAllPoints()
    tex:SetPoint("CENTER", el.overlay or el, "CENTER", c * length * 0.5, sy * length * 0.5)
    tex:SetTexCoord(0.5 - ux + uy, 0.5 - vx - vy, 0.5 - ux - uy, 0.5 - vx + vy,
        0.5 + ux + uy, 0.5 + vx - vy, 0.5 + ux - uy, 0.5 + vx + vy)
    tex:SetVertexColor(s.r, s.g, s.b, alpha)
    tex:Show()
    return true
end

local function drawIcon(group, el, r, entry, now)
    el.texture:SetTexture(r.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
    el.texture:SetDesaturated(r.desaturate and 1 or nil)
    local remaining = r.expiration and (r.expiration - now)
    local dimTarget = max(0.2, min(1, group.cooldownDim or 0.55))
    local onCooldown = not r.ready and not r.active and not r.inactive and not r.gcd and remaining and remaining > 0
    local bright = 1
    if onCooldown and dimTarget < 1 then
        if remaining < WAKE_WINDOW then
            bright = dimTarget + (1 - dimTarget) * (1 - remaining / WAKE_WINDOW)
        else
            bright = dimTarget
        end
    end
    -- Light tints that keep the icon and the timer readable: blue = no resource, red = out of range,
    -- grey = not usable now. Multiplied by cooldown dim factor so ready skills pop against cooldowns.
    local vr, vg, vb = 1, 1, 1
    if r.tint == 1 then
        vr, vg, vb = 0.45, 0.55, 1
    elseif r.tint == 3 then
        vr, vg, vb = 1, 0.4, 0.4
    elseif r.tint == 2 then
        vr, vg, vb = 0.45, 0.45, 0.45
    end
    el.texture:SetVertexColor(vr * bright, vg * bright, vb * bright)
    if el.shade then
        if bright < 0.999 then
            el.shade:SetAlpha((1 - bright) * 0.65)
            el.shade:Show()
        else
            el.shade:Hide()
        end
    end
    local borderScale = 0.45 + 0.55 * bright
    local category = group.categoryBorder and r.category and CDM.categoryColors[r.category]
    if r.warn then
        setBorder(el, 1, 0.25, 0.2, 1)
    elseif r.trigger == "interrupt" then
        setBorder(el, GLOW_COLORS.interrupt[1], GLOW_COLORS.interrupt[2], GLOW_COLORS.interrupt[3], 1)
    elseif r.trigger == "execute" then
        setBorder(el, GLOW_COLORS.execute[1], GLOW_COLORS.execute[2], GLOW_COLORS.execute[3], 1)
    elseif r.trigger == "defensive" then
        setBorder(el, GLOW_COLORS.defensive[1], GLOW_COLORS.defensive[2], GLOW_COLORS.defensive[3], 1)
    elseif r.active then
        local c = group.activeColor
        setBorder(el, c[1], c[2], c[3], c[4] or 1)
    elseif category then
        setBorder(el, category[1], category[2], category[3], borderScale)
    else
        setBorder(el, group.borderColor[1], group.borderColor[2], group.borderColor[3], (group.borderColor[4] or 1) * borderScale)
    end
    el:SetAlpha(r.inactive and group.inactiveAlpha or (r.others and OTHERS_ALPHA or 1))
    local showSwipe = entryFlag(entry, group, "showSwipe")
    if showSwipe then
        el.cooldown:SetAlpha(r.gcd and 0.45 or 1)
        Suite.SetCooldown(el.cooldown, r.start, r.duration)
    else
        Suite.SetCooldown(el.cooldown, nil, nil)
        el.cooldown:Hide()
    end
    if showSwipe and onCooldown and r.start and r.duration and r.duration > 0 then
        local sr, sg, sb = sweepColor(group, entry, r)
        local half = max(4, (group.size - (el.pixelBorder and 2 or 4)) * 0.5)
        local s = sweeping[el] or {}
        s.start, s.duration, s.half, s.r, s.g, s.b = r.start, r.duration, half, sr, sg, sb
        sweeping[el] = s
        drawSweepEdge(el, s, now)
    else
        sweeping[el] = nil
        if el.cdEdge then el.cdEdge:Hide() end
    end
    el.count:SetText(group.showCount and r.count and r.count > 0 and r.count or "")
    if el.keybind then
        el.keybind:SetText(group.showKeybind and lookupKeybind(entry, r) or "")
    end
    el.spellName, el.entryRef = r.name, entry
    el.expiration = r.expiration
    local showTimer = entryFlag(entry, group, "showTimer")
    el.timer:SetText(showTimer and not r.gcd and remaining and Suite.FormatTime(remaining) or "")
    -- Timer colour: the buff colour while active, urgent red on warn, luminous gold-white in the
    -- last 3 s wake-up window, yellow at 10 s, else white.
    local tr, tg, tb = 1, 1, 1
    if group.timerColors and remaining then
        if r.active then
            tr, tg, tb = group.activeColor[1], group.activeColor[2], group.activeColor[3]
        elseif r.warn then
            tr, tg, tb = 1, 0.35, 0.25
        elseif remaining <= 3 then
            tr, tg, tb = 1, 0.92, 0.35
        elseif remaining <= 10 then
            tr, tg, tb = 1, 0.85, 0.2
        end
    end
    if el.timerShade ~= tr + tg * 2 + tb * 4 then
        el.timerShade = tr + tg * 2 + tb * 4
        el.timer:SetTextColor(tr, tg, tb)
    end
    Suite.SetGlow(el, r.glow, r.glowColor)
    if r.pop then triggerPop(el, r.icon, r.glowColor) end
end

local function drawBar(group, el, r, entry, now)
    el.icon.texture:SetTexture(r.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
    el.label:SetText(entry.label and entry.label ~= "" and entry.label or r.name or "")
    local color = entry.color or group.barColor
    if r.warn then color = { 1, 0.25, 0.2, 1 } end
    el.status:SetStatusBarColor(color[1], color[2], color[3], color[4] or 1)
    el:SetAlpha(r.inactive and group.inactiveAlpha or (r.others and OTHERS_ALPHA or 1))
    el.expiration, el.total = r.expiration, r.duration
    if r.expiration and r.duration and r.duration > 0 then
        el.status:SetValue(max(0, min(1, (r.expiration - now) / r.duration)))
        el.time:SetText(Suite.FormatTime(r.expiration - now))
        animating[el] = true
    else
        el.status:SetValue(r.inactive and 0 or 1)
        el.time:SetText(r.trigger == "missingDebuff" and L("Нет", "Missing")
            or (entry.kind == "cooldown" and r.ready and L("Готово", "Ready") or ""))
        animating[el] = nil
    end
    Suite.SetGlow(el.icon, r.glow, r.glowColor)
end

-- Grid placement: perRow elements per line, grow along the line, wrap to the next one.
-- `footprint`: number of entries the group shows in Edit Mode. A group with a saved spot keeps at least
-- that box, so the icons stay where they were placed: Edit Mode pins the top right corner, and a box
-- that shrank with the number of visible icons used to drag them to the right.
local function place(group, container, shownList, footprint)
    local isBars = group.kind == "bars"
    local w = isBars and group.barWidth or group.size
    local h = isBars and group.barHeight or group.size
    local gap = group.spacing
    local perRow = max(1, group.perRow)
    local grow, wrap = group.grow, group.wrap
    local centred = grow == "CENTER"     -- rows grow from the middle: every line is centred
    local horizontal = grow == "LEFT" or grow == "RIGHT" or centred
    local count = #shownList
    local lines = max(1, math.ceil(count / perRow))
    local along = min(max(count, 1), perRow)
    local width = horizontal and along * w + (along - 1) * gap or lines * w + (lines - 1) * gap
    local height = horizontal and lines * h + (lines - 1) * gap or along * h + (along - 1) * gap
    if footprint and footprint > count then
        local fullLines = math.ceil(footprint / perRow)
        local fullAlong = min(footprint, perRow)
        local fullWidth = horizontal and fullAlong * w + (fullAlong - 1) * gap or fullLines * w + (fullLines - 1) * gap
        local fullHeight = horizontal and fullLines * h + (fullLines - 1) * gap or fullAlong * h + (fullAlong - 1) * gap
        width, height = max(width, fullWidth), max(height, fullHeight)
    end
    container:SetWidth(max(width, 8))
    container:SetHeight(max(height, 8))
    for i, el in ipairs(shownList) do
        local pos, line = (i - 1) % perRow, floor((i - 1) / perRow)
        local x, y
        if horizontal then
            x = pos * (w + gap)
            y = line * (h + gap)
        else
            x = line * (w + gap)
            y = pos * (h + gap)
        end
        local anchor
        if centred then
            local onLine = line < lines - 1 and perRow or count - perRow * (lines - 1)
            x = x + (width - (onLine * w + (onLine - 1) * gap)) / 2
        end
        if horizontal then
            local fromLeft = grow ~= "LEFT"
            local fromTop = wrap ~= "UP"
            anchor = (fromTop and "TOP" or "BOTTOM") .. (fromLeft and "LEFT" or "RIGHT")
            x = fromLeft and x or -x
            y = fromTop and -y or y
        else
            local fromTop = grow == "DOWN"
            local fromLeft = wrap ~= "LEFT"
            anchor = (fromTop and "TOP" or "BOTTOM") .. (fromLeft and "LEFT" or "RIGHT")
            x = fromLeft and x or -x
            y = fromTop and -y or y
        end
        local doSlide = group.animateMove ~= false and not editing and not el.emptySlot and el:IsShown()
            and el.placedAnchor == anchor and el.placedX ~= nil
            and (math.abs(el.placedX - x) > 0.5 or math.abs(el.placedY - y) > 0.5)
        if doSlide then
            local sx = el.curX ~= nil and el.curX or el.placedX
            local sy = el.curY ~= nil and el.curY or el.placedY
            local baseLevel = (container:GetFrameLevel() or 1) + 1
            if i < (el.placedIndex or i) then
                el:SetFrameLevel(baseLevel + 11)
            else
                el:SetFrameLevel(baseLevel)
            end
            sliding[el] = { elapsed = 0, container = container, anchor = anchor, sx = sx, sy = sy, tx = x, ty = y, baseLevel = baseLevel }
            el.placedAnchor, el.placedX, el.placedY, el.placedIndex = anchor, x, y, i
        else
            sliding[el] = nil
            el:ClearAllPoints()
            el:SetPoint(anchor, container, anchor, x, y)
            el.placedAnchor, el.placedX, el.placedY, el.curX, el.curY, el.placedIndex = anchor, x, y, x, y, i
            el:Show()
        end
    end
end

local hasTimers = false
local testing, testStart = false, 0

-- Test mode: every entry of the current spec runs a fake loop (ready -> active -> cooldown), so the
-- whole layout can be judged and dragged without waiting for real cooldowns. The cycle is derived
-- from the moment the test started, so the spiral gets the same start on every redraw.
local function fakeState(group, entry, r, index, now)
    local period = 14 + (index % 4) * 4
    local shifted = now - testStart + index * 3.7
    local cycleStart = now - shifted % period
    local t = now - cycleStart
    r.show, r.inactive, r.desaturate, r.tint, r.warn, r.active, r.glow = true, false, false, nil, false, false, false
    r.glowColor, r.urgent, r.trigger, r.pop = nil, false, nil, false
    r.others = false
    r.start, r.duration, r.expiration, r.ready = nil, nil, nil, true
    local kind = entry.kind
    if kind == "cooldown" or kind == "icd" then
        local activeFor = (kind == "cooldown" and index % 3 == 0 and group.showActive) and 4 or 0
        if t < 3 then
            r.glow = index % 4 == 1
            if r.glow then r.glowColor = GLOW_COLORS.proc end
        elseif t < 3 + activeFor then
            r.active = true
            r.start, r.duration, r.expiration = cycleStart + 3, activeFor, cycleStart + 3 + activeFor
        else
            r.ready, r.desaturate = false, group.desaturate
            r.start, r.duration, r.expiration = cycleStart + 3, period - 3, cycleStart + period
        end
    elseif kind ~= "missing" then
        r.start, r.duration, r.expiration = cycleStart, period, cycleStart + period
        r.warn = kind == "debuff" and period - t <= 3
    end
end

local function bySortKey(a, b) return a.sortKey < b.sortKey end

local function saveSpot(container)
    local entry = container.editEntry
    if not entry or not entry.config then return end
    local right, top = container:GetRight(), container:GetTop()
    if not right or not top then return end
    local ratio = container:GetEffectiveScale() / UIParent:GetEffectiveScale()
    entry.config.position = { right * ratio - UIParent:GetRight(), top * ratio - UIParent:GetTop() }
    container.defaultSpot = nil
    if ui.RefreshEditLayout then ui.RefreshEditLayout() end
end

local function drawGroup(group, now)
    local container = getContainer(group)
    local unlocked = testing and not editing
    -- Unlocked in test mode: the group is dragged by itself, like in Edit Mode.
    if container.unlocked ~= unlocked then
        container.unlocked = unlocked
        container:EnableMouse(unlocked)
        if unlocked and not container.dragScripts then
            container.dragScripts = true
            container:RegisterForDrag("LeftButton")
            container:SetScript("OnDragStart", function(self)
                if testing and not InCombatLockdown() then
                    self.dragging = true
                    self:StartMoving()
                end
            end)
            container:SetScript("OnDragStop", function(self)
                if not self.dragging then return end
                self.dragging = nil
                self:StopMovingOrSizing()
                saveSpot(self)
            end)
        end
    end
    local forced = editing or testing or (previewing and (not focusGroup or focusGroup == group.id))
    if (editing or testing) and not group.enabled then forced = false end
    if not forced and not loadAllowed(group) then
        container:Hide()
        for _, el in ipairs(container.elements) do
            animating[el] = nil
            sliding[el] = nil
            pressing[el] = nil
            if el.popFrame then popping[el] = nil; el.popFrame:Hide() end
            if el.pressFlash then el.pressFlash:Hide() end
            sweeping[el] = nil
            if el.cdEdge then el.cdEdge:Hide() end
        end
        return
    end
    container:SetAlpha((inCombat or forced) and group.alpha or (group.oocAlpha or 1))
    local shownList, used, activeCount = {}, 0, 0
    local results = container.results
    local useStack = (group.stackCooldowns or group.sort == "priority") and group.layout ~= "fixed"
    local roleSort = autoAdapt and group.sort == "role" and group.layout ~= "fixed"
    local sorted = useStack or roleSort
    local order = roleSort and (ROLE_ORDER[CDM.Role() or "MELEE"] or ROLE_ORDER.MELEE)
    for index, entry in ipairs(group.items) do
        local activeSpec = entryActive(entry)
        if activeSpec then activeCount = activeCount + 1 end
        local r = results[index] or {}
        results[index] = r
        evaluate(group, entry, r, now)
        r.category = (sorted or group.categoryBorder) and entry.kind == "cooldown" and categoryOf(entry) or nil
        -- Edit and test modes fill in only what belongs to the current spec; test mode also skips unlearned spells.
        if forced and not r.show and activeSpec and not entry.disabled
            and (not testing or entry.kind ~= "cooldown" or r.name ~= nil) then
            local name, icon = Suite.SpellInfo(spellList(entry.spell)[1])
            r.show, r.inactive, r.name = true, true, r.name or name or CDM.kindNames[entry.kind]
            r.icon = r.icon or icon
        end
        if testing then
            if r.show then fakeState(group, entry, r, index, now) end
        elseif r.show then
            local alertGlow, alertColor, pop = alerts(group, entry, r, now)
            if alertGlow then
                r.glow = true
                if not r.glowColor then r.glowColor = alertColor end
            end
            r.pop = pop
        else
            alerts(group, entry, r, now)
        end
        local el = element(container, group, index)
        if useStack then
            if r.trigger == "interrupt" then
                el.sortKey = 100 + index * 0.001
            elseif r.trigger == "execute" then
                el.sortKey = 150 + index * 0.001
            elseif r.trigger == "defensive" then
                el.sortKey = 200 + index * 0.001
            elseif r.trigger == "proc" or r.trigger == "aura" then
                el.sortKey = 300 + index * 0.001
            elseif r.warn or entry.kind == "missing" then
                el.sortKey = 400 + index * 0.001
            elseif r.urgent then
                el.sortKey = 500 + index * 0.001
            elseif not r.inactive and (r.ready or r.active or r.gcd) then
                el.sortKey = 10000 + ((order and (order[r.category or ""] or UNCATEGORISED_RANK)) or 0) * 100 + index
            elseif not r.inactive then
                local rem = r.expiration and (r.expiration - now) or 9999
                el.sortKey = 20000 + min(max(0, rem), 9999) * 10 + index * 0.001
            else
                el.sortKey = 200000 + index
            end
        else
            el.sortKey = ((order and (order[r.category or ""] or UNCATEGORISED_RANK)) or 0) * 1000 + index
        end
        if el.styledFor ~= group or el.styleStamp ~= group.styleStamp then
            styleElement(group, el)
            el.styledFor, el.styleStamp = group, group.styleStamp
        end
        el.emptySlot = nil
        if r.show then
            used = used + 1
            if group.kind == "bars" then drawBar(group, el, r, entry, now) else drawIcon(group, el, r, entry, now) end
            if r.expiration then hasTimers = true end
            shownList[#shownList + 1] = el
        elseif group.layout == "fixed" and group.kind == "icons" then
            -- fixed slots keep an empty cell: placed like the others, hidden after placement
            el.emptySlot = true
            shownList[#shownList + 1] = el
            animating[el] = nil
            sliding[el] = nil
            pressing[el] = nil
            if popping[el] then popping[el] = nil; if el.popFrame then el.popFrame:Hide() end end
            if el.pressFlash then el.pressFlash:Hide() end
            sweeping[el] = nil
            if el.cdEdge then el.cdEdge:Hide() end
            Suite.SetGlow(el, false)
        else
            el:Hide()
            animating[el] = nil
            sliding[el] = nil
            pressing[el] = nil
            if popping[el] then popping[el] = nil; if el.popFrame then el.popFrame:Hide() end end
            if el.pressFlash then el.pressFlash:Hide() end
            sweeping[el] = nil
            if el.cdEdge then el.cdEdge:Hide() end
            if el.kind == "icon" then Suite.SetGlow(el, false) else Suite.SetGlow(el.icon, false) end
        end
    end
    for index = #group.items + 1, #container.elements do
        local el = container.elements[index]
        el:Hide()
        animating[el] = nil
        sliding[el] = nil
        pressing[el] = nil
        if popping[el] then popping[el] = nil; if el.popFrame then el.popFrame:Hide() end end
        if el.pressFlash then el.pressFlash:Hide() end
        sweeping[el] = nil
        if el.cdEdge then el.cdEdge:Hide() end
        if el.kind == "icon" then Suite.SetGlow(el, false) elseif el.icon then Suite.SetGlow(el.icon, false) end
    end
    if sorted then table.sort(shownList, bySortKey) end
    local edit = container.editEntry
    local pinned = not editing and edit and ((edit.config and type(edit.config.position) == "table") or edit.dockParent ~= nil)
    place(group, container, shownList, pinned and activeCount or nil)
    for _, el in ipairs(shownList) do
        if el.emptySlot then el:Hide() end
    end
    Suite.Shown(container.placeholder, (editing and used == 0) or unlocked)
    if used == 0 and (editing or testing) then
        container:SetWidth(group.kind == "bars" and group.barWidth or group.size)
        container:SetHeight(group.kind == "bars" and group.barHeight or group.size)
    end
    container:Show()
end

local driver = CreateFrame("Frame")

-- Default layout for groups the user never moved in Edit Mode: icon groups in one centred column
-- under the screen centre (in list order, each below the previous one by its real height), bar
-- groups in a column to the left. Moved groups keep their saved spot.
local DEFAULT_TOP, DEFAULT_GAP, BAR_COLUMN_X = -110, 8, -230
local function hasSavedSpot(container)
    local entry = container.editEntry
    return entry and ((entry.config and type(entry.config.position) == "table") or entry.dockParent ~= nil)
end

local function placeDefaults()
    -- tracker containers are plain frames: placing them is allowed in combat too
    local iconY, barY = DEFAULT_TOP, DEFAULT_TOP
    for _, group in ipairs(groupList(live())) do
        local container = containers[group.id]
        if container and group.enabled then
            local height = container:GetHeight() or 40
            local bars = group.kind == "bars"
            local x, y = bars and BAR_COLUMN_X or 0, bars and barY or iconY
            if bars then barY = barY - height - DEFAULT_GAP else iconY = iconY - height - DEFAULT_GAP end
            if not hasSavedSpot(container) and not (container.editEntry and container.editEntry.moving) then
                local spot = (bars and "TOPRIGHT" or "TOP") .. ":" .. x .. ":" .. y
                if container.defaultSpot ~= spot then
                    container.defaultSpot = spot
                    container:ClearAllPoints()
                    if bars then
                        container:SetPoint("TOPRIGHT", UIParent, "CENTER", x, y)
                    else
                        container:SetPoint("TOP", UIParent, "CENTER", x, y)
                    end
                end
            elseif hasSavedSpot(container) then
                container.defaultSpot = nil
            end
        end
    end
end
CDM.PlaceDefaults = placeDefaults

local function drawAll()
    if not ui.IsModuleEnabled or not ui.IsModuleEnabled("cooldowns") then
        for _, container in pairs(containers) do container:Hide() end
        return
    end
    local now = GetTime()
    hasTimers, needPoll = testing, false
    local active = {}
    for _, group in ipairs(groupList(live())) do
        active[group.id] = true
        drawGroup(group, now)
    end
    for id, container in pairs(containers) do
        if not active[id] then
            container:Hide()
            if container.editEntry then container.editEntry.removed = true end
        end
    end
    placeDefaults()
    dirty = false
    if ui.RefreshEditLayout and editing then ui.RefreshEditLayout() end
end

-- Smooth bars every frame (only animated ones); text and alerts at 10 Hz.
driver:SetScript("OnUpdate", function(_, elapsed)
    elapsedSinceDraw = elapsedSinceDraw + elapsed
    tickElapsed = tickElapsed + elapsed
    if next(animating) then
        local now = GetTime()
        for el in pairs(animating) do
            if el.expiration and el.total and el.total > 0 and el:IsVisible() then
                el.status:SetValue(max(0, min(1, (el.expiration - now) / el.total)))
            end
        end
    end
    if next(sweeping) then
        local now = GetTime()
        for el, s in pairs(sweeping) do
            if not drawSweepEdge(el, s, now) then sweeping[el] = nil end
        end
    end
    if next(popping) then
        for el, p in pairs(popping) do
            p.elapsed = p.elapsed + elapsed
            local t = p.elapsed / POP_DURATION
            if t >= 1 or not el:IsVisible() then
                if el.popFrame then el.popFrame:Hide() end
                popping[el] = nil
            else
                local k = t < 0.3 and (t / 0.3) or (1 - (t - 0.3) / 0.7)
                local lift = t < 0.3 and k or (k * k)
                local size = p.base * (1 + 0.24 * lift)
                el.popFrame:SetWidth(size)
                el.popFrame:SetHeight(size)
                el.popFrame.icon:SetAlpha((1 - t) * 0.85)
                el.popFrame.flash:SetAlpha((1 - t) * (1 - t) * 0.9)
            end
        end
    end
    if next(sliding) then
        for el, s in pairs(sliding) do
            s.elapsed = s.elapsed + elapsed
            local t = s.elapsed / SLIDE_DURATION
            if t >= 1 or not el:IsShown() then
                el:ClearAllPoints()
                el:SetPoint(s.anchor, s.container, s.anchor, s.tx, s.ty)
                el:SetFrameLevel(s.baseLevel)
                el.curX, el.curY = s.tx, s.ty
                sliding[el] = nil
            else
                local inv = 1 - t
                local ease = 1 - inv * inv * inv
                local cx = s.sx + (s.tx - s.sx) * ease
                local cy = s.sy + (s.ty - s.sy) * ease
                el:ClearAllPoints()
                el:SetPoint(s.anchor, s.container, s.anchor, cx, cy)
                el.curX, el.curY = cx, cy
            end
        end
    end
    if next(pressing) then
        for el, p in pairs(pressing) do
            p.elapsed = p.elapsed + elapsed
            local t = p.elapsed / PRESS_DURATION
            if t >= 1 or not el:IsVisible() then
                if el.texture then
                    el.texture:ClearAllPoints()
                    el.texture:SetPoint("TOPLEFT", p.inset, -p.inset)
                    el.texture:SetPoint("BOTTOMRIGHT", -p.inset, p.inset)
                end
                if el.pressFlash then el.pressFlash:Hide() end
                pressing[el] = nil
            else
                local push = math.sin(t * math.pi)
                local inset = p.inset + 3 * push
                if el.texture then
                    el.texture:ClearAllPoints()
                    el.texture:SetPoint("TOPLEFT", inset, -inset)
                    el.texture:SetPoint("BOTTOMRIGHT", -inset, inset)
                end
                if el.pressFlash then
                    el.pressFlash:SetVertexColor(1, 0.95, 0.8, (1 - t) * 0.45)
                end
            end
        end
    end
    if dirty and elapsedSinceDraw >= 0.05 then
        elapsedSinceDraw = 0
        tickElapsed = 0
        drawAll()
    elseif (hasTimers and tickElapsed >= 0.1) or (needPoll and tickElapsed >= 0.25) then
        tickElapsed = 0
        elapsedSinceDraw = 0
        drawAll()
    end
end)

-- Called after edits: the next redraw reads the settings in full (the builder repairs the edit).
function CDM.Refresh()
    CDM.ForgetSettings()
    dirty = true
end

-- Restyle every element (geometry or font changed), then redraw.
function CDM.Rebuild()
    for _, group in ipairs(CDM.Groups()) do group.styleStamp = (group.styleStamp or 0) + 1 end
    for k in pairs(parsedCache) do parsedCache[k] = nil end
    for _, container in pairs(containers) do
        local group = CDM.Group(container.groupId)
        if group and container.editEntry then container.editEntry.label = group.name end
    end
    dirty = true
    drawAll()
end
CDM.Apply = CDM.Rebuild

function CDM.SetPreview(on, groupId)
    previewing, focusGroup = on and true or false, groupId
    dirty = true
end

function CDM.SetEdit(on)
    editing = on and true or false
    dirty = true
    CDM.Rebuild()
end

---------------------------------------------------------------------------------------------------
-- Display mode switcher: a small button (left click: next mode, right click: automatic).
---------------------------------------------------------------------------------------------------
local modeButton

local function refreshModeButton()
    local db = data()
    local enabled = ui.IsModuleEnabled and ui.IsModuleEnabled("cooldowns")
    if not (enabled and (db.modeButton or testing)) then
        if modeButton then modeButton:Hide() end
        return
    end
    if not modeButton then
        modeButton = CreateFrame("Button", "ForeverStockUICDMMode", UIParent)
        modeButton:SetWidth(96)
        modeButton:SetHeight(16)
        modeButton:SetPoint("BOTTOM", UIParent, "CENTER", 0, -104)
        modeButton:SetBackdrop({ bgFile = Suite.art.white, edgeFile = Suite.art.white, edgeSize = 1 })
        modeButton:SetBackdropColor(0, 0, 0, 0.55)
        modeButton:SetBackdropBorderColor(0, 0, 0, 0.9)
        modeButton.text = modeButton:CreateFontString(nil, "OVERLAY")
        modeButton.text:SetFont(Suite.art.font, 10, "OUTLINE")
        modeButton.text:SetPoint("CENTER", 0, 0)
        modeButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        modeButton:SetAlpha(0.55)
        modeButton:SetScript("OnClick", function(_, mouse)
            if testing then
                CDM.SetTest(false)
            elseif mouse == "RightButton" then
                CDM.SetMode("auto")
            else
                CDM.NextMode()
            end
        end)
        modeButton:SetScript("OnEnter", function(self)
            self:SetAlpha(1)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine("Cooldown Manager")
            if testing then
                GameTooltip:AddLine(L("Идёт тест: группы можно перетаскивать мышью. Клик — закончить.",
                    "Test is running: drag the groups with the mouse. Click to finish."), 1, 1, 1, true)
            else
                GameTooltip:AddLine(L("Режим показа панелей. ЛКМ — следующий режим, ПКМ — авто по типу зоны.",
                    "Display mode of the panels. Left click: next mode, right click: automatic by zone."), 1, 1, 1, true)
            end
            GameTooltip:Show()
        end)
        modeButton:SetScript("OnLeave", function(self)
            self:SetAlpha(0.55)
            GameTooltip:Hide()
        end)
        if ui.RegisterEditFrame then
            ui.RegisterEditFrame(modeButton, L("Cooldown Manager: режим", "Cooldown Manager: mode"), "cooldowns")
        end
    end
    if testing then
        modeButton.text:SetText(L("ТЕСТ — закончить", "TEST - finish"))
        modeButton.text:SetTextColor(1, 0.82, 0.2)
    else
        local name = CDM.modeNames[modeNow()] or modeNow()
        modeButton.text:SetText(db.mode == "auto" and (CDM.modeNames.auto .. ": " .. name) or name)
        modeButton.text:SetTextColor(0.9, 0.86, 0.75)
    end
    modeButton:Show()
end

-- Re-reads the mode (zone or setting changed). Tracker frames are not protected, so the switch is
-- safe in combat too and needs no queue.
function CDM.UpdateMode()
    local mode = CDM.ActiveMode()
    if mode ~= currentMode then
        currentMode = mode
        dirty = true
        ui.Fire("CooldownManagerMode", mode)
    end
    refreshModeButton()
end

function CDM.SetMode(mode)
    if mode ~= "auto" and not MODE_RULES[mode or ""] then return false end
    data().mode = mode
    CDM.UpdateMode()
    return true
end

function CDM.NextMode()
    local current = data().mode
    local list = { "auto" }
    for _, entry in ipairs(CDM.modes) do list[#list + 1] = entry[1] end
    for index, mode in ipairs(list) do
        if mode == current then return CDM.SetMode(list[index % #list + 1]) end
    end
    return CDM.SetMode("auto")
end

---------------------------------------------------------------------------------------------------
-- Test mode, role and per-spec layout
---------------------------------------------------------------------------------------------------
function CDM.SetTest(on)
    on = on and true or false
    if on == testing then return end
    testing, testStart = on, GetTime()
    refreshModeButton()
    ui.Fire("CooldownManagerTest", on)
    CDM.Rebuild()
end
function CDM.IsTesting() return testing end

-- Settings of the module itself changed (auto-adaptation, role, mode, mode button).
function CDM.SettingsChanged()
    currentRole = resolveRole()
    CDM.UpdateMode()
    CDM.Rebuild()
end

-- Positions per spec: the spots of the groups saved in Edit Mode are remembered under the spec key
-- when the spec is left and put back when it returns. A spec seen for the first time keeps the
-- layout that is on screen.
local lastSpecKey
local function saveSpots(key)
    if not key then return end
    local spots = {}
    for id, container in pairs(containers) do
        local entry = container.editEntry
        local position = entry and entry.config and entry.config.position
        if type(position) == "table" and CDM.Group(id) then spots[id] = { position[1], position[2] } end
    end
    data().specSpots[key] = spots
end
local function loadSpots(key)
    local spots = data().specSpots[key]
    if type(spots) ~= "table" then return end
    for id, container in pairs(containers) do
        local entry = container.editEntry
        if entry and entry.config then
            local spot = spots[id]
            entry.config.position = type(spot) == "table" and { spot[1], spot[2] } or nil
            container.defaultSpot = nil
        end
    end
    if ui.RefreshEditLayout then ui.RefreshEditLayout() end
end

local function specChanged()
    local previous = lastSpecKey
    refreshSpec()
    local key = specKey()
    if previous and previous ~= key and autoAdapt then
        saveSpots(previous)
        loadSpots(key)
    end
    lastSpecKey = key
end

-- Factory layout of the current spec: its entries (default and the user's own) are replaced by the
-- default set, the saved positions of the spec are dropped and the groups return to the default stack.
-- Entries of other specs and the user's own groups stay. Returns groups and entries added.
function CDM.ResetSpec()
    local db = data()
    local class, tree = specNow()
    if tree and tree > 0 then
        for _, group in pairs(db.groups) do
            for index = #group.items, 1, -1 do
                local entry = group.items[index]
                if entry.class == class and (entry.spec or 0) == tree then table.remove(group.items, index) end
            end
        end
    end
    db.specSpots[specKey()] = nil
    for _, container in pairs(containers) do
        local entry = container.editEntry
        if entry and entry.config then entry.config.position = nil end
        container.defaultSpot = nil
    end
    for _, group in pairs(db.groups) do
        if group.preset == "essential" or group.preset == "utility" then group.sort = "role" end
    end
    local addedGroups, addedItems = CDM.RestoreDefaults("missing")
    if ui.RefreshEditLayout then ui.RefreshEditLayout() end
    return addedGroups, addedItems
end

---------------------------------------------------------------------------------------------------
-- Options hooks
---------------------------------------------------------------------------------------------------
CDM.selectedGroup = nil
function CDM.OpenGroup(id)
    CDM.selectedGroup = id
    ui.Fire("CooldownManagerSelect", id)
    if ui.OpenOptions then ui.OpenOptions("cooldowns") end
end

---------------------------------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------------------------------
local events = CreateFrame("Frame")
local watched = { player = true, target = true, focus = true, pet = true }
local cleuNeeded = false

local function refreshCombatLog()
    cleuNeeded = false
    for _, group in ipairs(CDM.Groups()) do
        if group.enabled and group.executeAlert ~= false then cleuNeeded = true end
        for _, entry in ipairs(group.items) do
            if entry.kind == "icd" or entry.kind == "summon" then cleuNeeded = true end
        end
    end
    if cleuNeeded then
        events:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
    else
        events:UnregisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
    end
end
CDM.RefreshCombatLog = refreshCombatLog

local icdEvents = { SPELL_AURA_APPLIED = true, SPELL_AURA_REFRESH = true, SPELL_ENERGIZE = true,
    SPELL_DAMAGE = true, SPELL_HEAL = true, SPELL_CAST_SUCCESS = true, SPELL_SUMMON = true }

local function onCombatLog(_, event, sourceGUID, _, _, _, _, _, spellId, spellName, _, amount, _, _, _, _, _, critical)
    if not icdEvents[event] then return end
    if event == "SPELL_DAMAGE" and sourceGUID == playerGUID and amount and amount > 0 and not critical then
        recordDamage(spellName, amount)
    end
    if sourceGUID ~= playerGUID then
        -- the pet's summons and procs count as ours too
        if not (UnitGUID("pet") and sourceGUID == UnitGUID("pet")) then return end
    end
    local now = GetTime()
    local db = live()
    local groups = db.groups
    for _, groupId in ipairs(db.order) do
        local group = groups[groupId]
        for _, entry in ipairs(group and group.items or {}) do
            local kind = entry.kind
            if (kind == "icd" and event ~= "SPELL_SUMMON") or (kind == "summon" and event == "SPELL_SUMMON") then
                for _, spell in ipairs(spellList(entry.spell)) do
                    if spell == spellId or spell == spellName or Suite.SpellInfo(spell) == spellName then
                        if kind == "icd" then
                            local started = icdStarts[entry]
                            if not started or started + (entry.duration or 0) <= now then
                                icdStarts[entry] = now
                                dirty = true
                            end
                        else
                            summonStarts[entry] = now
                            dirty = true
                        end
                    end
                end
            end
        end
    end
end

for _, event in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "SPELL_UPDATE_COOLDOWN", "SPELL_UPDATE_USABLE",
    "BAG_UPDATE_COOLDOWN", "UNIT_AURA", "PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED", "UNIT_INVENTORY_CHANGED",
    "PLAYER_TOTEM_UPDATE", "UPDATE_SHAPESHIFT_FORM", "UPDATE_SHAPESHIFT_FORMS", "PLAYER_REGEN_DISABLED",
    "PLAYER_REGEN_ENABLED", "PARTY_MEMBERS_CHANGED", "RAID_ROSTER_UPDATE", "ZONE_CHANGED_NEW_AREA",
    "UNIT_PET", "BAG_UPDATE", "ACTIONBAR_UPDATE_COOLDOWN", "PLAYER_LOGOUT",
    "UNIT_HEALTH", "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED",
    "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_DELAYED", "UNIT_SPELLCAST_CHANNEL_START",
    "UNIT_SPELLCAST_CHANNEL_STOP", "UNIT_SPELLCAST_INTERRUPTIBLE", "UNIT_SPELLCAST_NOT_INTERRUPTIBLE",
    "UNIT_SPELLCAST_SENT", "UPDATE_BINDINGS", "ACTIONBAR_SLOT_CHANGED", "UPDATE_BONUS_ACTIONBAR",
    "PLAYER_EQUIPMENT_CHANGED" }) do
    events:RegisterEvent(event)
end
events:SetScript("OnEvent", function(_, event, ...)
    if event == "COMBAT_LOG_EVENT_UNFILTERED" then
        onCombatLog(...)
        return
    end
    if event == "UNIT_SPELLCAST_SENT" then
        local unit, spellName = ...
        if unit == "player" and spellName then triggerPressForSpell(spellName) end
        return
    elseif event == "UPDATE_BINDINGS" or event == "ACTIONBAR_SLOT_CHANGED" or event == "UPDATE_BONUS_ACTIONBAR" then
        keybindDirty = true
    elseif event == "PLAYER_EQUIPMENT_CHANGED" then
        tooltipCacheStamp = tooltipCacheStamp + 1
    elseif event == "UNIT_HEALTH" then
        local unit = ...
        if unit ~= "player" and unit ~= "target" then return end
    elseif event:sub(1, 14) == "UNIT_SPELLCAST" then
        if ... ~= "target" then return end
    elseif event == "UNIT_AURA" then
        local unit = ...
        if not watched[unit] then return end
        auraDirty[unit] = true
    elseif event == "PLAYER_TARGET_CHANGED" then
        auraDirty.target = true
    elseif event == "PLAYER_FOCUS_CHANGED" then
        auraDirty.focus = true
    elseif event == "UNIT_PET" then
        auraDirty.pet = true
    elseif event == "PLAYER_REGEN_DISABLED" then
        inCombat = true
        if testing then CDM.SetTest(false) end      -- real cooldowns matter now
    elseif event == "PLAYER_REGEN_ENABLED" then
        inCombat = false
    elseif event == "PLAYER_LOGIN" then
        refreshSpec()
        lastSpecKey = specKey()
        playerGUID = UnitGUID("player")
        inCombat = InCombatLockdown() and true or false
        refreshCombatLog()
        CDM.Rebuild()
        loadSpots(lastSpecKey)
        CDM.UpdateMode()
    elseif event == "PLAYER_ENTERING_WORLD" then
        playerGUID = UnitGUID("player")
        keybindDirty = true
        for unit in pairs(watched) do auraDirty[unit] = true end
        if Suite.ready then CDM.UpdateMode() end
    elseif event == "ZONE_CHANGED_NEW_AREA" then
        if Suite.ready then CDM.UpdateMode() end
    elseif event == "UPDATE_SHAPESHIFT_FORM" then
        -- bear form and Frost Presence change the role (and with it the order inside the groups)
        if Suite.ready then currentRole = resolveRole() end
    elseif event == "PLAYER_LOGOUT" then
        if Suite.ready and autoAdapt then saveSpots(lastSpecKey) end
        return
    end
    dirty = true
end)

ui.RegisterCallback("SuiteProfileChanged", function()
    refreshCombatLog()
    CDM.selectedGroup = nil
    refreshSpec()
    lastSpecKey = specKey()
    currentMode = nil
    CDM.UpdateMode()
    CDM.Rebuild()
end, "CooldownManagerProfile")
ui.RegisterCallback("SuiteSpellsChanged", function() dirty = true end, "CooldownManagerSpells")
-- Talents or the talent group changed: new tree, new role, new set of entries and positions. The
-- client does not allow that in combat, and the tracker frames are not protected anyway.
ui.RegisterCallback("SuiteTalentsChanged", function()
    specChanged()
    CDM.Rebuild()
end, "CooldownManagerTalents")

-- Edit Mode: show every group with placeholders while the editor is open.
if ForeverStockUIEditMode then
    ForeverStockUIEditMode:HookScript("OnShow", function()
        editing = true
        CDM.Rebuild()
    end)
    ForeverStockUIEditMode:HookScript("OnHide", function()
        editing = false
        CDM.Rebuild()
    end)
end

SLASH_FOREVERUICDM1 = "/fcdm"
-- /fcdm            options
-- /fcdm test       test mode on / off
-- /fcdm mode X     auto, full, combat, raid, dungeon, pvp, minimal (no X: next mode)
SlashCmdList.FOREVERUICDM = function(text)
    local command, argument = (text or ""):lower():match("^%s*(%S*)%s*(%S*)")
    if command == "test" then
        CDM.SetTest(not testing)
    elseif command == "mode" then
        if argument == "" then
            CDM.NextMode()
        elseif not CDM.SetMode(argument) then
            ui.Print("Cooldown Manager: auto, full, combat, raid, dungeon, pvp, minimal")
            return
        end
        ui.Print("Cooldown Manager: " .. data().mode .. " -> " .. modeNow())
    else
        ui.OpenOptions("cooldowns")
    end
end
