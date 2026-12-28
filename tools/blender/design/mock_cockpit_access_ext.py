# Run: blender -b --python tools/blender/design/mock_cockpit_access_ext.py -- <out dir> [--only-e]
# Block-out mockups for docs/cockpit_access_eject_rescue.md (design only, nothing goes in the game).
# The Kagerou's own torso / hatch / head plates (assets/tsf/k89/k89_torso.glb, torso frame) for context,
# the cockpit block as MechModel._build_boarding draws it, and the proposed boarding ladder / eject pod.
# Coordinates are written in Godot's torso frame (x right, y up, -z forward) and converted.
import bpy, math, sys
from mathutils import Vector, Matrix

OUT = sys.argv[sys.argv.index("--") + 1]
import os
GLB = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "assets", "tsf", "k89", "k89_torso.glb"))
GROUND = -10.95  # torso frame: hips 10.35 + torso 0.6 above the feet
HINGE = (0, 4.3, -1.55)
BLOCK_SHUT = (0, 3.0, -0.3)
BLOCK_OUT = (0, 2.85, -1.85)


def g(v):
    return Vector((v[0], -v[2], v[1]))


def col(name, rgb):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.diffuse_color = (*rgb, 1)
    return m


RGB = {
    "fr": (0.32, 0.34, 0.38), "dk": (0.12, 0.13, 0.16), "hz": (0.95, 0.72, 0.1),
    "glow": (0.25, 1.0, 0.45), "pilot": (0.85, 0.45, 0.2), "mate": (0.25, 0.55, 0.95),
    "ladder": (0.75, 0.77, 0.8), "rail": (0.95, 0.2, 0.15), "ground": (0.42, 0.4, 0.34),
    "fire": (1.0, 0.55, 0.1), "chute": (0.95, 0.95, 0.9), "bag": (0.9, 0.85, 0.6),
    "leg": (0.55, 0.57, 0.6), "smoke": (0.6, 0.6, 0.6),
}


C = {}


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for k, v in RGB.items():
        C[k] = col(k, v)


def box(size, pos, mat, parent=None, rot=(0, 0, 0), name="b"):
    bpy.ops.mesh.primitive_cube_add(size=1)
    o = bpy.context.object
    o.name = name
    o.scale = (size[0], size[2], size[1])
    o.location = g(pos)
    o.rotation_euler = (math.radians(rot[0]), math.radians(rot[2]) * -1, math.radians(rot[1]))
    o.data.materials.append(C[mat])
    if parent is not None:
        o.parent = parent
    return o


def empty(pos, name, parent=None):
    o = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(o)
    o.location = g(pos)
    if parent is not None:
        o.parent = parent
    return o


def person(pos, mat, yaw=0.0, pose="stand", name="pilot"):
    # A 1.7 m pilot in a fortified suit, feet at pos, facing -z (Godot) turned by yaw degrees.
    root = empty(pos, name)
    root.rotation_euler = (0, 0, math.radians(yaw))
    if pose == "stand":
        for sx in (-0.11, 0.11):
            box((0.13, 0.85, 0.15), (sx, 0.425, 0), mat, root)
        box((0.4, 0.6, 0.22), (0, 1.15, 0), mat, root)
        box((0.22, 0.25, 0.24), (0, 1.58, 0), mat, root)
        for sx in (-0.26, 0.26):
            box((0.1, 0.6, 0.1), (sx, 1.15, -0.05), mat, root)
    elif pose == "reach":  # one foot on the rail, hands up on the grip bar
        for sx in (-0.11, 0.11):
            box((0.13, 0.85, 0.15), (sx, 0.425, 0), mat, root)
        box((0.4, 0.6, 0.22), (0, 1.15, 0), mat, root)
        box((0.22, 0.25, 0.24), (0, 1.58, 0), mat, root)
        for sx in (-0.2, 0.2):
            box((0.1, 0.65, 0.1), (sx, 1.7, -0.12), mat, root, rot=(-15, 0, 0))
    elif pose == "sit":  # jump-seat crouch: knees up
        box((0.4, 0.6, 0.22), (0, 0.3, 0), mat, root)
        box((0.22, 0.25, 0.24), (0, 0.75, -0.02), mat, root)
        for sx in (-0.11, 0.11):
            box((0.13, 0.15, 0.5), (sx, 0.12, -0.3), mat, root, rot=(-30, 0, 0))
            box((0.13, 0.5, 0.14), (sx, -0.1, -0.5), mat, root)
        for sx in (-0.26, 0.26):
            box((0.1, 0.45, 0.1), (sx, 0.25, -0.12), mat, root, rot=(40, 0, 0))
    elif pose == "lie":
        box((0.4, 0.22, 1.6), (0, 0.11, 0), mat, root)
        box((0.22, 0.24, 0.25), (0, 0.13, -0.92), mat, root)
    return root


