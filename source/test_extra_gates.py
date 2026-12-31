"""Extra positions of the marine bot commander (phaseGates): order, places, what goes wrong, and the front position first. No arguments."""
from pathlib import Path
here = Path(__file__).resolve().parent
exec((here / "test_front_portals.py").read_text().split('lua.execute("""\nnearestStub')[0].replace("__file__", repr(str(here / "x"))))
lua.execute("""
GetCheckSentryLimit=function()return true end GetEntitiesWithMixinForTeamWithinRange=function(_,_,p,r) local f={} for _,l in pairs(world) do for _,e in ipairs(l) do if (e.pos-p):GetLength()<=r then f[#f+1]=e end end end return f end
local buy=com.ProcessTechTreeActionForEntity
com.ProcessTechTreeActionForEntity=function(s,tech,pos) buy(s,tech,pos) local id=tech:GetTechId() local l=world[id] l[#l].linked=true l[#l].GetLocationName=function() return pos.x>80 and "Far" or pos.x<-30 and "West" or "Base" end bought[#bought]=id.."@"..(pos.x<-30 and "far" or pos.x<30 and "home" or pos.x<80 and "front" or "far") return true end
said={} SiegeXBotDebug=nil kSiegeConfig.botMarineLog=true Shared.Message=function(t) said[#said+1]=t end
function heard(t) for _,s in ipairs(said) do if s:find(t,1,true) then return s end end end
gates=function(...) kSiegeConfig.botMarineExtraGates={sg_test={...}} end
weld=5000 rules.GetSiegeDoorTimes=function()return 4000,5000,6000 end rules.GetFrontDoorsOpen=function() return opened end
start=0 rules.GetGameStartTime=function() return start end t=50
function round() start=t t=t+46 bought={} said={} end
function go(n) for i=1,n do t=t+1 step(t) end return table.concat(bought," ") end""")
lua.execute((root / "siegex/MarineBots.lua").read_text())
lua.execute("""X=SiegeXMarineExtras
local function far(s) local n={} for id in s:gmatch("(%w+)@far") do n[#n+1]=id end return table.concat(n," ") end
-- None given: nothing changes. One: after the front position, in this order, no portals and no lab.
reset() round() assert(far(go(60))=="" and X.lacks()==nil and #X.standing()==0)
reset() round() gates({100,0,0}) assert(X.lacks()=="extra position 1") go(1) local w=world.PhaseGate world.PhaseGate={} assert(X.waits():find('the base has no'),X.waits()) world.PhaseGate={gate} assert(X.waits():find('front position has no finished Phase Gate')) world.PhaseGate=w
local s=go(120) assert(far(s)=="PhaseGate Armory SentryBattery Sentry Sentry Sentry",s) assert(s:find("Sentry@front.*PhaseGate@far"),s) assert(X.lacks()==nil and #X.standing()==1 and X.standing()[1].x==100,s)
assert(heard("Extra position 1 at") and heard("m from base on foot") and heard("has all it gets"))
assert(SiegeXMarineFrontSpot().x==60)
assert(X.waits()==nil) 
-- One of its buildings is not built yet; the gate is lost and bought again; the list gets longer in the middle of the round.
world.Sentry[#world.Sentry].unbuilt=true assert(X.lacks()=="Sentry at extra position 1") world.Sentry[#world.Sentry].unbuilt=nil
for i,g in ipairs(world.PhaseGate) do if g.pos.x>80 then table.remove(world.PhaseGate,i) break end end assert(#X.standing()==0) bought={} assert(far(go(60))=="PhaseGate" and #X.standing()==1)
bought={} gates({100,0,0},{-60,0,0}) go(5) assert(#X.standing()==1) go(150) assert(#X.standing()==2 and select(2,far(table.concat(bought," ")):gsub("PhaseGate",""))==1,table.concat(bought," "))
gates() go(2) assert(#X.standing()==0 and X.lacks()==nil)
-- Two at once, taken in turns, both finished. Enemies at one: the other goes on.
reset() world.Player={} round() gates({100,0,0},{-60,0,0}) go(220) assert(X.lacks()==nil and #X.standing()==2,X.lacks())
reset() local foe=new("Player",100) local plain=GetEntitiesForTeamWithinRange GetEntitiesForTeamWithinRange=function(c,n,p,r) if c=="Player" and n==1 then return {} end return plain(c,n,p,r) end
round() go(150) assert(#X.standing()==1 and X.standing()[1].x==-60) world.Player={} go(150) assert(#X.standing()==2) GetEntitiesForTeamWithinRange=plain
-- No sentries wanted: gate and Armory. The front doors open: still built.
reset() round() gates({100,0,0}) kSiegeConfig.botMarineFrontSentries=0 opened=true new("Player",60) local both=GetEntitiesForTeamWithinRange GetEntitiesForTeamWithinRange=function(c,n,p,r) if c=="Player" and n==2 then return {} end return both(c,n,p,r) end s=go(90) GetEntitiesForTeamWithinRange=both assert(far(s)=="PhaseGate Armory",s) assert(X.lacks()==nil) kSiegeConfig.botMarineFrontSentries=3 opened=nil world.Player={}
-- The front position cannot be finished: 45 seconds, then the others get their turn.
reset() round() local place=GetRandomBuildPosition GetRandomBuildPosition=function(id,p,r) if id=="SentryBattery" and p.x<80 then return end return place(id,p,r) end s=go(40) assert(far(s)=="",s) s=go(90) assert(far(s):find("^PhaseGate Armory"),s) GetRandomBuildPosition=place
-- Unfit places are left out and said once; they are not waited for.
reset() round() gates({130,0,0},{75,0,0},{10,0,0}) local power=GetPowerPointForLocation GetPowerPointForLocation=function(n) return n~="Alien Hive" end go(60)
assert(far(table.concat(bought," "))=="" and X.lacks()==nil and heard("Alien Hive has no power node") and heard("bots' front position") and heard("marines' base")) local n=0 for _,s in ipairs(said) do if s:find("is left out",1,true) then n=n+1 end end assert(n==3,n) GetPowerPointForLocation=power
-- No way there yet: told once, waited for a while only, and built once there is one.
reset() round() gates({100,0,0}) local paths=Pathing.GetPathPoints Pathing.GetPathPoints=function(a,b,p) if shut and b.x>85 then return false end return paths(a,b,p) end shut=true go(90) assert(X.lacks()==nil and heard("cannot walk there yet") and far(table.concat(bought," "))=="",X.lacks()) shut=nil go(90) assert(X.lacks()==nil and #X.standing()==1)
assert(X.problem(Vector(100,0,20),{Vector(100,0,0)}):find("another extra") and X.problem(Vector(-60,0,0),{Vector(100,0,0)})==nil) assert(X.problem(Vector(-60,0,0),nil,Vector(-50,0,0)):find("front position") and X.problem(Vector(-60,0,0),nil,false)==nil and X.doorGap(Vector(-60,0,0))~=0)
for _,s in ipairs(said) do assert(not s:find(".lua",1,true),s) end""")
print("Extra positions passed")
