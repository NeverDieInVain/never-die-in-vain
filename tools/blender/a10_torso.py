"""The A-10 THUNDERBOLT II (style "a10", the Developer 2026-11-06: "have a go at building the a10 mech yourself, on our
skeleton ... a very blocky, chunky beast of a mech, big armoured legs, huge shoulders that contain the a10 warthog style
gatling gun, on swivelling mounts and also the large ammo drums"; small jump units, "just for shifting its fat ass place
to place"). Hand-built plates; the proportions traced off the Developer's Meshy model and art (art-inbox/a10/), never its
mesh; round 2 part by part off the exploded model. The same bones as the TSFs, set wider: MechModel.RIG_A10 (shoulders +-4.8,
hips +-2.5, the arms 1 m back).

Parts as in tools/blender/k89_torso.py (each in its own joint's frame; Godot axes, -z the front), plus gunl / gunr: the
rotary on its swivel, the origin at the swivel's pivot (GUN_X, GUN_Y, GUN_Z), on a node of its own (MechV3).
Run: blender -b --python tools/blender/a10_torso.py [-- --shots=<dir>]  (A10_BAKE=0: skip the bake)
Out: assets/tsf/a10/a10_torso.glb, a10_bake.png, a10_rcs.json, src/a10_torso.blend.
"""
import bmesh
import bpy
import math
import os
import sys
from mathutils import Vector
from mathutils.bvhtree import BVHTree

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "tsf", "a10", "a10_torso.glb")
ARM_X, ARM_Z, LEG_X = 4.8, 1.0, 2.5  # (MechModel.RIG_A10: the arms hang behind the hips' line, as the model's)

bpy.ops.wm.read_factory_settings(use_empty=True)
parts = {k: [] for k in ("torso", "padl", "padr", "gunl", "gunr", "barl", "barr", "druml", "drumr", "head", "arml", "armr", "forel", "forer", "fistl", "fistr", "handl", "handr", "hips", "hipf", "hipb", "thighl", "thighr", "shinl", "shinr", "footl", "footr")}
OFFS = {"padl": Vector((-ARM_X, 3.9, ARM_Z)), "padr": Vector((ARM_X, 3.9, ARM_Z)),
        "handl": Vector((0.0, 0.2, 0.0)), "handr": Vector((0.0, 0.2, 0.0))}  # (the bare hands hang 0.2 lower)
# THE DRUMS on their own (the Developer 2026-11-08: reloads, the hand pulls one off and chucks it, seats a new one): written about
# their own middle (DRUM_C, torso frame, x mirrored), on a node of their own on the shoulder (MechV3, A10Reload).
DRUM_C = (3.95, 17.7 - 10.95, 1.12)
OFFS["druml"] = Vector((-DRUM_C[0], DRUM_C[1], DRUM_C[2]))
OFFS["drumr"] = Vector(DRUM_C)
surfaces = {}
SMALL = 0.5
SHARP = math.radians(25.0)


def hull_bm(pts, bevel=0.05):
    """A convex hull of pts as a bmesh, normals outward, edges bevelled."""
    bm = bmesh.new()
    vs = [bm.verts.new(p) for p in pts]
    res = bmesh.ops.convex_hull(bm, input=vs)
    bmesh.ops.delete(bm, geom=list({e for e in res["geom_interior"] + res["geom_unused"] if isinstance(e, bmesh.types.BMVert)}), context="VERTS")
    bmesh.ops.dissolve_limit(bm, angle_limit=0.01, verts=bm.verts[:], edges=bm.edges[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])  # (outward: the decals stand off along them, Godot culls by them)
    # (Trim pass: a part under SMALL across gets no bevel: at game distance it never reads, and the bevel
    # roughly triples its triangles. The big plates keep theirs: their silhouette is the look.)
    ext = max((max(v.co[k] for v in bm.verts) - min(v.co[k] for v in bm.verts)) for k in range(3))
    if bevel > 0.0 and ext >= SMALL:
        # (only the sharp edges: a shallow fold between two near-flat faces reads without one)
        sharp = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > SHARP]
        bmesh.ops.bevel(bm, geom=sharp, offset=bevel, segments=1, affect="EDGES", clamp_overlap=True)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm


def hull(name, pts, col, part="torso", bevel=0.05, mirror=False):
    """A convex hull of pts (Godot torso frame), bevelled; mirror: also its x-mirror."""
    sets = [pts] + ([[(-x, y, z) for (x, y, z) in pts]] if mirror else [])
    for k, ps in enumerate(sets):
        bm = hull_bm(ps, bevel)
        add(bm, col, part)
        surfaces["%s%s" % (name, "_m" if k else "")] = BVHTree.FromBMesh(bm)
        bm.free()


def carve(name, bm, cutters, col, col_in, part="torso"):
    """Cut the cutters (point lists, convex) out of bm with Blender's exact boolean: bm's own faces
    keep `col`, the faces the cut opens (the cutters' walls) get `col_in`."""
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    me.materials.append(bpy.data.materials.new("_keep"))
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    tmp = [ob]
    for k, c in enumerate(cutters):
        cb = hull_bm(c, 0.0)
        cm = bpy.data.meshes.new("%s_cut%d" % (name, k))
        cb.to_mesh(cm)
        cb.free()
        cm.materials.append(bpy.data.materials.new("_cut"))
        co = bpy.data.objects.new(cm.name, cm)
        bpy.context.scene.collection.objects.link(co)
        tmp.append(co)
        md = ob.modifiers.new("cut%d" % k, "BOOLEAN")
        md.operation = "DIFFERENCE"
        md.solver = "EXACT"
        md.object = co
        md.material_mode = "TRANSFER"
    dg = bpy.context.evaluated_depsgraph_get()
    res = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    names = [m.name if m else "" for m in res.materials]
    out = bmesh.new()
    out.from_mesh(res)
    surfaces[name] = BVHTree.FromBMesh(out)
    for want, c in ((False, col), (True, col_in)):
        piece = out.copy()
        bmesh.ops.delete(piece, geom=[f for f in piece.faces if names[f.material_index].startswith("_cut") != want], context="FACES")
        add(piece, c, part)
        piece.free()
    out.free()
    for o in tmp:
        bpy.data.objects.remove(o)


def add(bm, col, part):
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bm.normal_update()
    out = []
    o = OFFS.get(part, Vector())
    for f in bm.faces:
        a, b, c = (v.co - o for v in f.verts)
        for p in (a, c, b):  # (Godot's front faces wind the other way)
            out += [round(p.x, 4), round(p.y, 4), round(p.z, 4)]
    parts[part].append({"c": col, "v": out})


AXES = {  # facing: (2D outline axes, ray origin from the 2D point, ray direction, the facing normal)
    "-z": (lambda u, v: Vector((u, v, -10.0)), Vector((0, 0, 1))),
    "+z": (lambda u, v: Vector((u, v, 10.0)), Vector((0, 0, -1))),
    "+x": (lambda u, v: Vector((10.0, v, u)), Vector((-1, 0, 0))),
    "-x": (lambda u, v: Vector((-10.0, v, u)), Vector((1, 0, 0))),
    "+y": (lambda u, v: Vector((u, 10.0, v)), Vector((0, -1, 0))),  # (from above: outline x/z)
}


