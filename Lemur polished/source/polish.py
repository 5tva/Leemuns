"""Polishes the approved lemur (lemur.glb): longer arms, clean shoulders/elbows/wrists, a solid tail. Plain Python, nothing to install.
usage: polish.py approved.glb out.glb
Everything outside the arms, shoulders and tail core is carried over unchanged."""
import sys,json,struct,math
from vec import *; from glbio import load
SRC,DST=sys.argv[1:3]
LONGER=1.15                                         # how much longer each arm bone gets
SH,EL,WR=(.138,.012,.645),(.335,.085,.400),(.340,-.060,.118)
UP=(.97,-.05,.10); ROLL=math.radians(-55)                                   # where the upper arm points while the skin is attached: half way through its range
J,acc=load(SRC); A=J['meshes'][0]['primitives'][0]['attributes']
pos,nor,uv,col,jnt,wgt=[acc(A[k]) for k in('POSITION','NORMAL','TEXCOORD_0','COLOR_0','JOINTS_0','WEIGHTS_0')]; N=len(pos)
NAMES=[n['name'] for n in J['nodes'][3:]]; K0=len(NAMES); I={n:i for i,n in enumerate(NAMES)}
# joints of the approved model, in z-up space (x left, -y forward, z up)
glob={}
def walk(i,R,t):
    n=J['nodes'][i]; q=n.get('rotation'); p=n.get('translation',(0,0,0)); t2=add(mv(R,p),t); R2=mm(R,qmat(q)) if q else R; glob[n['name']]=(R2,t2)
    for c in n.get('children',[]): walk(c,R2,t2)
walk(0,((1,0,0),(0,1,0),(0,0,1)),(0,0,0))
DZ=SH[2]-glob['LeftUpperArm'][1][1]; zup=lambda p:(p[0],-p[2],p[1]+DZ); ZR=((1,0,0),(0,0,-1),(0,1,0)); print('ground shift',round(DZ,4))
PZ=[zup(p) for p in pos]; NZ=[(n[0],-n[2],n[1]) for n in nor]
W0=[{} for _ in range(N)]
for i in range(N):
    for j,w in zip(jnt[i],wgt[i]):
        if w>0: W0[i][NAMES[j]]=W0[i].get(NAMES[j],0)+w
tail_first=min(i for i in range(0,N,3) if all(any(k.startswith('Tail') and k!='Tail1' for k in W0[i+c]) for c in range(3)))
last=max(i for i in range(N) if any(k.startswith('Tail') for k in W0[i])); NT=1316*3; T0=last+1-NT; H0=T0-1464*3; print('corners: skin',H0,'head',T0-H0,'tail',NT,'lids',N-last-1); assert H0%3==0
# ------------------------------------------------ skin as a connected surface
key=lambda p:(round(p[0],5),round(p[1],5),round(p[2],5)); ids={}; V=[]; VW=[]; F=[]
for i in range(0,H0,3):
    t=[]
    for c in range(3):
        k=key(PZ[i+c])
        if k not in ids: ids[k]=len(V); V.append(PZ[i+c]); VW.append(W0[i+c])
        t.append(ids[k])
    F.append(dict(v=t,uv=[uv[i+c] for c in range(3)],c=[col[i+c] for c in range(3)],n=[NZ[i+c] for c in range(3)],old=True,a=col[i][3]))
print('skin',len(V),'points',len(F),'triangles')
ARMB=('UpperArm','LowerArm','Hand','Index','Middle','Thumb'); isarm=lambda n:any(b in n for b in ARMB)
mir=lambda p:(abs(p[0]),p[1],p[2]); dU=nz(sub(EL,SH)); dF=nz(sub(WR,EL)); LU=ln(sub(EL,SH)); LF=ln(sub(WR,EL))
hw=[g for g in (glob['LeftHand'],)][0]; dH=nz(tuple(mv(ZR,(hw[0][0][1],hw[0][1][1],hw[0][2][1]))))   # hand direction
def neigh():
    n=[set() for _ in V]
    for f in F:
        a,b,c=f['v']; n[a]|={b,c}; n[b]|={a,c}; n[c]|={a,b}
    return n
def vnormals():
    n=[(0,0,0)]*len(V)
    for f in F:
        a,b,c=f['v']; g=cross(sub(V[b],V[a]),sub(V[c],V[a]))
        for k in(a,b,c): n[k]=add(n[k],g)
    return [nz(q) for q in n]
