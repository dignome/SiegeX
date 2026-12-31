-- SiegeX++ Tesla Coil adapted for SiegeX starting defenses.
Script.Load("lua/Mixins/ClientModelMixin.lua")
Script.Load("lua/LiveMixin.lua")
Script.Load("lua/PointGiverMixin.lua")
Script.Load("lua/AchievementGiverMixin.lua")
Script.Load("lua/GameEffectsMixin.lua")
Script.Load("lua/SelectableMixin.lua")
Script.Load("lua/FlinchMixin.lua")
Script.Load("lua/LOSMixin.lua")
Script.Load("lua/TeamMixin.lua")
Script.Load("lua/CorrodeMixin.lua")
Script.Load("lua/ConstructMixin.lua")
Script.Load("lua/CombatMixin.lua")
Script.Load("lua/CommanderGlowMixin.lua")
Script.Load("lua/DamageMixin.lua")
Script.Load("lua/ScriptActor.lua")
Script.Load("lua/NanoShieldMixin.lua")
Script.Load("lua/ObstacleMixin.lua")
Script.Load("lua/WeldableMixin.lua")
Script.Load("lua/UnitStatusMixin.lua")
Script.Load("lua/DissolveMixin.lua")
Script.Load("lua/GhostStructureMixin.lua")
Script.Load("lua/PowerConsumerMixin.lua")
Script.Load("lua/MapBlipMixin.lua")
Script.Load("lua/InfestationTrackerMixin.lua")
Script.Load("lua/ParasiteMixin.lua")

