"""Marines who count as swallowed with no Onos (DevourRescue.lua), with TEH's own Exo:CopyPlayerDataFrom. Argument: the lua folder of TEH's siege pack."""
import re, sys
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root = Path(__file__).resolve().parents[1] / "output/lua"; teh = Path(sys.argv[1])
exo = (teh / "Exo.lua").read_text(encoding="utf-8-sig", errors="replace").replace("\r\n", "\n")
copy = re.search(r"^( *)function Exo:CopyPlayerDataFrom\(.*?^\1end\b", exo, re.M | re.S).group()
lua = LuaRuntime(); lua.execute("""
V={} V.__index=V function Vector(x,y,z) if type(x)=='table' then return Vector(x.x,x.y,x.z) end return setmetatable({x=x,y=y,z=z},V) end V.__add=function(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end
Server={} now=0 log={} ents={} nextId=1 kTeam1Index=1 kSiegeConfig={} kTechId={Marine=1} CollisionRep,PhysicsMask={},{} ientitylist=ipairs function LookupTechData() end function EntityFilterOne() end
Shared={GetTime=function() return now end,Message=function(m) log[#log+1]=m end,GetEntitiesWithClassname=function(c) local l={} for _,e in pairs(ents) do if e.class==c then l[#l+1]=e end end return l end} Event={Hook=function(_,f) tick=f end}
E={} E.__index=E function E:isa(c) return self.class==c or c=='Marine' and (self.class=='JetpackMarine' or self.class=='DevouredPlayer') end
for _,n in ipairs({'Id','Name','Origin','Health','Armor','MaxArmor','MaxHealth','Parent'}) do E['Get'..n]=function(s) return s[n] end end function E:GetIsAlive() return not self.dead end function E:GetTeamNumber() return 1 end function E:GetMapName() return self.map end
function E:SetHealth(v) self.Health=v end function E:SetArmor(v) self.Armor=v end function E:SetVelocity() end function E:Kill() self.dead=true end
function E:GetWeapon(m) for _,w in ipairs(self.w) do if w.map==m then return w end end end function E:GetWeaponInHUDSlot(n) for _,w in ipairs(self.w) do if w.slot==n then return w end end end function E:RemoveWeapon(x) for i,w in ipairs(self.w) do if w==x then table.remove(self.w,i) end end end function E:SetActiveWeapon(m) self.active=m end
slots={axe=3,pistol=2,rifle=1,stomach=3} function weapon(m) return {map=m,slot=slots[m],GetMapName=function() return m end} end function E:GiveItem(m) self.w[#self.w+1]=weapon(m) end function DestroyEntity() end
names={marine='Marine',jetpackmarine='JetpackMarine',DevouredPlayer='DevouredPlayer'}
function add(map,x,over) local e=setmetatable({map=map,class=names[map] or map,Id=nextId,Name='m'..nextId,Origin=Vector(x or 0,0,0),Health=100,MaxHealth=100,Armor=0,MaxArmor=60,w=map=='DevouredPlayer' and {weapon('stomach')} or {weapon('rifle'),weapon('pistol'),weapon('axe')}},E) for k,v in pairs(over or {}) do e[k]=v end ents[nextId]=e nextId=nextId+1 return e end
function E:Replace(map,_,_,at) local n=add(map,at.x) n.previousMapName=self.map n.Name=self.Name n.Origin=at ents[self.Id]=nil last=n return n end
function GetEntitiesForTeam(c) local l={} for i=1,nextId-1 do local e=ents[i] if e and e:isa(c) then l[#l+1]=e end end return l end function GetHasRoomForCapsule() return not tight end function GetRandomSpawnForCapsule(_,_,p) return Vector(p.x+3,0,0) end Pathing={GetClosestPoint=function(p) return p end}
Marine={kMapName='marine'} JetpackMarine={kMapName='jetpackmarine'} DevouredPlayer={} DevouredViewModel={kMapName='stomach'} Axe={kMapName='axe'} Pistol={kMapName='pistol'} Player={CopyPlayerDataFrom=function() end} Exo={}
function run(s) for _=1,s*2 do now=now+.5 tick() end end function has(t) for _,m in ipairs(log) do if m:find(t,1,true) then return end end error(t..' not in '..table.concat(log,' / '),2) end""")
lua.execute(copy); lua.execute((root / "siegex/DevourRescue.lua").read_text())
lua.execute("""
-- The Exo does not give the stomach back; others as before.
local function pilot(map,before) local x=setmetatable({},{__index=Exo}) x:CopyPlayerDataFrom(add(map,0,{previousMapName=before})) ents={} return x.prevPlayerMapName end
assert(pilot('DevouredPlayer','jetpackmarine')=='jetpackmarine' and pilot('DevouredPlayer','exo')=='marine' and pilot('DevouredPlayer')=='marine' and pilot('marine')=='marine' and pilot('jetpackmarine')=='jetpackmarine')
-- One an Onos has is left alone. It dies: a second, then he is a marine, with what health and armor he had.
local onos=add('Onos') local d=add('DevouredPlayer',50,{Health=62,Armor=20,previousMapName='jetpackmarine'}) local w=add('Devour',0,{Parent=onos,eatingPlayerId=d.Id}) run(60) assert(ents[d.Id]==d and #log==0)
onos.dead=true run(1) assert(ents[d.Id]==d) run(1) assert(not ents[d.Id] and last.map=='jetpackmarine' and last.Health==62 and last.Armor==20 and last.Origin.x==50) has('a marine again at 50 0 0') run(10) assert(ents[last.Id]==last)
-- Never had one (out of an Exo), no room there. TEH's own release within the second goes before.
tight=true d=add('DevouredPlayer',80,{previousMapName='exo',Armor=500}) run(3) assert(last.map=='marine' and last.Origin.x==83 and last.Armor==60)
local before=last d=add('DevouredPlayer',90) run(1) ents[d.Id]=nil run(5) assert(last==before)
-- A dead one is the game's business; one at no real place respawns.
d=add('DevouredPlayer',1,{dead=true}) run(5) assert(last==before) ents[d.Id]=nil d=add('DevouredPlayer',0/0) run(3) assert(d.dead and last==before) ents[d.Id]=nil
-- The stomach as a weapon.
local j=add('jetpackmarine',5,{w={weapon('stomach')}}) run(3) assert(not j:GetWeapon('stomach') and j:GetWeapon('pistol') and j:GetWeapon('axe') and j.active=='pistol') j.w={weapon('rifle'),weapon('stomach')} run(3) assert(j.active=='rifle')
-- An error is told once and does not stop it for good. Without TEH: nothing.
local n,get=#log,GetEntitiesForTeam GetEntitiesForTeam=function() error('x') end run(100) assert(#log==n+1) GetEntitiesForTeam=get d=add('DevouredPlayer',7) run(40) assert(not ents[d.Id])
DevouredPlayer=nil d=add('DevouredPlayer',7) run(10) assert(ents[d.Id])""")
print("Devour rescue: Exo pilot's body, no Onos, held, no room, own release, dead, no place, stomach as weapon, errors, without TEH passed")
