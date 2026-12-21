-- Roster by short name for social icons on plates without a unit token.
local _, ui = ...
local wfn = ui.wfn
if not wfn then return end

local roster = {}
wfn.groupRoster = roster

local function addMember(name)
    if name and name ~= UNKNOWNOBJECT then
        roster[name:match("^[^%-]+") or name] = true
    end
end

-- Rebuilt by RememberRoster on login and on party/raid roster changes.
function wfn.RefreshGroupRoster()
    wipe(roster)
    local raid = GetNumRaidMembers()
    if raid > 0 then
        for i = 1, raid do
            if not UnitIsUnit("raid" .. i, "player") then
                addMember((GetRaidRosterInfo(i)))
            end
        end
    else
        for i = 1, GetNumPartyMembers() do
            addMember((UnitName("party" .. i)))
        end
    end
end
