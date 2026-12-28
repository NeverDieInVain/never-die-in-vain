"""The Grappler-class BETA v5 (the Developer 2026-11-14): their GPT-simplified Meshy model ("Pale Horned Horror",
models-inbox/grappler/horror: the chest's tangle of cables gone, the claws on the shoulders, posed high for Meshy), built
by v3's pipeline (tools/blender/grappler_v3.py: decimate, bake, rig, cycles, VAT) through v4's overrides
(tools/blender/grappler_v4.py: per-leg rig, every black a real part) with this body's own joints, measured here.

The source: the full model (tools/blender/grappler_v5_prep.py load_full: centred, the crown at 16.7 m) with its claws
lowered to rest (each turned about its root on the shoulder, tip forward and down as v3's / v4's hung; the shoulder's
skin round the root eased after it). Its texture is the retextured one (tools/grappler_v5_retexture.py: the leather
grain, the folds' shadow from the full model, the blotches, the darker underside, the rock on the claws and spikes, the
hoof tile), on Meshy's own UVs, which v3's bake carries onto the build's UVs.

  blender -b --python tools/blender/grappler_v5.py -- probe <dir>        (the joints measured, a marker render)
  blender -b --python tools/blender/grappler_v5.py -- lowered <dir>      (the lowered source rendered)
  blender -b --python tools/blender/grappler_v5.py -- build [--tris N] [--bake <pack>]
  blender -b --python tools/blender/grappler_v5.py -- render <dir> [views/cycles]
  blender -b --python tools/blender/grappler_v5.py -- bake <pack>
"""
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
_argv = sys.argv
sys.argv = [sys.argv[0]]
import grappler_v4 as v4  # noqa: E402 (v4's overrides installed on v3)
import grappler_v5_prep as prep  # noqa: E402
sys.argv = _argv
g = v4.g
import vatlib  # noqa: E402

ROOT = g.ROOT
g.SRC_TEX = os.environ.get("V5_SRC_TEX") or os.path.join(ROOT, "docs", "art", "beta", "blender", "grappler_v5_try_albedo.png")  # (V5_SRC_TEX: another retexture try)
g.BLEND = os.environ.get("V5_BLEND") or os.path.join(ROOT, "docs", "art", "beta", "blender", "grappler_v5.blend")  # (V5_BLEND: e.g. grappler_v5_raised.blend, to re-bake a texture on the raised build)
g.TEX_PNG = os.environ.get("V3_TEXPNG") or os.path.join(ROOT, "docs", "art", "beta", "blender", "grappler_v5_albedo.png")  # (V3_TEXPNG honoured: a try must not overwrite the build's texture)
g.AO_K = 0.0  # (the Developer 2026-11-14: "whys it gone super dark now" - the folds' shadow went in twice: the retexture's, baked from the full model, and v3's own bake on top (0.81 -> 0.68 -> 0.52 bright); only the retexture's now)
G = vatlib.G
vatlib.WELD_NORMALS = True  # (the seam copies of Meshy's sliver uvs shade as one surface: vatlib.weld_normals)

# the claws: their roots on the shoulders and tips as Meshy posed them (Godot; measured on the 15k dump), and where the
# tips go at rest (forward and down, clear of the ground; the -x claw mirrored)
CLAW_ROOT = (6.2, 8.1, -2.7)
CLAW_TIP_HIGH = (9.2, 15.5, -10.7)
CLAW_TIP_REST_S = {1: (12.4, 3.4, -11.2), -1: (-13.2, 3.6, -10.4)}  # (out and a little up, clear of the flanks and front legs: at (10.4, 2.4, -12.2) / (-11.8, 3.0, -11.0) they rested inside the body's sides and the front thighs - the Developer 2026-11-15, the swipes "clip through its body")
CLAW_TIP_REST = CLAW_TIP_REST_S[1]  # (the Developer 2026-11-14: (8.8, 1.8, -13) laid the -x claw into its front leg, which stands 2.5 m further forward: angled out to clear it)
ROOT_EASE = (2.2, 0.5)
ROOT_EASE_R = (3.8, 1.6)
REST_SHIFT = (0.6, 1.4)
CLAW_TWIST = float(os.environ.get("V5_CLAW_TWIST", "40"))  # (deg about the claw's length, anticlockwise from the shoulder)  # (m: each lowered claw shifted out, forward - its base clear of the front hip)  # (m from the claw's root: the shoulder's skin eased after the lowered claw, fully turned inside 0.9, not at all past 3.2)  # (m from the root: the shoulder's skin turned with the claw, fading over this)


def _mirror(p, s):
    return (p[0] * s, p[1], p[2])


def _claw_select(co, lum):
    """The claws' vertices (Blender frame): dark, out past the shoulders, in front, off the ground."""
    x, y, z = co[:, 0], co[:, 1], co[:, 2]
    return (lum < 0.3) & (np.abs(x) > 5.0) & (z > 3.5) & (y < -0.9)


def lower_claws(ob):
    me = ob.data
    n = len(me.vertices)
    co = np.empty(n * 3, np.float32)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    lum, W, H = prep.tex_lum()
    nl = len(me.loops)
    uv = np.empty(nl * 2, np.float32)
    me.uv_layers.active.data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2)
    lv = np.empty(nl, np.int32)
    me.loops.foreach_get("vertex_index", lv)
    lx = np.clip((uv[:, 0] % 1.0 * W).astype(int), 0, W - 1)
    ly = np.clip((uv[:, 1] % 1.0 * H).astype(int), 0, H - 1)
    vl = np.bincount(lv, lum[ly, lx], n) / np.maximum(np.bincount(lv, None, n), 1)
    claw = _claw_select(co, vl)
    for s in (1, -1):
        Rt = G(*_mirror(CLAW_ROOT, s))
        d0 = G(*_mirror(CLAW_TIP_HIGH, s)) - Rt
        d1 = G(*_mirror(CLAW_TIP_REST, s)) - Rt
        q = d0.rotation_difference(d1)
        M = np.array(q.to_matrix(), np.float32)
        r = np.array(Rt, np.float32)
        side = np.sign(co[:, 0]) == s
        sel = claw & side
        co[sel] = (co[sel] - r) @ M.T + r
        # the shoulder's skin round the root: turned part of the way, fading out
        d = np.linalg.norm(co - r, axis=1)
        k = np.clip((ROOT_EASE[0] - d) / (ROOT_EASE[0] - ROOT_EASE[1]), 0, 1)
        k = k * k * (3 - 2 * k)
        ease = np.nonzero((~claw) & side & (k > 0))[0]
        ax, ang = q.to_axis_angle()
        a = np.array(ax, np.float32)
        th = (ang * k[ease])[:, None]
        v = co[ease] - r
        # (Rodrigues: each eased vertex turned about the root by its fraction of the claw's turn)
        v = v * np.cos(th) + np.cross(a, v) * np.sin(th) + a * (v @ a)[:, None] * (1 - np.cos(th))
        co[ease] = v + r
        print("CLAW %+d: %d claw verts turned, %d shoulder verts eased" % (s, sel.sum(), len(ease)))
    # the gap between each claw and its front leg (a claw laid into a leg fuses with it in the build)
    from mathutils.kdtree import KDTree
    leg = (~claw) & (co[:, 2] < 7.0) & (co[:, 2] > 1.6) & (np.abs(co[:, 0]) > 4.0)
    for s in (1, -1):
        li = np.nonzero(leg & (np.sign(co[:, 0]) == s))[0]
        kd = KDTree(len(li))
        for j, i in enumerate(li):
            kd.insert(co[i], j)
        kd.balance()
        ci = np.nonzero(claw & (np.sign(co[:, 0]) == s))[0][::7]
        gap = min(kd.find(co[i])[2] for i in ci)
        print("CLAW %+d: %.2f m from the leg" % (s, gap))
    me.vertices.foreach_set("co", co.ravel())
    me.update()


