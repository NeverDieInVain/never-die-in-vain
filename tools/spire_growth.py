"""Build Hive Spire's own chitin, muscle and brood meshes. Y up, metres."""
from pathlib import Path
import math, struct, json
import spire_materials as materials
import numpy as np

TAU = math.tau
STONE, HIDE, LIVE, SHELL, NERVE = range(5)


def around(a):
    return np.array([math.cos(a),0.,math.sin(a)])


UP = np.array([0.,1.,0.])


class Growth:
    def __init__(self, low=False):
        self.low = low
        self.motion = 0
        self.v,self.uv,self.i = [],[],[]

    def tube(self, path, sizes, mat, sides=12, axis=None, pleats=0):
        # Parallel transport along a tapered stem, rib, horn or vessel.
        path=np.array(path,dtype=float)
        steps=len(path)
        n=max(4,sides//2) if self.low else sides
        base=len(self.v)
        for j,p in enumerate(path):
            d=path[min(steps-1,j+1)]-path[max(0,j-1)]
            d/=np.linalg.norm(d)
            if axis is None:
                axis=np.array([1.,0.,0.]) if abs(d[0])<.89 else UP
            b=np.cross(d,axis)
            b/=np.linalg.norm(b)
            axis=np.cross(b,d)
            r=sizes[j]
            x,z=r if isinstance(r,tuple) else (r,r)
            for k in range(n):
                a=TAU*k/n
                scale=1.+.073*math.cos(pleats*a+.39*j) if pleats else 1.
                self.v.append(p+(axis*(x*math.cos(a))+b*(z*math.sin(a)))*scale)
                self.uv.append([mat,2*self.motion+j/(steps-1)])
                if j:
                    q=base+j*n+k
                    t=base+j*n+(k+1)%n
                    self.i.extend([(q-n,q,t),(t,t-n,q-n)])

    def bulb(self,p,w,h,mat,sides=18):
        steps=5 if self.low else 10
        ang=np.linspace(-1.559,1.559,steps)
        self.tube([p+UP*h*math.sin(a) for a in ang],[w*math.cos(a) for a in ang],mat,sides,pleats=5)

    def petal(self,p,a,w,h,reach,mat=SHELL):
        # Broken diamond section with a swept, hooked tip.
        d=around(a)
        h*=1.+.15*math.sin(a*17.42+h)
        reach*=1.+.17*math.sin(a*9.33)
        self.tube([p,p+UP*h*.29+d*reach*.08,p+UP*h*.68+d*reach*.48,
                   p+UP*h*.89+d*reach*.93,p+UP*h+d*reach],
                  [(w*.63,w*.46),(w,w*.57),(w*.94,w*.36),(w*.5,w*.23),.012*w],
                  mat,9,axis=around(a+TAU*.25))

    def whorl(self,p,r,h,count,reach,phase=0.,mat=SHELL):
        for j in range(count):
            a=phase+TAU*j/count
            self.petal(p+r*around(a),a,r*3.53/count,h*(1+.09*math.sin(a*3)),reach,mat)

    def roots(self,r,h,count):
        # Fluted buttresses fork into the host rock. Their tips sink below
        # the floor and stay close to the primary hull.
        for j in range(count):
            a=TAU*j/count+.12*math.sin(j*4)
            reach=r*(1.24+.21*math.cos(j*7.713))
            lift=h*(1.+.27*math.sin(j*3.54))
            path=[around(a+offset)*dist+UP*y for offset,dist,y in [
                (-.29,.61*r,lift),(-.17,.85*r,.71*lift),(-.09,.98*r,.41*lift),
                (.0,1.08*r,.19*lift),(.13,reach,.105*lift),(.22,reach*1.14,-.23*lift)]]
            self.tube(path,[.077*r,.14*r,.182*r,.164*r,.10*r,.035*r],HIDE if j%3 else SHELL,7,pleats=3)
            if j%2 and not self.low:
                self.tube(path[1:3]+[around(a-.22)*reach+UP*h*.09,around(a-.3)*reach*1.22-UP*h*.16],
                          [.046*r,.072*r,.055*r,.02*r],SHELL,6)

    def crusher(self):
        self.roots(58,42,19)
        self.bulb(UP*19,62,35,HIDE)
        self.whorl(UP*-2,52,52,12,24)
        self.tube([[0,0,-42],[0,42,-49],[0,80,-33],[0,93,1],[0,89,32]],
                  [52,48,51,54,47],HIDE,40,pleats=10)
        # Asymmetric back-swept ribs wrap around a recessed maw. Dark inner
        # palate, hooked secondary mandibles, and capillaries around the hinge.
        p=np.array([0,82,0.])
        self.tube([p+[0,0,z] for z in [12,30,37,42,46]], [40,49,38,23,4],HIDE,32,pleats=11)
        for j in range(17):
            a=TAU*j/17+.047*math.sin(j*3.7)
            def tooth(r,z,b=0.):
                return p+np.array([math.cos(a+b)*r,math.sin(a+b)*r*1.08,z])
            curl=math.sin(j*8.3)
            l=9*curl
            self.motion=1  # hinged outer plate
            self.tube([tooth(r,z,b) for r,z,b in [(34,-44,-.21),(51,-6,-.14),(52,29,-.05),
                    (47,48,.03),(43,60+l*.55,.088),(34+l*.6,66+l,.135),(27+l*.47,65+l,.17)]],
                    [9,13,12,10,7,4,.38],SHELL,12,pleats=4)
            self.motion=2  # counter-rotating teeth
            self.tube([tooth(r,z,b) for r,z,b in [(42,24,.02),(35,34,.12),(28,44,.21),
                    (19,52+l*.5,.34),(9+l*.46,54+l*.4,.42)]],[7,9,7,3,.22],STONE,9)
            self.motion=3  # inner tendons
            self.tube([tooth(41,6,.09),tooth(48,21,.12),tooth(43,40,.20),
                       tooth(32,47,.25),tooth(21,47,.36),tooth(9,47,.54)],
                       [1.3,2.6,2.1,1.6,1.4,.27],NERVE if j%3==0 else LIVE,7)
        self.motion=0
        for s in (-1,1):
            for j in range(5):
                x=s*(24+j*7)
                self.tube([[x,82,-21],[x*1.1,54,3],[x*1.24,32,28],[x*1.3,17,50],[x*.9,6,88-j*9],[x*.63,-9,117-j*10]],
                          [7,10,10,10,7,1],SHELL if j%2 else HIDE,10)
                self.tube([[x,80,-23],[x*1.42,51,-5],[x*1.62,21,14],[x*1.96,-7,39-j*14]],
                          [6,9,13,6],HIDE,8)
        for j in range(8):
            a=j*2.4
            self.bulb([45*math.sin(a),31+13*math.cos(a),22],11,15,HIDE,10)

    def conveyor(self):
        self.motion=4
        self.tube([[-205,0,0],[-90,5,0],[30,9,0],[138,14,0],[204,6,0]],
                  [12,18,20,22,11],HIDE,14)
        for s in (-1,1):
            self.tube([[-204,9,s*6],[-70,13,s*12],[80,20,s*14],[200,21,s*10]],
                      [2,4,4,2],NERVE,8)
        for j in range(20):
            x=j*19.7-190
            y=11+j*.58+1.55*math.sin(j)
            self.bulb(np.array([x,y+1,0.]),10,11,LIVE,10)
            for s in [-1,1]:
                a=math.sin(j*7.7+s)
                reach=6+a*4
                self.tube([[x-7,-7,s*25],[x-8,y*.44,s*(22+a*3)],[x-5,y*.85,s*21],
                           [x,y+6,s*17],[x+7,y+10+a*3,s*reach],[x+13,y+8+a*2,s*(reach-3)]],
                           [9,11,9,7,3,.52],SHELL if j%4 else HIDE,9)
                if j%2==0:
                    self.tube([[x+4,y,s*19],[x+5,y*.68,s*23],[x+8,6,s*29],[x+19,-3,s*40]],
                               [3,4,3,1],HIDE,7)

        # Six packets form a closed sequence. The local frame is recovered
        # from the tag on the GPU at both distances, without extra scene nodes.
        for j in range(6):
            self.motion=10+j
            origin=np.array([175.-j*70,49.,0.])
            self.bulb(origin,12.5,10.8,LIVE,12)
            for k in range(3):
                a=k*TAU/3+j*.7
                anchor=origin+around(a)*8.
                self.bulb(anchor,6.,7.2,HIDE if k==1 else NERVE,8)

    def cluster(self,small):
        r=16 if small else 62
        h=33 if small else 150
        self.bulb(UP*h*.15,r*.88,h*.24,HIDE)
        if not small:
            self.roots(r,h*.44,18)
        for j in range(7):
            a=j*TAU/6
            m=1. if j==6 else .51+.23*(.5+.5*math.sin(a*2.4))
            p=around(a)*(0 if j==6 else r*.66)
            self.motion=6 if small else 5
            self.bulb(p+UP*h*m*.5,r*(.35 if j<6 else .44),h*.49*m,LIVE)
            self.motion=0
            self.whorl(p-UP*.05*h,r*.302,h*m*(.78 if small else .63),5,r*.13,a)
            if not small:
                for k in range(3):
                    offset=a+k*2.094
                    path=[p+around(offset+.71*t)*r*w+UP*h*m*t for t,w in
                          [(.23,.29),(.44,.37),(.62,.36),(.77,.32),(.90,.22),(.976,.07)]]
                    self.tube(path,[4.9,4.4,3.6,2.4,1.4,.25],SHELL if k else HIDE,8)
        self.whorl(UP*0,r*.88,h*(.48 if small else .36),9,r*.18,.2,STONE)

    def turret(self):
        self.bulb(UP*4,15,8,HIDE)
        self.motion=6
        self.bulb(UP*13,10,10,LIVE)
        self.motion=0
        self.whorl(UP*-2,14,16,11,5,0.,STONE)
        self.whorl(UP*5,10,20,9,1,.25)
        self.whorl(UP*16,6,9,7,5,.1,HIDE)

    def organ(self,kind):
        h={"lattice":188,"conduits":162,"tower":201}[kind]
        self.roots(60,58,12)
        self.bulb(UP*12,61,33,HIDE)
        self.motion=7
        self.bulb(UP*h*.46,22,h*.48,LIVE)
        for j in range(10):
            a=TAU*j/10
            path=[]
            for k in range(11):
                t=k/10
                twist=[1,-1][j%2]*1.62*t if kind=="lattice" else .67*t
                r=57-32*t+8*math.cos(11*t)
                if kind=="conduits":
                    r+=.31*h*t*t
                path.append(around(a+twist)*r+UP*(t*h*(.93+.08*math.sin(a*3))-3))
            self.tube(path,[15,14,10,7,8,9,7,6,7,6,1],SHELL if j%2 else HIDE,10)
        for i in range(5 if kind=="tower" else 2):
            self.whorl(UP*i*30,51-5*i,56,11,22,i*.31)

    def cocoon(self):
        # Bilateral, corrugated hemispheres inside a fine protective collar.
        for s in (-1,1):
            p=np.array([.028*s,0.,0.])
            self.bulb(p,.042,.069,LIVE,20)
            if not self.low:
                for k in range(7):
                    y=(k-3)*.016
                    w=.042*math.sqrt(1-(y/.072)**2)
                    path=[p+around(t)*w+UP*(y+.008*math.sin(3*t+k*.47)+.004*math.sin(6*t+k)) for t in np.linspace(0,TAU,13)]
                    self.tube(path,[.0033]*len(path),LIVE if k%3 else NERVE,4)
        self.whorl(-UP*.081,.035,.046,7,.037,.3,HIDE)
        self.tube([[0,.054,0],[0,.092,0],[.011,.133,0],[0,.2,0]],[.022,.014,.006,.004],HIDE,7)
        self.tube([[0,-.057,0],[0,-.098,0],[.005,-.16,0],[0,-.26,0]],[.016,.01,.004,.001],NERVE,6)

    def mouth(self):
        self.motion=8
        # The roof grows INTO the wall in broken sections, leaving the
        # walking surface and the middle of the exit free.
        def at(a,depth,r=1.):
            r*=1.+.041*math.sin(a*7+depth*3)+.029*math.cos(a*11-depth)
            return np.array([math.cos(a)*r+.05*depth,.125+r*1.34*math.sin(a),depth+.089*math.sin(a*5)])
        for k in range(5):
            depth=-1.61+k*.31
            for s in [-1,1]:
                end=1.39+.22*math.sin(k*2.47+s)
                pts=[at(a if s==1 else math.pi-a,depth+.12*math.sin(a*4+k),.89+.051*k)
                     for a in np.linspace(-.31,end,15)]
                self.tube(pts,[.044+.13*math.sin(t*math.pi)**.48 for t in np.linspace(0,1,len(pts))],
                          HIDE if k%2 else SHELL,10,pleats=5)
                if k in (1,3):
                    self.tube([q*[.875,.866,1.]+[0,0,.056] for q in pts],
                              [.005+.028*math.sin(t*math.pi) for t in np.linspace(0,1,len(pts))],LIVE,7)
        for j in range(22):
            a=math.pi*(j+.3)/22
            r=1.+.085*math.sin(j*2.27)
            self.tube([at(a-.09,-.9,1.43),at(a-.09,-.64,1.36),at(a-.04,-.42,1.22),
                       at(a,-.27,r*1.09),at(a+.031,-.21+.17*math.cos(j*2.4),r*.965)],
                      [(.17,.23),(.21,.27),(.217,.23),(.142,.11),(.012,.009)],
                      STONE if j%3 else SHELL,10,pleats=3)
        for s in [-1,1]:
            for j in range(7):
                h=.44+.43*math.cos(1.1*j)-.04*j
                self.tube([[s*(1.6+.091*j),-.32,-.86+.16*j],
                           [s*(1.43+.056*j),.04,-.68+.17*j],
                           [s*(1.23+.06*j),.18+abs(h)*.47,-.51+.15*j],
                           [s*(1.05+.064*j),.25+abs(h)*.64,-.41+.151*j]],
                           [.29,.28,.19,.02],STONE,9,pleats=4)

    def write(self,out,key):
        p=np.array(self.v,dtype='<f4')
        ix=np.array(self.i,dtype='<u4')
        # Continuous displacement in object space preserves the LOD silhouette.
        small=key.startswith("cocoon")
        y=p[:,1]
        scale=.002 if small else (.049 if key.startswith("mouth") else (1.28 if np.ptp(y)>70 else .51))
        q=p/(scale*4.)
        p+=scale*(.71*np.sin(q[:,[2,0,1]]+.43*q)+.32*np.sin(q[:,[1,2,0]]*2.35-.83*q))
        a,b,c=p[ix].transpose(1,0,2)
        face=np.cross(c-a,b-a)
        n=np.zeros_like(p)
        for j in range(3):
            np.add.at(n,ix[:,j],face)
        n/=np.maximum(np.linalg.norm(n,axis=1,keepdims=True),1.e-12)
        ao=materials.ambient(p,ix,n)
        uv=np.asarray(self.uv,dtype='<f4')
        # Store accessibility with the tag. The shader decodes it per vertex.
        # Hide baked cavities on the moving packets, never a static shadow
        # on the bank underneath the packets' arbitrary rest positions.
        if key.startswith("conveyor"):
            ao[uv[:,1]>=20]=.86
        uv[:,0]+=.44*ao
        out.write(struct.pack('<III',len(key),len(p),ix.size)+key.encode())
        out.write(p.tobytes()+n.tobytes()+uv.tobytes()+ix.tobytes())


def build(zone,layout=None):
    names=['crusher','conveyor','vats','pustules','turret','lattice','tower','conduits','cocoon','mouth']
    if layout is None:
        layout=json.loads((zone/'hive_spire_layout.json').read_bytes())
    target=zone/'hive_spire_growth.bin'
    tmp=target.with_suffix('.tmp')
    with tmp.open('wb') as out:
        out.write(struct.pack('<4sI',b'HSG2',len(names)*2+1))
        materials.write(out,layout)
        for name in names:
            for lod in range(2):
                m=Growth(bool(lod))
                if name in ('lattice','tower','conduits'):
                    m.organ(name)
                elif name in ('vats','pustules'):
                    m.cluster(name=='pustules')
                else:
                    getattr(m,name)()
                m.write(out,name+'_lod'+str(lod))
        # A capsule covers just a few pixels beyond 26 m at cockpit FOV.
        m=Growth()
        m.tube([-UP*.08,-UP*.022,UP*.038,UP*.076],[.004,.074,.064,.004],LIVE,5)
        m.write(out,'cocoon_lod2')
    tmp.replace(target)


if __name__=='__main__':
    build(Path(__file__).resolve().parents[1]/'data/zones')
