"""SiegeX.json: ServerConfig.lua with the game's own dkjson.lua. Argument: the game's core/lua folder."""
import json, re, sys
from pathlib import Path
from lupa.luajit21 import LuaRuntime

root = Path(__file__).resolve().parents[1] / "output/lua"
read = lambda p: (root / p).read_text(encoding="utf-8")
dk = (Path(sys.argv[1]) / "dkjson.lua").read_text(encoding="utf-8")
shipped = (root.parent / "SiegeX.default.json").read_text(encoding="utf-8")
def server(data=None, raw=None, name="my_map", floor=0, default=shipped):
    lua = LuaRuntime(unpack_returned_tuples=True); g = lua.globals()
    g.name, g.file, g.floor = name, raw if raw is not None else data if data is None else json.dumps(data), floor
    g.default = default
    g.dk, g.sc = dk, read("siegex/ServerConfig.lua")
    lua.execute("""Server={} said={} Shared={GetMapName=function() return name end,Message=function(m) said[#said+1]=m end,GetTime=function() return 0 end,
      TraceRay=function(a,b) if floor<a.y and floor>b.y then return {fraction=(a.y-floor)/(a.y-b.y),endPoint=Vector(a.x,floor,a.z)} end return {fraction=1,endPoint=b} end}
    V={__sub=function(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end} V.__index=V function Vector(x,y,z) return setmetatable({x=x,y=y,z=z},V) end
    CollisionRep={} PhysicsMask={}
    function GetFileExists(p) if p=="SiegeX.default.json" then return default~=nil end return file~=nil end writes=0
    io={open=function(p,m) if p=="SiegeX.default.json" then assert(m=="r") return {read=function() return default end} end
      assert(p=="config://siegex/SiegeX.json") if m=="w+" then assert(file==nil) writes=writes+1 end return {read=function() return file end,write=function(_,t) file=t end} end,close=function() end}
    Script={Load=function(f) if f=="lua/dkjson.lua" then assert(loadstring(dk))() elseif f=="lua/siegex/ServerConfig.lua" then assert(loadstring(sc))() end end}""")
    lua.execute(read("sg_Config.lua"))
    return g.kSiegeConfig, lambda: "\n".join(g.said.values()), g
default, _, _ = server({})
keys = ["announcer", "gorgeGroup", "preCombatEnabled", "preCombatShare", "preCombatMin", "preCombatMax", "preCombatAFK", "preCombatProtection", "preCombatRespawn", "preCombatEndBefore", "preCombatMedSeconds", "preCombatDummy", "startShieldGenerator", "relevancyDistance", "startingUseMap", "startingTeamOverride", "startingPlayerOverride", "startingFree", "playerIncome", "playerIncomePerTower", "devourDamage", "devourSelfDamage", "devourAxe", "devourAxeChance", "commanderReturn", "commanderReturnSeconds",
        "botArcSiegeCount", "botMarineFrontSentries", "botMarineFrontPortals", "botMarineFrontLab", "botMarineGuardShare", "botAlienOpening", "botAlienBuilders", "botOnosHealth", "botAlienHiveDefenders", "botAlienAttackLead", "botAlienFlank", "botAlienFlankAfter", "botLerkBiteAim", "botLerkSpikeAim", "botLerkFightHeight", "botLerkShotgunRange", "botDebug", "botMarineLog"]
vals = lambda c: [c[k] for k in keys]
base = vals(default)
# The first start copies the default file and uses it: only the geeksiege cloak. Its example is accepted whole and holds the defaults.
c, log, g = server(); made = json.loads(g.file)
assert vals(c) == base and g.file == shipped and g.writes == 1 and "created" in log() and "gnored" not in log()
cloak = {"at": [161.97, 3.35, 190.31], "respawn": 60}; assert made["maps"] == {"sg_geeksiege_v332": {"ninjaCloaks": [cloak]}, "sg_descent": {"phaseGates": [[154.57, -0.48, -29.39]]}, "sg_supersiege9001": {"phaseGates": [[-29.82, -36.78, -31.73]]}, "sg_undermine": {"phaseGates": [[-221.1, 13.41, -32.6]]}}
own = lambda c: c.serverPickups and c.serverPickups["sg_geeksiege_v332"]
assert len(own(c)) == 1 and [own(c)[1].at[i] for i in (1, 2, 3)] == cloak["at"] and own(c)[1].delay == 60
# A file that is there is never written, whatever is in it and whatever a new version of the mod brings as its default.
for old in ('{ "devourDamage": 31 }', "{}", "", "not json", '{ "maps": { "sg_geeksiege_v332": {} } }'):
    for new in (shipped, shipped.replace("60", "90"), None):
        c, log, g = server(raw=old, default=new); assert g.file == old and g.writes == 0 and own(c) is None, (old, log())
        g.SiegeXServerConfig.reload(); g.SiegeXServerConfig.mapReady(); assert g.file == old and g.writes == 0