def load_source():
    ob = prep.load_full()
    ob.name = "MeshySrc"
    # (the Developer 2026-11-14: "keep the claws raised high until all the texture work, UV baking etc is done, then you
    # can skeletonise the claw, and return them to a normal position after" - "that way no vertexes get baked onto the
    # wrong area": the build is of the claws as Meshy posed them; `rest` turns them down by their bones afterwards)
    # the retextured albedo (on Meshy's UVs) as the material v3's bake reads
    mat = bpy.data.materials.new("v5_src")
    mat.use_nodes = True
    nt = mat.node_tree
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(g.SRC_TEX, check_existing=True)
    nt.links.new(tex.outputs["Color"], nt.nodes["Principled BSDF"].inputs["Base Color"])
    ob.data.materials.clear()
    ob.data.materials.append(mat)
    for p in ob.data.polygons:
        p.material_index = 0
    return ob


g.load_source = load_source
v4.load_source = load_source


# --- v5's joints (Godot metres, front -z), measured off the lowered source (probe: tools/blender/v4_probe.py) -----------
def _spine(s, n=5, tip=CLAW_TIP_HIGH):
    r = _mirror(CLAW_ROOT, s)
    t = tip[s] if isinstance(tip, dict) else _mirror(tip, s)
    return [tuple(r[i] + (t[i] - r[i]) * k / (n - 1) for i in range(3)) for k in range(n)]


V5 = {
    "PIV_BODY": (0.0, 7.2, 3.5),
    "BODY_TAIL": (0.0, 7.2, -0.5),
    "PIV_CHEST": (0.0, 7.4, -1.0),
    "CHEST_TAIL": (0.0, 7.6, -4.0),
    "MAW_HINGE": (0.0, 6.8, -3.8),
    "MAW_TAIL": (0.0, 5.6, -5.0),
    # the neck rises from the back of the body, curls up and forward to the head
    "STALK": [(0.1, 9.8, 4.6), (0.08, 11.18, 4.44), (0.0, 12.6, 2.4), (0.05, 13.2, 1.6)],
    "BULB_C": (0.05, 15.0, 1.9),
    "BULB_TAIL": (0.05, 16.9, 1.9),
    "MOUTH": (0.1, 13.73, 0.2),
    "BULB_JAW": (0.1, 13.85, 0.9),
    "JAW_TAIL": (0.1, 13.3, 0.0),
    "OVI": [(0.0, 4.0, -1.0), (0.0, 3.3, -2.2), (0.03, 2.85, -4.4), (0.06, 2.4, -6.6)],
    # the claws sit straight on the shoulders: the "arm" is the shoulder's lump, the "wrist" the claw's root
    "SHOULDER": (3.6, 7.9, -2.0),
    "SHOULDERS": {1: (3.6, 7.9, -2.0), -1: (-3.6, 7.9, -2.0)},
    "WRIST": {1: CLAW_ROOT, -1: _mirror(CLAW_ROOT, -1)},
    "CLAW": {1: _spine(1), -1: _spine(-1)},
    "CLAW_REACH": 3.4,
    "HOOF_H": 1.5,
    "YAW": 0.0,
    "MIRROR_X": 0.0,
    "TRIS": 15000,
}
# the legs, each its own (the right pair stands ~2.3 m further back than the left): hip, knee hint, foot (Godot)
LEGS5 = {
    ("F", -1): {"H": (-5.0, 7.4, 0.6), "K": (-6.3, 3.9, 0.7), "F": (-6.84, 0.06, -0.08)},
    ("F", 1): {"H": (5.0, 7.4, 3.9), "K": (7.3, 3.9, 2.9), "F": (7.69, 0.06, 2.53)},
    ("B", -1): {"H": (-4.3, 7.6, 6.0), "K": (-5.8, 3.6, 7.4), "F": (-6.05, 0.06, 8.27)},
    ("B", 1): {"H": (3.6, 7.7, 7.9), "K": (5.8, 3.6, 9.1), "F": (6.23, 0.06, 10.54)},
}
for _k, _v in V5.items():
    setattr(g, _k, _v)
    setattr(v4, _k, _v)
v4.LEGS4 = LEGS5
v4._CENTRE = (0.26, 0.0, 5.3)

_classify4 = v4.classify


def classify(me, col):
    """v4's, then the claws exactly: every dark vertex in the claws' region as Meshy posed them (out past the shoulders,
    in front, off the ground - as _claw_select picked them whole), and nothing else (v4's rule by distance from a spine
    took the back's spikes too: lowered with the claws they tore into shards)."""
    part, surf, grp, rigid = _classify4(me, col)
    add = drop = 0
    for i, v in enumerate(me.vertices):
        p = v.co
        dark = g.is_dark(col[i])
        inside = dark and abs(p.x) > 5.0 and p.z > 3.5 and p.y < -0.9
        isclaw = rigid[i] is not None and rigid[i].startswith("club.")
        if inside and not isclaw:
            s = 1 if p.x > 0 else -1
            rigid[i] = "club." + ("R" if s > 0 else "L")
            grp[i] = g.GV_CLUB_R if s > 0 else g.GV_CLUB_L
            part[i] = 3.0
            surf[i] = float(g.SURF_CHITIN)
            add += 1
        elif isclaw and not (abs(p.x) > 4.6 and p.z > 3.0 and p.y < -0.5):
            rigid[i] = None
            grp[i] = g.GV_SPIKES if dark and p.z > 8.0 else g.GV_BODY
            part[i] = 1.0
            drop += 1
    print("CLASSIFY v5: %d claw verts added, %d dropped (not in the claws' region)" % (add, drop))
    return part, surf, grp, rigid


g.classify = classify


def skin_caps(ob):
    if "capflag" not in ob.data.attributes:
        print("CAPS v5: none to skin")
        return
    return g.blend_caps(ob)


g.skin_caps = skin_caps
v4.skin_caps = skin_caps


# --- the texture: Meshy's own UVs kept (the Developer 2026-11-14: the game's texture was nothing like the reference
# render - "yes if you think that will get us back to the reference image I want"). v3 unwraps its own layout and
# re-bakes the colour onto it: on v5 that bake came out streaked, the claws zebra-striped, and v3's built grin blacked
# the back of the head. Here the decimated mesh keeps Meshy's UVs through v3's colour split (each face's corners'
# uvs carried by face order), the vertices split along Meshy's seams (one uv a vertex, as the game needs), and the
# texture is the retexture itself (grappler_v5_try_albedo.png: the reference render's), no bake; no built grin (the
# model has its own teeth, painted).
FACE_UV = []
_split3 = g.split_colours


def split_colours(me, vcol, fcls):
    uvl = me.uv_layers.active.data
    FACE_UV[:] = [[uvl[li].uv.copy() for li in f.loop_indices] for f in me.polygons]
    out, cols = _split3(me, vcol, fcls)
    if len(out.polygons) != len(FACE_UV):
        raise RuntimeError("split_colours changed the face count (%d -> %d): the uvs can't follow" % (len(FACE_UV), len(out.polygons)))
    return out, cols


