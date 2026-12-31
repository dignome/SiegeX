"""The game's own random build search at a front position a hair under its floor, and BuildRoom's Command Station
rule. Argument: TEH folder."""
import re,sys
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root=Path(__file__).resolve().parents[1]; T=Path(sys.argv[1])/'lua'
fn=lambda p,n:re.search(r"^function "+n+r"\(.*?^end\b",(T/p).read_text(),re.M|re.S).group()
vm=LuaRuntime()
vm.execute("""
V={} V.__index=V function Vector(x,y,z)if type(x)=='table' then return Vector(x.x,x.y,x.z)end return setmetatable({x=x,y=y,z=z},V)end
V.__add=function(a,b)return Vector(a.x+b.x,a.y+b.y,a.z+b.z)end V.__sub=function(a,b)return Vector(a.x-b.x,a.y-b.y,a.z-b.z)end
function V:GetLength()return math.sqrt(self.x^2+self.y^2+self.z^2)end function V:GetLengthXZ()return math.sqrt(self.x^2+self.z^2)end
function VectorCopy(a,b)b.x,b.y,b.z=a.x,a.y,a.z end
ASSERT=assert FLOOR=6.5024 now=10 Server=true kSiegeConfig={} CollisionRep={} PhysicsMask={} EntityFilterAll=function()end GetIsPointOnInfestation=1
Script={Load=function()end}
function GetRandomPointsWithinRadius(o,a,b)local t=math.random()*6.28 local r=math.random()*b return {Vector(o.x+r*math.cos(t),FLOOR,o.z+r*math.sin(t))}end
Pathing={GetClosestPoint=function(p)return Vector(p.x,FLOOR,p.z)end}
Shared={GetTime=function()return now end,CollideCapsule=function()return false end,
 TraceCapsule=function(a,b,r,h)return {fraction=.5,endPoint=Vector(a.x,FLOOR+r+h/2,a.z)}end,
 TraceRay=function(a,b)return {fraction=math.min(a.y,b.y)<FLOOR and .9 or 1}end}
kTechId={SentryBattery=1,Armory=2,CommandStation=3} kStructureAttachClass="c" kTechDataAttachOptional="o"
function LookupTechData(t,k,d) if k=="c" and t==3 then return "TechPoint" end return d end
function GetEntitiesWithinRange(_,p,r)return points or {} end
function GetEntitiesWithMixinForTeam()return {}end
function GetEntitiesForTeamWithinRange()return {}end
""")
for n in ('GetExtents','ValidateSpawnPoint','GetRandomSpawnForCapsule'): vm.execute(fn('NS2Utility.lua',n))
vm.execute(fn('bots/CommanderBrain.lua','GetRandomBuildPosition'))
g=vm.globals(); V=g.Vector
assert all(g.GetRandomBuildPosition(1,V(111.75,6.5,123.78),6) is None for _ in range(50))      # the fault
assert all(g.GetRandomBuildPosition(1,V(111.75,7.0,123.78),6) is not None for _ in range(50))
vm.execute((root/'output/lua/siegex/BuildRoom.lua').read_text())
assert g.GetRandomBuildPosition(2,V(111.75,7,123.78),8) is not None and g.GetRandomBuildPosition(1,V(111.75,7,123.78),6) is not None
assert g.GetRandomBuildPosition(3,V(111.75,7,123.78),15) is None
vm.execute("points={{GetAttached=function()return true end}} now=20"); assert g.GetRandomBuildPosition(3,V(111.75,7,123.78),15) is None
vm.execute("points={{GetAttached=function()end}} now=30"); assert g.GetRandomBuildPosition(3,V(111.75,7,123.78),15) is not None
s=(root/'output/lua/siegex/MarineBots.lua').read_text()
vm.execute("math.atan2=math.atan2 debugLog=nil kStructureSnapRadius=4 legalFrom=5 function GetIsBuildLegal(id,p)local d=math.sqrt((p.x-111.75)^2+(p.z-123.78)^2) return d>legalFrom,Vector(p.x,FLOOR,p.z),nil,'BLOCKED' end")
vm.execute(s[s.index('local kFrontRings='):s.index('local facedDoor')]+"\nfrontTry=frontPlace")
c=V(111.75,6.5,123.78)
hits=[g.frontTry(1,"battery",None,c,8) for _ in range(5)]; assert any(h is not None for h in hits)
vm.execute("legalFrom=99"); assert all(g.frontTry(1,"battery",None,c,8) is None for _ in range(20))
print("Front placement under the floor, fixed points and Command Station tech point rule passed")
