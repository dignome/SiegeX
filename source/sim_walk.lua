Script={Load=function(n) assert(loadstring(loadfiledata(n),n))() end}
Server=true now=10 kTeam1Index=1 kTeam2Index=2 kPlayerBrainTickFrametime=1/6
V={} V.__index=V
function Vector(x,y,z) if type(x)=='table' then return setmetatable({x=x.x,y=x.y,z=x.z},V) end return setmetatable({x=x,y=y,z=z},V) end
function V.__add(a,b)return Vector(a.x+b.x,a.y+b.y,a.z+b.z)end
function V.__sub(a,b)return Vector(a.x-b.x,a.y-b.y,a.z-b.z)end
function V.__unm(a)return Vector(-a.x,-a.y,-a.z)end
function V.__mul(a,b) if type(a)=='number' then a,b=b,a end return Vector(a.x*b,a.y*b,a.z*b)end
function V:DotProduct(b)return self.x*b.x+self.y*b.y+self.z*b.z end
function V:CrossProduct(b)return Vector(self.y*b.z-self.z*b.y,self.z*b.x-self.x*b.z,self.x*b.y-self.y*b.x)end
function V:GetLengthSquared()return self:DotProduct(self)end
function V:GetLength()return math.sqrt(self:DotProduct(self))end
function V:GetLengthXZ()return math.sqrt(self.x^2+self.z^2)end
function V:GetUnit()local l=self:GetLength() return l>1e-6 and self*(1/l) or Vector(0,0,0)end
function V:Normalize()local u=self:GetUnit() self.x,self.y,self.z=u.x,u.y,u.z return self end
function V:GetDistanceTo(b)return (self-b):GetLength()end
V.GetDistance=V.GetDistanceTo
GetNormalizedVector=V.GetUnit
function GetNormalizedVectorXZ(v)return Vector(v.x,0,v.z):GetUnit()end
function GetRandomDirXZ()local a=math.random()*2*math.pi return Vector(math.cos(a),0,math.sin(a))end
function GetSign(x)return x<0 and -1 or 1 end
function GetYawFromVector(v)return math.atan2(v.x,v.z)end
function GetPitchFromVector(v)return -math.asin(math.max(-1,math.min(1,v:GetUnit().y))) end
function SlerpRadians(a,b,t)local d=(b-a+math.pi)%(2*math.pi)-math.pi if math.abs(d)<t then return b end return a+(d<0 and -t or t)end
function VectorsApproxEqual(a,b,e)if a==nil or b==nil then return a==b end return (a-b):GetLength()<e end
function Finite(v)return v and v.x==v.x and v.z==v.z end
function Clamp(x,a,b)return math.max(a,math.min(b,x))end
function ConditionalValue(a,b,c)if a then return b end return c end
table.mean=function()return 0 end
local function none()end
ASSERT=assert PROFILE=none Log=none EntityFilterAll=none EntityFilterOneAndIsa=none EntityFilterMixinAndSelf=none
class=function(n)_G[n]=_G[n] or {} _G[n].__index=_G[n] return none end
kAimDebuffState={None=1,TooFast=2,UpHigh=3} PhysicsMask={} CollisionRep={} Move=setmetatable({Jump=1,MovementModifier=2,Use=4},{__call=function()return {move=Vector(0,0,0),yaw=0,pitch=0,commands=0}end})
function AddMoveCommand(c,m)return bit.bor(c,m)end function RemoveMoveCommand(c,m)return bit.band(c,bit.bnot(m))end
HasMixin=none GetNearest=none ientitylist=ipairs PointArray=function()return {}end GetEntitiesForTeamWithinRange=function()return {}end GetEntitiesWithinRange=GetEntitiesForTeamWithinRange GetEntitiesWithMixinWithinRange=GetEntitiesForTeamWithinRange GetEntitiesWithMixinForTeam=function()return ENTS or {}end kTechDataObstacleRadius='hole' function LookupTechData(t,k,d)if k=='hole' then return t end return d end
function GetLocationForPoint()end
Pathing={GetClosestPoint=function(p)return Vector(pyClosest(p.x,p.y,p.z))end,
 GetPathPoints=function(a,b,out)local r=pyPath(a.x,a.y,a.z,b.x,b.y,b.z) for i=1,#r do out[i]=Vector(r[i][1],r[i][2],r[i][3])end
   local e=out[#out] if (e-b):GetLengthXZ()<1.5 then out[#out+1]=Vector(b.x,b.y+1,b.z) end return true end}
function GetGamerules()return {GetSiegeDoorTimes=function()return 1,2 end,GetGameStarted=function()return true end,GetGameStartTime=function()return 0 end}end
Shared={GetTime=function()return now end,Message=print,GetMapName=function()return 'sg_siege2k4'end,GetEntitiesWithClassname=function(n)return n=="Ladder" and LAD and {LAD} or {} end,GetEntity=none,
 TraceCapsule=function(a,b)return {fraction=(pySolid and pySolid(a.x,a.y,a.z,b.x,b.y,b.z)) and .5 or 1}end,
 TraceRay=function(a,b)
   if math.abs(a.x-b.x)+math.abs(a.z-b.z)>.01 then return {fraction=1,endPoint=b}end
   local f=pyFloor(a.x,a.y-.6,a.z) if f and f>=b.y then return {fraction=(a.y-f)/(a.y-b.y),endPoint=Vector(a.x,f,a.z)}end
   return {fraction=1,endPoint=b}end}
Event={Hook=none}
PlayerBot={}
function setup()
  math.randomseed(seed)
  P={o=Vector(sx,sy,sz),v=Vector(0,0,0),yaw=0,ground=true}
  player={GetId=function()return 1 end,GetName=function()return 'Bot'end,GetClassName=function()return 'Marine'end,GetTeamNumber=function()return 1 end,isa=function(_,n)return n=='Marine'end,GetIsAlive=function()return true end,
   GetOrigin=function()return Vector(P.o)end,GetEyePos=function()return P.o+Vector(0,1.6,0)end,GetIsOnGround=function()return P.ground end,GetVelocity=function()return Vector(P.v)end,
   GetViewAngles=function()return {yaw=P.yaw,pitch=0,GetCoords=function()return {zAxis=Vector(math.sin(P.yaw),0,math.cos(P.yaw))}end}end,GetBaseViewAngles=function()return {yaw=0}end,Kill=function()kills=(kills or 0)+1 end}
  player.GetViewCoords=function()return player.GetViewAngles():GetCoords()end
  local goal=Vector(gx,gy,gz)
  BotMotion.isa=function(_,n)return n=='BotMotion'end
  bot=setmetatable({},{__index=PlayerBot}) motion=setmetatable({},{__index=BotMotion}) motion:Initialize(player,bot)
  function PlayerBot:_LazilyInitBrain()end function PlayerBot:GetPlayer()return player end function PlayerBot:GetMotion()return motion end
  local last=-1
  bot.brain={Update=function(_,b,move) if now-last>=1/6 then last=now motion:SetDesiredMoveDirection(nil) motion:SetDesiredMoveTarget(goal) end if sprint then move.commands=2 end end}
  if mode=='walk' then Script.Load('lua/sg_Config.lua') Script.Load('lua/siegex/FieldBots.lua')
   took='' local note=SiegeXFieldBots.note SiegeXFieldBots.note=function(t)local w=t:match('takes the ladder') or t:match('drops off') or t:match('squeezes') if w then took=took..' + '..w end return note(t)end
   for _,n in ipairs{'PhaseGateWalkIn','Sidestep','MoveTargetLevel','LevelStuck','PathStart','Walk'} do Script.Load('lua/siegex/field/'..n..'.lua')end end
end
function simulate(limit)
  local dt,t,falls,vy=1/26,0,0,0
  local goal=Vector(gx,gy,gz)
  while t<limit do
    now=now+dt t=t+dt
    local m=bot:GenerateMove(player)
    P.yaw=m.yaw
    if LAD and mode=='walk' then ladderStep(m,dt) else
    local f=Vector(math.sin(P.yaw),0,math.cos(P.yaw)) local r=f:CrossProduct(Vector(0,-1,0))
    local want=(r*m.move.x+f*m.move.z)*(sprint and 8 or 5)
    local k=P.ground and math.min(1,9*dt) or .04
    P.v=P.v+(want-P.v)*k
    if P.ground and bit.band(m.commands,1)~=0 then vy=6 P.ground=false end
    P.o=P.o+Vector(P.v.x*dt,0,P.v.z*dt)
    local fl=pyFloor(P.o.x,P.o.y,P.o.z)
    if P.ground then
      if fl and P.o.y-fl<.6 then P.o.y=fl else P.ground=false vy=0 P.from=P.o.y end
    else
      if not P.from then P.from=P.o.y end
      vy=vy-18*dt P.o.y=P.o.y+vy*dt
      if not fl then P.o=P.o-Vector(P.v.x*dt,0,P.v.z*dt) fl=pyFloor(P.o.x,P.o.y+2,P.o.z) or 0 end
      if P.o.y<=fl then P.o.y=fl P.ground=true vy=0 if P.from-fl>1.5 then falls=falls+1 end P.from=nil end
    end
    end
    falls=falls+(P.fell or 0) P.fell=0
    if (P.o-goal):GetLength()<arrive then break end
  end
  return t,falls,(P.o-goal):GetLength(),string.format('%.1f %.1f %.1f',P.o.x,P.o.y,P.o.z)..(climbed and ' climbed' or '')..(took or '')
end

-- Core's own arithmetic for a marine on foot: LadderMoveMixin, GroundMoveMixin (ground, air, gravity),
-- JumpMoveMixin, TriggerMixin's box. SLABS = floors with a thickness: { x1, z1, x2, z2, top, bottom }.
local function under(x,y,z)   -- floor the capsule's foot stands on
  local best=pyFloor(x,y-.1,z)
  for _,s in ipairs(SLABS)do
    local dx=math.max(s[1]-x,0,x-s[3]) local dz=math.max(s[2]-z,0,z-s[4]) local d=math.sqrt(dx*dx+dz*dz)
    if d<.35 then local top=s[5]-(.35-math.sqrt(.35^2-d*d)) if top<=y+.5 and (not best or top>best) then best=top end end
  end
  return best
end
local function hits(x,y,z)    -- capsule against the slabs
  for _,s in ipairs(SLABS)do
    local dx=math.max(s[1]-x,0,x-s[3]) local dz=math.max(s[2]-z,0,z-s[4]) local d=math.sqrt(dx*dx+dz*dz)
    local a,b=y+.35,y+1.55 local dy=math.max(s[6]-b,0,a-s[5])
    if d*d+dy*dy<.35^2-1e-6 then return s end
  end
end
function ladderStep(m,dt)
  local v=P.v v.y=v.y or 0
  local x,y,z=P.o.x,P.o.y,P.o.z
  local lx,lz=LAD.scale.x*.2395,LAD.scale.z*.2395 local bx,bz=math.max(math.abs(x-LAD.o.x)-lx,0),math.max(math.abs(z-LAD.o.z)-lz,0)
  local on=bx*bx+bz*bz<.35^2 and y<LAD.o.y+LAD.scale.y*.479 and y+1.9>LAD.o.y
  if on~=P.on and motion.sxWalk and motion.sxWalk.climbing then climbed=true end P.on=on
  local cp=math.cos(m.pitch) local f=Vector(math.sin(P.yaw)*cp,-math.sin(m.pitch),math.cos(P.yaw)*cp) local flat=Vector(math.sin(P.yaw),0,math.cos(P.yaw)) local r=flat:CrossProduct(Vector(0,-1,0))
  if on then
    v=v*math.max(0,1-dt*9)
    local w=r*m.move.x+f*m.move.z if math.abs(w.y)>1e-9 then w.y=GetSign(w.y) end
    local add=math.max(0,5-v:DotProduct(w)) v=v+w*math.min(add,dt*25)
  end
  local jump=bit.band(m.commands,1)~=0
  if jump and not P.held and (P.ground or on) then v.y=8.2 P.ground=false P.air=now end P.held=jump
  if P.ground then v=v*math.max(0,1-9*dt) end
  local g=on and 0 or -21.5 v.y=v.y+g*dt
  local w=r*m.move.x+flat*m.move.z local speed=sprint and 5.75 or 5
  local cur=math.min(v:GetLength(),v:DotProduct(w))
  if P.ground then local add=speed-cur if add>0 then v=v+w*math.min(add,13*dt*speed) end
  else local add=1.3-cur if add>0 then v=v+w*math.min(add,11*dt*1.3) end
    local xz=v:GetLengthXZ() v=v+w*(6*(1-math.min(1,xz/speed)^2)*dt) end
  -- move, sliding along what is hit
  local function try(dx,dy,dz) if not hits(P.o.x+dx,P.o.y+dy,P.o.z+dz) then P.o=P.o+Vector(dx,dy,dz) return true end
    -- the engine's step, 0.5 m
    if P.ground and dy==0 and not hits(P.o.x+dx,P.o.y+.5,P.o.z+dz) then local f=under(P.o.x+dx,P.o.y+.5,P.o.z+dz) if f and math.abs(f-P.o.y)<=.5 then P.o=Vector(P.o.x+dx,f,P.o.z+dz) return true end end end
  if not try(v.x*dt,0,0) then v.x=0 end if not try(0,0,v.z*dt) then v.z=0 end
  if v.y>0 or not P.ground then if not try(0,v.y*dt,0) then v.y=0 end end
  local fl=under(P.o.x,P.o.y,P.o.z)
  if P.ground and v.y<=.01+0 and fl and P.o.y-fl<.6 then P.o.y=fl v.y=0
  elseif fl and P.o.y<=fl+.02 and v.y<=0 then
    P.o.y=fl v.y=0 if P.from and P.from-fl>1.5 and not P.climbDown then P.fell=1 end P.ground=true P.from=nil P.climbDown=nil
  else P.ground=false P.from=math.max(P.from or P.o.y,P.o.y) if on then P.climbDown=true end end
  P.v=v
end
