local _, ui = ...
local art = "Interface\\AddOns\\ForeverUI\\Art\\"
local atlas = art .. "Micro-Color"

-- Cells are column-major, with six rows of four-state icons in the source atlas. Micro-Color.blp holds the
-- WoW Forever bronze icons (uimicromenuc602x) in these cells; the Store cart (60-62) has no Forever version
-- and keeps its own icon on the Forever plate.
local icons = {
    Character = { 8, 9, 8 },
    Spellbook = { 48, 46, 45 },
    Talent = { 44, 42, 41 },
    Achievement = { 3, 1, 0 },
    QuestLog = { 36, 34, 33 },
    Socials = { 29, 23, 22 },
    PVP = { 8, 9, 8 },
    LFD = { 21, 19, 18 },
    EncounterJournal = { 7, 5, 4 },
    Store = { 60, 61, 62 },
    Collections = { 12, 11, 10 },
    MainMenu = { 40, 39, 37 },
    Help = { 17, 15, 14 },
}
local states = { "Normal", "Pushed", "Disabled" }
local hovers = {}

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
local skins, stockSizes, stockInsets, stockPoints = {}, {}, {}, {}
-- The bronze plate (cell 8) is opaque from pixel 3 to 60 of its 64 px cell; drawn 27 px wide that is 24.47 px seen.
local PLATE_SEEN = 27 * 58 / 64
-- Classic row: offset from the centre between the page number and the bags, in screen pixels (+x right, +y up).
local NUDGE_X, NUDGE_Y = -2, -1
local nudge = {} -- base: the first button's y before the nudge; y: the y the nudge put there
-- One screen pixel in UIParent-at-scale-1 units (768 units = screen height).
local function screenPixel()
    local resolution = GetCVar and GetCVar("gxResolution")
    local height = type(resolution) == "string" and tonumber(resolution:match("%d+x(%d+)"))
    if not height or height <= 0 then return 1 end
    return 768 / height
end

