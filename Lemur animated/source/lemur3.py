"""Leemuns lemur v3: calm silly face, smoother skin, three-finger hands, thicker arms, combed fur texture. No legs.
Vertex COLOR.a says what a face is: 0 fur (player colour 1), 1/3 dark markings (player colour 2), 2/3 white fur (fixed), 1 plain (eyes, tongue...)."""
import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from shapes import *; import json, struct
from skimage import measure
OUT=sys.argv[1] if len(sys.argv)>1 else '.'
rng=np.random.default_rng(11)
HS=1.34; HC2=V(0,-0.075,0.905)
toH=lambda P:(P-HC2)/HS+HC
fromH=lambda P:(np.asarray(P)-HC)*HS+HC2
SH=(0.138,0.012,0.645); EL=(0.335,0.085,0.400); WR=(0.340,-0.060,0.118)
EYE=V(0.0500,-0.1130,1.0660); EYER=0.0385; EARC=V(0.088,0.004,1.108)
def rotmat():
    f=np.array([.16,-.95,-.27]);f/=np.linalg.norm(f); p=np.array([0,0,-1.]);p-=f*(p@f);p/=np.linalg.norm(p); t=np.cross(p,f)
    src=np.array([[-1,0,0],[0,-1,0],[0,0,-1.]]).T; dst=np.array([p,t,f]).T
    return (dst@src.T).astype(np.float32)
HR=rotmat(); assert abs(np.linalg.det(HR)-1)<1e-4

def hand(P):                                    # two chunky fingers and a thumb
    Q=(P-V(*WR))@HR; s=1.45; Q=Q/s
    d=smin(cap(Q,(0,0,.014),(0.004,-0.002,-0.036),0.0225,0.026),ell(Q,(0.004,-0.002,-0.047),(0.0195,0.036,0.033)),0.014)
    for dy,l,sp in((-0.0185,0.066,-0.016),(0.0185,0.064,0.018)):
        a=V(0.004,dy,-0.062); m=a+V(0.007,sp*.6,-l*.50); t=m+V(-0.010,sp*.4,-l*.42)
        f=smin(cap(Q,a,m,.0165,.0150),cap(Q,m,t,.0150,.0145),.006); f=smin(f,ell(Q,t,(.0165,.0180,.0180)),.006); d=smin(d,f,.010)
    a=V(0,-0.026,-0.030); m=a+V(-0.004,-0.030,-0.014); t=m+V(-0.005,-0.016,-0.019)
    f=smin(cap(Q,a,m,.0165,.0145),cap(Q,m,t,.0145,.0140),.006); f=smin(f,ell(Q,t,(.0158,.0172,.0175)),.006)
    return s*smin(d,f,.012)
def mix(a,b,t): return V(*a)*(1-t)+V(*b)*t
def aim(a,b):
    z=V(*b)-V(*a); z/=np.linalg.norm(z); x=np.cross(V(0,1,0),z); x/=np.linalg.norm(x); return np.stack([x,np.cross(z,x),z],1)

def lock(P,a,d,L,r):                            # a soft lock of fur: a tapering cone
    d=np.array(d,float); d/=np.linalg.norm(d); return cap(P,a,V(*a)+V(*(d*L)),r,r*.16)
HAIR=[((0.000,-0.050,1.124),(0,-.45,1),.070,.021),((0.020,-0.034,1.122),(.62,-.18,1),.056,.019),((0.000,-0.012,1.126),(0,.45,1),.062,.021),((0.022,0.004,1.120),(.70,.55,1),.048,.018)]
CHEEK=[((0.086,-0.052,1.030),(.90,.30,-.30),.046,.027),((0.080,-0.058,1.006),(.80,.25,-.75),.050,.027),((0.062,-0.066,0.986),(.50,.15,-1),.044,.025)]
def locks(P,Ls,k=.010):
    d=None
    for a in Ls: q=lock(P,*a); d=q if d is None else smin(d,q,k)
    return d
