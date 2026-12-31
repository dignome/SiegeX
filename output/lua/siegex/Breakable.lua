Script.Load("lua/ScriptActor.lua")
Script.Load("lua/Mixins/BaseModelMixin.lua")
Script.Load("lua/Mixins/ClientModelMixin.lua")
Script.Load("lua/LiveMixin.lua")
Script.Load("lua/TeamMixin.lua")
Script.Load("lua/EntityChangeMixin.lua")
Script.Load("lua/UnitStatusMixin.lua")
Script.Load("lua/SelectableMixin.lua")

Script.Load("lua/siegex/SoundBank.lua")
local Bank=SiegeXSoundBank
local categories={{"damage","damage"},{"break","break"}}
local fields={damage="sxDamageIndex",["break"]="sxBreakIndex"}

-- A looping event would outlive the shattered object.
local function oneShot(path)
    local length=GetSoundEffectLength(path)
    if length and length<0 then
        Shared.Message("[siegex] Skipping looping breakable sound "..path)
        return false
    end
    return true
end

class 'SXBreakable' (ScriptActor)

-- "both" grates: the game only lets enemies hurt each other (CanEntityDoDamageTo in NS2Utility.lua:
-- marines vs aliens). Wrapped once so that, while a round runs, anyone may damage a grate whose
-- breakableBy is "both" (networked as sxAnyTeam). Everything else goes to the game's own check.
local function AllowBothTeams()
    if SXBreakable.bothPatched or not CanEntityDoDamageTo then
        return
    end
    SXBreakable.bothPatched = true
    local original = CanEntityDoDamageTo
    function CanEntityDoDamageTo(attacker, target, ...)
        if target and target.sxAnyTeam and target.GetIsAlive and target:GetIsAlive() then
            local info = GetGameInfoEntity and GetGameInfoEntity()
            if info and info:GetGameStarted() and attacker and HasMixin(attacker, "Team")
                    and (attacker:GetTeamNumber() == kTeam1Index or attacker:GetTeamNumber() == kTeam2Index) then
                return true
            end
        end
        return original(attacker, target, ...)
    end
end

SXBreakable.kMapName = "ns2siege_breakable"
local root = "models/siegex/map_assets/"
local vent = root.."vent_grate.model"
local hatch = root.."hatch.model"
local wall = root.."siege_wall.model"
local presets = {
    [vent]  = { hp=2500, side=0, label="Vent Grate", stages=true },
    [hatch] = { hp=10000, side=2, label="Hatch", stages=true },
    [wall]  = { hp=30000, side=2, label="Siege Wall" }
}
local generic = { hp=2500, side=0, label="Breakable" }
local thresholds = {75, 50, 25}
for _,model in ipairs({vent,hatch,wall}) do
    local preset=presets[model]
    PrecacheAsset(model)
    if preset.stages then
        for i=1,3 do PrecacheAsset(model:sub(1,-7).."_"..i..".model") end
    end
end

local loadModel=SXLoadMapModel

