-- ForeverUI Personal Resource Display: a vertical stack under the character with the player's procs,
-- health (incoming heals, shields, critical glow), the primary power (druid forms, druid mana, energy
-- tick, five second rule) and the WotLK class resource (combo points, death knight runes, shaman
-- totems, tracked stacks, soul shards). It fades out when nothing happens and wakes on combat, an
-- attackable target or any change of health and resources.
--
-- WotLK 3.3.5a notes: powers fire UNIT_MANA / UNIT_RAGE / UNIT_ENERGY / UNIT_RUNIC_POWER (no
-- UNIT_POWER); combo points fire UNIT_COMBO_POINTS; runes RUNE_POWER_UPDATE / RUNE_TYPE_UPDATE
-- (slots 1-2 Blood, 3-4 Unholy, 5-6 Frost, type 4 = Death); totems PLAYER_TOTEM_UPDATE with slots
-- 1 Fire, 2 Earth, 3 Water, 4 Air. UnitBuff returns the spell id as the 11th value. There is no heal
-- prediction API in the stock client: UnitGetIncomingHeals (if the Nozdor client has it) wins, then
-- LibHealComm-4.0 (if another addon ships it). Absorb amounts come from UnitGetTotalAbsorbs when it
-- exists; otherwise known shield auras show a short shield indicator. Everything here is plain
-- (insecure) frames, so nothing waits for combat to end.
--
-- Performance: every update is event driven. The single OnUpdate on `driver` runs only while a bar
-- animates, the panel fades, a rune or totem counts down, an aura timer is visible or a spark moves,
-- and its text work is throttled to 10 Hz.
local _, ui = ...
local L = ui.L
local floor, ceil, max, min, abs, format = math.floor, math.ceil, math.max, math.min, math.abs, string.format
local WHITE = "Interface\\Buttons\\WHITE8X8"

local PRD = {}
ui.PersonalResource = PRD

local _, playerClass = UnitClass("player")
PRD.class = playerClass

---------------------------------------------------------------------------------------------------
-- Settings: per talent group or shared (ui.Settings().prdProfiles), read through a lazy cache
---------------------------------------------------------------------------------------------------
local function mainDB() return ui.Settings() end

function PRD.TalentGroup()
    return GetActiveTalentGroup and GetActiveTalentGroup() or 1
end

-- The table the per-spec options of the schema live in. A spec table is created from the shared one.
function PRD.DB()
    local s = mainDB()
    if type(s.prdProfiles) ~= "table" then s.prdProfiles = {} end
    local profiles = s.prdProfiles
    if type(profiles.shared) ~= "table" then profiles.shared = {} end
    -- The bar texture used to default to WoW: Forever (2); the stock one (1) is the default now.
    for _, t in pairs(profiles) do
        if type(t) == "table" and not t.prdStockTexture then
            if t.prdTexture == 2 then t.prdTexture = 1 end
            t.prdStockTexture = true
        end
        if type(t) == "table" and not t.prdForeverStyleV1 then
            t.prdShowAuras = false
            if t.prdPowerGap == -1 or t.prdPowerGap == nil then t.prdPowerGap = 2 end
            if t.prdPowerHeight == 8 or t.prdPowerHeight == nil then t.prdPowerHeight = 11 end
            if t.prdClassHeight == 9 or t.prdClassHeight == nil then t.prdClassHeight = 18 end
            if t.prdCellGap == 2 or t.prdCellGap == nil then t.prdCellGap = 4 end
            t.prdForeverStyleV1 = true
        end
        if type(t) == "table" and not t.prdForeverStyleV2 then
            if t.prdPowerHeight == 11 or t.prdPowerHeight == 8 or t.prdPowerHeight == nil then
                t.prdPowerHeight = t.prdHealthHeight or 14
            end
            if t.prdHealthText == "both" or t.prdHealthText == nil then t.prdHealthText = "split" end
            if t.prdPowerText == "current" or t.prdPowerText == nil then t.prdPowerText = "split" end
            t.prdForeverStyleV2 = true
        end
        if type(t) == "table" and not t.prdForeverStyleV3 then
            -- Only replace the previous default geometry as a set. Leave tuned profiles intact.
            if (t.prdWidth or 220) == 220 and (t.prdHealthHeight or 14) == 14
                and (t.prdPowerHeight or 14) == 14 and (t.prdPowerGap or 2) == 2 then
                t.prdWidth, t.prdHealthHeight, t.prdPowerHeight, t.prdPowerGap = 140, 18, 18, 1
            end
            if t.prdHealthText == "split" then t.prdHealthText = "blizzard" end
            if t.prdPowerText == "split" then t.prdPowerText = "blizzard" end
            t.prdForeverStyleV3 = true
        end
    end
    if not s.prdPerSpec then return profiles.shared end
    local group = PRD.TalentGroup()
    if type(profiles[group]) ~= "table" then profiles[group] = ui.CopyTable and ui.CopyTable(profiles.shared) or {} end
    return profiles[group]
end

-- Copies the settings of the other talent group (or the shared set) into the edited one.
function PRD.CopyFrom(source)
    local s = mainDB()
    local profiles = s.prdProfiles or {}
    local from = profiles[source]
    if type(from) ~= "table" then return false end
    local target = PRD.DB()
    if target == from then return false end
    for k in pairs(target) do target[k] = nil end
    for k, v in pairs(ui.CopyTable and ui.CopyTable(from) or from) do target[k] = v end
    PRD.Apply()
    ui.Fire("OptionsRefresh", "prd")
    return true
end

local cache
local function resetCache()
    cache = setmetatable({}, { __index = function(t, key)
        local value = ui.GetOption and ui.GetOption("prd", key)
        if value ~= nil then rawset(t, key, value) end
        return value
    end })
end
resetCache()
local function C(key) return cache[key] end
PRD.Get = C

---------------------------------------------------------------------------------------------------
-- Static data
---------------------------------------------------------------------------------------------------
PRD.powerColors = {
    [0] = { 0.10, 0.28, 1.00 },  -- mana
    [1] = { 0.90, 0.15, 0.15 },  -- rage
    [2] = { 1.00, 0.50, 0.25 },  -- focus (hunter pets)
    [3] = { 1.00, 0.90, 0.20 },  -- energy
    [6] = { 0.00, 0.82, 1.00 },  -- runic power
}
PRD.runeColors = {
    [1] = { 1.00, 0.25, 0.30 },  -- Blood
    [2] = { 0.35, 0.85, 0.25 },  -- Unholy
    [3] = { 0.35, 0.70, 1.00 },  -- Frost
    [4] = { 0.75, 0.40, 0.95 },  -- Death
}
PRD.runeOrders = {
    buf = { 1, 2, 3, 4, 5, 6 },  -- Blood, Unholy, Frost
    bfu = { 1, 2, 5, 6, 3, 4 },  -- Blood, Frost, Unholy
    fub = { 5, 6, 3, 4, 1, 2 },
    ufb = { 3, 4, 5, 6, 1, 2 },
}
PRD.totemOrder = { 1, 2, 3, 4 }  -- Fire, Earth, Water, Air (GetTotemInfo slots)
PRD.totemColors = {
    [1] = { 1.00, 0.45, 0.10 }, [2] = { 0.65, 0.48, 0.22 }, [3] = { 0.20, 0.55, 1.00 }, [4] = { 0.70, 0.85, 1.00 },
}

-- Procs that ask for an immediate press: the icon border glows.
PRD.procIDs = {
    59578, 53489,       -- The Art of War
    57761,              -- Brain Freeze (Fireball!)
    48108,              -- Hot Streak
    44401,              -- Missile Barrage
    12536, 16870,       -- Clearcasting (mage, druid)
    46916,              -- Bloodsurge (Slam!)
    52437,              -- Sudden Death
    50227,              -- Sword and Board
    60503,              -- Taste for Blood
    59052,              -- Freezing Fog (Rime)
    51124,              -- Killing Machine
    48517, 48518,       -- Eclipse
    17941,              -- Shadow Trance (Nightfall)
    34936,              -- Backlash
    63167,              -- Decimation
    71165,              -- Molten Core
    33151,              -- Surge of Light
    54149,              -- Infusion of Light
    56453,              -- Lock and Load
    64823,              -- Elune's Wrath (4T8)
    69369,              -- Predator's Swiftness
    53817,              -- Maelstrom Weapon (glows at 5 stacks only)
}
-- Short personal cooldowns and talents worth seeing in the middle of the screen in every filter mode.
PRD.importantIDs = {
    871, 12975, 2565, 55694, 1719, 12292, 46924, 18499,          -- warrior
    48792, 48707, 55233, 49222, 51271, 49016, 49039,             -- death knight
    22812, 61336, 50334, 29166, 22842, 17116,                    -- druid
    498, 642, 31884, 54428, 20216, 31842, 53563,                 -- paladin
    26669, 31224, 13750, 13877, 51713, 5277, 57934, 51690,       -- rogue
    45438, 12472, 12042, 12043, 11129, 66, 44544,                -- mage
    33206, 47788, 10060, 14751, 15286, 47585, 63735,             -- priest
    16188, 16166, 30823, 2825, 32182, 53390, 51466,              -- shaman
    19263, 3045, 34471, 53220, 34477, 56453,                     -- hunter
    63167, 47241, 18708, 17941, 71165,                           -- warlock
    2825, 32182, 54758, 55004, 59626, 60064, 67737,              -- Heroism / Bloodlust, gloves, trinkets
}
-- Long raid buffs hidden by default (the smart filter already drops buffs cast by others and long ones).
PRD.raidBuffIDs = {
    1126, 21849, 48469, 48470,          -- Mark / Gift of the Wild
    19740, 25898, 20217, 25899, 48932, 48934, 48936, 48938, 20911, 25782, -- Blessings
    1243, 21562, 48161, 48162,          -- Power Word: Fortitude / Prayer
    14752, 27681, 48073, 48074,         -- Divine Spirit / Prayer of Spirit
    976, 27683, 48169, 48170,           -- Shadow Protection
    1459, 23028, 42995, 43002, 61024, 61316, -- Arcane Intellect / Brilliance / Dalaran
    6673, 47436, 469, 47440,            -- Battle Shout, Commanding Shout
    57330, 57623, 19506, 53138,         -- Horn of Winter, Trueshot, Abomination's Might
    465, 7294, 19746, 19891, 19876, 19888, 19897, 32223, 54043, -- paladin auras
    24907, 24932, 50170, 29801, 53648, 30808, 31869, 75447, -- Moonkin, Leader of the Pack, Rampage, Unleashed Rage, Arcane Empowerment, Ferocious Inspiration
    8076, 8075, 5677, 5675, 8836, 8515, 3738, 52109, 58753, -- totem auras
}
local shieldStyles = {
    { ids = { 17, 48065, 48066 }, color = { 0.42, 0.76, 1.00 } }, -- Power Word: Shield
    { ids = { 53601, 58597 },     color = { 1.00, 0.74, 0.24 } }, -- Sacred Shield
    { ids = { 11426, 43039 },     color = { 0.21, 0.95, 0.95 } }, -- Ice Barrier
    { ids = { 1463, 43020 },      color = { 0.64, 0.44, 1.00 } }, -- Mana Shield
    { ids = { 47753 },            color = { 1.00, 0.58, 0.84 } }, -- Divine Aegis
    { ids = { 543, 43010 },        color = { 1.00, 0.37, 0.17 } }, -- Fire Ward
    { ids = { 6143, 43012 },       color = { 0.47, 0.60, 1.00 } }, -- Frost Ward
    { ids = { 6229, 47891 },       color = { 0.78, 0.29, 0.89 } }, -- Shadow Ward
    { ids = { 48707 },            color = { 0.38, 1.00, 0.36 } }, -- Anti-Magic Shell
    { ids = { 64411, 64413 },     color = { 1.00, 0.90, 0.59 } }, -- Val'anyr
    { ids = { 7812, 47986 },       color = { 0.88, 0.48, 0.34 } }, -- Sacrifice
    { ids = { 62606 },            color = { 0.69, 0.82, 0.30 } }, -- Savage Defense
}

