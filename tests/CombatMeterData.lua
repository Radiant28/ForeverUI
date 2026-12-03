-- Damage, healing, DPS and HPS of the meter on the real CombatMeterData.lua with a mock 3.3.5a combat log:
-- argument order, crits, periodic damage, overheal, overkill, pets, totems, guardians, friendly fire,
-- the player's death while the group fights on, segments and the overall time.
-- Conventions as in Skada (user's choice 2026-12-02): overkill counts as damage, DPS/HPS divide by the
-- player's active time (gaps between their events, each at most 3.5 s), not by the fight time.
local now = 0
local scripts = {}
local inCombat = {}
local guids = { player = "P", party1 = "H", party2 = "S", partypet1 = "HP" }
local names = { P = "Me", H = "Hunt", S = "Sham" }
local classes = { P = "MAGE", H = "HUNTER", S = "SHAMAN" }

wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
GetTime = function() return now end
UnitGUID = function(unit) return guids[unit] end
UnitName = function(unit) return guids[unit] and names[guids[unit]] or nil end
UnitClass = function(unit)
    local class = guids[unit] and classes[guids[unit]]
    return class, class
end
GetNumRaidMembers = function() return 0 end
GetNumPartyMembers = function() return 2 end
UnitAffectingCombat = function(unit) return inCombat[unit] or false end
local dead = false
UnitIsDeadOrGhost = function(unit) return unit == "player" and dead end
GetPlayerInfoByGUID = function() return nil end
CreateFrame = function()
    return { RegisterEvent = function() end, SetScript = function(_, event, fn) scripts[event] = fn end }
end

local ui = { russian = false }
assert(loadfile("CombatMeterData.lua"))("ForeverUI", ui)
local data = ui.CombatMeterData

local function fire(event, ...) scripts.OnEvent(nil, event, ...) end
local function at(t) now = t; data.Update() end

-- Flags as the 3.3.5a client writes them.
local me = { guid = "P", name = "Me", flags = 0x511 }            -- mine, friendly, player
local hunter = { guid = "H", name = "Hunt", flags = 0x512 }      -- party, friendly, player
local shaman = { guid = "S", name = "Sham", flags = 0x512 }
local hunterPet = { guid = "HP", name = "Wolf", flags = 0x1112 } -- party, friendly, pet
local totem = { guid = "T1", name = "Searing Totem", flags = 0x2112 }
local spirit = { guid = "G1", name = "Spirit Wolf", flags = 0x2112 }
local myGuardian = { guid = "G2", name = "Mirror Image", flags = 0x2111 } -- mine, summoned before a reload
local mob = { guid = "M1", name = "Boss", flags = 0xa48 }        -- outsider, hostile, npc
local mob2 = { guid = "M2", name = "Add", flags = 0xa48 }

-- COMBAT_LOG_EVENT_UNFILTERED in 3.3.5a: timestamp, event, srcGUID, srcName, srcFlags,
-- dstGUID, dstName, dstFlags, then the event's own fields (no hideCaster, no raid flags).
local function log(t, token, src, dst, ...)
    now = t
    fire("COMBAT_LOG_EVENT_UNFILTERED", t, token, src.guid, src.name, src.flags, dst.guid, dst.name, dst.flags, ...)
end
-- spellId, spellName, spellSchool, amount, overkill, school, resisted, blocked, absorbed, critical, glancing, crushing
local function spell(t, token, src, dst, id, name, amount, overkill, crit)
    log(t, token, src, dst, id, name, 4, amount, overkill or 0, 4, nil, nil, nil, crit)
end
-- amount, overkill, school, resisted, blocked, absorbed, critical, glancing, crushing
local function swing(t, src, dst, amount, overkill, crit)
    log(t, "SWING_DAMAGE", src, dst, amount, overkill or 0, 1, nil, nil, nil, crit)
end
-- spellId, spellName, spellSchool, amount, overhealing, absorbed, critical
local function heal(t, token, src, dst, id, name, amount, overheal, crit)
    log(t, token, src, dst, id, name, 2, amount, overheal or 0, 0, crit)
end

local function near(a, b, what)
    if math.abs(a - b) > 1e-6 then error(("%s: expected %s, got %s"):format(what, tostring(b), tostring(a)), 2) end
end
local function total(segment, kind, guid)
    local actor = segment[kind][guid]
    return actor and actor.total or 0
end
local function active(segment, guid)
    local actor = segment[1][guid] or segment[2][guid]
    return data.ActorTime(actor) or 0
end
local function rate(segment, kind, guid)
    return total(segment, kind, guid) / math.max(1, active(segment, guid))
end

now = 50
fire("PLAYER_ENTERING_WORLD")

---------------------------------------------------------------------------------------------------
-- Fight 1: 100..110, everyone alive.
now = 100
inCombat.player, inCombat.party1, inCombat.party2 = true, true, true
fire("PLAYER_REGEN_DISABLED")
swing(101, me, mob, 500)
spell(102, "SPELL_DAMAGE", me, mob, 133, "Fireball", 1200, 0, 1)        -- crit
spell(103, "SPELL_PERIODIC_DAMAGE", me, mob, 12654, "Ignite", 300)
spell(103.5, "SPELL_DAMAGE", me, mob2, 133, "Fireball", 600, 100)       -- 100 of it is overkill, still damage
spell(104, "RANGE_DAMAGE", hunter, mob, 75, "Auto Shot", 800)
swing(104, hunterPet, mob, 200)
log(105, "SPELL_SUMMON", shaman, totem, 3599, "Searing Totem", 4)
spell(106, "SPELL_DAMAGE", totem, mob, 3606, "Searing Bolt", 400)
log(106, "SPELL_SUMMON", shaman, spirit, 51533, "Feral Spirit", 8)
swing(107, spirit, mob, 150)
swing(107, myGuardian, mob, 100)                                         -- no SPELL_SUMMON seen
spell(107, "SPELL_DAMAGE", me, hunter, 2120, "Flamestrike", 999)        -- friendly fire: not counted
swing(107, mob, me, 700)                                                 -- damage taken: not counted
heal(108, "SPELL_HEAL", shaman, me, 331, "Healing Wave", 1000, 300, 1)  -- 300 overheal
heal(108, "SPELL_PERIODIC_HEAL", shaman, hunter, 61295, "Riptide", 200)
heal(108, "SPELL_HEAL", shaman, mob, 331, "Healing Wave", 500)          -- healing an enemy: not counted
log(109, "UNIT_DESTROYED", totem, totem)

-- First seconds: the live time runs from entering combat, the rate never divides by zero.
local live = data.GetSegment(0)
assert(live and not live.ended, "fight 1 is live")
at(109)
near(data.GetDuration(live), 9, "live duration")
near(data.GetLiveDuration(), 9, "live clock")

now = 110
inCombat.player, inCombat.party1, inCombat.party2 = false, false, false
fire("PLAYER_REGEN_ENABLED")
at(110.5)
local fight1 = data.history[1]
assert(fight1 == live and fight1.ended, "fight 1 ended")
near(data.GetDuration(fight1), 10, "fight 1 duration")
-- 500 + 1200 + 300 + 600 (with its overkill) + 100 (own guardian)
near(total(fight1, 1, "P"), 2700, "my damage")
near(total(fight1, 1, "H"), 1000, "hunter damage with the pet")
near(total(fight1, 1, "S"), 550, "shaman damage with the totem and the spirit wolf")
assert(not fight1[1].M1 and not fight1[1].HP and not fight1[1].T1 and not fight1[1].G1, "no own rows for pets")
near(total(fight1, 2, "S"), 900, "shaman healing without overheal")
near(total(fight1, 2, "P"), 0, "nobody else healed")
-- Active time: me 101, 102, 103, 103.5, 107 -> 1 + 1 + 0.5 + 3.5 (the 3.5 s pause cap) = 6 s.
near(active(fight1, "P"), 6, "my active time")
near(rate(fight1, 1, "P"), 450, "my DPS")
-- Hunter and pet both at 104: no time, the rate divides by 1 s.
near(active(fight1, "H"), 0, "hunter active time")
near(rate(fight1, 1, "H"), 1000, "hunter DPS")
-- Shaman: totem 106, spirit wolf 107, heals 108 -> 2 s shared by damage and healing.
near(active(fight1, "S"), 2, "shaman active time")
near(rate(fight1, 1, "S"), 275, "shaman DPS")
near(rate(fight1, 2, "S"), 450, "shaman HPS")
assert(fight1[1].S.activity == fight1[2].S.activity, "one activity for damage and healing")
-- The pet's melee is not mixed into the owner's melee in the tooltip breakdown.
local spells = fight1[1].H.spells
local petSpell, autoShot
for _, s in pairs(spells) do
    if s.name:find("Wolf") then petSpell = s end
    if s.name == "Auto Shot" then autoShot = s end
end
assert(petSpell and petSpell.total == 200 and autoShot and autoShot.total == 800, "pet spells apart from the owner's")
assert(fight1.name == "Boss", "segment named after the first target")

-- Healing after the fight while nobody fights starts no segment.
heal(120, "SPELL_HEAL", shaman, hunter, 331, "Healing Wave", 900)
at(121)
assert(data.GetSegment(0) == fight1, "out of combat healing makes no segment")

---------------------------------------------------------------------------------------------------
-- Fight 2: 200..214, I die at 205, the group fights on.
now = 200
inCombat.player, inCombat.party1, inCombat.party2 = true, true, true
fire("PLAYER_REGEN_DISABLED")
spell(201, "SPELL_DAMAGE", me, mob, 133, "Fireball", 1000)
spell(203, "SPELL_DAMAGE", me, mob, 133, "Fireball", 500)
log(205, "UNIT_DIED", me, me)
inCombat.player, dead = false, true
now = 205
fire("PLAYER_REGEN_ENABLED")
at(205.5)
at(206)
spell(206, "RANGE_DAMAGE", hunter, mob, 75, "Auto Shot", 2000)
at(208)
local fight2 = data.GetSegment(0)
assert(fight2 ~= fight1 and not fight2.ended, "the fight goes on after my death")
near(data.GetDuration(fight2), 8, "live duration while I am dead")
assert(data.GetLiveDuration(), "the clock keeps running while I am dead")
heal(209, "SPELL_HEAL", shaman, hunter, 331, "Healing Wave", 500, 500)  -- all overheal: activity only
spell(210, "RANGE_DAMAGE", hunter, mob, 75, "Auto Shot", 1500)
heal(212, "SPELL_HEAL", shaman, hunter, 331, "Healing Wave", 700)
spell(214, "RANGE_DAMAGE", hunter, mob, 75, "Auto Shot", 500)
at(214.5)
inCombat.party1, inCombat.party2 = false, false
at(215)
at(215.5)
assert(data.history[1] == fight2 and data.history[2] == fight1, "one segment for the whole fight")
near(data.GetDuration(fight2), 14, "fight 2 duration up to the last event")
near(total(fight2, 1, "P"), 1500, "my damage before death")
near(total(fight2, 1, "H"), 4000, "hunter damage")
-- Hunter 206, 210, 214: two 4 s pauses, each counted as 3.5 s.
near(active(fight2, "H"), 7, "hunter active time")
near(rate(fight2, 1, "H"), 4000 / 7, "hunter DPS")
near(total(fight2, 2, "S"), 700, "the full overheal adds no healing")
near(active(fight2, "S"), 3, "a full overheal is activity")
-- The shaman joins at 209 in a fight started at 200: only 209..212 is theirs.
near(data.GetDuration(fight2) - active(fight2, "S"), 11, "late entry is not active time")
near(rate(fight2, 2, "S"), 700 / 3, "shaman HPS")
-- I acted at 201 and 203, then died at 205: the time after death is not mine.
near(active(fight2, "P"), 2, "the dead player's active time stops")
near(rate(fight2, 1, "P"), 750, "my DPS up to my death")

-- Overall: both fights, their summed time.
local overall = data.GetSegment(-1)
near(data.GetDuration(overall), 24, "overall time")
near(total(overall, 1, "P"), 4200, "overall my damage")
-- The pause between the fights is not activity: me 6 + 2, hunter 0 + 7, shaman 2 + 3.
near(active(overall, "P"), 8, "overall my active time")
near(active(overall, "H"), 7, "overall hunter active time")
near(active(overall, "S"), 5, "overall shaman active time")
near(total(overall, 1, "H"), 5000, "overall hunter damage")
near(total(overall, 2, "S"), 1600, "overall shaman healing")

---------------------------------------------------------------------------------------------------
dead = false

-- Chain pull: my fight ends while the hunter is still in combat and pulls the next pack 2 s later.
-- Two fights, not one sum (the hold is only for a dead player).
now = 250
inCombat.player, inCombat.party1 = true, true
fire("PLAYER_REGEN_DISABLED")
spell(251, "SPELL_DAMAGE", me, mob, 133, "Fireball", 400)
spell(255, "SPELL_DAMAGE", me, mob, 133, "Fireball", 400)
now = 256
inCombat.player = false
fire("PLAYER_REGEN_ENABLED")
at(256.5)
local pull1 = data.history[1]
assert(pull1 ~= fight2 and pull1.ended, "my fight ends although the hunter is still in combat")
near(data.GetDuration(pull1), 6, "first pull duration")
spell(258, "RANGE_DAMAGE", hunter, mob2, 75, "Auto Shot", 300)
now = 258.5
inCombat.player = true
fire("PLAYER_REGEN_DISABLED")
spell(259, "SPELL_DAMAGE", me, mob2, 133, "Fireball", 200)
now = 262
inCombat.player, inCombat.party1 = false, false
fire("PLAYER_REGEN_ENABLED")
at(262.5)
local pull2 = data.history[1]
assert(pull2 ~= pull1 and data.history[2] == pull1, "the next pull is a new segment")
near(total(pull1, 1, "P"), 800, "first pull keeps its own damage")
near(total(pull2, 1, "P"), 200, "second pull starts from zero")
near(total(pull2, 1, "H"), 300, "second pull has the hunter's opener")
near(data.GetDuration(pull2), 4, "second pull duration")

-- The group fights while I stand out of combat: healing them starts a segment.
inCombat.party1 = true
heal(300, "SPELL_HEAL", shaman, hunter, 331, "Healing Wave", 400)
local fight3 = data.GetSegment(0)
assert(fight3 ~= fight2 and not fight3.ended, "healing a fighting group starts a segment")
spell(303, "RANGE_DAMAGE", hunter, mob, 75, "Auto Shot", 300)
inCombat.party1 = false
at(303.5)
at(309)
assert(data.history[1] == fight3 and fight3.ended, "segment ends when the group is out of combat")
near(data.GetDuration(fight3), 3, "out of combat segment from first to last event")
near(rate(fight3, 1, "H"), 300, "hunter DPS from a single event")

-- A single event: zero duration, no division by zero.
inCombat.party1 = true
spell(400, "RANGE_DAMAGE", hunter, mob, 75, "Auto Shot", 300)
inCombat.party1 = false
at(406)
near(data.GetDuration(data.history[1]), 0, "single event segment")
near(rate(data.history[1], 1, "H"), 300, "rate of a zero length segment")

-- Reset in combat restarts the clock.
now = 500
inCombat.player = true
fire("PLAYER_REGEN_DISABLED")
now = 505
data.Reset()
swing(506, me, mob, 100)
at(507)
near(data.GetDuration(data.GetSegment(0)), 2, "after a reset")
near(data.GetDuration(data.GetSegment(-1)), 2, "overall after a reset")
assert(#data.history == 0, "history wiped")

print("CombatMeterData: ok")