def decal(surf, outline, col, part="torso", lift=0.03, n=5, facing="-z"):
    """A thin skin laid onto the surface `surf` from outside (facing: "-z" the front, outline x/y;
    "+z" the back, x/y; "+x" / "-x" the sides, outline z/y): the outline (a triangle or a quad)
    split into an n x n grid, each point projected and lifted `lift` off the surface along its
    normal, so it follows the plate's facets (a keel, a fold) instead of cutting through them."""
    tree = surfaces[surf]
    org, d = AXES[facing]
    q = list(outline) if len(outline) == 4 else [outline[0], outline[1], outline[2], outline[2]]
    # (Trim pass: one quad when the surface under it is flat; the grid only where it folds over facets.)
    ns = set()
    for i in range(3):
        for j in range(3):
            uv = Vector(q[0]).lerp(Vector(q[1]), i / 2).lerp(Vector(q[3]).lerp(Vector(q[2]), i / 2), j / 2)
            hit = tree.ray_cast(org(uv.x, uv.y), d)
            if hit[0] is not None:
                ns.add(tuple(round(c, 2) for c in hit[1]))
    if len(ns) <= 1:
        n = 1
    bm = bmesh.new()
    grid = []
    for i in range(n + 1):
        row = []
        for j in range(n + 1):
            u, v = i / n, j / n
            a = Vector(q[0]).lerp(Vector(q[1]), u)
            b = Vector(q[3]).lerp(Vector(q[2]), u)
            uv = a.lerp(b, v)
            hit = tree.ray_cast(org(uv.x, uv.y), d)
            if hit[0] is None:
                raise SystemExit("decal miss on %s at %s" % (surf, tuple(uv)))
            nn = hit[1] if hit[1].dot(d) < 0.0 else -hit[1]
            row.append(bm.verts.new(hit[0] + nn * lift))
        grid.append(row)
    for i in range(n):
        for j in range(n):
            uniq = []
            for vv in (grid[i][j], grid[i + 1][j], grid[i + 1][j + 1], grid[i][j + 1]):
                if all((vv.co - w.co).length > 1e-6 for w in uniq):
                    uniq.append(vv)
            if len(uniq) < 3:
                continue
            f = bm.faces.new(uniq)
            f.normal_update()
            if f.normal.dot(d) > 0.0:
                f.normal_flip()
    add(bm, col, part)
    bm.free()


def twoview(front, side, xr=(-50.0, 50.0), zr=(-50.0, 50.0)):
    """A plate traced from two views (the Developer 2026-10-21: "new armour plates in blender traced from the
    reference"): the solid where the front outline (x, y), extruded along z, meets the side outline (z, y), extruded
    along x. Each outline convex (a concave one: split it into convex pieces). Returns the corner points (for
    hull_bm / hull)."""
    def halfspaces(poly, ax):  # (n, d): n . p <= d inside; poly in (a, y) with a = x or z
        cx = sum(p[0] for p in poly) / len(poly)
        cy = sum(p[1] for p in poly) / len(poly)
        out = []
        for (a0, y0), (a1, y1) in zip(poly, poly[1:] + poly[:1]):
            na, ny = (y1 - y0), -(a1 - a0)
            if na * (cx - a0) + ny * (cy - y0) > 0:
                na, ny = -na, -ny
            n = Vector((na, ny, 0.0)) if ax == "x" else Vector((0.0, ny, na))
            p0 = Vector((a0, y0, 0.0)) if ax == "x" else Vector((0.0, y0, a0))
            out.append((n, n.dot(p0)))
        return out
    hs = halfspaces(front, "x") + halfspaces(side, "z")
    hs += [(Vector((0, 0, 1)), zr[1]), (Vector((0, 0, -1)), -zr[0]), (Vector((1, 0, 0)), xr[1]), (Vector((-1, 0, 0)), -xr[0])]
    pts = []
    from itertools import combinations
    for (n1, d1), (n2, d2), (n3, d3) in combinations(hs, 3):
        det = n1.dot(n2.cross(n3))
        if abs(det) < 1e-9:
            continue
        p = (n2.cross(n3) * d1 + n3.cross(n1) * d2 + n1.cross(n2) * d3) / det
        if all(n.dot(p) <= d + 1e-6 for n, d in hs):
            pts.append((p.x, p.y, p.z))
    return pts


def prism(name, c, r, h, axis, col, part="torso", sides=8, bevel=0.03):
    """An n-sided prism (a drum, a port) centred at c, radius r, length h along axis "x" / "y" / "z"."""
    pts = []
    for k in range(sides):
        t = 2.0 * math.pi * (k + 0.5) / sides
        a, b = r * math.cos(t), r * math.sin(t)
        for e in (-h * 0.5, h * 0.5):
            pts.append({"x": (c[0] + e, c[1] + a, c[2] + b), "y": (c[0] + a, c[1] + e, c[2] + b), "z": (c[0] + a, c[1] + b, c[2] + e)}[axis])
    hull(name, pts, col, part, bevel=bevel)


def ring(y, hw, zf, zb, ch, ox=0.0):
    """An octagonal section: half width hw, front zf, back zb, corners chamfered by ch."""
    return [(ox - hw + ch, y, zf), (ox + hw - ch, y, zf), (ox + hw, y, zf + ch), (ox + hw, y, zb - ch),
            (ox + hw - ch, y, zb), (ox - hw + ch, y, zb), (ox - hw, y, zb - ch), (ox - hw, y, zf + ch)]



# --- Shapes -------------------------------------------------------------------------------------
def cbox(x0, x1, y0, y1, z0, z1, c=0.0):
    """A box, its corners cut by c."""
    if c <= 0.0:
        return [(x, y, z) for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)]
    out = []
    for x, sx in ((x0, 1), (x1, -1)):
        for y, sy in ((y0, 1), (y1, -1)):
            for z, sz in ((z0, 1), (z1, -1)):
                out += [(x + sx * c, y, z), (x, y + sy * c, z), (x, y, z + sz * c)]
    return out


def secz(z, x0, x1, y0, y1, c=0.0):
    """A cross-section at z: a rectangle, corners cut."""
    return [(x0 + c, y0, z), (x1 - c, y0, z), (x0 + c, y1, z), (x1 - c, y1, z), (x0, y0 + c, z), (x1, y0 + c, z), (x0, y1 - c, z), (x1, y1 - c, z)]


def T(pts):
    """World height (soles at 0) to the torso frame."""
    return [(x, y - 10.95, z) for (x, y, z) in pts]


def stud(surf, a, y, r=0.17, part="torso", col="groove", d=(0, 0, 1), rim=None, sides=8):
    """A dimple where a ray meets surf: from the front (d +z; a is x) or from a side (d +-x; a is z); y its height."""
    if not JAVELIN_HOLES:
        return
    dv = Vector(d)
    org = Vector((a, y, -40.0)) if abs(d[2]) > 0.5 else Vector((-40.0 * d[0], y, a))
    hit = surfaces[surf].ray_cast(org, dv)
    if hit[0] is None:
        raise SystemExit("stud miss on %s at %s %s" % (surf, a, y))
    n = hit[1] if hit[1].dot(dv) < 0.0 else -hit[1]
    u = n.cross(Vector((0.13, 1.0, 0.07))).normalized()
    v = n.cross(u)

    def disc(rr, hi, lo):
        pts = []
        for k in range(sides):
            t = 2.0 * math.pi * k / sides
            e = u * math.cos(t) + v * math.sin(t)
            pts += [tuple(hit[0] + e * rr + n * hi), tuple(hit[0] + e * rr - n * lo)]
        return pts
    hull("stud", disc(r, 0.035, 0.05), col, part=part, bevel=0.0)
    if rim:
        hull("studr", disc(r * 0.55, 0.06, 0.02), rim, part=part, bevel=0.0)


JAVELIN_HOLES = False  # (the Developer 2026-11-06: "remove all the holes for now (they are the javelin system which shoots out spikes to defend the TSA)": the places kept, for when the javelins come)
LT = "lt"   # the plates
FR = "fr"   # the bare frame
GR = "groove"
OR = "red"  # the orange panels

# --- ROUND 2: traced part by part off the Developer's exploded model (art-inbox/a10/a10mech_fulltriangle_notex_exploded.fbx)
# --- TORSO: a V of two heavy plates for a prow, two long rounded rails running back from it, a deck between them with a
# round hatch and bolts, the radiator grilles on its back, a rounded belly over the waist ------------------------------
hull("belly", T(secz(-2.0, -1.45, 1.45, 13.35, 14.8, 0.3) + secz(-0.4, -2.0, 2.0, 12.95, 15.1, 0.4) + secz(1.3, -2.0, 2.0, 12.95, 15.2, 0.5) + secz(2.75, -1.7, 1.7, 13.95, 15.05, 0.4)), LT, bevel=0.06)
for sx in (-1, 1):
    def V(pts):
        return T([(sx * x, y, z) for (x, y, z) in pts])
    # the V's arm: a thick chamfered plate from the prow's centre out and back to the shoulder
    hull("varm%d" % sx, V([(0.0, 13.62, -3.25), (0.0, 14.72, -3.25), (0.0, 13.35, -2.05), (0.0, 15.05, -2.05),
                          (1.2, 13.55, -3.2), (1.2, 14.82, -3.2), (2.3, 13.5, -1.75), (2.3, 14.95, -1.75), (2.3, 13.4, 0.1), (2.3, 15.15, 0.1), (0.95, 13.3, -1.1), (0.95, 15.1, -1.1)]), LT, bevel=0.06)
    for (ux, uy) in ((0.45, 14.45), (0.45, 13.85), (1.35, 14.5), (1.35, 13.8), (2.05, 14.6), (2.05, 13.7)):
        stud("varm%d" % sx, sx * ux, uy - 10.95, r=0.09, col="slot", sides=6)
    stud("varm%d" % sx, sx * 1.7, 14.15 - 10.95, r=0.17, col="slot", rim="intake", sides=8)
    # the rail along the hull's side, rounded, its outside flush to the shoulder's
    hull("rail%d" % sx, V(secz(-0.4, 1.5, 2.25, 14.2, 15.75, 0.25) + secz(0.2, 1.4, 2.25, 13.65, 16.15, 0.3) + secz(2.35, 1.4, 2.25, 13.65, 16.2, 0.34) + secz(2.78, 1.55, 2.12, 14.0, 15.9, 0.25)), LT, bevel=0.05)
