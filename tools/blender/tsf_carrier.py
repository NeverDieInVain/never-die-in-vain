"""The TSF CARRIER (2026-10-18, the Developer: "an aircraft carrier built for TSFs not jets, the TSFs rise vertically
from elevators to the surface of the carrier, maybe 10 TSFs max per carrier ... a cool build up asset"), built to the
GPT concept sheet docs/art/concept/tsf-carrier-concept.png: no catapults or wires; five TSF elevators down the
centreline, ten vertical-launch pads (port and starboard of each elevator) with a blast deflector aft of each, the
island on a starboard sponson, deck kit (light poles, edge lights, tractors, refuel/umbilical arms, a crane), and the
hangar deck below (fifteen parking berths, high catwalks, lights) seen through the open shafts.

  blender -b --python tools/blender/tsf_carrier.py                  build, save the .blend, export the .glb
  blender -b --python tools/blender/tsf_carrier.py -- render <dir>  ...and workbench check renders into <dir>

Textures first: python tools/blender/tsf_carrier_tex.py (assets/naval/tsf_carrier/tex/).
Out: assets/naval/tsf_carrier/src/tsf_carrier.blend and assets/naval/tsf_carrier/tsf_carrier.glb. The Godot side: scripts/carrier_ship.gd.

FRAME: everything here is written in Godot's frame (x right = starboard, y up, -z forward = the bow), metres, the
origin at the waterline amidships; B() turns that into Blender's (x, -z, y), which the glTF exporter's +Y-up turns
straight back. SCALE: a TSF (the k89 Kagerou) stands ~18 m; the flight deck is 32 m above the water, the hangar
floor 6 m up (24 m of headroom), the elevators 24 m square.

THE NODES Godot drives (each its own object; the origin where the script says):
  Ship          the hull, deck, island and deck kit (static; one mesh, a few materials)
  Hangar        the hangar deck (static; Godot hides it from far away)
  Elevator_1..5 the lift platforms; origin at the platform's top centre (y 32 flush with the deck, 6 at the bottom)
  Deflector_1..10 the blast deflectors; origin on the hinge (the pad's side); built lying flat, raised by -x rotation
  Radar_1       the island's rotating radar; origin on its spindle
  Beacon_<e>_<k> the elevators' rotating amber beacons (the lit reflector), origin on the spin axis
  Ship_LOD      the far silhouette (a few hundred triangles)
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "naval", "tsf_carrier")
TEX = os.path.join(OUT, "tex")
BLEND = os.path.join(OUT, "src", "tsf_carrier.blend")  # (src/ has a .gdignore: Godot never imports a .blend)
GLB = os.path.join(OUT, "tsf_carrier.glb")

# --- The layout (Godot metres) ---------------------------------------------------------------------------
DECK_Y = 32.0  # the flight deck's top
DECK_T = 2.0
HANGAR_Y = 6.0  # the hangar floor
HANGAR_X = 24.0  # its half width (inside the hull all the way: the bow is fine)
HANGAR_Z = (-128.0, 150.0)
# THE FULL-SIZED CARRIER (2026-11-04, the Developer: "a full sized TSF carrier, the lore ones have 8 or 10 slots for
# launching"): 360 m over the deck (was 296), 84 m across (was 76); the elevators and pads keep their TSF size, only
# spaced out (56 m apart, was 44). The Godot side mirrors these: carrier_ship.gd DECK_* / ELEV_Z / PAD_X / BAY_DZ.
W = 42.0  # the deck's half width
BOW_Z, STERN_Z = -182.0, 178.0  # the deck's ends (the bow's tip, the transom)
BOW_HW = 18.0  # the deck's half width at the bow's tip
TAPER_Z = -144.0  # where the bow's taper reaches the full width
STERN_HW, STERN_CH_Z = 40.0, 174.0  # the stern's corner chamfers: half width at the transom, from z
ELEV = [-112.0, -56.0, 0.0, 56.0, 112.0]  # the elevators' centres (z), bow to stern
EH = 12.0  # an elevator's half size (the hole); the platform 0.2 m smaller
PAD_X = 25.0  # the pads' x (port -, starboard +)
PAD_R = 8.0
BAY_DZ = 28.0  # the hangar's parking berths (the centre ones): this far aft of each elevator (halfway to the next shaft)
# THE WAY OFF (the Developer 2026-11-08: "clear the deck a bit on the face we fly off of now, and reangle the launch
# platforms opposite the direction we fly", then "having the TSFs lead vertically (i.e. across length of the ship) looks
# better"): "bow" (OPERATION: BEACHHEAD, scripts/carrier_start.gd launch_side "bow"): the deflectors aft of the pads and the
# bow clear of the tugs. "port" (kept, unused): the flight off the port side, each pad's deflector on its starboard side
# (hinged just outside the pad, shallower so a port pad's stays off the shaft) and the port edge clear (no tractors, refuel
# arms or light poles).
LAUNCH_SIDE = "bow"
DEFL_D = 4.6 if LAUNCH_SIDE == "port" else 7.0
RAMP_DEG = 16.0  # a deflector raised (carrier_ship.gd DEFLECT_DEG: keep them the same)  # a deflector's depth (hinge to edge)
DEFL_OFF = PAD_R + 0.4 if LAUNCH_SIDE == "port" else PAD_R + 2.2  # the hinge from the pad's centre
ISLAND = (42.0, 58.0, -32.0, 62.0)  # the island's sponson: x0, x1, z0, z1
ISLAND_S, ISLAND_DZ = 1.12, 6.0  # the island itself: scaled up about its foot (a bigger ship's), moved aft

# The materials: name -> (texture, tile metres, kind)
MATS = {  # (the GPT-painted surfaces, 1024 px, each with its normal map <name>_n.png: tools/blender/tsf_carrier_tex.py)
    "hull": ("hull.png", 24.0, "tex"),
    "deck": ("deck.png", 24.0, "tex"),
    "grey": ("grey.png", 12.0, "tex"),
    "dark": ("dark.png", 6.0, "tex"),
    "piston": ("piston.png", 4.0, "tex"),  # (the elevators' rams: no panels, the Developer 2026-11-09 "do better texture of the elevator piston, something borderless")
    # (the hangar's berths: the Developer 2026-11-09, "newer textures for new things, dont reuse textures")
    "bcolumn": ("berth_column.png", 6.0, "tex"),
    "walkgrate": ("catwalk.png", 3.0, "tex"),
    "clamp": ("clamp.png", 4.0, "tex"),
    "bplate": ("berth_plate.png", 6.0, "tex"),
    "cabinet": ("cabinet.png", 3.0, "tex"),
    "crate": ("crate.png", 3.0, "tex"),
    "hwall": ("hangar_wall.png", 24.0, "tex"),
    "hfloor": ("hangar_floor.png", 16.0, "tex"),
    "marks": ("marks.png", 0.0, "marks"),
    "lights": ("lights.png", 0.0, "lights"),
}
# The lights palette (tools/blender/tsf_carrier_tex.py PALETTE)
L_FLOOD, L_AMBER, L_RED, L_GREEN, L_WIN, L_GLASS, L_SODIUM, L_FLUO, L_BLUE = range(9)


def B(p):
    return Vector((p[0], -p[2], p[1]))


def V(x, y, z):
    return Vector((x, y, z))


class Acc:
    """A mesh being built, in Godot coordinates: faces with a material and their UVs (image space: v down)."""

    def __init__(self, name):
        self.name = name
        self.verts = []
        self.faces = []  # (indices, mat, uvs)
        self.smooth = []

    def face(self, pts, mat, uvs=None, smooth=False):
        pts = [Vector(p) for p in pts]
        if uvs is None:
            uvs = auto_uv(pts, mat)
        base = len(self.verts)
        self.verts += pts
        self.faces.append((list(range(base, base + len(pts))), mat, uvs))
        self.smooth.append(smooth)

    def tris(self):
        return sum(len(f[0]) - 2 for f in self.faces)

    def merge(self, other, fn):
        """Append another Acc's faces, each vertex through fn (a similarity transform: the UVs stay)."""
        base = len(self.verts)
        self.verts += [fn(p) for p in other.verts]
        self.faces += [([i + base for i in idx], mat, uvs) for idx, mat, uvs in other.faces]
        self.smooth += other.smooth

    def build(self, origin=Vector((0, 0, 0))):
        me = bpy.data.meshes.new(self.name)
        bm = bmesh.new()
        uvl = bm.loops.layers.uv.new("UVMap")
        bv = [bm.verts.new(B(p - origin)) for p in self.verts]
        names = [n for n in MATS if any(f[1] == n for f in self.faces)]  # (only the materials it uses: fewer surfaces)
        for (idx, mat, uvs), sm in zip(self.faces, self.smooth):
            try:
                f = bm.faces.new([bv[i] for i in idx])
            except ValueError:
                continue
            f.material_index = names.index(mat)
            f.smooth = sm
            for lp, uv in zip(f.loops, uvs):
                lp[uvl].uv = (uv[0], 1.0 - uv[1])
        bm.to_mesh(me)
        bm.free()
        for n in names:
            me.materials.append(material(n))
        ob = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(ob)
        ob.location = B(origin)
        return ob


