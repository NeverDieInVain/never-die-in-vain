"""Hive Spire. Run from tools with the same Python environment as gen_hive_voxel.
Only the Hive Spire files are written. All distances are in metres, Y up.
"""
import json
import os
import spire_quarry as quarry
import math
from pathlib import Path
import numpy as np
import gen_hive_voxel as v

ZONE = Path(os.environ.get("SPIRE_BAKE_DIR",Path(v.ROOT)/"data/zones"))
for key, suffix in dict(LAYOUT="layout.json", POINTS="points.json", SDF="sdf.bin",
                        FLOORS="floors.bin", MESH="mesh.bin").items():
    setattr(v, "OUT_" + key, str(ZONE / ("hive_spire_" + suffix)))

v.SEED = 42917
v.TUNNELS, v.CAVERNS, v.SHAFTS, v.LIGHTS = [], [], [], []
v.NAV_CELL = 16.
v.SEE = 1350.
v.LOD_END = (405., 1060., 5800.)
v.SUPERIOR = dict(p=(0, -1990, -95), scale=.15, r=418*.15, h=900*.15)


def bore(name, a, b, growth, points, splits=()):
    # Floors curve independently of the width, narrowing at the back of a bend.
    pts = [(x, y, z, w, round(w * (1.49 + .13 * math.cos(i * 2)))) for i, (x,y,z,w) in enumerate(points)]
    v.TUNNELS.append(dict(name=name, a=a, b=b, pts=pts, k=growth, splits=list(splits),
                          ribs=max(.0, growth-.12), noise=.153-.043*growth))


# A solid monument. Four independent descending cuts into the outer ring.
# The two southern entries stay outboard around the foot before turning
# north. The northern entries join the same network below the far rim.
for sign,arm in [(-1,"west"),(1,"east")]:
    def mirror(points):
        return [(sign*x,y,z,w) for x,y,z,w in points]
    bore(arm+"_drift",arm+"_lip","divide",.053,mirror([
        (1150,41,1620,89),(1090,3,1540,86),(1030,-52,1410,81),
        (962,-115,1275,75),(910,-158,1100,86),(750+sign*65,-170,870,89),
        (688,-163,590,82),(510-sign*50,-172,290,77),(490,-171,-60,76),
        (400,-180,-309,77),(245,-192,-435,81),(0,-205,-605,95)]),[(9,arm+"_join")])
    bore(arm+"_cut",arm+"_cut_lip",arm+"_join",.069,mirror([
        (1660,40,-1080,83),(1570,3,-1020,81),(1450,-54,-945,78),
        (1340,-118,-862,74),(1160,-155,-725,78),(974,-163,-590+sign*56,79),
        (698,-175,-485,84),(400,-180,-309,77)]))
bore("shale","divide","shale_out",.11,[
    (0,-205,-605,95),(-225,-249,-730,92),(-506,-295,-855,105),
    (-640,-332,-1110,88),(-510,-372,-1450,87),(-290,-405,-1665,97),(-165,-410,-1770,87)],[(3,"shelf")])
bore("scree","divide","scree_out",.14,[
    (0,-205,-605,95),(210,-231,-720,87),(570,-283,-744,75),(875,-315,-895,96),
    (942,-343,-1230,105),(720,-380,-1460,85),(410,-399,-1510,85),(165,-410,-1770,87)])
# An outer loop that climbs back into the western arm of the second descent.
bore("talus","shelf","reach",.34,[
    (-640,-332,-1110,88),(-984,-370,-1080,64),(-1320,-399,-1300,68),
    (-1480,-460,-1740,70),(-1450,-537,-2115,67),(-1200,-585,-2380,68),(-880,-610,-2560,85)])
bore("narrows","basin_out","confluence",.4,[
    (0,-410,-2100,92),(-220,-455,-2320,77),(-516,-520,-2500,85),
    (-880,-610,-2560,85),(-1090,-558,-2825,98),(-1075,-670,-3030,118),(-950,-789,-3220,104),
    (-570,-815,-3390,87),(-230,-852,-3330,76),(0,-903,-3160,97)],[(3,"reach")])
