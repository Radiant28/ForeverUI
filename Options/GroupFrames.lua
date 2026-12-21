-- Options page of the own party and raid frames (GroupFrames*.lua; docs/GroupFrames.md §14.32): a list of parts on
-- the left (Общее, Полосы, Имя и статус, Состояния, Дебаффы, Индикации, Бафы, Значки), their settings on the right
-- and beside the window ONE sample frame drawn by the real part builders of GroupFramesParts.lua on a made-up unit.
-- Both aura stacks of the sample are filled to their Max and can be dragged whole: 9 snap points, Shift = no snap,
-- arrow keys move 1 px while the stack is hovered, right click puts it back, red while it covers another part.
-- Values live in the "raid" part of the active suite profile, like the raid page; keys shared with it (rf*) are
-- declared with the same values and limits. Both mode switches remain available with the module off.
local _, ui = ...
local L, W, S = ui.L, ui.Widgets, ui.Style
local floor, max, min = math.floor, math.max, math.min

local ID = "groupframes"
local function GF() return ui.GroupFrames end
local function gfCall(name) return function() if GF() and GF()[name] then GF()[name]() end end end
local apply = gfCall("Apply")
local function settings() return GF() and GF().Settings and GF().Settings() end
local shared = {}   -- the preview object and the refreshers of the list editors

