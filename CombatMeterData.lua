local _, ui = ...
local data = { history = {} }
ui.CombatMeterData = data

local band = bit.band
local groupMask = 0x07
local playerType = COMBATLOG_OBJECT_TYPE_PLAYER or 0x400
local friendly = COMBATLOG_OBJECT_REACTION_FRIENDLY or 0x10
local mine = COMBATLOG_OBJECT_AFFILIATION_MINE or 0x01
-- Pet, guardian and object (totems): units the player controls without being in pets/summons.
local minionMask = 0x7000
-- After the player's death a segment stays open while a group member fights and the log was active
-- this recently.
local HOLD = 10
-- Out of everyone's combat a segment ends this long after its last event.
local IDLE = 5
-- Active time of a player (the DPS/HPS divisor), as Details' activity time: from the player's first event to now
-- (or to the end of the fight); a pause of PAUSE seconds or more without their events counts as 1 s (in
-- battlegrounds and arenas PVP_PAUSE). While such a pause lasts the time stands still.
local PAUSE, PVP_PAUSE = 10, 3
local damageEvents = {
    SPELL_DAMAGE = true, SPELL_PERIODIC_DAMAGE = true, RANGE_DAMAGE = true,
    DAMAGE_SHIELD = true, DAMAGE_SPLIT = true, SPELL_BUILDING_DAMAGE = true,
}
-- Misses (dodge, parry, resist, a hit fully absorbed...) deal nothing but are activity, as Details counts them.
local missEvents = {
    SWING_MISSED = true, RANGE_MISSED = true, SPELL_MISSED = true, SPELL_PERIODIC_MISSED = true,
    SPELL_BUILDING_MISSED = true, DAMAGE_SHIELD_MISSED = true,
}
-- Shields as healing (as Details): absorb auras on friendly units, by target GUID, in the order the client spends
-- them (CombatMeterAbsorbs.lua). A removed shield stays usable this long: its last absorb comes after the removal.
local absorbs = ui.CombatMeterAbsorbs or { spells = {}, fireWard = {}, frostWard = {}, shadowWard = {},
    rank = function() return 0 end }