c, log, g = server(default=None); assert vals(c) == base and g.file is None and "is missing from the mod" in log()
c, log, g = server(raw=shipped); assert vals(c) == base and log() == "", log()
example = made["example"]; c, log, g = server(example)
assert "gnored" not in log() and len(json.loads(json.dumps(example))["maps"]) == 3, log()
given = ("relevancyDistance", "startingFree", "preCombatShare", "startingTeamOverride", "startingPlayerOverride")
assert [v for k, v in zip(keys, vals(c)) if k not in given] == [v for k, v in zip(keys, base) if k not in given]
assert (c.startingTeamOverride, c.startingPlayerOverride) == (default.startingTeamRes, default.startingPlayerRes) == (600, 100) and base[keys.index("startingTeamOverride")] is False
assert all(n in read("siegex/ServerConfig.lua") for n in example)
lua = LuaRuntime(); lua.globals().sc = read("siegex/ServerConfig.lua")          # the folder cannot be made
lua.execute("""Server={} json={decode=function() return {} end} kSiegeConfig={botDebug=0,preCombatMin=1,preCombatMax=2} GetFileExists=function(p) return p=="SiegeX.default.json" end Shared={Message=function(m) said=m end}
    io={open=function(p) if p=="SiegeX.default.json" then return {read=function() return "{}" end} end end,close=function() end} loadstring(sc)()""")
assert "cannot be created" in lua.globals().said
# Every setting arrives.
c, log, g = server({"preCombat": {"enabled": False, "share": 1, "minPlayers": 1, "maxPlayers": 20, "afkSeconds": 0, "protectionSeconds": 0, "respawnSeconds": 1.5, "endBeforeFront": 60, "medpackSeconds": 0, "dummy": "still", "skip": ["hollow", "Attic"]},
    "announcer": "classic", "gorgeGroup": False, "startingShieldGenerator": False, "relevancyDistance": 55.5, "startingResources": {"useMap": True, "team": 0, "player": 50, "freeUntilFront": True}, "playerIncome": {"enabled": True, "perTower": 0.3}, "commanderReturn": {"enabled": True, "seconds": 45}, "devour": {"mode": "random", "axeChance": 0.25, "axeDamage": 30, "axeSelfDamage": 0}, "bots": {"arcs": 6, "frontSentries": 0, "frontPortals": 0, "frontLab": False, "guardShare": 0, "alienOpening": "onos", "alienBuilders": 1, "onosHealth": 0.6, "hiveDefenders": 0.5, "alienAttackLead": 90, "flankTunnel": False, "flankAfter": 300, "lerkBite": 55, "lerkSpikes": 0, "lerkHeight": 5, "lerkShotgun": 20.5, "log": 2}})
assert vals(c) == ["classic", False, False, 1, 1, 20, 0, 0, 1.5, 60, 0, "still", False, 55.5, True, 0, 50, True, True, 0.3, 30, 0, "random", 0.25, True, 45, 6, 0, 0, False, 0, "onos", 1, 0.6, 0.5, 90, False, 300, 55, 0, 5, 20.5, 2, True], vals(c)
rooms = re.findall(r'\{ name="(\w+)"', read("siegex/precombat/Arenas.lua")); assert "Hollow" in rooms
def skip(names):
    c, log, g = server({"preCombat": {"skip": names}})
    g.rooms = ",".join(rooms)
    LUA = "SiegeXRooms={} for n in rooms:gmatch('%a+') do SiegeXRooms[#SiegeXRooms+1]={name=n} end SiegeXServerConfig.mapReady()"
    g.loadstring(LUA)(); return log()
