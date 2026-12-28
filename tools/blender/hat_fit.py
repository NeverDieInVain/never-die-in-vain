"""THE HATS FITTED BY HAND (2026-11-03, the Developer: "the alignment is all over the place", "different sizes etc";
"make a generic hat layer that sits a few mm over the bald hair that can be used for all other hat meshes"): each hat
(assets/wardrobe/hats/hat_<id>.glb, its origin at its crown's band, tools/blender/hat_prep.py) is placed ONCE on the
reference body's hat layer (master_: the bald casual woman in hat hair, tools/blender/hat_base.py), by the numbers in
assets/wardrobe/hats/hat_fits.json, and shot from the front, the side and the back with the layer, to set them by eye.
The game wears every hat by these numbers on every body (Set4Hat: the reference layer to that body's).

  hat_fits.json {id: {scale, sy, up, fwd, pitch}}: the hat's band origin half the layer's length behind its brow (the
  rim's front), along a band falling back by pitch degrees, + up / fwd (m, the model's frame: y up, z her front), tipped so, scaled
  by scale (the hat file's units to the model's metres) and its height by sy more (Meshy's crowns run taller than
  these heads are domed). "auto" (a new hat's start) makes it HOLD the layer: as wide as its inner wall must be to
  clear every point of the layer above its band (cover), then as tall as the layer's top needs (crown), twice over. A hat
  with no entry starts from a guess off its band size.

    blender -b -P tools/blender/hat_fit.py -- <out dir> <id> [<id> ...]   -> <out dir>/fit_<id>.png (front | side | back)
"""
import json
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
HATS = os.path.join(ROOT, "assets", "wardrobe", "hats")
FITS = os.path.join(HATS, "hat_fits.json")
BODY = os.path.join(ROOT, "assets", "pilots", "set4", "master_cap.glb")
REF = "master_"
PITCH = 12.0  # deg: a hat's band from the brow back
CLEAR = 0.006  # m: the inside of a crown over the layer
THICK = 0.008  # m: a hat's cloth, its outside to its inside (they're made thick)
C = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))  # glTF frame -> Blender's


def placement(f, base):
    """The hat's transform in the model's glTF frame."""
    p = math.radians(f["pitch"])  # (the band from the brow back, falling this much: not the hairline's run to the nape)
    a = Vector(base["front"]) + Vector((0, -math.sin(p), -math.cos(p))) * base["size"][2] / 2
    return (Matrix.Translation(a + Vector((0, f["up"], f["fwd"]))) @ Matrix.Rotation(math.radians(-f["pitch"]), 4, "X")
            @ Matrix.Scale(f["scale"], 4) @ Matrix.Scale(f.get("sy", 1.0), 4, Vector((0, 1, 0))))


def guess(hid, base, meta):
    """A first fit: its band's half-width a little over the layer's, its height to the layer's top."""
    return {"scale": round(base["size"][0] / 2 * 1.04 / meta[hid]["side"], 4), "up": -0.015, "fwd": 0.0, "sy": "auto",
            "pitch": PITCH}


def _trees(mine):
    out = []
    dg = bpy.context.evaluated_depsgraph_get()
    for o in [m for m in bpy.data.objects if m.type == "MESH" and (m in mine or m.parent in mine)]:
        out.append((BVHTree.FromObject(o, dg), o.matrix_world.copy(), o.matrix_world.inverted()))
    return out


def _hit(trees, start, d, far=100.0, first=False, past=0.0):
    """How far out the hat's OUTSIDE is along a ray (its last surface: Meshy leaves stray faces inside a crown), or
    with first its nearest surface past `past` (the inside of a crown's top: beyond it a pom-pom, short of it Meshy's
    stray faces)."""
    last = None
    for t, mw, mi in trees:
        p, dl = mi @ start, (mi.to_3x3() @ d).normalized()
        gone = 0.0
        for _ in range(40):
            r = t.ray_cast(p, dl, far)
            if r[0] is None:
                break
            dist = ((mw @ r[0]) - start).length
            p = r[0] + dl * 1e-4
            if dist < past:
                continue
            last = dist if last is None else (min(last, dist) if first else max(last, dist))
            if first:
                break
            p = r[0] + dl * 1e-4
    return last


