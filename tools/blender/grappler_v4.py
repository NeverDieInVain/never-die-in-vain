"""The Grappler-class BETA v4 (the Developer 2026-11-14): their new Meshy body ("Horned Mawfiend",
models-inbox/grappler/mawfiend: claws clean of the legs) with its banana claws cut off, its black cables kept as the claws'
joints, the v3 long blade (the original Meshy +x pincer, option B) on each cable end, the pale rods off the legs cut
(tools/blender/grappler_v4_claws.py, grappler_v4_rods.py, grappler_v4_rods_front.py -> grappler_new_claws.blend). Built by
v3's pipeline (tools/blender/grappler_v3.py: decimate, bake, rig, cycles, VAT) with this body's own joints, measured here.

  blender -b --python tools/blender/grappler_v4.py -- probe <dir>          (the joints measured, a marker render)
  blender -b --python tools/blender/grappler_v4.py -- build [--tris N] [--bake <pack>]
  blender -b --python tools/blender/grappler_v4.py -- render <dir> [views/cycles]
  blender -b --python tools/blender/grappler_v4.py -- bake <pack>

The source is the three objects in the .blend (body, claw_R, claw_L: already in the game frame, 16.7 m) joined into one,
their two Meshy textures side by side in one image (grappler_v4_src_tex.png: the body's left, the claws' right) so v3's
single-texture bake reads both. The .blend lands in docs/art/beta/blender/grappler_v4.blend.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
_argv = sys.argv
sys.argv = [sys.argv[0]]
import grappler_v3 as g  # noqa: E402
import vatlib  # noqa: E402
sys.argv = _argv

ROOT = g.ROOT
SRC_BLEND = os.path.join(ROOT, "models-inbox", "grappler", "mawfiend", "grappler_new_claws.blend")
SRC_TEX = os.path.join(ROOT, "models-inbox", "grappler", "mawfiend", "grappler_v4_src_tex.png")
g.SRC_TEX = SRC_TEX
g.BLEND = os.path.join(ROOT, "docs", "art", "beta", "blender", "grappler_v4.blend")
g.TEX_PNG = os.path.join(ROOT, "docs", "art", "beta", "blender", "grappler_v4_albedo.png")


def load_source():
    """The body and both claws appended, joined (the claws' uvs onto the right half of the atlas, the body's the left)."""
    before = set(bpy.context.scene.objects)
    with bpy.data.libraries.load(SRC_BLEND) as (src, dst):
        dst.objects = [n for n in src.objects if n in ("body_new", "claw_R", "claw_L")]
    obs = []
    for o in dst.objects:
        bpy.context.scene.collection.objects.link(o)
        o.data = o.data.copy()
        obs.append(o)
    for o in obs:
        right = o.name.startswith("claw")
        uv = o.data.uv_layers.active
        uv.name = "UVMap"
        for d in uv.data:
            d.uv = Vector((d.uv.x % 1.0 * 0.5 + (0.5 if right else 0.0), d.uv.y % 1.0))
    bpy.ops.object.select_all(action='DESELECT')
    body = [o for o in obs if o.name == "body_new"][0]
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    ob.name = "MeshySrc"
    mat = bpy.data.materials.new("v4_src")
    mat.use_nodes = True
    nt = mat.node_tree
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(SRC_TEX, check_existing=True)
    uvn = nt.nodes.new("ShaderNodeUVMap")
    uvn.uv_map = "UVMap"
    nt.links.new(uvn.outputs["UV"], tex.inputs["Vector"])
    nt.links.new(tex.outputs["Color"], nt.nodes["Principled BSDF"].inputs["Base Color"])
    ob.data.materials.clear()
    ob.data.materials.append(mat)
    for p in ob.data.polygons:
        p.material_index = 0
    return ob


g.load_source = load_source



# --- v4's joints (Godot metres, front -z), measured off the source (probe: tools/blender/v4_probe.py) -------------------
def _cl(t, k=1.12):
    """v3's +x blade spine point as grappler_v4_claws.py placed it: 12 % longer from the old wrist, on the cable end."""
    ow = (6.2, 6.4, -1.4)
    return tuple(WRIST_R[i] + (t[i] - ow[i]) * k for i in range(3))