bore("rake","confluence","lobe_in",.53,[
    (0,-903,-3160,97),(350,-969,-3075,83),(650,-1022,-3220,102),
    (1030,-1080,-3120,96),(1360,-1135,-2815,98),(1270,-1178,-2440,92),(1100,-1190,-2200,96)],[(2,"split")])
bore("sinus","split","lobe_side",.6,[
    (650,-1022,-3220,102),(581,-1045,-2985,66),(464,-1070,-2740,71),
    (370,-1125,-2410,65),(540,-1163,-2184,65),(730,-1190,-2090,82)])
bore("cord","lobe_out","septum",.78,[
    (890,-1190,-1820,93),(780,-1193,-1520,98),(665,-1230,-1405,112),(490,-1300,-1355,87),
    (121,-1340,-1420,112),(-190,-1330,-1535,106),(-416,-1410,-1530,102),(-540,-1470,-1460,100),
    (-900,-1520,-1220,88),(-1080,-1560,-890,96)])
bore("mantle","septum","heart_w",.96,[
    (-1080,-1560,-890,96),(-980,-1508,-559,98),(-1020,-1680,-250,100),
    (-1150,-1770,131,93),(-1090,-1860,546,86),(-798,-1930,735,106),
    (-485,-1978,590,110),(-282,-1990,335,102)])
bore("cortex","septum","heart_e",1.,[
    (-1080,-1560,-890,96),(-840,-1520,-735,79),(-460,-1710,-830,104),
    (-70,-1755,-920,102),(320,-1808,-832,104),(710,-1875,-629,94),
    (950,-1934,-240,103),(894,-1968,187,110),(610,-1990,398,96),(307,-1990,313,108)])


def room(name, center, radii, growth, ports, pillars, hub=None):
    v.CAVERNS.append(dict(name=name, v=name, c=center, rx=radii[0], rz=radii[1], h=radii[2],
                          yaw=0., k=growth, ports=ports, pillars=pillars, hub=hub or center))


room("basin",(0,-410,-1920),(390,331,220),.24,
     dict(shale_out=(-165,-410,-1770),scree_out=(165,-410,-1770),basin_out=(0,-410,-2100)),
     [(-190,-2020,39),(180,-1980,38),(0,-1740,25),(-270,-1890,26)])
room("nursery",(930,-1190,-2010),(415,355,308),.84,
     dict(lobe_in=(1100,-1190,-2200),lobe_side=(730,-1190,-2090),lobe_out=(890,-1190,-1820)),
     [(1140,-1910,32),(765,-1880,24),(870,-2240,33)])
room("core",(0,-1990,148),(820,888,795),1.2,
     dict(heart_w=(-282,-1990,335),heart_e=(307,-1990,313)),
     [(-560,173,46),(560,173,46),(-415,-352,43),(415,-352,43)],(0,-1990,350))
v.PORTS_ = {n for cav in v.CAVERNS for n in cav["ports"]}
v.POINTS = dict(vox_start=((1090,1540),27), west_mouth=((-1090,1540),-27),
                east_cut=((1570,-1020),124), west_cut=((-1570,-1020),-124),
                spire_fork=((0,-605),0), spire_basin=((0,-1920),0),
                spire_reach=((-880,-2560),26), spire_turn=((0,-3160),-70),
                spire_nursery=((930,-2010),180), spire_septum=((-1080,-890),180),
                vox_core=((0,350),0))
v.GATES = [(arm+suffix,at,115) for arm in ("west","east") for suffix,at in [("_drift",.43),("_cut",.55)]] + [("shale",.74,155),("scree",.58,180),("talus",.55,220),("narrows",.68,210),
           ("rake",.64,200),("sinus",.47,165),("cord",.38,235),("mantle",.76,250),("cortex",.74,255)]
