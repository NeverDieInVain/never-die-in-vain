# Run: blender -b --python tools/blender/design/mock_cockpit_access_int.py -- <out dir> [--only-f]
# Block-out of the cockpit interior as scripts/cockpit.gd + cockpit_dress.gd lay it out (the cockpit's own
# little world: eye at the origin, -z ahead, metres), with the proposed RIGHT-WALL FOLD-DOWN JUMP SEAT and
# webbing, the existing photo slots (Ace's polaroid, post-it, pinup on the left; KeepsakePhoto PLACES on the
# right), the proposed extra left-wall slots, and the first-person front-opening sequence.
import bpy, math, sys
from mathutils import Vector

OUT = sys.argv[sys.argv.index("--") + 1]
RGB = {
    "wall": (0.2, 0.21, 0.24), "dark": (0.08, 0.085, 0.1), "screen": (0.02, 0.05, 0.03), "feed": (0.35, 0.5, 0.42),
    "console": (0.3, 0.31, 0.34), "pad": (0.32, 0.3, 0.33), "pilot": (0.85, 0.45, 0.2), "mate": (0.25, 0.55, 0.95),
    "seat": (0.95, 0.2, 0.15), "web": (0.95, 0.72, 0.1), "photo": (0.93, 0.91, 0.86), "pinup": (0.9, 0.55, 0.6),
    "postit": (1.0, 0.95, 0.35), "newslot": (0.2, 0.9, 1.0), "keep": (0.6, 0.95, 0.5), "ground": (0.42, 0.44, 0.33),
    "ladder": (0.75, 0.77, 0.8), "smoke": (0.55, 0.55, 0.55), "sky": (0.62, 0.7, 0.8), "hz": (0.95, 0.72, 0.1),
    "hatch": (0.9, 0.9, 0.88), "glow": (0.25, 1.0, 0.45),
}
C = {}


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for k, v in RGB.items():
        m = bpy.data.materials.new(k)
        m.diffuse_color = (*v, 1)
        C[k] = m


def g(v):
    return Vector((v[0], -v[2], v[1]))


from mathutils import Matrix
M = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))  # Godot -> Blender axes


def grot(rot):
    rx = Matrix.Rotation(math.radians(rot[0]), 3, "X")
    ry = Matrix.Rotation(math.radians(rot[1]), 3, "Y")
    rz = Matrix.Rotation(math.radians(rot[2]), 3, "Z")
    return M @ (ry @ rx @ rz) @ M.inverted()


def box(size, pos, mat, rot=(0, 0, 0), parent=None):
    bpy.ops.mesh.primitive_cube_add(size=1)
    o = bpy.context.object
    sc = M @ Vector(size)
    o.scale = (abs(sc.x), abs(sc.y), abs(sc.z))
    o.rotation_euler = grot(rot).to_euler()
    o.location = g(pos)
    o.data.materials.append(C[mat])
    return o


def empty(pos, name):
    o = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(o)
    o.location = g(pos)
    return o


def quad_wall(size, pos, mat, side):
    # a picture on a side wall (x = const), facing into the cockpit
    return box((0.012, size[1], size[0]), pos, mat)


def setup(res=(1280, 720), bg=(0.05, 0.05, 0.06)):
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "STUDIO"
    sc.display.shading.color_type = "MATERIAL"
    sc.display.shading.show_shadows = False
    sc.display.shading.show_cavity = True
    sc.display.shading.show_object_outline = True
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.world = bpy.data.worlds.new("w")
    sc.display.shading.background_type = "VIEWPORT"
    sc.display.shading.background_color = bg


def cam(pos, look, fov=60.0, ortho=0.0):
    c = bpy.data.cameras.new("c")
    if ortho > 0:
        c.type = "ORTHO"
        c.ortho_scale = ortho
    c.angle = math.radians(fov)
    c.clip_start = 0.05
    o = bpy.data.objects.new("c", c)
    bpy.context.scene.collection.objects.link(o)
    o.location = g(pos)
    o.rotation_euler = (g(look) - g(pos)).to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.camera = o


def shot(name):
    bpy.context.scene.render.filepath = OUT + "/" + name + ".png"
    bpy.ops.render.render(write_still=True)
    print("WROTE", name)


FZ, HW, TOP, BOT = -1.6, 1.8, 1.25, -1.0


