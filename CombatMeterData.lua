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
-- Active time of a player (the DPS/HPS divisor): the gap between two of their events counts in full
-- up to this many seconds; a longer pause adds only this much.
local ACTIVE_GAP = 3.5
local damageEvents = {
    SPELL_DAMAGE = true, SPELL_PERIODIC_DAMAGE = true, RANGE_DAMAGE = true,
    DAMAGE_SHIELD = true, DAMAGE_SPLIT = true, SPELL_BUILDING_DAMAGE = true,
}
local members, pets, summons = {}, {}, {}
local active, latest, entered, leftAt
local overall = { {}, {}, activity = {}, elapsed = 0 }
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

local function finishCombat(now)
    if not active then return end
    active.ended = math.max(active.last, now)
    overall.elapsed = overall.elapsed + math.max(0, active.ended - active.started)
    -- The pause between two fights is no activity in the overall segment.
    for _, activity in pairs(overall.activity) do activity.last = nil end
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
    if segment == overall then return overall.elapsed + duration(active) end
    return duration(segment)
end

function data.GetLiveDuration()
    if active and (not leftAt or held) then return duration(active) end
    if entered then return math.max(0, GetTime() - entered) end
end

function data.Reset()
    active, latest, leftAt, held = nil, nil, nil, false
    entered = fighting and GetTime() or nil
    overall = { {}, {}, activity = {}, elapsed = 0 }
    wipe(data.history)
end

-- One activity per player and segment, shared by their damage and healing rows.
local function touch(segment, member, now)
    local activity = segment.activity[member.guid]
    if not activity then
        activity = { time = 0 }
        segment.activity[member.guid] = activity
    end
    if activity.last and now > activity.last then
        activity.time = activity.time + math.min(ACTIVE_GAP, now - activity.last)
    end
    activity.last = now
    return activity
end

-- Seconds a row's player was active in its segment (nil for rows without activity, e.g. demo rows).
function data.ActorTime(actor)
    return actor and actor.activity and actor.activity.time
end

local function addAmount(segment, kind, member, id, spellName, amount, minion, now)
    local activity = touch(segment, member, now)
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

local function onCombatLog(_, token, source, sourceName, sourceFlags, target, targetName, targetFlags, ...)
    if token == "UNIT_DIED" or token == "UNIT_DESTROYED" then
        if target then summons[target] = nil end
        return
    end
    if token == "SPELL_SUMMON" or token == "SPELL_CREATE" then
        local owner = memberFor(source, sourceName, sourceFlags)
        if owner and target and target ~= owner.guid then summons[target] = owner.guid end
        return
    end
    local healing = token == "SPELL_HEAL" or token == "SPELL_PERIODIC_HEAL"
    if not healing and token ~= "SWING_DAMAGE" and not damageEvents[token] then return end
    if not target or not source then return end
    local member = memberFor(source, sourceName, sourceFlags)
    if not member then return end
    local isFriendly = members[target] or pets[target] or members[summons[target]]
        or type(targetFlags) == "number" and band(targetFlags, friendly) ~= 0
    if (healing and not isFriendly) or (not healing and isFriendly) then return end

    local id, spellName, amount, excess
    if token == "SWING_DAMAGE" then
        id, spellName = 0, ui.russian and "Атака ближнего боя" or "Melee"
        amount, excess = ...
    else
        id, spellName, _, amount, excess = ...
    end
    if type(amount) ~= "number" or not id or not spellName then return end
    -- Overheal is not healing; overkill is still damage done (as Recount and Skada count it).
    if healing then amount = amount - math.max(0, tonumber(excess) or 0) end
    if amount <= 0 then
        -- A full overheal is still activity of a fight that is going on.
        if active and healing then
            touch(active, member, GetTime())
            touch(overall, member, GetTime())
        end
        return
    end

    local now = GetTime()
    data.Update()
    if not active then
        if healing and not fighting and not groupBusy() then return end
        active = { {}, {}, activity = {}, started = entered or now, last = now }
    end
    active.last = now
    if not active.name and not healing then active.name = targetName end
    local kind = healing and 2 or 1
    local minion = source ~= member.guid and (sourceName or "?") or nil
    addAmount(active, kind, member, id, spellName, amount, minion, now)
    addAmount(overall, kind, member, id, spellName, amount, minion, now)
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "COMBAT_LOG_EVENT_UNFILTERED", "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD",
    "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PARTY_MEMBERS_CHANGED", "RAID_ROSTER_UPDATE",
    "UNIT_PET", "UNIT_ENTERED_VEHICLE", "UNIT_EXITED_VEHICLE" }) do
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
        fighting, entered, held = false, nil, false
        wipe(summons)
    else
        updateRoster()
        if event == "PLAYER_ENTERING_WORLD" then
            fighting = UnitAffectingCombat("player") and true or false
            entered = fighting and GetTime() or nil
        end
    end
end)
