"""!sxspawn: AdminSpawn.lua, ServerConfig.lua and Refill.lua with the game's own dkjson.lua. Argument: the game's core/lua folder."""
import json, sys
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root = Path(__file__).resolve().parents[1] / "output/lua"
read = lambda p: (root / p).read_text(encoding="utf-8")
lua = LuaRuntime(unpack_returned_tuples=True); g = lua.globals()
g.dk, g.sc, g.ap = (Path(sys.argv[1]) / "dkjson.lua").read_text(encoding="utf-8"), read("siegex/ServerConfig.lua"), read("siegex/AdminSpawn.lua")
shipped = (root.parent / "SiegeX.default.json").read_text(encoding="utf-8")
lua.execute("""Server={} files={} now=0 floor=-6.1 who="Marine" log={}
Shared={GetMapName=function() return "sg_froyo" end,Message=function(m) log[#log+1]=m end,GetTime=function() return now end,GetCheatsEnabled=function() end,GetDevMode=function() end,
 GetEntitiesWithClassname=function(n) return items[n] end,
 TraceRay=function(a,b) if floor and floor<a.y and floor>b.y then return {fraction=(a.y-floor)/(a.y-b.y),endPoint=Vector(a.x,floor,a.z)} end return {fraction=1,endPoint=b} end}
V={__add=function(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end,__sub=function(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end}
function Vector(x,y,z) if type(x)=="table" then x,y,z=x.x,x.y,x.z end return setmetatable({x=x,y=y,z=z},V) end
Angles=function() return {} end CollisionRep={} PhysicsMask={} function EntityFilterAll() end
function ientitylist(l) local i=0 return function() i=i+1 if l[i] then return i,l[i] end end end
function GetFileExists(p) return files[p]~=nil end
io={open=function(p,m) if m~="r" and locked==p then return end assert(m=="r" or p=="config://siegex/SiegeX.json" or p=="config://siegex/SiegeX.backup.json")
  return {read=function() return files[p] end,write=function(_,t) files[p]=t end} end,close=function() end}
Script={Load=function(f) if f=="lua/dkjson.lua" then local m=assert(loadstring(dk))() json=json or m elseif f=="lua/siegex/ServerConfig.lua" then assert(loadstring(sc))()
  elseif f=="lua/siegex/AdminSpawn.lua" then assert(loadstring(ap))() end end}
updates={} hooks={} Event={Hook=function(n,f) if n=="UpdateServer" then updates[#updates+1]=f end hooks[n]=f end}
items={SiegeJumpPackDrop={},SiegeNinjaCloakDrop={}} SiegeJumpPackDrop={kMapName="siegejumppackdrop"} SiegeNinjaCloakDrop={kMapName="siegeninjacloakdrop"} SiegeXRefillPacks=true
class={siegejumppackdrop="SiegeJumpPackDrop",siegeninjacloakdrop="SiegeNinjaCloakDrop"}
ids={} Shared.GetEntity=function(i) return ids[i] end
Server.CreateEntity=function(n,v) local l=items[class[n]] local e={origin=v.origin,SetMapEntity=function() end,GetOrigin=function(s) return s.origin end} ids[#ids+1]=e local id=#ids e.id=id e.GetId=function() return id end l[#l+1]=e return e end
function DestroyEntity(e) ids[e.id]=false for _,l in pairs(items) do for i=#l,1,-1 do if l[i]==e then table.remove(l,i) end end end end
NS2Gamerules={OnMapPostLoad=function() end,ResetGame=function() end} SiegeXApplyServerTimes=function() end told={} function ServerAdminPrint(_,t) told[#told+1]=t end
commands={} Shine={IsCommandFromChat=function() return true end,NotifyColour=function(_,c,r,g,b,t) told[#told+1]="chat "..t end,
 RegisterCommand=function(_,con,say,f,open) assert(not open) commands[con]=f return {Help=function() end,AddParam=function(_,p) assert(p.Optional) end} end}
at=Vector(10.504,-6.09,20) player={GetOrigin=function() return at end,GetName=function() return "Admin" end,isa=function(_,n) return n==who end}
client={GetControllingPlayer=function() return player end} function tick() now=now+1 for _,f in ipairs(updates) do f() end end""")
F, K = "config://siegex/SiegeX.json", "config://siegex/SiegeX.backup.json"
mine = {"help": "keep \"this\"", "times": {"front": 4.5}, "zzz": [1, 0.33, True, False, "é\n"], "devour": {"mode": "axe"}, "empty": {}, "none": [],
        "maps": {"sg_veil": {"siege": 20}, "sg_froyo": {"suddenDeath": 23, "jumpPacks": {"at": [1, 2, 3], "respawn": 30}}}, "bots": {"log": 0}}
