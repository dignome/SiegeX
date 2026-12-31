-- Server-only relay. Changes of state occur before signal delivery so a
-- downstream listener can safely stop or restart the timer.
class 'SiegeXTimer' (Entity)
SiegeXTimer.kMapName="ns2siege_timer"

function SiegeXTimer:OnCreate()
    Entity.OnCreate(self)
    if Server then
        self:SetPropagate(Entity.Propagate_Never)
        InitMixin(self,SignalListenerMixin)
        InitMixin(self,SignalEmitterMixin)
        self.listenMessage,self.stopMessage="start",""
        self.emitMessage,self.emitChannel,self.signalRange="",0,1000
        self.emitTime,self.repeatInterval,self.maxEmissions=1,0,0
        self.autoStart,self.restartOnSignal=false,false
    end
end

if Server then
    local function playing()
        local rules=GetGamerules()
        return rules and rules:GetGameStarted()
    end

    local function stop(self)
        self.sxWaiting,self.sxDue,self.sxCount=false,nil,0
        self:SetUpdates(false)
    end

    local function start(self)
        if self.sxSending or self.emitMessage=="" or not playing() then return end
        if self.sxDue and not self.restartOnSignal then return end
        self.sxWaiting,self.sxCount=false,0
        self.sxDue=Shared.GetTime()+math.max(0,self.emitTime)
        self:SetUpdates(true,kDefaultUpdateRate)
    end

    function SiegeXTimer:Reset()
        stop(self)
        if self.autoStart and self.emitMessage~="" then
            self.sxWaiting=true
            self:SetUpdates(true,kDefaultUpdateRate)
        end
    end

    function SiegeXTimer:OnInitialized()
        self:SetSignalRange(math.max(0,self.signalRange))
        self:SetListenChannel(math.max(0,self.listenChannel))
        if self.listenMessage~="" then self:RegisterSignalListener(start,self.listenMessage) end
        if self.stopMessage~="" and self.stopMessage~=self.listenMessage then
            self:RegisterSignalListener(stop,self.stopMessage)
        end
        self:Reset()
    end

    function SiegeXTimer:OnUpdate(dt)
        if not playing() then
            if not self.sxWaiting then stop(self) end
            return
        end
        if self.sxWaiting then start(self) end
        local due=self.sxDue
        local now=Shared.GetTime()
        if not due or now<due then return end

        self.sxCount=self.sxCount+1
        if self.repeatInterval>0 and (self.maxEmissions<=0 or self.sxCount<self.maxEmissions) then
            -- Skip missed intervals after a stall instead of bursting signals.
            local period=math.max(.1,self.repeatInterval)
            self.sxDue=due+(1+math.floor((now-due)/period))*period
        else
            stop(self)
        end
        self.sxSending=true
        self:EmitSignal(self.emitChannel,self.emitMessage)
        self.sxSending=nil
    end
end

Shared.LinkClassToMap("SiegeXTimer",SiegeXTimer.kMapName,{})
