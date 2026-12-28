"""The line's INFANTRY, v2 (2026-10-24; scripts/infantry.gd draws them in MultiMeshes by the hundred along the trench
lines, the depot and the home base, every pose worked out in shaders/soldier.gdshader). The Developer: bring the foot
soldiers up to the civilians' standard (tools/blender/civilian_v2.py), cheap but like the civvies.

  blender -b --factory-startup --python tools/blender/infantry_v2.py      build + export (+ the texture)

A 1998 JGSDF infantryman: the Type 88 helmet (its cover, the brim flared low over the ears), a painted face (eyes,
brows, nose, mouth, the chin strap), the Type 2 camouflage uniform (some soldiers still in the old plain olive drab:
the shader picks per soldier), webbing (braces and belt painted, two ammo pouches modelled), a pack and bedroll, black
boots, a Type 89 rifle (stock, receiver, handguard, barrel, curved magazine, pistol grip). The kit variants as the old
figure: a radioman's set and aerial, an officer's field cap, a gun crew's padded helmet.

THE SKELETON is the old figure's, exactly (the shader's constants): hips 0.92, shoulders (+-0.27, 1.42), the neck 1.47,
the hand's middle 0.535 below the shoulder, the rifle hanging muzzle-down at x 0.14, z -0.17 from the right shoulder
(the butt at the top, 1.50; its top side, the sights, towards -z; the magazine and grip on its +z side: underneath once
the shader swings it up), the muzzle flash at (0.14, 0.47, -0.17). Every pose then works as before.

Per vertex (UV2, read by Godot exactly): x = part + 8 * material, y = kits + 16 * lod.
  part      0 torso (and pack, pouches, radio), 1 head (and headgear), 2 left leg, 3 right leg, 4 left arm, 5 right
            arm, 6 muzzle flash, 7 rifle
  material  0 cloth, 1 webbing / gear, 2 skin, 3 none (boots, rifle), 4 helmet / cap, 5 the flash
  kits      a bit per kit wearing it (1 rifleman, 2 radioman, 4 officer, 8 gun crew)
  lod       0 mid, 1 near, 2 far cards (only the --soldierlod tint reads it)
COLOR: the design colour (sRGB: the shader squares it to linear and jitters it per soldier by material).
UV: the atlas (assets/allies/infantry_tex.png, 64 x 256, linear, repeats across): a MULTIPLIER on the colour (0.5 =
none) carrying the camouflage, the painted webbing, faces and details. Every strip runs the texture's full width, so a
loft's u wraps round the body with no seam to hide. The cloth strips (rows 0-96) are painted twice: Type 2 camouflage,
then (rows 96-192) the same in plain olive drab; the shader shifts a soldier's cloth down to the second copy. The face
strip has a strapless twin (the officer's cap has no chin strap).

Out: assets/allies/infantry_v2.glb (inf_near, inf_mid, inf_far), assets/allies/infantry_tex.png,
assets/allies/src/infantry_v2.blend.
"""
import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lowpoly_lib as L  # noqa: E402
from lowpoly_lib import V  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "allies")
GLB = os.path.join(OUT, "infantry_v2.glb")
TEX = os.path.join(OUT, "infantry_tex.png")
BLEND = os.path.join(OUT, "src", "infantry_v2.blend")
TW, TH = 64, 256

# --- the atlas: strips (y0, y1) the full width, and small cells (x0, y0, x1, y1) -------------------------------------
TORSO = (0, 32)
LEGS = (32, 60)
SLEEVE = (60, 76)
HELMET = (76, 90)
CAP = (90, 96)
OD_SHIFT = 96          # the plain olive drab copy of rows 0-96
FACE = (192, 212)
FACE2 = (212, 232)     # (no chin strap)
GEAR = (0, 232, 16, 256)
PACK = (16, 232, 40, 256)
RADIO = (40, 232, 56, 256)
FLAT = (56, 232, 64, 256)

# --- colours (sRGB design colours, the old figure's) -----------------------------------------------------------------
UNIFORM = (0.34, 0.37, 0.24)
TROUSERS = (0.31, 0.34, 0.22)
GEARC = (0.24, 0.25, 0.17)
POUCH = (0.27, 0.28, 0.18)
HELMETC = (0.30, 0.33, 0.21)
SKIN = (0.80, 0.62, 0.48)
STRAP = (0.14, 0.13, 0.10)
BOOT = (0.12, 0.10, 0.08)
RIFLE = (0.09, 0.09, 0.09)
RADIOC = (0.20, 0.23, 0.16)
CAPC = (0.40, 0.38, 0.25)
CREW = (0.17, 0.16, 0.13)
FLASH = (1.0, 0.85, 0.4)
ROLL = (0.29, 0.31, 0.20)

M_ALL, M_HELMET, M_PACK, M_RADIO, M_CAP, M_CREW = 15, 3, 1, 2, 4, 8
CLOTH, GEAR_M, SKIN_M, PLAIN, HELM_M, FLASH_M = 0, 1, 2, 3, 4, 5
TORSO_P, HEAD_P, LLEG, RLEG, LARM, RARM, FLASH_P, RIFLE_P = range(8)


def U2(part, mat, kits=M_ALL, lod=1):
    return (float(part + 8 * mat), float(kits + 16 * lod))


