"""Froge "Ace" Ribbit's 3D head (the frog meme head; Pepe benched 2026-10-20) for PilotFigure.

blender -b --python tools/blender/ace_head.py -- [renders_prefix]

Strike of docs/art/frog_squad_ref.webp (the authority): an angular frog head tapering to the muzzle, the
eye bulges on top under heavy lids, green-gold eyes looking ahead, small nostrils, a thin dark mouth line
(no lips) with the pale yellow-green throat and lower jaw under it. Built from primitives, voxel-remeshed
into one shell, smoothed and decimated, then split by colour region. Saved as assets/pilots/src/ace_head.blend
and assets/pilots/ace_head.glb: one mesh object per colour region (skin, throat, lid, white, iris, pupil,
mouth, nostril; the far LOD's as <region>_far), no materials: scripts/pilot_figure.gd paints each region.
Space: PilotFigure's head space (metres, the neck's base at y 0, the face toward -Z; in Blender that is
Godot (x, y, z) = Blender (x, -z... ) i.e. Blender (gx, -gz, gy): the face toward Blender +Y, up +Z).
With a renders prefix also writes front / 3-4 / side / back renders (<prefix>_0..3.png).
"""
import bpy, bmesh, sys, os, math
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = os.path.join(ROOT, "assets/pilots/ace_head.glb")
BLEND = os.path.join(ROOT, "assets/pilots/src/ace_head.blend")  # (src/ has a .gdignore: Godot must not import .blend)

MOUTH_Y = 0.112     # the mouth line's height at the front (Godot y)
EYE_Y = 0.2
EYE_X = 0.056
LID_R = (0.0345, 0.0288, 0.0288)  # the lid shell: the white (0.03, 0.025, 0.025) x 1.15, clear of the iris and pupil
NEAR_TRIS = 760     # the shell (the eyes etc. on top)
FAR_TRIS = 240

# preview colours (the game's own: PilotFigure._ace_head)
COL = {"skin": (0.373, 0.588, 0.243), "throat": (0.784, 0.812, 0.494), "lid": (0.33, 0.52, 0.215),
       "white": (0.933, 0.94, 0.91), "iris": (0.5, 0.55, 0.2), "pupil": (0.06, 0.06, 0.06),
       "mouth": (0.12, 0.13, 0.08), "nostril": (0.16, 0.24, 0.1)}


def B(x, y, z):
    """Godot head space -> Blender."""
    return Vector((x, -z, y))


def sphere(name, c, r, segs=24, rings=16):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=1.0)
    bmesh.ops.transform(bm, matrix=Matrix.Diagonal((r[0], r[2], r[1], 1.0)), verts=bm.verts)  # (Godot rx, ry, rz -> Blender x, z, y)
    bmesh.ops.translate(bm, vec=B(*c), verts=bm.verts)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def neck():
    """A cone from inside the jaw down into the collar: the throat slopes straight down, no bulge under the chin."""
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=24, radius1=0.05, radius2=0.085, depth=0.1)  # (bottom r1 at -depth/2)
    bmesh.ops.scale(bm, vec=(1.0, 0.92, 1.0), verts=bm.verts)
    bmesh.ops.translate(bm, vec=B(0.0, 0.045, 0.0), verts=bm.verts)
    me = bpy.data.meshes.new("neck")
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("neck", me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def apply_all(ob):
    bpy.context.view_layer.objects.active = ob
    for o in bpy.context.scene.objects:
        o.select_set(o == ob)
    for m in list(ob.modifiers):
        bpy.ops.object.modifier_apply(modifier=m.name)


def join(obs, name):
    for o in bpy.context.scene.objects:
        o.select_set(o in obs)
    bpy.context.view_layer.objects.active = obs[0]
    bpy.ops.object.join()
    obs[0].name = name
    obs[0].data.name = name
    return obs[0]


def shell():
    parts = [
        sphere("cranium", (0.0, 0.158, 0.012), (0.118, 0.07, 0.104)),
        sphere("muzzle", (0.0, 0.128, -0.04), (0.098, 0.05, 0.08)),      # the wedge toward the snout
        sphere("jaw", (0.0, 0.1, -0.012), (0.112, 0.052, 0.1)),          # the broad lower jaw
        sphere("nape", (0.0, 0.122, 0.018), (0.112, 0.062, 0.096)),     # fills the crease between skull and jaw (one smooth head)
        neck(),                                                          # a tapered neck into the collar (no second chin)
    ]
    for sx in (-1.0, 1.0):
        parts.append(sphere("bulge", (sx * EYE_X, EYE_Y, -0.052), (0.046, 0.04, 0.044)))
    ob = join(parts, "skin")
    m = ob.modifiers.new("remesh", "REMESH")
    m.mode = "VOXEL"
    m.voxel_size = 0.004
    s = ob.modifiers.new("smooth", "SMOOTH")
    s.factor = 0.6
    s.iterations = 14
    apply_all(ob)
    # flatten the brow a touch between the bulges and square the snout's tip (angular, not a ball)
    for v in ob.data.vertices:
        gx, gy, gz = v.co.x, v.co.z, -v.co.y
        if gz < -0.07:  # the snout: pull its front flatter
            v.co.y = -(-0.07 + (gz + 0.07) * 0.72)
    return ob


def decimated(src, name, tris):
    ob = src.copy()
    ob.data = src.data.copy()
    ob.name = name
    bpy.context.scene.collection.objects.link(ob)
    n = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    d = ob.modifiers.new("dec", "DECIMATE")
    d.ratio = min(1.0, tris / max(n, 1))
    tri = ob.modifiers.new("tri", "TRIANGULATE")
    apply_all(ob)
    return ob


def mouth_y(gx):
    """The mouth line's height (Godot y) across the face: wide, its corners a little up (Ace's dry half-smile)."""
    return MOUTH_Y + 0.014 * (gx / 0.1) ** 2


def cut_implicit(bm, fn):
    """Cuts the mesh along fn(co) = 0 (edges split where fn changes sign, the faces joined across), so a
    colour boundary follows the curve instead of the faces' jagged edge."""
    vals = {v: fn(v.co) for v in bm.verts}
    new = set()
    for e in list(bm.edges):
        a, b = e.verts
        fa, fb = vals[a], vals[b]
        if (fa < 0.0) != (fb < 0.0) and abs(fa - fb) > 1e-9:
            ne, nv = bmesh.utils.edge_split(e, a, fa / (fa - fb))
            vals[nv] = 0.0
            new.add(nv)
    for f in list(bm.faces):
        vs = [v for v in f.verts if v in new]
        if len(vs) == 2:
            bmesh.ops.connect_verts(bm, verts=vs)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])


