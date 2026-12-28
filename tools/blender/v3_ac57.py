"""The 57 mm pylon autocannon (the Developer 2026-10-16), modelled in Blender: the general shape of
art-inbox/ac57-pylon-autocannon-sheet-*.png (the first design: "the general shape looks right"): a
chunky perforated barrel shroud, a short bare barrel and a big box muzzle brake; a long moulded navy
receiver; a round drum magazine on one side, fed through a curved neck (built on the right, +x: the
game mirrors it for the left pylon, so each drum sits outboard); underneath, the Type 87-P's mounting
rail and centre clamp (the same pins: it seats on the same pylon slide). Mount-only: no grip.

Frame: rifle units like the 87-P (MechModel.RIFLE_MESH_SCALE 0.62 m each on the machine), Godot's axes:
the barrel along -z, +y up, +x the right (drum) side. The pins' middle at PINS (WeaponMeshes.T87P_PINS),
the muzzle at MUZZLE (printed).

Run: blender -b --python tools/blender/v3_ac57.py [-- --shots=<dir>]
Out: assets/tsf/v3/src/v3_ac57.blend, assets/tsf/v3/v3_ac57.glb (two meshes, "body" and "barrel" (the shroud,
     barrel and brake: the game slides it), UV-mapped, sharing the baked albedo), assets/tsf/v3/v3_ac57_albedo.png.
"""
import bmesh
import bpy
import math
import os
import sys
from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "tsf", "v3", "v3_ac57.glb")
def hx(h):
    return tuple(int(h[i:i + 2], 16) / 255.0 for i in (1, 3, 5))


# The colour pass (the Developer 2026-10-16, the approved GPT paint-over; shapes unchanged). sRGB.
COL = {"navy": hx("#202A45"), "recess": hx("#12192B"), "hatch": hx("#D3D2C7"), "hatchsh": hx("#A9AAA3"),
       "shroud": hx("#394149"), "barrel": hx("#2A3036"), "brake": hx("#262B30"), "drumcap": hx("#D3D2C7"),
       "hub": hx("#30373E"), "feed": hx("#2A3138"), "mount": hx("#192136"), "bolt": hx("#69727A"),
       "hole": hx("#0C101B"), "red": hx("#A63B35"), "amber": hx("#D39A28"), "black": hx("#171B1E"),
       "stencil": hx("#C8C8BD")}
PINS = Vector((0.0, -0.05, 1.98))  # (the 87-P's: the clamp's pin holes, on the rail's underside)
PIN_HALF = 0.65  # (rifle units: 0.8 m apart on the machine)
AX = 1.35  # the barrel's axis height
MUZZLE = (0.0, AX, -6.2)

bpy.ops.wm.read_factory_settings(use_empty=True)
tris_out = {}
PART = "body"  # (what add() is building: "body", or "barrel": the inner barrel and the brake, a separate
# moving part in the game: it runs out when deployed and slams back into the receiver on each round)


def add(bm, col):
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    out = tris_out.setdefault((PART, col), [])
    for f in bm.faces:
        a, b, c = (v.co for v in f.verts)
        for p in (a, c, b):  # (Godot's winding)
            out += [p.x, p.y, p.z]


def _finish(bm, col, bevel):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    if bevel > 0.0:
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=1, affect="EDGES", clamp_overlap=True)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    add(bm, col)
    bm.free()


def hull(pts, col, bevel=0.04):
    bm = bmesh.new()
    vs = [bm.verts.new(p) for p in pts]
    res = bmesh.ops.convex_hull(bm, input=vs)
    bmesh.ops.delete(bm, geom=list({e for e in res["geom_interior"] + res["geom_unused"] if isinstance(e, bmesh.types.BMVert)}), context="VERTS")
    bmesh.ops.dissolve_limit(bm, angle_limit=0.01, verts=bm.verts[:], edges=bm.edges[:])
    _finish(bm, col, bevel)


