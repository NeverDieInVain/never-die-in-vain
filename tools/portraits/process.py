"""Cuts the keyed GPT portrait masters (tools/portraits/make_jobs.py) into game layers.

For each portrait id (f0..f4, m0..m4 = body + Chibi hair style; frog, apu, ... = meme heads):
  assets/portraits/pilot/<id>.png        RGBA colour, background keyed out (magenta), despilled
  assets/portraits/pilot/<id>_mask.png   RGB recolour masks: R = hair key (green), G = iris key (cyan), B = skin
  assets/portraits/pilot/<id>_talk.png   + _talk_mask.png: the same with the mouth open (only the mouth area is
                                          taken from the talking render, so the two frames line up exactly)
Every portrait is aligned to one frame: the eyes (cyan irises) at the same place and the same distance apart.
The recolour itself happens in shaders/portrait_recolour.gdshader. Needs Pillow only.

  python tools/portraits/process.py [ids...]
"""
import colorsys
import json
import os
import sys
from collections import deque

from PIL import Image, ImageDraw, ImageFilter

INBOX = "docs/gpt/images"  # the room keeps every GPT render (art-inbox/ gets copies)
OUT = "assets/portraits/pilot"
SIZE = 384            # output square
IOD = 1.0 / 5.2       # eye distance as a fraction of the crop side
EYE_Y = 0.47          # eye line, fraction of the crop side from the top
MAGENTA = (255, 0, 255)
EYE_SEARCH = 0.5      # the irises are looked for in the top half (was 0.7: the set 4 suit's blue neck-ring lights, 2026-11-02)

# per portrait: "hair": whether the green key is used; "eyes": cyan key; "skin": skin recolour; "hue"/"smin": the green key's hue range / min saturation; "mouth": talk patch
# (cx, cy, rx, ry) in crop fractions; "crop": (cx, top, side) in source pixels for portraits without cyan eyes.
CONF = {
    # frog = Froge "Ace" Ribbit (2026-10-20, Pepe benched): Strike from docs/art/frog_squad_ref.webp on the old
    # frog bust; two moods (frog = disinterested, frog_smug), zoomed in on the face
    "frog": {"hair": False, "eyes": False, "skin": False, "crop": (545, 75, 720), "register": True,
             "mouth": (0.5, 0.31, 0.3, 0.06)},
    "frog_smug": {"hair": False, "eyes": False, "skin": False, "crop": (540, 35, 720), "register": True,
                  "mouth": (0.5, 0.34, 0.3, 0.06)},
    "apu": {"hair": False, "eyes": False, "skin": False, "crop": (512, 0, 1024), "register": True,
            "mouth": (0.575, 0.57, 0.235, 0.085)},  # 2026-10-07: redrawn from docs/art/apu_ref.png (no beanie)
    "peepo": {"hair": True, "eyes": False, "skin": False, "hue": (102.0, 145.0), "smin": 0.62},
    "wojak": {"hair": False, "eyes": False},
    "doomer": {"hair": True, "eyes": False},
    # doge = Rex "Woof" Barker (2026-10-20, Frog Squad's shiba wingmate; not the Doge meme): two moods (doge =
    # the eager grin, doge_smug); talk renders drifted a little: registered, only the mouth taken
    "doge": {"hair": False, "eyes": False, "skin": False, "crop": (518, 10, 880), "register": True,
             "mouth": (0.4625, 0.525, 0.15, 0.1)},
    "doge_smug": {"hair": False, "eyes": False, "skin": False, "crop": (521, 10, 880), "register": True,
                  "mouth": (0.473, 0.511, 0.15, 0.075)},
    "chad": {"hair": True, "eyes": False},
    # FIREFLIES' premade Hotaru-4, 2nd Lt. Yuma Kirishima (docs/art/kirishima_portrait_job.json): a human
    # master like f0..m4 (hair / iris keys), his own colours from the story's persona look.
    "kirishima": {},
    # g33's shaved sides came out olive (a green-tinted grey the hair key doesn't catch): neutral grey
    "g33": {"neutral_olive": 0.5},
}