v.OBSTACLES = {
    "shale":(330,550,["pillars"]), "scree":(390,550,["lintel","pillars"]),
    "talus":(350,440,["baffle","fangs"]), "narrows":(250,465,["pillars","hump","baffle"]),
    "rake":(375,470,["baffle","pillars"]), "sinus":(300,385,["lintel","fangs"]),
    "cord":(300,435,["iris","pillars","baffle","fangs"]),
    "cortex":(310,445,["iris","baffle","lintel"]), "mantle":(235,485,["fangs","pillars","iris"])}
v.TURRETS = {name:(420,615) for name in ("talus","narrows","rake","cord","cortex","mantle")}
v.PUSTULES = {name:(252,405) for name in v.OBSTACLES}
v.LIGHTS = [dict(p=p, range=r, k=k, kind="chamber") for p,r,k in [
    ((0,-305,-1930),373,.27),((920,-1090,-2010),400,.75),
    ((0,-1840,307),485,1.),((-315,-1770,-80),434,1.),((315,-1770,-80),434,1.)]]

# Suspended support organs are solid. The small pods hang from their cords.
def clusters():
    rng = np.random.default_rng(v.SEED)
    for name, x,y,z, rings in [
        ("nursery",930,-1190,-2010,[(212,14),(128,9),(55,4)]),
        ("core",0,-1990,148,[(687,26),(578,18)])]:
        for radius,count in rings:
            for i in range(count):
                a = math.tau * (i+rng.uniform(-.18,.18))/count
                r = rng.uniform(22,37) * (1.4 if name=="core" else 1.)
                drop = rng.uniform(105,180) if name=="nursery" else rng.uniform(319,465)
                # Leave clear sectors above both entrances and the forward firing arc.
                if name=="core" and math.sin(a)>.54 and abs(math.cos(a))<.65:
                    continue
                yield name, np.array([x+radius*math.cos(a),y+drop,z+radius*.92*math.sin(a)]),r


BANKS = list(clusters())
cavern = v.cavern_field


def sacs(cav, q):
    near, f, w, h = cavern(cav,q)
    if f is not None and cav["name"] in ("core","nursery"):
        p = q[near]
        if cav["name"]=="core":
            # Retain rock between the larger chamber and the two final seals.
            for sx,sz in [(-742.,731.),(959.,-50.)]:
                shoulder=np.hypot(p[:,0]-sx,p[:,2]-sz)-227.
                f[:] = v.smin(f,shoulder,55.)
        for name,c,r in BANKS:
            if name != cav["name"] or np.any(c[[0,2]] < q[0,[0,2]]-2*r) or np.any(c[[0,2]] > q[-1,[0,2]]+2*r):
                continue
            x,y,z = ((p-c)/r).T
            rad = np.hypot(x,z)
            # Paired lobes and a longitudinal cleft, with corrugated gland walls.
            u = x*.81 + z*.586
            bulb = np.sqrt(np.maximum(0,rad**2-.46*abs(u)+.0529)+(y*.65)**2)-.89
            bulb += .047*np.sin(19*u+2.3*np.sin(y*4+z*3)) * np.cos(10*y+3*x)
            neck = np.maximum(rad-.37-.15*np.cos(2.8*y),.4-y)
            f[:] = np.minimum(f, r*np.minimum(bulb,neck))
    return near,f,w,h


v.cavern_field = sacs

# A sunken bowl with fluted ejecta and a staggered crown of broken, overlapping scales.
def ground(x,z):
    d = np.hypot(x,z)
    a = np.arctan2(x,z)
    # Long, low grades instead of short oscillations. Only the exposed scarps
    # and the shoulders of each cut rise distinctly out of the basin.
    def ease(t):
        t = np.clip(t,0,1)
        return t*t*(3-2*t)
    zero = np.zeros_like(d)
    broad = v.vnoise(x/405.,zero,z/405.,v.SEED+55)
    wind = v.vnoise((x+.41*z)/120.,zero,(z-.41*x)/275.,v.SEED+57)
    drifts = v.vnoise(x/66.,zero,z/72.,v.SEED+64)
    rim = np.exp(-((d-1450-84*broad-40*np.sin(5*a))/325)**2)
    grade = ease((d-290)/1110)
    bed = 13+grade*(17+5*broad+1.7*wind+.42*drifts)+rim*(15+3*wind)
    # A single continuous, weathered brow. Twin wind-cut shoulders leave
    # the ramp open at its outer end. Stone grain belongs to the material.
    for px,pz in [(1010,1380),(1430,-925)]:
        dx,dz=abs(x)-px,z-pz
        t,b=(dx*px+dz*pz)/1700,(dx*pz-dz*px)/1700
        arch = np.exp(-((t+84+18*wind)/153)**2-(b/224)**4)
        shoulders = np.exp(-((t+8)/181)**2-((abs(b)-109)/72)**2)
        bed += (19*arch+10*shoulders)*(1+.18*wind+.10*drifts)
    return bed + (31-bed)*ease((np.maximum(abs(x),abs(z))-1680)/187.)