def box(x0, x1, y0, y1, z0, z1, col, bevel=0.04):
    hull([(x, y, z) for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)], col, bevel)


def slab(prof, x0, x1, col, bevel=0.05):
    """A side profile [(z, y), ...] (may be concave) extruded across x0 .. x1."""
    bm = bmesh.new()
    a = [bm.verts.new((x0, y, z)) for (z, y) in prof]
    b = [bm.verts.new((x1, y, z)) for (z, y) in prof]
    bm.faces.new(a)
    bm.faces.new(b[::-1])
    n = len(prof)
    for k in range(n):
        bm.faces.new([a[k], b[k], b[(k + 1) % n], a[(k + 1) % n]])
    _finish(bm, col, bevel)


def ring(c, r, axis, sides, rot=0.5):
    out = []
    for k in range(sides):
        t = 2.0 * math.pi * (k + rot) / sides
        a, b = r * math.cos(t), r * math.sin(t)
        out.append({"z": (c[0] + a, c[1] + b, c[2]), "x": (c[0], c[1] + a, c[2] + b)}[axis])
    return out


def tube(y, r, z0, z1, col, sides=8, bevel=0.03):
    hull(ring((0.0, y, z0), r, "z", sides) + ring((0.0, y, z1), r, "z", sides), col, bevel)


def disc_x(cx, y, z, r, col, sides=16, facing=1.0):
    """A flat disc facing +x (facing 1) or -x."""
    bm = bmesh.new()
    vs = [bm.verts.new((cx, y + r * math.sin(2 * math.pi * k / sides), z + r * math.cos(2 * math.pi * k / sides))) for k in range(sides)]
    f = bm.faces.new(vs)
    f.normal_update()
    if f.normal.x * facing < 0.0:
        f.normal_flip()
    add(bm, col)
    bm.free()


def disc_z(y, r, z, col, sides=16, facing=-1.0):
    bm = bmesh.new()
    vs = [bm.verts.new((r * math.cos(2 * math.pi * k / sides), y + r * math.sin(2 * math.pi * k / sides), z)) for k in range(sides)]
    f = bm.faces.new(vs)
    f.normal_update()
    if f.normal.z * facing < 0.0:
        f.normal_flip()
    add(bm, col)
    bm.free()


# --- The mounting rail and clamp: the Type 87-P's (it seats on the same pylon slide) -----------------
RAIL = [(-2.2, 0.65), (4.25, 0.65), (4.49, 0.42), (4.4, 0.05), (-2.0, 0.05), (-2.2, 0.25)]
slab([(z, y - 0.1) for (z, y) in RAIL], -0.31, 0.31, "mount", 0.04)
for sx in (-1.0, 1.0):
    lo, hi = sorted((sx * 0.29, sx * 0.315))
    for (a0, a1) in ((-1.4, 1.62), (2.35, 3.95)):
        box(lo, hi, 0.12, 0.42, a0, a1, "recess", 0.0)  # (the channels down its sides)
box(-0.47, 0.47, -0.05, 0.75, PINS.z - 0.22, PINS.z + 0.22, "mount", 0.03)  # (the clamp block)
for dz in (-PIN_HALF, PIN_HALF):
    box(-0.1, 0.1, -0.06, -0.02, PINS.z + dz - 0.1, PINS.z + dz + 0.1, "hole", 0.0)  # (the pin holes)

# --- The receiver: a long moulded slab; a raised step at the front over the breech, a taller rear block
# with ribs down its back, the front face stepped where the shroud leaves it ------------------------------
RX = 0.58
REC = [(-1.6, 0.55), (-1.6, 2.05), (-1.3, 2.35), (0.9, 2.35), (1.15, 2.55), (2.9, 2.55), (3.1, 2.4),
       (4.55, 2.4), (4.95, 2.15), (5.05, 1.2), (4.7, 0.55)]
