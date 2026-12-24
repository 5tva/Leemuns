// finds the most comfortable elbow side for every reach: clear of body and head, little twist, close to a natural start
#include <cstdio>
#include <cmath>
#include <vector>
#include <random>
#include <algorithm>
#include <thread>
using namespace std; struct V{double x,y,z;};V operator+(V a,V b){return{a.x+b.x,a.y+b.y,a.z+b.z};}V operator-(V a,V b){return{a.x-b.x,a.y-b.y,a.z-b.z};}V operator*(V a,double s){return{a.x*s,a.y*s,a.z*s};}double D(V a,V b){return a.x*b.x+a.y*b.y+a.z*b.z;}V X(V a,V b){return{a.y*b.z-a.z*b.y,a.z*b.x-a.x*b.z,a.x*b.y-a.y*b.x};}double L(V a){return sqrt(D(a,a));}V N(V a){return a*(1/max(L(a),1e-9));}
V rot(V v,V k,double t){return v*cos(t)+X(k,v)*sin(t)+k*(D(k,v)*(1-cos(t)));}V arc(V v,V a,V b){V c=X(a,b);double s=L(c);if(s<1e-9)return v;return rot(v,c*(1/s),atan2(s,D(a,b)));}
double ell(V p,V c,V r){V q=p-c;V a={q.x/r.x,q.y/r.y,q.z/r.z},b={a.x/r.x,a.y/r.y,a.z/r.z};double k=L(a);return k*(k-1)/max(L(b),1e-6);}
V Z(double x,double y,double z){return{x,z-.0476,-y};}
double body(V p){double d=ell(p,Z(0,.014,.605),{.182,.138,.156});d=min(d,ell(p,Z(0,.036,.435),{.134,.146,.128}));d=min(d,ell(p,Z(0,-.06,.92),{.150,.130,.140}));d=min(d,ell(p,Z(0,-.23,.86),{.06,.06,.09}));return d;}
int NE=14;struct T{V d,p;};vector<T> E;V S=Z(.138,.012,.645);const double A=.371,B=.365;V dU=N(V{.197,-.245,-.073}),dF=N(V{.005,-.282,.145}),UPD;double roll0;V bx;
V side(const vector<T>&e,V d){V s={0,0,0};for(auto&t:e)s=s+t.p*exp(9*(D(t.d,d)-1));return s;}
struct R{V t;};vector<R>tg;double twist(V u,V h){V x=arc(bx,UPD,u);return atan2(D(X(x,h),u),D(x,h));}
double pc[4];V elbowAt(const vector<T>&e,V t){V to=t-S;double d=min(max(L(to),.126),A+B-.002);V dir=N(to);V h=side(e,dir);V pole=N(h-dir*D(h,dir));double al=(A*A-B*B+d*d)/(2*d),ht=sqrt(max(A*A-al*al,0.));return S+dir*al+pole*ht;}
double cost(const vector<T>&e,bool rep=0){double c=0;int pen=0;pc[0]=pc[1]=pc[2]=pc[3]=0;double mt=0,st=0;int big=0;for(auto&g:tg){V to=g.t-S;double d=min(max(L(to),.126),A+B-.002);V dir=N(to);V h=side(e,dir);double hl=L(h);V q=h-dir*D(h,dir);double sn=L(q)/max(hl,1e-9);V pole=N(q);double al=(A*A-B*B+d*d)/(2*d),ht=sqrt(max(A*A-al*al,0.));V el=S+dir*al+pole*ht,w=S+dir*d;V u=N(el-S),hin=N(X(pole,dir));double tw=twist(u,hin);double p=0;for(double s:{.55,.7,.85,1.}){double q2=body(S+(el-S)*s)-.062;if(q2<0)p+=q2*q2;}for(double s:{.2,.4,.6,.8}){double q2=body(el+(w-el)*s)-.055;if(q2<0)p+=q2*q2;}
 c+=p*900+max(0.,fabs(tw)-1.0)*max(0.,fabs(tw)-1.0)*1.2+max(0.,.45-sn)*6; {V a1=N(X(dir,{.3,.5,.8})),a2=X(dir,a1);double j=0;for(V o:{a1,a2,a1*-1,a2*-1}){double m=L(elbowAt(e,g.t+o*.015)-el)/.015;j+=max(0.,m-2.2)*max(0.,m-2.2);}j=min(j,60.)*.05;c+=j;pc[3]+=j;}
 pc[0]+=p*900;pc[1]+=pow(max(0.,fabs(tw)-1.0),2)*1.2;pc[2]+=max(0.,.45-sn)*6; if(rep){pen+=p>1e-5;mt=max(mt,fabs(tw));st+=fabs(tw);big+=fabs(tw)>1.9;}}
 if(rep)printf("jump %.3f clip %.3f twist %.3f flat %.3f  ",pc[3]/tg.size(),pc[0]/tg.size(),pc[1]/tg.size(),pc[2]/tg.size());if(rep)printf("clipping %d%%, mean twist %.0f, max %.0f, over 110deg: %d%%\n",(int)(100*pen/tg.size()),st/tg.size()*57.3,mt*57.3,(int)(100*big/tg.size()));c/=tg.size();for(size_t i=0;i<e.size();i++){V q=e[i].p-E[i].p;c+=D(q,q)*(i==0?.6:.012);}return c;}