def refine(want):
    """split long edges the test asks for; new points sit on the curved surface, not on the flat edge"""
    global F
    vn=vnormals(); mid={}
    def need(a,b):
        k=(a,b) if a<b else (b,a)
        if k not in mid:
            if not want(V[a],V[b]): mid[k]=None
            else:
                m=lerp(V[a],V[b],.5); q=[mad(m,vn[i],-dot(sub(m,V[i]),vn[i])) for i in(a,b)]; m=lerp(m,lerp(q[0],q[1],.5),.75); w={}
                for i in(a,b):
                    for n,x in VW[i].items(): w[n]=w.get(n,0)+x/2
                mid[k]=len(V); V.append(m); VW.append(w)
        return mid[k]
    G=[]
    def tri(f,ks,old):
        def corner(k):
            if isinstance(k,int): return f['v'][k],f['uv'][k],f['c'][k],f['n'][k]
            i,j=k; return need(f['v'][i],f['v'][j]),tuple((x+y)/2 for x,y in zip(f['uv'][i],f['uv'][j])),tuple(round((x+y)/2) for x,y in zip(f['c'][i],f['c'][j])),nz(add(f['n'][i],f['n'][j]))
        q=[corner(k) for k in ks]; G.append(dict(v=[x[0] for x in q],uv=[x[1] for x in q],c=[x[2] for x in q],n=[x[3] for x in q],old=old,a=f['a']))
    for f in F:
        v=f['v']; e=[need(v[0],v[1]) is not None,need(v[1],v[2]) is not None,need(v[2],v[0]) is not None]; s=sum(e)
        if s==0: G.append(f)
        elif s==3: [tri(f,k,False) for k in((0,(0,1),(2,0)),((0,1),1,(1,2)),((1,2),2,(2,0)),((0,1),(1,2),(2,0)))]
        elif s==1: r=e.index(True); a,b,c=r,(r+1)%3,(r+2)%3; tri(f,(a,(a,b),c),False); tri(f,((a,b),b,c),False)
        else: r=e.index(False); a,b,c=r,(r+1)%3,(r+2)%3; tri(f,(a,b,(b,c)),False); tri(f,(a,(b,c),(c,a)),False); tri(f,((b,c),c,(c,a)),False)
    F=G
# ------------------------------------------------ the approved body shape as a formula (from lemur3.py), with an arm that can swing
def smin(a,b,k):
    h=.5+.5*(b-a)/k; h=0. if h<0 else 1. if h>1 else h; return b*(1-h)+a*h-k*h*(1-h)
def ell(p,c,r):
    x=(p[0]-c[0])/r[0];y=(p[1]-c[1])/r[1];z=(p[2]-c[2])/r[2]; k0=math.sqrt(x*x+y*y+z*z); x/=r[0];y/=r[1];z/=r[2]; return k0*(k0-1)/max(math.sqrt(x*x+y*y+z*z),1e-6)
def cap(p,a,b,ra,rb):
    pa=sub(p,a);ba=sub(b,a);h=dot(pa,ba)/dot(ba,ba);h=0. if h<0 else 1. if h>1 else h; return ln(mad(pa,ba,-h))-(ra+(rb-ra)*h)
def torso(p):
    d=smin(ell(p,(0,.014,.605),(.182,.156,.138)),ell(p,(0,.036,.435),(.134,.128,.146)),.10); d=smin(d,cap(p,(0,.005,.70),(0,-.040,.83),.076,.072),.05); return smin(d,cap(p,(0,.12,.430),(0,.225,.392),.060,.046),.04)
_z=nz(sub(WR,EL));_x=nz(cross((0,1,0),_z));_y=cross(_z,_x); _c=lerp(EL,WR,.34)
def arm0(p):
    a=smin(cap(p,SH,EL,.070,.060),cap(p,EL,WR,.060,.036),.03); q=sub(p,_c); return smin(a,ell((dot(q,_x),dot(q,_y),dot(q,_z)),(0,0,0),(.062,.066,.120)),.03)
def turned(t,rho):                                  # the arm swung out by t, with rho of its roll
    A=arc(dU,nz(UP),t); return mm(arot(mv(A,dU),ROLL*t*rho),A)
