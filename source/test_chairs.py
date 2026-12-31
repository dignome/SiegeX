"""The bot commander's Command Stations: the free tech point of the base, and what the stations become. And the
nodes: where a way is measured from when the base is shut in."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
src=(Path(__file__).resolve().parents[1]/'output/lua/siegex/MarineBots.lua').read_text()
cut=lambda a,b: src[(i:=src.index(a)):src.index(b,i)]
vm=LuaRuntime(); vm.execute("""V={} V.__index=V function Vector(x,y,z)return setmetatable({x=x,y=y,z=z},V)end V.__sub=function(a,b)return Vector(a.x-b.x,a.y-b.y,a.z-b.z)end
function V:GetLength()return math.sqrt(self.x^2+self.y^2+self.z^2)end
kTechId={} for _,n in ipairs{'None','CommandStation','ElectronicSupply','ExplosiveSupply','StandardSupply','ArmorSupply','ElectronicStation','ExplosiveStation','StandardStation','ArmorStation','MACEMPBlast','GrenadeLauncherUpgrade','DragonBreath','ArmorRegen'}do kTechId[n]=n end
function EnumToString(e,v)return v end kTeam1Index,kTeam2Index=1,2 config={botMarineBaseStations=90,botMarineChairs={"ElectronicSupply","ExplosiveSupply","StandardSupply","ArmorSupply"}}
now=0 res=200 W={CommandStation={},Player={},Marine={},TechPoint={}} function ientitylist(t)return ipairs(t)end Shared={GetEntitiesWithClassname=function(c)return W[c]end}
function GetEntitiesForTeam(c)return W[c]end function GetEntitiesForTeamWithinRange(c)return W[c]end function practice()return false end
function busy(c)return c.r~=nil end function GetIsPointOnInfestation()return dirt end function GetCostForTech()return 20 end function budget()return 0 end spot=Vector(60,0,0) function nearest()return gate end
function SiegeXBotPhase()return false,false,false end com={} function botCommander()return com end
function cc(x,id)local e={t=id or 'CommandStation',built=true} function e:GetOrigin()return Vector(x,0,0)end function e:GetIsAlive()return true end function e:GetIsBuilt()return self.built end function e:GetTechId()return self.t end function e:GetResearchingId()return self.r end W.CommandStation[#W.CommandStation+1]=e return e end
function tp(id,x,room)local e={} function e:GetId()return id end function e:GetOrigin()return Vector(x,0,0)end function e:GetAttached()return self.a end function e:GetLocationName()return room end W.TechPoint[#W.TechPoint+1]=e return e end
start=tp(1,0,'Base') start.a=true near=tp(2,8,'Base') far=tp(3,70,'Else') done={}
rules={GetTeam1=function()return {startTechPoint=start,GetTeamResources=function()return res end,GetTechTree=function()return {GetTechNode=function(_,id)return {GetAvailable=function()return true end,GetResearched=function()return done[id] or false end,GetResearching=function()return false end,GetTechId=function()return id end}end}end}end,GetGameStartTime=function()return 0 end}
log={} function execute(c,node,host,pos)local id=node:GetTechId() log[#log+1]=id if id=='CommandStation' then local n=cc(pos.x) n.built=false near.a=true elseif id:find('Supply') then host.r=id else done[id]=true end return true end
function finish()for _,c in ipairs(W.CommandStation)do if c.r then c.t=c.r:gsub('Supply','Station') c.r=nil end c.built=true end end""")
vm.execute(cut('local function stationOf','local nextBuild,nextFront').replace('local function chairs','function chairs'))
vm.execute("""cc(0) assert(SiegeXChairRefused('StandardSupply') and not SiegeXChairRefused('ElectronicSupply') and not SiegeXChairRefused('CommandStation'))
chairs(rules,5) assert(log[1]=='ElectronicSupply') chairs(rules,7) assert(#log==1) finish() chairs(rules,40) assert(log[2]=='MACEMPBlast') chairs(rules,42) assert(#log==2)
chairs(rules,100) assert(#log==2,'waits for the front gate') gate=true dirt=true chairs(rules,102) assert(#log==2) dirt=false chairs(rules,104) assert(log[3]=='CommandStation' and #W.CommandStation==2)
chairs(rules,120) assert(#log==3) finish() chairs(rules,130) assert(log[4]=='ExplosiveSupply') finish() chairs(rules,140) assert(log[5]=='GrenadeLauncherUpgrade') chairs(rules,200) assert(#log==5,'not the tech point elsewhere')""")
print('Command Stations: order, upgrades, second tech point passed')
vm.execute("""function findHomeStart()end function homeFloor(h)return h end function marine(x)return {GetOrigin=function()return Vector(x,0,0)end,GetIsAlive=function()return true end}end
function approach(from,pos)if from.x>=20 then return (from-pos):GetLength(),pos end end """+cut('local function wayFromTeam','-- A deferred query').replace('local function','function'))
vm.execute("""assert(not wayFromTeam(Vector(0,0,0),Vector(50,0,0))) W.Marine={marine(5)} assert(not wayFromTeam(Vector(0,0,0),Vector(50,0,0))) W.Marine={marine(5),marine(30)} assert(wayFromTeam(Vector(0,0,0),Vector(50,0,0))==50)""")
print('Nodes with the base shut in passed')
