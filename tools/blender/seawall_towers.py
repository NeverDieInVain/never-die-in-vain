"""THE SEAWALL's mountain installations (the Developer 2026-11-04: "add in defences like mountain gun batteries, radar
toweres and comm towers etc, laser class can fire on these as per lore (they target advanced tech)"): what stands on the
two ridges' crests and shoulders, seen against the sky from the beach. Steel in vertex colours (shaded per strut, the
comm mast in red-and-white aviation bands), concrete in assets/seawall/concrete.png at world scale.

    blender -b -P tools/blender/seawall_towers.py

Godot axes in the builders (x across, y up, -z forward); Blender y = -Godot z. Origin: the ground at the middle; the
concrete footings run 12-14 m under it (it sits into a slope). Writes, into assets/seawall/:
  ridge_battery.glb       the gun pit: an octagonal concrete ring wall, its floor, the ammunition bunker behind
  ridge_battery_gun.glb   the twin-barrelled turret (its own file: it turns; origin its pivot on the pit floor, 0.3 m up)
  radar_tower.glb         a concrete hut, a 28 m lattice mast on its roof, the platform (the dish's axis at RADAR_AXIS)
  radar_dish.glb          the air-search reflector on its pedestal (its own file: it turns; origin its axis)
  comm_tower.glb          a 64 m banded lattice mast, microwave drums, the crossarms and the whip, the relay hut
scripts/seawall_towers.gd places them at the zone's "defences" "ridge" sites and keeps RADAR_AXIS in step.
Each file is one mesh a material (one draw each, a MultiMesh for all the sites of a kind).
"""
import bpy
import math
import os
import random

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "seawall")
TEX = os.path.join(OUT, "concrete.png")
RADAR_AXIS = 37.0  # (scripts/seawall_towers.gd RADAR_AXIS)
rng = random.Random(1104)
bpy.ops.wm.read_factory_settings(use_empty=True)


def _mat_tex(name):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Roughness"].default_value = 0.92
    t = m.node_tree.nodes.new("ShaderNodeTexImage")
    t.image = bpy.data.images.load(TEX)
    m.node_tree.links.new(t.outputs["Color"], b.inputs["Base Color"])
    return m


def _mat_vc(name, rough=0.6, metal=0.3, double=False):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    c = m.node_tree.nodes.new("ShaderNodeVertexColor")
    c.layer_name = "Col"
    m.node_tree.links.new(c.outputs["Color"], b.inputs["Base Color"])
    m.use_backface_culling = not double
    return m


CONC = _mat_tex("concrete")
STEEL = _mat_vc("steel")
DISH = _mat_vc("dish", 0.5, 0.2, double=True)


def shade(rgb, k=0.08):
    """The colour with a little per-piece variation (weathering: no two struts quite alike)."""
    f = 1.0 + rng.uniform(-k, k)
    return tuple(min(1.0, max(0.0, c * f)) for c in rgb)


