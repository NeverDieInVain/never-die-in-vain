"""The concept pilots' Meshy heads for the gel suit ("meshy_gel_full"). docs/pilot_hybrid.md.

blender -b --python tools/blender/meshy_gel_head.py -- <female|male>

Takes the hybrid's Meshy head (assets/pilots/meshy_<sex>.glb: objects head / head_far, its face, hair,
ear units and the concept suit's high collar round its neck, in the hybrid's head pivot space) and
seats it on the gel body's neck seal (assets/pilots/meshy_gel_<sex>.json "seal", from meshy_pilot.py):
  0. (EARS=off only, parked) the ear units off: ears_off; it leaves broken cheeks, so the heads keep their units until they are regenerated;
  1. the collar off (its navy and blue faces under the jaw: the gel suit ends at the neckline);
  2. a neck: a skin tube from inside the jaw down through the seal (its UVs all on a skin texel of
     the head's own texture, the face's skin tone; the same material); its top hidden in the head,
     its foot inside the torso under the seal's cap: no gap, nothing shows through;
  3. scaled HEAD_S (the gel figure's slimmer build) about the chin and placed with the chin NECK_SHOW
     over the seal, centred over the head pivot as our procedural neck is.
Writes assets/pilots/meshy_gel_<sex>_head.glb (head, head_far; no material: the game puts the
hybrid's head material on it, assets/pilots/meshy_<sex>_meshy_head.png, so no second copy of the
texture), in the gel body's head pivot space.
"""
import bpy, bmesh, sys, os, json, math, colorsys
import numpy as np
from mathutils import Vector

SEX = sys.argv[sys.argv.index("--") + 1:][0]
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
HEAD_S = {"female": 0.94, "male": 0.94}[SEX]
CHIN = {"female": 0.068, "male": 0.058}[SEX]  # m: the chin's height in the hybrid head's space (read off ortho renders)
NECK_SHOW = {"female": 0.02, "male": 0.04}[SEX]  # m: the chin over the seal rim's centre (about 5.5 cm of neck at the front)
NECK_R = {"female": 0.038, "male": 0.045}[SEX]  # m, before HEAD_S
COLLAR_Z = {"female": 0.095, "male": 0.062}[SEX]  # m (the hybrid head's space): the collar only under this (the ear units, his jaw over it)

seal = json.load(open(os.path.join(ROOT, "assets/pilots/meshy_gel_%s.json" % SEX)))["seal"]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, "assets/pilots/meshy_%s.glb" % SEX))
img = None
for m in bpy.data.materials:
    if m.node_tree:
        for n in m.node_tree.nodes:
            if n.type == "TEX_IMAGE" and "head" in n.image.name:
                img = n.image
W, H = img.size
PX = np.array(img.pixels[:], dtype=np.float32).reshape(H, W, 4)


def colour(bm, f, uvl):
    uv = sum((l[uvl].uv for l in f.loops), Vector((0, 0))) / len(f.loops)
    c = PX[min(H - 1, int(uv.y * H)), min(W - 1, int(uv.x * W)), :3]
    return colorsys.rgb_to_hsv(*[float(x) for x in c]), uv


def is_collar(hsv):
    h, s, v = hsv
    return 0.55 < h < 0.75 and (v < 0.35 or s > 0.6)


def is_skin(hsv):
    h, s, v = hsv
    return v > 0.72 and 0.08 < s < 0.3 and (h < 0.1 or h > 0.97)


def is_ear(hsv):
    """The ear units' colours: their blue panel and dark navy / gunmetal shell (never the hair's red or
    brown, the skin, the eyes' amber)."""
    h, s, v = hsv
    blue = 0.52 < h < 0.75 and s > 0.3 and v > 0.12
    navy = (0.5 < h < 0.8 and v < 0.5 and s > 0.12) or (s < 0.22 and v < 0.42)
    return blue or navy


EAR_X = 0.05  # m off the head's centre line (hybrid head space): the ear units sit outside this


def is_blue(hsv):
    h, s, v = hsv
    return 0.54 < h < 0.72 and s > 0.45 and v > 0.25


