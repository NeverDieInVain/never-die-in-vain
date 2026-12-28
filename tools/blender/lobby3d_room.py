"""The full-3D lobby's architecture, built in Blender from a layout-editor room file (2026-10-23).

  blender -b --python tools/blender/lobby3d_room.py -- <room.json> <out.glb>

Builds the room's floor, walls (full height on every side: the game cuts away the ones between the camera and the
room), door openings with portal frames, lintels and two sliding leaves per door, from the same file the editor
and the game's collision use, so a relayout is a rebuild. Props come from the prop kit (lobby3d_props.py).

World px -> metres: 1 px = 1 cm; game x -> Blender +X, game y (south) -> -Y, height -> +Z (glTF exports Y-up, so in
Godot: x / 100, height / 100, y / 100).

Materials, named for the game to dress (scripts/lobby3d.gd): "floor" (tiles, UV = world px / 256: 64 px tiles, 4 to the texture), "wall" (the panel strip: UV u = along the wall / 300 px, v = height / 200 px), "cap" (wall
tops and ends), "frame" (portals), "door" (the leaves: each leaf one half of the door texture), "dark" (doorway
backs), "lamp" (the sconces either side of every door). Every face of a wall (and its portal and leaves) is vertex-coloured with the way that wall faces out of the
room (R, B = 0.5 + 0.5 * x, y; G = 0): the game drops a wall down to a low stub while it faces the camera.
Objects: "room" (everything static), "door_<id>_L" / "door_<id>_R" (the leaves, origin at the hinge-free centre seam).
"""
import json, math, os, sys
import bpy
import bmesh
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ROOM_JSON, OUT = os.path.abspath(argv[0]), os.path.abspath(argv[1])
D = json.load(open(ROOM_JSON, encoding="utf-8"))
U = 0.01
FH = D.get("face_h", 200)
T = 30          # wall thickness (px), outward from the floor's edge
DOOR_H = round(min(130, max(92, FH * 0.65)))  # (the default when a door has no height of its own)
HANGAR = D.get("wall_style") == "hangar"
WALL = "wall_hangar" if HANGAR else "wall"   # (the hangar: corrugated cladding tiled every 4 m, not the panel strip)
TILE_H = 400.0


def dh_of(dr):
    """A door's opening height (its "h", px), never into the wall's top."""
    return min(float(dr.get("h", DOOR_H)), FH - 24)
FRAME = 12      # portal frame width
TILE = 256.0    # floor texture repeat (px): 64 px tiles, 4 to the texture
# THE FIXED DIORAMA (the Developer 2026-10-24: one fixed camera from the south; "major problems with perspective, how
# it's decided which walls are shown"): the north walls stand full height facing the camera, the south walls are a low
# rim (the game cuts them to it), and the side walls LEAN in towards the room by LEAN px at their top, so their inner
# face - its doors, sconces, panelling - shows from the camera instead of only their top edge. Nothing pops as you walk.
_W = min(r[2] for r in D["floor"])  # (a narrow room - the quarters' corridor - leans much less, or it'd close over)
LEAN = 0.0 if HANGAR else float(D.get("lean", min(90.0, FH * 0.24, _W * 0.12)))
BANDS = []  # side wall bands: (x0, x1, y0, y1, inward sign) the shear applies to
WALL_U = float(D.get("wall_u", 300.0))  # wall texture repeat (px along the wall; the lobby's full-height wall: 1.5 x its height)


def P(x, y, z):
    return (x * U, -y * U, z * U)


