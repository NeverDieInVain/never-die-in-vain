"""LAYER HAIR (the Developer 2026-10-28: "would it be easier to do a baldy head version and layer hair onto that?"):
one face for every hairstyle, in every view. A bald head row (Sunburst, docs/art/pilots/gpt_heads/prompt_bald_*.txt,
converted by gpt_heads.py like any row) is the base; each target row of the atlas keeps ONLY its hair, laid over the
base, so the face (eyes, brows, nose, mouth, jaw, ears) is the same pixels under every hairstyle.

  python tools/pixel_heads/layer_hair.py <atlas.png> <bald row png (48 x 64 x 20 frames)> <target row> [...] [--cell=70x92] [--no-shift] [--strands]
  (--cell: another cell size, the 45 px heads' 70 x 92; their bald base: head_template.py's grid, build_hair70.sh)

Per direction (front, 3/4, side, 3/4 back, back) and frame (base, blink, talk; the back layer is the target's own):
the base is shifted so its eyes sit where the target's eyes were (the hair was drawn round that face; back views take
the side's shift), then the target's hair goes over it: its hair slots, and the outline touching the hair (not the
outline round its own eyes). Anything of the target that isn't hair is dropped (but where the base is empty and the target isn't, it
stays: no hole between face and hair); the base's stray eye specks are tidied first. --strands: a hair outline beside
an eye stays wherever the base has plain skin under it (else a strand crossing the face showed as a dashed line).
--face-lock (the Developer 2026-11-01: "all the faces are different, there should be one face with the hair applied as a
layer"): in the facing views the base's face, from the brows down and between the ears, is never drawn over: the
hair only covers the forehead, the scalp, the ears and what lies outside the face, so every style shows the same face.
"""
import sys
from PIL import Image

CW, CH = 48, 64
for _a in sys.argv:
    if _a.startswith("--cell="):
        CW, CH = (int(v) for v in _a[7:].split("x"))
LINE, OUTER = 1, 2
EYE = {8, 9, 10, 11, 12, 13}
IRIS = {9, 10}
HAIR = {16, 17, 18, 19}


def get(px, ox, oy, x, y):
    if not (0 <= x < CW and 0 <= y < CH):
        return 0
    l, a = px[ox + x, oy + y]
    return l // 8 if a else 0


def eye_c(px, ox, oy):
    pts = [(x, y) for y in range(CH) for x in range(CW) if get(px, ox, oy, x, y) in IRIS]
    if not pts:
        return None
    return sum(p[0] for p in pts) / len(pts), sum(p[1] for p in pts) / len(pts)


SKINS = {3, 4, 5, 6}


def tidy(img):
    """The base's stray eye pixels: an iris / shine pixel sitting mostly in skin (a speck the downsampling left under
    the eye) becomes the skin round it."""
    px = img.load()
    for f in range(img.width // CW):
        ox = f * CW
        for y in range(CH):
            for x in range(CW):
                if get(px, ox, 0, x, y) in (9, 10, 11, 12):
                    nb = [get(px, ox, 0, x + dx, y + dy) for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))]
                    sk = [v for v in nb if v in SKINS]
                    if len(sk) >= 3:
                        v = max(set(sk), key=sk.count)
                        px[ox + x, y] = (v * 8, 255)


STRANDS = "--strands" in sys.argv  # (build_hair70.sh: the grid heads)


def join_strands(new, kept, base):
    """A loose strand crossing the face shrinks to a dashed outline (line, skin, line down the cheek): a skin gap of
    one pixel between two of the hair's outline pixels (in a line, or diagonally across) is closed, and an outline
    pixel of the hair left alone on the skin goes. Never in or next to the base's own eyes and lines."""
    def at(x, y):
        return new.get((x, y), 0)

    def guarded(x, y):
        return any(base(x + dx, y + dy) in EYE or base(x + dx, y + dy) in (LINE, OUTER)
                   for dx in (-1, 0, 1) for dy in (-1, 0, 1))
    for _ in range(2):
        add = []
        for (x, y), v in new.items():
            if v not in SKINS or guarded(x, y):
                continue
            for (ax, ay), (bx, by) in (((0, -1), (0, 1)), ((-1, 0), (1, 0)), ((-1, -1), (1, 1)), ((1, -1), (-1, 1))):
                if (x + ax, y + ay) in kept and (x + bx, y + by) in kept:
                    add.append((x, y))
                    break
        for p in add:
            new[p] = LINE
            kept.add(p)
    for (x, y) in list(kept):
        if not any(at(x + dx, y + dy) in HAIR or ((x + dx, y + dy) in kept and (dx or dy))
                   for dx in (-1, 0, 1) for dy in (-1, 0, 1)) and not guarded(x, y):
            new[(x, y)] = base(x, y)


FACE_LOCK = "--face-lock" in sys.argv


