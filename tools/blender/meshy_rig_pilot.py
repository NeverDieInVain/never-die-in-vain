"""The default pilot body, skinned: Meshy's auto-rig of the gel suit -> the game's GLB. docs/pilot_skinned.md.

blender -b --python tools/blender/meshy_rig_pilot.py -- <female|male> <rigged.glb> <raw.glb> <out.glb> name=anim.glb ...

The gel suit's body (PilotFigure "meshy_gel" / "meshy_gel_full", the default outfit) as
tools/blender/meshy_pilot.py VARIANT=gel makes it, but one skinned mesh on Meshy's skeleton instead
of rigid pieces on our pivots:
  1. Import Meshy's rigged GLB (the raw gel model, `node tools/gpt-room/rig_pilots.mjs gel_<sex>`:
     24 bones, Mixamo-like, skinned, 4 influences) and every clip given (name=path: Meshy's
     /animations output for the same rig): each one's action renamed <name>, kept for the export.
  2. The mesh brought into the raw model's space (<raw.glb>: Meshy's rig is the raw mesh scaled to
     height_meters, the bbox maps one onto the other), where meshy_pilot.py's landmarks (B) hold,
     and welded (glTF splits it at every UV seam).
  3. FEET (the standing rule: flat boots, never heels): Meshy's gel figures have heels; the foot
     is cut off at the top of the boot cuff and the male concept body's flat armoured boot grafted
     on under each ankle (meshy_pilot.py's numbers), its skin weights from the old heeled foot
     (Data Transfer, nearest face interpolated).
  4. The suit ends at the neckline: Meshy's head and neck dropped (the same cut as meshy_pilot.py);
     the game seats its heads on the Head bone (PilotFigure).
  5. Decimated to BODY_TRIS (UVs dropped first: no slivers round the seams; the Decimate modifier
     interpolates the vertex groups, so the weights survive), re-unwrapped, the colour baked from
     the full-detail mesh (TEX px), then the gel suit's look: the gel only on the chest panel
     (gel_panel_only), the male's larger pauldrons, the neckline's skin as the dark under-layer,
     the neck's cut capped (its centre weighted as its rim), the gloss mask <out>_gel.png.
  6. A far LOD (FAR_TRIS) decimated from the near one: the same UVs and texture, the same skeleton.
  7. Back into the rig's own space (the armature untouched: Meshy's clips play as made), exported
     with all the clips; <out>.json: the GLB scene -> PilotFigure figure space transform (the same
     figure space as meshy_pilot.py's G: the sole at 0, facing -Z, women 1.61 m, men 1.70 m), tris.
Env: BODY_TRIS (4200), FAR_TRIS (700), TEX (1024).
"""
import bpy, bmesh, sys, os, json, math
import numpy as np
from mathutils import Vector, Matrix

a = sys.argv[sys.argv.index("--") + 1:]
SEX, SRC, RAW, DST = a[0], a[1], a[2], a[3]
ANIMS = [x.split("=", 1) for x in a[4:]]
BODY_TRIS = int(os.environ.get("BODY_TRIS", "4200"))
FAR_TRIS = int(os.environ.get("FAR_TRIS", "700"))
TEX = int(os.environ.get("TEX", "1024"))
INBOX = os.path.dirname(os.path.abspath(RAW))  # (the boot donor beside the raw model)

