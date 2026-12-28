"""The cockpit's generic arms (the Developer 2026-11-14: "replace the hands and arm with newly built generic / general purpose arms that are
basically just rectangles, with the black wrist mounts, and then hands, but try to make them vaguely match the TSF"; "scaled sensibly not too
chunky not too dainty"): plain chamfered boxes in the TSF's colours, at the old pieces' sizes and on their axes, so FpArms places them exactly
where the old ones went (fp_forearm.py, fp_upperarm.py, fp_fist.py are the old ones, kept).

  forearm   along +z, elbow at -2.9 to wrist at +2.9 (FpArms.SLIM_LEN 5.8): a plain white box and the BLACK WRIST MOUNT, a block standing
            proud at the wrist end the hand plugs into
  upperarm  along +z, shoulder at -3.4 to elbow at +3.4 (UPPER_LEN 6.8): a plain white box
  fist      along -z from the wrist joint at the origin, +y the back of the hand, the thumb on the inner side (-x right, +x left): a black
            wrist mount, a dark palm block with a navy back plate, four box fingers in three segments closed round the channel the sword's
            grip runs through (along x at z -0.95, y 0.04, 0.24 round: fp_fist.py's GRIP), the thumb hooked over it beside the fingers
  cradle    the left hand open under a two-handed gun: the same wrist and palm, the fingers long and cupped toward the palm's side (-y)

Run: blender -b --python tools/blender/fp_box_arms.py
Out: assets/tsf/fp/box/fp_forearm.glb, fp_upperarm.glb, fp_fist_r.glb, fp_fist_l.glb, fp_cradle_l.glb (objects "<p>_<colour>": lt, dk, fr, gr)
"""
import bmesh
import bpy
import os

from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "tsf", "fp", "box")
COL = {"lt": (0.84, 0.83, 0.78), "dk": (0.17, 0.2, 0.28), "fr": (0.12, 0.13, 0.16), "gr": (0.035, 0.037, 0.045)}
GRIP_Z, GRIP_Y, GRIP_R = -0.95, 0.04, 0.24
CHAMF = 0.42  # (the 45-degree edges: this share of the smaller half-size cut off each corner)
KS = [1.0, 1.15, 1.3, 1.45, 1.5, 1.65, 1.8, 2.0]  # (the white part's scale, the Developer to choose: fp_forearm_k<pct>.glb; FpArms --fp-arm-k=<pct>)


class Piece:
    def __init__(self, mirror=1.0):
        self.mirror = mirror
        self.tris = {}

    def box(self, x0, x1, y0, y1, z0, z1, col, bevel=0.03):
        bm = bmesh.new()
        vs = [bm.verts.new(Vector((x * self.mirror, y, z))) for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)]
        bmesh.ops.convex_hull(bm, input=vs)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        if bevel > 0.0:
            bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=1, affect="EDGES", clamp_overlap=True)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        bmesh.ops.triangulate(bm, faces=bm.faces[:])
        out = self.tris.setdefault(col, [])
        for f in bm.faces:
            out += [v.co.copy() for v in f.verts]
        bm.free()

    def octbox(self, w, t, z0, z1, col):
        """A long box along z, half width w and half height t, its four long edges cut off at 45 degrees (an octagon section, each cut
        CHAMF of the smaller half-size), the ends a touch bevelled."""
        c = min(w, t) * CHAMF
        sec = [(w, t - c), (w - c, t), (-w + c, t), (-w, t - c), (-w, -t + c), (-w + c, -t), (w - c, -t), (w, -t + c)]
        bm = bmesh.new()
        vs = [bm.verts.new(Vector((x * self.mirror, y, z))) for z in (z0, z1) for (x, y) in sec]
        bmesh.ops.convex_hull(bm, input=vs)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        bmesh.ops.triangulate(bm, faces=bm.faces[:])
        out = self.tris.setdefault(col, [])
        for f in bm.faces:
            out += [v.co.copy() for v in f.verts]
        bm.free()

    def export(self, name, prefix):
        for o in list(bpy.data.objects):
            bpy.data.objects.remove(o)
        for me in list(bpy.data.meshes):  # (the last piece's meshes too, or Blender numbers the names ".002" and the game loses the colour)
            bpy.data.meshes.remove(me)
        for m in list(bpy.data.materials):
            bpy.data.materials.remove(m)
        sc = bpy.context.scene
        n = 0
        for col, t in self.tris.items():
            me = bpy.data.meshes.new("%s_%s" % (prefix, col))
            vs = [(p.x, -p.z, p.y) for p in t]  # (Godot -> Blender; the glTF export turns it back)
            me.from_pydata(vs, [], [(i, i + 1, i + 2) for i in range(0, len(vs), 3)])
            me.validate()
            for poly in me.polygons:
                poly.use_smooth = False
            m = bpy.data.materials.new(col)
            m.diffuse_color = COL[col] + (1.0,)
            me.materials.append(m)
            o = bpy.data.objects.new(me.name, me)
            sc.collection.objects.link(o)
            n += len(vs) // 3
        path = os.path.join(OUT, name)
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_apply=True, export_normals=True, export_materials="EXPORT")
        print("FP BOX: %s (%d triangles)" % (path, n))