def unwrap_split(me, col, vc):
    key = {}
    verts, cols, vcs, vuv, faces = [], [], [], [], []
    for fi, f in enumerate(me.polygons):
        ids = []
        for k, li in enumerate(f.loop_indices):
            v = me.loops[li].vertex_index
            uv = FACE_UV[fi][k]
            kk = (v, round(uv.x * 8192), round(uv.y * 8192))
            if kk not in key:
                key[kk] = len(verts)
                verts.append(me.vertices[v].co.copy())
                cols.append(col[v])
                vcs.append(vc[v])
                vuv.append(uv.copy())
            ids.append(key[kk])
        faces.append(ids)
    out = bpy.data.meshes.new("Grappler")
    out.from_pydata([tuple(v) for v in verts], [], faces)
    out.validate()
    ul = out.uv_layers.new(name="TexUV")
    for li, lp in enumerate(out.loops):
        ul.data[li].uv = vuv[lp.vertex_index]
    print("UNWRAP v5: Meshy's uvs kept, %d -> %d verts (its seams)" % (len(me.vertices), len(verts)))
    return out, cols, vcs, vuv


AO_PNG = os.path.join(ROOT, "models-inbox", "grappler", "horror", "horror_15000_ao.png")


def bake_texture(ob, src):
    """No bake: the retexture (on Meshy's uvs) is the texture; alpha the game's wetness (as v3's: the black glossy, the
    folds wetter - from the folds' shadow baked off the full model)."""
    img = bpy.data.images.load(g.SRC_TEX, check_existing=False)
    W, H = img.size
    a = np.empty(W * H * 4, np.float32)
    img.pixels.foreach_get(a)
    a = a.reshape(-1, 4)
    if os.path.exists(AO_PNG):
        ao = bpy.data.images.load(AO_PNG)
        ao.colorspace_settings.name = "Non-Color"
        if tuple(ao.size) != (W, H):
            ao.scale(W, H)
        o = np.empty(W * H * 4, np.float32)
        ao.pixels.foreach_get(o)
        o = o.reshape(-1, 4)[:, 0]
    else:
        o = np.ones(W * H, np.float32)
    lumv = a[:, 0] * 0.2126 + a[:, 1] * 0.7152 + a[:, 2] * 0.0722
    a[:, 3] = np.clip(0.18 + 0.4 * (lumv < 0.04) + 0.25 * (1.0 - np.clip(o, 0.0, 1.0)), 0.0, 1.0)
    out = bpy.data.images.new("grappler_v5_albedo", W, H, alpha=True)
    out.pixels.foreach_set(a.ravel())
    out.filepath_raw = g.TEX_PNG
    out.file_format = "PNG"
    out.save()
    print("TEXTURE v5 (no bake) ->", g.TEX_PNG)
    ob.data.materials.clear()
    return out


_decimate3 = g.decimate


def decimate(src, tris):
    """(the Developer 2026-11-15: the build's mesh "looks like shit" beside the reference render's) The reference's
    decimation: plain collapse, even over the whole surface (v3's gave the dark parts and teeth 20x the weight - 'keep'
    - and starved the skin into facets). v3's weld of hair-apart vertices and loose bits kept."""
    vg = src.vertex_groups.get("keep")
    if vg is not None:
        src.vertex_groups.remove(vg)
    return _decimate3(src, tris)


g.decimate = decimate


# --- the attacks retuned for v5's claws (the Developer 2026-11-15, on the clips: the swipes "draw the claws so far back
# they clip through its body", the rearing swipe "clipped through its leg and body", the slam's end "doesnt really read
# as a big heavy attack"). v5's claws are ~11 m long from the shoulder, far bigger than the v3 claws these were tuned
# on: the wind-ups swung back less, the strikes across the front kept higher and shorter.
g.SW_RAISE, g.SW_OUT, g.SW_ACROSS, g.SW_TWIST, g.SW_LOW = 1.05, 0.22, -0.55, 0.2, 1.0  # (the Developer 2026-11-15: "can the swipe come across its body a little bit more": -0.25 -> -0.55)
g.HS_RAISE, g.HS_OUT, g.HS_ACROSS, g.HS_LOW = 0.8, 0.22, -0.45, 0.5
_slam3 = g.pose_slam
SLAM_DOWN = float(os.environ.get("V5_SLAM_DOWN", "-0.2"))  # (rad more down at the impact: tuned so the claws' points land on the ground)
SLAM_IN = float(os.environ.get("V5_SLAM_IN", "0.3"))


def pose_slam(P, t):
    """v3's slam with a heavier landing: the claws driven down into the ground, the body dropping hard after them and
    bouncing on the impact (a damped jolt), the head snapped down, held a beat longer before it gathers itself."""
    p = _slam3(P, t)
    hit = g.SLAM_HIT
    if t <= g.SLAM_WIND:
        return p
    down = g.sstep(g.SLAM_WIND, hit, t) ** 1.6
    hold = 1.0 - g.sstep(1.82, g.SLAM_T, t)
    d = down * hold
    u = max(0.0, t - hit)
    jolt = math.exp(-7.0 * u) * math.cos(17.0 * u) if t > hit else 0.0
    p["dy"] += -0.9 * d - 0.45 * jolt * hold
    p["pitch"] += -0.1 * d - 0.05 * jolt * hold
    p["c_pitch"] += -0.12 * d - 0.06 * jolt * hold
    # (the Developer 2026-11-15: "the overhead down to the ground and in a little": the claws driven on down to the
    # ground (v3's ground clamp stops them at it) and swung in toward each other)
    p["arms"] = {sn: (a[0] - SLAM_DOWN * d, a[1] - SLAM_IN * d, a[2], a[3] - 0.35 * d) for sn, a in p["arms"].items()}
    p["stalk"] = [(pk + 0.08 * d + 0.06 * jolt, rk) for pk, rk in p["stalk"]]
    p["maw"] = p.get("maw", 0.0) + 0.25 * max(0.0, jolt)
    return p


# --- the striking edge leading the hook (the Developer 2026-11-15: the claw's top edge, shoulder to tip, "is where they
# would be hitting a TSF ideally"; "try your idea"): the claws rest twisted 40 deg (CLAW_TWIST) and roll a further
# STRIKE_ROLL about their own length as the hook comes across, so that edge leads into the target, then back.
STRIKE_ROLL = math.radians(float(os.environ.get("V5_STRIKE_ROLL", "40")))
_pose3 = g.Poser.pose


def _poser_pose(self, p):
    _pose3(self, p)
    for sn, ang in p.get("claw_roll", {}).items():
        if abs(ang) < 1e-6:
            continue
        nm = "club." + sn
        b = self.arm.data.bones[nm] if hasattr(self, "arm") else self.rig.obj.data.bones[nm]
        W = b.head_local.copy()
        ax = (b.tail_local - b.head_local).normalized()
        from mathutils import Matrix
        R = Matrix.Translation(W) @ Matrix.Rotation(ang, 4, ax) @ Matrix.Translation(-W)
        self.rig.set(nm, self.rig.T.get(nm, Matrix.Identity(4)) @ R)


g.Poser.pose = _poser_pose


