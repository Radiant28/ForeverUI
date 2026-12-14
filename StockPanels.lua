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
local layoutForeverBars -- Classic WoW Forever bar frames and dividers, defined at the end of the file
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

local function foreverClassicEnabled()
    local settings = ui.Settings()
    return not retailLayout() and settings.barArtHidden ~= true and settings.barForeverFrame ~= false
end

-- Retail look: Dragonflight gryphons (Alliance) or wyverns (Horde) hugging the main bar's button row instead
-- of the 1024 px stock art. The sheets and their cells come from DragonUI (MIT, see Art/CREDITS.md); the stock
-- look of each cap is remembered so the Classic layout can put it back.
local retailCaps = {
    Alliance = { art .. "ActionBar\\Retail-EndCaps-Alliance", { 1, 357, 209, 543 }, { 1, 357, 545, 879 } },
    Horde = { art .. "ActionBar\\Retail-EndCaps-Horde", { 1, 357, 1, 335 }, { 1, 357, 337, 671 } },
}
local stockCapPoints, stockCapLook
-- Classic bar without the page arrows (applyNarrow below): `cut` is their width in MainMenuBar units.
local narrow = { frames = {}, cut = 0 }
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
                -- The right cap follows the bar's right end in (narrowed by the page arrows' width).
                local shift = index == 2 and -narrow.cut or 0
                for _, point in ipairs(stockCapPoints[index]) do
                    local p, relative, relativePoint, x, y = unpack(point, 1, 5)
                    holder:SetPoint(p, relative, relativePoint, (x or 0) + shift, (y or 0) - drop)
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
    if layoutForeverBars then layoutForeverBars() end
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

