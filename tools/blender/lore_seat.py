"""THE LORE COCKPIT, STAGE 2: THE SEAT (the Developer 2026-11-18: "ive done a crude cockpit seat thing, two versions on
textured one untextured. The leg area isnt very good, and the joysticks and buttons need removing (for now)").

blender -b --python tools/blender/lore_seat.py -- [--shots=<dir>]
  in:  models-inbox/lore_seat/Meshy_AI_Mecha_Throne_20261118_texture.fbx (+ its texture png), the Developer's
       Meshy seat (1.4M tris; the untextured copy is the same mesh)
  out: assets/cockpit/lore_seat.glb (objects "seat": the Meshy shell on its own UVs and texture,
       assets/cockpit/lore_seat_albedo.png; "cradles": the new leg cradles and the pedestal, vertex-coloured);
       scene assets/cockpit/src/lore_seat.blend

  1. decimated (plain collapse, the Meshy UVs kept: the Grappler v5 way) to about DEC_TRIS;
  2. the sticks and the button strips off the console arms: everything above the arms' top deck (model z 0.012) over
     the arms cut away and the holes capped, and the deck's texture under the button strips swapped for plain grey
     (its UVs moved onto a clean patch of the arm's outer face);
  3. the leg area off: everything ahead of the seat base (model y < LEG_CUT) cut away and capped;
  4. turned to face the cockpit's front and scaled (SCALE) so the pan's top sits under the pilot's hips (game y -0.95)
     and the backrest at the classic seat's back (game z 0.34);
  5. new leg cradles along the pilot's actual shins (CockpitBody rest: knees (+-0.16, -1.05, -0.28), ankles (+-0.18,
     -1.3, -0.7)): a light grey trough under each calf with a teal pad lining, a heel cup and toe guard, from a knee
     hinge on the seat's front; a pedestal from the seat's base down to the floor (y -1.65).
"""
import bmesh
import bpy
import math
import os
import sys
import mathutils

a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
SRC = os.path.join(ROOT, "models-inbox", "lore_seat", "Meshy_AI_Mecha_Throne_20261118_texture.fbx")  # (raw Meshy: models-inbox is not committed; the zip is art-inbox/cockpit lore/cockpit_textured_meshy.zip)
OUT = os.path.join(ROOT, "assets", "cockpit", "lore_seat.glb")
SHOTS = next((os.path.abspath(x.split("=", 1)[1]) for x in a if x.startswith("--shots=")), "")
DEC_TRIS = 60000
SCALE = 1.5
LEG_CUT = -0.22  # model y: the pan cut just behind the pilot's knees (game z -0.17; the knees at -0.28)
HIP_Y = -0.013  # model y under the pilot's hips (game z 0.14)
RAKE = 0.36  # the pan's front raked down (per m forward of the hips), as the classic seat: the thighs slope to the knees
ARM_X = (0.235, 0.445)  # model |x|: the console arms
ARM_Y = (-0.40, 0.13)  # model y: their deck, front to back
DECK_Z = 0.012  # model z: the deck's top (the sticks and the raised buttons above it)

V = mathutils.Vector
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.fbx(filepath=SRC)
seat = [o for o in bpy.context.scene.objects if o.type == "MESH"][0]
bpy.context.view_layer.objects.active = seat
seat.select_set(True)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
seat.name = seat.data.name = "seat"
n0 = len(seat.data.polygons)

# --- 1. decimate ---------------------------------------------------------------------------------------------------
md = seat.modifiers.new("dec", "DECIMATE")
md.ratio = DEC_TRIS / max(1, sum(len(p.vertices) - 2 for p in seat.data.polygons))
bpy.ops.object.modifier_apply(modifier=md.name)
print("SEAT decimated", n0, "->", len(seat.data.polygons))

bm = bmesh.new()
bm.from_mesh(seat.data)
uvl = bm.loops.layers.uv.active
for v in bm.verts:  # (the rake: the pan and its bolsters ahead of the hips, eased out toward the console arms)
    if v.co.y < HIP_Y and v.co.z > -0.33:
        k = min(1.0, max(0.0, (0.235 - abs(v.co.x)) / 0.035))
        v.co.z -= RAKE * (HIP_Y - v.co.y) * k