def _roll_env(t, wind, strike, end):
    return g.sstep(wind * 0.55, wind + strike * 0.6, t) * (1.0 - g.sstep(wind + strike + 0.05, end, t))


_hswipe3 = g.pose_hswipe


def pose_hswipe(P, t, side):
    """v3's rearing swipe with the other claw lifted clear as it rears (its front legs tuck up under the chest: they
    went into v5's big resting claw)."""
    p = _hswipe3(P, t, side)
    hit = g.HSWIPE_WIND + g.HSWIPE_STRIKE
    rear = g.sstep(0.0, g.HSWIPE_WIND * 0.8, t) * (1 - g.sstep(hit + 0.05, hit + 0.35, t))
    on = "L" if side > 0 else "R"
    a = p["arms"][on]
    p["arms"][on] = (a[0] + 0.55 * rear, a[1] + 0.25 * rear) + tuple(a[2:])
    sn = "R" if side > 0 else "L"
    p["claw_roll"] = {sn: STRIKE_ROLL * side * _roll_env(t, g.HSWIPE_WIND, g.HSWIPE_STRIKE, g.HSWIPE_T)}
    return p


_swipe3 = g.pose_swipe


def pose_swipe(P, t, side, moving=False):
    """v3's swipe with the other claw lifted a little clear while it strikes (held still as the body twists, its own
    front thigh swung into it)."""
    p = _swipe3(P, t, side, moving)
    on = "L" if side > 0 else "R"
    tuck = g.sstep(0.0, g.SWIPE_WIND * 0.6, t) * (1.0 - g.sstep(g.SWIPE_WIND + g.SWIPE_STRIKE + 0.05, g.SWIPE_T, t))
    a = p["arms"][on]
    p["arms"][on] = (a[0] + 0.4 * tuck, a[1] + 0.2 * tuck) + tuple(a[2:])
    sn = "R" if side > 0 else "L"
    p["claw_roll"] = {sn: STRIKE_ROLL * side * _roll_env(t, g.SWIPE_WIND, g.SWIPE_STRIKE, g.SWIPE_T)}
    return p


g.pose_swipe = pose_swipe  # (the cycles' lambdas look it up by name in v3's module)
g.CYCLES[:] = [(c[0], pose_slam) + tuple(c[2:]) if c[0] == "slam" else c for c in g.CYCLES]
g.CYCLES[:] = [(c[0], (lambda P, t, sd=(1.0 if c[0] == "hswipe_r" else -1.0): pose_hswipe(P, t, sd))) + tuple(c[2:]) if c[0] in ("hswipe_r", "hswipe_l") else c for c in g.CYCLES]


# --- the leaps (the Developer 2026-11-17: "give them a moderate jump", from the anime's pounce: off the ground, the body
# tipped up, the legs hanging loose under it, the claws thrown wide; then the blow). The arc is in the clip itself: the
# body and the hooves go up together, the legs straightening to hang as it leaves the ground. The landing (the Developer
# 2026-11-17: "land on his front legs and have all of them dampen the landing, it would look more animal like"): it tips
# nose-down coming in, the front hooves reach down and touch first, the hind ones a beat after, then the body keeps
# coming down on all of them, every leg bending, and springs back up past level and settles (a damped spring).
# (Swarm G_DASH_T / G_DASH_JUMP / G_DASH_AIR, HSWIPE_JUMP / HSWIPE_AIR: keep these in step.)
DASH_T5 = 0.7  # (0.5 until the landing: room for it to land)
LEAP_DASH, DASH_AIR = 8.0, (0.12, 0.52)
LEAP_HS, HS_AIR = 10.0, (0.45, 1.25)
HANG = 1.1  # m the hooves drop below their stance under the hips as the legs straighten in the air
HANG_IN = 0.7  # m they swing in toward the middle
LEAP_PITCH = 0.3  # rad: tipped up, front first, as it goes up
NOSE_DOWN = 0.32  # rad: tipped down coming in to land
REACH = 2.2  # m the front hooves reach down ahead of the body as it comes in
HIND_LATE = 0.07  # s the hind hooves touch after the front
FRONT_EARLY = 0.05  # s the front hooves touch before the body's arc ends
SAG = 1.6  # m the body sinks into its legs at the landing's deepest
SAG_K, SAG_W = 9.0, 17.0  # (the spring: how fast it dies away, how fast it bounces)


def _air(t, air):
    """(0..1 through the time off the ground, the arc's height 0..1, how far the legs hang 0..1, coming in to land 0..1)"""
    if t <= air[0] or t >= air[1]:
        return 0.0, 0.0, 0.0, (1.0 if t >= air[1] else 0.0)
    u = (t - air[0]) / (air[1] - air[0])
    hang = g.sstep(0.0, 0.25, u) * (1.0 - g.sstep(0.7, 1.0, u))
    return u, math.sin(math.pi * u), hang, g.sstep(0.5, 0.92, u)


def _landing(t, air):
    """The landing's spring from the front hooves' touchdown: (body sag 0..1, signed: + down), the nose-down left over 0..1."""
    td = t - (air[1] - FRONT_EARLY)
    if td <= 0.0:
        return 0.0, 1.0
    sag = math.exp(-SAG_K * td) * math.sin(SAG_W * td)
    return sag, 1.0 - g.sstep(0.0, 0.18, td)


def _leap_feet(P, feet, t, air, lift, extra_front=(0.0, 0.0, 0.0), extra_hind=(0.0, 0.0, 0.0)):
    u, arc, hang, come = _air(t, air)
    for key in feet:
        L = P.legs[key]
        if L["front"]:
            # (reaching down and forward to take it: on the ground FRONT_EARLY s before the body's arc ends)
            y = max(0.0, lift - HANG * hang - REACH * come * (1.0 if t < air[1] else 0.0)) + extra_front[1] * hang
            feet[key] = g.foot_at(P, key, -HANG_IN * L["side"] * hang + extra_front[0] * hang, y, extra_front[2] * hang - 0.8 * come)
        else:
            late = 1.4 * (1.0 - g.sstep(air[1], air[1] + HIND_LATE, t)) * g.sstep(0.5, 0.92, u if u > 0.0 else 1.0)  # (the hips high as it noses down)
            y = max(0.0, lift - HANG * hang + late)
            feet[key] = g.foot_at(P, key, -HANG_IN * L["side"] * hang + extra_hind[0] * hang, y, extra_hind[2] * hang)
    return u, arc, hang, come


def pose_dash(P, t):
    """The bound as a leap: the crouch, a spring off all fours, up in an arc LEAP_DASH m with the body tipped up, the
    legs hanging and both claws thrown wide (the anime's pounce), nose down coming in, front hooves first, the landing
    taken in every leg; on into the swipe."""
    crouch = g.sstep(0.0, 0.1, t) * (1 - g.sstep(0.1, 0.16, t))
    u, arc, hang, come = _air(t, DASH_AIR)
    lift = LEAP_DASH * arc
    sag, nd = _landing(t, DASH_AIR)
    feet = g.rest_feet(P)
    _leap_feet(P, feet, t, DASH_AIR, lift, (0.0, 0.6, -1.4), (0.0, 0.0, 1.2))
    tilt = {k: 0.6 * hang for k in feet}
    spread = (g.sstep(0.0, 0.3, u) * (1.0 - g.sstep(0.75, 1.0, u))) if u > 0.0 else 0.0
    arms = {sn: (0.1 + 0.55 * spread - 0.1 * crouch - 0.15 * max(sag, 0.0), 0.95 * spread, 0.0, 0.35 * spread) for sn in ("L", "R")}
    pitch = LEAP_PITCH * arc * (1.0 - come) - NOSE_DOWN * come * nd + 0.08 * crouch - 0.12 * sag
    return {"feet": feet, "hoof_tilt": tilt, "arms": arms, "dy": lift - 0.8 * crouch - SAG * sag, "dz": 0.4 * crouch - 0.6 * hang,
            "pitch": pitch, "c_pitch": 0.1 * arc - 0.08 * sag, "maw": 0.2 + 0.6 * spread,
            "stalk": [(-0.25 * arc + 0.06 * crouch + 0.15 * sag, 0.0) for k in range(3)], "b_pitch": -0.1 * arc, "bulbjaw": 0.5 * spread, "ovi": (0.25 * arc, 0.0)}


