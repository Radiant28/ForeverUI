-- Chat extras on mocks (the real ChatExtras.lua): links, smileys, own-name highlight, class colours, short channel
-- names, time and copy buffer, clicks on our links, copy window, client timestamps, arrow keys, history after
-- /reload, notification sounds, bubble smileys. Run from the addon root (see INDEX.md for the lupa command).
date, time = os.date, os.time
local now = 100
function GetTime() return now end

-- Permissive frames: unknown methods are no-ops.
local methods = {}
local function new(kind, parent, name)
    local object = setmetatable({ kind = kind, parent = parent, shown = true, scripts = {}, points = {}, alpha = 1,
        level = 1 }, { __index = function(_, key)
        if methods[key] then return methods[key] end
        if type(key) == "string" and key:match("^%u") and not key:match("^On") then return function() end end
    end })
    if name then _G[name] = object end
    return object
end
function methods:Show() self.shown = true end
function methods:Hide()
    local was = self.shown
    self.shown = false
    if was and self.scripts.OnHide then self.scripts.OnHide(self) end
end
function methods:IsShown() return self.shown end
function methods:IsVisible() return self.shown end
function methods:SetScript(name, fn) self.scripts[name] = fn end
function methods:GetScript(name) return self.scripts[name] end
function methods:HookScript(name, fn)
    local old = self.scripts[name]
    self.scripts[name] = function(...) if old then old(...) end fn(...) end