WRIST_R = (5.11, 6.91, -2.84)
WRIST_L = (-5.14, 7.17, -4.84)
_D = (WRIST_L[0] + WRIST_R[0], WRIST_L[1] - WRIST_R[1], WRIST_L[2] - WRIST_R[2])  # (the -x claw: the +x mirrored, then this)
_CR = [_cl(t) for t in g.CLAW[1]]
V4 = {
    "PIV_BODY": (-1.0, 7.0, 4.0),
    "PIV_CHEST": (0.0, 7.2, -1.5),
    "MAW_HINGE": (0.0, 7.0, -4.2),
    "STALK": [(-1.3, 9.6, 2.0), (-2.2, 10.9, 3.3), (-1.3, 12.1, 1.5), (-1.0, 13.1, -0.05)],
    "BULB_C": (-0.94, 14.63, 0.71),
    "MOUTH": (-0.65, 13.59, -0.37),
    "BULB_JAW": (-0.65, 13.7, 0.25),
    "OVI": [(0.5, 4.3, -1.2), (0.46, 3.38, -2.27), (0.04, 2.76, -4.6), (-0.38, 2.14, -6.96)],
    "SHOULDER": (0.7, 6.75, -4.1),
    "SHOULDERS": {1: (0.78, 7.09, -4.39), -1: (-0.57, 6.41, -3.76)},  # (the cables' roots on the chest)
    "WRIST": {1: WRIST_R, -1: WRIST_L},  # (the cables' ends: the claws' joints)
    "CLAW": {1: _CR, -1: [(-t[0] + _D[0], t[1] + _D[1], t[2] + _D[2]) for t in _CR]},
    "CLAW_REACH": 3.3 * 1.12,
    "HOOF_H": 1.6,
    "YAW": 0.0,
    "MIRROR_X": 0.0,
    "BODY_TAIL": (-1.0, 7.0, 0.0),
    "CHEST_TAIL": (0.0, 7.4, -4.4),
    "MAW_TAIL": (0.0, 5.8, -5.6),
    "BULB_TAIL": (-0.9, 16.4, 0.7),
    "JAW_TAIL": (-0.65, 13.2, -0.6),
    "TRIS": 15000,
}
# The legs, each its own (Meshy set them ~20 deg off square: never mirrored): hip, knee hint (set out from the leg's line
# for slack), foot (the hoof's bottom middle), Godot. FL/BL at -x (as v3's "L").
LEGS4 = {
    ("F", -1): {"H": (-4.9, 6.9, 1.4), "K": (-6.76, 3.9, -1.21), "F": (-7.2, 0.06, -1.38)},
    ("F", 1): {"H": (3.96, 6.8, 2.7), "K": (6.0, 3.8, 3.28), "F": (7.06, 0.06, 2.62)},
    ("B", -1): {"H": (-6.1, 7.2, 5.2), "K": (-8.75, 3.9, 5.37), "F": (-9.73, 0.07, 6.25)},
    ("B", 1): {"H": (1.0, 7.4, 8.3), "K": (2.02, 3.9, 11.19), "F": (1.03, 0.0, 11.89)},
}
_CENTRE = (-2.2, 0.0, 4.85)
for k, v in V4.items():
    setattr(g, k, v)
globals().update({k: getattr(g, k) for k in dir(g) if not k.startswith("__")})
globals().update(V4)


def leg_joints(key, s):
    L = LEGS4[(key, s)]
    H, K0, F = V(L["H"]), V(L["K"]), V(L["F"])
    axis = (K0 - F).normalized()
    A = F + axis * HOOF_H
    la = (K0 - H).length
    lb = (A - K0).length
    out = V((L["K"][0] - _CENTRE[0], 0.4, L["K"][2] - _CENTRE[2]))
    pole = out.normalized()
    K = two_bone_ik(H, A, la, lb, pole)
    return H, K, A, F, la, lb, pole


def allowed_dark(p):
    return True  # (v4: every black is a real part - the hooves, spikes, cables, claws - none of v3's flecks)


def in_tendrils(p):
    return False  # (v4's cables are the claws' arms: kept)


def pair_claws(ob, keep=None, length=None):
    print("CLAWS v4: matched already (grappler_v4_claws.py)")


def skin_caps(ob):
    return g.blend_caps(ob)  # (the caps in the skin round them, not v3's grey)


