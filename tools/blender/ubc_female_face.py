"""THE FEMALE BASE BODY'S FACE SLIDERS (2026-10-26, the Developer: "its currently reading very western features, I want to
soften them to make them read a bit more Asian / anime"; yes to all six). Each a shape key of that name on the face, the
eyes and the eyebrows alike (so nothing separates), built from the Basis, so they stack and can be dialled separately:

  Face_Brow     the brow ridge and glabella flattened back
  (Face_Eyes, the eyes larger: reverted 2026-10-26, it clipped through the face)
  Face_EyesV2   the eyes slightly larger and a little wider: eyeball, lids and socket edge scaled together (no clipping)
  Face_Cheeks   the cheek area broadened slightly
  Face_Nose     the nose smaller (drawn in toward its base), the bridge lowered
  Face_Jaw      the jaw narrowed and softened into a smaller, slightly pointed chin; the cheeks a touch fuller
  Face_Mouth    the mouth a little smaller, the lips softened back
  Face_Profile  the face flattened front to back (the nose, brow, mouth and chin project less)

  blender -b tools/blender/design/ubc_female.blend --python tools/blender/ubc_female_face.py
      -> saves the .blend; docs/media/quaternius/ubc_face_{front,side,threeq}_{before,after}.png
Landmarks are the mesh's own (measured 2026-10-26): eyes at x +-0.0345, y -0.063, z 1.656; the nose tip at z 1.616.
"""
import math, os
import bpy
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
SHOTS = os.path.join(ROOT, "docs", "media", "quaternius")
MESHES = ["Superhero_Female", "Eyes", "Eyebrows"]
EYE_Z = 1.656
EYES = [Vector((0.0345, -0.063, EYE_Z)), Vector((-0.0345, -0.063, EYE_Z))]
NOSE_TIP = Vector((0.0, -0.112, 1.616))
MOUTH = Vector((0.0, -0.093, 1.578))
CHIN = Vector((0.0, -0.081, 1.548))


def fall(d, r):
    """1 at the centre, a smooth 0 at radius r."""
    if d >= r:
        return 0.0
    t = 1.0 - d / r
    return t * t * (3.0 - 2.0 * t)


def brow(p):
    d = Vector()
    for e in EYES:  # (the ridge over each eye, and the glabella between)
        c = e + Vector((0.0, -0.025, 0.024))
        d.y += 0.0065 * fall((p - c).length, 0.036)  # (2026-10-26 brief: "soften the brow and orbital area")
    d.y += 0.004 * fall((p - Vector((0.0, -0.089, 1.672))).length, 0.03)
    return d


def eyes(p, eye_mesh):
    d = Vector()
    for e in EYES:
        side = 1.0 if e.x > 0 else -1.0
        if eye_mesh:  # (the eyeball itself: bigger, forward, a hair wider set)
            if p.x * side > 0:
                rel = p - e  # (grown exactly like the openings and the lashes round them, no deeper: an even 10%
                # pushed its front through the lids and lashes, the Developer 2026-10-26: "eyelashes out of place")
                d += Vector((rel.x * 0.12 + 0.003 * side, 0.0, rel.z * 0.08))
            continue
        w = fall((p - e).length, 0.03)
        rel = p - e
        d += Vector((rel.x * 0.12 + 0.003 * side, 0.0, rel.z * 0.08)) * w  # (the opening grows with the eyeball, a touch wider than tall)
    return d


EYE_PLATEAU = 0.024  # m: round each eye, the face moves exactly as the eyeball does (lids, socket edge): no clipping
EYE_FADE = 0.048     # m: and fades back to nothing by here
EYE_SX, EYE_SZ = 0.10, 0.06  # Face_EyesV2: wider by this fraction, taller by this


def plateau(d):
    if d <= EYE_PLATEAU:
        return 1.0
    return fall(d - EYE_PLATEAU, EYE_FADE - EYE_PLATEAU)