_hswipe5 = pose_hswipe


def pose_hswipe_leap(P, t, side):
    """The rearing swipe with a spring off its hind legs late in the tell: up LEAP_HS m as the claw hooks across (the hind
    legs hanging, the other claw thrown out wide), nose down coming in, front hooves first, every leg taking the landing."""
    p = _hswipe5(P, t, side)
    u, arc, hang, come = _air(t, HS_AIR)
    lift = LEAP_HS * arc
    sag, nd = _landing(t, HS_AIR)
    if arc > 0.0 or t >= HS_AIR[1] - FRONT_EARLY:
        _leap_feet(P, p["feet"], t, HS_AIR, lift, (0.0, 2.5, -1.0), (0.0, 0.0, 0.8))  # (the front tucked up under the chest, as reared)
    if arc > 0.0:
        on = "L" if side > 0 else "R"
        a = p["arms"][on]
        w = g.sstep(0.0, 0.3, u) * (1.0 - g.sstep(0.75, 1.0, u))
        p["arms"][on] = (a[0] + 0.45 * w, a[1] + 0.9 * w) + tuple(a[2:])  # (the other claw thrown out wide)
    p["dy"] = p.get("dy", 0.0) + lift - SAG * sag
    p["pitch"] = p.get("pitch", 0.0) - NOSE_DOWN * come * nd - 0.12 * sag
    return p


g.pose_dash = pose_dash
g.CYCLES[:] = [("dash", pose_dash, 22, c[3], c[4], DASH_T5) if c[0] == "dash" else c for c in g.CYCLES]
g.CYCLES[:] = [(c[0], (lambda P, t, sd=(1.0 if c[0] == "hswipe_r" else -1.0): pose_hswipe_leap(P, t, sd))) + tuple(c[2:]) if c[0] in ("hswipe_r", "hswipe_l") else c for c in g.CYCLES]


# --- the pounce (the Developer 2026-11-20: "reworking its charge attack so its longer, but it kind of combines the charge and
# jump so it does a little pounce on you. You have maybe a second as it wrestles you before you get pinned"). Two cycles:
# "pounce" (POUNCE_T: a long, quivering crouch, the tell; a spring and a long low bound, ending in the air with its front legs
# and both claws reaching forward to grab - the game then plays "wrestle" on a catch, or the dash's landing on a miss) and
# "wrestle" (a WRESTLE_T loop: reared up on its hind legs against the machine, front legs up on it, both claws wrapped round
# its hull, heaving it side to side, the maws working). The bound's arc is in the clip, like the dash's.
# (Swarm G_POUNCE_TELL / G_POUNCE_T / G_POUNCE_AIR / G_WRESTLE_T: keep these in step.)
POUNCE_T = 1.6
POUNCE_TELL = 0.6
POUNCE_AIR = (0.6, 1.6)
POUNCE_LIFT = 10.0  # m at the top of the bound; it comes down onto the machine's chest, ~5 m up, at the end
WRESTLE_T = 1.0
GRAB = (0.55, -0.35, 0.0, -0.55)  # (both claws round the hull: raised, swung in across, curled)


def _rear_off(P, rear):
    """The body's offset reared rear 0..1 about its hind hips (v3's pose_hswipe, HS_REAR)."""
    pr, cpr, dyr, dzr = g.HS_REAR
    hip = sum((P.legs[k]["H"] for k in P.legs if not P.legs[k]["front"]), Vector()) / 2.0
    pv = g.VL(g.PIV_BODY) - hip
    off = g.euler3(pr * rear, 0.0, 0.0) @ pv - pv
    return pr * rear, cpr * rear, off.z - dyr * rear, off.y + dzr * rear


def pose_pounce(P, t):
    c = g.sstep(0.0, 0.45, t) * (1.0 - g.sstep(POUNCE_TELL, POUNCE_TELL + 0.08, t))  # (the crouch, held quivering)
    q = 0.035 * math.sin(t * math.tau * 10.0) * g.sstep(0.3, POUNCE_TELL, t) * (1.0 - g.sstep(POUNCE_TELL, POUNCE_TELL + 0.05, t))
    u = min(1.0, max(0.0, (t - POUNCE_AIR[0]) / (POUNCE_AIR[1] - POUNCE_AIR[0])))
    off = 1.0 if t > POUNCE_AIR[0] else 0.0
    lift = POUNCE_LIFT * math.sin(math.pi * 0.82 * u) * off
    hang = g.sstep(0.0, 0.2, u) * off
    reach = g.sstep(0.55, 1.0, u) * off  # (front legs and claws coming forward to grab)
    spread = g.sstep(0.0, 0.25, u) * (1.0 - reach) * off
    feet = g.rest_feet(P)
    for key in feet:
        L = P.legs[key]
        if L["front"]:
            feet[key] = g.foot_at(P, key, (0.4 * c - 0.5 * hang) * L["side"], max(0.0, lift - 1.0 * hang + 3.0 * reach), 0.5 * c - 1.2 * hang - 2.0 * reach)
        else:
            feet[key] = g.foot_at(P, key, (0.5 * c - 0.4 * hang) * L["side"], max(0.0, lift - 1.3 * hang), -1.0 * c + 1.6 * hang)
    tilt = {k: 0.6 * hang for k in feet}
    arms = {}
    for sn in ("L", "R"):
        drawn = (0.45 * c + q, 0.55 * c, 0.0, 0.35 * c)
        wide = (0.65, 0.95, 0.0, 0.35)
        a = tuple(drawn[i] * (1.0 - off) + (wide[i] * spread + GRAB[i] * reach + 0.2 * (1.0 - spread - reach) * (i == 0)) * off for i in range(4))
        arms[sn] = a
    pr, cpr, rdy, rdz = _rear_off(P, 0.45 * reach)
    pitch = -0.12 * c + 0.3 * math.sin(math.pi * u) * off * (1.0 - reach) + pr
    return {"feet": feet, "hoof_tilt": tilt, "arms": arms, "dy": lift - 1.6 * c + q * 4.0 + rdy, "dz": 0.6 * c - 0.5 * hang + rdz,
            "pitch": pitch, "c_pitch": -0.1 * c + 0.1 * u * off + cpr, "maw": 0.2 + 0.3 * c + 0.5 * off,
            "stalk": [(0.1 * c - 0.25 * math.sin(math.pi * u) * off, 0.0) for k in range(3)], "b_pitch": -0.1 * off,
            "bulbjaw": 0.2 + 0.4 * off, "ovi": (0.25 * off, 0.0)}