def forearm(k=1.0):
    p = Piece()
    H = 2.9
    W, T = 0.46 * k, 0.4 * k  # (half width, half height: at k 1 a touch inside the old forearm's cuff)
    p.octbox(W, T, -H, H - 0.42, "lt")  # the white box, elbow to the wrist mount (nothing else on it: the Developer, "dont add random shit to the arms")
    p.box(-0.53, 0.53, -0.47, 0.47, H - 0.46, H + 0.02, "gr", 0.04)  # the black wrist mount, proud of the box
    p.box(-0.4, 0.4, -0.36, 0.36, H + 0.02, H + 0.1, "gr", 0.02)  # (its face, the socket the hand plugs into)
    p.export("fp_forearm.glb" if k == 1.0 and False else "fp_forearm_k%d.glb" % round(k * 100), "fpb")


def upperarm(k=1.0):
    p = Piece()
    H = 3.4
    W, T = 0.5 * k, 0.44 * k
    p.octbox(W, T, -H, H, "lt")
    p.export("fp_upperarm_k%d.glb" % round(k * 100), "fpbu")


def hand(mirror, cradle=False):
    p = Piece(mirror)
    # the black wrist mount, seated in the forearm's socket, and a dark hinge block
    p.box(-0.38, 0.38, -0.34, 0.34, -0.14, 0.12, "gr", 0.03)
    p.box(-0.44, 0.44, -0.24, 0.24, -0.3, -0.12, "fr", 0.03)
    # the palm and its navy back plate
    p.box(-0.48, 0.48, -0.3, 0.34, -0.74, -0.28, "fr", 0.04)
    p.box(-0.42, 0.42, 0.33, 0.41, -0.7, -0.33, "dk", 0.02)
    xs = [(-0.47, -0.25), (-0.22, -0.01), (0.02, 0.23), (0.26, 0.47)]  # the four fingers across x (thumb side first)
    if not cradle:
        top0, top1 = GRIP_Y + GRIP_R + 0.02, GRIP_Y + GRIP_R + 0.22  # (over the channel)
        front0, front1 = GRIP_Z - GRIP_R - 0.02, GRIP_Z - GRIP_R - 0.22
        bot1, bot0 = GRIP_Y - GRIP_R - 0.02, GRIP_Y - GRIP_R - 0.2
        for k, (x0, x1) in enumerate(xs):
            short = 0.08 if k == 3 else 0.0  # (the little finger a touch shorter)
            p.box(x0, x1, top0, top1, front0 + 0.02, -0.7, "fr", 0.025)  # over the grip
            p.box(x0, x1, bot0 + 0.06, top1, front1, front0, "fr", 0.025)  # down its front
            p.box(x0, x1, bot0, bot1, front1 + 0.02, GRIP_Z + 0.02 - short, "fr", 0.025)  # and the tip curled back under it
            p.box(x0 + 0.03, x1 - 0.03, top1 - 0.01, top1 + 0.05, -0.92, -0.72, "dk", 0.012)  # the knuckle plate
        # the thumb: beside the fingers on the inner side, hooked over the grip
        p.box(-0.66, -0.49, -0.12, 0.3, -0.72, -0.4, "fr", 0.03)
        p.box(-0.66, -0.49, top0 - 0.05, top1 - 0.04, front0 + 0.05, -0.62, "fr", 0.025)
        p.box(-0.66, -0.49, GRIP_Y - 0.06, top1 - 0.04, front1 + 0.08, front0 + 0.05, "fr", 0.025)
    else:
        for k, (x0, x1) in enumerate(xs):
            ln = 0.1 if k == 3 else 0.0
            p.box(x0, x1, -0.22, 0.14, -1.22 + ln, -0.72, "fr", 0.025)  # straight out
            p.box(x0, x1, -0.5, -0.06, -1.5 + ln, -1.18 + ln, "fr", 0.025)  # cupped down toward the palm's side
            p.box(x0 + 0.03, x1 - 0.03, 0.13, 0.19, -1.0, -0.74, "dk", 0.012)
        p.box(-0.7, -0.48, -0.3, 0.08, -0.82, -0.36, "fr", 0.03)  # the thumb spread on the near side
        p.box(-0.82, -0.62, -0.42, -0.08, -1.12, -0.78, "fr", 0.025)
    return p


bpy.ops.wm.read_factory_settings(use_empty=True)
os.makedirs(OUT, exist_ok=True)
for k in KS:
    forearm(k)
    upperarm(k)
hand(1.0).export("fp_fist_r.glb", "fpbf")
hand(-1.0).export("fp_fist_l.glb", "fpbf")
hand(-1.0, True).export("fp_cradle_l.glb", "fpbf")