assert "no arena \"Attic\"" in skip(["hollow", "Attic"]) and "every arena" in skip(rooms) and "arena" not in skip(["Hollow"])
assert base[-2:] == [0, False]
for level in (1, 2): c, _, _ = server({"bots": {"log": level}}); assert (c.botDebug, c.botMarineLog) == (level, True)
# Starting resources of single maps, beside the door times, and a mistake in them.
c, log, g = server({"maps": {"sg_a": {"siege": 15, "startingResources": {"team": 300, "player": 0, "useMap": False}}, "sg_b": {"startingResources": {"useMap": True, "team": "x", "gold": 1}}, "sg_c": {"startingResources": 5}}})
assert dict(c.startingMaps["sg_a"]) == {"team": 300, "player": 0, "useMap": False} and dict(c.startingMaps["sg_b"]) == {"useMap": True} and c.startingMaps["sg_c"] is None
assert log().count("gnored") == 3 and vals(c) == base, log()
c, log, g = server({"bots": {"exosAfterFront": False}}); assert default.botMarineExosAfterFront is True and c.botMarineExosAfterFront is False and "gnored" not in log()
c, log, g = server({"bots": {"exosAfterFront": 1}}); assert c.botMarineExosAfterFront is True and log().count("gnored") == 1
# The labs' times; no limit is false, not 0.
assert (default.botMarineFastLabs, default.botMarineLabsReady, default.botMarineJetpacksBefore) == (True, 150, 30)
for v in (0, 45, 600, False):
    c, log, g = server({"bots": {"fastLabs": False, "labsReady": 0, "jetpacksBefore": v}}); assert c.botMarineFastLabs is False and c.botMarineLabsReady == 0 and c.botMarineJetpacksBefore is v or c.botMarineJetpacksBefore == v and "gnored" not in log(), log()
for v in (True, -1, 601, "30"):
    c, log, g = server({"bots": {"jetpacksBefore": v}}); assert c.botMarineJetpacksBefore == 30 and log().count("gnored") == 1, (v, log())
c, log, g = server({"maps": {"sg_a": {"playerIncome": {"enabled": True, "perTower": 0.2}, "startingResources": {"freeUntilFront": False}}}})
assert dict(c.incomeMaps["sg_a"]) == {"enabled": True, "perTower": 0.2} and dict(c.startingMaps["sg_a"]) == {"freeUntilFront": False} and log().count("gnored") == 0, log()
c, log, g = server({"maps": {"sg_a": {"relevancyDistance": 50, "siege": 15}, "sg_b": {"relevancyDistance": 20}}})
assert dict(c.relevancyMaps) == {"sg_a": 50} and log().count("gnored") == 1 and "sg_b: relevancyDistance" in log(), log()
# ARC range outside the siege rooms: built in for one map, changed for one or for all, in use at once.
assert dict(default.arcRangeMaps) == {} and default.arcRangeOutsideSiege is False
c, log, g = server({"arcRangeOutsideSiege": 18, "maps": {"sg_siege2k4": {"arcRangeOutsideSiege": 26}, "sg_a": {"arcRangeOutsideSiege": 10}, "sg_b": {"arcRangeOutsideSiege": 5}}})
assert dict(default.arcRangeInsideMaps) == {"sg_bumrush": 22} and default.arcRangeInsideSiege is False
assert dict(server({"arcRangeInsideSiege": 20, "maps": {"sg_geeksiege_v332": {"arcRangeInsideSiege": 26}, "sg_a": {"arcRangeInsideSiege": 12}, "sg_b": {"arcRangeInsideSiege": 40}}})[0].arcRangeInsideMaps) == {"sg_bumrush": 22, "sg_geeksiege_v332": 26, "sg_a": 12}
assert dict(c.numbersGiven) == {"arcRangeOutsideSiege/sg_siege2k4": True, "arcRangeOutsideSiege/sg_a": True}
assert c.arcRangeOutsideSiege == 18 and dict(c.arcRangeMaps) == {"sg_siege2k4": 26, "sg_a": 10} and log().count("gnored") == 1, log()
c, log, g = server({"announcer": "custom"}); assert c.announcer == "custom" and log().count("gnored") == 0, log()
for v in ("chime", "loud", True, 1): c, log, g = server({"announcer": v}); assert c.announcer == "voice2" and log().count("gnored") == 1, (v, log())
# One wrong value costs only itself.
for bad in ({"preCombat": {"enabled": "yes"}}, {"preCombat": {"share": 0}}, {"preCombat": {"afkSeconds": 3}}, {"preCombat": {"maxPlayers": 2.5}}, {"preCombat": {"skip": "Hollow"}},
            {"preCombat": {"skip": [1]}}, {"preCombat": 3}, {"bots": {"arcs": 0}}, {"bots": {"arcs": 7}}, {"bots": {"log": True}}, {"bots": {"arc": 4}}, {"bots": {"alienOpening": "rush"}}, {"bots": {"alienOpening": False}}, {"bots": {"alienBuilders": 2}}, {"bots": {"alienAttackLead": 10}}, {"bots": 1},
            {"devourDamage": "50"}, {"devour": "axe"}, {"devour": {"mode": "classic"}}, {"devour": {"mode": True}}, {"devour": {"axeChance": 25}}, {"devour": {"axeDamage": 0}}, {"devour": {"axeSelfDamage": -1}}, {"startingShieldGenerator": 1}, {"relevancyDistance": 39}, {"relevancyDistance": 101}, {"relevancyDistance": "50"}, {"startingResources": 600}, {"startingResources": {"team": 5000}}, {"startingResources": {"player": 101}}, {"startingResources": {"team": -1}}, {"startingResources": {"useMap": 1}}, {"startingResources": {"map": True}}, {"startingResources": {"freeUntilFront": "yes"}}, {"playerIncome": True}, {"playerIncome": {"enabled": 1}}, {"playerIncome": {"perTower": 9}}, {"arcs": 4}, {"maps": 3}):
    c, log, g = server(bad); assert vals(c) == base and "gnored" in log(), (bad, log())
    c, log, g = server({**bad, "devourDamage": 31} if not {"devour", "devourDamage"} & set(bad) else {**bad, "bots": {"arcs": 5}}); assert vals(c) != base, bad
