"""!sxset: AdminSet.lua with ServerConfig.lua, AdminSpawn.lua (writes the file), ServerTimes.lua and the game's dkjson.lua. Argument: the game's core/lua folder."""
import json, sys
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root = Path(__file__).resolve().parents[1] / "output/lua"
read = lambda p: (root / p).read_text(encoding="utf-8")
F, K = "config://siegex/SiegeX.json", "config://siegex/SiegeX.backup.json"
shipped = (root.parent / "SiegeX.default.json").read_text(encoding="utf-8")
lua = LuaRuntime(unpack_returned_tuples=True); g = lua.globals()
g.src = lua.table_from({"lua/dkjson.lua": (Path(sys.argv[1]) / "dkjson.lua").read_text(encoding="utf-8"), **{"lua/siegex/%s.lua" % n: read("siegex/%s.lua" % n) for n in ("ServerConfig", "AdminSpawn", "AdminSet", "AdminEndPrecombat")}})
lua.execute("""Server={} files={} log={} told={} hooks={} commands={} params={} cheats=false
Shared={GetMapName=function() return "sg_froyo" end,Message=function(m) log[#log+1]=m end,GetTime=function() return 0 end,GetCheatsEnabled=function() return cheats end,GetDevMode=function() end}
function GetFileExists(p) return files[p]~=nil end
io={open=function(p,m) if m~="r" and locked==p then return end return {read=function() return files[p] end,write=function(_,t) files[p]=t end} end,close=function() end}
Script={Load=function(f) local r=assert(loadstring(src[f],f))() if f=="lua/dkjson.lua" then json=json or r end end} Event={Hook=function(n,f) hooks[n]=f end}
SiegeXRooms={{name="Foundry"},{name="Hollow"}} SiegeXPractice={deal=function() end} SiegeXBotDebug={set=function() end} function ServerAdminPrint(_,t) told[#told+1]=t end
Shine={IsCommandFromChat=function() return true end,NotifyColour=function(_,c,r,g,b,t) told[#told+1]="chat "..t end,
 RegisterCommand=function(_,con,say,f,open) assert(not open) commands[say]=f return {Help=function() end,AddParam=function(_,p) assert(p.Optional and p.Default=="") params[#params+1]=p end} end}
rules={FrontDoorTime=240,SiegeDoorTime=960,SuddenDeathTime=1260} function GetGamerules() return rules end admin={GetControllingPlayer=function() return {GetName=function() return "Admin" end} end}""")
g.files[F] = shipped
lua.execute(read("sg_Config.lua")); lua.execute(read("siegex/ServerTimes.lua")); lua.execute("SiegeXApplyServerTimes(rules) SiegeXServerConfig.mapReady()")
c = g.kSiegeConfig; data = lambda: json.loads(g.files[F])
def say(words): return list(g.SiegeXServerConfig.set(words).values())
def same(words, *parts):            # an answer that changes nothing
    was = g.files[F]; out = say(words); assert g.files[F] == was and all(p in " ".join(out) for p in parts), (words, out); return out