-- The page arrows and number next to the main bar are hidden in both layouts: the main bar never changes its page
-- (user's request 2026-12-07; the page keys are blocked in ActionBarPaging.lua). The frames stay for the micro
-- menu, which centres its row against the page number.
local function applyPager()
    local s = ui.Settings and ui.Settings()
    local hidden = not s or s.barScrollingHidden ~= false
    for _, name in ipairs({ "ActionBarUpButton", "ActionBarDownButton", "MainMenuBarPageNumber" }) do
        local frame = _G[name]
        if frame then
            frame:SetAlpha(hidden and 0 or 1)
            if frame.EnableMouse then frame:EnableMouse(not hidden) end
        end
    end
end

-- Classic: the bar is narrowed by the width of the hidden page arrows (user's choice 2026-12-07: no empty spot
-- where they were). Everything right of them moves left by `cut` (the strip's right part: MainMenuBarTexture2
-- loses its first `cut` px, MainMenuBarTexture3 moves; the bag buttons; the right cap, in placeGryphons), the XP,
-- max-level and reputation bars lose `cut` px of width (their strips the same way as the main one), and the whole
-- MainMenuBar moves right by cut/2 to stay centred. Frames with a spot saved in Edit Mode are not moved (the bars
-- only get narrower). Every change is applied over the frame's own state, kept while the frame still shows what
-- was set here and read anew when the client or Edit Mode moved it (`narrow.base`); Retail (cut 0) puts back
-- only what still shows this change.
local function editSpot(name)
    local layout = ui.Settings().editLayout
    local config = type(layout) == "table" and layout[name]
    return type(config) == "table" and type(config.position) == "table"
end
local function xFraction(point)
    point = point or "CENTER"
    if point:find("LEFT", 1, true) then return 0 end
    if point:find("RIGHT", 1, true) then return 1 end
    return 0.5
end
local function sameList(a, b, n)
    if not a or not b then return false end
    for i = 1, n do
        local p, q = a[i], b[i]
        if type(p) == "number" and type(q) == "number" then
            if math.abs(p - q) > 0.001 then return false end
        elseif p ~= q then
            return false
        end
    end
    return true
end
function narrow.base(region)
    local st = narrow.frames[region]
    if not st then
        st = {}
        narrow.frames[region] = st
    end
    local now = framePoints(region)
    local same = st.set and #now == #st.set
    if same then
        for i = 1, #now do
            if not sameList(now[i], st.set[i], 5) then same = false end
        end
    end
    if not same then st.points = now end
    local width = region:GetWidth()
    if not st.setWidth or math.abs(width - st.setWidth) > 0.01 then st.width = width end
    if region.GetTexCoord then
        local coords = { region:GetTexCoord() }
        if not sameList(coords, st.setCoords, 8) then st.coords = coords end
    end
    return st
end
function narrow.done(region, st)
    st.set = framePoints(region)
    st.setWidth = region:GetWidth()
    if region.GetTexCoord then st.setCoords = { region:GetTexCoord() } end
end
-- `cut` in the region's own units.
function narrow.units(region, cut)
    local own = region:GetEffectiveScale()
    return own > 0 and cut * MainMenuBar:GetEffectiveScale() / own or cut
end
function narrow.place(region, st, offset)
    if #st.points == 0 then return end
    region:ClearAllPoints()
    for _, p in ipairs(st.points) do
        region:SetPoint(p[1], p[2], p[3], (p[4] or 0) + offset(p), p[5] or 0)
    end
end
function narrow.move(region, cut)
    if not region then return end
    local st = narrow.base(region)
    local dx = narrow.units(region, cut)
    narrow.place(region, st, function() return dx end)
    narrow.done(region, st)
end
-- Narrower by `cut` from the right. A point of the region at the fraction f of its width moves by -cut * f; one
-- tied to a frame narrowed here as well moves by -cut * (f - g), g being the fraction of the point it is tied to.
function narrow.shrink(region, cut, widthOnly)
    if not region then return end
    local st = narrow.base(region)
    local c = narrow.units(region, cut)
    if not widthOnly then
        narrow.place(region, st, function(p)
            local g = narrow.shrunk[p[2]] and xFraction(p[3]) or 0
            return -c * (xFraction(p[1]) - g)
        end)
    end
    if widthOnly or #st.points <= 1 then region:SetWidth(math.max(1, st.width - c)) end
    narrow.done(region, st)
end
-- `cut` px of a strip piece go, from its left end (it starts showing its file further right) or from its right
-- end (`fromRight`), and it gets that much narrower; `shift` moves it as well.
function narrow.crop(texture, cut, fromRight, shift)
    if not texture then return end
    local st = narrow.base(texture)
    local c = narrow.units(texture, cut)
    local coords = st.coords
    if c > 0 and st.width > c and coords[1] then
        local left, right = coords[1], coords[5]
        if fromRight then
            texture:SetTexCoord(left, right - (right - left) * c / st.width, coords[2], coords[4])
        else
            texture:SetTexCoord(left + (right - left) * c / st.width, right, coords[2], coords[4])
        end
    elseif coords[1] then
        texture:SetTexCoord(unpack(coords, 1, 8))
    end
    texture:SetWidth(math.max(1, st.width - c))
    local dx = narrow.units(texture, shift or 0)
    narrow.place(texture, st, function() return dx end)
    narrow.done(texture, st)
end
-- Width of the page arrows and number (alpha 0, still laid out) in MainMenuBar units; measured once.
function narrow.measure()
    if narrow.measured then return narrow.measured end
    local left, right
    for _, name in ipairs({ "ActionBarUpButton", "ActionBarDownButton", "MainMenuBarPageNumber" }) do
        local region = _G[name]
        local l, r = region and region:GetLeft(), region and region:GetRight()
        if l and r then
            local k = region:GetEffectiveScale() / MainMenuBar:GetEffectiveScale()
            left, right = math.min(left or math.huge, l * k), math.max(right or -math.huge, r * k)
        end
    end
    if not left then return 0 end
    local cut = math.floor(right - left + 0.5)
    if cut < 10 or cut > 120 then return 0 end
    -- The arrows start before the end of MainMenuBarTexture1 (stock: 506 against 512): that part of the cut
    -- comes off its right end, the rest off the left of MainMenuBarTexture2, so the strip loses exactly what lay
    -- under the arrows and the micro menu's dark recess keeps its place under the buttons (user's report
    -- 2026-12-07: cutting from 512 left the leftmost micro button off the recess).
    local first = MainMenuBarTexture1
    local edge = first and first:GetRight()
    narrow.split = 0
    if edge then
        local k = first:GetEffectiveScale() / MainMenuBar:GetEffectiveScale()
        narrow.split = math.max(0, math.min(cut, math.floor(edge * k - left + 0.5)))
    end
    narrow.measured = cut
    return cut
