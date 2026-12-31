"""Build the pre-combat portals and the shared glow atlas in a staging folder. Rooms: arenas.py.
Usage: python build.py <NS2 install> <empty staging folder>
"""
from pathlib import Path
from math import sin, cos, pi, ceil
import sys, struct, subprocess, tempfile
from xml.sax.saxutils import escape
game,stage=[Path(x).resolve() for x in sys.argv[1:]]
assert not stage.exists() or not any(stage.iterdir())
models=stage/'models/siegex/precombat'
mat=stage/'materials/siegex/precombat'
for folder in (models,mat):folder.mkdir(exist_ok=True,parents=True)
# Albedo and light strips share one small atlas. Rows are mirrored for both UV conventions.
def atlas(glow):
    colors=[(34,46,57),(68,84,94),(110,128,134),(18,25,36),(36,201,255),(255,120,32),(57,254,164),(244,246,215)]
    buf=bytearray()
    for y in range(128):
        for x in range(1024):
            tile=x//128
            u,v=min(x%128,127-x%128),min(y,127-y)
            rgb=colors[tile]
            f=1
            if tile<4:
                f=.88+((x*13+y*31+x*y)%19)*.006
                if min(u,v)<5:f=.28
                elif min(u,v)<7:f=1.32
                elif (u-12)**2+(v-12)**2<12:f=.26
                elif tile==3 and 16<v<54 and u>18:f=.4 if v%6<4 else 1.8
                elif tile==1 and v in (18,19) and u>32:f=.52
                if glow:f*=.35
            buf.extend([*[min(255,int(z*f)) for z in rgb[::-1]],255])
    words=[124,0x100f,128,1024,4096,0,0]+[0]*11+[32,0x41,0,32,0xff0000,0xff00,0xff,0xff000000,0x1000,0,0,0,0]
    return b'DDS '+struct.pack('<31I',*words)+buf
for glow,name in enumerate(['deck','glow']):
    (mat/(name+'.dds')).write_bytes(atlas(glow))
(mat/'deck.material').write_text('''shader = "shaders/Model_emissive.surface_shader"
albedoMap = "materials/siegex/precombat/deck.dds"
normalMap = "materials/dev/dev_normal.dds"
specularMap = "materials/dev/black.dds"
emissiveMap = "materials/siegex/precombat/glow.dds"
surface = "metal"
''')
P,N,T=[],[],[]
surface='deck'
def quad(points,tile):
    a,b,c,d=points
    x,y,z=[b[i]-a[i] for i in range(3)]
    u,v,w=[d[i]-a[i] for i in range(3)]
    norm=(y*w-z*v,z*u-x*w,x*v-y*u)
    length=sum(k*k for k in norm)**.5
    for j in [0,1,2,0,2,3]:
        P.extend(points[j]);N.extend(k/length for k in norm)
        T.extend(((tile+(.99 if j in (1,2) else .01))/(16 if surface=='portal' else 8),.99 if j>1 else .01))
def box(x,y,z,w,h,d,tile,angle=0):
    # Centre, full size. Axes in cyclic order give outward normals.
    sizes=[w,h,d]
    def rot(pt):
        a,b,c=pt
        return x+a*cos(angle)-c*sin(angle),y+b,z+a*sin(angle)+c*cos(angle)
    for axis in range(3):
        s,t=(axis+1)%3,(axis+2)%3
        nx,ny=ceil(sizes[s]/3),ceil(sizes[t]/3)
        for sign in (-1,1):
            for i in range(nx):
                for j in range(ny):
                    corners=[]
                    for a,b in [(0,0),(1,0),(1,1),(0,1)]:
                        p=[0]*3
                        p[axis]=sizes[axis]*sign/2
                        p[s]=sizes[s]*((i+a)/nx-.5)*sign
                        p[t]=sizes[t]*((j+b)/ny-.5)
                        corners.append(rot(p))
                    quad(corners,tile)