slab(REC, -RX, RX, "navy", 0.07)
for sx in (-1.0, 1.0):  # (a raised side panel and seams)
    lo, hi = sorted((sx * (RX - 0.02), sx * (RX + 0.05)))
    # (round 2: this is the breech access hatch of the concept, the big rectangular plate on each side: off-white)
    slab([(-1.1, 1.0), (-1.1, 2.0), (0.6, 2.0), (0.85, 1.75), (0.85, 1.0)], lo, hi, "hatch", 0.025)
    box(lo, hi, 2.1, 2.15, 1.2, 4.4, "recess", 0.0)
    box(lo, hi, 0.85, 0.9, -1.4, 4.6, "recess", 0.0)
box(-0.32, 0.32, 2.5, 2.7, 1.4, 2.7, "hatch", 0.03)  # (the breech cover's hatch on top)
for z in (4.75, 4.9):  # (ribs down the back)
    box(-RX - 0.03, RX + 0.03, 0.9, 2.05, z - 0.04, z + 0.06, "mount", 0.02)
box(-RX - 0.025, RX + 0.025, 1.2, 2.43, 3.55, 3.66, "red", 0.0)  # (the one narrow red ID stripe, wrapped over the rear block)
# a tiny amber / black warning chevron patch on the deck by the breech hatch's latch
box(-0.18, 0.18, 2.55, 2.572, 1.17, 1.37, "amber", 0.0)
for k in range(3):
    xa = -0.17 + k * 0.12
    hull([(xa, 2.572, 1.37), (xa + 0.05, 2.572, 1.37), (xa + 0.11, 2.572, 1.17), (xa + 0.06, 2.572, 1.17),
          (xa, 2.58, 1.37), (xa + 0.05, 2.58, 1.37), (xa + 0.11, 2.58, 1.17), (xa + 0.06, 2.58, 1.17)], "black", 0.0)

PART = "body"  # (the shroud stays on the body: the Developer 2026-10-16; only the inner barrel and brake slide)
# --- The barrel: a chunky octagonal cooling shroud with two rows of round holes each side, a short
# bare barrel, then the big box muzzle brake with its side ports and the 57 mm bore --------------------
SR = 0.72  # (the shroud: round now, the Developer 2026-10-16, 16 sides)
tube(AX, SR, -4.55, -1.5, "shroud", 16, 0.0)
tube(AX, SR + 0.07, -1.75, -1.45, "shroud", 16, 0.02)  # (its collar at the receiver)
tube(AX, SR + 0.06, -4.62, -4.35, "shroud", 16, 0.02)  # (and at its front)
for k in range(6):  # (the holes: rings of them round it, each a dark disc laid on the curve)
    z = -4.1 + k * 0.46
    for j in range(8):
        t = 2.0 * math.pi * (j + (0.5 if k % 2 else 0.0)) / 8.0
        n = Vector((math.cos(t), math.sin(t), 0.0))
        if n.y < -0.6:
            continue  # (none on the underside, over the rail)
        c = Vector((0.0, AX, z)) + n * (SR * math.cos(math.pi / 16.0) + 0.012)
        u = Vector((0.0, 0.0, 1.0))
        v = n.cross(u)
        bm = bmesh.new()
        vs = [bm.verts.new(c + (u * math.cos(2 * math.pi * q / 10) + v * math.sin(2 * math.pi * q / 10)) * 0.12) for q in range(10)]
        f = bm.faces.new(vs)
        f.normal_update()
        if f.normal.dot(n) < 0.0:
            f.normal_flip()
        add(bm, "hole")
        bm.free()
PART = "barrel"
tube(AX, 0.36, -5.25, -1.6, "barrel", 16, 0.0)  # (the inner barrel: runs back inside the shroud, so it can slide out with no gap)
BZ0, BZ1 = -6.35, -5.2  # the brake
box(-0.56, 0.56, AX - 0.5, AX + 0.5, BZ0 + 0.15, BZ1, "brake", 0.07)  # (25% slimmer than first built: the Developer)
for sx in (-1.0, 1.0):  # (its side ports: two big slots each side)
    lo, hi = sorted((sx * 0.54, sx * 0.58))
    for (z0, z1) in ((-6.05, -5.8), (-5.65, -5.4)):
        box(lo, hi, AX - 0.3, AX + 0.3, z0, z1, "hole", 0.0)
