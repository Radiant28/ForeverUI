local _, ui = ...
local art = "Interface\\AddOns\\ForeverUI\\Art\\"
-- Classic caps, chosen in Edit Mode (`barGryphonStyle`): the WoW Forever gryphon or wyvern from uiactionbarc60
-- (512 x 512, cells as left, right, top, bottom pixels of the left-hand cap; the right cap is the same cell
-- mirrored), by faction or fixed, or the earlier ForeverUI lions (ActionBar-EndCaps, 1024 px sheet).
local foreverCaps = art .. "Forever\\ActionBar-Caps"
-- The wyvern cell stops above the faint ground line under its feet (rows 284..290), and the cap is lowered a
-- little more (`drop`, UI px) so its feet sit on the bar like the gryphon's.
local classicCaps = {
    gryphon = { 7, 241, 3, 142 },
    wyvern = { 4, 220, 145, 284, drop = 2 },
}
local CAP_SCALE = 0.44
ui.GryphonStyles = { "faction", "gryphon", "wyvern", "lion" }
local function gryphonStyle()
    local style = ui.Settings().barGryphonStyle
    if style == "gryphon" or style == "wyvern" or style == "lion" then return style end
    return UnitFactionGroup("player") == "Horde" and "wyvern" or "gryphon"
end
local function setClassicCap(cap, mirrored)
    local style = gryphonStyle()
    if style == "lion" then
        cap:SetTexture(art .. "ActionBar-EndCaps")
        if mirrored then
            cap:SetTexCoord(482 / 1024, 960 / 1024, 0, 282 / 1024)
        else
            cap:SetTexCoord(0, 482 / 1024, 0, 282 / 1024)
        end
        cap:SetSize(104, 61)
        return 104, 61
    end
    local cell = classicCaps[style]
    local left, right = cell[1] / 512, cell[2] / 512
    if mirrored then left, right = right, left end
    cap:SetTexture(foreverCaps)
    cap:SetTexCoord(left, right, cell[3] / 512, cell[4] / 512)
    local width, height = (cell[2] - cell[1]) * CAP_SCALE, (cell[4] - cell[3]) * CAP_SCALE
    cap:SetSize(width, height)
    return width, height
end
-- The caps get their art at login (ui.ApplyGryphons): the saved style is not loaded while this file runs.
MainMenuBarLeftEndCap:SetVertexColor(1, 0.84, 0.65)
MainMenuBarRightEndCap:SetVertexColor(1, 0.84, 0.65)

local events = CreateFrame("Frame")
local tinted = { MainMenuBarLeftEndCap, MainMenuBarRightEndCap }
local slotEdges, progressBorders = {}, {}
local layoutWings -- winged slot backdrops of ActionButton1..12, defined at the end of the file
local applyBonusArt -- the bonus bar's own strip (shadowform, stances, forms), defined at the end of the file

-- The stock strip between the caps (MainMenuBarTexture0..3: slot recesses, page buttons, micro menu and bag
-- frames) keeps the plain Blizzard look: its texture, its coordinates, no tint. Coordinates are those of the
-- client's MainMenuBar.xml; the ones read at load win when the client still has the stock file there.
local STOCK_STRIP = "Interface\\MainMenuBar\\UI-MainMenuBar-Dwarf"
-- Backgrounds of the stance, pet and possess bars, hidden by the editor switch `barArtHidden` (see applyArt).
local SIDE_BAR_ART = { "ShapeshiftBarLeft", "ShapeshiftBarMiddle", "ShapeshiftBarRight",
    "SlidingActionBarTexture0", "SlidingActionBarTexture1", "PossessBackground1", "PossessBackground2" }
local stockStrip = {
    [0] = { 0, 1, 0.83203125, 1 }, { 0, 1, 0.58203125, 0.75 }, { 0, 1, 0.33203125, 0.5 }, { 0, 1, 0.08203125, 0.25 },
}
for i = 0, 3 do
    local texture = _G["MainMenuBarTexture" .. i]
    local path = texture and texture:GetTexture()
    if type(path) == "string" and path:gsub("/", "\\"):lower() == STOCK_STRIP:lower() then
        local ulx, uly, _, _, _, _, lrx, lry = texture:GetTexCoord()
        if ulx and lry then stockStrip[i] = { ulx, lrx, uly, lry } end
    end
end

local function artColor()
    local value = ui.Settings().barArtColor
    if type(value) ~= "table" then value = { 1, 0.84, 0.65 } end
    return value[1], value[2], value[3]
end

local function retailLayout()
    return ui.Settings().barLayout == "retail"
end

-- Retail look: Dragonflight gryphons (Alliance) or wyverns (Horde) hugging the main bar's button row instead
-- of the 1024 px stock art. The sheets and their cells come from DragonUI (MIT, see Art/CREDITS.md); the stock
-- look of each cap is remembered so the Classic layout can put it back.
local retailCaps = {
    Alliance = { art .. "ActionBar\\Retail-EndCaps-Alliance", { 1, 357, 209, 543 }, { 1, 357, 545, 879 } },
    Horde = { art .. "ActionBar\\Retail-EndCaps-Horde", { 1, 357, 1, 335 }, { 1, 357, 337, 671 } },
}
local stockCapPoints, stockCapLook
-- Each cap is stretched over its own holder frame, which Edit Mode moves (`ForeverStockUILeftGryphon`,
-- `ForeverStockUIRightGryphon`, registered in EditMode.lua). The holder sits in MainMenuBarArtFrame, so it hides
-- with the bar (vehicles) and follows its scale; the texture stays in the bar art. The holder takes the computed
-- spot below unless the player saved one for the current layout (EditMode.lua keeps one per layout).
ui.GryphonHolders = { "ForeverStockUILeftGryphon", "ForeverStockUIRightGryphon" }
local holders = {}
local function capConfig(index)
    local layout = ui.Settings().editLayout
    local config = type(layout) == "table" and layout[ui.GryphonHolders[index]]
    return type(config) == "table" and config or nil
end
local function capAlpha(index)
    local config = capConfig(index)
    local settings = ui.Settings()
    if settings.showGryphons == false or settings.barArtHidden == true or (config and config.hidden == true) then
        return 0
    end
    return 1
