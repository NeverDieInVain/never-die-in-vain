"""Shared Blender helpers for skeletal BETA models baked to vertex animation textures (VAT).

Used by tools/blender/destroyer_v2.py (and meant for the Tank-class and the others: see
docs/art/beta/vat_pipeline.md). Three parts:

1. Authoring poses from joint positions (`Rig`): you say where each bone's head and tail should be
   (or give it a rigid transform), in armature space, and `Rig.key(frame)` keys the pose bones so
   the armature matches. Rest frames are built the same way, so twist stays consistent. Legs:
   `two_bone_ik` (hip, target, lengths, pole) gives the knee.

2. Baking (`bake_vat`): the deformed mesh (armature modifier) evaluated at each frame of each
   action, written as a "VAT pack" folder that tools/vat_import.gd turns into Godot resources:
     mesh.json   rest mesh: per vertex position, normal, colour (rgba), uv (part, surface),
                 group (corpse damage group); triangles; axis already converted to Godot's
                 (x right, y up, z back: front is -z). One Godot vertex per Blender vertex, so the
                 VAT column of a vertex is its index (split hard edges in Blender: EdgeSplit).
     pos.bin     float32 x, y, z per vertex per frame, frames of every cycle back to back.
     nrm.bin     float32 normal x, y, z likewise.
     cycles.json [{name, start, frames, fps, loop}] (start: the first frame's row in the texture)
                 plus anything the caller adds (e.g. footfall phases).
   Blender (x, y, z) -> Godot (x, z, y): Blender front is -Y, up +Z. (A reflection: triangle
   winding is swapped on export to keep faces facing out.)

3. Rendering (`setup_render`, `render_still`, `look_at`): EEVEE stills from a camera aimed at a
   point, lit by a sun and a grey world, for review sheets.

Pure bpy + mathutils; nothing from the internet. Run Blender headless:
  blender -b --python tools/blender/<model>.py -- <args>
"""
import json
import math
import os
import struct

import bpy
from mathutils import Matrix, Quaternion, Vector


def G(x, y, z):
    """A point given in Godot's frame (x right, y up, z back) as a Blender vector."""
    return Vector((x, z, y))


def to_godot(v):
    return (v[0], v[2], v[1])


# --- frames and rigid transforms ------------------------------------------------------------

def frame(head, tail, hint):
    """A bone-like frame: y along head->tail, x from `hint` (made perpendicular), z = x cross y."""
    y = (tail - head).normalized()
    x = hint - y * hint.dot(y)
    if x.length < 1e-6:
        x = Vector((1, 0, 0)) - y * y.x
    x.normalize()
    z = x.cross(y)
    m = Matrix.Identity(4)
    for i in range(3):
        m[i][0] = x[i]
        m[i][1] = y[i]
        m[i][2] = z[i]
        m[i][3] = head[i]
    return m


def rot_about(pivot, mat3):
    """A 4x4: rotate by mat3 about the point `pivot`."""
    return Matrix.Translation(pivot) @ mat3.to_4x4() @ Matrix.Translation(-pivot)


def euler3(pitch=0.0, yaw=0.0, roll=0.0):
    """A rotation in the creature's terms (Blender frame, front -Y): pitch about X (+ nose up),
    yaw about Z (+ to its left), roll about Y (+ right side down)."""
    return (Matrix.Rotation(yaw, 3, 'Z') @ Matrix.Rotation(-pitch, 3, 'X') @ Matrix.Rotation(roll, 3, 'Y'))


def two_bone_ik(root, target, la, lb, pole):
    """Knee position for a two-segment chain root -> knee -> target (lengths la, lb), bending
    toward `pole` (a direction). Unreachable targets: the chain straightened toward it."""
    d = target - root
    dist = d.length
    dist = max(min(dist, la + lb - 1e-4), abs(la - lb) + 1e-4)
    dn = d.normalized()
    a = (la * la - lb * lb + dist * dist) / (2.0 * dist)
    h = math.sqrt(max(la * la - a * a, 0.0))
    p = pole - dn * pole.dot(dn)
    if p.length < 1e-6:
        p = Vector((0, 0, 1)) - dn * dn.z
    p.normalize()
    return root + dn * a + p * h


