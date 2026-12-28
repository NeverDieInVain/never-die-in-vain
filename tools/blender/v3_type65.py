"""The Type-65 CQB knife (the Developer 2026-10-16, their reference art-inbox/Knife/Type-65 PB Knife.png): a
straight, full-tang TSF knife, copied off the reference (its shapes traced from its pixels by
tools/blender/trace_type65.py into data/type65_trace.json; checked against it with GPT):
  - the BLADE: the traced silhouette; a clipped point with its swedge, the grind line from the clip's
    shoulder back along the edge to a small step before the grip, the edge bevel below it thinning to
    EDGE_T; seven hooked saw teeth in the spine (authored: the image is too blurred there);
  - FULL TANG: the steel runs on through the handle to the slanted butt, showing between the grip blocks
    as the Z bands;
  - the GRIP: the traced dark blocks on both faces (three upper, two lower with their ridge, the butt's
    cap), bevelled, with their drawn recesses.

Size: KNIFE_LEN m overall (3.4: it stows inside the V3's forearm; the blade ~1.9 m, the handle ~1.3 m).

Frame: metres, Godot's axes, as the Type-79's: the grip's axis along y (the butt down, -y), the handle's
middle at the origin, the blade up +y, its flat across x, the spine +z and the edge facing -z.

Run: blender -b --python tools/blender/v3_type65.py [-- --shots=<dir>]
Out: assets/tsf/v3/v3_type65.glb (one mesh "knife", UV-mapped, its material the baked albedo: tools/blender/steel_bake.py),
     assets/tsf/v3/v3_type65_albedo.png (the bake, 512 px)..
"""
import bmesh
import json
import bpy
import math
import os
import sys
from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "tsf", "v3", "v3_type65.glb")
# The reference's shapes, traced off its pixels (tools/blender/trace_type65.py: the Developer 2026-10-16,
# match it exactly): the silhouette, the grip blocks and the butt's cap, in the reference's own px.
TRACE = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "data", "type65_trace.json")))
KNIFE_LEN = 3.4  # m overall: stowed inside the V3's forearm (4.1 m elbow to grip), the handle by the wrist
TIP_X, BUTT_X = TRACE["tip_x"], TRACE["butt_x"]
SCALE = KNIFE_LEN / (BUTT_X - TIP_X)
GRIP_MID_X = (TRACE["handle_x"] + BUTT_X) / 2.0  # the handle's middle (px): the origin
MID_Y = 87.0  # (px) the knife's centre line, roughly
K = KNIFE_LEN / 5.0  # (the thicknesses were set at 5 m)
T = 0.09 * K  # m: the blade / tang's thickness at the spine
EDGE_T = 0.012 * K  # ...at the cutting edge
COL = {"steel": (0.42, 0.42, 0.42), "edge": (0.62, 0.62, 0.6), "grip": (0.16, 0.17, 0.2), "mark": (0.05, 0.05, 0.06)}

bpy.ops.wm.read_factory_settings(use_empty=True)
tris_out = {}


def P(px, py):
    """A reference point (px) -> the knife's (y, z) in metres (y along the grip toward the tip, z up the spine)."""
    return ((GRIP_MID_X - px) * SCALE, (MID_Y - py) * SCALE)


def add(bm, col):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    out = tris_out.setdefault(col, [])
    for f in bm.faces:
        out += [v.co.copy() for v in f.verts]
    bm.free()


def slab(pts_px, x0, x1, col):
    """A flat prism: the outline (px) in the y/z plane, from x0 to x1 (m)."""
    bm = bmesh.new()
    yz = [P(*p) for p in pts_px]
    a = [bm.verts.new((x0, y, z)) for (y, z) in yz]
    b = [bm.verts.new((x1, y, z)) for (y, z) in yz]
    n = len(yz)
    bm.faces.new(a[::-1])
    bm.faces.new(b)
    for k in range(n):
        bm.faces.new([a[k], a[(k + 1) % n], b[(k + 1) % n], b[k]])
    add(bm, col)


