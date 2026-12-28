"""Retain surface patches on closed tile boundaries and lock tile edges across LODs."""
from pathlib import Path
import struct, hive_slim, json
import numpy as np
from scipy import ndimage


def source(raw):
    offset=4
    for i in range(struct.unpack_from("<I",raw)[0]):
        x,y,z,r,lod,sec,n,k=struct.unpack_from("<4f4I",raw,offset)
        offset+=32
        if lod==0:
            v=np.frombuffer(raw,'<f4',3*n,offset).reshape(-1,3)
            normals=np.frombuffer(raw,'<f4',3*n,offset+12*n).reshape(-1,3)
            attrs=np.frombuffer(raw,'u1',4*n,offset+24*n).reshape(-1,4)
            tri=np.frombuffer(raw,'<u4',k,offset+28*n).reshape(-1,3)
            yield sec,np.array([x,y,z],dtype='f'),r,v,normals,attrs,tri
        offset+=28*n+4*k


def sunlight(raw):
    """Project all surface samples into the sun's view. Reuse the baked
    visibility channel at every LOD, with no runtime shadow maps."""
    height = np.full((1760,1400),-100.,dtype="f")
    def project(p):
        x,y,z = p.T
        return ((.91*x-.42*z+y/.735+2660)*.25,(.42*x+.91*z+2660)*.25)
    for _,c,r,p,_,_,_ in source(raw):
        if c[1]+r<4:
            continue
        q = p[p[:,1]+c[1]>=4]+c
        # Ignore the invisible hard stop around the playable square.
        q=q[np.max(np.abs(q[:,[0,2]]),axis=1)<1890]
        u,v=project(q)
        np.maximum.at(height,(np.rint(u).astype(int),np.rint(v).astype(int)),q[:,1])
    # Bridge the gaps between neighbouring 4 m samples in the light plane.
    field=ndimage.maximum_filter(height,size=3)
    def bake(world,attrs):
        sky=world[:,1]>=4
        if not sky.any():
            return attrs
        out=attrs.copy()
        pts=world[sky]
        roof=ndimage.map_coordinates(field,project(pts),order=1)
        light=np.clip((pts[:,1]+12.-roof)/6.,.06,1.)
        out[sky,2]=np.minimum(out[sky,2],np.rint(light*255))
        return out
    return bake


def refine(zone):
    layout=zone/'hive_spire_layout.json'
    data=json.loads(layout.read_bytes())
    if data["stats"].get("locked_edges"):
        return
    mesh=zone/"hive_spire_mesh.bin"
    raw=hive_slim.unpack(mesh.read_bytes())
    light=sunlight(raw)
    chunks=[]
    def add(sec,c,r,p,n,mask,tri):
        # The artificial square flight limit is collision only. Keep the
        # eroded ground rising to meet the backdrop.
        world=p+c
        mask=light(world,mask)
        if c[1]>-180 and np.any(np.abs(c[[0,2]])>1680):
            edge=(np.abs(world[:,[0,2]]).max(axis=1)>1890)&(world[:,1]>0)
            tri=tri[~edge[tri].all(axis=1)]
        if not len(tri):
            return
        chunks.append((sec,0,(c,r,p,n,mask,tri)))
        fixed=(((world-2)%192)==0).any(axis=1)
        for lod,w in [(1,8.),(2,16.)]:
            cell=np.floor(p/w).astype('i')
            code=cell[:,0]*10000+cell[:,1]*100+cell[:,2]
            code[fixed]=10000000+np.arange(fixed.sum())
            _,sel,remap=np.unique(code,return_index=True,return_inverse=True)
            ix=remap[tri]
            ix=ix[(ix[:,0]!=ix[:,1])&(ix[:,0]!=ix[:,2])&(ix[:,1]!=ix[:,2])]
            if len(ix):
                chunks.append((sec,lod,(c,r,p[sel],n[sel],mask[sel],ix.astype('<u4'))))
    for chunk in source(raw):
        add(*chunk)
    chunks=hive_slim.slim_all([(s,l,(*a[:-1],a[-1].ravel())) for s,l,a in chunks])
    mesh.write_bytes(hive_slim.pack(b"HVM2",hive_slim.mesh_bytes(chunks)))
    data['stats']['locked_edges']=True
    for i in range(3):
        data['stats']['tris_lod%d'%i]=sum(len(a[-1])//3 for s,l,a in chunks if l==i)
    layout.write_text(json.dumps(data,separators=(",",":")))
    print(data["stats"])


if __name__=='__main__':
    refine(Path(__file__).resolve().parents[1]/"data/zones")