for raw in ('{ "devourDamage": 30', "", "null", "3"): c, log, g = server(raw=raw); assert vals(c) == base and "not valid JSON" in log(), raw
c, _, _ = server({"preCombat": {"maxPlayers": 1}}); assert (c.preCombatMin, c.preCombatMax) == (1, 1)
c, _, _ = server({"preCombat": {"minPlayers": 14}}); assert (c.preCombatMin, c.preCombatMax) == (14, 14)
# Devour: normal and 50 by default, the old name of the damage still counts, the group goes before it.
for data, want in (({}, ("random", 75)), ({"devour": {"mode": "axe"}}, (True, 75)), ({"devour": {"mode": "normal", "axeDamage": 40}}, (False, 40)), ({"devourDamage": 31}, ("random", 31)), ({"devour": {"mode": "random"}}, ("random", 75)),
                   ({"devourDamage": 31, "devour": {"mode": "axe"}}, (True, 31)), ({"devourDamage": 31, "devour": {"axeDamage": 60}}, ("random", 60))):
    c, log, _ = server(data); assert (c.devourAxe, c.devourDamage) == want and "gnored" not in log(), (data, log())
# Positions, at eye height or on the floor, over SiegeX's own, on this map and on others.
c, log, g = server({"maps": {"my_map": {"marineFront": [1, 1.6, 2], "alienFront": [3, 0, 4], "arcSpot": [5, 9, 6, 10], "arcRoute": [[7, 1, 8], [9, 0, 9]], "front": 4},
                             "sg_geothermal": {"arcRoute": []}, "sg_froyo": {"marineFront": [1, 2, 3]}}})
g.SiegeXServerConfig.mapReady()
p = lambda t: [t[1], t[2], t[3]] if t else None
assert p(c.botMarineFrontSpot.my_map) == [1, 0, 2] and p(c.botAlienFrontSpot.my_map) == [3, 0, 4] and p(c.botArcSiegeVia.my_map[1]) == [7, 0, 8]
assert p(c.botArcSiegeSpot.my_map) == [5, 9, 6] and c.botArcSiegeSpot.my_map[4] == 10 and "arcSpot 5.0 9.0 6.0, no floor" in log()
assert len(c.botArcSiegeVia.sg_geothermal) == 0 and c.botMarineFrontSpot.sg_froyo.room is None and c.botMarineFrontSpot.sg_descent.room == "Launch Control"
for name, bad in (("marineFront", [1, 2]), ("marineFront", "1 2 3"), ("alienFront", [1, 2, "3"]), ("arcSpot", [1, 2, 3, 90]), ("arcRoute", [1, 2, 3]), ("arcRoute", {"a": [1, 2, 3]})):
    c, log, g = server({"maps": {"my_map": {name: bad}}}); assert "gnored" in log(), (name, bad)
    assert all(c[f].my_map is None for f in ("botMarineFrontSpot", "botAlienFrontSpot", "botArcSiegeSpot", "botArcSiegeVia"))
