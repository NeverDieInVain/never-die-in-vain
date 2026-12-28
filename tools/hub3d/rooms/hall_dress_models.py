"""THE HALL OF HEROES' new props (tools/hub3d/rooms/hall_dress.json; built in Blender by tools/blender/hub3d_dress.py
with tools/blender/dresslib.py). Personal tributes left by the people who visit a memorial: restrained, solemn, each with
its small story (GPT's plan: docs/media/rooms3d/hall/rearrange/plan.md). Metres, real size (the dress config's "scale"
sizes them to the painting), round the origin on the floor, facing south (-Y, the camera)."""
import math
from dresslib import ball, box, cloth, cyl, plane, torus, tube

OLIVE = (0.3, 0.33, 0.2)
OLIVE_D = (0.22, 0.24, 0.15)
STEEL = (0.55, 0.57, 0.6)
DARK = (0.12, 0.12, 0.14)
LEATHER = (0.16, 0.12, 0.1)
WOOD = (0.45, 0.28, 0.15)
WOOD_D = (0.32, 0.2, 0.11)
WHITE = (0.9, 0.89, 0.85)
CREAM = (0.88, 0.82, 0.66)
PAPER = (0.85, 0.8, 0.68)
NAVY = (0.14, 0.18, 0.32)
RED = (0.55, 0.16, 0.13)
GOLD = (0.78, 0.6, 0.25)
WAX = (0.92, 0.88, 0.75)
FLAME = (1.0, 0.8, 0.35)
GREEN = (0.24, 0.42, 0.2)
GLASS = (0.55, 0.68, 0.62)
GREY = (0.45, 0.46, 0.5)


def candle(x, y, h, z=0.0, r=0.035):
    return [cyl(r, h, (x, y, z), WAX, n=12), cyl(0.012, 0.035, (x, y, z + h), FLAME, n=6, r2=0.002)]


def boot(x, y, rz=0.0, tipped=False):
    """A combat boot: the shaft and the foot."""
    if tipped:
        return [box(0.28, 0.11, 0.1, (x, y, 0), LEATHER, bevel=0.03, rz=rz),
                box(0.12, 0.2, 0.11, (x - 0.13 * math.cos(math.radians(rz)), y - 0.13 * math.sin(math.radians(rz)), 0.0),
                    LEATHER, bevel=0.03, rz=rz + 90)]
    return [box(0.11, 0.28, 0.1, (x, y - 0.05, 0), LEATHER, bevel=0.03, rz=rz),
            box(0.11, 0.12, 0.22, (x, y + 0.04, 0.08), LEATHER, bevel=0.025, rz=rz),
            box(0.115, 0.125, 0.02, (x, y + 0.04, 0.29), DARK, rz=rz)]


def field_kit(p):
    """A pilot's field kit returned and never collected: a closed duffel, the flight helmet resting on it, the boots
    side by side in front, a small framed photo propped against the duffel, one candle."""
    parts = [box(0.62, 0.32, 0.28, (0, 0.08, 0), OLIVE, bevel=0.1),                       # duffel
             torus(0.07, 0.012, (0.0, 0.08, 0.27), DARK, rx=90),                           # its strap loop
             box(0.6, 0.03, 0.03, (0, -0.07, 0.2), OLIVE_D),                               # zip seam
             ball(0.15, (0.08, 0.1, 0.4), (0.82, 0.82, 0.78), sz=0.9),                     # helmet
             box(0.2, 0.06, 0.08, (0.08, -0.04, 0.36), (0.25, 0.3, 0.35), rx=-20),         # its visor
             plane(0.12, 0.16, (-0.24, -0.1, 0.0), GOLD, rx=75),                            # photo frame
             plane(0.09, 0.12, (-0.24, -0.103, 0.016), (0.55, 0.5, 0.45), rx=75)]          # the photo
    parts += boot(-0.1, -0.3) + boot(0.06, -0.3)
    parts += candle(0.3, -0.22, 0.12)
    return parts