hull("deck", T(secz(-0.3, -1.5, 1.5, 15.05, 15.45, 0.05) + secz(2.72, -1.5, 1.5, 15.05, 15.45, 0.05)), LT, bevel=0.0)
hull("deckr", T(cbox(-1.05, 1.05, 15.42, 15.72, 1.55, 2.5, 0.08)), LT, bevel=0.03)  # (the raised block at its back, a slit behind)
hull("decks", T(cbox(-0.95, 0.95, 15.43, 15.5, 1.25, 1.45, 0.0)), "slot", bevel=0.0)
prism("dhat", (0.0, 15.47 - 10.95, 0.75), 0.42, 0.08, "y", FR, sides=12, bevel=0.0)
for (ux, uz) in ((-0.95, 1.3), (0.95, 1.3), (-0.95, 2.0), (0.95, 2.0), (-0.5, 0.75), (0.5, 0.75)):
    if JAVELIN_HOLES:
        prism("dbolt", (ux, 15.3 - 10.95, uz), 0.09, 0.07, "y", GR, sides=6, bevel=0.0)
# the two radiator grilles on its back, teeth in each
for gy, gw in ((14.6, 1.3), (13.75, 1.05)):
    hull("gfr", T(cbox(-gw - 0.14, gw + 0.14, gy - 0.32, gy + 0.32, 2.65, 2.9, 0.05)), LT, bevel=0.0)
    hull("gin", T(cbox(-gw, gw, gy - 0.2, gy + 0.2, 2.88, 2.92, 0.0)), "slot", bevel=0.0)
    for t in range(9):
        tx = -gw + (t + 0.5) * 2.0 * gw / 9
        hull("gth", T(cbox(tx - 0.05, tx + 0.05, gy - 0.12, gy + 0.12, 2.88, 2.96, 0.0)), FR, bevel=0.0)
# the waist: bare frame; the armoured bar under the chest with its capped forked hose; the neck
hull("waist", T(secz(-0.9, -1.0, 1.0, 11.5, 13.2, 0.2) + secz(1.1, -1.0, 1.0, 11.5, 13.2, 0.2)), FR, bevel=0.04)
prism("hbar", (0.0, 12.9 - 10.95, -1.55), 0.16, 2.0, "x", GR, sides=8)
for sx in (-1, 1):
    prism("hbc%d" % sx, (sx * 0.42, 12.9 - 10.95, -1.55), 0.25, 0.36, "x", "hazard", sides=8)
    prism("hbe%d" % sx, (sx * 1.0, 12.9 - 10.95, -1.55), 0.2, 0.14, "x", FR, sides=8, bevel=0.0)
# (the forked hose under the prow, one side only, the exploded model's)
def tube(a, b, r, col, sides=8):
    d = (Vector(b) - Vector(a)).normalized()
    u = d.cross(Vector((0.1, 1.0, 0.05))).normalized()
    v = d.cross(u)
    pts = []
    for j in range(sides):
        t = 2.0 * math.pi * j / sides
        e = u * (r * math.cos(t)) + v * (r * math.sin(t))
        pts += [tuple(Vector(a) + e), tuple(Vector(b) + e)]
    hull("tube", T(pts), col, bevel=0.0)


tube((0.1, 12.95, 0.3), (1.65, 12.72, -3.0), 0.25, FR)
tube((0.45, 12.9, -0.55), (1.0, 12.72, -2.7), 0.18, GR)
tube((1.6, 12.72, -2.9), (1.68, 12.72, -3.25), 0.3, LT)
prism("neck", (0.0, 15.35 - 10.95, -0.35), 0.52, 0.5, "y", FR, sides=10)

# --- HEAD (joint at the origin): the long sloping hood with a slit on its brow, a V faceplate beneath, ear discs, two
# spikes raking back --------------------------------------------------------------------------------------------------
hull("hood", [(s * x, y, z) for s in (-1, 1) for (x, y, z) in ((0.32, 0.4, -2.15), (0.62, 0.42, -1.25), (0.88, 0.48, -0.25), (0.72, 0.55, 0.95), (0.3, 0.72, -1.72), (0.55, 1.15, -0.75), (0.6, 1.32, 0.2), (0.42, 1.1, 1.05))], LT, part="head", bevel=0.04)
hull("hslit", cbox(-0.2, 0.2, 1.08, 1.27, -0.62, -0.25, 0.0), "slot", part="head", bevel=0.0)
hull("hface", [(s_ * x, y, z) for s_ in (-1, 1) for (x, y, z) in ((0.18, -0.42, -1.72), (0.52, 0.1, -1.8), (0.82, 0.1, -0.5), (0.6, -0.42, -0.8), (0.75, -0.12, 0.4), (0.76, 0.1, 0.6))], LT, part="head", bevel=0.03)
hull("hvis", [(s_ * x, y, z) for s_ in (-1, 1) for (x, y, z) in ((0.3, 0.08, -1.78), (0.3, 0.45, -1.72), (0.62, 0.08, -1.45), (0.62, 0.45, -1.3), (0.72, 0.08, -0.4), (0.72, 0.45, -0.3))], FR, part="head", bevel=0.0)
hull("hbck", [(s_ * x, y, z) for s_ in (-1, 1) for (x, y, z) in ((0.48, -0.35, 0.45), (0.5, 0.55, 0.85), (0.42, -0.35, 0.8), (0.4, 0.5, 1.08))], LT, part="head", bevel=0.03)
for sx in (-1, 1):
    # the eye under the hood's lip, the cheek's V
    hull("heye%d" % sx, [(sx * x, y, z) for (x, y, z) in ((0.1, 0.22, -1.88), (0.55, 0.3, -1.68), (0.1, 0.36, -1.92), (0.57, 0.4, -1.65), (0.3, 0.3, -1.6))], OR, part="head", bevel=0.0)
    hull("hbld%d" % sx, [(sx * x, y, z) for (x, y, z) in ((0.72, 0.55, -0.85), (0.72, 0.95, -0.7), (0.72, 0.55, 0.65), (0.66, 0.95, 0.6), (0.86, 0.62, -0.65), (0.86, 0.85, -0.55), (0.86, 0.62, 0.5), (0.8, 0.85, 0.45))], LT, part="head", bevel=0.0)
    prism("hear%d" % sx, (sx * 0.8, 0.12, 0.05), 0.34, 0.2, "x", LT, part="head", sides=10, bevel=0.0)
    prism("hea2%d" % sx, (sx * 0.9, 0.12, 0.05), 0.17, 0.06, "x", GR, part="head", sides=8, bevel=0.0)