class Part:
    """One mesh of one material: quads in Godot coordinates, each with a colour; UVs at world scale (/ uvs m)."""

    def __init__(self, name, mat, uvs=10.0):
        self.name, self.mat, self.uvs = name, mat, uvs
        self.v, self.f, self.c = [], [], []

    def face(self, pts, col, center=None, flip=False):
        """A face; with `center`, wound so its normal points away from it (the primitive's middle: outward); flip after."""
        if center is not None:
            n = [0.0, 0.0, 0.0]
            for a in range(len(pts)):
                p, q = pts[a], pts[(a + 1) % len(pts)]
                n[0] += (p[1] - q[1]) * (p[2] + q[2])
                n[1] += (p[2] - q[2]) * (p[0] + q[0])
                n[2] += (p[0] - q[0]) * (p[1] + q[1])
            m = [sum(p[k] for p in pts) / len(pts) - center[k] for k in range(3)]
            if sum(n[k] * m[k] for k in range(3)) < 0.0:
                pts = list(reversed(pts))
        if flip:
            pts = list(reversed(pts))
        i = len(self.v)
        self.v.extend(pts)
        self.f.append(list(range(i, i + len(pts))))
        self.c.append(col)

    def box(self, lo, hi, col, front_in=0.0):
        """An axis box lo..hi; front_in > 0 pulls the top's front (-z) edge back (a sloped glacis)."""
        (x0, y0, z0), (x1, y1, z1) = lo, hi
        c = ((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2)
        b = [(x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1)]
        t = [(x0, y1, z0 + front_in), (x1, y1, z0 + front_in), (x1, y1, z1), (x0, y1, z1)]
        self.face([b[0], b[1], b[2], b[3]], col, c)
        self.face([t[3], t[2], t[1], t[0]], col, c)
        for k in range(4):
            j = (k + 1) % 4
            self.face([b[k], t[k], t[j], b[j]], col, c)

    def prism(self, ring_lo, ring_hi, col, inward=False):
        """Side faces between two matching rings of points (no caps), facing out from the rings' middle (inward: in)."""
        n = len(ring_lo)
        c = [sum(p[k] for p in ring_lo + ring_hi) / (2 * n) for k in range(3)]
        for k in range(n):
            j = (k + 1) % n
            self.face([ring_lo[k], ring_lo[j], ring_hi[j], ring_hi[k]], col, c, inward)

    def strut(self, p, q, t, col):
        """A square bar t wide from p to q (its four sides, no ends: they never show)."""
        d = [q[i] - p[i] for i in range(3)]
        L = math.sqrt(sum(x * x for x in d)) or 1.0
        d = [x / L for x in d]
        up = (0.0, 1.0, 0.0) if abs(d[1]) < 0.9 else (1.0, 0.0, 0.0)
        a = _norm(_cross(d, up))
        b = _cross(a, d)
        h = t * 0.5
        ring = [(-h, -h), (h, -h), (h, h), (-h, h)]
        lo = [tuple(p[i] + a[i] * u + b[i] * w for i in range(3)) for u, w in ring]
        hi = [tuple(q[i] + a[i] * u + b[i] * w for i in range(3)) for u, w in ring]
        self.prism(lo, hi, col)

    def cyl(self, c, axis, r, L, col, segs=10, caps=True, r2=None):
        """A cylinder centred on c along axis ('x', 'y' or 'z'), length L."""
        r2 = r if r2 is None else r2
        lo, hi = [], []
        for k in range(segs):
            a = 2.0 * math.pi * k / segs
            u, w = math.cos(a), math.sin(a)
            if axis == "y":
                lo.append((c[0] + u * r, c[1] - L / 2, c[2] + w * r))
                hi.append((c[0] + u * r2, c[1] + L / 2, c[2] + w * r2))
            elif axis == "z":
                lo.append((c[0] + u * r, c[1] + w * r, c[2] + L / 2))
                hi.append((c[0] + u * r2, c[1] + w * r2, c[2] - L / 2))
            else:
                lo.append((c[0] - L / 2, c[1] + u * r, c[2] + w * r))
                hi.append((c[0] + L / 2, c[1] + u * r2, c[2] + w * r2))
        self.prism(lo, hi, col)
        if caps:
            self.face(lo, col, c)
            self.face(hi, col, c)

    def build(self, coll):
        bv = [(x, -z, y) for (x, y, z) in self.v]  # (Godot -> Blender)
        me = bpy.data.meshes.new(self.name)
        me.from_pydata(bv, [], self.f)
        me.validate()
        me.materials.append(self.mat)
        uv = me.uv_layers.new(name="UVMap")
        ca = me.color_attributes.new(name="Col", type="BYTE_COLOR", domain="CORNER")
        for pi, poly in enumerate(me.polygons):
            n = poly.normal
            ax = max(range(3), key=lambda i: abs(n[i]))
            col = self.c[pi] if pi < len(self.c) else (0.5, 0.5, 0.5)
            for li in poly.loop_indices:
                co = me.vertices[me.loops[li].vertex_index].co
                u, v = (co.x, co.y) if ax == 2 else ((co.x, co.z) if ax == 1 else (co.y, co.z))
                uv.data[li].uv = (u / self.uvs, v / self.uvs)
                ca.data[li].color = (*col, 1.0)
            poly.use_smooth = False
        ob = bpy.data.objects.new(self.name, me)
        coll.objects.link(ob)
        return ob


def _cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def _norm(a):
    L = math.sqrt(sum(x * x for x in a)) or 1.0
    return tuple(x / L for x in a)


def export(name, parts):
    coll = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(coll)
    obs = [p.build(coll) for p in parts if p.f]
    for o in bpy.context.scene.objects:
        o.select_set(o in obs)
    path = os.path.join(OUT, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_apply=True, use_selection=True)
    tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in obs)
    print("wrote", path, len(obs), "meshes", tris, "tris")


