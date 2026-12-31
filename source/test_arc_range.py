"""ARC range outside the siege rooms (ArcRange.lua), with the game's or TEH's own ARC checks. Argument: the lua folder that holds ARC.lua."""
import re, sys
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root = Path(__file__).resolve().parents[1] / "output/lua"; game = Path(sys.argv[1])
def fn(path, name): return re.search(r"^function ARC:%s\(.*?^end" % name, path.read_text(encoding="utf-8-sig").replace("\r\n", "\n"), re.S | re.M).group() + "\n"
stock = fn(game / "ARC.lua", "GetCanFireAtTargetActual") + fn(game / "ARC.lua", "ValidateTargetPosition") + fn(game / "ARC.lua", "OnOrderGiven") + fn(game / "ARC_Server.lua", "PerformAttack")
teh = game / "CNBalance/Structures/Marine/ARC.lua"
later = fn(teh, "GetCanFireAtTargetActual") if teh.exists() else ""
def world(client=False, rooms="Siege Room One"):
    w = LuaRuntime(); w.globals().rooms = rooms
    w.execute("""V={} V.__index=V function Vector(x,y,z) if type(x)=='table' then return Vector(x.x,x.y,x.z) end return setmetatable({x=x,y=y,z=z},V) end V.__sub=function(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end V.__add=function(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end
    function V:GetLength() return math.sqrt(self.x^2+self.y^2+self.z^2) end function V:GetLengthXZ() return math.sqrt(self.x^2+self.z^2) end
    kTechId=setmetatable({},{__index=function(_,k) return k end}) Entity={invalidId=-1} ShadeInk={} hooks={} said={} now=0 map='sg_siege2k4' looks=0 Coords={GetTranslation=function() end}
    Event={Hook=function(n,f) hooks[n]=f end} info={ArcRangeOutside=0,ArcRangeInside=0} function GetGameInfoEntity() return info end
    local function room(n) return {GetName=function() return n end} end hall,siege=room('Marine Front Door'),room(rooms)
    function GetLocations() return {hall,siege} end function GetLocationForPoint(p) looks=looks+1 if p.x>500 then return end return p.x>=100 and siege or hall end
    function GetEntitiesForTeamWithinRange() return {} end function GetEntitiesWithMixinForTeamWithinRange() return {} end function RadiusDamage() end function GetEnemyTeamNumber() return 2 end function GetIsTargetDetected() end function HasMixin() end
    function GetEffectManager() return {TriggerEffects=function() end} end
    Shared={GetTime=function() return now end,GetMapName=function() return map end,Message=function(m) said[#said+1]=m end,GetEntity=function(i) return i==9 and target end}
    ARC={kFireRange=26,kMinFireRange=7,kSplashRadius=7,kAttackDamage=1,kMode={Stationary=1},kDeployMode={Undeployed=1,Deployed=2}} ARC.__index=ARC""")
    if not client: w.execute("Server={}")
    w.execute("Script={Load=function() end}"); w.execute((root / "sg_Config.lua").read_text(encoding="utf-8"))
    w.execute("points={} kTeam2Index=2 function ientitylist(l) return ipairs(l) end Shared.GetEntitiesWithClassname=function(c) assert(c=='TechPoint') return points end " + (root / "siegex/SiegeRooms.lua").read_text())
    w.execute("function ARC:GetVisualRadius() return 26 end " + (root / "siegex/ArcRange.lua").read_text())
    w.execute(stock); w.execute("function ARC:GetIsMobile() end " + later)          # as the game and TEH load: after SiegeX's file, before MapPostLoad
    w.execute("""hooks.MapPostLoad() hooks.MapPostLoad()
    arc=setmetatable({pos=Vector(0,0,0),shots=0,deployMode=2},ARC) function ARC:GetOrigin() return self.pos end function ARC:GetTeamNumber() return 1 end function ARC:ValidateTarget() return true end function ARC:UpdateTargetingPosition() end
    function ARC:TriggerEffects() self.shots=self.shots+1 end function ARC:SetMode(m) self.mode=m end function ARC:GetCurrentOrder() end function ARC:GetTechId() return 'ARC' end function ARC:GetIsAlive() return true end
    target={pos=Vector(0,0,0),GetOrigin=function(s) return s.pos end,GetReceivesStructuralDamage=function() return true end,isa=function() end,GetIsSighted=function() return true end}
    order={GetType=function() return 'Attack' end,GetParam=function() return 9 end}
    -- All four checks give the same answer; the order and the shot too.
    function hits(x,d,y) arc.pos=Vector(x,0,0) target.pos=Vector(x+d,y or 0,0) local a,b=arc:GetCanFireAtTargetActual(target,nil,true),arc:ValidateTargetPosition(target.pos)
      arc.targetedEntity=nil arc:OnOrderGiven(order) local c=arc.targetedEntity==9 arc.targetPosition=target.pos arc.shots=0 arc:PerformAttack() assert(arc.targetPosition==nil and arc.targetedEntity==-1)
      assert(a==b and a==c and a==(arc.shots==1),x..' '..d) return a end
    function tick() now=now+2 hooks.UpdateServer() end""") if not client else w.execute("hooks.MapPostLoad() arc=setmetatable({pos=Vector(0,0,0)},ARC) function ARC:GetOrigin() return self.pos end")
    return w
