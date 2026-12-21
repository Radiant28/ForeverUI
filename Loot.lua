local _, ui = ...
local max, min, floor = math.max, math.min, math.floor
local keepRowsOnTop     -- defined below; the button hook needs it first
local art = LootFrame.RetailArt

-- WoW Forever look of the loot rows (Art/Forever/Loot-Atlas.tga, cut from the Forever lootframe sheet):
-- card background, hover glow, card outline (item quality colour) and a dim outline for locked
-- slots, plus a soft shade over the lower half of the window. lootForeverCards off brings back the
-- client's own card textures.
local ART_ROOT = "Interface\\AddOns\\ForeverUI\\Art\\Forever\\"
local ATLAS = ART_ROOT .. "Loot-Atlas.tga"
local METAL, METAL_H, METAL_V = ART_ROOT .. "Window-Metal", ART_ROOT .. "Window-MetalH", ART_ROOT .. "Window-MetalV"
local GROUND_TEX = ART_ROOT .. "Window-InsetGround"
local CLOSE_TEX = ART_ROOT .. "Window-Close"
local SLOT_TEX = ART_ROOT .. "Slot-Frame"

local SHEET_W, SHEET_H = 1024, 512
local CARD_FRAME_ATLAS_SIZE = 512
local INSET_X0, INSET_Y0, INSET_X1, INSET_Y1, INSET_CORNER = 352, 0, 459, 109, 24
local CARD_CORNER_SIZE = 12
local CORNERS = {
    TopLeft     = { 213, 22, 384, 192 },
    TopRight    = { 192, 214, 384, 384 },
    BottomLeft  = { 21, 0, 192, 197 },
    BottomRight = { 0, 202, 192, 399 },
}
local EDGES = {
    Top    = { METAL_H, 224, 289, 256, 512 },
    Bottom = { METAL_H, 169, 197, 256, 512 },
    Left   = { METAL_V, 21, 42, 512, 256 },
    Right  = { METAL_V, 362, 384, 512, 256 },
}
local CHROME_SCALE = 0.45
local OUTSET_X, OUTSET_TOP, OUTSET_BOTTOM = 5, 6, 6
local GROUND_SIDE, GROUND_TOP, GROUND_BOTTOM = 12, 40, 12
local HEADER_CENTER, TITLE_NUDGE = 31, 1
local CLOSE_SIZE, CLOSE_X, CLOSE_Y = 56, -2, -1
local SLOT_OUTSET = 2

local function closeCoords(cell)
    local cx, cy = (cell % 2) * 128, floor(cell / 2) * 128
    return (cx + 4) / 256, (cx + 125) / 256, (cy + 2) / 256, (cy + 122) / 256
end

