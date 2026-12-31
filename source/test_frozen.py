"""The line at a Phase Gate, and what aliens attack when the Command Station cannot be reached. Real floor of
sg_supersiege9001 with the base of the 13:54 round. Arguments: TEH folder, sg_siege2k4 folder."""
import sys,os
import sim_raised_walk as S, sim_raised_places as P
S.load(S.root.parent/'siegexplusplus/backups/ref-maps/sg_supersiege9001.level')
Y=-36.37
B={'CommandStation':(-2.01,-139.43,2.3),'ShieldGenerator':(-.26,-136.4,.8),'RoboticsFactory':(-3.23,-135.05,2.1),'ArmsLab':(-6.88,-132.8,1.1),'Armory':(-5.01,-129.48,1.1),'Observatory':(-5.5,-135.34,.8),'PhaseGate':(-7.67,-138.99,1.1),'Lab1':(-8.87,-129.58,1.2),
 'E0':(-8.33,-145.19,1),'E1':(-15.85,-145.19,1),'E2':(-25.4,-145.19,1),'E3':(-27.38,-141.73,1),'E4':(-27.38,-135.53,1),'E5':(-27.38,-128.52,1)}
LAB2=(-13.3,-144,1.2); LAB3=(-23,-143,1.2)
def area(b): return S.Area(-32,-150,4,-100,[(x,Y,z,r) for x,z,r in b.values()])
IDS="kTechId=setmetatable({},{__index=function(t,k)return k end}) kTechDataObstacleRadius='h' function EnumToString(a,b)return b end "
def cut(b,x,z,r,around=(-2.01,-139.43)):
    vm=P.machine(area(b)); vm.execute(IDS+"function LookupTechData(t,k,d)return d end function GetRandomBuildPosition()end do local e=Event Event=nil Script.Load('lua/siegex/BuildRoom.lua') Event=e end")
    return vm.eval("function(x,y,z,r,a,b,c)return SiegeXCutOff(Vector(x,y,z),r,Vector(a,b,c))end")(x,Y,z,r+.5,around[0],Y,around[1])
n=cut(B,*LAB2); print('the second Prototype Lab of that round would shut in',n,'squares'); assert n>40
free=[(x,z) for x,z in((-24,-133),(-4,-131.5)) if cut(B,x,z,.6)<=6]; print('harmless places still allowed:',free); assert free
full=dict(B,Lab2=LAB2,Lab3=LAB3)
def world(b):
    vm=P.machine(area(b)); vm.globals().pySolid=lambda *q:False
    vm.execute(IDS+"""BotMotion={GetOptimalMoveDirection=function()end,OnGenerateMove=function()end,SetDesiredMoveTarget=function()end}
    Script.Load('lua/sg_Config.lua') Script.Load('lua/siegex/FieldBots.lua') Script.Load('lua/siegex/field/Walk.lua')
    F=SiegeXFieldBots F.note=function(t)said=t end F.walker=function()return true end F.alien=F.walker F.enabled=F.walker
    ents={} function add(id,class,x,y,z)local e={o=Vector(x,y,z)} function e:GetId()return id end function e:GetOrigin()return Vector(self.o)end function e:GetIsAlive()return true end
      function e:isa(c)return c==class end function e:GetClassName()return class end function e:GetName()return class..id end function e:GetTeamNumber()return class=='Onos' and 2 or 1 end ents[id]=e return e end
    Shared.GetEntity=function(id)return ents[id] end function GetEntitiesWithMixinForTeamWithinRange(_,_,o,r)local t={} for id,e in pairs(ents)do if id<100 and (e.o-o):GetLength()<=r then t[#t+1]=e end end return t end""")
    for i,(k,(x,z,r)) in enumerate(b.items()): vm.globals().add(i+1,k,x,Y,z)
    return vm
for name,b in(('open',B),('built shut',full)):
    vm=world(b); vm.execute("""station=ents[1] kOnosBrainObjectives={function()return {name='SiegePush',weight=1,target=station,perform=function(m,b,br,p,a)hit=a.target end}end}
    Script.Load('lua/siegex/field/PushTarget.lua') onos=add(100,'Onos',-4,-40.2,-138) for i=1,6 do now=now+1 local a=kOnosBrainObjectives[1]() a.perform(nil,nil,nil,onos,a) end""")
    print('Onos under the Command Station, platform',name,'->',vm.eval("hit:GetClassName()"),vm.eval("said or ''"))
    if name=='open': assert vm.eval("hit==station")
    else: assert vm.eval("hit~=station") and vm.eval("hit:GetClassName()") in('E2','E3','E4','E5','Lab3')
    # The line at the gate: one marine right under it, two on the platform, one held up beside it
    vm.execute("""MarineTeamBrain={SortPGQueue=function(self,g)local at=ents[g].o table.sort(self.phaseGateQueues[g],function(a,b)return (ents[a].o-at):GetLength()<(ents[b].o-at):GetLength() end)end}
    function FindNearestPhaseGate()return 5,ents[7] end said=nil Script.Load('lua/siegex/field/GateQueue.lua')
    under=add(200,'Marine',-7.7,-40.2,-138.9) a=add(201,'Marine',-7.5,-36.4,-134.4) b=add(202,'Marine',-7.2,-36.4,-144)
    q={200,201,202} T=setmetatable({phaseGateQueues={[7]=q}},{__index=MarineTeamBrain}) T:SortPGQueue(7) assert(q[1]==201 and q[3]==200)
    for i=1,8 do now=now+1 T:SortPGQueue(7) end assert(q[1]==202 and said,q[1]) for i=1,12 do now=now+1 T:SortPGQueue(7) end
    now=now+10 for i=1,6 do now=now+1 _,g=FindNearestPhaseGate(under) end _,h=FindNearestPhaseGate(a)""")
    assert vm.eval("h~=nil"); assert vm.eval("g~=nil")==(name=='open'),(name,vm.eval("g~=nil"))
    print('   gate line passed; marine under the gate',"goes up to it" if name=='open' else "walks instead")
print("Frozen base checks passed")
