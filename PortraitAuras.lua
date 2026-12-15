-- Priority portrait auras and interrupt lockouts for WotLK 3.3.5a unit frames.
local addonName, ui = ...

local function setting(key, fallback)
    local db = ui.Settings and ui.Settings()
    if db and db[key] ~= nil then return db[key] end
    return fallback
end

-- Priority categories (higher base wins; earlier entries within a category win ties).
local CATEGORY_CONFIG = {
    immune    = { base = 600, option = "paCatImmune" },
    cc        = { base = 500, option = "paCatCC" },
    silence   = { base = 400, option = "paCatSilence" },
    defensive = { base = 300, option = "paCatDefensive" },
    offensive = { base = 200, option = "paCatOffensive" },
    root      = { base = 100, option = "paCatRoot" },
}

-- Curated WotLK 3.3.5a spell list, ordered by descending priority within each category.
local SPELL_LIST = {
    immune = {
        33786, -- Cyclone
        45438, -- Ice Block
        642,   -- Divine Shield
        10278, 1022, -- Hand of Protection
        19263, -- Deterrence
        47585, -- Dispersion
        31224, -- Cloak of Shadows
        46924, -- Bladestorm
        8178,  -- Grounding Totem Effect
        18647, 710, -- Banish
        23920, -- Spell Reflection
        48707, -- Anti-Magic Shell
        48792, -- Icebound Fortitude
        49039, -- Lichborne
        18499, -- Berserker Rage
        19574, -- Bestial Wrath
        34471, -- The Beast Within
        498,   -- Divine Protection
    },
    cc = {
        44572, -- Deep Freeze
        10308, 853, -- Hammer of Justice
        8643, 408, -- Kidney Shot
        1833,  -- Cheap Shot
        8983, 5211, -- Bash
        49802, 22570, -- Maim
        49803, 9005, -- Pounce
        47481, -- Gnaw
        47847, 30283, -- Shadowfury
        24394, 19577, -- Intimidation
        46968, -- Shockwave
        12809, -- Concussion Blow
        7922,  -- Charge Stun
        20253, -- Intercept Stun
        20549, -- War Stomp
        48817, 2812, -- Holy Wrath
        12355, -- Impact
        118, 28271, 28272, 61305, 61721, 61780, -- Polymorph
        51514, -- Hex
        2094,  -- Blind
        51724, 6770, -- Sap
        1776,  -- Gouge
        20066, -- Repentance
        14309, 3355, -- Freezing Trap
        60210, -- Freezing Arrow
        19503, -- Scatter Shot
        49012, 19386, -- Wyvern Sting
        42950, 31661, -- Dragon's Breath
        49203, -- Hungering Cold
        18658, 2637, -- Hibernate
        10955, 9484, -- Shackle Undead
        605,   -- Mind Control
        64044, 64058, -- Psychic Horror
        6215, 5782, -- Fear
        17928, 5484, -- Howl of Terror
        47860, 6789, -- Death Coil
        6358,  -- Seduction
        10890, 8122, -- Psychic Scream
        20511, 5246, -- Intimidating Shout
        14327, 1513, -- Scare Beast
        10326, -- Turn Evil
        676,   -- Disarm
        51722, -- Dismantle
    },
    silence = {
        47476, -- Strangulate
        15487, -- Silence
        1330,  -- Garrote - Silence
        34490, -- Silencing Shot
        55021, 18469, -- Improved Counterspell
        18425, -- Improved Kick
        18498, -- Gag Order
        24259, -- Spell Lock
        63529, -- Silenced - Shield of the Templar
        28730, 25046, 50613, -- Arcane Torrent
        31117, -- Unstable Affliction Silence
    },
    defensive = {
        33206, -- Pain Suppression
        47788, -- Guardian Spirit
        871,   -- Shield Wall
        12975, -- Last Stand
        22812, -- Barkskin
        61336, -- Survival Instincts
        22842, -- Frenzied Regeneration
        26669, 5277, -- Evasion
        45182, -- Cheating Death
        64205, -- Divine Sacrifice
        6940,  -- Hand of Sacrifice
        1044,  -- Hand of Freedom
        31821, -- Aura Mastery
        30823, -- Shamanistic Rage
        55233, -- Vampiric Blood
        51052, -- Anti-Magic Zone
        53480, -- Roar of Sacrifice
        54216, -- Master's Call
        29166, -- Innervate
        12051, -- Evocation
        64843, -- Divine Hymn
        64901, -- Hymn of Hope
        740,   -- Tranquility
        17116, 16188, -- Nature's Swiftness
    },
    offensive = {
        31884, -- Avenging Wrath
        1719,  -- Recklessness
        12292, -- Death Wish
        51713, -- Shadow Dance
        13750, -- Adrenaline Rush
        50334, -- Berserk
        12472, -- Icy Veins
        12042, -- Arcane Power
        11129, -- Combustion
        10060, -- Power Infusion
        2825,  -- Bloodlust
        32182, -- Heroism
        16166, -- Elemental Mastery
        49016, -- Hysteria
        51271, -- Unbreakable Armor
        47241, -- Metamorphosis
        3045,  -- Rapid Fire
    },
    root = {
        53308, 19975, 339, -- Entangling Roots
        42917, 122, -- Frost Nova
        33395, -- Freeze
        12494, -- Frostbite
        45524, -- Chains of Ice
        64803, 19185, -- Entrapment
        4167,  -- Web
        50245, -- Pin
        54706, -- Venom Web Spray
        64695, -- Earthgrab
        23694, -- Improved Hamstring
        19306, -- Counterattack
        45334, -- Feral Charge Effect
    },
}

