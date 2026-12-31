"""Alien bots once the siege doors are open: siege room squad, Command Station, and a share at a hive in danger. The bots choose with
TEH's own marker code. Argument: the lua folder of TEH's siege pack."""
import re, sys
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root = Path(__file__).resolve().parents[1] / "output/lua"; teh = Path(sys.argv[1]); read = lambda p: p.read_text(encoding="utf-8-sig", errors="replace").replace("\r\n", "\n")
act = read(teh / "bots/CommonAlienActions.lua"); act = re.search(r"^function CreateAlienPheromoneAction\(.*?^end\b", act, re.M | re.S).group()
make = re.search(r"^    function CreatePheromone\(.*?^    end\b", read(teh / "CNBalance/Structures/Alien/Pheromone.lua"), re.M | re.S).group()
def world(n, gorges=0, share=None):
    lua = LuaRuntime(); lua.execute("""
V={} V.__index=V function Vector(x,y,z) return setmetatable({x=x,y=y,z=z},V) end V.__sub=function(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end V.__add=function(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end V.__div=function(a,n) return Vector(a.x/n,a.y/n,a.z/n) end
function V:GetLength() return math.sqrt(self.x^2+self.y^2+self.z^2) end function V:GetLengthXZ() return math.sqrt(self.x^2+self.z^2) end function V:GetLengthSquared() return self:GetLength()^2 end function V:GetDistance(b) return (self-b):GetLength() end
table.icontains=function(t,v) for _,x in ipairs(t) do if x==v then return true end end return false end function PROFILE() end
Server={} now=0 log={} ents={} nextId=1 kTeam1Index,kTeam2Index=1,2 kSiegeDoorType,kSecondSiegeDoorType=1,3 kSiegeConfig={botAlienSiegeRoom=false,botAlienSiegeDrifters=false}
kTechId=setmetatable({None=0},{__index=function(t,k) rawset(t,k,k) return k end}) Entity={invalidId=-1}
Shared={GetTime=function() return now end,GetEntity=function(i) return ents[i] end,GetMapName=function() return 'x' end,Message=function(m) if m:find('waypoints') then error(m) end end}
E={} E.__index=E function E:GetId() return self.id end function E:GetOrigin() return self.pos end function E:GetIsAlive() return self.alive end function E:isa(c) return self.class==c or c=='Player' and (self.class=='Marine' or self.class=='Exo') end function E:GetHealthScalar() return self.hp end
function E:GetIsInCombat() return self.fight end function E:GetTeamNumber() return self.team end function E:GetName() return self.name end function E:GetClassName() return self.class end
function add(c,x,t) local e=setmetatable({class=c,pos=Vector(x,0,0),team=t,alive=true,hp=1,id=nextId},E) ents[nextId]=e nextId=nextId+1 return e end
function GetEntitiesForTeam(c,t) local l={} for i=1,nextId-1 do local e=ents[i] if e and e:isa(c) and e.team==t then l[#l+1]=e end end return l end function GetEntities(c) local l={} for i=1,nextId-1 do local e=ents[i] if e and e.class==c then l[#l+1]=e end end return l end
function GetEntitiesForTeamWithinRange() return {} end function GetLocationForPoint(p) return {GetName=function() return p.z>5 and 'Siege Room' or p.x<15 and 'Hive Room' or 'Room' end} end
Pathing={GetClosestPoint=function(p) return Vector(p.x,0,p.z) end,GetPathPoints=function(a,b,l) if noWay then return false end l[1]=a l[2]=b return true end} function PointArray() return {} end kDefaultUpdateRate=0 function LookupTechData(_,_,d) return 0 end
Pheromone={kMapName='P'} function CreateEntity(_,p,t) local e=add('Pheromone',p.x,t) e.pos=p e.Initialize=function(s,k) s.kind=k end e.GetType=function(s) return s.kind end e.GetTeam=function() return {AddTeamResources=function() end} end return e end function DestroyEntity(e) ents[e.id]=nil end
rules={GetGameStarted=function() return true end,GetGameStartTime=function() return 0 end,GetSiegeDoorTimes=function() end} function GetGamerules() return rules end siege=true function SiegeXBotPhase() return true,siege,sudden end
SiegeXBotDebug={note=function(_,m) log[#log+1]=m end} com={GetTeam=function() return {GetTechTree=function() end} end}
A={IsSiegeRoomName=function(n) return n=='Siege Room' end,GetSiegeFloor=function() return {Vector(150,0,0)} end,commander=function() return com end,active=function() return true end,practice=function() return false end,blocked=function() return false end,onUpdate=function(f) tick=f end,mark=function(t,p) return CreatePheromone(t,p,2) end} SiegeXAlienBots=A
function IsValid(e) return e~=nil end function GetTunnelDistanceForAlien(p,to) return nil,(p.pos-(to.pos or to)):GetLength() end kNilAction={} kPlayerObjectiveComplete=1
""" + make + "\n" + act + """
pick=CreateAlienPheromoneAction({Get=function() return 'Pheromone',1 end},1,{ThreatMarker=5,ExpandingMarker=2},function(_,to,bot) bot.goal=to end)
PlayerBot={GetTeamNumber=function() return 2 end,GetPlayer=function(s) return s.p end,isa=function() return false end} PlayerBot.__index=PlayerBot
function PlayerBot:GenerateMove() self.goal=nil local a=pick(self,nil,self.p) if a.perform then a.perform(nil,self,nil,self.p,a) end end gServerBots={}
function bots(n,gorges) for i=1,n do local b=setmetatable({p=add(i<=gorges and 'Gorge' or i%2==0 and 'Onos' or 'Fade',20*i,2)},PlayerBot) b.p.name='b'..i gServerBots[i]=b end end
function run(s) for _=1,s do now=now+1 tick() end end
function where() local h,s,c,o=0,0,0,0 for _,b in ipairs(gServerBots) do if b.p.alive and b.p.class~='Gorge' then b:GenerateMove() local x=b.goal and b.goal.x or -999 if math.abs(x-150)<6 then s=s+1 elseif math.abs(x-300)<6 then c=c+1 elseif math.abs(x)<6 then h=h+1 else o=o+1 end end end return h..' '..s..' '..c..(o>0 and ' none '..o or '') end
function is(w) local got=where() if got~=w then error('hive, siege room, station: '..got..' instead of '..w..'\\n'..table.concat(log,'\\n'),2) end end
function has(t) for _,l in ipairs(log) do if l:find(t,1,true) then return end end error(t..' not in '..table.concat(log,' / '),2) end
hive=add('Hive',0,2) station=add('CommandStation',300,1) gServerBots={}""")
    lua.globals().kSiegeConfig["botAlienHiveDefenders"] = share if share is not None else 0.34
    lua.execute((root / "siegex/alien/Siege.lua").read_text()); lua.execute(f"bots({n},{gorges}) run(6)"); return lua
