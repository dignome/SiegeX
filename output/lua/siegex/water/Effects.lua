Script.Load("lua/siegex/Lifetime.lua")
local life=SiegeXLifetime
if not SiegeXWater then Script.Load("lua/siegex/water/Water.lua") end
local W=SiegeXWater
Script.Load("lua/siegex/water/SoundCounts.lua")
local surfaceGain=.75
local sounds={}
for _,group in ipairs({"plunge","surface","stroke_underwater","stroke_abovewater","bubbles","air_low","submerged"}) do
    local pool={}
    for i=1,W.soundCounts[group] do
        pool[i]=PrecacheAsset(string.format("sound/sgx_water.fev/water/%s_%02d",group,i))
    end
    sounds[group]=pool
end

-- Uniform pick excluding the last take for this swimmer and category.
local listener={}
local takes=setmetatable({}, {__mode="k"})
local function pick(history,group,volume)
    history.custom=history.custom or {}
    local path=W.override(volume,group,history.custom)
    if path then return path end
    local pool=sounds[group]
    if #pool==1 then return pool[1] end
    local prev=history[group]
    local i=math.random(#pool-(prev and 1 or 0))
    if prev and i>=prev then i=i+1 end
    history[group]=i
    return pool[i]
end

if Server then
    local nextCheck,history,spare=0,{},{}
    -- One broad phase per player. Still clear air/submersion immediately on exit.
    local function nearPool(pos)
        for pool in pairs(W.pools) do
            local b=W.bounds(pool)
            if pos.x>=b.left-4 and pos.x<=b.right+4 and pos.z>=b.back-4 and pos.z<=b.front+4 then return true end
        end
        return false
    end
    Event.Hook("UpdateServer",function()
        local now=Shared.GetTime()
        if now<nextCheck or not W.active() then return end
        nextCheck=now+.05
        local pending=spare
        for _,p in ientitylist(Shared.GetEntitiesWithClassname("Player")) do
            if W.swimmer(p) then
                local feet=p:GetOrigin()
                local top,feetPool,pool
                if nearPool(feet) then
                    top,feetPool=W.surface(feet)
                    local _,eyePool=W.surface(p:GetEyePos())
                    pool=eyePool
                end
                local under=pool~=nil
                local s=history[p]
                if s and top and not s.wet then
                    p.sxPlungePool=feetPool:GetId()
                    p.sxSplashAt=Vector(feet.x,top,feet.z)
                    p.sxPlungeSeq=(p.sxPlungeSeq+1)%256
                end
                if s and s.under and not under then
                    p.sxSurfacePool=s.eyePoolId
                    p.sxSurfaceSeq=(p.sxSurfaceSeq+1)%256
                end
                s=s or {}
                s.eyePoolId=pool and pool:GetId()
                s.wet,s.under=top~=nil,under
                if p.sxSubmerged~=under then p.sxSubmerged=under end
                if under and p:GetGameStarted() and pool.drownDamage>0 and W.player(p) then
                    if not s.damageAt then
                        s.divedAt=now
                        p.sxAirEnd=now+pool.airTime
                        s.damageAt=p.sxAirEnd
                    elseif s.pool~=pool and now<p.sxAirEnd then
                        -- Crossing a seam while submerged cannot replenish air.
                        p.sxAirEnd=math.min(p.sxAirEnd,s.divedAt+pool.airTime)
                        s.damageAt=p.sxAirEnd
                    end
                    s.pool=pool
                    -- Subsequent damage ticks must never refill the HUD.
                    if now>=s.damageAt then
                        local damage=W.drowning(p,pool)
                        p:TakeDamage(damage,nil,nil,p:GetEyePos(),nil,0,damage,kDamageType.Normal)
                        s.damageAt=math.max(s.damageAt+1,now+.8)
                    end
                else
                    if p.sxAirEnd~=0 then p.sxAirEnd=0 end
                    s.damageAt=nil
                end
                if p:GetIsAlive() then
                    pending[p]=s
                else
                    p.sxSubmerged=false
                    p.sxAirEnd=0
                end
            elseif history[p] then
                p.sxSubmerged=false
                p.sxAirEnd=0
            end
        end
        for p in pairs(history) do history[p]=nil end
        history,spare=pending,history
    end)
end

if Client then
    -- Separate listener filter, independent of the stock near-death DSP.
    local filter, lastTime
    local mix=0
    local function resetFilter()
        if filter and mix>0 then Client.SetDSPActive(filter,false) end
        mix,lastTime=0,nil
    end

    local function waterAudio(under,now)
        local dt=lastTime and math.max(0,now-lastTime) or 0
        lastTime=now
        if not filter then
            if not under or filter==false or not SoundSystem or not SoundSystem.DSP_LowPassSimple
                or not Client.CreateDSP or not Client.SetDSPActive or not Client.SetDSPFloatParameter then return end
            local id=Client.CreateDSP(SoundSystem.DSP_LowPassSimple)
            if not id or id<0 then filter=false return end
            filter=id
            Client.SetDSPActive(filter,false)
        end
        local level=under and math.min(1,mix+dt/.16) or math.max(0,mix-dt/.22)
        if level==mix then return end
        if level==0 then
            Client.SetDSPActive(filter,false)
        else
            -- Sweep logarithmically from 20 kHz to 1.2 kHz.
            Client.SetDSPFloatParameter(filter,0,20000*(1200/20000)^level)
            if mix==0 then Client.SetDSPActive(filter,true) end
        end
        mix=level
    end

    local tint,label,loop,owner,warnedDeadline,ambiencePool
    local nearby,nextCheck={},0
    local function clear()
        local sound,overlay,text=loop,tint,label
        tint,label,loop,owner,ambiencePool=nil,nil,nil,nil,nil
        life.sound(sound)
        if overlay then life.try("water tint",GUI.DestroyItem,overlay) end
        if text then life.try("water HUD",GUI.DestroyItem,text) end
    end

    local function underwater(p,now,pool)
        if owner~=p then
            clear()
            owner=p
            tint=GUIManager:CreateGraphicItem()
            tint:SetLayer(kGUILayerPlayerHUD-1)
            label=GUIManager:CreateTextItem()
            label:SetLayer(kGUILayerPlayerHUD)
            label:SetFontName(Fonts.kAgencyFB_Large)
            label:SetAnchor(GUIItem.Middle,GUIItem.Top)
            label:SetTextAlignmentX(GUIItem.Align_Center)
            label:SetDropShadowEnabled(true)
        end
        if ambiencePool~=pool then
            if loop then
                local sound=loop
                loop=nil
                life.sound(sound)
            end
            ambiencePool=pool
            local index=Shared.GetSoundIndex(pick(listener,"submerged",pool))
            if index and index~=0 then
                loop=Client.CreateSoundEffect(index)
                if loop then
                    loop:SetPositional(false)
                    loop:Start()
                end
            end
        end
        local shade=pool.tintShade
        tint:SetColor(Color(shade.x,shade.y,shade.z,pool.tintOpacity*.01))
        tint:SetSize(Vector(Client.GetScreenWidth(),Client.GetScreenHeight(),0))
        label:SetPosition(Vector(0,Client.GetScreenHeight()*.14,0))
        label:SetScale(GetScaledVector())
        local airEnd=p.sxAirEnd
        if not p:GetGameStarted() or not p.sxSubmerged or not airEnd or airEnd<=0 then
            warnedDeadline=nil
            label:SetIsVisible(false)
            return
        end
        local left=math.max(0,airEnd-now)
        if left>0 and left<=5 and warnedDeadline~=airEnd then
            Shared.PlaySound(nil,pick(listener,"air_low",pool))
            warnedDeadline=airEnd
        end
        label:SetIsVisible(true)
        label:SetColor(left<=5 and Color(1,.39,.23,1) or Color(.67,.97,1,1))
        label:SetText(left>0 and ("AIR  "..math.ceil(left).." s") or "DROWNING")
    end

    local function emit(path,pos)
        local fx=Client.CreateCinematic(RenderScene.Zone_Default)
        fx:SetCinematic(path)
        fx:SetCoords(Coords.GetTranslation(pos))
        fx:SetRepeatStyle(Cinematic.Repeat_None)
    end

    local function swimmer(p,now,localPlayer)
        local feet=p:GetOrigin()
        local top,feetPool=W.surface(feet)
        local eye=p:GetEyePos()
        local _,eyePool=W.surface(eye)
        local under=p.sxSubmerged
        local last=takes[p] or {}
        takes[p]=last
        local s=nearby[p] or {stroke=now+.45,breathe=now+.35}
        -- Initial sight or returning to range establishes a baseline only.
        local entered=s.seen and s.entry~=p.sxPlungeSeq
        if entered and (p.sxSplashAt-localPlayer:GetOrigin()):GetLength()<=20 then
            local pool=W.byId(p.sxPlungePool) or feetPool
            emit(W.effect(pool,"entry"),p.sxSplashAt)
            Shared.PlaySound(p,pick(last,"plunge",pool),.8*surfaceGain)
        end
        if s.seen and s.exit~=p.sxSurfaceSeq then
            local pool=W.byId(p.sxSurfacePool) or feetPool
            -- A short dip can deliver both counters in one snapshot. Show one burst.
            local at=top and Vector(feet.x,top,feet.z) or s.waterline
            if not entered and at and (feet-at):GetLength()<2.7 then
                emit(W.effect(pool,"surface"),at)
            end
            Shared.PlaySound(p,pick(last,"surface",pool),.75*surfaceGain)
        end
        -- Place small foam crests at the leading edge of each stroke.
        -- Separate cadence from the audio and suppress bursts on transitions.
        if entered or (s.seen and s.exit~=p.sxSurfaceSeq) then s.wake=now+.25 end
        if top and eye.y>=top and not eyePool and now>=(s.wake or 0) then
            local v=p:GetVelocity()
            local speed=math.sqrt(v.x*v.x+v.z*v.z)
            if speed>.4 then
                local dx,dz=v.x/speed,v.z/speed
                s.side=-(s.side or 1)
                local lead=math.min(.95,.38+.14*speed)
                local at=Vector(feet.x+lead*dx+s.side*.23*dz,top,
                                feet.z+lead*dz-s.side*.23*dx)
                if W.surface(at)~=top then at=Vector(feet.x,top,feet.z) end
                emit(W.effect(feetPool,"wake"),at+Vector(0,.025,0))
                s.wake=now+math.max(.19,math.min(.46,.7/speed))
            end
        end
        if top and now>=s.stroke and p:GetVelocity():GetLength()>1.4 then
            local below=under
            if p==localPlayer then below=eyePool~=nil end
            Shared.PlaySound(p,pick(last,below and "stroke_underwater" or "stroke_abovewater",eyePool or feetPool),below and .5 or .5*surfaceGain)
            s.stroke=now+.85
        end
        if under and eyePool and now>=s.breathe then
            local view=p:GetViewCoords()
            -- Keep the breath centered under the nose. In first person,
            -- clear the near plane and avoid the right-hand view model.
            local first=p==localPlayer
            local mouth=eye+view.zAxis*(first and .38 or .14)-Vector(0,first and .085 or .085,0)
            if not W.surface(mouth) then mouth=eye-Vector(0,.075,0) end
            -- The fastest bead rises 0.167 m. Leave clearance for its sprite.
            local line=W.surface(mouth)
            if line and line-mouth.y>=0.21 then emit(W.effect(eyePool,first and "exhale" or "breath"),mouth) end
            Shared.PlaySound(p,pick(last,"bubbles",eyePool),.55)
            s.breathe=now+2.1
        end
        s.waterline=top and Vector(feet.x,top,feet.z) or nil
        s.seen,s.entry,s.exit=true,p.sxPlungeSeq,p.sxSurfaceSeq
        return s
    end

    Event.Hook("UpdateClient",function()
        local now=Shared.GetTime()
        local me=Client.GetLocalPlayer()
        if not W.active() or not me then
            resetFilter()
            if owner then clear() end
            if next(nearby) then nearby={} end
            return
        end
        local playing=W.swimmer(me)
        local _,pool
        if playing then _,pool=W.surface(me:GetEyePos()) end
        if playing then waterAudio(pool and pool.muffleSound,now) else resetFilter() end
        if pool then underwater(me,now,pool)
        elseif owner then clear() end
        if now<nextCheck then return end
        nextCheck=now+.075
        local current={}
        for _,p in ipairs(GetEntitiesWithinRange("Player",me:GetOrigin(),20)) do
            if W.swimmer(p) then current[p]=swimmer(p,now,me) end
        end
        if not current[me] and playing then current[me]=swimmer(me,now,me) end
        nearby=current
    end)
    Event.Hook("ClientDisconnected",function()
        life.try("water filter",resetFilter)
        filter,mix,lastTime=nil,0,nil
        clear()
        nearby,nextCheck,warnedDeadline={},0,nil
    end)
end
