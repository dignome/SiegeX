"""Regression cases for the SiegeX commander and movement audit."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime

source = Path(__file__).resolve().parent
root = source.parent / "output/lua/siegex"
fixture = (source / "test_commander_phases.py").read_text().split('lua.execute("""', 1)[1].split('"""', 1)[0]

def section(file, start, stop):
    text = (root / (file + ".lua")).read_text()
    return text[text.index(start):text.index(stop, text.index(start))]

def game():
    vm = LuaRuntime()
    vm.execute((root.parent / "sg_Config.lua").read_text())
    vm.execute(fixture)
    vm.execute((root / "MarineBots.lua").read_text())
    vm.execute('map="sg_test" funds=0')
    return vm

game().execute("""
local m=new("MAC",12) m.GetIgnoreOrders=no
new("Exo",50)
work={}
for i=1,5 do local e=new("Extractor",20+i*5) e.unbuilt=true work[i]=e end
local orig=Pathing.GetPathPoints
Pathing.GetPathPoints=function(a,b,path) if b.x<43 then return false end return orig(a,b,path) end
Shared.GetEntity=function(id) for _,v in ipairs(work) do if v.id==id then return v end end end
for t=1,4 do step(t) end
assert(m.order and m.order:GetParam()==45)
work[5].unbuilt=false
for t=5,9 do step(t) end
assert(m.order and m.order:GetParam()==50)
""")

game().execute("""
local job=new("Extractor",32) job.unbuilt=true work={job}
for i=1,11 do new("Marine",i+4) end
local orig=Pathing.GetPathPoints
Pathing.GetPathPoints=function(a,b,path) if a.x~=15 then return false end return orig(a,b,path) end
for t=1,8 do step(t) if world.Marine[11].order then break end end
assert(world.Marine[11].order:GetParam()==32)
""")

game().execute("""
funds=100 kSiegeConfig.botMarineMAC=false
step(54)
gate.unbuilt=false
weld=60
function GetEntitiesForTeamWithinRange(c,n,pos,r)
    if c=="Player" and n==1 then return {gate} end
    return {}
end
step(61) assert(purchase=="PhaseGate")
step(905) assert(not purchase)
""")

game().execute("""
local m=new("MAC",8) m.GetIgnoreOrders=no
local f=new("RoboticsFactory",10)
f.GetIsResearching=no f.GetResearchingId=no f.GetTechAllowed=com.GetTechAllowed
function f:ManufactureEntity()return self.researchingPlayerId end
step(54)
funds=20 f.deployed=true
step(55) assert(not purchase)
funds=30 step(56) assert(purchase=="MAC")
f.researchId="MAC" f.researchingPlayerId=nil assert(f:ManufactureEntity()==Entity.invalidId)
f.researchingPlayerId=77 assert(f:ManufactureEntity()==77)
""")

game().execute("""
local A={active=function()return map=="sg_test" and not human end}
local state={round=0}
local function Note() end
local PlayerBot={GenerateMove=function(self)return self.marker:GetType()end}
local function member(i,class)
    local p=new(class,i)
    local b=setmetatable({},{__index=PlayerBot})
    return {bot=b,player=p}