box(-0.6, 0.6, AX - 0.54, AX + 0.54, BZ1 - 0.05, BZ1 + 0.1, "brake", 0.03)  # (its collar)
disc_z(AX, 0.28, BZ0 + 0.14, "hole", 16)

PART = "body"
# --- The drum: a round magazine on the right (+x), its outer cover, a charcoal hub, and the curved feed
# neck up into the receiver's side ------------------------------------------------------------------
DC = (0.0, 1.4, 2.35)  # (y, z of its centre)
DR = 1.08
dx0, dx1 = RX - 0.02, RX + 0.62
hull(ring((dx0, DC[1], DC[2]), DR, "x", 12) + ring((dx1, DC[1], DC[2]), DR, "x", 12), "navy", 0.06)
hull(ring((dx1 - 0.02, DC[1], DC[2]), DR * 0.82, "x", 12) + ring((dx1 + 0.08, DC[1], DC[2]), DR * 0.78, "x", 12), "drumcap", 0.03)
hull(ring((dx1 + 0.06, DC[1], DC[2]), 0.32, "x", 8) + ring((dx1 + 0.26, DC[1], DC[2]), 0.28, "x", 8), "hub", 0.02)  # (the hub)
for k in range(6):  # (bolts round the cover's rim, proud of it: no flat strips on its face to flicker)
    t = 2.0 * math.pi * (k + 0.5) / 6
    yb, zb = DC[1] + math.cos(t) * DR * 0.66, DC[2] + math.sin(t) * DR * 0.66
    box(dx1 + 0.06, dx1 + 0.14, yb - 0.06, yb + 0.06, zb - 0.06, zb + 0.06, "bolt", 0.015)
# The feed chute (the Developer 2026-10-16: the first one was broken-looking chunks): one smooth curved
# chute of rectangular section, arching up off the drum's top and over into the receiver's top side,
# a flange where it meets each.
# (2026-10-16, the Developer: "possibly a slight gap there": the arch stopped at 100 deg, its end hanging
# level over the receiver's top edge with daylight under it and its flange. Now a full half-round that comes
# back down into the receiver's top, buried in it, outboard of the breech hatch; its foot flange sits on
# the top deck; the drum end starts below the drum's crown, its flange buried in the drum.)
NC = (0.74, 2.5)  # (x, y): the arch's centre, over the drum's inner half and the receiver's edge
NR = 0.27
NZ = DC[2] - 0.25  # (it runs in the plane across the gun at this z)
HWZ, HT = 0.2, 0.13  # (half its width along z, half its depth)
A0, A1 = -15.0, 195.0  # deg: from down in the drum's top, up and over, down into the receiver's top
prev = None
for k in range(15):
    t = math.radians(A0 + (A1 - A0) * k / 14.0)
    cx, cy = NC[0] + NR * math.cos(t), NC[1] + NR * math.sin(t)
    nx, ny = math.cos(t), math.sin(t)  # (outward from the arch: the chute's depth)
    ring_pts = [(cx + nx * dd, cy + ny * dd, NZ + dz) for dd in (-HT, HT) for dz in (-HWZ, HWZ)]
    if prev is not None:
        hull(prev + ring_pts, "feed", 0.0)
    prev = ring_pts
cx0 = NC[0] + NR * math.cos(math.radians(A0))  # (the drum end)
box(cx0 - 0.17, cx0 + 0.17, DC[1] + DR - 0.2, DC[1] + DR + 0.06, NZ - HWZ - 0.06, NZ + HWZ + 0.06, "mount", 0.02)
cx1 = NC[0] - NR  # (the receiver end, where it goes in: a flange flat on the top deck)
box(cx1 - 0.18, min(cx1 + 0.18, RX + 0.02), 2.47, 2.62, NZ - HWZ - 0.06, NZ + HWZ + 0.06, "mount", 0.02)

