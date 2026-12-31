"""With TEH: Armory, Advanced Armory, two Prototype Labs, Jetpack and Exosuit upgrade as fast as it goes (FastLabs.lua),
and what TEH's plan has to leave alone meanwhile. No arguments."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
code=(Path(__file__).resolve().parents[1]/'output/lua/siegex/FastLabs.lua').read_text()
def game(teh=True):
    vm=LuaRuntime(unpack_returned_tuples=True); vm.execute("""
    Server=true kSiegeConfig={botMarineLabsReady=0} kTeam1Index=1 now=100 start=100 money=200 bought={} siege=false deny={}
    V={} V.__index=V function Vector(x,y,z) return setmetatable({x=x,y=y,z=z},V) end V.__sub=function(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end
    function V:GetLength() return math.sqrt(self.x^2+self.y^2+self.z^2) end
    kTechId={} for i,n in ipairs({'None','Armory','AdvancedArmory','AdvancedArmoryUpgrade','PrototypeLab','JetpackPrototypeLab','ExosuitPrototypeLab','CannonPrototypeLab','JetpackProtoUpgrade','ExosuitProtoUpgrade','CannonProtoUpgrade','ShotgunTech','MinesTech','GrenadeTech','CombatBuilderTech','PhaseTech','CommandStation'}) do kTechId[n],kTechId[i]=i,n end
    function EnumToString(_,v) return kTechId[v] end Shared={GetTime=function() return now end} Event={Hook=function(_,f) tick=f end}
    ents={} cost={Armory=10,PrototypeLab=25,AdvancedArmoryUpgrade=25,JetpackProtoUpgrade=25,ExosuitProtoUpgrade=20,CannonProtoUpgrade=15}
    turns={AdvancedArmoryUpgrade='AdvancedArmory',JetpackProtoUpgrade='JetpackPrototypeLab',ExosuitProtoUpgrade='ExosuitPrototypeLab',CannonProtoUpgrade='CannonPrototypeLab'}
    function thing(class,x,built,arena) local e={class=class,tech=class,at=now,built=built,alive=true,arena=arena,res=kTechId.None}
      function e:GetIsAlive() return self.alive end function e:GetIsBuilt() return self.built end function e:GetOrigin() return Vector(x,0,0) end
      function e:GetTechId() return kTechId[self.tech] end function e:GetResearchingId() return self.res end ents[#ents+1]=e return e end
    function GetIsUnitActive(e) return e.built and not e.dark end SiegeXPractice={inside=function(e) return e.arena end}
    function GetEntitiesForTeamWithinRange(c,_,p,r) local l={} for _,e in ipairs(ents) do if e.class==c and (e:GetOrigin()-p):GetLength()<=r then l[#l+1]=e end end return l end
    function has(t) for _,e in ipairs(ents) do if e.tech==t and e.alive and e.built and not e.arena then return true end end return false end
    com={GetTechTree=function() return {GetHasTech=function(_,id) return has(kTechId[id]) end,GetTechNode=function() return {} end} end}
    doors=1e6 rules={GetSiegeDoorTimes=function() return doors,1050,1410 end,GetGameStarted=function() return true end,GetGameStartTime=function() return start end,GetTeam1=function() return {startTechPoint={GetOrigin=function() return Vector(0,0,0) end}} end}
    function GetGamerules() return rules end function SiegeXBotPhase() return false,siege,false end
    n=0 function GetRandomBuildPosition() if nowhere then return end n=n+1 return Vector(far or n%15,0,0) end
    brain={ExecuteTechId=function(_,_,id,pos,host) local name=kTechId[id] assert(not SiegeXFastLabs.holds(com,id),name)
      if deny[name] or money<cost[name] or name=='PrototypeLab' and not has('AdvancedArmory') then return end
      money=money-cost[name] bought[#bought+1]=string.format('%s %.1f',name,now-start)
      if turns[name] then assert(host.res==kTechId.None and host.built) host.res,host.till=id,now+10 else thing(name,pos.x,false) end return true end}
    human=false function SiegeXMarineCommander() if not human then return com,brain,rules end end
    function step(s) for i=1,s*10 do now=now+.1 for _,e in ipairs(ents) do
       if not e.built and now-e.at>=14 then e.built=true end if e.till and now>=e.till then e.tech,e.res,e.till=turns[kTechId[e.res]],kTechId.None,nil end end tick() end end
    function holds(t) return SiegeXFastLabs.holds(com,kTechId[t]) end thing('CommandStation',0,true)""")
    if teh: vm.execute("MarineComPlan={}")
    vm.execute(code); return vm
def names(vm): return [v for v in vm.globals().bought.values()]
v=game(); v.execute("""thing('Armory',3,true,true) thing('PrototypeLab',4,true,true)      -- those of the pre-combat arena do not count
step(1) assert(#bought==1 and holds('ShotgunTech') and holds('MinesTech') and holds('CannonProtoUpgrade') and not holds('PhaseTech') and SiegeXFastLabs.active())
assert(not holds('AdvancedArmoryUpgrade')) step(16) assert(not holds('ShotgunTech') and holds('AdvancedArmoryUpgrade')) step(12) assert(#bought==4,#bought)
step(14) assert(holds('JetpackProtoUpgrade') and holds('ExosuitProtoUpgrade') and not holds('CannonProtoUpgrade')) step(40)
assert(has('JetpackPrototypeLab') and has('ExosuitPrototypeLab') and not SiegeXFastLabs.active() and not holds('JetpackProtoUpgrade'))""")
print(names(v)); assert [n.split()[0] for n in names(v)]==['Armory','AdvancedArmoryUpgrade','PrototypeLab','PrototypeLab','JetpackProtoUpgrade','ExosuitProtoUpgrade']
# ready at 2:30: Armory and its upgrade at once, labs a minute before, upgrades ten seconds before
v=game(); v.execute("""kSiegeConfig.botMarineLabsReady=150 step(80) assert(#bought==2 and has('AdvancedArmory') and holds('PrototypeLab') and holds('JetpackProtoUpgrade') and holds('ExosuitProtoUpgrade') and not holds('ShotgunTech') and not holds('PhaseTech'))
step(20) assert(#bought==4 and not holds('PrototypeLab') and holds('JetpackProtoUpgrade')) step(39) assert(#bought==4)
step(3) assert(#bought==6) step(10) assert(has('JetpackPrototypeLab') and has('ExosuitPrototypeLab') and now-start<153)""")
print('ready at 2:30:',names(v))
# too little money, no place yet, an Armory without power: it goes on when it can, and never buys twice
v=game(); v.execute("money=12 nowhere=true step(5) assert(#bought==0) nowhere=false step(30) assert(#bought==1) money=60 step(12) assert(#bought==3) money=0 step(40) assert(#bought==3) money=200 step(60) assert(#bought==6,#bought) step(100) assert(#bought==6)")
v=game(); v.execute("step(5) ents[2].dark=true step(40) assert(#bought==1) step(80) assert(not holds('ShotgunTech')) ents[2].dark=false step(60) assert(#bought==6)")
# labs that are not counted: four at most
v=game(); v.execute("step(20) far=99 step(100) local n=0 for _,b in ipairs(bought) do if b:find('PrototypeLab ') then n=n+1 end end assert(n==4,n)")
# TEH's plan already has some of it: only the rest is bought
v=game(); v.execute("thing('Armory',2,true).tech='AdvancedArmory' thing('PrototypeLab',5,true).tech='JetpackPrototypeLab' step(40) assert(#bought==2 and has('ExosuitPrototypeLab'))")
# a human commander, no TEH, switched off, siege phase, a new round
v=game(); v.execute("human=true step(30) assert(#bought==0)")
v=game(False); v.execute("step(30) assert(#bought==0 and not holds('ShotgunTech') and not SiegeXFastLabs.active())")
v=game(); v.execute("kSiegeConfig.botMarineFastLabs=false step(30) assert(#bought==0 and not holds('ShotgunTech'))")
# early setting off: TEH's order, but the Jetpack lab ready 30 s before the front doors (4:00) at the latest
LATE="kSiegeConfig.botMarineFastLabs=false kSiegeConfig.botMarineJetpacksBefore=30 doors=240 "
v=game(); v.execute(LATE+"""step(69) assert(#bought==0) for _,t in ipairs({'ShotgunTech','PrototypeLab','AdvancedArmoryUpgrade','JetpackProtoUpgrade','ExosuitProtoUpgrade','CannonProtoUpgrade'}) do assert(not holds(t),t) end
step(32) assert(holds('GrenadeTech')==false and #bought==2) step(20) assert(#bought==3 and holds('ExosuitProtoUpgrade') and holds('CannonProtoUpgrade') and not holds('PrototypeLab') and SiegeXFastLabs.active())
step(30) assert(has('JetpackPrototypeLab') and now-start<210) step(60) assert(#bought==4 and not has('ExosuitPrototypeLab') and not holds('ExosuitProtoUpgrade'))""")
print('early setting off:',names(v))
v=game(); v.execute(LATE+"thing('Armory',2,true).tech='AdvancedArmory' thing('PrototypeLab',5,true).tech='JetpackPrototypeLab' step(230) assert(#bought==0)")      # TEH was sooner
v=game(); v.execute(LATE+"thing('Armory',2,true) thing('PrototypeLab',5,true).tech='ExosuitPrototypeLab' step(209) assert(has('JetpackPrototypeLab') and #bought==3)")
v=game(); v.execute(LATE+"kSiegeConfig.botMarineJetpacksBefore=false step(239) assert(#bought==0)")
# doors that open early pull the early setting forward too
v=game(); v.execute("kSiegeConfig.botMarineLabsReady=150 kSiegeConfig.botMarineJetpacksBefore=30 doors=120 step(91.5) assert(has('JetpackPrototypeLab') and has('ExosuitPrototypeLab'))")
v=game(); v.execute("siege=true step(30) assert(#bought==0)")
v=game(); v.execute("step(90) assert(#bought==6) ents={ents[1]} start=now money=200 step(90) assert(#bought==12)")
print('Fast Jetpack and Exosuit labs passed')