g.files[F] = json.dumps(mine)
lua.execute(read("sg_Config.lua")); lua.execute(read("siegex/Refill.lua")); C = g.SiegeXServerConfig
lua.execute("SiegeXServerConfig.mapReady() tick()")
count = lambda n: len(list(g["items"][n].values()))
say = lambda w: list(C.spawn(g.player, w).values())
data = lambda: json.loads(g.files[F])
old_pack = 0; assert count("SiegeJumpPackDrop") == 0                 # its place has no floor within reach (y 2 over -6.1)
assert "10.50, -6.10, 20.00" in say("")[0] and data() == mine
before = g.files[F]; out = say("cloak 90 save"); lua.execute("tick()")
want = json.loads(json.dumps(mine)); want["maps"]["sg_froyo"]["ninjaCloaks"] = [{"at": [10.5, -6.1, 20], "respawn": 90}]
assert "placed" in out[0] and data() == want and g.files[K] == before and count("SiegeNinjaCloakDrop") == 1, (out, g.files[F])
assert abs(g["items"].SiegeNinjaCloakDrop[1].origin.y + 6.0) < 1e-6
assert list(data()) == list(mine) and list(data()["maps"]) == list(mine["maps"])                      # the names keep their order
assert "already" in say("cloak save")[0] and count("SiegeNinjaCloakDrop") == 1
lua.execute("at=Vector(13,-6.09,20)"); say("pack once save"); lua.execute("tick()")
packs = data()["maps"]["sg_froyo"]["jumpPacks"]; assert packs == [{"at": [1, 2, 3], "respawn": 30}, {"at": [13, -6.1, 20], "respawn": False}] and count("SiegeJumpPackDrop") == 1
# A new round and a reload keep them, once each, and a reload finds nothing new.
lua.execute("NS2Gamerules.ResetGame({}) tick()"); assert (count("SiegeNinjaCloakDrop"), count("SiegeJumpPackDrop")) == (1, 1)
lua.execute("log={} SiegeXServerConfig.reload()"); assert "Nothing changes" in list(g.log.values())[-1], list(g.log.values())
lua.execute("SiegeXServerConfig.nextRound({}) SiegeXServerConfig.mapReady() tick()"); assert (count("SiegeNinjaCloakDrop"), count("SiegeJumpPackDrop")) == (1, 1)
# Placed while a reload waits for the next round.
lua.execute("SiegeXServerConfig.reload() at=Vector(30,-6.09,20)"); say("cloak save"); lua.execute("SiegeXServerConfig.nextRound({}) SiegeXServerConfig.mapReady() tick()"); assert count("SiegeNinjaCloakDrop") == 2
assert "Removed" in say("remove")[0] and count("SiegeNinjaCloakDrop") == 1 and len(data()["maps"]["sg_froyo"]["ninjaCloaks"]) == 1
assert "Nothing" in say("remove")[0]
lua.execute("at=Vector(11,-6.09,20)"); assert "ninjaCloaks" in say("remove")[0] and count("SiegeNinjaCloakDrop") == 0 and "ninjaCloaks" not in data()["maps"]["sg_froyo"]
lua.execute("SiegeXServerConfig.reload() SiegeXServerConfig.nextRound({}) SiegeXServerConfig.mapReady() tick()"); assert count("SiegeNinjaCloakDrop") == 0 and count("SiegeJumpPackDrop") == 1
# Without save: there at once, not in the file, gone when taken or with the round. Saving on the spot takes its place.
was = g.files[F]; out = say("cloak"); assert "until it is taken" in out[0] and count("SiegeNinjaCloakDrop") == 1 and g.files[F] == was
assert "already" in say("cloak")[0] and "only go with save" in say("pack 90")[0]
say("save cloak 45"); lua.execute("tick()"); assert count("SiegeNinjaCloakDrop") == 1 and data()["maps"]["sg_froyo"]["ninjaCloaks"][0]["respawn"] == 45
assert "Removed ninja" in say("remove")[0] and count("SiegeNinjaCloakDrop") == 0
say("cloak"); was = g.files[F]; assert "not in SiegeX.json" in say("remove")[0] and count("SiegeNinjaCloakDrop") == 0 and g.files[F] == was
say("cloak"); lua.execute("NS2Gamerules.ResetGame({}) tick()"); assert count("SiegeNinjaCloakDrop") == 0 and count("SiegeJumpPackDrop") == 1
say("cloak"); lua.execute("DestroyEntity(items.SiegeNinjaCloakDrop[1])"); assert "jumpPacks" in say("remove")[0] and "Nothing" in say("remove")[0]      # the taken one is not found any more
g.files[F] = "{ broken"; say("cloak"); assert count("SiegeNinjaCloakDrop") == 1 and "Removed" in say("remove")[0] and count("SiegeNinjaCloakDrop") == 0; g.files[F] = was
# Refused, with the file left alone.
def refused(words, word, setup="", undo=""):
    lua.execute(setup); was = g.files[F], count("SiegeNinjaCloakDrop"); out = say(words); lua.execute("tick()"); assert word in out[0] and (g.files[F], count("SiegeNinjaCloakDrop")) == was, (words, out); lua.execute(undo)
