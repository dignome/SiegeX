"""Run with Python and lupa.luajit21. Pass an optional TEH Workshop root.
Simulates Spark entities and paths. Uses TEH's real motion and room functions.
"""
from pathlib import Path
import re
import sys
from lupa.luajit21 import LuaRuntime

s = Path(__file__).resolve().parents[1] / "output/lua"
t = Path(sys.argv[1] if len(sys.argv)>1 else "G:/SteamLibrary/steamapps/workshop/content/4920/3829798851") / "lua"

def function(path, name):
    return re.search(r"^function "+name+r"\(.*?^end\b", path.read_text(), re.M|re.S).group()

for mode in ("TEH","347"):
    vm = LuaRuntime()
    vm.globals().loadfiledata = lambda name: (s.parent/name).read_text()
    vm.globals().teh = mode=="TEH"
    vm.execute("""
    Script={Load=function(name) assert(loadstring(loadfiledata(name),name))() end}
    Server=true
    Event={Hook=function(_,fn) tick=fn end}
    now=10
    map="sg_slopsiege007"
    kTeam1Index=1 kTeam2Index=2 Entity={invalidId=-1}
    V={} V.__index=V
    function Vector(x,y,z)
        if type(x)=='table' then return Vector(x.x,x.y,x.z) end
        return setmetatable({x=x,y=y,z=z},V)
    end
    function V.__add(a,b)return Vector(a.x+b.x,a.y+b.y,a.z+b.z)end
    function V.__sub(a,b)return Vector(a.x-b.x,a.y-b.y,a.z-b.z)end
    function V.__mul(a,b)return Vector(a.x*b,a.y*b,a.z*b)end
    function V:DotProduct(b)return self.x*b.x+self.y*b.y+self.z*b.z end
    function V:CrossProduct(b)return Vector(self.y*b.z-self.z*b.y,self.z*b.x-self.x*b.z,self.x*b.y-self.y*b.x)end
    function V:GetLengthSquared()return self:DotProduct(self)end
    function V:GetLength()return math.sqrt(self:DotProduct(self))end
    function V:GetLengthXZ()return math.sqrt(self.x^2+self.z^2)end
    function V:GetUnit()return self*(1/self:GetLength())end
    function V:GetDistanceTo(b)return (self-b):GetLength()end
    V.GetDistance=V.GetDistanceTo
    GetNormalizedVector=V.GetUnit
    function empty()return {} end
    function yes()return true end
    function noop()end
    function zero()return Vector(0,0,0)end
    EntityFilterOneAndIsa=noop EntityFilterOne=noop PROFILE=noop
    PointArray=empty GetEntitiesWithMixin=empty GetEntitiesWithinRange=empty
    Move={Jump=1,MovementModifier=2} PhysicsMask={} CollisionRep={}
    function RemoveMoveCommand(c,m)return bit.band(c,bit.bnot(m))end
    function AddMoveCommand(c,m)return bit.bor(c,m)end
    Pathing={GetClosestPoint=function(p)return Vector(p.x,0,p.z)end,
      GetPathPoints=function(a,b,path)
        path[1]=bad and a:GetLengthXZ()==0 and Vector(0,8,0) or b
        return true
      end}
    function GetGamerules() return {GetGameStarted=yes,GetGameStartTime=function()return 0 end,
        GetSiegeDoorTimes=function()return 100,200 end}end
    function actor(id,class,team,z)
        return {GetId=function()return id end,GetTeamNumber=function()return team end,
          isa=function(_,n)return n==class or n=="ScriptActor"end,GetClassName=function()return class end,GetName=function()return class end,GetIsAlive=yes,GetIsBuilt=yes,GetIsOnGround=yes,
          GetOrigin=function()return Vector(0,0,z)end,GetHealthScalar=function()return health or 1 end,
          GetBaseViewAngles=function()return {yaw=0}end,GetActiveWeapon=yes}
    end
    player=actor(1,"Onos",2,0) mate=actor(2,"Skulk",2,2)
    hive=actor(3,"Hive",2,60) crag=actor(4,"Crag",2,8) door=actor(5,"SiegeBreakableDoor",1,3)
    door.GetIsLocked=yes door.GetIsBotTarget=yes door.GetHealth=function()return 500 end
    maid={type=1,worldToObjCoords=true,GetIsPointInside=function(_,p)return p.z==3 end}
    room={GetName=function()return "Hive Room" end}
    entities={player,mate,hive,crag,door,room,room}
    crag.locationId=7
    Shared={GetTime=function()return now end,GetMapName=function()return map end,Message=error,
        GetEntity=function(i)return entities[i]end,
        GetEntitiesWithClassname=function(n)
            if n=="FuncMaid" then return {maid} end
            return {GetSize=function()return 1 end,GetEntityAtIndex=function()return crag end}
        end,
        TraceRay=function(a,b)return {fraction=ledge and 1 or 0.5,entity=door}end}
    ientitylist=ipairs HasMixin=yes
    function GetEntitiesForTeam(n)return n=="Hive" and {hive} or {crag} end
    function GetEntitiesForTeamWithinRange()return {mate}end
    function GetTunnelDistanceForAlien(p,e)
        if tunnel and e==hive then return 1,4,nil,true end
    end
    savedTunnel=GetTunnelDistanceForAlien
    TeamBrain={teamNumber=2,AddKnownEntity=yes,UpdateMemoryOfEntity=yes}
    AlienTeamBrain={teamNumber=2,AddKnownEntity=yes,UpdateMemoryOfEntity=yes}
    MarineTeamBrain={teamNumber=1,AddKnownEntity=yes,UpdateMemoryOfEntity=yes,
        entMemories={{entId=8}},DeleteKnownEntity=function(self,id)self.removed=id end}
    function GetTeamBrain(n)return n==1 and MarineTeamBrain or AlienTeamBrain end
    entities[8]=actor(8,"Skulk",2,3)
    marine=actor(9,"Marine",1,1) marine.GetIsVirtual=yes
    exo=actor(10,"Exo",1,1) exo.GetIsVirtual=yes
    local rules=GetGamerules()
    rules.GetFrontDoorsOpen=function()return now>=100 end
    rules.GetSiegeDoorsOpen=function()return welded or now>=200 end
    function GetGamerules()return rules end
    if teh then
        kMarineBrainActions={function()return {name="AttackStructures",weight=4} end,
           function()return {name="AttackLifeforms",weight=3,threat={memory={entId=2}}} end}
    end
    BotMotion={SetDesiredMoveTarget=function(self,p)self.desiredMoveTarget=p end,
        OnGenerateMove=function(self) return self.ignoreStuck or false end}
    PlayerBot={GetPlayer=function()return player end,GetMotion=function()return BotMotion end,
        GenerateMove=function()return {move=Vector(0,0,1),yaw=0,commands=0}end}
    BotMotion.bot=PlayerBot
    AlienCommanderBrain={Update=function()return GetEntitiesForTeamByLocation("Crag",2,6)end}
    SiegeXAlienBots={active=yes}
    kOnosBrainObjectives={function()return {name="Retreat",hive=hive}end}
    kOnosBrainActions={function()return {name="attack",weight=combat and 1 or 0,perform=yes}end}
    original=PlayerBot.GenerateMove
    if not teh then
        BotPathing_GetPathPoints=function(p,a,b,points)return Pathing.GetPathPoints(a,b,points)end
        BotPathing_FindPathBlocker=noop
        BotPathing_GetPathPointInfo=function()return 1 end
        Pathing.PathInfo_AreaMask=7 Pathing.PolyArea_StructureTeam1=1
        function GetEnemyTeamNumber()return 1 end
    end
    Script.Load("lua/sg_Config.lua")
    Script.Load("lua/siegex/FieldBots.lua")
    """)
    vm.execute(function(t/'Entity.lua','GetEntitiesForTeamByLocation'))
    if mode=="TEH":
        vm.execute((t/'CNBalance/Bots/SiegeRoute.lua').read_text())
        vm.execute(function(t/'bots/BotMotion.lua','BotMotion:GetOptimalMoveDirection'))
    vm.execute("""
    tick() assert(PlayerBot.GenerateMove==original)
    map="sg_test" SlopsiegeBotLastHopeExit={} tick() assert(PlayerBot.GenerateMove==original)
    SlopsiegeBotLastHopeExit=nil kSiegeMapHasBotLogic=true tick() assert(PlayerBot.GenerateMove==original)
    kSiegeMapHasBotLogic=nil tick() assert(PlayerBot.GenerateMove~=original)
    assert(savedTunnel==GetTunnelDistanceForAlien)
    assert(not AlienTeamBrain:AddKnownEntity(5) and AlienTeamBrain:AddKnownEntity(4) and TeamBrain:AddKnownEntity(5))
    now=86 tick() assert(not AlienTeamBrain:AddKnownEntity(5))
    now=105 tick()
    assert(MarineTeamBrain.removed==8 and not MarineTeamBrain:AddKnownEntity(8))
    assert(not MarineTeamBrain:UpdateMemoryOfEntity(entities[8],true) and MarineTeamBrain:AddKnownEntity(2))
    if teh then
        local closed=actor(11,"FuncDoor",0,4)
        closed.type=1 closed.GetIsOpened=function()return false end
        entities[11]=closed
        local function check(p,mode)
            p.tehSiegeRoute={time=now,mode=mode or "door",point=zero(),entId=mode and 3 or 11}
            return TEHSiegeRoute(p)
        end
        assert(not check(marine) and not check(exo))
        assert(not check(marine,"fallback") and check(marine,"hive")=="hive")
        closed.type=0 assert(check(marine)=="door") closed.type=1
        do -- A hive behind shut siege doors: no path is asked for whose answer is thrown away.
            GetEnemyTeamNumber=function(t)return 3-t end
            local asked,plain,find,at=0,Pathing.GetPathPoints,Shared.GetEntitiesWithClassname,hive.GetOrigin
            local list={closed}
            local front=actor(12,"FuncDoor",0,40) front.type=0 front.GetIsOpened=function()return false end entities[12]=front
            Shared.GetEntitiesWithClassname=function(n)return n=="FuncDoor" and list or find(n)end
            local counting=function(a,b,path) asked=asked+1 if b.z<30 then return false end return plain(a,b,path) end
            Pathing.GetPathPoints=counting
            -- One think after the other until the search is done; never more than fifteen paths in one.
            local function ask() marine.tehSiegeRoute=nil now=now+7 local all,mode,point,ent=0 for i=1,40 do asked=0 now=now+1/6 mode,point,ent=TEHSiegeRoute(marine) all=all+asked assert(asked<=15,asked) if marine.tehSiegeRoute then break end end
                asked=all return mode,point,ent end
            hive.GetOrigin=function()return Vector(0,0,3)end
            assert(ask()==nil and asked==0)
            list={closed,front}
            local mode,_,ent=ask() assert(mode=="door" and ent==front and asked==1,tostring(mode)..asked)
            -- The hive in plain sight is looked for as before.
            hive.GetOrigin=at mode=ask() assert(mode=="hive" and asked>0)
            assert(Pathing.GetPathPoints==counting)
            -- No way there: the path stops short. TEH asks for 25 points round the hive and round each door leaf; a few will do.
            local leaves={} for i=1,10 do leaves[i]=actor(20+i,"FuncDoor",0,40+i*2) leaves[i].type=0 leaves[i].GetIsOpened=function()return false end entities[20+i]=leaves[i] end list=leaves
            local stop=function(a,b,path) asked=asked+1 path[1]=Vector(0,0,math.min(b.z,ends)) return true end
            Pathing.GetPathPoints=stop ends=2 mode=ask() assert(mode~="hive" and mode~="door" and asked<=25,asked)
            -- No path at all, not even a part of one (sg_atcs): spread out, and the next bot beside him does not ask again.
            local none=function() asked=asked+1 return false end Pathing.GetPathPoints=none mode=ask() assert(mode~="hive" and mode~="door" and asked>=100,asked) local first=asked
            local other={} for k,v in pairs(marine) do other[k]=v end other.sxRoute,other.tehSiegeRoute=nil,nil asked=0 TEHSiegeRoute(other) assert(other.tehSiegeRoute and asked==0,asked)
            print("no path at all: asked for",first,"then",asked) Pathing.GetPathPoints=stop
            -- At the doors TEH takes the leaf nearest the hive that has a point in reach (46 - 6 = 40, a path may end 2.5 m short).
            ends=39 mode,_,ent=ask() assert(mode=="door" and ent==leaves[3],tostring(mode)) print("paths asked for: far off <=25, at the door",asked)
            for i=1,10 do entities[20+i]=nil end
            Pathing.GetPathPoints,Shared.GetEntitiesWithClassname,hive.GetOrigin,entities[12]=plain,find,at,nil
        end
        local bot={GetPlayerOrder=noop}
        assert(kMarineBrainActions[1](bot,{},marine).weight==0)
        marine.GetEyePos=zero
        local trace=Shared.TraceRay
        Shared.TraceRay=function()return {entity=closed}end
        assert(kMarineBrainActions[2](bot,{},marine).weight==0)
        Shared.TraceRay=trace
        assert(kMarineBrainActions[2](bot,{},marine).weight==3)
        map="sg_slopsiege007" assert(check(marine)=="door" and MarineTeamBrain:AddKnownEntity(8)) map="sg_test"
        welded=true now=106 tick()
        assert(check(marine,"fallback")=="fallback" and MarineTeamBrain:AddKnownEntity(8))
    end
    now=201 tick() assert(AlienTeamBrain:AddKnownEntity(5) and MarineTeamBrain:AddKnownEntity(8))
    assert(kOnosBrainObjectives[1](PlayerBot).hive==crag)
    now=206 tunnel=true assert(kOnosBrainObjectives[1](PlayerBot).hive==hive)
    assert(#GetEntitiesForTeamByLocation("Crag",2,6)==0)
    assert(#AlienCommanderBrain:Update(PlayerBot)==1)
    assert(#GetEntitiesForTeamByLocation("Crag",2,6)==0)
    local closest=Pathing.GetClosestPoint
    Pathing.GetClosestPoint=function(p)
        if p.y>4 and math.abs(p.x)>0.5 then return Vector(p.x,6,p.z) end
        return closest(p)
    end
    BotMotion:SetDesiredMoveTarget(Vector(0,6,0))
    assert(math.abs(BotMotion.desiredMoveTarget.x)>0.5 and BotMotion.desiredMoveTarget.y==6)
    BotMotion:OnGenerateMove(player)
    now=now+1 player.GetOrigin=function()return Vector(0,0,1)end
    assert(BotMotion:OnGenerateMove(player) and not BotMotion.ignoreStuck)
    player.GetOrigin=zero
    Pathing.GetClosestPoint=closest
    BotMotion:SetDesiredMoveTarget(Vector(0,0,10))
    bad=true
    if teh then
        BotMotion:GetOptimalMoveDirection(zero(),Vector(0,0,10))
        assert(BotMotion.currPathPoints[1].y==0)
        combat=true assert(not kOnosBrainActions[1](PlayerBot,{}).bestMem)
        combat=false TEHBotHasHumanOrder=yes assert(not kOnosBrainActions[1](PlayerBot,{}).bestMem)
        TEHBotHasHumanOrder=nil assert(kOnosBrainActions[1](PlayerBot,{}).bestMem.entId==5)
    else
        local path={}
        BotPathing_GetPathPoints(player,zero(),Vector(0,0,10),path)
        assert(path[1].y==0)
        GetEntitiesWithinRange=function()return {door}end
        assert(BotPathing_FindPathBlocker(player,{door:GetOrigin()},{},1,4)==door)
    end
    bad=false
    for i=1,6 do now=now+0.25 PlayerBot:GenerateMove()end
    assert(PlayerBot.siegeSidestep.stepUntil)
    health=0.5
    for i=1,4 do now=now+0.5 PlayerBot:GenerateMove() end
    assert(PlayerBot.siegeOnosYield.yieldUntil==now+4)
    assert(PlayerBot:GenerateMove().move.z<0)
    ledge=true assert(PlayerBot:GenerateMove().move:GetLength()==0)
    ledge=false
    now=PlayerBot.siegeOnosYield.yieldUntil
    assert(PlayerBot:GenerateMove().move.z==1 and not PlayerBot.siegeOnosYield.yieldUntil)
    ledge=true
    kSiegeMapHasBotLogic=true
    assert(PlayerBot:GenerateMove().move.z==1)
    assert(#AlienCommanderBrain:Update(PlayerBot)==0)
    -- Evolving: it keeps its old goal, but nothing here adds to the game's own move (here always 0,0,1)
    if teh then
        kSiegeMapHasBotLogic=nil ledge=false health=1 PlayerBot.siegeOnosYield=nil BotMotion:SetDesiredMoveTarget(Vector(0,0,10))
        local isa,step=player.isa,PlayerBot.siegeSidestep PlayerBot.siegeSidestep=nil player.isa=function(_,n) return n=="Embryo" or n=="Player" end
        for i=1,20 do now=now+0.25 local m=PlayerBot:GenerateMove() assert(m.move.x==0 and m.move.z==1 and m.commands==0 and not PlayerBot.siegeSidestep,"egg steered") end
        player.isa,PlayerBot.siegeSidestep=isa,step
    end
    """)
    print(mode, "field bot checks passed")
