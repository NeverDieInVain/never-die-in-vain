"""THE DRIFT'S CAVERN from THE TRUNK'S KIT (the Developer 2026-11-13: "cavern looks terrible, can you use some pieces from the hive
tunnel ... the set you made for the hive tunnel mission ... the rebuild, the newest version"; "your floor is perfectly flat, walls are
flat, textures are samey"). OPERATION: BEACHHEAD's drift mouth g02 (data/zones/hive_naval.json, the gate's "cavern" block, "kit"):
behind the drift's lining, the Meshy trunk kit (assets/hive/trunk/hive_trunk_kit.glb, tools/blender/hive_trunk_kit.py) at the
kit's "scale": a straight bore, ramps down under the land, the kit's CAVERN piece (its middle squashed down to "vault" of its height
so it sits under the land), a straight bore on into the dark (the way down: a black throat); the trunk props' columns and spindles
for pillars, floor to roof. Writes:
  assets/hive/drift_cavern_kit.glb   the pieces (lod0 / lod1, their own Meshy textures), in the gate's model frame (metres, origin on
                                     the gate's floor, +z out of the mouth: as hive_drift.glb's)
  data/drift_cavern_grid.bin         THE SHAPE, raycast off those meshes (scripts/drift_cavern.gd): over a grid in the cavern's frame
                                     (bk metres behind the face, lat across), float32 pairs, floor then roof (model y), -1e9 = rock
  data/drift_cavern_kit.json         the grid's frame, where the cavern opens out and closes (t1, end, back), the pillars
                                     ([bk, lat, r, top]), and merged into data/hive_drift_boxes.json: the pillars' hard boxes
Run after tools/blender/hive_drift.py (that's the gate's portal and lining):
  blender -b --factory-startup --python tools/blender/drift_cavern_kit.py
"""
import bmesh
import json
import math
import os
import struct
import sys

import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
KIT = os.path.join(ROOT, "assets", "hive", "trunk", "hive_trunk_kit.glb")
PROPS = os.path.join(ROOT, "assets", "hive", "trunk", "hive_trunk_props.glb")
KIT_JSON = json.load(open(os.path.join(ROOT, "assets", "hive", "trunk", "hive_trunk_kit.json"), encoding="utf8"))
ZONE = json.load(open(os.path.join(ROOT, "data", "zones", "hive_naval.json"), encoding="utf8"))
CAV = next(g["cavern"] for g in ZONE["hive"]["gates"] if g.get("cavern"))
FACE = 40.0
S = float(CAV.get("scale", 0.43))  # (the kit's port, 246 m across, to the drift's arch: ~106 m)
VAULT = float(CAV.get("vault", 0.42))  # (the cavern piece's middle height, squashed to this: it sits under the land)
LINING = float(CAV.get("lining", 16.0))
CHAIN = CAV.get("chain", ["s", "r", "r", "r", "c", "s"])
L = KIT_JSON["length"]
DROPS = {"s": 0.0, "r": KIT_JSON["deep_drop"], "d": KIT_JSON["drop"], "c": 0.0}
LENS = {"s": L, "r": L, "d": L, "c": L * KIT_JSON["cavern_len"]}
FLOOR0 = KIT_JSON["floor"]  # (the floor under the port's axis, kit metres: -90.5)
# pillars: [share along the cavern piece, lat (m, scaled), prop, its width scale]
PILLARS = [(0.2, 140.0, "column", 0.6), (0.27, -120.0, "spindle", 0.7), (0.38, 40.0, "column", 0.75), (0.47, -170.0, "column", 0.55),
           (0.55, 160.0, "spindle", 0.65), (0.64, -40.0, "column", 0.7), (0.73, 120.0, "column", 0.6), (0.8, -150.0, "spindle", 0.6)]
GRID = 4.0  # m: the shape's grid
LAT = 320.0  # m: across, each side
NO = -1.0e9


def blender(bk, lat, up):
    """The gate's model frame (Godot: x lat, y up, z = -FACE - bk; the glTF exporter's Y-up) as Blender's Z-up."""
    return Vector((lat, FACE + bk, up))


