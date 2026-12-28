"""GLASSES OFF A MESHY HEAD (2026-11-03, the Developer: "make a meshy head from a gpt concept art, then explode the glasses
off?", "do it the better way"; "they should be transparent for the actual lenses"): GPT draws the bald base woman
wearing the pair (docs/gpt/images/bald-head-glasses-sheet-v2-*.png), Meshy builds that head (multi-image, full detail)
and Auto Split names its parts (models-inbox/eyes/glasses_head_raw.glb + _split.glb). Here:

  * the textured glasses are cut off the textured head, each face going with the split part nearest it (the frame,
    the lenses, the arms named on the command line);
  * the lenses are the split's own lens parts (their exact shapes) in clear glass (LENS_ALPHA: the eyes show
    through; Meshy can't build see-through, so the sheet drew them tinted to get lens shapes at all; its textured
    faces there, with the eyes painted on, are dropped);
  * the pair is scaled so its lenses sit centred on the reference face's eyes (assets/wardrobe/eyes/face_points.json,
    master_), as far off the face as Meshy put them on its own head, and its arms eased out or in behind the hinges
    to land on the reference ears (they come over the ear and hook behind it, as drawn);
  * the ORIGIN at the bridge, y up / z her front, model metres; rigid on the Head bone (Set4Hat.wear_eyes).

    blender -b -P tools/blender/glasses_from_meshy.py -- <raw.glb> <split.glb> <out.glb> <frame parts,..> <lens parts,..>
        [<lens r,g,b,a>]   (tinted lenses: the aviators' sunglass green, more opaque; default the clear glass)
        [<frame #hex>]     (the frame's texture recoloured so its average is this sRGB colour: the aviators' pale
                           lemon to GPT's classic aviator gold, #C9A84A)
      -> <out.glb>, and assets/wardrobe/eyes/src/<out name>.blend (with the reference head, for new pairs to follow)
"""
import json
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
EYES = os.path.join(ROOT, "assets", "wardrobe", "eyes")
BODY = os.path.join(ROOT, "assets", "pilots", "set4", "master_cap.glb")
LENS_ALPHA = 0.12
NEAR = 0.01  # (Meshy units: a raw face this close to a glasses part goes with the glasses)
LENS_KEEP = 0.03  # (the split's lens parts are dense: kept to this much)
INSET = 0.06  # (of a lens's width: a textured face this far inside its outline is lens, not rim)
LENS_BIAS = 0.004  # (a face this nearly as close to a lens as to the frame is lens: the lenses are thin, in the rims)
EAR_CLEAR = 0.004  # m: an arm's inside off the ear point
FRAME_NEAR = 0.3  # (texel colour distance: a head face this near the frame's colour, in the frame's box, is frame)
MIN_GAP = 0.004  # m: the lenses' backs at least this far off the eye surface (the aviators' Meshy gap read 0: clipping)

a = sys.argv[sys.argv.index("--") + 1:]
RAW, SPLIT, OUT = a[0], a[1], a[2]
FRAME = a[3].split(",")
LENSES = a[4].split(",")
TINT = [float(x) for x in a[5].split(",")] if len(a) > 5 else [0.8, 0.9, 1.0, LENS_ALPHA]
WARM = [int(a[6].lstrip("#")[i:i + 2], 16) / 255 for i in (0, 2, 4)] if len(a) > 6 else None


def gl(v):  # Blender -> glTF frame
    return Vector((v.x, v.z, -v.y))


def bl(v):
    return Vector((v[0], -v[2], v[1]))


bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SPLIT)
parts = {o.name: o for o in bpy.data.objects if o.type == "MESH"}
dg = bpy.context.evaluated_depsgraph_get()
trees = {n: (BVHTree.FromObject(o, dg), o.matrix_world.copy(), o.matrix_world.inverted()) for n, o in parts.items()}
old = set(bpy.data.objects)
bpy.ops.import_scene.gltf(filepath=RAW)
raw = max((o for o in set(bpy.data.objects) - old if o.type == "MESH"), key=lambda o: len(o.data.polygons))
rw = raw.matrix_world