def lattice(part, y0, y1, w0, w1, bays, leg, brace, colour_of):
    """A square lattice mast: four legs tapering w0 -> w1 wide from y0 to y1, each bay X-braced on all four faces with a
    horizontal girt. colour_of(bay) -> rgb."""
    def corner(k, y):
        t = (y - y0) / (y1 - y0)
        h = (w0 + (w1 - w0) * t) * 0.5
        return [(-h, y, -h), (h, y, -h), (h, y, h), (-h, y, h)][k]
    for b in range(bays):
        ya = y0 + (y1 - y0) * b / bays
        yb = y0 + (y1 - y0) * (b + 1) / bays
        col = colour_of(b)
        for k in range(4):
            j = (k + 1) % 4
            part.strut(corner(k, ya), corner(k, yb), leg, shade(col, 0.04))
            part.strut(corner(k, ya), corner(j, yb), brace, shade(col, 0.06))
            part.strut(corner(j, ya), corner(k, yb), brace, shade(col, 0.06))
            part.strut(corner(k, yb), corner(j, yb), brace, shade(col, 0.06))


GALV = (0.46, 0.49, 0.47)  # weathered galvanised steel
OLIVE = (0.30, 0.32, 0.25)  # the army's guns
DARK = (0.07, 0.07, 0.07)
ORANGE = (0.80, 0.20, 0.07)  # aviation bands
WHITE = (0.86, 0.85, 0.80)
RED_LAMP = (0.95, 0.08, 0.05)


def hut(part, dark, x0, x1, z0, z1, h, door_z1=True):
    """A squat concrete equipment hut, sunk 6 m, a roof slab over it, a dark steel door."""
    part.box((x0, -14.0, z0), (x1, h, z1), WHITE)
    part.box((x0 - 0.6, h, z0 - 0.6), (x1 + 0.6, h + 0.9, z1 + 0.6), WHITE)
    zc = z1 if door_z1 else z0
    dz = 0.25 if door_z1 else -0.25
    xm = (x0 + x1) * 0.5
    dark.box((xm - 1.4, 0.0, min(zc, zc + dz)), (xm + 1.4, 3.0, max(zc, zc + dz)), shade(DARK, 0.02))
    dark.box((x0 + 1.0, h - 1.8, min(zc, zc + dz)), (x0 + 3.0, h - 1.0, max(zc, zc + dz)), shade((0.12, 0.14, 0.15), 0.02))


# --- THE RIDGE BATTERY: the pit ---
conc = Part("battery_concrete", CONC, 8.0)
steel = Part("battery_steel", STEEL)
ring_lo, ring_hi, in_lo, in_hi = [], [], [], []
for k in range(8):
    a = math.pi * (k + 0.5) / 4.0
    ro, ri = 16.0, 13.0
    # (the front three faces, toward -z, are lower: the barrels clear the parapet)
    front = -math.cos(a) > 0.3
    top = 1.6 if front else 3.4
    ring_lo.append((math.sin(a) * ro, -12.0, -math.cos(a) * ro))
    ring_hi.append((math.sin(a) * ro, top, -math.cos(a) * ro))
    in_lo.append((math.sin(a) * ri, 0.2, -math.cos(a) * ri))
    in_hi.append((math.sin(a) * ri, top, -math.cos(a) * ri))
conc.prism(ring_lo, ring_hi, WHITE)
conc.prism(in_lo, in_hi, WHITE, inward=True)
for k in range(8):
    j = (k + 1) % 8
    conc.face([ring_hi[k], ring_hi[j], in_hi[j], in_hi[k]], WHITE, (0.0, -100.0, 0.0))  # (the parapet's top)
