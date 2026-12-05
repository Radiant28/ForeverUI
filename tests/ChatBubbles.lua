-- ChatBubbles.lua: own bubbles above ForeverUI plates and restyled client bubbles. Run from the addon root (INDEX.md).
local forbidden = { "C_Timer", "BackdropTemplate", "SetShown(", "SetColorTexture", "SetAtlas", "C_NamePlate" }
do
    local file = assert(io.open("ChatBubbles.lua", "r"))
    local source = file:read("*a")
    file:close()
    for _, word in ipairs(forbidden) do assert(not source:find(word, 1, true), "forbidden API: " .. word) end
end

local now = 100
function GetTime() return now end
local cvars = { chatBubbles = "1", chatBubblesParty = "1" }
function GetCVar(name) return cvars[name] end
local me = "Ксандр"
function UnitName(unit)
    if unit == "player" then return me end
    if unit == "target" then return _G.targetName end
end
function UnitGUID(unit)
    if unit == "target" then return _G.targetGUID end
    if unit == "player" then return _G.playerGUID end
end
STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
ICON_TAG_LIST = { star = 1, rt1 = 1, ["звезда"] = 1 }
ICON_LIST = { "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:" }
SlashCmdList = {}
local printed = {}

local function region(kind, parent)
    local r = { kind = kind, parent = parent, shown = true, alpha = 1, points = {} }
    function r:GetObjectType() return self.kind end
    function r:SetTexture(path) self.texture = path end
    function r:GetTexture() return self.texture end
    function r:SetVertexColor(...) self.color = { ... } end
    function r:SetTexCoord(...) self.coords = { ... } end
    function r:SetWidth(w) self.width = w end
    function r:SetHeight(h) self.height = h end
    function r:GetHeight() return self.height or 0 end
    function r:SetPoint(...) self.points[#self.points + 1] = { ... } end
    function r:ClearAllPoints() self.points = {} end
    function r:Show() self.shown = true end
    function r:Hide() self.shown = false end
    function r:IsShown() return self.shown end
    function r:SetAlpha(a) self.alpha = a end
    function r:GetAlpha() return self.alpha end
    function r:SetFont(f, size, flags) self.font = { f, size, flags } end
    function r:GetFont() return self.font and self.font[1], self.font and self.font[2] end
    function r:SetJustifyH() end function r:SetJustifyV() end
    function r:SetSpacing(s) self.spacing = s end
    function r:SetShadowColor() end function r:SetShadowOffset() end
    function r:SetText(t) self.text = t end
    function r:GetText() return self.text end
    function r:SetTextColor(r_, g, b) self.textColor = { r_, g, b } end
    function r:GetTextColor() local c = self.textColor or { 1, 1, 1 }; return c[1], c[2], c[3] end
    -- 6 px per byte is enough for the width logic; explicit "\n" lines: widest line, font size + spacing per line.
    function r:GetStringWidth()
        local widest, fs = 0, (self.font and self.font[2] or 12)
        for line in ((self.text or "") .. "\n"):gmatch("(.-)\n") do
            local w = 0
            local pos = 1
            while true do
                local s, e, h, tw = line:find("|T[^:|]+:(%d+):?(%d*)|t", pos)
                if not s then
                    w = w + #(line:sub(pos)) * 6
                    break
                end
                w = w + #(line:sub(pos, s - 1)) * 6 + (tonumber(tw) or tonumber(h) or fs)
                pos = e + 1
            end
            widest = math.max(widest, w)
        end
        return widest
    end
    function r:GetStringHeight()
        local _, breaks = (self.text or ""):gsub("\n", "")
        local h = self.font and self.font[2] or 12
        return (breaks + 1) * h + breaks * (self.spacing or 0)
    end
    return r
end

local function frame(kind, parent, name)
    local f = region(kind or "Frame", parent)
    f.name, f.children, f.regions, f.scripts, f.level, f.strata, f.scale = name, {}, {}, {}, 1, "MEDIUM", 1
    if parent and parent.children then parent.children[#parent.children + 1] = f end
    function f:GetName() return self.name end
    function f:CreateTexture() local t = region("Texture", self); self.regions[#self.regions + 1] = t; return t end
    function f:CreateFontString() local t = region("FontString", self); self.regions[#self.regions + 1] = t; return t end
    function f:GetRegions() return unpack(self.regions) end
    function f:GetChildren() return unpack(self.children) end
    function f:GetNumChildren() return #self.children end
    function f:SetScript(n, fn) self.scripts[n] = fn end
    function f:GetScript(n) return self.scripts[n] end
    function f:RegisterEvent(e) self.events = self.events or {}; self.events[e] = true end
    function f:UnregisterEvent(e) if self.events then self.events[e] = nil end end
    function f:EnableMouse() end
    function f:SetAllPoints() end
    function f:SetBackdrop(b) self.backdrop = b end
    function f:SetBackdropColor(...) self.bg = { ... } end
    function f:SetBackdropBorderColor(...) self.border = { ... } end
    function f:SetParent(p) self.parent = p end
    function f:GetParent() return self.parent end
    function f:SetFrameStrata(s) self.strata = s end
    function f:GetFrameStrata() return self.strata end
    function f:SetFrameLevel(l) self.level = l end
    function f:GetFrameLevel() return self.level end
    function f:SetScale(s) self.scale = s end
    function f:GetEffectiveScale()
        local s, p = 1, self
        while p do s = s * (p.scale or 1); p = p.parent end
        return s
    end
    function f:GetAlpha() return self.alpha end
    function f:GetCenter() return self.cx, self.cy end
    function f:GetBottom() return self.by end
    function f:IsVisible()
        local p = self
        while p do
            if p.shown == false then return false end
            p = p.parent
        end
        return true
    end
    return f
end
function CreateFrame(kind, name, parent) return frame(kind, parent, name) end
UIParent = frame("Frame", nil, "UIParent")
WorldFrame = frame("Frame", nil, "WorldFrame")

-- A ForeverUI plate view: identity, name above the bar, aura row with four slots.
local function plateView(name, guid)
    local plate = frame("Frame", WorldFrame)
    local view = frame("Frame", plate)
    view.infoActive, view.identityName, view.identityGUID, view.level = true, name, guid, 5
    view.name = region("FontString", view)
    view.name:SetText(name)
    view.auraRow = frame("Frame", view)
    for i = 1, 4 do view[i] = frame("Frame", view.auraRow); view[i]:Hide() end
    return view, plate
end

local views = {}
local ui = { russian = true, wfn = { active = true, db = { namePlace = "above" } } }
function ui.L(ru) return ru end
-- Saved keys of the removed "Chat bubbles" page must be wiped when the config loads.
local settings = { bubblesLook = "flat", bubblesMax = 2, bubblesFontSize = 20 }
function ui.Settings() return settings end
local callbacks = {}
function ui.RegisterCallback(event, fn) callbacks[event] = callbacks[event] or {}; table.insert(callbacks[event], fn) end
function ui.Print(text) printed[#printed + 1] = text end
function ui.wfn.FindCombatTextAnchor(guid, name)
    local match
    for _, view in ipairs(views) do
        if view.infoActive and view:IsVisible() then
            if guid and guid == view.identityGUID then return view end
            if name and name == view.identityName and not (guid and view.identityGUID) then
                if match == nil then match = view else match = false end
            end
        end
    end
    return match or nil
end

assert(loadfile("ChatBubbles.lua"))("ForeverUI", ui)
local CB = ui.ChatBubbles
local driver
local created = {}
local oldCreate = CreateFrame
function CreateFrame(kind, name, parent) local f = oldCreate(kind, name, parent); created[#created + 1] = f; return f end

-- Driver: reload with the recorder so the event frame is known.
assert(loadfile("ChatBubbles.lua"))("ForeverUI", ui)
CB = ui.ChatBubbles
for _, f in ipairs(created) do if f.events and f.events.CHAT_MSG_SAY then driver = f end end
assert(driver and driver.events.CHAT_MSG_YELL and driver.events.CHAT_MSG_MONSTER_SAY, "chat events registered")

local function fire(event, text, sender, guid)
    driver.scripts.OnEvent(driver, event, text, sender, "", "", "", "", 0, 0, "", 0, 1, guid)
end
local function tick(seconds)
    local step = 0.05
    local left = seconds
    while left > 1e-9 do
        now = now + step
        left = left - step
        local update = driver.scripts.OnUpdate
        if update then update(driver, step) end
    end
end
local function bubbleOf(key) return CB.Active()[key] end

-- 0. Removed settings are forgotten on ConfigLoaded; only bubblesEnabled stays.
for _, fn in ipairs(callbacks.ConfigLoaded or {}) do fn() end
assert(settings.bubblesLook == nil and settings.bubblesMax == nil and settings.bubblesFontSize == nil, "old keys wiped")

-- 1. Art: every file exists as an uncompressed 32-bit TGA with power-of-two sides.
local function pow2(v) return v > 0 and v == 2 ^ math.floor(math.log(v) / math.log(2) + 0.5) end
for _, name in ipairs({ "Frame", "Glow", "Tail", "Gem", "Crystal" }) do
    local path = "Art/Bubbles/Bubble-" .. name .. CB.LOOK.index .. ".tga"
    local file = assert(io.open(path, "rb"), "missing " .. path)
    local header = file:read(18)
    file:close()
    local w, h = header:byte(13) + header:byte(14) * 256, header:byte(15) + header:byte(16) * 256
    assert(header:byte(3) == 2 and header:byte(17) == 32 and pow2(w) and pow2(h), path .. ": 32-bit, power of two")
end

-- 2. Say above a player's plate: parent, anchor, bronze chrome, gem in the channel colour, faint glow.
local look = CB.LOOK
local alice = plateView("Алиса", "0x0000000000000001")
views[1] = alice
fire("CHAT_MSG_SAY", "Привет", "Алиса", "0x0000000000000001")
local b = bubbleOf("0x0000000000000001")
local c = b.chrome
assert(b and b.view == alice and b.parent == WorldFrame and b.kind == "say",
    "say bubble on the speaker's plate, parented to WorldFrame so the plate's fade does not dim it")
assert(b.text.text == "Привет" and b.anchor == alice.name, "anchored above the name")
assert(c.frame[1].texture:find("Bubble%-Frame2$") and c.glow[5].texture:find("Bubble%-Glow2$")
    and c.tail.texture:find("Bubble%-Tail2$") and c.bezel.texture:find("Bubble%-Gem2$")
    and c.crystal.texture:find("Bubble%-Crystal2$"), "bronze, dark stone files")
assert(c.frame[1].width == 18 and c.frame[1].coords[2] == look.u and c.frame[9].coords[4] == 1, "corner slice")
assert(c.frame[5].coords[1] == look.u and c.frame[5].coords[3] == look.v, "centre slice stretches")
assert(c.crystal.color[1] == 1 and c.crystal.color[2] == 0.84 and c.bezel.color[2] == 1, "gem tinted, bezel not")
assert(math.abs(c.glow[1].color[4] - 0.22) < 1e-6, "faint channel glow")
assert(b.width == #"Привет" * 6 + 2 * (look.inset + 5) and b.height == 15 + 2 * (look.inset + 3),
    "padded inside the border: " .. b.width .. "x" .. b.height)
assert(b.strata == "LOW" and b.level == alice.level + 20, "regular layer above the plates")
assert(b.alpha == 0 and b.points[1][5] < look.tail + 2, "starts invisible and lower")
tick(0.05)
assert(b.scale < 0.85 and b.alpha > 0 and b.alpha < 1, "pop starts small and fades in: " .. b.scale)
local peak = 0
for _ = 1, 6 do tick(0.05); peak = math.max(peak, b.scale) end
assert(peak > 1.01 and peak < 1.08, "small overshoot: " .. peak)
assert(b.alpha == 1 and b.scale == 1 and b.rise == 0 and b.points[1][5] == look.tail + 2, "intro finished")
assert(c.frame[5].color[4] == 0.92 and c.tail.color[4] == 0.92, "nearly opaque background")
alice.scale = 0.8
tick(0.3)
assert(math.abs(b.scale - 0.8) < 1e-6 and b.alpha == 1, "follows the plate's scale, not its fade")
alice.scale = 1
tick(0.35)
assert(b.scale == 1, "scale back with the plate")

-- 3. Size: a tiny message keeps two corners and the gem; long text wraps at 220 px.
fire("CHAT_MSG_SAY", "!", "Алиса", "0x0000000000000001")
assert(bubbleOf("0x0000000000000001") == b and b.width == 2 * 18 + 14 and b.height == 37, "minimum box: "
    .. b.width .. "x" .. b.height)
-- Word wrap by the bubble itself: 40 words of 60 px fit 3 per 220 px line → 14 lines (the old estimate
-- natural / 220 gave 12, and the last lines sat on the bottom border).
fire("CHAT_MSG_SAY", string.rep("слово ", 40), "Алиса", "0x0000000000000001")
local _, breaks = b.text.text:gsub("\n", "")
assert(b.lines == 14 and breaks == 13, "wrapped by words: " .. tostring(b.lines))
assert(b.width == 3 * 60 + 2 * 6 + 2 * (look.inset + 5), "box as wide as the widest line: " .. b.width)
assert(b.height == math.ceil(14 * 12 * 1.2) + 2 * (look.inset + 3), "box holds every line: " .. b.height)
assert(b.text.width >= 3 * 220, "font string never wraps by itself")
-- A link keeps its spaces; a word wider than the bubble is cut by letters.
local link = "|cff1eff00|Hitem:1:0|h[Очень большой меч]|h|r"
local lines = CB.Wrap(b.text, "Продам " .. link .. " дёшево", 220)
assert(#lines == 3 and lines[2] == link, "link kept whole on its own line (wider than the bubble in this mock)")
local cut = CB.Wrap(b.text, string.rep("а", 30), 220)
assert(#cut == 2 and #cut[1] == 36 and #cut[2] == 24, "long word cut by letters")

-- 4. Auras: above the aura row, also when they appear after the intro.
tick(0.3)
alice[2]:Show()
tick(0.05)
assert(b.anchor == alice.auraRow, "re-anchored above auras")
alice[2]:Hide()
tick(0.05)
assert(b.anchor == alice.name, "back above the name")

-- 5. Yell: red gem, larger text, glow flash that settles; also when it replaces an older message.
local bob = plateView("Боб", "0x0000000000000002")
views[2] = bob
fire("CHAT_MSG_SAY", "Привет", "Боб", "0x0000000000000002")
tick(0.5)
fire("CHAT_MSG_YELL", "Атака!", "Боб", "0x0000000000000002")
local y = bubbleOf("0x0000000000000002")
tick(0.05)
assert(y.kind == "yell" and y.text.font[2] == 14 and y.chrome.crystal.color[2] == 0.3, "yell style")
assert(y.chrome.glow[1].color[4] > 0.5, "yell flash on a replaced bubble")
tick(0.4)
assert(math.abs(y.chrome.glow[1].color[4] - 0.22) < 1e-6, "flash settles")

-- 6. Mention: bright gold glow and the top layer; the target's bubble is on top too.
fire("CHAT_MSG_SAY", "Ксандр, иди сюда", "Боб", "0x0000000000000002")
assert(y.mention and y.strata == "MEDIUM" and y.chrome.crystal.color[2] == 0.82
    and math.abs(y.chrome.glow[1].color[4] - 0.65) < 1e-6 and y.chrome.glow[1].color[2] == 0.82, "mention")
alice.priority = "target"
fire("CHAT_MSG_SAY", "Цель говорит", "Алиса", "0x0000000000000001")
assert(b.strata == "MEDIUM", "target bubble on top")
alice.priority = nil

-- 7. Duration follows reading speed and the bubble expires.
assert(CB.Duration("Привет") == 3.5, "short message keeps the minimum")
assert(math.abs(CB.Duration(string.rep("а", 150)) - (1.5 + 10)) < 1e-6, "150 letters at 15/s")
assert(CB.Duration(string.rep("а", 600)) == 14, "capped")
fire("CHAT_MSG_SAY", "Пока", "Алиса", "0x0000000000000001")
tick(0.1)
assert(b.scale > 1 and b.alpha == 1, "replacement bumps without a new fade-in: " .. b.scale)
tick(0.2)
assert(b.scale == 1, "bump settles")
tick(2.9)
assert(b.alpha > 0 and b.alpha < 1 and b.scale < 1 and b.rise < 0, "fades, shrinks and floats up near the end")
tick(0.5)
assert(not bubbleOf("0x0000000000000001") and not b.shown, "expired and released")

-- 8. Raid icons; pooled frame reused (zero |T in FontString).
fire("CHAT_MSG_SAY", "Бей {звезда}!", "Алиса", "0x0000000000000001")
local rb = bubbleOf("0x0000000000000001")
assert(rb and rb.display:find("UI-RaidTargetingIcon_1:0|t", 1, true), "raid icon tag in display")
assert(not rb.text.shown and (rb.text.text or "") == "", "b.text hidden when icon overlay is used")
assert(rb.smileys[1] and rb.smileys[1].shown and rb.smileys[1].texture == "Interface\\TargetingFrame\\UI-RaidTargetingIcon_1",
    "raid icon rendered as Texture overlay")
assert(rb.segs[1] and rb.segs[1].shown and rb.segs[1].text == "Бей"
    and rb.segs[2] and rb.segs[2].shown and rb.segs[2].text == "!", "plain text segments around raid icon")
local reused = rb
assert(reused == b or reused == y, "a pooled frame is reused")
b = reused

-- 9. No plate: no own bubble, the log records it.
fire("CHAT_MSG_SAY", "Я далеко", "Вася", "0x0000000000000009")
assert(not bubbleOf("0x0000000000000009") and CB.Log()[1].name == "Вася" and CB.Log()[1].bubble == false, "logged")

-- 10. Plate recycled for another unit: hidden, back when the speaker's plate returns.
alice.identityName, alice.identityGUID = "Волк", "0xF130000000000001"
tick(0.1)
assert(not b.shown, "hidden on a recycled plate")
local alice2 = plateView("Алиса", "0x0000000000000001")
views[3] = alice2
tick(0.3)
assert(b.shown and b.view == alice2 and b.parent == WorldFrame, "moved to the speaker's new plate")

-- 11. Party (blue) and NPC speech by name (no GUID).
fire("CHAT_MSG_PARTY", "Группа", "Боб", "0x0000000000000002")
local p = bubbleOf("0x0000000000000002")
assert(p.kind == "party" and p.chrome.crystal.color[3] == 1, "party blue")
local npc = plateView("Стражник", nil)
views[4] = npc
fire("CHAT_MSG_MONSTER_SAY", "Стой!", "Стражник", "")
assert(bubbleOf("Стражник") and bubbleOf("Стражник").kind == "npc", "npc speech by name")

-- 11b. Every chat: numbered channels (LFG, trade, own), raid warning, battleground, guild, officer, whispers.
local function fireChannel(text, sender, guid, zoneID, baseName, channelString)
    driver.scripts.OnEvent(driver, "CHAT_MSG_CHANNEL", text, sender, "", channelString or "", "", "", zoneID, 4,
        baseName or "", 0, 1, guid)
end
for _, event in ipairs({ "CHAT_MSG_CHANNEL", "CHAT_MSG_RAID_WARNING", "CHAT_MSG_BATTLEGROUND",
    "CHAT_MSG_BATTLEGROUND_LEADER", "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER", "CHAT_MSG_WHISPER" }) do
    assert(driver.events[event], event .. " registered")
end
local bob = "0x0000000000000002"
fireChannel("Ищу танка в ЦЛК", "Боб", bob, 26, "ПоискСпутников", "4. Поиск спутников")
assert(bubbleOf(bob).kind == "channel" and bubbleOf(bob).raw == "Ищу танка в ЦЛК", "lfg channel")
fireChannel("Продам руду", "Боб", bob, 2, "Торговля", "2. Торговля - Даларан")
assert(bubbleOf(bob).raw == "Продам руду", "trade channel")
fireChannel("Свой канал", "Боб", bob, 0, "мой", "5. мой")
assert(bubbleOf(bob).raw == "Свой канал", "own channel")
for event, kind in pairs({ CHAT_MSG_RAID_WARNING = "warning", CHAT_MSG_BATTLEGROUND = "bg",
    CHAT_MSG_BATTLEGROUND_LEADER = "bg", CHAT_MSG_GUILD = "guild", CHAT_MSG_OFFICER = "officer",
    CHAT_MSG_WHISPER = "whisper", CHAT_MSG_RAID = "raid", CHAT_MSG_RAID_LEADER = "raid",
    CHAT_MSG_PARTY_LEADER = "party" }) do
    fire(event, "Текст " .. event, "Боб", bob)
    assert(bubbleOf(bob).kind == kind and bubbleOf(bob).raw == "Текст " .. event, event)
end
fire("CHAT_MSG_GUILD", "Гильдия", "Боб", bob)
assert(bubbleOf(bob).text.font[2] == 12, "normal size")
fire("CHAT_MSG_RAID_WARNING", "Все из огня!", "Боб", bob)
assert(bubbleOf(bob).flashAt and bubbleOf(bob).text.font[2] == 14, "raid warning is loud")
fire("CHAT_MSG_PARTY", "Группа", "Боб", bob)

-- 12. Cap of 6: the oldest leave first.
for i = 1, 6 do
    local v = plateView("Игрок" .. i, "0x00000000000001" .. i)
    views[#views + 1] = v
    fire("CHAT_MSG_SAY", "Сообщение " .. i, "Игрок" .. i, "0x00000000000001" .. i)
end
tick(0.3)
local alive = 0
for _ in pairs(CB.Active()) do alive = alive + 1 end
assert(alive == 6, "cap applied: " .. alive)
-- All six came in the same frame (same GetTime): arrival order still keeps the newest.
assert(bubbleOf("0x000000000000016") and bubbleOf("0x000000000000011"), "newest kept, oldest of the batch kept")
assert(not bubbleOf("0x0000000000000001"), "the oldest bubble left first")

-- 13. Client bubbles (a speaker without a plate): bronze chrome, gem from the client's text colour, duplicates muted.
local native = frame("Frame", WorldFrame)
local bg = native:CreateTexture(); bg:SetTexture("Interface\\Tooltips\\ChatBubble-Background")
local text = native:CreateFontString(); text:SetText("Я тут"); text:SetTextColor(1, 0.25, 0.25)
fire("CHAT_MSG_SAY", "Я тут", "Вася", "0x0000000000000009")
tick(0.15)
local n = CB.Natives()[native]
assert(n and n.skinned and bg.texture == nil and n.chrome.shown, "client bubble in bronze")
assert(n.chrome.crystal.color[1] == 1 and n.chrome.crystal.color[2] == 0.25, "gem from the client's text colour")
assert(native.alpha == 1, "no own bubble with this text: stays visible")
text:SetText("Сообщение 6")
tick(0.15)
assert(native.alpha == 0 and n.muted, "duplicate muted")
text:SetText("Другое")
fire("CHAT_MSG_SAY", "Другое", "Вася", "0x0000000000000009")
tick(0.15)
assert(native.alpha == 1 and not n.muted, "unmuted for a new message")

-- 13b. Own character (no plate): the same ForeverUI bubble, hung on the client's bubble of the message, which is
-- muted. A linked item keeps its quality colour even when the client's bubble shows it plain.
local mine = "0x0000000000000099"
local selfNative = frame("Frame", WorldFrame)
selfNative.level = 3
local selfBg = selfNative:CreateTexture(); selfBg:SetTexture("Interface\\Tooltips\\ChatBubble-Background")
local selfText = selfNative:CreateFontString(); selfText:SetTextColor(1, 1, 1)
local sword = "|cff1eff00|Hitem:2:0|h[Меч]|h|r"
selfText:SetText("Ксандр продаёт [Меч]")
fire("CHAT_MSG_SAY", "Ксандр продаёт " .. sword, me, mine)
local s = bubbleOf(mine)
local sn = CB.Natives()[selfNative]
assert(s and s.self and s.native == selfNative and s.parent == WorldFrame, "own bubble on the client's bubble")
assert(s.text.text:find("|cff1eff00[Меч]|r", 1, true) and not s.text.text:find("|H", 1, true),
    "linked item keeps its colour, without the hyperlink wrapper: " .. tostring(s.text.text))
assert(selfNative.alpha == 0 and sn.muted and sn.claim == "Ксандр продаёт [Меч]", "client's bubble muted")
assert(s.chrome.frame[1].texture:find("Bubble%-Frame2$") and s.chrome.crystal.color[2] == 0.84
    and s.text.textColor[1] == 0.97 and s.text.font[2] == 12, "same look and say style as other speakers")
assert(not s.mention and math.abs(s.chrome.glow[1].color[4] - 0.22) < 1e-6, "your own name is not a mention")
assert(s.points[1][1] == "BOTTOM" and s.points[1][2] == selfNative and s.points[1][3] == "BOTTOM"
    and s.points[1][5] == -8, "box bottom on the client's bubble, starts lower")
assert(s.strata == "MEDIUM" and s.level == 23 and s.alpha == 0, "top layer, starts invisible")
assert(CB.Log()[1].self and CB.Log()[1].path == "client" and CB.Log()[1].bubble, "logged as own, client bubble")
tick(0.05)
assert(s.shown and s.scale < 0.85 and s.alpha > 0 and s.alpha < 1, "same pop as other speakers: " .. s.scale)
local selfPeak = 0
for _ = 1, 6 do tick(0.05); selfPeak = math.max(selfPeak, s.scale) end
assert(selfPeak > 1.01 and selfPeak < 1.08 and s.alpha == 1 and s.scale == 1 and s.points[1][5] == 0, "intro done")
assert(CB.BubbleFor(mine) == s, "BubbleFor gives the own bubble")
tick(0.3)
assert(selfNative.alpha == 0 and sn.muted, "client's bubble stays muted while ours shows")
assert(selfText.alpha == 0 and sn.skinned and not sn.chrome.shown and selfBg.texture == nil,
    "muted as regions too: text hidden, bronze chrome hidden, client art gone")
-- The client puts its bubble's alpha back (the 2026-12-02 report: the message showed twice): quiet again next frame.
selfNative.alpha, selfText.alpha = 1, 1
tick(0.05)
assert(selfNative.alpha == 0 and selfText.alpha == 0 and sn.resets == 1, "alpha held at 0, counted")

-- The client draws the bubble of the next message a frame later (here: reuses the frame): pending, then a bump.
fire("CHAT_MSG_YELL", "Сюда!", me, mine)
assert(CB.Pending() and CB.Pending().text == "Сюда!" and s.raw ~= "Сюда!", "waits for the client's bubble")
assert(CB.Log()[1].path == "waiting", "logged as waiting")
selfText:SetText("Сюда!")
tick(0.05)
assert(not CB.Pending() and s.raw == "Сюда!" and s.kind == "yell" and s.text.font[2] == 14, "took the new text")
assert(s.bumpAt and s.flashAt and selfNative.alpha == 0 and sn.claim == "Сюда!", "bump, yell flash, still muted")
assert(CB.Log()[1].path == "client", "log updated")
-- Raid icons: {звезда} here, a texture in the client's bubble.
selfText:SetText("Бей |TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:0|t!")
fire("CHAT_MSG_SAY", "Бей {звезда}!", me, mine)
assert(s.raw == "Бей {звезда}!" and not CB.Pending(), "matched despite the icon")

-- The client hides its bubble before our reading time: ours leaves from a pin at the last spot.
selfNative.cx, selfNative.cy, selfNative.by, selfNative.scale = 512, 400, 380, 2
WorldFrame.scale = 0.5
tick(1)
selfNative:Hide()
tick(0.05)
assert(s.native == nil and s.host == s.pin and s.pin.shown, "pinned after the client's bubble left")
local pinPoint = s.pin.points[1]
assert(pinPoint[1] == "CENTER" and pinPoint[2] == WorldFrame and pinPoint[4] == 1024 and pinPoint[5] == 760,
    "pin where the client's bubble was (in WorldFrame units)")
assert(s.points[1][2] == s.pin and s.points[1][3] == "CENTER", "hangs on the pin")
assert(s.expire - now <= 0.45 + 1e-6 and CB.PathOf(s):find("pinned after 1.", 1, true), "leaves with the outro")
WorldFrame.scale, selfNative.scale = 1, 1
tick(0.5)
assert(not bubbleOf(mine) and not s.shown and not s.pin.shown, "released")
assert(sn.claim == nil, "claim dropped with the client's bubble")

-- The client keeps its bubble longer than our reading time: it stays muted, and wakes up for another message.
selfNative:Show()
selfText:SetText("Долго")
fire("CHAT_MSG_SAY", "Долго", me, mine)
s = bubbleOf(mine)
assert(s and s.native == selfNative and selfNative.alpha == 0, "attached again")
tick(4)
assert(not bubbleOf(mine) and selfNative.alpha == 0 and sn.claim == "Долго", "ours left, the client's stays muted")
selfText:SetText("Чужое")
fire("CHAT_MSG_SAY", "Чужое", "Вася", "0x0000000000000009")
tick(0.15)
assert(selfNative.alpha == 1 and not sn.muted and not sn.claim, "client's bubble back for another speaker")

-- Links: however the client writes the item in its bubble (plain, without brackets, codes escaped, cut short),
-- the own bubble finds it and shows the item in its quality colour.
local axe = "|cffa335ee|Hitem:3:0|h[Топор Тьмы]|h|r"
for _, clientText in ipairs({ "Беру [Топор Тьмы] себе", "Беру Топор Тьмы себе", "Беру " .. axe .. " себе",
    "Беру " .. axe:gsub("|", "||") .. " себе", "Беру [Топор Тьмы] се" }) do
    selfText:SetText(clientText)
    fire("CHAT_MSG_SAY", "Беру " .. axe .. " себе", me, mine)
    local own = bubbleOf(mine)
    assert(own and own.native == selfNative and not CB.Pending()
        and own.text.text:find("|cffa335ee[Топор Тьмы]|r", 1, true), "matched: " .. clientText:gsub("|", "!"))
end
assert(CB.MatchKey("Бей {звезда}!") == CB.MatchKey("Бей |TInterface\\Icon:0|t !"), "icons and spacing ignored")
-- Too short to be a cut: not the same message.
selfText:SetText("Да")
fire("CHAT_MSG_SAY", "Дальше", me, mine)
assert(CB.Pending(), "a short prefix is not a match")
tick(1.1)

-- No client bubble for this chat (guild): nothing drawn, logged with what the client's bubbles said.
fire("CHAT_MSG_GUILD", "Гильдии привет " .. sword, me, mine)
tick(1.1)
assert(not CB.Pending() and CB.Log()[1].path == "none", "no client bubble, no own bubble")
local seenDa = false
for _, seen in ipairs(CB.Log()[1].seen) do if seen == "Да" then seenDa = true end end
assert(CB.Log()[1].want:find("||Hitem", 1, true) and seenDa, "log keeps both texts")
tick(4)
assert(not bubbleOf(mine), "own bubble gone")

-- By GUID when known: a namesake from another realm is not you.
_G.playerGUID = mine
assert(CB.IsSelf(me, mine) and not CB.IsSelf(me, "0x00000000000000AA") and CB.IsSelf(me, nil), "self by GUID")
_G.playerGUID = nil

-- Off: the own bubble is released and the client's bubble comes back as it was.
selfText:SetText("Выключение")
fire("CHAT_MSG_SAY", "Выключение", me, mine)
assert(bubbleOf(mine) and selfNative.alpha == 0, "own bubble before switching off")
settings.bubblesEnabled = false
CB.Apply()
assert(not bubbleOf(mine) and not CB.Pending() and selfNative.alpha == 1 and not sn.claim
    and selfBg.texture == "Interface\\Tooltips\\ChatBubble-Background", "client's own bubble back when off")
fire("CHAT_MSG_SAY", "Выключение", me, mine)
tick(0.15)
assert(not bubbleOf(mine) and selfNative.alpha == 1, "nothing of ours while off")
settings.bubblesEnabled = true
CB.Apply()
selfText:SetText("Снова")
fire("CHAT_MSG_SAY", "Снова", me, mine)
assert(bubbleOf(mine) and selfNative.alpha == 0, "own bubble again when on")

-- 14. Off (checkbox on the Skins page): everything released, client look restored, nothing drawn.
settings.bubblesEnabled = false
CB.Apply()
assert(next(CB.Active()) == nil, "released when off")
assert(not n.skinned and not n.chrome.shown and bg.texture == "Interface\\Tooltips\\ChatBubble-Background",
    "client look restored")
fire("CHAT_MSG_SAY", "Тихо", "Алиса", "0x0000000000000001")
assert(next(CB.Active()) == nil, "nothing while off")
settings.bubblesEnabled = true
CB.Apply()
assert(n.skinned and n.chrome.shown, "client bubble in bronze again")

-- 15. Plates off: no own bubbles (also not for your own character).
ui.wfn.active = nil
fire("CHAT_MSG_SAY", "Нет плашек", "Алиса", "0x0000000000000001")
assert(not bubbleOf("0x0000000000000001") and CB.Log()[1].plates == false, "needs the ForeverUI plates")
selfText:SetText("Нет плашек у меня")
fire("CHAT_MSG_SAY", "Нет плашек у меня", me, mine)
assert(not CB.Pending() and not bubbleOf(mine) and CB.Log()[1].path == "noplates", "own: needs plates")
ui.wfn.active = true
selfText:SetText("Снова")
fire("CHAT_MSG_SAY", "Снова", me, mine)
assert(bubbleOf(mine) and bubbleOf(mine).native == selfNative, "own bubble with the plates back")

-- 16. Preview and /fuibubble.
_G.targetName, _G.targetGUID = "Алиса", "0x0000000000000001"
SlashCmdList.FOREVERUIBUBBLE("test")
assert(bubbleOf("0x0000000000000001"), "preview above the target")
_G.targetName, _G.targetGUID = nil, nil
SlashCmdList.FOREVERUIBUBBLE("")
local report = table.concat(printed, "\n")
assert(report:find("native shown=true", 1, true) and report:find("event SAY", 1, true), "/fuibubble report")
assert(report:find("path=client bubble", 1, true) and report:find("self=client", 1, true)
    and report:find("self=true", 1, true) and report:find("path=plate", 1, true), "/fuibubble shows the own path")
assert(report:find("own text: Гильдии привет ||cff1eff00", 1, true) and report:find("client bubble: Да", 1, true),
    "/fuibubble shows the unmatched texts")
assert(report:find("resets=", 1, true) and report:find("textAlpha=0", 1, true) and report:find("texts=1", 1, true),
    "/fuibubble shows how the client's bubble is muted")

-- 17. Driver sleeps when nothing is left.
tick(40)
assert(driver.scripts.OnUpdate == nil, "OnUpdate removed when idle")

-- 18. Smileys in bubbles: Blank.tga spacer + real Texture overlays, fade/scale, spacing, own punctuation smileys,
-- restyled client bubbles, and live RefreshSmileys().
do
    local bf = assert(io.open("Art/Smileys/Blank.tga", "rb"), "missing Blank.tga")
    local bh = bf:read(18)
    local bbody = bf:read("*a")
    bf:close()
    local bw, bh_ = bh:byte(13) + bh:byte(14) * 256, bh:byte(15) + bh:byte(16) * 256
    assert(bh:byte(3) == 2 and bh:byte(17) == 32 and pow2(bw) and pow2(bh_), "Blank.tga: 32-bit pow2")
    assert(#bbody == bw * bh_ * 4, "Blank.tga full body")
    for i = 4, #bbody, 4 do assert(bbody:byte(i) == 0, "Blank.tga must be 100% transparent") end
end

local smileyEnabled, smileySize = true, 28
ui.ChatExtras = {
    BubbleText = function(t, size)
        if not smileyEnabled then return t end
        local sz = size or smileySize
        local art = sz == 0 and "-32" or ""
        t = t:gsub(":%)", "|TInterface\\AddOns\\ForeverUI\\Art\\Smileys\\Smiley-smile" .. art .. ":" .. sz .. "|t")
        t = t:gsub(":%||%||", "|TInterface\\AddOns\\ForeverUI\\Art\\Smileys\\Smiley-neutral" .. art .. ":" .. sz .. "|t")
        t = t:gsub("%^%^", "|TInterface\\AddOns\\ForeverUI\\Art\\Smileys\\Smiley-happy" .. art .. ":" .. sz .. "|t")
        return t
    end,
}

local function assertNoInlineTex(b, label)
    assert(not (b.text.text or ""):find("|T", 1, true), label .. ": b.text has |T")
    for i, seg in ipairs(b.segs or {}) do
        if seg.shown then assert(not (seg.text or ""):find("|T", 1, true), label .. ": seg " .. i .. " has |T") end
    end
end

-- 18a. Own bubble above a plate: pooled FontString segments + Texture overlay on b.body (zero |T in FontString), box height >= icon + padding.
fire("CHAT_MSG_SAY", "Привет :)", "Алиса", "0x0000000000000001")
local sb = bubbleOf("0x0000000000000001")
assert(sb and not sb.text.shown and (sb.text.text or "") == "", "main FontString hidden for smiley bubble")
assertNoInlineTex(sb, "18a")
assert(sb.segs and sb.segs[1] and sb.segs[1].shown and sb.segs[1].text == "Привет", "plain text segment")
assert(sb.smileys and #sb.smileys >= 1 and sb.smileys[1].shown and sb.smileys[1].parent == sb.body
    and sb.smileys[1].texture == "Interface\\AddOns\\ForeverUI\\Art\\Smileys\\Smiley-smile"
    and sb.smileys[1].width == 28 and sb.smileys[1].height == 28, "real Texture overlay on b.body")
assert(sb.height >= 28 + 2 * (look.inset + 3), "box tall enough for 28 px smiley: " .. sb.height)
assert(sb.alpha == 0, "starts invisible with bubble alpha=0 (overlay inherits parent alpha)")
tick(0.05)
assert(sb.alpha > 0 and sb.alpha < 1 and sb.smileys[1].shown, "fades in together")
tick(0.25)
assert(sb.alpha == 1, "fully visible after intro")

-- 18b. Multi-line bubble with 28 px smileys puts smileys on separate rows without |T or overlapping height.
fire("CHAT_MSG_SAY", "Первая строка :) и вторая длинная строка текста чтобы перенеслось :)", "Алиса",
    "0x0000000000000001")
assertNoInlineTex(sb, "18b")
assert(sb.lines >= 2 and sb.height >= 2 * 28 + 2 * (look.inset + 3),
    "multi-line smiley bubble expands height for rows: " .. tostring(sb.height))
assert(sb.smileys[1].shown and sb.smileys[2].shown
    and sb.smileys[1].points[1][5] ~= sb.smileys[2].points[1][5], "both smileys placed on distinct rows")

-- 18c. Disappearance (OUTRO) and expiry: fades out and hides overlays & segments; plain text reuse restores b.text.
tick(sb.expire - now - 0.15)
assert(sb.alpha > 0 and sb.alpha < 1 and sb.smileys[1].shown, "fading out")
tick(0.25)
assert(not bubbleOf("0x0000000000000001") and not sb.shown and not sb.smileys[1].shown and not sb.smileys[2].shown
    and not sb.segs[1].shown, "expired and all smiley overlays and segments hidden")
fire("CHAT_MSG_SAY", "Без смайла", "Алиса", "0x0000000000000001")
sb = bubbleOf("0x0000000000000001")
assert(sb.text.shown and sb.text.text == "Без смайла" and not sb.smileys[1].shown and not sb.segs[1].shown,
    "reused bubble for plain text restores b.text and hides overlays/segments")

-- 18d. Own character sending punctuation-only smileys (:), :||, ^^): matchKey keeps punctuation, bubble attaches,
-- client text hidden + alpha=0, zero |T in FontString, and fades out via pin when client hides early.
assert(CB.MatchKey(":)") == ":)" and CB.MatchKey(":||") == ":|" and CB.MatchKey("^^") == "^^",
    "matchKey preserves punctuation-only messages")
selfNative:Show()
selfText:SetText(":)")
selfText:Show()
fire("CHAT_MSG_SAY", ":)", me, mine)
local ownSmiley = bubbleOf(mine)
assert(ownSmiley and not CB.Pending() and ownSmiley.native == selfNative,
    "own punctuation-only smiley attached immediately")
assertNoInlineTex(ownSmiley, "18d")
assert(ownSmiley.smileys[1].shown and ownSmiley.smileys[1].texture:find("Smiley%-smile$"),
    "own smiley overlay created")
assert(selfNative.alpha == 0 and selfText.alpha == 0 and not selfText.shown,
    "muted client bubble hides text region too")
selfText:Show()
tick(0.05)
assert(not selfText.shown and sn.resets >= 1, "holdMuted re-hides client text if client shows it")
selfNative:Hide()
tick(0.05)
assert(ownSmiley.host == ownSmiley.pin, "pinned on early client hide")
tick(0.5)
assert(not bubbleOf(mine) and not ownSmiley.smileys[1].shown, "own smiley bubble expired and overlays hidden")

-- 18e. Restyled client bubble (speaker without plate) keeps raw text without injecting |T...|t onto WorldFrame.
local npcNative = frame("Frame", WorldFrame)
local npcBg = npcNative:CreateTexture(); npcBg:SetTexture("Interface\\Tooltips\\ChatBubble-Background")
local npcText = npcNative:CreateFontString(); npcText:SetText("Ок :)"); npcText:SetTextColor(1, 1, 1)
CB.ScanNatives()
local nn = CB.Natives()[npcNative]
assert(nn and not nn.renderedText and npcText.text == "Ок :)",
    "restyled native bubble does not inject |T onto WorldFrame")

-- 18f. Live RefreshSmileys() updates active own bubbles and reverts cleanly to b.text when disabled.
smileySize = 36
CB.RefreshSmileys()
assert(sb.smileys and not sb.smileys[1].shown, "plain bubble unchanged")
fire("CHAT_MSG_SAY", "Ещё ^^", "Алиса", "0x0000000000000001")
sb = bubbleOf("0x0000000000000001")
assert(sb.smileys[1].width == 36, "updated size 36")
smileyEnabled = false
CB.RefreshSmileys()
assert(not sb.smileys[1].shown and not sb.segs[1].shown and sb.text.shown and sb.text.text == "Ещё ^^",
    "smiley disabled live on active own bubble")
assert(npcText.text == "Ок :)", "native bubble stays raw text")

tick(40)
assert(driver.scripts.OnUpdate == nil, "OnUpdate removed when idle")

print("ChatBubbles: all tests passed")