# --- SHOULDERS, in the torso frame, written about the shoulder joint: the tall body against the hull, the drum riding on
# its back, the wing over the open gun bay, the outer cheek hanging from the wing. The bay is open below and behind: the gun
# swings down and right round on its trunnion (MechV3.set_a10_guns) ---------------------------------------------------------
GUN_X, GUN_Y, GUN_Z = 7.2, 15.85, -0.95  # the trunnion (x mirrored, world height)
for k, sx in (("l", -1), ("r", 1)):
    pd = "pad" + k

    def M(pts):
        return T([(sx * x, y, z) for (x, y, z) in pts])

    # the body
    hull("hous" + k, M(secz(-1.15, 2.7, 5.95, 14.85, 16.7, 0.32) + secz(-0.35, 2.3, 6.15, 14.3, 17.05, 0.36) + secz(3.0, 2.3, 6.15, 14.15, 17.05, 0.36) + secz(3.85, 2.75, 5.9, 14.6, 16.75, 0.32)), LT, part=pd, bevel=0.06)
    hull("houd" + k, M(secz(0.4, 2.3, 4.9, 13.8, 14.8, 0.28) + secz(3.7, 2.55, 5.0, 13.8, 14.8, 0.3)), LT, part=pd, bevel=0.05)
    hull("hour" + k, M(cbox(2.95, 5.6, 14.75, 16.45, 3.72, 3.98, 0.14)), LT, part=pd, bevel=0.03)
    # the stepped panel on its face: the broad upper, the narrower step below it; the orange tell-tale; the dark lip under
    hull("houl" + k, M(cbox(2.95, 5.75, 15.35, 16.55, -1.26, -0.9, 0.12)), LT, part=pd, bevel=0.03)
    hull("hou2" + k, M(cbox(3.3, 5.15, 14.75, 15.4, -1.22, -0.8, 0.1)), LT, part=pd, bevel=0.03)
    hull("houo" + k, M([(x, y, -1.31) for (x, y) in ((3.6, 15.7), (5.1, 15.7), (5.4, 15.93), (5.1, 16.16), (3.6, 16.16), (3.3, 15.93))] + [(x, y, -1.2) for (x, y) in ((3.6, 15.7), (5.1, 15.7), (5.1, 16.16), (3.6, 16.16))]), OR, part=pd, bevel=0.0)
    hull("houb" + k, M(cbox(3.5, 4.95, 14.42, 14.72, -1.05, -0.65, 0.05)), FR, part=pd, bevel=0.0)
    # the bay's inner wall (dark, the trunnion's seat) and the trunnion
    hull("bayw" + k, M(cbox(6.12, 6.22, 14.7, 16.85, -0.6, 3.2, 0.0)), FR, part=pd, bevel=0.0)
    prism("truc" + k, (sx * 6.34, GUN_Y - 10.95, GUN_Z), 0.72, 0.4, "x", FR, part=pd, sides=14, bevel=0.02)
    # THE AMMO DRUM on the body's back, a slatted round face, cradled between two cheeks
    DX, DY = 3.95, 17.7

    def drum(nm, z0, z1, r, col, r1=None):
        pts = []
        for j in range(16):
            t = 2.0 * math.pi * (j + 0.5) / 16
            pts.append((DX + r * math.cos(t), DY + r * math.sin(t), z0))
            pts.append((DX + (r1 or r) * math.cos(t), DY + (r1 or r) * math.sin(t), z1))
        hull(nm + k, M(pts), col, part="drum" + k, bevel=0.0)
    drum("dcap", -1.1, -0.6, 1.0, LT, 1.25)
    z = -0.6
    for j, zz in enumerate((-0.2, 0.6, 1.4, 2.2, 2.8)):
        drum("dband%d" % j, z, zz - 0.09, 1.28, LT)
        drum("dgap%d" % j, zz - 0.09, zz + 0.02, 1.17, GR)
        z = zz + 0.02
    drum("dtail", z, 3.5, 1.25, LT, 0.9)
    drum("dface", -1.18, -1.05, 0.86, GR)
    s2 = 0.7071
    bar = [(DX + a * s2 + b * s2, DY - a * s2 + b * s2, zz) for a in (-0.95, 0.95) for b in (-0.17, 0.17) for zz in (-1.26, -1.1)]
    hull("dbar" + k, M(bar), LT, part="drum" + k, bevel=0.0)
    hull("sadd" + k, M(cbox(2.85, 5.05, 16.95, 17.05, -0.85, 3.0, 0.0)), FR, part=pd, bevel=0.0)
    for cx0, cx1, tx0, tx1 in ((2.5, 2.98, 2.5, 2.78), (4.92, 5.45, 5.15, 5.45)):
        hull("crad%d" % int(cx0) + k, M([(x, 16.9, z) for x in (cx0, cx1) for z in (-1.0, 3.0)] + [(x, 17.75, z) for x in (tx0, tx1) for z in (-0.65, 2.65)]), LT, part=pd, bevel=0.03)
    # the wing, rising from the body out over the bay; the outer cheek hanging from it, its flank's four dimples
    hull("wfil" + k, M(cbox(5.35, 6.2, 16.85, 17.7, -0.75, 3.1, 0.1)), LT, part=pd, bevel=0.03)
    hull("wing" + k, M([(6.0, 16.9, -0.85), (6.0, 17.6, -0.7), (6.0, 16.9, 3.15), (6.0, 17.6, 3.15), (8.95, 16.95, -1.25), (8.95, 17.55, -1.05), (8.95, 16.95, 3.3), (8.95, 17.55, 3.2), (7.6, 16.9, -1.35), (7.6, 17.6, -1.2)]), LT, part=pd, bevel=0.05)
    hull("wtir" + k, M([(6.3, 17.55, -0.35), (6.3, 18.1, -0.05), (6.3, 17.55, 3.05), (6.3, 18.1, 2.85), (8.7, 17.55, -0.8), (8.7, 18.05, -0.45), (8.7, 17.55, 3.1), (8.7, 18.05, 2.9)]), LT, part=pd, bevel=0.05)
    hull("wbot" + k, M([(6.9, 18.05, 0.55), (6.9, 18.45, 0.8), (6.9, 18.05, 2.75), (6.9, 18.5, 2.55), (8.4, 18.05, 0.25), (8.4, 18.95, 0.85), (8.4, 18.05, 2.8), (8.4, 18.95, 2.45)]), LT, part=pd, bevel=0.05)
    hull("cheek" + k, M([(8.0, 15.0, -0.95), (8.0, 17.25, -1.25), (8.0, 14.45, 0.2), (8.0, 14.45, 3.1), (8.0, 17.25, 3.3), (8.95, 15.25, -0.65), (8.95, 17.0, -1.0), (8.95, 14.8, 0.35), (8.95, 14.85, 3.0), (8.95, 17.0, 3.1)]), LT, part=pd, bevel=0.06)
    for (uz, uy) in ((1.2, 15.55), (2.2, 15.55), (1.2, 16.45), (2.2, 16.45)):
        stud("cheek" + k, uz, uy - 10.95, r=0.23, part=pd, col="slot", d=(-sx, 0, 0), rim="intake", sides=10)

    # --- THE GUN (origin the trunnion; pitches about x: forward, down, right round behind it) ------------------------
    gp = "gun" + k
    prism("ghub" + k, (0.0, 0.0, 0.0), 0.98, 1.42, "x", FR, part=gp, sides=16, bevel=0.1)
    prism("ghb2" + k, (0.0, 0.0, 0.0), 0.68, 1.5, "x", GR, part=gp, sides=12, bevel=0.0)
    pts = []
    for j in range(14):
        t = 2.0 * math.pi * (j + 0.5) / 14
        pts += [(0.8 * math.cos(t), 0.8 * math.sin(t), -0.55), (0.66 * math.cos(t), 0.66 * math.sin(t), -1.75)]
    hull("gmnt" + k, pts, FR, part=gp, bevel=0.0)
    prism("gfl1" + k, (0.0, 0.0, -1.1), 0.84, 0.16, "z", GR, part=gp, sides=14, bevel=0.0)
    prism("gfl2" + k, (0.0, 0.0, -1.85), 0.7, 0.22, "z", GR, part=gp, sides=14, bevel=0.0)
    for b in range(6):
        t = 2.0 * math.pi * (b + 0.5) / 6
        prism("gb%d" % b + k, (0.4 * math.cos(t), 0.4 * math.sin(t), -4.35), 0.13, 4.9, "z", FR, part="bar" + k, sides=6, bevel=0.0)
    prism("gaxl" + k, (0.0, 0.0, -4.35), 0.2, 4.9, "z", GR, part="bar" + k, sides=8, bevel=0.0)
    prism("gmid" + k, (0.0, 0.0, -4.7), 0.58, 0.14, "z", FR, part="bar" + k, sides=12, bevel=0.0)
    prism("gmuz" + k, (0.0, 0.0, -6.75), 0.6, 0.3, "z", FR, part="bar" + k, sides=12, bevel=0.0)
    for b in range(6):  # (the six bores in the muzzle disc)
        t = 2.0 * math.pi * (b + 0.5) / 6
        prism("gbr%d" % b + k, (0.4 * math.cos(t), 0.4 * math.sin(t), -6.91), 0.09, 0.03, "z", "slot", part="bar" + k, sides=6, bevel=0.0)

    # --- ARM (origin the shoulder): the crescent cap under the shoulder, a tapered upper with a stripe down it ----------
    ar = "arm" + k
    fo = "fore" + k
    prism("ajnt" + k, (0.0, 0.0, 0.0), 0.8, 1.5, "x", FR, part=ar, sides=12)
    hull("acap" + k, [(a, y, z) for a in (-1.1, 1.1) for (y, z) in ((-0.25, -0.95), (-0.25, 0.95), (-0.72, -0.7), (-0.72, 0.7))] + [(a, -0.4, 0.0) for a in (-1.15, 1.15)], LT, part=ar, bevel=0.04)
    hull("ashf" + k, cbox(-0.55, 0.55, -3.6, -0.5, -0.6, 0.6, 0.12), FR, part=ar, bevel=0.03)
    hull("aupr" + k, ring(-0.7, 0.72, -0.62, 0.62, 0.15) + ring(-2.15, 1.0, -0.92, 0.95, 0.25), LT, part=ar, bevel=0.04)
    hull("astr" + k, cbox(-0.24, 0.24, -1.95, -0.85, -0.95, -0.62, 0.0), LT, part=ar, bevel=0.0)
    prism("aelb" + k, (0.0, -3.4, 0.0), 0.68, 1.3, "x", GR, part=ar, sides=12)

    # --- FOREARM (origin the elbow): the bracer, banded at the top, the stepped panels and raised oblong on its outside, the
    # flat inside, the deep cuff -----------------------------------------------------------------------------------------
    hull("fmain" + k, ring(1.3, 1.0, -1.0, 1.05, 0.45, sx * 0.05) + ring(-2.2, 1.1, -1.2, 1.25, 0.5, sx * 0.1), LT, part=fo, bevel=0.05)
    hull("fbnd" + k, ring(1.35, 1.12, -1.12, 1.18, 0.42, sx * 0.05) + ring(0.8, 1.14, -1.15, 1.2, 0.42, sx * 0.05), LT, part=fo, bevel=0.03)
    hull("fcuff" + k, ring(-2.15, 1.26, -1.36, 1.4, 0.42, sx * 0.1) + ring(-2.95, 1.1, -1.22, 1.26, 0.38, sx * 0.1), LT, part=fo, bevel=0.04)
    hull("fsid" + k, [(sx * x, y, z) for (x, y, z) in ((1.05, 0.7, -0.9), (1.05, 0.7, 1.0), (1.1, -2.1, -1.05), (1.1, -2.1, 1.1), (1.34, 0.5, -0.7), (1.34, 0.5, 0.8), (1.4, -1.95, -0.85), (1.4, -1.95, 0.9))], LT, part=fo, bevel=0.03)
    hull("fsi2" + k, [(sx * x, y, z) for (x, y, z) in ((1.34, 0.45, -0.1), (1.34, 0.45, 0.72), (1.38, -0.6, -0.1), (1.38, -0.6, 0.8), (1.44, 0.35, 0.0), (1.44, 0.35, 0.62), (1.46, -0.5, 0.0), (1.46, -0.5, 0.7))], LT, part=fo, bevel=0.0)
    hull("fobl" + k, [(sx * x, y, z) for (x, y, z) in ((1.38, -0.75, -0.42), (1.38, -0.75, 0.42), (1.4, -1.8, -0.5), (1.4, -1.8, 0.5), (1.52, -0.88, -0.3), (1.52, -0.88, 0.3), (1.54, -1.68, -0.38), (1.54, -1.68, 0.38))], LT, part=fo, bevel=0.0)
    hull("fobd" + k, [(sx * x, y, z) for (x, y, z) in ((1.52, -1.0, -0.17), (1.52, -1.0, 0.17), (1.54, -1.55, -0.22), (1.54, -1.55, 0.22), (1.56, -1.05, -0.12), (1.56, -1.05, 0.12), (1.58, -1.5, -0.16), (1.58, -1.5, 0.16))], "slot", part=fo, bevel=0.0)
    prism("fwr" + k, (0.0, -3.1, 0.0), 0.6, 0.7, "y", FR, part=fo, sides=10)

    # --- HAND and the fist: big blunt mitts ----------------------------------------------------------------------------
    for hp in ("hand" + k, "fist" + k):
        hull("palm" + hp, cbox(-0.48, 0.48, -0.45, 0.42, -0.4, 0.42, 0.1), FR, part=hp, bevel=0.03)
        for f in range(4):
            fx = -0.36 + f * 0.24
            hull("fng%d" % f + hp, cbox(fx - 0.11, fx + 0.11, -0.9, -0.4, -0.62, -0.05, 0.05), GR, part=hp, bevel=0.0)
            hull("fnk%d" % f + hp, cbox(fx - 0.11, fx + 0.11, -0.75, -0.42, -0.42, 0.42, 0.04), FR, part=hp, bevel=0.0)
        hull("thb" + hp, [(sx * -x, y, z) for (x, y, z) in cbox(0.42, 0.68, -0.6, 0.12, -0.5, 0.05, 0.05)], GR, part=hp, bevel=0.0)

    # --- THIGH (origin the hip joint): a great egg of armour, swelling backward, a hood over the front's raised eye plate
    # with its five pips, a slot each side of it; bare frame to the knee, a pair of ribbed hoses behind ---------------------
    th = "thigh" + k
    ox = sx * 0.12
    hull("tegg" + k, ring(2.3, 0.85, -0.45, 1.9, 0.28, ox) + ring(1.75, 1.3, -1.05, 2.8, 0.42, ox) + ring(0.75, 1.6, -1.45, 3.2, 0.55, ox) + ring(-0.35, 1.64, -1.5, 3.05, 0.6, ox)
         + ring(-1.25, 1.42, -1.25, 2.45, 0.55, ox) + ring(-2.05, 0.95, -0.55, 1.5, 0.35, ox), LT, part=th, bevel=0.04)
    # (the rear's seam down the egg)
    hull("tsm" + k, [(ox + a, y, z) for a in (-0.03, 0.03) for (y, z) in ((2.25, 1.95), (1.75, 2.85), (0.75, 3.25), (-0.35, 3.1), (-1.25, 2.5), (-1.95, 1.6))], GR, part=th, bevel=0.0)
    # the hood
    hull("thod" + k, [(ox + a, y, z) for a in (-1.25, 1.25) for (y, z) in ((1.55, -1.55), (1.92, -1.52), (2.2, -0.8), (2.15, -0.1), (1.7, -0.8))], LT, part=th, bevel=0.04)
    hull("tvnt" + k, [(ox + a, y, z) for a in (-0.72, 0.72) for (y, z) in ((1.5, -1.28), (1.56, -1.5), (1.5, -1.05))], "slot", part=th, bevel=0.0)
    # the eye plate, its pips
    hull("teye" + k, [(ox + x, y, -1.6 + zz) for zz in (0.0, 0.4) for (x, y) in ((-0.75, 1.22), (0.75, 1.22), (1.2, 0.65), (1.2, -0.75), (0.75, -1.28), (-0.75, -1.28), (-1.2, -0.75), (-1.2, 0.65))], LT, part=th, bevel=0.03)
    for (ux, uy) in ((-0.62, 0.65), (0.62, 0.65), (0.0, -0.02), (-0.62, -0.7), (0.62, -0.7)):
        stud("teye" + k, ox + ux, uy, r=0.21, part=th, col="slot", rim="intake", sides=10)
    # the slots beside it: orange on the outside, dark on the inside
    for s3, cl in ((1, OR), (-1, "slot")):
        hull("tslt%d" % s3 + k, [(ox + sx * s3 * x, y, z) for (x, y, z) in ((1.32, 0.62, -1.2), (1.32, -0.5, -1.2), (1.46, 0.5, -0.85), (1.46, -0.42, -0.85), (1.36, 0.45, -1.28), (1.36, -0.35, -1.28))], cl, part=th, bevel=0.0)
    # the jump unit's mount on the cheek (the Developer 2026-11-07: "try mounting it on the buttcheek area of the mech, will help stop it clipping into
    # the thigh"): a short stub out of the back of the egg; the pod rides with the thigh (MechV3.A10_CHEEK)
    hull("tmnt" + k, [(ox + a_, y, z) for a_ in (-0.95, 0.95) for (y, z) in ((1.75, 2.4), (0.25, 2.8), (1.5, 3.85), (0.55, 3.85))], LT, part=th, bevel=0.04)
    hull("tmn2" + k, cbox(ox - 0.6, ox + 0.6, 0.65, 1.4, 3.7, 4.55, 0.08), FR, part=th, bevel=0.03)
    # the frame
    hull("tcore" + k, cbox(-0.82, 0.82, -4.75, -1.4, -0.8, 1.05, 0.16), FR, part=th, bevel=0.03)
    prism("tdrum" + k, (0.0, -3.0, 0.15), 1.32, 2.5, "x", LT, part=th, sides=14)
    # the two ribbed hoses
    for hs_ in (-0.32, 0.32):
        prism("thco" + k, (hs_, -3.15, 2.2), 0.15, 2.75, "y", GR, part=th, sides=6, bevel=0.0)
        for h in range(8):
            prism("thos" + k, (hs_, -1.95 - h * 0.34, 2.15 + 0.1 * math.sin(h * 0.45)), 0.32, 0.26, "y", GR, part=th, sides=8, bevel=0.0)

    # --- SHIN (origin the knee): the stepped knee column rising before the thigh (six pips), the broad chin below, the bolt
    # on the knee's side, the swelling calf with the pentagon shield on its flank, the long plate falling to the ankle ------
    sh = "shin" + k
    prism("skne" + k, (0.0, 0.0, 0.0), 0.92, 1.75, "x", GR, part=sh, sides=12)
    # (the round bolt on the back of the calf, facing rearward)
    prism("sbolt" + k, (0.0, -0.1, 3.52), 0.5, 0.12, "z", LT, part=sh, sides=12, bevel=0.0)
    if JAVELIN_HOLES:
        prism("sbol2" + k, (0.0, -0.1, 3.59), 0.24, 0.06, "z", GR, part=sh, sides=8, bevel=0.0)
    hull("score" + k, cbox(-0.82, 0.82, -4.5, 0.0, -0.85, 1.0, 0.14), FR, part=sh, bevel=0.03)
    hull("sknt" + k, [(a, y, z) for a in (-0.85, 0.85) for (y, z) in ((3.05, -1.25), (2.78, -0.6), (2.05, -1.72), (2.05, -0.6))] + [(a, 2.1, -1.5) for a in (-1.0, 1.0)], LT, part=sh, bevel=0.04)
    hull("sknc" + k, [(a, y, z) for a in (-0.96, 0.96) for (y, z) in ((2.15, -1.86), (2.15, -0.7), (0.1, -2.02), (0.1, -0.75))] + [(a, 0.8, -1.5) for a in (-1.12, 1.12)], LT, part=sh, bevel=0.05)
    for (ux, uy) in ((-0.42, 1.75), (0.42, 1.75), (-0.42, 1.2), (0.42, 1.2), (-0.42, 0.65), (0.42, 0.65)):
        stud("sknc" + k, ux, uy, r=0.13, part=sh, col="slot", rim="intake", sides=8)
    hull("sgua" + k, [(a, y, z) for a in (-1.34, 1.34) for (y, z) in ((0.45, -2.3), (0.45, -0.6))] + [(a, -1.0, z) for a in (-0.98, 0.98) for z in (-1.1, -0.5)], LT, part=sh, bevel=0.05)
    for (ux, uy) in ((-0.42, -0.3), (0.42, -0.3), (-0.42, 0.2), (0.42, 0.2)):
        stud("sgua" + k, ux, uy, r=0.1, part=sh, col="slot", sides=6)
    hull("scalf" + k, ring(0.75, 1.48, -1.0, 2.9, 0.45) + ring(0.15, 1.6, -1.1, 3.3, 0.55) + ring(-1.75, 1.5, -0.85, 3.1, 0.55) + ring(-2.5, 1.18, -0.7, 2.25, 0.35), LT, part=sh, bevel=0.05)
    hull("slow" + k, ring(-2.3, 1.22, -0.75, 2.2, 0.32) + ring(-4.25, 0.9, -0.5, 1.35, 0.26), LT, part=sh, bevel=0.05)
    hull("sfrt" + k, [(a, y, z) for (a, y, z) in ((-1.0, -0.8, -1.22), (1.0, -0.8, -1.22), (-1.0, -0.8, -0.9), (1.0, -0.8, -0.9), (-0.8, -4.3, -0.62), (0.8, -4.3, -0.62), (-0.8, -4.3, -0.4), (0.8, -4.3, -0.4))], LT, part=sh, bevel=0.03)
    hull("spnl" + k, [(sx * x, y, z) for (x, y, z) in ((1.52, 0.5, 0.35), (1.52, 0.5, 3.0), (1.52, -1.0, 0.35), (1.52, -1.0, 3.0), (1.52, -1.75, 1.65), (1.7, 0.36, 0.55), (1.7, 0.36, 2.8), (1.7, -0.9, 0.55), (1.7, -0.9, 2.8), (1.7, -1.5, 1.68))], LT, part=sh, bevel=0.0)
    for (uz, uy) in ((1.1, -0.05), (2.25, -0.05), (1.68, -0.55)):
        stud("spnl" + k, uz, uy, r=0.13, part=sh, col="slot", d=(-sx, 0, 0), rim="intake", sides=8)
    hull("sfin" + k, [(sx * x, y, z) for (x, y, z) in ((1.25, -0.3, -1.08), (1.25, -2.7, -0.7), (1.25, -0.3, -0.25), (1.25, -2.7, -0.1), (1.78, -0.75, -0.7), (1.78, -2.1, -0.55), (1.78, -0.75, -0.25), (1.78, -2.1, -0.15))], LT, part=sh, bevel=0.03)

    # --- FOOT (origin the ankle, the sole at y -1.2): the great toe wedge with its A-frame and dark inset, two capsule lobes
    # splayed out behind, each dimpled -------------------------------------------------------------------------------------
    ft = "foot" + k
    hull("fbrg" + k, cbox(-0.5, 0.5, -1.2, 0.1, 0.5, 2.1, 0.1), FR, part=ft, bevel=0.03)
    hull("fank" + k, cbox(-0.85, 0.85, -0.85, 0.75, -0.85, 0.85, 0.14), FR, part=ft, bevel=0.03)
    hull("ftoe" + k, [(a * 1.0, -1.2, -2.95) for a in (-1, 1)] + [(a * 1.0, -1.0, -2.95) for a in (-1, 1)] + [(a * 1.4, -1.2, -0.45) for a in (-1, 1)] + [(a * 1.4, -0.65, -0.45) for a in (-1, 1)] + [(a * 0.85, 0.9, -0.95) for a in (-1, 1)] + [(a * 0.85, 0.9, -0.5) for a in (-1, 1)] + [(a * 0.95, 0.1, -1.7) for a in (-1, 1)], LT, part=ft, bevel=0.05)
    hull("fstr" + k, cbox(-1.32, 1.32, 0.12, 0.98, -1.2, -0.55, 0.1), LT, part=ft, bevel=0.04)
    hull("ftoi" + k, [(a * 0.55, y, z) for a in (-1, 1) for (y, z) in ((-0.42, -1.45), (-0.8, -2.2), (-0.34, -1.25), (-0.72, -2.28))], GR, part=ft, bevel=0.0)
    for s3 in (-1, 1):
        hull("ftrl%d" % s3 + k, [(s3 * x, y, z) for (x, y, z) in ((0.82, 0.3, -1.0), (1.18, 0.3, -0.95), (0.82, -0.85, -2.45), (1.12, -0.85, -2.45), (0.82, -0.62, -2.5), (1.12, -0.62, -2.5), (0.82, -0.1, -1.1), (1.18, -0.2, -0.95))], LT, part=ft, bevel=0.0)
        hull("flob%d" % s3 + k, [(s3 * x, y, z) for (x, y, z) in ((0.2, -1.2, 0.2), (1.35, -1.2, 0.2), (0.4, -1.2, 3.4), (1.75, -1.2, 3.3), (0.2, 0.95, 0.45), (1.28, 0.95, 0.45), (0.42, 1.2, 2.75), (1.55, 1.2, 2.65), (0.48, 0.4, 3.45), (1.7, 0.4, 3.4))], LT, part=ft, bevel=0.06)
        for zz in (1.0, 1.85):
            if JAVELIN_HOLES:
                prism("flod%d" % s3 + k, (s3 * 0.82, 0.21, zz), 0.14, 0.05, "y", "slot", part=ft, sides=8, bevel=0.0)