# meshy_pilot.py's VARIANT=gel landmarks (raw Meshy units, Blender Z up, the figure facing -Y): keep in step
B = {
    "female": dict(
        height=1.61, crown=0.951,
        foot_cut=-0.755,
        boot_donor="pilot-male-concept.glb", donor_cut=-0.765, donor_ground=-0.975, donor_k=0.86, graft_overlap=0.02,
        neck=(0.627, 0.672), neck_y=(-0.09, 0.07), head_x=0.072, head_z=0.70,
        neck_pivot=0.655,
        shoulder=(0.155, 0.03, 0.585), pauldron_z=0.615,
        panel=(0.435, 1.2, 0.14),
    ),
    "male": dict(
        height=1.70, crown=0.945,
        foot_cut=-0.725,
        boot_donor="pilot-male-concept.glb", donor_cut=-0.765, donor_ground=-0.975, donor_k=0.95, graft_overlap=0.02,
        neck=(0.645, 0.69), neck_y=(-0.09, 0.07), head_x=0.075, head_z=0.735,
        neck_pivot=0.68,
        shoulder=(0.2, 0.05, 0.575), pauldron_z=0.6,
        panel=(0.43, 0.8, 0.17),
        pauldron_grow=1.3,
    ),
}[SEX]

bpy.ops.wm.read_factory_settings(use_empty=True)


def imp(path):
    seen = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    return [o for o in bpy.data.objects if o not in seen]


def tri_count(m):
    m.calc_loop_triangles()
    return len(m.loop_triangles)


def world_bbox(o):
    ps = [o.matrix_world @ v.co for v in o.data.vertices]
    return Vector([min(p[i] for p in ps) for i in range(3)]), Vector([max(p[i] for p in ps) for i in range(3)])


# --- 1. the raw model's bbox; the rig; the clips
raw = imp(RAW)
rlo, rhi = world_bbox([o for o in raw if o.type == "MESH"][0])
for o in raw:
    bpy.data.objects.remove(o)
objs = imp(SRC)
arm = [o for o in objs if o.type == "ARMATURE"][0]
ob = [o for o in objs if o.type == "MESH" and o.vertex_groups][0]
for o in objs:
    if o.type == "MESH" and o != ob:
        bpy.data.objects.remove(o)  # (Meshy's stray Icosphere)
for act in list(bpy.data.actions):
    bpy.data.actions.remove(act)  # (the rig's own one-frame clip)
print("RIGP rigged mesh", tri_count(ob.data), "tris, bones", len(arm.data.bones))
for name, path in ANIMS:
    before = set(bpy.data.actions)
    new = imp(path)
    acts = [x for x in bpy.data.actions if x not in before]
    for i, act in enumerate(acts):
        act.name = name if i == 0 else "%s_%d" % (name, i)
        act.use_fake_user = i == 0
        print("RIGP clip", act.name, "frames", tuple(round(f, 2) for f in act.frame_range))
    for o in new:
        bpy.data.objects.remove(o)
for act in list(bpy.data.actions):
    if not act.use_fake_user:
        bpy.data.actions.remove(act)
arm.animation_data_create()
arm.animation_data.action = None
arm.data.pose_position = "REST"

# --- 2. into the raw model's space (world = raw), welded
mw = ob.matrix_world.copy()
glo, ghi = world_bbox(ob)
K = (ghi.z - glo.z) / (rhi.z - rlo.z)
rc, gc = (rlo + rhi) / 2, (glo + ghi) / 2
print("RIGP rigged/raw scale %.4f (x %.4f, y %.4f)" % (K, (ghi.x - glo.x) / (rhi.x - rlo.x), (ghi.y - glo.y) / (rhi.y - rlo.y)))


def to_raw(p):
    return Vector(((p.x - gc.x) / K + rc.x, (p.y - gc.y) / K + rc.y, (p.z - glo.z) / K + rlo.z))


def from_raw(p):
    return Vector(((p.x - rc.x) * K + gc.x, (p.y - rc.y) * K + gc.y, (p.z - rlo.z) * K + glo.z))


for m in list(ob.modifiers):
    ob.modifiers.remove(m)
ob.parent = None
ob.matrix_world = Matrix.Identity(4)
me = ob.data
for v in me.vertices:
    v.co = to_raw(mw @ v.co)
bm = bmesh.new()
bm.from_mesh(me)
nv0 = len(bm.verts)
bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-5)
bm.to_mesh(me)
bm.free()
print("RIGP welded", nv0, "->", len(me.vertices), "verts")