def headsdf(P):
    d=ell(P,HC+V(0,.010,.010),(.106,.100,.094))
    d=smin(d,ell(P,HC+V(.050,-.040,-.030),(.052,.052,.044)),.035)                 # full cheeks
    d=smin(d,cap(P,HC+V(0,-.060,-.026),HC+V(0,-.142,-.038),.052,.034),.038)       # short rounded snout
    d=smin(d,ell(P,HC+V(.019,-.140,-.047),(.026,.032,.022)),.016)                 # smile pads
    d=smin(d,ell(P,HC+V(0,-.118,-.066),(.030,.040,.020)),.014)                    # chin
    d=smin(d,ell(P,EYE+V(0,.014,.004),(.046,.036,.045)),.022)                     # soft brows
    d=smin(d,ell(P,HC+V(0,-.172,-.024),(.0205,.0155,.0145)),.004)                 # button nose
    d=smin(d,locks(P,CHEEK),.016)
    return smin(d,locks(P,HAIR,.004),.007)
def ear(P):
    R=roty(48); o=ell(P,EARC+V(.018,0,.020),(.041,.020,.052),R); o=smin(o,lock(P,EARC+V(.040,.002,.046),(.9,.1,.75),.038,.018),.014); o=smin(o,lock(P,EARC+V(.030,.002,.056),(.35,.1,1),.030,.015),.012)
    return -smin(-o,ell(P,EARC+V(.021,-.019,.022),(.026,.014,.036),R),.006)
def headall(P): return smin(headsdf(P),ear(P),.014)
ELB=[(tuple(mix(EL,WR,-.02)+V(.004,.022,0)),(.10,.60,-.85),.075,.034),(tuple(mix(EL,WR,.22)+V(.004,.024,0)),(.10,.50,-.95),.070,.032)]
CHEST=[((.0,-.085,.755),(0,-.55,-1),.070,.034),((.036,-.075,.735),(.25,-.50,-1),.070,.032),((.018,-.105,.685),(.10,-.50,-1),.070,.034)]
def body(P):
    d=ell(P,(0,.014,.605),(.182,.156,.138))                                        # broad round chest
    d=smin(d,ell(P,(0,.036,.435),(.134,.128,.146)),.10)                            # tapers to a rounded bottom
    d=smin(d,cap(P,(0,.005,.70),(0,-.040,.83),.076,.072),.05)
    d=smin(d,cap(P,(0,.12,.430),(0,.225,.392),.060,.046),.04)                      # tail root
    arm=smin(cap(P,SH,EL,.070,.060),cap(P,EL,WR,.060,.036),.03)
    arm=smin(arm,ell(P,mix(EL,WR,.34),(.062,.066,.120),aim(EL,WR)),.03)
    arm=smin(arm,locks(P,ELB,.014),.018)
    d=smin(d,arm,.040); return smin(d,locks(P,CHEST,.012),.014)
def full(P):
    d=smin(body(P),HS*headall(toH(P)),0.028); return smin(d,hand(P),0.012)
def sdf(P,chunk=400000):
    S=np.asarray(P,np.float32).reshape(-1,3).copy(); S[:,0]=np.abs(S[:,0]); o=np.empty(len(S),np.float32)
    for i in range(0,len(S),chunk): o[i:i+chunk]=full(S[i:i+chunk])
    return o.reshape(np.shape(P)[:-1])
def grad(p,e=1e-3):
    g=np.stack([sdf(p+np.eye(3)[i]*e)-sdf(p-np.eye(3)[i]*e) for i in range(3)],-1); return g/(np.linalg.norm(g,axis=1,keepdims=True)+1e-9)
