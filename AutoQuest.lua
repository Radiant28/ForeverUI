-- AutoQuest.lua: accept and turn in quests at quest givers by itself. WotLK 3.3.5a (12340), Lua 5.1.
-- Only quest entries are touched, never gossip options (teleports, trainers, Nozdor service NPCs).
-- It works only when the NPC is right-clicked with Shift held; every plain right click starts a plain talk that is left to the player.
-- A reward with a choice is never picked: the most valuable choice (vendor price) is highlighted and the choice is left to the player.
local _, ui = ...
local L = ui.L

local AQ = {}
ui.AutoQuest = AQ

local settings
local MAX_QUESTS = MAX_QUESTLOG_QUESTS or 25
local SESSION_GAP = 2      -- seconds after the last quest/gossip window closed before a visit ends
local CLICK_TIME = 0.6     -- a right button held longer than this turns the camera, it is not a click
local CLICK_FRESH = 3      -- seconds a right click may wait for its window (ping)
local CLOSE_WAIT = 1       -- seconds after accept / turn-in before a window still showing that quest is closed
local CLOSE_GIVE_UP = 4    -- seconds to wait for the quest log to confirm before leaving the window alone
local PRICE_WAIT = 3      -- seconds to wait for reward item data before giving up on the highlight
local LOG_SIZE = 40

