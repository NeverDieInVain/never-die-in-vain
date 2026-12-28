"""TSF-TYPE 94 SHIRANUI (style "s94", the Developer 2026-10-20): its own copy of the Kagerou's build
(tools/blender/k89_torso.py at the time), the same skeleton, intakes and RCS; a sleeker exterior shell and more
detail (the head's central crest and swept ear crests, sharper pauldrons, sleeker chest, waist, legs and feet).
Reference: the Developer's "SHIRANUI (ADAPTED)" sheet. Edit this one for the Shiranui; the Kagerou's stays as
it was. Out: assets/tsf/s94/ (the Type-92 shield shared: assets/tsf/k89/src/k89_shield.blend).
"""
"""V3's torso armour, modelled in Blender (the Developer 2026-10-14: "USE BLENDER").

Reference: art-inbox/v3/Mecha Orthographic Rigging Sheet.png (a navy ribcage tapering to the waist,
a white V/Y shield on the chest with a red triangle, white arms of the Y up to the shoulders, a
dark angled intake either side of the shield), fitted to OUR skeleton with judgement: sleek,
faceted, a forward prow.

Everything is in the Godot torso frame (metres): x right, y up from the waist joint, z back (the
chest faces -z). Parts are convex hulls of a few key points (clean flat facets), edges bevelled.
The hatch half of the shield goes in "hatch" (still torso frame; MechV3 moves it onto the hatch
pivot). Constraints: the shoulders at x +-3.0, y 3.9 (the arm's joint drum r 0.62 from x 2.4); the
hatch hinge (0, 4.3, -1.55); the cockpit bay 2.0 x 2.1 at y 3.2, z -1.52 must open (nothing fixed
in front of it within |x| < 1.1, y 2.15 .. 4.3).

Run: blender -b --python tools/blender/v3_torso.py
Parts: torso, hatch, head, the pauldrons (padl / padr), the arms (arml / armr: upper arm; forel / forer:
     forearm; fistl / fistr: a fist for a rifle without hands; handl / handr: the bare hands), the
     girdle (hips: the pelvis; hipf / hipb: the front and rear plates; tasl / tasr: the side plates), the
     legs (thighl / thighr, shinl / shinr, footl / footr).
Out: assets/tsf/v3/src/v3_torso.blend (the scene) and assets/tsf/v3/v3_torso.glb: objects
     "<part>_<colour>" (part torso / hatch, colour lt / dk / red / intake / slot), torso frame.
     -- --shots=<dir>: preview renders (front, side, three-quarter).
"""
import bmesh
import json
import bpy
import math
import os
from mathutils import Vector
from mathutils.bvhtree import BVHTree

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "tsf", "s94", "s94_torso.glb")

bpy.ops.wm.read_factory_settings(use_empty=True)
parts = {k: [] for k in ("torso", "hatch", "padl", "padr", "head", "arml", "armr", "forel", "forer", "fistl", "fistr", "handl", "handr", "hips", "hipf", "hipb", "tasl", "tasr", "thighl", "thighr", "shinl", "shinr", "footl", "footr")}
# Each part's origin in the torso frame (its pivot): modelled in the torso frame, written relative to
# it. (The hatch stays in the torso frame: MechV3 moves it onto the hatch pivot. The head is modelled
# in its own frame, the head joint at the origin.)
OFFS = {"padl": Vector((-3.0, 3.9, 0.0)), "padr": Vector((3.0, 3.9, 0.0)),
        "handl": Vector((0.0, 0.2, 0.0)), "handr": Vector((0.0, 0.2, 0.0))}  # (the bare hands hang 0.2 lower: the wrist shows below the cuff)
surfaces = {}  # name -> BVHTree, for laying details on a plate


# Variants (the Developer 2026-10-14): the pauldrons' RCS thruster's placement, and the body's RCS pairs.
S94_SLEEK = True  # the Shiranui's sleeker shell (the sheet's CHEST / WAIST / FOOT panels: the chest V, the waist plates,
# the knees, the calves, the feet drawn to points); False: the Kagerou's shapes
CHEST_TRACED = True  # (round 3: the chest traced off the sheet: collar band, V, keel)
SKIRT_TRACED = True  # (round 3: the hip side skirts, the sheet's long flaring blades)
RCS_PAULDRON = "slope"  # "slope" | "side" | ""
FORE_BLADE = False  # the white fin along each forearm's outer side, the panel's seat (the Developer 2026-10-16: removed too)
LAMP_FWD = float(os.environ.get('LAMP_FWD', '0.08'))
HEAD_LAMPS = True  # the flashlights on the head's ear pods (the Developer 2026-10-20)
FORE_DAGGER = True  # the dagger housing down each forearm's outer face (the Developer's paint-over 2026-10-20)
DAG_SURF = [(-0.3, 0.71), (-0.9, 0.80), (-1.3, 0.75), (-1.7, 0.73), (-2.1, 0.66), (-2.4, 0.63), (-2.6, 0.57)]  # (the bracer's outer x by y, ray-measured)
FORE_PANEL = False  # the raised navy panel on each forearm's outer blade (the Developer 2026-10-16: they looked weird; removed, to be redesigned)
RCS_FRONT = True  # the pair on the chest flanks, firing forward
RCS_REAR = True  # the pair on the backpack's upper corners, firing back
HEAD = "meshy"  # "meshy" (the sheet through Meshy, cleaned) | "trace" (traced off the sheet) | "crest" (the Developer's reference head, 2026-10-14: an experiment) | "v2" (the round-1 head)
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


