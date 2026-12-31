"""Contamination and a tunnel behind the marines' front: alien/Flank.lua with the real Front.lua and tunnel manager.
Arguments: the game's ns2/lua folder, the lua folder of TEH's siege pack."""
import sys
from pathlib import Path
here = Path(__file__).resolve(); src = (here.parent / "test_alien_tunnels.py").read_text(encoding="utf-8")
exec(src[:src.index("w = world(); w.execute(")])          # its world: rooms of 40 m in a row, hive at 0, Command Station at 400
def flank(**cfg):
    w = world(**cfg); w.execute("""
kTeam1Index=1 local new=Vector function Vector(x,y,z) if type(x)=='table' then return new(x.x,x.y,x.z) end return new(x,y,z) end Shared.Message=function(m) if m:find('again: ') then error(m,0) end end
local front=tick tick=nil SiegeXAlienBots.onUpdate=function(f) tock=f end kTechId.Contamination=900 kTechId.ThreatMarker,kTechId.ExpandingMarker=901,902
function ientitylist(l) return ipairs(l) end Shared.GetEntitiesWithClassname=function(c) return c=='PowerPoint' and nodes or {} end nodes={}
for x=60,380,40 do local e=make('PowerPoint',x,1) nodes[#nodes+1]=e end
function GetEntitiesWithMixinForTeam(_,t) local l={} for i=1,nextId-1 do local e=ents[i] if e and e.team==t and e.building then l[#l+1]=e end end return l end
function build(c,x) local e=make(c,x,1) e.building=true return e end for _,e in ipairs(GetEntitiesForTeam('CommandStation',1)) do e.building=true end
A=SiegeXAlienBots A.knowsMarine=function(e) return e.alive and not e.unseen end A.IsSiegeRoomName=function(n) return n=='Room 3' end A.mark=function(t,p) local e=make('Pheromone',p.x) e.kind=t e.GetType=function(s) return s.kind end marks=(marks or 0)+1 return e end
function E:GetIsSighted() return not self.unseen end function E:GetClassName() return self.class end function DestroyEntity(e) ents[e.id]=nil end
com.GetIsTechOnCooldown=function() return now<(cool or 0) end spread={} local old=brain.ExecuteTechId
brain.ExecuteTechId=function(b,c,t,p) if t==900 then if noContam then return false end cool=now+10 spread[#spread+1]={x=p.x,at=now} return true end return old(b,c,t,p) end
function GetIsPointOnInfestation(p) if p.x<45 or p.x>=113 and p.x<=135 then return true end for _,s in ipairs(spread) do if now>=s.at+2 and now<s.at+25 and math.abs(s.x-p.x)<12 then return true end end for _,t in ipairs(GetEntitiesForTeam('TunnelEntrance',2)) do if t.mature and t.alive and (t.pos-p):GetLength()<7.5 then return true end end return false end
tree={GetTechNode=function(_,t) return {GetAvailable=function() if t==900 then return not noTech end if t<9 then return (manager:GetTechAllowed(t)) end return true end} end}
opened,siegeOpen=true,false function SiegeXBotPhase() return opened,siegeOpen,false end function SiegeXMarineFrontSpot() return Vector(160,0,0) end
A.frontPoint=nil PlayerBot={GetPlayer=function(s) return s.p end,isa=function() return false end} PlayerBot.__index=PlayerBot function PlayerBot:GenerateMove() self.sees={} for i=1,nextId-1 do local e=ents[i] if e and e.class=='Pheromone' then self.sees[e:GetType()]=true end end end
gServerBots={} function crowd(n) for i=1,n do gServerBots[i]=setmetatable({p=make('Onos',118+i)},PlayerBot) end end
for i=1,6 do build(i<3 and 'Sentry' or 'Armory',155+i) end build('PhaseGate',165)
function pass(s) for _=1,s*2 do now=now+.5 if now%1==0 then for id,e in pairs(ents) do if e.born and not e.built and e.alive and now-e.born>=(grows or 25) then e.built=true end if e.gone and now>=e.gone then manager:OnEntityChange(id) ents[id]=nil end end if frontOn then frontTick() end end tock() end end
TunnelEntrance.GetIsInfested=function(s) return s.mature end do local o=brain.ExecuteTechId brain.ExecuteTechId=function(b,c,t,p) if t==kTechId.Shade then make('Shade',p.x).pos=p return true end local r=o(b,c,t,p) if r and t==kTechId.Crag then ents[nextId-1].pos=Vector(p.x,0,p.z) end return r end end
do local plain=Pathing.GetClosestPoint Pathing.GetClosestPoint=function(p) local f=plain(p) f.z=math.max(-20,math.min(20,f.z)) return f end end
function tried() local r for _,m in ipairs(log) do r=m:match('tries a tunnel behind the marines in (Room %d+)') or r end return r end
function rooms() local l={} for _,s in ipairs(spread) do local r=room(Vector(s.x,0,0)) if l[#l]~=r then l[#l+1]=r end end return table.concat(l,',') end
function exit() for _,e in ipairs(GetEntitiesForTeam('TunnelEntrance',2)) do if e.alive and e.pos.x>170 then return e end end end
function count(t) local n=0 for _,m in ipairs(log) do if m:find(t,1,true) then n=n+1 end end return n end frontTick=front math.randomseed(1)""")
    w.execute((root / "siegex/alien/Flank.lua").read_text(encoding="utf-8")); return w
