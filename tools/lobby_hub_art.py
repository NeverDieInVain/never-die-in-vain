#!/usr/bin/env python3
"""The ORIGINAL hub lobby's art fixes (the Developer's list, 2026-10-16), made by editing the original pictures in place:
paint-outs, patches and compositions of the hub's own pixels and of sprites generated once in its style
(tools/lobby_art_src/sprites.py, hub.png as the reference). Never a regenerated room: regenerating drifts.

    python tools/lobby_hub_art.py            # rebuilds assets/lounge/{hub,hub_fronts,hangar,quarters,...}.png
    python tools/lobby_hub_art.py --check    # also writes before/after crops to the scratch dir given by NDIV_SCRATCH

The originals are kept as assets/lounge/orig/<name>_orig.png (a .gdignore keeps Godot off them); every output is
rebuilt from them, so a step can be changed and the whole run repeated. The layout (collision, seats, doors, uses)
that goes with these pictures is tools/lobby_hub_export.py's: the numbers there and here are the same ones.

Steps (the fix list's numbers):
  1  the hub's prop sprites to its scale and muted style (the jukebox, the PEEPMASTER: assets/lounge/hub_props/)
  2  the C.O. office (now the OFFICES corridor) door: its face is the painted leaf only
  3  the TV on the sofa corner's west wall (a sprite: hub_props/tv.png)
  4  the QUARTERS door
  5  the pool table on the east mat
  6  the mess table 2 x 2 x 2 x 2 (8 chairs), its fronts
  7  the painted unit insignia on the floor
  8  the bedrooms (8 variants) and the quarters corridor
  9/10  the hangar: the partition gone, the terminal on its own desk on the open floor
  11 the HALL OF HEROES plate above its door
  12 the NE nook formed properly, the PEEPMASTER in it
  13 the OFFICES corridor and the CLASSROOM (new rooms)
"""
import os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageOps, ImageEnhance

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lobby_hub_export as X  # (the layout's numbers: the art is drawn on the same ones)
LA = os.path.join(ROOT, "assets", "lounge")
ORIG = os.path.join(LA, "orig")
PROPS = os.path.join(LA, "hub_props")
SPR = os.path.join(ROOT, "tools", "lobby_art_src", "sprites")


def orig(name):
    return Image.open(os.path.join(ORIG, name + "_orig.png")).convert("RGBA")


def spr(name):
    return Image.open(os.path.join(SPR, name + ".png")).convert("RGBA")


def fit(im, w=None, h=None):
    """Scale a sprite (area resampling, then a light sharpen: pixel art scaled down stays crisp)."""
    if w is None:
        w = round(im.width * h / im.height)
    if h is None:
        h = round(im.height * w / im.width)
    out = im.resize((max(1, w), max(1, h)), Image.LANCZOS)
    a = out.getchannel("A")
    rgb = out.convert("RGB").filter(ImageFilter.UnsharpMask(radius=1.0, percent=60, threshold=2))
    out = rgb.convert("RGBA")
    out.putalpha(a.point(lambda v: 0 if v < 70 else (255 if v > 190 else v)))
    return out


def mute(im, sat=0.7, bright=0.9, contrast=0.95):
    """Toward the hub's palette: less saturated, a touch darker and softer (the glossy sprites)."""
    a = im.getchannel("A")
    rgb = im.convert("RGB")
    rgb = ImageEnhance.Color(rgb).enhance(sat)
    rgb = ImageEnhance.Brightness(rgb).enhance(bright)
    rgb = ImageEnhance.Contrast(rgb).enhance(contrast)
    # a cool grade (the hub is slate blue under warm lamps)
    arr = np.array(rgb).astype(np.float32)
    arr = arr * np.array([0.95, 0.97, 1.03]) + np.array([2, 3, 8])
    out = Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8)).convert("RGBA")
    out.putalpha(a)
    return out


def shadow(dst, box, strength=0.35, blur=4, off=(3, 4)):
    """A soft drop shadow on the floor under a prop's footprint box (x0, y0, x1, y1)."""
    w, h = dst.size
    m = Image.new("L", (w, h), 0)
    ImageDraw.Draw(m).rectangle((box[0] + off[0], box[1] + off[1], box[2] + off[0], box[3] + off[1]), fill=int(255 * strength))
    m = m.filter(ImageFilter.GaussianBlur(blur))
    dark = Image.new("RGBA", (w, h), (8, 10, 18, 255))
    dark.putalpha(m)
    dst.alpha_composite(dark)


def put(dst, im, xy, sh=None):
    """Composite sprite `im` with its top-left at xy (and an optional shadow under its footprint)."""
    x, y = int(round(xy[0])), int(round(xy[1]))
    if sh is not None:
        shadow(dst, (x, y + im.height - sh, x + im.width, y + im.height))
    dst.alpha_composite(im, (x, y))


def lattice_fill(dst, box, sample, origin):
    """Fill box with the sample tile repeated on a lattice anchored at origin (a floor's tile grid)."""
    x0, y0, x1, y1 = box
    sw, sh = sample.size
    s = np.array(sample)
    d = np.array(dst)
    ys = (np.arange(y0, y1) - origin[1]) % sh
    xs = (np.arange(x0, x1) - origin[0]) % sw
    d[y0:y1, x0:x1] = s[ys[:, None], xs[None, :]]
    dst.paste(Image.fromarray(d))


def copy(dst, src_box, at, src=None):
    src = src if src is not None else dst
    dst.paste(src.crop(src_box), at)


def lowfreq_match(dst, box, ref, radius=24):
    """Give a filled region the original's broad light (the lamps' pools, the vignette): the filled pixels' own
    blur swapped for the reference's blur."""
    x0, y0, x1, y1 = box
    a = np.array(dst.crop(box).convert("RGB")).astype(np.float32)
    r = np.array(ref.crop(box).convert("RGB")).astype(np.float32)
    import cv2
    k = radius * 2 + 1
    la = cv2.GaussianBlur(a, (k, k), 0)
    lr = cv2.GaussianBlur(r, (k, k), 0)
    out = np.clip(a - la + lr, 0, 255).astype(np.uint8)
    im = Image.fromarray(out).convert("RGBA")
    dst.paste(im, (x0, y0))


# ------------------------------------------------------------------ the hub


def mess_table(hub, src, fronts):
    """6: the mess table 2 x 2 x 2 x 2. The ensemble (table, 12 chairs, their shadows) inside the dark mat loses one
    chair pitch each way (the band x 696..771 and y 466..531: the north/south rows' middle chairs, the side columns'
    middle chairs), the emblem and the table's papers, mug and tablet put back whole, on a mat filled clean. The
    table stays where it was (centre 768, 507): top 689..847 x 435..579; seats N (733, 436) (803, 436), W (674, 498)
    (674, 562), E (861, 498) (861, 562), S (733, 612) (803, 612)."""
    MAT = (576, 353, 959, 702)  # the mat inside its yellow line
    import cv2
    a = np.array(src.convert("RGB")).astype(np.int16)
    sub = a[MAT[1]:MAT[3], MAT[0]:MAT[2]]
    # the yellow line (and its soft edge) is the mat's, never the ensemble's
    yellow = ((sub[..., 0] > 120) & (sub[..., 0] - sub[..., 2] > 40)).astype(np.uint8)
    yellow = cv2.dilate(yellow, np.ones((5, 5), np.uint8))
    border = np.ones_like(yellow)
    border[14:-14, 14:-14] = 0  # (only the line round the mat: the chairs' gold trim is theirs)
    yellow = (yellow & border) > 0
    # inside the line: the flood from the middle (the line's chamfered corners stay as painted)
    inside = np.zeros((sub.shape[0] + 2, sub.shape[1] + 2), np.uint8)
    fl = (~yellow).astype(np.uint8) * 255
    cv2.floodFill(fl, inside, (20, 20), 128)  # (from the clear NW corner)
    inside = fl == 128
    # the ensemble: everything on the mat that isn't mat (the table, chairs, shadows), grid lines opened away
    matc = np.median(a[356:406, 584:662].reshape(-1, 3), axis=0)
    diff = np.abs(sub - matc).sum(axis=2)
    m = ((diff > 40) & ~yellow).astype(np.uint8)
    m = cv2.morphologyEx(m, cv2.MORPH_OPEN, np.ones((3, 3), np.uint8))
    m = cv2.dilate(m, np.ones((3, 3), np.uint8))
    n, lab, stats, _ = cv2.connectedComponentsWithStats(m)
    keep = np.zeros_like(m)
    for i in range(1, n):  # big parts that are the table's or a chair's (not a light patch by the line)
        x, y, w, h, area = stats[i]
        cx, cy = x + w * 0.5 + MAT[0], y + h * 0.5 + MAT[1]
        if area > 300 and 600 < cx < 935 and 345 < cy < 680:
            keep[lab == i] = 1
    lum = sub.mean(axis=2)
    top_light = np.zeros_like(keep, bool)
    top_light[:10] = lum[:10] > matc.mean() + 12  # (the line's soft inner edge where the north chairs touched it)
    keep[top_light] = 0
    m = cv2.GaussianBlur(keep.astype(np.float32), (3, 3), 0)
    ens = np.dstack([sub.astype(np.uint8), (m * 255).astype(np.uint8)])
    # the bands out
    bx = (696 - MAT[0], 771 - MAT[0])  # (the bands in the ensemble's own coordinates)
    by = (466 - MAT[1], 531 - MAT[1])
    ens = np.concatenate([ens[:, :bx[0]], ens[:, bx[1]:]], axis=1)
    ens = np.concatenate([ens[:by[0]], ens[by[1]:]], axis=0)
    E = Image.fromarray(ens, "RGBA")
    # the clean mat: one tile of it repeated (the NW corner, clear of chairs), with the original's broad light,
    # inside the line only
    filled = hub.copy()
    tile = src.crop((587, 359, 624, 394))
    lattice_fill(filled, MAT, tile, (587, 359))
    _mat_light(filled, src, MAT, (m < 0.01) & inside)
    msk = Image.new("L", hub.size, 0)
    msk.paste(Image.fromarray(inside.astype(np.uint8) * 255), MAT[:2])
    hub.paste(filled, (0, 0), msk)
    # the yellow line's north edge, where the north chairs' backs overlapped it
    col = src.crop((600, 345, 601, 357))
    for xx in range(662, 882):
        hub.paste(col, (xx, 345))
    hub.paste(filled.crop((662, 357, 882, 368)), (662, 357))
    at = (MAT[0] + 37, MAT[1] + 32)  # (613, 385): the old table centre kept
    hub.alpha_composite(E, at)
    T = (689, 435, 847, 579)  # the new top
    _table_top(hub, src, T)
    # fronts: the new top over seated laps, the south chairs' backs over their sitters
    fr = Image.new("RGBA", hub.size, (0, 0, 0, 0))
    fr.paste(hub.crop((T[0] - 1, T[1] - 1, T[2] + 1, T[3] + 1)), (T[0] - 1, T[1] - 1))
    for cx in (733, 803):
        box = (cx - 31, 579, cx + 32, 643)
        piece = hub.crop(box)
        pm = Image.fromarray((np.array(E)[box[1] - at[1]:box[3] - at[1], box[0] - at[0]:box[2] - at[0], 3]))
        piece.putalpha(pm)
        fr.paste(piece, box[:2])
    return fr


