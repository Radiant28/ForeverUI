-- Run from the addon directory (see INDEX.md): combat suite — profiles, serializer and import/export,
-- Cooldown Manager engine, click-cast attribute plan and combat queue, raid frame decoration
-- (shield line geometry, dispel highlight, indicators) and the four option pages on real modules.
local forbidden = { "C_Timer", "BackdropTemplate", "FramePool", "CreateFramePool", "SetColorTexture", "SetAtlas",
    "C_AddOns", "SetShown(", "CreateMaskTexture", "C_NamePlate" }

---------------------------------------------------------------------------------------------------
-- Permissive frame mock
---------------------------------------------------------------------------------------------------
local methods, objects = {}, {}
local function new(kind, parent, name)
    local object = setmetatable({ kind = kind, parent = parent, shown = true, scripts = {}, attributes = {},
        width = 100, height = 20, points = {}, children = {}, alpha = 1, scale = 1, level = 1 }, { __index = function(_, key)
        if methods[key] then return methods[key] end
        if type(key) == "string" and key:match("^%u") and not key:match("^On") and not key:match("^Forever") then
            return function() end
        end
    end })
    objects[#objects + 1] = object
    if parent and parent.children then table.insert(parent.children, object) end
    if name then _G[name] = object end
    return object
end
function methods:SetSize(w, h) self.width, self.height = w, h end
function methods:SetWidth(w) self.width = w end
function methods:SetHeight(h) self.height = h end
function methods:GetWidth() return self.width end
function methods:GetHeight() return self.height end
function methods:GetSize() return self.width, self.height end
function methods:SetPoint(...) table.insert(self.points, { ... }) end
function methods:ClearAllPoints() self.points = {} end
function methods:GetPoint(i) local p = self.points[i or 1]; if p then return unpack(p) end end
function methods:GetNumPoints() return #self.points end
function methods:Show() local was = self.shown; self.shown = true; if not was and self.scripts.OnShow then self.scripts.OnShow(self) end end
function methods:Hide() local was = self.shown; self.shown = false; if was and self.scripts.OnHide then self.scripts.OnHide(self) end end
function methods:IsShown() return self.shown end
function methods:IsVisible()
    local node = self
    while node do
        if not node.shown then return false end
        node = node.parent
    end
    return true
end
function methods:SetScript(name, fn) self.scripts[name] = fn end
function methods:GetScript(name) return self.scripts[name] end
function methods:HookScript(name, fn)
    local old = self.scripts[name]
    self.scripts[name] = function(...) if old then old(...) end fn(...) end
end
function methods:CreateTexture() return new("Texture", self) end
function methods:CreateFontString() return new("FontString", self) end
function methods:SetText(text) self.text = text end
function methods:GetText() return self.text end
function methods:GetStringWidth() return #(tostring(self.text or "")) * 6 end
function methods:GetStringHeight() return 14 end
function methods:SetMinMaxValues(a, b) self.min, self.max = a, b end
function methods:GetMinMaxValues() return self.min, self.max end
function methods:SetValue(v) self.value = v; if self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, v) end end
function methods:GetValue() return self.value end
function methods:SetThumbTexture() self.thumb = new("Texture", self) end
function methods:GetThumbTexture() return self.thumb end
function methods:Enable() self.disabled = nil end
function methods:Disable() self.disabled = true end
function methods:IsEnabled() return not self.disabled and 1 or nil end
function methods:GetEffectiveScale() return self.scale end
function methods:SetScale(s) self.scale = s end
function methods:GetScale() return self.scale end
function methods:GetFrameLevel() return self.level end
function methods:SetFrameLevel(l) self.level = l end
function methods:GetParent() return self.parent end
function methods:SetParent(p) self.parent = p end
function methods:SetAlpha(a) self.alpha = a end
function methods:GetAlpha() return self.alpha end
function methods:GetVerticalScroll() return rawget(self, "vscroll") or 0 end
function methods:SetVerticalScroll(v) self.vscroll = v end
function methods:SetVertexColor(...) self.color = { ... } end
function methods:SetTextColor(...) self.textColor = { ... } end
function methods:SetTexture(t) self.texture = t end
function methods:GetTexture() return self.texture end
function methods:SetStatusBarTexture(t) self.barTexture = t end
function methods:GetStatusBarTexture() local bar = self return { GetTexture = function() return bar.barTexture end } end
function methods:SetStatusBarColor(...) self.barColor = { ... } end
function methods:SetBackdropBorderColor(...) self.borderColor = { ... } end
function methods:GetName() return self.name end
function methods:GetChildren() return unpack(self.children) end
function methods:GetRegions() return end
function methods:SetAttribute(k, v) self.attributes[k] = v end
function methods:GetAttribute(k) return self.attributes[k] end
function methods:IsProtected() return self.protected end
function methods:GetObjectType() return self.kind end
function methods:SetCooldown(s, d) self.cd = { s, d } end
function methods:Click(button) if self.scripts.OnClick then self.scripts.OnClick(self, button or "LeftButton") end end
function methods:GetLeft() return 100 end
function methods:GetTop() return 600 end
methods.WrapScript = function(self, frame, script, body) frame.wraps = frame.wraps or {}; frame.wraps[script] = body end
-- The restricted environment of this client has IsUnderMouse: the probe in ClickCast.lua says yes.
methods.Execute = function(self) self.attributes["fuicc-um"] = 1 end
local released, hovering = {}, nil
function ClearOverrideBindings(frame) released[frame] = true end
function MouseIsOver(frame) return frame == hovering end

function CreateFrame(kind, name, parent)
    local frame = new(kind, parent, name)
    frame.name = name
    return frame
end
function CreateFont(name) return new("Font", nil, name) end

UIParent = CreateFrame("Frame", "UIParent")
InterfaceOptionsFramePanelContainer = CreateFrame("Frame")
ColorPickerFrame = CreateFrame("Frame", "ColorPickerFrame")
GameTooltip = CreateFrame("GameTooltip")
DEFAULT_CHAT_FRAME = { AddMessage = function() end }
STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
UISpecialFrames, StaticPopupDialogs, SlashCmdList = {}, {}, {}
YES, NO, BOOKTYPE_SPELL = "Yes", "No", "spell"
RAID_CLASS_COLORS = { PRIEST = { r = 1, g = 1, b = 1 } }

local combat, now = false, 100
local printed = {}
function InCombatLockdown() return combat end
function GetCursorPosition() return 0, 0 end
function GetTime() return now end
function GetLocale() return "ruRU" end
function GetAddOnMetadata() return "1.3.0" end
function PlaySound(sound) printed.sound = sound end
function PlaySoundFile() end
function GameTooltip_Hide() end
function geterrorhandler() return function(err) error(err, 0) end end
function InterfaceOptions_AddCategory() end
function StaticPopup_Show() return {} end
function tinsert(t, v) table.insert(t, v) end
function hooksecurefunc(a, b, c)
    if type(a) == "table" then
        local old = a[b]
        a[b] = function(...) local r = { old(...) } c(...) return unpack(r) end
    else
        local old = _G[a]
        _G[a] = function(...) local r = { old(...) } b(...) return unpack(r) end
    end
end
LibStub = nil

-- Unit and spell API
local talentGroup = 1
function UnitName() return "Tester" end
function GetRealmName() return "Realm" end
function UnitClass() return "Priest", "PRIEST" end
function UnitGUID(unit) return unit and ("GUID-" .. unit) or nil end
function UnitExists(unit) return unit == "player" or unit == "target" or unit == "raid1" or unit == "raid2" or unit == "raid3" end
function UnitIsUnit(a, b) return a == b end
function UnitHealth() return 60 end
function UnitHealthMax() return 100 end
function UnitIsDeadOrGhost() return false end
function UnitIsConnected() return true end
function UnitIsAFK() return false end
function UnitInRange() return 1 end
function UnitInRaid() return 1 end
function UnitInParty() return false end
function UnitThreatSituation() return 0 end
function GetThreatStatusColor() return 1, 0, 0 end
function UnitCanAttack() return true end
function GetActiveTalentGroup() return talentGroup end
function GetNumTalentTabs() return 3 end
function GetTalentTabInfo(i) return ({ "Discipline", "Holy", "Shadow" })[i], "", i == 2 and 51 or 10 end
function GetNumTalents() return 0 end
function GetNumRaidMembers() return 0 end
function GetNumPartyMembers() return 0 end
function IsInInstance() return false, "none" end
function GetShapeshiftForm() return 0 end
function GetNumShapeshiftForms() return 0 end

local spells = { [17] = { "Power Word: Shield", "Interface\\Icons\\PWS" }, [47540] = { "Penance", "Interface\\Icons\\Penance" },
    [139] = { "Renew", "Interface\\Icons\\Renew" }, [988] = { "Dispel Magic", "Interface\\Icons\\Dispel" },
    [528] = { "Cure Disease", "" }, [588] = { "Inner Fire", "Interface\\Icons\\InnerFire" },
    [33151] = { "Surge of Light", "Interface\\Icons\\Surge" }, [60065] = { "Reflection of Torment", "" } }
function GetSpellInfo(spell)
    if type(spell) == "number" then
        local s = spells[spell]
        if s then return s[1], "", s[2] end
        return nil
    end
    for id, s in pairs(spells) do if s[1] == spell then return s[1], "", s[2] end end
end
local book = { "Power Word: Shield", "Penance", "Renew", "Dispel Magic", "Inner Fire" }
function GetNumSpellTabs() return 1 end
function GetSpellTabInfo() return "General", "", 0, #book end
function GetSpellName(i, bookType) if bookType == "pet" then return nil end return book[i] end
function GetSpellTexture() return "Interface\\Icons\\Book" end
function IsPassiveSpell() return false end
function HasPetSpells() return nil end
local cooldowns = {}
function GetSpellCooldown(name) local cd = cooldowns[name] or { 0, 0, 1 } return cd[1], cd[2], cd[3] end
function IsUsableSpell() return 1, nil end
local auras = { player = { HELPFUL = {}, HARMFUL = {} }, target = { HELPFUL = {}, HARMFUL = {} },
    raid1 = { HELPFUL = {}, HARMFUL = {} }, raid2 = { HELPFUL = {}, HARMFUL = {} }, raid3 = { HELPFUL = {}, HARMFUL = {} } }
function UnitAura(unit, index, filter)
    local kind = filter and filter:match("HARMFUL") and "HARMFUL" or "HELPFUL"
    local list = auras[unit] and auras[unit][kind] or {}
    local a = list[index]
    if not a then return nil end
    return a.name, "", a.icon, a.count or 0, a.type, a.duration or 0, a.expiration or 0, a.caster, nil, nil, a.id
end
function GetTotemInfo() return false end
function GetWeaponEnchantInfo() return nil end
function GetInventoryItemID() return nil end

local events = {}
methods.RegisterEvent = function(self, event) events[event] = events[event] or {}; events[event][self] = true end
methods.UnregisterEvent = function(self, event) if events[event] then events[event][self] = nil end end
-- Roster events are batched by the raid frames (one pass after a burst). Unless a test holds it, the
-- batch runs right after the event, as if the burst had settled.
local rosterFlush, holdRoster
-- /fuiraid perf reads a millisecond clock
debugprofilestop = function() return now * 1000 end
local function fire(event, ...)
    local list = {}
    for frame in pairs(events[event] or {}) do list[#list + 1] = frame end
    for _, frame in ipairs(list) do frame.scripts.OnEvent(frame, event, ...) end
    if rosterFlush and not holdRoster then rosterFlush() end
end
local function tick(seconds)
    now = now + (seconds or 0.2)
    for _, object in ipairs(objects) do
        local update = object.scripts and object.scripts.OnUpdate
        if update then update(object, seconds or 0.2) end
    end
end

local ui = {}
local function load(path)
    local file = assert(io.open(path, "r"))
    local source = file:read("*a")
    file:close()
    for _, keyword in ipairs(forbidden) do assert(not source:find(keyword, 1, true), path .. ": " .. keyword) end
    assert(loadfile(path))("ForeverUI", ui)
end
for _, path in ipairs({ "Core/Config.lua", "Core/Widgets.lua", "Core/OptionsFrame.lua", "Core/Compat.lua" }) do load(path) end
ui.bundledMedia = { font = {}, statusbar = {}, background = {}, border = {} }
for _, path in ipairs({ "Media.lua", "Suite.lua", "KeyLayout.lua", "RaidFrames.lua", "ClickCast.lua", "CooldownManager.lua",
    "Options/SuiteWidgets.lua", "Options/CooldownManager.lua", "Options/RaidFrames.lua", "Options/ClickCast.lua",
    "Options/Profiles.lua" }) do
    load(path)
end
local Suite, CDM, RF, CC = ui.Suite, ui.CooldownManager, ui.RaidFrames, ui.ClickCast
rosterFlush = function()
    if RF.RosterPending() then RF.RosterPass() end
end
-- Aura redraws are spaced per button in game (RF.AURA_INTERVAL); the tests draw at once, except the test
-- of the spacing itself.
RF.AURA_INTERVAL = 0

---------------------------------------------------------------------------------------------------
-- Serializer, base64, export strings
---------------------------------------------------------------------------------------------------
local sample = { a = 1, b = "x:y|z", c = { 1, 2, { deep = true } }, d = false, [5] = 0.25, e = -3 }
local back = Suite.Deserialize(Suite.Serialize(sample))
assert(back.a == 1 and back.b == "x:y|z" and back.c[3].deep == true and back.d == false and back[5] == 0.25 and back.e == -3)
for _, text in ipairs({ "", "a", "ab", "abc", "Привет, мир" }) do assert(Suite.Decode64(Suite.Encode64(text)) == text) end
local encoded = Suite.EncodeString({ hello = "world" })
assert(Suite.DecodeString(encoded).hello == "world")
assert(not Suite.DecodeString(encoded:sub(1, -3) .. "AA"), "damaged strings are rejected")
assert(not Suite.DecodeString("return os.exit()"), "foreign text is rejected")
assert(not Suite.Deserialize("{s1:an1;"), "unterminated tables are rejected")

---------------------------------------------------------------------------------------------------
-- Login: profile with starter groups, spellbook, dispels
---------------------------------------------------------------------------------------------------
ForeverStockUIDB = {}
fire("ADDON_LOADED", "ForeverUI")
fire("PLAYER_LOGIN")
assert(Suite.ready and Suite.ActiveProfileName() == Suite.DEFAULT_PROFILE)
local groups = CDM.Groups()
assert(#groups == 5 and groups[1].name == "Essential Cooldowns" and groups[4].kind == "bars", "starter groups")
assert(Suite.IsKnown(17) and Suite.IsKnown("Penance") and not Suite.IsKnown(60065), "spellbook cache")
assert(Suite.CanDispel("Magic") and not Suite.CanDispel("Disease") and not Suite.CanDispel("Curse"), "priest dispels")
assert(Suite.PrimaryTree() == 2, "primary tree by points")
assert(#Suite.Part("raid").indicators >= 3 and Suite.Part("raid").rfShieldMode == nil)

---------------------------------------------------------------------------------------------------
-- Cooldown Manager engine
---------------------------------------------------------------------------------------------------
local id = CDM.CreateGroup("Test", "icons")
local group = CDM.Group(id)
group.items = {}
CDM.AddItem(id, "cooldown", 47540)
CDM.AddItem(id, "cooldown", 60065)        -- not learned: hidden
CDM.AddItem(id, "buff", 33151)
CDM.AddItem(id, "missing", 588)
CDM.AddItem(id, "icd", 60065)
group.items[5].duration = 45
local r = {}
assert(group.showGCD == true and group.stackCooldowns == true, "showGCD and stackCooldowns default to true")
cooldowns.Penance = { now - 0.5, 1.5, 1 }  -- GCD only
CDM.Evaluate(group, group.items[1], r, now)
assert(r.show and r.gcd and r.start, "translucent GCD is active by default")
group.showGCD = false
CDM.Evaluate(group, group.items[1], r, now)
assert(r.show and r.ready and not r.start, "the GCD is filtered when showGCD is off")
group.showGCD = true
cooldowns.Penance = { now - 2, 10, 1 }
CDM.Evaluate(group, group.items[1], r, now)
assert(r.show and not r.ready and r.duration == 10 and r.desaturate, "real cooldown")
group.cdShow = "ready"
CDM.Evaluate(group, group.items[1], r, now)
assert(not r.show, "only-ready filter")
group.cdShow = "always"
CDM.Evaluate(group, group.items[2], r, now)
assert(not r.show, "unlearned spells hide")
CDM.Evaluate(group, group.items[3], r, now)
assert(not r.show, "absent buff")
auras.player.HELPFUL[1] = { name = "Surge of Light", icon = "x", count = 2, duration = 10, expiration = now + 5, caster = "player", id = 33151 }
fire("UNIT_AURA", "player")
CDM.Evaluate(group, group.items[3], r, now)
assert(r.show and r.count == 2 and r.expiration == now + 5, "present buff")
CDM.Evaluate(group, group.items[4], r, now)
assert(r.show and r.glow, "missing Inner Fire is shown and glows")
auras.player.HELPFUL[2] = { name = "Inner Fire", icon = "y", caster = "player", id = 588 }
fire("UNIT_AURA", "player")
CDM.Evaluate(group, group.items[4], r, now)
assert(not r.show, "present Inner Fire hides the reminder")
-- Debuffs on a raid boss: past the 40th slot, and shared debuffs another player re-applied.
do
    spells[589] = { "Shadow Word: Pain", "swp-icon" }
    spells[7386] = { "Sunder Armor", "sunder-icon" }
    local swp = { kind = "debuff", spell = 589, unit = "target", mine = true }
    local sunder = { kind = "debuff", spell = 7386, unit = "target", mine = true }
    local boss = auras.target.HARMFUL
    for i = 1, 44 do
        boss[i] = { name = "Shadow Word: Pain", icon = "swp", duration = 18, expiration = now + 10, caster = "raid1", id = 48125 }
    end
    boss[45] = { name = "Shadow Word: Pain", icon = "swp", duration = 18, expiration = now + 15, caster = "player", id = 48125 }
    fire("UNIT_AURA", "target")
    CDM.Evaluate(group, swp, r, now)
    assert(r.show and r.expiration == now + 15 and not r.others, "my DoT past the 40th debuff is found")
    swp.mine = false
    CDM.Evaluate(group, swp, r, now)
    assert(r.show and r.expiration == now + 10, "without mine-only anyone's copy counts")
    boss[46] = { name = "Sunder Armor", icon = "sa", count = 5, duration = 30, expiration = now + 20, caster = "raid2", id = 47467 }
    fire("UNIT_AURA", "target")
    assert(CDM.IsSharedDebuff({ 7386 }) and not CDM.IsSharedDebuff({ 589 }))
    CDM.Evaluate(group, sunder, r, now)
    assert(r.show and r.others and r.count == 5 and r.expiration == now + 20, "a shared debuff another player owns shows faded")
    boss[45].caster = "raid3"
    swp.mine = true
    fire("UNIT_AURA", "target")
    CDM.Evaluate(group, swp, r, now)
    assert(not r.show, "somebody else's own DoT is never shown as mine")
    boss[46].caster = "player"
    fire("UNIT_AURA", "target")
    CDM.Evaluate(group, sunder, r, now)
    assert(r.show and not r.others, "my own shared debuff is drawn as usual")
    for i = #boss, 1, -1 do boss[i] = nil end
    fire("UNIT_AURA", "target")
end
-- Missing debuff reminder: strictly checks player's own debuff on a live hostile target.
do
    local savedAttack, savedDead, savedExists = UnitCanAttack, UnitIsDeadOrGhost, UnitExists
    local canAttack, targetDead, targetExists = true, false, true
    UnitCanAttack = function(_, unit) return unit == "target" and canAttack end
    UnitIsDeadOrGhost = function(unit) return unit == "target" and targetDead end
    UnitExists = function(unit) if unit == "target" then return targetExists end return savedExists(unit) end

    spells[589] = { "Shadow Word: Pain", "swp-icon" }
    spells[7386] = { "Sunder Armor", "sunder-icon" }
    local swp = { kind = "debuff", spell = 589, unit = "target", mine = true, showMissing = true }
    local sunder = { kind = "debuff", spell = 7386, unit = "target", mine = false, showMissing = true }
    local boss = auras.target.HARMFUL

    -- 1) Absent on live hostile target -> shown with red warning glow
    fire("UNIT_AURA", "target")
    CDM.Evaluate(group, swp, r, now)
    assert(r.show and r.warn and r.glow and r.glowColor == CDM.glowColors.warn and r.urgent and r.trigger == "missingDebuff",
        "missing debuff shows red warning on live hostile target")

    -- 2) Another player's copy of the same debuff does NOT satisfy showMissing
    boss[1] = { name = "Shadow Word: Pain", icon = "swp", duration = 18, expiration = now + 12, caster = "raid2", id = 48125 }
    fire("UNIT_AURA", "target")
    CDM.Evaluate(group, swp, r, now)
    assert(r.show and r.trigger == "missingDebuff" and not r.others, "other player's debuff still shows missing")

    -- 3) Another player's copy of a shared debuff does NOT satisfy showMissing even when mine = false
    boss[2] = { name = "Sunder Armor", icon = "sa", count = 5, duration = 30, expiration = now + 20, caster = "raid2", id = 47467 }
    fire("UNIT_AURA", "target")
    CDM.Evaluate(group, sunder, r, now)
    assert(r.show and r.trigger == "missingDebuff" and not r.others, "shared debuff from another player still shows missing")

    -- 4) Player's own debuff applied -> switches to normal countdown
    boss[3] = { name = "Shadow Word: Pain", icon = "swp", duration = 18, expiration = now + 15, caster = "player", id = 48125 }
    fire("UNIT_AURA", "target")
    CDM.Evaluate(group, swp, r, now)
    assert(r.show and not r.trigger and not r.glow and r.expiration == now + 15, "own debuff switches to normal countdown")

    -- 5) Friendly, dead, or absent target hides the missing-debuff reminder
    for i = #boss, 1, -1 do boss[i] = nil end
    fire("UNIT_AURA", "target")
    canAttack = false
    CDM.Evaluate(group, swp, r, now)
    assert(not r.show, "friendly target hides missing debuff")
    canAttack, targetDead = true, true
    CDM.Evaluate(group, swp, r, now)
    assert(not r.show, "dead target hides missing debuff")
    targetDead, targetExists = false, false
    CDM.Evaluate(group, swp, r, now)
    assert(not r.show, "no target hides missing debuff")

    UnitCanAttack, UnitIsDeadOrGhost, UnitExists = savedAttack, savedDead, savedExists
    fire("UNIT_AURA", "target")
end
-- Tracked Bars defaults: debuffs default to showMissing = true and unit = "target" (presets, AddItem, v4 migration).
do
    local barsGroup
    for _, g in ipairs(CDM.Groups()) do
        if g.preset == "bars" then barsGroup = g break end
    end
    assert(barsGroup, "Tracked Bars preset group exists")
    local debuffCount = 0
    for _, entry in ipairs(barsGroup.items) do
        if entry.kind == "debuff" then
            debuffCount = debuffCount + 1
            assert(entry.unit == "target" and entry.showMissing == true,
                "preset Tracked Bars debuffs default to target + showMissing")
        end
    end
    assert(debuffCount > 0, "priest Tracked Bars has preset debuffs")

    local barDebuffIdx = CDM.AddItem(barsGroup.id, "debuff", 589)
    local barDebuff = barsGroup.items[barDebuffIdx]
    assert(barDebuff.unit == "target" and barDebuff.showMissing == true,
        "new debuff in Tracked Bars defaults to target + showMissing")
    CDM.RemoveItem(barsGroup.id, barDebuffIdx)

    local iconDebuffIdx = CDM.AddItem(id, "debuff", 589)
    assert(group.items[iconDebuffIdx].unit == "target" and group.items[iconDebuffIdx].showMissing == false,
        "new debuff in icon group keeps showMissing = false")
    CDM.RemoveItem(id, iconDebuffIdx)

    local cdmDb = CDM.Data()
    local oldIdx = CDM.AddItem(barsGroup.id, "debuff", 589)
    barsGroup.items[oldIdx].showMissing = false
    cdmDb.version = 3
    CDM.ForgetSettings()
    cdmDb = CDM.Data()
    assert(cdmDb.version == 6, "cdm profile migrated to version 6")
    assert(barsGroup.items[oldIdx].showMissing == true,
        "v4 migration sets showMissing = true on Tracked Bars debuffs")
    CDM.RemoveItem(barsGroup.id, oldIdx)
    -- v5 migration copies proc/stack metadata onto unmodified preset entries
    local essGroup, discFlash
    for _, g in ipairs(CDM.Groups()) do if g.preset == "essential" then essGroup = g break end end
    if essGroup then
        for _, it in ipairs(essGroup.items) do if it.spell == 2061 then discFlash = it break end end
    end
    if discFlash then
        discFlash.condAura, discFlash.glowWhen = "", ""
        cdmDb.version = 4
        CDM.ForgetSettings()
        cdmDb = CDM.Data()
        assert(cdmDb.version == 6 and discFlash.condAura == "33151" and discFlash.glowWhen == "aura",
            "v5 migration populates proc metadata on preset spells")
    end
    -- v6 migration enables showGCD and stackCooldowns on icon groups
    if essGroup then
        essGroup.showGCD, essGroup.stackCooldowns = false, false
        cdmDb.version = 5
        CDM.ForgetSettings()
        cdmDb = CDM.Data()
        assert(cdmDb.version == 6 and essGroup.showGCD == true and essGroup.stackCooldowns == true,
            "v6 migration enables showGCD and stackCooldowns by default")
    end
end
-- ICD from the combat log
fire("PLAYER_LOGIN")
CDM.Evaluate(group, group.items[5], r, now)
assert(r.show and r.ready)
fire("COMBAT_LOG_EVENT_UNFILTERED", now, "SPELL_AURA_APPLIED", "GUID-player", "Tester", 0, "GUID-player", "Tester", 0,
    60065, "Reflection of Torment")
CDM.Evaluate(group, group.items[5], r, now)
assert(not r.ready and r.duration == 45, "ICD starts from the combat log")
-- alerts: sound once when the threshold is reached
group.items[3].stacks, group.items[3].soundStacks = 2, "RaidWarning"
printed.sound = nil
tick(0.2)
assert(printed.sound == "RaidWarning", "stack alert sound")
printed.sound = nil
tick(0.2)
assert(printed.sound == nil, "the alert sound plays once")
-- ready sound: the group's sound, the entry's own wins, "none" mutes, hidden icons still sound, GCD is not a cooldown
do
    local penance = group.items[1]
    local function step(cd)
        cooldowns.Penance = cd
        CDM.Evaluate(group, penance, r, now)
        CDM.Alerts(group, penance, r, now)
    end
    local onCooldown, ready, gcd = { now - 2, 10, 1 }, { 0, 0, 1 }, { now - 0.5, 1.5, 1 }
    group.soundReady, penance.soundReady = "ReadyCheck", ""
    step(onCooldown)
    printed.sound = nil
    step(ready)
    assert(printed.sound == "ReadyCheck", "group sound when the cooldown ends")
    printed.sound = nil
    step(ready)
    assert(printed.sound == nil, "once per cooldown")
    penance.soundReady = "RaidWarning"
    step(onCooldown) step(ready)
    assert(printed.sound == "RaidWarning", "the entry's own sound wins")
    penance.soundReady = "none"
    printed.sound = nil
    step(onCooldown) step(ready)
    assert(printed.sound == nil, "muted entry")
    penance.soundReady = ""
    group.cdShow = "ready"
    step(onCooldown)
    assert(not r.show, "hidden while on cooldown")
    step(ready)
    assert(printed.sound == "ReadyCheck", "sound when an only-ready icon appears")
    group.cdShow, group.showGCD = "always", true
    step(ready)
    printed.sound = nil
    step(gcd) step(ready)
    assert(printed.sound == nil, "no sound after a global cooldown")
    group.soundCombatOnly = true
    step(onCooldown) step(ready)
    assert(printed.sound == nil, "combat only: silent out of combat")
    group.soundReady, group.soundCombatOnly, group.showGCD = "", false, false
    -- one sound for every skill: the group and the entry take it unless they set their own
    local cdmDb = Suite.Part("cdm")
    cdmDb.soundReady = "MapPing"
    step(onCooldown) step(ready)
    assert(printed.sound == "MapPing", "common sound for every skill")
    group.soundReady = "none"
    printed.sound = nil
    step(onCooldown) step(ready)
    assert(printed.sound == nil, "a muted group ignores the common sound")
    penance.soundReady = "LEVELUP"
    step(onCooldown) step(ready)
    assert(printed.sound == "LEVELUP", "the entry still wins inside a muted group")
    cdmDb.soundCombatOnly = true
    printed.sound = nil
    step(onCooldown) step(ready)
    assert(printed.sound == nil, "combat only for every skill")
    cdmDb.soundCombatOnly = false
    assert(CDM.ClearOwnSounds() >= 2 and group.soundReady == "" and penance.soundReady == "", "own sounds cleared")
    step(onCooldown) step(ready)
    assert(printed.sound == "MapPing", "after clearing every skill uses the common sound")
    cdmDb.soundReady = ""
