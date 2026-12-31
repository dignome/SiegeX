"""The alien bot commander's forward tunnels: a push through six rooms with the game's own tunnel manager and entrances.
Arguments: the game's ns2/lua folder, the lua folder of TEH's siege pack."""
import re, sys
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root = Path(__file__).resolve().parents[1] / "output/lua"; game, teh = Path(sys.argv[1]), Path(sys.argv[2])
read = lambda p: p.read_text(encoding="utf-8-sig", errors="replace").replace("\r\n", "\n")
def fn(p, name): m = re.search(r"^( *)function " + re.escape(name) + r"\(.*?^\1end\b", read(p), re.M | re.S); assert m, name; return m.group()
def world(max_by_hives=True, **cfg):
    lua = LuaRuntime(); lua.execute("""
V={} V.__index=V function Vector(x,y,z) return setmetatable({x=x,y=y,z=z},V) end V.__sub=function(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end V.__add=function(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end
V.__div=function(a,n) return Vector(a.x/n,a.y/n,a.z/n) end function V:GetLength() return math.sqrt(self.x^2+self.y^2+self.z^2) end function V:GetLengthXZ() return math.sqrt(self.x^2+self.z^2) end
Server={} now=0 log={} Shared={GetTime=function() return now end,GetMapName=function() return 'x' end,GetEntity=function(id) return ents[id] end,Message=function(m) if m:find('retrying') then error(m) end end}
Entity={invalidId=-1} ents={} nextId=1 kTeam2Index=2 function GetEnemyTeamNumber(n) return 3-n end
local n=0 kTechId=setmetatable({None=0},{__index=function(t,k) n=n+1 rawset(t,k,1000+n) return 1000+n end}) for i,k in ipairs({'EntryOne','EntryTwo','EntryThree','EntryFour','ExitOne','ExitTwo','ExitThree','ExitFour'}) do kTechId['BuildTunnel'..k]=i end
kTechDataCostKey='c' function LookupTechData(t,k,d) return k=='c' and (t==kTechId.TunnelRelocate and 5 or 7) or d end function GetCostForTech() return 7 end function EnumToString(_,t) return tostring(t) end
E={} E.__index=E function E:GetId() return self.id end function E:GetOrigin() return self.pos end function E:GetIsAlive() return self.alive end function E:isa(c) return self.class==c or c=='Player' and self.class=='Onos' end
function E:GetTeamNumber() return self.team end function E:GetIsBuilt() return self.built end function E:GetLocationName() return room(self.pos) end function E:GetIsConnected() return self.built and self.otherEntranceId~=-1 end
function room(p) return p.x<30 and 'Hive Room' or 'Room '..math.floor((p.x+20)/40) end function GetLocationForPoint(p) return {GetName=function() return room(p) end} end
TunnelEntrance=setmetatable({kMapName='t'},{__index=E}) TunnelEntrance.__index=TunnelEntrance
function make(class,x,team) local e=setmetatable({class=class,pos=Vector(x,class=='Hive' and 2.5 or 0,0),team=team or 2,alive=true,built=true,id=nextId,otherEntranceId=-1},class=='TunnelEntrance' and TunnelEntrance or E) ents[nextId]=e nextId=nextId+1 return e end
function CreateEntity(_,p) local e=make('TunnelEntrance',p.x) e.built=false e.born=now e.pos=p return e end
function TunnelEntrance:Kill() self.alive=false if not self.killWithoutCollapse then collapsed=(collapsed or 0)+1 end self:SetOtherEntrance(nil) self.gone=now+15 end
function GetTeamBrain() return {RemoveTunnelQueue=function() end} end
function GetEntitiesForTeam(c,t) local l={} for i=1,nextId-1 do local e=ents[i] if e and e.team==t and (e:isa(c)) then l[#l+1]=e end end return l end
function GetEntitiesForTeamWithinRange(c,t,p,r) local l={} for _,e in ipairs(GetEntitiesForTeam(c,t)) do if (e.pos-p):GetLength()<=r then l[#l+1]=e end end return l end
Pathing={GetClosestPoint=function(p) return Vector(p.x,0,p.z) end,GetPathPoints=function(a,b,l) for i=0,4 do l[#l+1]=a+Vector((b.x-a.x)*i/4,0,(b.z-a.z)*i/4) end return true end} function PointArray() return {} end
function GetIsPointOnInfestation() return true end function GetRandomBuildPosition(_,p,r) if noSpot then return end return Vector(p.x+r*.6,0,p.z+3) end
kStructureSnapRadius=4 function GetIsBuildLegal(t,p) assert(t==kTechId.TunnelRelocate) return not illegal,p end
res=500 hiveCount=3 team={GetTeamNumber=function() return 2 end,GetTechTree=function() return tree end,GetTeamResources=function() return res end,AddTeamResources=function(_,v) res=res+v end}
tree={GetTechNode=function(_,t) return {GetAvailable=function() if t<9 then return (manager:GetTechAllowed(t)) end return true end} end}
AlienTunnelManager={tunnelEntIdToIndex={},numTunnels=0,GetTeamNumber=function() return 2 end} manager=AlienTunnelManager for _,k in ipairs({'One','Two','Three','Four'}) do manager['entry'..k],manager['exit'..k]=-1,-1 end
info={GetTunnelManager=function() return manager end,GetNumCapturedTechPoints=function() return hiveCount end,GetTeamResources=function() return res end} function GetTeamInfoEntity() return info end
rules={GetGameStarted=function() return true end,GetGameStartTime=function() return 0 end,GetTeam2=function() return team end,GetFrontDoorsOpen=function() return true end} function GetGamerules() return rules end function SiegeXBotPhase() return true,false,false end
com={} brain={ExecuteTechId=function(_,c,t,p) if t<9 then if not manager:GetTechAllowed(t) then return false end manager:CreateTunnelEntrance(p,t) res=res-7 return true end make(t==kTechId.Crag and 'Crag' or 'Whip',p.x) return true end}
SiegeXBotDebug={note=function(_,m) log[#log+1]=m end} SiegeXAlienBots={brain=function() return brain end,commander=function() return com,brain end,practice=function() return false end,blocked=function() return false end,IsInArcRange=function() return arc end,onUpdate=function(f) tick=f end}
kSiegeConfig={botAlienFrontMin=40,botAlienFrontHold=10}
""")
    for k, v in cfg.items(): lua.globals().kSiegeConfig[k] = v
    m = read(game / "AlienTunnelManager.lua"); lua.execute(m[m.index("local buttonIndexToNetVarMap"):m.index("function AlienTunnelManager:OnEntityChange")] + "\n" + fn(game / "AlienTunnelManager.lua", "AlienTunnelManager:OnEntityChange"))
    lua.execute("kMaxTunnelCount={2,3,4,4}\n" + read(teh / "CNBalance/AlienTunnelManager.lua"))
    t = teh / "CNBalance/Structures/Alien/TunnelEntrance.lua"
    for n in ("GetOtherEntrance", "SetOtherEntrance", "KillWithoutCollapse"): lua.execute(fn(t, "TunnelEntrance:" + n))
    lua.execute((root / "siegex/alien/Front.lua").read_text())
    lua.execute("""
make('Hive',0) make('CommandStation',400,1) squad={make('Onos',0),make('Onos',1),make('Onos',2)}
function run(s) for _=1,s do now=now+1 for id,e in pairs(ents) do if e.born and not e.built and e.alive and now-e.born>=12 then e.built=true end if e.gone and now>=e.gone then manager:OnEntityChange(id) ents[id]=nil end end tick() end end
function go(x,s) for i,o in ipairs(squad) do o.pos=Vector(x+i,0,0) end run(s) end
function ends() local home,far=0,{} for _,e in ipairs(GetEntitiesForTeam('TunnelEntrance',2)) do if e.alive then local o=e:GetOtherEntrance() if e.pos.x<40 then home=home+1 else far[#far+1]=string.format('%d%s',math.floor((e.pos.x+20)/40),o and o.alive and o.pos.x<40 and '' or '?') end end end table.sort(far) return home..':'..table.concat(far,' ') end
function is(want) local got=ends() if got~=want then error(got..' instead of '..want..'\\n'..table.concat(log,'\\n'),2) end end
function has(text) for i=#log,1,-1 do if log[i]:find(text,1,true) then return true end end error('not in the log: '..text..'\\n'..table.concat(log,'\\n'),2) end""")
    return lua
