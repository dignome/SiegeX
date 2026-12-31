-- Cosmetic only. Use the actual end of the shot, including any obstruction.
if not SiegeXWater then Script.Load("lua/siegex/water/Water.lua") end
local W=SiegeXWater
local event="SiegeXWaterImpact"
Shared.RegisterNetworkMessage(event,{point="vector",poolId="entityid"})
local sounds={}
for i=1,4 do
    sounds[i]=PrecacheAsset(string.format("sound/sgx_water.fev/water/stroke_abovewater_%02d",i))
end

if Client then
    local nextSound,take=0,0
    local history={}
    local count,far,previous=0,0,{}
    Event.Hook("UpdateClient",function() count,far=0,0 end)
    Client.HookNetworkMessage(event,function(msg)
        if not W.active() then return end
        local now=Shared.GetTime()
        local camera=GetRenderCameraCoords and GetRenderCameraCoords()
        local dist=camera and (camera.origin-msg.point):GetLengthSquared() or 0
        local distant=dist>30*30
        local show=count<6 and dist<60*60 and (not distant or far<1)
        if show then
            for i=1,count do
                if (previous[i]-msg.point):GetLengthSquared()<(distant and 4 or .36) then show=false break end
            end
        end
        if show then
            count=count+1
            previous[count]=msg.point
            if distant then far=far+1 end
            local fx=Client.CreateCinematic(RenderScene.Zone_Default)
            if fx then
                fx:SetCinematic(W.effect(W.byId(msg.poolId),"impact"))
                fx:SetCoords(Coords.GetTranslation(msg.point))
                fx:SetRepeatStyle(Cinematic.Repeat_None)
            end
        end
        if now>=nextSound or now<nextSound-.14 then
            nextSound=now+.14
            take=take%#sounds+1
            local sound=W.override(W.byId(msg.poolId),"impact",history) or sounds[take]
            Shared.PlayWorldSound(nil,sound,nil,msg.point,.16)
        end
    end)
end
if not Server then return end

local function crossing(a,b)
    local dy=b.y-a.y
    if dy==0 then return end
    local first,point,source
    for pool in pairs(W.pools) do
        local box=W.bounds(pool)
        local outside=(a.x<box.left and b.x<box.left) or (a.x>box.right and b.x>box.right)
            or (a.z<box.back and b.z<box.back) or (a.z>box.front and b.z>box.front)
            or (a.y<box.low and b.y<box.low) or (a.y>box.high and b.y>box.high)
        local y=not outside and W.height(pool)
        if y then
            local t=(y-a.y)/dy
            if t>0 and t<=1 and (not first or t<first) then
                local x,z=a.x+(b.x-a.x)*t,a.z+(b.z-a.z)*t
                if W.contains(pool,x,z) then first,point,source=t,Vector(x,y+.012,z),pool end
            end
        end
    end
    return point,source
end

-- Merge overlapping pellets in a single burst. Keep automatic fire distinct.
local recent={}
local function splash(point,source)
    local now=Shared.GetTime()
    for i=#recent,1,-1 do
        local prev=recent[i]
        if now<prev.at or now-prev.at>=.045 then
            table.remove(recent,i)
        elseif (prev.point-point):GetLengthSquared()<.35*.35 then
            return
        end
    end
    recent[#recent+1]={point=point,at=now}
    local msg={point=point,poolId=source:GetId()}
    for _,player in ipairs(GetEntitiesWithinRange("Player",point,75)) do
        if not player:GetIsVirtual() then
            Server.SendNetworkMessage(player,event,msg,false)
        end
    end
end

local traceBullets=GetBulletTargets
function GetBulletTargets(startPoint,endPoint,...)
    local targets,trace,points=traceBullets(startPoint,endPoint,...)
    if trace and trace.endPoint and W.active() then
        local hit,source=crossing(startPoint,trace.endPoint)
        if hit then splash(hit,source) end
    end
    return targets,trace,points
end

-- Observe server physics only. The weapon may place its projectile ahead of
-- the eye, already across the waterline, before the first simulation step.
local function segment(a,b)
    local point,source=crossing(a,b)
    if point then splash(point,source) end
end

local function observe(controller)
    local initialize,move=controller.Initialize,controller.Move
    function controller:Initialize(start,velocity,radius,owner,...)
        initialize(self,start,velocity,radius,owner,...)
        if W.active() and owner and owner.GetEyePos then
            segment(owner:GetEyePos(),start)
        end
    end

    function controller:Move(...)
        if not W.active() then return move(self,...) end
        local before=Vector(self:GetOrigin())
        -- Both controllers report the contact point fourth, but order their
        -- other results differently. Preserve them and the in-place velocity.
        local a,b,c,contact=move(self,...)
        if contact then
            segment(before,contact)
            if not self.clearOnImpact then segment(contact,self:GetOrigin()) end
        else
            segment(before,self:GetOrigin())
        end
        return a,b,c,contact
    end
end

if ProjectileController then observe(ProjectileController) end
if PierceProjectileController then observe(PierceProjectileController) end