def resample(pl, n):
    """A polyline (px) -> n points evenly along it."""
    seg = [Vector(p) for p in pl]
    lens = [(seg[i + 1] - seg[i]).length for i in range(len(seg) - 1)]
    tot = sum(lens)
    out = []
    for k in range(n):
        d = tot * k / (n - 1)
        for i, L in enumerate(lens):
            if d <= L or i == len(lens) - 1:
                out.append(seg[i].lerp(seg[i + 1], min(d / L, 1.0) if L > 0 else 0.0))
                break
            d -= L
    return [(v.x, v.y) for v in out]


# --- The blade and the tang: one steel piece ---------------------------------------------------------
# The drawn bevel lines (read off the reference, px): the swedge from the tip back to the clip's shoulder,
# then up onto the spine; the grind line from that shoulder down and back along the edge to a chevron
# short of the handle. Above them the steel's flat (full thickness), below / above them the bevels.
TIP = (TIP_X, 82.9)
SHOULDER = (91.0, 75.0)
CLIP_TOP = (107.0, 66.0)
GRIND = [SHOULDER, (140.0, 99.0), (377.0, 100.0), (400.0, 104.0)]  # (ending in the small step before the grip)
STEP_X = GRIND[-1][0]  # (the traced edge then steps down just after, at the ricasso)
TOP = [tuple(p) for p in TRACE["top"]]
# The saw teeth, authored (the Developer 2026-10-16: it's a bad image, do the jagged bits as best you can):
# seven narrow hooked notches between SAW_X0 and SAW_X1, each a steep drop on the tip's side, a raked
# rise back to the spine and a short flat (the trace only caught the image's blur of them).
SAW_X0, SAW_X1, SAW_TOP, SAW_DEEP = 179.0, 288.0, 60.0, 67.5
saw = []
tw = (SAW_X1 - SAW_X0) / 7.0
for k in range(7):
    x = SAW_X0 + k * tw
    saw += [(x, SAW_TOP), (x + 1.2, SAW_DEEP), (x + 3.0, SAW_DEEP), (x + tw - 3.0, SAW_TOP)]
TOP = [p for p in TOP if p[0] < SAW_X0] + saw + [(SAW_X1, SAW_TOP)] + [p for p in TOP if p[0] > SAW_X1 + 2.0]
BOTTOM = [tuple(p) for p in TRACE["bottom"]]


def along(line, x0, x1):
    """The part of a traced edge (tip to butt) between x0 and x1, ends cut exactly."""
    def at(x):
        for p, q in zip(line, line[1:]):
            if p[0] <= x <= q[0] and q[0] > p[0]:
                return (x, p[1] + (q[1] - p[1]) * (x - p[0]) / (q[0] - p[0]))
        return line[0] if x <= line[0][0] else line[-1]
    return [at(x0)] + [p for p in line if x0 < p[0] < x1] + [at(x1)]


spine = along(TOP, CLIP_TOP[0], BUTT_X)
underside = [GRIND[-1]] + along(BOTTOM, STEP_X, BUTT_X)
steel = spine + list(reversed(underside))[:-1] + list(reversed(GRIND))
slab(steel, -T / 2.0, T / 2.0, "steel")


def bevel(inner, outer, t_in, n=28):
    """A ground bevel: from the inner line (thickness t_in(i) of n) to the edge (outer) at EDGE_T."""
    g = resample(inner, n)
    e = resample(outer, n)
    bm = bmesh.new()
    rows = []
    for i, (gp, ep) in enumerate(zip(g, e)):
        gy, gz = P(*gp)
        ey, ez = P(*ep)
        ti = t_in(i / (n - 1.0))
        rows.append([bm.verts.new((ti / 2.0, gy, gz)), bm.verts.new((EDGE_T / 2.0, ey, ez)),
                     bm.verts.new((-EDGE_T / 2.0, ey, ez)), bm.verts.new((-ti / 2.0, gy, gz))])
    for r0, r1 in zip(rows, rows[1:]):
        for k in range(3):
            bm.faces.new([r0[k], r1[k], r1[k + 1], r0[k + 1]])
    bm.faces.new(rows[0])
    bm.faces.new(rows[-1][::-1])
    add(bm, "edge")


# (the tip: the bevel lines meet the edges there, the steel thinning to the point)
edge_line = along(BOTTOM, TIP_X, GRIND[-1][0])
bevel([TIP] + GRIND, [TIP] + edge_line[1:], lambda u: EDGE_T + (T - EDGE_T) * min(1.0, u * 6.0), 40)
bevel([TIP, SHOULDER, CLIP_TOP], along(TOP, TIP_X, CLIP_TOP[0]), lambda u: EDGE_T + (T - EDGE_T) * min(1.0, u * 1.6), 14)

