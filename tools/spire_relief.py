"""Bake three seamless tangent-space wall reliefs. Uses no external textures."""
from pathlib import Path
import numpy as np

N = 1024
y, x = np.mgrid[:N,:N].astype(np.float32)/N
tau = 2*np.pi
rng = np.random.default_rng(6792)
def rough(nx, ny):
    a = rng.normal(size=(ny,nx)).astype('f')
    u,v=x*nx,y*ny
    i,j=u.astype(int),v.astype(int)
    u,v=(1-np.cos(np.pi*(u-i)))/2,(1-np.cos(np.pi*(v-j)))/2
    def row(j):
        return a[j%ny,i]*(1-u)+a[j%ny,(i+1)%nx]*u
    return row(j)*(1-v)+row(j+1)*v

def ridge(d,w):
    return np.exp(-np.square(d/w))
def bake(h,tone,glow,k):
    a,b=[(np.roll(h,1,i)-np.roll(h,-1,i))*k for i in [1,0]]
    inv=.485/np.sqrt(1+a*a+b*b)
    return np.uint8(255*np.clip(np.stack([.5+a*inv,.5+b*inv,tone,glow],-1),0,1))
def earth():
    swale=rough(4,4)
    bend=y+.028*swale+.009*rough(12,9)+.002*rough(36,28)
    strata=np.sin(bend*9*tau+.81*np.cos(5*tau*bend))
    grit=rough(92,81)*.31+rough(187,204)*.18+rough(413,431)*.1
    clod=rough(35,52)*.42+rough(11,18)*.58
    # Broken dragged grooves cross subtly folded sediment beds.
    rake=x+.17*np.sin(tau*y)+.013*rough(7,4)
    scratches=ridge(np.sin(tau*24*rake),.38)*np.clip(rough(18,9),0,1)
    seam=ridge(strata+.73,.17)
    h=.39*strata-.24*seam+clod+.43*grit-.47*scratches
    return bake(h,.52+.14*h+.096*grit+.061*swale,np.clip(.53+clod*.56,0,1),2.)
def chambers():
    warp=rough(6,6)
    u=3*x+.013*warp+.019*np.sin(y*tau*2)
    v=2*y+.021*rough(5,3)+.053*np.sin(x*tau*2)
    a=np.abs((u+.5)%1-.5)
    b=(v+.5)%1-.5
    # An arched sheath, central suspended ganglion, then a fan of ventral ribs.
    d=np.sqrt((a/.325)**2+(np.maximum(b+.095,0)/.493)**2)
    rim=1.28*ridge(d-.93,.097)+.51*ridge(d-.725,.04)+.34*ridge(d-1.08,.041)
    window=np.clip((.49-np.abs(b))*15,0,1)
    channel=np.clip((a-.29)*17,0,1)
    bow=(b-.88*np.square((.5-a)*2.)+.012*warp)*10
    ribs=ridge((bow+.5)%1-.47,.218)*channel
    nucleus=np.sqrt((a/.145)**2+((b-.11)/.196)**2)
    cord=ridge((a-.066-.012*np.cos(31*b)),.015)*np.clip((.05-b)*10,0,1)
    strands=.5+.5*np.cos(168*a+4*b+warp)
    cradle=.61*ridge(nucleus-1,.13)+.86*ridge(nucleus,.75)+.52*cord
    h=(rim+cradle+ribs+.12*strands-.34*ridge(d-.51,.18))*window+.024*rough(160,180)
    return bake(h,.16+.43*h+.04*warp,(.22*rim+.46*ribs+.68*cord+.43*ridge(nucleus-.71,.25))*window,4.)

def ducts():
    # Long muscular panels with wrinkled folds between raised double seams.
    bend=rough(7,6)
    u=x+.004*bend+.006*np.sin(y*tau*2+x*tau)+.0013*rough(22,21)
    v=y+.004*rough(13,10)
    d=np.abs((u*4+.5)%1-.5)
    rim=ridge(d-.049,.031)+.38*ridge(d-.104,.016)-.56*ridge(d,.022)
    vein=ridge(d-.05,.012)*np.clip(.48+.33*bend,0,1)
    pleat=np.sin(84*tau*(v+.002*rough(13,35)+.019*np.cos(4*tau*u)))
    f=.065*pleat+.061*rough(21,193)+.039*rough(130,337)
    bed=.27*rough(13,10)+.12*rough(60,63)
    h=.93*rim+bed*.55+f
    # Paired pores with folded lips and recessed centres at varied heights.
    for i in range(4):
        for j in range(5):
            a=(i+rng.uniform(.22,.78))*.25
            b=(j+rng.uniform(.13,.87))*.2
            r=rng.uniform(.011,.037)
            dx=(u-a+.5)%1-.5
            dy=(v-b+.5)%1-.5
            dist=np.hypot(dx+.16*dy,dy*rng.uniform(.6,1.1))/r
            lip=ridge(dist-1,.117)+.39*ridge(dist-1.38,.105)
            h+=.64*lip-.98*ridge(dist,.78)
            vein+=lip*.41
    return bake(h,.39+.34*h+.11*bed+f*.55,vein,4.6)

if __name__=='__main__':
    import sys
    dest=Path(sys.argv[1]) if len(sys.argv)>1 else Path(__file__).resolve().parents[1]/'data/zones'
    (dest/'hive_spire_relief.bin').write_bytes(earth().tobytes()+chambers().tobytes()+ducts().tobytes())