int main(int ac,char**av){UPD=N(V{atof(av[1]),atof(av[3]),-atof(av[2])});roll0=atof(av[4])/57.29578;bx=rot(arc(N(X(dU,dF)),dU,UPD),UPD,roll0);
 double t[14][6]={{.30,-.95,.07,.65,.10,-.75},{0,0,1,.60,-.80,0},{0,1,0,.95,0,-.30},{1,0,0,0,-.70,-.70},{-.7,0,.7,.5,-.85,.2},{-.5,.6,.6,.75,-.6,.1},{0,0,-1,.8,-.4,0},{.2,-.7,-.7,.75,0,-.6},{.7,0,-.7,.35,-.8,.2},{.7,.7,0,.4,-.4,-.8},{0,.7,.7,.85,-.45,.1},{0,-.7,.7,.8,-.3,-.5},{.7,-.7,0,.35,.25,-.9},{-.6,-.6,.5,.8,-.5,-.2}};
 if(ac>5&&atoi(av[5])){t[6][4]=.45;t[8][3]=0;t[8][4]=.5;t[8][5]=-.5;}
 for(auto&r:t)E.push_back({N({r[0],r[1],r[2]}),{r[3],r[4],r[5]}});{vector<T> E0=E;V ex[]={{.5,.5,.7},{.5,-.5,.7},{.5,.5,-.7},{.6,-.5,-.6},{0,.6,-.8},{-.5,.85,.1},{-.3,-.9,.3},{0,-1,0},{-.3,.3,.9},{-.4,-.3,-.85},{.9,.35,.2},{.9,-.35,.2}};for(V d:ex){V h=side(E0,N(d));E.push_back({N(d),N(h)*.95});}NE=E.size();}mt19937 g(ac>6?atoi(av[6]):5);normal_distribution<double>n;uniform_real_distribution<double>u;while(tg.size()<900){V d=N(V{n(g),n(g),n(g)});double r=.26+.48*u(g);if(d.z<-.88||d.x<-.88)continue;V p=S+d*r;if(body(p)<.075)continue;tg.push_back({p});}
 vector<T>best=E;double bc=cost(best,1);double sg=.35;for(int i=0;i<16000;i++){auto c=best;int k=g()%NE;c[k].p=c[k].p+V{n(g),n(g),n(g)}*(sg*(1-i/16500.));double q=cost(c);if(q<bc){bc=q;best=c;}}
 {int un=0;double tws=0;for(auto&q:tg){V to=q.t-S;double d=min(max(L(to),.126),A+B-.002);V dir=N(to),h0=N(X(dir,fabs(dir.y)<.9?V{0,1,0}:V{1,0,0}));double bp=9,bt=9;for(int k=0;k<72;k++){V pole=rot(h0,dir,k*.08727);double al=(A*A-B*B+d*d)/(2*d),ht=sqrt(max(A*A-al*al,0.));V el=S+dir*al+pole*ht,w=S+dir*d;double p=0;for(double s:{.55,.7,.85,1.}){double q2=body(S+(el-S)*s)-.062;if(q2<0)p+=q2*q2;}for(double s:{.2,.4,.6,.8}){double q2=body(el+(w-el)*s)-.055;if(q2<0)p+=q2*q2;}if(p<bp-1e-6)bp=p;}un+=bp>1e-5;}printf("unavoidable clipping %d%%\n",(int)(100*un/tg.size()));}
 cost(best,1);printf("cost %.4f\n",bc);for(auto&e:best)printf("	[Vector3(%.2f, %.2f, %.2f), Vector3(%.2f, %.2f, %.2f)],\n",e.d.x,e.d.y,e.d.z,e.p.x,e.p.y,e.p.z);}
