"""Adds joints to the approved lemur (lemur_v3.glb). Shape, normals, colours and fur mapping are copied byte for byte."""
import sys,os,json,struct; HERE=os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0,HERE); sys.path.insert(0,os.path.join(HERE,'..','v3')); sys.path.insert(0,os.path.join(HERE,'..','source'))
import lemur3 as L; from lemur3 import *
SRC,DST=sys.argv[1:3]
raw=open(SRC,'rb').read(); jl=struct.unpack('<I',raw[12:16])[0]; J=json.loads(raw[20:20+jl]); blob=raw[28+jl:28+jl+J['buffers'][0]['byteLength']]
N=J['accessors'][0]['count']; pos=np.frombuffer(blob,'<f4',N*3).reshape(-1,3).astype(float)
NT=1316*3; NH=1464*3; NS=N-NT-NH                         # corner order in the file: skin, head parts, tail
P=np.stack([pos[:,0],-pos[:,2],pos[:,1]],-1)              # back to z-up
ring=np.unique(P[NS+NH:][np.array([0,1])],axis=0); tp,tt,Ln=bez(TAIL,89)
r0=P[NS+NH:NS+NH+32*3].reshape(-1,2*3,3)[:,[0,1]].reshape(-1,3); r0=np.unique(r0.round(6),axis=0); dz=TAIL[0][2]-r0.mean(0)[2]; P[:,2]+=dz; print('ground shift',round(dz,4),'ring centre',(r0.mean(0)+[0,0,dz]).round(4))
ss=lambda a,b,x:(lambda t:t*t*(3-2*t))(np.clip((np.asarray(x)-a)/(b-a),0,1))
nz=lambda v:np.asarray(v,float)/np.linalg.norm(v)
SHv,ELv,WRv=[np.array(q,float) for q in(SH,EL,WR)]; dU=nz(ELv-SHv); dF=nz(WRv-ELv); S=1.45; hw=lambda q:HR.astype(float)@np.array(q,float)*S+WRv
F1=[(.004,-.0185,-.062),(.011,-.0281,-.095),(.001,-.0345,-.1227)]; F2=[(.004,.0185,-.062),(.011,.0293,-.094),(.001,.0365,-.1209)]; TH=[(0,-.026,-.030),(-.004,-.056,-.044),(-.009,-.072,-.063)]
# ---- joints: name, parent, position, direction it points, hinge axis (left side; right is mirrored)
B=[]; idx={}
def bone(n,par,p,to,x): y=nz(np.array(to,float)-np.array(p,float)); x=np.array(x,float); x=nz(x-y*(x@y)); idx[n]=len(B); B.append((n,par,np.array(p,float),np.stack([x,y,np.cross(x,y)],1)))
bone('Hips',None,(0,.036,.455),(0,.024,.58),(1,0,0)); bone('Chest','Hips',(0,.024,.58),(0,-.005,.745),(1,0,0)); bone('Neck','Chest',(0,-.005,.745),(0,-.045,.830),(1,0,0)); bone('Head','Neck',(0,-.045,.830),(0,-.075,1.0),(1,0,0))
hinge=np.cross(dU,dF)
def side(s,m):
    M=np.array([m,1,1.]); q=lambda p:np.array(p,float)*M; X=lambda x:np.array(x,float)*M*(1 if m>0 else -1)
    bone(s+'UpperArm','Chest',q(SHv),q(ELv),X(hinge)); bone(s+'LowerArm',s+'UpperArm',q(ELv),q(WRv),X(hinge))
    fd=nz(hw((.004,0,-.062))-WRv); pal=HR.astype(float)@np.array([-1.,0,0]); xh=np.cross(fd,pal); bone(s+'Hand',s+'LowerArm',q(WRv),q(hw((.004,0,-.062))),X(xh))
    for nm,F in(('Index',F1),('Middle',F2),('Thumb',TH)):
        w=[hw(a) for a in F]; bone(s+nm+'Proximal',s+'Hand',q(w[0]),q(w[1]),X(xh)); bone(s+nm+'Distal',s+nm+'Proximal',q(w[1]),q(w[2]),X(xh))