def face_mask(px, ox, back=4):
    """The base's face in one facing view: its pixels from 5 rows above the eyes (the brows) down, from `back` columns
    behind the eyes to 4 in front of them (the ears lie outside). The turned views take back=1: the cheek behind the
    eyes stays the hair's, else the cut showed as a straight edge down the face."""
    pts = [(x, y) for y in range(CH) for x in range(CW) if get(px, ox, 0, x, y) in EYE - {13}]
    if not pts:
        return set()
    x0, x1 = min(p[0] for p in pts) - back, max(p[0] for p in pts) + 4
    y0 = min(p[1] for p in pts) - 5
    return {(x, y) for y in range(y0, CH) for x in range(max(0, x0), min(CW, x1 + 1)) if get(px, ox, 0, x, y)}


def lock_face(new, mask, base):
    """The base's face back over the hair (FACE_LOCK); hair cut off where it met the face gets an outline edge."""
    for p in mask:
        new[p] = base(*p)
    for (x, y), v in list(new.items()):
        if v in HAIR and (x, y) not in mask and any((x + dx, y + dy) in mask and base(x + dx, y + dy) in SKINS
                                                    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
            new[(x, y)] = LINE


def specks(px, oy, frames):
    """The last tidy (--strands): a pixel with at most one neighbour (a crumb the drawing left under the jaw) goes,
    and a lone eye pixel with no other eye pixel touching it (an eye-white speck on the neck) becomes the skin round it."""
    for f in range(frames):
        ox = f * CW
        for _ in range(2):
            for y in range(CH):
                for x in range(CW):
                    v = get(px, ox, oy, x, y)
                    if not v:
                        continue
                    nb = [get(px, ox, oy, x + dx, y + dy) for dx in (-1, 0, 1) for dy in (-1, 0, 1) if dx or dy]
                    if sum(1 for n in nb if n) <= 1:
                        px[ox + x, oy + y] = (0, 0)
                    elif v in EYE and not any(n in EYE for n in nb):
                        sk = [n for n in nb if n in SKINS]
                        if sk:
                            n = max(set(sk), key=sk.count)
                            px[ox + x, oy + y] = (n * 8, 255)


def main():
    at = Image.open(sys.argv[1]).convert("LA")
    base = Image.open(sys.argv[2]).convert("LA")
    tidy(base)
    apx, bpx = at.load(), base.load()
    if STRANDS:
        specks(bpx, 0, base.width // CW)
    for t in [int(a) for a in sys.argv[3:] if not a.startswith("--")]:
        oy = t * CH
        shift = {}
        for d in range(5):
            te, be = eye_c(apx, d * 4 * CW, oy), eye_c(bpx, d * 4 * CW, 0)
            shift[d] = (round(te[0] - be[0]), round(te[1] - be[1])) if te and be else None
        if "--no-shift" in sys.argv:  # (both drawn on head_template.py's grid: already in register)
            shift = {d: (0, 0) for d in range(5)}
        for d in (3, 4):  # (no eyes from behind: the side's / the 3/4's shift)
            shift[d] = shift[d] or shift[2] or (0, 0)
        for d in range(3):
            shift[d] = shift[d] or (0, 0)
        for d in range(5):
            sx, sy = shift[d]
            for f in range(3):
                ox = (d * 4 + f) * CW
                new = {}
                for y in range(CH):
                    for x in range(CW):
                        tv = get(apx, ox, oy, x, y)
                        hair = tv in HAIR
                        bv = get(bpx, ox, 0, x - sx, y - sy)
                        if tv in (LINE, OUTER):
                            nb = [get(apx, ox, oy, x + dx, y + dy) for dx in (-1, 0, 1) for dy in (-1, 0, 1)]
                            if STRANDS:  # (a strand's outline beside an eye stays unless the base draws its own eye,
                                # brow or line there: no dashed outline where hair crosses the face, the Developer 2026-10-31)
                                hair = any(v in HAIR for v in nb) and bv not in EYE and bv not in (LINE, OUTER)
                            else:
                                hair = any(v in HAIR for v in nb) and not any(v in EYE for v in nb)
                        # (where the bald face is a pixel narrower than the head the hair was drawn round: the
                        # target's own pixel, so no hole opens between the face and the hair)
                        new[(x, y)] = tv if hair or (bv == 0 and tv not in EYE) else bv
                if STRANDS:
                    join_strands(new, {(x, y) for (x, y), v in new.items() if v in (LINE, OUTER)
                                       and get(apx, ox, oy, x, y) in (LINE, OUTER) and get(bpx, ox, 0, x - sx, y - sy) not in (LINE, OUTER)},
                                 lambda x, y: get(bpx, ox, 0, x - sx, y - sy))
                if FACE_LOCK and d < 3:
                    lock_face(new, {(x + sx, y + sy) for x, y in face_mask(bpx, d * 4 * CW, 1 if d else 4)},
                              lambda x, y: get(bpx, ox, 0, x - sx, y - sy))
                for (x, y), v in new.items():
                    apx[ox + x, oy + y] = (v * 8, 255 if v else 0)
        if STRANDS:
            specks(apx, oy, at.width // CW)
        print("row", t, "hair over the bald base, shifts", shift)
    at.save(sys.argv[1])


if __name__ == "__main__":
    main()
