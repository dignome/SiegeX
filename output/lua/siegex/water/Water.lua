-- A location-style volume is anchored at floor level. Positive yaw turns
-- both the rendered plane and the containment tests, leaving the water level.
SiegeXWater = {pools={}, panels={}}
local W=SiegeXWater
-- The splashes, wakes and bubbles: a cinematic of the map's own for this pool
-- (entryCinematic and so on), else the bundled one in the colour the map chose.
local colours={[0]="","blue/","clear/"}
local effects,usable={},{}
W.effectFields={}
for _,name in ipairs({"exhale","breath","wake","surface","entry","impact"}) do
    effects[name]={}
    W.effectFields[name]=name.."Cinematic"
    for i=0,#colours do
        effects[name][i]=PrecacheAsset("cinematics/siegex_water/"..colours[i].."water_"..name..".cinematic")
    end
end
function W.effect(pool,name)
    local own=pool and pool[W.effectFields[name]]
    if own and own~="" then
        if usable[own]==nil then
            usable[own]=own:lower():match("%.cinematic$")~=nil and GetFileExists(own)
            if not usable[own] then Shared.Message("[siegex] Water cinematic not found: "..own) end
        end
        if usable[own] then return own end
    end
    return effects[name][pool and pool.effectColor or 0] or effects[name][0]
end
function W.active() return next(W.pools)~=nil end
function W.player(p)
    return p and p:isa("Player") and p:GetIsAlive() and p:GetIsOnPlayingTeam()
        and not p:isa("Commander") and not p:isa("Embryo")
end

-- Drowning per second. The big lifeforms lose at least a tenth of their health, biomass included.
function W.drowning(p,pool)
    local damage=pool.drownDamage
    if damage>0 and (p:isa("Onos") or p:isa("Fade") or p:isa("Vokex")) then
        damage=math.max(damage,math.ceil(p:GetMaxHealth()/10))
    end
    return damage
end

-- Who swims, splashes and hears the water: playing teams and players in the
-- ready room. Drowning and water switches stay with W.player.
function W.swimmer(p)
    if W.player(p) then return true end
    return p and p:isa("Player") and p:GetIsAlive() and p:GetTeamNumber()==kTeamReadyRoom
        and not p:isa("Spectator") and not p:isa("Commander") and not p:isa("Embryo")
end

-- A zero override inherits the shared movement time used by existing levels.
function W.duration(pool,group)
    local t=group=="drain" and pool.drainTime or pool.fillTime
    return t>0 and t or math.max(.1,pool.travelTime)
end

function W.phase(pool,now)
    local left=pool.sumpFinish-(now or Shared.GetTime())
    if left<=0 then return pool.motion==1 and 0 or 1,nil,0 end
    local drain=W.duration(pool,"drain")
    local fill=W.duration(pool,"fill")
    if pool.motion==1 then return math.min(1,left/drain),"drain",left end
    if pool.motion==2 or left<=fill then return math.max(0,1-left/fill),"fill",left end
    local remaining=left-fill-pool.holdTime
    if remaining>0 then return math.min(1,remaining/drain),"drain",remaining end
    return 0,"hold",left-fill
end
function W.height(pool,now)
    local depth=pool.scale.y*.479
    local high,low=depth,0
    if pool.action==2 then
        if pool.targetHeight>0 then high=math.min(depth,pool.targetHeight) end
    elseif pool.action~=0 then low=math.min(depth,pool.targetHeight) end
    local level=low+(high-low)*W.phase(pool,now)
    if level>0 then return pool:GetOrigin().y+level end
end

-- Pools are fixed boxes. Only the surface height moves during a sump cycle.
function W.bounds(pool)
    local b=pool.sxBounds
    if b then return b end
    local o=pool:GetOrigin()
    local ax,az=pool.sxAxes.xAxis,pool.sxAxes.zAxis
    local x,z=pool.scale.x*.2395,pool.scale.z*.2395
    local dx=math.abs(ax.x)*x+math.abs(az.x)*z+.01
    local dz=math.abs(ax.z)*x+math.abs(az.z)*z+.01
    b={left=o.x-dx,right=o.x+dx,back=o.z-dz,front=o.z+dz,low=o.y-.015,high=o.y+pool.scale.y*.479}
    pool.sxBounds=b
    return b
end

function W.contains(pool,x,z)
    local o=pool:GetOrigin()
    local dx,dz=x-o.x,z-o.z
    local axes=pool.sxAxes
    return math.abs(dx*axes.xAxis.x+dz*axes.xAxis.z)<=pool.scale.x*.2395
       and math.abs(dx*axes.zAxis.x+dz*axes.zAxis.z)<=pool.scale.z*.2395
end

function W.surface(pos)
    local best,volume
    for pool in pairs(W.pools) do
        local b=W.bounds(pool)
        if pos.x>=b.left and pos.x<=b.right and pos.z>=b.back and pos.z<=b.front
            and pos.y>=b.low and pos.y<=b.high and W.contains(pool,pos.x,pos.z) then
            local y=W.height(pool)
            if y and pos.y<=y and (not best or y>best) then best,volume=y,pool end
        end
    end
    return best,volume
end

function W.link(panel)
    if not panel or panel.emitMessage=="" then return end
    local selected
    for pool in pairs(W.pools) do
        if pool.action~=0 and pool.listenMessage==panel.emitMessage and pool.listenChannel==panel.emitChannel
            and (pool:GetOrigin()-panel:GetOrigin()):GetLengthSquared()<=panel.signalRange^2 and (not selected or pool.sumpFinish>selected.sumpFinish) then
            selected=pool
        end
    end
    return selected
end