def march(h=0.0036):
    from scipy.ndimage import binary_dilation
    xs=np.arange(-h*2,0.52,h);ys=np.arange(-0.42,0.30,h);zs=np.arange(-0.08,1.24,h); c=4
    D=sdf(np.stack(np.meshgrid(xs[::c],ys[::c],zs[::c],indexing='ij'),-1)); cut=lambda a:np.kron(a,np.ones((c,c,c),a.dtype))[:len(xs),:len(ys),:len(zs)]
    near=cut(binary_dilation(np.abs(D)<h*c*2.2)); big=cut(D); i=np.argwhere(near)
    big[near]=sdf(np.stack([xs[i[:,0]],ys[i[:,1]],zs[i[:,2]]],-1)); v,f,_,_=measure.marching_cubes(big,0,spacing=(h,)*3); return v+np.array([xs[0],ys[0],zs[0]]),f[:,::-1]
def border(f):
    e=np.sort(np.concatenate([f[:,[0,1]],f[:,[1,2]],f[:,[2,0]]]),1); u,c=np.unique(e,axis=0,return_counts=True); return np.unique(u[c==1])

def fld(P):
    B=np.asarray(P,np.float32).copy(); B[:,0]=np.abs(B[:,0]); A=toH(B); Q=(B-V(*WR))@HR
    return dict(belly=np.minimum(smin(ell(B,(0,-0.15,0.590),(0.112,0.14,0.120)),smin(ell(B,(0,-0.12,0.435),(0.074,0.12,0.125)),ell(B,(0,-0.115,0.72),(0.074,0.10,0.130)),0.05),0.06),locks(B,CHEST)-.006),
        white=np.minimum(smin(ell(A,HC+V(0,-.120,-.020),(.112,.115,.092)),ell(A,HC+V(0,-.110,.055),(.030,.060,.040)),.03),locks(A,CHEEK)-.005),
        earw=ear(A)-.006, crown=np.minimum(ell(A,HC+V(0,-.006,.105),(.056,.074,.040)),locks(A,HAIR)-.005),
        patch=ell(A,EYE+V(.003,-.006,.000),(.047,.070,.050),roty(-28)),
        muzz=smin(ell(A,HC+V(0,-.178,-.024),(.0245,.026,.0185)),ell(A,HC+V(0,-.150,-.004),(.014,.034,.016)),.010), hnd=Q[:,2]-.024)
ORDER=[('belly',LIGHT),('white',LIGHT),('earw',LIGHT),('crown',STRIPE),('patch',STRIPE),('muzz',SKIN),('hnd',SKIN)]
HEAD={'white','earw','crown','patch','muzz'}
def body_mesh(target,wt=(30,9,24,16)):
    import pymeshlab as ml
    v,f=march(); f=f[v[f][:,:,0].mean(1)>0]; u=np.unique(f); m=-np.ones(len(v),int); m[u]=range(len(u)); v=v[u];f=m[f]; bd=border(f); assert np.abs(v[bd,0]).max()<.01,'shape cut off by grid'; v[bd,0]=0
    H=toH(v.astype(np.float32)); w=np.ones(len(v)); w[(v[:,2]<WR[2]+.05)&(v[:,0]>.2)]=wt[0]; hd=(H[:,2]>.95); w[hd]=wt[1]; w[hd&(ear(H)<.004)]=wt[2]; w[hd&(H[:,1]<-.10)]=wt[3]; w[hd&(H[:,2]>1.128)]=wt[2]
    ms=ml.MeshSet(verbose=False); ms.add_mesh(ml.Mesh(v,f,v_scalar_array=w))
    ms.meshing_decimation_quadric_edge_collapse(targetfacenum=target//2,qualityweight=True,preserveboundary=True,boundaryweight=2.,preservenormal=True,optimalplacement=True,qualitythr=.7,planarquadric=True,planarweight=.004)
    v=ms.current_mesh().vertex_matrix().copy(); f=ms.current_mesh().face_matrix().copy(); bd=border(f); v[bd,0]=0
    n=len(v); mir=np.arange(n)+n; mir[bd]=bd; v=np.concatenate([v,v*[-1,1,1]]); f=np.concatenate([f,mir[f][:,::-1]])
    nb=np.concatenate([f[:,[0,1]],f[:,[1,2]],f[:,[2,0]]]); nb=np.concatenate([nb,nb[:,::-1]])
    for it in range(4):                          # even the triangles out, staying on the true surface
        av=np.zeros_like(v); np.add.at(av,nb[:,0],v[nb[:,1]]); av/=np.bincount(nb[:,0],minlength=len(v))[:,None]; g=grad(v); d=av-v; d-=g*(d*g).sum(1)[:,None]
        d[:,0]*=(np.abs(v[:,0])>1e-9); v=v+.35*d; g=grad(v); v=v-g*np.clip(sdf(v),-.004,.004)[:,None]
    for k,_ in ORDER: v,f=split_iso(v,f,k,fld)
    a=np.linalg.norm(np.cross(v[f[:,1]]-v[f[:,0]],v[f[:,2]]-v[f[:,0]]),axis=1); f=f[a>1e-9]
    c=v[f].mean(1); F=fld(c); reg=np.full(len(f),FUR); H=toH(c.astype(np.float32)); Ha=H.copy(); Ha[:,0]=np.abs(Ha[:,0]); isH=headall(Ha)<.014
    for k,r in ORDER:
        s=F[k]<0
        if k in HEAD: s&=isH
        else: s&=~(isH&(H[:,2]>.945)) if k=='belly' else (np.abs(c[:,0])>.2)
        reg[s]=r
    q=v[f]; nn=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]); fl=(nn*grad(c)).sum(1)<0; print('flipped',fl.mean()); f[fl]=f[fl][:,::-1]
    return v,f,reg
