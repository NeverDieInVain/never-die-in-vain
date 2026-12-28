"""Meshy pilot body -> the game's per-pivot pilot pieces (the hybrid pilot figure). docs/pilot_hybrid.md.

blender -b --python tools/blender/meshy_pilot.py -- <female|male> <src.glb> <out.glb> [debug.glb]
  (BODY_TRIS=<n> in the environment overrides the body's budget, default 3300)

Builds on tools/blender/meshy_clean.py's rules (the face kept as Meshy made it; only the body and
the hair decimated; normal flat feet):
  1. import the raw Meshy GLB (one textured mesh, about 31k tris, Blender Z up, facing -Y) and weld
     it (glTF splits it at every UV seam: unwelded, the decimation tears it into shards);
     FEET (the standing rule): every Meshy human gets normal flat feet, never Meshy's heels. A
     heeled foot (Meshy's female) is cut off at the top of its boot's cuff and the donor body's
     flat armoured boot (the male's) grafted under each ankle, scaled to her, its cuff over the cut;
  2. the head (face, hair, the ear units: everything over the neck cut, and the hair by its texture
     colour) apart from the body. The head: only the hair decimated (the face, eyes, brows, mouth
     and nose untouched) to HEAD_TRIS, its islands repacked and its texture baked (1024 px of its
     own: the face gains resolution). The body: decimated with its UVs dropped (no slivers round
     the seams) to BODY_TRIS, re-unwrapped, its texture baked from the full-detail body (1024 px);
  3. joints: landmark heights per body (below), the limbs' x / y measured from the mesh;
  4. split into the procedural rig's pivots (hips, torso, head, arm_l/r, elbow_l/r, leg_l/r,
     knee_l/r): each face to the nearest limb capsule (the pauldrons kept on the torso), the legs
     under the groin line, small stray islands rejoined to their neighbours; clean cuts at the
     groin, waist, elbows and knees; a capped dark sleeve from each parent piece on into its child
     so a bent joint shows the suit, not a hole;
  5. every piece in its pivot's space at the game's scale (women 1.61 m, men 1.70 m, sole to the
     Meshy crown), the arms turned from Meshy's A-pose to hanging straight (the game's idle pose
     spreads them again); facing -Z, Y up (the game's figure space);
  6. a far LOD of every piece (about 650 tris for the body, 450 for the head);
  8. export <out.glb> (objects <piece> and <piece>_far, two materials: the body's, the head's) and
     <out>.json (the rig: each pivot's position, lengths, height, the bust's centre for the game).
"""
import bpy, bmesh, sys, json, math, os
import numpy as np
from mathutils import Vector, Matrix

a = sys.argv[sys.argv.index("--") + 1:]
SEX, SRC, DST = a[0], a[1], a[2]
DEBUG = a[3] if len(a) > 3 else ""

# Landmarks in the raw Meshy model's units (Blender: Z up, the figure facing -Y), read off
# ortho renders with a grid. x of the limbs' joints is measured from the mesh (centroids).
B = {
    "female": dict(
        height=1.61,  # the game's (rig "height": sole to crown)
        crown=0.89,  # the top of the head (not the ahoge)
        heeled=True, foot_cut=-0.79, ankle=-0.84,
        boot_donor="pilot-male-concept.glb", donor_cut=-0.765, donor_ground=-0.975, donor_k=0.92, graft_overlap=0.02,
        ground=-0.975,  # (the male's; the female's is computed from the ankle and the game's boot)
        neck=(0.552, 0.585), neck_y=(-0.09, 0.07),  # the neck cut: z at the front / back (y)
        neck_pivot=0.515,
        shoulder=(0.165, 0.05, 0.43), pauldron_z=0.462,
        elbow=0.205, wrist=-0.035, hand_end=-0.23,
        hip=0.02, waist=0.17, knee=-0.43,
        bust=(0.062, -0.155, 0.405),  # (x, y, z) the bust's centre (each side) on the chest plate
        hair=lambda h, s, v: (h > 0.9 or h < 0.03) and s > 0.45 and v > 0.12,
    ),
    "male": dict(
        height=1.70, crown=0.88, heeled=False, foot_cut=None, ankle=-0.86, ground=-0.975,
        neck=(0.588, 0.64), neck_y=(-0.1, 0.07),
        neck_pivot=0.58,
        shoulder=(0.19, 0.06, 0.44), pauldron_z=0.478,
        elbow=0.20, wrist=-0.07, hand_end=-0.215,
        hip=0.0, waist=0.16, knee=-0.42,
        bust=None,
        hair=lambda h, s, v: h < 0.11 and v < 0.5 and s > 0.15,
    ),
}[SEX]
# VARIANT=gel: the gel-sheath fortified suit (docs/pilot_hybrid.md, "meshy_gel"): the slim, long-legged
# figure of the Developer's reference (the glossy purple body-forming gel down the torso front),
# Meshy image-to-3D of the clean GPT sheets docs/art/pilots/gel_suit_<sex>.png. The suit ends at the
# neckline: Meshy's head and neck are dropped entirely (head_x / head_z below: the neck cut only
# within the neck, everything over the chin), the neckline's skin repainted as the suit's dark
# under-layer and the neck's cut capped (our procedural head and neck rise out of it); no head
# texture. Its feet are heeled: the male concept body's flat armoured boots grafted on, as the
# female hybrid's. A gloss mask from the texture's purple (<out>_gel.png) for the pilot shader.
VARIANT = os.environ.get("VARIANT", "")
if VARIANT == "gel":
    B = {
        "female": dict(
            height=1.61, crown=0.951,
            heeled=True, foot_cut=-0.755, ankle=-0.80,
            boot_donor="pilot-male-concept.glb", donor_cut=-0.765, donor_ground=-0.975, donor_k=0.86, graft_overlap=0.02,
            ground=-0.952,
            neck=(0.627, 0.672), neck_y=(-0.09, 0.07), head_x=0.072, head_z=0.70,
            neck_pivot=0.655,
            shoulder=(0.155, 0.03, 0.585), pauldron_z=0.615,
            elbow=0.36, wrist=0.14, hand_end=0.0,
            hip=0.135, waist=0.235, knee=-0.27,
            bust=(0.068, -0.15, 0.52),
            panel=(0.435, 1.2, 0.14),  # the gel chest panel: over z0 + curve x^2 (under the bust), |x| < xmax, the front
            hair=lambda h, s, v: False,
        ),
        "male": dict(
            height=1.70, crown=0.945,
            heeled=True, foot_cut=-0.725, ankle=-0.80,  # (its own boots' flared cuffs and raised heels: grafted too)
            boot_donor="pilot-male-concept.glb", donor_cut=-0.765, donor_ground=-0.975, donor_k=0.95, graft_overlap=0.02,
            ground=-0.952,
            neck=(0.645, 0.69), neck_y=(-0.09, 0.07), head_x=0.075, head_z=0.735,
            neck_pivot=0.68,
            shoulder=(0.2, 0.05, 0.575), pauldron_z=0.6,
            elbow=0.35, wrist=0.08, hand_end=-0.10,
            hip=0.12, waist=0.185, knee=-0.32,
            panel=(0.43, 0.8, 0.17),  # the gel chest panel over the pecs (as the female's)
            pauldron_grow=1.3,  # the sketch's larger shoulder armour
            bust=None,
            hair=lambda h, s, v: False,
        ),
    }[SEX]