def cut_below(b, z, keep_below):
    bmesh.ops.bisect_plane(b, geom=b.verts[:] + b.edges[:] + b.faces[:], plane_co=(0, 0, z), plane_no=(0, 0, 1))
    if keep_below:
        kill = [f for f in b.faces if any(v.co.z > z + 1e-5 for v in f.verts)]
    else:
        kill = [f for f in b.faces if all(v.co.z < z + 1e-5 for v in f.verts)]
    bmesh.ops.delete(b, geom=kill, context="FACES")
    bmesh.ops.delete(b, geom=[v for v in b.verts if not v.link_faces], context="VERTS")


def leg_centre(verts, z, side, dz=0.012):
    p = [v.co for v in verts if abs(v.co.z - z) < dz and side * v.co.x > 0.03]
    xs, ys = [q.x for q in p], [q.y for q in p]
    return Vector(((min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2, z))


# --- 3. flat boots (the original kept for the weights)
orig = ob.copy()
orig.data = ob.data.copy()
bpy.context.scene.collection.objects.link(orig)
fc = B["foot_cut"]
bm = bmesh.new()
bm.from_mesh(me)
at = {side: leg_centre(bm.verts, fc + 0.012, side) for side in (1.0, -1.0)}
cut_below(bm, fc, False)
bm.to_mesh(me)
bm.free()
don = imp(os.path.join(INBOX, B["boot_donor"]))
dob = [o for o in don if o.type == "MESH"][0]
for o in don:
    if o != dob:
        bpy.data.objects.remove(o)
dob.data.transform(dob.matrix_world)
dob.matrix_world = Matrix.Identity(4)
db = bmesh.new()
db.from_mesh(dob.data)
bmesh.ops.remove_doubles(db, verts=db.verts[:], dist=1e-5)
dc, dg, dk = B["donor_cut"], B["donor_ground"], B["donor_k"]
dat = {side: leg_centre(db.verts, dc - 0.012, side) for side in (1.0, -1.0)}
cut_below(db, dc, True)
top = fc + B["graft_overlap"]
for v in db.verts:
    side = 1.0 if v.co.x > 0 else -1.0
    d0, f0 = dat[side], at[side]
    v.co = Vector((f0.x + (v.co.x - d0.x) * dk, f0.y + (v.co.y - d0.y) * dk, top + (v.co.z - dc) * dk))
db.to_mesh(dob.data)
db.free()
GROUND = top + (dg - dc) * dk
bpy.ops.object.select_all(action="DESELECT")
dob.select_set(True)
ob.select_set(True)
bpy.context.view_layer.objects.active = ob
bpy.ops.object.join()
me = ob.data
print("RIGP grafted the flat boots (x%.2f), the sole at %.3f" % (dk, GROUND))

md = ob.modifiers.new("dt", "DATA_TRANSFER")
md.object = orig
md.use_vert_data = True
md.data_types_verts = {"VGROUP_WEIGHTS"}
md.vert_mapping = "POLYINTERP_NEAREST"
md.layers_vgroup_select_src = "ALL"
md.layers_vgroup_select_dst = "NAME"
with bpy.context.temp_override(object=ob, active_object=ob):
    bpy.ops.object.modifier_apply(modifier="dt")
bpy.data.objects.remove(orig)

# --- 4. the head and neck off (meshy_pilot.py's cut: the neck only within the neck, all over the chin)
(zf, zb), (yf, yb) = B["neck"], B["neck_y"]


def neck_z(y):
    t = min(1.0, max(0.0, (y - yf) / (yb - yf)))
    return zf + (zb - zf) * t


def is_head(p):
    return (abs(p[0]) < B["head_x"] and p[2] > neck_z(p[1])) or p[2] > B["head_z"]


bm = bmesh.new()
bm.from_mesh(me)
nrm = Vector((0, -(zb - zf), yb - yf)).normalized()
if nrm.z < 0:
    nrm = -nrm
nk = [f for f in bm.faces if abs(f.calc_center_median().x) < B["head_x"]]
bmesh.ops.bisect_plane(bm, geom=list({v for f in nk for v in f.verts}) + list({e for f in nk for e in f.edges}) + nk,
                       plane_co=Vector((0, yf, zf)), plane_no=nrm)
bmesh.ops.delete(bm, geom=[f for f in bm.faces if is_head(f.calc_center_median())], context="FACES")
bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
bm.to_mesh(me)
bm.free()
print("RIGP body (head off)", tri_count(me), "tris")

# --- 5. decimate, unwrap, bake
hi = ob.copy()
hi.data = ob.data.copy()
hi.name = "body_hi"
bpy.context.scene.collection.objects.link(hi)
while me.uv_layers:
    me.uv_layers.remove(me.uv_layers[0])


def decimate(o, ratio):
    bpy.context.view_layer.objects.active = o
    m = o.modifiers.new("dec", "DECIMATE")
    m.ratio = max(0.01, min(1.0, ratio))
    m.use_collapse_triangulate = True
    with bpy.context.temp_override(object=o, active_object=o):
        bpy.ops.object.modifier_apply(modifier="dec")


decimate(ob, BODY_TRIS / tri_count(me))
print("RIGP body ->", tri_count(me))
bpy.ops.object.select_all(action="DESELECT")
ob.select_set(True)
bpy.context.view_layer.objects.active = ob
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.004, area_weight=0.0, scale_to_bounds=True)
bpy.ops.object.mode_set(mode="OBJECT")
me.uv_layers[0].name = "UVMap"
bimg = bpy.data.images.new("%s_skin" % SEX, TEX, TEX, alpha=False)
bmat = bpy.data.materials.new("%s_skin" % SEX)
bmat.use_nodes = True
nt = bmat.node_tree
tn = nt.nodes.new("ShaderNodeTexImage")
tn.image = bimg
nt.links.new(tn.outputs["Color"], nt.nodes["Principled BSDF"].inputs["Base Color"])
nt.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.8
nt.nodes.active = tn
me.materials.clear()
me.materials.append(bmat)
for p in me.polygons:
    p.material_index = 0