def ao(p,n):
    o=np.zeros(len(p));w=0
    for d,k in((.02,1.),(.05,.8),(.11,.6)): o+=k*np.clip(sdf(p+n*d)/d,0,1); w+=k
    return .62+.38*(o/w)
def hsurf(p):
    def fn(q): q=np.asarray(q,np.float32).copy(); q[:,0]=np.abs(q[:,0]); return headall(q)
    return surf(p,fn)

def ball(P,c,r,gaze,pupil,iris,seg=20):
    """glossy lemur eye: big pupil, orange iris, dark rim"""
    x,y,d=frame(gaze); angs=[0,pupil*.6,pupil,(pupil+iris)/2,iris,iris+9,95,135,180]; reg=[PUPIL,PUPIL,IRIS,IRIS,PUPIL,PUPIL,PUPIL,PUPIL]; v=[];f=[];rr=[]
    for a in angs:
        a=math.radians(a)
        for k in range(seg): t=2*math.pi*k/seg; v.append(c+r*(math.cos(a)*d+math.sin(a)*(math.cos(t)*x+math.sin(t)*y)))
    for i in range(len(angs)-1):
        for k in range(seg):
            a,b=i*seg+k,i*seg+(k+1)%seg; q=(a,a+seg,b+seg,b)
            if i==0:q=(a,a+seg,b+seg)
            if i==len(angs)-2:q=(a,a+seg,b)
            f.append(q); rr.append(reg[i])
    P.add(v,f,rr)
    for (gx0,gz0,s) in((-.30,.34,.19),(.26,-.26,.09)):                             # same sparkle in both eyes
        g=np.array([gx0,-.88,gz0]); g/=np.linalg.norm(g); gx,gy,gd=frame(g); R=r*1.012
        P.add([c+R*gd]+[c+R*(gd*math.cos(s)+math.sin(s)*(math.cos(t)*gx+math.sin(t)*gy)) for t in np.linspace(0,2*math.pi,11)[:-1]],[(0,1+i,1+(i+1)%10) for i in range(10)],EYEW)
