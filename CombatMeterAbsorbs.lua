-- Absorb auras of 3.3.5a for the meter (CombatMeterData.lua): the damage a shield takes is healing done by its
-- caster, as Details counts it. The IDs and the order in which the client spends shields are the ones Details
-- uses (TrinityCore order): Twin Val'kyr essences, wards, Sacred Shield, Fel Blossom, Divine Aegis, Ice Barrier,
-- Sacrifice, then the oldest shield.
local _, ui = ...

local function set(...)
    local t = {}
    for i = 1, select("#", ...) do t[select(i, ...)] = true end
    return t
end

local fireWard = set(543, 8457, 8458, 10223, 10225, 27128, 43010)
local frostWard = set(6143, 8461, 8462, 10177, 28609, 32796, 43012)
local shadowWard = set(6229, 11739, 11740, 28610, 47890, 47891)
local iceBarrier = set(11426, 13031, 13032, 13033, 27134, 33405, 43038, 43039)
local sacrifice = set(7812, 19438, 19440, 19441, 19442, 19443, 27273, 47985, 47986)

local spells = set(
    -- Death Knight: Anti-Magic Shell, Anti-Magic Zone, Unbreakable Armor
    48707, 51052, 51271,
    -- Druid: Savage Defense
    62606,
    -- Mage: Mana Shield
    1463, 8494, 8495, 10191, 10192, 10193, 27131, 43019, 43020,
    -- Paladin: Sacred Shield (proc)
    58597,
    -- Priest: Power Word: Shield, Divine Aegis, Guardian Spirit
    17, 592, 600, 3747, 6065, 6066, 10898, 10899, 10900, 10901, 25217, 25218, 48065, 48066,
    47509, 47511, 47515, 47753, 54704, 47788,
    -- Protection potions, wards of shielding, Fel Blossom, Frozen Rune
    29674, 29719, 29701, 28538, 28537, 28536, 28513, 28512, 28511, 7233, 7239, 7242, 7245, 7254,
    53915, 53914, 53913, 53911, 53910, 17548, 17546, 17545, 17544, 17543, 17549, 28527, 29432,
    -- Items: used and procs
    36481, 57350, 17252, 25750, 25747, 25746, 23991, 31000, 30997, 31002, 30999, 30994, 23506, 12561,
    31771, 21956, 29506, 4057, 4077, 39228, 27779, 11657, 10368, 37515, 42137, 26467, 26470, 27539,
    28810, 54808, 55019, 64413,
    -- Teron Gorefiend's Spirit Shield; Twin Val'kyr shields and essences
    40322, 65874, 67257, 67256, 67258, 65858, 67260, 67259, 67261, 65686, 65684
)
for _, list in ipairs({ fireWard, frostWard, shadowWard, iceBarrier, sacrifice }) do
    for id in pairs(list) do spells[id] = true end
end

-- Lower is spent first.
local function rank(id)
    if id == 65686 then return 1 end   -- Twin Val'kyr: Light Essence
    if id == 65684 then return 2 end   -- Twin Val'kyr: Dark Essence
    if frostWard[id] then return 3 end
    if fireWard[id] then return 4 end
    if shadowWard[id] then return 5 end
    if id == 58597 then return 6 end   -- Sacred Shield
    if id == 28527 then return 7 end   -- Fel Blossom
    if id == 47753 then return 8 end   -- Divine Aegis
    if iceBarrier[id] then return 9 end
    if sacrifice[id] then return 10 end
    return 11
end

ui.CombatMeterAbsorbs = {
    spells = spells, fireWard = fireWard, frostWard = frostWard, shadowWard = shadowWard, rank = rank,
    LIGHT_ESSENCE = 65686, DARK_ESSENCE = 65684,
}
