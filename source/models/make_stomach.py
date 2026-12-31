"""SiegeX: the stomach chamber round a marine whom an Onos has swallowed.

    python make_stomach.py [texture size, 2048]

Writes output/models/siegex/devour/gut_wall.model and gut_acid.model and their textures. The .model files
are written directly (format notes: project doc "siegex-devoured-marine-axe"). The chamber is a closed
sack seen from inside, its origin at the marine's eyes, z along the Onos. All shapes and colours come
from the functions here; nothing is taken from another stomach model.
"""
import os,struct,sys
import numpy as np
from PIL import Image
from dds_blocks import write
HERE=os.path.dirname(os.path.abspath(__file__)); OUT=os.path.join(HERE,'../../output'); DIR='models/siegex/devour/'
TS=int(sys.argv[1]) if len(sys.argv)>1 else 2048
rng=np.random.default_rng(7); GR=rng.normal(size=(32,32,32,3)).astype(np.float32); GR/=np.linalg.norm(GR,axis=-1,keepdims=True)
ROT=np.linalg.qr(np.random.default_rng(3).normal(size=(3,3)))[0].astype(np.float32)   # off the axes, so no grid shows
def noise(p):
    """Gradient noise, about -1..1."""
    p=np.asarray(p)@ROT; i=np.floor(p).astype(np.int64); f=(p-i).astype(np.float32); w=f*f*f*(f*(f*6-15)+10); r=0
    for k in range(8):
        o=np.array([k&1,k>>1&1,k>>2]); g=GR[tuple(((i+o)&31)[...,j] for j in range(3))]
        r=r+(g*(f-o)).sum(-1)*np.prod(np.where(o,w,1-w),-1)
    return r*1.7
def fbm(p,o): 
    s=0;a=1.;t=0
    for k in range(o): s=s+a*noise(p*2.03**k+17.3*k);t+=a;a*=.5
    return s/t
def st(a,b,x): t=np.clip((x-a)/(b-a),0,1); return t*t*(3-2*t)
AX=np.array([.80,.66,1.0]); OFF=np.array([0,-.04,.06])
def height(d,fine):
    """How far the wall comes in, metres, and the parts the paint needs."""
    phi=np.arctan2(d[...,1],d[...,0]); rf=np.arccos(np.clip(d[...,2],-1,1)); rb=np.pi-rf
    warp=1.0*noise(d*1.5+3)+.22*noise(d*3.7+9)
    soft=lambda x:np.sqrt(np.cos(x)**2+.012)/1.006      # round ridges, narrow creases
    fold=soft((11*phi+4.2*warp)/2); cross=soft(np.pi*(1.9*d[...,2]+.8*noise(d*2.1+21)))
    calm=st(.18,.6,rf)*st(.22,.7,rb)
    h=(.120*fold**.8*(.70+.30*cross)+.030*cross)*calm
    for r,s,k in ((rf,1.,13),(rb,1.25,15)):      # the two closed mouths
        lip=np.exp(-((r-.25*s)/(.10*s))**2); pleat=soft((k*phi+1.2*warp)/2)
        h=h+(.11*lip+.055*pleat*np.exp(-(r/(.36*s))**2))*1. -.34*st(.17*s,.0,r)
    h=h+.022*noise(d*5+40)
    if fine: 
        b=np.abs(noise(d*17+5)); c=np.abs(noise(d*37+11)); g=noise(d*83)
        h=h+.010*(1-b)**2+.0042*(1-c)**2+.0011*g
    return h,fold,calm,rf,rb,warp
