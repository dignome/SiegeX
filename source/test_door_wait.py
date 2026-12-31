"""A bot that waits at a shut door which opens soon is not respawned as lost (field/Walk.lua). No arguments."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
src = (Path(__file__).resolve().parents[1] / "output/lua/siegex/field/Walk.lua").read_text()
i = src.index("local kDoorNear"); code = "local kGiveUp=60 " + src[i:src.index("-- Up onto a ledge", i)] + " wait=giveUp"
vm = LuaRuntime(); vm.execute("""V={} V.__index=V function Vector(x,y,z) if type(x)=='table' then return Vector(x.x,x.y,x.z) end return setmetatable({x=x,y=y,z=z},V) end
V.__sub=function(a,b)return Vector(a.x-b.x,a.y-b.y,a.z-b.z)end function V:GetLength()return math.sqrt(self.x^2+self.y^2+self.z^2)end
F={note=function(t)said=t end} Shared={GetTime=function()return now end,GetEntitiesWithClassname=function()return doors end} ientitylist=ipairs
function GetGamerules()return {GetSiegeDoorTimes=function()return 240,540,1140 end,GetGameStartTime=function()return 1000 end}end
doors={{type=0,GetOrigin=function()return Vector(0,0,0)end,GetIsOpened=function()return open end}}
function man(x) dead=false return {GetId=function()return 1 end,GetOrigin=function()return Vector(x,0,0)end,GetName=function()return 'Rex'end,Kill=function()dead=true end} end
-- Stands there from second a to b of the round; true when he is respawned.
function stand(x,a,b) local m,p={},man(x) for t=a,b do now=1000+t wait(m,p,Vector(50,0,0)) end return dead end""")
vm.execute(code); vm.execute("""assert(not stand(3,160,239)) assert(stand(20,160,239)) assert(stand(3,10,80)) open=true assert(stand(3,160,239)) open=false
doors[1].type=1 assert(stand(3,160,239)) assert(not stand(3,460,539))""")
print("Waiting at a door that opens soon: passed")
