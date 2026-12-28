"""Hive Spire surface. World coordinates in metres. Positive is open air."""
import math
import numpy as np

# Cliff centre, bearing of exposed face from south, bore width radius.
# The main four entrances and the centreline of the landing shelf stay open.
FACES = [
    (-345,1285,32,32), (402,1322,-31,36), (904,1696,118,29),
    (-1325,1680,-119,34), (-1420,780,40,36), (1390,513,-28,29),
    (-1095,-530,-111,33), (1325,-706,80,32), (-1655,-1313,12,31),
    (896,-1470,89,30), (-408,-1265,-138,38), (563,-532,42,31)
]

# Teeth close to the monument and fallen plates across the basin.
# Each fan has one long blade, fragmented wing plates and buried stubs.
def fans():
    rng = np.random.default_rng(511)
    for x,z,h in [
        (-388,363,109),(521,222,93),(331,-330,125),(-443,-180,65),
        (217,602,64),(-171,-620,60),(-724,96,134),(-664,-857,78),
        (824,899,110),(-890,980,77),(-1320,54,83),(1280,-177,128),
        (155,1086,44),(-274,892,47),(-680,1569,62),(7,-1610,94),
        (1577,1180,67),(-1493,-160,58),(1195,-1350,91),(724,-959,78)]:
        a = math.atan2(x,z)+rng.uniform(-.48,.48)
        for j in range(8):
            s = 1 if j==0 else rng.uniform(.27,.82) if j<4 else rng.uniform(.14,.39)
            side = [0,53,-46,18,-70,98,-121,74][j]*h/92
            axial = [0,-15,46,91,112,-63,18,129][j]*h/95
            cx = x+math.cos(a)*side+math.sin(a)*axial
            cz = z-math.sin(a)*side+math.cos(a)*axial
            yield (cx,cz,a+rng.uniform(-.29,.29),s*h,s*h*rng.uniform(.36,.63),
                   s*h*rng.uniform(.42,.92),rng.uniform(.37,1.12))


BLADES = list(fans())


def local(x,z,cx,cz,a):
    sa,ca=math.sin(a),math.cos(a)
    return (x-cx)*sa+(z-cz)*ca,(x-cx)*ca-(z-cz)*sa


def burrows(ground):
    out = []
    for x,z,deg,w in FACES:
        a=math.radians(deg)
        def at(t):
            px,pz=x+t*math.sin(a),z+t*math.cos(a)
            return [round(px,2),round(float(ground(px,pz))+6,2),round(pz,2)]
        p,q=at(98),at(-22)
        # The east-facing ramp crosses a rise. Clear it on the straight
        # emergence path and keep the hood itself seated on the bed.
        lift=round(max(0.,max(at(t)[1]-(q[1]+(p[1]-q[1])*(t+22)/120) for t in range(-22,99,4))-1.),2)
        for point in (p,q):
            point[1]=round(point[1]+lift,2)
        out.append(dict(p=p,q=q,lift=lift,r=6.,width=w,cav=True))
    return out


def carve(f,lo,x,y,z,bed):
    if lo[1] >= 192:
        return f
    X,Z = lo[0]+96,lo[2]+96
    # Leaning compound prisms with a sharp bevel on the leading edge.
    for cx,cz,a,h,w,l,rake in BLADES:
        if max(abs(cx-X),abs(cz-Z)) > 112+2.2*h:
            continue
        u,b=local(x,z,cx,cz,a)
        t=(y-bed)/h
        edge=np.abs(u-rake*h*t)/l+.76*t
        flank=np.abs(b+.105*u)/w+.53*t
        face=np.maximum(np.maximum(edge,flank),.65*edge+.67*flank-.1)
        shard=np.maximum((face-1)*w,(t-1)*h+.29*abs(b)-.36*(u-rake*h))
        f=np.minimum(f,np.maximum(shard,bed-y-11))
    # Outcropping beds strike across the bowl. Offset caps overhang eroded
    # lower strata, leaving a recessed, blind brood tunnel through the front.
    for cx,cz,deg,w in FACES:
        if max(abs(cx-X),abs(cz-Z))>356:
            continue
        u,b=local(x,z,cx,cz,math.radians(deg))
        H=y-bed
        chipped=3*np.sin(b*.109+u*.042)+2*np.sin(b*.227-u*.067)
        for shift,offset,reach,half,ht in [
                (0,0,86,100,2.47*w),(-10,-92,70,54,2.04*w),
                (-34,99,89,71,2.81*w),(-76,34,86,88,2.93*w),
                (-56,-151,47,52,1.22*w),(0,163,46,43,1.19*w)]:
            v=(u-shift)+.21*(b-offset)
            k=b-offset
            side=np.maximum(np.maximum(abs(v)-reach,abs(k)-half),
                            .79*abs(v)+.67*abs(k)-.58*(reach+half))
            top=ht-.119*v+.048*k+chipped
            erosion=.22*H+4*np.sin(.27*(H+.106*v-.04*k))+chipped
            stack=np.maximum(side+erosion,H-top)
            f=np.minimum(f,np.maximum(stack,-H-9))
        # The exit opens toward positive u. Never cut below the natural
        # floor, or connect to a buried drift.
        lateral=np.abs(b+.054*u+2.1*np.sin(.075*u))
        taper=np.clip((u+57)/138,0,1)
        bore=w*(.77+.43*taper)-np.hypot(lateral,(H-.14*w)*.75)
        f=np.maximum(f,np.minimum(np.minimum(bore,u+52),H))
    return f


def paint(world,attr,ground):
    x,y,z=world.T
    if y.max()<4:
        return
    bed=ground(x,z)
    mask=(y>4)&(np.hypot(x,z)>542)
    attr[mask,3]=np.round(np.clip((y[mask]-bed[mask]-1)/5,0,1)*255)
    for cx,cz,deg,w in FACES:
        if cx<x.min()-258 or cx>x.max()+258 or cz<z.min()-258 or cz>z.max()+258:
            continue
        u,b=local(x,z,cx,cz,math.radians(deg))
        on=mask&(abs(u)<196)&(abs(b)<228)
        # Layered rock is the intermediate part of the shell channel.
        attr[on,3]=np.minimum(attr[on,3],98)
        tunnel=on&(u<90)&(u>-65)&(abs(b)<w*1.45)&(y-bed<1.65*w)
        attr[tunnel,2]=np.round(attr[tunnel,2]*np.clip((u[tunnel]-32)/58,0,1))
        attr[tunnel,0]=np.round(attr[tunnel,0]*np.clip((u[tunnel]+70)/140,.09,1))
