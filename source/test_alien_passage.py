"""What alien bots build leaves the passages open (alien/Passage.lua), and the commander's Contamination under a Shield Generator (AlienBots.lua)."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root = Path(__file__).resolve().parents[1] / "output/lua/siegex"
lua = LuaRuntime(); lua.execute("""
V={} V.__index=V function Vector(x,y,z) return setmetatable({x=x,y=y,z=z},V) end V.__sub=function(a,b) return Vector(a.x-b.x,a.y-b.y,a.z-b.z) end function V:GetLength() return math.sqrt(self.x^2+self.y^2+self.z^2) end function V:GetLengthXZ() return math.sqrt(self.x^2+self.z^2) end
Server={} now=100 kSiegeConfig={} notes={} SiegeXBotDebug={note=function(_,m) notes[#notes+1]=m end} Shared={GetTime=function() return now end} kTechId={Crag=1,Whip=2,BuildTunnelEntryOne=3,Hive=4} kTechDataObstacleRadius='r' function LookupTechData(t,k,d) return ({1.1,.8,1.3})[t] or d end
-- Two rooms, joined by a corridor 3.4 m wide (z -1.7 to 1.7) from x -5 to 5. Buildings are holes with 0.6 m round them.
holes={} function floor(x,z) if not (math.abs(x)>5 and math.abs(z)<10 and math.abs(x)<25 or math.abs(z)<1.7) then return false end for _,h in ipairs(holes) do if (h[1]-x)^2+(h[2]-z)^2<(h[3]+.6)^2 then return false end end return true end
Pathing={GetClosestPoint=function(p) if floor(p.x,p.z) then return Vector(p.x,0,p.z+.002) end return Vector(p.x+3,0,p.z) end}
SiegeXAlienBots={active=function() return botCommander end} botCommander=true built={} AlienCommanderBrain={ExecuteTechId=function(_,_,t,p) built[#built+1]=t return true end}
whip={GetIsPositionValid=function() return true,7 end} DropStructureAbility={kSupportedStructures={[2]=whip}}""")
lua.execute((root / "alien/Passage.lua").read_text(encoding="utf-8"))
lua.execute("""A=SiegeXAlienBots function ask(t,x,z) now=now+61 return A.leavesPassage(t,Vector(x,0,z)) end
assert(ask(1,-15,0) and ask(1,-23,8)) assert(ask(1,0,0)==false and ask(2,0,0)==false)
-- Two that leave room each alone: the second is refused.
assert(ask(2,0,1)) holes={{0,-1.7,.5}} assert(ask(2,0,1)==false) holes={} assert(ask(3,-6.2,0)==false)
-- Orders of a bot commander: refused with a note, other things and other commanders not asked.
now=now+61 local b=AlienCommanderBrain assert(b.ExecuteTechId(b,{},1,Vector(0,0,0))==false and #built==0 and notes[1]:find('Crag is not put down at 0 0 0: it would close a passage'))
now=now+61 assert(b.ExecuteTechId(b,{},1,Vector(-15,0,0)) and b.ExecuteTechId(b,{},4,Vector(0,0,0)) and b.ExecuteTechId(b,{},1,nil) and #built==3) botCommander=false assert(b.ExecuteTechId(b,{},1,Vector(0,0,0)) and #built==4)
-- A Gorge bot; a player's Gorge may build there.
now=now+61 local bot,man={GetIsVirtual=function() return true end},{GetIsVirtual=function() return false end} assert(whip:GetIsPositionValid(Vector(0,0,0),bot)==false) local ok,more=whip:GetIsPositionValid(Vector(0,0,0),man) assert(ok and more==7) assert(whip:GetIsPositionValid(Vector(-15,0,0),bot))
-- Only so many looks at once, and answers are kept.
now=now+61 local n=0 for i=1,6 do if A.leavesPassage(1,Vector(-20+i,0,0))==nil then n=n+1 end end assert(n==4) assert(A.leavesPassage(1,Vector(-19,0,0))==true) now=now+.6 assert(A.leavesPassage(1,Vector(-15,0,0))==true)""")
# The game's own Contamination action: dropped while a Shield Generator covers the place, else left alone.
src = (root / "AlienBots.lua").read_text(encoding="utf-8"); a = src.index("local function installCystFilter()"); b = src.index("local installed, nextUpdate")
lua.execute("""kTechId.Contamination,kTechId.Cyst=9,10 botCommander=true A.blocked=function() return true end A.blockedChain=A.blocked act={techId=9,weight=5,name='c',targetPos=1} AlienCommanderBrain.GetActions=function() return {function() return act end} end covered=true function SiegeShieldCovers() return covered end
A=SiegeXAlienBots """ + src[a:b] + """ installCystFilter() function weight() return AlienCommanderBrain:GetActions()[1]().weight end assert(weight()==0) covered=false assert(weight()==5) covered=true act.techId=1 assert(weight()==5)
act.techId=10 assert(weight()==5) function SiegeHasInfestationBlocks() return true end assert(weight()==0) botCommander=false assert(weight()==5)""")
print("Passages left open by commander and Gorge bots, Contamination under a Shield Generator passed")
