"""ns2siege_breakabledoor: health and armorHealth, and how long one Onos needs (TEH's Gore: 180 a hit)."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime

ROOT = Path(__file__).resolve().parents[1] / "output"
MODS = [p for p in (ROOT, ROOT.parents[1] / "siegexplusplus/output") if p.exists()]
INTERVAL = 1.13333 / 1.35            # smash clip / Onos:ModifyAttackSpeed

def door(path, health, armor):
    lua = LuaRuntime()
    lua.execute("""
    Script={Load=function()end} Server={} Client=nil said={}
    Shared={Message=function(s) said[#said+1]=s end,GetTime=function()return 0 end,LinkClassToMap=function()end}
    function PrecacheAsset(p) return p end function AddMixinNetworkVars()end function InitMixin()end
    function HasMixin()return true end function ToString()return'' end function Vector(x,y,z)return{GetLength=function()return 1 end}end
    function Clamp(v,a,b)return math.max(a,math.min(b,v))end
    PhysicsType={} PhysicsGroup={} kTeam1Index=1 kTeam2Index=2 kRealTimeUpdateRate=0 kMinimapBlipType={}
    Door={kState={Open=1,Welded=2},kStateSound={}} LiveMixin={kMaxHealth=8191,kMaxArmor=2045}
    kSiegeConfig={}
    ScriptActor={OnInitialized=function()end,OnCreate=function()end,Reset=function()end,OnUpdate=function()end}
    function class(n) local c={} _G[n]=c return function(b) setmetatable(c,{__index=b}) end end
    """)
    lua.execute((path / "lua/sg_Config.lua").read_text())
    lua.execute((path / "lua/sg_BreakableDoor.lua").read_text())
    return lua.eval("""function(h,a)
        local C=SiegeBreakableDoor
        for _,n in ipairs({'SetModel','SetPhysicsType','SetPhysicsGroup','SetTeamNumber','AddTimedCallback','SetSignalRange','RegisterSignalListener','SyncDoorObstacle'}) do C[n]=function()end end
        function C:GetOrigin()end function C:GetMaxHealth()return self.maxHealth end function C:GetHealth()return self.health end
        function C:SetMaxHealth(v)assert(v<=8191)self.maxHealth=v end function C:SetHealth(v)self.health=v end
        function C:SetMaxArmor(v)assert(v<=2045)self.maxArmor=v end function C:SetArmor(v)self.armor=v end
        local d=setmetatable({health=h,armorHealth=a,armor=0},{__index=C}) d:OnInitialized()
        function d.hit(damage,fraction)            -- end of TEH's GetDamageByType
            fraction=d:GetArmorUseFractionOverride(0,fraction or .7) local per=d:GetHealthPerArmorOverride(0,2)
            local blocked=math.min(per*d.armor,fraction*damage)
            d.armor=d.armor-blocked/per d.health=math.max(0,d.health-(damage-blocked)) return d.health
        end
        return d end""")(health, armor), lua

def hits(d, damage, fraction=.7):
    n = 1
    while d.hit(damage, fraction) > 0: n += 1
    return n

def seconds(n):
    """Energy 100, 10 a hit, back at 10 a second."""
    t, e = 0.0, 100.0
    for _ in range(n):
        wait = max(0, (10 - e) / 10); t += wait; e = min(100, e + wait * 10) - 10
        t += INTERVAL; e = min(100, e + INTERVAL * 10)
    return t

for path in MODS:
    plain, _ = door(path, 150, None)
    assert plain.maxArmor == 0 and plain.armorPointWorth is None and hits(plain, 180) == 1
    small, _ = door(path, 4320, None)
    n = hits(small, 180); assert n == 24 and 19 < seconds(n) < 21 and small.GetIsBotTarget(small)
    for damage, fraction in ((180, .7), (217.8, .91)):
        garage, _ = door(path, 5000, 29000)
        assert not garage.GetIsBotTarget(garage)
        n = hits(garage, damage, fraction); print(path.parent.name, damage, n, round(seconds(n), 1), "s, two:", round(seconds(n / 2 if 0 else (n + 1) // 2), 1), "s")
        if damage == 180: assert 175 < seconds(n) < 185
print("breakable door ok")