def sv(strip, v, inset=0.75):
    """v (0 top .. 1 bottom) down a strip, in the texture's v (pulled in from the strip's edges)."""
    y0, y1 = strip[0] + inset, strip[1] - inset
    return (y0 + (y1 - y0) * v) / TH


def cell_pt(c, u, v, inset=0.75):
    x0, y0, x1, y1 = c[0] + inset, c[1] + inset, c[2] - inset, c[3] - inset
    return ((x0 + (x1 - x0) * u) / TW, (y0 + (y1 - y0) * v) / TH)


def cell_quad(c, u0=0.0, v0=0.0, u1=1.0, v1=1.0):
    """A face's 4 uvs in the corner order bottom-left, bottom-right, top-right, top-left (as hexa / box faces)."""
    return [cell_pt(c, u0, v1), cell_pt(c, u1, v1), cell_pt(c, u1, v0), cell_pt(c, u0, v0)]


FLAT_UV = cell_pt(FLAT, 0.5, 0.5)


# --- lofts with a wrapping u ------------------------------------------------------------------------------------------

def ring(cy, hw, hd, n, phase=0.0, cx=0.0, cz=0.0, front=1.0, ys=None):
    """n points round an ellipse from the FRONT (-z) turning to +x (L.ring); ys: each point's own height."""
    pts = L.ring(cy, hw, hd, n, phase, cx=cx, cz=cz, front_bulge=front)
    if ys is not None:
        for p, y in zip(pts, ys):
            p.y = y
    return pts


def loft(m, rings, vs, strip, uv2, col, n, phase, smooth=True, mirror=False, apex=None, apex_v=0.0, cap_top=None,
         cap_bottom=None, uv_cell=None, point_uv=None):
    """Bands between rings (bottom first). u round the body: 0.5 the front, 0.25 the figure's right (+x) as seen
    facing it, wrapping (the texture repeats across); mirror: the other way round (a left limb painted as a right).
    vs: each ring's v down the strip (0 top). apex: a point capping the top ring (a dome), its v apex_v.
    cap_top / cap_bottom: a flat fan at the top / bottom ring, its uv the single point given."""
    sgn = -1.0 if not mirror else 1.0
    us = [0.5 + sgn * (k + phase) / n for k in range(n + 1)]
    V_ = (lambda v: sv(strip, v)) if uv_cell is None else (lambda v: cell_pt(uv_cell, 0.5, v)[1])
    for j in range(len(rings) - 1):
        a, b = rings[j], rings[j + 1]
        for k in range(n):
            k1 = (k + 1) % n
            pts = [a[k], b[k], b[k1], a[k1]]
            uvs = [(us[k], V_(vs[j])), (us[k], V_(vs[j + 1])), (us[k + 1], V_(vs[j + 1])), (us[k + 1], V_(vs[j]))]
            m.face(pts, [point_uv] * 4 if point_uv else uvs, uv2, col, smooth)
    top = rings[-1]
    if apex is not None:
        for k in range(n):
            k1 = (k + 1) % n
            um = (us[k] + us[k + 1]) * 0.5
            uvs = [(us[k], V_(vs[-1])), (um, V_(apex_v)), (us[k + 1], V_(vs[-1]))]
            m.face([top[k], Vector(apex), top[k1]], [point_uv] * 3 if point_uv else uvs, uv2, col, smooth)
    if cap_top is not None:
        m.face(list(reversed(top)), [cap_top] * n, uv2, col, False)
    if cap_bottom is not None:
        m.face(list(rings[0]), [cap_bottom] * n, uv2, col, False)


def hexa(m, c, uv2, col, skip=(), uvs=None, uv=FLAT_UV):
    L.hexa(m, c, uv=uv, uv2=uv2, col=col, skip=skip, uvs=uvs)


def bx(x0, x1, y0, y1, z0, z1):
    """Cube-order corners of an axis box (bit 0 +x, bit 1 +y, bit 2 +z)."""
    return [V(x1 if i & 1 else x0, y1 if i & 2 else y0, z1 if i & 4 else z0) for i in range(8)]


def quad(m, pts, uv2, col, uvs=None):
    m.face(pts, uvs or [FLAT_UV] * 4, uv2, col)


def flash(m, lod, both=True):
    """The muzzle flash: crossed quads at the muzzle (the shader folds them to a point between shots)."""
    mz = V(0.14, 0.47, -0.17)
    for q in range(2 if both else 1):
        a = V(0.14, 0, 0) if q == 0 else V(0, 0, 0.14)
        b = V(0, 0.22, 0)
        quad(m, [mz - a - b * 0.5, mz + a - b * 0.5, mz + a + b * 0.5, mz - a + b * 0.5], U2(FLASH_P, FLASH_M, M_ALL, lod), FLASH)


# --- the near figure (a rifleman draws ~218 triangles) ---------------------------------------------------------------

def head_near(m):
    # (2026-11-09, the Developer: "crude": eight sides, a real jaw and neck.) A ridge down the face (the nose), the crown
    # left open: every kit wears headgear over it. v as before: the chin 1.0, the nose 0.43, the brow 0.
    n = 8
    rs = [ring(1.44, 0.05, 0.056, n, cz=0.008),
          ring(1.485, 0.066, 0.078, n, cz=0.002),
          ring(1.525, 0.082, 0.094, n, front=1.03),
          ring(1.575, 0.09, 0.102, n, front=1.08),
          ring(1.648, 0.092, 0.102, n, cz=0.004)]
    loft(m, rs, [1.0, 0.82, 0.62, 0.38, 0.0], FACE, U2(HEAD_P, SKIN_M), SKIN, n, 0.0)


