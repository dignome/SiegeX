"""SiegeX: the unseen view model of a swallowed marine.

    python make_devour_timing.py <TEH's models/alien/devour/Onos_stomach_view.model>

TEH's own stomach view model carries the strike timing (its clips and the animation graph's tags deal the
damage). This writes it again as devoured_timing_view.model with all clips but nothing to draw: a single
triangle of no size, and the axe view model's field of view. lua/siegex/DevourAxe.lua draws the rest.
"""
import os,struct,sys
d=open(sys.argv[1],'rb').read(); o=4; out=d[:4]; mat=b'models/marine/hands/hands.material'
while o+8<=len(d):
    i,n=struct.unpack_from('<II',d,o); b=d[o+8:o+8+n]; o+=8+n
    if i==1: b=struct.pack('<I',3)+(b[4:60]+b'\xff'*4+struct.pack('<fI',1,0)+struct.pack('<fI',0,0)*3)*3
    if i==2: b=struct.pack('<4I',3,0,1,2)
    if i==3: b=struct.pack('<6I',1,0,0,1,1,0)
    if i==4: b=struct.pack('<II',1,len(mat))+mat
    if i==11: k=8+struct.unpack_from('<I',b,4)[0]+4; b=b[:k]+struct.pack('<f',1.1344640)+b[k+4:]
    out+=struct.pack('<II',i,len(b))+b
p=os.path.join(os.path.dirname(os.path.abspath(__file__)),'../../output/models/siegex/devour/devoured_timing_view.model')
open(p,'wb').write(out); print(len(out))
