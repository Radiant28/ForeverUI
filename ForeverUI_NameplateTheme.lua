-- ForeverUI Nameplate Theme Renderer: borders (classic/pixel/rounded), gradients, target markers,
-- focus patterns, health text, caster highlight, debuff bar coloring, Kick + Tick, pandemic timers, and icons.
local _, ui = ...
ui.wfn = ui.wfn or {}
local wfn = ui.wfn

local L = ui.L or function(ru, en) return (GetLocale and GetLocale() == "ruRU") and ru or en end
local Theme = {}
wfn.Theme = Theme
ui.NameplateTheme = Theme

local WHITE = [[Interface\Buttons\WHITE8X8]]
local FONT  = [[Fonts\FRIZQT__.TTF]]
local THEME_ART = [[Interface\AddOns\ForeverUI\Art\Nameplates\Theme\]]
local ELITE_GOLD   = THEME_ART .. "elite-gold"
local ELITE_SILVER = THEME_ART .. "elite-silver"

local knownCasters = {}

local function isCaster(view)
    return view and (view.casterCast or knownCasters[view.identityGUID])
end

-- The 3.3.5 quest log exposes kill objectives as localized text. Rebuild once after a log update.
local questTargets
function Theme.InvalidateQuestTargets()
    questTargets = nil
end

