"""NAVAL HIVE SPIRE: the Meshy-made BETA Hive monument for the naval-landing hive map, cleaned for the game.

Source (v2, the Developer 2026-11-17: "do the entire thing as a existing model -> GPT refine -> meshy ... would need
proper collision, texture etc"; the first refine, a coiled cone, "looks a bit like a dog turd ... i dont think it should
tail off to the end"; then from the reference shot, "B but a bit less cylindrical", "more irregular like the image"):
GPT concept B2 (deliverables/hive_map/naval_spire_v2/06_concept_B2.png: a blunt ragged heap of folded plates, from
02_reference.png) -> Meshy image-to-3D (60k tris) -> models-inbox/naval_spire_v2/spire-B2.glb (raw, git-ignored).
B1 (06_concept_B1.png, its raw kept in assets/hive/spare_spire_b1/src) is saved for another map.
(v1: art-inbox/naval-hive-spire-a-20261103132728.png -> models-inbox/naval-hive-spire-a.glb, a decimated shell of
loose plates the heightmap's cone showed through.)

  blender -b --factory-startup --python tools/blender/hive_spire_naval.py -- [raw=models-inbox/naval-hive-spire-a.glb]
          [out=assets/hive/naval/hive_spire_meshy.glb] [tris=20000,8000,2500] [tex=4096]
          [shape=data/zones/hive_naval_spire_shape.json]

What it does (re-runnable from the raw glb):
  1. weld Meshy's split triangles, drop tiny floating crumbs
  2. place: origin at the centre of the base, base on the ground, scaled to HEIGHT m tall, footprint widened
     to a ~BASE_R m base radius (Meshy's concept is slimmer than the lore monument)
  3. three LODs by planar dissolve (keeps the flat slab faces) + collapse decimation to the tri targets
  4. one shared 2048 atlas: each LOD gets its own region (LOD0 the most), smart-projected
  5. re-bake (Cycles, selected-to-active from the welded high-poly): Meshy's own slate colour (its pale slab edges
     kept), a touch darker and cooler, x ambient occlusion in the gaps between the slabs
  6. export monument_lod0 / _lod1 / _lod2, one material, +Y up (glTF), metres
  7. the SHAPE (scripts/hive_spire_shape.gd reads it; tools/gen_hive.gd too), in glTF model space (x, z = -y):
     bands every DY m: the band's centre and the outermost surface's distance in NANG directions (rays in from
     outside, on the LOD0 that's drawn); core: the solid-from-the-ground height on a CORE_STEP m grid (rays up
     from under the model through the high-poly, counting in and out)

The game loads assets/hive/naval/hive_spire_meshy.glb by data; node names are the contract.
"""
import bpy, bmesh, sys, os, math
import numpy as np
from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
ARGS = dict(a.split("=", 1) for a in (sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []) if "=" in a)
RAW = os.path.join(ROOT, ARGS.get("raw", "models-inbox/naval_spire_v2/spire-B2.glb"))
SHAPE = os.path.join(ROOT, ARGS.get("shape", "data/zones/hive_naval_spire_shape.json"))
DY = 10.0
NANG = 64
CORE_STEP = 8.0
OUT = os.path.join(ROOT, ARGS.get("out", "assets/hive/naval/hive_spire_meshy.glb"))
TRIS = [int(t) for t in ARGS.get("tris", "20000,8000,2500").split(",")]
TEX = int(ARGS.get("tex", "4096"))
HEIGHT = 1150.0
KEEP_ASPECT = ARGS.get("aspect", "keep") == "keep"  # aspect=stretch: v1's HEIGHT x BASE_R
BASE_R = float(ARGS.get("base_r", "600"))  # (600: ~1,000 m tall at B2's proportions; 470 made it ~780 m, a bush on the horizon from 8 km, the Developer 2026-11-18)
# atlas regions (u0, v0, u1, v1) per LOD
REGIONS = [(0.0, 0.0, 1.0, 0.72), (0.0, 0.72, 0.62, 1.0), (0.62, 0.72, 1.0, 1.0)]
# the look: muted graphite -> grey -> pale grey -> bone (linear-ish sRGB values, applied in the bake shader)
RAMP = [(0.00, (0.055, 0.058, 0.064)), (0.30, (0.20, 0.205, 0.215)), (0.62, (0.43, 0.43, 0.43)),
        (0.86, (0.66, 0.645, 0.61)), (1.00, (0.80, 0.78, 0.72))]


def log(*a):
    print("SPIRE", *a, flush=True)


def tri_count(o):
    o.data.calc_loop_triangles()
    return len(o.data.loop_triangles)


