"""Marine bots wait with their Exos until the front is built, or the front doors are about to open. No arguments."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
code=(Path(__file__).resolve().parents[1]/'output/lua/siegex/ExoAfterFront.lua').read_text()
vm=LuaRuntime(); vm.globals().code=code
vm.execute("""V={} V.__index=V function Vector(x,y,z) return setmetatable({x=x,y=y,z=z},V) end V.__sub=function(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end function V:GetLength() return math.sqrt(self.x^2+self.y^2+self.z^2) end
yes=function() return true end now=0 notes={} said={} kTeam1Index=1 kTechId={InfantryPortal=1} kStructureBuildNearClass=2 near=false function LookupTechData() return near end
Shared={GetTime=function() return now end,Message=function(m) said[#said+1]=m end} Event={Hook=function(_,f) tick=f end}
Server={GetOwner=function(p) return {GetIsVirtual=function() return p.bot end} end} SiegeXBotDebug={note=function(_,t) notes[#notes+1]=t end}
kSiegeConfig={botMarineExosAfterFront=true,botMarineFrontPortals=2,botMarineFrontDefenses=true,botMarineFrontSentries=3}
start=0 open=false rules={GetGameStarted=yes,GetGameStartTime=function() return start end,GetSiegeDoorTimes=function() return 240 end,GetTeam1=function() return {startTechPoint={GetOrigin=function() return Vector(100,0,0) end}} end}
function GetGamerules() return rules end function SiegeXBotPhase() return open,false,false end com={} function SiegeXMarineCommander() return com end front=Vector(0,0,0) function SiegeXMarineFrontSpot() return front end
ents={} function add(class,built) local e={class=class,built=built~=false} e.isa=function(_,c) return c==class end e.GetClassName=function() return class end e.GetIsAlive=function() return not e.dead end e.GetIsBuilt=function() return e.built end e.GetLocationName=function() return 'Front' end ents[#ents+1]=e return e end
function GetEntitiesWithMixinForTeamWithinRange(_,_,p,r) assert(r==14) return ents end function GetEntitiesForTeam(c) local t={} for _,e in ipairs(ents) do if e.class==c then t[#t+1]=e end end return t end
bot,human={bot=true},{bot=false} mounted={name='MountExosuit',weight=9}
kMarineBrainObjectiveActions={function() return {name='BuyExo',weight=5} end,function() return {name='BuyJetpack',weight=5} end} kMarineBrainActions={function() return mounted end}
SiegeTEHGetMarineBuildPhase=function() return now-start<60 end
teh=assert(loadstring("return function() if SiegeTEHGetMarineBuildPhase() then return 'builds' end return 'exo' end","@lua/CNBalance/SiegeBotOnosRush.lua"))()
other=assert(loadstring("return function() if SiegeTEHGetMarineBuildPhase() then return 'builds' end return 'exo' end","@lua/ENFixes/MarineBrain_Data.lua"))()
assert(loadstring(code))()
function at(t) now=start+t tick() return teh() end function buys(p) return kMarineBrainObjectiveActions[1](nil,nil,p or bot).weight>0,kMarineBrainActions[1](nil,nil,p or bot).weight>0 end
function held(t) local b,m=(at(t)=='builds') assert(b==SiegeXExoAfterFront.holds() or t<60) local x,y=buys() assert(x==y and x~=b,t) return b end""")
vm.execute("""assert(held(10)) assert(held(100)) assert(other()=='exo') assert(kMarineBrainObjectiveActions[2](nil,nil,bot).weight==5) local x,y=buys(human) assert(x and y)       -- only bots, only Exos, only TEH's hand-out
local gate=add('PhaseGate',false) assert(held(101)) gate.built=true assert(held(102)) add('Armory') assert(held(103)) add('InfantryPortal') add('InfantryPortal') assert(held(104))
add('SentryBattery') for i=1,3 do assert(held(104+i)) add('Sentry') end local obs=add('Observatory',false) add('PrototypeLab',false) add('Extractor',false) assert(held(110)) obs.built=true
assert(#notes==0 and not held(111) and #notes==1 and notes[1]:find('is built')) gate.dead=true assert(not held(112)) assert(#notes==1)             -- once built it stays that way for the round
start=1000 assert(held(100)) front=nil assert(held(200)) assert(held(229)) assert(not held(230) and notes[2]:find('open in 10 s and the front position is not done %(no front position yet%)')) assert(not held(235)) open=true assert(not held(300) and #notes==2)
start=2000 assert(not held(100)) open=false front=Vector(0,0,0) assert(held(101)) com=nil assert(not held(102)) com={} assert(held(103))          -- doors open early; a human commander
kSiegeConfig.botMarineExosAfterFront=false assert(not held(104)) kSiegeConfig.botMarineExosAfterFront=true assert(held(105)) gate.dead=false
start=3000 ents={} add('PhaseGate') add('AdvancedArmory') near=true assert(held(100)) kSiegeConfig.botMarineFrontSentries=0 assert(not held(101))      -- without TEH no portals; no sentries wanted
start=4000 local f=GetEntitiesWithMixinForTeamWithinRange GetEntitiesWithMixinForTeamWithinRange=error assert(not held(100) and #said==1) GetEntitiesWithMixinForTeamWithinRange=f assert(not held(101) and #said==1)""")
# The game's own rules without TEH: nothing to wrap, the lists do it.
vm.execute("""SiegeTEHGetMarineBuildPhase=nil start=5000 ents={} now=5100 tick() local x,y=buys() assert(not x and not y and SiegeTEHGetMarineBuildPhase==nil)""")
# A dropped Exo does not let a bot in while they wait; a bot that has one all the same is told once.
vm.execute("""start=6000 now=6100 ents={} notes={} Exosuit={GetIsValidRecipient=function() return true end} tick() assert(SiegeXExoAfterFront.holds() and not Exosuit:GetIsValidRecipient(bot) and Exosuit:GetIsValidRecipient(human))
local x=add('Exo') x.bot=true x.GetName=function() return 'Rex' end x.GetOrigin=function() return Vector(1,2,3) end now=6101 tick() now=6102 tick() assert(#notes==1 and notes[1]:find('Rex has an Exo at 1.0 2.0 3.0'),#notes)
now=6235 tick() assert(not SiegeXExoAfterFront.holds() and Exosuit:GetIsValidRecipient(bot))""")
# What gives a bot an Exo meanwhile is named in the log.
vm.execute("""start=6500 now=6600 ents={} notes={} given=0 Marine={GiveDualExo=function() given=given+1 return 'exo' end} function Class_ReplaceMethod(c,n,f) _G[c][n]=f end tick() assert(SiegeXExoAfterFront.holds())
local shop=assert(loadstring("return function(p) local e=Marine.GiveDualExo(p) return e end","@lua/Some/Shop.lua"))() bot.GetName=function() return 'Rex' end assert(shop(bot)=='exo' and given==1 and notes[1]:find('Rex is given an Exo by Shop.lua:1',1,true),notes[1]) shop(human) assert(#notes==1)""")
# Extra positions are waited for as well, no longer than the front.
vm.execute("""start=7000 now=7100 ents={} notes={} add('PhaseGate') add('Armory') kSiegeConfig.botMarineFrontSentries=0 kSiegeConfig.botMarineFrontPortals=0 local left='extra position 1' SiegeXMarineExtras={lacks=function() return left end}
tick() assert(SiegeXExoAfterFront.holds() and #notes==0) left=nil now=7101 tick() assert(not SiegeXExoAfterFront.holds() and notes[1]:find('is built'))
start=8000 left='extra position 1' now=8100 tick() assert(SiegeXExoAfterFront.holds()) now=8231 tick() assert(not SiegeXExoAfterFront.holds() and notes[2]:find('extra position 1')) SiegeXMarineExtras=nil""")
# TEH's money pass buys no Exo for a bot meanwhile, but anything else, and for a player everything.
vm.execute("""start=9000 now=9100 ents={} notes={} bought=0 EnumToString=function(_,id) return id end Marine={ProcessBuyAction=function(_,ids) bought=bought+1 return true end} tick() assert(SiegeXExoAfterFront.holds())
assert(Marine.ProcessBuyAction(bot,{'DualMinigunExosuit'})==false and bought==0) assert(Marine.ProcessBuyAction(bot,{'Shotgun'}) and Marine.ProcessBuyAction(human,{'DualMinigunExosuit'}) and bought==2)
now=9235 tick() assert(not SiegeXExoAfterFront.holds() and Marine.ProcessBuyAction(bot,{'DualMinigunExosuit'}) and bought==3)""")
print('Exos after the front passed')
