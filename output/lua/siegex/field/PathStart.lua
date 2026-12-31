local F = SiegeXFieldBots
local kWrongStorey = 2.5
local kPathPointLift = 0.9          -- the engine lifts path points this far over the mesh
local kRings = { 1.5, 2.5, 3.5, 5 }
local kMaxTries = 10                -- ways asked for per repair
local kRetryAfter = 1.0             -- seconds before a bot that found nothing tries again
local kNoteEvery = 20

local stockGetPathPoints = BotPathing_GetPathPoints or function(_, from, to, points)
    return Pathing.GetPathPoints(from, to, points)
end

local failedAt = { }                -- player id -> time
local notedAt = { }
local inside = false

local function IsWalker(player)
    return player:isa("Marine") or player:isa("Exo") or player:isa("Onos") or player:isa("Gorge")
end

-- How far the way's first point is off the bot's level, if it starts on another storey.
local function GetWrongStorey(points, origin)

    if #points == 0 then
        return nil
    end

    local first = points[1]
    local rise = math.abs(first.y - kPathPointLift - origin.y)

    if rise > kWrongStorey and (first - origin):GetLengthXZ() < rise then
        return rise, first.y - kPathPointLift > origin.y
    end

    return nil

end

-- Walkable floor on the level of "origin" near the given spot, or nil.
local function GetFloor(spot, origin)

    local query = Vector(spot.x, origin.y + 0.37, spot.z)
    local found = Pathing.GetClosestPoint(query)

    if not found or (found - query):GetLength() < 0.001 or (found - query):GetLengthXZ() > 1.0 or math.abs(found.y - origin.y) > 1.2 then
        return nil
    end

    return found

end

local function Repair(player, from, to, pointsOut, infoOut)

    local origin = player:GetOrigin()
    if (from - origin):GetLength() > 2.5 then
        return nil
    end

    local rise, over = GetWrongStorey(pointsOut, origin)
    if not rise then
        return nil
    end

    local id = player:GetId()
    local now = Shared.GetTime()
    if failedAt[id] and now - failedAt[id] < kRetryAfter then
        return nil
    end

    local tries = 0

    for _, radius in ipairs(kRings) do

        for step = 1, 8 do

            local angle = step * math.pi / 4
            local floor = GetFloor(Vector(origin.x + math.cos(angle) * radius, origin.y, origin.z + math.sin(angle) * radius), origin)

            if floor then

                -- Reserve a restoration query before modifying the caller's buffer.
                if not F.probe(player,tries==0 and 2 or 1) then
                    if tries==0 then return nil end
                    return stockGetPathPoints(player,from,to,pointsOut,infoOut)
                end
                tries = tries + 1

                local reachable = stockGetPathPoints(player, floor, to, pointsOut, infoOut)

                if #pointsOut > 0 and not GetWrongStorey(pointsOut, floor) then

                    failedAt[id] = nil

                    if kSiegeConfig.botFieldLog and now - (notedAt[id] or -1000) > kNoteEvery then
                        notedAt[id] = now
                        Shared.Message(string.format("[SiegeX field] %s: the way of %s at %.1f %.1f %.1f began %.1f m %s it (it stands in a hole of the mesh); taken from the floor %.1f m beside it instead",
                            player:GetTeamNumber() == kTeam2Index and "aliens" or "marines", player:GetName(),
                            origin.x, origin.y, origin.z, rise, over and "over" or "under", (floor - origin):GetLengthXZ()))
                    end

                    return reachable

                end

                if tries >= kMaxTries then
                    break
                end

            end

        end

        if tries >= kMaxTries then
            break
        end

    end

    -- Nothing better: the engine's own way again.
    failedAt[id] = now
    if tries==0 then return nil end
    return stockGetPathPoints(player, from, to, pointsOut, infoOut)

end

if BotPathing_GetPathPoints then
    function BotPathing_GetPathPoints(player, from, to, pointsOut, infoOut)

        local reachable = stockGetPathPoints(player, from, to, pointsOut, infoOut)

        if inside or kSiegeConfig.botPathStart == false or not F.alien(player) or not from or not to or not pointsOut then
            return reachable
        end

        inside = true
        local ok, repaired = pcall(function()

            if not player.GetIsAlive or not player:GetIsAlive() or not IsWalker(player) then
                return nil
            end

            if player.GetIsOnGround and not player:GetIsOnGround() then
                return nil
            end

            return Repair(player, from, to, pointsOut, infoOut)

        end)
        inside = false

        if ok and repaired ~= nil then
            return repaired
        end

        return reachable

    end
elseif BotMotion.GetOptimalMoveDirection then
    -- TEH builds PointArray directly, without the build 347 path helper.
    local original = BotMotion.GetOptimalMoveDirection
    function BotMotion:GetOptimalMoveDirection(from, to)
        local previous = self.currPathPoints
        original(self, from, to)
        local path = self.currPathPoints
        local player = self.bot and self.bot:GetPlayer()
        if path and path ~= previous and kSiegeConfig.botPathStart and F.alien(player)
            and IsWalker(player) and (not player.GetIsOnGround or player:GetIsOnGround()) then
            if Repair(player, from, to, path) and #path > 0 then
                self.currPathPointsIt = 1
                self.currMoveDir = (path[1] - from):GetUnit()
            end
        end
    end
end
