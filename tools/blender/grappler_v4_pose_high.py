"""The Grappler v4 source (full triangles, models-inbox/grappler/mawfiend/grappler_new_claws.blend) posed with its claws
held high, for a new Meshy pass (the Developer 2026-11-14: "pose the new model full triangle version, with front side and
rear, make sure the claws are held high"). Each claw object turns about its cable's end (pitched tip-up) after the arm
lifts about the shoulder; the black cables in the body bend along with it (dark vertices near the shoulder-wrist line,
turned by their fraction along it). Saves grappler_posed_high.blend beside the source, renders front / side / rear /
three-quarter into docs/art/beta/v4/meshy_ref/.

  blender -b --python tools/blender/grappler_v4_pose_high.py -- [raise_deg] [pitch_deg]
"""
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import vatlib  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
MD = os.path.join(ROOT, "models-inbox", "grappler", "mawfiend")
SRC = os.path.join(MD, "grappler_new_claws.blend")
TEX = os.path.join(MD, "grappler_v4_src_tex.png")
OUT = os.path.join(ROOT, "docs", "art", "beta", "v4", "meshy_ref")
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
RAISE = math.radians(float(argv[0]) if len(argv) > 0 else 0.0)
PITCH = math.radians(float(argv[1]) if len(argv) > 1 else 75.0)
ROLL = math.radians(float(argv[2]) if len(argv) > 2 else 45.0)  # (the Developer: "the claws up and away from the body, so meshy doesnt merge": tips tilted out)
# (Blender frame: x right, -y front, z up; measured by tools/blender/v4_probe.py)
SHOULDER = {1: Vector((0.78, -4.39, 7.09)), -1: Vector((-0.57, -3.76, 6.41))}
WRIST = {1: Vector((5.11, -2.84, 6.91)), -1: Vector((-5.14, -4.84, 7.17))}
CABLE_R = 1.3
OFFSET = (2.0, -0.5, 1.5)  # (each claw shifted out (x, by side), forward, up: clear of the legs and chest; its cable's outer part stretched after it)


def rot_about(p, m3):
    return Matrix.Translation(p) @ m3.to_4x4() @ Matrix.Translation(-p)


def arm_rot(s, k=1.0):
    return rot_about(SHOULDER[s], Matrix.Rotation(-RAISE * s * k, 3, "Y"))


def claw_mat(s):
    A = arm_rot(s)
    W2 = A @ WRIST[s]
    return rot_about(W2, Matrix.Rotation(ROLL * s, 3, "Y")) @ rot_about(W2, Matrix.Rotation(-PITCH, 3, "X")) @ A


def body_dark(ob):
    """Each body vertex's darkness from its texture (the atlas's left half is the body's)."""
    img = bpy.data.images.load(TEX, check_existing=True)
    W, H = img.size
    px = np.empty(W * H * 4, np.float32)
    img.pixels.foreach_get(px)
    im = px.reshape(H, W, 4)[::-1, :, :3]  # (Blender's rows bottom-up: flipped to top-down)
    me = ob.data
    nl = len(me.loops)
    uv = np.empty(nl * 2, np.float32)
    me.uv_layers.active.data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2)
    lv = np.empty(nl, np.int32)
    me.loops.foreach_get("vertex_index", lv)
    x = np.clip(((uv[:, 0] % 1.0) * 0.5 * W).astype(int), 0, W - 1)
    y = np.clip(((1.0 - uv[:, 1] % 1.0) * H).astype(int), 0, H - 1)
    c = im[y, x]
    lum = 0.3 * c[:, 0] + 0.59 * c[:, 1] + 0.11 * c[:, 2]
    n = len(me.vertices)
    acc = np.bincount(lv, lum, n) / np.maximum(np.bincount(lv, None, n), 1)
    return acc < 0.3


