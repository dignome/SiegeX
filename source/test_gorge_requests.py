"""Run with Python and lupa.luajit21. Optional arguments: TEH mod root, stock Lua root.
Uses installed voice and commander functions with simulated Spark entities.
"""
import re
import sys
from pathlib import Path
from lupa.luajit21 import LuaRuntime

s=Path(__file__).resolve().parents[1]/'output/lua'
teh=Path(sys.argv[1] if len(sys.argv)>1 else 'G:/SteamLibrary/steamapps/workshop/content/4920/3829798851')/'lua'
stock=Path(sys.argv[2] if len(sys.argv)>2 else 'G:/SteamLibrary/steamapps/common/Natural Selection 2/ns2/lua')

def fn(path,name):
    return re.search(r'^function '+name+r'\(.*?^end\b',path.read_text(),re.M|re.S).group()

def start():
    vm=LuaRuntime()
    vm.execute("""
    function noop()end
    function no()return false end
    function yes()return true end
    function empty()return {}end
    now=1000 map="sg_geeksiege_v332" life="Gorge"
    Shared={RegisterNetworkMessage=noop,Message=error,GetTime=function()return now end,GetMapName=function()return map end}
    callbacks={}
    Event={Hook=function(n,f)callbacks[n]=f end}
    kTeam2Index=2
    player={GetTeamNumber=function()return 2 end,isa=function(_,n)return n==life end,
        GetIsAlive=function()return not dead end,GetLocationName=function()return room end,
        GetClient=function()return client end,GetTeam=function()return team end,GetOrigin=function()return origin end}
    V={}
    V.__index=V
    function Vector(x,y,z)return setmetatable({x=x,y=y,z=z},V)end
    function V.__sub(a,b)return Vector(a.x-b.x,a.y-b.y,a.z-b.z)end
    function V:GetLength()return math.sqrt(self.x^2+self.y^2+self.z^2)end
    """)
    vm.execute((s/'sg_Config.lua').read_text())
    vm.execute('kSiegeConfig.gorgeRequestLimit=0')       # its own test is at the end
    return vm

