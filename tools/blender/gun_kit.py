"""The hand-built guns' kit (v3_type87.py's method, shared): parts extruded from side profiles traced off a
sheet, hulls, boxes and faceted tubes, each a colour; then one welded mesh "rifle", UV-unwrapped, its albedo
baked in the Type-87's style (worn lighter edges, AO, grime, scratches, GPT's painted-metal tile), exported
as a glb for Godot. Frame: rifle units, Godot's axes (the barrel along -z, +y up, +x the right side).

Used by tools/blender/amws21_traced.py. (v3_type87.py keeps its own copy: it predates this.)
"""
import bmesh
import bpy
import math
import os
from mathutils import Vector

COL = {"body": (0.2, 0.22, 0.31), "plate": (0.26, 0.28, 0.38), "furn": (0.12, 0.13, 0.17),
       "steel": (0.24, 0.25, 0.31), "bore": (0.03, 0.03, 0.035), "red": (1.0, 0.18, 0.12), "brass": (0.55, 0.42, 0.18)}

tris_out = {}


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    tris_out.clear()


def add(bm, col):
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    out = tris_out.setdefault(col, [])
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


def slab(prof, hw, col, bevel=0.05, x0=None):
    """A side profile [(z, y), ...] (may be concave) extruded across x -hw .. +hw (or x0 .. hw)."""
    bm = bmesh.new()
    a = [bm.verts.new((-hw if x0 is None else x0, y, z)) for (z, y) in prof]
    b = [bm.verts.new((hw, y, z)) for (z, y) in prof]
    bm.faces.new(a)
    bm.faces.new(b[::-1])
    n = len(prof)
    for k in range(n):
        bm.faces.new([a[k], b[k], b[(k + 1) % n], a[(k + 1) % n]])
    _finish(bm, col, bevel)


def tube(y, r, z0, z1, col, sides=12, bevel=0.03):
    pts = []
    for k in range(sides):
        t = 2.0 * math.pi * (k + 0.5) / sides
        for z in (z0, z1):
            pts.append((r * math.cos(t), y + r * math.sin(t), z))
    hull(pts, col, bevel)


def bore(y, r, z, sides=12, x=0.0, facing=-1.0):
    """A dark disc facing -z (a muzzle's mouth); facing=+1 faces +z."""
    bm = bmesh.new()
    vs = [bm.verts.new((x + r * math.cos(2 * math.pi * k / sides), y + r * math.sin(2 * math.pi * k / sides), z)) for k in range(sides)]
    f = bm.faces.new(vs)
    f.normal_update()
    if f.normal.z * facing < 0.0:
        f.normal_flip()
    add(bm, "bore")
    bm.free()


def disc_x(x, y, z, r, col, sides=10, facing=1.0, depth=0.0):
    """A flat disc in the y-z plane at x, facing +x (facing=1) or -x; with depth, a short prism back into the body."""
    if depth > 0.0:
        pts = []
        for k in range(sides):
            t = 2.0 * math.pi * (k + 0.5) / sides
            for dx in (0.0, -depth * facing):
                pts.append((x + dx, y + r * math.sin(t), z + r * math.cos(t)))
        hull(pts, col, 0.0)
        return
    bm = bmesh.new()
    vs = [bm.verts.new((x, y + r * math.sin(2 * math.pi * k / sides), z + r * math.cos(2 * math.pi * k / sides))) for k in range(sides)]
    f = bm.faces.new(vs)
    f.normal_update()
    if f.normal.x * facing < 0.0:
        f.normal_flip()
    add(bm, col)
    bm.free()


def _prism(name, p, w, x0=None):
    bm = bmesh.new()
    a = [bm.verts.new((-w if x0 is None else x0, y, z)) for (z, y) in p]
    b = [bm.verts.new((w, y, z)) for (z, y) in p]
    bm.faces.new(a)
    bm.faces.new(b[::-1])
    for k in range(len(p)):
        bm.faces.new([a[k], b[k], b[(k + 1) % len(p)], a[(k + 1) % len(p)]])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    return o