NO_HEAD = VARIANT == "gel"
BODY_TRIS = int(os.environ.get("BODY_TRIS", "3300"))
HEAD_TRIS = 5600
FAR_BODY = 650
FAR_HEAD = 450
TEX = 1024
BOOT_H = 0.07  # m: the game's boot, ankle to sole

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
ob = [o for o in bpy.context.scene.objects if o.type == "MESH"][0]
ob.data.transform(ob.matrix_world)
ob.matrix_world = Matrix.Identity(4)
me = ob.data
image = [i for i in bpy.data.images if i.size[0] > 0][0]
W0, H0 = image.size
PX = np.array(image.pixels[:], dtype=np.float32).reshape(H0, W0, 4)


def co_arr(m):
    c = np.zeros(len(m.vertices) * 3)
    m.vertices.foreach_get("co", c)
    return c.reshape(-1, 3)


def vert_colours(m):
    """Each vertex's texture colour (from one of its loops)."""
    uv = np.zeros(len(m.loops) * 2)
    m.uv_layers.active.data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2)
    lv = np.zeros(len(m.loops), dtype=np.int64)
    m.loops.foreach_get("vertex_index", lv)
    xi = np.clip((uv[:, 0] * W0).astype(int), 0, W0 - 1)
    yi = np.clip((uv[:, 1] * H0).astype(int), 0, H0 - 1)
    col = np.zeros((len(m.vertices), 3), dtype=np.float32)
    col[lv] = PX[yi, xi, :3]
    return col


def hsv(c):
    import colorsys
    return colorsys.rgb_to_hsv(*[min(1.0, max(0.0, float(x))) for x in c])  # (linear, as the pixels are)


def neck_z(y):
    (zf, zb), (yf, yb) = B["neck"], B["neck_y"]
    t = min(1.0, max(0.0, (y - yf) / (yb - yf)))
    return zf + (zb - zf) * t


def is_head(p, hairy):
    if "head_x" in B:  # (the gel suit: the neck only within the neck, the rest over the chin)
        return (abs(p[0]) < B["head_x"] and p[2] > neck_z(p[1])) or p[2] > B["head_z"]
    if p[2] > neck_z(p[1]):
        return True
    return hairy and p[2] > B["pauldron_z"] - 0.01 and abs(p[0]) < 0.2


# --- 1. normal flat feet (the standing rule: never Meshy's heels). A heeled foot is cut off at the
# top of its boot's cuff and a flat Meshy boot grafted on in its place: the donor's (the male's
# flat armoured boot, the same suit and texture style), scaled to her and set under each ankle,
# its cuff over the cut; its texture comes across in the body's bake (2b)
bm = bmesh.new()
bm.from_mesh(me)
# glTF arrives split at every UV seam (islands of loose triangles): weld it back into one surface
# first (Blender keeps UVs per corner, so the seams stay), or the decimation tears the islands'
# borders into shards
nv0 = len(bm.verts)
bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-5)
print("PILOT welded", nv0, "->", len(bm.verts), "verts")


def cut_below(b, z, keep_below):
    """Bisect at z and drop what's above (keep_below) or below it."""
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


GRAFT = None
if B["heeled"]:
    fc = B["foot_cut"]
    at = {side: leg_centre(bm.verts, fc + 0.012, side) for side in (1.0, -1.0)}
    cut_below(bm, fc, False)
    GRAFT = at
bm.to_mesh(me)
bm.free()
if GRAFT:
    donor = os.path.join(os.path.dirname(os.path.abspath(SRC)), B["boot_donor"])
    seen = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=donor)
    dob = [o for o in bpy.data.objects if o not in seen and o.type == "MESH"][0]
    dob.data.transform(dob.matrix_world)
    dob.matrix_world = Matrix.Identity(4)
    db = bmesh.new()
    db.from_mesh(dob.data)
    bmesh.ops.remove_doubles(db, verts=db.verts[:], dist=1e-5)
    dc, dg, k = B["donor_cut"], B["donor_ground"], B["donor_k"]
    dat = {side: leg_centre(db.verts, dc - 0.012, side) for side in (1.0, -1.0)}
    cut_below(db, dc, True)
    top = B["foot_cut"] + B["graft_overlap"]  # (the donor's cuff a little over her shin's cut)
    for v in db.verts:
        side = 1.0 if v.co.x > 0 else -1.0
        d0, f0 = dat[side], GRAFT[side]
        v.co = Vector((f0.x + (v.co.x - d0.x) * k, f0.y + (v.co.y - d0.y) * k, top + (v.co.z - dc) * k))
    db.to_mesh(dob.data)
    db.free()
    B["ground"] = top + (dg - dc) * k
    B["ankle"] = B["foot_cut"] - 0.04
    B["heeled"] = False  # (from here on: a flat Meshy boot, as the male's)
    bpy.ops.object.select_all(action="DESELECT")
    dob.select_set(True)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.join()
    me = ob.data
    print("PILOT grafted the flat boots from %s (x%.2f), the sole at %.3f" % (B["boot_donor"], k, B["ground"]))

# --- 2. the head (face and hair as Meshy made them) apart from the body
def tri_count(m):
    m.calc_loop_triangles()
    return len(m.loop_triangles)