def load(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    got = {o.name: o for o in bpy.data.objects if o not in before and o.type == "MESH"}
    for o in got.values():
        o.hide_set(True)
        o.hide_render = True
    return got


def place(src, name, mtx, squash=None):
    """A copy of a kit mesh at mtx (its own data when squashed: the cavern's middle down to VAULT)."""
    me = src.data.copy() if squash else src.data
    if squash:
        ln = LENS["c"]
        for v in me.vertices:
            t = max(0.0, min(1.0, v.co.y / ln))
            k = 1.0 - (1.0 - VAULT) * smooth(0.0, 0.3, t) * smooth(1.0, 0.7, t)
            if v.co.z > FLOOR0:
                v.co.z = FLOOR0 + (v.co.z - FLOOR0) * k
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    o.matrix_world = mtx
    return o


def smooth(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3.0 - 2.0 * t)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    kit = load(KIT)
    props = load(PROPS)
    built = {0: [], 1: []}
    # the chain, port to port, down the gate's line: bk along it, the axis's height
    bk = LINING
    axis = -FLOOR0 * S  # (the port's axis over the gate's floor)
    track = []  # (bk0, bk1, axis0, axis1, piece)
    cav = None
    for i, p in enumerate(CHAIN):
        mtx = Matrix.Translation(blender(bk, 0.0, axis)) @ Matrix.Scale(S, 4)
        for lod in (0, 1):
            o = place(kit["trunk_%s_lod%d" % (p, lod)], "kit%d_%d_%s" % (lod, i, p), mtx, squash=(p == "c"))
            built[lod].append(o)
        b1 = bk + LENS[p] * S
        a1 = axis - DROPS[p] * S
        track.append((bk, b1, axis, a1, p))
        if p == "c":
            cav = (bk, b1, axis)
        bk, axis = b1, a1
    back = bk
    # the throat at the far end: black, the way down (the tunnel map's)
    cap = bpy.data.meshes.new("throat")
    bm = bmesh.new()
    r = 160.0 * S
    vs = [bm.verts.new(blender(back - 6.0, math.cos(a) * r, axis + math.sin(a) * r)) for a in [math.tau * k / 16 for k in range(16)]]
    bm.faces.new(vs)
    bm.to_mesh(cap)
    bm.free()
    m = bpy.data.materials.new("burrow_throat")  # (hive_site.gd: black, unshaded)
    cap.materials.append(m)
    for lod in (0, 1):
        o = bpy.data.objects.new("throat%d" % lod, cap)
        bpy.context.scene.collection.objects.link(o)
        built[lod].append(o)
    # THE SHAPE: the bore's floor and roof by raycast (the pillars apart: their own hard boxes)
    deps = bpy.context.evaluated_depsgraph_get()
    bm = bmesh.new()
    for o in built[0]:
        if o.name.startswith("throat"):
            continue
        t = bmesh.new()
        t.from_mesh(o.data)
        t.transform(o.matrix_world)
        tm = bpy.data.meshes.new("tmp")
        t.to_mesh(tm)
        t.free()
        bm.from_mesh(tm)
        bpy.data.meshes.remove(tm)
    tree = BVHTree.FromBMesh(bm)
    bm.free()

    def axis_at(b):
        for b0, b1, a0, a1, p in track:
            if b0 <= b <= b1:
                return a0 + (a1 - a0) * smooth(b0, b1, b) if p in "rd" else a0
        return track[-1][3] if b > back else track[0][2]

    nbk = int(math.ceil(back / GRID)) + 1
    nlat = int(2 * LAT / GRID) + 1
    # every cell: the surface under and over a point at the bore's axis height (both: a floor and a roof; else rock)
    raw = []
    for ib in range(nbk):
        b = ib * GRID
        ay = axis_at(b) + (20.0 if cav and cav[0] < b < cav[1] else 0.0)
        for il in range(nlat):
            o = blender(b, -LAT + il * GRID, ay)
            dn = tree.ray_cast(o, Vector((0, 0, -1)), 2000.0)
            up = tree.ray_cast(o, Vector((0, 0, 1)), 2000.0)
            raw.append((dn[0].z, up[0].z) if dn[0] is not None and up[0] is not None else None)
    # pinholes: a ray slipped through a seam between triangles (the pieces' joins, the Meshy mesh's own): a lone miss with open
    # cells round it is the surface it missed, their average (or the game reads a pillar of rock in the middle of a ramp)
    for _pass in range(3):
        fill = {}
        for ib in range(nbk):
            for il in range(nlat):
                if raw[ib * nlat + il] is not None:
                    continue
                nb = [raw[jb * nlat + jl] for jb, jl in ((ib + 1, il), (ib - 1, il), (ib, il + 1), (ib, il - 1))
                      if 0 <= jb < nbk and 0 <= jl < nlat and raw[jb * nlat + jl] is not None]
                if len(nb) >= 3:
                    fill[ib * nlat + il] = (sum(n[0] for n in nb) / len(nb), sum(n[1] for n in nb) / len(nb))
        for k, v in fill.items():
            raw[k] = v
    # inside: what's reached from the bore's middle, cell to cell, through room to stand (the shell's walls pinch the room to
    # nothing where they meet the outside; a formation in the cavern stays a high floor, climbed or gone round, never a wall
    # line across the whole cavern as a ray from the middle made it)
    ROOM = 15.0
    STEP_MAX = 14.0  # m: floor to floor between neighbouring cells
    seen = [False] * (nbk * nlat)
    todo = []
    for ib in range(nbk):
        for il in range(nlat):
            r = raw[ib * nlat + il]
            if r and abs(-LAT + il * GRID) <= 40.0 and r[1] - r[0] > ROOM:
                seen[ib * nlat + il] = True
                todo.append((ib, il))
    while todo:
        ib, il = todo.pop()
        r0 = raw[ib * nlat + il]
        for db, dl in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            jb, jl = ib + db, il + dl
            if not (0 <= jb < nbk and 0 <= jl < nlat) or seen[jb * nlat + jl]:
                continue
            r = raw[jb * nlat + jl]
            if r and r[1] - r[0] > ROOM and abs(r[0] - r0[0]) < STEP_MAX:
                seen[jb * nlat + jl] = True
                todo.append((jb, jl))
    grid = []
    for k in range(nbk * nlat):
        grid += [raw[k][0], raw[k][1]] if seen[k] else [NO, NO]
    # (the drift's own lining, the face to LINING m in: the bore's port profile carried out to the face, so a body walks the
    # whole way in and out on the shape; the portal's mesh is the drift's, hive_drift.py)
    first = int(math.ceil((LINING + 2.0) / GRID))
    for ib in range(first):
        grid[ib * nlat * 2:(ib + 1) * nlat * 2] = grid[first * nlat * 2:(first + 1) * nlat * 2]
    with open(os.path.join(ROOT, "data", "drift_cavern_grid.bin"), "wb") as f:
        f.write(struct.pack("<%df" % len(grid), *grid))

    def cell(b, lat):
        ib = max(0, min(nbk - 1, int(round(b / GRID))))
        il = max(0, min(nlat - 1, int(round((lat + LAT) / GRID))))
        k = (ib * nlat + il) * 2
        return grid[k], grid[k + 1]
    # the pillars: the props stood on the floor, scaled to the roof (and into it)
    meta_p = []
    boxes = []
    for share, lat, kind, wk in PILLARS:
        b = cav[0] + (cav[1] - cav[0]) * share
        fl, rf = cell(b, lat)
        if fl <= NO / 2:
            continue
        hp = props["%s_lod0" % kind]
        h0 = max(v.co.z for v in hp.data.vertices) if hp.data.vertices else 190.0
        # (the props' own frame is glTF-imported: Blender Z up; height along z)
        zs = (rf - fl + 45.0) / h0  # (well up into the roof: it domes, and the prop's flat top never shows)
        mtx = Matrix.Translation(blender(b, lat, fl - 3.0)) @ Matrix.Diagonal(Vector((zs * wk / 0.7, zs * wk / 0.7, zs, 1.0)))
        for lod in (0, 1):
            src = props.get("%s_lod%d" % (kind, lod)) or props.get("%s_far" % kind) or hp
            built[lod].append(place(src, "pillar%d_%s_%d" % (lod, kind, len(meta_p)), mtx))
        rad = 47.0 * zs * wk / 0.7 * 0.8
        meta_p.append([round(b, 1), round(lat, 1), round(rad, 1), round(rf, 1)])
        boxes.append([round(lat, 2), round((fl + rf) * 0.5, 2), round(-FACE - b, 2), round(rad * 0.85, 2), round((rf - fl) * 0.5, 2),
                      round(rad * 0.85, 2), 0.0])
    meta = {"_doc": "tools/blender/drift_cavern_kit.py: the drift cavern's frame and shape grid (data/drift_cavern_grid.bin)",
            "grid": GRID, "lat0": -LAT, "nbk": nbk, "nlat": nlat, "t1": round(cav[0], 1), "end": round(cav[1], 1), "back": round(back, 1),
            "scale": S, "pillars": meta_p,
            "track": [[round(a, 2) for a in t[:4]] + [t[4]] for t in track]}
    json.dump(meta, open(os.path.join(ROOT, "data", "drift_cavern_kit.json"), "w", encoding="utf8"), indent=1)
    bp = os.path.join(ROOT, "data", "hive_drift_boxes.json")
    bx = json.load(open(bp, encoding="utf8"))
    bx["cavern"] = boxes
    bx["cavern_pillars"] = [[p[0], p[1], p[2]] for p in meta_p]
    json.dump(bx, open(bp, "w", encoding="utf8"))
    # export: lod0 and lod1, the gate's model frame
    for o in bpy.data.objects:
        o.select_set(False)
    for lod in (0, 1):
        for o in built[lod]:
            o.hide_set(False)
            o.hide_render = False
            o.select_set(True)
    for o in list(kit.values()) + list(props.values()):
        bpy.data.objects.remove(o, do_unlink=True)
    out = os.path.join(ROOT, "assets", "hive", "drift_cavern_kit.glb")
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=True, export_yup=True, export_apply=True)
    print("DRIFT CAVERN KIT: %d + %d pieces, back %.0f m, cavern %.0f..%.0f m, grid %dx%d, pillars %d -> %s" % (
        len(built[0]), len(built[1]), back, cav[0], cav[1], nbk, nlat, len(meta_p), out))
    for t in track:
        print("  %s  bk %.0f..%.0f  axis %.0f..%.0f" % (t[4], t[0], t[1], t[2], t[3]))


main()
