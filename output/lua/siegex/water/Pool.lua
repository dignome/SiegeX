Script.Load("lua/siegex/Lifetime.lua")
local life=SiegeXLifetime
if not SiegeXWater then Script.Load("lua/siegex/water/Water.lua") end
local W=SiegeXWater
Script.Load("lua/siegex/water/Audio.lua")
Script.Load("lua/ScriptActor.lua")
Script.Load("lua/Mixins/BaseModelMixin.lua")
Script.Load("lua/Mixins/ClientModelMixin.lua")

local ready="models/siegex/map_assets/button_ready.model"
local busy="models/siegex/map_assets/button_busy.model"
local water="models/siegex/map_assets/water_surface.model"
PrecacheAsset(ready)
PrecacheAsset(busy)
PrecacheAsset(water)
local click=PrecacheAsset("sound/NS2.fev/marine/pistol/press_button")
local confirm=PrecacheAsset("sound/NS2.fev/ambient/beep")
local cycleSounds={drain={},fill={}}
for group,count in pairs({drain=2,fill=3}) do
    for i=1,count do
        cycleSounds[group][i]=PrecacheAsset("sound/sgx_drain.fev/sump/"..group..i)
    end
end


-- The map gives a colour. The clients get it as a vector.
local defaultShade=Vector(.16,.18,.075)
local function shade(color)
    if color==nil then return defaultShade end
    local ok,v=pcall(function() return Vector(color.r,color.g,color.b) end)
    if not ok then ok,v=pcall(function() return Vector(color.x,color.y,color.z) end) end
    if not ok then return defaultShade end
    return Vector(Clamp(v.x,0,1),Clamp(v.y,0,1),Clamp(v.z,0,1))
end

class 'SiegeWater' (Entity)
SiegeWater.kMapName="ns2siege_water"
local fields={
    drainTime="float (0 to 120 by 0.1)", fillTime="float (0 to 120 by 0.1)",
    actionVolume="integer (0 to 100)", muteDrain="boolean", muteFill="boolean",
    swimSpeed="float (0.1 to 30 by 0.1)", riseSpeed="float (0.1 to 30 by 0.1)",
    diveSpeed="float (0.1 to 30 by 0.1)", tintOpacity="integer (0 to 100)",
    muffleSound="boolean", showSurface="boolean",
    tintShade="vector", surfaceMaterial="string (128)", effectColor="integer (0 to 2)",
    scale="vector", listenMessage="string (64)", action="integer (0 to 3)",
    motion="integer (0 to 2)", targetHeight="float (0 to 1024 by 0.01)", listenChannel="integer (0 to 65535)", sumpFinish="time",
    travelTime="float (0.1 to 120 by 0.1)", holdTime="float (0 to 600 by 0.1)"
}
W.addSoundFields(fields)
for _,field in pairs(W.effectFields) do fields[field]="string (128)" end
function SiegeWater:OnCreate()
    Entity.OnCreate(self)
    self.scale=Vector(10,5,10)
    self.listenMessage="water"
    self.motion,self.targetHeight,self.action=0,0,0
    self.listenChannel=0
    if Server then InitMixin(self,SignalListenerMixin) end
    self.sumpFinish=0
    W.initSoundFields(self)
    for _,field in pairs(W.effectFields) do self[field]="" end
    self.drainTime,self.fillTime=0,0
    self.actionVolume,self.muteDrain,self.muteFill=50,false,false
    self.swimSpeed,self.riseSpeed,self.diveSpeed=4.6,5.6,3.2
    self.tintOpacity,self.muffleSound,self.showSurface=32,true,true
    self.tintShade,self.surfaceMaterial,self.effectColor=defaultShade,"",0
    if Server then
        self.airTime,self.drownDamage=15,10
        self.damageStructures,self.structureDamage=false,10
    end
    self.travelTime=4
    self.holdTime=25
end
function SiegeWater:OnInitialized()
    if Server then
        self:SetRelevancyDistance(Math.infinity)
        self.drainTime=Clamp(self.drainTime,0,120)
        self.fillTime=Clamp(self.fillTime,0,120)
        self.actionVolume=Clamp(self.actionVolume,0,100)
        self.swimSpeed=Clamp(self.swimSpeed,.1,30)
        self.riseSpeed=Clamp(self.riseSpeed,.1,30)
        self.diveSpeed=Clamp(self.diveSpeed,.1,30)
        self.tintOpacity=Clamp(self.tintOpacity,0,100)
        self.tintShade=shade(self.tintColor)
        self.effectColor=Clamp(math.floor(tonumber(self.effectColor) or 0),0,2)
        self.airTime=math.max(0,self.airTime)
        self.drownDamage=math.max(0,self.drownDamage)
        self.structureDamage=math.max(0,tonumber(self.structureDamage) or 0)
        self.travelTime=Clamp(self.travelTime,.1,120)
        self.holdTime=Clamp(self.holdTime,0,600)
        self:SetListenChannel(Clamp(self.listenChannel,0,65535))
        self.targetHeight=Clamp(self.targetHeight,0,1024)
        if self.action~=0 and self.listenMessage~="" then
            self:RegisterSignalListener(W.start,self.listenMessage)
        end
        self:Reset()
    end
    if Server or Client then W.loadSounds(self) end
    self.sxAxes=Angles(0,self:GetAngles().yaw,0):GetCoords()
    W.pools[self]=true