def compile_asset(name):
    with tempfile.TemporaryDirectory() as tmp:
        tmp=Path(tmp)
        def source(n,values,labels):
            parts=' '.join('%.6f'%v for v in values)
            params=''.join(f'<param name="{k}" type="float"/>' for k in labels)
            return f'<source id="{n}"><float_array id="{n}-a" count="{len(values)}">{parts}</float_array><technique_common><accessor source="#{n}-a" count="{len(values)//len(labels)}" stride="{len(labels)}">{params}</accessor></technique_common></source>'
        count=len(P)//9
        assert len(P)==len(N)==count*9 and len(T)==count*6 and count<21000
        image=escape((mat/(surface+'.dds')).as_posix())
        indices=' '.join(f'{i} {i} {i}' for i in range(count*3))
        (tmp/'mesh.dae').write_text(f'''<?xml version="1.0" encoding="utf-8"?>
<COLLADA xmlns="http://www.collada.org/2005/11/COLLADASchema" version="1.4.1">
<asset><unit name="meter" meter="1"/><up_axis>Y_UP</up_axis></asset>
<library_images><image id="img"><init_from>{image}</init_from></image></library_images>
<library_effects><effect id="fx"><profile_COMMON><newparam sid="surf"><surface type="2D"><init_from>img</init_from></surface></newparam><newparam sid="samp"><sampler2D><source>surf</source></sampler2D></newparam><technique sid="common"><lambert><diffuse><texture texture="samp" texcoord="UV"/></diffuse></lambert></technique></profile_COMMON></effect></library_effects>
<library_materials><material id="mat" name="{surface}"><instance_effect url="#fx"/></material></library_materials>
<library_geometries><geometry id="geom" name="room"><mesh>
{source('pos',P,'XYZ')}{source('n',N,'XYZ')}{source('uv',T,'ST')}
<vertices id="v"><input semantic="POSITION" source="#pos"/></vertices>
<polylist material="m" count="{count}"><input semantic="VERTEX" source="#v" offset="0"/><input semantic="NORMAL" source="#n" offset="1"/><input semantic="TEXCOORD" source="#uv" offset="2" set="0"/><vcount>{'3 '*count}</vcount><p>{indices}</p></polylist>
</mesh></geometry></library_geometries>
<library_visual_scenes><visual_scene id="scene"><node id="room" name="room" type="NODE"><matrix sid="transform">1 0 0 0 0 1 0 0 0 0 1 0 0 0 0 1</matrix><instance_geometry url="#geom"><bind_material><technique_common><instance_material symbol="m" target="#mat"><bind_vertex_input semantic="UV" input_semantic="TEXCOORD" input_set="0"/></instance_material></technique_common></bind_material></instance_geometry></node></visual_scene></library_visual_scenes>
<scene><instance_visual_scene url="#scene"/></scene></COLLADA>''')
        script=tmp/'mesh.model_compile'
        script.write_text(f'material_path_replace "{stage.as_posix()}/" ""\ngeometry "mesh.dae"\n')
        out=models/(name+'.model')
        subprocess.run([str(game/'x64/CompileModel.exe'),'-material_src',str(stage),'-material_dst',str(stage),str(script),str(out)],cwd=game/'x64',check=True)
        print(name,count,len(out.read_bytes()))
        assert ('materials/siegex/precombat/'+surface+'.material').encode() in out.read_bytes()
    P.clear();N.clear();T.clear()
# Portal-only atlas: anodised ribs, scored titanium, grilles, hazard paint,
# three independent light temperatures per team and a specular mask.
def portal_atlas(channel):
    import random
    rng=random.Random(901)
    palette=[(30,39,51),(79,94,110),(153,168,177),(13,19,29),
        (12,185,255),(255,98,9),(25,238,144),(233,248,255),
        (9,67,113),(132,46,5),(8,96,60),(137,244,255),(255,214,104),(154,255,211),
        (228,153,40),(41,53,62)]
    data=bytearray()
    for y in range(128):
        for i,rgb in enumerate(palette):
            stroke=rng.uniform(-.055,.055)
            for x in range(128):
                u,v=min(x,127-x),min(y,127-y)
                light=4<=i<=13
                f=1.
                if not light:
                    f=.94+stroke+rng.uniform(-.075,.075)
                    if i==14 and (x+y)%64<32:f*=.13
                    if i==15 and 12<u and v>10:f*=(.18,.18,.22,.28,.42,1.65,1.3,1.1)[v%8]
                    if min(u,v)<6:f*=.42
                    elif min(u,v)<8:f*=1.48
                    if i in (0,1) and 16<u and v in (16,17):f*=.5
                    if i<3 and (u-15)**2+(v-15)**2<13:f*=.25
                elif i in (4,5,6):
                    f=.8+.2*min(1,v/23)
                if channel=='energy':f*=1 if light else .08
                if channel=='alloy':
                    f*=.04 if light else (.42,.58,.72,.16)[min(3,i)]
                    pixel=(215,215,215)
                else:pixel=rgb
                data.extend([*[min(255,int(z*f)) for z in pixel[::-1]],255])
    words=[124,0x100f,128,2048,8192,0,0]+[0]*11+[32,0x41,0,32,0xff0000,0xff00,0xff,0xff000000,0x1000,0,0,0,0]
    return b'DDS '+struct.pack('<31I',*words)+data
for channel in ('portal','energy','alloy'):
    (mat/(channel+'.dds')).write_bytes(portal_atlas(channel))