-- WotLK 3.3.5a interrupt lockout durations (seconds).
local INTERRUPTS_BY_ID = {
    [1766]  = 5, -- Kick
    [2139]  = 8, -- Counterspell
    [6552]  = 4, -- Pummel
    [72]    = 6, -- Shield Bash
    [57994] = 2, -- Wind Shear
    [47528] = 4, -- Mind Freeze
    [19647] = 6, -- Spell Lock (Rank 2)
    [19244] = 6, -- Spell Lock (Rank 1)
    [16979] = 4, -- Feral Charge - Bear
    [26090] = 2, -- Gorilla Pummel
    [32747] = 3, -- Deadly Throw
}

local byId, byName, interruptsByName
local function ensureLookup()
    if byId then return end
    byId, byName, interruptsByName = {}, {}, {}
    for category, list in pairs(SPELL_LIST) do
        local base = CATEGORY_CONFIG[category].base
        local count = #list
        for index, spellId in ipairs(list) do
            local prio = base + (count - index) * 0.01
            local entry = { category = category, priority = prio }
            byId[spellId] = entry
            if GetSpellInfo then
                local name = GetSpellInfo(spellId)
                if name and not byName[name] then
                    byName[name] = entry
                end
            end
        end
    end
    if GetSpellInfo then
        for spellId, dur in pairs(INTERRUPTS_BY_ID) do
            local name = GetSpellInfo(spellId)
            if name and not interruptsByName[name] then
                interruptsByName[name] = dur
            end
        end
    end
end

local function isCategoryEnabled(category)
    local cfg = CATEGORY_CONFIG[category]
    return not cfg or setting(cfg.option, true)
end

-- Active interrupt lockouts keyed by destGUID.
local interrupts = {}

local SLOT_DEFS = {
    { unit = "player", frame = "PlayerFrame",       option = "paPlayer", scale = 1.0  },
    { unit = "target", frame = "TargetFrame",       option = "paTarget", scale = 1.0  },
    { unit = "focus",  frame = "FocusFrame",        option = "paFocus",  scale = 1.0  },
    { unit = "party1", frame = "PartyMemberFrame1", option = "paParty",  scale = 0.72 },
    { unit = "party2", frame = "PartyMemberFrame2", option = "paParty",  scale = 0.72 },
    { unit = "party3", frame = "PartyMemberFrame3", option = "paParty",  scale = 0.72 },
    { unit = "party4", frame = "PartyMemberFrame4", option = "paParty",  scale = 0.72 },
    { unit = "arena1", frame = "ArenaEnemyFrame1",  option = "paArena",  scale = 0.72 },
    { unit = "arena2", frame = "ArenaEnemyFrame2",  option = "paArena",  scale = 0.72 },
    { unit = "arena3", frame = "ArenaEnemyFrame3",  option = "paArena",  scale = 0.72 },
    { unit = "arena4", frame = "ArenaEnemyFrame4",  option = "paArena",  scale = 0.72 },
    { unit = "arena5", frame = "ArenaEnemyFrame5",  option = "paArena",  scale = 0.72 },
}