for root in (teh,stock):
    vm=start()
    vm.execute("""
    client={GetUserId=function()return 77 end,GetControllingPlayer=function()return player end,GetIsVirtual=function()return virtual end}
    owner={GetIsVirtual=function()return not human end}
    Server={GetOwner=function()return owner end,HookNetworkMessage=function(n,f)pick=f end,
        SendNetworkMessage=function(_,name,m)
            if name=="SiegeXGorgeOpen" then ticket=m.ticket
            elseif name=="SiegeXGorgeClose" then closed=true
            elseif name=="Chat" then chat=m.message end
        end}
    kTechId=setmetatable({},{__index=function(t,k)rawset(t,k,k)return k end})
    kVoiceId={AlienRequestStructure=1}
    function GetVoiceSoundData(id)return {Sound="test",AlertTechId=id==1 and kTechId.AlienAlertNeedStructure or kTechId.AlienAlertNeedMist}end
    GetIsPointInGorgeTunnel=no HasMixin=no StartSoundEffectOnEntity=noop
    PlayingTeam={TriggerAlert=function(_,tech) native=tech return "native" end,ShouldHandleManualAlert=no,
        GetCommander=function()if not vacant then return commander end end,IsOriginForm=function()return originForm end}
    rules={GetTeam2=function()return team end,GetGameStarted=yes,GetGameStartTime=function()return round end,GetSiegeDoorTimes=noop}
    function GetGamerules()return rules end
    commander={isa=function(_,n)return n=="AlienCommander"end,GetIsAlive=yes,
        GetTeamResources=function()return funds end,GetIsTechOnCooldown=no,
        GetTechAllowed=function()return true,true end,GetTechTree=function()return tree end}
    tree={GetTechNode=function(_,id)return {id=id,GetAvailable=function()return not locked end}end}
    function commander:ProcessTechTreeActionForEntity(node,position)
        assert(self.isBotRequestedAction)
        if reject then return false end
        built=node.id placed=position
        if built=="Consume" then free=6 else funds=funds-10 end
        return true
    end
    AlienCommanderBrain={}
    bot={GetPlayer=function()return commander end,brain=AlienCommanderBrain}
    gCommanderBots={bot}
    kAlienComBrainActions={function()return {name="Drifter",weight=10}end,tehDrifterSupportAdded=true}
    PROFILE=noop DebugPrint=noop EnumToString=noop GetIsBuildTunnelTech=no
    kTechDataSupply=1
    function LookupTechData(id,key)if key==1 then return 2 end return 0 end
    function GetCostForTech()return 10 end
    function GetMaxSupplyForTeam()return free end
    function GetSupplyUsedByTeam()return 0 end
    function GetIsPointOnInfestation()return not bare end
    function GetIsBuildLegal(_,pos)return not illegal,pos end
    function GetRandomBuildPosition(_,pos)return pos end
    function GetLocationForPoint()return {GetName=function()return "Front" end}end
    function GetEntitiesWithinRange()return nodes end
    GetEntitiesAliveForTeamWithinRange=empty
    GetEntitiesAliveForTeam=empty
    function node(x,used)return {GetAttached=function()return used end,GetOrigin=function()return Vector(x,0,0)end}end
    nodes={node(1,true),node(7),node(4)}
    origin=Vector(0,0,0) room="Front" funds=200 free=40 round=1
    AlienCommander=commander
    commander.GetTeam=player.GetTeam
    commander.GetTeamNumber=player.GetTeamNumber
    PlayingTeam.GetTeamResources=commander.GetTeamResources
    function PlayingTeam:AddTeamResources(delta)funds=funds+delta end
    kCystCost=2 Cyst={kMapName="cyst"} cysts=0
    GetEntitiesForTeamWithinRange=empty
    function GetCystBuildPos(pos)return Vector(pos.x+2,0,0)end
    function GetCystPoints(pos)
        if unreachable then return {},nil end
        return {Vector(-10,0,0),pos},true,{1,1}
    end
    Coords={GetTranslation=function(p)return {origin=p}end}
    function AlignCyst(c)return c end
    function CreateEntity(name,pos,teamNumber)
        assert(name=="cyst" and teamNumber==2)
        cysts=cysts+1 lastCyst=pos
        return {SetCoords=noop,SetImmuneToRedeploymentTime=noop,GetIsConnected=yes}
    end
    """)
    vm.execute(re.search(r'^    function AlienCommander:BuildCystChain\(.*?^    end\b',
                         (root/'AlienCommander.lua').read_text(),re.M|re.S).group())
    for path,name in [('NetworkMessages.lua','BuildChatMessage'),('NetworkMessages_Server.lua','CreateVoiceMessage'),
                      ('bots/CommanderBrain.lua','CommanderBrain:ExecuteTechId'),('bots/AlienCommanderBrain.lua','AlienCommanderBrain:GetActions')]:
        vm.execute('CommanderBrain=CommanderBrain or {}')
        vm.execute(fn(root/path,name))
    if root==teh:
        vm.execute('local TEH_baseCreateVoiceMessage=CreateVoiceMessage\n'+fn(teh/'CNBalance/NetworkMessages_Server.lua','CreateVoiceMessage'))
        vm.execute('local baseTriggerAlert=PlayingTeam.TriggerAlert\n'+fn(teh/'CNBalance/PlayingTeam.lua','PlayingTeam:TriggerAlert'))
    vm.execute("""
    AlienTeam=setmetatable({},{__index=PlayingTeam})
    team=setmetatable({},{__index=AlienTeam})
    AlienCommanderBrain.ExecuteTechId=CommanderBrain.ExecuteTechId
    originalVoice=CreateVoiceMessage
    """)
    vm.execute((s/'siegex/AlienBots.lua').read_text())
    vm.execute((s/'siegex/GorgeRequests.lua').read_text())
    vm.execute("""
    assert(originalVoice==CreateVoiceMessage)
    function advance(n)now=now+n callbacks.UpdateServer()end
    function ask()
        advance(3) ticket=nil native=nil built=nil chat=nil
        CreateVoiceMessage(player,1)
        return ticket
    end
    function request(slot)
        assert(ask() and not native)
        pick(client,{ticket=ticket,slot=slot})
    end
    function action()
        local actions=bot.brain:GetActions()
        assert(actions.tehDrifterSupportAdded and actions[1]==kAlienComBrainActions[1] and #kAlienComBrainActions==1)
        if actions[2] then return actions[2](bot,bot.brain,commander) end
    end
    function run()
        local a=action()
        if a and a.weight>0 then a.perform()end
    end
    map="sg_slopsiege007" assert(not ask() and native)
    map="sg_test" SlopsiegeAlienCommander={} assert(not ask() and native)
    SlopsiegeAlienCommander=nil kSiegeMapHasBotLogic=true assert(not ask() and native)
    kSiegeMapHasBotLogic=nil human=true assert(not ask() and native)
    human=false originForm=true assert(not ask() and native)
    originForm=false virtual=true assert(not ask() and native)
    virtual=false vacant=true assert(not ask() and native)
    vacant=false life="Skulk" assert(not ask() and native)
    life="Gorge" SiegeXPractice={inside=yes} assert(not ask() and native)
    SiegeXPractice=nil CreateVoiceMessage(player,2) assert(native==kTechId.AlienAlertNeedMist)
    for slot,name in ipairs({"Harvester","Whip","Crag","Shade","Shift"})do
        request(slot) run()
        assert(built==name and not commander.isBotRequestedAction and not action())
        if slot==1 then assert(placed.x==4) end
    end
    assert(funds==150)
    for slot,name in ipairs({"Harvester","Whip","Crag","Shade","Shift"}) do
        local before,count=funds,cysts
        bare=true request(slot) run()
        assert(not built and chat:find("infestation") and cysts==count+2 and funds==before-4)
        if slot==1 then assert(lastCyst.x==6 and SiegeXGorgeRequests.claimsNode(nodes[3])) end
        advance(3) run() assert(not built and cysts==count+2)
        bare=false advance(3) run()
        assert(built==name and funds==before-14 and not SiegeXGorgeRequests.claimsNode(nodes[3]))
    end
    bare=true funds=12 request(2) run() assert(cysts==10 and chat:find("funds"))
    funds=30 unreachable=true advance(3) run() assert(cysts==10 and chat:find("route"))
    unreachable=false SiegeGetInfestationBlocked=function(p)return p.x<0 end
    advance(5) run() assert(cysts==10 and not built)
    SiegeGetInfestationBlocked=nil advance(5) run() assert(cysts==12 and funds==26)
    human=true advance(1) human=false bare=false run() assert(not built and not action())
    bare=true request(1) run() assert(cysts==14)
    nodes[3]=node(4,true) bare=false advance(3) run()
    assert(not built and not action())
    bare=false nodes={node(9)} request(1) run() assert(not built and chat:find("8 m"))
    illegal=true request(2) run() assert(not built and chat:find("legal site"))
    illegal=false request(3) local stale=action() request(6) stale.perform() assert(not built and not action())
    request(2) origin=Vector(7,0,0) advance(1) assert(not action())
    origin=Vector(0,0,0) request(3) advance(30) assert(not action() and chat:find("Expired"))
    request(2) local pending=action() human=true advance(1) pending.perform()
    assert(not action() and not built)
    human=false assert(ask()) human=true advance(1) assert(closed)
    pick(client,{ticket=ticket,slot=3}) assert(not action())
    human=false request(3) callbacks.ClientDisconnect(client) assert(not action())
    request(2) round=2 advance(1) assert(not action())
    assert(ask()) pick(client,{ticket=ticket+1,slot=2}) assert(not action())
    funds=1 request(2) run() assert(not built and chat:find("resources"))
    funds=20 advance(1) run() assert(built=="Whip")
    SiegeXAlienBots.AlienReserve=function()return 10 end
    request(3) run() assert(not built and chat:find("Harvesters"))
    SiegeXAlienBots.AlienReserve=nil
    local old={GetTechAllowed=commander.GetTechAllowed,GetClassName=function()return "Crag"end,GetCanConsume=yes,GetIsConsuming=no,GetIsConsumed=no,
        GetOrigin=function()return Vector(50,0,0)end,GetTechId=function()return "Crag"end,
        GetCreationTime=function()return 10 end,GetIsBuilt=yes,GetLocationName=function()return "Old" end}
    function GetEntitiesAliveForTeam(n)return n=="Crag" and {old} or {}end
    free=0 request(3) old.GetIsInCombat=yes run() assert(not built)
    old.GetIsInCombat=no advance(3) run() assert(built=="Consume")
    advance(1) run() assert(built=="Crag")
    free=0 advance(20) assert(not action())
    free=10 funds=100 bare=true
    local before=cysts
    request(2) run() assert(cysts==before+2)
    advance(5) run() assert(cysts==before+2)
    advance(5) run() assert(cysts==before+4)
    advance(10) run() assert(cysts==before+4)
    bare=false advance(3) run() assert(built=="Whip")
    """)
    # Three paid requests, then a pause, whatever he does; unpaid ones do not count. A new round clears it.
    vm.execute("""
    kSiegeConfig.gorgeRequestLimit=3 funds=500 free=40 bare=false illegal=false unreachable=false reject=false human=false dead=false
    locked=false origin=Vector(0,0,0) room="Front" nodes={node(4)} round=round+1 advance(200)
    illegal=true for i=1,5 do request(2) run() assert(not built) request(6) end illegal=false
    for i=1,3 do request(2) run() assert(built=="Whip",i) end
    request(2) assert(chat:find("in %d+ seconds"),chat) run() assert(not built and not action())
    callbacks.ClientDisconnect(client)
    client={GetUserId=function()return 77 end,GetControllingPlayer=function()return player end,GetIsVirtual=function()return virtual end}
    request(2) run() assert(not built)
    advance(90) request(3) run() assert(built=="Crag")
    for i=1,2 do request(2) run() end request(2) run() assert(not built)
    round=round+1 advance(1) request(2) run() assert(built=="Whip")
    """)
    print(root.parent.name,"Gorge server checks passed")