class Rig:
    """Keys an armature's pose bones from armature-space rigid transforms (T: rest -> posed)."""

    def __init__(self, arm_obj):
        self.obj = arm_obj
        self.rest = {b.name: b.matrix_local.copy() for b in arm_obj.data.bones}
        self.parent = {b.name: (b.parent.name if b.parent else None) for b in arm_obj.data.bones}
        self.order = [b.name for b in arm_obj.data.bones]  # (parents come first)
        self.T = {}
        self.prevq = {}
        for pb in arm_obj.pose.bones:
            pb.rotation_mode = 'QUATERNION'

    def reset(self):
        self.T = {n: Matrix.Identity(4) for n in self.order}
        self.prevq = {}

    def set(self, name, T):
        self.T[name] = T

    def basis(self, name):
        R = self.rest[name]
        T = self.T.get(name, Matrix.Identity(4))
        p = self.parent[name]
        Tp = self.T.get(p, Matrix.Identity(4)) if p else Matrix.Identity(4)
        return R.inverted() @ Tp.inverted() @ T @ R

    def apply(self):
        for n in self.order:
            self.obj.pose.bones[n].matrix_basis = self.basis(n)

    def key(self, frame_no):
        for n in self.order:
            pb = self.obj.pose.bones[n]
            loc, q, sc = self.basis(n).decompose()
            pq = self.prevq.get(n)
            if pq is not None and pq.dot(q) < 0.0:
                q = -q
            self.prevq[n] = q.copy()
            pb.location = loc
            pb.rotation_quaternion = q
            pb.scale = sc
            pb.keyframe_insert("location", frame=frame_no)
            pb.keyframe_insert("rotation_quaternion", frame=frame_no)
            pb.keyframe_insert("scale", frame=frame_no)


def new_action(arm_obj, name):
    """A fresh action on the armature (kept with a fake user), ready for Rig.key()."""
    act = bpy.data.actions.get(name)
    if act:
        bpy.data.actions.remove(act)
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    if arm_obj.animation_data is None:
        arm_obj.animation_data_create()
    arm_obj.animation_data.action = act
    return act


def use_action(arm_obj, act):
    ad = arm_obj.animation_data or arm_obj.animation_data_create()
    ad.action = act
    slots = getattr(act, "slots", None)
    if slots and len(slots) > 0 and hasattr(ad, "action_slot"):
        try:
            ad.action_slot = slots[0]
        except Exception:
            pass


# --- the VAT bake ---------------------------------------------------------------------------

# (WELD_NORMALS, opt-in: a mesh split along many UV seams (one uv a vertex) shades each copy on its own, every seam a
# crease; on, the copies standing at one place in the rest pose share their mean normal, frame by frame. The Grappler
# v5 on Meshy's sliver uvs: tools/blender/grappler_v5.py, the Developer 2026-11-15 "all decimated and butchered".)
WELD_NORMALS = False
_weld = {}


def _weld_groups(obj):
    import numpy as np
    me = obj.data
    n = len(me.vertices)
    key = (obj.name, n)
    if key not in _weld:
        co = np.empty(n * 3, np.float32)
        me.vertices.foreach_get("co", co)
        _, inv = np.unique(np.round(co.reshape(-1, 3) * 1000.0).astype(np.int64), axis=0, return_inverse=True)
        _weld[key] = inv.ravel()
    return _weld[key]


def weld_normals(obj, nr):
    import numpy as np
    inv = _weld_groups(obj)
    a = np.asarray(nr, np.float64).reshape(-1, 3)
    s = np.zeros((inv.max() + 1, 3))
    np.add.at(s, inv, a)
    m = s[inv]
    m /= np.maximum(np.linalg.norm(m, axis=1, keepdims=True), 1e-9)
    return m.ravel().tolist()


def _eval_mesh(obj, dg):
    ev = obj.evaluated_get(dg)
    me = ev.to_mesh()
    n = len(me.vertices)
    co = [0.0] * (n * 3)
    me.vertices.foreach_get("co", co)
    nr = [0.0] * (n * 3)
    me.vertex_normals.foreach_get("vector", nr)
    ev.to_mesh_clear()
    if WELD_NORMALS:
        nr = weld_normals(obj, nr)
    return n, co, nr


def write_mesh_json(obj, path, extra=None):
    """The rest mesh (no modifiers evaluated beyond what's applied) in Godot's frame."""
    me = obj.data
    n = len(me.vertices)
    col = me.color_attributes.get("Col")
    part = me.attributes.get("part")
    surf = me.attributes.get("surf")
    grp = me.attributes.get("grp")
    verts, norms, cols, uvs, grps = [], [], [], [], []
    for v in me.vertices:
        verts.extend(to_godot(v.co))
    vn = [c for nv in me.vertex_normals for c in nv.vector]
    if WELD_NORMALS:
        vn = weld_normals(obj, vn)
    for i in range(n):
        norms.extend(to_godot(vn[i * 3:i * 3 + 3]))
    for i in range(n):
        c = col.data[i].color if col else (1, 1, 1, 1)
        cols.extend([round(c[0], 4), round(c[1], 4), round(c[2], 4), round(c[3], 4)])
        uvs.extend([part.data[i].value if part else 0.0, surf.data[i].value if surf else 0.0])
        grps.append(grp.data[i].value if grp else 0)
    tris = []
    me.calc_loop_triangles()
    for t in me.loop_triangles:
        a, b, c = t.vertices
        tris.extend([a, c, b])  # (the axis swap mirrors: swap the winding back)
    data = {"vertex_count": n, "verts": [round(x, 5) for x in verts], "normals": [round(x, 4) for x in norms],
            "colors": cols, "uv": uvs, "groups": grps, "tris": tris}
    if extra:
        data.update(extra)
    with open(path, "w") as f:
        json.dump(data, f)
    return n


