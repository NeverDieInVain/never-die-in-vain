"""Giovanni Rossi's three TSF assault cannons (the Developer 2026-12-04: "reduce triangle count but without
decimating the model too badly", texture them, name them, credit him), from his raw Tinkercad OBJ exports to
game-ready rifle assets in the frame and the material of the game's own Type 87 (tools/blender/t87_v2.py):
  a97         A-97 ASSAULT CANNON (Soviet)
  amws21      AMWS-21 COMBAT SYSTEM (US)
  ws16_rossi  WS-16 ASSAULT CANNON (ROSSI) (US, the F-4's; the Developer 2026-12-04: "use excalibur's as the
              ws16c, rossi's keep under different name": the game's ws16c is EXcaliburK117's model,
              tools/blender/ws16c_excalibur.py, which borrows this file's bake and preview code)
ASSETS ONLY: nothing here puts them in a loadout (WeaponMeshes.TYPES / POINTS are untouched); the sizes and
the muzzle point a later session needs are printed.

In:  <src>/Guns.zip (A-97), Guns(1).zip (AMWS-21), Guns(2).zip (WS-16): each a tinker.obj + obj.mtl, one grey
     material, no UVs, about 50 Tinkercad units long, the muzzle along +X, Z up. Read-only; tinker.obj alone is
     read out of each zip into a temp folder. <src> defaults to C:/Claude Code/Asset Packs Purchased/Nemo.
Out: assets/tsf/rossi/<a97|amws21|ws16_rossi>.glb: one mesh "rifle", UV-mapped, one material with the baked
     albedo and roughness/metal maps embedded (1024 px; Godot's import writes them out beside the .glb as
     <gun>_albedo.png / <gun>_orm.png). With --shots=<dir>: the previews (side, 3/4 front, 3/4 rear, and
     rossi_guns_compare.png, the original against the reduced with the triangle counts).

Frame, as the Type 87's: rifle units (MechModel.RIFLE_MESH_SCALE 0.62 m each on the machine), Godot's axes:
the barrel along -z, +y up, +x the right side; the grip's top centre on GRIP (0, 0.82, -0.2), the palm near
the origin. All three at ONE scale (SCALE rifle units a Tinkercad unit), so they keep the sizes he gave them
against each other; the A-97 comes out the Type 87's length (11.6 units, 7.2 m).

Reduction: the count is in finely stepped curves (round barrels, the magazines' curves, rounded corners: steps
of 1 to 12 degrees), not in the flat faces. So: weld (0.0001), a limited dissolve at 1 degree (flat faces and
the finest steps), then a collapse decimate to the target (the Type 87 is 8,159 triangles), sharp edges kept
from the angle between faces (30 degrees). The script prints how far the result is from the original, both ways.

Texture, as the Type 87's bake: flat part colours (the Type 87's own palette: body, darker magazines, bare
steel barrels, polymer grip and butt pad) by where a point lies in the side view (each gun's "regions"; his
model is one fused shell, so the parts are told apart in the bake, not by faces), shadowed in the recesses,
worn lighter on the edges, grime, fine scratches, the painted-metal tile (assets/tsf/v3/src/t87_surface_tile.png).
No markings, no text.

Run: blender -b -P tools/blender/rossi_guns.py -- [--src=<dir with the zips>] [--only=a97,amws21,ws16_rossi]
     [--shots=recordings/rossi_guns] [--tris=<n>] ; then Godot --headless --import.
"""
import bmesh
import bpy
import math
import os
import sys
import tempfile
import zipfile
from mathutils import Vector
from mathutils.bvhtree import BVHTree

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
ARGV = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


def arg(name, default=""):
    return next((a.split("=", 1)[1] for a in ARGV if a.startswith("--%s=" % name)), default)


SRC = arg("src", "C:/Claude Code/Asset Packs Purchased/Nemo")
OUT_DIR = os.path.join(ROOT, "assets", "tsf", "rossi")
SHOTS = arg("shots")
if SHOTS and not os.path.isabs(SHOTS):
    SHOTS = os.path.join(ROOT, SHOTS)
