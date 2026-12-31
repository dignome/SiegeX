"""Ninja Cloaks and jump packs from SiegeX.json: ServerConfig.lua, Refill.lua and the drops' own OnDestroy. Argument: the game's core/lua folder."""
import json, sys
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root = Path(__file__).resolve().parents[1] / "output/lua"
read = lambda p: (root / p).read_text(encoding="utf-8")
dk = (Path(sys.argv[1]) / "dkjson.lua").read_text(encoding="utf-8")
def world(entry, own=(), packs=True):
    l = LuaRuntime(unpack_returned_tuples=True); g = l.globals()
    g.file, g.dk, g.sc, g.packs = json.dumps({"maps": {"my_map": entry}}), dk, read("siegex/ServerConfig.lua"), packs
    l.execute("""Server={} now=0 said={} hooks={} items={} nextId=0 SiegeXRefillPacks=packs
    V={__sub=function(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end} V.__index=V function Vector(x,y,z) if type(x)=="table" then return Vector(x.x,x.y,x.z) end return setmetatable({x=x,y=y,z=z},V) end
    function Angles(a,b,c) return {a,b,c} end CollisionRep={} PhysicsMask={} Entity={} kTechId=setmetatable({},{__index=function(_,k) return k end})
    Shared={GetMapName=function() return "my_map" end,Message=function(m) said[#said+1]=m end,GetTime=function() return now end,GetCheatsEnabled=function() end,GetDevMode=function() end,LinkClassToMap=function() end,
      TraceRay=function(a,b) if a.x<900 and 0<a.y and 0>b.y then return {fraction=.5,endPoint=Vector(a.x,0,a.z)} end return {fraction=1} end}
    Event={Hook=function(n,f) hooks[n]=f end} function GetFileExists() return true end
    io={open=function(p,m) return {read=function() return file end,write=function() end} end,close=function() end}
    Script={Load=function(f) if f=="lua/dkjson.lua" then assert(loadstring(dk))() elseif f=="lua/siegex/ServerConfig.lua" then assert(loadstring(sc))() end end}
    function PrecacheAsset(p) return p end function AddMixinNetworkVars() end ScriptActor={} Jetpack={OnDestroy=function() end,OnInitialized=function() end}
    function class(n) _G[n]={} return function() end end SiegeXLifetime={}
    function ientitylist(t) return ipairs(t) end
    Shared.GetEntitiesWithClassname=function(c) local r={} for _,i in ipairs(items) do if i.class==c then r[#r+1]=i end end return r end
    function make(map,at,mine) local c=map=="siegejumppackdrop" and "SiegeJumpPackDrop" or "SiegeNinjaCloakDrop"
      local i=setmetatable({class=c,at=at,map=mine},{__index=_G[c]}) function i:GetIsMapEntity() return self.map end function i:SetMapEntity() self.map=true end function i:GetOrigin() return self.at end function i:GetAngles() return {} end
      items[#items+1]=i return i end
    Server.CreateEntity=function(map,v) return make(map,v.origin) end
    function DestroyEntity(i) for k,v in ipairs(items) do if v==i then table.remove(items,k) break end end i:OnDestroy() end
    NS2Gamerules={OnMapPostLoad=function() end,ResetGame=function() end}""")
    for f in ("CloakDrop", "Drop"):
        s = read("siegex/%s.lua" % f).replace("\r\n", "\n"); n = "SiegeNinjaCloakDrop" if f == "CloakDrop" else "SiegeJumpPackDrop"
        body = s[s.index("function %s:OnDestroy()" % n):]; body = body[:body.index("\nend\n") + 5]
        l.execute("%s={kMapName='%s'}\n%s" % (n, n.lower(), body))
    l.execute(read("sg_Config.lua")); l.execute(read("siegex/Refill.lua")); l.execute(read("siegex/ServerTimes.lua"))
    for map, at in own: l.execute("make('%s',Vector(%s,0,0),true)" % (map, at))
    l.execute("rules=setmetatable({FrontDoorTime=240,SiegeDoorTime=960,SuddenDeathTime=1260},{__index=NS2Gamerules}) rules:OnMapPostLoad() SiegeXApplyServerTimes(rules) SiegeXServerConfig.mapReady() hooks.UpdateServer()")
    return l
