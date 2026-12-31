-- SiegeX optional module: Lerk dragon breath, the fire.
--
-- The breath looks like the marine flamethrower: the same flame trail, fixed to the Lerk's mouth
-- and pointing along the line the breath burns (DragonBreath.lua), so it stays in front of
-- the Lerk however fast it flies. The trail is as long as the breath reaches and is stiffer than
-- the flamethrower's, which bends behind a marine that turns; it stops at walls, with the
-- flamethrower's burn mark there, and has the flamethrower's sound.
--
-- The server (and the Lerk's own prediction) sets siegeBreathUntil on every tick of the breath;
-- every client shows the fire of every Lerk it sees until that time.

Script.Load("lua/siegex/dragon/Settings.lua")


local networkVarsExt =
{
    siegeBreathUntil = "time"
}

local stockOnCreate = Lerk.OnCreate
function Lerk:OnCreate()

    stockOnCreate(self)

    self.siegeBreathUntil = 0

end

if Client then

    local kLoopSound = PrecacheAsset("sound/NS2.fev/marine/flamethrower/attack_loop")
    local kImpactCinematic = PrecacheAsset("cinematics/marine/flamethrower/flame_impact3.cinematic")

    -- The flamethrower's own trails: the first person one leaves the middle of the view free.
    local kFirstPersonTrail =
    {
        PrecacheAsset("cinematics/marine/flamethrower/flame_trail_1p_part1.cinematic"),
        PrecacheAsset("cinematics/marine/flamethrower/flame_trail_1p_part2.cinematic"),
        PrecacheAsset("cinematics/marine/flamethrower/flame_trail_1p_part2.cinematic"),
        PrecacheAsset("cinematics/marine/flamethrower/flame_trail_1p_part2.cinematic"),
        PrecacheAsset("cinematics/marine/flamethrower/flame_trail_1p_part3.cinematic"),
        PrecacheAsset("cinematics/marine/flamethrower/flame_trail_1p_part3.cinematic"),
    }

    local kThirdPersonTrail =
    {
        PrecacheAsset("cinematics/marine/flamethrower/flame_trail_part1.cinematic"),
        PrecacheAsset("cinematics/marine/flamethrower/flame_trail_part2.cinematic"),
        PrecacheAsset("cinematics/marine/flamethrower/flame_trail_part2.cinematic"),
        PrecacheAsset("cinematics/marine/flamethrower/flame_trail_part2.cinematic"),
        PrecacheAsset("cinematics/marine/flamethrower/flame_trail_part2.cinematic"),
        PrecacheAsset("cinematics/marine/flamethrower/flame_trail_part2.cinematic"),
        PrecacheAsset("cinematics/marine/flamethrower/flame_trail_part3.cinematic"),
        PrecacheAsset("cinematics/marine/flamethrower/flame_trail_part3.cinematic"),
    }

    local kFadeOut =
    {
        PrecacheAsset("cinematics/marine/flamethrower/flame_residue_1p_part1.cinematic"),
        PrecacheAsset("cinematics/marine/flamethrower/flame_residue_1p_part2.cinematic"),
        PrecacheAsset("cinematics/marine/flamethrower/flame_residue_1p_part2.cinematic"),
        PrecacheAsset("cinematics/marine/flamethrower/flame_residue_1p_part3.cinematic"),
        PrecacheAsset("cinematics/marine/flamethrower/flame_residue_1p_part3.cinematic"),
        PrecacheAsset("cinematics/marine/flamethrower/flame_residue_1p_part3.cinematic"),
    }

    -- Where the fire leaves the Lerk, from the eye: a little below it and in front.
    local kMouthFirstPerson = Vector(0, -0.18, 0.5)
    local kMouthThirdPerson = Vector(0, -0.05, 0.45)
    local kEyeHeight = 0.5          -- the Lerk's eyes above its feet (Lerk.lua, kViewOffsetHeight)

    -- The same for other players' view of a Lerk that is drawn larger (the dragon Lerk,
    -- DragonLerk.lua): its eyes stay where they are, its mouth moves with its model, away
    -- from the feet.
    local function GetMouthThirdPerson()

        local scale = SiegeXDragon.scale()
        return Vector(0, (kEyeHeight + kMouthThirdPerson.y) * scale - kEyeHeight, kMouthThirdPerson.z * scale)

    end

    local kImpactInterval = 0.3     -- seconds between burn marks on the wall the fire hits
    local kIdleTime = 3             -- seconds without breath after which a Lerk's trail is removed

    -- One entry for every Lerk that breathes or did so a moment ago, by entity id:
    -- { trail, firstPerson, sound, idleSince, nextImpact }
    local fires = { }

    -- The eye, looking along the breath. The trail is laid out along the z axis of this.
    local function GetBreathCoords(lerk)
        return Coords.GetLookIn(lerk:GetEyePos(), SiegeXDragon.direction(lerk))
    end

    -- How many flames the trail is made of: one every breathFlameSpacing metres.
    function SiegeXDragon.segments(range)

        local spacing = math.max(0.5, SiegeXDragon.breathFlameSpacing or 1.5)
        return math.max(4, math.min(32, math.floor(range / spacing + 0.5) + 1))

    end

    local function CreateTrail(lerk, firstPerson)

        local range = SiegeXDragon.breathRange
        local trail = Client.CreateTrailCinematic(RenderScene.Zone_Default)

        trail:SetCinematicNames(firstPerson and kFirstPersonTrail or kThirdPersonTrail)
        trail:AttachToFunc(lerk, TRAIL_ALIGN_Z, firstPerson and kMouthFirstPerson or GetMouthThirdPerson(),
            function(attached)
                -- No coords for a Lerk that is gone: the trail then does nothing this frame.
                if attached and attached.GetEyePos then
                    return GetBreathCoords(attached)
                end
            end)

        trail:SetFadeOutCinematicNames(kFadeOut)
        trail:SetIsVisible(false)
        trail:SetRepeatStyle(Cinematic.Repeat_Endless)
        trail:SetOptions({
            numSegments = SiegeXDragon.segments(range),
            collidesWithWorld = true,
            visibilityChangeDuration = 0.25,
            fadeOutCinematics = true,
            stretchTrail = false,
            trailLength = range + 0.5,
            -- Stiff: the far end follows the mouth at once, so the fire stays in front of a
            -- Lerk at full speed (the flamethrower uses 0.1 to 0.5 here and trails behind).
            minHardening = 0.8,
            maxHardening = 2.5,
            hardeningModifier = 1,
            trailWeight = 0.15
        })

        return trail

    end

    local function StopSound(lerk, fire)

        if fire.sound then
            fire.sound = false
            if lerk then
                Shared.StopSound(lerk, kLoopSound)
            end
        end

    end

    -- Removes the fire of one Lerk. The Lerk may already be gone, except when its sound plays:
    -- Lerk:OnDestroy below comes here first.
    local function RemoveFire(lerkId, lerk)

        local fire = fires[lerkId]
        if not fire then
            return
        end

        StopSound(lerk, fire)

        if fire.trail then
            Client.DestroyTrailCinematic(fire.trail)
            fire.trail = nil
        end

        fires[lerkId] = nil

    end

    -- The flamethrower's burn mark where the fire meets a wall.
    local function ShowImpact(lerk)

        local coords = GetBreathCoords(lerk)
        local startPoint = coords.origin
        local endPoint = startPoint + coords.zAxis * SiegeXDragon.breathRange

        local trace = Shared.TraceRay(startPoint, endPoint, CollisionRep.Default, PhysicsMask.Flame, EntityFilterAll())

        if trace.fraction < 1 and trace.entity == nil then

            local angles = Angles(0, 0, 0)
            angles.yaw = GetYawFromVector(trace.normal)
            angles.pitch = GetPitchFromVector(trace.normal) + (math.pi / 2)

            local normalCoords = angles:GetCoords()
            normalCoords.origin = trace.endPoint

            Shared.CreateEffect(nil, kImpactCinematic, nil, normalCoords)

        end

    end

    local function UpdateLerk(lerk, now, localPlayer)

        local lerkId = lerk:GetId()
        local fire = fires[lerkId]
        local breathing = (lerk.siegeBreathUntil or 0) > now and lerk:GetIsAlive()

        if not breathing and not fire then
            return
        end

        if not fire then
            fire = { }
            fires[lerkId] = fire
        end

        if breathing then

            local firstPerson = lerk == localPlayer and localPlayer:GetIsFirstPerson()

            -- The view changed (first person, third person): the other trail is needed.
            if fire.trail and fire.firstPerson ~= firstPerson then
                Client.DestroyTrailCinematic(fire.trail)
                fire.trail = nil
            end

            if not fire.trail then
                fire.trail = CreateTrail(lerk, firstPerson)
                fire.firstPerson = firstPerson
            end

            fire.trail:SetIsVisible(true)
            fire.idleSince = nil

            if not fire.sound then
                fire.sound = true
                Shared.PlaySound(lerk, kLoopSound)
            end

            if now >= (fire.nextImpact or 0) then
                fire.nextImpact = now + kImpactInterval
                ShowImpact(lerk)
            end

        else

            if fire.trail then
                fire.trail:SetIsVisible(false)
            end

            StopSound(lerk, fire)

            fire.idleSince = fire.idleSince or now
            if now - fire.idleSince > kIdleTime then
                RemoveFire(lerkId, lerk)
            end

        end

    end

    local function UpdateFires()

        local now = Shared.GetTime()
        local localPlayer = Client.GetLocalPlayer()
        local seen = { }

        for _, lerk in ientitylist(Shared.GetEntitiesWithClassname("Lerk")) do
            seen[lerk:GetId()] = true
            UpdateLerk(lerk, now, localPlayer)
        end

        -- A Lerk that left without Lerk:OnDestroy having been here (it should not happen).
        for lerkId in pairs(fires) do
            if not seen[lerkId] then
                RemoveFire(lerkId, nil)
            end
        end

    end

    local broken = false

    Event.Hook("UpdateRender", function()

        if broken then
            return
        end

        -- One failure must not stop the rest of the frame, nor repeat every frame.
        local ok, err = pcall(UpdateFires)
        if not ok then
            broken = true
            Shared.Message("Siege dragon breath effect stopped: " .. tostring(err))
        end

    end)

    -- The sound hangs on the Lerk and the trail asks it where it is, so both go before it does.
    local stockOnDestroy = Lerk.OnDestroy
    function Lerk:OnDestroy()

        pcall(RemoveFire, self:GetId(), self)

        stockOnDestroy(self)

    end

end

Shared.LinkClassToMap("Lerk", Lerk.kMapName, networkVarsExt, true)