end
local function refreshCapAlpha()
    MainMenuBarLeftEndCap:SetAlpha(capAlpha(1))
    MainMenuBarRightEndCap:SetAlpha(capAlpha(2))
end
for index, name in ipairs(ui.GryphonHolders) do
    local holder = CreateFrame("Frame", name, MainMenuBarArtFrame or MainMenuBar)
    holder:SetSize(104.5, 98)
    -- Edit Mode's "Show" switch parks the holder under a hidden parent; the texture follows through its alpha.
    holder:SetScript("OnShow", refreshCapAlpha)
    holder:SetScript("OnHide", refreshCapAlpha)
    holders[index] = holder
end
-- Puts the holder on its default points, unless Edit Mode already holds it at a saved position.
-- The size is passed in, not read from the cap: once stretched over a scaled holder, the cap reports that size.
local function placeHolder(index, cap, width, height, place)
    local holder = holders[index]
    holder:SetSize(width, height)
    local config = capConfig(index)
    local saved = config and type(config.position) == "table"
    local point, relative = holder:GetPoint(1)
    if not (saved and point == "TOPRIGHT" and relative == UIParent) then
        holder:ClearAllPoints()
        place(holder)
        if saved and ui.RefreshEditLayout then ui.RefreshEditLayout() end
    end
    cap:ClearAllPoints()
    cap:SetAllPoints(holder)
end
local function placeGryphons()
    local caps = { MainMenuBarLeftEndCap, MainMenuBarRightEndCap }
    if not stockCapPoints then
        stockCapPoints, stockCapLook = {}, {}
        for index, cap in ipairs(caps) do
            stockCapPoints[index] = {}
            for point = 1, cap:GetNumPoints() do stockCapPoints[index][point] = { cap:GetPoint(point) } end
            stockCapLook[index] = { cap:GetTexture(), { cap:GetTexCoord() }, cap:GetWidth(), cap:GetHeight() }
        end
    end
    if retailLayout() and ActionButton1 then
        local layout = ui.Settings().editLayout
        local config = type(layout) == "table" and layout.MainMenuBar
        local count = type(config) == "table" and tonumber(config.count) or 12
        local rows = type(config) == "table" and tonumber(config.rows) or 1
        count = math.max(1, math.min(12, math.floor(count)))
        rows = math.max(1, math.min(count, math.floor(rows)))
        local last = _G["ActionButton" .. math.ceil(count / rows)] or ActionButton12
        local style = gryphonStyle()
        local retail = style == "gryphon" and retailCaps.Alliance or style == "wyvern" and retailCaps.Horde
            or retailCaps[UnitFactionGroup("player")] or retailCaps.Horde
        for index, cap in ipairs(caps) do
            local cell = retail[index + 1]
            cap:SetTexture(retail[1])
            cap:SetTexCoord(cell[1] / 512, cell[2] / 512, cell[3] / 1024, cell[4] / 1024)
            cap:SetVertexColor(1, 1, 1)
        end
        -- 24 px below the slot row. Retail's 9 and 6 px (measured from its larger slot rings) put the caps under
        -- the end slots here. The left art keeps ~3 px of transparent margin on its inner side, so it overlaps the
        -- first slot by 2 px; the right art has none, it overlaps the last slot by 3 px (set by eye in the game).
        placeHolder(1, MainMenuBarLeftEndCap, 104.5, 98, function(holder)
            holder:SetPoint("BOTTOMRIGHT", ActionButton1, "BOTTOMLEFT", 2, -24)
        end)
        placeHolder(2, MainMenuBarRightEndCap, 104.5, 98, function(holder)
            holder:SetPoint("BOTTOMLEFT", last, "BOTTOMRIGHT", -3, -24)
        end)
    else
        for index, cap in ipairs(caps) do
            -- The faction is known by now (it may not be when the file loads).
            local width, height = setClassicCap(cap, index == 2)
            local cell = classicCaps[gryphonStyle()]
            local drop = cell and cell.drop or 0
            placeHolder(index, cap, width, height, function(holder)
                for _, point in ipairs(stockCapPoints[index]) do
                    local p, relative, relativePoint, x, y = unpack(point, 1, 5)
                    holder:SetPoint(p, relative, relativePoint, x, (y or 0) - drop)
                end
            end)
        end
    end
end

function ui.ApplyGryphons()
    refreshCapAlpha()
    placeGryphons()
    -- Edit Mode calls this after it lays out the main bar grid: the slot backdrops follow the buttons.
    if layoutWings then layoutWings() end
end

-- Shared helpers: remember how a texture region looked so the Classic layout can restore it.
local function regionState(region)
    local state = { points = {}, texture = region:GetTexture(), coords = { region:GetTexCoord() },
        layer = { region:GetDrawLayer() }, alpha = region:GetAlpha() }
    for point = 1, region:GetNumPoints() do state.points[point] = { region:GetPoint(point) } end
    return state
end

local function restoreRegion(region, state)
    region:ClearAllPoints()
    for _, point in ipairs(state.points) do region:SetPoint(unpack(point, 1, 5)) end
    if state.texture then region:SetTexture(state.texture) end
    region:SetTexCoord(unpack(state.coords, 1, 8))
    region:SetDrawLayer(unpack(state.layer, 1, 2))
    region:SetAlpha(state.alpha)
end