def latest(prefix: str) -> str | None:
    best = None
    for f in sorted(os.listdir(INBOX)):
        stem = f.rsplit("-", 1)[0]
        if stem == prefix and f.endswith(".png"):
            best = os.path.join(INBOX, f)
    return best


def hsv(p):
    return colorsys.rgb_to_hsv(p[0] / 255.0, p[1] / 255.0, p[2] / 255.0)


def is_bg(p) -> bool:
    r, g, b = p[:3]
    return r > 170 and b > 170 and g < 120 and abs(r - b) < 70


def key_background(im: Image.Image) -> Image.Image:
    """Flood-fills the magenta from the borders -> RGBA with soft, despilled edges."""
    w, h = im.size
    px = im.load()
    bg = bytearray(w * h)
    q = deque()
    for x in range(w):
        q.append((x, 0)); q.append((x, h - 1))
    for y in range(h):
        q.append((0, y)); q.append((w - 1, y))
    while q:
        x, y = q.popleft()
        i = y * w + x
        if bg[i] or not is_bg(px[x, y]):
            continue
        bg[i] = 1
        if x > 0: q.append((x - 1, y))
        if x < w - 1: q.append((x + 1, y))
        if y > 0: q.append((x, y - 1))
        if y < h - 1: q.append((x, y + 1))
    out = Image.new("RGBA", (w, h))
    op = out.load()
    for y in range(h):
        for x in range(w):
            i = y * w + x
            r, g, b = px[x, y]
            if bg[i] or (r > 200 and b > 200 and g < 90):  # also magenta pockets the fill can't reach
                bg[i] = 1
                op[x, y] = (0, 0, 0, 0)
                continue
            edge = (x > 0 and bg[i - 1]) or (x < w - 1 and bg[i + 1]) or (y > 0 and bg[i - w]) or (y < h - 1 and bg[i + w]) \
                or (x > 1 and bg[i - 2]) or (x < w - 2 and bg[i + 2]) or (y > 1 and bg[i - 2 * w]) or (y < h - 2 and bg[i + 2 * w])
            if edge:
                # C = a*F + (1-a)*M: the magenta share shows as red+blue above green
                m = max(0.0, min(1.0, (min(r, b) - g) / 200.0))
                a = 1.0 - m
                if a < 0.08:
                    op[x, y] = (0, 0, 0, 0)
                    continue
                r = int(max(0, min(255, (r - (1 - a) * 255) / a)))
                g = int(max(0, min(255, g / a)))
                b = int(max(0, min(255, (b - (1 - a) * 255) / a)))
                op[x, y] = (r, g, b, int(a * 255))
            else:
                op[x, y] = (r, g, b, 255)
    return out


def hair_w(p, hue=(85.0, 150.0), smin=0.45, any_green=False) -> float:
    if any_green:  # human portraits: nothing but the hair is green, so take every green-dominant pixel
        r, g, b = p[:3]
        return max(0.0, min(1.0, (g - max(r, b) - 8) / 30.0))
    h, s, v = hsv(p)
    hd = h * 360.0
    if hue[0] <= hd <= hue[1] and s > smin and v > 0.08:
        return min(1.0, (s - smin) / 0.06) * min(1.0, v / 0.2)
    return 0.0


def eye_w(p) -> float:
    h, s, v = hsv(p)
    hd = h * 360.0
    if 172.0 <= hd <= 206.0 and s > 0.5 and v > 0.4:
        return min(1.0, (s - 0.5) / 0.15)
    return 0.0