w = world(); w.execute("""assert(hits(0,25) and not hits(0,27) and SiegeXArcReach(arc.pos)==26) kSiegeConfig.arcRangeMaps={sg_siege2k4=13}           -- before the first tick: the full range
tick() assert(info.ArcRangeOutside==13 and #said==1 and said[1]:find('13 m')) tick() assert(#said==1)
assert(hits(0,12.9) and not hits(0,13.2) and not hits(0,25) and not hits(0,6)) assert(hits(0,12.5,8)) assert(hits(120,25) and not hits(120,27) and not hits(120,6))
assert(SiegeXArcReach(Vector(0,0,0))==13 and SiegeXArcReach(Vector(120,0,0))==26 and SiegeXArcReach(Vector(600,0,0))==13)
arc.pos=Vector(0,0,0) assert(arc:GetVisualRadius()==13) arc.pos=Vector(120,0,0) assert(arc:GetVisualRadius()==26)
looks=0 for i=1,50 do arc:GetVisualRadius() end assert(looks==0)
-- Changed while playing: off for this map, another number, off for all.
kSiegeConfig.arcRangeMaps={sg_siege2k4=26} tick() assert(info.ArcRangeOutside==0 and hits(0,25) and said[2]:find('off'))
kSiegeConfig.arcRangeMaps={} kSiegeConfig.arcRangeOutsideSiege=18 tick() assert(hits(0,17) and not hits(0,19)) kSiegeConfig.arcRangeOutsideSiege=false tick() assert(hits(0,25))
-- TEH's tanks keep their own weapons' reach.
kSiegeConfig.arcRangeOutsideSiege=13 tick() ARCSpec={GetIsMobileARC=function() return true end} arc.pos=Vector(0,0,0) assert(arc:GetVisualRadius()==26 and arc:ValidateTargetPosition(Vector(20,0,0))) ARCSpec=nil
map='sg_other' kSiegeConfig.arcRangeOutsideSiege=false tick() assert(info.ArcRangeOutside==0)""")
w = world(rooms="Hive Pit"); w.execute("kSiegeConfig.arcRangeMaps={sg_siege2k4=13} kSiegeConfig.siegeRoomMaps,kSiegeConfig.siegeRoom2Maps={},{} tick() assert(info.ArcRangeOutside==0 and said[1]:find('no room') and hits(0,25))")
w = world(client=True); w.execute("""assert(arc:GetVisualRadius()==26) info.ArcRangeOutside=13 assert(arc:GetVisualRadius()==13) arc.pos=Vector(120,0,0) assert(arc:GetVisualRadius()==26 and not hooks.UpdateServer)""")
# A room with an alien tech point is no siege room, whatever its name says; one for the marines or for both changes nothing.
for client in (False, True):
    w = world(client=client); w.execute("""kSiegeConfig.siegeRoomMaps,kSiegeConfig.siegeRoom2Maps={},{} local is=SiegeXIsSiegeRoomName assert(is('Siege Room One') and is('SEIGE') and not is('Marine Front Door') and not is('') and not is(nil))
    points={{allowedTeamNumber=2,GetOrigin=function() return Vector(120,0,0) end}} assert(is('Siege Room One')) now=now+6 assert(not is('Siege Room One') and is('Siege Tunnel'))      -- a client gets them a little later
    points[1].allowedTeamNumber=1 now=now+6 assert(is('Siege Room One')) points[1].allowedTeamNumber=0 now=now+6 assert(is('Siege Room One')) points[1].allowedTeamNumber=2 map='sg_next' assert(not is('Siege Room One'))
    looks=0 for i=1,100 do is('Siege Room One') is('Hall') end assert(looks==0)""")
