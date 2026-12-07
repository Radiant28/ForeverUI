local _, ui = ...
-- Space accepts the "becomes soulbound if you pick it up" dialog (LOOT_BIND), so the mouse does not have to travel
-- to its OK button (user's request 2026-12-07).
--  * Same way as the enchanting helper (Enchanting.lua): the addon never calls StaticPopup_* or Click() on the
--    dialog (that taints Blizzard's popups). While the dialog is up, the key is bound with SetOverrideBindingClick
--    to the dialog's own Button1, so the key press is a hardware click and Blizzard's OnAccept runs untainted.
--  * Bindings can only change out of combat. The binding is dropped on PLAYER_REGEN_DISABLED (still allowed
--    there), so in combat Space is never tied to a dialog that may by then show something else; in combat the
--    key does nothing for the dialog and the button keeps its plain label.
--  * The OK button reads "Space" while the key works (user's wording, 2026-12-07): an own text over the button, the
--    client's text faded.
local L = ui.L

local K = {}
ui.LootBindKey = K
K.KEY = "SPACE"
-- LOOT_BIND: picking a bind-on-pickup item up; CONFIRM_LOOT_ROLL: rolling on one (the window of the user's
-- screenshot, checked in game 2026-12-07 with /run: StaticPopup1, which = CONFIRM_LOOT_ROLL, same text).
K.WHICH = { LOOT_BIND = true, CONFIRM_LOOT_ROLL = true }

local owner = CreateFrame("Frame", "ForeverStockUILootBindKeyOwner", UIParent)
local watcher = CreateFrame("Frame")
watcher:Hide()
local boundTarget
local labels = {}  -- [button] = own label
local faded = {}   -- [client text] = its alpha before

local function enabled()
    return ui.Settings().lootBindSpace ~= false
end

-- The dialog's text as the client fills it (LOOT_NO_DROP: "Предмет %s станет персональным, если вы его
-- поднимете."): the part after the item name, matched as plain text. The dialog name of the Nozdor client is a
-- guess (stock: LOOT_BIND); in game the window was not recognised by name (2026-12-07), so its text counts too.
local function textTail()
    local template = type(LOOT_NO_DROP) == "string" and LOOT_NO_DROP or nil
    local tail = template and template:match("%%s(.+)$")
    if tail then tail = tail:gsub("^[%s\"']+", ""):gsub("[%.!]+%s*$", "") end
    if not tail or #tail < 6 then tail = L("станет персональным", "will bind") end
    return tail
end
local function dialogText(name)
    local text = _G[name .. "Text"]
    local value = text and text.GetText and text:GetText()
    return type(value) == "string" and value or ""
end
-- The visible dialog of a listed kind: its name ("StaticPopup1"). Read-only (popup.which and the text are only
-- read).
local function matches(name, popup)
    if K.WHICH[popup.which] then return true end
    local text = dialogText(name)
    if text:find(textTail(), 1, true) then return true end
    return text:find(L("станет персональным, если вы его поднимете", "will bind to you if you pick it up"), 1, true) ~= nil
end
local function visibleDialog()
    for i = 1, (STATICPOPUP_NUMDIALOGS or 4) do
        local name = "StaticPopup" .. i
        local popup = _G[name]
        if popup and popup:IsShown() and matches(name, popup) then return name end
    end
end

local function buttonText(button)
    local text = button.GetFontString and button:GetFontString()
    if not text and button.GetName and button:GetName() then text = _G[button:GetName() .. "Text"] end
    return text
end

-- Every text of the client on the button: its font string and any other FontString region (in game "OK" stayed
-- visible under "Space", 2026-12-07: the visible word may be another region, or its alpha is set back).
local function clientTexts(button)
    local list, seen = {}, {}
    local function add(region)
        if region and region ~= labels[button] and not seen[region] and region.SetAlpha then
            seen[region] = true
            list[#list + 1] = region
        end
    end
    add(buttonText(button))
    for _, region in ipairs({ button:GetRegions() }) do
        if region.GetObjectType and region:GetObjectType() == "FontString" then add(region) end
    end
    return list
end
K.ClientTexts = clientTexts

local function setLabel(button, on)
    local text = buttonText(button)
    local own = labels[button]
    if on then
        if not own then
            own = button:CreateFontString(nil, "OVERLAY")
            labels[button] = own
        end
        local font, size, flags
        if text and text.GetFont then font, size, flags = text:GetFont() end
        if font then own:SetFont(font, size, flags) else own:SetFontObject(GameFontNormal) end
        -- The colour without its alpha: a font string's alpha is part of its text colour, and the client's text
        -- is faded to 0, so copying all four made "Space" invisible too (in game 2026-12-07).
        local r, g, b
        if text and text.GetTextColor then r, g, b = text:GetTextColor() end
        if r then own:SetTextColor(r, g, b, 1) else own:SetTextColor(1, 0.82, 0, 1) end
        own:SetAlpha(1)
        own:ClearAllPoints()
        own:SetPoint("CENTER", button, "CENTER", 0, 0)
        own:SetText("Space")
        own:Show()
        -- Faded on every pass while the label is up, so a client that sets the alpha back loses it again.
        for _, region in ipairs(clientTexts(button)) do
            if faded[region] == nil then faded[region] = region:GetAlpha() end
            if region:GetAlpha() ~= 0 then region:SetAlpha(0) end
        end
    else
        if own then own:Hide() end
        for _, region in ipairs(clientTexts(button)) do
            if faded[region] ~= nil then
                region:SetAlpha(faded[region])
                faded[region] = nil
            end
        end
    end
end

local function bind(target)
    if target == boundTarget or InCombatLockdown() then return end
    ClearOverrideBindings(owner)
    boundTarget = target
    if target then SetOverrideBindingClick(owner, true, K.KEY, target, "LeftButton") end
end

local function update()
    local name = enabled() and visibleDialog() or nil
    local target = name and (name .. "Button1") or nil
    bind(target)
    local button = target and boundTarget == target and _G[target] or nil
    for b in pairs(labels) do
        if b ~= button then setLabel(b, false) end
    end
    if button then setLabel(button, true) end
    if not name and not boundTarget then watcher:Hide() end
end
K.Update = update
K.Bound = function() return boundTarget end

watcher:SetScript("OnUpdate", update)

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("LOOT_BIND_CONFIRM")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        -- Any client dialog that appears wakes the watcher (it checks the kind and the text itself and sleeps
        -- again when nothing matches).
        if hooksecurefunc and StaticPopup_Show then
            hooksecurefunc("StaticPopup_Show", function() watcher:Show() end)
        end
        for i = 1, (STATICPOPUP_NUMDIALOGS or 4) do
            local popup = _G["StaticPopup" .. i]
            if popup and popup.HookScript then popup:HookScript("OnShow", function() watcher:Show() end) end
        end
    elseif event == "PLAYER_REGEN_DISABLED" then
        -- Last moment bindings may change before combat: Space goes back to its own binding.
        if boundTarget then
            ClearOverrideBindings(owner)
            boundTarget = nil
        end
        for b in pairs(labels) do setLabel(b, false) end
    else
        watcher:Show()
    end
end)

-- Settings toggle: re-check at once (the watcher drops the binding and the label when switched off).
function K.Apply()
    watcher:Show()
    update()
end

-- /fuibind: what the addon sees. Open the "becomes soulbound" window, then type the command.
SLASH_FUIBIND1 = "/fuibind"
SlashCmdList["FUIBIND"] = function()
    local function say(text) DEFAULT_CHAT_FRAME:AddMessage("|cffffd100ForeverUI bind:|r " .. text) end
    say(("enabled=%s, combat=%s, bound=%s, key=%s, text match=\"%s\""):format(tostring(enabled()),
        tostring(InCombatLockdown() and true or false), tostring(boundTarget), K.KEY, textTail()))
    local any = false
    for i = 1, (STATICPOPUP_NUMDIALOGS or 4) do
        local name = "StaticPopup" .. i
        local popup = _G[name]
        if popup and popup:IsShown() then
            any = true
            say(("%s which=%s match=%s text=\"%s\""):format(name, tostring(popup.which),
                tostring(matches(name, popup)), dialogText(name)))
            local button = _G[name .. "Button1"]
            for _, region in ipairs(button and clientTexts(button) or {}) do
                say(("  %s text \"%s\" alpha=%.2f shown=%s"):format(tostring(region.GetName and region:GetName()),
                    tostring(region.GetText and region:GetText()), region:GetAlpha() or -1,
                    tostring(region.IsShown and region:IsShown())))
            end
        end
    end
    if not any then say(L("открытых окон клиента (StaticPopup1-4) нет", "no client dialogs (StaticPopup1-4) open")) end
end