# The "57" stencil, small, on the drum's round off-white cap (read from outside the right drum; the left
# pylon's gun is the mirror image). Bridged stencil digits from thin proud boxes, below the hub.
SX0 = dx1 + 0.08  # (the cap's face)
SH, SW, ST = 0.26, 0.17, 0.035  # digit height, width, stroke
SY = DC[1] - 0.52  # (the digit block's centre height)


def sbox(_zc, y0, y1, z0, z1):
    """A stencil stroke (dark navy-black on the off-white cap: off-white on off-white would not read)."""
    global PART
    PART = "stencil"  # (its own mesh: the game turns the left gun's copy round so it reads right, not mirrored)
    box(SX0 - 0.002, SX0 + 0.012, y0, y1, z0, z1, "mount", 0.0)
    PART = "body"


for dzc, glyph in ((DC[2] + 0.11, "5"), (DC[2] - 0.11, "7")):  # ("5" then "7", read from outside the right drum)
    zl, zr = dzc + SW / 2, dzc - SW / 2  # (left, right edge in z)
    top = (SY + SH / 2 - ST, SY + SH / 2)
    mid = (SY - ST / 2, SY + ST / 2)
    bot = (SY - SH / 2, SY - SH / 2 + ST)
    sbox(dzc, top[0], top[1], zr, zl)
    if glyph == "5":
        sbox(dzc, mid[0], mid[1], zr, zl)
        sbox(dzc, bot[0], bot[1], zr, zl)
        sbox(dzc, mid[0], top[0], zl - ST, zl)  # (upper left)
        sbox(dzc, bot[1], mid[0], zr, zr + ST)  # (lower right)
    else:
        sbox(dzc, bot[0] + 0.02, top[0], zr, zr + ST)  # (the stem, right side)

# --- Out: one mesh, UV-mapped, a baked albedo (the 87-P's way: colours, GPT's painted-metal tile, AO,
# worn edges, grime) ------------------------------------------------------------------------------
TEX = 1024
sc = bpy.context.scene
tris = 0
parts = []
for (part, col), t in tris_out.items():
    me = bpy.data.meshes.new("%s_%s" % (part, col))
    vs = [(t[i], -t[i + 2], t[i + 1]) for i in range(0, len(t), 3)]
    me.from_pydata(vs, [], [(i, i + 2, i + 1) for i in range(0, len(vs), 3)])
    me.validate()
    ca = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    for d in ca.data:
        d.color = COL[col] + (1.0,)
    o = bpy.data.objects.new(me.name, me)
    sc.collection.objects.link(o)
    for gname in ("barrel", "stencil"):
        vg = o.vertex_groups.new(name=gname)
        if part == gname:
            vg.add(list(range(len(vs))), 1.0, "REPLACE")
    parts.append(o)
    tris += len(vs) // 3
for o in sc.objects:
    o.select_set(o in parts)
bpy.context.view_layer.objects.active = parts[0]
bpy.ops.object.join()
gun = bpy.context.view_layer.objects.active
gun.name = gun.data.name = "rifle"
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.mesh.remove_doubles(threshold=0.0005)
bpy.ops.uv.smart_project(angle_limit=math.radians(60.0), island_margin=0.008, scale_to_bounds=False)
bpy.ops.object.mode_set(mode="OBJECT")
for poly in gun.data.polygons:
    poly.use_smooth = False