TILE = os.path.join(ROOT, "assets", "tsf", "v3", "src", "t87_surface_tile.png")
TEX = 1024
GRIP = Vector((0.0, 0.82, -0.2))  # (Godot's axes, rifle units: as t87_v2.py)
SCALE = 0.22  # rifle units a Tinkercad unit: the A-97 the Type 87's length
COL = {"body": (0.2, 0.22, 0.31), "plate": (0.26, 0.28, 0.38), "furn": (0.12, 0.13, 0.17),
       "steel": (0.24, 0.25, 0.31), "pad": (0.1, 0.105, 0.125)}  # (t87_v2.py's)

## Each gun: its zip, the grip's top centre in his side view (his x along the gun, z up), the triangle target, and
## "regions": what is not "body", as shapes in his side view (x, z), the first listed wins. A list of points is a
## convex polygon, a 4-tuple a box (x0, x1, z0, z1).
GUNS = {
    "a97": {"zip": "Guns.zip", "title": "A-97 ASSAULT CANNON", "grip": (78.0, 75.0), "tris": 8000, "regions": [
        ("furn", [(56.4, 73.6), (63.9, 73.6), (67.3, 64.0), (60.0, 61.4), (57.6, 66.0)]),  # the curved magazine behind the grip
        ("furn", (88.2, 93.9, 63.0, 70.35)),  # the magazine under the muzzle block
        ("pad", [(74.9, 75.0), (81.3, 74.45), (77.6, 66.4), (72.3, 67.6)]),  # the grip
        ("pad", (47.0, 54.1, 60.0, 90.0)),  # the faceted butt
        ("plate", (94.0, 95.1, 70.9, 80.7)),  # the bracket across the barrels
        ("steel", (88.02, 101.0, 77.75, 86.0)),  # the three upper barrels
        ("steel", (95.1, 101.0, 71.5, 77.75)),  # the big muzzle
    ]},
    "amws21": {"zip": "Guns(1).zip", "title": "AMWS-21 COMBAT SYSTEM (ROSSI)", "grip": (73.2, 45.6), "tris": 6500, "regions": [
        ("furn", [(61.0, 45.05), (66.8, 45.05), (67.0, 41.5), (61.1, 41.0)]),  # the curved magazine at the back (a curve: two convex pieces)
        ("furn", [(61.1, 41.0), (67.0, 41.5), (69.1, 38.0), (64.3, 35.4), (62.1, 38.0)]),
        ("furn", (82.0, 87.9, 30.0, 38.95)),  # the magazine under the front
        ("pad", [(71.8, 46.0), (75.2, 46.0), (75.2, 44.0), (74.0, 39.45), (70.9, 40.4)]),  # the round grip in the thumbhole
        ("pad", (49.0, 53.3, 30.0, 58.0)),  # the butt
        ("steel", (90.72, 101.0, 49.0, 52.6)),  # the upper barrel
        ("steel", (92.98, 101.0, 38.5, 43.0)),  # the lower barrel
        ("steel", (87.85, 93.0, 38.5, 40.05)),  # (its underside showing below the housing)
    ]},
    "ws16_rossi": {"zip": "Guns(2).zip", "title": "WS-16 ASSAULT CANNON (ROSSI)", "grip": (73.5, 15.2), "tris": 6500, "regions": [
        ("furn", [(56.3, 13.5), (64.0, 14.0), (64.0, 4.5), (56.3, 6.7)]),  # the straight magazine in the stock
        ("furn", [(83.0, 12.15), (88.4, 12.15), (89.4, 8.5), (83.6, 8.0)]),  # the curved magazine under the front (two convex pieces)
        ("furn", [(83.6, 8.0), (89.4, 8.5), (91.0, 5.6), (85.2, 3.1)]),
        ("pad", [(71.6, 15.6), (75.2, 15.6), (75.2, 13.4), (73.7, 9.1), (70.1, 10.0)]),  # the grip
        ("pad", (44.0, 46.4, 0.0, 30.0)),  # the butt plate
        ("steel", (82.78, 101.0, 17.75, 20.9)),  # the upper barrel
        ("steel", (95.55, 101.0, 12.5, 17.2)),  # the big muzzle
        ("steel", (81.22, 101.0, 22.0, 25.0)),  # the sight's lens stub
    ]},
}
ONLY = [g for g in arg("only").split(",") if g] or list(GUNS)
TRIS = int(arg("tris", "0"))