hit = "hive.hp,hive.fight=.4,true run(3) "
w = world(9); w.execute("is('0 2 7') " + hit + "is('3 2 4') has('to the hive in Hive Room (40 % health); 6 others go on') has('has no Gorge bot to heal')")
# They stay by the hive though they have been at the marker, and a dead one is replaced.
w.execute("""for i=1,40 do for _,b in ipairs(gServerBots) do b.p.wasAt=b.goal b:GenerateMove() end run(1) end is('3 2 4')
for _,b in ipairs(gServerBots) do b:GenerateMove() if b.goal and b.goal.x<6 then b.p.pos=Vector(4,0,0) b:GenerateMove() b.p.pos=Vector(30,0,0) end end run(4) is('3 2 4')
for _,b in ipairs(gServerBots) do b:GenerateMove() if b.goal and b.goal.x<6 then b.p.alive=false break end end run(3) is('3 2 3')
-- Hit no longer: held for ten seconds, then all go on. Below half without an attack is no danger.
hive.fight=false run(6) is('3 2 3') run(8) is('0 2 6') for _,m in ipairs(GetEntities('Pheromone')) do assert(m.kind~='NeedHealingMarker') end
hive.fight=true run(3) is('3 2 3') hive.hp=.7 run(3) is('0 2 6')
-- The worst of two hives; one that falls gives way to the other.
local two=add('Hive',2,2) hive.hp,two.hp,two.fight=.3,.45,true run(3) is('3 2 3') hive.alive=false run(3) is('3 2 3') two.alive=false run(3) is('0 2 6')""")
world(9).execute("sudden=true " + hit + "is('3 0 6')")          # sudden death: no squad, the others finish it
for n, want in ((2, "0 2 0"), (3, "0 2 1"), (4, "1 2 1"), (5, "2 2 1"), (6, "2 2 2"), (12, "4 2 6")): world(n).execute(hit + f"is('{want}')")
world(8, 2).execute(hit + "is('2 2 2')")                         # Gorges are not counted
world(9, 0, 0).execute(hit + "is('0 2 7')"); world(9, 0, 1).execute(hit + "is('7 2 0')")
# ARCs shoot from the siege room, 20 m off behind a wall, and no marine is at the hive: Gorges heal, the fighters go for the ARC.
arc = "arc=add('ARC',20,1) arc.pos=Vector(20,0,10) function arcs() local n=0 for _,b in ipairs(gServerBots) do if b.p.alive and b.p.class~='Gorge' then b:GenerateMove() if b.goal and math.abs(b.goal.x-20)<6 and b.goal.z>5 then n=n+1 end end end return n end function healers() local n=0 for _,b in ipairs(gServerBots) do if A.healHive(b) then assert(b.p.class=='Gorge' and A.healHive(b)==hive) n=n+1 end end return n end "
w = world(10, 2); w.execute(arc + "hive.hp,hive.fight=.75,true run(3) assert(healers()==2 and arcs()==0) has('sends b1, b2 (Gorge) to heal the hive in Hive Room (75 % health)') " + hit + "assert(healers()==2 and arcs()==3,arcs()) has('to the ARCs that reach the hive in Hive Room (40 % health); 5 others go on')")
# A marine gunner in the siege room is not at the hive; one in the hive room is, and then the fighters come there.
w.execute("local m=add('Marine',18,1) m.pos=Vector(18,0,10) run(3) assert(arcs()==3) m.pos=Vector(8,0,0) run(3) is('3 2 3') assert(healers()==2) m.alive=false run(4) assert(arcs()==0) run(5) assert(arcs()==3)")
# Outside the room but a short way on foot counts; behind a wall not.
w.execute("local m=add('Marine',20,1) run(3) assert(arcs()==0) m.alive=false run(12) assert(arcs()==3) m.alive=true noWay=true run(3) assert(arcs()==3) m.alive=false noWay=false")
# The ARC destroyed: back to the hive. The hive well again: everyone goes on.
w.execute("arc.alive=false run(3) is('3 2 3') hive.hp=.9 run(3) is('0 2 6') assert(healers()==2) hive.hp=.97 run(3) assert(healers()==0) hive.hp,hive.fight=.6,false run(30) assert(healers()==0)")
world(12, 5).execute(arc + "hive.hp,hive.fight=.6,true run(3) assert(healers()==3)")
w = world(6, 2); w.execute(arc + "kSiegeConfig.botAlienHiveHealers=0 hive.hp,hive.fight=.6,true run(3) assert(healers()==0)")
# What the Gorge does with it: walk (through tunnels), then spray.
w = world(6, 2); w.execute(arc + "hive.pos.y=2.5 hive.hp,hive.fight=.6,true run(3) kNilAction={weight=0} kGorgeBrainActions={} Move={SecondaryAttack=1} function AddMoveCommand(a,b) return a+b end function HandleAlienTunnelMove(e,t) return tunnelWait,9,t end SpitSpray={kMapName='s'}")
w.execute("kSiegeConfig.botHiveBuild=false"); w.execute((root / "siegex/alien/HiveHealers.lua").read_text())
w.execute("""local act,b=kGorgeBrainActions[1],gServerBots[1] local g=b.p g.GetEyePos=function(s) return s.pos+Vector(0,.5,0) end
local went,look,sees=nil,nil,true b.GetMotion=function() return {SetDesiredMoveTarget=function(_,t) went=t end,SetDesiredViewTarget=function(_,t) look=t end} end b.GetBotCanSeeTarget=function() return sees end
local brain={teamBrain={UnassignBot=function() end}} assert(act(gServerBots[3],brain,gServerBots[3].p)==kNilAction)
local function go() local move={commands=0} local a=act(b,brain,g) assert(a.weight==2100) a.perform(move,b,brain,g,a) return move.commands end
assert(go()==0 and went==hive.pos and not look) g.pos=Vector(3,0,0) assert(go()==1 and went==nil and look==hive.pos) sees=false assert(go()==0 and went) tunnelWait=true went=nil assert(go()==0 and not went)
now=now+10 assert(act(b,brain,g)==kNilAction)""")
# Gorges are made once the siege doors are open: from Skulks and the dead, never from what cost more. TEH's purchase code asks its own function.
rush = read(teh / "CNBalance/SiegeBotOnosRush.lua"); rush = rush[rush.index("local gorgeClients = {}"):rush.index("if Server and not gSiegeTEHBotOnosHooked")]
def maker(n, tehrules=True, skulks=0):
    w = world(n); w.execute(f"for i=1,{skulks} do gServerBots[i].p.class='Skulk' end siege=false")
    w.execute("""kTechDataGestateName='g' kSiegeConfig.botAlienSiegeGorges=2 function GetCostForTech() return 10 end Gorge={kMapName='gorge'} rules.FrontDoorTime=240 rules.GetFrontDoorsOpen=function() return true end
LookupTechData=function(t,k,d) return k=='g' and (t=='Gorge' or t=='Onos' or t=='Lerk') or d or 0 end E.GetTechTree=function() return {GetTechNode=function() return {GetAvailable=function() return true end} end} end E.res=50 function E:GetResources() return self.res end
function GetEntitiesForTeamWithinRange(c,t,p,r) local l={} for _,e in ipairs(GetEntitiesForTeam(c,t)) do if (e.pos-p):GetLength()<=r then l[#l+1]=e end end return l end
local isa=E.isa function E:isa(c) return isa(self,c) or c=='Player' and self.team==2 and self.owner~=nil end
for i,b in ipairs(gServerBots) do b.client={bot=b,GetIsVirtual=function() return true end} b.p.owner=b.client end function Server.GetOwner(p) return p.owner end
function become(b,c,g) local old=b.p b.p=add(c,old.pos.x,2) b.p.name=old.name b.p.owner=b.client b.p.gestationClass=g old.alive=false old.owner=nil old.GetIsAlive=function() if stale then error('stale') end return false end ents[old.id]=nil end
function E:ProcessBuyAction(t) local want=SiegeTEHGetBotLifeform and SiegeTEHGetBotLifeform(self) or t[1] assert(t[1]=='Gorge') bought=(bought or 0)+1 self.owner.bot.eggAt=now become(self.owner.bot,'Embryo',want:lower()) return true end
function hatch() for _,b in ipairs(gServerBots) do if b.p.class=='Embryo' and now-b.eggAt>=7 then become(b,b.p.gestationClass=='gorge' and 'Gorge' or 'Onos') end end end
function run(s) for _=1,s do now=now+1 hatch() tick() end end function count(c) local n=0 for _,b in ipairs(gServerBots) do if b.p.alive and b.p.class==c then n=n+1 end end return n end""")
    if tehrules: w.execute(rush)
    w.execute((root / "siegex/alien/SiegeGorges.lua").read_text()); return w