def palette_uv(k):
    u = ((k % 8) * 4 + 2) / 32.0
    v = ((k // 8) * 4 + 2) / 32.0
    return (u, v)


def cell_uv(k, u0=0.0, u1=1.0, v0=0.0, v1=1.0):
    """The markings atlas (8 x 4 cells): a sub-rectangle of cell k, as the 4 corners' UVs (image space)."""
    cx, cy = (k % 8) / 8.0, (k // 8) / 4.0
    e = 0.004
    a = (cx + (e + u0 * (1 - 2 * e)) / 8.0, cy + (e + v0 * (1 - 2 * e)) / 4.0)
    b = (cx + (e + u1 * (1 - 2 * e)) / 8.0, cy + (e + v0 * (1 - 2 * e)) / 4.0)
    c = (cx + (e + u1 * (1 - 2 * e)) / 8.0, cy + (e + v1 * (1 - 2 * e)) / 4.0)
    d = (cx + (e + u0 * (1 - 2 * e)) / 8.0, cy + (e + v1 * (1 - 2 * e)) / 4.0)
    return [a, b, c, d]


LIGHT_K = {}  # Acc face -> palette cell, set through light()


def auto_uv(pts, mat, k=None):
    """World-projected UVs by the face's main axis (the tiling textures), special maps for the hull and the hangar."""
    if mat == "lights":
        return [palette_uv(_light_k)] * len(pts)
    n = (pts[1] - pts[0]).cross(pts[2] - pts[0])
    if n.length < 1e-9 and len(pts) > 3:
        n = (pts[2] - pts[0]).cross(pts[3] - pts[0])
    ax = max(range(3), key=lambda i: abs(n[i]))
    if mat == "hull":
        return [(p.z / 24.0, (30.0 - p.y) / 41.0) for p in pts] if ax != 1 else [(p.x / 24.0, p.z / 24.0) for p in pts]
    sg = 1.0 if n[ax] >= 0 else -1.0  # (u runs to the right of someone looking at the face: no mirrored stencils)
    if mat == "hwall" and ax != 1:
        return [((-sg * p.z if ax == 0 else sg * p.x) / 24.0, (30.0 - p.y) / 24.0) for p in pts]
    t = MATS[mat][1] or 8.0
    if ax == 1:
        return [(p.x / t, p.z / t) for p in pts]
    if ax == 0:
        return [(-sg * p.z / t, -p.y / t) for p in pts]
    return [(sg * p.x / t, -p.y / t) for p in pts]


_light_k = L_FLOOD


# THE CHAMFER (the Developer's playtest 2026-11-21: "quality pass on the carrier, lots of square shaped objects"): every box a
# metre or more each way gets its edges cut at 45 degrees (CHAMFER_K of its smallest side, at most CHAMFER_MAX m), so its
# edges catch the light instead of reading as a flat cube; lights, markings and deck plates stay sharp.
CHAMFER_MIN = 1.0
CHAMFER_K = 0.12
CHAMFER_MAX = 0.35
_FACE_OF = {(1, 1): "top", (1, -1): "bottom", (0, 1): "+x", (0, -1): "-x", (2, 1): "+z", (2, -1): "-z"}


def _oriented(acc, pts, mat, out):
    n = (pts[1] - pts[0]).cross(pts[2] - pts[0])
    if n.dot(out) < 0:
        pts = pts[::-1]
    acc.face(pts, mat)


def _chamfer_box(acc, c, rot, h, ch, mat, skip):
    """box()'s chamfered build: the six faces inset by ch toward each present neighbour, a bevel strip along each edge
    between two present faces, a corner triangle where three meet (a skipped face: its neighbours run to the edge)."""
    have = lambda a, s: _FACE_OF[(a, s)] not in skip
    ins = lambda a, s: ch if have(a, s) else 0.0

    def pt(v):
        return c + rot @ Vector(v)

    def out(v):
        return rot @ Vector(v)
    for (a, s), name in _FACE_OF.items():
        if name in skip:
            continue
        t1, t2 = [k for k in range(3) if k != a]
        pts = []
        for s1, s2 in ((-1, -1), (-1, 1), (1, 1), (1, -1)):
            v = [0.0, 0.0, 0.0]
            v[a] = s * h[a]
            v[t1] = s1 * (h[t1] - ins(t1, s1))
            v[t2] = s2 * (h[t2] - ins(t2, s2))
            pts.append(pt(v))
        o = [0.0, 0.0, 0.0]
        o[a] = s
        _oriented(acc, pts, mat, out(o))
    for a in range(3):
        for bb in range(a + 1, 3):
            k = 3 - a - bb
            for sa in (-1, 1):
                for sb in (-1, 1):
                    if not (have(a, sa) and have(bb, sb)):
                        continue
                    q = []
                    for which, sk in (("a", -1), ("a", 1), ("b", 1), ("b", -1)):
                        v = [0.0, 0.0, 0.0]
                        v[a] = sa * (h[a] if which == "a" else h[a] - ch)
                        v[bb] = sb * (h[bb] - ch if which == "a" else h[bb])
                        v[k] = sk * (h[k] - ins(k, sk))
                        q.append(pt(v))
                    o = [0.0, 0.0, 0.0]
                    o[a], o[bb] = sa, sb
                    _oriented(acc, q, mat, out(o))
    for sx in (-1, 1):
        for sy in (-1, 1):
            for sz in (-1, 1):
                sg = (sx, sy, sz)
                if not all(have(i, sg[i]) for i in range(3)):
                    continue
                tri = []
                for full in range(3):
                    v = [sg[i] * (h[i] if i == full else h[i] - ch) for i in range(3)]
                    tri.append(pt(v))
                _oriented(acc, tri, mat, out(sg))


def box(acc, c, s, mat, yaw=0.0, pitch=0.0, roll=0.0, light=None, skip=(), bevel=None):
    """An axis box (centre c, size s), turned by yaw (about y), then pitch (x), roll (z), degrees. skip: faces
    left out ('top', 'bottom', '+x', '-x', '+z', '-z'). bevel: None chamfers it when it's CHAMFER_MIN or more each way
    (not lights, markings or deck plate), False never, True always."""
    global _light_k
    if light is not None:
        _light_k = light
    c = Vector(c)
    hx, hy, hz = s[0] / 2, s[1] / 2, s[2] / 2
    rot = (Matrix.Rotation(math.radians(yaw), 3, "Y") @ Matrix.Rotation(math.radians(pitch), 3, "X")
           @ Matrix.Rotation(math.radians(roll), 3, "Z"))
    if bevel is None:
        bevel = mat not in ("lights", "marks", "deck") and min(s) >= CHAMFER_MIN
    if bevel:
        _chamfer_box(acc, c, rot, (hx, hy, hz), min(CHAMFER_K * min(s), CHAMFER_MAX), mat, skip)
        return
    P = lambda x, y, z: c + rot @ Vector((x, y, z))
    F = {
        "top": [P(-hx, hy, -hz), P(-hx, hy, hz), P(hx, hy, hz), P(hx, hy, -hz)],
        "bottom": [P(-hx, -hy, -hz), P(hx, -hy, -hz), P(hx, -hy, hz), P(-hx, -hy, hz)],
        "+x": [P(hx, -hy, -hz), P(hx, hy, -hz), P(hx, hy, hz), P(hx, -hy, hz)],
        "-x": [P(-hx, -hy, -hz), P(-hx, -hy, hz), P(-hx, hy, hz), P(-hx, hy, -hz)],
        "+z": [P(-hx, -hy, hz), P(hx, -hy, hz), P(hx, hy, hz), P(-hx, hy, hz)],
        "-z": [P(-hx, -hy, -hz), P(-hx, hy, -hz), P(hx, hy, -hz), P(hx, -hy, -hz)],
    }
    for k, f in F.items():
        if k not in skip:
            acc.face(f, mat)


def beam(acc, a, b, w, mat, light=None):
    """A square bar of width w from point a to point b."""
    a, b = Vector(a), Vector(b)
    d = b - a
    ln = d.length
    yaw = math.degrees(math.atan2(d.x, d.z))
    pitch = -math.degrees(math.asin(max(-1.0, min(1.0, d.y / ln))))
    box(acc, (a + b) / 2, (w, w, ln), mat, yaw, pitch, light=light)


def frustum(acc, c, bot, top, h, mat, skip=("bottom",), yaw=0.0, light=None):
    """A box whose top is a different size from its bottom (bot / top: x and z sizes): sloped sides, a tapered tier, a
    slanted window band (top wider). Centre c, height h, turned yaw degrees about y. skip: 'top' / 'bottom'."""
    global _light_k
    if light is not None:
        _light_k = light
    c = Vector(c)
    rot = Matrix.Rotation(math.radians(yaw), 3, "Y")
    P = lambda x, y, z: c + rot @ Vector((x, y, z))
    bx, bz, tx, tz, hy = bot[0] / 2, bot[1] / 2, top[0] / 2, top[1] / 2, h / 2
    lo = [P(-bx, -hy, -bz), P(bx, -hy, -bz), P(bx, -hy, bz), P(-bx, -hy, bz)]
    hi = [P(-tx, hy, -tz), P(tx, hy, -tz), P(tx, hy, tz), P(-tx, hy, tz)]
    if "top" not in skip:
        _oriented(acc, hi, mat, rot @ Vector((0, 1, 0)))
    if "bottom" not in skip:
        _oriented(acc, lo, mat, rot @ Vector((0, -1, 0)))
    for i in range(4):
        j = (i + 1) % 4
        mid = (lo[i] + lo[j] + hi[i] + hi[j]) / 4 - c
        mid.y = 0.0
        _oriented(acc, [lo[i], lo[j], hi[j], hi[i]], mat, mid)


def ibeam(acc, c, hgt, w, d, mat, yaw=0.0):
    """A vertical steel I-beam (a hangar pillar, a guide rail): two flanges w wide across the depth d, a web between."""
    t = max(d * 0.14, 0.08)
    rot = Matrix.Rotation(math.radians(yaw), 3, "Y")
    c = Vector(c)
    for sz in (-1, 1):
        box(acc, c + rot @ Vector((0, 0, sz * (d / 2 - t / 2))), (w, hgt, t), mat, yaw=yaw, bevel=False, skip=("top", "bottom"))
    box(acc, c, (max(w * 0.22, 0.08), hgt, d - 2 * t), mat, yaw=yaw, bevel=False, skip=("top", "bottom", "+z", "-z"))


def cyl(acc, c, r, h, mat, seg=8, axis="y", cap=True, r2=None, light=None, smooth=True, wrap=False):
    """A cylinder (or cone: r2 the top radius) centred on c along axis."""
    global _light_k
    if light is not None:
        _light_k = light
    c = Vector(c)
    r2 = r if r2 is None else r2
    def P(rr, a, yy):
        x, z = math.cos(a) * rr, math.sin(a) * rr
        if axis == "y":
            return c + Vector((x, yy, z))
        if axis == "x":
            return c + Vector((yy, x, z))
        return c + Vector((x, z, yy))
    for i in range(seg):
        a0, a1 = i / seg * math.tau, (i + 1) / seg * math.tau
        q = [P(r, a0, -h / 2), P(r, a1, -h / 2), P(r2, a1, h / 2), P(r2, a0, h / 2)]
        round_u = max(1.0, round(2 * math.pi * r / 4.0)) if wrap else 2 * math.pi * r / 4.0  # (wrap: whole tiles round it, no seam)
        u0, u1 = i / seg * round_u, (i + 1) / seg * round_u
        uvs = None if mat == "lights" else [(u0, h / 4), (u1, h / 4), (u1, 0), (u0, 0)]
        if axis == "y":  # (outward: right-handed winding)
            q = list(reversed(q))
            uvs = list(reversed(uvs)) if uvs else None
        acc.face(q, mat, uvs, smooth)
    if cap:
        top = [P(r2, -i / seg * math.tau, h / 2) for i in range(seg)]
        bot = [P(r, i / seg * math.tau, -h / 2) for i in range(seg)]
        if axis != "y":
            top, bot = list(reversed(top)), list(reversed(bot))
        acc.face(top, mat)
        acc.face(bot, mat)


def dome(acc, c, r, mat, seg=8, rings=3, light=None):
    """A half sphere (radomes, beacon lenses)."""
    global _light_k
    if light is not None:
        _light_k = light
    c = Vector(c)
    for j in range(rings):
        t0, t1 = j / rings * math.pi / 2, (j + 1) / rings * math.pi / 2
        for i in range(seg):
            a0, a1 = i / seg * math.tau, (i + 1) / seg * math.tau
            P = lambda t, a: c + Vector((math.cos(a) * math.cos(t) * r, math.sin(t) * r, math.sin(a) * math.cos(t) * r))
            q = [P(t0, a0), P(t0, a1), P(t1, a1), P(t1, a0)] if j < rings - 1 else [P(t0, a0), P(t0, a1), P(t1, a1)]
            acc.face(list(reversed(q)), mat, smooth=True)


def decal(acc, c, size, k, yaw=0.0, y_off=0.015, sub=None):
    """A flat markings quad on the deck (centre c on the surface), atlas cell k."""
    c = Vector(c) + Vector((0, y_off, 0))
    hx, hz = size[0] / 2, size[1] / 2
    rot = Matrix.Rotation(math.radians(yaw), 3, "Y")
    pts = [c + rot @ Vector(v) for v in ((-hx, 0, -hz), (hx, 0, -hz), (hx, 0, hz), (-hx, 0, hz))]
    uvs = cell_uv(k, *(sub or (0, 1, 0, 1)))
    acc.face(list(reversed(pts)), "marks", list(reversed(uvs)))


def strip(acc, a, b, width, k, seg_len, y, v=(0.25, 0.75)):
    """A long painted strip on a flat surface from a to b (xz), the cell repeated every seg_len."""
    a, b = Vector((a[0], y, a[1])), Vector((b[0], y, b[1]))
    d = b - a
    ln = d.length
    n = max(1, round(ln / seg_len))
    side = Vector((-d.z, 0, d.x)).normalized() * (width / 2)
    for i in range(n):
        p0 = a + d * (i / n)
        p1 = a + d * ((i + 1) / n)
        pts = [p0 - side, p1 - side, p1 + side, p0 + side]
        uvs = cell_uv(k, 0, 1, v[0], v[1])
        uvs = [uvs[3], uvs[2], uvs[1], uvs[0]]
        f = pts if (pts[1] - pts[0]).cross(pts[2] - pts[0]).y > 0 else list(reversed(pts))
        u = uvs if f is pts else list(reversed(uvs))
        acc.face(f, "marks", u)


# --- Materials ---------------------------------------------------------------------------------------------
_mat_cache = {}


def material(name):
    if name in _mat_cache:
        return _mat_cache[name]
    tex, _tile, kind = MATS[name]
    m = bpy.data.materials.new("carrier_" + name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    img = bpy.data.images.load(os.path.join(TEX, tex), check_existing=True)
    tn = nt.nodes.new("ShaderNodeTexImage")
    tn.image = img
    if kind == "lights":
        tn.interpolation = "Closest"
    nt.links.new(tn.outputs["Color"], bsdf.inputs["Base Color"])
    npath = os.path.join(TEX, tex.replace(".png", "_n.png"))
    if kind == "tex" and os.path.exists(npath):  # (the normal map: the plates' seams, bolts and vents in the light)
        nimg = bpy.data.images.load(npath, check_existing=True)
        nimg.colorspace_settings.name = "Non-Color"
        nn = nt.nodes.new("ShaderNodeTexImage")
        nn.image = nimg
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nt.links.new(nn.outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    m.use_backface_culling = True  # (single sided in the glTF: Godot culls the backs)
    bsdf.inputs["Roughness"].default_value = 0.82
    bsdf.inputs["Metallic"].default_value = 0.15 if kind == "tex" else 0.0
    if kind == "marks":
        rnd = nt.nodes.new("ShaderNodeMath")
        rnd.operation = "ROUND"
        nt.links.new(tn.outputs["Alpha"], rnd.inputs[0])
        nt.links.new(rnd.outputs[0], bsdf.inputs["Alpha"])
        bsdf.inputs["Roughness"].default_value = 0.9
    if kind == "lights":
        nt.links.new(tn.outputs["Color"], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = 4.0
    _mat_cache[name] = m
    return m


# --- The hull ------------------------------------------------------------------------------------------------
LEVELS = [-11.0, -6.0, 0.0, 8.0, 18.0, 30.0]
ZB = {-11.0: -160.0, -6.0: -169.0, 0.0: -175.5, 8.0: -179.0, 18.0: -181.0, 30.0: -182.0}
ZS = {-11.0: 158.0, -6.0: 169.0, 0.0: 175.0, 8.0: 177.5, 18.0: 178.0, 30.0: 178.0}
HW = {-11.0: 21.0, -6.0: 29.3, 0.0: 32.0, 8.0: 33.8, 18.0: 36.0, 30.0: 39.6}


def hull_pt(li, t):
    """A point on the hull's starboard side: level index li, t 0 (the stem) .. 1 (the transom)."""
    y = LEVELS[li]
    k = li / (len(LEVELS) - 1)
    z = ZB[y] + (ZS[y] - ZB[y]) * t
    bt = 0.34 - 0.16 * k  # the bow's run (fuller up top: the flare)
    s = min(t / bt, 1.0)
    f = 1.0 - (1.0 - s) ** (2.3 - 0.8 * k)
    st = 1.0 - (0.28 * (1 - k)) * smooth(0.82, 1.0, t)  # the stern's run under water
    return Vector((max(0.35, HW[y] * f * st), y, z))


def smooth(a, b, x):
    t = min(max((x - a) / (b - a), 0.0), 1.0)
    return t * t * (3 - 2 * t)


def hull_x(y, z):
    """The hull's half width at height y (between levels) and z: for things stuck on its side."""
    for li in range(len(LEVELS) - 1):
        if LEVELS[li] <= y <= LEVELS[li + 1]:
            k = (y - LEVELS[li]) / (LEVELS[li + 1] - LEVELS[li])
            def at(l):
                t = (z - ZB[LEVELS[l]]) / (ZS[LEVELS[l]] - ZB[LEVELS[l]])
                return hull_pt(l, min(max(t, 0.0), 1.0)).x
            return at(li) * (1 - k) + at(li + 1) * k
    return HW[30.0]


def build_hull(acc, n=48, levels=None):
    levels = levels or list(range(len(LEVELS)))
    ts = [(i / n) ** 1.35 for i in range(n + 1)]
    for a, b in zip(levels[:-1], levels[1:]):
        for i in range(n):
            p00, p01 = hull_pt(a, ts[i]), hull_pt(a, ts[i + 1])
            p10, p11 = hull_pt(b, ts[i]), hull_pt(b, ts[i + 1])
            for side in (1, -1):
                m = Vector((side, 1, 1))
                q = [p00 * m, p01 * m, p11 * m, p10 * m]
                q = [Vector((p.x * side, p.y, p.z)) for p in (p00, p01, p11, p10)]
                acc.face(q if side < 0 else list(reversed(q)), "hull")
    # The transom and the bottom.
    tr = [hull_pt(l, 1.0) for l in levels]
    poly = [Vector((p.x, p.y, p.z)) for p in tr] + [Vector((-p.x, p.y, p.z)) for p in reversed(tr)]
    acc.face(poly, "hull")
    bot = [hull_pt(levels[0], t) for t in ts]
    poly = [Vector((p.x, p.y, p.z)) for p in bot] + [Vector((-p.x, p.y, p.z)) for p in reversed(bot)]
    acc.face(poly, "dark")


# --- The flight deck -----------------------------------------------------------------------------------------
def deck_outline():
    return [(-BOW_HW, BOW_Z), (BOW_HW, BOW_Z), (W, TAPER_Z), (W, STERN_CH_Z), (STERN_HW, STERN_Z), (-STERN_HW, STERN_Z),
            (-W, STERN_CH_Z), (-W, TAPER_Z)]


def build_deck(acc, holes=True):
    y1, y0 = DECK_Y, DECK_Y - DECK_T
    xs = [-W, -EH, EH, W]
    zs = [TAPER_Z]
    for e in ELEV:
        zs += [e - EH, e + EH]
    zs.append(STERN_CH_Z)
    def top(pts):
        acc.face([Vector((x, y1, z)) for x, z in pts], "deck")
        acc.face([Vector((x, y0, z)) for x, z in reversed(pts)], "deck")
    # The bow (one n-gon, sharing the grid's corners) and the stern.
    top([(-W, TAPER_Z), (-EH, TAPER_Z), (EH, TAPER_Z), (W, TAPER_Z), (BOW_HW, BOW_Z), (-BOW_HW, BOW_Z)])
    top([(-STERN_HW, STERN_Z), (STERN_HW, STERN_Z), (W, STERN_CH_Z), (EH, STERN_CH_Z), (-EH, STERN_CH_Z), (-W, STERN_CH_Z)])
    for j in range(len(zs) - 1):
        hole = holes and (j % 2 == 1)
        for i in range(3):
            if hole and i == 1:
                continue
            x0, x1, z0, z1 = xs[i], xs[i + 1], zs[j], zs[j + 1]
            top([(x0, z0), (x0, z1), (x1, z1), (x1, z0)])
    # The edges (outside), the shaft linings (inside the holes).
    ol = deck_outline()
    for a, b in zip(ol, ol[1:] + ol[:1]):
        acc.face([Vector((a[0], y0, a[1])), Vector((b[0], y0, b[1])), Vector((b[0], y1, b[1])), Vector((a[0], y1, a[1]))][::-1], "hull")
    if holes:
        for e in ELEV:
            c = [(-EH, e - EH), (EH, e - EH), (EH, e + EH), (-EH, e + EH)]
            for a, b in zip(c, c[1:] + c[:1]):
                acc.face([Vector((b[0], y0, b[1])), Vector((b[0], y1, b[1])), Vector((a[0], y1, a[1])), Vector((a[0], y0, a[1]))], "dark")
    # The island's sponson and the hull under it.
    x0, x1, z0, z1 = ISLAND
    box(acc, ((x0 + x1) / 2 - 0.5, DECK_Y - 1.0, (z0 + z1) / 2), (x1 - x0 + 1.0, 2.0, z1 - z0), "deck", skip=("-x",))
    # The sponson's supports: raked plates down to the hull (their inner edge just inside its side).
    for k in range(5):
        zz = z0 + 3.0 + (z1 - z0 - 7.0) * k / 4
        xa, xb = hull_x(18.0, zz) - 0.6, hull_x(29.9, zz) - 0.6
        acc.face([Vector((xa, 18.0, zz)), Vector((x1 - 1.0, 30.0, zz)), Vector((xb, 30.0, zz))], "hull")
        acc.face([Vector((xa, 18.0, zz + 1.0)), Vector((xb, 30.0, zz + 1.0)), Vector((x1 - 1.0, 30.0, zz + 1.0))], "hull")
        acc.face([Vector((xa, 18.0, zz)), Vector((xa, 18.0, zz + 1.0)), Vector((x1 - 1.0, 30.0, zz + 1.0)), Vector((x1 - 1.0, 30.0, zz))], "hull")


def build_markings(acc):
    y = DECK_Y
    # The launch pads 01..10: odd to port, even to starboard, bow to stern (the concept's numbering).
    for i, e in enumerate(ELEV):
        decal(acc, (-PAD_X, y, e), (2 * PAD_R, 2 * PAD_R), 2 * i, yaw=180.0)
        decal(acc, (PAD_X, y, e), (2 * PAD_R, 2 * PAD_R), 2 * i + 1, yaw=180.0)
        # The hazard frame round each shaft.
        for a, b in (((-EH - 0.8, e - EH - 0.8), (EH + 0.8, e - EH - 0.8)), ((EH + 0.8, e - EH - 0.8), (EH + 0.8, e + EH + 0.8)),
                     ((EH + 0.8, e + EH + 0.8), (-EH - 0.8, e + EH + 0.8)), ((-EH - 0.8, e + EH + 0.8), (-EH - 0.8, e - EH - 0.8))):
            strip(acc, a, b, 1.6, 15, 3.2, y + 0.012)
        # "BLAST" and the lane lines between the pads and their deflectors.
        for sx in (-1, 1):
            if LAUNCH_SIDE == "port":
                decal(acc, (sx * PAD_X + PAD_R + 0.9, y, e), (6.0, 6.0), 20, yaw=90.0, sub=(0, 1, 0.3, 0.7))
            else:
                decal(acc, (sx * PAD_X, y, e + PAD_R + 0.9), (6.0, 6.0), 20, yaw=180.0, sub=(0, 1, 0.3, 0.7))
    # The foul lines along the deck edges and the centreline between the elevators.
    for sx in (-1, 1):
        strip(acc, (sx * (W - 4.5), TAPER_Z + 6.0), (sx * (W - 4.5), STERN_CH_Z - 2.0), 0.5, 16, 8.0, y + 0.01)
    for a, b in zip(ELEV[:-1], ELEV[1:]):
        strip(acc, (0.0, a + EH + 2.0), (0.0, b - EH - 2.0), 0.45, 17, 4.0, y + 0.01)
    strip(acc, (0.0, BOW_Z + 10.0), (0.0, ELEV[0] - EH - 2.0), 0.45, 17, 4.0, y + 0.01)
    # The deck number on the bow, and "TSF" at the stern.
    decal(acc, (0.0, y, -160.0), (19.0, 19.0), 22, yaw=180.0)
    decal(acc, (0.0, y, 152.0), (16.0, 16.0), 19, yaw=0.0)


def build_island(acc):
    x0, x1, z0, z1 = ISLAND
    cx = (x0 + x1) / 2 + 0.5
    y = DECK_Y
    # (tapered tiers, not stacked boxes: the walls lean in as a warship's superstructure does)
    frustum(acc, (cx, y + 5.0, -2.0), (12.0, 56.0), (10.9, 54.6), 10.0, "grey")
    frustum(acc, (cx, y + 13.5, 6.0), (10.0, 46.0), (9.0, 44.8), 7.0, "grey")
    # The bridge: a wider band of windows round its front and sides.
    box(acc, (cx, y + 19.5, -4.0), (11.6, 5.0, 22.0), "grey", skip=("bottom",))
    # (the window band leans out at the top, as a bridge's glazing does, under a sun visor)
    frustum(acc, (cx, y + 19.8, -4.0), (11.7, 22.1), (13.0, 23.4), 1.8, "lights", skip=("top", "bottom"), light=L_WIN)
    box(acc, (cx, y + 20.85, -4.0), (13.6, 0.3, 24.0), "grey", bevel=False)
    for k in range(-5, 6):  # (the window frames' mullions on the front)
        box(acc, (cx + k * 1.1, y + 19.8, -15.4), (0.12, 1.9, 0.12), "dark", pitch=-20.0, bevel=False)
    box(acc, (cx, y + 22.8, -4.0), (9.0, 1.6, 18.0), "grey", skip=("bottom",))  # the bridge roof (pri-fly)
    # Lit ports along the tiers.
    for zz in range(-24, 24, 6):
        box(acc, (cx - 6.05, y + 7.0, zz), (0.2, 0.9, 1.6), "lights", light=L_WIN if zz % 12 else L_GLASS)
        box(acc, (cx - 5.05, y + 14.5, zz + 10), (0.2, 0.9, 1.6), "lights", light=L_WIN if zz % 18 else L_GLASS)
    # The funnel aft, raked, capped.
    frustum(acc, (cx, y + 21.0, 22.0), (8.4, 12.4), (6.6, 10.0), 9.0, "grey")  # (tapered toward its cap)
    box(acc, (cx, y + 25.9, 22.0), (6.9, 0.8, 10.3), "dark")
    for k in range(4):  # (the exhaust grille's slats round its top)
        box(acc, (cx - 3.45, y + 24.2 - k * 0.7, 22.0), (0.15, 0.3, 8.0), "dark", bevel=False)
    for dz in (-2.5, 0.0, 2.5):
        cyl(acc, (cx, y + 26.8, 22.8 + dz), 0.9, 1.6, "dark", seg=8)
    # The bridge wings (out over the sponson's edge and over the deck), with their rails.
    for wx, ww in ((cx - 7.6, 3.6), (cx + 7.4, 3.2)):
        box(acc, (wx, y + 17.2, -12.0), (ww, 0.5, 4.5), "grey")
        box(acc, (wx, y + 18.0, -14.2), (ww, 1.1, 0.12), "dark")
        box(acc, (wx, y + 16.0, -11.0), (0.5, 2.0, 0.5), "grey", skip=("bottom",))
        box(acc, (wx, y + 18.2, -12.8), (0.5, 0.5, 0.5), "lights", light=L_FLOOD)  # a signal lamp
    # The flag deck between the bridge and the funnel, and the phased-array faces on the tier's corners.
    box(acc, (cx, y + 19.0, 12.5), (9.0, 4.0, 9.0), "grey", skip=("bottom",))
    for zz in (9.5, 15.5):
        box(acc, (cx - 4.55, y + 19.2, zz), (0.2, 1.0, 3.0), "lights", light=L_WIN)
    for sx, sz, yaw in ((-1, -1, 45.0), (1, -1, -45.0), (-1, 1, -45.0), (1, 1, 45.0)):
        box(acc, (cx + sx * 4.2, y + 13.5, 6.0 + sz * 21.4), (4.2, 4.6, 0.5), "dark", yaw=yaw)
    # The island's own big "02", on the side the deck sees.
    acc.face([Vector((cx - 6.06, y + 2.5, -22.0)), Vector((cx - 6.06, y + 2.5, -10.0)), Vector((cx - 6.06, y + 9.5, -10.0)),
              Vector((cx - 6.06, y + 9.5, -22.0))], "marks", [cell_uv(18)[k] for k in (3, 2, 1, 0)])
    # The after mast: a pole on the tier's after end, its yard and whips.
    cyl(acc, (cx + 1.0, y + 24.0, 27.5), 0.35, 18.0, "grey", seg=6)
    box(acc, (cx + 1.0, y + 29.0, 27.5), (6.0, 0.3, 0.3), "grey")
    for sx in (-1, 1):
        beam(acc, (cx + 1.0 + sx * 2.8, y + 29.0, 27.5), (cx + 1.0 + sx * 3.4, y + 34.0, 27.5), 0.1, "dark")
    cyl(acc, (cx + 1.0, y + 33.2, 27.5), 0.3, 0.5, "lights", seg=6, light=L_RED)
    # The mast: a lattice on the bridge roof, a yard, the topmast; the radar on its platform.
    mx, mz = cx, -3.0
    base = y + 23.6
    box(acc, (mx, base + 1.5, mz), (4.0, 3.0, 4.0), "grey")
    top = base + 17.0
    for sx in (-1, 1):
        for sz in (-1, 1):
            beam(acc, (mx + sx * 1.8, base + 3.0, mz + sz * 1.8), (mx + sx * 0.9, top, mz + sz * 0.9), 0.35, "grey")
    for k in range(4):
        yy = base + 3.0 + k * 3.5 + 2.0
        w = 1.8 - (yy - base - 3.0) / 14.0 * 0.9
        for a, b in (((-w, -w), (w, -w)), ((w, -w), (w, w)), ((w, w), (-w, w)), ((-w, w), (-w, -w))):
            beam(acc, (mx + a[0], yy, mz + a[1]), (mx + b[0], yy, mz + b[1]), 0.22, "grey")
        if k < 3:  # the diagonal braces
            yn = yy + 3.5
            wn = 1.8 - (yn - base - 3.0) / 14.0 * 0.9
            beam(acc, (mx - w, yy, mz - w), (mx + wn, yn, mz - wn), 0.18, "grey")
            beam(acc, (mx + w, yy, mz + w), (mx - wn, yn, mz + wn), 0.18, "grey")
    box(acc, (mx, base + 12.0, mz), (13.0, 0.4, 0.4), "grey")  # the yard
    for sx in (-1, 1):
        cyl(acc, (mx + sx * 6.2, base + 12.6, mz), 0.25, 0.8, "lights", seg=6, light=L_RED)
    box(acc, (mx, top + 0.3, mz), (3.6, 0.6, 3.6), "grey")  # the radar platform
    cyl(acc, (mx, top + 5.6, mz), 0.25, 9.0, "grey", seg=6)  # the topmast (the radar turns round it)
    cyl(acc, (mx, top + 10.4, mz), 0.35, 0.6, "lights", seg=6, light=L_RED)
    for k, (dy, ln) in enumerate(((4.0, 5.0), (6.5, 3.5))):  # whips off the topmast
        beam(acc, (mx, top + dy, mz), (mx + 2.5, top + dy + 2.0, mz + 1.0), 0.12, "grey")
    # The radomes on the bridge roof's after end and on the tier below.
    for dx, dz, r in ((-2.6, 7.5, 2.0), (2.6, 9.0, 1.6)):
        cyl(acc, (cx + dx, y + 24.0, dz), r * 0.8, 1.2, "grey", seg=10)
        dome(acc, (cx + dx, y + 24.6, dz), r, "grey", seg=10, rings=3)
    dome(acc, (cx - 1.5, y + 17.0, 24.0 + 6.0), 1.8, "grey", seg=10, rings=3)
    # Whip antennas along the tiers.
    for zz in (-26.0, -18.0, 14.0, 34.0, 44.0):
        cyl(acc, (x1 - 1.5, y + 10.0 + 6.0, zz), 0.1, 12.0, "dark", seg=4, cap=False, smooth=False)
    # The floodlights facing the deck (Godot puts the light in them: carrier_ship.gd FLOODS).
    for zz in (-22.0, 2.0, 26.0):
        box(acc, (cx - 6.3, y + 8.5, zz), (0.6, 1.2, 2.4), "dark")
        box(acc, (cx - 6.65, y + 8.5, zz), (0.2, 0.9, 2.0), "lights", light=L_FLOOD)
    for zz in (-12.0, 12.0):
        box(acc, (cx - 6.1, y + 21.6, zz * 0.6 - 4.0), (0.6, 1.0, 2.0), "dark")
        box(acc, (cx - 6.45, y + 21.6, zz * 0.6 - 4.0), (0.2, 0.8, 1.6), "lights", light=L_FLOOD)
    # Hull number on the island side, catwalk rails.
    box(acc, (cx, y + 10.15, -2.0), (12.6, 0.3, 56.6), "dark")
    box(acc, (cx, y + 17.15, 6.0), (10.6, 0.3, 46.6), "dark")
    # The tiers' guard rails, posts and a top rail along the side the deck sees (a ship's railings, not a bare ledge).
    for (rx, ry, z0, z1) in ((cx - 6.15, y + 10.3, -29.5, 25.5), (cx - 5.15, y + 17.3, -16.5, 28.5)):
        box(acc, (rx, ry + 1.05, (z0 + z1) / 2), (0.08, 0.08, z1 - z0), "dark", bevel=False)
        box(acc, (rx, ry + 0.55, (z0 + z1) / 2), (0.06, 0.06, z1 - z0), "dark", bevel=False)
        zz = z0
        while zz <= z1 + 0.01:
            box(acc, (rx, ry + 0.55, zz), (0.08, 1.1, 0.08), "dark", bevel=False, skip=("top", "bottom"))
            zz += 2.0


def build_radar():
    acc = Acc("Radar_1")
    # Local frame: the spindle at the origin (Godot places it at its node).
    box(acc, (0, 0.8, 0), (1.2, 1.6, 1.2), "dark")
    box(acc, (0, 2.2, 0.3), (8.0, 2.2, 0.35), "grey")
    for k in range(5):
        box(acc, (-3.2 + k * 1.6, 2.2, 0.1), (0.15, 2.0, 0.2), "dark")
    box(acc, (0, 2.2, -0.4), (1.0, 1.2, 1.2), "dark")
    acc.verts = [p * ISLAND_S for p in acc.verts]  # (the island's scale)
    return acc


def island_xf(p):
    """build_island draws at the old ship's island size round z 0; this scales it about its foot (cx, the deck, z 0)
    by ISLAND_S and moves it ISLAND_DZ aft, onto the longer sponson."""
    x0, x1, z0, z1 = ISLAND
    c = Vector(((x0 + x1) / 2 + 0.5, DECK_Y, 0.0))
    return c + (Vector(p) - c) * ISLAND_S + Vector((0.0, 0.0, ISLAND_DZ))


def radar_pos():
    x0, x1, z0, z1 = ISLAND
    cx = (x0 + x1) / 2 + 0.5
    return island_xf((cx, DECK_Y + 23.6 + 17.0 + 0.6, -3.0))


def build_hull_details(acc):
    # The hangar side openings (the concept's long lit bays): a deep frame, the dark opening, lamps inside.
    for sx in (-1, 1):
        for zc in (-98.0, -54.0, -10.0, 34.0, 80.0, 124.0):
            if sx > 0 and ISLAND[2] - 10 < zc < ISLAND[3] + 10:
                continue
            xo = hull_x(19.0, zc)
            box(acc, (sx * (xo + 0.6), 19.0, zc), (1.2, 10.0, 22.0), "grey")  # the frame
            box(acc, (sx * (xo + 1.22), 19.0, zc), (0.1, 8.0, 19.0), "dark")  # the opening
            for k in (-6.0, 0.0, 6.0):
                box(acc, (sx * (xo + 1.3), 22.3, zc + k), (0.1, 0.35, 3.0), "lights", light=L_SODIUM)
            box(acc, (sx * (xo + 1.3), 16.0, zc - 4.0), (0.1, 2.2, 3.0), "lights", light=L_WIN)  # a lit doorway
            box(acc, (sx * (xo + 1.6), 13.6, zc), (2.0, 0.5, 23.0), "grey")  # the sill
        # The belt under the deck edge: a heavy rubbing strake the length of her (a strong horizontal line).
        for zc, ln in ((-82.0, 56.0), (-26.0, 56.0), (30.0, 56.0), (86.0, 56.0), (142.0, 56.0)):
            box(acc, (sx * (hull_x(26.5, zc) + 0.5), 26.5, zc), (1.4, 1.2, ln), "grey")
        # CIWS mounts on sponsons at the deck's corners: a pedestal, the white radome, the gun.
        for zc in (TAPER_Z + 8.0, STERN_CH_Z - 12.0):
            x = sx * (W + 3.0)
            box(acc, (x, DECK_Y - 1.5, zc), (7.0, 3.0, 7.0), "grey", skip=("top",))
            box(acc, (sx * (W + 1.0), DECK_Y - 6.0, zc), (2.0, 6.0, 4.0), "grey", pitch=0.0)
            box(acc, (x, DECK_Y - 0.0, zc), (6.6, 0.2, 6.6), "deck")
            cyl(acc, (x, DECK_Y + 0.8, zc), 1.4, 1.6, "grey", seg=10)
            cyl(acc, (x, DECK_Y + 2.6, zc), 1.2, 2.0, "grey", seg=10)
            dome(acc, (x, DECK_Y + 3.6, zc), 1.2, "grey", seg=10, rings=3)
            box(acc, (x - sx * 0.0, DECK_Y + 2.0, zc - 2.0), (0.6, 0.6, 2.6), "dark")
            cyl(acc, (x, DECK_Y + 2.0, zc - 4.2), 0.18, 2.0, "dark", seg=6, axis="z")
        # Liferaft canisters and boat stations along the gallery.
        for zc in range(-126, 168, 28):
            if sx > 0 and ISLAND[2] - 4 < zc < ISLAND[3] + 4:
                continue
            for k in range(3):
                cyl(acc, (sx * (W + 0.3), DECK_Y - 1.9, zc + k * 1.4), 0.5, 1.1, "grey", seg=6, axis="x")
        # Knee braces under the gallery, every 14 m (the overhang carried on steel, not floating).
        for zc in range(-124, 170, 14):
            if sx > 0 and ISLAND[2] - 4 < zc < ISLAND[3] + 4:
                continue
            beam(acc, (sx * (hull_x(25.5, zc) + 0.3), 25.5, zc), (sx * (W - 1.2), DECK_Y - 2.8, zc), 0.45, "grey")
        # The catwalk (a gallery) under the deck edge, and its rail.
        box(acc, (sx * (W - 0.4), DECK_Y - 2.6, 0.0), (2.4, 0.4, 268.0), "dark")
        box(acc, (sx * (W + 0.75), DECK_Y - 1.7, 0.0), (0.12, 1.4, 268.0), "dark")
        # The anchor's hawse and the hull number "02" on the bow.
        zh = -158.0
        box(acc, (sx * (hull_x(16.0, zh) + 0.2), 16.0, zh), (0.6, 2.2, 2.2), "dark")
        n = 6  # (in strips, each laid on the curving bow)
        z0, z1, ya, yb = -132.0, -114.0, 8.0, 25.0
        for k in range(n):
            za, zb = z0 + (z1 - z0) * k / n, z0 + (z1 - z0) * (k + 1) / n
            pts = [Vector((sx * (hull_x(y, z) + 0.25), y, z)) for (z, y) in ((za, ya), (zb, ya), (zb, yb), (za, yb))]
            # u: left to right as seen from outside (starboard: toward the bow, port: toward the stern)
            ua, ub = (1 - k / n, 1 - (k + 1) / n) if sx > 0 else (k / n, (k + 1) / n)
            cu = cell_uv(18, min(ua, ub), max(ua, ub), 0, 1)
            lo_a = (cu[0][0] if ua < ub else cu[1][0])
            lo_b = (cu[1][0] if ua < ub else cu[0][0])
            vt, vb = cu[0][1], cu[2][1]
            uvs = [(lo_a, vb), (lo_b, vb), (lo_b, vt), (lo_a, vt)]
            acc.face(pts if sx < 0 else list(reversed(pts)), "marks", uvs if sx < 0 else list(reversed(uvs)))
    # The stern's lights.
    box(acc, (0.0, 26.0, STERN_Z + 0.3), (8.0, 0.6, 0.3), "lights", light=L_FLOOD)


def build_deck_kit(acc):
    y = DECK_Y
    # Light poles along both edges (lamp heads toward the deck), clear of the island and the pads.
    for sx in (-1, 1):
        for zz in range(-138, 174, 24):
            if sx > 0 and ISLAND[2] - 4 < zz < ISLAND[3] + 4:
                continue
            if sx < 0 and LAUNCH_SIDE == "port":
                continue  # (the side we fly off: clear)
            x = sx * (W - 0.6)
            cyl(acc, (x, y + 4.0, zz), 0.16, 8.0, "dark", seg=6)
            box(acc, (x - sx * 0.5, y + 8.0, zz), (1.4, 0.5, 0.8), "dark", roll=sx * 20.0)
            box(acc, (x - sx * 0.6, y + 7.75, zz), (1.0, 0.1, 0.6), "lights", roll=sx * 20.0, light=L_FLOOD)
        # The deck-edge lights (blue), every 12 m.
        for zz in range(-140, 174, 12):
            box(acc, (sx * (W - 0.3), y + 0.12, zz), (0.4, 0.24, 0.4), "lights", light=L_BLUE)
    # The elevators' beacon posts (the spinning reflectors are their own nodes: Beacon_<e>_<k>).
    for e in ELEV:
        for bx, bz in beacon_spots(e):
            cyl(acc, (bx, y + 0.6, bz), 0.32, 1.2, "dark", seg=8)
            cyl(acc, (bx, y + 1.45, bz), 0.42, 0.5, "lights", seg=8, light=L_AMBER)
    # Refuel / umbilical arms outboard of each pad (folded): pedestal, two links, the hose's coupling.
    for e in ELEV:
        for sx in (-1, 1):
            if sx < 0 and LAUNCH_SIDE == "port":
                continue  # (the side we fly off: clear)
            if sx > 0 and ISLAND[2] - 2 < e < ISLAND[3] + 2:
                bx = sx * (W - 7.5)
            else:
                bx = sx * (W - 6.0)
            bz = e - (9.5 if LAUNCH_SIDE == "port" else 6.5)  # (port launch: fore of the starboard deflectors)
            box(acc, (bx, y + 0.9, bz), (1.8, 1.8, 1.8), "dark")
            beam(acc, (bx, y + 1.6, bz), (bx, y + 5.6, bz + 1.2), 0.6, "grey")
            beam(acc, (bx, y + 5.6, bz + 1.2), (bx - sx * 4.5, y + 4.6, bz + 1.8), 0.5, "grey")
            cyl(acc, (bx - sx * 4.5, y + 3.6, bz + 1.8), 0.22, 2.0, "dark", seg=6)
            box(acc, (bx - sx * 4.5, y + 2.4, bz + 1.8), (0.6, 0.5, 0.6), "dark")
            box(acc, (bx, y + 1.9, bz - 0.95), (0.6, 0.6, 0.1), "lights", light=L_GREEN)
    # Deck tractors (tow and service tugs), parked by the lanes.
    for (tx, tz, yaw) in ((-22.0, -160.0, 90.0), (33.0, -140.0, 90.0), (33.0, -84.0, 0.0), (-35.0, -30.0, 0.0),
                          (-34.0, 28.0, 180.0), (34.0, 92.0, 15.0), (-34.0, 140.0, -20.0), (12.0, 162.0, 90.0)):
        if (tx < 0 and LAUNCH_SIDE == "port") or (tz < ELEV[0] - EH and LAUNCH_SIDE == "bow"):
            continue  # (the way we fly off: clear)
        tractor(acc, tx, y, tz, yaw)
    # A mobile deck crane aft of the island.
    crane(acc, 36.0, y, 76.0)
    # Bollards / tie-down fittings and fire stations along the edges.
    for sx in (-1, 1):
        for zz in range(-130, 170, 40):
            box(acc, (sx * (W - 2.2), y + 0.5, zz + 6.0), (1.0, 1.0, 0.7), "dark")
            box(acc, (sx * (W - 2.2), y + 1.15, zz + 6.0), (0.5, 0.3, 0.5), "lights", light=L_RED)


def beacon_spots(e):
    o = EH + 1.6
    return [(-o, e - o), (o, e - o), (o, e + o), (-o, e + o)]


def tractor(acc, x, y, z, yaw):
    c = Vector((x, y, z))
    r = Matrix.Rotation(math.radians(yaw), 3, "Y")
    P = lambda dx, dy, dz: c + r @ Vector((dx, dy, dz))
    # (a low tow tractor, not a box on wheels: the chassis chamfered, the hood sloping down to the front, a cab with a
    # raked windscreen, the tow bar and its hitch, round wheels with hubs)
    box(acc, P(0, 0.85, 0.4), (2.6, 0.8, 4.4), "grey", yaw=yaw)
    frustum(acc, P(0, 1.45, 1.4), (2.4, 2.2), (2.2, 1.6), 0.4, "grey", yaw=yaw)  # the hood, aft of the cab
    frustum(acc, P(0, 1.85, -1.0), (2.3, 1.6), (2.0, 1.0), 1.2, "dark", yaw=yaw)
    ra = Matrix.Rotation(math.radians(yaw), 3, "Y")
    acc.face([P(-0.85, 1.4, -1.83), P(0.85, 1.4, -1.83), P(0.75, 2.3, -1.53), P(-0.75, 2.3, -1.53)], "lights",
             [palette_uv(L_GLASS)] * 4)  # the raked screen
    box(acc, P(0, 2.5, -1.0), (2.1, 0.12, 1.1), "grey", yaw=yaw, bevel=False)  # the cab roof
    box(acc, P(0, 0.8, 2.7), (2.4, 0.5, 0.35), "dark", yaw=yaw, bevel=False)  # the bumper
    beam(acc, P(0, 0.7, 2.9), P(0, 0.55, 4.1), 0.18, "dark")  # the tow bar
    cyl(acc, P(0, 0.55, 4.15), 0.2, 0.25, "dark", seg=8)
    for dx in (-1.35, 1.35):
        for dz in (-1.2, 1.8):
            cyl(acc, P(dx, 0.5, dz), 0.5, 0.45, "dark", seg=12, axis="x")
            cyl(acc, P(dx * 1.17, 0.5, dz), 0.22, 0.1, "grey", seg=8, axis="x")  # the hub
    box(acc, P(0.9, 1.4, -1.9), (0.3, 0.2, 0.1), "lights", yaw=yaw, light=L_AMBER)


def crane(acc, x, y, z):
    box(acc, (x, y + 1.3, z), (4.6, 2.2, 9.0), "grey")
    for dx in (-2.1, 2.1):
        for dz in (-3.2, 3.2):
            cyl(acc, (x + dx, y + 0.8, z + dz), 0.8, 0.6, "dark", seg=8, axis="x")
    box(acc, (x, y + 3.6, z + 2.4), (3.2, 2.4, 3.0), "dark")
    box(acc, (x - 1.0, y + 3.8, z + 0.85), (1.2, 1.4, 0.1), "lights", light=L_GLASS)
    beam(acc, (x, y + 3.0, z - 1.0), (x - 9.0, y + 16.0, z - 6.0), 0.9, "grey")
    beam(acc, (x - 9.0, y + 16.0, z - 6.0), (x - 9.0, y + 9.0, z - 6.0), 0.08, "dark")
    box(acc, (x - 9.0, y + 8.6, z - 6.0), (0.7, 0.8, 0.7), "dark")
    box(acc, (x - 9.1, y + 16.4, z - 6.0), (0.4, 0.3, 0.4), "lights", light=L_RED)


# --- The hangar deck ----------------------------------------------------------------------------------------
# THE BERTHS (the Developer 2026-11-09: "clear up the inside of the TSF carrier, it has those big gantries, remove them, and
# make proper docking spots for the TSFs where they'd be parked during transit, with high up gantries etc as relevant"):
# three between each pair of lifts (fifteen), each machine facing the bow with its front open to walk out. The floor is
# clear: only a docking spine behind each machine comes down to it. The catwalks hang from the ceiling at the cockpit's height: one across
# behind each row, a pier forward between the berths, a gallery down each wall. The centre berths are where the flight
# waits (CarrierShip.bay); the side ones stand empty, the machines on the lifts came out of them.
BERTH_X = (-15.5, 0.0, 15.5)
BERTH_HW = 5.85  # the clear half width (a pier's inner edge)
BERTH_BACK = 7.0  # the cross catwalk's centre aft of the machine
BERTH_WALK = 14.5  # the catwalks over the floor (a Type-89's cockpit; its head is at 18)
PIER_X, PIER_W = 7.75, 3.8  # the piers between the berths (x +-), reaching both machines' chests
GALLERY_X, GALLERY_W = 22.2, 1.6  # the wall galleries
ROW_CELL0 = 24  # the markings atlas: the rows' numbers (1st to 5th)
BANNERS = (29, 30)  # the markings atlas: safety first, no open flame


def walkway(acc, c, s, skip=()):
    """A catwalk's run: steel sides and underside, the open grating on top."""
    box(acc, c, s, "bcolumn", skip=("top",) + tuple(skip))
    x, y, z = c[0], c[1] + s[1] / 2, c[2]
    hx, hz = s[0] / 2, s[2] / 2
    acc.face([Vector((x - hx, y, z - hz)), Vector((x - hx, y, z + hz)), Vector((x + hx, y, z + hz)), Vector((x + hx, y, z - hz))], "walkgrate")


def banner(acc, x, y, z, cell):
    """A safety banner hanging on its batten, both faces (fore and aft)."""
    w, h = 1.1, 4.4
    box(acc, (x, y, z), (w + 0.3, 0.12, 0.12), "bcolumn")
    uv = cell_uv(cell, 0.375, 0.625, 0.0, 1.0)
    y0, y1 = y - h - 0.06, y - 0.06
    acc.face([Vector((x + w / 2, y0, z - 0.02)), Vector((x - w / 2, y0, z - 0.02)), Vector((x - w / 2, y1, z - 0.02)), Vector((x + w / 2, y1, z - 0.02))],
             "marks", [uv[3], uv[2], uv[1], uv[0]])
    acc.face([Vector((x - w / 2, y0, z + 0.02)), Vector((x + w / 2, y0, z + 0.02)), Vector((x + w / 2, y1, z + 0.02)), Vector((x - w / 2, y1, z + 0.02))],
             "marks", [uv[3], uv[2], uv[1], uv[0]])


def berth(acc, bx, bz, cell, y0, y1):
    """One parking berth: the deck plate and foot locks, the rear docking frame, its back clamps, services and number."""
    gy = y0 + BERTH_WALK
    sz = bz + BERTH_BACK + 1.75  # the frame's columns: behind the cross catwalk
    # The deck plate, its border, the foot locks outside the feet.
    pz = bz - 0.75
    box(acc, (bx, y0 + 0.03, pz), (10.4, 0.06, 13.0), "bplate", skip=("bottom",))
    hw, z0, z1 = 5.2, pz - 6.5, pz + 6.5
    c = [(bx - hw, z0), (bx + hw, z0), (bx + hw, z1), (bx - hw, z1)]
    for a, b in zip(c, c[1:] + c[:1]):
        strip(acc, a, b, 0.4, 16, 4.0, y0 + 0.07)
    for sx in (-1, 1):
        box(acc, (bx + sx * 3.5, y0 + 0.2, bz), (0.6, 0.3, 4.0), "clamp", skip=("bottom",))
    # The docking spine: one column behind the machine, floor to ceiling (it hides behind the machine: the hangar stays open),
    # the yoke reaching forward to the shoulders, the umbilicals up its face.
    box(acc, (bx, (y0 + y1) / 2, sz), (1.8, y1 - y0, 1.2), "bcolumn", skip=("top", "bottom"))
    z2 = bz + 4.4
    box(acc, (bx, y0 + 12.2, (z2 + sz) / 2), (1.0, 1.0, sz - z2), "clamp", skip=("+z",))
    box(acc, (bx, y0 + 12.2, z2), (7.4, 0.8, 0.8), "clamp")
    for sx in (-1, 1):
        box(acc, (bx + sx * 3.4, y0 + 12.2, z2 - 0.55), (1.5, 1.6, 0.4), "bcolumn")  # (a clamp's pad)
        cyl(acc, (bx + sx * 0.55, (y0 + 2.0 + gy) / 2, sz - 0.8), 0.18, gy - y0 - 2.0, "bplate", seg=6, cap=False)
    box(acc, (bx, y0 + 0.9, sz - 0.9), (2.8, 1.8, 1.0), "cabinet", skip=("bottom", "-z"))  # the service unit at its foot
    cu = [(0.0, 0.18), (1.0, 0.18), (1.0, 0.82), (0.0, 0.82)]
    fu = sz - 1.4  # (its front: the whole cabinet face, not a world-projected crop)
    acc.face([Vector((bx + 1.4, y0, fu)), Vector((bx - 1.4, y0, fu)), Vector((bx - 1.4, y0 + 1.8, fu)), Vector((bx + 1.4, y0 + 1.8, fu))], "cabinet",
             [cu[3], cu[2], cu[1], cu[0]])
    box(acc, (bx, y0 + 1.95, sz - 1.1), (0.5, 0.2, 0.3), "lights", light=L_GREEN)
    # The row's lift number on the spine over the catwalk, a lamp over the machine.
    h, y2 = 2.4, gy + 2.2
    box(acc, (bx, y2 + h / 2, sz - 0.65), (h + 0.3, h + 0.3, 0.14), "bcolumn", skip=("+z",))
    box(acc, (bx, y2 + h / 2, sz + 0.65), (h + 0.3, h + 0.3, 0.14), "bcolumn", skip=("-z",))
    fz = sz - 0.74
    uv = cell_uv(cell)
    acc.face([Vector((bx + h / 2, y2, fz)), Vector((bx - h / 2, y2, fz)), Vector((bx - h / 2, y2 + h, fz)), Vector((bx + h / 2, y2 + h, fz))],
             "marks", [uv[3], uv[2], uv[1], uv[0]])
    fz = sz + 0.74  # (and on its aft face: what a machine waiting behind this row looks at)
    acc.face([Vector((bx - h / 2, y2, fz)), Vector((bx + h / 2, y2, fz)), Vector((bx + h / 2, y2 + h, fz)), Vector((bx - h / 2, y2 + h, fz))],
             "marks", [uv[3], uv[2], uv[1], uv[0]])
    box(acc, (bx, y1 - 1.9, bz), (0.5, 0.2, 5.0), "lights", light=L_FLUO)


def build_berths(acc, y0, y1):
    gy = y0 + BERTH_WALK
    rails = []  # the amber top rails: (x0, x1, z0, z1)
    inner = GALLERY_X - GALLERY_W / 2
    for n, e in enumerate(ELEV):
        bz = e + BAY_DZ
        rz = bz + BERTH_BACK
        tip = bz - 4.0
        for bx in BERTH_X:
            berth(acc, bx, bz, ROW_CELL0 + n, y0, y1)
            rails.append((bx - BERTH_HW, bx + BERTH_HW, rz - 1.15, rz - 1.15))
        # The cross catwalk, wall gallery to wall gallery.
        walkway(acc, (0.0, gy, rz), (2 * inner, 0.3, 2.4), skip=("-x", "+x"))
        rails.append((-inner, inner, rz + 1.15, rz + 1.15))
        # The piers forward between the berths, hung from the ceiling.
        for sx in (-1, 1):
            px = sx * PIER_X
            walkway(acc, (px, gy, (tip + rz - 1.2) / 2), (PIER_W, 0.3, rz - 1.2 - tip), skip=("+z",))
            hx = PIER_W / 2
            rails += [(px - hx, px - hx, tip, rz - 1.15), (px + hx, px + hx, tip, rz - 1.15), (px - hx, px + hx, tip, tip)]
            for zz, w in ((tip + 0.8, 0.55), (rz, 0.7)):
                box(acc, (px, (gy + y1) / 2, zz), (w, y1 - gy, w), "bcolumn", skip=("top", "bottom"))
            # The boarding arms, swung back along the pier's edges, their hinges at the tip.
            for s2 in (-1, 1):
                ax = px + s2 * (hx - 0.32)
                box(acc, (ax, gy + 0.42, tip + 3.6), (0.34, 0.5, 6.0), "clamp")
                cyl(acc, (ax, gy + 0.55, tip + 0.5), 0.3, 0.8, "bcolumn", seg=6)
            box(acc, (px, gy + 1.5, tip + 0.1), (0.5, 0.25, 0.25), "lights", light=L_AMBER)  # its lamp
            banner(acc, px, gy - 0.2, tip + 2.2, BANNERS[(n + (sx > 0)) % 2])
            # Ammunition and spares stacked under the pier, clear of both berths.
            kx, kz = px + sx * 0.3, rz - (1.0 + (n * 3 + (sx > 0)) % 3)
            box(acc, (kx, y0 + 0.75, kz), (2.6, 1.5, 1.6), "crate", skip=("bottom",))
            box(acc, (kx - sx * 0.2, y0 + 1.95, kz + 0.1), (1.8, 0.9, 1.2), "crate", skip=("bottom",))
    # The wall galleries, all the way down, the rail broken where each cross catwalk joins.
    cuts = [e + BAY_DZ + BERTH_BACK for e in ELEV]
    za, zb = HANGAR_Z
    for sx in (-1, 1):
        walkway(acc, (sx * GALLERY_X, gy, (za + zb) / 2), (GALLERY_W, 0.3, zb - za), skip=("-z", "+z"))
        for zz in range(int(za) + 6, int(zb), 16):
            box(acc, (sx * GALLERY_X, gy - 0.45, zz), (GALLERY_W, 0.6, 0.3), "bcolumn")
        a = za
        for c in cuts + [zb + 1.2]:
            rails.append((sx * inner, sx * inner, a, min(c - 1.2, zb)))
            a = c + 1.2
    # A ladder down from the gallery by each row, alternating sides.
    for n, e in enumerate(ELEV):
        sx = -1 if n % 2 else 1
        box(acc, (sx * 22.9, (y0 + gy + 1.0) / 2, e + BAY_DZ - 7.0), (0.1, gy + 1.0 - y0, 0.8), "clamp")
    for x0, x1, z0, z1 in rails:
        if x0 == x1:
            box(acc, (x0, gy + 1.05, (z0 + z1) / 2), (0.08, 0.08, z1 - z0), "lights", light=L_AMBER, skip=("-z", "+z"))
        else:
            box(acc, ((x0 + x1) / 2, gy + 1.05, z0), (x1 - x0, 0.08, 0.08), "lights", light=L_AMBER, skip=("-x", "+x"))


def build_hangar(acc):
    y0, y1 = HANGAR_Y, DECK_Y - DECK_T - 0.05
    za, zb = HANGAR_Z
    X = HANGAR_X
    pit = 1.6  # the platform's thickness: it rests in a pit, flush
    # The floor (holes for the elevators' pits).
    xs = [-X, -EH, EH, X]
    zs = [za]
    for e in ELEV:
        zs += [e - EH, e + EH]
    zs.append(zb)
    for j in range(len(zs) - 1):
        for i in range(3):
            if j % 2 == 1 and i == 1:
                continue
            x0, x1, z0, z1 = xs[i], xs[i + 1], zs[j], zs[j + 1]
            acc.face([Vector((x0, y0, z0)), Vector((x0, y0, z1)), Vector((x1, y0, z1)), Vector((x1, y0, z0))], "hfloor")
            # The ceiling (the deck's underside, its girders' plating), holes for the shafts.
            acc.face([Vector((x0, y1, z0)), Vector((x1, y1, z0)), Vector((x1, y1, z1)), Vector((x0, y1, z1))], "dark")
    for e in ELEV:
        c = [(-EH, e - EH), (EH, e - EH), (EH, e + EH), (-EH, e + EH)]
        for a, b in zip(c, c[1:] + c[:1]):
            acc.face([Vector((b[0], y0 - pit, b[1])), Vector((b[0], y0, b[1])), Vector((a[0], y0, a[1])), Vector((a[0], y0 - pit, a[1]))], "dark")
        acc.face([Vector((-EH, y0 - pit, e - EH)), Vector((-EH, y0 - pit, e + EH)), Vector((EH, y0 - pit, e + EH)), Vector((EH, y0 - pit, e - EH))], "dark")
        # The shaft's guide rails at its corners, floor to ceiling, and the hazard frame on the floor.
        for sx in (-1, 1):
            for sz in (-1, 1):
                ibeam(acc, (sx * (EH + 0.45), (y0 + y1) / 2, e + sz * (EH + 0.45)), y1 - y0, 0.9, 0.9, "dark")
                box(acc, (sx * (EH + 0.25), (y0 + y1) / 2, e + sz * (EH - 1.4)), (0.5, y1 - y0, 0.4), "grey")
        for a, b in (((-EH - 0.8, e - EH - 0.8), (EH + 0.8, e - EH - 0.8)), ((EH + 0.8, e - EH - 0.8), (EH + 0.8, e + EH + 0.8)),
                     ((EH + 0.8, e + EH + 0.8), (-EH - 0.8, e + EH + 0.8)), ((-EH - 0.8, e + EH + 0.8), (-EH - 0.8, e - EH - 0.8))):
            strip(acc, a, b, 1.6, 15, 3.2, y0 + 0.01)
    # The walls, inward facing; the end bulkheads.
    acc.face([Vector((-X, y0, za)), Vector((-X, y1, za)), Vector((-X, y1, zb)), Vector((-X, y0, zb))], "hwall")
    acc.face([Vector((X, y0, za)), Vector((X, y0, zb)), Vector((X, y1, zb)), Vector((X, y1, za))], "hwall")
    acc.face([Vector((-X, y0, za)), Vector((X, y0, za)), Vector((X, y1, za)), Vector((-X, y1, za))], "hwall")
    acc.face([Vector((-X, y0, zb)), Vector((-X, y1, zb)), Vector((X, y1, zb)), Vector((X, y0, zb))], "hwall")
    # Frames down the walls; the ceiling's girders (clear of the shafts).
    for zz in range(int(za) + 6, int(zb), 8):
        for sx in (-1, 1):
            ibeam(acc, (sx * (X - 0.5), (y0 + y1) / 2, zz), y1 - y0, 1.0, 1.1, "grey")
        if not any(abs(zz - e) < EH + 1.0 for e in ELEV):
            box(acc, (0, y1 - 0.9, zz), (2 * X, 1.8, 0.8), "grey", skip=("top",))
    build_berths(acc, y0, y1)
    # The lights: fluorescent strips on the ceiling, sodium lamps on the walls.
    for zz in range(int(za) + 10, int(zb), 10):
        if any(abs(zz - e) < EH + 1.0 for e in ELEV):
            continue
        for sx in (-1, 1):
            box(acc, (sx * 16.0, y1 - 1.9, zz), (0.5, 0.2, 4.0), "lights", light=L_FLUO)
    for zz in range(int(za) + 14, int(zb), 16):
        for sx in (-1, 1):
            box(acc, (sx * (X - 1.2), 23.0, zz), (0.8, 0.6, 1.2), "dark")
            box(acc, (sx * (X - 1.4), 22.6, zz), (0.6, 0.15, 1.0), "lights", light=L_SODIUM)
    # Kit along the walls: crates, carts, spare armour on stands, hose reels.
    import random
    r = random.Random(18)
    for zz in range(int(za) + 4, int(zb) - 4, 7):
        if not any(abs(zz - e) < EH - 1.0 for e in ELEV):
            continue  # (between the shafts: the berths)
        for sx in (-1, 1):
            if r.random() < 0.55:
                w, h, d = r.uniform(2, 4), r.uniform(1.2, 3), r.uniform(2, 5)
                r.choice(["dark", "grey"])  # (keeps the layout's dice)
                cc = (sx * (X - 1.6 - w / 2), y0 + h / 2, zz + r.uniform(-1, 1))
                box(acc, cc, (w, h, d), "crate")
                box(acc, (cc[0], y0 + h - 0.12, cc[2]), (w + 0.08, 0.16, d + 0.08), "dark", bevel=False)  # the lid's rim
                for k in (-0.3, 0.3):  # the straps
                    box(acc, (cc[0], cc[1], cc[2] + k * d), (w + 0.04, h + 0.04, 0.12), "dark", bevel=False, skip=("bottom",))
            elif r.random() < 0.4:
                box(acc, (sx * (X - 3.5), y0 + 3.0, zz), (0.4, 6.0, 3.6), "grey", roll=sx * 12.0)  # an armour plate on its stand
                box(acc, (sx * (X - 2.8), y0 + 0.3, zz), (2.2, 0.6, 3.0), "dark")
            else:
                cyl(acc, (sx * (X - 1.4), y0 + 1.0, zz), 1.0, 0.8, "dark", seg=8, axis="x")


def build_elevator(i):
    acc = Acc("Elevator_%d" % (i + 1))
    e = EH - 0.2
    t = 1.6
    # The top: the flight deck's own plate (it is part of the deck when it's up), its hazard frame and number painted on.
    acc.face([Vector((-e, 0, -e)), Vector((-e, 0, e)), Vector((e, 0, e)), Vector((e, 0, -e))], "deck")
    for a, b in (((-e + 0.8, -e + 0.8), (e - 0.8, -e + 0.8)), ((e - 0.8, -e + 0.8), (e - 0.8, e - 0.8)),
                 ((e - 0.8, e - 0.8), (-e + 0.8, e - 0.8)), ((-e + 0.8, e - 0.8), (-e + 0.8, -e + 0.8))):
        strip(acc, a, b, 1.4, 15, 2.8, 0.012)
    decal(acc, (e - 4.6, 0.0, e - 4.6), (6.0, 6.0), 10 + i, yaw=0.0)
    for a, b in (((-4.5, -4.5), (4.5, -4.5)), ((4.5, -4.5), (4.5, 4.5)), ((4.5, 4.5), (-4.5, 4.5)), ((-4.5, 4.5), (-4.5, -4.5))):
        strip(acc, a, b, 0.35, 16, 3.0, 0.012)  # the footprint box a TSF stands in
    box(acc, (0, -t / 2, 0), (2 * e, t, 2 * e), "dark", skip=("top",))
    for k in (-1, 1):  # the girders under it, and the ram
        box(acc, (k * 6.0, -t - 0.7, 0), (1.2, 1.4, 2 * e - 1.0), "dark")
        box(acc, (0, -t - 0.7, k * 6.0), (2 * e - 1.0, 1.4, 1.2), "dark")
    cyl(acc, (0, -t - 1.4 - 5.0, 0), 2.2, 10.0, "piston", seg=10, wrap=True)
    cyl(acc, (0, -t - 1.4 - 10.0 - 6.5, 0), 1.7, 13.0, "piston", seg=10, wrap=True)
    cyl(acc, (0, -t - 1.4 - 23.0 - 4.0, 0), 1.3, 8.0, "piston", seg=10, wrap=True)
    # The locking dogs at the edges.
    for sx in (-1, 1):
        for sz in (-1, 0, 1):
            box(acc, (sx * (e + 0.12), -0.6, sz * 7.0), (0.24, 0.8, 1.6), "grey")
            box(acc, (sz * 7.0, -0.6, sx * (e + 0.12)), (1.6, 0.8, 0.24), "grey")
    return acc


def build_deflector(i):
    acc = Acc("Deflector_%d" % (i + 1))
    w, d, t = 13.0, DEFL_D, 0.3
    # A LOW RAMP (the Developer 2026-11-08: "have the blast deflectors more subtle and make them more ramp shaped"): lying
    # flat, the hinge along x at the origin and the panel aft (+z); raised RAMP_DEG (carrier_ship.gd DEFLECT_DEG) it is a
    # solid wedge, its sides and back reaching the deck (built in the panel's frame so they stand plumb when raised; flat,
    # they sit in the deck). Deck-dark, one thin hazard band along its high edge.
    ca, sa = math.cos(math.radians(RAMP_DEG)), math.sin(math.radians(RAMP_DEG))
    by, bz = -d * ca * sa, d * ca * ca  # the deck under the high edge, raised

    def f(pts, mat, out, uvs=None):
        pts = [Vector(q) for q in pts]
        n = (pts[1] - pts[0]).cross(pts[2] - pts[0])
        if n.dot(Vector(out)) < 0:
            pts = pts[::-1]
            uvs = uvs[::-1] if uvs else None
        acc.face(pts, mat, uvs)
    band = 0.7
    f([(-w / 2, t, 0), (-w / 2, t, d - band), (w / 2, t, d - band), (w / 2, t, 0)], "dark", (0, 1, 0))
    f([(-w / 2, t, d - band), (-w / 2, t, d), (w / 2, t, d), (w / 2, t, d - band)], "marks", (0, 1, 0),
      [cell_uv(21, 0.0, 1.0, 0.0, 0.12)[k] for k in (0, 3, 2, 1)])
    f([(-w / 2, t, d), (w / 2, t, d), (w / 2, by, bz), (-w / 2, by, bz)], "dark", (0, -sa, ca))
    for sx in (-1, 1):
        f([(sx * w / 2, 0, 0), (sx * w / 2, t, 0), (sx * w / 2, t, d), (sx * w / 2, by, bz)], "dark", (sx, 0, 0))
    f([(-w / 2, 0, 0), (w / 2, 0, 0), (w / 2, t, 0), (-w / 2, t, 0)], "dark", (0, 0, -1))
    cyl(acc, (0, 0.15, 0), 0.22, w, "grey", seg=6, axis="x")
    # (ribs down the panel: a cooled steel plate, not a flat slab; the Developer's playtest 2026-11-21, carrier quality pass)
    for rx in (-5.0, -2.5, 0.0, 2.5, 5.0):
        box(acc, (rx, t + 0.09, (d - band) / 2), (0.3, 0.18, d - band - 0.4), "grey", bevel=False, skip=("bottom",))
    return acc


def build_beacon():
    global _light_k
    _light_k = L_AMBER
    acc = Acc("Beacon")
    # A round rotating lamp over the post's lens (the Developer 2026-11-09: "are they meant to be triangles or is that meant to
    # be light cones?": it was two flat fins, a bow tie): one half of the dome lit amber, the other a dark shroud, so it flashes
    # as it turns.
    seg, r, h = 12, 0.62, 0.7
    def P(rr, a, yy):
        return Vector((math.cos(a) * rr, yy, math.sin(a) * rr))
    for i in range(seg):
        mat = "lights" if i < seg / 2 else "dark"
        a0, a1 = i / seg * math.tau, (i + 1) / seg * math.tau
        acc.face([P(r, a1, -h / 2), P(r, a0, -h / 2), P(r, a0, h / 2), P(r, a1, h / 2)], mat, smooth=True)
        acc.face([P(r, a1, h / 2), P(r, a0, h / 2), P(r * 0.62, a0, h / 2 + 0.34), P(r * 0.62, a1, h / 2 + 0.34)], mat, smooth=True)
        acc.face([P(r * 0.62, a1, h / 2 + 0.34), P(r * 0.62, a0, h / 2 + 0.34), Vector((0, h / 2 + 0.5, 0))], mat, smooth=True)
    return acc


def build_lod():
    acc = Acc("Ship_LOD")
    build_hull(acc, n=14, levels=[0, 2, 4, 5])
    y1, y0 = DECK_Y, DECK_Y - DECK_T
    ol = deck_outline()
    acc.face([Vector((x, y1, z)) for x, z in reversed(ol)], "deck")
    acc.face([Vector((x, y0, z)) for x, z in ol], "deck")
    for a, b in zip(ol, ol[1:] + ol[:1]):
        acc.face([Vector((a[0], y0, a[1])), Vector((b[0], y0, b[1])), Vector((b[0], y1, b[1])), Vector((a[0], y1, a[1]))][::-1], "hull")
    x0, x1, z0, z1 = ISLAND
    cx = (x0 + x1) / 2 + 0.5
    box(acc, ((x0 + x1) / 2, DECK_Y - 1.0, (z0 + z1) / 2), (x1 - x0, 2.0, z1 - z0), "deck")
    isl = Acc("island_lod")  # (the island's blocks at the old size, through island_xf as the near one's)
    box(isl, (cx, DECK_Y + 8.5, 0.0), (11.0, 17.0, 50.0), "grey", skip=("bottom",))
    box(isl, (cx, DECK_Y + 20.0, -4.0), (11.0, 6.0, 22.0), "grey", skip=("bottom",))
    box(isl, (cx, DECK_Y + 21.0, 22.0), (8.0, 9.0, 12.0), "grey", skip=("bottom",))
    box(isl, (cx, DECK_Y + 32.0, -3.0), (1.6, 18.0, 1.6), "grey", skip=("bottom",))
    acc.merge(isl, island_xf)
    return acc


# --- Build, save, export -------------------------------------------------------------------------------------
def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    ship = Acc("Ship")
    build_hull(ship)
    build_deck(ship)
    build_markings(ship)
    isl = Acc("island")
    build_island(isl)
    ship.merge(isl, island_xf)
    build_hull_details(ship)
    build_deck_kit(ship)
    hangar = Acc("Hangar")
    build_hangar(hangar)
    obs = [ship.build(), hangar.build()]
    counts = {"Ship": ship.tris(), "Hangar": hangar.tris()}
    for i in range(len(ELEV)):
        a = build_elevator(i)
        ob = a.build()
        ob.location = B((0, DECK_Y, ELEV[i]))
        obs.append(ob)
        counts[ob.name] = a.tris()
    pads = pad_spots()
    for i, (px, pz) in enumerate(pads):
        a = build_deflector(i)
        ob = a.build()
        if LAUNCH_SIDE == "port":
            ob.location = B((px + DEFL_OFF, DECK_Y, pz))
            ob.rotation_euler = (0.0, 0.0, math.radians(90.0))  # (its panel toward +x: starboard, behind a machine facing port)
        else:
            ob.location = B((px, DECK_Y, pz + DEFL_OFF))
        obs.append(ob)
        counts["Deflector"] = a.tris()
    r = build_radar()
    ob = r.build()
    ob.location = B(radar_pos())
    obs.append(ob)
    counts["Radar_1"] = r.tris()
    bc = build_beacon()
    bob = bc.build()
    counts["Beacon"] = bc.tris()
    first = True
    for ei, e in enumerate(ELEV):
        for k, (bx, bz) in enumerate(beacon_spots(e)):
            ob = bob if first else bpy.data.objects.new("Beacon_%d_%d" % (ei + 1, k + 1), bob.data)
            if first:
                ob.name = "Beacon_1_1"
                first = False
            else:
                bpy.context.scene.collection.objects.link(ob)
            ob.location = B((bx, DECK_Y + 1.5, bz))
            obs.append(ob)
    lod = build_lod()
    obs.append(lod.build())
    counts["Ship_LOD"] = lod.tris()
    total = counts["Ship"] + counts["Hangar"] + 5 * counts["Elevator_1"] + 10 * counts["Deflector"] + counts["Radar_1"] + 20 * counts["Beacon"]
    print("TRIS", counts, "total (near):", total)
    os.makedirs(OUT, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=BLEND)
    bpy.ops.object.select_all(action="DESELECT")
    for ob in obs:
        ob.select_set(True)
    bpy.ops.export_scene.gltf(filepath=GLB, export_format="GLB", use_selection=True, export_apply=True,
                              export_yup=True, export_texcoords=True, export_normals=True, export_materials="EXPORT")
    print("wrote", GLB)
    return obs


def pad_spots():
    out = []
    for e in ELEV:
        out += [(-PAD_X, e), (PAD_X, e)]
    return out


def render(out_dir):
    """Workbench check renders: side, top, three-quarter, the elevator from the deck."""
    os.makedirs(out_dir, exist_ok=True)
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "STUDIO"
    sc.display.shading.color_type = "TEXTURE"
    sc.render.resolution_x, sc.render.resolution_y = 1600, 900
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.clip_end = 5000
    def shot(name, pos, look, ortho=0.0):
        lod = name == "lod"  # (the far silhouette alone; the near ship without it otherwise)
        for ob in sc.objects:
            if ob.type == "MESH":
                ob.hide_render = (ob.name != "Ship_LOD") if lod else (ob.name == "Ship_LOD")
        cam.location = B(pos)
        d = B(look) - B(pos)
        cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
        cam.data.type = "ORTHO" if ortho else "PERSP"
        cam.data.ortho_scale = ortho or 1
        cam.data.lens = 35
        sc.render.filepath = os.path.join(out_dir, name + ".png")
        bpy.ops.render.render(write_still=True)
    shot("side", (-600, 15, 0), (0, 15, 0), 400)
    shot("top", (0, 600, 0.01), (0, 0, 0), 700)
    shot("quarter", (-310, 165, -310), (0, 20, 0))
    shot("elevator", (-30, 40, -30), (0, 30, -4))
    shot("bow", (-90, 60, -290), (0, 20, -150))
    shot("stern", (110, 70, 300), (0, 25, 140))
    shot("island", (-60, 70, -60), (50, 45, 10))
    shot("starboard", (320, 120, 120), (0, 20, 0))
    shot("lod", (-310, 165, -310), (0, 20, 0))


if __name__ == "__main__":
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    build()
    if argv and argv[0] == "render":
        render(argv[1])
