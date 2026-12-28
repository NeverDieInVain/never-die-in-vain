"""Dumps the Shiranui reference (models-inbox/s94b/s94b_meshy.glb) for tools/s94_trace.py: vertices, triangles, per-vertex paint.
Run: blender -b --python tools/blender/s94_trace_dump.py -- out.npz"""
import bpy, sys
import numpy as np
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=r"C:/Claude Code/Fourth Project/models-inbox/s94b/s94b_meshy.glb")
o=[o for o in bpy.data.objects if o.type=='MESH'][0]; me=o.data; me.transform(o.matrix_world)
v=np.zeros(len(me.vertices)*3,np.float32); me.vertices.foreach_get("co",v); v=v.reshape(-1,3)
me.calc_loop_triangles(); f=np.zeros(len(me.loop_triangles)*3,np.int32); me.loop_triangles.foreach_get("vertices",f)
img=None
for n in me.materials[0].node_tree.nodes:
    if n.type=='TEX_IMAGE': img=n.image; break
W,H=img.size; px=np.array(img.pixels[:],np.float32).reshape(H,W,-1)[:,:,:3]
uv=np.zeros(len(me.loops)*2,np.float32); me.uv_layers.active.data.foreach_get("uv",uv); uv=uv.reshape(-1,2)
lv=np.zeros(len(me.loops),np.int32); me.loops.foreach_get("vertex_index",lv)
cx=np.clip((uv[:,0]%1)*W,0,W-1).astype(int); cy=np.clip((uv[:,1]%1)*H,0,H-1).astype(int)
lc=px[cy,cx]
col=np.zeros((len(v),3)); cnt=np.zeros(len(v))
np.add.at(col,lv,lc); np.add.at(cnt,lv,1); col/=np.maximum(cnt,1)[:,None]
np.savez_compressed(sys.argv[-1],v=v,f=f.reshape(-1,3),c=col.astype(np.float32))
print("DUMP",v.shape,img.size)
