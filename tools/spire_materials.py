"""Seamless material layers and indirect light for Black Marrow. No source images."""
import numpy as np
from scipy import ndimage as nd
from scipy.spatial import cKDTree
import math,struct

SIZE=1024
def sat(a):
    return np.clip(a,0.,1.)

def layers():
    # Build periodic geologic fractures, fibrous cuticle and soft membranes.
    rng=np.random.default_rng(9781)
    y,x=np.mgrid[:SIZE,:SIZE].astype('f')/SIZE
    def noise(w,h=None):
        grids=rng.standard_normal((h or w,w),dtype='f')
        return nd.map_coordinates(grids,[y*grids.shape[0],x*w],mode='grid-wrap',order=3)
    def warp(a,u,v):
        return nd.map_coordinates(a,[v*SIZE,u*SIZE],mode='grid-wrap',order=1)
    def cells(u,v,n):
        pts=(rng.random((n*n,2))+np.indices((n,n)).reshape(2,-1).T)/n
        d,i=cKDTree(pts,boxsize=1.).query(np.stack([u%1.,v%1.],-1),2)
        return (d[:,:,1]-d[:,:,0])*n,rng.random(n*n)[i[:,:,0]]
    def pack(z,colour,mask):
        g=[(np.roll(z,1,i)-np.roll(z,-1,i))*.5 for i in (1,0)]
        den=np.sqrt(1+g[0]**2+g[1]**2)
        return (sat(np.dstack([.5+.5*g[0]/den,.5+.5*g[1]/den,colour,mask]))*255+.5).astype('u1').tobytes()
    drift=.53*noise(4)+.34*noise(9)+.2*noise(21)+.085*noise(46)
    flake=.5*noise(38)+.33*noise(95)+.21*noise(215)+.14*noise(476)
    dust=rng.standard_normal(x.shape,dtype='f')
    u=x+.041*drift+.003*flake
    v=y+.028*noise(5)+.009*noise(13)+.002*flake
    d,t=cells(u,v,9)
    fracture=np.exp(-24*d)
    edge=np.exp(-13*abs(d-.078))
    lamina=warp(noise(12,116)*.52+noise(42,316)*.33,u,v)
    salt=nd.gaussian_filter(sat((flake+drift*.34-.80)*3),1,mode='wrap')
    bright=.47+.13*drift+.16*flake+.055*dust+.08*lamina+.24*(t-.5)-.27*fracture+.085*edge+.105*salt
    yield pack(2.6*flake+.2*dust+1.2*lamina-4.6*fracture+1.2*edge+salt,bright,.67+.19*flake+.16*salt-.45*fracture)
    # Cuticle scales with ridged lips, growth striations and pitting.
    seams,t=cells(u,y+.024*drift+.006*noise(13)+.001*flake,15)
    split=np.exp(-16*seams)
    lip=np.exp(-12*abs(seams-.13))
    fibres=warp(.54*noise(245,9)+.27*noise(490,43)+.25*noise(92,17),u,v)
    pore=sat((noise(181)+.4*flake-1.12)*1.52)
    shell=.48+.15*drift+.1*flake+.16*fibres-.25*split+.15*lip-.16*pore+.145*(t-.5)
    yield pack(1.6*fibres+.93*flake-4*split+1.6*lip-1.85*pore+.13*dust,shell,.47+.28*drift+.23*lip-.3*split+.12*fibres)
    # Branching capillaries and lamellar folds share their displacement.
    line,vary=cells(x+.05*noise(5)+.014*noise(13)+.003*flake,v,6)
    nerve=np.exp(-28*line)*(.65+.35*sat(.6+drift))
    branches=np.exp(-43*seams)*sat(.5-drift)
    pore=warp(noise(74,105),u,v)
    folds=warp(noise(57,6)+.35*noise(114,11),u+.038*noise(4),v)
    yield pack(2.3*folds+.54*fibres+.7*pore+3.4*nerve+1.8*branches,
               .50+.14*drift+.14*folds+.08*fibres+.07*pore-.22*nerve+.1*(vary-.5),
               .12+.76*nerve+.55*branches+.11*sat(folds))


