"""When the line about the pre-combat pad shows: on the pad, or before it and facing it, not from the floor below or through a wall."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
c = (Path(__file__).resolve().parents[1] / "output/lua/siegex/precombat/Client.lua").read_text(encoding="utf-8-sig")
lua = LuaRuntime(); lua.compile(c)
lua.execute("""V={} V.__index=V function Vector(x,y,z) return setmetatable({x=x,y=y,z=z},V) end V.__add=function(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end V.__sub=function(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end
function V:GetLength() return math.sqrt(self.x^2+self.y^2+self.z^2) end CollisionRep={} PhysicsMask={} EntityFilterAll=function() end free=1 Shared={TraceRay=function() return {fraction=free} end}
P={onPad=function(pos,c,r) local d=pos-c return math.abs(d.y)<1.6 and d.x*d.x+d.z*d.z<=r*r end} pad=Vector(94,134,107)
function man(x,y,z,dx,dy,dz) return {GetOrigin=function() return Vector(x,y,z) end,GetEyePos=function() return Vector(x,y+1.7,z) end,GetViewCoords=function() return {zAxis=Vector(dx,dy,dz)} end} end
""" + c[c.index("local kNear,kLevel="):c.index("local lastText,lastWarning")] + "BEFORE=before")
lua.execute("""local function sees(...) return BEFORE(man(...),pad) end
assert(sees(94,134,101,0,0,1)) assert(sees(94,134,101,.6,-.5,.62)) assert(not sees(94,134,101,0,0,-1)) assert(not sees(94,134,101,1,0,0))    -- before it: facing it only
assert(not sees(90,129.4,105,.8,0,.4)) assert(not sees(94,129.4,107,0,1,0))      -- a floor below, also right under it
assert(not sees(94,134,96,0,0,1)) free=.5 assert(not sees(94,134,101,0,0,1))     -- too far, a wall between
assert(sees(94.5,134,107.5,0,0,-1)) assert(sees(94,134.5,107,0,-1,0))            -- on it whichever way he looks
free=1 assert(sees(94,133.2,103,0,0,1))""")
print("Pre-combat pad line: before it, facing, floor below, walls, on it passed")