def split_throat(ob, suffix):
    """The pale throat and lower jaw: the front under the mouth line -> its own object, cut on the curve."""
    f_mouth = lambda co: co.z - mouth_y(co.x)        # (Blender z = Godot y)
    f_front = lambda co: -co.y - (-0.045 + 1.4 * (mouth_y(co.x) - co.z))  # (the front; sweeping back under the jaw)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    cut_implicit(bm, f_mouth)
    cut_implicit(bm, f_front)
    sel = [f for f in bm.faces if f_mouth(f.calc_center_median()) < 0.0 and f_front(f.calc_center_median()) < 0.0]
    th = bmesh.new()
    vmap = {}
    for f in sel:
        vs = []
        for v in f.verts:
            if v not in vmap:
                vmap[v] = th.verts.new(v.co)
            vs.append(vmap[v])
        th.faces.new(vs)
    bmesh.ops.delete(bm, geom=sel, context="FACES_ONLY")
    bm.to_mesh(ob.data)
    bm.free()
    me = bpy.data.meshes.new("throat" + suffix)
    th.to_mesh(me)
    th.free()
    o = bpy.data.objects.new("throat" + suffix, me)
    bpy.context.scene.collection.objects.link(o)
    return o


def surface_hit(bvh, x, y, z_from=-0.3):
    """The shell's front surface at Godot (x, y), found from the front."""
    hit = bvh.ray_cast(B(x, y, z_from), Vector((0, -1, 0)))  # (toward the face from in front)
    return hit[0]


def tube_along(name, pts, r, segs=6):
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = r
    cu.bevel_resolution = 0
    cu.resolution_u = 2
    sp = cu.splines.new("POLY")
    sp.points.add(len(pts) - 1)
    for i, p in enumerate(pts):
        sp.points[i].co = (p.x, p.y, p.z, 1.0)
    ob = bpy.data.objects.new(name, cu)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    for o in bpy.context.scene.objects:
        o.select_set(o == ob)
    bpy.ops.object.convert(target="MESH")
    return bpy.context.view_layer.objects.active


