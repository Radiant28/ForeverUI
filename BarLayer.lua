local _, ui = ...
-- Action bars under windows (user's request 2026-12-07): the stock bars and the windows share the MEDIUM strata, so
-- the frame level decides, and a big window (the Nozdor talent frame reaches the bottom of the screen) could get the
-- bar buttons, the XP/reputation text and the micro menu drawn over it. As in ElvUI, the bars go to the LOW strata,
-- under every window (MEDIUM and above).
--  * Each bar and everything under it that is in MEDIUM or HIGH goes to LOW (the Nozdor client may keep a bar above
--    MEDIUM: lowering only MEDIUM did not help, 2026-12-07); DIALOG and above (popups) are left alone. Nothing else
--    changes: points, levels, parents.
--  * Windows go the other way: a UI panel window (UIPanelWindows, ShowUIPanel) shown in a stratum under MEDIUM is
--    put in MEDIUM, so it is above the bars whatever strata the client gave it.
--  * Only out of combat (the buttons are protected); in combat the work waits for the end of combat.
--  * Again after the client may have changed it: login, entering the world, bonus/pet/stance bar updates, a bar's own
--    SetFrameStrata or SetParent (Edit Mode parks hidden bars and brings them back).
local L = ui.L

local B = {}
ui.BarLayer = B
B.STRATA = "LOW"
B.ROOTS = { "MainMenuBar", "MainMenuBarArtFrame", "BonusActionBarFrame", "MultiBarBottomLeft", "MultiBarBottomRight",
    "MultiBarLeft", "MultiBarRight", "ShapeshiftBarFrame", "PetActionBarFrame", "PossessBarFrame",
    "MultiCastActionBarFrame", "MainMenuExpBar", "ReputationWatchBar", "MainMenuBarMaxLevelBar" }

local lowered, lifted = 0, 0
local LOWER = { MEDIUM = true, HIGH = true }
local UNDER_WINDOWS = { BACKGROUND = true, LOW = true }

local function lower(frame, seen)
    if not frame or seen[frame] or not frame.GetFrameStrata then return end
    seen[frame] = true
    if LOWER[frame:GetFrameStrata()] then
        frame:SetFrameStrata(B.STRATA)
        lowered = lowered + 1
    end
    if frame.GetChildren then
        local children = { frame:GetChildren() }
        for _, child in ipairs(children) do lower(child, seen) end
    end
end

local busy = false
local function apply()
    if InCombatLockdown() then
        ui.RunOutOfCombat("BarLayer", apply)
        return
    end
    if busy then return end
    busy = true
    local seen = {}
    for _, name in ipairs(B.ROOTS) do lower(_G[name], seen) end
    busy = false
end
B.Apply = apply
B.Lowered = function() return lowered end
B.Lifted = function() return lifted end

-- A window under the bars' stratum goes up to MEDIUM (out of combat for a protected window).
local function lift(window)
    if type(window) ~= "table" or not window.GetFrameStrata or not UNDER_WINDOWS[window:GetFrameStrata()] then return end
    if window.IsProtected and window:IsProtected() and InCombatLockdown() then
        ui.RunOutOfCombat("BarLayerWindow", function() lift(window) end)
        return
    end
    window:SetFrameStrata("MEDIUM")
    lifted = lifted + 1
end
B.Lift = lift

local watched = {}
local function watchWindows()
    if type(UIPanelWindows) ~= "table" then return end
    for name in pairs(UIPanelWindows) do
        local window = _G[name]
        if type(window) == "table" and window.HookScript and not watched[window] then
            watched[window] = true
            window:HookScript("OnShow", lift)
            if window.IsShown and window:IsShown() then lift(window) end
        end
    end
end
B.WatchWindows = watchWindows

-- Next frame: after the client (or Edit Mode) has finished its own change.
local later = CreateFrame("Frame")
later:Hide()
later:SetScript("OnUpdate", function(self)
    self:Hide()
    apply()
end)
local function soon()
    if not busy then later:Show() end
end
B.Soon = soon

local hooked = {}
local function hookRoots()
    for _, name in ipairs(B.ROOTS) do
        local frame = _G[name]
        if frame and not hooked[frame] and frame.SetFrameStrata then
            hooked[frame] = true
            hooksecurefunc(frame, "SetFrameStrata", soon)
            if frame.SetParent then hooksecurefunc(frame, "SetParent", soon) end
        end
    end
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_LOGIN", "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "UPDATE_BONUS_ACTIONBAR", "PET_BAR_UPDATE",
    "UPDATE_SHAPESHIFT_FORMS", "UPDATE_MULTI_CAST_ACTIONBAR" }) do
    events:RegisterEvent(event)
end
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        hookRoots()
        watchWindows()
        if ShowUIPanel then hooksecurefunc("ShowUIPanel", lift) end
        apply()
    elseif event == "ADDON_LOADED" then
        watchWindows()  -- windows of load-on-demand addons (talents, ...)
    else
        soon()
    end
end)

-- /fuilayer: strata of the bars.
SLASH_FUILAYER1 = "/fuilayer"
SlashCmdList["FUILAYER"] = function()
    apply()
    local list = {}
    for _, name in ipairs(B.ROOTS) do
        local frame = _G[name]
        if frame and frame.GetFrameStrata then
            list[#list + 1] = name .. "=" .. tostring((frame:GetFrameStrata())) .. "/" .. tostring((frame:GetFrameLevel()))
        end
    end
    local function show(label, frame)
        if type(frame) == "table" and frame.GetFrameStrata then
            list[#list + 1] = label .. "=" .. tostring((frame:GetFrameStrata())) .. "/" .. tostring((frame:GetFrameLevel()))
        end
    end
    show("ActionButton1", _G.ActionButton1)
    show("MultiBarBottomLeftButton1", _G.MultiBarBottomLeftButton1)
    if type(UIPanelWindows) == "table" then
        for name in pairs(UIPanelWindows) do
            local window = _G[name]
            if type(window) == "table" and window.IsShown and window:IsShown() then show(name, window) end
        end
    end
    -- The frame under the cursor and its parents: hover a button drawn over a window, then type /fuilayer.
    local focus = GetMouseFocus and GetMouseFocus()
    local chain = {}
    while type(focus) == "table" and focus ~= UIParent and #chain < 8 do
        chain[#chain + 1] = tostring((focus.GetName and focus:GetName())) .. ":" .. tostring((focus:GetFrameStrata()))
            .. "/" .. tostring((focus:GetFrameLevel()))
        focus = focus.GetParent and focus:GetParent()
    end
    if #chain > 0 then list[#list + 1] = L("под курсором", "under cursor") .. " " .. table.concat(chain, " < ") end
    DEFAULT_CHAT_FRAME:AddMessage(("|cffffd100ForeverUI %s:|r %s"):format(L("слои панелей", "bar layers"),
        table.concat(list, ", ")))
end