local function pendingKillName(text)
    -- A kill counter can reach its quota before the objective flag updates.
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    local start, _, current, required = text:find("(%d+)%s*/%s*(%d+)%s*$")
    if start and tonumber(current) >= tonumber(required) then return nil end
    local label = start and text:sub(1, start - 1):gsub("%s*:?%s*$", "") or text
    -- Use the client's own kill objective template when available, including localized word order.
    local format = QUEST_MONSTERS_KILLED
    if type(format) == "string" then
        local prefix, suffix = format:match("^(.-)%%s(.-)%%d")
        if prefix then
            suffix = suffix:gsub("%s*:?%s*$", "")
            if label:sub(1, #prefix) == prefix and (#suffix == 0 or label:sub(-#suffix) == suffix) then
                return label:sub(#prefix + 1, #label - #suffix)
            end
        end
    end
    return label:gsub(" slain$", ""):gsub(" killed$", ""):gsub("^Убито%s*:?%s*", "")
end

local function questTarget(name)
    if not name or not GetNumQuestLogEntries or not GetNumQuestLeaderBoards or not GetQuestLogLeaderBoard then return false end
    if not questTargets then
        questTargets = {}
        for i = 1, GetNumQuestLogEntries() do
            local _, _, _, _, header, _, complete = GetQuestLogTitle(i)
            if not header and (not complete or complete == 0) then
                for j = 1, GetNumQuestLeaderBoards(i) or 0 do
                    local text, kind, done = GetQuestLogLeaderBoard(j, i)
                    if text and kind == "monster" and (not done or done == 0) then
                        local target = pendingKillName(text)
                        if target then questTargets[target] = true end
                    end
                end
            end
        end
    end
    return questTargets[name] == true
end

local function getData() return wfn.Data end

local function getProfile()
    local Data = getData()
    if Data and Data.GetProfile then
        return Data.GetProfile(wfn.db)
    end
    return nil
end

local function unitKey(friendly, isPlayer)
    if friendly then
        return isPlayer and "friendlyplayer" or "friendlynpc"
    end
    return isPlayer and "enemyplayer" or "enemynpc"
end

local function findByKey(list, key)
    if not list or not key then return nil end
    for _, item in ipairs(list) do
        if item.key == key then return item end
    end
    return nil
end

local function shortNumber(v)
    if v >= 1e6 then
        return string.format("%.1fM", v / 1e6)
    elseif v >= 1e3 then
        return string.format("%.1fk", v / 1e3)
    end
    return tostring(math.floor(v + 0.5))
end

local function setVisible(region, shown)
    if not region then return end
    if shown then region:Show() else region:Hide() end
end

function Theme.SetAnchor(region, anchor, rel)
    if not (region and rel) then return end
    local Data = getData()
    local sideIdx = (anchor and anchor.side) or 9
    local sides = Data and Data.ANCHOR_SIDES
    local side = (sides and sides[sideIdx]) or (sides and sides[9]) or { "CENTER", "CENTER" }
    local just = Data and Data.JUSTIFY_FOR_SIDE and Data.JUSTIFY_FOR_SIDE[sideIdx] or "CENTER"
    region:ClearAllPoints()
    region:SetPoint(side[1], rel, side[2], (anchor and anchor.x) or 0, (anchor and anchor.y) or 0)
    if region.SetJustifyH then region:SetJustifyH(just) end
end

function Theme.AnchorElite(icon, anchor, health, levelBox)
    -- The stock offset centers a 22px dragon. Keep that center at any size, and respect custom anchors.
    if levelBox and (not anchor or (anchor.side == 7 and anchor.x == 11 and anchor.y == -11)) then
        icon:ClearAllPoints()
        icon:SetPoint("CENTER", levelBox, "TOPRIGHT", 0, 0)
    else
        Theme.SetAnchor(icon, anchor, levelBox or health)
    end
end

-- ---------------------------------------------------------------------------
-- Analytical Zero-Allocation Icon Collision Solver
-- Static icons remain at their exact configured anchors; dynamic/pop-up icons
-- shift outward along their anchor edge with a 2px gap whenever overlapping.
-- ---------------------------------------------------------------------------
local PUSH_DIR = {
    [1]  = {  1,  0 }, -- Top Left -> push right
    [2]  = { -1,  0 }, -- Left -> push left
    [3]  = {  1,  0 }, -- Bottom Left -> push right
    [4]  = {  0, -1 }, -- Bottom -> push down
    [5]  = { -1,  0 }, -- Bottom Right -> push left
    [6]  = {  1,  0 }, -- Right -> push right
    [7]  = { -1,  0 }, -- Top Right -> push left
    [8]  = {  0,  1 }, -- Top -> push up
    [9]  = {  0,  1 },
    [10] = {  0,  1 },
    [11] = {  0,  1 },
    [12] = {  0,  1 },
    [13] = {  0,  1 },
}

-- Anchor offsets in health-bar-local coordinates [0..barW, 0..barH]
local function computeBox(side, ox, oy, w, h, barW, barH)
    local x1, y1
    if side == 1 then x1, y1 = ox, barH + oy
    elseif side == 2 then x1, y1 = ox - w, (barH - h) * 0.5 + oy
    elseif side == 3 then x1, y1 = ox, oy - h
    elseif side == 4 then x1, y1 = (barW - w) * 0.5 + ox, oy - h
    elseif side == 5 then x1, y1 = barW + ox - w, oy - h
    elseif side == 6 then x1, y1 = barW + ox, (barH - h) * 0.5 + oy
    elseif side == 7 then x1, y1 = barW + ox - w, barH + oy
    elseif side == 8 then x1, y1 = (barW - w) * 0.5 + ox, barH + oy
    elseif side == 10 then x1, y1 = ox, (barH - h) * 0.5 + oy
    elseif side == 11 then x1, y1 = barW + ox - w, (barH - h) * 0.5 + oy
    elseif side == 12 then x1, y1 = (barW - w) * 0.5 + ox, barH + oy - h
    elseif side == 13 then x1, y1 = (barW - w) * 0.5 + ox, oy
    else x1, y1 = (barW - w) * 0.5 + ox, (barH - h) * 0.5 + oy end
    return x1, y1, x1 + w, y1 + h
end

local placedBoxes = {}
local tmpAnchor = { side = 9, x = 0, y = 0 }
local scratchItems = {}

local function getItemSize(it)
    local r = it.region
    local w = it.w or (r.GetStringWidth and r:GetStringWidth()) or (r.GetWidth and r:GetWidth()) or 16
    local h = it.h or (r.GetStringHeight and r:GetStringHeight()) or (r.GetHeight and r:GetHeight()) or 16
    if w <= 0 then w = 16 end
    if h <= 0 then h = 16 end
    return w, h
end

function Theme.ResolveIconCollisions(items, rel, barW, barH, gap)
    if not (items and rel) then return 0 end
    gap = gap or 2
    barW = barW or 186
    barH = barH or 17
    local nPlaced = 0

    -- Pass 1: Static icons stay at their exact configured anchors
    for i = 1, #items do
        local it = items[i]
        if it and not it.dynamic and it.region and it.anchor then
            local side = it.anchor.side or 9
            local ox, oy = it.anchor.x or 0, it.anchor.y or 0
            local w, h = getItemSize(it)
            local x1, y1, x2, y2 = computeBox(side, ox, oy, w, h, barW, barH)
            nPlaced = nPlaced + 1
            local b = placedBoxes[nPlaced]
            if not b then b = {}; placedBoxes[nPlaced] = b end
            b.x1, b.y1, b.x2, b.y2 = x1, y1, x2, y2
            it.outX, it.outY = ox, oy
        end
    end

    -- Pass 2: Dynamic icons shift outward along their anchor edge when overlapping
    for i = 1, #items do
        local it = items[i]
        if it and it.dynamic and it.region and it.anchor then
            local side = it.anchor.side or 9
            local ox, oy = it.anchor.x or 0, it.anchor.y or 0
            local w, h = getItemSize(it)
            local dir = PUSH_DIR[side] or PUSH_DIR[9]
            local dx, dy = dir[1], dir[2]
            local x1, y1, x2, y2 = computeBox(side, ox, oy, w, h, barW, barH)

            for _ = 1, 12 do
                local hit = nil
                for j = 1, nPlaced do
                    local b = placedBoxes[j]
                    if x1 < b.x2 + gap and x2 + gap > b.x1 and y1 < b.y2 + gap and y2 + gap > b.y1 then
                        hit = b
                        break
                    end
                end
                if not hit then break end
                local shiftX, shiftY = 0, 0
                if dx < 0 then
                    shiftX = (hit.x1 - gap) - x2
                elseif dx > 0 then
                    shiftX = (hit.x2 + gap) - x1
                elseif dy > 0 then
                    shiftY = (hit.y2 + gap) - y1
                elseif dy < 0 then
                    shiftY = (hit.y1 - gap) - y2
                end
                if shiftX == 0 and shiftY == 0 then break end
                ox, oy = ox + shiftX, oy + shiftY
                x1, y1, x2, y2 = x1 + shiftX, y1 + shiftY, x2 + shiftX, y2 + shiftY
            end

            tmpAnchor.side, tmpAnchor.x, tmpAnchor.y = side, ox, oy
            Theme.SetAnchor(it.region, tmpAnchor, rel)
            it.outX, it.outY = ox, oy

            nPlaced = nPlaced + 1
            local b = placedBoxes[nPlaced]
            if not b then b = {}; placedBoxes[nPlaced] = b end
            b.x1, b.y1, b.x2, b.y2 = x1, y1, x2, y2
        end
    end
    return nPlaced
end

local function pushItem(n, region, anchor, dynamic, w, h)
    if not (region and anchor and region.IsShown and region:IsShown()) then return n end
    n = n + 1
    local it = scratchItems[n]
    if not it then it = {}; scratchItems[n] = it end
    it.region, it.anchor, it.dynamic, it.w, it.h = region, anchor, dynamic, w, h
    return n
end

function Theme.LayoutPlateIcons(view, uCfg, ind, barW, barH)
    local t = view and view.theme
    if not (t and uCfg and view.health) then return end
    local ex = view.extras
    local tm = ind and ind.targetMarker
    local sig = (wfn.revision or 0)
        .. ":" .. (view.raid and view.raid:IsShown() and 1 or 0)
        .. (t.classIcon:IsShown() and 1 or 0)
        .. (t.typeIcon:IsShown() and 1 or 0)
        .. (t.eliteIcon:IsShown() and 1 or 0)
        .. (t.leftMarker:IsShown() and 1 or 0)
        .. (t.rightMarker:IsShown() and 1 or 0)
        .. (tm and tm.offset or 0) .. ":" .. (tm and tm.size or 0)
        .. (t.executeIcon:IsShown() and 1 or 0)
        .. math.floor(view.auraAbove or 0)
        .. (ex and ((ex.levelBox:IsShown() and math.floor(ex.levelBox:GetWidth() or 0) or 0)
            .. (ex.factionIcon:IsShown() and 1 or 0)
            .. (ex.combatIcon:IsShown() and 1 or 0)
            .. (ex.pvpIcon:IsShown() and 1 or 0)
            .. (ex.groupIcon:IsShown() and 1 or 0)
            .. (ex.serviceIcon:IsShown() and 1 or 0)
            .. (ex.petIcon:IsShown() and 1 or 0)
            .. (ex.threatText:IsShown() and 1 or 0)
            .. (ex.creatureText:IsShown() and 1 or 0)
            .. (ex.drSlots[1]:IsShown() and 1 or 0)
            .. (ex.drSlots[2]:IsShown() and 1 or 0)
            .. (ex.drSlots[3]:IsShown() and 1 or 0)) or "")
    if t._colSig == sig then return end
    t._colSig = sig

    local n = 0
    -- Static icons & overhead obstacles (name, auras)
    local nameSide = uCfg.name and uCfg.name.anchor and uCfg.name.anchor.side or 10
    local nameAbove = uCfg.name and uCfg.name.enabled ~= false and nameSide < 9
    if nameAbove and view.name then
        n = pushItem(n, view.name, uCfg.name.anchor, false, barW * 0.7, (uCfg.name.size or 12) + 2)
    end
    local auraH = view.auraAbove or 0
    if auraH > 0 and view.auraRow then
        local auraY = nameAbove and ((uCfg.name.anchor.y or 3) + (uCfg.name.size or 12) + 6) or 4
        n = pushItem(n, view.auraRow, { side = 1, x = 0, y = auraY }, false, barW, auraH)
    end
    if ex then
        n = pushItem(n, ex.levelBox, uCfg.level and uCfg.level.anchor or { side = 6, x = 4, y = 0 }, false,
            ex.levelBox:GetWidth(), ex.levelBox:GetHeight())
        n = pushItem(n, ex.factionIcon, uCfg.factionIcon and uCfg.factionIcon.anchor, false)
        n = pushItem(n, ex.groupIcon, uCfg.groupIcon and uCfg.groupIcon.anchor, false)
        n = pushItem(n, ex.creatureText, uCfg.creatureType and uCfg.creatureType.anchor, false)
    end
    n = pushItem(n, view.raid, uCfg.raidMark and uCfg.raidMark.anchor or DEF_ANCHOR_RAID, false)
    n = pushItem(n, t.classIcon, uCfg.classIcon and uCfg.classIcon.anchor or DEF_ANCHOR_CLASS, false)
    n = pushItem(n, t.typeIcon, uCfg.typeIcon and uCfg.typeIcon.anchor or DEF_ANCHOR_TYPE, false)
    if uCfg.eliteIcon then
        local esz = uCfg.eliteIcon.size or 22
        n = pushItem(n, t.eliteIcon, uCfg.eliteIcon.anchor or DEF_ANCHOR_TYPE, false, esz, esz)
    end

    -- Dynamic / pop-up icons
    if tm then
        local off = tm.offset or 2
        n = pushItem(n, t.leftMarker, { side = 2, x = -off, y = 0 }, true, tm.size or 16, tm.size or 16)
        n = pushItem(n, t.rightMarker, { side = 6, x = off, y = 0 }, true, tm.size or 16, tm.size or 16)
    end
    n = pushItem(n, t.executeIcon, uCfg.executeIcon and uCfg.executeIcon.anchor or DEF_ANCHOR_EXEC, true)
    if ex then
        n = pushItem(n, ex.serviceIcon, uCfg.serviceIcon and uCfg.serviceIcon.anchor, true)
        n = pushItem(n, ex.combatIcon, uCfg.combatIcon and uCfg.combatIcon.anchor, true)
        n = pushItem(n, ex.pvpIcon, uCfg.pvpIcon and uCfg.pvpIcon.anchor, true)
        n = pushItem(n, ex.petIcon, uCfg.petTarget and uCfg.petTarget.anchor, true)
        n = pushItem(n, ex.threatText, uCfg.threatText and uCfg.threatText.anchor, true, 30, 12)
        local drCfg = uCfg.dr
        if drCfg then
            local dAnchor = drCfg.anchor or { side = 2, x = -6, y = 0 }
            for i = 1, 3 do
                n = pushItem(n, ex.drSlots[i], dAnchor, true, drCfg.size or 20, drCfg.size or 20)
            end
        end
    end
    for i = n + 1, #scratchItems do scratchItems[i] = nil end
    Theme.ResolveIconCollisions(scratchItems, view.health, barW, barH, 2)
end

function Theme.GetUnitSize(friendly, isPlayer)
    local p = getProfile()
    local u = p and p.units and p.units[unitKey(friendly, isPlayer)]
    if u then return u.healthWidth, u.healthHeight end
end

function Theme.GetSubtitleConfig(friendly, isPlayer)
    local p = getProfile()
    local u = p and p.units and p.units[unitKey(friendly, isPlayer)]
    local g = u and u.guild
    if not g then return true, nil end
    return g.enabled ~= false, g.size
end

function Theme.IsNameInside(friendly, isPlayer)
    local p = getProfile()
    local u = p and p.units and p.units[unitKey(friendly, isPlayer)]
    local side = u and u.name and u.name.anchor and u.name.anchor.side
    return side and side >= 9 or false
end

local DEF_ANCHOR_HP    = { side = 11, x = -4, y = 0 }
local DEF_ANCHOR_RAID  = { side = 8, x = 0, y = 18 }
local DEF_ANCHOR_CLASS = { side = 2, x = -4, y = 0 }
local DEF_ANCHOR_TYPE  = { side = 6, x = 4, y = 0 }
local DEF_ANCHOR_EXEC  = { side = 6, x = 6, y = 0 }
local DEF_ANCHOR_ELITE = { side = 7, x = 11, y = -11 }

function Theme.CreateRing8(parent, layer)
    local r = {}
    for _, k in ipairs({ "tl", "tr", "bl", "br", "top", "bottom", "left", "right" }) do
        local tex = parent:CreateTexture(nil, layer or "BORDER")
        tex:Hide()
        r[k] = tex
    end
    return r
end

function Theme.HideRing8(ring)
    if not ring then return end
    for _, tex in pairs(ring) do tex:Hide() end
end

function Theme.LayoutRing8(ring, anchor, texPath, cornerPx, padPx, r, g, b, a)
    if not (ring and anchor) then return end
    local c = cornerPx or 8
    local pad = padPx or 2
    local u, v = 0.28, 0.72
    local tl, tr, bl, br = ring.tl, ring.tr, ring.bl, ring.br
    local top, bot, left, right = ring.top, ring.bottom, ring.left, ring.right

    for _, tex in pairs(ring) do
        tex:SetTexture(texPath)
        tex:SetVertexColor(r or 0, g or 0, b or 0, a or 1)
    end

    tl:SetTexCoord(0, u, 0, u); tr:SetTexCoord(v, 1, 0, u)
    bl:SetTexCoord(0, u, v, 1); br:SetTexCoord(v, 1, v, 1)
    top:SetTexCoord(u, v, 0, u); bot:SetTexCoord(u, v, v, 1)
    left:SetTexCoord(0, u, u, v); right:SetTexCoord(v, 1, u, v)

    tl:ClearAllPoints(); tl:SetSize(c, c); tl:SetPoint("TOPLEFT", anchor, "TOPLEFT", -pad, pad)
    tr:ClearAllPoints(); tr:SetSize(c, c); tr:SetPoint("TOPRIGHT", anchor, "TOPRIGHT", pad, pad)
    bl:ClearAllPoints(); bl:SetSize(c, c); bl:SetPoint("BOTTOMLEFT", anchor, "BOTTOMLEFT", -pad, -pad)
    br:ClearAllPoints(); br:SetSize(c, c); br:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", pad, -pad)

    top:ClearAllPoints(); top:SetPoint("TOPLEFT", tl, "TOPRIGHT"); top:SetPoint("BOTTOMRIGHT", tr, "BOTTOMLEFT")
    bot:ClearAllPoints(); bot:SetPoint("TOPLEFT", bl, "TOPRIGHT"); bot:SetPoint("BOTTOMRIGHT", br, "BOTTOMLEFT")
    left:ClearAllPoints(); left:SetPoint("TOPLEFT", tl, "BOTTOMLEFT"); left:SetPoint("BOTTOMRIGHT", bl, "TOPRIGHT")
    right:ClearAllPoints(); right:SetPoint("TOPLEFT", tr, "BOTTOMLEFT"); right:SetPoint("BOTTOMRIGHT", br, "TOPRIGHT")

    for _, tex in pairs(ring) do tex:Show() end
end

function Theme.StyleName(view, friendly, isPlayer, nameClass, reaction, onBar)
    local p = getProfile()
    local uKey = unitKey(friendly, isPlayer)
    local u = p and p.units and p.units[uKey]
    if not (view and view.name and u and u.name) then return false end
    local nc = u.name
    if nc.enabled == false then
        if view._tNameShown ~= false then
            view._tNameShown = false
            view.name:Hide()
        end
        return true
    end
    local sz = nc.size or 12
    local flags = nc.outline or "OUTLINE"
    local side = (nc.anchor and nc.anchor.side) or 10
    local rev = wfn.revision or 0
    local w = onBar and math.max(240, (u.healthWidth or 186) + 80)
        or (side == 10 and math.max(40, (u.healthWidth or 186) - 46) or math.max(220, (u.healthWidth or 186) + 60))

    if view._tNameRev ~= rev or view._tNameKey ~= uKey or view._tNameOnBar ~= (onBar and true or false) or view._tNameW ~= w then
        view._tNameRev = rev
        view._tNameKey = uKey
        view._tNameOnBar = onBar and true or false
        view._tNameW = w
        if view.nameFont ~= FONT or view.nameSize ~= sz or view.nameFlags ~= flags then
            view.nameFont, view.nameSize, view.nameFlags = FONT, sz, flags
            view.name:SetFont(FONT, sz, flags)
            view.name:SetHeight(sz + 4)
            view.name:SetShadowColor(0, 0, 0, 0.95)
            view.name:SetShadowOffset(1, -1)
        end
        view.name:SetWidth(w)
        if onBar then
            view.name:ClearAllPoints()
            view.name:SetPoint("CENTER", view, "CENTER", 0, 0)
            if view.name.SetJustifyH then view.name:SetJustifyH("CENTER") end
        else
            Theme.SetAnchor(view.name, nc.anchor, view.health)
        end
    end

    local r, g, b = 1, 1, 1
    local cc = (nc.useClassColor or onBar) and nameClass and RAID_CLASS_COLORS and RAID_CLASS_COLORS[nameClass]
    if cc then
        r, g, b = cc.r, cc.g, cc.b
    elseif reaction then
        r, g, b = reaction[1], reaction[2], reaction[3]
    elseif nc.color then
        r, g, b = nc.color[1] or 1, nc.color[2] or 1, nc.color[3] or 1
    end
    if view.nameR ~= r or view.nameG ~= g or view.nameB ~= b then
        view.nameR, view.nameG, view.nameB = r, g, b
        view.name:SetTextColor(r, g, b)
    end
    if view._tNameShown ~= true then
        view._tNameShown = true
        view.name:Show()
    end
    return true
end

local function makeBorderEdges(parent, layer)
    local edges = {}
    for _, side in ipairs({ "top", "bottom", "left", "right" }) do
        local tex = parent:CreateTexture(nil, layer or "BORDER")
        tex:SetTexture(WHITE)
        tex:Hide()
        edges[side] = tex
    end
    return edges
end

local function layoutBorderEdges(edges, anchor, size, r, g, b, a)
    if not edges then return end
    size = math.max(1, size or 1)
    edges.top:ClearAllPoints()
    edges.top:SetPoint("TOPLEFT", anchor, "TOPLEFT", -size, size)
    edges.top:SetPoint("TOPRIGHT", anchor, "TOPRIGHT", size, size)
    edges.top:SetHeight(size)

    edges.bottom:ClearAllPoints()
    edges.bottom:SetPoint("BOTTOMLEFT", anchor, "BOTTOMLEFT", -size, -size)
    edges.bottom:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", size, -size)
    edges.bottom:SetHeight(size)

    edges.left:ClearAllPoints()
    edges.left:SetPoint("TOPLEFT", anchor, "TOPLEFT", -size, 0)
    edges.left:SetPoint("BOTTOMLEFT", anchor, "BOTTOMLEFT", -size, 0)
    edges.left:SetWidth(size)

    edges.right:ClearAllPoints()
    edges.right:SetPoint("TOPRIGHT", anchor, "TOPRIGHT", size, 0)
    edges.right:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", size, 0)
    edges.right:SetWidth(size)

    for _, tex in pairs(edges) do
        tex:SetVertexColor(r or 0, g or 0, b or 0, a or 1)
        tex:Show()
    end
end

local function hideBorderEdges(edges)
    if not edges then return end
    for _, tex in pairs(edges) do tex:Hide() end
end

-- ---------------------------------------------------------------------------
-- Interrupt Cooldown Helper (WotLK 3.3.5a)
-- ---------------------------------------------------------------------------

local INTERRUPTS = { 6552, 72, 1766, 2139, 47528, 57994, 15487, 19647, 34490, 32747 }
local cachedKickSpell, kickSearched

function Theme.ResetInterrupt()
    kickSearched = nil
    cachedKickSpell = nil
end

function Theme.GetInterruptInfo()
    if not kickSearched then
        kickSearched = true
        cachedKickSpell = nil
        if IsSpellKnown and GetSpellInfo then
            for _, id in ipairs(INTERRUPTS) do
                if IsSpellKnown(id) then
                    cachedKickSpell = GetSpellInfo(id)
                    break
                end
            end
        end
    end
    if not cachedKickSpell or not GetSpellCooldown then
        return false, false, 0, 0
    end
    local start, duration, enabled = GetSpellCooldown(cachedKickSpell)
    if enabled == 0 or not start then
        return true, false, 0, 0
    end
    if start == 0 or duration == 0 or duration <= 1.5 then
        return true, true, 0, 0
    end
    local rem = (start + duration) - GetTime()
    if rem <= 0 then
        return true, true, 0, 0
    end
    return true, false, rem, duration
end

-- ---------------------------------------------------------------------------
-- View Initialization
-- ---------------------------------------------------------------------------

function Theme.InitView(view)
    if not view or view.theme then return view and view.theme end
    local health = view.health
    if not health then return nil end

    local borderFrame = CreateFrame("Frame", nil, health)
    borderFrame:SetAllPoints(health)
    borderFrame:SetFrameLevel((health:GetFrameLevel() or 1) + 1)

    local top = CreateFrame("Frame", nil, health)
    top:SetAllPoints(health)
    top:SetFrameLevel((health:GetFrameLevel() or 1) + 3)

    local bg = health:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture(WHITE)
    bg:SetAllPoints(health)
    bg:SetVertexColor(0.17, 0.17, 0.17, 0.92)
    bg:Hide()

    local gradient = health:CreateTexture(nil, "ARTWORK")
    gradient:SetTexture(WHITE)
    gradient:SetAllPoints(health)
    if gradient.SetGradientAlpha then
        gradient:SetGradientAlpha("VERTICAL", 0, 0, 0, 0.35, 0, 0, 0, 0)
    else
        gradient:SetVertexColor(0, 0, 0, 0.15)
    end

    local targetOverlay = health:CreateTexture(nil, "ARTWORK")
    targetOverlay:SetTexture(WHITE)
    targetOverlay:SetBlendMode("ADD")
    local barTex = health.GetStatusBarTexture and health:GetStatusBarTexture()
    targetOverlay:SetAllPoints(barTex or health)
    targetOverlay:Hide()

    local glowParent = (view.chrome and view.chrome.under) or health
    local targetGlow = glowParent:CreateTexture(nil, "BACKGROUND")
    targetGlow:SetTexture(THEME_ART .. "glow-round")
    targetGlow:SetBlendMode("ADD")
    targetGlow:Hide()

    local focusTex = health:CreateTexture(nil, "OVERLAY")
    focusTex:SetAllPoints(health)
    focusTex:Hide()

    local pixelBorder = makeBorderEdges(borderFrame, "BORDER")
    local roundRing = Theme.CreateRing8(borderFrame, "BORDER")

    local execLine = top:CreateTexture(nil, "OVERLAY")
    execLine:SetTexture(WHITE)
    execLine:SetWidth(2)
    execLine:Hide()

    local leftMarker = top:CreateTexture(nil, "OVERLAY")
    leftMarker:Hide()
    local rightMarker = top:CreateTexture(nil, "OVERLAY")
    rightMarker:SetTexCoord(1, 0, 0, 1)
    rightMarker:Hide()

    local hpText = top:CreateFontString(nil, "OVERLAY")
    hpText:SetFont(FONT, 10, "OUTLINE")
    hpText:SetPoint("CENTER", top, "CENTER", 0, 0)
    hpText:SetJustifyH("CENTER")
    hpText:Hide()

    local classIcon = top:CreateTexture(nil, "OVERLAY")
    classIcon:Hide()
    local typeIcon = top:CreateTexture(nil, "OVERLAY")
    typeIcon:Hide()
    local eliteLayer = CreateFrame("Frame", nil, top)
    eliteLayer:SetAllPoints(top)
    eliteLayer:SetFrameLevel((top:GetFrameLevel() or 4) + 4)
    local eliteIcon = eliteLayer:CreateTexture(nil, "OVERLAY")
    eliteIcon:Hide()
    local executeIcon = top:CreateTexture(nil, "OVERLAY")
    executeIcon:Hide()

    local t = {
        top = top,
        bg = bg,
        gradient = gradient,
        targetOverlay = targetOverlay,
        targetGlow = targetGlow,
        focusTex = focusTex,
        pixelBorder = pixelBorder,
        roundRing = roundRing,
        execLine = execLine,
        leftMarker = leftMarker,
        rightMarker = rightMarker,
        hpText = hpText,
        classIcon = classIcon,
        typeIcon = typeIcon,
        eliteLayer = eliteLayer,
        eliteIcon = eliteIcon,
        executeIcon = executeIcon,
    }

    if view.cast and view.cast.status then
        local cStatus = view.cast.status
        local castBg = cStatus:CreateTexture(nil, "BACKGROUND")
        castBg:SetTexture(WHITE)
        castBg:SetAllPoints(cStatus)
        castBg:SetVertexColor(0.16, 0.16, 0.16, 1)
        castBg:Hide()

        local castOverlay = CreateFrame("Frame", nil, cStatus)
        castOverlay:SetAllPoints(cStatus)
        castOverlay:SetFrameLevel((cStatus:GetFrameLevel() or 1) + 3)

        local castBorder = makeBorderEdges(castOverlay, "BORDER")
        local castSpark = castOverlay:CreateTexture(nil, "OVERLAY")
        castSpark:SetTexture(THEME_ART .. "spark")
        castSpark:SetBlendMode("ADD")
        castSpark:SetWidth(10)
        castSpark:Hide()

        local kickTick = castOverlay:CreateTexture(nil, "OVERLAY")
        kickTick:SetTexture(WHITE)
        kickTick:SetWidth(2)
        kickTick:SetVertexColor(0.45, 1, 0.45, 0.95)
        kickTick:Hide()

        local castTimer = castOverlay:CreateFontString(nil, "OVERLAY")
        castTimer:SetFont(FONT, 9, "OUTLINE")
        castTimer:SetPoint("RIGHT", castOverlay, "RIGHT", -3, 0)
        castTimer:Hide()

        local castTarget = castOverlay:CreateFontString(nil, "OVERLAY")
        castTarget:SetFont(FONT, 9, "OUTLINE")
        castTarget:SetPoint("TOP", castOverlay, "BOTTOM", 0, -2)
        castTarget:Hide()

        t.castBg = castBg
        t.castOverlay = castOverlay
        t.castBorder = castBorder
        t.castSpark = castSpark
        t.kickTick = kickTick
        t.castTimer = castTimer
        t.castTarget = castTarget
    end

    view.theme = t
    if wfn.Extras and wfn.Extras.InitView then wfn.Extras.InitView(view) end
    return t
end

-- ---------------------------------------------------------------------------
-- Border & Indicator Styling
-- ---------------------------------------------------------------------------

function Theme.ApplyBorderStyle(view, profile, isTarget, isFocus)
    local t = Theme.InitView(view)
    if not t or not profile then return end
    local st = profile.style or {}
    local ind = profile.indicators or {}
    local pixel = view.pixel or 1
    local mode = st.borderStyle or "classic"
    local rev = wfn.revision or 0
    local bw, bh = view.chromeWidth or 0, view.chromeHeight or 0
    local tOn = isTarget and true or false
    local fOn = isFocus and true or false

    if t._bRev == rev and t._bMode == mode and t._bTarget == tOn and t._bFocus == fOn
        and t._bPixel == pixel and t._bW == bw and t._bH == bh then
        return
    end
    t._bRev, t._bMode, t._bTarget, t._bFocus, t._bPixel, t._bW, t._bH = rev, mode, tOn, fOn, pixel, bw, bh

    if st.gradient ~= false then
        local ga = st.gradientAlpha or 0.35
        if t.gradient.SetGradientAlpha then
            t.gradient:SetGradientAlpha("VERTICAL", 0, 0, 0, ga, 0, 0, 0, 0)
        end
        t.gradient:Show()
    else
        t.gradient:Hide()
    end

    local bc = st.borderColor or { 0, 0, 0, 1 }
    local bSize = st.borderSize or 1.5
    if tOn and ind.targetBorder and ind.targetBorder.enabled then
        bc = ind.targetBorder.color or bc
        bSize = ind.targetBorder.size or bSize
    elseif fOn and ind.focusBorder and ind.focusBorder.enabled then
        bc = ind.focusBorder.color or bc
        bSize = ind.focusBorder.size or bSize
    end

    if mode == "classic" then
        if view.chrome then
            if view.chrome.rim then view.chrome.rim:SetAlpha(1); view.chrome.rim:Show() end
            if view.chrome.outline then view.chrome.outline:SetAlpha(1); view.chrome.outline:Show() end
            if view.chrome.fill then view.chrome.fill:SetAlpha(1); view.chrome.fill:Show() end
        end
        if view.healthBg then view.healthBg:Show() end
        t.bg:Hide()
        t.targetOverlay:Hide()
        t.targetGlow:Hide()
        hideBorderEdges(t.pixelBorder)
        Theme.HideRing8(t.roundRing)
        if fOn and not tOn and ind.focusBorder and ind.focusBorder.enabled and view.chrome and view.chrome.rim then
            view.chrome.rim:SetVertexColor(bc[1] or 0.25, bc[2] or 0.88, bc[3] or 1, bc[4] or 1)
        end
    else
        if view.chrome then
            if view.chrome.rim then view.chrome.rim:SetAlpha(0); view.chrome.rim:Hide() end
            if view.chrome.outline then view.chrome.outline:SetAlpha(0); view.chrome.outline:Hide() end
            if view.chrome.fill then view.chrome.fill:SetAlpha(0); view.chrome.fill:Hide() end
            if view.chrome.halo then view.chrome.halo:Hide() end
        end
        if view.threatGlow then view.threatGlow:Hide() end
        if view.healthBg then view.healthBg:Hide() end
        local hbc = st.healthBgColor or { 0.17, 0.17, 0.17, 0.92 }
        t.bg:SetVertexColor(hbc[1] or 0.17, hbc[2] or 0.17, hbc[3] or 0.17, hbc[4] or 0.92)
        t.bg:Show()

        if tOn and ind.targetOverlay and ind.targetOverlay.enabled then
            local oc = ind.targetOverlay.color or { 1, 1, 1, 0.14 }
            local bTex = view.health.GetStatusBarTexture and view.health:GetStatusBarTexture()
            t.targetOverlay:ClearAllPoints()
            t.targetOverlay:SetAllPoints(bTex or view.health)
            t.targetOverlay:SetVertexColor(oc[1] or 1, oc[2] or 1, oc[3] or 1, oc[4] or 0.14)
            t.targetOverlay:Show()
        else
            t.targetOverlay:Hide()
        end

        if tOn and ind.targetGlow and ind.targetGlow.enabled then
            local gc = ind.targetGlow.color or { 1, 0.78, 0.12, 0.55 }
            t.targetGlow:SetTexture(THEME_ART .. "glow-round")
            t.targetGlow:SetVertexColor(gc[1] or 1, gc[2] or 0.78, gc[3] or 0.12, gc[4] or 0.55)
            t.targetGlow:ClearAllPoints()
            t.targetGlow:SetPoint("TOPLEFT", view.health, "TOPLEFT", -12 * pixel, 7 * pixel)
            t.targetGlow:SetPoint("BOTTOMRIGHT", view.health, "BOTTOMRIGHT", 12 * pixel, -7 * pixel)
            t.targetGlow:Show()
        else
            t.targetGlow:Hide()
        end

        if mode == "pixel" then
            Theme.HideRing8(t.roundRing)
            if bSize > 0 then
                layoutBorderEdges(t.pixelBorder, view.health, bSize * pixel, bc[1], bc[2], bc[3], bc[4] or 1)
            else
                hideBorderEdges(t.pixelBorder)
            end
        elseif mode == "rounded" then
            hideBorderEdges(t.pixelBorder)
            local rad = (st.roundRadius == 3 and 3) or (st.roundRadius == 8 and 8) or 5
            Theme.LayoutRing8(t.roundRing, view.health, THEME_ART .. "round-ring-" .. rad .. "-2", 8, 2 * pixel, bc[1], bc[2], bc[3], bc[4] or 1)
        end
    end
end

-- ---------------------------------------------------------------------------
-- Health Color Resolution
-- ---------------------------------------------------------------------------

function Theme.ResolveHealthColor(view, unit, r, g, b, friendly, isPlayer, class, threat, boss, elite, level, playerLevel, inCombatEngaged)
    local profile = getProfile()
    if not profile then return r, g, b end
    local colors = profile.colors or {}
    local uCfg = profile.units and profile.units[unitKey(friendly, isPlayer)]

    -- 1. Player debuff bar coloring
    local dc = colors.debuffColors
    if not friendly and unit and dc and dc.enabled and type(dc.list) == "table" and #dc.list > 0 and UnitDebuff then
        local byId, byName = {}, {}
        for idx, entry in ipairs(dc.list) do
            if entry.id then byId[entry.id] = idx end
            if entry.name then byName[entry.name] = idx end
        end
        local bestIdx, bestColor
        for i = 1, 40 do
            local name, _, _, _, _, _, _, caster, _, _, spellId = UnitDebuff(unit, i)
            if not name then break end
            if caster == "player" then
                local idx = (spellId and byId[spellId]) or byName[name]
                if idx and (not bestIdx or idx < bestIdx) then
                    bestIdx = idx
                    bestColor = dc.list[idx].color
                end
            end
        end
        if bestColor then
            return bestColor[1] or r, bestColor[2] or g, bestColor[3] or b
        end
    end

    -- 2. Universal threat color (all roles: green = no aggro on you, yellow/orange = rising, red = aggro on you)
    if not friendly and not isPlayer and colors.threat and colors.threat.enabled then
        local tc
        if threat and threat >= 3 then
            tc = colors.threat.aggro or colors.threat.high
        elseif threat and threat == 2 then
            tc = colors.threat.high
        elseif threat and threat == 1 then
            tc = colors.threat.low
        elseif inCombatEngaged then
            tc = colors.threat.none
        end
        if tc then return tc[1], tc[2], tc[3] end
    end

    -- 3. Class color
    if isPlayer and class and uCfg and uCfg.useClassColor and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class] then
        local cc = RAID_CLASS_COLORS[class]
        return cc.r, cc.g, cc.b
    end

    -- 4. Boss / Miniboss / Caster / Elite / Quest (enemy NPCs)
    if not friendly and not isPlayer then
        local cls = view and view.classification
        local isBoss = boss or cls == "worldboss" or (level and level < 0)
        local pLvl = playerLevel or (UnitLevel and UnitLevel("player")) or 80
        local isElite = elite or cls == "elite" or cls == "rareelite"
        local isMiniboss = (not isBoss) and (cls == "rareelite" or (isElite and level and level >= pLvl + 2))

        if isBoss and colors.boss and colors.boss.enabled and colors.boss.color then
            local bc = colors.boss.color
            return bc[1], bc[2], bc[3]
        end
        if isMiniboss and colors.miniboss and colors.miniboss.enabled and colors.miniboss.color then
            local mc = colors.miniboss.color
            return mc[1], mc[2], mc[3]
        end
        if not isBoss and colors.caster and colors.caster.enabled and isCaster(view) then
            local cc = colors.caster.color
            if cc then return cc[1], cc[2], cc[3] end
        end
        if isElite and colors.elite and colors.elite.enabled and colors.elite.color then
            local ec = colors.elite.color
            return ec[1], ec[2], ec[3]
        end
        if colors.quest and colors.quest.enabled and view and (view.isQuest or questTarget(view.fullName)) then
            local qc = colors.quest.color
            if qc then return qc[1], qc[2], qc[3] end
        end
    end

    -- 6. Profile reaction colors
    if friendly and colors.friendly then
        return colors.friendly[1], colors.friendly[2], colors.friendly[3]
    elseif not friendly and r and g and b then
        if r > 0.9 and g > 0.9 and b < 0.2 and colors.neutral then
            return colors.neutral[1], colors.neutral[2], colors.neutral[3]
        elseif r > 0.8 and g < 0.2 and b < 0.2 and colors.hostile then
            return colors.hostile[1], colors.hostile[2], colors.hostile[3]
        end
    end

    return r, g, b
end

-- ---------------------------------------------------------------------------
-- Aura Filtering & Pandemic Timer
-- ---------------------------------------------------------------------------

function Theme.FilterAura(isDebuff, name, spellId, caster)
    if not isDebuff then return nil end
    local profile = getProfile()
    if not profile or not profile.auras then return nil end
    local auras = profile.auras
    local low = type(name) == "string" and name:lower() or nil
    if auras.customHide then
        if (spellId and auras.customHide[spellId]) or (low and auras.customHide[low]) then
            return false
        end
    end
    if auras.customTrack then
        if (spellId and auras.customTrack[spellId]) or (low and auras.customTrack[low]) then
            return true
        end
    end
    return nil
end

function Theme.StyleAuraTimer(slot, remaining, duration)
    if not (slot and slot.time and remaining and remaining > 0 and duration and duration > 0) then return end
    local profile = getProfile()
    local auras = profile and profile.auras
    local threshold = (auras and auras.pandemicThreshold) or 30
    local pct = (remaining / duration) * 100
    if pct <= threshold and auras and auras.pandemicColor then
        local pc = auras.pandemicColor
        slot.time:SetTextColor(pc[1] or 1, pc[2] or 0.25, pc[3] or 0.25)
    else
        local base = (wfn.db and wfn.db.auraTimerColour) or { 1, 1, 1 }
        slot.time:SetTextColor(base[1] or 1, base[2] or 1, base[3] or 1)
    end
end

-- ---------------------------------------------------------------------------
-- Cast Bar: Kick + Tick, Timer, Target, Cast-on-You
-- ---------------------------------------------------------------------------

function Theme.UpdateCast(view, unit, friendly, now, startMS, endMS, channel, shield, lo, hi, value)
    local t = Theme.InitView(view)
    if not t or not t.castOverlay then return end
    local profile = getProfile()
    if not profile then return end
    local st = profile.style or {}
    local colors = profile.colors or {}
    local uCfg = profile.units and profile.units[unitKey(friendly, unit and UnitIsPlayer and UnitIsPlayer(unit))]

    local guid = view.identityGUID
    if not friendly and view.casterCast and guid and (not unit or UnitGUID(unit) == guid) then
        knownCasters[guid] = true
    end

    if view.cast and view.cast.art then
        local classic = (st.borderStyle == "classic")
        if view.cast.art.rim then view.cast.art.rim:SetAlpha(classic and 1 or 0) end
        if view.cast.art.outline then view.cast.art.outline:SetAlpha(classic and 1 or 0) end
        if view.cast.art.fill then view.cast.art.fill:SetAlpha(classic and 1 or 0) end
        if not classic and view.cast.art.halo then view.cast.art.halo:Hide() end
    end
    if t.castBg then
        if st.borderStyle ~= "classic" then
            local cbc = st.castBgColor or { 0.16, 0.16, 0.16, 1 }
            t.castBg:SetVertexColor(cbc[1] or 0.16, cbc[2] or 0.16, cbc[3] or 0.16, cbc[4] or 1)
            t.castBg:Show()
        else
            t.castBg:Hide()
        end
    end

    local known, ready, remCD = Theme.GetInterruptInfo()
    local kickReady = not friendly and not shield and ready

    if st.borderStyle == "pixel" or st.borderStyle == "rounded" or kickReady then
        local bc = kickReady and (colors.cast and colors.cast.kickReady or { 0.25, 0.95, 0.35, 1 }) or (st.borderColor or { 0, 0, 0, 1 })
        local bSize = kickReady and math.max(1.5, st.castBorderSize or 1.5) or (st.castBorderSize or 1)
        layoutBorderEdges(t.castBorder, view.cast.status, bSize * (view.pixel or 1), bc[1], bc[2], bc[3], bc[4] or 1)
    else
        hideBorderEdges(t.castBorder)
    end

    local w = view.cast.status:GetWidth() or view.cast.width or 120
    local h = view.cast.status:GetHeight() or view.cast.height or 10
    if t.castSpark and st.castSpark ~= false and lo and hi and value and hi > lo then
        local pct = math.max(0, math.min(1, (value - lo) / (hi - lo)))
        t.castSpark:ClearAllPoints()
        t.castSpark:SetPoint("CENTER", view.cast.status, "LEFT", pct * w, 0)
        t.castSpark:SetHeight(h * 1.8)
        t.castSpark:Show()
    elseif t.castSpark then
        t.castSpark:Hide()
    end

    if view.cast and view.cast.text and uCfg and uCfg.castName then
        view.cast.text:SetFont(FONT, uCfg.castName.size or 10, "OUTLINE")
        if uCfg.castName.anchor then Theme.SetAnchor(view.cast.text, uCfg.castName.anchor, view.cast.status) end
    end

    -- Kick + Tick: mark exact moment when interrupt comes off cooldown during this cast
    if not friendly and not shield and known and not ready and remCD > 0 and startMS and endMS and endMS > startMS then
        local startSec, endSec = startMS / 1000, endMS / 1000
        local total = endSec - startSec
        local remCast = endSec - now
        if remCast > remCD and total > 0 then
            local kickAt = now + remCD
            local frac = channel and ((endSec - kickAt) / total) or ((kickAt - startSec) / total)
            if frac < 0.02 then frac = 0.02 elseif frac > 0.98 then frac = 0.98 end
            t.kickTick:ClearAllPoints()
            t.kickTick:SetPoint("LEFT", t.castOverlay, "LEFT", frac * w, 0)
            t.kickTick:SetHeight(h)
            t.kickTick:Show()
        else
            t.kickTick:Hide()
        end
    else
        t.kickTick:Hide()
    end

    if uCfg and uCfg.castTimer and uCfg.castTimer.enabled and endMS and endMS > startMS then
        local rem = math.max(0, endMS / 1000 - now)
        t.castTimer:SetFont(FONT, uCfg.castTimer.size or 9, "OUTLINE")
        if uCfg.castTimer.anchor then Theme.SetAnchor(t.castTimer, uCfg.castTimer.anchor, view.cast.status) end
        t.castTimer:SetText(string.format("%.1f", rem))
        t.castTimer:Show()
    else
        t.castTimer:Hide()
    end

    local targetUnit = unit and (unit .. "target")
    if targetUnit and UnitExists and UnitExists(targetUnit) then
        if not friendly and uCfg and uCfg.castOnYou and uCfg.castOnYou.enabled and UnitIsUnit and UnitIsUnit(targetUnit, "player") then
            local c = uCfg.castOnYou.color or { 1, 0.18, 0.12, 1 }
            local a = uCfg.castOnYou.pulse and (0.65 + 0.35 * math.abs(math.sin(now * 6))) or 1
            t.castTarget:SetFont(FONT, (uCfg.castTarget and uCfg.castTarget.size) or 10, "OUTLINE")
            if uCfg.castTarget and uCfg.castTarget.anchor then Theme.SetAnchor(t.castTarget, uCfg.castTarget.anchor, view.cast.status) end
            t.castTarget:SetText(L("НА ТЕБЕ!", "ON YOU!"))
            t.castTarget:SetTextColor(c[1] or 1, c[2] or 0.18, c[3] or 0.12, a)
            t.castTarget:Show()
        elseif uCfg and uCfg.castTarget and uCfg.castTarget.enabled and UnitName then
            local tName = UnitName(targetUnit) or ""
            local tc = uCfg.castTarget.color or { 0.9, 0.9, 1, 1 }
            if UnitIsPlayer and UnitIsPlayer(targetUnit) and UnitClass and RAID_CLASS_COLORS then
                local _, tClass = UnitClass(targetUnit)
                local cc = tClass and RAID_CLASS_COLORS[tClass]
                if cc then tc = { cc.r, cc.g, cc.b, 1 } end
            end
            t.castTarget:SetFont(FONT, uCfg.castTarget.size or 10, "OUTLINE")
            if uCfg.castTarget.anchor then Theme.SetAnchor(t.castTarget, uCfg.castTarget.anchor, view.cast.status) end
            t.castTarget:SetText(tName)
            t.castTarget:SetTextColor(tc[1], tc[2], tc[3], tc[4] or 1)
            t.castTarget:Show()
        else
            t.castTarget:Hide()
        end
    else
        t.castTarget:Hide()
    end
end

-- ---------------------------------------------------------------------------
-- Main Plate Visual Update & Headline Cleanup
-- ---------------------------------------------------------------------------

function Theme.ClearView(view)
    local t = view and view.theme
    if not t then return end
    hideBorderEdges(t.pixelBorder)
    Theme.HideRing8(t.roundRing)
    t.bg:Hide()
    t.targetOverlay:Hide()
    t.targetGlow:Hide()
    t.execLine:Hide()
    t.gradient:Hide()
    t.focusTex:Hide()
    t.leftMarker:Hide()
    t.rightMarker:Hide()
    t.hpText:Hide()
    t.classIcon:Hide()
    t.typeIcon:Hide()
    t.eliteIcon:Hide()
    t.executeIcon:Hide()
    t._bRev, t._uRev, t._hpVal, t._hpMax, t._colSig, t._elKey = nil, nil, nil, nil, nil, nil
    view._tNameRev, view._tNameShown = nil, nil
    if wfn.Extras and wfn.Extras.ClearView then wfn.Extras.ClearView(view) end
end

function Theme.UpdatePlate(view, unit, friendly, isPlayer, target, hovered, now, low, high, value, class, boss, elite)
    local t = Theme.InitView(view)
    local profile = getProfile()
    if not t or not profile then return end
    local Data = getData()
    local ind = profile.indicators or {}
    local uCfg = profile.units and profile.units[unitKey(friendly, isPlayer)]

    local isFocus = false
    if unit == "focus" then
        isFocus = true
    elseif unit and UnitIsUnit and UnitIsUnit(unit, "focus") then
        isFocus = true
    elseif view.guid and UnitGUID and UnitGUID("focus") == view.guid then
        isFocus = true
    end

    Theme.ApplyBorderStyle(view, profile, target, isFocus)

    -- Target markers
    local tm = ind.targetMarker
    if target and tm and tm.enabled and Data then
        local spec = findByKey(Data.TARGET_MARKERS, tm.style)
        if spec and spec.path then
            local sz = tm.size or 16
            local off = tm.offset or 2
            local mc = tm.color or { 1, 0.84, 0.30, 1 }
            t.leftMarker:SetTexture(spec.path)
            t.leftMarker:SetSize(sz, sz)
            t.leftMarker:SetVertexColor(mc[1], mc[2], mc[3], mc[4] or 1)
            t.leftMarker:Show()

            t.rightMarker:SetTexture(spec.path)
            t.rightMarker:SetSize(sz, sz)
            t.rightMarker:SetVertexColor(mc[1], mc[2], mc[3], mc[4] or 1)
            t.rightMarker:Show()
        else
            t.leftMarker:Hide()
            t.rightMarker:Hide()
        end
    else
        t.leftMarker:Hide()
        t.rightMarker:Hide()
    end

    -- Focus overlay pattern
    local fo = ind.focusOverlay
    if isFocus and fo and fo.enabled and Data then
        local spec = findByKey(Data.FOCUS_PATTERNS, fo.texture)
        if spec and spec.path then
            local fc = fo.color or { 0.25, 0.88, 1, 0.55 }
            t.focusTex:SetTexture(spec.path)
            t.focusTex:SetVertexColor(fc[1], fc[2], fc[3], fc[4] or 0.55)
            t.focusTex:SetBlendMode(fo.additive and "ADD" or "BLEND")
            t.focusTex:Show()
        else
            t.focusTex:Hide()
        end
    else
        t.focusTex:Hide()
    end

    -- Health text (% and/or short value)
    local ht = uCfg and uCfg.healthText
    local uKey = unitKey(friendly, isPlayer)
    local rev = wfn.revision or 0
    if ht and ht.enabled and high and low and high > low and value then
        local pct = math.floor(((value - low) / (high - low)) * 100 + 0.5)
        if t._hpVal ~= pct or t._hpMax ~= high or t._hpRev ~= rev or t._hpUKey ~= uKey then
            t._hpVal, t._hpMax = pct, high
            if ht.showPercent and ht.showValue then
                t.hpText:SetText(shortNumber(value) .. " (" .. pct .. "%)")
            elseif ht.showValue then
                t.hpText:SetText(shortNumber(value))
            else
                t.hpText:SetText(pct .. "%")
            end
        end
        if t._hpRev ~= rev or t._hpUKey ~= uKey then
            t._hpRev, t._hpUKey = rev, uKey
            t.hpText:SetFont(FONT, ht.size or 12, ht.outline or "OUTLINE")
            local hc = ht.color or { 1, 1, 1, 1 }
            t.hpText:SetTextColor(hc[1], hc[2], hc[3], hc[4] or 1)
            Theme.SetAnchor(t.hpText, ht.anchor or DEF_ANCHOR_HP, view.health)
        end
        if not t.hpText:IsShown() then t.hpText:Show() end
    elseif t.hpText:IsShown() then
        t.hpText:Hide()
    end

    -- Raid mark positioning from profile
    local rm = uCfg and uCfg.raidMark
    if view.raid and rm then
        if rm.enabled == false then
            if view.raid:IsShown() then view.raid:Hide() end
        elseif view.raid:IsShown() then
            if t._rmRev ~= rev or t._rmUKey ~= uKey then
                t._rmRev, t._rmUKey = rev, uKey
                view.raid:SetSize(rm.size or 22, rm.size or 22)
                Theme.SetAnchor(view.raid, rm.anchor or DEF_ANCHOR_RAID, view.health)
            end
        end
    end

    -- Execute threshold line on health bar
    local st = profile.style or {}
    if not friendly and st.executeLine == true and high and low and high > low and value then
        local pct = ((value - low) / (high - low)) * 100
        local thr = st.executeThreshold or 20
        local w = view.chromeWidth or 186
        local h = view.chromeHeight or 17
        local below = pct <= thr
        if t._exRev ~= rev or t._exW ~= w or t._exH ~= h then
            t._exRev, t._exW, t._exH = rev, w, h
            t.execLine:ClearAllPoints()
            t.execLine:SetPoint("LEFT", view.health, "LEFT", (thr / 100) * w, 0)
            t.execLine:SetHeight(h)
        end
        if t._exBelow ~= below then
            t._exBelow = below
            if below then
                t.execLine:SetVertexColor(1, 0.25, 0.25, 0.95)
            else
                t.execLine:SetVertexColor(1, 1, 1, 0.55)
            end
        end
        if not t.execLine:IsShown() then t.execLine:Show() end
    elseif t.execLine:IsShown() then
        t.execLine:Hide()
    end

    -- Class icon
    local ci = uCfg and uCfg.classIcon
    if isPlayer and ci and ci.enabled and class and Data and Data.ICONS.class[class] then
        if t._ciClass ~= class or t._ciRev ~= rev or t._ciUKey ~= uKey then
            t._ciClass, t._ciRev, t._ciUKey = class, rev, uKey
            local sz = ci.size or 16
            t.classIcon:SetTexture(Data.ICONS.class[class])
            t.classIcon:SetSize(sz, sz)
            Theme.SetAnchor(t.classIcon, ci.anchor or DEF_ANCHOR_CLASS, view.health)
        end
        if not t.classIcon:IsShown() then t.classIcon:Show() end
    elseif t.classIcon:IsShown() then
        t.classIcon:Hide()
    end

    -- Unit type icon (boss / caster / elite)
    local ti = uCfg and uCfg.typeIcon
    if not friendly and not isPlayer and ti and ti.enabled and Data then
        local key = boss and "boss" or (isCaster(view) and "caster") or (elite and "elite")
        local path = key and Data.ICONS.type[key]
        if path then
            if t._tiPath ~= path or t._tiRev ~= rev or t._tiUKey ~= uKey then
                t._tiPath, t._tiRev, t._tiUKey = path, rev, uKey
                local sz = ti.size or 16
                t.typeIcon:SetTexture(path)
                t.typeIcon:SetSize(sz, sz)
                Theme.SetAnchor(t.typeIcon, ti.anchor or DEF_ANCHOR_TYPE, view.health)
            end
            if not t.typeIcon:IsShown() then t.typeIcon:Show() end
        elseif t.typeIcon:IsShown() then
            t.typeIcon:Hide()
        end
    elseif t.typeIcon:IsShown() then
        t.typeIcon:Hide()
    end

    if wfn.Extras and wfn.Extras.UpdatePlate then
        wfn.Extras.UpdatePlate(view, unit, friendly, isPlayer, boss, view.displayLevel, now, target)
    end

    -- The dragon follows the visible level box in every style.
    local el = uCfg and uCfg.eliteIcon
    if not friendly and not isPlayer and el and el.enabled then
        local cls = view.classification
        local rare = (cls == "rare" or cls == "rareelite")
        local show = boss or elite or rare
        if show and not (cls == "rare" and el.showRare == false) then
            local isSilver = rare and (el.showRare ~= false) and true or false
            local ex = view.extras
            local useLvlBox = uCfg.level and uCfg.level.enabled and uCfg.level.box and ex and ex.levelBox and ex.levelBox:IsShown()
            local elKey = rev .. ":" .. uKey .. ":" .. (isSilver and "S" or "G") .. ":" .. (el.flip and "F" or "N") .. ":" .. (useLvlBox and "L" or "H")
            if t._elKey ~= elKey then
                t._elKey = elKey
                local sz = el.size or 22
                local tex = isSilver
                    and ((Data and Data.ICONS.elite and Data.ICONS.elite.silver) or ELITE_SILVER)
                    or  ((Data and Data.ICONS.elite and Data.ICONS.elite.gold)   or ELITE_GOLD)
                t.eliteIcon:SetTexture(tex)
                if el.flip then
                    t.eliteIcon:SetTexCoord(1, 0, 0, 1)
                else
                    t.eliteIcon:SetTexCoord(0, 1, 0, 1)
                end
                if t.eliteIcon.SetDesaturated then t.eliteIcon:SetDesaturated(false) end
                t.eliteIcon:SetVertexColor(1, 1, 1, 1)
                t.eliteIcon:SetSize(sz, sz)
                Theme.AnchorElite(t.eliteIcon, el.anchor or DEF_ANCHOR_ELITE, view.health, useLvlBox and ex.levelBox)
            end
            if not t.eliteIcon:IsShown() then t.eliteIcon:Show() end
        elseif t.eliteIcon:IsShown() then
            t.eliteIcon:Hide()
        end
    elseif t.eliteIcon:IsShown() then
        t.eliteIcon:Hide()
    end

    -- Execute icon
    local ei = uCfg and uCfg.executeIcon
    if not friendly and ei and ei.enabled and high and low and high > low and value and Data then
        local pct = ((value - low) / (high - low)) * 100
        if pct <= (ei.threshold or 20) then
            if t._eiRev ~= rev or t._eiUKey ~= uKey then
                t._eiRev, t._eiUKey = rev, uKey
                local sz = ei.size or 18
                t.executeIcon:SetTexture(Data.ICONS.misc.execRing)
                t.executeIcon:SetSize(sz, sz)
                Theme.SetAnchor(t.executeIcon, ei.anchor or DEF_ANCHOR_EXEC, view.health)
            end
            if not t.executeIcon:IsShown() then t.executeIcon:Show() end
        elseif t.executeIcon:IsShown() then
            t.executeIcon:Hide()
        end
    elseif t.executeIcon:IsShown() then
        t.executeIcon:Hide()
    end

    Theme.LayoutPlateIcons(view, uCfg, ind, view.chromeWidth or 186, view.chromeHeight or 17)
end
