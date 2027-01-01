"""Practice arena: a Gorge's nest and Whips, a Prowler's webs with TEH's own ability files. Argument: the lua folder of TEH's siege pack."""
import re, sys
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root = Path(__file__).resolve().parents[1] / "output/lua/siegex/precombat"; teh = Path(sys.argv[1]) / "CNBalance/Weapons/Alien/Gorge"
read = lambda p: p.read_text(encoding="utf-8-sig", errors="replace").replace("\r\n", "\n")
shared, server = read(root / "Shared.lua"), read(root / "Server.lua")
shared = shared[shared.index("-- Keep the native two-click web"):shared.index("local scoreFields=")]
server = server[server.index("local function builds(s,id)"):server.index("-- A practice score belongs")]
drop = read(teh / "DropStructureAbility.lua"); own = re.search(r"^function DropStructureAbility:DropStructure\(.*?^end$", drop, re.M | re.S).group()
team = read(teh / "DropTeamStructureAbility.lua"); team = re.sub(r"^Script\.Load.*$|^DropStructureAbility\.kSupported.*$", "", team, flags=re.M)
team = team.replace("class 'DropTeamStructureAbility' (DropStructureAbility)", "").replace("function EggAbility:IsAllowed", "EggAbility=EggAbility or {} function EggAbility:IsAllowed")
for client in (False, True):
    lua = LuaRuntime(); g = lua.globals()
    lua.execute(f"Client={'{GetLocalPlayer=function() return gorge end}' if client else 'nil'} Server={'nil' if client else '{}'}")
    lua.execute("""
yes=function() return true end no=function() return false end nothing=function() end
Script={Load=nothing} Shared={LinkClassToMap=nothing,GetTime=function() return now end,GetEntity=function(i) return ents[i] end} now=0 ents={} live=true
kTechId=setmetatable({},{__index=function(t,k) rawset(t,k,k) return k end}) EnumToString=function(_,k) return k end PROFILE=nothing
CollisionRep={} PhysicsMask={} Pathing={GetIsFlagSet=no} EntityFilterOneAndIsa=nothing GetExtents=function() return Vector(.5,1,.5) end
mt={} mt.__index=mt function Vector(x,y,z) return setmetatable({x=x,y=y,z=z},mt) end
mt.__add=function(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end mt.__sub=function(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end mt.__mul=function(a,s) return Vector(a.x*s,a.y*s,a.z*s) end
function mt:DotProduct(b) return self.x*b.x+self.y*b.y+self.z*b.z end function mt:GetLengthSquared() return self:DotProduct(self) end
Shared.TraceBox=function() return {fraction=1} end Shared.TraceRay=function(a,b) return {fraction=.5,endPoint=b} end
Angles=function() return {BuildFromCoords=nothing} end Coords={GetLookIn=nothing} HasMixin=no kGorgeStructureScorePerRes=1 kGorgeDropEnergyReductionPerBiomass,kGorgeReductionMin=0,1
kGorgeAbilitiesCost={Whip=8,BabblerEgg=3} ConditionalValue=function(a,b,c) return a and b or c end GetHasTech=no LookupTechData=function() return -1 end enum=function(t) local r={} for i,k in ipairs(t) do r[k]=i end return r end
function class(n) return function(base) local c=setmetatable({},{}) for k,v in pairs(base or {}) do c[k]=v end _G[n]=c end end      -- a class copies what its base has at that moment
StructureAbility={IsAllowed=yes,GetEnergyCost=function() return 0 end,AllowBackfacing=yes}
-- the weapon
Ability={} class 'DropStructureAbility' (Ability) DropStructureAbility.kSupportedStructures={}
function DropStructureAbility:GetPositionForStructure(o,d,a) return {origin=spot,yAxis=Vector(0,1,0)},a:GetIsPositionValid(spot,self:GetParent(),Vector(0,1,0)),nil end
function DropStructureAbility:GetHasDropCooldown() return false end function DropStructureAbility:GetParent() return gorge end
function DropStructureAbility:OnDropStructure(o,d,id,...) local a=self.kSupportedStructures[id] if a then return self:DropStructure(self:GetParent(),o,d,a,...) end end
function DropStructureAbility:CreateStructure(c,p,a) return spawn(a:GetDropStructureId(),c.origin) end
function DropStructureAbility:SetActiveStructure() end DropStructureAbility.OnDraw,DropStructureAbility.OnHolsterClient=nothing,nothing
class 'BabblerEggAbility' (StructureAbility) function BabblerEggAbility:GetDropStructureId() return 'BabblerEgg' end
class 'WebsAbility' (StructureAbility) function WebsAbility:GetDropStructureId() return 'Web' end function WebsAbility:GetIsPositionValid() return true end function WebsAbility:GetMaxStructures() return 7 end
class 'EggAbility' (StructureAbility) function EggAbility:GetDropStructureId() return 'Egg' end function EggAbility:GetIsPositionValid() return true end
-- entities, team, player
supply=0 squad={GetTeamNumber=function() return 2 end,RemoveSupplyUsed=function(_,n) supply=supply-n end}
function spawn(kind,pos) local e={kind=kind,pos=pos,supplyCost=5} ents[#ents+1]=e e.id=#ents e.GetId=function() return e.id end e.GetOrigin=function() return pos end e.isa=function(_,k) return k==kind end
 e.GetTeam=function() return squad end e.SetOwner,e.SetAngles=nothing,nothing e.SpaceClearForEntity=yes if kind=='Whip' then supply=supply+5 e.supplyAdded=true end return e end
function DestroyEntity(e) if e.supplyAdded then supply=supply-5 end ents[e.id]=false e.gone=true end
AlienTeam={GetNumDroppedGorgeStructures=function() return 0 end,AddPlayerStructure=function() registered=(registered or 0)+1 end} squad.AddPlayerStructure=function(...) return AlienTeam.AddPlayerStructure(...) end
Gorge={GetResources=function() return paid and -1 or 0 end,AddResources=function() paid=true end} ScoringMixin={AddScore=function() scored=true end}
gorge=setmetatable({isa=function(_,k) return k==(kind or 'Gorge') end,GetIsAlive=yes,GetEyePos=function() return Vector(0,1,0) end,GetTeam=function() return squad end,GetTeamNumber=function() return 2 end,GetEnergy=function() return 100 end,
 GetUpgradeLevel=function() return 1 end,TriggerInvalidSound=nothing,DeductAbilityEnergy=nothing,TriggerEffects=nothing},{__index=function(_,k) return Gorge[k] or ScoringMixin[k] end})
P={inside=function(p) return live end,safe=function() return safe end} buildable=function(p) return p.x<20 end never=no GetGamerules=nothing s={team=2} session=function() return live and s or nil end
""")
    lua.execute(own)
    for f in ("BabblerEggAbility.lua", "AdvancedStructure/AdvancedStructureAbility.lua", "AdvancedStructure/WhipAbility.lua"): lua.execute(read(teh / f))
    lua.execute("function WhipAbility.IsAllowed() return false end DropStructureAbility.kSupportedStructures.Whip=WhipAbility DropStructureAbility.kSupportedStructures.BabblerEgg=BabblerEggAbility DropStructureAbility.kSupportedStructures.Egg=EggAbility DropStructureAbility.kSupportedStructures.Web=WebsAbility WebsAbility.IsAllowed=no class 'ProwlerStructureAbility' (DropStructureAbility) class 'DropTeamStructureAbility' (DropStructureAbility)")
    lua.execute(team)
    lua.execute("spot=Vector(0,0,0) up=Vector(0,1,0) assert(not BabblerEggAbility:GetIsPositionValid(spot,gorge,up),'TEH alone refuses a nest')")
    if client: lua.execute("GetHasTech=no")
    lua.execute("do " + shared + " end")
    if client:
        lua.execute("""local l=DropTeamStructureAbility:GetAvailableStructureTechIds() assert(#l==1 and l[1]=='Whip')
assert(WhipAbility:IsAllowed(gorge) and BabblerEggAbility:GetIsPositionValid(spot,gorge,up)) assert(select(2,DropTeamStructureAbility:GetPositionForStructure(spot,up,WhipAbility)))
assert(DropTeamStructureAbility:GetNumStructuresCanDrop('Whip')==3)
safe=true assert(not select(2,DropTeamStructureAbility:GetPositionForStructure(spot,up,WhipAbility))) safe=false
kind='Prowler' assert(WebsAbility:IsAllowed(gorge) and not WhipAbility:IsAllowed(gorge)) assert(select(2,ProwlerStructureAbility:GetPositionForStructure(spot,up,WebsAbility)))
safe=true assert(not select(2,ProwlerStructureAbility:GetPositionForStructure(spot,up,WebsAbility))) safe=false kind=nil
live=false assert(#DropTeamStructureAbility:GetAvailableStructureTechIds()==4 and not WhipAbility:IsAllowed(gorge) and not BabblerEggAbility:GetIsPositionValid(spot,gorge,up))""")
    else:
        lua.execute("do " + server + " end")
        lua.execute("""
local function drop(cls,id) now=now+1 return cls:OnDropStructure(Vector(0,1,0),up,id) end
local function standing(kind) local n=0 for _,e in ipairs(ents) do if e and e.kind==kind then n=n+1 end end return n end
for i=1,3 do drop(DropTeamStructureAbility,'Whip') assert(standing('Whip')==i,'whip '..i) assert(squad.GetNumDroppedGorgeStructures==nil and AlienTeam:GetNumDroppedGorgeStructures(gorge,'Whip')==i) end
local w=ents[1] assert(w.sxBuilder==s and w.isHallucination and w.ignoreOrders and not w:GetTechAllowed() and not w:GetIsSelectable() and not w:GetCanReposition())
drop(DropTeamStructureAbility,'Whip') assert(standing('Whip')==3 and w.gone)            -- a fourth takes the place of the first
assert(supply==0 and not registered and not scored and not paid)
ents[2]:DeductHealth(500) assert(ents[2]) ents[2]:Kill() assert(standing('Whip')==2 and supply==0)
drop(DropTeamStructureAbility,'Egg') assert(standing('Egg')==0)
for i=1,3 do drop(DropStructureAbility,'BabblerEgg') assert(standing('BabblerEgg')==i) end
spot=Vector(25,0,0) drop(DropStructureAbility,'BabblerEgg') assert(standing('BabblerEgg')==3 and not ents[#ents].gone) drop(DropTeamStructureAbility,'Whip') assert(standing('Whip')==2) spot=Vector(0,0,0)
safe=true drop(DropTeamStructureAbility,'Whip') assert(standing('Whip')==2) safe=false
-- a Prowler: webs with its own weapon, seven at most, and nothing else
kind='Prowler' for i=1,7 do drop(ProwlerStructureAbility,'Web') assert(standing('Web')==i,'web '..i) end
local first for _,e in ipairs(ents) do if e and e.kind=='Web' then first=first or e end end assert(first.sxBuilder==s) drop(ProwlerStructureAbility,'Web') assert(standing('Web')==7 and first.gone)
local nests=standing('BabblerEgg') drop(ProwlerStructureAbility,'BabblerEgg') drop(DropStructureAbility,'BabblerEgg') drop(DropTeamStructureAbility,'Whip') assert(standing('BabblerEgg')==nests and standing('Whip')==2)
safe=true local many=#ents drop(ProwlerStructureAbility,'Web') assert(#ents==many and AlienTeam:GetNumDroppedGorgeStructures(gorge,'Web')==7) safe=false kind=nil assert(not registered and not scored)
live=false drop(DropTeamStructureAbility,'Egg') assert(standing('Egg')==1)            -- outside the arena the weapon is TEH's again""")
    print("Arena Gorge,", "client" if client else "server", "passed")