local function layoutChrome(w, h, s)
    s = s or CHROME_SCALE
    local pieces = {}
    local fullLeftW = (CORNERS.TopLeft[3] - CORNERS.TopLeft[1]) * s
    local fullRightW = (CORNERS.TopRight[3] - CORNERS.TopRight[1]) * s
    local fullTopH = (CORNERS.TopLeft[4] - CORNERS.TopLeft[2]) * s
    local fullBotH = (CORNERS.BottomLeft[4] - CORNERS.BottomLeft[2]) * s

    local leftW, rightW = fullLeftW, fullRightW
    if w < fullLeftW + fullRightW then
        leftW = min(fullLeftW, w * (fullLeftW / (fullLeftW + fullRightW)))
        rightW = w - leftW
    end
    local topH, botH = fullTopH, fullBotH
    if h < fullTopH + fullBotH then
        topH = min(fullTopH, max(65 * s, h * 0.55))
        if topH > h then topH = h end
        botH = h - topH
    end

    local cTL, cTR = CORNERS.TopLeft, CORNERS.TopRight
    local cBL, cBR = CORNERS.BottomLeft, CORNERS.BottomRight
    local function uv(v) return max(0, min(1, v)) end
    if topH > 0.01 and leftW > 0.01 then
        pieces[#pieces + 1] = { name = "TopLeft", file = METAL, x = 0, y = 0, w = leftW, h = topH,
            l = uv(cTL[1] / SHEET_W), r = uv((cTL[1] + leftW / s) / SHEET_W),
            t = uv(cTL[2] / SHEET_H), b = uv((cTL[2] + topH / s) / SHEET_H) }
    end
    if topH > 0.01 and rightW > 0.01 then
        pieces[#pieces + 1] = { name = "TopRight", file = METAL, x = w - rightW, y = 0, w = rightW, h = topH,
            l = uv((cTR[3] - rightW / s) / SHEET_W), r = uv(cTR[3] / SHEET_W),
            t = uv(cTR[2] / SHEET_H), b = uv((cTR[2] + topH / s) / SHEET_H) }
    end
    if botH > 0.01 and leftW > 0.01 then
        pieces[#pieces + 1] = { name = "BottomLeft", file = METAL, x = 0, y = h - botH, w = leftW, h = botH,
            l = uv(cBL[1] / SHEET_W), r = uv((cBL[1] + leftW / s) / SHEET_W),
            t = uv((cBL[4] - botH / s) / SHEET_H), b = uv(cBL[4] / SHEET_H) }
    end
    if botH > 0.01 and rightW > 0.01 then
        pieces[#pieces + 1] = { name = "BottomRight", file = METAL, x = w - rightW, y = h - botH, w = rightW, h = botH,
            l = uv((cBR[3] - rightW / s) / SHEET_W), r = uv(cBR[3] / SHEET_W),
            t = uv((cBR[4] - botH / s) / SHEET_H), b = uv(cBR[4] / SHEET_H) }
    end

    local function emitEdge(side, from, to)
        local e = EDGES[side]
        local band = (e[3] - e[2]) * s
        local horizontal = side == "Top" or side == "Bottom"
        local step = (horizontal and e[4] or e[5]) * s
        local pos = from
        while to - pos > 0.01 do
            local len = min(step, to - pos)
            local p = { name = side, file = e[1] }
            if horizontal then
                p.x, p.w, p.h = pos, len, band
                p.y = side == "Top" and 0 or h - band
                p.l, p.r, p.t, p.b = 0, len / step, e[2] / e[5], e[3] / e[5]
            else
                p.y, p.h, p.w = pos, len, band
                p.x = side == "Left" and 0 or w - band
                p.l, p.r, p.t, p.b = e[2] / e[4], e[3] / e[4], 0, len / step
            end
            pieces[#pieces + 1] = p
            pos = pos + len
        end
    end

    if w - (leftW + rightW) > 0.01 then
        emitEdge("Top", leftW, w - rightW)
        emitEdge("Bottom", leftW, w - rightW)
    end
    if h - (topH + botH) > 0.01 then
        emitEdge("Left", topH, h - botH)
        emitEdge("Right", topH, h - botH)
    end

    local gx, gy = GROUND_SIDE * s, GROUND_TOP * s
    return pieces, { x = gx, y = gy, w = max(w - 2 * gx, 1), h = max(h - gy - GROUND_BOTTOM * s, 1) }
end

local cells = {
    bg = { 0, 300, 0, 78 }, glow = { 0, 300, 78, 156 }, stroke = { 0, 300, 156, 234 }, strokeDim = { 0, 300, 234, 312 },
    shade = { 0, 512, 320, 472 },
}
local CARD_TINT = { 1, 0.86, 0.7 }
local BORDER_TINT = { 0.86, 0.68, 0.45 }
local GLOW_TINT = { 1, 0.83, 0.55 }

local function setting(key)
    local value = ui.Settings()[key]
    if value == nil then return true end
    return value and true or false
end

local originals = {}
local function setCell(region, name)
    if not region then return end
    if not originals[region] then originals[region] = { region:GetTexture(), region:GetTexCoord() } end
    local c = cells[name]
    region:SetTexture(ATLAS)
    region:SetTexCoord(c[1] / 512, c[2] / 512, c[3] / 512, c[4] / 512)
end
local function restore(region)
    local saved = region and originals[region]
    if not saved then return end
    region:SetTexture(saved[1])
    if saved[2] then region:SetTexCoord(unpack(saved, 2)) end
    originals[region] = nil
end

local function slotQualityInfo(button)
    local quality, locked = button and button.quality, false
    if button and button.slot and GetLootSlotInfo then
        local _, _, _, slotQuality, slotLocked = GetLootSlotInfo(button.slot)
        if slotQuality ~= nil then quality = slotQuality end
        locked = slotLocked and true or false
    end
    local isCoin = button and button.slot and LootSlotIsCoin and LootSlotIsCoin(button.slot)
    return quality, locked, (quality == 0) and not isCoin
end

local function skinIconRim(button, isPoor)
    if not button then return end
    if isPoor == nil then
        local _, _, poor = slotQualityInfo(button)
        isPoor = poor
    end
    local buttonName = button.GetName and button:GetName()
    local icon = buttonName and _G[buttonName .. "IconTexture"]
    if setting("lootForeverFrame") and icon and not isPoor then
        if not button.foreverIconRim then
            local rim = button:CreateTexture(nil, "OVERLAY")
            rim:SetTexture(SLOT_TEX)
            rim:SetTexCoord(4 / 128, 108 / 128, 4 / 128, 110 / 128)
            rim:SetPoint("TOPLEFT", icon, "TOPLEFT", -SLOT_OUTSET, SLOT_OUTSET)
            rim:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", SLOT_OUTSET, -SLOT_OUTSET)
            button.foreverIconRim = rim
        end
        button.foreverIconRim:Show()
    elseif button.foreverIconRim then
        button.foreverIconRim:Hide()
    end
end

local function ensureCardFrame(button, anchor)
    if button.foreverCardFrame then return button.foreverCardFrame end
    local c = INSET_CORNER
    local cs = CARD_CORNER_SIZE
    local x0, y0, x1, y1 = INSET_X0, INSET_Y0, INSET_X1, INSET_Y1
    local slices = {
        { x0, y0, x0 + c, y0 + c, { "TOPLEFT", "TOPLEFT", 0, 0 } },
        { x1 - c, y0, x1, y0 + c, { "TOPRIGHT", "TOPRIGHT", 0, 0 } },
        { x0, y1 - c, x0 + c, y1, { "BOTTOMLEFT", "BOTTOMLEFT", 0, 0 } },
        { x1 - c, y1 - c, x1, y1, { "BOTTOMRIGHT", "BOTTOMRIGHT", 0, 0 } },
        { x0 + c, y0, x1 - c, y0 + c, { "TOPLEFT", "TOPLEFT", cs, 0 }, { "BOTTOMRIGHT", "TOPRIGHT", -cs, -cs } },
        { x0 + c, y1 - c, x1 - c, y1, { "BOTTOMLEFT", "BOTTOMLEFT", cs, 0 }, { "TOPRIGHT", "BOTTOMRIGHT", -cs, cs } },
        { x0, y0 + c, x0 + c, y1 - c, { "TOPLEFT", "TOPLEFT", 0, -cs }, { "BOTTOMRIGHT", "BOTTOMLEFT", cs, cs } },
        { x1 - c, y0 + c, x1, y1 - c, { "TOPRIGHT", "TOPRIGHT", 0, -cs }, { "BOTTOMLEFT", "BOTTOMRIGHT", -cs, cs } },
    }
    local pieces = {}
    for i, sl in ipairs(slices) do
        local tex = button:CreateTexture(nil, "BORDER")
        tex:SetTexture(ATLAS)
        tex:SetTexCoord(sl[1] / CARD_FRAME_ATLAS_SIZE, sl[3] / CARD_FRAME_ATLAS_SIZE,
            sl[2] / CARD_FRAME_ATLAS_SIZE, sl[4] / CARD_FRAME_ATLAS_SIZE)
        for k = 5, 6 do
            local a = sl[k]
            if a then tex:SetPoint(a[1], anchor, a[2], a[3], a[4]) end
        end
        if not sl[6] then
            tex:SetWidth(cs)
            tex:SetHeight(cs)
        end
        pieces[i] = tex
    end
    button.foreverCardFrame = pieces
    return pieces
end

local function setCardFrame(button, anchor, show, r, g, b, a)
    if not show then
        if button and button.foreverCardFrame then
            for _, tex in ipairs(button.foreverCardFrame) do tex:Hide() end
        end
        return
    end
    local pieces = ensureCardFrame(button, anchor)
    for _, tex in ipairs(pieces) do
        tex:SetVertexColor(r, g, b, a or 1)
        tex:Show()
    end
end

local function skinCard(button)
    local quality, locked, isPoor = slotQualityInfo(button)
    skinIconRim(button, isPoor)
    local card = button and button.RetailCard
    if not card then return end
    if not setting("lootForeverCards") then
        setCardFrame(button, nil, false)
        restore(card.Bg)
        restore(card.Border)
        restore(card.Highlight)
        if card.Border.SetAlpha then card.Border:SetAlpha(1) end
        card.Border:SetVertexColor(0.82, 0.64, 0.43)
        card.Highlight:SetVertexColor(unpack(GLOW_TINT))
        return
    end
    setCell(card.Bg, "bg")
    setCell(card.Highlight, "glow")
    if card.Border.SetAlpha then card.Border:SetAlpha(0) end
    local anchor = card.Border or card.Bg
    if isPoor then
        setCardFrame(button, nil, false)
        card.Bg:SetVertexColor(CARD_TINT[1] * 0.72, CARD_TINT[2] * 0.72, CARD_TINT[3] * 0.72, 0.85)
    else
        local color = setting("lootQualityBorder") and quality and quality >= 2 and ITEM_QUALITY_COLORS
            and ITEM_QUALITY_COLORS[quality]
        local frameAlpha = locked and 0.55 or 1
        if color then
            setCardFrame(button, anchor, true, color.r * 0.85 + 0.15, color.g * 0.85 + 0.15, color.b * 0.85 + 0.15,
                frameAlpha)
            -- a hint of the quality colour in the card, mostly the warm Forever brown
            card.Bg:SetVertexColor(CARD_TINT[1] * 0.75 + color.r * 0.25, CARD_TINT[2] * 0.75 + color.g * 0.25,
                CARD_TINT[3] * 0.75 + color.b * 0.25, 1)
        else
            setCardFrame(button, anchor, true, 0.95, 0.80, 0.58, frameAlpha)
            card.Bg:SetVertexColor(CARD_TINT[1], CARD_TINT[2], CARD_TINT[3], 1)
        end
    end
    card.Highlight:SetVertexColor(unpack(GLOW_TINT))
end

local shade, chrome, ground
local chromeTex, fadedRegions, savedTitle = {}, {}, nil
local frameActive = false
local skinnedClose, closeFace, closeGlow, closeFaded, closePoints, closeSize = nil, nil, nil, {}, nil, nil

local function fadeRegion(region)
    if not region or not region.SetAlpha then return end
    if fadedRegions[region] == nil then
        fadedRegions[region] = region.GetAlpha and region:GetAlpha() or 1
    end
    region:SetAlpha(0)
end

local function restoreRegions()
    for region, alpha in pairs(fadedRegions) do
        if region.SetAlpha then region:SetAlpha(alpha) end
        fadedRegions[region] = nil
    end
end

local function findCloseIn(frame, depth)
    if not frame or depth > 2 or not frame.GetChildren then return end
    for _, child in ipairs({ frame:GetChildren() }) do
        if child.GetObjectType and child:GetObjectType() == "Button" then
            local childName = child.GetName and child:GetName()
            if type(childName) == "string" and childName:find("CloseButton$") then return child end
            local normal = child.GetNormalTexture and child:GetNormalTexture()
            local path = normal and normal.GetTexture and normal:GetTexture()
            if type(path) == "string" and path:lower():find("ui%-panel%-minimizebutton%-up") then
                return child
            end
        end
        local found = findCloseIn(child, depth + 1)
        if found then return found end
    end
end

local function isFrame(v)
    return type(v) == "table" and v.CreateTexture ~= nil
end

local function findCloseButton()
    if isFrame(art and art.CloseButton) then return art.CloseButton end
    if isFrame(art and art.MetalBorder and art.MetalBorder.CloseButton) then return art.MetalBorder.CloseButton end
    if isFrame(LootFrame.CloseButton) then return LootFrame.CloseButton end
    if isFrame(_G.LootFrameCloseButton) then return _G.LootFrameCloseButton end
    return findCloseIn(art, 0) or findCloseIn(LootFrame, 0)
end

local function skinCloseButton(button)
    if not isFrame(button) or not chrome then return end
    skinnedClose = button
    if not closeFace then
        local face = button:CreateTexture(nil, "ARTWORK")
        face:SetTexture(CLOSE_TEX)
        local glow = button:CreateTexture(nil, "HIGHLIGHT")
        glow:SetTexture(CLOSE_TEX)
        glow:SetTexCoord(closeCoords(2))
        glow:SetBlendMode("ADD")
        closeFace, closeGlow = face, glow
        if button.HookScript then
            button:HookScript("OnMouseDown", function() if frameActive then face:SetTexCoord(closeCoords(1)) end end)
            button:HookScript("OnMouseUp", function() if frameActive then face:SetTexCoord(closeCoords(0)) end end)
            button:HookScript("OnLeave", function() if frameActive then face:SetTexCoord(closeCoords(0)) end end)
        end
    end
    for _, region in ipairs({ button:GetRegions() }) do
        if region.IsObjectType and region:IsObjectType("Texture") and region ~= closeFace and region ~= closeGlow then
            if closeFaded[region] == nil then
                closeFaded[region] = region.GetAlpha and region:GetAlpha() or 1
            end
            region:SetAlpha(0)
        end
    end
    if not closePoints and button.GetNumPoints and button.GetPoint then
        closePoints = {}
        for i = 1, button:GetNumPoints() do closePoints[i] = { button:GetPoint(i) } end
        closeSize = { button.GetWidth and button:GetWidth() or 32, button.GetHeight and button:GetHeight() or 32 }
    end
    local size = CLOSE_SIZE * CHROME_SCALE
    if button.ClearAllPoints and button.SetPoint then
        button:ClearAllPoints()
        button:SetPoint("TOPRIGHT", chrome, "TOPRIGHT", CLOSE_X, CLOSE_Y)
    end
    if button.SetWidth then button:SetWidth(size) end
    if button.SetHeight then button:SetHeight(size) end
    for _, tex in ipairs({ closeFace, closeGlow }) do
        if tex.ClearAllPoints and tex.SetPoint then
            tex:ClearAllPoints()
            tex:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
            tex:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 0, 0)
        end
    end
    local on = not button.IsEnabled or button:IsEnabled()
    closeFace:SetTexCoord(closeCoords((on and on ~= 0) and 0 or 3))
    closeFace:Show()
    closeGlow:Show()
