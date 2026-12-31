-- Optional SiegeX++ marine gravity grenade. Reuse the installed pulse assets.
local grav = SiegeXGrav
if not grav or not grav.active then return end

local kVortexCinematic = PrecacheAsset("cinematics/alien/fade/vortex.cinematic")
local kVortexStartSound = PrecacheAsset("sound/NS2.fev/alien/fade/vortex_start")
local kVortexEndSound = PrecacheAsset("sound/NS2.fev/alien/fade/vortex_end")

-- What every client shows where a grenade has landed: the grenade popping up from the ground for
-- hopTime seconds, then (the grenade gone) the vortex for exactly as long as the well is open.
-- The vortex effect file runs for some 4.5 seconds by itself, so it is looped and taken away
-- when the time is up.
local kWellMessage = "SiegeXGravWell"
Shared.RegisterNetworkMessage(kWellMessage,
{
    origin = "vector",
    hop = "float (0 to 10 by 0.05)",
    hopTime = "float (0 to 10 by 0.05)",
    duration = "float (0 to 60 by 0.05)",
})

local kPopModelName = PrecacheAsset("models/marine/grenades/gr_pulse_world.model")

if Client then

    local shown = { }       -- { from = , hop = , start = , hopTime = , duration = , model = , cinematic = }

    Client.HookNetworkMessage(kWellMessage, function(message)

        local entry = { from = Vector(message.origin), hop = message.hop, start = Shared.GetTime(), hopTime = message.hopTime, duration = message.duration }

        local modelIndex = Shared.GetModelIndex(kPopModelName)
        if modelIndex and entry.hopTime > 0 then
            entry.model = Client.CreateRenderModel(RenderScene.Zone_Default)
            entry.model:SetModel(modelIndex)
            entry.model:SetCoords(Coords.GetTranslation(entry.from))
        end

        shown[#shown + 1] = entry

    end)

    Event.Hook("UpdateClient", function()

        if #shown == 0 then
            return
        end

        local now = Shared.GetTime()

        for index = #shown, 1, -1 do

            local entry = shown[index]
            local age = now - entry.start

            if age < entry.hopTime then

                if entry.model then
                    -- Fast at first, slowing toward the top.
                    local fraction = age / entry.hopTime
                    local eased = 1 - (1 - fraction) * (1 - fraction)
                    entry.model:SetCoords(Coords.GetTranslation(entry.from + Vector(0, entry.hop * eased, 0)))
                end

            elseif age < entry.hopTime + entry.duration then

                if entry.model then
                    Client.DestroyRenderModel(entry.model)
                    entry.model = nil
                end

                if not entry.cinematic then
                    entry.cinematic = Client.CreateCinematic(RenderScene.Zone_Default)
                    if entry.cinematic then
                        entry.cinematic:SetCinematic(kVortexCinematic)
                        entry.cinematic:SetRepeatStyle(Cinematic.Repeat_Loop)
                        entry.cinematic:SetCoords(Coords.GetTranslation(entry.from + Vector(0, entry.hop, 0)))
                    end
                end

            else

                if entry.model then
                    Client.DestroyRenderModel(entry.model)
                end
                if entry.cinematic then
                    Client.DestroyCinematic(entry.cinematic)
                end
                table.remove(shown, index)

            end

        end

    end)

end

-- ---------------------------------------------------------------------------------------------
-- The weapon in the hand.
-- ---------------------------------------------------------------------------------------------

class 'GravGrenadeThrower' (GrenadeThrower)

GravGrenadeThrower.kMapName = "gravgrenade"

local kModelName = PrecacheAsset("models/marine/grenades/gr_pulse.model")
local kViewModels = GenerateMarineGrenadeViewModelPaths("gr_pulse")
local kAnimationGraph = PrecacheAsset("models/marine/grenades/grenade_view.animation_graph")

function GravGrenadeThrower:GetThirdPersonModelName()
    return kModelName
end

function GravGrenadeThrower:GetViewModelName(sex, variant)
    return kViewModels[sex][variant]
end

function GravGrenadeThrower:GetAnimationGraphName()
    return kAnimationGraph
end

function GravGrenadeThrower:GetGrenadeClassName()
    return "GravGrenade"
end

Shared.LinkClassToMap("GravGrenadeThrower", GravGrenadeThrower.kMapName, { })

-- The view model material table for the robot marines goes by weapon class name.
if GetMaterialIndexPerWeapon then

    local stockIndex = GetMaterialIndexPerWeapon
    function GetMaterialIndexPerWeapon(wepClass)
        return stockIndex(wepClass == "GravGrenadeThrower" and "PulseGrenadeThrower" or wepClass)
    end

end

-- ---------------------------------------------------------------------------------------------
-- The grenade in the air.
-- ---------------------------------------------------------------------------------------------

class 'GravGrenade' (PredictedProjectile)

GravGrenade.kMapName = "gravgrenadeprojectile"
GravGrenade.kModelName = PulseGrenade.kModelName

GravGrenade.kDetonateRadius = 0.17
GravGrenade.kClearOnImpact = false      -- it bounces off walls and ceilings and goes off where it lands
GravGrenade.kClearOnEnemyImpact = true

local networkVars = { }

AddMixinNetworkVars(BaseModelMixin, networkVars)
AddMixinNetworkVars(ModelMixin, networkVars)
AddMixinNetworkVars(TeamMixin, networkVars)

local kLifeTime = 2.5        -- it goes off where it is if it has not landed by then

function GravGrenade:OnCreate()

    PredictedProjectile.OnCreate(self)

    InitMixin(self, BaseModelMixin)
    InitMixin(self, ModelMixin)
    InitMixin(self, DamageMixin)

    if Server then
        self:AddTimedCallback(GravGrenade.TimedDetonateCallback, kLifeTime)
    end

end

-- It goes off on an enemy, or on ground it can lie on; anything steeper it bounces off.
function GravGrenade:ProcessHit(targetHit, surface, normal, endPoint)

    local onEnemy = targetHit ~= nil and GetAreEnemies(self, targetHit)
    local onGround = normal ~= nil and normal.y > 0.6

    if onEnemy or onGround or normal == nil then
        if Server then
            self:Detonate(targetHit)
        end
        return true
    end

    return false

end

function GravGrenade:ProcessNearMiss(targetHit, endPoint)

    if targetHit and GetAreEnemies(self, targetHit) then
        if Server then
            self:Detonate(targetHit)
        end
        return true
    end

end

function GravGrenade:GetDeathIconIndex()
    return kDeathMessageIcon.PulseGrenade
end

if Server then

    -- The wells that are open: { origin = , teamNumber = , openAt = , untilTime = }.
    local wells = { }

    -- from: where the grenade lies; the well opens hop metres above it, delay seconds from now.
    local function openWell(from, hop, delay, teamNumber)

        local now = Shared.GetTime()
        local duration = grav.gravTime

        wells[#wells + 1] = { origin = from + Vector(0, hop, 0), teamNumber = teamNumber, openAt = now + delay, untilTime = now + delay + duration }

        Server.SendNetworkMessage(kWellMessage, { origin = from, hop = hop, hopTime = delay, duration = duration }, true)

    end

    function GravGrenade:TimedDetonateCallback()
        self:Detonate()
    end

    -- Where it has landed the grenade pops up (gravHop metres, less under a low ceiling) for
    -- gravHopTime seconds, and the well opens at the top: at chest height, where the pull lifts
    -- players off their feet instead of dragging them along the floor. The pop is shown by the
    -- clients (see the top of this file); the grenade itself is gone from here on.
    function GravGrenade:Detonate(targetHit)

        if self.siegeGone then
            return
        end
        self.siegeGone = true

        local from = Vector(self:GetOrigin())
        local hop = grav.gravHop

        local trace = Shared.TraceRay(from + Vector(0, 0.1, 0), from + Vector(0, hop + 0.4, 0), CollisionRep.Move, PhysicsMask.Bullets, EntityFilterAll())
        if trace.fraction < 1 then
            hop = math.max(0.3, (hop + 0.3) * trace.fraction - 0.3)
        end

        openWell(from, hop, grav.gravHopTime, self:GetTeamNumber())
        DestroyEntity(self)

    end

    function GravGrenade:OnUpdate(deltaTime)

        if self.siegeGone then
            return
        end

        PredictedProjectile.OnUpdate(self, deltaTime)

        if self.siegeGone then
            return
        end

        for _, enemy in ipairs(GetEntitiesForTeamWithinRange("Alien", GetEnemyTeamNumber(self:GetTeamNumber()), self:GetOrigin(), GravGrenade.kDetonateRadius)) do
            if enemy:GetIsAlive() then
                self:Detonate()
                break
            end
        end

    end

    local kUpdateInterval = 0.1
    local nextUpdate = 0

    local function UpdateWells()

        local now = Shared.GetTime()
        if #wells == 0 or now < nextUpdate then
            return
        end
        nextUpdate = now + kUpdateInterval

        local radius = grav.gravRadius

        for index = #wells, 1, -1 do

            local well = wells[index]

            if now >= well.untilTime then

                StartSoundEffectAtOrigin(kVortexEndSound, well.origin)
                table.remove(wells, index)

            elseif now >= well.openAt then

                if not well.opened then
                    well.opened = true
                    StartSoundEffectAtOrigin(kVortexStartSound, well.origin)
                end

                local enemy = GetEnemyTeamNumber(well.teamNumber)
                for _, player in ipairs(GetEntitiesForTeamWithinRange("Player", enemy, well.origin, radius)) do
                    if player:GetIsAlive() and not player:isa("Commander") and player.siegeGravUntil ~= nil then
                        player.siegeGravPoint = well.origin
                        player.siegeGravUntil = math.min(well.untilTime, now + 0.35)
                    end
                end

            end

        end

    end

    Event.Hook("UpdateServer", function()

        local ok, err = pcall(UpdateWells)
        if not ok then
            Shared.Message("Siege gravity wells stopped: " .. tostring(err))
            wells = { }
        end

    end)

    -- Clear state on map load.
    Event.Hook("MapPostLoad", function() wells = { } end)

end

Shared.LinkClassToMap("GravGrenade", GravGrenade.kMapName, networkVars)