def ears_off(bm, uvl, face_uv):
    """0. The ear units off (the Developer 2026-10-19: no headgear on the in-game heads). The mesh welded
    (glTF split it at every UV seam; positions unchanged), each unit found from its clear blue panel
    (seeds out to the side), grown over the connected faces in the units' colours (blue, navy,
    gunmetal) within its own reach, so the hair's dark shading elsewhere is never touched; then laid flat
    onto the side of the head and relaxed with the cheek round it, in the face's skin (below)."""
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-6)
    info = {}
    for f in bm.faces:
        c = f.calc_center_median()
        hsv, uv = colour(bm, f, uvl)
        info[f] = (c, hsv)
    # the hair's own colour: the crown's faces (median hue, saturation)
    crown = sorted((hsv for c, hsv in info.values() if c.z > 0.22), key=lambda t: t[2])
    hh, hs, hv = crown[len(crown) // 2]

    def hair_like(hsv):
        h, s_, v = hsv
        dh = min(abs(h - hh), 1.0 - abs(h - hh))
        return dh < 0.07 and s_ > hs * 0.45

    def skin_like(hsv):
        h, s_, v = hsv
        return (h < 0.13 or h > 0.94) and 0.04 < s_ < 0.45 and v > 0.45

    kill = set()
    for side in (1.0, -1.0):
        seeds = [f for f, (c, hsv) in info.items() if c.x * side > EAR_X and c.z > COLLAR_Z and is_blue(hsv)]
        if not seeds:
            continue
        cen = sum((info[f][0] for f in seeds), Vector()) / len(seeds)
        reach = max((info[f][0] - cen).length for f in seeds) + EAR_PAD
        grow, st = set(seeds), list(seeds)
        while st:
            f = st.pop()
            for e in f.edges:
                for g in e.link_faces:
                    if g in grow:
                        continue
                    c, hsv = info[g]
                    if c.z > COLLAR_Z and (c - cen).length < reach and is_ear(hsv):
                        grow.add(g)
                        st.append(g)
        # and whatever else is there that's neither the hair nor the face's skin (the unit's dark shell,
        # its fittings), out to the side of the eyes
        for f, (c, hsv) in info.items():
            if c.z > COLLAR_Z and abs(c.x) > EAR_EYES_X and c.x * side > 0 and (c - cen).length < reach + 0.03 and not hair_like(hsv) and not skin_like(hsv):
                grow.add(f)
        kill |= grow
        print("GELHEAD ear unit %s: %d seed faces, centre (%.3f, %.3f, %.3f), reach %.3f, %d faces" % (
            "L" if side > 0 else "R", len(seeds), cen.x, cen.y, cen.z, reach, len(grow)))
    # stray flecks of the units' blue anywhere out past the eyes go too
    kill |= {f for f, (c, hsv) in info.items() if c.z > COLLAR_Z and abs(c.x) > EAR_EYES_X and is_blue(hsv)}
    keep = [f for f in info if f not in kill]
    near_keep = [g for g in keep if any((info[g][0] - info[f][0]).length < 0.03 for f in list(kill)[::5])]

    # Meshy fused the units into the cheek: there's no head under them, so deleting them leaves holes
    # with ragged rims. Instead each unit is laid flat onto the head: seen from its side the head is a
    # height field, |x| = F(y, z), a quadratic F fitted (least squares) to the skin round the unit;
    # every vertex of the unit's own (not shared with the face or hair) is put on F, CAP_SINK under it,
    # and relaxed over it, then relaxed again together with the cheek's skin round it (EAR_RELAX_R) into
    # one surface; the faces that fold over (turned in once flattened) go; all of it painted in the
    # face's skin. The hair, the eyes and everything else never move.
    skin_pool = [g for g in near_keep if skin_like(info[g][1])]
    uv_skin = Vector(face_uv)  # (the face's own mid skin tone, the neck's texel: the cheek's, not the ear's pink)
    drop = set()
    nflat = 0
    for side in (1.0, -1.0):
        ks = [f for f in kill if info[f][0].x * side > 0]
        if not ks or uv_skin is None:
            drop |= set(ks)
            continue
        own = [v for v in {v for f in ks for v in f.verts} if all(g in kill for g in v.link_faces)]
        ys = [v.co.y for v in own] or [0.0]
        zs = [v.co.z for v in own] or [0.0]
        pts = [v.co.copy() for g in skin_pool if info[g][0].x * side > 0 for v in g.verts
               if min(ys) - 0.025 < v.co.y < max(ys) + 0.025 and min(zs) - 0.025 < v.co.z < max(zs) + 0.025
               and abs(v.co.x) > EAR_FIT_X]  # (the side of the head only: the face's front curves away)
        if len(pts) < 12:
            drop |= set(ks)
            continue
        A = np.array([[1.0, p_.y, p_.z, p_.y * p_.y, p_.y * p_.z, p_.z * p_.z] for p_ in pts])
        xs_ = np.array([p_.x * side for p_ in pts])
        coef = np.linalg.lstsq(A, xs_, rcond=None)[0]
        rms = float(np.sqrt(np.mean((A @ coef - xs_) ** 2)))

        def put(v):
            y_, z_ = v.co.y, v.co.z
            v.co.x = side * (float(coef @ np.array([1.0, y_, z_, y_ * y_, y_ * z_, z_ * z_])) - CAP_SINK)

        for v in own:
            put(v)
        for _ in range(8):
            bmesh.ops.smooth_vert(bm, verts=own, factor=0.6, use_axis_x=False, use_axis_y=True, use_axis_z=True)
            for v in own:
                put(v)
        # then the cheek round it relaxed together with it into one smooth surface: the unit's vertices and
        # the face's skin vertices within EAR_RELAX_R of them (out past the eyes; never the hair's), the
        # vertices beyond fixed, so it meets the face with no seam or crease
        ownset = set(own)
        skin_near = [v for v in bm.verts if v not in ownset and abs(v.co.x) > EAR_EYES_X - 0.005 and v.co.x * side > 0
                     and v.link_faces and all(g in kill or (g in info and skin_like(info[g][1])) for g in v.link_faces)
                     and min((v.co - o.co).length for o in own) < EAR_RELAX_R]
        relax = own + skin_near
        for _ in range(EAR_RELAX_N):
            bmesh.ops.smooth_vert(bm, verts=relax, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
        for f in ks:
            f.normal_update()
            if f.normal.x * side < 0.05:
                drop.add(f)  # (folded over: turned in)
            else:
                f.smooth = True
                for l in f.loops:
                    l[uvl].uv = uv_skin
        nflat += len(ks)
        print("GELHEAD ear unit %s laid flat: %d faces, %d vertices on F (fit %d skin points, rms %.4f m)" % (
            "L" if side > 0 else "R", len(ks), len(own), len(pts), rms))
    # the folds go; any hole that leaves is closed with the skin texel (small: inside the flattened unit)
    cut = set()
    for f in drop:
        for e in f.edges:
            if any(g not in drop for g in e.link_faces):
                cut.add(e)
    bmesh.ops.delete(bm, geom=list(drop), context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bnd = [e for e in cut if e.is_valid and e.is_boundary]
    res = bmesh.ops.holes_fill(bm, edges=bnd, sides=8)
    for f in res["faces"]:
        f.smooth = True
        for l in f.loops:
            l[uvl].uv = uv_skin if uv_skin is not None else l[uvl].uv
    left = sum(1 for e in bm.edges if e.is_boundary and abs((e.verts[0].co.x + e.verts[1].co.x) / 2) > EAR_EYES_X and
               (e.verts[0].co.z + e.verts[1].co.z) / 2 > COLLAR_Z)
    print("GELHEAD ear units off: %d faces laid flat, %d folded faces dropped, %d small holes closed, %d open edges left at the sides" % (
        nflat, len(drop), len(res["faces"]), left))


CAP_SINK = 0.0012  # m: the flattened unit just under the fitted side of the head
EAR_FIT_X = 0.05  # m: the skin fitted for the head's side lies out past this
EAR_RELAX_R = 0.03  # m: the cheek round the unit relaxed with it
EAR_RELAX_N = 60
EAR_PAD = 0.012  # m: past the blue panel's furthest seed, the unit's shell
EAR_EYES_X = 0.062  # m: the eyes (and their dark lashes) lie inside this


REF = None


def build(name, sides):
    ob = bpy.data.objects[name]
    me = ob.data
    bm = bmesh.new()
    bm.from_mesh(me)
    uvl = bm.loops.layers.uv.active
    # 1. the collar off (and what's left hanging under the jaw)
    kill, cpts = [], []
    skin = []
    for f in bm.faces:
        c = f.calc_center_median()
        hsv, uv = colour(bm, f, uvl)
        if c.z < COLLAR_Z and is_collar(hsv):
            kill.append(f)
            cpts.append(c)
        elif is_skin(hsv) and c.y > 0.0:  # (the face's front: +Y in Blender is the figure's front)
            skin.append((c.z, uv, c.y, hsv[2]))
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    # small islands left under the jaw (collar fringe of other colours) go too
    bm.faces.index_update()
    seen = set()
    drop = []
    for f0 in bm.faces:
        if f0.index in seen:
            continue
        isl, st = [], [f0]
        seen.add(f0.index)
        while st:
            f = st.pop()
            isl.append(f)
            for e in f.edges:
                for g in e.link_faces:
                    if g.index not in seen:
                        seen.add(g.index)
                        st.append(g)
        if len(isl) < 30 and max(f.calc_center_median().z for f in isl) < COLLAR_Z:
            drop += isl
    bmesh.ops.delete(bm, geom=drop, context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    # the neck's axis: the collar's centre; the chin: the lowest front skin
    # (measured on the near head, kept for the far one: both LODs placed the same)
    global REF
    if REF is None:
        ay = sum(c.y for c in cpts) / len(cpts)
        REF = (Vector((0.0, ay, 0.0)), CHIN)
    ax, chin = REF
    # the skin texel: the face's middle tone (the lower face's front, the median brightness)
    mid = sorted((t for t in skin if chin + 0.01 < t[0] < chin + 0.05 and t[2] > ax.y + 0.03), key=lambda t: t[3])
    suv = mid[len(mid) // 2][1] if mid else skin[0][1]
    # 0. (after the collar, so the neck's axis, chin and skin texel are measured as before)
    if os.environ.get("EARS", "") == "off":  # (EARS=off: the scripted removal; PARKED, it leaves broken cheeks: the heads get regenerated from a no-headgear Meshy source instead)
        ears_off(bm, uvl, suv)  # (suv: the face's own skin texel, as the neck's)
    # 2. the neck: a capped-free tube (its ends hidden), all its UVs on the skin texel
    top, bot = chin + 0.012, chin - 0.20
    ring_t = [bm.verts.new((ax.x + NECK_R * 0.8 * math.cos(a), ax.y + NECK_R * 0.8 * math.sin(a), top)) for a in
              (2 * math.pi * i / sides for i in range(sides))]
    ring_b = [bm.verts.new((ax.x + NECK_R * 1.05 * math.cos(a), ax.y + NECK_R * 1.05 * math.sin(a), bot)) for a in
              (2 * math.pi * i / sides for i in range(sides))]
    for i in range(sides):
        j = (i + 1) % sides
        f = bm.faces.new((ring_b[i], ring_b[j], ring_t[j], ring_t[i]))
        for l in f.loops:
            l[uvl].uv = suv
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    # 3. scale about the chin, the chin NECK_SHOW over the seal, over the head pivot (Blender: game
    # (x, y, z) -> (x, -z, y))
    sy = seal["c"][1]
    A = Vector((ax.x, ax.y, chin))
    B = Vector((0.0, -0.008, sy + NECK_SHOW))
    for v in bm.verts:
        v.co = (v.co - A) * HEAD_S + B
    bm.normal_update()
    bm.to_mesh(me)
    bm.free()
    me.materials.clear()
    for p in me.polygons:
        p.use_smooth = True
    me.calc_loop_triangles()
    print("GELHEAD %s: %d tris, chin %.3f, axis (%.3f, %.3f), collar faces %d, skin texel %s" % (name, len(me.loop_triangles), chin, ax.x, ax.y, len(cpts), tuple(round(x, 3) for x in suv)))
    return ob


keep = [build("head", 14), build("head_far", 6)]
for o in list(bpy.context.scene.objects):
    if o not in keep:
        bpy.data.objects.remove(o)
for o in keep:
    o.select_set(True)
out = os.path.join(ROOT, "assets/pilots/meshy_gel_%s_head.glb" % SEX)
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=True, export_yup=True, export_materials="NONE")
print("GELHEAD wrote", out)