side('Left',1); side('Right',-1)
NTB=9; tj=[np.array([0,.170,.413])]+[tp[round(88*k/NTB)] for k in range(1,NTB)]+[tp[-1]]
for k in range(NTB): bone('Tail%d'%(k+1),'Hips' if k==0 else 'Tail%d'%k,tj[k],tj[k+1],(1,0,0))
# ---- small joints that make him look alive
bone('Breath','Chest',(0,.030,.600),(0,-.10,.600),(1,0,0))                # leaf joint: growing it swells only his chest
for s_,m in(('Left',1),('Right',-1)):
    c=(EYE+V(0,-.006,.002)).astype(float)*[m,1,1]; w=fromH(c); bone(s_+'Eye','Head',w,w+[0,-1,0],(1,0,0))
    x,y,d=frame((m*.16,-1,0)); t_=math.radians(-m*8)
    if y[2]<0: x,y=-x,-y
    x,y=x*math.cos(t_)+y*math.sin(t_),y*math.cos(t_)-x*math.sin(t_); bone(s_+'Eyelid','Head',w,w+d,x)
    e0=fromH((EARC+V(.004,0,.004)).astype(float)*[m,1,1]); a48=math.radians(48); bone(s_+'Ear','Head',e0,e0+np.array([m*math.sin(a48),0,math.cos(a48)]),(0,m*1.,0))
tb,tn=hsurf(smile(.16)); tdn=nz([.05,-.42,-1.]); bone('Tongue1','Head',fromH(tb+tdn*.001),fromH(tb+tdn*.012),(1,0,0)); bone('Tongue2','Tongue1',fromH(tb+tdn*.012),fromH(tb+tdn*.0255),(1,0,0))
K=len(B); print('bones',K)
# ---- weights, one answer per position so nothing can tear
def skin_w(P):
    W=np.zeros((len(P),K)); M=P.copy(); M[:,0]=np.abs(M[:,0]); f=M.astype(np.float32)
    dA=np.minimum(cap(f,SH,EL,.070,.060),cap(f,EL,WR,.060,.036)); dH=HS*headall(toH(f)); Q=((M-WRv)@HR.astype(float))/S
    tor=smin(ell(f,(0,.014,.605),(.182,.156,.138)),ell(f,(0,.036,.435),(.134,.128,.146)),.10); nk=smin(tor,cap(f,(0,.005,.70),(0,-.040,.83),.076,.072),.05)
    tU=(M-SHv)@dU/np.linalg.norm(ELv-SHv); arm=ss(-.022,.038,tor-dA)*ss(-.16,.36,tU); fore=ss(-.050,.050,(M-ELv)@nz(dU+dF)); fd=nz(hw((.004,0,-.062))-WRv); hnd=ss(-.032,.030,(M-WRv)@nz(dF+fd))
    head=ss(-.020,.030,nk-dH)*(1-arm); rest=1-arm-head; neck=ss(.705,.790,M[:,2])*ss(.135,.075,M[:,0]); tail=ss(.165,.235,M[:,1])*(M[:,2]<.50); hips=ss(.61,.47,M[:,2])
    Hq=toH(f); e=ss(.004,.032,HS*headsdf(Hq))*ss(.020,.006,HS*ear(Hq)); W[:,idx['Head']]=head*(1-e); W[:,idx['LeftEar']]=head*e*(P[:,0]>0); W[:,idx['RightEar']]=head*e*(P[:,0]<0)
    W[:,idx['Neck']]=rest*neck; r=rest*(1-neck); W[:,idx['Tail1']]=r*tail; r=r*(1-tail); W[:,idx['Hips']]=r*hips; ch=r*(1-hips); br=.8*ss(.20,.10,np.linalg.norm((M-[0,-.09,.61])*[1,.9,1],axis=1)); W[:,idx['Chest']]=ch*(1-br); W[:,idx['Breath']]=ch*br
    seg=lambda F,k:(Q-np.array(F[k]))@nz(np.array(F[k+1])-np.array(F[k])); d3=lambda F:np.minimum(cap(Q.astype(np.float32),F[0],F[1],0,0),cap(Q.astype(np.float32),F[1],F[2],0,0))
    d1,d2,dt=d3(F1),d3(F2),d3(TH); th=ss(.006,.024,seg(TH,0))*ss(-.006,.006,np.minimum(d1,d2)-dt); fg=ss(-.056,-.076,Q[:,2])*(1-th); one=ss(-.005,.005,d2-d1)
    for nm,s in(('Left',P[:,0]>=0),('Right',P[:,0]<0)):
        a=arm*s; W[:,idx[nm+'UpperArm']]=a*(1-fore); h=a*fore*hnd; W[:,idx[nm+'LowerArm']]=a*fore*(1-hnd); W[:,idx[nm+'Hand']]=h*(1-th-fg)
        for b,F,m in(('Index',F1,fg*one),('Middle',F2,fg*(1-one)),('Thumb',TH,th)): dd=ss(-.009,.009,seg(F,1)); W[:,idx[nm+b+'Proximal']]=h*m*(1-dd); W[:,idx[nm+b+'Distal']]=h*m*dd
    return W
