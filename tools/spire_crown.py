"""Black Marrow sensory organ. Bake one indexed surface in metres, relative to BASE."""
from pathlib import Path
import struct, sys
import numpy as np

def norm(v):
    return v/np.maximum(1e-8,np.linalg.norm(v,axis=-1,keepdims=True))

verts, faces = [], []
def grid(p,kind,uv,normal=None):
    rows,cols,_=p.shape
    if normal is None:
        normal=norm(np.cross(np.roll(p,-1,1)-np.roll(p,1,1),np.gradient(p,axis=0)))
    start=sum(len(a) for a in verts)
    v=np.zeros((rows,cols,10),dtype='<f')
    v[:,:,:3],v[:,:,3:6]=p,normal
    v[:,:,6]=kind
    v[:,:,7]=np.linspace(0,1,rows)[:,None]
    v[:,:,8:]=uv
    verts.append(v.reshape(-1,10))
    a=np.arange((rows-1)*cols).reshape(-1,cols)+start
    b=np.roll(a,-1,1)
    faces.append(np.stack([a,a+cols,b,b,a+cols,b+cols],-1).ravel())
def tube(path,radii,kind=0,flat=1.,sides=12,axis=(0,0,1)):
    # Centred Hermite loft with a transported oval section.
    controls=np.column_stack((path,radii))
    pts=[]
    for i in range(len(path)-1):
        a,b=controls[i:i+2]
        da=(b-controls[max(i-1,0)])*.5
        db=(controls[min(i+2,len(path)-1)]-a)*.5
        for t in [0,.25,.5,.75]:
            pts.append(a+(b-a)*t*t*(3-2*t)+t*(1-t)*((1-t)*da-t*db))
    pts=np.vstack([*pts,controls[-1]])
    rings=[]
    ang=np.arange(sides)[:,None]*(np.pi*2/sides)
    for row,d in zip(pts,norm(np.gradient(pts[:,:3],axis=0))):
        if abs(np.dot(d,axis))>.998: axis=np.eye(3)[np.argmin(abs(d))]
        u=norm(np.cross(axis,d))
        axis=np.cross(d,u)
        rings.append(row[:3]+max(.009 if kind==7 else .06,row[3])*(u*np.cos(ang)+flat*axis*np.sin(ang)))
    grid(np.array(rings),kind,np.column_stack((np.cos(ang),np.sin(ang))))
def globe(c,r,kind,tilt=0):
    a,b=np.meshgrid(np.arange(28)*np.pi/14,np.linspace(-1.569,1.569,16))
    unit=np.stack([np.cos(a)*np.cos(b),np.sin(b),-np.sin(a)*np.cos(b)],-1)
    co,si=np.cos(tilt),np.sin(tilt)
    turn=np.array([[co,si,0],[-si,co,0],[0,0,1]])
    grid(c+(unit*r)@turn,kind,unit[:,:,:2],norm((unit/r)@turn))

# Six receptors in a three-tier terminal organ. The two attacking
# stingers stay separate, allowing the game to animate them independently.
tube([(0,422,30),(-8,489,41),(-17,534,71),(-9,562,102),(-4,583,129),(0,596,146)],
     [41,24,16,14,16,21],1,.89,24)
tube([(0,550,157),(0,578,151),(0,605,145),(0,631,134),(-4,649,118),(-5,670,97)],
     [.1,21,32,32,20,.1],4,.81,28)
for sign in [-1,1]:
    for j in range(3):
        r=9.2+1.42*j+.73*sign
        y=579+23*j+sign*(2+j)
        z=169-5*j
        x=sign*(10.7+2.31*j)-.61*j
        # Recessed sensory vesicle, undercut lower socket and swept plates.
        globe((x,y,z-4),(r*1.51,r*1.32,r*1.15),4,sign*.49)
        globe((x,y,z+1),(r*1.24,r*.92,r*.87),5+j+(3 if sign>0 else 0),sign*.49)
        tube([(sign*.64,y-5,z+4),(x*.77,y+6,z+9),(x*1.66,y+13,z+4),
              (x*2.07,y+20,z-11),(x*2.41,y+30,z-39),(x*2.33,y+37,z-69)],
             [.25,4.3,6.2,7.6,4.9,.07],0,.91,12)
        tube([(x*.41,y-11,z+4),(x*1.27,y-6,z+6),(x*1.99,y+1,z-4),
              (x*2.15,y+8,z-25),(x*2.32,y+15,z-51)],
             [.3,2.,4.,3.4,.05],0,.8,10)
    tube([(sign*6,565,161),(sign*16,580,154),(sign*27,617,139),(sign*23,645,112),(sign*15,676,61)],
         [3,9,12,9,.08],0,.57,14)
    tube([(sign*11,602,136),(sign*21,577,160),(sign*16,556,172),(sign*8,537,167)],
         [6,5,3,.06],0,.68,12)
    for j in range(5):
        y=481+17*j
        z=43+15*j
        tube([(0,y-12,z),(sign*15-8,y+6,z-12),(sign*24-9,y+16,z-26),(sign*30-10,y+28,z-44)],
             [7,6,4,.1],0,.75,10)
    # Restrain the secondary lashes to the crown. Only the two long arms strike.
    for j in range(3):
        h=[528,501,484][j]
        w=[115,163,215][j]
        z=[-31,44,3][j]
        def arc(x,y,d): return (sign*x,y+sign*7,d+z)
        path=[arc(13,449,0),arc(w*.36,477,16),arc(w*.56,h,12),arc(.72*w,h+6,3),
              arc(.88*w,h-25,41),arc(w,h-63,74),arc(w*1.01,h-85,99),arc(w*.96,h-104,107)]
        tube(path,[10,6,4,3,2.6,4.1,2.7,.06],3,.89,10)