# Siege rooms by name.
c, log, g = server({"maps": {"my_map": {"siegeRooms": ["Reactor", "Hall 2"]}, "sg_a": {"siegeRooms": []}, "sg_b": {"siegeRooms2": ["Two"]}}}); assert list(c.siegeRoom2Maps.sg_b.values()) == ["Two"] and list(c.siegeRoom2Maps.sg_siege2k4.values()) == ["Siege Room Two"]; assert list(c.siegeRoomMaps.my_map.values()) == ["Reactor", "Hall 2"] and len(c.siegeRoomMaps.sg_a) == 0 and "gnored" not in log(), log()
g.SiegeXServerConfig.mapReady()
for bad in ("Reactor", [1], [""], {"a": "b"}, ["x" * 121], ["a\nb"]):
    c, log, g = server({"maps": {"my_map": {"siegeRooms": bad}}}); assert "siegeRooms must be" in log() and c.siegeRoomMaps.my_map is None, bad
# Where they are used: the starting generator, the places in pre-combat, the forward position.
lua = LuaRuntime(); lua.execute("kSiegeConfig={startShieldGenerator=false}"); lua.execute(read("siegex/defenses/Start.lua"))
assert lua.eval("(function() local r={} SiegeXStartDefenses(r) return r.sxDefenseDone end)()") is True
s = read("siegex/precombat/Server.lua").replace("\r\n", "\n"); fn = s[s.index("local function places"):]; fn = fn[:fn.index("\nend") + 4]
lua.execute(fn + "\nplaces_=places"); lua.execute("kSiegeConfig={preCombatShare=1,preCombatMin=1,preCombatMax=20}"); assert lua.eval("places_(16)") == 16
m = read("siegex/MarineBots.lua").replace("\r\n", "\n"); fn = m[m.index("local function StepSearch"):]; fn = fn[:fn.index("\nend\n") + 5]
def front(entry, node=True, room="Bay"):
    lua = LuaRuntime(unpack_returned_tuples=True); lua.globals().node, lua.globals().roomName = node, room
    lua.execute("""V={} V.__index=V function Vector(x,y,z) return setmetatable({x=x,y=y,z=z},V) end
    V.__add=function(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end V.__sub=function(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end
    function V:GetLength() return math.sqrt(self.x^2+self.y^2+self.z^2) end
    Pathing={GetClosestPoint=function(p) return Vector(p.x,0,p.z) end} Shared={GetEntitiesWithClassname=function() end,GetMapName=function() return "my_map" end}
    ientitylist=function() return function() end end GetEntitiesForTeam=function() return {} end
    room={GetName=function() return roomName end} GetLocationForPoint=function() return roomName and room end GetPowerPointForLocation=function() return node end
    GetWayLength=function() return 5 end frontProbe=function() return true end log=function(t) said=t end DistanceXZ=function() return 0 end
    station={GetOrigin=function() return Vector(0,0,0) end,GetTeamNumber=function() return 1 end}""")
    lua.execute("local search,spot,gunSpot\n" + fn + "\nfunction run(f) pcall(StepSearch,station,f) return spot and spot.x,said end")
    return lua.eval("run(%s)" % entry)
assert front("{61,0,3,server=true}")[0] == 61 and front("{61,0,3,room='Bay'}")[0] == 61 and front("{61,0,3,server=true}", room="")[0] == 61
assert front("{61,0,3,server=true}", node=None)[0] is False and front("{61,0,3,room='Hall'}")[0] is False and "Cannot use" in front("{61,0,3,server=true}", room=None)[1]
# The manual's list of built-in values is up to date, and SiegeX.json takes it without changing anything.
sys.path.insert(0, str(Path(__file__).parent)); import make_manual_values as manual
text = (root.parent / "MANUAL.txt").read_bytes().decode().replace("\r\n", "\n")
assert manual.section() in text, "run source/make_manual_values.py"
listed = manual.section(); listed = json.loads(listed[listed.index("\n    {\n"):])
c, log, g = server(listed); d, _, _ = server({}); assert log() == "", log()
for field in ("botMarineFrontSpot", "botAlienFrontSpot", "botArcSiegeSpot"):
    assert set(c[field]) == set(d[field]) and all(c[field][n][i] == d[field][n][i] for n in d[field] for i in range(1, 5))
