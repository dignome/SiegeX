-- MACs build from where they can really get to. The game has a MAC start building once it is within the
-- building's "engagement distance" of its centre, measured flat. The Prototype Lab has none set (so 1 m), the
-- Observatory and the Shield Generator have 1 m, but the hole each cuts in the pathing floor keeps a MAC
-- 1.1 to 1.2 m out, more when others crowd round: it stood right beside the building and never began.
-- Measured flat, it could also build from the floor below.
local F = SiegeXFieldBots
if not Server or not MAC or not MAC.ProcessConstruct or not GetEngagementDistance or kSiegeConfig.botMacBuild == false then return end

local kBeside = 1.4         -- metres past the hole's edge from which a MAC builds
local kStorey = 2.2         -- a MAC under a raised floor hovers within 3 m of what stands on it

local construct = MAC.ProcessConstruct
function MAC:ProcessConstruct(deltaTime, target, location)
    if not target or not target.GetTechId or not F.enabled() then return construct(self, deltaTime, target, location) end
    local id, distance = target:GetId(), GetEngagementDistance
    local reach
    if math.abs(target:GetOrigin().y - self:GetOrigin().y) > kStorey then
        reach = 0           -- another floor: go there first
    else
        reach = math.max(distance(id), LookupTechData(target:GetTechId(), kTechDataObstacleRadius, 1) + kBeside)
    end
    -- The game's own function asks for the distance by this name; it gets this one for the length of the call.
    GetEngagementDistance = function(what, isTech)
        if what == id and not isTech then return reach, true end
        return distance(what, isTech)
    end
    local ok, status = pcall(construct, self, deltaTime, target, location)
    GetEngagementDistance = distance
    if not ok then error(status, 0) end
    return status
end