def cockpit(front_open_deg=0.0, screens="feed", roof=True, seat_state="down", passenger=True, slots=True, pilot=True):
    mid, tall = (TOP + BOT) * 0.5, TOP - BOT
    if roof:
        box((6.0, 0.2, 3.5), (0, 2.2, 0.4), "dark")
    box((5.0, 0.2, 3.0), (0, -1.75, 0.0), "dark")
    # The front: main screen + brow beam + sill + overhead, hinged at the brow (the inner face of the hatch).
    hinge = empty((0, TOP + 0.06, FZ), "front_hinge")
    parts = [box((HW * 2, tall, 0.06), (0, mid, FZ), "screen" if screens == "dark" else "feed"),
             box((HW * 2 + 0.3, 0.12, 0.16), (0, TOP, FZ), "dark"),
             box((HW * 2 + 0.3, 0.08, 0.12), (0, BOT, FZ + 0.02), "dark")]
    for p in parts:
        mw = p.matrix_world.copy()
        p.parent = hinge
        p.matrix_parent_inverse = hinge.matrix_world.inverted()
    hinge.rotation_euler = (math.radians(front_open_deg), 0, 0)
    # The chin screen (stays: the sill it's hinged on is the block's lip).
    box((HW * 1.6, 1.2, 0.05), (0, BOT - 0.5, FZ + 0.32), "screen" if screens == "dark" else "feed", rot=(-58, 0, 0))
    for s in (-1, 1):
        a = math.radians(60)
        c = Vector((s * HW, mid, FZ)) + Vector((math.cos(a), 0, s * math.sin(a))) * s * 1.0
        box((2.0, tall, 0.05), tuple(c), "screen" if screens == "dark" else "feed", rot=(0, -s * 60, 0))
        box((0.12, 3.2, 3.0), (s * 2.85, 0.2, 0.9), "wall")
        box((0.6, 0.45, 1.3), (s * 0.9, -1.25, -0.35), "console")
        box((0.08, 0.3, 0.08), (s * 0.72, -0.87, -0.5), "dark")  # sticks
    box((0.44, 0.29, 0.03), (1.3, -1.05, -0.2), "glow", rot=(-45, -70, 0))  # the right console's status MFD
    # the seat
    box((0.58, 0.07, 0.52), (0, -0.98, 0.05), "pad")
    box((0.3, 0.6, 0.3), (0, -1.35, 0.1), "dark")
    box((0.52, 0.8, 0.08), (0, -0.55, 0.37), "pad", rot=(-7, 0, 0))
    for s in (-1, 1):
        box((0.07, 0.3, 0.18), (s * 0.25, 0.02, 0.3), "pad")
    # the pilot, seated (hips on the pan, eye at the origin)
    if pilot:
      box((0.42, 0.62, 0.26), (0, -0.62, 0.2), "pilot")
      box((0.22, 0.25, 0.24), (0, -0.05, 0.18), "pilot")
      for s in (-1, 1):
        box((0.14, 0.14, 0.5), (s * 0.12, -0.92, -0.2), "pilot")
        box((0.13, 0.55, 0.14), (s * 0.15, -1.25, -0.48), "pilot")
    # the left wall: Ace's polaroid, the post-it, the pinup (cockpit.gd ACE_AT)
    quad_wall((0.46, 0.56), (-2.77, 0.45, 0.9), "photo", -1)
    quad_wall((0.3, 0.3), (-2.758, 0.145, 0.93), "postit", -1)
    quad_wall((0.84, 1.26), (-2.775, 0.4, 1.6), "pinup", -1)
    # the right wall: KeepsakePhoto.PLACES (wall / back / high) -- all three drawn, only one is ever used
    for at in ((2.77, 0.45, 0.9), (2.775, 0.4, 1.6), (2.77, 1.0, 1.25)):
        quad_wall((0.46, 0.56), at, "keep", 1)
    if slots:  # the proposed extra LEFT-wall photo slots
        for at in ((-2.77, 1.15, 0.8), (-2.77, -0.5, 0.95), (-2.77, 1.45, 1.65), (-2.77, 0.3, 2.15)):
            quad_wall((0.46, 0.56), at, "newslot", -1)
    # --- the proposal: the fold-down jump seat on the right wall, between the photo slots and under them ---
    JZ = 1.25  # centre along the wall (between "wall" z 0.9 and "back" z 1.6, under "high" z 1.25)
    if seat_state == "stowed":
        box((0.06, 0.45, 0.5), (2.76, -1.0, JZ), "seat")  # the pan folded up flat against the wall
        box((0.05, 0.08, 0.5), (2.765, -0.72, JZ), "web")  # the strap pack
    else:
        box((0.42, 0.06, 0.5), (2.6, -1.15, JZ), "seat")  # the pan, 0.6 m off the floor
        box((0.05, 0.5, 0.45), (2.78, -0.82, JZ), "pad")  # the back pad on the wall
        for zz in (-0.22, 0.22):
            box((0.03, 0.03, 0.03), (2.4, -1.15, JZ + zz), "dark")
            box((0.42, 0.02, 0.02), (2.6, -1.33, JZ + zz), "dark", rot=(0, 0, -25))  # the fold-down struts
        # the webbing: a cargo net from the wall (high, either side) to the floor rings in front of the seat
        anchors = [(2.8, -0.15, JZ - 0.42), (2.8, -0.15, JZ + 0.42), (2.8, -0.6, JZ - 0.42), (2.8, -0.6, JZ + 0.42)]
        rings = [(1.95, -1.64, JZ - 0.35), (1.95, -1.64, JZ + 0.35)]
        for a in anchors:
            for r in rings:
                av, rv = Vector(a), Vector(r)
                d = rv - av
                mid_p = (av + rv) * 0.5
                bpy.ops.mesh.primitive_cylinder_add(radius=0.012, depth=d.length)
                o = bpy.context.object
                o.location = g(tuple(mid_p))
                o.rotation_euler = g(tuple(d)).to_track_quat("Z", "Y").to_euler()
                o.data.materials.append(C["web"])
        box((0.02, 0.05, 0.9), (2.35, -0.55, JZ), "web")  # the chest strap across
        if passenger:
            # crouched on the pan: back to the wall, knees up, facing the pilot (-x)
            box((0.26, 0.55, 0.4), (2.62, -0.83, JZ), "mate")
            box((0.24, 0.24, 0.22), (2.6, -0.42, JZ), "mate")
            for zz in (-0.1, 0.1):
                box((0.42, 0.14, 0.14), (2.38, -1.0, JZ + zz), "mate", rot=(0, 0, 35))  # thighs up
                box((0.13, 0.5, 0.14), (2.17, -1.4, JZ + zz), "mate")  # shins down to the floor
    return hinge