-- Fixed look (user's request 2026-12-07: the size and spacing sliders are gone): 110 % buttons, plates touching
-- in Classic, 4 px between buttons in Retail.
local SCALE, GAP_CLASSIC, SPACING_RETAIL = 1.1, 0, 4

-- Button size: the micro menu's scale in Edit Mode (editLayout.CharacterMicroButton.scale, all buttons together).
local function scaleConfig()
    local settings = ui.Settings()
    if type(settings.editLayout) ~= "table" then settings.editLayout = {} end
    local layout = settings.editLayout
    if type(layout.CharacterMicroButton) ~= "table" then layout.CharacterMicroButton = {} end
    return layout.CharacterMicroButton
end

ui.MicroMenu = {
    SCALE = SCALE,
    ApplyScale = function()
        if InCombatLockdown() then return end
        scaleConfig().scale = SCALE
        if ui.EditMode and ui.EditMode.SetScale and ui.EditMode.SetScale("CharacterMicroButton", SCALE) then
            if ui.MicroMenu.Centre then ui.MicroMenu.Centre() end
        end
    end,
    ApplyLayout = function() if ui.MicroMenu.layout then ui.MicroMenu.layout() end end,
    ApplyColors = function()
        local value = ui.Settings().microHoverColor
        if type(value) ~= "table" then value = { 1, 0.84, 0.65 } end
        for _, hover in ipairs(hovers) do hover:SetVertexColor(value[1], value[2], value[3]) end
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

-- Buttons without a flat DragonUI icon (Store, Adventure Guide) keep their colour icon in Retail, but
-- desaturated and without the plate, so they sit with the flat ones.
local function flatCell(texture, button, cell)
    local x = 1 + math.floor(cell / 6) * 66
    local y = 1 + (cell % 6) * 84
    texture:SetTexture(atlas)
    texture:SetTexCoord(x / 1024, (x + 64) / 1024, y / 512, (y + 82) / 512)
    -- Slightly larger than the flat icons and lifted, so the row lines up with them.
    texture:ClearAllPoints()
    texture:SetPoint("BOTTOM", button, "BOTTOM", 0, 2)
    texture:SetSize(29, 35)
    texture:SetDesaturated(1)
    texture:SetVertexColor(0.92, 0.92, 0.92)
end

local function setCell(texture, button, cell)
    local x = 1 + math.floor(cell / 6) * 66
    local y = 1 + (cell % 6) * 84
    texture:SetTexture(atlas)
    texture:SetTexCoord(x / 1024, (x + 64) / 1024, y / 512, (y + 82) / 512)
    texture:ClearAllPoints()
    texture:SetPoint("BOTTOM", button, "BOTTOM", 0, 2)
    texture:SetSize(27, 35)
    texture:SetDesaturated(nil)
    texture:SetVertexColor(1, 1, 1)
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
    local hoverColor = type(settings.microHoverColor) == "table" and settings.microHoverColor or { 1, 0.84, 0.65 }
    -- Buttons the client patch adds (Store, Collections) may appear after login and get their textures
    -- re-set by the client later: they are skinned when found and their texture setters are hooked.
    local late = { Store = true, Collections = true }
    local function findButton(name)
        return _G[name .. "MicroButton"] or (name == "Collections" and _G.CollectionMicroButton)
    end
    local function skinButton(name, cells)
        local button = findButton(name)
        if button and not skins[name] then
            local plate = button:CreateTexture(nil, "BACKGROUND")
            setCell(plate, button, 8)
            local edge = button:CreateTexture(nil, "OVERLAY")
            ui.ApplySlotEdge(edge)
            edge:SetAllPoints(plate)
            local hover = button:CreateTexture(nil, "HIGHLIGHT")
            ui.ApplySlotEdge(hover)
            hover:SetAllPoints(plate)
            hover:SetVertexColor(hoverColor[1], hoverColor[2], hoverColor[3])
            hovers[#hovers + 1] = hover
            skins[name] = { plate = plate, edge = edge, hover = hover, button = button, cells = cells }
            freeMouse(button)
            button:SetHighlightTexture(hover)
            hover:SetBlendMode("ADD")
            for i, state in ipairs(states) do
                local setter, getter = "Set" .. state .. "Texture", "Get" .. state .. "Texture"
                local cell = cells[i]
                button[setter](button, atlas)
                local texture = button[getter](button)
                setCell(texture, button, cell)
                if late[name] then
                    -- Nozdor assigns the stock store textures on a delayed client update.
                    hooksecurefunc(button, setter, function(self)
                        local current = self[getter](self)
                        if not current then return end
                        local retail = skins[name] and skins[name].retail
                        if retail then
                            setRetailCell(current, retail[({ "up", "down", "disabled" })[i]], retail)
                        elseif skins[name] and skins[name].flat then
                            flatCell(current, self, cell)
                        else
                            setCell(current, self, cell)
                        end
                    end)
                end
            end
            return true
        end
    end
    for name, cells in pairs(icons) do skinButton(name, cells) end
    -- Late buttons: looked for once a second during the first 30 s after login.
    local watch, waited, total = CreateFrame("Frame"), 0, 0
    watch:SetScript("OnUpdate", function(self, elapsed)
        waited, total = waited + elapsed, total + elapsed
        if waited < 1 then return end
        waited = 0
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
    -- Classic, with no position saved in Edit Mode: the row (with the client's extra buttons it is wider than the
    -- stock point allows for) is centred between the page number of the main bar and the bag buttons. Only the
    -- horizontal offset of the first button changes; the stock point itself is kept for Edit Mode's reset.
    local function centreRow()
        local first = CharacterMicroButton
        local layout = ui.Settings().editLayout
        local saved = type(layout) == "table" and layout.CharacterMicroButton
        if not first or (type(saved) == "table" and saved.position) then return end
        local leftEdge = MainMenuBarPageNumber or ActionBarUpButton
        local rightEdge = CharacterBag3Slot or MainMenuBarBackpackButton
        if not (leftEdge and rightEdge and leftEdge:GetRight() and rightEdge:GetLeft()) then return end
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
        -- The user's correction (2026-12-07): two screen pixels left of the centre and one pixel down.
        local pixel = screenPixel()
        -- The bar is narrowed by the hidden page arrows (StockPanels.lua, 2026-12-07): the bags moved left by their
        -- width, so the space starts that much further left too (the arrows themselves did not move).
        local cut = ui.ActionBars and ui.ActionBars.PagerCut and ui.ActionBars.PagerCut() or 0
        local leftPx = px(leftEdge, leftEdge:GetRight())
        if cut > 0 and MainMenuBar then leftPx = leftPx - cut * MainMenuBar:GetEffectiveScale() end
        local space = (leftPx + px(rightEdge, rightEdge:GetLeft())) / 2
            + NUDGE_X * pixel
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
    ui.MicroMenu.recentre = recentre
    local function centreLater()
        if ui.MicroMenu.centring or (ui.EditMode and ui.EditMode.IsDragging and ui.EditMode.IsDragging()) then return end
        recentre:SetScript("OnUpdate", function(self)
            self:SetScript("OnUpdate", nil)
            if InCombatLockdown() then
                self:RegisterEvent("PLAYER_REGEN_ENABLED")
                return
            end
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
    ui.MicroMenu.layout = function()
        if InCombatLockdown() then return end
        local retail = ui.Settings().barLayout == "retail"
        for name, skin in pairs(skins) do
            local button = skin.button
            local cells = retailNames[name] and retailCells[retailNames[name]]
            local flat = retail and cells
            local desaturated = retail and not cells
            skin.flat = desaturated
            skin.retail = flat and cells or nil
            -- Flat icons carry their own plate; the colour-only buttons get the bronze plate, desaturated.
            -- The WoW Forever plate (cell 8) has its own bronze rim, so the action-slot edge stays hidden.
            skin.plate:SetAlpha(flat and 0 or 1)
            skin.edge:SetAlpha(0)
            if not stockSizes[button] then stockSizes[button] = { button:GetSize() } end
            -- The stock buttons are 58 px tall with the top 18 px outside the hit area; a resized button
            -- must be clickable over its whole face.
            if not stockInsets[button] then stockInsets[button] = { button:GetHitRectInsets() } end
            -- Retail spacing: every button chained to another micro button sits exactly `spacing` px away from it
            -- (the stock chain overlaps the buttons, so the stock offset is replaced, not added to).
            if not stockPoints[button] then
                stockPoints[button] = {}
                for point = 1, button:GetNumPoints() do stockPoints[button][point] = { button:GetPoint(point) } end
            end
            local spacing = retail and SPACING_RETAIL or 0
            -- Classic: the gap is measured between the visible bronze plates (27 px wide, centred, with
            -- transparent edges in the atlas), not between the button frames.
            local classicGap = not retail and GAP_CLASSIC or nil
            -- Only buttons chained to another micro button are re-anchored: the first one belongs to Edit Mode,
            -- and putting back the point seen at login would undo a reset or a move made there.
            local chained = false
            for _, saved in ipairs(stockPoints[button]) do
                local relative = saved[2]
                local relativeName = relative and relative.GetName and relative:GetName()
                if relativeName and relativeName:find("MicroButton$") then chained = true end
            end
            if chained then button:ClearAllPoints() end
            for _, saved in ipairs(chained and stockPoints[button] or {}) do
                local point, relative, relativePoint, x, y = unpack(saved, 1, 5)
                local name = relative and relative.GetName and relative:GetName()
                if classicGap and name and name:find("MicroButton$") and point and relativePoint then
                    local own = stockSizes[button][1] or (button:GetSize()) or 28
                    local other = stockSizes[relative] and stockSizes[relative][1] or (relative:GetSize()) or 28
                    local offset = classicGap - (own + other) / 2 + PLATE_SEEN
                    if point:find("LEFT") and relativePoint:find("RIGHT") then
                        x = offset
                    elseif point:find("RIGHT") and relativePoint:find("LEFT") then
                        x = -offset
                    end
                elseif spacing ~= 0 and name and name:find("MicroButton$") and point and relativePoint then
                    if point:find("LEFT") and relativePoint:find("RIGHT") then
                        x = spacing
                    elseif point:find("RIGHT") and relativePoint:find("LEFT") then
                        x = -spacing
                    end
                end
                button:SetPoint(point, relative, relativePoint, x, y)
            end
            if retail then
                button:SetHitRectInsets(0, 0, 0, 0)
            else
                button:SetHitRectInsets(unpack(stockInsets[button], 1, 4))
            end
            button:EnableMouse(true)
            if flat then
                button:SetSize(24, 32)
                local faces = { { "GetNormalTexture", cells.up }, { "GetPushedTexture", cells.down },
                    { "GetDisabledTexture", cells.disabled } }
                for _, face in ipairs(faces) do
                    local texture = button[face[1]](button)
                    if texture then setRetailCell(texture, face[2], cells) end
                end
                setRetailCell(skin.hover, cells.mouseover, cells)
                skin.hover:SetBlendMode("ADD")
                skin.hover:SetVertexColor(1, 1, 1)
            elseif desaturated then
                button:SetSize(24, 32)
                flatCell(skin.plate, button, 8)
                for i, state in ipairs(states) do
                    local texture = button["Get" .. state .. "Texture"](button)
                    if texture and skin.cells[i] then flatCell(texture, button, skin.cells[i]) end
                end
                -- The mouse-over glow reuses the normal icon.
                local x = 1 + math.floor(skin.cells[1] / 6) * 66
                local y = 1 + (skin.cells[1] % 6) * 84
                skin.hover:SetTexture(atlas)
                skin.hover:SetTexCoord(x / 1024, (x + 64) / 1024, y / 512, (y + 82) / 512)
                skin.hover:ClearAllPoints()
                skin.hover:SetPoint("BOTTOM", button, "BOTTOM", 0, 2)
                skin.hover:SetSize(29, 35)
                skin.hover:SetBlendMode("ADD")
                skin.hover:SetVertexColor(1, 1, 1)
            else
                button:SetSize(unpack(stockSizes[button], 1, 2))
                setCell(skin.plate, button, 8)
                for i, state in ipairs(states) do
                    local texture = button["Get" .. state .. "Texture"](button)
                    if texture and skin.cells[i] then setCell(texture, button, skin.cells[i]) end
                end
                ui.ApplySlotEdge(skin.hover)
                skin.hover:ClearAllPoints()
                skin.hover:SetAllPoints(skin.plate)
                ui.MicroMenu.ApplyColors()
            end
        end
        if MicroButtonPortrait then MicroButtonPortrait:SetAlpha(retail and 0 or 1) end
        if ui.MicroMenu.emblem then ui.MicroMenu.emblem:SetAlpha(retail and 0 or 1) end
        if not retail then centreRow() end
        microBack()
    end
    if MicroButtonPortrait then
        MicroButtonPortrait:ClearAllPoints()
        MicroButtonPortrait:SetPoint("BOTTOM", CharacterMicroButton, "BOTTOM", 0, 7)
        MicroButtonPortrait:SetSize(18, 25)
    end
    if PVPMicroButtonTexture then
        PVPMicroButtonTexture:SetAlpha(0)
        -- Above the button faces: the Forever plate is opaque and shares the ARTWORK layer with them.
        local emblem = PVPMicroButton:CreateTexture(nil, "OVERLAY")
        local left = UnitFactionGroup("player") == "Horde" and 118 or 0
        emblem:SetTexture(art .. "Micro-PvP")
        emblem:SetTexCoord(left / 256, (left + 118) / 256, 0, 151 / 256)
        emblem:SetPoint("BOTTOM", PVPMicroButton, "BOTTOM", 0, 2)
        emblem:SetSize(27, 35)
        ui.MicroMenu.emblem = emblem
    end
    ui.MicroMenu.layout()
    -- Size and spacing are fixed (no sliders any more): the old keys go, the size is put back on every login.
    settings.microScale105, settings.microScale110 = nil, nil
    settings.microGapClassic, settings.microSpacing = nil, nil
    ui.MicroMenu.ApplyScale()
end)