class Shape:
    def __init__(s,t): s.t=t; s.R=turned(t,1.); s.k=.040+(.030-.040)*t
    def arm(s,p): return arm0(add(tmv(s.R,sub(p,SH)),SH))
    def __call__(s,p): return smin(torso(p),s.arm(p),s.k)
    def grad(s,p,e=1e-3):
        return nz((s((p[0]+e,p[1],p[2]))-s((p[0]-e,p[1],p[2])),s((p[0],p[1]+e,p[2]))-s((p[0],p[1]-e,p[2])),s((p[0],p[1],p[2]+e))-s((p[0],p[1],p[2]-e))))
tU=lambda p:dot(sub(p,SH),dU)/LU; el_plane=lambda p:dot(sub(p,EL),nz(add(dU,dF))); wr_plane=lambda p:dot(sub(p,WR),nz(add(dF,dH)))
def is_arm(m): return arm0(m)<torso(m)
def near_shoulder(m): return m[0]>.085 and m[2]<.80 and tU(m)<.80 and ln(sub(m,SH))<.36 and torso(m)<.26
# finer triangles only where he bends
for it in range(2):
    def want(a,b):
        a,b=mir(a),mir(b); L=ln(sub(a,b))
        if near_shoulder(a) and near_shoulder(b): return L>(.036 if ln(sub(lerp(a,b,.5),SH))<.21 else .045)
        if a[0]>.2 and is_arm(a) and is_arm(b):
            if abs(el_plane(a))<.085 and abs(el_plane(b))<.085: return L>.040
            if abs(wr_plane(a))<.055 and abs(wr_plane(b))<.055: return L>.030
        return False
    refine(want)
print('after refining',len(V),'points',len(F),'triangles')
# ------------------------------------------------ swing the arms half way out and let the shoulder skin settle on the true surface
ORIG=list(V); nb=neigh(); edge=[False]*len(V); seen=[None]*len(V)
for f in F:
    for i in f['v']:
        if seen[i] is None: seen[i]=f['a']
        elif seen[i]!=f['a']: edge[i]=True
free=[False]*len(V); rigid=[0.]*len(V)
for i,p in enumerate(V):
    m=mir(p); ins=wr_plane(m)<-.06 and is_arm(m) and m[0]>.17
    free[i]=near_shoulder(m) and not edge[i]
    if m[0]>.17 and m[2]<.66 and (tU(m)>.80 or m[2]<.36) and torso(m)>.02: rigid[i]=1.
lost=[i for i,p in enumerate(ORIG) if is_arm(mir(p)) and mir(p)[0]>.17 and tU(mir(p))>.3 and not free[i] and not rigid[i] and mir(p)[2]<.7]; print('arm points left behind',len(lost)); STEPS=30; sg=[1 if p[0]>=0 else -1 for p in V]; M=[mir(p) for p in V]; act=[i for i in range(len(V)) if free[i] and not rigid[i]]; aset=set(act)
prev=Shape(0)
for st in range(1,STEPS+1):
    cur=Shape(st/STEPS); D=mm(cur.R,tr(prev.R))
    for i in range(len(V)):
        if rigid[i]: M[i]=add(mv(D,sub(M[i],SH)),SH)
    for i in act:
        w=ss(-.035,.035,torso(M[i])-prev.arm(M[i])); rho=ss(.10,.80,dot(sub(M[i],SH),mv(prev.R,dU))/LU); r=add(mv(mm(turned(cur.t,rho),tr(turned(prev.t,rho))),sub(M[i],SH)),SH); M[i]=lerp(M[i],r,w)
    for rep in range(3 if st<STEPS else 14):
        new={}
        for i in act:
            p=M[i]; s=(0,0,0); n=0
            for j in nb[i]: s=add(s,M[j]); n+=1
            d=sub(mul(s,1/n),p); g=cur.grad(p); d=mad(d,g,-dot(d,g)); q=mad(p,d,.45); g2=g; new[i]=mad(q,g2,-max(-.012,min(.012,cur(q))))
        for i,q in new.items(): M[i]=q
    prev=cur
