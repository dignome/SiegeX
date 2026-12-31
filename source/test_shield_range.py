"""How far a Shield Generator reaches: shieldGeneratorRange, on the server and as the clients are told (ShieldGenerator.lua, Whip.lua)."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root = Path(__file__).resolve().parents[1] / "output/lua"
read = lambda name: (root / name).read_text(encoding="utf-8")
reach = read("siegex/defenses/ShieldGenerator.lua"); reach = reach[reach.index("-- How far a Shield Generator reaches"):]
def world(server=True, info=True):
    w = LuaRuntime(); w.execute("""V={} V.__index=V function Vector(x) return setmetatable({x=x},V) end V.__sub=function(a,b) return Vector(a.x-b.x) end function V:GetLength() return math.abs(self.x) end
    hooks={} now=0 map='sg_a' Event={Hook=function(n,f) hooks[n]=f end} Shared={GetTime=function() return now end,GetMapName=function() return map end,Message=error,GetEntitiesWithClassname=function() return gens end}
    function ientitylist(l) return ipairs(l) end up=true ShieldGenerator={GetIsShielding=function() return up end,GetOrigin=function() return Vector(0) end} gens={ShieldGenerator} kSiegeConfig={}""")
    if server: w.execute("Server={}")
    if info: w.execute("info={ShieldRange=0}")
    w.execute("function GetGameInfoEntity() return info end"); w.execute(reach)
    return w
s, c = world(), world(server=False)
def both(metres):           # the same answer on the server and, a second later, on a client
    s.execute("now=now+1.1 hooks.UpdateServer()"); c.globals().info.ShieldRange = s.eval("info.ShieldRange")
    for w in (s, c):
        assert abs(w.eval("SiegeShieldRange()") - metres) < 1e-9 and abs(w.eval("ShieldGenerator:GetVisualRadius()") - metres) < 1e-9
        assert w.eval(f"SiegeShieldCovers(Vector({metres - 0.01}))") and not w.eval(f"SiegeShieldCovers(Vector({metres + 0.01}))")
c.execute("assert(SiegeShieldRange()==12)"); world(server=False, info=False).execute("assert(SiegeShieldRange()==12)")      # nothing told yet
both(12)
s.execute("kSiegeConfig={shieldGeneratorRange=20,shieldRangeMaps={}}"); both(20)
s.execute("kSiegeConfig.shieldRangeMaps={sg_a=7.26}"); both(7.3)
s.execute("map='sg_b'"); both(20)
s.execute("up=false assert(not SiegeShieldCovers(Vector(1))) up=true now=0"); both(20)          # a new map starts its clock at 0
# A Whip walking in stops at the edge, wherever that is; walking out is free.
for metres in (12, 25):
    w = world(); w.execute("""kSiegeConfig.shieldGeneratorRange=%s Whip={UpdateOrders=function(self) if self.order then self.x=self.x+self.step end end,GetHasOrder=function(s) return s.order end,GetIsAlive=function() return true end,
        GetOrigin=function(s) return Vector(s.x) end,ClearOrders=function(s) s.order=false end}""" % metres); w.execute(read("siegex/defenses/Whip.lua"))
    w.execute("function walk(x,step) local w=setmetatable({x=x,step=step,order=true},{__index=Whip}) for i=1,200 do w:UpdateOrders(.1) end return w.x end")
    x = w.eval("walk(40,-.5)"); assert metres - 1.1 < x <= metres, x
    assert w.eval("walk(3,.5)") > 90
for name in ("siegex/defenses/ShieldGenerator.lua", "siegex/defenses/Whip.lua"): assert "range = 12" not in read(name)
assert 'ShieldRange = "float (0 to 40 by 0.1)"' in read("sg_GameInfo.lua")
print("Shield Generator range passed")
