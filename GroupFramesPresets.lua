-- ForeverUI own group frames: class presets, buff families and the start of the aura lists (docs/GroupFrames.md §8,
-- §9, §14.29-30). Every spell is matched by name (GetSpellInfo of the id), so one id covers every rank. Roles are never
-- worked out: a preset is chosen by class, and an entry with `spec` (talent tree in the order of the talent tabs) is
-- active only while that tree has the most points (GF.Auras.Rebuild). The lists live in the "raid" part of the profile:
-- gfIndications, gfBuffList, gfBossList. Several characters (classes) can share one profile: every preset entry
-- carries its `class` and works only for that class (entries the user adds have none and work for all); the preset
-- version (gfListsV) and what a preset ever offered (gfPresetSeen) are kept per class, so an upgrade never brings
-- back what the user removed. gfBossSeen does the same for the boss ids.
local _, ui = ...
local GF = ui.GroupFrames

local P = {}
GF.Presets = P
P.DEFENSIVES = {
    33206, 47788, 1022, 6940, 642, 498,     -- Pain Suppression, Guardian Spirit, Hand of Protection, Hand of Sacrifice, Divine Shield, Divine Protection
    871, 12975, 48792, 48707, 55233,        -- Shield Wall, Last Stand, Icebound Fortitude, Anti-Magic Shell, Vampiric Blood
    61336, 22812, 5277, 31224, 45438, 19263, -- Survival Instincts, Barkskin, Evasion, Cloak of Shadows, Ice Block, Deterrence
}
P.SHARED_BUFFS = {}
for _, id in ipairs(P.DEFENSIVES) do P.SHARED_BUFFS[#P.SHARED_BUFFS + 1] = id end
for _, id in ipairs({ 10060, 29166, 64901, 31821, 1044, 6346 }) do -- Power Infusion, Innervate, Hymn of Hope, Aura Mastery, Hand of Freedom, Fear Ward
    P.SHARED_BUFFS[#P.SHARED_BUFFS + 1] = id
end
-- 1: phase 3 start lists. 2 (2026-12-10): full class presets with talent trees. 3 (2026-12-11): unified stack.
P.VERSION = 3
-- Fixed walking orders (pairs has none): the first family of a spell wins, the first class of a spell wins.
P.FAMILY_ORDER = { "intellect", "spirit", "fortitude", "shadow", "wild", "thorns", "kings", "attack", "wisdom",
    "stamina", "strength" }
P.CLASS_ORDER = { "PRIEST", "DRUID", "PALADIN", "SHAMAN", "MAGE", "WARLOCK", "WARRIOR", "DEATHKNIGHT", "HUNTER",
    "ROGUE" }

-- Families: buffs the game does not stack count as one. mana = only checked on classes with mana;
-- combatOff = by default only checked out of combat.
P.families = {
    intellect = { ids = { 1459, 23028, 61024, 61316, 54424 }, mana = true },        -- Arcane/Dalaran Intellect, Fel Intelligence
    spirit = { ids = { 14752, 27681, 54424 }, mana = true },                          -- Divine Spirit, Prayer of Spirit, Fel Intelligence
    fortitude = { ids = { 1243, 21562 } },                                            -- Power Word / Prayer of Fortitude
    shadow = { ids = { 976, 27683 }, combatOff = true },                              -- Shadow Protection
    wild = { ids = { 1126, 21849 } },                                                 -- Mark / Gift of the Wild
    thorns = { ids = { 467 }, combatOff = true },                                     -- Thorns
    kings = { ids = { 20217, 25898 } },                                               -- Blessing of Kings, Greater
    attack = { ids = { 19740, 25782, 6673 } },                                        -- Blessing of Might, Greater, Battle Shout
    wisdom = { ids = { 19742, 25894, 5677 }, mana = true },                           -- Blessing of Wisdom, Greater, Mana Spring
    stamina = { ids = { 469, 6307 } },                                                -- Commanding Shout, Blood Pact
    strength = { ids = { 57330, 8076 }, combatOff = true },                           -- Horn of Winter, Strength of Earth
}
-- What each class gives (missing entries of the buff stack). A paladin gives one blessing per player: only Kings is
-- on by default, Might and Wisdom are in the list switched off. Thorns is mostly cast on tanks: off.
P.classBuffs = {
    MAGE = { { "intellect" } },
    PRIEST = { { "fortitude" }, { "spirit" }, { "shadow" } },
    DRUID = { { "wild" }, { "thorns", off = true } },
    PALADIN = { { "kings" }, { "attack", off = true }, { "wisdom", off = true } },
    WARRIOR = { { "attack" }, { "stamina", off = true } },
    DEATHKNIGHT = { { "strength" } },
}

-- Indications of each class (docs §9, §14.30). spec: the talent tree the spell comes from (1-3, the order of the
-- talent tabs); without it the entry is active in every tree. mine = only my casts. harmful = a debuff;
-- glow = false keeps a debuff from glowing. Only ids known for sure on 3.3.5.
local function e(spell, name, extra)
    local entry = { spell = tostring(spell), name = name, mine = false, harmful = false, enabled = true }
    for k, v in pairs(extra or {}) do entry[k] = v end
    return entry
end
local MINE = { mine = true }
P.classes = {
    PRIEST = {           -- 1 Discipline, 2 Holy, 3 Shadow
        e(139, "Renew", MINE),
        e(33076, "Prayer of Mending"),
        e(33206, "Pain Suppression", { spec = 1, def = true }),
        e(47753, "Divine Aegis", { mine = true, spec = 1 }),
        e(47930, "Grace", { mine = true, spec = 1 }),
        e(47788, "Guardian Spirit", { spec = 2, def = true }),
    },
    DRUID = {            -- 1 Balance, 2 Feral, 3 Restoration
        e(774, "Rejuvenation", MINE),
        e(8936, "Regrowth", MINE),
        e(33763, "Lifebloom", MINE),
        e(48438, "Wild Growth", { mine = true, spec = 3 }),
    },
    PALADIN = {          -- 1 Holy, 2 Protection, 3 Retribution
        e(53563, "Beacon of Light", { mine = true, spec = 1 }),
        e(53601, "Sacred Shield", MINE),
        e(1044, "Hand of Freedom"),
        e(6940, "Hand of Sacrifice", { def = true }),
        e(1022, "Hand of Protection", { def = true }),
    },
    SHAMAN = {           -- 1 Elemental, 2 Enhancement, 3 Restoration
        e(61295, "Riptide", { mine = true, spec = 3 }),
        e(974, "Earth Shield", { mine = true, spec = 3 }),
        e(51945, "Earthliving", MINE),
        e(16177, "Ancestral Fortitude", { mine = true, spec = 3 }),
    },
    MAGE = { e(54646, "Focus Magic", { mine = true, spec = 1 }) },          -- 1 Arcane
    WARLOCK = { e(20707, "Soulstone Resurrection") },
    WARRIOR = { e(50720, "Vigilance", { mine = true, spec = 3 }) },        -- 3 Protection
    DEATHKNIGHT = {},
    HUNTER = { e(34477, "Misdirection", MINE) },
    ROGUE = { e(57934, "Tricks of the Trade", MINE) },
}
-- Mortal Strike, Wound Poison, Aimed Shot: healing reduced, a debuff every healer class watches.
-- Not added (id not certain): Furious Attacks 46910.
P.HEAL_REDUCED = e("12294, 13218, 19434", "Healing reduced", { harmful = true })
P.healers = { PRIEST = true, DRUID = true, PALADIN = true, SHAMAN = true }

-- Boss debuffs (Icecrown Citadel, Ruby Sanctum) the healer must see. Only ids known for sure:
-- 69065 Impaled (Marrowgar), 71289 Dominate Mind (Deathwhisper), 72293 Mark of the Fallen Champion (Saurfang),
-- 72219 Gastric Bloat (Festergut), 69674 Mutated Infection (Rotface), 70672 Gaseous Bloat and 70911 Unbound Plague
-- (Putricide), 70867 Essence of the Blood Queen, 71340 Pact of the Darkfallen (Lana'thel), 70126 Frost Beacon,
-- 69762 Unchained Magic, 70128 Mystic Buffet (Sindragosa), 70337 Necrotic Plague, 69409 Soul Reaper, 68980 Harvest
-- Soul (Lich King), 74562 Fiery Combustion, 74792 Soul Consumption (Halion).
-- Not added (id not certain): Vile Gas 69240, Coldflame 69146, Defile 72743, Swarming Shadows 71264,
-- Twilight Bloodbolt 71446, Curse of Torpor 71237, Instability 69766.
P.BOSS = "69065, 71289, 72293, 72219, 69674, 70672, 70911, 70867, 71340, 70126, 69762, 70128, 70337, 69409, "
    .. "68980, 74562, 74792"

local WEAKENED_SOUL = "6788"
local PWS_OR_WS_IDS = {
    [17] = true, [592] = true, [600] = true, [3747] = true, [6065] = true, [6066] = true,
    [10898] = true, [10899] = true, [10900] = true, [10901] = true, [25217] = true, [25218] = true,
    [48065] = true, [48066] = true, [6788] = true,
}
local function isPwsOrWs(spell)
    if not spell then return false end
    local num = tonumber(spell)
    if num then return PWS_OR_WS_IDS[num] == true end
    local text = tostring(spell):match("^%s*(.-)%s*$")
    local pwsName = GetSpellInfo and GetSpellInfo(17)
    local wsName = GetSpellInfo and GetSpellInfo(6788)
    if (pwsName and text == pwsName) or (wsName and text == wsName) then return true end
    for token in text:gmatch("[^,]+") do
        local id = tonumber(token)
        if id and PWS_OR_WS_IDS[id] then return true end
    end
    return false
end

local function copyEntry(entry, class)
    local out = { spell = tostring(entry.spell or ""), mine = entry.mine and true or false,
        harmful = entry.harmful and true or false, glow = entry.glow, enabled = entry.enabled ~= false,
        name = entry.name }
    if entry.spec and entry.spec ~= 0 then out.spec = entry.spec end
    if entry.missing ~= nil then out.missing = entry.missing and true or false end
    if entry.family then out.family = entry.family end
    if entry.def then out.def = true end
    if entry.combatOff ~= nil then out.combatOff = entry.combatOff end
    if entry.shape and entry.shape ~= "icon" then
        out.shape = entry.shape
        if type(entry.color) == "table" then
            out.color = { entry.color[1] or 1, entry.color[2] or 1, entry.color[3] or 1, entry.color[4] or 1 }
        end
    end
    local sc = tonumber(entry.scale)
    if sc and sc > 0 and sc ~= 1 then out.scale = sc end
    out.class = class or entry.class
    return out
end
P.Copy = copyEntry

---------------------------------------------------------------------------------------------------
-- What the presets hold
---------------------------------------------------------------------------------------------------
-- The unified preset of a class: class indications, healing reduced (for healers), missing class buff families,
-- and shared defensive/external cooldowns (skipping spells already in the class list).
function P.Indications(class)
    local out = {}
    local own = {}
    for _, entry in ipairs(P.classes[class] or {}) do
        if tostring(entry.spell) ~= WEAKENED_SOUL then
            out[#out + 1] = copyEntry(entry, class)
            for id in tostring(entry.spell):gmatch("%d+") do own[tonumber(id)] = true end
        end
    end
    if P.healers[class] then out[#out + 1] = copyEntry(P.HEAL_REDUCED, class) end
    for _, item in ipairs(P.classBuffs[class] or {}) do
        out[#out + 1] = { spell = item[1], family = item[1], missing = true, enabled = not item.off, class = class }
    end
    local defensive = {}
    for _, id in ipairs(P.DEFENSIVES) do defensive[id] = true end
    for _, id in ipairs(P.SHARED_BUFFS) do
        if not own[id] then
            out[#out + 1] = { spell = tostring(id), missing = false, enabled = true, def = defensive[id] or nil }
        end
    end
    return out
end

-- The family a list of spell ids belongs to (any id shared; the first in P.FAMILY_ORDER), or nil.
function P.FamilyOf(spell)
    for id in tostring(spell or ""):gmatch("%d+") do
        id = tonumber(id)
        for _, key in ipairs(P.FAMILY_ORDER) do
            for _, fid in ipairs(P.families[key].ids) do
                if fid == id then return key end
            end
        end
    end
end

-- The family of a typed text: its key ("intellect"), one of its ids or the name of one of its spells, or nil.
function P.FamilyByName(text)
    text = tostring(text or ""):match("^%s*(.-)%s*$")
    if text == "" then return nil end
    if P.families[text] then return text end
    if tonumber(text) then return P.FamilyOf(text) end
    local lower = text:lower()
    for _, key in ipairs(P.FAMILY_ORDER) do
        for _, id in ipairs(P.families[key].ids) do
            local name = GetSpellInfo and GetSpellInfo(id)
            if name and name:lower() == lower then return key end
        end
    end
end

-- The shown name of a family: the name of its first spell (in the client's language), else its key.
function P.FamilyName(key)
    local family = P.families[key]
    local name = family and GetSpellInfo and GetSpellInfo(family.ids[1])
    return name or key
end

---------------------------------------------------------------------------------------------------
-- Matching: by family, by any shared spell id, or by spell name (an entry typed by name)
---------------------------------------------------------------------------------------------------
-- Keys of an entry: "f:family", "i:id" and "n:name" (lower case). Stored "seen" keys use only f: and i:.
function P.Keys(entry, names)
    local keys = {}
    local family = entry.family or (P.families[tostring(entry.spell)] and tostring(entry.spell)) or P.FamilyOf(entry.spell)
    if family then keys[#keys + 1] = "f:" .. family end
    for token in tostring(entry.spell or ""):gmatch("[^,;]+") do
        token = token:match("^%s*(.-)%s*$")
        local id = tonumber(token)
        if id then
            keys[#keys + 1] = "i:" .. id
            local name = names and GetSpellInfo and GetSpellInfo(id)
            if name then keys[#keys + 1] = "n:" .. name:lower() end
        elseif token ~= "" and names then
            keys[#keys + 1] = "n:" .. token:lower()
        end
    end
    return keys
end

-- The index of the first entry of `list` that is the same spell or family as `entry`, or nil. With `class`, only
-- entries of that class or of no class count (another class's preset entries are not this class's).
function P.Find(list, entry, class)
    local mine = {}
    for _, key in ipairs(P.Keys(entry, true)) do mine[key] = true end
    for i, other in ipairs(list or {}) do
        if type(other) == "table" and not (class and other.class and other.class ~= class) then
            for _, key in ipairs(P.Keys(other, true)) do
                if mine[key] then return i end
            end
        end
    end
end

-- What the presets of `class` ever offered: { ind = {key = true}, buff = {...} }. The old form (one set for the
-- profile, before classes) belongs to the class that upgrades it.
local function seenOf(db, class, kind)
    if type(db.gfPresetSeen) ~= "table" then db.gfPresetSeen = {} end
    local all = db.gfPresetSeen
    if type(all.ind) == "table" or type(all.buff) == "table" then
        local old = { ind = type(all.ind) == "table" and all.ind or {}, buff = type(all.buff) == "table" and all.buff or {} }
        all.ind, all.buff = nil, nil
        if type(all[class]) ~= "table" then all[class] = old end
    end
    if type(all[class]) ~= "table" then all[class] = {} end
    if type(all[class][kind]) ~= "table" then all[class][kind] = {} end
    return all[class][kind]
end
P.SeenOf = seenOf

local function markSeen(seen, entry)
    for _, key in ipairs(P.Keys(entry, false)) do seen[key] = true end
end

local function wasSeen(seen, entry)
    for _, key in ipairs(P.Keys(entry, false)) do
        if seen[key] then return true end
    end
    return false
end

-- Adds the preset entries a list lacks (only this class's and classless entries count). respectSeen: skip what a
-- preset offered before (the user removed it). moveFrom: a buff list; a preset indication without a talent tree
-- found there moves over (the buff entry goes, its on/off stays). Returns how many were added. Nothing already in
-- the list is changed.
local function addMissing(list, preset, seen, respectSeen, class, moveFrom)
    local added = 0
    for _, entry in ipairs(preset) do
        if not P.Find(list, entry, class) and not (respectSeen and wasSeen(seen, entry)) then
            local copy = copyEntry(entry)
            local at = moveFrom and not entry.spec and P.Find(moveFrom, entry, class)
            if at then
                copy.enabled = moveFrom[at].enabled ~= false
                table.remove(moveFrom, at)
            end
            list[#list + 1] = copy
            added = added + 1
        end
        markSeen(seen, entry)
    end
    return added
end

-- Ids of `extra` the text lacks, appended (seen: ids offered before and removed by the user are skipped; every id
-- of `extra` becomes seen). Returns the new text and how many were added.
function P.MergeIds(text, extra, seen)
    text = tostring(text or "")
    local have, added = {}, 0
    for id in text:gmatch("%d+") do have[id] = true end
    for id in tostring(extra or ""):gmatch("%d+") do
        if not have[id] and not (seen and seen[id]) then
            text = text:match("^%s*$") and id or (text .. ", " .. id)
            have[id] = true
            added = added + 1
        end
    end
    return text, added
end

local function markBosses(db)
    if type(db.gfBossSeen) ~= "table" then db.gfBossSeen = {} end
    for id in P.BOSS:gmatch("%d+") do db.gfBossSeen[id] = true end
end

---------------------------------------------------------------------------------------------------
-- Old module list -> new lists (first login with the own frames)
---------------------------------------------------------------------------------------------------
-- The indications from the old module's list: aura entries only (missing ones go to the buff stack), without the
-- old square look (point, size, colour). The healers' defensive cooldown entry is left out: those spells are
-- present entries of the buff stack. Weakened Soul is left out too: the preset puts it at the end.
function P.IndicationsFrom(list)
    local out = {}
    for _, entry in ipairs(list or {}) do
        if type(entry) == "table" and (entry.kind or "aura") == "aura" and entry.spell and not isPwsOrWs(entry.spell) then
            out[#out + 1] = copyEntry(entry)
        end
    end
    return out
end

-- The old list's "missing" entries move into the buff list: onto the class entry of the same family (its on/off
-- kept), else as a new missing entry.
function P.MoveMissing(list, buffs)
    for _, old in ipairs(list or {}) do
        if type(old) == "table" and old.kind == "missing" and old.spell then
            local family = P.FamilyOf(old.spell)
            local found
            for _, b in ipairs(buffs) do
                if b.missing and family and b.family == family then found = b end
            end
            if found then
                found.enabled = old.enabled ~= false
            else
                table.insert(buffs, 1, { spell = family or tostring(old.spell), family = family, missing = true,
                    enabled = old.enabled ~= false })
            end
        end
    end
    return buffs
end

-- Entries made before the class tags (phase 3, or the old module's list): an entry of a class preset gets that
-- class (`class` first, then P.CLASS_ORDER); the rest (and the shared defensives) stay for everyone.
function P.TagClasses(db, class)
    local order = { class }
    for _, c in ipairs(P.CLASS_ORDER) do
        if c ~= class then order[#order + 1] = c end
    end
    for _, entry in ipairs(type(db.gfIndications) == "table" and db.gfIndications or {}) do
        if type(entry) == "table" and not entry.class then
            for _, c in ipairs(order) do
                if P.Find(P.Indications(c), entry) then
                    entry.class = c
                    break
                end
            end
        end
    end
end

---------------------------------------------------------------------------------------------------
-- Seeding, the one-time upgrade and the buttons of the options page
---------------------------------------------------------------------------------------------------
-- The preset version of a class in this profile (gfListsV[class]). The old form, one number for the profile,
-- belongs to the class that meets it first; its entries get their class tags then.
local function versionOf(db, class)
    if type(db.gfListsV) == "number" then
        local old = db.gfListsV
        db.gfListsV = { [class] = old }
        P.TagClasses(db, class)
        if type(db.gfBossSeen) ~= "table" and type(db.gfBossList) == "string" then markBosses(db) end
    elseif type(db.gfListsV) ~= "table" then
        db.gfListsV = {}
    end
    return db.gfListsV[class]
end
P.VersionOf = versionOf

-- Once per class, profile and preset version. A later run changes nothing.
-- Fresh profile: the old module's list (if any) or the class preset, then what the preset adds.
-- Another class on a seeded profile: its preset entries are added; nothing of the other classes changes.
-- Class seeded in phase 3 (version 1): only the preset entries it lacks and never offered before; an indication
-- (without a talent tree) the buff list already holds moves over, its on/off kept; nothing the user switched off is
-- switched on, nothing is removed. New boss ids come in unless the user removed them before (gfBossSeen).
function P.Seed(db, class)
    if type(db) ~= "table" or not class then return false end
    -- Power Word: Shield (17) and Weakened Soul (6788) moved to the dedicated radial indicator (2026-12-11):
    -- remove them once from saved indication/buff lists.
    if db.gfPwsV ~= 1 then
        for _, list in ipairs({ db.gfIndications, db.gfBuffList }) do
            if type(list) == "table" then
                for i = #list, 1, -1 do
                    local entry = list[i]
                    if type(entry) == "table" and isPwsOrWs(entry.spell) then table.remove(list, i) end
                end
            end
        end
        db.gfPwsV = 1
    end
    -- One-time migration (2026-12-12): switch old saved default gfPwsMine = true to false so other
    -- priests' shields show semi-transparent out of the box.
    if db.gfPwsMineV ~= 1 then
        if db.gfPwsMine == true then db.gfPwsMine = false end
        db.gfPwsMineV = 1
    end
    -- One-time migration (2026-12-13): role icon to top-left before name, leader icon to end of name.
    if db.gfBadgePosV ~= 1 then
        db.gfRoleAnchor, db.gfRoleX, db.gfRoleY = "TOPLEFT", 2, -5
        db.gfLeaderAnchor, db.gfLeaderX, db.gfLeaderY = "NAME", 2, 0
        db.gfBadgePosV = 1
    end
    -- One-time migration (2026-12-13): smaller default priest shield indicator (15 px).
    if db.gfPwsSizeV ~= 1 then
        if db.gfPwsSize == nil or db.gfPwsSize == 18 then db.gfPwsSize = 15 end
        db.gfPwsSizeV = 1
    end
    -- One-time migration (2026-12-13): top-down timer fill by default in indication stack.
    if db.gfIndFillV ~= 1 then
        if db.gfIndFill == nil or db.gfIndFill == "up" then db.gfIndFill = "down" end
        db.gfIndFillV = 1
    end
    -- One-time unification migration (2026-12-11): merge saved gfBuffList into gfIndications.
    if db.gfUnifiedV ~= 1 then
        if type(db.gfBuffList) == "table" then
            if type(db.gfIndications) ~= "table" then db.gfIndications = {} end
            for _, entry in ipairs(db.gfBuffList) do
                if type(entry) == "table" and not isPwsOrWs(entry.spell)
                    and not P.Find(db.gfIndications, entry, entry.class or class) then
                    db.gfIndications[#db.gfIndications + 1] = copyEntry(entry)
                end
            end
            db.gfBuffList = nil
        end
        if type(db.gfPresetSeen) == "table" then
            for _, cSeen in pairs(db.gfPresetSeen) do
                if type(cSeen) == "table" and type(cSeen.buff) == "table" then
                    if type(cSeen.ind) ~= "table" then cSeen.ind = {} end
                    for k, v in pairs(cSeen.buff) do cSeen.ind[k] = v end
                    cSeen.buff = nil
                end
            end
        end
        db.gfUnifiedV = 1
    end
    -- One-time stack growth migration (2026-12-11): stop centered growth from overflowing left edge.
    if db.gfIndLeftV ~= 1 then
        if db.gfIndGrow == "CENTER"
            or (type(db.gfIndAnchor) == "string" and db.gfIndAnchor:find("LEFT") and db.gfIndGrow == "LEFT") then
            db.gfIndGrow = "RIGHT"
        end
        if db.gfIndAnchor == "CENTER" and (tonumber(db.gfIndX) or 0) == 0 and (tonumber(db.gfIndY) or -3) == -3 then
            db.gfIndAnchor, db.gfIndX, db.gfIndY, db.gfIndGrow = "BOTTOMLEFT", 2, 2, "RIGHT"
        end
        db.gfIndLeftV = 1
    end
    local version = versionOf(db, class)
    if version == P.VERSION then return false end
    local seenInd = seenOf(db, class, "ind")
    local old = type(db.indicators) == "table" and db.indicators or nil
    local fresh = type(db.gfIndications) ~= "table"
    if fresh then
        db.gfIndications = old and P.MoveMissing(old, P.IndicationsFrom(old)) or {}
        if old then
            for _, entry in ipairs(P.classes[class] or {}) do
                if not isPwsOrWs(entry.spell) then markSeen(seenInd, entry) end
            end
            if P.healers[class] then markSeen(seenInd, P.HEAL_REDUCED) end
        end
    elseif version == 1 or version == 2 then
        for _, entry in ipairs(db.gfIndications) do
            if type(entry) == "table" and (entry.class == nil or entry.class == class) then markSeen(seenInd, entry) end
        end
    end
    if fresh then P.TagClasses(db, class) end
    if type(db.gfBossList) ~= "string" then
        db.gfBossList = P.BOSS
        markBosses(db)
    else
        if type(db.gfBossSeen) ~= "table" then markBosses(db) end
        db.gfBossList = P.MergeIds(db.gfBossList, P.BOSS, db.gfBossSeen)
        markBosses(db)
    end
    addMissing(db.gfIndications, P.Indications(class), seenInd, true, class)
    db.gfListsV[class] = P.VERSION
    return true
end

function P.Apply(db, class, mode)
    if type(db) ~= "table" or not class then return 0 end
    versionOf(db, class)
    local seenInd = seenOf(db, class, "ind")
    if mode == "reset" then
        local out = {}
        local preset = P.Indications(class)
        for _, entry in ipairs(preset) do
            out[#out + 1] = entry
            markSeen(seenInd, entry)
        end
        local n = #out
        for _, entry in ipairs(type(db.gfIndications) == "table" and db.gfIndications or {}) do
            if type(entry) == "table" and entry.class and entry.class ~= class then out[#out + 1] = entry end
        end
        db.gfIndications = out
        db.gfBossList = P.BOSS
        markBosses(db)
        db.gfListsV[class] = P.VERSION
        return n
    end
    if type(db.gfIndications) ~= "table" then db.gfIndications = {} end
    local added = addMissing(db.gfIndications, P.Indications(class), seenInd, false, class)
    local text, bosses = P.MergeIds(db.gfBossList, P.BOSS)
    db.gfBossList = text
    markBosses(db)
    return added + bosses
end
