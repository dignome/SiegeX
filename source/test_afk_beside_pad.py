"""Where an AFK player is put when pre-combat takes him out: next to the pad, never behind a wall or door, over a drop or outside the map."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
src = (Path(__file__).resolve().parents[1] / "output/lua/siegex/precombat/Server.lua").read_text()
part = src[src.index("local function clear(pos,half)"):src.index("local function base(team)")] + src[src.index("local kBeside="):src.index("    -- Back to where") if "    -- Back to where" in src else src.index("-- Back to where he came in from")]
lv = src[src.index("local function leave(client,s,aside)"):]; lv = lv[:lv.index("        p=avatar(")] + "    return pos end end\n"
def world(**k):
    """floor(x,z): height or nil; wall(x,z): level geometry; thing(x,z): a building or shut door; room, mesh: like floor."""
    lua = LuaRuntime(); g = lua.globals()
    d = dict(floor="0", wall="false", thing="false", room="true", mesh="true", players="{}"); d.update(k)
    lua.execute("""local V={} V.__index=V function Vector(x,y,z) if type(x)=='table' then return Vector(x.x,x.y,x.z) end return setmetatable({x=x,y=y,z=z},V) end
V.__sub=function(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end V.__add=function(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end function V:GetLength() return math.sqrt(self.x^2+self.y^2+self.z^2) end
CollisionRep,PhysicsMask={},{} SiegeXWater={surface=function() end} PointArray=function() return {} end
local function floor(x,z) return %(floor)s end local function wall(x,z) return %(wall)s end local function thing(x,z) return %(thing)s end
function EntityFilterAll() return 'all' end function EntityFilterOneAndIsa() return 'players' end
local function hit(x,z,h,filter) for dx=-h,h,h do for dz=-h,h,h do if wall(x+dx,z+dz) or filter~='all' and thing(x+dx,z+dz) then return true end end end return false end
Shared={TraceRay=function(a,b) local y=floor(a.x,a.z) if not y or y>a.y or y<b.y then return {fraction=1} end return {fraction=.5,normal={y=1},endPoint=Vector(a.x,y,a.z)} end,
 CollideBox=function(half,pos,_,_,filter) return hit(pos.x,pos.z,half.x,filter) end,
 TraceCapsule=function(a,b,r,_,_,_,filter) for i=0,20 do local t=i/20 if hit(a.x+(b.x-a.x)*t,a.z+(b.z-a.z)*t,r,filter) then return {fraction=t} end end return {fraction=1} end}
GetLocationForPoint=function(p) local x,z=p.x,p.z return %(room)s and {} or nil end
others=%(players)s function GetEntitiesWithinRange(_,p,r) local l={} for _,o in ipairs(others) do if (Vector(o[1],p.y,o[2])-p):GetLength()<=r then l[#l+1]=o end end return l end
Pathing={GetClosestPoint=function(p) local x,z=p.x,p.z if %(mesh)s and floor(x,z) then return Vector(x,floor(x,z),z) end return Vector(p) + Vector(0,9,0) end,
 GetPathPoints=function(a,b,l) if broken then error('mesh') end l[1]=b return true end}
P={pad=function() return Vector(0,0,0) end,onPad=function(p,c,r) local d=p-c return math.abs(d.y)<1.6 and d.x*d.x+d.z*d.z<=r*r end}
said=0 life={try=function(_,f,...) local ok,r=pcall(f,...) if not ok then said=said+1 end return ok,r end}
function dropShield() end function release() end me={GetIsAlive=function() return true end,GetTeamNumber=function() return 1 end} function current() return me end Server={GetOwner=function() return 1 end}
""" % d + part + "BESIDE=beside\n" + lv + "LEAVE=leave S={team=1,origin=Vector(.5,0,.4)}")
    return lua, lambda: lua.eval("BESIDE(me,S)"), lambda aside=True: lua.eval("LEAVE")(1, g.S, aside)
def spots(find, n=60): return [(q.x, q.z, q.y) for q in (find() for _ in range(n)) if q]
far = lambda s: all(2 < (x * x + z * z) ** .5 < 4.1 for x, z, y in s)

_, find, leave = world(); s = spots(find); assert len(s) == 60 and far(s) and len({round(x, 1) for x, *_ in s}) > 5      # open floor: any side
# A wall at x 2 with floor behind it, a shut door or building at z 2: only the open side.
_, find, _ = world(wall="x>1.9 and x<2.1", thing="z>1.9 and z<2.3"); s = spots(find); assert len(s) == 60 and far(s) and all(x < 1.9 and z < 1.9 for x, z, _ in s)
# Void past x 1 and the outside of the map: floor there, but no room name, or no walking floor.
_, find, _ = world(floor="x<1 and 0 or nil"); s = spots(find); assert s and all(x < 1 for x, *_ in s)
for what in ("room", "mesh"):
    _, find, _ = world(**{what: "x<1"}); s = spots(find); assert s and all(x < 1 for x, *_ in s), what
# A drop or a high ledge beside it is not the pad's floor.
_, find, _ = world(floor="x>1.5 and -3 or z>1.5 and 1.2 or 0"); s = spots(find); assert s and all(y < .1 and y > -.1 for *_, y in s)
# Not into another player.
_, find, _ = world(players="{{-2.6,0},{0,2.6},{0,-2.6},{2.6,0}}"); s = spots(find)
assert s and all(((x - a) ** 2 + (z - b) ** 2) ** .5 > 1.25 for x, z, _ in s for a, b in ((-2.6, 0), (0, 2.6), (0, -2.6), (2.6, 0)))
# No safe place: back onto the pad where he came in. Also after an error.
lua, find, leave = world(wall="x*x+z*z>4"); assert find() is None; q = leave(); assert (q.x, q.z) == (.5, .4) and lua.eval("said") == 0
lua, find, leave = world(); lua.execute("broken=true"); q = leave(); assert (q.x, q.z) == (.5, .4) and lua.eval("said") == 1
# Leaving by himself: on the pad as before, and beside it only when somebody stands there.
_, _, leave = world(); q = leave(False); assert (q.x, q.z) == (.5, .4); q = leave(True); assert (q.x ** 2 + q.z ** 2) ** .5 > 2
_, _, leave = world(players="{{.5,.4}}"); q = leave(False); assert (q.x ** 2 + q.z ** 2) ** .5 > 2
print("AFK players beside the pad: walls, doors, void, outside, drops, others and no room passed")