sc = bpy.context.scene
sc.render.engine = "CYCLES"
sc.cycles.device = "CPU"
sc.cycles.samples = 4
bpy.ops.object.select_all(action="DESELECT")
hi.select_set(True)
ob.select_set(True)
bpy.context.view_layer.objects.active = ob
bpy.ops.object.bake(type="DIFFUSE", pass_filter={"COLOR"}, use_selected_to_active=True, cage_extrusion=0.012,
                    max_ray_distance=0.04, margin=6)
print("RIGP baked", TEX)
bpy.data.objects.remove(hi)


def gel_panel_only():
    """meshy_pilot.py's: the gel ONLY on the chest panel (the Developer's sketch): every purple texel
    outside it repainted as the dark navy suit, its shading kept (a position map of the body's UV
    triangles says where each texel is)."""
    z0, curve, xmax = B["panel"]
    me.calc_loop_triangles()
    uvd = me.uv_layers.active.data
    POS = np.full((TEX, TEX, 3), np.nan, dtype=np.float32)
    for t in me.loop_triangles:
        P = [me.vertices[i].co for i in t.vertices]
        U = [uvd[li].uv for li in t.loops]
        ux = np.array([u.x * TEX for u in U])
        uy = np.array([u.y * TEX for u in U])
        x0, x1 = int(max(0, np.floor(ux.min()))), int(min(TEX - 1, np.ceil(ux.max())))
        y0, y1 = int(max(0, np.floor(uy.min()))), int(min(TEX - 1, np.ceil(uy.max())))
        if x1 < x0 or y1 < y0:
            continue
        gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
        d = (uy[1] - uy[2]) * (ux[0] - ux[2]) + (ux[2] - ux[1]) * (uy[0] - uy[2])
        if abs(d) < 1e-9:
            continue
        a_ = ((uy[1] - uy[2]) * (gx - ux[2]) + (ux[2] - ux[1]) * (gy - uy[2])) / d
        b_ = ((uy[2] - uy[0]) * (gx - ux[2]) + (ux[0] - ux[2]) * (gy - uy[2])) / d
        c_ = 1.0 - a_ - b_
        inside = (a_ >= -0.02) & (b_ >= -0.02) & (c_ >= -0.02)
        if not inside.any():
            continue
        Pa = np.array([p[:] for p in P], dtype=np.float32)
        pos = a_[..., None] * Pa[0] + b_[..., None] * Pa[1] + c_[..., None] * Pa[2]
        sub = POS[y0:y1 + 1, x0:x1 + 1]
        sub[inside] = pos[inside]
    for _ in range(8):
        miss = np.isnan(POS[:, :, 0])
        if not miss.any():
            break
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            sh = np.roll(POS, (dy, dx), axis=(0, 1))
            fill = miss & ~np.isnan(sh[:, :, 0])
            POS[fill] = sh[fill]
            miss = np.isnan(POS[:, :, 0])
    px = np.array(bimg.pixels[:], dtype=np.float32).reshape(TEX, TEX, 4)
    r, g, b_ = px[:, :, 0], px[:, :, 1], px[:, :, 2]
    mx, mn = px[:, :, :3].max(2), px[:, :, :3].min(2)
    s_ = np.where(mx > 1e-4, (mx - mn) / np.maximum(mx, 1e-4), 0.0)
    purple = (b_ > g * 1.05) & (r > g * 0.97) & (r < b_ * 1.1) & (s_ > 0.06) & (mx > 0.12)
    X, Y, Z = POS[:, :, 0], POS[:, :, 1], POS[:, :, 2]
    inpanel = (Y < -0.02) & (np.abs(X) < xmax) & (Z > z0 + curve * X * X)
    inpanel &= ~np.isnan(X)
    rep = purple & ~inpanel
    lum = px[:, :, :3].mean(2)
    lm = float(lum[purple].mean()) if purple.any() else 0.5
    k = np.clip(0.75 + 0.6 * (lum - lm), 0.45, 1.25)[..., None]
    navy = np.array([0.075, 0.082, 0.13], dtype=np.float32)
    px[:, :, :3] = np.where(rep[..., None], navy * k, px[:, :, :3])
    bimg.pixels[:] = px.ravel()
    print("RIGP gel panel only: %d purple texels repainted navy, %d kept" % (int(rep.sum()), int((purple & inpanel).sum())))


