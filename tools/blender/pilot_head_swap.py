"""One pilot's head on another pilot's body (2026-10-27, the Developer: "swap them [Kagari and Tsukikage], see if you can
match their skin colors to their heads"): the trial of one body per uniform + one head per pilot.

Both inputs are rigged GLBs off the master sheet (tools/blender/kagari_meshy_rig.py), so they share the Quaternius
skeleton and the neck sits at the same height on both:
  * the HEAD piece: the head model's vertices above the neck cut, plus its long hair below the cut (hair-coloured
    texels behind the body's mid-plane; Tsukikage's hair hangs down her back as part of her one mesh), skin weights kept;
  * the BODY piece: the body model's vertices below the cut, its own long hair pressed flat onto its back and repainted
    with the garment around it (flatten_hair);
  * the body's skin (hands, arms, neck) recoloured to the head's skin tone: texels near the body's sampled skin colour
    are shifted by (head skin - body skin);
  * both pieces on the BODY's armature (the head model's own armature dropped), exported as one GLB.

    blender -b -P tools/blender/pilot_head_swap.py -- <body_rigged.glb> <head_rigged.glb> <out.glb>
"""
import sys
import time
import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

S = 0.944 / 0.593          # (kagari_meshy_rig.S: the rigged models are at the pack's size)
NECK_Z = 0.855 * S         # the cut (kagari_meshy_rig.NECK_Z)
HAIR_V = 0.62              # long hair below the cut: texel value over this and saturation under HAIR_S, behind y = 0
HAIR_S = 0.22
COLLAR_Z = 0.92 * S         # up to here (under the eyes), dark (value under COLLAR_V) head-piece vertices are collar
COLLAR_V = 0.32
NECK_LOW_Z = 0.79 * S      # the head piece's bare neck reaches down to here
BODY_NECK_Z = 0.89 * S     # the body keeps its own neck up to here (unsaturated texels: skin, a collar; never its hair)
BODY_NECK_S = 0.55
NECK_CUT = 0.006           # m: --neck-cut slices the head's neck this far below the collar fabric's top
FACE_CUT = 0.022           # m: --face-chin keeps the head's neck down to this far inside the body's stump (as --seat)
SEAT_SINK = 0.022          # m: --seat puts the head's neck bottom this far inside the stump (measured: Kagari 0.022, medium 0.024)
NECK_SINK = 0.02          # m: an extended neck reaches this far down inside the body's stump
HAIR_GROW = 12            # rings the hair selection grows along the mesh
HAIR_CHROMA = 0.06       # chromaticity distance from the crown's hue that still counts as hair (coloured hair)
HAIR_TOL = 0.16           # RGB distance from the crown's colour that still counts as hair
HAIR_MIN = 300             # fewer such vertices than this is not long hair (a light patch on a garment)
SKIN_TOL = 0.11            # body texels within this RGB distance of its skin colour are recoloured


def load(path, tag):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    for o in new:
        if o.type == "MESH" and o.parent is None:  # (a stray leftover of the pack's import)
            bpy.data.objects.remove(o, do_unlink=True)
    new = [o for o in bpy.data.objects if o not in before]
    arm = next(o for o in new if o.type == "ARMATURE")
    me = next(o for o in new if o.type == "MESH")
    me.name, arm.name = tag + "_mesh", tag + "_arm"
    return arm, me


def texture(me):
    img = next(n.image for n in me.data.materials[0].node_tree.nodes if n.type == "TEX_IMAGE")
    w, h = img.size
    px = np.empty(w * h * 4, np.float32)
    img.pixels.foreach_get(px)
    return img, px.reshape(h, w, 4)


def sample(px, uv):
    h, w = px.shape[:2]
    return px[min(h - 1, max(0, int(uv[1] * h))), min(w - 1, max(0, int(uv[0] * w))), :3]


def vertex_colours(me, px):
    """Each vertex's texel colour (the first loop's UV)."""
    uv = me.data.uv_layers.active.data
    col = np.zeros((len(me.data.vertices), 3), np.float32)
    seen = np.zeros(len(me.data.vertices), bool)
    for lp in me.data.loops:
        if not seen[lp.vertex_index]:
            col[lp.vertex_index] = sample(px, uv[lp.index].uv)
            seen[lp.vertex_index] = True
    return col


