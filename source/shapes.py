"""Shape helpers for the Leemuns lemur (signed-distance shapes, colour-line cutting, small parts)."""
import numpy as np, math
V=lambda *a:np.array(a,dtype=np.float32)
FUR,LIGHT,STRIPE,SKIN,IRIS,PUPIL,EYEW,TONGUE,TOOTH,MOUTH=range(10)
HC=V(0,-0.045,1.045); EYE=V(0.056,-0.125,1.075); EYER=0.047; EARC=V(0.093,0.004,1.112)
def smin(a,b,k):
    h=np.clip(0.5+0.5*(b-a)/k,0,1); return b*(1-h)+a*h-k*h*(1-h)
def ell(P,c,r,rot=None):
    q=P-V(*c)
    if rot is not None: q=q@rot
    r=V(*r); k0=np.linalg.norm(q/r,axis=-1); k1=np.linalg.norm(q/(r*r),axis=-1)
    return k0*(k0-1)/np.maximum(k1,1e-6)
def cap(P,a,b,ra,rb):
    a=V(*a);b=V(*b);pa=P-a;ba=b-a
    h=np.clip((pa@ba)/(ba@ba),0,1)
    return np.linalg.norm(pa-h[...,None]*ba,axis=-1)-(ra+(rb-ra)*h)
def rotx(d):
    c,s=math.cos(math.radians(d)),math.sin(math.radians(d)); return np.array([[1,0,0],[0,c,-s],[0,s,c]],np.float32)
def roty(d):
    c,s=math.cos(math.radians(d)),math.sin(math.radians(d)); return np.array([[c,0,s],[0,1,0],[-s,0,c]],np.float32)
def headsdf(P):
    d=ell(P,HC+V(0,0.01,0.012),(0.104,0.100,0.094))
    d=smin(d,ell(P,HC+V(0.045,-0.035,-0.035),(0.055,0.055,0.045)),0.03)       # cheeks
    d=smin(d,cap(P,HC+V(0,-0.06,-0.022),HC+V(0,-0.182,-0.044),0.052,0.0215),0.035) # snout
    d=smin(d,ell(P,HC+V(0.020,-0.150,-0.048),(0.021,0.032,0.019)),0.015)        # lip pads
    jaw=cap(P,HC+V(0,-0.03,-0.062),HC+V(0,-0.132,-0.098),0.034,0.021)            # hanging jaw
    d=smin(d,jaw,0.010)
    # mouth: wedge cut between snout and jaw
    m=ell(P,HC+V(0,-0.135,-0.0765),(0.030,0.075,0.0125),rotx(12))
    d=-smin(-d,m,0.004)
    d=smin(d,ell(P,EYE+V(0.0,0.012,0.004),(0.052,0.040,0.052)),0.018)            # eye mounds
    d=smin(d,ell(P,HC+V(0,-0.193,-0.032),(0.0185,0.014,0.0135)),0.003)             # nose
    return d
def ear(P):
    R=roty(50)
    o=ell(P,EARC+V(0.018,0,0.022),(0.036,0.018,0.060),R)
    i=ell(P,EARC+V(0.022,-0.017,0.026),(0.024,0.014,0.044),R)
    return -smin(-o,i,0.004)
def split_iso(v,f,name,fld,snap=0.33):
    """snap/split so no triangle crosses the field's zero line"""
    d=fld(v)[name]; v=v.copy()
    if name=='mouth': pass
    e=np.unique(np.sort(np.concatenate([f[:,[0,1]],f[:,[1,2]],f[:,[2,0]]]),1),axis=0)
    cr=e[(d[e[:,0]]*d[e[:,1]])<0]; t=d[cr[:,0]]/(d[cr[:,0]]-d[cr[:,1]])
    best={}
    for (a,b),tt in zip(cr,t):
        if tt<snap and tt<best.get(a,(9,))[0]: best[a]=(tt,v[a]+(v[b]-v[a])*tt)
        if 1-tt<snap and 1-tt<best.get(b,(9,))[0]: best[b]=(1-tt,v[a]+(v[b]-v[a])*tt)
    for k,(tt,p) in best.items(): v[k]=p; d[k]=0
    V2=list(v); mid={}
    def m(a,b):
        k=(min(a,b),max(a,b))
        if k not in mid:
            tt=d[a]/(d[a]-d[b]); mid[k]=len(V2); V2.append(v[a]+(v[b]-v[a])*tt)
        return mid[k]
    F=[]
    for tri in f:
        s=[d[i]*d[j]<0 for i,j in ((tri[0],tri[1]),(tri[1],tri[2]),(tri[2],tri[0]))]; n=sum(s)
        if n==0: F.append(tri); continue
        if n==1:
            k=s.index(True); a,b,c=tri[k],tri[(k+1)%3],tri[(k+2)%3]; p=m(a,b); F+= [(a,p,c),(p,b,c)]
        else:
            k=s.index(False); a,b,c=tri[k],tri[(k+1)%3],tri[(k+2)%3]; p=m(b,c); q=m(c,a); F+=[(a,b,p),(a,p,q),(q,p,c)]
    return np.array(V2),np.array(F)
