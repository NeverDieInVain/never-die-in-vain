"""Frog Squad ep1 cutscene kids (2026-10-20): KENTA (~8, cross-legged) and HANA (~4-5, kneeling on her
heels), seated on the floor watching TV. Meshy image-to-3D -> the project's mandatory Blender cleanup.

  blender -b --factory-startup --python tools/blender/fs_kids_clean.py -- [--render PNG] [--only kenta|hana|sit|cower|<name>]

Design authority: docs/art/frog_squad_ep1/family_sheet.png (+ the seated pair in
assets/cutscenes/frog_squad_ep1/s01_livingroom.png). Meshy inputs: docs/gpt/images/kenta-sit-ref-*.png and
hana-sit-ref-*.png; raw GLBs: models-inbox/kenta-sit.glb, models-inbox/hana-sit.glb (Meshy, 30k tris each).

Steps per child:
  1. import; welded (UV seams), loose bits under 2 % of the main piece dropped;
  2. turned to face Blender +Y (Godot -Z after the glTF +Y-up export; as sigmoid.py / ace_meshy_head.py),
     scaled to the seated height (Kenta 0.75 m, Hana 0.60 m), origin on the floor under the middle of where
     they sit (the centre of the floor-contact footprint), the lowest point at z 0;
  3. the feet: Meshy made them flat and bare (no heels) - a floor pass snaps anything within 4 mm of the
     floor flat to z 0 so they sit on the cushion/floor without poking through;
  4. the head (everything above HEAD_FRAC of the height: face, hair, pigtails, neck) kept EXACTLY as Meshy
     made it (the Developer's rule: never decimate a Meshy face); the rest decimated to BODY_TRIS;
  5. Meshy's 2048 albedo re-baked from the raw mesh onto a fresh smart-UV TEX map of the decimated one (the
     collapse pulls Meshy's seam UVs onto other islands: kept UVs gave specks); one matte material (metal 0,
     rough 0.85).
Round 2 (the wall-burst cower poses): kenta_cower / hana_cower from models-inbox/kenta-cower.glb,
hana-cower.glb, scaled to match the sit models (same head size), head kept by a cut + crown radius.
Writes assets/cutscenes/family/<name>.glb (kenta_sit, hana_sit, kenta_cower, hana_cower) and
docs/art/frog_squad_ep1/blender/<name>.blend; with
--render, a review sheet (front / side / behind-3-4 per child, the family-sheet crop beside each row).
"""
import bpy, bmesh, sys, os, math
from mathutils import Vector, Matrix

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
TEX = int(os.environ.get("FS_KIDS_TEX", "1024"))  # albedo size (Meshy's 2048 resampled; the camera sees them small / from behind)
KENTA_CROP, HANA_CROP = (45, 322, 228, 900), (400, 470, 600, 900)
KIDS = {
    # out name: src (models-inbox/<src>.glb); size: h = height m, or match = an earlier entry whose real scale
    #   is copied (the head's size matched: a pose changes the height, not the child); head cut: head_frac
    #   (fraction of the height; above it nothing is decimated) and head_r (horizontal radius, fraction of the
    #   height, round the hair's crown: keeps a raised hand out of the "head"; None = no limit); body tris;
    #   family-sheet crop box (px) for the review sheet
    "kenta_sit": dict(src="kenta-sit", h=0.75, head_frac=0.60, head_r=None, body_tris=4200, crop=KENTA_CROP),
    "hana_sit": dict(src="hana-sit", h=0.60, head_frac=0.62, head_r=None, body_tris=3600, crop=HANA_CROP),
    # round 2 (the wall-burst shot): Hana curled up crying, hands over her ears (kept with the head: they
    # clutch it); Kenta up on his left knee, right arm out sideways as a shield, left hand on the floor
    "kenta_cower": dict(src="kenta-cower", match="kenta_sit", head_frac=0.64, head_r=0.19, body_tris=4800, crop=KENTA_CROP),
    "hana_cower": dict(src="hana-cower", match="hana_sit", head_frac=0.58, head_r=None, body_tris=3600, crop=HANA_CROP),
}


def tris(o):
    return sum(len(p.vertices) - 2 for p in o.data.polygons)


def apply_mods(o):
    bpy.context.view_layer.objects.active = o
    for x in bpy.context.scene.objects:
        x.select_set(x == o)
    for m in list(o.modifiers):
        bpy.ops.object.modifier_apply(modifier=m.name)