w = world(); w.execute("""
for i=2,5 do go(i*40,150) end is('4:2 3 4 5')                                   -- four rooms, four tunnels
go(240,150) is('4:3 4 5 6') has('oldest tunnel exit from Room 2 to Room 6')      -- the fifth: the oldest moves, all entrances stay
go(280,150) is('4:4 5 6 7') assert(not collapsed)
-- Lost: back to the room before, whose exit still stands.
local m={} for i=1,5 do m[i]=make('Onos',281+i,1) end go(284,30) has('falls back to Room 6') for _,e in ipairs(m) do e.alive=false end
go(240,60) is('4:4 5 6 7')
go(320,150) is('4:5 6 7 8')""")
# No place, not legal or no resources at the new front: nothing is given up, and it is tried again.
for bad in ("noSpot", "illegal", "arc"):
    w = world(); w.execute("for i=2,5 do go(i*40,150) end")
    if bad == "arc": w.execute("local old=squad go(240,40) arc=true is('4:3 4 5 6')"); continue
    w.execute(f"{bad}=true go(240,100) is('4:2 3 4 5') has('no spot found') {bad}=false go(240,40) is('4:3 4 5 6')")
world().execute("for i=2,5 do go(i*40,150) end res=3 go(240,100) is('4:2 3 4 5') res=100 go(240,40) is('4:3 4 5 6')")
# One hive: two tunnels only. The exit to fall back to stays, the older one moves.
world().execute("hiveCount=1 go(80,150) go(120,150) is('2:2 3') go(160,150) is('2:3 4') go(200,150) is('2:4 5')")
# Three of the team's tunnels are not ours, by the hive and elsewhere: they are never taken, nor is the only one of ours.
w = world(); w.execute("""for i=1,3 do local a=manager:CreateTunnelEntrance(Vector(10+i,0,0),i) a.built=true local b=manager:CreateTunnelEntrance(Vector(500,0,i*30),i+4) b.built=true end
go(80,150) is('4:13 13 13 2') go(120,150) is('4:13 13 13 2') has('none can be moved') """)
# A new hive by an exit makes it a base end.
world().execute("for i=2,5 do go(i*40,150) end make('Hive',80) go(240,150) is('4:2 4 5 6')")
# Switched off, and the siege room, which spares the current front.
world(botAlienFrontTunnelMove=False).execute("for i=2,6 do go(i*40,150) end is('4:2 3 4 5')")
world().execute("for i=2,5 do go(i*40,150) end SiegeXAlienBots.AlienTunnelTo(com,brain,team,GetEntitiesForTeam('Hive',2),now,{point=Vector(320,0,0),room='Siege',what='in ',key='SiegeTunnel',recycle=true,allowArcRange=true}) run(20) is('4:3 4 5 8') assert(not collapsed)")
# The front in a room of the same name as the hives' (sg_cave), 65 m off: only the map's own forward position gets its tunnel, once, and no other tunnel within the room.
for own in (True, False):
    w = world(); w.execute("function room(p) return 'Alien Side' end kSiegeConfig.botAlienTunnelMinApart=40 AlienCommanderBrain={ExecuteTechId=brain.ExecuteTechId} SiegeXAlienBots.active=function() return true end")
    if own: w.execute("kSiegeConfig.botAlienFrontSpot={x={65,0,0}}")
    w.execute((root / "siegex/alien/TunnelRooms.lua").read_text()); w.execute("brain.ExecuteTechId=AlienCommanderBrain.ExecuteTechId com.isa=function() return true end com.GetTeamNumber=function() return 2 end go(65,200)")
    w.execute("local n=0 for _,e in ipairs(GetEntitiesForTeam('TunnelEntrance',2)) do if e.alive and e.pos.x>40 then n=n+1 end end assert(n==%d,n..table.concat(log,'\\n'))" % own)
    w.execute("local p=A or SiegeXAlienBots assert(p.frontPoint and p.frontPoint() and not p.frontTunnel)")