-- Retail bag bar (cells from DragonUI's bag sheet): a big backpack picture, round rings on 28 px bag slots.
local bagSheet = art .. "ActionBar\\Retail-Bags"
local bagSlots = { "CharacterBag0Slot", "CharacterBag1Slot", "CharacterBag2Slot", "CharacterBag3Slot" }
local bagSkins, stockBags = {}, nil

local function glow(button, setter, getter, stockPath, cell, size, retail)
    if retail then
        button[setter](button, bagSheet, "ADD")
        local texture = button[getter](button)
        if texture then
            texture:SetTexCoord(cell[1] / 512, cell[2] / 512, cell[3] / 128, cell[4] / 128)
            texture:ClearAllPoints()
            texture:SetPoint("CENTER", button, "CENTER")
            texture:SetSize(size, size)
        end
    else
        button[setter](button, stockPath, "ADD")
        local texture = button[getter](button)
        if texture then
            texture:SetTexCoord(0, 1, 0, 1)
            texture:ClearAllPoints()
            texture:SetAllPoints(button)
        end
    end
end

-- Any other region or child frame on a bag slot (square quality borders and the like) is hidden in Retail.
local extras = {}
local function hideExtras(slot, keep, hide)
    local function visit(object)
        if keep[object] then return end
        if hide then
            if extras[object] == nil then extras[object] = object:GetAlpha() end
            object:SetAlpha(0)
        elseif extras[object] ~= nil then
            object:SetAlpha(extras[object])
            extras[object] = nil
        end
    end
    for _, region in ipairs({ slot:GetRegions() }) do visit(region) end
    for _, child in ipairs({ slot:GetChildren() }) do visit(child) end
end

SLASH_FOREVERUIBAG1 = "/fuibag"
SlashCmdList.FOREVERUIBAG = function(name)
    local slot = _G[name ~= "" and name or "CharacterBag3Slot"]
    if not slot then return end
    local function describe(kind, object)
        local texture = object.GetTexture and object:GetTexture() or ""
        print(kind, object:GetName() or "<anon>", object:GetObjectType(), tostring(texture),
            object.GetWidth and string.format("%.0fx%.0f", object:GetWidth(), object:GetHeight()) or "",
            "alpha", object:GetAlpha(), object:IsShown() and "shown" or "hidden")
    end
    for _, region in ipairs({ slot:GetRegions() }) do describe("region", region) end
    for _, child in ipairs({ slot:GetChildren() }) do describe("child", child) end
end

local function applyBags()
    local retail = retailLayout()
    local backpack, icon = MainMenuBarBackpackButton, MainMenuBarBackpackButtonIconTexture
    if not backpack or not icon or not CharacterBag0Slot or InCombatLockdown() then return end
    if not stockBags then
        stockBags = { size = backpack:GetWidth(), icon = regionState(icon), points = {}, slots = {} }
        for point = 1, CharacterBag0Slot:GetNumPoints() do stockBags.points[point] = { CharacterBag0Slot:GetPoint(point) } end
        for _, name in ipairs(bagSlots) do
            local slot = _G[name]
            local slotIcon = slot and _G[name .. "IconTexture"]
            if slotIcon then stockBags.slots[name] = { size = slot:GetWidth(), icon = regionState(slotIcon) } end
        end
    end
    local highlightPath = "Interface\\Buttons\\ButtonHilight-Square"
    local checkedPath = "Interface\\Buttons\\CheckButtonHilight"
    if retail then
        backpack:SetSize(50, 50)
        icon:SetTexture(bagSheet)
        icon:SetTexCoord(1 / 512, 97 / 512, 1 / 128, 97 / 128)
        CharacterBag0Slot:ClearAllPoints()
        CharacterBag0Slot:SetPoint("RIGHT", backpack, "LEFT", -14, -2)
    else
        backpack:SetSize(stockBags.size, stockBags.size)
        restoreRegion(icon, stockBags.icon)
        CharacterBag0Slot:ClearAllPoints()
        for _, point in ipairs(stockBags.points) do CharacterBag0Slot:SetPoint(unpack(point, 1, 5)) end
    end
    -- The stock square frame around the backpack picture, and anything else another addon added.
    local backpackCount = _G["MainMenuBarBackpackButtonCount"]
    local backpackNormal = backpack:GetNormalTexture()
    if backpackNormal then backpackNormal:SetAlpha(retail and 0 or 1) end
    hideExtras(backpack, { [icon] = true, [backpackCount or icon] = true, [backpack:GetCheckedTexture() or icon] = true,
        [backpack:GetHighlightTexture() or icon] = true, [backpack:GetPushedTexture() or icon] = true,
        [backpackNormal or icon] = true }, retail)
    glow(backpack, "SetHighlightTexture", "GetHighlightTexture", highlightPath, { 99, 195, 1, 97 }, 50, retail)
    glow(backpack, "SetCheckedTexture", "GetCheckedTexture", checkedPath, { 99, 195, 1, 97 }, 50, retail)

    for _, name in ipairs(bagSlots) do
        local slot, slotIcon = _G[name], _G[name .. "IconTexture"]
        if slot and slotIcon then
            local skin = bagSkins[slot]
            if not skin and retail then
                skin = {}
                skin.back = slot:CreateTexture(nil, "BACKGROUND", nil, -2)
                skin.back:SetTexture(bagSheet)
                skin.back:SetTexCoord(295 / 512, 356 / 512, 64 / 128, 125 / 128)
                skin.back:SetSize(34, 34)
                skin.back:SetPoint("CENTER", slot, "CENTER")
                skin.ring = slot:CreateTexture(nil, "OVERLAY", nil, 6)
                skin.ring:SetTexture(bagSheet)
                skin.ring:SetTexCoord(295 / 512, 356 / 512, 1 / 128, 62 / 128)
                skin.ring:SetSize(34, 34)
                skin.ring:SetPoint("CENTER", slot, "CENTER")
                bagSkins[slot] = skin
            end
            if skin then
                skin.back:SetAlpha(retail and 1 or 0)
                skin.ring:SetAlpha(retail and 1 or 0)
            end
            local stock = stockBags.slots[name]
            if retail then
                slot:SetSize(28, 28)
                slotIcon:ClearAllPoints()
                slotIcon:SetPoint("TOPRIGHT", slot, "TOPRIGHT", -5, -2.9)
                slotIcon:SetPoint("BOTTOMLEFT", slot, "BOTTOMLEFT", 2.9, 5)
                slotIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            elseif stock then
                slot:SetSize(stock.size, stock.size)
                restoreRegion(slotIcon, stock.icon)
            end
            local keep = { [slotIcon] = true, [_G[name .. "Count"] or slotIcon] = true,
                [slot:GetCheckedTexture() or slotIcon] = true, [slot:GetHighlightTexture() or slotIcon] = true,
                [slot:GetPushedTexture() or slotIcon] = true, [_G[name .. "Cooldown"] or slotIcon] = true }
            if skin then keep[skin.back], keep[skin.ring] = true, true end
            hideExtras(slot, keep, retail)
            -- The stock round frame clashes with the Retail ring.
            local normal = slot:GetNormalTexture()
            if normal then normal:SetAlpha(retail and 0 or 1) end
            glow(slot, "SetHighlightTexture", "GetHighlightTexture", highlightPath, { 358, 419, 1, 62 }, 40, retail)
            glow(slot, "SetCheckedTexture", "GetCheckedTexture", checkedPath, { 358, 419, 1, 62 }, 40, retail)
        end
    end
end

-- Retail XP bar (DragonUI's retail UI look): the dark background, the round border and the width of the bar
-- row; the bar is resized instead of scaled, so its text keeps the normal size.
local xpSheet = art .. "ActionBar\\Retail-XP"
local XP_HEIGHT = 10
local stockXp
-- WoW Forever bar strip (uiexperiencebarcamelot rows 0..31): dark ground at rows 2..12, frame at rows 15..30 with
-- its hollow middle at rows 20..24. The frame reaches 3 px past the bar on each side.
local foreverXp = art .. "Forever\\XP-Frame"
local function foreverFrame(border, bar)
    border:ClearAllPoints()
    border:SetPoint("TOPLEFT", bar, "TOPLEFT", -3, 3)
    border:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 3, -3)
    border:SetDrawLayer("OVERLAY", 1)
    border:SetTexture(foreverXp)
    border:SetTexCoord(0, 1022 / 1024, 15 / 32, 30 / 32)
    border:SetAlpha(1)
end

local function applyXpBar()
    local bar = MainMenuExpBar
    if not bar or InCombatLockdown() then return end
    local retail = retailLayout()
    if not stockXp then
        stockXp = { width = bar:GetWidth(), height = bar:GetHeight(), backgrounds = {}, borders = {},
            fill = ExhaustionLevelFillBar and ExhaustionLevelFillBar:GetHeight() }
        for _, region in ipairs({ bar:GetRegions() }) do
            if region:GetObjectType() == "Texture" and region:GetDrawLayer() == "BACKGROUND" then
                stockXp.backgrounds[#stockXp.backgrounds + 1] = { region, regionState(region) }
            end
        end
        for index = 0, 3 do
            local border = _G["MainMenuXPBarTexture" .. index]
            if border then stockXp.borders[index] = { border, regionState(border) } end
        end
    end
    if retail then
        bar:SetSize(math.max(100, tonumber(ui.Settings().barXpWidth) or stockXp.width), XP_HEIGHT)
        for index, entry in ipairs(stockXp.backgrounds) do
            local region = entry[1]
            if index == 1 then
                region:ClearAllPoints()
                region:SetPoint("TOPLEFT", bar, "TOPLEFT", -1, 0)
                region:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 2, 0)
                region:SetTexture(xpSheet)
                region:SetTexCoord(0, 570 / 1024, 20 / 256, 29 / 256)
                region:SetAlpha(1)
            else
                region:SetAlpha(0)
            end
        end
        for index, entry in pairs(stockXp.borders) do
            local border = entry[1]
            if index == 0 then
                border:ClearAllPoints()
                border:SetPoint("TOPLEFT", bar, "TOPLEFT", -3, 3)
                border:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 3, -6)
                border:SetDrawLayer("OVERLAY", 1)
                border:SetTexture(xpSheet)
                border:SetTexCoord(1 / 1024, 572 / 1024, 1 / 256, 18 / 256)
                border:SetVertexColor(1, 1, 1)
                border:SetAlpha(1)
            else
                border:SetAlpha(0)
            end
        end
        if ExhaustionLevelFillBar then ExhaustionLevelFillBar:SetHeight(XP_HEIGHT) end
    else
        bar:SetSize(stockXp.width, stockXp.height)
        for _, entry in ipairs(stockXp.backgrounds) do restoreRegion(entry[1], entry[2]) end
        for _, entry in pairs(stockXp.borders) do restoreRegion(entry[1], entry[2]) end
        if ExhaustionLevelFillBar and stockXp.fill then ExhaustionLevelFillBar:SetHeight(stockXp.fill) end
        -- WoW Forever look on the Classic bar: its dark ground and its rounded frame (Art/Forever/XP-Frame.tga).
        for index, entry in ipairs(stockXp.backgrounds) do
            local region = entry[1]
            if index == 1 then
                region:ClearAllPoints()
                region:SetAllPoints(bar)
                region:SetTexture(foreverXp)
                region:SetTexCoord(0, 1, 2 / 32, 13 / 32)
                region:SetAlpha(1)
            else
                region:SetAlpha(0)
            end
        end
        for index, entry in pairs(stockXp.borders) do
            local border = entry[1]
            if index == 0 then
                foreverFrame(border, bar)
            else
                border:SetAlpha(0)
            end
        end
    end