def in_arms(c):
    return ARM_X[0] <= abs(c.x) <= ARM_X[1] and ARM_Y[0] <= c.y <= ARM_Y[1]


# --- 2. the sticks and buttons -------------------------------------------------------------------------------------
# (the whole deck off, the sticks, keys and their moulded wells with it: a new flat deck slab goes on in step 5)
DECK_CUT = -0.04
def deck_zone(c):
    if not (ARM_X[0] <= abs(c.x) <= ARM_X[1]) or c.z <= DECK_CUT:
        return False
    return ARM_Y[0] <= c.y <= (0.3 if abs(c.x) >= 0.33 else ARM_Y[1])
bmesh.ops.delete(bm, geom=[f for f in bm.faces if deck_zone(f.calc_center_median())], context="FACES")
# --- 3. the legs -----------------------------------------------------------------------------------------------------
# (only the pan and the legs: the console arms keep their fronts, model y -0.40)
_lg = [f for f in bm.faces if abs(f.calc_center_median().x) < ARM_X[0] or f.calc_center_median().y < -0.4]
_lv = list({v for f in _lg for v in f.verts})
_le = list({e for f in _lg for e in f.edges})
res = bmesh.ops.bisect_plane(bm, geom=_lv + _le + _lg, plane_co=(0.0, LEG_CUT, 0.0), plane_no=(0.0, 1.0, 0.0), clear_inner=True)
bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
import numpy as np
_t = bpy.data.images.load(os.path.join(os.path.dirname(SRC), "Meshy_AI_Mecha_Throne_20261118_texture.png"))
TW, TH = _t.size
TX = np.array(_t.pixels[:], dtype=np.float32).reshape(TH, TW, 4)


def tex_at(f):
    uv = sum((lp[uvl].uv for lp in f.loops), V((0.0, 0.0))) / len(f.loops)
    px = TX[min(TH - 1, max(0, int(uv.y * TH))), min(TW - 1, max(0, int(uv.x * TW)))]
    return px[:3]


def is_control(f):  # (a key, a lamp, a screen: saturated or near black)
    c = tex_at(f)
    return (c.max() - c.min()) > 0.25 or c.max() < 0.1  # (the teal pads, ~0.2 saturation, stay)


ARM_WIDE = lambda c: 0.2 <= abs(c.x) <= 0.45 and -0.5 <= c.y <= 0.45 and c.z > -0.1

# the keys themselves: raised blocks just above the deck (model z -0.03..0.05), further back than the sticks' cut too
KEYS = lambda c: 0.2 <= abs(c.x) <= 0.45 and -0.5 <= c.y <= 0.3 and -0.03 <= c.z <= 0.05
bmesh.ops.delete(bm, geom=[f for f in bm.faces if KEYS(f.calc_center_median()) and is_control(f) and not deck_zone(f.calc_center_median())], context="FACES")
bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")

# cap the cuts: the open boundary loops near the cut planes only
bnd = [e for e in bm.edges if e.is_boundary and ((e.verts[0].co + e.verts[1].co) / 2).y < LEG_CUT + 0.05]
res = bmesh.ops.holes_fill(bm, edges=bnd, sides=0)
caps = res["faces"]
# the deck's plain grey: a clean patch on an arm's outer face (|x| ~0.43, facing out, mid height)
clean = [f for f in bm.faces if abs(f.calc_center_median().x) > 0.42 and abs(f.normal.x) > 0.9 and -0.3 < f.calc_center_median().z < -0.1 and ARM_Y[0] < f.calc_center_median().y < ARM_Y[1]]
cuv = V((0.0, 0.0))
if clean:
    for f in clean:
        cuv += sum((lp[uvl].uv for lp in f.loops), V((0.0, 0.0))) / len(f.loops)
    cuv /= len(clean)
