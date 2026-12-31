"""SiegeX structure request integration tests with simulated Spark entities and GUI.
Run using Python with lupa.luajit21. An optional argument selects the TEH Workshop root.
"""
from pathlib import Path
import re
import sys
from lupa.luajit21 import LuaRuntime

s = Path(__file__).resolve().parents[1] / "output/lua"
t = Path(sys.argv[1] if len(sys.argv) > 1 else "G:/SteamLibrary/steamapps/workshop/content/4920/3829798851") / "lua"

def fn(path, name):
    return re.search(r"^function "+name+r"\(.*?^end\b",path.read_text(),re.M|re.S).group()

def runtime():
    vm = LuaRuntime()
    vm.execute("""
    function noop()end
    function yes()return true end
    function no()return false end
    function empty()return {} end
    function Vector(x,y,z)return {x=x,y=y,z=z}end
    now=10
    map="sg_geeksiege_v332"
    kTeam1Index=1
    Shared={RegisterNetworkMessage=noop,GetTime=function()return now end,
        GetMapName=function()return map end,Message=error}
    """)
    vm.execute((s/"sg_Config.lua").read_text())
    return vm

stock = Path(sys.argv[2] if len(sys.argv)>2 else "G:/SteamLibrary/steamapps/common/Natural Selection 2/ns2/lua")
for teh in [True,False]:
    vm=runtime()
    vm.execute("""
    local id=0
    kTechId=setmetatable({}, {__index=function(t,n)id=id+1 rawset(t,n,id)return id end})
    kVoiceId={MarineRequestStructure=1}
    kTechDataCostKey=1
    function LookupTechData(tech,key)if key==1 then return 10 end return 0 end
    function GetCostForTech()return 10 end
    function GetVoiceSoundData(id)return {Sound="request",AlertTechId=kTechId.MarineAlertNeedStructure}end
    GetIsPointInGorgeTunnel=no HasMixin=no GetIsBuildTunnelTech=no
    StartSoundEffectOnEntity=noop PROFILE=noop DebugPrint=noop EnumToString=noop
    GetEntitiesForTeam=empty GetEntitiesForTeamWithinRange=empty
    GetEntitiesWithinRange=empty
    Event={Hook=function(_,cb)tick=cb end}
    function step(n)now=now+n tick()end
    local start=0
    rules={GetTeam1=function()return team end,GetGameStarted=yes,GetGameStartTime=function()return start end}
    function GetGamerules()return rules end
    function newRound()start=now team.teamResources=40 step(1) end
    client={GetControllingPlayer=function()if not disconnected then return player end end,
        GetUserId=function()return 101 end, GetIsVirtual=function()return virtual end}
    player={GetClient=function()return client end,GetTeamNumber=function()return 1 end,
        GetTeam=function()return team end,GetId=function()return 21 end,
        GetOrigin=function()return location end,GetIsAlive=function()return not dead end,
        isa=function(_,n)return n=="Player"end}
    location=Vector(0,0,0)
    Shared.GetEntity=function(id)if id==21 and not disconnected then return player end end
    owner={GetIsVirtual=function()return not human end}
    Server={GetOwner=function()return owner end,HookNetworkMessage=function(_,cb)choose=cb end,
        SendNetworkMessage=function(p,n,m)
            if n=="SiegeXStructureMenu" then token=m.token
            elseif n=="Chat" then chat=m.message
            elseif n=="SiegeXStructureClose" then closed=true end
        end}
    PlayingTeam={TriggerAlert=function(_,tech,p,force)native=tech return "native",force end,
        ShouldHandleManualAlert=no,GetTeamNumber=player.GetTeamNumber,
        SetTeamResources=function(self,n)self.teamResources=n end,
        GetTeamResources=function(self)return self.teamResources end,
        GetCommander=function()if not vacant then return com end end,
        GetTechTree=function()return tree end}
    tree={GetTechNode=function(_,tech)return {id=tech,GetAvailable=function()return not locked end}end}
    com={isa=function(_,n)return n=="MarineCommander"end,GetIsAlive=yes,
        GetTechTree=PlayingTeam.GetTechTree,GetTechAllowed=function()return true,team.teamResources>=10 end}
    function com:ProcessTechTreeActionForEntity(node,pos)
        assert(self.isBotRequestedAction)
        if blocked then return false end
        built,site=node.id,pos
        team:AddTeamResources(-10)
        return true
    end
    CommanderBrain={}
    gCommanderBots={{GetPlayer=function()return com end,brain=CommanderBrain}}
    function ask()
        token=nil chat=nil native=nil built=nil
        CreateVoiceMessage(player,kVoiceId.MarineRequestStructure)
        return token
    end
    function request(i)
        step(4)
        assert(ask())
        choose(client,{token=token,choice=i})
    end
    """)
    root=t if teh else stock
    vm.execute(fn(root/'NetworkMessages.lua','BuildChatMessage'))
    vm.execute(fn(root/'NetworkMessages_Server.lua','CreateVoiceMessage'))
    if teh:
        vm.execute("local TEH_baseCreateVoiceMessage=CreateVoiceMessage\n"+fn(t/'CNBalance/NetworkMessages_Server.lua','CreateVoiceMessage'))
        vm.execute("local baseTriggerAlert=PlayingTeam.TriggerAlert\n"+fn(t/'CNBalance/PlayingTeam.lua','PlayingTeam:TriggerAlert'))
    vm.execute(fn((t/'CNBalance' if teh else root)/'PlayingTeam.lua','PlayingTeam:AddTeamResources'))
    vm.execute(fn(root/'bots/CommanderBrain.lua','CommanderBrain:ExecuteTechId'))
    vm.execute("""
    MarineTeam=setmetatable({},{__index=PlayingTeam})
    team=setmetatable({teamResources=50,floatingResourceIncome=0},{__index=MarineTeam})
    originalVoice=CreateVoiceMessage
    """)
    vm.execute((s/'siegex/StructureRequest.lua').read_text())
    vm.execute("""
    assert(originalVoice==CreateVoiceMessage)
    human=true
    assert(not ask() and native==kTechId.MarineAlertNeedStructure)
    local result,force=team:TriggerAlert(kTechId.MarineAlertNeedAmmo,player,42)
    assert(result=="native")
    human=false vacant=true assert(not ask() and native)
    vacant=false virtual=true assert(not ask() and native) virtual=false
    map="sg_slopsiege007" assert(not ask() and native)
    map="sg_test" SlopsiegeSiegeCommander={} assert(not ask() and native)
    SlopsiegeSiegeCommander=nil kSiegeMapHasStructureRequests=true assert(not ask() and native)
    kSiegeMapHasStructureRequests=nil
    SiegeXPractice={inside=yes} assert(not ask() and native) SiegeXPractice=nil
    assert(ask() and not native)
    human=true step(1) assert(closed)
    choose(client,{choice=3,token=token})
    assert(not built and team.teamResources==50)
    human=false assert(ask()) step(10) choose(client,{choice=3,token=token}) assert(not built)
    request(1) assert(chat:find("no resource node"))
    local v={GetLength=function()return 4 end}
    local origin=setmetatable({},{__sub=function()return v end})
    GetEntitiesWithinRange=function()return {{GetAttached=no,GetOrigin=function()return origin end}}end
    request(1) assert(built==kTechId.Extractor and site==origin and team.teamResources==40)
    choose(client,{choice=3,token=token}) assert(team.teamResources==40)
    locked=true request(2) assert(not built and chat:find("not available"))
    locked=false request(2) assert(built==kTechId.PhaseGate)
    GetEntitiesForTeamWithinRange=function()return {{GetIsAlive=yes}}end
    request(3) assert(not built and chat:find("already"))
    GetEntitiesForTeamWithinRange=empty
    blocked=true request(3) assert(not built and chat:find("valid spot"))
    blocked=false request(3) assert(built==kTechId.Armory and not com.isBotRequestedAction)
    request(4) assert(not built and chat:find("seconds"))
    step(91) request(4) assert(built==kTechId.Observatory)
    newRound()
    team.teamResources=3 request(3) assert(team.teamResources==0 and not built)
    location=Vector(2,0,0) team:AddTeamResources(9) step(1)
    assert(site==location and built==kTechId.Armory and team.teamResources==2)
    request(4) human=true step(1) assert(not built and team.teamResources==2)
    human=false request(2) step(91) assert(not built and team.teamResources==2)
    newRound() team.teamResources=4 request(4) disconnected=true step(1)
    assert(team.teamResources==4 and not built) disconnected=false
    request(3) blocked=true team:AddTeamResources(6) step(1)
    assert(not built and team.teamResources==10) blocked=false
    team.teamResources=3 request(2) newRound() assert(team.teamResources==40)
    local existing={GetOrigin=function()return location end,GetIsAlive=yes}
    GetEntitiesForTeam=function()return {existing}end
    GetLocationForPoint=function()return {GetName=function()return "Marine Start" end}end
    request(2) assert(not built and chat:find("room"))
    request(3) assert(not built and chat:find("room"))
    GetLocationForPoint=nil
    GetEntitiesForTeam=function()return {existing,existing,existing,existing}end
    request(2) assert(not built and chat:find("4 Phase Gates"))
    GetEntitiesForTeam=empty
    team.teamResources=4 request(3)
    request(3) assert(chat:find("already saving"))
    request(4) assert(not built)
    team:AddTeamResources(16) step(1)
    assert(built==kTechId.Armory and team.teamResources==10)
    step(1) assert(built==kTechId.Observatory and team.teamResources==0)
    newRound() team.teamResources=5
    request(4) kSiegeMapHasMarinePlan=true step(1)
    assert(not built and team.teamResources==5 and not ask() and native)
    kSiegeMapHasMarinePlan=nil request(4) dead=true step(1)
    assert(team.teamResources==5 and not built)
    """)
    print("TEH" if teh else "Stock", "voice and purchase checks passed")

