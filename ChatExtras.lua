local _, ui = ...
-- Chat window extras: clickable links, class-coloured names, smileys, message time, copying, short channel names,
-- input history on the arrow keys, own-name highlight, history after /reload and notification sounds.
-- Message text is changed by chat filters (links, smileys, name highlight; ChatFrame_AddMessageEventFilter, like the
-- item icons of Chat.lua); time, channel names, name colours and the copy buffer by a wrapper over AddMessage of
-- every chat window. Clicks on our links are taken at ItemRefTooltip:SetHyperlink, the last step of the stock
-- SetItemRef, so the stock player menu (Target, Invite) never runs through addon code.
local L = ui.L
local W = ui.Widgets
local CE = {}
ui.ChatExtras = CE

local format, tonumber, tostring, type, ipairs, pairs = string.format, tonumber, tostring, type, ipairs, pairs
local concat = table.concat

local TIME_COLOUR = "ff8c8c8c"
local LINK_COLOUR = "ff4fb8ff"
local MENTION_COLOUR = "ffffd23a"
local BUFFER = 500          -- lines per tab kept for copying
local SOUND_GAP = 3         -- seconds between two sounds of one kind
local SMILEY_PATH = [[Interface\AddOns\ForeverUI\Art\Smileys\Smiley-]]
CE.BUFFER, CE.SOUND_GAP = BUFFER, SOUND_GAP

local function settings() return ui.Settings() end
local function master() return settings().chatExtras ~= false end
local function on(key)
    local db = settings()
    return db.chatExtras ~= false and db[key] ~= false
end

local function myName() return UnitName and UnitName("player") end
local function shortName(name)
    if type(name) ~= "string" then return nil end
    return name:match("^[^%-]+") or name
end
local function isMe(name)
    local me = myName()
    return type(me) == "string" and me ~= "" and shortName(name) == me
end

---------------------------------------------------------------------------------------------------
-- Pieces of a message that stay as they are: links, textures, colour codes
---------------------------------------------------------------------------------------------------
local PROTECTED = { "|H.-|h.-|h", "|T.-|t", "|K.-|k", "|c%x%x%x%x%x%x%x%x", "|r" }

local function findProtected(text, init)
    local bestS, bestE
    for _, pattern in ipairs(PROTECTED) do
        local s, e = text:find(pattern, init)
        if s and (not bestS or s < bestS) then bestS, bestE = s, e end
    end
    return bestS, bestE
end

