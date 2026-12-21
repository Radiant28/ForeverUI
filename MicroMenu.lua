local _, ui = ...
local art = "Interface\\AddOns\\ForeverUI\\Art\\"
local atlas = art .. "Micro-Color"

-- WoW Forever UIAtlas_06_extras. Each column holds six 64x82 cells in a 1024x512 sheet.
-- Normal, pushed, disabled and hover. Nozdor exposes Help and Store together with
-- the game menu: keep the question mark for Help, the W for the menu and the cart for Store.
local c60, base = art .. "Micro-C60", art .. "Micro-Base"
local icons = {
    Character = {}, Spellbook = { 50, 48, 47, 49 }, Talent = { 46, 44, 43, 45 },
    Achievement = { 3, 1, 0, 2, sheet = base }, QuestLog = { 38, 36, 35, 37 },
    Socials = { 25, 19, 18, 24 }, PVP = {}, LFD = { 17, 15, 14, 16 },
    EncounterJournal = { 3, 1, 0, 2 }, Collections = { 9, 7, 6, 8 },
    Store = { 60, 61, 62, 63, sheet = atlas }, MainMenu = { 42, 40, 39, 41 },
    Help = { 13, 11, 10, 12 },
}
local order = { "Character", "Spellbook", "Talent", "Achievement", "QuestLog", "Socials", "PVP", "LFD",
    "EncounterJournal", "Collections", "Store", "MainMenu", "Help" }
local states = { "Normal", "Pushed", "Disabled" }
local WIDTH, HEIGHT, PADDING = 32, 46, -5
local guildCells = { 23, 21, 20, 22 }
-- Tabard colors keyed by the background and emblem indices in the client's file names.
-- Values from the local WoW Forever 1.2 TabardColors palette.
local backgrounds = {
    [0] = { 0.963, 0.125, 0.507 }, { 0.776, 0, 0.343 }, { 0.58, 0, 0.145 }, { 0.982, 0.418, 0.104 },
    { 0.819, 0.264, 0 }, { 0.625, 0.067, 0 }, { 0.996, 0.676, 0.09 }, { 0.905, 0.499, 0 },
    { 0.709, 0.303, 0 }, { 0.998, 0.951, 0.077 }, { 0.915, 0.751, 0 }, { 0.719, 0.555, 0 },
    { 0.991, 0.987, 0.078 }, { 0.81, 0.818, 0 }, { 0.614, 0.621, 0 }, { 0.93, 0.936, 0.094 },
    { 0.732, 0.733, 0.012 }, { 0.535, 0.536, 0 }, { 0.684, 0.911, 0.106 }, { 0.505, 0.699, 0.012 },
    { 0.308, 0.503, 0 }, { 0.118, 0.925, 0.415 }, { 0.016, 0.705, 0.267 }, { 0, 0.508, 0.071 },
    { 0.118, 0.921, 0.744 }, { 0.016, 0.703, 0.55 }, { 0, 0.507, 0.354 }, { 0.129, 0.786, 0.934 },
    { 0.019, 0.576, 0.708 }, { 0, 0.381, 0.512 }, { 0.307, 0.579, 0.883 }, { 0.165, 0.396, 0.656 },
    { 0, 0.2, 0.459 }, { 0.898, 0.379, 0.982 }, { 0.676, 0.232, 0.791 }, { 0.48, 0.036, 0.595 },
    { 0.98, 0.115, 0.954 }, { 0.776, 0, 0.736 }, { 0.58, 0, 0.54 }, { 0.983, 0.121, 0.755 },
    { 0.775, 0, 0.539 }, { 0.58, 0, 0.343 }, { 0.751, 0.502, 0.189 }, { 0.523, 0.324, 0.073 },
    { 0.326, 0.127, 0 }, { 0.378, 0.388, 0.341 }, { 0.477, 0.491, 0.447 }, { 0.69, 0.713, 0.645 },
    { 0.826, 0.848, 0.782 }, { 0.984, 0.985, 0.958 }, { 0.993, 0.637, 0.74 },
}
local emblems = {
    [0] = { 0.701, 0, 0.32 }, { 0.689, 0.162, 0 }, { 0.61, 0.355, 0 }, { 0.699, 0.512, 0 },
    { 0.684, 0.631, 0 }, { 0.616, 0.681, 0 }, { 0.484, 0.731, 0 }, { 0, 0.708, 0.126 },
    { 0, 0.753, 0.54 }, { 0, 0.624, 0.746 }, { 0.06, 0.352, 0.615 }, { 0.52, 0.061, 0.633 },
    { 0.646, 0.062, 0.618 }, { 0.62, 0.347, 0.075 }, { 1, 0.999, 0.954 }, { 0.375, 0.423, 0.383 },
    { 0.902, 0.912, 0.464 },
}