-- Stack trackers by class: the first aura found wins ("auto"); max is the segment count.
PRD.stackSets = {
    SHAMAN = { { id = 53817, max = 5 }, { id = 324, max = 3 }, { id = 52127, max = 3 }, { id = 974, max = 8 } },
    DEATHKNIGHT = { { id = 49222, max = 3 } },
    PRIEST = { { id = 63735, max = 3 }, { id = 15258, max = 5 } },
    MAGE = { { id = 36032, max = 4, harmful = true } },
    WARLOCK = { { shards = 6265 } },
}

PRD.sampleAuras = {
    { id = 53817, count = 5, glow = true, duration = 30, left = 21 },
    { id = 59578, glow = true, duration = 15, left = 9 },
    { id = 871, duration = 12, left = 6.5 },
    { id = 2825, duration = 40, left = 33 },
    { id = 60064, duration = 10, left = 3.2 },
}

local function spellName(id)
    local name = GetSpellInfo and GetSpellInfo(id)
    return name
end

local function buildSet(ids)
    local set = { ids = {}, names = {} }
    for _, id in ipairs(ids) do
        set.ids[id] = true
        local name = spellName(id)
        if name then set.names[name] = true end
    end
    return set
end

local function buildShieldSet()
    local set = { ids = {}, names = {} }
    for _, style in ipairs(shieldStyles) do
        for _, id in ipairs(style.ids) do
            set.ids[id] = style.color
            local name = spellName(id)
            if name then set.names[name] = style.color end
        end
    end
    return set
end

local sets
local function staticSets()
    if not sets then
        sets = { procs = buildSet(PRD.procIDs), important = buildSet(PRD.importantIDs),
            raid = buildSet(PRD.raidBuffIDs), shields = buildShieldSet() }
    end
    return sets
end
PRD.StaticSets = staticSets

local function inSet(set, name, id)
    return (id and set.ids[id]) or (name and set.names[name]) or false
end

-- User lists: names or spell ids separated by commas, semicolons or new lines.
function PRD.ParseList(text)
    local set = { ids = {}, names = {} }
    if type(text) ~= "string" then return set end
    for token in text:gmatch("[^,;\n]+") do
        token = token:gsub("^%s+", ""):gsub("%s+$", "")
        if token ~= "" then
            local id = tonumber(token)
            if id then
                set.ids[id] = true
                local name = spellName(id)
                if name then set.names[name] = true end
            else
                set.names[token] = true
            end
        end
    end
    return set
end

---------------------------------------------------------------------------------------------------
-- Formatting and colours
---------------------------------------------------------------------------------------------------
function PRD.Short(value)
    value = value or 0
    if value >= 1000000 then return format("%.1fM", value / 1000000) end
    if value >= 10000 then return format("%.0fk", value / 1000) end
    if value >= 1000 then return format("%.1fk", value / 1000) end
    return tostring(floor(value + 0.5))
end

function PRD.FormatValue(mode, current, most)
    if mode == "none" or not most or most <= 0 then return "" end
    local pct = floor(current / most * 100 + 0.5)
    if mode == "percent" then return pct .. "%" end
    if mode == "current" then return PRD.Short(current) end
    if mode == "full" then return PRD.Short(current) .. " / " .. PRD.Short(most) end
    return PRD.Short(current) .. " | " .. pct .. "%"   -- "both"
end

function PRD.FormatTime(left)
    if not left or left <= 0 then return "" end
    if left >= 3600 then return ceil(left / 3600) .. "h" end
    if left >= 60 then return ceil(left / 60) .. "m" end
    if left >= 10 then return tostring(floor(left)) end
    return format("%.1f", left)
end

-- Green at full health, yellow at half, red when empty.
function PRD.GradientColor(fraction)
    fraction = max(0, min(1, fraction or 0))
    if fraction > 0.5 then return (1 - fraction) * 2, 0.85, 0.1 end
    return 1, fraction * 2 * 0.85, 0.1
end

function PRD.ClassColor()
    local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[playerClass]
    if color then return color.r, color.g, color.b end
    return 0.2, 0.8, 0.2
end

local function rgb(value, fallback)
    value = type(value) == "table" and value or fallback
    return value[1] or 1, value[2] or 1, value[3] or 1, value[4]
end

local function shown(region, visible)
    if visible then region:Show() else region:Hide() end
end

local MID_ART = "Interface\\AddOns\\ForeverUI\\Art\\MidCast\\"
local FOREVER_FILL = "Interface\\AddOns\\ForeverUI\\Media\\statusbar\\Forever-StatBar"
local COMBO_ART = "Interface\\AddOns\\ForeverUI\\Art\\Forever\\Combo-Points"
local RUNE_ART = "Interface\\AddOns\\ForeverUI\\Art\\Forever\\Runes"
local RUNE_RING = "Interface\\PlayerFrame\\UI-PlayerFrame-Deathknight-Ring"
local RUNE_UVS = {
    [1] = { 1 / 128, 18 / 128, 1 / 32, 27 / 32 },   -- Blood
    [2] = { 97 / 128, 114 / 128, 1 / 32, 27 / 32 }, -- Unholy
    [3] = { 65 / 128, 82 / 128, 1 / 32, 27 / 32 },  -- Frost
    [4] = { 33 / 128, 50 / 128, 1 / 32, 28 / 32 },  -- Death
}

local function fontPath() return ui.MediaPath and ui.MediaPath("font", C("prdFont") or 1, true) or STANDARD_TEXT_FONT end
local function barPath()
    local tex = C("prdTexture") or 1
    if tex == 1 then return FOREVER_FILL end
    return ui.MediaPath and ui.MediaPath("statusbar", tex, true) or FOREVER_FILL
end

local function setFont(text, size)
    local outline = C("prdFontOutline")
    text:SetFont(fontPath() or STANDARD_TEXT_FONT, size or C("prdFontSize") or 11, outline ~= "" and outline or nil)
    text:SetShadowOffset(outline == "" and 1 or 0, outline == "" and -1 or 0)
end

---------------------------------------------------------------------------------------------------
-- Frames
---------------------------------------------------------------------------------------------------
local root = CreateFrame("Frame", "ForeverStockUIPersonalResource", UIParent)
root:SetFrameStrata("MEDIUM")
root:SetClampedToScreen(true)
root:SetWidth(140)
root:SetHeight(40)
root:SetPoint("CENTER", UIParent, "CENTER", 0, -170)
root:SetAlpha(0)
root:Hide()
PRD.root = root

local function skin(frame, alpha)
    frame:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1, insets = { left = 1, right = 1, top = 1, bottom = 1 } })
    frame:SetBackdropColor(0.04, 0.04, 0.05, alpha or 0.6)
    frame:SetBackdropBorderColor(0, 0, 0, 1)
end

local function newText(parent, layer)
    local text = parent:CreateFontString(nil, layer or "OVERLAY")
    text:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
    return text
end