def bake_vat(arm_obj, mesh_obj, cycles, out_dir, extra_meta=None, mesh_extra=None):
    """cycles: [{name, action, frames, fps, loop, first}] - `frames` samples: a loop samples
    frames first .. first + frames - 1 (the cycle's last key = its first, not repeated); a
    one-shot samples first .. first + frames - 1 inclusive of its end pose. Writes the pack.
    mesh_extra: more keys for mesh.json (e.g. the Destroyer's crest_lod index lists)."""
    os.makedirs(out_dir, exist_ok=True)
    scene = bpy.context.scene
    n_v = write_mesh_json(mesh_obj, os.path.join(out_dir, "mesh.json"), mesh_extra)
    meta = []
    row = 0
    with open(os.path.join(out_dir, "pos.bin"), "wb") as fp, open(os.path.join(out_dir, "nrm.bin"), "wb") as fn:
        for cy in cycles:
            use_action(arm_obj, cy["action"])
            for k in range(cy["frames"]):
                scene.frame_set(cy["first"] + k)
                dg = bpy.context.evaluated_depsgraph_get()
                n, co, nr = _eval_mesh(mesh_obj, dg)
                assert n == n_v, "the deformed mesh's vertex count changed"
                pos = []
                nrm = []
                for i in range(n):
                    pos.extend((co[i * 3], co[i * 3 + 2], co[i * 3 + 1]))
                    nrm.extend((nr[i * 3], nr[i * 3 + 2], nr[i * 3 + 1]))
                fp.write(struct.pack("<%df" % len(pos), *pos))
                fn.write(struct.pack("<%df" % len(nrm), *nrm))
            meta.append({"name": cy["name"], "start": row, "frames": cy["frames"], "fps": cy["fps"], "loop": cy["loop"]})
            row += cy["frames"]
    info = {"vertex_count": n_v, "total_frames": row, "cycles": meta}
    if extra_meta:
        info.update(extra_meta)
    with open(os.path.join(out_dir, "cycles.json"), "w") as f:
        json.dump(info, f, indent=1)
    return info


# --- review renders -------------------------------------------------------------------------

def vertex_colour_material(name="vcol", rough_attr=None):
    """A material showing the 'Col' colour attribute (sRGB-ish values stored linear in Blender:
    converted so renders match the game's COLOR.rgb); alpha < 0.75 (chitin) a little glossier."""
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    for nd in list(nt.nodes):
        nt.nodes.remove(nd)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    attr = nt.nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "Col"
    gamma = nt.nodes.new("ShaderNodeGamma")
    gamma.inputs[1].default_value = 2.2
    nt.links.new(attr.outputs["Color"], gamma.inputs[0])
    nt.links.new(gamma.outputs[0], bsdf.inputs["Base Color"])
    # roughness: chitin (alpha 0.5) 0.32, flesh 0.55
    mr = nt.nodes.new("ShaderNodeMapRange")
    mr.inputs["From Min"].default_value = 0.5
    mr.inputs["From Max"].default_value = 1.0
    mr.inputs["To Min"].default_value = 0.32
    mr.inputs["To Max"].default_value = 0.58
    nt.links.new(attr.outputs["Alpha"], mr.inputs["Value"])
    nt.links.new(mr.outputs["Result"], bsdf.inputs["Roughness"])
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return m


def setup_render(res=(960, 720), bg=(0.42, 0.44, 0.47)):
    sc = bpy.context.scene
    sc.render.engine = 'BLENDER_EEVEE'
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.resolution_percentage = 100
    sc.render.film_transparent = False
    sc.render.image_settings.file_format = 'PNG'
    try:
        sc.view_settings.view_transform = 'Standard'
    except Exception:
        pass
    w = sc.world or bpy.data.worlds.new("World")
    sc.world = w
    w.use_nodes = True
    bgn = w.node_tree.nodes.get("Background")
    if bgn:
        bgn.inputs[0].default_value = (bg[0], bg[1], bg[2], 1.0)
        bgn.inputs[1].default_value = 0.9
    sun = bpy.data.objects.get("Sun")
    if sun is None:
        ld = bpy.data.lights.new("Sun", 'SUN')
        ld.energy = 3.2
        ld.angle = math.radians(8)
        sun = bpy.data.objects.new("Sun", ld)
        sc.collection.objects.link(sun)
    sun.rotation_euler = (math.radians(50), math.radians(-12), math.radians(-35))
    cam = bpy.data.objects.get("Cam")
    if cam is None:
        cd = bpy.data.cameras.new("Cam")
        cam = bpy.data.objects.new("Cam", cd)
        sc.collection.objects.link(cam)
    sc.camera = cam
    return cam


def look_at(cam, eye, target, lens=40.0, ortho=0.0):
    cam.location = eye
    d = (target - eye).normalized()
    cam.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()
    cam.data.lens = lens
    if ortho > 0.0:
        cam.data.type = 'ORTHO'
        cam.data.ortho_scale = ortho
    else:
        cam.data.type = 'PERSP'
    cam.data.clip_end = 2000.0


def render_still(path):
    sc = bpy.context.scene
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
