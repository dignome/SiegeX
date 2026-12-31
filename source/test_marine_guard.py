"""Half of the marine bots hold the front gate: who, when, and what they may do."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root=Path(__file__).resolve().parents[1]/"output/lua"
vm=LuaRuntime()
vm.execute((root/"sg_Config.lua").read_text())
vm.execute("""
V={} V.__index=V function Vector(x,y,z)return setmetatable({x=x,y=y,z=z},V)end
V.__add=function(a,b)return Vector(a.x+b.x,a.y+b.y,a.z+b.z)end V.__sub=function(a,b)return Vector(a.x-b.x,a.y-b.y,a.z-b.z)end V.__mul=function(a,k)return Vector(a.x*k,a.y*k,a.z*k)end
function V:GetLength()return math.sqrt(self.x^2+self.y^2+self.z^2)end function V:GetLengthXZ()return math.sqrt(self.x^2+self.z^2)end
Server=true kTeam1Index=1 now=100 kSiegeConfig.botMarineLog=true said={}
Shared={GetTime=function()return now end,Message=function(t)said[#said+1]=t end,GetEntity=function(id)return ents[id]end,TraceRay=function(a,b)return {fraction=blocked and blocked(a,b) and .5 or 1}end}
PointArray=function()return {}end CollisionRep={} PhysicsMask={} EntityFilterAll=function()end
Event={Hook=function(_,f)tick=f end} ents={}
Pathing={GetClosestPoint=function(p)return Vector(p.x,6.5,p.z)end,GetPathPoints=function(a,b,r)for i,p in ipairs(way or {b})do r[i]=p end return true end}
front=Vector(111.75,6.5,123.78) phase={false,false,false}
rules={GetSiegeDoorTimes=function()return 240,720 end,GetGameStarted=function()return true end,GetGameStartTime=function()return 0 end}
function GetGamerules()return rules end function SiegeXBotPhase()return unpack(phase)end
human=false function SiegeXMarineCommander()return not human and {} or nil end function SiegeXMarineFrontSpot()return front end
function SiegeXFrontDoor()return Vector(109.6,2.7,154.1)end
yes=function()return true end no=function()return false end
station={GetIsAlive=yes,GetIsInCombat=function()return raid end,GetHealthScalar=function()return .3 end}
function GetEntitiesForTeam()return {station}end
gate=true function GetEntitiesForTeamWithinRange(c)return (c=="Armory" or gate) and {{GetIsAlive=yes,GetIsBuilt=yes}} or {} end
gServerBots={}
function newBot(n,x,z,class)
 local b={cls=class or "Marine",o=Vector(x,6.5,z)}
 b.motion={SetDesiredMoveTarget=function(m,t)m.desiredMoveTarget=t end,SetDesiredMoveDirection=function(m,t)m.desiredMoveDirection=t end,SetDesiredViewTarget=function(m,t)m.view=t end}
 b.p={GetOrigin=function()return b.o end,GetEyePos=function()return b.o end,GetName=function()return "B"..n end,GetTeamNumber=yes and function()return 1 end,isa=function(_,c)return c==b.cls end,GetIsAlive=function()return not b.dead end,GetControllingBot=function()return b end}
 b.GetPlayer=function()return b.p end b.GetMotion=function()return b.motion end b.isa=function(_,c)return b.com and c=="CommanderBot"end b.GetBotCanSeeTarget=function()return b.sees end b.brain={goalAction=1}
 gServerBots[#gServerBots+1]=b return b end
function act(name,weight,extra)local a=extra or {} a.name,a.weight=name,weight a.perform=a.perform or function(m,b)b.motion:SetDesiredMoveTarget(a.go)return a.done end return a end
kMarineBrainActions={function()return current end} kMarineBrainObjectiveActions={function()return goal end} kExoBrainActions={function()return current end} kExoBrainObjectives={function()return goal end}
function run(t)now=t tick()end
function eval(b)return kMarineBrainActions[1](b,b.brain,b.p)end function evalGoal(b,i)return kMarineBrainObjectiveActions[i or 1](b,b.brain,b.p)end
function guards()local n=0 for _,b in ipairs(gServerBots)do if b.sxGuard then n=n+1 end end return n end
""")
vm.execute((root/"siegex/MarineGuard.lua").read_text())
vm.execute("""
A=newBot(1,109,150) B=newBot(2,112,125) C=newBot(3,108,126) D=newBot(4,175,200) E=newBot(5,111,124,"Exo") F=newBot(6,0,0) F.com=true
kSiegeConfig.botMarineGuardExos=false run(150) assert(guards()==0)                                   -- 90 s before: everyone works
gate=false run(181) assert(guards()==0) gate=true               -- no front gate yet
run(183) assert(guards()==3 and B.sxGuard and C.sxGuard and A.sxGuard and not D.sxGuard and not E.sxGuard and not F.sxGuard,said[#said])
assert(said[#said]:find("3 of 5 marine",1,true),said[#said])
A.sxGuard=nil assert(not SiegeXMarineGuard.keeps(A.p,Vector(110,1,144))) assert(SiegeXMarineGuard.keeps(B.p,Vector(110,1,144)) and not SiegeXMarineGuard.keeps(B.p,Vector(106,6.5,124)))
A.sxGuard=true
local door=Vector(109,1,151)
current=act("AttackStructures",190,{tehPoint=door}) assert(eval(B).weight==0 and eval(D).weight==190)          -- TEH's wait at the door
current=act("AttackLifeforms",210,{threat={memory={lastSeenPos=door,entId=9}}}) ents[9]={GetOrigin=function()return Vector(110,6,142)end,GetIsAlive=yes}
assert(eval(B).weight==0) B.sees=true
local a=eval(B) assert(a.weight==210) current.go=door a.perform({},B,B.brain,B.p,a) assert(B.motion.desiredMoveTarget==nil)     -- shoots, does not chase
B.o=Vector(110,1,150) a=eval(B) a.perform({},B,B.brain,B.p,a) assert((B.motion.desiredMoveTarget-front):GetLength()<6) B.o=Vector(112,6.5,125) -- outside: back to the post
current=act("ReloadPrimaryWeapon",100) assert(eval(B)==current)
current=act("BuildNearbyStructure",90,{target={GetOrigin=function()return Vector(106,6.5,124)end}}) assert(eval(B).weight==90)
goal=act("TakeTerritory",1900,{threatPos=door}) assert(evalGoal(B).weight==0 and evalGoal(D).weight==1900)
goal=act("FollowOrders",10000,{order={GetParam=function()end,GetLocation=function()return Vector(110,6.5,121)end}}) assert(evalGoal(B).weight==10000)
goal=act("BuyWeapons",800) assert(evalGoal(B).weight==800) goal=act("BuyExo",800) assert(evalGoal(B).weight==0)
local g=evalGoal(B,2) assert(g.name=="SiegeXGuard" and g.weight==50 and evalGoal(D,2).weight==0)
B.o=Vector(175,8,200) g.perform({},B,B.brain,B.p) assert(B.motion.desiredMoveTarget==B.sxPost)
B.o=B.sxPost g.perform({},B,B.brain,B.p) assert(B.motion.desiredMoveTarget==nil and B.motion.view.z==154.1)
assert((A.sxPost-B.sxPost):GetLength()>1.5 and (B.sxPost-front):GetLength()>2)
B.dead=true run(200) B.dead=false assert(B.sxGuard)             -- keeps the duty through a death
kSiegeConfig.botMarineGuardExos=true C.cls="Exo" run(205) assert(C.sxGuard and guards()==3 and not E.sxGuard)          -- keeps it in an Exo too
do local function exo(i,list)return list[i](C,C.brain,C.p)end
goal=act("SiegePushHive",1,{target=door}) assert(exo(1,kExoBrainObjectives).weight==0) local h=exo(2,kExoBrainObjectives) assert(h.name=="SiegeXGuard" and h.weight==50)
gTEHMarinePerformMove=function()error("an Exo knows no gates")end C.o=Vector(175,8,200) h.perform({},C,C.brain,C.p) assert(C.motion.desiredMoveTarget==C.sxPost) gTEHMarinePerformMove=nil C.o=Vector(108,6.5,126)
local far=Vector(110,6,160) ents[8]={GetOrigin=function()return far end,GetIsAlive=yes} current=act("Attack",1,{threat={lastSeenPos=far,entId=8},go=far})
assert(exo(1,kExoBrainActions).weight==0) C.sees=true local a=exo(1,kExoBrainActions) assert(a.weight==1) a.perform({},C,C.brain,C.p,a) assert(C.motion.desiredMoveTarget==nil)   -- shoots, stays
C.sees=nil assert(kExoBrainActions[1](E,E.brain,E.p)==current)          -- an Exo that is no guard attacks as before
goal=act("Retreat",90,{structure={GetOrigin=function()return Vector(110,6.5,121)end}}) assert(exo(1,kExoBrainObjectives).weight==90)
kSiegeConfig.botMarineGuardExos=false run(206) assert(not C.sxGuard and guards()==3) kSiegeConfig.botMarineGuardExos=true end
for _,b in ipairs(gServerBots)do b.sxGuard=nil end run(207) assert(E.sxGuard and guards()==3)   -- all alike: the nearest
phase={true,false,false} run(260) assert(guards()==3)           -- still there once the doors are open
raid=true run(262) assert(guards()==0) raid=false run(264) assert(guards()==3)
human=true run(266) assert(guards()==0) human=false run(268)
phase={true,true,false} run(270) assert(guards()==0)
current=act("AttackStructures",190,{tehPoint=door}) assert(eval(B).weight==190)
-- Extra positions: no guards by themselves.
phase={true,false,false} run(300) assert(guards()==3) local far=Vector(300,6.5,0) extra={far} SiegeXMarineExtras={standing=function()return extra end} local alien,fire
SiegeXAlienBots={frontPoint=function()return alien end} function GetEntitiesWithMixinForTeamWithinRange(_,_,p) return {{GetIsAlive=yes},{GetIsAlive=yes,GetIsUnderFire=function()return fire and (fire==true or (fire-p):GetLength()<1) or false end}} end
local function there(at) local n=0 for _,b in ipairs(gServerBots)do if type(b.sxGuard)=="table" and b.sxGuard.spot==at then n=n+1 end end return n end
D.o=Vector(290,6.5,0) run(301) assert(guards()==3 and there(far)==0) alien=Vector(300,6.5,51) run(302) assert(there(far)==0)
-- The aliens' front is near: the guards are shared out, the rest to the front gate; each keeps to his own. A little further off changes nothing yet.
alien=Vector(300,6.5,49) run(303) assert(guards()==3 and there(far)==1 and D.sxGuard.spot==far)
assert((D.sxPost-far):GetLength()<6 and said[#said]:find("1 of 5 marine bots hold the extra position at 300.0 6.5 0.0: B4"),said[#said])
assert(SiegeXMarineGuard.keeps(D.p,front) and not SiegeXMarineGuard.keeps(D.p,Vector(303,6.5,0)))
goal=act("FollowOrders",10,{order={GetParam=function()end,GetLocation=function()return Vector(303,6.5,0)end}}) assert(evalGoal(D).weight==10) for _,b in ipairs(gServerBots)do if b.sxGuard and b~=D and b.cls=="Marine" then assert(evalGoal(b).weight==0) end end
local n=#said alien=Vector(300,6.5,58) run(304) assert(#said==n and D.sxGuard) alien=Vector(300,6.5,61) run(305) assert(there(far)==0 and there(front)==3 and guards()==3)
-- Under fire: those near that hold nothing come and stay for 15 s, the front keeps its three. Nobody comes from far away.
for _,b in ipairs(gServerBots)do b.sxGuard=nil end D.o=Vector(290,6.5,0) alien=nil run(306) assert(there(front)==3 and not D.sxGuard)
fire=true run(307) assert(there(front)==3 and there(far)==1 and D.sxGuard and said[#said]:find("1 of 5 marine bots help at the extra position"),said[#said]) fire=nil run(320) assert(D.sxGuard) run(323) assert(not D.sxGuard and guards()==3)
D.o=Vector(190,6.5,0) fire=true run(324) assert(there(far)==0) D.o=Vector(290,6.5,0) run(325) assert(D.sxGuard) alien=far run(326) assert(guards()==3 and there(far)==1 and there(front)==2) alien,fire=nil,nil run(345) assert(there(far)==0 and there(front)==3)
alien=Vector(0,6.5,0) fire=nil
extra={Vector(-30,6.5,0),Vector(30,6.5,0),Vector(0,6.5,30),Vector(0,6.5,-30)} run(346) assert(guards()==3 and there(front)==1)      -- more places than guards
extra={} run(347) assert(guards()==3) for _,b in ipairs(gServerBots)do assert(not b.sxGuard or b.sxGuard.spot==front) end
for _,t in ipairs(said) do assert(not t:find("switched off"),t) end
print("Front guard: half the bots, times, leash, shooting, posts, deaths, Exos, emergency and release passed")
""")
