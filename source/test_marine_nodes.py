"""Extractors: every node on the marines' side at once, none beyond the doors, retaken when lost."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime

here = Path(__file__).parent
root = here.parent / "output/lua"
fixture = (here / "test_commander_phases.py").read_text().split('lua.execute("""', 1)[1].split('"""', 1)[0]
lua = LuaRuntime()
lua.execute((root / "sg_Config.lua").read_text())
lua.execute(fixture)
lua.execute((root / "siegex/MarineBots.lua").read_text())
lua.execute("""
map="sg_nodes" now=0 funds=200
infested={}
function GetIsPointOnInfestation(p) return infested[p.x]==true end
kSiegeConfig.botMarineMAC=false
gate.unbuilt=false
-- A shut door at x 120: no way across it. A hive at 200.
paths=0
Pathing.GetPathPoints=function(a,b,points)
 paths=paths+1
 if now<240 and (a.x<120)~=(b.x<120) then return false end
 points[1]=b return true
end
hive=new("Hive",200)
local function point(x) local p=new("ResourcePoint",x) p.GetAttached=function(o) return o.rt end return p end
nodes={point(6),point(60),point(90),point(110),point(150),point(190)}
bought=0
function com:ProcessTechTreeActionForEntity(tech,pos)
 assert(tech:GetTechId()=="Extractor")
 for _,p in ipairs(nodes) do if p.pos==pos then
  if p.refuse then return false end
  assert(not p.rt) p.rt=new("Extractor",pos.x) p.rt.unbuilt=true bought=bought+1 return true end end
 error("not a node")
end
for t=1,8 do step(t) end
assert(bought==4 and nodes[4].rt and not nodes[5].rt and not nodes[6].rt,bought)
assert(SiegeXMarineNodeWhy(nodes[5])=="not on the marines' side of the doors")
local before=paths step(9) step(10) assert(paths-before<=40)
kSiegeConfig.botMarineFront=false assert(brain.sxPurchases)
-- Lost before the doors open: taken again after a short wait, not while an alien is there.
nodes[2].rt=nil
local skulk=new("Player",62)
step(24) assert(not nodes[2].rt and SiegeXMarineNodeWhy(nodes[2])=="aliens are near it")
world.Player={} step(28) assert(nodes[2].rt and bought==5)
nodes[3].rt=nil nodes[3].refuse=true step(44) assert(SiegeXMarineNodeWhy(nodes[3])=="the game refused the extractor")
nodes[3].refuse=nil step(49) assert(nodes[3].rt)
-- Covered by infestation: left alone, by the game's commander too, until it is gone.
nodes[4].rt=nil infested[110]=true step(70) step(100)
assert(not nodes[4].rt and SiegeXMarineNodeWhy(nodes[4])=="infestation covers it")
assert(brain:ExecuteTechId(com,"Extractor",nodes[4].pos,com)==false and brain:ExecuteTechId(com,"Extractor",Vector(150,0,0),com))
infested[110]=nil step(104) assert(nodes[4].rt) bought=bought-1
-- Doors open: the far nodes stay with the game's commander, ours are still retaken.
step(250) step(251) assert(bought==6 and not nodes[5].rt and SiegeXMarineNodeWhy(nodes[5])==nil)
nodes[1].rt=nil funds=5 step(270) assert(select(2,SiegeXMarineNodeWhy(nodes[1])):find("has 5"))
funds=50 step(271) assert(nodes[1].rt)
nodes[1].rt=nil step(905) assert(not nodes[1].rt)
-- A human commander, or the switch off: nothing.
human=true now=0 local b=bought step(1) step(2) assert(bought==b)
""")
# The game's own commander only chooses among nodes that can be walked to and are not infested.
src = (root / "siegex/MarineBots.lua").read_text()
code = src[src.index("local function reachableNodes"):src.index("local function guardExpansion")]
lua = LuaRuntime()
lua.execute("""
now=0 start=0 asked=0 shut=true infested={}
local V={} V.__index=V V.__sub=function(a,b) return setmetatable({x=a.x-b.x},V) end function V:GetLength() return math.abs(self.x) end
function at(x) return setmetatable({x=x},V) end
Shared={GetTime=function() return now end} home=at(0)
function GetGamerules() return {GetGameStartTime=function() return start end,GetTeam1=function() return {startTechPoint={GetOrigin=function() return home end}} end} end
function GetIsPointOnInfestation(p) return infested[p.x] end
function wayFromTeam(_,pos) asked=asked+1 if pos.x<100 or not shut then return pos.x end end
function node(x) return {GetId=function() return x end,GetOrigin=function() return at(x) end} end
""" + code + """
local state,list={},{node(150),node(20),node(60),node(110)}
local function xs() local r={} for _,p in ipairs(reachableNodes(state,list)) do r[#r+1]=p.GetId() end return table.concat(r," ") end
assert(xs()=="20" and xs()=="20 60") xs() assert(xs()=="20 60" and asked==4)
for i=1,20 do xs() end assert(asked==4)          -- nothing new to ask for ten seconds
infested[60]=true assert(xs()=="20") infested[60]=nil
now=11 shut=false for i=1,4 do xs() end assert(xs()=="150 20 60 110" and asked==8)
start=20 now=20 shut=true assert(xs()=="20" and asked==9)
""")
print("Marine side nodes, retake, refusal, far side and handoff passed")

lua = LuaRuntime()
lua.execute("""
Server={} calls,said=0,{}
Shared={GetEntitiesWithTagInRange=function() calls=calls+1 return {1} end,Message=function(t) said[#said+1]=t end}
""" + (root / "siegex/RangeGuard.lua").read_text() + """
local nan=0/0
local function ask() return Shared.GetEntitiesWithTagInRange("LOS",{x=nan,y=nan,z=nan},5) end
for i=1,50 do assert(#ask()==0) end
assert(calls==0 and #said==1 and said[1]:find("LOS"))
local mine={} assert(Shared.GetEntitiesWithTagInRange("LOS",{x=0,y=nan,z=0},5,nil,mine)==mine)
assert(#Shared.GetEntitiesWithTagInRange("LOS",{x=0,y=1,z=0},5)==1 and calls==1)
print("Invalid search points passed")
""")