def helmet_near(m):
    # The Type 88: a rounded dome, the brim flaring low over the ears and the back, higher over the brow; the cover
    # painted (camouflage, a band).
    n = 10
    ys = []
    for k in range(n):
        a = (k + 0.5) / n * math.tau
        side = abs(math.sin(a))
        back = max(0.0, -math.cos(a))
        ys.append(1.622 - 0.04 * side + 0.012 * back)
    rs = [ring(0.0, 0.142, 0.158, n, 0.5, cz=0.006, ys=ys),
          ring(1.665, 0.133, 0.148, n, 0.5, cz=0.004),
          ring(1.725, 0.122, 0.136, n, 0.5, cz=0.004),
          ring(1.77, 0.09, 0.1, n, 0.5, cz=0.005)]
    loft(m, rs, [1.0, 0.62, 0.4, 0.18], HELMET, U2(HEAD_P, HELM_M, M_HELMET), HELMETC, n, 0.5, apex=V(0.0, 1.795, 0.006))


def cap_near(m):
    # The officer's field cap: a soft crown and a peak.
    n = 6
    rs = [ring(1.6, 0.103, 0.113, n, 0.5, cz=0.004), ring(1.725, 0.11, 0.12, n, 0.5, cz=0.01)]
    loft(m, rs, [1.0, 0.0], CAP, U2(HEAD_P, HELM_M, M_CAP), CAPC, n, 0.5, cap_top=(0.5, sv(CAP, 0.5)))
    quad(m, [V(-0.09, 1.612, -0.1), V(0.09, 1.612, -0.1), V(0.08, 1.592, -0.19), V(-0.08, 1.592, -0.19)],
         U2(HEAD_P, HELM_M, M_CAP), CAPC, uvs=[(0.3, sv(CAP, 0.9))] * 4)


def crew_near(m):
    # The gun crew's padded helmet: a ribbed dome down over the ears.
    n = 6
    rs = [ring(1.565, 0.112, 0.118, n, 0.5, cz=0.006, ys=[1.6, 1.56, 1.585, 1.585, 1.56, 1.6]),
          ring(1.7, 0.118, 0.128, n, 0.5, cz=0.004)]
    loft(m, rs, [1.0, 0.3], HELMET, U2(HEAD_P, PLAIN, M_CREW), CREW, n, 0.5, apex=V(0.0, 1.77, 0.004), point_uv=FLAT_UV)


def torso_near(m):
    # (2026-11-09: eight sides: the hips, a waist, the chest, the shoulders falling in to the collar.)
    n = 8
    rs = [ring(0.86, 0.17, 0.11, n, 0.5),
          ring(0.98, 0.158, 0.104, n, 0.5),
          ring(1.12, 0.172, 0.112, n, 0.5, front=1.04),
          ring(1.28, 0.2, 0.124, n, 0.5, front=1.08),
          ring(1.4, 0.222, 0.108, n, 0.5),
          ring(1.46, 0.13, 0.082, n, 0.5),
          ring(1.485, 0.062, 0.062, n, 0.5, cz=0.004)]
    loft(m, rs, [1.0, 0.8, 0.55, 0.28, 0.08, 0.02, 0.0], TORSO, U2(TORSO_P, CLOTH), UNIFORM, n, 0.5, cap_top=(0.5, sv(TORSO, 0.02)))


def pouches_near(m):
    # Two ammo pouches on the belt, either side of the buckle (front, top and outer side drawn).
    for s in (-1.0, 1.0):
        x0, x1 = sorted((s * 0.045, s * 0.15))
        c = bx(x0, x1, 0.94, 1.06, -0.158, -0.092)
        c[2].z += 0.012   # (the flap's slope)
        c[3].z += 0.012
        skip = ("bottom", "+z", "+x" if s < 0 else "-x")
        uvs = {"-z": cell_quad(GEAR, 0.0, 0.0, 1.0, 1.0), "top": cell_quad(GEAR, 0.0, 0.0, 1.0, 0.3),
               "+x": cell_quad(GEAR, 0.0, 0.3, 0.6, 1.0), "-x": cell_quad(GEAR, 0.0, 0.3, 0.6, 1.0)}
        hexa(m, c, U2(TORSO_P, GEAR_M), POUCH, skip=skip, uvs=uvs)


def pack_near(m):
    c = bx(-0.14, 0.14, 1.04, 1.37, 0.095, 0.235)
    c[6].z -= 0.035   # (narrower at the top)
    c[7].z -= 0.035
    hexa(m, c, U2(TORSO_P, GEAR_M, M_PACK), GEARC, skip=("-z",),
         uvs={"+z": cell_quad(PACK, 0.0, 0.0, 1.0, 1.0), "top": cell_quad(PACK, 0.0, 0.0, 1.0, 0.25),
              "+x": cell_quad(PACK, 0.0, 0.3, 0.3, 1.0), "-x": cell_quad(PACK, 0.0, 0.3, 0.3, 1.0),
              "bottom": cell_quad(PACK, 0.0, 0.9, 1.0, 1.0)})
    # The bedroll strapped across the top.
    c = bx(-0.17, 0.17, 1.36, 1.44, 0.1, 0.205)
    hexa(m, c, U2(TORSO_P, CLOTH, M_PACK), ROLL, skip=("bottom",),
         uvs={k: [(u, sv(CAP, v)) for u, v in ((0.0, 1.0), (0.6, 1.0), (0.6, 0.0), (0.0, 0.0))]
              for k in ("+z", "-z", "top", "+x", "-x")})


