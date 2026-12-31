"""What BuildRoom's floor count says a building would cut off, its cost, and a commander bot put on its team from outside."""
import re,time
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root=Path(__file__).resolve().parents[1]; L=root/'output/lua/siegex'
vm=LuaRuntime(); g=vm.globals()
vm.execute("""V={} V.__index=V function Vector(x,y,z)if type(x)=='table' then return Vector(x.x,x.y,x.z)end return setmetatable({x=x,y=y,z=z},V)end
V.__sub=function(a,b)return Vector(a.x-b.x,a.y-b.y,a.z-b.z)end V.__add=function(a,b)return Vector(a.x+b.x,a.y+b.y,a.z+b.z)end
function V:GetLength()return math.sqrt(self.x^2+self.y^2+self.z^2)end function V:GetLengthXZ()return math.sqrt(self.x^2+self.z^2)end
now=10 kTeam1Index=1 built={} kSiegeConfig={} Server=true Script={Load=function()end} Shared={GetTime=function()return now end}
kTechId=setmetatable({},{__index=function(t,k)return k end}) function LookupTechData(t,k,d)return d end
function GetEntitiesWithMixinForTeam()return built end function GetEntitiesWithinRange()return {}end function GetRandomBuildPosition()end
-- two rooms of 12 x 12 m joined by a passage 3 m wide
Pathing={GetClosestPoint=function(p)local x,z=p.x,p.z
 local ok=math.abs(z)<6 and (x>-13.5 and x<-1.5 or x>1.5 and x<13.5) or math.abs(x)<=1.5 and math.abs(z)<1.5
 return ok and Vector(x,0,z) or Vector(p) end}""")
vm.execute((L/'BuildRoom.lua').read_text()); V=g.Vector; at=V(-6,0,0)
t=time.time(); assert g.SiegeXCutOff(V(0,0,0),1.6,at)>100; first=time.time()-t                      # plugs the passage
t=time.time()
for _ in range(100): assert g.SiegeXCutOff(V(-9,0,2),1.6,at)==0
each=(time.time()-t)/100
assert g.SiegeXCutOff(V(-9,8,2),1.6,at)==0
assert g.SiegeXCutOff(V(60,0,2),1.6,at)==0
assert first<.1 and each<.005,(first,each)
print(f"Cut-off floor count passed (floor walk {first*1000:.0f} ms, each place {each*1000:.1f} ms)")
src=(L/'MarineBots.lua').read_text(); f=re.search(r"^local function wakeCommanders.*?^end\\b".replace('\\\\','\\'),src,re.M|re.S).group()
vm.execute("function log(t)said=(said or 0)+1 end "+f.replace('local function','function',1)+"""
local function bot(team,on,joined)return {team=team,teamJoined=joined,GetPlayer=function()return on and {GetTeamNumber=function()return on end,GetName=function()return "x"end}end}end
gCommanderBots={bot(1,1,false),bot(1,0,false),bot(2,2,true),bot(2,nil,false),bot(2,1,false),bot(2,2,false)} wakeCommanders() wakeCommanders()
assert(said==2 and gCommanderBots[1].teamJoined and gCommanderBots[6].teamJoined and not gCommanderBots[2].teamJoined and not gCommanderBots[4].teamJoined and not gCommanderBots[5].teamJoined)""")
print("Commander bots put on their team from outside passed")