W=np.zeros((N,K)); u,inv=np.unique(P[:NS].round(6),axis=0,return_inverse=True); W[:NS]=skin_w(u)[inv.ravel()]
hp=lambda a,b:slice(NS+a*3,NS+b*3); W[hp(0,1464),idx['Head']]=1       # face pieces in the order head_parts() made them
for k,s_ in enumerate(('Left','Right')):
    o_=k*552; W[hp(o_,o_+280)]=0; W[hp(o_,o_+280),idx[s_+'Eye']]=1; W[hp(o_+300,o_+552)]=0; W[hp(o_+300,o_+552),idx[s_+'Eyelid']]=1
    q=toH(P[hp(o_,o_+280)]); r_=np.linalg.norm(q-(EYE+V(0,-.006,.002))*[1-2*k,1,1],axis=1); assert np.ptp(r_)<1e-3,'eye pieces not where expected'
tg=hp(1408,1464); l_=(toH(P[tg])-tb)@tdn; W[tg]=0; a_=ss(-.004,.006,l_); b_=ss(.006,.019,l_); W[tg,idx['Head']]=1-a_; W[tg,idx['Tongue1']]=a_*(1-b_); W[tg,idx['Tongue2']]=a_*b_
TP=P[NS+NH:]; band=np.minimum(np.arange(NT)//(56*3),22)      # which ring of tufts each corner belongs to
s=np.empty(NT)
for b in range(23):
    k=band==b; lo,hi=(b*4-2,b*4+9) if b<22 else (80,88); lo=max(lo,0); hi=min(hi,88); d=((TP[k][:,None]-tp[None,lo:hi+1])**2).sum(-1); s[k]=(lo+d.argmin(1))/88
u,inv=np.unique(TP.round(6),axis=0,return_inverse=True); inv=inv.ravel(); s=(np.bincount(inv,s)/np.bincount(inv))[inv]
x=np.clip(s*NTB-.5,0,NTB-1.0001); b0=np.floor(x).astype(int); fr=ss(0,1,x-b0); r=np.arange(NT)+NS+NH; W[r,idx['Tail1']+b0]+=1-fr; W[r,idx['Tail1']+np.minimum(b0+1,NTB-1)]+=fr
XP=[];XN=[];XW=[]
for s_,m in(('Left',1),('Right',-1)):
    b_=B[idx[s_+'Eyelid']]; x,d=b_[3][:,0],b_[3][:,1]; y=-b_[3][:,2]; seg,rows=14,7; g=lambda i,k:(lambda el,az:math.sin(az)*x+math.cos(az)*(math.cos(el)*d+math.sin(el)*y))(math.radians(118+100*i/rows),math.radians(-98+196*k/seg))
    for i in range(rows):
        for k in range(seg):
            q=[g(i,k),g(i,k+1),g(i+1,k+1),g(i+1,k)]
            for t3 in((0,1,2),(0,2,3)):
                n3=[q[j] for j in t3]
                if np.linalg.norm(np.cross(n3[1]-n3[0],n3[2]-n3[0]))<1e-7: continue
                if np.cross(n3[1]-n3[0],n3[2]-n3[0])@n3[0]<0: n3=n3[::-1]
                XN+=n3; XP+=[b_[2]+n*(EYER+.0045)*HS for n in n3]; w_=np.zeros(K); w_[idx[s_+'Eyelid']]=1; XW+=[w_]*3
XP=np.array(XP);XN=np.array(XN); yup=lambda q:np.stack([q[:,0],q[:,2],-q[:,1]],1); nX=len(XP); W=np.concatenate([W,np.array(XW)])
old=[blob[v['byteOffset']:v['byteOffset']+v['byteLength']] for v in J['bufferViews'][:4]]
new=[yup(XP-[0,0,dz]).astype('<f4').tobytes(),yup(XN).astype('<f4').tobytes(),np.full((nX,2),.004,'<f4').tobytes(),np.tile(np.array([204,204,204,85],'u1'),(nX,1)).tobytes()]
blob=b'';N+=nX
for v,a_,b_ in zip(J['bufferViews'],old,new): v['byteOffset']=len(blob); v['byteLength']=len(a_)+len(b_); blob+=a_+b_
for a_ in J['accessors']: a_['count']=N
o=np.argsort(-W,1)[:,:4]; w4=np.take_along_axis(W,o,1); print('dropped weight',(W.sum(1)-w4.sum(1)).max().round(3)); w4/=w4.sum(1,keepdims=True); o[w4==0]=0
# ---- write: same bytes, plus joints
Y=np.array([[1,0,0],[0,0,1],[0,-1,0.]]); G=[]
for n,par,p,R in B: g=np.eye(4); g[:3,:3]=Y@R; g[:3,3]=Y@(p-[0,0,dz]); assert abs(np.linalg.det(g)-1)<1e-5,n; G.append(g)
def quat(R):
    from scipy.spatial.transform import Rotation; return Rotation.from_matrix(R).as_quat().tolist()
nodes=[dict(name='Lemur',children=[1,2]),dict(name='LemurMesh',mesh=0,skin=0),dict(name='Skeleton',children=[3+i for i,b in enumerate(B) if b[1] is None])]
for i,(n,par,p,R) in enumerate(B):
    l=G[i] if par is None else np.linalg.inv(G[idx[par]])@G[i]; ch=[3+k for k,b in enumerate(B) if b[1]==n]; nodes.append(dict(name=n,translation=l[:3,3].tolist(),rotation=quat(l[:3,:3]),**(dict(children=ch) if ch else {})))
ibm=np.stack([np.linalg.inv(g).T for g in G]).astype('<f4').tobytes(); jb=o.astype('u1').tobytes(); wb=w4.astype('<f4').tobytes(); off=len(blob); add=[(jb,34962),(wb,34962),(ibm,None)]
for d,t in add: J['bufferViews'].append(dict(buffer=0,byteOffset=off,byteLength=len(d),**(dict(target=t) if t else {}))); off+=len(d); blob+=d
J['accessors']+=[dict(bufferView=4,componentType=5121,count=N,type='VEC4'),dict(bufferView=5,componentType=5126,count=N,type='VEC4'),dict(bufferView=6,componentType=5126,count=K,type='MAT4')]
J['meshes'][0]['primitives'][0]['attributes'].update(JOINTS_0=4,WEIGHTS_0=5); J['nodes']=nodes; J['scenes']=[dict(nodes=[0])]; J['skins']=[dict(name='Lemur',skeleton=2,joints=[3+i for i in range(K)],inverseBindMatrices=6)]; J['buffers'][0]['byteLength']=len(blob); J['asset']['generator']='Leemuns rig.py'
j=json.dumps(J).encode(); j+=b' '*(-len(j)%4); open(DST,'wb').write(struct.pack('<III',0x46546C67,2,28+len(j)+len(blob))+struct.pack('<II',len(j),0x4E4F534A)+j+struct.pack('<II',len(blob),0x004E4942)+blob); print('ok',len(blob))