def radio_near(m):
    c = bx(-0.14, 0.14, 0.99, 1.43, 0.095, 0.27)
    hexa(m, c, U2(TORSO_P, GEAR_M, M_RADIO), RADIOC, skip=("-z",),
         uvs={"+z": cell_quad(RADIO, 0.0, 0.0, 1.0, 1.0), "top": cell_quad(RADIO, 0.0, 0.0, 1.0, 0.2),
              "+x": cell_quad(RADIO, 0.0, 0.2, 0.25, 1.0), "-x": cell_quad(RADIO, 0.0, 0.2, 0.25, 1.0),
              "bottom": cell_quad(RADIO, 0.0, 0.9, 1.0, 1.0)})
    # The aerial: a whip, three thin sides.
    a, b = V(0.1, 1.42, 0.24), V(0.1, 2.36, 0.26)
    for k in range(3):
        t0 = k / 3 * math.tau
        t1 = (k + 1) / 3 * math.tau
        o0 = V(math.cos(t0), 0, math.sin(t0))
        o1 = V(math.cos(t1), 0, math.sin(t1))
        m.face([a + o0 * 0.009, a + o1 * 0.009, b + o1 * 0.004, b + o0 * 0.004], [FLAT_UV] * 4, U2(TORSO_P, PLAIN, M_RADIO), STRAP)


def legs_near(m):
    for s in (-1.0, 1.0):
        part = LLEG if s < 0 else RLEG
        x = s * 0.105
        # (2026-11-09: six sides, smooth: a calf, a knee, a thigh.)
        n = 6
        rs = [ring(0.13, 0.06, 0.068, n, 0.5, cx=x, cz=0.004),
              ring(0.32, 0.07, 0.08, n, 0.5, cx=x, cz=0.012),
              ring(0.5, 0.066, 0.076, n, 0.5, cx=x, cz=-0.006),
              ring(0.72, 0.082, 0.094, n, 0.5, cx=x),
              ring(0.94, 0.09, 0.1, n, 0.5, cx=x)]
        loft(m, rs, [0.86, 0.64, 0.45, 0.22, 0.0], LEGS, U2(part, CLOTH), TROUSERS, n, 0.5, mirror=s < 0)
        # The boot: ankle to sole, the toe forward; its sole not drawn.
        c = [V(x - 0.052, 0.0, -0.15), V(x + 0.052, 0.0, -0.15), V(x - 0.05, 0.075, -0.155), V(x + 0.05, 0.075, -0.155),
             V(x - 0.054, 0.0, 0.07), V(x + 0.054, 0.0, 0.07), V(x - 0.056, 0.16, 0.062), V(x + 0.056, 0.16, 0.062)]
        # (its top front is the ankle's front: the front face slopes from the toe up the instep)
        c[2] = V(x - 0.054, 0.16, -0.055)
        c[3] = V(x + 0.054, 0.16, -0.055)
        hexa(m, c, U2(part, PLAIN), BOOT, skip=("bottom",))


def arms_near(m):
    for s in (-1.0, 1.0):
        part = LARM if s < 0 else RARM
        x = s * 0.27
        # (2026-11-09: six sides, smooth: the forearm, the elbow, the upper arm, a rounded shoulder.)
        n = 6
        xs = lambda k: x - s * 0.018 * k
        rs = [ring(0.935, 0.043, 0.048, n, 0.5, cx=xs(0.0)),
              ring(1.05, 0.052, 0.058, n, 0.5, cx=xs(0.15)),
              ring(1.17, 0.05, 0.056, n, 0.5, cx=xs(0.35)),
              ring(1.33, 0.062, 0.068, n, 0.5, cx=xs(0.7)),
              ring(1.462, 0.068, 0.074, n, 0.5, cx=xs(1.0))]
        loft(m, rs, [1.0, 0.76, 0.54, 0.25, 0.0], SLEEVE, U2(part, CLOTH), UNIFORM, n, 0.5, mirror=s < 0,
             apex=V(xs(1.0), 1.5, 0.0))
        # A hand, closed (the middle at 0.885: the shader's ARM).
        rh = [ring(0.835, 0.03, 0.04, n, 0.5, cx=x, cz=-0.004), ring(0.88, 0.04, 0.05, n, 0.5, cx=x, cz=-0.004), ring(0.94, 0.04, 0.047, n, 0.5, cx=x)]
        loft(m, rh, [1.0, 0.5, 0.0], FACE, U2(part, SKIN_M), SKIN, n, 0.5, point_uv=FLAT_UV)