assert all(listed["maps"][n]["suddenDeath"] * 60 == s for n, s in d.mapSuddenDeathTime.items())
# Reload: some settings at once, the rest with the next round.
def reloadable(data, shine=False):
    c, log, g = server(data)
    lua = g.loadstring; g.times, g.cfg = read("siegex/ServerTimes.lua"), read("sg_Config.lua")
    lua("""hooks={} Event={Hook=function(n,f) hooks[n]=f end} cheats=false Shared.GetCheatsEnabled=function() return cheats end Shared.GetDevMode=function() return false end
      SiegeXServerConfig=nil loadstring(cfg)() loadstring(times)() deals=0 SiegeXPractice={deal=function() deals=deals+1 end} logs={} SiegeXBotDebug={set=function(l) logs[#logs+1]=l end}
      SiegeXRooms={{name="Hollow"},{name="Foundry"}} told={} function ServerAdminPrint(c,t) told[#told+1]=t end
      rules={FrontDoorTime=240,SiegeDoorTime=960,SuddenDeathTime=1260} SiegeXApplyServerTimes(rules)""")()
    if shine: lua("""Shine={IsCommandFromChat=function() return chat end,NotifyColour=function(_,c,r,g,b,t) told[#told+1]="chat "..t end,
      RegisterCommand=function(_,con,say,f,open) registered={con,say,open} run=f return {Help=function() end} end}""")()
    lua("SiegeXServerConfig.mapReady()")()
    def again(data=None, raw=None): g.file = raw if raw is not None else json.dumps(data); g.said = lua("return {}")(); lua("hooks.Console_sx_reload()")(); return "\n".join(g.said.values())
    times = lambda: [g.rules.FrontDoorTime, g.rules.SiegeDoorTime, g.rules.SuddenDeathTime]
    return g, again, times, lambda: lua("SiegeXServerConfig.nextRound(rules)")()
g, again, times, next_round = reloadable({"devourDamage": 40, "maps": {"my_map": {"siege": 15}}})
c = g.kSiegeConfig; assert c.devourDamage == 40 and times() == [240, 900, 1260]
out = again({"bots": {"arcs": 6, "log": 1}, "startingShieldGenerator": False, "preCombat": {"enabled": False, "afkSeconds": 60, "skip": ["Hollow"]},
             "maps": {"my_map": {"suddenDeath": 25, "marineFront": [1, 1.6, 2]}}})
