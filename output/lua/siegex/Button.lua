-- Signal-only control. Receivers own their actions and timers.
Script.Load("lua/ScriptActor.lua")
Script.Load("lua/Mixins/BaseModelMixin.lua")
Script.Load("lua/Mixins/ClientModelMixin.lua")
local ready="models/siegex/map_assets/button_ready.model"
local busy="models/siegex/map_assets/button_busy.model"
PrecacheAsset(ready)
PrecacheAsset(busy)

class 'SiegeXButton' (ScriptActor)
SiegeXButton.kMapName="ns2siege_button"
local vars={
    scale="vector", sxHalf="vector", sxCenter="vector",
    sxAssigned="boolean", sxLocked="boolean", sxReadyAt="time",
    activationTeam="integer (0 to 2)", buttonLabel="string (64)"
}
AddMixinNetworkVars(BaseModelMixin,vars)
AddMixinNetworkVars(ClientModelMixin,vars)

SiegeXButton.OnAdjustModelCoords=SXAdjustModelCoords
SiegeXButton.OnUpdateAnimationInput=SXControlAnimationInput
SiegeXButton.GetPhysicsModelAllowedOverride=SXControlNoPhysics

function SiegeXButton:OnCreate()
    ScriptActor.OnCreate(self)
    SXInitControl(self)
    InitMixin(self,BaseModelMixin)
    InitMixin(self,ClientModelMixin)
    if Server then
        InitMixin(self,SignalEmitterMixin)
        self.emitChannel,self.emitMessage,self.signalRange=0,"",1000
        self.emitOnce,self.coolDownTime=false,1
    end
    self.activationTeam=0
    self.buttonLabel="Button"
    self.sxAssigned,self.sxLocked,self.sxReadyAt=false,false,0
end

function SiegeXButton:OnInitialized()
    ScriptActor.OnInitialized(self)
    if Server then
        self.sxAssigned=self.emitMessage~=nil and self.emitMessage~=""
        self:SetSignalRange(math.max(0,self.signalRange))
        SXConfigureControl(self,ready,busy)
    end
    SiegeXButtons.panels[self]=true
end

function SiegeXButton:OnDestroy()
    SiegeXButtons.panels[self]=nil
    ScriptActor.OnDestroy(self)
end

local function allowed(self,p)
    return self.sxAssigned and p and p:isa("Player") and p:GetIsAlive()
        and p:GetIsOnPlayingTeam() and (self.activationTeam==0 or self.activationTeam==p:GetTeamNumber())
        and not p:isa("Commander") and not p:isa("Embryo")
end
function SiegeXButton:GetCanBeUsed(p,result)
    result.useSuccess=allowed(self,p)
end

if Server then
    function SiegeXButton:Reset()
        if ScriptActor.Reset then ScriptActor.Reset(self) end
        self.sxLocked,self.sxReadyAt=false,0
        SXRestoreControl(self,true)
    end

    local function rearm(self)
        if not self.sxLocked and self.sxReadyAt<=Shared.GetTime()+.001 then
            self.sxReadyAt=0
            SXRestoreControl(self,false)
        end
        return false
    end
    function SiegeXButton:OnUse(p,elapsed,result)
        local ok=allowed(self,p) and p:GetGameStarted() and SiegeXButtons.hit(p,self)~=nil
        if result then result.useSuccess=ok end
        if not ok or p.sxButtonHeld then return end
        p.sxButtonHeld=true
        local now=Shared.GetTime()
        if self.sxLocked or now<self.sxReadyAt then return end
        self.sxLocked=self.emitOnce==true
        SXActivateControl(self,self.sxLocked and math.huge or self.coolDownTime)
        if not self.sxLocked and self.coolDownTime>0 then
            self.sxReadyAt=now+self.coolDownTime
            self:AddTimedCallback(rearm,self.coolDownTime)
        end
        self:EmitSignal(self.emitChannel,self.emitMessage)
    end
end
Shared.LinkClassToMap("SiegeXButton",SiegeXButton.kMapName,vars)
