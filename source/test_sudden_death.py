"""Sudden death drops, build health, and the arena portal without a Hive. Argument: the TEH pack's folder."""
import re, sys
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root = Path(__file__).resolve().parents[1] / "output/lua"; T = Path(sys.argv[1]) / "lua"
read = lambda p: (root / p).read_text(encoding="utf-8")
teh = lambda p: (T / p).read_text(encoding="utf-8-sig")
hives = ["CragHive", "ShadeHive", "ShiftHive"]
for n in hives: assert "class '%sAbility'" % n in teh("CNBalance/Weapons/Alien/Gorge/AttachStructure/%sAbility.lua" % n)
assert "{ techId = kTechId.CommandStation" in teh("Combat/CEStructureAbilities.lua") and "CombatBuilder.kSupportedStructures = {}" in teh("Combat/CombatBuilder.lua")
drop = teh("CNBalance/Weapons/Alien/Gorge/DropTeamStructureAbility.lua")
egg = drop[drop.index("function EggAbility:IsAllowed"):]; egg = egg[:egg.index("\nend") + 4]
def run():
    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.execute("""Script={Load=function() end} Server={} said={} Shared={Message=function(m) said[#said+1]=m end} kSiegeConfig={commandStructureRules=true,suddenDeathNoRepair=true}
    sudden=false function SiegeGetSuddenDeath() return sudden end function GetSiegeSuddenDeathActive() return sudden end
    kTechId=setmetatable({},{__index=function(_,k) return k end})
    function ability(id) return {IsAllowed=function(self,p) assert(self and p=="player") return true end,GetDropStructureId=function() return id end} end
    CombatBuilder={kSupportedStructures={ability("SentryBattery"),ability("CommandStation"),{ceIsCreditsExchange=true,IsAllowed=function() return true end}}}""")
    for n in hives + ["Egg", "Whip"]: lua.execute("%sAbility=ability('%s')" % (n, n))
    lua.execute(egg)
    lua.execute(read("siegex/SuddenDeathDrops.lua")); assert " 4 Hive" in lua.globals().said[1]
    ok = lambda n: lua.eval("%sAbility:IsAllowed('player')" % n)
    cs = lambda i: lua.eval("CombatBuilder.kSupportedStructures[%d]:IsAllowed('player')" % i)
    assert all(map(ok, hives + ["Egg"])) and cs(2)
    lua.execute("sudden=true")
    assert not any(map(ok, hives)) and ok("Whip") and cs(1) and not cs(2) and not ok("Egg")      # TEH's own rule
    return lua
lua = run()
# A structure begun before sudden death gains health while it is built, a finished one does not heal.
lua.execute("CommandStructure={}"); lua.execute(read("sg_CommandStructure.lua"))
heal = lambda built: lua.eval("CommandStructure.GetCanBeHealedOverride({GetIsBuilt=function() return %s end,GetIsAlive=function() return true end})" % built)
assert heal("false") and not heal("true"); lua.execute("sudden=false"); assert heal("true")
# The arena portal: the Hive's tech point, else the team's starting tech point.
s = read("siegex/precombat/Server.lua").replace("\r\n", "\n"); fn = s[s.index("local function base("):s.index("local function entrance(")]
lua.execute("""function at(p) return {GetOrigin=function() return p end,GetIsAlive=function() return true end} end
units={} function GetEntitiesForTeam(c,t) return units[c] or {} end
start={GetInitialTechPoint=function() return at("start") end} function GetGamerules() return {GetTeam1=function() end,GetTeam2=function() return start end} end
""" + fn + " base_=base")
assert lua.eval("base_(2)") == "start" and lua.eval("base_(1)") is None
lua.execute("h=at('hive') h.GetAttached=function() return at('tech') end units.Hive={h}"); assert lua.eval("base_(2)") == "tech"
print("Sudden death drops, build health and the arena portal without a Hive passed")