assert "In use now: bots.arcs, bots.log, devour.axeDamage, preCombat.afkSeconds, preCombat.enabled. From the next round: my_map, preCombat.skip, startingShieldGenerator" in out, out
assert (c.devourDamage, c.botArcSiegeCount, c.preCombatAFK, c.botDebug, c.botMarineLog, list(g.logs.values())) == (75, 6, 60, 1, True, [1])
assert not c.preCombatEnabled and "Pre-combat ends" not in out and c.startShieldGenerator and times() == [240, 900, 1260] and c.botMarineFrontSpot.my_map is None and g.deals == 0
next_round(); assert times() == [240, 960, 1500] and not c.preCombatEnabled and not c.startShieldGenerator and g.deals == 1 and c.botMarineFrontSpot.my_map[2] == 1.6
g.SiegeXServerConfig.mapReady(); assert c.botMarineFrontSpot.my_map[2] == 0
same = json.loads(g.file); out = again({**same, "relevancyDistance": 45, "maps": {"my_map": {**same["maps"]["my_map"], "relevancyDistance": 60}}})
assert "From the next map change: my_map.relevancyDistance, relevancyDistance" in out and "next round" not in out and "gnored" not in out, out
again(same); next_round()
assert "Nothing changes on this map" in again(json.loads(g.file)); next_round(); next_round(); assert times() == [240, 960, 1500]
for raw in ("{ broken", "3"): assert "the settings in use stay" in again(raw=raw) and c.botArcSiegeCount == 6; next_round(); assert times() == [240, 960, 1500]
assert "Ignored" in again({"bots": {"arcs": 99}}); next_round(); assert vals(c) == base and times() == [240, 960, 1260] and c.botMarineFrontSpot.my_map is None
assert c.botMarineFrontSpot.sg_descent.room == "Launch Control" and c.mapSuddenDeathTime.sg_froyo == 1200
out = again({"devour": {"mode": "axe", "axeDamage": 60}}); assert "In use now: devour.axeDamage, devour.mode" in out and c.devourAxe is True and c.devourDamage == 60, out
g, again, times, next_round = reloadable({}); assert times() == [240, 960, 1260]
out = again({"arcRangeOutsideSiege": 20, "maps": {"my_map": {"arcRangeOutsideSiege": 12}}}); c = g.kSiegeConfig
assert "In use now: arcRangeOutsideSiege, my_map.arcRangeOutsideSiege" in out and "From" not in out and c.arcRangeOutsideSiege == 20 and dict(c.arcRangeMaps) == {"my_map": 12}, out
again({}); assert dict(c.arcRangeMaps) == {} and c.arcRangeOutsideSiege is False
# The Shield Generator's range the same way.
assert c.shieldGeneratorRange == 12 and made["example"]["shieldGeneratorRange"] == 12
out = again({"shieldGeneratorRange": 20, "maps": {"my_map": {"shieldGeneratorRange": 7.5}}})
assert "In use now: my_map.shieldGeneratorRange, shieldGeneratorRange" in out and "From" not in out and c.shieldGeneratorRange == 20 and dict(c.shieldRangeMaps) == {"my_map": 7.5}, out
for bad in (2, 41, "12", True, [12]): assert "gnored" in again({"shieldGeneratorRange": bad, "maps": {"my_map": {"shieldGeneratorRange": bad}}}) and c.shieldGeneratorRange == 12 and dict(c.shieldRangeMaps) == {}, bad
again({})
# Ranges for single rooms: by name, at once, wrong ones not at all.
out = again({"maps": {"my_map": {"arcRangeRooms": {"Marine Hall": 13, "server": 9}}}}); assert "In use now: my_map.arcRangeRooms" in out and "From" not in out and dict(c.arcRangeRooms.my_map) == {"Marine Hall": 13, "server": 9}, out
g.SiegeXServerConfig.mapReady(); assert "Nothing changes" in again({"maps": {"my_map": {"arcRangeRooms": {"Marine Hall": 13, "server": 9}}}})
out = again({"maps": {"my_map": {"phaseGates": [[1, 2, 3], [4, 5, 6]]}}}); assert "In use now: my_map.arcRangeRooms, my_map.phaseGates" in out and "From" not in out and p(c.botMarineExtraGates.my_map[2]) == [4, 5, 6]
g.SiegeXServerConfig.mapReady(); assert "Nothing changes" in again({"maps": {"my_map": {"phaseGates": [[1, 2, 3], [4, 5, 6]]}}}); again({"maps": {"my_map": {"phaseGates": [7, 8, 9]}}}); assert p(c.botMarineExtraGates.my_map[1]) == [7, 8, 9]
for bad in ([[1, 2]], [[1, 2, 3]] * 5, "x", {"a": [1, 2, 3]}): assert "my_map: phaseGates must be a list of up to 4 points" in again({"maps": {"my_map": {"phaseGates": bad}}}) and c.botMarineExtraGates.my_map is None, bad
again({"maps": {"my_map": {"arcRangeRooms": {"Marine Hall": 13, "server": 9}}}})
for bad in (13, ["Marine Hall"], {"Marine Hall": 7}, {"Marine Hall": 27}, {"Marine Hall": "13"}, {"": 13}, {"a\nb": 13}, {"x" * 122: 13, "y" * 122: 13}):
    assert "my_map: arcRangeRooms must be location names" in again({"maps": {"my_map": {"arcRangeRooms": bad}}}) and c.arcRangeRooms.my_map is None, bad
