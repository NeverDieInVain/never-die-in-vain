"""THE SEAWALL's lift pad (the Developer 2026-11-03: "an elevator / flat top to part of the mountain bit for TSF's to land,
elevator would in theory raise and lower down to a fortified hangar type area for refuels"): a fortified lift tower on the
east mountain's top. Its roof is the landing deck: a 76 m square elevator platform (hazard-striped) set flush in a wide
concrete roof ring, the lift's machinery houses at two corners, a control tower and two floodlight masts. Under the roof,
LIFT_H m down, the HANGAR: a lit concrete hall the platform drops into, the reloading frame (scripts/resupply.gd) riding
on the platform, fuel tanks and ammunition stacks in the side bays under the ring, the supply trucks' door on the east
side. Concrete from assets/seawall/concrete.png.

v2 (2026-11-05, the Developer: "high quality, cinematic, atmospheric and anime-realistic"; GPT's review: "flat grey slabs,
a featureless box, simple pole/tower ... placeholder-grade"): the sizes kept (the solids and the lift run on them),
everything dressed: the launch tubes' textures (assets/seawall/tubes/: panelled concrete, the scorched deck, riveted
steel, grating, signs), buttressed walls and a parapet, the roof ring's deck painted with its bays and lanes, proper
machinery houses (louvres, doors, roof units, a stair), a control tower with a glazed cab, a balcony, an antenna and a
radar, lattice floodlight masts with four-lamp heads and red beacons (scripts/seawall_site.gd hangs real lights on
them), blast walls, railings, a windsock, a tug and a bowser parked on the ring, ammunition and fuel drums.

    blender -b -P tools/blender/seawall_lift.py

Godot axes (Blender y = -Godot z); origin: the hangar floor at its middle (the pad's level ground). Writes
assets/seawall/lift_deck.glb (the tower and the hangar) and assets/seawall/lift_platform.glb (the moving platform, its
origin the platform's top surface at its middle); scripts/seawall_site.gd places them at the zone's "lift_deck" feature,
moves the platform and keeps its sizes in step with these (LIFT_* there).
"""
import bpy
import bmesh
import math
import os

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "seawall", "lift_deck.glb")
OUT_P = os.path.join(ROOT, "assets", "seawall", "lift_platform.glb")
TEX = os.path.join(ROOT, "assets", "seawall", "concrete.png")
TD = os.path.join(ROOT, "assets", "seawall", "tubes")

H = 430.0  # the roof (the landing deck, on the mountain's summit) over the hangar floor (36 till 2026-11-06: a tower on a pad)
HALL = 36.0  # the hangar's ceiling, the shaft above it
APRON = 130.0  # the summit deck's half-size, round the tower's top (it covers the pit the heightmap drops into)
P = 38.0  # the platform's half-size
G = 1.5  # the shaft's gap round it
I = 52.0  # the hangar's inner half-size (the side bays under the roof ring: P + G .. I)
W = 6.0  # the walls' thickness
SLAB = 4.0  # the roof ring's thickness
DOOR = (38.0, 52.0, 14.0)  # the trucks' door in the east (+x) wall: z from, z to, height


def mat(name, rgb, rough=0.9, emit=0.0, tex=None, tile=30.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*rgb, 1.0)
    b.inputs["Roughness"].default_value = rough
    if emit > 0.0:
        b.inputs["Emission Color"].default_value = (*rgb, 1.0)
        b.inputs["Emission Strength"].default_value = emit
    if tex:
        t = m.node_tree.nodes.new("ShaderNodeTexImage")
        t.image = bpy.data.images.load(tex)
        m.node_tree.links.new(t.outputs["Color"], b.inputs["Base Color"])
    m["tile"] = tile
    return m


conc = mat("lift_wall", (1, 1, 1), tex=os.path.join(TD, "wall.png"), tile=12.0)  # (the panelled concrete)
conc_in = mat("lift_wall_in", (1, 1, 1), tex=os.path.join(TD, "wall.png"), tile=12.0)
floor_m = mat("hangar_floor", (1, 1, 1), 0.8, tex=os.path.join(TD, "floor.png"), tile=24.0)
deck_m = mat("lift_deck_top", (1, 1, 1), 0.8, tex=os.path.join(TD, "floor.png"), tile=20.0)  # (the roof ring's top: the scorched deck)
steel = mat("deck", (1, 1, 1), 0.6, tex=os.path.join(TD, "steel.png"), tile=6.0)
plat_m = mat("plat_deck", (1, 1, 1), 0.55, tex=os.path.join(TD, "steel.png"), tile=19.0)  # (the platform: heavy plates ~9.5 m)
amber_l = mat("amber_lamp", (1.0, 0.62, 0.12), 0.4, emit=3.0)
grate = mat("grating", (1, 1, 1), 0.6, tex=os.path.join(TD, "grating.png"), tile=2.5)
rail_m = mat("rail", (0.3, 0.31, 0.32), 0.45)
dark = mat("dark", (0.07, 0.075, 0.085))
white_l = mat("paint_white", (0.85, 0.86, 0.84), 0.7)
rib = mat("rib", (0.22, 0.24, 0.26), 0.5)
haz = mat("hazard", (0.88, 0.68, 0.08))
haz_k = mat("hazard_k", (0.08, 0.08, 0.08))
lamp = mat("lamp", (1.0, 0.95, 0.8), 0.3, emit=3.0)
strip = mat("strip", (1.0, 0.92, 0.75), 0.3, emit=5.0)
red = mat("warn", (1.0, 0.15, 0.1), 0.3, emit=6.0)
glass = mat("glass", (0.25, 0.45, 0.55), 0.2, emit=1.5)
tank_m = mat("tank", (1, 1, 1), 0.5, tex=os.path.join(TD, "steel.png"), tile=6.0)
crate = mat("crate", (1, 1, 1), 0.8, tex=os.path.join(TD, "steel.png"), tile=3.0)
door_m = mat("door", (1, 1, 1), 0.6, tex=os.path.join(TD, "steel.png"), tile=6.0)
pipe_y = mat("pipe_yellow", (0.66, 0.54, 0.24), 0.6)