same("", "bots.arcs 5", "general", "map"); same("bots", "arcs 4", "log 0"); same("general", "gorgeGroup true", "relevancyDistance not set"); same("times", "front not set"); same("map", "nothing of these for sg_froyo")
assert all(len(l) <= 125 for w in ("bots", "preCombat", "startingResources") for l in say(w))
same("bots.arcs", "is 4", "whole number from 1 to 6"); same("devour.mode", "is random", "normal"); same("preCombat.skip", "none", "Foundry, Hollow")
# Set: checked, written, used, everything else in the file kept, the old file beside it.
before = g.files[F]; out = say("bots.arcs 5"); want = json.loads(shipped); want["bots"] = {"arcs": 5}
assert data() == want and g.files[K] == before and c.botArcSiegeCount == 5 and "bots.arcs set to 5, was 4" in out[0] and "In use now: bots.arcs" in out[1], out
assert "announcer set to classic, was voice2" in say("announcer classic")[0] and c.announcer == "classic"; same("announcer loud", "classic"); say("announcer default"); assert c.announcer == "voice2"
assert "gorgeGroup set to true" in say("GORGEGROUP on")[0] and c.gorgeGroup is True and data()["gorgeGroup"] is True
assert say("gorgegroup = off") and c.gorgeGroup is False; say("arcs 6"); assert c.botArcSiegeCount == 6            # the short name, when only one group has it
say("devour.mode axe"); assert c.devourAxe is True and data()["devour"] == {"mode": "axe"}; say("bots.alienOpening off"); assert c.botAlienOpening == "off"; say("preCombat.dummy attack"); assert c.preCombatDummy == "attack"; say("preCombat.dummy off"); assert c.preCombatDummy == "off"; say("preCombat.dummy default")
out = say("preCombat.skip hollow"); assert data()["preCombat"]["skip"] == ["Hollow"] and "From the next round: preCombat.skip" in out[1] and list(c.preCombatSkip.values()) == [] and "is Hollow" in say("precombat.skip")[0]
say("preCombat.skip none"); assert data()["preCombat"]["skip"] == [] and '"skip": [ ]' in g.files[F]
out = say("relevancyDistance 50"); assert "next map change" in out[1] and "is 50" in say("relevancydistance")[0]
out = say("shieldGeneratorRange 18"); assert "in use now" in " ".join(out).lower() and "is 18" in say("shieldgeneratorrange")[0], out; say("shieldGeneratorRange default"); assert "is 12" in say("shieldGeneratorRange")[0]
out = say("map.shieldGeneratorRange 9"); assert data()["maps"]["sg_froyo"]["shieldGeneratorRange"] == 9 and "shieldGeneratorRange 9" in " ".join(say("map")), out; say("map.shieldGeneratorRange default"); assert "shieldGeneratorRange" not in str(data().get("maps"))
out = say("jumpPackBoost.speed 15"); assert "in use now" in " ".join(out).lower() and c.jumpPackSpeed == 15, out; say("jumpPackBoost.speed default"); assert c.jumpPackSpeed == 13; same("jumpPackBoost.count 11", "from 1 to 10"); same("jumpPackBoost", "speed 13", "recharge 12")
out = say("map.jumpPackBoost.lift 9"); assert "In use now: sg_froyo.jumpPackBoost" in " ".join(out) and c.jumpPackMaps.sg_froyo.lift == 9 and "jumpPackBoost.lift 9" in " ".join(say("map")), out; say("map.jumpPackBoost.lift default"); assert c.jumpPackMaps.sg_froyo is None
out = say("map.ninjaCloak.limitWeapons false"); assert "In use now: sg_froyo.ninjaCloak" in " ".join(out) and c.ninjaMaps.sg_froyo.limitWeapons is False and "ninjaCloak.limitWeapons false" in " ".join(say("map")), out; say("map.ninjaCloak.limitWeapons default"); assert c.ninjaMaps.sg_froyo is None; same("ninjaCloak", "duration 30", "limitWeapons true", "touchRange 1.7")
out = say("doorLook map"); assert data()["doorLook"] == "map" and "next map change" in out[1], out; say("doorLook default"); out = say("map.doorLook map"); assert data()["maps"]["sg_froyo"] == {"doorLook": "map"} and "doorLook map" in " ".join(say("map")), out; say("map.doorLook default"); same("doorLook skull", "siegex"); same("doorLook", "is siegex")
out = say("map.arcRangeOutsideSiege 12"); assert "In use now" in out[1] and c.arcRangeMaps.sg_froyo == 12; say("map.arcRangeOutsideSiege default"); assert c.arcRangeMaps.sg_froyo is None; same("arcRangeOutsideSiege", "not set", "from 8 to 26")
lua.execute("SiegeXPractice.room={}"); out = say("preCombat.enabled false"); assert c.preCombatEnabled is False and "In use now: preCombat.enabled" in out[1] and "Pre-combat ends now" in out[2], out
out = say("preCombat.enabled default"); assert "next round" in out[1] and c.preCombatEnabled is False; g.SiegeXServerConfig.nextRound(g.rules); assert c.preCombatEnabled is True; lua.execute("SiegeXPractice.room=nil")
# Refused.
for words, part in (("bots.arcs 9", "from 1 to 6"), ("bots.arcs 4.5", "whole"), ("bots.arcs many", "from 1"), ("bots.arcs 4 5", "from 1"), ("gorgeGroup 1", "true or false"), ("preCombat.skip Attic", "Foundry"), ("times.siege 0", "minutes"), ("times.siege nan", "minutes"),
                    ("enabled true", "More than one"), ("nothing 3", "no setting"), ("map bots.arcs 3", "for one map"), ("bots 4", "no setting"), ("map maps 4", "for one map"), ("bots.log inf", "from 0")): same(words, part)
