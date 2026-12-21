local _, ui = ...
local ru = ui.russian
local settings, button

local function canSell()
    return MerchantFrame:IsShown() and MerchantFrame.selectedTab == 1 and not InRepairMode() and not GetCursorInfo()
end

local function sellJunk()
    if not canSell() then return end
    local stacks, items, total = 0, 0, 0
    local limit = settings.junkMax12 and (settings.junkLimit or 12) or math.huge
    for bag = 0, NUM_BAG_SLOTS do
        for slot = 1, GetContainerNumSlots(bag) do
            local _, count, locked = GetContainerItemInfo(bag, slot)
            local link = not locked and GetContainerItemLink(bag, slot)
            if link then
                local _, _, quality, _, _, _, _, _, _, _, price = GetItemInfo(link)
                local id = tonumber(link:match("|Hitem:(%d+)"))
                local exception = id and settings.junkExceptions[id] == true
                local quest, questID = GetContainerItemQuestInfo(bag, slot)
                local junk = quality == 0 and not exception or quality and quality > 0 and exception
                if id and junk and price and price > 0 and not quest and not questID then
                    if not canSell() then return end
                    UseContainerItem(bag, slot)
                    count = count or 1
                    local stackPrice = price * count
                    stacks, items, total = stacks + 1, items + count, total + stackPrice
                    if settings.junkVerbose then
                        local label = ru and "На продажу: %s x%d за %s" or "Selling %s x%d for %s"
                        DEFAULT_CHAT_FRAME:AddMessage(label:format(link, count, GetCoinTextureString(stackPrice)))
                    end
                    if stacks >= limit then break end
                end
            end
        end
        if stacks >= limit then break end
    end
    if stacks > 0 and settings.junkSummary then
        local label = ru and "Мусор на продажу: %d предм. на сумму %s." or "Junk sent for sale: %d items worth %s."
        DEFAULT_CHAT_FRAME:AddMessage(label:format(items, GetCoinTextureString(total)))
    end
end

local function placeButton()
    if not button or not MerchantFrame:IsShown() or MerchantFrame.selectedTab ~= 1 then return end
    local repairAll = MerchantRepairAllButton
    local size = (repairAll and repairAll:IsShown() and repairAll:GetWidth()) or 36
    if not size or size < 24 then size = 36 end
    button:SetSize(size, size)

    local buybackAnchor = MerchantBuyBackItemItemButton or MerchantBuyBackItem
    if buybackAnchor then
        button:ClearAllPoints()
        button:SetPoint("RIGHT", buybackAnchor, "LEFT", -8, 0)
    end
    if not button:IsShown() then return end

    local visible = {}
    for _, btn in ipairs({ MerchantGuildBankRepairButton, MerchantRepairAllButton, MerchantRepairItemButton }) do
        if btn and btn:IsShown() then visible[#visible + 1] = btn end
    end
    if #visible == 0 then return end
    if MerchantRepairText then MerchantRepairText:Hide() end
    local prev = button
    for _, btn in ipairs(visible) do
        btn:ClearAllPoints()
        btn:SetPoint("RIGHT", prev, "LEFT", -4, 0)
        prev = btn
    end
end

local function updateButton()
    if not MerchantFrame:IsShown() then return end
    if not button then
        button = CreateFrame("Button", "ForeverStockSellJunkButton", MerchantFrame)
        button:SetFrameLevel(MerchantFrame:GetFrameLevel() + 5)
        button:SetPoint("RIGHT", MerchantBuyBackItem, "LEFT", -9, 0)
        local background = button:CreateTexture(nil, "BACKGROUND")
        background:SetTexture("Interface\\Buttons\\WHITE8X8")
        background:SetVertexColor(0.12, 0.09, 0.06)
        background:SetPoint("TOPLEFT", button, "TOPLEFT", 3, -3)
        background:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -3, 3)
        local icon = button:CreateTexture(nil, "ARTWORK")
        icon:SetTexture("Interface\\Icons\\INV_Misc_Coin_02")
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        icon:SetPoint("TOPLEFT", button, "TOPLEFT", 3, -3)
        icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -3, 3)
        local edge = button:CreateTexture(nil, "OVERLAY")
        ui.ApplySlotEdge(edge)
        edge:SetAllPoints(button)
        button:SetPushedTexture("Interface\\Buttons\\UI-Quickslot-Depress")
        button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        button:SetScript("OnClick", sellJunk)
        button:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(ru and "Продать мусор" or "Sell Junk")
            GameTooltip:Show()
        end)
        button:SetScript("OnLeave", GameTooltip_Hide)
    end
    if MerchantFrame.selectedTab == 1 and settings.junkButton ~= false then button:Show() else button:Hide() end
    placeButton()
end

-- Items the character cannot use are red, like in the stock client: icon and slot border (r, 0, 0).
-- The stock verdict (isUsable of GetMerchantItemInfo) is kept; the tooltip check (ui.ItemUsability)
-- adds what it misses (an item the client had not cached yet, the buyback page). Runs after every
-- stock update, so a new page, a buyback tab and a MERCHANT_UPDATE are covered.
local function itemIcon(itemButton)
    local name = itemButton:GetName()
    return (name and _G[name .. "IconTexture"]) or itemButton.icon or itemButton.Icon
end