end
-- combat clarity: dimming + 3 s wake-up, pop + flash, defensive low-HP, target interrupt, priority sort
do
    local savedHealth = UnitHealth
    local savedCast, savedChannel, savedRange = UnitCastingInfo, UnitChannelInfo, IsSpellInRange
    local savedCombat = combat
    local hp = 100
    UnitHealth = function() return hp end
    local castInfo = nil
    UnitCastingInfo = function(unit)
        if unit == "target" and castInfo then return unpack(castInfo, 1, 9) end
    end
    UnitChannelInfo = function() end
    local outOfRange = {}
    IsSpellInRange = function(name) return outOfRange[name] and 0 or 1 end

    spells[47585] = { "Dispersion", "Interface\\Icons\\Dispersion" }
    spells[15487] = { "Silence", "Interface\\Icons\\Silence" }
    spells[8122] = { "Psychic Scream", "Interface\\Icons\\Scream" }
    book[#book + 1] = "Dispersion"
    book[#book + 1] = "Silence"
    book[#book + 1] = "Psychic Scream"
    fire("PLAYER_LOGIN")

    local cid = CDM.CreateGroup("CombatClarity", "icons")
    local cg = CDM.Group(cid)
    cg.items = {}
    CDM.AddItem(cid, "cooldown", 47540) -- 1: Penance (ready)
    CDM.AddItem(cid, "cooldown", 47585) -- 2: Dispersion (defensive)
    CDM.AddItem(cid, "cooldown", 15487) -- 3: Silence (interrupt)
    CDM.AddItem(cid, "cooldown", 8122)  -- 4: Psychic Scream (CC, not interrupt)
    CDM.Rebuild()
    local c = _G["ForeverStockUICDM" .. cid]
    local elPenance, elDisp, elSilence, elScream = c.elements[1], c.elements[2], c.elements[3], c.elements[4]

    -- 1) Dimming & 3 s wake-up
    cooldowns.Penance = { now - 2, 10, 1 } -- 8 s left (> 3 s)
    CDM.Rebuild()
    assert(math.abs(elPenance.texture.color[1] - 0.55) < 1e-6, "dimmed on cooldown > 3s")
    assert(elPenance.shade and elPenance.shade:IsShown() and elPenance.shade:GetAlpha() > 0, "shade active on CD")
    assert(elPenance.timer:GetAlpha() == 1, "timer stays at full alpha")

    cooldowns.Penance = { now - 8.5, 10, 1 } -- 1.5 s left (halfway through 3 s wake-up)
    CDM.Rebuild()
    assert(math.abs(elPenance.texture.color[1] - 0.775) < 1e-6, "waking up in last 3 s")
    assert(math.abs(elPenance.timer.textColor[1] - 1) < 1e-6 and math.abs(elPenance.timer.textColor[2] - 0.92) < 1e-6,
        "luminous gold timer in last 3 s")

    -- 2) Pop + flash on real cooldown completion (not on GCD, suppressed by popReady = false)
    cooldowns.Penance = { 0, 0, 1 }
    CDM.Rebuild()
    assert(math.abs(elPenance.texture.color[1] - 1) < 1e-6 and not elPenance.shade:IsShown(), "bright when ready")
    assert(elPenance.popFrame and elPenance.popFrame:IsShown(), "popFrame shown on ready")
    tick(0.1)
    assert(elPenance.popFrame:GetWidth() > cg.size and elPenance:GetScale() == 1, "popFrame grows without shifting icon scale")
    tick(0.3)
    assert(not elPenance.popFrame:IsShown(), "popFrame hides after animation")

    cg.showGCD = true
    cooldowns.Penance = { now - 0.2, 1.5, 1 }
    CDM.Rebuild()
    cooldowns.Penance = { 0, 0, 1 }
    CDM.Rebuild()
    assert(not elPenance.popFrame:IsShown(), "GCD completion does not pop")
    cg.showGCD = false

    cg.popReady = false
    cooldowns.Penance = { now - 2, 10, 1 }
    CDM.Rebuild()
    cooldowns.Penance = { 0, 0, 1 }
    CDM.Rebuild()
    assert(not elPenance.popFrame:IsShown(), "popReady = false suppresses pop")
    cg.popReady = true

    -- 3) Defensive low-HP trigger (combat only, <= defensiveHp)
    hp = 25
    combat = false
    fire("PLAYER_REGEN_ENABLED")
    CDM.Rebuild()
    assert(not elDisp.foreverGlow or not elDisp.foreverGlow:IsShown(), "no defensive glow out of combat")

    hp = 60
    combat = true
    fire("PLAYER_REGEN_DISABLED")
    CDM.Rebuild()
    assert(not elDisp.foreverGlow or not elDisp.foreverGlow:IsShown(), "no defensive glow above threshold")

    hp = 30
    fire("UNIT_HEALTH", "player")
    CDM.Rebuild()
    assert(elDisp.foreverGlow and elDisp.foreverGlow:IsShown(), "defensive glow in combat at low HP")
    assert(math.abs(elDisp.foreverGlow.texture.color[3] - CDM.glowColors.defensive[3]) < 1e-6, "sky-blue defensive glow")
    assert(elDisp.popFrame and elDisp.popFrame:IsShown(), "defensive trigger pops")
    tick(0.35)

    cooldowns.Dispersion = { now - 1, 30, 1 }
    CDM.Rebuild()
    assert(not elDisp.foreverGlow:IsShown(), "no defensive glow while on cooldown")
    cooldowns.Dispersion = nil
    hp = 100

    -- 4) Target interrupt trigger (interrupts only, respects notInterruptible and range)
    castInfo = { "Fireball", nil, nil, nil, nil, nil, nil, nil, false }
    fire("UNIT_SPELLCAST_START", "target")
    CDM.Rebuild()
    assert(elSilence.foreverGlow and elSilence.foreverGlow:IsShown(), "interrupt glows on interruptible target cast")
    assert(math.abs(elSilence.foreverGlow.texture.color[1] - CDM.glowColors.interrupt[1]) < 1e-6, "violet interrupt glow")
    assert(not elScream.foreverGlow or not elScream.foreverGlow:IsShown(), "non-interrupt CC does not glow")
    assert(elSilence.popFrame and elSilence.popFrame:IsShown(), "interrupt trigger pops")
    tick(0.35)

    castInfo[9] = true
    fire("UNIT_SPELLCAST_NOT_INTERRUPTIBLE", "target")
    CDM.Rebuild()
    assert(not elSilence.foreverGlow:IsShown(), "no glow on uninterruptible cast")

    castInfo[9] = false
    outOfRange.Silence = true
    CDM.Rebuild()
    assert(not elSilence.foreverGlow:IsShown(), "no glow when interrupt is out of range")
    outOfRange.Silence = nil

    -- 5) Priority sort: interrupt < ready < GCD < 4s CD < 20s CD
    cg.sort, cg.showGCD = "priority", true
    cooldowns["Psychic Scream"] = { now - 10, 30, 1 } -- 20 s left
    cooldowns.Dispersion = { now - 26, 30, 1 }       -- 4 s left
    cooldowns.Penance = { now - 0.5, 1.5, 1 }        -- 1.0 s GCD (stays in ready bucket)
    CDM.Rebuild()
    tick(0.25)
    local xSilence = elSilence.points[1][4]
    local xPenance = elPenance.points[1][4]
    local xDisp = elDisp.points[1][4]
    local xScream = elScream.points[1][4]
    assert(xSilence < xPenance and xPenance < xDisp and xDisp < xScream,
        "priority sort order: interrupt < ready/GCD < short CD < long CD")

    -- Restore mocks and remove temporary test group
    UnitHealth = savedHealth
    UnitCastingInfo, UnitChannelInfo, IsSpellInRange = savedCast, savedChannel, savedRange
    combat = savedCombat
    fire(combat and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED")
    cooldowns.Penance, cooldowns.Dispersion, cooldowns["Psychic Scream"] = nil, nil, nil
    spells[47585], spells[15487], spells[8122] = nil, nil, nil
    for i = #book, 1, -1 do
        if book[i] == "Dispersion" or book[i] == "Silence" or book[i] == "Psychic Scream" then table.remove(book, i) end
    end
    CDM.DeleteGroup(cid)
    fire("PLAYER_LOGIN")
end
-- Per-spell showSwipe / showTimer overrides and conditional glowWhen ("ready", "active", "expiring", "missing")
do
    local pid = CDM.CreateGroup("PerSpell", "icons")
    local pg = CDM.Group(pid)
    pg.items = {}
    CDM.AddItem(pid, "cooldown", 47540) -- 1: Penance
    CDM.AddItem(pid, "buff", 33151)     -- 2: Surge of Light
    CDM.AddItem(pid, "debuff", 589)     -- 3: Shadow Word: Pain
    local eCd, eBuff, eDot = pg.items[1], pg.items[2], pg.items[3]
    spells[589] = { "Shadow Word: Pain", "swp-icon" }
    eDot.showMissing = true

    -- 1) Per-spell showSwipe / showTimer overrides
    cooldowns.Penance = { now - 2, 10, 1 }
    pg.showSwipe, pg.showTimer = true, true
    CDM.Rebuild()
    local pc = _G["ForeverStockUICDM" .. pid]
    local elCd = pc.elements[1]
    assert(elCd.cooldown:IsShown() and elCd.timer.text ~= "", "group defaults show swipe and timer")

    eCd.showSwipe, eCd.showTimer = "off", "off"
    CDM.Rebuild()
    assert(not elCd.cooldown:IsShown() and elCd.timer.text == "", "entry 'off' hides swipe and timer")

    pg.showSwipe, pg.showTimer = false, false
    eCd.showSwipe, eCd.showTimer = "on", "on"
    CDM.Rebuild()
    assert(elCd.cooldown:IsShown() and elCd.timer.text ~= "", "entry 'on' shows swipe and timer")

    eCd.showSwipe, eCd.showTimer = "", ""
    CDM.Rebuild()
    assert(not elCd.cooldown:IsShown() and elCd.timer.text == "", "entry '' inherits group off")
    pg.showSwipe, pg.showTimer = true, true

    -- 2) glowWhen = "ready"
    eCd.glowWhen = "ready"
    CDM.Rebuild()
    assert(not elCd.foreverGlow or not elCd.foreverGlow:IsShown(), "ready glow off while on cooldown")
    cooldowns.Penance = { 0, 0, 1 }
    CDM.Rebuild()
    assert(elCd.foreverGlow and elCd.foreverGlow:IsShown()
        and math.abs(elCd.foreverGlow.texture.color[1] - CDM.glowColors.proc[1]) < 1e-6,
        "ready glow on with proc colour when ready")

    -- 3) glowWhen = "active" (on buff and on cooldown's activeAura)
    eCd.glowWhen = ""
    eBuff.glowWhen = "active"
    local savedAura1 = auras.player.HELPFUL[1]
    auras.player.HELPFUL[1] = { name = "Surge of Light", icon = "x", count = 1, duration = 10,
        expiration = now + 8, caster = "player", id = 33151 }
    fire("UNIT_AURA", "player")
    CDM.Rebuild()
    local elBuff = pc.elements[2]
    assert(elBuff.foreverGlow and elBuff.foreverGlow:IsShown()
        and math.abs(elBuff.foreverGlow.texture.color[2] - pg.activeColor[2]) < 1e-6,
        "active glow on while buff is up")
    assert(elBuff.popFrame and elBuff.popFrame:IsShown(), "active glow triggers pop once")
    tick(0.35)

    eCd.glowWhen = "active"
    eCd.activeAura = "33151"
    CDM.Rebuild()
    assert(elCd.foreverGlow and elCd.foreverGlow:IsShown(), "cooldown with activeAura glows when active")

    -- 4) glowWhen = "expiring"
    eBuff.glowWhen = "expiring"
    eBuff.warn = 3
    auras.player.HELPFUL[1].expiration = now + 7
    fire("UNIT_AURA", "player")
    CDM.Rebuild()
    assert(not elBuff.foreverGlow:IsShown(), "expiring glow off with 7s left")
    auras.player.HELPFUL[1].expiration = now + 2
    fire("UNIT_AURA", "player")
    CDM.Rebuild()
    assert(elBuff.foreverGlow and elBuff.foreverGlow:IsShown()
        and math.abs(elBuff.foreverGlow.texture.color[1] - CDM.glowColors.warn[1]) < 1e-6,
        "expiring glow on with warn colour in last 3s")

    -- 5) glowWhen = "missing"
    eDot.glowWhen = "missing"
    CDM.Rebuild()
    local elDot = pc.elements[3]
    assert(elDot.foreverGlow and elDot.foreverGlow:IsShown()
        and math.abs(elDot.foreverGlow.texture.color[1] - CDM.glowColors.warn[1]) < 1e-6,
        "missing glow on when debuff absent on target")

    auras.player.HELPFUL[1] = savedAura1
    fire("UNIT_AURA", "player")
    cooldowns.Penance = nil
    CDM.DeleteGroup(pid)
    fire("PLAYER_LOGIN")
end
-- New combat features: aura/stacks cond, translucent GCD, smooth slide, press anim, keybinds,
-- manual + stackCooldowns, disabled EditMode hiding, lethal execute highlight
do
    local savedAction, savedBind = GetActionInfo, GetBindingKey
    local savedMaxHp, savedHealth = UnitHealthMax, UnitHealth
    local savedAura1 = auras.player.HELPFUL[1]
    local targetHp, targetMaxHp = 50000, 50000
    UnitHealthMax = function(u) return u == "target" and targetMaxHp or 100 end
    UnitHealth = function(u) return u == "target" and targetHp or 100 end
    GetActionInfo = function(slot)
        if slot == 1 then return "spell", 47540 end
    end
    GetBindingKey = function(cmd)
        if cmd == "ACTIONBUTTON1" then return "SHIFT-Q" end
    end
    CDM.InvalidateKeybinds()

    spells[32379] = { "Shadow Word: Death", "swd-icon" }
    book[#book + 1] = "Shadow Word: Death"
    fire("PLAYER_LOGIN")

    local fid = CDM.CreateGroup("Features8", "icons")
    local fg = CDM.Group(fid)
    fg.items = {}
    CDM.AddItem(fid, "cooldown", 47540) -- 1: Penance
    CDM.AddItem(fid, "cooldown", 32379) -- 2: Shadow Word: Death (execute)
    CDM.AddItem(fid, "cooldown", 17)    -- 3: Power Word: Shield
    local e1, e2, e3 = fg.items[1], fg.items[2], fg.items[3]
    CDM.Rebuild()
    local fc = _G["ForeverStockUICDM" .. fid]
    local el1, el2, el3 = fc.elements[1], fc.elements[2], fc.elements[3]

    -- 1) Aura/stacks condition + stack count on skill icon
    e1.glowWhen = "aura"
    e1.condAura = 33151
    e1.condUnit = "player"
    e1.condStacks = 3
    auras.player.HELPFUL[1] = { name = "Surge of Light", icon = "x", count = 2, duration = 10,
        expiration = now + 8, caster = "player", id = 33151 }
    fire("UNIT_AURA", "player")
    CDM.Rebuild()
    assert(el1.count.text == 2, "aura stack count shown on skill icon")
    assert(not el1.foreverGlow or not el1.foreverGlow:IsShown(), "aura cond does not glow below threshold")
    auras.player.HELPFUL[1].count = 3
    fire("UNIT_AURA", "player")
    CDM.Rebuild()
    assert(el1.count.text == 3 and el1.foreverGlow and el1.foreverGlow:IsShown(), "aura cond glows at >= X stacks")
    e1.condStacks = 0
    auras.player.HELPFUL[1].count = 0
    fire("UNIT_AURA", "player")
    CDM.Rebuild()
    assert(el1.foreverGlow and el1.foreverGlow:IsShown(), "aura cond with 0 stacks glows when present")
    e1.glowWhen, e1.condAura = "", ""
    auras.player.HELPFUL[1] = savedAura1
    fire("UNIT_AURA", "player")

    -- 2) Translucent dark GCD spiral without centre numbers vs full personal CD
    fg.showGCD = true
    cooldowns.Penance = { now - 0.5, 1.5, 1 }
    CDM.Rebuild()
    assert(el1.cooldown:IsShown() and el1.cooldown:GetAlpha() < 0.6 and el1.timer.text == ""
        and math.abs(el1.texture.color[1] - 1) < 1e-6, "GCD uses translucent spiral, bright icon, no numbers")
    cooldowns.Penance = { now - 2, 10, 1 }
    CDM.Rebuild()
    assert(el1.cooldown:GetAlpha() == 1 and el1.timer.text ~= "", "personal CD uses full spiral and timer")
    cooldowns.Penance = nil

    -- 3) Keybind label in top-right corner
    CDM.Rebuild()
    assert(el1.keybind and el1.keybind.text == "S-Q", "keybind formatted on icon")
    fg.showKeybind = false
    CDM.Rebuild()
    assert(el1.keybind.text == "", "keybind hidden when showKeybind = false")
    fg.showKeybind = true

    -- 4) Manual list order + stackCooldowns = true + smooth slide animation
    fg.sort, fg.stackCooldowns, fg.animateMove = "manual", true, true
    CDM.Rebuild()
    tick(0.25)
    local x1Start = el1.points[1][4]
    local x2Start = el2.points[1][4]
    assert(x1Start < x2Start, "ready manual order: 1 before 2")
    cooldowns.Penance = { now - 2, 10, 1 }
    CDM.Rebuild()
    tick(0.05) -- mid-slide
    local xMid = el1.points[1][4]
    assert(xMid > x1Start, "icon slides smoothly toward tail")
    tick(0.25) -- finished
    assert(el1.points[1][4] > el2.points[1][4] and el1.points[1][4] > el3.points[1][4],
        "cooldown moved to right tail while keeping ready order")
    cooldowns.Penance = nil
    CDM.Rebuild()
    tick(0.05)
    assert(el1:GetFrameLevel() > el2:GetFrameLevel(), "icon moving forward rises above neighbours")
    tick(0.25)
    assert(el1.points[1][4] == x1Start, "ready skill returns to its original manual list position")

    -- 4b) Glowing color-matched leading edge along the dark cooldown spiral
    assert(not el1.cdEdge or not el1.cdEdge:IsShown(), "no spiral edge when ready")
    cooldowns.Penance = { now - 0.5, 1.5, 1 } -- GCD: no personal spiral edge
    CDM.Rebuild()
    assert(not el1.cdEdge or not el1.cdEdge:IsShown(), "no spiral edge on GCD")
    cooldowns.Penance = { now - 3, 12, 1 } -- 25% progress (3 o'clock): pointing right
    CDM.Rebuild()
    assert(el1.cdEdge and el1.cdEdge:IsShown(), "spiral edge shown on personal cooldown")
    local _, _, _, ex, ey = el1.cdEdge:GetPoint(1)
    assert(ex > 0 and math.abs(ey) < 0.01, "25% cooldown edge points right (3 o'clock)")
    local midAlpha = el1.cdEdge.color[4]
    cooldowns.Penance = { now - 9.6, 12, 1 } -- 80% progress, 2.4s left (inside wake window)
    CDM.Rebuild()
    local _, _, _, ex2, ey2 = el1.cdEdge:GetPoint(1)
    assert(ex2 < 0 and ey2 > 0 and el1.cdEdge.color[4] > midAlpha,
        "80% cooldown edge points upper-left and brightens in wake window")
    fg.showSwipe = false
    CDM.Rebuild()
    assert(not el1.cdEdge:IsShown(), "spiral edge hidden when swipe is disabled")
    fg.showSwipe = true
    cooldowns.Penance = nil
    CDM.Rebuild()
    tick(0.25)
    assert(not el1.cdEdge:IsShown(), "spiral edge hidden when cooldown ends")

    -- 5) Press animation on UNIT_SPELLCAST_SENT
    fire("UNIT_SPELLCAST_SENT", "player", "Penance")
    assert(el1.pressFlash and el1.pressFlash:IsShown(), "pressFlash shown on cast sent")
    tick(0.08)
    assert(el1.texture.points[1][2] > 2, "icon texture shrinks inward mid-press")
    tick(0.15)
    assert(not el1.pressFlash:IsShown() and el1.texture.points[1][2] == 2, "press animation restores inset")

    -- 6) Lethal execute highlight + 0..100% guard
    CDM.RecordDamage("Shadow Word: Death", 2500)
    targetMaxHp, targetHp = 50000, 4000
    CDM.Rebuild()
    assert(not el2.foreverGlow or not el2.foreverGlow:IsShown(), "no execute glow above lethal hp")
    targetHp = 2000
    fire("UNIT_HEALTH", "target")
    CDM.Rebuild()
    assert(el2.foreverGlow and el2.foreverGlow:IsShown()
        and math.abs(el2.foreverGlow.texture.color[1] - CDM.glowColors.execute[1]) < 1e-6,
        "crimson execute glow when target hp <= lethal damage")
    targetMaxHp, targetHp = 100, 15
    CDM.Rebuild()
    assert(not el2.foreverGlow:IsShown(), "0..100% target guard prevents false execute glow")

    -- Custom executeGlow on any spell
    targetMaxHp, targetHp = 50000, 1500
    CDM.RecordDamage("Penance", 2000)
    e1.executeGlow = true
    CDM.Rebuild()
    assert(el1.foreverGlow and el1.foreverGlow:IsShown(), "custom executeGlow highlights lethal spell")

    -- 7) Disabled group hidden in Edit Mode (isActive == false)
    local savedReg = ui.RegisterEditFrame
    local fakeEntry = {}
    if not savedReg then ui.RegisterEditFrame = function() return fakeEntry end end
    local eid = CDM.CreateGroup("EditHide", "icons")
    local eg = CDM.Group(eid)
    CDM.Rebuild()
    local ec = _G["ForeverStockUICDM" .. eid]
    assert(ec.editEntry and ec.editEntry.isActive() == true, "enabled group active in Edit Mode")
    eg.enabled = false
    CDM.Rebuild()
    assert(ec.editEntry.isActive() == false and not ec:IsShown(), "disabled group hidden in Edit Mode")
    CDM.DeleteGroup(eid)
    ui.RegisterEditFrame = savedReg

    -- Restore mocks
    GetActionInfo, GetBindingKey = savedAction, savedBind
    UnitHealthMax, UnitHealth = savedMaxHp, savedHealth
    CDM.InvalidateKeybinds()
    spells[32379] = nil
    for i = #book, 1, -1 do if book[i] == "Shadow Word: Death" then table.remove(book, i) end end
    CDM.DeleteGroup(fid)
    fire("PLAYER_LOGIN")