# Back to the default: gone from the file, an empty group too.
out = say("bots.arcs default"); assert "arcs" not in data()["bots"] and c.botArcSiegeCount == 4 and "set to 4, was 6" in out[0]; same("bots.arcs default", "not in SiegeX.json")
say("bots.alienOpening default"); assert "bots" not in data()
# Door times: for all maps, for this one, and an order that does not work out.
out = say("times.siege 18"); assert data()["times"] == {"siege": 18} and "next round" in out[-1]
g.SiegeXServerConfig.nextRound(g.rules); assert g.rules.SiegeDoorTime == 1080
out = say("map.siege 30"); assert "does not fit yet" in out[1] and "sudden death would come before" in out[1]; out = say("map suddenDeath 35"); assert not any("fit" in l for l in out) and data()["maps"]["sg_froyo"] == {"siege": 30, "suddenDeath": 35}
g.SiegeXServerConfig.nextRound(g.rules); assert (g.rules.SiegeDoorTime, g.rules.SuddenDeathTime) == (1800, 2100)
say("map startingResources.team 300"); assert data()["maps"]["sg_froyo"]["startingResources"] == {"team": 300}; same("map", "siege 30", "startingResources.team 300")
for w in ("siege", "suddenDeath", "startingResources.team"): say("map " + w + " default")
assert "sg_froyo" not in data()["maps"] and data()["maps"]["sg_geeksiege_v332"] == want["maps"]["sg_geeksiege_v332"]
# The old name of the axe damage.
g.files[F] = '{ "devourDamage": 31 }'; g.SiegeXServerConfig.reload(); assert "is 31" in say("devour.axeDamage")[0]; say("devour.axeDamage 40"); assert c.devourDamage == 40; say("devour.axeDamage default"); assert c.devourDamage == 75 and data() == {}
# A file that cannot be used or written is left alone.
for raw, part in (("{ broken", "not valid JSON"), ('{"bots":3}', "Repair")): g.files[F] = raw; same("bots.arcs 5", part); assert c.botArcSiegeCount == 4
g.files[F] = "{}"; g.locked = K; same("bots.arcs 5", "backup"); g.locked = None; g.files[F] = None; assert "cannot be read" in say("bots.arcs 5")[0]; g.files[F] = "{}"
# Who may: a Shine admin (Shine asks), the server console, a player only with cheats.
lua.execute("told={} commands.sxset(admin,'bots.arcs','5')"); assert c.botArcSiegeCount == 5 and g.told[1].startswith("chat SiegeX: bots.arcs set to 5") and any("Set (Admin)" in l for l in g.log.values())
lua.execute("told={} hooks.Console_sx_set(admin,'bots.arcs','3')"); assert c.botArcSiegeCount == 5 and len(g.told) == 0
lua.execute("hooks.Console_sx_set(nil,'bots.arcs','3')"); assert c.botArcSiegeCount == 3
lua.execute("cheats=true hooks.Console_sx_set(admin,'bots.arcs','2')"); assert c.botArcSiegeCount == 2 and g.told[1].startswith("SiegeX: ")
lua.execute("told={} commands.sxset(admin,'bots.log','')"); assert "bots.log is" in g.told[1]
names = list(g.SiegeXServerConfig.setNames().values()); assert len(set(names)) == len(names) and all(" " not in n for n in names) and {"bots.arcs", "gorgeGroup", "times.siege", "map.siege", "map.startingResources.team"} <= set(names)
for n in names: assert " is " in say(n)[0], n                         # every suggestion is a name that works
assert "Hollow" in list(g.SiegeXServerConfig.setValues().values())
if len(sys.argv) > 2:           # Shine's own code picks the suggestions
    lua.execute("""net={} answers={} Shared.RegisterNetworkMessage=function() end Shine.IsType=function(v,t) return type(v)==t end string.StartsWith=nil
      Shine.HookNetworkMessage=function(n,f) net[n]=f end Shine.SendNetworkMessage=function(c,n,m) answers[#answers+1]=m.Parameter end
      cmd={ChatCmd="sxset",ConCmd="sh_siegex_set",GetHelp=function() return "" end,GetParameterHelp=function() return "" end,GetParameterAutoCompletions=function(_,i) return params[i]:AutoCompletions() end} Shine.GetCommandByChatCommand=function() return cmd end""")
    # In LuaJIT without the game's additions the file only needs these.
    src = (Path(sys.argv[2]) / "core/shared/autocomplete.lua").read_text(encoding="utf-8"); lua.execute("local StringFormat=string.format " + src)
    def suggest(i, text): lua.execute("answers={}"); g.net.Shine_AutoCompleteParametersRequest(g.admin, lua.table_from({"SearchText": text, "Type": 0, "Command": "sxset", "ParameterIndex": i, "DesiredResults": 3, "RequestID": 1})); return list(g.answers.values())
    assert suggest(1, "arcs") == ["map.arcSpot", "bots.arcs"] and suggest(1, "gor") == ["gorgeGroup"] and suggest(1, "SIEGE") == ["map.siege", "map.siege2", "map.siegeRooms"] and len(suggest(1, "bo")) == 3 and suggest(2, "t")[0] == "true" and suggest(2, "hol") == ["Hollow"] and suggest(1, "xyz") == [""]
    print("Shine's own picking of the suggestions passed")