end

local function restoreCloseButton()
    if closeFace then closeFace:Hide() end
    if closeGlow then closeGlow:Hide() end
    for region, alpha in pairs(closeFaded) do
        if region.SetAlpha then region:SetAlpha(alpha) end
        closeFaded[region] = nil
    end
    if skinnedClose and closePoints and skinnedClose.ClearAllPoints and skinnedClose.SetPoint then
        skinnedClose:ClearAllPoints()
        for _, p in ipairs(closePoints) do skinnedClose:SetPoint(p[1], p[2], p[3], p[4], p[5]) end
        if closeSize then
            if skinnedClose.SetWidth and closeSize[1] then skinnedClose:SetWidth(closeSize[1]) end
            if skinnedClose.SetHeight and closeSize[2] then skinnedClose:SetHeight(closeSize[2]) end
        end
    end
end

local function styleTitle()
    local title = art and art.MetalBorder and art.MetalBorder.TitleText
    if not title then return end
    title:SetTextColor(1, 0.82, 0.46)
    if frameActive and chrome then
        if not savedTitle and title.GetNumPoints and title.GetPoint then
            local pts = {}
            for i = 1, title:GetNumPoints() do pts[i] = { title:GetPoint(i) } end
            savedTitle = {
                points = pts,
                jh = title.GetJustifyH and title:GetJustifyH() or nil,
                jv = title.GetJustifyV and title:GetJustifyV() or nil,
            }
        end
        if title.ClearAllPoints and title.SetPoint then
            title:ClearAllPoints()
            title:SetPoint("CENTER", chrome, "TOP", 0, -(HEADER_CENTER * CHROME_SCALE + TITLE_NUDGE))
        end
        if title.SetJustifyH then title:SetJustifyH("CENTER") end
        if title.SetJustifyV then title:SetJustifyV("MIDDLE") end
    elseif savedTitle then
        if title.ClearAllPoints and title.SetPoint then
            title:ClearAllPoints()
            for _, p in ipairs(savedTitle.points) do title:SetPoint(p[1], p[2], p[3], p[4], p[5]) end
        end
        if title.SetJustifyH and savedTitle.jh then title:SetJustifyH(savedTitle.jh) end
        if title.SetJustifyV and savedTitle.jv then title:SetJustifyV(savedTitle.jv) end
        savedTitle = nil
    end