def scales():
    rng = np.random.default_rng(47)
    for row in range(9):
        for i in range(11):
            a = (i+.48*row+rng.uniform(-.12,.12))*math.tau/11
            yield (a, row*56+34+rng.uniform(-28,28), 195-row*5,
                   rng.uniform(62,97),rng.uniform(52,117),rng.uniform(.12,.76))
    for i in range(41):
        a = i*2.4
        if math.cos(a)>.89 or (.36<abs(math.sin(a))<.94 and math.cos(a)>0):
            continue
        r = rng.uniform(314,464)
        yield (a,ground(r*math.sin(a),r*math.cos(a)),r, rng.uniform(13,41),rng.uniform(30,79),.38)


PLATES = list(scales())
carve_rock = v.carve
mesh_rock = v.tile_mesh
see_rock = v.see
prims_rock = v.prims
plan_rock = v.plan
# The surface is a separate, finite volume. The padded last row mustn't form a lid over it.
LOW = np.array([-1920,-192,-1920])
HIGH = np.array([1920,768,1920])


def bounds():
    curves, boxes = prims_rock()
    boxes.append(("sky",None,LOW,HIGH))
    return curves, boxes


def plan(curves):
    return [h for h in plan_rock(curves) if not h["tn"].endswith(("_drift","_cut")) or h["s"]>680]


def surface(job):
    key, lo = job
    if np.any(lo < LOW) or np.any(lo >= HIGH):
        return carve_rock(job)
    rock = carve_rock(job) if lo[1]<192 else None
    u = (np.arange(v.TILE,dtype="f")+.5)*v.VS
    x,y,z = u[:,None,None]+lo[0],u[None,:,None]+lo[1],u[None,None,:]+lo[2]
    d = np.hypot(x,z)
    # The playable bowl ends on a raised scree bank, below the distant backdrop.
    edge = 1909-np.maximum(abs(x),abs(z))
    bed = ground(x,z)
    f = np.minimum(y-bed-np.maximum(0,62-edge)**2*.0011,edge)
    f = quarry.carve(f,lo,x,y,z,bed)
    if abs(lo[0]+96)<480 and abs(lo[2]+96)<480:
        a = np.arctan2(x,z)
        body = d-(185-.099*y+15*np.cos(a*9+.009*y)+8*np.sin(.061*y+a*4))
        f = np.minimum(f,np.maximum(body,y-525+19*np.sin(a*6)+.001*d*d))
    for a,cy,r,w,length,pitch in PLATES:
        sa,ca = math.sin(a),math.cos(a)
        if abs(sa*r-lo[0]-96)>96+length+w or abs(ca*r-lo[2]-96)>96+length+w or abs(cy-lo[1]-96)>240:
            continue
        along = x*sa+z*ca-r
        side = x*ca-z*sa
        h = y-cy-along*pitch
        taper = np.maximum(.0,along/length)
        facet = abs(side)/w+.88*taper
        slab = np.maximum.reduce([np.broadcast_to(facet-1,h.shape)*w,
                                  np.broadcast_to(-along-length,h.shape),
                                  np.broadcast_to(along-length,h.shape),
                                  abs(h+abs(side)*.39)-w*(.43-.25*taper)])
        f = np.minimum(f,slab)
    if rock is not None:
        f = np.maximum(f,rock[1])
    return key,f.astype("f"),np.full((12,12,12),120.,"f")


