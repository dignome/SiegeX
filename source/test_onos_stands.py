"""An Onos that gores the Command Station from 2.7 m off is not moved by SiegeX's own helpers: Sidestep.lua and AtStructure.lua together. No arguments."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
d=Path(__file__).resolve().parents[1]/'output/lua/siegex/field'
vm=LuaRuntime(); vm.execute("""V={} V.__index=V function Vector(x,y,z) if type(x)=='table' then return Vector(x.x,x.y,x.z) end return setmetatable({x=x,y=y,z=z},V) end V.__sub=function(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end V.__add=function(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end V.__mul=function(a,n) if type(a)=='number' then a,n=n,a end return Vector(a.x*n,a.y*n,a.z*n) end
function V:GetLength() return math.sqrt(self.x^2+self.y^2+self.z^2) end function V:GetLengthXZ() return math.sqrt(self.x^2+self.z^2) end function V:DotProduct(b) return self.x*b.x+self.y*b.y+self.z*b.z end function V:GetUnit() return self*(1/self:GetLength()) end function V:CrossProduct(b) return Vector(self.y*b.z-self.z*b.y,self.z*b.x-self.x*b.z,self.x*b.y-self.y*b.x) end
function GetNormalizedVector(v) local l=v:GetLength() return l>0 and v*(1/l) or v end
Server={} kSiegeConfig={botSidestep=true,botLedgeGuard=true} now=0 kTeam1Index=1 CollisionRep={Damage=1,Move=2} PhysicsMask={} Move={PrimaryAttack=1,MovementModifier=2,Jump=4} function AddMoveCommand(a,b) return bit.bor(a,b) end function RemoveMoveCommand(a,b) return bit.band(a,bit.bnot(b)) end
function EntityFilterOne() end function EntityFilterOneAndIsa() end function GetEnemyTeamNumber(t) return 3-t end function HasMixin() return true end function GetEntitiesForTeamWithinRange() return {} end
yes=function() return true end no=function() return false end
cc={GetIsAlive=yes,GetId=function() return 7 end,GetClassName=function() return 'CommandStation' end,GetOrigin=function() return Vector(0,0,0) end,GetEngagementPoint=function() return Vector(0,1.46,0) end,isa=no,GetTeamNumber=function() return 1 end}
function GetEntitiesWithMixinForTeamWithinRange(_,_,p,r) return p:GetLength()<=r and {cc} or {} end
Shared={GetEntity=function(i) return i==7 and cc or nil end,GetTime=function() return now end,Message=error,TraceRay=function(a,b,rep) for i=0,200 do local p=a+(b-a)*(i/200) if math.abs(p.x)<1.4 and math.abs(p.z)<1.4 and p.y<3.3 and p.y>0 then return {entity=cc,fraction=i/200,endPoint=p} end if p.y<=0 then return {fraction=i/200,endPoint=p} end end return {fraction=1,endPoint=b} end}
SiegeXFieldBots={alien=yes,walker=yes,note=function() end}
o={pos=Vector(0,0,-2.7),speed=Vector(0,0,6),isa=function(_,c) return c=='Onos' end,GetId=function() return 1 end,GetTeamNumber=function() return 2 end,GetIsOnGround=yes,GetName=function() return 'Bot' end}
o.GetOrigin=function(s) return s.pos end o.GetEyePos=function(s) return s.pos+Vector(0,2.5,0) end o.GetVelocity=function(s) return s.speed end o.GetViewCoords=function() return {zAxis=Vector(0,0,1)} end o.GetBaseViewAngles=function() return {yaw=0} end o.GetActiveWeapon=function() return {isa=function(_,c) return c==gun end} end gun='Gore'
BotMotion={OnGenerateMove=function(m) m.currMoveDir=m.desiredMoveTarget and GetNormalizedVector(m.desiredMoveTarget-o.pos) or Vector(0,0,0) return Vector(0,0,1),m.currMoveDir,false end} motion=setmetatable({},{__index=BotMotion})
PlayerBot={GenerateMove=function(b) motion.desiredMoveTarget=Vector(0,0,0) motion.desiredViewTarget=cc:GetEngagementPoint() local v,d=motion:OnGenerateMove(o) d=Vector(d.x,0,d.z) local r=Vector(0,0,1):CrossProduct(Vector(0,-1,0)) return {yaw=0,commands=7,move=Vector(d:DotProduct(r),0,d.z)} end}
b=setmetatable({GetPlayer=function() return o end,GetMotion=function() return motion end},{__index=PlayerBot})
-- Walks as the move says, against the station's side as well: the furthest it gets from where it stood.
function run(s) o.pos=Vector(0,0,-2.7) o.speed=Vector(0,0,0) local far,jumps=0,0 for i=1,s*30 do now=now+1/30 local m=b:GenerateMove() local r=Vector(0,0,1):CrossProduct(Vector(0,-1,0)) o.speed=(r*m.move.x+Vector(0,0,1)*m.move.z)*6.6 local p=o.pos+o.speed*(1/30) if math.abs(p.x)<2 and math.abs(p.z)<2 then p=o.pos end
 o.pos=p far=math.max(far,(p-Vector(0,0,-2.7)):GetLength()) if bit.band(m.commands,4)~=0 then jumps=jumps+1 end end return far,jumps end""")
import sys
if len(sys.argv)>1 and (Path(sys.argv[1])/'Sidestep.lua').exists(): d=Path(sys.argv[1])        # other versions of the two files
vm.execute((d/'Sidestep.lua').read_text()); vm.execute((d/'AtStructure.lua').read_text())
far,jumps=vm.eval('(function() local a,b=run(12) return string.format("%.2f %d",a,b) end)()').split()
print('moved off by',far,'m, jumps',jumps)
assert float(far)<.3 and jumps=='0'
# With Bone Shield in hand nothing holds it, and the sidestep works as ever.
vm.execute("gun='BoneShield' local far=run(4) assert(far>.5,far)")
print('Onos stands at the station passed')