def tube(P,pts,rad,region,n=6):
    k=len(pts); v=[];f=[]
    for i in range(k):
        p,nn=pts[i]; t=pts[min(i+1,k-1)][0]-pts[max(i-1,0)][0]; t/=np.linalg.norm(t); s=np.cross(nn,t); s/=np.linalg.norm(s)
        for j in range(n): a=2*math.pi*j/n; v.append(p+rad[i]*(math.cos(a)*s+math.sin(a)*nn*.75))
    for i in range(k-1):
        for j in range(n): a,b=i*n+j,i*n+(j+1)%n; f.append((a,a+n,b+n,b)[::-1])
    P.add(v,f+[tuple(range(n)),tuple(range((k-1)*n,k*n))[::-1]],region)
def smile(s): return HC+V(.060*s,-.185+.080*abs(s)**1.7,-.0615-.004*(1-abs(s))+.026*abs(s)**2.6)
def head_parts():
    P=Parts()
    for sx in(1,-1):
        c=(EYE+V(0,-.006,.002))*[sx,1,1]; ball(P,c,EYER,(sx*.10,-1,.02),30,60)
        lid(P,c,EYER,(sx*.16,-1,0),55,-sx*8,STRIPE,seg=14,rows=4,thick=.0045)
    SM=[hsurf(smile(s)) for s in np.linspace(-1,1,21)]
    tube(P,[(p+n*.0004,n) for p,n in SM],[.0016+.0018*math.cos(s*1.35)**.5 for s in np.linspace(-1,1,21)],MOUTH)
    tube(P,[(lambda q:(q[0]+q[1]*.0002,q[1]))(hsurf(HC+V(0,-.19,z))) for z in np.linspace(-.040,-.064,5)],[.0018]*5,MOUTH)
    # tongue tip poking out of the smile
    b,n=hsurf(smile(.16)); dn=np.array([.05,-.42,-1.]); dn/=np.linalg.norm(dn); sd=np.array([1.,.1,0]); sd-=dn*(sd@dn); sd/=np.linalg.norm(sd); up=np.cross(dn,sd); up=up if up[1]<0 else -up
    L=[(-.006,.0110),(.006,.0125),(.014,.0122),(.021,.0095),(.0255,.0045)]; v=[];f=[]
    for l,w in L:
        for a,h in((-1,0),(-.55,.0042),(0,.0030),(.55,.0042),(1,0),(0,-.0040)): v.append(b+n*.0005+dn*l+sd*w*a+up*h)
    for i in range(len(L)-1):
        for k in range(6): a,bb=i*6+k,i*6+(k+1)%6; f.append((a,bb,bb+6,a+6))
    P.add(v,f+[tuple(range(5,-1,-1)),tuple(range((len(L)-1)*6,len(L)*6))],TONGUE)
    P.v=[fromH(v) for v in P.v]; return P