def loft_plate(name, rings, col, part="torso"):
    """A shell lofted through rings (each the same count of points, in order round it), capped at both ends: the
    Shiranui's traced limbs (tools/s94_trace.py; a hull would fill their hollows)."""
    bm = bmesh.new()
    vs = [[bm.verts.new(p) for p in r] for r in rings]
    n = len(rings[0])
    for a, b in zip(vs, vs[1:]):
        for k in range(n):
            bm.faces.new((a[k], a[(k + 1) % n], b[(k + 1) % n], b[k]))
    bm.faces.new(vs[0])
    bm.faces.new(vs[-1][::-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    add(bm, col, part)
    surfaces[name] = BVHTree.FromBMesh(bm)
    bm.free()


def kite_plate(F, zb, zf, ridge, k=0.78):
    """A shield-shaped plate (round 5's legs): its outline F (x, y) flat at the back (zb), a smaller inset of it at the
    front face (zf), a ridge down its middle further out still (ridge: z): faceted, never a box."""
    cx = sum(x for x, _ in F) / len(F)
    cy = sum(y for _, y in F) / len(F)
    pts = [(x, y, zb) for (x, y) in F] + [(cx + (x - cx) * k, cy + (y - cy) * k, zf) for (x, y) in F]
    top = max(F, key=lambda q: q[1])
    bot = min(F, key=lambda q: q[1])
    pts += [(cx + (top[0] - cx) * 0.5, cy + (top[1] - cy) * 0.6, ridge), (cx + (bot[0] - cx) * 0.6, cy + (bot[1] - cy) * 0.7, ridge)]
    return pts


def kite_side(F, xb, xf, ridge, k=0.78):
    """kite_plate on a limb's side: its outline F (z, y), flat at x = xb, its face at xf, the ridge at x = ridge."""
    return [(c, y, a) for (a, y, c) in kite_plate(F, xb, xf, ridge, k)]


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


# --- Ribcage: navy, widest under the shoulders, a hard taper to the waist; its front stays behind
# the hatch (z >= -1.45).
core = (ring(0.45, 0.9, -0.85, 0.85, 0.3) + ring(1.2, 1.15, -1.1, 1.05, 0.4) + ring(2.2, 1.75, -1.4, 1.2, 0.5) + ring(3.0, 2.1, -1.45, 1.25, 0.55)
        + ring(3.8, 2.15, -1.45, 1.25, 0.6) + ring(4.4, 1.75, -1.2, 1.1, 0.5) + ring(4.75, 1.2, -0.85, 0.9, 0.35))
hull("core", core, "dk", bevel=0.06)

# Shoulder yokes: the chest carried out to the arms' joint drums.
hull("yoke", ring(3.35, 0.45, -0.85, 0.8, 0.2, 2.1) + ring(4.55, 0.4, -0.7, 0.7, 0.2, 2.05), "dk", bevel=0.06, mirror=True)

# --- Flanks: either side of the hatch, raked forward to frame the shield (outer faces swept back:
# the sleek wedge in the side view). Inner edge clear of the hatch (x 1.12) above y 2.15.
flank = [(1.12, 4.2, -1.6), (1.12, 2.2, -2.35), (0.65, 1.3, -2.05), (0.7, 0.8, -1.4),
         (2.1, 3.85, -1.5), (2.2, 3.3, -1.6), (2.0, 2.5, -1.8), (1.2, 1.0, -1.35),
         (1.12, 4.2, -0.9), (2.1, 3.85, -0.9), (2.2, 3.3, -0.9), (2.0, 2.5, -0.9), (1.2, 1.0, -0.9), (0.7, 0.8, -0.9), (0.65, 1.3, -0.9)]

# Intakes (built into the flanks; caret-style, as a fighter's: the shield is the fuselage, the intake
# beside it with a gap): a raked mouth sloping down toward the shield, cut into the flank by a
# boolean, the duct narrowing and turning in behind it (dark); a navy brow overhanging its top lip
# (the reference's upper chest plate); three louvre vanes set back in the mouth.
MOUTH = [(1.22, 2.78), (2.08, 3.18), (2.02, 2.7), (1.16, 2.28)]  # top-inner, top-outer, bottom-outer, bottom-inner (front view)
fl_tree = BVHTree.FromBMesh(hull_bm(flank, 0.05))


def flank_z(x, y):
    hit = fl_tree.ray_cast(Vector((x, y, -10.0)), Vector((0, 0, 1)))
    return hit[0].z if hit[0] else -1.6


for sx, nm in ((1.0, "flank"), (-1.0, "flank_m")):
    pts = [(sx * x, y, z) for (x, y, z) in flank]
    cx = sum(x for x, _ in MOUTH) / 4.0
    cy = sum(y for _, y in MOUTH) / 4.0
    duct = [(sx * (cx + (x - cx) * 0.7), cy + (y - cy) * 0.6 + 0.08, -1.2) for (x, y) in MOUTH]
    cutter = [(sx * x, y, -4.0) for (x, y) in MOUTH] + [(sx * x, y, flank_z(x, y) + 0.42) for (x, y) in MOUTH] + duct
    carve(nm, hull_bm(pts, 0.05), [cutter], "dk", "intake")
    # the brow: a navy lip over the top edge, standing proud and forward of the flank
    (x1, y1), (x2, y2) = MOUTH[0], MOUTH[1]
    brow = []
    for (x, y) in ((x1, y1), (x2, y2)):
        z = flank_z(x, y)
        brow += [(sx * x, y - 0.03, z - 0.2), (sx * x, y + 0.22, z - 0.12), (sx * x, y + 0.3, z + 0.05), (sx * x, y - 0.03, z + 0.15)]
    hull("brow", brow, "dk", bevel=0.03)
    # louvre vanes: thin plates across the mouth, set back 0.14
    for f in (0.28, 0.52, 0.76):
        a = Vector(MOUTH[0]).lerp(Vector(MOUTH[3]), f)
        b = Vector(MOUTH[1]).lerp(Vector(MOUTH[2]), f)
        vane = []
        for q in (a.lerp(b, 0.04), a.lerp(b, 0.96)):
            z = flank_z(q.x, q.y) + 0.14
            vane += [(sx * q.x, q.y - 0.025, z), (sx * q.x, q.y + 0.025, z), (sx * q.x, q.y - 0.025, z + 0.3), (sx * q.x, q.y + 0.025, z + 0.3)]
        hull("vane", vane, "fr", bevel=0.0)

# --- The shield: a white V prow with a centre keel; the upper half on the hatch, the lower fixed.
SPLIT = 2.15  # (the hatch's bottom edge: the seam)


def shield_pts(y0, y1):
    # outline half width at y (broad top, short upright sides, converging to a short flat bottom)
    def hw(y):
        if y >= 3.25:
            return 1.05
        lo = 0.16 if S94_SLEEK else 0.42  # (the Shiranui's: the V drawn nearly to a point at the waist)
        return lo + (1.0 - lo) * (y - 1.3) / (3.25 - 1.3)

    def zc(y):  # the keel's front: furthest forward at 2.6, raked back to the top and the bottom
        return -2.85 + 0.85 * (y - 2.6) / (4.05 - 2.6) if y > 2.6 else -2.85 + 0.6 * (2.6 - y) / (2.6 - 1.3)

    def ze(y):  # the outer edge's front
        return zc(y) + 0.5

    if S94_SLEEK:  # (the Shiranui's keel: a flatter, sleeker prow, 0.25 less proud)
        _zc0 = zc

        def zc(y):
            return _zc0(y) + 0.25 * max(0.0, 1.0 - abs(y - 2.6) / 1.6)

        def ze(y):
            return zc(y) + 0.4

    pts = []
    ys = [y0, y1] + [y for y in (2.6, 3.25) if y0 < y < y1]
    for y in ys:
        w = hw(y)
        pts += [(-w, y, ze(y)), (w, y, ze(y)), (0.0, y, zc(y)), (-w, y, -1.62), (w, y, -1.62),
                (-w * 0.5, y, (zc(y) + ze(y)) * 0.5 - 0.02), (w * 0.5, y, (zc(y) + ze(y)) * 0.5 - 0.02)]
    return pts


if CHEST_TRACED:
    # The Shiranui's chest (round 3, traced off the sheet's front view, 28 px/m): a wide white collar band across the
    # top of the chest (fixed: above the hatch's hinge), a white V below it narrowing to a point over the cockpit
    # (on the hatch), and a narrow white keel from the V's point down to the waist (fixed), each faceted to a ridge
    # down the middle; the navy chest either side (the intakes as they were).
    HINGE_Y = 4.3

    def v_hw(y):  # (the half width: the collar band's 1.72 above the hinge; the V 1.0 there, to a point at 2.35)
        return 1.72 if y >= HINGE_Y else max(0.0, 1.0 * (y - 2.35) / (HINGE_Y - 2.35))  # (the V narrower than the band)

    def v_zc(y):  # (the ridge's front: furthest out at 3.3, raked back above and below)
        return -2.5 + 0.55 * (y - 3.3) / (4.84 - 3.3) if y > 3.3 else -2.5 + 0.35 * (3.3 - y) / (3.3 - 2.3)

    def v_pts(y0, y1, extra=()):
        pts = []
        for y in [y0, y1] + [y for y in (3.3, 4.1) + tuple(extra) if y0 < y < y1]:
            w = v_hw(y)
            zc = v_zc(y)
            ze = zc + 0.42
            if w < 0.05:
                pts += [(0.0, y, zc), (0.0, y, -1.62)]
                continue
            pts += [(-w, y, ze), (w, y, ze), (0.0, y, zc), (-w, y, -1.62), (w, y, -1.62)]
        return pts
    hull("collar_w", v_pts(HINGE_Y + 0.02, 4.84), "lt", bevel=0.04)
    hull("chest_v", v_pts(2.35, HINGE_Y - 0.02), "lt", part="hatch", bevel=0.04)
    # the seam band under the collar (navy), and the keel
    hull("collar_ln", [(sx_ * 1.7, y, z) for sx_ in (-1, 1) for (y, z) in ((HINGE_Y - 0.01, v_zc(HINGE_Y) + 0.42), (HINGE_Y + 0.01, v_zc(HINGE_Y) + 0.42))]
         + [(0.0, y, v_zc(HINGE_Y) - 0.01) for y in (HINGE_Y - 0.01, HINGE_Y + 0.01)] + [(sx_ * 1.7, HINGE_Y, -1.62) for sx_ in (-1, 1)], "dk", bevel=0.0)
    keel = []
    for y, w, zc in ((SPLIT - 0.02, 0.36, -2.15), (1.6, 0.26, -1.95), (1.0, 0.06, -1.6)):
        keel += [(-w, y, zc + 0.22), (w, y, zc + 0.22), (0.0, y, zc), (-w, y, -1.2), (w, y, -1.2)]
    hull("keel", keel, "lt", bevel=0.03)
    # the hatch's lower edge between the V's point and the keel: navy
    hull("chest_lo", [(sx_ * 0.9, y, z) for sx_ in (-1, 1) for (y, z) in ((SPLIT + 0.02, -1.62), (SPLIT + 0.02, -1.9), (2.6, -1.62), (2.6, -1.95))], "dk", part="hatch", bevel=0.02)
else:
    hull("shield_lo", shield_pts(1.3, SPLIT - 0.02), "lt", bevel=0.04)
    hull("shield_hi", shield_pts(SPLIT + 0.02, 4.05), "lt", part="hatch", bevel=0.04)

# The hatch itself (behind the shield's upper half): its navy outer face, the inner face and its
# hazard lip; the dark cockpit bay it closes over (on the torso).
hull("hatch_face", [(sx * 1.1, y, z) for sx in (-1, 1) for y in (2.17, 4.28) for z in (-1.68, -1.54)], "dk", part="hatch", bevel=0.04)
hull("hatch_in", [(sx * 1.15, y, z) for sx in (-1, 1) for y in (2.35, 4.25) for z in (-1.49, -1.41)], "fr", part="hatch", bevel=0.0)
hull("hatch_lip", [(sx * 1.15, y, z) for sx in (-1, 1) for y in (2.33, 2.47) for z in (-1.48, -1.38)], "hazard", part="hatch", bevel=0.0)
hull("bay", [(sx * 1.0, y, z) for sx in (-1, 1) for y in (2.15, 4.25) for z in (-1.55, -1.49)], "bay", bevel=0.0)

# --- The Y's arms: white plates from the shield's top corners up and out to the shoulders.
yarm = [(1.1, 3.7, -1.86), (1.1, 4.1, -1.8), (2.2, 4.62, -1.5), (2.32, 4.18, -1.62),
        (1.1, 3.7, -1.2), (1.1, 4.1, -1.05), (2.2, 4.62, -0.7), (2.32, 4.18, -0.8)]
if not CHEST_TRACED:  # (the traced chest's collar takes the Y's arms' place)
    hull("yarm", yarm, "lt", bevel=0.04, mirror=True)

# --- Waist: a ribbed spine (frame grey), three segments with dark grooves between, under the ribcage.
for y0, y1, w in ((-0.25, 0.28, 0.95), (0.4, 0.92, 1.03), (1.04, 1.5, 1.1)):
    hull("waist", ring(y0, w, -0.72, 0.92, 0.25) + ring(y1, w + 0.04, -0.76, 0.96, 0.27), "fr", bevel=0.04)
if S94_SLEEK and not CHEST_TRACED:  # (the Shiranui's: a small white faceted abdominal plate under the chest V, GPT's check)
    hull("abs", [(sx * w, y, z) for (y, w, z) in ((1.25, 0.42, -0.86), (0.55, 0.3, -0.84), (0.1, 0.14, -0.8)) for sx in (-1, 1)] +
         [(0.0, 0.7, -0.98), (0.0, 1.2, -0.98)] + [(sx * 0.4, 1.25, -0.7) for sx in (-1, 1)] + [(sx * 0.14, 0.1, -0.68) for sx in (-1, 1)], "lt", bevel=0.03)
for y in (0.34, 0.98):
    hull("groove", ring(y - 0.06, 0.9, -0.66, 0.86, 0.22) + ring(y + 0.06, 0.9, -0.66, 0.86, 0.22), "groove", bevel=0.0)

# --- Collar: navy, round the neck, rising a little behind the head (a sleek high back).
collar = ring(4.3, 1.3, -1.0, 1.2, 0.4) + ring(4.8, 1.12, -0.8, 1.15, 0.38) + ring(5.1, 0.88, -0.6, 1.0, 0.3)
collar += [(sx * 0.7, 5.42, 0.95) for sx in (-1, 1)] + [(sx * 0.75, 5.3, 0.55) for sx in (-1, 1)]
hull("collar", collar, "dk", bevel=0.05)

# --- Backpack: compact and deep, narrower than the chest (it no longer widens the front's
# silhouette), its top raked; a short slot high on its back, three vents per side, two exhaust ports
# underneath with a glow.
pack = ring(1.9, 1.1, 1.1, 2.45, 0.35) + ring(2.35, 1.35, 1.1, 2.82, 0.42) + ring(3.95, 1.35, 1.1, 2.85, 0.42) + ring(4.5, 1.05, 1.1, 2.4, 0.35)
hull("pack", pack, "dk", bevel=0.06)
decal("pack", [(-0.07, 3.55), (0.07, 3.55), (0.07, 4.2), (-0.07, 4.2)], "slot", lift=0.03, facing="+z")
for fc in ("+x", "-x"):
    for k in range(3):
        y = 2.65 + k * 0.32
        decal("pack", [(1.6, y), (2.5, y), (2.5, y + 0.1), (1.6, y + 0.1)], "slot", lift=0.03, facing=fc)
for sx in (-1.0, 1.0):
    prism("port", (sx * 0.8, 1.72, 2.05), 0.3, 0.42, "y", "fr")
    prism("port_glow", (sx * 0.8, 1.49, 2.05), 0.2, 0.06, "y", "glow", bevel=0.0)

# --- RCS thrusters on the body (the Developer 2026-10-14: two on the front, two on the rear round the
# backpack; the placement and design mine): navy housings (blending with the navy), the same nozzle as
# the pauldrons'. The front pair on the chest flanks, under the white Y's arms above the intakes, firing
# forward; the rear pair on the backpack's upper corners, firing back. Each seated on its surface (a ray).
RCS_OUT = []  # every RCS nozzle's mouth and firing direction in its part's frame: assets/tsf/v3/v3_rcs.json (MechV3's jets)


def rcs(name, surf, x, y, nrm, col="dk", rh=0.3, part="torso"):
    nrm = Vector(nrm).normalized()
    hit = surfaces[surf].ray_cast(Vector((x, y, 0.0)) + nrm * 10.0, -nrm)
    if hit[0] is None:
        raise SystemExit("rcs miss on %s at %s" % (surf, (x, y)))
    p = hit[0]
    uu = Vector((1.0, 0.0, 0.0)) if abs(nrm.x) < 0.9 else Vector((0.0, 0.0, 1.0))
    vv = nrm.cross(uu).normalized()
    uu = vv.cross(nrm).normalized()

    def pt(dx, r, k, n=8, rot=0.5):
        a = 2 * math.pi * (k + rot) / n
        q = p + nrm * dx + (vv * math.cos(a) + uu * math.sin(a)) * r
        return (q.x, q.y, q.z)

    face = 0.12
    hull(name + "_h", [pt(dx, rh, k) for k in range(8) for dx in (face, -0.4)], col, part=part, bevel=0.0)
    for k in range(12):
        hull(name + "_l", [pt(dx, r, kk, 12, 0.0) for kk in (k, k + 1) for (dx, r) in ((face + 0.07, 0.205), (face + 0.07, 0.18), (face, 0.2), (face + 0.01, 0.1), (face + 0.01, 0.085))], "fr", part=part, bevel=0.0)
    hull(name + "_f", [pt(dx, 0.105, k, 12, 0.0) for k in range(12) for dx in (face, face + 0.015)], "groove", part=part, bevel=0.0)
    hull(name + "_g", [pt(dx, 0.05, k, 12, 0.0) for k in range(12) for dx in (face + 0.015, face + 0.025)], "glow", part=part, bevel=0.0)
    q = p + nrm * (face + 0.03)
    RCS_OUT.append({"name": name, "part": part, "pos": [q.x, q.y, q.z], "dir": [nrm.x, nrm.y, nrm.z]})


for sx, fl in ((1.0, "flank"), (-1.0, "flank_m")):
    if RCS_FRONT:
        rcs("rcsfront", fl, sx * 1.7, 3.55, (0.0, 0.0, -1.0), rh=0.28)
    if RCS_REAR:
        rcs("rcsrear", "pack", sx * 0.85, 3.75, (0.0, 0.0, 1.0))

# --- Pauldrons: on their own pivots at the shoulder joints (MechV3.pose_extra: they take only part of
# the arm's swing, level on a hanging arm). An arch, as the reference's side view: a white cap over
# the shoulder (a flat top rising to a pointed nose out over the arm), a long front leg and a short
# rear leg, open underneath (a navy lining) so the arm rises up into it. (No lamp: the Developer.)
# (No markings anywhere: a blank base model, the livery system adds them, the Developer 2026-10-14.)
S94_PAD = True  # the Shiranui's angular pauldrons (the sheet's SHOULDER panel); False: the Kagerou's
# Round 4 (the Developer 2026-11-07: "build the Shiranui", their four-view concept through Meshy as a 3D reference):
# the plates' key points measured off the reference into our part frames by tools/s94_trace.py
# (tools/blender/data/s94_trace.json); each slab one clean angular hull. False: round 3's hand-traced shapes.
TRACE = json.load(open(os.path.join(ROOT, "tools", "blender", "data", "s94_trace.json"))) if os.path.exists(os.path.join(ROOT, "tools", "blender", "data", "s94_trace.json")) else {}
LEGS_TRACE = "thigh" in TRACE and os.environ.get("S94_TRACE", "0") == "1"  # (opt-in while the method is reviewed)
LEGS_R5 = True  # (round 5, the Developer 2026-11-07: "proceed with your best judgement": clean plates authored by hand,
# laid out after their four-view concept, sized from the measured reference: tools/blender/data/s94_trace.json)
LEGS_SLEEK = True  # (round 3, the Developer 2026-10-21: the legs traced and made sleek, the feet angular)
PAD_TRACED = True  # (round 3, the Developer 2026-10-21: plates traced from the sheet, twoview): the tall swept blade
PAD_K = 1.15  # (the Developer 2026-10-14: 15% bigger, toward the Kagerou's big shoulders; about the joint)
PAD_PIV = (3.0, 3.9, 0.0)
# The notch round the weapon pylon (MechV3.PINT_AT: its base at x 2.15, y 5.0 on the shoulder; stowed its
# plate hangs behind the shoulder, deployed it lies over it): the pauldron's inner rear corner cut away.
PAD_CUT = [(x, y, z) for x in (1.5, 2.7) for y in (4.2, 6.2) for z in (-0.1, 2.4)]
for sx, part in ((1.0, "padr"), (-1.0, "padl")):
    def m(pts):
        return [(sx * (PAD_PIV[0] + (x - PAD_PIV[0]) * PAD_K), PAD_PIV[1] + (y - PAD_PIV[1]) * PAD_K, z * PAD_K) for (x, y, z) in pts]

    cut = [[(sx * x, y, z) for (x, y, z) in PAD_CUT]]
    cap = []
    if S94_PAD:
        # the Shiranui's (the sheet: "reshaped, more angular"): the cap's outer top drawn up to a point over the
        # arm, its outer face a steep sloping blade down to the nose; the front end raked back at the top
        for z, dy, dx in ((-1.12, -0.16, 0.12), (-0.82, 0.0, 0.0), (0.72, 0.0, 0.0), (0.94, -0.14, 0.1)):
            zt = z + (0.22 if z < 0 else -0.1)  # (the top edge's corners raked in)
            cap += [(2.35 + dx, 4.82 + dy, zt), (3.55, 5.12 + dy, zt), (4.22 - dx, 5.52 + dy, zt + (0.12 if z < 0 else -0.08)),
                    (4.46 - dx, 4.55 + dy, z), (4.08 - dx, 4.3, z), (2.35 + dx, 4.46, z)]
    else:
        for z, dy, dx in ((-1.08, -0.12, 0.1), (-0.86, 0.0, 0.0), (0.76, 0.0, 0.0), (0.96, -0.12, 0.1)):
            cap += [(2.35 + dx, 4.8 + dy, z), (3.6, 5.04 + dy, z), (4.28 - dx, 4.52 + dy, z), (4.02 - dx, 4.3, z), (2.35 + dx, 4.46, z)]
    if PAD_TRACED:
        # Traced off the sheet's front view (art-inbox/shiranui/reference3.png, 28 px/m, the centre line at x 257, the
        # soles at y 560; torso frame) and its side view: a tall flat blade swept up and out, its outer top end high
        # beside the head (a dark slot in its face there), its bottom edge running back in diagonally to a point over
        # the upper arm; the arm rises up into it (the navy lining under). One plate (no separate legs).
        def mx(pts):
            return [(sx * x, y, z) for (x, y, z) in pts]
        PF = [(2.18, 5.34), (3.68, 5.98), (4.93, 6.26), (5.25, 6.05), (4.82, 5.48), (4.21, 4.84), (4.11, 4.12), (3.14, 3.44), (2.46, 4.34)]
        PS = [(-0.8, 6.3), (0.8, 6.4), (1.15, 5.9), (1.2, 3.4), (-0.75, 3.4), (-0.95, 4.7)]
        carve("cap_" + part, hull_bm(mx(twoview(PF, PS)), 0.06), cut, "lt", "dk", part=part)
        # the slot in its face near the outer top end (dark, inset), and an engraved line across the plate
        hull("padslot_" + part, mx([(x, y, -0.83) for (x, y) in ((4.45, 5.78), (4.95, 5.98), (4.9, 5.6), (4.48, 5.45))] +
                                   [(x, y, -0.7) for (x, y) in ((4.45, 5.78), (4.95, 5.98), (4.9, 5.6), (4.48, 5.45))]), "dk", part=part, bevel=0.0)
        hull("padln_" + part, mx([(x, y, z) for (x, y) in ((2.5, 4.62), (4.3, 5.2)) for z in (-0.86, -0.78)] +
                                 [(x, y + 0.05, z) for (x, y) in ((2.5, 4.62), (4.3, 5.2)) for z in (-0.86, -0.78)]), "groove", part=part, bevel=0.0)
        carve("lining_" + part, hull_bm(mx([(x, y, z) for x in (2.5, 3.9) for y in (3.5, 3.7) for z in (-0.7, 1.05)]), 0.03), cut, "dk", "dk", part=part)
    else:
        carve("cap_" + part, hull_bm(m(cap), 0.05), cut, "lt", "dk", part=part)
    if not PAD_TRACED:
        carve("lining_" + part, hull_bm(m([(x, y, z) for x in (2.45, 4.0) for y in (4.3, 4.46) for z in (-0.84, 0.74)]), 0.03), cut, "dk", "dk", part=part)
        if S94_PAD:
            # the front leg: a tapering blade to a chevron point below, its outer edge raked
            front = [(x, 4.6, z) for x in (2.65, 3.95) for z in (-1.1, -0.7)] + [(x, 3.45, z) for x in (2.8, 3.75) for z in (-1.16, -0.8)] +                 [(3.3, 2.9, z) for z in (-1.14, -0.84)]
        else:
            front = [(x, 4.6, z) for x in (2.5, 3.95) for z in (-1.06, -0.62)] + [(x, 3.22, z) for x in (2.85, 3.68) for z in (-1.16, -0.76)]
        hull("front_" + part, m(front), "lt", part=part, bevel=0.05)
        if S94_PAD:
            # a navy recessed channel along the outer face under the cap's blade (GPT's check: the sheet's shoulder recess)
            hull("padch_" + part, m([(x, y, z) for (x, y) in ((4.12, 4.42), (4.3, 4.42), (4.12, 4.2), (4.26, 4.2)) for z in (-0.95, 0.75)]), "dk", part=part, bevel=0.0)
        rear = [(x, 4.6, z) for x in (2.6, 3.9) for z in (0.5, 0.94)] + [(x, 3.7, z) for x in (2.85, 3.65) for z in (0.55, 0.88)]
        carve("rear_" + part, hull_bm(m(rear), 0.05), cut, "lt", "dk", part=part)
    # The pauldron's RCS thruster, two variants (the Developer 2026-10-14): RCS_PAULDRON "slope" (on the cap's
    # upper sloping lip, firing sideways level with the ground, in a small fairing) or "side" (centred on the
    # outer side face in a bigger white boss); "" none.
    if RCS_PAULDRON == "slope":
        # An RCS thruster (the Developer 2026-10-14, after the F-15 / Kagerou's shoulder block's end), on the
        # pauldron cap's upper sloping lip (from its top (3.6, 5.04) down to the nose (4.28, 4.52)), clear of the
        # arm: aimed straight out sideways, level with the ground, from a small white fairing rising out of the
        # slope (its outer face upright, its corners chamfered); the nozzle's lip funnelling into a dark floor
        # and a glowing throat.
        c = Vector(mx([(4.12, 4.5, 0.1)])[0]) if PAD_TRACED else Vector(m([(4.3, 4.92, -0.06) if S94_PAD else (3.94, 4.78, -0.06)])[0])  # (the Shiranui's: on its steeper outer face; traced: the blade's outer edge)
        nrm = Vector((sx, 0.0, 0.0))
        uu = Vector((0.0, 0.0, 1.0))
        vv = Vector((0.0, 1.0, 0.0))

        def pt(dx, r, k, n=8, rot=0.5, up=0.0):
            a = 2 * math.pi * (k + rot) / n
            q = c + nrm * dx + (vv * math.cos(a) + uu * math.sin(a)) * r + vv * up
            return (q.x, q.y, q.z)

        NUP = 0.13  # (the nozzle raised to the middle of the face showing above the slope)
        FACE = 0.14  # (the fairing's outer face, out from c)
        fair = [pt(FACE, 0.3, k) for k in range(8)] + [pt(-0.45, 0.3, k) for k in range(8)]
        fair = [(x, y + 0.08 * (1 if y > c.y else 0), z) for (x, y, z) in fair]  # (its top a touch higher: rising out of the slope)
        hull("rcsh_" + part, fair, "lt", part=part, bevel=0.0)
        for k in range(12):  # the nozzle's lip, standing just proud of the face and funnelling in
            hull("rcsl_" + part, [pt(dx, r, kk, 12, 0.0, NUP) for kk in (k, k + 1) for (dx, r) in ((FACE + 0.07, 0.17), (FACE + 0.07, 0.15), (FACE, 0.165), (FACE + 0.01, 0.085), (FACE + 0.01, 0.07))], "fr", part=part, bevel=0.0)
        hull("rcsf_" + part, [pt(dx, 0.087, k, 12, 0.0, NUP) for k in range(12) for dx in (FACE, FACE + 0.015)], "groove", part=part, bevel=0.0)  # the dark floor
        hull("rcsg_" + part, [pt(dx, 0.042, k, 12, 0.0, NUP) for k in range(12) for dx in (FACE + 0.015, FACE + 0.025)], "glow", part=part, bevel=0.0)
        q = c + nrm * (FACE + 0.03) + vv * NUP - OFFS[part]
        RCS_OUT.append({"name": "rcspad", "part": part, "pos": [q.x, q.y, q.z], "dir": [nrm.x, nrm.y, nrm.z]})
    elif RCS_PAULDRON == "side":
        # An RCS thruster (the Developer 2026-10-14, after the F-15 / Kagerou's shoulder block's end), centred on
        # the pauldron's outer side face and sunk into a white armour boss: an eight-sided collar standing out of
        # the face, the nozzle funnelling into it (a frame-grey lip) down to a dark floor and a glowing throat.
        c = m([(4.22, 4.45, -0.06)])[0]

        def pt(dx, r, k, n=8, rot=0.5):
            a = 2 * math.pi * (k + rot) / n
            return (c[0] + sx * dx, c[1] + r * math.cos(a), c[2] + r * math.sin(a))

        for k in range(8):  # the boss: a ring, its outer edge chamfered toward the face
            hull("rcsb_" + part, [pt(dx, r, kk) for kk in (k, k + 1) for (dx, r) in ((-0.35, 0.66), (0.16, 0.66), (0.3, 0.56), (0.3, 0.4), (-0.35, 0.4))], "lt", part=part, bevel=0.0)
        for k in range(12):  # the nozzle's lip, funnelling in
            hull("rcsl_" + part, [pt(dx, r, kk, 12, 0.0) for kk in (k, k + 1) for (dx, r) in ((0.3, 0.41), (0.3, 0.36), (0.11, 0.2), (0.11, 0.17))], "fr", part=part, bevel=0.0)
        prism("rcsf_" + part, (c[0] + sx * 0.1, c[1], c[2]), 0.21, 0.02, "x", "groove", part=part, sides=12, bevel=0.0)  # the dark floor
        prism("rcsg_" + part, (c[0] + sx * 0.115, c[1], c[2]), 0.1, 0.02, "x", "glow", part=part, sides=12, bevel=0.0)

# --- Head (its own frame: the head joint at the origin; 15% bigger than v2's, the Developer
# 2026-10-14): a faceted white helmet with a forward brow and a low crest, a dark face mask with one
# blue visor band, a chin prow, sensor discs at the ears, the neck.
HS = 1.15


def hs(pts):
    return [(x * HS, y * HS, z * HS) for (x, y, z) in pts]


if HEAD == "v2":  # (the round-1 head, kept)
    dome = (ring(-0.05, 0.58, -0.62, 0.78, 0.22) + ring(0.55, 0.68, -0.78, 0.78, 0.26) + ring(0.85, 0.6, -0.65, 0.75, 0.24)
            + ring(1.1, 0.38, -0.3, 0.66, 0.16) + [(0.0, 0.78, -0.9), (0.0, 1.17, 0.05), (0.0, 1.14, 0.5)])
    hull("dome", hs(dome), "lt", part="head", bevel=0.04)
    mask = ring(0.02, 0.36, -0.94, -0.54, 0.1) + ring(0.35, 0.52, -1.07, -0.57, 0.12) + ring(0.64, 0.5, -0.98, -0.58, 0.1)
    hull("mask", hs(mask), "dk", part="head", bevel=0.03)
    chin = [(sx * 0.12, y, z) for sx in (-1, 1) for (y, z) in ((-0.02, -0.74), (-0.02, -1.06), (0.3, -1.12), (0.3, -0.72))] + [(0.0, -0.08, -0.9)]
    hull("chin", hs(chin), "dk", part="head", bevel=0.02)
    decal("mask", [(-0.42 * HS, 0.36 * HS), (0.42 * HS, 0.36 * HS), (0.42 * HS, 0.5 * HS), (-0.42 * HS, 0.5 * HS)], "visor", part="head", lift=0.02)
    for sx in (-1.0, 1.0):
        prism("ear", (sx * 0.66 * HS, 0.5 * HS, -0.3 * HS), 0.22 * HS, 0.14 * HS, "x", "fr", part="head")
        prism("ear_lens", (sx * 0.71 * HS, 0.5 * HS, -0.3 * HS), 0.12 * HS, 0.1 * HS, "x", "visor", part="head", bevel=0.0)
elif HEAD == "meshy":  # (the Developer 2026-10-14: their reference sheet sent to Meshy (multi-view: front,
    # side, three-quarter), "then either use it, adapt, or copy": models-inbox/v3/head/v3_head_meshy.glb, run.mjs)
    # Cleaned up here (the Meshy rule: never raw): turned to face -z, its height scaled to the sheet's
    # (1.94 m with the neck), its neck seated on the head joint's neck (its foot at y -0.55, centred at z
    # 0.115); flat facets merged (a limited dissolve) and decimated to HEAD_TRIS; white; the eye slits from
    # the traced sheet (v3_head_trace.json) in V3's blue on its face.
    import json as _json
    HEAD_EYES_AMBER = True  # the eye panels in the grooves, as the original concept art (the Developer 2026-10-14)
    HEAD_EYE_RIM = 0.042  # the navy socket round the amber eye, on the groove's floor
    eye_plates = []
    HEAD_CREASE = math.radians(32.0)
    HEAD_FLAT = math.radians(18.0)
    HEAD_EAR = (0.84, 0.34, 0.0)  # the ear disc's centre (measured on Meshy's mesh)
    HEAD_EAR_CUT = 0.4
    HEAD_EAR_OUT = 0.07  # the authored pod and disc brought out this far  # Meshy's faces this close round it replaced by the authored pod
    HEAD_NOSE = ()  # (an authored nose block over Meshy's: off, it read as bolted on; was (0.69, 0.42, 0.17, 0.11, -1.1, -0.86))
    HEAD_SLIT_NOSE = 0.08  # each slit's groove carried in to this |x|, to meet the nose (mess 3)  # the authored nose block: top y, bottom y, half widths, front (ridge) z, back z
    HEAD_FIX = ()  # (closing holes there failed: gaps, a sunken nose; was ((0.04, 0.17, 0.5, 0.68, -0.6), (0.36, 0.52, 0.4, 0.58, -0.3)))  # mess 3's chaotic spots remeshed: |x|, y, z in front of
    HEAD_CHEEK = ()  # (the cheek recess cut and its navy plate: off, it read as a slab; was (0.16, 0.44, 0.3, 0.62, -0.5))  # the cheek recess cut: |x| from .. to, y from .. to, z in front of
    HEAD_SMOOTH_A, HEAD_SMOOTH_N = 99.0, 0  # (off: smoothing the crown made it lumpier)  # curved plates bigger than this (m^2) smoothed this many passes  # a plate flatter than this is pressed onto its plane
    HEAD_SLIVER_W = 0.04  # a white plate smaller than this, mostly ringed by navy, goes navy (the shards, mess 2)
    HEAD_SLIVER = 0.016  # m^2: a plate smaller than this takes its neighbours' colour  # the angle between faces that splits two plates
    HEAD_INNER = 0.82
    HEAD_EAR_R = 0.26
    HEAD_POD_R, HEAD_POD_BIG = 0.5, 0.02  # round each ear: plates this close; bigger than this white  # the ear disc's radius  # a plate this much hidden (by area) is the inner layer
    HEAD_DARK_FACE = 0.24  # the charcoal face's half width (between the white cheek plates)
    HEAD_SYM = "X"  # the half kept and mirrored ("X": +x onto -x; "-X" the other; "" as Meshy made it)
    HEAD_SLIT_GROW = 0.012  # the clean groove's outline grown past the found slit by this
    HEAD_GROOVE = (0.03, 0.09)  # the eye slits as simple inset grooves: (the wall's inset, the depth); () Meshy's as made
    HEAD_TRIS = int(os.environ.get("HEAD_TRIS", "3500"))  # (the performance pass, the Developer: 3500 holds the shape; 2500 goes lumpy)  # (0: Meshy's full mesh, the Developer: "put it on first, then reduce"; a target when trimming)
    src = os.path.join(ROOT, "models-inbox", "v3", "head", "v3_head_meshy.glb")
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=src)
    new = [o for o in bpy.data.objects if o not in before]
    mo = [o for o in new if o.type == "MESH"][0]
    hb = bmesh.new()
    hb.from_mesh(mo.data)
    hb.transform(mo.matrix_world)
    for o in new:
        bpy.data.objects.remove(o)
    # Blender (x, y, z up) -> Godot (x, z, -y); then turned round (its face to -z)
    for v in hb.verts:
        x, y, z = v.co.x, v.co.y, v.co.z
        v.co = Vector((-x, z, y))
    lo = min(v.co.y for v in hb.verts)
    hi = max(v.co.y for v in hb.verts)
    k = 1.94 / (hi - lo)
    foot = [v.co for v in hb.verts if v.co.y < lo + 0.06 * (hi - lo)]
    cz = sum(c.z for c in foot) / len(foot)
    cx = sum(c.x for c in foot) / len(foot)
    for v in hb.verts:
        v.co = Vector(((v.co.x - cx) * k, -0.55 + (v.co.y - lo) * k, 0.115 + (v.co.z - cz) * k))
    # (Meshy's export splits the mesh at every texture seam: welded back, or the normals can't be made
    # consistent and patches face inward, see-through in the game (the Developer: "empty areas"); then its few
    # real holes filled. No shape lost.)
    bmesh.ops.remove_doubles(hb, verts=hb.verts[:], dist=0.0005 / k)
    bmesh.ops.holes_fill(hb, edges=[e for e in hb.edges if e.is_boundary], sides=0)
    bmesh.ops.recalc_face_normals(hb, faces=hb.faces[:])
    if HEAD_TRIS:
        bmesh.ops.remove_doubles(hb, verts=hb.verts[:], dist=0.004)
        bmesh.ops.dissolve_limit(hb, angle_limit=math.radians(3.0), verts=hb.verts[:], edges=hb.edges[:])
    bmesh.ops.triangulate(hb, faces=hb.faces[:])
    tmp = bpy.data.meshes.new("hmsh")
    hb.to_mesh(tmp)
    hb.free()
    to = bpy.data.objects.new("hmsh", tmp)
    bpy.context.scene.collection.objects.link(to)
    md = to.modifiers.new("dec", "DECIMATE")
    md.ratio = min(1.0, HEAD_TRIS / max(1, len(tmp.polygons))) if HEAD_TRIS else 1.0
    dg = bpy.context.evaluated_depsgraph_get()
    dm = bpy.data.meshes.new_from_object(to.evaluated_get(dg))
    hb = bmesh.new()
    hb.from_mesh(dm)
    bpy.data.objects.remove(to)
    bmesh.ops.recalc_face_normals(hb, faces=hb.faces[:])
    # Symmetric (the Developer, mess 2: Meshy's head is lopsided, one cheek a jumble of shards): the clean
    # half (+x, the model's left) mirrored onto the other, the seam welded.
    if HEAD_SYM:
        bmesh.ops.symmetrize(hb, input=hb.verts[:] + hb.edges[:] + hb.faces[:], direction=HEAD_SYM, dist=0.004)
        bmesh.ops.recalc_face_normals(hb, faces=hb.faces[:])
    # The eye slits as simple inset grooves (the Developer: "it doesn't need all this mesh noise, it's just a
    # simple inset groove"): the slit's noisy faces found from the front (a grid of rays over each eye's
    # area: where the surface is clearly deeper than the rim close above and below), deleted with a ring of
    # their neighbours (the noisy walls), each hole closed by one face, and that face inset into the head:
    # a clean groove, straight walls, a flat floor.
    if HEAD_GROOVE:
        import numpy as _np
        tree0 = BVHTree.FromBMesh(hb)
        step = 0.012
        fillers, cutters = [], []
        eye_plates.clear()

        def hull2d(pts):
            pts = sorted(set(pts))

            def cr(o, a_, b_):
                return (a_[0] - o[0]) * (b_[1] - o[1]) - (a_[1] - o[1]) * (b_[0] - o[0])
            lo_, up_ = [], []
            for q in pts:
                while len(lo_) >= 2 and cr(lo_[-2], lo_[-1], q) <= 0:
                    lo_.pop()
                lo_.append(q)
            for q in reversed(pts):
                while len(up_) >= 2 and cr(up_[-2], up_[-1], q) <= 0:
                    up_.pop()
                up_.append(q)
            return lo_[:-1] + up_[:-1]

        def grow(h, d):
            cx = sum(q[0] for q in h) / len(h)
            cy = sum(q[1] for q in h) / len(h)
            out = []
            for (x, y) in h:
                v = Vector((x - cx, y - cy))
                L = v.length
                out.append((x + v.x / L * d, y + v.y / L * d) if L > 1e-6 else (x, y))
            return out

        for sxe in (-1.0, 1.0):
            depth = {}
            for i in range(int((0.76 - 0.06) / step)):
                for j in range(int((1.06 - 0.56) / step)):
                    x, y = 0.06 + i * step, 0.56 + j * step
                    h = tree0.ray_cast(Vector((sxe * x, y, -6.0)), Vector((0, 0, 1)), 12.0)
                    if h[0] is not None:
                        depth[(i, j)] = (x, y, h[0].z)
            inside, rim = [], []
            for (i, j), (x, y, z) in depth.items():
                ab = [depth[(i, j + k)][2] for k in range(1, 12) if (i, j + k) in depth]
                be = [depth[(i, j - k)][2] for k in range(1, 12) if (i, j - k) in depth]
                if ab and be and z > min(ab) + 0.07 and z > min(be) + 0.07:
                    inside.append((x, y))
                    rim.append((x, y, min(min(ab), min(be))))
            if len(inside) < 6:
                continue
            # the rim's surface over the slit: a plane z = a x + b y + c, least squares
            M = _np.array([[x, y, 1.0] for (x, y, _z) in rim])
            zz = _np.array([z for (_x, _y, z) in rim])
            a_, b_, c_ = _np.linalg.lstsq(M, zz, rcond=None)[0]

            def zp(x, y, off=0.0):
                return a_ * x + b_ * y + c_ + off
            # (the slit carried in to meet the nose: points from its innermost sample in to HEAD_SLIT_NOSE)
            if HEAD_SLIT_NOSE:
                ix, iy = min(inside)
                k_ = 0
                while ix - k_ * step > HEAD_SLIT_NOSE:
                    k_ += 1
                    for dy in (-0.02, 0.0, 0.02):
                        inside.append((ix - k_ * step, iy + dy - 0.012 * k_))
            h0 = hull2d(inside)
            fo, co = grow(h0, HEAD_SLIT_GROW + 0.045), grow(h0, HEAD_SLIT_GROW)  # (grown: the leftovers at the slit's ends swallowed, mess 2)
            fill = [(sxe * x, y, zp(x, y, 0.015)) for (x, y) in fo] + [(sxe * x, y, zp(x, y, 0.45)) for (x, y) in fo]
            cut = [(sxe * x, y, -6.0) for (x, y) in co] + [(sxe * x, y, zp(x, y, HEAD_GROOVE[1])) for (x, y) in co]
            fillers.append(fill)
            cutters.append(cut)
            ins = grow(h0, -HEAD_EYE_RIM)
            eye_plates.append([(sxe * x, y, zp(x, y, HEAD_GROOVE[1] - 0.008)) for (x, y) in ins])
        if fillers:
            me_ = bpy.data.meshes.new("hgrv")
            hb.to_mesh(me_)
            me_.materials.append(bpy.data.materials.new("_keep"))
            ob_ = bpy.data.objects.new("hgrv", me_)
            bpy.context.scene.collection.objects.link(ob_)
            tmp = [ob_]
            for kind, shapes in (("UNION", fillers), ("DIFFERENCE", cutters)):
                for k, pts_ in enumerate(shapes):
                    cb = hull_bm(pts_, 0.0)
                    cm = bpy.data.meshes.new("hgc")
                    cb.to_mesh(cm)
                    cb.free()
                    cm.materials.append(bpy.data.materials.new("_eye" if kind == "DIFFERENCE" else "_keep"))
                    co_ = bpy.data.objects.new("hgc", cm)
                    bpy.context.scene.collection.objects.link(co_)
                    tmp.append(co_)
                    md = ob_.modifiers.new(kind + str(k), "BOOLEAN")
                    md.operation = kind
                    md.solver = "EXACT"
                    md.use_hole_tolerant = True
                    md.object = co_
                    md.material_mode = "TRANSFER"
            dg = bpy.context.evaluated_depsgraph_get()
            rm = bpy.data.meshes.new_from_object(ob_.evaluated_get(dg))
            hb.free()
            hb = bmesh.new()
            hb.from_mesh(rm)
            eye_mats = {i for i, mt in enumerate(rm.materials) if mt and mt.name.startswith("_eye")}
            for f in hb.faces:  # (the groove's cut faces: the eyes)
                f.material_index = 1 if f.material_index in eye_mats else 0
            bmesh.ops.triangulate(hb, faces=hb.faces[:])
            bmesh.ops.recalc_face_normals(hb, faces=hb.faces[:])
            for o in tmp:
                bpy.data.objects.remove(o)
            print("V3 HEAD GROOVES: %d slits filled and cut clean" % len(fillers))
    # The chaotic areas remeshed (the Developer, mess.png: "remesh as Meshy is so chaotic"): Meshy's ear pods
    # and the shards in the cheek recesses beside the nose cut out; clean authored parts in their place
    # (below, after the colouring: a white faceted pod with a solid navy disc set in its face per ear; one
    # navy inner plate per cheek recess).
    def _cut(test):
        dead = [f for f in hb.faces if test(f.calc_center_median())]
        bmesh.ops.delete(hb, geom=dead, context="FACES")
        return len(dead)
    ne = nck = 0
    for sxe in (-1.0, 1.0):
        ec = Vector((sxe * HEAD_EAR[0], HEAD_EAR[1], HEAD_EAR[2]))
        ne += _cut(lambda c: sxe * c.x > 0.42 and (Vector((c.y, c.z)) - Vector((ec.y, ec.z))).length < HEAD_EAR_CUT and c.y < ec.y + 0.22)
        if HEAD_CHEEK:
            nck += _cut(lambda c: HEAD_CHEEK[0] < sxe * c.x < HEAD_CHEEK[1] and HEAD_CHEEK[2] < c.y < HEAD_CHEEK[3] and c.z < HEAD_CHEEK[4])
    # (mess 3: the chaotic spots remeshed, not recoloured: Meshy's faces there cut and each hole closed with
    # clean faces; the plates' colours then follow the cleaned surface)
    nfix = 0
    for (x0, x1, y0, y1, zmax) in HEAD_FIX:
        for sxe in (-1.0, 1.0):
            dead = [f for f in hb.faces if x0 < sxe * f.calc_center_median().x < x1 and y0 < f.calc_center_median().y < y1
                    and f.calc_center_median().z < zmax and f.material_index != 1]
            if not dead:
                continue
            bmesh.ops.delete(hb, geom=dead, context="FACES")
            nfix += len(dead)
    res_ = bmesh.ops.holes_fill(hb, edges=[e for e in hb.edges if e.is_boundary], sides=0)
    if res_.get("faces"):
        bmesh.ops.triangulate(hb, faces=res_["faces"])
    bmesh.ops.recalc_face_normals(hb, faces=hb.faces[:])
    print("V3 HEAD REMESH: ears %d faces, cheeks %d faces replaced; %d chaotic faces cut, %d holes closed"
          % (ne, nck, nfix, len(res_.get("faces", []))))
    surfaces["hmsh"] = BVHTree.FromBMesh(hb)
    # The colours (the Developer's paint-over, 2026-10-14): the shell white; the eyes (the grooves' cut
    # faces) amber; charcoal (the frame grey): the nose block under the brow's V, the face and the jaw's
    # middle between the white cheek plates, everything facing down under the shell, the ear discs.
    TRc = _json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "v3_head_trace.json")))
    ez, ey = TRc["ear"]["zy"]
    cls = {}
    for f in hb.faces:
        c = f.calc_center_median()
        n = f.normal
        col = "lt"
        if HEAD_GROOVE and f.material_index == 1:
            col = "fr"  # (the groove: a navy socket; the amber eye a plate on its floor, below)
        elif abs(c.x) < HEAD_DARK_FACE and c.y < 0.66 and c.z < -0.3:
            col = "fr"  # (the face's middle: the nose block, the face, the jaw's centre)
        elif n.y < -0.35 and c.y < 0.75 and abs(c.x) < 0.35:
            col = "fr"  # (under the face only: the flares' undersides stay white, the paint-over)
        elif abs(c.x) > 0.45 and abs(n.x) > 0.7 and (Vector((c.z - ez, c.y - ey))).length < 0.24:
            col = "fr"  # (the ear discs' flat faces only: their housings white)
        elif abs(c.x) < 0.35 and c.y < 0.62 and -0.3 <= c.z < 0.4:
            col = "fr"  # (the mechanics under the head, behind the jaw)
        elif c.y < -0.12:
            col = "fr"  # (the neck)
        cls[f.index] = col
    # By component (the Developer, via GPT: "assign materials by existing armour component ... no thresholds
    # that cut across a component"): the helmet split into its plates (flood-filled across smooth edges,
    # stopped at the creases between plates, HEAD_CREASE), each plate ONE colour by an area-weighted vote of
    # its faces' rough classes above; the eyes (the grooves' own faces) amber; the inner layer the torso's
    # navy (dk), not charcoal.
    hb.faces.ensure_lookup_table()
    comp = {}
    nc = 0
    for f0 in hb.faces:
        if f0.index in comp:
            continue
        stack = [f0]
        comp[f0.index] = nc
        while stack:
            f = stack.pop()
            for e in f.edges:
                if len(e.link_faces) != 2:
                    continue
                g = e.link_faces[0] if e.link_faces[1] is f else e.link_faces[1]
                if g.index in comp:
                    continue
                if (f.material_index == 1) != (g.material_index == 1):
                    continue  # (the eye grooves are their own component)
                if f.normal.angle(g.normal, 0.0) > HEAD_CREASE:
                    continue
                comp[g.index] = nc
                stack.append(g)
        nc += 1
    # (and a plate mostly hidden behind the others, seen from the front, sides, back and above, is the inner
    # layer: navy; GPT pass 1)
    tree_c = BVHTree.FromBMesh(hb)
    looks = [Vector(d) for d in ((0, 0, -1), (1, 0, 0), (-1, 0, 0), (0, 0, 1), (0, 1, 0), (0.7, 0, -0.7), (-0.7, 0, -0.7))]
    votes = {}
    hid = {}
    for f in hb.faces:
        v = votes.setdefault(comp[f.index], {})
        a_ = f.calc_area()
        v[cls[f.index]] = v.get(cls[f.index], 0.0) + a_
        c0 = f.calc_center_median() + f.normal * 0.01
        seen = any(f.normal.dot(d) > 0.2 and tree_c.ray_cast(c0, d, 10.0)[0] is None for d in looks)
        h_ = hid.setdefault(comp[f.index], [0.0, 0.0])
        h_[0] += a_
        if not seen:
            h_[1] += a_
    ccol = {}
    for ci, v in votes.items():
        ccol[ci] = max(v, key=v.get)
        if hid[ci][1] > HEAD_INNER * hid[ci][0]:
            ccol[ci] = "fr"
    # the ear discs: the plates centred on the ear, facing out
    cen = {}
    for f in hb.faces:
        a_ = f.calc_area()
        e_ = cen.setdefault(comp[f.index], [Vector(), Vector(), 0.0])
        e_[0] += f.calc_center_median() * a_
        e_[1] += f.normal * a_
        e_[2] += a_
    # (the ear discs found directly: a ray in from each side at the ear's centre; the faces round its hit,
    # within the disc's radius and facing out, navy; GPT pass 2)
    if os.environ.get("HDBG"):
        for sxe in (1.0,):
            cand = {}
            for f in hb.faces:
                c_ = f.calc_center_median()
                if f.normal.x * sxe > 0.85 and 0.0 < c_.y < 0.8:
                    e_ = cand.setdefault(comp[f.index], [0.0, Vector()])
                    e_[0] += f.calc_area()
                    e_[1] += c_ * f.calc_area()
            for ci, (ar, cs) in sorted(cand.items(), key=lambda t: -t[1][0])[:6]:
                print("HDBG ear cand", ci, round(ar, 3), tuple(round(q, 2) for q in cs / ar))
            print("HDBG trace ear", round(ey, 2), round(ez, 2))
    ear_c = []
    for sxe in (-1.0, 1.0):
        # the disc: the outward-facing flat plate (normal along x) at the ear's height, in the pod's mouth;
        # then every face round its centre, within the disc's radius and facing out
        cand = {}
        for f in hb.faces:
            c_ = f.calc_center_median()
            if f.normal.x * sxe > 0.85 and 0.15 < c_.y < 0.55 and sxe * c_.x > 0.6:
                e_ = cand.setdefault(comp[f.index], [0.0, Vector()])
                e_[0] += f.calc_area()
                e_[1] += c_ * f.calc_area()
        if not cand:
            continue
        ar, cs = max(cand.values(), key=lambda t: t[0])
        hp = cs / ar
        ear_c.append(hp)
        if os.environ.get("HDBG"):
            print("HDBG ear disc", sxe, tuple(round(q, 2) for q in hp))
        for f in hb.faces:
            c_ = f.calc_center_median()
            if (Vector((c_.y, c_.z)) - Vector((hp.y, hp.z))).length < HEAD_EAR_R and sxe * c_.x > sxe * hp.x - 0.12 and f.normal.x * sxe > 0.5:
                cls[f.index] = "ear"
    for ci, (cs, ns, ar) in cen.items():
        if ar <= 0:
            continue
        cc, nn = cs / ar, ns.normalized() if ns.length > 0 else ns
        if abs(cc.x) > 0.45 and abs(nn.x) > 0.6 and Vector((cc.z - ez, cc.y - ey)).length < 0.26:
            ccol[ci] = "fr"
    # (behind each ear, under the flare: white, not the inner layer's navy (the Developer: the blue triangle
    # among the white plates there))
    for ci, (cs, ns, ar) in cen.items():
        if ar > 0:
            cpos = cs / ar
            for ec in ear_c:
                if abs(cpos.x) > 0.4 and cpos.z > ec.z + 0.08 and abs(cpos.y - ec.y) < 0.32 and ccol.get(ci) == "fr":
                    ccol[ci] = "lt"
    # (round each ear (GPT 5): the broad pod plates white, the thin rings and slivers navy)
    cc_ = {ci: (cs / ar if ar > 0 else cs) for ci, (cs, ns, ar) in cen.items()}
    for ci, cpos in cc_.items():
        for ec in ear_c:
            if (cpos - ec).length < HEAD_POD_R and ccol.get(ci) != "amber":
                ccol[ci] = "lt" if cen[ci][2] > HEAD_POD_BIG else "fr"
    # (small slivers take their neighbours' colour, weighted by the shared edge: no shards or flecks; GPT 4)
    carea = {}
    for f in hb.faces:
        carea[comp[f.index]] = carea.get(comp[f.index], 0.0) + f.calc_area()
    for _pass in range(2):
        nxt = dict(ccol)
        for ci, ar in carea.items():
            if ar >= (HEAD_SLIVER_W if ccol[ci] == "lt" else HEAD_SLIVER):
                continue
            nb = {}
            for f in hb.faces:
                if comp[f.index] != ci:
                    continue
                for e in f.edges:
                    for g in e.link_faces:
                        cj = comp[g.index]
                        if cj != ci and cls[g.index] != "ear":
                            nb[ccol[cj]] = nb.get(ccol[cj], 0.0) + e.calc_length()
            if nb and ccol[ci] != "amber":
                best = max(nb, key=nb.get)
                if not (ar >= HEAD_SLIVER and best == "lt"):  # (bigger white shards go navy, never the reverse: the nose block kept)
                    nxt[ci] = best
        ccol = nxt
    # (the nose block's plates a darker navy, matching the recessed slits it joins (the Developer: B, "make
    # the colour match in the nose section"): whole plates, centred on the nose, navy)
    for ci, (cs, ns, ar) in cen.items():
        if ar > 0:
            cc = cs / ar
            if abs(cc.x) < 0.12 and 0.42 < cc.y < 0.74 and cc.z < -0.85 and ccol.get(ci) == "fr":
                ccol[ci] = "nose"
    for f in hb.faces:
        c_ = "fr" if cls[f.index] == "ear" else ccol[comp[f.index]]
        c0 = f.calc_center_median()
        if abs(c0.x) > 0.66 and c0.y > 0.45:
            c_ = "lt"  # (the flares white through: no dark slivers on their edges, mess 2)
        elif abs(c0.x) > 0.45 and HEAD_EAR[2] + 0.2 < c0.z < HEAD_EAR[2] + 0.75 and HEAD_EAR[1] - 0.05 < c0.y < HEAD_EAR[1] + 0.4:
            c_ = "lt"  # (just behind each ear pod: white, the Developer's mess 5: a navy sliver there)


        cls[f.index] = "dk" if c_ == "fr" else c_
    print("V3 HEAD COMPONENTS: %d plates" % nc)
    # The remesh to the reference's clean faceting (the Developer: "remesh as per the reference"): each plate
    # that's nearly flat (its faces within HEAD_FLAT of its mean normal) pressed onto its best-fit plane, its
    # inner vertices only (the ones on a plate's border stay: no cracks between plates): Meshy's lumps out.
    groups = {}
    for f in hb.faces:
        groups.setdefault(comp[f.index], []).append(f)
    flat = 0
    for ci, fs in groups.items():
        if len(fs) < 3:
            continue
        nsum = Vector()
        csum = Vector()
        asum = 0.0
        for f in fs:
            a_ = f.calc_area()
            nsum += f.normal * a_
            csum += f.calc_center_median() * a_
            asum += a_
        if asum <= 0 or nsum.length < 1e-9:
            continue
        nn = nsum.normalized()
        if max(f.normal.angle(nn, 0.0) for f in fs) > HEAD_FLAT:
            # a big curved plate (the crown, the flares): its inner vertices smoothed, the lumps out, its
            # border and silhouette kept
            if asum > HEAD_SMOOTH_A:
                inner = [v for f in fs for v in f.verts if all(comp[g.index] == ci for g in v.link_faces)]
                inner = list(set(inner))
                for _k in range(HEAD_SMOOTH_N):
                    bmesh.ops.smooth_laplacian_vert(hb, verts=inner, lambda_factor=0.5, lambda_border=0.0,
                                                     use_x=True, use_y=True, use_z=True, preserve_volume=True)
            continue
        cc = csum / asum
        inner = set()
        for f in fs:
            for v in f.verts:
                if all(comp[g.index] == ci for g in v.link_faces):
                    inner.add(v)
        for v in inner:
            v.co -= nn * (v.co - cc).dot(nn)
        flat += 1
    hb.normal_update()
    print("V3 HEAD REMESH: %d plates flattened" % flat)
    for sxe in (-1.0, 1.0):  # the authored ear pods and cheek plates (the remesh, above)
        ex, ey_, ez_ = HEAD_EAR
        ex += HEAD_EAR_OUT  # (proud of the shell: no shell edge across the disc from either side)
        # (round all the way, the Developer: a 16-sided pod with a full rim, the navy disc centred in its face)
        pod = []
        for k in range(16):
            t = 2 * math.pi * (k + 0.5) / 16
            for (xx, r) in ((0.42, 0.36), (ex - 0.06, 0.36), (ex + 0.02, 0.31)):
                pod.append((sxe * xx, ey_ + r * math.cos(t), ez_ + r * math.sin(t)))
        hull("hpod", pod, "lt", part="head", bevel=0.0)
        prism("hdisc", (sxe * (ex + 0.03), ey_, ez_), 0.25, 0.04, "x", "dk", part="head", sides=16, bevel=0.0)
        prism("hcap", (sxe * (ex + 0.055), ey_, ez_), 0.12, 0.02, "x", "fr", part="head", sides=16, bevel=0.0)
        if HEAD_LAMPS:
            # a flashlight on each ear pod's front (the Developer 2026-10-20): a short gunmetal housing, a bezel, a lit
            # lens (colour "lamp", lit), facing forward at eye level just inboard of the pod's rim
            # (round 2, the Developer: higher, and less proud: on the pod's upper front, nearly flush)
            # (round 5, the Developer: back to the first, lower place (the pod's centre height, on its front), with
            # the slimmer housing)
            lx, ly = 0.71, ey_
            lz = ez_ - 0.36  # (the pod's front)
            prism("hlamp", (sxe * lx, ly, lz - 0.02), 0.1, 0.08, "z", "fr", part="head", sides=10, bevel=0.0)
            prism("hlampb", (sxe * lx, ly, lz - 0.065), 0.108, 0.02, "z", "groove", part="head", sides=10, bevel=0.0)
            prism("hlampl", (sxe * lx, ly, lz - 0.072), 0.075, 0.01, "z", "lamp", part="head", sides=10, bevel=0.0)
        if not HEAD_CHEEK:
            continue
        x0, x1, y0, y1, z1 = HEAD_CHEEK
        hull("hck", [(sxe * x, y, z) for x in (x0 - 0.02, x1 + 0.02) for y in (y0 - 0.02, y1 + 0.02) for z in (z1 - 0.38, z1 + 0.25)], "dk", part="head", bevel=0.0)
    if HEAD_NOSE:  # the nose block authored over Meshy's (mess 3: its top sides a jumble), a little proud, nothing cut
        yt, yb, wt, wb, zf, zb = HEAD_NOSE
        nose = []
        for (y, w) in ((yt, wt), (yb, wb)):
            nose += [(-w, y, zf + 0.03), (w, y, zf + 0.03), (0.0, y, zf), (-w, y, zb), (w, y, zb)]
        hull("hnose", nose, "dk", part="head", bevel=0.015)
    for pl in (eye_plates if HEAD_EYES_AMBER else []):  # the amber eye panels: thin slabs on the grooves' floors
        hull("heye", [(x, y, z - 0.02) for (x, y, z) in pl] + [(x, y, z + 0.03) for (x, y, z) in pl], "amber", part="head", bevel=0.0)
    # (symmetric colours (the Developer: the two sides differed): the +x half decides, each -x face copies its
    # mirror twin's colour, found by the nearest mirrored face centre)
    if HEAD_SYM:
        from mathutils.kdtree import KDTree
        pos = [f for f in hb.faces if f.calc_center_median().x >= 0.0]
        kd = KDTree(len(pos))
        for i, f in enumerate(pos):
            kd.insert(f.calc_center_median(), i)
        kd.balance()
        for f in hb.faces:
            c_ = f.calc_center_median()
            if c_.x < 0.0:
                _co, i, _d = kd.find(Vector((-c_.x, c_.y, c_.z)))
                if i is not None:
                    cls[f.index] = cls[pos[i].index]
    for col in ("lt", "dk", "amber", "nose"):
        piece = hb.copy()
        piece.faces.ensure_lookup_table()
        bmesh.ops.delete(piece, geom=[f for f in piece.faces if cls[f.index] != col], context="FACES")
        if piece.faces:
            add(piece, col, "head")
        piece.free()
    hb.free()
    TR = _json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "v3_head_trace.json")))
    if os.environ.get("HEAD_EYES", "0") == "1":  # (off: the Developer removed the blue eye lines; HEAD_EYES=1 brings them back)
        for sx in (-1.0, 1.0):
            decal("hmsh", [(sx * x * 0.86, y - 0.04) for (x, y) in TR["eye"]], "visor", part="head", lift=0.03)