def nearest(p, only=None):
    best, bd = None, 9.0
    for n, (t, mw, mi) in trees.items():
        if only is not None and n not in only:
            continue
        r = t.find_nearest(mi @ p)
        if r[0] is not None:
            d = ((mw @ r[0]) - p).length
            if d < bd:
                best, bd = n, d
    return best, bd


# each raw face to the split part nearest it
bm = bmesh.new()
bm.from_mesh(raw.data)
bm.transform(rw)
bm.faces.ensure_lookup_table()
kind = {}
for f in bm.faces:
    c = f.calc_center_median()
    n, d = nearest(c)
    if d < NEAR and (n in FRAME or n in LENSES):
        dl = nearest(c, LENSES)[1]
        kind[f.index] = "lens" if dl < nearest(c, FRAME)[1] + LENS_BIAS else "frame"
# the lenses: the split's own lens parts (their exact shapes), not the textured faces there (Meshy painted the eyes
# onto them, and a remeshed face can straddle a lens and its rim)
lens_objs = [parts[n] for n in LENSES]
lens_pts = {1: [], -1: []}
boxes = []
for o in lens_objs:
    ws = [o.matrix_world @ v.co for v in o.data.vertices]
    c = sum(ws, Vector()) / len(ws)
    lens_pts[1 if c.x > 0 else -1] += ws
    lo = Vector([min(p[k] for p in ws) for k in range(3)])
    hi = Vector([max(p[k] for p in ws) for k in range(3)])
    boxes.append((lo, hi))
lc = {s_: sum(p, Vector()) / len(p) for s_, p in lens_pts.items()}


def in_lens(c):
    for lo, hi in boxes:
        ix, iz = (hi.x - lo.x) * INSET, (hi.z - lo.z) * INSET
        if lo.x + ix < c.x < hi.x - ix and lo.z + iz < c.z < hi.z - iz and lo.y - 0.03 < c.y < hi.y + 0.03:
            return True
    return False


# a face by the lenses is dropped only if its texture is lens-coloured, not frame-coloured (a box round a teardrop lens
# takes in its curved rim: the aviators lost their lower rims to the box alone)
_img = next(n.image for n in raw.data.materials[0].node_tree.nodes if n.type == "TEX_IMAGE" and n.image
            and n.image.colorspace_settings.name == "sRGB")
_w, _h = _img.size
_px = _img.pixels[:]
_uv = bm.loops.layers.uv.active


def texel(f):
    u = sum(l[_uv].uv.x for l in f.loops) / len(f.loops)
    v = sum(l[_uv].uv.y for l in f.loops) / len(f.loops)
    i = (int((v % 1.0) * (_h - 1)) * _w + int((u % 1.0) * (_w - 1))) * 4
    return Vector(_px[i:i + 3])


def middle(c):  # (the inner half of a lens's box: lens for sure)
    for lo, hi in boxes:
        m, hw = (lo + hi) / 2, (hi - lo) / 4
        if abs(c.x - m.x) < hw.x and abs(c.z - m.z) < hw.z:
            return True
    return False


near = [f for f in bm.faces if kind.get(f.index) == "lens" or (f.index in kind and in_lens(f.calc_center_median()))]
lens_cols = [texel(f) for f in near if middle(f.calc_center_median())]
frame_cols = [texel(f) for f in bm.faces if kind.get(f.index) == "frame" and f not in near]
lens_col = sum(lens_cols, Vector()) / max(1, len(lens_cols))
frame_col = sum(frame_cols, Vector()) / max(1, len(frame_cols))
print("COLOURS lens", [round(x, 3) for x in lens_col], "frame", [round(x, 3) for x in frame_col])
kept = 0
for f in near:
    t = texel(f)
    if middle(f.calc_center_median()) or (t - lens_col).length <= (t - frame_col).length:  # (a lens's middle: never rim)
        kind[f.index] = "drop"
    else:
        kind[f.index] = "frame"
        kept += 1
