"""Exercise SiegeX's server update handlers with LuaJIT and simulated NS2 entities."""
from pathlib import Path

from lupa.luajit21 import LuaRuntime

root = Path(__file__).resolve().parents[1] / "output/lua"
lua = LuaRuntime()
lua.execute((root / "sg_Config.lua").read_text())
lua.execute("""
local mt={}
function Vector(x,y,z) if type(x)=='table' then x,y,z=x.x,x.y,x.z end return setmetatable({x=x,y=y,z=z},mt) end
mt.__index=mt
function mt.__add(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end
function mt.__sub(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end
function mt:GetLengthSquared() return self.x^2+self.y^2+self.z^2 end
function mt:GetLength() return math.sqrt(self:GetLengthSquared()) end
function mt:GetLengthXZ() return math.sqrt(self.x^2+self.z^2) end
function yes() return true end
function no() return false end
function empty() return {} end
kTeam1Index,kTeam2Index=1,2
kTechId=setmetatable({}, {__index=function(_,k)return k end})
Entity={invalidId=-1}
now=50
map="sg_slopsiege007"
Shared={GetTime=function() return now end,GetMapName=function()return map end,Message=error}
Event={Hook=function(_,fn) tick=fn end}
Server={GetOwner=function()return {GetIsVirtual=function()return not human end}end}
Pathing={GetClosestPoint=function(v)return Vector(v.x,0,v.z) end,
 GetPathPoints=function(a,b,points) if a.x==-2 then return false end points[1]=b return true end}
PointArray=empty
GetIsPointOnInfestation=no
ientitylist=ipairs
function Shared.GetEntitiesWithClassname(c) return world and world[c] or {} end
world={}
function GetEntitiesForTeam(c) return world[c] or {} end
GetEntities=GetEntitiesForTeam
function GetEntitiesForTeamWithinRange(c,n,pos,r)
 local found={}
 for _,e in ipairs(GetEntitiesForTeam(c)) do
  if (e.pos-pos):GetLength()<=r then table.insert(found,e) end
 end
 return found
end
function GetEntitiesWithMixinForTeam() return work or {} end
function GetEnemyTeamNumber(n)return 3-n end
room={GetName=function()return "Base" end}
enemyRoom={GetName=function()return "Alien Hive" end}
function GetLocationForPoint(p) return p.x>120 and enemyRoom or room end
GetPowerPointForLocation=yes
GetIsUnitActive=function(e)return not e.offline end
function GetCostForTech()return 15 end
function EnumToString(_,id)return id end
function LookupTechData()return 0 end
function GetRandomBuildPosition(id,p,r) return p end
function new(c,x)
 local list=GetEntitiesForTeam(c)
 local e={pos=Vector(x,0,0),GetOrigin=function(o)return o.pos end,GetEngagementPoint=function(o)return o.pos end,
  GetId=function(o)return o.id end,id=x,GetClassName=function()return c end,GetName=function()return c end,
  isa=function(_,n)return n==c end,GetIsAlive=yes,GetIsBuilt=function(o)return not o.unbuilt end,
  GetIsInCombat=function(o)return o.combat end,GetHealthScalar=function(o)return o.health or 1 end,
  GetIsDeployed=yes,GetIsLinked=function(o)return o.linked end,GetCanConstruct=yes,GetBuiltFraction=function()return 0 end,
  GetCurrentOrder=function(o)return o.order end,GetNumOrders=function()return 0 end,
  GetControllingBot=no,ClearCurrentOrder=function(o)o.order=nil end,
  GiveOrder=function(o,t,id,p)o.order={GetType=function()return t end,GetParam=function()return id end,GetLocation=function()return p end} end}
 list[#list+1]=e world[c]=list return e
end
function node(_,id)return {GetIsResearch=no,GetAvailable=yes,GetResearched=yes,GetTechId=function()return id end} end
com={GetIsAlive=yes,GetTechTree=function()return {GetTechNode=node} end,GetTechAllowed=function()return true,true end,
 GetTeamResources=function()return funds or 100 end,ProcessTechTreeActionForEntity=function(_,tech,pos) purchase=tech:GetTechId() return true end}
team={GetCommander=function()return com end,GetTechTree=com.GetTechTree,GetTeamResources=com.GetTeamResources}
rules={GetGameStarted=yes,GetGameStartTime=function()return 0 end,GetTeam1=function()return team end,
 GetSiegeDoorTimes=function()return 240,weld or 600,900 end,GetFrontDoorsOpen=function()return now>=240 end,
 GetSiegeDoorsOpen=function()return now>=(weld or 600) end}
function GetGamerules()return rules end
brain={ExecuteTechId=yes,GetDoableTechIds=function()return {MAC=true,PrototypeLab=true,InfantryPortal=true} end}
gCommanderBots={{GetPlayer=team.GetCommander,brain=brain}}
kSiegeConfig.botMarineLog=false
kSiegeConfig.botMarineBaseMac=false     -- see test_base_mac.py
kSiegeConfig.botMarineFrontSpot.sg_test={60,0,0}
kSiegeConfig.botArcSiegeSpot.sg_test={90,0,0}
team.startTechPoint=new("CommandStation",0)
new("InfantryPortal",1)
new("Armory",2)
new("Observatory",3)
gate=new("PhaseGate",4)
gate.unbuilt=true
function step(t)now=t purchase=nil tick()end
""")
lua.execute((root / "siegex/MarineBots.lua").read_text())
lua.execute("""
-- A bot can bootstrap base construction even with no marine field bots.
local originalPurchase=com.ProcessTechTreeActionForEntity
local originalPower=GetPowerPointForLocation
local powered=false
GetPowerPointForLocation=function()return {GetIsPowering=function()return powered end} end
local factory
function com:ProcessTechTreeActionForEntity(tech,pos,normal,picked,yaw,host)
 purchase=tech:GetTechId()
 if purchase=="RoboticsFactory" then
  assert(not factory)
  factory=new(purchase,pos.x)
  factory.unbuilt=true
  factory.SetConstructionComplete=function(o)o.unbuilt=false end
  factory.GetTechAllowed=self.GetTechAllowed
  factory.GetIsResearching=function(o)return o.job~=nil end
  factory.GetResearchingId=function(o)return o.job end
 elseif purchase=="MAC" then
  assert(host==factory and not factory.unbuilt and factory.deployed and not factory.job)
  factory.job=purchase
 else error(purchase) end
 funds=funds-15
 return true
end
funds=100
step(1) assert(not factory)
map="sg_test" human=true step(2) assert(not factory)
human=false step(3) assert(not factory)
powered=true funds=20 step(5) assert(not factory)
funds=100 step(6) assert(factory and not factory.unbuilt and funds==85)
step(8) assert(not purchase)
factory.deployed=true step(9) assert(purchase=="MAC" and funds==70)
step(13) assert(not purchase and not brain:ExecuteTechId(com,"MAC",gate.pos))
factory.job=nil
local base=new("MAC",8)
base.GetIgnoreOrders=no
local lab=new("ArmsLab",12)
local rt=new("Extractor",65)
local outside=new("Extractor",30)
local power=new("PowerPoint",64)
power.GetIsSocketed=yes power.HasUnbuiltConsumerRequiringPower=yes
lab.unbuilt=true rt.unbuilt=true outside.unbuilt=true power.unbuilt=true
work={outside,rt,lab}
Shared.GetEntity=function(id)for _,ent in ipairs(work) do if ent.id==id then return ent end end end
step(14) assert(base.order:GetParam()==30 and purchase=="MAC" and funds==55)
step(17) assert(not purchase and not brain:ExecuteTechId(com,"MAC",gate.pos))
factory.job=nil
local res=new("MAC",9)
res.GetIgnoreOrders=no
step(18) assert(res.order:GetParam()==65 and base.order:GetParam()==30 and purchase=="MAC" and funds==40)
world.MAC={res,base}
step(19) assert(res.order:GetParam()==65 and base.order:GetParam()==30 and not purchase)
assert(not brain:GetDoableTechIds(com).MAC and not brain:ExecuteTechId(com,"MAC",gate.pos))
factory.job=nil
local third=new("MAC",11)
third.GetIgnoreOrders=no
rt.unbuilt=false work={outside,rt,lab,power}
step(20) assert(res.order:GetParam()==64 and third.order:GetParam()==12)
step(21) assert(purchase=="MAC" and funds==25)
factory.job=nil
local fourth=new("MAC",13)
fourth.GetIgnoreOrders=no
step(22) assert(fourth.order and not purchase)
local exo=new("Exo",44)
local second=new("Exo",80)
power.unbuilt=false outside.unbuilt=false
step(23)
for _,mac in ipairs(world.MAC) do assert(mac.order:GetParam()==12) end
lab.unbuilt=false
step(24) assert(not purchase and not factory.job and funds==25)
local escorts=0
for _,mac in ipairs(world.MAC) do
 assert(mac.order:GetType()=="FollowAndWeld")
 if mac.order:GetParam()==44 then escorts=escorts+1 end
end
assert(escorts==2)
local escort=res.order
step(25) assert(res.order==escort and not purchase)
second.GetIsAlive=no
base.GetIsAlive=no
step(26) assert(res.order:GetParam()==44 and purchase=="MAC" and funds==10)
factory.job=nil
local replacement=new("MAC",10)
replacement.GetIgnoreOrders=no
local remote=new("PrototypeLab",180)
remote.unbuilt=true work={remote}
step(27) assert(res.order:GetParam()==180 and replacement.order:GetParam()==180)
remote.unbuilt=false
step(28) assert(res.order:GetParam()==44 and replacement.order:GetParam()==44)
exo.GetIsAlive=no
step(29) assert(not res.order and not replacement.order)
exo.GetIsAlive=yes
step(30) assert(res.order:GetParam()==44 and not factory.job and funds==10)
human=true step(31) assert(not res.order and not replacement.order)
human=false world.MAC={} world.Exo={} work={}
world.RoboticsFactory={} step(32) assert(not purchase)
GetPowerPointForLocation=originalPower
com.ProcessTechTreeActionForEntity=originalPurchase
map="sg_slopsiege007" funds=100
kSiegeConfig.botMarineMAC=false
print("Paid opening factory, power, rollout, four MACs, shared construction, Exo escorts, construction preemption, handoff and replacement passed")
brain={ExecuteTechId=yes,GetDoableTechIds=function()return {PrototypeLab=true,InfantryPortal=true}end}
gCommanderBots[1].brain=brain
step(51) assert(not brain.sxPurchases)
map="sg_test" kSiegeMapHasMarinePlan=true step(52) assert(not brain.sxPurchases)
kSiegeMapHasMarinePlan=nil kSiegeMapHasBotLogic=true step(53) assert(not brain.sxPurchases)
kSiegeMapHasBotLogic=nil step(54) assert(brain.sxPurchases and not purchase)
gate.unbuilt=false gate.offline=true step(55) assert(not purchase)
gate.offline=false step(56) assert(purchase=="PhaseGate")
funds=20
local choices=brain:GetDoableTechIds(com)
assert(choices.InfantryPortal and not choices.PrototypeLab)
assert(not brain:ExecuteTechId(com,"PrototypeLab",gate.pos))
assert(brain:ExecuteTechId(com,"InfantryPortal",gate.pos))
fwd=new("PhaseGate",60) fwd.unbuilt=true step(57) assert(not purchase)
fwd.unbuilt=false step(58) assert(not purchase)
assert(not brain:ExecuteTechId(com,"Armory",fwd.pos))
gate.linked=true fwd.linked=true step(59) assert(purchase=="Armory")
assert(brain:ExecuteTechId(com,"Armory",fwd.pos))
hive=new("Hive",150)
local enemy=Vector(130,0,0)
new("Marine",131)
assert(not brain:ExecuteTechId(com,"PhaseGate",enemy))
human=true assert(brain:ExecuteTechId(com,"PhaseGate",enemy)) human=false
kSiegeMapHasMarinePlan=true assert(brain:ExecuteTechId(com,"PhaseGate",enemy)) kSiegeMapHasMarinePlan=nil
map="sg_slopsiege007" assert(brain:ExecuteTechId(com,"PhaseGate",enemy)) map="sg_test"
SlopsiegeSiegeCommander={mapName=map} assert(brain:ExecuteTechId(com,"PhaseGate",enemy)) SlopsiegeSiegeCommander=nil
world.Marine={}
bad=new("Marine",-2) good=new("Marine",15)
work={new("PrototypeLab",6)} work[1].unbuilt=true
step(60) assert(good.sxBuild and not bad.sxBuild)
step(61) step(107) assert(not good.order)
other=new("Marine",24)
step(114) assert(other.sxBuild and not good.order)
human=true step(115) assert(not other.order) human=false work={}
step(225) assert(good.order:GetLocation().x==60)
step(275) assert(not good.order)
weld=280 step(280) assert(good.order:GetLocation().x>85)
step(901) assert(good.order:GetLocation().x==150)
assert(not brain:ExecuteTechId(com,"CommandStation",gate.pos))
team.startTechPoint.combat=true team.startTechPoint.health=.2
step(902) assert(not good.order)
print("Marine plan isolation, gate sequence, spending, routing, retry, handoff and phase changes passed")
""")
lua.execute("""
now=100 weld=120
kSiegeConfig.botAlienSiegeRoom=false
kSiegeConfig.botAlienSiegeDrifters=false
local A={onUpdate=function(f)tick=f end,blocked=no,practice=no,IsSiegeRoomName=function(n)return n=="Siege"end,commander=function()return com end}
SiegeXAlienBots=A
marks={}
function A.mark(tech,pos)marks[tech]=pos return {} end
local player=new("Onos",65)
player.GetTeamNumber=function()return 2 end
gServerBots={{isa=no,GetPlayer=function()return player end}}
local tunnel=new("TunnelEntrance",90)
tunnel.GetLocationName=function()return "Siege" end
tunnel.GetOtherEntrance=function()return tunnel end
tunnel.GetIsConnected=function()return tunnel.connected end
tunnel.GetIsCollapsing=no
local crag=new("Crag",92)
crag.GetLocationName=tunnel.GetLocationName
crag.unbuilt=true
function alienStep(t) now=t marks={} tick() return marks.ThreatMarker,marks.ExpandingMarker end
""")
lua.execute((root / "siegex/alien/Siege.lua").read_text())
lua.execute("""
alienStep(110) assert(not next(marks))
alienStep(120) assert(marks.ThreatMarker and marks.ExpandingMarker)
alienStep(230) assert(marks.ThreatMarker and marks.ExpandingMarker)
world.TunnelEntrance[1].connected=true
alienStep(250) assert(marks.ExpandingMarker)
world.Crag[1].unbuilt=false
alienStep(253) assert(marks.ThreatMarker and not marks.ExpandingMarker)
world.TunnelEntrance[1].connected=false
alienStep(256) assert(marks.ExpandingMarker)
alienStep(910) assert(marks.ThreatMarker and not marks.ExpandingMarker)
hive.combat=true hive.health=.3
alienStep(924) assert(marks.ThreatMarker.x<140 and not marks.NeedHealingMarker)        -- the only bot stays with the attack
print("Early weld, continued attack, establishment, loss, sudden death and hive defense passed")
""")
lua.execute("""
local A=SiegeXAlienBots
kSiegeConfig.botAlienFrontSpot.sg_test={55,0,0}
world.Crag={} world.TunnelEntrance={}
hive.combat=false hive.GetAttached=function()return hive end
function team:GetTeamNumber()return 2 end
function rules:GetTeam2()return team end
A.commander=function()return com,brain end
A.brain=function()return brain end
A.active=yes
GetIsPointOnInfestation=yes
brain.ExecuteTechId=function(_,_,tech,pos)purchase=tech new(tech,pos.x) return true end
now=227 weld=nil
""")
lua.execute((root / "siegex/alien/Front.lua").read_text())
lua.execute("""
step(228) assert(purchase=="Crag")
step(243) assert(purchase=="Whip")
step(274) assert(purchase=="Whip")
AlienCommanderBrain={ExecuteTechId=yes,GetDoableTechIds=function()return {Hive=true,Harvester=true}end}
SiegeXAlienBots.AlienReserve=function()return 22 end
com.isa=yes
LookupTechData=function()return 15 end
funds=30
""")
lua.execute((root / "siegex/alien/Reserve.lua").read_text())
lua.execute("""
local options=AlienCommanderBrain:GetDoableTechIds(com)
assert(options.Harvester and not options.Hive)
assert(not AlienCommanderBrain:ExecuteTechId(com,"Hive"))
assert(AlienCommanderBrain:ExecuteTechId(com,"Harvester"))
hive.combat=true assert(AlienCommanderBrain:ExecuteTechId(com,"Hive"))
now=910 assert(not AlienCommanderBrain:ExecuteTechId(com,"Hive"))
print("Unoccupied front continuity, hive reserve, emergency exception and sudden death checks passed")
""")
lua.execute("""
now=70 weld=nil hive.combat=false
world.Marine={}
function Shared.GetEntitiesWithClassname(c)return world[c] or {}end
ientitylist=ipairs
local function resource(x)
 local r=new("ResourcePoint",x)
 r.GetAttached=function(o)return o.claimed end
end
resource(125) resource(70) resource(60)
room.GetName=function()return "Alien Res" end
SiegeXAlienBots.blocked=function(pos)return pos.x==60 end
kSiegeConfig.botAlienBasicsPerCheck=1
funds=100
brain.ExecuteTechId=function(_,_,tech,pos)
 assert(tech=="Harvester")
 for _,r in ipairs(world.ResourcePoint) do
  if r.pos==pos then r.claimed=true end
 end
end
""")
lua.execute((root / "siegex/alien/Basics.lua").read_text())
lua.execute("""
step(71)
assert(world.ResourcePoint[2].claimed and not world.ResourcePoint[1].claimed)
step(72)
assert(world.ResourcePoint[1].claimed and not world.ResourcePoint[3].claimed)
assert(SiegeXAlienBots.nodeWhy(world.ResourcePoint[3])=="the map allows no infestation there")
do
 local pay=com.GetTeamResources
 local far=new("ResourcePoint",128) far.GetAttached=function(o) return o.claimed end
 funds=1 step(73)
 local why,detail=SiegeXAlienBots.nodeWhy(far)
 assert(why=="saving up" and detail:find("has 1"),tostring(why).." "..tostring(detail))
 table.remove(world.ResourcePoint) funds=100
end
assert(SiegeXAlienBots.AlienReserve()>0)
step(920)
assert(SiegeXAlienBots.AlienReserve()==0)
print("Alien Res priority, blocked node exclusion and reserve release passed")
""")