elif HEAD == "trace":  # (the Developer 2026-10-14: "copy the reference ... trace it": art-inbox/v3/TSFheaddesign.png)
    # Authored plates, every corner read off the sheet in pixels (a grid over it): (front x, y, side x), the
    # front view giving x and y, the side view giving z; converted as tools/blender/v3_head_trace.py does
    # (0.0036 m a pixel, the neck's foot at y -0.55, its centre at z 0.115). Right-half points, mirrored.
    TK, TFC, TBOT, TNY, TNZ, TSN = 0.0036, 338.5, 668, -0.55, 0.115, 952

    def P(fx, py, sz):
        return ((fx - TFC) * TK, TNY + (TBOT - py) * TK, TNZ - (sz - TSN) * TK)

    def sym(name, pts, col, bevel=0.02):
        hull(name, [P(*q) for q in pts] + [P(2 * TFC - q[0], q[1], q[2]) for q in pts], col, part="head", bevel=bevel)

    # the crown shell: the flat top, the faceted sides, swept back to its low back edge; its front comes to
    # the brow's V point
    sym("tcr", [(425, 132, 1020), (425, 150, 820), (400, 200, 690), (380, 330, 662), (510, 192, 980), (545, 245, 1010),
                (545, 255, 760), (500, 300, 700), (338, 300, 1215), (390, 300, 1210), (500, 250, 1150), (545, 248, 1100)], "lt")
    # the crown's central strip, standing just proud, narrowing to the brow
    sym("tcs", [(425, 128, 1025), (425, 140, 840), (388, 300, 1222), (388, 296, 1150)], "lt", bevel=0.0)
    # the brow band: across under the crown's front edge, the V down to the nose block
    sym("tbr", [(545, 252, 1100), (545, 285, 1060), (372, 335, 1252), (338, 340, 1256), (520, 300, 700), (520, 340, 700),
                (372, 315, 1292), (358, 382, 1292), (338, 385, 1292)], "lt")
    # the cheek band under the eyes, its V's chamfered foot
    sym("tch", [(545, 300, 1080), (545, 345, 1040), (372, 410, 1226), (338, 410, 1229), (372, 436, 1210), (338, 438, 1212),
                (500, 365, 900), (520, 320, 900)], "lt")
    # the flares over the ears
    sym("tfl", [(560, 230, 1000), (630, 300, 980), (630, 345, 950), (590, 368, 900), (545, 250, 850), (545, 362, 850),
                (600, 300, 780)], "lt")
    # the jaw: projecting forward and down, the chin; the dark mouth plate in its V
    sym("tjw", [(400, 435, 1236), (372, 520, 1241), (338, 520, 1243), (475, 550, 1150), (470, 430, 1080), (338, 630, 1190),
                (372, 630, 1190), (400, 600, 1215), (487, 400, 1000), (470, 550, 980)], "lt")
    sym("tmo", [(400, 437, 1248), (372, 516, 1253), (338, 516, 1255), (338, 440, 1252), (400, 440, 1238), (338, 445, 1240)], "dk", bevel=0.0)
    # the neck
    sym("tnk", [(470, 550, 835), (470, 550, 1075), (460, 665, 840), (460, 665, 1070)], "fr", bevel=0.0)
    # the eye recesses (V3's blue): under the crown's front edge, above the brow band
    for sxx in (1.0, -1.0):
        q = [(377, 302, 1240), (512, 253, 1125), (512, 263, 1125), (377, 313, 1240)]
        q += [(fx, py, sz - 40) for (fx, py, sz) in q]
        if sxx < 0:
            q = [(2 * TFC - fx, py, sz) for (fx, py, sz) in q]
        hull("tey", [P(*c) for c in q], "visor", part="head", bevel=0.0)
    # the ear discs, centred on the side view's circle
    for sxx in (1.0, -1.0):
        ex = (532 - TFC) * TK
        c = P(532, 405, 955)
        prism("ear", (sxx * ex, c[1], c[2]), 37 * TK, 0.36, "x", "fr", part="head", sides=12)
        prism("ear_cap", (sxx * (ex + 0.19), c[1], c[2]), 26 * TK, 0.03, "x", "groove", part="head", sides=12, bevel=0.0)
