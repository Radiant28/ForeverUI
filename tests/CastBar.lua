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
    function b:SetStatusBarTexture(f) self.fill.file = f end
    function b:GetStatusBarTexture() return self.fill end
    function b:SetStatusBarColor(...) self.rgba = { ... } end
    function b:GetStatusBarColor() return unpack(self.rgba or { 1, 0.7, 0, 1 }) end
    function b:GetMinMaxValues() return self.min, self.max end
    function b:GetValue() return self.value end
    function b:SetValue(v) self.value = v; for _, fn in ipairs(self.scripts.OnValueChanged or {}) do fn(self) end end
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

local eventFrame
function CreateFrame() eventFrame = region("frame"); eventFrame.RegisterEvent = function() end
    eventFrame.UnregisterEvent = function() end
    eventFrame.SetScript = function(self, _, fn) self.onEvent = fn end
    return eventFrame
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
local glow
for _, r in ipairs(cb.regions) do if r.file and r.file:find("uicastingbar%-Glow") then glow = r end end
assert(glow, "glow texture created")
assert(glow.blend == "ADD" and glow.layer[1] == "ARTWORK" and glow.layer[2] == 1, "glow is additive over the fill")
assert(cb.fill.layer[1] == "ARTWORK" and cb.fill.layer[2] == 0, "fill under the glow")
for _, r in ipairs(cb.regions) do
    if r.file and r.file:find("borderatlas") then assert(r.layer[2] == 2, "border over the glow") end
end
assert(not glow.shown, "no glow while idle")
assert(spark.layer[1] == "OVERLAY", "spark above the fill, the tail and the border")

-- Casting: the tail ends on the fill edge and keeps its brightest end there.
cb.casting = true
spark:Show()
cb:SetValue(0.5)
assert(glow.shown, "glow shown while casting")
assert(glow.w == 60, "default length 60, got " .. glow.w)
assert(glow.points[1][1] == "TOPRIGHT" and glow.points[1][4] == 100, "right edge on the fill edge")
assert(glow.coords[1] == 0 and glow.coords[2] == 1, "full tail")
-- Near the start the tail is cut at the bar's left edge, the bright end stays.
cb:SetValue(0.1)
assert(glow.w == 20 and math.abs(glow.coords[1] - (1 - 20 / 60)) < 1e-9 and glow.coords[2] == 1, "cut tail")
cb:SetValue(0)
assert(not glow.shown, "nothing to trail at zero")
-- Settings change length and brightness.
settings.castGlowLength, settings.castGlowAlpha = 120, 40
ui.CastBar.Apply()
cb:SetValue(0.8)
assert(glow.w == 120, "longer tail")
assert(glow.color and math.abs(glow.color[4] - 0.4) < 1e-9, "brightness from settings")
-- The client hides the spark when the cast ends: the tail goes with it.
spark:Hide()
assert(not glow.shown, "glow follows the spark")
cb:SetValue(1)
assert(not glow.shown, "no glow on the finished bar")
spark:Show()
assert(glow.shown, "back with the spark")
cb.casting = nil
cb:SetValue(1)
assert(not glow.shown, "no glow without a cast")
-- 0 turns the tail off.
cb.casting = true
settings.castGlowLength = 0
ui.CastBar.Apply()
cb:SetValue(0.5)
assert(not glow.shown, "length 0 = off")
-- Turning the skin off hides it.
settings.castGlowLength = 60
cb:SetValue(0.6)
assert(glow.shown)
settings.castMidStyle = false
ui.CastBar.Apply()
assert(not glow.shown, "stock bar has no tail")
assert(spark.layer[1] == "BORDER" and spark.layer[2] == 3, "client spark layer back")
settings.castMidStyle = true
ui.CastBar.Apply()
assert(spark.layer[1] == "OVERLAY", "spark on top again")
-- /fuicast reports the spark and the tail.
SlashCmdList.FOREVERUICAST("")
local report = table.concat(printed, " | ")
assert(report:find("spark: ") and report:find("OVERLAY") and report:find("texture loaded true"), report)

print("CastBar: ok")