def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for k, m in list(C.items()):
        C[k] = col(k, tuple(m.diffuse_color)[:3]) if False else m


def setup_render(res=(1280, 720)):
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "STUDIO"
    sc.display.shading.color_type = "MATERIAL"
    sc.display.shading.show_shadows = True
    sc.display.shading.show_cavity = True
    sc.display.shading.show_object_outline = True
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.film_transparent = False
    w = bpy.data.worlds.new("w")
    sc.world = w
    sc.display.shading.background_type = "VIEWPORT"
    sc.display.shading.background_color = (0.62, 0.68, 0.74)


def cam(pos, look, fov=40.0, name="cam"):
    c = bpy.data.cameras.new(name)
    c.angle = math.radians(fov)
    o = bpy.data.objects.new(name, c)
    bpy.context.scene.collection.objects.link(o)
    o.location = g(pos)
    d = g(look) - g(pos)
    o.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.camera = o
    return o


def shot(name):
    bpy.context.scene.render.filepath = OUT + "/" + name + ".png"
    bpy.ops.render.render(write_still=True)
    print("WROTE", name)


def load_torso(hatch_deg):
    bpy.ops.import_scene.gltf(filepath=GLB)
    keep = ("torso_", "hatch_", "head_", "hips_", "hipf_", "hipb_", "padl", "padr")
    hp = empty(HINGE, "hatch_pivot")
    bpy.context.view_layer.update()
    for o in list(bpy.data.objects):
        if o.type != "MESH":
            continue
        if not o.name.startswith(keep):
            bpy.data.objects.remove(o)
            continue
        o.data.materials.clear()
        n = o.name
        o.data.materials.append(C["hz"] if "hazard" in n else (C["dk"] if "_dk" in n else (C["glow"] if "glow" in n or "intake" in n else C["fr"] if "_fr" in n else C["leg"])))
        if n.startswith("head_"):
            o.location = g((0, 5.05, -0.35))
        if n.startswith(("hips_", "hipf_", "hipb_")):
            o.location = g((0, -0.6, 0))
        if n.startswith(("padl", "padr")):
            bpy.data.objects.remove(o)
            continue
        if n.startswith("hatch_") or n.startswith("shield_hi"):
            mw = o.matrix_world.copy()
            o.parent = hp
            o.matrix_world = mw
    bpy.context.view_layer.update()
    hp.rotation_euler = (math.radians(hatch_deg), 0, 0)
    # The legs, simplified (columns), and the ground.
    for sx in (-1.3, 1.3):
        box((1.5, 5.6, 1.9), (sx, -3.7, 0.1), "leg")
        box((1.3, 4.6, 1.6), (sx, -8.5, 0.2), "leg")
        box((1.6, 0.7, 3.2), (sx, GROUND + 0.35, -0.4), "leg")
    box((80, 0.2, 80), (0, GROUND - 0.1, 0), "ground")
    return hp


