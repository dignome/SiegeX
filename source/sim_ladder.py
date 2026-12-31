"""The marine base ladder of sg_supersiege9001 with the engine's own ladder and movement arithmetic: up and down
from many places, with the gallery shut. Same arguments as sim_raised_walk.py."""
import random, sys
import sim_raised_walk as S
S.load(S.root.parent/'siegexplusplus/backups/ref-maps/sg_supersiege9001.level')
S.LADDER=(-24.21,-36.37,-128.45,1.06,7.01,1.49)
a=S.Area(-32,-150,4,-118,[(-16,-36.4,-144.6,2.6)])
w=lambda x0,x1,z0,z1:[(float(p[0]),float(p[1]),float(p[2])) for p in a.pos if x0<p[0]<x1 and z0<p[2]<z1 and abs(p[1]+36.4)<.2]
west,east=w(-27.5,-24,-138,-127),w(-6,-1,-138,-128); rnd=random.Random(5)
for name,A,B in (('up  ',west,east),('down',east,west)):
    ok=0;times=[];bad=[];n=0
    for i in range(int(sys.argv[3]) if len(sys.argv)>3 else 30):
        s,g=rnd.choice(A),rnd.choice(B); r=S.run(a,s,g,'walk',sprint=i%2==0,seed=i,limit=30)
        n+=r[2]<=1.5; times.append(r[0]); ok+='climbed' in r[4]
        if r[2]>1.5: bad.append((tuple(round(v,1) for v in s),tuple(round(v,1) for v in g),r[4]))
    print(f"{name}: arrived {n}/{len(times)}, on the ladder {ok}/{len(times)}, {min(times):.0f} to {max(times):.0f} seconds",bad[:4])
