Script.Load("lua/siegex/Lifetime.lua")
local life=SiegeXLifetime
-- SiegeX++ Shield Generator adapted for SiegeX starting defenses.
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

-- (The same make-up as the game's Sentry Battery, its plainest marine structure.)
class 'ShieldGenerator' (ScriptActor)

ShieldGenerator.kMapName = "siege_shieldgenerator"
ShieldGenerator.kModelName = PrecacheAsset("models/siege/shield_generator.model")
local kAnimationGraph = PrecacheAsset("models/siege/shield_generator.animation_graph")
local kDeathTime = 1.35             -- the "death" sequence is 1.4 s long

-- Its hum while it is up (see the Client part at the end).
local kHumSound = PrecacheAsset("sound/sgx_shield.fev/shield/hum")
local kHumVolume = 0.25             -- 0 to 1; low on purpose, it plays in the marine base all round (0.102 was lost beside other sounds)
PrecacheAsset("sound/NS2.fev/marine/structures/observatory_deploy")

local networkVars = { }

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

function ShieldGenerator:OnCreate()

    ScriptActor.OnCreate(self)

    InitMixin(self, BaseModelMixin)
    InitMixin(self, ClientModelMixin)
    InitMixin(self, LiveMixin)
    InitMixin(self, GameEffectsMixin)
    InitMixin(self, FlinchMixin, { kPlayFlinchAnimations = true })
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

    if Client then
        InitMixin(self, CommanderGlowMixin)
    end

    self:SetLagCompensated(false)
    self:SetPhysicsType(PhysicsType.Kinematic)
    self:SetPhysicsGroup(PhysicsGroup.BigStructuresGroup)

end

function ShieldGenerator:OnInitialized()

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

    elseif Client then

        InitMixin(self, UnitStatusMixin)
        InitMixin(self, HiveVisionMixin)

    end

    self:SetModel(ShieldGenerator.kModelName, kAnimationGraph)

end

function ShieldGenerator:GetReceivesStructuralDamage()
    return true
end

function ShieldGenerator:GetDamagedAlertId()
    return kTechId.MarineAlertStructureUnderAttack
end

function ShieldGenerator:GetRequiresPower()
    return false
end

function ShieldGenerator:GetHealthbarOffset()
    return 1.0
end

function ShieldGenerator:GetMapBlipType()
    return rawget(kMinimapBlipType, "ShieldGenerator") or kMinimapBlipType.Observatory
end

function ShieldGenerator:GetUnitNameOverride()
    return "Shield Generator"
end

-- Is it at work? Built and alive.
function ShieldGenerator:GetIsShielding()
    return self:GetIsAlive() and self:GetIsBuilt()
end

if Server then

    -- Built: the sound of it deploying (the model deploys by its animation graph).
    function ShieldGenerator:OnConstructionComplete()
        self:TriggerEffects("siege_shield_built")
    end

    -- Not at once: it falls apart first.
    function ShieldGenerator:GetDestroyOnKill()
        return false
    end

    function ShieldGenerator:OnKill()

        self:TriggerEffects("siege_shield_death")
        -- LiveMixin drives the death node when alive becomes false.

        self:AddTimedCallback(function(dead)
            DestroyEntity(dead)
            return false
        end, kDeathTime)

    end

end

Shared.LinkClassToMap("ShieldGenerator", ShieldGenerator.kMapName, networkVars)

if Client and kHumSound ~= "" then

    -- The hum: every Shield Generator that is built and alive carries a looping sound, started
    -- and stopped here (twice a second is often enough).
    local hums = { }
    local nextCheck = 0
    local humErrorTold = false

    local function Silence(id)
        local entry=hums[id]
        hums[id]=nil
        if entry then life.sound(entry.sound) end
    end

    local destroy=ShieldGenerator.OnDestroy
    function ShieldGenerator:OnDestroy()
        local id=self:GetId()
        if hums[id] and rawequal(hums[id].owner,self) then Silence(id) end
        if destroy then destroy(self) end
    end

    Event.Hook("ClientDisconnected",function()
        for id in pairs(hums) do Silence(id) end
        nextCheck=0
    end)

    Event.Hook("UpdateClient", function()

        local now = Shared.GetTime()
        if now < nextCheck then
            return
        end
        nextCheck = now + 0.5

        local initializing
        local ok, err = pcall(function()

            local up = { }

            for _, generator in ientitylist(Shared.GetEntitiesWithClassname("ShieldGenerator")) do

                if generator:GetIsAlive() and generator:GetIsBuilt() then

                    local id = generator:GetId()
                    up[id] = true

                    if hums[id] and not rawequal(hums[id].owner,generator) then Silence(id) end
                    -- One the engine has stopped is let go and made anew.
                    if hums[id] and not life.playing(hums[id].sound) then Silence(id) end
                    if not hums[id] then

                        local index = Shared.GetSoundIndex(kHumSound)
                        if index and index ~= 0 then

                            local sound = Client.CreateSoundEffect(index)
                            if not sound then error("could not create generator sound") end
                            hums[id]={owner=generator,sound=sound}
                            initializing=id
                            sound:SetParent(id)
                            sound:SetPositional(true)
                            sound:Start()

                            -- (As a map's ambient sound sets its own: full strength near, gone
                            -- far off. Left alone the hum fades from one metre on and is lost.)
                            if sound.SetRolloff and SoundSystem and SoundSystem.Rolloff_Linear then
                                sound:SetRolloff(SoundSystem.Rolloff_Linear)
                                sound:SetMinDistance(3)
                                sound:SetMaxDistance(14)
                            end

                            if not life.volume(sound,kHumVolume) then
                                error("generator sound unavailable")
                            end
                            initializing=nil

                        end

                    end

                end

            end

            for id, _ in pairs(hums) do
                if not up[id] then
                    Silence(id)
                end
            end

        end)

        if initializing then
            Silence(initializing)
            nextCheck=now+1
        end
        if not ok and not humErrorTold then
            humErrorTold = true
            Shared.Message("Siege Shield Generator hum failed: " .. tostring(err))
        end

    end)

end

-- How far a Shield Generator reaches, in metres: shieldGeneratorRange in SiegeX.json, for all maps or one. The server
-- tells the clients through the game info entity, as a commander's own game checks where Contamination may go, too.
local kRange = 12
function SiegeShieldRange()

    if Server then
        local list = kSiegeConfig.shieldRangeMaps or { }
        local range = tonumber(list[Shared.GetMapName()] or kSiegeConfig.shieldGeneratorRange) or kRange
        return math.floor(range * 10 + 0.5) / 10        -- as exact as the clients get it
    end

    local info = GetGameInfoEntity and GetGameInfoEntity()
    local range = info and info.ShieldRange or 0
    return range > 0 and range or kRange

end

-- The circle a commander sees round a selected one.
function ShieldGenerator:GetVisualRadius()
    return SiegeShieldRange()
end

if Server then

    local nextTell = 0
    Event.Hook("UpdateServer", function()

        local now = Shared.GetTime()
        if now < nextTell and nextTell - now <= 1 then return end
        nextTell = now + 1

        local info = GetGameInfoEntity and GetGameInfoEntity()
        local range = SiegeShieldRange()
        if info and info.ShieldRange ~= range then info.ShieldRange = range end

    end)

end

-- Is this point inside the range of a Shield Generator at work? (Any marine team's.)
function SiegeShieldCovers(point)

    local range = SiegeShieldRange()

    for _, generator in ientitylist(Shared.GetEntitiesWithClassname("ShieldGenerator")) do

        if generator:GetIsShielding() and (generator:GetOrigin() - point):GetLength() <= range then
            return true
        end

    end

    return false

end