-- Retail look: DragonUI's flat micro menu icons (MIT, see Art/CREDITS.md), cells of a 256 x 512 sheet as
-- left, right, top, bottom pixels.
local retailSheet = art .. "ActionBar\\Retail-Micro"
local retailCells = {
    achievement = { up = {161, 199, 109, 161}, down = {161, 199, 55, 107}, mouseover = {201, 239, 55, 107}, disabled = {201, 239, 109, 161} },
    character = { up = {1, 39, 325, 377}, down = {121, 159, 163, 215}, mouseover = {81, 119, 217, 269}, disabled = {1, 39, 217, 269} },
    collections = { up = {41, 79, 163, 215}, down = {1, 39, 379, 431}, mouseover = {1, 39, 433, 485}, disabled = {121, 159, 1, 53} },
    help = { up = {201, 239, 217, 269}, down = {121, 159, 217, 269}, mouseover = {161, 199, 217, 269}, disabled = {41, 79, 217, 269} },
    lfd = { up = {1, 39, 163, 215}, down = {81, 119, 109, 161}, mouseover = {41, 79, 109, 161}, disabled = {41, 79, 271, 323} },
    mainmenu = { up = {1, 39, 109, 161}, down = {161, 199, 271, 323}, mouseover = {121, 159, 325, 377}, disabled = {41, 79, 325, 377} },
    pvp = { up = {1, 39, 271, 323}, down = {201, 239, 163, 215}, mouseover = {161, 199, 163, 215}, disabled = {81, 119, 163, 215} },
    questlog = { up = {201, 239, 271, 323}, down = {121, 159, 271, 323}, mouseover = {41, 79, 433, 485}, disabled = {41, 79, 379, 431} },
    socials = { up = {41, 79, 55, 107}, down = {1, 39, 1, 53}, mouseover = {41, 79, 1, 53}, disabled = {201, 239, 1, 53} },
    spellbook = { up = {121, 159, 55, 107}, down = {81, 119, 433, 485}, mouseover = {189, 227, 433, 485}, disabled = {1, 39, 55, 107} },
    talent = { up = {161, 199, 1, 53}, down = {81, 119, 271, 323}, mouseover = {81, 119, 1, 53}, disabled = {81, 119, 55, 107} },
}
-- DragonUI has no Store or Adventure Guide icon: Retail-MicroExtra.tga (256 x 128) holds both in its style, built
-- from the colour cart and skull book of Micro-Color on the DragonUI plate, toned like its four states.
local retailExtra = art .. "ActionBar\\Retail-MicroExtra"
local function extraCells(row)
    local top, bottom = 1 + row * 54, 53 + row * 54
    return { sheet = retailExtra, height = 128, up = { 1, 39, top, bottom }, mouseover = { 41, 79, top, bottom },
        down = { 81, 119, top, bottom }, disabled = { 121, 159, top, bottom } }
end
retailCells.store = extraCells(0)
retailCells.adventure = extraCells(1)
local retailNames = { Character = "character", Spellbook = "spellbook", Talent = "talent", Achievement = "achievement",
    QuestLog = "questlog", Socials = "socials", PVP = "pvp", LFD = "lfd", MainMenu = "mainmenu", Help = "help",
    Collections = "collections", Store = "store", EncounterJournal = "adventure" }
local skins, stockPoints = {}, {}
local refreshStates, refreshGuild
-- Only the stock strip needs the horizontal correction, in screen pixels.
local STOCK_NUDGE_X, NUDGE_Y = -2, -1
local nudge = {} -- base: the first button's y before the nudge; y: the y the nudge put there
-- One screen pixel in UIParent-at-scale-1 units (768 units = screen height).
local function screenPixel()
    local resolution = GetCVar and GetCVar("gxResolution")
    local height = type(resolution) == "string" and tonumber(resolution:match("%d+x(%d+)"))
    if not height or height <= 0 then return 1 end
    return 768 / height
end

local SPACING_RETAIL = 4
local function foreverClassic()
    return ui.ActionBars and ui.ActionBars.ForeverClassicEnabled and ui.ActionBars.ForeverClassicEnabled()
end

local function visibleWidth()
    local count = 0
    for _, skin in pairs(skins) do if skin.button:IsShown() then count = count + 1 end end
    return count > 0 and count * (WIDTH + PADDING) - PADDING or 0