def skin_w(p) -> float:
    h, s, v = hsv(p)
    hd = h * 360.0
    if hd > 300:
        hd -= 360.0
    if -12.0 <= hd <= 36.0 and 0.17 <= s <= 0.72 and v > 0.42:
        return min(1.0, (v - 0.42) / 0.12) * min(1.0, (0.72 - s) / 0.1) * min(1.0, (s - 0.17) / 0.06)
    return 0.0


def masks(im: Image.Image, conf: dict) -> Image.Image:
    w, h = im.size
    px = im.load()
    out = Image.new("RGB", (w, h))
    op = out.load()
    for y in range(h):
        for x in range(w):
            p = px[x, y]
            if p[3] == 0:
                continue
            hw = hair_w(p, conf.get("hue", (85.0, 150.0)), conf.get("smin", 0.45), "hue" not in conf) if conf.get("hair", True) else 0.0
            ew = eye_w(p) if conf.get("eyes", True) and y < h * 0.55 else 0.0  # (below the eye line: the hardsuit's blue lights, 2026-11-11)
            sw = 0.0 if hw > 0 or ew > 0 or not conf.get("skin", True) or y > h * 0.8 else skin_w(p)
            op[x, y] = (int(hw * 255), int(ew * 255), int(sw * 255))
    return out


def trim_mask(im: Image.Image, mk: Image.Image | None = None) -> Image.Image:
    """The suit's piping (the set 4 hardsuit's orange lines, 2026-11-02: the Developer's "make the piping changeable ...
    as the trim option"): saturated orange below the face, greyscale weight; <id>_trim.png beside the mask. The game
    tints it with the look's SUIT colour (shaders/portrait_recolour.gdshader)."""
    w, h = im.size
    px = im.load()
    out = Image.new("L", (w, h))
    op = out.load()
    for y in range(int(h * 0.55), h):
        for x in range(w):
            p = px[x, y]
            if p[3] == 0:
                continue
            if mk is not None and mk.getpixel((x, y))[2] > 0:
                continue  # (skin: a tan face's warm brown read as piping, 2026-11-02)
            hh, ss, vv = hsv(p)
            hd = hh * 360.0
            if 12.0 <= hd <= 42.0 and ss > 0.78 and vv > 0.5:  # (the piping is a pure glowing orange; skin never that saturated)
                op[x, y] = int(255 * min(1.0, (ss - 0.78) / 0.12) * min(1.0, (vv - 0.5) / 0.2))
    return out