def long_hair(me, col):
    """Below-the-cut vertices that are hair: the crown's HUE (chromaticity, so the darker shaded hair down the back
    still counts; matching the crown's exact colour lost the long hair's back, 2026-10-28), not too dark, between the
    hips and the cut. In front of the body only the side locks count (a white T-shirt is close to silver hair)."""
    pts = [me.matrix_world @ v.co for v in me.data.vertices]
    top = max(p.z for p in pts)
    chrom = col / np.maximum(col.sum(axis=1, keepdims=True), 1e-4)
    crown = np.median(np.array([col[i] for i, p in enumerate(pts) if p.z > top - 0.04 * S]), axis=0)
    c_chrom = crown / max(float(crown.sum()), 1e-4)
    if crown[0] > 0.45 and crown[0] > crown[1] > crown[2] and crown[1] > 0.5 * crown[0]:
        return set()  # (a BALD head: the crown is skin, there is no long hair; skin would read as "hair", 2026-10-28)
    grey = float(crown.max() - crown.min()) < 0.12  # (silver / black hair: no hue to go by, so the colour itself)
    if grey:
        ok = np.linalg.norm(col - crown, axis=1) < HAIR_TOL
    else:
        ok = (np.linalg.norm(chrom - c_chrom, axis=1) < HAIR_CHROMA) & (col.max(axis=1) > 0.03)
    zone = lambda p: 0.5 * S < p.z <= NECK_Z and (p.y > -0.01 * S or abs(p.x) > 0.07 * S)
    hair = {i for i, p in enumerate(pts) if zone(p) and ok[i]}
    # grown through the mesh: a strand's shadowed or badly baked texels still belong to it if they touch it and are
    # loosely the hair's hue (whole strands come along, not a lace of the lit ones)
    loose = (np.linalg.norm(chrom - c_chrom, axis=1) < HAIR_CHROMA * 2.2) if not grey else ok
    nbr = {}
    for e in me.data.edges:
        a, b = e.vertices
        nbr.setdefault(a, []).append(b)
        nbr.setdefault(b, []).append(a)
    front = set(hair)
    for _ in range(HAIR_GROW):
        front = {j for i in front for j in nbr.get(i, ()) if j not in hair and loose[j] and zone(pts[j])}
        if not front:
            break
        hair |= front
    return hair


def skin_colour(me, col, region):
    """The median texel colour of the vertices in `region` (a test on world positions) that look like skin."""
    picks = []
    for v in me.data.vertices:
        p = me.matrix_world @ v.co
        c = col[v.index]
        if region(p) and c[0] > c[1] > c[2] and c[0] > 0.35:
            picks.append(c)
    return np.median(np.array(picks), axis=0) if picks else None


def keep_only(me, keep):
    bm = bmesh.new()
    bm.from_mesh(me.data)
    bm.verts.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.index not in keep], context="VERTS")
    bm.to_mesh(me.data)
    bm.free()


def flatten_hair(me, hair):
    """The body's own long hair, pressed flat onto its back and repainted: each hair vertex moves onto the nearest
    garment vertex behind the body (in x and height) and takes its UV, so it wears the jacket / trousers it covered.
    (Deleting the hair and filling the hole cut faces through the torso, 2026-10-27.)"""
    from mathutils.kdtree import KDTree
    mw = me.matrix_world
    first = {}
    for lp in me.data.loops:
        first.setdefault(lp.vertex_index, lp.index)
    others = [v for v in me.data.vertices if v.index not in hair and v.index in first and (mw @ v.co).y > 0.0]
    kd = KDTree(len(others))
    for i, v in enumerate(others):
        p = mw @ v.co
        kd.insert(Vector((p.x, 0.0, p.z)), i)
    kd.balance()
    uv = me.data.uv_layers.active.data
    moved = 0
    for lp in me.data.loops:
        if lp.vertex_index not in hair:
            continue
        v = me.data.vertices[lp.vertex_index]
        p = mw @ v.co
        _, j, _ = kd.find(Vector((p.x, 0.0, p.z)))
        n = others[j]
        uv[lp.index].uv = uv[first[n.index]].uv
    inv = mw.inverted()
    for i in hair:
        v = me.data.vertices[i]
        p = mw @ v.co
        _, j, _ = kd.find(Vector((p.x, 0.0, p.z)))
        q = mw @ others[j].co
        v.co = inv @ Vector((p.x, min(p.y, q.y + 0.004), p.z))
        moved += 1
    return moved