end
local function applyNarrow()
    if not MainMenuBar then return end
    if ui.EditMode and ui.EditMode.IsDragging and ui.EditMode.IsDragging() then return end
    if InCombatLockdown() then
        ui.RunOutOfCombat("fui-narrowbar", applyNarrow)
        return
    end
    narrow.busy = true
    local s = ui.Settings and ui.Settings()
    local cut = (retailLayout() or (s and s.barScrollingHidden == false)) and 0 or narrow.measure()
    local changed = cut ~= narrow.cut
    narrow.cut = cut
    narrow.shrunk = {}
    local split = cut > 0 and (narrow.split or 0) or 0
    narrow.crop(MainMenuBarTexture1, split, true)
    narrow.crop(MainMenuBarTexture2, cut - split, false, -split)
    narrow.move(MainMenuBarTexture3, -cut)
    if not editSpot("MainMenuBarBackpackButton") then narrow.move(MainMenuBarBackpackButton, -cut) end
    -- The bars: the frame first, then what is tied to it.
    for _, set in ipairs({
        { "MainMenuExpBar" },
        { "MainMenuBarMaxLevelBar", "MainMenuMaxLevelBar" },
        { "ReputationWatchBar", "ReputationWatchBarTexture", "ReputationXPBarTexture" },
    }) do
        local bar = _G[set[1]]
        if bar then
            narrow.shrink(bar, cut, editSpot(set[1]))
            narrow.shrunk[bar] = true
            if bar == ReputationWatchBar and ReputationWatchStatusBar then
                narrow.shrink(ReputationWatchStatusBar, cut)
            end
            for i = 2, #set do
                narrow.crop(_G[set[i] .. "1"], split, true)
                narrow.crop(_G[set[i] .. "2"], cut - split, false, -split)
                narrow.move(_G[set[i] .. "3"], -cut)
            end
        end
    end
    -- Centred again: the bar's left part moves right by half of what its right part lost.
    if not editSpot("MainMenuBar") then narrow.move(MainMenuBar, cut / 2) end
    narrow.busy = false
    if changed then ui.ApplyGryphons() end
    if layoutWings then layoutWings() end
    if layoutForeverBars then layoutForeverBars() end
    if ui.MicroMenu and ui.MicroMenu.CentreLater then ui.MicroMenu.CentreLater() end
end
-- The micro menu's dark recess in the strip, drawn on to the left (user's report 2026-12-07: on the narrowed bar the
-- leftmost micro button stood on bare metal). The strip under the second button (inside the recess) is copied
-- under the first one: from 3 px left of the first button to the second button's left edge, same height and
-- colour as the strip piece it comes from, on the BORDER layer of the art frame (above the strip, under the
-- buttons). Classic with the narrowed bar only; called by the micro menu after it places its row.
function narrow.microBack(first, second)
    local back = narrow.back
    if not back then
        back = (MainMenuBarArtFrame or MainMenuBar):CreateTexture(nil, "BORDER")
        narrow.back = back
    end
    back:Hide()
    if foreverClassicEnabled() then
        if layoutForeverBars then layoutForeverBars() end
        return
    end
    if retailLayout() or narrow.cut <= 0 or not first or not second then return end
    local fl, sl = first:GetLeft(), second:GetLeft()
    if not fl or not sl then return end
    local fs = first:GetEffectiveScale()
    fl, sl = fl * fs, sl * second:GetEffectiveScale()
    local from = fl - 3 * fs
    local width = sl - from
    if width <= 0 then return end
    for i = 0, 3 do
        local piece = _G["MainMenuBarTexture" .. i]
        local tl, tr = piece and piece:GetLeft(), piece and piece:GetRight()
        if tl and tr and (piece:GetAlpha() or 0) > 0 then
            local s = piece:GetEffectiveScale()
            tl, tr = tl * s, tr * s
            if sl >= tl and sl < tr and tr > tl then
                -- The copied span stays inside this piece.
                local srcL, srcR = sl, math.min(sl + width, tr)
                if srcR - srcL < width then srcL = math.max(tl, srcR - width) end
                local coords = { piece:GetTexCoord() }
                local cl, cr = coords[1] or 0, coords[5] or 1
                local u1 = cl + (srcL - tl) / (tr - tl) * (cr - cl)
                local u2 = cl + (srcR - tl) / (tr - tl) * (cr - cl)
                local w = srcR - srcL
                local k = back:GetEffectiveScale()
                back:SetTexture(piece:GetTexture())
                back:SetTexCoord(u1, u2, coords[2] or 0, coords[4] or 1)
                back:ClearAllPoints()
                back:SetPoint("BOTTOMLEFT", piece, "BOTTOMLEFT", (sl - w - tl) / k, 0)
                back:SetWidth(w / k)
                back:SetHeight(piece:GetHeight())
                local r, g, b = piece:GetVertexColor()
                back:SetVertexColor(r or 1, g or 1, b or 1)
                back:SetAlpha(piece:GetAlpha())
                back:Show()
                return
            end
        end
    end
end

-- The client or another addon moved one of these frames: the change is applied again on the next frame.
narrow.later = CreateFrame("Frame")
narrow.later:Hide()
narrow.later:SetScript("OnUpdate", function(self)
    self:Hide()
    applyNarrow()
end)
function narrow.watch()
    if not narrow.busy and not (ui.EditMode and ui.EditMode.IsDragging and ui.EditMode.IsDragging()) then
        narrow.later:Show()
    end