FINAL=prev; print('shoulder off surface by',round(max(abs(FINAL(M[i])) for i in act),4))
V=[(p[0]*s,p[1],p[2]) for p,s in zip(M,sg)]; RB=FINAL.R
# even the triangles out: flip an edge when the other diagonal is clearly shorter
def flips():
    E={}; n=0
    for k,f in enumerate(F):
        for c in range(3): E.setdefault(tuple(sorted((f['v'][c],f['v'][(c+1)%3]))),[]).append((k,c))
    done=set()
    for (a,b),q in E.items():
        if len(q)!=2 or not((a in aset) or (b in aset)): continue
        (k1,c1),(k2,c2)=q; f,g=F[k1],F[k2]
        if k1 in done or k2 in done or f['a']!=g['a']: continue
        i0,i1,i2=c1,(c1+1)%3,(c1+2)%3; j0,j1,j2=c2,(c2+1)%3,(c2+2)%3; c,d=f['v'][i2],g['v'][j2]
        if f['v'][i0]!=g['v'][j1] or d in nb[c]: continue
        ang=lambda x,y,z:math.acos(max(-1,min(1,dot(nz(sub(V[y],V[x])),nz(sub(V[z],V[x]))))))
        if ang(c,a,b)+ang(d,a,b)<math.pi+.05: continue
        na=nz(cross(sub(V[d],V[c]),sub(V[f['v'][i0]],V[c]))); nb_=nz(cross(sub(V[f['v'][i1]],V[c]),sub(V[d],V[c])))
        if dot(na,nb_)<.3: continue
        x,y=f['v'][i0],f['v'][i1]; pick=lambda t,h,i:(h['v'][i],h['uv'][i],h['c'][i],h['n'][i])
        A_=[pick(0,f,i2),pick(0,f,i0),pick(0,g,j2)]; B_=[pick(0,f,i2),pick(0,g,j2),pick(0,f,i1)]
        for kk,T in((k1,A_),(k2,B_)): F[kk]=dict(v=[t[0] for t in T],uv=[t[1] for t in T],c=[t[2] for t in T],n=[t[3] for t in T],old=False,a=f['a'])
        nb[x].discard(y);nb[y].discard(x);nb[c].add(d);nb[d].add(c); done|={k1,k2}; n+=1
    return n
for r in range(6):
    n=flips()
    for rep in range(4):
        new={}
        for i in act:
            p=mir(V[i]); s=(0,0,0)
            for j in nb[i]: s=add(s,mir(V[j]))
            d=sub(mul(s,1/len(nb[i])),p); g=FINAL.grad(p); d=mad(d,g,-dot(d,g)); q=mad(p,d,.4); new[i]=mad(q,g,-max(-.01,min(.01,FINAL(q))))
        for i,q in new.items(): V[i]=(q[0]*sg[i],q[1],q[2])
    print('flipped',n,end=' ')
print()
# ------------------------------------------------ bind-pose joints, and arm coordinates for every point
ELb=add(mv(RB,sub(EL,SH)),SH); WRb=add(mv(RB,sub(WR,EL)),ELb); dUb=mv(RB,dU); dFb=mv(RB,dF); dHb=mv(RB,dH)
A1,A2,A3,A4=.28,.030,6,.35                      # how far the shoulder bend spreads over the skin
# which points belong to the arm, by where they sit now that the arm is held out
def arm_amount(m):
    t=dot(sub(m,SH),dUb)/LU
    if t>.75: return 1.
    s=torso(m)-FINAL.arm(m); return ss(-.10,A1,t)*ss(-.060,A2,s)
AR=[]
for i,p in enumerate(V):
    m=mir(p); hd=sum(x for n,x in VW[i].items() if n in('Head','Neck','LeftEar','RightEar')); AR.append(0. if m[0]<.05 else arm_amount(m)*(1-min(1,hd)) if not rigid[i] else 1.)
for r in range(A3):
    AR=[a if rigid[i] or a>=1 else .5*a+.5*sum(AR[j] for j in nb[i])/len(nb[i]) for i,a in enumerate(AR)]
AR=[0. if a<.004 else a for a in AR]
# ------------------------------------------------ longer arms: stretch only along the bones, keep the thickness and the hands
xU,xF=LU*(LONGER-1),LF*(LONGER-1); hinge=nz(add(dUb,dFb))
def longer(m,a):
    if a<=0: return m
    t=dot(sub(m,SH),dUb)/LU; e=dot(sub(m,ELb),hinge); w=dot(sub(m,ELb),dFb)/LF
    fore=ss(-.045,.045,e); gu=min(1,max(0,(t-.12)/.80))*(1-fore)+fore; gf=min(1,max(0,(w-.06)/.80))*fore
    return add(m,add(mul(dUb,xU*gu),mul(dFb,xF*gf)))
def ext_v(m,a):                                     # how far a point moved along the fur, to keep the fur texture the same size
    t=dot(sub(m,SH),dUb)/LU; e=dot(sub(m,ELb),hinge); w=dot(sub(m,ELb),dFb)/LF; fore=ss(-.045,.045,e); return (xU*(min(1,max(0,(t-.12)/.80))*(1-fore)+fore)+xF*min(1,max(0,(w-.06)/.80))*fore)
