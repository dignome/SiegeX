"""The pre-combat pad and the places marines come to life at: distance both ways, and nobody is taken in who spawned on the pad. Runs the real code."""
import re, random, math
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root = Path(__file__).resolve().parents[1]
src = (root / "output/lua/siegex/precombat/Server.lua").read_text(encoding="utf-8-sig")
import contextlib, io
with contextlib.redirect_stdout(io.StringIO()): import test_precombat_respawn as T
# 1. Where the pad goes: round floors of several sizes, portals put down first, as the game does.
part = src[src.index("local function taken(pos,home)"):src.index("-- Spawn real marine structures")]
def floor(size, portals, others=()):
    lua = LuaRuntime(); lua.execute(T.PRE); g = lua.globals()
    lua.execute("SIZE=%g ips={} con={} PhysicsMask={} CollisionRep={}" % size)
    for x, z in portals: lua.execute("ips[#ips+1]=Vector(%g,0,%g) con[#con+1]=ips[#ips]" % (x, z))
    for x, z in others: lua.execute("con[#con+1]=Vector(%g,0,%g)" % (x, z))
    lua.execute("""
getmetatable(Vector(0,0,0)).__mul=function(a,n) return Vector(a.x*n,a.y*n,a.z*n) end
local function near(l,p,r) local o={} for _,e in ipairs(l) do if (e-p):GetLength()<=r then o[#o+1]=e end end return o end
function GetEntitiesForTeamWithinRange(c,t,p,r) assert(c=='InfantryPortal') return near(t==1 and ips or {},p,r) end
function GetEntitiesWithMixinForTeamWithinRange(c,t,p,r) return near(con,p,r) end
function ientitylist() return function() end end Shared.GetEntitiesWithClassname=noop PointArray=function() return {} end
Shared.TraceRay=function() return {fraction=1} end Pathing={GetPathPoints=function(a,b,o) for i=#o,1,-1 do o[i]=nil end o[1]=b return true end}
local function base() return Vector(0,0,0) end local function floorAt(p) if p.x^2+p.z^2<SIZE^2 then return p end end
""" + part + " GOT=entrance(1) HIVE=entrance(2)")
    p = g.GOT; return p and (p.x, p.z), g.HIVE is not None
random.seed(4); least = 9
for _ in range(300):
    ips = [(r * math.cos(a), r * math.sin(a)) for r, a in ((random.uniform(4, 9.5), random.uniform(0, 6.28)) for _ in range(random.randint(1, 4)))]
    pad, hive = floor(11, ips); assert pad and hive; least = min(least, min(math.dist(pad, i) for i in ips))
assert least >= 5, least
ring = [(6 * math.cos(i * math.pi / 4), 6 * math.sin(i * math.pi / 4)) for i in range(8)]
pad, _ = floor(7, ring[:5]); assert pad and min(math.dist(pad, i) for i in ring[:5]) >= 3.6      # small base
pad, _ = floor(9, [], [(8.5, 0)]); assert pad and math.dist(pad, (8.5, 0)) > 2.4                  # another building where it would go first
pad, _ = floor(5.6, [(4.4 * math.cos(i * math.pi / 4), 4.4 * math.sin(i * math.pi / 4)) for i in range(8)]); assert pad                 # full of portals: still a pad
# 2. A portal bought later.
b = (root / "output/lua/siegex/BuildRoom.lua").read_text(encoding="utf-8"); i = b.index("local kPortalOffPad"); s = b[i:b.index("\nend", i) + 4]
lua = LuaRuntime(); lua.execute(T.PRE); lua.execute("function V2(x) return Vector(x,0,0) end getmetatable(Vector(0,0,0)).__index.GetLengthXZ=function(v) return math.sqrt(v.x^2+v.z^2) end rawset(kTechId,'InfantryPortal',7) SiegeXPractice={room={blue=Vector(0,0,0)}} " + s + """
assert(onPad(V2(3.5),1.1,7) and not onPad(V2(3.7),1.1,7) and onPad(V2(2.5),1.1,3) and not onPad(V2(2.7),1.1,3) and not onPad(V2(2.7),1.1))""")
# 3. Coming to life on the pad.
def world():
    lua = T.world(); lua.execute("""
took={} M.GetActiveWeapon=noop M.GetName=function() return "x" end M.GetClient=function(s) return s.client end HasMixin=function() return false end SiegeXLifetime.try=function(l,fn,...) if l=='enter practice' then took[#took+1]=true return true,true end return pcall(fn,...) end
P.sessions={} players={} P.full=noop c={GetIsVirtual=function() return false end,GetUserId=function() return 5 end} p=body('Marine',1,c,Vector(500,0,0)) for _=1,20 do step(.1) end took={} P.sessions={}
function run(n) for i=1,n*10 do step(.1) end return #took end""")
    return lua
w = world(); w.execute("P.sessions={} p.pos=Vector(520,0,0) step(.1) p.pos=Vector(500,0,0) assert(run(2)==0) assert(run(2)==1)")        # he walks on: as before
w = world(); w.execute("p.pos=Vector(520,0,0) step(.1) p.dead=true step(.1) p.dead=false p.pos=Vector(500,0,0) assert(run(8)==0,'spawned on it') p.pos=Vector(503,0,0) step(.1) p.pos=Vector(500,0,0) assert(run(4)==1)")
w = world(); w.execute("p.pos=Vector(520,0,0) step(.1) p.team=3 step(.1) p.team=1 p.pos=Vector(500,0,0) assert(run(8)==0,'joined on it')")
print("Pad and spawns: placed 5 m off portals (nearest of 300: %.1f m), small base, buildings, later portals, spawned and joined on the pad passed" % least)