def gel_mask(path, size=512):
    """meshy_pilot.py's gloss mask: R the gel, G the roughness factor (the gel 0.2)."""
    px = np.array(bimg.pixels[:], dtype=np.float32).reshape(TEX, TEX, 4)[:, :, :3]
    mx, mn = px.max(2), px.min(2)
    s = np.where(mx > 1e-4, (mx - mn) / np.maximum(mx, 1e-4), 0.0)
    r, g, b = px[:, :, 0], px[:, :, 1], px[:, :, 2]
    m = ((b >= r * 0.98) & (b > g * 1.12) & (r > g * 1.04) & (s > 0.1) & (mx > 0.25)).astype(np.float32)
    kk = TEX // size
    m = m.reshape(size, kk, size, kk).mean((1, 3))
    pad = np.pad(m, 1, mode="edge")
    m = sum(pad[1 + dy:1 + dy + size, 1 + dx:1 + dx + size] for dy in (-1, 0, 1) for dx in (-1, 0, 1)) / 9.0
    out = np.zeros((size, size, 4), dtype=np.float32)
    out[:, :, 0] = m
    out[:, :, 1] = 1.0 - 0.8 * m
    out[:, :, 3] = 1.0
    gi = bpy.data.images.new("gel_mask", size, size, alpha=False)
    gi.colorspace_settings.name = "Non-Color"
    gi.pixels[:] = out.ravel()
    gi.filepath_raw = path
    gi.file_format = "PNG"
    gi.save()
    print("RIGP gel mask", path, "coverage %.1f%%" % (100.0 * float((m > 0.5).mean())))