class Builder:
    def __init__(s, name):
        s.name = name
        s.bm = bmesh.new()
        s.uv = s.bm.loops.layers.uv.new("UVMap")
        s.col = s.bm.loops.layers.color.new("Col")
        s.mats = []

    def mat(s, name):
        if name not in s.mats:
            s.mats.append(name)
        return s.mats.index(name)

    def quad(s, pts, uvs, mat, wall=None):
        vs = [s.bm.verts.new(P(*p)) for p in pts]
        f = s.bm.faces.new(vs)
        f.material_index = s.mat(mat)
        for loop, uv in zip(f.loops, uvs):
            loop[s.uv].uv = uv
            # a wall's every face carries the way that wall faces OUT of the room (R, B = 0.5 + 0.5 * x, y) with G = 0;
            # everything else is white (also the safe default if colours were lost)
            loop[s.col] = (0.5 + 0.5 * wall[0], 0.0, 0.5 + 0.5 * wall[1], 1.0) if wall else (1.0, 1.0, 1.0, 1.0)
        return f

    def box(s, x0, y0, x1, y1, z0, z1, mats, outer_side=None, uv_mode="wall"):
        """A box (world px). mats: {face: material} for faces top/bottom/n/s/e/w (default "cap"). outer_side: the
        face that points out of the room (flagged for the cutaway). Wall faces get the panel strip's UVs."""
        m = lambda k: mats.get(k, "cap")
        wall = {"n": (0, -1), "s": (0, 1), "e": (1, 0), "w": (-1, 0)}.get(outer_side)
        def wuv(a0, a1, za, zb):  # u along the wall, v up it (texture top at the wall's top; the hangar tiles it)
            if HANGAR:
                return [(a0 / TILE_H, za / TILE_H), (a1 / TILE_H, za / TILE_H), (a1 / TILE_H, zb / TILE_H), (a0 / TILE_H, zb / TILE_H)]
            return [(a0 / WALL_U, za / FH), (a1 / WALL_U, za / FH), (a1 / WALL_U, zb / FH), (a0 / WALL_U, zb / FH)]
        # faces wound counter-clockwise seen from outside (Blender: x right, -y = game south, z up)
        # south face (game y = y1, normal toward game south = Blender -Y)
        s.quad([(x0, y1, z0), (x1, y1, z0), (x1, y1, z1), (x0, y1, z1)], wuv(x0, x1, z0, z1), m("s"), wall)
        # north face (game y = y0)
        s.quad([(x1, y0, z0), (x0, y0, z0), (x0, y0, z1), (x1, y0, z1)], wuv(-x1, -x0, z0, z1), m("n"), wall)
        # east face (x = x1)
        s.quad([(x1, y1, z0), (x1, y0, z0), (x1, y0, z1), (x1, y1, z1)], wuv(-y1, -y0, z0, z1), m("e"), wall)
        # west face (x = x0)
        s.quad([(x0, y0, z0), (x0, y1, z0), (x0, y1, z1), (x0, y0, z1)], wuv(y0, y1, z0, z1), m("w"), wall)
        # top
        tuv = [(x0 / TILE, -y1 / TILE), (x1 / TILE, -y1 / TILE), (x1 / TILE, -y0 / TILE), (x0 / TILE, -y0 / TILE)]
        s.quad([(x0, y1, z1), (x1, y1, z1), (x1, y0, z1), (x0, y0, z1)], tuv, m("top"), wall)
        if mats.get("bottom"):
            s.quad([(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0)], tuv, m("bottom"), wall)

    def done(s):
        me = bpy.data.meshes.new(s.name)
        s.bm.to_mesh(me)
        s.bm.free()
        if me.color_attributes:
            me.color_attributes.active_color = me.color_attributes[0]
            me.color_attributes.render_color_index = 0
        for n in s.mats:
            mm = bpy.data.materials.get(n) or bpy.data.materials.new(n)
            me.materials.append(mm)
        o = bpy.data.objects.new(s.name, me)
        bpy.context.collection.objects.link(o)
        return o