TAIL=[(0,.215,.392),(.02,.31,.345),(.07,.43,.36),(.13,.50,.50),(.18,.49,.69),(.215,.42,.87),(.235,.42,1.05),(.255,.51,1.18),(.275,.63,1.16),(.28,.665,1.05)]
def tail(P,bands=11,N=8,rows=2):
    M=bands*rows; p,t,Ln=bez(TAIL,M*4+1); t/=np.linalg.norm(t,axis=1,keepdims=True); x=np.cross(t[0],(1,0,0));x/=np.linalg.norm(x);X=[]
    for i in range(len(t)): x=x-t[i]*(x@t[i]);x/=np.linalg.norm(x);X.append(x)
    X=np.array(X);Y=np.cross(t,X); prof=lambda s:np.interp(s,[0,.06,.2,.45,.75,.92,1],[.046,.056,.072,.088,.098,.088,.058]); ds=Ln/M
    ring=lambda i,r,a:p[i]+r*(math.cos(a)*X[i]+math.sin(a)*Y[i])
    for j in range(M):
        band=j//rows; reg=STRIPE if band%2 or band==bands-1 else LIGHT
        if band==0: reg=FUR
        i0=j*4;i1=i0+4;r0=prof(j/M)*.80;r1=prof((j+1)/M);tt=t[i1];ph=(j%2)*math.pi/N;last=j>=M-2;vv=[];ff=[]
        for k in range(2*N): vv.append(ring(i0,r0,ph+math.pi*k/N))
        for k in range(2*N): vv.append(ring(i1,r1*(1.12 if k%2 else .88),ph+math.pi*k/N)-tt*ds*.12)
        for k in range(N):
            a=ph+math.pi*(2*k+1)/N+rng.uniform(-.08,.08); vv.append(ring(i1,r1*rng.uniform(1.18,1.36)*(.72 if last else 1),a)+tt*ds*rng.uniform(.70,1.10)*(1.25 if last else 1))
        for k in range(2*N): b=(k+1)%(2*N); ff.append((k,b,2*N+b,2*N+k))
        for k in range(N): l,m,r=2*N+2*k,2*N+2*k+1,2*N+(2*k+2)%(2*N);q=4*N+k; ff+=[(l,m,q),(m,r,q),(r,l,q)]
        P.add(vv,ff,reg); P.uv.append(('tail',j,len(ff))); P.s+= [.62]*(2*N)+[.98]*(2*N)+[1.10]*N
    for k in range(7):
        a=2*math.pi*k/6; o=math.cos(a)*X[-1]+math.sin(a)*Y[-1]; c=k<6; n0=P.n
        tuft(P,p[-1]-t[-1]*.02+o*.026*c,t[-1]+o*.35*c,o if c else X[-1],(.10 if c else .135)*rng.uniform(.9,1.15),.052,STRIPE,.05)
    P.s+=[1.]*(P.n-len(P.s))

# ---------- fur direction: every face knows which way its fur is combed ----------
TILE=.20
def cyl(T,c,a,b,k,v0):
    """wrap the texture around the line a->b, k repeats around, fur running along it"""
    a,b=V(*a).astype(float),V(*b).astype(float); L=np.linalg.norm(b-a); z=(b-a)/L; x=np.cross([0,1,0],z); x/=np.linalg.norm(x); y=np.cross(z,x)
    ang=lambda q:np.arctan2((q-a)@y,(q-a)@x); A=ang(T); Ac=ang(c)[:,None]; A=Ac+(A-Ac+np.pi)%(2*np.pi)-np.pi
    return np.stack([A*k/(2*np.pi),(v0+(T-a)@z)/TILE],-1)
def skin_uv(T,reg):
    c=T.mean(1); n=np.cross(T[:,1]-T[:,0],T[:,2]-T[:,0]); n/=np.linalg.norm(n,axis=1,keepdims=True)+1e-12; sx=np.where(c[:,0]<0,-1.,1.); M=T*np.stack([sx,sx*0+1,sx*0+1],-1)[:,None,:]; Mc=M.mean(1)
    ax=np.stack([0*T[...,2],np.interp(T[...,2],[.4,.62,.75,.9,1.1],[.036,.014,-.01,-.07,-.075])],-1); rel=T[...,:2]-ax; A=np.arctan2(rel[...,0],-rel[...,1]); Ac=np.arctan2(rel.mean(1)[:,0],-rel.mean(1)[:,1])[:,None]; A=Ac+(A-Ac+np.pi)%(2*np.pi)-np.pi
    flat=np.abs(n[:,2])>.80; uv=np.stack([A*4/(2*np.pi),np.where(flat[:,None],np.linalg.norm(rel,axis=-1),-T[...,2])/TILE],-1)
    P=Mc.astype(np.float32); dU=cap(P,SH,EL,.07,.06); dF=cap(P,EL,WR,.06,.036); arm=(np.minimum(dU,dF)<.02)&(Mc[:,0]>.165)
    LU=np.linalg.norm(V(*EL)-V(*SH)); up=arm&(dU<=dF); lo=arm&~up; uv[up]=cyl(M[up],Mc[up],SH,EL,2,0); uv[lo]=cyl(M[lo],Mc[lo],EL,WR,2,LU)
    uv[reg==SKIN]=.004; return uv