def eyes_v2(p, eye_mesh):
    """Face_EyesV2 (2026-10-26, the Developer's brief: "make the eyes slightly larger and a little wider ... subtle and
    believable"): each eye and everything round it (the eyeball, the lids, the socket's edge) scaled together about the
    eye's centre, a little more in width than height, at full strength over the whole eye so the eyeball and the lids
    can't part (Face_Eyes clipped: it grew them by different amounts), fading out across the orbit."""
    d = Vector()
    for e in EYES:
        if (p.x * e.x) <= 0:
            continue
        w = 1.0 if eye_mesh else plateau((p - e).length)
        rel = p - e
        d += Vector((rel.x * EYE_SX, rel.y * 0.02, rel.z * EYE_SZ)) * w
    return d


def cheeks(p):
    """Face_Cheeks: the cheek area broadened slightly (outward and a touch forward, below and outside each eye)."""
    d = Vector()
    for e in EYES:
        side = 1.0 if e.x > 0 else -1.0
        c = e + Vector((0.022 * side, 0.004, -0.03))
        d += Vector((0.0025 * side, -0.0012, 0.0)) * fall((p - c).length, 0.035)
    return d


def nose(p):
    # (2026-10-26, "making nose smaller and daintier": drawn in harder toward its base, the nostrils narrowed, the
    # bridge lower and slimmer)
    base = NOSE_TIP + Vector((0.0, 0.03, -0.004))
    w = fall((p - NOSE_TIP).length, 0.034)
    d = (base - p) * 0.38 * w
    d.x -= p.x * 0.18 * w
    wb = fall((p - Vector((0.0, -0.089, 1.646))).length, 0.024)
    d.y += 0.006 * wb
    d.x -= p.x * 0.12 * wb
    return d


def jaw(p):
    d = Vector()
    if 1.52 < p.z < 1.615 and p.y < -0.02:  # (the lower face, front half)
        low = max(0.0, min(1.0, (1.615 - p.z) / 0.07))
        side = min(1.0, abs(p.x) / 0.06)
        d.x -= p.x * 0.11 * low * side  # (narrower toward the jaw's corners)
    w = fall((p - CHIN).length, 0.028)
    d.x -= p.x * 0.18 * w  # (a smaller, pointed chin)
    d += Vector((0.0, -0.002, -0.002)) * w
    for e in EYES:  # (fuller cheeks, under each eye)
        c = e + Vector((0.008 if e.x > 0 else -0.008, -0.01, -0.032))
        d += Vector((0.0015 if e.x > 0 else -0.0015, -0.002, 0.0)) * fall((p - c).length, 0.028)
    return d


def mouth(p):
    w = fall((p - MOUTH).length, 0.026)
    return Vector((-p.x * 0.14, 0.002, (MOUTH.z - p.z) * 0.08)) * w


def profile(p):
    if p.z < 1.53 or p.z > 1.70 or p.y > -0.06 or abs(p.x) > 0.06:
        return Vector()
    w = fall(abs(p.x), 0.06)
    return Vector((0.0, (-0.075 - p.y) * -0.16 * w if p.y < -0.075 else 0.0, 0.0))


KEYS = {"Face_Brow": lambda p, e: brow(p) if not e else Vector(),
        "Face_EyesV2": eyes_v2,
        "Face_Cheeks": lambda p, e: cheeks(p) if not e else Vector(),
        "Face_Nose": lambda p, e: nose(p) if not e else Vector(),
        "Face_Jaw": lambda p, e: jaw(p) if not e else Vector(),
        "Face_Mouth": lambda p, e: mouth(p) if not e else Vector(),
        "Face_Profile": lambda p, e: profile(p) if not e else Vector()}


BROW_Z = 1.668  # (the eyebrow mesh's pieces: those whose middle sits lower than this are the eyelashes)
BROW_THIN = 0.5  # Brow_Thin: each eyebrow's height squeezed to this fraction about its own centre line