print("RIM kept", kept, "of", len(near), "faces by the lenses")
# frame-coloured faces the split left in the head (the 4-view aviators' arms, hinge to ear), within the frame parts' box
fb = [parts[n].matrix_world @ v.co for n in FRAME for v in parts[n].data.vertices]
flo = Vector([min(p[k] for p in fb) for k in range(3)]) - Vector((0.01, 0.01, 0.01))  # (Meshy units)
fhi = Vector([max(p[k] for p in fb) for k in range(3)]) + Vector((0.01, 0.01, 0.04))  # (up: the top bar, pressed into the brow)
rest = [f for f in bm.faces if f.index not in kind]
skin = sum((texel(f) for f in rest[::7]), Vector()) / max(1, len(rest[::7]))
grabbed = 0
for f in rest:
    c = f.calc_center_median()
    if all(flo[k] < c[k] < fhi[k] for k in range(3)):
        t = texel(f)
        ch = lambda q: q / max(1e-3, q.x + q.y + q.z)  # (the hue alone: Meshy's gold and skin are near in plain RGB)
        if (t - frame_col).length < FRAME_NEAR and (ch(t) - ch(frame_col)).length < 0.5 * (ch(t) - ch(skin)).length:
            kind[f.index] = "frame"
            grabbed += 1
print("ARMS grabbed", grabbed, "frame-coloured faces from the head")
# and the other way: skin-coloured slivers the split left on the frame (by the brows) go back to the head
ch = lambda q: q / max(1e-3, q.x + q.y + q.z)
slivers = 0


def corner(l):
    u, v = l[_uv].uv
    i = (int((v % 1.0) * (_h - 1)) * _w + int((u % 1.0) * (_w - 1))) * 4
    return Vector(_px[i:i + 3])


def skinny(t):
    return (ch(t) - ch(skin)).length < (ch(t) - ch(frame_col)).length and (t - skin).length < (t - lens_col).length


for f in bm.faces:  # (by its corners too: the remesh's long spikes run from the rim up into the brow)
    if kind.get(f.index) == "frame":
        if skinny(texel(f)) or sum(skinny(corner(l)) for l in f.loops) * 2 > len(f.loops):
            del kind[f.index]
            slivers += 1
print("SLIVERS", slivers, "skin-coloured faces back to the head")
head_faces = [f for f in bm.faces if f.index not in kind]
# how far Meshy's lenses sit off its face: a ray back from each lens middle onto the head
hb = bmesh.new()
for f in head_faces:
    hb.faces.new([hb.verts.new(v.co) for v in f.verts])
htree = BVHTree.FromBMesh(hb)
gaps = []
for s_ in (1, -1):
    hit = htree.ray_cast(lc[s_] + Vector((0, -0.05, 0)), Vector((0, 1, 0)), 1.0)
    hit_lens_back = max(p.y for p in lens_pts[s_])
    if hit[0] is not None:
        gaps.append(hit[0].y - hit_lens_back)