PRE=[mir(p) for p in V]; V2=[]
for i,p in enumerate(V): q=longer(PRE[i],AR[i]); V2.append((q[0]*sg[i],q[1],q[2]))
V=V2; ELl=add(SH,mul(dUb,LU+xU)); WRl=add(ELl,mul(dFb,LF+xF)); moved=sub(WRl,WRb)
# ------------------------------------------------ weights
HB=nz(add(dFb,dHb))
def weights(i):
    w={}; s='Left' if sg[i]>0 else 'Right'; a=AR[i]; old=VW[i]; base={n:x for n,x in old.items() if not isarm(n)}; t=sum(base.values()); p=ORIG[i]
    if a<1:
        if t<.25:                                    # was all arm before: give it the body part next to it
            h=ss(.61,.47,PRE[i][2]); base={'Chest':1-h,'Hips':h}; t=1
        for n,x in base.items(): w[n]=w.get(n,0)+x/t*(1-a)
    if a<=0: return w
    m=mir(V[i]); hand={n:x for n,x in old.items() if any(b in n for b in('Hand','Index','Middle','Thumb'))}
    e=dot(sub(m,ELl),hinge); r=dot(sub(m,WRl),HB); tu=dot(sub(m,SH),dUb)/(LU+xU); tf=dot(sub(m,ELl),dFb)/(LF+xF)
    fore=ss(-.055,.055,e); hnd=ss(-.045,.035,r) if fore>.99 else 0.
    def put(n,x):
        if x>0: w[n]=w.get(n,0)+x
    # chest -> shoulder blade -> half turn -> arm
    # split the arm share: near the body it follows the half-turned joint, further out the arm itself
    half=1-ss(A4,1.,a); arm=a*(1-half); put(s+'ShoulderBlend',a*half)
    tw=ss(.18,.85,tu); ub=arm*(1-fore); eb=4*fore*(1-fore)*.75
    put(s+'UpperArmSwing',ub*(1-tw)*(1-eb)); put(s+'UpperArm',ub*tw*(1-eb))
    ft=arm*fore*(1-hnd); tz=ss(.12,.92,tf); put(s+'ElbowBlend',arm*(1-hnd)*eb); put(s+'LowerArm',ft*(1-eb)*(1-tz)); wb=4*hnd*(1-hnd)*.8
    put(s+'ForearmTwist',ft*(1-eb)*tz*(1-wb)); H=arm*fore*hnd; put(s+'WristBlend',(ft*(1-eb)*tz+H)*wb)
    T=sum(hand.values())
    if T>1e-6:
        for n,x in hand.items(): put(n,H*(1-wb)*x/T)
    else: put(s+'Hand',H*(1-wb))
    return w
NW=[weights(i) for i in range(len(V))]
# ------------------------------------------------ the new skeleton: same joints and names, plus helpers that spread each bend
BONES=[]; idx={}       # name,parent,bind(R,t),rest(R,t) in z-up space
rise=LU*(LONGER-1)*-dU[2]+LF*(LONGER-1)*-dF[2]; print('stands taller by',round(rise,3),'m; upper arm',round(LU*LONGER,3),'forearm',round(LF*LONGER,3))
def Z(n): R,t=glob[n]; return mm(ZR,R),zup(t)
def bone(n,par,bind,rest): idx[n]=len(BONES); BONES.append((n,par,bind,rest))
par0={}
for n in J['nodes']:
    for c in n.get('children',[]): par0[J['nodes'][c]['name']]=n['name']