def remove_lashes():
    """The eyelashes taken out (2026-10-26, "removing eyelashes"): the eyebrow mesh's lower pieces deleted, in this working
    file only (the pack's glTF keeps them)."""
    import bmesh
    o = bpy.data.objects["Eyebrows"]
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.verts.ensure_lookup_table()
    seen, kill = set(), []
    for v in bm.verts:
        if v.index in seen:
            continue
        island, stack = [], [v]
        while stack:
            u = stack.pop()
            if u.index in seen:
                continue
            seen.add(u.index)
            island.append(u)
            stack.extend(e.other_vert(u) for e in u.link_edges)
        if sum((o.matrix_world @ u.co).z for u in island) / len(island) < BROW_Z:
            kill.extend(island)
    if kill:
        bmesh.ops.delete(bm, geom=kill, context="VERTS")
        bm.to_mesh(o.data)
        print("eyelashes removed:", len(kill), "verts")
    bm.free()


def brow_thin(o, pts):
    """Brow_Thin on the eyebrow mesh: each vertex pulled toward its brow's centre line (the mean height of the brow
    at that x)."""
    kb = o.data.shape_keys.key_blocks.get("Brow_Thin") or o.shape_key_add(name="Brow_Thin", from_mix=False)
    mwi = o.matrix_world.inverted()
    for i, p in enumerate(pts):
        near = [q.z for q in pts if abs(q.x - p.x) < 0.004 and (q.x * p.x) > 0]
        cz = sum(near) / len(near)
        q = p.copy()
        q.z = cz + (p.z - cz) * BROW_THIN
        kb.data[i].co = mwi @ q
    kb.value = 1.0


def build():
    remove_lashes()
    for name in MESHES:
        o = bpy.data.objects[name]
        old = o.data.shape_keys.key_blocks.get("Face_Eyes") if o.data.shape_keys else None
        if old:  # (dropped 2026-10-26, the Developer: "revert eye change its buggy, clips through the face"; eyes() kept unused)
            o.shape_key_remove(old)
        if o.data.shape_keys is None:
            o.shape_key_add(name="Basis")
        basis = o.data.shape_keys.key_blocks["Basis"]
        mw, mwi = o.matrix_world, o.matrix_world.inverted()
        pts = [mw @ v.co for v in basis.data]
        for key, fn in KEYS.items():
            kb = o.data.shape_keys.key_blocks.get(key) or o.shape_key_add(name=key, from_mix=False)
            for i, p in enumerate(pts):
                dv = fn(p, name == "Eyes")
                if key != "Face_EyesV2" and name != "Eyes":
                    # (round each eye only Face_EyesV2 moves anything: the brow, cheek and profile keys used to push
                    # the lids back over a still eyeball, the Developer 2026-10-26: "eye is clipping through again")
                    dv *= 1.0 - max(plateau((p - e).length) for e in EYES)
                kb.data[i].co = mwi @ (p + dv)
            kb.value = 1.0
        if name == "Eyebrows":
            brow_thin(o, pts)


def set_all(v):
    for name in MESHES:
        sk = bpy.data.objects[name].data.shape_keys
        for key in list(KEYS) + (["Brow_Thin"] if name == "Eyebrows" else []):
            sk.key_blocks[key].value = v


def shots(tag):
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items] else "BLENDER_EEVEE"
    sc.render.resolution_x, sc.render.resolution_y = 700, 800
    if sc.world is None:
        w = bpy.data.worlds.new("w")
        w.use_nodes = True
        w.node_tree.nodes["Background"].inputs[0].default_value = (0.32, 0.33, 0.36, 1)
        sc.world = w
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3.0
    sun.rotation_euler = (math.radians(60), 0, math.radians(20))
    sc.collection.objects.link(sun)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 0.3
    sc.collection.objects.link(cam)
    sc.camera = cam
    for name, ang in (("front", 0.0), ("threeq", 35.0), ("side", 90.0)):
        a = math.radians(ang)
        cam.location = Vector((math.sin(a) * 3, -math.cos(a) * 3, 1.64))
        cam.rotation_euler = (math.radians(90), 0, a)
        sc.render.filepath = os.path.join(SHOTS, "ubc_face_%s_%s.png" % (name, tag))
        bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(cam)
    bpy.data.objects.remove(sun)


build()
set_all(0.0)
shots("before")
set_all(1.0)
shots("after")
bpy.ops.wm.save_mainfile()
print("saved face sliders:", list(KEYS))