def cockpit_block(at):
    # MechModel._build_boarding's block (block frame), no lift: the proposal replaces it.
    b = empty(at, "block")
    box((1.6, 0.2, 2.2), (0, -0.65, 0), "fr", b)
    for s in (-1, 1):
        box((0.14, 1.5, 2.2), (s * 0.73, 0, 0), "fr", b)
    box((1.6, 1.5, 0.14), (0, 0, 1.03), "fr", b)
    box((1.6, 0.14, 1.3), (0, 0.68, 0.45), "fr", b)
    box((1.6, 0.35, 0.14), (0, -0.45, -1.03), "dk", b)
    box((0.8, 0.9, 0.14), (0, -0.05, 0.6), "dk", b)
    box((0.8, 0.14, 0.7), (0, -0.45, 0.25), "dk", b)
    box((1.2, 0.3, 0.05), (0, 0.45, -0.18), "glow", b)
    box((1.62, 0.12, 0.12), (0, -0.3, -1.12), "hz", b)
    return b


# --- The boarding ladder v2 --------------------------------------------------------------------
# Block frame: a pivot under the front lip (0, -0.78, -1.0). Stowed: folded back flat under the block's
# floor (pointing +z). Deployed: swung down plumb, then N nested sections telescope down to the ground.
# The bottom section carries the STEP RAIL: a fold-out foot bar with a hand grip bar 1.15 m above it.
SECT = 2.0
NSECT = 7
PIVOT = (0, -0.8, -1.05)


def ladder(block, swing, ext, sill_h):
    # swing 0 stowed (flat under the floor) .. 1 plumb; ext 0 nested .. 1 on the ground.
    pv = empty(PIVOT, "ladder_pivot", block)
    pv.rotation_euler = (math.radians(-90.0 * (1.0 - swing)), 0, 0)
    full = max(sill_h - SECT, 0.0)
    d = full * ext
    for k in range(NSECT):
        w = 0.62 - 0.035 * k
        off = d * k / (NSECT - 1)
        for s in (-1, 1):
            box((0.07 - 0.004 * k, SECT, 0.07 - 0.004 * k), (s * w * 0.5, -SECT * 0.5 - off, 0), "ladder" if k % 2 == 0 else "fr", pv)
        for r in range(4):
            box((w, 0.035, 0.035), (0, -0.25 - r * 0.5 - off, 0), "ladder", pv)
    # The step rail on the last section's foot.
    foot = -SECT - d
    box((0.95, 0.06, 0.32), (0, foot + 0.03, -0.18), "rail", pv)  # the foot bar / tread
    box((0.95, 0.05, 0.05), (0, foot + 1.15, -0.28), "rail", pv)  # the hand grip bar
    for s in (-1, 1):
        box((0.04, 1.15, 0.04), (s * 0.46, foot + 0.6, -0.28), "rail", pv)
    return pv, foot


def board_scene(hatch, block_k, swing, ext, pilot_at=None, pilot_pose="stand", name="", camp=None, look=None, fov=40, ride_h=None):
    reset()
    setup_render()
    load_torso(105.0 * hatch)
    at = Vector(BLOCK_SHUT).lerp(Vector(BLOCK_OUT), block_k)
    b = cockpit_block(tuple(at))
    sill_h = (at.y + PIVOT[1]) - GROUND
    pv, foot = ladder(b, swing, ext, sill_h)
    bpy.context.view_layer.update()
    if pilot_at == "rail":
        # standing on the tread: the foot of the ladder in the torso frame
        fp = Vector((0, at.y + PIVOT[1] + foot + 0.06, at.z + PIVOT[2] - 0.2))
        person(tuple(fp), "pilot", 0, "reach")
    elif pilot_at is not None:
        person(pilot_at, "pilot", 180, pilot_pose)
    cam(camp, look, fov)
    shot(name)