def head_mask(m):
    C = co_arr(m)
    col = vert_colours(m)
    hair = np.array([B["hair"](*hsv(c)) for c in col])
    head = np.array([is_head(C[i], hair[i]) for i in range(len(C))])
    return C, hair, head


C, hair, head = head_mask(me)
bm = bmesh.new()
bm.from_mesh(me)
bm.verts.ensure_lookup_table()
# a clean cut round the neck (not through the hair or the pauldrons)
(zf, zb), (yf, yb) = B["neck"], B["neck_y"]
nrm = Vector((0, -(zb - zf), yb - yf)).normalized()
if nrm.z < 0:
    nrm = -nrm
NX = B.get("head_x", 0.13)
nk = [f for f in bm.faces if abs(f.calc_center_median().x) < NX and not any(hair[v.index] for v in f.verts)]
bmesh.ops.bisect_plane(bm, geom=list({v for f in nk for v in f.verts}) + list({e for f in nk for e in f.edges}) + nk,
                       plane_co=Vector((0, yf, zf)), plane_no=nrm)
hd = bm.faces.layers.int.new("head")
for f in bm.faces:
    c = f.calc_center_median()
    hv = sum(1 for v in f.verts if v.index < len(hair) and hair[v.index]) * 2 > len(f.verts)
    f[hd] = 1 if is_head(c, hv) else 0
bm.to_mesh(me)
bm.free()


def split_off(src_ob, keep_head, name):
    o = src_ob.copy()
    o.data = src_ob.data.copy()
    o.name = name
    bpy.context.scene.collection.objects.link(o)
    b2 = bmesh.new()
    b2.from_mesh(o.data)
    l2 = b2.faces.layers.int.get("head")
    bmesh.ops.delete(b2, geom=[f for f in b2.faces if (f[l2] == 1) != keep_head], context="FACES")
    bmesh.ops.delete(b2, geom=[v for v in b2.verts if not v.link_faces], context="VERTS")
    b2.to_mesh(o.data)
    b2.free()
    return o


head_ob = split_off(ob, True, "head_src")
body_hi = split_off(ob, False, "body_hi")
body_ob = split_off(ob, False, "body_lo")
print("PILOT raw tris", tri_count(me), "head", tri_count(head_ob.data), "body", tri_count(body_hi.data))
if NO_HEAD:  # (the suit ends at the neckline: Meshy's head and neck dropped, ours goes on top)
    bpy.data.objects.remove(head_ob)
    head_ob = None


def decimate(o, ratio, group_idx=None):
    bpy.context.view_layer.objects.active = o
    md = o.modifiers.new("dec", "DECIMATE")
    md.ratio = ratio
    md.use_collapse_triangulate = True
    if group_idx is not None:
        vg = o.vertex_groups.new(name="dec")
        vg.add(group_idx, 1.0, "REPLACE")
        md.vertex_group = "dec"
    with bpy.context.temp_override(object=o, active_object=o):
        bpy.ops.object.modifier_apply(modifier="dec")
    if group_idx is not None:
        o.vertex_groups.remove(o.vertex_groups["dec"])


if not NO_HEAD:
    # 2a. the hair only (the face, eyes, brows, mouth and nose kept)
    C, hair, head = head_mask(head_ob.data)
    n1 = tri_count(head_ob.data)
    if n1 > HEAD_TRIS:
        decimate(head_ob, HEAD_TRIS / n1, [i for i in range(len(C)) if hair[i]])
    print("PILOT head", n1, "->", tri_count(head_ob.data), "(the hair only)")

    # 2a'. the head's texture: Meshy's atlas spreads the head's islands over all of its 2048 px (the
    # face a small part of it); the head's islands are packed afresh to fill their own 1024 px and the
    # texture baked across from the same geometry (the face keeps, even gains, resolution)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 4
    head_hi = head_ob.copy()
    head_hi.data = head_ob.data.copy()
    bpy.context.scene.collection.objects.link(head_hi)
    bpy.ops.object.select_all(action="DESELECT")
    head_ob.select_set(True)
    bpy.context.view_layer.objects.active = head_ob
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.pack_islands(rotate=True, margin=0.004)
    bpy.ops.object.mode_set(mode="OBJECT")
    himg = bpy.data.images.new("meshy_head", TEX, TEX, alpha=False)
    hmat = bpy.data.materials.new("meshy_head")
    hmat.use_nodes = True
    tn = hmat.node_tree.nodes.new("ShaderNodeTexImage")
    tn.image = himg
    hmat.node_tree.links.new(tn.outputs["Color"], hmat.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
    hmat.node_tree.nodes.active = tn
    head_ob.data.materials.clear()
    head_ob.data.materials.append(hmat)
    bpy.ops.object.select_all(action="DESELECT")
    head_hi.select_set(True)
    head_ob.select_set(True)
    bpy.context.view_layer.objects.active = head_ob
    bpy.ops.object.bake(type="DIFFUSE", pass_filter={"COLOR"}, use_selected_to_active=True, cage_extrusion=0.003,
                        max_ray_distance=0.01, margin=6)
    himg.pack()
    bpy.data.objects.remove(head_hi)
    print("PILOT baked the head's texture", TEX)

# 2b. the body: decimated with no UVs to protect (Blender's collapse bends round the UV seams
# into slivers), then a fresh UV layout and its texture baked from the full-detail body
while body_ob.data.uv_layers:
    body_ob.data.uv_layers.remove(body_ob.data.uv_layers[0])
decimate(body_ob, BODY_TRIS / tri_count(body_ob.data))
print("PILOT body ->", tri_count(body_ob.data))
bpy.ops.object.select_all(action="DESELECT")
body_ob.select_set(True)
bpy.context.view_layer.objects.active = body_ob
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.004, area_weight=0.0, scale_to_bounds=True)
bpy.ops.object.mode_set(mode="OBJECT")
body_ob.data.uv_layers[0].name = me.uv_layers[0].name
bimg = bpy.data.images.new("meshy_body", TEX, TEX, alpha=False)
bmat = bpy.data.materials.new("meshy_body")
bmat.use_nodes = True
nt = bmat.node_tree
tn = nt.nodes.new("ShaderNodeTexImage")
tn.image = bimg
nt.links.new(tn.outputs["Color"], nt.nodes["Principled BSDF"].inputs["Base Color"])
nt.nodes.active = tn
body_ob.data.materials.clear()
body_ob.data.materials.append(bmat)
sc = bpy.context.scene
sc.render.engine = "CYCLES"
sc.cycles.device = "CPU"
sc.cycles.samples = 4
bpy.ops.object.select_all(action="DESELECT")
body_hi.select_set(True)
body_ob.select_set(True)
bpy.context.view_layer.objects.active = body_ob
bpy.ops.object.bake(type="DIFFUSE", pass_filter={"COLOR"}, use_selected_to_active=True, cage_extrusion=0.012,
                    max_ray_distance=0.04, margin=6)
