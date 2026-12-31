-- The Drone Carrier, a marine air defence unit, and its drones. From SiegeX++.
--
--   * An admin puts one down with !sxspawn drone. The Robotics Factory does not build it unless another mod
--     asks for that (Settings.lua). It hovers, and a commander can send it about (Move, Stop).
--   * A carrier has landing pads for four drones; droneDocked (2) of them are in use.
--   * When a Lerk or a Fade that is off the ground comes within droneRange of the carrier, in
--     plain sight of it, a docked drone takes off and flies at it. Within droneBlastRange of its
--     target the drone blows up and damages every alien close by.
--   * A drone that loses its target (dead, hidden behind a wall for a moment too long, or further
--     from the carrier than droneLeash) circles where it is for dronePatrol seconds, taking a new
--     target if one shows, then flies home, lands and recharges for droneRecharge seconds.
--   * The way home is the way it came: in the air it notes where it has been, and flies that back,
--     cutting across wherever it can see a nearer stretch of it (or its pad).
--   * Drones in the air can be shot or bitten down. A drone that is lost is replaced on its pad
--     droneRebuild seconds later, for nothing. Docked drones take no damage; they go with the
--     carrier.
--
--   * A marine can fly a drone himself (Pilot.lua has his side of it: the keys, the
--     camera, the words on the screen). Standing by a carrier and looking at it, he presses Use:
--     a docked drone that is ready takes off and is his. He stands where he is, sees through
--     the drone and steers it with his movement keys and the mouse, no further than
--     dronePilotRange from himself and for dronePilotTime seconds at most. Use arms the warhead:
--     armed, the drone blows up on touching an enemy and when it is shot down. Use again blows
--     it up where it is. Reload lets it go: it flies home. He loses it too when he dies.
--     The carrier stays where it is meanwhile, and goes on with its orders afterwards.
--
-- The numbers are in Settings.lua. The models are made by source/models/make_drone_carrier.py; the drone has a
-- skeleton and an animation of its own (its rotors).
--
-- This file runs after lua/MAC.lua, which has loaded the mixins used here.

Script.Load("lua/siegex/carrier/Settings.lua")
Script.Load("lua/siegex/Lifetime.lua")



Script.Load("lua/ScriptActor.lua")
Script.Load("lua/Mixins/ModelMixin.lua")

local kA = SiegeXCarrier

-- Where the landing pads are on the carrier (source/models/make_drone_carrier.py, PADS), and how
-- far above a pad a docked drone's middle is.
local kPads = { Vector(-0.40, 0.63, 0.12), Vector(0.40, 0.63, 0.12), Vector(-0.40, 0.63, -0.62), Vector(0.40, 0.63, -0.62) }
local kDockHeight = 0.08
local kThrusters = { Vector(-1.08, -0.05, -0.86), Vector(1.08, -0.05, -0.86), Vector(-1.08, -0.05, 0.86), Vector(1.08, -0.05, 0.86) }

-- What stops a drone, and hides a target from it, besides the level itself: every kind of shut door and cover.
local kSolid = { "FuncDoor", "SiegeBreakableDoor", "SXBreakable", "Door" }
local function PassesDrone(entity)
    for _, name in ipairs(kSolid) do
        if entity and entity:isa(name) then return false end
    end
    return true
end

local function GetDroneTargetClasses()
    return kA.droneTargets or { "Lerk", "Fade" }
end

-- ---------------------------------------------------------------------------------------------
-- The drone
-- ---------------------------------------------------------------------------------------------

-- How far a carrier's model stands above or below its place just now: it rides its thrusters, a slow
-- rise and fall for the eye only. The drones on its pads are drawn with the same.
local function GetCarrierBob(carrierId)
    return math.sin(Shared.GetTime() * 1.7 + carrierId) * 0.035
end

class 'SiegeDrone' (ScriptActor)

SiegeDrone.kMapName = "siege_drone"
SiegeDrone.kModelName = PrecacheAsset("models/siege/siege_drone.model")
SiegeDrone.kAnimationGraph = PrecacheAsset("models/siege/siege_drone.animation_graph")

SiegeDrone.kState = enum( { 'Docked', 'Launching', 'Chasing', 'Patrol', 'Returning', 'Piloted' } )

