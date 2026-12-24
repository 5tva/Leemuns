import math
def add(a,b): return (a[0]+b[0],a[1]+b[1],a[2]+b[2])
def sub(a,b): return (a[0]-b[0],a[1]-b[1],a[2]-b[2])
def mul(a,s): return (a[0]*s,a[1]*s,a[2]*s)
def mad(a,b,s): return (a[0]+b[0]*s,a[1]+b[1]*s,a[2]+b[2]*s)
def dot(a,b): return a[0]*b[0]+a[1]*b[1]+a[2]*b[2]
def cross(a,b): return (a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])
def ln(a): return math.sqrt(a[0]*a[0]+a[1]*a[1]+a[2]*a[2])
def nz(a): l=ln(a) or 1e-12; return (a[0]/l,a[1]/l,a[2]/l)
def lerp(a,b,t): return (a[0]+(b[0]-a[0])*t,a[1]+(b[1]-a[1])*t,a[2]+(b[2]-a[2])*t)
def ss(a,b,x):
    t=(x-a)/(b-a); t=0. if t<0 else 1. if t>1 else t; return t*t*(3-2*t)
def arot(axis,ang):                       # rotation matrix (rows)
    x,y,z=axis; c=math.cos(ang); s=math.sin(ang); C=1-c
    return ((c+x*x*C,x*y*C-z*s,x*z*C+y*s),(y*x*C+z*s,c+y*y*C,y*z*C-x*s),(z*x*C-y*s,z*y*C+x*s,c+z*z*C))
def mv(M,v): return (dot(M[0],v),dot(M[1],v),dot(M[2],v))
def tmv(M,v): return (M[0][0]*v[0]+M[1][0]*v[1]+M[2][0]*v[2],M[0][1]*v[0]+M[1][1]*v[1]+M[2][1]*v[2],M[0][2]*v[0]+M[1][2]*v[1]+M[2][2]*v[2])
def mm(A,B): return tuple(tuple(sum(A[i][k]*B[k][j] for k in range(3)) for j in range(3)) for i in range(3))
def tr(A): return tuple(zip(*A))
def cols(x,y,z): return tr((x,y,z))
def arc(a,b,t=1.):                       # shortest turn from a to b, scaled
    c=cross(a,b); s=ln(c); return arot(mul(c,1/s),math.atan2(s,dot(a,b))*t) if s>1e-9 else ((1,0,0),(0,1,0),(0,0,1))
def quat(M):
    (a,b,c),(d,e,f),(g,h,i)=M; t=a+e+i
    if t>0: s=math.sqrt(t+1)*2; q=((h-f)/s,(c-g)/s,(d-b)/s,s/4)
    elif a>e and a>i: s=math.sqrt(1+a-e-i)*2; q=(s/4,(b+d)/s,(c+g)/s,(h-f)/s)
    elif e>i: s=math.sqrt(1+e-a-i)*2; q=((b+d)/s,s/4,(f+h)/s,(c-g)/s)
    else: s=math.sqrt(1+i-a-e)*2; q=((c+g)/s,(f+h)/s,s/4,(d-b)/s)
    return q
def qmat(q):
    x,y,z,w=q; return ((1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w)),(2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w)),(2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y)))
