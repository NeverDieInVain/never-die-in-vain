"""The allied VEHICLE CREWS, v2 (2026-10-25; the Developer's playtest: "did army guys on top of tanks get redone?"): the
commanders and gunners up in their hatches, the drivers and the gun crews (scripts/allies.gd draws them in one
MultiMesh, posed per vehicle) rebuilt on infantry v2's look (tools/blender/infantry_v2.py: its very parts, one figure).

  blender -b --factory-startup --python tools/blender/vehicle_crew_v2.py      build + export

A 1998 JGSDF crewman: infantry v2's painted face (eyes, brows, nose, mouth, the chin strap), its Type 2 camouflage
uniform (painted braces and belt; a third of the crews in the old plain olive drab: the vehicle shader picks per
figure), black boots and bare hands, arms hanging; the padded crew helmet, and over it the old figure's earpieces
EXACTLY as they were (one box, 0.26 x 0.08 x 0.09 at 1.6 m: the Developer is fine with those). No pack, pouches or
rifle. The old crew figure's frame: origin at the feet, -Z forward, hips 0.86-0.94, shoulders 1.43-1.46, the
crown 1.77 (allies.gd sinks a commander 1.05 m into his hatch, a driver 0.55 m into his seat: unchanged).

Two LODs, as the vehicles' own (allies.gd DRAW LOD: a vehicle past FAR_D 280 m draws its "*_far" meshes, its crew
the far figure): crew_near (~500 triangles since 2026-11-09) and crew_far (~40: infantry v2's mid shapes).

For the vehicles' shader (shaders/ally_vehicle.gdshader, the crew's own material: allies.gd): COLOR is LINEAR (the
design colours squared as soldier.gdshader does: pow 2.2), UV infantry_tex.png's (a multiplier: 0.5 = none; the
"cloth" path), UV2 zero (no number faces).

Out: assets/allies/crew_v2.glb (crew_near, crew_far), assets/allies/src/crew_v2.blend. No texture of its own.
"""
import math
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lowpoly_lib as L  # noqa: E402
from lowpoly_lib import V  # noqa: E402
import infantry_v2 as I  # noqa: E402  (its parts; its own build runs only as __main__)

GLB = os.path.join(I.OUT, "crew_v2.glb")
BLEND = os.path.join(I.OUT, "src", "crew_v2.blend")
CREW = (0.17, 0.16, 0.13)  # (the old crew helmet's and earpieces' colour, sRGB)


def earpieces(m):
    # The old figure's earpieces, as they were: _box(Vector3(0, 1.6, 0), Vector3(0.26, 0.08, 0.09), crew colour).
    L.box(m, V(0.0, 1.6, 0.0), (0.26, 0.08, 0.09), uv=I.FLAT_UV, col=CREW)


def helmet(m):
    # The padded crew helmet, rounder than infantry v2's gun crew dome (whose six sides ran to a point): down over the
    # ears and the nape, a band round the brow, a crown, the top. Plain (the old one's colour).
    n = 10
    ys = [1.6 - 0.04 * abs(math.sin((k + 0.5) / n * math.tau)) for k in range(n)]
    rs = [I.ring(1.565, 0.114, 0.12, n, 0.5, cz=0.006, ys=ys),
          I.ring(1.64, 0.126, 0.134, n, 0.5, cz=0.004),
          I.ring(1.71, 0.118, 0.126, n, 0.5, cz=0.004),
          I.ring(1.755, 0.086, 0.092, n, 0.5, cz=0.004)]
    I.loft(m, rs, [1.0, 0.6, 0.35, 0.15], I.HELMET, (0, 0), CREW, n, 0.5, apex=V(0.0, 1.78, 0.004), point_uv=I.FLAT_UV)


def near():
    m = L.Model("crew_near")
    I.head_near(m)
    helmet(m)
    earpieces(m)
    I.torso_near(m)
    I.legs_near(m)
    I.arms_near(m)
    return m


def far():
    m = L.Model("crew_far")
    # head: the face, three sides, chin to brow; the padded helmet a four-sided dome over it
    rs = [I.ring(1.455, 0.075, 0.075, 3, 0.5, cz=0.01), I.ring(1.62, 0.105, 0.1, 3, 0.5, cz=0.02)]
    I.loft(m, rs, [1.0, 0.25], I.FACE, (0, 0), I.SKIN, 3, 0.5)
    rs = [I.ring(1.57, 0.13, 0.128, 4, 0.0, cz=0.004)]
    I.loft(m, rs, [1.0], I.HELMET, (0, 0), CREW, 4, 0.0, apex=V(0, 1.77, 0.0), point_uv=I.FLAT_UV)
    # torso: four sides
    rs = [I.ring(0.86, 0.172, 0.108, 4, 0.5), I.ring(1.44, 0.205, 0.112, 4, 0.5)]
    I.loft(m, rs, [1.0, 0.0], I.TORSO, (0, 0), I.UNIFORM, 4, 0.5, smooth=False)
    # legs (the boots painted at the strip's foot) and arms: three sides each
    for s in (-1.0, 1.0):
        x = s * 0.105
        rs = [I.ring(0.0, 0.07, 0.1, 3, 0.5, cx=x, cz=-0.02), I.ring(0.94, 0.085, 0.095, 3, 0.5, cx=x)]
        I.loft(m, rs, [1.0, 0.0], I.LEGS, (0, 0), I.TROUSERS, 3, 0.5, smooth=False, mirror=s < 0)
        x = s * 0.27
        rs = [I.ring(0.84, 0.044, 0.05, 3, 0.5, cx=x), I.ring(1.455, 0.06, 0.066, 3, 0.5, cx=x)]
        I.loft(m, rs, [1.0, 0.0], I.SLEEVE, (0, 0), I.UNIFORM, 3, 0.5, smooth=False, mirror=s < 0)
    return m


def for_vehicles(m):
    """The vehicles' shader's conventions: linear colours (pow 2.2, as soldier.gdshader squares them), UV2 zero."""
    out = []
    for pts, uvs, uv2s, cols, sm in m.faces:
        lin = [tuple(max(0.0, c[i]) ** 2.2 for i in range(3)) for c in cols]
        out.append((pts, uvs, [(0.0, 0.0)] * len(pts), lin, sm))
    m.faces = out
    return m


def main():
    L.reset_scene()
    objs = []
    for fn in (near, far):
        mdl = for_vehicles(fn())
        objs.append(mdl.build(sharp_deg=80))
        print("CREW_V2 %s: %d tris" % (mdl.name, mdl.tris()))
    os.makedirs(os.path.dirname(BLEND), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=BLEND)
    L.export(objs, GLB)
    print("CREW_V2 wrote", GLB)


main()