vm=runtime()
vm.execute("""
hooks={}
Client={HookNetworkMessage=function(n,cb)hooks[n]=cb end,
    SendNetworkMessage=function(n,m)assert(n=="SiegeXStructureChoice") sent=m end,
    GetScreenHeight=function()return 1080 end,
    GetLocalPlayer=function()return {GetTeamNumber=function()return 1 end,isa=no,GetIsAlive=yes}end}
Script={Load=noop}
function class(name)return function()_G[name]={}end end
function item()return setmetatable({SetText=function(self,s)self.text=s end},{__index=function()return noop end})end
GUIManager={CreateGraphicItem=item,CreateTextItem=item}
function GetGUIManager()return GUIManager end
function GUIManager:CreateGUIScript(n)
    menu=setmetatable({},{__index=_G[n]})
    menu:Initialize()
    return menu
end
Color=noop GUIItem={} Fonts={} kGUILayerCommanderHUD=11
InputKey={Num1=1,Num2=2,Num3=3,Num4=4,Escape=5}
function GetIsBinding(k,b)return k==7 and b=="Weapon3" end
""")
vm.execute((s/'GUISiegeXStructureRequest.lua').read_text())
vm.execute((s/'siegex/StructureRequest.lua').read_text())
vm.execute("""
for i,name in ipairs({"Resource Tower","Phase Gate","Armory","Observatory"}) do
    hooks.SiegeXStructureMenu({token=i})
    assert(menu.lines[i].text:find(name))
    assert(menu:SendKeyEvent(i,true))
    assert(sent.token==i and sent.choice==i and not menu:GetIsOpen())
end
hooks.SiegeXStructureMenu({token=5})
assert(menu:SendKeyEvent(7,true) and sent.choice==3 and sent.token==5)
sent=nil
hooks.SiegeXStructureMenu({token=6})
ChatUI_EnteringChatMessage=yes
assert(not menu:SendKeyEvent(2,true) and not sent)
ChatUI_EnteringChatMessage=no
assert(menu.lines[5].text=="Esc   Close")
MainMenu_GetIsOpened=yes assert(not menu:SendKeyEvent(5,true) and menu:GetIsOpen()) MainMenu_GetIsOpened=nil
assert(menu:SendKeyEvent(5,true) and not menu:GetIsOpen())
hooks.SiegeXStructureMenu({token=7})
now=now+8 menu:Update(0.1) assert(not menu:GetIsOpen())
hooks.SiegeXStructureMenu({token=8})
hooks.SiegeXStructureClose() assert(not menu:GetIsOpen() and not sent)
""")
print("Client menu checks passed")