local TEST_SPELLS = {
    { id = 45438, fallback = "Interface\\Icons\\Spell_Frost_Frost",       dur = 10 }, -- Ice Block
    { id = 118,   fallback = "Interface\\Icons\\Spell_Nature_Polymorph",  dur = 8  }, -- Polymorph
    { id = 33786, fallback = "Interface\\Icons\\Spell_Nature_EarthBind",  dur = 6  }, -- Cyclone
    { id = 853,   fallback = "Interface\\Icons\\Spell_Holy_SealOfMight",  dur = 6  }, -- Hammer of Justice
    { id = 2094,  fallback = "Interface\\Icons\\Spell_Shadow_MindSteal",  dur = 10 }, -- Blind
    { id = 5782,  fallback = "Interface\\Icons\\Spell_Shadow_Possession", dur = 8  }, -- Fear
    { id = 33206, fallback = "Interface\\Icons\\Spell_Holy_PainSupression", dur = 8 }, -- Pain Suppression
    { id = 408,   fallback = "Interface\\Icons\\Ability_Rogue_KidneyShot", dur = 6 }, -- Kidney Shot
}

local slots = {}
local testExpiresAt = 0

local SWIPE_TEXTURE = "Interface\\AddOns\\ForeverUI\\Art\\UnitFrames\\CircleSwipe"
local SWIPE_GRID = 8
local SWIPE_FRAMES = 64

local TEXT_ANCHORS = {
    CENTER = { "CENTER", 0, 0 },
    TOP    = { "TOP",    0, -3 },
    BOTTOM = { "BOTTOM", 0, 3 },
    LEFT   = { "LEFT",   3, 0 },
    RIGHT  = { "RIGHT", -3, 0 },
}

local function formatTime(rem, showDecimals)
    if rem >= 60 then
        return string.format("%dm", math.floor(rem / 60 + 0.5))
    elseif rem >= 10 then
        return string.format("%d", math.floor(rem + 0.5))
    elseif showDecimals then
        return string.format("%.1f", rem)
    else
        return string.format("%d", math.ceil(rem))
    end
end

local function resolvePortrait(frameName)
    local frame = _G[frameName]
    if not frame then return nil, nil end
    local portrait = frame.portrait or _G[frameName .. "Portrait"] or _G[frameName .. "ClassPortrait"]
    return frame, portrait
end

local function styleSlot(slot)
    if not slot.overlay then return end
    local size = math.max(9, math.floor(setting("paFontSize", 18) * slot.textScale + 0.5))
    local fontPath = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
    slot.text:SetFont(fontPath, size, "OUTLINE")
    local color = setting("paTextColor", { 1, 0.9, 0.2 })
    slot.text:SetTextColor(color[1] or 1, color[2] or 0.9, color[3] or 0.2)

    local pos = TEXT_ANCHORS[setting("paTextPos", "CENTER")] or TEXT_ANCHORS.CENTER
    slot.text:ClearAllPoints()
    slot.text:SetPoint(pos[1], slot.overlay, pos[1], pos[2], pos[3])
end