def main():
    bpy.ops.wm.open_mainfile(filepath=SRC)
    body = bpy.data.objects["body_new"]
    for s, nm in ((1, "claw_R"), (-1, "claw_L")):
        o = bpy.data.objects[nm]
        off = Matrix.Translation(Vector((OFFSET[0] * s, OFFSET[1], OFFSET[2])))
        M = o.matrix_world.inverted() @ off @ claw_mat(s) @ o.matrix_world
        o.data.transform(M)
        o.data.update()
    me = body.data
    n = len(me.vertices)
    co = np.empty(n * 3, np.float32)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    Mw = np.array(body.matrix_world)
    wco = co @ Mw[:3, :3].T + Mw[:3, 3]
    dark = body_dark(body)
    moved = 0
    for s in ((1, -1) if RAISE > 1e-4 else ()):  # (no lift: the cables stay as modelled, the claws pivot at their ends)
        S = np.array(SHOULDER[s])
        D = np.array(WRIST[s]) - S
        t = ((wco - S) @ D) / D.dot(D)
        tc = np.clip(t, 0, 1)
        d = np.linalg.norm(wco - (S + tc[:, None] * D), axis=1)
        sel = dark & (d < CABLE_R) & (t > 0.05) & (wco[:, 2] < 8.6) & (np.sign(wco[:, 0]) == s)
        idx = np.nonzero(sel)[0]
        for i in idx:
            k = min(1.0, float(t[i]))
            k = k * k * (3 - 2 * k)
            v = arm_rot(s, k) @ Vector(wco[i])
            wco[i] = v
        moved += len(idx)
    print("CABLE verts bent", moved)
    for s in (1, -1):
        S = np.array(SHOULDER[s])
        D = np.array(WRIST[s]) - S
        t = ((wco - S) @ D) / D.dot(D)
        tc = np.clip(t, 0, 1)
        d = np.linalg.norm(wco - (S + tc[:, None] * D), axis=1)
        sel = (d < 0.9) & (t > 0.3) & (wco[:, 0] * s > 2.3)
        k = np.clip((t - 0.3) / 0.7, 0, 1)
        k = k * k * (3 - 2 * k)
        wco[sel] += np.array((OFFSET[0] * s, OFFSET[1], OFFSET[2]), np.float32) * k[sel, None]
        print("CABLE stretched", s, int(sel.sum()))
    inv = np.linalg.inv(Mw)
    co = wco @ inv[:3, :3].T + inv[:3, 3]
    me.vertices.foreach_set("co", co.ravel())
    me.update()
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(MD, "grappler_posed_high.blend"))
    os.makedirs(OUT, exist_ok=True)
    cam = vatlib.setup_render((1600, 1600), bg=(0.9, 0.9, 0.9))
    # (the Developer: "a left and right pose, properly side on, and the rear properly rear on": the body is yawed ~24 deg
    # off the head (its hips' line, back to front), so the side and rear cameras sit square to the body, orthographic)
    fwd = Vector((2.08, -4.7, 0.0)).normalized()
    right = Vector((fwd.y, -fwd.x, 0.0))  # (the creature's own right)
    lo = Vector((1e9, 1e9, 1e9))
    hi = -lo
    for o in bpy.data.objects:
        if o.type == "MESH":
            for b in o.bound_box:
                w = o.matrix_world @ Vector(b)
                lo = Vector(map(min, lo, w))
                hi = Vector(map(max, hi, w))
    c = (lo + hi) / 2.0  # (the posed model's middle, so every view is centred)
    views = {"front": (c + fwd * 60), "right": (c + right * 60), "left": (c - right * 60), "rear": (c - fwd * 60)}
    for nm, e in views.items():
        vatlib.look_at(cam, Vector((e.x, e.y, c.z)), c, 50, ortho=36.0)
        vatlib.render_still(os.path.join(OUT, "posed_high_%s.png" % nm))
    vatlib.look_at(cam, Vector((-32, -32, 13)), Vector((0, -1.0, 8.0)), 40)
    vatlib.render_still(os.path.join(OUT, "posed_high_three_quarter.png"))
    print("DONE")


main()