def frame_regions(regions, gx, gz, k):
    """Side-view regions (x along the gun to the muzzle, z up; the grip's top centre at gx, gz; k rifle units a unit) as
    convex polygons in the finished gun's own frame, Blender side: (y to the muzzle, z up)."""
    out = []
    for part, reg in regions:
        if isinstance(reg, tuple):
            reg = [(reg[0], reg[2]), (reg[1], reg[2]), (reg[1], reg[3]), (reg[0], reg[3])]
        pts = [((x - gx) * k - GRIP.z, (z - gz) * k + GRIP.y) for x, z in reg]
        n = len(pts)
        area = sum(pts[i][0] * pts[(i + 1) % n][1] - pts[(i + 1) % n][0] * pts[i][1] for i in range(n))
        if area < 0.0:
            pts.reverse()
        for i in range(n):
            (ay, az), (by, bz), (cy, cz) = pts[i], pts[(i + 1) % n], pts[(i + 2) % n]
            assert (by - ay) * (cz - bz) - (bz - az) * (cy - by) > -1e-9, "region not convex: %s %s" % (part, reg)
        out.append((part, pts))
    return out


def tri_count(me):
    return sum(len(p.vertices) - 2 for p in me.polygons)


def load(gun):
    """His tinker.obj out of the zip (that one member only, into a new temp folder), as one object, transforms applied."""
    tmp = tempfile.mkdtemp(prefix="rossi_%s_" % gun)
    path = os.path.join(tmp, "tinker.obj")
    with zipfile.ZipFile(os.path.join(SRC, GUNS[gun]["zip"])) as z, open(path, "wb") as f:
        f.write(z.read("tinker.obj"))
    bpy.ops.wm.obj_import(filepath=path)
    o = bpy.context.selected_objects[0]
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    o.data.materials.clear()
    return o


def to_frame(o, gy, gun):
    """His frame (x along the gun to the muzzle, z up) to the rifle's, Blender side (the muzzle +y, z up; Godot -z is
    Blender +y): the grip's top centre on GRIP, SCALE rifle units a unit of his."""
    gx, gz = GUNS[gun]["grip"]
    for v in o.data.vertices:
        c = v.co
        v.co = Vector((-(c.y - gy) * SCALE + GRIP.x, (c.x - gx) * SCALE - GRIP.z, (c.z - gz) * SCALE + GRIP.y))
    o.data.update()


def shade(o):
    """Smooth across the curves' steps, sharp where faces meet at over 30 degrees, the normals weighted by face area so
    a big flat face stays flat beside a narrow chamfer."""
    for p in o.data.polygons:
        p.use_smooth = True
    o.data.set_sharp_from_angle(angle=math.radians(30.0))
    mod = o.modifiers.new("normals", "WEIGHTED_NORMAL")
    mod.mode = "FACE_AREA"
    mod.weight = 100
    mod.keep_sharp = True
    for x in bpy.context.scene.objects:
        x.select_set(x == o)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.modifier_apply(modifier=mod.name)


def reduce(o, target):
    me = o.data
    bm = bmesh.new()
    bm.from_mesh(me)
    orig = [v.co.copy() for v in bm.verts]
    bvh0 = BVHTree.FromBMesh(bm)
    steps = [("his export", tri_count(me))]
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-4)
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bmesh.ops.dissolve_degenerate(bm, dist=1e-5, edges=bm.edges[:])
    steps.append(("weld 0.0001", sum(len(f.verts) - 2 for f in bm.faces)))
    bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(1.0), verts=bm.verts[:], edges=bm.edges[:])
    steps.append(("limited dissolve 1 deg", sum(len(f.verts) - 2 for f in bm.faces)))
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bm.to_mesh(me)
    bm.free()
    n = tri_count(me)
    if n > target:
        mod = o.modifiers.new("collapse", "DECIMATE")
        mod.decimate_type = "COLLAPSE"
        mod.ratio = target / n
        mod.use_collapse_triangulate = True
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.modifier_apply(modifier=mod.name)
        me = o.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.dissolve_degenerate(bm, dist=1e-5, edges=bm.edges[:])
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(me)
    steps.append(("collapse decimate", tri_count(me)))
    bvh1 = BVHTree.FromBMesh(bm)
    d_or = max(bvh1.find_nearest(q)[3] for q in orig)
    d_ro = max(bvh0.find_nearest(v.co)[3] for v in bm.verts)
    bm.free()
    return steps, d_or, d_ro


