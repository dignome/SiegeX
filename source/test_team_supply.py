"""Supply limits from SiegeX.json: TeamSupply.lua with TEH's own team and base code, the range of TEH's TeamInfo with the game's
ModLoader, the file and !sxset. Arguments: the game's core/lua folder, TEH's mod folder."""
import json, re, sys
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root = Path(__file__).resolve().parents[1] / "output/lua"; core, teh = Path(sys.argv[1]), Path(sys.argv[2]) / "lua/CNBalance"
read = lambda p: Path(p).read_text(encoding="utf-8-sig").replace("\r\n", "\n")
F = "config://siegex/SiegeX.json"
def world(data, name="sg_atcs", with_teh=True):
    lua = LuaRuntime(unpack_returned_tuples=True); g = lua.globals()
    g.src = lua.table_from({"lua/dkjson.lua": read(core / "dkjson.lua"), **{"lua/siegex/%s.lua" % n: read(root / f"siegex/{n}.lua") for n in ("ServerConfig", "AdminSpawn", "AdminSet")}}); g.map = name
    lua.execute("""Server={} files={} log={} Shared={GetMapName=function() return map end,Message=function(m) log[#log+1]=m end,GetTime=function() return 0 end}
function GetFileExists(p) return files[p]~=nil end io={open=function(p,m) return {read=function() return files[p] end,write=function(_,t) files[p]=t end} end,close=function() end}
Script={Load=function(f) if src[f] then local r=assert(loadstring(src[f],f))() if f=="lua/dkjson.lua" then json=json or r end end end}
function PROFILE() end function CreateMixin(m) return m or {} end function Clamp(v,a,b) return math.max(a,math.min(b,v)) end function GetGamerules() end
PlayingTeam={Initialize=function(s,_,n) s.number=n s.supplyUsed=0 end,OnInitialized=function() end,GetTeamNumber=function(s) return s.number end}""")
    g.files[F] = json.dumps(data); lua.execute(read(root / "sg_Config.lua"))
    if with_teh:
        lua.execute("kStartSupply=120 kSupplyEachTechPoint=40"); lua.execute(read(root / "sg_BalanceMisc.lua"))
        t = read(teh / "PlayingTeam.lua"); lua.execute(t[:t.index("local function UpdatePlayerChanges")]); lua.execute(read(teh / "Mixin/SupplyProviderMixin.lua"))
    lua.execute("""function class(b) local c={} for k,v in pairs(b) do c[k]=v end c.__index=c return c end MarineTeam,AlienTeam=class(PlayingTeam),class(PlayingTeam)
teams={setmetatable({},MarineTeam),setmetatable({},AlienTeam)} for n,t in ipairs(teams) do t:Initialize('x',n) t:OnInitialized() end
function base(n) local b=setmetatable({GetTeam=function() return teams[n] end},{__index=SupplyProviderMixin}) b:OnConstructionComplete() return b end""")
    lua.execute(read(root / "siegex/TeamSupply.lua")); lua.execute("SiegeXTeamSupply.apply()")
    return lua, g, lambda: (lua.eval("teams[1]:GetMaxSupply()"), lua.eval("teams[2]:GetMaxSupply()")), lambda: "\n".join(g.log.values())