end

local function classicSpace()
    local forever = foreverClassic()
    local leftEdge = MainMenuBarPageNumber or ActionBarUpButton
    local useActions = forever or (ui.ActionBars and ui.ActionBars.pagerLeft)
    if useActions then leftEdge = ActionButton12 end
    local rightEdge = CharacterBag3Slot or MainMenuBarBackpackButton
    if not (leftEdge and rightEdge and leftEdge:GetRight() and rightEdge:GetLeft()) then return end
    local left = leftEdge:GetRight() * leftEdge:GetEffectiveScale()
    local right = rightEdge:GetLeft() * rightEdge:GetEffectiveScale()
    local cut = ui.ActionBars and ui.ActionBars.PagerCut and ui.ActionBars.PagerCut() or 0
    if not useActions and cut > 0 and MainMenuBar then left = left - cut * MainMenuBar:GetEffectiveScale() end
    if not forever and KeyRingButton and KeyRingButton:IsShown() and KeyRingButton:GetLeft() then
        local key = KeyRingButton:GetLeft() * KeyRingButton:GetEffectiveScale()
        if key > left then right = math.min(right, key) end
    end
    if right > left then return left, right end
end

local function layoutScale()
    local settings = ui.Settings()
    if settings.barLayout == "retail" then return 1.1 end
    local config = settings.editLayout and settings.editLayout.CharacterMicroButton
    if foreverClassic() or not CharacterMicroButton or (config and config.position) then return 1 end
    local left, right = classicSpace()
    if not left then return 1 end
    -- Only the stock strip has a fixed amount of room.
    local width = visibleWidth()
    local room = (right - left - 4 * screenPixel()) / CharacterMicroButton:GetParent():GetEffectiveScale()
    return math.max(0.4, math.min(1, room / (width + 16)))
end
local function scaleConfig()
    local settings = ui.Settings()
    if type(settings.editLayout) ~= "table" then settings.editLayout = {} end
    local layout = settings.editLayout
    if type(layout.CharacterMicroButton) ~= "table" then layout.CharacterMicroButton = {} end
    return layout.CharacterMicroButton
end

ui.MicroMenu = {
    SCALE = 1,
    -- Native row plus both eight-unit bevels, in bar units.
    ClassicWidth = function()
        if not (MainMenuBar and CharacterMicroButton and ui.MicroMenu.layout) then return end
        local width = visibleWidth()
        if width == 0 then return end
        local scale = CharacterMicroButton:GetParent():GetEffectiveScale()
        return (width + 16) * scale / MainMenuBar:GetEffectiveScale()
    end,
    ApplyScale = function()
        if InCombatLockdown() then return end
        local value = layoutScale()
        ui.MicroMenu.SCALE = value
        local entry = ui.EditMode and ui.EditMode.Entry and ui.EditMode.Entry("CharacterMicroButton")
        if entry then entry.fixedScale = value end
        scaleConfig().scale = value
        if ui.EditMode and ui.EditMode.SetScale then ui.EditMode.SetScale("CharacterMicroButton", value) end
        for _, skin in pairs(skins) do
            if skin.button:GetScale() ~= value then skin.button:SetScale(value) end
        end
    end,
    ApplyLayout = function() if ui.MicroMenu.layout then ui.MicroMenu.layout() end end,
    ApplyColors = function()
        if refreshStates then refreshStates() end
    end,
}

local function setRetailCell(texture, cell, cells)
    local height = cells and cells.height or 512
    texture:SetTexture(cells and cells.sheet or retailSheet)
    texture:SetDesaturated(nil)
    texture:SetVertexColor(1, 1, 1)
    texture:SetTexCoord(cell[1] / 256, cell[2] / 256, cell[3] / height, cell[4] / height)
    texture:ClearAllPoints()
    texture:SetAllPoints(texture:GetParent())
end

local function cell(texture, button, sheet, index)
    local x, y = 1 + math.floor(index / 6) * 66, 1 + (index % 6) * 84
    texture:SetTexture(sheet)
    texture:SetTexCoord(x / 1024, (x + 64) / 1024, y / 512, (y + 82) / 512)
    texture:ClearAllPoints()
    texture:SetAllPoints(button)
    texture:SetDesaturated(nil)
    texture:SetVertexColor(1, 1, 1)
end