# --- GIRDLE (the hips frame: the node at the origin, the hip joints at (+-2.5, -0.3, 0)) -------------------
hull("pelv", ring(1.85, 0.95, -0.8, 0.9, 0.25) + ring(0.6, 1.02, -0.95, 1.1, 0.3) + ring(-0.65, 1.0, -0.95, 1.05, 0.3) + ring(-1.25, 0.65, -0.6, 0.65, 0.15), FR, part="hips", bevel=0.04)
prism("hbarx", (0.0, -0.3, 0.0), 0.72, 2.7, "x", GR, part="hips", sides=10)
for sx in (-1, 1):
    # the tow ring on the belt
    prism("hring%d" % sx, (sx * 0.98, -1.12, -0.05), 0.3, 0.14, "x", FR, part="hips", sides=10, bevel=0.0)
# (the front plate in its own frame: pivot (0, 0.3, -1.3) on the hips): the upper hexagon block, two pips; the lower belt, one
hull("hipf1", [(-0.95, 1.25, 0.15), (0.95, 1.25, 0.15), (-0.72, 1.3, -0.25), (0.72, 1.3, -0.25), (-1.05, 0.55, 0.1), (1.05, 0.55, 0.1), (-0.72, 0.4, -0.48), (0.72, 0.4, -0.48), (-0.62, -0.45, -0.42), (0.62, -0.45, -0.42), (-0.82, -0.45, 0.1), (0.82, -0.45, 0.1)], LT, part="hipf", bevel=0.05)
hull("hipf2", cbox(-0.95, 0.95, -1.45, -0.42, -0.5, 0.25, 0.16), LT, part="hipf", bevel=0.05)
for sx in (-1, 1):
    stud("hipf1", sx * 0.25, -0.05, r=0.11, part="hipf", col="slot", rim="intake", sides=8)