local function buildStages(self,preset)
    local custom=false
    for i=1,3 do
        local path=self["damageModel"..i]
        if path and path~="" then custom=true end
    end
    local stages={}
    for i=1,3 do
        local path=self["damageModel"..i]
        if not custom and preset.stages and self.autoStages~=false then
            path=self.sxModelName:sub(1,-7).."_"..i..".model"
        end
        if loadModel(path) then
            local percent=tonumber(self["stageHealth"..i]) or thresholds[i]
            stages[#stages+1]={model=path, percent=Clamp(percent,0,100), slot=i}
        end
    end
    -- For duplicate thresholds the later slot wins. A large hit may skip several stages.
    table.sort(stages,function(a,b)
        if a.percent==b.percent then return a.slot<b.slot end
        return a.percent>b.percent
    end)
    return stages
end

local function configureModel(self)
    local path=self.model
    if not path or path=="" then path=vent end
    local model=loadModel(path)
    if not model then
        path=vent
        model=loadModel(path)
    end
    local preset=presets[path] or generic
    self.sxModelName=path
    self.sxLabel=self.hudLabel and self.hudLabel~="" and self.hudLabel or preset.label
    self.sxStages=buildStages(self,preset)
    if loadModel(self.brokenModel) then self.sxBrokenModel=self.brokenModel end
    self.sxStockSounds=preset.stages==true
    SXConfigureBounds(self,model)
    return preset
end

local ventBreak = PrecacheAsset("sound/sgx_vents.fev/vents/break_01")
local ventHits = {}
for i = 1, 3 do
    ventHits[i] = PrecacheAsset(string.format("sound/sgx_vents.fev/vents/damage_%02d", i))
end
Shared.RegisterNetworkMessage("SXVentHit", {point="vector", pick="integer (1 to 3)"})
-- Keep the compact default message. A custom event must still play if the
-- breakable has already been destroyed by the time the final hit arrives.
Shared.RegisterNetworkMessage("SXBreakableHit", {point="vector", eventName="string (256)"})
if Client then
    local function playHit(msg)
        local player = Client.GetLocalPlayer()
        if not player then return end
        local distance = (player:GetEyePos() - msg.point):GetLength()
        local blend = math.min(1, math.max(0, (distance - 1.6) / 8.4))
        Shared.PlayWorldSound(nil, msg.eventName or ventHits[msg.pick], nil, msg.point, .30 + .1896 * blend)
    end
    Client.HookNetworkMessage("SXVentHit", playHit)
    Client.HookNetworkMessage("SXBreakableHit", playHit)
end

local networkVars = {
    sxAnyTeam="boolean", sxBroken="boolean", sxLabel="string (96)", scale="vector",
    sxHalf="vector", sxCenter="vector"
}

AddMixinNetworkVars(BaseModelMixin, networkVars)
AddMixinNetworkVars(ClientModelMixin, networkVars)
AddMixinNetworkVars(LiveMixin, networkVars)
AddMixinNetworkVars(TeamMixin, networkVars)
AddMixinNetworkVars(SelectableMixin, networkVars)

function SXBreakable:OnCreate()

    ScriptActor.OnCreate(self)

    InitMixin(self, BaseModelMixin)
    InitMixin(self, ClientModelMixin)
    InitMixin(self, LiveMixin)
    InitMixin(self, TeamMixin)
    InitMixin(self, EntityChangeMixin)
    InitMixin(self, UnitStatusMixin)
    InitMixin(self, SelectableMixin)

    -- Name and health bar when a player looks at it (see SXSelectableForHud in the shared file).
    self.GetIsSelectable = SXSelectableForHud

    if Server then
        InitMixin(self, SignalEmitterMixin)
        self.emitChannel, self.emitMessage, self.signalRange = 0, "", 1000
    end
    self.scale=Vector(1,1,1)
    self.sxHalf,self.sxCenter=Vector(0,0,0),Vector(0,0,0)
    self.sxLabel="Breakable"
    self.sxAnyTeam = false
    self.sxBroken = false
    AllowBothTeams()          -- server and client (the client predicts hits)

end

function SXBreakable:GetPhysicsModelAllowedOverride()
    return false
end

SXBreakable.OnAdjustModelCoords=SXAdjustModelCoords

local function ensureBox(self)
    if self.sxBroken then
        SXDestroyCollisionBox(self)
        return false
    end
    local half=self.sxHalf
    if half.x<=0 or half.y<=0 or half.z<=0 then return true end
    SXCreateCollisionBox(self,nil,half,self.sxCenter)
    return false
end

function SXBreakable:OnInitialized()

    ScriptActor.OnInitialized(self)

    if Server then
        local preset=configureModel(self)
        Bank.load(self,categories,fields,oneShot)
        self.sxSoundHistory={}
        self.sxHasDamageSound=self.sxDamageIndex>0 or (self.sxEvents and self.sxEvents.damage~=nil)
        self:SetModel(self.sxModelName)
        self.sxCurrentStage=self.sxModelName

        -- Scale incoming damage above the network health cap. A 30000 HP wall
        -- uses 7500 health and takes one quarter of every incoming hit.
        local hp=tonumber(self.breakHealth) or 0
        local total=math.max(1,math.floor(hp>0 and hp or preset.hp))
        local divisor = math.ceil(total / (LiveMixin.kMaxHealth or 8191))
        local health = math.ceil(total / divisor)
        self.sxDamageScale = health / total
        self:SetMaxHealth(health)
        self:SetHealth(health)
        self:SetMaxArmor(0)
        self:SetArmor(0)

        -- On the other side's team, so only the side that should break it can damage it.
        local by = tonumber(self.breakableBy)
        if not by or by==3 then by=preset.side end
        if by == 0 then
            self.sxAnyTeam = true
            self:SetTeamNumber(kTeamReadyRoom)
        else
            self:SetTeamNumber(by == 1 and kTeam2Index or kTeam1Index)
        end

    end
    -- Read the replicated state on late joins and follow subsequent breaks and resets.
    if Client and not Server then
        self:AddFieldWatcher("sxBroken",function(entity)
            if ensureBox(entity) then entity:AddTimedCallback(ensureBox,.05) end
            return true
        end)
    end
    if ensureBox(self) then self:AddTimedCallback(ensureBox,.05) end
end

-- TEH's ApplyTargetModifiers reads the mutated damage table.
function SXBreakable:ModifyDamageTaken(hit)
    hit.damage = hit.damage * (self.sxDamageScale or 1)
end

function SXBreakable:GetCanTakeDamageOverride()
    return self:GetIsAlive()
end

function SXBreakable:GetUnitNameOverride(forEntity)
    local side = self.sxAnyTeam and "both teams" or (self:GetTeamNumber()==kTeam1Index and "aliens" or "marines")
    return self.sxLabel .. " (" .. side .. " can break)"
end

function SXBreakable:GetShowUnitStatusForOverride(forEntity)
    return self:GetIsAlive()
end

if Server then
    local function soundOrigin(self)
        return SXBoxCenter(self,self.sxCenter)
    end

    local function playImpact(self, doer)
        -- A bile bomb can apply many damage ticks to a single cover.
        if doer and doer.GetTechId and doer:GetTechId() == kTechId.BileBomb then
            doer.sxVentHits = doer.sxVentHits or {}
            if doer.sxVentHits[self] then return end
            doer.sxVentHits[self] = true
        end
        local event=Bank.pick(self,"damage",self.sxSoundHistory,fields)
        local name,msg
        if event and #event<256 then
            name="SXBreakableHit"
            msg={point=soundOrigin(self),eventName=event}
        elseif self.sxStockSounds then
            local last = self.sxLastImpact
            local pick = math.random(last and 2 or 3)
            if last and pick >= last then pick = pick + 1 end
            self.sxLastImpact = pick
            name="SXVentHit"
            msg={point=soundOrigin(self),pick=pick}
        else
            return
        end
        for _, player in ipairs(GetEntitiesWithinRange("Player", msg.point, 18)) do
            if not player:GetIsVirtual() then
                Server.SendNetworkMessage(player, name, msg, false)
            end
        end
    end

    local function updateStage(self)
        self.sxStagePending=nil
        if not self:GetIsAlive() then return false end
        local percent=100*self:GetHealth()/self:GetMaxHealth()
        local model=self.sxModelName
        for _,stage in ipairs(self.sxStages) do
            if percent>stage.percent then break end
            model=stage.model
        end
        if self.sxCurrentStage~=model then
            self:SetModel(model)
            self.sxCurrentStage=model
        end
        return false
    end

    function SXBreakable:OnTakeDamage(damage, attacker, doer)
        if damage<=0 or not self:GetIsAlive() then return end
        if self.sxStockSounds or self.sxHasDamageSound then playImpact(self,doer) end
        -- LiveMixin subtracts damage after OnTakeDamage. Coalesce hits in this tick.
        if #self.sxStages>0 and not self.sxStagePending then
            self.sxStagePending=true
            self:AddTimedCallback(updateStage,.01)
        end
    end

    function SXBreakable:OnKill()
        if self.sxBrokenModel then
            self.sxBroken=true
            SXDestroyCollisionBox(self)
            self:SetModel(self.sxBrokenModel)
        end
        if self.emitMessage and self.emitMessage~="" then self:EmitSignal(self.emitChannel,self.emitMessage) end
        local sound=Bank.pick(self,"break",self.sxSoundHistory,fields)
        if not sound and self.sxStockSounds then sound=ventBreak end
        if sound then StartSoundEffectAtOrigin(sound, soundOrigin(self), 1) end
    end
end

function SXBreakable:GetCanBeHealedOverride()
    return false
end

function SXBreakable:GetSendDeathMessageOverride()
    return false
end

function SXBreakable:GetDestroyOnKill()
    return not self.sxBroken
end

-- Round reset: the grate comes back whole.
function SXBreakable:Reset()
    if ScriptActor.Reset then
        ScriptActor.Reset(self)
    end
    if Server and (self.sxBroken or self:GetIsAlive()) then
        if self.sxBroken then
            self.sxBroken=false
            self:SetIsAlive(true)
            ensureBox(self)
        end
        self:SetHealth(self:GetMaxHealth())
        self:SetArmor(self:GetMaxArmor())
        self:SetModel(self.sxModelName)
        self.sxCurrentStage,self.sxLastImpact,self.sxStagePending=self.sxModelName,nil,nil
    end
end

-- Not "used" with E (ScriptActor's default made the HUD show the use key on it).
function SXBreakable:GetCanBeUsed(player, useSuccessTable)
    useSuccessTable.useSuccess = false
end

function SXBreakable:OnDestroy()
    SXDestroyCollisionBox(self)
    ScriptActor.OnDestroy(self)
end

Shared.LinkClassToMap("SXBreakable", SXBreakable.kMapName, networkVars)