def _mat_light(hub, src, MAT, clean):
    """The mat's broad light (lamp pools, the vignette) on the filled mat: a smooth quadratic fitted to the original
    mat's clean pixels (no table, chairs or shadows), swapped in for the fill's own mean."""
    x0, y0, x1, y1 = MAT
    a = np.array(src.crop(MAT).convert("RGB")).astype(np.float32)
    f = np.array(hub.crop(MAT).convert("RGB")).astype(np.float32)
    h, w = clean.shape
    yy, xx = np.mgrid[0:h, 0:w]
    u, v = xx / w - 0.5, yy / h - 0.5
    A = np.stack([np.ones_like(u), u, v, u * u, v * v, u * v], axis=-1)
    sel = clean.copy()
    sel[::2] = False  # (a thinner sample)
    out = f.copy()
    for ch in range(3):
        coef, *_ = np.linalg.lstsq(A[sel], a[..., ch][sel], rcond=None)
        out[..., ch] = f[..., ch] - f[..., ch].mean() + A @ coef
    hub.paste(Image.fromarray(np.clip(out, 0, 255).astype(np.uint8)).convert("RGBA"), (x0, y0))


def _table_top(hub, src, T):
    """The 158 x 144 top from the old one's own pixels: its rim (corners and edges, unscaled), its wood (the old
    top with the emblem and things in-painted away, scaled down: a wood grain, finer), then the emblem centred
    and the papers + mug and the tablet as they were (their own pixels, tight masks)."""
    import cv2
    old = src.crop((652, 403, 885, 612))  # 233 x 209
    oa = np.array(old.convert("RGB"))
    W, H = T[2] - T[0], T[3] - T[1]
    # the things on the old top: whatever isn't wood
    wood_c = np.median(oa[30:60, 30:90].reshape(-1, 3), axis=0).astype(np.int16)
    thing = (np.abs(oa.astype(np.int16) - wood_c).sum(axis=2) > 34).astype(np.uint8)
    thing[:14] = 0; thing[-14:] = 0; thing[:, :14] = 0; thing[:, -14:] = 0  # (the rim isn't a thing)
    thing = cv2.dilate(thing, np.ones((3, 3), np.uint8))
    clean = cv2.inpaint(oa, thing * 255, 6, cv2.INPAINT_TELEA)
    top = Image.fromarray(cv2.resize(clean, (W, H), interpolation=cv2.INTER_AREA)).convert("RGBA")
    cl = Image.fromarray(clean).convert("RGBA")
    c = 16  # the rim: corners and edges unscaled
    top.paste(cl.crop((0, 0, c, c)), (0, 0))
    top.paste(cl.crop((233 - c, 0, 233, c)), (W - c, 0))
    top.paste(cl.crop((0, 209 - c, c, 209)), (0, H - c))
    top.paste(cl.crop((233 - c, 209 - c, 233, 209)), (W - c, H - c))
    top.paste(cl.crop((c + 20, 0, c + 20 + W - 2 * c, c)), (c, 0))
    top.paste(cl.crop((c + 20, 209 - c, c + 20 + W - 2 * c, 209)), (c, H - c))
    top.paste(cl.crop((0, c + 20, c, c + 20 + H - 2 * c)), (0, c))
    top.paste(cl.crop((233 - c, c + 20, 233, c + 20 + H - 2 * c)), (W - c, c))

    def piece(box):
        p = old.crop(box)
        pm = thing[box[1]:box[3], box[0]:box[2]] * 255
        p.putalpha(Image.fromarray(pm.astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.6)))
        return p
    em = piece((60, 60, 170, 120))  # the emblem (old 712..822 x 463..523)
    top.alpha_composite(em, ((W - em.width) // 2, (H - em.height) // 2 - 8))
    top.alpha_composite(piece((8, 112, 84, 186)), (6, H - 78))  # papers + mug
    top.alpha_composite(piece((146, 130, 218, 176)), (W - 76, H - 52))  # the tablet
    hub.alpha_composite(top, T[:2])


FLOOR_TILE = (1160, 426, 1193, 459)  # one clean tile of the hub's light floor (its grid lines on the top/left edges)


def ne_nook(hub, src):
    """12 (round 2: the PEEPMASTER back to its full height): the NE nook formed properly and widened east to take the
    machine (99 x 145 px): its floor x 1226..1338, y 180..318; its back wall face across the whole of it (the original
    face, the lamp out: the machine stands in front of it); the outer wall's cap and corner moved east with it, the cap
    carried down to the C.O. alcove's wall, which closes the nook on the south. The crate, the half-drawn steps and
    the side wall's stepped piece are gone. The PEEPMASTER stands in it front-on (the layout's sprite)."""
    import cv2
    X0, X1 = 1226, 1338  # the nook's floor, west to east
    DX = X1 - 1300  # how far the east wall moved (its cap was at x 1300..1330)
    # the outer wall's cap and corner, moved east (the dark beyond them first, where the old cap stood)
    dark = src.crop((1400, 100, 1430, 220))
    for yy in range(40, 250, 120):
        for xx in range(1296, 1372, 30):
            hub.paste(dark.crop((0, 0, min(30, 1372 - xx), min(120, 250 - yy))), (xx, yy))
    cap_top = src.crop((1240, 50, 1290, 80))  # the cap along the top, plain stretch
    for xx in range(1240, X1, 50):
        hub.paste(cap_top.crop((0, 0, min(50, X1 - xx), 30)), (xx, 50))
    hub.paste(src.crop((1290, 48, 1330, 92)), (1290 + DX, 48))  # the corner
    # the nook's east wall: one clean row of the old side cap, laid down the whole side to the alcove's wall; east of
    # it the old wall top (the slab between the nook and the C.O. alcove) as it was, the dark outside above it
    row = np.array(src.crop((1302, 160, 1326, 161)).convert("RGB")).astype(np.float32)
    capv = np.repeat(row, 318 - 80, axis=0) + np.random.default_rng(4).normal(0, 1.5, (318 - 80, 24, 1))
    hub.paste(src.crop((1360, 236, 1404, 318)), (1360, 236))
    hub.paste(Image.fromarray(np.clip(capv, 0, 255).astype(np.uint8)).convert("RGBA"), (X1, 80))
    # the back wall face across the whole nook: one plain column of the original face (left of its lamp: the machine
    # stands in front of where the lamp was), laid across, its grain varied; the hub's slate
    col = np.array(src.crop((1231, 76, 1232, 178)).convert("RGB")).astype(np.float32)
    slate = np.array(src.crop((960, 64, 1130, 92)).convert("RGB")).reshape(-1, 3).mean(axis=0)
    col = col.mean(axis=2, keepdims=True) / max(slate.mean(), 1.0) * slate
    fw = X1 - 1228
    fa = np.repeat(col, fw, axis=1) + np.random.default_rng(12).normal(0, 2.2, (102, fw, 1))
    hub.paste(Image.fromarray(np.clip(fa, 0, 255).astype(np.uint8)).convert("RGBA"), (1228, 76))
    ImageDraw.Draw(hub).rectangle((1228, 176, X1 - 1, 181), fill=(30, 34, 46, 255))  # its foot
    # the floor: the hub's tiles, in the nook's shade (darker toward the back wall and the east)
    flo = hub.copy()
    lattice_fill(flo, (X0, 182, X1, 318), src.crop(FLOOR_TILE), (FLOOR_TILE[0], FLOOR_TILE[1]))
    f = np.array(flo.crop((X0, 182, X1, 318)).convert("RGB")).astype(np.float32)
    h, w = f.shape[:2]
    yy, xx = np.mgrid[0:h, 0:w]
    shade = 0.6 + 0.22 * np.clip(yy / h, 0, 1) + 0.12 * np.clip(1 - xx / w, 0, 1)  # (lighter toward the hub's floor)
    f = f * shade[..., None] * np.array([0.96, 0.98, 1.04])
    hub.paste(Image.fromarray(np.clip(f, 0, 255).astype(np.uint8)).convert("RGBA"), (X0, 182))
    # the south: the C.O. alcove's top wall band carried west to the alcove's pillar, so it closes the nook
    band = src.crop((1300, 318, 1340, 352))
    for xx in range(1240, 1300, 40):
        hub.paste(band.crop((0, 0, min(40, 1300 - xx), 34)), (xx, 318))
    shadow(hub, (X0, 182, X1, 190), 0.5, 3, (0, 2))  # the back wall's shade on the floor
    shadow(hub, (X1 - 6, 182, X1, 318), 0.4, 3, (-2, 0))  # and the east wall's


def hub_props():
    """1 (and 3, 12): the hub's free-standing prop sprites at the hub's scale (a pilot is about 70 px tall, a door
    96) and in its muted style, pre-scaled so the game draws them 1:1 (assets/lounge/hub_props/; the layout's
    "sprites" place them by their feet):
      peepmaster.png  the PEEPMASTER, muted (its acid green and glossy candy colours toned to the hub's slate and
                      amber), 145 px tall as it always was (round 2: "you made peepmaster tiny"); the NE nook widened
                      to take it.
      jukebox.png     the jukebox side-on against the EAST wall, its lit front to the room (the lobby build's
                      jukebox_side, mirrored), 58 px long. Was the glossy front-on cabinet 135 px tall (twice a pilot).
      tv.png          the TV side-on against the sofa corner's WEST wall, its screen to the room (the lobby
                      build's tv_side), 90 px long.
      wardrobe.png    the quarters' WARDROBE terminal, the lobby build's wardrobe_front (the hub's steel and
                      cyan), 96 px tall. Was a glossy magenta-signed locker 132 px tall."""
    os.makedirs(PROPS, exist_ok=True)
    out = {}
    out["peepmaster"] = fit(mute(Image.open(os.path.join(LA, "peepmaster.png")).convert("RGBA"), 0.62, 0.84, 0.92), h=145)  # (round 2: its full height again)
    out["jukebox"] = fit(ImageOps.mirror(spr("jukebox_side")), h=58)
    out["tv"] = fit(spr("tv_side"), h=90)
    out["wardrobe"] = fit(spr("wardrobe_front"), h=96)
    for k, im in out.items():
        im.save(os.path.join(PROPS, k + ".png"), optimize=True)
    return out


def plate_text(text, h, color, font="bahnschrift.ttf", weight=600):
    """A sign plate's lettering in the hub's style (a bold condensed sans, light on dark): RGBA, h px cap height."""
    path = os.path.join(os.environ.get("WINDIR", "C:/Windows"), "Fonts", font)
    f = ImageFont.truetype(path, int(h * 1.42))
    try:
        f.set_variation_by_axes([weight, 85])  # (Bahnschrift: weight, width: semi-bold, a touch condensed)
    except Exception:
        pass
    l, t, r, b = f.getbbox(text)
    im = Image.new("RGBA", (r - l + 4, b - t + 4), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.text((2 - l + 1, 2 - t + 1), text, font=f, fill=(0, 0, 0, 150))  # (a 1 px drop: the plates' lettering is raised)
    d.text((2 - l, 2 - t), text, font=f, fill=color + (255,))
    return im


def pool_table(hub):
    """5: the pool table on the east mat: the lobby build's (top-down, hub style) at 0.55, with its shadow."""
    x, y, w, h = X.POOL
    t = fit(mute(spr("pool_table"), 0.72, 0.92, 0.95), w=w)  # (its felt toned to the hub's muted palette)
    shadow(hub, (x + 4, y + 8, x + w - 2, y + t.height + 2), 0.45, 5, (2, 4))
    hub.alpha_composite(t, (x, y + (h - t.height) // 2))


def insignia(hub):
    """7: the unit insignia painted on the floor before the BRIEFING door: the table's winged emblem as a stencil
    (generated once, tools/lobby_art_src/sprites/floor_insignia.png), laid flat in faded, worn, desaturated paint."""
    x, y, w, h = X.INSIGNIA
    st = fit(spr("floor_insignia"), w=w)
    a = np.array(st.getchannel("A")).astype(np.float32) / 255.0
    rng = np.random.default_rng(7)
    import cv2
    wear = cv2.GaussianBlur(rng.random(a.shape).astype(np.float32), (0, 0), 2.2)
    wear = np.clip((wear - wear.min()) / (np.ptp(wear) + 1e-6) * 1.6 - 0.25, 0, 1)  # (patches worn through to the concrete)
    scuff = (rng.random(a.shape) > 0.12).astype(np.float32)  # (fine flecks)
    alpha = a * (0.16 + 0.2 * wear) * scuff
    under = np.array(hub.crop((x, y + (h - st.height) // 2, x + st.width, y + (h - st.height) // 2 + st.height)).convert("RGB")).astype(np.float32)
    paint = np.array([196, 176, 120], np.float32)  # (the floor lines' yellow, faded and greyed)
    out = under * (1 - alpha[..., None]) + paint * alpha[..., None]
    hub.paste(Image.fromarray(out.astype(np.uint8)).convert("RGBA"), (x, y + (h - st.height) // 2))


def offices_sign(hub, src):
    """13: the east door's plate reads OFFICES (the C.O. OFFICE and the CLASSROOM are down its corridor): the plate's
    own gold letters re-set (O F F I C E), the S from the QUARTERS plate in the same gold."""
    import cv2
    a = np.array(src.convert("RGB"))
    plate_bg = np.median(a[369:386, 1395:1399].reshape(-1, 3), axis=0).astype(np.uint8)
    d = ImageDraw.Draw(hub)
    d.rectangle((1299, 367, 1398, 387), fill=tuple(int(c) for c in plate_bg) + (255,))
    glyphs = {"O": (1341, 1350), "F": (1352, 1360), "I": (1370, 1374), "C": (1375, 1384), "E": (1386, 1394)}
    y0, y1 = 367, 388
    # the S: QUARTERS' white S, its light as the gold's
    sw = src.crop((231, 368, 240, 389))
    sa = np.array(sw.convert("RGB")).astype(np.float32)
    lum = sa.mean(axis=2)
    m = np.clip((lum - 90) / 120, 0, 1)
    gold = np.array([214, 164, 76], np.float32)
    srgb = gold * (0.55 + 0.45 * m[..., None])
    s_im = Image.fromarray(np.dstack([srgb, m * 255]).astype(np.uint8), "RGBA")
    word = "OFFICES"
    widths = [(glyphs[c][1] - glyphs[c][0]) if c != "S" else 9 for c in word]
    gap = 2
    total = sum(widths) + gap * (len(word) - 1)
    x = 1348 - total // 2
    for c, w in zip(word, widths):
        if c == "S":
            hub.alpha_composite(s_im, (x, y0 + 1))
        else:
            g = src.crop((glyphs[c][0], y0, glyphs[c][1], y1))
            ga = np.array(g.convert("RGB")).astype(np.int16)
            gm = (np.abs(ga - plate_bg.astype(np.int16)).sum(axis=2) > 40).astype(np.uint8) * 255
            g.putalpha(Image.fromarray(gm))
            hub.alpha_composite(g, (x, y0))
        x += w + gap


def hall_plate(hub, src):
    """11: the HALL OF HEROES plate above its door, on the lintel (it read as a sign on the floor below the door): the
    plate moved up as it is; where it lay, the landing's own floor, carried across from either side of it."""
    P = (312, 935, 477, 971)  # the plate
    plate = src.crop(P)
    # the landing under it: in-painted from the landing round it (the door's light fading down it), its grain put back
    import cv2
    box = (P[0] - 8, P[1] - 6, P[2] + 8, P[3] + 3)
    la = np.array(src.crop(box).convert("RGB"))
    mk = np.zeros(la.shape[:2], np.uint8)
    mk[6:6 + P[3] - P[1], 8:8 + P[2] - P[0]] = 255
    fill = cv2.inpaint(la, mk, 9, cv2.INPAINT_TELEA).astype(np.float32)
    grain = np.random.default_rng(3).normal(0, 3.2, fill.shape[:2])[..., None]
    fill = np.where(mk[..., None] > 0, fill + grain, fill)
    hub.paste(Image.fromarray(np.clip(fill, 0, 255).astype(np.uint8)).convert("RGBA"), box[:2])

    # the lintel: the plate centred on the door (333..453), its top on the wall's cap
    w = P[2] - P[0]
    at = (393 - w // 2, 793)
    shadow(hub, (at[0], at[1], at[0] + w, at[1] + P[3] - P[1]), 0.5, 2, (1, 3))
    hub.alpha_composite(plate, at)


def tv_corner(hub):
    """3: the TV's foot on the west wall (the sprite itself is y-sorted in the game: hub_props/tv.png): its shadow on
    the floor, and the wall lamp behind it left as it is."""
    x, y, w, h = X.TV
    shadow(hub, (x, y + 4, x + w + 4, y + h), 0.4, 3, (3, 2))


# ------------------------------------------------------------------ the quarters corridor


def _relight(im, box, mul, feather=18):
    """Multiply a region's light (r, g, b factors), feathered at its edges (a lamp's pool on the floor or wall)."""
    import cv2
    x0, y0, x1, y1 = box
    w, h = im.size
    m = np.zeros((h, w), np.float32)
    m[max(0, y0):y1, max(0, x0):x1] = 1.0
    m = cv2.GaussianBlur(m, (0, 0), feather)
    a = np.array(im.convert("RGB")).astype(np.float32)
    f = 1.0 + (np.array(mul, np.float32) - 1.0) * m[..., None]
    out = Image.fromarray(np.clip(a * f, 0, 255).astype(np.uint8)).convert("RGBA")
    im.paste(out, (0, 0))


def _lamp(im, x, kind):
    """One of the corridor's sconces (glass at x-6..x+6, y 263..283): "off" (dead, its pools gone), "cool" (a
    replaced tube: blue-white), "warm" (as painted)."""
    box = (x - 12, 252, x + 12, 296)
    a = np.array(im.crop(box).convert("RGB")).astype(np.float32)
    lum = a.mean(axis=2)
    glass = lum > 150
    gm = np.zeros_like(glass)
    gm[263 - 252 + 2:283 - 252 - 1, 12 - 4:12 + 5] = True  # (round 2: the glass itself only, inside its frame: the
    glass &= gm                                               # wall's glow round it was darkened into a blotch)
    if kind == "off":
        a[glass] = a[glass] * 0.25 + np.array([38, 42, 52]) * 0.75
        im.paste(Image.fromarray(a.astype(np.uint8)).convert("RGBA"), box[:2])
        _relight(im, (x - 30, 220, x + 30, 345), (0.84, 0.84, 0.88), 14)  # its glow on the wall
        _relight(im, (x - 38, 380, x + 38, 520), (0.86, 0.86, 0.9), 22)  # its pool on the floor
    elif kind == "cool":
        g = a[glass]
        a[glass] = np.clip(g.mean(axis=1, keepdims=True) * np.array([0.86, 0.95, 1.08]) + np.array([0, 8, 22]), 0, 255)
        im.paste(Image.fromarray(a.astype(np.uint8)).convert("RGBA"), box[:2])
        _relight(im, (x - 30, 220, x + 30, 345), (0.9, 0.98, 1.12), 14)
        _relight(im, (x - 38, 380, x + 38, 520), (0.92, 0.99, 1.1), 22)
    elif kind == "bright":
        _relight(im, (x - 38, 380, x + 38, 520), (1.08, 1.05, 0.98), 22)


def quarters():
    """8: the quarters corridor less uniform (the bedroom doors, nameplates, claim / sealed doors, the WARDROBE, the
    washroom door and the benches as they were): the sconces not all alike (one dead, one a cold replacement tube,
    one brighter), a bank of lockers on the west wall, a sitting nook at the east end (a rag rug, a two-seat bench
    against the wall, a plant), the east notice board crowded, and personal touches by the doors (a doormat, a
    laundry pile, a plant, a crate stack). The WARDROBE terminal is the hub-scale sprite (hub_props/wardrobe.png)."""
    q = orig("quarters")
    for x, kind in ((445, "off"), (937, "cool"), (1261, "bright")):
        _lamp(q, x, kind)
    Q = X.QUARTERS_PROPS
    # the notice board over the east pinboard's board (its legs kept)
    nb = fit(spr("notice_board"), w=Q["notice board"][2])
    q.alpha_composite(nb, (Q["notice board"][0], Q["notice board"][1]))
    # the lockers on the west wall (side-on, their doors to the room)
    lk = fit(spr("lockers_side"), h=Q["lockers"][3])
    shadow(q, (Q["lockers"][0], Q["lockers"][1], Q["lockers"][0] + lk.width, Q["lockers"][1] + lk.height), 0.4, 3, (3, 3))
    q.alpha_composite(lk, Q["lockers"][:2])
    # the nook: the rug, the bench (mirrored: its back to the east wall, its seats to the room), a plant
    rg = fit(mute(spr("rag_rug"), 0.8, 0.9), w=Q["rug"][2])
    q.alpha_composite(rg, Q["rug"][:2])
    bn = fit(ImageOps.mirror(spr("bench2")), h=Q["nook bench"][3])
    shadow(q, (Q["nook bench"][0], Q["nook bench"][1], Q["nook bench"][0] + bn.width, Q["nook bench"][1] + bn.height), 0.45, 3, (-3, 3))
    q.alpha_composite(bn, Q["nook bench"][:2])
    for k in ("nook plant", "door plant"):
        pl = fit(spr("plant"), h=Q[k][3])
        shadow(q, (Q[k][0] + 6, Q[k][1] + pl.height - 14, Q[k][0] + pl.width - 6, Q[k][1] + pl.height), 0.5, 3, (2, 2))
        q.alpha_composite(pl, Q[k][:2])
    cr = fit(spr("crates"), h=Q["crates"][3])
    wall_decor(q, "quarters")
    shadow(q, (Q["crates"][0], Q["crates"][1] + 6, Q["crates"][0] + cr.width, Q["crates"][1] + cr.height), 0.45, 3, (2, 3))
    q.alpha_composite(cr, Q["crates"][:2])
    # flat things on the floor (walked over): a doormat by 06, a laundry pile by 03
    q.alpha_composite(fit(mute(spr("rag_rug"), 0.7, 0.85), w=60), X.QUARTERS_FLAT["doormat"])
    q.alpha_composite(fit(mute(spr("clothes_pile"), 0.8, 0.9), w=54), X.QUARTERS_FLAT["laundry"])
    # round 2: its side doors are GPT's (the WASHROOM west, the LOUNGE east), following the corridor's own lean
    gpt_wall_door(q, X.QDOOR_WASH)
    gpt_wall_door(q, X.QDOOR_LOUNGE)
    return q


# ------------------------------------------------------------------ the bedrooms


BED_POSTER = (503, 234, 604, 354)  # the old room's F-22A poster (image px: the picture is drawn at 0.6), its shadow too
BED_SHELF = (638, 256, 795, 378)  # (round 2: the boxes take in the things' cast shadows: no dark wedge left)
BED_CORK = (806, 256, 965, 370)
BED_BED = (485, 353, 632, 692)
BED_RUG = (651, 598, 854, 732)
BED_TILE = (865, 635, 962, 730)  # one clean floor tile, grid line to grid line (97 x 95: the room's grid, x 768 865, y 635 730)


def _inpaint(im, box, r=6):
    """Paint a wall or floor patch out: per row, the plain wall either side of it blended across (the bedroom walls
    are flat, lit from above: a row's light is the row's), with the wall's own grain."""
    x0, y0, x1, y1 = box
    a = np.array(im.convert("RGB")).astype(np.float32)
    left = np.median(a[y0:y1, x0 - 6:x0 - 1], axis=1)
    right = np.median(a[y0:y1, x1 + 1:x1 + 6], axis=1)
    t = np.linspace(0, 1, x1 - x0)[None, :, None]
    fill = left[:, None] * (1 - t) + right[:, None] * t
    fill += np.random.default_rng(x0 + y0).normal(0, 2.2, fill.shape[:2])[..., None]
    a[y0:y1, x0:x1] = fill
    im.paste(Image.fromarray(np.clip(a, 0, 255).astype(np.uint8)).convert("RGBA"), (0, 0))


def _shelf(w):
    """The photo shelf without its painted cast shadow (round 2: on a wall it read as a dark wedge): the sprite's
    bottom rows below the shelf board cut off."""
    sp = fit(spr("photo_shelf"), w=w)
    a = np.array(sp.getchannel("A"))
    lum = np.array(sp.convert("L")).astype(np.float32)
    rows = [y for y in range(sp.height) if (a[y] > 100).sum() > 0 and lum[y][a[y] > 100].mean() > 45]
    return sp.crop((0, 0, sp.width, (max(rows) + 1) if rows else sp.height))


def bedrooms():
    """8: the eight bedrooms, each its own room. The old bedroom's own pixels (the even rooms mirrored about the
    door's middle: the bed on the east wall, the desk and locker west), each with its pilot's things (generated
    once in the hub's style, tools/lobby_art_src/sprites): the bedding, the posters, a rug or a mat, things on the
    floor. Furniture that blocks stays where the layout has it (tools/lobby_hub_export.py BEDROOMS)."""
    base = orig("bedroom")
    out_dir = os.path.join(LA, "hub_bedrooms")
    os.makedirs(out_dir, exist_ok=True)
    bg = base.getpixel((5, 5))
    tile = base.crop(BED_TILE)

    def mirror_img(im):
        m = ImageOps.mirror(im)
        o = Image.new("RGBA", im.size, bg)
        o.paste(m.crop((1535 - X.MIRROR_X, 0, im.width, im.height)), (0, 0))
        return o

    made = []
    for i, (mir, kind) in enumerate(X.BEDROOMS):
        im = base.copy()

        def at(box_or_xy, w=0):  # (the unmirrored room's place, in this room's picture)
            x = box_or_xy[0]
            return (X.MIRROR_X - x - w if mir else x, box_or_xy[1])

        def place(sp, xy, sh=False):
            if sh:
                shadow(im, (xy[0] + 2, xy[1] + sp.height - 10, xy[0] + sp.width - 2, xy[1] + sp.height), 0.4, 3, (2, 2))
            im.alpha_composite(sp, (int(xy[0]), int(xy[1])))

        def rug_out():
            # (round 2: the floor's tiles where the issue rug lay, in the light of the floor round it: the tiles' detail
            # on the surrounding floor's in-painted light, so no lighter or darker patch shows where it was)
            import cv2
            pad = 30
            bx = (BED_RUG[0] - pad, BED_RUG[1] - pad, BED_RUG[2] + pad, BED_RUG[3] + pad)
            reg = np.array(im.crop(bx).convert("RGB"))
            mk = np.zeros(reg.shape[:2], np.uint8)
            mk[pad - 4:-pad + 4, pad - 4:-pad + 4] = 255
            small = cv2.resize(reg, (reg.shape[1] // 4, reg.shape[0] // 4), interpolation=cv2.INTER_AREA)
            ms = cv2.resize(mk, (reg.shape[1] // 4, reg.shape[0] // 4), interpolation=cv2.INTER_NEAREST)
            light = cv2.inpaint(small, ms, 8, cv2.INPAINT_TELEA)
            light = cv2.GaussianBlur(cv2.resize(light, (reg.shape[1], reg.shape[0])).astype(np.float32), (0, 0), 6)
            tl = im.copy()
            lattice_fill(tl, bx, tile, BED_TILE[:2])
            t = np.array(tl.crop(bx).convert("RGB")).astype(np.float32)
            det = t - cv2.GaussianBlur(t, (0, 0), 8)
            m = cv2.GaussianBlur((mk > 0).astype(np.float32), (0, 0), 2)[..., None]
            out = reg * (1 - m) + np.clip(light + det, 0, 255) * m
            im.paste(Image.fromarray(np.clip(out, 0, 255).astype(np.uint8)).convert("RGBA"), bx[:2])

        def poster(name, box=BED_POSTER, h=None):
            _inpaint(im, box)
            p_ = fit(mute(spr(name), 0.85, 0.92), h=h or (box[3] - box[1]))
            x = (box[0] + box[2] - p_.width) // 2
            shadow(im, (x, box[1], x + p_.width, box[1] + p_.height), 0.35, 2, (2, 2))
            im.alpha_composite(p_, (x, box[1]))

        def quilt():
            q = fit(mute(spr("quilt_bed"), 0.8, 0.95), w=BED_BED[2] - BED_BED[0])
            im.alpha_composite(q, (BED_BED[0], BED_BED[1] + (BED_BED[3] - BED_BED[1] - q.height) // 2))

        if kind == "issue":
            pass  # (as issued: the original room)
        elif kind == "idol":
            quilt(); poster("poster_idol"); rug_out()
            place(fit(mute(spr("rag_rug"), 0.85, 0.95), w=190), (657, 610))
            place(fit(spr("plush_toy"), w=40), (600, 520), True)  # on the bed's foot
        elif kind == "gym":
            poster("poster_recruit"); rug_out()
            place(fit(spr("exercise_mat"), h=150), (700, 590))
            place(fit(mute(spr("clothes_pile"), 0.85, 0.95), w=70), (900, 640))
        elif kind == "music":
            rug_out()
            place(fit(mute(spr("rag_rug"), 0.7, 0.9), w=170), (668, 616))
            _inpaint(im, BED_SHELF)
            place(_shelf(140), (645, 286))
            place(fit(spr("guitar"), h=128), (660, 560), True)
            place(fit(spr("cassette_radio"), w=72), (880, 690), True)
        elif kind == "home":
            quilt()
            _inpaint(im, BED_CORK)
            place(_shelf(138), (815, 290))
            place(fit(mute(spr("rag_rug"), 0.85, 0.95), w=120), (880, 640))
        elif kind == "tsf":
            poster("poster_tsf")
            _inpaint(im, BED_CORK)
            place(fit(spr("notice_board"), w=140), (814, 278), True)
            place(fit(spr("banner_navy"), h=118), (950 if not mir else 950, 236))
        elif kind == "picker":
            poster("poster_idol", h=104); rug_out()
            place(fit(mute(spr("rag_rug"), 0.8, 0.95), w=200), (653, 606))
            place(fit(mute(spr("clothes_pile"), 0.85, 0.95), w=64), (890, 650))
            place(fit(spr("plush_toy"), w=36), (930, 600), True)
            place(fit(spr("cassette_radio"), w=60), (680, 570), True)
        elif kind == "fit":
            poster("poster_tsf"); rug_out()
            place(fit(spr("exercise_mat"), h=150), (720, 588))
            _inpaint(im, BED_SHELF)
            place(_shelf(140), (645, 286))
            place(fit(spr("guitar"), h=120), (905, 600), True)
        if mir:
            im = mirror_img(im)
            if kind not in ("idol", "tsf", "gym", "picker", "fit"):  # (the F-22A poster kept: its lettering the right way round)
                pb = BED_POSTER
                im.paste(base.crop(pb), (X.MIRROR_X - pb[2], pb[1]))
        fn = os.path.join(out_dir, "bedroom_%02d.png" % (i + 1))
        im.convert("RGB").save(fn, optimize=True)
        made.append(fn)
    return made


# ------------------------------------------------------------------ the OFFICES corridor and the CLASSROOM (13)


def sign_plate(text, w, color, h=21):
    """A door sign in the quarters' style: a dark plate with a light rim, its lettering centred."""
    pl = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(pl)
    d.rectangle((0, 0, w - 1, h - 1), fill=(22, 26, 36, 255), outline=(10, 12, 18, 255))
    d.rectangle((1, 1, w - 2, h - 2), outline=(78, 88, 108, 255))
    d.line((2, h - 3, w - 3, h - 3), fill=(14, 16, 22, 255))
    t = plate_text(text, h - 9, color)
    if t.width > w - 6:
        t = t.resize((w - 6, t.height), Image.LANCZOS)
    pl.alpha_composite(t, ((w - t.width) // 2, (h - t.height) // 2))
    return pl


def offices():
    """13: the OFFICES corridor behind the hub's east door, in the quarters corridor's own art: its west end (the
    side door back to the LOUNGE, its plate swapped) and bays 01-02, then bay 08 and its east end, centred in the
    picture (X.OX). The bays: the CLASSROOM, a locked STORES, the C.O. OFFICE, each with its sign above the door,
    their numbers painted out; the south wall: a bench, a water cooler, the plant, a notice board."""
    q = orig("quarters")
    bg = q.getpixel((5, 5))
    im = Image.new("RGBA", q.size, bg)
    OX = X.OX
    im.paste(q.crop((0, 0, 426, 1024)), (OX, 0))
    im.paste(q.crop((1240, 0, 1536, 1024)), (426 + OX, 0))
    # the doors' numbers painted out (they're the offices' doors now)
    for qx in (190, 346, 1322):
        cx = qx + OX if qx < 426 else qx - 1240 + 426 + OX
        # (round 2: the leaf's plain metal over them, its own rows from just above the numbers, no panel seams copied)
        leaf = np.array(im.crop((cx - 18, 326, cx + 18, 352)).convert("RGB")).astype(np.float32)
        rows = np.median(leaf, axis=0, keepdims=True)
        fill = np.repeat(rows, 30, axis=0) + np.random.default_rng(qx).normal(0, 2.0, (30, 36, 1))
        im.paste(Image.fromarray(np.clip(fill, 0, 255).astype(np.uint8)).convert("RGBA"), (cx - 18, 249))
    # the signs over the doors
    for k, col in (("classroom", (160, 212, 255)), ("stores", (196, 200, 210)), ("office", (226, 176, 84))):
        cx = X.OFF_DOORS[k]
        text = {"classroom": "CLASSROOM", "stores": "STORES", "office": "C.O. OFFICE"}[k]
        pl = sign_plate(text, 80, col, 18)  # (above the door's status lamp, which sits on the frame's top)
        shadow(im, (cx - 40, 198, cx + 40, 216), 0.4, 2, (1, 2))
        im.alpha_composite(pl, (cx - 40, 198))
    # the west end's plate: LOUNGE (the quarters' east plate), the WASHROOM plate gone; the east end's plate gone
    # (the WASHROOM plate goes with GPT's door below: X.ODOOR_LOUNGE paint_out)
    ex = 1366 - 1240 + 426 + OX
    im.paste(im.crop((ex - 3, 515, ex + 80, 549)), (ex, 558))  # (the floor one tile above it, following its lane line's slant)
    # the south wall: the half-locker bank at the join out, floor and the bottom yellow line back
    j0, j1 = 363 + OX, 426 + OX + 6
    fl = im.copy()
    lattice_fill(fl, (j0 - 10, 700, j1 + 10, 862), im.crop((910, 700, 970, 862)), (910, 700))  # (the east end's floor strip, yellow line and wall foot)
    mk = Image.new("L", im.size, 0)
    ImageDraw.Draw(mk).rectangle((j0 - 3, 700, j1 + 3, 862), fill=255)
    im.paste(fl, (0, 0), mk.filter(ImageFilter.GaussianBlur(3)))
    wc = fit(spr("water_cooler"), h=X.OFF_COOLER[3])
    shadow(im, (X.OFF_COOLER[0], X.OFF_COOLER[1] + wc.height - 14, X.OFF_COOLER[0] + wc.width, X.OFF_COOLER[1] + wc.height), 0.45, 3, (2, 2))
    im.alpha_composite(wc, X.OFF_COOLER[:2])
    nb = fit(spr("notice_board"), w=X.OFF_BOARD[2])
    shadow(im, (X.OFF_BOARD[0], X.OFF_BOARD[1], X.OFF_BOARD[0] + nb.width, X.OFF_BOARD[1] + nb.height), 0.4, 3, (2, 3))
    im.alpha_composite(nb, X.OFF_BOARD[:2])
    gpt_wall_door(im, X.ODOOR_LOUNGE)  # round 2: GPT's side door, the corridor's own lean
    return wall_decor(im, "offices")


def classroom():
    """13: the CLASSROOM, in the briefing room's shell (its walls, lamps, plants, flag, lectern and screen frame; the
    room was always the base's lecture room): the floor cleared of the briefing's painted frame and emblem, the screen
    on standby (the game's big screen, LectureProjector, shows the lessons over it), two rows of two-student desks
    facing it, two computers on each side wall (the lobby build's CRT desk, a chair at each)."""
    b = Image.open(os.path.join(LA, "briefing.png")).convert("RGBA")
    im = b.copy()
    # the floor: clean tiles over the painted frame and emblem (inside the walls, clear of the plants and the lectern)
    # (round 2: one whole tile of the briefing floor, grid line to grid line (135 x 74, clear of its painted marks): the
    # 53 px sample before was smaller than a tile, so its bracket mark came out on every one)
    TB = (621, 648, 756, 722)
    tile = b.crop(TB)
    fl = im.copy()
    lattice_fill(fl, (290, 398, 1260, 856), tile, TB[:2])
    _relight(fl, (300, 398, 1250, 856), (1.0, 1.0, 1.0))  # (no-op: keeps the fill's own light)
    yy, xx = np.mgrid[0:fl.height, 0:fl.width]
    vig = 1.0 - 0.10 * np.clip(np.hypot((xx - 775) / 520.0, (yy - 620) / 300.0), 0, 1.6)  # (dimmer toward the walls)
    fa = np.array(fl.convert("RGB")).astype(np.float32) * vig[..., None]
    fl = Image.fromarray(np.clip(fa, 0, 255).astype(np.uint8)).convert("RGBA")
    mk = Image.new("L", im.size, 0)
    d = ImageDraw.Draw(mk)
    d.rectangle((296, 400, 1254, 852), fill=255)
    for r in ((1070, 380, 1205, 470), (255, 700, 362, 860), (1186, 700, 1290, 860), (360, 380, 430, 412)):  # (the lectern's foot, the plants, the flag's foot)
        d.rectangle(r, fill=0)
    im.paste(fl, (0, 0), mk.filter(ImageFilter.GaussianBlur(3)))
    # (round 2) what the clean floor left of the briefing's painted frame round the plants and the lectern: out
    import cv2
    a = np.array(im.convert("RGB"))
    ai = a.astype(np.int16)
    yel = ((ai[..., 0] > 110) & (ai[..., 0] - ai[..., 2] > 40)).astype(np.uint8)
    keep = np.zeros_like(yel)
    keep[395:860, 290:1262] = 1
    for x0, y0, x1, y1 in ((1070, 300, 1205, 466), (355, 370, 435, 414), (262, 784, 340, 862), (1200, 784, 1284, 862)):
        keep[y0:y1, x0:x1] = 0  # (the lectern's, the flag's foot and the plant pots' own gold)
    yel = cv2.dilate(yel * keep, np.ones((5, 5), np.uint8))
    a = cv2.inpaint(a, yel * 255, 4, cv2.INPAINT_TELEA).astype(np.float32)
    a += (yel[..., None] > 0) * np.random.default_rng(9).normal(0, 2.5, a.shape[:2])[..., None]
    im = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8)).convert("RGBA")
    # the screen on standby (the projector draws over it in the game)
    sc = fit(spr("briefing_screen"), w=598)
    im.alpha_composite(sc.resize((598, 250), Image.LANCZOS), (470, 96))
    # the desks
    dk = fit(spr("class_desk"), w=X.CLASS_DESK[0])
    for x, y in X.CLASS_DESKS:
        shadow(im, (x + 4, y + 8, x + dk.width - 2, y + 58), 0.4, 3, (2, 4))
        im.alpha_composite(dk, (x, y))
    # the computers on the side walls, a chair at each
    pc = fit(spr("computer_desk"), h=X.CLASS_PC[1])
    ch = fit(spr("chair"), w=38)
    for (x, y), side in X.CLASS_PCS:
        p_ = pc if side == "w" else ImageOps.mirror(pc)
        shadow(im, (x, y + 4, x + p_.width, y + p_.height), 0.45, 3, (3 if side == "w" else -3, 3))
        im.alpha_composite(p_, (x, y))
        c = ch.rotate(-90 if side == "w" else 90, expand=True)  # (its back away from the desk)
        cx = x + X.CLASS_PC[0] + 8 if side == "w" else x - 8 - c.width
        im.alpha_composite(c, (cx, y + (X.CLASS_PC[1] - c.height) // 2))
    return wall_decor(im, "classroom")


# ------------------------------------------------------------------ the hangar (9, 10)


def hangar():
    """10: the low partition across the hangar's south part gone (its two runs either side of the LOUNGE stairs and
    their end posts): the hangar's floor laid where it stood, its light carried down from the floor north of it to the
    floor south of it, the wall's shadow lifted. The stairs' two lit posts stay (the stair head). What stood against
    its south face (the crates, the workbench, the plants) stands on the open floor.
    9: the TSF terminal on its own free-standing desk (the lobby build's terminal desk) on the open floor east of the
    stair head, its screen to the room: walked up to from the south, nothing in the way."""
    import cv2
    h = orig("hangar")
    src = h.copy()
    o = np.array(src.convert("RGB")).astype(np.float32)
    runs = [(270, 632), (902, 1290)]  # (between its end posts and the stair head's posts: the end posts stay, as bollards)
    # what stood against it, kept: [x0, x1, top y] (the plants' leaves reach higher than the crates' lids)
    items = [(254, 304, 806), (310, 360, 833), (362, 384, 832), (388, 480, 832), (498, 545, 832), (548, 580, 836), (582, 624, 836),
             (906, 1150, 832), (1150, 1220, 832), (1222, 1270, 806)]
    mask = np.zeros(o.shape[:2], np.uint8)
    for x0, x1 in runs:
        mask[740:856, x0:x1] = 1  # (its top (and the dark line along it), its south face and the foot of its shadow)
    for x0, x1, top in items:
        mask[top:856, x0:x1] = 0
    # its two end posts too (left standing they read as a broken-off wall: nothing blocks there)
    ENDS = [(212, 272, 752, 932), (1262, 1334, 760, 920)]
    for x0, x1, y0, y1 in ENDS:
        mask[y0:y1, x0:x1] = 1
    for x0, x1, top in items:
        mask[top:932, x0:x1] = 0  # (the things that stood by them stay whole)
    # and the wall's face behind the two plants' leaves (dark slate, never the leaves' green)
    lum0 = o.mean(axis=2)
    for x0, x1, top in (items[0], items[-1]):
        reg = o[top:850, x0:x1]
        wall = (lum0[top:850, x0:x1] < 62) & (reg.max(axis=2) - reg.min(axis=2) < 22) & (reg[..., 1] <= reg[..., 2] + 4)
        mask[top:850, x0:x1][wall] = 1
    # the floor's broad light across the gap: the bare floor round it (not the crates, the stripes, the wall), blurred
    # wide and normalised (no seam, no ledge, no smudge of the things nearby)
    lum = o.mean(axis=2)
    sat = o.max(axis=2) - o.min(axis=2)
    w = ((lum > 80) & (lum < 150) & (sat < 40) & (mask == 0)).astype(np.float32)
    w[:600] = 0  # (the bay's own floor north of the stand-clear line is lit differently)
    sig = 28
    num = cv2.GaussianBlur(o * w[..., None], (0, 0), sig)
    den = cv2.GaussianBlur(w, (0, 0), sig)[..., None]
    light = num / np.maximum(den, 1e-3)
    # (the gap itself takes the open floor's light north of it, per column: the things standing south of it shade the
    # floor there, and blended in that read as a dark band)
    from scipy.ndimage import median_filter
    north = np.percentile(o[650:746], 60, axis=0)  # (the floor above it, per column: its lit floor, not the crates)
    north = median_filter(north, size=(241, 1), mode="nearest")  # (across the columns: a crate or its shadow doesn't count)
    north = cv2.GaussianBlur(north[None], (0, 0), 12)[0]
    t = np.clip((np.arange(o.shape[0]) - 836) / 40.0, 0, 1)[:, None, None]  # (north light down the gap, the full blend by y 876)
    light = light * t + north[None] * (1 - t)
    # the floor's detail (its tile grid, scuffs): a clean patch of it, two tiles by two (33 x 42 px each, open floor
    # west of the emblem), its light taken out, laid on the hangar's own grid lines
    H0, H1 = 740, 856
    patch = o[660:744, 611:677]
    detail = patch - cv2.GaussianBlur(patch, (0, 0), 8)
    ys = (np.arange(o.shape[0]) - 660) % patch.shape[0]
    xs = (np.arange(o.shape[1]) - 611) % patch.shape[1]
    tiled = detail[ys[:, None], xs[None, :]]
    H1 = 932
    floor = np.clip(light + tiled, 0, 255)
    # the lane lines that ran up to its end posts carried on down to the floor's own line south of it (they ended at
    # a wall; with the wall gone they run on, as the lines round the stairs do): each line's own pixels from just above
    for x0, x1, y1 in ((214, 268, 916), (1268, 1318, 916)):
        src_row = o[732:738, x0:x1].mean(axis=0)
        yel = (src_row[:, 0] - src_row[:, 2] > 50)
        for y in range(740, y1):
            row = floor[y, x0:x1]
            row[yel] = src_row[yel]
    m = cv2.GaussianBlur(mask.astype(np.float32), (0, 0), 1.2)[..., None]
    # (the light only, carried a little above it too, so its top edge doesn't show: the floor there keeps its own grid)
    lm2 = np.zeros(o.shape[:2], np.float32)
    for x0, x1 in runs:
        lm2[708:740, x0:x1] = np.linspace(0, 1, 32)[:, None]
    lm2 = cv2.GaussianBlur(lm2, (0, 0), 3)[..., None]
    o = o - cv2.GaussianBlur(o, (0, 0), 10) * lm2 + light * lm2
    out = o * (1 - m) + floor * m
    h = Image.fromarray(np.clip(out, 0, 255).astype(np.uint8)).convert("RGBA")
    # 9: the terminal's desk (the console itself is the game's TsfConsole, set on it)
    x, y, w, hh = X.HANGAR_TERMINAL
    dk = fit(spr("terminal_desk"), w=w)
    shadow(h, (x + 2, y + 6, x + w, y + dk.height + 2), 0.5, 4, (2, 4))
    h.alpha_composite(dk, (x, y))
    return wall_decor(h, "hangar")


# ------------------------------------------------------------------ round 2: wall decoration (decor only: no layout)

# [room, sprite, top-left, height]: flat things on the back (north) walls, made once in hub.png's style, clear of the
# doors, signs, lamps and interactables (tools/lobby_art_src/sprites.py); never on a south wall
WALL_DECOR = {
    "hub": [("poster_propaganda", (614, 82), 46), ("wall_clock", (1135, 84), 32), ("duty_roster", (142, 264), 52),
            ("poster_recruit", (196, 262), 56)],
    "quarters": [("poster_tsf", (601, 214), 40), ("poster_idol", (926, 214), 40), ("duty_roster", (1249, 214), 40)],
    "offices": [("safety_sign", (683, 214), 38), ("crest_plaque", (842, 214), 36)],
    "classroom": [("crest_plaque", (300, 104), 40), ("poster_propaganda", (1110, 110), 66), ("wall_clock", (1182, 118), 34)],
    "hangar": [("duty_roster", (270, 66), 44), ("safety_sign", (1222, 66), 44)],
    "washroom": [("wall_clock", (766, 180), 28)],
}


def wall_decor(im, room):
    for name, (x, y), h in WALL_DECOR.get(room, []):
        sp = fit(mute(spr(name), 0.85, 0.92), h=h)
        shadow(im, (x, y, x + sp.width, y + sp.height), 0.35, 1.5, (1, 2))
        im.alpha_composite(sp, (x, y))
    return im


def washroom():
    """Round 2: the washroom's own picture, its wall decoration added (assets/lounge/washroom.png, from its _orig)."""
    return wall_decor(orig("washroom"), "washroom")


# ------------------------------------------------------------------ round 2: the side-wall doors


FRAME_C = (30, 34, 46)
STEEL_C = (86, 96, 116)
LIT_C = (140, 151, 171)
YELLOW_C = (204, 160, 74)


def wall_door(im, room_side, plate=None, plate_at=None):
    """A door through a side (east / west) wall, seen from above as the GPT reference sheet draws it (round 2, the
    Developer: "you keep making it face the player"; docs/gpt/images/hub-side-wall-door-reference-20261017012521.png):
    the wall a band seen from above, the door cut through it. Only the leaves' narrow top edges and thickness show,
    running north-south in the wall's room-side rail and meeting at a centre seam, in a frame seen from above with a
    stepped block at each end (the pockets they slide into). A riveted threshold plate on the floor side; the status
    lamp's housing in the wall top below the door; the sign a horizontal plate on the wall top above, overhanging the
    floor. Numbers: X.SIDE_DOOR (the band and the door), the leaves = X.side_door_face (what LoungeDoor "wall" slides).
    No door face, emblem or handles."""
    D = X.SIDE_DOOR
    bx0, bx1, y0, y1 = D["band_x0"], D["band_x1"], D["y0"], D["y1"]
    lx, ly, lw, lh = X.side_door_face(room_side)
    d = ImageDraw.Draw(im)
    OUT, DARK, SLATE, LIT, EDGE = (12, 14, 20, 255), (24, 28, 38, 255), (54, 60, 78, 255), (104, 112, 132, 255), (140, 146, 160, 255)
    # the slot through the band's room-side rail: a dark frame, the cap narrowed beside it
    d.rectangle((lx - 3, y0, lx + lw + 2, y1), fill=OUT)
    d.rectangle((lx - 2, y0 + 1, lx + lw + 1, y1 - 1), fill=DARK)
    # the leaves: two slabs meeting at the centre seam, seen from above (their top edge lit, their thickness the room side)
    mid = ly + lh // 2
    for t0, t1 in ((ly, mid - 1), (mid + 1, ly + lh - 1)):
        d.rectangle((lx, t0, lx + lw - 1, t1), fill=SLATE)
        d.rectangle((lx, t0, lx + 1, t1), fill=LIT)  # the top edge's lit side
        d.rectangle((lx + lw - 4, t0, lx + lw - 1, t1), fill=(38, 43, 57, 255))  # its thickness, to the room
        d.line((lx + lw - 5, t0, lx + lw - 5, t1), fill=(70, 78, 98, 255))
        d.line((lx, t0, lx + lw - 1, t0), fill=EDGE)
        d.line((lx + 3, t0 + 4, lx + 3, t1 - 4), fill=(150, 112, 52, 255))  # a worn amber guide line along its top
    d.line((lx - 2, mid, lx + lw + 1, mid), fill=OUT)  # the seam
    # the pockets: a stepped frame block at each end, flush in the band
    for py0, py1 in ((y0 - 6, y0 + 3), (y1 - 3, y1 + 6)):
        d.rectangle((bx0 + 6, py0, bx1, py1), fill=OUT)
        d.rectangle((bx0 + 7, py0 + 1, bx1 - 1, py1 - 1), fill=(70, 78, 96, 255))
        d.line((bx0 + 7, py0 + 1, bx1 - 1, py0 + 1), fill=EDGE)
        d.line((bx0 + 7, py1 - 1, bx1 - 1, py1 - 1), fill=(40, 44, 58, 255))
    # the lamp's housing in the wall top below the door (the lamp itself is the game's)
    hx = (bx0 + bx1) // 2
    d.rectangle((hx - 8, y1 + 9, hx + 8, y1 + 21), fill=OUT)
    d.rectangle((hx - 7, y1 + 10, hx + 7, y1 + 20), fill=(46, 50, 64, 255))
    # the riveted threshold plate on the floor side
    tx0 = bx1 + 1 if room_side > 0 else bx0 - 15
    pr = (tx0, ly + 2, tx0 + 14, ly + lh - 3)
    shadow(im, pr, 0.4, 2, (2, 2))
    d.rectangle(pr, fill=(30, 34, 44, 255))
    d.rectangle((pr[0] + 1, pr[1] + 1, pr[2] - 1, pr[3] - 1), fill=(96, 102, 116, 255))
    d.line((pr[0] + 1, pr[1] + 1, pr[2] - 1, pr[1] + 1), fill=(150, 156, 168, 255))
    d.line((pr[0] + 1, pr[3] - 1, pr[2] - 1, pr[3] - 1), fill=(62, 66, 78, 255))
    for ry in (pr[1] + 6, (pr[1] + pr[3]) // 2, pr[3] - 6):
        for rx in (pr[0] + 4, pr[2] - 4):
            d.point((rx + 1, ry + 1), fill=(40, 44, 54, 255))
            d.point((rx, ry), fill=(176, 180, 190, 255))
    if plate is not None:
        shadow(im, (plate_at[0], plate_at[1], plate_at[0] + plate.width, plate_at[1] + plate.height), 0.45, 2, (1, 3))
        im.alpha_composite(plate, plate_at)


def lane_jog(im, src, x_line, y0, y1, out_x, room_side=+1):
    """The yellow lane line along the wall jogs out round the threshold plate: its pixels in-painted away over the
    door's length, then drawn again (the line's own colour) stepping out to out_x on 45-degree jogs and back."""
    import cv2
    box = (x_line - 10, y0 - 20, out_x + 14, y1 + 20)
    a = np.array(im.crop(box).convert("RGB"))
    ai = a.astype(np.int16)
    yel = ((ai[..., 0] - ai[..., 2] > 45) & (ai[..., 0] > 120)).astype(np.uint8)
    col = np.median(a[yel > 0].reshape(-1, 3), axis=0) if yel.sum() else np.array([190, 150, 70])
    yel = cv2.dilate(yel, np.ones((3, 3), np.uint8))
    a = cv2.inpaint(a, yel * 255, 4, cv2.INPAINT_TELEA)
    im.paste(Image.fromarray(a).convert("RGBA"), box[:2])
    d = ImageDraw.Draw(im)
    c = tuple(int(v) for v in col) + (235,)
    w = 8
    j = out_x - x_line
    pts = [(x_line, y0 - 20), (x_line, y0 - 4 - j), (out_x, y0 - 4), (out_x, y1 + 4), (x_line, y1 + 4 + j), (x_line, y1 + 20)]
    d.line(pts, fill=c, width=w, joint="curve")


def sofa_corner_shift(hub, src):
    """Round 2: the sofa corner (its mat, sofa, coffee table and armchair) one floor tile (X.SOFA_DX = 33 px) east, so
    the lane from the QUARTERS door to the sofa is 84 px or more; the floor where it was, the hub's own tiles."""
    dx = X.SOFA_DX
    box = (140, 545, 470, 796)
    piece = src.crop(box)
    hub.paste(piece, (box[0] + dx, box[1]))
    fl = hub.copy()
    lattice_fill(fl, (box[0], box[1], box[0] + dx, box[3]), src.crop(FLOOR_TILE), FLOOR_TILE[:2])
    hub.paste(fl.crop((box[0], box[1], box[0] + dx, box[3])), box[:2])


# GPT's side-wall door sheet (art-inbox/hub-side-wall-door-reference-20261017012521.png, the Developer: "use gpts style
# version"), kept as orig/side_door_ref.png. Its panels: WEST WALL - CLOSED, WEST WALL - OPEN (481 px east of it), EAST
# WALL - CLOSED. Prototype 6 (the Developer: "the wall you are placing it on IS NOT straight, its in perspective
# converging at the top of the screen"): GPT drew its wall leaning, -0.062 px across per px down (outer edge x 217 at
# y 130, 173 at y 840); the hub's west wall leans the same, -0.060 (hub_orig: x 64 at y 480, 46 at y 780). So the
# panel is used AS DRAWN, not straightened: the door, its seam, frames, pockets, plate and the lane line's jog all lean
# with the wall. Its band (outer edge to the floor, about 160 px) is the hub's (about 53 px): an exact 3x box shrink.
REF_OPEN_DX = 481
REF_BOX = (160, 380, 430, 950)  # the door's construction on the closed panel and the plain wall below it (270 x 570 -> 90 x 190)
REF_PLATE = (226, 316, 408, 374)  # the QUARTERS plate (WEST WALL - CLOSED)


def _ref_edge(y):
    return 217 + (173 - 217) / (840 - 130) * (y - 130)  # the sheet's outer wall edge at row y


def _lean_wall_below(hub, spec):
    """The tidy below the door: the old wall clutter between the door's lamp and the next wall feature becomes GPT's
    plain wall band (and its lane line) carried on down, each row taken from a clean band of rows under the lamp and
    shifted along the wall's lean, so it runs on at the same angle. spec: [x0, x1, src_y0, src_y1, y0, y1, lean]."""
    x0, x1, sy0, sy1, y0, y1, lean = spec
    a = np.array(hub.convert("RGB")).astype(np.float32)
    src = a[sy0:sy1, :].copy()
    n = sy1 - sy0
    for y in range(y0, y1):
        r = src[(y - y0) % n]
        sh = int(round(lean * (y - sy0)))  # (x moves this much by the time the wall gets here)
        row = np.roll(r, sh, axis=0)
        t = np.clip(min(y - y0, y1 - 1 - y) / 6.0, 0, 1)  # (blended in at both ends)
        a[y, x0:x1] = a[y, x0:x1] * (1 - t) + row[x0:x1] * t
    hub.paste(Image.fromarray(np.clip(a, 0, 255).astype(np.uint8)).convert("RGBA"), (0, 0))


REF_PLATE_E = (1129, 316, 1311, 374)  # the C.O. OFFICE plate (EAST WALL - CLOSED): re-lettered for other doors
REF_EAST = 1537  # the sheet's east panel is the west one mirrored about x 768.5 (its wall edge 1320 at y 130 <-> 217)


def _gpt_door_sprite(ref, side, state, target, keep_lane=True):
    """One side-wall door, GPT's art at the hub's scale (90 x 190): the sheet's west panel's door section (closed or open)
    or the east panel's (closed; its open state is the west open one mirrored), leaning as GPT drew it; the void and the
    plain floor dropped (wall, door, plate and lane line kept), colour 70% of the way to `target` (the room's wall band),
    shrunk exactly 3x (box, premultiplied). An east door is built in the west frame (its crop mirrored) and mirrored
    back."""
    import cv2
    x0, y0, x1, y1 = REF_BOX
    H, W = y1 - y0, x1 - x0
    if side == "w":
        arr = ref[y0:y1, x0 + (REF_OPEN_DX if state == "open" else 0):x1 + (REF_OPEN_DX if state == "open" else 0)]
    elif state == "open":
        arr = ref[y0:y1, x0 + REF_OPEN_DX:x1 + REF_OPEN_DX]  # (no east open panel: the west one, mirrored below)
    else:
        arr = ref[y0:y1, REF_EAST - x1:REF_EAST - x0][:, ::-1]  # (the east panel, mirrored into the west frame)
    yy, xx = np.mgrid[y0:y1, x0:x1]
    edge = _ref_edge(yy)
    keep = (xx >= edge - 3).astype(np.float32)
    bound = np.where((yy >= 395) & (yy <= 700), 408, 352)
    keep *= (xx <= bound)
    yel = (arr[..., 0] - arr[..., 2] > 50) & (arr[..., 0] > 120)
    if keep_lane:
        keep[yel & (xx >= edge)] = 1.0
    else:
        keep[yel & (xx > edge + 150)] = 0.0  # (the corridor's own lane line stays)
    band = arr[(xx >= edge) & (xx <= edge + 150)]
    m0, s0 = band.mean(axis=0), band.std(axis=0) + 1e-3
    m1, s1 = target.reshape(-1, 3).mean(axis=0), target.reshape(-1, 3).std(axis=0) + 1e-3
    col = arr * 0.3 + np.clip((arr - m0) / s0 * s1 + m1, 0, 255) * 0.7
    col = np.where(yel[..., None], arr * 0.85, col)
    pm = np.dstack([np.clip(col, 0, 255), keep * 255]).astype(np.float32)
    pm[..., :3] *= pm[..., 3:4] / 255.0
    small = cv2.resize(pm, (W // 3, H // 3), interpolation=cv2.INTER_AREA)
    a = small[..., 3:4]
    small[..., :3] = np.where(a > 0, small[..., :3] * 255.0 / np.maximum(a, 1e-3), 0)
    al = small[..., 3]
    al = np.where(al > 150, 255, np.where(al < 60, 0, al))
    ramp = np.clip(np.minimum(np.arange(H // 3), H // 3 - 1 - np.arange(H // 3)) / 5.0, 0, 1)[:, None]
    small[..., 3] = al * ramp
    im = Image.fromarray(np.clip(small, 0, 255).astype(np.uint8), "RGBA")
    return ImageOps.mirror(im) if side == "e" else im


def _shear(im, k):
    """Shear a sprite along a wall that leans k px across per px down more than GPT's: each row moved round(k * row)."""
    if abs(k) < 1e-4:
        return im
    a = np.array(im)
    n = a.shape[0]
    pad = int(np.ceil(abs(k) * n)) + 1
    out = np.zeros((n, a.shape[1] + 2 * pad, 4), np.uint8)
    for r in range(n):
        sh = int(round(k * r))
        out[r, pad + sh:pad + sh + a.shape[1]] = a[r]
    return Image.fromarray(out, "RGBA").crop((pad, 0, pad + a.shape[1], n)) if pad == 0 else Image.fromarray(out[:, pad:pad + a.shape[1]], "RGBA")


def _plate(ref, text, w):
    """A door sign: GPT's QUARTERS plate as is (text None), or GPT's C.O. OFFICE plate with its letters painted out and
    `text` set in its gold, the plate scaled to `w` px."""
    if text is None:
        pl = Image.fromarray(ref[REF_PLATE[1]:REF_PLATE[3], REF_PLATE[0]:REF_PLATE[2]].astype(np.uint8)).convert("RGBA")
    else:
        x0, y0, x1, y1 = REF_PLATE_E
        a = ref[y0:y1, x0:x1].copy()
        inner = a[14:-14, 14:-14]
        med = np.median(inner.reshape(-1, 3), axis=0)
        a[12:-12, 12:-12] = med  # (its letters out: the plate's own face)
        pl = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8)).convert("RGBA")
        t = plate_text(text, 26, (222, 170, 80))
        if t.width > pl.width - 30:
            t = t.resize((pl.width - 30, int(t.height * (pl.width - 30) / t.width)), Image.LANCZOS)
        pl.alpha_composite(t, ((pl.width - t.width) // 2, (pl.height - t.height) // 2))
    return pl.resize((w, int(round(pl.height * w / pl.width))), Image.LANCZOS)


def gpt_wall_door(im, G):
    """A side-wall door from GPT's sheet into room picture `im` (spec G, tools/lobby_hub_export.py): G["side"] w / e,
    G["at"] the sprite's top-left, G["target"] the room's wall band (colour), G["lean"] the room wall's lean (px across
    per px down; GPT's is -0.062 west, +0.063 east: any difference is sheared in, never straightened), G["lane"] the
    room's own lane line along the wall to paint out under it (or None), G["plate"] [x, y, w] and G["text"],
    G["open_name"] the open sprite's file (hub_props/)."""
    import cv2
    ref = np.array(Image.open(os.path.join(ORIG, "side_door_ref.png")).convert("RGB")).astype(np.float32)
    tb = G["target"]
    target = np.array(im.crop(tuple(tb)).convert("RGB")).astype(np.float32)
    k = G["lean"] - (-0.062 if G["side"] == "w" else 0.063)
    kl = G.get("keep_lane", True)
    closed = _shear(_gpt_door_sprite(ref, G["side"], "closed", target, kl), k)
    opened = _shear(_gpt_door_sprite(ref, G["side"], "open", target, kl), k)
    for box in G.get("paint_out", []):  # (the old door's floating plate: the floor (and lane line) from just below it)
        bx0, by0, bx1, by1 = box
        h_ = by1 - by0
        piece = im.crop((bx0, by1 + 4, bx1, by1 + 4 + h_))
        mm = np.ones((h_, bx1 - bx0), np.float32)
        for e in range(3):
            mm[e, :] *= (e + 1) / 4; mm[-1 - e, :] *= (e + 1) / 4; mm[:, e] *= (e + 1) / 4; mm[:, -1 - e] *= (e + 1) / 4
        im.paste(piece, (bx0, by0), Image.fromarray((mm * 255).astype(np.uint8)))
    hx, hy = G["at"]
    if G.get("lane") is not None:
        box = tuple(G["lane"])
        a = np.array(im.crop(box).convert("RGB"))
        ai = a.astype(np.int16)
        yl = ((ai[..., 0] - ai[..., 2] > 45) & (ai[..., 0] > 120)).astype(np.uint8)
        yl = cv2.dilate(yl, np.ones((3, 3), np.uint8))
        im.paste(Image.fromarray(cv2.inpaint(a, yl * 255, 4, cv2.INPAINT_TELEA)).convert("RGBA"), box[:2])
    if G.get("floor_fix") is not None:
        fx0, fy0, fx1, fy1 = G["floor_fix"]
        fdx = 33 if G["side"] == "w" else -33  # (one floor tile away from the wall)
        fl = im.crop((fx0 + fdx, fy0, fx1 + fdx, fy1))
        mm = np.ones((fy1 - fy0, fx1 - fx0), np.float32)
        mm[:4] *= np.linspace(0, 1, 4)[:, None]
        mm[-4:] *= np.linspace(1, 0, 4)[:, None]
        if G["side"] == "w":
            mm[:, -4:] *= np.linspace(1, 0, 4)[None, :]
        else:
            mm[:, :4] *= np.linspace(0, 1, 4)[None, :]
        im.paste(fl, (fx0, fy0), Image.fromarray((mm * 255).astype(np.uint8)))
    im.alpha_composite(closed, (hx, hy))
    if G.get("below") is not None:
        _lean_wall_below(im, G["below"])
    os.makedirs(PROPS, exist_ok=True)
    opened.save(os.path.join(PROPS, G["open_name"]), optimize=True)
    pl = _plate(ref, G.get("text"), G["plate"][2])
    shadow(im, (G["plate"][0], G["plate"][1], G["plate"][0] + pl.width, G["plate"][1] + pl.height), 0.45, 2, (1, 3))
    im.alpha_composite(pl, G["plate"][:2])


def gpt_side_door(hub, src):
    """The QUARTERS door (approved: prototype 6, the tidy; the Developer: "DONT CHANGE THAT ANGLE"): gpt_wall_door on the
    hub's west wall, X.GPT_DOOR."""
    gpt_wall_door(hub, X.GPT_DOOR)


# Prototype 5 (the coordinator's plan, the Developer's yes): GPT painted the door INTO the hub's own art at the hub's
# scale. The canvas was this hub (the alcove done, no door) cropped at x 0..256, y 420..804 and enlarged 4x
# nearest-neighbour; GPT edited it in place after the sheet's construction (prompts: tools/lobby_art_src/prompts/
# hub_door/; the first try drifted, no leaves, the sign over the void: re-requested; the open state edited from the
# accepted closed one). Kept as orig/quarters_door_gpt_{closed,open}_4x.png. Shrunk 4x by box filter: the hub's native
# detail. Only the door's region goes in (QD_REGION, crop px), its edges feathered; the smudge above the sign too.
QD_CANVAS = (0, 420)  # the canvas crop's top-left on the hub
QD_REGION = (62, 96, 140, 284)  # (x0, y0, x1, y1) in the 1x crop: the door, sign, plate and lamp
QD_SMUDGE = (93, 36, 130, 96)  # the clean wall and floor GPT painted where the plant's paint-out smudged


def _gpt_door_1x(name):
    im = Image.open(os.path.join(ORIG, "quarters_door_gpt_%s_4x.png" % name)).convert("RGB")
    return im.resize((im.width // 4, im.height // 4), Image.BOX)


def gpt_door_native(hub):
    import cv2
    closed, opened = _gpt_door_1x("closed"), _gpt_door_1x("open")
    ox, oy = QD_CANVAS
    for reg, pad in ((QD_SMUDGE, 3),):  # (prototype 6: the door is the sheet's, leaning; only the smudge patch from here)
        x0, y0, x1, y1 = reg
        piece = closed.crop(reg).convert("RGBA")
        m = np.zeros((y1 - y0, x1 - x0), np.float32)
        m[pad:-pad, pad:-pad] = 1.0
        m = cv2.GaussianBlur(m, (0, 0), pad * 0.6)
        m = np.maximum(m, (cv2.GaussianBlur(np.ones_like(m), (0, 0), 1) * 0))
        if reg == QD_REGION:  # (its west edge is the dark void: no feather there)
            m[:, :pad + 1] = np.maximum(m[:, :pad + 1], m[:, pad + 1:pad + 2])
        piece.putalpha(Image.fromarray((m * 255).astype(np.uint8)))
        hub.alpha_composite(piece, (ox + x0, oy + y0))


def quarters_door(hub, src):
    """Round 2 (the Developer: "the doors on left and right walls", then "use gpts style version"): the QUARTERS door
    off its south-facing alcove and onto the hub's WEST wall, GPT's own door (gpt_side_door). The alcove kept as an
    alcove (hub_orig's), its door, frame, plate, keypad and threshold painted over as the lit face, with something useful
    in it: the duty roster on its back wall, a bench at its foot."""
    a = np.array(src.convert("RGB")).astype(np.float32)
    rng = np.random.default_rng(31)
    lit = np.median(a[362:470, 101:109], axis=1)  # (the face west of the door, lit by its lamp)
    for y in range(362, 506):
        row = lit[min(y, 469) - 362] if y < 478 else np.median(a[y, 263:269], axis=0)
        fall = np.linspace(1.0, 0.86, 263 - 131)[:, None]  # (a little darker away from the lamp)
        a[y, 131:263] = row * fall + rng.normal(0, 1.5, (132, 1))
    fl = a[505:522, 132:152]
    for x in range(152, 272, 20):
        a[505:522, x:x + 20] = fl[:, :min(20, 272 - x)]
    a[604:648, 74:110] = a[650:694, 74:110]  # (the west wall's sconce where the door goes: the wall from below it)
    import cv2  # (the west wall's plant where the sign goes: in-painted away; a plant in the alcove instead)
    pm = np.zeros(a.shape[:2], np.uint8)
    pm[460:534, 94:136] = 255
    a = cv2.inpaint(np.clip(a, 0, 255).astype(np.uint8), pm, 6, cv2.INPAINT_TELEA).astype(np.float32)
    out = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8)).convert("RGBA")
    for box in ((126, 360, 272, 522), (74, 604, 110, 648), (94, 460, 136, 534)):
        hub.paste(out.crop(box), box[:2])
    dr = fit(mute(spr("duty_roster"), 0.85, 0.92), h=56)  # on the alcove's back wall
    shadow(hub, (176, 392, 176 + dr.width, 392 + dr.height), 0.35, 1.5, (1, 2))
    hub.alpha_composite(dr, (176, 392))
    bn = fit(spr("bench4"), w=96)  # a bench at its foot
    shadow(hub, (146, 494, 146 + bn.width, 500), 0.45, 3, (1, 3))
    hub.alpha_composite(bn, (146, 500 - bn.height))
    pl = fit(spr("plant"), h=58)
    shadow(hub, (232, 488, 232 + pl.width, 502), 0.45, 3, (2, 2))
    hub.alpha_composite(pl, (232, 444))
    gpt_door_native(hub)
    gpt_side_door(hub, src)


def gpt_patch(im, name, origin, regions, open_region=None, open_name=None, pad=3, shear=0.0):
    """GPT's edit of a 4x nearest-neighbour hub crop (kept as orig/<name>_closed_4x.png and, for a door,
    orig/<name>_open_4x.png), shrunk 4x by box filter (the hub's own detail), pasted back only in `regions` (crop px),
    feathered `pad` px; `open_region` of the open edit saved as hub_props/<open_name> (the game crossfades it in)."""
    import cv2
    cl4 = Image.open(os.path.join(ORIG, name + "_closed_4x.png")).convert("RGB")
    cl = cl4.resize((cl4.width // 4, cl4.height // 4), Image.BOX)
    ox, oy = origin
    for r in regions:
        x0, y0, x1, y1 = r
        if shear:  # (GPT drew it upright: leaned to the wall at 4x, x += shear * (y - top), then shrunk: a clean slant)
            a4 = np.array(cl4.crop((x0 * 4, y0 * 4, x1 * 4, y1 * 4)))
            M = np.float32([[1, shear, 0], [0, 1, 0]])
            a4 = cv2.warpAffine(a4, M, (a4.shape[1], a4.shape[0]), flags=cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE)
            piece = Image.fromarray(a4).resize((x1 - x0, y1 - y0), Image.BOX).convert("RGBA")
        else:
            piece = cl.crop(r).convert("RGBA")
        m = np.zeros((y1 - y0, x1 - x0), np.float32)
        m[pad:-pad, pad:-pad] = 1.0
        m = cv2.GaussianBlur(m, (0, 0), pad * 0.6)
        piece.putalpha(Image.fromarray((m * 255).astype(np.uint8)))

        im.alpha_composite(piece, (ox + x0, oy + y0))
    if open_region is not None:
        op = Image.open(os.path.join(ORIG, name + "_open_4x.png")).convert("RGB")
        op = op.resize((op.width // 4, op.height // 4), Image.BOX).crop(open_region).convert("RGBA")
        a = np.ones((op.height, op.width), np.float32)
        a[:4] = np.linspace(0, 1, 4)[:, None]
        a[-4:] = np.linspace(1, 0, 4)[:, None]
        op.putalpha(Image.fromarray((a * 255).astype(np.uint8)))
        os.makedirs(PROPS, exist_ok=True)
        op.save(os.path.join(PROPS, open_name), optimize=True)


def offices_door(hub, src):
    """Round 2 (the Developer: "the offices door and that corner in general is very garbled, get GPT to fix and
    rebuild"): the hub's east corner rebuilt by GPT on a 4x canvas of this hub (x 1236..1492, y 330..714), edited in
    place after the sheet's EAST WALL - CLOSED (prompts: tools/lobby_art_src/prompts/hub_door/offices/; the first try
    drifted (the wall widened, the floor, pool table and plant redrawn, the sign tiny) and was re-requested with edit
    boxes), the open state an edit of the accepted closed one. Pasted: the old front-facing alcove (now a lamp-lit
    recess with a bench) and the east wall with the OFFICES door, following the wall's lean (X.ODOOR_GPT)."""
    G = X.ODOOR_GPT
    gpt_patch(hub, "offices_corner_gpt", G["canvas"], G["regions"], G["open_region"], "side_door_offices_open.png")


def build_hub():
    src = orig("hub")
    hub = src.copy()
    fronts = mess_table(hub, src, None)
    ne_nook(hub, src)
    gpt_patch(hub, "pool_gpt", X.POOL_GPT["canvas"], [X.POOL_GPT["region"]], pad=4)  # round 2: GPT's table, a little bigger
    insignia(hub)
    offices_sign(hub, src)
    hall_plate(hub, src)
    sofa_corner_shift(hub, src)
    quarters_door(hub, src)
    offices_door(hub, src)
    gpt_patch(hub, "tv_gpt", X.TV_GPT["canvas"], [X.TV_GPT["region"]], pad=3, shear=X.TV_GPT["lean"])  # round 2: GPT's TV, on the wall's lean
    wall_decor(hub, "hub")
    return hub, fronts


def main():
    os.makedirs(PROPS, exist_ok=True)
    print("hub_props:", ", ".join("%s %dx%d" % (k, v.width, v.height) for k, v in hub_props().items()))
    hub, fronts = build_hub()
    hub.convert("RGB").save(os.path.join(LA, "hub.png"), optimize=True)
    fronts.save(os.path.join(LA, "hub_fronts.png"), optimize=True)
    print("hub.png, hub_fronts.png")
    quarters().convert("RGB").save(os.path.join(LA, "quarters.png"), optimize=True)
    print("quarters.png")
    print("bedrooms:", len(bedrooms()))
    offices().convert("RGB").save(os.path.join(LA, "hub_offices.png"), optimize=True)
    classroom().convert("RGB").save(os.path.join(LA, "hub_classroom.png"), optimize=True)
    print("hub_offices.png, hub_classroom.png")
    hangar().convert("RGB").save(os.path.join(LA, "hangar.png"), optimize=True)
    print("hangar.png")
    washroom().convert("RGB").save(os.path.join(LA, "washroom.png"), optimize=True)
    print("washroom.png")


if __name__ == "__main__":
    main()