end

local function updateShade()
    if not shade or not art then return end
    shade:ClearAllPoints()
    local target = (frameActive and ground) or art.Bg
    if target then
        shade:SetPoint("TOPLEFT", target, "LEFT", 0, 0)
        shade:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", 0, 0)
    end
    if setting("lootForeverCards") then
        local c = cells.shade
        shade:SetTexture(ATLAS)
        shade:SetTexCoord(c[1] / 512, c[2] / 512, c[3] / 512, c[4] / 512)
        shade:SetAlpha(0.45)
        shade:Show()
    else
        shade:Hide()
    end
end

local function updateChrome(explicitW, explicitH)
    if not (frameActive and chrome and art) then return end
    local w = explicitW or (chrome.GetWidth and chrome:GetWidth()) or 0
    local h = explicitH or (chrome.GetHeight and chrome:GetHeight()) or 0
    if (w <= 0 or h <= 0) and art.GetWidth and art.GetHeight then
        local aw, ah = art:GetWidth() or 0, art:GetHeight() or 0
        if aw > 0 and ah > 0 then
            w, h = aw + 2 * OUTSET_X, ah + OUTSET_TOP + OUTSET_BOTTOM
        end
    end
    if w > 0 and h > 0 then
        local pieces, g = layoutChrome(w, h, CHROME_SCALE)
        for i, p in ipairs(pieces) do
            local tex = chromeTex[i]
            if not tex then
                tex = chrome:CreateTexture(nil, "ARTWORK")
                chromeTex[i] = tex
            end
            tex:SetTexture(p.file)
            tex:SetTexCoord(p.l, p.r, p.t, p.b)
            tex:ClearAllPoints()
            tex:SetPoint("TOPLEFT", chrome, "TOPLEFT", p.x, -p.y)
            tex:SetWidth(p.w)
            tex:SetHeight(p.h)
            tex:Show()
        end
        for i = #pieces + 1, #chromeTex do chromeTex[i]:Hide() end
        if ground then
            ground:ClearAllPoints()
            ground:SetPoint("TOPLEFT", chrome, "TOPLEFT", g.x, -g.y)
            ground:SetWidth(g.w)
            ground:SetHeight(g.h)
        end
    end
    styleTitle()
    updateShade()