def outside(front_open):
    # what's beyond the opened front: the hatch plate overhead, the ground 13 m down, a teammate, the ladder
    box((60, 0.1, 60), (0, -14.5, -20), "ground")
    box((3.0, 0.1, 2.4), (0, 2.6, -3.2), "hatch", rot=(60, 0, 0))  # the hatch's underside as an awning
    for s in (-1, 1):
        box((0.06, 13.0, 0.06), (s * 0.3, -8.0, -2.3), "ladder")
    for r in range(12):
        box((0.6, 0.03, 0.03), (0, -2.6 - r * 1.0, -2.3), "ladder")
    # the teammate walking in from the left front, the smoke of the fight behind
    if front_open >= 90:
        box((0.42, 0.6, 0.3), (0, -1.15, -2.25), "mate")  # at the top of the ladder: head and shoulders over the sill
        box((0.24, 0.25, 0.24), (0, -0.7, -2.2), "mate")
        for sx in (-0.25, 0.25):
            box((0.1, 0.1, 0.45), (sx, -0.98, -1.85), "mate")  # hands on the sill
    else:
        box((0.4, 1.7, 0.3), (-3.0, -13.6, -8.0), "mate")  # walking in to the ladder's foot
    for i in range(5):
        box((8 + i * 2, 10 + i * 2, 4), (-20 + i * 9, -8 + i * 1.5, -45 - i * 5), "smoke")


def int_views():
    reset()
    setup()
    cockpit(seat_state="down")
    cam((0, 6.5, 0.6), (0, 0, 0.6), ortho=6.6)
    shot("i1_plan_top")  # (orthographic, from above: no roof drawn? drawn but camera is below it)


ONLY_F = "--only-f" in sys.argv
if __name__ == "__main__" and not ONLY_F:
    # 1 top-down plan (no roof)
    reset(); setup(bg=(0.12, 0.13, 0.15))
    cockpit(roof=False)
    cam((0, 8.0, 0.4), (0, -1.0, 0.4), ortho=6.4)
    shot("i1_plan_top")
    # 2 from the pilot's eye, a free-look to the right and back (V held, ~ -125 deg)
    reset(); setup()
    cockpit(roof=True, pilot=False)
    cam((0.15, 0.0, -0.25), (1.64, -0.45, 1.15), fov=80)
    shot("i2_eye_right_back_occupied")
    reset(); setup()
    cockpit(roof=True, passenger=False, seat_state="stowed", pilot=False)
    cam((0.15, 0.0, -0.25), (1.64, -0.45, 1.15), fov=80)
    shot("i3_eye_right_back_stowed")
    # 4 from behind, high left (an outside-the-shell look at the whole layout)
    reset(); setup(bg=(0.12, 0.13, 0.15))
    cockpit(roof=False)
    cam((-1.6, 3.6, 4.6), (1.2, -0.9, 0.6), fov=62)
    shot("i4_rear_high_overview")
    # 5 the left wall's slots, from the eye (free-look left)
    reset(); setup()
    cockpit(roof=True, pilot=False)
    cam((-0.15, 0.1, -0.25), (-2.0, 0.3, 1.3), fov=75)
    shot("i5_eye_left_wall_slots")
if __name__ == "__main__":
    # the rest: first person: the front opening while seated
    seq = [(0, "dark", 0, "f1_screens_dark"), (35, "dark", 0, "f2_front_lifting"), (85, "dark", 0, "f3_front_open_ahead"),
           (85, "dark", -62, "f4_lean_to_the_sill_look_down"), (100, "dark", -30, "f5_mate_at_the_sill")]
    for deg, scr, pitch, name in seq:
        reset(); setup(bg=RGB["sky"])
        cockpit(front_open_deg=deg, screens=scr, pilot=False)
        outside(deg)
        lk = (0, math.sin(math.radians(pitch)) * 2.0, -math.cos(math.radians(pitch)) * 2.0)
        eye = (0, 0.0, 0.0) if pitch > -50 or "sill" in name and "lean" not in name else (0, -0.25, -1.35)  # (looking down: leaning out over the sill)
        cam(eye, tuple(Vector(eye) + Vector(lk)), fov=95)
        shot(name)