for t in (True, False):
    w = maker(8, t, 4); w.execute("run(6) assert(count('Gorge')==0 and not bought) siege=true stale=true run(3) assert(count('Embryo')==2) run(9) assert(count('Gorge')==2 and bought==2 and count('Skulk')==2,count('Gorge')) has('becomes a Gorge to heal the hives') run(30) assert(bought==2)")
    # One dies: it comes back and is a Gorge again, also when it would buy at once.
    w.execute("""local b for _,x in ipairs(gServerBots) do if x.p.class=='Gorge' then b=x break end end b.p.alive=false run(4) become(b,'Skulk') """ + ("assert(SiegeTEHGetBotLifeform(b.p)=='Gorge') " if t else "assert(b.lifeformEvolution=='Gorge') ") + "run(12) assert(count('Gorge')==2 and bought==3)")
    # The round is over: TEH's own answer again.
    w.execute("siege=false run(3) A.dropGorges()")
    # Nobody but the expensive ones: they stay. One dies: that one.
    w = maker(6, t); w.execute("siege=true run(6) assert(not bought and count('Gorge')==0) gServerBots[4].p.alive=false run(3) become(gServerBots[4],'Skulk') run(12) assert(bought==1 and gServerBots[4].p.class=='Gorge')")
    # Not in a fight, not beside a marine, not without resources; three bots make one, two none; off.
    w = maker(5, t, 1); w.execute("siege=true gServerBots[1].p.fight=true run(6) assert(not bought) gServerBots[1].p.fight=false m=add('Marine',22,1) run(6) assert(not bought) m.alive=false gServerBots[1].p.res=5 run(6) assert(not bought) gServerBots[1].p.res=20 run(4) assert(bought==1)")
    maker(3, t, 3).execute("siege=true run(20) assert(count('Gorge')==1)"); maker(2, t, 2).execute("siege=true run(20) assert(count('Gorge')==0)"); maker(8, t, 8).execute("kSiegeConfig.botAlienSiegeGorges=0 siege=true run(20) assert(count('Gorge')==0)")