end

local function ensureChrome()
    if chrome or not art then return end
    ground = art:CreateTexture(nil, "BACKGROUND")
    if ground.SetDrawLayer then ground:SetDrawLayer("BACKGROUND", -8) end
    ground:SetTexture("Interface\\Buttons\\WHITE8X8")
    ground:SetVertexColor(0.085, 0.09, 0.10, 0.86)
    ground:Hide()

    chrome = CreateFrame("Frame", "ForeverStockUILootChrome", art)
    chrome:EnableMouse(false)
    chrome:SetPoint("TOPLEFT", art, "TOPLEFT", -OUTSET_X, OUTSET_TOP)
    chrome:SetPoint("BOTTOMRIGHT", art, "BOTTOMRIGHT", OUTSET_X, -OUTSET_BOTTOM)
    chrome:SetFrameLevel(art:GetFrameLevel())
    chrome:SetScript("OnSizeChanged", function(_, w, h)
        if frameActive then updateChrome(w, h) end
        if ui.EditMode and ui.EditMode.IsOpen and ui.EditMode.IsOpen() and ui.EditMode.RefreshEntry then
            ui.EditMode.RefreshEntry("LootFrame")
        end
    end)
    chrome:Hide()
end

local function applyFrame()
    if not art then return end
    if not shade then
        shade = art:CreateTexture(nil, "BORDER")
    end
    local wantFrame = setting("lootForeverFrame")
    if wantFrame then
        frameActive = true
        ensureChrome()
        fadeRegion(art.Bg)
        if art.GetRegions then
            for _, region in ipairs({ art:GetRegions() }) do
                if region.IsObjectType and region:IsObjectType("Texture")
                    and region ~= ground and region ~= shade then
                    fadeRegion(region)
                end
            end
        end
        if art.MetalBorder and art.MetalBorder.GetRegions then
            for _, region in ipairs({ art.MetalBorder:GetRegions() }) do
                if region.IsObjectType and region:IsObjectType("Texture") then fadeRegion(region) end
            end
        end
        chrome:SetFrameLevel(art:GetFrameLevel())
        ground:Show()
        chrome:Show()
        updateChrome()
        skinCloseButton(findCloseButton())
    else
        frameActive = false
        if chrome then chrome:Hide() end
        if ground then ground:Hide() end
        restoreRegions()
        restoreCloseButton()
        if art.Bg then art.Bg:SetTexture(0.12, 0.078, 0.045, 0.97) end
        if art.MetalBorder and art.MetalBorder.GetRegions then
            for _, region in ipairs({ art.MetalBorder:GetRegions() }) do
                if region.IsObjectType and region:IsObjectType("Texture") then region:SetVertexColor(1, 0.84, 0.65) end
            end
        end
        styleTitle()
    end
    updateShade()