bimg.pack()
print("PILOT baked the body's texture", TEX)
bpy.data.objects.remove(body_hi)

def gel_mask(path, size=512):
    """The gloss mask for the pilot shader (the gel suit): R the gel (the texture's purple: the
    body-forming gel sheath), G the roughness factor (the gel's low, the rest 1). Same UVs as the
    body's texture, so the same material samples it (no extra draw call)."""
    import colorsys
    px = np.array(bimg.pixels[:], dtype=np.float32).reshape(TEX, TEX, 4)[:, :, :3]
    mx, mn = px.max(2), px.min(2)
    v = mx
    s = np.where(mx > 1e-4, (mx - mn) / np.maximum(mx, 1e-4), 0.0)
    r, g, b = px[:, :, 0], px[:, :, 1], px[:, :, 2]
    # the pale lavender gel and its highlights: blue the strongest, red over green (the blue trim has
    # red under green, the cream skin blue under red, the magenta lights red over blue)
    m = ((b >= r * 0.98) & (b > g * 1.12) & (r > g * 1.04) & (s > 0.1) & (v > 0.25)).astype(np.float32)
    k = TEX // size
    m = m.reshape(size, k, size, k).mean((1, 3))
    # a soft edge (a 3x3 blur): the gloss melts into the trim, no hard texel steps
    pad = np.pad(m, 1, mode="edge")
    m = sum(pad[1 + dy:1 + dy + size, 1 + dx:1 + dx + size] for dy in (-1, 0, 1) for dx in (-1, 0, 1)) / 9.0
    out = np.zeros((size, size, 4), dtype=np.float32)
    out[:, :, 0] = m
    out[:, :, 1] = 1.0 - 0.8 * m  # (the roughness factor: the gel 0.2 x the material's)
    out[:, :, 3] = 1.0
    gi = bpy.data.images.new("gel_mask", size, size, alpha=False)
    gi.colorspace_settings.name = "Non-Color"
    gi.pixels[:] = out.ravel()
    gi.filepath_raw = path
    gi.file_format = "PNG"
    gi.save()
    print("PILOT gel mask", path, "coverage %.1f%%" % (100.0 * float((m > 0.5).mean())))


# 2c. back together: the body (its baked texture) and the head (Meshy's own): two materials
if NO_HEAD:
    bpy.data.objects.remove(ob)
    ob = body_ob
    ob.name = "pilot"
    me = ob.data
    HEAD_MAT = -1
else:
    bpy.ops.object.select_all(action="DESELECT")
    head_ob.select_set(True)
    body_ob.select_set(True)
    bpy.context.view_layer.objects.active = body_ob
    bpy.ops.object.join()
    bpy.data.objects.remove(ob)
    ob = body_ob
    ob.name = "pilot"
    me = ob.data
    HEAD_MAT = [i for i, m in enumerate(me.materials) if m.name != "meshy_body"][0]
print("PILOT joined", tri_count(me), "materials", [m.name for m in me.materials])
def gel_panel_only():
    """The Developer's sketch (2026-10-13): the gel is ONLY the chest panel (it's there because the
    bust is expandable): every purple texel outside it (the abdomen, waist, sides, back) repainted as
    the dark navy suit, its own shading kept. Each texel's place on the body from a position map
    (the body's UV triangles rasterised, their Meshy-space positions interpolated, bled out over the
    bake's margins); the panel: the front, over the line under the bust (curving up toward the sides)."""
    z0, curve, xmax = B["panel"]
    me_ = body_ob.data
    me_.calc_loop_triangles()
    uvd = me_.uv_layers.active.data
    POS = np.full((TEX, TEX, 3), np.nan, dtype=np.float32)
    for t in me_.loop_triangles:
        P = [me_.vertices[i].co for i in t.vertices]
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
        a = ((uy[1] - uy[2]) * (gx - ux[2]) + (ux[2] - ux[1]) * (gy - uy[2])) / d
        b = ((uy[2] - uy[0]) * (gx - ux[2]) + (ux[0] - ux[2]) * (gy - uy[2])) / d
        c = 1.0 - a - b
        inside = (a >= -0.02) & (b >= -0.02) & (c >= -0.02)
        if not inside.any():
            continue
        Pa = np.array([p[:] for p in P], dtype=np.float32)
        pos = a[..., None] * Pa[0] + b[..., None] * Pa[1] + c[..., None] * Pa[2]
        sub = POS[y0:y1 + 1, x0:x1 + 1]
        sub[inside] = pos[inside]
    # bleed the positions over the bake's margin (8 px), so no purple fringe at the UV seams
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
    # (looser than the gloss mask: every purple-ish texel, the gel's darkest shading and the male's
    # greyer lavender too; the blue trim has red under green, the navy suit too)
    purple = (b_ > g * 1.05) & (r > g * 0.97) & (r < b_ * 1.1) & (s_ > 0.06) & (mx > 0.12)  # (not the magenta lights)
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
    bimg.pack()
    print("PILOT gel panel only: %d purple texels repainted navy, %d kept" % (int(rep.sum()), int((purple & inpanel).sum())))


def grow_pauldrons(o, f):
    """The male sketch's larger shoulder armour: the pauldrons (over pauldron_z, out past the chest)
    scaled f about each shoulder, fading in over 4 cm so the yoke doesn't tear."""
    sx, sy, sz = B["shoulder"]
    for v in o.data.vertices:
        p = v.co
        side = 1.0 if p.x > 0 else -1.0
        w = min(1.0, max(0.0, (abs(p.x) - (sx - 0.07)) / 0.04)) * min(1.0, max(0.0, (p.z - (B["pauldron_z"] - 0.06)) / 0.04))
        if w <= 0:
            continue
        c = Vector((side * sx, sy, sz + 0.03))
        v.co = c + (p - c) * (1.0 + (f - 1.0) * w)