# The front moves up though nothing can be walked to (the hive room closed): straight lines, never mixed with a walk. The tunnel comes first there.
w = world(); w.execute("""frontOnFoot=true Pathing.GetPathPoints=function(a,b,l) if b.x>100 or shut then return false end l[1]=a l[2]=b return true end
kSiegeConfig.botAlienFrontSpot={x={85,0,0}} order={} local old=brain.ExecuteTechId brain.ExecuteTechId=function(b,c,t,p) order[#order+1]=t return old(b,c,t,p) end
go(85,60) is('1:2') shut=true order={} go(92,60) is('1:2') go(120,100) has('takes Room 3 as its forward position') is('2:2 3') assert(order[#order]~=nil)
local n for i,t in ipairs(order) do if t~=kTechId.Contamination and not n then n=t end end assert(n and n<9,'not the tunnel first')""")
# A place that would close a passage is not taken; not known yet is no too.
# The marines' front at 160. While it stands, a room behind it (reached through a tunnel, say) is no position. Once it is lost and the aliens are there it
# is the next one, contaminated until the tunnel is mature, and nothing further on comes before that tunnel.
w = world(); w.execute("""local new=Vector function Vector(x,y,z) if type(x)=='table' then return new(x.x,x.y,x.z) end return new(x,y,z) end stands=true SiegeXAlienBots.marineFront=function() return Vector(160,0,0),stands end TunnelEntrance.GetIsInfested=function(s) return s.mature end
local old=brain.ExecuteTechId brain.ExecuteTechId=function(b,c,t,p) if t==kTechId.Contamination then spread=(spread or 0)+1 last={now,p.x} return true end return old(b,c,t,p) end
GetIsPointOnInfestation=function(p) if p.x<130 then return true end if last and now-last[1]<22 and math.abs(p.x-last[2])<12 then return true end for _,t in ipairs(GetEntitiesForTeam('TunnelEntrance',2)) do if t.mature and t.alive and math.abs(t.pos.x-p.x)<8 then return true end end return false end
go(80,60) is('1:2') go(300,60) is('1:2') for _,l in ipairs(log) do assert(not l:find('takes Room 8',1,true)) end
marine={make('Onos',160,1),make('Onos',160,1),make('Onos',160,1)} stands=false go(158,30) is('1:2') for _,m in ipairs(marine) do m.alive=false end spread=0
go(158,14) has('takes Room 4 as its forward position') has('contaminates its new forward position in Room 4') assert(spread>=1)
go(300,16) for _,l in ipairs(log) do assert(not l:find('takes Room 8',1,true)) end go(158,45) is('2:2 4') local n=spread run(30) assert(spread>n) for _,t in ipairs(GetEntitiesForTeam('TunnelEntrance',2)) do t.mature=true end n=spread run(40) assert(spread==n)
go(300,30) has('takes Room 8 as its forward position')""")
for answer in ("false", "nil"):
    w = world(); w.execute("SiegeXAlienBots.leavesPassage=function(_,p) if p.x>50 and not fine then return %s end return true end go(80,100) is('1:') fine=true go(80,60) is('1:2')" % answer)