def surf(d,fine): h=height(d,fine)[0]; return d*AX*(1-h[...,None]/AX.mean())+OFF
FACES=[((0,0,1),(1,0,0)),((0,0,-1),(-1,0,0)),((1,0,0),(0,0,-1)),((-1,0,0),(0,0,1)),((0,1,0),(1,0,0)),((0,-1,0),(1,0,0))]
PAD=8/ (TS/3)
def dirs(face,u,v):
    """u, v 0..1 across a cube face; a little over is fine (texture border)."""
    c,a=(np.array(x,float) for x in FACES[face]); b=np.cross(c,a); s=np.tan((u-.5)*np.pi/2); t=np.tan((v-.5)*np.pi/2)
    d=c+s[...,None]*a+t[...,None]*b; return d/np.linalg.norm(d,axis=-1,keepdims=True)
def frame(face,u,v,fine,e=1e-3):
    pu=surf(dirs(face,u+e,v),fine)-surf(dirs(face,u-e,v),fine); pv=surf(dirs(face,u,v+e),fine)-surf(dirs(face,u,v-e),fine)
    n=np.cross(pu,pv); n/=np.linalg.norm(n,axis=-1,keepdims=True); d=dirs(face,u,v); n*=np.where((n*d).sum(-1,keepdims=True)>0,-1,1)   # inward
    t=np.cross(np.array([1e-4,2e-4,1.]),n); t/=np.linalg.norm(t,axis=-1,keepdims=True); return n,t,np.cross(n,t)   # round the long axis: no jump between cube faces
def cell(face): return face%3,face//3
def uvmap(face,u,v): cx,cy=cell(face); f=lambda x:PAD+x*(1-2*PAD); return np.stack([(cx+f(u))/3,(cy+f(v))/2],-1)
# --- model file -----------------------------------------------------------------------------------
def chunk(i,b): return struct.pack('<II',i,len(b))+b
def name(s): return struct.pack('<I',len(s))+s.encode()
def model(path,pos,nrm,tan,bit,uv,tri,w,bi,bpos,clip,fps,mat):
    n=len(pos); V=np.zeros((n,92),np.uint8)
    V[:,:56]=np.hstack([pos,nrm,tan,bit,uv]).astype('<f4').view(np.uint8).reshape(n,56); V[:,56:60]=255
    s=np.zeros((n,4),np.dtype([('w','<f4'),('b','<u4')])); s['w']=w; s['b']=bi; V[:,60:92]=s.view(np.uint8).reshape(n,32)
    nb=len(bpos); f=clip.shape[1]; rest=lambda p:np.r_[p,0,0,0,1,1,1,1,0,0,0,1,1].astype('<f4')
    bones=struct.pack('<I',nb)+b''.join(name('bone_%02d'%i)+struct.pack('<i',-1)+rest(p).tobytes() for i,p in enumerate(bpos))
    A=struct.pack('<I',1)+struct.pack('<IIfII',2,f,fps,0,nb)
    for i in range(nb): A+=struct.pack('<I',0)+np.array([rest(p) for p in clip[i]]).astype('<f4').tobytes()
    A+=struct.pack('<I',0)
    lo,hi=pos.min(0)-.1,pos.max(0)+.1; box=lambda c:np.r_[(lo+hi)/2-c,(hi-lo)/2].astype('<f4').tobytes()
    parts=[(1,struct.pack('<I',n)+V.tobytes()),(2,struct.pack('<I',tri.size)+tri.astype('<u4').tobytes()),
     (3,struct.pack('<5I',1,0,0,len(tri),nb)+np.arange(nb,dtype='<u4').tobytes()),(6,bones),(4,struct.pack('<I',1)+name(mat)),(7,A),
     (8,struct.pack('<4I',1,1,0,0)),(9,struct.pack('<I',1)+name('idle')+struct.pack('<If',0,(f-1)/fps)),
     (16,bytes.fromhex('01000000'+'00'*24+'0100000007000000'+b'default'.hex()+'00000000')),(17,box(0*lo)),(18,b''.join(box(p) for p in bpos))]
    os.makedirs(os.path.dirname(path),exist_ok=True); open(path,'wb').write(b'MDL\x07'+b''.join(chunk(*p) for p in parts)); print(path.split('/')[-1],n,'vertices',len(tri),'triangles')
