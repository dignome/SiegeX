"""The jump pack's boost: jumpPackBoost of SiegeX.json, on the server and as the clients are told (JumpPack.lua)."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root = Path(__file__).resolve().parents[1] / "output/lua"
read = lambda name: (root / name).read_text(encoding="utf-8")
pack = read("siegex/JumpPack.lua")
def world(server=True, info=True):
    w = LuaRuntime(); w.execute("""V={} V.__index=V function Vector(x,y,z) return setmetatable({x=x,y=y,z=z},V) end function V:GetLengthXZ() return math.sqrt(self.x^2+self.z^2) end
    function V:GetLength() return math.sqrt(self.x^2+self.y^2+self.z^2) end function V:Normalize() local l=self:GetLength() self.x,self.y,self.z=self.x/l,self.y/l,self.z/l end
    hooks={} now=100 map='sg_a' Event={Hook=function(n,f) hooks[n]=f end} Shared={GetTime=function() return now end,GetMapName=function() return map end,Message=error,LinkClassToMap=function() end}
    Script={Load=function() end} function class(n) _G[n]={} return function() end end function PrecacheAsset(a) return a end function AddMixinNetworkVars() end sounds={}
    function StartSoundEffectOnEntity(s) sounds[#sounds+1]=s end Marine={HandleButtons=function() end,OnTakeDamage=function() end,OnDestroy=function() end} kSiegeConfig={}""")
    if server: w.execute("Server={}")
    if info: w.execute("info={JumpPackSpeed=0,JumpPackLift=0,JumpPackCount=0,JumpPackRecharge=0}")
    w.execute("function GetGameInfoEntity() return info end"); w.execute(pack)
    w.execute("""function marine() return setmetatable({siegeJumpPack=true,siegeJumpEnergy=1,siegeJumpEnergyAt=0,siegeJumpExhausted=false,isa=function() return false end,GetCrouching=function() return true end,
        GetViewCoords=function() return {zAxis=Vector(0,0,1)} end},{__index=Marine}) end
      function boost(m) m.timeOfCrouchChange=now local j=Vector(0,5,0) m:ModifyJump(nil,Vector(0,0,5),j) return j.y~=5 and j.z+5 or nil,j.y end
      function many(m) local n=0 while boost(m) do n=n+1 now=now+.6 end return n end""")
    return w
s, c = world(), world(server=False)
def both(speed, lift, count, recharge):
    s.execute("now=now+1.1 hooks.UpdateServer()")
    for name in ("Speed", "Lift", "Count", "Recharge"): c.globals().info["JumpPack" + name] = s.eval("info.JumpPack" + name)
    for w in (s, c):
        w.execute("now=now+1000 m=marine() a,b=boost(m)"); assert abs(w.eval("a") - speed) < 1e-9 and abs(w.eval("b") - lift) < 1e-9
        w.execute("m=marine()"); assert w.eval("many(m)") == count and w.eval("SiegeJumpPackExhausted(m)")          # emptied: nothing until it is full
        w.execute(f"now=m.siegeJumpEnergyAt+1.5+{recharge}-.05"); assert w.eval("(boost(m))") is None
        w.execute("now=now+.1"); assert w.eval("(boost(m))") is not None
both(13, 7, 3, 12)                                                                                                   # as before there was a setting
for w in (c, world(server=False, info=False)): w.execute("info=nil assert(SiegeJumpPackBoost('speed')==13 and SiegeJumpPackBoost('lift')==7 and SiegeJumpPackBoost('count')==3 and SiegeJumpPackBoost('recharge')==12)")
c = world(server=False)
s.execute("m=marine() boost(m) assert(math.abs(m.siegeJumpEnergy-.67)<1e-9) m.siegeJumpEnergy=.5 m.siegeJumpEnergyAt=now boost(m) assert(math.abs(m.siegeJumpEnergy-.17)<1e-9)")
s.execute("kSiegeConfig={jumpPackSpeed=16.04,jumpPackLift=9,jumpPackCount=5,jumpPackRecharge=4,jumpPackMaps={}}"); both(16, 9, 5, 4)
s.execute("kSiegeConfig.jumpPackMaps={sg_a={speed=8,count=1}}"); both(8, 9, 1, 4)
s.execute("map='sg_b'"); both(16, 9, 5, 4)
for n in range(1, 11):                                          # the energy travels in steps of 0.001
    s.execute(f"kSiegeConfig.jumpPackCount={n} now=now+100 m=marine() n=0 while boost(m) do n=n+1 m.siegeJumpEnergy=math.floor(m.siegeJumpEnergy*1000+.5)/1000 now=now+.6 end"); assert s.eval("n") == n
assert 'siegeJumpEnergy = "float (0 to 1 by 0.001)"' in read("siegex/Player.lua")
for field in ("Speed", "Lift", "Count", "Recharge"): assert "JumpPack%s = " % field in read("sg_GameInfo.lua")
print("Jump pack boost passed")