# (round 2: the "57" strokes get their own little flat-colour patch in the atlas's spare right/top margin: they
# had landed on the cap's own texels, so the cap carried a baked copy of the digits, which on the mirrored
# left gun read backwards under the real ones)
_sg = gun.vertex_groups["stencil"].index
_inst = {v.index for v in gun.data.vertices if any(g.group == _sg and g.weight > 0.5 for g in v.groups)}
_uvl = gun.data.uv_layers.active.data
for poly in gun.data.polygons:
    if all(v in _inst for v in poly.vertices):
        for k, li in enumerate(poly.loop_indices):
            _uvl[li].uv = ((0.9946, 0.9946), (0.9994, 0.9946), (0.9946, 0.9994))[k % 3]

img = bpy.data.images.new("ac57_albedo", TEX, TEX, alpha=False)
mat = bpy.data.materials.new("ac57")
mat.use_nodes = True
nt = mat.node_tree
nt.nodes.clear()
N = nt.nodes.new
L = nt.links.new


def math_(op, a, b=None, clamp=False):
    n = N("ShaderNodeMath")
    n.operation = op
    n.use_clamp = clamp
    for i, v in enumerate((a, b)):
        if v is None:
            continue
        if isinstance(v, (int, float)):
            n.inputs[i].default_value = v
        else:
            L(v, n.inputs[i])
    return n.outputs[0]


def mix(a, b, t):
    d = N("ShaderNodeVectorMath")
    d.operation = "SUBTRACT"
    for i, v in enumerate((b, a)):
        if isinstance(v, tuple):
            d.inputs[i].default_value = v
        else:
            L(v, d.inputs[i])
    s_ = N("ShaderNodeVectorMath")
    s_.operation = "SCALE"
    L(d.outputs[0], s_.inputs[0])
    if isinstance(t, (int, float)):
        s_.inputs["Scale"].default_value = t
    else:
        L(t, s_.inputs["Scale"])
    ad = N("ShaderNodeVectorMath")
    ad.operation = "ADD"
    L(s_.outputs[0], ad.inputs[0])
    if isinstance(a, tuple):
        ad.inputs[1].default_value = a
    else:
        L(a, ad.inputs[1])
    return ad.outputs[0]


vc = N("ShaderNodeVertexColor")
vc.layer_name = "Col"
col = vc.outputs["Color"]
tc = N("ShaderNodeTexCoord")
bev = N("ShaderNodeBevel")
bev.inputs["Radius"].default_value = 0.035
bev.samples = 8
geo = N("ShaderNodeNewGeometry")
dot = N("ShaderNodeVectorMath")
dot.operation = "DOT_PRODUCT"
L(bev.outputs[0], dot.inputs[0])
L(geo.outputs["Normal"], dot.inputs[1])
edge = math_("MULTIPLY", math_("SUBTRACT", 1.0, dot.outputs["Value"]), 9.0, clamp=True)
ao = N("ShaderNodeAmbientOcclusion")
ao.inputs["Distance"].default_value = 0.5
ao.samples = 16


def noise(scale, sx=1.0, sy=1.0, sz=1.0, detail=4.0):
    mp = N("ShaderNodeMapping")
    L(tc.outputs["Object"], mp.inputs["Vector"])
    mp.inputs["Scale"].default_value = (sx, sy, sz)
    nz = N("ShaderNodeTexNoise")
    L(mp.outputs[0], nz.inputs["Vector"])
    nz.inputs["Scale"].default_value = scale
    nz.inputs["Detail"].default_value = detail
    return nz.outputs["Fac"]