end

local function apply()
    applyFrame()
    for index = 1, LOOTFRAME_NUMBUTTONS do
        local button = _G["LootButton" .. index]
        if button and button.RetailIconHover then button.RetailIconHover:SetVertexColor(1, 0.76, 0.40) end
        skinCard(button)
    end
    if keepRowsOnTop then keepRowsOnTop() end
    if ui.EditMode and ui.EditMode.IsOpen and ui.EditMode.IsOpen() and ui.EditMode.RefreshEntry then
        ui.EditMode.RefreshEntry("LootFrame")
    end
end
ui.Loot = {
    Apply = apply, cells = cells, atlas = ATLAS,
    LayoutChrome = layoutChrome, Chrome = function() return chrome, ground end,
}
apply()

if art then
    hooksecurefunc("LootFrame_UpdateButton", function(index)
        local button = _G["LootButton" .. index]
        local card = button and button.RetailCard
        if not (card and button:IsShown() and button.slot) then return end
        if keepRowsOnTop then keepRowsOnTop() end
    if ui.EditMode and ui.EditMode.IsOpen and ui.EditMode.IsOpen() and ui.EditMode.RefreshEntry then
        ui.EditMode.RefreshEntry("LootFrame")
    end
        if setting("lootForeverCards") then
            skinCard(button)    -- the client may reset textures and colours on every update
            return
        end
        skinIconRim(button)
        -- Client cards: warm the colour the client set; skip if it is still our own, or it darkens on every update.
        local r, g, b, a = card.Bg:GetVertexColor()
        local tint = card.foreverTint
        if tint and math.abs(tint[1] - r) < 0.01 and math.abs(tint[2] - g) < 0.01 and math.abs(tint[3] - b) < 0.01 then
            return
        end
        g, b = g * 0.83, b * 0.65
        card.foreverTint = { r, g, b }
        card.Bg:SetVertexColor(r, g, b, a)
    end)
end

-- Items the character cannot use get a red icon (ItemUsability.lua); the client may reset the icon on
-- every update, so it is painted again after each one.
local function paintRow(index)
    local U = ui.ItemUsability
    local button = _G["LootButton" .. index]
    local icon = _G["LootButton" .. index .. "IconTexture"]
    if not (U and button and icon) then return end
    local link = button:IsShown() and button.slot and GetLootSlotLink and GetLootSlotLink(button.slot)
    local verdict = link and U.CannotUse(link)
    if verdict == nil and link then
        U.Retry("loot", function()
            for i = 1, LOOTFRAME_NUMBUTTONS do paintRow(i) end
        end)
    end
    U.Paint(icon, verdict == true)
end
if LootFrame_UpdateButton then hooksecurefunc("LootFrame_UpdateButton", paintRow) end
if ui.ItemUsability then
    ui.ItemUsability.OnChange(function()
        if LootFrame:IsShown() then for i = 1, LOOTFRAME_NUMBUTTONS do paintRow(i) end end
    end)
end
ui.Loot.PaintUnusable = paintRow

local rows = {}
local flyouts = {}
local closedAt, lastFlyout, backgroundAlpha
local openAlpha, revealElapsed
local function duration()
    local value = ui.Settings().lootFadeDuration
    return type(value) == "number" and value > 0.1 and value or 0.3
end
local fadingArt
local fadingRegions = {}
-- Strata and level of the retail art and every frame inside it, saved before the art is lent to the
-- fading background. Levels are kept relative to LootFrame: it is a toplevel window and the client
-- changes its level when it opens, so an absolute level restored later could lift the opaque art
-- background over the loot rows (the rows were still clickable through it, but invisible).
local savedLayers = {}
local background = CreateFrame("Frame", nil, UIParent)
background:SetAllPoints(LootFrame)
background:SetFrameStrata("HIGH")
background:Hide()

local function finishBackground()
    background:Hide()
    background:SetScript("OnUpdate", nil)
    if fadingArt then
        fadingArt:SetParent(LootFrame)
        for index, saved in ipairs(savedLayers) do
            saved[1]:SetFrameStrata(saved[2])
            saved[1]:SetFrameLevel(max(0, LootFrame:GetFrameLevel() + saved[3]))
            savedLayers[index] = nil
        end
        fadingArt = nil
    end
    for index, region in ipairs(fadingRegions) do
        region:SetParent(LootFrame)
        fadingRegions[index] = nil
    end