else:  # "crest" (the Developer 2026-10-14: after their reference sheet), round 2, cleaner (the Developer: "a bit of
    # a mess"): few, whole shapes as the reference's: ONE upper shell (its top the crest ridge, its front
    # coming to the V over the eyes, its sides flaring out over the ears, swept back), the dark recessed face
    # under it with the eye slits along the shell's lower edge, ONE faceted snout projecting forward and down
    # with a keel, the ear discs tucked under the flares.
    shell = [(0.0, 1.32, -0.3), (0.0, 1.3, 0.3), (0.0, 1.02, 0.86), (0.0, 0.84, -1.04), (0.0, 0.64, -1.06)]
    for sx in (-1.0, 1.0):
        shell += [(sx * x, y, z) for (x, y, z) in (
            (0.34, 1.22, -0.45), (0.36, 1.2, 0.35), (0.3, 0.95, 0.85),  # the crown's flats beside the ridge
            (0.6, 1.0, -0.4), (0.62, 0.98, 0.45),  # its shoulders
            (0.48, 0.8, -0.92), (0.66, 0.66, -0.62),  # the brow's V, rising out from the centre point
            (0.78, 0.5, -0.3), (0.76, 0.5, 0.2), (0.6, 0.62, 0.7),  # the flares over the ears, swept back
            (0.5, 0.42, -0.5))]
    hull("hsh", hs(shell), "lt", part="head", bevel=0.02)
    face = ring(0.05, 0.42, -0.86, 0.55, 0.16) + ring(0.66, 0.46, -0.88, 0.55, 0.18)
    hull("hfc", hs(face), "dk", part="head", bevel=0.0)
    for sx in (-1.0, 1.0):  # the eye slits: along the shell's lower V edge, on the dark face
        eye = [(sx * x, y, z) for (x, y, z) in ((0.1, 0.62, -1.0), (0.1, 0.68, -1.0), (0.46, 0.76, -0.86), (0.46, 0.7, -0.86))]
        eye += [(px, py, pz + 0.12) for (px, py, pz) in eye]
        hull("hey", hs(eye), "visor", part="head", bevel=0.0)
    snout = [(0.0, 0.58, -1.12), (0.0, 0.1, -1.4), (0.0, -0.22, -1.3)] + [(sx * x, y, z) for sx in (-1, 1) for (x, y, z) in (
        (0.36, 0.5, -0.86), (0.3, 0.12, -1.16), (0.14, -0.24, -1.2), (0.4, -0.08, -0.62), (0.44, 0.3, -0.56))]
    hull("hsn", hs(snout), "lt", part="head", bevel=0.02)
    hull("hjw", hs([(sx * x, y, z) for sx in (-1, 1) for (x, y, z) in ((0.3, -0.12, -0.6), (0.1, -0.26, -1.16), (0.3, -0.02, -0.25), (0.12, -0.3, -0.5))]), "dk", part="head", bevel=0.0)
    for sx in (-1.0, 1.0):
        prism("ear", (sx * 0.68 * HS, 0.36 * HS, -0.12 * HS), 0.24 * HS, 0.2 * HS, "x", "fr", part="head")
        prism("ear_cap", (sx * 0.785 * HS, 0.36 * HS, -0.12 * HS), 0.15 * HS, 0.03 * HS, "x", "groove", part="head", bevel=0.0)