# Two siege rooms, the second behind doors of type 3 on the first one's wall: the first one's own middle until they open, then the second's. With the map's list and without.
def two(listed, wide=250):
    w = world(4); w.globals().listed, w.globals().wide = listed, wide
    w.execute("""local function name(x) return x>=140 and x<=160 and 'Siege One' or x>=200 and x<=wide and 'Siege Two' or 'Passage' end GetLocationForPoint=function(p) return {GetName=function() return name(p.x) end} end
    A.GetSiegeFloor=function() local l={} for x=140,160,5 do l[#l+1]=Vector(x,0,0) end for x=200,wide,5 do l[#l+1]=Vector(x,0,0) end return l end
    local function door(k,x) return {type=k,GetOrigin=function() return Vector(x,0,0) end} end local doors={door(3,161),door(1,139)} local get=GetEntities GetEntities=function(c) if c=='FuncDoor' then return doors end return get(c) end
    if listed then SiegeXIsSecondSiegeRoomName=function(n) return n=='Siege Two' end else SiegeXIsSecondSiegeRoomName=function() end end
    rules=GetGamerules() at=function() return A.AlienSiegePoint().x end""")
    return w
for listed in (True, False):
    for wide in (210, 250, 400): two(listed, wide).execute("assert(at()==150,at()) rules.secondSiegeDoors=true assert(math.abs(at()-(200+wide)/2)<=2.5,at())")
