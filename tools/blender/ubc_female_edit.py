"""EDITS TO THE FEMALE BASE BODY (tools/blender/design/ubc_female.blend, made by ubc_female.py). Each edit is a named
shape key (a slider: Blender's Shape Keys panel, Godot's blend shapes), so it can be dialled up or down later and works
with every animation (the skeleton is untouched).

  blender -b tools/blender/design/ubc_female.blend --python tools/blender/ubc_female_edit.py   -> saves the .blend,
      renders docs/media/quaternius/ubc_female_edit_{front,side}_{before,after}.png

Edits:
  Bust (2026-10-26, the Developer: "increase bust size"): each breast swelled out from a centre behind its apex, with a
       smooth falloff so the chest, ribs and arms don't move. Value 1.0 = the current setting (BUST_K).
  Hourglass (2026-10-26, "accentuate the hourglass figure a little bit"): the waist drawn in (mostly at the sides, a little
       front to back) and the hips eased out at the sides, each with a smooth band, the torso only (not the arms).
"""
import math, os
import bpy
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
SHOTS = os.path.join(ROOT, "docs", "media", "quaternius")
BUST_K = 0.6        # how much bigger at the apex at full slider (2026-10-26: 0.32, then "bigger": 0.6)
BUST_R = 0.14       # m: the falloff radius round each apex
BUST_BACK = 0.07    # m: the swell's centre, this far behind the apex (into the chest)


def body():
    return bpy.data.objects["Superhero_Female"]


def apexes(me, mw):
    """The two breast apexes: the front-most points of the chest band on each side (the model faces -Y)."""
    pts = [mw @ v.co for v in me.data.vertices]
    zs = sorted(p.z for p in pts)
    top = zs[-1]
    band = [p for p in pts if top * 0.70 < p.z < top * 0.78]
    out = []
    for side in (1, -1):
        s = [p for p in band if p.x * side > 0.03]
        out.append(min(s, key=lambda p: p.y))
    return out


def add_bust():
    o = body()
    if o.data.shape_keys is None:
        o.shape_key_add(name="Basis")
    kb = o.data.shape_keys.key_blocks.get("Bust") or o.shape_key_add(name="Bust", from_mix=False)
    mw, mwi = o.matrix_world, o.matrix_world.inverted()
    basis = o.data.shape_keys.key_blocks["Basis"]
    aps = apexes(o, mw)
    print("apexes", [tuple(round(c, 3) for c in a) for a in aps])
    for i, v in enumerate(basis.data):
        p = mw @ v.co
        q = p.copy()
        for a in aps:
            d = (p - a).length
            if d < BUST_R and (p.x * a.x) > 0 and p.y < a.y + BUST_BACK:  # (that side, the front of the chest)
                w = 1.0 - d / BUST_R
                w = w * w * (3.0 - 2.0 * w)  # (smoothstep)
                c = a + Vector((0, BUST_BACK, 0))
                q = q + (p - c) * BUST_K * w
        kb.data[i].co = mwi @ q
    kb.value = 1.0
    return kb


WAIST_IN = 0.09     # the waist's width drawn in by this fraction at its narrowest (front/back: a third of it)
HIPS_OUT = 0.05     # the hips' width eased out by this fraction at their widest
BAND = 0.075        # m: the height of each band's falloff


def add_hourglass():
    o = body()
    kb = o.data.shape_keys.key_blocks.get("Hourglass") or o.shape_key_add(name="Hourglass", from_mix=False)
    mw, mwi = o.matrix_world, o.matrix_world.inverted()
    basis = o.data.shape_keys.key_blocks["Basis"]
    pts = [mw @ v.co for v in basis.data]
    top = max(p.z for p in pts)
    zw, zh = top * 0.615, top * 0.53  # (the waist and the widest of the hips, as fractions of her height)
    torso = [p for p in pts if abs(p.x) < 0.24]
    cy = {}  # the torso's front-to-back centre per 2 cm slice
    for p in torso:
        cy.setdefault(round(p.z * 50), []).append(p.y)
    cy = {k: sum(v) / len(v) for k, v in cy.items()}
    for i, p in enumerate(pts):
        q = p.copy()
        if abs(p.x) < 0.24:
            ww = math.exp(-((p.z - zw) / BAND) ** 2)
            wh = math.exp(-((p.z - zh) / BAND) ** 2)
            c = cy.get(round(p.z * 50), 0.0)
            q.x = p.x * (1.0 - WAIST_IN * ww + HIPS_OUT * wh)
            q.y = c + (p.y - c) * (1.0 - WAIST_IN / 3.0 * ww)
        kb.data[i].co = mwi @ q
    kb.value = 1.0
    print("hourglass: waist z %.3f, hips z %.3f" % (zw, zh))
    return kb


def shots(tag):
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items] else "BLENDER_EEVEE"
    sc.render.resolution_x, sc.render.resolution_y = 800, 900
    if sc.world is None:
        w = bpy.data.worlds.new("w")
        w.use_nodes = True
        w.node_tree.nodes["Background"].inputs[0].default_value = (0.32, 0.33, 0.36, 1)
        sc.world = w
    if "sun" not in bpy.data.objects:
        sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
        sun.data.energy = 3.0
        sun.rotation_euler = (math.radians(50), 0, math.radians(30))
        sc.collection.objects.link(sun)
    cam = bpy.data.objects.get("cam")
    if cam is None:
        cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
        sc.collection.objects.link(cam)
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 1.15
    sc.camera = cam
    for name, ang in (("front", 0.0), ("side", 90.0)):
        a = math.radians(ang)
        cam.location = Vector((math.sin(a) * 6, -math.cos(a) * 6, 1.15))
        cam.rotation_euler = (math.radians(90), 0, a)
        sc.render.filepath = os.path.join(SHOTS, "ubc_female_edit_%s_%s.png" % (name, tag))
        bpy.ops.render.render(write_still=True)


kb = add_bust()
hg = add_hourglass()
hg.value = 0.0
shots("before")  # (the bust as it stands, the hourglass off)
hg.value = 1.0
shots("after")
for o in [o for o in bpy.data.objects if o.name in ("cam", "sun")]:
    bpy.data.objects.remove(o)
bpy.ops.wm.save_mainfile()
print("saved with Bust =", kb.value)