end
function SiegeWater:Reset()
    if Server then
        self.motion=self.action==2 and 1 or 0
        self.sumpFinish=0
    end
end
function SiegeWater:OnDestroy()
    W.pools[self]=nil
    local clear=self.sxClear
    self.sxClear,self.sxRender=nil,nil
    if clear then life.try("water teardown",clear) end
    Entity.OnDestroy(self)
end
Shared.LinkClassToMap("SiegeWater",SiegeWater.kMapName,fields)

class 'SiegeWaterSwitch' (ScriptActor)
SiegeWaterSwitch.kMapName="ns2siege_water_switch"
local vars={emitMessage="string (64)",emitChannel="integer (0 to 65535)",signalRange="float (0 to 4096 by 0.1)"}
AddMixinNetworkVars(BaseModelMixin,vars)
AddMixinNetworkVars(ClientModelMixin,vars)
function SiegeWaterSwitch:OnCreate()
    ScriptActor.OnCreate(self)
    InitMixin(self,BaseModelMixin)
    InitMixin(self,ClientModelMixin)
    if Server then InitMixin(self,SignalEmitterMixin) end
    self.emitMessage="water"
    self.emitChannel=0
    self.signalRange=1000
end
function SiegeWaterSwitch:OnInitialized()
    ScriptActor.OnInitialized(self)
    if Server then
        self:SetSignalRange(Clamp(self.signalRange,0,4096))
        self:SetModel(ready)
    end
    W.panels[self]=true
end
function SiegeWaterSwitch:OnDestroy()
    W.panels[self]=nil
    ScriptActor.OnDestroy(self)
end
function SiegeWaterSwitch:GetCanBeUsed(p,result)
    result.useSuccess=W.player(p) and W.link(self)~=nil
end
function SiegeWaterSwitch:OnUse(p,elapsed,result)
    local pool=W.link(self)
    local ok=pool~=nil and W.player(p)
    if result then result.useSuccess=ok end
    if not Server or not ok or not p:GetGameStarted() then return end
    local now=Shared.GetTime()
    if pool.sumpFinish>now or (pool.action==1 and pool.motion==1) or (pool.action==2 and pool.motion==2)
        or (self.sxNext or 0)>now or not W.hit(p,self) then return end
    self.sxNext=now+.5
    self:EmitSignal(self.emitChannel,self.emitMessage)
    Shared.PlayWorldSound(nil,click,nil,self:GetOrigin(),1)
    Shared.PlayWorldSound(nil,confirm,nil,self:GetOrigin(),1)
end
function W.start(pool,msg)
    local now=Shared.GetTime()
    local rules=Server and GetGamerules()
    if not rules or not rules:GetGameStarted() then return end
    if pool.sumpFinish>now or msg~=pool.listenMessage then return end
    if pool.action==1 and pool.motion~=1 then
        pool.motion=1
        pool.sumpFinish=now+W.duration(pool,"drain")
    elseif pool.action==2 and pool.motion==1 then
        pool.motion=2
        pool.sumpFinish=now+W.duration(pool,"fill")
    elseif pool.action==3 then
        pool.motion=0
        pool.sumpFinish=now+W.duration(pool,"drain")+pool.holdTime+W.duration(pool,"fill")
    else return end
    for panel in pairs(W.panels) do
        local linked=W.link(panel)
        if linked and linked.sumpFinish>now then
            panel:SetModel(busy)
            panel.sxBusy=true
        end
    end
end
if Server then
    function SiegeWaterSwitch:Reset()
        if ScriptActor.Reset then ScriptActor.Reset(self) end
        self:SetModel(ready)
        self.sxBusy=false
        self.sxNext=nil
    end
    Event.Hook("UpdateServer",function()
        if not W.active() then return end
        local now=Shared.GetTime()
        for pool in pairs(W.pools) do
            if pool.sumpFinish>0 and now>=pool.sumpFinish then
                pool.sumpFinish=0
            end
        end
        for panel in pairs(W.panels) do
            if panel.sxBusy then
                local pool=W.link(panel)
                if not pool or pool.sumpFinish<=now then
                    panel:SetModel(ready)
                    panel.sxBusy=false
                end
            end
        end
    end)
