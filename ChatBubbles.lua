local _, ui = ...
local L = ui.L

-- Chat bubbles above ForeverUI nameplates (2026-11-28).
-- With the ForeverUI nameplates on, the client's bubbles above players go missing (the addon sets no bubble CVar
-- and skips bubble frames in AddPlate, so the cause is in the client; /fuibubble lists what the client has).
-- This module draws its own bubble above the speaker's plate (every chat a player or NPC speaks in: say, yell, party,
-- raid and raid warning, battleground, guild and officer, whispers to you, every numbered channel) and restyles
-- the client bubbles that are still drawn (speakers without a plate) in the same look. A client bubble with the
-- same text as one of ours is muted, so a message is never shown twice.
--
-- Your own character has no plate (2026-12-02): its bubble is the same ForeverUI bubble (look, animation, reading
-- time, wrap, channel style), hung on the client's bubble for that message — the client puts that one above your
-- head — and the client's bubble is muted while it shows our text. Only messages the client bubbles get one
-- (say, yell, party as the CVars allow): an own message waits SELF_WAIT s for its client bubble (`pending`). When the
-- client hides its bubble earlier than our reading time, ours leaves from the last spot (a pin, OUTRO s). A fixed
-- point over the screen centre was not used: it was tried for own emotes and removed on 2026-11-28.
--
-- Look: WoW-style bronze frame with a dark stone panel (Art/Bubbles, generated 2026-11-28 and converted by
-- Art/Bubbles/convert_bubbles.py; variant 2 of 3): a 9-slice frame (corner CORNER px on screen), a gem on top whose
-- crystal takes the channel colour (the bezel stays bronze), a tail under the frame and a soft glow in the channel
-- colour.
--
-- Attention design:
--  * the message is the only content: the speaker's name is already on the plate right under the bubble;
--  * the channel is a pre-attentive colour cue (gem and glow), the body text stays light on dark for contrast;
--  * motion only at onset and exit, no idle animation (2026-12-02): the bubble inflates out of its tail with a
--    small overshoot (POP_FROM → ~1.04 → 1, easeOutBack), fades in faster than it grows and rises RISE px (INTRO s);
--    a new message from the same speaker gives a short bump (BUMP, BUMP_TIME) instead of a new pop; at the end it
--    floats up LIFT px, shrinks to OUT_SCALE and fades (OUTRO s). A yell flashes its glow once (FLASH_TIME) and is
--    two points larger;
--  * the time on screen follows reading speed (READ_SPEED letters per second, MIN_TIME..MAX_TIME);
--  * one bubble per speaker (a new message replaces the old one), at most MAX_BUBBLES on screen (oldest go first);
--  * distance: the bubble lives on WorldFrame and takes the plate's scale, not its fade.
-- Persuasive design (tailoring, salience by relevance): a message with your name gets a bright gold glow and the top
-- layer, the same layer as your target's bubble; party and raid speech keep their group colour.
--
-- The only setting is bubblesEnabled (checkbox on the Skins page, Options/Skins.lua); everything else is fixed here.
-- Keys of the removed "Chat bubbles" page are wiped on load (REMOVED_KEYS).
-- API: ui.ChatBubbles { Apply, Show(name, guid, text, kind), Preview, Tick(now), ScanNatives, Active, BubbleFor,
-- AnchorRegion, Natives, Log, Duration, Prepare, Pending, IsSelf, KINDS, STYLES, LOOK }.

local CB = {}
ui.ChatBubbles = CB

local CreateFrame, GetTime, UnitName = CreateFrame, GetTime, UnitName
local pairs, ipairs, select, type, tostring = pairs, ipairs, select, type, tostring
local ceil, floor, max, min = math.ceil, math.floor, math.max, math.min

local FONT = STANDARD_TEXT_FONT or [[Fonts\FRIZQT__.TTF]]
local FONT_SIZE, MAX_WIDTH, BACK_ALPHA = 12, 220, 0.92
local READ_SPEED, MIN_TIME, MAX_TIME = 15, 3.5, 14
local MAX_BUBBLES = 6
local INTRO, OUTRO, RISE = 0.32, 0.45, 8
-- Pop: start scale, share of INTRO the fade-in takes, overshoot strength (easeOutBack, 1.70158 ≈ 4% over the top).
local POP_FROM, FADE_SHARE, OVERSHOOT = 0.6, 0.4, 1.70158
-- Replacement bump and exit.
local BUMP, BUMP_TIME, LIFT, OUT_SCALE = 0.06, 0.22, 6, 0.9
local GAP = 2
local SCAN_WINDOW, SCAN_STEP, LOST_STEP = 20, 0.1, 0.25
local LOG_SIZE = 8
-- Own messages: how long to wait for the client's bubble with the same text.
local SELF_WAIT = 1

-- Bronze, dark stone. u/v: corner share of the frame file (128 source px of the cropped frame), inset: inner edge of
-- the bronze border on screen, glow: how far the glow starts outside the frame, tail: tail height below the frame.
local ART = [[Interface\AddOns\ForeverUI\Art\Bubbles\]]
-- Inline |T...|t inside a WorldFrame FontString ignores Frame:SetAlpha(), does not expand line height, and in
-- 3.3.5a corrupts ChatFrame1's inline-texture rendering while the bubble animates. Every |T...|t (smileys and raid
-- target icons) is therefore split out into pooled plain FontString segments + real Texture overlays on b.body.
local INLINE_TEX = "|T([^:|]+):(%d+)[^|]*|t"
local LINE_GAP = 2
local LOOK = { index = 2, u = 0.1252, v = 0.2510, inset = 8, glow = 10.5, tail = 10 }
CB.LOOK = LOOK
local CORNER, GLOW_CORNER, GLOW_U, GLOW_V = 18, 24, 0.09375, 0.1875
local TAIL_SIZE, GEM_SIZE = 20, 14
-- Glow strength: every bubble gets a faint aura in its channel colour, a message with your name a bright one.
local GLOW_BASE, GLOW_MENTION, GLOW_FLASH, FLASH_TIME = 0.22, 0.65, 0.8, 0.35

local REMOVED_KEYS = { "bubblesLook", "bubblesGroup", "bubblesNPC", "bubblesMention", "bubblesSkinNative",
    "bubblesFontSize", "bubblesMaxWidth", "bubblesAlpha", "bubblesReadSpeed", "bubblesMax" }
CB.REMOVED_KEYS = REMOVED_KEYS

local KINDS = {
    CHAT_MSG_SAY = "say", CHAT_MSG_YELL = "yell",
    CHAT_MSG_PARTY = "party", CHAT_MSG_PARTY_LEADER = "party",
    CHAT_MSG_RAID = "raid", CHAT_MSG_RAID_LEADER = "raid",
    CHAT_MSG_MONSTER_SAY = "npc", CHAT_MSG_MONSTER_YELL = "npcYell",
    CHAT_MSG_RAID_WARNING = "warning",
    CHAT_MSG_BATTLEGROUND = "bg", CHAT_MSG_BATTLEGROUND_LEADER = "bg",
    CHAT_MSG_GUILD = "guild", CHAT_MSG_OFFICER = "officer",
    CHAT_MSG_WHISPER = "whisper",
    -- Every numbered channel: general, trade, "Looking for group", local defence, own channels.
    CHAT_MSG_CHANNEL = "channel",
}
CB.KINDS = KINDS

