"""The timer bars at the top of the screen (sg_gui/GUIDoorTimers.lua): the second one stays clear of the game's own top bar. No arguments."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
code = (Path(__file__).resolve().parents[1] / "output/lua/sg_gui/GUIDoorTimers.lua").read_text(encoding="utf-8")
w = LuaRuntime(); w.execute("""
V={} V.__index=V function Vector(x,y,z) return setmetatable({x=x,y=y,z=z},V) end function Color() return {} end Fonts={} GUIItem={} kGUILayerLocationText=1 kSpectatorIndex=3 _G['class']=function(n) _G[n]={} return function() end end GUIScript={}
scale=1 function GUIScale(v) if type(v)=='table' then return Vector(v.x*scale,v.y*scale,0) end return v*scale end function GetScaledVector() end function GUIMakeFontScale() end function LerpColor() return {} end
local I={} I.__index=function(_,k) return I[k] or function() end end function I:SetPosition(p) self.pos=p end function I:SetIsVisible(v) self.vis=v end function I:SetText(t) self.text=t end function I:SetSize(s) self.size=s end
GUIManager={CreateGraphicItem=function() return setmetatable({},I) end,CreateTextItem=function() return setmetatable({},I) end} GUI={DestroyItem=function() end}
alive=true team=1 Client={GetLocalPlayer=function() return {GetTeamNumber=function() return team end} end,GetIsControllingPlayer=function() return alive end}
Shared={GetTime=function() return 1 end} function PlayerUI_GetHasGameStarted() return true end function PlayerUI_GetGameLengthTime() return 1 end
sudden,second=0,25 info={GetSiegeTimes=function() return 0,0,sudden end,GetSecondSiegeDoorLeft=function() return second end} function GetGameInfoEntity() return info end
GUIFirstPersonSpectate={GetBottom=function() return 70+GUIScale(60) end}
"""); w.execute(code)
w.execute("""
function bar() local b=setmetatable({},{__index=GUIDoorTimers}) b:Initialize() return b end
for _,s in ipairs({.6,1,1.333,2}) do scale=s for t=1,2 do team=t alive=true local b=bar()
  assert(b.background.vis and b.background2.vis and b.background.pos.y==3*s and b.timers2.text=='Second siege door opens in 0:25')
  assert(b.background2.pos.y>=68 and b.background2.pos.y>=b.background.pos.y+b.background.size.y)
  alive=false b:Update(0) assert(b.background2.pos.y>=70+60*s) alive=true b:Update(0) assert(b.background2.pos.y<72*math.max(1,s)) end
  team=3 local b=bar() assert(b.background.pos.y==110*s and b.background2.pos.y==138*s) team=1 b:Update(0) assert(b.background.pos.y==3*s and b.background2.pos.y>=68) end
sudden=60 local b=bar() assert(not b.background2.vis and b.timers.text:find('Second')) sudden,second=0,0 b=bar() assert(b.background.vis and not b.background2.vis)""")
print("Timer bars passed")