def grow_pauldrons(f):
    sx, sy, sz = B["shoulder"]
    for v in me.vertices:
        p = v.co
        side = 1.0 if p.x > 0 else -1.0
        w = min(1.0, max(0.0, (abs(p.x) - (sx - 0.07)) / 0.04)) * min(1.0, max(0.0, (p.z - (B["pauldron_z"] - 0.06)) / 0.04))
        if w <= 0:
            continue
        c = Vector((side * sx, sy, sz + 0.03))
        v.co = c + (p - c) * (1.0 + (f - 1.0) * w)


gel_panel_only()
if B.get("pauldron_grow"):
    grow_pauldrons(B["pauldron_grow"])
gel_mask(os.path.splitext(os.path.abspath(DST))[0] + "_gel.png")


def dark_uv():
    """A texel of the suit's black in the baked texture (the neck seal wears it)."""
    px = np.array(bimg.pixels[:], dtype=np.float32).reshape(TEX, TEX, 4)
    lum = px[:, :, :3].mean(2)
    best, bl = (0.5, 0.5), 9.0
    for p in me.polygons:
        uv = sum((me.uv_layers.active.data[li].uv for li in p.loop_indices), Vector((0, 0))) / p.loop_total
        x, y = min(TEX - 1, int(uv.x * TEX)), min(TEX - 1, int(uv.y * TEX))
        win = lum[max(0, y - 3):y + 4, max(0, x - 3):x + 4]
        if win.size == 49 and win.max() - win.min() < 0.01 and 0.006 < win.mean() < bl:
            best, bl = (uv.x, uv.y), win.mean()
    return Vector(best)


DARK_UV = dark_uv()
bm = bmesh.new()
bm.from_mesh(me)
uvl = bm.loops.layers.uv.active
dl = bm.verts.layers.deform.verify()
# the neckline's skin (the collarbones in the scoop) as the suit's dark under-layer
import colorsys
px = np.array(bimg.pixels[:], dtype=np.float32).reshape(TEX, TEX, 4)
n = 0
for f in bm.faces:
    c = f.calc_center_median()
    if c.z < B["neck_pivot"] - 0.07 or abs(c.x) > 0.14:
        continue
    uv = sum((l[uvl].uv for l in f.loops), Vector((0, 0))) / len(f.loops)
    x, y = min(TEX - 1, int(uv.x * TEX)), min(TEX - 1, int(uv.y * TEX))
    h, s_, v_ = colorsys.rgb_to_hsv(*[float(q) for q in px[y, x, :3]])
    if v_ > 0.35 and s_ > 0.06 and (h < 0.15 or h > 0.95):
        for l in f.loops:
            l[uvl].uv = DARK_UV
        n += 1
print("RIGP neckline: %d skin faces to the dark under-layer" % n)
# the neck's cut capped: a fan from the ring's centre, a little sunk, facing up; the centre weighted
# as the rim's mean (it moves with the neck)
ring = [e for e in bm.edges if e.is_boundary and all(abs(v.co.x) < B["head_x"] + 0.03 and v.co.z > B["neck"][0] - 0.02 for v in e.verts)]
rv = list({v for e in ring for v in e.verts})
SEAL = [v.co.copy() for v in rv]
if len(ring) >= 3:
    ctr = sum((v.co for v in rv), Vector()) / len(rv) - Vector((0, 0, 0.01))
    cv = bm.verts.new(ctr)
    wsum = {}
    for v in rv:
        for gi_, w in v[dl].items():
            wsum[gi_] = wsum.get(gi_, 0.0) + w / len(rv)
    for gi_, w in wsum.items():
        cv[dl][gi_] = w
    newf = []
    for e in ring:
        try:
            newf.append(bm.faces.new((e.verts[0], e.verts[1], cv)))
        except ValueError:
            pass
    for f in newf:
        f.smooth = True
        for l in f.loops:
            l[uvl].uv = DARK_UV
        f.normal_update()
        if f.normal.z < 0:
            f.normal_flip()
    print("RIGP neck cap: %d edges, %d faces" % (len(ring), len(newf)))