prism("neck", (0.0, -0.15 * HS, 0.1 * HS), 0.45 * HS, 0.7 * HS, "y", "fr", part="head")
_hb = [l["v"][i:i + 3] for l in parts["head"] for i in range(0, len(l["v"]), 3)]
# --- The Shiranui's crests (the Developer 2026-10-20, the "SHIRANUI (ADAPTED)" sheet): a tall central blade up
# off the brow, raked back, and an ear crest swept back and up from each ear pod. Thin white blades, sharp edges
# (their leading edge to a line), their roots sunk into the shell. (The Kagerou's head as it is underneath: the
# crown tops out at y 1.39 over z 0, the brow at y ~1.1 at z -0.8; the ear pods at (+-0.91, 0.34, 0), r 0.36.)
CREST = True
CREST_CENTRAL = False  # (the Developer 2026-10-20: "it has no central crest": the blade off; the ear crests stay)
CREST_TIP = (2.8, 0.5)  # the central blade's tip: y, z (up and back)
EAR_CREST_TIP = (1.15, 1.42, 1.65)  # (round 2, GPT's check: longer and flatter, reaching behind the skull)  # each ear crest's tip: |x|, y, z
if CREST:
    if CREST_CENTRAL:
        # the central blade: a thin wedge, its root along the crown's centre line from the brow back
        t0, t1 = 0.07, 0.012  # half thickness at the root, at the tip
        root = [(-0.8, 1.04), (-0.55, 1.22), (-0.2, 1.32), (0.1, 1.34)]  # (z, y): just under the crown's surface
        ty, tz = CREST_TIP
        pts = [(0.0, root[0][1], root[0][0] - 0.06)]  # (the leading edge to a line)
        pts += [(sx * t0, y, z) for (z, y) in root[1:] for sx in (-1, 1)]
        pts += [(sx * t1, ty, tz) for sx in (-1, 1)] + [(0.0, ty + 0.04, tz + 0.02)]
        pts += [(sx * 0.03, 1.95, -0.2) for sx in (-1, 1)]  # (the leading edge's line from the brow to the tip, swept)
        pts += [(sx * 0.035, 2.0, 0.3) for sx in (-1, 1)]  # (the trailing edge, cut back under the tip: a slender blade, the sheet)
        hull("hcrest", pts, "lt", part="head", bevel=0.0)
        # a navy root fairing where it meets the crown
        hull("hcrestr", [(sx * 0.11, y, z) for (z, y) in ((-0.7, 1.1), (0.15, 1.3)) for sx in (-1, 1)] +
             [(sx * 0.11, y - 0.12, z) for (z, y) in ((-0.7, 1.1), (0.15, 1.3)) for sx in (-1, 1)] +
             [(sx * 0.06, y + 0.1, z) for (z, y) in ((-0.55, 1.22), (0.1, 1.38)) for sx in (-1, 1)], "dk", part="head", bevel=0.0)
    for sxe in (-1.0, 1.0):
        # each ear crest: off the pod's upper rear, swept back and up, splayed a little outward; flat, thin across
        ex, ey_, ez_ = HEAD_EAR
        bx = ex - 0.05
        tx, ty2, tz2 = EAR_CREST_TIP
        rt = [(bx, ey_ + 0.3, ez_ - 0.2), (bx, ey_ + 0.12, ez_ + 0.3), (bx - 0.02, ey_ + 0.4, ez_ + 0.15)]
        mid = [(bx + 0.06, ey_ + 0.75, ez_ + 0.35), (bx + 0.08, ey_ + 0.45, ez_ + 0.75)]
        ear = []
        for (x, y, z) in rt:
            ear += [(sxe * (x - 0.05), y, z), (sxe * (x + 0.05), y, z)]
        for (x, y, z) in mid:
            ear += [(sxe * (x - 0.025), y, z), (sxe * (x + 0.025), y, z)]
        ear += [(sxe * tx, ty2, tz2)]
        hull("hecrest", ear, "lt", part="head", bevel=0.0)

# --- Arms (each part in its own frame: the upper arm's origin the shoulder joint, the forearm's the
# elbow; MechModel.RIG: the elbow 3.4 below the shoulder, the grip 3.3 below the elbow; -z the front,
# +x the right). After the reference (dark upper arms with a slim white plate on the outer front;
# long white forearm guards with an outer blade rising past the elbow, a navy inset and a red light)
# and the Kagerou's (a slim frame upper arm with an accent band, big flaring forearm armour).
for sx, k in ((1.0, "r"), (-1.0, "l")):
    def m(pts):
        return [(sx * x, y, z) for (x, y, z) in pts]

    arm, fore, fist = "arm" + k, "fore" + k, "fist" + k
    # Upper arm: the shoulder drum (in the pauldron's arch), a tapered navy limb, a white plate down its
    # outer front with a red band low on it, a frame ring above the elbow.
    prism("sdrum", (0.0, 0.0, 0.0), 0.62, 1.2, "x", "fr", part=arm)
    ua = ring(-0.45, 0.5, -0.55, 0.55, 0.18) + ring(-1.9, 0.48, -0.52, 0.52, 0.18) + ring(-2.95, 0.4, -0.45, 0.45, 0.15)
    hull("ua" + k, ua, "dk", part=arm, bevel=0.05)
    # the white sheath round it (the Developer: encapsulate the bare upper arm): a front and a rear
    # half-shell, a seam between them down each side, tapering to the elbow; the navy shows at the
    # shoulder and the elbow ends.
    for zf, zb in ((-0.66, -0.02), (0.03, 0.62)):
        sh = []
        for y, hw, t in ((-0.72, 0.6, 0.0), (-1.1, 0.64, 0.0), (-2.45, 0.56, 0.04), (-2.82, 0.5, 0.08)):
            z0, z1 = zf + (t if zf < 0 else 0.0), zb - (t if zb > 0 else 0.0)
            ch = 0.16
            sh += [(-hw + ch, y, z0), (hw - ch, y, z0), (hw, y, z0 + ch), (hw, y, z1 - ch), (hw - ch, y, z1), (-hw + ch, y, z1), (-hw, y, z1 - ch), (-hw, y, z0 + ch)]
        hull("uas" + k, m([(x, y, (z if abs(z) > 0.05 else z)) for (x, y, z) in sh]), "lt", part=arm, bevel=0.035)
    hull("uar" + k, ring(-3.0, 0.43, -0.48, 0.48, 0.15) + ring(-3.2, 0.43, -0.48, 0.48, 0.15), "fr", part=arm, bevel=0.03)

    # Forearm: the elbow drum, a chunky tapered white bracer, the outer blade (a fin from past the
    # elbow down to the wrist, its point up and forward), a raised navy panel on the blade with a red
    # light, a navy cap on the elbow's back, a frame cuff at the wrist.
    prism("edrum", (0.0, 0.0, 0.0), 0.48, 1.0, "x", "fr", part=fore)
    br = (ring(-0.2, 0.7, -0.72, 0.74, 0.16) + ring(-0.9, 0.8, -0.84, 0.82, 0.18) + ring(-2.45, 0.62, -0.66, 0.64, 0.15)
          + ring(-2.85, 0.5, -0.56, 0.56, 0.13))
    hull("br" + k, br, "lt", part=fore, bevel=0.05)
    blade = []
    for x in (0.6, 0.98):
        t = 0.0 if x < 0.9 else 0.06  # (the outer face a touch smaller: a bevelled fin)
        blade += [(x, 0.95 - t, -0.28), (x, 0.55 - t, 0.18), (x, -2.55 + t, -0.86 + t), (x, -2.95 + t, 0.46 - t), (x, -1.2, -0.92 + t)]
    if FORE_BLADE:
        hull("blade" + k, m(blade), "lt", part=fore, bevel=0.04)
    panel = []
    for x in (0.94, 1.04):
        panel += [(x, 0.15, -0.38), (x, 0.15, -0.02), (x, -2.25, -0.62), (x, -2.25, 0.1)]
    if FORE_PANEL:
        hull("bpanel" + k, m(panel), "dk", part=fore, bevel=0.02)
    hull("ecap" + k, [(x, y, z) for x in (-0.42, 0.42) for (y, z) in ((0.35, 0.5), (0.35, 0.72), (-0.55, 0.8), (-0.55, 0.62))], "dk", part=fore, bevel=0.04)
    hull("cuff" + k, ring(-2.82, 0.47, -0.5, 0.5, 0.16) + ring(-3.05, 0.45, -0.48, 0.48, 0.16), "fr", part=fore, bevel=0.03)
    if FORE_DAGGER:
        # The dagger housing (the Developer's paint-over 2026-10-20): a long dark-grey slab down the bracer's
        # outer face from below the elbow to the wrist, a little proud, a dark seam round it, a latch at its top
        # and a release block at its foot. It sits on the bracer's surface (DAG_SURF: its outer x by y, measured).
        def dsurf(y):
            for (y0, x0), (y1, x1) in zip(DAG_SURF, DAG_SURF[1:]):
                if y1 <= y <= y0:
                    return x0 + (x1 - x0) * (y0 - y) / (y0 - y1)
            return DAG_SURF[-1][1]

        def dslab(y0, y1, z0, z1, lift0, lift1, col, n=6, straight=None, ch=0.0):
            """From the armour's surface (+lift0, following its curve) out to +lift1; straight: the outer face
            a straight line at that x instead (the Developer 2026-10-20: the housing straight, built up off the
            curving armour behind it, not following it)."""
            pts = []
            for j in range(n + 1):
                y = y0 + (y1 - y0) * j / n
                x = dsurf(y)
                xo = straight if straight is not None else x + lift1
                pts += [(x + lift0, y, z) for z in (z0, z1)] + [(xo, y, z) for z in (z0 + ch, z1 - ch)]  # (ch: the outer edges chamfered)
            hull("dag" + k, m(pts), col, part=fore, bevel=0.0)
        DXO = 0.9  # the scabbard's straight outer face (x): close over the knife's blade (MechV3.SHEATH_AT x 0.83; the Developer 2026-10-20: slimmer, it only stows a blade)
        # (round 2, the Developer: it must look like it sheathes the Type-65, the hilt showing on the lower
        # forearm: a scabbard from below the elbow to its open mouth at mid-forearm, the knife's blade inside it;
        # below the mouth a dark channel the hilt rests in down to the cuff. The knife itself: MechV3.SHEATH_*)
        dslab(0.04, -1.6, -0.235, 0.235, -0.06, 0.0, "groove", straight=DXO - 0.06)  # the seam round the scabbard's foot (straight too)
        dslab(0.02, -1.56, -0.2, 0.2, -0.04, 0.0, "fr", straight=DXO, ch=0.05)  # the scabbard (the blade inside, closed up at the elbow)
        dslab(-1.5, -1.64, -0.22, 0.22, -0.04, 0.0, "groove", straight=DXO + 0.025, ch=0.04)  # its mouth's collar
        dslab(-0.5, -0.6, -0.21, 0.21, 0.02, 0.0, "groove", straight=DXO + 0.015, ch=0.045)  # a retaining band round it
        dslab(-1.64, -2.74, -0.16, 0.16, -0.05, 0.012, "groove")  # the channel the hilt lies in
    # The fist (MechV3 adds it only for a rifle with no hands of its own).
    hull("fist" + k, [(x, y, z) for x in (-0.45, 0.45) for y in (-2.75, -3.65) for z in (-0.45, 0.45)], "fr", part=fist, bevel=0.12)