-- (The same make-up as the game's Sentry Battery, its plainest marine structure, and the
-- Sentry's DamageMixin for the sparks.)
class 'TeslaCoil' (ScriptActor)

TeslaCoil.kMapName = "siege_teslacoil"
TeslaCoil.kModelName = PrecacheAsset("models/siege/tesla_coil.model")
local kAnimationGraph = PrecacheAsset("models/siege/tesla_coil.animation_graph")

-- ClientModelMixin evaluates the graph locally. Send only the pose index.
local poses = { "spawn", "build", "deploy", "idle", "fire", "damaged", "shutdown", "death" }
local poseId = {}
for i, name in ipairs(poses) do poseId[name] = i - 1 end

function TeslaCoil:OnUpdateAnimationInput(modelMixin)
    modelMixin:SetAnimationInput("coil_pose", poses[(self.siegeCoilState or 0) + 1])
end

local function UpdateCoilPose(self, now)
    if not self:GetIsBuilt() then
        self.siegeCoilState = self:GetBuiltFraction() > 0.2 and poseId.build or poseId.spawn
    elseif now < (self.siegeDeployUntil or 0) then
        self.siegeCoilState = poseId.deploy
    elseif now < (self.siegeDischargeUntil or 0) then
        self.siegeCoilState = poseId.fire
    elseif (self.GetIsStunned and self:GetIsStunned()) then
        self.siegeCoilState = poseId.shutdown
    elseif (self.flinchIntensityStored or 0) > 0 or self:GetHealthScalar() < 0.35 then
        self.siegeCoilState = poseId.damaged
    else
        self.siegeCoilState = poseId.idle
    end
end

local kDeathTime = 1.35             -- the "death" sequence is 1.4 s long
TeslaCoil.kHeadHeight = 2.32        -- the middle of its head above its origin (TOP in make_tesla_coil.py)

local tuning = {
    teslaDamages = { Skulk = 30, Gorge = 30, Lerk = 45, Fade = 50, Onos = 70 },
    teslaIntervals = { Onos = 0.6, Fade = 0.9, Lerk = 1.1, Skulk = 1.5, Gorge = 1.5 },
}
local kZapSound = PrecacheAsset("sound/NS2.fev/marine/power_node/take_damage")
PrecacheAsset("sound/NS2.fev/marine/structures/sentry_deploy")

local networkVars = { siegeCoilState = "integer (0 to 7)" }

AddMixinNetworkVars(BaseModelMixin, networkVars)
AddMixinNetworkVars(ClientModelMixin, networkVars)
AddMixinNetworkVars(LiveMixin, networkVars)
AddMixinNetworkVars(GameEffectsMixin, networkVars)
AddMixinNetworkVars(FlinchMixin, networkVars)
AddMixinNetworkVars(TeamMixin, networkVars)
AddMixinNetworkVars(LOSMixin, networkVars)
AddMixinNetworkVars(CorrodeMixin, networkVars)
AddMixinNetworkVars(ConstructMixin, networkVars)
AddMixinNetworkVars(CombatMixin, networkVars)
AddMixinNetworkVars(NanoShieldMixin, networkVars)
AddMixinNetworkVars(StunMixin, networkVars)
AddMixinNetworkVars(ObstacleMixin, networkVars)
AddMixinNetworkVars(DissolveMixin, networkVars)
AddMixinNetworkVars(GhostStructureMixin, networkVars)
AddMixinNetworkVars(PowerConsumerMixin, networkVars)
AddMixinNetworkVars(SelectableMixin, networkVars)
AddMixinNetworkVars(ParasiteMixin, networkVars)

-- A bolt, for the clients that can see it: from the coil's head to where it lands, and whom it
-- lands on (the bolt's end follows him while it lasts).
Shared.RegisterNetworkMessage("SiegeXTeslaSpark", { from = "vector", to = "vector", target = "entityid" })

function TeslaCoil:OnCreate()

    ScriptActor.OnCreate(self)

    InitMixin(self, BaseModelMixin)
    InitMixin(self, ClientModelMixin)
    InitMixin(self, LiveMixin)
    InitMixin(self, GameEffectsMixin)
    InitMixin(self, FlinchMixin, { kPlayFlinchAnimations = false })
    InitMixin(self, TeamMixin)
    InitMixin(self, PointGiverMixin)
    InitMixin(self, AchievementGiverMixin)
    InitMixin(self, SelectableMixin)
    InitMixin(self, EntityChangeMixin)
    InitMixin(self, LOSMixin)
    InitMixin(self, CorrodeMixin)
    InitMixin(self, ConstructMixin)
    InitMixin(self, CombatMixin)
    InitMixin(self, ObstacleMixin)
    InitMixin(self, DissolveMixin)
    InitMixin(self, GhostStructureMixin)
    InitMixin(self, PowerConsumerMixin)
    InitMixin(self, ParasiteMixin)
    InitMixin(self, DamageMixin)

    if Client then
        InitMixin(self, CommanderGlowMixin)
    end

    self:SetLagCompensated(false)
    self:SetPhysicsType(PhysicsType.Kinematic)
    self:SetPhysicsGroup(PhysicsGroup.BigStructuresGroup)

end

function TeslaCoil:OnInitialized()

    ScriptActor.OnInitialized(self)

    InitMixin(self, WeldableMixin)
    InitMixin(self, NanoShieldMixin)

    if Server then

        -- This mixin must be started inside OnInitialized.
        if not HasMixin(self, "MapBlip") then
            InitMixin(self, MapBlipMixin)
        end

        InitMixin(self, StaticTargetMixin)
        InitMixin(self, InfestationTrackerMixin)

        self:AddTimedCallback(TeslaCoil.UpdateSpark, 0.15)

    elseif Client then

        InitMixin(self, UnitStatusMixin)
        InitMixin(self, HiveVisionMixin)

    end

    if Server then
        self.siegeCoilState = poseId.spawn
        self:SetModel(TeslaCoil.kModelName, kAnimationGraph)
    end

end

function TeslaCoil:GetReceivesStructuralDamage()
    return true
end

function TeslaCoil:GetDamagedAlertId()
    return kTechId.MarineAlertStructureUnderAttack
end

function TeslaCoil:GetRequiresPower()
    return false
end

function TeslaCoil:GetHealthbarOffset()
    return 1.6
end

function TeslaCoil:GetMapBlipType()
    return rawget(kMinimapBlipType, "TeslaCoil") or kMinimapBlipType.Sentry
end

function TeslaCoil:GetDamageType()
    return kDamageType.Normal
end

function TeslaCoil:GetDeathIconIndex()
    return kDeathMessageIcon.EMPBlast
end

function TeslaCoil:GetHeadPoint()
    return self:GetOrigin() + Vector(0, TeslaCoil.kHeadHeight, 0)
end

if Server then

    -- Built: the sound of it deploying (the model deploys by its animation graph).
    function TeslaCoil:OnConstructionComplete()
        self.siegeDeployUntil = Shared.GetTime() + 2
        self.siegeCoilState = poseId.deploy
        self:TriggerEffects("siege_tesla_built")
    end

    -- Not at once: it falls apart first.
    function TeslaCoil:GetDestroyOnKill()
        return false
    end

    function TeslaCoil:OnKill()

        self:TriggerEffects("siege_tesla_death")
        self.siegeCoilState = poseId.death

        self:AddTimedCallback(function(dead)
            DestroyEntity(dead)
            return false
        end, kDeathTime)

    end

    -- Where a spark lands on a target: its middle.
    local function GetAimPoint(target)

        if target.GetEngagementPoint then
            return target:GetEngagementPoint()
        end
        if target.GetModelOrigin then
            return target:GetModelOrigin()
        end
        return target:GetOrigin()

    end

    -- Can the coil reach the target: alive, an enemy that can be hurt, in range of the head,
    -- and nothing of the map or anybody else in the way. Returns where the spark lands.
    function TeslaCoil:GetSparkPoint(target, head, range)

        if not target:GetIsAlive() or (target.GetCanTakeDamage and not target:GetCanTakeDamage()) then
            return nil
        end

        local point = GetAimPoint(target)
        if (point - head):GetLength() > range then
            return nil
        end

        local trace = Shared.TraceRay(head, point, CollisionRep.Damage, PhysicsMask.Bullets, EntityFilterOne(self))
        if trace.fraction < 1 and trace.entity ~= target then
            return nil
        end

        return point

    end

    -- The enemies the coil can reach, best first: players before everything else, the nearer
    -- the better. Each: { target, point }.
    function TeslaCoil:FindTargets(head, range)

        local enemy = GetEnemyTeamNumber(self:GetTeamNumber())
        local found = { }

        -- A little further than the range: the aim point of something big is nearer than its origin.
        for _, target in ipairs(GetEntitiesWithMixinForTeamWithinRange("Live", enemy, head, range + 3)) do

            local point = self:GetSparkPoint(target, head, range)
            if point then
                found[#found + 1] = { target = target, point = point,
                    score = (point - head):GetLength() + (target:isa("Player") and 0 or 1000) }
            end

        end

        table.sort(found, function(a, b) return a.score < b.score end)
        return found

    end

    -- Seconds until the same target is zapped again: by what it is (teslaIntervals).
    local function GetInterval(target)

        local intervals = tuning.teslaIntervals
        if type(intervals) == "table" then
            for className, seconds in pairs(intervals) do
                if tonumber(seconds) and target:isa(className) then
                    return math.max(0.2, tonumber(seconds))
                end
            end
        end

        return 1.0

    end

    -- What a bolt does to the target: by what it is (teslaDamages).
    local function GetDamage(target)

        local damages = tuning.teslaDamages
        if type(damages) == "table" then
            for className, damage in pairs(damages) do
                if tonumber(damage) and target:isa(className) then
                    return tonumber(damage)
                end
            end
        end

        return 45

    end

    function TeslaCoil:Zap(target, point, head)

        local direction = GetNormalizedVector(point - head)
        self:DoDamage(GetDamage(target), target, point, direction, "none")

        -- The stun, as a Pulse Grenade's: the alien is electrified (it attacks slower, its
        -- enzyme and mucous are gone) and loses some energy.
        if target:GetIsAlive() then

            local stun = 2.5
            if stun > 0 and target.SetElectrified then
                target:SetElectrified(stun)
            end

            local drain = 10
            if drain > 0 and target.GetEnergy and target.SetEnergy then
                target:SetEnergy(math.max(0, target:GetEnergy() - drain))
            end

        end

        -- The bolt, for everybody near enough to see it.
        local message = { from = head, to = point, target = target:GetId() }
        for _, player in ipairs(GetEntitiesWithinRange("Player", head, 45)) do
            Server.SendNetworkMessage(player, "SiegeXTeslaSpark", message, false)
        end

    end

    -- Several times a second. The coil has teslaTargets places; a target it zaps holds a place
    -- until its interval is over, so there are never more bolts than places, and a Skulk is
    -- zapped less often than an Onos.
    function TeslaCoil:UpdateSpark()

        if not self:GetIsAlive() then
            return false
        end

        local ok, err = pcall(function()

            if not self:GetIsBuilt() or (SiegeGetDoorsShut and kSiegeConfig and kSiegeConfig.truce and SiegeGetDoorsShut()) then
                return
            end

            local now = Shared.GetTime()
            local places = self.siegeSparkPlaces or { }
            self.siegeSparkPlaces = places

            for index = #places, 1, -1 do
                if now >= places[index].untilTime then
                    table.remove(places, index)
                end
            end

            local limit = 3
            if #places >= limit then
                return
            end

            local head = self:GetHeadPoint()
            local zapped = false

            for _, entry in ipairs(self:FindTargets(head, 10)) do

                if #places >= limit then
                    break
                end

                local id = entry.target:GetId()
                local held = false
                for _, place in ipairs(places) do
                    held = held or place.id == id
                end

                if not held then
                    places[#places + 1] = { id = id, untilTime = now + GetInterval(entry.target) }
                    self:Zap(entry.target, entry.point, head)
                    zapped = true
                end

            end

            if zapped then
                self.siegeDischargeUntil = now + 0.45
            end

        end)

        -- A cosmetic error should never suppress the next targeting tick.
        local poseOK, poseError = pcall(UpdateCoilPose, self, Shared.GetTime())
        if not poseOK and not self.siegePoseErrorTold then
            self.siegePoseErrorTold = true
            Shared.Message("Siege Tesla animation failed: " .. tostring(poseError))
        end

        if not ok and not self.siegeSparkErrorTold then
            self.siegeSparkErrorTold = true
            Shared.Message("Siege Tesla Coil spark failed: " .. tostring(err))
        end

        return true

    end

end

if Client then

    -- A bolt of lightning, drawn here. It has one jagged path from the coil's head to its
    -- target, made when it starts. The bolt runs down that path from the head (kTravelTime),
    -- a bright tip leading it; when it has arrived it stays on the target, crackling (the path
    -- shivers and side branches fork off it), and then thins out and is gone. Its far end
    -- follows the target meanwhile. The line is flat strips turned to face the viewer, in a
    -- material of this mod's (materials/siege/siege_bolt: a white core in a blue halo, made by
    -- source/ui/make_bolt_texture.py; it glows and adds its light to the picture). A blue-white
    -- light travels with the tip and flashes on the target, where the Pulse Grenade's burst
    -- plays when the bolt lands. One short quiet crackle sounds at the coil.
    Script.Load("lua/DynamicMeshUtility.lua")

    local kBoltMaterial = PrecacheAsset("materials/siege/siege_bolt.material")
    local kLandCinematic = PrecacheAsset("cinematics/marine/grenades/pulse_explo.cinematic")

    local kTravelTime = 0.13                -- head to target
    local kHoldTime = 0.22                  -- crackling on the target
    local kFadeTime = 0.16
    local kShiverEvery = 0.04
    local kBoltStep = 0.45                  -- metres between two corners of the path
    local kBoltSway = 0.09                  -- how far the path strays, as a part of its length
    local kGlowWidth, kCoreWidth = 0.42, 0.09
    local kGlowColor = { 0.22, 0.50, 1.0, 0.60 }
    local kCoreColor = { 0.90, 0.97, 1.0, 1.0 }
    local kMaxBolts = 12

    local bolts = { }

    local function RandomSide()
        return math.random() * 2 - 1
    end

    -- The path's shape: for every corner, how far it stands off the straight line, to two sides,
    -- as a part of the line's length. The ends stand on the line. A wandering walk, so the path
    -- has long kinks as well as short ones.
    local function MakeShape(corners, sway)

        local shape = { }
        local a, b = 0, 0

        for index = 1, corners do

            a = a * 0.55 + RandomSide() * sway
            b = b * 0.55 + RandomSide() * sway

            local part = (index - 1) / (corners - 1)
            local ends = math.min(1, math.sin(part * math.pi) * 2.2)
            shape[index] = { a * ends, b * ends }

        end

        return shape

    end

    -- The points of a path of that shape from 'from' to 'to', each shaken by up to 'shiver' metres.
    local function MakePoints(from, to, shape, shiver)

        local along = to - from
        local length = along:GetLength()
        local direction = length > 0.001 and along * (1 / length) or Vector(0, 1, 0)

        local up = math.abs(direction.y) < 0.9 and Vector(0, 1, 0) or Vector(1, 0, 0)
        local sideA = GetNormalizedVector(direction:CrossProduct(up))
        local sideB = direction:CrossProduct(sideA)

        local points = { }
        local corners = #shape

        for index = 1, corners do

            local part = (index - 1) / (corners - 1)
            local offset = shape[index]
            local point = from + along * part + sideA * (offset[1] * length) + sideB * (offset[2] * length)

            if shiver > 0 and index > 1 and index < corners then
                point = point + Vector(RandomSide(), RandomSide(), RandomSide()) * shiver
            end

            points[index] = point

        end

        return points

    end

    -- The first 'part' (0 to 1) of a path: its whole corners and the point reached between two.
    local function CutPath(points, part)

        if part >= 1 then
            return points
        end

        local reach = math.max(0, part) * (#points - 1)
        local whole = math.floor(reach)
        local cut = { }

        for index = 1, whole + 1 do
            cut[index] = points[index]
        end

        local rest = reach - whole
        if rest > 0.001 and points[whole + 2] then
            cut[#cut + 1] = points[whole + 1] + (points[whole + 2] - points[whole + 1]) * rest
        end

        return cut

    end

    -- Adds the strip along a path to the lists a mesh is made of.
    local function AddStrip(lists, points, width, color, alpha, eye)

        for index = 1, #points - 1 do

            local a, b = points[index], points[index + 1]
            local along = b - a
            local side = along:CrossProduct(eye - (a + b) * 0.5)

            if side:GetLength() > 0.0001 then

                side = GetNormalizedVector(side) * (width * 0.5)

                local base = lists.count
                local corners = { b + side, b - side, a - side, a + side }
                local coords = { 1, 1, 0, 1, 0, 0, 1, 0 }

                for corner = 1, 4 do

                    local v = corners[corner]
                    table.insert(lists.vertices, v.x)
                    table.insert(lists.vertices, v.y)
                    table.insert(lists.vertices, v.z)

                    table.insert(lists.texCoords, coords[corner * 2 - 1])
                    table.insert(lists.texCoords, coords[corner * 2])

                    -- The material adds its light to the picture: darker is fainter.
                    table.insert(lists.colors, color[1] * alpha)
                    table.insert(lists.colors, color[2] * alpha)
                    table.insert(lists.colors, color[3] * alpha)
                    table.insert(lists.colors, color[4] * alpha)

                end

                for _, offset in ipairs({ 3, 0, 1, 1, 2, 3 }) do
                    table.insert(lists.indices, base + offset)
                end

                lists.count = base + 4

            end

        end

    end

    local function Play(name, point)
        local cinematic = Client.CreateCinematic(RenderScene.Zone_Default)
        cinematic:SetCinematic(name)
        cinematic:SetCoords(Coords.GetTranslation(point))
    end

    local function Draw(bolt, now, eye)

        local age = now - bolt.start

        -- Where it ends: on its target, wherever that has gone meanwhile.
        local target = bolt.target and Shared.GetEntity(bolt.target)
        if target and target.GetOrigin and bolt.offset then
            bolt.to = target:GetOrigin() + bolt.offset
        end

        local travel = math.min(1, age / kTravelTime)
        local landed = travel >= 1
        local fade = 1
        if age > kTravelTime + kHoldTime then
            fade = math.max(0, 1 - (age - kTravelTime - kHoldTime) / kFadeTime)
        end

        if now >= bolt.nextShiver then

            bolt.nextShiver = now + kShiverEvery
            bolt.points = MakePoints(bolt.from, bolt.to, bolt.shape, landed and 0.07 or 0.03)

            -- A short corona from the rotating collar to the crown. Reuse this
            -- bolt's mesh, lifetime and distance culling, even on multi-target hits.
            local a = now * 17
            local radial = Vector(math.cos(a), 0, math.sin(a))
            bolt.corona = MakePoints(bolt.from + radial * 0.31 - Vector(0, 0.16, 0),
                bolt.from + radial * 0.43, MakeShape(6, 0.055), 0)

            -- Side branches, once it has landed: short forks off the path that end in the air.
            bolt.branches = { }
            if landed then
                for _ = 1, math.random(1, 3) do

                    local start = bolt.points[math.random(2, #bolt.points - 1)]
                    local reach = 0.5 + math.random() * 0.9
                    local stray = GetNormalizedVector(Vector(RandomSide(), RandomSide(), RandomSide())) * reach
                    table.insert(bolt.branches, MakePoints(start, start + stray, MakeShape(4, 0.16), 0))

                end
            end

        end

        local path = CutPath(bolt.points, travel)
        local tip = path[#path]

        local lists = { vertices = { }, texCoords = { }, colors = { }, indices = { }, count = 0 }

        -- (It fades by thinning out: the material takes its colour from its texture alone.)
        AddStrip(lists, path, kGlowWidth * fade, kGlowColor, fade, eye)
        AddStrip(lists, path, kCoreWidth * fade, kCoreColor, fade, eye)

        if bolt.corona then
            AddStrip(lists, bolt.corona, kGlowWidth * 0.56 * fade, kGlowColor, fade, eye)
            AddStrip(lists, bolt.corona, kCoreWidth * 0.55 * fade, kCoreColor, fade, eye)
        end
        for _, branch in ipairs(bolt.branches or { }) do
            AddStrip(lists, branch, kGlowWidth * 0.5 * fade, kGlowColor, fade, eye)
            AddStrip(lists, branch, kCoreWidth * 0.5 * fade, kCoreColor, fade, eye)
        end

        -- The tip: a short fat bright stretch at the bolt's leading end while it travels, and
        -- on the target once it is there.
        if #path >= 2 then
            local before = path[#path - 1]
            local back = tip - before
            if back:GetLength() > 0.001 then
                local stub = { tip - GetNormalizedVector(back) * math.min(0.3, back:GetLength()), tip }
                AddStrip(lists, stub, kGlowWidth * 2.2 * fade, kGlowColor, fade, eye)
                AddStrip(lists, stub, kCoreWidth * 3.0 * fade, kCoreColor, fade, eye)
            end
        end

        if lists.count > 0 then

            bolt.mesh:SetIndices(lists.indices, #lists.indices)
            bolt.mesh:SetTexCoords(lists.texCoords, #lists.texCoords)
            bolt.mesh:SetVertices(lists.vertices, #lists.vertices)
            bolt.mesh:SetColors(lists.colors, #lists.colors)

        end

        if bolt.light then
            bolt.light:SetCoords(Coords.GetTranslation(tip))
            bolt.light:SetIntensity((landed and 7 or 4) * fade)
        end

        if landed and not bolt.landed then
            bolt.landed = true
            Play(kLandCinematic, bolt.to)
        end

    end

    local function Remove(bolt)

        if bolt.mesh then
            DynamicMesh_Destroy(bolt.mesh)
            bolt.mesh = nil
        end

        if bolt.light then
            Client.DestroyRenderLight(bolt.light)
            bolt.light = nil
        end

    end

    local function GetEye()

        local player = Client.GetLocalPlayer()
        if player and player.GetViewCoords then
            return player:GetViewCoords().origin
        end
        return nil

    end

    Client.HookNetworkMessage("SiegeXTeslaSpark", function(message)

        local ok, err = pcall(function()

            local from, to = message.from, message.to

            StartSoundEffectAtOrigin(kZapSound, from, 1)

            -- (Never more than a handful at a time, whatever happens.)
            if #bolts >= kMaxBolts then
                Remove(table.remove(bolts, 1))
            end

            local length = (to - from):GetLength()
            local corners = math.max(6, math.min(28, math.ceil(length / kBoltStep) + 1))

            local bolt = { from = from, to = to, start = Shared.GetTime(), nextShiver = 0,
                           shape = MakeShape(corners, kBoltSway) }

            -- Its end follows the target, as far off the target's origin as it landed.
            local target = message.target and message.target ~= Entity.invalidId and Shared.GetEntity(message.target)
            if target and target.GetOrigin then
                bolt.target = message.target
                bolt.offset = to - target:GetOrigin()
            end

            bolt.mesh = DynamicMesh_Create()
            bolt.mesh:SetMaterial(kBoltMaterial)

            bolt.light = Client.CreateRenderLight()
            bolt.light:SetType(RenderLight.Type_Point)
            bolt.light:SetCastsShadows(false)
            bolt.light:SetRadius(6)
            bolt.light:SetIntensity(4)
            bolt.light:SetColor(Color(0.60, 0.80, 1.0, 1))
            bolt.light:SetCoords(Coords.GetTranslation(from))

            table.insert(bolts, bolt)

        end)

        if not ok then
            Shared.Message("Siege Tesla Coil spark (client) failed: " .. tostring(err))
        end

    end)

    local boltErrorTold = false

    Event.Hook("UpdateRender", function()

        if #bolts == 0 then
            return
        end

        local ok, err = pcall(function()

            local now = Shared.GetTime()
            local eye = GetEye()

            for index = #bolts, 1, -1 do

                local bolt = bolts[index]

                if not eye or now >= bolt.start + kTravelTime + kHoldTime + kFadeTime then
                    Remove(bolt)
                    table.remove(bolts, index)
                else
                    Draw(bolt, now, eye)
                end

            end

        end)

        if not ok then

            -- Whatever went wrong, nothing is left hanging in the air.
            for _, bolt in ipairs(bolts) do
                Remove(bolt)
            end
            bolts = { }

            if not boltErrorTold then
                boltErrorTold = true
                Shared.Message("Siege Tesla Coil lightning failed: " .. tostring(err))
            end

        end

    end)

end

Shared.LinkClassToMap("TeslaCoil", TeslaCoil.kMapName, networkVars)