def classify(me, col):
    """Per vertex: (part, surf, grp, rigid bone or None, weight hints). Where it is and its colour."""
    n = len(me.vertices)
    part = [0.0] * n
    surf = [float(SURF_HUMAN)] * n
    grp = [GV_BODY] * n
    rigid = [None] * n
    claw = {s: [V(p) for p in CLAW[s]] for s in (-1, 1)}
    legs = {}
    for s, sn in ((-1, "L"), (1, "R")):
        for key in ("F", "B"):
            legs[key + sn] = (s, key) + leg_joints(key, s)
    stalk = [V(p) for p in STALK] + [V(BULB_C)]
    ovi = [V(p) for p in OVI]
    for i, v in enumerate(me.vertices):
        p = v.co
        gx, gy, gz = p.x, p.z, p.y
        c = col[i]
        dark = is_dark(c)
        if is_yellow(c):
            surf[i] = float(SURF_TOOTH)
        elif is_red(c):
            surf[i] = float(SURF_GUM)
        elif dark:
            surf[i] = float(SURF_CHITIN)
        # the pincers: the black within reach of a spine, off the ground, below the shoulder cones
        dl, dr = _poly_dist(p, claw[-1]), _poly_dist(p, claw[1])
        s = -1 if dl < dr else 1
        feet_far = min((p - lj[5]).length for lj in legs.values()) > 2.6
        if dark and min(dl, dr) < CLAW_REACH and 0.5 < gy < 8.9 and feet_far:
            rigid[i] = "club." + ("L" if s < 0 else "R")
            grp[i] = GV_CLUB_L if s < 0 else GV_CLUB_R
            part[i] = 3.0
            surf[i] = float(SURF_CHITIN)
            continue
        # the legs: near a leg's line, below its hip
        best = None
        for name, (ls, key, H, K, A, F, la, lb, pole) in legs.items():
            d = min(_seg_dist(p, H, K), _seg_dist(p, K, A), _seg_dist(p, A, F))
            if gy < (H.z + 0.3) and d < 2.2 and (best is None or d < best[0]):
                best = (d, name, ls, key, H, K, A, F)
        if best is not None and gy < best[4].z - 0.4 or (best is not None and best[0] < 1.3 and gy < best[4].z):
            d, name, ls, key, H, K, A, F = best
            grp[i] = GV_LEG + (0 if key == "F" else 1) + (2 if ls > 0 else 0)
            part[i] = 10.0 if key == "F" else 11.0
            if gy < HOOF_H + 0.15 and (p - F).length < 2.4:
                rigid[i] = "hoof." + name
                surf[i] = float(SURF_CHITIN)
            continue
        # the stalk and the head
        if gy > 9.0 and _poly_dist(p, stalk) < 2.7:
            if gy > 12.9 or (p - V(BULB_C)).length < 2.6:
                grp[i] = GV_BULB
            else:
                grp[i] = GV_STALK
            part[i] = 4.0
            continue
        # the ovipositor
        if gy < 4.8 and _poly_dist(p, ovi) < 1.25:
            grp[i] = GV_OVI
            part[i] = 5.0
            continue
        # the arms (whatever is left round the shoulder-wrist line)
        sx = 1 if gx > 0 else -1
        sx = 1 if _seg_dist(p, V(SHOULDERS[1]), V(WRIST[1])) < _seg_dist(p, V(SHOULDERS[-1]), V(WRIST[-1])) else -1
        if _seg_dist(p, V(SHOULDERS[sx]), V(WRIST[sx])) < 1.3 and _seg_t(p, V(SHOULDERS[sx]), V(WRIST[sx])) > 0.05:
            grp[i] = GV_ARM_R if sx > 0 else GV_ARM_L
            part[i] = 2.0
            continue
        # the body: the cones and rods on top are spikes, the front face, the rest
        if dark and gy > 8.0:
            grp[i] = GV_SPIKES
        elif gz < -3.0 and gy > 4.8:
            grp[i] = GV_FACE
        elif gy > 8.2 and not dark:
            grp[i] = GV_PLATES
        part[i] = 1.0 if (gy > 6.8 or gz < -1.5) else 0.0
    # (the pincers' lighter flecks and rims, left out above by colour, are pincer too: grown over
    # the mesh from the black, along the pincer, away from its wrist - else they stay on the chest
    # and stretch into slivers when it swings)
    nb = [[] for _ in me.vertices]
    for e in me.edges:
        a, b = e.vertices
        nb[a].append(b)
        nb[b].append(a)
    for _ in range(4):
        add = []
        for i, v in enumerate(me.vertices):
            if rigid[i] is not None or GV_LEG <= grp[i] <= GV_LEG + 3:
                continue
            cl = [rigid[j] for j in nb[i] if rigid[j] and rigid[j].startswith("club.")]
            if not cl:
                continue
            sn = max(set(cl), key=cl.count)
            sx = -1 if sn == "club.L" else 1
            p = v.co
            if _poly_dist(p, claw[sx]) < CLAW_REACH + 0.6 and (p - V(WRIST[sx])).length > 1.6 and 0.4 < p.z < 9.2 and \
                    min((p - lj[5]).length for lj in legs.values()) > 2.6:
                add.append((i, sn, sx))
        for i, sn, sx in add:
            rigid[i] = sn
            grp[i] = GV_CLUB_L if sx < 0 else GV_CLUB_R
            part[i] = 3.0
        if not add:
            break
    # (and split copies of one vertex all on the pincer when one is)
    same = {}
    for v in me.vertices:
        same.setdefault((round(v.co.x, 4), round(v.co.y, 4), round(v.co.z, 4)), []).append(v.index)
    for ids in same.values():
        r = [rigid[i] for i in ids if rigid[i] and rigid[i].startswith("club.")]
        if r:
            for i in ids:
                if rigid[i] is None and not (GV_LEG <= grp[i] <= GV_LEG + 3) and (me.vertices[i].co - V(WRIST[-1 if r[0] == "club.L" else 1])).length > 1.6:
                    rigid[i] = r[0]
                    grp[i] = GV_CLUB_L if r[0] == "club.L" else GV_CLUB_R
                    part[i] = 3.0
    return part, surf, grp, rigid


