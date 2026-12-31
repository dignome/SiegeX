local F = SiegeXFieldBots
local kLists = { "kSkulkBrainObjectives", "kLerkBrainObjectives", "kFadeBrainObjectives", "kOnosBrainObjectives" }
local kCacheTime = 3            -- seconds a bot's chosen healer is kept
local kCandidates = 4           -- the nearest this many (straight line) are measured on foot
local chosen = { }              -- bot player id -> { time = , id = }

local function Walk(from, to)
    local points = PointArray()
    if not Pathing.GetPathPoints(from, to, points) or #points == 0 then
        return nil
    end
    local last = points[#points]
    if (last - to):GetLength() > 8 then
        return nil
    end
    local total, prev = 0, from
    for i = 1, #points do
        total = total + (points[i] - prev):GetLength()
        prev = points[i]
    end
    return total
end

local function GetHealer(player, hive)

    local now = Shared.GetTime()
    local kept = chosen[player:GetId()]
    if kept and now - kept.time < kCacheTime then
        local entity = Shared.GetEntity(kept.id)
        if entity and entity:GetIsAlive() and entity:GetTeamNumber() == player:GetTeamNumber()
            and (not entity.GetIsBuilt or entity:GetIsBuilt()) then return entity end
    end

    local origin = player:GetOrigin()
    local list = { }
    for _, crag in ipairs(GetEntitiesForTeam("Crag", player:GetTeamNumber())) do
        if crag:GetIsAlive() and (not crag.GetIsBuilt or crag:GetIsBuilt()) then
            list[#list + 1] = { entity = crag, straight = (crag:GetOrigin() - origin):GetLength() }
        end
    end
    for _, other in ipairs(GetEntitiesForTeam("Hive", player:GetTeamNumber())) do
        if other:GetIsAlive() and other:GetIsBuilt() then
            list[#list + 1] = { entity = other, straight = (other:GetOrigin() - origin):GetLength() }
        end
    end
    table.sort(list, function(a, b) return a.straight < b.straight end)

    local from = Pathing.GetClosestPoint(origin) or origin
    local best, bestWalk = hive, nil
    for i = 1, math.min(kCandidates, #list) do
        local target = Pathing.GetClosestPoint(list[i].entity:GetOrigin()) or list[i].entity:GetOrigin()
        local walk = Walk(from, target)
        if GetTunnelDistanceForAlien then
            local _, distance, _, entrance = GetTunnelDistanceForAlien(player, list[i].entity)
            if entrance and distance and distance > 0 and (not walk or distance < walk) then walk = distance end
        end
        if walk and (not bestWalk or walk < bestWalk) then
            best, bestWalk = list[i].entity, walk
        end
    end
    chosen[player:GetId()] = { time = now, id = best and best:GetId() or Entity.invalidId }
    return best
end

local function Wrap(name)

    local list = rawget(_G, name)
    if type(list) ~= "table" or rawget(list, "siegeXRetreatHeal") then
        return
    end
    rawset(list, "siegeXRetreatHeal", true)

    for index, create in ipairs(list) do
        if type(create) == "function" then
            list[index] = function(bot, ...)
                local action = create(bot, ...)
                if type(action) == "table" and action ~= kNilAction and action.hive and type(action.name) == "string"
                        and action.name:find("Retreat") then
                    local player = bot and bot.GetPlayer and bot:GetPlayer()
                    if kSiegeConfig.botRetreatToCrag and F.alien(player) then
                        local ok, healer = pcall(GetHealer, player, action.hive)
                        if ok and healer then
                            action.hive = healer
                        end
                    end
                end
                return action
            end
        end
    end
end
for _, name in ipairs(kLists) do Wrap(name) end