def pose_wrestle(P, u):
    w = math.tau * u
    heave = math.sin(w)  # (side to side, once a cycle)
    pull = abs(math.sin(2.0 * w))  # (hauling on it twice a cycle)
    pr, cpr, rdy, rdz = _rear_off(P, 0.85)
    feet = g.rest_feet(P)
    for key in feet:
        L = P.legs[key]
        if L["front"]:
            feet[key] = g.foot_at(P, key, 0.3 * L["side"] + 0.2 * heave, 5.0 + 0.3 * pull, -2.4 + 0.2 * pull)  # (up on the hull)
        else:
            feet[key] = g.foot_at(P, key, 0.7 * L["side"] + 0.25 * heave * (1 if L["side"] > 0 else 0.5), 0.6 * max(0.0, math.sin(w * 2.0 + L["side"])), -1.4 + 0.3 * pull)  # (scrabbling, braced)
    arms = {}
    for sn, sg in (("L", -1), ("R", 1)):
        arms[sn] = (GRAB[0] + 0.08 * pull + 0.05 * heave * sg, GRAB[1] - 0.1 * pull, 0.0, GRAB[3] - 0.15 * pull)
    return {"feet": feet, "arms": arms, "pitch": pr - 0.05 * pull, "c_pitch": cpr + 0.06 * pull, "dy": rdy - 0.3 * pull, "dz": rdz + 0.4 * pull,
            "roll": 0.1 * heave, "yaw": 0.08 * heave, "c_yaw": 0.15 * heave, "c_roll": -0.06 * heave,
            "maw": 0.45 + 0.35 * (0.5 + 0.5 * math.sin(3.0 * w)),
            "stalk": [(-0.08 + 0.04 * pull, 0.1 * heave * (1 + 0.4 * k)) for k in range(3)], "b_roll": 0.12 * heave,
            "bulbjaw": 0.3 + 0.3 * max(0.0, math.sin(5.0 * w)), "breathe": 0.03 * pull, "ovi": (0.1, 0.1 * heave)}


g.CYCLES.append(("pounce", pose_pounce, 49, 30, False, POUNCE_T))
g.CYCLES.append(("wrestle", pose_wrestle, 30, 30, True, WRESTLE_T))


# --- the deaths (the Developer 2026-11-16: "a variety of different death animations for the new model, ranging from just
# slumping over dead, the head maybe lolling different directions, then maybe a slight lean to one side etc, they all look a
# bit samey dying right now"). v3's crash-and-thrash stays ("death"); four more, each ending in its own pose. The game plays
# the one its corpse was built from (BetaMeshes.G_DEATHS: corpse variant -> death), so the corpse lies as it fell.
def _death_var(P, t, q):
    """One death from its parameters q (see DEATHS): the legs give (front / back, the lean side first), the body drops
    `drop` m with a small bounce on the ground, rolls / pitches / turns into its final lie, the claws fall to theirs, the
    head and stalk loll over into theirs with a damped sway; a short twitch if `thr`."""
    jerk = g.bump(min(1.0, t / 0.5), 0.3, 0.3) * q.get("jerk", 1.0)
    lean = q.get("lean_side", 0)  # (-1 / +1: those legs give first; 0 both together)
    lag = q.get("lag", 0.3)
    feet, tilt, ks = {}, {}, []
    for key, L in P.legs.items():
        s = L["side"]
        t0, t1 = (q["f"] if L["front"] else q["b"])
        if lean and s != lean:
            t0, t1 = t0 + lag, t1 + lag
        k = g.sstep(t0, t1, t)
        ks.append(k)
        sp = q.get("spread", 1.6) * (1.4 if lean and s == lean else 1.0)
        fwd = q.get("slide_f", 0.6) if L["front"] else q.get("slide_b", -0.4)
        feet[key] = g.foot_at(P, key, s * sp * k, 0.0, fwd * k)
        tilt[key] = -0.8 * k * (1 if L["front"] else -1)
    down = sum(ks) / len(ks)
    land = g.sstep(q["land"] - 0.25, q["land"], t)
    bounce = g.bump(min(1.0, max(0.0, (t - q["land"]) / 0.5)), 0.25, 0.25) if t > q["land"] else 0.0
    st = g.sstep(q["s"][0], q["s"][1], t)  # (into the final lie)
    hd = g.sstep(q["h"][0], q["h"][1], t)  # (the head lolling over)
    dec = math.exp(-3.0 * max(0.0, t - q["h"][1]))
    sway = 0.12 * math.sin((t - q["h"][0]) * 7.0) * dec * hd
    tt = t * math.tau
    thr = q.get("thr", 0.0) * g.sstep(q["land"], q["land"] + 0.15, t) * (1.0 - g.sstep(q["land"] + 0.5, q["land"] + 1.0, t))
    arms = {}
    for sn in ("L", "R"):
        fa = q["arms"][sn]
        ka = g.sstep(q["a"][0], q["a"][1], t)
        w = 0.06 * math.sin(tt * 2.3 + (1 if sn == "L" else 2)) * thr
        arms[sn] = (0.2 * jerk + fa[0] * ka + w, fa[1] * ka, fa[2] * ka, fa[3] * ka)
    stk = []
    for k in range(3):
        ek = 1.0 + 0.25 * k
        stk.append((q["st"][0] * hd * ek + 0.1 * jerk + sway * 0.6 + 0.08 * math.sin(tt * 2.6 - k) * thr,
                    q["st"][1] * hd * ek + sway + 0.1 * math.sin(tt * 2.1 - k) * thr))
    return {"feet": feet, "hoof_tilt": tilt, "arms": arms,
            "dy": 0.3 * jerk - q["drop"] * (0.75 * down + 0.25 * land) + 0.35 * bounce,
            "dz": q.get("dz", 0.3) * down,
            "pitch": 0.06 * jerk + q["pitch"] * st, "roll": q["roll"] * st, "yaw": q.get("yaw", 0.0) * st,
            "c_pitch": 0.12 * jerk + q.get("c_pitch", 0.0) * st,
            "maw": 0.2 + 0.4 * jerk + q.get("maw", 0.3) * hd + 0.25 * thr * max(0.0, math.sin(tt * 3.3)),
            "stalk": stk, "b_pitch": q["bulb"][0] * hd, "b_roll": q["bulb"][1] * hd,
            "bulbjaw": q.get("bulbjaw", 0.3) * hd,
            "ovi": (0.8 * down, q["roll"] * 2.0 * st), "breathe": -0.02 * st}