-- The last channel message seen (zone channel ID, name, channel string), for /fuibubble.
local lastChannel

-- CHAT_MSG_CHANNEL arguments after text and sender: language, channelString, target, flags, zoneChannelID,
-- channelIndex, channelBaseName.
local function noteChannel(...)
    local _, channelString, _, _, zoneID, _, baseName = ...
    lastChannel = ("%s/%s/%s"):format(tostring(zoneID), tostring(baseName), tostring(channelString))
end

-- accent: gem and glow; text: body colour; size: added to FONT_SIZE; loud: one glow flash.
local STYLES = {
    say = { accent = { 1, 0.84, 0.52 }, text = { 0.97, 0.95, 0.9 }, size = 0 },
    yell = { accent = { 1, 0.3, 0.22 }, text = { 1, 0.88, 0.84 }, size = 2, loud = true },
    party = { accent = { 0.46, 0.68, 1 }, text = { 0.92, 0.95, 1 }, size = 0 },
    warning = { accent = { 1, 0.28, 0.05 }, text = { 1, 0.9, 0.8 }, size = 2, loud = true },
    bg = { accent = { 1, 0.5, 0.1 }, text = { 1, 0.94, 0.86 }, size = 0 },
    guild = { accent = { 0.3, 1, 0.3 }, text = { 0.9, 1, 0.9 }, size = 0 },
    officer = { accent = { 0.2, 0.72, 0.2 }, text = { 0.88, 0.98, 0.88 }, size = 0 },
    whisper = { accent = { 1, 0.5, 1 }, text = { 1, 0.92, 1 }, size = 0 },
    channel = { accent = { 1, 0.62, 0.62 }, text = { 1, 0.94, 0.92 }, size = 0 },
    raid = { accent = { 1, 0.56, 0.16 }, text = { 1, 0.95, 0.88 }, size = 0 },
    npc = { accent = { 0.78, 0.72, 0.6 }, text = { 0.93, 0.9, 0.84 }, size = 0 },
    npcYell = { accent = { 1, 0.42, 0.28 }, text = { 1, 0.9, 0.86 }, size = 2, loud = true },
}
CB.STYLES = STYLES
local MENTION = { 1, 0.82, 0.22 }

local function enabled()
    local db = ui.Settings and ui.Settings()
    return not (db and db.bubblesEnabled == false)
end

-- Own bubbles need the ForeverUI plates (wfn.active is set when their scanner starts).
local function platesActive()
    local wfn = ui.wfn
    return wfn and wfn.active and wfn.FindCombatTextAnchor and true or false
end

local function shortName(name)
    if type(name) ~= "string" then return nil end
    return name:match("^[^%-]+") or name
end

-- Raid target tags ({rt1}, {star}, {звезда}) become icons, as the chat frame does it.
local function prepare(text)
    if type(text) ~= "string" then return "" end
    if ICON_TAG_LIST and ICON_LIST then
        text = text:gsub("%b{}", function(tag)
            local index = ICON_TAG_LIST[tag:sub(2, -2):lower()]
            local icon = index and ICON_LIST[index]
            if icon then return icon .. "0|t" end
        end)
    end
    -- Smileys of the chat window (ChatExtras.lua, its own switch), at the bubble font height.
    if ui.ChatExtras and ui.ChatExtras.BubbleText then text = ui.ChatExtras.BubbleText(text) end
    -- Links keep their colour code but lose the hyperlink wrapper (2026-12-02): nothing in a bubble is clickable,
    -- and a plain font string then never has to parse |H…|h.
    text = text:gsub("|H.-|h(.-)|h", "%1")
    return text
end
CB.Prepare = prepare

-- Letters a reader sees: links and colour codes do not count, a UTF-8 letter counts once.
local function letters(text)
    local plain = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h", ""):gsub("|h", "")
        :gsub("|T.-|t", "x")
    local count = 0
    for _ in plain:gmatch("[^\128-\191]") do count = count + 1 end
    return count
end

local function duration(text)
    return max(MIN_TIME, min(MAX_TIME, 1.5 + letters(text) / READ_SPEED))
end
CB.Duration = duration

local function mentions(text)
    local me = UnitName and UnitName("player")
    return type(me) == "string" and me ~= "" and type(text) == "string" and text:find(me, 1, true) ~= nil
end

-- The speaker is your own character: by GUID when both are known, otherwise by name.
local function isSelf(name, guid)
    local mine = UnitGUID and UnitGUID("player")
    if guid and mine and mine ~= "" then return guid == mine end
    local me = UnitName and UnitName("player")
    return type(me) == "string" and me ~= "" and shortName(name) == me
end
CB.IsSelf = isSelf

---------------------------------------------------------------------------------------------------
-- Bronze chrome: 9-slice frame, glow, tail and gem, shared by own and client bubbles
---------------------------------------------------------------------------------------------------
local function makeSlices(owner, layer, sub, file)
    local slices = {}
    for i = 1, 9 do
        slices[i] = owner:CreateTexture(nil, layer, nil, sub)
        slices[i]:SetTexture(file)
    end
    return slices
end

-- Corners keep `corner` px, edges and centre stretch. Anchored to `box`, pushed out by `outset`.
local function placeSlices(s, box, corner, outset, u, v)
    local cu, cv = { 0, u, 1 - u, 1 }, { 0, v, 1 - v, 1 }
    for row = 1, 3 do
        for col = 1, 3 do
            s[(row - 1) * 3 + col]:SetTexCoord(cu[col], cu[col + 1], cv[row], cv[row + 1])
        end
    end
    local tl, tr, bl, br = s[1], s[3], s[7], s[9]
    for _, t in ipairs({ tl, tr, bl, br }) do
        t:SetWidth(corner)
        t:SetHeight(corner)
    end
    tl:SetPoint("TOPLEFT", box, "TOPLEFT", -outset, outset)
    tr:SetPoint("TOPRIGHT", box, "TOPRIGHT", outset, outset)
    bl:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", -outset, -outset)
    br:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", outset, -outset)
    s[2]:SetPoint("TOPLEFT", tl, "TOPRIGHT"); s[2]:SetPoint("BOTTOMRIGHT", tr, "BOTTOMLEFT")
    s[4]:SetPoint("TOPLEFT", tl, "BOTTOMLEFT"); s[4]:SetPoint("BOTTOMRIGHT", bl, "TOPRIGHT")
    s[5]:SetPoint("TOPLEFT", tl, "BOTTOMRIGHT"); s[5]:SetPoint("BOTTOMRIGHT", br, "TOPLEFT")
    s[6]:SetPoint("TOPLEFT", tr, "BOTTOMLEFT"); s[6]:SetPoint("BOTTOMRIGHT", br, "TOPRIGHT")
    s[8]:SetPoint("TOPLEFT", bl, "TOPRIGHT"); s[8]:SetPoint("BOTTOMRIGHT", br, "BOTTOMLEFT")