if VARIANT == "gel":
    gel_panel_only()
    if B.get("pauldron_grow"):
        grow_pauldrons(ob, B["pauldron_grow"])
    gel_mask(os.path.splitext(os.path.abspath(DST))[0] + "_gel.png")

# --- 3. joints (measured: limb centroids at their landmark heights)
C = co_arr(me)


def centroid(z, side, xmin=0.0, dz=0.015, xmax=9.0):
    m = (np.abs(C[:, 2] - z) < dz) & (side * C[:, 0] > xmin) & (side * C[:, 0] < xmax)
    p = C[m]
    return Vector(((p[:, 0].min() + p[:, 0].max()) / 2, (p[:, 1].min() + p[:, 1].max()) / 2, z))


J = {}
for side, sfx in ((1.0, "_l"), (-1.0, "_r")):  # (+X in Meshy's space is the figure's own left)
    sx, sy, sz = B["shoulder"]
    J["shoulder" + sfx] = Vector((side * sx, sy, sz))
    xa = sx - 0.02
    J["elbow" + sfx] = centroid(B["elbow"], side, xa)
    J["wrist" + sfx] = centroid(B["wrist"], side, xa + 0.04)
    J["hand" + sfx] = centroid(B["hand_end"] + 0.03, side, xa + 0.02)
    J["hand" + sfx].z = B["hand_end"]
    J["hip" + sfx] = centroid(B["hip"] - 0.06, side, 0.0, 0.01, 0.17)
    J["hip" + sfx].z = B["hip"]
    J["knee" + sfx] = centroid(B["knee"], side, 0.0, 0.015, 0.2)
    J["ankle" + sfx] = centroid(B["ankle"] if not B["heeled"] else B["foot_cut"] + 0.03, side, 0.0, 0.015, 0.25)
    J["ankle" + sfx].z = B["ankle"]
    J["toe" + sfx] = J["ankle" + sfx] + Vector((0, -0.14, -0.08))
for k in sorted(J):
    print("PILOT joint %-10s (%.3f, %.3f, %.3f)" % (k, *J[k]))
cy = (J["hip_l"].y + J["hip_r"].y) / 2
J["pelvis"] = Vector((0, cy, B["hip"] - 0.08))
J["waist"] = Vector((0, cy, B["waist"]))
J["neck"] = Vector((0, -0.01, B["neck_pivot"]))

# --- 4. split: each face to a pivot
CAPS = {  # name: (a, b, radius)
    "hips": (J["pelvis"], J["waist"], 0.15),
    "torso": (J["waist"], J["neck"], 0.15),
}
for sfx in ("_l", "_r"):
    CAPS["arm" + sfx] = (J["shoulder" + sfx], J["elbow" + sfx], 0.055)
    CAPS["elbow" + sfx] = (J["elbow" + sfx], J["hand" + sfx], 0.065)
    CAPS["leg" + sfx] = (J["hip" + sfx], J["knee" + sfx], 0.075)
    CAPS["knee" + sfx] = (J["knee" + sfx], J["toe" + sfx] if not B["heeled"] else J["ankle" + sfx], 0.055)
NAMES = ["hips", "torso", "head", "arm_l", "arm_r", "elbow_l", "elbow_r", "leg_l", "leg_r", "knee_l", "knee_r"]


def seg_dist(p, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / ab.length_squared))
    return (p - (a + ab * t)).length


def chain(n):
    return n.split("_")[0] if "_" in n else n


bm = bmesh.new()
bm.from_mesh(me)
bm.verts.ensure_lookup_table()


def classify(f):
    c = f.calc_center_median()
    if f.material_index == HEAD_MAT:
        return "head"
    best, bs = None, 1e9
    for n, (pa, pb, r) in CAPS.items():
        s = seg_dist(c, pa, pb) / r
        if s < bs:
            best, bs = n, s
    if best.startswith("arm") and c.z > B["pauldron_z"]:
        return "torso"  # (the pauldron rides the torso: the arm swings under it)
    if best.startswith("arm") or best.startswith("elbow"):
        return best
    # the legs: under the groin line (up from the crotch to the hip joints, flat past them: the
    # hip plates stay on the hips)
    if c.z < B["hip"] - 0.065 + 0.75 * min(abs(c.x), 0.14):
        return ("leg" if c.z > J["knee_l"].z else "knee") + ("_l" if c.x > 0 else "_r")
    return "torso" if c.z > B["waist"] else "hips"


lay = bm.faces.layers.int.new("piece")
for f in bm.faces:
    f[lay] = NAMES.index(classify(f))


def islands_to_neighbours(min_faces=40):
    """Small islands of a piece (a gauntlet's fringe left on the hips, a plate's edge on the arm)
    join whichever piece borders them most: no stray shards left hanging when the joints move."""
    bm.faces.index_update()
    seen = set()
    moved = 0
    for f0 in bm.faces:
        if f0.index in seen:
            continue
        p = f0[lay]
        isl, stack = [], [f0]
        seen.add(f0.index)
        while stack:
            f = stack.pop()
            isl.append(f)
            for e in f.edges:
                for g in e.link_faces:
                    if g.index not in seen and g[lay] == p:
                        seen.add(g.index)
                        stack.append(g)
        if len(isl) >= min_faces:
            continue
        votes = {}
        for f in isl:
            for e in f.edges:
                for g in e.link_faces:
                    if g[lay] != p:
                        votes[g[lay]] = votes.get(g[lay], 0) + 1
        if not votes and NAMES[p] == "head":
            c = sum((f.calc_center_median() for f in isl), Vector()) / len(isl)
            if c.z < neck_z(c.y):  # (a loose flake under the jaw: the collar's, not the head's)
                votes = {NAMES.index("torso"): 1}
        if votes:
            q = max(votes, key=votes.get)
            for f in isl:
                f[lay] = q
            moved += len(isl)
    return moved


print("PILOT stray faces rejoined", islands_to_neighbours())


def groin_z(x):
    return B["hip"] - 0.065 + 0.75 * min(abs(x), 0.14)


