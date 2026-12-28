"""Measure open cuts in the final floor grid and minimum routes on the BETA graph."""
import json
import struct
import numpy as np
from scipy.sparse.csgraph import dijkstra
from scipy.ndimage import label
from scipy.spatial import cKDTree
from spire_routes import unpack
from spire_mesh import source


def measure(zone, ground):
    layout = json.loads((zone/'hive_spire_layout.json').read_bytes())
    graph = layout['graph']
    names = graph['names']
    costs = np.zeros((len(names),len(names)))
    for e in graph['edges']:
        costs[e['a'],e['b']] = e['len']
    lengths = dijkstra(costs,directed=False,indices=names['core'])
    for name,i in names.items():
        if name.endswith('_lip'):
            print(name, 'route to core',round(lengths[i]),'m')
    raw = unpack(zone/'hive_spire_floors.bin')
    x0,z0,step,nx,nz,nf = struct.unpack_from('<3f3I',raw)
    ix = np.frombuffer(raw,'<i4',nx*nz+1,24)
    fy = np.frombuffer(raw,'<f4',nf,24+ix.nbytes)
    xx,zz = np.meshgrid(x0+(np.arange(nx)+.5)*step,z0+(np.arange(nz)+.5)*step,indexing='ij')
    # Columns where carving removes at least one voxel from the open surface.
    top = np.where(np.diff(ix)>0,fy[ix[1:]-1],np.inf).reshape(nx,nz)
    cuts,n = label((top < ground(xx,zz)-step)&(abs(xx)<1860)&(abs(zz)<1860))
    plates = []
    for sec,c,r,p,normals,mask,tri in source(unpack(zone/'hive_spire_mesh.bin')):
        world = p+c
        take = (world[:,1]>16)&(mask[:,3]>200)&(np.hypot(world[:,0],world[:,2])<314)
        if take.any():
            plates.append(world[take][:,[0,2]])
    tree = cKDTree(np.vstack(plates))
    mouths = 0
    for i,count in enumerate(np.bincount(cuts.ravel())):
        if not i or count<10:
            continue
        x,z = xx[cuts==i],zz[cuts==i]
        near = tree.query(np.column_stack([x,z]))[0].min()
        radial = np.hypot(x,z)
        print('cut',round(x.mean()),round(z.mean()),'range from centre',round(radial.min()),
              round(radial.max()),'nearest central plate',round(near))
        assert 1000 <= near <= 2000
        mouths += 1
    assert mouths == 4, mouths
    # Flood each cross section from its centre at 2 m spacing. This tests
    # the opening at every flyable altitude, excluding unrelated passages.
    raw = unpack(zone/'hive_spire_sdf.bin')
    ox,oy,oz,step,b,bx,by,bz,_,sx,sy,sz,nbrick = struct.unpack_from('<4f4If4I',raw)
    lookup = np.frombuffer(raw,'<i4',bx*by*bz,52).reshape(bx,by,bz)
    rock = np.frombuffer(raw,'u1',nbrick*b**3,52+lookup.nbytes+sx*sy*sz).reshape(-1,b,b,b)
    u,v = np.meshgrid(np.arange(-196,198,2),np.arange(-196,198,2))
    for cap in layout['caps']:
        nx_,_,nz_ = cap['n']
        xyz = np.array(cap['p'])+u[:,:,None]*[nz_,0,-nx_]+v[:,:,None]*[0,1,0]
        x,y,z = np.floor((xyz-[ox,oy,oz])/step).astype(int).transpose(2,0,1)
        ids = lookup[x//b,y//b,z//b]
        values = rock[ids,x%b,y%b,z%b]
        air = np.where(ids<0,ids==-2,values>=136)
        groups,_ = label(air)
        centre = groups[98,98]
        assert centre, cap
        required = np.hypot(u,v)[groups==centre].max()
        print('gate',cap['gate'],'aperture',round(required,1),'seal',cap['r'])
        assert required < cap['r'], cap



if __name__ == '__main__':
    from gen_hive_spire import ZONE, ground
    measure(ZONE, ground)