EXTRA=('ShoulderBlend','UpperArmSwing','ElbowBlend','ForearmTwist','WristBlend')
def side(s,m):
    MX=lambda p:(p[0]*m,p[1],p[2]); S_=MX(SH); mR=lambda R:tuple(tuple(x*(m if i==0 else 1)*(m if j==0 else 1) for j,x in enumerate(r)) for i,r in enumerate(R))
    Rm=mR(RB); ident=((1,0,0),(0,1,0),(0,0,1))
    u,l,h=[Z(s+x) for x in('UpperArm','LowerArm','Hand')]
    clav=MX((.035,.012,.690)); y=nz(sub(S_,clav)); x=nz(cross((0,1,0),y)); Rc=cols(x,y,cross(x,y)); bone(s+'Shoulder','Chest',(Rc,clav),(Rc,clav))
    e_r=add(S_,mul(MX(dU),LU+xU)); w_r=add(e_r,mul(MX(dF),LF+xF)); e_b,w_b=MX(ELl),MX(WRl)
    # upper arm
    bu=mm(Rm,u[0]); bl=mm(Rm,l[0]); bh=mm(Rm,h[0]); hlf=arc(MX(dUb),MX(dU),.5); full=arc(MX(dUb),MX(dU))
    bone(s+'ShoulderBlend',s+'Shoulder',(bu,S_),(mm(hlf,bu),S_)); bone(s+'UpperArmSwing',s+'Shoulder',(bu,S_),(mm(full,bu),S_)); bone(s+'UpperArm',s+'Shoulder',(bu,S_),(u[0],S_))
    bone(s+'ElbowBlend',s+'UpperArm',(bl,e_b),(l[0],e_r)); bone(s+'LowerArm',s+'UpperArm',(bl,e_b),(l[0],e_r)); bone(s+'ForearmTwist',s+'LowerArm',(bl,e_b),(l[0],e_r)); bone(s+'WristBlend',s+'LowerArm',(bh,w_b),(h[0],w_r)); bone(s+'Hand',s+'LowerArm',(bh,w_b),(h[0],w_r))
    for f in('Index','Middle','Thumb'):
        for q in('Proximal','Distal'):
            R,t=Z(s+f+q); d=sub(t,MX(WR)); bone(s+f+q,par0[s+f+q],(mm(Rm,R),add(mv(Rm,d),w_b)),(R,add(d,w_r)))
for n in NAMES:
    if n=='LeftUpperArm': side('Left',1)
    elif n=='RightUpperArm': side('Right',-1)
    elif isarm(n): continue
    else: bone(n,par0[n] if par0[n]!='Skeleton' else None,Z(n),Z(n))
print('joints',len(BONES),'(was',K0,')')
# ------------------------------------------------ lay the fur texture out again where the skin was reworked
def wrap(a,c): return c+(a-c+math.pi)%(2*math.pi)-math.pi
def interp(x,xs,ys):
    if x<=xs[0]: return ys[0]
    for k in range(1,len(xs)):
        if x<=xs[k]: return ys[k-1]+(ys[k]-ys[k-1])*(x-xs[k-1])/(xs[k]-xs[k-1])
    return ys[-1]
def cyl(T,c,a,b,k,v0):
    z=nz(sub(b,a)); x=nz(cross((0,1,0),z)); y=cross(z,x); an=lambda q:math.atan2(dot(sub(q,a),y),dot(sub(q,a),x)); A0=an(c); return [(wrap(an(p),A0)*k/(2*math.pi),(v0+dot(sub(p,a),z))/.20) for p in T]
def fur_uv(P):
    c=tuple(sum(p[k] for p in P)/3 for k in range(3)); n=nz(cross(sub(P[1],P[0]),sub(P[2],P[0]))); B_=[add(tmv(RB,sub(p,SH)),SH) for p in P]; cb=add(tmv(RB,sub(c,SH)),SH)
    a,b=cap(cb,SH,EL,.07,.06),cap(cb,EL,WR,.06,.036)
    if FINAL.arm(c)<torso(c) and dot(sub(c,SH),dUb)>.05: return cyl(B_,cb,SH,EL,2,0) if a<=b else cyl(B_,cb,EL,WR,2,LU)
    ax=lambda z:interp(z,[.4,.62,.75,.9,1.1],[.036,.014,-.01,-.07,-.075]); rel=[(p[0],p[1]-ax(p[2])) for p in P]; r0=(sum(r[0] for r in rel)/3,sum(r[1] for r in rel)/3); A0=math.atan2(r0[0],-r0[1])
    return [(wrap(math.atan2(r[0],-r[1]),A0)*4/(2*math.pi),(math.hypot(*r) if abs(n[2])>.8 else -p[2])/.20) for r,p in zip(rel,P)]
relaid=0
for f in F:
    if f['a']==0 and any(i in aset for i in f['v']):
        f['uv']=fur_uv([PRE[i] for i in f['v']]); relaid+=1
print('fur laid out again on',relaid,'triangles')
# ------------------------------------------------ write every corner
OP=[];ON=[];OU=[];OC=[];OW=[]; Vn=vnormals(); same=[ln(sub(a,b))<1e-6 for a,b in zip(V,ORIG)]; SOFT=.80; TILE=.20
def shade(i):                                        # soft shadow in the creases, for the arm held out
    m=PRE[i]; n=FINAL.grad(m); o=0;w=0
    for d,k in((.02,1.),(.05,.8),(.11,.6)): o+=k*max(0,min(1,FINAL(mad(m,n,d))/d)); w+=k
    return .62+.38*o/w
