"""The marines' starting Shield Generators: Start.lua with the places of sg_Config.lua and SiegeX.json. Argument: the game's core/lua folder."""
import json, sys
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root = Path(__file__).resolve().parents[1] / "output/lua"; read = lambda p: Path(p).read_text(encoding="utf-8-sig")
def world(name, data=None, blocked="false", players=""):
    lua = LuaRuntime(unpack_returned_tuples=True); g = lua.globals(); g.map = name; g.file = json.dumps(data or {})
    g.src = lua.table_from({"lua/dkjson.lua": read(Path(sys.argv[1]) / "dkjson.lua"), "lua/siegex/ServerConfig.lua": read(root / "siegex/ServerConfig.lua")})
    lua.execute("""V={} V.__index=V function Vector(x,y,z) if type(x)=='table' then return Vector(x.x,x.y,x.z) end return setmetatable({x=x,y=y,z=z},V) end V.__tostring=function(a) return string.format('%.2f %.2f %.2f',a.x,a.y,a.z) end
V.__add=function(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end V.__sub=function(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end V.__mul=function(a,n) return Vector(a.x*n,a.y*n,a.z*n) end function V:GetLength() return math.sqrt(self.x^2+self.y^2+self.z^2) end
Server={} now=0 log={} floor=-3.26 made={} CollisionRep={} PhysicsMask={} EntityFilterOne=function() end EntityFilterAll=function() end
function taken(p) for _,m in ipairs(things or {}) do if (m-p):GetLength()<1.7 then return true end end return false end
Shared={GetMapName=function() return map end,GetTime=function() return now end,Message=function(m) log[#log+1]=m end,
 TraceRay=function(a,b) if a.y<=floor or b.y>=floor then return {fraction=1,endPoint=b} end return {fraction=.5,endPoint=Vector(a.x,floor,a.z),normal={y=1},entity=nil} end}
function GetFileExists() return true end io={open=function() return {read=function() return file end} end,close=function() end} Script={Load=function(f) if src[f] then local r=assert(loadstring(src[f],f))() if f=='lua/dkjson.lua' then json=json or r end end end}
function ValidateSpawnPoint(p) if taken(Vector(p.x,floor,p.z)) then return end return Vector(p.x,floor+.9,p.z) end Pathing={GetIsFlagSet=function(p,_,f) return f==1 end,PolyFlag_Walk=1,PolyFlag_NoBuild=2} function GetIsPointOnInfestation() return false end
ShieldGenerator={kMapName='g'} function CreateEntity(_,p) local g={GetOrigin=function() return p end,GetIsAlive=function() return true end,SetConstructionComplete=function(s) s.done=true end} made[#made+1]=g return g end
function GetEntitiesForTeam(c) return c=='ShieldGenerator' and made or {station} end function GetEntitiesWithinRange(c,p,r) local l={} for _,m in ipairs(c=='Player' and people or {}) do if (m-p):GetLength()<=r then l[#l+1]=m end end return l end
function GetEntitiesWithMixinForTeamWithinRange(_,_,p,r) local l={} for _,m in ipairs(things or {}) do if (m-p):GetLength()<=r then l[#l+1]=m end end return l end
point={GetOrigin=function() return Vector(-46,-3.26,-58.3) end,GetAttached=function() return station end} station={isa=function() return true end,GetTeamNumber=function() return 1 end,GetIsAlive=function() return true end,GetIsBuilt=function() return true end,GetAttached=function() return point end}
team={GetTeamNumber=function() return 1 end,startTechPoint=point} rules={GetTeam1=function() return team end} function run(s) for i=1,s do now=now+1 SiegeXStartDefenses(rules) end end""")
    lua.execute(read(root / "sg_Config.lua")); lua.execute(read(root / "siegex/defenses/Start.lua"))
    return lua, lambda: [(round(m.GetOrigin(m).x, 1), round(m.GetOrigin(m).z, 1)) for m in g.made.values() if m.done], lambda: "\n".join(map(str, g.log.values()))
two = [(-65.4, -54.0), (-41.2, -64.5)]
# sg_bumrush: both at once, at any start, and that is all of them. Each marine tech point is covered (12 m).
lua, at, log = world("sg_bumrush"); lua.execute("run(20) assert(rules.sxDefenseDone)"); assert at() == two, (at(), log())
assert all(min(((x - a) ** 2 + (z - b) ** 2) ** .5 for a, b in two) < 9 for x, z in ((-59.8, -56.9), (-46, -58.3), (-44.3, -70.7)))
# Another map without places: one, beside the station.
lua, at, log = world("sg_other"); lua.execute("run(20)"); assert len(at()) == 1 and 3 < ((at()[0][0] + 46) ** 2 + (at()[0][1] + 58.3) ** 2) ** .5 < 8, at()
# From the file: instead of the built-in ones, one alone, none, and switched off for all maps.
E = lambda v, **k: {"maps": {"sg_bumrush": {"shieldGenerators": v}}, **k}
for v, want in (([[1, -3, 2], [30, -2.5, 2], [60, -3, 2]], [(1, 2), (30, 2), (60, 2)]), ([5, -3, 6], [(5, 6)]), ([], [])):
    lua, at, log = world("sg_bumrush", E(v)); lua.execute("run(20) assert(rules.sxDefenseDone)"); assert at() == want and "Could not" not in log(), (v, at(), log())
lua, at, log = world("sg_bumrush", E([[1, -3, 2]], startingShieldGenerator=False)); lua.execute("run(20)"); assert at() == []
for bad in ("x", [[1, 2]], [[1, 2, "a"]], [[0, 0, i] for i in range(7)]):
    lua, at, log = world("sg_bumrush", E(bad)); lua.execute("run(20)"); assert "shieldGenerators must be a list of up to 6 points" in log() and at() == two, (bad, log())
# Something in the way: a little aside, the other one where it belongs. A player: waits for him. No floor: said, the other one stands.
lua, at, log = world("sg_bumrush"); lua.execute("things={Vector(-65.4,-3.26,-54)} run(20)"); s = at(); assert len(s) == 2 and s[0] == two[1] and 1.5 < ((s[1][0] + 65.4) ** 2 + (s[1][1] + 54) ** 2) ** .5 < 4.1, s
lua, at, log = world("sg_bumrush"); lua.execute("people={Vector(-65.4,-3.26,-54)} run(2) people=nil run(3)"); assert sorted(at()) == sorted(two)
lua, at, log = world("sg_bumrush", E([[1, -3, 2], [30, 50, 2]])); lua.execute("run(20) assert(rules.sxDefenseDone)"); assert at() == [(1, 2)] and "Could not place starting Shield Generator 2 at 30.0 50.0 2.0" in log(), log()
print("Shield Generator places: built in, file, none, off, bad values, crowded, player, no floor passed")