def tail_uv(T,j):
    p,t,Ln=bez(TAIL,45); 
    d=t[2*j+1]/np.linalg.norm(t[2*j+1]) if 2*j+1<len(t) else t[-1]/np.linalg.norm(t[-1]); n=np.cross(T[:,1]-T[:,0],T[:,2]-T[:,0]); n/=np.linalg.norm(n,axis=1,keepdims=True)+1e-12; s=np.cross(n,d); s/=np.linalg.norm(s,axis=1,keepdims=True)+1e-9
    return np.stack([np.einsum('fkc,fc->fk',T,s),T@d],-1)/TILE
srgb=lambda h:np.array([int(h[i:i+2],16)/255 for i in(0,2,4)])
FIX={LIGHT:'f1ebe0',IRIS:'f08a12',PUPIL:'0c0a0c',EYEW:'fffdf5',TONGUE:'ea6f82',TOOTH:'fff6dc',MOUTH:'3a1a22'}
def tris(v,f,reg,s,nor=None,soft=.6):
    """soft: 0 = hard flat faces, 1 = fully smooth"""
    F=[];R=[]
    for q,r in zip(f,reg):
        for i in range(1,len(q)-1): F.append((q[0],q[i],q[i+1]));R.append(r)
    F=np.array(F);R=np.array(R);T=np.asarray(v,float)[F]; fn=np.cross(T[:,1]-T[:,0],T[:,2]-T[:,0]); k=np.linalg.norm(fn,axis=1)>1e-10; F,R,T,fn=F[k],R[k],T[k],fn[k]
    if nor is None:
        nor=np.zeros((len(v),3)); [np.add.at(nor,F[:,i],fn) for i in range(3)]; nor/=np.linalg.norm(nor,axis=1,keepdims=True)+1e-12
    fn/=np.linalg.norm(fn,axis=1,keepdims=True); N=soft*nor[F]+(1-soft)*fn[:,None]; N/=np.linalg.norm(N,axis=2,keepdims=True); return T,R,np.asarray(s,float)[F],N
def glb(path,T,R,S,N,uv):
    T=T-[0,0,T[:,:,2].min()]; jit=np.random.default_rng(3).uniform(.965,1.025,len(T)); jit[np.isin(R,[IRIS,PUPIL,EYEW,TOOTH])]=1; S=np.clip(S*jit[:,None],0,1.25)/1.25   # shade stored /1.25
    a=np.select([R==FUR,np.isin(R,[STRIPE,SKIN]),R==LIGHT],[0,1/3,2/3],1.); base=np.array([[1,1,1.] if r in(FUR,STRIPE,SKIN) else srgb(FIX[r]) for r in R])
    C=np.concatenate([base[:,None,:]*S[:,:,None],np.repeat(a[:,None,None],3,1)],2)
    y=lambda q:np.stack([q[...,0],q[...,2],-q[...,1]],-1); pos=y(T).reshape(-1,3).astype('<f4'); nor=y(N).reshape(-1,3).astype('<f4'); col=np.round(C.reshape(-1,4)*255).astype('u1'); uv=uv.reshape(-1,2).astype('<f4')
    bufs=[pos.tobytes(),nor.tobytes(),uv.tobytes(),col.tobytes()]; off=np.r_[0,np.cumsum([len(b) for b in bufs])]; N=len(pos)
    J=dict(asset=dict(version='2.0',generator='Leemuns lemur3.py'),scene=0,scenes=[dict(nodes=[0])],nodes=[dict(name='Lemur',mesh=0)],meshes=[dict(name='Lemur',primitives=[dict(attributes=dict(POSITION=0,NORMAL=1,TEXCOORD_0=2,COLOR_0=3),material=0)])],materials=[dict(name='Lemur',pbrMetallicRoughness=dict(metallicFactor=0,roughnessFactor=.9))],
      accessors=[dict(bufferView=0,componentType=5126,count=N,type='VEC3',min=pos.min(0).tolist(),max=pos.max(0).tolist()),dict(bufferView=1,componentType=5126,count=N,type='VEC3'),dict(bufferView=2,componentType=5126,count=N,type='VEC2'),dict(bufferView=3,componentType=5121,normalized=True,count=N,type='VEC4')],
      bufferViews=[dict(buffer=0,byteOffset=int(off[i]),byteLength=len(bufs[i]),target=34962) for i in range(4)],buffers=[dict(byteLength=int(off[-1]))])
    j=json.dumps(J).encode(); j+=b' '*(-len(j)%4); b=b''.join(bufs)
    open(path,'wb').write(struct.pack('<III',0x46546C67,2,28+len(j)+len(b))+struct.pack('<II',len(j),0x4E4F534A)+j+struct.pack('<II',len(b),0x004E4942)+b); print('triangles',len(T),'size m',(pos.max(0)-pos.min(0)).round(3),'lowest',pos[:,1].min().round(3))