(mat/'portal.material').write_text('''shader = "shaders/Model_emissive.surface_shader"
albedoMap = "materials/siegex/precombat/portal.dds"
normalMap = "materials/dev/dev_normal.dds"
specularMap = "materials/siegex/precombat/alloy.dds"
emissiveMap = "materials/siegex/precombat/energy.dds"
surface = "metal"
''')
# Revolve an (inner bottom -> outer bottom -> top -> inner top) section.
# The cross section runs counterclockwise. Stepped bevels catch grazing light.
def sweep(profile,start,span,n):
    def point(a,p):return p[0]*cos(a),p[1],p[0]*sin(a)
    for i in range(n):
        a=start+span*i/n
        b=start+span*(i+1)/n
        for j,p in enumerate(profile):
            q=profile[(j+1)%len(profile)]
            quad([point(a,p),point(a,q),point(b,q),point(b,p)],p[2])
    if span<2*pi-.00001:
        for a,reverse in [(start,True),(start+span,False)]:
            path=[point(a,p) for p in profile]
            if reverse:path.reverse()
            for j in range(1,len(path)-1,2):
                quad([path[0],path[j],path[j+1],path[j+2]],3)
def band(r,y,w,h,t,a=0,span=2*pi,n=64):
    sweep([(r-w/2,y-h/2,t),(r+w/2,y-h/2,t),(r+w/2,y+h/2,t),(r-w/2,y+h/2,t)],a,span,n)
def radial(a,r,y,w,h,d,t):
    box(cos(a)*r,y,sin(a)*r,w,h,d,t,a)
surface='portal'
for tile,name in [(4,'blue'),(5,'amber'),(6,'return')]:
    hot,dim=tile+7,tile+4
    # Low, walk-through deck with a dark central iris and engraved X.
    sweep([(.001,-.016,3),(1.48,-.016,0),(1.48,.026,1),(1.43,.069,3),
           (.42,.069,0),(.001,.069,0)],0,2*pi,64)
    band(1.46,.044,.025,.018,tile)
    band(1.308,.074,.14,.015,3)
    band(1.112,.082,.038,.024,2)
    band(1.061,.08,.023,.019,tile)
    band(.52,.083,.086,.026,3)
    band(.483,.097,.016,.01,hot)
    band(.424,.081,.019,.015,dim)
    for a in (-.78,.78):
        box(0,.084,0,.66,.022,.105,tile,a)
    for j in range(12):
        a=pi*j/6
        sweep([(.57,.07,3),(1.016,.07,1),(1.016,.084,2),(.993,.102,0),
               (.60,.102,1),(.57,.08,3)],a-.247,.494,4)
        band(.922,.106,.093,.009,15,a-.18,.36,2)
        band(.621,.106,.026,.012,dim,a-.20,.4,3)
        if j%3:
            sweep([(1.16,.072,0),(1.433,.072,1),(1.433,.115,2),(1.397,.141,1),
                   (1.19,.141,2),(1.16,.113,3)],a-.233,.466,5)
            band(1.29,.146,.095,.012,3,a-.21,.42,5)
            band(1.29,.154,.054,.01,tile,a-.18,.36,5)
            for s in (-1,1):radial(a+s*.191,1.387,.147,.036,.012,.034,3)
        else:
            # Four armoured emitter heads with a bright inset lens.
            radial(a,1.30,.128,.346,.129,.46,0)
            radial(a,1.30,.204,.32,.045,.399,2)
            radial(a,1.30,.232,.286,.02,.35,3)
            radial(a,1.30,.247,.195,.02,.268,tile)
            radial(a,1.30,.262,.075,.012,.24,hot)
            radial(a,1.478,.127,.02,.065,.30,14)
            for s in (-1,1):
                radial(a+s*.192,1.32,.18,.32,.232,.086,1)
                radial(a+s*.192,1.32,.305,.25,.02,.066,2)
        for k in range(-2,3):
            radial(a+.086*k,.768,.109,.092 if k==0 else .043,.012,.017,hot if k==0 else 2)
    compile_asset(name)
    # Two independent rigid light fields, sharing the deck material.
    for i in range(3):
        a=i*2*pi/3
        band(.95,.19,.032,.024,tile,a,1.43,15)
        band(.95,.19,.036,.026,hot,a+1.43,.18,3)
        band(.88,.216,.013,.012,dim,a+.28,1.65,14)
        for k in range(7):
            radial(a+k*.068,1.02,.22+.014*k,.018,.044+.028*k,.03,tile)
    compile_asset(name+'_orbit')
    for j in range(4):
        a=j*pi/2
        band(.69,.60,.013,.018,tile,a+.08,.84,9)
        band(.69,.60,.018,.023,hot,a+.935,.09,2)
        for k in range(6):
            # Broken vertical filaments leave sightlines through the field.
            angle=a+.19*k+.09*(j%2)
            h=.08+.041*((k*5+j)%5)
            radial(angle,.71+.055*(k%3),.26+h/2,.014,h,.014,dim if k%2 else tile)
            radial(angle,.71+.055*(k%3),.43+h+.19*((k+j)%4),.018,.052,.018,hot)
        for s in (-1,1):
            for k in range(4):
                radial(a+s*(.052+.099*k),.70,.96-.048*k,.022,.055,.081,hot if k==0 else tile)
    compile_asset(name+'_signal')