def raw_metrics(src):
    """(head-hair RMS radius, height) of a raw Meshy GLB in its own units: the RMS distance of the black-
    textured verts in the top 40 % (hair, brows, eyes: the rigid head) from their centroid. Rotation-free, so
    it compares the head's size across poses (surface area did not: a crumpled dress / hidden folds add area)."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, f"models-inbox/{src}.glb"))
    ob = [o for o in bpy.context.scene.objects if o.type == "MESH"][0]
    me, mw = ob.data, ob.matrix_world
    img = [n.image for m in me.materials for n in m.node_tree.nodes if n.type == "TEX_IMAGE" and n.image][0]
    W, H = img.size
    px = img.pixels[:]
    Z = [(mw @ v.co).z for v in me.vertices]
    z0, z1 = min(Z), max(Z)
    uv = me.uv_layers.active.data
    dark = set()
    for li, lp in enumerate(me.loops):
        if Z[lp.vertex_index] < z1 - 0.4 * (z1 - z0):
            continue
        u, v = uv[li].uv
        i = (min(H - 1, max(0, int(v * H))) * W + min(W - 1, max(0, int(u * W)))) * 4
        if max(px[i:i + 3]) < 0.12:
            dark.add(lp.vertex_index)
    P = [mw @ me.vertices[i].co for i in dark]
    c = sum(P, Vector()) / len(P)
    return math.sqrt(sum((q - c).length_squared for q in P) / len(P)), z1 - z0


def rebake(hi, lo, src_img, name):
    """Meshy's albedo re-baked from the raw mesh (hi, its own UVs) onto the decimated one (lo, a fresh smart-UV
    map, made the only "UVMap"). The collapse decimation pulls UVs across Meshy's atlas seams (faces then
    sample other islands: dark specks, hair-coloured blobs on the dress), so the old UVs are not kept."""
    bpy.context.view_layer.objects.active = lo
    for x in bpy.context.scene.objects:
        x.select_set(x == lo)
    bk = lo.data.uv_layers.new(name="bake")
    lo.data.uv_layers.active = bk
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.004)
    bpy.ops.object.mode_set(mode="OBJECT")
    dst = bpy.data.images.new(name, TEX, TEX, alpha=False)
    m = bpy.data.materials.new("bake_src")
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    t = nt.nodes.new("ShaderNodeTexImage")
    t.image = src_img
    em = nt.nodes.new("ShaderNodeEmission")
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    nt.links.new(t.outputs["Color"], em.inputs["Color"])
    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])
    hi.data.materials.clear()
    hi.data.materials.append(m)
    m2 = bpy.data.materials.new("bake_dst")
    m2.use_nodes = True
    tn = m2.node_tree.nodes.new("ShaderNodeTexImage")
    tn.image = dst
    m2.node_tree.nodes.active = tn
    lo.data.materials.clear()
    lo.data.materials.append(m2)
    for x in bpy.context.scene.objects:
        x.select_set(x in (hi, lo))
    bpy.context.view_layer.objects.active = lo
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 1
    sc.cycles.use_denoising = False
    sc.view_settings.view_transform = "Standard"
    b = sc.render.bake
    b.use_selected_to_active = True
    b.cage_extrusion = 0.006
    b.max_ray_distance = 0.02
    b.margin = 4
    bpy.ops.object.bake(type="EMIT")
    lo.data.uv_layers.remove(lo.data.uv_layers["UVMap"])
    lo.data.uv_layers["bake"].name = "UVMap"
    bpy.data.objects.remove(hi)
    return dst


def clean(name, cfg):
    if "match" in cfg:  # (the same real scale as the matched entry: the same head size in metres)
        ref = KIDS[cfg["match"]]
        r_ref, h_ref = raw_metrics(ref["src"])
        r_own, h_own = raw_metrics(cfg["src"])
        cfg["h"] = h_own * (ref["h"] / h_ref) * (r_ref / r_own)
        print(f"MATCH {name}: head rms {r_own:.4f} vs {ref['src']} {r_ref:.4f} -> height {cfg['h']:.3f} m")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, f"models-inbox/{cfg['src']}.glb"))
    ob = [o for o in bpy.context.scene.objects if o.type == "MESH"][0]
    for o in [o for o in bpy.context.scene.objects if o != ob]:
        bpy.data.objects.remove(o)
    ob.parent = None
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    me = ob.data
    n_raw = tris(ob)
    # 1. weld + drop stray bits
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.0002)
    seen, islands = set(), []
    for f in bm.faces:
        if f in seen:
            continue
        st, isl = [f], []
        seen.add(f)
        while st:
            g = st.pop()
            isl.append(g)
            for e in g.edges:
                for h in e.link_faces:
                    if h not in seen:
                        seen.add(h)
                        st.append(h)
        islands.append(isl)
    islands.sort(key=len, reverse=True)
    drop = [f for isl in islands[1:] if len(isl) < len(islands[0]) * 0.02 for f in isl]
    bmesh.ops.delete(bm, geom=drop, context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(me)
    bm.free()
    # 2. face +Y, real size, origin on the floor under the seat
    vs = [v.co.copy() for v in me.vertices]
    z0, z1 = min(p.z for p in vs), max(p.z for p in vs)
    s = cfg["h"] / (z1 - z0)
    low = [p for p in vs if p.z < z0 + (z1 - z0) * 0.12]  # (the floor-contact footprint: seat, shins, feet)
    cx = (min(p.x for p in low) + max(p.x for p in low)) / 2
    cy = (min(p.y for p in low) + max(p.y for p in low)) / 2
    M = Matrix.Rotation(math.pi, 4, "Z") @ Matrix.Scale(s, 4) @ Matrix.Translation((-cx, -cy, -z0))
    me.transform(M)
    # 3. floor pass: near-floor verts flat on z 0
    snapped = 0
    for v in me.vertices:
        if v.co.z < 0.004:
            v.co.z = 0.0
            snapped += 1
    me.update()
    # 3b. the raw mesh kept aside (the bake source) with Meshy's albedo
    src = [n.image for m in me.materials for n in m.node_tree.nodes if n.type == "TEX_IMAGE" and n.image][0]
    hi = ob.copy()
    hi.data = me.copy()
    bpy.context.scene.collection.objects.link(hi)
    # 4. keep the head, decimate the rest
    cut = cfg["h"] * cfg["head_frac"]
    crown = [v.co for v in me.vertices if v.co.z > cfg["h"] * 0.92]
    hx, hy = sum(c.x for c in crown) / len(crown), sum(c.y for c in crown) / len(crown)
    r2 = (cfg["head_r"] * cfg["h"]) ** 2 if cfg["head_r"] else 1e9

    def is_head(c):
        return c.z >= cut and (c.x - hx) ** 2 + (c.y - hy) ** 2 < r2

    vg = ob.vertex_groups.new(name="body")
    vg.add([v.index for v in me.vertices if not is_head(v.co)], 1.0, "REPLACE")
    n_all = tris(ob)
    n_head = sum(len(p.vertices) - 2 for p in me.polygons if all(is_head(me.vertices[i].co) for i in p.vertices))
    d = ob.modifiers.new("dec", "DECIMATE")
    d.ratio = min(1.0, (n_head + cfg["body_tris"]) / n_all)
    d.vertex_group = "body"
    d.use_collapse_triangulate = True
    apply_mods(ob)
    ob.vertex_groups.clear()
    for v in me.vertices:  # (the collapse can drop a vert a hair under the floor)
        if v.co.z < 0.0:
            v.co.z = 0.0
    # (the head kept exactly: count its triangles again)
    n_head2 = sum(len(p.vertices) - 2 for p in me.polygons if all(is_head(me.vertices[i].co) for i in p.vertices))
    for p in me.polygons:
        p.use_smooth = True
    # 5. texture (re-baked onto fresh UVs) + matte material
    img = rebake(hi, ob, src, f"{name}_albedo")
    img.filepath_raw = os.path.join(ROOT, f"docs/art/frog_squad_ep1/blender/{name}_albedo.png")
    img.file_format = "PNG"
    os.makedirs(os.path.dirname(img.filepath_raw), exist_ok=True)
    img.save()
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.85
    bsdf.inputs["Metallic"].default_value = 0.0
    tn = nt.nodes.new("ShaderNodeTexImage")
    tn.image = img
    nt.links.new(tn.outputs["Color"], bsdf.inputs["Base Color"])
    me.materials.clear()
    me.materials.append(mat)
    ob.name = me.name = name
    vs = [v.co for v in me.vertices]
    mn = Vector([min(p[i] for p in vs) for i in range(3)])
    mx = Vector([max(p[i] for p in vs) for i in range(3)])
    print(f"KID {name}: raw {n_raw} tris -> {tris(ob)} (head kept {n_head} -> {n_head2}); floor-snapped {snapped}; "
          f"size x {mx.x - mn.x:.3f} y(depth) {mx.y - mn.y:.3f} z {mx.z - mn.z:.3f} m; bbox min {tuple(round(c, 3) for c in mn)} max {tuple(round(c, 3) for c in mx)}")
    blend = os.path.join(ROOT, f"docs/art/frog_squad_ep1/blender/{name}.blend")
    bpy.ops.wm.save_as_mainfile(filepath=blend)
    out = os.path.join(ROOT, f"assets/cutscenes/family/{name}.glb")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=False, export_yup=True,
                              export_apply=True, export_image_format="AUTO")
    print("SAVED", out)
    return ob


def render_views(name, prefix):
    """front, side (the child's right), behind-3/4 (the TV-watching camera of s01: behind and to the right)."""
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "STUDIO"
    sc.display.shading.color_type = "TEXTURE"
    sc.display.shading.show_specular_highlight = False
    sc.render.film_transparent = False
    sc.world = sc.world or bpy.data.worlds.new("w")
    sc.world.color = (0.62, 0.62, 0.64)  # (light grey: black hair must read)
    sc.render.resolution_x = sc.render.resolution_y = 512
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.type = "ORTHO"
    vs = [v.co for o in sc.objects if o.type == "MESH" for v in o.data.vertices]
    rad = max(max(math.hypot(v.x, v.y) for v in vs), max(v.z for v in vs) / 2)
    cam.data.ortho_scale = max(0.95, rad * 2.3)  # (the seated pair keep round 1's framing)
    ctr = Vector((0, 0, max(0.36, max(v.z for v in vs) * 0.48)))
    paths = []
    # (the figure faces +Y, its right is +X: front camera at +Y; side at +X; behind-3/4 at -Y, +X, raised)
    for i, (az, el) in enumerate([(0, 5), (90, 5), (145, 22)]):
        a, e = math.radians(az), math.radians(el)
        d = Vector((math.sin(a) * math.cos(e), math.cos(a) * math.cos(e), math.sin(e)))
        cam.location = ctr + d * 4
        cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
        p = f"{prefix}_{name}_{i}.png"
        sc.render.filepath = p
        bpy.ops.render.render(write_still=True)
        paths.append(p)
    return paths


def main():
    only = ARGS[ARGS.index("--only") + 1] if "--only" in ARGS else None
    render = os.path.abspath(ARGS[ARGS.index("--render") + 1]) if "--render" in ARGS else None
    shots = {}
    for name, cfg in KIDS.items():
        if only and only not in name:
            continue
        clean(name, cfg)
        if render:
            shots[name] = render_views(name, os.path.splitext(render)[0] + "_tmp")
    if render and shots:
        sheet(render, shots)


def sheet(path, shots):
    """One row per child: the family-sheet crop, then front / side / behind-3/4 (labelled)."""
    fam = bpy.data.images.load(os.path.join(ROOT, "docs/art/frog_squad_ep1/family_sheet.png"))
    FW, FH = fam.size
    fpx = list(fam.pixels)
    T = 512
    rows = [n for n in KIDS if n in shots]
    W, H = T * 4, T * len(rows)
    out = [1.0] * (W * H * 4)

    def put(src_px, sw, sh, ox, oy, box=None):
        x0, y0, x1, y1 = box if box else (0, 0, sw, sh)  # box in top-left image coords
        bw, bh = x1 - x0, y1 - y0
        k = min(T / bw, T / bh)
        for yy in range(T):
            for xx in range(T):
                sx = x0 + (xx - (T - bw * k) / 2) / k
                sy = y0 + ((T - 1 - yy) - (T - bh * k) / 2) / k
                if not (x0 <= sx < x1 and y0 <= sy < y1):
                    continue
                si = (int(sh - 1 - sy) * sw + int(sx)) * 4
                di = ((oy + yy) * W + ox + xx) * 4
                out[di:di + 4] = src_px[si:si + 4]

    for r, name in enumerate(rows):
        oy = (len(rows) - 1 - r) * T
        put(fpx, FW, FH, 0, oy, KIDS[name]["crop"])
        for i, p in enumerate(shots[name]):
            im = bpy.data.images.load(p)
            put(list(im.pixels), im.size[0], im.size[1], T * (i + 1), oy)
            bpy.data.images.remove(im)
            os.remove(p)
    img = bpy.data.images.new("sheet", W, H)
    img.pixels = out
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    print("SHEET", path)


main()
