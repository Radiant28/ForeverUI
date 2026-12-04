-- Damage, healing, DPS and HPS of the meter on the real CombatMeterData.lua with a mock 3.3.5a combat log:
-- argument order, crits, periodic damage, overheal, overkill, absorbed damage, pets, totems, guardians, friendly fire,
-- the player's death while the group fights on, segments and the overall time.
-- Conventions as in Details (user's choice 2026-12-04): overkill and absorbed parts count, shields are healing,
-- active time runs from a player's first event to the end of the fight and a pause of 10 s or more counts as 1 s
-- (3 s in PvP); damage and healing keep their own time. A fight starts at a group member's first hit on an enemy and
-- joins "overall" when it ends (not short ones in instances); a new raid boss clears "overall".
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
assert(loadfile("CombatMeterAbsorbs.lua"))("ForeverUI", ui)
assert(loadfile("CombatMeterBosses.lua"))("ForeverUI", ui)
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
-- Damage (1) and healing (2) keep their own active time, as in Details.
local function active(segment, guid, kind)
    local actor = segment[kind or 1][guid]
    return data.ActorTime(actor) or 0
end
local function rate(segment, kind, guid)
    return total(segment, kind, guid) / math.max(1, active(segment, guid, kind))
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
-- A shield took part of a hit: the absorbed part is damage done too (as Details counts it).
log(103.5, "SPELL_DAMAGE", me, mob, 133, "Fireball", 4, 250, 0, 4, nil, nil, 150)
spell(104, "RANGE_DAMAGE", hunter, mob, 75, "Auto Shot", 800)
swing(104, hunterPet, mob, 200)
log(104, "SWING_DAMAGE", hunter, mob, 0, 0, 1, nil, nil, 300)           -- 0 through, 300 into the shield
log(104, "SPELL_MISSED", hunter, mob, 75, "Auto Shot", 1, "ABSORB", 500) -- fully absorbed: a miss, not damage
log(106, "SWING_MISSED", hunter, mob, "DODGE")                           -- a miss: activity, no damage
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

-- The fight started at my first hit (101), not when I entered combat (100), as Details.
local live = data.GetSegment(0)
assert(live and not live.ended, "fight 1 is live")
near(live.started, 101, "the fight starts at the group's first hit")
assert(data.IsLive(live) and not data.IsLive(data.GetSegment(-1)), "IsLive: the fight, not overall")
near(total(data.GetSegment(-1), 1, "P"), 0, "overall gets the fight only when it ends")
at(109)
near(data.GetDuration(live), 8, "live duration")
near(data.GetLiveDuration(), 8, "live clock")

now = 110
inCombat.player, inCombat.party1, inCombat.party2 = false, false, false
fire("PLAYER_REGEN_ENABLED")
at(110.5)
local fight1 = data.history[1]
assert(fight1 == live and fight1.ended, "fight 1 ended")
assert(not data.IsLive(fight1) and not data.IsLive(data.GetSegment(-1)), "IsLive: nothing after the fight")
near(data.GetDuration(fight1), 9, "fight 1 duration")
near(total(data.GetSegment(-1), 1, "P"), 3100, "overall has the ended fight")
-- 500 + 1200 + 300 + 600 (with its overkill) + 400 (250 + 150 absorbed) + 100 (own guardian)
near(total(fight1, 1, "P"), 3100, "my damage")
near(total(fight1, 1, "H"), 1300, "hunter damage with the pet and the absorbed swing")
near(total(fight1, 1, "S"), 550, "shaman damage with the totem and the spirit wolf")
assert(not fight1[1].M1 and not fight1[1].HP and not fight1[1].T1 and not fight1[1].G1, "no own rows for pets")
near(total(fight1, 2, "S"), 900, "shaman healing without overheal")
near(total(fight1, 2, "P"), 0, "nobody else healed")
-- Active time: from my first event (101) to the end of the fight (110), no pause of 10 s: 9 s.
near(active(fight1, "P"), 9, "my active time")
near(rate(fight1, 1, "P"), 3100 / 9, "my DPS")
-- Hunter and pet from 104 (the dodged swing at 106 is activity too) to 110: 6 s.
near(active(fight1, "H"), 6, "hunter active time with the miss")
near(rate(fight1, 1, "H"), 1300 / 6, "hunter DPS")
-- Shaman: damage from the totem at 106 to 110 -> 4 s; healing from 108 -> 2 s.
near(active(fight1, "S", 1), 4, "shaman damage time")
near(active(fight1, "S", 2), 2, "shaman healing time apart from the damage")
near(rate(fight1, 1, "S"), 550 / 4, "shaman DPS")
near(rate(fight1, 2, "S"), 450, "shaman HPS")
assert(fight1[1].S.activity ~= fight1[2].S.activity, "damage and healing keep their own time (as Details)")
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
log(122, "SWING_MISSED", hunter, mob, "PARRY")
at(123)
assert(data.GetSegment(0) == fight1, "a miss makes no segment")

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
near(data.GetDuration(fight2), 7, "live duration while I am dead")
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
near(data.GetDuration(fight2), 13, "fight 2 duration up to the last event")
near(total(fight2, 1, "P"), 1500, "my damage before death")
near(total(fight2, 1, "H"), 4000, "hunter damage")
-- Hunter 206, 210, 214: 4 s pauses are under 10 s and count in full: 8 s.
near(active(fight2, "H"), 8, "hunter active time")
near(rate(fight2, 1, "H"), 500, "hunter DPS")
near(total(fight2, 2, "S"), 700, "the full overheal adds no healing")
-- The shaman joins at 209 (a full overheal is activity) in a fight started at 201: only 209..214 is theirs.
near(active(fight2, "S", 2), 5, "a full overheal is activity")
near(data.GetDuration(fight2) - active(fight2, "S", 2), 8, "late entry is not active time")
near(rate(fight2, 2, "S"), 140, "shaman HPS")
-- I acted at 201 and 203, then died at 205: the 11 s pause to the end counts as 1 s (as Details): 3 s.
near(active(fight2, "P"), 3, "the dead player's active time stops")
near(rate(fight2, 1, "P"), 500, "my DPS up to my death")

-- Overall: both fights, their summed time.
local overall = data.GetSegment(-1)
near(data.GetDuration(overall), 22, "overall time")
near(total(overall, 1, "P"), 4600, "overall my damage")
-- The sum of each fight's time, the pause between the fights is not activity: me 9 + 3, hunter 6 + 8;
-- shaman damage 4 + 0, healing 2 + 5.
near(active(overall, "P"), 12, "overall my active time")
near(active(overall, "H"), 14, "overall hunter active time")
near(active(overall, "S", 1), 4, "overall shaman damage time")
near(active(overall, "S", 2), 7, "overall shaman healing time")
near(total(overall, 1, "H"), 5300, "overall hunter damage")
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
near(data.GetDuration(pull1), 5, "first pull duration")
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

-- The group fights while I stand out of combat. Healing before anyone's hit starts nothing and is not counted
-- (as Details); the hunter's hit starts the fight.
inCombat.party1 = true
heal(300, "SPELL_HEAL", shaman, hunter, 331, "Healing Wave", 400)
assert(data.GetSegment(0) == pull2, "healing alone starts no fight")
spell(301, "RANGE_DAMAGE", hunter, mob, 75, "Auto Shot", 300)
local fight3 = data.GetSegment(0)
assert(fight3 ~= pull2 and not fight3.ended, "a group member's hit starts a segment")
heal(302, "SPELL_HEAL", shaman, hunter, 331, "Healing Wave", 400)
spell(303, "RANGE_DAMAGE", hunter, mob, 75, "Auto Shot", 300)
inCombat.party1 = false
at(303.5)
at(309)
assert(data.history[1] == fight3 and fight3.ended, "segment ends when the group is out of combat")
near(data.GetDuration(fight3), 2, "out of combat segment from first to last event")
near(rate(fight3, 1, "H"), 300, "hunter DPS")
near(total(fight3, 2, "S"), 400, "only the healing in the fight")

-- A single event: zero duration, no division by zero.
inCombat.party1 = true
spell(400, "RANGE_DAMAGE", hunter, mob, 75, "Auto Shot", 300)
inCombat.party1 = false
at(406)
near(data.GetDuration(data.history[1]), 0, "single event segment")
near(rate(data.history[1], 1, "H"), 300, "rate of a zero length segment")

-- Shields are healing of their caster (as Details): the absorbed part of a hit, or a hit fully absorbed, on a
-- friendly unit goes to the shield the client spends first; wards only take their own school.
local PWS, FROST_WARD, LIGHT_ESSENCE = 48066, 43012, 65686
now = 600
inCombat.player = true
fire("PLAYER_REGEN_DISABLED")
swing(600, me, mob, 10)                                                           -- the fight starts
log(600, "SPELL_AURA_APPLIED", shaman, me, PWS, "Power Word: Shield", 2, "BUFF")
log(600, "SPELL_AURA_APPLIED", me, me, FROST_WARD, "Frost Ward", 16, "BUFF")
log(601, "SWING_DAMAGE", mob, me, 100, 0, 1, nil, nil, 300)                       -- physical: the ward is skipped
log(602, "SPELL_MISSED", mob, me, 116, "Frostbolt", 16, "ABSORB", 250)            -- frost: the ward first
log(603, "SPELL_DAMAGE", mob, me, 133, "Fireball", 4, 50, 0, 4, nil, nil, 120)    -- fire: the shield
log(604, "SPELL_AURA_REMOVED", shaman, me, PWS, "Power Word: Shield", 2, "BUFF")
log(604, "SWING_MISSED", mob, me, "ABSORB", 80)                                   -- right after the removal: still it
log(605, "SWING_MISSED", mob, me, "ABSORB", 70)                                   -- later: nobody's
log(605.5, "SPELL_AURA_APPLIED", shaman, hunter, PWS, "Power Word: Shield", 2, "BUFF")
log(605.5, "SPELL_AURA_APPLIED", mob2, hunter, LIGHT_ESSENCE, "Light Essence", 4, "BUFF")
log(605.6, "SPELL_DAMAGE", mob, hunter, 133, "Fireball", 4, 0, 0, 4, nil, nil, 500) -- fire into the essence: nobody
log(605.7, "SWING_MISSED", mob, hunter, "ABSORB", 90)                             -- physical: past it to the shield
-- A heal partly taken by a heal absorb counts that part (as Details): 600 - 100 overheal + 200 absorbed.
log(606, "SPELL_HEAL", shaman, me, 331, "Healing Wave", 2, 600, 100, 200, nil)
now = 607
inCombat.player = false
fire("PLAYER_REGEN_ENABLED")
at(607.5)
local fight4 = data.history[1]
assert(fight4 and fight4.ended and fight4[2].S, "shield fight recorded")
near(total(fight4, 2, "S"), 300 + 120 + 80 + 90 + 700, "shaman healing with the shield and the heal absorb")
near(fight4[2].S.spells[PWS].total, 590, "the shield is its own spell")
near(total(fight4, 2, "P"), 250, "my frost ward took the frostbolt")
near(total(fight4, 1, "P"), 10, "damage taken is not damage done")
-- Shaman healing from the first shield absorb at 601 to the end of the fight at 607.
near(active(fight4, "S", 2), 6, "shield absorbs are healing activity")

-- Live time runs to now; a pause of 10 s stands it still at the last event, and when the player acts again the
-- pause counts as 1 s (as Details).
now = 700
inCombat.player = true
fire("PLAYER_REGEN_DISABLED")
swing(701, me, mob, 100)
at(705)
local fight5 = data.GetSegment(0)
near(active(fight5, "P"), 4, "live time runs to now")
local overallBefore = total(data.GetSegment(-1), 1, "P")
at(715)
near(active(fight5, "P"), 0, "a 10 s pause stands the time still")
swing(720, me, mob, 100)
at(722)
near(active(fight5, "P"), 3, "the pause counts as 1 s once the player acts again")
near(total(data.GetSegment(-1), 1, "P"), overallBefore, "overall stands still while the fight goes on")
now = 725
inCombat.player = false
fire("PLAYER_REGEN_ENABLED")
at(725.5)
near(active(data.history[1], "P"), 6, "after the fight: up to its end")

-- Battlegrounds and arenas: a pause of 3 s already counts as 1 s.
IsInInstance = function() return true, "pvp" end
fire("ZONE_CHANGED_NEW_AREA")
assert(data.InPvP(), "in a battleground")
now = 800
inCombat.player = true
fire("PLAYER_REGEN_DISABLED")
swing(801, me, mob, 100)
swing(806, me, mob, 100)
swing(807, me, mob, 100)
now = 808
inCombat.player = false
fire("PLAYER_REGEN_ENABLED")
at(808.5)
local pvpFight = data.history[1]
assert(pvpFight.pvp, "a battleground fight is marked pvp")
near(total(data.GetSegment(-1), 1, "P"), overallBefore + 200, "a 7 s battleground fight is not in overall")
near(active(pvpFight, "P"), 3, "801..808 with the 5 s pause as 1 s")
IsInInstance = nil
fire("ZONE_CHANGED_NEW_AREA")
assert(not data.InPvP(), "out of the battleground")

-- Whole seconds, as Details' clock: a hit at 900.8 and the end at 903.2 are seconds 900 and 903.
now = 900
inCombat.player = true
fire("PLAYER_REGEN_DISABLED")
swing(900.8, me, mob, 100)
now = 903.2
inCombat.player = false
fire("PLAYER_REGEN_ENABLED")
at(903.7)
near(active(data.history[1], "P"), 3, "active time in whole seconds")

-- Instances: a fight of 10 s or less stays out of overall (Details' minimum_overall_combat_time).
local function fightAt(t, length, target)
    now = t
    inCombat.player = true
    fire("PLAYER_REGEN_DISABLED")
    swing(t, me, target or mob, 100)
    swing(t + length, me, target or mob, 100)
    now = t + length
    inCombat.player = false
    fire("PLAYER_REGEN_ENABLED")
    at(t + length + 0.5)
    return data.history[1]
end
local function overallDamage() return total(data.GetSegment(-1), 1, "P") end
IsInInstance = function() return true, "party" end
local before = overallDamage()
fightAt(1000, 10)
near(overallDamage(), before, "a 10 s dungeon fight is not in overall")
fightAt(1020, 11)
near(overallDamage(), before + 200, "an 11 s dungeon fight is")
-- A dungeon fight shorter than 5 s is thrown away (Details' minimum_combat_time): no history, no overall.
local kept = data.history[1]
local count = #data.history
fightAt(1030, 4)
assert(data.history[1] == kept and #data.history == count, "a 4 s dungeon fight is thrown away")
assert(data.GetSegment(0) == kept, "the window shows the fight before it again")
near(overallDamage(), before + 200, "nor is it in overall")
local five = fightAt(1035, 5)
assert(five ~= kept and #data.history == math.min(10, count + 1), "a 5 s dungeon fight stays")
IsInInstance = nil
fightAt(1040, 4)
assert(data.history[1] ~= five, "outside instances a short fight stays")
near(overallDamage(), before + 400, "outside instances every fight is")

-- Raids: a new boss clears overall first (Details' overall_clear_newboss); the same boss again or trash does not.
-- Boss NPC IDs from Details: Lord Marrowgar 36612 (0x8F04), Lady Deathwhisper 36855 (0x8FF7).
local marrowgar = { guid = "0xF130008F04000101", name = "Lord Marrowgar", flags = 0xa48 }
local deathwhisper = { guid = "0xF130008FF7000102", name = "Lady Deathwhisper", flags = 0xa48 }
IsInInstance = function() return true, "raid" end
-- A 3 s pull of the new boss: thrown away, but it is the boss remembered last (as Details).
local previous = data.history[1]
assert(fightAt(1090, 3, marrowgar) == previous, "a 3 s raid fight is thrown away")
near(overallDamage(), before + 400, "the thrown away pull clears nothing")
local boss1 = fightAt(1100, 20, marrowgar)
assert(boss1.boss == "605:1", "the boss is known from its NPC ID")
near(overallDamage(), before + 600, "the same boss after the thrown away pull keeps overall")
local trash = fightAt(1140, 15)
assert(not trash.boss, "trash has no boss")
near(overallDamage(), before + 800, "trash joins overall")
fightAt(1180, 20, marrowgar)
near(overallDamage(), before + 1000, "the same boss again keeps overall")
log(1220, "SWING_DAMAGE", deathwhisper, me, 100, 0, 1)                           -- the boss hits first
now = 1220
inCombat.player = true
fire("PLAYER_REGEN_DISABLED")
swing(1221, me, mob, 100)
swing(1240, me, mob, 100)
now = 1240
inCombat.player = false
fire("PLAYER_REGEN_ENABLED")
at(1240.5)
assert(data.history[1].boss == "605:2", "a boss hitting the group names the fight")
near(overallDamage(), 200, "a new boss clears overall")
IsInInstance = nil

-- Reset in combat restarts the clock.
now = 500
inCombat.player = true
fire("PLAYER_REGEN_DISABLED")
now = 505
data.Reset()
swing(506, me, mob, 100)
at(507)
near(data.GetDuration(data.GetSegment(0)), 1, "after a reset")
near(data.GetDuration(data.GetSegment(-1)), 0, "overall after a reset holds no live fight")
assert(#data.history == 0, "history wiped")

print("CombatMeterData: ok")
