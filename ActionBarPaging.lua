local _, ui = ...
-- The main action bar never changes its page (user's request 2026-12-07): the page arrows and number are hidden in
-- both layouts (applyPager in StockPanels.lua), and the keys of the page commands do nothing.
--  * The keys bound to ACTIONPAGE1..6, NEXTACTIONPAGE and PREVIOUSACTIONPAGE (Shift+1..6, Shift+wheel and any the
--    player set, also the Russian-layout twins of KeyLayout.lua) get an override binding to an empty button, so the
--    player's own binding file is not changed. Bindings change only out of combat; set before combat, they stay.
--  * A page other than 1 left from before (or set by a macro) goes back to page 1 out of combat.
--  * Pages the client switches itself (stances, forms, stealth, possess: the bonus bar) are not touched.
local L = ui.L

local P = {}
ui.ActionBarPaging = P
P.COMMANDS = { "ACTIONPAGE1", "ACTIONPAGE2", "ACTIONPAGE3", "ACTIONPAGE4", "ACTIONPAGE5", "ACTIONPAGE6",
    "NEXTACTIONPAGE", "PREVIOUSACTIONPAGE" }
local isCommand = {}
for _, command in ipairs(P.COMMANDS) do isCommand[command] = true end

local owner = CreateFrame("Frame", "ForeverStockUIPageKeyOwner", UIParent)
local sink = CreateFrame("Button", "ForeverStockUIPageKeySink", UIParent)
sink:SetScript("OnClick", function() end)
local SINK_ACTION = "CLICK ForeverStockUIPageKeySink:LeftButton"
local blocked = {}  -- [key] = true, keys now bound to the sink

-- Keys of the page commands now: every key of each command, plus already blocked keys whose binding is still a
-- page command (or reads as our own override, depending on what the client reports for an overridden key).
local function wantedKeys()
    local keys = {}
    for _, command in ipairs(P.COMMANDS) do
        local list = { GetBindingKey(command) }
        for _, key in ipairs(list) do
            if type(key) == "string" and key ~= "" then keys[key] = true end
        end
    end
    for key in pairs(blocked) do
        local action = GetBindingAction(key)
        if isCommand[action] or action == SINK_ACTION then keys[key] = true end
    end
    return keys
end

local function sameKeys(a, b)
    for key in pairs(a) do if not b[key] then return false end end
    for key in pairs(b) do if not a[key] then return false end end
    return true
end

local function apply()
    if InCombatLockdown() then
        ui.RunOutOfCombat("ActionBarPaging", apply)
        return
    end
    local hideScroll = not ui.Settings or ui.Settings().barScrollingHidden ~= false
    if not hideScroll then
        if next(blocked) then
            ClearOverrideBindings(owner)
            blocked = {}
        end
        return
    end
    local keys = wantedKeys()
    -- Setting an override fires UPDATE_BINDINGS again: nothing is reset when the keys are the same.
    if not sameKeys(keys, blocked) then
        ClearOverrideBindings(owner)
        blocked = keys
        for key in pairs(keys) do SetOverrideBindingClick(owner, false, key, "ForeverStockUIPageKeySink", "LeftButton") end
    end
    if GetActionBarPage and ChangeActionBarPage and GetActionBarPage() ~= 1 then
        pcall(ChangeActionBarPage, 1)
    end
end
P.Apply = apply
P.Blocked = function() return blocked end

-- After the client (and KeyLayout.lua, which reacts on the next frame) has changed the bindings.
local later = CreateFrame("Frame")
later:Hide()
later:SetScript("OnUpdate", function(self)
    self.frames = (self.frames or 0) + 1
    if self.frames < 2 then return end
    self.frames = 0
    self:Hide()
    apply()
end)

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("UPDATE_BINDINGS")
events:RegisterEvent("ACTIONBAR_PAGE_CHANGED")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        apply()
    else
        later.frames = 0
        later:Show()
    end
end)

-- /fuipage: the page and the blocked keys.
SLASH_FUIPAGE1 = "/fuipage"
SlashCmdList["FUIPAGE"] = function()
    local list = {}
    for key in pairs(blocked) do list[#list + 1] = key .. "=" .. tostring((GetBindingAction(key))) end
    table.sort(list)
    DEFAULT_CHAT_FRAME:AddMessage(("|cffffd100ForeverUI page:|r %s %s, %s: %s"):format(L("страница", "page"),
        tostring(GetActionBarPage and GetActionBarPage()), L("заблокированы", "blocked"),
        #list > 0 and table.concat(list, ", ") or L("нет", "none")))
end