again({})
assert "From the next round: times" in again({"times": {"suddenDeath": 30}}) and times() == [240, 960, 1260]; next_round(); assert times() == [240, 960, 1800]
again({"times": {"suddenDeath": 30}, "maps": {"my_map": {"suddenDeath": 22}}}); next_round(); assert times() == [240, 960, 1320]
again({}); next_round(); assert times() == [240, 960, 1260]
# Pre-combat: switched off at once, and said when an arena is open. On again only with the next round.
g, again, times, next_round = reloadable({}); g.loadstring("SiegeXPractice.room={}")(); c = g.kSiegeConfig
assert "Pre-combat ends now" in again({"preCombat": {"enabled": False}}) and c.preCombatEnabled is False; assert "ends now" not in again({"preCombat": {"enabled": False}})
assert "From the next round: preCombat.enabled" in again({}) and c.preCombatEnabled is False; next_round(); assert c.preCombatEnabled is True
# Who may: the server console, a player with cheats, a Shine admin.
g, again, times, next_round = reloadable({}); assert g.kSiegeConfig.gorgeGroup is True and "In use now: gorgeGroup" in again({"gorgeGroup": False}) and g.kSiegeConfig.gorgeGroup is False
g, again, times, next_round = reloadable({}, shine=True); lua = g.loadstring; g.file = json.dumps({"devourDamage": 33})
lua("hooks.Console_sx_reload('player')")(); assert g.kSiegeConfig.devourDamage == 75 and len(g.told) == 0
assert [g.registered[1], g.registered[2], g.registered[3]] == ["sh_siegex_reload", "sxreload", None]
lua("chat=true run('admin')")(); assert g.kSiegeConfig.devourDamage == 33 and "chat SiegeX.json: reloaded" in g.told[1]
lua("chat=false run('admin') run(nil)")(); assert len(g.told) == 2 and g.told[2].startswith("SiegeX.json: reloaded")
lua("SiegeXServerConfig.mapReady() cheats=true hooks.Console_sx_reload('player')")(); assert len(g.told) == 3
# The jump pack's boost: for all maps, for one, at once.
c, log, g = server({"jumpPackBoost": {"speed": 15, "count": 4}, "maps": {"sg_a": {"jumpPackBoost": {"lift": 9, "speed": 21}}}})
assert (c.jumpPackSpeed, c.jumpPackLift, c.jumpPackCount, c.jumpPackRecharge) == (15, 7, 4, 12) and dict(c.jumpPackMaps["sg_a"]) == {"lift": 9} and log().count("gnored") == 1, log()
g, again, times, next_round = reloadable({}); assert "In use now: jumpPackBoost.recharge, my_map.jumpPackBoost" in again({"jumpPackBoost": {"recharge": 5}, "maps": {"my_map": {"jumpPackBoost": {"count": 6}}}}); assert g.kSiegeConfig.jumpPackRecharge == 5 and g.kSiegeConfig.jumpPackMaps["my_map"]["count"] == 6
assert "Nothing changes" in again({"jumpPackBoost": {"recharge": 5}, "maps": {"my_map": {"jumpPackBoost": {"count": 6}}}})
# How the Ninja Cloak works, beside the places of the same map ("ninjaCloaks").
c, log, g = server({"ninjaCloak": {"duration": 20, "recharge": 0}, "maps": {"sg_a": {"ninjaCloak": {"limitWeapons": False, "touchRange": 9}, "ninjaCloaks": [[1, 0, 1]]}}})
assert (c.ninjaDuration, c.ninjaRecharge, c.ninjaTouchRange, c.ninjaLimitWeapons) == (20, 0, 1.7, True) and dict(c.ninjaMaps["sg_a"]) == {"limitWeapons": False} and len(c.serverPickups["sg_a"]) == 1 and log().count("gnored") == 1, log()
g, again, times, next_round = reloadable({}); assert "In use now: my_map.ninjaCloak, ninjaCloak.limitWeapons" in again({"ninjaCloak": {"limitWeapons": False}, "maps": {"my_map": {"ninjaCloak": {"limitWeapons": True}}}}); assert g.kSiegeConfig.ninjaLimitWeapons is False and g.kSiegeConfig.ninjaMaps["my_map"]["limitWeapons"] is True
# How the doors look: with the next map change, for all maps or one.
c, log, g = server({"doorLook": "skull", "maps": {"sg_a": {"doorLook": "map"}, "sg_b": {"doorLook": False}}}); assert c.doorLook == "siegex" and dict(c.doorLookMaps) == {"sg_a": "map"} and log().count("gnored") == 2, log()
g, again, times, next_round = reloadable({}); out = again({"doorLook": "map", "maps": {"my_map": {"doorLook": "siegex"}}}); assert "From the next map change: doorLook, my_map.doorLook" in out and "next round" not in out, out
# Nothing keeps an old copy: these files read the settings when they use them.
for f, word in (("siegex/DevourAxe.lua", "devourDamage"), ("siegex/MarineGuard.lua", "botMarineGuardShare")): assert "local k" not in [l for l in read(f).splitlines() if word in l and "--" not in l][0]
print("SiegeX.json: first start, example, every setting, bad values, broken files, positions and their use passed")