def groin_cut():
    """The hips / thigh boundary cut cleanly along the groin line (up from the crotch, flat past the
    hip joint), not along whole faces: no saw-teeth of the hips poking out as the thighs swing."""
    ih = NAMES.index("hips")
    for side, sfx in ((1.0, "_l"), (-1.0, "_r")):
        il = NAMES.index("leg" + sfx)
        z0 = B["hip"] - 0.065
        for (pt, nrm, lo, hi) in ((Vector((0, 0, z0)), Vector((-0.75 * side, 0, 1)).normalized(), -0.02, 0.16),
                                  (Vector((0, 0, groin_z(0.14))), Vector((0, 0, 1)), 0.12, 9.0)):
            faces = [f for f in bm.faces if f[lay] in (ih, il) and lo < side * f.calc_center_median().x < hi]
            if not faces:
                continue
            geom = list({v for f in faces for v in f.verts}) + list({e for f in faces for e in f.edges}) + faces
            bmesh.ops.bisect_plane(bm, geom=geom, plane_co=pt, plane_no=nrm)
        for f in bm.faces:
            if f[lay] in (ih, il):
                c = f.calc_center_median()
                if side * c.x > 0:
                    f[lay] = il if c.z < groin_z(c.x) else ih


groin_cut()

# planar cuts: the joint planes, each only through its own chain's faces
CUTS = []  # (plane point, normal pointing into the child piece, parent, child)
for sfx in ("_l", "_r"):
    d = (J["hand" + sfx] - J["elbow" + sfx]).normalized()
    CUTS.append((J["elbow" + sfx], d, "arm" + sfx, "elbow" + sfx))
    CUTS.append((J["knee" + sfx], Vector((0, 0, -1)), "leg" + sfx, "knee" + sfx))
CUTS.append((J["waist"], Vector((0, 0, 1)), "hips", "torso"))


def recut(pt, nrm, pa, ch):
    ia, ic = NAMES.index(pa), NAMES.index(ch)
    faces = [f for f in bm.faces if f[lay] in (ia, ic)]
    edges = list({e for f in faces for e in f.edges})
    verts = list({v for f in faces for v in f.verts})
    bmesh.ops.bisect_plane(bm, geom=verts + edges + faces, plane_co=pt, plane_no=nrm)
    for f in bm.faces:
        if f[lay] in (ia, ic):
            f[lay] = ic if (f.calc_center_median() - pt).dot(nrm) > 0 else ia


for c in CUTS:
    recut(*c)
bm.verts.index_update()
print("PILOT pieces", {n: sum(1 for f in bm.faces if f[lay] == i) for i, n in enumerate(NAMES)})

# --- 5. into the game's figure space, per pivot
if B["heeled"]:
    # the game's boot: its sole BOOT_H under the ankle (the shin's end); the scale from the crown
    s = (B["height"] - BOOT_H) / (B["crown"] - B["ankle"])
    ground = B["ankle"] - BOOT_H / s
else:
    s = B["height"] / (B["crown"] - B["ground"])
    ground = B["ground"]


def G(p):
    """Meshy space -> the game's figure space (m; Y up, facing -Z, the sole at 0)."""
    return Vector((-p.x * s, (p.z - ground) * s, p.y * s))


def to_blender(g):
    """The game's space -> Blender's, so the glTF export lands it there (+Y up, the figure facing -Z)."""
    return Vector((g.x, -g.z, g.y))


GJ = {k: G(v) for k, v in J.items()}
PIV = {}  # pivot world positions (game space)
PIV["hips"] = Vector((0, (GJ["hip_l"].y + GJ["hip_r"].y) / 2, (GJ["hip_l"].z + GJ["hip_r"].z) / 2))
PIV["torso"] = Vector((0, GJ["waist"].y, PIV["hips"].z))
PIV["head"] = GJ["neck"].copy()
XF = {}  # per piece: Meshy's pose -> the rest pose (game space): the arms hanging straight
DOWN = Vector((0, -1, 0))
for sfx, side in (("_l", -1.0), ("_r", 1.0)):  # (game space: the left at -X)
    sh, el, wr = GJ["shoulder" + sfx], GJ["elbow" + sfx], GJ["wrist" + sfx]
    # one turn for the whole arm, about the shoulder (shoulder to wrist straight down): the elbow's
    # own bend kept (the landmarks are too rough to straighten it apart)
    R1 = (wr - sh).normalized().rotation_difference(DOWN).to_matrix()
    PIV["arm" + sfx] = sh
    PIV["elbow" + sfx] = sh + R1 @ (el - sh)
    XF["arm" + sfx] = (lambda g, sh=sh, R1=R1: sh + R1 @ (g - sh))
    XF["elbow" + sfx] = XF["arm" + sfx]
    PIV["leg" + sfx] = GJ["hip" + sfx]
    PIV["knee" + sfx] = GJ["knee" + sfx]
    print("PILOT arm%s A-pose %.1f deg" % (sfx, math.degrees((wr - sh).angle(DOWN))))
PARENT = {"hips": None, "torso": "hips", "head": "torso", "arm_l": "torso", "arm_r": "torso", "elbow_l": "arm_l", "elbow_r": "arm_r",
          "leg_l": "hips", "leg_r": "hips", "knee_l": "leg_l", "knee_r": "leg_r"}

# sleeves: inside each cut, the piece's open ring extruded on into its neighbour, a little narrower,
# and capped: a bent joint shows the dark suit, not a hole or the inside of the shell
SLEEVE = 0.06 / s  # (Meshy units)


def _dark_uv():
    """A texel of the suit's black in the baked body texture (the sleeves wear it, not a smear)."""
    px = np.array(bimg.pixels[:], dtype=np.float32).reshape(TEX, TEX, 4)
    lum = px[:, :, :3].mean(2)
    best, bl = (0.5, 0.5), 9.0
    for p in me.polygons:
        if p.material_index == HEAD_MAT:
            continue
        uv = sum((me.uv_layers.active.data[li].uv for li in p.loop_indices), Vector((0, 0))) / p.loop_total
        x, y = min(TEX - 1, int(uv.x * TEX)), min(TEX - 1, int(uv.y * TEX))
        win = lum[max(0, y - 3):y + 4, max(0, x - 3):x + 4]
        if win.size == 49 and win.max() - win.min() < 0.01 and 0.006 < win.mean() < bl:
            best, bl = (uv.x, uv.y), win.mean()
    return Vector(best)


DARK_UV = None
SEAL = []