def segments(floor):
    xs = sorted({v for r in floor for v in (r[0], r[0] + r[2])})
    ys = sorted({v for r in floor for v in (r[1], r[1] + r[3])})
    inside = lambda px, py: any(r[0] <= px <= r[0] + r[2] and r[1] <= py <= r[1] + r[3] for r in floor)
    fill = lambda i, j: 0 <= i < len(xs) - 1 and 0 <= j < len(ys) - 1 and inside((xs[i] + xs[i + 1]) / 2, (ys[j] + ys[j + 1]) / 2)
    segs = []
    for j in range(len(ys) - 1):
        for i in range(len(xs) - 1):
            if not fill(i, j):
                continue
            x0, x1, y0, y1 = xs[i], xs[i + 1], ys[j], ys[j + 1]
            if not fill(i, j - 1): segs.append(["N", y0, x0, x1])
            if not fill(i + 1, j): segs.append(["E", x1, y0, y1])
            if not fill(i, j + 1): segs.append(["S", y1, x0, x1])
            if not fill(i - 1, j): segs.append(["W", x0, y0, y1])
    segs.sort()
    out = []
    for sg in segs:
        if out and out[-1][0] == sg[0] and out[-1][1] == sg[1] and out[-1][3] == sg[2]:
            out[-1][3] = sg[3]
        else:
            out.append(list(sg))
    return out