# --- Bare hands (the hand's own frame: the grip point at the origin, 3.3 below the elbow; the palm
# toward the body, the fingers down, -z the front): shown when the machine carries nothing
# (MechModel.set_unarmed); they replace MechModel's box hands on V3. A palm with a navy back plate
# and knuckle guard, four fingers in three segments curling in toward the palm (the index a touch
# longer, the little finger shorter), a two-segment thumb at the front.
def seg(name, top, bot, tx, tz, z, col, part):
    """A finger segment: a box sheared from its top centre (x, y) to its bottom centre, half
    thickness tx (x) and half width tz (z), at z."""
    pts = []
    for (cx, cy), t in ((top, 1.0), (bot, 0.88)):
        pts += [(cx + sx_ * tx * t, cy, z + sz_ * tz * t) for sx_ in (-1, 1) for sz_ in (-1, 1)]
    hull(name, pts, col, part=part, bevel=0.035)


for sx, k in ((1.0, "r"), (-1.0, "l")):
    part = "hand" + k
    inw = -sx  # (toward the body: the palm's side, as MechModel's hands)

    def m(pts):
        return [(sx * x, y, z) for (x, y, z) in pts]

    # the wrist: a dark joint drum between the forearm's cuff and the palm (its axis across the hand)
    prism("wrist" + k, (0.0, 0.4, 0.0), 0.26, 0.62, "z", "groove", part=part)
    hull("wristb" + k, [(x, y, z) for x in (-0.2, 0.2) for y in (0.2, 0.62) for z in (-0.16, 0.16)], "fr", part=part, bevel=0.04)
    palm = [(x, y, z) for x in (-0.22, 0.2) for (y, zw) in ((0.26, 0.4), (-0.42, 0.5)) for z in (-zw, zw)]
    hull("palm" + k, m(palm), "fr", part=part, bevel=0.05)
    back = [(x, y, z) for x in (0.17, 0.34) for (y, zw) in ((0.2, 0.38), (-0.34, 0.47)) for z in (-zw, zw)]
    hull("hback" + k, m(back), "dk", part=part, bevel=0.05)
    knuck = [(x, y, z) for x in (-0.12, 0.33) for y in (-0.36, -0.56) for z in (-0.5, 0.5)]
    hull("knuck" + k, m(knuck), "dk", part=part, bevel=0.05)
    for j, (z, f) in enumerate(((-0.36, 1.04), (-0.12, 1.0), (0.12, 0.97), (0.36, 0.88))):
        c = [(0.0, -0.52), (-0.04, -0.52 - 0.38 * f), (-0.06, -0.93 * f - 0.02), (-0.17, -0.93 * f - 0.28 * f),
             (-0.19, -1.24 * f), (-0.33, -1.24 * f - 0.17 * f)]
        for a in range(3):
            (x0, y0), (x1, y1) = c[a * 2], c[a * 2 + 1]
            seg("fin%s%d%d" % (k, j, a), (sx * x0, y0 - 0.04), (sx * x1, y1 + 0.03), 0.15 - a * 0.015, 0.1, z, "fr", part)
            # the joint above each segment (the knuckle, then the two finger joints): a dark drum
            # across the finger, the segments hinging on it
            jx, jy = (c[a * 2 - 1] if a else (0.0, -0.5))
            jx2, jy2 = c[a * 2]
            prism("fj%s%d%d" % (k, j, a), (sx * (jx + jx2) * 0.5, (jy + jy2) * 0.5 if a else -0.5, z), 0.085 - a * 0.008, 0.17, "z", "groove", part=part, sides=6, bevel=0.0)
    for a, (p0, p1) in enumerate((((-0.04, 0.22, -0.4), (-0.2, -0.18, -0.6)), ((-0.21, -0.2, -0.61), (-0.33, -0.5, -0.68)))):
        (x0, y0, z0), (x1, y1, z1) = p0, p1
        pts = []
        for (x, y, z), t in (((x0, y0, z0), 1.0), ((x1, y1, z1), 0.85)):
            pts += [(sx * (x + dx * t), y, z + dz * t) for dx in (-0.13, 0.13) for dz in (-0.12, 0.12)]
        hull("thumb%s%d" % (k, a), pts, "fr", part=part, bevel=0.035)
        prism("tj%s%d" % (k, a), (sx * x0, y0, z0), 0.1, 0.22, "x", "groove", part=part, sides=6, bevel=0.0)  # its joint

# --- Girdle (the hips frame: the hips node at the origin; the hip joints at (+-1.4, -0.3, 0); the
# torso's waist from y 0.35 up). After the reference: a sculpted navy pelvis narrowing to the crotch;
# a white front plate tapering down like a small shield and a smaller white rear plate, each hinged
# along its top (MechV3.pose_extra lifts them with the thighs); white side plates flaring out over
# each thigh's outer top, navy trim behind, on pivots at the hip joints following each thigh (70%) so a
# stride never cuts through them; the jump units' hardpoints on its back. (No rack rails: the Developer.)
pelvis = (ring(0.55, 1.15, -0.85, 0.95, 0.3) + ring(0.1, 1.45, -1.0, 1.05, 0.38) + ring(-0.55, 1.22, -0.92, 0.92, 0.36)
          + ring(-0.98, 0.5, -0.62, 0.62, 0.2))
hull("pelvis", pelvis, "dk", part="hips", bevel=0.05)
hull("keel", ring(-0.95, 0.38, -0.5, 0.75, 0.14) + ring(-1.25, 0.3, -0.4, 0.6, 0.12), "fr", part="hips", bevel=0.03)
for sx in (-1.0, 1.0):
    # the jump unit's hardpoint on the pelvis's back, either side of the rear plate (MechV3.UNIT_MOUNT:
    # the unit's socket meets its face at z 1.0)
    hull("jmount", [(sx * x, y, z) for x in (0.95, 1.8) for (y, z) in ((-0.4, 0.8), (-0.4, 1.0), (-0.98, 0.7), (-0.98, 1.0))], "dk", part="hips", bevel=0.04)

# Front plate (pivot (0, 0.3, -1.3) on the hips: its hinge): a white shield, a centre keel, chamfered
# lower corners.
fp = []
for y, w, zc in (((0.05, 0.82, -0.2), (-0.7, 0.6, -0.28), (-1.5, 0.26, -0.22), (-1.95, 0.04, -0.12)) if S94_SLEEK else
                 ((0.05, 0.78, -0.2), (-0.7, 0.62, -0.26), (-1.45, 0.34, -0.18), (-1.62, 0.2, -0.1))):
    fp += [(-w, y, zc + 0.12), (w, y, zc + 0.12), (0.0, y, zc - 0.06), (-w, y, 0.22), (w, y, 0.22)]
hull("hipf", fp, "lt", part="hipf", bevel=0.04)
# Rear plate (pivot (0, 0.25, 1.05)): a smaller white trapezoid.
rp = []
for y, w in ((0.05, 0.6), (-0.95, 0.42)):
    rp += [(sx_ * w, y, z) for sx_ in (-1, 1) for z in (-0.12, 0.16)]
rp += [(0.0, -0.45, 0.24)]
hull("hipb", rp, "lt", part="hipb", bevel=0.04)
# Side plates (pivots at the hip joints): flaring out and down over the thigh's outer top, swept back.
for sx, part in ((1.0, "tasr"), (-1.0, "tasl")):
    def m(pts):
        return [(sx * x, y, z) for (x, y, z) in pts]

    outer = [(0.32, 0.8, -1.02), (0.42, 0.85, 0.72), (1.3, -1.45, -0.98), (1.36, -1.2, 0.6), (1.34, -1.9, -0.22)]
    if S94_SLEEK:  # (the Shiranui's: a longer blade, its point lower and swept back)
        outer = [(0.32, 0.8, -1.0), (0.42, 0.85, 0.72), (1.3, -1.4, -0.92), (1.38, -1.2, 0.66), (1.42, -2.35, 0.1)]
        if SKIRT_TRACED:  # (round 3, the sheet's front view: long blades flaring out and down over the thighs, a point below)
            outer = [(0.3, 0.85, -1.05), (0.45, 0.9, 0.7), (1.55, -1.6, -1.0), (1.7, -1.4, 0.6), (1.95, -3.1, -0.3)]
    plate = outer + [(x - 0.28, y, z) for (x, y, z) in outer]
    def yaw(pts, a=math.radians(24.0), push=0.14):  # (turned to face front-outward, as the reference's: seen broad from the front)
        return [(x * math.cos(a) - z * math.sin(a) + push, y, x * math.sin(a) + z * math.cos(a)) for (x, y, z) in pts]

    plate = yaw(plate)
    hull("tas_" + part, m(plate), "lt", part=part, bevel=0.04)
    trim = [(x - 0.22, y - 0.16, z + (0.12 if z > 0 else -0.1)) for (x, y, z) in outer] + [(x - 0.38, y - 0.12, z) for (x, y, z) in outer]
    hull("tast_" + part, m(yaw(trim)), "dk", part=part, bevel=0.03)

# --- Legs (each part in its own frame: the thigh's origin the hip joint, the shin's the knee, the
# foot's the ankle; MechModel.RIG: the thigh 4.4, the shin 4.6, the ankle 1.2 above the sole; -z the
# front). Redesigned after the reference (the Developer: "go more closely by the reference"): big
# faceted white thighs tapering hard to the knee, a navy panel on their inner side; a large pointed
# knee shield (flat top, the point down) over a dark knee actuator; the shin's white shell with a navy
# channel down its inner front (wide under the knee, narrowing to the ankle), the calf bulging out
# behind mid-shin with a crease down its back, a dark actuator behind the knee; the ankle a dark drum
# with a white guard over its front; the foot a chunky dark sole and heel, a white upper sloping from
# the ankle down to the toe.
def ringz(z, hw, y0, y1, ch, ox=0.0):
    """An octagonal section across the foot (x / y) at z: half width hw, from y0 up to y1."""
    return [(ox - hw + ch, y0, z), (ox + hw - ch, y0, z), (ox + hw, y0 + ch, z), (ox + hw, y1 - ch, z),
            (ox + hw - ch, y1, z), (ox - hw + ch, y1, z), (ox - hw, y1 - ch, z), (ox - hw, y0 + ch, z)]


def fsec(f, hx, y0, y1, ch):
    """A foot section f forward of the ankle (z = -f): half width hx, from y0 up to y1."""
    return ringz(-f, hx, y0, y1, min(ch, hx * 0.9, (y1 - y0) * 0.45))