local WHITE = "Interface\\Buttons\\WHITE8X8"
local anchors = {
    { "TOPLEFT", L("Сверху слева", "Top left") }, { "TOP", L("Сверху", "Top") }, { "TOPRIGHT", L("Сверху справа", "Top right") },
    { "LEFT", L("Слева", "Left") }, { "CENTER", L("Центр", "Centre") }, { "RIGHT", L("Справа", "Right") },
    { "BOTTOMLEFT", L("Снизу слева", "Bottom left") }, { "BOTTOM", L("Снизу", "Bottom") },
    { "BOTTOMRIGHT", L("Снизу справа", "Bottom right") },
}
local leaderAnchors = { { "NAME", L("В конце имени", "End of name") } }
for _, a in ipairs(anchors) do leaderAnchors[#leaderAnchors + 1] = a end
local visibility = { { "client", L("Как в клиенте", "Client") }, { "always", L("Показывать всегда", "Always show") },
    { "hidden", L("Отключить", "Off") } }
local roleSetValues = (function()
    local list = {}
    for _, set in ipairs((GF() and GF().roleSets) or {
        { "blizzard2", "Blizzard" }, { "blizzard", L("Blizzard (круглые)", "Blizzard (round)") },
        { "blizzard3", "Blizzard 3" }, { "blizzard4", "Blizzard 4" }, { "ffxiv", "FFXIV" },
        { "miirgui", "MiirGui" }, { "mattui", "MattUI" }, { "midui", "MidUI" },
    }) do
        list[#list + 1] = { set[1], set[2] }
    end
    return list
end)()

local healthFormatValues = {
    { "health", L("Текущее (24480)", "Current (24480)") },
    { "health_short", L("Текущее кратко (24.5K)", "Current short (24.5K)") },
    { "health_percent", L("Процент (68%)", "Percent (68%)") },
    { "health_percent_no_sign", L("Процент без % (68)", "Percent no sign (68)") },
    { "deficit", L("Недостающее (-11520)", "Missing (-11520)") },
    { "deficit_short", L("Недостающее кратко (-11.5K)", "Missing short (-11.5K)") },
    { "deficit_percent", L("Недостающее % (-32%)", "Missing % (-32%)") },
    { "deficit_percent_no_sign", L("Недостающее % без знака (-32)", "Missing % no sign (-32)") },
    { "effective", L("Эффективное: ХП + щит (28980)", "Effective: HP + shield (28980)") },
    { "effective_short", L("Эффективное кратко (29K)", "Effective short (29K)") },
    { "effective_percent", L("Эффективное % (81%)", "Effective % (81%)") },
    { "effective_percent_no_sign", L("Эффективное % без знака (81)", "Effective % no sign (81)") },
}
local healthFormat2Values = { { "none", L("Нет", "None") } }
for _, item in ipairs(healthFormatValues) do healthFormat2Values[#healthFormat2Values + 1] = item end
local healthSepValues = {
    { " ", L("Пробел", "Space") },
    { " | ", " | " },
    { " / ", " / " },
    { " · ", " · " },
    { " - ", " - " },
}
local healthShieldValues = {
    { "none", L("Нет", "None") },
    { "shields", L("Полное (+4500)", "Full (+4500)") },
    { "shields_short", L("Кратко (+4.5K)", "Short (+4.5K)") },
    { "shields_percent", L("Процент (+13%)", "Percent (+13%)") },
    { "shields_percent_no_sign", L("Процент без % (+13)", "Percent no sign (+13)") },
}

local function o(kind, key, ru, en, default, extra)
    local opt = { kind, key, L(ru, en), default = default, apply = apply }
    for k, v in pairs(extra or {}) do opt[k] = v end
    return opt
end
local function on(key) return function(get) return get(key) end end

---------------------------------------------------------------------------------------------------
-- Sample unit of the preview
---------------------------------------------------------------------------------------------------
local SAMPLE_CLASS = "PRIEST"
local ROLE_HEALER = { 20 / 64, 39 / 64, 1 / 64, 20 / 64 }
local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"
local states = {
    { "normal", L("Обычное", "Normal") }, { "debuff", L("Дебафф", "Debuff") },
    { "ready", L("Готовность", "Ready check") },
    { "dead", L("Мёртв", "Dead") }, { "offline", L("Не в сети", "Offline") },
    { "range", L("Вне радиуса", "Out of range") }, { "aggro", L("Угроза", "Aggro") }, { "target", L("Цель", "Target") },
}
local scales = { { 2, "x2" }, { 1, "1:1" } }

local function iconOf(spell)
    local id = tonumber(tostring(spell or ""):match("%d+"))
    local _, _, icon = GetSpellInfo(id or 0)
    return icon or QUESTION
end

local function playerClass()
    local _, class = UnitClass("player")
    return class or SAMPLE_CLASS
end

-- Sample entries for a stack, as GF.Auras.Walk makes them (GF.Stacks.Draw reads these fields).
local function sampleInd(out, n, now)
    local gf, s = GF(), settings()
    local P, A = gf and gf.Presets, gf and gf.Auras
    local class = playerClass()
    local tree = ui.Suite and ui.Suite.PrimaryTree and ui.Suite.PrimaryTree() or 0
    local source = {}
    if not s or s.gfBossDebuffs ~= false then
        source[1] = { spell = "69065", harmful = true, boss = true }
    end
    local raw = s and type(s.gfIndications) == "table" and #s.gfIndications > 0 and s.gfIndications
        or (P and P.Indications(class)) or {}
    local defs, regular, missing = {}, {}, {}
    for _, e in ipairs(raw) do
        if type(e) == "table" and e.enabled ~= false and (not A or A.Active(e, tree, class)) then
            if e.missing then
                missing[#missing + 1] = e
            elseif e.def then
                if #defs < 2 then defs[#defs + 1] = e end
            else
                regular[#regular + 1] = e
            end
        end
    end
    for _, e in ipairs(defs) do source[#source + 1] = e end
    for _, e in ipairs(regular) do source[#source + 1] = e end
    if (not s or s.gfMissingBuffs ~= false) and missing[1] then source[#source + 1] = missing[1] end
    if #source < 2 then source[#source + 1] = { spell = "139" } end
    for i = 1, n do
        local e = source[(i - 1) % #source + 1]
        local slot = out[i] or {}
        out[i] = slot
        local family = e.missing and P and P.families[e.family or e.spell]
        slot.icon = iconOf(family and family.ids[1] or e.spell)
        slot.id, slot.order = tonumber(tostring(e.spell):match("%d+")), i
        slot.harm, slot.glow = e.harmful and true or false, e.glow
        slot.missing = e.missing and true or nil
        slot.key = e.missing and (e.family or e.spell) or nil
        slot.def = e.def
        slot.boss = e.boss
        slot.shape = e.shape and e.shape ~= "icon" and e.shape or nil
        slot.color = slot.shape and e.color or nil
        local sc = tonumber(e.scale)
        slot.scale = (sc and sc > 0 and sc ~= 1) and sc or nil
        slot.count = i == 2 and 3 or 0
        if e.missing then
            slot.duration, slot.expiration = 0, 0
        else
            slot.duration, slot.expiration = 20, now + 20 - i * 2
        end
        slot.start = slot.expiration - slot.duration
    end
    return n
end

-- The health area of a w x h frame (GF.LayoutBars: 1 px in, the power bar and its gap at the bottom).
local function healthSize(s, w, h, powerOn)
    local hh = h - 2
    if powerOn then
        local height = tonumber(s.rfPowerHeight) or 0
        if height <= 0 then height = 4 end
        hh = hh - height - (tonumber(s.rfPowerGap) or 0)
    end
    return max(1, w - 2), max(1, hh)
end

---------------------------------------------------------------------------------------------------
-- Preview panel
---------------------------------------------------------------------------------------------------
local function fitGrow(anchor, grow)
    if type(anchor) ~= "string" then return grow end
    if anchor:find("LEFT") and (grow == "CENTER" or grow == "LEFT") then return "RIGHT" end
    if anchor:find("RIGHT") and (grow == "CENTER" or grow == "RIGHT") then return "LEFT" end
    return grow
end

local STACKS = { { prefix = "gfInd", stack = "indStack", label = L("Индикации", "Indications"),
        lower = L("стек индикаций", "the indication stack"), level = 10 } }

local PARTS = {
    { prefix = "gfPws", label = L("Щит жреца", "Priest shield"), lower = L("щит жреца", "the priest shield"),
        level = 11, limit = 40, defAnchor = "BOTTOMRIGHT", defX = -2, defY = 2, overlap = true,
        enabled = function(s) return s.gfPws and true or false end,
        region = function(b) return b.pws end,
        shown = function(b, s) return s.gfPws and b.pws and b.pws:IsShown() end,
        size = function(_, s) local sz = tonumber(s.gfPwsSize) or 15; return sz, sz end },
    { prefix = "rfDrink", label = L("Питьё", "Drinking"), lower = L("надпись питья", "the drinking label"),
        level = 11, limit = 40, defAnchor = "BOTTOMLEFT", defX = 2, defY = 2,
        region = function(b) return b.drink end,
        shown = function(b, s) return s.rfDrink and b.drink and b.drink:IsShown() end,
        size = function(b) return max(8, b.drink:GetWidth() or 0), max(8, b.drink:GetHeight() or 0) end },
    { prefix = "rfReady", label = L("Проверка готовности", "Ready check"),
        lower = L("значок готовности", "the ready check icon"),
        level = 11, limit = 40, defAnchor = "CENTER", defX = 0, defY = 0,
        region = function(b) return b.ready end,
        shown = function(b, s) return s.rfReady and b.ready and b.ready:IsShown() end,
        size = function(_, s) local sz = tonumber(s.rfReadySize) or 16; return sz, sz end },
    { prefix = "gfHealthText", label = L("Текст здоровья", "Health text"),
        lower = L("текст здоровья", "the health text"),
        level = 11, limit = 40, defAnchor = "CENTER", defX = 0, defY = 0, justify = true,
        region = function(b) return b.healthText end,
        shown = function(b, s) return s.gfHealthText and b.healthText and b.healthText:IsShown() end,
        size = function(b, s)
            local sz = tonumber(s.gfHealthTextSize) or 9
            return max(12, b.healthText:GetStringWidth() or 0), max(8, sz + 2)
        end },
    { prefix = "gfRole", label = L("Значок роли", "Role icon"), lower = L("значок роли", "the role icon"),
        level = 12, limit = 40, defAnchor = "TOPLEFT", defX = 2, defY = -5, overlap = true,
        enabled = function(s) return s.gfRoleIcon and true or false end,
        region = function(b) return b.roleIcon end,
        shown = function(b, s) return s.gfRoleIcon and b.roleIcon and b.roleIcon:IsShown() end,
        size = function(_, s) local sz = tonumber(s.gfRoleSize) or 11; return sz, sz end },
    { prefix = "gfLeader", label = L("Значок лидера", "Leader icon"), lower = L("значок лидера", "the leader icon"),
        level = 12, limit = 40, defAnchor = "NAME", defX = 2, defY = 0, overlap = true,
        enabled = function(s) return s.rfLeader and true or false end,
        region = function(b) return b.leader end,
        shown = function(b, s) return s.rfLeader and b.leader and b.leader:IsShown() end,
        size = function(_, s) local sz = tonumber(s.gfLeaderSize) or 10; return sz, sz end },
    { prefix = "gfRaidIcon", label = L("Метка рейда", "Raid mark"), lower = L("метка рейда", "the raid mark"),
        level = 12, limit = 40, defAnchor = "TOP", defX = 0, defY = 6, overlap = true,
        enabled = function(s) return s.gfRaidIcon and true or false end,
        region = function(b) return b.raidIcon end,
        shown = function(b, s) return s.gfRaidIcon and b.raidIcon and b.raidIcon:IsShown() end,
        size = function(_, s) local sz = tonumber(s.gfRaidIconSize) or 10; return sz, sz end },
    { prefix = "gfDispelIcon", label = L("Значки дебаффов", "Debuff type icons"),
        lower = L("значки типов дебаффов", "the debuff type icons"),
        level = 12, limit = 40, defAnchor = "TOPRIGHT", defX = -2, defY = -2, overlap = true,
        enabled = function(s) return (s.gfDispel or s.gfDispelIcons) and true or false end,
        region = function(b) return b.dispelIcons end,
        shown = function(b) return b.dispelIcons and b.dispelIcons:IsShown() end,
        size = function(b, s)
            local sz = tonumber(s.gfDispelIconSize) or 12
            return max(sz, b.dispelIcons and b.dispelIcons:GetWidth() or sz), sz
        end },
}

local PART_BY_PREFIX = {}
local ALL_DRAG = {}
for _, item in ipairs(STACKS) do ALL_DRAG[#ALL_DRAG + 1] = item end
for _, part in ipairs(PARTS) do
    PART_BY_PREFIX[part.prefix] = part
    ALL_DRAG[#ALL_DRAG + 1] = part
end

local function buildPreview(page, spec)
    local gf = GF()
    if not (gf and gf.BuildButton and gf.StyleButton and gf.Auras and gf.Auras.StackConf and gf.Stacks
        and gf.Stacks.Snap and ui.Suite) then
        return nil
    end
    local Sk, A = gf.Stacks, gf.Auras
    -- The window builds its pages again when its width changes: the old preview goes away for good.
    local old = shared.preview
    if old then
        old.dead = true
        old.side:Hide()
        if old.Clear then old.Clear() end
    end
    local host = ForeverUIOptions or page
    local side = CreateFrame("Frame", nil, host)
    side:SetWidth(240)
    side:SetHeight(300)
    side:SetPoint("TOPLEFT", host, "TOPRIGHT", 6, 0)
    side:SetFrameStrata(host:GetFrameStrata() or "DIALOG")
    side:SetClampedToScreen(true)
    side:EnableMouse(true)
    W.Skin(side, S.window, S.border)
    local obj = { side = side, state = "normal", scale = 2, indConf = {}, lists = { gfInd = {} },
        counts = {}, handles = {} }
    shared.preview = obj

    local title = W.Text(side, W.fonts.heading)
    title:SetPoint("TOPLEFT", 16, -14)
    title:SetText(L("Предпросмотр", "Preview"))
    local scaleRow = W.Select(side, { type = "select", label = L("Масштаб", "Scale"), values = scales },
        { get = function() return obj.scale end, set = function(value)
            obj.scale = tonumber(value) or 2
            obj.Refresh()
        end }, 100)
    scaleRow:SetPoint("TOPLEFT", 16, -40)
    local stateRow = W.Select(side, { type = "select", label = L("Состояние", "State"), values = states },
        { get = function() return obj.state end, set = function(value)
            obj.state = value
            obj.Refresh()
        end }, 160)
    stateRow:SetPoint("TOPLEFT", 126, -40)
    obj.scaleRow, obj.stateRow = scaleRow, stateRow
    local TOP = -100

    local b = CreateFrame("Button", nil, side)
    b:SetPoint("TOPLEFT", side, "TOPLEFT", 18, TOP)
    b:SetFrameLevel(side:GetFrameLevel() + 2)
    b:EnableMouse(false)
    b.unit, b.disp, b.class, b.preview = "player", "player", SAMPLE_CLASS, true
    gf.BuildButton(b)
    obj.button = b

    local hint = W.Description(side, L("Стеки и значки (роль, щит, лидер, метка, питьё, готовность) тянутся мышью: "
        .. "точки — места привязки, Shift — без привязки, стрелки двигают на 1 пиксель, пока курсор над элементом, "
        .. "ПКМ возвращает место по умолчанию. Красная рамка — стек закрывает другую часть фрейма.",
        "Drag stacks and badges (role, shield, leader, mark, drinking, ready check) with the mouse: the dots are the "
        .. "snap points, Shift drops without snapping, arrow keys move 1 pixel while hovered, right click puts it back. "
        .. "A red box: the stack covers another part."), 210)
    obj.hint = hint

    -- the 9 snap points, shown while a stack or part is dragged
    local marks = CreateFrame("Frame", nil, side)
    marks:SetAllPoints(b)
    marks:SetFrameLevel(b:GetFrameLevel() + 14)
    marks:EnableMouse(false)
    marks:Hide()
    local rangeArrow = CreateFrame("Frame", nil, side)
    rangeArrow:EnableMouse(false)
    rangeArrow:SetFrameLevel(b:GetFrameLevel() + 13)
    rangeArrow:Hide()
    rangeArrow.tex = rangeArrow:CreateTexture(nil, "OVERLAY")
    rangeArrow.tex:SetAllPoints(rangeArrow)
    rangeArrow.tex:SetTexture("Interface\\AddOns\\ForeverUI\\Art\\GroupFrames\\RangeArrow")
    obj.rangeArrow = rangeArrow
    obj.marks = {}
    for i, point in ipairs(Sk.SNAPS) do
        local t = marks:CreateTexture(nil, "OVERLAY")
        t:SetTexture(WHITE)
        t:SetVertexColor(1, 0.85, 0.35, 0.9)
        t:SetWidth(3)
        t:SetHeight(3)
        obj.marks[i] = { tex = t, point = point }
    end
    obj.markFrame = marks

    local function conf() return obj.indConf end
    local function placeConf(prefix) return obj.drag and obj.drag.prefix == prefix and obj.drag.conf or obj.indConf end

    local function clampLim(v, lim)
        v = floor(v + 0.5)
        if v > lim then return lim elseif v < -lim then return -lim end
        return v
    end
    local function partPlace(part, s)
        if obj.drag and obj.drag.prefix == part.prefix and obj.drag.anchor then
            return obj.drag.anchor, obj.drag.x, obj.drag.y
        end
        local prefix = part.prefix
        local a = s[prefix .. "Anchor"] or part.defAnchor
        local x = tonumber(s[prefix .. "X"])
        local y = tonumber(s[prefix .. "Y"])
        return a, x ~= nil and x or part.defX, y ~= nil and y or part.defY
    end

    -- Boxes of the other parts, in health area pixels (for the red "covers" mark).
    local function partBoxes(s, except)
        local boxes = {}
        local hw, hh = obj.hw, obj.hh
        local function box(label, l, bt, r, t) boxes[#boxes + 1] = { l, bt, r, t, label = label } end
        for _, item in ipairs(STACKS) do
            local rect = item.prefix ~= except and obj.rects[item.prefix]
            if rect then box(item.lower, rect[1], rect[2], rect[3], rect[4]) end
        end
        -- the health bar itself: a stack wider or taller than it hangs out of the frame
        box(L("край полосы", "the bar edge"), -1000, -1000, 1000, 0)
        box(L("край полосы", "the bar edge"), -1000, hh, 1000, 1000)
        box(L("край полосы", "the bar edge"), -1000, -1000, 0, 1000)
        box(L("край полосы", "the bar edge"), hw, -1000, 1000, 1000)
        local size = tonumber(s.gfNameSize) or 10
        local nameLeft = b.nameLeft or 2
        local nameTop = b.nameTop or -5
        local nameW = min(b.nameW or (obj.w - 6), (b.nameText:GetStringWidth() or 0))
        if nameW > 0 then box(L("имя", "the name"), nameLeft, hh + nameTop - size - 2, nameLeft + nameW, hh + nameTop) end
        for _, part in ipairs(PARTS) do
            if part.overlap and part.prefix ~= except and part.enabled and part.enabled(s) then
                local a, x, y = partPlace(part, s)
                local pw, ph = part.size(b, s)
                if part.prefix == "gfLeader" and a == "NAME" and b.leaderX and b.leaderY then
                    box(part.lower, b.leaderX, obj.hh + b.leaderY - ph / 2, b.leaderX + pw, obj.hh + b.leaderY + ph / 2)
                else
                    local sx, sy = Sk.SpotOf(a, x, y, hw, hh)
                    local l, bt, r, t = Sk.BoxAt(a, sx, sy, pw, ph)
                    box(part.lower, l, bt, r, t)
                end
            end
        end
        return boxes
    end
    obj.PartBoxes = partBoxes

    -- One stack: icons, its box, the handle over it and the colour of the handle's edges.
    local function drawStack(item, s, now)
        local prefix = item.prefix
        local st = b[item.stack]
        local c = placeConf(prefix)
        local n = obj.counts[prefix] or 0
        Sk.Draw(b, st, obj.lists[prefix], n, c, now)
        -- the real icon sizes (a missing buff is smaller in combat)
        obj.sizes = Sk.Sizes(st, obj.sizes)
        local l, bt, r, t = Sk.StackRect(c, obj.hw, obj.hh, obj.sizes)
        obj.rects[prefix] = { l, bt, r, t }
        local handle = obj.handles[prefix]
        if handle then
            handle:ClearAllPoints()
            handle:SetPoint("BOTTOMLEFT", b.health, "BOTTOMLEFT", l, bt)
            handle:SetWidth(max(6, r - l))
            handle:SetHeight(max(6, t - bt))
            if (st.n or 0) > 0 and c.on then handle:Show() else handle:Hide() end
        end
    end

    local function drawPart(part, s)
        local prefix = part.prefix
        local handle = obj.handles[prefix]
        if not part.shown(b, s) then
            obj.rects[prefix] = nil
            if handle then handle:Hide() end
            return
        end
        local anchor, x, y = partPlace(part, s)
        local pw, ph = part.size(b, s)
        local l, bt, r, t
        if prefix == "gfLeader" and anchor == "NAME" and b.leaderX and b.leaderY then
            l, bt = b.leaderX, obj.hh + b.leaderY - ph / 2
            r, t = l + pw, bt + ph
        else
            local region = part.region(b)
            if region then
                if part.justify and region.SetJustifyH then
                    region:SetJustifyH(anchor:find("LEFT") and "LEFT" or anchor:find("RIGHT") and "RIGHT" or "CENTER")
                end
                region:ClearAllPoints()
                region:SetPoint(anchor, b.health, anchor, x, y)
            end
            local sx, sy = Sk.SpotOf(anchor, x, y, obj.hw, obj.hh)
            l, bt, r, t = Sk.BoxAt(anchor, sx, sy, pw, ph)
        end
        obj.rects[prefix] = { l, bt, r, t }
        if handle then
            handle:ClearAllPoints()
            handle:SetPoint("CENTER", b.health, "BOTTOMLEFT", (l + r) / 2, (bt + t) / 2)
            handle:SetWidth(max(8, r - l))
            handle:SetHeight(max(8, t - bt))
            handle:Show()
        end
    end

    local function paintHandles(s)
        for _, item in ipairs(STACKS) do
            local handle = obj.handles[item.prefix]
            if handle and handle:IsShown() then
                local mine = obj.rects[item.prefix]
                local covers, names, seen = false, {}, {}
                for _, other in ipairs(partBoxes(s, item.prefix)) do
                    -- a strip of 2 px does not count (the raid mark sits half above the frame's top edge)
                    if Sk.Overlaps(mine, other, 2) then
                        covers = true
                        if not seen[other.label] then
                            seen[other.label] = true
                            names[#names + 1] = other.label
                        end
                    end
                end
                handle.covers = covers
                handle.coverNames = names
                local active = obj.hovered == item.prefix or (obj.drag and obj.drag.prefix == item.prefix)
                if covers then
                    gf.PaintEdges(handle.edges, true, 1, 0.2, 0.2, 1)
                elseif active then
                    gf.PaintEdges(handle.edges, true, 1, 0.85, 0.35, 1)
                else
                    gf.PaintEdges(handle.edges, true, 0.9, 0.75, 0.4, 0.6)
                end
            end
        end
        for _, part in ipairs(PARTS) do
            local handle = obj.handles[part.prefix]
            if handle and handle:IsShown() then
                local active = obj.hovered == part.prefix or (obj.drag and obj.drag.prefix == part.prefix)
                if active then
                    gf.PaintEdges(handle.edges, true, 0.45, 0.9, 1, 1)
                else
                    gf.PaintEdges(handle.edges, true, 0.45, 0.8, 1, 0.35)
                end
            end
        end
    end

    function obj.Draw()
        local s = settings()
        if not s then return end
        local w, h = tonumber(s.gfWidth) or 90, tonumber(s.gfHeight) or 50
        obj.w, obj.h = w, h
        b:SetWidth(w)
        b:SetHeight(h)
        b:SetScale(obj.scale)
        marks:SetScale(obj.scale)
        rangeArrow:SetScale(obj.scale)
        for _, item in ipairs(ALL_DRAG) do
            local handle = obj.handles[item.prefix]
            if handle then handle:SetScale(obj.scale) end
        end
        gf.StyleButton(b, s)
        local powerOn = s.gfPower and (not s.gfPowerManaOnly or (gf.MANA_CLASSES and gf.MANA_CLASSES[SAMPLE_CLASS]))
            and true or false
        b.powerOn = powerOn
        gf.LayoutBars(b, s)
        obj.hw, obj.hh = healthSize(s, w, h, powerOn)
        if not (gf.state and gf.state.created) then A.Rebuild(s) end
        A.StackConf(s, "gfInd", obj.indConf)
        local state = obj.state
        local connected, dead = state ~= "offline", state == "dead"
        -- health, heal, loss
        local cur, most = gf.HealthValues(24480, 36000, connected, dead)
        b.health:SetMinMaxValues(0, most)
        b.health:SetValue(cur)
        local r, g, bl = gf.HealthColor(s.gfHealthColor, SAMPLE_CLASS, cur / most, s, false)
        b.health:SetStatusBarColor(r, g, bl)
        local lr, lg, lb, la
        if not connected then
            lr, lg, lb, la = 0.32, 0.32, 0.32, 0.9
        elseif s.gfHealthColor == "dark" then
            lr, lg, lb = gf.HealthColor("class", SAMPLE_CLASS, 1, s, false)
            lr, lg, lb, la = lr * 0.7, lg * 0.7, lb * 0.7, 0.9
        else
            local c = s.gfLossColor or gf.DEFAULTS.gfLossColor
            lr, lg, lb, la = c[1], c[2], c[3], c[4] or 1
        end
        b.loss:SetVertexColor(lr, lg, lb, la)
        local fillW = min(b.barW, max(0, floor(cur / most * b.barW + 0.5)))
        local showHeal = s.gfHealPrediction and connected and not dead
        local healW = showHeal and floor(b.barW * 0.08 + 0.5) or 0
        local otherW = showHeal and floor(b.barW * 0.06 + 0.5) or 0
        if healW >= 1 then
            b.heal:ClearAllPoints()
            b.heal:SetPoint("TOPLEFT", b.health, "TOPLEFT", fillW, 0)
            b.heal:SetPoint("BOTTOMLEFT", b.health, "BOTTOMLEFT", fillW, 0)
            b.heal:SetWidth(healW)
        end
        gf.Shown(b.heal, healW >= 1)
        if otherW >= 1 then
            b.healOther:ClearAllPoints()
            b.healOther:SetPoint("TOPLEFT", b.health, "TOPLEFT", fillW + healW, 0)
            b.healOther:SetPoint("BOTTOMLEFT", b.health, "BOTTOMLEFT", fillW + healW, 0)
            b.healOther:SetWidth(otherW)
        end
        gf.Shown(b.healOther, otherW >= 1)
        gf.Shown(b.absorb, false)
        if powerOn then
            local pc = PowerBarColor and PowerBarColor.MANA
            local pr, pg, pb = gf.PowerColor(s, "MANA", pc and pc.r or 0, pc and pc.g or 0, pc and pc.b or 1)
            b.power:SetStatusBarColor(pr, pg, pb)
            b.power:SetMinMaxValues(0, 100)
            b.power:SetValue(connected and not dead and 70 or 0)
        end
        -- name and status
        b.nameText:SetText(gf.CutName(L("Лекарь", "Healer"), s.gfNameMax) or "")
        local nr, ng, nb = 1, 1, 1
        if not connected then
            nr, ng, nb = 0.55, 0.55, 0.55
        elseif s.gfNameColor ~= "white" and s.gfHealthColor ~= "class" then
            local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[SAMPLE_CLASS]
            if c then nr, ng, nb = c.r, c.g, c.b end
        end
        b.nameText:SetTextColor(nr, ng, nb)
        local status = gf.StatusText(connected, dead, false, false, s)
        if status then b.statusText:SetText(status) end
        gf.Shown(b.statusText, status ~= nil)
        b.hCur, b.hMax, b.connected, b.dead = cur, most, connected, dead
        b.absTotal = (connected and not dead) and 4500 or 0
        b.htCur, b.htMax, b.htAbs, b.htText, b.htShown = nil, nil, nil, nil, nil
        gf.DrawHealthText(b, s)
        -- states
        gf.ApplyThreat(b, s.gfAggro or "bar", state == "aggro" and 3 or 0, 80, false, true)
        gf.PaintEdges(b.target, state == "target" and s.gfTargetBorder and true or false, 1, 1, 1, 1)
        b:SetAlpha(state == "range" and (tonumber(s.gfRangeAlpha) or 0.4) or 1)
        -- badges: raid mark (skull), role (the picture only), leader
        if s.gfRaidIcon then b.raidIcon:SetTexCoord(0.75, 1, 0.25, 0.5) end
        gf.Shown(b.raidIcon, s.gfRaidIcon and true or false)
        if s.gfRoleIcon then
            if not (gf.SetRoleTexture and gf.SetRoleTexture(b.roleIcon, "HEALER", s.gfRoleSet)) then
                b.roleIcon:SetTexCoord(ROLE_HEALER[1], ROLE_HEALER[2], ROLE_HEALER[3], ROLE_HEALER[4])
            end
        end
        gf.Shown(b.roleIcon, s.gfRoleIcon and true or false)
        local leader = s.rfLeader and gf.leaderTextures and gf.leaderTextures[2]
        if leader then b.leader:SetTexture(leader) end
        gf.Shown(b.leader, leader and true or false)
        local readyTex = state == "ready" and s.rfReady and ((gf.ReadyTexture and gf.ReadyTexture("ready"))
            or "Interface\\RAIDFRAME\\ReadyCheck-Ready")
        if readyTex then b.ready:SetTexture(readyTex) end
        gf.Shown(b.ready, readyTex and true or false)
        -- debuff: the first type the player dispels (magic when none)
        local mask = 0
        if state == "debuff" then
            mask = 1
            local bits = { Magic = 1, Curse = 2, Disease = 4, Poison = 8 }
            for _, kind in ipairs(A.TYPES) do
                if ui.Suite.CanDispel and ui.Suite.CanDispel(kind) then
                    mask = bits[kind]
                    break
                end
            end
        end
        A.DrawDispel(b, s, mask)
        gf.DrawDrink(b, s, connected and not dead and state ~= "debuff")
        -- unified stack filled to Max
        local now = GetTime()
        obj.rects = {}
        obj.counts.gfInd = obj.indConf.on and sampleInd(obj.lists.gfInd, obj.indConf.max, now) or 0
        for _, item in ipairs(STACKS) do drawStack(item, s, now) end
        Sk.Glow(b)
        Sk.FitName(b, s)
        if s.gfPws and Sk.DrawPws then
            Sk.DrawPws(b, 30, now + 22.5, 15, now + 8.25, now, true)
        elseif Sk.ClearPws then
            Sk.ClearPws(b)
        end
        if state == "range" and s.gfRangeArrow ~= false then
            local asz = tonumber(s.gfRangeArrowSize) or 36
            rangeArrow:SetWidth(asz)
            rangeArrow:SetHeight(asz)
            rangeArrow:ClearAllPoints()
            rangeArrow:SetPoint("CENTER", b.health, "CENTER", 0, 0)
            if gf.RangeArrowCoords then
                rangeArrow.tex:SetTexCoord(gf.RangeArrowCoords(-0.6))
                if gf.RangeArrowColor then
                    rangeArrow.tex:SetVertexColor(gf.RangeArrowColor(-0.6))
                end
            elseif gf.RotationCoords then
                rangeArrow.tex:SetTexCoord(gf.RotationCoords(-0.6))
            end
            rangeArrow:Show()
        else
            rangeArrow:Hide()
        end
        if gf.LayoutNameRow then gf.LayoutNameRow(b, s) end
        for _, part in ipairs(PARTS) do drawPart(part, s) end
        paintHandles(s)
        -- marks on the 9 points
        for _, mark in ipairs(obj.marks) do
            local px, py = Sk.PointXY(mark.point, obj.hw, obj.hh)
            mark.tex:ClearAllPoints()
            mark.tex:SetPoint("CENTER", b.health, "BOTTOMLEFT", px, py)
        end
        -- panel size
        local scale = obj.scale
        local width = max(300, w * scale + 40)
        side:SetWidth(width)
        hint:ClearAllPoints()
        hint:SetPoint("TOPLEFT", side, "TOPLEFT", 18, TOP - h * scale - 16)
        if hint.label and hint.label.SetWidth then hint.label:SetWidth(width - 36) end
        if hint.SetWidth then hint:SetWidth(width - 36) end
        local hintH = hint.label and hint.label.GetStringHeight and hint.label:GetStringHeight() or 40
        side:SetHeight(-TOP + h * scale + 16 + max(40, hintH or 40) + 20)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", side, "TOPLEFT", 18 / scale, TOP / scale)
    end

    function obj.Clear()
        local s = settings()
        for _, item in ipairs(STACKS) do
            Sk.Draw(b, b[item.stack], obj.lists[item.prefix], 0, conf(item.prefix), 0)
        end
        Sk.Glow(b)
        if Sk.ClearPws then Sk.ClearPws(b) end
        if s then gf.DrawDrink(b, s, false) end
    end

    function obj.Refresh()
        if obj.dead or not side:IsShown() then return end
        obj.Draw()
        scaleRow:Refresh()
        stateRow:Refresh()
    end

    -- Writes a stack's place; the last write applies (GF.Apply) and refreshes the page and this preview.
    local function store(prefix, anchor, x, y, grow)
        if anchor then ui.SetOption(ID, prefix .. "Anchor", anchor, true) end
        if grow then ui.SetOption(ID, prefix .. "Grow", grow, true) end
        ui.SetOption(ID, prefix .. "X", x, true)
        ui.SetOption(ID, prefix .. "Y", y)
    end
    obj.Store = store

    -- Drag: the spot the stack hangs on follows the cursor; the drop snaps (S.Snap).
    local function cursor()
        local cx, cy = GetCursorPosition()
        local scale = b.health:GetEffectiveScale() or 1
        if scale == 0 then scale = 1 end
        return (cx or 0) / scale, (cy or 0) / scale
    end
    function obj.DragTo(prefix, sx, sy, free)
        local part = PART_BY_PREFIX[prefix]
        if part then
            local anchor, ox, oy = Sk.Snap(obj.hw, obj.hh, sx, sy, free)
            ox, oy = clampLim(ox, part.limit), clampLim(oy, part.limit)
            local drag = obj.drag
            if drag and drag.prefix == prefix then
                drag.anchor, drag.x, drag.y = anchor, ox, oy
                local s = settings()
                if s then
                    drawPart(part, s)
                    if prefix == "gfRole" and gf.LayoutNameRow then
                        gf.LayoutNameRow(b, s)
                        if PART_BY_PREFIX.gfLeader then drawPart(PART_BY_PREFIX.gfLeader, s) end
                    end
                    paintHandles(s)
                end
            end
            return anchor, ox, oy
        end
        local c = conf(prefix)
        local anchor, ox, oy = Sk.Snap(obj.hw, obj.hh, sx, sy, free)
        local grow = fitGrow(anchor, c.grow or "RIGHT")
        local drag = obj.drag
        if drag and drag.prefix == prefix then
            local dc = drag.conf
            for k, v in pairs(c) do dc[k] = v end
            dc.anchor, dc.x, dc.y, dc.grow = anchor, ox, oy, grow
            drag.anchor, drag.x, drag.y, drag.grow = anchor, ox, oy, grow
            local s = settings()
            if s then
                for _, item in ipairs(STACKS) do
                    if item.prefix == prefix then drawStack(item, s, GetTime()) end
                end
                Sk.FitName(b, s)
                paintHandles(s)
            end
        end
        return anchor, ox, oy
    end
    function obj.StartDrag(prefix)
        local part = PART_BY_PREFIX[prefix]
        if part then
            local a, x, y = partPlace(part, settings() or {})
            local sx, sy
            if prefix == "gfLeader" and a == "NAME" and b.leaderX and b.leaderY then
                sx, sy = b.leaderX + (part.size(b, settings() or {}) or 10) / 2, obj.hh + b.leaderY
            else
                sx, sy = Sk.SpotOf(a, x, y, obj.hw, obj.hh)
            end
            local cx, cy = cursor()
            obj.drag = { prefix = prefix, part = part, sx = sx, sy = sy, cx = cx, cy = cy, anchor = a, x = x, y = y }
            marks:Show()
            obj.DragTo(prefix, sx, sy, true)
            return
        end
        local c = conf(prefix)
        local sx, sy = Sk.SpotOf(c.anchor, c.x, c.y, obj.hw, obj.hh)
        local cx, cy = cursor()
        obj.drag = { prefix = prefix, sx = sx, sy = sy, cx = cx, cy = cy, conf = {} }
        marks:Show()
        obj.DragTo(prefix, sx, sy, true)
    end
    function obj.DragStep()
        local drag = obj.drag
        if not drag then return end
        local cx, cy = cursor()
        obj.DragTo(drag.prefix, drag.sx + cx - drag.cx, drag.sy + cy - drag.cy, IsShiftKeyDown() and true or false)
    end
    function obj.StopDrag()
        local drag = obj.drag
        if not drag then return end
        obj.drag = nil
        marks:Hide()
        if drag.anchor then store(drag.prefix, drag.anchor, drag.x, drag.y, drag.grow) end
        obj.Refresh()
    end
    function obj.ResetPlace(prefix)
        store(prefix, ui.GetDefault(ID, prefix .. "Anchor"), ui.GetDefault(ID, prefix .. "X"),
            ui.GetDefault(ID, prefix .. "Y"),
            not PART_BY_PREFIX[prefix] and ui.GetDefault(ID, prefix .. "Grow") or nil)
    end
    function obj.Nudge(prefix, key)
        local part = PART_BY_PREFIX[prefix]
        if part then
            local _, x, y = partPlace(part, settings() or {})
            local nx, ny, ok = Sk.Nudge(x, y, key)
            if ok then store(prefix, nil, clampLim(nx, part.limit), clampLim(ny, part.limit)) end
            return ok
        end
        local c = conf(prefix)
        local x, y, ok = Sk.Nudge(c.x, c.y, key)
        if ok then store(prefix, nil, x, y) end
        return ok
    end

    for _, item in ipairs(ALL_DRAG) do
        local prefix = item.prefix
        local isPart = PART_BY_PREFIX[prefix] ~= nil
        local handle = CreateFrame("Button", nil, side)
        handle:SetFrameLevel(b:GetFrameLevel() + (item.level or 10))
        handle:EnableMouse(true)
        handle:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        handle.edges = {}
        for i = 1, 4 do
            local t = handle:CreateTexture(nil, "OVERLAY")
            t:SetTexture(WHITE)
            handle.edges[i] = t
        end
        gf.PlaceEdges(handle.edges, handle, 1, 1)
        handle:Hide()
        handle:SetScript("OnMouseDown", function(_, button)
            if button == "LeftButton" then
                obj.StartDrag(prefix)
                handle:SetScript("OnUpdate", obj.DragStep)
            end
        end)
        handle:SetScript("OnMouseUp", function(_, button)
            if button == "LeftButton" then
                handle:SetScript("OnUpdate", nil)
                obj.StopDrag()
            elseif button == "RightButton" then
                obj.ResetPlace(prefix)
            end
        end)
        -- the keyboard only while hovered: the arrows nudge, Escape closes the window, other keys do nothing
        handle:SetScript("OnKeyDown", function(_, key)
            if obj.Nudge(prefix, key) then return end
            if key == "ESCAPE" then
                handle:EnableKeyboard(false)
                if ForeverUIOptions then ForeverUIOptions:Hide() end
            end
        end)
        handle:SetScript("OnEnter", function(self)
            obj.hovered = prefix
            self:EnableKeyboard(true)
            local s = settings()
            if s then paintHandles(s) end
            local text = L("ЛКМ — тянуть (Shift — без привязки), стрелки — на 1 пиксель.\nПКМ — вернуть место по "
                .. "умолчанию.\nПока курсор над " .. (isPart and "элементом" or "стеком")
                .. ", клавиши (кроме стрелок и Esc) не работают.", "Left button: "
                .. "drag (Shift: no snapping), arrow keys: 1 pixel.\nRight click: back to the default place.\nWhile the "
                .. "cursor is over the " .. (isPart and "element" or "stack")
                .. ", keys (but the arrows and Esc) do nothing.")
            if self.covers and self.coverNames and #self.coverNames > 0 then
                text = "|cffff4040" .. L("Закрывает: ", "Covers: ") .. table.concat(self.coverNames, " / ") .. "|r\n" .. text
            end
            W.ShowTooltip(self, item.label, text)
        end)
        handle:SetScript("OnLeave", function(self)
            obj.hovered = nil
            self:EnableKeyboard(false)
            local s = settings()
            if s then paintHandles(s) end
            GameTooltip_Hide()
        end)
        handle:SetScript("OnHide", function(self)
            self:EnableKeyboard(false)
            self:SetScript("OnUpdate", nil)
            if obj.drag and obj.drag.prefix == prefix then
                obj.drag = nil
                marks:Hide()
            end
        end)
        obj.handles[prefix] = handle
    end

    side:Hide()
    page:HookScript("OnShow", function()
        if obj.dead then return end
        side:Show()
        obj.Refresh()
    end)
    page:HookScript("OnHide", function()
        if obj.dead then return end
        side:Hide()
        obj.Clear()
    end)
    if page:IsVisible() then
        side:Show()
        obj.Refresh()
    end
    return obj
end

---------------------------------------------------------------------------------------------------
-- List editors: indications and buffs (gfIndications / gfBuffList), the boss list, the preset buttons
---------------------------------------------------------------------------------------------------
local function treeValues()
    local values = { { 0, L("Любая ветка талантов", "Any talent tree") } }
    local names = ui.Suite and ui.Suite.TreeNames and ui.Suite.TreeNames() or {}
    for i = 1, 3 do values[#values + 1] = { i, names[i] or (L("Ветка ", "Tree ") .. i) } end
    return values
end
local glowValues = { { "auto", L("Как обычно (дебафф светится)", "As usual (a debuff glows)") },
    { "on", L("Светится", "Glows") }, { "off", L("Без свечения", "No glow") } }
local glowOf = { [true] = "on", [false] = "off" }
local shapeValues = {
    { "icon", L("Иконка", "Icon") },
    { "square", L("Квадрат", "Square") },
    { "diamond", L("Ромб", "Diamond") },
    { "circle", L("Круг", "Circle") },
}
local shapeNames = { square = L("квадрат", "square"), diamond = L("ромб", "diamond"), circle = L("круг", "circle") }
local function shapeColorOf(e)
    if e and type(e.color) == "table" then return e.color end
    local Sk = GF() and GF().Stacks
    if e and e.harmful then return Sk and Sk.HARM_COLOR or { 0.95, 0.25, 0.25, 1 } end
    return Sk and Sk.SHAPE_COLOR or { 0.25, 0.85, 0.35, 1 }
end

local function familyValues()
    local P = GF() and GF().Presets
    local values = { { "", L("Нет (одно заклинание)", "None (one spell)") } }
    local keys = {}
    for _, key in ipairs(P and P.FAMILY_ORDER or {}) do keys[#keys + 1] = key end
    for _, key in ipairs(keys) do values[#values + 1] = { key, P.FamilyName(key) } end
    return values
end

-- What the list editor does with the typed text (pure, for the tests): "family" (a family key, a member id or a
-- member's name), "spell" (every part is a known id or a name the client knows), "unknown" (an id the client does not
-- know: not added), "name" (a name the client cannot look up: added, with the warning; the client of 3.3.5 knows
-- only the names of the spells of the own spell book), plus the family key.
local function checkSpell(text)
    local P = GF() and GF().Presets
    if P then
        local family = P.FamilyByName(text)
        if family then return "family", family end
    end
    local verdict = "spell"
    for _, part in ipairs(ui.Suite.ParseSpellList(text)) do
        if type(part) == "number" then
            if not GetSpellInfo(part) then return "unknown" end
        elseif not GetSpellInfo(part) and verdict == "spell" then
            if not (P and P.FamilyByName(part)) then verdict = "name" end
        end
    end
    return verdict
end

-- Applies a preset to the lists and returns a short report.
local function presetApply(mode)
    local P, s = GF() and GF().Presets, settings()
    if not (P and s) then return 0 end
    local n = P.Apply(s, playerClass(), mode)
    apply()
    for _, refresh in pairs(shared.editors or {}) do refresh() end
    if shared.preview and shared.preview.Refresh then shared.preview.Refresh() end
    return n
end
shared.PresetApply = presetApply

local function listEditor()
    return function(parent, width)
        local su, Suite = ui.SuiteUI, ui.Suite
        if not (su and Suite and GF() and GF().Presets) then return su and su.Unavailable(parent, width) or 20 end
        local P = GF().Presets
        local key = "gfIndications"
        local state = { index = nil }
        local refresh
        local function list()
            local s = settings()
            if not s then return {} end
            if type(s[key]) ~= "table" then s[key] = {} end
            return s[key]
        end
        local function selected() return state.index and list()[state.index] end
        local function has() return selected() ~= nil end
        local function changed()
            apply()
            if refresh then refresh() end
            if shared.preview and shared.preview.Refresh then shared.preview.Refresh() end
        end
        local function a(field, default) return su.Access(selected, field, default, changed) end
        local y = 0

        -- add by spell id or name (several ids of one entry: "12294, 13218")
        local listWidth = min(width, 420)
        local inputLabel = W.Text(parent, W.fonts.small)
        inputLabel:SetPoint("TOPLEFT", 0, y)
        inputLabel:SetText(L("Заклинание: ID или название, Enter — добавить", "Spell: an id or a name, Enter adds it"))
        y = y - 16
        local input = CreateFrame("EditBox", nil, parent)
        input:SetHeight(22)
        input:SetWidth(max(120, listWidth - 150))
        input:SetPoint("TOPLEFT", 0, y)
        W.Skin(input, { 0, 0, 0, 0.35 }, S.border)
        input:SetFontObject(W.fonts.label)
        input:SetAutoFocus(false)
        input:SetTextInsets(8, 8, 0, 0)
        local warning
        local function add()
            if not settings() then return end
            local text = (input:GetText() or ""):match("^%s*(.-)%s*$")
            if text == "" then return end
            local verdict, family = checkSpell(text)
            if verdict == "unknown" then
                warning:SetText(L("Заклинание не найдено", "Spell not found"))
                return
            end
            warning:SetText(verdict == "name" and L("Заклинание не найдено (добавлено по названию)",
                "Spell not found (added by the name)") or "")
            input:SetText("")
            input:ClearFocus()
            local entry = { spell = text, enabled = true, mine = false, harmful = false }
            if family then
                -- a member of a family: a missing entry of that family
                entry.spell = tostring(P.families[family].ids[1])
                entry.family, entry.missing = family, true
            end
            local entries = list()
            local found = P.Find(entries, entry, playerClass())
            if not found then
                entries[#entries + 1] = entry
                found = #entries
            end
            state.index = found
            changed()
        end
        input:SetScript("OnEnterPressed", add)
        input:SetScript("OnTextChanged", function() if warning then warning:SetText("") end end)
        input:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        if ui.SpellID then ui.SpellID.Attach(input, { list = true }) end
        parent.input = input
        local addButton = W.Button(parent, L("Добавить", "Add"), 140, add, 22)
        addButton:SetPoint("TOPLEFT", input:GetWidth() + 8, y)
        parent.addButton = addButton
        y = y - 24
        warning = W.Text(parent, W.fonts.small)
        warning:SetPoint("TOPLEFT", 0, y)
        warning:SetTextColor(1, 0.25, 0.25)
        warning:SetText("")
        parent.warning = warning
        y = y - 16

        local gap = 8
        local buttonWidth = floor((listWidth - gap * 2) / 3)
        local count = 0
        local buttons = {}
        local function button(text, fn)
            local bt = W.Button(parent, text, buttonWidth, fn, 22)
            bt:SetPoint("TOPLEFT", (count % 3) * (buttonWidth + gap), y - floor(count / 3) * 28)
            count = count + 1
            buttons[#buttons + 1] = bt
            return bt
        end
        local function move(step)
            local entries, i = list(), state.index
            if i and entries[i + step] then
                entries[i], entries[i + step] = entries[i + step], entries[i]
                state.index = i + step
            end
            changed()
        end
        local up = button(L("Выше", "Up"), function() move(-1) end)
        local down = button(L("Ниже", "Down"), function() move(1) end)
        local remove = button(L("Удалить", "Remove"), function()
            if state.index then
                table.remove(list(), state.index)
                state.index = nil
            end
            changed()
        end)
        remove.text:SetTextColor(W.rgba(S.danger))
        y = y - 28
        local presetHint
        local missingButton = W.Button(parent, L("Добавить недостающие из пресета", "Add the missing preset entries"),
            listWidth, function()
                local n = presetApply("missing")
                presetHint:SetText(n > 0 and string.format(L("Добавлено: %d", "Added: %d"), n)
                    or L("Всё из пресета уже в списках", "Everything of the preset is in the lists already"))
            end, 22)
        missingButton:SetPoint("TOPLEFT", 0, y)
        y = y - 28
        local resetButton = W.Button(parent, L("Сбросить список к пресету класса",
            "Reset list to the class preset"), listWidth,
            function()
                su.Confirm(L("Заменить индикации и дебаффы боссов пресетом вашего класса? Ваши записи пропадут "
                    .. "(записи других классов в этом профиле останутся).", "Replace the indications and boss "
                    .. "debuffs with your class preset? Your own entries will be lost (the entries of other classes "
                    .. "in this profile stay)."), function()
                    state.index = nil
                    presetApply("reset")
                    presetHint:SetText(L("Список заменён пресетом класса", "The list is the class preset now"))
                end)
            end, 22)
        resetButton:SetPoint("TOPLEFT", 0, y)
        resetButton.text:SetTextColor(W.rgba(S.danger))
        parent.missingButton, parent.resetButton = missingButton, resetButton
        y = y - 26
        presetHint = W.Text(parent, W.fonts.small)
        presetHint:SetPoint("TOPLEFT", 0, y - 2)
        parent.presetHint = presetHint
        y = y - 20

        local rows = su.List(parent, listWidth, 8, 22, function(index)
            state.index = index
            refresh()
        end)
        rows:SetPoint("TOPLEFT", 0, y)
        parent.list = rows
        y = y - (8 * 22 + 4) - 4
        local empty = W.Text(parent, W.fonts.small)
        empty:SetPoint("TOPLEFT", 0, y)
        empty:SetText(L("Выберите запись в списке или добавьте новую", "Pick an entry in the list or add a new one"))
        parent.empty = empty
        y = y - 18

        local grid = su.Grid(parent, 0, y, width, width >= 470 and 2 or 1)
        grid:Add({ "toggle", L("Включено", "Enabled") }, a("enabled", true), false, has)
        grid:Add({ "text", L("Заклинания (ID или названия через запятую)", "Spells (ids or names, comma separated)"),
            spellDrop = { list = true } }, a("spell", ""), false, has)
        grid:Add({ "select", L("Тип записи", "Entry type"), values = {
            { "buff", L("Обычная аура / HoT", "Regular aura / HoT") },
            { "def", L("Защитный кулдаун", "Defensive cooldown") },
            { "debuff", L("Дебафф", "Debuff") },
            { "missing", L("Отсутствующий баф", "Missing buff") } } }, {
            get = function()
                local e = selected()
                if not e then return "buff" end
                if e.harmful then return "debuff" end
                if e.missing then return "missing" end
                if e.def then return "def" end
                return "buff"
            end,
            set = function(value)
                local e = selected()
                if not e then return end
                e.harmful = value == "debuff"
                e.def = value == "def" or nil
                e.missing = value == "missing" or nil
                if value == "missing" then
                    e.mine = false
                    if not e.family then e.family = P.FamilyOf(e.spell) end
                end
                changed()
            end }, false, has)
        grid:Add({ "toggle", L("Только мои", "Mine only") }, a("mine", false), false,
            function() local e = selected() return e ~= nil and not e.missing end)
        grid:Add({ "select", L("Семейство (равные бафы)", "Family (equal buffs)"), values = familyValues() }, {
            get = function() local e = selected() return e and e.family or "" end,
            set = function(value)
                local e = selected()
                if not e then return end
                e.family = value ~= "" and value or nil
                changed()
            end }, false, function() local e = selected() return e ~= nil and e.missing and true or false end)
        grid:Add({ "select", L("Вид", "Look"), values = shapeValues }, {
            get = function() local e = selected() return e and e.shape or "icon" end,
            set = function(value)
                local e = selected()
                if not e then return end
                if value == "icon" then
                    e.shape = nil
                else
                    e.shape = value
                    if type(e.color) ~= "table" then e.color = ui.CopyTable(shapeColorOf(e)) end
                end
                changed()
            end }, false, has)
        grid:Add({ "color", L("Цвет фигуры", "Shape colour"), alpha = true }, {
            get = function() return shapeColorOf(selected()) end,
            set = function(value)
                local e = selected()
                if not e then return end
                e.color = ui.CopyTable(value)
                changed()
            end }, false, function() local e = selected() return e ~= nil and e.shape ~= nil end)
        grid:Add({ "range", L("Масштаб значка", "Icon scale"), min = 0.5, max = 2, step = 0.05 }, {
            get = function() local e = selected() return e and tonumber(e.scale) or 1 end,
            set = function(value)
                local e = selected()
                if not e then return end
                value = tonumber(value) or 1
                if math.abs(value - 1) < 0.001 then e.scale = nil else e.scale = value end
                changed()
            end }, false, has)
        grid:Add({ "select", L("Свечение", "Glow"), values = glowValues, tooltip = kind == "buff"
            and L("«Как обычно» — светятся только дебаффы, баф без свечения.", "“As usual”: only debuffs glow, a buff "
                .. "does not.") or nil }, {
            get = function() local e = selected() return e and glowOf[e.glow] or "auto" end,
            set = function(value)
                local e = selected()
                if not e then return end
                if value == "on" then e.glow = true elseif value == "off" then e.glow = false else e.glow = nil end
                changed()
            end }, false, has)
        grid:Add({ "select", L("Ветка талантов", "Talent tree"), values = treeValues(), tooltip = L("Запись работает, "
            .. "только пока у вас больше всего очков в этой ветке.", "The entry works only while this tree has the most "
            .. "of your points.") }, {
            get = function() local e = selected() return e and tonumber(e.spec) or 0 end,
            set = function(value)
                local e = selected()
                if not e then return end
                value = tonumber(value) or 0
                e.spec = value ~= 0 and value or nil
                changed()
            end }, false, has)
        grid:Add({ "text", L("Дебаффы боссов (ID через запятую)", "Boss debuffs (ids, comma separated)"),
            tooltip = L("Всегда впереди стека индикаций, со свечением. «Добавить недостающие из пресета» "
                .. "возвращает стартовый список ЦЛК и РС.", "Always first in the indication stack, glowing. “Add "
                .. "the missing preset entries” brings back the start list of ICC and RS.") },
            su.Access(settings, "gfBossList", P.BOSS, changed), true)

        local trees = ui.Suite.TreeNames and ui.Suite.TreeNames() or {}
        local function render(row, entry)
            local first = Suite.ParseSpellList(entry.spell)[1]
            local family = entry.missing and P.families[entry.family or entry.spell]
            local name, icon = Suite.SpellInfo(family and family.ids[1] or first)
            local Sk = GF() and GF().Stacks
            local shapeTex = entry.shape and Sk and Sk.SHAPES and Sk.SHAPES[entry.shape]
            if shapeTex then
                local c = shapeColorOf(entry)
                row.icon:SetTexture(shapeTex)
                row.icon:SetTexCoord(0, 1, 0, 1)
                row.icon:SetVertexColor(c[1] or 1, c[2] or 1, c[3] or 1, c[4] or 1)
            else
                row.icon:SetTexture(icon or QUESTION)
                row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                row.icon:SetVertexColor(1, 1, 1, 1)
            end
            row.text:SetText((entry.enabled == false and "|cff888888" or "") .. (name or entry.name or tostring(first or "?")))
            local tags = {}
            if entry.harmful then tags[#tags + 1] = L("дебафф", "debuff")
            elseif entry.missing then tags[#tags + 1] = L("если нет", "if missing")
            elseif entry.def then tags[#tags + 1] = L("сейв", "defensive") end
            if entry.mine then tags[#tags + 1] = L("мои", "mine") end
            if shapeNames[entry.shape] then tags[#tags + 1] = shapeNames[entry.shape] end
            local sc = tonumber(entry.scale)
            if sc and sc > 0 and sc ~= 1 then tags[#tags + 1] = floor(sc * 100 + 0.5) .. "%" end
            if tonumber(entry.spec) and entry.spec ~= 0 then tags[#tags + 1] = trees[entry.spec] or ("#" .. entry.spec) end
            row.sub:SetText(table.concat(tags, ", "))
        end
        refresh = function()
            local entries = list()
            if state.index and not entries[state.index] then state.index = nil end
            rows:SetItems(entries, render)
            rows:Select(state.index)
            grid:Refresh()
            for _, bt in ipairs({ up, down, remove }) do
                if state.index then bt:Enable() else bt:Disable() end
            end
            if settings() then addButton:Enable() else addButton:Disable() end
            W.SetVisible(empty, state.index == nil)
        end
        parent.refresh = refresh
        parent.select = function(index)
            state.index = index
            refresh()
        end
        shared.editors = shared.editors or {}
        shared.editors.ind = refresh
        ui.RegisterCallback("SuiteProfileChanged", function()
            state.index = nil
            refresh()
        end, "GroupFramesListEditor")
        refresh()
        return -y + grid:Height()
    end
end

---------------------------------------------------------------------------------------------------
-- Stack settings (both stacks; places are dragged in the preview or set here)
---------------------------------------------------------------------------------------------------
local fills = { { "down", L("Сверху вниз", "Top down") }, { "up", L("Снизу вверх", "Bottom up") } }
local warns = { { "glow", L("Свечение", "Glow") }, { "blink", L("Мигание", "Blink") }, { "off", L("Нет", "Off") } }
local modes = { { "min", L("3 с или 25%, что меньше", "3 s or 25%, the smaller") },
    { "sec", L("Секунды", "Seconds") }, { "pct", L("Проценты", "Percent") } }
local growths = { { "CENTER", L("В стороны от точки", "Sideways from the point") },
    { "RIGHT", L("Вправо", "Right") }, { "LEFT", L("Влево", "Left") },
    { "UP", L("Вверх", "Up") }, { "DOWN", L("Вниз", "Down") } }

local function stack(prefix, size, place, list, maxDef)
    local function add(opt) list[#list + 1] = opt end
    add(o("select", prefix .. "Anchor", "Место", "Place", place[1], { values = anchors,
        apply = function()
            local s = settings()
            if s then
                local fitted = fitGrow(s[prefix .. "Anchor"], s[prefix .. "Grow"])
                if fitted ~= s[prefix .. "Grow"] then s[prefix .. "Grow"] = fitted end
            end
            apply()
        end,
        tooltip = L("Точка полосы здоровья, к которой привязан стек. Проще — перетащить стек в предпросмотре.",
            "The point of the health bar the stack hangs on. Easier: drag the stack in the preview.") }))
    add(o("range", prefix .. "X", "Смещение по X", "X offset", place[2], { min = -60, max = 60, step = 1 }))
    add(o("range", prefix .. "Y", "Смещение по Y", "Y offset", place[3], { min = -40, max = 40, step = 1 }))
    add(o("select", prefix .. "Grow", "Направление", "Direction", place[4], { values = growths }))
    add(o("range", prefix .. "Size", "Размер значков", "Icon size", size, { min = 6, max = 30, step = 1 }))
    add(o("range", prefix .. "Max", "Значков не больше", "Most icons", maxDef or 5, { min = 1, max = 8, step = 1,
        tooltip = L("Слишком много значков не влезут в полосу и закроют имя.", "Too many icons do not fit the bar "
            .. "and cover the name.") }))
    add(o("select", prefix .. "Fill", "Затемнение по ходу времени", "Darkening as time goes", "down", { values = fills }))
    add(o("select", prefix .. "Warn", "Когда аура кончается", "When the aura runs out", "glow", { values = warns }))
    add(o("select", prefix .. "WarnMode", "Порог", "Threshold", "min", { values = modes,
        depends = function(get) return get(prefix .. "Warn") ~= "off" end }))
    add(o("range", prefix .. "WarnSec", "Порог, секунд", "Threshold, seconds", 3, { min = 1, max = 15, step = 1,
        depends = function(get) return get(prefix .. "Warn") ~= "off" and get(prefix .. "WarnMode") ~= "pct" end }))
    add(o("range", prefix .. "WarnPct", "Порог, %", "Threshold, %", 25, { min = 5, max = 75, step = 5,
        depends = function(get) return get(prefix .. "Warn") ~= "off" and get(prefix .. "WarnMode") ~= "sec" end }))
    add(o("toggle", prefix .. "Timer", "Оставшееся время цифрами", "Time left in digits", false))
    add(o("toggle", prefix .. "Stacks", "Число зарядов", "Charge count", true))
    return list
end

local G_FRAME, G_AURA, G_BADGE = L("Фрейм", "Frame"), L("Ауры", "Auras"), L("Значки", "Badges")
local function layoutApply() if GF() and GF().Apply then GF().Apply() end end

ui.RegisterOptions(ID, {
    title = L("Фреймы группы и рейда", "Party and raid frames"),
    description = L("Фреймы группы и рейда ForeverUI: полосы, состояния, рассеиваемые дебаффы, стеки индикаций, значки.",
        "ForeverUI party and raid frames: bars, states, dispellable debuffs, indication stacks, badges."),
    icon = "Interface\\Icons\\Spell_Holy_PrayerOfHealing",
    group = "frames",
    order = 3,
    enable = "gfEnabled",
    layout = "list",
    preview = {
        build = buildPreview,
        select = function(obj) obj.Refresh() end,
        refresh = function(obj) obj.Refresh() end,
    },
    db = function()
        local suite = ui.Suite
        if suite and suite.ready and GF() and GF().Settings then return GF().Settings() end
    end,
    apply = apply,
    sections = {
        { id = "general", title = L("Общее", "General"), group = G_FRAME,
            description = L("Выберите размер → перетащите стеки и значки в предпросмотре → проверьте списки индикаций.",
                "Pick the size → drag the stacks and badges in the preview → check the indication lists."), options = {
            { "toggle", "gfEnabled", L("Свои фреймы группы и рейда", "Own party and raid frames"), default = true,
                width = "full", reload = true, apply = gfCall("ApplyEnabled") },
            o("toggle", "gfHideParty", "Скрыть фреймы группы клиента", "Hide the client's party frames", true,
                { apply = gfCall("ApplyHiding") }),
            o("toggle", "gfHideRaid", "Скрыть фреймы рейда клиента", "Hide the client's raid frames", true,
                { apply = gfCall("ApplyHiding") }),
            o("toggle", "gfHideManager", "Скрыть боковую панель рейда", "Hide the raid side panel", false,
                { apply = gfCall("ApplyHiding") }),
            { "toggle", "gfUseStockFrames", L("Вернуть штатные фреймы группы и рейда", "Use stock party and raid frames"),
                default = false, width = "full", reload = true, ignoreEnable = true,
                apply = function(key, value)
                    local gf = GF()
                    if gf and gf.ApplyStockToggle then gf.ApplyStockToggle(key, value) end
                end,
                tooltip = L("Включите, чтобы вернуть штатные фреймы группы и рейда Blizzard (отключает фреймы ForeverUI и снимает скрытие рамок клиента). Снимите галочку, чтобы переключиться обратно на фреймы ForeverUI. Требуется /reload.",
                    "Enable to restore Blizzard's stock party and raid frames (disables ForeverUI frames and stops hiding client frames). Uncheck to switch back to ForeverUI frames. Requires /reload.") },
            o("range", "gfWidth", "Ширина", "Width", 90, { min = 40, max = 160, step = 1 }),
            o("range", "gfHeight", "Высота", "Height", 50, { min = 20, max = 80, step = 1 }),
            o("range", "gfSpacing", "Отступ между фреймами", "Spacing", 0, { min = 0, max = 10, step = 1 }),
            o("range", "gfGroupSpacing", "Отступ между группами", "Group spacing", 0, { min = 0, max = 20, step = 1 }),
            o("select", "gfOrientation", "Группы рейда", "Raid groups", "groupsInColumns", { values = {
                { "groupsInColumns", L("Колонками", "In columns") }, { "groupsInRows", L("Рядами", "In rows") } } }),
            { "range", "rfGroupsPerLine", L("Количество столбцов", "Columns"), min = 1, max = 8, step = 1, default = 5,
                protected = true, apply = layoutApply,
                tooltip = L("Сколько столбцов (или рядов) ставить рядом, прежде чем переходить на следующую строку.",
                    "How many columns (or rows) sit side by side before wrapping to the next line.") },
            o("toggle", "gfSortByRole", "Сортировать по ролям", "Sort by role", false, { protected = true, apply = layoutApply,
                tooltip = L("Выстраивает участников по ролям (по назначению и талантам). В бою новый порядок применится после боя.",
                    "Orders members by role (assignment and talents). In combat, the new order applies after combat.") }),
            o("select", "gfRoleOrder", "Порядок ролей", "Role order", "TANK,HEALER,DAMAGER", {
                depends = "gfSortByRole", protected = true, apply = layoutApply, values = {
                    { "TANK,HEALER,DAMAGER", L("Танки → Лекари → Бойцы", "Tanks → Healers → Damage") },
                    { "HEALER,TANK,DAMAGER", L("Лекари → Танки → Бойцы", "Healers → Tanks → Damage") },
                    { "DAMAGER,HEALER,TANK", L("Бойцы → Лекари → Танки", "Damage → Healers → Tanks") },
                    { "TANK,DAMAGER,HEALER", L("Танки → Бойцы → Лекари", "Tanks → Damage → Healers") },
                } }),
            o("toggle", "gfShowPlayerInParty", "Свой фрейм в группе", "Own frame in a party", true),
            o("toggle", "gfPets", "Питомцы", "Pets", false),
            { "select", "rfPartyShow", L("Фреймы группы", "Party frames"), default = "client", protected = true,
                apply = layoutApply, values = visibility, tooltip = L("«Показывать всегда» — ваш фрейм и вне группы, "
                    .. "«Отключить» — фреймов группы нет.", "“Always show”: your frame outside a group too; “Off”: no "
                    .. "party frames.") },
            { "select", "rfRaidShow", L("Фреймы рейда", "Raid frames"), default = "client", protected = true,
                apply = layoutApply, values = visibility },
            { "select", "rfGrowth", L("Рост группы", "Group growth"), default = "center", apply = apply, values = {
                { "center", L("От центра в обе стороны", "From the centre to both sides") },
                { "corner", L("От левого верхнего угла", "From the top-left corner") },
            } },
            { "toggle", "rfHandle", L("Ручка перетаскивания", "Drag handle"), default = true, apply = apply },
        } },
        { id = "bars", title = L("Полосы", "Bars"), group = G_FRAME, options = {
            o("select", "gfHealthColor", "Цвет здоровья", "Health colour", "class", { values = {
                { "class", L("Цвет класса", "Class colour") }, { "dark", L("Тёмный", "Dark") },
                { "gradient", L("От зелёного к красному", "Green to red") }, { "custom", L("Свой", "Custom") } } }),
            o("color", "gfHealthCustom", "Свой цвет здоровья", "Custom health colour", { 0.2, 0.75, 0.3 },
                { depends = function(get) return get("gfHealthColor") == "custom" end }),
            o("color", "gfLossColor", "Потерянное здоровье", "Lost health", { 0.32, 0.06, 0.06, 0.9 }, { alpha = true,
                depends = function(get) return get("gfHealthColor") ~= "dark" end }),
            o("toggle", "gfHealPrediction", "Входящее лечение", "Incoming heals", true),
            o("toggle", "gfAbsorb", "Щиты-поглощения", "Absorb shields", true, { tooltip = L("На этом сервере может "
                .. "не отображаться.", "May not show on this server.") }),
            { "media", "rfHealthTexture", L("Текстура здоровья", "Health texture"), kind = "statusbar", ignoreGlobal = true,
                default = "WoW Forever Stat", apply = apply },
            { "color", "rfBackgroundColor", L("Фон фрейма", "Frame background"), alpha = true,
                default = { 0.07, 0.07, 0.08, 0.9 }, apply = apply },
            { "toggle", "rfBackgroundForever", L("Фон WoW Forever", "WoW Forever background"), default = true, apply = apply },
            o("toggle", "gfPower", "Полоса ресурса", "Power bar", true),
            o("toggle", "gfPowerManaOnly", "Ресурс только у классов с маной", "Power only for mana users", false,
                { depends = "gfPower" }),
            { "media", "rfPowerTexture", L("Текстура ресурса", "Power texture"), kind = "statusbar", ignoreGlobal = true,
                default = "WoW Forever Stat", apply = apply, depends = "gfPower" },
            { "select", "rfPowerColorMode", L("Цвет ресурса", "Power colour"), default = "light", apply = apply,
                depends = "gfPower", values = {
                { "light", L("Светлее, чем в клиенте", "Lighter than the client") },
                { "client", L("Как в клиенте", "Client") }, { "custom", L("Свой по типу", "Custom per type") } } },
            { "range", "rfPowerLighten", L("Осветление", "Lighten"), min = 0, max = 60, step = 5, default = 25,
                suffix = "%", apply = apply,
                depends = function(get) return get("gfPower") and get("rfPowerColorMode") == "light" end },
            { "color", "rfPowerColorMana", L("Мана", "Mana"), default = { 0.28, 0.72, 1 }, apply = apply,
                depends = function(get) return get("gfPower") and get("rfPowerColorMode") == "custom" end },
            { "color", "rfPowerColorRage", L("Ярость", "Rage"), default = { 0.9, 0.22, 0.22 }, apply = apply,
                depends = function(get) return get("gfPower") and get("rfPowerColorMode") == "custom" end },
            { "color", "rfPowerColorEnergy", L("Энергия", "Energy"), default = { 1, 0.88, 0.3 }, apply = apply,
                depends = function(get) return get("gfPower") and get("rfPowerColorMode") == "custom" end },
            { "color", "rfPowerColorRunic", L("Сила рун", "Runic power"), default = { 0.25, 0.8, 1 }, apply = apply,
                depends = function(get) return get("gfPower") and get("rfPowerColorMode") == "custom" end },
            { "range", "rfPowerHeight", L("Высота полосы", "Bar height"), min = 0, max = 16, step = 1, default = 0,
                protected = true, apply = apply, depends = "gfPower",
                tooltip = L("0 — стандартная (4 px). Полоса здоровья занимает остальное место.", "0 is the standard "
                    .. "(4 px). The health bar takes the rest.") },
            { "range", "rfPowerGap", L("Зазор над полосой", "Gap above the bar"), min = 0, max = 3, step = 1, default = 0,
                protected = true, apply = apply, depends = "gfPower" },
            { "toggle", "rfPowerDivider", L("Разделитель над полосой", "Divider above the bar"), default = false,
                apply = apply, depends = "gfPower" },
            { "color", "rfPowerDividerColor", L("Цвет разделителя", "Divider colour"), alpha = true,
                default = { 0, 0, 0, 0.9 }, apply = apply,
                depends = function(get) return get("gfPower") and get("rfPowerDivider") end },
            { "toggle", "rfPowerBack", L("Свой фон под ресурсом", "Own background under the power"), default = false,
                apply = apply, depends = "gfPower" },
            { "color", "rfPowerBackColor", L("Цвет фона", "Background colour"), alpha = true,
                default = { 0.03, 0.06, 0.14, 0.85 }, apply = apply,
                depends = function(get) return get("gfPower") and get("rfPowerBack") end },
        } },
        { id = "name", title = L("Имя, ХП и статус", "Name, health and status"), group = G_FRAME, options = {
            o("range", "gfNameSize", "Размер имени", "Name size", 10, { min = 6, max = 18, step = 1 }),
            o("select", "gfNameColor", "Цвет имени", "Name colour", "class", { values = {
                { "class", L("Цвет класса (белый на полосе цвета класса)", "Class colour (white on a class bar)") },
                { "white", L("Белый", "White") } } }),
            o("range", "gfNameMax", "Букв в имени (0 — сколько влезет)", "Letters of the name (0: as many as fit)", 0,
                { min = 0, max = 20, step = 1 }),
            o("toggle", "gfStatusText", "Текст состояния", "Status text", true, { tooltip = L("«Мёртв», «Призрак», "
                .. "«Не в сети», «АФК».", "“Dead”, “Ghost”, “Offline”, “AFK”.") }),
            { "toggle", "rfAfk", L("Показывать АФК", "Show AFK"), default = true, apply = apply, depends = "gfStatusText" },
            o("toggle", "gfHealthText", "Текст здоровья", "Health text", true),
            o("select", "gfHealthTextFormat", "Формат здоровья", "Health format", "health_percent",
                { values = healthFormatValues, depends = "gfHealthText" }),
            o("select", "gfHealthTextFormat2", "Второй формат здоровья", "Second health format", "none",
                { values = healthFormat2Values, depends = "gfHealthText" }),
            o("select", "gfHealthTextSep", "Разделитель форматов", "Format separator", " ",
                { values = healthSepValues,
                    depends = function(get) return get("gfHealthText") and get("gfHealthTextFormat2") ~= "none" end }),
            o("select", "gfHealthTextShields", "Щиты (поглощение)", "Shields (absorbs)", "none",
                { values = healthShieldValues, depends = "gfHealthText" }),
            o("toggle", "gfHealthTextHideFull", "Скрывать при полном или пустом ХП", "Hide if full or empty", false,
                { depends = "gfHealthText" }),
            o("range", "gfHealthTextSize", "Размер текста ХП", "Health text size", 9,
                { min = 6, max = 18, step = 1, depends = "gfHealthText" }),
            o("select", "gfHealthTextColor", "Цвет текста ХП", "Health text colour", "white", { depends = "gfHealthText",
                values = { { "white", L("Белый", "White") }, { "class", L("Цвет класса", "Class colour") },
                    { "custom", L("Свой цвет", "Custom colour") } } }),
            o("color", "gfHealthTextCustom", "Свой цвет текста ХП", "Custom health text colour", { 1, 1, 1 },
                { depends = function(get) return get("gfHealthText") and get("gfHealthTextColor") == "custom" end }),
            o("select", "gfHealthTextAnchor", "Место текста ХП", "Health text position", "CENTER",
                { values = anchors, depends = "gfHealthText" }),
            o("range", "gfHealthTextX", "Текст ХП: смещение X", "Health text: offset X", 0,
                { min = -40, max = 40, step = 1, depends = "gfHealthText" }),
            o("range", "gfHealthTextY", "Текст ХП: смещение Y", "Health text: offset Y", 0,
                { min = -40, max = 40, step = 1, depends = "gfHealthText" }),
            { "toggle", "rfDrink", L("Питьё", "Drinking"), default = true, apply = apply },
            { "select", "rfDrinkStyle", L("Вид питья", "Drinking style"), default = "text", depends = "rfDrink",
                apply = apply, values = { { "text", L("«Пьёт - - -»", "“Drinking - - -”") },
                    { "mana", L("«Пьёт» и % маны", "“Drinking” and mana %") } } },
            { "toggle", "rfDrinkManaOnly", L("Питьё только у классов с маной", "Drinking: mana users only"),
                default = true, depends = "rfDrink", apply = apply },
            { "select", "rfDrinkAnchor", L("Место питья", "Drinking position"), values = anchors, default = "BOTTOMLEFT",
                depends = "rfDrink", apply = apply },
            { "range", "rfDrinkX", L("Питьё: смещение X", "Drinking: offset X"), min = -40, max = 40, step = 1,
                default = 2, depends = "rfDrink", apply = apply },
            { "range", "rfDrinkY", L("Питьё: смещение Y", "Drinking: offset Y"), min = -40, max = 40, step = 1,
                default = 2, depends = "rfDrink", apply = apply },
            { "range", "rfDrinkScale", L("Масштаб питья", "Drinking scale"), min = 0.5, max = 2.5, step = 0.05,
                default = 1, depends = "rfDrink", apply = apply },
        } },
        { id = "states", title = L("Состояния", "States"), group = G_FRAME, options = {
            o("range", "gfRangeAlpha", "Прозрачность вне радиуса", "Opacity out of range", 0.4,
                { min = 0.1, max = 1, step = 0.05 }),
            o("toggle", "gfRangeArrow", "Стрелка направления вне радиуса", "Out-of-range direction arrow", true,
                { tooltip = L("При наведении на фрейм союзника вне досягаемости показывает стрелку, в какую сторону к нему бежать.",
                    "When hovering an out-of-range ally's frame, shows an arrow pointing toward them.") }),
            o("range", "gfRangeArrowSize", "Размер стрелки", "Arrow size", 36,
                { min = 12, max = 44, step = 2, depends = "gfRangeArrow" }),
            o("select", "gfAggro", "Угроза", "Aggro", "bar", { values = {
                { "bar", L("Полоса сверху", "Top bar") },
                { "blink", L("Мигающий квадрат", "Blinking square") },
                { "border", L("Рамка внутри", "Inner border") },
                { "bar+border", L("Полоса и рамка", "Bar and border") },
                { "off", L("Нет", "Off") },
            } }),
            o("toggle", "gfTargetBorder", "Белая линия у цели", "A white line on the target", true),
            { "toggle", "rfHover", L("Подсветка наведения", "Hover highlight"), default = true, apply = apply },
            { "select", "rfHoverStyle", L("Вид подсветки", "Highlight style"), default = "both", depends = "rfHover",
                apply = apply, values = { { "both", L("Рамка и осветление", "Border and wash") },
                    { "border", L("Только рамка", "Border only") }, { "fill", L("Только осветление", "Wash only") } } },
            { "color", "rfHoverColor", L("Цвет и прозрачность наведения", "Hover colour and opacity"), alpha = true,
                default = { 1, 1, 1, 0.85 }, depends = "rfHover", apply = apply },
            o("select", "gfTooltip", "Подсказка при наведении", "Hover tooltip", "name", { values = {
                { "name", L("Только на имени", "Name only") },
                { "frame", L("На всём фрейме", "Whole frame") },
                { "outOfCombat", L("На фрейме (вне боя)", "Whole frame (out of combat)") },
                { "off", L("Выключено", "Off") },
            }, tooltip = L("Показывает стандартную подсказку игрока (GameTooltip) при наведении на имя или весь фрейм.",
                "Shows the standard unit tooltip when hovering the name or the whole frame.") }),
        } },
        { id = "debuffs", title = L("Дебаффы", "Debuffs"), group = G_AURA,
            description = L("Рассеиваемые дебаффы — градиентом цвета типа по полосе здоровья и маленькими значками "
                .. "типов. Неснимаемые дебаффы боссов — в стеке индикаций.", "Dispellable debuffs: a gradient of the "
                .. "type colour over the health bar and small type icons. Boss debuffs you cannot dispel go into the "
                .. "indication stack."), options = {
            o("toggle", "gfDispel", "Градиент рассеиваемых дебаффов", "Dispellable debuff gradient", true),
            o("toggle", "gfDispelMine", "Только то, что рассеиваю я", "Only what I can dispel", true,
                { tooltip = L("Если класс ничего не рассеивает — все четыре типа.",
                    "If your class dispels nothing, all four types.") }),
            o("select", "gfDispelHeight", "Высота градиента", "Gradient height", "full", { depends = "gfDispel",
                values = { { "full", L("Вся полоса", "Whole bar") }, { "half", L("Нижняя половина", "Lower half") } } }),
            o("range", "gfDispelAlpha", "Прозрачность градиента", "Gradient opacity", 0.8,
                { min = 0.2, max = 1, step = 0.05, depends = "gfDispel" }),
            o("toggle", "gfDispelIcons", "Значки типов дебаффов", "Debuff type icons", true,
                { depends = "!gfDispel", tooltip = L("При включённом градиенте значки показываются всегда.",
                    "While the gradient is on, the icons always show.") }),
            o("range", "gfDispelIconSize", "Размер значков типов", "Type icon size", 12, { min = 6, max = 24, step = 1,
                depends = function(get) return get("gfDispel") or get("gfDispelIcons") end }),
            o("select", "gfDispelIconAnchor", "Место значков типов", "Type icons position", "TOPRIGHT",
                { values = anchors, depends = function(get) return get("gfDispel") or get("gfDispelIcons") end }),
            o("range", "gfDispelIconX", "Значки типов: смещение X", "Type icons: offset X", -2,
                { min = -40, max = 40, step = 1,
                    depends = function(get) return get("gfDispel") or get("gfDispelIcons") end }),
            o("range", "gfDispelIconY", "Значки типов: смещение Y", "Type icons: offset Y", -2,
                { min = -40, max = 40, step = 1,
                    depends = function(get) return get("gfDispel") or get("gfDispelIcons") end }),
        } },
        { id = "indications", title = L("Индикации", "Indications"), group = G_AURA,
            description = L("Общий стек слева направо: дебаффы → защитные кулдауны → ваши HoT'ы и индикации → "
                .. "отсутствующие бафы класса. Списки заданы пресетом класса; записи с веткой талантов работают только в ней.",
                "Unified stack left to right: debuffs → defensive CDs → your HoTs and indications → missing class buffs. "
                .. "The lists come from the class preset; an entry with a talent tree works only in that tree."),
            options = (function()
                local list = {
                    o("toggle", "gfInd", "Стек индикаций", "Indication stack", true),
                    o("select", "gfIndOrder", "Порядок внутри группы", "Order within group", "newest", { values = {
                        { "newest", L("Новые впереди", "Newest first") },
                        { "list", L("Постоянный, по списку", "Fixed, by the list") } } }),
                    o("toggle", "gfBossDebuffs", "Дебаффы боссов", "Boss debuffs", true),
                    o("toggle", "gfMissingBuffs", "Отсутствующие бафы класса", "Missing class buffs", true),
                    o("toggle", "gfMissingOutOfCombat", "Отсутствующие бафы только вне боя",
                        "Missing buffs only out of combat", true, { depends = "gfMissingBuffs" }),
                    o("range", "gfIndFirstScale", "Масштаб первого значка", "First icon scale", 1.25,
                        { min = 1, max = 1.6, step = 0.05 }),
                }
                stack("gfInd", 14, { "BOTTOMLEFT", 2, 2, "RIGHT" }, list, 5)
                list[#list + 1] = { "custom", build = listEditor(), refresh = function(holder)
                    if holder.refresh then holder.refresh() end
                end }
                return list
            end)() },
        { id = "pws", title = L("Щит жреца", "Priest shield"), group = G_AURA,
            description = L("Отдельный радиальный индикатор «Слова силы: Щит» и «Ослабленной души»: жёлтый внешний "
                .. "сектор — таймер щита, красный центр — Ослабленная душа.",
                "Dedicated radial indicator for Power Word: Shield and Weakened Soul: yellow outer sector = shield "
                .. "timer, red centre = Weakened Soul."),
            options = {
            o("toggle", "gfPws", "Отдельный индикатор щита", "Dedicated shield indicator", true),
            o("select", "gfPwsShape", "Форма", "Shape", "diamond", { depends = "gfPws", values = {
                { "diamond", L("Ромб", "Diamond") },
                { "circle", L("Круг", "Circle") },
                { "square", L("Квадрат", "Square") },
            } }),
            o("select", "gfPwsAnim", "Анимация таймера", "Timer animation", "radial", { depends = "gfPws", values = {
                { "radial", L("Радиальная (по часовой)", "Radial (clockwise)") },
                { "up", L("Затемнение снизу вверх (как в стеке)", "Fill up (like stack)") },
                { "down", L("Затемнение сверху вниз (как в стеке)", "Fill down (like stack)") },
            } }),
            o("toggle", "gfPwsMine", "Только мой щит", "Only my shield", false, { depends = "gfPws",
                tooltip = L("Если выключено, чужой щит показывается полупрозрачным.",
                    "When off, shields from other priests are shown semi-transparent.") }),
            o("range", "gfPwsSize", "Размер", "Size", 15, { min = 8, max = 32, step = 1, depends = "gfPws" }),
            o("select", "gfPwsAnchor", "Место", "Position", "BOTTOMRIGHT", { values = anchors, depends = "gfPws" }),
            o("range", "gfPwsX", "Смещение X", "Offset X", -2, { min = -40, max = 40, step = 1, depends = "gfPws" }),
            o("range", "gfPwsY", "Смещение Y", "Offset Y", 2, { min = -40, max = 40, step = 1, depends = "gfPws" }),
        } },
        { id = "badges", title = L("Значки", "Badges"), group = G_BADGE, options = {
            { "toggle", "rfLeader", L("Значок лидера", "Leader icon"), default = true, apply = apply },
            { "toggle", "rfLeaderAssist", L("Помощники рейда", "Raid assistants"), default = true, depends = "rfLeader",
                apply = apply },
            -- own place of the leader icon (gfLeader*): the old module's rfLeader* stay on the raid page
            o("range", "gfLeaderSize", "Размер лидера", "Leader size", 10, { min = 6, max = 32, step = 1,
                depends = "rfLeader" }),
            o("select", "gfLeaderAnchor", "Место лидера", "Leader position", "NAME", { values = leaderAnchors,
                depends = "rfLeader" }),
            o("range", "gfLeaderX", "Лидер: смещение X", "Leader: offset X", 2, { min = -40, max = 40, step = 1,
                depends = "rfLeader" }),
            o("range", "gfLeaderY", "Лидер: смещение Y", "Leader: offset Y", 0, { min = -40, max = 40, step = 1,
                depends = "rfLeader" }),
            { "toggle", "rfReady", L("Значок проверки готовности", "Ready check icon"), default = true, apply = apply },
            { "range", "rfReadySize", L("Размер готовности", "Ready size"), min = 8, max = 40, step = 1, default = 16,
                depends = "rfReady", apply = apply },
            { "select", "rfReadyAnchor", L("Место готовности", "Ready position"), values = anchors, default = "CENTER",
                depends = "rfReady", apply = apply },
            { "range", "rfReadyX", L("Готовность: смещение X", "Ready: offset X"), min = -40, max = 40, step = 1,
                default = 0, depends = "rfReady", apply = apply },
            { "range", "rfReadyY", L("Готовность: смещение Y", "Ready: offset Y"), min = -40, max = 40, step = 1,
                default = 0, depends = "rfReady", apply = apply },
            o("toggle", "gfRaidIcon", "Метка рейда", "Raid mark", true),
            o("range", "gfRaidIconSize", "Размер метки", "Mark size", 10, { min = 6, max = 24, step = 1,
                depends = "gfRaidIcon" }),
            o("select", "gfRaidIconAnchor", "Место метки", "Mark position", "TOP", { values = anchors,
                depends = "gfRaidIcon" }),
            o("range", "gfRaidIconX", "Метка: смещение X", "Mark: offset X", 0, { min = -40, max = 40, step = 1,
                depends = "gfRaidIcon" }),
            o("range", "gfRaidIconY", "Метка: смещение Y", "Mark: offset Y", 6, { min = -40, max = 40, step = 1,
                depends = "gfRaidIcon" }),
            o("toggle", "gfRoleIcon", "Значок роли", "Role icon", true, { tooltip = L("Определяется по назначению в группе и по талантам участников.",
                "Detected from the group role assignment and members' talents.") }),
            { "toggle", "rfHideDamagerIcon", L("Скрывать значок бойца (ДД)", "Hide the damage dealer icon"),
                default = true, apply = apply, depends = "gfRoleIcon" },
            o("select", "gfRoleSet", "Вид значка роли", "Role icon style", "blizzard2",
                { values = roleSetValues, depends = "gfRoleIcon" }),
            o("range", "gfRoleSize", "Размер значка роли", "Role icon size", 11,
                { min = 6, max = 28, step = 1, depends = "gfRoleIcon" }),
            o("select", "gfRoleAnchor", "Место значка роли", "Role icon position", "TOPLEFT",
                { values = anchors, depends = "gfRoleIcon" }),
            o("range", "gfRoleX", "Роль: смещение X", "Role: offset X", 2,
                { min = -40, max = 40, step = 1, depends = "gfRoleIcon" }),
            o("range", "gfRoleY", "Роль: смещение Y", "Role: offset Y", -5,
                { min = -40, max = 40, step = 1, depends = "gfRoleIcon" }),
        } },
    },
})

-- Pure helpers for the tests and the raid page pointer.
ui.GroupFramesOptions = { shared = shared, healthSize = healthSize, sampleInd = sampleInd,
    checkSpell = checkSpell }

ui.RegisterCallback("SuiteReady", function() ui.NormalizeModule(ID) end, "GroupFramesOptionsReady")