end
for _, name in ipairs({ "MainMenuBar", "MainMenuBarBackpackButton", "MainMenuExpBar", "MainMenuBarMaxLevelBar",
    "ReputationWatchBar" }) do
    local frame = _G[name]
    if frame then
        hooksecurefunc(frame, "SetPoint", narrow.watch)
        hooksecurefunc(frame, "SetWidth", narrow.watch)
        hooksecurefunc(frame, "SetSize", narrow.watch)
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
    local foreverClassic = foreverClassicEnabled()
    local stockArt = (retail or noArt or foreverClassic) and 0 or 1
    for _, name in ipairs(SIDE_BAR_ART) do
        local texture = _G[name]
        if texture then texture:SetAlpha((noArt or foreverClassic) and 0 or 1) end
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
    -- Last: the strip coordinates set above are the base of the cut.
    applyNarrow()
    if layoutForeverBars then layoutForeverBars() end
end
ui.ActionBars = { Apply = applyArt }

events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_ENTERING_WORLD" then
        layoutWings()
        if layoutForeverBars then layoutForeverBars() end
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

-- The bonus strip follows the main strip: shown in Classic (when stock strip is active), hidden in Retail and
-- Classic WoW Forever mode, white or tinted (`barStockTint`). Every texture region of the frame counts, except
-- our backdrops and 9-slice frame.
local foreverBonusRegions = {}
applyBonusArt = function(alpha, tint)
    local frame = BonusActionBarFrame
    if not frame or not frame.GetRegions then return end
    for _, region in ipairs({ frame:GetRegions() }) do
        if region:GetObjectType() == "Texture" and not wingSet[region] and not foreverBonusRegions[region] then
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

-- Classic WoW Forever bar backing: 9-slice bronze octagonal frame (`ActionBar-Frame.tga`, ui-hud-actionbar-frame,
-- 1..111 of 128 px with 20 px corner bevels -> 10 px on screen), vertical bronze dividers (`ActionBar-Divider.tga`),
-- and dark slot backdrops on stance, pet and possess bars (replacing the grey Blizzard stone strips). Retail is
-- never touched here.
local FOREVER_BAR_FRAME = art .. "Forever\\ActionBar-Frame"
local FOREVER_DIVIDER = art .. "Forever\\ActionBar-Divider"
local MICRO_BUTTON_NAMES = {
    "CharacterMicroButton", "SpellbookMicroButton", "TalentMicroButton", "AchievementMicroButton",
    "QuestLogMicroButton", "SocialsMicroButton", "PVPMicroButton", "LFDMicroButton",
    "EncounterJournalMicroButton", "StoreMicroButton", "CollectionsMicroButton", "CollectionMicroButton",
    "MainMenuMicroButton", "HelpMicroButton",
}
local BAG_BUTTON_NAMES = {
    "KeyRingButton", "CharacterBag3Slot", "CharacterBag2Slot", "CharacterBag1Slot",
    "CharacterBag0Slot", "MainMenuBarBackpackButton",
}

local function createNineSlice(parent, layer, sublevel, track)
    if not parent then return nil end
    local U0, UM0, UM1, U1 = 1 / 128, 21 / 128, 91 / 128, 111 / 128
    local V0, VM0, VM1, V1 = 1 / 128, 21 / 128, 91 / 128, 111 / 128
    local function piece(u1, u2, v1, v2)
        local t = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sublevel or 0)
        t:SetTexture(FOREVER_BAR_FRAME)
        t:SetTexCoord(u1, u2, v1, v2)
        t:Hide()
        if track then track[t] = true end
        return t
    end
    local s = {
        tl = piece(U0, UM0, V0, VM0),
        tr = piece(UM1, U1, V0, VM0),
        bl = piece(U0, UM0, VM1, V1),
        br = piece(UM1, U1, VM1, V1),
        top = piece(UM0, UM1, V0, VM0),
        bottom = piece(UM0, UM1, VM1, V1),
        left = piece(U0, UM0, VM0, VM1),
        right = piece(UM1, U1, VM0, VM1),
        center = piece(UM0, UM1, VM0, VM1),
    }
    s.all = { s.tl, s.tr, s.bl, s.br, s.top, s.bottom, s.left, s.right, s.center }
    return s
end

