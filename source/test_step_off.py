"""A marine bot on top of a power node steps off; one on a real ledge does not (field/Sidestep.lua). No arguments."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
code = (Path(__file__).resolve().parents[1] / "output/lua/siegex/field/Sidestep.lua").read_text()
w = LuaRuntime(); w.execute("""
V={} V.__index=V function Vector(x,y,z) if type(x)=='table' then return Vector(x.x,x.y,x.z) end return setmetatable({x=x,y=y,z=z},V) end V.__add=function(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end V.__sub=function(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end V.__mul=function(a,n) return Vector(a.x*n,a.y*n,a.z*n) end
function V:GetLength() return math.sqrt(self.x^2+self.y^2+self.z^2) end function V:GetLengthXZ() return math.sqrt(self.x^2+self.z^2) end function V:DotProduct(b) return self.x*b.x+self.y*b.y+self.z*b.z end function V:CrossProduct(b) return Vector(self.y*b.z-self.z*b.y,self.z*b.x-self.x*b.z,self.x*b.y-self.y*b.x) end
function GetNormalizedVector(v) local l=v:GetLength() return l>0 and v*(1/l) or v end
Server={} now=10 kTeam1Index=1 Move={Jump=1} function AddMoveCommand(a,b) return bit.bor(a,b) end function RemoveMoveCommand(a,b) return bit.band(a,bit.bnot(b)) end CollisionRep={} PhysicsMask={} function EntityFilterOneAndIsa() end function HasMixin(e,m) return m=='Construct' end
function GetEntitiesForTeamWithinRange() return {} end kSiegeConfig={botLedgeGuard=true,botSidestep=false} notes={}
SiegeXFieldBots={walker=function() return true end,note=function(m) notes[#notes+1]=m end}
node={GetClassName=function() return 'PowerPoint' end} half=.45 depth=0 onMap=false
-- The floor at y 0, a wall from z 0.5 on, the node (or a map block) 1.8 m high round the origin.
local function inside(p) if p.z>.5 then return true end if math.abs(p.x)<half and math.abs(p.z)<half and p.y<1.8 and p.y>=-9 then return true,(not onMap) and node or nil end if p.y<depth then return true end return false end
Shared={GetTime=function() return now end,Message=error,TraceRay=function(a,b) for i=0,400 do local p=a+(b-a)*(i/400) local hit,ent=inside(p) if hit then return {fraction=i/400,entity=ent,endPoint=p} end end return {fraction=1,endPoint=b} end}
m={team=1,pos=Vector(0,1.8,0),kind='Marine',isa=function(s,c) return c==s.kind end,GetId=function() return 1 end,GetTeamNumber=function(s) return s.team end,GetOrigin=function(s) return s.pos end,GetIsOnGround=function(s) return inside(s.pos-Vector(0,.05,0)) end,GetBaseViewAngles=function() return {yaw=0} end,GetName=function() return 'Bot' end,GetIsAlive=function() return true end}
goal=Vector(20,0,-5) motion={} PlayerBot={GenerateMove=function() local d=GetNormalizedVector(goal-m.pos) return {yaw=0,commands=0,move=Vector(-d.x,0,d.z)} end}
function reset() m.pos=Vector(0,1.8,0) notes={} b=setmetatable({GetPlayer=function() return m end,GetMotion=function() motion.desiredMoveTarget=goal return motion end},{__index=PlayerBot}) end
""")
w.execute(code)
w.execute("""local right=Vector(0,0,1):CrossProduct(Vector(0,-1,0))
function run(s) for i=1,s*20 do now=now+.05 local mv=b:GenerateMove().move local d=right*mv.x+Vector(0,0,1)*mv.z local p=m.pos+d*(.05*4) if not (p.z>.45) then m.pos=Vector(p.x,m.pos.y,p.z) end if not m:GetIsOnGround() then m.pos=Vector(m.pos.x,math.max(depth,m.pos.y-.4),m.pos.z) end end end""")
w.execute("""reset() run(1.5) assert(m.pos.y==1.8 and #notes==0,'left at once') run(3) assert(m.pos.y<.1 and #notes==1,m.pos.y..' '..#notes)
m.kind='Onos' m.team=2 reset() for i=1,100 do m.sxInReach={id=1,at=now} b:GenerateMove() now=now+.05 end assert(#notes==0) m.sxInReach=nil m.kind='Marine' m.team=1   -- an Onos that strikes from up there stays
half=1.6 reset() m.pos=Vector(.4,1.8,-.3) run(5) assert(m.pos.y<.1) half=.45             -- a wide building
kSiegeConfig.botStepOff=false reset() run(8) assert(m.pos.y==1.8) kSiegeConfig.botStepOff=nil
onMap=true reset() run(8) assert(m.pos.y==1.8 and #notes==0,'a map ledge') onMap=false
depth=-6 reset() run(8) assert(m.pos.y==1.8,'too deep') depth=0
goal=Vector(.5,1.8,0) reset() run(6) assert(#notes==0) goal=Vector(20,0,-5)          -- where he is going is up here
goal=Vector(.6,0,-.6) reset() run(5) assert(m.pos.y<.1 and #notes==1,'enemy at the foot') goal=Vector(20,0,-5)
m.team=2 m.kind='Skulk' reset() run(6) assert(#notes==0)
for _,k in ipairs{'Onos','Gorge'} do m.kind=k reset() run(5) assert(m.pos.y<.1 and #notes==1 and notes[1]:find('^aliens: ')) end
-- the goal comes and goes in a fight
local go,stock=goal,PlayerBot.GenerateMove m.kind='Onos' reset() local get=b.GetMotion b.GetMotion=function() motion.desiredMoveTarget=(now%1<.4) and go or nil return motion end run(6) assert(m.pos.y<.1,'flickering goal')
reset() b.GetMotion=function() motion.desiredMoveTarget=nil return motion end run(6) assert(#notes==0) m.team=1 m.kind='Marine'""")
print("Down from a building passed")