stud("hipf2", 0.0, -0.9, r=0.13, part="hipf", col="slot", rim="intake", sides=8)
hull("hkeel", [(a, y, z) for a in (-0.55, 0.55) for (y, z) in ((-0.75, 0.55), (-1.3, 0.3), (-1.3, 1.1), (-1.05, 1.95))], FR, part="hips", bevel=0.03)
# (the rear plate: pivot (0, 0.25, 1.05))
hull("hipb1", cbox(-0.95, 0.95, -0.8, 1.0, -0.15, 0.2, 0.15), LT, part="hipb", bevel=0.05)

# (the head wider and the feet broader, as the references: the parts scaled about their joints)
for _p, _k in (("head", (1.25, 0.92, 1.08)), ("footl", (1.05, 1.0, 0.96)), ("footr", (1.05, 1.0, 0.96)), ("arml", (1.0, 0.88, 1.0)), ("armr", (1.0, 0.88, 1.0)), ("forel", (0.88, 0.85, 1.0)), ("forer", (0.88, 0.85, 1.0))):
    for _q in parts[_p]:
        _v = _q["v"]
        for _i in range(len(_v)):
            _v[_i] = round(_v[_i] * _k[_i % 3], 4)
# THE SIZE (the Developer 2026-11-06: "have it about as tall as the intruder, the legs need to be taller"; the Intruder is 25 m):
# everything modelled above at the reference's 19.4 m, then all of it x SIZE_K about its joint, the thighs and shins x LEG_K
# more along their length: the drums' top at 25 m. MechModel.RIG_A10 holds the same numbers. (A10_UNSCALED=1: the references'
# size, for comparing against them.)
SIZE_K = 1.15
LEG_K = 1.243
for _p in ("forel", "forer"):  # (the bracer's mass forward)
    for _q in parts[_p]:
        _v = _q["v"]
        for _i in range(2, len(_v), 3):
            _v[_i] = round(_v[_i] - 0.2, 4)