# Seconds before the front doors, while an arena is open.
lua.execute("SiegeXPractice.room={} SiegeXPractice.closesAt=function() return 9.4 end"); out = say("preCombat.endBeforeFront 60")
assert c.preCombatEndBefore == 60 and data()["preCombat"]["endBeforeFront"] == 60 and "In use now: preCombat.endBeforeFront" in out[1] and "ends in 10 seconds" in out[2], out
same("preCombat.endBeforeFront 5", "10 to 180"); same("preCombat.endBeforeFront 200", "10 to 180"); say("preCombat.endBeforeFront default"); assert c.preCombatEndBefore == 30; lua.execute("SiegeXPractice.room=nil")
# ARC ranges of single rooms: names with spaces, one with a space too many on the map, one that ends in a number.
lua.execute("""function Vector(x,y,z) return setmetatable({x=x,y=y,z=z},{__add=function(a) return a end}) end
local function room(n) return {GetName=function() return n end} end local rooms={room("Marine Hall"),room("Great Wall "),room("Siege Room 13"),room("Marine Hall")}
function GetLocations() return rooms end function GetLocationForPoint() return stands and rooms[stands] end
who={GetName=function() return "Admin" end,GetOrigin=function() return Vector(0,0,0) end,isa=function(_,n) return n==is end} admin.GetControllingPlayer=function() return who end""")
g.files[F] = '{ "bots": { "arcs": 5 }, "maps": { "sg_other": { "siege": 20 } } }'; g.SiegeXServerConfig.reload(); keep = data()
R = "map.arcRangeRooms"; ranges = lambda: data()["maps"].get("sg_froyo", {}).get("arcRangeRooms")
def here(words, stands=None, is_=None): g.stands = stands; setattr(g, "is", is_); return list(g.SiegeXServerConfig.set(words, g.who).values())
same(R, "is not set", "8 to 26")
out = say(R + " marine  hall 13"); assert ranges() == {"Marine Hall": 13} and "sg_froyo: arcRangeRooms: Marine Hall set to 13, was not set" in out[0] and "In use now: sg_froyo.arcRangeRooms" in out[1] and c.arcRangeRooms.sg_froyo["Marine Hall"] == 13, out
say(R + " Great Wall = 18.5"); assert ranges() == {"Marine Hall": 13, "Great Wall ": 18.5}
say("arcrangerooms siege room 13 20"); assert ranges()["Siege Room 13"] == 20; same(R + " Siege Room 13", "Siege Room 13 is 20"); same(R + " marine hall", "Marine Hall is 13"); same(R, "Great Wall 18.5, Marine Hall 13, Siege Room 13 20"); same("map", "arcRangeRooms Great Wall 18.5")
for words, part in ((" Marine Hal 13", "no room named \"Marine Hal\""), (" Marine Hall 7", "8 to 26"), (" Marine Hall 27", "8 to 26"), (" Marine Hall nan", "8 to 26"), (" Marine Hall far", "range is missing"), (" 13", "Type the room too"), (" default", "Type the room too"), (" here 13", "only for a player")): same(R + words, part)
assert "Great Wall set to 9, was 18.5" in here(R + " here 9", 2)[0] and ranges()["Great Wall "] == 9; assert "Great Wall is 9" in here(R + " here", 2)[0]
was = g.files[F]; assert "command structure" in here(R + " here 9", 2, "Commander")[0] and "no named room" in here(R + " here 9")[0] and g.files[F] == was
lua.execute("told={} stands=1 commands.sxset(admin,'map.arcRangeRooms','here 11')"); assert ranges()["Marine Hall"] == 11 and "Marine Hall set to 11" in g.told[1]
for w in ("Marine Hall", "great wall", "Siege Room 13"): assert "no longer has a range of its own, was " in say(R + " " + w + " default")[0]
assert data() == keep and c.arcRangeRooms.sg_froyo is None; same(R + " Marine Hall default", "not in SiegeX.json")
g.files[F] = '{ "maps": { "sg_froyo": { "arcRangeRooms": { "great wall": 12, "Gone": 9 } } } }'; g.SiegeXServerConfig.reload(); say(R + " Great Wall 14"); assert ranges() == {"Great Wall ": 14, "Gone": 9}         # his own spelling makes way
g.files[F] = '{ "maps": { "sg_froyo": { "arcRangeRooms": 3 } } }'; same(R + " Great Wall 14", "Repair")
g.files[F] = json.dumps({"maps": {"sg_froyo": {"arcRangeRooms": {"x" * 240: 9}}}}); same(R + " Great Wall 14", "250 characters"); g.files[F] = "{}"; g.SiegeXServerConfig.reload()
assert R in list(g.SiegeXServerConfig.setNames().values()) and list(g.SiegeXServerConfig.setValues().values())[-4:] == ["here", "Marine Hall", "Great Wall", "Siege Room 13"]
# Extra Phase Gate positions: where he stands, by numbers, taken out again, refused.
G = "map.phaseGates"; gates = lambda: data().get("maps", {}).get("sg_froyo", {}).get("phaseGates"); g.files[F] = '{ "bots": { "arcs": 5 } }'; g.SiegeXServerConfig.reload(); keep = data()
lua.execute("""local V={} V.__index=V function Vector(x,y,z) return setmetatable({x=x,y=y,z=z},V) end V.__add=function(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end V.__sub=function(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end function V:GetLength() return math.sqrt(self.x^2+self.y^2+self.z^2) end
CollisionRep={} PhysicsMask={} Shared.TraceRay=function(a,b) return {fraction=pit and 1 or .3,endPoint=Vector(a.x,1.234567,a.z)} end spot={0,0,0} who.GetOrigin=function() return Vector(spot[1],spot[2],spot[3]) end
SiegeXMarineExtras={problem=function(p,o) seen=#o return bad end}""")
def at(x, z, words=" add"): g.spot = lua.table_from([x, 2, z]); return here(G + words, 1)
same(G, "is none", "add"); out = at(10.006, 20); assert gates() == [[10.01, 1.23, 20]] and "phaseGates added, saved" in out[0] and "1. Marine Hall 10.01 1.23 20" in out[0] and "In use now: sg_froyo.phaseGates" in " ".join(out) and g.seen == 0, out
assert c.botMarineExtraGates.sg_froyo[1][1] == 10.01; lua.execute("function SiegeXMarineCommander() return {} end SiegeXMarineExtras.waits=function() return 'the base has no finished Phase Gate yet' end"); assert "after the front position: the base has no finished Phase Gate yet." in " ".join(at(100, 20)); lua.execute("SiegeXMarineCommander=nil"); say(G + " add 200, 5 -3.5"); assert gates()[2] == [200, 1.23, -3.5] and g.seen == 2; same("map", "phaseGates 3"); same(G, "3. ")
at(300, 0); assert "no more can be used" in at(400, 0)[0] and len(gates()) == 4; assert "removed 2. Marine Hall 100" in at(103, 22, " remove")[0] and len(gates()) == 3
assert "within 20 m" in at(1000, 0, " remove")[0]; assert "removed 1." in say(G + " remove 1")[0]; same(G + " remove", "only for a player"); same(G + " add", "only for a player"); same(G + " remove 9", "its number"); same(G + " add 1 2", "add x y z"); same(G + " 1 2 3", "Type add, remove"); same(G + " add 1 2 nanx", "add x y z")
was = g.files[F]; g.bad = "it is too close to a hive"; assert "too close to a hive" in at(500, 0)[0]; g.bad = None; g.pit = True; assert "no floor" in at(500, 0)[0]; g.pit = None; assert "command structure" in here(G + " add", 1, "Commander")[0] and g.files[F] == was
assert "taken out" in say(G + " default")[0] and data() == keep and c.botMarineExtraGates.sg_froyo is None; same(G + " default", "not in SiegeX.json"); same(G + " remove", "none")
at(1, 1); assert data()["maps"] == {"sg_froyo": {"phaseGates": [[1, 1.23, 1]]}}; at(1, 1, " remove"); assert data() == keep; g.files[F] = '{ "maps": 3 }'; same(G + " add 1 2 3", "Repair"); g.files[F] = "{}"; g.SiegeXServerConfig.reload()
# A map with places of SiegeX's own: the last one can be taken out as well, and default brings them back.
lua.execute("SiegeXServerConfig.own.botMarineExtraGates.sg_froyo={{5,1,6}}"); g.SiegeXServerConfig.reload(); same(G, "1. Marine Hall 5 1 6")
out = say(G + " remove 1"); assert gates() == [] and "Now: none" in out[0], (g.files[F], out); same(G, "is none"); out = say(G + " default"); assert "5 1 6" in out[0] and data() == {}, out
lua.execute("SiegeXServerConfig.own.botMarineExtraGates.sg_froyo=nil"); g.SiegeXServerConfig.reload()
# The marines' front position: where he stands, by numbers, taken out again, refused. From the next round on.
M = "map.marineFront"; front = lambda: data().get("maps", {}).get("sg_froyo", {}).get("marineFront"); own = list(c.botMarineFrontSpot.sg_froyo.values())[:3]
lua.execute("""SiegeXMarineExtras={apart=30,doorGap=function() return gap end,problem=function(p,o,f) asked=f if bad then return bad end if f and (f-p):GetLength()<30 then return 'front' end if f==nil and near then return near end end}""")
def go(x, z, words=" here", kind="Marine"): g.spot = lua.table_from([x, 2, z]); return here(M + words, 1) if kind == "Marine" else here(M + words, 1, kind)
same(M, "is ", "-377", "map.marineFront here"); g.gap = 9; out = go(10.006, 20); assert front() == [10.01, 1.23, 20] and "marineFront set, saved" in out[0] and "From the next round: Marine Hall 10.01 1.23 20" in out[0] and "only 9 m from a front door" in out[1] and g.asked is False, out
assert list(c.botMarineFrontSpot.sg_froyo.values())[0] == own[0]; same(M, "10.01 1.23 20"); same("map", "marineFront Marine Hall 10.01")
# An extra position for the place the front leaves: this round's front would forbid it, the waiting one counts.
g.near = "it is less than 30 m from the bots' front position"; out = at(100, 20); assert gates() == [[100, 1.23, 20]] and "from the next round, with the new front" in " ".join(out), out; assert "cannot use" in at(12, 20)[0]; g.near = None; g.gap = 40
out = say(M + " 90, 5 20"); assert front() == [90, 1.23, 20] and "Extra position 1 (phaseGates) is less than 30 m away" in " ".join(out) and "only" not in " ".join(out), out
g.SiegeXServerConfig.nextRound(g.rules); assert c.botMarineFrontSpot.sg_froyo[1] == 90
same(M + " here", "only for a player"); same(M + " 1 2", "Type here"); same(M + " there", "Type here"); g.bad = "it is too close to a hive"; assert "too close to a hive" in go(1, 1)[0]; g.bad = None; g.pit = True; assert "no floor" in go(1, 1)[0]; g.pit = None; assert "command structure" in go(1, 1, " here", "Commander")[0] and front() == [90, 1.23, 20]
out = say(M + " default"); assert front() is None and "taken out" in out[0] and "-377" in out[0], out; same(M + " default", "not in SiegeX.json"); say(G + " default"); assert data() == {}, data()
assert M in list(g.SiegeXServerConfig.setNames().values()); g.SiegeXServerConfig.nextRound(g.rules)
# The aliens' front position by the same command, with its own checks.
L = "map.alienFront"; lair = lambda: data().get("maps", {}).get("sg_froyo", {}).get("alienFront")
lua.execute("SiegeXAlienBots={frontProblem=function(p) return foul end,frontNotes=function(p) return {'It is only 20 m from a hive.'} end}"); same(L, "none set", "alien bots", "map.alienFront here"); g.spot = lua.table_from([7, 2, 8]); out = here(L + " here", 1)
assert lair() == [7, 1.23, 8] and front() is None and "alienFront set, saved" in out[0] and "From the next round: Marine Hall 7 1.23 8" in out[0] and "20 m from a hive" in out[1], out
same("map", "alienFront Marine Hall 7"); g.foul = "it is on the marines' side of the front doors"; same(L + " 1 2 3", "cannot use this place: it is on the marines' side"); g.foul = None; g.SiegeXServerConfig.nextRound(g.rules); assert c.botAlienFrontSpot.sg_froyo[1] == 7
assert "taken out" in say(L + " default")[0] and data() == {} and L in list(g.SiegeXServerConfig.setNames().values()); same(L + " default", "not in SiegeX.json"); g.SiegeXServerConfig.nextRound(g.rules); lua.execute("SiegeXAlienBots=nil")
# ARC spot with a radius, Shield Generators, the ARCs' way and the siege rooms by the same commands.
entry = lambda name: data().get("maps", {}).get("sg_froyo", {}).get(name)
def stand(x, z, words): g.spot = lua.table_from([x, 2, z]); return here(words, 1)
lua.execute("SiegeXMarineArcs={spotProblem=function(p,r) reachOf=r if foul then return foul end return nil,room end}")
same("map.arcSpot", "none set", "ARCs should set up"); out = stand(5, 6, "map.arcSpot here"); assert entry("arcSpot") == [5, 1.23, 6] and g.reachOf == 12, out
g.room = lua.table_from(["There is room for 2 of the 4 ARCs"]); out = stand(5, 6, "map.arcSpot here 6"); assert entry("arcSpot") == [5, 1.23, 6, 6] and g.reachOf == 6 and "radius 6 m" in out[0] and "room for 2" in out[1], out; g.room = None
say("map.arcSpot 1, 2 3 20"); assert entry("arcSpot") == [1, 1.23, 3, 20]; same("map.arcSpot 1 2 3 30", "from 3 to 25"); same("map.arcSpot 1 2 3 x", "from 3 to 25"); same("map.arcSpot 1 2", "Type here"); same("map.alienFront 1 2 3 6", "Type here")
g.foul = "no ground within 12 m of it is in firing range"; same("map.arcSpot 1 2 3", "firing range"); g.foul = None; g.SiegeXServerConfig.nextRound(g.rules); assert c.botArcSiegeSpot.sg_froyo[4] == 20; say("map.arcSpot default"); assert data() == {}
same("map.shieldGenerators", "beside the first Command Station"); out = stand(5, 6, "map.shieldGenerators add"); assert entry("shieldGenerators") == [[5, 1.23, 6]] and "no longer put there by itself" in " ".join(out), out
assert "less than 3 m" in stand(6, 6, "map.shieldGenerators add")[0]; out = stand(50, 6, "map.shieldGenerators add"); assert len(entry("shieldGenerators")) == 2 and "by itself" not in " ".join(out); same("map", "shieldGenerators 2"); stand(5, 6, "map.shieldGenerators remove"); assert entry("shieldGenerators") == [[50, 1.23, 6]]
out = say("map.shieldGenerators remove 1"); assert entry("shieldGenerators") == [] and '"shieldGenerators": [ ]' in g.files[F] and "none on this map" in " ".join(out), out; g.SiegeXServerConfig.nextRound(g.rules); assert len(c.startShieldSpots.sg_froyo) == 0
out = say("map.shieldGenerators default"); assert data() == {} and "beside the first Command Station" in " ".join(out), out
lua.execute("Pathing={GetClosestPoint=function(p) return p end}"); stand(0, 0, "map.arcRoute add"); assert "less than 5 m" in stand(3, 0, "map.arcRoute add")[0]; out = stand(20, 0, "map.arcRoute add"); assert entry("arcRoute") == [[0, 1.23, 0], [20, 1.23, 0]] and "in this order" in " ".join(out), out
lua.execute("Pathing={GetClosestPoint=function(p) return Vector(p.x+9,p.y,p.z) end}"); assert "cannot drive" in stand(40, 0, "map.arcRoute add")[0]; say("map.arcRoute remove 1"); assert entry("arcRoute") == [[20, 1.23, 0]]; say("map.arcRoute default"); assert data() == {}
# Rooms: the first list begins with those found by their names; second siege rooms apart from them.
lua.execute("stockCounts=SiegeXIsSiegeRoomName SiegeXIsSiegeRoomName=function(n) return n:find('Siege',1,true)~=nil end ientitylist=ipairs Shared.GetEntitiesWithClassname=function() return {} end")
R1, R2 = "map.siegeRooms", "map.siegeRooms2"; found = [r for r in (l.GetName(l) for l in g.GetLocations().values()) if "Siege" in r]; same(R1, "found by their names", *found)
out = say(R1 + " add great wall"); assert entry("siegeRooms") == sorted(found) + ["Great Wall "] and "only the rooms on this list count" in " ".join(out), out; same(R1 + " add Great Wall", "one already"); same(R1 + " add Attic", "no room named"); same(R2 + " add great wall", "on siegeRooms already")
stand(1, 1, R1 + " add"); assert "Marine Hall" in " ".join(entry("siegeRooms")); stand(1, 1, R1 + " remove here"); assert "Marine Hall" not in " ".join(entry("siegeRooms"))
out = say(R2 + " add marine hall"); assert len(entry("siegeRooms2")) == 1 and "no second siege doors" in " ".join(out), out; same("map", "siegeRooms2 Marine Hall"); say(R2 + " default"); say(R1 + " none"); assert entry("siegeRooms") == []; same(R1 + " x", "Type add, remove"); same(R1 + " add", "only for a player"); say(R1 + " default"); assert data() == {}; same(R1 + " default", "not in SiegeX.json")
lua.execute("SiegeXIsSiegeRoomName=stockCounts SiegeXMarineArcs=nil Pathing=nil"); g.SiegeXServerConfig.nextRound(g.rules)
# Ending pre-combat: chat, server console, "now", a wrong word, no arena, and the file never touched.
was = g.files[F]; lua.execute("""SiegeXPractice.finish=function(wait) waited=wait return "ends in "..wait end
told={} commands.sxendcombat(admin,"") assert(waited==10 and told[1]=="chat SiegeX: ends in 10" and log[#log]:find("End pre%-combat %(Admin%)")) commands.sxendcombat(admin,"Now") assert(waited==0)
waited=nil commands.sxendcombat(admin,"soon") assert(waited==nil and told[3]:find("Use !sxendcombat")) hooks.Console_sx_endcombat(nil,"now") assert(waited==0 and log[#log]:find("server console"))
cheats=false waited=nil hooks.Console_sx_endcombat(admin) assert(waited==nil) SiegeXPractice=nil commands.sxendcombat(admin,"") assert(told[#told]:find("no pre%-combat"))"""); assert g.files[F] == was
print("Settings by command: list, set, refuse, default, door times, one map, file kept, backup and who may passed")
