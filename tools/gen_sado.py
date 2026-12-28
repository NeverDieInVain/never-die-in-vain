"""Write the Sado plans and resample two Mapzen Skadi tiles. See docs/maps/sado.md."""
import argparse
import gzip
import json
import numpy as np
from scipy import ndimage as ndi
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1] / "data"
FEATURES = []
POINTS = {}


def save(path, obj):
    (ROOT / path).write_text(json.dumps(obj, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")


def feature(kind, **params):
    FEATURES.append(dict(type=kind, **params))


def point(key, x, z, role="", **params):
    POINTS[key] = dict(x=x, z=z, **params)
    if role:
        POINTS[key]["role"] = role


def rect(x0, z0, x1, z1):
    return [[x0, z0], [x1, z0], [x1, z1], [x0, z1]]


def district(bounds, mix):
    return dict(zone="wide", poly=rect(*bounds), yards=mix.split())


# Hand-set street profiles, in local metres. Mano faces the sea at negative z.
# Rows run roughly parallel to the shore. Interpolate between the listed
# bend points so several streets turn together, like a neighbourhood.
MANO_X = {
    -5: [-2260,-2010,-1800,-1580,-1330,-1110,-925,-695,-475,-235,0,270,490,730,1000,1290,1530,1775,2020,2220,2390],
    -2: [-2480,-2170,-1950,-1740,-1480,-1240,-1020,-790,-595,-300,0,225,425,650,890,1160,1390,1640,1880,2180,2470],
     1: [-2500,-2235,-2050,-1840,-1590,-1300,-1075,-830,-510,-240,0,200,445,710,1000,1250,1490,1690,1920,2170,2440],
     3: [-2370,-2130,-1940,-1720,-1490,-1240,-975,-735,-450,-230,0,240,530,820,1100,1320,1560,1770,2000,2250,2490],
     5: [-2240,-2070,-1890,-1700,-1500,-1210,-905,-690,-460,-235,0,230,525,785,1030,1240,1500,1730,1960,2200,2420],
}
MANO_Z = {
    -10: [-980,-745,-495,-245,-35,185,390,605,805,1020,1230],
     -6: [-1190,-970,-720,-440,-175,70,280,515,750,1020,1250],
     -3: [-1240,-1010,-805,-565,-300,-35,185,420,680,930,1190],
      0: [-1250,-975,-730,-505,-250,0,255,555,800,1020,1250],
      3: [-1210,-965,-690,-405,-120,115,370,595,810,1020,1220],
      6: [-1220,-1020,-780,-545,-295,-35,215,475,700,965,1250],
     10: [-1030,-820,-605,-405,-200,25,205,430,630,865,1080],
}
# A shorter town between the lake and the bay. Keep the ferry road straight.
RYOTSU_X = {
    -4: [-670,-475,-285,-85,195,445,685],
    -2: [-730,-510,-265,0,230,510,750],
     0: [-740,-525,-235,0,300,560,730],
     2: [-710,-480,-245,0,250,470,706],
     4: [-680,-500,-255,0,215,415,590],
}
RYOTSU_Z = {
    -3: [-880,-690,-500,-275,-70,140,400,620,840],
    -1: [-960,-750,-500,-190,55,310,525,755,970],
     1: [-990,-745,-500,-245,-30,210,460,705,935],
     3: [-940,-715,-500,-295,-95,145,380,615,875],
}


def streets(mano_bay, nx, nz, axes, cross):
    if mano_bay:
        xs, zs = MANO_X, MANO_Z
        # Missing links form T junctions around long market streets, school
        # grounds and freight yards. Entries are the start node.
        omit_x = {(-10,-2),(-9,2),(-8,-3),(-7,1),(-6,-1),(-5,3),(-4,-3),
                  (-3,-1),(-3,2),(-2,-2),(0,3),(1,-3),(2,1),(3,-1),
                  (4,-2),(5,2),(6,-3),(7,3),(8,1),(9,-2)}
        omit_z = {(-9,-5),(-8,-1),(-8,3),(-7,-4),(-5,-3),(-5,1),(-4,4),
                  (-3,-5),(-2,0),(-1,3),(1,-1),(2,3),(3,-5),(4,1),
                  (5,-4),(5,3),(7,-1),(8,-4),(9,3)}
    else:
        xs, zs = RYOTSU_X, RYOTSU_Z
        omit_x = {(-3,-1),(-2,1),(-1,-3),(0,3),(1,0),(2,-3)}
        omit_z = {(-1,-1),(1,1),(1,-4)}
    def sample(bank, at, slot):
        return round(float(np.interp(at, list(bank), [row[slot] for row in bank.values()])), 2)
    nodes, edges = {}, []
    for i in range(-nx, nx+1):
        for j in range(-nz, nz+1):
            n = f"{i}_{j}"
            nodes[n] = [sample(xs,j,i+nx), sample(zs,i,j+nz)]
            if i < nx and (i,j) not in omit_x:
                edges.append([n, f"{i+1}_{j}", "avenue" if 250*j in cross else "street"])
            if j < nz and (i,j) not in omit_z:
                edges.append([n, f"{i}_{j+1}", "avenue" if 250*i in axes else "street"])
    # Where a side street was omitted on the perimeter, join the two
    # remaining segments. A degree-two junction here leaves a kerb sliver.
    for node in list(nodes):
        a, b = map(int, node.split("_"))
        if (abs(a) == nx) == (abs(b) == nz):
            continue
        incident = [e for e in edges if node in e[:2]]
        if len(incident) == 2:
            prev, nxt = incident
            assert prev[1] == nxt[0] and prev[2] == nxt[2]
            prev[1] = nxt[1]
            edges.remove(nxt)
            del nodes[node]
    if not mano_bay:
        for i in (-2, 0):
            nodes[f"{i}_4"][1] = 1000  # the shelter and expressway gates
    return nodes, edges


# Each wing occupies a single ground footprint with its own roof and damage.
# Local centre x/z, width, depth, height, finish, optional street angle (degrees).
# The approach runs between the high hotel and the lower civic buildings.
MANO_COURTS = {
    "Shrine backdrop": [
        (-691, -189, 106, 42, 18, "hall"),
        (-737, -309, 47, 113, 28, "ribbon"),
        (-645, -321, 34, 91, 16, "hall"),
        (-690, -467, 78, 45, 38, "brick"),
    ],
    "Civic offices": [
        (-710, 84, 94, 52, 16, "hall"),
        (-574, 109, 54, 55, 56, "grid"),
        (-523, 116, 42, 45, 34, "ribbon"),
        (-457, 101, 76, 44, 17, "hall"),
        (-334, 115, 46, 75, 25, "brick"),
    ],
    "Mano post office": [
        (-183, 125, 38, 91, 32, "brick", -3),
        (-143, 116, 31, 64, 21, "ribbon", -3),
        (-101, 162, 34, 51, 13, "hall", -3),
    ],
    "Bay hotel": [
        (123, -134, 57, 63, 87, "glass", 9),
        (179, -124, 49, 52, 56, "ribbon", 9),
        (242, -118, 68, 32, 26, "grid", 9),
        (277, -66, 110, 31, 14, "hall", 9),
        (366, -76, 40, 62, 32, "brick", 9),
    ],
    "City library": [
        (144, 165, 38, 89, 23, "grid"),
        (105, 142, 33, 62, 13, "hall"),
        (103, 212, 34, 27, 12.5, "brick"),
    ],
    "Inland clinic": [
        (102, 668, 50, 62, 36, "ribbon"),
        (148, 689, 34, 71, 20, "hall"),
        (139, 784, 107, 33, 15, "hall"),
        (160, 880, 48, 81, 28, "brick"),
    ],
    "Expressway depot": [
        (-138, 1099, 87, 32, 11, "warehouse", 3),
        (-167, 1167, 39, 39, 18, "grid", 3),
        (-107, 1170, 72, 26, 10, "warehouse", 3),
    ],
    "Roadside shops": [
        (110, 1146, 34, 72, 21, "brick", -5),
        (158, 1160, 50, 52, 12, "hall", -5),
    ],
}

RYOTSU_COURTS = {
    "Fish auction": [
        (-374, -879, 64, 26, 12, "warehouse", -5),
        (-377, -846, 68, 27, 10, "warehouse", -5),
        (-350, -792, 32, 22, 16, "ribbon", -5),
        (-394, -793, 44, 23, 9, "warehouse", -5),
    ],
    "Ferry hotel": [
        (-390, -96, 79, 45, 20, "brick", 5),
        (-288, -97, 41, 55, 12, "hall", 5),
        (-179, -86, 46, 69, 43, "ribbon", 5),
        (-133, -94, 36, 56, 64, "glass", 5),
        (-93, -77, 31, 74, 23, "grid", 5),
    ],
    "Port exchange": [
        (-170, 144, 39, 97, 32, "grid", -4),
        (-129, 137, 36, 65, 21, "ribbon", -4),
        (-122, 216, 80, 27, 14, "hall", -4),
    ],
    "Marine office": [
        (113, 111, 41, 92, 38, "ribbon", 7),
        (163, 79, 41, 65, 28, "brick", 7),
        (210, 95, 39, 94, 15, "hall", 7),
    ],
    "Lake inn": [
        (-138, 361, 94, 30, 17, "hall", -6),
        (-104, 403, 46, 44, 30, "flats", -6),
    ],
    "Lake stores": [
        (577, 497, 80, 32, 11, "warehouse", -7),
        (570, 541, 85, 32, 11, "warehouse", -7),
    ],
}


def courts(key, cx, cz):
    bay = key == "sado_mano"
    sites = []
    for name, layout in (MANO_COURTS if bay else RYOTSU_COURTS).items():
        parts = []
        for x, z, w, d, h, style, *angle in layout:
            q = mano(x, z) if bay else [cx+x, cz+z]
            yaw = (-53.130102 if bay else 0) + (angle[0] if angle else 0) * (1 if bay else -1)
            parts.append([[round(t, 3) for t in q], yaw, w, d, h, style])
        sites.append(dict(name=name, parts=parts))
    return sites


def city(key, name, cx, cz, nx, nz, districts, axes, cross):
    nodes, edges = streets(key == "sado_mano", nx, nz, axes, cross)
    for n, (x,z) in nodes.items():
        if key == "sado_mano":
            nodes[n] = [round(v, 3) for v in mano(x,z)]
        else:
            nodes[n] = [round(cx+x, 3), round(cz+z, 3)]
    outline = rect(cx-250*nx-60, cz-250*nz-60, cx+250*nx+60, cz+250*nz+60)
    if key == "sado_mano":
        outline = [mano(x-cx,z-cz) for x,z in outline]
        for region in districts:
            region["poly"] = [mano(*v) for v in region["poly"]]
    else:
        for region in districts:
            region["poly"] = [[x+cx,z+cz] for x,z in region["poly"]]
    data = dict(id=key, seed=199824+nx, centre=[cx, cz], core_r=0, mid_r=250*nx,
                kinds={"street": dict(w=32, walk=6, r=15, bare=True),
                       "avenue": dict(w=90, walk=7, r=24, bare=True)},
                rows=dict(core=1, mid=1, outer=1),
                districts=districts, nodes=nodes, edges=edges, outline=outline,
                courts=courts(key, cx, cz),
                looks=dict(tower=dict(glass=6, grid=2, ribbon=3, brick=1),
                           step=dict(glass=3, grid=2, brick=1, ribbon=3),
                           wing=dict(ribbon=4, brick=1, grid=1),
                           slabs=dict(flats=5, brick=3, ribbon=3),
                           core=dict(flats=2, grid=2, ribbon=5, brick=2),
                           mid=dict(flats=4, grid=2, ribbon=2, brick=3),
                           outer=dict(flats=7, ribbon=1, brick=3)))
    save(f"cities/{key}.json", data)
    feature("city", id=key, name=name, c=[cx, cz], r=nx*250, outline=outline,
            plan=f"res://data/cities/{key}.json")


def road(name, pts, trunk=False):
    feature("road", name=name, pts=pts, w=24 if trunk else 14, paved=True, smooth=True,
            **({"gate_w": 32} if name in ("Kinpoku shelter road", "Kamo shore road", "Quay approach") else {}),
            **{"class": "expressway" if trunk else "arterial"})


def mano(across, inland):
    # The city looks out to the southwest. Positive inland points up the valley.
    return [-3900 + .6*across + .8*inland, 2625 + .8*across - .6*inland]


def smooth(t):
    t = np.clip(t,0,1)
    return t*t*(3-2*t)


def survey(folder):
    # Mapzen Terrain Tiles on AWS, Skadi, 1 arc second. SRTM and GMTED2010
    # courtesy of USGS. Global ETOPO1 terrain data from NOAA.
    def tile(lat):
        with gzip.open(folder/f"N{lat}E138.hgt.gz","rb") as fp:
            return np.frombuffer(fp.read(),">i2").reshape(3601,3601)[:-1]
    src = np.vstack([tile(38),tile(37)])
    # Preserve north. Compress the distant capes more than the playable saddle.
    d = np.linspace(-50,50,15001)
    t = np.linspace(-16,16,1025)
    mx = np.interp(t,d*.44+5.7*np.tanh(d/8.5),d)
    mz = np.interp(t,d*.31+4.45*np.tanh(d/5.8),d)
    u,v = np.meshgrid(mx,mz)
    dem = ndi.map_coordinates(src,[(39-38.042+v/111.1)*3600,(.388+u/87.7)*3600],
                              order=1, output=float)
    # Reject mainland cells. Close tiny sea-level gaps in the rice fields.
    labels,_ = ndi.label(dem > 0)
    land = ndi.binary_fill_holes(ndi.binary_closing(labels == labels[512,512],iterations=2))
    x,z = np.meshgrid(t*1000,t*1000)
    def dist(mask):
        return 31.25*(ndi.distance_transform_edt(mask)-ndi.distance_transform_edt(~mask))
    shore = dist(land)
    h = np.where(land, np.maximum(3,ndi.gaussian_filter(dem,1.05)*.78+3),
                 np.minimum(-1.5,np.maximum(-76,shore*.104)))
    h += 8*smooth((shore-80)/250)*(1-smooth((h-8)/55))
    # Lake Kamo is only a few metres deep. Retain its separate water mask.
    lake = (dem < -.5) & (x>3300) & (x<5300) & (z>-4100) & (z<-1050) & land
    lake = ndi.binary_closing(lake,iterations=6)
    lake = ndi.binary_dilation(lake,iterations=2)
    # Join the shallow lobes that the elevation tiles round up to zero.
    lake |= ((x-4460 + .34*(z+2350) - 70*np.sin(z/150))/470)**2 + ((z+2350)/1130)**2 < 1
    lake = ndi.gaussian_filter(lake.astype(float),2.4) > .47
    h = np.where(lake,-4,h)
    def blend(value, amount):
        h[:] += (value-h)*amount
    def apron(cx,cz,sx,sz,fade,level):
        dx = np.maximum(abs(x-cx)-sx,0)
        dz = np.maximum(abs(z-cz)-sz,0)
        blend(level,1-smooth(np.hypot(dx,dz)/fade))
    # Grade the walled bay, keeping the ridges beyond the two ends.
    a = .6*(x+3900)+.8*(z-2625)
    b = .8*(x+3900)-.6*(z-2625)
    line = -2130 - np.interp(abs(a),[0,1150,2100,2850,3600],[0,0,80,260,670])
    setback = b - line
    beach = 735+100*np.cos(a/700)+19*np.sin(a/112)
    edge = setback+beach
    littoral = np.clip(edge*.047,-61,0) + np.clip(edge*.005,0,4)
    inland = 6 + 7*smooth((b+1400)/1600) + 3*np.sin(a/470)*np.sin(b/540)
    blend(np.where(setback<0,littoral,inland),
          (1-smooth((abs(a)-2880)/670))*smooth((edge+1100)/710)*(1-smooth((b-1350)/820)))
    # Reclaim a quay looking north across Ryotsu Bay. Narrow approaches
    # run on both sides of Kamo, including the spit out to the east.
    apron(2550,-4000,850,1080,320,9)
    apron(4580,-4515,1130,240,150,4)
    apron(4710,-4910,1150,115,115,-14)
    # The western arm and its turning basin sit below the original headland.
    # Leave the hills intact beyond the dredged basin and the eastern outlet.
    apron(4210,-5150,700,220,205,-14)
    apron(5330,-5090,610,170,240,-22)
    apron(5640,-3680,155,710,150,6)
    apron(2500,-2410,400,170,260,13)
    apron(-2200,-700,240,175,520,56)
    apron(-1610,-930,95,60,330,56)
    # Cut a gentle shelf along the foothills for the bus convoy. Keep the
    # assembly ground level and taper the shoulders back into the survey.
    route = next(f["pts"] for f in FEATURES if f.get("name") == "Kinpoku shelter road")
    levels = [15,19,25,42,56,56,56,56,56,56,43,39,38,29,21,14,11,9]
    assert len(route) == len(levels)
    nearest = np.full_like(h, np.inf)
    grade = h.copy()
    for i, ((ax,az),(bx,bz)) in enumerate(zip(route,route[1:])):
        dx,dz = bx-ax,bz-az
        t = np.clip(((x-ax)*dx+(z-az)*dz)/(dx*dx+dz*dz),0,1)
        delta = np.hypot(x-ax-dx*t,z-az-dz*t)
        use = delta < nearest
        nearest[use] = delta[use]
        grade[use] = levels[i] + (levels[i+1]-levels[i])*t[use]
    blend(grade,1-smooth((nearest-120)/230))
    # Carry the street grade across the last block and the edge of the city.
    # At long range the coarse terrain grid otherwise cuts through this junction.
    apron(-3900,790,215,165,275,15)
    # Recompute distance after all reclamation. Negative values are water.
    shore = dist(h > 0)
    assert max(h[0].max(),h[-1].max(),h[:,0].max(),h[:,-1].max()) < 0
    np.stack([h,shore]).astype("<f4").tofile(folder/"sado.raw")


def landscape():
    for i,inland in enumerate([-2130,-1425]):
        pts = [mano(a,inland-b) for a,b in [(-3600,670),(-2850,260),(-2100,80),
               (-1150,0),(1150,0),(2100,80),(2850,260),(3600,670)]]
        feature("wall",name=["MANO OUTER","MANO INNER"][i],pts=pts,sea=mano(0,-7600),
                top=66,hw=30,face=0,back=0,env_hw=0,env_run=30,env_top=10,
                hp=2000,land_band=740 if not i else 300,
                ramps=[[.18,1],[.40,-1],[.60,1],[.82,-1]])
        for k,a in enumerate([-1000,0,1000]):
            point(f"front_{i*3+k+1}",*mano(a,inland),"front",line=i+1,yaw=53.13,
                  name=f"{['OUTER','INNER'][i]} WALL {k+1} / DECK")
    for k,a in enumerate([-1700,0,1700]):
        point(f"landing_{k+1}",*mano(a,-2460),"landing",sea=mano(a,-3380),yaw=-126.87,
              name=f"MANO BEACH {k+1}")
    road("Gun road",[mano(a,b) for a,b in [(-2760,-2010),(-2100,-1855),
         (-1150,-1780),(1150,-1780),(2100,-1855),(2760,-2010)]])


def towns():
    # Districts are painted in order, from the outskirts to individual sites.
    # Keep low eaves and shop fronts on the bay road. Apartments, schools
    # and open squares separate the old streets from the civic centre.
    def ward(box, zone, yards):
        return dict(zone=zone, poly=rect(*box), yards=yards.split())

    city("sado_mano","MANO",-3900,2625,10,5,[
        district((-2600,-1340,2600,1340),"slabs hall school slabs hall step"),
        district((-1600,-800,1680,920),"slabs hall step hall tower slabs"),
        district((-790,-550,730,600),"step tower tower step hall"),
        ward((-2330,-980,-1680,-450),"suburb","meadow"),
        ward((-1480,-1210,-600,-815),"outer","market plaza"),
        ward((-560,-1240,280,-840),"suburb","lane"),
        ward((330,-1210,1390,-835),"outer","parking meadow"),
        ward((1540,-1110,2050,-760),"industrial","lorries storage"),
        ward((-890,-820,-285,-510),"suburb","lane"),
        ward((-310,-800,10,-200),"outer","parking"),
        ward((30,-650,515,-215),"mid","plaza parking"),
        ward((210,35,660,355),"core","plaza"),
        district((-500,-215,0,100),"plaza"),
        ward((-2190,245,-2010,705),"suburb","meadow"),
        ward((1350,-220,1940,255),"outer","parking"),
        ward((2010,720,2440,1190),"industrial","works storage"),
        ward((430,890,920,1240),"suburb","meadow"),
        district((-1560,670,-710,1250),"school hall lawn"),
        ward((-274,-255,-8,-5),"park","precinct")],
        [-1500,0,1500],[-1000,0,1000])
    # The port end is a mix of sheds, freight aprons and market streets.
    # Smaller houses climb back from the lake, with a short hotel row.
    city("sado_ryotsu","RYOTSU",2500,-4000,3,4,[
        district((-850,-1100,850,1100),"slabs hall school hall"),
        ward((-760,-1000,-445,-530),"industrial","lorries works"),
        ward((-290,-980,430,-510),"outer","market"),
        ward((530,-1000,760,-550),"industrial","storage"),
        district((-280,-500,520,180),"tower step hall"),
        ward((0,-510,260,0),"mid","plaza"),
        ward((340,-450,735,110),"outer","garden parking"),
        ward((-730,-360,-440,60),"suburb","lane"),
        ward((-85,340,225,780),"suburb","lane"),
        district((-540,260,-100,815),"school hall"),
        ward((-235,-470,-10,-270),"park","precinct")],
        [-500,0,500],[-500,500])


def settlements():
    towns()
    # The first two intervals stay straight at each gate for the kerb cuts.
    def exit_at(a):
        return [mano(a,b) for b in (1250,1430,1610)]
    road("Kuninaka expressway",exit_at(0)+[[-1800,1350],[-460,1220],[710,610],
         [1620,110],[2250,-370],[2630,-1100],[2500,-1830],[2500,-2410],
         [2500,-2700],[2500,-3000]],True)
    road("Kinpoku shelter road",exit_at(-1500)+[[-2980,200],[-2210,-230],[-2200,-510],
         [-2200,-700],[-2200,-890],[-2110,-1050],[-1590,-930],[-780,-900],[-145,-1290],[280,-1950],[910,-2210],[1540,-2330],
         [2000,-2510],[2000,-2740],[2000,-3000]])
    road("Kamo shore road",exit_at(1500)+[[-930,2800],[550,2570],[1880,2020],
         [3010,1450],[4210,830],[5160,70],[5590,-1100],[5910,-2320],
         [5640,-3100],[5640,-4010],[5540,-4380],[5060,-4500],[4500,-4500]])
    road("Quay approach",[[3250,-4500],[3500,-4500],[3760,-4500],[4500,-4500]])
    road("Orchard link",[[-1590,-930],[-1320,-420],[-1180,150],[-1380,690],[-1800,1350]])
    road("East link",[[710,610],[540,1390],[550,2570]])
    road("Last line",[[2000,-2510],[2500,-2410],[2760,-2070],[3230,-1540],[3500,-720],
                      [3840,115],[4210,830]])
    for name,c,r in [("HATANO",[-430,-60],310),("NIIBO",[1530,1280],360),
                     ("SAWANE",[-3640,-230],250),("KAMO",[4920,40],260)]:
        feature("town", id=name.lower(),name=name,style="city",c=c,r=r,
                houses=95,dress=True,gardens=True,ring=False)
    feature("town",id="warehouses",name="WEST FREIGHT",style="works",c=[1210,-3490],
            r=340,houses=38,export=False)
    feature("farp", id="reserve", c=[-35,3350], r=155, yaw=0, start=True)
    road("Reserve access",[[550,2570],[270,2980],[60,3250]])
    feature("pad",id="recovery",c=[4030,-4400],r=68,level=4,yaw=0)
    feature("sado_terminal",shelter=[-2200,-700],junction=[2500,-2410],
            quay=[4600,-4700],piers=[3850,4600,5350])
    for name,(x,z),yaw,alt in [("walls",mano(0,-2660),-53.13,160),("city",mano(0,-1160),-53.13,42),
                               ("retreat",[-2210,-230],-1,75),("port",[2840,-4500],-87,100)]:
        point("fly_"+name,x,z,"start",yaw=yaw,alt=alt,
              name=dict(walls="BAY OVERFLIGHT",city="MANO AVENUES",retreat="SHELTER ROAD",port="RYOTSU TOWN")[name])
    for mark, label, xy in [
        ("mano_centre","MANO CROSSROADS",mano(0,0)),
        ("mano_west","SHELTER EXIT",mano(-1500,1250)),
        ("mano_main","EXPRESSWAY EXIT",mano(0,1250)),
        ("mano_east","KAMO EXIT",mano(1500,1250)),
        ("orchard","ORCHARD TURN",[-1590,-930]),
        ("east_link","EAST LINK",[710,610]),
        ("shore_turn","LAKESHORE TURN",[4210,830]),
        ("port_gate","RYOTSU SOUTH GATE",[2500,-3000]),
        ("quay_road","FERRY APPROACH",[3500,-4500]),
        ("reserve_pad","RESERVE PAD",[-35,3350])]:
        point(mark,*xy,name=label)
    point("help_1",-2200,-700,"help",name="KINPOKU SHELTER")
    point("help_2",2500,-2410,"help",name="LAST LINE")
    for i,x in enumerate([3850,4600,5350]):
        point(f"extract_{i+1}",x,-4670,"extract",name=f"RYOTSU {i+1}")
    point("recovery",4030,-4400,"extract",name="RECOVERY PAD")


if __name__ == "__main__":
    args = argparse.ArgumentParser()
    args.add_argument("--towns-only",action="store_true",help="Write both city plans without changing the terrain or mission markers")
    args.add_argument("tiles",type=Path,nargs="?",help="Directory with N37E138.hgt.gz and N38E138.hgt.gz")
    opts = args.parse_args()
    if opts.towns_only:
        towns()
        raise SystemExit(0)
    tiles = opts.tiles
    if tiles is None:
        args.error("provide a tile directory or --towns-only")
    landscape()
    settlements()
    survey(tiles)
    save("zones/sado.json",dict(id="sado",name="SADO ISLAND",name_ja="佐渡島",
        about="Mano Bay, the double wall and the road across the plain to Ryotsu. Flight test.",
        _source="Adapted from Mapzen Terrain Tiles on AWS. SRTM and GMTED2010 courtesy of USGS. ETOPO1 from NOAA. See docs/maps/sado.md.",
        _bake="Use tools/gen_sado.py and tools/check_sado.gd for the island heightfield.",
        seed=19980924,heights="res://data/zones/sado_h.bin",map="res://data/zones/sado_map.bin",
        beach_paint="res://data/zones/sado_beach.bin",beach_obstacles=True,
        sea=dict(level=0, colour_deep=[.055,.135,.19],colour_shallow=[.13,.32,.34],waves=.52),
        horizon_sea=[[-180,180]],chaff_allowed=True,
        road=[0,1,0,1,0,1000000],road_z=[-16000,-15900],road_style="city",arterial_streets=True,
        terrain=dict(base=15,roll=8,rough=2.2),front_band=False,no_front=True,
        far_roads=True,traffic_draw_margin=2400,traffic_spacing_m=360,
        cover=dict(farm=.92,forest=.82,treeline=910,hill_min=1,farm_max=130,trees=.55,
                   tree_near=90,tree_mid=240,city_farm=[120,360]),
        farms=25,features=FEATURES,waypoints=POINTS))
