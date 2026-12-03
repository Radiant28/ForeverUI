-- Cast bar skin: glow trail behind the spark. Run from the addon root (see INDEX.md).
local settings = { castMidStyle = true, castWidth = 200, castHeight = 12, castScale = 100, castFontSize = 12,
    castTimer = true, castCenterText = true }

local function region(kind)
    local r = { kind = kind, shown = kind ~= "texture", points = {}, w = 0, h = 0, coords = { 0, 1, 0, 1 },
        layer = { "ARTWORK", 0 }, hooks = {} }
    function r:SetTexture(f) self.file = f; return 1 end function r:GetTexture() return self.file end
    function r:SetTexCoord(...) self.coords = { ... } end function r:GetTexCoord() return unpack(self.coords) end
    function r:SetDrawLayer(l, s) self.layer = { l, s or 0 } end function r:GetDrawLayer() return unpack(self.layer) end
    function r:SetBlendMode(m) self.blend = m end
    function r:SetVertexColor(...) self.color = { ... } end
    function r:SetSize(w, h) self.w, self.h = w, h end
    function r:SetWidth(w) self.w = w end function r:SetHeight(h) self.h = h end
    function r:GetWidth() return self.w end function r:GetHeight() return self.h end
    function r:ClearAllPoints() self.points = {} end
    function r:SetPoint(...) self.points[#self.points + 1] = { ... } end
    function r:GetNumPoints() return #self.points end function r:GetPoint(i) return unpack(self.points[i]) end
    function r:SetAllPoints() end
    function r:SetAlpha(a) self.alpha = a end function r:GetAlpha() return self.alpha or 1 end
    function r:Show() self.shown = true; if self.hooks.Show then self.hooks.Show() end end
    function r:Hide() self.shown = false; if self.hooks.Hide then self.hooks.Hide() end end
    function r:IsShown() return self.shown end
    function r:SetFont(...) self.font = { ... } end function r:GetFont() return unpack(self.font or {}) end
    function r:SetJustifyH() end function r:GetJustifyH() return "CENTER" end
    function r:SetWordWrap() end function r:CanWordWrap() return true end
    function r:SetText(t) self.text = t end function r:SetFormattedText(f, ...) self.text = string.format(f, ...) end
    return r
end

local function bar(name)
    local b = region("bar")
    b.w, b.h, b.min, b.max, b.value, b.scripts, b.regions = 200, 12, 0, 1, 0, {}, {}
    b.fill = region("texture")
    b.fill.shown = true
    function b:GetName() return name end
    function b:GetScale() return 1 end function b:SetScale() end
    function b:SetStatusBarTexture(f, layer)
        self.fill.file = f
        if layer then self.fill.layer = { layer, 0 } end
    end
    function b:GetStatusBarTexture() return self.fill end
    function b:SetStatusBarColor(...) self.rgba = { ... } end
    function b:GetStatusBarColor() return unpack(self.rgba or { 1, 0.7, 0, 1 }) end
    function b:GetMinMaxValues() return self.min, self.max end
    function b:GetValue() return self.value end
    function b:SetValue(v) self.value = v; for _, fn in ipairs(self.scripts.OnValueChanged or {}) do fn(self) end end
    function b:IsVisible() return self.shown end
    function b:HookScript(n, fn) self.scripts[n] = self.scripts[n] or {}; table.insert(self.scripts[n], fn) end
    function b:CreateTexture(_, layer, _, sub)
        local t = region("texture"); t.layer = { layer, sub or 0 }; self.regions[#self.regions + 1] = t; return t
    end
    function b:CreateFontString() return region("font") end
    _G[name] = b
    for _, part in ipairs({ "Text", "Border", "BorderShield", "Flash" }) do _G[name .. part] = region("texture") end
    _G[name .. "Text"].font = { "font", 12 }
    _G[name .. "Spark"] = region("texture")
    _G[name .. "Spark"].layer = { "BORDER", 3 } -- a client spark below the fill's layer
    return b
end

local eventFrame, driver
function CreateFrame()
    local f = region("frame")
    f.RegisterEvent = function() end
    f.UnregisterEvent = function() end
    f.SetScript = function(self, name, fn)
        if name == "OnEvent" then self.onEvent, eventFrame = fn, self end
        if name == "OnUpdate" then self.onUpdate, driver = fn, self end
    end
    return f
end
function hooksecurefunc(a, b, c) if type(a) == "table" then a.hooks[b] = c end end
CastingBarFrame = bar("CastingBarFrame")
bar("PetCastingBarFrame")
SlashCmdList = {}
local printed = {}
local ui = { Settings = function() return settings end, MediaPath = function() return "font" end,
    Print = function(text) printed[#printed + 1] = text end }
assert(loadfile("CastBarOptions.lua"))("ForeverUI", ui)
eventFrame.onEvent(eventFrame, "PLAYER_LOGIN")

local cb, spark = CastingBarFrame, CastingBarFrameSpark
local glow, edge
local edgeCount = 0
for _, r in ipairs(cb.regions) do
    if r.file and r.file:find("uicastingbar%-Glow") then glow = r end
    if r.file and r.file:find("uicastingbar%-Edge") then
        edge = r
        edgeCount = edgeCount + 1
    end
end
assert(edgeCount == 1, "single spark texture")
assert(glow, "glow texture created")
assert(edge, "own spark created")
assert(glow.blend == "ADD" and glow.layer[1] == "ARTWORK" and glow.layer[2] == 1, "glow is additive over the fill")
assert(cb.fill.layer[1] == "BORDER", "fill under ARTWORK glow and spark")
assert(edge.blend == "ADD" and edge.layer[1] == "ARTWORK" and edge.layer[2] == 2, "own spark over the fill and the tail")
assert(edge.w == 14 and edge.h == 12, "spark as tall as the bar: nothing sticks out past the border")
assert(math.abs(edge.coords[1] - 9 / 32) < 1e-9 and math.abs(edge.coords[2] - 23 / 32) < 1e-9
    and math.abs(edge.coords[3] - 4 / 64) < 1e-9 and math.abs(edge.coords[4] - 60 / 64) < 1e-9,
    "spark cropped to the file's smooth glow column")
for _, r in ipairs(cb.regions) do
    if r.file and r.file:find("borderatlas") then assert(r.layer[2] == 3, "border over the spark and the glow") end
end
assert(not glow.shown and not edge.shown, "nothing while idle")
assert(spark.alpha == 0, "client spark unseen under the skin")

-- Casting: spark and tail sit on the fill edge, the tail keeps its brightest end there.
cb.casting = true
cb:SetValue(0.5)
assert(edge.shown and edge.points[1][1] == "CENTER" and edge.points[1][3] == "LEFT" and edge.points[1][4] == 100,
    "spark centred on the fill edge")
assert(glow.shown, "glow shown while casting")
assert(glow.w == 60, "default length 60, got " .. glow.w)
assert(glow.points[1][1] == "TOPRIGHT" and glow.points[1][4] == 100, "right edge on the fill edge")
assert(glow.coords[1] == 0 and glow.coords[2] == 1, "full tail")
-- The client hiding or moving its own spark mid-cast changes nothing (the Nozdor bug).
spark:Hide()
cb:SetValue(0.55)
assert(edge.shown and glow.shown and math.abs(edge.points[1][4] - 110) < 1e-9, "independent of the client spark")
spark:Show()
-- Near the start the tail is cut at the bar's left edge, the bright end stays.
cb:SetValue(0.1)
assert(glow.w == 20 and math.abs(glow.coords[1] - (1 - 20 / 60)) < 1e-9 and glow.coords[2] == 1, "cut tail")
assert(edge.points[1][4] == 20, "spark follows")
-- A full bar (cast completing, channel just opened) keeps the whole spark inside: nothing flashes past the ends.
cb:SetValue(1)
assert(edge.shown and edge.points[1][4] == 200 - 7, "spark kept inside the right end")
cb:SetValue(0.01)
assert(edge.shown and edge.points[1][4] == 7, "spark kept inside the left end")
cb:SetValue(0)
assert(not glow.shown and not edge.shown, "nothing at zero")
-- Settings change length, brightness and spark width.
settings.castGlowLength, settings.castGlowAlpha, settings.castSparkWidth = 120, 40, 20
ui.CastBar.Apply()
cb:SetValue(0.8)
assert(glow.w == 120, "longer tail")
assert(glow.color and math.abs(glow.color[4] - 0.4) < 1e-9, "brightness from settings")
assert(edge.w == 20, "wider spark")
-- Channels shrink the fill: spark and tail follow its edge.
cb.casting, cb.channeling = nil, true
cb:SetValue(0.3)
assert(edge.shown and edge.points[1][4] == 60 and glow.shown, "channel edge")
cb.channeling = nil
-- The cast ends: the bar stops casting, spark and tail go.
cb:SetValue(1)
assert(not glow.shown and not edge.shown, "nothing without a cast")
-- 0 turns the tail off; the spark stays.
cb.casting = true
settings.castGlowLength = 0
ui.CastBar.Apply()
cb:SetValue(0.5)
assert(not glow.shown and edge.shown, "length 0 = no tail, spark kept")
-- Turning the skin off hides ours and gives the client spark back.
settings.castGlowLength = 60
cb:SetValue(0.6)
assert(glow.shown)
settings.castMidStyle = false
ui.CastBar.Apply()
assert(not glow.shown and not edge.shown, "stock bar has neither")
assert(cb.fill.layer[1] == "ARTWORK", "original fill layer restored")
assert(spark.alpha == 1 and spark.layer[1] == "BORDER" and spark.layer[2] == 3, "client spark back")
settings.castMidStyle = true
ui.CastBar.Apply()
assert(cb.fill.layer[1] == "BORDER", "fill moved back to BORDER")
assert(spark.alpha == 0, "client spark unseen again")
-- Our driver redraws every frame: a dropped OnValueChanged hook (someone's SetScript) no longer freezes the spark.
settings.castGlowLength = 60
cb.casting = true
cb.value = 0.25 -- the client moved the bar without our hook seeing it
driver.onUpdate(driver, 0.016)
assert(edge.shown and edge.points[1][4] == 50 and glow.shown and cb.fill.coords[2] == 0.25, "driver keeps up")
-- /fuicast reports both sparks, the tail and the last cast.
SlashCmdList.FOREVERUICAST("")
local report = table.concat(printed, " | ")
assert(report:find("client spark: ") and report:find("own spark: shown ARTWORK 2") and report:find("fill: shown BORDER")
    and report:find("texture loaded true") and report:find("last cast: %d+ frames, spark drawn %d+"), report)

print("CastBar: ok")