# Two minutes without progress, then: the end by the hive, contamination, exit, contamination until it is grown, half of the bots.
w = flank(); w.execute("""crowd(6) pass(115) assert(#spread==0 and #GetEntitiesForTeam('TunnelEntrance',2)==0) pass(12) has('gets nowhere at the front') assert(#spread==0)
for _=1,60 do if not exit() then pass(1) end end assert(#spread>=1 and exit(),table.concat(log,'\\n')) local e=exit() assert(e.pos.x>185 and e.pos.x<375) assert(spread[1].at<e.born) assert(room(Vector(spread[1].x,0,0))~='Room 3')
pass(20) assert(#spread>=2 and not e.built) pass(10) assert(e.built) has('has its tunnel behind the marines') has('sends 3 through the tunnel') local n=#spread pass(60) assert(#spread==n+4,#spread-n) e.mature=true n=#spread pass(60) assert(#spread==n)
-- Beside it a Crag, then a Shade, once each; the front's own rest between two Crags is another.
local function by(c) local n,x=0 for _,b in ipairs(GetEntitiesForTeam(c,2)) do if b.alive and (b.pos-e.pos):GetLength()<9 then n,x=n+1,b end end return n,x end local c,crag=by('Crag') local s,shade=by('Shade') assert(c==1 and s==1 and crag.id<shade.id,c..' '..s) has('put down a Shade by the tunnel behind the marines in')
-- Lost ones are put down again, three of each in all, but not while more marines than aliens are seen there.
local m1=make('Onos',e.pos.x,1) m1.pos=Vector(e.pos.x,0,e.pos.z) crag.alive=false pass(40) assert(by('Crag')==0) m1.alive=false for i=1,3 do pass(40) c,crag=by('Crag') assert(c==(i<3 and 1 or 0),i) if crag then crag.alive=false end end
-- Each group sees its own marker; the attack's is hidden from those who go through.
local m=make('Pheromone',160) m.kind=901 m.GetType=function(s) return s.kind end A.flankOthers(m) local a,b=0,0
for _,p in ipairs(gServerBots) do p:GenerateMove() assert(not p.sees[902]) if p.sees[901] then a=a+1 end end assert(a==6) m.kind=903 for _,p in ipairs(gServerBots) do p:GenerateMove() if p.sees[903] then b=b+1 end end assert(b==3,b) assert(m:GetType()==903)
-- Lost: the markers go, the next one in another room after two more minutes without progress.
local was=tried() e:Kill() pass(2) has('lost its tunnel behind the marines') assert(#GetEntitiesForTeam('Pheromone',2)==1,'markers '..#GetEntitiesForTeam('Pheromone',2)) local k=#spread pass(100) assert(#spread==k,'too soon') pass(90) assert(#spread>k,'no second') assert(tried()~=was,was)""")
# Progress starts the time again: buildings lost, or the front pushed back. New buildings are none.
flank().execute("""pass(100) local g=GetEntitiesForTeam('Armory',1) for i=1,3 do g[i].alive=false end pass(70) assert(count('gets nowhere')==0) build('Armory',157) pass(30) assert(count('gets nowhere')==1)""")
flank().execute("pass(100) for _,c in ipairs({'Armory','Sentry','PhaseGate'}) do for _,e in ipairs(GetEntitiesForTeam(c,1)) do e.alive=false end end build('Armory',240) pass(100) assert(count('gets nowhere')==0)")
# The exit destroyed while it grows: another room each time, and a longer rest after three.
flank().execute("""grows=25 local seen={} for i=1,3 do for _=1,240 do pass(1) local e=exit() if e then local r=tried() assert(not seen[r],r) seen[r]=true pass(3) e:Kill() pass(1) break end end end
local n=0 for _ in pairs(seen) do n=n+1 end assert(n==3,n) assert(count('the exit was destroyed')==3) local k=#spread pass(150) assert(#spread==k) pass(120) assert(#spread>k)""")
# Marines seen there: not chosen, or given up; a marine nobody has seen does not count.
flank().execute("for x=180,390,15 do make('Onos',x,1) end pass(200) assert(#spread==0) has('no quiet room')")
flank().execute("for x=180,390,15 do make('Onos',x,1).unseen=true end pass(200) assert(#spread>0)")
flank().execute("noContam=true pass(125) for x=180,390,15 do make('Onos',x,1) end pass(5) has('marines are there')")
# Not before the doors, not once the siege doors are open, not switched off, not without the biomass. No bots: no error.
flank().execute("opened=false pass(300) assert(#spread==0) opened=true siegeOpen=true pass(300) assert(#spread==0)")
flank(botAlienFlank=False).execute("pass(300) assert(#spread==0 and count('behind the marines')==0)")
flank(botAlienFlankSupport=False).execute("crowd(6) pass(300) has('has its tunnel') assert(#GetEntitiesForTeam('Crag',2)+#GetEntitiesForTeam('Shade',2)==0)")
flank(botAlienFlankAfter=30).execute("pass(75) assert(#spread>0)")
flank().execute("noTech=true pass(300) assert(#spread==0) assert(count('cannot contaminate yet')==1) noTech=false pass(60) assert(#spread>0)")
flank().execute("noSpot=true pass(400) assert(not exit()) res=1000")
# With every tunnel in use the one of the front stays.
w = flank(); w.execute("""hiveCount=1 local function pair(x) local a=manager:CreateTunnelEntrance(Vector(8,0,0),kTechId.EntryOne and (x==120 and 2 or 1)) end
frontOn=true for i,o in ipairs(squad) do o.pos=Vector(120+i,0,0) end pass(110) local e for _,t in ipairs(GetEntitiesForTeam('TunnelEntrance',2)) do if t.alive and t.pos.x>100 and t.pos.x<150 then e=t end end assert(e,'no front tunnel')
pass(400) assert(e.alive and not e.killWithoutCollapse) assert(count('has its tunnel behind the marines')>0,table.concat(log,'\\n'))""")
# Out of sight: away from power nodes and known buildings, the spread and the exit's own contaminations too.
w = flank(); w.execute("""function gap(s) local g=99 for _,e in ipairs(nodes) do g=math.min(g,(e.pos-s.p):GetLength()) end for i=1,nextId-1 do local e=ents[i] if e and e.building and e.alive and not e.unseen then g=math.min(g,(e.pos-s.p):GetLength()) end end return g end
local old=brain.ExecuteTechId brain.ExecuteTechId=function(b,c,t,p) local r=old(b,c,t,p) if r and t==900 then spread[#spread].p=Vector(p.x,0,p.z) end return r end
for x=180,390,40 do build('Extractor',x+12) end crowd(4) pass(200) assert(#spread>1) assert(gap(spread[1])>=11,gap(spread[1])) for _,s in ipairs(spread) do assert(gap(s)>7.5,gap(s)) end has('m from the nearest power node, resource node or building')""")
# Resource nodes are avoided although no extractor has been seen on them.
w = flank(); w.execute("""res={} Shared.GetEntitiesWithClassname=function(c) return c=='PowerPoint' and nodes or c=='ResourcePoint' and points or {} end points={} for x=180,390,40 do for _,z in ipairs({-15,15}) do local e=make('ResourcePoint',x+18,1) e.pos=Vector(x+18,0,z) points[#points+1]=e end end
res=1000 local old=brain.ExecuteTechId brain.ExecuteTechId=function(b,c,t,p) local r=old(b,c,t,p) if r and t==900 then spread[#spread].p=Vector(p.x,0,p.z) end return r end
crowd(4) pass(200) assert(#spread>1) for _,s in ipairs(spread) do for _,e in ipairs(points) do assert((e.pos-s.p):GetLength()>7.5,(e.pos-s.p):GetLength()) end end""")
# Marines build beside it before the contamination: another place. An unseen building is not known.
flank().execute("noContam=true pass(135) local n=count('tries a tunnel') assert(n==1) for x=170,395,10 do for z=-24,24,12 do build('Extractor',x).pos.z=z end end pass(6) assert(count('marines are there')+count('built beside it')==1)")
# No hidden place anywhere: still the best there is.
flank().execute("for x=170,400,10 do for z=-24,24,12 do local e=make('PowerPoint',x,1) e.pos=Vector(x,0,z) nodes[#nodes+1]=e end end pass(200) assert(#spread>0) has('no better place')")
# Shut in right beside the Command Station: another place near it will do. No way at all: said once, tried again.
w = flank(); w.execute("""local plain=Pathing.GetPathPoints Pathing.GetPathPoints=function(a,b,l) if a.x>380 and (none or (a-Vector(400,0,0)):GetLength()<7) then return false end return plain(a,b,l) end pass(200) assert(#spread>0)""")
w = flank(); w.execute("""none=true local plain=Pathing.GetPathPoints Pathing.GetPathPoints=function(a,b,l) if a.x>380 and none then return false end return plain(a,b,l) end pass(300) assert(#spread==0 and count('finds no way on foot')==1) none=nil pass(90) assert(#spread>0)""")
# Three buildings lost and put up again and again: one and a half times the time, no longer.
flank().execute("""local n=0 for i=1,17 do pass(10) if i%4==0 then for _,e in ipairs(GetEntitiesForTeam('Armory',1)) do e.alive=false end elseif i%4==2 then for k=1,4 do build('Armory',155+k) end end end assert(count('gets nowhere')==0) pass(25) assert(count('gets nowhere')==1)""")
print("Tunnel behind the marines: stall, room, contamination first, renewal, Crag and Shade, groups, other rooms, sight, limits passed")