local SHIELD_LINGER = 0.1
-- "Overall" as Details: a fight joins it when it ends; inside an instance a fight of OVERALL_MIN seconds or less does
-- not (minimum_overall_combat_time). A raid fight with a new boss clears it first (overall_clear_newboss): raid boss
-- NPC IDs from Details (CombatMeterBosses.lua).
local OVERALL_MIN = 10
-- Inside an instance a fight shorter than this is thrown away (not in history, not in "overall"), unless there is no
-- earlier fight to show (Details' minimum_combat_time).
local FIGHT_MIN = 5
local bosses = ui.CombatMeterBosses or {}
local npcControl = COMBATLOG_OBJECT_CONTROL_NPC or 0x200
local lastBoss, lastBoss2
-- A boss seen before the group's first hit (it hit first) names the fight that starts next.
local pendingBoss
local shields = {}
local members, pets, summons = {}, {}, {}
local active, latest, entered, leftAt
-- A segment: damage rows [1], healing rows [2] and the players' active time of each (activity[kind][guid]);
-- pvp: fought in a battleground or an arena.
local function newSegment(started, now)
    local pvp
    if IsInInstance then
        local _, kind = IsInInstance()
        pvp = kind == "pvp" or kind == "arena"
    end
    return { {}, {}, activity = { {}, {} }, started = started, last = now, pvp = pvp }
end
local activityTime
local overall = newSegment()
overall.elapsed = 0
local fighting = false
-- The player is dead (or in Feign Death) while the group still fights: the fight goes on.
local held = false

local function updateRoster()
    wipe(members)
    wipe(pets)
    local function add(unit, pet)
        local guid = UnitGUID(unit)
        local name = UnitName(unit)
        if not guid or not name then return end
        local _, class = UnitClass(unit)
        local member = { guid = guid, name = name, class = class }
        members[guid] = member
        local petGUID = UnitGUID(pet)
        if petGUID then pets[petGUID] = member end
    end
    for i = 1, GetNumRaidMembers() do add("raid" .. i, "raidpet" .. i) end
    for i = 1, GetNumPartyMembers() do add("party" .. i, "partypet" .. i) end
    add("player", "pet")
    local player = UnitGUID("player")
    if player and members[player] then
        local vehicle = UnitGUID("vehicle")
        if vehicle and vehicle ~= player then pets[vehicle] = members[player] end
    end
end

local function memberFor(guid, name, flags)
    if not guid or guid == "" then return end
    local member = members[guid] or pets[guid] or members[summons[guid]]
    if member then return member end
    -- Own guardians and totems summoned before a reload or without SPELL_SUMMON in range.
    if type(flags) == "number" and band(flags, mine) ~= 0 and band(flags, minionMask) ~= 0 then
        return members[UnitGUID("player")]
    end
    if not name or type(flags) ~= "number" or band(flags, groupMask) == 0 or band(flags, playerType) == 0 then return end
    local _, class
    if GetPlayerInfoByGUID then _, class = GetPlayerInfoByGUID(guid) end
    member = { guid = guid, name = name, class = class }
    members[guid] = member
    return member
end

local function clearOverall()
    overall = newSegment()
    overall.elapsed = 0
end

-- Adds an ended fight to "overall": its rows, spells, length and each player's active time (overall time is the sum
-- of the fights', the pauses between fights are not activity).
local function addToOverall(segment, zone)
    local time = math.max(0, segment.ended - segment.started)
    if zone ~= "none" and time <= OVERALL_MIN then return end
    if segment.boss and zone == "raid" and lastBoss ~= lastBoss2 then clearOverall() end
    overall.elapsed = overall.elapsed + time
    for kind = 1, 2 do
        local banks = overall.activity[kind]
        for guid, activity in pairs(segment.activity[kind]) do
            local bank = banks[guid] or { banked = 0 }
            banks[guid] = bank
            bank.banked = bank.banked + activityTime(activity)
        end
        local rows = overall[kind]
        for guid, actor in pairs(segment[kind]) do
            local row = rows[guid]
            if not row then
                local bank = banks[guid] or { banked = 0 }
                banks[guid] = bank
                row = { name = actor.name, total = 0, spells = {}, activity = bank }
                rows[guid] = row
            end
            row.class = actor.class or row.class
            row.total = row.total + actor.total
            for key, spell in pairs(actor.spells) do
                local sum = row.spells[key]
                if not sum then
                    sum = { name = spell.name, total = 0 }
                    row.spells[key] = sum
                end
                sum.total = sum.total + spell.total
            end
        end
    end
end

local function finishCombat(now)
    if not active then return end
    active.ended = math.max(active.last, now)
    local _, zone
    if IsInInstance then _, zone = IsInInstance() end
    zone = zone or "none"
    -- As Details: the last two raid bosses fought; "overall" is cleared when they differ.
    if active.boss and zone == "raid" then lastBoss2, lastBoss = lastBoss, active.boss end
    pendingBoss = nil
    if zone ~= "none" and active.ended - active.started < FIGHT_MIN and data.history[1] then
        active, leftAt = nil, nil
        return
    end
    addToOverall(active, zone)
    table.insert(data.history, 1, active)
    data.history[11] = nil
    latest, active, leftAt = active, nil, nil
end

local function groupBusy()
    local raid = GetNumRaidMembers()
    if raid > 0 then
        for i = 1, raid do
            if UnitAffectingCombat("raid" .. i) then return true end
        end
        return false
    end
    for i = 1, GetNumPartyMembers() do
        if UnitAffectingCombat("party" .. i) then return true end
    end
    return false
end

-- Out of combat only because of death or Feign Death, not because the fight is over.
local function downed()
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return true end
    return UnitIsFeignDeath and UnitIsFeignDeath("player") and true or false
end

-- A segment lasts while the player fights. When the player leaves combat it ends, so the next pull is
-- a new segment even if someone in the group is still in combat (chain pulls). Only a dead player
-- (or Feign Death, and after a resurrection until the hold ends) keeps it open while the group fights
-- and the log is active. It ends at the player's combat end (leftAt) or at its last event, whichever
-- is later, never at the moment it is noticed.
function data.Update()
    local wasHeld = held
    held = false
    if not active or fighting then return end
    local now = GetTime()
    if leftAt and now - leftAt < 0.3 then return end
    if (wasHeld or downed()) and now - active.last < HOLD and groupBusy() then
        held = true
        return
    end
    if leftAt or now - active.last >= IDLE then finishCombat(leftAt or active.last) end
end

function data.GetSegment(id)
    if id == -1 then return overall end
    return active or latest
end

local function duration(segment)
    if not segment then return 0 end
    if segment.ended then return math.max(0, segment.ended - segment.started) end
    local now = (fighting or held) and GetTime() or math.max(segment.last, leftAt or 0)
    return math.max(0, now - segment.started)
end

function data.GetDuration(segment)
    if segment == overall then return overall.elapsed end
    return duration(segment)
end

-- True while the fight of this segment goes on ("overall" only holds ended fights).
function data.IsLive(segment)
    return segment ~= nil and segment ~= overall and segment == active
end

function data.GetLiveDuration()
    if active and (not leftAt or held) then return duration(active) end
    -- In combat before the group's first hit: the fight has not started yet.
    if entered then return 0 end
end

function data.Reset()
    active, latest, leftAt, held = nil, nil, nil, false
    entered = fighting and GetTime() or nil
    clearOverall()
    wipe(data.history)
end

local function pauseOf(segment)
    return segment.pvp and PVP_PAUSE or PAUSE
end

-- One activity per player, segment and kind: damage (1) and healing (2) keep their own time, as in Details. It
-- keeps the first and the last event and the time cut out of long pauses (all but 1 s of each). Like Details'
-- clock (time(), refreshed once a second) it counts whole seconds.
local function touch(segment, kind, member, now)
    now = math.floor(now)
    local byPlayer = segment.activity[kind]
    local activity = byPlayer[member.guid]
    if not activity then
        activity = { segment = segment, first = now, last = now, cut = 0 }
        byPlayer[member.guid] = activity
        return activity
    end
    if now > activity.last then
        local gap = now - activity.last
        if gap >= pauseOf(segment) then activity.cut = activity.cut + gap - 1 end
        activity.last = now
    end
    return activity
end

-- Seconds of an activity: up to now while the fight goes on, up to the fight's end after it. A pause at the end
-- stops the time at the last event; once the fight has ended it adds 1 s, as in Details. "Overall" rows add up
-- the banked time of the fights added to it.
activityTime = function(activity)
    if activity.banked then return activity.banked end
    local segment = activity.segment
    local finish = math.max(math.floor(segment.started + duration(segment)), activity.last)
    local time
    if finish - activity.last >= pauseOf(segment) then
        time = activity.last - activity.first + (segment.ended and 1 or 0)
    else
        time = finish - activity.first
    end
    return math.max(0, time - activity.cut)
end

-- Seconds a row's player was active in its segment (nil for rows without activity, e.g. demo rows).
function data.ActorTime(actor)
    return actor and actor.activity and activityTime(actor.activity)
end

local function addAmount(segment, kind, member, id, spellName, amount, minion, activity)
    local actors = segment[kind]
    local actor = actors[member.guid]
    if not actor then
        actor = { name = member.name, class = member.class, total = 0, spells = {}, activity = activity }
        actors[member.guid] = actor
    end
    actor.class = member.class or actor.class
    actor.total = actor.total + amount
    -- A pet's or totem's spells stay apart from the owner's own (melee, same spell IDs).
    local key = minion and minion .. ":" .. id or id
    local spell = actor.spells[key]
    if not spell then
        spell = { name = minion and spellName .. " (" .. minion .. ")" or spellName, total = 0 }
        actor.spells[key] = spell
    end
    spell.total = spell.total + amount
end

-- Records damage (kind 1) or healing (kind 2). As Details, a fight starts at a group member's first hit on an enemy
-- (its time is that hit's, not the player's combat start); healing outside a fight is not counted.
local function record(kind, member, id, spellName, amount, minion, targetName)
    local now = GetTime()
    data.Update()
    if not active then
        if kind == 2 then return end
        active = newSegment(now, now)
        active.boss, pendingBoss = pendingBoss, nil
    end
    active.last = now
    if not active.name and kind == 1 then active.name = targetName end
    local activity = touch(active, kind, member, now)
    addAmount(active, kind, member, id, spellName, amount, minion, activity)
end

-- Activity without an amount (a miss, a full overheal) in a fight that is going on: starts no segment.
local function activityOnly(kind, member)
    if not active then return end
    touch(active, kind, member, GetTime())
end

-- The raid boss of a damage event (source or target), as Details' check_boss: NPC ID from the GUID, inside an
-- instance only. The first boss seen names the fight's encounter.
local function bossOf(guid, flags)
    if type(guid) ~= "string" or type(flags) ~= "number" or band(flags, npcControl) == 0 then return end
    return bosses[tonumber(guid:sub(8, 12), 16) or 0]
end
local function noteBoss(source, sourceFlags, target, targetFlags)
    if active and active.boss or not active and pendingBoss then return end
    local boss = bossOf(target, targetFlags) or bossOf(source, sourceFlags)
    if not boss or not (IsInInstance and IsInInstance()) then return end
    if active then active.boss = boss else pendingBoss = boss end
end

local function isFriendlyUnit(guid, flags)
    return members[guid] or pets[guid] or members[summons[guid]]
        or type(flags) == "number" and band(flags, friendly) ~= 0
end

local shieldCount = 0
local function shieldOrder(a, b)
    if a.id ~= b.id then
        local ra, rb = absorbs.rank(a.id), absorbs.rank(b.id)
        if ra ~= rb then return ra < rb end
    end
    return a.order < b.order
end

-- SPELL_AURA_APPLIED / _REFRESH put a shield on the target's list (a refresh makes it the newest), _REMOVED marks
-- it gone: it still takes the absorb that comes right after the removal.
local function trackShield(token, source, sourceName, sourceFlags, target, id, spellName)
    local list = shields[target]
    if token == "SPELL_AURA_REMOVED" then
        if not list then return end
        for _, shield in ipairs(list) do
            if shield.guid == source and shield.id == id and not shield.gone then
                shield.gone = GetTime()
                return
            end
        end
        return
    end
    if not list then
        list = {}
        shields[target] = list
    end
    shieldCount = shieldCount + 1
    local found
    for _, shield in ipairs(list) do
        if shield.guid == source and shield.id == id then found = shield break end
    end
    if not found then
        found = { guid = source, id = id }
        list[#list + 1] = found
    end
    found.name, found.flags, found.spellName = sourceName, sourceFlags, spellName
    found.order, found.gone = shieldCount, nil
    table.sort(list, shieldOrder)
end

-- The shield that took an absorb of this school, as Details picks it: wards only take their own school, the Twin
-- Val'kyr essences swallow their own school (nobody is credited), otherwise the first shield in spending order.
local function shieldFor(target, school)
    local list = shields[target]
    if not list then return end
    local now = GetTime()
    for i = #list, 1, -1 do
        local gone = list[i].gone
        if gone and now - gone > SHIELD_LINGER then table.remove(list, i) end
    end
    school = tonumber(school) or 1
    for _, shield in ipairs(list) do
        local id = shield.id
        if id == absorbs.LIGHT_ESSENCE then
            if band(school, 0x4) == school then return end
        elseif id == absorbs.DARK_ESSENCE then
            if band(school, 0x20) == school then return end
        elseif absorbs.frostWard[id] then
            if band(school, 0x10) == school then return shield end
        elseif absorbs.fireWard[id] then
            if band(school, 0x4) == school then return shield end
        elseif absorbs.shadowWard[id] then
            if band(school, 0x20) == school then return shield end
        else
            return shield
        end
    end
end

-- Damage a shield on a friendly unit absorbed is healing done by the shield's caster (no overheal).
local function creditShield(target, targetFlags, school, amount)
    amount = tonumber(amount)
    if not amount or amount <= 0 or not isFriendlyUnit(target, targetFlags) then return end
    local shield = shieldFor(target, school)
    if not shield then return end
    local member = memberFor(shield.guid, shield.name, shield.flags)
    if not member then return end
    local minion = shield.guid ~= member.guid and (shield.name or "?") or nil
    record(2, member, shield.id, shield.spellName or "?", amount, minion)
end

local function onCombatLog(_, token, source, sourceName, sourceFlags, target, targetName, targetFlags, ...)
    if token == "UNIT_DIED" or token == "UNIT_DESTROYED" then
        if target then
            summons[target] = nil
            shields[target] = nil
        end
        return
    end
    if token == "SPELL_SUMMON" or token == "SPELL_CREATE" then
        local owner = memberFor(source, sourceName, sourceFlags)
        if owner and target and target ~= owner.guid then summons[target] = owner.guid end
        return
    end
    if token == "SPELL_AURA_APPLIED" or token == "SPELL_AURA_REFRESH" or token == "SPELL_AURA_REMOVED" then
        local id, spellName = ...
        if source and target and absorbs.spells[id] then
            trackShield(token, source, sourceName, sourceFlags, target, id, spellName)
        end
        return
    end
    local healing = token == "SPELL_HEAL" or token == "SPELL_PERIODIC_HEAL"
    local missed = missEvents[token]
    local swing = token == "SWING_DAMAGE"
    if not healing and not missed and not swing and not damageEvents[token] then return end
    if not target or not source then return end

    -- 3.3.5a fields. Damage: amount, overkill, school, resisted, blocked, absorbed (after spellId, spellName,
    -- spellSchool for spells). Healing: spellId, spellName, spellSchool, amount, overhealing, absorbed.
    -- Misses: (spellId, spellName, spellSchool,) missType, amountMissed.
    local id, spellName, school, amount, excess, absorbed, missType, missAmount
    if swing then
        id, spellName, school = 0, ui.russian and "Атака ближнего боя" or "Melee", 1
        amount, excess, _, _, _, absorbed = ...
    elseif token == "SWING_MISSED" then
        school = 1
        missType, missAmount = ...
    elseif missed then
        id, spellName, school, missType, missAmount = ...
    elseif healing then
        id, spellName, school, amount, excess, absorbed = ...
    else
        id, spellName, school, amount, excess, _, _, _, absorbed = ...
    end
    if missType == "ABSORB" then absorbed = missAmount end
    if not healing then creditShield(target, targetFlags, school, absorbed) end
    if not healing and not missed then noteBoss(source, sourceFlags, target, targetFlags) end

    local member = memberFor(source, sourceName, sourceFlags)
    if not member then return end
    local isFriendly = isFriendlyUnit(target, targetFlags)
    if (healing and not isFriendly) or (not healing and isFriendly) then return end
    -- A miss at an enemy is damage activity only (as Details).
    if missed then return activityOnly(1, member) end
    if type(amount) ~= "number" or not id or not spellName then return end
    -- As Details: overkill is still damage done and the part of a hit a shield absorbed is damage done too (a hit
    -- fully absorbed is a miss); healing is the amount without overheal plus the part a heal absorb took.
    absorbed = math.max(0, tonumber(absorbed) or 0)
    if healing then
        amount = amount - math.max(0, tonumber(excess) or 0) + absorbed
    else
        amount = amount + absorbed
    end
    if amount <= 0 then
        -- A full overheal is still healing activity of a fight that is going on.
        if healing then activityOnly(2, member) end
        return
    end
    local minion = source ~= member.guid and (sourceName or "?") or nil
    record(healing and 2 or 1, member, id, spellName, amount, minion, targetName)
    if not healing then noteBoss(source, sourceFlags, target, targetFlags) end
end

-- The player is in a battleground or an arena now. Details switches every window to the activity time there, past
-- fights and "overall" included, and back on leaving (force_activity_time_pvp).
local inPvP = false
local function checkZone()
    local _, kind
    if IsInInstance then _, kind = IsInInstance() end
    inPvP = kind == "pvp" or kind == "arena"
end
function data.InPvP()
    return inPvP
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "COMBAT_LOG_EVENT_UNFILTERED", "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD",
    "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PARTY_MEMBERS_CHANGED", "RAID_ROSTER_UPDATE",
    "UNIT_PET", "UNIT_ENTERED_VEHICLE", "UNIT_EXITED_VEHICLE", "ZONE_CHANGED_NEW_AREA" }) do
    events:RegisterEvent(event)
end
events:SetScript("OnEvent", function(_, event, ...)
    if event == "COMBAT_LOG_EVENT_UNFILTERED" then
        onCombatLog(...)
    elseif event == "PLAYER_REGEN_DISABLED" then
        data.Update()
        fighting, entered, leftAt = true, GetTime(), nil
    elseif event == "PLAYER_REGEN_ENABLED" then
        fighting, entered = false, nil
        if active then leftAt = GetTime() end
    elseif event == "PLAYER_LEAVING_WORLD" then
        if active then finishCombat(leftAt or active.last) end
        fighting, entered, held, pendingBoss = false, nil, false, nil
        wipe(summons)
    elseif event == "ZONE_CHANGED_NEW_AREA" then
        checkZone()
    else
        if event == "PLAYER_ENTERING_WORLD" then checkZone() end
        updateRoster()
        if event == "PLAYER_ENTERING_WORLD" then
            fighting = UnitAffectingCombat("player") and true or false
            entered = fighting and GetTime() or nil
        end
    end
end)