grime = math_("MULTIPLY", math_("SUBTRACT", noise(1.6), 0.45), 2.0, clamp=True)
grain = noise(60.0, detail=2.0)
scr = math_("MULTIPLY", math_("SUBTRACT", noise(9.0, 6.0, 0.25, 6.0, 8.0), 0.66), 9.0, clamp=True)
tile = bpy.data.images.load(os.path.join(os.path.dirname(OUT), "src", "t87_surface_tile.png"))
tile.colorspace_settings.name = "Non-Color"
mp = N("ShaderNodeMapping")
L(tc.outputs["Object"], mp.inputs["Vector"])
mp.inputs["Scale"].default_value = (0.4, 0.4, 0.4)
ti = N("ShaderNodeTexImage")
ti.image = tile
ti.projection = "BOX"
ti.projection_blend = 0.3
L(mp.outputs[0], ti.inputs["Vector"])
bw = N("ShaderNodeRGBToBW")
L(ti.outputs["Color"], bw.inputs[0])
tf = math_("MINIMUM", math_("MAXIMUM", math_("ADD", math_("MULTIPLY", math_("SUBTRACT", math_("DIVIDE", bw.outputs[0], 0.377), 1.0), 2.6), 1.0), 0.6), 1.9)
mul = N("ShaderNodeVectorMath")
mul.operation = "SCALE"
L(col, mul.inputs[0])
L(tf, mul.inputs["Scale"])
col = mul.outputs[0]
bsep = N("ShaderNodeSeparateColor")
L(vc.outputs["Color"], bsep.inputs[0])
# (the muzzle brake's own mask: its flat colour #262B30 only; round 2: steel #59636B on its edges, brake only)
bmask = math_("SUBTRACT", 1.0, math_("MULTIPLY", math_("ABSOLUTE", math_("SUBTRACT", bsep.outputs[0], COL["brake"][0])), 300.0, clamp=True))
col = mix(col, (0.35, 0.39, 0.42), math_("MULTIPLY", edge, 0.5))
col = mix(col, hx("#59636B"), math_("MULTIPLY", math_("MULTIPLY", edge, bmask), 3.5, clamp=True))
col = mix(col, (0.5, 0.52, 0.58), math_("MULTIPLY", scr, 0.35))
col = mix(col, (0.0, 0.0, 0.0), math_("MULTIPLY", math_("SUBTRACT", grain, 0.5), 0.18))
col = mix(col, (0.09, 0.08, 0.07), math_("MULTIPLY", grime, 0.28))
col = mix((0.02, 0.02, 0.025), col, math_("ADD", math_("MULTIPLY", math_("POWER", ao.outputs["AO"], 1.6), 0.75), 0.25))
spc = N("ShaderNodeSeparateColor")
L(col, spc.inputs[0])
cmb = N("ShaderNodeCombineColor")
for i in range(3):
    L(math_("POWER", spc.outputs[i], 2.2), cmb.inputs[i])  # (sRGB-authored colours to linear for the bake)