def chamber(N=72):
    P=[];NN=[];T=[];Bt=[];U=[];I=[];D=[]
    g=np.linspace(0,1,N+1); u,v=np.meshgrid(g,g); k=0
    for f in range(6):
        d=dirs(f,u,v); n,t,b=frame(f,u,v,False); D.append(d.reshape(-1,3)); P.append(surf(d,False).reshape(-1,3)); NN.append(n.reshape(-1,3)); T.append(t.reshape(-1,3)); Bt.append(b.reshape(-1,3)); U.append(uvmap(f,u,v).reshape(-1,2))
        i=(np.arange(N)[:,None]*(N+1)+np.arange(N)).ravel()+k; q=np.stack([i,i+1,i+N+2,i+N+1],1); I.append(np.vstack([q[:,[0,1,2]],q[:,[0,2,3]]])); k+=(N+1)**2
    P,NN,T,Bt,U,I,D=map(np.vstack,(P,NN,T,Bt,U,I,D))
    c=np.cross(P[I[:,1]]-P[I[:,0]],P[I[:,2]]-P[I[:,0]]); flip=(c*D[I[:,0]]).sum(1)>0; I[flip]=I[flip][:,[0,2,1]]
    g=(1+5**.5)/2; ic=np.array([(0,s,t*g) for s in(1,-1) for t in(1,-1)]+[(s,t*g,0) for s in(1,-1) for t in(1,-1)]+[(t*g,0,s) for s in(1,-1) for t in(1,-1)],float); ic/=np.linalg.norm(ic,axis=1)[:,None]
    a=np.arccos(np.clip(D@ic.T,-1,1)); W=np.exp(-(a/.62)**2); o=np.argsort(-W,1)[:,:4]; w=np.take_along_axis(W,o,1); w-=w[:,3:]*.999; w/=w.sum(1)[:,None]
    bp=ic*AX*.9+OFF; f=65; t=np.arange(f)/(f-1)*2*np.pi; clip=np.zeros((12,f,3))
    for i,q in enumerate(ic):     # a squeeze runs from the gullet (-z) to the far end, over a slow breath
        s=.048*np.maximum(0,np.sin(t-2.1*q[2]))**2+.018*(1+np.sin(2*t+1.3*i))/2; clip[i]=-q*AX*s[:,None]+np.c_[0*t,.008*np.sin(t+i),0*t]
    # The bones rest at the origin and only ever move: the engine puts the wall wrong with offset ones.
    model(os.path.join(OUT,DIR,'gut_wall.model'),P,NN,T,Bt,U,I,w,o,bp*0,clip,15.,DIR+'gut_wall.material')
def pool(N=40):
    g=np.linspace(-1.05,1.05,N+1); x,z=np.meshgrid(g,g); P=np.stack([x,0*x,z],-1).reshape(-1,3); n=len(P)
    i=(np.arange(N)[:,None]*(N+1)+np.arange(N)).ravel(); q=np.stack([i,i+1,i+N+2,i+N+1],1); I=np.vstack([q[:,[0,2,1]],q[:,[0,3,2]]])
    c=np.cross(P[I[0,1]]-P[I[0,0]],P[I[0,2]]-P[I[0,0]]); I=I if c[1]>0 else I[:,[0,2,1]]; one=lambda a:np.tile(np.array(a,float),(n,1))
    f=33; clip=np.zeros((1,f,3)); clip[0,:,1]=.006*np.sin(np.arange(f)/(f-1)*2*np.pi)
    model(os.path.join(OUT,DIR,'gut_acid.model'),P,one([0,1,0]),one([1,0,0]),one([0,0,1]),P[:,[0,2]]*.5+.5,I,one([1,0,0,0]),np.zeros((n,4),int),np.zeros((1,3)),clip,15.,DIR+'gut_acid.material')