deck = [f for f in bm.faces if in_arms(f.calc_center_median()) and f.normal.z > 0.45 and f.calc_center_median().z > DECK_Z - 0.09] + caps
deck += [f for f in bm.faces if ARM_WIDE(f.calc_center_median()) and is_control(f)]  # (any facing: the keys' sides too)
for f in deck:
    for lp in f.loops:  # (a tiny spread round the clean UV: the grey's own grain, not one flat pixel)
        lp[uvl].uv = cuv + V(((lp.vert.co.x % 0.05) * 0.02, (lp.vert.co.y % 0.05) * 0.02))
print("SEAT cut: capped", len(caps), "deck faces regreyed", len(deck), "clean patch", len(clean))
bm.to_mesh(seat.data)
bm.free()

# --- 4. into the cockpit's space -------------------------------------------------------------------------------------
# (Blender: the game's -z forward is +y; the model faces -y, so turned 180; its pan top (model z -0.13) and backrest
# foot (model y 0.12) onto the classic seat's: Blender (y -0.34, z -0.95))
seat.rotation_euler = (0.0, 0.0, math.pi)
seat.scale = (SCALE,) * 3
seat.location = (0.0, -0.34 + 0.12 * SCALE, -0.95 + 0.13 * SCALE)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)


# --- 5. the new leg cradles and the pedestal ------------------------------------------------------------------------
def bl(p):  # game -> Blender
    return (p[0], -p[2], p[1])


C_GREY = (0.3, 0.31, 0.33)  # (the darkened seat's light grey)
C_GREY2 = (0.2, 0.21, 0.23)
C_TEAL = (0.03, 0.09, 0.12)
C_DARK = (0.06, 0.07, 0.08)
CB = bmesh.new()
CCOL = CB.loops.layers.color.new("Col")


def hull(pts, c, mirror=False):
    for sgn in ((1.0, -1.0) if mirror else (1.0,)):
        tb = bmesh.new()
        vs = [tb.verts.new(bl((sgn * x, y, z))) for (x, y, z) in pts]
        res = bmesh.ops.convex_hull(tb, input=vs)
        bmesh.ops.delete(tb, geom=list({e for e in res["geom_interior"] + res["geom_unused"] if isinstance(e, bmesh.types.BMVert)}), context="VERTS")
        bmesh.ops.recalc_face_normals(tb, faces=tb.faces[:])
        m = {v: CB.verts.new(v.co) for v in tb.verts}
        for f in tb.faces:
            nf = CB.faces.new([m[v] for v in f.verts])
            for lp in nf.loops:
                lp[CCOL] = (*c, 1.0)
        tb.free()


def ring(c, axis, r, n=16):
    c, axis = V(c), V(axis).normalized()
    u = axis.orthogonal().normalized()
    w = axis.cross(u)
    return [tuple(c + (u * math.cos(2 * math.pi * k / n) + w * math.sin(2 * math.pi * k / n)) * r) for k in range(n)]


KNEE, ANKLE = V((0.16, -1.05, -0.28)), V((0.18, -1.3, -0.7))
SHIN = (ANKLE - KNEE).normalized()
DOWN = V((0.0, -SHIN.z, SHIN.y)).normalized() * -1.0  # (under the shin, toward the floor and back)
if DOWN.y > 0:
    DOWN = -DOWN