for j in range(18):
    a=j*np.pi/9
    def polar(r,h,offset=0): return (np.sin(a+offset)*r,h,np.cos(a+offset)*r)
    tube([polar(7,464),polar(42,478,.26),polar(69,455,.28),polar(98,419,.38),polar(130,371,.51)],
         [6,5,4,3,.12],1,.89,8)
    tube([polar(142,76),polar(186,43,.045),polar(214,16,.027),polar(249,-11,-.14)],
         [15,12,7,.09],1,1,10)
def export(name):
    v=np.vstack(verts)
    idx=np.concatenate(faces).astype('<i')
    assert np.isfinite(v).all()
    dest=Path(sys.argv[1]) if len(sys.argv)>1 else Path(__file__).resolve().parents[1]/'data/zones'
    with (dest/('hive_spire_'+name+'.bin')).open('wb') as f:
        f.write(struct.pack('<II',len(v),len(idx)))
        for a in (v[:,:3],v[:,3:6],v[:,6:8],v[:,8:],idx):
            f.write(a.tobytes())
    print(name,len(v),'vertices',len(idx)//3,'triangles')
    verts.clear()
    faces.clear()

export('crown')
# Squid club. The broad adhesive face is +Y, the socket runs along +Z.
# A thin web spans the two outside keels. Suckers have actual recessed
# throats and rolled rims, each large sucker carrying a recurved barb.
tube([(0,0,-1.2),(0,0,-.22),(0,0,.55),(0,0,1.58),(0,0,2.58),
      (0,.05,3.26),(0,.15,3.77),(0,.22,4.02)],
     [.85,1.,1.41,1.9,1.76,1.32,.83,.055],1,.41,36,(0,1,0))
tube([(0,0,-1.62),(0,0,-.71),(0,-.13,.3),(0,-.36,1.71),(0,-.19,3.15),(0,.11,3.87)],
     [.7,.89,.89,.76,.51,.06],1,.92,22,(0,1,0))

def sucker(cx,cy,cz,r,sign):
    a=np.arange(20)*np.pi*.1
    ring=np.stack([np.cos(a),np.zeros_like(a),-np.sin(a)],-1)
    base=np.array([cx,cy,cz])
    profile=[(.84,-.66),(.98,-.18),(1,.16),(.93,.29),(.82,.33),(.69,.26),
             (.60,.14),(.45,.02),(.34,.025),(.26,.1),(.17,.08),(.012,-.1)]
    cup=np.array([base+r*(ring*rad+[0,y,0]) for rad,y in profile])
    grid(cup,2,ring[:,[0,2]])
    if r<.32: return
    # Hook projects above the lip then curls back towards the socket.
    path=np.array([(0,0,-.02),(.07,.5,.2),(.13,.99,.2),(.06,1.36,.01),
                   (-.12,1.54,-.42),(-.32,1.48,-.93),(-.48,1.26,-1.26)])
    turn=1. if cz<2.4 else -.84
    size=.88+.21*np.cos(cz*5+sign*2.)
    path[:,0]+=.16*np.sin(cz*6.+sign)*path[:,1]**2
    path=base+path*[r*sign,r*size,r*turn*size]
    tube(path,r*np.array([.33,.36,.31,.245,.175,.082,.014]),7,.81,10,(1,0,0))
    # A short back-facing spur under the terminal crook.
    shank=path[4]*.44+path[5]*.56
    tube([shank,shank+[.08*r*sign,-.17*r,.14*r*turn],shank+[.18*r*sign,-.34*r,.37*r*turn]],
         [.12*r,.086*r,.009],7,.8,8,(1,0,0))
for sign in [-1,1]:
    def side(x,y,z): return (sign*x,y,z)
    tube([side(.51,-.38,-.88),side(.88,-.21,-.06),side(1.42,-.04,.64),
          side(1.94,.04,1.74),side(1.81,.18,2.62),side(1.36,.27,3.36),
          side(.77,.4,3.81),side(.46,.49,3.93)],[.18,.24,.23,.27,.24,.22,.14,.02],3,.87,14,(0,1,0))
    for idx,(z,w,y,r) in enumerate([(.26,.4,.52,.33),(1.04,.51,.67,.45),
                                     (1.99,.55,.76,.51),(2.93,.46,.67,.42),(3.59,.32,.59,.26)]):
        sucker(sign*w,y,z+.054*sign,r*(.96+.05*np.sin(idx*3+sign)),sign)
    for i in range(7):
        z=.65+i*.4
        b=np.sin((z-.2)*.87)
        sucker(sign*(.93+.41*b),.39+.21*b,z,.159+.04*b+.026*np.cos(i*4+sign),sign)
    for k in range(3):
        x=.23+.34*k
        tube([side(.14,-.67,-.66),side(x*.6,-.73,.54),side(x,-.98+.16*k,1.53),
              side(x*.94,-.86+.12*k,2.36),side(.42*x,-.32,3.44)],
             [.072,.12,.17,.13,.02],3,.85,9,(0,1,0))
export('grip')
