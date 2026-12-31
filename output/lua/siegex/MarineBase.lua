-- Without TEH: which buildings the marine bot commander takes for those of its own base.
-- The game goes by the name of the room the first Command Station stands in. In a small base, or one of
-- several rooms, a lab can stand in the next room: the commander then builds another one, again and again,
-- never upgrades the first and never gets past that step of its research. Here a building close to the base
-- counts too, when the room itself has none. TEH's own plan (MarineComPlan) does not go by rooms.
if not Server or not CreateMarineComSenses or not GetBaseUnitFromDoables
    or GetFileExists("lua/CNBalance/MarineComPlan.lua") then return end

local kNear = 23            -- as far as BuildRoom.lua looks for a place
local kNearGate = 18        -- the front has an Armory and a Phase Gate too: SiegeX's limit for the base's own

local function origin()
    local rules = GetGamerules()
    local team = rules and rules:GetTeam1()
    local point = team and team.startTechPoint
    return point and point:GetOrigin()
end

local function ofBase(ent, home)
    if not ent:GetIsAlive() or SiegeXPractice and SiegeXPractice.inside(ent) then return end
    local at = ent:GetOrigin()
    local far = (at - home):GetLength()
    if far <= ((ent:isa("Armory") or ent:isa("PhaseGate")) and kNearGate or kNear) then return far end
    -- The map's own place for factories can be further off.
    local spot = ent:isa("RoboticsFactory") and SiegeXFactorySpot and SiegeXFactorySpot(home)
    return spot and (at - spot):GetLength() <= 6 and far or nil
end

local function closest(list, techId)
    local home = origin()
    local found, best
    for _, ent in ipairs(home and list or {}) do
        local far = (not techId or ent:GetTechId() == techId) and ofBase(ent, home)
        if far and (not best or far < best) then found, best = ent, far end
    end
    return found
end

local kSenses =
{
    mainArmsLab = { "ArmsLab" },
    mainArmory = { "Armory" },
    mainAdvancedArmory = { "Armory", kTechId.AdvancedArmory },
    mainObservatory = { "Observatory" },
    mainPhaseGate = { "PhaseGate" },
    mainPrototypeLab = { "PrototypeLab" },
    mainExoPrototypeLab = { "PrototypeLab", kTechId.ExoPrototypeLab },
    mainRoboticsFactory = { "RoboticsFactory" },
    mainARCRoboticsFactory = { "RoboticsFactory", kTechId.ARCRoboticsFactory }
}

local stockSenses = CreateMarineComSenses
function CreateMarineComSenses(...)
    local senses = stockSenses(...)
    for name, what in pairs(kSenses) do
        local stock = senses.name2eval[name]
        if stock then
            senses:Add(name, function(db, player)
                return stock(db, player) or closest(GetEntitiesForTeam(what[1], kTeam1Index), what[2])
            end)
        end
    end
    return senses
end

-- The same for the building an upgrade is started at.
local stockUnit = GetBaseUnitFromDoables
function GetBaseUnitFromDoables(senses, brain, list, ...)
    local unit = stockUnit(senses, brain, list, ...)
    if unit or not list then return unit end
    return closest(list)
end