em = N("ShaderNodeEmission")
L(cmb.outputs[0], em.inputs["Color"])
out = N("ShaderNodeOutputMaterial")
L(em.outputs[0], out.inputs["Surface"])
it = N("ShaderNodeTexImage")
it.image = img
nt.nodes.active = it
gun.data.materials.clear()
gun.data.materials.append(mat)
sc.render.engine = "CYCLES"
sc.cycles.samples = 24
sc.cycles.device = "CPU"
# (round 2: the "57" strokes bake on their own, after the rest: their ambient occlusion otherwise shadows the
# cap at the right gun's stroke positions, and on the left gun's mirrored copy that reads as a ghost)
bpy.ops.object.select_all(action="DESELECT")
gun.select_set(True)
bpy.context.view_layer.objects.active = gun
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="DESELECT")
gun.vertex_groups.active_index = gun.vertex_groups["stencil"].index
bpy.ops.object.vertex_group_select()
bpy.ops.mesh.separate(type="SELECTED")
bpy.ops.object.mode_set(mode="OBJECT")
stk = [o for o in sc.objects if o.type == "MESH" and o != gun][0]
bpy.ops.object.select_all(action="DESELECT")
gun.select_set(True)
bpy.context.view_layer.objects.active = gun
stk.hide_render = True  # (out of the scene for the rest's ambient occlusion)
bpy.ops.object.bake(type="EMIT", margin=6, use_clear=True)
stk.hide_render = False
bpy.ops.object.select_all(action="DESELECT")
stk.select_set(True)
bpy.context.view_layer.objects.active = stk
bpy.ops.object.bake(type="EMIT", margin=3, use_clear=False)
bpy.ops.object.select_all(action="DESELECT")
stk.select_set(True)
gun.select_set(True)
bpy.context.view_layer.objects.active = gun
bpy.ops.object.join()
PNG = OUT.replace(".glb", "_albedo.png")
img.filepath_raw = PNG
img.file_format = "PNG"
img.save()
nt.nodes.clear()
bsdf = N("ShaderNodeBsdfPrincipled")
bsdf.inputs["Metallic"].default_value = 0.35
bsdf.inputs["Roughness"].default_value = 0.62
it = N("ShaderNodeTexImage")
it.image = img
L(it.outputs["Color"], bsdf.inputs["Base Color"])
out = N("ShaderNodeOutputMaterial")
L(bsdf.outputs[0], out.inputs["Surface"])
gun.data.color_attributes.remove(gun.data.color_attributes["Col"])
# The barrel group into its own object (the game moves it: run out, recoil).
bpy.ops.object.select_all(action="DESELECT")
gun.select_set(True)
bpy.context.view_layer.objects.active = gun
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="DESELECT")
gun.vertex_groups.active_index = gun.vertex_groups["barrel"].index
bpy.ops.object.vertex_group_select()
bpy.ops.mesh.separate(type="SELECTED")
bpy.ops.object.mode_set(mode="OBJECT")
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="DESELECT")
gun.vertex_groups.active_index = gun.vertex_groups["stencil"].index
bpy.ops.object.vertex_group_select()
bpy.ops.mesh.separate(type="SELECTED")
bpy.ops.object.mode_set(mode="OBJECT")
for o in sc.objects:
    if o.type == "MESH" and o != gun:
        o.name = o.data.name = "stencil" if len(o.data.vertices) and o.vertex_groups["stencil"].index is not None and any(g.group == o.vertex_groups["stencil"].index and g.weight > 0.5 for g in o.data.vertices[0].groups) else "barrel"
gun.name = gun.data.name = "body"
SRC = os.path.join(os.path.dirname(OUT), "src")
os.makedirs(SRC, exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(SRC, "v3_ac57.blend"))
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_apply=True, export_normals=True, export_materials="EXPORT")
print("V3 AC57: %s (%d triangles), muzzle %s, pins %s +- %.2f" % (OUT, tris, MUZZLE, tuple(PINS), PIN_HALF))

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
shots = next((a.split("=", 1)[1] for a in argv if a.startswith("--shots=")), "")
if shots:
    sc.render.engine = "BLENDER_EEVEE" if "BLENDER_EEVEE" in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items] else "BLENDER_EEVEE_NEXT"
    world = bpy.data.worlds.new("sky")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.45, 0.46, 0.5, 1.0)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.9
    sc.world = world
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3.5
    sun.rotation_euler = (math.radians(50), math.radians(-25), math.radians(-35))
    sc.collection.objects.link(sun)
    sc.view_settings.view_transform = "Standard"
    sc.render.resolution_x, sc.render.resolution_y = 1000, 600
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.type = "ORTHO"
    os.makedirs(shots, exist_ok=True)
    target = Vector((0.0, 0.0, 1.3))  # (Blender: the gun's middle; Godot -z is Blender +y)
    for view, loc, ortho in (("left", (-20.0, 0.0, 1.3), 13.5), ("right", (20.0, 0.0, 1.3), 13.5),
                             ("ref34", (-13.0, 12.0, 8.0), 13.5), ("right34", (13.0, 12.0, 8.0), 13.5),
                             ("top", (0.0, 0.0, 20.0), 13.5)):
        cam.location = loc
        cam.data.ortho_scale = ortho
        cam.rotation_euler = (target - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = os.path.join(shots, "ac57_%s.png" % view)
        bpy.ops.render.render(write_still=True)
    print("V3 AC57 SHOTS: %s" % shots)