def soft_weights(me, part, grp, rigid, arm):
    """Weights for every vertex not rigid: from its region and where it stands along its bones,
    then smoothed over the mesh (rigid ones held) so the joins bend, not tear."""
    bones = {b.name: (b.head_local.copy(), b.tail_local.copy()) for b in arm.data.bones}
    W = {}
    for i, v in enumerate(me.vertices):
        if rigid[i] is not None:
            W[i] = {rigid[i]: 1.0}
            continue
        p = v.co
        gx, gy, gz = p.x, p.z, p.y
        g = grp[i]
        side = "R" if gx > 0 else "L"
        if GV_LEG <= g <= GV_LEG + 3:
            side = "R" if g >= GV_LEG + 2 else "L"
        elif g in (GV_ARM_L, GV_ARM_R):
            side = "R" if g == GV_ARM_R else "L"
        ws = {}
        if GV_LEG <= g <= GV_LEG + 3:
            key = "F" if g in (GV_LEG, GV_LEG + 2) else "B"
            nm = key + side
            h, k = bones["thigh." + nm]
            _, a = bones["shin." + nm]
            dt, ds = _seg_dist(p, h, k), _seg_dist(p, k, a)
            kn = sstep(-0.6, 0.6, dt - ds)  # (0 thigh, 1 shin)
            ws["thigh." + nm] = 1.0 - kn
            ws["shin." + nm] = kn
            hb = sstep(h.z - 1.6, h.z + 0.2, gy)  # (the hip's top rides the body)
            if hb > 0:
                ws = {n: w * (1.0 - hb) for n, w in ws.items()}
                ws["body"] = hb
        elif g in (GV_STALK, GV_BULB):
            if g == GV_BULB:
                ws["bulb"] = 1.0
                mc = V(MOUTH)
                # (the lower lip and teeth under the mouth's middle: the jaw)
                if gy < MOUTH[1] - 0.02 and gz < BULB_C[2] - 0.4 and (p - mc).length < 1.6:
                    ws = {"bulbjaw": 1.0}
            else:
                pts = [bones["stalk1"][0], bones["stalk2"][0], bones["stalk3"][0], bones["bulb"][0]]
                best = min(range(3), key=lambda k: _seg_dist(p, pts[k], pts[k + 1]))
                t = _seg_t(p, pts[best], pts[best + 1])
                names = ["stalk1", "stalk2", "stalk3", "bulb"]
                ws[names[best]] = 1.0 - 0.5 * sstep(0.6, 1.0, t)
                ws[names[best + 1]] = 0.5 * sstep(0.6, 1.0, t)
                if best == 0:
                    rb = 1.0 - sstep(0.0, 0.5, t)  # (its root: on the body)
                    ws = {n: w * (1.0 - rb) for n, w in ws.items()}
                    ws["body"] = rb
        elif g == GV_OVI:
            h1, t1 = bones["ovi1"]
            h2, t2 = bones["ovi2"]
            k = sstep(-0.4, 0.4, _seg_dist(p, h1, t1) - _seg_dist(p, h2, t2))
            ws["ovi1"] = 1.0 - k
            ws["ovi2"] = k
        elif g in (GV_ARM_L, GV_ARM_R):
            h, t = bones["arm." + side]
            ws["arm." + side] = sstep(0.0, 0.4, _seg_t(p, h, t))
            ws["chest"] = 1.0 - ws["arm." + side]
        else:
            wc = sstep(2.5, -1.5, gz)
            if g == GV_FACE and gy < MAW_HINGE[1] - 0.2:
                wm = sstep(MAW_HINGE[1] - 0.2, MAW_HINGE[1] - 1.4, gy) * sstep(-3.0, -4.2, gz)
                ws["maw"] = wm
                wc *= (1.0 - wm)
            ws["chest"] = wc
            ws["body"] = max(1e-4, 1.0 - wc - ws.get("maw", 0.0))
        W[i] = ws
    nb = [set() for _ in me.vertices]
    for e in me.edges:
        a, b = e.vertices
        nb[a].add(b)
        nb[b].add(a)
    for _ in range(3):
        W2 = {}
        for i in range(len(me.vertices)):
            if rigid[i] is not None:
                W2[i] = W[i]
                continue
            acc = {n: w * 0.5 for n, w in W[i].items()}
            ns = [j for j in nb[i] if rigid[j] is None]
            for j in ns:
                for n, w in W[j].items():
                    acc[n] = acc.get(n, 0.0) + 0.5 * w / len(ns)
            W2[i] = acc
        W = W2
    # (split_colours' copies of one vertex: the same weights, or the colour seams would open as it
    # moves - a rigid copy's (pincer, hoof) wins, else their mean)
    same = {}
    for v in me.vertices:
        same.setdefault((round(v.co.x, 4), round(v.co.y, 4), round(v.co.z, 4)), []).append(v.index)
    for ids in same.values():
        if len(ids) < 2:
            continue
        r = [i for i in ids if rigid[i] is not None]
        if r:
            ws = dict(W[r[0]])
        else:
            ws = {}
            for i in ids:
                tot = sum(W[i].values()) or 1.0
                for nme, w in W[i].items():
                    ws[nme] = ws.get(nme, 0.0) + w / tot / len(ids)
        for i in ids:
            W[i] = dict(ws)
    out = {}
    for i, ws in W.items():
        top = sorted(ws.items(), key=lambda t: -t[1])[:4]
        tot = sum(w for _, w in top) or 1.0
        out[i] = [(n, w / tot) for n, w in top if w / tot > 0.01]
    return out