def mesh(P,D,tlo,plo,step):
    # Close the physics boundary, but leave the sky open to the renderer.
    if step!=1 or tlo[1] == HIGH[1]-v.TM:
        return None
    result = mesh_rock(P,D,tlo,plo,step)
    if result is None:
        return None
    c,r,pts,n,attr,ix = result
    xyz = pts+c
    x,y,z = xyz.T
    attr[:,2] = 0  # no route stripes, B now stores sunlight or neural tissue
    sky = (y>=4)&(np.maximum(abs(x),abs(z))<1920)
    if sky.any():
        # Surface masks: sun visibility, roughness of the ejecta, moonstone plates.
        d = np.hypot(x,z)
        plate = ((y>ground(x,z)+5)&(d<550))|((d<260)&(y>18))
        attr[sky,1] = 0
        attr[sky,3] = plate[sky]*255
        along = .91*x-.42*z
        shade = np.clip((250-.063*along+21*np.sin(along*.055)-abs(.42*x+.91*z))/32,0,1)*np.clip((along-130)/100,0,1)
        attr[sky,2] = np.round(255*(1-shade*np.clip((525-y-.60*(.91*x-.42*z))/75,0,1)))[sky]
        quarry.paint(xyz,attr,ground)
    # Identify the support tissue in the one rock mesh.
    if c[1] < -750:
        for _,p,rad in BANKS:
            if np.linalg.norm((p-c)[[0,2]])>r+rad*2:
                continue
            dx,dy,dz = ((xyz-p)/rad).T
            m = (np.hypot(np.hypot(dx,dz),dy*.65)<1.13)|((dy>.4)&(np.hypot(dx,dz)<.57))
            attr[m,1] = 255
            attr[m,3] = 255
            attr[m,2] = np.clip(188-dy[m]*55,55,255)
    return c,r,pts,n,attr,ix


def sight(i):
    mids = v.W["mids"]
    if mids[i][1]>=96:
        return i,[]  # one shared exterior draw list, populated after packing
    return see_rock(i)


v.plan, v.carve, v.tile_mesh, v.see = plan, surface, mesh, sight


def dress(layout):
    """Use the established collision envelopes with the original two-LOD growth meshes.
    Keep the moving swarm on the centre routes and line the side bays instead."""
    hulls = json.loads((Path(v.ROOT)/"assets/hive/trunk/hive_factory_props_hull.json").read_bytes())
    vox = layout["voxel"]
    sections = {tuple(k):i for i,k in enumerate(vox["tiles"])}
    def section(at):
        return sections[tuple(np.floor((np.array(at)-vox["lo"])/vox["tile"]).astype(int))]
    def machine(name,x,y,z,yaw,sc):
        c,s = math.cos(yaw)*sc, math.sin(yaw)*sc
        for part in hulls[name]:
            a,b = part["c"]
            layout["solids"].append(dict(c=[round(x+a*c-b*s,2),round(z+a*s+b*c,2)],
                r=round(part["r"]*sc,2),y0=round(y+part["y0"]*sc,2),y1=round(y+part["y1"]*sc,2),
                prop=len(layout["props"])))
        layout["props"].append(dict(m=name,k=1.22,x=[c,0,s],y=[0,sc,0],z=[-s,0,c],
                                    o=[x,y,z],sec=section([x,y+36,z])))
    # First processing hall. A pair of intake beds run back into crushers.
    for sign in (-1,1):
        machine("conveyor",sign*112,-415,-1996,1.57,.45)
        machine("crusher",sign*112,-414,-2123,sign*.12,.66)
        machine("vats",sign*282,-416,-2010,sign*.26,.55)
        # Brood lines below the suspended banks, then taller structures at the reactor.
        machine("vats",930+sign*280,-1194,-1980,sign*.6,.67)
        machine("conduits",930+sign*246,-1194,-1870,sign*1.2,.64)
        machine("lattice",sign*467,-1998,-107,sign*.4,.93)
        machine("tower",sign*277,-1997,-400,sign*.8,1.1)
        for x,y,z,r,k in [(sign*181,-346,-2024,162,.3),(930+sign*151,-1119,-1982,203,.8),
                          (sign*302,-1796,-295,292,1.)]:
            layout["lights"].append(dict(p=[x,y,z],range=r,k=k,kind="works",sec=section([x,y,z])))
    # Seal the cross-section even at the widest point of a corrugated bore.
    for cap in layout["caps"]:
        cap["r"] = max(cap["r"],112. if cap["gate"]<4 else 150.)


