"""Build the wing's walkable surface at 12 m from the packed, final rock."""
import json
import struct
import hive_slim
from pathlib import Path
import numpy as np
from scipy.spatial import cKDTree
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components


def unpack(file):
    raw = file.read_bytes()
    return hive_slim.unpack(raw)


def routes(zone, stride=3):
    path = zone / "hive_spire_layout.json"
    layout = json.loads(path.read_bytes())
    points = zone / "hive_spire_points.json"
    wp = json.loads(points.read_bytes())
    graph = layout["graph"]
    # Two floors at the same x,z. Use the actual core hub.
    wp["waypoints"]["vox_core"]["y"] = graph["verts"][graph["names"]["core"]]["p"][1]
    data = unpack(zone/"hive_spire_floors.bin")
    x0,z0,step,nx,nz,nf = struct.unpack_from("<3f3I",data)
    idx = np.frombuffer(data,"<i4",nx*nz+1,24)
    fy = np.frombuffer(data,"<f4",nf,24+idx.nbytes)
    raw = unpack(zone/"hive_spire_sdf.bin")
    _,y0,_,_,b,bx,by,bz,_,sx,sy,sz,count = struct.unpack_from("<4f4If4I",raw)
    lookup = np.frombuffer(raw,"<i4",bx*by*bz,52).reshape(bx,by,bz)
    rock = np.frombuffer(raw,"u1",count*b**3,52+lookup.nbytes+sx*sy*sz).reshape(count,b,b,b)

    def clearance(x,y,z):
        k = np.rint((y-y0)/step-.5).astype(int)
        brick = lookup[x//b,k//b,z//b]
        d = rock[np.maximum(brick,0),x%b,k%b,z%b]
        return np.where(brick<0,np.where(brick==-2,63,-63),d*.5-64)

    # Leave room for the TSF hull and each solid turret. Tighter than the stock
    # 30 m defence exclusion so the wing can pass through the narrows.
    cols = np.repeat(np.arange(nx*nz),np.diff(idx))
    ix,iz = cols//nz,cols%nz
    use = (ix%stride==0)&(iz%stride==0)&(fy<238)
    x,z,y = ix[use],iz[use],fy[use]
    pos = np.column_stack([x0+(x+.5)*step,y,z0+(z+.5)*step])
    valid = (clearance(x,y+16,z)>=9)&(clearance(x,y+9,z)>=5.5)
    planar = cKDTree(pos[:,[0,2]])
    for solid in layout["solids"]:
        cx,cz=solid["c"]
        nearby = planar.query_ball_point((cx,cz),solid["r"]+6.5)
        valid[nearby] &= ((y[nearby]>solid["y1"])|(y[nearby]+18<solid["y0"]))
    verts = pos[valid]
    cells = {}
    for i,(a,c) in enumerate(zip(x[valid].tolist(),z[valid].tolist())):
        cells.setdefault((a,c),[]).append(i)
    polys = []
    for (a,c),ids in cells.items():
        for i in ids:
            q = [i]
            for key in [(a+stride,c),(a+stride,c+stride),(a,c+stride)]:
                near = cells.get(key,[])
                if not near:
                    break
                n = min(near,key=lambda j: abs(verts[j,1]-verts[i,1]))
                # Check all four sides. A 45-degree diagonal spans sqrt(2)
                # times as much terrain and can climb farther than a side.
                limit = stride*step*.86
                if abs(verts[n,1]-verts[q[-1],1])>limit or (len(q)==3 and abs(verts[n,1]-verts[i,1])>limit):
                    break
                q.append(n)
            if len(q)==4:
                polys.append(q)
    # A corner touch is insufficient. Keep only joined, shared-edge polygons.
    links,owner=[],{}
    for i,q in enumerate(polys):
        for a,c in zip(q,q[1:]+q[:1]):
            key = tuple(sorted((a,c)))
            if key in owner:
                links.append((owner[key],i))
            owner[key]=i
    A,B = np.array(links).T
    sparse = coo_matrix((np.ones(len(A)),(A,B)),shape=(len(polys),len(polys)))
    n,components = connected_components(sparse,directed=False)
    sizes = np.bincount(components)
    polys = np.array(polys)[components==np.argmax(sizes)]
    used,remap = np.unique(polys.ravel(),return_inverse=True)
    verts = verts[used]
    tree=cKDTree(verts)
    for name,point in wp["waypoints"].items():
        d,i = tree.query([point[k] for k in "xyz"])
        print(name,round(d,2),verts[i])
        if d>12:
            if stride>2:
                return routes(zone,2)
            raise RuntimeError("No joined floor at "+name)
    print("Main navmesh",len(polys),"quads",len(verts),"vertices")
    layout["nav"]["sections"]=[dict(name="spire",verts=verts.round(2).tolist(),polys=remap.reshape(-1,4).tolist())]
    layout["stats"]["nav_quads"]=len(polys)
    path.write_text(json.dumps(layout,separators=(",",":")))
    points.write_text(json.dumps(wp,indent=2))


if __name__=="__main__":
    routes(Path(__file__).resolve().parents[1]/"data/zones")