end
-- load conditions
group.load.when = "combat"
assert(not CDM.LoadAllowed(group))
group.load.when, group.load.tree = "always", 3
assert(not CDM.LoadAllowed(group), "talent tree condition")
group.load.tree = 2
assert(CDM.LoadAllowed(group))
-- group operations
local copyId = CDM.DuplicateGroup(id)
assert(CDM.Group(copyId) and #CDM.Group(copyId).items == 5)
CDM.DeleteGroup(copyId)
assert(not CDM.Group(copyId))
local before = #CDM.Groups()
CDM.MoveGroup(id, -1)
assert(CDM.Groups()[before - 1].id == id, "groups reorder")
assert(_G["ForeverStockUICDM" .. id], "each group is its own container")
-- Default positions: icon groups stack under each other without overlapping, bars sit to the left.
tick(0.2)
local tops, seen = {}, {}
for _, g in ipairs(CDM.Groups()) do
    local c = _G["ForeverStockUICDM" .. g.id]
    local point, _, _, x, y = c:GetPoint(1)
    assert(point == "TOP" or point == "TOPRIGHT", "default anchor")
    local key = point .. x .. ":" .. y
    assert(not seen[key], "two groups share one default spot")
    seen[key] = true
    if point == "TOP" then tops[#tops + 1] = { y = y, h = c:GetHeight() } else assert(x < 0, "bars to the left") end
end
for i = 2, #tops do
    assert(tops[i].y <= tops[i - 1].y - tops[i - 1].h, "the next icon group starts below the previous one")
end

---------------------------------------------------------------------------------------------------
-- Click-casting
---------------------------------------------------------------------------------------------------
local attrs, snippet = CC.Plan({
    { key = "BUTTON1", mods = "shift-", action = "spell", value = "Renew" },
    { key = "BUTTON2", mods = "", action = "menu" },
    { key = "MOUSEWHEELUP", mods = "ctrl-", action = "spell", value = "Penance" },
    { key = "F", mods = "alt-", action = "macrotext", value = "/cast [target=mouseover] Renew" },
    { key = "BUTTON3", mods = "", action = "spell", value = "" },   -- incomplete: skipped
})
assert(attrs["shift-type1"] == "spell" and attrs["shift-spell1"] == "Renew" and attrs.type2 == "menu")
assert(attrs["type-fuicc1"] == "spell" and attrs["spell-fuicc1"] == "Penance")
assert(attrs["type-fuicc2"] == "macro" and attrs["macrotext-fuicc2"]:find("mouseover"))
assert(attrs.type3 == nil, "incomplete bindings are skipped")
assert(snippet:find('SetBindingClick%(true, "CTRL%-MOUSEWHEELUP", self, "fuicc1"%)'))
assert(snippet:find('SetBindingClick%(true, "ALT%-F", self, "fuicc2"%)'))
-- Both keyboard layouts: the Russian letter of the same key clicks the same virtual button, keys are
-- kept by their English name, and the setting off binds the English key only.
assert(snippet:find('SetBindingClick%(true, "ALT%-А", self, "fuicc2"%)'), "F is also bound as its Russian letter")
assert(select(2, snippet:gsub("SetBindingClick", "")) == 3, "wheel: no twin")
do
    local _, russian = CC.Plan({ { key = "Й", mods = "shift-", action = "spell", value = "Renew" } })
    assert(russian:find('"SHIFT%-Q"') and russian:find('"SHIFT%-Й"'), "a key captured in the Russian layout")
    local _, twice = CC.Plan({ { key = "Q", mods = "", action = "spell", value = "Renew" },
        { key = "Й", mods = "", action = "spell", value = "Heal" } })
    assert(select(2, twice:gsub('"Q"', "")) == 1 and select(2, twice:gsub('"Й"', "")) == 1, "one key, one binding")
    ui.Settings().keyBothLayouts = false
    local _, english = CC.Plan({ { key = "Й", mods = "", action = "spell", value = "Renew" } })
    assert(english:find('"Q"') and not english:find("Й"), "setting off: the English key only")
    ui.Settings().keyBothLayouts = nil
    assert(ui.KeyLayout.Normalize("й") == "Q" and ui.KeyLayout.Normalize("1") == "1"
        and ui.KeyLayout.Normalize("BUTTON1") == "BUTTON1" and ui.KeyLayout.Normalize("ю") == ".")
end

local button = CreateFrame("Button", "CompactRaidFrame1", UIParent)
button.healthBar = CreateFrame("StatusBar", nil, button)
button.healthBar.width, button.healthBar.height = 70, 30
button.attributes.unit = "raid1"
button.attributes.type1 = "target"
button.scripts.OnClick = function() end
fire("RAID_ROSTER_UPDATE")
CC.Add(1, "BUTTON1", "", "spell", "Renew")
assert(button.attributes.type1 == "spell" and button.attributes.spell1 == "Renew", "bindings land on client buttons")
assert(button.wraps and button.wraps.OnEnter and button.wraps.OnLeave, "secure wrappers for wheel and keys")
-- Sticky bindings: one owner at a time, the leaving button forgets itself, and a key that fires
-- with the cursor off the button is cancelled instead of casting on the old unit.
assert(button.wraps.OnEnter:find("HOVER:ClearBindings%(%)") and button.wraps.OnEnter:find("HOVER = self"),
    "entering a button clears the previous owner")
assert(button.wraps.OnLeave:find("self:ClearBindings%(%)") and button.wraps.OnHide == button.wraps.OnLeave,
    "leaving and hiding drop the bindings")
assert(button.wraps.OnClick and button.wraps.OnClick:find("IsUnderMouse") and button.wraps.OnClick:find("return false"),
    "a binding fired off the button is cancelled")

-- /fuikeys debug: guard support and the owner, ASCII only.
do
    local support = CC.Support()
    assert(support.probed and support.guard and support.watch == nil, "the guard probe, no watcher")
    local printed = {}
    local savedPrint = print
    print = function(text) printed[#printed + 1] = text end
    CC.PrintDebug()
    print = savedPrint
    assert(printed[1] and printed[1]:find("guard=true", 1, true) and not printed[1]:find("watch"), "debug line")
    for _, text in ipairs(printed) do assert(not text:find("[\128-\255]"), "debug output is ASCII") end
end
-- Bindings are cleared only on a button the cursor entered since the last release (each clear makes the
-- client fire UPDATE_BINDINGS): a release or a roster burst must not touch every button.
released = {}
CC.ReleaseStale()
button.scripts.OnLeave(button)
assert(next(released) == nil, "a button never entered is not cleared")
button.scripts.OnEnter(button)
released, hovering = {}, nil
CC.ReleaseStale()
assert(released[button], "bindings of a button the cursor left are dropped out of combat")
released = {}
CC.ReleaseStale()
assert(not released[button], "once released, not cleared again")
button.scripts.OnEnter(button)
released, hovering = {}, button
CC.ReleaseStale()
assert(not released[button], "the button under the cursor keeps its bindings")
CC.ReleaseStale(true)
assert(released[button], "all: every button is cleared")
button.scripts.OnEnter(button)
released, hovering = {}, nil
button.scripts.OnLeave(button)
assert(released[button], "the plain OnLeave hook drops them too")
-- 2026-12-02: clicks act on press; the client registering its clicks again gets ours back (after combat in combat)
do
    local registered = {}
    methods.RegisterForClicks = function(self, ...) registered[self] = table.concat({ ... }, ",") end
    local fresh = CreateFrame("Button", nil, UIParent)
    fresh.scripts.OnClick = function() end
    CC.Attach(fresh)
    assert(registered[fresh] == "AnyDown", "clicks and keys act on press by default")
    local before = CC.stats.reregistered
    fresh:RegisterForClicks("LeftButtonDown", "RightButtonUp")   -- the client sets its button up again
    assert(registered[fresh] == "AnyDown" and CC.stats.reregistered == before + 1, "ours come back at once")
    combat = true
    fresh:RegisterForClicks("LeftButtonDown", "RightButtonUp")
    assert(registered[fresh] == "LeftButtonDown,RightButtonUp", "nothing is registered in combat")
    combat = false
    fire("PLAYER_REGEN_ENABLED")
    tick(0.05)
    assert(registered[fresh] == "AnyDown", "after combat")
    CC.Live().downClick = false
    CC.Apply()
    assert(registered[fresh] == "AnyUp", "on release when switched off")
    CC.Live().downClick = true
    CC.Apply()
    assert(registered[fresh] == "AnyDown")
    methods.RegisterForClicks = nil
end
-- roster events of a burst: one release and one hint refresh on the next frame
do
    button.scripts.OnEnter(button)
    released, hovering = {}, nil
    fire("RAID_ROSTER_UPDATE")
    fire("PARTY_MEMBERS_CHANGED")
    fire("RAID_ROSTER_UPDATE")
    assert(not released[button], "nothing is cleared inside the burst")
    tick(0.02)
    assert(released[button], "one release after the burst")
end
button.scripts.OnEnter(button)
hovering = nil
combat, released = true, {}
CC.ReleaseStale()
button.scripts.OnLeave(button)
assert(next(released) == nil, "nothing insecure touches bindings in combat")
combat = false
CC.Remove(1, 1)
assert(button.attributes.type1 == "target" and button.attributes.spell1 == nil, "the client default comes back")
combat = true
CC.Add(1, "BUTTON2", "shift-", "spell", "Penance")
assert(button.attributes["shift-type2"] == nil and ui.HasCombatQueue(), "no attribute changes in combat")
combat = false
fire("PLAYER_REGEN_ENABLED")
assert(button.attributes["shift-type2"] == "spell", "applied after combat")
talentGroup = 2
fire("ACTIVE_TALENT_GROUP_CHANGED")
tick(0.1)
assert(button.attributes["shift-type2"] == nil, "the second talent spec has its own set")
talentGroup = 1
fire("ACTIVE_TALENT_GROUP_CHANGED")
tick(0.1)
assert(button.attributes["shift-type2"] == "spell")

-- A chosen binding gets a new key: the old key goes, another binding on the new key is dropped.
do
    local list = CC.List(1)
    local saved = ui.CopyTable(list)
    for i = #list, 1, -1 do list[i] = nil end
    CC.Add(1, "BUTTON1", "", "spell", "Renew")
    CC.Add(1, "BUTTON2", "", "spell", "Penance")
    assert(CC.Replace(1, 1, "BUTTON3", "", "spell", "Renew") == 1 and #list == 2 and list[1].key == "BUTTON3"
        and list[1].value == "Renew" and not CC.Find(list, "BUTTON1", ""), "the old key of the spell is replaced")
    assert(button.attributes.type1 == "target" and button.attributes.type3 == "spell", "and applied")
    assert(CC.Replace(1, 1, "BUTTON2", "", "spell", "Renew") == 1 and #list == 1 and list[1].value == "Renew",
        "the binding that had the new key is dropped")
    for i = #list, 1, -1 do list[i] = nil end
    for i, binding in ipairs(saved) do list[i] = binding end
    CC.Apply()
end

-- Hint panel: key — icon — name of the active set
local hints = CC.hints
local hintCfg = CC.Data().hints
hintCfg.show = "group"
CC.RefreshHints()
assert(not hints.shown, "solo: the panel waits for a group")
hintCfg.show = "always"
CC.RefreshHints()
assert(hints.shown and hints.rows[1].shown, "bindings are listed")
assert(hints.rows[1].key.text == "Shift+ПКМ" and hints.rows[1].name.text == "Penance"
    and hints.rows[1].icon.texture == "Interface\\Icons\\Penance", "combination, icon and spell name")
hintCfg.show = "hover"
CC.RefreshHints()
assert(not hints.shown)
CC.SetHovered(true)
assert(hints.shown, "shown while a unit frame is hovered")
CC.SetHovered(false)
assert(not hints.shown)
hintCfg.show = "always"
hintCfg.alpha = 0.4
CC.RefreshHints()
assert(hints.alpha == 0.4, "panel opacity")
SlashCmdList.FOREVERUIKEYS("")
assert(not hintCfg.enabled and not hints.shown, "/fuikeys turns the hints off")
ForeverStockUI_ToggleKeyHints()
assert(hintCfg.enabled and hints.shown, "the key binding turns them back on")
SlashCmdList.FOREVERUIKEYS("off")
assert(not hintCfg.enabled)
SlashCmdList.FOREVERUIKEYS("on")
hintCfg.show = "group"

---------------------------------------------------------------------------------------------------
-- Raid frames
---------------------------------------------------------------------------------------------------
local deco
RF.EachFrame(function(frame, d) if frame == button then deco = d end end)
assert(deco, "the client button is decorated")
assert(button.healthBar.barTexture and deco.layer.level > button.level, "Forever texture, click-through layer above")
local settings = Suite.Part("raid")
-- What the client's raid profile does is left to it (removed 2026-11-26): no own name, health text, colour,
-- incoming heals, shield line or target border, and no health events.
tick(0.05)
assert(deco.name == nil and deco.text == nil and deco.heal == nil and deco.shield == nil and deco.target == nil,
    "no own name, health text, heal bar, shield line or target border")
assert(RF.DrawBars == nil and RF.LayoutPets == nil and RF.PetMode == nil and RF.CutName == nil,
    "the removed parts have no code left")
for _, key in ipairs({ "rfNameCustom", "rfDeficitText", "rfHealthColorMode", "rfHealPrediction", "rfShield",
    "rfHideAbsorbGlow", "rfPetMode", "rfPetAuras", "rfTarget" }) do
    assert(RF.defaults[key] == nil and RF.removedKeys[key], "no default, stored value wiped: " .. key)
end
do
    local registered = false
    for _, event in ipairs({ "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_CONNECTION", "PLAYER_TARGET_CHANGED" }) do
        if events[event] and events[event][RF.events] then registered = true end
    end
    assert(not registered, "health and target events are not listened to")
end
button.scripts.OnEnter(button)
assert(deco.hoverEdge.shown and deco.hoverFill.shown, "hover highlight")
settings.rfHoverStyle = "border"
RF.Apply()
assert(deco.hoverEdge.shown and not deco.hoverFill.shown, "border only")
settings.rfHoverStyle = "both"
button.scripts.OnLeave(button)
assert(not deco.hoverEdge.shown and not deco.hoverFill.shown, "the highlight leaves with the cursor")
button.scripts.OnEnter(button)
tick(0.6)
assert(not deco.hoverEdge.shown, "a highlight whose OnLeave was lost is swept away")
-- debuffs: the one the priest can dispel (magic) comes first and larger; no highlight on the frame
-- (removed 2026-11-25)
local magic = { name = "Frost Nova", icon = "f", type = "Magic", duration = 8, expiration = now + 4 }
local poison = { name = "Poison", icon = "p", type = "Poison", duration = 8, expiration = now + 4 }
RF.DrawAuras(deco, {}, { poison, magic }, now)
assert(deco.debuffs[1].texture.texture == "f" and deco.debuffs[1].width > deco.debuffs[2].width,
    "dispellable debuffs come first and larger")
assert(deco.dispelTint == nil and deco.dispelOutline == nil and deco.border == nil and deco.role == nil,
    "no dispel highlight, threat border or own role icon any more")
RF.DrawAuras(deco, {}, { poison }, now)
assert(deco.debuffs[1].shown and deco.debuffs[1].texture.texture == "p" and not deco.debuffs[2].shown,
    "a debuff the player cannot dispel is still drawn")
-- indicators claim their aura and leave the buff row
auras.raid1.HELPFUL[1] = { name = "Renew", icon = "r", duration = 15, expiration = now + 10, caster = "player", id = 139 }
deco.auraDirty = true
RF.MarkDirty()
tick(0.05)
local renewIndicator
for _, widget in pairs(deco.indicators) do if widget.shown and widget.stamp and widget.stamp.name == "Renew" then renewIndicator = widget end end
assert(renewIndicator and renewIndicator.cooldown.cd, "Renew indicator with its duration spiral")
assert(not (deco.buffs[1] and deco.buffs[1].shown), "the indicated Renew is not drawn twice")
-- Hide the client auras so they do not catch clicks
button.buffFrames = { CreateFrame("Frame", nil, button) }
RF.Apply()
assert(button.buffFrames[1].alpha == 0, "client aura icons are hidden")

-- One shield on one ally must not appear on the other frames.
local others = {}
for i = 2, 3 do
    local frame = CreateFrame("Button", "CompactRaidFrame" .. i, UIParent)
    frame.healthBar = CreateFrame("StatusBar", nil, frame)
    frame.healthBar.width, frame.healthBar.height = 70, 30
    frame.attributes.unit = "raid" .. i
    others[i] = frame
end
fire("RAID_ROSTER_UPDATE")
auras.raid2.HELPFUL[1] = { name = "Power Word: Shield", icon = "s", duration = 30, expiration = now + 25, caster = "player", id = 17 }
fire("UNIT_AURA", "raid2")
tick(0.05)
local function shieldShown(frame)
    local found
    RF.EachFrame(function(f, d)
        if f == frame then
            for _, widget in pairs(d.indicators) do
                if widget.shown and widget.stamp and widget.stamp.name == "Power Word: Shield" then found = true end
            end
            for _, icon in ipairs(d.buffs) do if icon.shown and icon.texture.texture == "s" then found = true end end
        end
    end)
    return found
end
assert(shieldShown(others[2]), "the shielded ally shows the shield")
assert(not shieldShown(others[3]) and not shieldShown(button), "other allies do not")
fire("UNIT_AURA", "raid3")
fire("UNIT_AURA", "raid1")
tick(0.05)
assert(not shieldShown(others[3]) and not shieldShown(button), "not even after their own updates")
auras.raid2.HELPFUL[1] = nil
fire("UNIT_AURA", "raid2")
tick(0.05)
assert(not shieldShown(others[2]), "the shield disappears when it fades")
-- a recycled button that now shows another unit never keeps the old unit's auras
auras.raid2.HELPFUL[1] = { name = "Power Word: Shield", icon = "s", duration = 30, expiration = now + 25, caster = "player", id = 17 }
fire("UNIT_AURA", "raid2")
tick(0.05)
others[2].attributes.unit = "raid3"
others[2].unit, others[2].displayedUnit = "raid2", "raid2"   -- stale Lua fields of the client code
fire("UNIT_AURA", "raid2")
tick(0.05)
tick(0.6)
tick(0.05)
assert(not shieldShown(others[2]), "the recycled frame drops the old shield")
-- The client can report one unit on several buttons while drawing different names on them:
-- the name on the button decides which unit each frame reads.
local realUnitName = UnitName
function UnitName(unit)
    if unit == "player" then return "Tester" end
    if unit == "raid1" or unit == "raid2" or unit == "raid3" then return "N" .. unit end
    return realUnitName(unit)
end
local labelled = { [button] = "Nraid1", [others[2]] = "Nraid2", [others[3]] = "Nraid3-Realm" }
for frame, text in pairs(labelled) do
    frame.name = frame:CreateFontString()
    frame.name:SetText(text)
    frame.attributes.unit = "raid2"
    frame.unit, frame.displayedUnit = "raid2", "raid2"
end
auras.raid2.HELPFUL[1] = { name = "Power Word: Shield", icon = "s", duration = 30, expiration = now + 25, caster = "player", id = 17 }
tick(0.6)
tick(0.05)
fire("UNIT_AURA", "raid2")
tick(0.05)
assert(RF.UnitOf(others[3]) == "raid3" and RF.UnitOf(button) == "raid1", "the unit follows the name on the button")
assert(shieldShown(others[2]), "the shield stays on the shielded ally")
assert(not shieldShown(button) and not shieldShown(others[3]), "and only there, even when the client reports one unit")
UnitName = realUnitName
for frame in pairs(labelled) do frame.name = nil end
-- Renewed Hope from Power Word: Shield lands on the whole party: hidden from the buff icons by default.
for _, frame in ipairs({ button, others[2], others[3] }) do frame.attributes.unit = nil end
button.attributes.unit, others[2].attributes.unit, others[3].attributes.unit = "raid1", "raid2", "raid3"
tick(0.6)
tick(0.05)
for _, unit in ipairs({ "raid1", "raid2", "raid3" }) do
    table.insert(auras[unit].HELPFUL, 1, { name = "Renewed Hope", icon = "hope", duration = 60, expiration = now + 50,
        caster = "player", id = 63944 })
    fire("UNIT_AURA", unit)
end
tick(0.05)
local function hopeShown(frame)
    local found
    RF.EachFrame(function(f, d)
        if f == frame then for _, icon in ipairs(d.buffs) do if icon.shown and icon.texture.texture == "hope" then found = true end end end
    end)
    return found
end
assert(Suite.Part("raid").rfBuffTrack == RF.defaultExclusionText.rfBuffTrack and Suite.Part("raid").rfDebuffHide == nil,
    "the recommended tracked list is the default; the hidden debuff list is gone")
assert(not hopeShown(button) and not hopeShown(others[2]) and not hopeShown(others[3]), "untracked buffs get no icon")
Suite.Part("raid").rfBuffTrack = "63944"; RF.Apply()
tick(0.05)
assert(hopeShown(button), "a tracked buff is drawn")
Suite.Part("raid").rfBuffFilter = "mine"; RF.Apply()
tick(0.05)
assert(hopeShown(button), "mine only keeps my tracked buff")
Suite.Part("raid").rfBuffTrack = ""; Suite.Part("raid").rfBuffFilter = "all"; RF.Apply()
tick(0.05)
assert(not hopeShown(button), "an empty tracked list draws no buff icons")
Suite.Part("raid").rfBuffTrack = RF.defaultExclusionText.rfBuffTrack; RF.Apply()
for _, unit in ipairs({ "raid1", "raid2", "raid3" }) do
    table.remove(auras[unit].HELPFUL, 1)
    fire("UNIT_AURA", unit)
end
tick(0.05)
button.attributes.unit, others[2].attributes.unit, others[3].attributes.unit = "raid1", "raid2", "raid3"
button.unit, button.displayedUnit, others[2].unit, others[2].displayedUnit, others[3].unit, others[3].displayedUnit = nil, nil, nil, nil, nil, nil
auras.raid2.HELPFUL[1] = nil
fire("UNIT_AURA", "raid2")
tick(0.6)
tick(0.05)

-- The client's roles (Suite.UnitRole still serves the healer mana alert)
local roles = { raid1 = "TANK", raid2 = "HEALER", raid3 = "DAMAGER" }
function UnitGroupRolesAssigned(unit)
    local role = roles[unit]
    return role == "TANK", role == "HEALER", role == "DAMAGER"
end
others[2].attributes.unit, others[2].unit, others[2].displayedUnit = "raid2", nil, nil
others[3].attributes.unit = "raid3"
button.roleIcon = CreateFrame("Frame", nil, button)
RF.Apply()
fire("PLAYER_ROLES_ASSIGNED")
tick(0.05)
local function decoOf(frame)
    local found
    RF.EachFrame(function(f, d) if f == frame then found = d end end)
    return found
end
-- Role icons: removed 2026-11-25. The client's own icon is left as it is (never faded or replaced).
local roleCfg = RF.Settings()
assert(button.roleIcon.alpha == nil or button.roleIcon.alpha == 1, "the client's role icon is untouched")
for _, key in ipairs({ "rfRoleMode", "rfRoleSet", "rfRoleSort", "rfThreat", "rfRangeMode", "rfDispelHighlight" }) do
    assert(roleCfg[key] == nil, "removed setting " .. key .. " is gone from the profile")
end
assert(RF.RoleMode == nil and RF.UpdateRole == nil and RF.ApplySort == nil, "no role icon or sort code left")
assert(type(RF.SetRoleTexture) == "function" and #RF.roleSets > 0, "the icon sets stay for the healer mana banner")
local sample = RF.BuildPreview(UIParent, 120, 48, "healer")
assert(sample.deco.role == nil, "no role icon in the preview")
-- The client's damage dealer icon can be faded; read from the client's own picture, never worked out.
do
    local rf = CreateFrame("Button", "CompactRaidFrame31", UIParent)
    rf.healthBar = CreateFrame("StatusBar", nil, rf)
    rf.attributes.unit = "raid3"
    local icon = rf:CreateTexture()
    function icon:SetTexCoord(l, r, t, b) self.coords = { l, r, t, b } end
    function icon:GetTexCoord()
        local c = self.coords or { 0, 1, 0, 1 }
        return c[1], c[3], c[1], c[4], c[2], c[3], c[2], c[4]
    end
    rf.roleIcon = icon
    local SHEET = "Interface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES"
    icon:SetTexture(SHEET)
    icon:SetTexCoord(20 / 64, 39 / 64, 22 / 64, 41 / 64)   -- the damage dealer circle
    RF.Register(rf)
    tick(0.05)
    assert(RF.ClientRoleOf(icon) == "DAMAGER" and icon.alpha == 0, "the client's damage dealer icon is faded")
    icon:SetTexCoord(0, 19 / 64, 22 / 64, 41 / 64)          -- the client draws a tank now
    assert(RF.ClientRoleOf(icon) == "TANK" and icon.alpha == 1, "a tank icon stays")
    icon:SetTexCoord(20 / 64, 39 / 64, 1 / 64, 20 / 64)
    assert(RF.ClientRoleOf(icon) == "HEALER" and icon.alpha == 1, "a healer icon stays")
    icon:SetTexture("Interface\\GroupFrame\\UI-Group-MainTankIcon")
    icon:SetTexCoord(0, 1, 0, 1)
    assert(RF.ClientRoleOf(icon) == nil and icon.alpha == 1, "the main tank icon is no role")
    icon:SetTexture("Interface\\Custom\\RoleIcon-DPS")
    assert(RF.ClientRoleOf(icon) == "DAMAGER" and icon.alpha == 0, "a dps file name counts as well")
    RF.Settings().rfHideDamagerIcon = false
    RF.Apply()
    assert(icon.alpha == 1, "turned off: the client's icon as it is")
    RF.Settings().rfHideDamagerIcon = true
    RF.Apply()
    assert(icon.alpha == 0, "on again")
    rf:Hide()
end

-- Power bar: lighter or custom colour, own height and gap (out of combat), divider, background
local function near(a, b) return math.abs(a - b) < 0.001 end
UnitPowerType = function() return 0, "MANA" end
local pf = CreateFrame("Button", "CompactRaidFrame9", UIParent)
pf.healthBar = CreateFrame("StatusBar", nil, pf)
pf.powerBar = CreateFrame("StatusBar", nil, pf)
pf.attributes.unit = "raid3"
local function rect(o, l, r, t, b)
    o.GetLeft, o.GetRight = function() return l end, function() return r end
    o.GetTop, o.GetBottom = function() return t end, function() return b end
    o.GetHeight = function() return t - b end
end
rect(pf, 100, 210, 600, 564)
rect(pf.healthBar, 101, 209, 599, 573)
rect(pf.powerBar, 101, 209, 572, 565)
pf.healthBar:SetPoint("TOPLEFT", pf, "TOPLEFT", 1, -1)
pf.healthBar:SetPoint("BOTTOMRIGHT", pf, "BOTTOMRIGHT", -1, 9)
pf.powerBar:SetPoint("TOPLEFT", pf.healthBar, "BOTTOMLEFT", 0, -1)
pf.powerBar:SetPoint("BOTTOMRIGHT", pf, "BOTTOMRIGHT", -1, 1)
RF.Register(pf)
tick(0.05)
local pdeco = decoOf(pf)
assert(pdeco and pdeco.powerBack and pdeco.powerDivider, "power bar extras")
pf.powerBar:SetStatusBarColor(0, 0, 1)   -- the client paints mana
local pc = function() return pf.powerBar.barColor end
assert(near(pc()[1], 0.25) and near(pc()[2], 0.25) and near(pc()[3], 1), "mana 25% lighter by default")
roleCfg.rfPowerLighten = 50
RF.Apply()
assert(near(pc()[1], 0.5), "lighten amount live")
roleCfg.rfPowerColorMode = "client"
RF.Apply()
assert(pc()[1] == 0 and pc()[3] == 1, "the client's colour back")
roleCfg.rfPowerColorMode = "custom"
RF.Apply()
assert(near(pc()[2], 0.5), "custom mana colour")
UnitPowerType = function() return 1, "RAGE" end
fire("RAID_ROSTER_UPDATE")
tick(0.05)
assert(near(pc()[1], 0.9) and near(pc()[2], 0.22), "custom colour follows the member's power type")
pf.powerBar:SetStatusBarColor(1, 0, 0)
assert(near(pc()[1], 0.9), "the client's repaint is replaced")
roleCfg.rfPowerColorMode, roleCfg.rfPowerLighten = "light", 25
UnitPowerType = function() return 0, "MANA" end
-- geometry: queued in combat, then our height with the client's insets
roleCfg.rfPowerHeight = 4
combat = true
RF.Apply()
assert(pf.powerBar.points[1][1] == "TOPLEFT" and ui.HasCombatQueue(), "no bar move in combat")
combat = false
fire("PLAYER_REGEN_ENABLED")
tick(0.05)
local pp, hp = pf.powerBar.points, pf.healthBar.points
assert(pp[1][1] == "BOTTOMLEFT" and pp[1][2] == pf and pp[1][4] == 1 and pp[1][5] == 1 and pp[2][4] == -1,
    "power bar keeps the client's insets")
assert(pf.powerBar.height == 4, "own power height")
assert(hp[1][1] == "TOPLEFT" and hp[1][4] == 1 and hp[1][5] == -1 and hp[2][1] == "BOTTOMRIGHT" and hp[2][2] == pf
    and hp[2][4] == -1 and hp[2][5] == 5, "health ends above the power bar")
-- The client anchors its power bar to the health bar on setup: the health bar must never hang on the
-- power bar, or the client's SetPoint fails ("HealthBar is dependent on this").
for _, p in ipairs(hp) do assert(p[2] ~= pf.powerBar, "no health -> power anchor") end
roleCfg.rfPowerGap, roleCfg.rfPowerDivider = 2, true
RF.Apply()
assert(pf.healthBar.points[2][5] == 7, "gap")
assert(pdeco.powerDivider.shown and pdeco.powerDivider.height == 2, "the divider fills the gap")
roleCfg.rfPowerBack = true
RF.Apply()
assert(pdeco.powerBack.shown and pdeco.powerBack.color[4] == 0.85, "own background under the power")
-- the client hides the power bar: extras go, its own geometry comes back on the next pass
pf.powerBar:Hide()
assert(not pdeco.powerDivider.shown, "no divider without a power bar")
tick(0.05)
assert(pf.healthBar.points[2][1] == "BOTTOMRIGHT" and pf.healthBar.points[2][5] == 9
    and pf.powerBar.points[1][1] == "TOPLEFT", "the client's anchors are back")
pf.powerBar:Show()
tick(0.05)
assert(pf.powerBar.points[1][1] == "BOTTOMLEFT" and pdeco.powerDivider.shown, "own geometry again")
-- a client setup that lays the bars out again: the saved anchors are dropped, the new ones saved
pf.powerBar:ClearAllPoints()
pf.powerBar:SetPoint("TOPLEFT", pf.healthBar, "BOTTOMLEFT", 0, -2)
RF.PowerRelaid(pdeco)
assert(pdeco.powerSaved == nil, "stale client anchors dropped")
RF.Apply()
assert(pf.powerBar.points[1][1] == "BOTTOMLEFT" and pdeco.powerSaved.power[1][5] == -2, "the new client anchors saved")
roleCfg.rfPowerHeight, roleCfg.rfPowerGap, roleCfg.rfPowerDivider, roleCfg.rfPowerBack = 0, 0, false, false
RF.Apply()
assert(pf.powerBar.points[1][5] == -2 and pdeco.powerSaved == nil and not pdeco.powerBack.shown,
    "0/0 gives the client's geometry back")
assert(RF.DescribePower(pdeco):find("Power: shown=1"), "/fuiraid power line")
-- the preview: rage for the tank, our height
roleCfg.rfPowerHeight = 5
local tankSample = RF.BuildPreview(UIParent, 120, 48, "tank")
assert(tankSample.powerBar.height == 5 and near(tankSample.powerBar.barColor[1], 1)
    and near(tankSample.powerBar.barColor[2], 0.25), "preview: rage, lighter, own height")
roleCfg.rfPowerHeight = 0
UnitPowerType = nil
pf:Hide()
local db = ui.Settings()
db.roleMarks, db.roleCache = { Nraid1 = "TANK" }, { old = { role = "HEALER" } }
RF.Apply()
assert(db.roleMarks == nil and db.roleCache == nil, "the data of the old role recognition is dropped")
-- pets: the role API is never asked about a pet token
local askedPet = false
local assigned = UnitGroupRolesAssigned
UnitGroupRolesAssigned = function(unit) if tostring(unit):find("pet") then askedPet = true end return assigned(unit) end
assert(Suite.UnitRole("raidpet1") == nil and not askedPet, "pets have no role")
UnitGroupRolesAssigned = assigned
-- sorting (removed 2026-11-25): the client's flow container keeps its own sort function, and a burst of
-- roster events neither swaps it nor makes the client lay the frames out again.
local originalSort = function(a, b) return a > b end
CompactRaidFrameContainer = CreateFrame("Frame", "CompactRaidFrameContainer", UIParent)
CompactRaidFrameContainer.flowSortFunc = originalSort
local relaid = 0
function CompactRaidFrameContainer_TryUpdate() relaid = relaid + 1 end
settings.rfRoleSort = true   -- a value left in an old profile
RF.Apply()
fire("PLAYER_REGEN_ENABLED")
for _ = 1, 5 do fire("RAID_ROSTER_UPDATE") end
tick(0.2)
assert(CompactRaidFrameContainer.flowSortFunc == originalSort and relaid == 0, "the client's sort and layout are left alone")
assert(settings.rfRoleSort == nil, "the old sort setting is dropped")
local unitExists = UnitExists

---------------------------------------------------------------------------------------------------
-- Profiles: copy, switch, spec binding, import/export
---------------------------------------------------------------------------------------------------
assert(Suite.NewProfile("Heal", Suite.ActiveProfileName()))
assert(Suite.SetProfile("Heal") and Suite.ActiveProfileName() == "Heal")
assert(CDM.Group(id), "the copy keeps the groups")
CDM.DeleteGroup(id)
Suite.SetProfile(Suite.DEFAULT_PROFILE)
assert(CDM.Group(id), "profiles are independent")
Suite.SetSpecProfile(2, "Heal")
talentGroup = 2
fire("ACTIVE_TALENT_GROUP_CHANGED")
assert(Suite.ActiveProfileName() == "Heal", "the talent spec switches the profile")
talentGroup = 1
local exported = Suite.Export()
local imported = assert(Suite.Import(exported))
assert(imported:find("Импорт") and Suite.DB().profiles[imported].cdm.groups, "import creates a profile")
assert(not Suite.Import("garbage"), "bad strings do not import")
assert(Suite.RenameProfile(imported, "Shared") and Suite.DB().profiles.Shared)
assert(Suite.DeleteProfile("Shared") and not Suite.DB().profiles.Shared)
-- profiles with the old exclusion list get the recommended tracked list and see anyone's buffs
Suite.Part("raid").rfBuffHide, Suite.Part("raid").rfBuffTrack, Suite.Part("raid").rfBuffFilter = "63944", nil, "mine"
RF.Apply()
assert(Suite.Part("raid").rfBuffHide == nil and Suite.Part("raid").rfBuffTrack == RF.defaultExclusionText.rfBuffTrack
    and Suite.Part("raid").rfBuffFilter == "all", "old profiles move to the tracked list")
-- healer basics: every healer class starts with them, the button adds only what is missing
do
    local names = {}
    for _, entry in ipairs(Suite.Part("raid").indicators) do names[entry.name] = true end
    assert(names["Defensive cooldown"] and names["Healing reduced"] and names["Renew"], "a priest starts with healer basics")
    assert(RF.AddPresets(Suite.Part("raid").indicators, RF.healerIndicators) == 0, "no duplicates")
    assert(RF.IsHidden(false, { id = 999999, name = "Something" }) and not RF.IsHidden(false, { id = 33206, name = "x" }),
        "only tracked buffs are drawn")
    -- an indicator for anyone's saves sees another healer's Pain Suppression even with "mine only" icons
    local index
    for i, entry in ipairs(Suite.Part("raid").indicators) do if entry.name == "Defensive cooldown" then index = i end end
    Suite.Part("raid").rfBuffFilter = "mine"
    RF.Apply()
    table.insert(auras.raid1.HELPFUL, { name = "Pain Suppression", icon = "ps", duration = 8, expiration = now + 6,
        caster = "raid2", id = 33206 })
    fire("UNIT_AURA", "raid1")
    tick(0.05)
    local d
    RF.EachFrame(function(f, dd) if f == button then d = dd end end)
    local widget = d.indicators[index]
    assert(widget and widget.shown and widget.square.texture == "ps", "others' saves reach the indicators")
    -- everyone's, others faded: another priest's Renew is faded, my own copy wins and is bright
    local renew = Suite.Part("raid").indicators[1]
    assert(renew.name == "Renew", "Renew is the first indicator")
    renew.mine, renew.dimOthers = false, true
    RF.Apply()
    local savedBuffs = auras.raid1.HELPFUL
    auras.raid1.HELPFUL = { { name = "Renew", icon = "renew", duration = 15, expiration = now + 9, caster = "raid2", id = 139 } }
    fire("UNIT_AURA", "raid1")
    tick(0.05)
    assert(d.indicators[1].shown and d.indicators[1].alpha == RF.OTHERS_ALPHA, "the others' Renew is faded")
    local othersStart = d.indicators[1].cooldown.start
    table.insert(auras.raid1.HELPFUL, { name = "Renew", icon = "renew", duration = 15, expiration = now + 3,
        caster = "player", id = 139 })
    fire("UNIT_AURA", "raid1")
    tick(0.05)
    assert(d.indicators[1].alpha == 1 and math.abs(d.indicators[1].cooldown.start - (othersStart - 6)) < 0.1,
        "my own Renew wins over the other priest's")
    auras.raid1.HELPFUL = savedBuffs
    renew.mine, renew.dimOthers = true, nil
    RF.Apply()
    fire("UNIT_AURA", "raid1")
    tick(0.05)
    -- list order is the layer order: moving an indicator up puts it over the ones below
    local list = Suite.Part("raid").indicators
    local first = d.indicators[1]
    assert(first and first.level > widget.level and widget.cooldown.level == widget.level + 1,
        "the first indicator is drawn above later ones")
    local renewLevel = first.level
    list[1], list[index] = list[index], list[1]
    RF.Apply()
    tick(0.05)
    assert(d.indicators[1].shown and d.indicators[1].square.texture == "ps" and d.indicators[1].level == renewLevel,
        "moved to the top, the save takes the top layer")
    list[1], list[index] = list[index], list[1]
    RF.Apply()
    table.remove(auras.raid1.HELPFUL)
    fire("UNIT_AURA", "raid1")
    Suite.Part("raid").rfBuffFilter = "all"
    RF.Apply()
    tick(0.05)
end
-- debuff exclusions are gone (2026-11-25): every debuff the filter allows is drawn, the old list too
do
    local d
    RF.EachFrame(function(f, dd) if f == button then d = dd end end)
    local sated = { name = "Sated", icon = "sated", type = "Magic", duration = 600, expiration = now + 500, id = 57724 }
    local nova = { name = "Frost Nova", icon = "f", type = "Magic", duration = 8, expiration = now + 4, id = 122 }
    Suite.Part("raid").rfDebuffHide = "57724, Frost Nova"   -- left in an old profile
    RF.Apply()
    RF.DrawAuras(d, {}, { sated, nova }, now)
    assert(d.debuffs[1].shown and d.debuffs[2].shown, "no debuff is hidden")
    assert(not RF.IsHidden(true, sated) and Suite.Part("raid").rfDebuffHide == nil, "the old list is dropped")
end
local onlyRaid = Suite.DecodeString(Suite.Export({ raid = true }))
assert(onlyRaid.profile.raid and not onlyRaid.profile.cdm, "partial export")

---------------------------------------------------------------------------------------------------
-- Cooldown Manager: class and talent tree presets, restoring defaults
---------------------------------------------------------------------------------------------------
do
    local function presetGroup(key)
        for _, g in ipairs(CDM.Groups()) do if g.preset == key then return g end end
    end
    local function find(g, spell)
        for i, e in ipairs(g.items) do if e.spell == spell then return e, i end end
    end
    local function setTree(tree)
        GetTalentTabInfo = function(i) return ({ "Discipline", "Holy", "Shadow" })[i], "", i == tree and 51 or 0 end
        ui.Fire("SuiteTalentsChanged")
    end
    local r = {}
    local essential = presetGroup("essential")
    assert(essential and essential.name == "Essential Cooldowns", "starting groups are marked")
    local penance, pom = find(essential, 47540), find(essential, 33076)
    assert(penance.class == "PRIEST" and penance.spec == 1 and pom.class == "PRIEST" and pom.spec == 2,
        "default entries carry their class and tree")
    assert(find(presetGroup("utility"), 6346).spec == 0, "common entries are for every tree")
    setTree(2)
    assert(not CDM.EntryActive(penance) and CDM.EntryActive(pom), "holy shows holy entries")
    CDM.Evaluate(essential, penance, r, now)
    assert(not r.show, "entries of another tree are hidden")
    setTree(1)
    assert(select(2, CDM.CurrentSpec()) == 1 and CDM.EntryActive(penance) and not CDM.EntryActive(pom),
        "a talent change switches the set")
    CDM.Evaluate(essential, penance, r, now)
    assert(r.show, "penance shows for discipline")
    setTree(0)
    assert(CDM.EntryActive(penance) and CDM.EntryActive(pom), "without talents every tree is allowed")
    setTree(2)
    assert(not CDM.EntryActive({ kind = "cooldown", spell = 12294, class = "WARRIOR", spec = 0 }), "other classes are hidden")
    essential.load.class = "WARRIOR"
    assert(not CDM.LoadAllowed(essential), "group class condition")
    essential.load.class = "PRIEST"
    assert(CDM.LoadAllowed(essential))
    essential.load.class = ""

    -- every class: three tree names, five groups worth of entries, no entry twice for one tree
    local classes = 0
    for class, preset in pairs(CDM.presets) do
        classes = classes + 1
        assert(#preset.trees == 3, class)
        local total = 0
        for _, def in ipairs(CDM.presetGroups) do
            local common, seen = {}, {}
            local list = CDM.PresetItems(def.key, class)
            for _, e in ipairs(list) do if e.spec == 0 then common[CDM.EntryKey(e)] = true end end
            for _, e in ipairs(list) do
                local key = CDM.EntryKey(e) .. "#" .. e.spec
                assert(not seen[key], class .. " " .. def.key .. " repeats " .. key)
                assert(e.spec == 0 or not common[CDM.EntryKey(e)], class .. " " .. def.key .. " common and tree " .. key)
                seen[key] = true
                assert(type(e.spell) == "number" or e.kind == "missing" or e.kind == "totem", class .. " spell id")
            end
            total = total + #list
        end
        for tree = 1, 3 do
            local essentialCount = 0
            for _, e in ipairs(CDM.PresetItems("essential", class)) do
                if e.spec == tree then essentialCount = essentialCount + 1 end
            end
            assert(essentialCount >= 2, class .. " tree " .. tree .. " has its own cooldowns")
        end
        local procCount = 0
        for _, e in ipairs(CDM.PresetItems("essential", class)) do
            if e.condAura and e.condAura ~= "" then procCount = procCount + 1 end
        end
        assert(procCount >= 1, class .. " has proc glow on skill icons")
        for _, e in ipairs(CDM.PresetItems("bars", class)) do
            if e.kind == "debuff" then
                assert(e.unit == "target" and e.showMissing == true, class .. " bars debuff defaults to target + showMissing")
            end
        end
        assert(total > 20, class)
    end
    assert(classes == 10, "all ten classes")

    -- Self-debuff proc condition (e.g. Arcane Blast stacks on player -> Arcane Barrage stacks + glow at 4)
    do
        local abEntry = { kind = "cooldown", spell = 17, condAura = "36032", condUnit = "player",
            condStacks = 4, condShowStacks = true, glowWhen = "aura" }
        auras.player.HARMFUL[1] = { name = "Arcane Blast", icon = "ab", count = 3, duration = 6, expiration = now + 6, caster = "player", id = 36032 }
        fire("UNIT_AURA", "player")
        local rr = {}
        CDM.Evaluate(presetGroup("essential"), abEntry, rr, now)
        assert(rr.show and rr.count == 3 and not rr.glow, "self-debuff stacks shown on skill icon before threshold")
        auras.player.HARMFUL[1].count = 4
        fire("UNIT_AURA", "player")
        CDM.Evaluate(presetGroup("essential"), abEntry, rr, now)
        assert(rr.show and rr.count == 4 and rr.glow, "self-debuff triggers glow at stack threshold")
        auras.player.HARMFUL[1] = nil
        fire("UNIT_AURA", "player")
    end

    -- restore deleted groups and entries; the user's own stay
    local count = #CDM.Groups()
    local utilityId, utilityPos = presetGroup("utility").id, nil
    for i, g in ipairs(CDM.Groups()) do if g.id == utilityId then utilityPos = i end end
    local utilityCount = #presetGroup("utility").items
    CDM.DeleteGroup(utilityId)
    local _, pomIndex = find(essential, 33076)
    CDM.RemoveItem(essential.id, pomIndex)
    CDM.AddItem(essential.id, "cooldown", 139)
    local addedGroups, addedItems = CDM.RestoreDefaults("missing")
    assert(addedGroups == 1 and addedItems == 1 + utilityCount, "restore counts")
    assert(#CDM.Groups() == count and CDM.Groups()[utilityPos].preset == "utility", "the group returns to its place")
    local back, backIndex = find(essential, 33076)
    assert(back and back.spec == 2 and backIndex == pomIndex, "the entry returns to its place")
    assert(find(essential, 139), "own entries stay")
    addedGroups, addedItems = CDM.RestoreDefaults("missing")
    assert(addedGroups == 0 and addedItems == 0, "nothing is added twice")
    -- a renamed starting group is still recognised
    essential.name = "Main"
    assert(CDM.RestoreDefaults("missing") == 0)

    -- profiles from before the split: the starting groups are found by name, default entries get tags
    Suite.DB().profiles.Legacy = { cdm = { groups = { [1] = { name = "Essential Cooldowns", kind = "icons",
        items = { { kind = "cooldown", spell = 47540 }, { kind = "cooldown", spell = 139 } } } }, order = { 1 }, nextId = 2 } }
    assert(Suite.SetProfile("Legacy"))
    local legacy = CDM.Groups()[1]
    assert(legacy.preset == "essential" and legacy.items[1].class == "PRIEST" and legacy.items[1].spec == 1,
        "old default entries get their tree")
    assert(legacy.items[2].class == "" and legacy.items[2].spec == 0, "own entries stay for every tree")
    addedGroups = CDM.RestoreDefaults("missing")
    assert(addedGroups == 4 and #CDM.Groups() == 5 and #legacy.items > 10, "restore completes an old profile")
    Suite.SetProfile(Suite.DEFAULT_PROFILE)
    Suite.DeleteProfile("Legacy")

    -- reset: only the starting set
    CDM.RestoreDefaults("all")
    assert(#CDM.Groups() == 5 and not find(presetGroup("essential"), 139) and presetGroup("essential").name == "Essential Cooldowns",
        "reset to defaults")
    GetTalentTabInfo = function(i) return ({ "Discipline", "Holy", "Shadow" })[i], "", i == 2 and 51 or 10 end
    ui.Fire("SuiteTalentsChanged")
end

---------------------------------------------------------------------------------------------------
-- Cooldown Manager: role, categories, display modes, active effect, test mode, per-spec entries
---------------------------------------------------------------------------------------------------
do
    local function presetGroup(key)
        for _, g in ipairs(CDM.Groups()) do if g.preset == key then return g end end
    end
    local r = {}
    assert(CDM.SpecKey() == "PRIEST-2" and CDM.Role() == "HEALER", "holy priest is a healer")
    Suite.Part("cdm").role = "TANK"
    CDM.SettingsChanged()
    assert(CDM.Role() == "TANK", "the chosen role wins")
    Suite.Part("cdm").role = "auto"
    CDM.SettingsChanged()
    assert(CDM.CategoryOf({ spell = 33206 }) == "raid" and CDM.CategoryOf({ spell = 47540 }) == nil
        and CDM.CategoryOf({ spell = 47540, category = "offensive" }) == "offensive", "categories")
    for id in pairs(CDM.categoryById) do assert(type(id) == "number") end
    assert(presetGroup("essential").sort == "role" and presetGroup("buffs").sort == "manual", "cooldown groups sort by role")

    -- what you add belongs to the current spec
    local id = CDM.CreateGroup("Mine", "icons")
    local group = CDM.Group(id)
    local index = CDM.AddItem(id, "cooldown", 47540)
    local penance = group.items[index]
    assert(penance.class == "PRIEST" and penance.spec == 2, "own entries are tagged with the spec")
    CDM.AddItem(id, "cooldown", 17)
    group.items[2].category = "raid"

    -- modes: group visibility and hidden categories
    assert(CDM.ActiveMode() == "full" and CDM.LoadAllowed(presetGroup("utility")))
    assert(CDM.SetMode("minimal") and not CDM.LoadAllowed(presetGroup("utility")) and CDM.LoadAllowed(presetGroup("essential"))
        and not CDM.LoadAllowed(group), "minimal shows the main cooldowns only")
    group.modes = { minimal = true }
    assert(CDM.LoadAllowed(group), "a group may override its mode visibility")
    CDM.Evaluate(group, penance, r, now)
    assert(r.show, "entries without a hidden category stay")
    CDM.Evaluate(group, group.items[2], r, now)
    assert(not r.show, "minimal hides raid cooldowns")
    CDM.SetMode("combat")
    assert(not CDM.LoadAllowed(presetGroup("essential")), "combat mode hides everything out of combat")
    assert(not CDM.SetMode("nonsense"))
    CDM.SetMode("auto")
    local stock = IsInInstance
    IsInInstance = function() return true, "raid" end
    fire("ZONE_CHANGED_NEW_AREA")
    assert(CDM.ActiveMode() == "raid", "auto mode follows the zone")
    IsInInstance = stock
    fire("ZONE_CHANGED_NEW_AREA")
    assert(CDM.ActiveMode() == "full")
    assert(_G.ForeverStockUICDMMode and _G.ForeverStockUICDMMode.shown, "mode button")
    _G.ForeverStockUICDMMode:Click("LeftButton")
    assert(Suite.Part("cdm").mode == "full", "the button steps to the next mode")
    _G.ForeverStockUICDMMode:Click("RightButton")
    assert(Suite.Part("cdm").mode == "auto")

    -- active effect: the spell's own buff takes the icon over
    cooldowns.Penance = { now - 2, 10, 1 }
    auras.player.HELPFUL[3] = { name = "Penance", icon = "p", duration = 6, expiration = now + 4, caster = "player", id = 47540 }
    fire("UNIT_AURA", "player")
    CDM.Evaluate(group, penance, r, now)
    assert(r.active and not r.desaturate and r.expiration == now + 4 and r.duration == 6, "active effect")
    group.showActive = false
    CDM.Evaluate(group, penance, r, now)
    assert(not r.active and r.desaturate and r.duration == 10, "cooldown without the active state")
    group.showActive = true
    auras.player.HELPFUL[3] = nil
    fire("UNIT_AURA", "player")
    cooldowns.Penance = nil

    -- layout: centred rows and the flat border
    group.grow, group.borderStyle, group.perRow = "CENTER", "pixel", 8
    CDM.Rebuild()
    local container = _G["ForeverStockUICDM" .. id]
    assert(container.shown and container.elements[1].pixelBorder and container.elements[1].shown, "pixel border")
    -- a group placed in Edit Mode keeps the box it had there; hidden entries do not shift the visible ones
    CDM.AddItem(id, "cooldown", 60065)        -- not learned: hidden
    CDM.Rebuild()
    assert(container:GetWidth() == 76, "an unplaced group is as wide as its visible icons")
    container.editEntry = { config = { position = { -300, -200 } } }
    CDM.Rebuild()
    tick(0.25)
    assert(container:GetWidth() == 116, "a placed group keeps the Edit Mode box")
    assert(select(4, container.elements[1]:GetPoint(1)) == 20, "visible icons are centred in the box")
    group.grow = "RIGHT"
    CDM.Rebuild()
    tick(0.25)
    assert(select(4, container.elements[1]:GetPoint(1)) == 0, "growth to the right starts at the left edge")
    group.grow = "CENTER"
    container.editEntry = nil

    -- test mode: everything of the spec runs a fake loop, combat ends it
    CDM.SetTest(true)
    tick(0.2)
    assert(CDM.IsTesting() and container.unlocked and container.shown, "test mode unlocks the groups")
    local sawTimer = false
    for _ = 1, 40 do
        tick(0.5)
        if container.elements[1].expiration then sawTimer = true end
    end
    assert(sawTimer, "fake timers run")
    fire("PLAYER_REGEN_DISABLED")
    assert(not CDM.IsTesting(), "combat ends the test")
    fire("PLAYER_REGEN_ENABLED")
    tick(0.2)
    assert(not container.unlocked)

    -- auto-adaptation off: every tree of the class shows
    local discipline = { kind = "cooldown", spell = 47540, class = "PRIEST", spec = 1 }
    assert(not CDM.EntryActive(discipline))
    -- Edit Mode: off-spec icons (e.g. spec 1 while in spec 3) must NOT appear in Edit Mode or inflate its box
    local editId = CDM.CreateGroup("EditSpecFilter", "icons")
    local editGroup = CDM.Group(editId)
    CDM.AddItem(editId, "cooldown", 8092)   -- Shadow (current tree 3)
    local i2 = CDM.AddItem(editId, "cooldown", 47540) -- Discipline (off-spec)
    local i3 = CDM.AddItem(editId, "cooldown", 34861) -- Holy (off-spec)
    editGroup.items[i2].spec = 1
    editGroup.items[i3].spec = 3
    CDM.SetEdit(true)
    tick(0.25)
    local editCont = _G["ForeverStockUICDM" .. editId]
    assert(editCont.shown and editCont.elements[1]:IsShown(), "current spec icon shown in Edit Mode")
    assert(not editCont.elements[2]:IsShown() and not editCont.elements[3]:IsShown(),
        "off-spec icons are hidden in Edit Mode")
    assert(editCont:GetWidth() == 36, "Edit Mode box fits only active spec icons")
    CDM.SetEdit(false)
    CDM.DeleteGroup(editId)

    Suite.Part("cdm").autoAdapt = false
    CDM.SettingsChanged()
    assert(CDM.EntryActive(discipline), "without auto-adaptation trees are not filtered")
    Suite.Part("cdm").autoAdapt = true
    CDM.SettingsChanged()

    -- factory layout of the current spec
    local essential = presetGroup("essential")
    local before = #essential.items
    CDM.AddItem(essential.id, "cooldown", 139)
    assert(#essential.items == before + 1)
    CDM.ResetSpec()
    assert(#essential.items == before and #group.items == 0, "the spec returns to its defaults")
    CDM.DeleteGroup(id)
end

---------------------------------------------------------------------------------------------------
-- Option pages on the real modules
---------------------------------------------------------------------------------------------------
for _, module in ipairs({ "cooldowns", "raidframes", "clickcast", "profiles" }) do
    ui.OpenOptions(module)
    assert(ForeverUIOptions:IsShown(), module)
end
-- The Cooldown Manager page is a list of parts like the raid page; every group item edits the shared chosen group.
ui.OpenOptions("cooldowns")
do
    local cdmPage
    local function findPage(frame)
        for _, child in ipairs(frame.children or {}) do
            if child.spec and child.spec.id == "cooldowns" and child.listItems then return child end
            local found = findPage(child)
            if found then return found end
        end
    end
    cdmPage = findPage(ForeverUIOptions)
    assert(cdmPage and not cdmPage.sectionTabs, "the cooldown manager page lists its parts instead of tabs")
    local cdmIds = {}
    for i, item in ipairs(cdmPage.listItems) do cdmIds[item.section.id] = i end
    assert(#cdmPage.listItems == 5, "simplified cooldown manager has 5 items")
    for _, id in ipairs({ "overview", "look", "combat", "groups", "spells" }) do
        assert(cdmIds[id], "cooldown manager item " .. id)
    end
    assert(cdmPage.listItems[1].section.overview and cdmPage.activeItem == 1, "the overview opens first")
    cdmPage:SelectItem(cdmIds.combat)
    assert(cdmPage.activeItem == cdmIds.combat and cdmPage.listItems[cdmIds.combat].container.shown
        and not cdmPage.listItems[1].container.shown, "a list click opens its item")
    -- Module settings are schema options on the profile part and can be changed and reset.
    ui.SetOption("cooldowns", "modeButton", false)
    assert(CDM.Data().modeButton == false, "the mode button switch writes into the profile")
    ui.ResetOption("cooldowns", "modeButton")
    assert(CDM.Data().modeButton == true and ui.IsDefault("cooldowns", "mode"))
    -- Every block follows the chosen group.
    local second = CDM.Groups()[2]
    CDM.OpenGroup(second.id)
    assert(CDM.selectedGroup == second.id)
    local picker
    local function findPicker(frame)
        for _, child in ipairs(frame.children or {}) do
            if child.opt and child.opt.label == "Группа" and child.access then picker = picker or child end
            findPicker(child)
        end
    end
    findPicker(cdmPage.listItems[cdmIds.look].container)
    assert(picker and picker.access.get() == second.id, "the look item edits the group opened from Edit Mode")
    local sizeRow
    local function findSize(frame)
        for _, child in ipairs(frame.children or {}) do
            if child.opt and child.opt.label == "Размер иконки" and child.access then sizeRow = sizeRow or child end
            findSize(child)
        end
    end
    findSize(cdmPage.listItems[cdmIds.look].container)
    local before = second.size
    sizeRow.access.set(41)
    assert(second.size == 41, "a group row writes into the chosen group")
    second.size = before
    local groupToggle
    local function findToggle(frame)
        for _, child in ipairs(frame.children or {}) do
            if child.toggle and child.toggle.group == second then groupToggle = groupToggle or child.toggle end
            findToggle(child)
        end
    end
    cdmPage:SelectItem(cdmIds.groups)
    findToggle(cdmPage.listItems[cdmIds.groups].container)
    assert(groupToggle and second.enabled == true, "group list row has enable checkbox")
    groupToggle:Click()
    assert(second.enabled == false, "clicking group row checkbox disables the group")
    groupToggle:Click()
    assert(second.enabled == true, "clicking group row checkbox re-enables the group")
    for i = 1, #cdmPage.listItems do cdmPage:SelectItem(i) end
    cdmPage:SelectItem(cdmIds.overview)
end
-- Leader and ready check badges (2026-12-02): ranks from the roster pass, the ready check by events, the
-- client's own icon placed and faded instead of a second one, settings live.
do
    local realRaid, realInfo, realStatus = GetNumRaidMembers, GetRaidRosterInfo, GetReadyCheckStatus
    local rank, answer = { 2, 0, 1 }, {}
    GetNumRaidMembers = function() return 3 end
    GetRaidRosterInfo = function(i) return "Member" .. i, rank[i] end
    GetReadyCheckStatus = function(unit) return answer[unit] end
    button.attributes.unit, others[2].attributes.unit, others[3].attributes.unit = "raid1", "raid2", "raid3"
    for _, frame in ipairs({ button, others[2], others[3] }) do frame.unit, frame.displayedUnit = nil, nil end
    local cfgB = RF.Settings()
    fire("RAID_ROSTER_UPDATE")
    tick(0.05)
    local d1, d2, d3 = decoOf(button), decoOf(others[2]), decoOf(others[3])
    assert(d1.unit == "raid1" and d2.unit == "raid2" and d3.unit == "raid3", "three members on three buttons")
    assert(cfgB.rfLeader == true and cfgB.rfReady == true and cfgB.rfLeaderSize == 12, "badge defaults")
    assert(d1.leader.shown and d1.leader.texture == RF.leaderTextures[2], "the leader has the crown")
    assert(d3.leader.shown and d3.leader.texture == RF.leaderTextures[1], "a raid assistant has the flag")
    assert(not d2.leader.shown, "a plain member has no badge")
    assert(d1.leader.points[1][1] == "TOPLEFT" and d1.leader.width == 12, "the leader badge at the top left")
    assert(d1.badges.level > d1.layer.level + 49, "badges above every indicator")
    -- the leader changes by the event of the client (one roster pass)
    rank = { 0, 2, 1 }
    fire("PARTY_LEADER_CHANGED")
    tick(0.05)
    assert(not d1.leader.shown and d2.leader.shown and d2.leader.texture == RF.leaderTextures[2], "the crown moves")
    -- settings live: no assistants, size and place, off
    cfgB.rfLeaderAssist = false
    RF.Apply()
    tick(0.05)
    assert(not d3.leader.shown and d2.leader.shown, "assistants hidden, the leader stays")
    cfgB.rfLeaderSize, cfgB.rfLeaderAnchor, cfgB.rfLeaderX = 20, "TOPRIGHT", 3
    RF.Apply()
    tick(0.05)
    assert(d2.leader.width == 20 and d2.leader.points[1][1] == "TOPRIGHT" and d2.leader.points[1][4] == 3,
        "size and place follow the settings at once")
    cfgB.rfLeader = false
    RF.Apply()
    tick(0.05)
    assert(not d2.leader.shown, "turned off: no leader badge")
    cfgB.rfLeader, cfgB.rfLeaderAssist, cfgB.rfLeaderSize, cfgB.rfLeaderAnchor, cfgB.rfLeaderX = true, true, 12, "TOPLEFT", -2
    RF.Apply()
    tick(0.05)
    assert(d2.leader.shown and d3.leader.shown, "back on")

    -- ready check: waiting -> ready / not ready -> held after the end -> faded and gone
    answer = { raid1 = "ready", raid2 = "waiting", raid3 = "waiting" }
    fire("READY_CHECK", "Member1", 30)
    tick(0.05)
    assert(d1.ready.shown and d1.ready.texture == RF.ReadyTexture("ready"), "the initiator is ready")
    assert(d2.ready.shown and d2.ready.texture == RF.ReadyTexture("waiting"), "the others are waited for")
    assert(RF.ReadyTexture("waiting"):find("ReadyCheck%-Waiting"), "the client's ready check files")
    assert(d1.ready.points[1][1] == "CENTER" and d1.ready.width == 16, "the ready badge in the middle")
    answer.raid2 = "notready"
    fire("READY_CHECK_CONFIRM", "raid2")
    tick(0.05)
    assert(d2.ready.texture == RF.ReadyTexture("notready") and d3.ready.texture == RF.ReadyTexture("waiting"),
        "an answer comes in by READY_CHECK_CONFIRM")
    answer = {}   -- the client forgets the check after it ends; raid3 never answered
    fire("READY_CHECK_FINISHED")
    tick(0.05)
    assert(d3.ready.shown and d3.ready.texture == RF.ReadyTexture("notready"), "no answer is not ready")
    assert(d1.ready.shown and d1.ready.texture == RF.ReadyTexture("ready") and d1.ready.alpha == 1,
        "the result stays after the end")
    tick(RF.ReadyStay() - 1)
    assert(d1.ready.shown and d1.ready.alpha < 1 and d1.ready.alpha > 0, "it fades out at the end of the hold")
    tick(1.1)
    assert(not d1.ready.shown and not d2.ready.shown and not d3.ready.shown and d1.ready.alpha == 1,
        "gone after the hold")
    assert(not RF.readyCheck.shown and next(RF.readyCheck.status) == nil, "the check is forgotten")
    -- turning the setting off hides it during a check, on again shows it
    answer = { raid1 = "ready", raid2 = "waiting", raid3 = "waiting" }
    fire("READY_CHECK", "Member1", 30)
    tick(0.05)
    cfgB.rfReady = false
    RF.Apply()
    tick(0.05)
    assert(not d1.ready.shown and not d2.ready.shown, "turned off: no ready badges")
    cfgB.rfReady = true
    RF.Apply()
    tick(0.05)
    assert(d2.ready.shown and d2.ready.texture == RF.ReadyTexture("waiting"), "on again during the check")
    cfgB.rfEnabled = false
    RF.Apply()
    tick(0.05)
    assert(not d1.ready.shown and not d1.leader.shown, "the extension off hides both")
    cfgB.rfEnabled = true
    RF.Apply()
    answer = {}
    fire("READY_CHECK_FINISHED")
    tick(RF.ReadyStay() + 0.5)
    tick(0.05)
    assert(not d2.ready.shown, "the second check is over too")

    -- the client's own icon: suppressed to alpha 0 while rfEnabled, ForeverUI draws its own accurate status
    local clientIcon = button:CreateTexture()
    clientIcon:Hide()
    button.readyCheckIcon = clientIcon
    RF.Restyle(d1)
    tick(0.05)
    assert(RF.ClientBadge(button, "ready") == clientIcon, "the client's ready icon is found")
    answer = { raid1 = "ready", raid2 = "waiting", raid3 = "waiting" }
    fire("READY_CHECK", "Member1", 30)
    clientIcon:Show()   -- the client tries to draw its own icon
    tick(0.05)
    assert(d1.ready.shown and d2.ready.shown and not RF.readyCheck.client,
        "ForeverUI draws its own ready icons even when the client icon is shown")
    assert(clientIcon.alpha == 0, "the client's ready icon is suppressed to alpha 0")
    cfgB.rfReady = false
    RF.Apply()
    tick(0.05)
    assert(not d1.ready.shown and clientIcon.alpha == 0, "rfReady=false hides own icon and keeps client icon hidden")
    cfgB.rfEnabled = false
    RF.Apply()
    tick(0.05)
    assert(not d1.ready.shown and clientIcon.alpha == 1, "rfEnabled=false restores client ready icon alpha")
    cfgB.rfEnabled = true
    cfgB.rfReady = true
    RF.Apply()
    tick(0.05)
    assert(d1.ready.shown and clientIcon.alpha == 0, "rfEnabled=true suppresses client ready icon again")
    answer = {}
    fire("READY_CHECK_FINISHED")
    tick(RF.ReadyStay() + 0.5)
    button.readyCheckIcon = nil
    -- /fuiraid tells whether the client has its own icons (ASCII)
    local line = RF.DescribeBadges()
    assert(line:find("client leader=%-") and not line:find("[\128-\255]"), "badge diagnostics line")
    -- the preview draws the badges of its sample
    local sampleB = RF.BuildPreview(UIParent, 120, 48, "tank")
    assert(sampleB.deco.leader.shown and sampleB.deco.leader.texture == RF.leaderTextures[2]
        and sampleB.deco.ready.shown and sampleB.deco.ready.texture == RF.ReadyTexture("ready"),
        "the tank sample leads and is ready")
    sampleB:SetMask({ drink = true })
    sampleB:Refresh()
    assert(not sampleB.deco.leader.shown and not sampleB.deco.ready.shown, "other items do not show the badges")
    sampleB:SetMask({ ready = true })
    sampleB:SetData("dps")
    sampleB:Refresh()
    assert(sampleB.deco.ready.texture == RF.ReadyTexture("notready") and not sampleB.deco.leader.shown,
        "the ready item shows the answer only")
    if RF.previews[#RF.previews] == sampleB then table.remove(RF.previews) end
    -- A party has one crown even if UnitIsPartyLeader says yes for everyone (two crowns seen in game).
    do
        local raidCount, partyCount, exists = GetNumRaidMembers, GetNumPartyMembers, UnitExists
        GetNumRaidMembers = function() return 0 end
        GetNumPartyMembers = function() return 2 end
        UnitExists = function(u) return u == "party1" or u == "party2" or exists(u) end
        UnitIsPartyLeader = function() return 1 end
        GetPartyLeaderIndex = function() return 1 end
        IsPartyLeader = function() return nil end
        local function leaders()
            RF.ReadRanks()
            local list = {}
            for guid, value in pairs(RF.ranks) do list[#list + 1] = guid .. "=" .. value end
            return table.concat(list, " ")
        end
        assert(leaders() == "GUID-party1=2", "the party leader by GetPartyLeaderIndex, one crown")
        GetPartyLeaderIndex = function() return 0 end
        IsPartyLeader = function() return 1 end
        assert(leaders() == "GUID-player=2", "index 0: the player leads")
        GetPartyLeaderIndex, IsPartyLeader = nil, nil
        UnitIsPartyLeader = function(u) return u == "party2" end
        assert(leaders() == "GUID-party2=2", "without the index: the first UnitIsPartyLeader")
        UnitIsPartyLeader = nil
        GetNumRaidMembers, GetNumPartyMembers, UnitExists = raidCount, partyCount, exists
        RF.ReadRanks()
    end
    -- The client's crown under another name, found by its picture: no own crown on any button.
    assert(d2.leader.shown and d3.leader.shown and not RF.clientLeaderSeen, "own crown and flag before")
    local clientCrown = others[3]:CreateTexture()
    clientCrown:SetTexture("Interface\\GroupFrame\\UI-Group-LeaderIcon")
    others[3].GetRegions = function() return clientCrown end
    fire("RAID_ROSTER_UPDATE")
    tick(0.05)
    tick(0.05)   -- the buttons drawn before the client's crown was found step back on the next frame
    assert(RF.clientLeaderSeen and not d2.leader.shown and not d3.leader.shown,
        "the client draws crowns: none of ours, even where the two disagree")
    assert(clientCrown.points[1] and clientCrown.points[1][1] == "TOPLEFT" and clientCrown.width == 12,
        "the client's crown takes the place from the settings")
    assert(RF.DescribeLeaders():find("client crowns: [^;]*%(raid3%)")
        and RF.DescribeBadges():find("client leader=picture", 1, true), "/fuiraid names the client's crown")
    cfgB.rfLeader = false
    RF.Apply()
    tick(0.05)
    assert(clientCrown.alpha == 0, "turned off: the client's crown is faded")
    cfgB.rfLeader = true
    RF.Apply()
    others[3].GetRegions, others[3].foreverClientLeader, RF.clientLeaderSeen = nil, nil, nil
    -- An even number of frames: the scroll redraw test further down only passes on one parity of frames.
    tick(0.05)
    -- out of the raid: no badges left
    GetNumRaidMembers, GetRaidRosterInfo, GetReadyCheckStatus = realRaid, realInfo, realStatus
    fire("RAID_ROSTER_UPDATE")
    tick(0.05)
    assert(not d2.leader.shown and not d3.leader.shown, "no ranks out of a raid")
end

-- The raid page is a list of parts (Cell style); the preview panel beside the window shows the chosen part.
local raidPage
ui.OpenOptions("raidframes")
do
    local function findPage(frame)
        for _, child in ipairs(frame.children or {}) do
            if child.spec and child.spec.id == "raidframes" and child.listItems then return child end
            local found = findPage(child)
            if found then return found end
        end
    end
    raidPage = findPage(ForeverUIOptions)
end
assert(raidPage and #raidPage.listItems == 15 and not raidPage.sectionTabs, "the raid page lists its parts instead of tabs")
local ids = {}
for i, item in ipairs(raidPage.listItems) do ids[item.section.id] = i end
for _, id in ipairs({ "overview", "visibility", "position", "roleicon", "bars", "power", "hover", "drink", "afk", "leader",
    "ready", "buffs", "tracked", "debuffs", "indicators" }) do
    assert(ids[id], "list item " .. id)
end
for _, id in ipairs({ "roles", "threat", "range", "dispel", "exclusions", "heal", "shield", "name" }) do
    assert(not ids[id], "removed item " .. id)
end
assert(ids.overview == 1 and raidPage.activeItem == 1, "the page opens on the overview")
local preview = raidPage.previewObj
local side = preview.side
assert(side:GetParent() == ForeverUIOptions and RF.previews[#RF.previews]:GetParent() == side,
    "the preview panel stands beside the options window")
local function shownFrames()
    local list = {}
    for _, frame in ipairs(preview.frames) do if frame.shown then list[#list + 1] = frame end end
    return list
end
assert(#shownFrames() == 3 and preview.frames[1].mask == nil, "the overview shows three full frames")
-- only one item's settings are on screen at a time
for i, item in ipairs(raidPage.listItems) do assert(item.container.shown == (i == 1), "one container per item") end
raidPage.listItems[ids.drink].button.scripts.OnClick(raidPage.listItems[ids.drink].button)
assert(raidPage.activeItem == ids.drink and raidPage.listItems[ids.drink].container.shown
    and not raidPage.listItems[1].container.shown, "a list click opens its item")
-- leaving the page hides the preview; one set of settings for every group type (no frame profile picker)
raidPage.scripts.OnHide(raidPage)
assert(not side:IsShown(), "leaving the page hides the preview")
raidPage.scripts.OnShow(raidPage)
assert(side:IsShown(), "and the preview comes back with the page")
assert(RF.SetEditKind == nil and RF.KindSettings == nil and RF.Settings() == Suite.Part("raid"),
    "one settings table for party and raids")
-- the focused preview draws only what the item changes
local function signature(frame)
    frame:Refresh()
    local d, parts = frame.deco, {}
    for i, widget in pairs(d.indicators) do
        if widget.shown then parts[#parts + 1] = "i" .. i .. "=" .. tostring(widget.square.texture) end
    end
    table.sort(parts)
    for _, kind in ipairs({ "buffs", "debuffs" }) do
        for i, icon in ipairs(d[kind]) do
            if icon.shown then parts[#parts + 1] = kind .. i .. "=" .. tostring(icon.texture.texture) end
        end
    end
    return table.concat(parts, " ")
end
raidPage:SelectItem(ids.overview)
do
    local frames = shownFrames()
    local first = signature(frames[1])
    assert(first:find("i1=") and first:find("debuffs1="), "the overview shows indicators and debuffs")
    assert(signature(frames[2]) == first and signature(frames[3]) == first, "all three overview frames show the same auras")
end
raidPage:SelectItem(ids.drink)
do
    local frames = shownFrames()
    assert(#frames == 1 and frames[1].mask.drink, "the drinking item has its own sample")
    assert(signature(frames[1]) == "" and frames[1].deco.drink.shown, "only the drinking label is drawn")
    assert(frames[1].name.text == ui.L("Лекарь", "Healer") and frames[1].healthBar.barColor,
        "the sample stands for the client's frame: its name and class-coloured health")
end
raidPage:SelectItem(ids.leader)
do
    local frames = shownFrames()
    assert(#frames == 2 and frames[1].deco.leader.shown and frames[2].deco.leader.shown
        and frames[2].deco.leader.texture == RF.leaderTextures[1] and not frames[1].deco.ready.shown,
        "the leader item shows the leader and an assistant only")
end
raidPage:SelectItem(ids.ready)
do
    local frames = shownFrames()
    assert(#frames == 3 and frames[1].deco.ready.texture == RF.ReadyTexture("waiting")
        and frames[2].deco.ready.texture == RF.ReadyTexture("ready")
        and frames[3].deco.ready.texture == RF.ReadyTexture("notready") and not frames[1].deco.leader.shown,
        "the ready check item shows the three answers")
end
-- unit states: dead hides the bars' extras, combat stops drinking
raidPage:SelectItem(ids.drink)
assert(preview.frames[1].deco.drink.shown, "the drinking sample drinks")
preview.stateRow.access = preview.stateRow.access
preview.state = "combat"
preview.Refresh()
assert(not preview.frames[1].deco.drink.shown, "nobody drinks in combat")
preview.state = "dead"
preview.Refresh()
assert(preview.frames[1].statusText.shown and preview.frames[1].healthBar.value == 0, "a dead sample has no health")
preview.state = "normal"
preview.Refresh()
assert(preview.frames[1].alpha == 1, "back to normal")
-- before / after: the defaults are drawn and the setting is put back at once
raidPage:SelectItem(ids.drink)
ui.SetOption("raidframes", "rfDrinkScale", 2)
preview.ShowDefaults(true)
assert(RF.Settings().rfDrinkScale == 2 and preview.defaults, "the defaults are only drawn, not saved")
assert(preview.shownText.text:find(ui.L("По умолчанию", "Defaults")), "the panel says it shows the defaults")
preview.ShowDefaults(false)
assert(not preview.defaults, "released")
-- a dot marks the items with changed settings; "Reset item" resets only that item
local drinkItem = raidPage.listItems[ids.drink]
raidPage:Refresh()
assert(drinkItem.button.dot.shown and not raidPage.listItems[ids.buffs].button.dot.shown, "a dot on the changed item")
ui.SetOption("raidframes", "rfBuffSize", 19)
raidPage.resetButton.scripts.OnClick(raidPage.resetButton)
StaticPopupDialogs.FOREVERUI_RESET_SECTION.OnAccept({ data = { raidPage.spec, drinkItem.section } })
assert(RF.Settings().rfDrinkScale == ui.GetDefault("raidframes", "rfDrinkScale") and RF.Settings().rfBuffSize == 19,
    "resetting the drinking item leaves the buff settings")
ui.ResetOption("raidframes", "rfBuffSize")
raidPage:Refresh()
assert(not drinkItem.button.dot.shown, "the dot goes with the reset")
-- hovering a setting flashes its part of the preview
local hoverRow = { opt = ui.GetModule("raidframes").byKey.rfDrinkScale }
ui.Widgets.onRowHover(hoverRow, true)
assert(preview.frames[1].flash and preview.frames[1].flash.shown, "the label flashes while its setting is hovered")
ui.Widgets.onRowHover(hoverRow, false)
assert(not preview.frames[1].flash.shown, "and stops")
-- the search jumps to the first item with a match
ForeverUIOptions.search:SetText(ui.L("Вид подсветки", "Highlight style"))
ForeverUIOptions.search.scripts.OnTextChanged(ForeverUIOptions.search)
assert(raidPage.activeItem == ids.hover, "the search opens the hover item")
ForeverUIOptions.search:SetText("")
ForeverUIOptions.search.scripts.OnTextChanged(ForeverUIOptions.search)
-- opening the page at an item (right click on the raid anchor in Edit Mode)
ui.OpenOptions("raidframes", "position")
assert(raidPage.activeItem == ids.position, "the anchor opens Position")
-- the tracked buffs editor: add by id or name, no duplicates, recommended merge
do
    local function findEditor(frame, key)
        for _, child in ipairs(frame.children or {}) do
            if child["input" .. key] then return child end
            local found = findEditor(child, key)
            if found then return found end
        end
    end
    assert(not findEditor(ForeverUIOptions, "rfDebuffHide"), "no hidden debuff editor any more")
    local editor = findEditor(ForeverUIOptions, "rfBuffTrack")
    assert(editor, "the tracked buffs editor is built")
    local input = editor.inputrfBuffTrack
    Suite.Part("raid").rfBuffTrack = ""
    input:SetText("139, Renew, Power Infusion")
    input.scripts.OnEnterPressed(input)
    assert(Suite.Part("raid").rfBuffTrack == "139, Power Infusion", "added by id or name without duplicates")
    local _, count = RF.defaultExclusionText.rfBuffTrack:gsub(",", ",")
    for _, child in ipairs(editor.children or {}) do
        if child.text and child.text.text == ui.L("Добавить рекомендуемые", "Add recommended") then child.scripts.OnClick(child) end
    end
    local _, after = Suite.Part("raid").rfBuffTrack:gsub(",", ",")
    assert(after >= count + 1, "recommended entries are merged once")
    Suite.Part("raid").rfBuffTrack = RF.defaultExclusionText.rfBuffTrack
    editor.refreshrfBuffTrack()
end
-- Indicators: your own copy wins, the others' are faded or hidden; the chosen one can be dragged.
raidPage:SelectItem(ids.indicators)
local renewEntry = Suite.Part("raid").indicators[1]
do
    local mine, others = preview.frames[1], preview.frames[2]
    assert(others.data.others and not mine.data.others, "a sample with my auras and one with the others'")
    renewEntry.mine, renewEntry.dimOthers = true, nil
    RF.Apply()
    assert(mine.deco.indicators[1].shown and not (others.deco.indicators[1] and others.deco.indicators[1].shown),
        "mine only: the others' Renew is not shown")
    renewEntry.mine, renewEntry.dimOthers = false, true
    RF.Apply()
    assert(mine.deco.indicators[1].alpha == 1 and others.deco.indicators[1].shown
        and others.deco.indicators[1].alpha == RF.OTHERS_ALPHA, "everyone's, the others' faded")
    renewEntry.dimOthers = false
    RF.Apply()
    assert(others.deco.indicators[1].alpha == 1, "everyone's alike")
    renewEntry.mine, renewEntry.dimOthers = true, nil
    RF.Apply()
end
-- drop spots: thirds of the bar pick the anchor, the widget's centre lands on the cursor
do
    local point, x, y = RF.IndicatorDrop(118, 39, 5, 34, 8)
    assert(point == "TOPLEFT" and x == 0 and y == 0, "top left corner")
    point, x, y = RF.IndicatorDrop(118, 39, 59, 19.5, 8)
    assert(point == "CENTER" and x == 0 and y == 0, "centre")
    point, x, y = RF.IndicatorDrop(118, 39, 118, 0, 8)
    assert(point == "BOTTOMRIGHT" and x == 5 and y == -5, "bottom right corner")
    point, x, y = RF.IndicatorDrop(118, 39, 400, 300, 8)
    assert(x == 30 and y == 30, "offsets stay in the option range")
end
-- dragging the chosen indicator on the first sample moves it
do
    local function findHolder(frame)
        for _, child in ipairs(frame.children or {}) do
            if child.selectIndicator then return child end
            local found = findHolder(child)
            if found then return found end
        end
    end
    local holder = findHolder(ForeverUIOptions)
    holder.selectIndicator(1)
    local first = preview.frames[1]
    assert(first.deco.indicators[1].flash == nil and first.flash and first.flash.shown, "the chosen indicator flashes")
    local savedPoint, savedX, savedY = renewEntry.point, renewEntry.x, renewEntry.y
    renewEntry.point = "BOTTOM"
    RF.Apply()
    local realCursor = GetCursorPosition
    first.healthBar.GetBottom = function() return 0 end
    GetCursorPosition = function() return 100 + 5, 34 end
    first.scripts.OnMouseDown(first, "LeftButton")
    assert(first.scripts.OnUpdate, "the drag follows the cursor")
    first.scripts.OnUpdate(first, 0.02)
    first.scripts.OnMouseUp(first, "LeftButton")
    GetCursorPosition = realCursor
    assert(renewEntry.point == "TOPLEFT" and renewEntry.x == 0 and renewEntry.y == 0 and not first.scripts.OnUpdate,
        "dropped in the top left corner")
    renewEntry.point, renewEntry.x, renewEntry.y = savedPoint, savedX, savedY
    holder.selectIndicator(nil)
    RF.Apply()
end
-- Edited indicators restyle in the preview too (entries change in place).
local oldSize = renewEntry.size
renewEntry.size = 20
RF.Apply()
assert(preview.frames[1].deco.indicators[1].width == 20, "the preview indicator follows its new size")
renewEntry.size = oldSize
RF.Apply()
raidPage:SelectItem(ids.overview)
-- /fuiraid profile: the client's raid profile (saved table, no API in the mock) goes into a snapshot
do
    local me = UnitName("player")
    CompactRaidFrameDB = { [me] = { ACTIVE_PROFILE = { ttl = 0, value = "Main" }, PROFILES = { ttl = 0, value = {
        { name = "Main", frameWidth = 72, frameHeight = 36, horizontalGroups = false, keepGroupsTogether = 1,
            displayPets = false, sortBy = "group" } } } } }
    local printed = {}
    local realPrint = ui.Print
    ui.Print = function(text) printed[#printed + 1] = text end
    SlashCmdList.FOREVERUIRAID("profile")
    ui.Print = realPrint
    local dumps = ui.Settings().raidDumps
    local dump
    for _, value in pairs(dumps or {}) do dump = value end
    assert(dump and dump.saved.char and dump.saved.active == "Main" and dump.saved.profiles[1].frameWidth == 72
        and dump.saved.profiles[1].active and dump.saved.profiles[1].keepGroupsTogether == 1, "the saved profile is read")
    assert(#dump.missing > 0 and dump.api.active == nil, "missing client functions are listed")
    local joined = table.concat(printed, " | ")
    assert(joined:find("72x36") and joined:find("horizontal=false") and not joined:find("[\128-\255]"),
        "the chat summary is ASCII and shows the profile")
    CompactRaidFrameDB = nil
    ui.Settings().raidDumps = nil
end
-- Scroll frames repaint after a change and keep their offset.
local pageScroll
local function findScroll(frame)
    for _, child in ipairs(frame.children or {}) do
        if child.ForeverScroll and child.shown and child.contentHeight and child.contentHeight > 500 then return child end
        local found = findScroll(child)
        if found then return found end
    end
end
pageScroll = findScroll(ForeverUIOptions)
pageScroll:SetVerticalScroll(120)
ui.Widgets.Redraw(pageScroll)
tick(0.02)
assert(math.abs(pageScroll:GetVerticalScroll() - 119.5) < 0.01, "the redraw nudges the scroll frame")
tick(0.02)
assert(pageScroll:GetVerticalScroll() == 120, "and puts it back")
ui.SetOption("raidframes", "rfBuffSize", 17)
assert(Suite.Part("raid").rfBuffSize == 17, "the raid page writes into the active profile")
ui.ResetOption("raidframes", "rfBuffSize")
CDM.OpenGroup(CDM.Groups()[2].id)
assert(CDM.selectedGroup == CDM.Groups()[2].id, "right click in Edit Mode selects the group")

-- Binding capture: after one click on the capture button the next click anywhere (left and right included),
-- wheel turn or key is the binding; Esc cancels.
do
    local shift = false
    IsAltKeyDown = IsAltKeyDown or function() return false end
    IsControlKeyDown = IsControlKeyDown or function() return false end
    IsShiftKeyDown = function() return shift end
    local got
    local capture = ui.SuiteUI.CaptureButton(UIParent, 200, function(key, mods) got = { key, mods } end)
    capture.scripts.OnClick(capture, "LeftButton")
    local catcher = ui.SuiteUI.CaptureCatcher()
    assert(capture.capturing and catcher.shown and catcher.owner == capture, "a click on the button starts the capture")
    catcher.scripts.OnClick(catcher, "RightButton")
    assert(got and got[1] == "BUTTON2" and not capture.capturing and not catcher.shown,
        "a right click anywhere is captured without a second click on the button")
    got = nil
    capture.scripts.OnClick(capture, "LeftButton")
    shift = true
    catcher.scripts.OnClick(catcher, "LeftButton")
    shift = false
    assert(got and got[1] == "BUTTON1" and got[2]:find("shift"), "so is a left click, with the modifier held")
    got = nil
    capture.scripts.OnClick(capture, "LeftButton")
    catcher.scripts.OnKeyDown(catcher, "LSHIFT")
    assert(capture.capturing and not got, "a modifier alone waits for the key")
    catcher.scripts.OnMouseWheel(catcher, -1)
    assert(got and got[1] == "MOUSEWHEELDOWN")
    got = nil
    capture.scripts.OnClick(capture, "LeftButton")
    catcher.scripts.OnKeyDown(catcher, "ESCAPE")
    assert(not got and not capture.capturing and not catcher.shown, "Esc cancels")
    capture.scripts.OnClick(capture, "LeftButton")
    capture.scripts.OnHide(capture)
    assert(not catcher.shown, "closing the page stops the capture")
end

-- Click-casting page: choose a binding in the list, capture another key, "Save binding" -> the key is replaced.
do
    local list = CC.List(CC.ListKey())
    local saved = ui.CopyTable(list)
    for i = #list, 1, -1 do list[i] = nil end
    CC.Add(CC.ListKey(), "BUTTON1", "", "spell", "Renew")
    ui.OpenOptions("clickcast")
    local page
    local function find(frame)
        for _, child in ipairs(frame.children or {}) do
            if child.spec and child.spec.id == "clickcast" and child.customs then page = child end
            if not page then find(child) end
        end
    end
    find(ForeverUIOptions)
    local function walk(frame, test)
        for _, child in ipairs(frame.children or {}) do
            if test(child) then return child end
            local found = walk(child, test)
            if found then return found end
        end
    end
    local holder = page.customs[1].frame
    holder.refreshClicks()
    local row = walk(holder, function(f) return f.index == 1 and f.scripts and f.scripts.OnClick and f.text end)
    row.scripts.OnClick(row)
    local capture = walk(holder, function(f) return rawget(f, "onCaptured") end)
    capture.scripts.OnClick(capture, "LeftButton")
    local catcher = ui.SuiteUI.CaptureCatcher()
    catcher.scripts.OnClick(catcher, "Button4")
    local save = walk(holder, function(f) return f.text and f.text.GetText and f.text:GetText() == "Сохранить привязку" end)
    save.scripts.OnClick(save)
    assert(#list == 1 and list[1].key == "BUTTON4" and list[1].value == "Renew",
        "saving a chosen binding with a new key replaces its key")
    for i = #list, 1, -1 do list[i] = nil end
    for i, binding in ipairs(saved) do list[i] = binding end
    CC.Apply()
end

---------------------------------------------------------------------------------------------------
-- Action bar key binding mode
---------------------------------------------------------------------------------------------------
local bindings, saved = {}, {}
function SetBinding(key, command) bindings[key] = command return 1 end
function GetBindingAction(key) return bindings[key] or "" end
function GetBindingKey(command)
    local keys = {}
    for key, bound in pairs(bindings) do if bound == command then keys[#keys + 1] = key end end
    table.sort(keys)
    return unpack(keys)
end
function GetBindingText(key) return key end
function SaveBindings(set) saved[#saved + 1] = set end
function GetCurrentBindingSet() return 1 end
local shift = false
function IsShiftKeyDown() return shift end
function IsAltKeyDown() return false end
function IsControlKeyDown() return false end
UIErrorsFrame = { AddMessage = function() end }
function HideUIPanel(frame) if frame and frame.Hide then frame:Hide() end end
for i = 1, 12 do CreateFrame("CheckButton", "ActionButton" .. i, UIParent) end
for i = 1, 12 do CreateFrame("CheckButton", "MultiBarBottomLeftButton" .. i, UIParent) end
GameMenuFrame = CreateFrame("Frame", "GameMenuFrame", UIParent)
local menuButtons = {}
function GameMenuFrame_AddButton(name, after) menuButtons[#menuButtons + 1] = { name, after } end
CreateFrame("Button", "ForeverStockUISettingsButton", GameMenuFrame)
load("KeyBinder.lua")
local KB = ui.KeyBinder
assert(menuButtons[1][1] == "ForeverStockUIKeyBindButton" and menuButtons[1][2] == "ForeverStockUISettingsButton",
    "the game menu button sits under ForeverUI")
ForeverStockUIKeyBindButton:Click()
assert(KB.IsActive() and ForeverStockUIKeyBinder:IsShown(), "the menu button opens the mode")
local binder = ForeverStockUIKeyBinderCatcher
ActionButton3.scripts.OnEnter(ActionButton3)
assert(binder:IsShown(), "the catcher covers the hovered slot")
shift = true
binder.scripts.OnKeyDown(binder, "F")
shift = false
assert(bindings["SHIFT-F"] == "ACTIONBUTTON3" and saved[#saved] == 1, "Shift+F is bound and saved")
assert(bindings["SHIFT-А"] == "ACTIONBUTTON3", "and its Russian twin (the same key in the Russian layout)")
binder.scripts.OnMouseWheel(binder, 1)
assert(bindings.MOUSEWHEELUP == "ACTIONBUTTON3", "wheel binding")
binder.scripts.OnClick(binder, "MiddleButton")
assert(bindings.BUTTON3 == "ACTIONBUTTON3", "middle mouse button binding")
binder.scripts.OnClick(binder, "LeftButton")
assert(bindings.BUTTON1 == nil, "the left click never binds")
binder.scripts.OnLeave(binder)
MultiBarBottomLeftButton2.scripts.OnEnter(MultiBarBottomLeftButton2)
binder.scripts.OnKeyDown(binder, "F")
assert(bindings.F == "MULTIACTIONBAR1BUTTON2", "bottom left bar command")
binder.scripts.OnKeyDown(binder, "Й")
assert(bindings.Q == "MULTIACTIONBAR1BUTTON2" and bindings["Й"] == "MULTIACTIONBAR1BUTTON2",
    "a key pressed in the Russian layout is bound by its English name and its twin")
binder.scripts.OnKeyDown(binder, "F")
assert(bindings.F == "MULTIACTIONBAR1BUTTON2" and bindings["А"] == "MULTIACTIONBAR1BUTTON2")
ActionButton3.scripts.OnEnter(ActionButton3)
binder.scripts.OnKeyDown(binder, "BACKSPACE")
assert(bindings.BACKSPACE == "ACTIONBUTTON3", "Backspace binds as a normal key")
binder.scripts.OnKeyDown(binder, "DELETE")
assert(bindings.DELETE == "ACTIONBUTTON3", "Delete binds as a normal key")
binder.scripts.OnKeyDown(binder, "ESCAPE")
assert(not GetBindingKey("ACTIONBUTTON3") and KB.IsActive(), "Esc clears hovered slot and keeps mode open")
combat = true
binder.scripts.OnKeyDown(binder, "G")
assert(bindings.G == nil, "no binding in combat")
fire("PLAYER_REGEN_DISABLED")
combat = false
assert(not KB.IsActive(), "combat closes the mode")
SlashCmdList.FOREVERUIBIND("")
assert(KB.IsActive())
ActionButton1.scripts.OnEnter(ActionButton1)
binder.scripts.OnLeave(binder)
binder.scripts.OnKeyDown(binder, "ESCAPE")
assert(not KB.IsActive() and not ForeverStockUIKeyBinder:IsShown(), "Esc off a slot leaves the mode")

---------------------------------------------------------------------------------------------------
-- Options window: right drag resizes width and height, pages follow the new width
---------------------------------------------------------------------------------------------------
UIParent.width, UIParent.height = 1920, 1080
local cursorX, cursorY, rightDown = 500, 500, false
function GetCursorPosition() return cursorX, cursorY end
function IsMouseButtonDown(button) return button == "RightButton" and rightDown end
ui.OpenOptions("cooldowns")
local window = ForeverUIOptions
local grip
for _, child in ipairs(window.children) do
    if child.kind == "Button" and child.width == 14 and child.scripts.OnMouseDown then grip = child end
end
assert(grip, "the resize grip exists")
local function findPage()
    for _, child in ipairs(window.children) do
        for _, page in ipairs(child.children or {}) do
            if page.builtWidth and page.shown then return page end
        end
    end
end
local before = findPage().builtWidth
rightDown = true
grip.scripts.OnMouseDown(grip, "RightButton")
cursorX, cursorY = 700, 400
window.scripts.OnUpdate(window, 0.02)
assert(window.width == 1060 and window.height == 680, "right is wider, down is taller")
rightDown = false
window.scripts.OnUpdate(window, 0.02)
assert(ui.Settings().optionsSize[1] == 1060 and ui.Settings().optionsSize[2] == 680, "the size is saved")
assert(findPage().builtWidth == before + 200, "the page is laid out again for the new width")
assert(window.scale == 1 or window.scale == (ui.Settings().optionsScale or 100) / 100, "the scale is not touched")
rightDown = true
grip.scripts.OnMouseDown(grip, "RightButton")
cursorX, cursorY = -2000, 3000
window.scripts.OnUpdate(window, 0.02)
assert(window.width == 340 and window.height == 160, "only a technical minimum remains")
rightDown = false
window.scripts.OnUpdate(window, 0.02)

-- Raid frame visibility: client / always / hidden, protected changes wait for the end of combat
do
    local raidSettings = Suite.Part("raid")
    local container = CompactRaidFrameContainer
    CompactPartyFrame = CompactPartyFrame or CreateFrame("Frame", "CompactPartyFrame", UIParent)
    local party = CompactPartyFrame
    container:Hide()
    party:Hide()
    raidSettings.rfPartyShow, raidSettings.rfRaidShow = "always", "client"
    RF.ApplyVisibility()
    assert(party:IsShown() and not container:IsShown(), "party frames always shown outside a raid")
    raidSettings.rfRaidShow = "always"
    RF.ApplyVisibility()
    assert(container:IsShown(), "raid frames always shown")
    container:Hide()
    assert(container:IsShown(), "the client hiding them is undone")
    -- a player leaving: the client hides the container on each roster event of the burst. It is shown again at
    -- once each time, the client update of the container (a full relayout) runs once, after the burst.
    do
        local updates, savedTry = 0, CompactRaidFrameContainer_TryUpdate
        CompactRaidFrameContainer_TryUpdate = function() updates = updates + 1 end
        holdRoster = true
        -- frames later than our own visibility pass (a hide right after it would count as caused by it)
        tick(0.05)
        tick(0.05)
        for _ = 1, 3 do
            container:Hide()
            fire("RAID_ROSTER_UPDATE")
        end
        assert(container:IsShown() and updates == 0, "shown again at once, no client update inside the burst")
        RF.RosterPass()
        assert(updates == 1, "one client update for the burst")
        RF.RosterPass()
        assert(updates == 1, "and none when nothing was hidden")
        holdRoster = false
        CompactRaidFrameContainer_TryUpdate = savedTry
    end
    -- the client relayout hides its party group and shows it again (each group is first marked unused). Our own
    -- relayout after a hide must not start the next one: that looped every 0.15 s, hiding the hovered button for
    -- a frame each time (tooltip blinking, 2026-12-05). A hide a frame later (deferred by the client) neither.
    do
        local updates, passes, savedTry, realPass = 0, 0, CompactRaidFrameContainer_TryUpdate, RF.RosterPass
        local deferred = CreateFrame("Frame", nil, UIParent)
        local hideNext = false
        deferred:SetScript("OnUpdate", function()
            if hideNext then
                hideNext = false
                party:Hide()
                party:Show()
            end
        end)
        CompactRaidFrameContainer_TryUpdate = function()
            updates = updates + 1
            party:Hide()
            party:Show()
            hideNext = true
        end
        RF.RosterPass = function() passes = passes + 1 return realPass() end
        holdRoster = true
        tick(0.05)
        tick(0.05)
        assert(party:IsShown() and container:IsShown(), "both forced shown")
        party:Hide()   -- the client on a roster event
        assert(party:IsShown() and RF.RosterPending(), "shown again at once, one client update queued")
        for _ = 1, 30 do tick(0.05) end
        assert(passes == 1 and updates == 1 and not RF.RosterPending(),
            ("one pass and one client update, no loop (passes %d, updates %d)"):format(passes, updates))
        assert(party:IsShown(), "still shown")
        -- a real hide later still gets its client update
        party:Hide()
        assert(party:IsShown() and RF.RosterPending(), "a later hide is put back and updated again")
        for _ = 1, 30 do tick(0.05) end
        assert(passes == 2 and updates == 2, "one more pass for it")
        deferred:SetScript("OnUpdate", nil)
        holdRoster = false
        RF.RosterPass = realPass
        CompactRaidFrameContainer_TryUpdate = savedTry
    end
    raidSettings.rfPartyShow, raidSettings.rfRaidShow = "hidden", "hidden"
    RF.ApplyVisibility()
    assert(not party:IsShown() and not container:IsShown(), "both turned off")
    combat = true
    container:Show()
    assert(container:IsShown() and ui.HasCombatQueue(), "no protected hide in combat")
    combat = false
    fire("PLAYER_REGEN_ENABLED")
    assert(not container:IsShown(), "hidden again after combat")
    -- solo: the client party frame hangs on a hidden holder and its first button has no unit
    local holder = CreateFrame("Frame", nil, UIParent)
    holder:Hide()
    party:SetParent(holder)
    local member = CompactPartyFrameMember1 or CreateFrame("Button", "CompactPartyFrameMember1", party)
    member:Hide()
    raidSettings.rfPartyShow, raidSettings.rfRaidShow = "always", "client"
    RF.ApplyVisibility()
    assert(party:IsVisible() and party:GetParent() == UIParent, "a hidden holder does not hide the party frame")
    assert(member:IsShown() and member:GetAttribute("unit") == "player", "solo: the first button shows the player")
    raidSettings.rfPartyShow = "client"
    RF.ApplyVisibility()
    assert(party:GetParent() == holder and not member:IsShown(), "the client's parent and button come back")
    party:SetParent(UIParent)
    raidSettings.rfPartyShow, raidSettings.rfRaidShow = "client", "client"
    RF.ApplyVisibility()
    assert(not container:IsShown() and not party:IsShown(), "the state from before ForeverUI comes back")
    container:Show()
    assert(container:IsShown(), "the client is in charge again")
end

---------------------------------------------------------------------------------------------------
-- Drinking indicator on the raid frames
---------------------------------------------------------------------------------------------------
do
    local d
    RF.EachFrame(function(f, dd) if f == button then d = dd end end)
    tick(0.05)
    local unit = d.unit
    assert(unit and auras[unit], "the decorated button has a mocked unit")
    local inCombat, power = false, 0
    UnitBuff = function(u, i) return UnitAura(u, i, "HELPFUL") end
    UnitAffectingCombat = function() return inCombat end
    UnitPowerType = function() return power end
    UnitMana, UnitManaMax = function() return 42 end, function() return 100 end
    local raid = Suite.Part("raid")
    raid.rfDrink, raid.rfDrinkStyle, raid.rfDrinkManaOnly = true, "text", true
    RF.Apply()
    tick(0.05)
    assert(not d.drink.shown, "no drink, no mug")
    local list = auras[unit].HELPFUL
    local drink = { name = "Питье", icon = "x", duration = 30, expiration = now + 20 }
    list[#list + 1] = drink
    fire("UNIT_AURA", unit)
    tick(0.05)
    assert(d.drink.shown and d.drinkText.text == "Пьёт - - -", "the label shows while drinking")
    raid.rfDrinkStyle = "mana"
    RF.Apply()
    tick(0.05)
    assert(d.drink.shown and d.drinkText.text == "Пьёт 42%", "the label with the mana percent")
    raid.rfDrinkStyle = "text"
    RF.Apply()
    tick(0.05)
    assert(d.drinkText.text == "Пьёт - - -", "back to the plain label")
    inCombat = true
    fire("UNIT_FLAGS", unit)
    tick(0.05)
    assert(not d.drink.shown, "combat hides it at once")
    inCombat = false
    fire("UNIT_FLAGS", unit)
    tick(0.05)
    assert(d.drink.shown)
    power = 1
    fire("UNIT_DISPLAYPOWER", unit)
    tick(0.05)
    assert(not d.drink.shown, "mana users only")
    raid.rfDrinkManaOnly = false
    RF.Apply()
    tick(0.05)
    assert(d.drink.shown, "everyone when the option is off")
    power = 0
    -- matched by spell id when the name is unknown (mage water on another locale)
    drink.name, drink.id = "Unbekannt", 27089
    fire("UNIT_AURA", unit)
    tick(0.05)
    assert(d.drink.shown, "spell id match")
    table.remove(list)
    fire("UNIT_AURA", unit)
    tick(0.05)
    assert(not d.drink.shown, "the buff ends, the mug goes")
    raid.rfDrinkStyle, raid.rfDrinkManaOnly = "text", true
    -- a profile with the old mug defaults moves to the label bottom left
    local old = { rfDrinkStyle = "icon", rfDrinkAnchor = "TOP", rfDrinkX = 0, rfDrinkY = -2 }
    RF.MigrateExclusions(old)
    assert(old.rfDrinkStyle == "text" and old.rfDrinkAnchor == "BOTTOMLEFT" and old.rfDrinkX == 2 and old.rfDrinkY == 2)
    UnitBuff, UnitAffectingCombat, UnitPowerType, UnitMana, UnitManaMax = nil, nil, nil, nil, nil
    RF.Apply()
end

---------------------------------------------------------------------------------------------------
-- Groups per line: the box of the client's flow container for N groups side by side
do
    assert(RF.LineBox({ perLine = 0, groups = 5, w = 108, h = 36, boxW = 1000, boxH = 396 }) == nil, "0 = the client's")
    local w, h = RF.LineBox({ perLine = 2, groups = 5, w = 108, h = 36, boxW = 1000, boxH = 396 })
    assert(w == 270 and h == 3 * 194, "columns: two groups wide, as tall as three lines")
    local l = RF.ClientLayout({ count = 25, w = 108, h = 36, together = true, boxW = w, boxH = h })
    assert(l.groups[2].x == 108 and l.groups[2].y == 0 and l.groups[3].x == 0 and l.groups[3].y == 194
        and l.groups[5].y == 388 and l.width == 216, "the client's flow wraps after two groups")
    local pw, ph = RF.LineBox({ perLine = 2, groups = 5, players = 25, pets = true, w = 108, h = 36, boxW = 1000, boxH = 396 })
    assert(pw == 270 and ph > 3 * 194 + 13 * 18, "room for a pet of every player under the lines")
    w, h = RF.LineBox({ perLine = 2, groups = 5, w = 40, h = 30, horizontal = true, boxW = 300, boxH = 400 })
    assert(h == 3 * 44 + 22 and w == 400, "rows: three rows a column, as wide as two rows")
    l = RF.ClientLayout({ count = 25, w = 40, h = 30, together = true, horizontal = true, boxW = w, boxH = h })
    assert(l.groups[3].x == 0 and l.groups[3].y == 88 and l.groups[4].x == 200 and l.groups[4].y == 0
        and l.width == 400, "rows of groups: two side by side, filled column by column")
    w, h = RF.LineBox({ perLine = 8, groups = 2, w = 108, h = 36, boxW = 1000, boxH = 396 })
    assert(w == 8 * 108 + 54 and h == 396, "fewer groups than the line holds: the client's height stays")
end

-- Raid anchor: left edge stays put when the width changes; drag handle moves the saved position
---------------------------------------------------------------------------------------------------
do
    local anchor, raid = RF.anchor, Suite.Part("raid")
    assert(RF.LeftPinnedOffset(100, 300, 1000) == -600, "right-corner offset for a left-pinned anchor")
    local x, y = RF.ClampPosition(50, -9999, 200, 100, 1000, 800)
    assert(x == 0 and y == 100 - 800, "clamped inside the screen")
    x = RF.ClampPosition(-5000, 0, 200, 100, 1000, 800)
    assert(x == 200 - 1000)

    local entry = { config = { position = { -700, -50 }, width = 200 } }
    anchor.editEntry = entry
    raid.rfGrowth = "corner"       -- the previous behaviour: the left edge stays
    anchor.GetLeft = function() return 100 end
    UIParent.GetRight = function() return 1000 end
    UIParent.GetTop = function() return 800 end
    anchor:SetWidth(200)
    RF.ResizeAnchor(300, 100)      -- more players: wider, left edge stays at 100
    assert(entry.config.position[1] == -600 and entry.config.position[2] == -50, "grows to the right")
    local point, _, _, px, py = anchor:GetPoint()
    assert(point == "TOPRIGHT" and px == -600 and py == -50)
    RF.ResizeAnchor(150, 100)      -- players left: narrower, left edge still 100
    assert(entry.config.position[1] == -750, "shrinks to the right")
    RF.ResizeAnchor(150.2, 100)
    assert(entry.config.position[1] == -750, "no change below half a pixel")
    assert(entry.config.width == 150.2 and entry.config.height == 100, "the size is saved with the position")
    -- /reload: the anchor still stands at its default place (left, by the chat) with its default size
    -- when the buttons are measured; the saved position must survive that
    entry.config.position, entry.config.width = { -600, -50 }, 300
    anchor.GetLeft = function() return 22 end
    anchor:SetWidth(220)
    RF.ResizeAnchor(300, 100)
    assert(entry.config.position[1] == -600 and entry.config.position[2] == -50, "same size: the saved place stays")
    RF.ResizeAnchor(500, 100)
    assert(entry.config.position[1] == -400, "wider: the left edge of the SAVED place stays (100), not the default one")
    -- a position saved by an older version (no width): the right corner is kept, the width recorded
    entry.config.position, entry.config.width = { -600, -50 }, nil
    RF.ResizeAnchor(250, 100)
    assert(entry.config.position[1] == -600 and entry.config.width == 250, "old saves keep their place")
    -- login: the anchor takes the saved size and place before anything measures it
    entry.config.position, entry.config.width, entry.config.height = { -480, -120 }, 360, 90
    anchor:ClearAllPoints()
    anchor:SetWidth(220)
    RF.RestoreAnchor()
    local rp, rrel, rrp, rx, ry = anchor:GetPoint()
    assert(anchor:GetWidth() == 360 and anchor:GetHeight() == 90 and rp == "TOPRIGHT" and rrel == UIParent
        and rrp == "TOPRIGHT" and rx == -480 and ry == -120, "saved size and place restored at login")
    anchor.GetLeft = function() return 100 end
    entry.config.position, entry.config.width, entry.config.height = nil, nil, nil
    RF.ResizeAnchor(400, 100)
    assert(entry.config.position == nil and anchor:GetWidth() == 400, "no saved position: nothing is written")
    RF.RestoreAnchor()

    -- Growth from the centre (default): the horizontal middle stays, the top never moves.
    local gx, gy = RF.GrowOffset(-600, -50, 300, 100, 500, 100, "center")
    assert(gx == -500 and gy == -50, "half of the extra width to each side")
    gx, gy = RF.GrowOffset(-600, -50, 300, 100, 500, 100, "corner")
    assert(gx == -400 and gy == -50, "corner: all of it to the right")
    gx, gy = RF.GrowOffset(-600, -50, 300, 100, 300, 180, "center")
    assert(gx == -600 and gy == -50, "taller (more players in a group): the top stays")
    raid.rfGrowth = "center"
    assert(RF.defaults.rfGrowth == "center", "growth from the centre by default")
    entry.config.position, entry.config.width, entry.config.height = { -600, -50 }, 300, 100
    RF.ResizeAnchor(500, 100)      -- horizontal: two more players / vertical: one more group column
    assert(entry.config.position[1] == -500 and entry.config.position[2] == -50, "spreads left and right evenly")
    RF.ResizeAnchor(200, 100)      -- players or a group left
    assert(entry.config.position[1] == -650, "shrinks towards the middle")
    RF.ResizeAnchor(200, 300)      -- vertical: more players inside the groups
    assert(entry.config.position[1] == -650 and entry.config.position[2] == -50, "the top stays, players grow down")
    -- /reload: one wrong measure (the full-raid client container before the buttons show) does not stay.
    entry.config.position, entry.config.width = { -600, -50 }, 300
    RF.ResizeAnchor(300, 100)
    RF.ResizeAnchor(900, 400)
    assert(entry.config.position[1] == -300, "the wrong measure moves it for a moment")
    RF.ResizeAnchor(300, 100)
    assert(entry.config.position[1] == -600, "the next right measure puts it back exactly")
    -- A spot written by someone else (a drag, Edit Mode) becomes the new middle.
    entry.config.position = { -300, -50 }
    RF.ResizeAnchor(500, 100)
    assert(entry.config.position[1] == -200, "re-pinned on the dragged spot, then grows from its middle")
    RF.ResizeAnchor(200, 100)      -- the size the drag handle checks below expect
    entry.config.position, entry.config.width, entry.config.height = nil, nil, nil
    raid.rfGrowth = nil

    -- drag handle
    raid.rfEnabled, raid.rfHandle, raid.rfMoveContainer = true, true, true
    entry.config.position = { -500, -100 }
    cursorX, cursorY = 300, 400
    RF.StartHandleDrag()
    assert(RF.IsHandleDragging(), "drag started")
    cursorX, cursorY = 340, 380
    RF.handle.scripts.OnUpdate(RF.handle)
    assert(entry.config.position[1] == -460 and entry.config.position[2] == -120, "position follows the cursor")
    assert(entry.config.width == anchor:GetWidth() and entry.config.height == anchor:GetHeight(),
        "the drag saves the size with the position")
    local hp, hrel, hrp = RF.handle:GetPoint()
    assert(hp == "BOTTOMLEFT" and hrel == anchor and hrp == "TOPLEFT", "the handle rides on the group while dragging")
    cursorX, cursorY = 9999, -9999
    RF.handle.scripts.OnUpdate(RF.handle)
    assert(entry.config.position[1] == 0 and entry.config.position[2] == 100 - 800, "clamped on screen")
    combat = true
    RF.handle.scripts.OnUpdate(RF.handle)
    assert(not RF.IsHandleDragging(), "combat ends the drag")
    local saved = entry.config.position[1]
    RF.StartHandleDrag()
    assert(not RF.IsHandleDragging() and entry.config.position[1] == saved, "no drag in combat")
    combat = false
    raid.rfHandle = false
    RF.StartHandleDrag()
    assert(not RF.IsHandleDragging(), "handle can be turned off")
    raid.rfHandle = true

    -- A window over the group: the handle is not the cursor's target and must not catch the window's clicks.
    assert(RF.FocusOnGroup(nil) and RF.FocusOnGroup(RF.handle) and RF.FocusOnGroup(anchor), "group or bare world")
    local window = CreateFrame("Frame", "TestWindowOverGroup", UIParent)
    local button = CreateFrame("Button", nil, window)
    assert(not RF.FocusOnGroup(window) and not RF.FocusOnGroup(button), "a window's button is not the group")
    assert(RF.handle:GetFrameStrata() ~= "HIGH", "the handle is not above the windows")

    -- Talent set switch: the loaded spot replaces the remembered middle of the old one.
    entry.config.position, entry.config.width, entry.config.height = { -600, -50 }, 300, 100
    entry.config.pinX, entry.config.lastX, entry.config.pinMode = 123, -600, "center"
    RF.ReapplyPosition(false)
    local _, _, _, ax = anchor:GetPoint()
    assert(entry.config.pinX ~= 123 and ax == -600, "the loaded spot is used, not the old middle")
    entry.config.position, entry.config.width, entry.config.height = nil, nil, nil
    entry.config.pinX, entry.config.lastX, entry.config.pinMode = nil, nil, nil
end

---------------------------------------------------------------------------------------------------
-- Pet tokens, sample frames, profiles bound to the group type
---------------------------------------------------------------------------------------------------
do
    assert(RF.PetOwner("partypet2") == "party2" and RF.PetOwner("raidpet11") == "raid11" and RF.PetOwner("pet") == "player"
        and RF.PetOwner("party2") == nil and RF.PetOwner(nil) == nil, "pet tokens map to owners")

    -- sample layout: 5 players in a row, pets of players 4 and 5
    local has = { false, false, false, true, true }
    local under = RF.TemplateLayout(has, 5, 100, 40, 22, 2, true)
    assert(under.cells[1][1] == 0 and under.cells[2][1] == 102 and under.cells[5][1] == 408 and under.cells[5][2] == 0)
    assert(#under.pets == 2 and under.pets[1].owner == 4 and under.pets[1].x == under.cells[4][1]
        and under.pets[1].y == -42 and under.pets[2].x == under.cells[5][1], "pets hang under their owners")
    assert(under.width == 508 and under.height == 40 + 2 + 22, "size with the pet row")
    local apart = RF.TemplateLayout(has, 5, 100, 40, 22, 2, false)
    assert(apart.pets[1].x == 0 and apart.pets[2].x == 102 and apart.pets[1].y == -42, "pets in their own row at the end")
    local two = RF.TemplateLayout({ false, false, false, false, false, false }, 5, 100, 40, 22, 2, true)
    assert(two.cells[6][1] == 0 and two.cells[6][2] == -42 and two.height == 82, "second row of players")
    assert(RF.TemplateLayout({}, 5, 100, 40, 22, 2, true).height == 0)

    -- real buttons: owners side by side, the client put the pet at the end of the row
    local raid = Suite.Part("raid")
    -- the "Pets" block was removed (2026-11-26): old values go, the client places the pets
    raid.rfPetsUnder, raid.rfPetMode, raid.rfPetAuras = false, "block", true
    RF.MigrateExclusions(raid)
    assert(raid.rfPetMode == nil and raid.rfPetsUnder == nil and raid.rfPetAuras == nil, "old pet settings are wiped")
    -- "Groups per line" saved as 0 before the default became 5 moves to 5 once; a later 0 is kept
    raid.rfGroupsPerLine, raid.rfGroupsPerLineV = 0, nil
    assert(Suite.Part("raid").rfGroupsPerLine == 5 and raid.rfGroupsPerLineV == 1, "an early 0 becomes 5")
    raid.rfGroupsPerLine = 0
    assert(Suite.Part("raid").rfGroupsPerLine == 0, "a 0 chosen later stays")
    raid.rfGroupsPerLine = 5
    raid.rfEnabled = true
    local function make(name, unit, left)
        local f = CreateFrame("Button", name, UIParent)
        f.healthBar = CreateFrame("StatusBar", nil, f)
        f.attributes.unit = unit
        f.GetLeft = function() return left end
        f.GetRight = function() return left + 100 end
        f.GetTop = function() return 600 end
        f.GetBottom = function() return 560 end
        f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", left, -100)
        return f
    end
    local owner1 = make("FuiTestOwner1", "raid1", 0)
    local owner2 = make("FuiTestOwner2", "raid2", 102)
    local pet = make("FuiTestPet", "raidpet2", 204)
    for _, frame in ipairs({ owner1, owner2, pet }) do RF.Register(frame) end
    fire("RAID_ROSTER_UPDATE")
    tick(0.05)
    assert(pet:GetNumPoints() == 1 and select(2, pet:GetPoint()) == UIParent and not ForeverStockUIRaidPetTitle,
        "the pet stays where the client put it, no Pets block")

    -- sample frames take the size of the real buttons
    owner1.width, owner1.height, owner2.width, owner2.height = 165, 62, 165, 62
    pet.width, pet.height = 165, 24
    RF.EachFrame(function(f) if f ~= owner1 and f ~= owner2 and f ~= pet then f.shown = false end end)
    local mw, mh, mpw, mph = RF.TemplateMetrics()
    assert(mw == 165 and mh == 62 and mpw == 165 and mph == 24, "metrics follow the real buttons")
    RF.SetTemplate(true)
    local template = RF.template
    assert(template:IsShown() and RF.templateShown and #template.cells == 5 and #template.pets == 2)
    assert(template.cells[1].shown and not template.cells[6], "five players")
    assert(template.cells[1].width == 165 and template.cells[1].height == 62 and template.pets[1].height == 24,
        "sample cells have the real size")
    owner1.width, owner1.height = 90, 36
    owner2.width, owner2.height = 90, 36
    RF.LayoutTemplate()
    assert(template.cells[1].width == 90 and template.cells[1].height == 36, "a new size gets new cells")
    -- one state per cell: one target, one hovered (none), one drinking
    do
        local targets, hovered, drinking = 0, 0, 0
        for i = 1, 25 do
            local _, data = RF.TemplateMember("raid25", i)
            if data.target then targets = targets + 1 end
            if data.hover then hovered = hovered + 1 end
            if data.drink then drinking = drinking + 1 end
            assert(data.threat == nil, "no threat sample any more")
        end
        assert(targets == 1 and hovered == 0 and drinking == 1, "each state on one sample cell only")
    end
    local raidCfg = RF.Settings()
    raidCfg.rfTemplateSize = 25
    RF.LayoutTemplate()
    assert(#template.cells == 25 and template.cells[25].shown, "the sample size setting shows a raid of 25")
    raidCfg.rfTemplateSize = 0
    RF.LayoutTemplate()
    assert(template.cells[5].shown and #template.cells == 5 and #template.pets == 2, "party again: its own cells")
    -- vertical client layout: groups become columns, pets a column to the right
    local vert = RF.TemplateLayout({ false, false, false, true, true, false, false, false, false, false },
        5, 100, 40, 22, 2, true, true)
    assert(vert.cells[2][1] == 0 and vert.cells[2][2] == -42 and vert.cells[6][1] == 102 and vert.cells[6][2] == 0,
        "vertical: groups are columns")
    assert(vert.pets[1].x == 204 and vert.pets[1].y == 0 and vert.pets[2].y == -24 and vert.width == 304
        and vert.height == 5 * 42 - 2, "vertical: pets in a column of their own")
    -- The client's raid profile: the auto-activated profile for the size, else the active one
    do
        local profiles = {
            { name = "Main", frameWidth = 72, frameHeight = 36, horizontalGroups = false, keepGroupsTogether = false },
            { name = "Big", frameWidth = 108, frameHeight = 40, horizontalGroups = 1, keepGroupsTogether = 1,
                displayPets = 1, autoActivate25Players = true },
        }
        local p = RF.PickProfile(profiles, "Main", 5)
        assert(p.name == "Main" and p.w == 72 and not p.horizontal and not p.together, "the active profile")
        p = RF.PickProfile(profiles, "Main", 18)
        assert(p.name == "Big" and p.horizontal and p.together and p.pets and p.h == 40, "auto activation for 25, 1 is on")
        assert(RF.AutoActivateKey(40) == "autoActivate40Players" and RF.AutoActivateKey(4) == "autoActivate5Players")
        p = RF.PickProfile(nil, "Main", 5, function(_, key)
            return ({ frameWidth = 90, frameHeight = 30, keepGroupsTogether = true })[key] or false
        end)
        assert(p and p.source == "api" and p.w == 90 and p.together and not p.horizontal, "the client API when no table")
        assert(RF.PickProfile(nil, nil, 5) == nil, "no profile at all")
    end
    -- The client's flow: kept-together groups are blocks of a 14 px title and five slots
    do
        local base = { w = 108, h = 36, together = true, horizontal = false, boxW = 1000, boxH = 396 }
        local function with(extra)
            local o = {}
            for k, v in pairs(base) do o[k] = v end
            for k, v in pairs(extra) do o[k] = v end
            return o
        end
        local l = RF.ClientLayout(with({ count = 10 }))
        assert(l.groups[1].w == 108 and l.groups[1].h == 194, "a vertical group is 108 x 194, as seen in game")
        assert(l.cells[1][1] == 0 and l.cells[1][2] == 14 and l.cells[2][2] == 50, "players under the title, no gaps")
        assert(l.cells[6][1] == 108 and l.cells[6][2] == 14 and l.width == 216 and l.height == 194, "the next group beside")
        l = RF.ClientLayout(with({ count = 25, boxW = 300 }))
        assert(l.groups[3].x == 0 and l.groups[3].y == 194, "groups wrap at the edge of the box")
        l = RF.ClientLayout(with({ count = 3 }))
        assert(l.height == 194, "empty slots of a group keep their place")
        l = RF.ClientLayout(with({ count = 15, horizontal = true, boxH = 120 }))
        assert(l.groups[1].w == 540 and l.groups[1].h == 50 and l.cells[2][1] == 108 and l.cells[2][2] == 14,
            "a horizontal group is one row")
        assert(l.groups[2].y == 50 and l.groups[3].x == 540 and l.groups[3].y == 0, "horizontal groups stack, then wrap")
        l = RF.ClientLayout(with({ count = 12, together = false, boxW = 300 }))
        assert(l.cells[2][1] == 108 and l.cells[3][1] == 0 and l.cells[3][2] == 36 and #l.groups == 0,
            "one list: the buttons flow and wrap, no titles")
        l = RF.ClientLayout(with({ count = 5, pets = true, hasPet = { false, false, false, true }, petH = 18 }))
        assert(l.pets[1].x == 108 and l.pets[1].y == 0 and l.pets[1].h == 18, "pets after the groups, on the flow")
        l = RF.ClientLayout(with({ count = 10, horizontal = true, pets = true, boxH = 1000,
            hasPet = { false, false, false, true }, petH = 18 }))
        assert(l.groups[2].y == 50 and l.pets[1].x == 0 and l.pets[1].y == 100 and l.height == 100 + 18,
            "rows: no gaps between groups, the pets follow on the flow")
    end
    -- the samples follow the client profile, and a seen layout replays exactly
    do
        local me = UnitName("player")
        local container = CompactRaidFrameContainer
        local cw, ch = container.width, container.height
        container.width, container.height = 1000, 396
        CompactRaidFrameDB = { [me] = { ACTIVE_PROFILE = { value = "Main" }, PROFILES = { value = {
            { name = "Main", frameWidth = 108, frameHeight = 36, horizontalGroups = false, keepGroupsTogether = 1,
                displayPets = false } } } } }
        RF.SetTemplate(true)
        local plan = RF.templatePlan
        assert(plan.source == "profile" and plan.w == 108 and plan.h == 36, "the sample size is the profile's")
        local template = RF.template
        assert(template.cells[1].width == 108 and template.cells[1].height == 36 and #plan.groups == 1
            and template.titles[1].shown, "sample cells and the group title")
        assert(select(5, template.cells[2]:GetPoint(1)) == -50, "the second player under the first")
        Suite.Part("raid").rfTemplateSize = 40
        RF.Apply()
        plan = RF.templatePlan
        assert(RF.defaults.rfGroupsPerLine == 5 and Suite.Part("raid").rfGroupsPerLine == 5, "five groups per line by default")
        assert(#plan.cells == 40 and #plan.groups == 8 and template.cells[40].shown and plan.width == 540
            and plan.groups[6].x == 0 and plan.groups[6].y == 194, "forty players: five groups, then the next line")
        -- groups per line: the client's container gets a box for N groups across, the samples follow
        Suite.Part("raid").rfGroupsPerLine = 2
        RF.Apply()
        plan = RF.templatePlan
        assert(container.width == 2 * 108 + 54 and container.height == 396, "a box two groups wide (solo: one group)")
        assert(plan.width == 216 and plan.groups[3].x == 0 and plan.groups[3].y == 194 and plan.groups[8].y == 3 * 194,
            "forty sample players: two groups per line, four lines")
        container:SetWidth(900)   -- the client resizes its container: that is its own size now, ours goes back
        container:SetHeight(396)  -- several calls in a row (width, height): ours comes back once, on the next update
        assert(container.width == 900 and RF.lines.clientW == 900, "nothing is set back inside the client's calls")
        tick(0.01)
        assert(container.width == 270 and RF.lines.clientW == 900, "the client's new width is kept, ours stays on top")
        combat = true
        container:SetHeight(300)
        tick(0.01)
        assert(container.height == 300 and RF.lines.clientH == 300, "in combat the client's size stays")
        combat = false
        fire("PLAYER_REGEN_ENABLED")
        assert(container.width == 270 and container.height == 300, "after combat ours comes back (the client's height holds a line)")
        Suite.Part("raid").rfGroupsPerLine = 0
        RF.Apply()
        assert(container.width == 900 and container.height == 300 and RF.lines.ownW == nil,
            "off: the client's own size comes back")
        container.width, container.height = 1000, 396
        RF.lines.clientW, RF.lines.clientH = nil, nil
        Suite.Part("raid").rfTemplateSize = 0
        -- pets: where the client puts them (after the players), drawn like players
        CompactRaidFrameDB[me].PROFILES.value[1].displayPets = true
        RF.Apply()
        plan = RF.templatePlan
        local petCell = template.pets[1]
        assert(#plan.pets == 2 and not plan.groups[#plan.groups].pets and petCell.shown and petCell.mask == nil,
            "sample pets on the client's flow, drawn like players")
        CompactRaidFrameDB[me].PROFILES.value[1].displayPets = false
        RF.Apply()
        local snapshot = { cells = {}, pets = {}, width = 600, height = 80 }
        for i = 1, 5 do snapshot.cells[i] = { (i - 1) * 120, 0, 120, 40 } end
        local profile = RF.ClientProfile(5)
        ui.Settings().rfSeenLayouts = { [RF.LayoutKey(5, profile, 1000, 396, "client")] = snapshot }
        RF.Apply()
        plan = RF.templatePlan
        assert(plan.source == "seen" and plan.w == 120 and plan.h == 40 and plan.cells[3][1] == 240 and plan.cells[3][2] == 0
            and template.cells[1].width == 120, "a seen layout is replayed")
        ui.Settings().rfSeenLayouts = nil
        Suite.Part("raid").rfGroupsPerLine = RF.defaults.rfGroupsPerLine
        RF.SetTemplate(false)
        RF.LearnLayout()
        CompactRaidFrameDB = nil
        container.width, container.height = cw, ch
    end
    RF.SetTemplate(true)
    fire("PLAYER_REGEN_DISABLED")
    assert(not template:IsShown() and not RF.templateShown, "combat hides the sample frames")
    assert(RF.ToggleTemplate() and template:IsShown())
    RF.SetTemplate(false)
    assert(not template:IsShown())

    -- profiles bound to the group type
    assert(Suite.NewProfile("Raider", Suite.ActiveProfileName()) and Suite.NewProfile("Dungeon", Suite.ActiveProfileName()))
    Suite.SetSpecProfile(2, "")
    Suite.SetProfile(Suite.DEFAULT_PROFILE)
    Suite.SetGroupProfile("raid10", "Raider")
    Suite.SetGroupProfile("party", "Dungeon")
    assert(Suite.ActiveProfileName() == Suite.DEFAULT_PROFILE, "solo: nothing switches")
    local realRaid, realParty = GetNumRaidMembers, GetNumPartyMembers
    GetNumPartyMembers = function() return 4 end
    fire("PARTY_MEMBERS_CHANGED")
    assert(Suite.ActiveProfileName() == "Dungeon", "a party takes the dungeon profile")
    GetNumRaidMembers = function() return 10 end
    fire("RAID_ROSTER_UPDATE")
    assert(Suite.ActiveProfileName() == "Raider", "a raid takes the raid profile")
    GetNumRaidMembers = function() return 20 end
    fire("RAID_ROSTER_UPDATE")
    assert(Suite.ActiveProfileName() == "Raider" or Suite.ActiveProfileName() == "Dungeon"
        or Suite.ActiveProfileName() == Suite.DEFAULT_PROFILE, "raid 25 without a binding")
    Suite.SetGroupProfile("raid25", "Dungeon")
    assert(Suite.ActiveProfileName() == "Dungeon", "a raid of 20 takes the raid 25 profile")
    Suite.SetGroupProfile("raid25", "")
    GetNumRaidMembers = function() return 10 end
    fire("RAID_ROSTER_UPDATE")
    assert(Suite.ActiveProfileName() == "Raider")
    GetNumRaidMembers = realRaid
    combat = true
    fire("PARTY_MEMBERS_CHANGED")
    assert(Suite.ActiveProfileName() == "Raider" and ui.HasCombatQueue(), "no switch in combat")
    combat = false
    fire("PLAYER_REGEN_ENABLED")
    assert(Suite.ActiveProfileName() == "Dungeon", "after combat the party profile")
    GetNumPartyMembers = realParty
    fire("PARTY_MEMBERS_CHANGED")
    assert(Suite.ActiveProfileName() == Suite.DEFAULT_PROFILE, "leaving the group brings the earlier profile back")
    assert(Suite.RenameProfile("Raider", "Raid25") and Suite.GroupProfile("raid10") == "Raid25", "rename follows the binding")
    assert(Suite.DeleteProfile("Raid25") and Suite.GroupProfile("raid10") == nil, "delete clears the binding")
    -- the old single raid binding counts for both raid sizes
    Suite.CharDB().groupProfiles.raid = Suite.DEFAULT_PROFILE
    assert(Suite.GroupProfile("raid10") == Suite.DEFAULT_PROFILE and Suite.GroupProfile("raid25") == Suite.DEFAULT_PROFILE
        and Suite.CharDB().groupProfiles.raid == nil, "old raid binding migrates")
    Suite.SetGroupProfile("raid10", "")
    Suite.SetGroupProfile("raid25", "")
    Suite.SetGroupProfile("party", "")
    assert(Suite.DeleteProfile("Dungeon"))
end

---------------------------------------------------------------------------------------------------
-- One set of raid frame settings for every group size (per type settings removed 2026-11-25)
---------------------------------------------------------------------------------------------------
do
    local base = Suite.Part("raid")
    base.rfBuffSize = 11
    base.kinds = { raid10 = { rfBuffSize = 14 } }   -- left in an old profile
    local realRaid = GetNumRaidMembers
    GetNumRaidMembers = function() return 8 end
    fire("RAID_ROSTER_UPDATE")
    RF.Apply()
    assert(RF.LiveKind() == "raid10" and RF.Settings() == base and RF.Settings().rfBuffSize == 11,
        "a raid of 8 uses the one settings table")
    assert(base.kinds == nil, "the old per type settings are dropped")
    GetNumRaidMembers = function() return 18 end
    fire("RAID_ROSTER_UPDATE")
    assert(RF.Settings() == base, "a raid of 18 too")
    GetNumRaidMembers = realRaid
    fire("RAID_ROSTER_UPDATE")
    base.rfBuffSize = RF.defaults.rfBuffSize
end

---------------------------------------------------------------------------------------------------
-- Performance: roster bursts, aura spacing, drinking from the aura walk, mana events, /fuiraid perf
---------------------------------------------------------------------------------------------------
do
    local frame = CreateFrame("Button", "CompactRaidFrame30", UIParent)
    frame.healthBar = CreateFrame("StatusBar", nil, frame)
    frame.healthBar.width, frame.healthBar.height = 70, 30
    frame.attributes.unit = "raid1"
    RF.Register(frame)
    tick(0.05)
    local d
    RF.EachFrame(function(f, dd) if f == frame then d = dd end end)
    assert(d and d.unit == "raid1", "registered")

    -- a burst of roster events: one pass, after the burst
    local passes, realPass = 0, RF.RosterPass
    RF.RosterPass = function() passes = passes + 1 return realPass() end
    holdRoster = true
    for _ = 1, 6 do
        fire("RAID_ROSTER_UPDATE")
        tick(0.05)
    end
    assert(passes == 0 and RF.RosterPending(), "nothing runs while the burst goes on")
    tick(0.2)
    assert(passes == 1 and not RF.RosterPending(), "one pass after the burst")
    for _ = 1, 20 do
        fire("RAID_ROSTER_UPDATE")
        tick(0.1)
    end
    assert(passes >= 4 and passes <= 6, "an endless burst still updates about twice a second")
    tick(0.3)
    holdRoster = false
    RF.RosterPass = realPass

    -- a roster pass reads again only the buttons whose member changed
    local redrawn = 0
    local realAuras = auras.raid1
    d.unitDirty, d.auraDirty = nil, nil
    fire("RAID_ROSTER_UPDATE")
    assert(not d.unitDirty, "the same member: the button is not read again")
    frame.attributes.unit = "raid2"
    fire("RAID_ROSTER_UPDATE")
    assert(d.unitDirty, "another member: read again")
    tick(0.05)
    assert(d.unit == "raid2", "follows the new member")
    frame.attributes.unit = "raid1"
    fire("RAID_ROSTER_UPDATE")
    tick(0.05)

    -- auras of one button are drawn at most every RF.AURA_INTERVAL seconds
    RF.AURA_INTERVAL = 0.1
    -- Walks are counted by the "auras" part of /fuiraid perf (an unchanged walk draws nothing).
    local function walkCount()
        local entry = RF.perf.parts.auras
        return entry and entry.calls or 0
    end
    RF.PerfBegin()
    fire("UNIT_AURA", "raid1")
    tick(0.01)
    local first = walkCount()
    assert(first > 0, "the first change is drawn at once")
    for _ = 1, 5 do
        fire("UNIT_AURA", "raid1")
        tick(0.01)
    end
    assert(walkCount() == first, "changes inside the interval wait")
    tick(0.1)
    assert(walkCount() > first and not d.auraDirty, "and are drawn once the interval is over")

    -- at most RF.AURA_BUDGET aura walks per frame (a leaver shifts the raid tokens of every later button),
    -- the next frame goes on after the last button walked, so every button gets its turn
    do
        local second = CreateFrame("Button", "CompactRaidFrame31", UIParent)
        second.healthBar = CreateFrame("StatusBar", nil, second)
        second.healthBar.width, second.healthBar.height = 70, 30
        second.attributes.unit = "raid2"
        RF.Register(second)
        tick(0.2)
        local savedInterval, savedBudget = RF.AURA_INTERVAL, RF.AURA_BUDGET
        RF.AURA_INTERVAL, RF.AURA_BUDGET = 0, 1
        local shown = {}
        RF.EachFrame(function(f, dd) if f:IsVisible() then shown[#shown + 1] = dd end end)
        assert(#shown >= 2, "two buttons or more are shown")
        for _, dd in ipairs(shown) do dd.auraDirty, dd.auraAt = true, nil end
        RF.MarkDirty()
        local base = walkCount()
        tick(0.01)
        assert(walkCount() - base == 1, "one walk in this frame")
        for _ = 2, #shown do tick(0.01) end
        assert(walkCount() - base == #shown, "one per frame after it")
        for _, dd in ipairs(shown) do assert(not dd.auraDirty, "every button had its turn") end
        RF.AURA_INTERVAL, RF.AURA_BUDGET = savedInterval, savedBudget
        second:Hide()
    end
    RF.PerfEnd()
    RF.AURA_INTERVAL = 0

    -- 2026-12-02: a walk that finds what is drawn draws nothing; any change of an aura draws again
    do
        local draws, realDraw = 0, RF.DrawAuras
        RF.DrawAuras = function(deco, ...)
            if deco == d then draws = draws + 1 end   -- other buttons of earlier tests show raid1 too
            return realDraw(deco, ...)
        end
        local list = auras.raid1.HELPFUL
        local shield = { name = "Power Word: Shield", icon = "pws", duration = 30, expiration = now + 30, caster = "player", id = 48066 }
        table.insert(list, shield)
        fire("UNIT_AURA", "raid1")
        tick(0.05)
        local afterNew = draws
        assert(afterNew > 0, "a new aura is drawn")
        fire("UNIT_AURA", "raid1")
        tick(0.05)
        fire("UNIT_AURA", "target")
        tick(0.05)
        assert(draws == afterNew, "the same auras again: nothing is drawn")
        shield.expiration = now + 30   -- refreshed
        fire("UNIT_AURA", "raid1")
        tick(0.05)
        assert(draws == afterNew + 1, "a refreshed aura is drawn")
        shield.count = 2
        fire("UNIT_AURA", "raid1")
        tick(0.05)
        assert(draws == afterNew + 2, "new stacks are drawn")
        RF.Apply()
        tick(0.05)
        assert(draws == afterNew + 3, "new settings draw again")
        for i, aura in ipairs(list) do if aura == shield then table.remove(list, i) end end
        fire("UNIT_AURA", "raid1")
        tick(0.05)
        assert(draws == afterNew + 4, "a removed aura is drawn")
        -- the same player under another token (the tokens shift when someone leaves): no new walk. The mock
        -- GUID follows the token, so the old token is planted on the button with the same member.
        RF.PerfBegin()
        d.unit = "raid9"
        d.unitDirty = true
        RF.MarkDirty()
        tick(0.05)
        assert(d.unit == "raid1" and walkCount() == 0 and draws == afterNew + 4,
            "same member, new token: nothing read again")
        RF.PerfEnd()
        RF.DrawAuras = realDraw
    end

    -- 2026-12-02: the raid settings are read without running the profile builders again
    do
        local runs, realPart = 0, Suite.Part
        Suite.Part = function(...) runs = runs + 1 return realPart(...) end
        local first = RF.Settings()
        for _ = 1, 10 do assert(RF.Settings() == first, "the same table") end
        assert(runs == 0, "no builder run while the profile stays")
        RF.Apply()
        assert(runs == 1, "RF.Apply fills the part once")
        Suite.Part = realPart
    end

    -- 2026-12-02: the hooks on the client's aura updates fade only new client icons
    do
        local hadClient = _G.CompactUnitFrame_UpdateBuffs
        if not hadClient then _G.CompactUnitFrame_UpdateBuffs = function() end end
        RF.Rehook()
        frame.buffFrames = { CreateFrame("Frame", nil, frame) }
        RF.Restyle(d)
        assert(frame.buffFrames[1].alpha == 0, "client icon faded")
        local fades = 0
        local realFade = frame.buffFrames[1].SetAlpha
        frame.buffFrames[1].SetAlpha = function(self, a) fades = fades + 1 return realFade(self, a) end
        CompactUnitFrame_UpdateBuffs(frame)
        CompactUnitFrame_UpdateBuffs(frame)
        assert(fades == 0, "no new client icon: nothing is touched")
        frame.buffFrames[2] = CreateFrame("Frame", nil, frame)
        CompactUnitFrame_UpdateBuffs(frame)
        assert(frame.buffFrames[2].alpha == 0 and fades == 0, "only the new client icon is faded")
        frame.buffFrames[1].SetAlpha = realFade
        if not hadClient then _G.CompactUnitFrame_UpdateBuffs = nil end
        frame.buffFrames = nil
    end

    -- an icon is not re-anchored when nothing moved
    fire("UNIT_AURA", "raid1")
    tick(0.05)
    local icon = d.debuffs[1] or d.buffs[1]
    if icon then
        local anchored = 0
        local realClear = icon.ClearAllPoints
        icon.ClearAllPoints = function(self) anchored = anchored + 1 return realClear(self) end
        fire("UNIT_AURA", "raid1")
        tick(0.05)
        assert(anchored == 0, "same aura, same place: no new anchors")
        icon.ClearAllPoints = realClear
    end

    -- drinking comes from the same walk over the auras (no second scan)
    local drink = { name = "Drink", icon = "drink", duration = 30, expiration = now + 20, id = 430 }
    table.insert(auras.raid1.HELPFUL, drink)
    local realBuff, buffScans = UnitBuff, 0
    UnitBuff = function(...) buffScans = buffScans + 1 return realBuff(...) end
    fire("UNIT_AURA", "raid1")
    tick(0.05)
    assert(d.drinking and d.drink.shown and buffScans == 0, "drinking seen in the aura walk")
    UnitBuff = realBuff
    for i, aura in ipairs(auras.raid1.HELPFUL) do if aura == drink then table.remove(auras.raid1.HELPFUL, i) end end
    fire("UNIT_AURA", "raid1")
    tick(0.05)
    assert(not d.drinking and not d.drink.shown, "and gone with the buff")

    -- mana events only for the "Пьёт 42%" label
    local raidCfg = RF.Settings()
    raidCfg.rfDrinkStyle = "text"
    RF.Apply()
    assert(not (RF.events.events or {}).UNIT_MANA and not (events.UNIT_MANA and events.UNIT_MANA[RF.events]),
        "no mana events for the plain label")
    raidCfg.rfDrinkStyle = "mana"
    RF.Apply()
    assert(events.UNIT_MANA and events.UNIT_MANA[RF.events], "mana events for the percent label")
    raidCfg.rfDrinkStyle = "text"
    RF.Apply()

    -- the unit lookup by name is rebuilt only after a roster or name change
    local realName, asked = UnitName, 0
    UnitName = function(unit)
        asked = asked + 1
        if unit == "raid1" then return "Alpha" end
        if unit == "raid2" then return "Beta" end
        return realName(unit)
    end
    frame.name = frame:CreateFontString()
    frame.name:SetText("Beta")
    RF.MarkNamesStale()
    assert(RF.UnitOf(frame) == "raid2", "found by the name on the button")
    asked = 0
    for _ = 1, 10 do RF.UnitOf(frame) end
    assert(asked <= 30, "later lookups do not walk the whole raid")
    UnitName = realName
    frame.name = nil

    -- /fuiraid perf: measures, then prints and keeps the report
    assert(RF.PerfBegin(), "perf starts")
    fire("UNIT_AURA", "raid1")
    fire("UNIT_HEALTH", "raid1")
    tick(0.05)
    tick(0.6)
    local lines = RF.PerfEnd()
    local text = table.concat(lines, " | ")
    assert(text:find("raid frames perf") and text:find("auras") and text:find("UNIT_AURA"),
        "the report names the parts and the events")
    assert(not text:find("UNIT_HEALTH"), "health events are not listened to any more")
    assert(not RF.perf.on, "stopped")
    SlashCmdList.FOREVERUIRAID("perf")
    assert(RF.perf.on, "the command starts a measurement")
    SlashCmdList.FOREVERUIRAID("perf")
    assert(not RF.perf.on and type(ui.Settings().raidPerf) == "table", "and the second call prints and saves it")
    frame:Hide()
end

---------------------------------------------------------------------------------------------------
-- Party frames at login: client code defined late, frames generated after login, the client setup
-- putting its own texture back, and a reset nobody hooks (restored by the sweep)
---------------------------------------------------------------------------------------------------
do
    local CLIENT_BAR = "Interface\\RaidFrame\\Raid-Bar-Hp-Fill"
    local raid = Suite.Part("raid")
    raid.rfEnabled = true
    assert(not RF.hookedGlobals.DefaultCompactUnitFrameSetup, "the mock client has no setup function at login")
    function DefaultCompactUnitFrameSetup(frame) frame.healthBar:SetStatusBarTexture(CLIENT_BAR) end
    function CompactUnitFrame_SetUpFrame(frame, func) func(frame) end
    fire("ADDON_LOADED", "Blizzard_CompactRaidFrames")
    assert(RF.hookedGlobals.DefaultCompactUnitFrameSetup and RF.hookedGlobals.CompactUnitFrame_SetUpFrame,
        "client functions defined after login are hooked")
    fire("PLAYER_ENTERING_WORLD")
    local party = CompactPartyFrame or CreateFrame("Frame", "CompactPartyFrame", UIParent)
    local partyWasShown = party.shown
    party.shown = true
    local function decoOf(frame)
        local found
        RF.EachFrame(function(f, d) if f == frame then found = d end end)
        return found
    end
    local function newMember(name)
        local member = CreateFrame("Button", name, party)
        member.healthBar = CreateFrame("StatusBar", nil, member)
        member.healthBar.width, member.healthBar.height = 70, 30
        member.attributes.unit = "player"
        return member
    end
    local member = newMember("ForeverTestPartyMember1")
    CompactUnitFrame_SetUpFrame(member, DefaultCompactUnitFrameSetup)
    local styled = member.healthBar.barTexture
    assert(decoOf(member) and styled and styled ~= CLIENT_BAR, "a party frame generated after login is styled")
    -- the client frame profile loads later and runs the setup again on the decorated frame
    CompactUnitFrame_SetUpFrame(member, DefaultCompactUnitFrameSetup)
    assert(member.healthBar.barTexture == styled, "the client setup does not leave its own texture")
    -- a relayout of the client runs the setup on every button: only what it undid is styled again
    do
        local d = decoOf(member)
        local backdrops, realBackdrop = 0, d.hoverEdge.SetBackdrop
        d.hoverEdge.SetBackdrop = function(self, ...) backdrops = backdrops + 1 return realBackdrop(self, ...) end
        tick(0.05)
        assert(d.unit == "player" and not d.unitDirty, "the member is read")
        CompactUnitFrame_SetUpFrame(member, DefaultCompactUnitFrameSetup)
        assert(backdrops == 0 and member.healthBar.barTexture == styled, "no backdrop, the texture comes back")
        assert(not d.unitDirty, "the same member: not read again")
        RF.Apply()
        assert(backdrops == 1, "changed settings style the whole button")
        CompactUnitFrame_SetUpFrame(member, DefaultCompactUnitFrameSetup)
        assert(backdrops == 1, "and the next setup is cheap again")
        d.hoverEdge.SetBackdrop = realBackdrop
    end
    DefaultCompactUnitFrameSetup(member)
    assert(member.healthBar.barTexture == styled, "nor does the setup function alone")
    -- a reset through a path that is not hooked: the half-second sweep restyles
    member.healthBar:SetStatusBarTexture(CLIENT_BAR)
    tick(0.6)
    assert(member.healthBar.barTexture == styled, "the sweep puts the ForeverUI texture back")
    -- entering the world in combat: the frame is styled once combat ends
    combat = true
    local late = newMember("ForeverTestPartyMember2")
    CompactUnitFrame_SetUpFrame(late, DefaultCompactUnitFrameSetup)
    assert(not decoOf(late) and late.healthBar.barTexture == CLIENT_BAR, "nothing is decorated in combat")
    combat = false
    fire("PLAYER_REGEN_ENABLED")
    assert(decoOf(late) and late.healthBar.barTexture == styled, "decorated and styled after combat")
    -- the ForeverUI style off: the sweep leaves the client texture alone
    raid.rfEnabled = false
    RF.Apply()
    member.healthBar:SetStatusBarTexture(CLIENT_BAR)
    tick(0.6)
    assert(member.healthBar.barTexture == CLIENT_BAR, "no restyle while the style is off")
    raid.rfEnabled = true
    RF.Apply()
    for _, frame in ipairs({ member, late }) do frame.shown = false end
    party.shown = partyWasShown
end

---------------------------------------------------------------------------------------------------
-- Roles: nothing is worked out by the addon, and the raid frames no longer draw roles of their own
---------------------------------------------------------------------------------------------------
do
    assert(Suite.GroupRole == nil and Suite.Roles == nil, "no role recognition")
    local printed = {}
    local realPrint = ui.Print
    ui.Print = function(text) printed[#printed + 1] = text end
    SlashCmdList.FOREVERUIRAID("roles")
    ui.Print = realPrint
    assert(not table.concat(printed, " | "):find("Roles:"), "no role diagnostics any more")
end

---------------------------------------------------------------------------------------------------
-- Combat queue: spread over frames after ui.QUEUE_BUDGET ms of work, waits again if combat comes back
---------------------------------------------------------------------------------------------------
do
    local ran, flushed = {}, 0
    ui.RegisterCallback("CombatQueueFlushed", function() flushed = flushed + 1 end, "TestQueueFlushed")
    combat = true
    ui.RunOutOfCombat("testSlow", function() ran[#ran + 1] = "slow" now = now + 0.01 end)  -- 10 ms of work
    ui.RunOutOfCombat("testA", function() ran[#ran + 1] = "a" end)
    ui.RunOutOfCombat("testB", function() ran[#ran + 1] = "b" end)
    combat = false
    fire("PLAYER_REGEN_ENABLED")
    assert(#ran == 1 and ran[1] == "slow" and ui.HasCombatQueue() and flushed == 0, "the rest waits for the next frame")
    tick(0.01)
    assert(#ran == 3 and ran[2] == "a" and ran[3] == "b" and not ui.HasCombatQueue() and flushed == 1,
        "in order on the next frame, then flushed")
    -- combat comes back while the queue is spread: the rest waits for its end
    ran = {}
    combat = true
    ui.RunOutOfCombat("testSlow", function() ran[#ran + 1] = "slow" now = now + 0.01 end)
    ui.RunOutOfCombat("testA", function() ran[#ran + 1] = "a" end)
    combat = false
    fire("PLAYER_REGEN_ENABLED")
    combat = true
    tick(0.01)
    assert(#ran == 1 and ui.HasCombatQueue(), "nothing runs in combat")
    combat = false
    fire("PLAYER_REGEN_ENABLED")
    assert(#ran == 2 and ran[2] == "a" and not ui.HasCombatQueue(), "after combat")
    -- a token still queued is replaced by a run out of combat
    ran = {}
    combat = true
    ui.RunOutOfCombat("testSlow", function() ran[#ran + 1] = "slow" now = now + 0.01 end)
    ui.RunOutOfCombat("testA", function() ran[#ran + 1] = "old a" end)
    combat = false
    fire("PLAYER_REGEN_ENABLED")
    ui.RunOutOfCombat("testA", function() ran[#ran + 1] = "new a" end)
    tick(0.01)
    assert(#ran == 2 and ran[2] == "new a" and not ui.HasCombatQueue(), "the queued old run is dropped")
end

---------------------------------------------------------------------------------------------------
-- Raid layout snapshots are capped; /fui cleanup removes the diagnostic dumps
---------------------------------------------------------------------------------------------------
do
    local seen = {}
    for i = 1, 70 do seen["k" .. i] = { at = i, cells = {} } end
    seen.old = { cells = {} }   -- saved before the time stamp: the oldest
    assert(RF.TrimSeenLayouts(seen, 60) == 11, "eleven over the limit")
    local left = 0
    for _ in pairs(seen) do left = left + 1 end
    assert(left == 60 and not seen.old and not seen.k10 and seen.k11 and seen.k70, "the oldest go first")
    assert(RF.TrimSeenLayouts(seen, 60) == 0, "nothing more")
    local db = ui.Settings()
    db.frameDumps = { CharacterFrame = { "a" }, MailFrame = { "b" } }
    db.frameDump = { "c" }
    db.raidDumps = { party = {} }
    db.rfSeenLayouts = seen
    local printed
    local realPrint = ui.Print
    ui.Print = function(text) printed = text end
    SlashCmdList.FOREVERUI("cleanup")
    ui.Print = realPrint
    assert(db.frameDumps == nil and db.frameDump == nil and db.raidDumps == nil, "the dumps are gone")
    assert(printed and printed:find("3 window dumps") and printed:find("1 raid dumps") and not printed:find("[\128-\255]"),
        "the counts, in ASCII")
    db.rfSeenLayouts = nil
end

-- 2026-12-02: Cooldown Manager and click-casting read their settings on hot paths without the profile builders
do
    local runs, realPart = 0, Suite.Part
    Suite.Part = function(...) runs = runs + 1 return realPart(...) end
    local wasCombat = combat
    combat = false
    -- the client runs OnUpdate only on shown frames (the options page has hidden helpers that read in full)
    local function tickShown(seconds)
        now = now + seconds
        for _, object in ipairs(objects) do
            local update = object.scripts and object.scripts.OnUpdate
            if update and object:IsVisible() then update(object, seconds) end
        end
    end
    -- Cooldown Manager: redraw and combat log
    local cdmDb = CDM.Data()
    runs = 0
    for _ = 1, 10 do assert(CDM.Live() == cdmDb, "the same cdm table") end
    fire("COMBAT_LOG_EVENT_UNFILTERED", now, "SPELL_DAMAGE", UnitGUID("player"), "me", 0, "x", "x", 0, 12345, "Smite")
    fire("SPELL_UPDATE_COOLDOWN")
    tickShown(0.06)
    assert(runs == 0, "redraw and combat log run no builder")
    -- an edit: the redraw after CDM.Refresh reads in full once, and the builder repairs the edit
    local first = CDM.Groups()[1]
    first.size = nil
    runs = 0
    CDM.Refresh()
    tickShown(0.06)
    assert(first.size == 36 and runs == 1, "one full read after an edit")
    -- click-casting: hover, combat and roster events
    local clicks = CC.Data()
    local show = clicks.hints.show
    clicks.hints.show = "hover"
    runs = 0
    for _ = 1, 5 do CC.SetHovered(true) CC.SetHovered(false) end
    fire("PLAYER_REGEN_DISABLED")
    fire("PLAYER_REGEN_ENABLED")
    fire("RAID_ROSTER_UPDATE")
    tickShown(0.05)
    assert(CC.Live() == clicks and runs == 0, "hover, combat and roster events run no builder")
    -- CC.Apply reads in full: a key captured in the Russian layout is stored by its English name
    local list = CC.List()
    list[#list + 1] = { key = "Й", mods = "alt-ctrl-", action = "spell", value = "Renew" }
    CC.Apply()
    assert(list[#list].key == "Q", "CC.Apply runs the builder")
    table.remove(list)
    CC.Apply()
    clicks.hints.show = show
    -- another profile: its own tables at once
    assert(Suite.NewProfile("Live reads", Suite.ActiveProfileName()) and Suite.SetProfile("Live reads"))
    assert(CDM.Live() == Suite.Profile().cdm and CDM.Live() ~= cdmDb, "the cdm table of the new profile")
    assert(CC.Live() == Suite.Profile().clicks and CC.Live() ~= clicks, "the clicks table of the new profile")
    Suite.SetProfile(Suite.DEFAULT_PROFILE)
    assert(Suite.DeleteProfile("Live reads") and CDM.Live() == cdmDb and CC.Live() == clicks, "and back")
    Suite.Part = realPart
    combat = wasCombat
end

-- Party/raid overlap guard, AFK indicator, and ready check fixes (2026-12-05).
do
    local raidSettings = Suite.Part("raid")
    local container = CompactRaidFrameContainer
    local party = CompactPartyFrame
    local savedRaidNum, savedPartyNum = GetNumRaidMembers, GetNumPartyMembers
    local savedUnitIsAFK, savedUnitIsConnected = UnitIsAFK, UnitIsConnected
    local savedReadyStatus = GetReadyCheckStatus
    local inRaidN, inPartyN = 0, 0
    GetNumRaidMembers = function() return inRaidN end
    GetNumPartyMembers = function() return inPartyN end

    -- 1. Entering a raid hides CompactPartyFrame even with rfPartyShow = "always" or "client", and fades in combat.
    raidSettings.rfPartyShow, raidSettings.rfRaidShow = "always", "client"
    inRaidN, inPartyN = 0, 4
    RF.ApplyVisibility()
    assert(party:IsShown(), "party frame shown in party with always")
    inRaidN, inPartyN = 10, 0
    RF.ApplyVisibility()
    assert(not party:IsShown(), "party frame hidden when entering raid (always)")
    party:Show()
    assert(not party:IsShown(), "OnShow guard keeps party frame hidden in raid")
    raidSettings.rfPartyShow = "client"
    RF.ApplyVisibility()
    assert(not party:IsShown(), "party frame stays hidden in raid with client")
    inRaidN, inPartyN = 0, 0
    RF.ApplyVisibility()
    assert(not party:IsShown(), "solo with client does not restore stale forced party frame")

    -- Combat raid join: fades CompactPartyFrame to alpha 0, then hides and restores alpha after combat.
    inRaidN, inPartyN = 0, 4
    raidSettings.rfPartyShow = "always"
    RF.ApplyVisibility()
    assert(party:IsShown() and (party:GetAlpha() or 1) == 1)
    combat = true
    inRaidN, inPartyN = 10, 0
    RF.GuardPartyInRaid()
    assert(party:GetAlpha() == 0, "combat raid join fades party frame to 0")
    combat = false
    fire("PLAYER_REGEN_ENABLED")
    assert(not party:IsShown() and party:GetAlpha() == 1, "post-combat hides party frame and restores alpha")
    raidSettings.rfPartyShow = "client"
    inRaidN, inPartyN = 0, 0
    RF.ApplyVisibility()

    -- 2. AFK indicator: PLAYER_FLAGS_CHANGED, offline/pet suppression, settings, preview.
    local afkUnits = {}
    UnitIsAFK = function(u) return afkUnits[u] == true end
    local d1
    RF.EachFrame(function(f, deco) if f == CompactRaidFrame1 then d1 = deco end end)
    assert(d1 and d1.unit, "CompactRaidFrame1 decorated")
    CompactRaidFrame1:Show()
    d1.unitDirty = true
    RF.MarkDirty()
    tick(0.05)
    afkUnits[d1.unit] = true
    fire("PLAYER_FLAGS_CHANGED", d1.unit)
    tick(0.05)
    assert(d1.afk:IsShown() and d1.afkText:GetText() == "АФК", "AFK label shown on PLAYER_FLAGS_CHANGED")
    UnitIsConnected = function(u) return u ~= d1.unit end
    fire("UNIT_FLAGS", d1.unit)
    tick(0.05)
    assert(not d1.afk:IsShown(), "AFK hidden when offline")
    UnitIsConnected = savedUnitIsConnected
    fire("UNIT_FLAGS", d1.unit)
    tick(0.05)
    assert(d1.afk:IsShown(), "AFK back when online")
    raidSettings.rfAfk = false
    RF.Apply()
    tick(0.05)
    assert(not d1.afk:IsShown(), "rfAfk=false hides AFK")
    raidSettings.rfAfk = true
    RF.Apply()
    tick(0.05)
    assert(d1.afk:IsShown(), "rfAfk=true restores AFK")
    afkUnits[d1.unit] = false
    fire("PLAYER_FLAGS_CHANGED", d1.unit)
    tick(0.05)
    assert(not d1.afk:IsShown(), "AFK hidden when back")
    assert(RF.AfkText(d1.unit, raidSettings, true) == nil, "pets never get AFK")
    local afkPreview = RF.BuildPreview(UIParent, 120, 48, "dps", { afk = true })
    assert(afkPreview.deco.afk:IsShown() and afkPreview.deco.afkText:GetText() == "АФК", "AFK shown in preview")

    -- 3. Ready check fixes: nil status fallback on READY_CHECK, isReady=0 (not ready), zero-alpha client icon.
    inRaidN, inPartyN = 10, 0
    container:Show()
    local savedUnitName = UnitName
    UnitName = function(u) return u == "raid1" and "Member1" or (u == "raid2" and "Member2" or savedUnitName(u)) end
    local d2
    RF.EachFrame(function(f, deco) if deco.unit == "raid2" and f:IsVisible() then d2 = deco end end)
    if not d2 then RF.EachFrame(function(f, deco) if deco.unit == "raid2" then d2 = deco end end) end
    if d2 then
        d2.frame:Show()
        d2.unitDirty = true
        RF.MarkDirty()
        tick(0.05)
    end
    GetReadyCheckStatus = function() return nil end
    fire("READY_CHECK", "Member1", 30)
    tick(0.05)
    assert(d1.ready:IsShown() and d1.ready:GetTexture() == RF.ReadyTexture("ready"),
        "initiator gets ready even when GetReadyCheckStatus returns nil")
    if d2 then
        assert(d2.ready:IsShown() and d2.ready:GetTexture() == RF.ReadyTexture("waiting"),
            "other connected members get waiting when GetReadyCheckStatus returns nil")
        fire("READY_CHECK_CONFIRM", "raid2", 0)
        tick(0.05)
        assert(d2.ready:GetTexture() == RF.ReadyTexture("notready"),
            "isReady=0 in 3.3.5a means notready, not ready")
    end
    -- Client ready icon on readyCheckIcon / readyCheckStatus / ignoreParentAlpha.readyCheckIcon is suppressed to alpha 0.
    local zeroClient = CompactRaidFrame1:CreateTexture()
    zeroClient:Show()
    zeroClient:SetAlpha(0)
    CompactRaidFrame1.readyCheckIcon = zeroClient
    RF.MarkReady()
    tick(0.05)
    assert(d1.ready:IsShown() and zeroClient:GetAlpha() == 0,
        "client readyCheckIcon is suppressed and ForeverUI ready icon stays shown")
    CompactRaidFrame1.readyCheckIcon = nil
    CompactRaidFrame1.foreverClientReady = nil

    local statusIcon = CompactRaidFrame1:CreateTexture()
    statusIcon:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
    statusIcon:Show()
    CompactRaidFrame1.readyCheckStatus = statusIcon
    RF.MarkReady()
    tick(0.05)
    assert(RF.ClientBadge(CompactRaidFrame1, "ready") == statusIcon and not RF.readyCheck.client
        and d1.ready:IsShown() and statusIcon:GetAlpha() == 0,
        "readyCheckStatus is suppressed to alpha 0 while ForeverUI draws its own icon")
    CompactRaidFrame1.readyCheckStatus = nil
    CompactRaidFrame1.foreverClientReady = nil
    statusIcon:SetTexture(nil)
    statusIcon:Hide()
    fire("READY_CHECK_FINISHED")
    tick(RF.ReadyStay() + 0.5)
    tick(0.05)

    -- Unnamed child texture showing ReadyCheck-Ready is detected by RF.FindClientReady and suppressed to alpha 0.
    local childHolder = CreateFrame("Frame", nil, CompactRaidFrame1)
    local childReady = childHolder:CreateTexture()
    childReady:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
    childReady:Show()
    childHolder.GetRegions = function() return childReady end
    fire("READY_CHECK", "Member1", 30)
    tick(0.05)
    tick(0.05)
    assert(RF.FindClientReady(CompactRaidFrame1) == childReady and not RF.readyCheck.client
        and d1.ready:IsShown() and childReady:GetAlpha() == 0,
        "unnamed child ReadyCheck texture is suppressed to alpha 0 while ForeverUI draws")
    childReady:Hide()
    CompactRaidFrame1.foreverClientReady = nil
    fire("READY_CHECK_FINISHED")
    tick(RF.ReadyStay() + 0.5)
    tick(0.05)

    -- Regression 1: READY_CHECK_CONFIRM with isReady=nil and GetReadyCheckStatus="waiting" stays "waiting".
    local rcStatus = {}
    GetReadyCheckStatus = function(u) return rcStatus[u] end
    rcStatus = { raid1 = "ready", raid2 = "waiting" }
    fire("READY_CHECK", "Member1", 30)
    tick(0.05)
    fire("READY_CHECK_CONFIRM", "raid2", nil)
    tick(0.05)
    if d2 then
        assert(d2.ready:GetTexture() == RF.ReadyTexture("waiting"),
            "READY_CHECK_CONFIRM with isReady=nil does not turn waiting into notready")
    end

    -- Regression 2: READY_CHECK_CONFIRM with numeric id (3.3.5a format) and nil GetReadyCheckStatus uses isReady 1/0.
    rcStatus = {}
    fire("READY_CHECK_CONFIRM", 2, 1)
    tick(0.05)
    if d2 then
        assert(d2.ready:GetTexture() == RF.ReadyTexture("ready"),
            "numeric id with isReady=1 sets ready")
    end
    fire("READY_CHECK_CONFIRM", 2, 0)
    tick(0.05)
    if d2 then
        assert(d2.ready:GetTexture() == RF.ReadyTexture("notready"),
            "numeric id with isReady=0 sets notready")
    end

    -- Regression 3: READY_CHECK_FINISHED reads last-moment "ready" from GetReadyCheckStatus before turning waiting -> notready.
    rcStatus = { raid1 = "ready", raid2 = "waiting" }
    fire("READY_CHECK", "Member1", 30)
    tick(0.05)
    rcStatus.raid2 = "ready"
    fire("READY_CHECK_FINISHED")
    tick(0.05)
    if d2 then
        assert(d2.ready:GetTexture() == RF.ReadyTexture("ready"),
            "READY_CHECK_FINISHED captures last-moment ready status before converting waiting")
    end
    rcStatus = {}
    tick(RF.ReadyStay() + 0.5)
    tick(0.05)

    -- Regression 4: 5-man party check with numeric READY_CHECK_CONFIRM + Nozdor ignoreParentAlpha.readyCheckIcon showing NotReady.
    inRaidN, inPartyN = 0, 4
    local nozdorIcon = CreateFrame("Frame", nil, CompactRaidFrame1):CreateTexture()
    nozdorIcon:SetTexture("Interface\\RaidFrame\\ReadyCheck-NotReady")
    nozdorIcon:Show()
    CompactRaidFrame1.ignoreParentAlpha = { readyCheckIcon = nozdorIcon }
    rcStatus = { raid1 = "ready", raid2 = "waiting" }
    fire("READY_CHECK", "Member1", 30)
    tick(0.05)
    rcStatus.raid2 = "ready"
    fire("READY_CHECK_CONFIRM", 1)
    fire("READY_CHECK_CONFIRM", 2)
    tick(0.05)
    assert(d1.ready:IsShown() and d1.ready:GetTexture() == RF.ReadyTexture("ready"),
        "member 1 shows ready during check")
    if d2 then
        assert(d2.ready:IsShown() and d2.ready:GetTexture() == RF.ReadyTexture("ready"),
            "member 2 shows ready after numeric READY_CHECK_CONFIRM")
    end
    assert(nozdorIcon:GetAlpha() == 0 and RF.DescribeBadges():find("ignoreParentAlpha%.readyCheckIcon"),
        "Nozdor ignoreParentAlpha.readyCheckIcon is suppressed and reported")
    rcStatus = {}
    fire("READY_CHECK_FINISHED")
    tick(0.05)
    assert(d1.ready:IsShown() and d1.ready:GetTexture() == RF.ReadyTexture("ready"),
        "member 1 stays ready after READY_CHECK_FINISHED")
    if d2 then
        assert(d2.ready:IsShown() and d2.ready:GetTexture() == RF.ReadyTexture("ready"),
            "member 2 stays ready after READY_CHECK_FINISHED even when client icon was NotReady")
    end
    CompactRaidFrame1.ignoreParentAlpha = nil
    CompactRaidFrame1.foreverClientReady = nil
    tick(RF.ReadyStay() + 0.5)
    tick(0.05)

    -- Regression 5: Non-leader in party and non-leader/non-assistant in raid do not get fake "?" or red crosses.
    local savedPartyLeader, savedPartyLeaderIdx = IsPartyLeader, GetPartyLeaderIndex
    local savedRaidLeader, savedRaidOfficer = IsRaidLeader, IsRaidOfficer

    inRaidN, inPartyN = 0, 4
    GetPartyLeaderIndex = function() return 1 end
    IsPartyLeader = function() return nil end
    CompactRaidFrame1.ignoreParentAlpha = { readyCheckIcon = nozdorIcon }
    nozdorIcon:SetTexture("Interface\\RaidFrame\\ReadyCheck-NotReady")
    nozdorIcon:Show()
    rcStatus = { raid1 = "ready", raid2 = "waiting" }
    fire("READY_CHECK", "Member1", 30)
    tick(0.05)
    assert(not d1.ready:IsShown() and (not d2 or not d2.ready:IsShown()) and nozdorIcon:GetAlpha() == 0,
        "non-leader party member shows no fake ready/waiting icons and suppresses client icon")
    rcStatus = {}
    fire("READY_CHECK_FINISHED")
    tick(0.05)
    assert(not d1.ready:IsShown() and (not d2 or not d2.ready:IsShown()) and nozdorIcon:GetAlpha() == 0,
        "non-leader party member shows no fake red crosses after READY_CHECK_FINISHED")

    -- If READY_CHECK_CONFIRM does arrive for a non-leader, confirmed ready is shown without turning others into NotReady.
    rcStatus = { raid1 = "ready", raid2 = "waiting" }
    fire("READY_CHECK", "Member1", 30)
    tick(0.05)
    rcStatus.raid1 = "ready"
    fire("READY_CHECK_CONFIRM", 1, 1)
    tick(0.05)
    assert(d1.ready:IsShown() and d1.ready:GetTexture() == RF.ReadyTexture("ready")
        and (not d2 or not d2.ready:IsShown()),
        "non-leader shows confirmed ready without fake waiting on others")
    rcStatus = {}
    fire("READY_CHECK_FINISHED")
    tick(0.05)
    assert(d1.ready:IsShown() and d1.ready:GetTexture() == RF.ReadyTexture("ready")
        and (not d2 or not d2.ready:IsShown()),
        "non-leader keeps confirmed ready and never turns unconfirmed teammates into NotReady")
    tick(RF.ReadyStay() + 0.5)
    tick(0.05)

    -- Non-leader/non-assistant in raid gets no fake icons; raid assistant does see full check.
    inRaidN, inPartyN = 10, 0
    IsRaidLeader = function() return nil end
    IsRaidOfficer = function() return nil end
    rcStatus = { raid1 = "ready", raid2 = "waiting" }
    fire("READY_CHECK", "Member1", 30)
    tick(0.05)
    assert(not d1.ready:IsShown() and (not d2 or not d2.ready:IsShown()),
        "non-leader/non-assistant in raid shows no fake waiting icons")
    rcStatus = {}
    fire("READY_CHECK_FINISHED")
    tick(0.05)
    assert(not d1.ready:IsShown() and (not d2 or not d2.ready:IsShown()),
        "non-leader/non-assistant in raid shows no fake red crosses after READY_CHECK_FINISHED")

    IsRaidOfficer = function() return 1 end
    rcStatus = { raid1 = "ready", raid2 = "waiting" }
    fire("READY_CHECK", "Member1", 30)
    tick(0.05)
    assert(d1.ready:IsShown() and d1.ready:GetTexture() == RF.ReadyTexture("ready")
        and (not d2 or (d2.ready:IsShown() and d2.ready:GetTexture() == RF.ReadyTexture("waiting"))),
        "raid assistant sees ready and waiting icons")
    rcStatus.raid2 = "ready"
    fire("READY_CHECK_CONFIRM", 2, 1)
    tick(0.05)
    if d2 then
        assert(d2.ready:GetTexture() == RF.ReadyTexture("ready"), "raid assistant sees confirmed ready")
    end
    rcStatus = {}
    fire("READY_CHECK_FINISHED")
    tick(RF.ReadyStay() + 0.5)
    tick(0.05)

    CompactRaidFrame1.ignoreParentAlpha = nil
    CompactRaidFrame1.foreverClientReady = nil
    IsPartyLeader, GetPartyLeaderIndex = savedPartyLeader, savedPartyLeaderIdx
    IsRaidLeader, IsRaidOfficer = savedRaidLeader, savedRaidOfficer

    GetNumRaidMembers, GetNumPartyMembers = savedRaidNum, savedPartyNum
    UnitName, UnitIsAFK, UnitIsConnected = savedUnitName, savedUnitIsAFK, savedUnitIsConnected
    GetReadyCheckStatus = savedReadyStatus
end

print(("Suite OK:serializer, export strings, profiles and spec switch, cooldown engine (GCD, buffs, reminders, ICD, "
    .. "alerts, load conditions), click-cast plan and combat queue, raid decoration (debuff order, indicators, visibility), "
    .. "option pages, late party frames at login, action bar key binding, options window resizing, raid anchor left edge and drag handle, groups per line, sample frames, power bar (lighter and custom colour, own height and gap out of combat, divider, background, client relayout), removed parts gone (role icon, sort, threat, range, dispel, exclusions, per type settings, heals, health text and colour, shield, pets block, name, target), group type profiles, roster bursts, aura spacing, aura budget per frame, visibility undone once per burst, cheap restyle on client relayout, click-cast release only of entered buttons, combat queue over frames, layout snapshot cap and /fui cleanup, drinking from the aura walk, leader and ready check badges, unchanged aura walks not drawn, raid, cooldown and click-cast settings without profile builders, client aura hooks only on new icons, unit lookup, /fuiraid perf; %d frames"):format(#objects))