def eye_z(me, col):
    """The eye line: the median height of the irises (saturated, non-hair texels on the face front). The RECIPE's
    --chin placement (docs/art/pilots/PILOT_MODEL_PIPELINE.md: "its eyes sit at Kagari's eye height"): frozen."""
    pts = [me.matrix_world @ v.co for v in me.data.vertices]
    mx, mn = col.max(axis=1), col.min(axis=1)
    sat = (mx - mn) / np.maximum(mx, 1e-4)
    zs = sorted(p.z for i, p in enumerate(pts) if abs(p.x) < 0.07 * S and p.y < 0 and p.z > 0.82 * S
                and sat[i] > 0.5 and mx[i] > 0.3 and not (col[i][0] > 0.4 and col[i][1] < 0.45 * col[i][0]))
    return zs[len(zs) // 2] if zs else None


def chin_z(me, col):
    """The chin: the lowest skin texel of the face's front (used only to find the collar band under it in --parts
    mode; NOT for placement)."""
    pts = [me.matrix_world @ v.co for v in me.data.vertices]
    sk = [p for i, p in enumerate(pts) if abs(p.x) < 0.03 * S and 0.80 * S < p.z < 1.0 * S
          and col[i][0] > 0.45 and col[i][0] > col[i][1] > col[i][2] and col[i][1] > 0.5 * col[i][0]]
    if not sk:
        return None
    nose = min(p.y for p in sk)
    face = [p.z for p in sk if p.y < nose + 0.035 * S]
    return min(face) if face else None


def recolour_skin(img, px, src, dst):
    d = np.linalg.norm(px[:, :, :3] - src, axis=2)
    mask = d < SKIN_TOL
    px[:, :, :3][mask] = np.clip(px[:, :, :3][mask] + (dst - src), 0, 1)
    img.pixels.foreach_set(px.ravel())
    img.update()
    img.pack()
    return int(mask.sum())


T0 = time.time()


def lap(what):
    print("LAP %-10s %.1f s" % (what, time.time() - T0), flush=True)


args = sys.argv[sys.argv.index("--") + 1:]
body_path, head_path, out = args[:3]
bpy.ops.wm.read_factory_settings(use_empty=True)
b_arm, b_me = load(body_path, "body")
h_arm, h_me = load(head_path, "head")
b_img, b_px = texture(b_me)
h_img, h_px = texture(h_me)
b_col, h_col = vertex_colours(b_me, b_px), vertex_colours(h_me, h_px)
lap("colours")

# skin tones: the body's from its forearms and hands, the head's from its face (cheeks, under the eyes)
arms = lambda p: abs(p.x) > 0.15 * S and 0.47 * S < p.z < 0.66 * S
face = lambda p: abs(p.x) < 0.045 * S and 0.87 * S < p.z < 0.915 * S and p.y < -0.035 * S
b_skin, h_skin = skin_colour(b_me, b_col, arms), skin_colour(h_me, h_col, face)
# (a VRoid head has many materials, and texture() reads only the first, its mouth: the "skin" came out red and the
# tank-top body's arms went salmon, 2026-10-28. Its skin is the median of its Face SKIN texture's skin texels.)
if "--vroid-head" in args:
    fm = next((m for m in h_me.data.materials if m is not None and "Face" in m.name and "SKIN" in m.name), None)
    fi = next((n.image for n in fm.node_tree.nodes if n.type == "TEX_IMAGE" and n.image is not None), None) if fm else None
    if fi is not None:
        fp = np.empty(fi.size[0] * fi.size[1] * 4, np.float32)
        fi.pixels.foreach_get(fp)
        fp = fp.reshape(-1, 4)
        ok = (fp[:, 3] > 0.9) & (fp[:, 0] > 0.5) & (fp[:, 0] > fp[:, 1]) & (fp[:, 1] > fp[:, 2])
        h_skin = np.median(fp[ok, :3], axis=0) if ok.any() else None
print("SKIN body", b_skin, "head", h_skin)
lap("skin")

h_hair = long_hair(h_me, h_col)
b_hair = long_hair(b_me, b_col)
h_hair = h_hair if len(h_hair) >= HAIR_MIN else set()
b_hair = b_hair if len(b_hair) >= HAIR_MIN and "--body-hair" in args else set()  # (only a body made WITH long hair:
# a headless uniform body has none, and light armour on its back would read as hair)
lap("hair")
# (a high collar rises over the cut: its dark texels near the neck stay with the body, not the head piece)
collar = {v.index for v in h_me.data.vertices if (h_me.matrix_world @ v.co).z < COLLAR_Z and h_col[v.index].max() < COLLAR_V}
# (and the head's own bare neck below the cut: skin-coloured texels near the centre line, down to NECK_LOW_Z; a pilot
# with a long neck on a body with a high collar otherwise shows a gap between chin and collar)
neck = set()
if h_skin is not None:
    for v in h_me.data.vertices:
        p = h_me.matrix_world @ v.co
        if NECK_LOW_Z < p.z <= NECK_Z and abs(p.x) < 0.055 * S and np.linalg.norm(h_col[v.index] - h_skin) < 0.18:
            neck.add(v.index)
# (bare shoulders rise over the cut at the sides: below the jaw, only the neck's width and the hair stay with the head)
flaps = {v.index for v in h_me.data.vertices if (h_me.matrix_world @ v.co).z < 0.9 * S
         and abs((h_me.matrix_world @ v.co).x) > 0.06 * S} - h_hair
# --parts=<exploded.fbx>: the head's own model split into parts by Meshy (the Developer's "exploded" export, same
# model): the head piece is exactly the vertices nearest its head and hair parts (the top parts), so the seam is
# the head part's own neck edge and every strand of hair comes along: no colour guessing (2026-10-28)
parts_path = next((a[8:] for a in args if a.startswith("--parts=")), None)
if parts_path:
    from mathutils.kdtree import KDTree
    before = set(bpy.data.objects)
    (bpy.ops.import_scene.fbx if parts_path.lower().endswith(".fbx") else bpy.ops.import_scene.gltf)(filepath=parts_path)
    parts = [o for o in bpy.data.objects if o not in before and o.type == "MESH"]
    pp = {o: [o.matrix_world @ v.co for v in o.data.vertices] for o in parts}
    allp = [p for ps in pp.values() for p in ps]
    hp = [h_me.matrix_world @ v.co for v in h_me.data.vertices]
    def box(ps):
        return (Vector((min(p.x for p in ps), min(p.y for p in ps), min(p.z for p in ps))),
                Vector((max(p.x for p in ps), max(p.y for p in ps), max(p.z for p in ps))))
    plo, phi = box(allp)
    hlo, hhi = box(hp)
    k = (hhi.z - hlo.z) / (phi.z - plo.z)
    fit = lambda p: Vector(((p.x - (plo.x + phi.x) / 2) * k + (hlo.x + hhi.x) / 2,
                            (p.y - (plo.y + phi.y) / 2) * k + (hlo.y + hhi.y) / 2, (p.z - plo.z) * k + hlo.z))
    H = phi.z - plo.z
    top = [o for o in parts if sum(p.z for p in pp[o]) / len(pp[o]) > plo.z + 0.78 * H]
    print("PARTS head/hair:", [o.name for o in top], "of", len(parts))
    def tree(objs):
        pts = [fit(p) for o in objs for p in pp[o][::3]]
        kd = KDTree(len(pts))
        for i, p in enumerate(pts):
            kd.insert(p, i)
        kd.balance()
        return kd
    kd_head, kd_rest = tree(top), tree([o for o in parts if o not in top])
    keep = {i for i, p in enumerate(hp) if kd_head.find(p)[2] < kd_rest.find(p)[2]}
    # (the head part's neck ends in a ring of the figure's own collar, a black band on the new body's neck: dropped,
    # the head's skin then meets the body's own neck stump)
    cz0 = chin_z(h_me, h_col)
    # below the chin the HEAD part keeps only skin (its collar scrap goes, whatever its shade); the HAIR part (the top
    # part reaching lowest) keeps everything
    hair_part = min(top, key=lambda o: min(p.z for p in pp[o]))
    kd_hair = tree([hair_part])
    kd_face = tree([o for o in top if o is not hair_part])
    is_sk0 = lambda c: c[0] > 0.45 and c[0] > c[1] > c[2] and c[1] > 0.5 * c[0]
    band = {i for i in keep if cz0 is not None and hp[i].z < cz0 + 0.004 and not is_sk0(h_col[i])
            and (kd_face.find(hp[i])[2] < kd_hair.find(hp[i])[2] or h_col[i].max() < 0.2)}  # (near-black is never hair)
    keep -= band
    print("COLLAR band vertices dropped", len(band))
    for o in parts:
        bpy.data.objects.remove(o, do_unlink=True)
    keep_only(h_me, keep)
    print("HEAD piece vertices", len(keep), "of", len(hp))
else:
    keep_only(h_me, ({v.index for v in h_me.data.vertices if (h_me.matrix_world @ v.co).z > NECK_Z} - collar - flaps) | h_hair | neck)
# --head-tris=N: the head piece (cut from a full-detail figure) collapsed to about N triangles
HEAD_TRIS = next((int(a[12:]) for a in args if a.startswith("--head-tris=")), 0)
if HEAD_TRIS:
    n = sum(len(p.vertices) - 2 for p in h_me.data.polygons)
    if n > HEAD_TRIS:
        bpy.context.view_layer.objects.active = h_me
        dm = h_me.modifiers.new("dec", "DECIMATE")
        dm.ratio = HEAD_TRIS / n
        with bpy.context.temp_override(object=h_me, active_object=h_me):
            bpy.ops.object.modifier_apply(modifier="dec")
        print("HEAD tris %d -> %d" % (n, sum(len(p.vertices) - 2 for p in h_me.data.polygons)))
print("NECK skin vertices", len(neck))
def _sat(c):
    return (c.max() - c.min()) / max(c.max(), 1e-4)


keep_only(b_me, {v.index for v in b_me.data.vertices if (b_me.matrix_world @ v.co).z <= NECK_Z
                 or ((b_me.matrix_world @ v.co).z <= BODY_NECK_Z and _sat(b_col[v.index]) < BODY_NECK_S
                     and abs((b_me.matrix_world @ v.co).x) < 0.06 * S)})
b_hair = long_hair(b_me, vertex_colours(b_me, b_px)) if b_hair else set()  # (re-found: the cut renumbered the vertices)
lap("cut")
print("HAIR head piece +%d below the cut; body piece -%d" % (len(h_hair), len(b_hair)))
if b_hair:
    print("FLATTENED hair vertices", flatten_hair(b_me, b_hair))
if b_skin is not None and h_skin is not None:
    print("RECOLOURED texels", recolour_skin(b_img, b_px, b_skin, h_skin))

# --chin=<reference_rigged.glb>: a head from ANOTHER figure (another hairstyle) sits where the reference pilot's does:
# moved up/down so its chin lands at the reference's chin height (uniform bodies are lined up against Kagari; a
# figure with a longer neck otherwise stands its head too high, the Developer 2026-10-27)
ref = next((a[7:] for a in args if a.startswith("--chin=")), None)
if ref:
    h_cz = eye_z(h_me, vertex_colours(h_me, h_px))
    r_arm, r_me = load(ref, "ref")
    _, r_px = texture(r_me)
    r_cz = eye_z(r_me, vertex_colours(r_me, r_px))
    for o in (r_arm, r_me):
        bpy.data.objects.remove(o, do_unlink=True)
    if h_cz is not None and r_cz is not None:
        h_me.data.transform(h_me.matrix_world.inverted() @ Matrix.Translation(Vector((0, 0, r_cz - h_cz))) @ h_me.matrix_world)
        print("EYES head %.3f reference %.3f: moved %.3f" % (h_cz, r_cz, r_cz - h_cz))

# --extend-neck (EXPERIMENTAL, off: it streaked, 2026-10-28): a head off a figure with a high collar has a short neck;
# its open bottom skin rim extended straight down into the body's neck stump. The real fix is a hair figure drawn with a
# bare neck (see docs/art/pilots/PILOT_MODEL_PIPELINE.md checklist).
if parts_path and "--extend-neck" in args:
    top_b = max((b_me.matrix_world @ v.co).z for v in b_me.data.vertices)
    bm = bmesh.new()
    bm.from_mesh(h_me.data)
    uvl = bm.loops.layers.uv.active
    dl = bm.verts.layers.deform.verify()
    hg = h_me.vertex_groups.get("Head") or h_me.vertex_groups.new(name="Head")
    mw = h_me.matrix_world
    hc = vertex_colours(h_me, h_px)
    cz1 = eye_z(h_me, hc)
    is_sk = lambda c: c[0] > 0.45 and c[0] > c[1] > c[2] and c[1] > 0.5 * c[0]
    # the NECK's own open rim only: skin texels, inside the neck's width, below the chin (never a hair strand's tip)
    rim = [e for e in bm.edges if e.is_boundary and cz1 is not None
           and all((mw @ v.co).z < cz1 + 0.01 and abs((mw @ v.co).x) < 0.05 * S and is_sk(hc[v.index]) for v in e.verts)]
    if rim:
        rim_uv = {}
        for e in rim:
            for v in e.verts:
                lp = v.link_loops[0] if v.link_loops else None
                if lp is not None:
                    rim_uv[v.index] = lp[uvl].uv.copy()
        res = bmesh.ops.extrude_edge_only(bm, edges=rim)
        new_v = [g for g in res["geom"] if isinstance(g, bmesh.types.BMVert)]
        inv = mw.inverted()
        for v in new_v:
            p = mw @ v.co
            v.co = inv @ Vector((p.x, p.y, top_b - NECK_SINK))
            v[dl][hg.index] = 1.0
        bm.verts.ensure_lookup_table()
        new_f = {f for v in new_v for f in v.link_faces}
        for f in new_f:
            for lp in f.loops:
                near = min(rim_uv, key=lambda i: (bm.verts[i].co.x - lp.vert.co.x) ** 2 + (bm.verts[i].co.y - lp.vert.co.y) ** 2) if rim_uv else None
                if near is not None:
                    lp[uvl].uv = rim_uv[near]
            f.smooth = True
        print("NECK extended %d rim edges down to %.3f" % (len(rim), top_b - NECK_SINK))
    bm.to_mesh(h_me.data)
    bm.free()
    if h_me.data.has_custom_normals:
        h_me.data.normals_split_custom_set([(0.0, 0.0, 0.0)] * len(h_me.data.loops)) if False else None

# --seat: the head's neck goes INTO the body's neck stump, as Kagari's own head does on the hardsuit: the lowest skin
# of the head piece is dropped to SEAT_SINK below the stump's top (a head floating above the stump showed as a black
# seam, 2026-10-28). Applied after --chin, it overrides it.
if "--seat" in args:
    hc2 = vertex_colours(h_me, h_px)
    is_sk2 = lambda c: c[0] > 0.45 and c[0] > c[1] > c[2] and c[1] > 0.5 * c[0]
    mw2 = h_me.matrix_world
    cz2 = chin_z(h_me, hc2)
    skin_z = sorted((mw2 @ v.co).z for v in h_me.data.vertices if is_sk2(hc2[v.index]) and abs((mw2 @ v.co).x) < 0.05 * S
                    and (cz2 is None or cz2 - 0.08 < (mw2 @ v.co).z < cz2 + 0.01))  # (the neck just under the chin only)
    top_b2 = max((b_me.matrix_world @ v.co).z for v in b_me.data.vertices)
    if skin_z:
        dz = (top_b2 - SEAT_SINK) - skin_z[int(len(skin_z) * 0.01)]
        h_me.data.transform(mw2.inverted() @ Matrix.Translation(Vector((0, 0, dz))) @ mw2)
        print("SEAT neck bottom %.3f stump top %.3f: moved %.3f" % (skin_z[int(len(skin_z) * 0.01)], top_b2, dz))

# --parts mode: the figure's collar printed on the neck faces just under the chin (a black band on the new body) is
# repainted in the texture: dark texels inside those faces' UV area become the neck's skin colour
if parts_path:
    mw3 = h_me.matrix_world
    hc3 = vertex_colours(h_me, h_px)
    cz3 = chin_z(h_me, hc3)
    if cz3 is not None:
        sk_ok = lambda c: c[0] > 0.45 and c[0] > c[1] > c[2] and c[1] > 0.5 * c[0]
        skin_c = np.median(np.array([hc3[v.index] for v in h_me.data.vertices if sk_ok(hc3[v.index])
                                     and cz3 < (mw3 @ v.co).z < cz3 + 0.03]), axis=0)
        uvd = h_me.data.uv_layers.active.data
        Hh, Ww = h_px.shape[:2]
        n = 0
        for f in h_me.data.polygons:
            zs = [(mw3 @ h_me.data.vertices[i].co).z for i in f.vertices]
            xs = [abs((mw3 @ h_me.data.vertices[i].co).x) for i in f.vertices]
            if max(zs) < cz3 + 0.006 and max(xs) < 0.06 * S:
                us = [uvd[li].uv for li in f.loop_indices]
                x0, x1 = int(min(u[0] for u in us) * Ww), int(max(u[0] for u in us) * Ww) + 1
                y0, y1 = int(min(u[1] for u in us) * Hh), int(max(u[1] for u in us) * Hh) + 1
                blk = h_px[y0:y1, x0:x1, :3]
                m = blk.max(axis=2) < 0.3
                blk[m] = skin_c
                n += int(m.sum())
        h_img.pixels.foreach_set(h_px.ravel())
        h_img.update()
        h_img.pack()
        print("BAND repainted texels", n)

# --vroid-head: a VRoid character's head piece keeps only its FACE and HAIR materials (its clothes, e.g. a turtleneck
# collar, and its body skin go), 2026-10-28
if "--vroid-head" in args:
    bad = [i for i, m in enumerate(h_me.data.materials) if m is not None and ("CLOTH" in m.name or "Body" in m.name)]
    bm = bmesh.new()
    bm.from_mesh(h_me.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index in bad], context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(h_me.data)
    bm.free()
    print("VROID-HEAD dropped materials", [h_me.data.materials[i].name for i in bad])

# --face-chin=<ref>: a head with a FULL bare neck (the bald base head) has its chin put exactly at the reference pilot's
# chin height, and everything of it below the body's stump top (its collarbone skin) is cut away, so nothing of it
# shows above the uniform's collar (2026-10-28). Overrides --chin / --seat.
fref = next((a[12:] for a in args if a.startswith("--face-chin=")), None)
if fref:
    r_arm2, r_me2 = load(fref, "ref2")
    _, r_px2 = texture(r_me2)
    r_ch = chin_z(r_me2, vertex_colours(r_me2, r_px2))
    for o in (r_arm2, r_me2):
        bpy.data.objects.remove(o, do_unlink=True)
    h_ch = chin_z(h_me, vertex_colours(h_me, h_px))
    if r_ch is not None and h_ch is not None:
        mw4 = h_me.matrix_world
        h_me.data.transform(mw4.inverted() @ Matrix.Translation(Vector((0, 0, r_ch - h_ch))) @ mw4)
        top_b4 = max((b_me.matrix_world @ v.co).z for v in b_me.data.vertices)
        # (a VRoid head's HAIR materials are kept whole: the cut took the long-hair girl's back hair below the
        # collar, 2026-10-28)
        hm = {i for i, m in enumerate(h_me.data.materials) if m is not None and "HAIR" in m.name} \
            if "--vroid-head" in args else set()
        hv = {v for f in h_me.data.polygons if f.material_index in hm for v in f.vertices}
        keep_only(h_me, {v.index for v in h_me.data.vertices
                         if v.index in hv or (h_me.matrix_world @ v.co).z > top_b4 - FACE_CUT})
        print("FACE-CHIN head chin %.3f -> %.3f (moved %.3f); cut below %.3f" % (h_ch, r_ch, r_ch - h_ch, top_b4 - FACE_CUT))
# --neck-cut: the head's neck sliced cleanly (a plane, not deleted vertices: those leave a ragged edge) just under the
# top of the uniform's collar FABRIC (its highest dark texel near the centre line), so the neck's flare into the
# shoulders never pokes out past the collar (the bald head, 2026-10-28). Applied after --dz.
def neck_cut():
    """--neck-cut: the uniform body sliced cleanly where its collar FABRIC really ends (the highest dark texel on the
    collar's front OUTER surface: above it is only the skin-coloured stump tube, wider than any head's neck), that
    opening closed, and the head's neck sliced NECK_CUT below that line so it runs straight into the collar: skin into
    black fabric, no tube, no rim, no flare poking out (the bald head, 2026-10-28)."""
    b_c = vertex_colours(b_me, b_px)
    mwb = b_me.matrix_world
    pts = [mwb @ v.co for v in b_me.data.vertices]
    top_b = max(p.z for p in pts)
    ring = [p for p in pts if top_b - 0.06 < p.z and abs(p.x) < 0.02 * S]  # (the neck tube + collar, centre front)
    front = min(p.y for p in ring)
    fab = [p.z for i, p in enumerate(pts) if top_b - 0.06 < p.z and abs(p.x) < 0.02 * S and p.y < front + 0.006
           and b_c[i].max() < 0.25]
    print("NECK-CUT probe: body top %.3f, %d collar-front fabric texels" % (top_b, len(fab)))
    if not fab:
        return
    zf = max(fab)
    # the body: everything above the fabric line off, the opening capped (its faces take the fabric's UV)
    invb = mwb.inverted()
    bm = bmesh.new()
    bm.from_mesh(b_me.data)
    res = bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=invb @ Vector((0, 0, zf)),
                                 plane_no=(invb.to_3x3() @ Vector((0, 0, 1))).normalized(), clear_outer=True)
    rim = [e for e in bm.edges if e.is_boundary and all(abs((mwb @ v.co).z - zf) < 0.004 for v in e.verts)]
    uvl = bm.loops.layers.uv.active
    if rim:
        cap = bmesh.ops.holes_fill(bm, edges=rim, sides=0)["faces"]
        fab_uv = None
        for e in rim:
            for lp in e.link_loops:
                if lp.face not in cap:
                    fab_uv = lp[uvl].uv.copy()
                    break
            if fab_uv is not None:
                break
        for f in cap:
            for lp in f.loops:
                if fab_uv is not None:
                    lp[uvl].uv = fab_uv
        bmesh.ops.triangulate(bm, faces=cap)
    bm.to_mesh(b_me.data)
    bm.free()
    # the head: its neck sliced just inside the collar
    zc = zf - NECK_CUT
    inv = h_me.matrix_world.inverted()
    bm = bmesh.new()
    bm.from_mesh(h_me.data)
    bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=inv @ Vector((0, 0, zc)),
                           plane_no=(inv.to_3x3() @ Vector((0, 0, 1))).normalized(), clear_inner=True)
    bm.to_mesh(h_me.data)
    bm.free()
    print("NECK-CUT collar fabric top %.3f: body sliced and capped there, the head's neck sliced at %.3f" % (zf, zc))


# --dz=<m>: a final nudge up (+) or down (-), from the Developer's own mock-up (the bald head: -0.018, 2026-10-28)
dz_n = next((float(a[5:]) for a in args if a.startswith("--dz=")), 0.0)
if dz_n:
    mw5 = h_me.matrix_world
    h_me.data.transform(mw5.inverted() @ Matrix.Translation(Vector((0, 0, dz_n))) @ mw5)
    print("DZ head nudged %.3f" % dz_n)
if "--neck-cut" in args:
    neck_cut()

# the head on the body's skeleton (same bone names, same neck): retarget its armature modifier, drop its own rig
for md in h_me.modifiers:
    if md.type == "ARMATURE":
        md.object = b_arm
h_me.parent = b_arm
bpy.data.objects.remove(h_arm, do_unlink=True)
for o in bpy.data.objects:
    o.select_set(o in (b_arm, b_me, h_me))
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_animations=False, use_selection=True)
print("saved", out)
