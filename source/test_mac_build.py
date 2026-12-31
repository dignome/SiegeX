"""The game's own MAC:ProcessConstruct with and without field/MacBuild.lua. Argument: TEH folder."""
import re,sys
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root=Path(__file__).resolve().parents[1]; T=Path(sys.argv[1])/'lua'
src=(T/'CNBalance/Structures/Marine/MAC.lua').read_text()
fn=lambda s,n:re.search(r"^(?:local )?function "+n+r"\(.*?^end\b",s,re.M|re.S).group()
vm=LuaRuntime()
vm.execute("""
HasMixin=function()return true end GetAreFriends=HasMixin Server=true now=10 kSiegeConfig={} kTechDataEngagementDistance="e" kTechDataObstacleRadius="o" kMACConstructEfficacy=1
kOrderStatus={InProgress=1,Completed=2,Cancelled=3} PhysicsMask={} MAC={kConstructRate=.4}
V={} V.__index=V function Vector(x,y,z)return setmetatable({x=x,y=y,z=z},V)end
V.__sub=function(a,b)return Vector(a.x-b.x,a.y-b.y,a.z-b.z)end function V:GetLengthXZ()return math.sqrt(self.x^2+self.z^2)end
GetNormalizedVector=function(v)return v end GetHoverAt=function(_,p)return p end
data={Proto={o=.65},Obs={e=1,o=.8},Shield={e=1,o=.8},Extractor={e=2,o=1.35},Robo={e=5,o=2.1}}
function LookupTechData(t,k,d)local v=data[t][k] if v==nil then return d end return v end
Shared={GetTime=function()return now end,GetEntity=function()return target end}
SiegeXFieldBots={enabled=function()return true end}
function build(tech,x,y) local n=0
 target={GetId=function()return 7 end,GetTechId=function()return tech end,GetOrigin=function()return Vector(0,8,0)end,GetIsBuilt=function()return false end,GetCanConstruct=function()return true end,Construct=function()n=n+1 end}
 moved=false
 local m=setmetatable({timeOfLastConstruct=0,GetOrigin=function()return Vector(x,y,0)end,MoveToTarget=function()moved=true return true end,GetMoveSpeed=function()return 6 end,SmoothTurn=function()end},{__index=MAC})
 m:ProcessConstruct(.03,target,target:GetOrigin()) return n end
""")
vm.execute(fn((T/'NS2Utility.lua').read_text(),'GetEngagementDistance'))
i=src.index('local function GetCanConstructTarget'); vm.execute(src[i:src.index('local function FindSomethingToDo')])
b=vm.globals().build
assert b('Proto',1.2,8.5)==0 and b('Obs',1.3,8.5)==0 and b('Proto',.5,1.3)==1      # the game: beside it no, from below yes
vm.execute("before=GetEngagementDistance"); vm.execute((root/'output/lua/siegex/field/MacBuild.lua').read_text())
for t,d in (('Proto',1.2),('Proto',2),('Obs',1.3),('Obs',2.1),('Shield',1.3),('Extractor',2.6),('Robo',4.9)): assert b(t,d,8.5)==1,(t,d)
assert b('Proto',3,8.5)==0 and vm.globals().moved            # too far: still goes there
assert b('Proto',.5,1.3)==0 and vm.globals().moved           # a floor below: goes there
assert b('Proto',1.2,4.2)==0                                 # 3.8 m storeys too
assert vm.eval("GetEngagementDistance==before")
print("MAC building reach beside buildings, other floors and clean-up passed")