def shade0(i):
    m=mir(ORIG[i]); S0=Shape(0); n=S0.grad(m); o=0;w=0
    for d,k in((.02,1.),(.05,.8),(.11,.6)): o+=k*max(0,min(1,S0(mad(m,n,d))/d)); w+=k
    return .62+.38*o/w
SHF={i:(shade(i)*.6+shade0(i)*.4)/shade0(i) for i in act}; bad=0
for f in F:
    v=f['v']; keep=all(same[i] for i in v) and f['old']; p=[V[i] for i in v]; g=cross(sub(p[1],p[0]),sub(p[2],p[0]))
    if ln(g)<1e-9: bad+=1; continue
    fn=nz(g)
    for c in range(3):
        i=v[c]; OP.append(V[i]); ON.append(f['n'][c] if keep and VW[i].get('Head',0)+VW[i].get('LeftEar',0)+VW[i].get('RightEar',0)>.5 else nz(add(mul(Vn[i],SOFT),mul(fn,1-SOFT))))
        a,b=f['uv'][c]; OU.append((a,b+(ext_v(PRE[i],1)/TILE if f['a']==0 and AR[i]>0 else 0)))
        k=SHF.get(i,1.); q=f['c'][c]; OC.append(tuple(max(0,min(255,round(x*k))) for x in q[:3])+(q[3],)); OW.append(NW[i])