local function ensureSlotVisuals(slot)
    local frame, portrait = resolvePortrait(slot.frameName)
    if not (frame and portrait) then return false end
    slot.frame = frame
    slot.portrait = portrait

    local parent = portrait:GetParent() or frame
    if not slot.icon then
        slot.icon = parent:CreateTexture(nil, "BORDER", nil, 1)
        slot.icon:SetAllPoints(portrait)
        slot.icon:Hide()

        slot.dim = parent:CreateTexture(nil, "BORDER", nil, 2)
        slot.dim:SetAllPoints(portrait)
        SetPortraitToTexture(slot.dim, "Interface\\Buttons\\WHITE8X8")
        slot.dim:SetVertexColor(0, 0, 0, 0.35)
        slot.dim:Hide()

        slot.overlay = CreateFrame("Frame", nil, parent)
        slot.overlay:SetAllPoints(portrait)
        slot.overlay:EnableMouse(false)

        -- 3.3.5a ignores CreateTexture sublevels: placing swipe on overlay's BACKGROUND keeps it above
        -- slot.icon (on parent) and below slot.text (on overlay's OVERLAY).
        slot.swipe = slot.overlay:CreateTexture(nil, "BACKGROUND")
        slot.swipe:SetAllPoints(slot.overlay)
        slot.swipe:SetTexture(SWIPE_TEXTURE)
        slot.swipe:Hide()

        slot.text = slot.overlay:CreateFontString(nil, "OVERLAY")
        slot.text:SetJustifyH("CENTER")
        slot.parent = parent
        styleSlot(slot)
    elseif slot.parent ~= parent then
        -- Reparent when ForeverUI moves the portrait to portraitLayer or toggles Classic/Modern.
        slot.parent = parent
        slot.icon:SetParent(parent)
        slot.icon:ClearAllPoints()
        slot.icon:SetAllPoints(portrait)
        slot.dim:SetParent(parent)
        slot.dim:ClearAllPoints()
        slot.dim:SetAllPoints(portrait)
        slot.overlay:SetParent(parent)
        slot.overlay:ClearAllPoints()
        slot.overlay:SetAllPoints(portrait)
    end

    if slot.overlay and parent then
        if parent.GetFrameStrata then slot.overlay:SetFrameStrata(parent:GetFrameStrata()) end
        if parent.GetFrameLevel then slot.overlay:SetFrameLevel((parent:GetFrameLevel() or 1) + 3) end
    end
    return true
end

local function clearSlot(slot)
    slot.active = nil
    if not slot.icon then return end
    slot.icon:Hide()
    slot.dim:Hide()
    slot.swipe:Hide()
    slot.text:SetText("")
    slot.overlay:Hide()
end

local function updateSlotSwipe(slot, now)
    if not slot.swipe then return end
    local active = slot.active
    if setting("paSwipe", false) and active and active.duration and active.duration > 0
        and active.expirationTime and active.expirationTime > now then
        local frac = 1 - ((active.expirationTime - now) / active.duration)
        if frac < 0 then frac = 0 elseif frac > 1 then frac = 1 end
        local idx = math.floor(frac * (SWIPE_FRAMES - 1) + 0.5)
        local col = idx % SWIPE_GRID
        local row = math.floor(idx / SWIPE_GRID)
        slot.swipe:SetTexCoord(col / SWIPE_GRID, (col + 1) / SWIPE_GRID, row / SWIPE_GRID, (row + 1) / SWIPE_GRID)
        slot.swipe:Show()
    else
        slot.swipe:Hide()
    end
end

local function scanUnit(unit, now)
    ensureLookup()
    if not UnitExists or not UnitExists(unit) then return nil end

    local bestIcon, bestPrio, bestDur, bestExp = nil, -1, 0, 0

    local function consider(name, icon, duration, expirationTime, spellId)
        if not icon then return end
        local entry = (spellId and byId[spellId]) or (name and byName[name])
        if not entry or not isCategoryEnabled(entry.category) then return end
        local prio = entry.priority
        if prio > bestPrio or (prio == bestPrio and (expirationTime or 0) > bestExp) then
            bestIcon, bestPrio, bestDur, bestExp = icon, prio, duration or 0, expirationTime or 0
        end
    end

    if UnitDebuff then
        for i = 1, 40 do
            local name, _, icon, _, _, duration, expirationTime, _, _, _, spellId = UnitDebuff(unit, i)
            if not name then break end
            consider(name, icon, duration, expirationTime, spellId)
        end
    end

    if UnitBuff then
        for i = 1, 40 do
            local name, _, icon, _, _, duration, expirationTime, _, _, _, spellId = UnitBuff(unit, i)
            if not name then break end
            consider(name, icon, duration, expirationTime, spellId)
        end
    end

    local guid = UnitGUID and UnitGUID(unit)
    local kick = guid and interrupts[guid]
    if kick then
        if kick.expirationTime <= now then
            interrupts[guid] = nil
        elseif isCategoryEnabled(kick.category) then
            if kick.priority > bestPrio or (kick.priority == bestPrio and kick.expirationTime > bestExp) then
                bestIcon, bestPrio, bestDur, bestExp = kick.icon, kick.priority, kick.duration, kick.expirationTime
            end
        end
    end

    if not bestIcon then return nil end
    return bestIcon, bestDur, bestExp
end

local ticker = CreateFrame("Frame")
local tickerRunning = false

local function updateSlotText(slot, now, showDecimals)
    local active = slot.active
    if not active then return false end
    local exp = active.expirationTime
    if exp and exp > 0 then
        local rem = exp - now
        if rem <= 0 then
            return false
        end
        slot.text:SetText(formatTime(rem, showDecimals))
        return true
    end
    slot.text:SetText("")
    return false
end

local updateUnit

local function onTick(self, elapsed)
    self.elapsed = (self.elapsed or 0) + elapsed
    if self.elapsed < 0.05 then return end
    self.elapsed = 0

    local now = GetTime()
    local showDecimals = setting("paDecimals", true)
    local anyTimed = false

    if testExpiresAt > 0 and now >= testExpiresAt then
        testExpiresAt = 0
        for _, slot in ipairs(slots) do
            updateUnit(slot.unit)
        end
        return
    end

    for _, slot in ipairs(slots) do
        if slot.active then
            if slot.active.expirationTime > 0 then
                if updateSlotText(slot, now, showDecimals) then
                    updateSlotSwipe(slot, now)
                    anyTimed = true
                else
                    if testExpiresAt > 0 then
                        clearSlot(slot)
                    else
                        updateUnit(slot.unit)
                        if slot.active and slot.active.expirationTime > 0 then
                            anyTimed = true
                        end
                    end
                end
            end
        end
    end

    if not anyTimed and testExpiresAt == 0 then
        tickerRunning = false
        self:SetScript("OnUpdate", nil)
    end
end

local function ensureTicker()
    if tickerRunning then return end
    tickerRunning = true
    ticker.elapsed = 0
    ticker:SetScript("OnUpdate", onTick)
end

local function showSlotAura(slot, iconPath, duration, expirationTime, now)
    if not ensureSlotVisuals(slot) then return end
    SetPortraitToTexture(slot.icon, iconPath)
    slot.icon:Show()
    slot.dim:SetVertexColor(0, 0, 0, setting("paSwipe", false) and 0.20 or 0.35)
    slot.dim:Show()
    slot.overlay:Show()

    slot.active = {
        icon = iconPath,
        duration = duration or 0,
        expirationTime = expirationTime or 0,
    }
    updateSlotSwipe(slot, now)

    if expirationTime and expirationTime > now then
        updateSlotText(slot, now, setting("paDecimals", true))
        ensureTicker()
    else
        slot.text:SetText("")
    end
end

local TEST_DURATION = 10

updateUnit = function(unit)
    local slot
    for _, s in ipairs(slots) do
        if s.unit == unit then slot = s; break end
    end
    if not slot then return end

    if not setting("paEnabled", true) or not setting(slot.option, true) then
        clearSlot(slot)
        return
    end

    local now = GetTime()
    if testExpiresAt > now then
        if slot.frame and slot.frame:IsVisible() then
            local sample = TEST_SPELLS[((slot.index - 1) % #TEST_SPELLS) + 1]
            local tex = (GetSpellInfo and select(3, GetSpellInfo(sample.id))) or sample.fallback
            showSlotAura(slot, tex, TEST_DURATION, testExpiresAt, now)
        else
            clearSlot(slot)
        end
        return
    end

    local iconPath, duration, expirationTime = scanUnit(unit, now)
    if iconPath then
        showSlotAura(slot, iconPath, duration, expirationTime, now)
    else
        clearSlot(slot)
    end
end

local function syncFrames()
    for _, slot in ipairs(slots) do
        if ensureSlotVisuals(slot) then
            styleSlot(slot)
        end
    end
end

local function applyAll()
    for _, slot in ipairs(slots) do
        if ensureSlotVisuals(slot) then
            styleSlot(slot)
        end
        updateUnit(slot.unit)
    end
end

local function toggleTest()
    if testExpiresAt > GetTime() then
        testExpiresAt = 0
    else
        testExpiresAt = GetTime() + 7.5
    end
    applyAll()
end

for index, def in ipairs(SLOT_DEFS) do
    slots[index] = {
        index = index,
        unit = def.unit,
        frameName = def.frame,
        option = def.option,
        textScale = def.scale,
    }
end

local driver = CreateFrame("Frame")
driver:RegisterEvent("ADDON_LOADED")
driver:RegisterEvent("PLAYER_LOGIN")
driver:RegisterEvent("PLAYER_ENTERING_WORLD")
driver:RegisterEvent("UNIT_AURA")
driver:RegisterEvent("PLAYER_TARGET_CHANGED")
driver:RegisterEvent("PLAYER_FOCUS_CHANGED")
driver:RegisterEvent("PARTY_MEMBERS_CHANGED")
driver:RegisterEvent("ARENA_OPPONENT_UPDATE")
driver:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")

driver:SetScript("OnEvent", function(_, event, arg1, ...)
    if event == "UNIT_AURA" then
        updateUnit(arg1)
    elseif event == "PLAYER_TARGET_CHANGED" then
        updateUnit("target")
    elseif event == "PLAYER_FOCUS_CHANGED" then
        updateUnit("focus")
    elseif event == "PARTY_MEMBERS_CHANGED" then
        for i = 1, 4 do updateUnit("party" .. i) end
    elseif event == "ARENA_OPPONENT_UPDATE" then
        for i = 1, 5 do updateUnit("arena" .. i) end
    elseif event == "COMBAT_LOG_EVENT_UNFILTERED" then
        -- 3.3.5a CLEU: timestamp, subEvent, sourceGUID, sourceName, sourceFlags, destGUID, destName, destFlags, spellId, spellName
        local subEvent, _, _, _, destGUID, _, _, spellId, spellName = ...
        if subEvent ~= "SPELL_INTERRUPT" or not destGUID then return end
        ensureLookup()
        local dur = (spellId and INTERRUPTS_BY_ID[spellId]) or (spellName and interruptsByName[spellName]) or 4
        local iconPath = (spellId and GetSpellInfo and select(3, GetSpellInfo(spellId)))
            or "Interface\\Icons\\Ability_Kick"
        interrupts[destGUID] = {
            icon = iconPath,
            duration = dur,
            expirationTime = GetTime() + dur,
            priority = 450,
            category = "silence",
        }
        if UnitGUID then
            for _, slot in ipairs(slots) do
                if UnitGUID(slot.unit) == destGUID then
                    updateUnit(slot.unit)
                end
            end
        end
    elseif event == "ADDON_LOADED" then
        if arg1 == addonName or arg1 == "Blizzard_ArenaUI" then
            syncFrames()
            applyAll()
        end
    elseif event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
        ensureLookup()
        syncFrames()
        applyAll()
    end
end)

ui.PortraitAuras = {
    Apply = applyAll,
    SyncFrames = syncFrames,
    ToggleTest = toggleTest,
    UpdateUnit = updateUnit,
    _internal = {
        CATEGORY_CONFIG = CATEGORY_CONFIG,
        SPELL_LIST = SPELL_LIST,
        INTERRUPTS_BY_ID = INTERRUPTS_BY_ID,
        formatTime = formatTime,
        slots = slots,
        interrupts = interrupts,
    },
}
