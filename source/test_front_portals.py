"""Front Infantry Portals of the marine bot commander: order, limits, stock rules, and spawns while overrun."""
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
lua.execute("""
kSiegeConfig.botMarineMAC=false map="sg_test" gate.unbuilt=false gate.linked=true
kStructureBuildNearClass="near" kSentriesPerBattery=3
function LookupTechData(id,key,default) if key=="near" and stock then return "CommandStation" end if key=="near" then return default end return 0 end
SentryBattery={kRange=5} GetIsBuildLegal=function()return false end kStructureSnapRadius=4
function GetHasTech()return true end
MarineTeam={AssignPlayerToInfantryPortal=function(self,p)p.at="stock" return true end}
function Shared.SortEntitiesByDistance(o,l)table.sort(l,function(a,b)return (a.pos-o):GetLength()<(b.pos-o):GetLength()end)end
local offset=0
function GetRandomBuildPosition(id,p,r) offset=offset+1 if nowhere and id=="InfantryPortal" then return nil end return Vector(p.x+offset%3,0,0) end
bought={}
com.ProcessTechTreeActionForEntity=function(_,tech,pos) local id=tech:GetTechId() bought[#bought+1]=id local e=new(id,pos.x) e.fresh=true e.GetLocationName=function()return "Base" end return true end
function run(a,b)for t=a,b do step(t)end return table.concat(bought," ")end
function reset()bought={} world.SentryBattery={} world.Sentry={} world.RoboticsFactory={} new("RoboticsFactory",5) world.InfantryPortal={} world.Armory={} world.PhaseGate={gate} new("InfantryPortal",1) new("InfantryPortal",2) new("Armory",2) local f=new("PhaseGate",60) f.linked=true end
""")
lua.execute((root / "siegex/MarineBots.lua").read_text())
lua.execute("""
nearestStub=true GetCheckSentryLimit=function()return true end
reset() local s=run(60,75)
assert(s:find("^Armory InfantryPortal InfantryPortal SentryBattery"),s)
local _,n=s:gsub("InfantryPortal","") assert(n==2,s)
-- One lost: bought again. No place at all: the battery still comes.
world.InfantryPortal[#world.InfantryPortal]=nil bought={} s=run(130,140) assert(s:find("InfantryPortal"),s)
rules.GetGameStartTime=function()return 1 end reset() nowhere=true s=run(141,175) assert(not s:find("InfantryPortal") and s:find("SentryBattery"),s) nowhere=nil
-- The stock game wants a Command Station beside it. Switched off.
rules.GetGameStartTime=function()return 2 end reset() stock=true s=run(176,190) assert(not s:find("InfantryPortal") and s:find("SentryBattery"),s) stock=nil
rules.GetGameStartTime=function()return 3 end reset() kSiegeConfig.botMarineFrontPortals=0 s=run(191,205) assert(not s:find("InfantryPortal"),s) kSiegeConfig.botMarineFrontPortals=2
rules.GetGameStartTime=function()return 4 end reset() run(206,220)
-- Coming back.
for _,ip in ipairs(world.InfantryPortal) do ip.GetIsPowered=yes ip.GetIsRespawning=function(o)return o.busy end ip.SetQueuedPlayer=function(o,p)o.busy=true p.at=o.pos.x end end
local T=setmetatable({GetTeamNumber=function()return 1 end},{__index=MarineTeam})
local function back(pick) local p={GetOrigin=function()return Vector(0,0,0)end,GetDesiredSpawnPoint=function()return pick end} local ok=T:AssignPlayerToInfantryPortal(p,Vector(100,0,0)) return ok and p.at end
world.Player={} assert(back()=="stock")
local foe=new("Player",61) function GetEntitiesForTeamWithinRange(c,n,pos,r) local f={} for _,e in ipairs(world[c] or {}) do if (e.pos-pos):GetLength()<=r and (c~="Player" or n==(e.team or 1)) then f[#f+1]=e end end return f end
foe.team=2
assert(back()==2 and back()==1 and back()==false and back(Vector(60,0,0))=="stock")
local home={} for _,ip in ipairs(world.InfantryPortal) do if ip.pos.x>40 then home[#home+1]=ip end end world.InfantryPortal=home
assert(back()=="stock")          -- only the front ones left
print("Front Infantry Portals: order, count, rebuy, no room, stock rules, switch and spawns while overrun passed")
-- The Prototype Lab: last, one, only with a lab in base and all three specialities, bought again when lost.
local have={JetpackPrototypeLab=true,ExosuitPrototypeLab=true}
for _,k in ipairs({"JetpackPrototypeLab","ExosuitPrototypeLab","CannonPrototypeLab"}) do kTechId[k]=k end
com.GetTechTree=function() return {GetTechNode=node,GetHasTech=function(_,id) return have[id] end} end team.GetTechTree=com.GetTechTree
world.Player={} local at=260
local function go(n) local s=run(at+1,at+n) at=at+n local _,c=s:gsub("PrototypeLab","") return c,s end
weld=5000 rules.GetSiegeDoorTimes=function()return 4000,5000,6000 end rules.GetFrontDoorsOpen=no
rules.GetGameStartTime=function()return 5 end
world.PrototypeLab={} reset() assert(go(60)==0,"no lab in base")
new("PrototypeLab",6) assert(go(30)==0,"not all unlocked")
have.CannonPrototypeLab=true local c,s=go(60) assert(c==1 and s:find("Sentry Sentry Sentry PrototypeLab"),s)
for i,l in ipairs(world.PrototypeLab) do if l.pos.x>40 then table.remove(world.PrototypeLab,i) end end bought={} assert(go(60)==1,"again")
for i,l in ipairs(world.PrototypeLab) do if l.pos.x>40 then table.remove(world.PrototypeLab,i) end end bought={}
kSiegeConfig.botMarineFrontLab=false assert(go(60)==0) kSiegeConfig.botMarineFrontLab=true
SiegeXMarineArcs={reserve=function() return 90 end,allowed=function() return true end,ids={}} assert(go(60)==0,"ARC money") SiegeXMarineArcs=nil
kSiegeConfig.botMarineFrontSentries=0 assert(go(60)==1,"without sentries") kSiegeConfig.botMarineFrontSentries=3
print("Front Prototype Lab: last, unlocks, count, rebuy, switch, ARC reserve and no sentries passed")
""")