refused("hive", "Type cloak"); refused("cloak 0 save", "Seconds"); refused("cloak x save", "Seconds"); refused("cloak 4000 save", "Seconds")
refused("cloak save", "Leave", 'who="Commander"', 'who="Marine"'); refused("cloak save", "No floor", "f=floor floor=nil", "floor=f")
refused("cloak save", "arena", "SiegeXPractice={room=1,inside=function() return true end}", "SiegeXPractice=nil"); refused("pack save", "own jump pack", "SiegeXRefillPacks=nil", "SiegeXRefillPacks=true")
refused("cloak save", "backup", 'locked="%s"' % K, "locked=nil"); refused("cloak save", "properly", 'locked="%s"' % F, "locked=nil")
good = g.files[F]
for raw, word in (('{ "maps": ', "not valid"), ("", "not valid"), ('{"maps":3}', "as it should"), ('{"maps":{"sg_froyo":4}}', "as it should")): g.files[F] = raw; refused("cloak save", word)
g.files[F] = None; assert "cannot be read" in say("cloak save")[0]
assert "server console" in list(C.spawn(None, "cloak").values())[0]
# The file as shipped, first entry of a map, and no maps at all.
g.files[F] = shipped; say("cloak save"); d = json.loads(shipped); d["maps"]["sg_froyo"] = {"ninjaCloaks": [{"at": [11, -6.1, 20], "respawn": 60}]}; assert data() == d; print(g.files[F])
g.files[F] = "{}"; say("remove"); say("cloak save"); assert list(data()) == ["maps"]
many = [{"at": [i * 5, 0, 500], "respawn": 60} for i in range(50)]; g.files[F] = json.dumps({"maps": {"sg_froyo": {"ninjaCloaks": many}}}); assert "already has 50" in say("cloak save")[0]
lua.execute('g=files["%s"] files["%s"]=nil' % (K, K)); g.files[F] = "{}"; lua.execute('told={} commands.sh_siegex_spawn(client,"cloak 30 save")'); assert g.told[1].startswith("chat SiegeX: Ninja Cloak placed")
print("Placing by command: file kept, order, backup, spawn, rounds, reloads, removal, positions and refusals passed")
