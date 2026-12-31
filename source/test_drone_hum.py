"""The hum of the drones on a client (carrier/DroneCarrier.lua): one broken sound must not leave the others playing, a lost one comes back."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root = Path(__file__).resolve().parents[1] / "output/lua/siegex"
src = (root / "carrier/DroneCarrier.lua").read_text()
part = src[src.index('if Client and kDroneHumSound ~= "" then'):src.index("-- A drone in the air shows two position lights")]
lua = LuaRuntime()
lua.execute("""now=0 said={} drones={} live={} kA={} kDroneOwnSounds=false kDroneHumSound,kDroneTakeoffSound="hum",""
local V={} V.__index=V V.__sub=function(a,b) return Vector(a.x-b.x) end function V:GetLength() return math.abs(self.x) end
function Vector(x) return setmetatable({x=type(x)=='table' and x.x or x},V) end function Clamp(v,a,b) return math.max(a,math.min(b,v)) end
Shared={GetTime=function() return now end,Message=function(m) said[#said+1]=m end,GetEntitiesWithClassname=function() return drones end,GetSoundIndex=function() return 1 end} ientitylist=ipairs
Event={Hook=function(_,f) tick=f end}
Client={CreateSoundEffect=function() local s={playing=false} live[s]=true
  local function use(o) if o.lost then error('sound is gone') end end
  function s:SetParent() end function s:SetPositional() end function s:Start() use(self) self.started=(self.started or 0)+1 self.playing=self.late~=true end
  function s:Stop() use(self) self.playing=false end function s:SetVolume() use(self) end function s:SetPitch() use(self) end function s:GetIsPlaying() use(self) return self.playing end
  last=s return s end,DestroySoundEffect=function(s) live[s]=nil if s.lost then error('sound is gone') end end}
function count() local n=0 for _ in pairs(live) do n=n+1 end return n end
function drone(id) return {flying=true,GetIsAlive=function() return true end,GetId=function() return id end,GetOrigin=function() return Vector(id) end} end
function step() now=now+.11 tick() end""")
lua.execute((root / "Lifetime.lua").read_text()); lua.execute(part)
lua.execute("""drones={drone(1)} step() a=last drones[2]=drone(2) step() b=last drones[3]=drone(3) step() c=last assert(count()==3)
-- Run out: the same sound is started again.
a.playing=false step() assert(a.started==2 and count()==3 and last==c)
-- Dropped by the engine: a new one at the next look, the others go on.
b.lost=true step() step() assert(last~=c and last.playing and a.playing and c.playing and count()==3)
-- Gone drones, one with a broken sound: every sound ends.
last.lost=true c.lost=true drones={} step() assert(count()==0 and not a.playing)
drones={drone(4)} step() assert(count()==1 and last.playing) for _,m in ipairs(said) do assert(not m:find('hum failed'),m) end assert(#said<=3)""")
print("Drone hum: restart, lost sound and clean end passed")