def build_armature():
    ad = bpy.data.armatures.new("GrapplerRig")
    ob = bpy.data.objects.new("GrapplerRig", ad)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT')
    eb = ad.edit_bones

    def bone(name, h, t, parent=None, deform=True):
        b = eb.new(name)
        b.head = h
        b.tail = t
        b.roll = 0.0
        b.use_connect = False
        b.use_deform = deform
        if parent:
            b.parent = eb[parent]
        return b

    bone("root", V((0, 0, 0)), V((0, 0, -3)), deform=False)
    bone("body", VL(PIV_BODY), VL(BODY_TAIL), "root")
    bone("chest", VL(PIV_CHEST), VL(CHEST_TAIL), "body")
    bone("maw", VL(MAW_HINGE), VL(MAW_TAIL), "chest")
    bone("stalk1", VL(STALK[0]), VL(STALK[1]), "body")
    bone("stalk2", VL(STALK[1]), VL(STALK[2]), "stalk1")
    bone("stalk3", VL(STALK[2]), VL(STALK[3]), "stalk2")
    bone("bulb", VL(STALK[3]), VL(BULB_TAIL), "stalk3")
    bone("bulbjaw", VL(BULB_JAW), VL(JAW_TAIL), "bulb")
    bone("ovi1", VL(OVI[0]), VL(OVI[1]), "body")
    bone("ovi2", VL(OVI[1]), VL(OVI[3]), "ovi1")
    for s, sn in ((-1, "L"), (1, "R")):
        S = VL(SHOULDERS[s])
        W = VL(WRIST[s])
        bone("arm." + sn, S, W, "chest")
        pts, _, _ = club_path(s)
        bone("club." + sn, W, pts[-1], "arm." + sn)
        for key in ("F", "B"):
            H, K, A, F, la, lb, pole = leg_joints(key, s)
            name = key + sn
            bone("thigh." + name, H, K, "body")
            bone("shin." + name, K, A, "thigh." + name)
            bone("hoof." + name, A, F, "shin." + name)
    bpy.ops.object.mode_set(mode='OBJECT')
    ob.data.display_type = 'STICK'
    return ob



for _n in ("leg_joints", "allowed_dark", "in_tendrils", "pair_claws", "skin_caps", "classify", "soft_weights", "build_armature"):
    setattr(g, _n, globals()[_n])

def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    cmd = argv[0] if argv else "probe"
    if cmd == "probe":
        import v4_probe
        v4_probe.run(argv[1] if len(argv) > 1 else os.path.join(ROOT, "shots", "v4_probe"))
    else:
        sys.argv = [sys.argv[0], "--"] + argv
        g.main()


if __name__ == "__main__":
    main()