local function paintMerchant()
    local U = ui.ItemUsability
    if not U or not MerchantFrame or not MerchantFrame:IsShown() then return end
    local buyback = MerchantFrame.selectedTab == 2
    local perPage = buyback and (BUYBACK_ITEMS_PER_PAGE or 12) or (MERCHANT_ITEMS_PER_PAGE or 10)
    local page = MerchantFrame.page or 1
    local waiting = false
    for i = 1, perPage do
        local itemButton = _G["MerchantItem" .. i .. "ItemButton"]
        if itemButton and itemButton:IsShown() then
            local link, usable, available = nil, true, nil
            if buyback then
                link = GetBuybackItemLink and GetBuybackItemLink(i)
            else
                local index = (page - 1) * perPage + i
                local _, _, _, _, numAvailable, isUsable = GetMerchantItemInfo(index)
                link = GetMerchantItemLink(index)
                usable, available = isUsable and true or false, numAvailable
            end
            local cannot = U.CannotUse(link)
            if cannot == nil and link then waiting = true end
            local red = link ~= nil and (not usable or cannot == true)
            local shade = available == 0 and 0.5 or 0.9
            U.Paint(itemIcon(itemButton), red, shade)
            U.Paint(itemButton.GetNormalTexture and itemButton:GetNormalTexture(), red, shade)
            -- the WoW Forever cell edge of the window skin (WindowSkin.lua) stands in for the faded slot frame
            if itemButton.foreverCellEdge then U.Paint(itemButton.foreverCellEdge, red, shade) end
            -- name plate and slot of the row, as the client does (1, 0, 0; 0.5 when sold out)
            local plateShade = available == 0 and 0.5 or 1
            U.Paint(_G["MerchantItem" .. i .. "NameFrame"], red, plateShade)
            U.Paint(_G["MerchantItem" .. i .. "SlotTexture"], red, plateShade)
        end
    end
    if waiting then U.Retry("merchant", paintMerchant) end
end

-- Repair, guild-bank and durability data reach the client after the window opens (most visibly right after a
-- dungeon), and the stock code re-lays the repair buttons then; check the button again a little later.
local recheck = CreateFrame("Frame")
local function scheduleRecheck()
    local waited, passes = 0, 0
    recheck:SetScript("OnUpdate", function(self, elapsed)
        waited = waited + elapsed
        if waited < 0.25 then return end
        waited, passes = 0, passes + 1
        updateButton()
        paintMerchant()
        if passes >= 4 or not MerchantFrame:IsShown() then self:SetScript("OnUpdate", nil) end
    end)
end

local function junkCommand(message)
    local command, arg = message:match("^%s*(%S+)%s*(.-)%s*$")
    if command == "sell" then
        sellJunk()
        return
    end
    local id = arg and (tonumber(arg:match("|Hitem:(%d+)")) or tonumber(arg:match("^(%d+)$")))
    if id and id > 0 and (command == "add" or command == "rem") then
        settings.junkExceptions[id] = command == "add" or nil
        local label = command == "add" and (ru and "Добавлено правило продажи для предмета %d." or "Added sale rule for item %d.")
            or (ru and "Удалено правило продажи для предмета %d." or "Removed sale rule for item %d.")
        DEFAULT_CHAT_FRAME:AddMessage(label:format(id))
        return
    end
    DEFAULT_CHAT_FRAME:AddMessage(ru
        and "/fujunk sell — продать мусор. /fujunk add или rem + ссылка или ID — изменить правило. Для серых предметов правило запрещает продажу, для остальных разрешает."
        or "/fujunk sell sells junk. /fujunk add or rem plus an item link or ID changes its rule. Rules keep grey items and sell other items.")
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self, event)
    if event == "MERCHANT_SHOW" or event == "MERCHANT_UPDATE" then
        if event == "MERCHANT_UPDATE" then
            if MerchantFrame:IsShown() then updateButton() paintMerchant() end
            return
        end
        scheduleRecheck()
        self:SetScript("OnUpdate", function(self)
            self:SetScript("OnUpdate", nil)
            updateButton()
            paintMerchant()
            if settings.junkAuto and not IsAddOnLoaded("SellJunk") then
                sellJunk()
            end
        end)
        return
    end
    self:UnregisterEvent("PLAYER_LOGIN")
    self:RegisterEvent("MERCHANT_SHOW")
    self:RegisterEvent("MERCHANT_UPDATE")
    settings = ui.Settings()
    if type(settings.junkExceptions) ~= "table" then settings.junkExceptions = {} end
    SLASH_FOREVERSTOCKJUNK1 = "/fujunk"
    SlashCmdList.FOREVERSTOCKJUNK = junkCommand
    hooksecurefunc("MerchantFrame_Update", updateButton)
    hooksecurefunc("MerchantFrame_UpdateRepairButtons", function()
        updateButton()
    end)
    MerchantFrame:HookScript("OnShow", updateButton)
    for _, name in ipairs({ "MerchantFrame_UpdateMerchantInfo", "MerchantFrame_UpdateBuybackInfo", "MerchantFrame_Update" }) do
        if _G[name] then hooksecurefunc(name, paintMerchant) end
    end
    if ui.ItemUsability then ui.ItemUsability.OnChange(paintMerchant) end
    updateButton()
end)

ui.Merchant = {
    Apply = function() if settings then updateButton() end end,
    Sell = function() if settings then sellJunk() end end,
    PaintUnusable = paintMerchant,
}