def rifle_near(m, lod=1):
    """The Type 89, hanging muzzle-down at x 0.14 (its sights towards -z, the magazine and grip towards +z)."""
    u2 = U2(RIFLE_P, PLAIN, M_ALL, lod)
    x = 0.14
    # stock: the butt at the top (taller: comb to toe), tapering into the receiver
    c = [V(x - 0.017, 1.27, -0.205), V(x + 0.017, 1.27, -0.205), V(x - 0.019, 1.5, -0.215), V(x + 0.019, 1.5, -0.215),
         V(x - 0.017, 1.27, -0.152), V(x + 0.017, 1.27, -0.152), V(x - 0.019, 1.5, -0.112), V(x + 0.019, 1.5, -0.112)]
    hexa(m, c, u2, RIFLE, skip=("bottom",))
    # receiver and handguard (the handguard a touch slimmer), its ends hidden
    c = [V(x - 0.016, 0.78, -0.2), V(x + 0.016, 0.78, -0.2), V(x - 0.02, 1.27, -0.212), V(x + 0.02, 1.27, -0.212),
         V(x - 0.016, 0.78, -0.155), V(x + 0.016, 0.78, -0.155), V(x - 0.02, 1.27, -0.148), V(x + 0.02, 1.27, -0.148)]
    hexa(m, c, u2, RIFLE, skip=("bottom", "top"))
    # barrel and flash hider: two crossed strips
    quad(m, [V(x - 0.009, 0.575, -0.178), V(x + 0.009, 0.575, -0.178), V(x + 0.009, 0.79, -0.178), V(x - 0.009, 0.79, -0.178)], u2, RIFLE)
    quad(m, [V(x, 0.575, -0.187), V(x, 0.575, -0.169), V(x, 0.79, -0.169), V(x, 0.79, -0.187)], u2, RIFLE)
    # magazine: curved forward (towards the muzzle) as it drops below the receiver; the end not drawn
    c = [V(x - 0.012, 1.02, -0.152), V(x + 0.012, 1.02, -0.152), V(x - 0.012, 1.11, -0.152), V(x + 0.012, 1.11, -0.152),
         V(x - 0.012, 0.975, -0.035), V(x + 0.012, 0.975, -0.035), V(x - 0.012, 1.05, -0.03), V(x + 0.012, 1.05, -0.03)]
    hexa(m, c, u2, (0.11, 0.11, 0.1), skip=("+z", "-z"))
    # pistol grip (a flat blade: the hand closes round it)
    quad(m, [V(x, 1.15, -0.15), V(x, 1.2, -0.15), V(x, 1.225, -0.075), V(x, 1.175, -0.075)], u2, RIFLE)


def near():
    m = L.Model("inf_near")
    head_near(m)
    helmet_near(m)
    cap_near(m)
    crew_near(m)
    torso_near(m)
    pouches_near(m)
    pack_near(m)
    radio_near(m)
    legs_near(m)
    arms_near(m)
    rifle_near(m)
    flash(m, 1)
    return m


# --- the mid figure (~60 triangles, 80-250 m: the same shapes, fewer sides) ------------------------------------------

def mid():
    m = L.Model("inf_mid")
    lod = 0
    # head: the face, four sides (the face strip), chin to brow
    rs = [ring(1.455, 0.075, 0.075, 3, 0.5, cz=0.01), ring(1.648, 0.11, 0.1, 3, 0.5, cz=0.03)]
    loft(m, rs, [1.0, 0.0], FACE, U2(HEAD_P, SKIN_M, M_ALL, lod), SKIN, 3, 0.5)
    # helmet: the flared brim, a four-sided dome
    rs = [ring(0.0, 0.142, 0.158, 4, 0.5, cz=0.006, ys=[1.6, 1.592, 1.592, 1.6]),
          ring(1.71, 0.125, 0.14, 4, 0.5, cz=0.004)]
    loft(m, rs, [1.0, 0.5], HELMET, U2(HEAD_P, HELM_M, M_HELMET, lod), HELMETC, 4, 0.5, apex=V(0, 1.79, 0.006), apex_v=0.1)
    # cap / crew helmet: four-sided domes
    rs = [ring(1.618, 0.1, 0.11, 4, 0.0, cz=0.004)]
    loft(m, rs, [1.0], CAP, U2(HEAD_P, HELM_M, M_CAP, lod), CAPC, 4, 0.0, apex=V(0, 1.71, 0.0), apex_v=0.0)
    quad(m, [V(-0.08, 1.628, -0.095), V(0.08, 1.628, -0.095), V(0.07, 1.612, -0.17), V(-0.07, 1.612, -0.17)],
         U2(HEAD_P, PLAIN, M_CAP, lod), STRAP)
    rs = [ring(1.57, 0.115, 0.122, 4, 0.0, cz=0.004)]
    loft(m, rs, [1.0], HELMET, U2(HEAD_P, PLAIN, M_CREW, lod), CREW, 4, 0.0, apex=V(0, 1.77, 0.0), point_uv=FLAT_UV)
    # torso: four sides and the shoulders
    rs = [ring(0.86, 0.172, 0.108, 4, 0.5), ring(1.44, 0.205, 0.112, 4, 0.5)]
    loft(m, rs, [1.0, 0.0], TORSO, U2(TORSO_P, CLOTH, M_ALL, lod), UNIFORM, 4, 0.5, smooth=False)
    # pack / radio: the back and both sides
    hexa(m, bx(-0.14, 0.14, 1.04, 1.43, 0.095, 0.23), U2(TORSO_P, GEAR_M, M_PACK, lod), GEARC,
         skip=("-z", "top", "bottom"), uvs={"+z": cell_quad(PACK)})
    hexa(m, bx(-0.14, 0.14, 0.99, 1.43, 0.095, 0.27), U2(TORSO_P, GEAR_M, M_RADIO, lod), RADIOC,
         skip=("-z", "top", "bottom"), uvs={"+z": cell_quad(RADIO)})
    quad(m, [V(0.095, 1.42, 0.25), V(0.105, 1.42, 0.25), V(0.103, 2.36, 0.26), V(0.097, 2.36, 0.26)],
         U2(TORSO_P, PLAIN, M_RADIO, lod), STRAP)
    # legs, boots painted at the strip's foot: three sides each, a flat front
    for s in (-1.0, 1.0):
        x = s * 0.105
        rs = [ring(0.0, 0.07, 0.1, 3, 0.5, cx=x, cz=-0.02), ring(0.94, 0.085, 0.095, 3, 0.5, cx=x)]
        loft(m, rs, [1.0, 0.0], LEGS, U2(LLEG if s < 0 else RLEG, CLOTH, M_ALL, lod), TROUSERS, 3, 0.5, smooth=False,
             mirror=s < 0)
    # arms: three sides, shoulder to the knuckles
    for s in (-1.0, 1.0):
        x = s * 0.27
        rs = [ring(0.84, 0.044, 0.05, 3, 0.5, cx=x), ring(1.455, 0.06, 0.066, 3, 0.5, cx=x)]
        loft(m, rs, [1.0, 0.0], SLEEVE, U2(LARM if s < 0 else RARM, CLOTH, M_ALL, lod), UNIFORM, 3, 0.5, smooth=False,
             mirror=s < 0)
    # rifle: two crossed strips, butt to muzzle
    u2 = U2(RIFLE_P, PLAIN, M_ALL, lod)
    quad(m, [V(0.125, 0.575, -0.17), V(0.155, 0.575, -0.17), V(0.155, 1.5, -0.17), V(0.125, 1.5, -0.17)], u2, RIFLE)
    quad(m, [V(0.14, 0.575, -0.19), V(0.14, 0.575, -0.15), V(0.14, 1.5, -0.13), V(0.14, 1.5, -0.21)], u2, RIFLE)
    flash(m, lod, both=False)
    return m