# The map's own position in ARC range of a siege room and 36 m from a hive (sg_siege2k4): taken all the same, before the doors open and without an alien there, with its tunnel.
w = world(); w.execute("""arc=true opened=false rules.GetFrontDoorsOpen=function() return opened end function SiegeXBotPhase() return opened,false,false end
kSiegeConfig.botAlienFrontSpot={x={36,0,0}} team.sxStagedFront=nil go(0,90) has('put down a Crag at the forward position in Room 1') has('put down the forward end of the tunnel at the forward position') opened=true go(0,20) assert(SiegeXAlienBots.frontPoint().x==36)
local at36=0 for _,e in ipairs(GetEntitiesForTeam('TunnelEntrance',2)) do if e.alive and e.pos.x>30 then at36=at36+1 end end assert(at36==1,at36)""")
# An entrance in a hive's room but 43 m from the hive is a base end: its other end goes to the front, no second base end is asked for.
w = world(); w.execute("""function room(p) return p.x<50 and 'Hive Room' or 'Room '..math.floor((p.x+20)/40) end local a=manager:CreateTunnelEntrance(Vector(43,0,0),1) a.built=true
go(120,60) local o=a:GetOtherEntrance() assert(o and o.pos.x>110) local n=0 for _,e in ipairs(GetEntitiesForTeam('TunnelEntrance',2)) do n=n+1 end assert(n==2,n)""")
# A tunnel of the commander's own that is refused three times is left alone for a minute.
w = world(); w.execute("AlienCommanderBrain={ExecuteTechId=function() return true end} SiegeXAlienBots.active=function() return true end com.isa=function() return true end com.GetTeamNumber=function() return 2 end")
w.execute((root / "siegex/alien/TunnelRooms.lua").read_text())
w.execute("""local a=manager:CreateTunnelEntrance(Vector(5,0,0),1) a.built=true local A=SiegeXAlienBots for i=1,3 do assert(not A.tunnelMuted(5)) assert(AlienCommanderBrain:ExecuteTechId(com,5,Vector(9,0,0))==false) now=now+4 end
assert(A.tunnelMuted(5) and not A.tunnelMuted(6)) assert(AlienCommanderBrain:ExecuteTechId(com,5,Vector(120,0,0))) now=now+61 assert(not A.tunnelMuted(5))""")
# An entrance moved out of ARC range to the resource room, 69 m from the hive, is a home end (sg_geeksiege_v332): its other end goes to the front.
for known in (True, False):
    w = world(); w.execute("function room(p) return p.x<30 and 'Hive Room' or p.x<80 and 'Res' or 'Room '..math.floor((p.x+20)/40) end SiegeXAlienBots.IsHomeRoom=%s local a=manager:CreateTunnelEntrance(Vector(69,0,0),1) a.built=true go(160,90) local o=a:GetOtherEntrance() homeEnd=o and o.pos.x or 0" % ("function(_,p) return p.x<80 end" if known else "nil"))
    assert (w.globals().homeEnd > 140) == known, w.globals().homeEnd
