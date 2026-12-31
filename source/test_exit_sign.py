"""The word EXIT over the green pad of the pre-combat arena: where, how large, when hidden, and how Client.lua calls it."""
import re
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root = Path(__file__).resolve().parents[1] / "output/lua/siegex/precombat"
lua = LuaRuntime(); lua.execute("""
V={} V.__index=V function Vector(x,y,z) return setmetatable({x=x,y=y,z=z},V) end V.__add=function(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end V.__sub=function(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end V.__mul=function(a,n) return Vector(a.x*n,a.y*n,a.z*n) end
function V:GetLength() return math.sqrt(self.x^2+self.y^2+self.z^2) end function V:DotProduct(b) return self.x*b.x+self.y*b.y+self.z*b.z end
now=10 free=1 made,gone=0,0 function Color(r,g,b,a) return {a=a} end Fonts={} GUIItem={} kGUILayerPlayerNameTags=1 CollisionRep={} PhysicsMask={} EntityFilterAll=function() end
Shared={GetTime=function() return now end,TraceRay=function() return {fraction=free} end}
item=setmetatable({GetTextHeight=function() return 80 end},{__index=function(t,k) return function(_,v) t['_'..k]=v end end}) GUI={DestroyItem=function() gone=gone+1 end} GUIManager={CreateTextItem=function() made=made+1 return item end}
eye,dir=Vector(0,1.7,0),Vector(0,0,1) -- 90 degrees wide, 1920 pixels
Client={WorldToScreen=function(p) local d=p-eye local z=d:DotProduct(dir) return Vector(960+960*d.x/z,540-960*d.y/z,0) end}
player={GetEyePos=function() return eye end,GetViewCoords=function() return {zAxis=dir,xAxis=Vector(1,0,0)} end} SiegeXLifetime={try=function(_,f,...) f(...) end} SiegeXPractice={}""")
lua.execute((root / "ExitSign.lua").read_text())
lua.execute("""local P=SiegeXPractice local function shown() return item._SetIsVisible end
P.hideExit() assert(made==0) P.showExit(player,Vector(0,0,10)) assert(made==1 and shown() and item._SetText=='EXIT')
assert(math.abs(item._SetPosition.x-960)<1 and item._SetPosition.y<540 and math.abs(item._SetScale.x*80-.55*96)<1)      -- .55 m at 10 m
P.showExit(player,Vector(0,0,5)) assert(math.abs(item._SetScale.x*80-.55*192)<1) P.showExit(player,Vector(0,0,38)) assert(math.abs(item._SetScale.x*80-16)<.1)
P.showExit(player,Vector(0,0,-10)) assert(not shown()) P.showExit(player,Vector(0,0,60)) assert(not shown())
free=.5 now=11 P.showExit(player,Vector(0,0,10)) assert(not shown()) free=1 now=11.05 P.showExit(player,Vector(0,0,10)) assert(not shown()) now=11.2 P.showExit(player,Vector(0,0,10)) assert(shown())
P.clearExit() assert(gone==1) P.clearExit() assert(gone==1) P.showExit(player,Vector(0,0,10)) assert(made==2)""")
c = (root / "Client.lua").read_text(encoding="utf-8-sig"); lua.compile(c)
update = c[c.index('Event.Hook("UpdateClient"'):]
assert update.index("P.hideExit()") < update.index("local room=P.room") and "P.clearExit()" in re.search(r"function P\.hide\(room\).*?\nend", c, re.S).group()
assert update.index("if p.buyMenu then return end") < update.index("P.showExit(p,P.world(Vector(P.side(team)*P.plan.pad,0,0)))") < update.index("showBoard()")
print("Exit sign: place, size, walls, distance, behind, release passed")