end
""" + section("alien/Siege","local function eligible(entry)","local function UseDrifter") + """
local bots={member(1,"Onos"),member(2,"Skulk")}
local pos=Vector(0,0,0)
kSiegeConfig.botAlienSiegeShare=0
UpdateSquad(bots,pos)
bots[1].player=new("Gorge",1)
bots[2].player.GetIsAlive=no
for i=3,12 do bots[i]=member(i,"Fade") end
local squad,set=UpdateSquad(bots,pos)
assert(#squad==2 and set[bots[3].bot] and set[bots[4].bot])
state.squadList=set
local function marker()return {GetType=function()return "ExpandingMarker" end} end
local custom=marker()
restrict(custom,"squad")
for i,v in ipairs(bots) do
    v.bot.marker=custom
    assert((v.bot:GenerateMove()=="ExpandingMarker")== (i==3 or i==4))
end
assert(custom:GetType()=="ExpandingMarker")
human=true assert(bots[1].bot:GenerateMove()=="ExpandingMarker")
human=false map="sg_slopsiege007" assert(bots[1].bot:GenerateMove()=="ExpandingMarker")
map="sg_test" bots[1].bot.marker=marker()
assert(bots[1].bot:GenerateMove()=="ExpandingMarker")
""")

game().execute("""
local A={practice=no}
local scout=new("Drifter",10)
scout.GetTeamNumber=function()return 2 end
local state={scoutId=10,scout=scout}
Shared.GetEntity=function()return scout end
""" + section("alien/Attack","local function currentScout","local function UpdateScout") + """
assert(currentScout()==scout)
scout=new("Drifter",10)
assert(not currentScout())
""")

game().execute("""
local A={IsSiegeRoomName=yes}
local loc=new("Location",5)
GetLocations=function()return {loc} end
Shared.GetEntity=function()return loc end
local count=0
Pathing.GetClosestPoint=function()count=count+1 end
""" + section("alien/SiegeSafe","local kGridStep","-- How far the nearest") + """
for i=1,130 do
    local before=count
    A.advanceSiegeFloor()
    assert(count-before<=192)
end
assert(count==23273 and not A.siegeFloorPending())
map="sg_clipped"
local mt=getmetatable(loc.pos)
mt.__mul=function(v,n)return Vector(v.x*n,v.y*n,v.z*n)end
loc.scale=Vector(20,20,20)
loc.GetAngles=function()return {GetCoords=function()return {
 xAxis=Vector(1,0,0),yAxis=Vector(0,1,0),zAxis=Vector(0,0,1)}end}end
count=0
A.advanceSiegeFloor()
assert(not A.siegeFloorPending() and count>0 and count<192)
""")
print("Builder and MAC rotation, reserve, siege maintenance, squad, marker isolation, scout and floor budgets passed")

game().execute("""
local F={}
local player=new("Onos",3)
player.GetTeamNumber=function()return 2 end
""" + section("FieldBots","local windows,backoff","local installed = false") +
section("field/MoveTargetLevel","local kLevelGap","local function Closest") + """
F.cleanMoves()
cache.a={time=now} sharedBest.b={time=now}
for i=1,24 do assert(F.probe(player,1)) end
assert(not F.probe(player,1))
now=now+4
F.cleanMoves()
assert(F.probe(player,1) and not next(cache) and not next(sharedBest))
cache.a={time=now} sharedBest.b={time=now}
rules.GetGameStartTime=function()return 22 end
F.cleanMoves()
assert(not next(cache) and not next(sharedBest))
""")
print("Field path budget, cache expiration and round change passed")

game().execute("""
kTechId.CombatBuilderTech="CombatBuilderTech" MarineComPlan={NextAction=yes}
local mines={GetResearched=no,GetResearching=no}
local tool={GetResearched=no,GetResearching=no,GetAvailable=yes}
local tree={GetTechNode=function(_,id)
    if id=="MinesTech" then return mines end
    if id=="CombatBuilderTech" then return tool end
    return node(nil,id)
end}
com.GetTechTree=function()return tree end
brain.GetDoableTechIds=function()
    return {MinesTech=true,CombatBuilderTech=true,GrenadeTech=true,AdvancedArmoryUpgrade=true}
end
kSiegeConfig.botMarineMAC=false funds=100
step(2)
local function choices() return brain:GetDoableTechIds(com) end
assert(choices().MinesTech and not choices().CombatBuilderTech)
mines.GetResearching=yes
assert(not choices().CombatBuilderTech and not choices().GrenadeTech)
assert(not brain:ExecuteTechId(com,"CombatBuilderTech"))
mines.GetResearching=no mines.GetResearched=yes
assert(choices().CombatBuilderTech and not choices().GrenadeTech and not choices().AdvancedArmoryUpgrade)
-- Nothing else waits without the plan, or longer than a minute with it.
MarineComPlan=nil assert(choices().GrenadeTech and choices().AdvancedArmoryUpgrade) MarineComPlan={NextAction=yes}
local at=now now=at+61 assert(choices().GrenadeTech and brain:ExecuteTechId(com,"GrenadeTech")) now=at
assert(not brain:ExecuteTechId(com,"GrenadeTech"))
assert(brain:ExecuteTechId(com,"CombatBuilderTech"))
tool.GetResearching=yes
assert(choices().GrenadeTech and not choices().CombatBuilderTech)
tool.GetResearching=no tool.GetResearched=yes
assert(choices().GrenadeTech and not brain:ExecuteTechId(com,"CombatBuilderTech"))
tool.GetResearched=no
human=true assert(choices().GrenadeTech and brain:ExecuteTechId(com,"GrenadeTech"))
human=false map="sg_slopsiege007" assert(choices().GrenadeTech and brain:ExecuteTechId(com,"GrenadeTech"))
map="sg_test" kSiegeMapHasMarinePlan=true assert(choices().GrenadeTech)
kSiegeMapHasMarinePlan=nil kTechId.CombatBuilderTech=nil assert(choices().GrenadeTech)
""")
print("Mines completion, Combat Builder priority, duplicate prevention and plan isolation passed")