end
Shared.LinkClassToMap("SiegeWaterSwitch",SiegeWaterSwitch.kMapName,vars)
if Client then
local function renderer(volume)
    local function position(y)
        local o=volume:GetOrigin()
        return Vector(o.x,y or o.y,o.z)
    end
    -- The underside is only there for a custom material, which may be one-sided.
    local surface,underside
    -- One sound for the whole pool, driven by the same clock as the water.
    local loop,phase,lastVolume,nextUpdate
    local last,customLast={},{}
    local function stopLoop()
        local sound=loop
        loop,phase,lastVolume,nextUpdate=nil,nil,nil,nil
        life.sound(sound)
    end
    local function startLoop(index,y)
        loop=Client.CreateSoundEffect(index)
        if not loop then return end
        loop:SetPositional(true)
        loop:SetCoords(Coords.GetTranslation(position(y)))
        loop:Start()
    end
    local function updateLoop(now,y)
        local _,group,remaining=W.phase(volume,now)
        if group=="hold" or volume.actionVolume==0 or (group=="drain" and volume.muteDrain)
            or (group=="fill" and volume.muteFill) then group=nil end
        if phase~=group then
            stopLoop()
            if not group then return end
            phase=group
            local custom=W.override(volume,group,customLast)
            local index=custom and Shared.GetSoundIndex(custom) or 0
            if index==0 then
                local pool,prev=cycleSounds[group],last[group]
                local i=math.random(#pool-(prev and 1 or 0))
                if prev and i>=prev then i=i+1 end
                index=Shared.GetSoundIndex(pool[i])
                last[group]=i
            end
            if not index or index==0 then return end
            if not pcall(startLoop,index,y) then
                life.sound(loop)
                loop=nil
            end
        end
        -- The phase still advances every frame. Limit sound movement and fades
        -- to 30 Hz and never restart a finished event mid-cycle.
        if loop and (not nextUpdate or now>=nextUpdate) then
            nextUpdate=now+1/30
            local duration=W.duration(volume,group)
            local fade=math.min(1,math.max(0,duration-remaining)/math.min(.10,duration*.25),
                remaining/math.min(.18,duration*.25))
            local value=volume.actionVolume*.01*fade
            local valid
            if value~=lastVolume then valid=life.volume(loop,value)
            else valid=life.playing(loop) end
            if valid and pcall(loop.SetCoords,loop,Coords.GetTranslation(position(y))) then
                lastVolume=value
            else
                local expired=loop
                loop=nil
                life.sound(expired)
            end
        end
    end
    local function clear()
        stopLoop()
        local model,below=surface,underside
        surface,underside=nil,nil
        volume.sxMaterial=nil
        if model then life.try("water surface",Client.DestroyRenderModel,model) end
        if below then life.try("water underside",Client.DestroyRenderModel,below) end
    end
    volume.sxClear=clear
    return function(now)
        local y=W.height(volume,now)
        updateLoop(now,y)
        if not y or not volume.showSurface then
            if surface and volume.sxShown then
                surface:SetIsVisible(false)
                if underside then underside:SetIsVisible(false) end
                volume.sxShown=false
            end
            return
        end
        if not surface then
            surface=Client.CreateRenderModel(RenderScene.Zone_Default)
            if not surface then return end
            surface:SetModel(Shared.LoadModel(water))
        end
        if not volume.sxMaterial then
            local path=volume.surfaceMaterial
            if path=="" then volume.sxMaterial=true
            elseif not GetFileExists(path) then
                volume.sxMaterial=true
                Shared.Message("[siegex] Water surface material not found: "..path)
            else
                if not underside then
                    underside=Client.CreateRenderModel(RenderScene.Zone_Default)
                    if underside then underside:SetModel(Shared.LoadModel(water)) end
                    volume.sxShown=false
                end
                -- A model takes another material only once it has loaded.
                if surface:GetReadyForOverrideMaterials() and (not underside or underside:GetReadyForOverrideMaterials()) then
                    surface:SetOverrideMaterial(0,path)
                    if underside then underside:SetOverrideMaterial(0,path) end
                    volume.sxMaterial=true
                end
            end
        end
        if volume.sxShownY~=y or not volume.sxShown then
            local coords=Angles(0,volume:GetAngles().yaw,0):GetCoords()
            coords.origin=position(y)
            -- Native plane is 24.384 by 16.256 m.
            coords.xAxis=coords.xAxis*(volume.scale.x*.479/24.384)
            coords.zAxis=coords.zAxis*(volume.scale.z*.479/16.256)
            surface:SetCoords(coords)
            surface:SetIsVisible(true)
            if underside then
                -- Half a turn about the x axis, a centimetre lower.
                coords.origin=position(y-.01)
                coords.yAxis,coords.zAxis=-coords.yAxis,-coords.zAxis
                underside:SetCoords(coords)
                underside:SetIsVisible(true)
            end
            volume.sxShownY=y
            volume.sxShown=true
        end
    end
end
Event.Hook("UpdateClient",function()
    local now=Shared.GetTime()
    for pool in pairs(W.pools) do
        pool.sxRender=pool.sxRender or renderer(pool)
        pool.sxRender(now)
    end
end)
Event.Hook("ClientDisconnected",function()
    for pool in pairs(W.pools) do
        local clear=pool.sxClear
        pool.sxRender,pool.sxClear,pool.sxShown=nil,nil,nil
        W.pools[pool]=nil
        if clear then life.try("water disconnect",clear) end
    end
end)
end