def holed_slab(prof, hw, holes, col, bevel=0.09, segs=2, pockets=(), channels=()):
    """A side profile extruded across x -hw .. hw, the hole profiles cut clean through (a boolean),
    every edge then rounded off (the moulded body). pockets: [(profile, depth), ...] sunk that deep into BOTH
    sides (a recessed panel; its own edges stay sharp). channels: [(profile, half width), ...] cut out of the
    middle only, x -w .. w (a groove along the centre line; its own edges stay sharp)."""
    body = _prism("_body", prof, hw)
    cutters = []
    for k, h in enumerate(holes):
        cutters.append(_prism("_cut%d" % k, h, hw + 0.5))
    floor = hw
    for k, (h, depth) in enumerate(pockets):
        floor = min(floor, hw - depth)
        cutters.append(_prism("_pocR%d" % k, h, hw + 0.5, hw - depth))
        cutters.append(_prism("_pocL%d" % k, h, -(hw - depth), -(hw + 0.5)))
    wide = 0.0
    for k, (h, w) in enumerate(channels):
        wide = max(wide, w)
        cutters.append(_prism("_chan%d" % k, h, w))
    for k, c in enumerate(cutters):
        mod = body.modifiers.new("cut%d" % k, "BOOLEAN")
        mod.operation = "DIFFERENCE"
        mod.solver = "EXACT"
        mod.object = c
    dg = bpy.context.evaluated_depsgraph_get()
    bm = bmesh.new()
    bm.from_object(body, dg)
    for o in [body] + cutters:
        bpy.data.objects.remove(o)
    bmesh.ops.dissolve_limit(bm, angle_limit=0.01, verts=bm.verts[:], edges=bm.edges[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    def in_pocket(f):  # (a pocket's wall or floor: one side of the slab only, down to a pocket's depth)
        xs = [abs(v.co.x) for v in f.verts]
        if channels and max(xs) < wide + 1e-4:  # (a channel's wall, end or floor)
            return True
        return bool(pockets) and min(xs) < hw - 1e-4 and min(xs) > floor - 1e-4 and len({v.co.x > 0.0 for v in f.verts}) == 1
    sharp = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > 0.7 and not any(in_pocket(f) for f in e.link_faces)]
    bmesh.ops.bevel(bm, geom=sharp, offset=bevel, segments=segs, affect="EDGES", clamp_overlap=True)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    add(bm, col)
    bm.free()


def knurl_z(y, r, z0, z1, col, teeth=16, depth=0.02):
    """A ribbed ring (a lens barrel's focus ring), its axis along the gun (z) on the centre line at height y, z0 .. z1:
    fine flat-topped ribs running along it, the grooves between them `depth` deep."""
    bm = bmesh.new()
    ring = []
    for k in range(teeth):
        for (f, rr) in ((0.0, r), (0.5, r), (0.56, r - depth), (0.94, r - depth)):
            t = 2.0 * math.pi * (k + f) / teeth
            ring.append((rr * math.cos(t), y + rr * math.sin(t)))
    a = [bm.verts.new((x, yy, z0)) for (x, yy) in ring]
    b = [bm.verts.new((x, yy, z1)) for (x, yy) in ring]
    bm.faces.new(a)
    bm.faces.new(b[::-1])
    n = len(ring)
    for k in range(n):
        bm.faces.new([a[k], b[k], b[(k + 1) % n], a[(k + 1) % n]])
    _finish(bm, col, 0.0)


# --- Out ----------------------------------------------------------------------------------------------
def build(out_glb, tile_png, markings=None, tex=1024):
    """Joins the parts into one mesh "rifle", bakes its albedo (the Type-87's look) and exports the glb.
    markings(ctx) -> colour socket: painted marks over ctx["col"] before the wear (ctx has X, Y, Z (Blender's
    object frame: Godot -z is Blender +y), math_, band, mix). Returns (the gun object, triangles)."""
    sc = bpy.context.scene
    tris = 0
    parts = []
    for col, t in tris_out.items():
        me = bpy.data.meshes.new("rifle_%s" % col)
        vs = [(t[i], -t[i + 2], t[i + 1]) for i in range(0, len(t), 3)]
        me.from_pydata(vs, [], [(i, i + 2, i + 1) for i in range(0, len(vs), 3)])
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
    gun = bpy.context.view_layer.objects.active
    gun.name = gun.data.name = "rifle"
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.remove_doubles(threshold=0.0005)
    bpy.ops.uv.smart_project(angle_limit=math.radians(60.0), island_margin=0.008, scale_to_bounds=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    for poly in gun.data.polygons:
        poly.use_smooth = False

    img = bpy.data.images.new(os.path.basename(out_glb).replace(".glb", "_albedo"), tex, tex, alpha=False)
    mat = bpy.data.materials.new(os.path.basename(out_glb).replace(".glb", ""))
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

    def band(s, lo, hi):
        return math_("MULTIPLY", math_("GREATER_THAN", s, lo), math_("LESS_THAN", s, hi))

    def mix(a, b, t):
        d = N("ShaderNodeVectorMath")
        d.operation = "SUBTRACT"
        for i, v in enumerate((b, a)):
            if isinstance(v, tuple):
                d.inputs[i].default_value = v
            else:
                L(v, d.inputs[i])
        sc_ = N("ShaderNodeVectorMath")
        sc_.operation = "SCALE"
        L(d.outputs[0], sc_.inputs[0])
        if isinstance(t, (int, float)):
            sc_.inputs["Scale"].default_value = t
        else:
            L(t, sc_.inputs["Scale"])
        ad = N("ShaderNodeVectorMath")
        ad.operation = "ADD"
        L(sc_.outputs[0], ad.inputs[0])
        if isinstance(a, tuple):
            ad.inputs[1].default_value = a
        else:
            L(a, ad.inputs[1])
        return ad.outputs[0]

    vc = N("ShaderNodeVertexColor")
    vc.layer_name = "Col"
    tc = N("ShaderNodeTexCoord")
    sep = N("ShaderNodeSeparateXYZ")
    L(tc.outputs["Object"], sep.inputs[0])
    X, Y, Z = sep.outputs[0], sep.outputs[1], sep.outputs[2]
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
    col = vc.outputs["Color"]
    if markings is not None:
        col = markings({"col": col, "X": X, "Y": Y, "Z": Z, "math_": math_, "band": band, "mix": mix})
    tile = bpy.data.images.load(tile_png)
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
    L(col, mul.inputs[0])
    L(tf, mul.inputs["Scale"])
    col = mul.outputs[0]
    col = mix(col, (0.46, 0.48, 0.55), math_("MULTIPLY", edge, 0.55))
    col = mix(col, (0.5, 0.52, 0.58), math_("MULTIPLY", scr, 0.35))
    col = mix(col, (0.0, 0.0, 0.0), math_("MULTIPLY", math_("SUBTRACT", grain, 0.5), 0.18))
    col = mix(col, (0.09, 0.08, 0.07), math_("MULTIPLY", grime, 0.28))
    aod = math_("POWER", ao.outputs["AO"], 1.6)
    col = mix((0.02, 0.02, 0.025), col, math_("ADD", math_("MULTIPLY", aod, 0.75), 0.25))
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
    it.select = True
    gun.data.materials.clear()
    gun.data.materials.append(mat)
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 24
    sc.cycles.device = "CPU"
    bpy.ops.object.bake(type="EMIT", margin=6, use_clear=True)
    png = out_glb.replace(".glb", "_albedo.png")
    img.filepath_raw = png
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
    src = os.path.join(os.path.dirname(out_glb), "src")
    os.makedirs(src, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(src, os.path.basename(out_glb).replace(".glb", ".blend")))
    bpy.ops.export_scene.gltf(filepath=out_glb, export_format="GLB", export_apply=True, export_normals=True, export_materials="EXPORT")
    return gun, tris


def shots(dirname, prefix, cy, cz, ortho):
    """Lit orthographic checks: left, right, a front three-quarter, top, a rear three-quarter."""
    sc = bpy.context.scene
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
    os.makedirs(dirname, exist_ok=True)
    target = Vector((0.0, cy, cz))
    for view, loc, o in (("left", (-20.0, cy, cz), ortho), ("right", (20.0, cy, cz), ortho),
                         ("ref34", (13.0, cy + 12.0, cz + 9.0), ortho + 0.5), ("top", (0.0, cy, cz + 20.0), ortho),
                         ("rear34", (-9.0, cy - 14.0, cz + 8.0), ortho + 2.0)):
        cam.location = loc
        cam.data.ortho_scale = o
        cam.rotation_euler = (target - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = os.path.join(dirname, "%s_%s.png" % (prefix, view))
        bpy.ops.render.render(write_still=True)