def ambient(p,ix,n):
    """Cosine weighted accessibility from a sphere of orthographic depth maps."""
    size=200
    rng=np.random.default_rng(96)
    a,b,c=p[ix].transpose(1,0,2)
    weight=np.linalg.norm(np.cross(b-a,c-a),axis=1)
    pick=rng.choice(len(ix),size*size*3,p=weight/weight.sum())
    u,v=rng.random((2,len(pick),1),dtype='f')
    u=np.sqrt(u)
    points=(1-u)*a[pick]+u*((1-v)*b[pick]+v*c[pick])
    scale=size/np.linalg.norm(np.ptp(p,axis=0))
    origin=(p.min(0)+p.max(0))*.5
    pos=(np.concatenate([p,points])-origin)*scale
    total=np.zeros(len(p))
    lit=total.copy()
    for j in range(32):
        y=(j+.5)/16.-1.
        a=j*2.399963
        d=np.array([math.cos(a),0.,math.sin(a)])
        axis=np.cross([0.,1.,0.],d)
        ray=d*math.sqrt(1.-y*y)+[0.,y,0.]
        view=pos@np.stack([axis,np.cross(ray,axis),ray],1).astype('f')
        x,z=(view[:,:2]+size*.5+2).astype('i').T
        depth=np.full((size+4,size+4),-size,dtype='f')
        np.maximum.at(depth,(x,z),view[:,2])
        closest=nd.maximum_filter(depth,size=3)[x[:len(p)],z[:len(p)]]
        cosine=np.maximum(n@ray,0.)
        lit+=cosine*sat((3.1+view[:len(p),2]-closest)*.64)
        total+=cosine
    return sat(lit/np.maximum(total,.01))


def contacts(layout):
    """One channel per height band. Use stable props so destroyed defences leave no imprint."""
    fields=np.zeros((SIZE,SIZE,4),'f')
    def stain(ch,origin,span,at,axis,rx,rz,strength):
        centre=(np.asarray(at)-origin)*SIZE/span+SIZE*.5
        rad=math.ceil(max(rx,rz)*1.65*SIZE/span)
        left,top=np.maximum(centre.astype(int)-rad,0)
        right,bottom=np.minimum(centre.astype(int)+rad,SIZE)
        z,x=np.mgrid[top:bottom,left:right]
        dx,dz=(x+.5-centre[0])*span/SIZE,(z+.5-centre[1])*span/SIZE
        u=(dx*axis[0]+dz*axis[1])/rx
        v=(dz*axis[0]-dx*axis[1])/rz
        f=fields[top:bottom,left:right,ch]
        f[:]=1-(1-f)*(1-sat(1.22-.63*(u*u+v*v))**2*strength)
    for b in layout['surface_burrows']:
        x,y,z=b['p']
        axis=(np.array(b['p'])-b['q'])[[0,2]]
        axis/=np.linalg.norm(axis)
        side=np.array([-axis[1],axis[0]])
        w=b['width']
        for s in (-1,1):
            stain(0,[0,0],4096,[x,z]+s*side*w*1.47-axis*6,axis,1.17*w,.69*w,.94)
            stain(0,[0,0],4096,[x,z]+s*side*w*1.88+axis*w*.23,axis,.5*w,.48*w,.74)
        stain(0,[0,0],4096,[x,z]-axis*w*.86,axis,1.42*w,1.42*w,.71)
    for prop in layout['props']:
        k=prop['m']
        if k in ('pustules','turret'):
            continue
        x,y,z=prop['o']
        u=np.array(prop['x'])[[0,2]]
        sc=np.linalg.norm(u)
        axis=u/sc
        slot,origin,span=(1,[0,-2000],960) if y>-800 else ((2,[930,-2000],960) if y>-1500 else (3,[0,-95],1536))
        if k=='conveyor':
            for t in range(-180,181,40):
                stain(slot,origin,span,[x,z]+t*u,axis,sc*45,sc*37,.79)
        else:
            stain(slot,origin,span,[x,z],axis,sc*107,sc*110,.93)
    stain(3,[0,-95],1536,[0,-95],[1,0],260,260,.99)
    return (255*sat(fields)).astype('u1').tobytes()


def write(out,layout):
    out.write(struct.pack('<I',SIZE))
    for layer in layers():
        out.write(layer)
    out.write(contacts(layout))
