"""Marine Start of sg_supersiege9001 as it stood in the 14:17 round: an Extractor on the strip that is the only way
off the Command Station's platform. Marines on both sides of it, under the platform and on the ledge, and what
BuildRoom.lua allows there. Arguments: TEH folder, sg_siege2k4 folder."""
import sys
import sim_raised_walk as S, sim_raised_places as P
S.load(S.root.parent/'siegexplusplus/backups/ref-maps/sg_supersiege9001.level')
Y=-36.37
EX=[(-15.85,-145.19),(-25.4,-145.19),(-27.38,-141.73),(-27.38,-135.53),(-27.38,-128.52)]
E=[(x,Y,z,1.35,1.0) for x,z in EX]
CORE=[(-2.01,Y,-131.68,2.35,2.0),(-.26,Y,-134.71,.8,.6),(-4.07,Y,-136.32,1.1,.9),(-.31,Y,-136.38,1.1,.9)]
ROBO=(-5.73,Y,-143.32,2.1,1.7); LATE=[(-22.61,-36.93,-140.64,.8,.6),(-6.88,Y,-131.26,1.1,.9)]
def area(h):
    a=S.Area(-60,-152,4,-85,h)
    # What is really there to stand on: the floor goes on past the pathing floor to the ledge.
    for x in range(int((-23.3-a.x0)/S.C),int((-8-a.x0)/S.C)):
        for z in range(int((-145.6-a.z0)/S.C),int((-142.75-a.z0)/S.C)):
            l=a.solid.setdefault((x,z),[])
            if all(abs(y+36.4)>.4 for y in l): l.append(-36.4)
    return a
def ents(h): return "ENTS={} for i,e in ipairs({"+",".join("{%f,%f,%f,%f}"%t[:4] for t in h)+"})do ENTS[i]={GetId=function()return i end,GetTechId=function()return e[4] end,isa=function()return false end,GetIsAlive=function()return true end,GetOrigin=function()return Vector(e[1],e[2],e[3])end}end"
S.LADDER=(-24.21,-36.37,-128.45,1.06,7.01,1.49)
import numpy as np
def engine(a):
    """No way from a to b: the game's answer then starts on the floor the goal can be reached from."""
    comp={}; k=0
    for n in a.nodes:
        if n in comp: continue
        q=[n]; comp[n]=k
        for c in q:
            for dx in(-1,0,1):
                for dz in(-1,0,1):
                    for y in a.walk.get((c[0]+dx,c[1]+dz),()):
                        m=(c[0]+dx,c[1]+dz,y)
                        if m not in comp and abs(y-c[2])<.45: comp[m]=k; q.append(m)
        k+=1
    ids=np.array([comp[n] for n in a.nodes]); old=a.path
    def path(p,g):
        i,j=a.closest(*p),a.closest(*g)
        if ids[i]!=ids[j]:
            d=((a.pos-np.array(p))**2).sum(1); d[ids!=ids[j]]=1e9; q=int(d.argmin())
            if d[q]<64: return old(tuple(a.pos[q]),g)
        return old(p,g)
    a.path=path; return a
def go(name,h,s,g):
    a=engine(area(h)); S.SETUP=ents(h)
    r=[S.run(a,s,g,'walk',seed=k,limit=60) for k in (1,2)]
    print(f"{name}: arrived {sum(x[2]<=2.3 for x in r)}/2, seconds {[round(x[0]) for x in r]} {r[0][4]}",flush=True); return all(x[2]<=2.3 for x in r)
ok=[] if 'cut' in sys.argv else [go('platform to Lump Room, Extractor on the strip',CORE+E,(-6,Y,-139),(-15,-40.2,-105)),
 go('lower floor up to the platform',CORE+E,(-12,-40.2,-135),(-6,Y,-134)),
 go('under the platform, up to it',CORE+E,(-7,-40.2,-134),(-6,Y,-139)),
 go('ledge to the west gallery',CORE+E+LATE,(-20,-33.4,-128.5),(-25.5,Y,-132)),
 go('that round, with the factory: lower floor up to the platform',CORE+E+LATE+[ROBO],(-12,-40.2,-135),(-5.5,Y,-139.8)),
 go('the same: under the platform',CORE+E+LATE+[ROBO],(-7,-40.2,-134),(-5.5,Y,-139.8)),
 go('the same: platform to the gallery',CORE+E+LATE+[ROBO],(-5.5,Y,-139.8),(-25.5,Y,-132)),
 go('the same: gallery to the platform',CORE+E+LATE+[ROBO],(-25.5,Y,-132),(-5.5,Y,-139.8))]
def cut(h,x,z,r,spread=False):
    vm=P.machine(area(h)); vm.globals().pySolid=lambda *q:S.solid(a,*q); a=area(h); vm.execute(ents(h)); vm.globals().SPREAD=spread
    vm.execute("""kTechId=setmetatable({},{__index=function(t,k)return k end}) function GetRandomBuildPosition()end T=0 Shared.GetTime=function()return T end
    do local e=Event Event=SPREAD and {Hook=function(_,f)tick=f end} or nil Script.Load('lua/siegex/BuildRoom.lua') Event=e end
    BotMotion={GetOptimalMoveDirection=function()end,OnGenerateMove=function()end} Script.Load('lua/sg_Config.lua') Script.Load('lua/siegex/FieldBots.lua') Script.Load('lua/siegex/field/Walk.lua')""")
    # As on the server: a part of the walk each tick, then the gaps past the buildings.
    if spread: vm.execute("B=Vector(-2.01,-36.37,-131.68) n=0 while not SiegeXFloorReady(B) do T=T+1/30 tick() n=n+1 assert(n<200) end for i=1,3 do SiegeXCutOff(B,1,B) for k=1,60 do T=T+1/60 tick() end end assert(n>10)")
    return vm.eval("function(x,y,z,r)return SiegeXCutOff(Vector(x,y,z),r,Vector(-2.01,-36.37,-131.68))end")(x,Y,z,r+.5)
print('that round'"'"'s factory would shut in',cut(CORE[:3]+E[:1],-5.73,-143.32,2.1)); n=cut(CORE+E,-13.3,-144,1.2),cut(CORE+E,-4.5,-140,1.2),cut(CORE+E,-23,-133,1.2); print('squares shut in: lab on the strip',n[0],', by the free tech point',n[1],', on the gallery',n[2])
assert n[0]>100 and n[1]<=6 and n[2]<=6
for x,z,r in ((-13.3,-144,1.2),(-5.73,-143.32,2.1),(-23,-133,1.2)): assert cut(CORE+E,x,z,r)==cut(CORE+E,x,z,r,True)       # spread over ticks: the same answer
assert all(ok)
print('Ways in and out of the base passed')