local retailStates = { "up", "down", "disabled" }
-- The faction sheet has one crest per side. Use native button textures so the
-- crest dims and moves with the other icons instead of floating over the rim.
local function factionFace(t, b, state)
    local left = UnitFactionGroup("player") == "Horde" and 118 or 0
    t:SetTexture(art .. "Micro-PvP")
    t:SetTexCoord(left / 256, (left + 118) / 256, 0, 151 / 256)
    t:ClearAllPoints()
    t:SetSize(WIDTH, HEIGHT)
    local offset = state == 2 and 1 or 0
    t:SetPoint("CENTER", b, "CENTER", offset, -offset)
    t:SetDesaturated(state == 3)
    local shade = state == 2 and 0.75 or 1
    t:SetVertexColor(shade, shade, shade)
    t:SetAlpha(1)
end
local function face(skin, i)
    local b = skin.button
    local t = b["Get" .. states[i] .. "Texture"](b)
    if not t then return end
    local cells = skin.cells
    if skin.retail then
        t:SetAlpha(1)
        setRetailCell(t, skin.retail[retailStates[i]], skin.retail)
    elseif cells == icons.PVP then
        factionFace(t, b, i)
    elseif cells[i] then
        t:SetAlpha(1)
        cell(t, b, cells.sheet or c60, cells[i])
        if skin.tint then t:SetVertexColor(unpack(skin.tint)) end
    else
        t:SetAlpha(0)
    end
end

local function updateState(skin)
    if skin.retail then return end
    local b, hover = skin.button, skin.hover
    local pressed = b:GetButtonState() == "PUSHED"
    local cells = skin.cells
    if skin.pressed ~= pressed then
        skin.pressed = pressed
        cell(skin.plate, b, c60, pressed and 4 or 5)
        if cells == icons.PVP then
            factionFace(hover, b, pressed and 2 or 1)
            hover:SetBlendMode("ADD")
            hover:SetAlpha(0.4)
        elseif cells[4] then
            cell(hover, b, cells.sheet or c60, pressed and cells[2] or cells[4])
            hover:SetBlendMode(pressed and "ADD" or "BLEND")
            hover:SetAlpha(pressed and 0.5 or 1)
        else
            cell(hover, b, c60, 4)
            hover:SetBlendMode("ADD")
            hover:SetAlpha(0.4)
        end
        if skin.pressedShadow then skin.pressedShadow:SetAlpha(pressed and 1 or 0) end
        if skin.badges then
            for _, t in ipairs(skin.badges) do
                t:ClearAllPoints()
                t:SetPoint("CENTER", b, "CENTER", pressed and 1 or 0, pressed and 1 or 2)
            end
        end
    end
    if skin.pressedShadow and MicroButtonPortrait then
        MicroButtonPortrait:SetTexCoord(0.2, 0.8, 0.0666, 0.9)
    end
    local tint = skin.tint or ui.Settings().microHoverColor
    if type(tint) == "table" then hover:SetVertexColor(tint[1], tint[2], tint[3])
    else hover:SetVertexColor(1, 1, 1) end
end

refreshStates = function()
    for _, skin in pairs(skins) do updateState(skin) end
end

refreshGuild = function()
    local skin = skins.Socials
    if not skin then return end
    local tint, motif, ink
    if not skin.retail and IsInGuild and IsInGuild() and GetGuildTabardFileNames then
        local bg, _, emblem = GetGuildTabardFileNames()
        local id, color = (emblem or ""):lower():match("emblem_(%d+)_(%d+)")
        motif, ink = tonumber(id), emblems[tonumber(color)]
        local background = (bg or ""):lower():match("background_(%d+)")
        if motif and motif < 196 and ink then tint = backgrounds[tonumber(background)] end
    end
    skin.tint, skin.cells = tint, tint and guildCells or icons.Socials
    for _, t in ipairs(skin.badges) do
        if tint then
            local x, y = (motif % 14) * 18, math.floor(motif / 14) * 18
            t:SetTexCoord((x+1)/256, (x+17)/256, (y+1)/256, (y+17)/256)
            t:SetVertexColor(unpack(ink))
            t:Show()
        else t:Hide() end
    end
    if not skin.retail then
        for i = 1, 3 do face(skin, i) end
        skin.pressed = nil
        updateState(skin)
    end
end