DEATHS = {
    # just drops dead where it stands: the legs fold under all at once, straight down onto its belly, the claws
    # flop onto the ground ahead, the head sinks forward and down to rest on the ground. No thrash. (Stalk pitch -: forward / down.)
    "death_slump": {"jerk": 0.4, "f": (0.1, 0.65), "b": (0.15, 0.7), "spread": 1.3, "slide_f": 0.4, "slide_b": -0.3,
                    "drop": 4.2, "land": 0.75, "s": (0.2, 0.9), "h": (0.35, 1.3), "a": (0.1, 0.8),
                    "pitch": -0.05, "roll": 0.0, "c_pitch": -0.1,
                    "arms": {"L": (-0.25, 0.05, 0.0, -0.2), "R": (-0.25, 0.05, 0.0, -0.2)},
                    "st": (-0.18, 0.18), "bulb": (-0.35, 0.15), "maw": 0.35},
    # the legs on its right give first, it leans and topples over onto that side; the head lolls down to the right
    "death_lean": {"jerk": 0.8, "lean_side": 1, "lag": 0.35, "f": (0.15, 0.8), "b": (0.2, 0.9), "spread": 1.5,
                   "slide_f": 0.5, "slide_b": -0.3, "drop": 3.6, "land": 1.0, "s": (0.3, 1.3), "h": (0.5, 1.6),
                   "a": (0.2, 1.1), "pitch": 0.04, "roll": 0.45, "yaw": 0.08, "c_pitch": -0.06,
                   "arms": {"L": (0.15, 0.25, 0.0, -0.2), "R": (-0.3, -0.1, 0.0, -0.3)},
                   "st": (-0.05, 0.72), "bulb": (-0.15, 0.5), "maw": 0.3, "thr": 0.3},
    # the front legs buckle first and it nose-dives, the rear sinking after; the head flops over to its left
    "death_fwd": {"jerk": 1.0, "f": (0.1, 0.55), "b": (0.45, 1.1), "spread": 1.4, "slide_f": 0.9, "slide_b": -0.6,
                  "drop": 3.9, "land": 0.7, "s": (0.1, 1.1), "h": (0.3, 1.2), "a": (0.1, 0.7),
                  "pitch": -0.22, "roll": -0.06, "c_pitch": -0.12,
                  "arms": {"L": (-0.3, 0.2, 0.0, -0.1), "R": (-0.3, 0.15, 0.0, -0.1)},
                  "st": (-0.12, -0.62), "bulb": (-0.2, -0.45), "maw": 0.5, "thr": 0.5},
    # it reels back, the rear legs giving first so it sits back on its haunches, then sags down leaning a little to its
    # left; the head lolls back over its body, a little to the left
    "death_loll": {"jerk": 1.2, "lean_side": -1, "lag": 0.2, "f": (0.5, 1.2), "b": (0.15, 0.7), "spread": 1.2,
                   "slide_f": 0.3, "slide_b": -0.8, "dz": -0.6, "drop": 3.7, "land": 1.25, "s": (0.1, 1.5),
                   "h": (0.25, 1.4), "a": (0.3, 1.3), "pitch": 0.12, "roll": -0.14, "yaw": -0.06, "c_pitch": 0.1,
                   "arms": {"L": (-0.2, 0.3, 0.0, -0.25), "R": (-0.1, 0.1, 0.0, -0.2)},
                   "st": (0.45, -0.3), "bulb": (0.35, -0.25), "maw": 0.45},
}
for _dn, _dq in DEATHS.items():
    g.CYCLES.append((_dn, (lambda P, t, q=_dq: _death_var(P, t, q)), 51, 20, False, g.DEATH_T))


g.split_colours = split_colours
g.unwrap_split = unwrap_split
g.bake_texture = bake_texture


def set_claw_spine(tip):
    V5["CLAW"] = {1: _spine(1, tip=tip), -1: _spine(-1, tip=tip)}
    g.CLAW = V5["CLAW"]
    v4.CLAW = V5["CLAW"]


def lower_rest():
    """After the build (raised claws: decimated, unwrapped, textured, rigged), from the raised copy every time: each claw
    turned down to rest by moving its vertices - the claw and its root ring (every vertex with any claw weight) whole,
    the shoulder's skin round the root eased over ROOT_EASE_R (none of the legs') - then the claw bone laid along it and
    the cycles re-authored on that rest. (The Developer 2026-11-15: turned by the bone, the root ring - half claw, half
    arm in its weights - went half way and pulled out into a spike.) UVs untouched. Saved, the normals welded."""
    import numpy as np
    raised = g.BLEND.replace(".blend", "_raised.blend")
    if not os.path.exists(raised):  # (straight after a build: keep it as the raised copy)
        bpy.ops.wm.open_mainfile(filepath=g.BLEND)
        bpy.ops.wm.save_as_mainfile(filepath=raised, copy=True)
    bpy.ops.wm.open_mainfile(filepath=raised)
    arm, ob = g.find()
    FREED = bool(arm.get("claws_freed"))
    for act in list(bpy.data.actions):
        if act.name.startswith("G_"):
            bpy.data.actions.remove(act)
    arm.animation_data_clear()
    for pb in arm.pose.bones:
        pb.matrix_basis.identity()
    me = ob.data
    n = len(me.vertices)
    co = np.empty(n * 3, np.float32)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    names = {vg.index: vg.name for vg in ob.vertex_groups}
    club = {"R": np.zeros(n, np.float32), "L": np.zeros(n, np.float32)}
    leg = np.zeros(n, bool)
    for v in me.vertices:
        for e in v.groups:
            nm = names[e.group]
            if nm.startswith("club."):
                club[nm[-1]][v.index] += e.weight
            elif nm.startswith(("thigh.", "shin.", "hoof.")) and e.weight > 0.05:
                leg[v.index] = True
    ga = me.attributes["grp"]
    gv = np.array([d.value for d in ga.data])
    onclaw = {"R": np.zeros(n, bool), "L": np.zeros(n, bool)}
    for p in me.polygons:
        vs = list(p.vertices)
        for sn, gcl in (("R", g.GV_CLUB_R), ("L", g.GV_CLUB_L)):
            if (gv[vs] == gcl).sum() * 2 > len(vs):
                onclaw[sn][vs] = True
    tips = {}
    for s, sn in ((1, "R"), (-1, "L")):
        r = np.array(G(*_mirror(CLAW_ROOT, s)), np.float32)
        q = (G(*_mirror(CLAW_TIP_HIGH, s)) - Vector(r)).rotation_difference(G(*CLAW_TIP_REST_S[s]) - Vector(r))
        # (then a twist about its own length - the Developer 2026-11-15: "the claw needs to rotate counter clockwise by
        # maybe 30 or 40 degrees": anticlockwise seen from the shoulder down to the tip, the -x claw mirrored)
        from mathutils import Quaternion
        lng = (G(*CLAW_TIP_REST_S[s]) - Vector(r)).normalized()
        q = Quaternion(lng, math.radians(CLAW_TWIST) * s) @ q
        ax, ang = q.to_axis_angle()
        a = np.array(ax, np.float32)
        d = np.linalg.norm(co - r, axis=1)
        e = np.clip((ROOT_EASE_R[0] - d) / (ROOT_EASE_R[0] - ROOT_EASE_R[1]), 0, 1)
        e = e * e * (3 - 2 * e)
        # (whole: every vertex of a claw face - the claw's own island; its seam copies on the shoulder, which share its
        # weights, follow by distance with the shoulder skin, fully inside ROOT_EASE_R[1] so the seam stays closed)
        k = np.where(onclaw[sn], 1.0, np.where(leg | (np.sign(co[:, 0]) != s), 0.0, e))
        idx = np.nonzero(k > 0)[0]
        th = (ang * k[idx])[:, None]
        v = co[idx] - r
        v = v * np.cos(th) + np.cross(a, v) * np.sin(th) + a * (v @ a)[:, None] * (1 - np.cos(th))
        co[idx] = v + r
        # (then shifted forward and out with the same weighting: lowered about its root, the claw's base below the joint
        # swung back into its front hip - the Developer 2026-11-15, the claws clipping the legs)
        sh = np.array(G(REST_SHIFT[0] * s, 0.0, -REST_SHIFT[1]), np.float32)
        co[idx] += sh * k[idx, None]
        r = r + sh
        tips[sn] = (Vector(r), q)
        print("REST claw.%s: %d turned whole, %d eased" % (sn, int(onclaw[sn].sum()), int(((k > 0) & (k < 1)).sum())))
    me.vertices.foreach_set("co", co.ravel())
    me.update()
    # the claw bones laid along the lowered claws
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for sn, (r, q) in tips.items():
        eb = arm.data.edit_bones["club." + sn]
        r0 = Vector(eb.head)
        eb.tail = r + q @ (eb.tail - r0)
        eb.head = r
    bpy.ops.object.mode_set(mode="OBJECT")
    for s, sn in ((1, "R"), (-1, "L")):
        arm["claw_tip_" + sn] = list(CLAW_TIP_REST_S[s])
    set_claw_spine(CLAW_TIP_REST_S)
    vn = [c for nv in me.vertex_normals for c in nv.vector]
    w = vatlib.weld_normals(ob, vn)
    me.normals_split_custom_set_from_vertices([tuple(w[i * 3:i * 3 + 3]) for i in range(n)])
    g.author_actions(arm)
    bpy.ops.wm.save_as_mainfile(filepath=g.BLEND)
    print("REST saved", g.BLEND)