conc.face([(p[0], 0.2, p[2]) for p in in_lo], WHITE, (0.0, -100.0, 0.0))  # (the pit floor)
# The ammunition bunker behind (+z), half sunk, its blast door toward the pit, a hoist rail over to the gun.
conc.box((-7.0, -12.0, 15.0), (7.0, 4.2, 25.0), WHITE)
conc.box((-7.6, 4.2, 14.4), (7.6, 5.2, 25.6), WHITE)
steel.box((-2.0, 0.2, 14.7), (2.0, 3.4, 15.0), shade(DARK, 0.02))
steel.strut((0.0, 4.6, 15.0), (0.0, 4.6, 11.0), 0.5, shade(OLIVE))
# Ready-round lockers inside the parapet, the crew's splinter shields.
for sx in (-1, 1):
    steel.box((sx * 11.8 - 1.0, 0.2, 4.0), (sx * 11.8 + 1.0, 2.0, 7.5), shade(OLIVE))
    steel.box((sx * 9.5 - 0.15, 0.2, 9.0), (sx * 9.5 + 0.15, 2.4, 11.5), shade(OLIVE))
export("ridge_battery", [conc, steel])

# --- THE RIDGE BATTERY: the turret ---
gun = Part("battery_gun", STEEL)
gun.cyl((0.0, 0.85, 0.0), "y", 7.2, 1.3, shade((0.24, 0.25, 0.21)), segs=16)
gun.box((-6.0, 1.5, -5.5), (6.0, 6.8, 6.5), shade(OLIVE), front_in=3.0)
gun.box((-5.4, 6.8, -1.2), (5.4, 7.3, 5.8), shade((0.27, 0.29, 0.23)))
gun.box((-2.6, 5.7, 3.5), (-1.0, 8.2, 5.5), shade(OLIVE))  # (the commander's cupola)
gun.strut((-7.4, 6.2, 1.5), (7.4, 6.2, 1.5), 0.9, shade((0.22, 0.23, 0.19)))  # (the rangefinder's arms)
for sx in (-1, 1):
    gun.box((sx * 7.4 - 0.6, 5.6, 0.9), (sx * 7.4 + 0.6, 6.8, 2.1), shade(DARK, 0.02))
for sx in (-1.9, 1.9):
    gun.box((sx - 1.2, 2.6, -6.6), (sx + 1.2, 5.4, -5.0), shade((0.25, 0.26, 0.21)))  # (the mantlets)
    gun.cyl((sx, 4.0, -17.0), "z", 0.62, 21.0, shade((0.22, 0.23, 0.2)), segs=10, r2=0.5)
    gun.cyl((sx, 4.0, -28.0), "z", 0.85, 1.8, shade((0.16, 0.16, 0.15)), segs=10)  # (the muzzle brakes)
export("ridge_battery_gun", [gun])

# --- THE RADAR TOWER ---
conc = Part("radar_concrete", CONC, 8.0)
steel = Part("radar_steel", STEEL)
hut(conc, steel, -7.0, 7.0, -5.0, 5.0, 5.0)
lattice(steel, 5.9, 34.0, 8.0, 4.2, 7, 0.55, 0.28, lambda b: GALV)
steel.box((-5.0, 34.0, -5.0), (5.0, 34.8, 5.0), shade(GALV))
for k in range(4):  # (the platform's guard rail)
    c = [(-5, -5), (5, -5), (5, 5), (-5, 5)]
    a, b = c[k], c[(k + 1) % 4]
    steel.strut((a[0], 35.9, a[1]), (b[0], 35.9, b[1]), 0.12, shade(GALV))
    steel.strut((a[0], 34.8, a[1]), (a[0], 35.9, a[1]), 0.12, shade(GALV))
steel.cyl((0.0, 35.9, 0.0), "y", 1.3, 2.2, shade((0.36, 0.38, 0.37)), segs=10)
steel.box((3.2, 34.8, 2.4), (4.8, 36.6, 4.6), shade((0.55, 0.56, 0.5)))  # (the equipment cabin's box)
export("radar_tower", [conc, steel])

# The reflector: a parabolic cylinder 18 m across and 6 m tall, its face to -z, the truss behind, the feed horn out
# front on its boom, the pedestal's turntable under (origin the axis: RADAR_AXIS over the ground).
dish = Part("radar_dish", DISH)
NX, NY, W, HH, F = 12, 4, 18.0, 6.0, 7.0
grid = [[None] * (NY + 1) for _ in range(NX + 1)]
for i in range(NX + 1):
    x = -W / 2 + W * i / NX
    for j in range(NY + 1):
        y = 0.6 + HH * j / NY
        grid[i][j] = (x, y, x * x / (4.0 * F) - 2.2)  # (curved back toward +z at the ends)
