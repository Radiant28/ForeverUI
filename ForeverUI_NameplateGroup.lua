-- Party and raid members' names glow on their plates (2026-12-02), so they stand out from other players.
-- Plates have no unit token on 3.3.5, so members are known by name: players' names are unique on a realm.
-- Party (and, in a raid, my own subgroup) glows in the party chat colour, the rest of the raid in the raid
-- chat colour; both follow the chat colours the player picked. Option: groupNameGlow / groupNameGlowStrength.
-- Kept out of ForeverUI_Nameplates.lua, whose main chunk is at the 200-local limit.
local _, ui = ...
local wfn = ui.wfn
if not wfn then return end

local texture = [[Interface\AddOns\ForeverUI\Art\Nameplates\NameGlow]]
local fallback = { PARTY = {0.667, 0.667, 1}, RAID = {1, 0.498, 0} }

-- name -> "PARTY" | "RAID"
local roster = {}
wfn.groupRoster = roster

local function Short(name)
    return name and (name:match("^[^%-]+") or name)
end

-- Rebuilt by RememberRoster in ForeverUI_Nameplates.lua: on login and on PARTY_MEMBERS_CHANGED / RAID_ROSTER_UPDATE.
function wfn.RefreshGroupRoster()
    wipe(roster)
    local raid = GetNumRaidMembers()
    if raid > 0 then
        local mine
        for i = 1, raid do
            if UnitIsUnit("raid" .. i, "player") then mine = select(3, GetRaidRosterInfo(i)) end
        end
        for i = 1, raid do
            local name, _, subgroup = GetRaidRosterInfo(i)
            name = Short(name)
            if name and name ~= UNKNOWNOBJECT and not UnitIsUnit("raid" .. i, "player") then
                roster[name] = mine and subgroup == mine and "PARTY" or "RAID"
            end
        end
    else
        for i = 1, GetNumPartyMembers() do
            local name = Short(UnitName("party" .. i))
            if name and name ~= UNKNOWNOBJECT then roster[name] = "PARTY" end
        end
    end
end

local function Colour(tag)
    local info = ChatTypeInfo and ChatTypeInfo[tag]
    if info and info.r then return info.r, info.g, info.b end
    local c = fallback[tag]
    return c[1], c[2], c[3]
end
wfn.GroupColour = Colour

-- Called from SyncPlate after the name text is set. `player`: the plate may be a player's (not an NPC, totem or
-- pet). The glow sits on the plate frame itself, under the health bar, so only the part around the name shows.
function wfn.DrawGroupGlow(view, name, player)
    local db = wfn.db
    local tag = player and db.groupNameGlow and roster[name]
    local glow = view.groupGlow
    if not tag then
        if glow and glow:IsShown() then glow:Hide() end
        return
    end
    local text = view.name
    if not glow then
        glow = view:CreateTexture(nil, "BACKGROUND", nil, -8)
        glow:SetTexture(texture)
        glow:SetBlendMode("ADD")
        view.groupGlow = glow
    end
    local size = view.nameSize or 12
    local width = text:GetStringWidth() + size * 2.4
    local align = db.nameAlign or "center"
    local r, g, b = Colour(tag)
    local strength = db.groupNameGlowStrength or 0.8
    local key = align .. "\1" .. math.floor(width) .. "\1" .. size .. "\1" .. r .. g .. b .. "\1" .. strength
    if view.groupGlowKey ~= key then
        view.groupGlowKey = key
        glow:ClearAllPoints()
        if align == "left" then
            glow:SetPoint("LEFT", text, "LEFT", -size * 1.2, 0)
        elseif align == "right" then
            glow:SetPoint("RIGHT", text, "RIGHT", size * 1.2, 0)
        else
            glow:SetPoint("CENTER", text, "CENTER")
        end
        glow:SetSize(width, size * 2.6)
        glow:SetVertexColor(r, g, b, strength)
    end
    if not glow:IsShown() then glow:Show() end
end

-- /wfn group: who glows and in which colour.
function wfn.PrintGroupRoster()
    local count = 0
    for name, tag in pairs(roster) do
        local r, g, b = Colour(tag)
        DEFAULT_CHAT_FRAME:AddMessage(string.format("|cff33ff99ForeverUI|r %s: |cff%02x%02x%02x%s|r", tag,
            r * 255, g * 255, b * 255, name))
        count = count + 1
    end
    if count == 0 then DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99ForeverUI|r: no party or raid members") end
end