end

-- Retail reputation bar (watched faction). The client anchors ReputationWatchBar to MainMenuBar at 1024 px
-- (ReputationWatchBar_Update: on top of the bar below the level cap, over its top strip at the cap); in the Retail
-- stack that put it next to the bottom row of buttons, under them and out to the micro menu. In Retail it takes the
-- XP bar's width and look: in the XP bar's place when that one is hidden (level cap, XP switched off), right under
-- it otherwise (the Retail layout keeps that row free, EditLayouts.lua), above it only when there is no screen
-- left under it (a layout saved before that row). A spot saved in Edit Mode wins. Classic gets the client's
-- anchor, size and look back.
local stockRep, repSkin
local repRetail = false
local REP_STOCK_ART = { "ReputationWatchBarTexture", "ReputationXPBarTexture" }

local function framePoints(frame)
    local saved = {}
    for index = 1, frame:GetNumPoints() do saved[index] = { frame:GetPoint(index) } end
    return saved
end

local function setPoints(frame, saved)
    if not saved or #saved == 0 then return end
    frame:ClearAllPoints()
    for _, point in ipairs(saved) do frame:SetPoint(unpack(point, 1, 5)) end
end

local function repEditSpot()
    local entry = ui.EditMode and ui.EditMode.Entry and ui.EditMode.Entry("ReputationWatchBar")
    local position = entry and entry.config and entry.config.position
    return type(position) == "table" and type(position[1]) == "number" and type(position[2]) == "number"
end