# The siege room: contaminated and given a tunnel without anybody in there, away from the marines seen; not into more marines than aliens.
def room(cfg=""):
    w = world(4); w.execute("""kSiegeConfig.botAlienSiegeRoom=nil GetLocationForPoint=function(p) return {GetName=function() return p.x>=140 and p.x<=180 and 'Siege Room' or 'Room' end} end E.GetLocationName=function(s) return GetLocationForPoint(s.pos):GetName() end E.GetIsSighted=function(s) return s.sighted end E.GetIsBuilt=function() return true end E.GetIsConnected=function() return false end
A.GetSiegeFloor=function() local l={} for x=140,180,5 do l[#l+1]=Vector(x,0,0) end return l end E.GetIsInfested=function(s) return s.mature end for _,b in ipairs(gServerBots) do b.p.pos=Vector(30,0,0) end
function GetEntitiesForTeamWithinRange(c,t,p,r) local l={} for _,e in ipairs(GetEntitiesForTeam(c,t)) do if (e.pos-p):GetLength()<=r then l[#l+1]=e end end return l end
local tree={GetTechNode=function() return {GetAvailable=function() return not noTech end} end} com.GetTeam=function() return {GetTechTree=function() return tree end,GetTeamResources=function() return 100 end} end
local isa=E.isa function E:isa(c) return isa(self,c) or c=='Player' and self.team==2 and self.name~=nil end
bought={} spots={} A.commander=function() return com,{ExecuteTechId=function(_,_,t,p) bought[t]=(bought[t] or 0)+1 if t=='Contamination' then spots[#spots+1]=p.x end if t=='Crag' then add('Crag',p.x,2).GetIsBuilt=function() return true end end return true end} end
function GetRandomBuildPosition(_,p) return Vector(p.x,0,p.z) end function GetIsPointOnInfestation() return #spots>0 end function SiegeShieldCovers() return shield end
A.AlienTunnelTo=function(_,_,_,_,_,t) assert(t.allowArcRange and t.recycle) if not exit then exit=add('TunnelEntrance',t.point.x,2) end return true end tunnels=function() return exit and exit.pos.x end""" + cfg)
    return w
