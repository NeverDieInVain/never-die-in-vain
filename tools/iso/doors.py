# THE DOORS, redone (the Developer 2026-10-30: "redo the door assets they dont blend well currently"): GPT's heavy
# sliding double door (docs/gpt/images/base-door-overlay-*.png, on magenta) keyed out, scaled to 2.35 m on the kit's
# 128 x 179 (2 x 2.8 m) door texture and laid over each wall it stands in, so the wall either side of the frame is that
# wall's own: the kit's warm and cool walls (the door_2 pieces' and the leaves' textures) and every wall skin
# (assets/iso/skin/door_<skin>.png, IsoRoom._skin). The leaves' box on it is IsoRoom.LEAF_PX.
import glob, os
from PIL import Image
import numpy as np

SRC = sorted(glob.glob("docs/gpt/images/base-door-overlay-*.png"))[-1]
W, H = 128, 179
DOOR_H = 150  # px: 2.35 m at 64 a metre


def overlay():
    a = np.array(Image.open(SRC).convert("RGB")).astype(int)
    mag = (abs(a[:, :, 0] - 255) < 60) & (a[:, :, 1] < 90) & (abs(a[:, :, 2] - 255) < 60)
    ys, xs = np.where(~mag)
    x0, x1, y0, y1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
    a[mag] = (24, 30, 36)  # (the keyed-out magenta as the frame's dark outline, so no pink fringe in the averaging)
    rgba = np.dstack([a, np.where(mag, 0, 255)]).astype(np.uint8)[y0:y1, x0:x1]
    s = DOOR_H / (y1 - y0)
    w = round((x1 - x0) * s)
    img = Image.fromarray(rgba, "RGBA").resize((w, DOOR_H), Image.BOX)
    px = np.array(img).astype(float)
    px[:, :, 3] = np.where(px[:, :, 3] > 140, 255, 0)
    out = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    out.paste(Image.fromarray(px.clip(0, 255).astype(np.uint8), "RGBA"), ((W - w) // 2, H - DOOR_H))
    print("door %d x %d px at x %d, y %d" % (w, DOOR_H, (W - w) // 2, H - DOOR_H))
    return out


def wall2m(path):
    w = Image.open(path).convert("RGB").resize((W if Image.open(path).width >= W else 64, H), Image.NEAREST)
    if w.width == 64:
        t = Image.new("RGB", (W, H))
        t.paste(w, (0, 0))
        t.paste(w, (64, 0))
        w = t
    return w


door = overlay()
for out, wall in [("assets/iso/kit/door_2_cool_door_cool.png", "assets/iso/tex/wall_cool.png"),
                  ("assets/iso/tex/door_cool.png", "assets/iso/tex/wall_cool.png"),
                  ("assets/iso/kit/door_2_door.png", "assets/iso/tex/wall.png"),
                  ("assets/iso/tex/door.png", "assets/iso/tex/wall.png")]:
    bg = wall2m(wall).convert("RGBA")
    bg.alpha_composite(door)
    bg.convert("RGB").save(out)
for sk in glob.glob("assets/iso/skin/wall_*.png"):
    bg = Image.open(sk).convert("RGBA").resize((W, H), Image.NEAREST)
    bg.alpha_composite(door)
    bg.convert("RGB").save(sk.replace("wall_", "door_"))
print("doors written")