def eject_scene(stage, name, camp, look, fov=45):
    reset()
    setup_render()
    load_torso(0.0)
    if stage == "charges":
        # The rear eject door (the back armour behind the block) blown off by its frame charges; the block
        # running back out of the chest on the same fore-and-aft rails it slides forward on for boarding.
        box((2.2, 2.3, 0.3), (0, 5.2, 6.4), "hz", rot=(35, 0, 0))
        b = cockpit_block((0, 3.0, 2.6))
        for s in (-1, 1):
            box((0.25, 2.3, 0.25), (s * 1.15, 3.2, 3.1), "fire")
        box((2.6, 0.25, 0.25), (0, 4.4, 3.1), "fire")
    elif stage == "burn":
        b = cockpit_block((0, 9.0, 9.0))
        b.rotation_euler = (math.radians(-20), 0, 0)
        bpy.ops.mesh.primitive_cone_add(radius1=0.45, depth=3.0)
        cn = bpy.context.object
        cn.data.materials.append(C["fire"])
        cn.parent = b
        cn.location = g((0, -1.6, 0.4))
        cn.rotation_euler = (0, 0, 0)
        for i in range(6):
            box((1.0 + i * 0.3, 1.0 + i * 0.3, 1.0 + i * 0.3), (0, 8.0 - i * 1.3, 7.5 - i * 1.4), "smoke")
    elif stage == "chute":
        # the low arc's top (~15 m over the ground): a small drogue streaming behind, stability only
        b = cockpit_block((0, 4.5, 26.0))
        b.rotation_euler = (math.radians(-10), 0, 0)
        box((0.02, 0.02, 4.0), (0, 4.9, 29.0), "chute")
        bpy.ops.mesh.primitive_cone_add(radius1=0.7, depth=1.0)
        ch = bpy.context.object
        ch.rotation_euler = (math.radians(-90), 0, 0)
        ch.location = g((0, 4.9, 31.5))
        ch.data.materials.append(C["chute"])
    elif stage == "landed":
        b = cockpit_block((0, GROUND + 0.85, 30.0))
        for s in (-1, 1):
            for zz in (-0.7, 0.7):
                bpy.ops.mesh.primitive_uv_sphere_add(radius=0.45)
                o = bpy.context.object
                o.scale = (1, 1, 0.6)
                o.location = g((s * 0.85, GROUND + 0.25, 30.0 + zz))
                o.data.materials.append(C["bag"])
        box((0.05, 0.05, 7.0), (0.5, GROUND + 0.05, 34.0), "chute")
        box((5.0, 0.05, 3.0), (1.5, GROUND + 0.05, 38.0), "chute", rot=(0, 20, 0))
    cam(camp, look, fov)
    shot(name)


ONLY_E = "--only-e" in sys.argv
if __name__ == "__main__" and not ONLY_E:
    wide = ((-17, 0.5, -27), (0, -3.5, -1.5))
    close = ((-7.5, 6.5, -11.0), (0, 3.0, -2.2))
    board_scene(0, 0, 0, 0, name="b0_shut", camp=close[0], look=close[1], fov=42)
    board_scene(1, 1, 0, 0, name="b1_open_ladder_stowed", camp=close[0], look=close[1], fov=42)
    board_scene(1, 1, 1, 0, name="b2_ladder_swung_plumb", camp=close[0], look=close[1], fov=42)
    board_scene(1, 1, 1, 1, pilot_at="rail", name="b3_ladder_down_pilot_on_rail", camp=wide[0], look=wide[1], fov=50)
    board_scene(1, 1, 1, 0.5, pilot_at="rail", name="b4_riding_up", camp=wide[0], look=(0, -3.5, -1.5), fov=50)
    board_scene(1, 1, 1, 0.0, pilot_at="rail", name="b5_at_the_sill", camp=close[0], look=close[1], fov=42)
    board_scene(1, 1, 1, 1, pilot_at="rail", name="b6_rail_detail", camp=(-2.2, GROUND + 1.7, -4.6), look=(0, GROUND + 0.8, -2.8), fov=45)
    board_scene(1, 1, 1, 1, pilot_at="rail", name="b7_side", camp=(-26, -2.0, -3.0), look=(0, -2.5, -1.5), fov=45)
if __name__ == "__main__":
    side = ((-40, 4.0, 14.0), (0, 4.0, 14.0))
    eject_scene("charges", "e1_charges_back_panel", (-13, 7, 13), (0, 3.2, 2.5))
    eject_scene("burn", "e2_motor_burn", side[0], side[1], 50)
    eject_scene("chute", "e3_low_arc_drogue_only", (-30, 2, 22), (0, 1, 22), 50)
    eject_scene("landed", "e4_landed_airbags", (-12, GROUND + 5, 24), (0, GROUND + 1, 31), 45)