def eye_centres(im: Image.Image):
    """Centres of the two cyan irises (source pixels), or None."""
    w, h = im.size
    px = im.load()
    pts = []
    for y in range(0, int(h * EYE_SEARCH), 2):  # (the set 4 suit's blue neck lights read as irises lower down)
        for x in range(0, w, 2):
            p = px[x, y]
            if p[3] > 0 and eye_w(p) > 0.5:
                pts.append((x, y))
    # drop stray cyan specks (anti-aliased edges): keep points with enough neighbours
    bins = {}
    for x, y in pts:
        bins[(x // 40, y // 40)] = bins.get((x // 40, y // 40), 0) + 1
    pts = [(x, y) for x, y in pts if sum(bins.get((x // 40 + i, y // 40 + j), 0) for i in (-1, 0, 1) for j in (-1, 0, 1)) >= 12]
    if len(pts) < 40:
        return None
    pts.sort()
    # split at the biggest x gap
    gaps = [(pts[i + 1][0] - pts[i][0], i) for i in range(len(pts) - 1)]
    g, i = max(gaps)
    if g < 20:
        return None
    a, b = pts[:i + 1], pts[i + 1:]
    ca = (sum(p[0] for p in a) / len(a), sum(p[1] for p in a) / len(a))
    cb = (sum(p[0] for p in b) / len(b), sum(p[1] for p in b) / len(b))
    return ca, cb


def figure_crop(im: Image.Image):
    """Crop box for portraits without key eyes: from the top of the figure, centred on the head."""
    w, h = im.size
    bbox = im.getchannel("A").getbbox()
    top = bbox[1]
    # head centre: mean x of the opaque pixels in the top 30% of the figure
    px = im.load()
    xs = []
    for y in range(top, min(h, top + int(h * 0.3)), 3):
        for x in range(0, w, 3):
            if px[x, y][3] > 128:
                xs.append(x)
    cx = sum(xs) / len(xs)
    side = w * 0.86
    return (cx - side / 2, top - side * 0.04, cx + side / 2, top + side * 0.96)


def crop_box(im: Image.Image, conf: dict):
    if "crop" in conf:
        cx, top, side = conf["crop"]
        return (cx - side / 2, top, cx + side / 2, top + side)
    eyes = eye_centres(im) if conf.get("eyes", True) else None
    if eyes is None:
        return figure_crop(im)
    (ax, ay), (bx, by) = eyes
    d = ((bx - ax) ** 2 + (by - ay) ** 2) ** 0.5
    side = d / IOD
    mx, my = (ax + bx) / 2, (ay + by) / 2
    return (mx - side / 2, my - side * EYE_Y, mx + side / 2, my + side * (1 - EYE_Y))


def crop(im: Image.Image, box, mode="RGBA") -> Image.Image:
    box = tuple(int(round(v)) for v in box)
    big = Image.new(mode, (box[2] - box[0], box[3] - box[1]))
    big.paste(im.crop((max(0, box[0]), max(0, box[1]), min(im.width, box[2]), min(im.height, box[3]))),
              (max(0, -box[0]), max(0, -box[1])))
    return big.resize((SIZE, SIZE), Image.LANCZOS)


def register(neutral: Image.Image, talk: Image.Image, box) -> tuple:
    """For talk renders that drifted: the crop box on the talk render (same aspect) that best lines it up with the
    neutral crop, found by brute force over scale and shift on small greyscale copies (mouth area ignored)."""
    n = 128
    ref = neutral.convert("L").resize((n, n), Image.BILINEAR)
    rp = ref.load()
    side = box[2] - box[0]
    best = (1e18, box)
    for si in range(-6, 7):
        sd = side * (1 + si * 0.008)
        for dy in range(-40, 41, 4):
            for dx in range(-40, 41, 4):
                cx = (box[0] + box[2]) / 2 + dx
                top = box[1] + dy
                b = (cx - sd / 2, top, cx + sd / 2, top + sd)
                c = crop(talk, b).convert("L").resize((n, n), Image.BILINEAR).load()
                err = 0
                for y in range(0, n, 2):
                    for x in range(0, n, 2):
                        if 0.3 * n < x < 0.85 * n and 0.45 * n < y < 0.7 * n:
                            continue
                        d = rp[x, y] - c[x, y]
                        err += d * d
                if err < best[0]:
                    best = (err, b)
    # refine at 1 px
    err0, b0 = best
    for dy in range(-4, 5):
        for dx in range(-4, 5):
            b = (b0[0] + dx, b0[1] + dy, b0[2] + dx, b0[3] + dy)
            c = crop(talk, b).convert("L").resize((n, n), Image.BILINEAR).load()
            err = sum((rp[x, y] - c[x, y]) ** 2 for y in range(0, n, 2) for x in range(0, n, 2)
                      if not (0.3 * n < x < 0.85 * n and 0.45 * n < y < 0.7 * n))
            if err < best[0]:
                best = (err, b)
    return best[1]


def neutral_olive(im: Image.Image, ymax: float) -> Image.Image:
    """Dark olive pixels (r ~ g > b, the green key's stubble tint) above ymax of the frame -> neutral grey."""
    out = im.copy()
    px = out.load()
    w, h = out.size
    for y in range(int(h * ymax)):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a and max(r, g) < 140 and g >= r - 6 and g - b > 6 and abs(r - g) < 14:
                v = (r + g + b) // 3
                px[x, y] = (v, v, min(255, v + 4), a)
    return out


def mouth_patch(neutral: Image.Image, talk: Image.Image, conf: dict) -> Image.Image:
    cx, cy, rx, ry = conf.get("mouth", (0.5, EYE_Y + 0.75 * IOD, 0.5 * IOD, 0.32 * IOD))
    m = Image.new("L", (SIZE, SIZE), 0)
    ImageDraw.Draw(m).ellipse(((cx - rx) * SIZE, (cy - ry) * SIZE, (cx + rx) * SIZE, (cy + ry) * SIZE), fill=255)
    m = m.filter(ImageFilter.GaussianBlur(SIZE * 0.012))
    out = neutral.copy()
    out.paste(talk, (0, 0), m)
    return out


def lit_skin(col: Image.Image, mask: Image.Image) -> str:
    """The lit skin colour (median of the brighter half of the skin pixels): the recolour's reference."""
    cp, mp = col.load(), mask.load()
    px = [cp[x, y][:3] for y in range(SIZE) for x in range(SIZE) if mp[x, y][2] > 240 and cp[x, y][3] == 255]
    if not px:
        return ""
    px.sort(key=lambda p: sum(p))
    px = px[len(px) // 2:]
    mid = [sorted(p[i] for p in px)[len(px) // 2] for i in range(3)]
    return "#%02x%02x%02x" % tuple(mid)


def process(pid: str) -> dict:
    conf = CONF.get(pid, {})
    src = latest("portrait-" + pid)
    if src is None:
        print("missing", pid)
        return {}
    im = key_background(Image.open(src).convert("RGB"))
    box = crop_box(im, conf)
    col = crop(im, box)
    if "neutral_olive" in conf:
        col = neutral_olive(col, conf["neutral_olive"])
    col.save(os.path.join(OUT, pid + ".png"))
    mk = masks(col, conf)
    mk.save(os.path.join(OUT, pid + "_mask.png"))
    if conf.get("trim") or pid.startswith(("s4_", "s5_")) or pid[:1] == "g":  # (the generated faces in the set 4 hardsuit too)
        trim_mask(col, mk).save(os.path.join(OUT, pid + "_trim.png"))
    meta = {"skin": lit_skin(col, mk)}
    tsrc = latest("portrait-%s-talk" % pid)
    if tsrc:
        tim = key_background(Image.open(tsrc).convert("RGB"))
        if conf.get("eyes", True):  # humans: align by the eyes, take only the mouth
            talk = mouth_patch(col, crop(tim, crop_box(tim, conf)), conf)
        elif conf.get("register"):  # drifted talk render: line it up with the neutral one, take only the mouth
            talk = mouth_patch(col, crop(tim, register(col, tim, box)), conf)
        else:  # meme heads: the talking render keeps the framing; use it whole (their mouths vary)
            talk = crop(tim, box)
        if "neutral_olive" in conf:
            talk = neutral_olive(talk, conf["neutral_olive"])
        talk.save(os.path.join(OUT, pid + "_talk.png"))
        masks(talk, conf).save(os.path.join(OUT, pid + "_talk_mask.png"))
        if conf.get("trim") or pid.startswith(("s4_", "s5_")) or pid[:1] == "g":  # (the generated faces in the set 4 hardsuit too)
            trim_mask(talk, masks(talk, conf)).save(os.path.join(OUT, pid + "_talk_trim.png"))
        meta["talk"] = True
    print("done", pid, "<-", src, "talk:", tsrc, meta)
    return meta


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    ids = sys.argv[1:] or ["f%d" % i for i in range(5)] + ["m%d" % i for i in range(5)] + list(CONF)
    path = os.path.join(OUT, "portraits.json")
    allmeta = json.load(open(path)) if os.path.exists(path) else {}
    for pid in ids:
        m = process(pid)
        if m:
            allmeta[pid] = m
    json.dump(allmeta, open(path, "w"), indent=1, sort_keys=True)
