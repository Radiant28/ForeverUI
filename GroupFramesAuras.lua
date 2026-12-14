-- ForeverUI own group frames: the aura engine (docs/GroupFrames.md §7, §8, §14.14-14.19). One walk of a button's
-- debuffs and buffs feeds everything: the dispel gradient and type icons, the indication stack, the buff stack
-- (missing buffs too), boss debuffs and drinking. The look-up tables by name are made in A.Rebuild (settings,
-- spells, talents), never on a walk. Three signatures (indications, buffs, the dispel mask 1/2/4/8) let a walk draw
-- only the part that changed. The icons, their fill, warning and the shared ticker are in GroupFramesStacks.lua.
local _, ui = ...
local Suite, GF = ui.Suite, ui.GroupFrames
local floor, max = math.floor, math.max
local UnitBuff, UnitDebuff, UnitExists = UnitBuff, UnitDebuff, UnitExists
local UnitIsDeadOrGhost, UnitIsConnected = UnitIsDeadOrGhost, UnitIsConnected
local UnitAffectingCombat, UnitPowerType, UnitClass = UnitAffectingCombat, UnitPowerType, UnitClass

local A = {}
GF.Auras = A

local WHITE = "Interface\\Buttons\\WHITE8X8"
A.TYPES = { "Magic", "Curse", "Disease", "Poison" }   -- gradient priority, first wins
A.COLORS = { Magic = { 0.2, 0.6, 1 }, Curse = { 0.6, 0, 1 }, Disease = { 0.9, 0.6, 0.1 }, Poison = { 0, 0.6, 0 } }
A.show = { Magic = true, Curse = true, Disease = true, Poison = true }   -- dispelShow[type]
A.ind, A.miss = {}, {}                      -- entries of the unified list, in list order
A.helpInd, A.harmInd = {}, {}                -- name (and id) -> entry
A.famOf = {}                                     -- name (and id) -> list of missing slots (one name, many families)
A.anyHelp, A.anyHarm = {}, {}                    -- name (and id) -> true: one look-up first on the walk
A.version = 0

---------------------------------------------------------------------------------------------------
-- Look-up tables (A.Rebuild): names through GetSpellInfo, so one id covers every rank
---------------------------------------------------------------------------------------------------
local function clear(t)
    for k in pairs(t) do t[k] = nil end
end

-- Calls fn(key, icon) for every name and id of "139, Renew, 774".
local function eachKey(text, fn, a, b)
    for token in tostring(text or ""):gmatch("[^,]+") do
        token = token:match("^%s*(.-)%s*$")
        local id = tonumber(token)
        if id then
            local name, _, tex = GetSpellInfo(id)
            if name then fn(name, tex, a, b) end
            fn(id, nil, a, b)
        elseif token ~= "" then
            fn(token, nil, a, b)
        end
    end
end

local function addEntry(key, tex, map, entry)
    map[key] = map[key] or entry
    if map == A.harmInd then A.anyHarm[key] = true else A.anyHelp[key] = true end
    if type(key) == "number" then entry.id = entry.id or key end
    if tex then entry.icon = entry.icon or tex end
end
local function fill(map, text, entry)
    eachKey(text, addEntry, map, entry)
end
-- A present buff the indications already show stays out of the buff stack: no aura in both stacks.
local function addBuff(key, tex, map, entry)
    if A.helpInd[key] then return end
    addEntry(key, tex, map, entry)
end

