"""The Ninja Cloak's picture in the weapon bar, with the game's GUIInventory.lua and TEH's own icons.
Arguments: the game's ns2/lua folder, the TEH pack's folder."""
import sys
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root = Path(__file__).resolve().parents[1] / "output"; game, teh = Path(sys.argv[1]), Path(sys.argv[2]) / "lua"
d = (root / "ui/siegex_ninja_icon.dds").read_bytes(); assert d[:4] == b"DDS " and len(d) == 128 + 128 * 64 * 4 and d[12:20] == (64).to_bytes(4, "little") + (128).to_bytes(4, "little")
assert 'post("Hud/GUIInventory", "CloakInventory")' in (root / "lua/siegex/Packs.lua").read_text()
l = LuaRuntime(unpack_returned_tuples=True); g = l.globals()
l.execute("""kTechId=setmetatable({Welder=1,Pistol=2,Rifle=3,NinjaCloak=4,bi9=5,BIHC=6,BIHK=7,Axe=8},{__index=function(_,k) error(k) end})
kDeathMessageIcon={Welder=11} gTechIdPosition={[1]=11,[2]=4,[3]=2,[8]=5} kInventoryIconsTexture="atlas"
function GetTexCoordsForTechId(t) t=t==4 and 1 or t local y=((gTechIdPosition[t] or 1)-1)*64 return 0,y,128,y+64 end
function PrecacheAsset(p) return p end function class(n) _G[n]={} _G[n].__index=_G[n] setmetatable(_G[n],{__call=function() return setmetatable({},_G[n]) end}) return function() end end
local any any=setmetatable({},{__index=function() return any end,__call=function() return any end,__mul=function() return any end,__div=function() return any end,__unm=function() return any end}) 
Fonts=any Color=function() return {} end Vector=function(x,y,z) return setmetatable({x=x,y=y,z=z},{__mul=function(a) return a end}) end GUIScale=function(x) return x end GetScaledVector=any GUIMakeFontScale=any AnimateLinear=1 GUIItem=any
mode=3 GetAdvancedOption=function() return mode end ConditionalValue=function(a,b,c) if a then return b end return c end BindingsUI_GetInputValue=function() return "4" end PROFILE=function() end PlayerUI_GetTeamType=function() return 1 end kAlienTeamType=2
function graphic() local x={guiItem=any,shown=0} return setmetatable(x,{__index=function(_,k) if k=="SetTexture" then return function(s,t) s.tex=t end elseif k=="SetTexturePixelCoordinates" then return function(s,a,b,c,e) s.at={a,b,c,e} end
   elseif k=="Pause" then return function(s) s.shown=s.shown+1 end elseif k=="Destroy" then return function() end end return any end}) end
GetGUIManager=function() return {CreateGraphicItem=function() return graphic() end} end GUICreateButtonIcon=function() return {SetAnchor=any,SetInheritsParentAlpha=any,GetSize=function() return {x=1} end,SetPosition=any},any end
script={CreateAnimatedGraphicItem=function() return graphic() end,CreateAnimatedTextItem=function() return graphic() end}
held={} player={isa=function() return false end,GetWeaponInHUDSlot=function(_,s) local n=held[s] return n and {isa=function(_,c) return c==n end} or nil end} Client={GetLocalPlayer=function() return player end}
hide={AddChild=any}""")
text = lambda p: p.read_text(encoding="utf-8", errors="replace")
l.execute(text(game / "Hud/GUIInventory.lua"))
for m in ("BI9", "BIHC", "BIHK"): l.execute(text(teh / m / "GUIInventory.lua"))
l.execute(text(root / "lua/siegex/CloakInventory.lua"))
bar = l.eval("(function() local b=GUIInventory() b.script=script b.frame=hide b.background=graphic() b.inventoryIcons={} b.scale=1 return b end)()")
def show(active, *slots):
    names = {1: "Welder", 2: "Pistol", 3: "Rifle", 4: "NinjaCloak", 5: "bi9", 6: "BIHC", 7: "BIHK", 8: "Axe"}
    l.execute("held={}"); inv = l.table()
    for s, t in slots: g.held[s] = names[t]; inv[len(inv) + 1] = l.table(TechId=t, HUDSlot=s)
    g.GUIInventory.Update(bar, 0, l.table(active, inv))
    return [(i.Graphic.tex, list(i.Graphic.at.values())[:2]) for i in bar.inventoryIcons.values()]
own, cloak = lambda t: ("atlas", [0, {1: 640, 2: 192, 3: 64, 8: 256}[t]]), ("ui/siegex_ninja_icon.dds", [0, 0])
for m in (2, 3, 4):
    g.GUIInventory.kInventoryMode = m
    assert show(3, (1, 3), (2, 2), (3, 8), (4, 4)) == [own(3), own(2), own(8), cloak]
    n = bar.inventoryIcons[4].Graphic.shown; show(4, (1, 3), (2, 2), (3, 8), (4, 4)); assert bar.inventoryIcons[4].Graphic.shown > n      # the bar comes up for it
    assert show(1, (1, 3), (2, 2), (3, 8), (4, 1)) == [own(3), own(2), own(8), own(1)]            # a welder in its place
    assert show(4, (1, 3), (2, 2), (4, 4)) == [own(3), own(2), cloak]                              # the bar moves up
    assert show(3, (1, 3), (2, 2), (3, 8)) == [own(3), own(2), own(8)]
    show(5, (1, 3), (2, 5), (4, 4)); r = show(5, (1, 3), (2, 5), (4, 4)); assert r[1][0] == "ui/inventory_icon_bi9.dds" and r[2] == cloak
    r = show(5, (1, 3), (3, 8), (2, 5)); assert r[2][0] == "ui/inventory_icon_bi9.dds" and r[1] == own(8)   # TEH's weapon where the cloak was
    r = show(4, (1, 3), (4, 4), (3, 8)); assert r[1] == cloak and r[2] == own(8)
g.GUIInventory.kInventoryMode = 1; show(4, (4, 4))
print("Ninja Cloak icon: file, slot changes, other weapons put back, beside TEH's icons, every bar setting passed")