def eyes(far):
    sfx = "_far" if far else ""
    sg, rg = (8, 5) if far else (10, 6)
    whites, irises, pupils, lids, lines = [], [], [], [], []
    for sx in (-1.0, 1.0):
        c = (sx * EYE_X, EYE_Y, -0.074)
        whites.append(sphere("white", c, (0.03, 0.025, 0.025), sg, rg))
        irises.append(sphere("iris", (sx * EYE_X, EYE_Y - 0.006, -0.0953), (0.014, 0.013, 0.004), sg, rg))  # (front 1 mm off the white)
        if not far:
            pupils.append(sphere("pupil", (sx * EYE_X, EYE_Y - 0.007, -0.0975), (0.007, 0.007, 0.0025), 6, 4))
        # the heavy lid: a skin shell over the eye, cut along a plane tilted down to the outer corner
        lid = sphere("lid", c, LID_R, sg, rg)
        bm = bmesh.new()
        bm.from_mesh(lid.data)
        cut = []
        for v in bm.verts:
            gx, gy, gz = v.co.x, v.co.z, -v.co.y
            lx = (gx - c[0]) * sx  # + toward the outer corner
            if gy < EYE_Y - 0.15 * lx:  # (heavy: the lid comes down past the pupil's top)
                cut.append(v)
        bmesh.ops.delete(bm, geom=cut, context="VERTS")
        # the lid's dark edge line, round its cut
        if not far:  # the lid's dark edge line along its cut (the ellipsoid meets the cut plane, the front half)
            lr = LID_R
            mw = []
            for i in range(13):
                gx = c[0] + lr[0] * 0.98 * (-1.0 + 2.0 * i / 12)
                gy = EYE_Y - 0.15 * (gx - c[0]) * sx
                q = 1.0 - ((gx - c[0]) / lr[0]) ** 2 - ((gy - c[1]) / lr[1]) ** 2
                if q > 0.0:
                    mw.append(B(gx, gy, c[2] - lr[2] * math.sqrt(q) * 1.03))
            if len(mw) > 2:
                lines.append(tube_along("lidline", mw, 0.0016))
        bm.to_mesh(lid.data)
        bm.free()
        lids.append(lid)
    out = [join(whites, "white" + sfx), join(irises, "iris" + sfx), join(lids, "lid" + sfx)]
    if pupils:
        out.append(join(pupils, "pupil" + sfx))
    if lines:
        out.append(join(lines, "lidline"))
    return out


def mouth_and_nostrils(src, far):
    sfx = "_far" if far else ""
    bvh = BVHTree.FromObject(src, bpy.context.evaluated_depsgraph_get())
    pts = []
    n = 8 if far else 14
    for i in range(n + 1):
        gx = -0.1 + 0.2 * i / n
        gy = mouth_y(gx)
        # cast toward the head's axis from in front and to the side, so the corners wrap round
        org = B(gx * 2.6, gy, -0.3)
        aim = B(gx * 0.2, gy, 0.0)
        hit = bvh.ray_cast(org, (aim - org).normalized())
        if hit[0] is not None:
            pts.append(hit[0] + hit[1] * 0.0006)
    out = [tube_along("mouth" + sfx, pts, 0.0026 if not far else 0.0035)]
    if not far:
        ns = []
        for sx in (-1.0, 1.0):
            h = surface_hit(bvh, sx * 0.017, 0.168)
            if h is not None:
                g = (h.x, h.z, -h.y)
                ns.append(sphere("nostril", (g[0], g[1], g[2] + 0.002), (0.005, 0.0035, 0.004), 6, 4))
        out.append(join(ns, "nostril"))
    return out


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    base = shell()
    near = decimated(base, "skin_n", NEAR_TRIS)
    far = decimated(base, "skin_f", FAR_TRIS)
    bpy.data.objects.remove(base)
    near.name = "skin"
    far.name = "skin_far"
    m_n = mouth_and_nostrils(near, False)  # (on the whole shell, before the throat comes off it)
    mouth_and_nostrils(far, True)
    split_throat(near, "")
    split_throat(far, "_far")
    lid_n = eyes(False)
    eyes(True)
    ll = [o for o in lid_n if o.name == "lidline"]
    if ll:
        join([m_n[0]] + ll, "mouth")  # (the lid lines are the mouth's dark line colour)
    obs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    for o in obs:
        for p in o.data.polygons:
            p.use_smooth = True
    tris = {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in obs}
    print("TRIS near", sum(v for k, v in tris.items() if not k.endswith("_far")), "far", sum(v for k, v in tris.items() if k.endswith("_far")), tris)
    bpy.ops.wm.save_as_mainfile(filepath=BLEND)
    for o in bpy.context.scene.objects:
        o.select_set(o.type == "MESH")
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_materials="NONE",
                              export_yup=True, export_apply=True)
    print("SAVED", OUT)
    if ARGS:
        render(ARGS[0], [o for o in obs if not o.name.endswith("_far")], [o for o in obs if o.name.endswith("_far")])


def render(prefix, near, far):
    for o in far:
        o.hide_render = True
    for o in near:
        key = o.name.split(".")[0]
        mat = bpy.data.materials.new(key)
        mat.diffuse_color = COL[key] + (1.0,)
        o.data.materials.clear()
        o.data.materials.append(mat)
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "STUDIO"
    sc.display.shading.color_type = "MATERIAL"
    sc.display.shading.show_cavity = False
    sc.render.resolution_x = sc.render.resolution_y = 640
    sc.render.film_transparent = False
    w = bpy.data.worlds.new("w")
    sc.world = w
    sc.display.shading.background_type = "VIEWPORT"
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 0.32
    ctr = B(0.0, 0.135, 0.0)
    for i, ang in enumerate([0, 40, 90, 180]):
        r = math.radians(ang)
        cam.location = ctr + Vector((math.sin(r) * 1.0, math.cos(r) * 1.0, 0.0))
        cam.rotation_euler = (math.radians(90), 0, math.radians(180 - ang))
        sc.render.filepath = f"{prefix}_{i}.png"
        bpy.ops.render.render(write_still=True)
    print("RENDERED")


main()