# Nothing set: as before, and not a word.
lua, g, have, log = world({}); assert have() == (260, 200); lua.execute("a=base(1) b=base(2) c=base(2)"); assert have() == (300, 280) and log() == "", log()
# Each team by itself, bases come and go; a base finished before the change takes away what it gives now.
lua, g, have, log = world({"supply": {"marines": {"start": 300, "perBase": 25}, "aliens": {"perBase": 0}}}); lua.execute("a=base(1) d=base(1) b=base(2)")
assert have() == (350, 200) and "marines 300 and 25 for each base, aliens 200 and 0" in log(), log()
lua.execute("a:OnKill() a:OnDestroy()"); assert have() == (325, 200)
g.files[F] = json.dumps({"supply": {"marines": {"perBase": 100}}}); g.SiegeXServerConfig.reload(); assert have() == (325, 200) and "From the next round: supply.aliens.perBase, supply.marines.perBase, supply.marines.start" in log(), log()
g.SiegeXServerConfig.nextRound = None; lua.execute("for k,v in pairs((SiegeXServerConfig.latest())) do kSiegeConfig[k]=v end SiegeXTeamSupply.apply()"); assert have() == (360, 240)
lua.execute("d:OnKill()"); assert have() == (260, 240); lua.execute("teams[1].supplyUsed=290"); assert lua.eval("teams[1]:GetSupplyUsed()") == 260
# A map's own entry goes first, name by name; no more than 3000.
cfg = {"supply": {"marines": {"start": 100}, "aliens": {"start": 150}}, "maps": {"sg_atcs": {"supply": {"marines": {"start": 260}, "aliens": {"perBase": 500}}}}}
assert world(cfg)[2]() == (260, 150) and world(cfg, "sg_other")[2]() == (100, 150)
lua, g, have, log = world({"supply": {"aliens": {"start": 2000, "perBase": 500}}}); lua.execute("for i=1,4 do base(2) end"); assert have() == (260, 3000)
# Bad values are named and left out.
lua, g, have, log = world({"supply": {"marines": 300, "aliens": {"start": -1, "perBase": 2.5, "most": 3}, "start": 5}, "maps": {"sg_atcs": {"supply": {"marines": {"start": "x"}}}}})
assert have() == (260, 200) and all(t in log() for t in ("supply.marines needs { }", "supply.aliens.start must be a whole number from 0 to 2000", "supply.aliens.perBase must", 'unknown name "supply.aliens.most"', 'unknown name "supply.start"', "sg_atcs: supply.marines.start must")), log()
# !sxset, for all maps and this one, and back.
lua, g, have, log = world({"bots": {"arcs": 5}}); say = lambda w: " ".join(g.SiegeXServerConfig.set(w).values()); data = lambda: json.loads(g.files[F])
assert "supply.marines.start is 260" in say("supply.marines.start") and "marines.start 260" in say("supply")
assert "set to 300, was 260" in say("supply.marines.start 300") and data() == {"bots": {"arcs": 5}, "supply": {"marines": {"start": 300}}}, data()
say("map.supply.aliens.perBase 60"); assert data()["maps"] == {"sg_atcs": {"supply": {"aliens": {"perBase": 60}}}} and "supply.aliens.perBase 60" in say("map")
assert "from 0 to 2000" in say("supply.marines.start 5000"); say("supply.marines.perBase 10"); say("supply.marines.start default"); assert data()["supply"] == {"marines": {"perBase": 10}}
say("supply.marines.perBase default"); say("map supply.aliens.perBase default"); assert "supply" not in data() and "sg_atcs" not in data().get("maps", {}), data()
# Without TEH: nothing touched, said once when something is set.
lua, g, have, log = world({}, with_teh=False); assert log() == ""
lua, g, have, log = world({"supply": {"marines": {"start": 300}}}, with_teh=False); assert "needs TEH" in log()
# The numbers players are told: the range of TEH's TeamInfo, loaded through the game's own ModLoader with SiegeX's hooks.
hooks = re.findall(r'^(?:ModLoader\.SetupFileHook|Post)\("lua/TeamInfo\.lua", "([^"]+)"', read(root / "sg_Filehook.lua"), re.M); assert len(hooks) == 2
fields = re.findall(r'^\s*(supplyUsed|maxSupply) = (.*),$', read(teh / "TeamInfo.lua"), re.M); assert len(fields) == 2
for teh_there in (True, False):
    lua = LuaRuntime(); g = lua.globals(); g.src = lua.table_from({**{h: read(root / h[4:]) for h in hooks}, "teh": ("ranges={%s}" % ",".join("%s=%s" % f for f in fields)) if teh_there else "ranges={}"})
    if teh_there: lua.execute("kStartSupply=200 kSupplyEachTechPoint=40")
    lua.execute("ran={} Script={Load=function(f) ran[#ran+1]=f if src[f] then assert(loadstring(src[f]))() end end} function GetFileExists() return true end Shared={Message=function() end} Log=function() end ModLoader=nil")
    m = read(core / "ModLoader.lua"); lua.execute(m[:m.index("--Load the entry files now")])
    lua.execute("""for _,h in ipairs({{"%s","pre"},{"teh","replace"},{"%s","post"}}) do ModLoader.SetupFileHook("lua/TeamInfo.lua",h[1],h[2]) end Script.Load("lua/TeamInfo.lua")""" % tuple(hooks))
    if teh_there: assert g.ranges.maxSupply == g.ranges.supplyUsed == "integer (0 to 3000)" and g.kStartSupply == 200 and g.SiegeXSupplyStart is None, g.ranges.maxSupply
    else: assert g.kStartSupply is None
print("Team supply: defaults, each team, bases, maps, bad values, commands, without TEH, range passed")