local log = {}
local function note(text)
    log[#log + 1] = date("%H:%M:%S") .. " " .. text
    if #log > LOG_SIZE then table.remove(log, 1) end
end

local function truthy(v) return v ~= nil and v ~= false and v ~= 0 end

local function chat(text)
    if settings.questChat then ui.Print(text) end
end

local function enabled()
    return settings and (settings.questAutoAccept or settings.questAutoTurnIn)
end

---------------------------------------------------------------------------------------------------
-- Visit: one talk with one quest giver, across the panels it opens and closes
---------------------------------------------------------------------------------------------------
local session

local function giverKey()
    return UnitGUID("npc") or UnitName("npc") or "item"
end

-- Right clicks. The client has no event for a click on an NPC, so the right button is polled: a press
-- released within CLICK_TIME is a click, and Shift held at the press or at the release makes it a
-- Shift click. The window opens a ping later and takes the click (`takeClick`).
local mouse = { down = false, at = 0, shift = false }
local click        -- the last right click no window has taken yet: { at, shift }

local function pollMouse()
    if not IsMouseButtonDown then return end
    local down = truthy(IsMouseButtonDown("RightButton"))
    if down == mouse.down then return end
    local now = GetTime()
    if down then
        mouse.down, mouse.at, mouse.shift = true, now, truthy(IsShiftKeyDown())
        return
    end
    mouse.down = false
    if now - mouse.at <= CLICK_TIME then
        click = { at = now, shift = mouse.shift or truthy(IsShiftKeyDown()) }
    end
end

local function takeClick()
    local c = click
    click = nil
    if c and GetTime() - c.at <= CLICK_FRESH then return c end
end

-- Every right click starts a new visit, on only when Shift was held. Without a click the window is the
-- next step of the same talk (the server opened it after a turn-in or an accept, a chain) and keeps its
-- state; a window with no click and no talk (a shared quest, a key binding) is on only with Shift held now.
local function visit()
    local key = giverKey()
    local c = takeClick()
    local s = session
    local alive = s and s.key == key and (not s.closedAt or GetTime() - s.closedAt <= SESSION_GAP)
    if c or not alive then
        s = { key = key, tried = {}, progress = {}, acceptBefore = {} }
        session = s
        if c then
            s.armed = c.shift
        else
            s.armed = truthy(IsShiftKeyDown())
        end
        note((c and "click" or "window") .. ": visit " .. (s.armed and "on (Shift)" or "off"))
    end
    s.closedAt = nil
    s.skip = not s.armed
    return s
end

local function try(s, id)
    if s.tried[id] then return false end
    s.tried[id] = true
    return true
end

local function acted(s) s.actedAt = GetTime() end

---------------------------------------------------------------------------------------------------
-- Quest log: titles, completion and the number of quests (collapsed headers are opened for the scan)
---------------------------------------------------------------------------------------------------
local function questCount()
    local _, quests = GetNumQuestLogEntries()
    return quests or 0
end

local function questLog()
    local entries = GetNumQuestLogEntries() or 0
    local collapsed
    for i = 1, entries do
        local title, _, _, _, isHeader, isCollapsed = GetQuestLogTitle(i)
        if isHeader and isCollapsed and title then
            collapsed = collapsed or {}
            collapsed[title] = true
        end
    end
    local selected = GetQuestLogSelection and GetQuestLogSelection() or 0
    local selectedTitle = selected > 0 and GetQuestLogTitle(selected) or nil
    if collapsed then
        ExpandQuestHeader(0)
        entries = GetNumQuestLogEntries() or 0
    end

    local quests = {}
    for i = 1, entries do
        local title, _, _, _, isHeader, _, isComplete = GetQuestLogTitle(i)
        if title and not isHeader then
            local q = quests[title] or { count = 0 }
            quests[title] = q
            q.count = q.count + 1
            if isComplete == 1 or isComplete == true then
                q.complete = true
            elseif not isComplete and (GetNumQuestLeaderBoards(i) or 0) == 0 then
                -- No objectives ("talk to", "deliver"): listed by its ender, so it can be handed in.
                q.complete, q.noGoals = true, true
            end
        end
    end

    if collapsed then
        for i = entries, 1, -1 do
            local title, _, _, _, isHeader = GetQuestLogTitle(i)
            if isHeader and collapsed[title] then CollapseQuestHeader(i) end
        end
        if selectedTitle and SelectQuestLogEntry then
            for i = 1, GetNumQuestLogEntries() or 0 do
                if GetQuestLogTitle(i) == selectedTitle then SelectQuestLogEntry(i) break end
            end
        end
    end
    return quests
end
AQ.QuestLog = questLog

---------------------------------------------------------------------------------------------------
-- Windows left open: after an accept or a turn-in the stock server closes the window, but sometimes
-- (Nozdor) it stays on the quest that is already done, or the giver shows its list again. Such a window is
-- closed once the quest log confirms the step: one more quest of that title after an accept, one less after
-- a turn-in (a title alone is no proof, the log may already hold another quest of the same name).
---------------------------------------------------------------------------------------------------
local closer       -- { kind = "accept" | "reward", title, at, started, before }

local function titleCount(title)
    local q = questLog()[title]
    return q and q.count or 0
end

local function shownFrame(frame) return frame and frame:IsShown() end

local function closeQuest(why)
    note("close: " .. why)
    if CloseQuest then CloseQuest() end
end

local function watchClose(kind, title, before)
    local now = GetTime()
    closer = { kind = kind, title = title, at = now + CLOSE_WAIT, started = now, before = before }
end

local function checkCloser()
    local w = closer
    if not w or GetTime() < w.at then return end
    local panel = w.kind == "accept" and QuestFrameDetailPanel or QuestFrameRewardPanel
    if not shownFrame(QuestFrame) or (panel and not panel:IsShown()) or GetTitleText() ~= w.title then
        closer = nil   -- closed by the server, or the next window of the talk is showing
        return
    end
    local n = titleCount(w.title)
    if (w.kind == "accept" and n > w.before) or (w.kind == "reward" and n < w.before) then
        closer = nil
        closeQuest(w.title .. " (" .. w.kind .. " done, the window stayed)")
    elseif GetTime() - w.started >= CLOSE_GIVE_UP then
        closer = nil
        note("window left open: " .. w.title .. " (" .. w.kind .. " not confirmed by the log)")
    else
        w.at = GetTime() + 0.25
    end
end

---------------------------------------------------------------------------------------------------
-- Quest lists at the giver
---------------------------------------------------------------------------------------------------
-- Gossip returns flat lists. The stride is worked out from the count, so a client that adds a field
-- (an isComplete flag on active quests, as later clients do) is still read correctly.
local function parse(stride, count, ...)
    local n = select("#", ...)
    if count and count > 0 and n >= count and n % count == 0 then stride = n / count end
    local list = { stride = stride }
    for i = 1, n, stride do
        local title, level, a, b, c = select(i, ...)
        if type(title) == "string" then
            list[#list + 1] = { title = title, level = level, trivial = truthy(a), flag4 = b, flag5 = c }
        end
    end
    return list
end

local function gossipActive()
    local list = parse(3, GetNumGossipActiveQuests and GetNumGossipActiveQuests(), GetGossipActiveQuests())
    for _, q in ipairs(list) do
        if list.stride >= 4 then q.complete = truthy(q.flag4) end
    end
    return list
end

local function gossipAvailable()
    local list = parse(5, GetNumGossipAvailableQuests and GetNumGossipAvailableQuests(), GetGossipAvailableQuests())
    for _, q in ipairs(list) do q.daily, q.repeatable = truthy(q.flag4), truthy(q.flag5) end
    return list
end

local function greetingActive()
    local list = {}
    for i = 1, GetNumActiveQuests() or 0 do
        list[i] = { title = GetActiveTitle(i), trivial = IsActiveQuestTrivial and truthy(IsActiveQuestTrivial(i)) }
    end
    return list
end

local function greetingAvailable()
    local list = {}
    for i = 1, GetNumAvailableQuests() or 0 do
        local q = { title = GetAvailableTitle(i) }
        if GetAvailableQuestInfo then
            local trivial, daily, repeatable = GetAvailableQuestInfo(i)
            q.trivial, q.daily, q.repeatable = truthy(trivial), truthy(daily), truthy(repeatable)
        elseif IsAvailableQuestTrivial then
            q.trivial = truthy(IsAvailableQuestTrivial(i))
        end
        list[i] = q
    end
    return list
end

-- Reason the quest is skipped, or nil when it may be opened.
local function availableRefusal(q)
    if q.trivial and not settings.questTrivial then return "grey" end
    if q.daily then
        if not settings.questDaily then return "daily" end
    elseif q.repeatable and not settings.questRepeatable then
        return "repeatable"
    end
end

local function activeRefusal(q, quests)
    local entry = q.title and quests[q.title]
    if not entry then
        -- Not in the log: a repeatable hand-in (reputation, cloth) the server never puts there.
        if not settings.questRepeatable then return "not in log" end
        return q.complete == false and "not complete" or nil
    end
    if q.complete == nil then q.complete = entry.complete or false end
    if not q.complete then return "not complete" end
end

local function warnFull(s)
    if s.fullWarned then return end
    s.fullWarned = true
    note("quest log full")
    ui.Print(L("Журнал заданий полон (" .. MAX_QUESTS .. ") — новые задания не принимаются.",
        "The quest log is full (" .. MAX_QUESTS .. ") — no new quests are accepted."))
end

-- Turn-ins first (a hand-in may unlock the next quest of a chain), then new quests.
-- Returns "acted" (a quest was opened), "full" (the log is full) or nil (nothing to do).
local function pick(s, active, available, selectActive, selectAvailable, where)
    if settings.questAutoTurnIn and #active > 0 then
        local quests = questLog()
        for i, q in ipairs(active) do
            local refusal = activeRefusal(q, quests)
            if not refusal and try(s, "active:" .. q.title) then
                note(where .. ": turn in " .. q.title)
                acted(s)
                selectActive(i)
                return "acted"
            end
        end
    end
    if settings.questAutoAccept then
        for i, q in ipairs(available) do
            local refusal = availableRefusal(q)
            if not refusal and not s.tried["available:" .. q.title] then
                if questCount() >= MAX_QUESTS then warnFull(s) return "full" end
                s.tried["available:" .. q.title] = true
                note(where .. ": open " .. q.title)
                acted(s)
                selectAvailable(i)
                return "acted"
            elseif refusal and try(s, "skip:" .. q.title) then
                note(where .. ": skip " .. q.title .. " (" .. refusal .. ")")
            end
        end
    end
end

-- The giver shows its list again right after a step of this talk and nothing is left to do: the server
-- left the window open (the stock one closes it after an accept or a turn-in), so it is closed here.
local function onList(read, close, where)
    if not settings then return end
    local s = visit()
    if s.skip or not enabled() then return end
    local result = pick(s, read())
    if result == nil and s.actedAt and GetTime() - s.actedAt <= SESSION_GAP then
        note(where .. ": nothing left, closed")
        close()
    end
end

local function onGossip()
    onList(function()
        return gossipActive(), gossipAvailable(), SelectGossipActiveQuest, SelectGossipAvailableQuest, "gossip"
    end, function() if CloseGossip then CloseGossip() end end, "gossip")
end

local function onGreeting()
    onList(function()
        return greetingActive(), greetingAvailable(), SelectActiveQuest, SelectAvailableQuest, "greeting"
    end, function() if CloseQuest then CloseQuest() end end, "greeting")
end

---------------------------------------------------------------------------------------------------
-- Quest panels
---------------------------------------------------------------------------------------------------
-- Where the open quest came from. The client fills the "npc" unit with the talker; for a quest started
-- by an item it is empty or the player, for a quest shared by a group member it is that player.
local function source()
    if not UnitExists("npc") or UnitIsUnit("npc", "player") then return "item" end
    if UnitIsPlayer("npc") then return "shared" end
    return "npc"
end
AQ.Source = source

local function onDetail()
    if not settings then return end
    local s = visit()
    if s.skip or not settings.questAutoAccept then return end
    local title = GetTitleText() or "?"
    local from = source()
    if s.tried["accept:" .. title] then
        -- The same quest shown again after this talk accepted it: the window is stale.
        if titleCount(title) > (s.acceptBefore[title] or 0) then closeQuest(title .. " (shown again after the accept)") end
        return
    end
    if from == "item" and not settings.questFromItems then note("detail: " .. title .. " (item quests off)") return end
    if from == "shared" and not settings.questShared then note("detail: " .. title .. " (shared quests off)") return end
    if QuestIsDaily and truthy(QuestIsDaily()) and not settings.questDaily then note("detail: " .. title .. " (daily off)") return end
    if questCount() >= MAX_QUESTS then warnFull(s) return end
    s.tried["accept:" .. title] = true
    local before = titleCount(title)
    s.acceptBefore[title] = before
    -- QuestGetAutoAccept is only logged: in 3.3.5 it is set for every quest opened from the gossip list
    -- (Nozdor, /fuiquest 2026-12-02), it does not mean the server accepted the quest.
    note("accept " .. title .. " (" .. from .. (QuestGetAutoAccept and truthy(QuestGetAutoAccept()) and ", auto flag" or "") .. ")")
    acted(s)
    AcceptQuest()
    watchClose("accept", title, before)
    chat(L("Принято: ", "Accepted: ") .. title)
end

local function onProgress()
    if not settings then return end
    local s = visit()
    local title = GetTitleText() or "?"
    s.progress[title] = true
    if s.skip or not settings.questAutoTurnIn then return end
    if not truthy(IsQuestCompletable()) then note("progress: " .. title .. " (not completable)") return end
    if (GetQuestMoneyToGet and GetQuestMoneyToGet() or 0) > 0 then
        note("progress: " .. title .. " (needs money)")
        chat(L("Задание «" .. title .. "» требует золото — сдайте его сами.",
            "\"" .. title .. "\" asks for money — hand it in yourself."))
        return
    end
    if not settings.questRepeatable and not questLog()[title] then
        note("progress: " .. title .. " (repeatable hand-in off)")
        return
    end
    if not try(s, "progress:" .. title) then return end
    note("continue " .. title)
    acted(s)
    CompleteQuest()
end

-- Reward highlight ---------------------------------------------------------------------------------
local glow, waiter

local function hideGlow()
    if glow then glow:Hide() end
    if waiter then waiter:SetScript("OnUpdate", nil) end
end
AQ.HideGlow = hideGlow

local function choiceButton(index)
    local fallback
    for i = 1, MAX_NUM_ITEMS or 10 do
        local button = _G["QuestInfoItem" .. i] or _G["QuestRewardItem" .. i]
        if button and button:IsShown() then
            if button.type == "choice" and button:GetID() == index then return button end
            if i == index and not button.type then fallback = button end
        end
    end
    return fallback
end

local function showGlow(button)
    if not glow then
        glow = CreateFrame("Frame", "ForeverStockUIQuestRewardGlow", UIParent)
        glow:EnableMouse(false)
        local light = glow:CreateTexture(nil, "OVERLAY")
        light:SetTexture("Interface\\QuestFrame\\UI-QuestItemHighlight")
        light:SetBlendMode("ADD")
        light:SetVertexColor(1, 0.8, 0.3)
        light:SetSize(256, 64)
        glow.light = light
        local coin = glow:CreateTexture(nil, "OVERLAY")
        coin:SetTexture("Interface\\MoneyFrame\\UI-GoldIcon")
        coin:SetSize(14, 14)
        glow.coin = coin
    end
    glow:SetParent(button)
    glow:SetFrameLevel(button:GetFrameLevel() + 3)
    glow:ClearAllPoints()
    glow:SetAllPoints(button)
    glow.light:ClearAllPoints()
    glow.light:SetPoint("TOPLEFT", button, "TOPLEFT", -8, 7)
    local icon = _G[(button:GetName() or "") .. "IconTexture"] or button
    glow.coin:ClearAllPoints()
    glow.coin:SetPoint("TOPRIGHT", icon, "TOPRIGHT", 4, 4)
    glow.button = button
    glow:Show()
end

-- Index, price and link of the most valuable choice; `missing` when some item data has not arrived yet.
local function bestChoice(choices)
    local best, bestPrice, bestLink, missing = nil, 0, nil, false
    for i = 1, choices do
        local link = GetQuestItemLink("choice", i)
        local price = link and select(11, GetItemInfo(link))
        if not price then
            missing = true
        elseif price > bestPrice then
            best, bestPrice, bestLink = i, price, link
        end
    end
    return best, bestPrice, bestLink, missing
end
AQ.BestChoice = bestChoice

local function highlight(choices, title)
    local started = GetTime()
    local function settle(final)
        local best, price, link, missing = bestChoice(choices)
        if missing and not final then return false end
        if best then
            local button = choiceButton(best)
            if button then showGlow(button) end
            note("reward choice: " .. title .. " -> " .. best)
            chat(L("Выберите награду. Самая дорогая у торговца: ", "Pick a reward. Most valuable at a vendor: ")
                .. (link or "?") .. " (" .. GetCoinTextureString(price) .. ")")
        else
            note("reward choice: " .. title .. " (no prices)")
            chat(L("Выберите награду.", "Pick a reward."))
        end
        return true
    end
    if settle(false) then return end
    waiter = waiter or CreateFrame("Frame")
    local elapsed = 0
    waiter:SetScript("OnUpdate", function(self, delta)
        elapsed = elapsed + delta
        if elapsed < 0.2 then return end
        elapsed = 0
        if QuestFrameRewardPanel and not QuestFrameRewardPanel:IsShown() then self:SetScript("OnUpdate", nil) return end
        if settle(GetTime() - started >= PRICE_WAIT) then self:SetScript("OnUpdate", nil) end
    end)
end

local function onComplete()
    hideGlow()
    if not settings then return end
    local s = visit()
    if s.skip or not settings.questAutoTurnIn then return end
    local title = GetTitleText() or "?"
    local before = titleCount(title)
    if not settings.questRepeatable and not s.progress[title] and before == 0 then
        note("reward: " .. title .. " (repeatable hand-in off)")
        return
    end
    local choices = GetNumQuestChoices() or 0
    if choices > 1 then highlight(choices, title) return end
    if not try(s, "reward:" .. title) then return end
    local xp = GetRewardXP and GetRewardXP() or 0
    local money = GetRewardMoney and GetRewardMoney() or 0
    local link = choices == 1 and GetQuestItemLink("choice", 1) or nil
    note("reward " .. title)
    acted(s)
    GetQuestReward(choices == 1 and 1 or 0)
    watchClose("reward", title, before)
    local parts = {}
    if link then parts[#parts + 1] = link end
    if xp > 0 then parts[#parts + 1] = xp .. L(" опыта", " XP") end
    if money > 0 then parts[#parts + 1] = GetCoinTextureString(money) end
    chat(L("Сдано: ", "Turned in: ") .. title .. (#parts > 0 and (" (" .. table.concat(parts, ", ") .. ")") or ""))
end

local function onClosed()
    if session then session.closedAt = GetTime() end
end

---------------------------------------------------------------------------------------------------
-- /fuiquest: what the client returned at the current quest giver, and the last decisions
---------------------------------------------------------------------------------------------------
local function yes(v) return v and "1" or "-" end

function AQ.Report(what)
    if what == "clear" then
        for i = #log, 1, -1 do log[i] = nil end
        ui.Print(L("Журнал автоквестов очищен.", "Auto quest log cleared."))
        return
    end
    ui.Print(L("Автоквесты (Shift + ПКМ): принятие ", "Auto quests (Shift + right click): accept ") .. yes(settings.questAutoAccept)
        .. L(", сдача ", ", turn in ") .. yes(settings.questAutoTurnIn)
        .. L(", в журнале ", ", in log ") .. questCount() .. "/" .. MAX_QUESTS)
    ui.Print(("click watch: %s, talk: %s"):format(IsMouseButtonDown and "yes" or "NO (IsMouseButtonDown missing)",
        session and ((session.armed and "on" or "off") .. (session.closedAt and ", closed" or ", open")) or "none"))
    if UnitExists("npc") or (GossipFrame and GossipFrame:IsShown()) or (QuestFrame and QuestFrame:IsShown()) then
        ui.Print(("npc: %s (%s), %s"):format(tostring(UnitName("npc")), tostring(UnitGUID("npc")), source()))
        local quests = questLog()
        local active, available = gossipActive(), gossipAvailable()
        if #active + #available == 0 then active, available = greetingActive(), greetingAvailable() end
        for _, q in ipairs(active) do
            local entry = quests[q.title]
            ui.Print(("  ? %s | trivial %s | client complete %s | log %s%s | %s"):format(q.title, yes(q.trivial),
                q.complete == nil and "n/a" or yes(q.complete), entry and "yes" or "no",
                entry and entry.complete and (entry.noGoals and ", no goals" or ", complete") or "",
                activeRefusal(q, quests) or "turn in"))
        end
        for _, q in ipairs(available) do
            ui.Print(("  ! %s | trivial %s | daily %s | repeatable %s | %s"):format(q.title, yes(q.trivial),
                yes(q.daily), yes(q.repeatable), availableRefusal(q) or "accept"))
        end
        if active.stride or available.stride then
            ui.Print(("  gossip stride: active %s, available %s"):format(tostring(active.stride), tostring(available.stride)))
        end
    end
    for i = math.max(1, #log - 14), #log do ui.Print("  " .. log[i]) end
end

---------------------------------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------------------------------
local handlers = {
    GOSSIP_SHOW = onGossip,
    QUEST_GREETING = onGreeting,
    QUEST_DETAIL = onDetail,
    QUEST_PROGRESS = onProgress,
    QUEST_COMPLETE = onComplete,
    QUEST_FINISHED = function() hideGlow() onClosed() end,
    GOSSIP_CLOSED = onClosed,
}

-- Right button poll and the check of windows left open. Errors go through SafeCall like the events.
local function step()
    if not settings then return end
    pollMouse()
    if closer then checkCloser() end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self, event, ...)
    if event == "PLAYER_LOGIN" then
        self:UnregisterEvent("PLAYER_LOGIN")
        settings = ui.Settings()
        settings.questTrigger = nil   -- the removed "always / Shift + click" choice (2026-11-28)
        for name in pairs(handlers) do self:RegisterEvent(name) end
        SLASH_FOREVERSTOCKQUEST1 = "/fuiquest"
        SlashCmdList.FOREVERSTOCKQUEST = function(message) AQ.Report((message or ""):match("^%s*(%S*)")) end
        self:SetScript("OnUpdate", function() ui.SafeCall(step) end)
        return
    end
    local handler = handlers[event]
    if handler then ui.SafeCall(handler, ...) end
end)

AQ.Apply = function() if settings and not settings.questAutoTurnIn then hideGlow() end end
AQ.Log = log
AQ.Session = function() return session end