def fur_png(path,n=512,ss=2):
    """combed fur: thousands of short tapered strokes, soft and tileable; middle grey = no change"""
    from PIL import Image,ImageDraw; from scipy.ndimage import gaussian_filter as G
    r=np.random.default_rng(5); W=n*ss; acc=Image.new('L',(W,W),128); d=ImageDraw.Draw(acc)
    for i in range(5200):
        x,y=r.uniform(0,W,2); L=r.uniform(34,76)*ss; w=r.uniform(1.6,3.6)*ss; a=r.normal(0,.13); bend=r.normal(0,.10); c=int(np.clip(128+r.normal(0,30),50,206)); pts=[]
        for t in np.linspace(0,1,6): h=a+bend*t; pts.append((x+math.sin(h)*L*t,y+math.cos(h)*L*t,w*(1-t)**.7*(.55+.45*min(1,t*5))))
        poly=[(p[0]-p[2]/2,p[1]) for p in pts]+[(p[0]+p[2]/2,p[1]) for p in pts[::-1]]
        for ox in(-W,0,W):
            for oy in(-W,0,W):
                if -90*ss<x+ox<W+90*ss and -90*ss<y+oy<W+90*ss: d.polygon([(px+ox,py+oy) for px,py in poly],fill=c)
    q=np.asarray(acc.resize((n,n),Image.LANCZOS),float); q=G(q,.6,mode='wrap'); big=G(r.normal(size=(n,n)),(46,26),mode='wrap'); q=128+(q-q.mean())*.9+big/big.std()*7; q[:6,:6]=128
    Image.fromarray(np.clip(q,0,255).astype('u1')).save(path)
if __name__=='__main__':
    v,f,reg=body_mesh(5600); g=grad(v); s=ao(v.astype(np.float32),g); A=tris(v,f,reg,s,g,.62); B=[(*A,skin_uv(A[0],A[1]))]; print('skin',len(f))
    H=head_parts(); w=np.concatenate(H.v); A=tris(w,H.f,H.r,np.ones(len(w)),None,.92); B.append((*A,np.full((len(A[0]),3,2),.004)))
    P=Parts();P.s=[];P.uv=[]; tail(P); w=np.concatenate(P.v); A=tris(w,P.f,P.r,P.s,None,.35); uv=np.empty((len(A[0]),3,2)); c=A[0].mean(1); p,t,_=bez(TAIL,45); j=np.argmin(((c[:,None]-p[None,1::2])**2).sum(-1),1)
    for k in np.unique(j): uv[j==k]=tail_uv(A[0][j==k],k)
    B.append((*A,uv)); print('parts',[len(b[0]) for b in B]); glb(OUT+'/lemur_v3.glb',*[np.concatenate(x) for x in zip(*B)]); fur_png(OUT+'/fur.png')
