-- Supply limit of each team, "supply" in SiegeX.json: { "marines": { "start", "perBase" }, "aliens": { ... } }, for all
-- maps or in a map's entry. start: from the beginning. perBase: more for every built Command Station or Hive.
-- Not given: teamSupply (teamSupplyMarines for the marines) and teamSupplyPerBase in sg_Config.lua. Only with TEH, whose teams count supply this way.
-- TEH keeps counting with its own two values (kStartSupply, kSupplyEachTechPoint). They stay what they are, as a base
-- takes away again what it added, and only the limit that is asked for is worked out anew. So a change counts at once.
-- Players get the limit over the network (TeamInfo). SupplyRange.lua makes room there for larger ones.
if not Server or SiegeXTeamSupply then return end
local S={}
SiegeXTeamSupply=S
S.most=3000                 -- as in SupplyRange.lua
local kSides={"marines","aliens"}

-- SiegeX's own, without the file.
local function own(number)
    local config=kSiegeConfig
    return number==1 and config.teamSupplyMarines or config.teamSupply or kStartSupply,config.teamSupplyPerBase or kSupplyEachTechPoint
end
function S.values(number)
    local side=kSides[number]
    if not side then return end
    local config=kSiegeConfig
    local entry=(config.supplyMaps or {})[Shared.GetMapName()] or {}
    local field="supply"..side:sub(1,1):upper()..side:sub(2)
    local start,perBase=own(number)
    return entry[side..".start"] or config[field.."Start"] or start,
        entry[side..".perBase"] or config[field.."PerBase"] or perBase
end

-- Each class keeps its own copy of the method, so both teams are done.
local installed
local function install()
    if installed then return true end
    local each=tonumber(rawget(_G,"kSupplyEachTechPoint"))
    if not tonumber(rawget(_G,"kStartSupply")) or not each or not MarineTeam or not AlienTeam
        or not MarineTeam.GetMaxSupply or not AlienTeam.GetMaxSupply then return false end
    for _,class in ipairs({MarineTeam,AlienTeam}) do
        local limit=class.GetMaxSupply
        class.GetMaxSupply=function(self,...)
            local now=limit(self,...)
            local start,perBase=S.values(self:GetTeamNumber())
            if not start or type(now)~="number" then return now end
            local bases=kSupplyEachTechPoint>0 and math.max(0,math.floor((now-kStartSupply)/kSupplyEachTechPoint+.5)) or 0
            return math.min(S.most,start+perBase*bases)
        end
    end
    installed=true
    return true
end

-- Called when the map is loaded and before every round is set up.
function S.apply()
    local set=false
    for number=1,2 do
        local start,perBase=S.values(number)
        local a,b=own(number)
        set=set or start~=(a or start) or perBase~=(b or perBase)
    end
    local text
    if not install() then
        if set then text="Supply: the setting needs TEH. The standard game's own limit counts" end
    elseif set or S.said then
        local parts={}
        for number,side in ipairs(kSides) do
            local start,perBase=S.values(number)
            parts[number]=string.format("%s %d and %d for each base",side,start,perBase)
        end
        text="Supply: "..table.concat(parts,", ")
    end
    if text and text~=S.said then S.said=text Shared.Message("[siegex] "..text) end
end