for sx, k in ((1.0, "r"), (-1.0, "l")):
    thigh, shin, foot = "thigh" + k, "shin" + k, "foot" + k

    def m(pts):
        return [(sx * x, y, z) for (x, y, z) in pts]

    if LEGS_R5:
        # Round 5's legs (the Developer's concept art-inbox/shiranui/concept_4view.webp; sizes from the Meshy reference
        # measured into these frames, filled out toward the Kagerou's: "too skinny"). Each part in its own frame (RIG:
        # the thigh 4.4 hip to knee, the shin 4.6 knee to ankle, the ankle 1.2 over the sole; -z the front; +x out).
        # Joints and frames kept.
        prism("hdrum", (0.0, 0.0, 0.0), 0.58, 1.1, "x", "fr", part=thigh)
        hull("tframe" + k, ring(-0.2, 0.5, -0.5, 0.5, 0.16) + ring(-4.3, 0.42, -0.45, 0.45, 0.14), "fr", part=thigh, bevel=0.04)
        # Thigh: a slim upper shell (a ridge down its front, chamfered corners), easing out from the hip; over its lower
        # half the concept's big angular knee plate: broad across the knee, its point down over the kneecap, a dark
        # slot cut diagonally across its front; a navy panel behind the knee.
        hull("tsh" + k, m(ring(-0.35, 0.62, -0.72, 0.66, 0.24, 0.06) + ring(-1.5, 0.68, -0.84, 0.74, 0.28, 0.08)
                          + ring(-2.8, 0.6, -0.74, 0.66, 0.26, 0.06) + ring(-3.95, 0.42, -0.52, 0.5, 0.16, 0.04)
                          + [(0.07, -1.5, -1.02), (0.06, -2.8, -0.92)]), "lt", part=thigh, bevel=0.03)
        KF = [(-0.5, -2.3), (0.74, -2.15), (0.8, -3.0), (0.4, -4.25), (0.08, -4.72), (-0.28, -4.25), (-0.6, -3.1)]
        kp = m(kite_plate(KF, -0.5, -0.98, -1.16))
        slot = m([(x + dx, y + dy, z) for (x, y) in ((-0.42, -2.75), (0.38, -3.85)) for (dx, dy) in ((-0.09, 0.07), (0.09, -0.07)) for z in (-1.6, -0.97)])
        carve("kplate" + k, hull_bm(kp, 0.03), [slot], "lt", "dk", part=thigh)
        hull("tback" + k, m([(x, y, z) for (x, y, z) in ((-0.42, -2.5, 0.6), (0.48, -2.5, 0.6), (-0.3, -2.7, 0.8), (0.36, -2.7, 0.8),
                                                          (-0.26, -4.1, 0.45), (0.3, -4.1, 0.45), (-0.16, -4.0, 0.66), (0.2, -4.0, 0.66))]), "dk", part=thigh, bevel=0.02)
        hull("tin" + k, m([(-0.72, y, z) for y in (-0.7, -2.3) for z in (-0.45, 0.42)] + [(-0.66, y, z) for y in (-0.7, -2.3) for z in (-0.45, 0.42)]), "dk", part=thigh, bevel=0.0)
        # Shin: a long front blade (a ridge down it, narrowing to the ankle), the concept's big calf swelling behind
        # (its peak a third of the way down, a flat back panel), a dark ankle with a white cuff guard behind it and a
        # dark notch at its front.
        prism("kdrum", (0.0, 0.0, 0.0), 0.62, 1.32, "x", "groove", part=shin)
        hull("sframe" + k, ring(0.2, 0.46, -0.48, 0.48, 0.15) + ring(-4.1, 0.38, -0.42, 0.42, 0.13), "fr", part=shin, bevel=0.04)
        # (one sleek shell: the calf swelling out behind and to the sides a third of the way down, tapering hard to a
        # slim ankle; a ridge down the front)
        hull("shell" + k, m(ring(-0.3, 0.58, -0.8, 0.62, 0.22, 0.04) + ring(-1.25, 0.8, -0.86, 1.28, 0.34, 0.1)
                            + ring(-2.3, 0.66, -0.8, 1.02, 0.3, 0.06) + ring(-3.4, 0.44, -0.66, 0.5, 0.18, 0.02)
                            + ring(-3.85, 0.4, -0.6, 0.44, 0.15)
                            + [(0.04, -0.5, -0.98), (0.04, -1.6, -1.0), (0.02, -3.2, -0.82)]), "lt", part=shin, bevel=0.03)
        hull("kcap" + k, m(kite_plate([(-0.42, 0.45), (0.46, 0.45), (0.4, -0.35), (0.04, -0.85), (-0.36, -0.35)], -0.55, -0.92, -1.04)), "lt", part=shin, bevel=0.02)
        hull("cso" + k, m(kite_side([(-0.5, -0.55), (0.7, -0.5), (1.15, -1.3), (0.86, -2.55), (0.18, -3.05), (-0.48, -2.3)], 0.6, 0.86, 0.96)), "lt", part=shin, bevel=0.02)
        hull("csi" + k, m(kite_side([(-0.42, -0.8), (0.55, -0.75), (0.95, -1.4), (0.66, -2.4), (-0.36, -2.2)], -0.52, -0.72, -0.8)), "lt", part=shin, bevel=0.02)
        hull("cslot" + k, m([(x, y, z) for x in (-0.1, 0.14) for (y, z) in ((-1.25, 1.33), (-2.4, 1.0), (-1.25, 1.12), (-2.4, 0.84))]), "dk", part=shin, bevel=0.0)
        hull("acuff" + k, ring(-3.65, 0.38, -0.44, 0.44, 0.13) + ring(-4.5, 0.34, -0.4, 0.4, 0.12), "dk", part=shin, bevel=0.03)
        hull("aguard" + k, m([(x, y, z) for x in (-0.44, 0.48) for (y, z) in ((-3.3, 0.36), (-4.3, 0.4))] + [(x, y, z) for x in (-0.3, 0.34) for (y, z) in ((-3.35, 0.66), (-4.15, 0.74))]
                             + [(0.02, -3.7, 0.84)]), "lt", part=shin, bevel=0.02)
        # Foot: the concept's: a navy sole with a deep heel block; a long white toe wedge to a sharp point (a ridge down
        # it), a shorter outer toe beside it; a tall guard over the ankle's front, sloping down into the toe; a white
        # heel block behind the ankle, its top raked up to the back.
        prism("adrum", (0.0, 0.0, 0.0), 0.46, 1.1, "x", "groove", part=foot)
        for sx_ in (-1.0, 1.0):
            prism("aring", (sx_ * 0.58, 0.0, 0.0), 0.28, 0.08, "x", "dk", part=foot, bevel=0.0)
        plan = [(0.0, -3.45), (0.5, -2.4), (0.86, -1.0), (0.86, 1.0), (0.66, 1.6), (-0.66, 1.6), (-0.86, 1.0), (-0.86, -1.0), (-0.5, -2.4)]
        hull("sole" + k, m([(x, -1.2, z) for (x, z) in plan] + [(x * 0.95, -0.92 if z < -1.2 else -0.82, z) for (x, z) in plan]), "dk", part=foot, bevel=0.03)
        hull("hblock" + k, m([(x, y, z) for x in (-0.7, 0.7) for (y, z) in ((-1.2, 0.5), (-1.2, 1.55), (-0.6, 0.5), (-0.6, 1.6))]), "dk", part=foot, bevel=0.03)
        hull("instep" + k, m([(0.0, 0.0, -1.0), (0.0, -0.42, -1.95)] + [(sx_ * x, y, z) for sx_ in (-1, 1) for (x, y, z) in ((0.5, -0.2, -0.75), (0.56, -0.62, -1.0), (0.42, -0.66, -2.05), (0.3, -0.36, -1.85))]), "lt", part=foot, bevel=0.02)
        hull("solenotch" + k, m([(x, y, z) for x in (-0.9, 0.9) for y in (-1.21, -0.95) for z in (-0.95, -0.75)]), "groove", part=foot, bevel=0.0)
        hull("toe" + k, m([(0.0, -0.4, -1.7), (0.0, -0.72, -2.7), (0.0, -0.98, -3.5)]
                          + [(sx_ * x, y, z) for sx_ in (-1, 1) for (x, y, z) in ((0.52, -0.82, -0.9), (0.46, -0.88, -2.3), (0.12, -0.96, -3.3))]
                          + [(sx_ * 0.4, -0.35, -0.85) for sx_ in (-1, 1)]), "lt", part=foot, bevel=0.03)
        hull("toe2" + k, m([(0.78, -0.86, -0.7), (0.92, -0.88, -1.6), (0.86, -1.0, -2.45), (0.5, -0.88, -1.5), (0.66, -0.6, -0.8), (0.82, -0.62, -1.2)]), "lt", part=foot, bevel=0.02)
        hull("ankg" + k, m([(sx_ * x, y, z) for sx_ in (-1, 1) for (x, y, z) in ((0.56, 0.62, -0.58), (0.62, -0.25, -0.86), (0.5, -0.5, -1.15), (0.5, 0.75, -0.25))]
                           + [(0.0, 0.3, -0.98)]), "lt", part=foot, bevel=0.03)
        hull("heel" + k, m([(sx_ * x, y, z) for sx_ in (-1, 1) for (x, y, z) in ((0.62, -0.62, 0.5), (0.64, -0.62, 1.58), (0.56, 0.35, 0.62), (0.56, 0.62, 1.42))]), "lt", part=foot, bevel=0.03)
        continue
    if LEGS_TRACE:
        # Round 4: the joints and frames kept (the skeleton's), every shell from the trace (x mirrored for the left)
        prism("hdrum", (0.0, 0.0, 0.0), 0.58, 1.1, "x", "fr", part=thigh)
        hull("tframe" + k, ring(-0.2, 0.5, -0.5, 0.5, 0.16) + ring(-4.3, 0.42, -0.45, 0.45, 0.14), "fr", part=thigh, bevel=0.04)
        prism("kdrum", (0.0, 0.0, 0.0), 0.62, 1.32, "x", "groove", part=shin)
        hull("sframe" + k, ring(0.2, 0.46, -0.48, 0.48, 0.15) + ring(-4.1, 0.38, -0.42, 0.42, 0.13), "fr", part=shin, bevel=0.04)
        prism("adrum", (0.0, 0.0, 0.0), 0.6, 1.4, "x", "groove", part=foot)
        for pn, part in (("thigh", thigh), ("shin", shin), ("foot", foot)):
            for pl in TRACE[pn]:
                if "rings" in pl:
                    loft_plate(pl["n"] + k, [m(r) for r in pl["rings"]], pl["c"], part=part)
                else:
                    hull(pl["n"] + k, m(pl["p"]), pl["c"], part=part, bevel=0.03)
        continue
    if LEGS_SLEEK:
        # The Shiranui's legs (round 3, the Developer 2026-10-21: traced from the sheet, then adapted: "the legs are
        # less blocky and more sleek, the feet are more angular"). Each part in its own frame (MechModel.RIG: the
        # thigh 4.4 hip to knee, the shin 4.6 knee to ankle, the ankle 1.2 over the sole; -z the front; x out = sx).
        # The joint drums and the frames as they were (slimmer frames), every shell new.
        def mo(pts):  # (x outward = +, mirrored per side)
            return [(sx * x, y, z) for (x, y, z) in pts]
        prism("hdrum", (0.0, 0.0, 0.0), 0.58, 1.1, "x", "fr", part=thigh)
        hull("tframe" + k, ring(-0.2, 0.52, -0.55, 0.55, 0.16) + ring(-4.3, 0.44, -0.48, 0.48, 0.14), "fr", part=thigh, bevel=0.04)
        # Thigh: a slim faceted shell lofted from a kite section (a sharp ridge down the front, the sides raked back,
        # a flat back), easing in at the hip and tapering to the knee; a navy inner panel; an angled white plate on
        # the outer side, its lower end swept forward to a point above the knee (the sheet's outer thigh plate).
        SEC2 = [(0.0, -0.95), (0.46, -0.66), (0.68, -0.08), (0.6, 0.5), (0.32, 0.72), (-0.32, 0.72), (-0.6, 0.5), (-0.68, -0.08), (-0.46, -0.66)]
        TS2 = ((-0.3, 0.92), (-1.0, 1.0), (-2.2, 0.97), (-3.3, 0.84), (-3.95, 0.72))
        for (y0, k0), (y1, k1) in zip(TS2, TS2[1:]):
            hull("tsh" + k, [(x * kk, yy, -0.05 + z * kk) for (yy, kk) in ((y0, k0), (y1, k1)) for (x, z) in SEC2], "lt", part=thigh, bevel=0.0)
        hull("tin" + k, mo([(-x, y, z) for (x, y) in ((0.74, -0.7), (0.62, -3.5)) for z in (-0.3, 0.35)] +
                           [(-x - 0.06, y, z) for (x, y) in ((0.74, -0.7), (0.62, -3.5)) for z in (-0.3, 0.35)]), "dk", part=thigh, bevel=0.0)
        hull("tout" + k, mo(twoview([(0.58, -0.5), (0.86, -0.75), (0.88, -2.6), (0.66, -3.55), (0.56, -2.9)],
                                    [(-0.75, -0.5), (0.45, -0.65), (0.4, -2.7), (-0.95, -3.5), (-0.85, -1.4)])), "lt", part=thigh, bevel=0.03)
        hull("toutd" + k, mo([(0.95, y, z) for (y, z) in ((-1.2, -0.45), (-1.2, 0.2), (-2.3, -0.55), (-2.3, 0.1))] +
                             [(0.9, y, z) for (y, z) in ((-1.2, -0.45), (-1.2, 0.2), (-2.3, -0.55), (-2.3, 0.1))]), "dk", part=thigh, bevel=0.0)
        # Shin: the knee drum; a slim frame; a slim shell (narrow at the front, the calf behind), a navy channel down its
        # front; a narrow pointed knee guard; an angular white plate on the outer side; a swept calf fin behind (the
        # sheet's side view); the ankle's two dark cuffs.
        prism("kdrum", (0.0, 0.0, 0.0), 0.62, 1.32, "x", "groove", part=shin)
        hull("sframe" + k, ring(0.2, 0.48, -0.5, 0.5, 0.15) + ring(-4.1, 0.4, -0.45, 0.45, 0.13), "fr", part=shin, bevel=0.04)
        sh2 = (ring(-0.5, 0.6, -0.76, 0.55, 0.24) + ring(-1.5, 0.66, -0.82, 0.9, 0.28) + ring(-2.5, 0.64, -0.8, 0.98, 0.28)
               + ring(-3.4, 0.54, -0.7, 0.66, 0.22) + ring(-3.9, 0.48, -0.6, 0.52, 0.18) + [(0.0, y, -0.95) for y in (-0.8, -3.2)])
        hull("shell" + k, sh2, "lt", part=shin, bevel=0.03)
        hull("chan" + k, [(x, y, z) for (y, hw, zf) in ((-0.9, 0.22, -0.9), (-3.3, 0.12, -0.8)) for x in (-hw, hw) for z in (zf - 0.04, zf + 0.2)], "dk", part=shin, bevel=0.0)
        knee2 = []
        for y, hw, zc, ze in ((1.3, 0.34, -0.98, -0.86), (0.45, 0.56, -1.22, -0.98), (-0.45, 0.36, -1.12, -0.95), (-1.55, 0.03, -0.98, -0.92)):
            knee2 += [(-hw, y, ze), (hw, y, ze), (0.0, y, zc), (-hw, y, -0.58), (hw, y, -0.58)]
        hull("knee" + k, knee2, "lt", part=shin, bevel=0.03)
        hull("sout" + k, mo(twoview([(0.55, -0.6), (0.8, -0.9), (0.84, -2.9), (0.62, -3.6), (0.53, -2.4)],
                                    [(-0.62, -0.8), (0.1, -0.7), (0.78, -2.9), (0.45, -3.55), (-0.3, -2.3)])), "lt", part=shin, bevel=0.03)
        hull("fin" + k, twoview([(-0.09, -1.1), (0.09, -1.1), (0.06, -3.4), (-0.06, -3.4)],
                                [(0.85, -1.0), (1.85, -2.55), (1.75, -2.85), (0.8, -3.5)]), "lt", part=shin, bevel=0.0)
        hull("kact" + k, [(x, y, z) for x in (-0.28, 0.28) for (y, z) in ((0.25, 0.45), (0.25, 0.78), (-0.9, 0.5), (-0.9, 0.86))], "dk", part=shin, bevel=0.04)
        hull("cuff" + k, ring(-3.7, 0.52, -0.56, 0.54, 0.18) + ring(-4.12, 0.54, -0.58, 0.56, 0.18), "dk", part=shin, bevel=0.04)
        hull("cuff2" + k, ring(-4.2, 0.5, -0.54, 0.56, 0.18) + ring(-4.62, 0.48, -0.52, 0.54, 0.18), "dk", part=shin, bevel=0.04)
        # Foot: angular (the sheet's: a long pointed wedge): a navy sole, its plan a long pointed diamond (the toe to a
        # point, the heel squared off), thin at the toe; a white top plate faceted to a ridge down its middle, falling
        # from the ankle to the toe's point; a white heel spur swept back and up behind the ankle; a guard over the
        # ankle drum's front; the drum, its rings.
        prism("adrum", (0.0, 0.0, 0.0), 0.6, 1.4, "x", "groove", part=foot)
        for sx_ in (-1.0, 1.0):
            prism("aring", (sx_ * 0.74, 0.0, 0.0), 0.38, 0.1, "x", "dk", part=foot, bevel=0.0)
            prism("acap", (sx_ * 0.78, 0.0, 0.0), 0.18, 0.08, "x", "groove", part=foot, bevel=0.0)
        plan = [(0.0, -3.3), (0.62, -2.3), (0.92, -0.9), (0.9, 0.9), (0.62, 1.55), (-0.62, 1.55), (-0.9, 0.9), (-0.92, -0.9), (-0.62, -2.3)]

        def top_y(z):  # (the sole's top: high at the heel and the ankle, thinning toward the toe)
            return -0.62 if z > -0.6 else -0.62 - (min(-z, 3.3) - 0.6) / 2.7 * 0.4
        hull("sole" + k, [(x, -1.2, z) for (x, z) in plan] + [(x * 0.94, top_y(z), z) for (x, z) in plan], "dk", part=foot, bevel=0.03)
        ridge = [(0.0, 0.42, -0.55), (0.0, -0.66, -2.5), (0.0, -0.86, -3.15)]
        hull("top" + k, ridge + [(sx_ * x, y, z) for sx_ in (-1, 1) for (x, y, z) in ((0.44, 0.05, -0.5), (0.66, -0.62, -1.3), (0.5, -0.86, -2.3), (0.18, -0.9, -3.0))]
             + [(sx_ * 0.5, -0.45, -0.35) for sx_ in (-1, 1)], "lt", part=foot, bevel=0.03)
        hull("ankg" + k, [(sx_ * x, y, z) for sx_ in (-1, 1) for (x, y, z) in ((0.5, 0.55, -0.62), (0.56, -0.1, -0.78), (0.4, 0.7, -0.4))] + [(0.0, 0.25, -0.9)], "lt", part=foot, bevel=0.02)
        hull("heel" + k, [(sx_ * x, y, z) for sx_ in (-1, 1) for (x, y, z) in ((0.55, -0.3, 0.55), (0.6, -0.62, 1.45), (0.4, 0.25, 0.75))]
             + [(sx_ * 0.18, 0.15, 1.95) for sx_ in (-1, 1)], "lt", part=foot, bevel=0.03)
        hull("heelc" + k, [(x, y, z) for x in (-0.36, 0.36) for (y, z) in ((0.3, 0.45), (-0.6, 0.45), (-0.6, 1.2), (0.0, 1.1))], "dk", part=foot, bevel=0.03)
        continue
    # Thigh: the hip drum, the frame, the white shell in two (a seam across it), the navy inner panel.
    prism("hdrum", (0.0, 0.0, 0.0), 0.58, 1.1, "x", "fr", part=thigh)
    hull("tframe" + k, ring(-0.2, 0.6, -0.65, 0.65, 0.18) + ring(-4.3, 0.5, -0.55, 0.55, 0.16), "fr", part=thigh, bevel=0.04)
    # The white shell (the Developer: "remove the seam, make them look better"): ONE piece, lofted from a
    # single cross-section scaled down its length (so every face is flat and clean): a front ridge down its
    # middle, chamfered front and back corners, broad sides, tapering hard to the knee. The navy inner panel
    # follows its inner side.
    SEC = [(0.0, -1.2), (0.5, -1.1), (0.98, -0.62), (1.0, 0.0), (0.96, 0.52), (0.55, 0.94), (0.0, 0.98),
           (-0.55, 0.94), (-0.96, 0.52), (-1.0, 0.0), (-0.98, -0.62), (-0.5, -1.1)]
    TS = ((-0.25, 0.86), (-1.1, 1.0), (-2.2, 0.97), (-3.0, 0.82), (-3.62, 0.62))  # (y, scale)
    TZ = -0.08

    def tsc(y):
        for (y0, k0), (y1, k1) in zip(TS, TS[1:]):
            if y1 <= y <= y0:
                return k0 + (k1 - k0) * (y0 - y) / (y0 - y1)
        return TS[-1][1]
    for (y0, k0), (y1, k1) in zip(TS, TS[1:]):
        hull("tsh" + k, [(x * kk, yy, TZ + z * kk) for (yy, kk) in ((y0, k0), (y1, k1)) for (x, z) in SEC], "lt", part=thigh, bevel=0.0)
    tin = []
    for yy in (-0.6, -3.2):
        kk = tsc(yy)
        tin += [(-sx * (kk * 1.0 + d), yy, TZ + z * kk) for d in (0.0, 0.07) for z in (-0.55, 0.45)]
    hull("tin" + k, tin, "dk", part=thigh, bevel=0.0)

    # Shin: the knee actuator (a dark drum), the shin frame, the white shell (the calf bulging behind
    # mid-shin, a crease down its back), the navy channel down the inner front, the pointed knee
    # shield, the dark actuator behind the knee.
    prism("kdrum", (0.0, 0.0, 0.0), 0.62, 1.32, "x", "groove", part=shin)
    hull("sframe" + k, ring(0.2, 0.55, -0.55, 0.55, 0.16) + ring(-4.1, 0.45, -0.5, 0.5, 0.14), "fr", part=shin, bevel=0.04)
    sh = (ring(-0.55, 0.8, -0.86, 0.6, 0.28) + ring(-1.5, 0.93, -0.95, 1.08, 0.34) + ring(-2.4, 0.99, -0.96, 1.36, 0.38)
          + ring(-3.4, 0.8, -0.85, 0.86, 0.3) + ring(-3.85, 0.64, -0.7, 0.62, 0.22)
          + ([(0.0, -2.5, 1.78), (0.0, -1.5, 1.25), (0.0, -3.1, 1.2)] if S94_SLEEK else [(0.0, -2.4, 1.52), (0.0, -1.5, 1.2)]))  # (the Shiranui's calf: a swept spur behind)
    hull("shell" + k, sh, "lt", part=shin, bevel=0.04)
    ch = []
    for y, hw, zf in ((-0.7, 0.44, -0.9), (-1.6, 0.36, -0.99), (-2.7, 0.26, -1.0), (-3.5, 0.18, -0.86)):
        ch += [(-sx * 0.14 + dx, y, z) for dx in (-hw, hw) for z in (zf - 0.06, zf + 0.25)]
    hull("chan" + k, ch, "dk", part=shin, bevel=0.03)
    knee = []
    for y, hw, zc, ze in (((1.45, 0.42, -1.02, -0.9), (0.55, 0.68, -1.28, -1.0), (-0.4, 0.4, -1.2, -0.98), (-1.5, 0.04, -1.02, -0.95)) if S94_SLEEK else
                          ((1.35, 0.55, -1.0, -0.9), (0.55, 0.85, -1.22, -1.0), (-0.3, 0.6, -1.18, -0.98), (-1.05, 0.08, -1.0, -0.94))):
        knee += [(-hw, y, ze), (hw, y, ze), (0.0, y, zc), (-hw, y, -0.62), (hw, y, -0.62)]
    hull("knee" + k, knee, "lt", part=shin, bevel=0.04)
    hull("kact" + k, [(x, y, z) for x in (-0.3, 0.3) for (y, z) in ((0.25, 0.5), (0.25, 0.85), (-0.95, 0.55), (-0.95, 0.95))], "dk", part=shin, bevel=0.04)
    # the ankle above the foot: dark, in two segments (the reference's)
    hull("cuff" + k, ring(-3.7, 0.6, -0.62, 0.6, 0.2) + ring(-4.12, 0.62, -0.64, 0.62, 0.2), "dk", part=shin, bevel=0.04)
    hull("cuff2" + k, ring(-4.2, 0.58, -0.6, 0.62, 0.2) + ring(-4.62, 0.56, -0.58, 0.6, 0.2), "dk", part=shin, bevel=0.04)

    # Foot (redone after the reference's side view, the Developer): a long, low navy sole, thicker at
    # the heel, its rounded toe a separate segment; a long white top plate sweeping from just ahead of
    # the ankle drum down onto the toe; white heel plates rising behind the ankle at either side, dark
    # between them; the dark ankle drum with a ring on its face.
    prism("adrum", (0.0, 0.0, 0.0), 0.6, 1.4, "x", "groove", part=foot)
    # The sole (its sides and edging redone, the Developer): one navy body from the heel block to the
    # ball, its sides sloping in from a wider bottom (a trapezoid section, chamfered corners), standing
    # on a slightly wider welt along the base (the step round the foot's edge); the toe a separate
    # segment with the same sloped sides, a groove between.
    def tsec(f, hb, ht, y0, y1, ch=0.12):
        """A sole section at z = -f: bottom half width hb, top half width ht, from y0 up to y1."""
        return [(-hb + ch, y0, -f), (hb - ch, y0, -f), (hb, y0 + ch, -f), (ht, y1, -f), (-ht, y1, -f), (-hb, y0 + ch, -f)]

    hull("sole" + k, tsec(-1.66, 0.98, 0.84, -1.04, -0.3) + tsec(-0.9, 1.08, 0.92, -1.04, -0.3) + tsec(-0.5, 1.1, 0.95, -1.04, -0.46)
         + (tsec(1.2, 1.0, 0.86, -1.04, -0.56) + tsec(2.1, 0.86, 0.72, -1.04, -0.74) if S94_SLEEK else
            tsec(1.2, 1.12, 0.97, -1.04, -0.56) + tsec(2.1, 1.04, 0.9, -1.04, -0.74)), "dk", part=foot, bevel=0.035)
    # (the Shiranui's: the sole tapering from the heel toward the toe, GPT's check 2026-10-20: no "snowshoe")
    hull("welt" + k, tsec(-1.74, 1.04, 1.02, -1.2, -1.02, 0.08) + (tsec(2.14, 0.9, 0.88, -1.2, -1.02, 0.08) if S94_SLEEK else tsec(2.14, 1.1, 1.08, -1.2, -1.02, 0.08)), "dk", part=foot, bevel=0.025)
    if S94_SLEEK:  # (the Shiranui's: the toe longer and drawn to a narrow point, the sheet's FOOT)
        hull("toe" + k, tsec(2.2, 0.86, 0.72, -1.2, -0.77) + tsec(2.8, 0.66, 0.54, -1.2, -0.9) + tsec(3.35, 0.26, 0.18, -1.18, -1.04, 0.05), "dk", part=foot, bevel=0.035)
    else:
        hull("toe" + k, tsec(2.2, 1.02, 0.88, -1.2, -0.77) + tsec(2.65, 0.96, 0.82, -1.2, -0.87) + tsec(2.98, 0.74, 0.6, -1.18, -0.99, 0.08), "dk", part=foot, bevel=0.035)
    for sx_ in (-1.0, 1.0):
        prism("aring", (sx_ * 0.74, 0.0, 0.0), 0.38, 0.1, "x", "dk", part=foot, bevel=0.0)
        prism("acap", (sx_ * 0.78, 0.0, 0.0), 0.18, 0.08, "x", "groove", part=foot, bevel=0.0)
    hull("top" + k, fsec(0.5, 0.7, -0.52, 0.38, 0.1) + fsec(1.3, 0.86, -0.6, 0.02, 0.1) + fsec(2.2, 0.72 if S94_SLEEK else 0.8, -0.78, -0.38, 0.09)
         + (fsec(2.9, 0.42, -0.92, -0.72, 0.06) + [(0.0, -0.98, -3.3), (0.0, -0.9, -3.3)] if S94_SLEEK else fsec(2.72, 0.6, -0.9, -0.74, 0.06)), "lt", part=foot, bevel=0.04)
    # The heel (a second pass, the Developer: the rear and sides): white heel plates wrapping round
    # the heel's corners, rising behind the ankle drum and turning in toward the back (two facets on
    # each: a side face and a rear face, a crease between); the navy heel block under them; a dark
    # two-segment tendon block between the plates; a stepped navy rim along the sole's sides.
    for sx_ in (-1.0, 1.0):
        def hm(pts):
            return [(sx_ * x, y, -f) for (x, y, f) in pts]

        plate = [(1.08, 0.5, -0.42), (1.12, 0.86, -0.64), (1.1, 0.62, -1.24), (1.02, -0.3, -1.3), (1.0, -0.3, -0.58),
                 (0.74, 0.5, -0.42), (0.76, 0.86, -0.64), (0.74, -0.3, -0.58),
                 (0.98, 0.56, -1.4), (0.94, -0.3, -1.48), (0.46, 0.5, -1.46), (0.46, -0.3, -1.54), (0.46, 0.5, -1.22), (0.46, -0.3, -1.3)]
        hull("heelp" + k, hm(plate), "lt", part=foot, bevel=0.045)
    hull("heelc" + k, [(x, y, -f) for x in (-0.42, 0.42) for (y, f) in ((0.32, -0.58), (0.32, -1.08), (-0.05, -0.58), (-0.05, -1.14))], "dk", part=foot, bevel=0.04)
    hull("heelc2" + k, [(x, y, -f) for x in (-0.42, 0.42) for (y, f) in ((-0.12, -0.58), (-0.12, -1.18), (-0.5, -0.58), (-0.5, -1.28))], "dk", part=foot, bevel=0.04)