class Parts:
    def __init__(s): s.v=[];s.f=[];s.r=[];s.n=0
    def add(s,v,f,r):
        v=np.asarray(v,float); s.v.append(v); s.f+= [tuple(int(i)+s.n for i in q) for q in f]; s.r+= list(r) if hasattr(r,'__len__') else [r]*len(f); s.n+=len(v)
def frame(d,up=(0,0,1)):
    d=np.asarray(d,float); d/=np.linalg.norm(d); x=np.cross(up,d); 
    if np.linalg.norm(x)<1e-4: x=np.cross((0,1,0),d)
    x/=np.linalg.norm(x); return x,np.cross(d,x),d
def eye(P,c,r,gaze,pupil,seg=18):
    x,y,d=frame(gaze); angs=[0,pupil*.55,pupil,(pupil+50)/2,50,58,75,100,130,180]; reg=[PUPIL,PUPIL,IRIS,IRIS,PUPIL,EYEW,EYEW,EYEW,EYEW]
    v=[];f=[];rr=[]
    for a in angs:
        a=math.radians(a)
        for k in range(seg):
            t=2*math.pi*k/seg; v.append(c+r*(math.cos(a)*d+math.sin(a)*(math.cos(t)*x+math.sin(t)*y)))
    for i in range(len(angs)-1):
        for k in range(seg):
            a,b=i*seg+k,i*seg+(k+1)%seg; q=(a,a+seg,b+seg,b)
            if i==0:q=(a,a+seg,b+seg)
            if i==len(angs)-2:q=(a,a+seg,b)
            f.append(q); rr.append(reg[i])
    P.add(v,f,rr)
    # glint
    g=x*-0.36+y*0.40+d*0.84; g/=np.linalg.norm(g); gx,gy,gd=frame(g); R=r*1.015
    P.add([c+R*gd+0.0*gx]+[c+R*(gd*math.cos(.17)+math.sin(.17)*(math.cos(t)*gx+math.sin(t)*gy)) for t in np.linspace(0,2*math.pi,7)[:-1]],[(0,1+i,1+(i+1)%6) for i in range(6)],EYEW)
def lid(P,c,r,gaze,cover,tilt,region,thick=0.006,seg=14,rows=4):
    """upper eyelid: part of a slightly bigger sphere, from the top down to `cover` degrees above gaze axis"""
    x,y,d=frame(gaze); 
    if y[2]<0: x,y=-x,-y
    ct,st=math.cos(math.radians(tilt)),math.sin(math.radians(tilt)); x,y=x*ct+y*st,y*ct-x*st
    v=[];f=[]
    for R in(r+thick,r-0.002):
        for i in range(rows+1):
            el=math.radians(cover+(118-cover)*i/rows)
            for k in range(seg+1):
                az=math.radians(-98+196*k/seg); 
                p=math.sin(az)*x+math.cos(az)*(math.cos(el)*d+math.sin(el)*y); v.append(c+R*p)
    n=(rows+1)*(seg+1)
    for i in range(rows):
        for k in range(seg):
            a=i*(seg+1)+k; f.append((a,a+1,a+seg+2,a+seg+1)); f.append((n+a,n+a+seg+1,n+a+seg+2,n+a+1))
    for k in range(seg): f.append((k,n+k,n+k+1,k+1))
    P.add(v,f,region)
def tuft(P,base,dirn,out,L,W,region,curl=0.3,T=None):
    """a chunky leaf-shaped lock of fur: ridge on the outside"""
    d=np.asarray(dirn,float);d/=np.linalg.norm(d);o=np.asarray(out,float);o-=d*(o@d);o/=np.linalg.norm(o);s=np.cross(d,o);T=T or W*.45
    b=np.asarray(base,float); m=b+d*L*.45+o*L*curl*.35; t=b+d*L+o*L*curl
    v=[b-s*W*.42,b+o*T*.8,b+s*W*.42,b-o*T*.6, m-s*W*.5,m+o*T,m+s*W*.5,m-o*T*.5, t]
    f=[(0,4,5,1),(1,5,6,2),(2,6,7,3),(3,7,4,0),(4,8,5),(5,8,6),(6,8,7),(7,8,4)]
    f=[q[::-1] for q in f]; P.add(v,f,region)
def bez(pts,n):
    from scipy.interpolate import CubicSpline
    pts=np.array(pts,float); t=np.r_[0,np.cumsum(np.linalg.norm(np.diff(pts,axis=0),axis=1))]; cs=CubicSpline(t,pts); 
    u=np.linspace(0,t[-1],800);p=cs(u);s=np.r_[0,np.cumsum(np.linalg.norm(np.diff(p,axis=0),axis=1))]
    uu=np.interp(np.linspace(0,s[-1],n),s,u);return cs(uu),cs(uu,1),s[-1]
def surf(p,fn=None,it=8):
    p=np.asarray(p,float).reshape(1,3)
    for _ in range(it):
        g=np.array([(fn(p+np.eye(3)[i]*1e-3)-fn(p-np.eye(3)[i]*1e-3))[0] for i in range(3)]);g/=np.linalg.norm(g)+1e-9;p=p-g*fn(p)[0]
    return p[0],g
def headall(P): return smin(headsdf(P),ear(P),0.012)