def shear(b):
    """Lean the side walls: every vertex in a side wall's band moves inward by LEAN * height / FH."""
    if LEAN <= 0 or not BANDS:
        return
    for v in b.bm.verts:
        x, y, z = v.co.x / U, -v.co.y / U, v.co.z / U
        if z <= 0.5:
            continue
        for (x0, x1, y0, y1, sg) in BANDS:
            if x0 <= x <= x1 and y0 <= y <= y1:
                v.co.x += sg * LEAN * min(z, FH) / FH * U
                break


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    room = Builder("room")
    # the floor
    for r in D["floor"]:
        room.box(r[0], r[1], r[0] + r[2], r[1] + r[3], -5, 0, {"top": "floor", "n": "cap", "s": "cap", "e": "cap", "w": "cap"})
    segs = segments(D["floor"])
    doors = D["doors"]
    leaves = []
    for side, line, a, b in segs:
        gaps = sorted((dr["c"] - dr["w"] / 2, dr["c"] + dr["w"] / 2, dr) for dr in doors
                      if dr["side"] == side and abs(dr["line"] - line) < 1 and a <= dr["c"] <= b)
        # walls run T past each end so the corners close (the overlap hides inside the neighbour)
        A, B = a - T, b + T
        pieces = []
        x = A
        for g0, g1, dr in gaps:
            pieces.append((x, g0 - FRAME, None))
            pieces.append((g0 - FRAME, g1 + FRAME, dr))
            x = g1 + FRAME
        pieces.append((x, B, None))
        for p0, p1, dr in pieces:
            if p1 - p0 < 0.5:
                continue
            if side in "NS":
                y0, y1 = (line - T, line) if side == "N" else (line, line + T)
                inner, outer = ("s", "n") if side == "N" else ("n", "s")
                if dr is None:
                    room.box(p0, y0, p1, y1, 0, FH, {inner: WALL, outer: WALL}, outer_side=outer)
                else:  # the door's span: posts, lintel, a dark doorway back, the two leaves
                    g0, g1 = p0 + FRAME, p1 - FRAME
                    DOOR_H = dh_of(dr)
                    fy0, fy1 = (y0, y1 + 6) if side == "N" else (y0 - 6, y1)
                    room.box(p0, fy0, g0, fy1, 0, DOOR_H + FRAME, {inner: "frame", outer: WALL}, outer_side=outer)
                    room.box(g1, fy0, p1, fy1, 0, DOOR_H + FRAME, {inner: "frame", outer: WALL}, outer_side=outer)
                    room.box(p0, fy0, p1, fy1, DOOR_H, DOOR_H + FRAME, {inner: "frame", outer: WALL, "bottom": "frame"}, outer_side=outer)
                    room.box(p0, y0, p1, y1, DOOR_H + FRAME, FH, {inner: WALL, outer: WALL}, outer_side=outer)
                    leaves.append((dr, side, line, g0, g1))
                    # sconces either side of the portal (the hub's amber wall lamps), part of the wall
                    for lx in (p0 - 26, p1 + 6):
                        ly0, ly1 = (y1, y1 + 5) if side == "N" else (y0 - 5, y0)
                        room.box(lx, ly0, lx + 20, ly1, DOOR_H * 0.62, DOOR_H * 0.62 + 26, {inner: "lamp", "top": "cap"}, outer_side=outer)
            else:
                x0, x1 = (line - T, line) if side == "W" else (line, line + T)
                inner, outer = ("e", "w") if side == "W" else ("w", "e")
                if p0 == pieces[0][0]:
                    BANDS.append((x0 - 8, x1 + 12, A, B, 1.0 if side == "W" else -1.0))
                if dr is None:
                    room.box(x0, p0, x1, p1, 0, FH, {inner: WALL, outer: WALL}, outer_side=outer)
                else:
                    g0, g1 = p0 + FRAME, p1 - FRAME
                    DOOR_H = dh_of(dr)
                    fx0, fx1 = (x0, x1 + 6) if side == "W" else (x0 - 6, x1)
                    room.box(fx0, p0, fx1, g0, 0, DOOR_H + FRAME, {inner: "frame", outer: WALL}, outer_side=outer)
                    room.box(fx0, g1, fx1, p1, 0, DOOR_H + FRAME, {inner: "frame", outer: WALL}, outer_side=outer)
                    room.box(fx0, p0, fx1, p1, DOOR_H, DOOR_H + FRAME, {inner: "frame", outer: WALL, "bottom": "frame"}, outer_side=outer)
                    room.box(x0, p0, x1, p1, DOOR_H + FRAME, FH, {inner: WALL, outer: WALL}, outer_side=outer)
                    leaves.append((dr, side, line, g0, g1))
                    for ly in (p0 - 26, p1 + 6):
                        lx0, lx1 = (x1, x1 + 5) if side == "W" else (x0 - 5, x0)
                        room.box(lx0, ly, lx1, ly + 20, DOOR_H * 0.62, DOOR_H * 0.62 + 26, {inner: "lamp", "top": "cap"}, outer_side=outer)
    shear(room)
    room.done()
    # the leaves: each its own object (the game slides them apart), each wearing one half of the door texture
    for dr, side, line, g0, g1 in leaves:
        DOOR_H = dh_of(dr)
        LEAF = "blast" if (dr.get("heavy") and dr["w"] > 600) else "door"
        c = (g0 + g1) / 2
        for half, (h0, h1, u0, u1) in (("L", (g0, c, 0.0, 0.5)), ("R", (c, g1, 0.5, 1.0))):
            lb = Builder("door_%s_%s" % (dr["id"], half))
            if side in "NS":
                d0, d1 = (line - 14, line - 8) if side == "N" else (line + 8, line + 14)
                # the face toward the room carries the texture (u across the leaf, v up it)
                lb.box(h0, d0, h1, d1, 0, DOOR_H, {"s": LEAF, "n": LEAF, "e": "frame", "w": "frame", "top": "frame"},
                       outer_side="n" if side == "N" else "s")  # (its outside is cut away with the wall)
            else:
                d0, d1 = (line - 14, line - 8) if side == "W" else (line + 8, line + 14)
                lb.box(d0, h0, d1, h1, 0, DOOR_H, {"e": LEAF, "w": LEAF, "n": "frame", "s": "frame", "top": "frame"},
                       outer_side="w" if side == "W" else "e")
            shear(lb)
            o = lb.done()
            # the leaf's UVs: its own half of the door texture, whatever face it is
            me = o.data
            uvl = me.uv_layers[0]
            for poly in me.polygons:
                if me.materials[poly.material_index].name not in ("door", "blast"):
                    continue
                vs = [me.vertices[me.loops[li].vertex_index].co for li in poly.loop_indices]
                along = [(v.x / U if side in "NS" else -v.y / U) for v in vs]
                lo, hi = min(along), max(along)
                for li, v, al in zip(poly.loop_indices, vs, along):
                    t = (al - lo) / max(hi - lo, 1e-6)
                    if side == "N" or side == "E":
                        t = t  # (seen from the room: left to right is +x / -y... matched below)
                    uvl.data[li].uv = (u0 + (u1 - u0) * t, (v.z / U) / DOOR_H)
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_yup=True, export_vertex_color="ACTIVE",
                              export_all_vertex_colors=True)
    print("lobby3d_room built", OUT, len(leaves), "doors")


build()