# --- The grip, as the reference (the Developer 2026-10-16: copy it exactly): the traced dark blocks set onto
# the tang on both faces (three along the top, two along the bottom, the butt's cap), their edges bevelled,
# the tang's steel showing between them as the Z bands; a small dark mark set in each -----------------------
GRIP_T = 0.1 * K  # each block's height off the tang


def block(pts_px, sgn):
    """A grip block on face sgn: its outline raised GRIP_T off the tang, the outer face's edges bevelled."""
    bm = bmesh.new()
    yz = [P(float(a), float(b)) for (a, b) in pts_px]
    x0 = sgn * T / 2.0
    x1 = sgn * (T / 2.0 + GRIP_T)
    a = [bm.verts.new((x0, y, z)) for (y, z) in yz]
    b = [bm.verts.new((x1, y, z)) for (y, z) in yz]
    n = len(yz)
    bm.faces.new(a[::-1])
    outer = bm.faces.new(b)
    for k in range(n):
        bm.faces.new([a[k], a[(k + 1) % n], b[(k + 1) % n], b[k]])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bmesh.ops.bevel(bm, geom=list(outer.edges), offset=GRIP_T * 0.35, offset_type="OFFSET", segments=1,
                    profile=0.5, affect="EDGES", clamp_overlap=True)
    add(bm, "grip")


def mark(px, py, sgn, w_px=7.0, h_px=2.0, deg=35.0, col="mark"):
    """A dark mark set in a block's face (a slanted bar, as drawn; px: its length / height)."""
    y, z = P(px, py)
    w, h = w_px * SCALE / 2.0, h_px * SCALE / 2.0
    x = sgn * (T / 2.0 + GRIP_T + 0.004)
    c, s_ = math.cos(math.radians(deg)), math.sin(math.radians(deg))
    bm = bmesh.new()
    vs = [bm.verts.new((x, y + dy * c - dz * s_, z + dy * s_ + dz * c)) for (dy, dz) in ((-w, -h), (w, -h), (w, h), (-w, h))]
    bm.faces.new(vs if sgn > 0 else vs[::-1])
    add(bm, col)


# (read off the reference, px: a hooked (L) recess in each upper block, a slash in each lower one, and
# the lower blocks' ridge across them: a dark groove over a lit edge)
MARKS = []
for (mx, my) in ((414.0, 72.0), (503.0, 71.0), (598.0, 66.0)):
    MARKS += [(mx, my, 9.0, 2.0, 35.0, "mark"), (mx + 4.5, my + 3.4, 5.0, 2.0, 0.0, "mark")]
MARKS += [(456.0, 76.0, 8.0, 2.0, 30.0, "mark"), (548.0, 76.0, 8.0, 2.0, 30.0, "mark"),
          (465.0, 100.6, 52.0, 1.6, 0.0, "mark"), (465.0, 102.2, 52.0, 1.2, 0.0, "edge"),
          (557.0, 100.6, 52.0, 1.6, 0.0, "mark"), (557.0, 102.2, 52.0, 1.2, 0.0, "edge")]
# The traced blocks, the lower two and the butt's cap tidied (the trace's lower contours ran into the
# grooves' little end tabs and the Z bands' shading): read off the reference at 5x, px.
# (the three upper blocks as traced, their lower edge lifted off the shadow drawn under them)
BLOCKS = [[(x, 54.0 + (y - 54.0) * 0.9) for (x, y) in b] for b in TRACE["blocks"] if max(p[1] for p in b) < 90.0]
BLOCKS += [[(441, 64), (458, 64), (493, 93), (493, 117), (436, 118), (441, 104)],
           [(534, 64), (552, 64), (584, 92), (584, 117), (527, 119), (533, 104)],
           [(630, 54), (642, 56), (638, 82), (630, 105), (622, 119), (618, 121), (614, 115), (621, 104), (626, 89), (633, 66)]]
for sgn in (1.0, -1.0):
    for poly in BLOCKS:
        block(poly, sgn)
    for (mx, my, mw, mh, md, mc) in MARKS:
        mark(mx, my, sgn, mw, mh, md, mc)