gap = max(0.0, sum(gaps) / len(gaps)) if gaps else 0.03
hb.free()
bmesh.ops.delete(bm, geom=head_faces + [f for f in bm.faces if kind.get(f.index) == "drop"], context="FACES")
bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
n_frame = len(bm.faces)
for o in lens_objs:  # (the lens parts, in the world, after the frame's faces)
    tmp = o.copy()
    tmp.data = o.data.copy()
    bpy.context.scene.collection.objects.link(tmp)
    md = tmp.modifiers.new("thin", "DECIMATE")
    md.ratio = LENS_KEEP  # (untextured: decimating loses nothing)
    lm = bpy.data.meshes.new_from_object(tmp.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    lm.transform(tmp.matrix_world)
    bm.from_mesh(lm)
    bpy.data.meshes.remove(lm)
    bpy.data.objects.remove(tmp, do_unlink=True)
me = bpy.data.meshes.new("glasses")
bm.to_mesh(me)
bm.free()
for m in raw.data.materials:
    me.materials.append(m)
if WARM:  # (the frame's colour texture scaled so the texels under the frame average to WARM)
    import numpy as np
    for n in me.materials[0].node_tree.nodes:
        if n.type == "TEX_IMAGE" and n.image and n.image.colorspace_settings.name == "sRGB":
            w, h = n.image.size
            px = np.empty(len(n.image.pixels), dtype=np.float32)
            n.image.pixels.foreach_get(px)
            px = px.reshape(-1, 4)
            uv = me.uv_layers.active.data
            at = [int((uv[li_].uv[1] % 1.0) * (h - 1)) * w + int((uv[li_].uv[0] % 1.0) * (w - 1))
                  for p_ in me.polygons if p_.index < n_frame for li_ in p_.loop_indices]
            mean = px[at, :3].mean(axis=0)
            px[:, :3] = np.clip(px[:, :3] * (np.array(WARM, dtype=np.float32) / np.maximum(mean, 1e-3)), 0, 1)
            print("FRAME mean", [round(float(x), 3) for x in mean], "->", [round(x, 3) for x in WARM])
            n.image.pixels.foreach_set(px.ravel())
            n.image.pack()
glass = bpy.data.materials.new("lens_glass")
glass.use_nodes = True
b = glass.node_tree.nodes["Principled BSDF"]
b.inputs["Base Color"].default_value = (TINT[0], TINT[1], TINT[2], 1)
b.inputs["Alpha"].default_value = TINT[3]
b.inputs["Roughness"].default_value = 0.03
glass.surface_render_method = "BLENDED"
me.materials.append(glass)
li = len(me.materials) - 1
for p_ in me.polygons:
    p_.material_index = li if p_.index >= n_frame else 0

# onto the reference face: the lens middles on its eyes, Meshy's gap off the face, the arms to its ears
fp = json.load(open(os.path.join(EYES, "face_points.json")))["master_"]
el, er = Vector(fp["eye_l"]), Vector(fp["eye_r"])
ml, mr = gl(lc[1]), gl(lc[-1])
s = (el.x - er.x) / (ml.x - mr.x)
lens_mid = (ml + mr) / 2
front_m = max(gl(Vector(v.co)).z for v, ok in zip(me.vertices, [True] * len(me.vertices)))  # (unused: for the log)
lens_back = gl(Vector((0, max(p.y for p in lens_pts[1] + lens_pts[-1]), 0))).z
target = Vector((0, (el.y + er.y) / 2, fp["eye_front"] + max(gap * s, MIN_GAP)))
for v in me.vertices:
    p = gl(v.co)
    p = (p - Vector((lens_mid.x, lens_mid.y, lens_back))) * s + target
    v.co = p  # (glTF frame, metres, for now)
# the arms out or in to the ears, behind the hinges, eased from the hinge back
hinge_z = fp["eye_front"] - 0.01
ear_z = (fp["ear_l"][2] + fp["ear_r"][2]) / 2
for side, ear in ((1, fp["ear_l"]), (-1, fp["ear_r"])):
    arm = [v for v in me.vertices if side * v.co.x > 0 and v.co.z < hinge_z]
    at_ear = [v.co for v in arm if abs(v.co.z - ear[2]) < 0.02]
    if not at_ear:
        continue
    inner = min(side * p.x for p in at_ear)
    want = side * ear[0] + EAR_CLEAR
    for v in arm:
        t = max(0.0, min(1.0, (hinge_z - v.co.z) / max(hinge_z - ear_z, 1e-4)))
        v.co.x = side * (abs(v.co.x) + (want - inner) * t)
    print("ARM", side, "moved out by %.4f m at the ear" % (want - inner))
bridge = target.copy()
for v in me.vertices:
    v.co = bl(v.co - bridge)  # (origin at the bridge, back to Blender's frame for the export)
gls = bpy.data.objects.new(os.path.splitext(os.path.basename(OUT))[0], me)
bpy.context.scene.collection.objects.link(gls)
for o in list(bpy.data.objects):
    if o is not gls:
        bpy.data.objects.remove(o, do_unlink=True)
for p in me.polygons:
    p.use_smooth = True
gls.select_set(True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True)
# the .blend to model new pairs over: these glasses on the reference head, at the bridge
gls.location = bl(bridge)
bpy.ops.import_scene.gltf(filepath=BODY)
os.makedirs(os.path.join(EYES, "src"), exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(EYES, "src", os.path.splitext(os.path.basename(OUT))[0] + ".blend"))
print("GLASSES", OUT, "faces", len(me.polygons), "lens faces", sum(1 for p in me.polygons if p.material_index == li), "scale %.4f" % s, "gap off the face %.4f m" % (gap * s))