vm=start()
vm.execute("""
hooks={}
Client={HookNetworkMessage=function(n,f)hooks[n]=f end,GetLocalPlayer=function()return player end,
    SendNetworkMessage=function(n,m)assert(n=="SiegeXGorgePick")sent=m end,GetScreenHeight=function()return 1080 end}
Script={Load=noop}
function class(name)return function()_G[name]={}end end
function item()return setmetatable({},{__index=function()return noop end})end
GUIManager={CreateGraphicItem=item,CreateTextItem=item}
function GetGUIManager()return GUIManager end
function GUIManager:CreateGUIScript(n)
    menu=setmetatable({},{__index=_G[n]})
    menu:Initialize()
    return menu
end
Color=noop GUIItem={} Fonts={} kGUILayerCommanderHUD=11
InputKey={Num1=1,Num2=2,Num3=3,Num4=4,Num5=5,Num6=6,Escape=7}
function GetIsBinding(key,bind)return key==8 and bind=="Weapon4" end
""")
vm.execute((s/'siegex/GorgeRequests.lua').read_text())
vm.execute((s/'GUISiegeXGorgeRequest.lua').read_text())
vm.execute("""
for i=1,6 do
    hooks.SiegeXGorgeOpen({ticket=i})
    assert(menu:SendKeyEvent(i,true) and sent.ticket==i and sent.slot==i and not menu.ticket)
end
hooks.SiegeXGorgeOpen({ticket=7})
assert(menu:SendKeyEvent(8,true) and sent.slot==4)
hooks.SiegeXGorgeOpen({ticket=8})
ChatUI_EnteringChatMessage=yes
assert(not menu:SendKeyEvent(3,true))
ChatUI_EnteringChatMessage=no
assert(menu:SendKeyEvent(7,true) and not menu.ticket)
hooks.SiegeXGorgeOpen({ticket=9}) now=now+8 menu:Update() assert(not menu.ticket)
hooks.SiegeXGorgeOpen({ticket=10}) hooks.SiegeXGorgeClose() assert(not menu.ticket)
hooks.SiegeXGorgeOpen({ticket=11}) life="Skulk" menu:Update() assert(not menu.ticket)
""")
print("Gorge menu checks passed")