# --- Out (Godot (x, y, z) -> Blender (x, -z, y)): one mesh, UV-unwrapped, the steel bake ----------------
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import steel_bake  # noqa: E402

sc = bpy.context.scene
tris = 0
parts = []
for col, t in tris_out.items():
    me = bpy.data.meshes.new("knife_%s" % col)
    vs = [(p.x, -p.z, p.y) for p in t]
    me.from_pydata(vs, [], [(i, i + 1, i + 2) for i in range(0, len(vs), 3)])
    me.validate()
    ca = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    for d in ca.data:
        d.color = COL[col] + (1.0,)
    o = bpy.data.objects.new(me.name, me)
    sc.collection.objects.link(o)
    parts.append(o)
    tris += len(vs) // 3
for o in sc.objects:
    o.select_set(o in parts)
bpy.context.view_layer.objects.active = parts[0]
bpy.ops.object.join()
knife = bpy.context.view_layer.objects.active
knife.name = knife.data.name = "knife"
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.mesh.remove_doubles(threshold=0.0005)
bpy.ops.uv.smart_project(angle_limit=math.radians(60.0), island_margin=0.008, scale_to_bounds=False)
bpy.ops.object.mode_set(mode="OBJECT")
for poly in knife.data.polygons:
    poly.use_smooth = False
sc.render.engine = "CYCLES"
sc.cycles.samples = 24
sc.cycles.device = "CPU"
PNG = os.path.join(os.path.dirname(OUT), "v3_type65_albedo.png")
steel_bake.bake(knife, PNG, os.path.join(os.path.dirname(OUT), "src", "t79_steel_tile.png"), tex=512, tile_m=1.2,
                edge_r=0.012, ao_d=0.15)
SRC = os.path.join(os.path.dirname(OUT), "src")
os.makedirs(SRC, exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(SRC, "v3_type65.blend"))
os.makedirs(os.path.dirname(OUT), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_apply=True, export_normals=True, export_materials="EXPORT")
print("TYPE-65 KNIFE: %s (%d triangles, %.2f m)" % (OUT, tris, KNIFE_LEN))

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
shots = next((a.split("=", 1)[1] for a in argv if a.startswith("--shots=")), "")
if shots:
    sh = sc.display.shading
    sc.render.engine = "BLENDER_WORKBENCH"
    sh.light = "STUDIO"
    sh.color_type = "TEXTURE"
    sh.show_cavity = True
    sh.show_object_outline = True
    sh.background_type = "VIEWPORT"
    sh.background_color = (0.55, 0.55, 0.55)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.type = "ORTHO"
    os.makedirs(shots, exist_ok=True)
    mid = Vector((0.0, 0.0, (P(TIP_X, 0)[0] + P(BUTT_X, 0)[0]) / 2.0))  # (Blender: the knife along z)
    L = KNIFE_LEN
    for view, loc, res, osc, up in (("side", (8.0, 0.0, mid.z), (1400, 330), L * 1.12, "Z"),
                                    ("spine", (0.0, 0.0, 0.0), (1400, 330), L * 1.12, "Z"),
                                    ("q34", (L, -L * 0.8, mid.z + L * 0.5), (1000, 700), L * 1.2, "Z"),
                                    ("butt", (0.0, 0.0, -9.0), (500, 500), L * 0.24, "Y")):
        sc.render.resolution_x, sc.render.resolution_y = res
        cam.data.ortho_scale = osc
        if view == "spine":
            cam.location = (0.0, -8.0, mid.z)  # (Blender -y: Godot +z, the spine's side)
        else:
            cam.location = loc
        tgt = mid if view != "butt" else Vector((0.0, 0.0, mid.z - 4.0))
        cam.rotation_euler = (tgt - cam.location).to_track_quat("-Z", up if view != "side" and view != "spine" else "X").to_euler()
        if view in ("side", "spine"):
            # (the knife lying along the frame: tip left)
            cam.rotation_euler = (tgt - cam.location).to_track_quat("-Z", "Y").to_euler()
            cam.rotation_euler.rotate_axis("Z", math.radians(90.0))
        sc.render.filepath = os.path.join(shots, "k65_%s.png" % view)
        bpy.ops.render.render(write_still=True)