local function addFamily(key, tex, entry)
    local list = A.famOf[key]
    if not list then
        list = {}
        A.famOf[key] = list
    end
    for i = 1, #list do
        if list[i] == entry.slot then return end
    end
    list[#list + 1] = entry.slot
    A.anyHelp[key] = true
    if tex then entry.icon = entry.icon or tex end
end

-- The settings of the unified stack, read once here (no string building on the hot paths).
local function stackConf(s, prefix, out)
    out.on = s[prefix] and true or false
    out.size = tonumber(s[prefix .. "Size"]) or 14
    local fsc = tonumber(s[prefix .. "FirstScale"])
    out.firstScale = (fsc and fsc > 0) and fsc or 1.25
    out.max = tonumber(s[prefix .. "Max"]) or 5
    out.fill = s[prefix .. "Fill"] or "down"
    out.warn = s[prefix .. "Warn"] or "glow"
    out.mode = s[prefix .. "WarnMode"] or "min"
    out.sec = tonumber(s[prefix .. "WarnSec"]) or 3
    out.pct = tonumber(s[prefix .. "WarnPct"]) or 25
    out.timer = s[prefix .. "Timer"] and true or false
    out.stacks = s[prefix .. "Stacks"] ~= false
    out.anchor = s[prefix .. "Anchor"] or "BOTTOMLEFT"
    local x, y = tonumber(s[prefix .. "X"]), tonumber(s[prefix .. "Y"])
    out.x = x ~= nil and x or 2
    out.y = y ~= nil and y or 2
    out.grow = s[prefix .. "Grow"] or "RIGHT"
    return out
end
A.indConf = {}
A.StackConf = stackConf

-- An entry with `spec` (talent tree 1-3 of its preset) is active only while that tree has the most points; tree 0
-- (no talents yet) and entries without `spec` are always active. Roles are never worked out.
-- A preset entry carries its class (several classes can share one profile): it works only for that class. Entries
-- the user added have no class and work for everyone.
function A.Active(e, tree, class)
    if e.class and class and e.class ~= class then return false end
    local spec = tonumber(e.spec) or 0
    return spec == 0 or (tree or 0) == 0 or spec == tree
end

A.PWS_IDS = { [17] = true, [592] = true, [600] = true, [3747] = true, [6065] = true, [6066] = true,
    [10898] = true, [10899] = true, [10900] = true, [10901] = true, [25217] = true, [25218] = true,
    [48065] = true, [48066] = true }
A.WS_ID = 6788

function A.Rebuild(s)
    s = s or GF.s
    if not s then return end
    A.version = A.version + 1
    local P = GF.Presets
    local ind, miss = A.ind, A.miss
    for i = #ind, 1, -1 do ind[i] = nil end
    for i = #miss, 1, -1 do miss[i] = nil end
    clear(A.helpInd)
    clear(A.harmInd)
    clear(A.famOf)
    clear(A.anyHelp)
    clear(A.anyHarm)
    stackConf(s, "gfInd", A.indConf)
    local tree = Suite.PrimaryTree and Suite.PrimaryTree() or 0
    local _, class = UnitClass("player")
    A.tree, A.class = tree, class
    A.pwsOn = s.gfPws and true or false
    A.pwsMine = s.gfPwsMine and true or false
    A.pwsName = GetSpellInfo and GetSpellInfo(17) or nil
    A.wsName = GetSpellInfo and GetSpellInfo(6788) or nil
    local showMissing = s.gfMissingBuffs ~= false
    if A.indConf.on and type(s.gfIndications) == "table" then
        for _, e in ipairs(s.gfIndications) do
            if type(e) == "table" and e.enabled ~= false and A.Active(e, tree, class) then
                local shape = e.shape and e.shape ~= "icon" and e.shape or nil
                local scale = tonumber(e.scale)
                if not scale or scale <= 0 or scale == 1 then scale = nil end
                if e.missing then
                    if showMissing then
                        local family = P and P.families[e.family or e.spell]
                        local entry = { order = #miss + 1, key = e.family or tostring(e.spell),
                            mana = family and family.mana, combatOff = e.combatOff, missing = true,
                            shape = shape, color = shape and e.color or nil, scale = scale }
                        if entry.combatOff == nil then entry.combatOff = family and family.combatOff or false end
                        miss[#miss + 1] = entry
                        entry.slot = #miss
                        eachKey(family and table.concat(family.ids, ",") or e.spell, addFamily, entry)
                    end
                else
                    local entry = { order = #ind + 1, mine = e.mine and true or false, harm = e.harmful and true or false,
                        def = e.def and true or false, glow = e.glow, shape = shape, color = shape and e.color or nil,
                        scale = scale }
                    ind[#ind + 1] = entry
                    fill(entry.harm and A.harmInd or A.helpInd, e.spell, entry)
                end
            end
        end
    end
    if A.indConf.on and s.gfBossDebuffs ~= false then
        local entry = { order = 1000, harm = true, boss = true }
        ind[#ind + 1] = entry
        fill(A.harmInd, s.gfBossList, entry)
    end
    -- Dispel types shown: mine (when I dispel anything) or all four; as a mask 1/2/4/8.
    local mine, any = s.gfDispelMine ~= false, false
    if mine then
        for _, kind in ipairs(A.TYPES) do
            if Suite.CanDispel(kind) then any = true end
        end
    end
    for _, kind in ipairs(A.TYPES) do A.show[kind] = not (mine and any) or Suite.CanDispel(kind) end
    A.dispelOn = s.gfDispel and true or false
    A.typeIcons = (s.gfDispel or s.gfDispelIcons) and true or false
    A.harmEmpty = next(A.harmInd) == nil
    A.needDebuffs = A.dispelOn or A.typeIcons or not A.harmEmpty or A.pwsOn
    A.needBuffs = next(A.anyHelp) ~= nil or #miss > 0 or A.pwsOn
    -- Missing buffs shrink (0.7) or go in combat: only then does combat change a drawing.
    A.combatSensitive = #miss > 0
    -- Something besides drinking wants auras: the aura events stay on in combat.
    A.wanted = A.needDebuffs or A.needBuffs
    A.specKey = A.SpecKey()
end

function A.SpecKey()
    local tree = Suite.PrimaryTree and Suite.PrimaryTree() or 0
    local mask = 0
    for i, kind in ipairs(A.TYPES) do
        if Suite.CanDispel and Suite.CanDispel(kind) then mask = mask + 2 ^ (i - 1) end
    end
    return tree * 16 + mask
end

---------------------------------------------------------------------------------------------------
-- Pure helpers (tests)
---------------------------------------------------------------------------------------------------
-- The type of the gradient (priority) among the present types shown.
function A.PickType(has, show)
    for _, kind in ipairs(A.TYPES) do
        if has[kind] and show[kind] then return kind end
    end
end

-- "Mine": cast by the player or the player's vehicle (not the pet).
local function mineCaster(caster)
    return caster == "player" or caster == "vehicle"
end
A.MineCaster = mineCaster

-- The dispel mask 1/2/4/8 (magic, curse, disease, poison) -> the gradient type and the type icons, made once.
A.MASK_KIND, A.MASK_TYPES = {}, {}
for mask = 0, 15 do
    local list = {}
    for i, kind in ipairs(A.TYPES) do
        if floor(mask / 2 ^ (i - 1)) % 2 == 1 then list[#list + 1] = kind end
    end
    A.MASK_KIND[mask], A.MASK_TYPES[mask] = list[1], list
end

-- Order of an entry in the unified stack (debuffs -> defensives -> regular indications/HoTs -> missing buffs).
local function indRank(e)
    if e.harm then return e.glow == false and 1 or 0 end
    if e.def then return 2 end
    if not e.missing then return 3 end
    return 4
end
local function indBefore(a, c, byList)
    local ra, rc = indRank(a), indRank(c)
    if ra ~= rc then return ra < rc end
    if not byList and not a.missing and a.start ~= c.start then return a.start > c.start end
    return a.order < c.order
end
A.IndBefore = indBefore

function A.Sort(list, n, before, flag)
    for i = 2, n do
        local item = list[i]
        local j = i - 1
        while j >= 1 and before(item, list[j], flag) do
            list[j + 1] = list[j]
            j = j - 1
        end
        list[j + 1] = item
    end
end

---------------------------------------------------------------------------------------------------
-- The walk
---------------------------------------------------------------------------------------------------
local has = {}

-- A reused slot of a button's array (no tables after the first walks).
local function slot(list, n)
    local e = list[n]
    if not e then
        e = {}
        list[n] = e
    end
    return e
end

-- Start of an aura for "newest first": expiration - duration, else first seen on this button; a refresh (the
-- start moves) or more stacks make it new. Worked out once per walk and name (an aura may be in two stacks).
local function startOf(b, name, count, duration, expiration, now)
    local seen = b.auraSeen
    local walkN = b.walkN
    local timed = duration and duration > 0 and expiration and expiration > 0
    local aExp, aDur = b.auraExp, b.auraDur
    if seen[name] == walkN then
        local prevExp = aExp[name]
        if timed and prevExp and aDur[name] == duration then
            local diff = expiration - prevExp
            if diff < 0 then diff = -diff end
            if diff <= 0.35 then expiration = prevExp end
        end
        return b.auraStart[name], expiration
    end
    local first, counts = b.auraFirst, b.auraCount
    local isOld = seen[name] == walkN - 1
    if not isOld then
        first[name] = not timed and now or nil
    elseif (counts[name] or 0) < (count or 0) then
        first[name] = now   -- more stacks: new
    end
    seen[name] = walkN
    counts[name] = count or 0
    local bump = first[name]
    local start
    if timed then
        local prevExp = aExp[name]
        if isOld and prevExp and aDur[name] == duration then
            local diff = expiration - prevExp
            if diff < 0 then diff = -diff end
            if diff <= 0.35 then expiration = prevExp end
        end
        aExp[name], aDur[name] = expiration, duration
        start = expiration - duration
        if bump and bump > start then start = bump end
    else
        aExp[name], aDur[name] = nil, nil
        start = bump or now
    end
    b.auraStart[name] = start
    return start, expiration
end

local function put(e, entry, name, icon, count, duration, expiration, start, id)
    e.entry, e.name, e.icon, e.count, e.duration, e.expiration = entry, name, icon, count or 0, duration or 0,
        expiration or 0
    e.start, e.id, e.order, e.harm, e.glow, e.def = start, id or entry.id, entry.order, entry.harm, entry.glow,
        entry.def
    e.missing, e.key, e.boss = entry.missing, entry.key, entry.boss
    e.shape, e.color, e.scale = entry.shape, entry.color, entry.scale
end

local function mix(sig, value)
    return (sig * 31 + value) % 2147483647
end

-- Signature of the drawn part of a sorted list: only the first conf.max entries count.
local function listSig(list, n, conf, extra)
    local sig = A.version * 8 + extra
    local count = conf.on and (n < conf.max and n or conf.max) or 0
    for i = 1, count do
        local e = list[i]
        sig = mix(sig, e.order * 4 + (e.missing and 1 or 0) + (e.harm and 2 or 0))
        sig = mix(sig, (e.count or 0) * 7919 + floor((e.expiration or 0) * 2 + 0.5))
    end
    return mix(sig, count)
end
A.ListSig = listSig

-- One walk of the button (GF.Update, flag dAura). Returns true when the auras were really walked.
function A.Walk(b, s, now)
    if A.builtFor ~= GF.version then
        A.builtFor = GF.version
        A.Rebuild(s)
    end
    local unit = b.disp or b.unit
    if not b.auraSeen then
        b.auraSeen, b.auraFirst, b.auraCount, b.auraStart, b.auraExp, b.auraDur, b.fam, b.indE =
            {}, {}, {}, {}, {}, {}, {}, {}
        b.walkN = 0
    end
    b.walkN = b.walkN + 1
    local alive = UnitExists(unit) and not UnitIsDeadOrGhost(unit) and (b.isPet or not UnitIsConnected
        or UnitIsConnected(b.unit)) and true or false
    local combat = GF.inCombat and true or false
    local drinkCheck = alive and s.rfDrink and not combat and not b.isPet and not UnitAffectingCombat(b.unit)
        and (not s.rfDrinkManaOnly or UnitPowerType(b.unit) == 0)
    local walked, drinking = false, false
    local nI = 0
    local pwsDur, pwsExp, pwsMine, wsDur, wsExp
    has.Magic, has.Curse, has.Disease, has.Poison = nil, nil, nil, nil
    local indE, walkN = b.indE, b.walkN
    if alive and A.needDebuffs then
        walked = true
        local harm, any, look = A.harmInd, A.anyHarm, not A.harmEmpty
        for i = 1, 40 do
            local name, _, icon, count, kind, duration, expiration, caster, _, _, id = UnitDebuff(unit, i)
            if not name then break end
            if kind then has[kind] = true end
            if A.pwsOn and (id == A.WS_ID or (A.wsName and name == A.wsName)) then
                local _, exp = startOf(b, name, count, duration, expiration, now)
                wsDur, wsExp = duration, exp
            end
            if look and (any[name] or (id and any[id])) then
                local entry = harm[name] or harm[id]
                if entry and (not entry.mine or mineCaster(caster)) then
                    nI = nI + 1
                    local start, exp = startOf(b, name, count, duration, expiration, now)
                    put(slot(indE, nI), entry, name, icon, count, duration, exp, start, id)
                end
            end
        end
    end
    if alive and (A.needBuffs or drinkCheck) then
        walked = true
        local any, help, famOf, fam = A.anyHelp, A.helpInd, A.famOf, b.fam
        for i = 1, 40 do
            local name, _, icon, count, _, duration, expiration, caster, _, _, id = UnitBuff(unit, i)
            if not name then break end
            if A.pwsOn and (A.PWS_IDS[id] or (A.pwsName and name == A.pwsName)) then
                local isMine = mineCaster(caster)
                if isMine or not A.pwsMine then
                    local _, exp = startOf(b, name, count, duration, expiration, now)
                    pwsDur, pwsExp, pwsMine = (duration and duration > 0) and duration or -1, exp, isMine
                end
            end
            if any[name] or (id and any[id]) then
                local entry = help[name] or (id and help[id])
                if entry and (not entry.mine or mineCaster(caster)) then
                    nI = nI + 1
                    local start, exp = startOf(b, name, count, duration, expiration, now)
                    put(slot(indE, nI), entry, name, icon, count, duration, exp, start, id)
                end
                local slots = famOf[name] or (id and famOf[id])
                if slots then
                    for k = 1, #slots do fam[slots[k]] = walkN end
                end
            end
            if drinkCheck and not drinking and Suite.IsDrinkAura(name, id) then drinking = true end
        end
    end
    -- Missing buffs: alive and connected players only (not in a vehicle), mana families on mana classes, some
    -- out of combat only.
    if alive and not b.isPet and not b.inVehicle and A.indConf.on and s.gfMissingBuffs ~= false
        and not (combat and s.gfMissingOutOfCombat) then
        local fam, manaUser = b.fam, GF.MANA_CLASSES[b.class or ""]
        for k, entry in ipairs(A.miss) do
            if fam[k] ~= walkN and (not entry.mana or manaUser) and not (combat and entry.combatOff) then
                nI = nI + 1
                put(slot(indE, nI), entry, entry.key, entry.icon, 0, 0, 0, 0, nil)
            end
        end
    end
    -- The dispel mask of the types shown.
    local mask = 0
    if has.Magic and A.show.Magic then mask = mask + 1 end
    if has.Curse and A.show.Curse then mask = mask + 2 end
    if has.Disease and A.show.Disease then mask = mask + 4 end
    if has.Poison and A.show.Poison then mask = mask + 8 end
    if mask ~= b.dispelMask then
        local started = GF.PerfStart()
        A.DrawDispel(b, s, mask)
        GF.PerfStop("dispel", started)
    end
    b.drinking = drinking
    GF.DrawDrink(b, s, drinking)   -- its own cache (the mana % changes without any aura change)
    b.indN = nI
    local started = GF.PerfStart()
    A.Sort(indE, nI, indBefore, s.gfIndOrder == "list")
    local indSig = listSig(indE, nI, A.indConf, (A.combatSensitive and combat) and 1 or 0)
    if indSig ~= b.indSig then
        b.indSig = indSig
        GF.Stacks.Draw(b, b.indStack, indE, nI, A.indConf, now)
        GF.Stacks.FitName(b, s)
        GF.Stacks.Glow(b)
    end
    if A.pwsOn then
        GF.Stacks.DrawPws(b, pwsDur, pwsExp, wsDur, wsExp, now, false, pwsMine)
    elseif b.pws and b.pws.vis then
        GF.Stacks.ClearPws(b)
    end
    GF.PerfStop("stacks", started)
    return walked
end

---------------------------------------------------------------------------------------------------
-- Dispel gradient (full width of the health area, lost part too) and the type icons
---------------------------------------------------------------------------------------------------
function A.Build(b)
    local frame = CreateFrame("Frame", nil, b)
    frame:EnableMouse(false)
    frame:SetFrameLevel(b:GetFrameLevel() + 2)
    frame:SetAllPoints(b.health)
    b.dispelFrame = frame
    b.dispel = frame:CreateTexture(nil, "ARTWORK")
    b.dispel:Hide()
    local icons = CreateFrame("Frame", nil, b.over)
    icons:EnableMouse(false)
    icons:Hide()
    b.dispelIcons = icons
    b.types = {}
    for i = 1, 4 do
        local icon = icons:CreateTexture(nil, "OVERLAY")
        icon:Hide()
        b.types[i] = icon
    end
end

function A.Style(b, s)
    b.dispelKind, b.dispelMask, b.typesShown, b.indSig = nil, nil, nil, nil
    for i = 1, 4 do b.types[i].kind = nil end
    b.dispel:ClearAllPoints()
    if s.gfDispelHeight == "half" then
        b.dispel:SetPoint("TOPLEFT", b.health, "LEFT", 0, 0)
        b.dispel:SetPoint("BOTTOMRIGHT", b.health, "BOTTOMRIGHT", 0, 0)
    else
        b.dispel:SetAllPoints(b.health)
    end
    local size = tonumber(s.gfDispelIconSize) or 12
    local anchor = s.gfDispelIconAnchor or "TOPRIGHT"
    local dx = tonumber(s.gfDispelIconX)
    local dy = tonumber(s.gfDispelIconY)
    dx = dx ~= nil and dx or -2
    dy = dy ~= nil and dy or -2
    b.dispelIconSize = size
    b.dispelIcons:ClearAllPoints()
    b.dispelIcons:SetPoint(anchor, b.health, anchor, dx, dy)
    b.dispelIcons:SetHeight(size)
    b.dispelIcons:SetWidth(size)
    local right = anchor:find("RIGHT") ~= nil
    for i = 1, 4 do
        local icon = b.types[i]
        icon:SetWidth(size)
        icon:SetHeight(size)
        icon:ClearAllPoints()
        if right then
            icon:SetPoint("TOPRIGHT", b.dispelIcons, "TOPRIGHT", -(i - 1) * (size + 1), 0)
        else
            icon:SetPoint("TOPLEFT", b.dispelIcons, "TOPLEFT", (i - 1) * (size + 1), 0)
        end
    end
    GF.Stacks.Style(b, s)
end

function A.DrawDispel(b, s, mask)
    b.dispelMask = mask
    local kind = A.dispelOn and A.MASK_KIND[mask] or nil
    if kind ~= b.dispelKind then
        b.dispelKind = kind
        if kind then
            local c = A.COLORS[kind]
            local alpha = tonumber(s.gfDispelAlpha) or 0.8
            -- the texture first, then the gradient; no SetVertexColor after it (it resets the gradient)
            b.dispel:SetTexture(WHITE)
            b.dispel:SetGradientAlpha("VERTICAL", c[1], c[2], c[3], alpha, c[1], c[2], c[3], 0)
        end
        GF.Shown(b.dispel, kind ~= nil)
    end
    local list = A.typeIcons and A.MASK_TYPES[mask] or A.MASK_TYPES[0]
    local n = #list
    for i = 1, n do
        local icon, t = b.types[i], list[i]
        if icon.kind ~= t then
            icon.kind = t
            Suite.RaidCell(icon, t)
        end
        GF.Shown(icon, true)
    end
    for i = n + 1, 4 do GF.Shown(b.types[i], false) end
    local sz = b.dispelIconSize or 12
    b.dispelIcons:SetWidth(n > 0 and (n * sz + (n - 1)) or sz)
    GF.Shown(b.dispelIcons, n > 0)
    b.typesShown = n > 0
end

-- The button left the screen or changed its player: stacks and glows go (unless keepVisible), next walk draws again.
function A.Reset(b, keepVisible)
    b.indSig, b.drinking = nil, nil
    if b.auraSeen then
        clear(b.auraSeen)
        clear(b.auraFirst)
        clear(b.auraCount)
        clear(b.auraStart)
        clear(b.auraExp)
        clear(b.auraDur)
    end
    if not keepVisible and b.indStack then
        GF.Stacks.Draw(b, b.indStack, b.indE, 0, A.indConf, 0)
        GF.Stacks.Glow(b)
        GF.Stacks.ClearPws(b)
    end
end

-- /fuigroup: the stack of one button, ASCII (spell ids, family keys).
function A.Describe(b)
    local function list(arr, n)
        local out = {}
        for i = 1, n or 0 do
            local e = arr[i]
            out[i] = (e.missing and ("missing:" .. tostring(e.key)) or tostring(e.id or "?"))
                .. (e.harm and "(debuff)" or "")
        end
        return #out > 0 and table.concat(out, " ") or "-"
    end
    local types = {}
    for i = 1, 4 do
        if b.types and b.types[i]:IsShown() then types[#types + 1] = tostring(b.types[i].kind) end
    end
    return ("auras: dispel=%s types=%s drinking=%s | indications: %s"):format(tostring(b.dispelKind or "-"),
        #types > 0 and table.concat(types, ",") or "-", b.drinking and "yes" or "no", list(b.indE, b.indN))
end
