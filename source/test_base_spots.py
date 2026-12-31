"""The map's own building places of the marine base (botMarineBuildSpots): used first and in order, spares after them, the
floor to leave free stays free, a place is given up after three refused orders, not for being asked for, and what a player asks for is left alone.
No arguments: a made-up base, a platform 6.5 m over a wide floor."""
import math
from test_build_stairs import base,HOLE,Floor,C
cell={}
for i in range(int(-11/C),int(11/C)):
    for j in range(int(-22/C),int(5/C)):
        x,z=(i+.5)*C,(j+.5)*C; l=cell.setdefault((i,j),[])
        if z<4: l.append(0.)
        if -4<z<4 and abs(x)<10.5: l.append(6.5)
        elif -18<z<=-4 and 8.5<abs(x)<10.5: h=6.5*(z+18)/14; l[:]=[h]
f=Floor(cell); CS=(4,6.5,0); far=lambda p,q:math.hypot(p[0]-q[0],p[2]-q[1])
PRE='''CommanderBrain={ExecuteTechId=function() calls=(calls or 0)+1 return done end} kTechDataSupply='s'
local look=LookupTechData function LookupTechData(t,k,d) if k=='s' then return 20 end return look(t,k,d) end
GetSupplyUsedByTeam=function() return used end GetMaxSupplyForTeam=function() return 200 end '''
def run(g,holes):
    g.started=True
    def ask(n,d=15,k=6):
        for _ in range(k):
            p=g.ask(n,*CS,d)
            if p: return p
    def build(n,**k):
        p=ask(n,**k); y=f.closest(p[0],p[1]-1,p[2])[1][1]; g.put(n,p[0],y,p[2]); holes.append((p[0],y,p[2],HOLE[n])); return p[0],y,p[2]
    g.loadstring("""kSiegeConfig.botMarineBuildSpots={x={ArmsLab={{0,0,-12},{4,0,-12}},Armory={{-4,0,-12}},any={{0,0,-17}},keepClear={{-11,-5,11,5,6.5}}}}""")()
    assert far(ask('ArmsLab'),(0,-12))<.1
    # asked for again and again without an order: the same place every time
    assert all(far(ask('ArmsLab'),(0,-12))<.1 for _ in range(60))
    # orders through the commander's brain. Without money, technology or supply they do not count; three real refusals do
    g.loadstring("""allowed,afford,used,done=true,true,0,false
     com={GetTeamNumber=function() return 1 end,GetTechTree=function() return {GetTechNode=function() return {} end} end,GetTechAllowed=function() return allowed,afford end}
     function order(x,y,z) return CommanderBrain.ExecuteTechId({},com,kTechId.ArmsLab,Vector(x,y,z),com) end""")()
    p=ask('ArmsLab')
    g.afford=False; [g.order(*p) for _ in range(9)]; g.afford=True; g.allowed=False; [g.order(*p) for _ in range(9)]; g.allowed=True
    g.used=200; [g.order(*p) for _ in range(9)]; g.used=0
    assert far(ask('ArmsLab'),(0,-12))<.1
    g.order(*p); g.order(*p); assert far(ask('ArmsLab'),(0,-12))<.1
    g.order(*p); assert far(ask('ArmsLab'),(4,-12))<.1
    g.now+=70; assert far(ask('ArmsLab'),(0,-12))<.1
    g.order(*p); g.order(*p); g.done=True; g.order(*p); g.done=False; g.order(*p); assert far(ask('ArmsLab'),(0,-12))<.1    # one that worked clears the count
    assert far(build('ArmsLab'),(0,-12))<.1
    assert far(build('Armory'),(-4,-12))<.1 and far(build('ArmsLab'),(4,-12))<.1
    assert far(build('PrototypeLab'),(0,-17))<.1                           # no list of its own: a spare place
    for n in ('ArmsLab','Observatory','PhaseGate','PrototypeLab','Armory'):
        p=ask(n); assert not p or p[1]<4,(n,p)                             # nothing on the platform any more
        if p: build(n)
    p=ask('InfantryPortal',10); assert p and p[1]>6,p                      # portals have to stay there
    near=[ask('Observatory',6) for _ in range(6)]; assert any(p and p[1]>6 for p in near),near      # asked for by a player beside the station
base(f,[CS],3,(),probe=run,before=PRE)
print('Own building places of a base passed')
