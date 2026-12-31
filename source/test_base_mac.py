"""One MAC stays in the marine base and builds there, the others go out."""
from pathlib import Path
here = Path(__file__).resolve().parent
common = (here / "test_commander_phases.py").read_text().split('lua.execute((root / "siegex/MarineBots.lua").read_text())')[0]
exec(common.replace("kSiegeConfig.botMarineBaseMac=false", ""))
lua.execute((root / "siegex/MarineBots.lua").read_text())
lua.execute("""
map="sg_test" gate.unbuilt=false GetPowerPointForLocation=function() return {GetIsPowering=no} end kSiegeConfig.botMarineNodes=false
local macs={} for i=1,4 do local m=new("MAC",5+i) m.GetIgnoreOrders=no macs[i]=m end
local rts={} work={}
for i,x in ipairs({20,50,65,75,85}) do local e=new("Extractor",x) e.id=200+i e.unbuilt=true rts[i]=e work[#work+1]=e end
local all={} local function add(e) all[#all+1]=e end
Shared.GetEntity=function(id) for _,l in pairs(world) do for _,e in ipairs(l) do if e.id==id then return e end end end end
local function at(id) local n=0 for _,m in ipairs(macs) do if m.order and m.order:GetParam()==id then n=n+1 end end return n end
local function home() local n,k=0 for _,m in ipairs(macs) do if m.order==nil or m.order:GetType()=="Move" or m.order:GetParam()==201 or m.order:GetParam()>=300 then n,k=n+1,m end end return n,k end
for t=52,59 do step(t) end
-- Three go out for the nodes, one keeps to the base's own.
local n,keeper=home() assert(n==1 and keeper.order:GetParam()==201,n)
-- All nodes done, an Exo far out: three escort it, one stays.
for _,e in ipairs(rts) do e.unbuilt=false end
for _,m in ipairs(macs) do if m~=keeper then m.pos=Vector(80,0,0) end end
local exo=new("Exo",90) step(60) step(61)
local out=0 for _,m in ipairs(macs) do if m.order and m.order:GetParam()==90 then out=out+1 assert(m~=keeper) end end assert(out==3)
assert(not keeper.order)
-- Something new in the base: the one at home builds it at once.
local lab=new("ArmsLab",10) lab.id=300 lab.pos=Vector(10,0,3) lab.unbuilt=true work={lab}
step(62) assert(keeper.order:GetParam()==300 and keeper.order:GetType()=="Construct")
lab.unbuilt=false work={} step(63)
-- The game sends it after a marine: beside the base that is let be, out of the base not.
local m=new("Marine",6) m.id=400 m.GetControllingBot=no m.isa=function(_,c) return c=="Marine" end m.combat=true
keeper:GiveOrder("FollowAndWeld",400,m.pos) step(64) assert(keeper.order:GetParam()==400)
m.pos=Vector(40,0,0) step(65) assert(not keeper.order or keeper.order:GetParam()~=400)
-- Drawn away it flies home, and drops that for work.
keeper.pos=Vector(40,0,0) step(71) assert(keeper.order:GetType()=="Move" and keeper.order:GetLocation().x<2)
local back=keeper.order step(72) assert(keeper.order==back)
lab.unbuilt=true work={lab} step(73) assert(keeper.order:GetParam()==300)
-- Nothing outside the base is its business, not even with nothing else to do.
lab.unbuilt=false rts[4].unbuilt=true work={rts[4]} keeper.pos=Vector(5,0,0) step(80) step(81) assert(not keeper.order and at(204)>=1)
-- Lost: another one takes over.
keeper.GetIsAlive=no work={} rts[4].unbuilt=false step(82) step(83) step(84)
local moved=0 for _,x in ipairs(macs) do if x~=keeper and x.order and x.order:GetType()=="Move" then moved=moved+1 end end assert(moved==1,moved)
-- A single MAC of a new round builds everywhere. Switched off, all go out.
rules.GetGameStartTime=function() return 84 end world.MAC={macs[2]} macs[2]:ClearCurrentOrder() rts[4].unbuilt=true work={rts[4]}
step(150) step(151) assert(macs[2].order:GetParam()==204)
kSiegeConfig.botMarineBaseMac=false world.MAC=macs keeper.GetIsAlive=yes rts[4].unbuilt=false work={}
step(152) step(153) for _,x in ipairs(macs) do assert(x.order and x.order:GetParam()==90) end
""")
print("One MAC in the base: nodes, escorts, the game's orders, way home, replacement, single one and switch passed")
