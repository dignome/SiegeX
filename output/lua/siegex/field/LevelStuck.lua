local F = SiegeXFieldBots
if not Server or not BotMotion or not BotMotion.OnGenerateMove or kSiegeConfig.botLevelStuck == false then
    return
end

local kFloorGap = 2.5           -- metres up or down beyond which no jump reaches the target
local kMovedWindow = 0.6        -- seconds over which the bot has to have moved ...
local kMovedDistance = 0.4      -- ... at least this far to count as moving
local kNoteEvery = 20

local lastNote = { }

local function IsGroundMover(player)
    return player:isa("Onos") or player:isa("Gorge") or player:isa("Marine") or player:isa("Exo")
end

local function Note(player, gap, target)
    if not kSiegeConfig.botFieldLog then
        return
    end
    local id, now = player:GetId(), Shared.GetTime()
    if now - (lastNote[id] or -math.huge) < kNoteEvery then
        return
    end
    lastNote[id] = now
    local location = GetLocationForPoint and GetLocationForPoint(player:GetOrigin())

    -- The way there, as the bot's own path finding has it: does it get to the target at all, or
    -- does it end short of it (under it)? Told with the line, to tell a bot passing under its goal
    -- from one whose path ends there.
    local way = ""
    if target and Pathing and Pathing.GetPathPoints then
        local ok, text = pcall(function()
            local origin = player:GetOrigin()
            local points = PointArray()
            local found = Pathing.GetPathPoints(origin, target, points)
            local count = #points
            if not found or count == 0 then
                return "no way found"
            end
            local length, last = 0, origin
            for i = 1, count do
                length = length + (points[i] - last):GetLength()
                last = points[i]
            end
            local short = (last - target):GetLengthXZ()
            local dy = target.y - last.y
            if short > 1.5 or math.abs(dy) > 2 then
                return string.format("its way ENDS SHORT of the target: %d m long, ends at %.1f %.1f %.1f, %.0f m aside and %.0f m %s it",
                    length, last.x, last.y, last.z, short, math.abs(dy), dy > 0 and "under" or "over")
            end
            return string.format("its way reaches the target, %d m long", length)
        end)
        way = ok and text or ""
    end

    local targetLocation = target and GetLocationForPoint and GetLocationForPoint(target)

    Shared.Message(string.format("[SiegeX field] %s: %s (%s) keeps to its path under its target (%.0f m %s) in %s%s%s",
        player:GetTeamNumber() == kTeam2Index and "aliens" or "marines", player:GetName(), player:GetClassName(),
        math.abs(gap), gap > 0 and "up" or "down", location and location:GetName() ~= "" and location:GetName() or "no room",
        target and string.format("; target %.1f %.1f %.1f (%s)", target.x, target.y, target.z,
            targetLocation and targetLocation:GetName() ~= "" and targetLocation:GetName() or "no room") or "",
        way ~= "" and ("; " .. way) or ""))
end

-- A bot that fell off its way keeps the old path (2026-12-11, sg_siege2k4 Lava Room: a marine
-- that dropped off the walkway ran to and fro on the floor under the path point it had been
-- walking to, 6 m overhead, for a minute; the stock code only works out a new path when the old
-- one is used up). A walking bot on the ground whose current path point lies more than
-- kStalePathGap above or below it, and less than that to the side, gets a new path.
local kStalePathGap = 2.5
local kStalePathEvery = 1.0
local kPathPointLift = 0.9          -- the engine lifts path points this far over the mesh

local function CheckStalePath(motion, player)

    local path, index = motion.currPathPoints, motion.currPathPointsIt
    if not path or not index or #path == 0 or not IsGroundMover(player) then
        return
    end

    if player.GetIsOnGround and not player:GetIsOnGround() then
        return
    end

    local now = Shared.GetTime()
    if motion.siegeStaleCheck and now - motion.siegeStaleCheck < kStalePathEvery then
        return
    end
    motion.siegeStaleCheck = now

    local point = path[math.min(index, #path)]
    local origin = player:GetOrigin()
    local rise = math.abs(point.y - kPathPointLift - origin.y)

    if rise > kStalePathGap and (point - origin):GetLengthXZ() < rise then
        motion.forcePathRegen = true
        if kSiegeConfig.botFieldLog and now - (motion.siegeStaleNote or -100) > 20 then
            motion.siegeStaleNote = now
            Shared.Message(string.format("[SiegeX field] %s: %s is off its path (the next point is %.1f m %s it); a new path is worked out",
                player:GetTeamNumber() == kTeam2Index and "aliens" or "marines", player:GetName(), rise,
                point.y - kPathPointLift > origin.y and "over" or "under"))
        end
    end

end

local originalOnGenerateMove = BotMotion.OnGenerateMove

function BotMotion:OnGenerateMove(player)
    if not kSiegeConfig.botLevelStuck or not F.alien(player) then return originalOnGenerateMove(self, player) end
    pcall(CheckStalePath, self, player)

    local skip = false

    local ok = pcall(function()
        local target = self.desiredMoveTarget
        if not target or not player or not player:GetIsAlive() or not IsGroundMover(player) then
            self.levelWatchPos = nil
            return
        end
        local origin = player:GetOrigin()
        local now = Shared.GetTime()

        -- moving? (the bot's position a short while ago)
        if not self.levelWatchPos or now - self.levelWatchTime >= kMovedWindow then
            self.levelMoved = self.levelWatchPos ~= nil and (origin - self.levelWatchPos):GetLength() >= kMovedDistance
            self.levelWatchPos, self.levelWatchTime = Vector(origin), now
        end

        local gap = target.y - origin.y
        local sideways = (target - origin):GetLengthXZ()
        if math.abs(gap) > kFloorGap and math.abs(gap) > sideways and self.levelMoved then
            skip = true
            Note(player, gap, target)
        end
    end)

    if not ok or not skip then
        return originalOnGenerateMove(self, player)
    end

    -- Only for this move: the stock "under the target, jump about" check is left out, and a
    -- jump-about it started a moment ago ends.
    local ignore = self.ignoreStuck
    self.ignoreStuck = true
    if self.unstuckUntil and self.unstuckUntil > Shared.GetTime() then
        self.unstuckUntil = 0
    end
    local results = { pcall(originalOnGenerateMove, self, player) }
    self.ignoreStuck = ignore
    if not results[1] then
        error(results[2], 0)
    end
    return unpack(results, 2)

end