# What the siege room could shoot goes to the part of the hive room it cannot reach; the forward end is left alone; with no such part, or switched off, away from the hives as before.
def hive_room(reach, setting="nil", more=""):
    w = world(); w.execute("""V.__mul=function(a,n) return Vector(a.x*n,a.y*n,a.z*n) end REACH=%d function SiegeXArcSiegeReach() return REACH end ARC={kFireRange=26} kSiegeConfig.botSiegeSafeHiveRoom=%s kSiegeConfig.botAlienTunnelMinApart=40
function room(p) return p.x<-12 and 'Siege Room' or p.x<30 and 'Hive Room' or p.x<100 and 'Res' or 'Front' end local loc={GetId=function() return 'S' end,GetName=function() return 'Siege Room' end,GetOrigin=function() return Vector(-20,0,0) end,GetIsPointInside=function(_,p) return room(p)=='Siege Room' and p.x>=-24 and math.abs(p.z)<8 end}
ents.S=loc function GetLocations() return {loc} end GetRandomBuildPosition=function(_,p,r) return Vector(p.x,0,p.z) end math.randomseed(3)
for i=1,3 do make('Harvester',70+i) end local A=SiegeXAlienBots A.IsInArcRange=nil A.IsSiegeRoomName=function(n) return n=='Siege Room' end local ups={} A.onUpdate=function(f) ups[#ups+1]=f end tick=function() for _,f in ipairs(ups) do f() end end A.active=function() return true end
com.isa=function(_,c) return c=='AlienCommander' end com.GetTeamNumber=function() return 2 end local stock=brain.ExecuteTechId AlienCommanderBrain={ExecuteTechId=function(_,c,t,p) if t==kTechId.Shell then shells=shells or {} shells[#shells+1]=p.x return true end return stock(_,c,t,p) end}""" % (reach, setting))
    for f in ("TunnelRooms", "SiegeSafe"): w.execute(read(root / f"siegex/alien/{f}.lua"))
    w.execute("brain.ExecuteTechId=AlienCommanderBrain.ExecuteTechId local A=SiegeXAlienBots for i=1,500 do if A.siegeFloorPending() then A.advanceSiegeFloor() end end assert(#A.GetSiegeFloor()>0)"); w.execute(read(root / "siegex/alien/Front.lua"))
    w.execute("for i=1,6 do brain:ExecuteTechId(com,kTechId.Shell,Vector(-6,0,0)) end low,high=1000,-1000 for _,x in ipairs(shells) do low,high=math.min(low,x),math.max(high,x) end go(160,90) for _,e in ipairs(GetEntitiesForTeam('TunnelEntrance',2)) do if e.pos.x<100 then home=e.pos.x linked=e:GetOtherEntrance()~=nil else far=e.pos.x end end")
    w.execute(more); g = w.globals(); return g.low, g.high, g.home, g.linked, g.far