room().execute("run(8) assert(bought.Contamination and math.abs(tunnels()-150)<=5) has('a tunnel follows') run(60) assert(bought.Contamination>=4 and bought.Crag==1) exit.mature=true local n=bought.Contamination run(60) assert(bought.Contamination==n)")
room(" for i=1,2 do add('Marine',150,1).sighted=true end add('ARC',150,1).sighted=true").execute("run(8) assert(not bought.Contamination) for i=1,3 do gServerBots[i].p.pos=Vector(141,0,0) end run(50) assert(bought.Contamination and tunnels()==170,'tunnel at '..tostring(tunnels()))")
room(" for i=1,5 do add('Marine',150,1) end").execute("run(8) assert(bought.Contamination)")          # not seen: it cannot know
room(" shield=true").execute("run(30) assert(not bought.Contamination)"); room(" noTech=true").execute("run(30) assert(not bought.Contamination) has('waiting for the tech tree')")
# A third of the fighters to the siege room when that is more than two.
w = world(9); w.execute("kSiegeConfig.botAlienSiegeShare=.34 run(3) is('0 3 6')")
# Assault.lua: goals per group, what is left alone on the way, retreat and evolving first. The walk is the brain's own, from MoveOf.lua.
w = world(9); w.execute("CreateAlienPheromoneAction=function(_,_,_,m) return function() return {name='Pheromone',weight=0} end end"); w.execute((root / "siegex/alien/MoveOf.lua").read_text())
w.execute("""walked={} goals={function() return want or {name='no action',weight=0} end,CreateAlienPheromoneAction(1,1,1,function(_,to,bot) walked[bot]=to.x end)} do local f=goals[2] goals[2]=function(...) return f(...) end end other={name='teh_pack',weight=5}
umbra=function() return {name='umbra',weight=0} end kOnosBrainActions={umbra,function(bot) return {name='attack',weight=6,bestMem=bot.mem and {entId=bot.mem.id,lastSeenPos=bot.mem.pos}} end} kFadeBrainActions={kOnosBrainActions[2]}""")
w.execute((root / "siegex/alien/Assault.lua").read_text())
w.execute("""PlayerBrainTick=function(b) local brain=b.brain or {GetObjectiveActions=function() return goals end,teamBrain={UnassignBot=function() end}} b.brain=brain b.GetMotion=function() return {SetDesiredViewTarget=function() end,SetDesiredMoveTarget=function(_,t) b.stands=t==nil end} end
 local best for _,f in ipairs(b.p.class=='Onos' and kOnosBrainActions or kFadeBrainActions) do local a=f(b,brain,b.p) if not best or a.weight>best.weight then best=a end end if best.weight>0 and best.name=='siegex_assault' then best.perform({},b,brain,b.p,best) end return best.weight>0 and best.name or 'goal' end
for _,b in ipairs(gServerBots) do b.p.pos=Vector(60,0,0) b.brain=nil end tower=add('Extractor',90,1) run(1)
local s,c=0,0 for _,b in ipairs(gServerBots) do b.mem=tower PlayerBrainTick(b) local x=walked[b] if x and math.abs(x-150)<6 then s=s+1 squad=b elseif x and math.abs(x-300)<6 then c=c+1 main=b end end assert(s==2 and c==7,s..' '..c)
local function does(b,want_) local got=PlayerBrainTick(b) if got~=want_ then error(got..' instead of '..want_,2) end end
b=main b.brain.goalAction=other does(b,'siegex_assault') assert(b.brain.goalAction==nil)
-- A marine near is fought, one further off not, but in combat; at a hive he is; what stands in the way is attacked.
m=add('Marine',72,1) b.mem=m does(b,'attack') m.pos.x=80 does(b,'siegex_assault') b.p.fight=true does(b,'attack') b.p.fight=false m.pos.x=20 b.p.pos.x=50 does(b,'attack') b.p.pos.x=90 does(b,'siegex_assault') tower.pos.x=93 b.mem=tower does(b,'attack') tower.pos.x=120 does(b,'siegex_assault')
-- At the Command Station everything is attacked, and with nothing to attack the brain goes on by itself.
b.p.pos.x=290 b.mem=add('Armory',285,1) does(b,'attack') b.p.pos.x=298 tower.pos.x=200 b.mem=tower does(b,'goal')
-- In the siege room the squad stands.
squad.p.pos.x=150 squad.mem=nil kOnosBrainActions[2]=umbra kFadeBrainActions[1]=umbra does(squad,'siegex_assault') assert(squad.stands)
-- Retreat and evolving first.
b.p.pos.x=60 for _,n in ipairs({'Retreat','evolve'}) do want={name=n,weight=9} now=now+2 tick() does(b,'goal') assert(b.brain.goalAction==want) want=nil does(b,'goal') b.brain.goalAction=nil does(b,'siegex_assault') end
-- Before the siege doors and for a commander who is a person (no update): nothing.
siege=false run(1) now=now+7 does(b,'goal')""")
print("Alien siege: Gorges made and heal, ARCs or hive, squad, Command Station, a share at the hive, replacement, end of danger, two hives, sudden death, small teams, siege room tunnel, assault passed")
