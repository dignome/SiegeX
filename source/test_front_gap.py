"""Which places at the marine front are refused: near the front door, on the way in, in a passage."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
src=(Path(__file__).resolve().parents[1]/'output/lua/siegex/MarineBots.lua').read_text()
i=src.index('local cameBy\n'); code=src[i:src.index('local facedDoor',i)]
vm=LuaRuntime(); vm.execute("""V={} V.__index=V function Vector(x,y,z)if type(x)=='table' then return Vector(x.x,x.y,x.z)end return setmetatable({x=x,y=y,z=z},V)end
V.__sub=function(a,b)return Vector(a.x-b.x,a.y-b.y,a.z-b.z)end function V:GetLength()return math.sqrt(self.x^2+self.y^2+self.z^2)end
function DistanceXZ(a,b)return math.sqrt((a.x-b.x)^2+(a.z-b.z)^2)end config={botMarineFrontDoorGap=14} kTechId=setmetatable({},{__index=function(t,k)return k end})
function LookupTechData(t,k,d)return d end function nearestDoor()return Vector(0,0,0)end function findHomeStart()end function homeFloor(h)return h end function PointArray()return {}end
Pathing={GetPathPoints=function(a,b,r)r[1]=a r[2]=b return true end} room=true cut=0 SiegeXLeavesRoom=function()return room end SiegeXCutOff=function()return cut end
guns={} function GetEntitiesWithMixinForTeam()return guns end
home=Vector(25,0,60)
function poor(id,x,z,cx,misses)return SiegeXFrontPoor(id,Vector(x,0,z),Vector(cx,0,0),home,misses or 0)end""")
vm.execute(code); vm.execute("""
for _,id in ipairs{'PhaseGate','InfantryPortal','Armory','SentryBattery','Sentry'} do assert(poor(id,10,0,25)=='too close to the front door') assert(poor(id,18,0,25)==nil,id) end
-- a front position with no room further off: not nearer than itself, and never stuck for good
assert(poor('PhaseGate',9,0,9)) assert(not poor('PhaseGate',9,0,9,10)) assert(poor('PhaseGate',5,0,9,10)) assert(not poor('PhaseGate',5,0,9,20))
assert(poor('Armory',25,8,25)=="on the marines' way in") assert(not poor('PhaseGate',25,0,25)) assert(not poor('Sentry',25,8,25))
room=false assert(poor('Sentry',18,0,25)) room=true cut=50 assert(poor('InfantryPortal',18,0,25)) assert(not poor('InfantryPortal',18,0,25,10))""")
print("Front door distance, way in, passages and fallbacks passed")
# A gun leaves an Exo's width to the next building or stands close beside it (sg_atcs: an Exo stuck between two sentries).
vm.execute("""room=true cut=0 kTeam1Index=1 local function gun(x,z) return {GetOrigin=function()return Vector(x,0,z)end,GetIsAlive=function()return not dead end,GetTechId=function()return 'Sentry' end,isa=function()return false end} end
function LookupTechData(t,k,d) return .7 end guns={gun(18,0)}
assert(poor('Sentry',18,2.2,25)=='an Exo would stick beside it') assert(not poor('Sentry',18,1.6,25)) assert(not poor('Sentry',18,3,25)) assert(not poor('Sentry',18,2.2,25,10)) assert(not poor('Armory',18,2.2,25)) dead=true assert(not poor('Sentry',18,2.2,25))""")
print('Guns leave an Exo its way: passed')