local function placeNineSlice(s, parent, left, bottom, right, top)
    if not s or not parent then return end
    if right < left + 2 then right = left + 2 end
    if top < bottom + 2 then top = bottom + 2 end
    local w, h = right - left, top - bottom
    local c = math.min(10, w / 2, h / 2)
    for _, corner in ipairs({ s.tl, s.tr, s.bl, s.br }) do corner:ClearAllPoints(); corner:SetSize(c, c) end
    s.tl:SetPoint("TOPLEFT", parent, "BOTTOMLEFT", left, top)
    s.tr:SetPoint("TOPRIGHT", parent, "BOTTOMLEFT", right, top)
    s.bl:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", left, bottom)
    s.br:SetPoint("BOTTOMRIGHT", parent, "BOTTOMLEFT", right, bottom)
    s.top:ClearAllPoints()
    s.top:SetPoint("TOPLEFT", s.tl, "TOPRIGHT", 0, 0)
    s.top:SetPoint("BOTTOMRIGHT", s.tr, "BOTTOMLEFT", 0, 0)
    s.bottom:ClearAllPoints()
    s.bottom:SetPoint("TOPLEFT", s.bl, "TOPRIGHT", 0, 0)
    s.bottom:SetPoint("BOTTOMRIGHT", s.br, "BOTTOMLEFT", 0, 0)
    s.left:ClearAllPoints()
    s.left:SetPoint("TOPLEFT", s.tl, "BOTTOMLEFT", 0, 0)
    s.left:SetPoint("BOTTOMRIGHT", s.bl, "TOPRIGHT", 0, 0)
    s.right:ClearAllPoints()
    s.right:SetPoint("TOPLEFT", s.tr, "BOTTOMLEFT", 0, 0)
    s.right:SetPoint("BOTTOMRIGHT", s.br, "TOPRIGHT", 0, 0)
    s.center:ClearAllPoints()
    s.center:SetPoint("TOPLEFT", s.tl, "BOTTOMRIGHT", 0, 0)
    s.center:SetPoint("BOTTOMRIGHT", s.br, "TOPLEFT", 0, 0)
end

local function showNineSlice(s, shown)
    if not s then return end
    for _, t in ipairs(s.all) do
        if shown then t:Show() else t:Hide() end
    end
end

local function tintNineSlice(s, r, g, b)
    if not s then return end
    for _, t in ipairs(s.all) do t:SetVertexColor(r, g, b, 1) end
end

local barArtParent = MainMenuBarArtFrame or MainMenuBar
local foreverBar = createNineSlice(barArtParent, "BACKGROUND", 0)
local foreverMicroBar = createNineSlice(barArtParent, "BACKGROUND", 0)
local foreverBagsBar = createNineSlice(barArtParent, "BACKGROUND", 0)
local bonusFrame = createNineSlice(BonusActionBarFrame, "BACKGROUND", 0, foreverBonusRegions)
local foreverDividers = {}
if barArtParent then
    for i = 1, 13 do
        local d = barArtParent:CreateTexture(nil, "BORDER", nil, 0)
        d:SetTexture(FOREVER_DIVIDER)
        d:SetTexCoord(2 / 16, 14 / 16, 0, 45 / 64)
        d:Hide()
        foreverDividers[i] = d
    end
end