def neckline_undersuit():
    """The gel suit's open neckline: Meshy's skin left under the neck cut (the collarbones in the
    scoop) repainted as the suit's dark under-layer (the sleeves' black): a clean dark neck seal
    our procedural neck rises out of (its skin tone the look's, not Meshy's)."""
    global DARK_UV
    if DARK_UV is None:
        DARK_UV = _dark_uv()
    import colorsys
    px = np.array(bimg.pixels[:], dtype=np.float32).reshape(TEX, TEX, 4)
    uvl = bm.loops.layers.uv.active
    n = 0
    for f in bm.faces:
        c = f.calc_center_median()
        if c.z < B["neck_pivot"] - 0.07 or abs(c.x) > 0.14:
            continue
        uv = sum((l[uvl].uv for l in f.loops), Vector((0, 0))) / len(f.loops)
        x, y = min(TEX - 1, int(uv.x * TEX)), min(TEX - 1, int(uv.y * TEX))
        h, s, v = colorsys.rgb_to_hsv(*[float(q) for q in px[y, x, :3]])
        if v > 0.35 and s > 0.06 and (h < 0.15 or h > 0.95):
            for l in f.loops:
                l[uvl].uv = DARK_UV
            n += 1
    print("PILOT neckline: %d skin faces to the dark under-layer" % n)


def add_neck_cap(pbm):
    """The neck's cut on the torso capped (dark): no hole under our neck."""
    uvl = pbm.loops.layers.uv.active
    ring = [e for e in pbm.edges if e.is_boundary and all(abs(v.co.x) < B["head_x"] + 0.03 and v.co.z > B["neck"][0] - 0.02 for v in e.verts)]
    if len(ring) < 3:
        print("PILOT neck cap: no ring")
        return
    # a fan from the ring's centre (closes it even where the ring isn't one clean loop), a little
    # sunk so it reads as the seal's inside, under our neck
    rv = list({v for e in ring for v in e.verts})
    global SEAL
    SEAL = [v.co.copy() for v in rv]  # (the seal's rim, Meshy space: a Meshy head fits onto it)
    ctr = sum((v.co for v in rv), Vector()) / len(rv) - Vector((0, 0, 0.01))
    cv = pbm.verts.new(ctr)
    newf = []
    for e in ring:
        try:
            newf.append(pbm.faces.new((e.verts[0], e.verts[1], cv)))
        except ValueError:
            pass
    for f in newf:
        f.material_index = 0
        for l in f.loops:
            l[uvl].uv = DARK_UV
        f.normal_update()
        if f.normal.z < 0:  # (facing up, out of the collar)
            f.normal_flip()
    print("PILOT neck cap: %d edges, %d faces" % (len(ring), len(newf)))


def add_sleeves(pbm, name):
    global DARK_UV
    if DARK_UV is None:
        DARK_UV = _dark_uv()
    for pt, nrm, pa, ch in CUTS:
        if name != pa:  # (the parent's sleeve, on into the child: it fills the gap the child opens as it bends)
            continue
        d = -nrm if name == ch else nrm  # (into the other piece)
        ring = [e for e in pbm.edges if e.is_boundary and all(abs((v.co - pt).dot(nrm)) < 2e-4 for v in e.verts)]
        if len(ring) < 3:
            continue
        rv = list({v for e in ring for v in e.verts})
        ctr = sum((v.co for v in rv), Vector()) / len(rv)
        uvl = pbm.loops.layers.uv.active
        ext = bmesh.ops.extrude_edge_only(pbm, edges=ring)
        nv = [g for g in ext["geom"] if isinstance(g, bmesh.types.BMVert)]
        for v in nv:
            v.co = ctr + (v.co - ctr) * 0.88 + d * SLEEVE
        newf = [g for g in ext["geom"] if isinstance(g, bmesh.types.BMFace)]
        nset = set(nv)
        cap = [e for e in pbm.edges if e.is_boundary and all(v in nset for v in e.verts)]
        if cap:
            newf += bmesh.ops.holes_fill(pbm, edges=cap, sides=0)["faces"]
        for f in newf:
            f.material_index = 0 if HEAD_MAT != 0 else 1
            for l in f.loops:
                l[uvl].uv = DARK_UV
        bmesh.ops.recalc_face_normals(pbm, faces=newf)

def piece_bm(idx, sleeves=True):
    pbm = bm.copy()
    pl = pbm.faces.layers.int.get("piece")
    bmesh.ops.delete(pbm, geom=[f for f in pbm.faces if f[pl] != idx], context="FACES")
    bmesh.ops.delete(pbm, geom=[v for v in pbm.verts if not v.link_faces], context="VERTS")
    if sleeves:
        add_sleeves(pbm, NAMES[idx])
    if NO_HEAD and NAMES[idx] == "torso":
        add_neck_cap(pbm)
    return pbm


if NO_HEAD:
    neckline_undersuit()


def place(pbm, name):
    """Meshy space -> the piece's pivot space (game space, then Blender's for the export)."""
    xf = XF.get(name)
    for v in pbm.verts:
        g = G(v.co)
        if xf is not None:
            g = xf(g)
        g = g - PIV[name]
        v.co = to_blender(g)


def make_obj(pbm, oname):
    m = bpy.data.meshes.new(oname)
    pbm.to_mesh(m)
    for mt in me.materials:
        m.materials.append(mt)
    for p in m.polygons:
        p.use_smooth = True
    o = bpy.data.objects.new(oname, m)
    bpy.context.scene.collection.objects.link(o)
    return o


def tris_of(o):
    o.data.calc_loop_triangles()
    return len(o.data.loop_triangles)


if DEBUG:  # the split in Meshy's own space, a flat colour per piece
    dobjs = []
    for i, n in enumerate(NAMES):
        pbm = piece_bm(i)
        m = bpy.data.meshes.new("dbg_" + n)
        pbm.to_mesh(m)
        pbm.free()
        mat = bpy.data.materials.new("dbg_" + n)
        PAL = [(0.9, 0.2, 0.2), (0.2, 0.8, 0.2), (0.95, 0.85, 0.75), (0.2, 0.3, 0.95), (0.95, 0.6, 0.1), (0.1, 0.9, 0.9),
               (0.9, 0.2, 0.9), (0.95, 0.95, 0.1), (0.5, 0.2, 0.8), (0.1, 0.5, 0.3), (0.6, 0.4, 0.2)]
        mat.diffuse_color = (*PAL[i], 1.0)
        mat.use_nodes = True
        mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = mat.diffuse_color
        m.materials.append(mat)
        o = bpy.data.objects.new("dbg_" + n, m)
        bpy.context.scene.collection.objects.link(o)
        dobjs.append(o)
    for o in bpy.context.scene.objects:
        o.select_set(o in dobjs)
    bpy.ops.export_scene.gltf(filepath=DEBUG, export_format="GLB", use_selection=True)
    for o in dobjs:
        bpy.data.objects.remove(o)