OUT_ = V((1.0, 0.0, 0.0))
SHIN_R = 0.07  # (the cockpit body's calf, about)
for sx in (-1.0, 1.0):
    k = V((KNEE.x * sx, KNEE.y, KNEE.z))
    an = V((ANKLE.x * sx, ANKLE.y, ANKLE.z))
    o = OUT_ * sx
    # the shin shell (GPT 2026-11-18: "substantial articulated shin shells with broad foot housings"), in convex parts:
    # a deep floor under the calf, a tall outer wall, a low inner wall, the teal gel lining
    def sec(ok, dd, p):  # (a point off the shin's axis at p: ok outboard, dd down)
        return tuple(p + o * ok + DOWN * dd)
    st = (k - SHIN * 0.05, an + SHIN * 0.06)
    pts = []
    for p in st:
        for ang in range(0, 181, 15):
            r = math.radians(ang)
            pts.append(sec(0.015 + math.cos(r) * 0.15, SHIN_R + 0.005 + math.sin(r) * 0.1, p))
    hull(pts, C_GREY)
    hull([sec(ok, dd, p) for p in st for ok in (0.115, 0.17) for dd in (-0.07, SHIN_R + 0.06)] + [sec(0.15, -0.085, p) for p in st], C_GREY)
    hull([sec(ok, dd, p) for p in st for ok in (-0.14, -0.1) for dd in (SHIN_R - 0.035, SHIN_R + 0.06)], C_GREY)
    hull([sec(ok, dd, p) for p in (k + SHIN * 0.02, an - SHIN * 0.02) for ok in (-0.09, 0.11) for dd in (SHIN_R - 0.01, SHIN_R + 0.008)], C_TEAL)
    hull([sec(0.112, dd, p) for p in (k + SHIN * 0.06, an - SHIN * 0.06) for dd in (-0.04, SHIN_R - 0.02)] + [sec(0.116, dd, p) for p in (k + SHIN * 0.06, an - SHIN * 0.06) for dd in (-0.04, SHIN_R - 0.02)], C_TEAL)  # (the wall's lining)
    # the foot housing round the boot on its pedal: walls either side, a sole plate, a toe cap with a lamp
    f = an + V((0.0, -0.1, -0.07))
    hull([tuple(f + V((sx * dx, dy, dz))) for dx in (0.12, 0.17) for dy in (-0.14, 0.09) for dz in (-0.17, 0.1)], C_GREY)
    hull([tuple(f + V((sx * dx, dy, dz))) for dx in (-0.145, -0.1) for dy in (-0.14, 0.0) for dz in (-0.17, 0.06)], C_GREY)
    hull([tuple(f + V((sx * dx, dy, dz))) for dx in (-0.145, 0.17) for dy in (-0.17, -0.13) for dz in (-0.17, 0.1)], C_GREY2)
    hull([tuple(f + V((sx * dx, dy, dz))) for dx in (-0.145, 0.17) for dy in (-0.17, -0.02) for dz in (-0.23, -0.17)], C_GREY)
    hull([tuple(f + V((sx * dx, dy, dz))) for dx in (-0.1, 0.12) for dy in (-0.14, -0.04) for dz in (-0.172, -0.168)], C_TEAL)
    hull([tuple(f + V((sx * dx, dy, dz))) for dx in (-0.08, 0.1) for dy in (-0.035, -0.02) for dz in (-0.225, -0.19)], (0.2, 0.7, 0.9))  # (the toe lamp)
    # the knee pivot: a broad drum on the shell's outer wall, and its bridge back to the seat's flank
    pc = k + o * 0.14 + DOWN * 0.03
    hull(ring(pc + o * -0.025, (1.0, 0.0, 0.0), 0.09) + ring(pc + o * 0.07, (1.0, 0.0, 0.0), 0.09), C_GREY2)
    hull(ring(pc + o * 0.072, (1.0, 0.0, 0.0), 0.055) + ring(pc + o * 0.08, (1.0, 0.0, 0.0), 0.055), C_DARK)
    hull([tuple(pc + o * dx + V((0.0, dy, dz))) for dx in (-0.01, 0.06) for dy in (-0.06, 0.06) for dz in (0.0, 0.3)], C_GREY2)
# the pedestal: from under the seat's base to the floor, on its rails
sb = min((seat.matrix_world @ v.co).z for v in seat.data.vertices)  # (Blender z: the base's bottom)
hull([(x, y, z) for x in (-0.22, 0.22) for (y, z) in ((sb + 0.05, 0.0), (sb + 0.05, 0.45), (-1.62, -0.05), (-1.62, 0.5))], C_GREY2)
for sx in (-1.0, 1.0):
    hull([(sx * x, y, z) for x in (0.2, 0.3) for y in (-1.65, -1.6) for z in (-0.2, 0.8)], C_DARK)