local sideSlots = {}
for _, spec in ipairs({ { "ShapeshiftButton", 10 }, { "PetActionButton", 10 }, { "PossessButton", 2 } }) do
    for index = 1, spec[2] do
        local name = spec[1] .. index
        local button = _G[name]
        if button then
            -- 3.3.5a ignores CreateTexture sublevels and puts stock button icons on BACKGROUND; moving the icon
            -- to BORDER guarantees it always draws above the dark slot backdrop and below Slot-Frame (ARTWORK).
            local icon = _G[name .. "Icon"]
            if icon and icon.SetDrawLayer then icon:SetDrawLayer("BORDER") end
            local bg = button:CreateTexture(nil, "BACKGROUND")
            bg:SetTexture(SLOT_WING)
            bg:SetTexCoord(unpack(WING_COORDS, 1, 4))
            bg:SetAllPoints(button)
            bg:Hide()
            sideSlots[#sideSlots + 1] = bg
        end
    end
end

layoutForeverBars = function()
    local enabled = foreverClassicEnabled()
    if not enabled then
        showNineSlice(foreverBar, false)
        showNineSlice(foreverMicroBar, false)
        showNineSlice(foreverBagsBar, false)
        showNineSlice(bonusFrame, false)
        for _, d in ipairs(foreverDividers) do d:Hide() end
        for _, slot in ipairs(sideSlots) do slot:Hide() end
        return
    end
    local slotsOn = ui.Settings().barSlotBackgrounds ~= false
    for _, slot in ipairs(sideSlots) do
        if slotsOn then slot:Show() else slot:Hide() end
    end
    local r, g, b = 1, 1, 1
    if ui.Settings().barStockTint == true then r, g, b = artColor() end
    tintNineSlice(foreverBar, r, g, b)
    tintNineSlice(foreverMicroBar, r, g, b)
    tintNineSlice(foreverBagsBar, r, g, b)
    tintNineSlice(bonusFrame, r, g, b)
    for _, d in ipairs(foreverDividers) do d:SetVertexColor(r, g, b, 1); d:Hide() end

    local barRect = screenRect(barArtParent) or screenRect(MainMenuBar)
    local barScale = (barArtParent and barArtParent:GetEffectiveScale()) or (MainMenuBar and MainMenuBar:GetEffectiveScale()) or 1
    if barScale <= 0 then barScale = 1 end
    local function toLocal(sr)
        return {
            l = (sr.l - barRect.l) / barScale,
            r = (sr.r - barRect.l) / barScale,
            b = (sr.b - barRect.b) / barScale,
            t = (sr.t - barRect.b) / barScale,
        }
    end
    local fences = {}
    if barRect then
        for _, name in ipairs({ "MainMenuExpBar", "MainMenuBarMaxLevelBar", "ReputationWatchBar" }) do
            local fence = _G[name]
            local sr = fence and fence:IsShown() and screenRect(fence)
            if sr then fences[#fences + 1] = toLocal(sr) end
        end
    end
    local function clampTop(top, contentTop, left, right)
        for _, fence in ipairs(fences) do
            if fence.l < right and fence.r > left and fence.b >= contentTop - 1 then
                top = math.min(top, fence.b + 2)
            end
        end
        return top
    end

    local count = mainBarCount()
    local btnRects, actL, actB, actR, actT, singleRow = {}, nil, nil, nil, nil, true
    if barRect then
        for i = 1, count do
            local sr = screenRect(_G["ActionButton" .. i])
            if sr then
                local lr = toLocal(sr)
                btnRects[i] = lr
                actL = math.min(actL or math.huge, lr.l)
                actB = math.min(actB or math.huge, lr.b)
                actR = math.max(actR or -math.huge, lr.r)
                actT = math.max(actT or -math.huge, lr.t)
                if btnRects[1] and math.abs(lr.b - btnRects[1].b) >= 2 then singleRow = false end
            end
        end
    end

    local microL, microB, microR, microT
    if barRect then
        for _, name in ipairs(MICRO_BUTTON_NAMES) do
            local btn = _G[name]
            local sr = btn and btn:IsShown() and screenRect(btn)
            if sr then
                local s = btn:GetEffectiveScale() or 1
                local visB = sr.b + 2 * s
                local visT = math.min(sr.t, visB + 35 * s)
                local lr = toLocal({ l = sr.l, r = sr.r, b = visB, t = visT })
                microL = math.min(microL or math.huge, lr.l)
                microB = math.min(microB or math.huge, lr.b)
                microR = math.max(microR or -math.huge, lr.r)
                microT = math.max(microT or -math.huge, lr.t)
            end
        end
    end

    local bagsL, bagsB, bagsR, bagsT
    if barRect then
        for _, name in ipairs(BAG_BUTTON_NAMES) do
            local btn = _G[name]
            local sr = btn and btn:IsShown() and screenRect(btn)
            if sr then
                local lr = toLocal(sr)
                bagsL = math.min(bagsL or math.huge, lr.l)
                bagsB = math.min(bagsB or math.huge, lr.b)
                bagsR = math.max(bagsR or -math.huge, lr.r)
                bagsT = math.max(bagsT or -math.huge, lr.t)
            end
        end
    end

    local frameLeft, frameBottom, frameRight, frameTop
    local unified = false
    if barRect and actL then
        local microOnRow = not microL or (math.abs(microB - actB) < 12 and microL >= actR - 4 and microL - actR <= 60)
        local bagsOnRow = not bagsL or (math.abs(bagsB - actB) < 12 and bagsL >= (microR or actR) - 4
            and bagsL - (microR or actR) <= 60)
        unified = singleRow and count == 12 and not editSpot("MainMenuBar") and not editSpot("CharacterMicroButton")
            and not editSpot("MainMenuBarBackpackButton") and microOnRow and bagsOnRow
        if unified then
            frameLeft = actL - 6
            frameRight = (bagsR or microR or actR) + 6
            frameBottom = actB - 5
            frameTop = clampTop(actT + 4, actT, frameLeft, frameRight)
            placeNineSlice(foreverBar, barArtParent, frameLeft, frameBottom, frameRight, frameTop)
            showNineSlice(foreverBar, true)
            showNineSlice(foreverMicroBar, false)
            showNineSlice(foreverBagsBar, false)
        else
            frameLeft, frameRight, frameBottom = actL - 6, actR + 6, actB - 5
            frameTop = clampTop(actT + 4, actT, frameLeft, frameRight)
            placeNineSlice(foreverBar, barArtParent, frameLeft, frameBottom, frameRight, frameTop)
            showNineSlice(foreverBar, true)
            if microL then
                placeNineSlice(foreverMicroBar, barArtParent, microL - 5, microB - 4, microR + 5,
                    clampTop(microT + 4, microT, microL - 5, microR + 5))
                showNineSlice(foreverMicroBar, true)
            else
                showNineSlice(foreverMicroBar, false)
            end
            if bagsL then
                placeNineSlice(foreverBagsBar, barArtParent, bagsL - 5, bagsB - 4, bagsR + 5,
                    clampTop(bagsT + 4, bagsT, bagsL - 5, bagsR + 5))
                showNineSlice(foreverBagsBar, true)
            else
                showNineSlice(foreverBagsBar, false)
            end
        end
    else
        frameLeft, frameBottom, frameRight, frameTop = 2, -1, 1022 - (narrow.cut or 0), 42
        placeNineSlice(foreverBar, barArtParent, frameLeft, frameBottom, frameRight, frameTop)
        showNineSlice(foreverBar, true)
        showNineSlice(foreverMicroBar, false)
        showNineSlice(foreverBagsBar, false)
    end

    if barArtParent then
        for i = 1, count - 1 do
            local r1, r2, d = btnRects[i], btnRects[i + 1], foreverDividers[i]
            if r1 and r2 and d and math.abs(r1.b - r2.b) < 2 and r2.l - r1.r >= 2 then
                local midX = (r1.r + r2.l) / 2
                local dTop = math.min(frameTop - 2, math.max(r1.t, r2.t) + 2)
                local dBot = math.max(frameBottom + 2, math.min(r1.b, r2.b) - 2)
                if dTop > dBot then
                    d:ClearAllPoints()
                    d:SetPoint("TOPLEFT", barArtParent, "BOTTOMLEFT", midX - 5, dTop)
                    d:SetPoint("BOTTOMRIGHT", barArtParent, "BOTTOMLEFT", midX + 5, dBot)
                    d:Show()
                end
            end
        end
        if unified then
            if microL and microL - actR >= 4 and foreverDividers[12] then
                local midX = (actR + microL) / 2
                foreverDividers[12]:ClearAllPoints()
                foreverDividers[12]:SetPoint("TOPLEFT", barArtParent, "BOTTOMLEFT", midX - 5, frameTop - 2)
                foreverDividers[12]:SetPoint("BOTTOMRIGHT", barArtParent, "BOTTOMLEFT", midX + 5, frameBottom + 2)
                foreverDividers[12]:Show()
            end
            if bagsL and microR and bagsL - microR >= 4 and foreverDividers[13] then
                local midX = (microR + bagsL) / 2
                foreverDividers[13]:ClearAllPoints()
                foreverDividers[13]:SetPoint("TOPLEFT", barArtParent, "BOTTOMLEFT", midX - 5, frameTop - 2)
                foreverDividers[13]:SetPoint("BOTTOMRIGHT", barArtParent, "BOTTOMLEFT", midX + 5, frameBottom + 2)
                foreverDividers[13]:Show()
            end
        end
    end

    if bonusFrame and BonusActionBarFrame then
        if actL then
            placeNineSlice(bonusFrame, BonusActionBarFrame, actL - 6, actB - 5, actR + 6,
                clampTop(actT + 4, actT, actL - 6, actR + 6))
        else
            placeNineSlice(bonusFrame, BonusActionBarFrame, 2, -1, 512, 42)
        end
        showNineSlice(bonusFrame, true)
    end
end

ui.ActionBars.WingOutsets = wingOutsets
ui.ActionBars.wings = wings
ui.ActionBars.bonusWings = bonusWings
ui.ActionBars.LayoutWings = layoutWings
ui.ActionBars.LayoutForeverBars = layoutForeverBars
ui.ActionBars.foreverBar = foreverBar
ui.ActionBars.foreverMicroBar = foreverMicroBar
ui.ActionBars.foreverBagsBar = foreverBagsBar
ui.ActionBars.foreverDividers = foreverDividers
ui.ActionBars.bonusFrame = bonusFrame
ui.ActionBars.sideSlots = sideSlots
-- The XP and reputation bars come and go (level cap, watched faction); keep the backdrops off them. The client
-- re-anchors the reputation bar there (and moves frames in UIParent_ManageFramePositions): the Retail spot is set
-- again after it.
if ReputationWatchBar_Update then
    hooksecurefunc("ReputationWatchBar_Update", function()
        captureClientRep()
        applyRepBar()
        applyNarrow()
        layoutWings()
        layoutForeverBars()
    end)
end
-- No OnShow/OnHide hook on the XP bar: the client shows and hides it inside ReputationWatchBar_Update, so such a
-- hook would put the Retail anchor back before the client's own one is read above.
if UIParent_ManageFramePositions then hooksecurefunc("UIParent_ManageFramePositions", applyRepBar) end
ui.ActionBars.ApplyRepBar = applyRepBar
ui.ActionBars.ApplyNarrow = applyNarrow
ui.ActionBars.PagerCut = function() return narrow.cut end
ui.ActionBars.MicroBack = narrow.microBack
events:RegisterEvent("PLAYER_ENTERING_WORLD")

local function skinProgress(bar)
    if not bar then return end
    local border = bar:CreateTexture(nil, "ARTWORK")
    foreverFrame(border, bar)
    progressBorders[border] = true
end
skinProgress(ReputationWatchStatusBar)

-- No stance, form or stealth pages (like Bartender4 without stance paging). In a form the client's
-- BonusActionBar_OnEvent handles UPDATE_BONUS_ACTIONBAR by calling ShowBonusActionBar(), which shows
-- BonusActionBarFrame (BonusActionButton1..12 cover ActionButton1..12, and stock ACTIONBUTTON1..12 bindings press
-- the bonus buttons while BonusActionBarFrame IsShown).
-- In WoW 3.3.5a BonusActionBarFrame is only implicitly protected (via its child buttons), so SecureHandlerWrapScript
-- and restricted frame handles fail and cannot hide it in combat. Instead:
--  1. Unregister UPDATE_BONUS_ACTIONBAR from BonusActionBarFrame so form/stance/stealth/shadowform changes never
--     trigger ShowBonusActionBar() in combat (BonusActionButton1..12 keep their own UPDATE_BONUS_ACTIONBAR events).
--  2. Seat BonusActionBarFrame at BONUSACTIONBAR_YPOS (43) so possess ([bonusbar:5], mind control, Eye of Acherus)
--     still shows it directly over ActionButton1..12 without needing the slide-in animation.
--  3. Register Blizzard's direct visibility state driver ("[bonusbar:5] show; hide") on BonusActionBarFrame, which
--     runs through SecureStateDriverManager in combat without WrapScript or explicit protection.
--  4. Keep the out-of-combat backup hooks (OnShow, ShowBonusActionBar) as a safety net.
local BONUS_STATE = "[bonusbar:5] show; hide"
local bonusStats = { shows = 0, missed = 0, hidden = 0, driver = false, unregistered = false }
local function possessing() return GetBonusBarOffset and GetBonusBarOffset() == 5 end
local function seatBonusBar()
    local frame = BonusActionBarFrame
    if not frame or not frame.SetPoint then return end
    local point, rel, relPoint, x = frame.GetPoint and frame:GetPoint(1)
    local y = BONUSACTIONBAR_YPOS or 43
    frame:ClearAllPoints()
    if point == "TOPLEFT" and rel and relPoint == "BOTTOMLEFT" then
        frame:SetPoint(point, rel, relPoint, x or BONUSACTIONBAR_XPOS or 4, y)
    else
        frame:SetPoint("TOPLEFT", frame:GetParent() or MainMenuBar, "BOTTOMLEFT", BONUSACTIONBAR_XPOS or 4, y)
    end
end
local function hideBonus()
    local frame = BonusActionBarFrame
    if not frame then return end
    if frame:IsShown() and not possessing() then
        frame:Hide()
        bonusStats.hidden = bonusStats.hidden + 1
    end
    seatBonusBar()
end
local function setupBonusBar()
    local frame = BonusActionBarFrame
    if not frame or bonusStats.setup then return end
    bonusStats.setup = true
    if frame.UnregisterEvent then
        frame:UnregisterEvent("UPDATE_BONUS_ACTIONBAR")
        bonusStats.unregistered = true
    end
    seatBonusBar()
    if RegisterStateDriver then
        local ok, err = pcall(RegisterStateDriver, frame, "visibility", BONUS_STATE)
        if ok then
            bonusStats.driver = true
        else
            bonusStats.error = tostring(err)
        end
    else
        bonusStats.error = "RegisterStateDriver missing"
    end
    -- Backup, after any direct Show(): still shown outside possess is hidden out of combat, or once combat ends.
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

-- /fuibonus: what the bonus bar, its event registration and its visibility driver say.
SLASH_FOREVERUIBONUS1 = "/fuibonus"
SlashCmdList.FOREVERUIBONUS = function()
    local frame = BonusActionBarFrame
    if not frame then print("FUI bonus: no BonusActionBarFrame") return end
    local function yes(value) return value and "yes" or "no" end
    local protected, explicit = frame:IsProtected()
    print("FUI bonus: shown", yes(frame:IsShown()), "visible", yes(frame:IsVisible()),
        "protected", yes(protected), "explicit", yes(explicit), "offset", tostring(GetBonusBarOffset()),
        "combat", yes(InCombatLockdown()))
    print("FUI bonus: event", yes(frame.IsEventRegistered and frame:IsEventRegistered("UPDATE_BONUS_ACTIONBAR")),
        "driver", yes(bonusStats.driver), "state", tostring(frame.GetAttribute and frame:GetAttribute("state-visibility")),
        "error", tostring(bonusStats.error))
    print("FUI bonus: OnShow", bonusStats.shows, "missed", bonusStats.missed, "hidden by backup", bonusStats.hidden)
end