# --- paint ----------------------------------------------------------------------------------------
def mix(a,b,t): return a+(b-a)*t[...,None]
def bake():
    cw,ch=TS//3,TS//2; A=np.zeros((TS,TS,3),np.float32); Nm=A.copy(); S=np.zeros((TS,TS,4),np.float32); M=A.copy(); Nm[...]=(.5,.5,1)
    for f in range(6):
        cx,cy=cell(f); x0=round(cx*TS/3); x1=round((cx+1)*TS/3); y0=cy*ch; y1=y0+ch
        U,Vv=np.meshgrid((np.arange(x0,x1)+.5)/TS*3-cx,(np.arange(y0,y1)+.5)/TS*2-cy); u=(U-PAD)/(1-2*PAD); v=(Vv-PAD)/(1-2*PAD)
        d=dirs(f,u,v); h,fold,calm,rf,rb,warp=height(d,True); n0,t0,b0=frame(f,u,v,False); n1,_,_=frame(f,u,v,True,6e-4)
        ts=np.stack([(n1*t0).sum(-1),(n1*b0).sum(-1),(n1*n0).sum(-1)],-1); ts[...,:2]*=1.25; ts/=np.linalg.norm(ts,axis=-1,keepdims=True)
        crease=st(.0,.62,fold); crease=1-(1-crease)*calm
        c=mix(np.array([.17,.018,.022]),np.array([.60,.135,.125]),crease); c=mix(c,np.array([.83,.40,.34]),st(.72,1.,fold)*calm*.62)
        mot=fbm(d*3.3+50,4); c=mix(c,np.array([.46,.07,.12]),st(.05,.5,mot)*.55); c=mix(c,np.array([.80,.47,.30]),st(.12,.5,-mot)*.35)
        q=d+.10*np.stack([noise(d*5+60),noise(d*5+70),noise(d*5+80)],-1)
        vein=np.maximum(st(.055,.0,np.abs(noise(q*4.3+31))),.75*st(.06,.0,np.abs(noise(q*9.1+13)))); vein*=st(-.35,.15,noise(d*2.7+90))
        c=mix(c,np.array([.24,.02,.085]),vein*.72)
        mouth=np.maximum(st(.26,.05,rf),st(.33,.06,rb)); c=mix(c,np.array([.05,.004,.006]),mouth)
        ring=np.exp(-((rf-.27)/.10)**2)+np.exp(-((rb-.33)/.12)**2); c=mix(c,np.array([.74,.22,.24]),np.clip(ring,0,1)*.5)
        muc=st(.10,.55,fbm(d*6.5+120,3)); c=mix(c,np.array([.78,.66,.36]),muc*.30*(1-mouth))
        fine=np.abs(noise(d*37+11)); c=c*(.78+.30*(1-fine)[...,None])*(.80+.2*noise(d*83)[...,None]*.5+.1)
        sl=(slice(y0,y1),slice(x0,x1)); A[sl]=np.clip(c,0,1); Nm[sl]=ts*.5+.5
        wet=.34+.30*muc+.16*crease; S[sl]=np.stack([wet*1.,wet*.93,wet*.86,np.clip(.62+.30*muc+.08*crease,0,1)],-1)*(1-.7*mouth[...,None]); 
        M[sl]=np.stack([crease,vein,np.clip(st(.25,1.,fold)*calm*(.55+.6*noise(d*4+7))+.25*np.clip(ring,0,1),0,1)],-1)
    for nm,im in (('gut_color',A),('gut_normal',Nm),('gut_mask',M),('gut_spec',S)):
        write(Image.fromarray(np.round(np.clip(im,0,1)*255).astype(np.uint8)),os.path.join(OUT,DIR,nm+'.dds'),im.shape[2]==4)
    os.makedirs(os.path.join(HERE,'../devour_build'),exist_ok=True)
    Image.fromarray((np.clip(A,0,1)*255).astype(np.uint8)).resize((1024,1024)).save(os.path.join(HERE,'../devour_build/albedo.jpg'))
if __name__=='__main__': chamber(); pool(); bake()