def flag_tribute(p):
    """A folded flag in its triangle on a low wooden stand, dog tags on their chain draped over it, sealed letters tied
    with cord leaning on the stand, two white lilies laid across the front."""
    s = 0.42
    parts = [box(0.55, 0.32, 0.18, (0, 0, 0), WOOD, bevel=0.015),                           # the stand
             box(0.6, 0.36, 0.03, (0, 0, 0.18), WOOD_D, bevel=0.01)]
    # the folded flag: a thick triangle standing on the stand, facing south
    import bmesh
    import bpy
    from mathutils import Vector
    bm = bmesh.new()
    t = 0.06
    vs = [bm.verts.new(v) for v in ((-s / 2, -t, 0), (s / 2, -t, 0), (0, -t, s * 0.5), (-s / 2, t, 0), (s / 2, t, 0), (0, t, s * 0.5))]
    for f in ((0, 1, 2), (5, 4, 3), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)):
        bm.faces.new([vs[i] for i in f])
    me = bpy.data.meshes.new("flag")
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("flag", me)
    bpy.context.scene.collection.objects.link(ob)
    import dresslib
    ob.data.materials.append(dresslib.mat(NAVY))
    ob.location = Vector((0, 0, 0.21))
    parts.append(ob)
    parts += [plane(0.08, 0.05, (0.08, -0.07, 0.36), STEEL, rx=70),                          # dog tags
              plane(0.08, 0.05, (0.11, -0.072, 0.33), STEEL, rx=70),
              tube([(0.0, -0.065, 0.46), (0.06, -0.07, 0.42), (0.09, -0.075, 0.38)], 0.004, STEEL),
              box(0.2, 0.03, 0.13, (-0.38, -0.05, 0), CREAM, rz=-8, rx=-12),               # sealed letters, tied
              box(0.2, 0.03, 0.13, (-0.36, -0.08, 0), WHITE, rz=4, rx=-12),
              box(0.22, 0.035, 0.012, (-0.37, -0.07, 0.06), RED, rz=-2, rx=-12),           # the cord
              cyl(0.008, 0.42, (-0.15, -0.22, 0.015), GREEN, ry=90, rz=8),                  # two lilies laid down
              cyl(0.008, 0.4, (-0.1, -0.26, 0.015), GREEN, ry=90, rz=-6),
              ball(0.05, (0.26, -0.19, 0.03), WHITE, sz=0.6), ball(0.05, (0.3, -0.25, 0.03), WHITE, sz=0.6)]
    return parts


def visitor_bench(p):
    """A narrow two-seat wooden bench facing north, worn smooth; a folded wool coat beside the seat and a walking stick
    leaning on the arm: someone elderly visits often and stays a long time."""
    w, d, h = 1.3, 0.38, 0.36
    parts = [box(w, d, 0.06, (0, 0, h - 0.06), WOOD, bevel=0.015),
             box(w, 0.05, 0.4, (0, 0.17, h), WOOD_D, bevel=0.01, rx=8)]                    # back (north side)
    for x in (-w / 2 + 0.08, w / 2 - 0.08):
        for y in (-d / 2 + 0.05, d / 2 - 0.05):
            parts.append(box(0.06, 0.06, h - 0.06, (x, y, 0), WOOD_D))
    parts += [box(0.06, d, 0.22, (-w / 2, 0, h), WOOD_D), box(0.06, d, 0.22, (w / 2, 0, h), WOOD_D)]  # arms
    parts.append(cloth(0.42, 0.32, (0.36, -0.01, h), (0.3, 0.27, 0.25), folds=0.03, seed=3, thick=0.05))  # folded coat
    # the walking stick leaning on the arm, its crook over the arm's top
    parts.append(tube([(0.72, 0.0, 0.0), (0.68, 0.0, 0.3), (0.66, 0.0, h + 0.2)], 0.016, WOOD_D))
    parts.append(torus(0.045, 0.014, (0.66, 0.045, h + 0.2), WOOD_D, rx=0, ry=90))
    return parts


def memorial_cluster(p):
    """Comrades' tributes added over time: three mismatched framed photographs propped up, flight gloves laid on a
    folded cloth with a small metal squadron badge, a burnt-out candle."""
    parts = [cloth(0.5, 0.3, (0.0, -0.05, 0), (0.6, 0.12, 0.12), folds=0.008, seed=8, thick=0.02),
             plane(0.16, 0.22, (-0.22, 0.12, 0), WOOD_D, rx=75, rz=8),
             plane(0.12, 0.17, (-0.22, 0.118, 0.02), (0.6, 0.55, 0.48), rx=75, rz=8),
             plane(0.2, 0.15, (0.0, 0.14, 0), GOLD, rx=78),
             plane(0.16, 0.11, (0.0, 0.138, 0.018), (0.5, 0.52, 0.55), rx=78),
             plane(0.13, 0.18, (0.21, 0.11, 0), DARK, rx=72, rz=-10),
             plane(0.09, 0.13, (0.21, 0.108, 0.02), (0.62, 0.57, 0.5), rx=72, rz=-10),
             box(0.1, 0.14, 0.025, (-0.08, -0.08, 0.02), LEATHER, bevel=0.01, rz=12),       # gloves
             box(0.1, 0.14, 0.025, (0.04, -0.1, 0.02), LEATHER, bevel=0.01, rz=-18),
             cyl(0.03, 0.008, (0.16, -0.08, 0.02), GOLD, n=6),                              # squadron badge
             cyl(0.03, 0.04, (0.27, -0.12, 0), WAX), cyl(0.034, 0.008, (0.27, -0.12, 0), (0.7, 0.68, 0.6))]
    return parts