-- fn changes the plain parts only; the result is the whole message again. fn(part, arg, first, last): first/last
-- say whether the part starts/ends the message (otherwise a link or an icon stands next to it).
local function eachPlain(text, fn, arg)
    if not text:find("|", 1, true) then return fn(text, arg, true, true) end
    local out, pos = {}, 1
    while true do
        local s, e = findProtected(text, pos)
        if not s then
            out[#out + 1] = fn(text:sub(pos), arg, pos == 1, true)
            break
        end
        if s > pos then out[#out + 1] = fn(text:sub(pos, s - 1), arg, pos == 1, false) end
        out[#out + 1] = text:sub(s, e)
        pos = e + 1
    end
    return concat(out)
end
CE.EachPlain = eachPlain

-- A UTF-8 byte (Cyrillic letters) counts as a letter, so codes and names never start inside a word.
local function letter(ch)
    return ch ~= "" and (ch:find("^%w") ~= nil or ch:byte() >= 128)
end

---------------------------------------------------------------------------------------------------
-- Links: sites, Discord invites, IP addresses
---------------------------------------------------------------------------------------------------
local TLD = {}
for tld in ("com net org ru su gg io me tv info biz ua by kz eu de us uk co app dev xyz pro ly to cc fm gl site "
    .. "online club"):gmatch("%a+") do TLD[tld] = true end

local function isUrl(body)
    if #body < 4 or body:find("|", 1, true) then return false end
    local lower = body:lower()
    if lower:find("^https?://[%w%-]") or lower:find("^ftp://[%w%-]") then return true end
    if lower:find("^www%.[%w%-]+%.%a") then return true end
    if lower:find("^%d+%.%d+%.%d+%.%d+[:/]") then return true end
    local host = lower:match("^[%w%-%.]+")
    if not host or not host:find("^%w") or host:find("..", 1, true) then return false end
    local rest = lower:sub(#host + 1)
    if rest ~= "" and not rest:find("^[/:%?#]") then return false end
    local tld = host:match("%.(%a%a+)$")
    return tld ~= nil and TLD[tld] == true
end
CE.IsUrl = isUrl

local function urlLink(url)
    return "|c" .. LINK_COLOUR .. "|Hfuiurl:" .. url .. "|h" .. url .. "|h|r"
end

local function linkify(text)
    if not text:find("[%./]") then return text end
    return (text:gsub("%S+", function(token)
        local lead = token:match("^[%(%[<\"']*")
        local rest = token:sub(#lead + 1)
        local trail = rest:match("[%.,!%?;:%)%]>\"']*$")
        local body = rest:sub(1, #rest - #trail)
        if isUrl(body) then return lead .. urlLink(body) .. trail end
    end))
end
CE.Linkify = function(text) return eachPlain(text, linkify) end

---------------------------------------------------------------------------------------------------
-- Smileys
---------------------------------------------------------------------------------------------------
-- Key = Art/Smileys/Smiley-<key>.tga (Art/Smileys/make_smileys.py); the first code is the one written back when
-- the text is copied. A typed "|" reaches the chat escaped as "||".
local SMILEYS = {
    { "smile", ":)", ":-)", "=)" },
    { "grin", ":D", ":-D", "=D" },
    { "laugh", "xD", "XD" },
    { "sad", ":(", ":-(", "=(" },
    { "wink", ";)", ";-)" },
    { "tongue", ":P", ":p", ":-P", ":-p" },
    { "surprised", ":O", ":o", ":-O", ":-o" },
    { "neutral", ":||", ":-||" },
    { "confused", ":/", ":-/" },
    { "cry", ":'(", ";(", ":cry:", ":плачу:" },
    { "kiss", ":*", ":-*", ":kiss:", ":чмок:" },
    { "heart", "<3" },
    { "cool", "8-)", "B-)" },
    { "angry", ">:(", ">:-(" },
    { "devil", ">:)", ">:-)", "3:)" },
    { "happy", "^^", "^_^" },
    { "shocked", "o_O", "O_o", "O_O" },
    -- Extra faces & characters (2026-12-05).
    { "joy", ":joy:", ":слезы:" },
    { "rofl", ":rofl:", ":ржу:" },
    { "unamused", ":unamused:", ":скептик:" },
    { "yum", ":yum:", ":ням:", ":вкусно:" },
    { "hug", ":hug:", ":обнимашки:" },
    { "hearteyes", ":hearteyes:", ":влюблен:" },
    { "hearts", ":hearts:", ":любовь:" },
    { "sick", ":sick:", ":болею:" },
    { "nauseated", ":nauseated:", ":тошнит:" },
    { "vomit", ":vomit:", ":бее:" },
    { "sneeze", ":sneeze:", ":апчхи:" },
    { "spiral", ":spiral:", ":гипноз:" },
    { "dizzy", ":dizzy:", ":нокаут:" },
    { "zany", ":zany:", ":дурачок:" },
    { "angel", ":angel:", "O:)", ":ангел:" },
    { "clown", ":clown:", ":клоун:" },
    { "poop", ":poop:", ":какашка:" },
    { "skull", ":skull:", ":череп:" },
    { "skullbones", ":skullbones:", ":пират:" },
    { "ghost", ":ghost:", ":призрак:" },
    -- Hands (2026-12-05). "(y)" "(n)" are taken before the bracket rules; "\o/" before "o/" and the bare "/".
    { "like", ":like:", "(y)", "(Y)", ":лайк:" },
    { "dislike", ":dislike:", "(n)", "(N)", ":дизлайк:" },
    { "ok", ":ok:", ":ок:" },
    { "victory", ":v:", ":peace:", ":мир:" },
    { "wave", ":wave:", "o/", "\\o/", "\\o", ":привет:" },
    { "clap", ":clap:", ":браво:" },
    { "pray", ":pray:", ":спасибо:" },
    { "muscle", ":muscle:", ":сила:" },
    { "salute", ":salute:", "o7", ":честь:" },
    { "facepalm", ":facepalm:", ":fp:", ":фейспалм:" },
    { "handshake", ":handshake:", ":deal:", ":рукопожатие:", ":сделка:" },
    -- Extra hands (2026-12-05).
    { "point", ":point:", ":ты:" },
    { "callme", ":callme:", ":звони:" },
    { "horns", ":horns:", ":рок:" },
    { "write", ":write:", ":пишу:" },
    { "fingerheart", ":fingerheart:", ":щелчок:" },
    { "crossed", ":crossed:", ":удача:" },
}
CE.SMILEYS = SMILEYS

local byFirst, codeOf = {}, {}
for _, entry in ipairs(SMILEYS) do
    codeOf[entry[1]] = entry[2]
    for i = 2, #entry do
        local code = entry[i]
        local first = code:sub(1, 1)
        byFirst[first] = byFirst[first] or {}
        table.insert(byFirst[first], { code, entry[1] })
    end
end
for _, list in pairs(byFirst) do table.sort(list, function(a, b) return #a[1] > #b[1] end) end

local iconCache = {}
local function smileyIcon(key, size, art)
    art = art or ""
    local id = key .. art .. ":" .. size
    local text = iconCache[id]
    if not text then
        text = "|T" .. SMILEY_PATH .. key .. art .. ":" .. size .. "|t"
        iconCache[id] = text
    end
    return text
end

-- After a code: the end, a space, punctuation or the same sign again (":)))"); never a letter, a digit or "/"
-- ("https://", "C:/Games"). A code that starts with a letter, a digit or "(" ("xD", "8-)", "(y)") needs no letter or
-- digit before it ("f(n)", "no/").
-- Codes ending in ")", "(" or "D" take the same sign repeated with them (":)))" is one smiley).
local REPEAT = { [")"] = true, ["("] = true, D = true }

local function fits(text, i, code)
    local after, tail = text:sub(i + #code, i + #code), code:sub(-1)
    if not (REPEAT[tail] and after == tail) and (letter(after) or after == "/") then return false end
    if code:find("^[%w%(]") and letter(text:sub(i - 1, i - 1)) then return false end
    return true
end

local function blank(ch) return ch == "" or ch:find("^[%s%.,!%?]") ~= nil end

-- Signs typed without a colon: ")" ")))" after a word or alone (not "1)" of a list, not closing a "(" of the same
-- message), "((" at the end of a word, "D" "DD" and "/" as words of their own. Returns the key (or nil), how many
-- characters it takes and the change of open brackets.
local function bare(text, i, opened)
    local ch, prev = text:sub(i, i), text:sub(i - 1, i - 1)
    if ch == ")" then
        local run = #text:match("^%)+", i)
        if prev:find("^%d") then return nil, run, 0 end
        if opened > 0 then return nil, 1, -1 end
        return "smile", run, 0
    elseif ch == "(" then
        local run = #text:match("^%(+", i)
        if blank(text:sub(i + run, i + run)) then return "sad", run, 0 end
        return nil, 1, 1
    elseif ch == "D" then
        local run = #text:match("^D+", i)
        if blank(prev) and blank(text:sub(i + run, i + run)) then return "grin", run, 0 end
        return nil, run, 0
    elseif ch == "/" then
        if (prev == "" or prev:find("^%s")) and (i == #text or text:sub(i + 1, i + 1):find("^%s")) then
            return "confused", 1, 0
        end
    end
    return nil, 1, 0
end

-- state = { size, opened }: the open brackets carry over the parts of one message. A part next to a link or an
-- icon is padded with a letter on that side, so a bracket or a "D" there is not taken for a word of its own.
local function smileys(part, state, first, last)
    if state.left and state.left <= 0 then return part end
    if not part:find("[:;=<>%^xXoO8B3%(%)D/\\]") then return part end
    local size, opened, art = state.size, state.opened, state.art
    local text = (first and "" or "a") .. part .. (last and "" or "a")
    local out, i, from = nil, first and 1 or 2, first and 1 or 2
    local n = #text - (last and 0 or 1)
    while i <= n do
        local list, key, length = byFirst[text:sub(i, i)], nil, nil
        if list then
            for _, candidate in ipairs(list) do
                local code = candidate[1]
                if text:sub(i, i + #code - 1) == code and fits(text, i, code) then
                    key, length = candidate[2], #code
                    local tail = code:sub(-1)
                    if REPEAT[tail] and code:sub(1, 1) ~= "(" then   -- "(y))": the second ")" closes a "(" of the text
                        while text:sub(i + length, i + length) == tail do length = length + 1 end
                    end
                    break
                end
            end
        end
        local step = 1
        if not key then
            local delta
            key, step, delta = bare(text, i, opened)
            opened = math.max(0, opened + delta)
            length = key and step
        end
        if key then
            if state.count then
                state.count = state.count + 1
                i = i + length
            else
                if state.left and state.left <= 0 then break end
                if state.left then state.left = state.left - 1 end
                out = out or {}
                out[#out + 1] = text:sub(from, i - 1)
                out[#out + 1] = smileyIcon(key, size, art)
                i = i + length
                from = i
            end
        else
            i = i + step
        end
    end
    state.opened = opened
    if not out then return part end
    out[#out + 1] = text:sub(from, n)
    return concat(out)
end
CE.SMILEY_SIZE = 28
CE.MAX_SMILEYS = 4
-- Chat smileys sit in the line at CE.CHAT_SIZE (chatSmileyLine, 0 = the text height). Tried and removed on
-- 2026-12-05 at the user's request: a gap between all chat lines (SetSpacing) and big smileys drawn over the line.
-- The 3.3.5 chat frame does not make a line taller for a taller picture, so the time and name of a line with a big
-- smiley can ride up over the line above.
CE.CHAT_SIZE = 20   -- 20 px in chat (2026-12-05)
local function chatSmileyPx()
    return math.max(0, math.floor(tonumber(settings().chatSmileyLine) or CE.CHAT_SIZE))
end
-- 2026-12-05: lifting the smiley with a Y offset (so the name stood at its bottom edge) was tried and removed at the
-- user's request; the smiley is back where the client puts it.
local function chatSmileySize()
    return chatSmileyPx()
end
CE.ChatSmileySize = chatSmileySize

local function smileySize()
    return math.floor(tonumber(settings().chatSmileySize) or CE.SMILEY_SIZE)
end

-- Every smiley has two files (Art/Smileys/make_smileys.py): 64 px and "-32" (32 px). The client scales a texture
-- without mip levels, so a 64 px file drawn at 16 px on screen loses its eyes and mouth; up to SMALL_ART_MAX screen
-- pixels the 32 px file is used. Screen pixels = UI size x screen height / 768 x the frame's effective scale.
CE.SMALL_ART_MAX = 32
local function screenHeight()
    local res = GetCVar and GetCVar("gxResolution")
    return tonumber(type(res) == "string" and res:match("%d+x(%d+)") or nil) or 1080
end
local function artFor(frame, size)
    if type(frame) ~= "table" then frame = UIParent end
    size = tonumber(size) or 0
    if size <= 0 and frame and frame.GetFont then
        local _, font = frame:GetFont()
        size = tonumber(font) or 0
    end
    if size <= 0 then size = 14 end
    local scale = frame and frame.GetEffectiveScale and frame:GetEffectiveScale()
    local px = size * screenHeight() / 768 * (tonumber(scale) or 1)
    return px <= CE.SMALL_ART_MAX and "-32" or "", px
end
CE.ArtFor = artFor

local function withSmileys(text, size, art)
    size = size or smileySize()
    return eachPlain(text, smileys, { size = size, opened = 0, art = art or artFor(nil, size), left = CE.MAX_SMILEYS })
end
CE.Smileys = withSmileys

local function countSmileys(text)
    if type(text) ~= "string" or text == "" then return 0 end
    local state = { size = 0, opened = 0, art = "", count = 0 }
    eachPlain(text, function(part, st, first, last)
        return smileys(part:gsub("|", "||"), st, first, last)
    end, state)
    return state.count
end
CE.CountSmileys = countSmileys

-- Bubbles above the plates (ChatBubbles prepare): their own size, chatSmileySize.
function CE.BubbleText(text, size)
    if type(text) ~= "string" or not on("chatSmileys") or not on("chatSmileyBubbles") then return text end
    return withSmileys(text, size)
end

---------------------------------------------------------------------------------------------------
-- Own name in other people's messages
---------------------------------------------------------------------------------------------------
-- First letter in lower case: ASCII and Cyrillic (UTF-8 А-Я, Ё).
local function lowerFirst(name)
    local b1, b2 = name:byte(1, 2)
    if b1 and b1 >= 65 and b1 <= 90 then return name:sub(1, 1):lower() .. name:sub(2) end
    if b1 == 208 and b2 then
        if b2 >= 144 and b2 <= 159 then return string.char(208, b2 + 32) .. name:sub(3) end
        if b2 >= 160 and b2 <= 175 then return string.char(209, b2 - 32) .. name:sub(3) end
        if b2 == 129 then return string.char(209, 145) .. name:sub(3) end
    end
    return name
end
CE.LowerFirst = lowerFirst

local function findWord(text, word, init)
    local s, e = text:find(word, init, true)
    while s do
        if not letter(text:sub(s - 1, s - 1)) and not letter(text:sub(e + 1, e + 1)) then return s, e end
        s, e = text:find(word, e + 1, true)
    end
end

local function mentions(text)
    local me = myName()
    if type(text) ~= "string" or type(me) ~= "string" or me == "" then return false end
    return findWord(text, me, 1) ~= nil or findWord(text, lowerFirst(me), 1) ~= nil
end
CE.Mentions = mentions

local function highlight(text)
    local me = myName()
    if type(me) ~= "string" or me == "" then return text end
    for _, word in ipairs({ me, lowerFirst(me) }) do
        local out, pos = nil, 1
        local s, e = findWord(text, word, 1)
        while s do
            out = out or {}
            out[#out + 1] = text:sub(pos, s - 1)
            out[#out + 1] = "|c" .. MENTION_COLOUR .. text:sub(s, e) .. "|r"
            pos = e + 1
            s, e = findWord(text, word, pos)
        end
        if out then
            out[#out + 1] = text:sub(pos)
            text = concat(out)
        end
    end
    return text
end

---------------------------------------------------------------------------------------------------
-- Class colours of player names
---------------------------------------------------------------------------------------------------
local classByName = {}
CE.classByName = classByName

local function learn(name, guid)
    name = shortName(name)
    if not name or name == "" or classByName[name] or type(guid) ~= "string" or guid == "" then return end
    if not GetPlayerInfoByGUID then return end
    local ok, _, class = pcall(GetPlayerInfoByGUID, guid)
    if ok and class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class] then classByName[name] = class end
end
CE.Learn = learn

-- Our own cache from chat GUIDs, then the one the nameplates keep (ForeverUI_Nameplates.lua, saved), then us.
local function classOf(name)
    name = shortName(name)
    if not name then return nil end
    local class = classByName[name]
    if class then return class end
    local plates = ForeverUI_NameplatesDB
    local cache = type(plates) == "table" and type(plates.classCache) == "table" and plates.classCache
    class = cache and cache[name]
    if class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class] then return class end
    if isMe(name) and UnitClass then return (select(2, UnitClass("player"))) end
end
CE.ClassOf = classOf

local function classHex(class)
    local colours = CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS
    local c = colours and colours[class]
    if not c then return nil end
    return format("ff%02x%02x%02x", math.floor(c.r * 255 + 0.5), math.floor(c.g * 255 + 0.5), math.floor(c.b * 255 + 0.5))
end

-- "|Hplayer:Name:…|h[Name]|h": a name the client already coloured ("[|cff…") is left alone.
local function colourNames(text)
    if not text:find("|Hplayer:", 1, true) then return text end
    return (text:gsub("(|Hplayer:([^:|]+)[^|]*|h)%[([^%]|]+)%](|h)", function(open, name, shown, close)
        local hex = classHex(classOf(name))
        if hex then return open .. "[|c" .. hex .. shown .. "|r]" .. close end
    end))
end
CE.ColourNames = colourNames

---------------------------------------------------------------------------------------------------
-- Short channel names
---------------------------------------------------------------------------------------------------
local CHANNEL_SHORT = {
    ["Общий"] = "Общ", ["Торговля"] = "Торг", ["ЗащитаЛокальная"] = "Защ", ["ЗащитаГлобальная"] = "ЗащГл",
    ["ПоискСпутников"] = "Поиск", ["Гильдии"] = "Гильд",
    General = "Gen", Trade = "Trade", LocalDefense = "LD", WorldDefense = "WD", LookingForGroup = "LFG",
    GuildRecruitment = "GR",
}
local GROUP_SHORT = {
    CHAT_GUILD_GET = { "Г", "G" }, CHAT_OFFICER_GET = { "О", "O" }, CHAT_PARTY_GET = { "Гр", "P" },
    CHAT_PARTY_LEADER_GET = { "ЛГр", "PL" }, CHAT_PARTY_GUIDE_GET = { "ЛГр", "PG" }, CHAT_RAID_GET = { "Р", "R" },
    CHAT_RAID_LEADER_GET = { "ЛР", "RL" }, CHAT_RAID_WARNING_GET = { "ОР", "RW" },
    CHAT_BATTLEGROUND_GET = { "ПБ", "BG" }, CHAT_BATTLEGROUND_LEADER_GET = { "ЛПБ", "BL" },
}
CE.CHANNEL_SHORT = CHANNEL_SHORT
local groupLabels

-- The labels come from the client's own formats ("|Hchannel:Guild|h[Гильдия]|h %s: "), so they match its language.
local function labels()
    if groupLabels then return groupLabels end
    groupLabels = {}
    for global, short in pairs(GROUP_SHORT) do
        local value = _G[global]
        local label = type(value) == "string" and value:match("%[(.-)%]")
        if label and label ~= "" then groupLabels[label] = ui.russian and short[1] or short[2] end
    end
    return groupLabels
end

local function shortLabel(label)
    local number, name = label:match("^(%d+)%. (.+)$")
    if number then
        name = name:match("^(.-) %- ") or name
        return number .. ". " .. (CHANNEL_SHORT[name] or name)
    end
    return labels()[label]
end

local function shortenChannel(text)
    local open, label, close, rest = text:match("^(|Hchannel:[^|]*|h)%[([^%]]+)%](|h)(.*)$")
    if open then
        local short = shortLabel(label)
        if short then return open .. "[" .. short .. "]" .. close .. rest end
        return text
    end
    label, rest = text:match("^%[([^%]|]+)%](.*)$")
    local short = label and labels()[label]
    if short then return "[" .. short .. "]" .. rest end
    return text
end
CE.ShortenChannel = shortenChannel

---------------------------------------------------------------------------------------------------
-- Chat filters: links, smileys, own name
---------------------------------------------------------------------------------------------------
local function filter(self, event, message, author, ...)
    if type(message) ~= "string" or not master() then return end
    learn(author, (select(10, ...)))
    local result = message
    if on("chatLinks") then result = eachPlain(result, linkify) end
    if on("chatSmileys") then
        local size = chatSmileySize(self)
        result = withSmileys(result, size, artFor(self, size))
    end
    if on("chatMention") and event ~= "CHAT_MSG_WHISPER_INFORM" and event ~= "CHAT_MSG_BN_WHISPER_INFORM"
        and not isMe(author) then
        result = eachPlain(result, highlight)
    end
    if result ~= message then return false, result, author, ... end
end
CE.Filter = filter

local FILTER_EVENTS = { "SAY", "YELL", "EMOTE", "PARTY", "PARTY_LEADER", "RAID", "RAID_LEADER", "RAID_WARNING",
    "GUILD", "OFFICER", "BATTLEGROUND", "BATTLEGROUND_LEADER", "WHISPER", "WHISPER_INFORM", "CHANNEL", "BN_WHISPER",
    "BN_WHISPER_INFORM", "BN_CONVERSATION", "AFK", "DND" }
if ChatFrame_AddMessageEventFilter then
    for _, event in ipairs(FILTER_EVENTS) do ChatFrame_AddMessageEventFilter("CHAT_MSG_" .. event, filter) end
end

---------------------------------------------------------------------------------------------------
-- Lines of every tab: time, short channels, name colours, copy buffer
---------------------------------------------------------------------------------------------------
local buffers, byId, lastId = {}, {}, 0
local originals = {}
CE.buffers = buffers

local function chatFrames()
    local list, seen = {}, {}
    local function add(frame)
        if frame and not seen[frame] then
            seen[frame] = true
            list[#list + 1] = frame
        end
    end
    for id = 1, NUM_CHAT_WINDOWS or 0 do add(_G["ChatFrame" .. id]) end
    if type(CHAT_FRAMES) == "table" then
        for _, name in ipairs(CHAT_FRAMES) do add(_G[name]) end
    end
    return list
end
CE.ChatFrames = chatFrames

local function isCombatLog(frame)
    if frame == _G.COMBATLOG then return true end
    return IsCombatLog ~= nil and IsCombatLog(frame) and true or false
end

local function remember(frame, text, r, g, b, at, old)
    local buf = buffers[frame]
    if not buf then
        buf = { n = 0, items = {} }
        buffers[frame] = buf
    end
    lastId = lastId + 1
    buf.n = buf.n + 1
    local slot = (buf.n - 1) % BUFFER + 1
    local previous = buf.items[slot]
    if previous then byId[previous.id] = nil end
    local entry = { id = lastId, text = text, t = at or time(), r = r, g = g, b = b, old = old }
    buf.items[slot] = entry
    byId[lastId] = entry
    return entry
end

local function entries(frame)
    local buf, list = buffers[frame], {}
    if not buf then return list end
    for i = math.max(1, buf.n - BUFFER + 1), buf.n do list[#list + 1] = buf.items[(i - 1) % BUFFER + 1] end
    return list
end
CE.Entries = entries

local function clock(at) return date("%H:%M", at) end

local function stamp(entry)
    return format("|c%s|Hfuitime:%d|h[%s]|h|r ", TIME_COLOUR, entry.id, clock(entry.t))
end

local function decorate(frame, text, r, g, b)
    if type(text) ~= "string" or text == "" or not master() or isCombatLog(frame) then return text end
    if on("chatShortChannels") then text = shortenChannel(text) end
    if on("chatClassNames") then text = colourNames(text) end
    local entry = remember(frame, text, r, g, b)
    if on("chatTime") then text = stamp(entry) .. text end
    return text
end
CE.Decorate = decorate

local function wrap(frame)
    if not frame or originals[frame] or type(frame.AddMessage) ~= "function" then return end
    local original = frame.AddMessage
    originals[frame] = original
    frame.AddMessage = function(self, text, r, g, b, ...)
        return original(self, decorate(self, text, r, g, b), r, g, b, ...)
    end
end
CE.Wrap = wrap

---------------------------------------------------------------------------------------------------
-- Copying: plain text, the clipboard (if the client has one) or a small window with the text selected
---------------------------------------------------------------------------------------------------
-- Text for an edit box: smileys back to their code, icons and colour codes gone, links as their text. A typed
-- "|" stays "||" (an edit box shows it as one sign).
local function plain(text)
    text = text:gsub("|T[^|]-Smiley%-(%a+)[^|]*|t", function(key) return codeOf[key] or "" end)
    text = text:gsub("|T.-|t", ""):gsub("|K.-|k", "?")
    text = text:gsub("|H.-|h(.-)|h", "%1")
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    return text
end
CE.Plain = plain

local function lineText(entry)
    local text = plain(entry.text)
    if on("chatTime") then text = "[" .. clock(entry.t) .. "] " .. text end
    return text
end

-- The same line with the chat colours kept (name colours, links, the grey time): the same signs as lineText, so it
-- wraps the same. The message colour is the colour of the font string (|r returns to it).
local function tinted(text)
    text = text:gsub("|T[^|]-Smiley%-(%a+)[^|]*|t", function(key) return codeOf[key] or "" end)
    text = text:gsub("|T.-|t", ""):gsub("|K.-|k", "?")
    return (text:gsub("|H.-|h(.-)|h", "%1"))
end

local function lineTinted(entry)
    local text = tinted(entry.text)
    if on("chatTime") then text = "|c" .. TIME_COLOUR .. "[" .. clock(entry.t) .. "]|r " .. text end
    return text
end
CE.LineTinted = lineTinted

function CE.CanCopyToClipboard() return type(CopyToClipboard) == "function" end
function CE.CanFlash() return type(FlashWindow) == "function" end

local popup
local function buildPopup()
    popup = CreateFrame("Frame", "ForeverStockUIChatLink", UIParent)
    popup:SetSize(460, 72)
    popup:SetPoint("CENTER", UIParent, "CENTER", 0, 180)
    popup:SetFrameStrata("DIALOG")
    popup:SetToplevel(true)
    popup:EnableMouse(true)
    popup:Hide()
    W.NineSlice(popup, W.UV.ddBg, { 9, 6, 9, 12 }, "BACKGROUND")
    tinsert(UISpecialFrames, popup:GetName())
    local title = W.Text(popup, W.fonts.small)
    title:SetPoint("TOPLEFT", popup, "TOPLEFT", 14, -12)
    title:SetPoint("RIGHT", popup, "RIGHT", -34, 0)
    title:SetJustifyH("LEFT")
    local close = W.CloseButton(popup, function() popup:Hide() end, 22)
    close:SetPoint("TOPRIGHT", popup, "TOPRIGHT", -6, -5)
    local box = CreateFrame("EditBox", nil, popup)
    box:SetHeight(24)
    box:SetPoint("BOTTOMLEFT", popup, "BOTTOMLEFT", 14, 12)
    box:SetPoint("BOTTOMRIGHT", popup, "BOTTOMRIGHT", -14, 12)
    box:SetFontObject(W.fonts.value)
    box:SetAutoFocus(false)
    box:SetTextInsets(8, 8, 0, 0)
    W.StyleInput(box)
    box:SetScript("OnEscapePressed", function() popup:Hide() end)
    box:SetScript("OnEnterPressed", function() popup:Hide() end)
    box:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    popup.title, popup.box = title, box
end

-- Shows the text selected for Ctrl+C.
function CE.ShowText(text, heading)
    if not popup then buildPopup() end
    popup.value = text
    popup.title:SetText((heading or "") .. "  |cff9d9d9d" .. L("Ctrl+C — скопировать, Esc — закрыть",
        "Ctrl+C copies, Esc closes") .. "|r")
    popup:Show()
    popup.box:SetText(text)
    popup.box:SetFocus()
    popup.box:HighlightText()
end

local lastCopy
-- clipboard: the client's CopyToClipboard (patched clients), otherwise the window.
local function copyOut(text, heading)
    local clip = text:gsub("||", "|")
    if CE.CanCopyToClipboard() and pcall(CopyToClipboard, clip) then
        lastCopy = "clipboard"
        ui.Print(L("Скопировано в буфер обмена: ", "Copied to the clipboard: ") .. text)
        return
    end
    lastCopy = "window"
    CE.ShowText(text, heading)
end

function CE.OpenLink(url)
    copyOut(url, L("Ссылка", "Link"))
end

function CE.CopyLine(id)
    local entry = byId[id]
    if not entry then return end
    copyOut(lineText(entry), L("Строка чата", "Chat line"))
end

-- The whole tab in a WoW Forever window, selected for Ctrl+C. The edit box text is invisible (alpha 0): every line
-- is drawn again in its chat colours by a font string of the same font and width, so Ctrl+C still copies plain text
-- (an edit box copies colour codes as they are). The coloured lines lie on a frame above the edit box (mouse off):
-- the selection of the edit box is under the text, not over it (2026-12-06: the selection hid the selected text).
-- 2026-12-06: the last lines could hang below the window with no scroll bar: the scroll height was read once, a
-- frame after SetText, before the long lines had wrapped. Now the height follows the edit box until it settles.
local COPY_SETTLE, COPY_WAIT = 10, 120   -- frames of an unchanged height; frames at most
local COPY_GRIP = 36                      -- the title strip that moves the window
local copyWin
local function copyFont() return ChatFontNormal or W.fonts.value end

local function copyContentHeight(f)
    local height = f.box:GetHeight() or 0
    local last, top = f.lines[f.count or 0], f.box:GetTop()
    if last and top and last:GetBottom() then height = math.max(height, top - last:GetBottom()) end
    return height + 8
end

local function fitCopy(f)
    local height = copyContentHeight(f)
    if height ~= f.content then
        f.content = height
        f.scroll:SetContentHeight(height)
    end
    return height
end

local function paintCopy(f, list)
    local width = f.box:GetWidth()
    for i, entry in ipairs(list) do
        local fs = f.lines[i]
        if not fs then
            fs = f.paint:CreateFontString(nil, "ARTWORK")
            fs:SetFontObject(copyFont())
            fs:SetJustifyH("LEFT")
            fs:SetJustifyV("TOP")
            if fs.SetNonSpaceWrap then fs:SetNonSpaceWrap(true) end   -- a long word breaks as in the edit box
            if i == 1 then
                fs:SetPoint("TOPLEFT", f.box, "TOPLEFT", 0, 0)
            else
                fs:SetPoint("TOPLEFT", f.lines[i - 1], "BOTTOMLEFT", 0, 0)
            end
            f.lines[i] = fs
        end
        fs:SetWidth(width)
        fs:SetTextColor(entry.r or 1, entry.g or 1, entry.b or 1)
        local text = lineTinted(entry)
        fs:SetText(text ~= "" and text or " ")
        fs:Show()
    end
    for i = #list + 1, #f.lines do f.lines[i]:Hide() end
    f.count = #list
end

local function buildCopyWindow()
    local f = CreateFrame("Frame", "ForeverStockUIChatCopy", UIParent)
    f:SetSize(640, 440)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:Hide()
    tinsert(UISpecialFrames, f:GetName())
    local base = f:GetFrameLevel()
    f.chromeArt = W.BuildBronzeChrome(f, 0.5, false)
    local header = CreateFrame("Frame", nil, f)
    header:SetAllPoints(f)
    header:SetFrameLevel(base + 8)
    -- The window moves only by its title strip (2026-12-06, user): a drag over the text or the empty space under it
    -- no longer carries the window off; a click there puts the cursor in the text.
    local grip = CreateFrame("Frame", nil, f)
    grip:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    grip:SetPoint("TOPRIGHT", f, "TOPRIGHT", -32, 0)
    grip:SetHeight(COPY_GRIP)
    grip:SetFrameLevel(base + 9)
    grip:EnableMouse(true)
    grip:RegisterForDrag("LeftButton")
    grip:SetScript("OnDragStart", function() f:StartMoving() end)
    grip:SetScript("OnDragStop", function() f:StopMovingOrSizing() end)
    f.grip = grip
    local title = W.Text(header, W.fonts.title)
    title:SetPoint("CENTER", header, "TOP", 0, f.chromeArt.headerY)
    local hint = W.Text(header, W.fonts.small)
    hint:SetPoint("TOPLEFT", f, "TOPLEFT", 24, -42)
    hint:SetText(L("Весь текст выделен: Ctrl+C — скопировать, Esc — закрыть.",
        "All the text is selected: Ctrl+C copies, Esc closes."))
    local close = W.CloseButton(f, function() f:Hide() end, 28)
    close:SetFrameLevel(base + 10)
    close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, 0)
    local scroll = W.Scroll(f, 8, 5)
    scroll:SetPoint("TOPLEFT", f, "TOPLEFT", 24, -62)
    scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -36, 24)
    scroll:SetFrameLevel(base + 7)
    local box = CreateFrame("EditBox", nil, scroll.child)
    box:SetMultiLine(true)
    box:SetAutoFocus(false)
    box:SetMaxLetters(0)
    box:SetFontObject(copyFont())
    box:SetTextColor(1, 1, 1, 0)        -- the coloured lines under it are what is seen
    box:SetPoint("TOPLEFT", scroll.child, "TOPLEFT", 0, 0)
    box:SetWidth(560)
    box:SetScript("OnEscapePressed", function() f:Hide() end)
    if box.SetHighlightColor then box:SetHighlightColor(0.3, 0.55, 1, 0.45) end
    local paint = CreateFrame("Frame", nil, scroll.child)   -- the coloured lines, above the edit box
    paint:SetAllPoints(scroll.child)
    paint:SetFrameLevel((box:GetFrameLevel() or 1) + 2)
    paint:EnableMouse(false)
    f.title, f.box, f.scroll, f.lines, f.paint = title, box, scroll, {}, paint
    scroll:HookScript("OnSizeChanged", function(_, width)
        if not width or width <= 0 then return end
        box:SetWidth(width)
        for _, fs in ipairs(f.lines) do fs:SetWidth(width) end
    end)
    box:SetScript("OnSizeChanged", function() fitCopy(f) end)
    f:SetScript("OnMouseDown", function() box:SetFocus() end)
    scroll:EnableMouse(true)
    scroll:SetScript("OnMouseDown", function()
        box:SetFocus()
        if box.SetCursorPosition then box:SetCursorPosition(#(box:GetText() or "")) end
    end)
    -- The cursor (arrows, Page Down, a click) stays in sight.
    box:SetScript("OnCursorChanged", function(_, _, y, _, h)
        local top, view = -(y or 0), scroll:GetHeight() or 0
        local offset = scroll:GetVerticalScroll() or 0
        if top < offset then
            scroll:ScrollTo(top)
        elseif top + (h or 0) > offset + view then
            fitCopy(f)
            scroll:ScrollTo(top + (h or 0) - view)
        end
    end)
    -- After SetText the lines wrap over a few frames: the height is followed, and the end shown, until it settles.
    local sizer = CreateFrame("Frame", nil, f)
    sizer:Hide()
    sizer:SetScript("OnShow", function(self) self.frames, self.still, self.height = 0, 0, nil end)
    sizer:SetScript("OnUpdate", function(self)
        self.frames = (self.frames or 0) + 1
        local height = fitCopy(f)
        if height == self.height then self.still = (self.still or 0) + 1 else self.still = 0 end
        self.height = height
        scroll:ScrollTo(math.huge)
        if self.still >= COPY_SETTLE or self.frames >= COPY_WAIT then self:Hide() end
    end)
    f.sizer = sizer
    copyWin = f
end

function CE.OpenCopy(frame)
    frame = frame or SELECTED_CHAT_FRAME or DEFAULT_CHAT_FRAME
    if not frame then return end
    if not copyWin then buildCopyWindow() end
    local list, lines = entries(frame), {}
    for _, entry in ipairs(list) do lines[#lines + 1] = lineText(entry) end
    local name = frame.GetID and GetChatWindowInfo and GetChatWindowInfo(frame:GetID())
    copyWin.title:SetText(L("Текст вкладки", "Tab text") .. (name and name ~= "" and (" «" .. name .. "»") or ""))
    copyWin:Show()
    paintCopy(copyWin, list)
    copyWin.box:SetText(concat(lines, "\n"))
    copyWin.box:SetFocus()
    copyWin.box:HighlightText()
    copyWin.sizer:Hide()
    copyWin.sizer:Show()
    return lines
end

-- Clicks: the end of the stock SetItemRef shows an unknown link in ItemRefTooltip; ours are caught there.
local function installClicks()
    if not ItemRefTooltip or ItemRefTooltip.fuiChatLinks or type(ItemRefTooltip.SetHyperlink) ~= "function" then return end
    ItemRefTooltip.fuiChatLinks = true
    local original = ItemRefTooltip.SetHyperlink
    ItemRefTooltip.SetHyperlink = function(self, link, ...)
        if type(link) == "string" then
            local url = link:match("^fuiurl:(.+)$")
            if url then
                self:Hide()
                CE.OpenLink(url)
                return
            end
            local id = link:match("^fuitime:(%d+)$")
            if id then
                self:Hide()
                CE.CopyLine(tonumber(id))
                return
            end
        end
        return original(self, link, ...)
    end
end
installClicks()

-- Shift-click puts a link into the input box: ours must never reach the server, the address goes in as text.
local function cleanInsert(text)
    if type(text) ~= "string" or not text:find("|Hfui", 1, true) then return end
    local box = ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow()
    if not box then return end
    local current = box:GetText() or ""
    local fixed = current:gsub("|c%x%x%x%x%x%x%x%x(|Hfui.-|h.-|h)|r", "%1")
    fixed = fixed:gsub("|Hfuiurl:(.-)|h.-|h", "%1"):gsub("|Hfuitime:%d+|h.-|h ?", "")
    if fixed ~= current then box:SetText(fixed) end
end
CE.CleanInsert = cleanInsert
if hooksecurefunc and ChatEdit_InsertLink then hooksecurefunc("ChatEdit_InsertLink", cleanInsert) end

---------------------------------------------------------------------------------------------------
-- Copy button in the corner of the chat window (shown while the mouse is over it) and the tab menu item
---------------------------------------------------------------------------------------------------
local copyButtons = {}
local COPY_ICON = [[Interface\Buttons\UI-GuildButton-PublicNote-Up]]

local function addCopyButton(frame)
    if copyButtons[frame] or isCombatLog(frame) or not frame.CreateTexture then return end
    local button = W.IconButton(frame, 18, COPY_ICON, function() CE.OpenCopy(frame) end)
    button:SetFrameLevel((frame:GetFrameLevel() or 1) + 6)
    button:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -2, -2)
    button:HookScript("OnEnter", function(self)
        W.ShowTooltip(self, L("Скопировать текст вкладки", "Copy the tab text"),
            L("Окно с историей вкладки, текст выделен для Ctrl+C.", "A window with the tab history, selected for Ctrl+C."))
    end)
    button:HookScript("OnLeave", function() if GameTooltip_Hide then GameTooltip_Hide() end end)
    button:SetAlpha(0)
    button:Hide()
    copyButtons[frame] = button
end
CE.copyButtons = copyButtons

local hover = CreateFrame("Frame")
CE.hover = hover
local hoverWait = 0
hover:SetScript("OnUpdate", function(_, elapsed)
    hoverWait = hoverWait - (elapsed or 0)
    if hoverWait > 0 then return end
    hoverWait = 0.1
    local want = on("chatCopyButton")
    for frame, button in pairs(copyButtons) do
        local show = want and frame:IsVisible() and MouseIsOver
            and (MouseIsOver(frame) or (button:IsShown() and MouseIsOver(button)))
        if show then
            if not button:IsShown() then button:Show() end
            button:SetAlpha(1)
        elseif button:IsShown() then
            button:SetAlpha(0)
            button:Hide()
        end
    end
end)

if hooksecurefunc and FCFOptionsDropDown_Initialize and UIDropDownMenu_AddButton then
    hooksecurefunc("FCFOptionsDropDown_Initialize", function()
        if UIDROPDOWNMENU_MENU_LEVEL ~= 1 or not on("chatCopyButton") then return end
        local frame = (FCF_GetCurrentChatFrame and FCF_GetCurrentChatFrame()) or SELECTED_CHAT_FRAME
        local info = UIDropDownMenu_CreateInfo and UIDropDownMenu_CreateInfo() or {}
        info.text = L("Скопировать текст", "Copy text")
        info.notCheckable = 1
        info.func = function() CE.OpenCopy(frame) end
        UIDropDownMenu_AddButton(info, 1)
    end)
end

---------------------------------------------------------------------------------------------------
-- Smiley picker: a standalone button next to the chat (movable in Edit Mode) and a panel of every smiley; a click types its code
---------------------------------------------------------------------------------------------------
local picker, pickerButton, targetBox
local PICK_COLUMNS, PICK_CELL, PICK_ICON = 9, 40, 32

local function activeBox() return ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow() end

-- The code goes into the box being typed in (the one open when the button was pressed); with no box open, the
-- chat input opens with the code in it. A space keeps it apart from the word before.
function CE.InsertSmiley(code)
    local box = activeBox()
    if not box and targetBox and targetBox:IsShown() then
        box = targetBox
        if ChatEdit_ActivateChat then ChatEdit_ActivateChat(box) end
    end
    if not box and ChatFrame_OpenChat then
        -- The client's ChatFrame_OpenChat writes its text only on the box's next OnUpdate (setText), which wiped a
        -- code typed in right after it (2026-12-05, seen in game). So the code is the text it opens with.
        local text = code .. " "
        box = ChatFrame_OpenChat(text, SELECTED_CHAT_FRAME) or activeBox()
        if box and box.setText ~= 1 and (box:GetText() or "") == "" then box:Insert(text) end
        return box
    end
    if not box then return end
    local text = box:GetText() or ""
    if countSmileys(text) >= CE.MAX_SMILEYS then return box, false end
    local gap = (text == "" or text:find("%s$")) and "" or " "
    box:Insert(gap .. code .. " ")
    return box
end

local function buildPicker()
    picker = CreateFrame("Frame", "ForeverStockUISmileyPicker", UIParent)
    local rows = math.ceil(#SMILEYS / PICK_COLUMNS)
    picker:SetSize(PICK_COLUMNS * PICK_CELL + 16, rows * PICK_CELL + 18)
    picker:SetFrameStrata("DIALOG")
    picker:SetClampedToScreen(true)
    picker:EnableMouse(true)
    picker:Hide()
    W.NineSlice(picker, W.UV.ddBg, { 9, 6, 9, 12 }, "BACKGROUND")
    tinsert(UISpecialFrames, picker:GetName())
    local catcher = CreateFrame("Button", nil, UIParent)
    catcher:SetAllPoints(UIParent)
    catcher:SetFrameStrata("DIALOG")
    catcher:RegisterForClicks("AnyUp")
    catcher:SetScript("OnClick", function() picker:Hide() end)
    catcher:Hide()
    picker.catcher = catcher
    picker:SetScript("OnHide", function(self) self.catcher:Hide() end)
    picker.cells = {}
    for index, entry in ipairs(SMILEYS) do
        local cell = CreateFrame("Button", nil, picker)
        cell:SetSize(PICK_CELL - 2, PICK_CELL - 2)
        local col, row = (index - 1) % PICK_COLUMNS, math.floor((index - 1) / PICK_COLUMNS)
        cell:SetPoint("TOPLEFT", picker, "TOPLEFT", 8 + col * PICK_CELL, -8 - row * PICK_CELL)
        local icon = cell:CreateTexture(nil, "ARTWORK")
        icon:SetTexture(SMILEY_PATH .. entry[1] .. artFor(picker, PICK_ICON))
        icon:SetSize(PICK_ICON, PICK_ICON)
        icon:SetPoint("CENTER", cell, "CENTER", 0, 0)
        local glow = cell:CreateTexture(nil, "HIGHLIGHT")
        glow:SetTexture([[Interface\Buttons\ButtonHilight-Square]])
        glow:SetBlendMode("ADD")
        glow:SetAllPoints(cell)
        -- A typed "|" is one sign in the input box; the tooltip shows the escaped form.
        cell.key, cell.code, cell.shown = entry[1], (entry[2]:gsub("||", "|")), entry[2]
        cell:SetScript("OnClick", function(self)
            CE.InsertSmiley(self.code)
            picker:Hide()
        end)
        cell:SetScript("OnEnter", function(self) W.ShowTooltip(self, self.shown) end)
        cell:SetScript("OnLeave", function() if GameTooltip_Hide then GameTooltip_Hide() end end)
        picker.cells[index] = cell
    end
end

function CE.TogglePicker(anchor)
    if not picker then buildPicker() end
    if picker:IsShown() then
        picker:Hide()
        return picker
    end
    picker:ClearAllPoints()
    picker:SetPoint("BOTTOMLEFT", anchor or UIParent, "TOPRIGHT", 2, 0)
    picker.catcher:Show()
    picker:Show()
    picker:SetFrameLevel((picker.catcher:GetFrameLevel() or 1) + 10)
    for _, cell in ipairs(picker.cells) do cell:SetFrameLevel(picker:GetFrameLevel() + 1) end
    return picker
end

local function applyPicker()
    local want = on("chatSmileys") and on("chatSmileyPicker")
    if want and not pickerButton then
        local parent = UIParent
        if not parent then return end
        local b = CreateFrame("Button", "ForeverStockUISmileyButton", parent)
        b:SetSize(24, 24)
        b:SetFrameStrata("MEDIUM")
        b:SetFrameLevel(10)
        b:SetClampedToScreen(true)
        if ChatFrame1 then
            b:SetPoint("TOPRIGHT", ChatFrame1, "BOTTOMLEFT", -6, -5)
        else
            b:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 8, 12)
        end
        if ui.RegisterEditFrame then
            ui.RegisterEditFrame(b, L("Кнопка смайликов", "Smiley button"), "chat")
        end
        local icon = b:CreateTexture(nil, "ARTWORK")
        icon:SetTexture(SMILEY_PATH .. "smile" .. artFor(b, 24))
        icon:SetAllPoints(b)
        local glow = b:CreateTexture(nil, "HIGHLIGHT")
        glow:SetTexture([[Interface\Buttons\ButtonHilight-Square]])
        glow:SetBlendMode("ADD")
        glow:SetAllPoints(b)
        -- The box being typed in may lose focus on the click; it is remembered on the press.
        b:SetScript("OnMouseDown", function() targetBox = activeBox() end)
        b:SetScript("OnClick", function(self) CE.TogglePicker(self) end)
        b:SetScript("OnEnter", function(self)
            W.ShowTooltip(self, L("Смайлики", "Smileys"),
                L("Выберите смайлик: его код встанет в строку ввода. Позицию можно поменять в режиме редактирования.",
                    "Pick a smiley: its code goes into the input line. Move it in Edit Mode."))
        end)
        b:SetScript("OnLeave", function() if GameTooltip_Hide then GameTooltip_Hide() end end)
        pickerButton = b
        CE.pickerButton = b
    end
    if pickerButton then
        if want then pickerButton:Show() else pickerButton:Hide() end
    end
    if not want and picker then picker:Hide() end
end

---------------------------------------------------------------------------------------------------
-- Settings that live in the client: its own timestamps, the arrow keys of the input boxes
---------------------------------------------------------------------------------------------------
local arrowsTaken = false

local function editBoxOf(frame)
    return frame and frame.GetName and frame:GetName() and _G[frame:GetName() .. "EditBox"]
end

local function applyArrows()
    local want = on("chatInputArrows")
    if not want and not arrowsTaken then return end
    for _, frame in ipairs(chatFrames()) do
        local box = editBoxOf(frame)
        if box and box.SetAltArrowKeyMode then box:SetAltArrowKeyMode(not want) end
    end
    if ChatFrameEditBox and ChatFrameEditBox.SetAltArrowKeyMode then ChatFrameEditBox:SetAltArrowKeyMode(not want) end
    arrowsTaken = want
end

-- Our time replaces the client's (CVar showTimestamps); the client's choice is kept and comes back when ours is off.
local function applyTime()
    if not GetCVar or not SetCVar then return end
    local db = settings()
    local stock = GetCVar("showTimestamps")
    if on("chatTime") then
        if stock and stock ~= "none" then
            db.chatTimeStock = stock
            SetCVar("showTimestamps", "none")
        end
        CHAT_TIMESTAMP_FORMAT = nil
    elseif type(db.chatTimeStock) == "string" then
        SetCVar("showTimestamps", db.chatTimeStock)
        CHAT_TIMESTAMP_FORMAT = db.chatTimeStock
        db.chatTimeStock = nil
    end
end

local function setupFrames()
    for _, frame in ipairs(chatFrames()) do
        wrap(frame)
        addCopyButton(frame)
    end
end

-- 2026-12-05: smileys at the text height (0) and then at 20 px were too small to read; a saved 0 or 20 (the old
-- defaults) becomes 28 once. A size the user picks later stays.
local function migrate()
    local db = settings()
    if db.chatSmileySize28 then return end
    local size = tonumber(db.chatSmileySize) or 0
    if size == 0 or size == 20 then db.chatSmileySize = CE.SMILEY_SIZE end
    db.chatSmileySize20 = nil
    db.chatSmileySize28 = true
end
-- Keys of the removed line gap, big smileys and smiley lift (2026-12-05).
local REMOVED_KEYS = { "chatLineSpacing", "chatLineSpacing3", "chatLineSpacing10", "chatSmileyBig", "chatSmileyShift",
    "chatSmileyLift" }
local function forgetRemoved()
    local db = settings()
    for _, key in ipairs(REMOVED_KEYS) do db[key] = nil end
    -- Saved old defaults (18, 23 or 24) follow the new default (20) once.
    if not db.chatSmileyLine20 then
        local line = tonumber(db.chatSmileyLine)
        if line == 18 or line == 23 or line == 24 then db.chatSmileyLine = CE.CHAT_SIZE end
        db.chatSmileyLine18 = nil
        db.chatSmileyLine23 = nil
        db.chatSmileyLine20 = true
    end
end

function CE.Apply()
    migrate()
    forgetRemoved()
    setupFrames()
    applyArrows()
    applyTime()
    applyPicker()
    if ui.ChatBubbles and ui.ChatBubbles.RefreshSmileys then ui.ChatBubbles.RefreshSmileys() end
end

-- Whisper windows of the client are opened later.
if hooksecurefunc and FCF_OpenTemporaryWindow then
    hooksecurefunc("FCF_OpenTemporaryWindow", function() CE.Apply() end)
end
setupFrames()

---------------------------------------------------------------------------------------------------
-- History after /reload and the next login (per character, the tabs 1..NUM_CHAT_WINDOWS)
---------------------------------------------------------------------------------------------------
local function charKey()
    return (myName() or "?") .. " - " .. (GetRealmName and GetRealmName() or "?")
end

function CE.SaveHistory()
    local db = settings()
    if type(db.chatHistoryChars) ~= "table" then db.chatHistoryChars = {} end
    local key = charKey()
    if not on("chatHistory") then
        db.chatHistoryChars[key] = nil
        return
    end
    local keep = math.floor(tonumber(db.chatHistoryLines) or 50)
    local saved = {}
    for id = 1, NUM_CHAT_WINDOWS or 0 do
        local frame = _G["ChatFrame" .. id]
        if frame and not isCombatLog(frame) then
            local list, lines = entries(frame), {}
            for i = math.max(1, #list - keep + 1), #list do
                local e = list[i]
                lines[#lines + 1] = { t = e.t, s = e.text, r = e.r, g = e.g, b = e.b }
            end
            if #lines > 0 then saved[id] = lines end
        end
    end
    db.chatHistoryChars[key] = saved
end

local restored = false
function CE.RestoreHistory()
    if restored then return 0 end
    restored = true
    local db = settings()
    local all = type(db.chatHistoryChars) == "table" and db.chatHistoryChars[charKey()]
    if not on("chatHistory") or type(all) ~= "table" then return 0 end
    local count = 0
    for id, lines in pairs(all) do
        local frame = _G["ChatFrame" .. tostring(id)]
        local add = frame and (originals[frame] or frame.AddMessage)
        if add and type(lines) == "table" then
            for _, line in ipairs(lines) do
                if type(line) == "table" and type(line.s) == "string" then
                    -- Lines saved while chat smileys were bigger than the text get the chat size back.
                    local size = chatSmileySize(frame)
                    local art = artFor(frame, size)
                    local text = line.s:gsub("|T[^|]-Smiley%-(%a+)[^|]*|t",
                        function(key) return smileyIcon(key, size, art) end)
                    local entry = remember(frame, text, line.r, line.g, line.b, line.t, true)
                    local dim = 0.6
                    add(frame, stamp(entry) .. text, (line.r or 1) * dim, (line.g or 1) * dim, (line.b or 1) * dim)
                    count = count + 1
                end
            end
            if #lines > 0 then add(frame, "|cff6f6f6f— — —|r") end
        end
    end
    return count
end

---------------------------------------------------------------------------------------------------
-- Notification sounds: whisper always, party, raid and own name only out of combat
---------------------------------------------------------------------------------------------------
local SOUND_EVENTS = {
    CHAT_MSG_WHISPER = "whisper", CHAT_MSG_BN_WHISPER = "whisper",
    CHAT_MSG_PARTY = "party", CHAT_MSG_PARTY_LEADER = "party",
    CHAT_MSG_RAID = "raid", CHAT_MSG_RAID_LEADER = "raid",
    -- Only for the own-name sound.
    CHAT_MSG_SAY = false, CHAT_MSG_YELL = false, CHAT_MSG_GUILD = false, CHAT_MSG_OFFICER = false,
    CHAT_MSG_CHANNEL = false, CHAT_MSG_BATTLEGROUND = false, CHAT_MSG_BATTLEGROUND_LEADER = false,
    CHAT_MSG_RAID_WARNING = false,
}
local SOUND_KEYS = { whisper = "chatSoundWhisper", party = "chatSoundParty", raid = "chatSoundRaid",
    mention = "chatSoundMention" }
CE.SOUND_EVENTS, CE.SOUND_KEYS = SOUND_EVENTS, SOUND_KEYS
local lastSound, lastPlayed, lastFlash = {}, nil, nil

local function inCombat()
    if InCombatLockdown and InCombatLockdown() then return true end
    return UnitAffectingCombat ~= nil and UnitAffectingCombat("player") and true or false
end

local function soundOf(kind)
    local value = settings()[SOUND_KEYS[kind]]
    if type(value) ~= "string" or value == "" then return nil end
    return value
end

local function playAlert(sound)
    if ui.Suite and ui.Suite.PlayAlert then ui.Suite.PlayAlert(sound) elseif PlaySound then PlaySound(sound) end
end
CE.PlayAlert = playAlert

-- true when the kind has a sound (played now or skipped as too soon).
local function play(kind)
    local sound = soundOf(kind)
    if not sound then return false end
    local now = GetTime()
    if lastSound[kind] and now - lastSound[kind] < SOUND_GAP then return true end
    lastSound[kind] = now
    lastPlayed = { kind = kind, sound = sound, at = now }
    playAlert(sound)
    return true
end

local function flash()
    if not on("chatFlashWhisper") or not CE.CanFlash() then return end
    if type(IsWindowFocused) == "function" and IsWindowFocused() then return end
    lastFlash = GetTime()
    pcall(FlashWindow)
end

function CE.OnChatEvent(event, message, author)
    if not master() or isMe(author) then return end
    local kind = SOUND_EVENTS[event]
    if kind == nil then return end
    if kind == "whisper" then
        play("whisper")
        flash()
        return
    end
    if inCombat() then return end
    if on("chatMention") and mentions(message) and play("mention") then return end
    if kind then play(kind) end
end

-- The client plays its own whisper sound when no whisper came for 5 minutes (tellTimer of the chat window,
-- set right after ChatEdit_SetLastTellTarget): while ours is on, the timer is pushed far away, so one sound plays.
if hooksecurefunc and ChatEdit_SetLastTellTarget then
    hooksecurefunc("ChatEdit_SetLastTellTarget", function()
        if not master() or not soundOf("whisper") then return end
        local far = GetTime() + 3600
        for _, frame in ipairs(chatFrames()) do frame.tellTimer = far end
    end)
end

---------------------------------------------------------------------------------------------------
-- Events, /fuicopy, report
---------------------------------------------------------------------------------------------------
local events = CreateFrame("Frame")
CE.events = events
for event in pairs(SOUND_EVENTS) do pcall(events.RegisterEvent, events, event) end
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_LOGOUT")
events:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_LOGIN" then
        CE.Apply()
        CE.RestoreHistory()
    elseif event == "PLAYER_LOGOUT" then
        CE.SaveHistory()
    else
        CE.OnChatEvent(event, ...)
    end
end)

SLASH_FOREVERUICOPY1 = "/fuicopy"
SlashCmdList.FOREVERUICOPY = function() CE.OpenCopy() end

-- /fuichat (Chat.lua) adds these lines: what the client offers and what the extras did.
function CE.Report()
    local print = ui.Print
    local yes = function(v) return v and "yes" or "no" end
    local wrapped, lines = 0, 0
    for frame in pairs(originals) do
        wrapped = wrapped + 1
        lines = lines + #entries(frame)
    end
    local cached = 0
    for _ in pairs(classByName) do cached = cached + 1 end
    print(("extras=%s | CopyToClipboard=%s FlashWindow=%s IsWindowFocused=%s | tab menu=%s tellTarget=%s tempWindows=%s")
        :format(yes(master()), yes(CE.CanCopyToClipboard()), yes(CE.CanFlash()), yes(type(IsWindowFocused) == "function"),
        yes(FCFOptionsDropDown_Initialize), yes(ChatEdit_SetLastTellTarget), yes(FCF_OpenTemporaryWindow)))
    print(("windows=%d lines=%d classes=%d | showTimestamps=%s saved=%s | arrows=%s | last copy=%s"):format(wrapped, lines,
        cached, tostring(GetCVar and GetCVar("showTimestamps")), tostring(settings().chatTimeStock), tostring(arrowsTaken),
        tostring(lastCopy)))
    local art, px = artFor(DEFAULT_CHAT_FRAME, chatSmileySize(DEFAULT_CHAT_FRAME))
    print(("smileys: chat=%s (%.0f px on screen, %s file) bubbles=%d | gxResolution=%s"):format(
        tostring(chatSmileySize(DEFAULT_CHAT_FRAME)), px, art == "" and "64" or "32", smileySize(),
        tostring(GetCVar and GetCVar("gxResolution"))))
    print(("last sound=%s | last flash=%s | in combat=%s"):format(
        lastPlayed and ("%s %s, %.0f s ago"):format(lastPlayed.kind, lastPlayed.sound, GetTime() - lastPlayed.at) or "-",
        lastFlash and ("%.0f s ago"):format(GetTime() - lastFlash) or "-", yes(inCombat())))
end