low, high, home, linked, far = hive_room(15); assert low > 2 and high < 30 and 2 < home < 30 and linked and far > 150, (low, high, home, linked, far)
for args in ((60, "nil"), (15, "false")):
    low, high, home, linked, far = hive_room(*args); assert low > 60 and home > 60 and linked and far > 150, (args, low, high, home, linked, far)
# A siege room with a range of its own (arcRangeRooms): what is safe goes by that one, and is looked up again when it changes.
hive_room(60, more="""local A=SiegeXAlienBots assert(A.IsInArcRange(Vector(20,0,0))) local own=15 function SiegeXArcReachIn(n) assert(n=='Siege Room') return own end function SiegeXArcReachKey() return tostring(own) end
assert(not A.IsInArcRange(Vector(20,0,0)) and A.IsInArcRange(Vector(-2,0,0))) own=40 assert(A.IsInArcRange(Vector(20,0,0)))""")
# The game refuses most places in the hive room without a word (sg_sorrow_siege): only accepted ones are ordered, and between two orders the search goes on.
hive_room(15, more="""local A,legal=SiegeXAlienBots,false function GetCommanderPickTarget(_,p) return {fraction=.5,endPoint=Vector(p.x,p.y-(roof or 1.71),p.z)} end function GetIsBuildLegal(t,p) return legal and legal(p),p end
for _,e in pairs(ents) do if e.class=='TunnelEntrance' then e.alive=false end end A.commander=function() return com end
local asked={} brain.ExecuteTechId=nil local old=manager.CreateTunnelEntrance manager.CreateTunnelEntrance=function(_,p) asked[#asked+1]=p end manager.GetTechAllowed=function() return true end
local entry=kTechId.BuildTunnelEntryTwo local function order() AlienCommanderBrain:ExecuteTechId(com,entry,Vector(-6,0,0)) end local function wait(s) for i=1,s*2 do now=now+.5 tick() end end
order() assert(#asked==0) wait(4) legal=function(p) return p.x>2 and p.x<30 end wait(2) roof=-3 order() assert(#asked==0) roof=nil wait(1) order() assert(#asked==1 and legal(asked[1]))   -- over the floor as the game gives it; a roof over it is none
-- Nothing in the hive room for a while: the resource room.
asked={} legal=function(p) return p.x>60 end order() wait(4) order() assert(#asked==0) wait(10) order() assert(#asked==1 and asked[1].x>60 and asked[1].x<100)""")
# sg_bumrush (2026-12-30): the game's search finds nothing under the resource room's low ceiling, and the hive room is full. The floor beside the harvesters
# is gone through square by square; a free place 1.6 m wide is found. With none at all the bot's own spot is used, and the look at passages never drops an order.
for room_free in (True, False):
    hive_room(15, more="""local A,free=SiegeXAlienBots,%s for _,e in pairs(ents) do if e.class=='TunnelEntrance' then e.pos=Vector(300,0,0) end end A.commander=function() return com end
CollisionRep={} PhysicsMask={} EntityFilterAll=function() end kTechDataRequiresInfestation='i' Shared.TraceRay=function(a) return {fraction=.5,endPoint=Vector(a.x,0,a.z),normal={y=1}} end Shared.CollideCapsule=function(p) return not (free and math.abs(p.x-66)<.8 and math.abs(p.z)<.8) end
GetRandomBuildPosition=function() end function GetCommanderPickTarget(_,p) return {fraction=.5,endPoint=Vector(p.x,p.y-1.1,p.z)} end function GetIsBuildLegal(t,p) return true,p end
looks=0 A.leavesPassage=function(_,p,atOnce) looks=looks+1 if atOnce or looks%%3==0 then return true end end
local asked={} manager.CreateTunnelEntrance=function(_,p) asked[#asked+1]=p end manager.GetTechAllowed=function() return true end local t0=now
while #asked==0 and now-t0<60 do AlienCommanderBrain:ExecuteTechId(com,kTechId.BuildTunnelEntryTwo,Vector(-6,1.1,0)) for i=1,8 do now=now+.5 tick() end end
assert(#asked==1 and now-t0<40,now-t0) assert(math.abs(asked[1].x-(free and 66 or -6))<.9,asked[1].x)""" % str(room_free).lower())
# Passage.lua: the third look in half a second waits, an order gets its answer at once.
w = world(); w.execute("AlienCommanderBrain={ExecuteTechId=function() orders=(orders or 0)+1 return true end} local A=SiegeXAlienBots A.active=function() return true end"); w.execute(read(root / "siegex/alien/Passage.lua"))
w.execute("local A=SiegeXAlienBots assert(A.leavesPassage(5,Vector(0,0,0)) and A.leavesPassage(5,Vector(9,0,0)) and A.leavesPassage(5,Vector(18,0,0))==nil) assert(AlienCommanderBrain:ExecuteTechId(com,5,Vector(27,0,0)) and orders==1)")
# The commander's own wish for a second end at home beside the first is no action at all; one at the front, or between two hives' rooms, is.
w = world(); w.execute("function room(p) return p.x<30 and 'Hive Room' or p.x<80 and 'Res' or p.x<300 and 'Front' or 'Second Hive' end SiegeXAlienBots.IsHomeRoom=function(_,p) return p.x<80 or p.x>300 end AlienCommanderBrain={ExecuteTechId=function() return true end} SiegeXAlienBots.active=function() return true end com.isa=function() return true end com.GetTeamNumber=function() return 2 end")
w.execute(read(root / "siegex/alien/TunnelRooms.lua"))
w.execute("""local A=SiegeXAlienBots make('Hive',330) assert(not A.tunnelPointless(com,5,Vector(9,0,0))) local a=manager:CreateTunnelEntrance(Vector(70,0,0),1) a.built=true
assert(A.tunnelPointless(com,5,Vector(9,0,0)) and A.tunnelPointless(com,5,Vector(72,0,0)) and A.tunnelPointless(com,5,Vector(330,0,0))) assert(not A.tunnelPointless(com,5,Vector(160,0,0)) and not A.tunnelPointless(com,6,Vector(9,0,0)))
a.pos=Vector(5,0,0) assert(not A.tunnelPointless(com,5,Vector(330,0,0))) assert(A.tunnelPointless(com,5,Vector(70,0,0)))""")
print("Alien front tunnels: oldest exit moves up, fallback, entrances, no place, resources, hive count, others' tunnels, siege room passed")