# The map's own list instead: whole names, neither the word nor the tech point counts. Empty: none. Server from the settings, client from the game info entity.
for client in (False, True):
    w = world(client=client); w.globals().client = client; w.execute("""kSiegeConfig.siegeRoom2Maps={} local is=SiegeXIsSiegeRoomName points={{allowedTeamNumber=2,GetOrigin=function() return Vector(120,0,0) end}}
    local function set(l) now=now+6 if client then info.SiegeRooms=l and '='..table.concat(l,'\\n') or '' else kSiegeConfig.siegeRoomMaps={sg_siege2k4=l} end end
    set({'Reactor','siege room ONE'}) assert(is('Reactor') and is('REACTOR') and is('Siege Room One') and not is('Reactor Hall') and not is('Siege Tunnel'))
    set({}) assert(not is('Siege Tunnel') and not is('Reactor')) set(nil) assert(is('Siege Tunnel') and not is('Reactor') and not is('Siege Room One'))""")
# The second list: siege rooms as well, beside the first list or beside what the rules find. sg_siege2k4 has both.
w = world(); w.execute("""local is,later=SiegeXIsSiegeRoomName,SiegeXIsSecondSiegeRoomName assert(is('Siege Room One') and is('siege room two') and not is('Siege Hall') and later('SIEGE ROOM TWO') and later('Siege Room One')==false)
assert(SiegeXSiegeRoomList()=='=Siege Room One\\nSiege Room Two') kSiegeConfig.siegeRoomMaps={} kSiegeConfig.siegeRoom2Maps={sg_siege2k4={'Control'}} now=6 assert(is('Control') and is('Siege Hall') and not is('Hall') and later('Control') and SiegeXSiegeRoomList()=='+Control')
kSiegeConfig.siegeRoom2Maps={} now=12 assert(later('Control')==nil and not is('Control') and SiegeXSiegeRoomList()=='')""")
w = world(client=True); w.execute("info.SiegeRooms='+Control' assert(SiegeXIsSiegeRoomName('Control') and SiegeXIsSiegeRoomName('Siege Hall') and not SiegeXIsSiegeRoomName('Hall'))")
w = world(); w.execute("""kSiegeConfig.siegeRoom2Maps={} kSiegeConfig.siegeRoomMaps={sg_siege2k4={'Marine Front Door'}} kSiegeConfig.arcRangeMaps={sg_siege2k4=13} now=6 tick() assert(hits(0,25) and hits(120,12) and not hits(120,14)) assert(SiegeXSiegeRoomList()=='=Marine Front Door')""")
# In the siege rooms and outside them, each by itself; no room is looked up when both are the same.
w = world(); w.execute("""map='sg_geeksiege_v332' kSiegeConfig.arcRangeInsideSiege,kSiegeConfig.arcRangeOutsideSiege=15,20 local function is(i,o) tick() assert(info.ArcRangeInside==i and info.ArcRangeOutside==o,info.ArcRangeInside..' '..info.ArcRangeOutside) end is(15,20)
assert(hits(0,19.9) and not hits(0,20.2) and hits(120,14.9) and not hits(120,15.2) and SiegeXArcReach(Vector(0,0,0))==20 and SiegeXArcReach(Vector(120,0,0))==15 and SiegeXArcSiegeReach()==15)
arc.pos=Vector(0,0,0) assert(arc:GetVisualRadius()==20) arc.pos=Vector(120,0,0) assert(arc:GetVisualRadius()==15)
kSiegeConfig.arcRangeOutsideSiege=false is(15,0) assert(hits(0,25) and not hits(120,15.2) and SiegeXArcReach(Vector(0,0,0))==26) kSiegeConfig.arcRangeInsideSiege,kSiegeConfig.arcRangeOutsideSiege=false,13 is(0,13) assert(hits(120,25) and not hits(0,13.2) and SiegeXArcSiegeReach()==26)
kSiegeConfig.arcRangeInsideSiege=13 is(13,13) looks=0 assert(hits(120,12) and not hits(120,13.2) and looks==0)""")
w = world(rooms="Hive Pit"); w.execute("kSiegeConfig.siegeRoomMaps,kSiegeConfig.siegeRoom2Maps={},{} kSiegeConfig.arcRangeInsideSiege=15 tick() assert(info.ArcRangeInside==0 and hits(0,25) and hits(120,25))")
w = world(client=True); w.execute("info.ArcRangeInside=13 arc.pos=Vector(120,0,0) assert(arc:GetVisualRadius()==13) arc.pos=Vector(0,0,0) assert(arc:GetVisualRadius()==26)")
# From the map's ns2_gamerules: after the map's entry in SiegeX.json, before the values for all maps. 0 is not set, out of bounds is moved in.
w = world(); w.execute("""map='sg_geeksiege_v332' rules={ArcRangeInsideSiege=0,ArcRangeOutsideSiege=0} function GetGamerules() return rules end local function is(i,o) tick() assert(info.ArcRangeInside==i and info.ArcRangeOutside==o,info.ArcRangeInside..' '..info.ArcRangeOutside) end is(0,0)
rules={ArcRangeInsideSiege=15,ArcRangeOutsideSiege=20} is(15,20) assert(hits(0,19.9) and not hits(0,20.2) and hits(120,14.9) and not hits(120,15.2)) rules={ArcRangeInsideSiege=3,ArcRangeOutsideSiege=90} is(8,0)
rules={ArcRangeInsideSiege=15,ArcRangeOutsideSiege=20} kSiegeConfig.arcRangeInsideSiege,kSiegeConfig.arcRangeOutsideSiege=9,9 is(15,20) kSiegeConfig.arcRangeInsideMaps={[map]=26} kSiegeConfig.numbersGiven={['arcRangeInsideSiege/'..map]=true} is(0,20)
map='sg_siege2k4' rules={ArcRangeOutsideSiege=13} kSiegeConfig.arcRangeInsideSiege,kSiegeConfig.arcRangeOutsideSiege=false,false is(0,13)""")
# sg_bumrush's own value, and SiegeX.json's before it.
w = world(); w.execute("map='sg_bumrush' rules={} tick() assert(info.ArcRangeInside==22 and info.ArcRangeOutside==0,info.ArcRangeInside) kSiegeConfig.arcRangeInsideMaps={sg_bumrush=26} tick() assert(info.ArcRangeInside==0)")
# Single rooms by name: before the two others and the map's own, capitals do not matter, 26 is the full range, unknown rooms are named, changes count at once, a client reads the same.
w = world(); w.execute("""kSiegeConfig.arcRangeRooms={sg_siege2k4={['marine front DOOR']=10.5,['Nowhere']=9}} rules={ArcRangeOutsideSiege=13} function GetGamerules() return rules end tick()
assert(info.ArcRangeRooms=='10.5 marine front DOOR' and said[1]:find('marine front DOOR 10.5 m',1,true) and said[1]:find('Not on this map: Nowhere',1,true)) local n=#said tick() assert(#said==n)
assert(hits(0,10.4) and not hits(0,10.7) and hits(120,25) and SiegeXArcReach(Vector(0,0,0))==10.5 and SiegeXArcReachIn('Marine Front Door')==10.5 and SiegeXArcReachIn('Hall')==13 and SiegeXArcReach(Vector(600,0,0))==13)
arc.pos=Vector(0,0,0) assert(arc:GetVisualRadius()==10.5) looks=0 for i=1,50 do arc:GetVisualRadius() end assert(looks==0) local key=SiegeXArcReachKey()
kSiegeConfig.arcRangeRooms.sg_siege2k4={['Marine Front Door']=26,['Siege Room One']=18} tick() assert(SiegeXArcReachKey()~=key and arc:GetVisualRadius()==26 and hits(0,25) and hits(120,17.9) and not hits(120,18.2))
kSiegeConfig.arcRangeRooms.sg_siege2k4=nil tick() assert(info.ArcRangeRooms=='' and said[#said]:find('by room: off') and hits(120,25) and not hits(0,13.2))""")
w = world(rooms="Hive Pit"); w.execute("kSiegeConfig.siegeRoomMaps,kSiegeConfig.siegeRoom2Maps={},{} kSiegeConfig.arcRangeRooms={sg_siege2k4={['Hive Pit']=12}} tick() assert(hits(0,25) and hits(120,11.9) and not hits(120,12.2))")      # no siege room on the map
w = world(client=True); w.execute("info.ArcRangeRooms='12 Siege Room One\\n26 Other' arc.pos=Vector(120,0,0) assert(arc:GetVisualRadius()==12) arc.pos=Vector(0,0,0) assert(arc:GetVisualRadius()==26)")
# A room whose name ends in a space on the map (sg_bumrush), written without it.
w = world(rooms="The Great-ish Wall "); w.execute("""kSiegeConfig.arcRangeRooms={[map]={["the great-ish wall"]=13}} now=now+5 hooks.UpdateServer()
assert(SiegeXArcReachIn("The Great-ish Wall ")==13 and SiegeXArcReach(Vector(100,0,0))==13 and SiegeXArcReachIn("Marine Front Door")~=13) for _,m in ipairs(said) do assert(not m:find("Not on this map")) end""")
print("ARC range outside the siege rooms passed" + (", TEH's checks" if later else ", the game's checks"))
