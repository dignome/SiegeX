"""Practice arena: the game's modular exosuits, both arms, free. Argument: the game's ns2/lua folder."""
import re, sys
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root = Path(__file__).resolve().parents[1] / "output/lua/siegex/precombat"; game = Path(sys.argv[1])
read = lambda p: p.read_text(encoding="utf-8-sig", errors="replace").replace("\r\n", "\n")
shared = read(game / "Shared.lua")
rules = shared[shared.index("function ModularExo_ConvertNetMessageToConfig"):shared.index("function ModularExo_GetConfigWeight")]
data = "\n".join(l for l in read(game / "Weapons/ModularExo_Data.lua").split("\n") if not l.startswith("Script.Load"))
server = read(root / "Server.lua")
lua = LuaRuntime(); lua.execute("""
function enum(l) local o={} for i,v in ipairs(l) do o[v]=i o[i]=v end return o end
setmetatable(_G,{__index=function(_,k) if type(k)=='string' and k:match('^k%u') then return 1 end end})
Claw,Minigun,Railgun,PlasmaLauncher={kMapName='c'},{kMapName='m'},{kMapName='r'},{kMapName='p'}
kMinigunTech,kRailgunTech='mt','rt' kMinigunCost,kRailgunCost=30,30 kTechId={None='none',DualMinigunTech='dual'}
Shared={GetTime=function() return now end} now=100
""")
lua.execute(data); lua.execute(rules)
lua.execute("""
GetTechTree=function() return {GetTechNode=function() return {GetResearched=function() return false end} end} end
GetGameInfoEntity=function() end
T=kExoModuleTypes
function suit(l,r,u) return {leftArmModuleType=l,rightArmModuleType=r,utilityModuleType=u or T.None,abilityModuleType=T.None} end
local ok,why=ModularExo_GetIsConfigValid(ModularExo_ConvertNetMessageToConfig(suit(T.Minigun,T.Minigun)),1)
assert(not ok)                                          -- as reported: refused, not researched
P={safe=function() return safe end} safe=true Exo={kMapName='exo'} s={team=1} near={PrototypeLab=true}
p={GetIsAlive=function() return true end,isa=function(o,c) return o.class==c end,class='Marine'}
function session() return s end function spawn() return 'spot' end function refill(e) filled=e end function nearby(_,k) return near[k] end
function avatar(_,name,pos,extra) made={name=name,extra=extra,GetArmorAmount=function(_,n) return 100*n end,SetMaxArmor=function(o,a) o.armor=a end} return made end
""" + re.search(r"^local function mayBuy\(.*?^end\b", server, re.M | re.S).group()
    + "\n" + re.search(r"^function P\.buyExo\(.*?^end\b", server, re.M | re.S).group() + """
for _,arms in ipairs({{T.Minigun,T.Minigun},{T.Railgun,T.Railgun},{T.PlasmaLauncher,T.PlasmaLauncher},{T.Claw,T.Minigun}}) do
 now=now+1 made=nil assert(P.buyExo(p,suit(arms[1],arms[2],T.Thrusters)))
 assert(made.name=='exo' and made.extra.leftArmModuleType==arms[1] and made.extra.rightArmModuleType==arms[2] and made.extra.utilityModuleType==T.Thrusters)
 assert(made.armor==300 and filled==made)
end
now=now+5 made=nil
assert(not P.buyExo(p,suit(T.Claw,T.Claw)) and not P.buyExo(p,suit(T.None,T.Minigun)) and not made)
near={Armory=true} assert(not P.buyExo(p,suit(T.Minigun,T.Minigun)))   -- on foot only at the lab
p.class='Exo' assert(P.buyExo(p,suit(T.Railgun,T.Minigun)))            -- a refit at the Armory, as in the game
safe=false assert(not P.buyExo(p,suit(T.Minigun,T.Minigun))) safe=true
now=now+5 local n=0 for i=1,50 do if P.buyExo(p,suit(T.Minigun,T.Minigun)) then n=n+1 end end assert(n==10)
s=nil assert(not P.buyExo(p,suit(T.Minigun,T.Minigun)))
""")
# The menu asks these two on the client.
client = read(root / "Client.lua")
part = client[client.index("local function practiceValue"):client.index('practiceValue("AlienBuy_IsAlienResearched"')]
lua.execute("inside=true function shopping() return inside end MarineBuy_IsResearched,MarineBuy_GetCosts,GetPrototypeCost,GetArmoryEffectiveCost=1,1,1,1 " + part + """
local dual=ModularExo_ConvertNetMessageToConfig(suit(T.Minigun,T.Minigun))
local ok,_,cost=ModularExo_GetIsConfigValid(dual) assert(ok and cost==0 and not ModularExo_GetConfigLockedTechId(dual))
inside=false ok,_,cost=ModularExo_GetIsConfigValid(dual) assert(ok and cost==60 and ModularExo_GetConfigLockedTechId(dual))
""")
shared_lua = read(root / "Shared.lua")
assert "P.buyExo(self,message)" in shared_lua
print("Practice arena exosuits: dual arms, modules, refit, limits and menu passed")