# the console arms' new decks (model space -> game: turned 180, SCALE, the seat's offset; Blender -> game: (x, z, -y))
def m2g(x, y, z):
    bx, by, bz = -x * SCALE, -y * SCALE + (-0.34 + 0.12 * SCALE), z * SCALE + (-0.95 + 0.13 * SCALE)
    return (bx, bz, -by)
for sx in (-1.0, 1.0):
    for (x0, x1, y0, y1, zt) in ((ARM_X[0] - 0.004, ARM_X[1] + 0.004, ARM_Y[0] - 0.004, ARM_Y[1], 0.012), (0.33, ARM_X[1] + 0.004, ARM_Y[1] - 0.01, 0.3, -0.005)):
        ch = 0.014  # (chamfered all round, its front edge sloping down a touch: GPT 2026-11-18 "plain rectangular slabs")
        pts = []
        for x in (x0, x1):
            for y in (y0, y1):
                for z in (DECK_CUT - 0.01, zt - (0.012 if y == y0 else 0.0)):
                    dx, dy, dz = (ch if x == x0 else -ch), (ch if y == y0 else -ch), (ch if z < 0.0 and z == DECK_CUT - 0.01 else -ch)
                    pts += [m2g(sx * (x + dx), y, z), m2g(sx * x, y + dy, z), m2g(sx * x, y, z + dz)]
        hull(pts, C_GREY)
        zp = zt + 0.002
        hull([m2g(sx * x, y, z) for x in (x0 + 0.03, x1 - 0.03) for y in (y0 + 0.06, y1 - 0.03) for z in (zp, zt - 0.006)], C_GREY2)  # (an inset panel on top)
me = bpy.data.meshes.new("cradles")
CB.to_mesh(me)
CB.free()
for p in me.polygons:
    p.use_smooth = False
cr = bpy.data.objects.new("cradles", me)
bpy.context.scene.collection.objects.link(cr)
bv = cr.modifiers.new("soft", "BEVEL")  # (rounded edges, the Meshy seat's soft moulding)
bv.width = 0.012
bv.segments = 3
bv.limit_method = "ANGLE"
bpy.context.view_layer.objects.active = cr
bpy.ops.object.select_all(action="DESELECT")
cr.select_set(True)
bpy.ops.object.modifier_apply(modifier=bv.name)
for p in me.polygons:
    p.use_smooth = True
print("SEAT base bottom (game y)", round(sb, 3), "seat tris", sum(len(p.vertices) - 2 for p in seat.data.polygons), "cradle tris", sum(len(p.vertices) - 2 for p in me.polygons))

# --- out: the texture beside the glb; the glb without materials (the game sets its own) -----------------------------
tex = os.path.join(os.path.dirname(SRC), "Meshy_AI_Mecha_Throne_20261118_texture.png")
import shutil
SEAT_DARK = 0.55  # (the pod is dim: the Developer 2026-11-18 "darken it a lot")
_img = bpy.data.images.load(tex)
import numpy as np
_px = np.array(_img.pixels[:], dtype=np.float32).reshape(-1, 4)
_px[:, :3] *= SEAT_DARK
_img.pixels[:] = _px.reshape(-1)
_img.filepath_raw = os.path.join(ROOT, "assets", "cockpit", "lore_seat_albedo.png")
_img.file_format = "PNG"
_img.save()
for _m in seat.data.materials:  # (only the image feeding the base colour: the FBX's image nodes aren't named by role)
    for _n in _m.node_tree.nodes:
        if _n.type == "BSDF_PRINCIPLED" and _n.inputs["Base Color"].is_linked:
            _src = _n.inputs["Base Color"].links[0].from_node
            if _src.type == "TEX_IMAGE":
                _src.image = _img
mats = list(seat.data.materials)
seat.data.materials.clear()
bpy.ops.object.select_all(action="DESELECT")
seat.select_set(True)
cr.select_set(True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_apply=True, export_materials="NONE", export_vertex_color="ACTIVE", export_active_vertex_color_when_no_material=True)
for m in mats:
    seat.data.materials.append(m)
print("WROTE", OUT)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT, "assets", "cockpit", "src", "lore_seat.blend"))

