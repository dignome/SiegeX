"""Round a devour: the sound switch passed on once instead of every frame, broken hit effects left out, nothing written to the log."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
code=(Path(__file__).resolve().parents[1]/'output/lua/siegex/DevourWatch.lua').read_text()
vm=LuaRuntime(); vm.execute("""now=0 switched={} drawn=0 traced=0 hooks={}
Client={SetSoundGeometryEnabled=function(on) switched[#switched+1]=on end}
Shared={GetSystemTimeReal=function() return now end,Message=error} Event={Hook=function(n,f) hooks[n]=f end}""")
vm.execute(code)
vm.execute("""HandleHitEffect=function() drawn=drawn+1 end CreateTracer=function() traced=traced+1 end hooks.LoadComplete() assert(not hooks.UpdateRender)
nan=0/0 good={x=1,y=2,z=3}
HandleHitEffect(good) HandleHitEffect({x=nan,y=0,z=0}) CreateTracer(good,good) CreateTracer(good,{x=0,y=nan,z=0}) assert(drawn==1 and traced==1)
for i=1,300 do now=now+.01 Client.SetSoundGeometryEnabled(false) end assert(#switched>=3 and #switched<=4,#switched)
Client.SetSoundGeometryEnabled(true) assert(switched[#switched]==true)""")
print('Devour: sound switch and broken hit effects passed')
