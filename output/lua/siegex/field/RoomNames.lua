local F = SiegeXFieldBots
-- Restrict same-name lookups to alien bot decisions. Never apply the donor's
-- marine armory and phase gate rules to a human or to another commander plan.
local depth = 0
local function scoped(original)
    return function(self, ...)
        depth = depth + 1
        local ok, result, second, third = pcall(original, self, ...)
        depth = depth - 1
        if not ok then error(result, 0) end
        return result, second, third
    end
end

local function scopeMethod(class, method, isAlien)
    if not class or not class[method] then return end
    local original = class[method]
    local call = scoped(original)
    class[method] = function(self, ...)
        if kSiegeConfig.botRoomNames and isAlien(self, ...) then return call(self, ...) end
        return original(self, ...)
    end
end
scopeMethod(PlayerBot, "GenerateMove", function(bot) return F.alien(bot:GetPlayer()) end)
scopeMethod(AlienCommanderBrain, "Update", function(_, bot)
    return F.enabled() and SiegeXAlienBots and SiegeXAlienBots.active(bot:GetPlayer())
end)

local function GetRoomName(locationId)

    local location = locationId and locationId ~= Entity.invalidId and Shared.GetEntity(locationId)
    local name = location and location.GetName and location:GetName()
    return (name and name ~= "") and name or nil

end

local function Wrap(functionName, needsAlive, hasTechId)

    local stock = _G[functionName]
    if type(stock) ~= "function" then
        return
    end

    _G[functionName] = function(className, teamNumber, locationId, techId)

        local result = stock(className, teamNumber, locationId, techId)
        if depth == 0 or teamNumber ~= kTeam2Index or not locationId then
            return result
        end

        local name = GetRoomName(locationId)
        if not name then
            return result
        end

        local entityList = Shared.GetEntitiesWithClassname(className)
        for i = 0, entityList:GetSize() - 1 do

            local ent = entityList:GetEntityAtIndex(i)

            if ent and ent:isa("ScriptActor") and ent.locationId ~= locationId
                and HasMixin(ent, "Team") and ent:GetTeamNumber() == teamNumber
                and (not needsAlive or (HasMixin(ent, "Live") and ent:GetIsAlive()))
                and (not hasTechId or (HasMixin(ent, "Tech") and ent:GetTechId() == techId))
                and GetRoomName(ent.locationId) == name then

                result[#result + 1] = ent

            end

        end

        return result

    end

end

Wrap("GetEntitiesForTeamByLocation", false, false)
Wrap("GetEntitiesAliveForTeamByLocation", true, false)
Wrap("GetEntitiesAliveForTeamByLocationWithTechId", true, true)