NSK=len(OP); print('skin triangles',NSK//3,'dropped',bad)
def copy(a,b):
    for i in range(a,b): OP.append(PZ[i]);ON.append(NZ[i]);OU.append(uv[i]);OC.append(col[i]);OW.append(W0[i])
copy(H0,T0)
# ---- a solid core inside the tail, so no gap between the tufts shows through
T1=T0+NT; RINGS=[]
for j in range(22):
    s0=T0+j*56*3; tri0=range(s0,s0+32*3,6); st={}; 
    for q in range(16):
        for c in(0,1): i=s0+q*6+c; st[key(PZ[i])]=i
    pts=list(st); c=tuple(sum(p[k] for p in pts)/len(pts) for k in range(3)); r=sum(ln(sub(p,c)) for p in pts)/len(pts); RINGS.append((c,r,s0,list(st.values())))
def wavg(ix):
    w={}
    for i in ix:
        for n,x in W0[i].items(): w[n]=w.get(n,0)+x/len(ix)
    return w
end=[i for i in range(T0+21*56*3+32*3,T0+22*56*3)]; ce=tuple(sum(PZ[i][k] for i in end)/len(end) for k in range(3))
cen=[((0,.185,.408),.026,{'Tail1':1.})]+[(c,r*(1.02 if j<2 else .97),wavg(ix)) for j,(c,r,s0,ix) in enumerate(RINGS)]+[(ce,RINGS[-1][1]*.8,wavg(end))]
SEG=8; dirs=[nz(sub(cen[min(j+1,len(cen)-1)][0],cen[max(j-1,0)][0])) for j in range(len(cen))]; X=nz(cross(dirs[0],(1,0,0))); ringp=[]
for (c,r,w),d in zip(cen,dirs):
    X=nz(mad(X,d,-dot(X,d))); Y=cross(d,X); ringp.append([(add(mul(X,math.cos(a)),mul(Y,math.sin(a)))) for a in[2*math.pi*(k+.5)/SEG for k in range(SEG)]])
for j in range(len(cen)-1):
    c0=col[RINGS[max(0,min(21,j-1))][2]]; cc=tuple(round(x*(.60 if j>2 else .80)) if c0[3] not in(255,) else x for x in(204,204,204))+(c0[3],)
    for k in range(SEG):
        k2=(k+1)%SEG; Q=[(j,k),(j,k2),(j+1,k2),(j+1,k)]; pt=lambda q:mad(cen[q[0]][0],ringp[q[0]][q[1]],cen[q[0]][1])
        for t in((0,1,2),(0,2,3)):
            T=[Q[x] for x in t]; pp=[pt(q) for q in T]; g=cross(sub(pp[1],pp[0]),sub(pp[2],pp[0]))
            if dot(g,ringp[j][k])<0: T=T[::-1]; pp=pp[::-1]
            for q,p in zip(T,pp): OP.append(p);ON.append(ringp[q[0]][q[1]]);OU.append((q[1]/SEG*2 if q[1] or q!=(j,k2) else 2.,q[0]*.22));OC.append(cc);OW.append(cen[q[0]][2])
print('tail core triangles',(len(cen)-1)*SEG*2); copy(T0,T1); copy(T1,N)
n=len(OP); print('triangles',n//3,'was',N//3)
# ---- file. The rest pose stands on the ground on the longer arms; the skin is attached in the arms-out pose.
G0=DZ-rise; low=min(p[2] for p in PZ); 
yup=lambda p:(p[0],p[2]-G0,-p[1]); YR=((1,0,0),(0,0,1),(0,-1,0))
def flat(R,t): R=mm(YR,R); t=yup(t); return R,t
rest=[flat(*b[3]) for b in BONES]; bind=[flat(*b[2]) for b in BONES]; nodes=[dict(name='Lemur',children=[1,2]),dict(name='LemurMesh',mesh=0,skin=0),dict(name='Skeleton',children=[3+i for i,b in enumerate(BONES) if b[1] is None])]; drop=0
for i,(nm,par,_,_) in enumerate(BONES):
    R,t=rest[i]
    if par is not None: pr,pt=rest[idx[par]]; t=tmv(pr,sub(t,pt)); R=mm(tr(pr),R)
    ch=[3+k for k,b in enumerate(BONES) if b[1]==nm]; nodes.append(dict(name=nm,translation=list(t),rotation=list(quat(R)),**(dict(children=ch) if ch else {})))
pf=struct.pack; bufs=[b''.join(pf('<3f',*yup(p)) for p in OP),b''.join(pf('<3f',q[0],q[2],-q[1]) for q in ON),b''.join(pf('<2f',*q) for q in OU),b''.join(pf('4B',*q) for q in OC)]; jb=b'';wb=b''
jl=[];wl=[]
for w in OW:
    q=sorted(((x,idx[k]) for k,x in w.items() if x>1e-4),reverse=True); t=sum(x for x,_ in q); drop=max(drop,sum(x for x,_ in q[4:])/t); q=q[:4]; t=sum(x for x,_ in q); q+= [(0,0)]*(4-len(q)); jl.append(pf('4B',*[k for _,k in q])); wl.append(pf('<4f',*[x/t for x,_ in q]))
ib=b''
for R,t in bind: Ri=tr(R); ti=mul(mv(Ri,t),-1); ib+=pf('<16f',*[x for c in range(3) for x in(Ri[0][c],Ri[1][c],Ri[2][c],0)],*ti,1)
bufs+=[b''.join(jl),b''.join(wl),ib]; print('largest dropped weight',round(drop,3)); off=0; BV=[]
for i,b in enumerate(bufs): BV.append(dict(buffer=0,byteOffset=off,byteLength=len(b),**(dict(target=34962) if i<6 else {}))); off+=len(b)
yp=[yup(p) for p in OP]; ac=lambda i,ct,ty,cnt,**k:dict(bufferView=i,componentType=ct,count=cnt,type=ty,**k)
O=dict(asset=dict(version='2.0',generator='Leemuns polish.py'),scene=0,scenes=[dict(nodes=[0])],nodes=nodes,materials=J['materials'],meshes=[dict(name='Lemur',primitives=[dict(attributes=dict(POSITION=0,NORMAL=1,TEXCOORD_0=2,COLOR_0=3,JOINTS_0=4,WEIGHTS_0=5),material=0)])],skins=[dict(name='Lemur',skeleton=2,joints=[3+i for i in range(len(BONES))],inverseBindMatrices=6)],
  accessors=[ac(0,5126,'VEC3',n,min=[min(p[k] for p in yp) for k in range(3)],max=[max(p[k] for p in yp) for k in range(3)]),ac(1,5126,'VEC3',n),ac(2,5126,'VEC2',n),ac(3,5121,'VEC4',n,normalized=True),ac(4,5121,'VEC4',n),ac(5,5126,'VEC4',n),ac(6,5126,'MAT4',len(BONES))],bufferViews=BV,buffers=[dict(byteLength=off)])
j=json.dumps(O).encode(); j+=b' '*(-len(j)%4); b=b''.join(bufs); open(DST,'wb').write(pf('<III',0x46546C67,2,28+len(j)+len(b))+pf('<II',len(j),0x4E4F534A)+j+pf('<II',len(b),0x004E4942)+b); print('ok',len(b))
