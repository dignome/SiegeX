"""The attack group's two keys with the game's own BindingsDialog.lua and InputHandler.lua, and SiegeX's page in Options, Mods.
Usage: python test_group_keys.py <ns2/lua> [TEH folder]"""
import sys
from pathlib import Path
from lupa.luajit21 import LuaRuntime
N=Path(sys.argv[1]); mine=Path(__file__).resolve().parents[1]/'output/lua/siegex'
for handler in [N/'InputHandler.lua']+[Path(a)/'lua/InputHandler.lua' for a in sys.argv[2:]]:
    vm=LuaRuntime(unpack_returned_tuples=True); g=vm.globals()
    vm.execute("""options={} hooks={} Locale={ResolveString=function(s) return s end} Script={Load=function() end} Event={Hook=function(n,f) hooks[n]=f end}
    Client={GetOptionString=function(k,d) return options[k] or d end,SetOptionString=function(k,v) options[k]=v end,GetOptionFloat=function(_,d) return d end,GetOptionBoolean=function(_,d) return d end}
    local n=0 InputKey=setmetatable({None=0,FirstScanCode=1000},{__index=function(t,k) if type(k)~='string' or k=='' or not (#k==1 and k:match('%u') or k:match('^%a%a')) then return end n=n+1 rawset(t,k,n) return n end})
    Vector=function(x,y,z) return {x=x,y=y,z=z} end Move=setmetatable({},{__index=function() return 1 end}) Shared={GetTime=function() return 0 end} table.count=function(t) local c=0 for _ in pairs(t) do c=c+1 end return c end
    debug.getupvaluex=function(f,name) for i=1,60 do local n,v=debug.getupvalue(f,i) if n==name then return v end end end""")
    vm.execute((N/'BindingsDialog.lua').read_text(errors='replace')); vm.execute((mine/'menu/Bindings.lua').read_text())
    vm.execute(handler.read_text(errors='replace')); vm.execute((mine/'menu/InputKeys.lua').read_text())
    g.gui=(mine/'gorge/GUISiegeXGorgeGroup.lua').read_text()
    vm.execute("""assert(hooks.SendKeyEvent)
    local state=debug.getupvaluex(Input_GetIsBindingDown,'_keyState')
    function press(k,name) state[InputKey[k]]=true local r=Input_GetIsBindingDown(name) state[InputKey[k]]=nil return r end
    -- nothing chosen: G and H, before and after the game reads the options, and the game's own keys as they were
    for i=1,2 do assert(press('G','SiegeXGroupAssign') and press('H','SiegeXGroupWaypoint') and press('G','Drop') and not press('H','SiegeXGroupAssign')) Input_SyncInputOptions() end
    assert(BindingsUI_GetInputValue('SiegeXGroupAssign')=='G' and GetIsBinding(InputKey.H,'SiegeXGroupWaypoint') and BindingsUI_GetInputValue('Drop')=='G')
    -- the player's own keys, a number key, a mouse button and none at all
    options['input/SiegeXGroupAssign']='J' options['input/SiegeXGroupWaypoint']='MouseButton3' Input_SyncInputOptions()
    assert(press('J','SiegeXGroupAssign') and not press('G','SiegeXGroupAssign') and press('G','Drop') and GetIsBinding(InputKey.MouseButton3,'SiegeXGroupWaypoint') and not GetIsBinding(InputKey.H,'SiegeXGroupWaypoint'))
    options['input/SiegeXGroupAssign']='7' Input_SyncInputOptions() assert(press('Num7','SiegeXGroupAssign'))
    options['input/SiegeXGroupAssign']='None' Input_SyncInputOptions() assert(not press('G','SiegeXGroupAssign') and not press('J','SiegeXGroupAssign'))
    -- the group's own key handler gets the waypoint key, whichever it is
    Color=function() end GUIScript={} function class(n) _G[n]={} return function() end end loadstring(gui)()
    got=nil SiegeXGorgeGroupWaypointKey=function(d) got=d return true end
    assert(GUISiegeXGorgeGroup:SendKeyEvent(InputKey.H,true)==false and got==nil and GUISiegeXGorgeGroup:SendKeyEvent(InputKey.MouseButton3,true)==true and got==true)""")
    print('keys with',handler.parent.parent.name,'passed')
vm=LuaRuntime(); vm.execute("OP_Keybind,GUIMenuCategoryDisplayBoxEntry={},{} gModsCategories={{categoryName='manageMods'}} ModsMenuUtils={CreateBasicModsMenuContents=function(t) return t end}")
vm.execute((mine/'menu/ModsMenu.lua').read_text())
vm.execute("""local page=gModsCategories[2] assert(#gModsCategories==2 and gModsCategories[1].categoryName=='manageMods' and page.categoryName=='siegex' and page.entryConfig.params.label=='SIEGEX')
local seen={} for i,c in ipairs(page.contentsConfig.contents) do assert(c.class==OP_Keybind and c.params.optionType=='string' and c.params.bindGroup~='general') seen[i]=c.params.optionPath..c.params.default end
assert(seen[1]=='input/SiegeXGroupAssignG' and seen[2]=='input/SiegeXGroupWaypointH' and #seen==2)""")
print('SiegeX page in Options, Mods passed')