-- The client's own anchor of the bar and of its text, read right after ReputationWatchBar_Update set them. The
-- client hides or shows the XP bar inside that update, and our OnShow/OnHide hook may already have put the Retail
-- anchor back (on the XP bar, the text on the bar itself): that one is not the client's.
local function relativeOf(frame)
    if frame:GetNumPoints() == 0 then return nil end
    return select(2, frame:GetPoint(1))
end
local function captureClientRep()
    local bar, text = ReputationWatchBar, ReputationWatchStatusBarText
    if not stockRep or not bar then return end
    local relative = relativeOf(bar)
    if relative and relative ~= MainMenuExpBar then stockRep.points = framePoints(bar) end
    relative = text and relativeOf(text)
    if relative and relative ~= bar then stockRep.text = framePoints(text) end
end

local function applyRepBar()
    local bar, status, xp = ReputationWatchBar, ReputationWatchStatusBar, MainMenuExpBar
    if not bar or not status or not xp then return end
    if (bar:IsProtected() or xp:IsProtected()) and InCombatLockdown() then
        ui.RunOutOfCombat("fui-repbar", applyRepBar)
        return
    end
    local retail = retailLayout()
    if not retail then
        if not repRetail then return end
        repRetail = false
        bar:SetWidth(stockRep.width)
        bar:SetHeight(stockRep.height)
        setPoints(status, stockRep.status)
        if not repEditSpot() then setPoints(bar, stockRep.points) end
        if ReputationWatchStatusBarText then setPoints(ReputationWatchStatusBarText, stockRep.text) end
        repSkin.back:SetAlpha(0)
        repSkin.border:SetAlpha(0)
        for _, entry in ipairs(repSkin.stock) do entry[1]:SetAlpha(entry[2]) end
        return
    end
    if not stockRep then
        stockRep = { width = bar:GetWidth(), height = bar:GetHeight(), points = framePoints(bar),
            status = framePoints(status),
            text = ReputationWatchStatusBarText and framePoints(ReputationWatchStatusBarText) }
        -- The stock strips sit on the overlay frame above the status bar; the Retail border goes there too.
        local overlay = ReputationWatchBarOverlayFrame
            or (ReputationWatchBarTexture0 and ReputationWatchBarTexture0:GetParent()) or bar
        repSkin = { back = status:CreateTexture(nil, "BACKGROUND", nil, -8),
            border = overlay:CreateTexture(nil, "ARTWORK", nil, 7), stock = {} }
        repSkin.back:SetPoint("TOPLEFT", bar, "TOPLEFT", -1, 0)
        repSkin.back:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 2, 0)
        repSkin.back:SetTexture(xpSheet)
        repSkin.back:SetTexCoord(0, 570 / 1024, 20 / 256, 29 / 256)
        repSkin.border:SetPoint("TOPLEFT", bar, "TOPLEFT", -3, 3)
        repSkin.border:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 3, -6)
        repSkin.border:SetTexture(xpSheet)
        repSkin.border:SetTexCoord(1 / 1024, 572 / 1024, 1 / 256, 18 / 256)
        for _, prefix in ipairs(REP_STOCK_ART) do
            for index = 0, 3 do
                local texture = _G[prefix .. index]
                if texture then repSkin.stock[#repSkin.stock + 1] = { texture, texture:GetAlpha() } end
            end
        end
    end
    repRetail = true
    -- The client shows and hides its strips on every update; alpha keeps them out of the Retail look.
    for _, entry in ipairs(repSkin.stock) do entry[1]:SetAlpha(0) end
    repSkin.back:SetAlpha(1)
    repSkin.border:SetAlpha(1)
    bar:SetHeight(XP_HEIGHT)
    status:ClearAllPoints()
    status:SetAllPoints(bar)
    if ReputationWatchStatusBarText then
        ReputationWatchStatusBarText:ClearAllPoints()
        ReputationWatchStatusBarText:SetPoint("CENTER", bar, "CENTER", 0, 1)
    end
    if repEditSpot() then
        -- Edit Mode puts it back on the saved spot (one TOPRIGHT point), so the width is set here.
        bar:SetWidth(xp:GetWidth())
        if ui.RefreshEditLayout then ui.RefreshEditLayout() end
        return
    end
    local gap = ui.RETAIL_BAR_GAP or 4
    bar:ClearAllPoints()
    if not xp:IsShown() then
        bar:SetPoint("TOPLEFT", xp, "TOPLEFT", 0, 0)
        bar:SetPoint("TOPRIGHT", xp, "TOPRIGHT", 0, 0)
        return
    end
    -- Room under the XP bar, in screen px, down to the bottom of the screen.
    local bottom, floor = xp:GetBottom(), UIParent and UIParent:GetBottom() or 0
    local room = true
    if bottom then
        local need = (gap + XP_HEIGHT) * (bar:GetEffectiveScale() or 1)
        local uiScale = UIParent and UIParent:GetEffectiveScale() or 1
        room = bottom * (xp:GetEffectiveScale() or 1) - need >= (floor or 0) * uiScale - 0.5
    end
    if room then
        bar:SetPoint("TOPLEFT", xp, "BOTTOMLEFT", 0, -gap)
        bar:SetPoint("TOPRIGHT", xp, "BOTTOMRIGHT", 0, -gap)
    else
        bar:SetPoint("BOTTOMLEFT", xp, "TOPLEFT", 0, gap)
        bar:SetPoint("BOTTOMRIGHT", xp, "TOPRIGHT", 0, gap)
    end
end

-- The page arrows and number next to the main bar are not part of the Retail look.
local function applyPager()
    local hidden = retailLayout()
    for _, name in ipairs({ "ActionBarUpButton", "ActionBarDownButton", "MainMenuBarPageNumber" }) do
        local frame = _G[name]
        if frame then
            frame:SetAlpha(hidden and 0 or 1)
            if frame.EnableMouse then frame:EnableMouse(not hidden) end
        end
    end
end

-- The XP bar is scaled down in the Retail layout; keep its text at a readable on-screen size.
local function fitBarText(bar, text)
    if not bar or not text then return end
    local file, size, flags = text:GetFont()
    if not file then return end
    text.foreverBase = text.foreverBase or size
    local scale = bar:GetScale()
    if not scale or scale <= 0 then scale = 1 end
    local target = scale < 1 and math.min(36, math.max(text.foreverBase, 12) / scale) or text.foreverBase
    if math.abs(target - size) > 0.1 then text:SetFont(file, target, flags) end
end

local function fitTexts()
    fitBarText(MainMenuExpBar, MainMenuBarExpText)
    fitBarText(ReputationWatchBar, ReputationWatchStatusBarText)
end
if MainMenuExpBar then hooksecurefunc(MainMenuExpBar, "SetScale", fitTexts) end
if ReputationWatchBar then hooksecurefunc(ReputationWatchBar, "SetScale", fitTexts) end

local function applyArt()
    local settings = ui.Settings()
    -- Keys of the former "stock bar background" switch (removed 16.11.2026: Classic always shows the strip,
    -- Retail never does).
    settings.barStockArt, settings.barStripBack, settings.barStripOff = nil, nil, nil
    -- The Retail layout used to switch the slot backdrops off; since 16.11.2026 they belong to both layouts, so
    -- they are switched back on once and stay as the player sets them afterwards.
    if not settings.barWingsBack then
        settings.barSlotBackgrounds = true
        settings.barWingsBack = true
    end
    ui.ApplyGryphons()
    for _, texture in ipairs(tinted) do texture:SetVertexColor(artColor()) end
    -- The Retail caps keep their own colours; reapply their state after the tint.
    ui.ApplyGryphons()
    applyBags()
    applyXpBar()
    applyRepBar()
    applyPager()
    if ui.MicroMenu and ui.MicroMenu.ApplyLayout then ui.MicroMenu.ApplyLayout() end
    fitTexts()
    -- Classic always shows the stock strip; Retail moves the buttons, bags and micro menu off it, so there it is
    -- always hidden. The tint is opt-in (`barStockTint`). The editor switch `barArtHidden` ("No bar background or
    -- gryphons") leaves only the buttons in both layouts: no strip, no max-level bar, no backgrounds of the
    -- stance, pet and possess bars (the client shows and hides those, so they go through alpha), no gryphons
    -- (capAlpha). The winged slot backdrops keep their own switch.
    local retail = retailLayout()
    local noArt = settings.barArtHidden == true
    local stockArt = (retail or noArt) and 0 or 1
    for _, name in ipairs(SIDE_BAR_ART) do
        local texture = _G[name]
        if texture then texture:SetAlpha(noArt and 0 or 1) end
    end
    for i = 0, 3 do
        local texture = _G["MainMenuBarTexture" .. i]
        if texture then
            texture:SetTexture(STOCK_STRIP)
            texture:SetTexCoord(unpack(stockStrip[i], 1, 4))
            if settings.barStockTint == true then
                local r, g, b = artColor()
                texture:SetVertexColor(r, g, b, 1)
            else
                texture:SetVertexColor(1, 1, 1, 1)
            end
            texture:SetAlpha(stockArt)
            texture:Show()
        end
        -- Retail has no strip at all: the max-level bar (shown instead of the XP bar at the level cap) goes too.
        local maxLevel = _G["MainMenuMaxLevelBar" .. i]
        if maxLevel then maxLevel:SetAlpha(stockArt) end
    end
    applyBonusArt(stockArt, settings.barStockTint == true)
    local edges = settings.barSlotEdges ~= false and 1 or 0
    for edge in pairs(slotEdges) do edge:SetAlpha(edges) end
    layoutWings()
    local borders = (settings.barProgressBorder ~= false and not retail) and 1 or 0
    for border in pairs(progressBorders) do border:SetAlpha(borders) end
end
ui.ActionBars = { Apply = applyArt }

events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_ENTERING_WORLD" then
        layoutWings()
        return
    end
    self:UnregisterEvent("PLAYER_LOGIN")
    applyArt()
    if ui.RegisterEditFrame then
        for _, name in ipairs({ "MainMenuBar", "MultiBarBottomLeft", "MultiBarBottomRight", "MultiBarLeft", "MultiBarRight" }) do
            ui.RegisterEditFrame(_G[name], nil, "actionbars")
        end
    end
end)

-- The stock strip (MainMenuBarTexture0..3) is not tinted here: applyArt keeps it white unless `barStockTint`.
for i = 0, 3 do
    tinted[#tinted + 1] = _G["MainMenuXPBarTexture" .. i]
    tinted[#tinted + 1] = _G["MainMenuMaxLevelBar" .. i]
end
for _, texture in ipairs(tinted) do texture:SetVertexColor(1, 0.84, 0.65) end

-- The stock XP border ends above the bottom of the status bar.
ExhaustionLevelFillBar:SetHeight(MainMenuXPBarTexture0:GetHeight())

-- WoW Forever slot rim (uiactionbarframe2xc60 with its dark centre cleared, 128 x 128; the rim spans 4..108 x 4..110).
local slotArt = art .. "Forever\\Slot-Frame"
function ui.ApplySlotEdge(texture)
    texture:SetTexture(slotArt)
    texture:SetTexCoord(4 / 128, 108 / 128, 4 / 128, 110 / 128)
end

local slots = {}
local function updateSlot(button)
    if not slots[button] then return end
    local normal = button:GetNormalTexture()
    if normal then normal:SetAlpha(0) end
end

for _, prefix in ipairs({
    "ActionButton", "MultiBarBottomLeftButton", "MultiBarBottomRightButton",
    "MultiBarLeftButton", "MultiBarRightButton", "BonusActionButton",
    "PetActionButton", "ShapeshiftButton", "PossessButton", "MultiCastActionButton",
}) do
    for index = 1, 12 do
        local name = prefix .. index
        local button, icon = _G[name], _G[name .. "Icon"]
        if button and icon then
            local edge = button:CreateTexture(nil, "ARTWORK", nil, -1)
            ui.ApplySlotEdge(edge)
            edge:SetAllPoints(button)
            slotEdges[edge] = true

            slots[button] = true
            updateSlot(button)
        end
    end
end
hooksecurefunc("ActionButton_Update", updateSlot)
if PetActionBar_Update then
    hooksecurefunc("PetActionBar_Update", function()
        for index = 1, NUM_PET_ACTION_SLOTS do
            updateSlot(_G["PetActionButton" .. index])
        end
    end)
end

-- Winged slot backdrops, ActionButton1..12 only (uiactionbar2xc60, the dark cell with a wing at 0..128 x 566..690,
-- copied to Art/Forever/ActionBar-SlotWing.tga; its opaque square is 8..122 x 6..120 of the 128 px file).
-- They are regions of the buttons' parent on BACKGROUND sublevel 1: above the stock strip (sublevel 0, its slot
-- recesses included), below every region of the buttons (icon, cooldown, hotkey, count). Each one follows its
-- button (the Edit Mode grid included), reaching `WING_OUTSET` px past it, but never past the edges of MainMenuBar
-- it sits in nor onto the XP, max-level or reputation bar.
local SLOT_WING = art .. "Forever\\ActionBar-SlotWing"
local WING_COORDS = { 8 / 128, 122 / 128, 6 / 128, 120 / 128 }
local WING_OUTSET = 2
local wings, bonusWings = {}, {}

-- Pure: how far (button units) the backdrop may reach past `rect` on each side. Rects are { l, r, b, t } in one
-- space (screen px); `fences` are rects it must not cover; `bar` is the main bar rect it must stay inside when the
-- button is inside it; `scale` converts screen px to button units.
local function wingOutsets(rect, fences, bar, outset, scale)
    local left, right, bottom, top = outset, outset, outset, outset
    scale = (scale and scale > 0) and scale or 1
    local function clamp(value, room) return math.max(0, math.min(value, room / scale)) end
    for _, fence in ipairs(fences) do
        local overlapsX = fence.l < rect.r + outset * scale and fence.r > rect.l - outset * scale
        if overlapsX then
            if fence.b >= rect.t - 0.01 then top = clamp(top, fence.b - rect.t) end
            if fence.t <= rect.b + 0.01 then bottom = clamp(bottom, rect.b - fence.t) end
        end
    end
    if bar then
        if rect.t <= bar.t + 0.01 then top = clamp(top, bar.t - rect.t) end
        if rect.b >= bar.b - 0.01 then bottom = clamp(bottom, rect.b - bar.b) end
        if rect.l >= bar.l - 0.01 then left = clamp(left, rect.l - bar.l) end
        if rect.r <= bar.r + 0.01 then right = clamp(right, bar.r - rect.r) end
    end
    return left, right, bottom, top
end

local function screenRect(frame)
    if not frame or not frame.GetLeft then return nil end
    local l, r, b, t = frame:GetLeft(), frame:GetRight(), frame:GetBottom(), frame:GetTop()
    if not (l and r and b and t) then return nil end
    local s = frame:GetEffectiveScale() or 1
    return { l = l * s, r = r * s, b = b * s, t = t * s }
end

local function mainBarCount()
    local layout = ui.Settings().editLayout
    local config = type(layout) == "table" and layout.MainMenuBar
    local count = type(config) == "table" and tonumber(config.count) or 12
    return math.max(1, math.min(12, math.floor(count)))
end

layoutWings = function()
    local enabled = ui.Settings().barSlotBackgrounds ~= false
    local count = mainBarCount()
    local fences = {}
    for _, name in ipairs({ "MainMenuExpBar", "MainMenuBarMaxLevelBar", "ReputationWatchBar" }) do
        local fence = _G[name]
        local rect = fence and fence:IsShown() and screenRect(fence)
        if rect then fences[#fences + 1] = rect end
    end
    local bar = screenRect(MainMenuBar)
    for index = 1, 12 do
        local main = _G["ActionButton" .. index]
        -- The outsets are measured on the main button: its bonus twin (Edit Mode moves both the same way) slides
        -- in from below when the bonus bar shows, so its own rect is not its resting place.
        local rect = screenRect(main)
        for _, set in ipairs({ { "ActionButton", wings }, { "BonusActionButton", bonusWings } }) do
            local button, wing = _G[set[1] .. index], set[2][index]
            if button and wing then
                -- Unknown geometry (before the first layout): stay exactly on the button.
                local left, right, bottom, top = 0, 0, 0, 0
                if rect then
                    left, right, bottom, top = wingOutsets(rect, fences, bar, WING_OUTSET, button:GetEffectiveScale())
                end
                wing:ClearAllPoints()
                wing:SetPoint("TOPLEFT", button, "TOPLEFT", -left, top)
                wing:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", right, -bottom)
                if enabled and index <= count then wing:Show() else wing:Hide() end
            end
        end
    end
end

-- The bonus bar (shadowform, stealth, stances, forms: BonusActionBarFrame, a toplevel child of MainMenuBar drawn
-- above the bar art) covers the main buttons with BonusActionButton1..12 and its own copy of the stock strip
-- (BonusActionBarTexture0/1). Its buttons get the same backdrops, on the bonus frame, above its strip.
local wingSet = {}
for _, set in ipairs({ { "ActionButton", wings }, { "BonusActionButton", bonusWings } }) do
    for index = 1, 12 do
        local button = _G[set[1] .. index]
        local parent = button and button:GetParent()
        if parent then
            local wing = parent:CreateTexture(nil, "BACKGROUND", nil, 1)
            wing:SetTexture(SLOT_WING)
            wing:SetTexCoord(unpack(WING_COORDS, 1, 4))
            wing:SetAllPoints(button)
            set[2][index] = wing
            wingSet[wing] = true
        end
    end
end

-- The bonus strip follows the main strip: shown in Classic, hidden in Retail, white or tinted (`barStockTint`).
-- Its texture and coordinates stay the client's. Every texture region of the frame counts, but our backdrops.
applyBonusArt = function(alpha, tint)
    local frame = BonusActionBarFrame
    if not frame or not frame.GetRegions then return end
    for _, region in ipairs({ frame:GetRegions() }) do
        if region:GetObjectType() == "Texture" and not wingSet[region] then
            if tint then
                local r, g, b = artColor()
                region:SetVertexColor(r, g, b, 1)
            else
                region:SetVertexColor(1, 1, 1, 1)
            end
            region:SetAlpha(alpha)
        end
    end
end
ui.ActionBars.WingOutsets = wingOutsets
ui.ActionBars.wings = wings
ui.ActionBars.bonusWings = bonusWings
ui.ActionBars.LayoutWings = layoutWings
-- The XP and reputation bars come and go (level cap, watched faction); keep the backdrops off them. The client
-- re-anchors the reputation bar there (and moves frames in UIParent_ManageFramePositions): the Retail spot is set
-- again after it.
if ReputationWatchBar_Update then
    hooksecurefunc("ReputationWatchBar_Update", function()
        captureClientRep()
        applyRepBar()
        layoutWings()
    end)
end
-- No OnShow/OnHide hook on the XP bar: the client shows and hides it inside ReputationWatchBar_Update, so such a
-- hook would put the Retail anchor back before the client's own one is read above.
if UIParent_ManageFramePositions then hooksecurefunc("UIParent_ManageFramePositions", applyRepBar) end
ui.ActionBars.ApplyRepBar = applyRepBar
events:RegisterEvent("PLAYER_ENTERING_WORLD")

local function skinProgress(bar)
    if not bar then return end
    local border = bar:CreateTexture(nil, "ARTWORK")
    foreverFrame(border, bar)
    progressBorders[border] = true
end
skinProgress(ReputationWatchStatusBar)

-- No stance, form or stealth pages (like Bartender4 without stance paging). In a form the client shows
-- BonusActionBarFrame (ShowBonusActionBar from UPDATE_BONUS_ACTIONBAR or after a vehicle): its
-- BonusActionButton1..12 cover ActionButton1..12, and the stock ACTIONBUTTON1..12 bindings (ActionButtonDown/Up)
-- press the bonus buttons while the frame IsShown. So the frame stays hidden, also in combat: a secure state
-- header hides it, and a wrapped OnShow puts it away whenever client code shows it. Possess (mind control, Eye of
-- Acherus: [bonusbar:5]) keeps the bar, else those abilities are lost; the client's slide-in still runs then.
-- The main buttons and the vehicle bar (VehicleMenuBar, its own keys path) are not touched.
-- The state snippet keeps the possess flag on the bonus frame (attribute `fuiPossess`), so the wrap needs only
-- `self`: in the first version it read `owner`, and on Nozdor the bar stayed shown (2026-11-26).
local BONUS_STATE = "[bonusbar:5] possess; none"
local BONUS_ON_STATE = [[
    local bar = self:GetFrameRef("bonus")
    local possess = newstate == "possess"
    bar:SetAttribute("fuiPossess", possess)
    if possess then bar:Show() else bar:Hide() end
]]
local BONUS_ON_SHOW = [[
    if not self:GetAttribute("fuiPossess") then self:Hide() end
]]
local bonusStats = { shows = 0, missed = 0, hidden = 0 }
local function possessing() return GetBonusBarOffset and GetBonusBarOffset() == 5 end
local function hideBonus()
    local frame = BonusActionBarFrame
    if frame:IsShown() and not possessing() then
        frame:Hide()
        bonusStats.hidden = bonusStats.hidden + 1
    end
end
local function setupBonusBar()
    local frame = BonusActionBarFrame
    if not frame or bonusStats.setup then return end
    bonusStats.setup = true
    local ok, err = pcall(function()
        local header = CreateFrame("Frame", "ForeverStockUIBonusBarHeader", UIParent, "SecureHandlerStateTemplate")
        header:SetFrameRef("bonus", frame)
        header:SetAttribute("_onstate-bonus", BONUS_ON_STATE)
        header:WrapScript(frame, "OnShow", BONUS_ON_SHOW)
        RegisterStateDriver(header, "bonus", BONUS_STATE)
        ui.ActionBars.bonusHeader = header
    end)
    if not ok then bonusStats.error = tostring(err) end
    -- Backup, after the wrapped OnShow: still shown outside possess means the secure hide did not work. Then it is
    -- hidden here out of combat, or once combat ends.
    frame:HookScript("OnShow", function(self)
        bonusStats.shows = bonusStats.shows + 1
        if not self:IsShown() or possessing() then return end
        bonusStats.missed = bonusStats.missed + 1
        ui.RunOutOfCombat("bonusbar-hide", hideBonus)
    end)
    if ShowBonusActionBar then
        hooksecurefunc("ShowBonusActionBar", function() ui.RunOutOfCombat("bonusbar-hide", hideBonus) end)
    end
    hideBonus()
end
ui.ActionBars.BONUS_STATE = BONUS_STATE
ui.ActionBars.bonusStats = bonusStats
ui.RunOutOfCombat("bonusbar", setupBonusBar)

-- /fuibonus: what the bonus bar and its header say; out of combat it also tries the secure hide.
SLASH_FOREVERUIBONUS1 = "/fuibonus"
SlashCmdList.FOREVERUIBONUS = function()
    local frame, header = BonusActionBarFrame, ui.ActionBars.bonusHeader
    if not frame then print("FUI bonus: no BonusActionBarFrame") return end
    local function yes(value) return value and "yes" or "no" end
    local protected, explicit = frame:IsProtected()
    print("FUI bonus: shown", yes(frame:IsShown()), "visible", yes(frame:IsVisible()),
        "protected", yes(protected), "explicit", yes(explicit), "offset", tostring(GetBonusBarOffset()),
        "combat", yes(InCombatLockdown()))
    print("FUI bonus: header", yes(header), "state", tostring(header and header:GetAttribute("state-bonus")),
        "fuiPossess", tostring(frame:GetAttribute("fuiPossess")), "error", tostring(bonusStats.error))
    print("FUI bonus: OnShow", bonusStats.shows, "missed by the secure hide", bonusStats.missed,
        "hidden by the backup", bonusStats.hidden)
    if not header or InCombatLockdown() then return end
    local ok, err = pcall(header.Execute, header, [[
        local bar = self:GetFrameRef("bonus")
        if not bar then self:SetAttribute("fuiProbe", "no frame ref") return end
        bar:Hide()
        self:SetAttribute("fuiProbe", bar:IsShown() and "still shown" or "hidden")
    ]])
    print("FUI bonus: secure hide", ok and tostring(header:GetAttribute("fuiProbe")) or tostring(err),
        "-> shown", yes(frame:IsShown()))
end
