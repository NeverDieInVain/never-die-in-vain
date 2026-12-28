"""Talk frames for the fixed NPC portraits (assets/portraits/<id>.png, 256 px, e.g. "hq" = Col. Kuze).

The base portrait stays the authority: the mouth-open render (GPT, given the ORIGINAL 1024 master as its only
reference: docs/art/kuze_portrait_talk_job.json) always drifts a little (scale, shift), so it is registered onto
the master (a similarity fit on the face, mouth ignored) and only the mouth area is taken from it, feathered,
with anything in the master that covers the mouth (Kuze's boom mic) kept. The 256 px output is the master
patch resized like the base (LANCZOS; BOX for a pixel-art master), with the base's own pixels everywhere
outside the mouth patch, so the two frames line up pixel for pixel:

  assets/portraits/<id>_talk.png   (the briefing's VOICE LINK panel, the radio and the VN chat swap it in)
  docs/art/portraits/<master>_talk.png   (the 1024 patched master, for reference)

  python tools/portraits/briefer_talk.py hq|kurenai|s1 [talk render png]
Prompts: docs/art/<kuze|kurenai|s1>_portrait_talk_prompt.txt (node tools/gpt-room/art.mjs portrait-<x>-talk
1024x1024 <prompt> <the ORIGINAL master>, the master as the only reference).
Needs Pillow, numpy and scipy.
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage, optimize

# per portrait, in master (1024) pixels: the face window used for the fit (x0, y0, x1, y1), the mouth patch
# ellipse (cx, cy, rx, ry), and boxes whose dark pixels are kept from the master (props over the mouth).
CONF = {
    "hq": {"render": "portrait-kuze-talk", "face": (230, 150, 600, 640), "mouth": (424, 528, 58, 40),
           "keep": [(466, 488, 560, 556)]},
    # Captain Kurenai: a pixel-art master (4 px blocks); the base was cut from it by sampling, so BOX down
    "kurenai": {"render": "portrait-kurenai-talk", "master": "docs/art/portraits/kurenai.png", "down": "box",
                "face": (200, 60, 700, 600), "mouth": (434, 510, 46, 32)},
    # Lt. Tachibana (S1), Hotaru-01
    # the fleet's CP officer (CF, OPERATION: BEACHHEAD), redrawn 2026-11-05 as her own woman (handset in hand, no headset)
    "cp_fleet": {"render": "portrait-cp-fleet-talk-v4", "face": (250, 150, 760, 640), "mouth": (452, 518, 52, 32)},  # (the 2026-11-21 recast: the ponytail and glasses)
    "s1": {"render": "portrait-s1-talk", "face": (300, 180, 720, 640), "mouth": (502, 522, 46, 30)},
}
INBOX = "docs/gpt/images"


def latest(prefix: str) -> str:
    best = None
    for f in sorted(os.listdir(INBOX)):
        if f.rsplit("-", 1)[0] == prefix and f.endswith(".png"):
            best = os.path.join(INBOX, f)
    if best is None:
        sys.exit("no render %s-*.png in %s" % (prefix, INBOX))
    return best


def grey(im: Image.Image) -> np.ndarray:
    return np.asarray(im.convert("L"), dtype=np.float32) / 255.0


def warp(arr: np.ndarray, p) -> np.ndarray:
    """Samples the talk image at q = s * R(a) * (x - c) + c + t for every master pixel x (arr: H x W)."""
    s, a, tx, ty = p
    h, w = arr.shape
    c = np.array([h / 2.0, w / 2.0])
    ca, sa = np.cos(a), np.sin(a)
    m = s * np.array([[ca, -sa], [sa, ca]])  # (row, col)
    off = c + np.array([ty, tx]) - m @ c
    return ndimage.affine_transform(arr, m, offset=off, order=1, mode="nearest")


def fit(master: Image.Image, talk: Image.Image, conf: dict, n: int = 256) -> tuple:
    k = master.size[0] / n
    mg = grey(master.resize((n, n), Image.LANCZOS))
    tg = grey(talk.resize((n, n), Image.LANCZOS))
    # edges carry the alignment (flat cel fills don't)
    mg = ndimage.gaussian_gradient_magnitude(mg, 1.0)
    tg = ndimage.gaussian_gradient_magnitude(tg, 1.0)
    wgt = np.zeros_like(mg)
    x0, y0, x1, y1 = [int(v / k) for v in conf["face"]]
    wgt[y0:y1, x0:x1] = 1.0
    cx, cy, rx, ry = [v / k for v in conf["mouth"]]
    yy, xx = np.mgrid[0:n, 0:n]
    wgt[((xx - cx) / (rx * 1.6)) ** 2 + ((yy - cy) / (ry * 1.8)) ** 2 < 1.0] = 0.0

    def err(p):
        return float((wgt * (warp(tg, p) - mg) ** 2).sum())

    best = None
    for s in np.linspace(0.86, 1.14, 15):
        for tx in range(-24, 25, 4):
            for ty in range(-24, 25, 4):
                e = err((s, 0.0, tx, ty))
                if best is None or e < best[0]:
                    best = (e, (s, 0.0, tx, ty))
    r = optimize.minimize(err, np.array(best[1]), method="Nelder-Mead",
                          options={"xatol": 1e-4, "fatol": 1e-7, "maxiter": 2000,
                                   "initial_simplex": None})
    s, a, tx, ty = r.x
    print("fit: scale %.4f rot %.2f deg shift %.1f,%.1f px@1024  err %.4f -> %.4f" % (s, np.degrees(a), tx * k, ty * k, best[0], r.fun))
    return (s, a, tx * k, ty * k)


def main() -> None:
    pid = sys.argv[1] if len(sys.argv) > 1 else "hq"
    conf = CONF[pid]
    master = Image.open(conf.get("master", "docs/art/portraits/portrait_%s.png" % pid)).convert("RGB")
    talk = Image.open(sys.argv[2] if len(sys.argv) > 2 else latest(conf["render"])).convert("RGB").resize(master.size, Image.LANCZOS)
    p = fit(master, talk, conf)
    t = np.asarray(talk, dtype=np.float32)
    reg = np.stack([warp(t[:, :, i], p) for i in range(3)], axis=2)
    reg_im = Image.fromarray(np.clip(reg, 0, 255).astype(np.uint8))
    size = master.size[0]
    cx, cy, rx, ry = conf["mouth"]
    m = Image.new("L", master.size, 0)
    ImageDraw.Draw(m).ellipse((cx - rx, cy - ry, cx + rx, cy + ry), fill=255)
    m = m.filter(ImageFilter.GaussianBlur(size * 0.008))
    ma = np.asarray(m, dtype=np.float32) / 255.0
    mg = grey(master)
    for (x0, y0, x1, y1) in conf.get("keep", []):  # the master's dark props (the mic) stay on top
        prop = np.zeros_like(mg, dtype=bool)
        prop[y0:y1, x0:x1] = mg[y0:y1, x0:x1] < 0.38
        prop = ndimage.binary_dilation(prop, iterations=3)
        ma = np.where(prop, 0.0, ma)
    ma = ndimage.gaussian_filter(ma, 1.0)
    out = np.asarray(master, dtype=np.float32) * (1 - ma[..., None]) + reg * ma[..., None]
    out_im = Image.fromarray(np.clip(out + 0.5, 0, 255).astype(np.uint8))
    out_im.save(conf.get("master", "docs/art/portraits/portrait_%s.png" % pid).replace(".png", "_talk.png"))
    # Down to the game size the way the base was made (LANCZOS; Kurenai's pixel-art master: BOX, which keeps
    # her 4 px blocks), and outside the mouth patch the base's own pixels, so only the mouth ever changes.
    base = Image.open("assets/portraits/%s.png" % pid).convert("RGB")
    flt = Image.BOX if conf.get("down") == "box" else Image.LANCZOS
    small = np.asarray(out_im.resize(base.size, flt), dtype=np.float32)
    ms = np.asarray(Image.fromarray((ma * 255).astype(np.uint8)).resize(base.size, Image.BOX), dtype=np.float32) / 255.0
    ms = np.where(ms < 0.02, 0.0, ms)[..., None]
    talk_small = np.asarray(base, dtype=np.float32) * (1 - ms) + small * ms
    Image.fromarray(np.clip(talk_small + 0.5, 0, 255).astype(np.uint8)).save("assets/portraits/%s_talk.png" % pid)
    if os.environ.get("DEBUG_DIR"):
        reg_im.save(os.path.join(os.environ["DEBUG_DIR"], "%s_registered.png" % pid))
        Image.fromarray((ma * 255).astype(np.uint8)).save(os.path.join(os.environ["DEBUG_DIR"], "%s_patchmask.png" % pid))
    print("done", pid, "->", "assets/portraits/%s_talk.png" % pid)


if __name__ == "__main__":
    main()