-- Dead zones: a mouse-enabled child frame over a button takes the hover from it. The latency bar frame of the main
-- menu button never needs the mouse (the button's own OnEnter shows the latency); other children are let through
-- only when they have no hover or click scripts of their own.
local freed = {}
local function blocksMouse(child)
    return child.IsMouseEnabled and child:IsMouseEnabled() and not freed[child]
end
local function freeMouse(button)
    local perf = _G.MainMenuBarPerformanceBarFrame
    if perf and blocksMouse(perf) and (button == _G.MainMenuMicroButton or perf:GetParent() == button) then
        perf:EnableMouse(false)
        freed[perf] = true
    end
    if not button.GetChildren then return end
    for _, child in ipairs({ button:GetChildren() }) do
        if blocksMouse(child) and not (child.GetObjectType and child:GetObjectType() == "Button")
            and not (child:GetScript("OnEnter") or child:GetScript("OnMouseDown") or child:GetScript("OnMouseUp")) then
            child:EnableMouse(false)
            freed[child] = true
        end
    end
end
ui.MicroMenu.freed = freed

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_LOGIN")
    local settings = ui.Settings()
    if settings.microEnabled == false then return end
    local late = { Store = true, Collections = true, EncounterJournal = true }
    local reflow
    local function findButton(name)
        return _G[name .. "MicroButton"] or (name == "Collections" and _G.CollectionMicroButton)
    end
    local function skinButton(name, cells)
        local button = findButton(name)
        if not button or skins[name] then return end
        local skin = { button = button, cells = cells, level = button:GetFrameLevel() - button:GetParent():GetFrameLevel() }
        skins[name] = skin
        skin.plate = button:CreateTexture(nil, "BACKGROUND")
        skin.hover = button:CreateTexture(nil, "HIGHLIGHT")
        freeMouse(button)
        button:SetHighlightTexture(skin.hover)
        if name == "Character" then
            skin.shadow = button:CreateTexture(nil, "BORDER")
            cell(skin.shadow, button, base, 36)
            skin.pressedShadow = button:CreateTexture(nil, "OVERLAY")
            cell(skin.pressedShadow, button, base, 35)
            skin.pressedShadow:ClearAllPoints()
            skin.pressedShadow:SetSize(WIDTH, HEIGHT)
            skin.pressedShadow:SetPoint("CENTER", button, "CENTER", 1, -4)
        elseif name == "Socials" then
            skin.badges = {}
            for _, layer in ipairs({ "OVERLAY", "HIGHLIGHT" }) do
                local badge = button:CreateTexture(nil, layer)
                badge:SetTexture(art .. "Micro-Guild")
                badge:SetSize(12, 14)
                badge:Hide()
                skin.badges[#skin.badges + 1] = badge
            end
        end
        for i, state in ipairs(states) do
            local setter = "Set" .. state .. "Texture"
            button[setter](button, c60)
            if late[name] then
                hooksecurefunc(button, setter, function() face(skin, i) end)
            end
        end
        local function changed() updateState(skin) end
        hooksecurefunc(button, "SetButtonState", changed)
        button:HookScript("OnMouseDown", changed)
        button:HookScript("OnMouseUp", changed)
        local function visibilityChanged()
            if reflow and not skin.retail then reflow() end
        end
        button:HookScript("OnShow", visibilityChanged)
        button:HookScript("OnHide", visibilityChanged)
        return true
    end
    for name, cells in pairs(icons) do skinButton(name, cells) end
    -- Late buttons: looked for once a second during the first 30 s after login.
    local watch, waited, total = CreateFrame("Frame"), 0, 0
    watch:SetScript("OnUpdate", function(self, elapsed)
        waited, total = waited + elapsed, total + elapsed
        if waited < 1 then return end
        waited = 0
        if InCombatLockdown() then total = 0; return end
        local added, missing = false, false
        for name in pairs(late) do
            if not skins[name] then
                if skinButton(name, icons[name]) then added = true else missing = true end
            end
        end
        if added and ui.MicroMenu.layout then ui.MicroMenu.layout() end
        if not missing or total > 30 then self:SetScript("OnUpdate", nil) end
    end)
    -- /fuimicro lists every micro button the client has: name, shown, alpha and the normal texture.
    SLASH_FUIMICRO1 = "/fuimicro"
    SlashCmdList.FUIMICRO = function()
        -- What is under the cursor now (hover a dead zone, then type the command), and mouse-enabled children.
        local focus = GetMouseFocus and GetMouseFocus()
        local focusParent = focus and focus.GetParent and focus:GetParent()
        DEFAULT_CHAT_FRAME:AddMessage(string.format("ForeverUI: mouse focus=%s parent=%s",
            tostring(focus and focus.GetName and focus:GetName() or focus),
            tostring(focusParent and focusParent.GetName and focusParent:GetName() or focusParent)))
        for _, skin in pairs(skins) do
            for _, child in ipairs({ skin.button:GetChildren() }) do
                DEFAULT_CHAT_FRAME:AddMessage(string.format("ForeverUI:   child of %s: %s mouse=%s freed=%s",
                    tostring(skin.button:GetName()), tostring(child:GetName() or child),
                    tostring(child:IsMouseEnabled()), tostring(freed[child] or false)))
            end
        end
        for key, value in pairs(_G) do
            if type(key) == "string" and key:find("MicroButton$") and type(value) == "table" and value.GetObjectType then
                local normal = value.GetNormalTexture and value:GetNormalTexture()
                local point, relative, relativePoint, x, y = value:GetPoint(1)
                local relativeName = relative and relative.GetName and relative:GetName()
                local stock = stockPoints[value] and stockPoints[value][1]
                DEFAULT_CHAT_FRAME:AddMessage(string.format(
                    "ForeverUI: %s shown=%s alpha=%.2f size=%dx%d scale=%.2f at=%s>%s:%s %.1f,%.1f stockX=%s tex=%s",
                    key, tostring(value:IsShown()), value:GetAlpha(), value:GetWidth(), value:GetHeight(),
                    value:GetScale(), tostring(point), tostring(relativeName), tostring(relativePoint), x or 0, y or 0,
                    tostring(stock and stock[4]), tostring(normal and normal:GetTexture())))
            end
        end
    end
    -- Refit the strip when the client adds or hides buttons. ApplyNarrow itself queues
    -- a centring pass, so never request another resize for the same width.
    local lastWidth
    local function centreRow()
        local first = CharacterMicroButton
        local layout = ui.Settings().editLayout
        local saved = type(layout) == "table" and layout.CharacterMicroButton
        if not first or (type(saved) == "table" and saved.position) then return end
        local forever = foreverClassic()
        local width = forever and ui.MicroMenu.ClassicWidth()
        if width and width ~= lastWidth then
            lastWidth = width
            ui.ActionBars.ApplyNarrow()
        end
        local leftPx, rightPx = classicSpace()
        if not leftPx then return end
        if math.abs(layoutScale() - ui.MicroMenu.SCALE) > 0.0001 then ui.MicroMenu.ApplyScale() end
        local function px(frame, value) return value * frame:GetEffectiveScale() end
        local rowLeft, rowRight
        for _, skin in pairs(skins) do
            local b = skin.button
            if b:IsShown() and b:GetLeft() then
                rowLeft = math.min(rowLeft or math.huge, px(b, b:GetLeft()))
                rowRight = math.max(rowRight or -math.huge, px(b, b:GetRight()))
            end
        end
        if not rowLeft then return end
        local pixel = screenPixel()
        local space = (leftPx + rightPx) / 2
        if not forever then space = space + STOCK_NUDGE_X * pixel end
        local scale = first:GetEffectiveScale()
        local shift = (space - (rowLeft + rowRight) / 2) / scale
        local point, relative, relativePoint, x, y = first:GetPoint(1)
        if not point then return end
        x, y = x or 0, y or 0
        -- The vertical nudge is kept from its base: a point the client puts back is a new base.
        local base = (nudge.y and math.abs(y - nudge.y) < 0.001) and nudge.base or y
        local wantY = base + NUDGE_Y * pixel / scale
        if math.abs(shift) < 0.05 and math.abs(wantY - y) < 0.001 then return end
        nudge.base, nudge.y = base, wantY
        ui.MicroMenu.centring = true
        first:ClearAllPoints()
        first:SetPoint(point, relative, relativePoint, x + shift, wantY)
        ui.MicroMenu.centring = false
    end
    -- The dark recess of the bar strip under the row is drawn on to the left when the row is wider than it
    -- (user's report 2026-12-07: the leftmost button stood on bare metal); StockPanels.lua draws it.
    local function microBack()
        if not (ui.ActionBars and ui.ActionBars.MicroBack) then return end
        local first, second
        for _, skin in pairs(skins) do
            local b = skin.button
            local left = b:IsShown() and b:GetLeft()
            if left then
                left = left * b:GetEffectiveScale()
                if not first or left < first[2] then
                    first, second = { b, left }, first
                elseif not second or left < second[2] then
                    second = { b, left }
                end
            end
        end
        ui.ActionBars.MicroBack(first and first[1], second and second[1])
    end
    ui.MicroMenu.MicroBack = microBack
    ui.MicroMenu.Centre = function()
        if InCombatLockdown() or (ui.EditMode and ui.EditMode.IsDragging and ui.EditMode.IsDragging()) then return end
        if ui.Settings().barLayout ~= "retail" then centreRow() end
        microBack()
    end
    -- The row is centred again a frame after anything moves or scales the first button: Edit Mode puts its saved
    -- scale on a frame later than this login handler (the stock offset of the first button grows with the scale),
    -- and the client puts the stock point back (MoveMicroButtons after a vehicle). In combat it waits for the end.
    local recentre = CreateFrame("Frame")
    local chainClassic, dirty, vehicle
    ui.MicroMenu.recentre = recentre
    local function centreLater()
        if ui.MicroMenu.centring or (ui.EditMode and ui.EditMode.IsDragging and ui.EditMode.IsDragging()) then return end
        recentre:SetScript("OnUpdate", function(self)
            self:SetScript("OnUpdate", nil)
            if InCombatLockdown() then
                self:RegisterEvent("PLAYER_REGEN_ENABLED")
                return
            end
            if vehicle then return end
            if dirty and ui.Settings().barLayout ~= "retail" then chainClassic() end
            dirty = false
            ui.MicroMenu.Centre()
        end)
    end
    ui.MicroMenu.CentreLater = centreLater
    recentre:SetScript("OnEvent", function(self, event)
        if event == "PLAYER_REGEN_ENABLED" then self:UnregisterEvent(event) end
        centreLater()
    end)
    recentre:RegisterEvent("PLAYER_ENTERING_WORLD")
    if CharacterMicroButton then
        hooksecurefunc(CharacterMicroButton, "SetPoint", centreLater)
        hooksecurefunc(CharacterMicroButton, "SetScale", centreLater)
    end
    if CharacterBag3Slot then hooksecurefunc(CharacterBag3Slot, "SetPoint", centreLater) end
    if KeyRingButton then
        KeyRingButton:HookScript("OnShow", centreLater)
        KeyRingButton:HookScript("OnHide", centreLater)
    end
    -- The client's anchors can change after a vehicle. Only the first button belongs
    -- to Edit Mode. Each subsequent visible button advances exactly 27 units.
    chainClassic = function()
        local previous
        for i, name in ipairs(order) do
            local skin = skins[name]
            local b = skin and skin.button
            if b and b:IsShown() then
                if previous then
                    b:ClearAllPoints()
                    b:SetPoint("LEFT", previous, "RIGHT", PADDING, 0)
                end
                b:SetFrameLevel(b:GetParent():GetFrameLevel() + i)
                previous = b
            end
        end
    end

    local function retailPoints(button)
        if button == CharacterMicroButton then return end
        local points = stockPoints[button]
        if #points == 0 then return end
        for _, p in ipairs(points) do
            local own, relative, other, x, y = unpack(p, 1, 5)
            local name = relative and relative.GetName and relative:GetName()
            if name and name:find("MicroButton$") and own and other then
                if own:find("LEFT") and other:find("RIGHT") then x = SPACING_RETAIL
                elseif own:find("RIGHT") and other:find("LEFT") then x = -SPACING_RETAIL end
            end
            button:SetPoint(own, relative, other, x, y)
        end
    end

    local latency, stockLatency = MainMenuBarPerformanceBar, nil
    local function placeLatency()
        if not latency or not MainMenuMicroButton then return end
        if ui.Settings().barLayout == "retail" then
            if not stockLatency then return end
            latency:SetTexture(stockLatency.texture)
            latency:ClearAllPoints()
            latency:SetSize(stockLatency.w, stockLatency.h)
            for _, point in ipairs(stockLatency.points) do latency:SetPoint(unpack(point, 1, 5)) end
            stockLatency = nil
            return
        end
        if not stockLatency then
            local w, h = latency:GetSize()
            stockLatency = { texture = latency:GetTexture(), w = w, h = h, points = {} }
            for i = 1, latency:GetNumPoints() do stockLatency.points[i] = { latency:GetPoint(i) } end
        end
        latency:SetTexture(art .. "Micro-Latency")
        latency:ClearAllPoints()
        latency:SetSize(19, 96 * screenPixel() / MainMenuMicroButton:GetEffectiveScale())
        latency:SetPoint("BOTTOM", MainMenuMicroButton, "BOTTOM", 0, 0)
    end

    ui.MicroMenu.layout = function()
        if InCombatLockdown() then
            if ui.RunOutOfCombat then ui.RunOutOfCombat("micro-layout", ui.MicroMenu.layout) end
            return
        end
        local retail = ui.Settings().barLayout == "retail"
        local scale = layoutScale()
        if ui.MicroMenu.SCALE ~= scale or scaleConfig().scale ~= scale then ui.MicroMenu.ApplyScale() end
        -- Break old chains before restoring the client order, which may differ from Classic.
        for _, skin in pairs(skins) do
            local b = skin.button
            if not stockPoints[b] then
                stockPoints[b] = {}
                for i = 1, b:GetNumPoints() do stockPoints[b][i] = { b:GetPoint(i) } end
            end
            if retail and b ~= CharacterMicroButton and #stockPoints[b] > 0 then b:ClearAllPoints() end
        end
        for name, skin in pairs(skins) do
            local b = skin.button
            skin.retail = retail and retailCells[retailNames[name]] or nil
            skin.pressed = nil
            skin.plate:SetAlpha(retail and 0 or 1)
            if skin.shadow then
                skin.shadow:SetAlpha(retail and 0 or 1)
                skin.pressedShadow:SetAlpha(0)
            end
            b:SetHitRectInsets(0, 0, 0, 0)
            b:EnableMouse(true)
            if b:GetScale() ~= scale then b:SetScale(scale) end
            if retail then
                b:SetSize(24, 32)
                b:SetFrameLevel(b:GetParent():GetFrameLevel() + skin.level)
                retailPoints(b)
                setRetailCell(skin.hover, skin.retail.mouseover, skin.retail)
                skin.hover:SetBlendMode("ADD")
                skin.hover:SetAlpha(1)
            else
                b:SetSize(WIDTH, HEIGHT)
            end
            for i = 1, 3 do face(skin, i) end
        end
        if MicroButtonPortrait then
            MicroButtonPortrait:SetAlpha(retail and 0 or 1)
            if not retail then
                MicroButtonPortrait:SetDrawLayer("ARTWORK")
                MicroButtonPortrait:ClearAllPoints()
                MicroButtonPortrait:SetPoint("CENTER", CharacterMicroButton, "CENTER", 0, 0)
                MicroButtonPortrait:SetSize(18, 26)
            end
        end
        placeLatency()
        refreshGuild()
        if not retail then
            chainClassic()
            refreshStates()
            centreRow()
        end
        microBack()
    end
    if PVPMicroButtonTexture then PVPMicroButtonTexture:SetAlpha(0) end
    if UpdateMicroButtons then hooksecurefunc("UpdateMicroButtons", refreshStates) end
    if MainMenuMicroButton then hooksecurefunc(MainMenuMicroButton, "SetScale", placeLatency) end
    for _, name in ipairs({ "MainMenuMicroButton_SetPushed", "MainMenuMicroButton_SetNormal" }) do
        if _G[name] then hooksecurefunc(name, placeLatency) end
    end
    reflow = function()
        if ui.Settings().barLayout == "retail" then return end
        dirty = true
        centreLater()
    end
    if VehicleMenuBar_MoveMicroButtons then
        hooksecurefunc("VehicleMenuBar_MoveMicroButtons", function(skin)
            vehicle = skin
            if not vehicle then reflow() end
        end)
    end
    events:RegisterEvent("PLAYER_GUILD_UPDATE")
    events:RegisterEvent("GUILDTABARD_UPDATE")
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    events:RegisterEvent("UI_SCALE_CHANGED")
    events:RegisterEvent("DISPLAY_SIZE_CHANGED")
    events:SetScript("OnEvent", function(self, event)
        if event == "PLAYER_ENTERING_WORLD" then reflow() end
        if event == "UI_SCALE_CHANGED" or event == "DISPLAY_SIZE_CHANGED" then centreLater() end
        if event == "PLAYER_GUILD_UPDATE" or event == "GUILDTABARD_UPDATE" or event == "PLAYER_ENTERING_WORLD" then
            refreshGuild()
            -- 3.3.5 can notify us before it has received the new guild tabard.
            local elapsed, checks = 0, 0
            self:SetScript("OnUpdate", function(frame, dt)
                elapsed = elapsed + dt
                if elapsed < 1 then return end
                elapsed, checks = 0, checks + 1
                refreshGuild()
                if checks >= 3 then frame:SetScript("OnUpdate", nil) end
            end)
        end
        if ui.Settings().barLayout ~= "retail" then placeLatency() end
    end)
    ui.MicroMenu.ApplyScale()
    ui.MicroMenu.layout()
    settings.microScale105, settings.microScale110 = nil, nil
    settings.microGapClassic, settings.microSpacing = nil, nil
end)