def activate(o):
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o


# ---------------------------------------------------------------- 1-2. import, weld, place
def load_high():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=RAW)
    o = [o for o in bpy.context.scene.objects if o.type == "MESH"][0]
    activate(o)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    for p in [p for p in bpy.context.scene.objects if p != o]:
        bpy.data.objects.remove(p)
    me = o.data
    bm = bmesh.new(); bm.from_mesh(me)
    h0 = max(v.co.z for v in bm.verts) - min(v.co.z for v in bm.verts)
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=h0 * 2e-5)
    # drop crumbs: islands under 0.2% of the verts
    seen = set(); kill = []
    for v in bm.verts:
        if v.index in seen:
            continue
        st = [v]; isl = [v]; seen.add(v.index)
        while st:
            x = st.pop()
            for e in x.link_edges:
                y = e.other_vert(x)
                if y.index not in seen:
                    seen.add(y.index); st.append(y); isl.append(y)
        if len(isl) < len(bm.verts) * 0.002:
            kill += isl
    bmesh.ops.delete(bm, geom=kill, context="VERTS")
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(me); bm.free()
    # place: base band centroid at the origin, base at z=0, height HEIGHT, footprint to BASE_R
    W = [v.co.copy() for v in me.vertices]
    z0 = min(p.z for p in W); z1 = max(p.z for p in W); h = z1 - z0
    band = [p for p in W if p.z < z0 + 0.06 * h]
    cx = sum(p.x for p in band) / len(band); cy = sum(p.y for p in band) / len(band)
    s = HEIGHT / h
    r = max(math.hypot(p.x - cx, p.y - cy) for p in band) * s
    sxy = BASE_R / r
    if KEEP_ASPECT:  # (v2: Meshy's own proportions, scaled to the footprint; stretched to HEIGHT it tapered again)
        s = s * sxy
        sxy = 1.0
    for v in me.vertices:
        v.co = Vector(((v.co.x - cx) * s * sxy, (v.co.y - cy) * s * sxy, (v.co.z - z0) * s))
    me.update()
    o.name = me.name = "spire_high"
    log("high: islands dropped", len(kill), "verts; tris", tri_count(o), "; scale", round(s, 1), "footprint x", round(sxy, 3))
    return o


# ---------------------------------------------------------------- 3. LODs
def make_lod(hi, i, target):
    me = hi.data.copy()
    o = bpy.data.objects.new("monument_lod%d" % i, me)
    me.name = "monument_lod%d" % i
    bpy.context.scene.collection.objects.link(o)
    while me.uv_layers:
        me.uv_layers.remove(me.uv_layers[0])
    activate(o)
    # planar dissolve keeps big flat slab faces flat, then collapse to the budget
    m = o.modifiers.new("plan", "DECIMATE"); m.decimate_type = "DISSOLVE"
    m.angle_limit = math.radians([2.0, 4.0, 7.0][i]); m.delimit = {"NORMAL"}
    bpy.ops.object.modifier_apply(modifier="plan")
    m = o.modifiers.new("tri", "TRIANGULATE"); m.quad_method = "BEAUTY"; m.ngon_method = "BEAUTY"
    bpy.ops.object.modifier_apply(modifier="tri")
    n = tri_count(o)
    if n > target:
        m = o.modifiers.new("dec", "DECIMATE"); m.ratio = target / n; m.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier="dec")
    bm = bmesh.new(); bm.from_mesh(me)
    # the underside sits on the ground and is never seen: drop it (saves atlas space)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.normal.z < -0.85 and all(v.co.z < 4.0 for v in f.verts)], context="FACES")
    bmesh.ops.dissolve_degenerate(bm, edges=bm.edges[:], dist=0.01)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bm.to_mesh(me); bm.free()
    for p in me.polygons:
        p.use_smooth = False
    log("lod%d" % i, "dissolved to", n, "-> tris", tri_count(o))
    return o


# ---------------------------------------------------------------- 4. shared atlas
def unwrap(lods):
    for i, o in enumerate(lods):
        o.data.uv_layers.new(name="UVMap")
        activate(o)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.0, area_weight=0.0)
        bpy.ops.uv.pack_islands(shape_method="CONCAVE", margin_method="FRACTION", margin=0.0025, rotate=True)
        bpy.ops.object.mode_set(mode="OBJECT")
        u0, v0, u1, v1 = REGIONS[i]
        uv = o.data.uv_layers[0].data
        for d in uv:
            d.uv = (u0 + d.uv.x * (u1 - u0), v0 + d.uv.y * (v1 - v0))