end
function methods:SetText(text) self.text = text end
function methods:GetText() return self.text end
function methods:SetAlpha(a) self.alpha = a end
function methods:GetFrameLevel() return self.level end
function methods:SetFrameLevel(l) self.level = l end
function methods:SetFrameStrata(s) self.strata = s end
function methods:SetPoint(...) self.points[#self.points + 1] = { ... } end
function methods:GetHeight() return 300 end
function methods:GetParent() return self.parent end
function methods:GetFont() return "font", self.fontSize or 14 end
function methods:GetObjectType() return self.kind end
function methods:GetLeft() return self.left end
function methods:GetBottom() return self.bottom end
function methods:GetTop() return self.top end
function methods:GetWidth() return self.width end
function methods:GetAlpha() return self.alpha end
-- Text width: 5 per sign, an inline texture counts as 2 signs.
function methods:GetStringWidth() return #((self.text or ""):gsub("|T.-|t", "##")) * 5 end
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
function methods:SetSpacing(n) self.spacing = n end
function methods:SetTextColor(r, g, b, a) self.colour = { r, g, b, a } end
function methods:GetSpacing() return self.spacing or 0 end
function methods:CreateTexture() return new("Texture", self) end
function methods:CreateFontString() return new("FontString", self) end
function methods:RegisterEvent(event) self.events = self.events or {}; self.events[event] = true end
function CreateFrame(kind, name, parent) return new(kind, parent, name) end
UIParent = new("Frame")
UISpecialFrames, SlashCmdList = {}, {}
function tinsert(t, v) table.insert(t, v) end

local settings = { chatExtras = true }
local printed = {}
local registeredEdit
local ui = { Settings = function() return settings end, russian = true,
    L = function(ru) return ru end, Print = function(text) printed[#printed + 1] = text end,
    RegisterEditFrame = function(frame, label, category)
        registeredEdit = { frame = frame, label = label, category = category }
    end }
local W = { UV = { ddBg = {} }, fonts = {} }
function W.Text(parent) return new("FontString", parent) end
function W.NineSlice() return {} end
function W.StyleInput() end
function W.ShowTooltip() end
function W.CloseButton(parent, onClick) local b = new("Button", parent); b.scripts.OnClick = onClick; return b end
function W.IconButton(parent, _, texture, onClick)
    local b = new("Button", parent)
    b.icon, b.scripts.OnClick = texture, onClick
    return b
end
function W.BuildBronzeChrome() return { headerY = -16 } end
function W.Scroll(parent)
    local s = new("ScrollFrame", parent)
    s.child = new("Frame", s)
    function s:SetContentHeight(h) self.content = h end
    function s:ScrollTo(v) self.to = v end
    return s
end
ui.Widgets = W
local alerts = {}
ui.Suite = { PlayAlert = function(sound) alerts[#alerts + 1] = sound end }

-- Client mocks.
local filters = {}
function ChatFrame_AddMessageEventFilter(event, fn) filters[event] = fn end
local hooks = {}
function hooksecurefunc(name, fn)
    hooks[name] = fn
    local original = _G[name]
    _G[name] = function(...) local r = { original(...) }; fn(...); return unpack(r) end
end
NUM_CHAT_WINDOWS = 3
local function chatFrame(id)
    local frame = new("ScrollingMessageFrame", nil, "ChatFrame" .. id)
    frame.id, frame.lines = id, {}
    frame.name = "ChatFrame" .. id
    function frame:GetName() return self.name end
    function frame:GetID() return self.id end
    function frame:AddMessage(text, r, g, b) self.lines[#self.lines + 1] = { text, r, g, b } end
    local box = new("EditBox", nil, "ChatFrame" .. id .. "EditBox")
    function box:SetAltArrowKeyMode(on) self.alt = on end
    return frame
end
local general, combatLog, third = chatFrame(1), chatFrame(2), chatFrame(3)
COMBATLOG = combatLog
CHAT_FRAMES = { "ChatFrame1", "ChatFrame2", "ChatFrame3" }
function GetChatWindowInfo(id) return ({ "Общий", "Журнал боя", "Группа" })[id] end
SELECTED_CHAT_FRAME, DEFAULT_CHAT_FRAME = general, general
function FCF_OpenTemporaryWindow() return chatFrame(4) end
function ChatEdit_SetLastTellTarget() end
function ChatEdit_InsertLink() end
local activeBox = new("EditBox")
local inserted, openedChat
function methods:Insert(text) inserted = text; self.text = (self.text or "") .. text end
function ChatEdit_GetActiveWindow() return activeBox end
-- Like the client: the box opens empty and gets its text on its next OnUpdate (setText), wiping what was typed meanwhile.
function ChatFrame_OpenChat(text)
    openedChat = true
    activeBox = new("EditBox")
    activeBox:SetText("")
    activeBox.setText, activeBox.pendingText = 1, text
    return activeBox
end
local function clientUpdate(box)
    if box.setText == 1 then box:SetText(box.pendingText); box.setText = 0 end
end
ChatFrameMenuButton = new("Button", new("Frame"))
local menu = {}
UIDROPDOWNMENU_MENU_LEVEL = 1
function FCFOptionsDropDown_Initialize() end
function UIDropDownMenu_CreateInfo() return {} end
function UIDropDownMenu_AddButton(info) menu[#menu + 1] = info end
function FCF_GetCurrentChatFrame() return third end
local mouseOver = false
function MouseIsOver() return mouseOver end
local hyperlinked
ItemRefTooltip = new("GameTooltip")
function ItemRefTooltip:SetHyperlink(link) hyperlinked = link end
ChatFontNormal = {}

local player = "Zerotwo"
function UnitName() return player end
function UnitClass() return "Маг", "MAGE" end
function GetRealmName() return "Dune" end
RAID_CLASS_COLORS = { MAGE = { r = 0.41, g = 0.8, b = 0.94 }, PRIEST = { r = 1, g = 1, b = 1 },
    WARRIOR = { r = 0.78, g = 0.61, b = 0.43 } }
local classes = { ["0x0000000000000042"] = "PRIEST" }
function GetPlayerInfoByGUID(guid) return "Жрец", classes[guid] end
ForeverUI_NameplatesDB = { classCache = { ["Танк"] = "WARRIOR" } }
local cvars = { showTimestamps = "%H:%M " }
function GetCVar(name) return cvars[name] end
function SetCVar(name, value) cvars[name] = value end
CHAT_TIMESTAMP_FORMAT = "%H:%M "
CHAT_GUILD_GET = "|Hchannel:Guild|h[Гильдия]|h %s: "
CHAT_RAID_WARNING_GET = "[Объявление рейду] %s: "
CHAT_PARTY_GET = "|Hchannel:Party|h[Группа]|h %s: "
local combat = false
function InCombatLockdown() return combat end
function UnitAffectingCombat() return combat end

assert(loadfile("ChatExtras.lua"))("ForeverUI", ui)
local CE = ui.ChatExtras
assert(CE and filters.CHAT_MSG_CHANNEL and filters.CHAT_MSG_WHISPER and filters.CHAT_MSG_PARTY, "filters registered")
local filter = filters.CHAT_MSG_CHANNEL
local function run(message, author, ...)
    local stop, result = filter(general, "CHAT_MSG_CHANNEL", message, author or "Друг", ...)
    assert(stop == nil or stop == false, "never hides a message")
    return result
end

-- 1. Links: sites, Discord, IP; punctuation stays outside; numbers, files and e-mail are not links.
local out = run("зайди на https://wow.ru/forum?x=1, там")
assert(out == "зайди на |cff4fb8ff|Hfuiurl:https://wow.ru/forum?x=1|hhttps://wow.ru/forum?x=1|h|r, там", out)
assert(run("инвайт discord.gg/AbC1"):find("|Hfuiurl:discord.gg/AbC1|h", 1, true), "discord")
assert(run("(www.site.com)"):find("^%(|cff4fb8ff|Hfuiurl:www.site.com|h"), "www in brackets")
assert(run("сервер 192.168.0.1:3724"):find("|Hfuiurl:192.168.0.1:3724|h", 1, true), "ip with port")
for _, text in ipairs({ "патч 1.5 и 3.3.5", "файл ForeverUI.toc", "почта name@mail.ru", "в 12:30", "т.е. так" }) do
    assert(run(text) == nil, "not a link: " .. text)
end
assert(CE.IsUrl("vk.com") and CE.IsUrl("youtube.com/watch") and not CE.IsUrl("a..ru") and not CE.IsUrl("x.lua"))

-- 2. Smileys: alone, after a word, repeated brackets, longest code first; never inside https:// or C:/ or 12:30.
local smile = "|TInterface\\AddOns\\ForeverUI\\Art\\Smileys\\Smiley-smile-32:20|t"
assert(run("привет :)") == "привет " .. smile, "smile")
assert(run("ок:)))") == "ок" .. smile, "after a word, repeated brackets are one smiley")
local function icon(key) return (smile:gsub("smile%-32:", key .. "-32:")) end
-- Bare signs: ")" ")))" after a word or alone, "((" at the end of a word, "D" and "/" as words of their own.
assert(run("привет)))") == "привет" .. smile and run(")") == smile and run("ок ) да") == "ок " .. smile .. " да")
assert(run("1) первое 2) второе") == nil, "list numbers")
assert(run("(тест)") == nil and run("(тест))") == "(тест)" .. smile, "a bracket closing ( is text")
assert(run("грустно((") == "грустно" .. icon("sad") and run("(вот") == nil, "sad at the end of a word")
assert(run("ну D") == "ну " .. icon("grin") and run("DD!") == icon("grin") .. "!" and run(":DDD") == icon("grin"))
assert(run("3D Dота") == nil, "D inside words")
assert(run("и / или") == "и " .. icon("confused") .. " или" and run("1/2") == nil and run("/") == icon("confused"))
assert(run("(www.site.com)"):sub(-5) == "|h|r)" and not run("(www.site.com)"):find("Smiley", 1, true),
    "brackets around a link stay brackets")
assert(run(">:(") == "|TInterface\\AddOns\\ForeverUI\\Art\\Smileys\\Smiley-angry-32:20|t", "angry, not sad")
assert(run("хаха xD"):find("Smiley-laugh", 1, true) and run("boxD") == nil, "xD only as a word")
assert(run("ну :|| ладно"):find("Smiley-neutral", 1, true), "escaped pipe")
assert(run("^^ и o_O"):find("Smiley-happy", 1, true) and run("^^ и o_O"):find("Smiley-shocked", 1, true))
assert(run(":):)"):find("Smiley%-smile.-Smiley%-smile"), "two in a row")
-- Hands (2026-12-05).
assert(run("го (y)") == "го " .. icon("like") and run("(n)") == icon("dislike") and run(":лайк:") == icon("like"))
assert(run("f(n) = 1") == nil and run("(yes)") == nil, "(n) after a letter, (y... of a word")
assert(run("(тест (y))") == "(тест " .. icon("like") .. ")", "(y) inside brackets keeps the closing bracket")
assert(run(":ok:") == icon("ok") and run(":ок:") == icon("ok") and run(":pray:") == icon("pray"), ":ok: not :o")
assert(run("всем o/") == "всем " .. icon("wave") and run("\\o/") == icon("wave") and run("\\o") == icon("wave"))
assert(run("no/yes") == nil and run("и/или") == nil, "o/ inside words")
assert(run("o7 командир") == icon("salute") .. " командир" and run("ho7") == nil and run("o77") == nil)
assert(run(":fp:") == icon("facepalm") and run(":честь:") == icon("salute") and run(":v:") == icon("victory"))
assert(run("ок :deal:") == "ок " .. icon("handshake") and run(":рукопожатие:") == icon("handshake"), "handshake")
-- Extra faces, characters & hands (2026-12-05).
assert(run(":joy:") == icon("joy") and run(":ржу:") == icon("rofl") and run(":unamused:") == icon("unamused"))
assert(run(":ням:") == icon("yum") and run(":hug:") == icon("hug") and run(":kiss:") == icon("kiss"))
assert(run(":hearteyes:") == icon("hearteyes") and run(":любовь:") == icon("hearts") and run(":cry:") == icon("cry"))
assert(run(":sick:") == icon("sick") and run(":nauseated:") == icon("nauseated") and run(":vomit:") == icon("vomit"))
assert(run(":апчхи:") == icon("sneeze") and run(":spiral:") == icon("spiral") and run(":dizzy:") == icon("dizzy"))
assert(run(":zany:") == icon("zany") and run("O:)") == icon("angel") and run("HO:)") == "HO" .. smile)
assert(run(":clown:") == icon("clown") and run(":poop:") == icon("poop") and run(":skull:") == icon("skull"))
assert(run(":пират:") == icon("skullbones") and run(":ghost:") == icon("ghost"))
assert(run(":point:") == icon("point") and run(":звони:") == icon("callme") and run(":рок:") == icon("horns"))
assert(run(":write:") == icon("write") and run(":fingerheart:") == icon("fingerheart") and run(":удача:") == icon("crossed"))
for _, entry in ipairs(CE.SMILEYS) do
    local key = entry[1]
    assert(key:find("^%a+$"), "a key is letters only (copy and history read Smiley-(%a+)): " .. key)
    for _, suffix in ipairs({ "", "-32" }) do
        local f = io.open("Art/Smileys/Smiley-" .. key .. suffix .. ".tga", "rb")
        assert(f, "missing smiley tga: Smiley-" .. key .. suffix .. ".tga")
        local size = f:seek("end")
        f:close()
        assert(size > 0, "empty smiley tga: Smiley-" .. key .. suffix .. ".tga")
    end
end
settings.chatLinks = false
assert(run("https://wow.ru") == nil and run("C:/Games") == nil and run("в 12:30") == nil, "no smiley in addresses")
settings.chatLinks = nil
assert(not run("https://wow.ru/:/"):find("Smiley", 1, true), "link text is protected")
local item = "|cff1eff00|Hitem:1:0|h[Меч :)]|h|r :)"
assert(run(item) == "|cff1eff00|Hitem:1:0|h[Меч :)]|h|r " .. smile, "item link untouched")
settings.chatSmileySize = 16
assert(run(":D"):find("Smiley-grin-32:20|t", 1, true), "in the chat 20 px where the client puts it, not the bubble size")
settings.chatSmileyLine, settings.chatSmileyLine20 = 18, nil
CE.Apply()
assert(settings.chatSmileyLine == 20 and settings.chatSmileyLine20, "a saved 18 becomes 20 once")
settings.chatSmileyLine, settings.chatSmileyLine20 = 23, nil
CE.Apply()
assert(settings.chatSmileyLine == 20 and settings.chatSmileyLine20, "a saved 23 becomes 20 once")
settings.chatSmileyLine = 24
CE.Apply()
assert(settings.chatSmileyLine == 24, "a 24 chosen later stays")
settings.chatSmileyLine = nil
settings.chatSmileyLine = 0
assert(run(":D"):find("Smiley-grin-32:0|t", 1, true), "0: the text height, small on screen: the 32 px file")
settings.chatSmileyLine = nil
-- The file follows the size on screen: 20 UI px at 1080 lines and scale 1 is 28.1 px (32 px file); at UI scale 0.64
-- (the user's chat) 18.0 px (32 px file); at 1600x900 and scale 1 23.4 px (32 px file); at 2560x1440 37.5 px (64 px).
general.scale = 0.64
function general:GetEffectiveScale() return self.scale or 1 end
assert(run(":D"):find("Smiley-grin-32:20|t", 1, true), "small chat: 32 px file")
general.scale = nil
cvars.gxResolution = "1600x900"
assert(run(":D"):find("Smiley-grin-32:20|t", 1, true), "1600x900: 32 px file")
cvars.gxResolution = "2560x1440"
assert(run(":D"):find("Smiley-grin:20|t", 1, true), "2560x1440: 64 px file")
cvars.gxResolution = nil
settings.chatLineSpacing, settings.chatSmileyBig, settings.chatSmileyShift, settings.chatSmileyLift = 3, 24, 2, 7
CE.Apply()
assert(settings.chatLineSpacing == nil and settings.chatSmileyBig == nil and settings.chatSmileyShift == nil
    and settings.chatSmileyLift == nil,
    "keys of the removed gap and big smileys are erased")
settings.chatSmileySize28 = nil   -- the login below checks the one-time move to 28
assert(CE.BubbleText(":D"):find("Smiley-grin-32:16|t", 1, true), "bubbles take the size (small: 32 px file)")
settings.chatSmileySize = nil
settings.chatSmileys = false
assert(run(":)") == nil, "smileys off")
settings.chatSmileys = nil

-- 3. Own name: other people's messages, also lower case at the start, whole words only; not own messages.
assert(run("Zerotwo привет") == "|cffffd23aZerotwo|r привет", "highlight")
assert(run("эй zerotwo!") == "эй |cffffd23azerotwo|r!", "lower first letter")
assert(run("Zerotwos") == nil, "part of a word")
assert(run("Zerotwo", "Zerotwo") == nil, "own message")
assert(CE.LowerFirst("Твар") == "твар" and CE.LowerFirst("Ёж") == "ёж" and CE.LowerFirst("Рим") == "рим")
assert(CE.Mentions("привет, Zerotwo") and not CE.Mentions("привет"))

-- 4. The filter hands the other arguments on, and nothing when the message stays as it is.
local stop, msg, author, a3, a12 = filter(general, "CHAT_MSG_CHANNEL", ":)", "Друг", "Общий", 4, 5, 6, 7, 8, 9, 10, 11,
    "0x0000000000000042")
assert(stop == false and msg == smile and author == "Друг" and a3 == "Общий", "arguments")
assert(select(13, filter(general, "CHAT_MSG_CHANNEL", ":)", "Друг", "Общий", 4, 5, 6, 7, 8, 9, 10, 11, "g")) == "g", "guid passed on")
assert(filter(general, "CHAT_MSG_CHANNEL", "просто текст", "Друг") == nil)
settings.chatExtras = false
assert(filter(general, "CHAT_MSG_CHANNEL", ":)", "Друг") == nil, "master off")
settings.chatExtras = true

-- 5. Class colours: learnt from the chat GUID (call above), the nameplate cache, own class; coloured names stay.
filter(general, "CHAT_MSG_CHANNEL", "hi", "Жрица", 3, 4, 5, 6, 7, 8, 9, 10, 11, "0x0000000000000042")
assert(CE.ClassOf("Жрица") == "PRIEST" and CE.ClassOf("Танк") == "WARRIOR" and CE.ClassOf("Zerotwo") == "MAGE")
local line = "|Hplayer:Жрица:12|h[Жрица]|h: hi"
assert(CE.ColourNames(line) == "|Hplayer:Жрица:12|h[|cffffffffЖрица|r]|h: hi", CE.ColourNames(line))
assert(CE.ColourNames("|Hplayer:Танк-Dune:1|h[Танк]|h") == "|Hplayer:Танк-Dune:1|h[|cffc79c6eТанк|r]|h")
assert(CE.ColourNames("|Hplayer:A:1|h[|cff00ff00A|r]|h") == "|Hplayer:A:1|h[|cff00ff00A|r]|h", "already coloured")
assert(CE.ColourNames("|Hplayer:Кто:1|h[Кто]|h") == "|Hplayer:Кто:1|h[Кто]|h", "unknown class")

-- 6. Short channel names: numbered channels (zone part dropped), guild and raid warning from the client's formats.
assert(CE.ShortenChannel("|Hchannel:channel:2|h[2. Торговля - Город]|h Друг: x") == "|Hchannel:channel:2|h[2. Торг]|h Друг: x")
assert(CE.ShortenChannel("|Hchannel:channel:6|h[6. мой]|h x") == "|Hchannel:channel:6|h[6. мой]|h x")
assert(CE.ShortenChannel("|Hchannel:Guild|h[Гильдия]|h Друг: x") == "|Hchannel:Guild|h[Г]|h Друг: x")
assert(CE.ShortenChannel("[Объявление рейду] Друг: x") == "[ОР] Друг: x")
assert(CE.ShortenChannel("[ForeverUI] привет") == "[ForeverUI] привет", "other brackets stay")

-- 7. Every line of a tab gets the grey time link and goes to the copy buffer; the combat log is left alone.
general:AddMessage("|Hchannel:channel:2|h[2. Торговля - Город]|h |Hplayer:Жрица:1|h[Жрица]|h: продам :)", 1, 0.8, 0.6)
local shown = general.lines[#general.lines]
local clock = os.date("%H:%M")
assert(shown[1]:find("^|cff8c8c8c|Hfuitime:%d+|h%[" .. clock .. "%]|h|r |Hchannel:channel:2|h%[2%. Торг%]|h"), shown[1])
assert(shown[1]:find("[|cffffffffЖрица|r]", 1, true) and shown[2] == 1 and shown[4] == 0.6, "colours and rgb kept")
combatLog:AddMessage("Удар")
assert(combatLog.lines[1][1] == "Удар", "combat log untouched")
settings.chatTime = false
general:AddMessage("без времени")
assert(general.lines[#general.lines][1] == "без времени", "time off")
settings.chatTime = nil
assert(#CE.Entries(general) == 2 and #CE.Entries(combatLog) == 0, "buffer")

-- 8. Clicks: a link goes to the window when the client has no clipboard, to the clipboard when it has one; the
-- time copies its line; other links reach the original tooltip.
ItemRefTooltip:SetHyperlink("fuiurl:https://wow.ru")
local popup = ForeverStockUIChatLink
assert(popup and popup:IsShown() and popup.box:GetText() == "https://wow.ru", "link window")
local copied
function CopyToClipboard(text) copied = text end
ItemRefTooltip:SetHyperlink("fuiurl:discord.gg/x")
assert(copied == "discord.gg/x" and printed[#printed]:find("discord.gg/x", 1, true), "clipboard")
local id = tonumber(shown[1]:match("fuitime:(%d+)"))
ItemRefTooltip:SetHyperlink("fuitime:" .. id)
assert(copied == "[" .. clock .. "] [2. Торг] [Жрица]: продам :)", copied)
CopyToClipboard = nil
ItemRefTooltip:SetHyperlink("item:6948")
assert(hyperlinked == "item:6948", "other links")
assert(not ItemRefTooltip:IsShown(), "the empty tooltip is closed after our link")

-- 9. Shift-click: our links never go to the server; the address goes in as text, the time is dropped.
activeBox:SetText("смотри |cff4fb8ff|Hfuiurl:wow.ru|hwow.ru|h|r и |cff8c8c8c|Hfuitime:3|h[12:00]|h|r ok")
ChatEdit_InsertLink("|cff4fb8ff|Hfuiurl:wow.ru|hwow.ru|h|r")
assert(activeBox:GetText() == "смотри wow.ru и ok", activeBox:GetText())

-- 10. Copy window: the tab text in order, smileys back to their codes, links as text; the button and tab menu.
general:AddMessage("ну :|| " .. "|TInterface\\AddOns\\ForeverUI\\Art\\Smileys\\Smiley-neutral:20|t" .. " |cff1eff00|Hitem:1|h[Меч]|h|r")
local lines = CE.OpenCopy(general)
assert(#lines == 3 and lines[3] == "[" .. clock .. "] ну :|| :|| [Меч]", lines[3])
assert(ForeverStockUIChatCopy:IsShown() and ForeverStockUIChatCopy.title:GetText() == "Текст вкладки «Общий»")
-- Chat colours: the edit box text is invisible, every line is drawn under it in its colours with the same signs.
local win = ForeverStockUIChatCopy
assert(win.box.colour[4] == 0, "the edit box text is invisible")
assert(win.paint.level > win.box.level and win.lines[1].parent == win.paint, "coloured lines above the selection")
assert(not win.scripts.OnDragStart and win.grip.scripts.OnDragStart, "the window moves only by its title strip")
assert(win.count == 3 and win.lines[3]:IsShown(), "a coloured line per entry")
assert(win.lines[3].text == "|cff8c8c8c[" .. clock .. "]|r ну :|| :|| |cff1eff00[Меч]|r", win.lines[3].text)
assert(win.lines[3].text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") == lines[3], "the same signs as the copy")
-- The scroll height follows the edit box until it settles and the end stays in sight (the last line was cut).
assert(win.sizer:IsShown(), "height follower on")
for _ = 1, 12 do if win.sizer:IsShown() then win.sizer.scripts.OnUpdate(win.sizer) end end
assert(not win.sizer:IsShown() and win.scroll.content == 308 and win.scroll.to == math.huge, "settled at the end")
win.scroll.to = nil
win.box.scripts.OnCursorChanged(win.box, 0, -500, 0, 14)
assert(win.scroll.to == 500 + 14 - 300, "the cursor below the view is scrolled to")
win.scroll.to = nil
win.box.scripts.OnCursorChanged(win.box, 0, -100, 0, 14)
assert(win.scroll.to == nil, "a cursor in sight does not scroll")
local button = CE.copyButtons[general]
assert(button and not CE.copyButtons[combatLog], "copy button, none on the combat log")
mouseOver = false
CE.events.scripts.OnEvent(CE.events, "PLAYER_LOGIN")   -- Apply + restore (nothing saved yet)
FCFOptionsDropDown_Initialize()
assert(#menu == 1 and menu[1].text == "Скопировать текст", "tab menu item")
menu[1].func()
assert(ForeverStockUIChatCopy.title:GetText() == "Текст вкладки «Группа»", "menu copies its tab")

-- 11. Client timestamps off while ours are on, back when ours are off; arrow keys without Alt.
assert(cvars.showTimestamps == "none" and settings.chatTimeStock == "%H:%M " and CHAT_TIMESTAMP_FORMAT == nil)
assert(ChatFrame1EditBox.alt == false and ChatFrame3EditBox.alt == false, "arrows")
settings.chatTime, settings.chatInputArrows = false, false
CE.Apply()
assert(cvars.showTimestamps == "%H:%M " and CHAT_TIMESTAMP_FORMAT == "%H:%M " and settings.chatTimeStock == nil)
assert(ChatFrame1EditBox.alt == true, "arrows back")
settings.chatTime, settings.chatInputArrows = nil, nil
CE.Apply()

-- 12. A whisper window opened later is wrapped too.
FCF_OpenTemporaryWindow()
CHAT_FRAMES[#CHAT_FRAMES + 1] = "ChatFrame4"
CE.Apply()
ChatFrame4:AddMessage("шёпот")
assert(ChatFrame4.lines[1][1]:find("|Hfuitime:", 1, true) and CE.copyButtons[ChatFrame4], "temporary window")

-- 13. History: the last lines per tab are saved per character and come back dimmed after /reload, once.
settings.chatHistoryLines = 2
for i = 1, 4 do third:AddMessage("строка " .. i, 1, 1, 1) end
CE.SaveHistory()
local saved = settings.chatHistoryChars["Zerotwo - Dune"]
assert(#saved[3] == 2 and saved[3][2].s == "строка 4" and not saved[2], "saved, combat log not")
saved[3][1].s = saved[3][1].s .. " " .. smile:gsub(":20|t", ":28|t")   -- saved while chat smileys were 28 px
local fresh = chatFrame(3)
assert(loadfile("ChatExtras.lua"))("ForeverUI", ui)
CE = ui.ChatExtras
CE.events.scripts.OnEvent(CE.events, "PLAYER_LOGIN")
assert(#fresh.lines == 3 and fresh.lines[1][1]:find("строка 3 ", 1, true) and fresh.lines[1][2] == 0.6, "restored dimmed")
assert(fresh.lines[1][1]:sub(-#smile) == smile, "an old big smiley comes back at the text height")
assert(fresh.lines[1][1]:find("^|cff8c8c8c|Hfuitime:"), "with time")
assert(#CE.Entries(fresh) == 2 and CE.RestoreHistory() == 0, "buffered once")
settings.chatHistory = false
CE.SaveHistory()
assert(settings.chatHistoryChars["Zerotwo - Dune"] == nil, "history off clears it")
settings.chatHistory = nil

-- 14. Sounds: whisper always, party and raid out of combat only, 3 s apart, own name instead of the party sound.
local ev = function(event, message, from) CE.events.scripts.OnEvent(CE.events, event, message, from or "Друг") end
settings.chatSoundWhisper, settings.chatSoundParty, settings.chatSoundRaid, settings.chatSoundMention =
    "TellMessage", "MapPing", "ReadyCheck", "igQuestListComplete"
local flashed = 0
function FlashWindow() flashed = flashed + 1 end
local focused = false
function IsWindowFocused() return focused end
combat = true
ev("CHAT_MSG_WHISPER", "привет")
ev("CHAT_MSG_PARTY", "пул")
assert(#alerts == 1 and alerts[1] == "TellMessage" and flashed == 1, "whisper in combat, party silent")
combat = false
now = now + 1
ev("CHAT_MSG_PARTY", "го")
ev("CHAT_MSG_PARTY_LEADER", "ещё")
assert(#alerts == 2 and alerts[2] == "MapPing", "party once in 3 s")
now = now + 4
ev("CHAT_MSG_PARTY", "Zerotwo, иди")
assert(alerts[3] == "igQuestListComplete", "own name instead of the party sound")
ev("CHAT_MSG_RAID", "бафф")
ev("CHAT_MSG_RAID", "мой", "Zerotwo")
assert(#alerts == 4 and alerts[4] == "ReadyCheck", "raid, own message silent")
ev("CHAT_MSG_GUILD", "просто")
assert(#alerts == 4, "guild without the name: no sound")
focused = true
now = now + 4
ev("CHAT_MSG_WHISPER", "ещё")
assert(#alerts == 5 and flashed == 1, "no flash while focused")
settings.chatSoundWhisper = ""
now = now + 4
ev("CHAT_MSG_WHISPER", "тихо")
assert(#alerts == 5, "whisper sound off")
settings.chatSoundWhisper = "TellMessage"
-- The client's own whisper sound: its timer is pushed away right before its check.
ChatEdit_SetLastTellTarget("Друг")
assert(general.tellTimer and general.tellTimer > now + 1000, "client whisper sound muted")

-- 15. Bubbles get the smileys at their font height, with their own switch.
assert(CE.BubbleText("ну :)") == "ну " .. smile:gsub("%-32:20|t", ":28|t"))
settings.chatSmileyBubbles = false
assert(CE.BubbleText("ну :)") == "ну :)")
settings.chatSmileyBubbles = nil

-- 16. Smiley picker: the button under the chat menu button, the panel, a click types the code into the input box.
assert(settings.chatSmileySize == 28 and settings.chatSmileySize28 and settings.chatSmileySize20 == nil,
    "a saved 0 became 28 once")
settings.chatSmileySize = 0
CE.Apply()
assert(settings.chatSmileySize == 0, "a later 0 of the user stays")
settings.chatSmileySize = nil
settings.chatSmileySize, settings.chatSmileySize28 = 20, nil
CE.Apply()
assert(settings.chatSmileySize == 28, "the old default 20 became 28")
settings.chatSmileySize, settings.chatSmileySize28 = 24, nil
CE.Apply()
assert(settings.chatSmileySize == 24 and settings.chatSmileySize28, "an own size stays")
settings.chatSmileySize = nil
local pick = CE.pickerButton
assert(pick and pick:IsShown() and pick.parent == UIParent and pick.parent ~= ChatFrameMenuButton.parent,
    "standalone picker button on UIParent, separate from chat button frame")
assert(pick.points[1][1] == "TOPRIGHT" and pick.points[1][2] == ChatFrame1 and pick.points[1][3] == "BOTTOMLEFT"
    and pick.points[1][4] == -6 and pick.points[1][5] == -5,
    "picker button anchored under the scroll-to-bottom arrow, left of the input box")
assert(registeredEdit and registeredEdit.frame == pick and registeredEdit.category == "chat",
    "picker button registered in Edit Mode")
pick.scripts.OnClick(pick)
local panel = ForeverStockUISmileyPicker
assert(panel and panel:IsShown() and #panel.cells == #CE.SMILEYS, "panel with every smiley")
assert(panel.catcher and panel.catcher:IsShown() and panel.level > panel.catcher.level
    and panel.cells[1].level > panel.level, "outside click catcher sits under the picker")
panel.catcher.scripts.OnClick(panel.catcher)
assert(not panel:IsShown() and not panel.catcher:IsShown(), "clicking outside closes the picker and hides catcher")
pick.scripts.OnClick(pick)
assert(panel:IsShown() and panel.catcher:IsShown(), "reopening shows both picker and catcher")
activeBox:SetText("привет")
local neutralCell
for _, cell in ipairs(panel.cells) do if cell.key == "neutral" then neutralCell = cell end end
neutralCell.scripts.OnClick(neutralCell)
assert(inserted == " :| " and not panel:IsShown() and not panel.catcher:IsShown(),
    "code typed with a space before it, panel and catcher closed")
openedChat = nil
local noBox = activeBox
activeBox = nil
pick.scripts.OnClick(pick)
panel.cells[1].scripts.OnClick(panel.cells[1])
clientUpdate(activeBox)
assert(openedChat and activeBox:GetText() == ":) ", "no box open: the chat input opens with the code")
activeBox = noBox
settings.chatSmileyPicker = false
CE.Apply()
assert(not pick:IsShown(), "picker off")
settings.chatSmileyPicker = nil
CE.Apply()

-- 17. Copy button shows while the mouse is over the tab, /fuicopy and the report run.
local corner = CE.copyButtons[general]
assert(corner, "button after the second load")
CE.hover.scripts.OnUpdate(CE.hover, 0.2)
assert(not corner:IsShown(), "hidden without the mouse")
mouseOver = true
CE.hover.scripts.OnUpdate(CE.hover, 0.2)
assert(corner:IsShown() and corner.alpha == 1, "shown under the mouse")
settings.chatCopyButton = false
CE.hover.scripts.OnUpdate(CE.hover, 0.2)
assert(not corner:IsShown(), "copy button off")
settings.chatCopyButton = nil
corner.scripts.OnClick(corner)
assert(ForeverStockUIChatCopy:IsShown(), "button opens the copy window")
SlashCmdList.FOREVERUICOPY()
assert(ForeverStockUIChatCopy:IsShown())
printed = {}
CE.Report()
assert(#printed == 4 and printed[3]:find("chat=20", 1, true), "report lines")
-- Messages with smileys add exactly one line (no extra spacer line).
do
    local beforeLines, beforeEntries = #fresh.lines, #CE.Entries(fresh)
    fresh:AddMessage("обычный текст", 1, 1, 1)
    assert(#fresh.lines == beforeLines + 1 and #CE.Entries(fresh) == beforeEntries + 1, "plain text: 1 line")
    fresh:AddMessage("привет " .. smile, 1, 1, 1)
    assert(#fresh.lines == beforeLines + 2
        and fresh.lines[#fresh.lines][1]:find("Smiley-smile-32:20|t", 1, true),
        "smiley message adds 1 line without spacer")
    assert(#CE.Entries(fresh) == beforeEntries + 2, "copy buffer gets 1 entry")
end

-- 18. Maximum 4 smileys per message in chat, bubbles, and the smiley picker.
do
    local six = run(":) :D :( ;) :P :O")
    assert(six == icon("smile") .. " " .. icon("grin") .. " " .. icon("sad") .. " " .. icon("wink") .. " :P :O",
        "chat converts only first 4 smileys: " .. tostring(six))
    local across = run(":) :D |cff1eff00|Hitem:1:0|h[Меч :)]|h|r :( ;) :P")
    assert(across == icon("smile") .. " " .. icon("grin")
        .. " |cff1eff00|Hitem:1:0|h[Меч :)]|h|r " .. icon("sad") .. " " .. icon("wink") .. " :P",
        "4-smiley cap carries across protected links")
    local bub = CE.BubbleText(":) :D :( ;) :P :O")
    assert(select(2, bub:gsub("Smiley%-", "")) == 4 and bub:find(":P :O", 1, true),
        "bubbles also cap at 4 smileys")
    inserted = nil
    activeBox:SetText(":) :| :poop: ;)")
    local _, ok = CE.InsertSmiley(":D")
    assert(ok == false and inserted == nil, "picker refuses to insert a 5th smiley")
    activeBox:SetText(":) :D :( |cff1eff00|Hitem:1:0|h[Меч :)]|h|r")
    local _, ok2 = CE.InsertSmiley(":P")
    assert(ok2 ~= false and inserted == " :P ", "picker allows 4th smiley when link text has :)")
end
print("ChatExtras OK: links, smileys, own name, class colours, short channels, time and copy buffer, clicks, "
    .. "shift-click, copy window and tab menu, client timestamps, arrows, whisper windows, history, sounds, bubbles")