def child_offering(p):
    """A child's tribute: a tiny hand-built mech model, a creased crayon drawing, one white flower in a reused glass
    bottle."""
    return [box(0.06, 0.05, 0.08, (0, 0, 0.0), (0.6, 0.62, 0.66)),                         # model: legs
            box(0.09, 0.06, 0.07, (0, 0, 0.08), (0.5, 0.55, 0.62)),                        # torso
            box(0.04, 0.04, 0.035, (0, 0, 0.15), (0.6, 0.62, 0.66)),                       # head
            box(0.025, 0.025, 0.07, (-0.06, 0, 0.08), (0.45, 0.48, 0.55)), box(0.025, 0.025, 0.07, (0.06, 0, 0.08), (0.45, 0.48, 0.55)),
            plane(0.22, 0.16, (0.2, -0.05, 0.003), PAPER, rx=0, rz=-12),                    # drawing, creased
            plane(0.1, 0.07, (0.16, -0.08, 0.006), (0.4, 0.55, 0.8), rx=0, rz=-12),
            cyl(0.035, 0.14, (-0.18, 0.04, 0), GLASS, r2=0.02),                            # bottle
            cyl(0.006, 0.12, (-0.18, 0.04, 0.14), GREEN), ball(0.04, (-0.18, 0.04, 0.27), WHITE, sz=0.7)]


def farewell(p):
    """An unfinished farewell: a worn kneeling cushion, an open letter beside it with a capped pen, one wilted bouquet
    laid down with care."""
    return [cloth(0.42, 0.34, (0, 0, 0), (0.45, 0.14, 0.14), folds=0.012, seed=6, thick=0.08),
            plane(0.2, 0.26, (0.36, -0.02, 0.003), PAPER, rx=0, rz=6),
            plane(0.2, 0.26, (0.56, -0.01, 0.003), PAPER, rx=0, rz=-4),
            cyl(0.008, 0.13, (0.46, -0.18, 0.008), DARK, ry=90, rz=20),
            cyl(0.01, 0.4, (-0.38, -0.12, 0.02), (0.35, 0.4, 0.2), ry=90, rz=-25),          # bouquet stems
            ball(0.07, (-0.55, -0.04, 0.04), (0.75, 0.68, 0.6), sz=0.6),                    # drooping heads
            ball(0.05, (-0.52, 0.04, 0.04), (0.7, 0.62, 0.55), sz=0.6),
            plane(0.16, 0.12, (-0.45, -0.07, 0.05), (0.85, 0.82, 0.72), rx=0, rz=-25)]      # its paper wrap


def vigil_tray(p):
    """The annual vigil: a low metal tray of short candles at different burn heights, a match tin, a wax-stained
    cloth folded beside it."""
    parts = [box(0.62, 0.36, 0.04, (0, 0, 0), STEEL, bevel=0.01), box(0.62, 0.36, 0.008, (0, 0, 0.04), (0.4, 0.4, 0.42))]
    for k, (x, y, h) in enumerate([(-0.22, -0.08, 0.12), (-0.1, 0.07, 0.07), (0.0, -0.1, 0.16), (0.12, 0.08, 0.05),
                                    (0.22, -0.06, 0.1), (-0.2, 0.1, 0.04)]):
        parts += candle(x, y, h, z=0.045, r=0.03)
    parts += [box(0.08, 0.05, 0.02, (0.42, -0.1, 0), (0.65, 0.2, 0.15)),
              cloth(0.24, 0.18, (0.42, 0.1, 0), (0.85, 0.82, 0.72), folds=0.006, seed=9, thick=0.02)]
    return parts


MODELS = {"field_kit": field_kit, "flag_tribute": flag_tribute, "visitor_bench": visitor_bench,
          "memorial_cluster": memorial_cluster, "child_offering": child_offering, "farewell": farewell,
          "vigil_tray": vigil_tray}
