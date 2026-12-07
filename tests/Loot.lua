-- Run from the addon directory (see INDEX.md): loot window skin. The fade-out lends the retail art
-- to a background frame; reopening the window must give the art back its strata and levels, so the
-- opaque art background never covers the loot rows. Also: the card tint does not darken on every update.

local objects = {}
local methods = {}
local function new(kind, parent, name)
    local object = setmetatable({ kind = kind, name = name, shown = true, alpha = 1, scale = 1, scripts = {},
        children = {}, regions = {}, strata = "MEDIUM", level = 1, color = { 1, 1, 1, 1 }, points = {},
        width = 0, height = 0 }, { __index = function(_, key)
        if methods[key] then return methods[key] end
        if type(key) == "string" and key:match("^%u") then return function() end end
    end })
    objects[#objects + 1] = object
    if parent then object:SetParent(parent) end
    if name then _G[name] = object end
    return object
end
-- Like the client: a reparented frame takes the parent's strata and a level above it; its children
-- keep their offsets. A toplevel window moving to another level carries its children along.
local function shift(frame, strata, delta)
    frame.strata, frame.level = strata, frame.level + delta
    for _, child in ipairs(frame.children) do shift(child, strata, delta) end
end
local function cascade(frame, strata, level) shift(frame, strata, level - frame.level) end
function methods:SetParent(parent)
    if self.parent then
        local list = self.kind == "Texture" and self.parent.regions or self.parent.children
        for i, v in ipairs(list) do if v == self then table.remove(list, i) break end end
    end
    self.parent = parent
    if self.kind == "Texture" or self.kind == "FontString" then
        table.insert(parent.regions, self)
        return
    end
    table.insert(parent.children, self)
    cascade(self, parent.strata, parent.level + 1)
end
function methods:GetParent() return self.parent end
function methods:GetChildren() return unpack(self.children) end
function methods:GetRegions() return unpack(self.regions) end
function methods:SetFrameStrata(strata) cascade(self, strata, self.level) end
function methods:GetFrameStrata() return self.strata end
function methods:SetFrameLevel(level) self.level = level end
function methods:GetFrameLevel() return self.level end
function methods:Show() local was = self.shown self.shown = true if not was and self.scripts.OnShow then self.scripts.OnShow(self) end end
function methods:Hide() local was = self.shown self.shown = false if was and self.scripts.OnHide then self.scripts.OnHide(self) end end
function methods:IsShown() return self.shown end
function methods:IsVisible() local n = self while n do if not n.shown then return false end n = n.parent end return true end
function methods:SetScript(name, fn) self.scripts[name] = fn end
function methods:HookScript(name, fn)
    local old = self.scripts[name]
    self.scripts[name] = function(...) if old then old(...) end fn(...) end
end
function methods:CreateTexture() return new("Texture", self) end
function methods:IsObjectType(kind) return self.kind == kind end
function methods:SetVertexColor(r, g, b, a) self.color = { r, g, b, a or 1 } end
function methods:GetVertexColor() return unpack(self.color) end
function methods:SetAlpha(a) self.alpha = a end
function methods:GetAlpha() return self.alpha end
function methods:GetEffectiveScale() return 1 end
function methods:SetText(t) self.text = t end
function methods:GetText() return self.text end
function methods:GetTexture() return self.texture end
function methods:SetTexture(texture) self.texture = texture end
function methods:SetTexCoord(...) self.coords = { ... } end
function methods:GetTexCoord() return unpack(self.coords or { 0, 0, 0, 1, 1, 0, 1, 1 }) end
function methods:GetName() return self.name end
function methods:GetWidth() return self.width end
function methods:SetWidth(w) self.width = w end
function methods:GetHeight() return self.height end
function methods:SetHeight(h) self.height = h end
function methods:ClearAllPoints() self.points = {} end
function methods:SetPoint(...) self.points[#self.points + 1] = { ... } end
function methods:GetNumPoints() return #self.points end
function methods:GetPoint(i) return unpack(self.points[i]) end
function methods:GetNormalTexture() return self.normal end
function methods:SetJustifyH(j) self.justifyH = j end
function methods:GetJustifyH() return self.justifyH end
function methods:SetJustifyV(j) self.justifyV = j end
function methods:GetJustifyV() return self.justifyV end
function methods:SetBlendMode(m) self.blendMode = m end
function methods:GetLeft() return 100 end
function methods:GetTop() return 400 end

function CreateFrame(kind, name, parent) return new(kind, parent, name) end
function hooksecurefunc(name, fn)
    local old = _G[name]
    _G[name] = function(...) local r = { old(...) } fn(...) return unpack(r) end
end
local now = 100
function GetTime() return now end
ITEM_QUALITY_COLORS, SlashCmdList = { [1] = { r = 1, g = 1, b = 1 }, [3] = { r = 0, g = 0.44, b = 0.87 } }, {}
local slotInfo = {}
function GetLootSlotInfo(slot) local info = slotInfo[slot] or {} return "icon", "Item", 1, info.quality or 1, info.locked end
LOOTFRAME_NUMBUTTONS = 4

UIParent = new("Frame")
UIParent.strata, UIParent.level = "MEDIUM", 0
LootFrame = new("Frame", UIParent, "LootFrame")
LootFrame:SetFrameStrata("HIGH")
LootFrame.level = 5
local art = new("Frame", LootFrame)
art.level = 6
art.width, art.height = 184, 176
art.Bg = art:CreateTexture()
art.MetalBorder = new("Frame", art)
art.MetalBorder.level = 7
local borderClientTex = art.MetalBorder:CreateTexture()
art.MetalBorder.TitleText = new("FontString")
art.MetalBorder.TitleText:SetPoint("TOP", art.MetalBorder, "TOP", 0, -5)
art.MetalBorder.TitleText:SetJustifyH("LEFT")
art.MetalBorder.TitleText:SetJustifyV("TOP")
local closeBtn = new("Button", art, "LootFrameCloseButton")
closeBtn.level = 8
closeBtn:SetPoint("TOPRIGHT", art, "TOPRIGHT", -2, -2)
closeBtn:SetWidth(32)
closeBtn:SetHeight(32)
local closeClientTex = closeBtn:CreateTexture()
LootFrame.RetailArt = art
for i = 1, LOOTFRAME_NUMBUTTONS do
    local button = new("Button", LootFrame, "LootButton" .. i)
    button.level = 8
    button.slot = i
    button.RetailCard = { Border = new("Texture"), Highlight = new("Texture"), Bg = new("Texture") }
    for _, part in pairs(button.RetailCard) do part.texture, part.coords = "client-card", { 1, 2, 3, 4, 5, 6, 7, 8 } end
    button.RetailIconHover = new("Texture")
    _G["LootButton" .. i .. "IconTexture"] = new("Texture")
    _G["LootButton" .. i .. "Text"] = new("FontString")
    _G["LootButton" .. i .. "Count"] = new("FontString")
end
LootFrameUpButton, LootFrameDownButton = new("Button"), new("Button")
local openLevel = 5
-- The client raises the toplevel loot window when it opens; the level differs between openings.
function LootFrame_Show() cascade(LootFrame, LootFrame.strata, openLevel) LootFrame:Show() end
function LootFrame_UpdateButton(index)
    local card = _G["LootButton" .. index].RetailCard
    if not card.Bg.clientSet then card.Bg:SetVertexColor(0.5, 0.5, 0.5, 1) card.Bg.clientSet = true end
end

local settings = { lootFadeDuration = 0.3 }
local ui = { Settings = function() return settings end }
assert(loadfile("Loot.lua"))("ForeverUI", ui)

local function tick(seconds)
    local step = 0.05
    for _ = 1, math.floor(seconds / step + 0.5) do
        now = now + step
        for _, object in ipairs(objects) do
            local update = object.scripts.OnUpdate
            if update and object:IsVisible() then update(object, step) end
        end
    end
end

local function assertRowsOnTop(where)
    assert(art:GetParent() == LootFrame, where .. ": the art is back in the loot window")
    assert(art:GetFrameStrata() == "HIGH" and art.MetalBorder:GetFrameStrata() == "HIGH", where .. ": art strata restored")
    local base = LootFrame:GetFrameLevel()
    assert(art:GetFrameLevel() == base + 1 and art.MetalBorder:GetFrameLevel() == base + 2, where .. ": art levels restored")
    for i = 1, LOOTFRAME_NUMBUTTONS do
        local button = _G["LootButton" .. i]
        assert(button:GetFrameStrata() == art:GetFrameStrata() and button:GetFrameLevel() > art:GetFrameLevel(),
            where .. ": loot row " .. i .. " is drawn over the art")
    end
end

LootFrame.shown = false                -- closed at login, no fade yet
openLevel = 20                         -- opened and closed while raised high...
LootFrame_Show(LootFrame)
LootFrame:Hide()                       -- fade starts: the art is lent to the background
assert(art:GetParent() ~= LootFrame, "the art fades with the background")
openLevel = 5                          -- ...and reopened lower: the art must not stay at the old level
LootFrame_Show(LootFrame)              -- reopened before the fade ended
assertRowsOnTop("reopened during the fade")
LootFrame:Hide()
tick(1)                                -- fade finished
LootFrame_Show(LootFrame)
assertRowsOnTop("reopened after the fade")
LootFrame:Hide()
LootFrame:Hide()                       -- a second hide while the art is still lent changes nothing
tick(1)
LootFrame_Show(LootFrame)
assertRowsOnTop("double hide")

-- WoW Forever cards: atlas cells, 8-slice carved bronze border, quality tint, dim for locked, none for poor/grey, shade.
local card = LootButton1.RetailCard
local cells = ui.Loot.cells
local function cellOf(region)
    for name, c in pairs(cells) do
        if region.texture == ui.Loot.atlas and math.abs(region.coords[3] - c[3] / 512) < 1e-6 then return name end
    end
end
for _ = 1, 5 do LootFrame_UpdateButton(1) end
assert(cellOf(card.Bg) == "bg" and cellOf(card.Highlight) == "glow" and card.Border:GetAlpha() == 0,
    "Forever card cells and flat border hidden")
local cf = LootButton1.foreverCardFrame
assert(cf and #cf == 8 and cf[1]:IsShown() and cf[1]:GetTexture():find("Loot%-Atlas"),
    "8-slice carved bronze border shown")
local fr, fg, fb, fa = cf[1]:GetVertexColor()
assert(math.abs(fr - 0.95) < 0.01 and math.abs(fg - 0.80) < 0.01 and math.abs(fb - 0.58) < 0.01 and fa == 1,
    "common item uses warm bright bronze border tint")
local r, g, b = card.Bg:GetVertexColor()
assert(r == 1 and math.abs(g - 0.86) < 1e-6, "common items: warm card, not darkened by repeated updates")
slotInfo[1] = { quality = 3 }
LootFrame_UpdateButton(1)
fr, fg, fb = cf[1]:GetVertexColor()
assert(fr < 0.2 and fb > 0.8, "rare items get a blue-tinted bronze border")
slotInfo[1] = { quality = 3, locked = 1 }
LootFrame_UpdateButton(1)
fr, fg, fb, fa = cf[1]:GetVertexColor()
assert(math.abs(fa - 0.55) < 1e-4, "locked slots dim the bronze border")
settings.lootQualityBorder = false
LootFrame_UpdateButton(1)
fr, fg, fb = cf[1]:GetVertexColor()
assert(math.abs(fr - 0.95) < 0.01 and math.abs(fg - 0.80) < 0.01 and math.abs(fb - 0.58) < 0.01,
    "quality outline can be turned off")

-- Poor / grey junk items (quality == 0, not coin): no card border and no icon rim, subdued fill.
slotInfo[1] = { quality = 0 }
LootFrame_UpdateButton(1)
assert(card.Border:GetAlpha() == 0 and not cf[1]:IsShown() and not cf[8]:IsShown(), "poor items have no card border")
assert(not LootButton1.foreverIconRim:IsShown(), "poor items have no icon rim")
r = card.Bg:GetVertexColor()
assert(r < 0.8, "poor items get subdued card fill")

-- Coin slots (even with quality 0) keep their bronze border and icon rim.
LootSlotIsCoin = function(s) return s == 1 end
LootFrame_UpdateButton(1)
assert(cf[1]:IsShown() and LootButton1.foreverIconRim:IsShown(), "coins keep bronze border and icon rim")
LootSlotIsCoin = nil
slotInfo[1] = { quality = 1 }
LootFrame_UpdateButton(1)
assert(cf[1]:IsShown() and LootButton1.foreverIconRim:IsShown(), "common item restores border and icon rim")

local shade
for _, region in ipairs(art.regions) do if region.texture == ui.Loot.atlas then shade = region end end
assert(shade and shade.shown and math.abs(shade.coords[3] - cells.shade[3] / 512) < 1e-6, "window shade")

-- Off: the client's card textures come back; the old warm tint is applied once.
settings.lootForeverCards = false
ui.Loot.Apply()
assert(card.Bg.texture == "client-card" and card.Border.texture == "client-card" and card.Border:GetAlpha() == 1
    and card.Bg.coords[8] == 8, "client textures, alpha and coordinates restored")
assert(not cf[1]:IsShown(), "carved bronze card border hidden when cards disabled")
assert(not shade.shown, "no shade with client cards")
card.Bg:SetVertexColor(0.5, 0.5, 0.5, 1)
for _ = 1, 5 do LootFrame_UpdateButton(1) end
r, g, b = card.Bg:GetVertexColor()
assert(math.abs(g - 0.5 * 0.83) < 0.001 and math.abs(b - 0.5 * 0.65) < 0.001, "the client card tint does not darken on each update")

-- WoW Forever bronze window chrome, close button, title, icon rims, short layout, and restore.
local chrome, ground = ui.Loot.Chrome()
assert(chrome and ground and chrome:GetParent() == art, "bronze chrome attached to RetailArt")
assert(chrome:IsShown() and ground:IsShown(), "bronze chrome and stone ground shown by default")
assert(chrome:GetFrameLevel() == art:GetFrameLevel(), "chrome sits at RetailArt level")
assert(art.MetalBorder:GetFrameLevel() > chrome:GetFrameLevel(), "title border stays above chrome")
assert(LootButton1:GetFrameLevel() > chrome:GetFrameLevel(), "loot rows stay above chrome")
assert(art.Bg:GetAlpha() == 0 and borderClientTex:GetAlpha() == 0, "client art textures faded")
assert(ground:GetTexture():find("Window%-InsetGround"), "stone ground texture applied")
local hasMetal, hasH, hasV = false, false, false
for _, tex in ipairs(chrome.regions) do
    if tex:IsShown() then
        local p = tex:GetTexture() or ""
        if p:find("Window%-Metal$") then hasMetal = true end
        if p:find("Window%-MetalH$") then hasH = true end
        if p:find("Window%-MetalV$") then hasV = true end
    end
end
assert(hasMetal and hasH and hasV, "bronze corner and edge strips drawn")
assert(art.MetalBorder.TitleText.points[1][2] == chrome and art.MetalBorder.TitleText:GetJustifyH() == "CENTER"
    and art.MetalBorder.TitleText:GetJustifyV() == "MIDDLE", "title centered in bronze header")
assert(closeClientTex:GetAlpha() == 0 and closeBtn.points[1][2] == chrome and closeBtn:GetFrameLevel() > chrome:GetFrameLevel(),
    "close button client art faded, moved to chrome and raised above it")
local hasCloseArt = false
for _, tex in ipairs(closeBtn.regions) do
    if tex:IsShown() and (tex:GetTexture() or ""):find("Window%-Close") then hasCloseArt = true end
end
assert(hasCloseArt, "close button uses WoW Forever Window-Close art")
assert(LootButton1.foreverIconRim and LootButton1.foreverIconRim:IsShown()
    and LootButton1.foreverIconRim:GetTexture():find("Slot%-Frame"), "loot row icon has bronze Slot-Frame rim")

-- Short 1-item window geometry: corners crop cleanly without overlap and keep valid texCoords.
local shortPieces = ui.Loot.LayoutChrome(184, 85, 0.45)
local tl, bl
for _, p in ipairs(shortPieces) do
    assert(p.w > 0 and p.h > 0, "chrome piece positive size: " .. p.name)
    assert(p.l >= 0 and p.r <= 1 and p.t >= 0 and p.b <= 1, "chrome texCoords in [0,1]: " .. p.name)
    if p.name == "TopLeft" then tl = p end
    if p.name == "BottomLeft" then bl = p end
end
assert(tl and bl and math.abs((tl.y + tl.h) - bl.y) < 1e-4, "short window corners meet without overlap")

-- Turning lootForeverFrame off restores client frame, title, close button and hides icon rims.
settings.lootForeverFrame = false
ui.Loot.Apply()
assert(not chrome:IsShown() and not ground:IsShown(), "chrome and ground hidden when disabled")
assert(art.Bg:GetAlpha() == 1 and borderClientTex:GetAlpha() == 1, "client art alpha restored")
assert(art.MetalBorder.TitleText.points[1][2] == art.MetalBorder and art.MetalBorder.TitleText:GetJustifyH() == "LEFT",
    "title anchor and alignment restored")
assert(closeClientTex:GetAlpha() == 1 and closeBtn.points[1][2] == art and closeBtn:GetWidth() == 32,
    "close button client texture, anchor and size restored")
assert(not LootButton1.foreverIconRim:IsShown(), "icon rim hidden when disabled")

print("Loot OK: art strata and levels restored after the fade, rows over the art, Forever cards (quality, locked, shade), client cards restored, Forever bronze frame")
