"""Alien bots break a shut door between them and their goal, and leave it alone otherwise. No arguments."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root=Path(__file__).resolve().parents[1]/'output/lua/siegex'
assert '"DoorTarget", "BreakDoor"' in (root/'FieldBots.lua').read_text()
vm=LuaRuntime(); vm.execute("""
V={} V.__index=V function Vector(x,y,z) if type(x)=='table' then return Vector(x.x,x.y,x.z) end return setmetatable({x=x,y=y,z=z},V) end V.__sub=function(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end V.__add=function(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end
V.__mul=function(a,n) return Vector(a.x*n,a.y*n,a.z*n) end function V:GetLength() return math.sqrt(self.x^2+self.y^2+self.z^2) end function V:GetLengthXZ() return math.sqrt(self.x^2+self.z^2) end function V:DotProduct(b) return self.x*b.x+self.y*b.y+self.z*b.z end function V:GetUnit() return self*(1/self:GetLength()) end
function Clamp(v,a,b) return math.max(a,math.min(b,v)) end function AddMoveCommand(a,b) return bit.bor(a,b) end Move={PrimaryAttack=1} CollisionRep={} PhysicsMask={} kTeam1Index=1 Server={} kSiegeConfig={}
now=10 queries=0 notes={} hiding=false human=false budget=true function TEHBotHasHumanOrder() return human end
-- A corridor along z with the door across it at z=0; the goal lies beyond. wide: the model's width lies along the other axis.
door={hp=4320,locked=true,target=true,isa=function(_,c) return c=='SiegeBreakableDoor' end,GetTeamNumber=function() return 1 end,GetIsLocked=function(s) return s.locked end,GetHealth=function(s) return s.hp end,GetIsBotTarget=function(s) return s.target end,GetId=function() return 9 end,GetOrigin=function() return Vector(0,1.5,0) end,
 GetDoorObstacleBox=function(s) return Vector(0,1,0),turned and Vector(.75,2.5,1.5) or Vector(1.5,2.5,.75) end,GetAngles=function() return {GetCoords=function() return turned and {xAxis=Vector(0,0,1),zAxis=Vector(1,0,0)} or {xAxis=Vector(1,0,0),zAxis=Vector(0,0,1)} end} end}
function PointArray() return {} end function PathInfoArray() return {} end
around=false known=true
local function way(a,b,points,through) queries=queries+1 local n=math.ceil((b-a):GetLength()/1.1) local cross=(a.z<0)~=(b.z<0)
 for i=1,n do local p=a+(b-a)*(i/n) if cross and not through and not around and door.locked and math.abs(p.z)<.75+.3 then return true end points[#points+1]=p+Vector(0,1,0) end return true end
Pathing={Agent_Default=0,GetClosestPoint=function(p) return Vector(p.x,0,p.z) end,GetPathPoints=function(a,b,p) return way(a,b,p) end,GetPathPointsForTeam=function(_,t,a,b,p,i) assert(t==2 and i) return known and way(a,b,p,true) end}
marine={isa=function(_,c) return c=='Player' end,GetIsAlive=function() return true end,GetOrigin=function() return mpos end,GetId=function() return 5 end} mpos=Vector(0,0,8)
Shared={GetTime=function() return now end,GetEntity=function(i) return i==9 and door or i==5 and marine or nil end,GetEntitiesWithClassname=function() return doors or {door} end,
 TraceRay=function(a,b,_,_,skip) assert(skip(marine) and not skip(door)) for i=0,100 do local p=a+(b-a)*(i/100) if math.abs(p.z)<.12 and math.abs(p.x)<1.3 and p.y<3 then return {entity=door} end end return {} end}
function ientitylist(l) return ipairs(l) end
function GetEntitiesForTeamWithinRange(c,t,p,r) assert(c=='Player' and t==1) return (mpos-p):GetLength()<=r and {marine} or {} end
SiegeXFieldBots={alien=function(p) return p.alive end,note=function(m) notes[#notes+1]=m end,probe=function() return budget end,hidden=function() return hiding end,canReach=function(_,a,b) return (a.z<0)==(b.z<0) end}
for _,n in ipairs({'Gore','BiteLeap','LerkBite','SwipeBlink','SwipeShadowStep','VolleyRappel','SpitSpray'}) do _G[n]={kMapName=n} end
for _,n in ipairs({'Onos','Skulk','Lerk','Fade','Vokex','Prowler','Gorge'}) do _G['k'..n..'BrainActions']={function() return {name='attack',weight=50} end} end
function make(class,z,eye) local p={alive=true,class=class,pos=Vector(0,0,z),scalar=1,gun='x'} p.isa=function(s,c) return c==s.class or c=='Player' end p.GetClassName=function(s) return s.class end p.GetName=function() return 'Bot' end p.GetId=function() return 3 end p.GetTeamNumber=function() return 2 end
 p.GetOrigin=function(s) return s.pos end p.GetEyePos=function(s) return s.pos+Vector(0,eye,0) end p.GetHealthScalar=function(s) return s.scalar end p.GetActiveWeapon=function(s) return {GetMapName=function() return s.gun end} end p.GetWeapon=function(_,n) return n end p.SetActiveWeapon=function(s,n) s.gun=n end
 local m={} function m:SetDesiredMoveTarget(t) self.desiredMoveDirection=nil self.desiredMoveTarget=t end function m:SetDesiredMoveDirection(d) self.desiredMoveDirection=d end function m:SetDesiredViewTarget(v) self.view=v end
 local b={GetPlayer=function() return p end,GetMotion=function() return m end} local brain={teamBrain={UnassignBot=function() end}} return p,b,brain,m end
function look(class,b,brain,p) now=now+1.1 local list=_G['k'..class..'BrainActions'] return list[#list](b,brain,p) end
""")
vm.execute((root/'field/BreakDoor.lua').read_text())
vm.execute("""
for _,t in ipairs({false,true}) do turned=t for class,eye in pairs({Onos=2.5,Skulk=.5,Lerk=.6,Fade=1.7,Vokex=1.7,Prowler=.6,Gorge=.5}) do
 notes={} door.hp=4320 door.locked=true assert(#_G['k'..class..'BrainActions']==2)
 local p,b,brain,m=make(class,-20,eye) brain.lastAction={name='attack',bestMem={entId=5}}         -- it sees the marine through the door and attacks him
 brain.sxMove=function(_,to,bot) walked=to m:SetDesiredMoveTarget(to) end walked=nil
 local a=look(class,b,brain,p) assert(a.weight==1010 and a.fastUpdate,class) local mv={commands=0} a.perform(mv,b,brain,p,a)
 assert(walked and math.abs(walked.z+1.15)<.01 and walked.y==0 and mv.commands==0,class) brain.lastAction=a         -- to the floor on its own side
 local first
 for z=-9,0,.1 do p.pos=Vector(0,0,z) a=look(class,b,brain,p) assert(a.weight==1010) mv={commands=0} a.perform(mv,b,brain,p,a) assert(m.desiredMoveTarget==nil or m.desiredMoveTarget.z<0)
  if mv.commands==1 and p.sxInReach then first=z assert(m.desiredMoveTarget==nil and m.view and p.sxInReach.id==9 and p.gun~='x') break end end
 assert(first and first<-.7,class..' '..tostring(first)) assert(#notes==2,#notes)
 door.locked=false door.hp=0 assert(look(class,b,brain,p).weight==0)                                               -- broken: on to the marine
end end turned=false door.hp=4320 door.locked=true
local p,b,brain,m=make('Skulk',-20,.5)
local function try() b.sxBreak=nil brain.lastAction=nil m.desiredMoveTarget=Vector(0,0,8) return look('Skulk',b,brain,p).weight end
assert(try()==1010)                                                    -- just on its way somewhere
around=true assert(try()==0) around=false known=false assert(try()==1010) local get=Pathing.GetPathPoints Pathing.GetPathPoints=function(a,b,c) if b.z>4 then return false end return get(a,b,c) end assert(try()==0) Pathing.GetPathPoints=get known=true       -- a way round; the engine silent; no way at all
door.target=false assert(try()==0) door.target=true hiding=true assert(try()==0) hiding=false doors={} local q=queries assert(try()==0 and queries==q) doors=nil
p.scalar=.5 assert(try()==0) p.scalar=1 human=true assert(try()==0) human=false brain.goalAction={name='Retreat'} assert(try()==0) brain.goalAction=nil
kSiegeConfig.botDoorTarget=false assert(try()==0) kSiegeConfig.botDoorTarget=nil
m.desiredMoveTarget=nil b.sxBreak=nil assert(look('Skulk',b,brain,p).weight==0)
mpos=Vector(0,0,-15) assert(try()==0) mpos=Vector(0,0,8) assert(try()==1010) mpos=Vector(0,0,-15) assert(look('Skulk',b,brain,p).weight==0) mpos=Vector(0,0,8)   -- a marine on its side comes first
budget=false b.sxBreak=nil m.desiredMoveTarget=Vector(0,0,8) assert(look('Skulk',b,brain,p).weight==0) budget=true now=now-.85 assert(look('Skulk',b,brain,p).weight==1010)
for i=1,130 do look('Skulk',b,brain,p) end assert(b.sxBreak.left[9]) assert(notes[#notes]:find('goes to break it') or notes[#notes]:find('leaves'))
""")
print("break doors ok")