def bake(o, name, regions):
    """t87_v2.py's bake on this gun: albedo (the part colours, AO, edge wear, grime, scratches, the tile) and the
    roughness / metal map. regions: frame_regions()' polygons, the first listed wins; everything else is "body".
    A colour attribute "Keep" on the mesh, if there is one, overrides them where its alpha is 1: that colour as it
    is (a lens, a bore), shadowed only. Leaves the gun with one material (name) reading the two images."""
    sc = bpy.context.scene
    img = bpy.data.images.new("albedo", TEX, TEX, alpha=False)
    mat = bpy.data.materials.new(name)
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
        s = N("ShaderNodeVectorMath")
        s.operation = "SCALE"
        L(d.outputs[0], s.inputs[0])
        if isinstance(t, (int, float)):
            s.inputs["Scale"].default_value = t
        else:
            L(t, s.inputs["Scale"])
        ad = N("ShaderNodeVectorMath")
        ad.operation = "ADD"
        L(s.outputs[0], ad.inputs[0])
        if isinstance(a, tuple):
            ad.inputs[1].default_value = a
        else:
            L(a, ad.inputs[1])
        return ad.outputs[0]

    tc = N("ShaderNodeTexCoord")
    sep = N("ShaderNodeSeparateXYZ")
    L(tc.outputs["Object"], sep.inputs[0])
    BY, BZ = sep.outputs[1], sep.outputs[2]
    # The parts: each region's mask is the product of its edges' half-planes; laid on last to first, so the first wins.
    base = COL["body"]
    poly = 0.0
    steel = 0.0
    for part, pts in reversed(regions):
        m = None
        for i in range(len(pts)):
            (ay, az), (by, bz) = pts[i], pts[(i + 1) % len(pts)]
            a, b = -(bz - az), by - ay  # (the inward normal of a counter-clockwise edge)
            side = math_("GREATER_THAN", math_("ADD", math_("MULTIPLY", BY, a), math_("MULTIPLY", BZ, b)), a * ay + b * az)
            m = side if m is None else math_("MULTIPLY", m, side)
        base = mix(base, COL[part], m)
        poly = math_("MAXIMUM", math_("MULTIPLY", poly, math_("SUBTRACT", 1.0, m)), m if part == "pad" else 0.0)
        steel = math_("MAXIMUM", math_("MULTIPLY", steel, math_("SUBTRACT", 1.0, m)), m if part == "steel" else 0.0)
    if "Keep" not in o.data.color_attributes:
        o.data.color_attributes.new("Keep", "FLOAT_COLOR", "CORNER")
        for d_ in o.data.color_attributes["Keep"].data:
            d_.color = (0.0, 0.0, 0.0, 0.0)
    vk = N("ShaderNodeVertexColor")
    vk.layer_name = "Keep"
    keep = math_("GREATER_THAN", vk.outputs["Alpha"], 0.5)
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
    tile = bpy.data.images.load(TILE)
    tile.colorspace_settings.name = "Non-Color"
    mp = N("ShaderNodeMapping")
    L(tc.outputs["Object"], mp.inputs["Vector"])
    mp.inputs["Scale"].default_value = (0.4, 0.4, 0.4)
    ti = N("ShaderNodeTexImage")
    ti.image = tile
    ti.projection = "BOX"
    ti.projection_blend = 0.3
    ti.extension = "REPEAT"
    L(mp.outputs[0], ti.inputs["Vector"])
    bw = N("ShaderNodeRGBToBW")
    L(ti.outputs["Color"], bw.inputs[0])
    tf = math_("ADD", math_("MULTIPLY", math_("SUBTRACT", math_("DIVIDE", bw.outputs[0], 0.377), 1.0), 2.6), 1.0)
    tf = math_("MINIMUM", math_("MAXIMUM", tf, 0.6), 1.9)
    mul = N("ShaderNodeVectorMath")
    mul.operation = "SCALE"
    if isinstance(base, tuple):
        mul.inputs[0].default_value = base
    else:
        L(base, mul.inputs[0])
    L(tf, mul.inputs["Scale"])
    col = mul.outputs[0]
    col = mix(col, (0.46, 0.48, 0.55), math_("MULTIPLY", edge, 0.55))
    col = mix(col, (0.5, 0.52, 0.58), math_("MULTIPLY", scr, 0.35))
    col = mix(col, (0.0, 0.0, 0.0), math_("MULTIPLY", math_("SUBTRACT", grain, 0.5), 0.18))
    col = mix(col, (0.09, 0.08, 0.07), math_("MULTIPLY", grime, 0.28))
    aod = math_("POWER", ao.outputs["AO"], 1.6)
    col = mix((0.02, 0.02, 0.025), col, math_("ADD", math_("MULTIPLY", aod, 0.75), 0.25))
    # The polymer (grip, butt): the Type 87's butt pad: near-black, a fine stipple, no metal tile, little edge wear,
    # pale dust in the crevices.
    pcol = mix((0.1, 0.105, 0.125), (0.135, 0.14, 0.165), noise(140.0, detail=1.0))
    pcol = mix((0.02, 0.02, 0.025), pcol, math_("ADD", math_("MULTIPLY", aod, 0.8), 0.2))
    pcol = mix(pcol, (0.2, 0.21, 0.24), math_("MULTIPLY", edge, 0.15))
    dust = math_("MULTIPLY", math_("SUBTRACT", 1.0, aod), 0.6, clamp=True)
    pcol = mix(pcol, (0.2, 0.19, 0.17), math_("MULTIPLY", dust, math_("MULTIPLY", noise(5.0), 1.2, clamp=True)))
    col = mix(col, pcol, poly)
    # The kept colours (a lens, a bore): as they are, shadowed in the recesses only.
    col = mix(col, mix((0.02, 0.02, 0.025), vk.outputs["Color"], math_("ADD", math_("MULTIPLY", aod, 0.6), 0.4)), keep)
    spc = N("ShaderNodeSeparateColor")
    L(col, spc.inputs[0])
    cmb = N("ShaderNodeCombineColor")
    for i in range(3):
        L(math_("POWER", spc.outputs[i], 2.2), cmb.inputs[i])
    em = N("ShaderNodeEmission")
    L(cmb.outputs[0], em.inputs["Color"])
    out = N("ShaderNodeOutputMaterial")
    L(em.outputs[0], out.inputs["Surface"])
    it = N("ShaderNodeTexImage")
    it.image = img
    nt.nodes.active = it
    o.data.materials.clear()
    o.data.materials.append(mat)
    for x in sc.objects:
        x.select_set(x == o)
    bpy.context.view_layer.objects.active = o
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 24
    sc.cycles.device = "CPU"
    bpy.ops.object.bake(type="EMIT", margin=6, use_clear=True)
    # Roughness / metal (glTF's: green roughness, blue metal): painted gunmetal 0.62 / 0.35, the polymer 0.88 / 0,
    # the barrels' bare steel 0.5 / 0.6, the kept colours glassy 0.3 / 0.
    orm = bpy.data.images.new("orm", TEX, TEX, alpha=False)
    orm.colorspace_settings.name = "Non-Color"
    rm = mix(mix(mix((1.0, 0.62, 0.35), (1.0, 0.88, 0.0), poly), (1.0, 0.5, 0.6), steel), (1.0, 0.3, 0.0), keep)
    L(rm, em.inputs["Color"])
    it2 = N("ShaderNodeTexImage")
    it2.image = orm
    for n_ in nt.nodes:
        n_.select = False
    nt.nodes.active = it2
    it2.select = True
    bpy.ops.object.bake(type="EMIT", margin=6, use_clear=True)
    img.pack()
    orm.pack()
    nt.nodes.clear()
    bsdf = N("ShaderNodeBsdfPrincipled")
    it = N("ShaderNodeTexImage")
    it.image = img
    L(it.outputs["Color"], bsdf.inputs["Base Color"])
    it2 = N("ShaderNodeTexImage")
    it2.image = orm
    sp2 = N("ShaderNodeSeparateColor")
    L(it2.outputs["Color"], sp2.inputs[0])
    L(sp2.outputs[1], bsdf.inputs["Roughness"])
    L(sp2.outputs[2], bsdf.inputs["Metallic"])
    out = N("ShaderNodeOutputMaterial")
    L(bsdf.outputs[0], out.inputs["Surface"])
    o.data.color_attributes.remove(o.data.color_attributes["Keep"])