end

-- owner: the frame the bubble box is (textures live on it); glowOwner: a lower frame for the glow, or owner.
-- Layers on one frame: glow (BACKGROUND -8) under the tail (-7) under the frame (0); gem on ARTWORK above.
local function makeChrome(owner, glowOwner)
    local n = LOOK.index
    local c = { owner = owner, own = {}, all = {} }
    c.frame = makeSlices(owner, "BACKGROUND", 0, ART .. "Bubble-Frame" .. n)
    placeSlices(c.frame, owner, CORNER, 0, LOOK.u, LOOK.v)
    c.glow = makeSlices(glowOwner or owner, "BACKGROUND", -8, ART .. "Bubble-Glow" .. n)
    placeSlices(c.glow, owner, GLOW_CORNER, LOOK.glow, GLOW_U, GLOW_V)
    c.tail = owner:CreateTexture(nil, "BACKGROUND", nil, -7)
    c.tail:SetTexture(ART .. "Bubble-Tail" .. n)
    c.tail:SetWidth(TAIL_SIZE)
    c.tail:SetHeight(TAIL_SIZE)
    -- The tail's open top hides under the bottom border.
    c.tail:SetPoint("TOP", owner, "BOTTOM", 0, LOOK.inset)
    c.crystal = owner:CreateTexture(nil, "ARTWORK", nil, 1)
    c.crystal:SetTexture(ART .. "Bubble-Crystal" .. n)
    c.bezel = owner:CreateTexture(nil, "ARTWORK", nil, 2)
    c.bezel:SetTexture(ART .. "Bubble-Gem" .. n)
    for _, t in ipairs({ c.crystal, c.bezel }) do
        t:SetWidth(GEM_SIZE)
        t:SetHeight(GEM_SIZE)
        t:SetPoint("CENTER", owner, "TOP", 0, -LOOK.inset / 2)
    end
    for _, t in ipairs(c.frame) do c.all[#c.all + 1] = t end
    for _, t in ipairs(c.glow) do c.all[#c.all + 1] = t end
    c.all[#c.all + 1] = c.tail
    c.all[#c.all + 1] = c.crystal
    c.all[#c.all + 1] = c.bezel
    for _, t in ipairs(c.all) do c.own[t] = true end
    c.shown = true
    return c
end

local function showChrome(c, on)
    if c.shown == on then return end
    c.shown = on
    for _, t in ipairs(c.all) do
        if on then t:Show() else t:Hide() end
    end
end

local function glowChrome(c, glow)
    local a = c.accent or STYLES.say.accent
    for _, t in ipairs(c.glow) do t:SetVertexColor(a[1], a[2], a[3], glow) end
end

local function paintChrome(c, accent, glow)
    for _, t in ipairs(c.frame) do t:SetVertexColor(1, 1, 1, BACK_ALPHA) end
    c.tail:SetVertexColor(1, 1, 1, BACK_ALPHA)
    c.bezel:SetVertexColor(1, 1, 1, 1)
    c.crystal:SetVertexColor(accent[1], accent[2], accent[3], 1)
    c.accent = accent
    glowChrome(c, glow)
end

---------------------------------------------------------------------------------------------------
-- Own bubbles
---------------------------------------------------------------------------------------------------
local bubbles, pool = {}, {}   -- bubbles[speaker key] = frame
local log = {}
-- Client bubbles (below); the own bubble hangs on one of them.
local natives, checked = {}, {}
local discover, nativeText
-- Own message waiting for its client bubble: { key, name, guid, text, kind, since, entry }.
local pending
local driver = CreateFrame("Frame")
local scanUntil, nextScan = 0, 0
-- Arrival order: several messages can come in one frame (same GetTime), the cap must still drop the oldest.
local sequence = 0

local function remember(entry)
    table.insert(log, 1, entry)
    log[LOG_SIZE + 1] = nil
end

-- Frames: b (the box) → halo (glow, under) and body (frame, gem, tail, text).
local function newBubble()
    local b = CreateFrame("Frame", nil, UIParent)
    b:Hide()
    b:EnableMouse(false)
    local halo = CreateFrame("Frame", nil, b)
    halo:SetAllPoints(b)
    halo:EnableMouse(false)
    b.halo = halo
    local body = CreateFrame("Frame", nil, b)
    body:SetAllPoints(b)
    body:EnableMouse(false)
    b.body = body
    b.chrome = makeChrome(body, halo)
    local text = body:CreateFontString(nil, "OVERLAY")
    text:SetFont(FONT, FONT_SIZE, "")
    text:SetJustifyH("CENTER")
    text:SetJustifyV("TOP")
    text:SetShadowColor(0, 0, 0, 0.9)
    text:SetShadowOffset(1, -1)
    b.text = text
    b.smileys = {}
    b.segs = {}
    return b
end

local function hideSmileys(b, from)
    if not b.smileys then return end
    for i = from or 1, #b.smileys do b.smileys[i]:Hide() end
end

local function hideSegs(b, from)
    if not b.segs then return end
    for i = from or 1, #b.segs do b.segs[i]:Hide() end
end

local function setGlow(b, a)
    glowChrome(b.chrome, a)
    b.glowNow = a
end

local function paint(b)
    local style = STYLES[b.kind] or STYLES.say
    b.haloAlpha = b.mention and GLOW_MENTION or GLOW_BASE
    paintChrome(b.chrome, b.mention and MENTION or style.accent, b.haloAlpha)
    b.text:SetTextColor(style.text[1], style.text[2], style.text[3])
    b.glowNow = b.haloAlpha
end

-- Word wrap done here, not by the client (2026-12-02). The box used to be sized by an estimate (natural width /
-- MAX_WIDTH lines) while the client wrapped by words, which often gives one line more; and the client renders the
-- font at the bubble's on-screen size (plate scale, pop animation), where a line can come out a little wider and
-- wrap again. Either way the last line sat on the bottom border. Now the lines are measured and joined with "\n",
-- the font string is far wider than any line (the client never wraps) and centres each line, and the box height
-- is lines × line height.
local function measure(fs, s)
    fs:SetText(s)
    return fs:GetStringWidth() or 0
end

-- Words: spaces inside a link ([Большой меч]) do not split it.
local function words(text)
    local function keep(span) return (span:gsub(" ", "\001")) end
    -- A coloured item name ("|cff..[Топор Тьмы]|r", the link wrapper is gone after prepare) is not split either:
    -- a line break inside the colour code would lose the colour on the next line.
    local protected = text:gsub("|H.-|h.-|h", keep):gsub("|c%x%x%x%x%x%x%x%x.-|r", keep)
    local list = {}
    for word in protected:gmatch("%S+") do list[#list + 1] = (word:gsub("\001", " ")) end
    return list
end

-- A word wider than the bubble (no escape codes in it) is cut by letters.
local function cutWord(fs, word, limit, out)
    local piece = ""
    for ch in word:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        if piece ~= "" and measure(fs, piece .. ch) > limit then
            out[#out + 1] = piece
            piece = ch
        else
            piece = piece .. ch
        end
    end
    return piece
end

-- Returns the lines (greedy, by words) and the widest line's width.
local function wrap(fs, text, limit)
    local lines, widest = {}, 0
    local line
    for _, word in ipairs(words(text)) do
        if line and measure(fs, line .. " " .. word) <= limit then
            line = line .. " " .. word
        else
            if line then lines[#lines + 1] = line end
            line = word
            if not word:find("|", 1, true) and measure(fs, word) > limit then line = cutWord(fs, word, limit, lines) end
        end
    end
    lines[#lines + 1] = line or ""
    for _, l in ipairs(lines) do widest = max(widest, measure(fs, l)) end
    return lines, widest
end
CB.Wrap = wrap

local function tokenizeIcons(display, fontSize)
    local tokens, pos, pendingSpace = {}, 1, false
    local function pushPlain(chunk)
        if chunk == "" then return end
        local function keep(span) return (span:gsub(" ", "\001")) end
        local protected = chunk:gsub("|H.-|h.-|h", keep):gsub("|c%x%x%x%x%x%x%x%x.-|r", keep)
        for ws, tok in protected:gmatch("(%s*)(%S+)") do
            tokens[#tokens + 1] = { kind = "text", text = (tok:gsub("\001", " ")), gap = (ws ~= "" or pendingSpace) }
            pendingSpace = false
        end
        if chunk:find("%s$") then pendingSpace = true end
    end
    while true do
        local s, e, path, rawSize = display:find(INLINE_TEX, pos)
        if not s then
            pushPlain(display:sub(pos))
            break
        end
        if s > pos then pushPlain(display:sub(pos, s - 1)) end
        local sz = tonumber(rawSize) or 0
        tokens[#tokens + 1] = { kind = "icon", path = path, px = sz > 0 and sz or fontSize, gap = pendingSpace }
        pendingSpace = false
        pos = e + 1
    end
    return tokens
end

local function wrapRuns(fs, tokens, limit, lineHeight, spaceW)
    local rows = {}
    local row = { items = {}, w = 0, h = lineHeight }
    local function flush()
        if #row.items > 0 then
            rows[#rows + 1] = row
            row = { items = {}, w = 0, h = lineHeight }
        end
    end
    for _, tok in ipairs(tokens) do
        if tok.kind == "text" and not tok.text:find("|", 1, true) and measure(fs, tok.text) > limit then
            flush()
            local pieces = {}
            local rem = cutWord(fs, tok.text, limit, pieces)
            for _, piece in ipairs(pieces) do
                local pw = measure(fs, piece)
                rows[#rows + 1] = { items = { { kind = "text", text = piece, w = pw, gap = 0 } }, w = pw, h = lineHeight }
            end
            tok = { kind = "text", text = rem, gap = false }
        end
        local prev = row.items[#row.items]
        if tok.kind == "text" and prev and prev.kind == "text" then
            local candidate = prev.text .. (tok.gap and " " or "") .. tok.text
            local candW = measure(fs, candidate)
            if row.w - prev.w + candW <= limit then
                prev.text = candidate
                row.w = row.w - prev.w + candW
                prev.w = candW
            else
                flush()
                local tw = measure(fs, tok.text)
                row.items[1] = { kind = "text", text = tok.text, w = tw, gap = 0 }
                row.w = tw
            end
        else
            local tw = tok.kind == "icon" and tok.px or measure(fs, tok.text)
            local gw = (#row.items > 0 and tok.gap) and spaceW or 0
            if #row.items > 0 and row.w + gw + tw > limit then
                flush()
                gw = 0
            end
            row.items[#row.items + 1] = { kind = tok.kind, text = tok.text, path = tok.path, px = tok.px, w = tw, gap = gw }
            row.w = row.w + gw + tw
            if tok.kind == "icon" then row.h = max(row.h, tok.px) end
        end
    end
    flush()
    return rows
end

-- Fits the box to the text: short messages get a tight box, long ones wrap at MAX_WIDTH. The text stays inside the
-- bronze border, and the box never shrinks below two corners (and the gem) per side.
local function layout(b)
    local style = STYLES[b.kind] or STYLES.say
    local size = FONT_SIZE + style.size
    local padX, padY = LOOK.inset + 5, LOOK.inset + 3
    local text = b.text
    text:SetFont(FONT, size, "")
    text:SetWidth(MAX_WIDTH * 3)
    text:SetJustifyH("CENTER")
    if text.SetSpacing then text:SetSpacing(0) end
    text:SetText("Йy")
    local lineHeight = max(text:GetStringHeight() or 0, size * 1.2)
    if not b.display:find(INLINE_TEX) then
        hideSmileys(b)
        hideSegs(b)
        text:Show()
        local lines, widest = wrap(text, b.display, MAX_WIDTH)
        text:SetText(table.concat(lines, "\n"))
        b.lines = #lines
        -- No explicit height on the font string: a height a pixel too small makes the client drop the last line.
        local height = ceil(max(#lines * lineHeight, text:GetStringHeight() or 0))
        local boxWidth = max(ceil(widest) + 2 * padX, 2 * CORNER + GEM_SIZE)
        local boxHeight = max(height + 2 * padY, 2 * CORNER)
        b:SetWidth(boxWidth)
        b:SetHeight(boxHeight)
        text:ClearAllPoints()
        text:SetPoint("TOP", b.body, "TOP", 0, -floor((boxHeight - height) / 2))
        return
    end
    local spaceW = max(2, measure(text, "a a") - measure(text, "aa"))
    local rows = wrapRuns(text, tokenizeIcons(b.display, size), MAX_WIDTH, lineHeight, spaceW)
    local widest, contentHeight = 0, max(0, #rows - 1) * LINE_GAP
    for _, r in ipairs(rows) do
        widest = max(widest, r.w)
        contentHeight = contentHeight + r.h
    end
    local boxWidth = max(ceil(widest) + 2 * padX, 2 * CORNER + GEM_SIZE)
    local boxHeight = max(ceil(contentHeight) + 2 * padY, 2 * CORNER)
    b:SetWidth(boxWidth)
    b:SetHeight(boxHeight)
    b.lines = #rows
    text:SetText("")
    text:Hide()
    local segIdx, texIdx = 0, 0
    local y = floor((boxHeight - contentHeight) / 2)
    for _, r in ipairs(rows) do
        local x, rowCenterY = -r.w / 2, -(y + r.h / 2)
        for _, item in ipairs(r.items) do
            x = x + item.gap
            if item.kind == "text" then
                segIdx = segIdx + 1
                local seg = b.segs[segIdx]
                if not seg then
                    seg = b.body:CreateFontString(nil, "OVERLAY")
                    seg:SetJustifyH("LEFT")
                    seg:SetJustifyV("MIDDLE")
                    seg:SetShadowColor(0, 0, 0, 0.9)
                    seg:SetShadowOffset(1, -1)
                    b.segs[segIdx] = seg
                end
                seg:SetFont(FONT, size, "")
                seg:SetTextColor(style.text[1], style.text[2], style.text[3])
                seg:SetText(item.text)
                seg:ClearAllPoints()
                seg:SetPoint("LEFT", b.body, "TOP", x, rowCenterY)
                seg:Show()
                x = x + item.w
            else
                texIdx = texIdx + 1
                local tex = b.smileys[texIdx]
                if not tex then
                    tex = b.body:CreateTexture(nil, "OVERLAY")
                    b.smileys[texIdx] = tex
                end
                tex:SetTexture(item.path)
                tex:SetWidth(item.px)
                tex:SetHeight(item.px)
                tex:ClearAllPoints()
                tex:SetPoint("CENTER", b.body, "TOP", x + item.px / 2, rowCenterY)
                tex:Show()
                x = x + item.px
            end
        end
        y = y + r.h + LINE_GAP
    end
    hideSegs(b, segIdx + 1)
    hideSmileys(b, texIdx + 1)
end

local function anchorRegion(view)
    local row = view.auraRow
    if row then
        local i = 1
        while view[i] do
            if view[i]:IsShown() then return row end
            i = i + 1
        end
    end
    local name = view.name
    local db = ui.wfn and ui.wfn.db
    if name and name:IsShown() and (name:GetText() or "") ~= "" and not (db and db.namePlace == "undercast") then
        return name
    end
    return view
end

CB.AnchorRegion = anchorRegion

local function ownsView(b, view)
    if not view or not view.infoActive or not view:IsVisible() then return false end
    if b.guid and view.identityGUID then return view.identityGUID == b.guid end
    return view.identityName == b.name
end

local function findView(b)
    if not platesActive() then return nil end
    return ui.wfn.FindCombatTextAnchor(b.guid, b.name)
end

-- The bubble lives on WorldFrame, not on the plate: plates fade with distance, out of combat and behind other plates,
-- and a faded bubble is hard to read from afar. It follows the plate's scale and is hidden by Tick with the plate.
local function viewScale(view)
    local world = WorldFrame
    if not (view.GetEffectiveScale and world and world.GetEffectiveScale) then return 1 end
    local base = world:GetEffectiveScale()
    return base > 0 and view:GetEffectiveScale() / base or 1
end

-- Own bubble: the client's bubble scale while it is there, the last one after it is gone.
local function hostScale(b)
    if not b.self then return viewScale(b.view) end
    if b.native then b.pinScale = viewScale(b.native) end
    return b.pinScale or 1
end

local function setScale(b, intro)
    local scale = hostScale(b) * intro
    if b.scaleNow ~= scale then
        b.scaleNow = scale
        b:SetScale(scale)
    end
end

local function place(b, view, rise)
    if b.view ~= view then
        b.view = view
        b:SetParent(WorldFrame or UIParent)
        b.anchor = nil
    end
    local top = b.mention or view.priority == "target"
    local strata = top and "MEDIUM" or "LOW"
    if b.strata ~= strata then
        b.strata = strata
        b:SetFrameStrata(strata)
        b.halo:SetFrameStrata(strata)
        b.body:SetFrameStrata(strata)
    end
    local level = view:GetFrameLevel() + 20
    if b.level ~= level then
        b.level = level
        b:SetFrameLevel(level)
        b.halo:SetFrameLevel(level + 1)
        b.body:SetFrameLevel(level + 2)
    end
    local anchor = anchorRegion(view)
    if b.anchor ~= anchor or b.rise ~= rise then
        b.anchor, b.rise = anchor, rise
        b:ClearAllPoints()
        b:SetPoint("BOTTOM", anchor, "TOP", 0, LOOK.tail + GAP - rise)
    end
end

-- Own bubble: on the client's bubble (its BOTTOM is where the client put the bubble above your head; the bronze tail
-- hangs below it, as on a restyled client bubble), or on the pin where that bubble was last seen. Top layer, like
-- the target's bubble: your own words sit close to the screen centre, among the plates.
local function placeSelf(b, rise)
    local host = b.native or b.host
    if not host then return end
    if b.strata ~= "MEDIUM" then
        b.strata = "MEDIUM"
        b:SetFrameStrata("MEDIUM")
        b.halo:SetFrameStrata("MEDIUM")
        b.body:SetFrameStrata("MEDIUM")
    end
    local level = (host.GetFrameLevel and host:GetFrameLevel() or 1) + 20
    if b.level ~= level then
        b.level = level
        b:SetFrameLevel(level)
        b.halo:SetFrameLevel(level + 1)
        b.body:SetFrameLevel(level + 2)
    end
    if b.anchor ~= host or b.rise ~= rise then
        b.anchor, b.rise = host, rise
        b:ClearAllPoints()
        b:SetPoint("BOTTOM", host, host == b.pin and "CENTER" or "BOTTOM", 0, -rise)
    end
end

-- The client hid its bubble (or gave the frame to another speaker): ours leaves from a pin at the last spot, so it
-- neither follows a reused frame nor jumps; the pin is a 1 px frame, the bubble's own scale does not move it.
local function pinSelf(b, now)
    local f = b.native
    b.native, b.host = nil, f
    b.nativeLife = now - (b.attachedAt or now)
    b.expire = min(b.expire, now + OUTRO)
    local world = WorldFrame
    if not (f and f.GetCenter and f.GetBottom and f.GetEffectiveScale and world and world.GetEffectiveScale) then
        return
    end
    local x, y = f:GetCenter(), f:GetBottom()
    local base = world:GetEffectiveScale()
    if type(x) ~= "number" or type(y) ~= "number" or not base or base <= 0 then return end
    local s = f:GetEffectiveScale() / base
    if not b.pin then
        b.pin = CreateFrame("Frame", nil, world)
        b.pin:SetWidth(1)
        b.pin:SetHeight(1)
        b.pin:EnableMouse(false)
    end
    b.pin:SetParent(world)
    b.pin:ClearAllPoints()
    b.pin:SetPoint("CENTER", world, "BOTTOMLEFT", x * s, y * s)
    b.pin:SetFrameLevel(f.GetFrameLevel and f:GetFrameLevel() or 1)
    b.pin:Show()
    b.host = b.pin
end

local function release(key)
    local b = bubbles[key]
    if not b then return end
    bubbles[key] = nil
    hideSmileys(b)
    hideSegs(b)
    b.text:SetText("")
    b:Hide()
    b:ClearAllPoints()
    b:SetParent(UIParent)
    if b.pin then b.pin:Hide() end
    b.view, b.anchor, b.strata, b.level, b.rise, b.scaleNow = nil, nil, nil, nil, nil, nil
    b.self, b.native, b.host, b.nativeText, b.attachedAt, b.nativeLife, b.pinScale = nil, nil, nil, nil, nil, nil, nil
    pool[#pool + 1] = b
end

local function releaseAll()
    for key in pairs(bubbles) do release(key) end
    pending = nil
end

local function count()
    local n = 0
    for _ in pairs(bubbles) do n = n + 1 end
    return n
end

-- The oldest bubbles leave quickly when the cap is reached.
local function trim(now)
    local alive = {}
    for _, b in pairs(bubbles) do
        if b.expire > now + 0.2 then alive[#alive + 1] = b end
    end
    if #alive <= MAX_BUBBLES then return end
    table.sort(alive, function(a, c) return a.seq < c.seq end)
    for i = 1, #alive - MAX_BUBBLES do alive[i].expire = now + 0.2 end
end

local function wake()
    driver:SetScript("OnUpdate", function(_, elapsed) CB.Tick(GetTime(), elapsed) end)
end

-- The speaker's bubble with a new message: a new one pops, a shown one gets the bump. Text, colours and size.
local function fill(key, name, guid, text, kind, now, own)
    local b = bubbles[key]
    if not b then
        b = table.remove(pool) or newBubble()
        bubbles[key] = b
        b.born, b.bumpAt = now, nil
    elseif now - b.born > INTRO then
        -- A new message from the same speaker replaces the text with a short bump, without a new pop.
        b.bumpAt = now
    end
    sequence = sequence + 1
    b.seq = sequence
    b.key, b.name, b.guid, b.kind = key, name, guid, kind
    b.raw, b.display = text, prepare(text)
    -- Your own name in your own message is not a mention.
    b.self = own or nil
    b.mention = not own and mentions(text)
    b.expire = now + duration(b.display)
    b.lostAt, b.nextFind = nil, nil
    -- A yell flashes the glow from full strength, also when it replaces an older message of the same speaker.
    b.flashAt = STYLES[kind].loud and not b.mention and now or nil
    paint(b)
    layout(b)
    return b
end

local function finish(b, now)
    b:SetAlpha(0)
    b:Show()
    trim(now)
    wake()
    return b
end

-- Shows a bubble above the speaker's plate. Returns the bubble, or nil when the speaker has no visible plate.
function CB.Show(name, guid, text, kind, now)
    now = now or GetTime()
    name = shortName(name)
    if guid == "" then guid = nil end
    if not name or type(text) ~= "string" or text == "" then return nil end
    kind = STYLES[kind] and kind or "say"
    local view = findView({ name = name, guid = guid })
    if not view then return nil end
    local b = fill(guid or name, name, guid, text, kind, now)
    place(b, view, RISE)
    return finish(b, now)
end

---------------------------------------------------------------------------------------------------
-- Own bubble: hung on the client's bubble with the same text
---------------------------------------------------------------------------------------------------
-- Text for matching a client bubble: only letters and digits count (2026-12-02: a message with an item link found no
-- client bubble, so the user saw the client's one without the quality colour). Colour and link codes (also escaped
-- as "||"), raid icons ({звезда} here, a texture there), brackets, punctuation and spacing are dropped. Our bubble
-- shows the message itself, so a linked item keeps its quality colour there.
local function matchKey(text)
    if type(text) ~= "string" then return nil end
    local clean = text:gsub("||", "|"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h", ""):gsub("|h", "")
        :gsub("|T.-|t", ""):gsub("%b{}", "")
    local alnum = clean:gsub("[%p%s]", "")
    if alnum ~= "" then return alnum end
    return (clean:gsub("%s+", ""))
end
CB.MatchKey = matchKey

-- Same message: equal keys, or one cut short by the client (the shorter one at least MATCH_PREFIX bytes).
local MATCH_PREFIX = 12
local function sameMessage(want, have)
    if not want or not have or have == "" then return false end
    if want == have then return true end
    local short, long = want, have
    if #short > #long then short, long = long, short end
    return #short >= MATCH_PREFIX and long:sub(1, #short) == short
end

-- For /fuibubble: codes printed as text.
local function escaped(text, limit)
    if type(text) ~= "string" then return tostring(text) end
    return (text:sub(1, limit or 60):gsub("|", "||"))
end

-- Quiets a client bubble, or brings it back. Frame alpha alone was not enough (2026-12-02: the user saw their
-- message twice with a client bubble muted that way; most likely the client sets the bubble's alpha itself), so the
-- text and the bronze chrome on it are hidden as regions too, and holdMuted() puts it all back every frame.
local function setMuted(frame, n, on)
    n.muted = on or nil
    frame:SetAlpha(on and 0 or 1)
    nativeText(frame, n)
    if n.text then
        if n.text.SetAlpha then n.text:SetAlpha(on and 0 or 1) end
        if on then n.text:Hide() else n.text:Show() end
    end
    if n.chrome then showChrome(n.chrome, not on and n.skinned and true or false) end
end

local function muteNative(frame, n, text)
    n.claim = text
    if not n.muted then setMuted(frame, n, true) end
end

-- Every frame while the driver runs: a muted client bubble whose alpha came back is quietened again (counted for
-- /fuibubble: `resets`).
local function holdMuted()
    for frame, n in pairs(natives) do
        if n.muted then
            local back = (frame:GetAlpha() or 0) > 0.01
                or (n.text and ((n.text.GetAlpha and (n.text:GetAlpha() or 0) > 0.01)
                    or (n.text.IsShown and n.text:IsShown())))
            if back then
                n.resets = (n.resets or 0) + 1
                setMuted(frame, n, true)
            end
        end
    end
end

-- A shown client bubble with the pending text (one not claimed by an older own message first).
local function findNative(p)
    discover()
    local want = matchKey(p.text)
    local found, foundN
    for frame, n in pairs(natives) do
        if frame:IsShown() and sameMessage(want, matchKey(nativeText(frame, n))) then
            if not n.claim then return frame, n end
            found, foundN = found or frame, foundN or n
        end
    end
    return found, foundN
end

-- The pending own message got its client bubble: our bubble takes the text and hangs on it, the client's goes quiet.
local function attachSelf(p, frame, n, now)
    local b = fill(p.key, p.name, p.guid, p.text, p.kind, now, true)
    b.native, b.host, b.attachedAt, b.nativeLife = frame, frame, now, nil
    b.nativeText = nativeText(frame, n)
    if b.pin then b.pin:Hide() end
    b:SetParent(WorldFrame or UIParent)
    b.view = nil
    muteNative(frame, n, b.nativeText)
    -- Skin it now too: the client's own art must be gone even if the client brings its alpha back.
    if CB.ScanNatives then CB.ScanNatives() end
    placeSelf(b, RISE)
    if p.entry then p.entry.path, p.entry.bubble = "client", true end
    pending = nil
    return finish(b, now)
end

-- An own message: the bubble appears as soon as the client draws its bubble for it (often in the same frame).
local function queueSelf(name, guid, text, kind, now, entry)
    if type(text) ~= "string" or text == "" then return nil end
    name = shortName(name)
    pending = { key = guid or name, name = name, guid = guid, text = text, kind = STYLES[kind] and kind or "say",
        since = now, entry = entry }
    if entry then entry.path = "waiting" end
    wake()
    local frame, n = findNative(pending)
    if frame then return attachSelf(pending, frame, n, now) end
    return nil
end

function CB.Pending() return pending end

local function tickPending(now)
    if not pending then return false end
    local frame, n = findNative(pending)
    if frame then
        attachSelf(pending, frame, n, now)
    elseif now - pending.since > SELF_WAIT then
        local entry = pending.entry
        if entry then
            -- What the client's bubbles said instead, for /fuibubble.
            entry.path, entry.want, entry.seen = "none", escaped(pending.text), {}
            for f, n in pairs(natives) do
                if f:IsShown() and #entry.seen < 3 then entry.seen[#entry.seen + 1] = escaped(nativeText(f, n)) end
            end
        end
        pending = nil
        return false
    end
    return true
end

-- easeOutBack: passes 1 a little and settles back (the "inflate" of the pop).
local function overshoot(p)
    local q = p - 1
    return 1 + (OVERSHOOT + 1) * q * q * q + OVERSHOOT * q * q
end

local function animate(b, now)
    local progress = min(1, max(0, (now - b.born) / INTRO))
    local eased = 1 - (1 - progress) ^ 3
    local fade = min(1, progress / FADE_SHARE)
    local left = b.expire - now
    local out = left < OUTRO and max(0, left / OUTRO) or 1
    local away = 1 - out * out * (3 - 2 * out)   -- smoothstep: 0 while shown, 1 when gone
    local scale = progress < 1 and POP_FROM + (1 - POP_FROM) * overshoot(progress) or 1
    if b.bumpAt then
        local t = (now - b.bumpAt) / BUMP_TIME
        if t >= 1 or t < 0 then
            b.bumpAt = nil
        else
            scale = scale * (1 + BUMP * math.sin(math.pi * t))
        end
    end
    b:SetAlpha(fade * (1 - away))
    -- The box hangs by its bottom edge, so the scale grows it out of the tail above the plate.
    setScale(b, scale * (1 - (1 - OUT_SCALE) * away))
    -- Auras can appear later (the speaker becomes the target): place() only re-anchors on a change.
    if b.self then
        placeSelf(b, (1 - eased) * RISE - away * LIFT)
    else
        place(b, b.view, (1 - eased) * RISE - away * LIFT)
    end
    if b.flashAt then
        local flash = 1 - (now - b.flashAt) / FLASH_TIME
        if flash <= 0 then b.flashAt, flash = nil, 0 end
        setGlow(b, max(b.haloAlpha, GLOW_FLASH * flash))
    end
end

-- Own bubble: follows the client's bubble while it shows our text; when it goes, ours leaves from the pin.
local function tickSelf(b, now)
    local f = b.native
    if f then
        local n = natives[f]
        if not (n and f:IsShown() and nativeText(f, n) == b.nativeText) then pinSelf(b, now) end
    end
    if not b:IsShown() then b:Show() end
    animate(b, now)
end

function CB.Tick(now, elapsed)
    holdMuted()
    local busy = tickPending(now)
    for key, b in pairs(bubbles) do
        if now >= b.expire then
            release(key)
        elseif b.self then
            busy = true
            tickSelf(b, now)
        else
            busy = true
            if ownsView(b, b.view) then
                b.lostAt = nil
                if not b:IsShown() then b:Show() end
                animate(b, now)
            else
                -- The plate went away or the client gave its frame to another unit: wait for the speaker's plate.
                if b:IsShown() then b:Hide() end
                b.lostAt = b.lostAt or now
                if now >= (b.nextFind or 0) then
                    b.nextFind = now + LOST_STEP
                    local view = findView(b)
                    if view then
                        place(b, view, 0)
                        b:Show()
                        animate(b, now)
                    end
                end
            end
        end
    end
    if now < scanUntil then
        busy = true
        if now >= nextScan then
            nextScan = now + SCAN_STEP
            CB.ScanNatives()
        end
    end
    if not busy then driver:SetScript("OnUpdate", nil) end
end

---------------------------------------------------------------------------------------------------
-- Client bubbles: unnamed WorldFrame children with the ChatBubble-Background texture
---------------------------------------------------------------------------------------------------
local worldCount = -1

local function isBubble(frame)
    if frame.GetName and frame:GetName() then return false end
    if not frame.GetRegions then return false end
    for i = 1, select("#", frame:GetRegions()) do
        local region = select(i, frame:GetRegions())
        if region and region.GetObjectType and region:GetObjectType() == "Texture" then
            local path = region:GetTexture()
            if type(path) == "string" and path:lower():gsub("/", "\\"):find("chatbubble%-background") then
                return true
            end
        end
    end
    return false
end

function discover()
    local world = WorldFrame
    if not world or not world.GetNumChildren then return end
    local n = world:GetNumChildren()
    if n == worldCount then return end
    worldCount = n
    for i = 1, select("#", world:GetChildren()) do
        local frame = select(i, world:GetChildren())
        if frame and not checked[frame] then
            checked[frame] = true
            if isBubble(frame) then natives[frame] = { own = {} } end
        end
    end
end

function nativeText(frame, n)
    if not n.text then
        for i = 1, select("#", frame:GetRegions()) do
            local region = select(i, frame:GetRegions())
            if region and region.GetObjectType and region:GetObjectType() == "FontString" then
                n.text = region
                break
            end
        end
    end
    return n.text and n.text:GetText()
end

-- Hides the client's own art (remembered for unskin) and puts the bronze chrome on the bubble.
local function skin(frame, n)
    if n.skinned then return end
    n.saved = {}
    for i = 1, select("#", frame:GetRegions()) do
        local region = select(i, frame:GetRegions())
        if region and not n.own[region] and region.GetObjectType and region:GetObjectType() == "Texture" then
            n.saved[region] = region:GetTexture()
            region:SetTexture(nil)
        end
    end
    if n.chrome then
        showChrome(n.chrome, true)
    else
        n.chrome = makeChrome(frame)
        for t in pairs(n.chrome.own) do n.own[t] = true end
    end
    n.skinned, n.paintedText = true, nil
end

local function unskin(frame, n)
    if not n.skinned then return end
    showChrome(n.chrome, false)
    for region, path in pairs(n.saved) do region:SetTexture(path) end
    n.saved, n.skinned = nil, nil
end

local function paintNative(n, text)
    if n.paintedText == text then return end
    n.paintedText = text
    -- The client colours the text by chat type: that colour becomes the accent.
    local r, g, b = 1, 0.84, 0.52
    if n.text and n.text.GetTextColor then r, g, b = n.text:GetTextColor() end
    local mention = mentions(text)
    if mention then r, g, b = MENTION[1], MENTION[2], MENTION[3] end
    paintChrome(n.chrome, { r, g, b }, mention and GLOW_MENTION or GLOW_BASE)
end

local function ownText(text)
    if not text then return false end
    -- Only a bubble that is drawn counts: while ours waits for the speaker's plate, the client's one stays.
    for _, b in pairs(bubbles) do
        if b:IsShown() and (b.raw == text or b.display == text) then return true end
    end
    return false
end

function CB.ScanNatives()
    discover()
    local on = enabled()
    for frame, n in pairs(natives) do
        local text = nativeText(frame, n)
        -- A client bubble that carried an own message stays quiet while it shows that text, also after our bubble
        -- has left (the client may keep its bubble longer than our reading time).
        if n.claim and not (on and frame:IsShown() and text == n.claim) then n.claim = nil end
        local muted = on and frame:IsShown() and (n.claim ~= nil or ownText(text))
        if on then
            skin(frame, n)
            paintNative(n, text)
        else
            unskin(frame, n)
        end
        -- After skin(): a new bronze chrome must not show on a muted bubble.
        if muted then
            setMuted(frame, n, true)
        elseif n.muted then
            setMuted(frame, n, false)
        end
    end
end

function CB.RefreshSmileys()
    for _, b in pairs(bubbles) do
        b.display = prepare(b.raw)
        layout(b)
    end
    CB.ScanNatives()
end

---------------------------------------------------------------------------------------------------
-- Events, settings, preview, diagnostics
---------------------------------------------------------------------------------------------------
local function onChat(event, text, sender, ...)
    local kind = KINDS[event]
    if kind == "channel" then noteChannel(...) end
    if not kind then return end
    local now = GetTime()
    scanUntil, nextScan = now + SCAN_WINDOW, 0
    wake()
    if not enabled() then return end
    local guid = select(10, ...)
    local entry = { event = event:gsub("^CHAT_MSG_", ""), name = shortName(sender), guid = guid ~= "" and guid or nil,
        plates = platesActive() }
    if isSelf(sender, entry.guid) then
        -- Your own character has no plate: the bubble waits for the client's bubble of this message.
        entry.self = true
        entry.bubble = platesActive() and queueSelf(sender, entry.guid, text, kind, now, entry) ~= nil
        if not platesActive() then entry.path = "noplates" end
    else
        entry.bubble = CB.Show(sender, guid, text, kind, now) ~= nil
    end
    remember(entry)
end

for event in pairs(KINDS) do pcall(driver.RegisterEvent, driver, event) end
driver:SetScript("OnEvent", function(_, event, ...) onChat(event, ...) end)

-- Saved keys of the removed "Chat bubbles" options page.
function CB.ForgetRemovedKeys()
    local db = ui.Settings and ui.Settings()
    if db then for _, key in ipairs(REMOVED_KEYS) do db[key] = nil end end
end
if ui.RegisterCallback then ui.RegisterCallback("ConfigLoaded", CB.ForgetRemovedKeys, "ChatBubbles") end

function CB.Apply()
    if not enabled() then
        releaseAll()
        for _, n in pairs(natives) do n.claim = nil end
    end
    CB.ScanNatives()
    wake()
end

function CB.Preview()
    local view = platesActive() and ui.wfn.FindCombatTextAnchor(UnitGUID and UnitGUID("target"), UnitName("target"))
    if not view then
        ui.Print(L("Возьмите в цель игрока или NPC с видимой плашкой ForeverUI.",
            "Target a player or NPC with a visible ForeverUI nameplate."))
        return
    end
    CB.Show(view.identityName, view.identityGUID,
        L("Так выглядит облачко сообщения над плашкой.", "This is how a chat bubble looks above a nameplate."), "say")
end

function CB.Active() return bubbles end
-- The speaker's bubble while it is drawn (ChatEmotes.lua puts the emote medallion on its corner).
function CB.BubbleFor(guid, name)
    local b = bubbles[guid or name]
    if b and b:IsShown() then return b end
end
function CB.Natives() return natives end
-- Font strings on a client bubble (/fuibubble: a second one would be text the mute does not hide).
function CB.CountTexts(frame)
    local count = 0
    for i = 1, select("#", frame:GetRegions()) do
        local region = select(i, frame:GetRegions())
        if region and region.GetObjectType and region:GetObjectType() == "FontString" then count = count + 1 end
    end
    return count
end
-- How a bubble is drawn, for /fuibubble: above a plate, or the own one on the client's bubble ("client bubble"),
-- or on the pin after the client's bubble left ("pinned after N s").
function CB.PathOf(b)
    if not b.self then return "plate" end
    if b.native then return "client bubble" end
    return ("pinned after %.1fs"):format(b.nativeLife or 0)
end
function CB.Log() return log end

-- /fuibubble: what the client has (its bubbles in WorldFrame) and what the addon drew (ASCII labels: some client
-- chat fonts print Cyrillic as "?"). /fuibubble test: an example above the target.
SLASH_FOREVERUIBUBBLE1 = "/fuibubble"
SlashCmdList.FOREVERUIBUBBLE = function(input)
    if (input or ""):lower():match("test") then
        CB.Preview()
        return
    end
    discover()
    local nativeCount = 0
    for _ in pairs(natives) do nativeCount = nativeCount + 1 end
    ui.Print(("enabled=%s plates=%s own=%d native=%d CVar chatBubbles=%s chatBubblesParty=%s"):format(
        tostring(enabled()), tostring(platesActive()), count(), nativeCount,
        tostring(GetCVar and GetCVar("chatBubbles")), tostring(GetCVar and GetCVar("chatBubblesParty"))))
    for frame, n in pairs(natives) do
        local text = nativeText(frame, n)
        ui.Print(("native shown=%s visible=%s alpha=%.2f textAlpha=%s strata=%s level=%s skinned=%s muted=%s self=%s resets=%d texts=%d text=%s"):format(
            tostring(frame:IsShown()), tostring(frame:IsVisible()), frame:GetAlpha() or 0,
            tostring(n.text and n.text.GetAlpha and n.text:GetAlpha()), tostring(frame:GetFrameStrata()),
            tostring(frame:GetFrameLevel()), tostring(n.skinned or false), tostring(n.muted or false),
            tostring(n.claim ~= nil), n.resets or 0, CB.CountTexts(frame), tostring(text and text:sub(1, 40))))
    end
    for _, b in pairs(bubbles) do
        ui.Print(("own %s kind=%s shown=%s strata=%s left=%.1fs path=%s text=%s"):format(tostring(b.name), b.kind,
            tostring(b:IsShown()), tostring(b.strata), b.expire - GetTime(), CB.PathOf(b), escaped(b.display, 50)))
    end
    if pending then
        ui.Print(("self pending kind=%s waited=%.1fs"):format(pending.kind, GetTime() - pending.since))
    end
    ui.Print(("last channel (zoneID/name/string): %s"):format(tostring(lastChannel)))
    for _, e in ipairs(log) do
        ui.Print(("event %s from=%s guid=%s plates=%s bubble=%s%s"):format(e.event, tostring(e.name),
            e.guid and "yes" or "no", tostring(e.plates), tostring(e.bubble or false),
            e.self and (" self=" .. tostring(e.path)) or ""))
        if e.want then
            ui.Print(("  own text: %s"):format(e.want))
            for _, seen in ipairs(e.seen or {}) do ui.Print(("  client bubble: %s"):format(seen)) end
            if not (e.seen and e.seen[1]) then ui.Print("  client bubble: none shown") end
        end
    end
end
