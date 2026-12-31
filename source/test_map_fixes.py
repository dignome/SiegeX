"""MapFixes.lua on the entities of the published sg_bumrush. Argument: its sg_bumrush.level (optional, the
location and node are also written down here)."""
import struct, sys
from pathlib import Path
from lupa.luajit21 import LuaRuntime

root = Path(__file__).resolve().parents[1] / "output/lua/siegex"
siege = [("Siege", (-37.84, 0, -28.6), (11.2, 0, 69.3)), ("Siege", (-25.4, 0, -14.3), (40.6, 0, 8.6)),
         ("Siege", (-11.024454, -8.548050, .723876), (19.984978, 67.927238, 71.892204))]
node = (-17.88, -6.91, .3)
if len(sys.argv) > 1 and sys.argv[1].endswith(".level"):
    d = open(sys.argv[1], "rb").read(); siege = []; at = 4
    while at < len(d):
        kind, size = struct.unpack_from("<II", d, at); body = d[at + 8:at + 8 + size]; at += 8 + size
        for cls in (b"location", b"power_point"):
            tag = struct.pack("<I", len(cls)) + cls
            if kind != 1 or tag not in body[:64]: continue
            def vec(key):
                k = body.index(struct.pack("<I", len(key)) + key) + 4 + len(key) + 12
                return struct.unpack_from("<3f", body, k)
            p = vec(b"origin")
            if cls == b"power_point":
                if abs(p[0] + 17.9) < .2: node = p
                continue
            k = body.index(b"\x04\0\0\0name") + 8 + 12; n, = struct.unpack_from("<I", body, k)
            siege.append((body[k + 4:k + 4 + 2 * n].decode("utf-16-le"), p, vec(b"scale")))
lua = LuaRuntime()
lua.execute("""Server={} said={} function Vector(x,y,z) return {x=x,y=y,z=z} end map="sg_bumrush"
Shared={GetMapName=function() return map end,Message=function(m) said[#said+1]=m end} Event={Hook=function(_,f) hook=f end}""")
lua.execute((root / "MapFixes.lua").read_text())
load = lua.eval("function(name,a,b) local v={name=name,origin=Vector(unpack(a)),scale=Vector(unpack(b))} hook('location','',v) return v end")
def box(v): return [(getattr(v.origin, c) - s * .2395, getattr(v.origin, c) + s * .2395) for c, s in (("x", v.scale.x), ("z", v.scale.z))]
def run(): return [(n, box(load(n, lua.table(*p), lua.table(*s)))) for n, p, s in siege]
def holds(b): return b[0][0] <= node[0] <= b[0][1] and b[1][0] <= node[2] <= b[1][1]
lua.globals().map = "sg_other"; before = run()
assert not any(holds(b) for n, b in before) and len(lua.globals().said) == 0
lua.globals().map = "sg_bumrush"; after = run()
changed = [(a, b) for a, b in zip(before, after) if a != b]
assert len(changed) == 1 and len(lua.globals().said) == 1
(old, new), name = (changed[0][0][1], changed[0][1][1]), changed[0][1][0]
assert name == "Siege" and holds(new) and abs(new[0][0] + 18.6) < .001 and abs(new[0][1] - old[0][1]) < .001 and new[1] == old[1]
assert [n for n, b in after if holds(b)] == ["Siege"]
# A location the author has changed is left alone.
moved = load("Siege", lua.table(-12.4, -8.548, .724), lua.table(25.9, 67.927, 71.892)); assert moved.origin.x == -12.4
print(f"sg_bumrush: Siege now x {new[0][0]:.1f} to {new[0][1]:.1f}, the node is in it, {len(siege)} locations checked, nothing else changed")

# The client: the box its own hook has stored is replaced, the other rooms' boxes stay.
lua = LuaRuntime()
lua.execute("""Client={locationList={}} map="sg_bumrush" function Vector(x,y,z) return {x=x,y=y,z=z} end
Shared={GetMapName=function() return map end,Message=function() error("client log") end} Event={Hook=function(_,f) hook=f end}
local A={} A.__index=A A.__mul=function(a,s) return setmetatable({n=a.n*s},A) end
function inverse(o,x,y,z) return {TransformPoint=function(_,p) return Vector((p.x-o.x)/x,(p.y-o.y)/y,(p.z-o.z)/z) end} end
angles={GetCoords=function(_,o) return {xAxis=setmetatable({n=1},A),yAxis=setmetatable({n=1},A),zAxis=setmetatable({n=1},A),
 GetInverse=function(c) return inverse(o,c.xAxis.n,c.yAxis.n,c.zAxis.n) end} end}""")
lua.execute((root / "MapFixes.lua").read_text())
lua.execute("""local list={} Client.locationList.Siege=list
local function room(o,s) local v={name="Siege",origin=o,scale=s,angles=angles}
 list[#list+1]=inverse(o,s.x*.2395,s.y*.2395,s.z*.2395) local mine=list[#list] hook("location","",v) return mine end
local first=room(Vector(-25.4,-8.5,-14.3),Vector(40.6,68,8.6)) local second=room(Vector(-11.024454,-8.548050,.723876),Vector(19.984978,67.927238,71.892204))
assert(#list==2 and list[1]==first and list[2]~=second)
local lamp=Vector(-18.2,-5,.3) assert(math.abs(second:TransformPoint(lamp).x)>1 and math.abs(list[2]:TransformPoint(lamp).x)<1)""")
print("Client light box passed")