def stage():
    """The previews' light, sky and camera."""
    sc = bpy.context.scene
    engines = [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items]
    sc.render.engine = "BLENDER_EEVEE" if "BLENDER_EEVEE" in engines else "BLENDER_EEVEE_NEXT"
    world = bpy.data.worlds.new("sky")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.45, 0.46, 0.5, 1.0)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.9
    sc.world = world
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3.5
    sc.collection.objects.link(sun)
    sc.view_settings.view_transform = "Standard"
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.type = "ORTHO"
    txt = bpy.data.objects.new("label", bpy.data.curves.new("label", "FONT"))
    sc.collection.objects.link(txt)
    tm = bpy.data.materials.new("label")
    tm.use_nodes = True
    tm.node_tree.nodes.clear()
    e = tm.node_tree.nodes.new("ShaderNodeEmission")
    e.inputs["Color"].default_value = (1.0, 1.0, 1.0, 1.0)
    tm.node_tree.links.new(e.outputs[0], tm.node_tree.nodes.new("ShaderNodeOutputMaterial").inputs["Surface"])
    txt.data.materials.append(tm)
    txt.parent = cam
    return sun, cam, txt


VIEWS = {"side": ((-20.0, 0.0, 0.0), 13.5), "front34": ((-13.0, 12.3, 7.0), 14.0), "rear34": ((-11.0, -13.0, 7.0), 14.5),
         "right34": ((13.0, 12.3, 7.0), 14.0)}