_all = []


def box(name, x0, x1, y0, y1, z0, z1, m, coll=None):
    """Godot-axes box (x across, y up, z along)."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co.x = x0 + (v.co.x + 0.5) * (x1 - x0)
        gz = z0 + (v.co.y + 0.5) * (z1 - z0)
        v.co.y = -gz
        v.co.z = y0 + (v.co.z + 0.5) * (y1 - y0)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(m)
    me.uv_layers.new(name="UVMap")
    for poly in me.polygons:
        n = poly.normal
        ax = max(range(3), key=lambda i: abs(n[i]))
        for li in poly.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co
            u, v = (co.x, co.y) if ax == 2 else ((co.x, co.z) if ax == 1 else (co.y, co.z))
            tile = float(m.get("tile", 30.0))
            me.uv_layers.active.data[li].uv = (u / tile, v / tile)
    ob = bpy.data.objects.new(name, me)
    (coll or bpy.context.scene.collection).objects.link(ob)
    _all.append(ob)
    return ob


def cyl(name, x, y0, y1, z, r, m, coll=None, axis="y"):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=12, radius1=r, radius2=r, depth=1.0)
    for v in bm.verts:
        a, b, c = v.co.x, v.co.y, v.co.z + 0.5  # (c: 0..1 along the axis)
        if axis == "y":
            gx, gy, gz = x + a, y0 + c * (y1 - y0), z + b
        else:  # along Godot z (a tank on its side)
            gx, gy, gz = x + a, y0 + b, z + (c - 0.5) * (y1 - y0)  # (y0: its centre's height; y1 - y0: its length)
        v.co.x, v.co.y, v.co.z = gx, -gz, gy
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(m)
    me.uv_layers.new(name="UVMap")
    tile = float(m.get("tile", 30.0))
    import math as _m
    for poly in me.polygons:
        for li in poly.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co
            if axis == "y":
                u, v = _m.atan2(-co.y - z, co.x - x) * r, co.z
            else:
                u, v = _m.atan2(co.z - y0, co.x - x) * r, -co.y
            me.uv_layers.active.data[li].uv = (u / tile, v / tile)
    ob = bpy.data.objects.new(name, me)
    (coll or bpy.context.scene.collection).objects.link(ob)
    _all.append(ob)
    return ob


def slab_rot(name, cx, cy, cz, sx, sy, sz, yaw, m, coll=None):
    """A box sx x sy x sz centred at (cx, cy, cz), turned yaw rad about up (Godot axes)."""
    o = box(name, -sx / 2, sx / 2, -sy / 2, sy / 2, -sz / 2, sz / 2, m, coll)
    ca, sa = math.cos(yaw), math.sin(yaw)
    for v in o.data.vertices:
        gx, gz, gy = v.co.x, -v.co.y, v.co.z
        rx, rz = gx * ca + gz * sa, -gx * sa + gz * ca
        v.co.x, v.co.y, v.co.z = cx + rx, -(cz + rz), cy + gy
    return o


S = P + G  # the shaft's inner half-size
O = I + W  # the walls' outer half-size
tower = bpy.data.collections.new("tower")
bpy.context.scene.collection.children.link(tower)
plat = bpy.data.collections.new("platform")
bpy.context.scene.collection.children.link(plat)

# --- THE TOWER ---
# The walls (down into the hillside: the pad's edge falls away), the east one round the trucks' door.
box("wall_n", -O, O, -10.0, H + 1.5, -O, -I, conc, tower)
box("wall_s", -O, O, -10.0, H + 1.5, I, O, conc, tower)
box("wall_w", -O, -I, -10.0, H + 1.5, -I, I, conc, tower)
box("wall_e0", I, O, -10.0, H + 1.5, -I, DOOR[0], conc, tower)
box("wall_e1", I, O, DOOR[2], H + 1.5, DOOR[0], DOOR[1], conc, tower)
box("door_rail", I - 0.4, O + 0.4, DOOR[2], DOOR[2] + 1.2, DOOR[0] - 0.6, DOOR[1] + 0.6, haz, tower)
# The inner faces' darker skin (the hall, out of the sun).
for nm, x0, x1, z0, z1 in (("in_n", -I, I, -I, -I + 0.2), ("in_s", -I, I, I - 0.2, I), ("in_w", -I, -I + 0.2, -I, I),
                           ("in_e", I - 0.2, I, -I, DOOR[0])):
    box(nm, x0, x1, 0.0, H - SLAB, z0, z1, conc_in, tower)
# The roof ring (the landing deck round the shaft), its top flush with the platform's when up.
box("roof_n", -I, I, H - SLAB, H, -I, -S, conc, tower)
box("roof_s", -I, I, H - SLAB, H, S, I, conc, tower)
box("roof_w", -I, -S, H - SLAB, H, -S, S, conc, tower)
box("roof_e", S, I, H - SLAB, H, -S, S, conc, tower)
for nm, x0, x1, z0, z1 in (("rt_n", -O, O, -O, -S), ("rt_s", -O, O, S, O), ("rt_w", -O, -S, -S, S), ("rt_e", S, O, -S, S)):
    box(nm, x0, x1, H - 0.02, H + 0.02, z0, z1, deck_m, tower)  # (the deck's skin over the ring and the walls' tops)
# The shaft's edge: hazard stripes round it on the roof, red warning lamps at its corners.
for side in range(4):
    n = int(2 * S // 4.0)
    for k in range(n):
        a = -S + k * 4.0
        m = haz if k % 2 == 0 else haz_k
        if side == 0:
            box("rz%d_%d" % (side, k), a, a + 4.0, H, H + 0.05, -S - 1.5, -S, m, tower)
        elif side == 1:
            box("rz%d_%d" % (side, k), a, a + 4.0, H, H + 0.05, S, S + 1.5, m, tower)
        elif side == 2:
            box("rz%d_%d" % (side, k), -S - 1.5, -S, H, H + 0.05, a, a + 4.0, m, tower)
        else:
            box("rz%d_%d" % (side, k), S, S + 1.5, H, H + 0.05, a, a + 4.0, m, tower)
for sx in (-1, 1):
    for sz in (-1, 1):
        box("warn_%d_%d" % (sx, sz), sx * (S + 2.5) - 0.6, sx * (S + 2.5) + 0.6, H, H + 1.6, sz * (S + 2.5) - 0.6, sz * (S + 2.5) + 0.6, red, tower)
# The guide rails down the shaft's corners (in the gap: yellow and black).
for sx in (-1, 1):
    for sz in (-1, 1):
        x = sx * (S - 0.5)
        z = sz * (S - 0.5)
        for k in range(int(H // 4.0)):
            box("rail_%d_%d_%d" % (sx, sz, k), x - 0.5, x + 0.5, k * 4.0, k * 4.0 + 4.0, z - 0.5, z + 0.5, haz if k % 2 == 0 else haz_k, tower)
# THE SHAFT (the Developer 2026-11-06: "the elevator is on top and brings down into a shared hangar area"): from the hangar's ceiling up
# through the mountain to the roof ring, a lining the platform just clears, ribbed every 20 m, a ring of work lamps every 40 m and
# level numbers' hazard bands: the ride down is a long way.
for nm, x0, x1, z0, z1 in (("liner_n", -I, I, -I, -S), ("liner_s", -I, I, S, I), ("liner_w", -I, -S, -S, S), ("liner_e", S, I, -S, S)):
    box(nm, x0, x1, HALL, H - SLAB, z0, z1, conc_in, tower)
y = HALL + 12.0
k = 0
while y < H - 12.0:
    for sx in (-1.0, 1.0):
        box("rib_x%d_%d" % (sx, k), sx * S - 0.5, sx * S + 0.5, y, y + 1.2, -S, S, dark, tower)
        box("rib_z%d_%d" % (sx, k), -S, S, y, y + 1.2, sx * S - 0.5, sx * S + 0.5, dark, tower)
    if k % 2 == 0:
        for sx in (-1.0, 1.0):
            box("lamp_x%d_%d" % (sx, k), sx * (S - 0.6) - 0.15, sx * (S - 0.6) + 0.15, y + 1.3, y + 1.9, -30.0, 30.0, lamp, tower)
            box("lamp_z%d_%d" % (sx, k), -30.0, 30.0, y + 1.3, y + 1.9, sx * (S - 0.6) - 0.15, sx * (S - 0.6) + 0.15, lamp, tower)
    if k % 4 == 1:
        for sx in (-1.0, 1.0):
            box("band_x%d_%d" % (sx, k), sx * (S - 0.3) - 0.1, sx * (S - 0.3) + 0.1, y + 3.0, y + 5.0, -S, S, haz, tower)
    y += 20.0
    k += 1
# THE SUMMIT DECK round the tower's top: over the pit in the heightmap, out to the levelled summit; edge lamps.
for nm, x0, x1, z0, z1 in (("apron_n", -APRON, APRON, -APRON, -O), ("apron_s", -APRON, APRON, O, APRON), ("apron_w", -APRON, -O, -O, O), ("apron_e", O, APRON, -O, O)):
    box(nm, x0, x1, H - 16.0, H - 0.02, z0, z1, conc, tower)  # (a skirt down to the levelled ground, 8 m under the deck: the terrain's relief never over it)
    box(nm + "_skin", x0, x1, H - 0.02, H + 0.02, z0, z1, deck_m, tower)
for t in range(-120, 121, 40):
    for a0, b0 in ((t, -APRON + 1.0), (t, APRON - 1.0), (-APRON + 1.0, t), (APRON - 1.0, t)):
        box("edge_%d_%d" % (a0, b0), a0 - 0.5, a0 + 0.5, H, H + 0.5, b0 - 0.5, b0 + 0.5, red, tower)
# THE SHARED HANGAR: the launch tubes' four blast doors in its west wall (the bores run on out of it to the sea cliff): the same hall
# the flight's machines launch from and come back to.
for k, zc in enumerate((-45.0, -15.0, 15.0, 45.0)):
    box("bdoor%d" % k, -I, -I + 0.5, 0.0, 28.0, zc - 11.0, zc + 11.0, steel, tower)
    box("bdoor%d_seam" % k, -I + 0.5, -I + 0.6, 0.0, 28.0, zc - 0.15, zc + 0.15, dark, tower)
    box("bdoor%d_lintel" % k, -I, -I + 0.7, 28.0, 30.0, zc - 12.0, zc + 12.0, haz, tower)
    for sg in (-1.0, 1.0):
        box("bdoor%d_jamb%d" % (k, sg), -I, -I + 0.7, 0.0, 28.0, zc + sg * 11.5 - 0.5, zc + sg * 11.5 + 0.5, haz, tower)
    box("bdoor%d_lamp" % k, -I + 0.5, -I + 0.8, 30.5, 31.5, zc - 1.0, zc + 1.0, red, tower)
# THE OUTSIDE OF THE TOWER: buttresses down every wall face, a course line, the drain streak shadows
for side in range(4):
    for k in range(-4, 5):
        t = k * 12.0
        if side == 3 and DOOR[0] - 2.0 < t < DOOR[1] + 2.0:
            continue
        if side == 0:
            box("btr_n%d" % k, t - 1.2, t + 1.2, -10.0, H + 0.5, -O - 2.0, -O, conc, tower)
        elif side == 1:
            box("btr_s%d" % k, t - 1.2, t + 1.2, -10.0, H + 0.5, O, O + 2.0, conc, tower)
        elif side == 2:
            box("btr_w%d" % k, -O - 2.0, -O, -10.0, H + 0.5, t - 1.2, t + 1.2, conc, tower)
        else:
            box("btr_e%d" % k, O, O + 2.0, -10.0, H + 0.5, t - 1.2, t + 1.2, conc, tower)
for nm, x0, x1, z0, z1 in (("course_n", -O - 2.2, O + 2.2, -O - 2.3, -O), ("course_s", -O - 2.2, O + 2.2, O, O + 2.3),
                           ("course_w", -O - 2.3, -O, -O - 2.2, O + 2.2), ("course_e", O, O + 2.3, -O - 2.2, O + 2.2)):
    box(nm, x0, x1, H - 3.0, H - 2.4, z0, z1, dark, tower)
# THE PARAPET round the deck's outer edge: a low blast wall, gaps for the stairs, railings on it
for nm, x0, x1, z0, z1 in (("par_n", -O, O, -O, -O + 0.8), ("par_s", -O, O, O - 0.8, O), ("par_w", -O, -O + 0.8, -O, O), ("par_e", O - 0.8, O, -O, O)):
    box(nm, x0, x1, H, H + 1.1, z0, z1, conc, tower)
    box(nm + "_cap", x0 - 0.05, x1 + 0.05, H + 1.1, H + 1.25, z0 - 0.05, z1 + 0.05, haz, tower)
# THE DECK'S PAINT: the landing bays' boxes round the shaft (one per frame bay, numbered with the signs), the walkway lanes
for k, (cx, cz) in enumerate(((-S - 6.5, -20.0), (-S - 6.5, 20.0), (S + 6.5, -20.0), (S + 6.5, 20.0))):
    for a, b2, c, d in ((cx - 4.5, cx + 4.5, cz - 9.0, cz - 8.6), (cx - 4.5, cx + 4.5, cz + 8.6, cz + 9.0),
                        (cx - 4.5, cx - 4.1, cz - 9.0, cz + 9.0), (cx + 4.1, cx + 4.5, cz - 9.0, cz + 9.0)):
        box("bay%d_%f" % (k, a + c), a, b2, H + 0.02, H + 0.06, c, d, white_l, tower)
for nm, x0, x1, z0, z1 in (("lane_n", -O + 3.0, O - 3.0, -O + 3.0, -O + 3.4), ("lane_s", -O + 3.0, O - 3.0, O - 3.4, O - 3.0),
                           ("lane_w", -O + 3.0, -O + 3.4, -O + 3.0, O - 3.0), ("lane_e", O - 3.4, O - 3.0, -O + 3.0, O - 3.0)):
    box(nm, x0, x1, H + 0.02, H + 0.05, z0, z1, haz, tower)

# THE MACHINERY HOUSES at two corners: panelled, louvred, a steel door, roof units and a vent stack, a stair up the side
def house(nm, x0, x1, z0, z1, h):
    box(nm, x0, x1, H, H + h, z0, z1, conc, tower)
    box(nm + "_cap", x0 - 0.4, x1 + 0.4, H + h, H + h + 0.6, z0 - 0.4, z1 + 0.4, conc, tower)
    cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
    for j in range(5):  # louvres on its two inner faces
        y = H + 2.5 + j * 0.9
        box(nm + "_lv%d" % j, cx - 3.0, cx + 3.0, y, y + 0.45, (z1 if cz < 0 else z0) - 0.15, (z1 if cz < 0 else z0) + 0.15, dark, tower)
    box(nm + "_door", (x1 if cx < 0 else x0) - 0.15, (x1 if cx < 0 else x0) + 0.15, H, H + 4.2, cz - 1.5, cz + 1.5, door_m, tower)
    box(nm + "_doorlamp", (x1 if cx < 0 else x0) - 0.3, (x1 if cx < 0 else x0) + 0.3, H + 4.6, H + 5.0, cz - 0.4, cz + 0.4, lamp, tower)
    for k in range(2):  # roof units and a vent stack
        ux = cx + (k - 0.5) * 5.0
        box(nm + "_ac%d" % k, ux - 1.8, ux + 1.8, H + h + 0.6, H + h + 2.4, cz - 1.8, cz + 1.8, steel, tower)
        box(nm + "_fan%d" % k, ux - 1.2, ux + 1.2, H + h + 2.4, H + h + 2.5, cz - 1.2, cz + 1.2, dark, tower)
    cyl(nm + "_stack", cx + 3.5, H + h + 0.6, H + h + 7.0, cz + 3.5, 0.6, steel, tower)
    fz = (z1 if cz < 0 else z0)
    for k in range(3):  # conduits down its inner face into the deck
        cxk = cx - 4.5 + k * 0.6
        box(nm + "_cd%d" % k, cxk - 0.12, cxk + 0.12, H, H + h - 0.5, fz - 0.4 * (1 if cz < 0 else -1) - 0.12, fz - 0.4 * (1 if cz < 0 else -1) + 0.12, rail_m, tower)
    box(nm + "_box", cx - 5.4, cx - 3.2, H + 2.0, H + 4.0, fz - (0.5 if cz < 0 else -0.5) - 0.25, fz - (0.5 if cz < 0 else -0.5) + 0.25, steel, tower)
    for k in range(8):  # its stair up the outside
        sy = H + k * (h / 8.0)
        sx0 = (x1 if cx < 0 else x0)
        box(nm + "_st%d" % k, sx0 - (0 if cx < 0 else 2.0), sx0 + (2.0 if cx < 0 else 0), sy, sy + 0.25, cz + 2.5 + k * 0.6, cz + 3.5 + k * 0.6, grate, tower)


house("winch_a", -O, -O + 12.0, -O, -O + 12.0, 9.0)
house("winch_b", O - 12.0, O, O - 12.0, O, 9.0)

# THE CONTROL TOWER: a battered shaft, a glazed cab with mullions under an overhanging roof, a balcony and its rail,
# an antenna mast with a red beacon, a radar post
TX0, TX1, TZ0, TZ1 = O - 11.0, O - 1.0, -O + 1.0, -O + 11.0
box("tower", TX0, TX1, H, H + 16.0, TZ0, TZ1, conc, tower)
for k in range(1, 4):
    box("tower_band%d" % k, TX0 - 0.1, TX1 + 0.1, H + k * 4.0, H + k * 4.0 + 0.25, TZ0 - 0.1, TZ1 + 0.1, dark, tower)
box("tower_balc", TX0 - 1.8, TX1 + 1.8, H + 15.6, H + 16.0, TZ0 - 1.8, TZ1 + 1.8, grate, tower)
for nm, x0, x1, z0, z1 in (("tb_n", TX0 - 1.8, TX1 + 1.8, TZ0 - 1.8, TZ0 - 1.7), ("tb_s", TX0 - 1.8, TX1 + 1.8, TZ1 + 1.7, TZ1 + 1.8),
                           ("tb_w", TX0 - 1.8, TX0 - 1.7, TZ0 - 1.8, TZ1 + 1.8), ("tb_e", TX1 + 1.7, TX1 + 1.8, TZ0 - 1.8, TZ1 + 1.8)):
    box(nm, x0, x1, H + 16.9, H + 17.1, z0, z1, haz, tower)
box("tower_glass", TX0 + 0.3, TX1 - 0.3, H + 16.0, H + 20.0, TZ0 + 0.3, TZ1 - 0.3, glass, tower)
for k in range(5):  # the cab's mullions
    t = TX0 + 0.3 + k * (TX1 - TX0 - 0.6) / 4.0
    box("mul_n%d" % k, t - 0.12, t + 0.12, H + 16.0, H + 20.0, TZ0 + 0.2, TZ0 + 0.45, dark, tower)
    box("mul_s%d" % k, t - 0.12, t + 0.12, H + 16.0, H + 20.0, TZ1 - 0.45, TZ1 - 0.2, dark, tower)
    tz = TZ0 + 0.3 + k * (TZ1 - TZ0 - 0.6) / 4.0
    box("mul_w%d" % k, TX0 + 0.2, TX0 + 0.45, H + 16.0, H + 20.0, tz - 0.12, tz + 0.12, dark, tower)
    box("mul_e%d" % k, TX1 - 0.45, TX1 - 0.2, H + 16.0, H + 20.0, tz - 0.12, tz + 0.12, dark, tower)
box("tower_roof", TX0 - 1.2, TX1 + 1.2, H + 20.0, H + 20.8, TZ0 - 1.2, TZ1 + 1.2, conc, tower)
cyl("antenna", TX1 - 2.0, H + 20.8, H + 34.0, TZ0 + 2.0, 0.15, rail_m, tower)
box("antenna_beacon", TX1 - 2.35, TX1 - 1.65, H + 34.0, H + 34.7, TZ0 + 1.65, TZ0 + 2.35, red, tower)
cyl("radar_post", TX0 + 4.0, H + 20.8, H + 23.0, TZ1 - 4.0, 0.4, steel, tower)

# THE FLOODLIGHT MASTS: lattice towers (four legs, cross bracing), a four-lamp head, a red beacon on top
def mast(nm, x, z, hgt, face):
    for lx in (-1.2, 1.2):
        for lz in (-1.2, 1.2):
            box(nm + "_leg%d%d" % (lx > 0, lz > 0), x + lx - 0.18, x + lx + 0.18, H, H + hgt, z + lz - 0.18, z + lz + 0.18, rail_m, tower)
    k = 0
    y = H + 2.0
    while y < H + hgt - 2.0:
        for nm2, x0, x1, z0, z1 in (("a", x - 1.2, x + 1.2, z - 1.25, z - 1.15), ("b", x - 1.2, x + 1.2, z + 1.15, z + 1.25),
                                    ("c", x - 1.25, x - 1.15, z - 1.2, z + 1.2), ("d", x + 1.15, x + 1.25, z - 1.2, z + 1.2)):
            box(nm + "_br%d%s" % (k, nm2), x0, x1, y, y + 0.14, z0, z1, rail_m, tower)
        y += 3.0
        k += 1
    box(nm + "_plat", x - 2.2, x + 2.2, H + hgt - 0.3, H + hgt, z - 2.2, z + 2.2, grate, tower)
    for j in range(4):  # the lamp heads, aimed in at the deck (face: the way in)
        lx = x + (j - 1.5) * 1.15
        box(nm + "_head%d" % j, lx - 0.5, lx + 0.5, H + hgt + 0.2, H + hgt + 1.3, z - 0.55, z + 0.55, dark, tower)
        box(nm + "_lens%d" % j, lx - 0.4, lx + 0.4, H + hgt + 0.3, H + hgt + 1.2, z + 0.55 * face, z + 0.62 * face, lamp, tower)
    box(nm + "_beacon", x - 0.3, x + 0.3, H + hgt + 1.3, H + hgt + 1.9, z - 0.3, z + 0.3, red, tower)


for sx, sz in ((-1, 1), (1, -1)):
    mast("mast_%d" % sx, sx * (O - 16.0), sz * (O - 4.0), 26.0, -sz)

# BLAST WALLS (sandbagged concrete bins) by the stair heads, a windsock, a tug and a bowser parked on the ring, drums
for k, (bx, bz, yw) in enumerate(((-O + 18.0, O - 5.0, 0.0), (O - 18.0, -O + 18.0, 1.57), (-O + 5.0, -10.0, 1.57))):
    slab_rot("blast%d" % k, bx, H + 1.2, bz, 9.0, 2.4, 1.6, yw, conc, tower)
    slab_rot("blast%d_top" % k, bx, H + 2.5, bz, 9.2, 0.2, 1.8, yw, haz_k, tower)
cyl("sock_pole", -O + 3.0, H, H + 9.0, O - 3.0, 0.12, rail_m, tower)
slab_rot("sock", -O + 4.6, H + 8.5, O - 3.0, 3.0, 0.8, 0.8, 0.4, haz, tower)


def tug(nm, x, z):
    box(nm, x - 1.6, x + 1.6, H + 0.5, H + 2.2, z - 3.0, z + 3.0, steel, tower)
    box(nm + "_cab", x - 1.5, x + 1.5, H + 2.2, H + 3.6, z - 3.0, z - 0.5, steel, tower)
    box(nm + "_win", x - 1.4, x + 1.4, H + 2.6, H + 3.4, z - 3.05, z - 2.95, glass, tower)
    for wx in (-1.7, 1.7):
        for wz in (-2.0, 2.0):
            box(nm + "_w%d%d" % (wx > 0, wz > 0), x + wx - 0.3, x + wx + 0.3, H, H + 1.1, z + wz - 0.55, z + wz + 0.55, dark, tower)
    box(nm + "_band", x - 1.65, x + 1.65, H + 1.8, H + 2.0, z - 3.05, z + 3.05, haz, tower)


tug("tug_a", -O + 7.0, -O + 24.0)
box("bowser_cab", O - 8.4, O - 5.6, H + 0.6, H + 3.4, 10.0, 12.4, steel, tower)
box("bowser_glass", O - 8.3, O - 5.7, H + 2.2, H + 3.2, 9.95, 10.05, glass, tower)
box("bowser_bumper", O - 8.5, O - 5.5, H + 0.5, H + 0.9, 9.8, 10.0, haz, tower)
for wz in (11.2, 15.5, 19.5):
    for wx in (O - 8.3, O - 5.7):
        cyl("bowser_wheel_%d_%d" % (int(wz), wx > O - 7), wx, H + 0.55, H + 0.55 + 0.6, wz, 0.55, dark, tower, axis="z") if False else \
            box("bowser_wheel_%d_%d" % (int(wz), wx > O - 7), wx - 0.3, wx + 0.3, H, H + 1.1, wz - 0.55, wz + 0.55, dark, tower)
box("bowser_plate", O - 7.6, O - 6.4, H + 3.85, H + 4.0, 15.0, 18.0, red, tower)
cyl("bowser_tank", O - 7.0, H + 2.4, H + 2.4 + 8.0, 17.0, 1.45, pipe_y, tower, axis="z")
box("bowser_chassis", O - 8.0, O - 6.0, H + 0.6, H + 1.1, 12.4, 21.0, dark, tower)
for k in range(9):
    dx = -O + 4.0 + (k % 3) * 1.4
    dz = 24.0 + (k // 3) * 1.4
    cyl("drum%d" % k, dx, H, H + 1.3, dz, 0.6, tank_m if k % 4 else pipe_y, tower)
for k in range(3):
    box("ammo_ring%d" % k, O - 9.0, O - 4.0, H, H + 2.5 + (k % 2) * 2.5, -26.0 + k * 6.0, -21.0 + k * 6.0, crate, tower)

# --- THE HANGAR ---
box("floor", -I, I, -0.2, 0.05, -I, I, floor_m, tower)
# The bay markings on the floor round the platform's rest, the trucks' lane in from the door.
for side in range(4):
    for k in range(int(2 * (S + 2.0) // 6.0)):
        a = -(S + 2.0) + k * 6.0
        if side == 0:
            box("fz%d_%d" % (side, k), a, a + 3.0, 0.05, 0.08, -S - 2.0, -S - 1.2, haz, tower)
        elif side == 1:
            box("fz%d_%d" % (side, k), a, a + 3.0, 0.05, 0.08, S + 1.2, S + 2.0, haz, tower)
        elif side == 2:
            box("fz%d_%d" % (side, k), -S - 2.0, -S - 1.2, 0.05, 0.08, a, a + 3.0, haz, tower)
        else:
            box("fz%d_%d" % (side, k), S + 1.2, S + 2.0, 0.05, 0.08, a, a + 3.0, haz, tower)
# The ribs up the inner walls and the light strips under the roof ring and along the walls (the hall's light).
for k in range(-4, 5):
    t = k * 11.5
    box("rib_n%d" % k, t - 0.5, t + 0.5, 0.0, H - SLAB, -I, -I + 0.8, rib, tower)
    box("rib_s%d" % k, t - 0.5, t + 0.5, 0.0, H - SLAB, I - 0.8, I, rib, tower)
    box("rib_w%d" % k, -I, -I + 0.8, 0.0, H - SLAB, t - 0.5, t + 0.5, rib, tower)
for nm, x0, x1, z0, z1 in (("ls_n", -I + 2, I - 2, -I + 6, -I + 6.6), ("ls_s", -I + 2, I - 2, I - 6.6, I - 6), ("ls_w", -I + 6, -I + 6.6, -I + 2, I - 2),
                           ("ls_e", I - 6.6, I - 6, -I + 2, I - 2)):
    box(nm, x0, x1, HALL - 0.3, HALL, z0, z1, strip, tower)
for nm, x0, x1, z0, z1 in (("lw_n", -I + 2, I - 2, -I + 0.8, -I + 1.0), ("lw_s", -I + 2, I - 2, I - 1.0, I - 0.8), ("lw_w", -I + 0.8, -I + 1.0, -I + 2, I - 2)):
    box(nm, x0, x1, 14.0, 14.5, z0, z1, strip, tower)
# The side bays: fuel tanks along the north, ammunition stacks along the west, the warning lamps over the door.
for k in range(6):
    x = -36.0 + k * 13.0
    cyl("fuel_%d" % k, x, 3.2, 3.2 + 10.0, -I + 6.0, 3.0, tank_m, tower, axis="z")
    box("fuel_saddle_%d" % k, x - 3.0, x + 3.0, 0.0, 1.0, -I + 4.0, -I + 8.0, rib, tower)
for k in range(7):
    z = -34.0 + k * 10.0
    h = 4.0 + (k * 7 % 3) * 2.0
    box("ammo_%d" % k, -I + 2.0, -I + 9.0, 0.0, h, z - 3.5, z + 3.5, crate, tower)
box("door_lamp_a", I - 0.6, I, DOOR[2] + 1.6, DOOR[2] + 2.6, DOOR[0] - 1.0, DOOR[0], red, tower)
box("door_lamp_b", I - 0.6, I, DOOR[2] + 1.6, DOOR[2] + 2.6, DOOR[1], DOOR[1] + 1.0, red, tower)
# The door's blast doors, run back along the outer wall (open).
box("blast_a", O, O + 0.8, 0.0, DOOR[2], DOOR[0] - 14.0, DOOR[0], door_m, tower)

# --- THE PLATFORM (its own file: it moves) ---
box("plat_deck", -P, P, -1.2, 0.0, -P, P, plat_m, plat)
box("plat_under", -P + 2.0, P - 2.0, -3.2, -1.2, -P + 2.0, P - 2.0, rib, plat)
for side in range(4):
    for k in range(int(2 * P // 4.0)):
        a = -P + k * 4.0
        m = haz if k % 2 == 0 else haz_k
        if side == 0:
            box("hz%d_%d" % (side, k), a, a + 4.0, 0.0, 0.05, -P, -P + 1.5, m, plat)
        elif side == 1:
            box("hz%d_%d" % (side, k), a, a + 4.0, 0.0, 0.05, P - 1.5, P, m, plat)
        elif side == 2:
            box("hz%d_%d" % (side, k), -P, -P + 1.5, 0.0, 0.05, a, a + 4.0, m, plat)
        else:
            box("hz%d_%d" % (side, k), P - 1.5, P, 0.0, 0.05, a, a + 4.0, m, plat)
# (GPT's review: "reads as an ordinary painted floor": the platform's heavy plate (its own scale, no thin seam grid),
# a recessed steel rim round it, the locking dogs that pin it at the top, amber lamps set in its edge, the lift points)
for nm, x0, x1, z0, z1 in (("rim_n", -P, P, -P, -P + 0.6), ("rim_s", -P, P, P - 0.6, P), ("rim_w", -P, -P + 0.6, -P, P), ("rim_e", P - 0.6, P, -P, P)):
    box(nm, x0, x1, -0.25, 0.0, z0, z1, rib, plat)
for k in range(-3, 4):
    t = k * 10.0
    for nm, x0, x1, z0, z1 in (("dog_n%d" % k, t - 1.0, t + 1.0, -P - 0.4, -P + 0.9), ("dog_s%d" % k, t - 1.0, t + 1.0, P - 0.9, P + 0.4),
                               ("dog_w%d" % k, -P - 0.4, -P + 0.9, t - 1.0, t + 1.0), ("dog_e%d" % k, P - 0.9, P + 0.4, t - 1.0, t + 1.0)):
        box(nm, x0, x1, -0.6, 0.12, z0, z1, haz, plat)
    if k % 2 == 0:
        for nm, x0, x1, z0, z1 in (("lmp_n%d" % k, t + 3.0, t + 4.0, -P + 1.6, -P + 2.0), ("lmp_s%d" % k, t + 3.0, t + 4.0, P - 2.0, P - 1.6),
                                   ("lmp_w%d" % k, -P + 1.6, -P + 2.0, t + 3.0, t + 4.0), ("lmp_e%d" % k, P - 2.0, P - 1.6, t + 3.0, t + 4.0)):
            box(nm, x0, x1, 0.0, 0.08, z0, z1, amber_l, plat)
for sx in (-1, 1):
    for sz in (-1, 1):
        box("liftpt_%d%d" % (sx > 0, sz > 0), sx * (P - 6.0) - 1.5, sx * (P - 6.0) + 1.5, 0.0, 0.15, sz * (P - 6.0) - 1.5, sz * (P - 6.0) + 1.5, rib, plat)

for ob in _all:
    for p in ob.data.polygons:
        p.use_smooth = False
os.makedirs(os.path.dirname(OUT), exist_ok=True)


def join_by_material(coll):
    """One mesh a material (draw calls: ~250 boxes down to a dozen)."""
    groups = {}
    for o in list(coll.objects):
        groups.setdefault(o.data.materials[0].name, []).append(o)
    for name, obs in groups.items():
        bpy.ops.object.select_all(action="DESELECT")
        for o in obs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = obs[0]
        if len(obs) > 1:
            bpy.ops.object.join()
        obs[0].name = "%s_%s" % (coll.name, name)


def export(coll, path):
    join_by_material(coll)
    for o in bpy.context.scene.objects:
        o.select_set(o.name in coll.objects)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_apply=True, use_selection=True)
    print("wrote", path, len(coll.objects), "objects")


export(tower, OUT)
export(plat, OUT_P)