def free_claws(ob):
    """(the Developer 2026-11-15: "I can see the purple spike jutting out" - the claw's root ring, fused to the shoulder,
    poked out of it when the claw turned down) Each claw cut free of the shoulder along its root (a face is the claw's
    when most of its corners are claw), so the two share no faces: the claw's side rides only its claw bone, the
    shoulder's loses any claw weight; then both openings capped in the skin round them (cap_holes + blend_caps, as v4's
    free_arms). Returns the edges cut."""
    import bmesh
    me = ob.data
    sides = {g.GV_CLUB_L: "L", g.GV_CLUB_R: "R"}
    bm = bmesh.new()
    bm.from_mesh(me)
    gl = bm.verts.layers.int["grp"]
    fl = bm.faces.layers.int.new("fside")
    bm.faces.ensure_lookup_table()

    def side(f):
        c = {"L": 0, "R": 0}
        for v in f.verts:
            sd = sides.get(v[gl])
            if sd:
                c[sd] += 1
        for sd in ("L", "R"):
            if c[sd] * 2 > len(f.verts):
                return sd
        return ""
    fs = {f.index: side(f) for f in bm.faces}
    cut = [e for e in bm.edges if len(e.link_faces) == 2 and fs[e.link_faces[0].index] != fs[e.link_faces[1].index]]
    for f in bm.faces:
        f[fl] = {"": 0, "L": 1, "R": 2}[fs[f.index]]
    bmesh.ops.split_edges(bm, edges=cut)
    bm.verts.ensure_lookup_table()
    vside = {}
    for v in bm.verts:
        ss = {f[fl] for f in v.link_faces}
        vside[v.index] = ss.pop() if len(ss) == 1 else 0
    bm.faces.layers.int.remove(fl)
    bm.to_mesh(me)
    bm.free()
    me.update()
    names = {vg.index: vg.name for vg in ob.vertex_groups}
    vgs = {vg.name: vg for vg in ob.vertex_groups}
    ga = me.attributes["grp"]
    for v in me.vertices:
        sd = vside.get(v.index, 0)
        ws = {names[e.group]: e.weight for e in v.groups if e.weight > 0.0}
        if sd:
            x = "L" if sd == 1 else "R"
            keep = {"club." + x: 1.0}
            ga.data[v.index].value = g.GV_CLUB_L if x == "L" else g.GV_CLUB_R
        else:
            keep = {b: w for b, w in ws.items() if not b.startswith("club.")} or {"chest": 1.0}
            if ga.data[v.index].value in sides:
                ga.data[v.index].value = g.GV_BODY
        if keep != ws:
            t = sum(keep.values())
            for e in list(v.groups):
                vgs[names[e.group]].remove([v.index])
            for b, w in keep.items():
                vgs[b].add([v.index], w / t, "REPLACE")
    away = Vector((1000.0, 0.0, 0.0))
    for v in me.vertices:
        if ga.data[v.index].value in sides:
            v.co += away
    me.update()
    g.cap_holes(ob)
    me = ob.data
    ga = me.attributes["grp"]
    for v in me.vertices:
        if ga.data[v.index].value in sides:
            v.co -= away
    me.update()
    if "capflag" in me.attributes:
        g.blend_caps(ob)
    bm = bmesh.new()
    bm.from_mesh(me)
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bm.to_mesh(me)
    bm.free()
    print("FREECLAWS: %d edges cut, %d loose verts dropped" % (len(cut), len(loose)))
    return len(cut)


def render_lowered(out):
    os.makedirs(out, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    ob = load_source()
    cam = vatlib.setup_render((1000, 1000), bg=(0.86, 0.86, 0.86))
    t = Vector((0, 0, 6.5))
    for nm, e in {"front": (0, -46, 9), "side": (46, 0, 8), "three_quarter": (-32, -32, 13), "rear": (0, 46, 10)}.items():
        vatlib.look_at(cam, Vector(e), t, 40)
        vatlib.render_still(os.path.join(out, "lowered_%s.png" % nm))


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    cmd = argv[0] if argv else "lowered"
    if cmd == "lowered":
        render_lowered(argv[1] if len(argv) > 1 else os.path.join(ROOT, "shots", "v5_lowered"))
    elif cmd == "weld":
        # (the seam copies' normals averaged into the .blend's own custom normals: the viewport shades it as the game)
        for f in (g.BLEND, g.BLEND.replace(".blend", "_raised.blend")):
            bpy.ops.wm.open_mainfile(filepath=f)
            arm, ob = g.find()
            me = ob.data
            vn = [c for nv in me.vertex_normals for c in nv.vector]
            w = vatlib.weld_normals(ob, vn)
            me.normals_split_custom_set_from_vertices([tuple(w[i * 3:i * 3 + 3]) for i in range(len(me.vertices))])
            bpy.ops.wm.save_as_mainfile(filepath=f)
            print("WELD", f)
    elif cmd == "freeclaws":
        bpy.ops.wm.open_mainfile(filepath=g.BLEND)
        arm, ob = g.find()
        free_claws(ob)
        arm["claws_freed"] = 1
        bpy.ops.wm.save_as_mainfile(filepath=g.BLEND)
    elif cmd == "rest":
        lower_rest()
    elif cmd == "actions":
        # (re-key every cycle on the lowered rig without redoing `rest`: a quick try of the cycles)
        bpy.ops.wm.open_mainfile(filepath=g.BLEND)
        arm, ob = g.find()
        set_claw_spine(CLAW_TIP_REST_S)
        g.author_actions(arm)
        bpy.ops.wm.save_as_mainfile(filepath=os.environ.get("V5_ACTIONS_OUT", g.BLEND))
    elif cmd == "probe":
        import v4_probe
        v4_probe.run(argv[1] if len(argv) > 1 else os.path.join(ROOT, "shots", "v5_probe"))
    else:
        if cmd != "build":
            set_claw_spine(CLAW_TIP_REST_S)  # (after `rest`: the claws hang)
        sys.argv = [sys.argv[0], "--"] + argv
        g.main()


if __name__ == "__main__":
    main()