# --- shots: the seat in the module, from the eye and from outside ---------------------------------------------------
if SHOTS:
    os.makedirs(SHOTS, exist_ok=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, "assets", "cockpit", "lore_module.glb"))
    alb = bpy.data.images.load(os.path.join(ROOT, "assets", "cockpit", "lore_module_albedo.png"))
    mt = bpy.data.materials.new("modtex")
    mt.use_nodes = True
    mt.use_backface_culling = True
    it = mt.node_tree.nodes.new("ShaderNodeTexImage")
    it.image = alb
    mt.node_tree.links.new(it.outputs[0], mt.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
    mg = bpy.data.materials.new("glow")
    mg.use_nodes = True
    cg = mg.node_tree.nodes.new("ShaderNodeVertexColor")
    eg = mg.node_tree.nodes.new("ShaderNodeEmission")
    eg.inputs[1].default_value = 2.5
    mg.node_tree.links.new(cg.outputs[0], eg.inputs[0])
    mg.node_tree.links.new(eg.outputs[0], mg.node_tree.nodes["Material Output"].inputs[0])
    mv = bpy.data.materials.new("vc")
    mv.use_nodes = True
    cv = mv.node_tree.nodes.new("ShaderNodeVertexColor")
    cv.layer_name = "Col"
    mv.node_tree.links.new(cv.outputs[0], mv.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
    mv.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.55
    for ob in bpy.context.scene.objects:
        if ob.type != "MESH" or ob in (seat,):
            continue
        ob.data.materials.clear()
        ob.data.materials.append(mt if ob.name.startswith("module") else mg if ob.name.startswith("glow") else mv)
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x, sc.render.resolution_y = 1600, 1000
    sc.view_settings.view_transform = "Standard"
    w = bpy.data.worlds.new("w")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.02, 0.02, 0.03, 1)
    sc.world = w
    for p, e, c in (((0, 0.4, -0.4), 32, (0.6, 0.72, 1.0)), ((0, -0.9, -0.9), 18, (0.55, 0.72, 1.0)), ((0, 0.4, 0.6), 16, (0.6, 0.7, 1.0)),
                    ((0.9, 0.3, -0.6), 10, (0.5, 0.75, 1.0)), ((-0.9, 0.3, -0.6), 10, (0.5, 0.75, 1.0)), ((0, -0.4, -0.5), 14, (0.7, 0.8, 1.0))):
        ld = bpy.data.lights.new("l", "POINT")
        ld.energy = e
        ld.color = c
        ld.use_shadow = False
        lo = bpy.data.objects.new("l", ld)
        lo.location = bl(p)
        sc.collection.objects.link(lo)
    cd = bpy.data.cameras.new("c")
    cd.clip_start = 0.02
    cam = bpy.data.objects.new("c", cd)
    sc.collection.objects.link(cam)
    sc.camera = cam

    def shot(name, pos, look, fov=80.0, hide=()):
        cam.location = bl(pos)
        d = V(bl(look)) - V(bl(pos))
        cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
        cd.angle = math.radians(fov)
        for ob in sc.objects:
            if ob.type == "MESH":
                ob.hide_render = any(ob.name.startswith(h) for h in hide)
        sc.render.filepath = os.path.join(SHOTS, name + ".png")
        bpy.ops.render.render(write_still=True)

    shot("eye_down", (0, 0, 0), (0, -0.9, -0.55), fov=90)
    shot("eye_left", (0, 0, 0), (-1, -0.5, -0.1), fov=90)
    shot("eye_back_right", (0, 0, 0), (0.8, -0.3, 0.9), fov=90)
    shot("seat_front34", (1.6, -0.2, -2.2), (0, -0.85, 0.0), fov=50, hide=("module", "glass", "glow"))
    shot("seat_side", (2.6, -0.7, -0.2), (0, -0.85, -0.2), fov=50, hide=("module", "glass", "glow"))
    shot("seat_back34", (-1.5, 0.4, 1.9), (0, -0.8, 0.0), fov=50, hide=("module", "glass", "glow"))