-- A bordered status bar. `smooth` bars glide to their target value on the driver.
local smoothBars = {}
local function newBar(parent, smooth)
    local holder = CreateFrame("Frame", nil, parent)
    skin(holder)
    local bar = CreateFrame("StatusBar", nil, holder)
    bar:SetPoint("TOPLEFT", 1, -1)
    bar:SetPoint("BOTTOMRIGHT", -1, 1)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)
    bar:SetStatusBarTexture(WHITE)
    bar.bg = bar:CreateTexture(nil, "BACKGROUND")
    bar.bg:SetAllPoints()
    bar.bg:SetTexture(WHITE)
    bar.target, bar.current = 0, 0
    holder.bar = bar
    holder.text = newText(bar)
    holder.text:SetPoint("CENTER", bar, "CENTER", 0, 0)
    if smooth then smoothBars[#smoothBars + 1] = bar end
    return holder
end

-- A soft glow around a frame (critical health, max combo points, proc icons).
local function newGlow(parent, size)
    local glow = CreateFrame("Frame", nil, parent)
    glow:SetPoint("TOPLEFT", -(size or 2), size or 2)
    glow:SetPoint("BOTTOMRIGHT", size or 2, -(size or 2))
    glow:SetBackdrop({ edgeFile = WHITE, edgeSize = size or 2 })
    glow:SetFrameLevel(parent:GetFrameLevel() + 5)
    glow:Hide()
    return glow
end

-- Aura strip -------------------------------------------------------------------------------------
-- The strip lives in its own holder (child of UIParent, shown and scaled with root) so it can keep its
-- opacity while the rest of the panel fades at full health and power (prdAuraKeepVisible). 3.3.5 has no
-- SetIgnoreParentAlpha, so a child of root could never be more opaque than root itself.
local auraHolder = CreateFrame("Frame", nil, UIParent)
auraHolder:SetFrameStrata("MEDIUM")
auraHolder:SetAllPoints(root)
auraHolder:SetAlpha(0)
auraHolder:Hide()
PRD.auraHolder = auraHolder
root:HookScript("OnShow", function() auraHolder:Show() end)
root:HookScript("OnHide", function() auraHolder:Hide() end)
hooksecurefunc(root, "SetScale", function(_, scale) auraHolder:SetScale(scale) end)   -- Edit Mode scales root too
local auraStrip = CreateFrame("Frame", nil, auraHolder)
auraStrip:SetHeight(24)
local auraIcons = {}
PRD.auraIcons = auraIcons

local function auraIcon(index)
    local icon = auraIcons[index]
    if icon then return icon end
    icon = CreateFrame("Button", nil, auraStrip)
    skin(icon, 1)
    icon.texture = icon:CreateTexture(nil, "ARTWORK")
    icon.texture:SetPoint("TOPLEFT", 1, -1)
    icon.texture:SetPoint("BOTTOMRIGHT", -1, 1)
    icon.texture:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon.cooldown = CreateFrame("Cooldown", nil, icon, "CooldownFrameTemplate")
    icon.cooldown:SetAllPoints(icon.texture)
    if icon.cooldown.SetDrawEdge then icon.cooldown:SetDrawEdge(false) end
    icon.cooldown.noCooldownCount = true   -- OmniCC and friends: we draw our own timer
    local top = CreateFrame("Frame", nil, icon)
    top:SetAllPoints()
    top:SetFrameLevel(icon.cooldown:GetFrameLevel() + 2)
    icon.timer = newText(top)
    icon.timer:SetPoint("BOTTOM", icon, "BOTTOM", 0, 1)
    icon.count = newText(top)
    icon.count:SetPoint("TOPRIGHT", icon, "TOPRIGHT", -1, -1)
    icon.glow = newGlow(icon, 2)
    icon:EnableMouse(PRD.auraMouseOn or false)
    icon:SetScript("OnEnter", function(self)
        if not self.auraIndex and not self.spellId then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        if self.auraIndex then
            GameTooltip:SetUnitBuff("player", self.auraIndex)
        else
            GameTooltip:SetHyperlink("spell:" .. self.spellId)
        end
        GameTooltip:Show()
    end)
    icon:SetScript("OnLeave", function() GameTooltip:Hide() end)
    auraIcons[index] = icon
    return icon
end

-- Health ------------------------------------------------------------------------------------------
local function applyChamferChrome(holder)
    if holder.SetBackdrop then holder:SetBackdrop(nil) end
    holder.bar:ClearAllPoints()
    holder.bar:SetPoint("TOPLEFT", 1, -1)
    holder.bar:SetPoint("BOTTOMRIGHT", -1, 1)

    local under = CreateFrame("Frame", nil, holder)
    under:SetFrameLevel(max(0, holder:GetFrameLevel() - 1))
    under:SetAllPoints(holder)
    local track = under:CreateTexture(nil, "BACKGROUND")
    track:SetTexture(MID_ART .. "uicastingbar-backgrounds")
    track:SetTexCoord(0, 420 / 512, 59 / 128, 83 / 128)
    track:SetVertexColor(0.22, 0.20, 0.18, 0.95)
    track:SetPoint("TOPLEFT", -1, 1)
    track:SetPoint("BOTTOMRIGHT", 1, -1)

    local sheen = holder.bar:CreateTexture(nil, "ARTWORK")
    sheen:SetTexture(WHITE)
    sheen:SetHeight(1)
    sheen:SetPoint("TOPLEFT", holder.bar, "TOPLEFT", 1, -1)
    sheen:SetPoint("TOPRIGHT", holder.bar, "TOPRIGHT", -1, -1)
    sheen:SetVertexColor(1, 1, 1, 0.16)

    local top = CreateFrame("Frame", nil, holder)
    top:SetFrameLevel(holder:GetFrameLevel() + 3)
    top:SetAllPoints(holder)
    -- Keep the bevels fixed when the width changes. Only stretch the straight section.
    local function rimSlice(layer, left, right)
        local tex = top:CreateTexture(nil, layer)
        tex:SetTexture(MID_ART .. "uicastingbarborder-atlas")
        tex:SetTexCoord(left / 512, right / 512, 0, 0.0625)
        return tex
    end
    local function rimPiece(left, right)
        local tex = rimSlice("BORDER", left, right)
        tex:SetVertexColor(0.92, 0.87, 0.76, 1)
        if holder.criticalRim then
            local glow = rimSlice("ARTWORK", left, right)
            glow:SetAllPoints(tex)
            glow:SetBlendMode("BLEND")
            glow:Hide()
            holder.criticalRim[#holder.criticalRim + 1] = glow
        end
        return tex
    end
    local left, rim, right = rimPiece(0, 14), rimPiece(14, 414), rimPiece(414, 428)
    left:SetPoint("TOPLEFT", -2, 1)
    left:SetPoint("BOTTOMLEFT", -2, -1)
    right:SetPoint("TOPRIGHT", 2, 1)
    right:SetPoint("BOTTOMRIGHT", 2, -1)
    rim:SetPoint("TOPLEFT", left, "TOPRIGHT", 0, 0)
    rim:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT", 0, 0)
    holder.rimLeft, holder.rimRight = left, right

    holder.text:SetParent(top)
    holder.text:SetDrawLayer("OVERLAY")
    holder.pctText = newText(top)
    holder.text:SetTextColor(1, 0.95, 0.84)
    holder.pctText:SetTextColor(1, 0.95, 0.84)
    holder.pctText:Hide()
    holder.rim = rim
    return top
end

local health = newBar(root, true)
health.criticalRim = {}
local healthChrome = applyChamferChrome(health)
PRD.health = health
health.heal = health.bar:CreateTexture(nil, "ARTWORK")
health.heal:SetTexture(WHITE)
health.heal:Hide()
health.absorb = health.bar:CreateTexture(nil, "ARTWORK")
health.absorb:SetTexture(WHITE)
health.absorb:SetDesaturated(true)
health.absorb:Hide()
health.shieldGlow = healthChrome:CreateTexture(nil, "OVERLAY")
health.shieldGlow:SetTexture(MID_ART .. "uicastingbar-Edge")
health.shieldGlow:SetDesaturated(true)
health.shieldGlow:SetTexCoord(9 / 32, 23 / 32, 4 / 64, 60 / 64)
health.shieldGlow:SetBlendMode("ADD")
health.shieldGlow:SetWidth(5)
health.shieldGlow:Hide()
health.text:SetDrawLayer("OVERLAY")

-- Power -------------------------------------------------------------------------------------------
local power = newBar(root, true)
applyChamferChrome(power)
PRD.power = power
power.spark = power.bar:CreateTexture(nil, "OVERLAY")
power.spark:SetTexture("Interface\\CastingBar\\UI-CastingBar-Spark")
power.spark:SetBlendMode("ADD")
power.spark:SetWidth(10)
power.spark:Hide()

local druidMana = newBar(root, true)
applyChamferChrome(druidMana)
PRD.druidMana = druidMana
druidMana.text:Hide()

-- Class module: up to 6 cells (combo, runes, totems, stacks) ---------------------------------------
local classFrame = CreateFrame("Frame", nil, root)
PRD.classFrame = classFrame
-- The bars sit above the class row, so even a glow of a cell never covers them.
classFrame:SetFrameLevel(root:GetFrameLevel() + 1)
health:SetFrameLevel(root:GetFrameLevel() + 4)
power:SetFrameLevel(root:GetFrameLevel() + 4)
druidMana:SetFrameLevel(root:GetFrameLevel() + 4)
local cells = {}
PRD.cells = cells
local function cell(index)
    local c = cells[index]
    if c then return c end
    c = newBar(classFrame, false)
    if c.SetBackdrop then c:SetBackdrop(nil) end
    c.bar:SetAlpha(0)
    c.orbSocket = c:CreateTexture(nil, "BACKGROUND")
    c.orbSocket:SetTexture(COMBO_ART)
    c.orbSocket:SetTexCoord(1 / 64, 25 / 64, 1 / 32, 25 / 32)
    c.orbSocket:SetAllPoints(c)

    c.orbGem = c:CreateTexture(nil, "ARTWORK")
    c.orbGem:SetTexture(COMBO_ART)
    c.orbGem:SetTexCoord(32 / 64, 48 / 64, 1 / 32, 18 / 32)
    c.orbGem:SetPoint("CENTER", c, "CENTER", 0, 0)
    c.orbGem:Hide()

    c.runeIcon = c:CreateTexture(nil, "ARTWORK")
    c.runeIcon:SetTexture(RUNE_ART)
    c.runeIcon:SetPoint("CENTER", c, "CENTER", 0, 0)
    c.runeIcon:Hide()

    c.icon = c:CreateTexture(nil, "ARTWORK")
    c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    c.icon:SetPoint("CENTER", c, "CENTER", 0, 0)
    c.icon:Hide()

    c.cooldown = CreateFrame("Cooldown", nil, c, "CooldownFrameTemplate")
    c.cooldown:SetAllPoints(c)
    if c.cooldown.SetDrawEdge then c.cooldown:SetDrawEdge(false) end
    c.cooldown.noCooldownCount = true
    c.cooldown:Hide()

    c.orbRing = c:CreateTexture(nil, "OVERLAY")
    c.orbRing:SetTexture(RUNE_RING)
    c.orbRing:SetPoint("TOPLEFT", -2, 2)
    c.orbRing:SetPoint("BOTTOMRIGHT", 2, -2)
    c.orbRing:Hide()

    local top = CreateFrame("Frame", nil, c)
    top:SetAllPoints(c)
    top:SetFrameLevel(c.cooldown:GetFrameLevel() + 2)
    c.text:SetParent(top)
    c.text:ClearAllPoints()
    c.text:SetPoint("CENTER", c, "CENTER", 0, 0)

    c.glow = newGlow(c, 1)
    if c.glow.SetBackdrop then c.glow:SetBackdrop(nil) end
    c.glowTex = c.glow:CreateTexture(nil, "OVERLAY")
    c.glowTex:SetTexture(COMBO_ART)
    c.glowTex:SetTexCoord(32 / 64, 48 / 64, 1 / 32, 18 / 32)
    c.glowTex:SetBlendMode("ADD")
    c.glowTex:SetAllPoints(c)

    c:EnableMouse(false)
    c:SetScript("OnEnter", function(self)
        if self.totemSlot and GameTooltip.SetTotem then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetTotem(self.totemSlot)
            GameTooltip:Show()
        end
    end)
    c:SetScript("OnLeave", function() GameTooltip:Hide() end)
    cells[index] = c
    return c
end
for i = 1, 6 do cell(i) end
local classLabel = newText(classFrame)   -- soul shard counter
classLabel:SetPoint("LEFT", classFrame, "RIGHT", 4, 0)
PRD.classLabel = classLabel


---------------------------------------------------------------------------------------------------
-- State
---------------------------------------------------------------------------------------------------
local state = {
    combat = false, hostile = false, mouse = false, busy = false,
    powerType = 0, lastPower = nil, energyTick = nil, tickGap = nil, fiveStart = nil,
    critical = false, criticalFlash = 0, shield = false, absorb = 0, heal = 0, healthMax = 0,
    runesBusy = false, totemsBusy = false, timedAuras = false, combo = 0,
    alpha = 0, targetAlpha = 0, stacks = 0,
}
PRD.state = state
PRD.test = false

local function enabled() return C("prdEnabled") ~= false end

---------------------------------------------------------------------------------------------------
-- Health
---------------------------------------------------------------------------------------------------
local healComm
PRD.healSource = UnitGetIncomingHeals and "api" or nil

function PRD.IncomingHeals()
    if UnitGetIncomingHeals then return UnitGetIncomingHeals("player") or 0 end
    if healComm then
        local guid = UnitGUID("player")
        local amount = guid and healComm:GetHealAmount(guid, healComm.ALL_HEALS, GetTime() + 4)
        return (amount or 0) * (healComm:GetHealModifier(guid) or 1)
    end
    return 0
end

function PRD.Absorbs()
    if UnitGetTotalAbsorbs then return UnitGetTotalAbsorbs("player") or 0 end
    return 0
end

local function healthValues()
    if PRD.test then return 72, 100, 12, 8 end
    local cur, most = UnitHealth("player") or 0, UnitHealthMax("player") or 0
    return cur, most, PRD.IncomingHeals(), PRD.Absorbs()
end

-- New value of a bar: set at once, or glide there on the driver. The driver must be started here: it
-- used to start only when the opacity changed, so a fully visible panel (combat, target) froze its bars.
function PRD.SetBarTarget(bar, fraction)
    fraction = max(0, min(1, fraction or 0))
    bar.target = fraction
    if not C("prdSmooth") then
        bar.current = fraction
        bar:SetValue(fraction)
    elseif abs(fraction - (bar.current or 0)) > 0.0005 then
        PRD.Run()
    else
        bar.current = fraction
        bar:SetValue(fraction)
    end
end

local function placeOverlay(texture, anchor, offset, width)
    if width < 1 then texture:Hide() return 0 end
    texture:ClearAllPoints()
    texture:SetPoint("TOPLEFT", anchor, "TOPRIGHT", offset, 0)
    texture:SetPoint("BOTTOMLEFT", anchor, "BOTTOMRIGHT", offset, 0)
    texture:SetWidth(width)
    texture:Show()
    return width
end

function PRD.ColorHealth(fraction)
    local mode = C("prdHealthColorMode")
    local r, g, b
    if mode == "gradient" then
        r, g, b = PRD.GradientColor(fraction)
    elseif mode == "custom" then
        r, g, b = rgb(C("prdHealthColor"), { 0.2, 0.8, 0.2 })
    else
        r, g, b = PRD.ClassColor()
    end
    health.bar:SetStatusBarColor(r, g, b)
    health.bar.bg:SetVertexColor(r * 0.14, g * 0.14, b * 0.14, 0.88)
end

local function applyBarText(holder, mode, cur, most)
    if mode == "none" or not most or most <= 0 then
        holder.text:SetText("")
        if holder.pctText then holder.pctText:SetText(""); holder.pctText:Hide() end
        return
    end
    if (mode == "blizzard" or mode == "split") and holder.pctText then
        holder.text:SetText(tostring(floor((cur or 0) + 0.5)))
        holder.pctText:SetText(floor((cur or 0) / most * 100 + 0.5) .. "%")
        -- Allow for both insets, the rim and a small gap between the numbers.
        local available = (C("prdWidth") or 140) - 22 - holder.pctText:GetStringWidth()
        if holder.text:GetStringWidth() > available then holder.text:SetText(PRD.Short(cur)) end
        shown(holder.pctText, holder.text:GetStringWidth() <= available)
        return
    end
    holder.text:SetText(PRD.FormatValue(mode, cur, most))
    if holder.pctText then holder.pctText:SetText(""); holder.pctText:Hide() end
end

local function layoutHealthOverlays()
    local bar = health.bar
    local width, most = bar:GetWidth() or 0, state.healthMax
    local fill = bar:GetStatusBarTexture()
    -- Account for the visible fill while it moves towards the latest health value.
    local missing = width * (1 - max(bar.current, bar.target))
    local shield = most > 0 and (state.absorb > 0 or state.shield)
    local used = 0
    if shield and C("prdShield") then
        local absorbWidth = state.absorb > 0 and width * state.absorb / most or 8
        used = placeOverlay(health.absorb, fill, 0, min(absorbWidth, missing))
    else
        health.absorb:Hide()
    end
    if shield then
        local edge = bar.target >= 1 and bar or fill
        local glow = health.shieldGlow
        glow:ClearAllPoints()
        glow:SetPoint("TOP", edge, "TOPRIGHT", 0, 3)
        glow:SetPoint("BOTTOM", edge, "BOTTOMRIGHT", 0, -3)
        glow:Show()
    else
        health.shieldGlow:Hide()
    end
    if C("prdHealPrediction") and most > 0 then
        placeOverlay(health.heal, fill, used, min(width * state.heal / most, missing - used))
    else
        health.heal:Hide()
    end
end

local function updateShieldColor()
    local r, g, b, a = rgb(C("prdShieldColor"), { 0.85, 0.95, 1, 0.6 })
    if state.shieldColor and not PRD.test then r, g, b = unpack(state.shieldColor) end
    local opacity = a or 0.6
    health.absorb:SetVertexColor(r, g, b, opacity)
    health.shieldGlow:SetVertexColor(r, g, b, min(1, opacity * 1.15))
end

function PRD.UpdateHealth()
    local cur, most, heal, absorb = healthValues()
    local fraction = most > 0 and cur / most or 0
    local bar = health.bar
    PRD.SetBarTarget(bar, fraction)
    PRD.ColorHealth(fraction)
    applyBarText(health, C("prdHealthText") or "blizzard", cur, most)
    state.healthMax, state.heal, state.absorb = most, heal, absorb
    updateShieldColor()
    layoutHealthOverlays()
    -- Critical health: a short pulse when crossing the threshold, then a steady soft edge.
    local critical = most > 0 and fraction * 100 < (C("prdCritical") or 30) and not UnitIsDeadOrGhost("player")
    if PRD.test then critical = false end
    if critical and not state.critical and C("prdCriticalGlow") then
        state.criticalFlash = GetTime() + 1.5
        PRD.Wake()
    end
    state.critical = critical
    local visible = critical and C("prdCriticalGlow")
    for _, piece in ipairs(health.criticalRim) do shown(piece, visible) end
    PRD.Evaluate()
end

---------------------------------------------------------------------------------------------------
-- Power
---------------------------------------------------------------------------------------------------
local function powerValues()
    if PRD.test then return 60, 100, UnitPowerType("player") or 0 end
    local kind = UnitPowerType("player") or 0
    return UnitPower("player", kind) or 0, UnitPowerMax("player", kind) or 0, kind
end

-- Rage and runic power rest at 0; mana, energy and focus at the maximum.
function PRD.PowerAtRest(kind, cur, most)
    if kind == 1 or kind == 6 then return cur <= 0 end
    return most <= 0 or cur >= most
end

function PRD.UpdatePower()
    local cur, most, kind = powerValues()
    local now = GetTime()
    if kind ~= state.powerType then
        state.powerType, state.lastPower, state.energyTick = kind, nil, nil
        PRD.Layout()   -- the druid mana bar comes and goes with the form
        PRD.UpdateClass()
    end
    local last = state.lastPower
    if not PRD.test and last then
        if kind == 3 and cur > last and cur - last >= 8 then
            if state.energyTick then
                local gap = now - state.energyTick
                if gap > 1.5 and gap < 2.6 then state.tickGap = gap end
            end
            state.energyTick = now
        elseif kind == 0 and cur < last then
            state.fiveStart = now
        end
    end
    state.lastPower = cur
    local bar = power.bar
    local fraction = most > 0 and cur / most or 0
    PRD.SetBarTarget(bar, fraction)
    local color = PRD.powerColors[kind] or PRD.powerColors[0]
    local r, g, b = color[1], color[2], color[3]
    if C("prdPowerColorMode") == "custom" then r, g, b = rgb(C("prdPowerColor"), color) end
    bar:SetStatusBarColor(r, g, b)
    bar.bg:SetVertexColor(r * 0.14, g * 0.14, b * 0.14, 0.88)
    applyBarText(power, C("prdPowerText") or "blizzard", cur, most)
    state.powerRest = PRD.PowerAtRest(kind, cur, most)
    PRD.UpdateDruidMana()
    PRD.Evaluate()
end

function PRD.DruidManaVisible()
    return playerClass == "DRUID" and C("prdDruidMana") and C("prdShowPower") and (state.powerType ~= 0 or false)
end

function PRD.UpdateDruidMana()
    if not PRD.DruidManaVisible() then
        state.druidRest = true
        return
    end
    local cur, most = UnitPower("player", 0) or 0, UnitPowerMax("player", 0) or 0
    if PRD.test then cur, most = 80, 100 end
    local bar = druidMana.bar
    PRD.SetBarTarget(bar, most > 0 and cur / most or 0)
    local c = PRD.powerColors[0]
    bar:SetStatusBarColor(c[1], c[2], c[3])
    bar.bg:SetVertexColor(c[1] * 0.14, c[2] * 0.14, c[3] * 0.14, 0.88)
    state.druidRest = most <= 0 or cur >= most
end

-- The spark: energy ticks every 2 s (measured gap when known), the five second rule after mana spend.
function PRD.SparkPosition(now)
    local kind = state.powerType
    if kind == 3 and C("prdEnergyTick") then
        if PRD.test then return (now % 2) / 2 end
        if not state.energyTick or state.powerRest then return nil end
        local gap = state.tickGap or 2
        return ((now - state.energyTick) % gap) / gap
    elseif kind == 0 and C("prdFiveSecond") then
        if PRD.test then return (now % 5) / 5 end
        if not state.fiveStart then return nil end
        local t = now - state.fiveStart
        if t >= 5 then state.fiveStart = nil return nil end
        return t / 5
    end
    return nil
end

---------------------------------------------------------------------------------------------------
-- Class module
---------------------------------------------------------------------------------------------------
-- Which block the class module shows right now: "combo", "runes", "totems", "stacks" or nil.
function PRD.ClassMode()
    if not C("prdShowClass") then return nil end
    if playerClass == "ROGUE" then return "combo" end
    if playerClass == "DRUID" and state.powerType == 3 then return "combo" end
    if playerClass == "DEATHKNIGHT" and C("prdRunes") then return "runes" end
    if playerClass == "SHAMAN" and C("prdTotems") then return "totems" end
    if C("prdStacks") and PRD.StackInfo() then return "stacks" end
    return nil
end

local auraCounts = {}   -- name -> stacks (1 for unstacked auras) from the last scan, helpful and harmful
local harmfulCounts = {}
PRD.auraCounts = auraCounts

-- The tracked stack aura: { name, count, max, icon } or nil.
function PRD.StackInfo()
    local custom = C("prdStackCustom")
    if type(custom) == "string" and custom:match("%S") then
        local id = tonumber(custom)
        local name = id and spellName(id) or custom:gsub("^%s+", ""):gsub("%s+$", "")
        local count = auraCounts[name] or harmfulCounts[name] or 0
        if PRD.test then count = 3 end
        return { name = name, count = count, max = max(1, min(10, C("prdStackCustomMax") or 5)) }
    end
    local list = PRD.stackSets[playerClass]
    if not list then return nil end
    local first
    for _, entry in ipairs(list) do
        if entry.shards then
            local count = GetItemCount and GetItemCount(entry.shards) or 0
            if PRD.test then count = 12 end
            return { shards = true, count = count, icon = GetItemIcon and GetItemIcon(entry.shards) }
        end
        local name = spellName(entry.id)
        if name then
            local count = (entry.harmful and harmfulCounts[name]) or auraCounts[name]
            local info = { name = name, count = count or 0, max = max(entry.max, count or 0) }
            if count then return info end
            first = first or info
        end
    end
    if first and PRD.test then first.count = min(first.max, 3) end
    return first
end

local function comboPoints()
    if PRD.test then return 4 end
    local unit = (UnitHasVehicleUI and UnitHasVehicleUI("player")) and "vehicle" or "player"
    return GetComboPoints and GetComboPoints(unit, "target") or 0
end

local testRunes = { { 1, 0, true }, { 1, 0.4, false }, { 2, 0, true }, { 2, 0, true }, { 4, 0, true }, { 3, 0.7, false } }
local testTotems = { { 3599, 0.8 }, { 8075, 0.55 }, { 5675, 0.3 }, { 8512, 0.9 } }

local function layoutCells(count)
    local width = C("prdWidth") or classFrame:GetWidth() or 0
    local sz = max(14, min(28, C("prdClassHeight") or 18))
    local gap = max(2, C("prdCellGap") or 4)
    local totalW = count > 0 and (count * sz + gap * (count - 1)) or 0
    local startX = floor((width - totalW) / 2 + 0.5)
    for i = 1, #cells do
        local c = cells[i]
        if i <= count then
            c:ClearAllPoints()
            c:SetPoint("LEFT", classFrame, "LEFT", startX + (i - 1) * (sz + gap), 0)
            c:SetSize(sz, sz)
            c.orbGem:SetSize(sz * 0.68, sz * 0.72)
            c:Show()
        else
            c:Hide()
        end
        c.totemSlot = nil
        c.orbGem:Hide()
        c.runeIcon:Hide()
        c.orbRing:Hide()
        c.cooldown:Hide()
        c.icon:Hide()
        c.text:SetText("")
        c.glow:Hide()
    end
end

function PRD.UpdateCombo()
    local points = comboPoints()
    state.combo = points
    layoutCells(5)
    local full = points >= 5
    local r, g, b = rgb(C("prdComboColor"), { 1, 0.85, 0.25 })
    local mr, mg, mb = rgb(C("prdComboMaxColor"), { 1, 0.35, 0.15 })
    for i = 1, 5 do
        local c = cells[i]
        local active = i <= points
        c.bar:SetValue(active and 1 or 0)
        if full then c.bar:SetStatusBarColor(mr, mg, mb) else c.bar:SetStatusBarColor(r, g, b) end
        c.bar.bg:SetVertexColor(0.12, 0.12, 0.12, 0.8)
        c.orbSocket:SetVertexColor(active and 1 or 0.55, active and 1 or 0.55, active and 1 or 0.55, 1)
        if active then
            if full then
                c.orbGem:SetVertexColor(mr, mg, mb, 1)
            else
                c.orbGem:SetVertexColor(r, g, b, 1)
            end
            c.orbGem:Show()
        else
            c.orbGem:Hide()
        end
        if full then
            c.glow:SetBackdropBorderColor(mr, mg, mb, 0.8)
            c.glowTex:SetVertexColor(mr, mg, mb, 0.55)
        end
        shown(c.glow, full)
    end
end

function PRD.UpdateRunes()
    layoutCells(6)
    local order = PRD.runeOrders[C("prdRuneOrder") or "buf"] or PRD.runeOrders.buf
    local now = GetTime()
    local busy = false
    local showTimer = C("prdRuneTimer")
    local sz = max(14, min(28, C("prdClassHeight") or 18))
    local rh = sz * 0.72
    local rw = rh * (17 / 26)
    for i = 1, 6 do
        local slot = order[i]
        local c = cells[i]
        local kind, progress, ready, rStart, rDur
        if PRD.test then
            local t = testRunes[slot]
            kind, progress, ready = t[1], t[2], t[3]
            if not ready then rStart, rDur = now - progress * 10, 10 end
        else
            kind = GetRuneType and GetRuneType(slot) or 1
            local start, duration, isReady = GetRuneCooldown(slot)
            ready = isReady
            rStart, rDur = start, duration
            progress = 0
            if not isReady and start and duration and duration > 0 then
                progress = max(0, min(1, (now - start) / duration))
                if showTimer then c.text:SetText(PRD.FormatTime(start + duration - now)) end
            end
        end
        local color = PRD.runeColors[kind] or PRD.runeColors[1]
        c.orbSocket:SetVertexColor(0.22, 0.22, 0.25, 0.95)
        local uv = RUNE_UVS[kind] or RUNE_UVS[1]
        c.runeIcon:SetTexCoord(uv[1], uv[2], uv[3], uv[4])
        c.runeIcon:SetSize(rw, rh)
        c.runeIcon:Show()
        c.orbRing:Show()
        if ready then
            c.bar:SetValue(1)
            c.bar:SetStatusBarColor(color[1], color[2], color[3])
            c.runeIcon:SetVertexColor(1, 1, 1, 1)
            c.orbRing:SetVertexColor(color[1], color[2], color[3], 1)
            c.cooldown:Hide()
            c.text:SetText("")
        else
            busy = true
            c.bar:SetValue(progress)
            c.bar:SetStatusBarColor(color[1] * 0.55, color[2] * 0.55, color[3] * 0.55)
            c.runeIcon:SetVertexColor(0.45, 0.45, 0.45, 0.85)
            c.orbRing:SetVertexColor(color[1] * 0.45, color[2] * 0.45, color[3] * 0.45, 0.85)
            if rStart and rDur and rDur > 0 and c.cooldown.SetCooldown then
                c.cooldown:SetCooldown(rStart, rDur)
                c.cooldown:Show()
            else
                c.cooldown:Hide()
            end
        end
        c.bar.bg:SetVertexColor(color[1] * 0.15, color[2] * 0.15, color[3] * 0.15, 0.9)
    end
    state.runesBusy = busy and not PRD.test
    if busy then PRD.Run() end
end

function PRD.UpdateTotems()
    layoutCells(4)
    local now = GetTime()
    local any = false
    local showTimer = C("prdTotemTimer")
    local sz = max(14, min(28, C("prdClassHeight") or 18))
    for i, slot in ipairs(PRD.totemOrder) do
        local c = cells[i]
        local color = PRD.totemColors[slot]
        local have, name, start, duration, icon
        if PRD.test then
            local t = testTotems[i]
            local _, _, texture = GetSpellInfo(t[1])
            have, icon, duration, start = true, texture, 100, now - 100 * (1 - t[2])
        elseif GetTotemInfo then
            have, name, start, duration, icon = GetTotemInfo(slot)
        end
        c.totemSlot = slot
        local active = have and duration and duration > 0 and icon and icon ~= ""
        c.orbSocket:SetVertexColor(active and 0.9 or 0.35, active and 0.9 or 0.35, active and 0.9 or 0.35, 1)
        if active then
            any = true
            local left = start + duration - now
            c.bar:SetValue(max(0, min(1, left / duration)))
            c.bar:SetStatusBarColor(color[1], color[2], color[3])
            c.icon:ClearAllPoints()
            c.icon:SetPoint("CENTER", c, "CENTER", 0, 0)
            c.icon:SetSize(sz * 0.68, sz * 0.68)
            c.icon:SetTexture(icon)
            c.icon:Show()
            c.orbRing:SetVertexColor(color[1], color[2], color[3], 1)
            c.orbRing:Show()
            if c.cooldown.SetCooldown then
                c.cooldown:SetCooldown(start, duration)
                c.cooldown:Show()
            end
            c.text:SetText(showTimer and PRD.FormatTime(left) or "")
        else
            c.bar:SetValue(0)
            c.icon:Hide()
            c.orbRing:Hide()
            c.cooldown:Hide()
            c.text:SetText("")
        end
        c.bar.bg:SetVertexColor(color[1] * 0.15, color[2] * 0.15, color[3] * 0.15, 0.9)
    end
    state.totemsBusy = any and not PRD.test
    if any then PRD.Run() end
end

function PRD.UpdateStacks()
    local info = PRD.StackInfo()
    classLabel:SetText("")
    if not info then layoutCells(0) state.stacks = 0 return end
    state.stacks = info.count or 0
    if info.shards then
        layoutCells(0)
        classLabel:ClearAllPoints()
        classLabel:SetPoint("CENTER", classFrame, "CENTER", 0, 0)
        classLabel:SetText((info.icon and ("|T" .. info.icon .. ":0|t ") or "") .. info.count)
        return
    end
    local count = min(info.max, info.count)
    layoutCells(info.max)
    -- No stacks: the row stays (the panel does not jump) but shows nothing.
    classFrame:SetAlpha((count <= 0 and C("prdStackHideEmpty")) and 0 or 1)
    local r, g, b = rgb(C("prdStackColor"), { 0.3, 0.75, 1 })
    local mr, mg, mb = rgb(C("prdComboMaxColor"), { 1, 0.35, 0.15 })
    local full = count >= info.max
    for i = 1, info.max do
        local c = cells[i]
        local active = i <= count
        c.bar:SetValue(active and 1 or 0)
        if full then c.bar:SetStatusBarColor(mr, mg, mb) else c.bar:SetStatusBarColor(r, g, b) end
        c.bar.bg:SetVertexColor(0.12, 0.12, 0.12, 0.8)
        c.orbSocket:SetVertexColor(active and 1 or 0.55, active and 1 or 0.55, active and 1 or 0.55, 1)
        if active then
            if full then
                c.orbGem:SetVertexColor(mr, mg, mb, 1)
            else
                c.orbGem:SetVertexColor(r, g, b, 1)
            end
            c.orbGem:Show()
        else
            c.orbGem:Hide()
        end
        if full then
            c.glow:SetBackdropBorderColor(mr, mg, mb, 0.8)
            c.glowTex:SetVertexColor(mr, mg, mb, 0.55)
        end
        shown(c.glow, full)
    end
end

function PRD.UpdateClass()
    local mode = PRD.ClassMode()
    if mode ~= PRD.classMode then PRD.ResetMouse() end
    PRD.classMode = mode
    state.combo, state.runesBusy, state.totemsBusy, state.stacks = 0, false, false, 0
    classLabel:SetText("")
    classFrame:SetAlpha(1)
    if mode ~= PRD.layoutMode then PRD.Layout() end
    if mode == "combo" then PRD.UpdateCombo()
    elseif mode == "runes" then PRD.UpdateRunes()
    elseif mode == "totems" then PRD.UpdateTotems()
    elseif mode == "stacks" then PRD.UpdateStacks()
    else layoutCells(0) end
    PRD.Evaluate()
end

---------------------------------------------------------------------------------------------------
-- Auras: one scan per UNIT_AURA feeds the strip, the stack tracker and the shield indicator
---------------------------------------------------------------------------------------------------
local userLists = {}
function PRD.RebuildLists()
    userLists.white = PRD.ParseList(C("prdAuraWhitelist"))
    userLists.black = PRD.ParseList(C("prdAuraBlacklist"))
end

-- Whether a helpful aura belongs on the strip.
function PRD.AuraWanted(name, id, duration, caster)
    local s = staticSets()
    if userLists.white and inSet(userLists.white, name, id) then return true end
    if userLists.black and inSet(userLists.black, name, id) then return false end
    if C("prdAuraHideRaid") and inSet(s.raid, name, id) then return false end
    if inSet(s.procs, name, id) or inSet(s.important, name, id) then return true end
    local mode = C("prdAuraFilter") or "smart"
    if mode == "procs" then return false end
    duration = duration or 0
    if duration <= 0 or duration > (C("prdAuraMaxDuration") or 60) then return false end
    if mode == "all" then return true end
    return caster == "player" or caster == "pet" or caster == "vehicle"
end

function PRD.AuraGlows(name, id, count)
    if not C("prdAuraProcGlow") then return false end
    if not inSet(staticSets().procs, name, id) then return false end
    local maelstrom = spellName(53817)
    if id == 53817 or (maelstrom and name == maelstrom) then return (count or 0) >= 5 end
    return true
end

local auraList = {}
PRD.auraList = auraList

function PRD.ScanAuras()
    for k in pairs(auraCounts) do auraCounts[k] = nil end
    for k in pairs(harmfulCounts) do harmfulCounts[k] = nil end
    for i = #auraList, 1, -1 do auraList[i] = nil end
    local s = staticSets()
    local shieldColor, newestShield
    local strip = C("prdShowAuras")
    for i = 1, 40 do
        local name, _, icon, count, _, duration, expires, caster, _, _, id = UnitBuff("player", i)
        if not name then break end
        auraCounts[name] = (count and count > 0) and count or 1
        local color = inSet(s.shields, name, id)
        if color then
            local applied = (duration or 0) > 0 and (expires or 0) > 0 and expires - duration or -math.huge
            if not newestShield or applied > newestShield then
                shieldColor, newestShield = color, applied
            end
        end
        if strip and PRD.AuraWanted(name, id, duration, caster) then
            auraList[#auraList + 1] = { index = i, name = name, icon = icon, count = count or 0, duration = duration or 0,
                expires = expires or 0, id = id, glow = PRD.AuraGlows(name, id, count) }
        end
    end
    for i = 1, 40 do
        local name, _, _, count = UnitDebuff("player", i)
        if not name then break end
        harmfulCounts[name] = (count and count > 0) and count or 1
    end
    state.shield, state.shieldColor = shieldColor ~= nil, shieldColor
    table.sort(auraList, function(a, b)
        if a.glow ~= b.glow then return a.glow end
        local ea = a.expires > 0 and a.expires or math.huge
        local eb = b.expires > 0 and b.expires or math.huge
        if ea ~= eb then return ea < eb end
        return a.index < b.index
    end)
end

function PRD.UpdateAuras()
    if PRD.test then
        for i = #auraList, 1, -1 do auraList[i] = nil end
        local now = GetTime()
        for i, sample in ipairs(PRD.sampleAuras) do
            local name, _, icon = GetSpellInfo(sample.id)
            auraList[i] = { name = name, icon = icon or "Interface\\Icons\\INV_Misc_QuestionMark", count = sample.count or 0,
                duration = sample.duration, expires = now + sample.left, id = sample.id,
                glow = sample.glow and C("prdAuraProcGlow") }
        end
    else
        PRD.ScanAuras()
    end
    local limit = C("prdShowAuras") and (C("prdAuraCount") or 6) or 0
    local size = C("prdAuraSize") or 24
    local gap = 2
    local count = min(limit, #auraList)
    local total = count * size + max(0, count - 1) * gap
    local timed = false
    for i = 1, max(count, #auraIcons) do
        local data = i <= count and auraList[i]
        local icon = data and auraIcon(i) or auraIcons[i]
        if data then
            icon:SetWidth(size)
            icon:SetHeight(size)
            icon:ClearAllPoints()
            icon:SetPoint("BOTTOMLEFT", auraStrip, "BOTTOM", -total / 2 + (i - 1) * (size + gap), 0)
            icon.texture:SetTexture(data.icon)
            icon.auraIndex = data.index
            icon.spellId = data.id
            icon.data = data
            icon.count:SetText((data.count or 0) > 1 and data.count or "")
            setFont(icon.count, max(8, floor(size * 0.42)))
            setFont(icon.timer, max(8, floor(size * 0.38)))
            if data.duration > 0 and data.expires > 0 then
                icon.cooldown:SetCooldown(data.expires - data.duration, data.duration)
                icon.cooldown:Show()
                timed = true
            else
                icon.cooldown:Hide()
                icon.timer:SetText("")
            end
            shown(icon.cooldown, C("prdAuraSwipe") and data.duration > 0)
            local gr, gg, gb = rgb(C("prdAuraGlowColor"), { 1, 0.85, 0.2 })
            icon.glow:SetBackdropBorderColor(gr, gg, gb, 1)
            shown(icon.glow, data.glow)
            icon:SetBackdropBorderColor(0, 0, 0, 1)
            icon:Show()
        elseif icon then
            icon.data, icon.auraIndex, icon.spellId = nil, nil, nil
            icon:Hide()
        end
    end
    state.timedAuras = timed and C("prdAuraTimer")
    if state.timedAuras or (count > 0 and C("prdAuraProcGlow")) then PRD.Run() end
    if C("prdShowClass") and not PRD.inClassUpdate then
        local mode = PRD.ClassMode()
        if mode ~= PRD.classMode then PRD.UpdateClass() elseif mode == "stacks" then PRD.UpdateStacks() end
    end
    PRD.Evaluate()
end

---------------------------------------------------------------------------------------------------
-- Visibility: wake triggers, fade and click-through
---------------------------------------------------------------------------------------------------
function PRD.Busy()
    if PRD.test then return true end
    local cur, most = UnitHealth("player") or 0, UnitHealthMax("player") or 0
    if most > 0 and cur < most and not UnitIsDeadOrGhost("player") then return true end
    if C("prdShowHealth") and health.shieldGlow:IsShown() then return true end
    if C("prdShowPower") and state.powerRest == false then return true end
    if PRD.DruidManaVisible() and state.druidRest == false then return true end
    if (state.combo or 0) > 0 or state.runesBusy or state.totemsBusy then return true end
    return false
end

function PRD.WantedAlpha()
    if PRD.test or PRD.editing then return 1 end
    if not C("prdFade") then return (C("prdAlphaCombat") or 100) / 100 end
    if state.combat then return (C("prdAlphaCombat") or 100) / 100 end
    if state.hostile then return (C("prdAlphaTarget") or 100) / 100 end
    if state.mouse or PRD.Busy() or GetTime() < (state.criticalFlash or 0) then
        return (C("prdAlphaActive") or 100) / 100
    end
    return (C("prdAlphaIdle") or 0) / 100
end

-- Opacity of the aura strip: the panel's, or never below the "active" opacity while the option keeps
-- buffs visible at rest (full health and power).
function PRD.AuraAlpha(alpha)
    alpha = alpha or state.alpha or 0
    if C("prdShowAuras") and C("prdAuraKeepVisible") then
        return max(alpha, (C("prdAlphaActive") or 100) / 100)
    end
    return alpha
end

function PRD.SetAlpha(alpha)
    state.alpha = alpha
    root:SetAlpha(alpha)
    auraHolder:SetAlpha(PRD.AuraAlpha(alpha))
end

local modifiers = { shift = IsShiftKeyDown, ctrl = IsControlKeyDown, alt = IsAltKeyDown }
function PRD.MouseWanted(alpha)
    if PRD.editing then return false end   -- the Edit Mode outline takes the clicks
    if not C("prdClickThrough") then return true end
    local check = modifiers[C("prdModifier") or "shift"]
    if check and check() then return true end
    if state.combat then return false end
    return C("prdTooltips") and (alpha or state.alpha) > 0.05 or false
end

function PRD.UpdateMouse()
    local want = PRD.MouseWanted() and true or false
    local auraWant = PRD.MouseWanted(PRD.AuraAlpha()) and true or false
    if want == PRD.mouseOn and auraWant == PRD.auraMouseOn then return end
    PRD.mouseOn, PRD.auraMouseOn = want, auraWant
    health:EnableMouse(want)
    power:EnableMouse(want)
    for _, icon in ipairs(auraIcons) do icon:EnableMouse(auraWant) end
    for _, c in ipairs(cells) do c:EnableMouse(want and PRD.classMode == "totems") end
end
PRD.ResetMouse = function() PRD.mouseOn, PRD.auraMouseOn = nil, nil end

function PRD.Evaluate()
    if not root:IsShown() then return end
    local target = PRD.WantedAlpha()
    if abs(target - state.alpha) > 0.001 then
        state.targetAlpha = target
        PRD.Run()
    end
    PRD.UpdateMouse()
end

function PRD.Wake()
    state.targetAlpha = PRD.WantedAlpha()
    PRD.Run()
end

local function hover(frame, text)
    frame:SetScript("OnEnter", function(self)
        state.mouse = true
        PRD.Evaluate()
        if not C("prdTooltips") then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(text())
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function()
        state.mouse = false
        GameTooltip:Hide()
        PRD.Evaluate()
    end)
end
hover(health, function()
    return format("%s: %d / %d", L("Здоровье", "Health"), UnitHealth("player") or 0, UnitHealthMax("player") or 0)
end)
hover(power, function()
    local kind = UnitPowerType("player") or 0
    return format("%d / %d", UnitPower("player", kind) or 0, UnitPowerMax("player", kind) or 0)
end)

---------------------------------------------------------------------------------------------------
-- Driver: smoothing, fade, spark, rune and totem timers, aura timers
---------------------------------------------------------------------------------------------------
local driver = CreateFrame("Frame")
PRD.driver = driver
local textClock = 0

local function step(self, elapsed)
    local now = GetTime()
    local active = false
    -- Bars glide towards their target.
    if C("prdSmooth") then
        local rate = min(1, elapsed * 10)
        for _, bar in ipairs(smoothBars) do
            local diff = bar.target - bar.current
            if abs(diff) > 0.0005 then
                bar.current = bar.current + diff * rate
                if abs(bar.target - bar.current) <= 0.0005 then bar.current = bar.target end
                bar:SetValue(bar.current)
                if bar == health.bar then layoutHealthOverlays() end
                active = true
            end
        end
    end
    -- Fade.
    local target = PRD.WantedAlpha()
    state.targetAlpha = target
    if abs(target - state.alpha) > 0.001 then
        local speed = 1 / max(0.05, C("prdFadeTime") or 0.4)
        if target > state.alpha then
            PRD.SetAlpha(min(target, state.alpha + elapsed * speed))
        else
            PRD.SetAlpha(max(target, state.alpha - elapsed * speed))
        end
        active = true
        PRD.UpdateMouse()
    end
    -- Critical pulse; the flash also wakes the panel, so keep running until it ends.
    if now < (state.criticalFlash or 0) then active = true end
    if health.criticalRim[1]:IsShown() then
        local flash = now < (state.criticalFlash or 0)
        local alpha = flash and (0.5 + 0.5 * math.sin(now * 12)) or 0.55
        for _, piece in ipairs(health.criticalRim) do piece:SetAlpha(0.6 * alpha) end
        if flash then active = true end
    end
    -- Spark.
    local position = C("prdShowPower") and PRD.SparkPosition(now)
    if position then
        local width = power.bar:GetWidth() or 0
        power.spark:ClearAllPoints()
        power.spark:SetPoint("CENTER", power.bar, "LEFT", width * position, 0)
        power.spark:SetHeight((power.bar:GetHeight() or 10) * 2)
        power.spark:Show()
        active = true
    else
        power.spark:Hide()
    end
    -- Glowing procs pulse.
    for _, icon in ipairs(auraIcons) do
        if icon:IsShown() and icon.glow:IsShown() then
            icon.glow:SetAlpha(0.55 + 0.45 * math.sin(now * 6))
            active = true
        end
    end
    -- Timers at 10 Hz.
    textClock = textClock + elapsed
    if textClock >= 0.1 then
        textClock = 0
        if PRD.classMode == "runes" and (state.runesBusy or PRD.test) then PRD.UpdateRunes() end
        if PRD.classMode == "totems" and (state.totemsBusy or PRD.test) then PRD.UpdateTotems() end
        if state.timedAuras then
            for _, icon in ipairs(auraIcons) do
                local data = icon:IsShown() and icon.data
                if data and data.expires > 0 then
                    local left = data.expires - now
                    if PRD.test and left <= 0 then data.expires = now + data.duration left = data.duration end
                    icon.timer:SetText(PRD.FormatTime(left))
                end
            end
        end
    end
    if state.runesBusy or state.totemsBusy or state.timedAuras or PRD.test then active = true end
    if not active then self:SetScript("OnUpdate", nil) PRD.running = false end
end
PRD.Step = step

function PRD.Run()
    if PRD.running or not root:IsShown() then return end
    PRD.running = true
    driver:SetScript("OnUpdate", step)
end

---------------------------------------------------------------------------------------------------
-- Layout and appearance
---------------------------------------------------------------------------------------------------
function PRD.Layout()
    local width = C("prdWidth") or 140
    local gap = C("prdGap") or 2
    local y = 0
    local above   -- the layer above: each layer hangs under it, so no two layers can overlap
    local function place(frame, height, visible, offset)
        if not visible then frame:Hide() return end
        offset = offset or 0
        frame:ClearAllPoints()
        if above then
            frame:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, -offset)
            frame:SetPoint("TOPRIGHT", above, "BOTTOMRIGHT", 0, -offset)
        else
            frame:SetPoint("TOPLEFT", root, "TOPLEFT", 0, -offset)
            frame:SetPoint("TOPRIGHT", root, "TOPRIGHT", 0, -offset)
        end
        frame:SetHeight(height)
        frame:Show()
        above = frame
        y = y + offset + height
    end
    local auraSize = C("prdAuraSize") or 24
    place(auraStrip, auraSize, C("prdShowAuras"), 0)
    local first = true
    local function offsetFor(g) if first then first = false return C("prdShowAuras") and gap or 0 end return g end
    if C("prdShowHealth") then place(health, C("prdHealthHeight") or 18, true, offsetFor(gap)) else health:Hide() end
    if C("prdShowPower") then place(power, C("prdPowerHeight") or 18, true, offsetFor(C("prdPowerGap") or 1)) else power:Hide() end
    if PRD.DruidManaVisible() then
        place(druidMana, C("prdDruidHeight") or 4, true, offsetFor(0))
    else
        druidMana:Hide()
    end
    local mode = PRD.ClassMode()
    PRD.layoutMode = mode
    if mode then
        place(classFrame, C("prdClassHeight") or 8, true, offsetFor(C("prdClassGap") or 3))
    else
        classFrame:Hide()
    end
    root:SetWidth(width)
    root:SetHeight(max(1, y))
end

local function layoutBarText(holder, mode)
    local split = mode == "blizzard" or mode == "split"
    holder.text:ClearAllPoints()
    holder.pctText:ClearAllPoints()
    if split then
        local left, right = holder.pctText, holder.text
        if mode == "split" then left, right = right, left end
        left:SetPoint("LEFT", holder.bar, "LEFT", 8, 0)
        right:SetPoint("RIGHT", holder.bar, "RIGHT", -8, 0)
    else
        holder.text:SetPoint("CENTER", holder.bar, "CENTER", 0, 0)
    end
    shown(holder.text, mode ~= "none")
    shown(holder.pctText, split)
end

function PRD.ApplyAppearance()
    local texture = barPath()
    local size = C("prdFontSize") or 11
    -- A text never grows past its bar: a bigger one would spill onto the layers above and below.
    local heights = { [health] = C("prdHealthHeight") or 18, [power] = C("prdPowerHeight") or 18,
        [druidMana] = C("prdDruidHeight") or 4 }
    for _, holder in ipairs({ health, power, druidMana }) do
        local cap = max(3, floor((heights[holder] + 2) * 14 / 32 + 0.5))
        holder.rimLeft:SetWidth(cap)
        holder.rimRight:SetWidth(cap)
        holder.bar:SetStatusBarTexture(texture)
        holder.bar.bg:SetTexture(texture)
        local fsz = max(6, min(size, heights[holder] + 2))
        setFont(holder.text, fsz)
        if holder.pctText then setFont(holder.pctText, fsz) end
    end
    for _, c in ipairs(cells) do
        c.bar:SetStatusBarTexture(texture)
        c.bar.bg:SetTexture(texture)
        setFont(c.text, max(6, min(size - 2, (C("prdClassHeight") or 9) + 2)))
    end
    setFont(classLabel)
    health.heal:SetTexture(texture)
    health.absorb:SetTexture(texture)
    local hr, hg, hb, ha = rgb(C("prdHealColor"), { 0.4, 1, 0.5, 0.45 })
    health.heal:SetVertexColor(hr, hg, hb, ha or 0.45)
    local cr, cg, cb = rgb(C("prdCriticalColor"), { 1, 0.1, 0.1 })
    for _, piece in ipairs(health.criticalRim) do piece:SetVertexColor(cr, cg, cb) end
    layoutBarText(health, C("prdHealthText") or "blizzard")
    layoutBarText(power, C("prdPowerText") or "blizzard")
    -- Keep the fill below the texts.
    health.heal:SetDrawLayer("ARTWORK")
    health.absorb:SetDrawLayer("ARTWORK")
end

-- prdX / prdY are screen (UIParent) pixels from the centre; point offsets count in the frame's own scale.
function PRD.ApplyPosition()
    local s = mainDB()
    local scale = max(0.3, (s.prdScale or 100) / 100)
    root:SetScale(scale)
    root:ClearAllPoints()
    root:SetPoint("CENTER", UIParent, "CENTER", (s.prdX or 0) / scale, (s.prdY or -170) / scale)
end

function PRD.Refresh()
    PRD.UpdatePower()
    PRD.UpdateClass()
    PRD.UpdateAuras()
    PRD.UpdateHealth()
end

---------------------------------------------------------------------------------------------------
-- Position
local function currentOffset()
    local cx, cy = root:GetCenter()
    if not cx then return 0, 0 end
    local scale = root:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local ux, uy = UIParent:GetCenter()
    return floor(cx * scale - ux + 0.5), floor(cy * scale - uy + 0.5)
end
PRD.CurrentOffset = currentOffset

function PRD.SetPosition(x, y)
    local s = mainDB()
    s.prdX, s.prdY = floor((x or 0) + 0.5), floor((y or 0) + 0.5)
    PRD.ApplyPosition()
    ui.Fire("OptionsRefresh", "prd")
end

function PRD.SetTest(on)
    PRD.test = (on or PRD.editing) and true or false
    if PRD.test and not enabled() then PRD.test = false end
    PRD.Refresh()
    PRD.Wake()
    return PRD.test
end

---------------------------------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------------------------------
local events = CreateFrame("Frame")
PRD.events = events
local powerEvents = { "UNIT_MANA", "UNIT_RAGE", "UNIT_FOCUS", "UNIT_ENERGY", "UNIT_RUNIC_POWER", "UNIT_MAXMANA",
    "UNIT_MAXRAGE", "UNIT_MAXFOCUS", "UNIT_MAXENERGY", "UNIT_MAXRUNIC_POWER", "UNIT_DISPLAYPOWER" }
local isPowerEvent = {}
for _, e in ipairs(powerEvents) do isPowerEvent[e] = true end

local liveEvents = { "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_AURA", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
    "PLAYER_TARGET_CHANGED", "MODIFIER_STATE_CHANGED", "UNIT_ENTERED_VEHICLE", "UNIT_EXITED_VEHICLE",
    "UPDATE_SHAPESHIFT_FORM", "PLAYER_DEAD", "PLAYER_UNGHOST", "PLAYER_ALIVE" }
local classEvents = {
    ROGUE = { "UNIT_COMBO_POINTS" }, DRUID = { "UNIT_COMBO_POINTS" },
    DEATHKNIGHT = { "RUNE_POWER_UPDATE", "RUNE_TYPE_UPDATE" },
    SHAMAN = { "PLAYER_TOTEM_UPDATE" },
    WARLOCK = { "BAG_UPDATE" },
}
PRD.classEvents = classEvents

local function setLive(on)
    local list = {}
    for _, e in ipairs(liveEvents) do list[#list + 1] = e end
    for _, e in ipairs(powerEvents) do list[#list + 1] = e end
    for _, e in ipairs(classEvents[playerClass] or {}) do list[#list + 1] = e end
    for _, e in ipairs(list) do
        if on then events:RegisterEvent(e) else events:UnregisterEvent(e) end
    end
    -- Some clients expose the absorb API without registering the corresponding event.
    if on and UnitGetTotalAbsorbs then
        pcall(events.RegisterEvent, events, "UNIT_ABSORB_AMOUNT_CHANGED")
    elseif not on then
        pcall(events.UnregisterEvent, events, "UNIT_ABSORB_AMOUNT_CHANGED")
    end
    PRD.live = on
end

local function hostileTarget()
    return UnitExists("target") and UnitCanAttack("player", "target") and not UnitIsDeadOrGhost("target") or false
end

events:SetScript("OnEvent", function(_, event, unit, ...)
    if event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
        if event == "PLAYER_LOGIN" then PRD.Init() end
        state.combat = InCombatLockdown() and true or false
        PRD.Apply()
        return
    elseif event == "ACTIVE_TALENT_GROUP_CHANGED" then
        if mainDB().prdPerSpec then
            PRD.Apply()
            ui.Fire("OptionsRefresh", "prd")
        end
        return
    end
    if not PRD.live then return end
    if event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" or event == "UNIT_ABSORB_AMOUNT_CHANGED" then
        if unit == "player" then PRD.UpdateHealth() end
    elseif isPowerEvent[event] then
        if unit == "player" then PRD.UpdatePower() end
    elseif event == "UNIT_AURA" then
        if unit == "player" then PRD.UpdateAuras() PRD.UpdateHealth() end
    elseif event == "UNIT_COMBO_POINTS" then
        if PRD.classMode == "combo" then PRD.UpdateCombo() PRD.Evaluate() end
    elseif event == "RUNE_POWER_UPDATE" or event == "RUNE_TYPE_UPDATE" then
        if PRD.classMode == "runes" then PRD.UpdateRunes() PRD.Evaluate() end
    elseif event == "PLAYER_TOTEM_UPDATE" then
        if PRD.classMode == "totems" then PRD.UpdateTotems() PRD.Evaluate() end
    elseif event == "BAG_UPDATE" then
        if PRD.classMode == "stacks" then PRD.UpdateStacks() end
    elseif event == "PLAYER_TARGET_CHANGED" then
        state.hostile = hostileTarget()
        if PRD.classMode == "combo" then PRD.UpdateCombo() end
        PRD.Evaluate()
    elseif event == "PLAYER_REGEN_DISABLED" then
        state.combat = true
        if PRD.test then PRD.SetTest(false) end
        PRD.Evaluate()
    elseif event == "PLAYER_REGEN_ENABLED" then
        state.combat = false
        PRD.Evaluate()
    elseif event == "MODIFIER_STATE_CHANGED" then
        PRD.UpdateMouse()
    elseif event == "UPDATE_SHAPESHIFT_FORM" then
        PRD.UpdatePower()
        PRD.Layout()
        PRD.UpdateClass()
    else
        PRD.Refresh()
    end
end)
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")

function PRD.Init()
    if PRD.initialized then return end
    PRD.initialized = true
    healComm = LibStub and LibStub("LibHealComm-4.0", true)
    if healComm and not PRD.healSource then
        PRD.healSource = "lib"
        local function changed() if PRD.live then PRD.UpdateHealth() end end
        for _, callback in ipairs({ "HealComm_HealStarted", "HealComm_HealUpdated", "HealComm_HealDelayed",
            "HealComm_HealStopped", "HealComm_ModifierChanged" }) do
            healComm.RegisterCallback(PRD, callback, changed)
        end
    end
end

-- Reads the settings again and rebuilds the panel (options call this through the schema).
function PRD.Apply()
    resetCache()
    PRD.RebuildLists()
    PRD.ApplyPosition()
    if not enabled() then
        if PRD.editEntry then PRD.editEntry.removed = true end
        setLive(false)
        PRD.test = false
        driver:SetScript("OnUpdate", nil)
        PRD.running = false
        root:Hide()
        return
    end
    if PRD.editEntry then PRD.editEntry.removed = nil end
    setLive(true)
    state.combat = (InCombatLockdown() or UnitAffectingCombat("player")) and true or false
    state.hostile = hostileTarget()
    state.powerType = UnitPowerType("player") or 0
    root:Show()
    PRD.ApplyAppearance()
    PRD.Layout()
    PRD.ResetMouse()
    PRD.Refresh()
    -- No fade-in on login when already active: start at the wanted opacity.
    if not PRD.applied then
        PRD.applied = true
        state.alpha = PRD.WantedAlpha()
    end
    PRD.SetAlpha(state.alpha)   -- also when prdAuraKeepVisible changed
    PRD.Wake()
end

---------------------------------------------------------------------------------------------------
-- Edit Mode: the editor drags and scales the panel; the result goes back into prdX / prdY / prdScale,
-- so the panel keeps one position (the same the sliders show).
---------------------------------------------------------------------------------------------------
PRD.defaultX, PRD.defaultY = 0, -170

-- Takes over a position Edit Mode left on the frame (its TOPRIGHT anchor) as the panel's own.
function PRD.TakeEditPosition()
    local entry = PRD.editEntry
    if entry and entry.config then entry.config.position, entry.config.scale = nil, nil end
    if entry then entry.points = nil end
    local x, y = currentOffset()
    PRD.SetPosition(x, y)
end

function PRD.SetEditing(on)
    on = on and true or false
    if PRD.editing == on then return end
    PRD.editing = on
    if on then
        PRD.testBeforeEdit = PRD.test
        PRD.SetTest(true)    -- every layer visible: the outline shows the real size
    else
        PRD.SetTest(PRD.testBeforeEdit)
        PRD.testBeforeEdit = nil
    end
    PRD.Wake()
end

if ui.RegisterEditFrame then
    local entry = ui.RegisterEditFrame(root, L("Панель ресурсов", "Personal resources"), "prd")
    PRD.editEntry = entry
    if entry then
        entry.noToggle = true   -- "Show" lives on the options page (prdEnabled)
        entry.onDragStop = PRD.TakeEditPosition
        entry.changeScale = function(value)
            local s = mainDB()
            local x, y = currentOffset()
            s.prdScale = floor(value * 100 + 0.5)
            s.prdX, s.prdY = x, y
            PRD.ApplyPosition()
            ui.Fire("OptionsRefresh", "prd")
            return true
        end
        entry.resetPosition = function()
            local s = mainDB()
            s.prdScale = 100
            PRD.SetPosition(PRD.defaultX, PRD.defaultY)
        end
    end
end
if ForeverStockUIEditMode then
    ForeverStockUIEditMode:HookScript("OnShow", function() PRD.SetEditing(true) end)
    ForeverStockUIEditMode:HookScript("OnHide", function() PRD.SetEditing(false) end)
end

-- /fuiprd [test|reset]: diagnostics in ASCII (the chat font may print Cyrillic as "?").
SLASH_FOREVERUIPRD1 = "/fuiprd"
SlashCmdList.FOREVERUIPRD = function(input)
    input = (input or ""):lower()
    if input:match("test") then
        PRD.SetTest(not PRD.test)
        return
    elseif input:match("reset") then
        mainDB().prdScale = 100
        PRD.SetPosition(PRD.defaultX, PRD.defaultY)
        return
    end
    local x, y = currentOffset()
    ui.Print(format("enabled=%s class=%s mode=%s power=%s alpha=%.2f->%.2f combat=%s hostile=%s busy=%s pos=%d,%d",
        tostring(enabled()), tostring(playerClass), tostring(PRD.classMode), tostring(state.powerType), state.alpha,
        PRD.WantedAlpha(), tostring(state.combat), tostring(state.hostile), tostring(PRD.Busy()), x, y))
    ui.Print(format("heals=%s(%d) absorbAPI=%s absorb=%d shieldAura=%s tickGap=%s runesAPI=%s totemsAPI=%s comboAPI=%s",
        tostring(PRD.healSource), floor(state.heal or 0), tostring(UnitGetTotalAbsorbs ~= nil), floor(state.absorb or 0),
        tostring(state.shield), state.tickGap and format("%.2f", state.tickGap) or "-", tostring(GetRuneCooldown ~= nil),
        tostring(GetTotemInfo ~= nil), tostring(GetComboPoints ~= nil)))
    ui.Print(format("auras shown=%d keepVisible=%s auraAlpha=%.2f spec=%d perSpec=%s", #auraList,
        tostring(C("prdAuraKeepVisible")), auraHolder:GetAlpha(), PRD.TalentGroup(), tostring(mainDB().prdPerSpec)))
end
