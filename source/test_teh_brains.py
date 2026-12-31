"""TEH integration: commander brain hooks, burning under water, factory sharing.

Optional arguments: TEH mod directory, stock ns2/lua directory, core/lua directory."""
import re, sys
from pathlib import Path
from lupa.luajit21 import LuaRuntime

steam = "G:/SteamLibrary/steamapps/"
s = Path(__file__).resolve().parents[1] / "output/lua"
t = Path(sys.argv[1] if len(sys.argv) > 1 else steam + "workshop/content/4920/3829798851") / "lua"
stock = Path(sys.argv[2] if len(sys.argv) > 2 else steam + "common/Natural Selection 2/ns2/lua")
core = Path(sys.argv[3] if len(sys.argv) > 3 else steam + "common/Natural Selection 2/core/lua")

def text(p): return p.read_bytes().decode("latin1").replace("\xef\xbb\xbf", "")

def hooks(roots):
    """Run the game's ModLoader with the real entry and hook files."""
    vm = LuaRuntime(encoding="latin1", unpack_returned_tuples=True)
    find = lambda n: next((r.parent / n for r in roots if (r.parent / n).is_file()), None)
    def load(n, *_):
        p = find(n)
        if p and ("/entry/" in n or "filehook" in n.lower() or n.endswith(("Packs.lua", "MapHooks.lua", "ShineHooks.lua", "CommandAudit.lua"))):
            vm.execute(text(p))
    def match(_, __, out):
        for n in sorted({p.name for r in roots for p in (r / "entry").glob("*.entry")}): out[len(out) + 1] = "lua/entry/" + n
    vm.execute("""Script={} Shared={Message=function() end,GetMapName=function() return "" end} Event={Hook=function() end}
Print=function() end Server={} decoda_name="Server"
function StringSplit(s,d) local r={} for x in (s..d):gmatch("(.-)"..d) do r[#r+1]=x end return r end
function StringTrim(s) return (s:gsub("^%s+",""):gsub("%s+$","")) end""")
    g = vm.globals()
    g.Script.Load, g.Shared.GetMatchingFileNames, g.GetFileExists = load, match, lambda n: find(n) is not None
    vm.execute(text(core / "ModLoader.lua").replace('Script.Load("lua/Utility.lua")', ""))
    return g.ModLoader

for roots in ([s, t, stock, core], [s, stock, core]):
    loader = hooks(roots)
    for team in ("Marine", "Alien"):
        assert loader.GetFileHooks("lua/bots/" + team + "CommanderBrain_Data.lua", "replace") is None
if hooks([s, t, stock, core]).GetFileHooks("lua/bots/MarineBrain_Data.lua", "replace") != "lua/ENFixes/MarineBrain_Data.lua":
    raise AssertionError("TEH marine field brain must keep its replacement")
print("Commander brain hooks passed")

for source in (stock / "FireMixin.lua", t / "CNBalance/Mixin/FireMixin.lua"):
    vm = LuaRuntime(encoding="latin1")
    vm.execute("Server={} FireMixin={} calls={} SiegeXWater={active=function() return true end,surface=function() return 5 end}")
    for name in set(re.findall(r"^function FireMixin:(\w+)", text(source), re.M)):
        vm.execute("FireMixin.%s=function() calls[#calls+1]='%s' return true end" % (name, name))
    vm.execute((s / "siegex/water/Fire.lua").read_text())
    vm.execute("""local p=setmetatable({GetIsOnFire=function() return true end,isa=function(_,c) return c=="Player" end,
GetEyePos=function() return 1 end},{__index=FireMixin})
assert(p:UpdateFireState()==false and #calls==1 and (calls[1]=="Extinguish" or calls[1]=="PutOutFire"))""")
print("Burning under water passed")

fixture = (Path(__file__).parent / "test_commander_phases.py").read_text().split('lua.execute("""', 1)[1].split('"""', 1)[0]
vm = LuaRuntime()
vm.execute((s / "sg_Config.lua").read_text()); vm.execute(fixture)
vm.execute((s / "siegex/MarineBots.lua").read_text())
vm.execute("""
map="sg_test" funds=100
local f=new("RoboticsFactory",10) f.GetIsResearching=no f.deployed=true f.GetTechAllowed=com.GetTechAllowed
f.GetResearchingId=function() return job or "None" end
step(2) assert(purchase=="MAC")
job="ARC" step(10) assert(purchase~="MAC")
assert(not brain:ExecuteTechId(com,"UpgradeRoboticsFactory",gate.pos,f))
assert(brain:ExecuteTechId(com,"Cancel",gate.pos,f))
job=nil assert(brain:ExecuteTechId(com,"UpgradeRoboticsFactory",gate.pos,f))
""")
print("Shared factory passed")