# ---------------------------------------------------------------- 5. painterly bake
def bake_ao_hi(hi, lods):
    """The gaps' AO baked on the high-poly alone, on its own (Meshy) UVs: with the LODs in the scene they sit on the
    high-poly's surface and shade it in blotches."""
    for o in lods:
        o.hide_render = True
    ao_img = bpy.data.images.new("spire_ao_hi", 2048, 2048, alpha=False)
    ao_img.colorspace_settings.name = "Non-Color"
    nt = hi.data.materials[0].node_tree
    t = nt.nodes.new("ShaderNodeTexImage"); t.image = ao_img
    nt.nodes.active = t
    bpy.context.scene.world = bpy.context.scene.world or bpy.data.worlds.new("w")
    activate(hi)
    bpy.context.scene.world.light_settings.distance = 40.0
    bpy.ops.object.bake(type="AO", margin=16, use_clear=True)
    nt.nodes.remove(t)
    for o in lods:
        o.hide_render = False
    log("baked the high-poly's AO")
    return ao_img


def bake_shader_v2(hi, ao_img):
    """v2: Meshy's own colour (slate, pale edges), darkened a little and cooled, x AO in the gaps."""
    mat = hi.data.materials[0]
    nt = mat.node_tree
    bsdf = [n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"][0]
    tex = bsdf.inputs["Base Color"].links[0].from_node  # (Meshy's albedo; not its roughness / normal maps)
    while tex.type != "TEX_IMAGE":
        tex = [l.from_node for i in tex.inputs for l in i.links][0]
    for n in [n for n in nt.nodes if n != tex]:
        nt.nodes.remove(n)
    N = nt.nodes.new; L = nt.links.new
    out = N("ShaderNodeOutputMaterial")
    hsv = N("ShaderNodeHueSaturation"); hsv.inputs["Saturation"].default_value = 0.55; hsv.inputs["Value"].default_value = 0.78
    L(tex.outputs["Color"], hsv.inputs["Color"])
    cool = N("ShaderNodeMix"); cool.data_type = "RGBA"; cool.blend_type = "MULTIPLY"; cool.inputs["Factor"].default_value = 1.0
    cool.inputs[7].default_value = (0.94, 0.96, 1.0, 1.0)
    L(hsv.outputs["Color"], cool.inputs[6])
    ao = N("ShaderNodeTexImage"); ao.image = ao_img
    L(tex.inputs["Vector"].links[0].from_socket if tex.inputs["Vector"].links else N("ShaderNodeTexCoord").outputs["UV"], ao.inputs["Vector"])
    aom = N("ShaderNodeMapRange"); aom.inputs["From Min"].default_value = 0.1; aom.inputs["From Max"].default_value = 0.9
    aom.inputs["To Min"].default_value = 0.3; aom.inputs["To Max"].default_value = 1.0
    L(ao.outputs["Color"], aom.inputs["Value"])
    mul = N("ShaderNodeMix"); mul.data_type = "RGBA"; mul.blend_type = "MULTIPLY"; mul.inputs["Factor"].default_value = 1.0
    L(cool.outputs[2], mul.inputs[6]); L(aom.outputs[0], mul.inputs[7])
    em = N("ShaderNodeEmission"); L(mul.outputs[2], em.inputs["Color"])
    L(em.outputs[0], out.inputs["Surface"])


def bake_shader(hi):
    """v1: the high-poly's emission shader: Meshy colour -> luminance -> muted ramp, x AO, + bone edges."""
    mat = hi.data.materials[0]
    nt = mat.node_tree
    tex = [n for n in nt.nodes if n.type == "TEX_IMAGE"][0]
    for n in [n for n in nt.nodes if n != tex]:
        nt.nodes.remove(n)
    N = nt.nodes.new; L = nt.links.new
    out = N("ShaderNodeOutputMaterial")
    # value from Meshy's colour, contrast pushed
    bw = N("ShaderNodeRGBToBW"); L(tex.outputs["Color"], bw.inputs[0])
    mr = N("ShaderNodeMapRange"); mr.inputs["From Min"].default_value = 0.08; mr.inputs["From Max"].default_value = 0.55
    L(bw.outputs[0], mr.inputs["Value"])
    # AO in the gaps (metres)
    ao = N("ShaderNodeAmbientOcclusion"); ao.inputs["Distance"].default_value = 45.0; ao.samples = 16
    aom = N("ShaderNodeMapRange"); aom.inputs["From Min"].default_value = 0.15; aom.inputs["From Max"].default_value = 0.9
    aom.inputs["To Min"].default_value = 0.0; aom.inputs["To Max"].default_value = 1.0
    L(ao.outputs["AO"], aom.inputs["Value"])
    mul = N("ShaderNodeMath"); mul.operation = "MULTIPLY"
    L(mr.outputs[0], mul.inputs[0]); L(aom.outputs[0], mul.inputs[1])
    # value bias: AO darkens, the plates' faces stay mid-grey
    mix = N("ShaderNodeMath"); mix.operation = "MULTIPLY_ADD"
    L(mul.outputs[0], mix.inputs[0]); mix.inputs[1].default_value = 0.75; mix.inputs[2].default_value = 0.08
    # convex slab edges -> bone (Cycles pointiness on the dense mesh)
    geo = N("ShaderNodeNewGeometry")
    pe = N("ShaderNodeMapRange"); pe.inputs["From Min"].default_value = 0.51; pe.inputs["From Max"].default_value = 0.58
    pe.inputs["To Min"].default_value = 0.0; pe.inputs["To Max"].default_value = 0.45
    L(geo.outputs["Pointiness"], pe.inputs["Value"])
    add = N("ShaderNodeMath"); add.operation = "ADD"; add.use_clamp = True
    L(mix.outputs[0], add.inputs[0]); L(pe.outputs[0], add.inputs[1])
    ramp = N("ShaderNodeValToRGB")
    cr = ramp.color_ramp
    while len(cr.elements) > 1:
        cr.elements.remove(cr.elements[-1])
    cr.elements[0].position = RAMP[0][0]; cr.elements[0].color = (*RAMP[0][1], 1)
    for p, c in RAMP[1:]:
        e = cr.elements.new(p); e.color = (*c, 1)
    L(add.outputs[0], ramp.inputs["Fac"])
    em = N("ShaderNodeEmission"); L(ramp.outputs["Color"], em.inputs["Color"])
    L(em.outputs[0], out.inputs["Surface"])


def bake(hi, lods):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 16
    sc.cycles.device = "CPU"
    img = bpy.data.images.new("hive_spire_naval_albedo", TEX, TEX, alpha=False)
    img.colorspace_settings.name = "sRGB"
    img.generated_color = (*RAMP[2][1], 1)  # empty atlas space = mid grey, so mips never bleed black
    bake_shader_v2(hi, bake_ao_hi(hi, lods))
    for i, o in enumerate(lods):
        mat = bpy.data.materials.new("bake_tmp_" + o.name); mat.use_nodes = True
        t = mat.node_tree.nodes.new("ShaderNodeTexImage"); t.image = img
        mat.node_tree.nodes.active = t
        o.data.materials.clear(); o.data.materials.append(mat)
        bpy.ops.object.select_all(action="DESELECT")
        hi.select_set(True); o.select_set(True)
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.bake(type="EMIT", use_selected_to_active=True, cage_extrusion=[6.0, 12.0, 30.0][i],
                            max_ray_distance=[40.0, 80.0, 160.0][i], margin=16, use_clear=False)
        log("baked", o.name)
    return img


def painterly(img):
    """Flatten the bake into a few soft value bands per hue (PS2-era read), keep the edges crisp."""
    a = np.array(img.pixels[:], dtype=np.float32).reshape(TEX, TEX, 4)
    rgb = a[..., :3]
    # 3x3 box-smooth the noise out of the Cycles bake (cheap, separable)
    k = rgb.copy()
    for ax in (0, 1):
        k = (np.roll(k, 1, ax) + k + np.roll(k, -1, ax)) / 3.0
    lum = k.mean(axis=2, keepdims=True)
    q = np.round(lum * 14.0) / 14.0                      # 14 value bands
    soft = np.clip(lum, 1e-4, None)
    out = k * (0.55 + 0.45 * q / soft)                   # half-way to the banded value: painted, not posterised flat
    a[..., :3] = np.clip(out, 0, 1)
    img.pixels[:] = a.ravel()
    img.update()


def final_material(lods, img):
    mat = bpy.data.materials.new("hive_spire_naval")
    mat.use_nodes = True
    nt = mat.node_tree
    b = nt.nodes.get("Principled BSDF")
    t = nt.nodes.new("ShaderNodeTexImage"); t.image = img
    nt.links.new(t.outputs["Color"], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.62
    b.inputs["Metallic"].default_value = 0.15
    for o in lods:
        o.data.materials.clear(); o.data.materials.append(mat)
    return mat


def export(lods, img):
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    img.file_format = "PNG"
    img.pack()
    bpy.ops.object.select_all(action="DESELECT")
    for o in lods:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_apply=True,
                              export_materials="EXPORT", export_yup=True, export_image_format="AUTO")
    log("exported", OUT)


# ---------------------------------------------------------------- 7. the shape (collision)
def bake_shape(hi, lod0):
    import json
    from mathutils.bvhtree import BVHTree
    dg = bpy.context.evaluated_depsgraph_get()
    vis = BVHTree.FromObject(lod0, dg)
    sol = BVHTree.FromObject(hi, dg)
    W = [v.co.copy() for v in hi.data.vertices]
    H = max(p.z for p in W)
    bands = []
    nb = int(math.ceil(H / DY))
    big = max(math.hypot(p.x, p.y) for p in W) * 2.0 + 50.0
    for b in range(nb):
        z = (b + 0.5) * DY
        near = [p for p in W if abs(p.z - z) < DY * 1.5]
        if not near:
            bands.append([0.0, 0.0] + [0.0] * NANG); continue
        cx = sum(p.x for p in near) / len(near); cy = sum(p.y for p in near) / len(near)
        rs = []
        for k in range(NANG):
            # glTF angle a in (x, z) = Blender direction (cos a, -sin a) in (x, y)
            a = 2.0 * math.pi * k / NANG
            d = Vector((math.cos(a), -math.sin(a), 0.0))
            r = 0.0
            for dz in (-0.35, 0.0, 0.35):  # the band's outermost of three heights
                o = Vector((cx, cy, z + dz * DY)) + d * big
                hit = vis.ray_cast(o, -d, big)
                if hit[0] is not None:
                    r = max(r, big - hit[3])
            rs.append(round(r, 1))
        bands.append([round(cx, 1), round(-cy, 1)] + rs)
    while bands and max(bands[-1][2:]) <= 0.0:
        bands.pop()
    # the core: rays up from under the model through the high-poly; in / out by the faces' facing
    rmax = max(math.hypot(p.x, p.y) for p in W) + CORE_STEP
    n = int(math.ceil(2 * rmax / CORE_STEP)) + 1
    o0 = -(n - 1) * CORE_STEP / 2.0
    core = []
    up = Vector((0, 0, 1))
    for j in range(n):  # glTF z = -Blender y
        gz = o0 + j * CORE_STEP
        for i in range(n):
            gx = o0 + i * CORE_STEP
            p = Vector((gx, -gz, -20.0))
            depth = 0; top = 0.0; started = False
            for _ in range(64):
                hit = sol.ray_cast(p, up, H + 50.0)
                if hit[0] is None:
                    break
                entering = hit[1].z < 0.0
                if not started:
                    if not entering:  # (an open base: already inside)
                        top = hit[0].z
                        break
                    if hit[0].z > 15.0:
                        break  # the first touch is overhead: nothing stands on the ground here
                    started = True
                depth += 1 if entering else -1
                if depth <= 0:
                    top = hit[0].z
                    break
                p = hit[0] + up * 0.05
            core.append(round(max(top, 0.0), 1))
    with open(SHAPE, "w", newline="\n") as f:
        json.dump({"_doc": "Baked by tools/blender/hive_spire_naval.py from the spire's mesh (glTF model space, x and z, metres; "
                   "the origin the base's centre on the ground). bands: one every dy m from the ground up, [cx, cz, r_0 .. r_(n-1)], "
                   "r_k the outermost surface's distance from the band's centre toward angle 2 pi k / n from +x toward +z "
                   "(scripts/hive_spire_shape.gd). core: the solid-from-the-ground height, n x n row-major (z rows) from (o, o) "
                   "every step m (tools/gen_hive.gd).",
                   "dy": DY, "n": NANG, "bands": bands,
                   "core": {"step": CORE_STEP, "n": n, "o": round(o0, 2), "h": core}}, f, separators=(",", ":"))
    log("shape: %d bands, core %dx%d, peak core %.0f m -> %s" % (len(bands), n, n, max(core), SHAPE))


def main():
    hi = load_high()
    lods = [make_lod(hi, i, t) for i, t in enumerate(TRIS)]
    bake_shape(hi, lods[0])
    unwrap(lods)
    img = bake(hi, lods)
    final_material(lods, img)
    export(lods, img)
    for o in lods:
        log(o.name, "tris", tri_count(o))
    src = os.path.join(os.path.dirname(OUT), "src")
    os.makedirs(src, exist_ok=True)
    if not os.path.exists(os.path.join(src, ".gdignore")):
        open(os.path.join(src, ".gdignore"), "w").close()
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(src, "hive_spire_naval.blend"))


if __name__ == "__main__":
    main()