# --- Into Blender: one object per (part, colour), Blender's frame (x, -z, y), a material named by its
# colour key (MechV3 paints it in the livery's colour); saved as a .blend, exported as .glb.
import sys
import bpy

PIVOT = dict(OFFS, head=Vector((0.0, 5.05, -0.35)))  # (the head joint in the torso frame: MechModel.RIG)
for _k, _sx in (("r", 1.0), ("l", -1.0)):  # (the arms hang straight down in Blender's view)
    PIVOT["arm" + _k] = Vector((_sx * 3.0, 3.9, 0.0))
    PIVOT["fore" + _k] = PIVOT["fist" + _k] = Vector((_sx * 3.0, 0.5, 0.0))
    PIVOT["hand" + _k] = Vector((_sx * 3.0, -2.8, 0.0))
    PIVOT["tas" + _k] = PIVOT["thigh" + _k] = Vector((_sx * 1.4, -0.9, 0.0))
    PIVOT["shin" + _k] = Vector((_sx * 1.4, -5.3, 0.0))
    PIVOT["foot" + _k] = Vector((_sx * 1.4, -9.9, 0.0))  # (the girdle's pivots in the torso frame: the hips 0.6 below it)
PIVOT.update(hips=Vector((0.0, -0.6, 0.0)), hipf=Vector((0.0, -0.3, -1.3)), hipb=Vector((0.0, -0.35, 1.05)))
sc = bpy.context.scene
COL = {"lamp": (1.0, 0.96, 0.82), "lt": (0.82, 0.8, 0.74), "dk": (0.12, 0.15, 0.24), "red": (0.75, 0.08, 0.06), "intake": (0.07, 0.08, 0.1),
       "slot": (0.03, 0.03, 0.04), "fr": (0.2, 0.21, 0.23), "groove": (0.08, 0.08, 0.09), "glow": (1.0, 0.45, 0.2), "amber": (1.0, 0.62, 0.12), "nose": (0.08, 0.1, 0.17),
       "visor": (0.35, 0.75, 1.0), "hazard": (0.95, 0.72, 0.1), "bay": (0.03, 0.035, 0.04), "ghost": (0.45, 0.45, 0.45)}
mats = {}
tris = 0
for part in parts:
    by_col = {}
    for p in parts[part]:
        by_col.setdefault(p["c"], []).extend(p["v"])
    for col, t in by_col.items():
        me = bpy.data.meshes.new("%s_%s" % (part, col))
        vs = [(t[i], -t[i + 2], t[i + 1]) for i in range(0, len(t), 3)]
        me.from_pydata(vs, [], [(i, i + 2, i + 1) for i in range(0, len(vs), 3)])  # (back to Blender's winding)
        me.validate()
        if col not in mats:
            m = bpy.data.materials.new(col)
            m.diffuse_color = COL[col] + (1.0,)
            mats[col] = m
        me.materials.append(mats[col])
        o = bpy.data.objects.new("%s_%s" % (part, col), me)
        piv = PIVOT.get(part, Vector())
        o.location = (piv.x, -piv.z, piv.y)  # (at its pivot: the scene shows the assembled torso; MechV3 reads the mesh, not this)
        o.color = COL[col] + (1.0,)
        sc.collection.objects.link(o)
        tris += len(vs) // 3
# --- The Type-92 shield (tools/blender/k89_shield.py, the Developer 2026-10-18): its saved objects
# ("shield_<colour>", in its own frame) brought in as the part "shield", so it bakes into the same atlas
# and ships in this glb (MechV3 mounts it on the left forearm).
SHIELD_BLEND = os.path.join(ROOT, "assets", "tsf", "k89", "src", "k89_shield.blend")  # (the Kagerou's, shared)
if os.path.exists(SHIELD_BLEND):
    with bpy.data.libraries.load(SHIELD_BLEND) as (_src, _dst):
        _dst.objects = [n for n in _src.objects if n.startswith("shield_")]
    for _o in _dst.objects:
        sc.collection.objects.link(_o)
        tris += len(_o.data.polygons)

# --- The bake (the Developer 2026-10-14: "have a go at the baked thing"): every part unwrapped into ONE
# shared atlas (automatic: smart UV project, no change to any shape), then baked from the geometry, each
# part on its own (only its own objects visible: a hanging arm leaves no shadow on the chest that would be
# wrong once it moves). R: ambient occlusion within BAKE_AO metres (recesses, grooves, vents, joints dark);
# G: an edge mask off a Bevel node (the plates' real edges, for worn, lighter paint). Written to
# assets/tsf/k89/k89_bake.png; the glb carries the UVs. MechV3 hands it to the armour shader (bake_tex).
# Paint only: the vertex colours (the head's white / navy / amber) and every vertex stay exactly as built.
BAKE = os.environ.get("K89_BAKE", "1") != "0"
BAKE_RES = int(os.environ.get("K89_BAKE_RES", "2048"))
BAKE_AO = 1.0
# Parts fixed (or nearly) against each other bake each other's shadows too (the Developer 2026-10-14:
# under the pauldrons, the backpack against the shoulders, the hip plates round the pelvis); the limbs
# that swing (arms, legs) still bake alone.
BAKE_GROUPS = [{"torso", "hatch", "head", "padl", "padr"}, {"hips", "hipf", "hipb", "tasl", "tasr"}]
BAKE_SAMPLES = int(os.environ.get("K89_BAKE_SAMPLES", "48"))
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
    img = bpy.data.images.new("s94_bake", BAKE_RES, BAKE_RES, alpha=False, float_buffer=False)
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
        print("S94 BAKE: %s (%d objects)" % (part, len(its)))
    for o in obs:
        o.hide_render = False
    img.filepath_raw = os.path.join(os.path.dirname(OUT), "s94_bake.png")
    img.file_format = "PNG"
    img.save()
    print("S94 BAKE: %s (%d px)" % (img.filepath_raw, BAKE_RES))

os.makedirs(os.path.dirname(OUT), exist_ok=True)
SRC = os.path.join(os.path.dirname(OUT), "src")
os.makedirs(SRC, exist_ok=True)
open(os.path.join(SRC, ".gdignore"), "a").close()
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(SRC, "s94_torso.blend"))
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_apply=True, export_normals=True, export_materials="NONE" if BAKE else "EXPORT")  # (the bake's node trees stay out of the glb: MechV3 reads only the meshes, their colours and UVs)
print("S94 TORSO: %s (%d triangles)" % (OUT, tris))
import json as _json
with open(os.path.join(os.path.dirname(OUT), "s94_rcs.json"), "w") as _f:
    _json.dump([dict(r, pos=[round(v, 4) for v in r["pos"]], dir=[round(v, 4) for v in r["dir"]]) for r in RCS_OUT], _f, indent=1)

# --- Preview renders (the Developer: show the Blender work as it goes): -- --shots=<dir>; grey
# stand-ins for the arms' joint drums and upper arms for scale: front, side, three-quarter.
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
shots = next((a.split("=", 1)[1] for a in argv if a.startswith("--shots=")), "")
if shots:
    def ghost(prim, loc, scale, rot=(0, 0, 0)):
        getattr(bpy.ops.mesh, prim)(location=loc, rotation=rot)
        o = bpy.context.active_object
        o.scale = scale
        o.color = COL["ghost"] + (1.0,)

    for o in sc.objects:
        if o.name.startswith("fist"):
            o.hide_render = True  # (the fist is for a rifle without hands: not with the bare hands)
    sh = sc.display.shading
    sc.render.engine = "BLENDER_WORKBENCH"
    sh.light = "STUDIO"
    sh.color_type = "OBJECT"
    sh.show_cavity = True
    sh.cavity_type = "WORLD"
    sh.show_object_outline = True
    sh.background_type = "VIEWPORT"
    sh.background_color = (0.55, 0.55, 0.55)
    sc.render.resolution_x = sc.render.resolution_y = 900
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    os.makedirs(shots, exist_ok=True)
    for view, loc, rot, ortho in (("front", (0, 30, -2.2), (math.radians(90), 0, math.radians(180)), True),
                                  ("side", (-30, 0, -2.2), (math.radians(90), 0, math.radians(-90)), True),
                                  ("threeq", (-17, 21, 6.0), (math.radians(78), 0, math.radians(-140)), False),
                                  ("close", (-4.5, 10.5, 4.2), (math.radians(86), 0, math.radians(-157)), False),
                                  ("pad", (-11, 3.5, 4.6), (math.radians(88), 0, math.radians(-108)), False),
                                  ("hand", (4.2, 6.2, -2.6), (3.0, 0.0, -3.7), False),
                                  ("footr", (7.5, -6.5, -7.5), (1.4, 0.0, -10.4), False),
                                  ("foots", (9.5, -0.3, -9.8), (1.4, 0.0, -10.4), False)):
        cam.location = loc
        if len(rot) == 3 and not ortho and view in ("hand", "footr", "foots"):  # (rot is a target point here: look at it)
            cam.rotation_euler = (Vector(rot) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        else:
            cam.rotation_euler = rot
        cam.data.type = "ORTHO" if ortho else "PERSP"
        cam.data.ortho_scale = 17.5
        cam.data.lens = 70
        sc.render.filepath = os.path.join(shots, "bl_%s.png" % view)
        bpy.ops.render.render(write_still=True)
    print("V3 TORSO SHOTS: %s" % shots)