local droneNetworkVars =
{
    flying = "boolean",
    carrierId = "entityid",     -- the carrier it belongs to
    pilotId = "entityid",       -- the marine who flies it, if one does
    armed = "boolean",          -- its warhead is live (a piloted drone's only)
    ready = "boolean",          -- on its pad and recharged: a marine could take it
    fusing = "boolean",         -- its pilot has set it off: it hangs where it is and blows up in dronePilotFuse seconds
}

AddMixinNetworkVars(BaseModelMixin, droneNetworkVars)
AddMixinNetworkVars(ModelMixin, droneNetworkVars)
AddMixinNetworkVars(LiveMixin, droneNetworkVars)
AddMixinNetworkVars(GameEffectsMixin, droneNetworkVars)
AddMixinNetworkVars(TeamMixin, droneNetworkVars)

function SiegeDrone:OnCreate()

    ScriptActor.OnCreate(self)

    InitMixin(self, BaseModelMixin)
    InitMixin(self, ModelMixin)
    InitMixin(self, LiveMixin)
    InitMixin(self, GameEffectsMixin)
    InitMixin(self, TeamMixin)
    InitMixin(self, DamageMixin)
    InitMixin(self, EntityChangeMixin)

    self.flying = false
    self.carrierId = Entity.invalidId
    self.pilotId = Entity.invalidId
    self.armed = false
    self.ready = false
    self.fusing = false

    self:SetUpdates(true, kRealTimeUpdateRate)
    self:SetLagCompensated(true)
    self:SetPhysicsType(PhysicsType.Kinematic)
    self:SetPhysicsGroup(PhysicsGroup.SmallStructuresGroup)

end

function SiegeDrone:OnInitialized()

    ScriptActor.OnInitialized(self)

    self:SetModel(SiegeDrone.kModelName, SiegeDrone.kAnimationGraph)

    if Server then
        self.state = SiegeDrone.kState.Docked
        self.readyAt = 0
    end

end

if Client then

    -- On its pad it rises and falls with the carrier; taking off and landing that eases out and in.
    function SiegeDrone:OnAdjustModelCoords(modelCoords)

        local now = Shared.GetTime()
        local wanted = (self.flying or self.carrierId == Entity.invalidId) and 0 or 1
        local step = (now - (self.bobTime or now)) / 0.5
        local share = self.bobShare or wanted

        share = share < wanted and math.min(wanted, share + step) or math.max(wanted, share - step)
        self.bobShare, self.bobTime = share, now

        if share > 0 and self.carrierId ~= Entity.invalidId then
            modelCoords.origin = modelCoords.origin + Vector(0, GetCarrierBob(self.carrierId) * share, 0)
        end

        return modelCoords

    end

end

function SiegeDrone:GetReceivesStructuralDamage()
    return false
end

-- On its pad a drone is part of the carrier.
function SiegeDrone:GetCanTakeDamageOverride()
    return self.flying == true
end

function SiegeDrone:GetDestroyOnKill()
    return true
end

function SiegeDrone:GetSendDeathMessageOverride()
    return false
end

function SiegeDrone:GetDeathIconIndex()
    return kDeathMessageIcon.Mine
end

function SiegeDrone:GetDamageType()
    return kDamageType.Normal
end

function SiegeDrone:GetShowHitIndicator()
    return true
end

function SiegeDrone:GetEngagementPointOverride()
    return self:GetOrigin()
end

function SiegeDrone:OnKill()

    self:TriggerEffects("siege_drone_death")

    -- Shot down with its warhead live: it goes off.
    if Server and self.armed then
        self.armed = false
        self:Blast()
    end

end

if Server then

    function SiegeDrone:SetCarrier(carrier, slot)
        self.carrierId = carrier:GetId()
        self.slot = slot
    end

    function SiegeDrone:GetCarrier()

        local carrier = self.carrierId ~= Entity.invalidId and Shared.GetEntity(self.carrierId)
        if carrier and carrier:isa("DroneCarrier") and carrier:GetIsAlive() then
            return carrier
        end

        return nil

    end

    function SiegeDrone:GetIsReady()
        return self.state == SiegeDrone.kState.Docked and Shared.GetTime() >= (self.readyAt or 0)
    end

    function SiegeDrone:GetTargetId()
        if self.state == SiegeDrone.kState.Launching or self.state == SiegeDrone.kState.Chasing then
            return self.targetId
        end
        return nil
    end

    function SiegeDrone:Launch(target)

        local now = Shared.GetTime()

        self.state = SiegeDrone.kState.Launching
        self.targetId = target:GetId()
        self.launchUntil = now + (kA.droneLaunchTime or 0.5)
        self.flightEnds = now + (kA.droneFlightTime or 25)
        self.lastSeen = now
        self.flying = true

        self:TriggerEffects("siege_drone_launch")

    end

    local function GetAimPoint(target)

        if target.GetEngagementPoint then
            return target:GetEngagementPoint()
        end

        return target:GetOrigin()

    end

    -- Level geometry, doors and breakable covers stop a drone; players and structures do not.
    local DroneFilter = PassesDrone

    local function GetBlocked(from, to)
        local trace = Shared.TraceRay(from, to, CollisionRep.Damage, PhysicsMask.Bullets, DroneFilter)
        return trace.fraction < 1, trace
    end

    -- One step towards the goal. Slides along what is in the way. Returns how far it is to the goal.
    -- byHand (a marine flies it): it never goes faster along a wall than the part of its move
    -- that runs along that wall, and stops when it is pushed more or less straight at one. Left
    -- to itself a drone slides along at full speed, which gets it round corners but would throw
    -- a pilot sideways whenever he flew at a wall, a floor or a ceiling.
    function SiegeDrone:FlyTowards(goal, speed, deltaTime, byHand)

        local origin = self:GetOrigin()
        local to = goal - origin
        local distance = to:GetLength()

        if distance < 0.02 then
            return distance
        end

        local direction = to / distance
        local step = math.min(distance, speed * deltaTime)

        local blocked, trace = GetBlocked(origin, origin + direction * (step + 0.45))
        if blocked then

            local normal = trace.normal
            local slide = direction - normal * direction:DotProduct(normal)
            local along = slide:GetLength()

            if byHand and along < 0.5 then

                -- More at the wall than along it: it stops there.
                step = 0

            elseif along > 0.05 then

                slide:Normalize()

                if byHand then
                    step = step * along
                end

                if GetBlocked(origin, origin + slide * (step + 0.45)) then
                    step = 0
                else
                    direction = slide
                end

            else
                step = 0
            end

        end

        if step > 0 then
            self:SetOrigin(origin + direction * step)
        end

        local angles = Angles(0, 0, 0)
        angles.yaw = GetYawFromVector(direction)
        angles.pitch = Clamp(GetPitchFromVector(direction), -0.6, 0.6)
        self:SetAngles(angles)

        return distance - step

    end

    -- Above its pad: where the way home ends and the landing begins.
    local function GetHome(self, carrier)
        return carrier:GetPadCoords(self.slot).origin + Vector(0, 0.7, 0)
    end

    -- In the air it notes where it has been, a point a metre. self.trail runs from the pad to the
    -- drone; a carrier that moves meanwhile adds its own way at the front.
    function SiegeDrone:NoteTrail(carrier)

        local home = GetHome(self, carrier)
        local trail = self.trail

        if not trail then
            trail = { home }
            self.trail = trail
        end

        if (home - trail[1]):GetLength() >= 1 then

            table.insert(trail, 1, home)
            if self.trailAt then
                self.trailAt = self.trailAt + 1
            end

        end

        if self.state ~= SiegeDrone.kState.Returning then

            local origin = self:GetOrigin()
            if (origin - trail[#trail]):GetLength() >= 1 then
                trail[#trail + 1] = Vector(origin)
            end

        end

    end

    -- Is there room for a drone all the way? (Its middle, both sides, above and below.)
    local function GetWayIsClear(from, to)

        if GetBlocked(from, to) then
            return false
        end

        local way = to - from
        local side = Vector(-way.z, 0, way.x)
        local length = side:GetLength()
        side = length > 0.01 and side * (0.32 / length) or Vector(0.32, 0, 0)

        for _, offset in ipairs({ side, side * -1, Vector(0, 0.15, 0), Vector(0, -0.15, 0) }) do
            if GetBlocked(from + offset, to + offset) then
                return false
            end
        end

        return true

    end

    -- One step along the way home. Returns true when it is over its pad, false when there is no getting on.
    function SiegeDrone:FlyHome(carrier, now, deltaTime)

        local trail = self.trail
        local origin = self:GetOrigin()
        local home = GetHome(self, carrier)
        local at = math.min(self.trailAt or #trail, #trail)         -- the point it flies to; 0: home

        -- What it has reached is behind it.
        while at > 0 and (trail[at] - origin):GetLength() <= 0.8 do
            at = at - 1
        end

        -- A nearer stretch in sight: the pad itself, or else the point furthest along the way.
        if at > 0 and now >= (self.nextShortcut or 0) then

            self.nextShortcut = now + 0.2

            if GetWayIsClear(origin, home) then
                at = 0
            else

                for part = 0, 4 do

                    local index = math.max(1, math.floor(at * part / 5))
                    if index < at and GetWayIsClear(origin, trail[index]) then
                        at = index
                        break
                    end

                end

            end

        end

        local goal = at > 0 and trail[at] or home
        local distance = (goal - origin):GetLength()

        -- Getting on? The next point, or nearer to this one than ever.
        if at ~= self.trailAt or not self.trailBest or distance < self.trailBest - 0.15 then
            self.trailBest = distance
            self.trailMoved = now
        end

        self.trailAt = at

        if at == 0 and distance <= 0.35 then
            return true
        end

        local still = now - self.trailMoved
        local speed = kA.droneReturnSpeed or 9

        if still > 3 then
            return false
        end

        if still > 0.6 then

            local blocked, trace = GetBlocked(origin, goal)
            local door = blocked and trace.entity ~= nil

            if not door and distance <= 2.5 then

                -- Caught on an edge a step away from a place it has been: past it.
                self:SetOrigin(origin + (goal - origin) * math.min(1, speed * 0.5 * deltaTime / distance))
                return nil

            elseif distance > 2.5 and now >= (self.nextRejoin or 0) then

                -- Caught on a short cut: back to the nearest place it has been.
                self.nextRejoin = now + 1
                self.nextShortcut = now + 1.5

                local best, bestDistance
                for index, point in ipairs(trail) do

                    local away = (point - origin):GetLength()
                    if (not best or away < bestDistance) and not GetBlocked(origin, point) then
                        best, bestDistance = index, away
                    end

                end

                if best and best ~= at then
                    self.trailAt = best
                    self.trailBest = nil
                    return nil
                end

            end

        end

        self:FlyTowards(goal, speed, deltaTime)
        return nil

    end

    function SiegeDrone:Blast()

        local origin = self:GetOrigin()
        local radius = kA.droneBlastRadius or 4

        local hit = GetEntitiesWithMixinForTeamWithinRange("Live", GetEnemyTeamNumber(self:GetTeamNumber()), origin, radius)

        -- Structures take droneStructureDamage in full, wherever in the blast they stand. A
        -- living thing the drone went off right against (within droneDirectRange of it: a direct
        -- hit) takes droneDirectDamage in full (about half a fully upgraded Skulk). All
        -- else the usual blast, less with distance.
        local structureDamage = tonumber(kA.droneStructureDamage) or 0
        local directDamage = tonumber(kA.droneDirectDamage) or 0
        local directRange = tonumber(kA.droneDirectRange) or 1.5
        local others = { }

        for _, entity in ipairs(hit) do

            local isStructure = structureDamage > 0 and not entity:isa("Player")
                and entity.GetReceivesStructuralDamage and entity:GetReceivesStructuralDamage()

            if isStructure then
                if entity:GetIsAlive() then
                    self:DoDamage(structureDamage, entity, entity:GetOrigin(), GetNormalizedVector(entity:GetOrigin() - origin), "none")
                end
            else

                -- (Measured to its feet and to its middle, whichever is nearer.)
                local middle = entity.GetEngagementPoint and entity:GetEngagementPoint() or entity:GetOrigin()
                local distance = math.min((entity:GetOrigin() - origin):GetLength(), (middle - origin):GetLength())

                if directDamage > 0 and distance <= directRange and entity:GetIsAlive() then
                    self:DoDamage(directDamage, entity, middle, GetNormalizedVector(middle - origin), "none")
                else
                    others[#others + 1] = entity
                end

            end

        end

        RadiusDamage(others, origin, radius, kA.droneDamage or 50, self)

        self:TriggerEffects("siege_drone_explode")

    end

    function SiegeDrone:Explode()

        self.armed = false
        self:Blast()
        DestroyEntity(self)

    end

    -- ---- flown by a marine ----

    function SiegeDrone:GetPilot()

        local pilot = self.pilotId ~= Entity.invalidId and Shared.GetEntity(self.pilotId)
        if pilot and pilot:isa("Marine") and pilot:GetIsAlive() and pilot.siegeDroneId == self:GetId()
            and pilot:GetTeamNumber() == self:GetTeamNumber() then
            return pilot
        end

        return nil

    end

    function SiegeDrone:StartPilot(player)

        local now = Shared.GetTime()

        self.state = SiegeDrone.kState.Piloted
        self.targetId = nil
        self.pilotId = player:GetId()
        self.armed = false
        self.flying = true
        self.launchUntil = now + (kA.droneLaunchTime or 0.5)
        self.pilotEnds = now + (kA.dronePilotTime or 45)
        self.pilotControl = nil
        self.nextTouch = 0

        player.siegeDroneId = self:GetId()

        self:TriggerEffects("siege_drone_launch")

    end

    -- The marine lets go of it, or is gone: it flies home (with its warhead off).
    function SiegeDrone:EndPilot()

        local pilot = self.pilotId ~= Entity.invalidId and Shared.GetEntity(self.pilotId)
        if pilot and pilot.siegeDroneId == self:GetId() then
            pilot.siegeDroneId = nil
            if pilot.ConfigureRelevancy then
                pilot:ConfigureRelevancy(Vector(0, 0, 0), 0)
            end
        end

        self.pilotId = Entity.invalidId
        self.armed = false
        self.fusing = false
        self.pilotControl = nil

        if self.state == SiegeDrone.kState.Piloted then
            self:StartReturn()
        end

    end

    -- What the pilot's keys and mouse say (Pilot.lua sends it many times a second).
    function SiegeDrone:SetPilotControl(side, forward, up, yaw, pitch)

        -- They come from a client: only real numbers may reach the drone's position.
        for index = 1, 5 do
            local value = select(index, side, forward, up, yaw, pitch)
            if type(value) ~= "number" or value ~= value or math.abs(value) > 1000 then
                return
            end
        end

        self.pilotControl = { side = Clamp(side, -1, 1), forward = Clamp(forward, -1, 1), up = Clamp(up, -1, 1),
                              yaw = yaw, pitch = Clamp(pitch, -1.4, 1.4), time = Shared.GetTime() }

    end

    -- Use: the first arms it, the next blows it up.
    function SiegeDrone:PilotUse()

        if self.state ~= SiegeDrone.kState.Piloted or Shared.GetTime() < (self.launchUntil or 0) then
            return
        end

        if not self.armed then
            self.armed = true
            self:TriggerEffects("siege_drone_arm")
        elseif not self.fusing then

            -- Set off by hand: it stops where it is and goes off a moment later, so that the
            -- pilot's picture can pull back and show it (Pilot.lua). Touching an enemy
            -- and being shot down still set it off at once.
            local fuse = tonumber(kA.dronePilotFuse) or 1

            if fuse > 0 then
                self.fusing = true
                self.fuseAt = Shared.GetTime() + fuse
                self:TriggerEffects("siege_drone_arm")
            else
                self:Explode()
            end

        end

    end

    function SiegeDrone:UpdatePiloted(pilot, now, deltaTime)

        -- The pilot is sent what is round the drone, not what is round himself: it flies
        -- further than the game sends a player things (40 m).
        if pilot.ConfigureRelevancy then
            pilot:ConfigureRelevancy(self:GetOrigin() - pilot:GetOrigin(), 0)
        end

        if now < self.launchUntil then
            self:SetOrigin(self:GetOrigin() + Vector(0, (kA.droneLaunchSpeed or 2.5) * deltaTime, 0))
            return
        end

        -- Set off: it hangs there until it blows up.
        if self.fusing then
            if now >= (self.fuseAt or 0) then
                self:Explode()
            end
            return
        end

        local control = self.pilotControl
        if control and now - control.time < 0.5 then

            -- Which way is forward: the way the marine himself looks, as the server has it.
            -- That is the very view his picture is drawn with, so the keys cannot come apart
            -- from what he sees. (The angles sent along with the keys did: W went sideways.)
            local viewAngles = pilot.GetViewAngles and pilot:GetViewAngles()
            local lookYaw = viewAngles and viewAngles.yaw or control.yaw
            local lookPitch = viewAngles and viewAngles.pitch or control.pitch

            if kA.dronePilotDebug and now >= (self.nextSteerNote or 0) and (control.side ~= 0 or control.forward ~= 0) then
                self.nextSteerNote = now + 2
                Shared.Message(string.format("[siege] drone steering: keys side %.1f forward %.1f; view yaw %.2f pitch %.2f; sent yaw %.2f pitch %.2f",
                    control.side, control.forward, lookYaw, lookPitch, control.yaw or 0, control.pitch or 0))
            end

            local look = Angles(lookPitch, lookYaw, 0)
            local coords = look:GetCoords()
            local wish = coords.xAxis * control.side + coords.zAxis * control.forward + Vector(0, control.up, 0)
            local push = wish:GetLength()

            if push > 0.05 then

                wish = wish / push
                push = math.min(1, push)

                -- No further from the pilot than dronePilotRange: there it only moves nearer.
                local origin = self:GetOrigin()
                local away = origin - pilot:GetOrigin()
                local tooFar = away:GetLength() >= (kA.dronePilotRange or 35) and wish:DotProduct(away) > 0

                if not tooFar then
                    self:FlyTowards(origin + wish * 5, (kA.dronePilotSpeed or 9) * push, deltaTime, true)
                end

            end

            -- It looks where the pilot looks, and banks into a sideways move.
            self:SetAngles(Angles(Clamp(lookPitch, -0.6, 0.6), lookYaw, control.side * (kA.dronePilotBank or 0.35)))

        end

        -- Armed, it goes off on touching an enemy.
        if self.armed and now >= (self.nextTouch or 0) then

            self.nextTouch = now + 0.1

            local near = GetEntitiesWithMixinForTeamWithinRange("Live", GetEnemyTeamNumber(self:GetTeamNumber()),
                self:GetOrigin(), kA.dronePilotTouch or 1.5)

            for _, entity in ipairs(near) do
                if entity:GetIsAlive() then
                    self:Explode()
                    return
                end
            end

        end

    end

    function SiegeDrone:StartPatrol()

        self.state = SiegeDrone.kState.Patrol
        self.targetId = nil
        self.patrolCentre = self:GetOrigin()
        self.patrolUntil = Shared.GetTime() + (kA.dronePatrol or 4)
        self.nextLook = 0

    end

    function SiegeDrone:StartReturn()

        local now = Shared.GetTime()

        self.state = SiegeDrone.kState.Returning
        self.targetId = nil
        self.trailAt, self.trailBest, self.trailMoved = nil, nil, now
        self.nextShortcut, self.nextRejoin, self.landing = 0, 0, nil

        -- Time enough for the whole way back.
        self.returnBy = now + (kA.droneReturnTime or 10) + #(self.trail or { }) * 1.3 / (kA.droneReturnSpeed or 9)

    end

    function SiegeDrone:OnDestroy()

        -- Its pilot is free again.
        local pilot = self.pilotId and self.pilotId ~= Entity.invalidId and Shared.GetEntity(self.pilotId)
        if pilot and pilot.siegeDroneId == self:GetId() then
            pilot.siegeDroneId = nil
            if Server and pilot.ConfigureRelevancy then

                -- His screen stays on the blast for a moment (Pilot.lua, dronePilotWatch),
                -- so he is still sent what is there until that is over.
                local watch = tonumber(kA.dronePilotWatch) or 1

                if watch > 0 and pilot.AddTimedCallback then

                    pilot:ConfigureRelevancy(self:GetOrigin() - pilot:GetOrigin(), 0)
                    pilot:AddTimedCallback(function(player)
                        if not player.siegeDroneId and player.ConfigureRelevancy then
                            player:ConfigureRelevancy(Vector(0, 0, 0), 0)
                        end
                        return false
                    end, watch + 0.3)

                else
                    pilot:ConfigureRelevancy(Vector(0, 0, 0), 0)
                end

            end
        end

        ScriptActor.OnDestroy(self)

    end

    function SiegeDrone:Dock(carrier)

        self.state = SiegeDrone.kState.Docked
        self.targetId = nil
        self.flying = false
        self.trail, self.trailAt, self.landing = nil, nil, nil
        self.readyAt = Shared.GetTime() + (kA.droneRecharge or 6)
        self:SetCoords(carrier:GetPadCoords(self.slot))

        self:TriggerEffects("siege_drone_dock")

    end

    function SiegeDrone:OnUpdate(deltaTime)

        ScriptActor.OnUpdate(self, deltaTime)

        if not self:GetIsAlive() then
            return
        end

        local carrier = self:GetCarrier()
        if not carrier then

            -- No carrier, no drone.
            self.flying = true
            self:Kill()
            return

        end

        self.ready = self:GetIsReady() and not carrier.rolloutSourceFactory

        if self.state ~= SiegeDrone.kState.Docked then
            self:NoteTrail(carrier)
        end

        if self.state == SiegeDrone.kState.Piloted then

            local pilot = self:GetPilot()
            if not pilot or Shared.GetTime() >= (self.pilotEnds or 0) then
                self:EndPilot()
            else
                self:UpdatePiloted(pilot, Shared.GetTime(), deltaTime)
            end

            return

        end

        local state = self.state
        local now = Shared.GetTime()
        local kState = SiegeDrone.kState

        if state == kState.Docked then

            self:SetCoords(carrier:GetPadCoords(self.slot))

        elseif state == kState.Launching then

            self:SetOrigin(self:GetOrigin() + Vector(0, (kA.droneLaunchSpeed or 2.5) * deltaTime, 0))

            if now >= self.launchUntil then
                self.state = kState.Chasing
            end

        elseif state == kState.Chasing then

            local target = self.targetId and Shared.GetEntity(self.targetId)
            local valid = target and target:isa("Player") and target:GetIsAlive() and GetAreEnemies(self, target)
                and (target:GetOrigin() - carrier:GetOrigin()):GetLength() <= (kA.droneLeash or 35)

            if valid then

                local aim = GetAimPoint(target)

                if not self.nextSight or now >= self.nextSight then

                    self.nextSight = now + 0.25
                    if not GetBlocked(self:GetOrigin(), aim) then
                        self.lastSeen = now
                    end

                end

                if now - (self.lastSeen or now) > (kA.droneLoseSight or 1.5) or now > self.flightEnds then
                    valid = false
                else

                    local left = self:FlyTowards(aim, kA.droneSpeed or 13, deltaTime)
                    if left <= (kA.droneBlastRange or 2.5) and now - self.lastSeen < 0.5 then
                        self:Explode()
                        return
                    end

                end

            end

            if not valid then
                self:StartPatrol()
            end

        elseif state == kState.Patrol then

            -- A circle about the place where the target was lost.
            local radius = kA.dronePatrolRadius or 2.5
            local angle = now * 1.6 + self:GetId()
            local goal = self.patrolCentre + Vector(math.cos(angle) * radius, 0, math.sin(angle) * radius)

            self:FlyTowards(goal, kA.dronePatrolSpeed or 6, deltaTime)

            if now >= self.nextLook and now <= self.flightEnds then

                self.nextLook = now + 0.5

                local target = carrier:FindDroneTarget(self:GetOrigin(), self)
                if target then

                    self.state = kState.Chasing
                    self.targetId = target:GetId()
                    self.lastSeen = now
                    return

                end

            end

            if now >= self.patrolUntil then
                self:StartReturn()
            end

        elseif state == kState.Returning then

            if self.landing then

                -- Down onto the pad, facing as the carrier does.
                local pad = carrier:GetPadCoords(self.slot)
                local left = self.landing:GetLength()
                local step = (kA.droneLandSpeed or 1.6) * deltaTime

                if left <= step + 0.02 then
                    self:Dock(carrier)
                else
                    self.landing = self.landing * ((left - step) / left)
                    pad.origin = pad.origin + self.landing
                    self:SetCoords(pad)
                end

                return

            end

            local over = self:FlyHome(carrier, now, deltaTime)

            if over then
                self.landing = self:GetOrigin() - carrier:GetPadCoords(self.slot).origin
            elseif over == false or now >= self.returnBy then
                -- No way home (a door has shut behind it): it is put down on its pad.
                self:Dock(carrier)
            end

        end

    end

end

Shared.LinkClassToMap("SiegeDrone", SiegeDrone.kMapName, droneNetworkVars, true)

-- A drone in the air hums: a looping sound it carries on each client, started and stopped here
-- several times a second, its pitch following the drone's speed.
--
-- With the mod's own drone sounds in its sound bank (source/soundsrc: the builder leaves
-- sound/siege345_drone.txt beside a bank that has them) a drone leaving its pad plays its
-- take-off (droneTakeoffSound: a small motor spinning up from nothing) and the flying sound
-- (droneFlySound: the same motor at speed, a loop) comes in under the end of it. Without them it
-- is the game's sound droneHumSound, as before, and no take-off. "" switches any of them off.
local kDroneOwnSounds = GetFileExists ~= nil and GetFileExists("sound/siege345_drone.txt") and kA.droneOwnSounds ~= false

local kDroneHumSound = kDroneOwnSounds and kA.droneFlySound or kA.droneHumSound
if kDroneHumSound == nil then
    kDroneHumSound = kDroneOwnSounds and "sound/siege345.fev/siege/drone_fly" or "sound/NS2.fev/marine/structures/armory_idle"
end
if kDroneHumSound ~= "" then
    PrecacheAsset(kDroneHumSound)
end

local kDroneTakeoffSound = kDroneOwnSounds and (kA.droneTakeoffSound or "sound/siege345.fev/siege/drone_takeoff") or ""
if kDroneTakeoffSound ~= "" then
    PrecacheAsset(kDroneTakeoffSound)
end

if Client and kDroneHumSound ~= "" then

    local hums = { }
    local moved = { }           -- by drone: where it was at the last look, when, and the hum's pitch
    local docked = { }          -- by drone: seen on its pad since it last flew
    local swell = { }           -- by drone: when its flying sound starts to come in after a take-off
    local nextCheck = 0
    local humErrorTold = false

    Event.Hook("UpdateClient", function()

        local now = Shared.GetTime()
        if now < nextCheck then
            return
        end
        nextCheck = now + 0.1

        local ok, err = pcall(function()

            local up = { }
            -- (The mod's own flying sound is a motor already at speed: it only rises.)
            local slow = kDroneOwnSounds and (tonumber(kA.droneFlyPitchSlow) or 0) or (tonumber(kA.droneHumPitchSlow) or -0.3)
            local fast = kDroneOwnSounds and (tonumber(kA.droneFlyPitchFast) or 0.5) or (tonumber(kA.droneHumPitchFast) or 0.7)
            local volume = tonumber(kDroneOwnSounds and kA.droneFlyVolume or kA.droneHumVolume) or 1
            local topSpeed = math.max(1, tonumber(kA.droneSpeed) or 13)

            for _, drone in ientitylist(Shared.GetEntitiesWithClassname("SiegeDrone")) do

                if not drone.flying then
                    docked[drone:GetId()] = true
                end

                if drone.flying and drone:GetIsAlive() then

                    local id = drone:GetId()
                    up[id] = true

                    if not hums[id] then

                        -- Seen on its pad a moment ago: this is a take-off. Its sound plays, and
                        -- the flying sound waits for the end of it and then swells in.
                        local fromPad = docked[id] == true
                        docked[id] = nil

                        if fromPad and kDroneTakeoffSound ~= "" then
                            StartSoundEffectOnEntity(kDroneTakeoffSound, drone, tonumber(kA.droneTakeoffVolume) or 1)
                            swell[id] = now + (tonumber(kA.droneFlyAfter) or 1.1)
                        else
                            swell[id] = nil
                        end

                        local index = Shared.GetSoundIndex(kDroneHumSound)
                        if index ~= 0 then

                            local sound = Client.CreateSoundEffect(index)
                            sound:SetParent(id)
                            sound:SetPositional(true)
                            sound:Start()
                            sound:SetVolume(swell[id] and 0 or volume)
                            hums[id] = sound

                        end

                    end

                    -- Its pitch follows how fast the drone goes: low hovering, higher the
                    -- faster it flies (droneHumPitchSlow to droneHumPitchFast at droneSpeed),
                    -- eased so that it glides and does not jump.
                    local sound = hums[id]

                    if sound and swell[id] then

                        local since = now - swell[id]
                        local over = math.max(0.05, tonumber(kA.droneFlySwell) or 0.6)

                        SiegeXLifetime.volume(sound, volume * Clamp(since / over, 0, 1))

                        if since >= over then
                            swell[id] = nil
                        end

                    end

                    -- (Should the bank's loop not go round: started again when it has run out. One the engine
                    -- has dropped throws at every call: it is let go, and made anew at the next look.)
                    if sound and sound.GetIsPlaying then
                        local there, playing = pcall(sound.GetIsPlaying, sound)
                        if there and not playing then there = pcall(sound.Start, sound) end
                        if not there then
                            SiegeXLifetime.sound(sound)
                            hums[id], moved[id], swell[id], sound = nil, nil, nil, nil
                        end
                    end

                    if sound and sound.SetPitch then

                        local at = drone:GetOrigin()
                        local was = moved[id]
                        local speed = 0

                        if was and now > was.time then
                            speed = (at - was.at):GetLength() / (now - was.time)
                        end

                        local wanted = slow + (fast - slow) * Clamp(speed / topSpeed, 0, 1)
                        local pitch = was and (was.pitch + (wanted - was.pitch) * 0.35) or wanted

                        moved[id] = { at = Vector(at), time = now, pitch = pitch }
                        sound:SetPitch(pitch)

                    end

                end

            end

            for id, sound in pairs(hums) do
                if not up[id] then
                    -- Off the list first: one that cannot be stopped must not keep the others humming.
                    hums[id] = nil
                    moved[id] = nil
                    swell[id] = nil
                    SiegeXLifetime.sound(sound)
                end
            end

        end)

        if not ok and not humErrorTold then
            humErrorTold = true
            Shared.Message("Siege drone hum failed: " .. tostring(err))
        end

    end)

end

-- A drone in the air shows two position lights, as an aircraft does: red on its left, green on
-- its right, each a short flash, the two in turn (droneLights; the materials are made by
-- source/ui/make_drone_lights.py). Drawn on each client: a small glowing square that faces the
-- viewer, at either rotor's outer side. Every drone keeps its own time, so a swarm twinkles.
local kDroneLightRed = PrecacheAsset("materials/siege/drone_light_red.material")
local kDroneLightGreen = PrecacheAsset("materials/siege/drone_light_green.material")

if Client and kA.droneLights ~= false then

    Script.Load("lua/DynamicMeshUtility.lua")

    local meshes = { }          -- [1] all the red flashes showing now, [2] all the green ones
    local lightsErrorTold = false

    local function AddSquare(lists, at, right, up, size)

        local half = size * 0.5
        local base = lists.count
        local corners = { at + right * half + up * half, at - right * half + up * half, at - right * half - up * half, at + right * half - up * half }
        local coords = { 1, 1, 0, 1, 0, 0, 1, 0 }

        for corner = 1, 4 do

            local v = corners[corner]
            table.insert(lists.vertices, v.x)
            table.insert(lists.vertices, v.y)
            table.insert(lists.vertices, v.z)

            table.insert(lists.texCoords, coords[corner * 2 - 1])
            table.insert(lists.texCoords, coords[corner * 2])

            for _ = 1, 4 do
                table.insert(lists.colors, 1)
            end

        end

        for _, offset in ipairs({ 3, 0, 1, 1, 2, 3 }) do
            table.insert(lists.indices, base + offset)
        end

        lists.count = base + 4

    end

    local function Show(index, material, lists)

        local mesh = meshes[index]

        if lists.count == 0 then
            if mesh and mesh.SetIsVisible then
                mesh:SetIsVisible(false)
            end
            return
        end

        if not mesh then
            mesh = DynamicMesh_Create()
            mesh:SetMaterial(material)
            meshes[index] = mesh
        end

        mesh:SetIndices(lists.indices, #lists.indices)
        mesh:SetTexCoords(lists.texCoords, #lists.texCoords)
        mesh:SetVertices(lists.vertices, #lists.vertices)
        mesh:SetColors(lists.colors, #lists.colors)

        if mesh.SetIsVisible then
            mesh:SetIsVisible(true)
        end

    end

    Event.Hook("UpdateRender", function()

        local ok, err = pcall(function()

            local red = { vertices = { }, texCoords = { }, colors = { }, indices = { }, count = 0 }
            local green = { vertices = { }, texCoords = { }, colors = { }, indices = { }, count = 0 }

            local player = Client.GetLocalPlayer()
            local camera = player and player.GetCameraViewCoords and player:GetCameraViewCoords()

            if camera then

                local now = Shared.GetTime()
                local every = math.max(0.2, tonumber(kA.droneLightEvery) or 1.0)
                local flash = tonumber(kA.droneLightFlash) or 0.14
                local size = tonumber(kA.droneLightSize) or 0.22
                local out = tonumber(kA.droneLightOut) or 0.36
                local docked = kA.droneLightsDocked == true

                for _, drone in ientitylist(Shared.GetEntitiesWithClassname("SiegeDrone")) do

                    if (drone.flying or docked) and drone:GetIsAlive() and drone:GetIsVisible() then

                        local coords = drone:GetCoords()
                        local phase = (now + drone:GetId() * 0.37) % every

                        -- (The engine's x axis points to the left of the way a thing faces.)
                        if phase < flash then
                            AddSquare(red, coords.origin + coords.xAxis * out, camera.xAxis, camera.yAxis, size)
                        elseif phase >= every * 0.5 and phase < every * 0.5 + flash then
                            AddSquare(green, coords.origin - coords.xAxis * out, camera.xAxis, camera.yAxis, size)
                        end

                    end

                end

            end

            Show(1, kDroneLightRed, red)
            Show(2, kDroneLightGreen, green)

        end)

        if not ok and not lightsErrorTold then
            lightsErrorTold = true
            Shared.Message("Siege drone lights failed: " .. tostring(err))
        end

    end)

end

-- ---------------------------------------------------------------------------------------------
-- The carrier
-- ---------------------------------------------------------------------------------------------

class 'DroneCarrier' (ScriptActor)

DroneCarrier.kMapName = "siege_dronecarrier"
DroneCarrier.kModelName = PrecacheAsset("models/siege/drone_carrier.model")

local kJetsCinematic = PrecacheAsset("cinematics/marine/mac/jet.cinematic")
local kJetsSound = PrecacheAsset("sound/NS2.fev/marine/structures/mac/thrusters")

local carrierNetworkVars =
{
    moving = "boolean",
}

AddMixinNetworkVars(BaseModelMixin, carrierNetworkVars)
AddMixinNetworkVars(ModelMixin, carrierNetworkVars)
AddMixinNetworkVars(LiveMixin, carrierNetworkVars)
AddMixinNetworkVars(GameEffectsMixin, carrierNetworkVars)
AddMixinNetworkVars(TeamMixin, carrierNetworkVars)
AddMixinNetworkVars(OrdersMixin, carrierNetworkVars)
AddMixinNetworkVars(LOSMixin, carrierNetworkVars)
AddMixinNetworkVars(NanoShieldMixin, carrierNetworkVars)
AddMixinNetworkVars(CombatMixin, carrierNetworkVars)
AddMixinNetworkVars(SelectableMixin, carrierNetworkVars)
AddMixinNetworkVars(CorrodeMixin, carrierNetworkVars)
AddMixinNetworkVars(ParasiteMixin, carrierNetworkVars)

function DroneCarrier:OnCreate()

    ScriptActor.OnCreate(self)

    InitMixin(self, BaseModelMixin)
    InitMixin(self, ModelMixin)
    InitMixin(self, LiveMixin)
    InitMixin(self, GameEffectsMixin)
    InitMixin(self, TeamMixin)
    InitMixin(self, PointGiverMixin)
    InitMixin(self, OrdersMixin, { kMoveOrderCompleteDistance = kAIMoveOrderCompleteDistance })
    InitMixin(self, PathingMixin)
    InitMixin(self, SelectableMixin)
    InitMixin(self, EntityChangeMixin)
    InitMixin(self, LOSMixin)
    InitMixin(self, DamageMixin)
    InitMixin(self, CombatMixin)
    InitMixin(self, CorrodeMixin)
    InitMixin(self, ParasiteMixin)
    InitMixin(self, RolloutMixin)

    if Client then
        InitMixin(self, CommanderGlowMixin)
    end

    self.moving = false

    self:SetUpdates(true, kRealTimeUpdateRate)
    self:SetLagCompensated(true)
    self:SetPhysicsType(PhysicsType.Kinematic)
    self:SetPhysicsGroup(PhysicsGroup.SmallStructuresGroup)

end

function DroneCarrier:OnInitialized()

    ScriptActor.OnInitialized(self)

    InitMixin(self, WeldableMixin)
    InitMixin(self, NanoShieldMixin)

    self:SetModel(DroneCarrier.kModelName)

    if Server then

        InitMixin(self, MobileTargetMixin)
        InitMixin(self, SupplyUserMixin)

        -- This Mixin must be inited inside this OnInitialized() function.
        if not HasMixin(self, "MapBlip") then
            InitMixin(self, MapBlipMixin)
        end

        self.jetsSound = Server.CreateEntity(SoundEffect.kMapName)
        self.jetsSound:SetAsset(kJetsSound)
        self.jetsSound:SetParent(self)

        self.droneIds = { }
        self.droneDueAt = { }
        self.nextScan = 0
        self.nextHover = 0

        -- It leaves the factory with its drones aboard.
        for slot = 1, self:GetDroneCount() do
            self.droneDueAt[slot] = 0
        end

    elseif Client then

        InitMixin(self, UnitStatusMixin)
        InitMixin(self, HiveVisionMixin)

        self.jetsCinematics = { }
        for index, offset in ipairs(kThrusters) do

            local cinematic = Client.CreateCinematic(RenderScene.Zone_Default)
            cinematic:SetCinematic(kJetsCinematic)
            cinematic:SetRepeatStyle(Cinematic.Repeat_Endless)
            cinematic:SetParent(self)
            cinematic:SetCoords(Coords.GetTranslation(offset))
            cinematic:SetIsActive(false)
            self.jetsCinematics[index] = cinematic

        end

    end

end

-- How many of the four pads carry a drone.
function DroneCarrier:GetDroneCount()
    return math.max(0, math.min(#kPads, math.floor(tonumber(kA.droneDocked) or 2)))
end

-- Where a drone sits on its pad: the carrier's own facing, over the pad.
function DroneCarrier:GetPadCoords(slot)

    local coords = self:GetCoords()
    local pad = kPads[slot] or kPads[1]

    local result = Coords.GetIdentity()
    result.xAxis = coords.xAxis
    result.yAxis = coords.yAxis
    result.zAxis = coords.zAxis
    result.origin = coords.origin + coords.xAxis * pad.x + coords.yAxis * (pad.y + kDockHeight) + coords.zAxis * pad.z

    return result

end

-- Its own picture on the minimap (sg_BlipTypes.lua, sg_MinimapIcons.lua); a MAC's without it.
function DroneCarrier:GetMapBlipType()
    return rawget(kMinimapBlipType, "DroneCarrier") or kMinimapBlipType.MAC
end

function DroneCarrier:GetIsFlying()
    return true
end

function DroneCarrier:GetIsMoveable()
    return true
end

function DroneCarrier:GetReceivesStructuralDamage()
    return true
end

function DroneCarrier:GetExtentsOverride()
    return Vector(0.7, 0.3, 0.7)
end

function DroneCarrier:GetTurnSpeedOverride()
    return math.pi
end

function DroneCarrier:GetHoverHeight()

    if self.rolloutSourceFactory then

        -- Low until it has left the factory, as a MAC does.
        local remaining = self.cursor and self.cursor:GetRemainingDistance() or 0
        return math.max(0, (kA.carrierHover or 0.6) * (1.1 - remaining) / 1.1)

    end

    return kA.carrierHover or 0.6

end

function DroneCarrier:GetHealthbarOffset()
    return 1.3
end

function DroneCarrier:GetNanoShieldOffset()
    return Vector(0, 0.3, 0)
end

function DroneCarrier:GetEngagementPointOverride()
    return self:GetOrigin() + Vector(0, 0.35, 0)
end

function DroneCarrier:GetShowHitIndicator()
    return true
end

function DroneCarrier:GetDamagedAlertId()
    return kTechId.MarineAlertStructureUnderAttack
end

function DroneCarrier:GetDestroyOnKill()
    return true
end

function DroneCarrier:OverrideVisionRadius()
    return 12
end

function DroneCarrier:GetTechButtons(techId)

    return { kTechId.Move, kTechId.Stop, kTechId.None, kTechId.None,
             kTechId.None, kTechId.None, kTechId.None, kTechId.None }

end

function DroneCarrier:GetTechAllowed(techId, techNode, player)

    local allowed, canAfford = ScriptActor.GetTechAllowed(self, techId, techNode, player)

    if techId == kTechId.Move or techId == kTechId.Stop then
        allowed = true
    else
        allowed = false
    end

    return allowed, canAfford

end

function DroneCarrier:OnOverrideOrder(order)

    -- A right click is a move order, whatever it lands on.
    if order:GetType() == kTechId.Default or order:GetType() == kTechId.Attack then
        order:SetType(kTechId.Move)
    end

end

function DroneCarrier:OnKill(attacker, doer, point, direction)

    self:TriggerEffects("siege_carrier_death")

    if Server then

        self:ClearOrders()

        for _, id in pairs(self.droneIds or { }) do

            local drone = Shared.GetEntity(id)
            if drone and drone:isa("SiegeDrone") and drone:GetIsAlive() then
                drone.flying = true
                drone:Kill()
            end

        end

        self.droneIds = { }

    end

end

function DroneCarrier:OnDestroy()

    Entity.OnDestroy(self)

    if Client and self.jetsCinematics then

        for index, cinematic in ipairs(self.jetsCinematics) do
            Client.DestroyCinematic(cinematic)
            self.jetsCinematics[index] = nil
        end

    end

    if Server then

        if self.jetsSound then
            self.jetsSound:Stop()
            DestroyEntity(self.jetsSound)
            self.jetsSound = nil
        end

        -- Removed without being killed (the round is reset): the drones go too.
        for _, id in pairs(self.droneIds or { }) do

            local drone = Shared.GetEntity(id)
            if drone and drone:isa("SiegeDrone") then
                DestroyEntity(drone)
            end

        end

    end

end

if Client then

    function DroneCarrier:OnUpdate(deltaTime)

        ScriptActor.OnUpdate(self, deltaTime)

        if self.jetsCinematics then

            local active = self:GetIsAlive() and self:GetIsVisible()
            for _, cinematic in ipairs(self.jetsCinematics) do
                cinematic:SetIsActive(active)
            end

        end

    end

    function DroneCarrier:OnAdjustModelCoords(modelCoords)

        modelCoords.origin = modelCoords.origin + Vector(0, GetCarrierBob(self:GetId()), 0)
        return modelCoords

    end

end

if Server then

    function DroneCarrier:GetDrone(slot)

        local id = self.droneIds[slot]
        local drone = id and Shared.GetEntity(id)

        if drone and drone:isa("SiegeDrone") and drone:GetIsAlive() and drone.carrierId == self:GetId() then
            return drone
        end

        return nil

    end

    -- A marine asks for a drone to fly (Pilot.lua). Returns the drone, or nil and why not.
    function DroneCarrier:GivePilotDrone(player)

        if self.rolloutSourceFactory then
            return nil, "The carrier has not left the factory yet."
        end

        local held = player.siegeDroneId and Shared.GetEntity(player.siegeDroneId)
        if held and held:isa("SiegeDrone") and held:GetIsAlive() and held.pilotId == player:GetId() then
            return nil, "You are flying a drone already."
        end

        for slot = 1, self:GetDroneCount() do

            local drone = self:GetDrone(slot)
            if drone and drone:GetIsReady() then
                drone:StartPilot(player)
                return drone
            end

        end

        return nil, "No drone is ready."

    end

    local function GetIsDroneTarget(player)

        for _, className in ipairs(GetDroneTargetClasses()) do
            if player:isa(className) then
                return true
            end
        end

        return false

    end

    local function GetIsAirborne(player)

        if player.GetIsOnGround then
            return not player:GetIsOnGround()
        end

        return true

    end

    -- The nearest Lerk or Fade in the air that the carrier may send a drone at, seen from 'from'.
    -- skipIds: targets that have a drone on them already (taken last).
    function DroneCarrier:FindDroneTarget(from, drone, skipIds)

        local range = kA.droneRange or 25
        local leash = kA.droneLeash or 35
        local own = self:GetOrigin()
        local best, bestDistance, spare, spareDistance

        for _, player in ipairs(GetEntitiesForTeamWithinRange("Player", GetEnemyTeamNumber(self:GetTeamNumber()), from, range)) do

            if player:GetIsAlive() and GetIsDroneTarget(player) and GetIsAirborne(player)
                and (player:GetOrigin() - own):GetLength() <= leash then

                local aim = player.GetEngagementPoint and player:GetEngagementPoint() or player:GetOrigin()
                local trace = Shared.TraceRay(from, aim, CollisionRep.Damage, PhysicsMask.Bullets, PassesDrone)

                if trace.fraction >= 1 then

                    local distance = (aim - from):GetLength()

                    if skipIds and skipIds[player:GetId()] then
                        if not spare or distance < spareDistance then
                            spare, spareDistance = player, distance
                        end
                    elseif not best or distance < bestDistance then
                        best, bestDistance = player, distance
                    end

                end

            end

        end

        return best or spare

    end

    function DroneCarrier:UpdateDrones(now)

        local count = self:GetDroneCount()

        -- Replace what is lost.
        for slot = 1, count do

            if not self:GetDrone(slot) then

                if self.droneIds[slot] then
                    self.droneIds[slot] = nil
                    self.droneDueAt[slot] = now + (kA.droneRebuild or 12)
                end

                if now >= (self.droneDueAt[slot] or 0) and not self.rolloutSourceFactory then

                    local pad = self:GetPadCoords(slot)
                    local drone = CreateEntity(SiegeDrone.kMapName, pad.origin, self:GetTeamNumber())

                    if drone then
                        drone:SetCarrier(self, slot)
                        drone:SetCoords(pad)
                        self.droneIds[slot] = drone:GetId()
                    else
                        self.droneDueAt[slot] = now + 5
                    end

                end

            end

        end

        if now < self.nextScan then
            return
        end
        self.nextScan = now + (kA.droneScanEvery or 0.4)

        -- Who is being chased already.
        local chased = { }
        local ready = { }

        for slot = 1, count do

            local drone = self:GetDrone(slot)
            if drone then

                local targetId = drone:GetTargetId()
                if targetId then
                    chased[targetId] = true
                elseif drone:GetIsReady() then
                    ready[#ready + 1] = drone
                end

            end

        end

        local eye = self:GetOrigin() + Vector(0, 1.0, 0)

        for _, drone in ipairs(ready) do

            local target = self:FindDroneTarget(eye, drone, chased)
            if not target then
                break
            end

            drone:Launch(target)
            chased[target:GetId()] = true

        end

    end

    -- A marine is flying one of its drones.
    function DroneCarrier:GetHasPilotedDrone()

        for slot = 1, self:GetDroneCount() do

            local drone = self:GetDrone(slot)
            if drone and drone.state == SiegeDrone.kState.Piloted then
                return true
            end

        end

        return false

    end

    function DroneCarrier:UpdateOrders(deltaTime)

        -- It stays where it is while a marine flies one of its drones: it keeps its orders and
        -- goes on when he is done.
        if self:GetHasPilotedDrone() then
            self.moving = false
            return
        end

        local order = self:GetCurrentOrder()
        local moved = false

        if order then

            if order:GetType() == kTechId.Move then

                local location = order:GetLocation()
                local goal = GetHoverAt(self, location)
                local done = self:MoveToTarget(PhysicsMask.AIMovement, goal, kA.carrierSpeed or 3.5, deltaTime)

                if done or (location - self:GetOrigin()):GetLengthXZ() <= 0.3 then
                    self:CompletedCurrentOrder()
                else
                    moved = true
                end

            else
                self:CompletedCurrentOrder()
            end

        end

        self.moving = moved

    end

    -- At rest it settles at its hover height (it leaves the factory on the floor).
    function DroneCarrier:UpdateHover(now, deltaTime)

        if self.moving or self.rolloutSourceFactory then
            return
        end

        if now >= self.nextHover then

            self.nextHover = now + 0.5
            local origin = self:GetOrigin()
            local ground = GetGroundAt(self, origin + Vector(0, 0.5, 0), PhysicsMask.Movement, EntityFilterOne(self))
            self.hoverY = ground and (ground.y + (kA.carrierHover or 0.6)) or nil

        end

        if self.hoverY then

            local origin = self:GetOrigin()
            local gap = self.hoverY - origin.y

            if math.abs(gap) > 0.01 and math.abs(gap) < 3 then
                local step = Clamp(gap, -deltaTime, deltaTime)
                self:SetOrigin(Vector(origin.x, origin.y + step, origin.z))
            end

        end

    end

    function DroneCarrier:OnUpdate(deltaTime)

        ScriptActor.OnUpdate(self, deltaTime)

        if not self:GetIsAlive() then
            return
        end

        local now = Shared.GetTime()

        self:UpdateOrders(deltaTime)
        self:UpdateHover(now, deltaTime)
        self:UpdateDrones(now)

        if self.jetsSound then

            if self.moving and not self.jetsSound:GetIsPlaying() then
                self.jetsSound:Start()
            elseif not self.moving and self.jetsSound:GetIsPlaying() then
                self.jetsSound:Stop()
            end

        end

    end

end

Shared.LinkClassToMap("DroneCarrier", DroneCarrier.kMapName, carrierNetworkVars, true)