def cover(mine, layer, f, base):
    """How much wider the hat must be (about its own up axis) for its inner wall to clear every point of the layer
    above its band by CLEAR: a ray from its middle out through each."""
    pl = C @ placement(f, base)
    o, up = pl.to_translation(), (pl.to_3x3() @ Vector((0, 1, 0))).normalized()  # (the hat's up: its glTF +y, Blender frame)
    trees = _trees(mine)
    need = []
    lw = layer.matrix_world
    for v in list(layer.data.vertices)[::3]:
        p = lw @ v.co
        h = (p - o).dot(up)
        if h < 0.008:
            continue
        ax = o + up * h
        d = p - ax
        r = d.length
        if r < 0.02:
            continue
        hit = _hit(trees, ax, d / r)
        if hit:
            need.append((r + CLEAR + THICK) / hit)
    need.sort()
    return min(3.0, max(1.0, need[int(len(need) * 0.97)])) if need else 1.0


def crown(mine, f, base):
    """How much taller or lower the hat must be for the inside of its crown to sit CLEAR over the layer's top."""
    pl = C @ placement(f, base)
    o, up = pl.to_translation(), (pl.to_3x3() @ Vector((0, 1, 0))).normalized()
    top = C @ (Vector(base["centre"]) + Vector((0, base["size"][1] / 2, 0)))
    h_top = (top - o).dot(up)
    trees = _trees(mine)
    outer = _hit(trees, o + up * 0.01, up)
    hit = _hit(trees, o + up * 0.01, up, first=True, past=outer * 0.5) if outer else None
    if not hit:
        return 1.0
    return min(2.0, max(0.3, (h_top + CLEAR) / (hit + 0.01)))


if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:]
    out, ids = a[0], a[1:]
    base = json.load(open(os.path.join(HATS, "base", "hat_bases.json")))[REF]
    meta = json.load(open(os.path.join(HATS, "hats.json")))
    fits = json.load(open(FITS)) if os.path.exists(FITS) else {}
    for hid in ids:
        if hid not in fits:
            fits[hid] = guess(hid, base, meta)
    json.dump(fits, open(FITS, "w"), indent=1, sort_keys=True)
    for hid in ids:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=BODY)
        bpy.ops.import_scene.gltf(filepath=os.path.join(HATS, "base", "hat_base_master.glb"))
        layer = [o for o in bpy.data.objects if o.name.startswith("hat_base")][0]
        lm = bpy.data.materials.new("layer")
        lm.diffuse_color = (0.2, 0.9, 0.3, 1.0)
        layer.data.materials.clear()
        layer.data.materials.append(lm)
        old = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=os.path.join(HATS, "hat_%s.glb" % hid))
        mine = [o for o in set(bpy.data.objects) - old if o.parent is None or o.parent in old]
        raw = {o: o.matrix_world.copy() for o in mine}
        f = fits[hid]
        if f.get("sy") == "auto" or f.get("auto"):  # (made to hold the layer: wide enough, then low enough)
            f["auto"] = True
            f["sy"] = 1.0
            for _ in range(3):
                for o in mine:
                    o.matrix_world = C @ placement(f, base) @ C.inverted() @ raw[o]
                bpy.context.view_layer.update()
                f["scale"] = round(f["scale"] * cover(mine, layer, f, base), 4)
                for o in mine:
                    o.matrix_world = C @ placement(f, base) @ C.inverted() @ raw[o]
                bpy.context.view_layer.update()
                f["sy"] = round(f["sy"] * crown(mine, f, base), 3)
            json.dump(fits, open(FITS, "w"), indent=1, sort_keys=True)
        for o in mine:
            o.matrix_world = C @ placement(f, base) @ C.inverted() @ raw[o]
        sc = bpy.context.scene
        sc.render.engine = "BLENDER_WORKBENCH"
        sc.display.shading.color_type = "TEXTURE"
        sc.render.resolution_x = sc.render.resolution_y = 360
        cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
        sc.collection.objects.link(cam)
        sc.camera = cam
        cam.data.type = "ORTHO"
        cam.data.ortho_scale = 0.62
        t = C @ Vector((0, 1.68, -0.03))
        shots = []
        for v, d in [("front", Vector((0, -1, 0))), ("side", Vector((-1, 0, 0))), ("back", Vector((0, 1, 0)))]:
            cam.location = t + d * 3
            cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
            sc.render.filepath = os.path.join(out, "fit_%s_%s.png" % (hid, v))
            bpy.ops.render.render(write_still=True)
            shots.append(sc.render.filepath)
        print("FIT", hid, fits[hid])