# --- the far cards (as the old figure's: two crossed cards and the flash) --------------------------------------------

def far():
    m = L.Model("inf_far")
    top = tuple(c * 0.95 for c in UNIFORM)
    foot = (0.18, 0.18, 0.13)
    for q in range(2):
        w = V(0.22, 0, 0) if q == 0 else V(0, 0, 0.16)
        h = V(0, 1.72, 0)
        m.face([-w, w, w + h, -w + h], [FLAT_UV] * 4, U2(TORSO_P, CLOTH, M_ALL, 2), [foot, foot, top, top])
    flash(m, 2, both=False)
    return m


# --- the atlas (a multiplier: 0.5 = the colour as it is) -------------------------------------------------------------

def paint():
    px = [[0.5, 0.5, 0.5, 1.0] for _ in range(TW * TH)]

    def put(x, y, c, k=1.0):
        x %= TW
        if 0 <= y < TH:
            o = px[y * TW + x]
            for i in range(3):
                o[i] = o[i] * (1.0 - k) + c[i] * k

    def mul(x, y, f):
        x %= TW
        if 0 <= y < TH:
            o = px[y * TW + x]
            for i in range(3):
                o[i] = max(0.0, min(1.0, o[i] * (f[i] if isinstance(f, tuple) else f)))

    def rect(x0, y0, x1, y1, c, k=1.0):
        for y in range(int(y0), int(y1)):
            for x in range(int(x0), int(x1)):
                put(x, y, c, k)

    def rmul(x0, y0, x1, y1, f):
        for y in range(int(y0), int(y1)):
            for x in range(int(x0), int(x1)):
                mul(x, y, f)

    def noise(x, y, k=1.0):
        h = math.sin(x * 12.9898 + y * 78.233) * 43758.5453
        return (h - math.floor(h) - 0.5) * k

    def camo_field(u, wy, seed):
        """A smooth field, periodic round u (0..1), wy in metres-ish down the strip."""
        t = math.tau
        return (math.sin(t * (2 * u) + wy * 7.1 + seed) + 0.8 * math.sin(t * (3 * u) - wy * 11.3 + seed * 2.3)
                + 0.6 * math.sin(t * (5 * u) + wy * 17.0 + seed * 0.7) + 0.4 * math.sin(t * (7 * u) - wy * 23.0 + seed * 1.9))

    # Type 2 camouflage over the cloth strips: on the design colour (olive) a light khaki-green ground, mid-green and
    # brown patches and dark green blotches; low enough in contrast to read as one olive soldier at a distance.
    LIGHT = (0.53, 0.535, 0.48)
    BROWN = (0.5, 0.41, 0.33)
    DARK = (0.32, 0.34, 0.29)
    GREEN = (0.46, 0.485, 0.43)
    for y in range(0, OD_SHIFT):
        for x in range(TW):
            u = (x + 0.5) / TW
            wy = y / 26.0
            a = camo_field(u, wy, 1.0)
            b = camo_field(u + 0.37, wy * 1.3, 4.0)
            c = camo_field(u + 0.71, wy * 0.9, 8.5)
            col = LIGHT
            if a > 0.9:
                col = GREEN
            if b > 1.25:
                col = BROWN
            if c > 1.35:
                col = DARK
            put(x, y, col)
    # The plain olive drab copy: just a weave's faint noise.
    for y in range(OD_SHIFT, 2 * OD_SHIFT):
        for x in range(TW):
            put(x, y, (0.5 + noise(x, y, 0.03),) * 3)

    # Details painted over both copies (so they hold whichever the soldier wears).
    def both(fn):
        fn(0)
        fn(OD_SHIFT)

    def torso_detail(o):
        y0, y1 = TORSO[0] + o, TORSO[1] + o
        h = y1 - y0
        cx = TW // 2       # the front's middle (u 0.5)
        web = (0.36, 0.36, 0.29)
        # the belt round the hips (v ~0.83-0.93), its buckle at the front
        rect(0, y0 + int(h * 0.83), TW, y0 + int(h * 0.93), web)
        rect(cx - 2, y0 + int(h * 0.83), cx + 2, y0 + int(h * 0.93), (0.42, 0.42, 0.36))
        # the braces: down the chest either side of the front, a cross strap at the back (u 0 / 1)
        for bxp in (cx - 6, cx + 5):
            rect(bxp, y0, bxp + 2, y0 + int(h * 0.83), web)
        for y in range(y0, y0 + int(h * 0.83)):
            t = (y - y0) / (h * 0.83)
            for s in (-1, 1):
                xx = int(round(s * (12 - 11 * t)))
                rect(xx - 1, y, xx + 1, y + 1, web)
        # the collar, open at the throat (skin in the V: a lighter multiplier), chest pocket flaps
        for k in range(4):
            rect(cx - 4 + k, y0 + k, cx + 4 - k, y0 + k + 1, (0.62, 0.55, 0.47))
        rect(cx - 13, y0 + 6, cx - 8, y0 + 7, (0.33, 0.33, 0.3))
        rect(cx + 8, y0 + 6, cx + 13, y0 + 7, (0.33, 0.33, 0.3))
        # the light on the shoulders, the shade under the belt
        rmul(0, y0, TW, y0 + 2, 1.12)
        rmul(0, y0 + int(h * 0.93), TW, y1, 0.85)

    def legs_detail(o):
        y0, y1 = LEGS[0] + o, LEGS[1] + o
        h = y1 - y0
        # (four faces: u 0.375-0.625 the front, 0.125-0.375 the outer side (mirrored on the left leg), the back
        # round the seam)
        rmul(0, y0, TW, y0 + 2, 0.8)   # under the belt
        # the cargo pocket on the outer thigh
        rect(10, y0 + 6, 21, y0 + 7, (0.36, 0.37, 0.32))
        rmul(10, y0 + 7, 21, y0 + 12, 0.9)
        rect(10, y0 + 12, 21, y0 + 13, (0.38, 0.38, 0.34))
        # the knee's creases
        rmul(24, y0 + 14, 40, y0 + 15, 0.82)
        # trousers bloused into the boot tops, then (for the mid LOD's legs, which run to the sole) the boots
        rmul(0, y0 + int(h * 0.8), TW, y0 + int(h * 0.86), 0.86)
        rect(0, y0 + int(h * 0.86), TW, y1, (0.17, 0.15, 0.16))

    def sleeve_detail(o):
        y0, y1 = SLEEVE[0] + o, SLEEVE[1] + o
        rmul(0, y0, TW, y0 + 1, 1.1)
        rmul(16, y0 + 7, 48, y0 + 8, 0.84)   # the elbow
        rect(0, y1 - 3, TW, y1 - 2, (0.38, 0.38, 0.34))   # the cuff
        # (the mid LOD's sleeves run to the knuckles: the hand at the very foot)
        rect(0, y1 - 1, TW, y1, (1.0, 0.82, 0.92))

    def helmet_detail(o):
        y0, y1 = HELMET[0] + o, HELMET[1] + o
        # the cover's band round the dome, the brim's edge darker, the scrim's loops
        rect(0, y0 + 7, TW, y0 + 9, (0.4, 0.42, 0.34))
        rmul(0, y1 - 2, TW, y1, 0.75)
        for x in range(0, TW, 5):
            mul(x, y0 + 8, 1.2)
        rmul(0, y0, TW, y0 + 2, 1.1)

    def cap_detail(o):
        y0, y1 = CAP[0] + o, CAP[1] + o
        rmul(0, y1 - 1, TW, y1, 0.8)

    for fn in (torso_detail, legs_detail, sleeve_detail, helmet_detail, cap_detail):
        both(fn)

    # FACE (64 wide round the head, u 0.5 the nose's ridge; v the brow (top) to the chin): eyes in the helmet's
    # shade, brows, the nose's shade, the mouth, ears at the sides, the chin strap from the ears under the jaw.
    for strap in (True, False):
        y0, y1 = FACE if strap else FACE2
        h = y1 - y0
        for y in range(y0, y1):
            for x in range(TW):
                v = (y + 0.5 - y0) / h
                put(x, y, (0.5 + noise(x, y, 0.02) - 0.08 * max(0.0, 0.25 - v) * 4,) * 3)   # (the brim's shade)
                # the back and sides of the head: short hair under the helmet's rim (dark)
                u = (x + 0.5) / TW
                fu = abs(u - 0.5)
                if fu > 0.2 and v < 0.38 + 0.25 * max(0.0, (fu - 0.2) / 0.3):
                    put(x, y, (0.16, 0.14, 0.13))
        cx = TW // 2
        for s in (-1, 1):
            ex = cx + s * 4
            rect(min(ex, ex + s * 2), y0 + 6, max(ex, ex + s * 2) + 1, y0 + 8, (0.14, 0.11, 0.1))   # eyes
            rect(min(ex - s, ex + s * 3), y0 + 4, max(ex - s, ex + s * 3) + 1, y0 + 5, (0.22, 0.18, 0.16))   # brows
            ax = cx + s * 16
            rect(ax - 1, y0 + 6, ax + 2, y0 + 12, (0.42, 0.36, 0.34))                              # ears
        rect(cx, y0 + 8, cx + 1, y0 + 12, (0.4, 0.37, 0.36))          # the nose's shade
        rect(cx - 1, y0 + 12, cx + 2, y0 + 13, (0.36, 0.33, 0.32))
        rect(cx - 2, y0 + 15, cx + 3, y0 + 16, (0.32, 0.24, 0.24))    # the mouth
        rmul(0, y1 - 2, TW, y1, 0.8)                                   # under the jaw
        if strap:
            for s in (-1, 1):
                ax = cx + s * 15
                for y in range(y0 + 10, y1):
                    t = (y - y0 - 10) / max(1, (y1 - y0 - 10))
                    xx = int(round(ax - s * 9 * t))
                    rect(xx - 1, y, xx + 1, y + 1, (0.2, 0.19, 0.17))
            rect(cx - 6, y1 - 3, cx + 7, y1 - 1, (0.2, 0.19, 0.17))
    # GEAR (pouch fronts): the flap, its edge, a press stud
    x0, y0, x1, y1 = GEAR
    for y in range(y0, y1):
        for x in range(x0, x1):
            put(x, y, (0.5 + noise(x, y, 0.04),) * 3)
    rect(x0, y0, x1, y0 + 8, (0.56, 0.56, 0.52))
    rect(x0, y0 + 8, x1, y0 + 9, (0.3, 0.3, 0.28))
    rect(x0 + 7, y0 + 5, x0 + 9, y0 + 7, (0.25, 0.25, 0.25))
    rmul(x0, y1 - 2, x1, y1, 0.8)
    # PACK (its back face): the lid, two straps down it, a side pocket's line
    x0, y0, x1, y1 = PACK
    for y in range(y0, y1):
        for x in range(x0, x1):
            put(x, y, (0.5 + noise(x, y, 0.05),) * 3)
    rect(x0, y0, x1, y0 + 9, (0.58, 0.58, 0.54))
    rect(x0, y0 + 9, x1, y0 + 10, (0.3, 0.3, 0.27))
    for sx in (x0 + 5, x1 - 7):
        rect(sx, y0 + 2, sx + 2, y1 - 2, (0.34, 0.34, 0.3))
        rect(sx, y0 + 9, sx + 2, y0 + 11, (0.6, 0.6, 0.5))
    rmul(x0, y1 - 3, x1, y1, 0.8)
    # RADIO (the set's back): panel, two knobs, the handset's cord, its frame
    x0, y0, x1, y1 = RADIO
    rect(x0, y0, x1, y1, (0.5, 0.5, 0.5))
    rect(x0 + 2, y0 + 2, x1 - 2, y0 + 10, (0.4, 0.42, 0.4))
    rect(x0 + 4, y0 + 4, x0 + 6, y0 + 6, (0.2, 0.2, 0.2))
    rect(x0 + 9, y0 + 4, x0 + 11, y0 + 6, (0.2, 0.2, 0.2))
    rect(x0 + 3, y0 + 13, x1 - 3, y0 + 14, (0.3, 0.3, 0.3))
    for y in range(y0 + 14, y1 - 2):
        put(x0 + 12 + int(2 * math.sin(y)), y, (0.25, 0.25, 0.25))
    # FLAT stays 0.5
    rect(*FLAT, (0.5, 0.5, 0.5))
    return [tuple(p) for p in px]


def main():
    L.reset_scene()
    objs = []
    for name, fn in (("near", near), ("mid", mid), ("far", far)):
        mdl = fn()
        ob = mdl.build(sharp_deg=80)
        objs.append(ob)
        rifleman = sum(len(f[0]) - 2 for f in mdl.faces if int(f[2][0][1]) % 16 & 1)
        print("INFANTRY_V2 %s: %d tris all kits, %d as a rifleman draws" % (name, mdl.tris(), rifleman))
    L.save_png(TEX, paint(), TW, TH)
    os.makedirs(os.path.dirname(BLEND), exist_ok=True)
    gd = os.path.join(os.path.dirname(BLEND), ".gdignore")
    if not os.path.exists(gd):
        open(gd, "w").close()
    bpy.ops.wm.save_as_mainfile(filepath=BLEND)
    L.export(objs, GLB)
    print("INFANTRY_V2 wrote", GLB, TEX)


if __name__ == "__main__":  # (tools/blender/vehicle_crew_v2.py imports the parts)
    main()