end

local function rememberLayers(frame)
    savedLayers[#savedLayers + 1] = { frame, frame:GetFrameStrata(), frame:GetFrameLevel() - LootFrame:GetFrameLevel() }
    for _, child in ipairs({ frame:GetChildren() }) do rememberLayers(child) end
end

-- The loot rows must be drawn over the retail art (its background is opaque).
function keepRowsOnTop()
    local art = LootFrame.RetailArt
    if not art or art:GetParent() ~= LootFrame then return end
    if art:GetFrameStrata() ~= LootFrame:GetFrameStrata() then art:SetFrameStrata(LootFrame:GetFrameStrata()) end
    local level = art:GetFrameLevel()
    if chrome then
        if chrome:GetFrameStrata() ~= art:GetFrameStrata() then chrome:SetFrameStrata(art:GetFrameStrata()) end
        chrome:SetFrameLevel(level)
    end
    for index = 1, LOOTFRAME_NUMBUTTONS do
        local button = _G["LootButton" .. index]
        if button and button:GetFrameStrata() == art:GetFrameStrata() and button:GetFrameLevel() <= level then
            button:SetFrameLevel(level + 2)
        end
    end
    for _, extra in ipairs({ skinnedClose, LootFrameUpButton, LootFrameDownButton }) do
        if extra and extra.GetFrameStrata and extra.GetFrameLevel
            and extra:GetFrameStrata() == art:GetFrameStrata() and extra:GetFrameLevel() <= level then
            extra:SetFrameLevel(level + 2)
        end
    end
end
keepRowsOnTop()

local function moveBackground()
    background:SetScale(LootFrame:GetEffectiveScale() / UIParent:GetEffectiveScale())
    background:SetFrameStrata(LootFrame:GetFrameStrata())
    if fadingArt then return end    -- still lent from the previous close
    local art = LootFrame.RetailArt
    if art and art:IsShown() then
        -- The client fits this frame to the visible loot rows and anchors it to LootFrame.
        for index = #savedLayers, 1, -1 do savedLayers[index] = nil end
        rememberLayers(art)
        fadingArt = art
        art:SetParent(background)
        return
    end
    for _, region in ipairs({ LootFrame:GetRegions() }) do
        if region:IsShown() and region:GetAlpha() > 0 then
            fadingRegions[#fadingRegions + 1] = region
            region:SetParent(background)
        end
    end
end

local function fadeAlpha(elapsed)
    local fade = math.max(0, (elapsed - 0.1) / (duration() - 0.1))
    return 1 - fade^2
end

local function restoreOpenAlpha()
    if openAlpha then
        LootFrame:SetAlpha(openAlpha)
        openAlpha = nil
    end
end

local function captureRows()
    rows = {}
    closedAt = nil
    if not LootFrame:IsVisible() then return end

    for index = 1, LOOTFRAME_NUMBUTTONS do
        local prefix = "LootButton" .. index
        local button = _G[prefix]
        if button:IsShown() and button.slot then
            local x, y = button:GetLeft(), button:GetTop()
            local icon = _G[prefix .. "IconTexture"]:GetTexture()
            local text = _G[prefix .. "Text"]:GetText()
            if x and y and icon and text then
                local count = _G[prefix .. "Count"]
                rows[button.slot] = {
                    button = button, x = x, y = y, scale = button:GetEffectiveScale(),
                    icon = icon, text = text, count = count:IsShown() and count:GetText(),
                    red = ui.ItemUsability and ui.ItemUsability.IsPainted(_G[prefix .. "IconTexture"]) or false,
                    quality = button.quality,
                }
            end
        end
    end
end

local function position(flyout, offset)
    flyout:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", flyout.x + offset, flyout.y)
end

local function animate(flyout, elapsed)
    flyout.elapsed = flyout.elapsed + elapsed
    if flyout.elapsed >= duration() then
        if flyout == lastFlyout then finishBackground() end
        flyout:Hide()
        return
    end
    position(flyout, (ui.Settings().lootFlyDistance or 100) * (flyout.elapsed / duration())^2)
    local alpha = fadeAlpha(flyout.elapsed)
    flyout:SetAlpha(alpha)
    if flyout == lastFlyout and background:IsShown() then
        background:SetAlpha(backgroundAlpha * alpha)
    end
end

local function acquireFlyout()
    for _, flyout in ipairs(flyouts) do
        if not flyout:IsShown() then return flyout end
    end

    local name = "ForeverStockLootFlyout" .. (#flyouts + 1)
    local flyout = CreateFrame("Button", name, UIParent, "LootButtonTemplate")
    flyout:EnableMouse(false)
    flyout:SetFrameStrata("DIALOG")
    flyout:SetScript("OnClick", nil)
    flyout:SetScript("OnEnter", nil)
    flyout:SetScript("OnLeave", nil)
    flyout:SetScript("OnUpdate", animate)
    _G[name .. "NameFrame"]:SetVertexColor(0.69, 0.48, 0.31)
    flyouts[#flyouts + 1] = flyout
    return flyout
end

local function play(row)
    local flyout = acquireFlyout()
    local name = flyout:GetName()
    _G[name .. "IconTexture"]:SetTexture(row.icon)
    if ui.ItemUsability then ui.ItemUsability.Paint(_G[name .. "IconTexture"], row.red) end
    local text = _G[name .. "Text"]
    local quality = ITEM_QUALITY_COLORS[row.quality]
    text:SetText(row.text)
    if quality then text:SetTextColor(quality.r, quality.g, quality.b) else text:SetTextColor(1, 1, 1) end
    local count = _G[name .. "Count"]
    count:SetText(row.count or "")
    if row.count then count:Show() else count:Hide() end

    local button = row.button
    local visible = LootFrame:IsVisible()
    flyout.x = visible and button:GetLeft() or row.x
    flyout.y = visible and button:GetTop() or row.y
    flyout.elapsed = 0
    flyout:SetScale(row.scale / UIParent:GetEffectiveScale())
    flyout:ClearAllPoints()
    position(flyout, 0)
    flyout:SetAlpha(1)
    flyout:Show()
    lastFlyout = flyout
    if closedAt and background:IsShown() then
        backgroundAlpha = background:GetAlpha()
        background:SetScript("OnUpdate", nil)
    end
end

hooksecurefunc("LootFrame_Show", function(frame)
    lastFlyout = nil
    captureRows()
    if frame ~= LootFrame or not frame:IsVisible() then return end
    if frameActive then
        updateChrome()
        skinCloseButton(findCloseButton())
    end
    restoreOpenAlpha()
    openAlpha = frame:GetAlpha()
    if openAlpha == 0 then openAlpha = 1 end
    revealElapsed = 0
    frame:SetAlpha(openAlpha * 0.6)
end)
LootFrameUpButton:HookScript("OnClick", captureRows)
LootFrameDownButton:HookScript("OnClick", captureRows)
LootFrame:HookScript("OnShow", function()
    finishBackground()
    if frameActive then
        updateChrome()
        skinCloseButton(findCloseButton())
    end
    if keepRowsOnTop then keepRowsOnTop() end
    if ui.EditMode and ui.EditMode.IsOpen and ui.EditMode.IsOpen() and ui.EditMode.RefreshEntry then
        ui.EditMode.RefreshEntry("LootFrame")
    end
end)
LootFrame:HookScript("OnUpdate", function(frame, elapsed)
    if not openAlpha then return end
    revealElapsed = revealElapsed + elapsed
    if revealElapsed >= 0.1 then
        restoreOpenAlpha()
    else
        frame:SetAlpha(openAlpha * (0.6 + 4 * revealElapsed))
    end
end)
LootFrame:HookScript("OnHide", function()
    -- The editor's sample window has no loot animation to finish.
    if LootFrame.foreverClosingPreview then
        restoreOpenAlpha()
        return
    end
    closedAt = GetTime()
    backgroundAlpha = LootFrame:GetAlpha()
    restoreOpenAlpha()
    moveBackground()
    if lastFlyout and lastFlyout:IsShown() then
        background:SetAlpha(backgroundAlpha * lastFlyout:GetAlpha())
    else
        background:SetAlpha(backgroundAlpha)
        background:SetScript("OnUpdate", function(self)
            local elapsed = GetTime() - closedAt
            if elapsed >= duration() then
                finishBackground()
            else
                self:SetAlpha(backgroundAlpha * fadeAlpha(elapsed))
            end
        end)
    end
    background:Show()
end)
LootFrame:HookScript("OnEvent", function(_, event, slot)
    if event == "LOOT_SLOT_CLEARED" then
        local row = rows[slot]
        if row and (not closedAt or GetTime() - closedAt <= duration()) then play(row) end
        rows[slot] = nil
        if LootFrame:IsVisible() then captureRows() end
    elseif event == "LOOT_SLOT_CHANGED" and LootFrame:IsVisible() then
        captureRows()
    end
end)

-- /fuiloot: strata and levels of the loot window parts (ASCII, the client chat shows Cyrillic as "?").
SLASH_FOREVERUILOOT1 = "/fuiloot"
SlashCmdList.FOREVERUILOOT = function()
    local function line(label, frame)
        if not frame then return end
        DEFAULT_CHAT_FRAME:AddMessage(("ForeverUI loot: %s strata=%s level=%d shown=%s parent=%s"):format(label,
            tostring(frame:GetFrameStrata()), frame:GetFrameLevel() or -1, tostring(frame:IsShown() and true or false),
            frame:GetParent() == LootFrame and "LootFrame" or tostring(frame:GetParent() and frame:GetParent():GetName())))
    end
    line("LootFrame", LootFrame)
    line("RetailArt", LootFrame.RetailArt)
    line("ForeverChrome", chrome)
    line("MetalBorder", LootFrame.RetailArt and LootFrame.RetailArt.MetalBorder)
    line("CloseButton", skinnedClose or findCloseButton())
    for index = 1, LOOTFRAME_NUMBUTTONS do line("LootButton" .. index, _G["LootButton" .. index]) end
end