for _q in parts["hipf"]:  # (the front plate home against the pelvis: no gap, as the exploded model's)
    _v = _q["v"]
    for _i in range(2, len(_v), 3):
        _v[_i] = round(_v[_i] + 0.35, 4)
for _p in ("footl", "footr"):  # (the foot's mass back under the ankle, as the exploded model's)
    for _q in parts[_p]:
        _v = _q["v"]
        for _i in range(2, len(_v), 3):
            _v[_i] = round(_v[_i] + 0.6, 4)
if os.environ.get("A10_UNSCALED", "") != "1":
    for _p in parts:
        _ky = LEG_K if _p.startswith(("thigh", "shin")) else 1.0
        for _q in parts[_p]:
            _v = _q["v"]
            for _i in range(len(_v)):
                _v[_i] = round(_v[_i] * SIZE_K * (_ky if _i % 3 == 1 else 1.0), 4)

# --- Into Blender: one object per (part, colour), Blender's frame (x, -z, y), a material named by its colour key -----
PIVOT = dict(OFFS, head=Vector((0.0, 4.55, -0.35)))  # (MechModel.RIG_A10: sunk between the shoulders)
for _k, _sx in (("r", 1.0), ("l", -1.0)):
    PIVOT["arm" + _k] = Vector((_sx * ARM_X, 3.9, ARM_Z))
    PIVOT["fore" + _k] = PIVOT["fist" + _k] = Vector((_sx * ARM_X, 0.9, ARM_Z))
    PIVOT["hand" + _k] = Vector((_sx * ARM_X, -1.85, ARM_Z))
    PIVOT["thigh" + _k] = Vector((_sx * LEG_X, -0.9, 0.0))
    PIVOT["shin" + _k] = Vector((_sx * LEG_X, -5.3, 0.0))
    PIVOT["foot" + _k] = Vector((_sx * LEG_X, -9.9 + 0.15, 0.0))
    PIVOT["gun" + _k] = Vector((_sx * GUN_X, GUN_Y - 10.95, GUN_Z))
PIVOT.update(hips=Vector((0.0, -0.6, 0.0)), hipf=Vector((0.0, -0.3, -1.3)), hipb=Vector((0.0, -0.35, 1.05)))
sc = bpy.context.scene
COL = {"lt": (0.82, 0.8, 0.74), "dk": (0.12, 0.15, 0.24), "red": (0.85, 0.3, 0.06), "intake": (0.07, 0.08, 0.1),
       "slot": (0.03, 0.03, 0.04), "fr": (0.2, 0.21, 0.23), "groove": (0.08, 0.08, 0.09), "hazard": (0.95, 0.72, 0.1), "ghost": (0.45, 0.45, 0.45)}
mats = {}
tris = 0
for part in parts:
    by_col = {}
    for p in parts[part]:
        by_col.setdefault(p["c"], []).extend(p["v"])
    for col, t in by_col.items():
        me = bpy.data.meshes.new("%s_%s" % (part, col))
        vs = [(t[i], -t[i + 2], t[i + 1]) for i in range(0, len(t), 3)]
        me.from_pydata(vs, [], [(i, i + 2, i + 1) for i in range(0, len(vs), 3)])
        me.validate()
        if col not in mats:
            m = bpy.data.materials.new(col)
            m.diffuse_color = COL[col] + (1.0,)
            mats[col] = m
        me.materials.append(mats[col])
        o = bpy.data.objects.new("%s_%s" % (part, col), me)
        piv = PIVOT.get(part, Vector())
        o.location = (piv.x, -piv.z, piv.y)
        o.color = COL[col] + (1.0,)
        sc.collection.objects.link(o)
        tris += len(vs) // 3