for i in range(NX):
    for j in range(NY):
        g = shade((0.78, 0.78, 0.74), 0.05)
        dish.face([grid[i][j], grid[i + 1][j], grid[i + 1][j + 1], grid[i][j + 1]], g, (0.0, 3.0, 50.0))
for i in range(0, NX + 1, 3):  # (the ribs behind)
    p, q = grid[i][0], grid[i][NY]
    dish.strut((p[0], p[1], p[2] + 0.35), (q[0], q[1], q[2] + 0.35), 0.35, shade((0.4, 0.42, 0.42)))
dish.strut((-W / 2, 3.6, grid[0][2][2] + 0.4), (W / 2, 3.6, grid[NX][2][2] + 0.4), 0.45, shade((0.4, 0.42, 0.42)))
dish.strut((0.0, 0.6, -2.2), (0.0, 1.2, -F + 1.0), 0.3, shade((0.4, 0.42, 0.42)))
dish.box((-0.8, 0.9, -F + 0.2), (0.8, 2.3, -F + 1.6), shade((0.25, 0.26, 0.26)))
dish.cyl((0.0, 0.3, 0.0), "y", 1.6, 0.6, shade((0.3, 0.31, 0.3)), segs=10)
dish.strut((0.0, 0.6, 0.0), (0.0, 3.6, -1.6), 0.5, shade((0.4, 0.42, 0.42)))
export("radar_dish", [dish])

# --- THE COMM / RELAY TOWER ---
conc = Part("comm_concrete", CONC, 8.0)
steel = Part("comm_steel", STEEL)
hut(conc, steel, 4.6, 12.6, -4.0, 4.0, 4.2)
for sx in (-1, 1):  # (the mast's footings)
    for sz in (-1, 1):
        conc.box((sx * 3.5 - 1.2, -5.0, sz * 3.5 - 1.2), (sx * 3.5 + 1.2, 0.8, sz * 3.5 + 1.2), WHITE)
TOP = 64.0
lattice(steel, 0.0, TOP, 7.0, 1.8, 12, 0.5, 0.22, lambda b: ORANGE if (b // 2) % 2 == 1 or b >= 10 else WHITE)
# The microwave drums on their mounts (three faces, three heights), the dish-face caps dark.
for y, side in ((40.0, 0), (46.0, 1), (52.0, 2), (44.0, 3)):
    t = (y - 0.0) / TOP
    h = (7.0 + (1.8 - 7.0) * t) * 0.5
    if side == 0:
        c, ax, cap = (0.0, y, -h - 1.0), "z", (0.0, y, -h - 1.65)
    elif side == 1:
        c, ax, cap = (h + 1.0, y, 0.0), "x", (h + 1.65, y, 0.0)
    elif side == 2:
        c, ax, cap = (-h - 1.0, y, 0.0), "x", (-h - 1.65, y, 0.0)
    else:
        c, ax, cap = (0.0, y, h + 1.0), "z", (0.0, y, h + 1.65)
    steel.cyl(c, ax, 1.7, 1.3, shade((0.84, 0.84, 0.8), 0.03), segs=12)
    steel.cyl(cap, ax, 1.55, 0.1, shade((0.3, 0.3, 0.32), 0.03), segs=12)
# The crossarms near the top with their dipoles, the whip, the red obstruction lamp.
for y, L in ((57.0, 5.0), (61.0, 3.6)):
    steel.strut((-L, y, 0.0), (L, y, 0.0), 0.3, shade(WHITE))
    steel.strut((0.0, y, -L), (0.0, y, L), 0.3, shade(WHITE))
    for p in ((-L, 0.0), (L, 0.0), (0.0, -L), (0.0, L)):
        steel.strut((p[0], y - 2.0, p[1]), (p[0], y + 2.0, p[1]), 0.18, shade(GALV))
steel.strut((0.0, TOP, 0.0), (0.0, TOP + 12.0, 0.0), 0.35, shade(GALV))
steel.box((-0.6, TOP, -0.6), (0.6, TOP + 1.0, 0.6), RED_LAMP)
steel.box((-0.4, TOP + 12.0, -0.4), (0.4, TOP + 12.8, 0.4), RED_LAMP)
# The cable bridge from the hut to the mast.
steel.strut((3.2, 3.6, 0.0), (4.6, 3.6, 0.0), 0.6, shade(GALV))
export("comm_tower", [conc, steel])
