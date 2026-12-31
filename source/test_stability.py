"""SiegeX lifecycle checks using real mod functions and mock Spark handles."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime

root = Path(__file__).resolve().parents[1] / "output/lua"
def source(name, start=None, stop=None):
    text = (root / (name + ".lua")).read_text(encoding="utf-8-sig")
    i = text.index(start) if start else 0
    return text[i:text.index(stop, i) if stop else None]

lua = LuaRuntime()
for file in root.rglob("*.lua"):
    lua.compile(file.read_text(encoding="utf-8-sig"), name=str(file))

lua.execute("""
handles={}
function noop() end
Shared={GetEntity=function(id) return handles[id] end,Message=noop}
Server={GetOwner=function(p) return p.owner end}
""")
lua.execute(source("siegex/Lifetime"))
lua.execute("""
life=SiegeXLifetime
owner={GetControllingPlayer=function(self) return self.player end}
function marine()
    return {GetId=function() return 5 end, GetTeamNumber=function() return 1 end,
            GetMapName=function() return "marine" end, owner=owner}
end
local old=marine()
owner.player=old handles[5]=old
local drop={GetIsValidRecipient=function() return true end, AddTimedCallback=noop}
life.deferUse(drop,old)
handles[5]=marine()
assert(not life.recipient(drop))
handles[5]=old
life.deferUse(drop,old)
owner.player=nil
assert(not life.recipient(drop))
owner.player=old
life.deferUse(drop,old)
assert(life.recipient(drop)==old and not life.recipient(drop))
old.Replace=function()
    handles[5]=marine()
    owner.player=handles[5]
    error("late post-replacement hook")