def lie(l):
    """Kind, x and height; a cloak from the file lies 0.1 above the floor."""
    out = []
    for v in l.globals()["items"].values():
        kind = v["class"][5:9]; mine = v.sxSpawn is not None and v.sxSpawn.server
        assert not mine or abs(v.at.y - (0.1 if kind == "Ninj" else 0)) < 1e-6, (kind, v.at.y)
        out.append((kind, v.at.x, 0 if mine else v.at.y))
    return sorted(out)
def take(l, x): l.execute("for _,i in ipairs(items) do if i.at.x==%s then DestroyEntity(i) return end end error('nothing there')" % x)
def wait(l, t): l.execute("for i=1,%d do now=now+.5 hooks.UpdateServer() end" % (t * 2))
said = lambda l: "\n".join(l.globals().said.values())
entry = {"suddenDeath": 25, "ninjaCloaks": [{"at": [1, 1.6, 0], "respawn": 90}, [2, 0, 0]], "jumpPacks": [{"at": [3, 0, 0], "respawn": 5}, {"at": [4, 0, 0], "respawn": False}]}
l = world(entry); every = [("Jump", 3, 0), ("Jump", 4, 0), ("Ninj", 1, 0), ("Ninj", 2, 0)]
assert lie(l) == every and "ninjaCloaks placed 2" in said(l) and "jumpPacks placed 2" in said(l) and "gnored" not in said(l) and l.globals().rules.SuddenDeathTime == 1500, said(l)
for x in (1, 2, 3, 4): take(l, x)
assert lie(l) == []; wait(l, 6); assert lie(l) == [every[0]]; wait(l, 56); assert lie(l) == [every[0], every[3]]; wait(l, 30); assert lie(l) == [every[0], every[2], every[3]]
wait(l, 600); assert ("Jump", 4, 0) not in lie(l); l.execute("rules:ResetGame()"); assert lie(l) == every
take(l, 3); l.execute("rules:ResetGame()"); assert lie(l) == every                 # not two in one place
# On top of the map's own, whose cloak keeps its 60 seconds.
l = world({"jumpPacks": [9, 0, 0]}, own=[("siegeninjacloakdrop", 50), ("siegejumppackdrop", 60)]); assert lie(l) == [("Jump", 9, 0), ("Jump", 60, 0), ("Ninj", 50, 0)]
take(l, 50); wait(l, 59); assert len(lie(l)) == 2; wait(l, 2); assert len(lie(l)) == 3
# Reload: the old ones stay until the next round, then only the new ones are there; the map's own stay.
l.globals().file = json.dumps({"maps": {"my_map": {"ninjaCloaks": {"at": [7, 0, 0]}}}}); l.execute("hooks.Console_sx_reload()"); assert "From the next round: my_map" in said(l) and len(lie(l)) == 3
l.execute("SiegeXServerConfig.nextRound(rules) rules:ResetGame() SiegeXServerConfig.mapReady() hooks.UpdateServer()"); assert lie(l) == [("Jump", 60, 0), ("Ninj", 7, 0), ("Ninj", 50, 0)]
# No floor, a map with its own pack code, mistakes: each costs only itself.
l = world({"jumpPacks": [[950, 0, 0], [3, 50, 0], [5, 0, 0]]}); assert lie(l) == [("Jump", 5, 0)] and said(l).count("not placed, no floor") == 2
l = world({"jumpPacks": [[3, 0, 0], [4, 0, 0]], "ninjaCloaks": [[5, 0, 0]]}, packs=False); assert lie(l) == [("Ninj", 5, 0)] and said(l).count("its own jump pack code") == 1
for bad in ([1, 2], "x", {"at": [1, 2]}, {"at": [6, 0, 0], "respawn": 0}, {"at": [6, 0, 0], "respawn": True}, {"at": [6, 0, 0], "respawn": "60"}, {"at": [6, 0, 0], "delay": 5}, 7):
    l = world({"front": 4, "ninjaCloaks": [bad, [5, 0, 0]]}); assert lie(l) == [("Ninj", 5, 0)] and "gnored" in said(l), (bad, said(l), lie(l))
for bad in ("x", 5, True, {"a": [1, 0, 0]}): l = world({"jumpPacks": bad}); assert lie(l) == [] and "gnored" in said(l), bad
assert lie(world({"jumpPacks": []})) == [] and len(lie(world({"jumpPacks": [[i, 0, 0] for i in range(1, 61)]}))) == 50 and lie(world({})) == []
print("Pickups from SiegeX.json: placing, respawn times, one a round, resets, reload, floor, mistakes passed")