out_objs = []
counts = {}
for i, n in enumerate(NAMES):
    pbm = piece_bm(i)
    if not pbm.faces:
        pbm.free()
        continue
    place(pbm, n)
    o = make_obj(pbm, n)
    pbm.free()
    counts[n] = tris_of(o)
    out_objs.append(o)

# --- 6. the far LOD: each piece decimated (the head to FAR_HEAD, the body to FAR_BODY in all)
body_near = sum(v for k, v in counts.items() if k != "head")
far_counts = {}
for o in list(out_objs):
    n = o.name
    fo = o.copy()
    fo.data = o.data.copy()
    fo.name = n + "_far"
    bpy.context.scene.collection.objects.link(fo)
    r = (FAR_HEAD / counts[n]) if n == "head" else (FAR_BODY / body_near)
    bpy.context.view_layer.objects.active = fo
    md = fo.modifiers.new("dec", "DECIMATE")
    md.ratio = min(1.0, r)
    md.use_collapse_triangulate = True
    with bpy.context.temp_override(object=fo, active_object=fo):
        bpy.ops.object.modifier_apply(modifier="dec")
    far_counts[n] = tris_of(fo)
print("PILOT near", counts, "body", body_near, "head", counts.get("head", 0))
print("PILOT far", far_counts, "body", sum(v for k, v in far_counts.items() if k != "head"))

# --- 7. (the textures: both baked above, 1024 px each, their islands bled 6 px by the bake)

# --- 8. export: the pieces and the rig
bpy.data.objects.remove(ob)
for o in bpy.context.scene.objects:
    o.select_set(o.type == "MESH")
image.pack()
image.file_format = "PNG"
os.makedirs(os.path.dirname(os.path.abspath(DST)), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=DST, export_format="GLB", use_selection=True, export_yup=True,
                          export_image_format="AUTO", export_materials="EXPORT")


def rel(n):
    p = PARENT[n]
    v = PIV[n] - (PIV[p] if p else Vector())
    return [round(v.x, 4), round(v.y, 4), round(v.z, 4)]


at = {n: rel(n) for n in NAMES}
rig = {
    "male": SEX == "male",
    "height": B["height"],
    "hip_y": round(PIV["hips"].y, 4),
    "waist": at["torso"][1],
    "neck": at["head"][1],
    "sh_x": round(abs(at["arm_r"][0]), 4),
    "sh_y": at["arm_r"][1],
    "upper": round(-at["elbow_r"][1], 4),
    "fore": round((GJ["elbow_r"] - GJ["wrist_r"]).length, 4),
    "leg_x": round(abs(at["leg_r"][0]), 4),
    "thigh": round(-at["knee_r"][1], 4),
    "shin": round(PIV["knee_r"].y - BOOT_H, 4),  # (to the ankle: the boot BOOT_H under it)
    "at": at,
    # the ankle (the procedural boot's top) in each knee pivot's space
    "ankle_l": [round(v, 4) for v in (GJ["ankle_l"] - PIV["knee_l"])],
    "ankle_r": [round(v, 4) for v in (GJ["ankle_r"] - PIV["knee_r"])],
    "boot": "procedural" if B["heeled"] else "meshy",
    "scale": s,
    "near_tris": counts,
    "far_tris": far_counts,
}
if VARIANT:
    rig["variant"] = VARIANT
if NO_HEAD:
    rig["no_head"] = True
    # the neck seal's rim in the head pivot's space (game m): where "meshy_gel_full" seats a Meshy
    # head's neck (pilot_figure.gd _gel_head_xf): its centre, mean radius, the rim's lowest point (the
    # front) and highest (the back)
    sp = [G(v) - PIV["head"] for v in SEAL]
    sc_ = sum(sp, Vector()) / len(sp)
    rig["seal"] = {
        "c": [round(sc_.x, 4), round(sc_.y, 4), round(sc_.z, 4)],
        "r": round(sum(Vector((p.x - sc_.x, 0, p.z - sc_.z)).length for p in sp) / len(sp), 4),
        "lo": round(min(p.y for p in sp), 4), "hi": round(max(p.y for p in sp), 4),
    }
if B["bust"]:
    bx, by_, bz = B["bust"]
    # the base bust's swell for the docs and the 0..1 range: the front profile's deepest point under
    # the chord from the under-bust (bz - 0.12) to the upper chest (bz + 0.09), down the bust's line
    # (x = bx), calibrated to the procedural figure's cm (the hybrid's female, 4.0 cm in its terms,
    # measures 4.9 so)
    Cb = np.array([v.co[:] for v in bm.verts])
    band = Cb[np.abs(np.abs(Cb[:, 0]) - bx) < 0.02]  # (the decimated body: a wide band)
    zs = np.arange(bz - 0.12, bz + 0.0901, 0.01)
    fy = np.array([(lambda p: p[:, 1].min() if len(p) else np.nan)(band[np.abs(band[:, 2] - z) < 0.012]) for z in zs])
    ok = ~np.isnan(fy)
    fy = np.interp(zs, zs[ok], fy[ok])
    ch = fy[0] + (fy[-1] - fy[0]) * (zs - zs[0]) / (zs[-1] - zs[0])
    sw = float((ch - fy).max()) * s * 100.0 * 4.0 / 4.9
    rig["bust_base_cm"] = round(sw, 1)
    print("PILOT bust base swell %.1f cm (the procedural figure's terms)" % sw)
    c = G(Vector((bx, by_, bz))) - PIV["torso"]
    rig["bust"] = [round(abs(c.x), 4), round(c.y, 4), round(c.z, 4)]
with open(os.path.splitext(DST)[0] + ".json", "w") as f:
    json.dump(rig, f, indent=1)
print("PILOT rig", json.dumps({k: v for k, v in rig.items() if k not in ("at",)}))
print("PILOT exported", DST)