end
assert(life.replace(old,"marine",1)==handles[5])
owner.player=old handles[5]=old
assert(not life.replace(old,"exo",1))
NS2Gamerules={ResetGame=function(self,n) self.ran=n end}
SiegeXPractice={reset=function() error("failed restoration") end}
function sync(self) self.synced=true end
FuncDoor={}
""")
lua.execute(source("sg_NS2Gamerules","local reset = NS2Gamerules.ResetGame","local function test(command"))
lua.execute(source("sg_FuncDoor","function FuncDoor:SyncPhysicsModel()", "-- The door's pathing obstacle"))
lua.execute(source("siegex/precombat/Server","local function restoreWeapons","-- A place next to the team") + """
local detached={GetParent=noop}
handles[1]=detached handles[2]={GetParent=noop}
handles[3]={GetParent=function() return owner end}
local p={}
restoreWeapons(p,{stored={{id=1,entity=detached},{id=2,entity=detached},{id=3,entity=handles[3]}}})
assert(#p.storedWeaponsIds==1 and p.storedWeaponsIds[1]==1)
restoreWeapons(p,{stored={{id=2,entity=detached}}})
assert(not p.storedWeaponsIds)
NS2Gamerules:ResetGame(77)
assert(NS2Gamerules.ran==77 and NS2Gamerules.synced and NS2Gamerules.siegeDoors==false)
local door={GetPhysicsModel=function() return {} end, MarkPhysicsDirty=function(d) d.dirty=true end,
            OnUpdatePhysics=function(d) assert(d.dirty) d.updated=true end}
FuncDoor.SyncPhysicsModel(door)
assert(door.updated)
""")

lua = LuaRuntime()
lua.execute("""
function noop() end
clock=0
hooks={}
Event={Hook=function(key,fn) hooks[key]=fn end}
Script={Load=noop}
Client={}
Shared={GetTime=function() return clock end,Message=noop,GetEntitiesWithClassname=function() return entities end}
ientitylist=ipairs
kSiegeConfig={}
entities={{worldToObjCoords=true,GetBlocksInfestation=function() return true end,
    GetId=function() return 7 end,GetIsPointInside=function() return true end}}
count=0
Infestation={Initialize=noop,GenerateBlobs=function(p) p.blobCoords={{origin=1}} end,
    SetCoords=function(p) assert(not p.destroyed) count=count+1 end}
""")
lua.execute(source("siegex/Lifetime"))
lua.execute(source("sg_InfestationBlock"))
lua.execute("""
hooks.UpdateClient()
local patches={}
for i=1,15 do
    local p=setmetatable({coords={}},{__index=Infestation})
    patches[i]=p
    p:Initialize() p:GenerateBlobs()
    assert(#p.blobCoords==0)
end
patches[15].destroyed=true
entities={} SiegeXMaidRevision=1
for i=1,14 do
    hooks.UpdateClient()
    assert(count==i and not SiegeGetInfestationBlocked(1))
end
hooks.UpdateClient() assert(count==14)
life=SiegeXLifetime
P={}
released={}
function releaseMock(id)
    released[id]=(released[id] or 0)+1
    if id==1 then error("bad handle") end
end
Client.DestroyRenderModel=releaseMock
Client.DestroyRenderLight=releaseMock
Client.DestroySoundEffect=releaseMock
""")
client = "siegex/precombat/Client"
lua.execute(source(client,"local function removeLights","-- One reliable snapshot") +
            source(client,"function P.hide(room)",'Event.Hook("ClientDisconnected"') + """
clearShields=noop clearEnding=noop
local room={meshes={1,2},padEffects={{inside=false,light=3}}}
P.clearExit=function() end
P.hide({}) P.hide(room) P.hide(room)
for i=1,3 do assert(released[i]==1) end
kHumSound="hum"
ShieldGenerator={OnDestroy=function(self) self.done=true end}
Shared.GetSoundIndex=function() return 1 end
function Client.CreateSoundEffect()
    latest={GetIsPlaying=function(s)return not s.dead end,SetParent=noop,SetPositional=noop,Start=noop,Stop=noop,
            SetVolume=function() if fail then error("setup failed") end end}
    return latest
end
function generator()
    return setmetatable({GetId=function() return 10 end,GetIsAlive=function() return true end,
           GetIsBuilt=function() return true end},{__index=ShieldGenerator})
end
""")
lua.execute(source("siegex/defenses/ShieldGenerator","if Client and kHumSound","-- Is this point inside the range"))
lua.execute("""
local a,b=generator(),generator()
entities={a} fail=true
hooks.UpdateClient() assert(released[latest]==1)
fail=false clock=1 hooks.UpdateClient()
local first=latest
assert(not released[first])
entities={b} clock=2 hooks.UpdateClient()
assert(released[first]==1 and first~=latest)
a:OnDestroy() assert(a.done and not released[latest])
local stopped=latest clock=2.5 hooks.UpdateClient() assert(latest==stopped)
stopped.dead=true clock=3 hooks.UpdateClient()
assert(released[stopped]==1 and latest~=stopped and not released[latest])
hooks.ClientDisconnected() b:OnDestroy()
assert(b.done and released[latest]==1)
""")
print("Lua compilation, player handoffs, pickups, Exo gear, reset, door physics, infestation, room and shield cleanup passed")

# Expired sound wrappers can remain non-nil. Avoid writes after expiry,
# including when one phase runs for hundreds of client frames.
lua.execute("""
W={phase=function()return 0,phase,2 end,override=function()return "water" end,
   duration=function()return 4 end,height=function()return 1 end}
Vector=noop Coords={GetTranslation=noop}
created=0 writes=0
function Client.CreateSoundEffect()
    created=created+1
    latest={Start=function(s)s.started=true end,SetPositional=noop,SetCoords=noop,Stop=noop,
        GetIsPlaying=function(s)return s.started and not s.dead end,
        SetVolume=function(s,v)assert(s.started and not s.dead) writes=writes+1
            if reject then error("invalid handle") end end}
    return latest
end
"""+source("siegex/water/Pool","local function renderer","Event.Hook(\"UpdateClient\"")+"""
local pool={actionVolume=100,GetOrigin=function()return {x=0,z=0}end}
local update=renderer(pool)
phase="drain"
for i=1,120 do update(i/120) end
assert(created==1 and writes==1)
latest.dead=true
for i=121,360 do update(i/120) end
assert(created==1 and writes==1 and released[latest]==1)
phase="fill" reject=true
for i=361,480 do update(i/120) end
assert(created==2 and writes==2 and released[latest]==1)
pool.sxClear() assert(released[latest]==1)
"""+source(client,"local function updateAmbience","local function interior")+"""
local a=Client.CreateSoundEffect() a:Start()
local room={ambience={{sound=a,far=10,volume=1,pos=0}}}
local player={GetEyePos=function() return setmetatable({},{__sub=function()
    return {GetLength=function()return 0 end} end}) end}
updateAmbience(room,player) updateAmbience(room,player)
assert(#room.ambience==0 and writes==3 and released[a]==1)
""")
print("Sound expiry, phase change, volume throttling and failed ambience cleanup passed")