def bake():
    # Only the main process schedules the extra sky tiles. Workers import the
    # original prims() for their underground geometry.
    v.prims = bounds
    # Keep the full field resolution until the three LODs share locked edges.
    v.write_mesh = lambda path,chunks: v.write_packed(path,b"HVM2",v.hive_slim.mesh_bytes(chunks))
    # The shared 16 m provisional grid can split across the new cliffs.
    # Hive Spire checks connectivity on the actual 12 m grid below. Keep
    # this level's diagnostics out of the shared mission's recordings.
    import io
    shared_open = v.wopen
    def own_output(path,mode,**kw):
        if Path(path).name == "hive_nav_broken.json":
            return io.StringIO()
        return shared_open(path,mode,**kw)
    v.wopen = own_output
    v.main()
    layout = json.loads(Path(v.OUT_LAYOUT).read_text())
    for k in ("sdf","mesh","floors"):
        layout["voxel"][k] = "res://data/zones/hive_spire_"+k+".bin"
    layout["_doc"] = "Hive Spire, tools/gen_hive_spire.py"
    layout["look"].update(lamp_range=435.,lamp_energy=13.,ambient=.35,fill_energy=1.05)
    vox = layout["voxel"]
    mid = (np.array(vox["tiles"])+.5)*vox["tile"]+vox["lo"]
    x,y,z = mid.T
    # Only surface tiles and the crown can contain visible geometry above ground.
    outer = (y>=-96)&((y<=96)|(np.hypot(x,z)<550))
    layout["exterior"] = np.flatnonzero(outer).tolist()
    for i in np.flatnonzero(y>=-96):
        layout["pvs"][i] = [j for j in layout["pvs"][i] if y[j]<-96]
    layout["surface_burrows"] = quarry.burrows(ground)
    from spire_growth import build
    layout["props_kits"] = ["res://data/zones/hive_spire_growth.bin"]
    layout["banks"] = [[*p.round(2),round(r,2)] for _,p,r in BANKS]
    dress(layout)
    build(ZONE,layout)
    Path(v.OUT_LAYOUT).write_text(json.dumps(layout,separators=(",",":")))
    wp = json.loads(Path(v.OUT_POINTS).read_text())["waypoints"]
    wp["spire_rim"] = dict(x=0,y=round(float(ground(0,1510)),2),z=1510,yaw=0,role="tunnel")
    graph = layout["graph"]
    drift = next(e for e in graph["edges"] if e["a"]==graph["names"]["east_lip"])
    sp = min(drift["pts"], key=lambda p: abs(p[2]-1102))
    wp["spire_solo"] = dict(x=sp[0],y=sp[1],z=sp[2],yaw=22,role="tunnel")
    Path(v.OUT_POINTS).write_text(json.dumps({"waypoints":wp},indent=2))
    from spire_routes import routes
    from spire_mesh import refine
    refine(ZONE)
    routes(ZONE)
    from spire_measure import measure
    measure(ZONE,ground)
    # Rebuild the two independent visual assets alongside the terrain pack.
    import subprocess, sys
    for script in ("spire_relief.py","spire_crown.py"):
        subprocess.run([sys.executable,"-B",str(Path(__file__).with_name(script)),str(ZONE)],check=True)
    if "SPIRE_BAKE_DIR" not in os.environ:
        import spire_chart  # write the route card from the finished layout
    print("Total bore length",sum(e["len"] for e in layout["graph"]["edges"]))


if __name__=="__main__":
    bake()