def shot(sun, cam, txt, target, view, path, label="", res=(1200, 720)):
    sc = bpy.context.scene
    loc, ortho = VIEWS[view]
    sc.render.resolution_x, sc.render.resolution_y = res
    cam.location = target + Vector(loc)
    cam.data.ortho_scale = ortho
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
    d = Vector(loc).normalized()
    sun.rotation_euler = (-(d * 0.8 + Vector((0.25 * d.y, -0.25 * d.x, 0.9)))).to_track_quat("-Z", "Y").to_euler()
    txt.data.body = label
    txt.hide_render = not label
    txt.scale = (ortho * 0.03,) * 3
    txt.location = (-ortho * 0.48, -ortho * res[1] / res[0] * 0.46, -2.0)
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)


def build(gun):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    g = GUNS[gun]
    o = load(gun)
    o.name = o.data.name = "rifle"
    ref = o.copy()
    ref.data = o.data.copy()
    ref.name = "original"
    sc.collection.objects.link(ref)
    steps, d_or, d_ro = reduce(o, TRIS or g["tris"])
    # The grip's middle across the gun: the hand goes round it, so that is the gun's centre line.
    gx, gz = g["grip"]
    near = [v.co.y for v in ref.data.vertices if abs(v.co.x - gx) < 3.0 and gz - 5.0 < v.co.z < gz - 0.5]
    gy = (min(near) + max(near)) * 0.5
    to_frame(o, gy, gun)
    to_frame(ref, gy, gun)
    shade(o)
    shade(ref)
    bpy.context.view_layer.objects.active = o
    for x in sc.objects:
        x.select_set(x == o)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60.0), island_margin=0.008, scale_to_bounds=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    ref.hide_render = True
    bake(o, gun, frame_regions(g["regions"], gx, gz, SCALE))
    os.makedirs(OUT_DIR, exist_ok=True)
    out = os.path.join(OUT_DIR, gun + ".glb")
    for x in sc.objects:
        x.select_set(x == o)
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=True, export_apply=True, export_normals=True,
                              export_materials="EXPORT", export_image_format="AUTO")
    cs = [v.co for v in o.data.vertices]
    lo = Vector((min(c.x for c in cs), min(c.y for c in cs), min(c.z for c in cs)))
    hi = Vector((max(c.x for c in cs), max(c.y for c in cs), max(c.z for c in cs)))
    tip = [c for c in cs if c.y > hi.y - 0.01]
    mz = sum(tip, Vector()) / len(tip)
    m = SCALE * 0.62
    print("ROSSI %s (%s): %s" % (gun, g["title"], out))
    print("ROSSI %s triangles: %s" % (gun, ", ".join("%s %d" % s for s in steps)))
    print("ROSSI %s off the original: at most %.3f of his units (%.1f cm on the machine); the reduced gun's corners off his surface: %.3f (%.1f cm)"
          % (gun, d_or, d_or * m * 100.0, d_ro, d_ro * m * 100.0))
    print("ROSSI %s size (Godot axes, rifle units): x %.2f..%.2f, y %.2f..%.2f, z %.2f..%.2f (%.2f long, %.1f m on the machine)"
          % (gun, lo.x, hi.x, lo.z, hi.z, -hi.y, -lo.y, hi.y - lo.y, (hi.y - lo.y) * 0.62))
    print("ROSSI %s foremost muzzle: Vector3(%.2f, %.2f, %.2f)" % (gun, mz.x, mz.z, -mz.y))
    if not SHOTS:
        return None
    os.makedirs(SHOTS, exist_ok=True)
    sun, cam, txt = stage()
    target = Vector((0.0, (lo.y + hi.y) * 0.5, (lo.z + hi.z) * 0.5))
    for view in ("side", "front34", "rear34"):
        shot(sun, cam, txt, target, view, os.path.join(SHOTS, "%s_%s.png" % (gun, view)))
    # The comparison panels: both in plain grey, the same shading.
    grey = bpy.data.materials.new("grey")
    grey.use_nodes = True
    grey.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.55, 0.57, 0.62, 1.0)
    grey.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.7
    tex = o.data.materials[0]
    ref.data.materials.append(grey)
    o.data.materials[0] = grey
    panels = []
    tmp = tempfile.mkdtemp(prefix="rossi_cmp_")
    for view in ("side", "front34", "rear34"):
        for which, obj, n in (("ORIGINAL", ref, steps[0][1]), ("REDUCED", o, steps[-1][1])):
            ref.hide_render = obj != ref
            o.hide_render = obj != o
            p = os.path.join(tmp, "%s_%s_%s.png" % (gun, view, which))
            shot(sun, cam, txt, target, view, p, "%s  %s  %s triangles" % (g["title"], which, format(n, ",")), res=(800, 480))
            panels.append(p)
    o.data.materials[0] = tex
    o.hide_render = False
    return panels


def sheet(rows, path):
    """Rows of panels to one image."""
    import numpy as np
    out = []
    for row in rows:
        ims = []
        for p in row:
            im = bpy.data.images.load(p)
            w, h = im.size
            ims.append(np.array(im.pixels[:], dtype=np.float32).reshape(h, w, 4))
        out.append(np.concatenate(ims, axis=1))
    full = np.concatenate(out[::-1], axis=0)  # (Blender's rows run bottom up)
    h, w = full.shape[:2]
    res = bpy.data.images.new("sheet", w, h, alpha=False)
    res.pixels.foreach_set(full.ravel())
    sc = bpy.context.scene
    sc.view_settings.view_transform = "Standard"
    res.filepath_raw = path
    res.file_format = "PNG"
    res.save()


if __name__ == "__main__":
    rows = []
    for gun in ONLY:
        panels = build(gun)
        if panels:
            rows += [panels[0:2], panels[2:4], panels[4:6]]
    if rows and ONLY == list(GUNS):
        sheet(rows, os.path.join(SHOTS, "rossi_guns_compare.png"))
        print("ROSSI SHOTS: %s" % SHOTS)