else:
    print("RIGP neck cap: no ring")
bm.to_mesh(me)
bm.free()
for p in me.polygons:
    p.use_smooth = True
bimg.pack()

# --- 6. the far LOD
far = ob.copy()
far.data = ob.data.copy()
far.name = SEX + "_far"
bpy.context.scene.collection.objects.link(far)
decimate(far, FAR_TRIS / tri_count(me))
ob.name = SEX
print("RIGP near", tri_count(me), "far", tri_count(far.data))

# --- 7. the game's figure space (meshy_pilot.py's G, after its graft: the sole at 0, the crown at height)
S = B["height"] / (B["crown"] - GROUND)


def G(p):
    return Vector((-p.x * S, (p.z - GROUND) * S, p.y * S))


def godot_to_fig(p):
    """A point in the GLB's scene (Godot: Y up; Blender world (x, -z, y)) -> PilotFigure space."""
    return G(to_raw(Vector((p[0], -p[2], p[1]))))


c0 = godot_to_fig((0, 0, 0))
cols = [godot_to_fig(e) - c0 for e in ((1, 0, 0), (0, 1, 0), (0, 0, 1))]
SEAL_G = [G(p) for p in SEAL]
# back into the rig's own space, skinned to the armature again
mwi = mw.inverted()
for o in (ob, far):
    for v in o.data.vertices:
        v.co = mwi @ from_raw(v.co)
    o.parent = arm
    o.matrix_parent_inverse = Matrix.Identity(4)
    o.matrix_basis = Matrix.Identity(4)
    m = o.modifiers.new("arm", "ARMATURE")
    m.object = arm
    m.use_vertex_groups = True
    for vg in list(o.vertex_groups):
        if vg.name not in arm.data.bones:
            o.vertex_groups.remove(vg)
arm.data.pose_position = "POSE"
for o in list(bpy.data.objects):
    if o not in (arm, ob, far):
        bpy.data.objects.remove(o)
os.makedirs(os.path.dirname(os.path.abspath(DST)), exist_ok=True)
kw = dict(filepath=DST, export_format="GLB", export_animation_mode="ACTIONS", export_skins=True, export_def_bones=False,
          export_yup=True, export_image_format="JPEG", export_jpeg_quality=90, export_apply=False,
          export_force_sampling=True, export_frame_step=1)
try:
    bpy.ops.export_scene.gltf(**kw, export_anim_slide_to_zero=True)
except TypeError:
    bpy.ops.export_scene.gltf(**kw)
rig = {
    "male": SEX == "male",
    "height": B["height"],
    "scale_fig": round(S, 6),
    "root_basis": [[round(c[i], 6) for i in range(3)] for c in cols],  # columns: the GLB scene's x, y, z in figure space
    "root_origin": [round(c0[i], 5) for i in range(3)],
    "near_tris": tri_count(ob.data),
    "far_tris": tri_count(far.data),
    "bones": [b.name for b in arm.data.bones],
    "clips": [act.name for act in bpy.data.actions],
    "seal_y": [round(min(p.y for p in SEAL_G), 4), round(max(p.y for p in SEAL_G), 4)] if SEAL_G else None,
}
with open(os.path.splitext(DST)[0] + ".json", "w") as f:
    json.dump(rig, f, indent=1)
print("RIGP figure scale %.4f (meshy_pilot.py's gel JSON 'scale' should match), ground %.4f" % (S, GROUND))
print("RIGP rig", json.dumps({k: v for k, v in rig.items() if k != "bones"}))
print("RIGP wrote", DST, "%.2f MB" % (os.path.getsize(DST) / 1e6))