print("A10 TRIS", tris, {p: sum(len(q["v"]) // 9 for q in parts[p]) for p in parts})

# --- Previews first (the fist hidden: it's for a rifle without hands)
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
shots = next((a.split("=", 1)[1] for a in argv if a.startswith("--shots=")), "")
if shots:
    for o in sc.objects:
        if o.name.startswith("fist"):
            o.hide_render = True
    sh_ = sc.display.shading
    sc.render.engine = "BLENDER_WORKBENCH"
    sh_.light = "STUDIO"
    sh_.color_type = "OBJECT"
    sh_.show_cavity = True
    sh_.cavity_type = "WORLD"
    sh_.show_object_outline = True
    sh_.background_type = "VIEWPORT"
    sh_.background_color = (0.55, 0.55, 0.55)
    sc.render.resolution_x, sc.render.resolution_y = 1000, 1000
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.clip_end = 300.0
    os.makedirs(shots, exist_ok=True)
    tgt = Vector((0.0, 0.0, -1.6))
    for view, d, ortho in (("front", (0, 1, 0), True), ("side", (-1, 0, 0), True), ("back", (0, -1, 0), True), ("top", (0, 0.001, 1), True), ("quarter", (-0.65, 0.75, 0.22), False), ("rearq", (0.65, -0.75, 0.3), False)):
        v = Vector(d).normalized()
        cam.location = tgt + v * (60.0 if ortho else 42.0)
        cam.rotation_euler = (tgt - cam.location).to_track_quat("-Z", "Y").to_euler()
        cam.data.type = "ORTHO" if ortho else "PERSP"
        cam.data.ortho_scale = 22.0
        cam.data.lens = 60
        sc.render.filepath = os.path.join(shots, "a10_%s.png" % view)
        bpy.ops.render.render(write_still=True)
    print("A10 SHOTS", shots)
    for o in sc.objects:
        o.hide_render = False

# --- The bake (the Developer 2026-10-14: "have a go at the baked thing"): every part unwrapped into ONE
# shared atlas (automatic: smart UV project, no change to any shape), then baked from the geometry, each
# part on its own (only its own objects visible: a hanging arm leaves no shadow on the chest that would be
# wrong once it moves). R: ambient occlusion within BAKE_AO metres (recesses, grooves, vents, joints dark);
# G: an edge mask off a Bevel node (the plates' real edges, for worn, lighter paint). Written to
# assets/tsf/k89/k89_bake.png; the glb carries the UVs. MechV3 hands it to the armour shader (bake_tex).
# Paint only: the vertex colours (the head's white / navy / amber) and every vertex stay exactly as built.
BAKE = os.environ.get("A10_BAKE", "1") != "0"
if shots and "A10_BAKE" not in os.environ:
    BAKE = False  # (a preview run)
BAKE_RES = int(os.environ.get("A10_BAKE_RES", "2048"))
BAKE_AO = 1.0
# Parts fixed (or nearly) against each other bake each other's shadows too (the Developer 2026-10-14:
# under the pauldrons, the backpack against the shoulders, the hip plates round the pelvis); the limbs
# that swing (arms, legs) still bake alone.
BAKE_GROUPS = [{"torso", "hatch", "head", "padl", "padr", "gunl", "gunr", "druml", "drumr"}, {"hips", "hipf", "hipb"}]
BAKE_SAMPLES = int(os.environ.get("A10_BAKE_SAMPLES", "48"))
if BAKE:
    obs = [o for o in sc.objects if o.type == "MESH"]
    # (the parts are triangle soups, every triangle its own vertices: unwrapped as they are, each triangle
    # is an island. So: a welded stand-in of each is unwrapped and packed, all together, and its UVs copied
    # back onto the original by nearest corner (a Data Transfer); the originals' vertices never change.)
    subs = {}
    for o in obs:
        d = o.copy()
        d.data = o.data.copy()
        sc.collection.objects.link(d)
        wb = bmesh.new()
        wb.from_mesh(d.data)
        bmesh.ops.remove_doubles(wb, verts=wb.verts[:], dist=1e-4)
        wb.to_mesh(d.data)
        wb.free()
        subs[o] = d
    bpy.ops.object.select_all(action="DESELECT")
    for d in subs.values():
        d.select_set(True)
    bpy.context.view_layer.objects.active = list(subs.values())[0]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60.0), island_margin=0.004, area_weight=0.0, scale_to_bounds=False)
    bpy.ops.uv.pack_islands(rotate=True, margin=0.004)
    bpy.ops.object.mode_set(mode="OBJECT")
    from mathutils.kdtree import KDTree
    for o, d in subs.items():
        # (exact, triangle by triangle: each original triangle finds its welded twin by its centre, and
        # each corner takes the twin's UV at the same point; a corner on a UV seam can't pick up the far
        # side's UV)
        wb = bmesh.new()
        wb.from_mesh(d.data)
        wuv = wb.loops.layers.uv.active
        wb.faces.ensure_lookup_table()
        kd = KDTree(len(wb.faces))
        for f in wb.faces:
            kd.insert(f.calc_center_median(), f.index)
        kd.balance()
        ob = bmesh.new()
        ob.from_mesh(o.data)
        ouv = ob.loops.layers.uv.verify()
        for f in ob.faces:
            tw = wb.faces[kd.find(f.calc_center_median())[1]]
            for lo in f.loops:
                best = min(tw.loops, key=lambda lw: (lw.vert.co - lo.vert.co).length_squared)
                lo[ouv].uv = best[wuv].uv
        ob.to_mesh(o.data)
        ob.free()
        wb.free()
    for d in subs.values():
        bpy.data.objects.remove(d, do_unlink=True)
    img = bpy.data.images.new("a10_bake", BAKE_RES, BAKE_RES, alpha=False, float_buffer=False)
    img.generated_color = (1.0, 0.0, 0.0, 1.0)
    img.colorspace_settings.name = "Non-Color"
    for mat in list(mats.values()):
        mat.use_nodes = True
        nt = mat.node_tree
        nt.nodes.clear()
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        emi = nt.nodes.new("ShaderNodeEmission")
        ao = nt.nodes.new("ShaderNodeAmbientOcclusion")
        ao.samples = 16
        ao.inputs["Distance"].default_value = BAKE_AO
        bev = nt.nodes.new("ShaderNodeBevel")
        bev.samples = 8
        bev.inputs["Radius"].default_value = 0.05
        geo = nt.nodes.new("ShaderNodeNewGeometry")
        dot = nt.nodes.new("ShaderNodeVectorMath")
        dot.operation = "DOT_PRODUCT"
        nt.links.new(bev.outputs["Normal"], dot.inputs[0])
        nt.links.new(geo.outputs["Normal"], dot.inputs[1])
        edge = nt.nodes.new("ShaderNodeMapRange")  # (the dot: 0.97 and up (flat, soft creases) -> 0 .. 0.8 (a hard edge) -> 1)
        edge.inputs["From Min"].default_value = 0.97  # (soft facet creases, a loft's rings: no edge)
        edge.inputs["From Max"].default_value = 0.8
        nt.links.new(dot.outputs["Value"], edge.inputs["Value"])
        comb = nt.nodes.new("ShaderNodeCombineColor")
        nt.links.new(ao.outputs["AO"], comb.inputs["Red"])
        nt.links.new(edge.outputs["Result"], comb.inputs["Green"])
        nt.links.new(comb.outputs["Color"], emi.inputs["Color"])
        nt.links.new(emi.outputs["Emission"], out.inputs["Surface"])
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = img
        nt.nodes.active = tex
    sc.render.engine = "CYCLES"
    sc.cycles.samples = BAKE_SAMPLES
    sc.cycles.device = "CPU"
    sc.render.bake.margin = 6
    first = True
    by_part = {}
    for o in obs:
        by_part.setdefault(o.name.split("_")[0], []).append(o)
    for part, its in by_part.items():
        grp = next((g for g in BAKE_GROUPS if part in g), {part})
        for o in obs:
            o.hide_render = o.name.split("_")[0] not in grp
        bpy.ops.object.select_all(action="DESELECT")
        for o in its:
            o.select_set(True)
        bpy.context.view_layer.objects.active = its[0]
        bpy.ops.object.bake(type="EMIT", use_clear=first, margin=6)
        first = False
        print("A10 BAKE: %s (%d objects)" % (part, len(its)))
    for o in obs:
        o.hide_render = False
    img.filepath_raw = os.path.join(os.path.dirname(OUT), "a10_bake.png")
    img.file_format = "PNG"
    img.save()
    print("A10 BAKE: %s (%d px)" % (img.filepath_raw, BAKE_RES))

os.makedirs(os.path.dirname(OUT), exist_ok=True)
SRC = os.path.join(os.path.dirname(OUT), "src")
os.makedirs(SRC, exist_ok=True)
open(os.path.join(SRC, ".gdignore"), "a").close()
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(SRC, "a10_torso.blend"))
for o in list(sc.objects):
    if o.type != "MESH":
        bpy.data.objects.remove(o)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_apply=True, export_normals=True, export_materials="NONE" if BAKE else "EXPORT")
with open(os.path.join(os.path.dirname(OUT), "a10_rcs.json"), "w") as _f:
    _f.write("[]\n")  # (no thruster quads: its jump units just shove it)
print("A10 TORSO: %s (%d triangles)" % (OUT, tris))
