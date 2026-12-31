"""Destroyed power nodes: TEH destroys random ones at every reset. Marines and MACs repair them."""
from pathlib import Path

here = Path(__file__).resolve().parent
# Reuse the simulated server of the commander test up to its first scenario.
common = (here / "test_commander_phases.py").read_text()
common = common.split('lua.execute((root / "siegex/MarineBots.lua").read_text())')[0]
exec(common)
lua.execute((root / "siegex/MarineBots.lua").read_text())
lua.execute("""
map="sg_test" kSiegeConfig.botMarineLog=true
local lines={}
GetPowerPointForLocation=function()return {GetIsPowering=no} end
Shared.Message=function(t)lines[#lines+1]=t end
gate.pos=Vector(60,0,0) gate.unbuilt=true
team.startTechPoint=new("CommandStation",0)
local node=new("PowerPoint",50)
node.dead=true node.health=0
node.GetIsDisabled=function(o)return o.dead end
node.GetRecentlyDestroyed=function(o)return o.recent end
node.GetIsSocketed=yes
node.HasUnbuiltConsumerRequiringPower=function(o)return o.wanted end
node.GetIsAlive=function(o)return not o.dead end
node.GetIsBuilt=yes                                -- a destroyed node still counts as built
node.GetCanConstruct=no
node.GetCanBeWelded=function(o)return not o.recent and o.health<1 end
work={gate,node}
Shared.GetEntity=function(id)for _,e in ipairs(work) do if e.id==id then return e end end end
local bots={}
for i=1,4 do
 local m=new("Marine",40+i) m.id=100+i m.GetEyePos=m.GetOrigin bots[i]=m
end
local function on(kind,id)
 local n=0
 for _,m in ipairs(bots) do if m.order and m.order:GetType()==kind and m.order:GetParam()==id then n=n+1 end end
 return n
end
-- Nothing in the room needs power: only the gate is worked on.
step(58) step(59) step(60) assert(on("Construct",gate.id)==3 and on("Weld",50)==0)
-- The room needs power: the free marine repairs the node with a Weld order, not a Construct order.
node.recent=true node.wanted=true step(61) assert(on("Weld",50)==0)
node.recent=false step(62) step(63)
assert(on("Weld",50)==1 and on("Construct",50)==0)
-- Progress keeps the order, a stall releases it.
local kept
for _,m in ipairs(bots) do if m.order and m.order:GetType()=="Weld" then kept=m.order end end
for t=64,80,2 do node.health=(t-60)/40 step(t) end
local still for _,m in ipairs(bots) do still=still or m.order==kept end assert(still)
-- With the gate done a second marine joins. When the node is whole all repair orders end.
gate.unbuilt=false step(81) step(82) assert(on("Weld",50)==2)
node.dead=false node.health=1 step(83) assert(on("Weld",50)==0)
local noted,assigned=0,0
for _,l in ipairs(lines) do
 if l:find("is destroyed and has to be repaired",1,true) then noted=noted+1 end
 if l:find("assigned to repair PowerPoint #50",1,true) then assigned=assigned+1 end
end
assert(noted==1 and assigned==2)
-- MACs repair it too.
node.dead=true node.health=0 bots={} world.Marine={}
local mac=new("MAC",45) mac.GetIgnoreOrders=no world.RoboticsFactory={}
step(90) step(91) assert(mac.order and mac.order:GetType()=="Weld" and mac.order:GetParam()==50)
local macOrder=mac.order node.health=.5 step(92) assert(mac.order==macOrder)
node.dead=false node.health=1 step(93) assert(not mac.order or mac.order:GetType()~="Weld")
print("Destroyed power node repair by marines and MACs, waiting, progress and release passed")
""")
