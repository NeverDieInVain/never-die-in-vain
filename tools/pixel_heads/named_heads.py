"""THE NAMED CAST'S REFINED HEADS (the Developer 2026-10-30: Tachibana and Kurenai get their own hair on the refined
face): Sunburst takes (docs/art/pilots/gpt_heads/prompt_named_*.txt, the veteran woman's face + the portrait's
hairstyle) through gpt_heads.py, then appended to the c48 atlas as rows Chibi.GPT_C48_HAIR "tachibana", "kurenai".

Their faces are the veteran row's (fo_lowpony, REF_ROW), pixel for pixel, so the chin sits on the collar exactly as
every veteran's: each take is first moved so its eyes sit on that row's, then every pixel is the take's own hair where
the take has hair, else the veteran row's face (eyes, jaw, chin, ears, neck) where that row has face, else the take's
own; above the jaw (JAW_Y) only inside the take's own head (the veteran's ear stood out past the side locks as a
nodule on the cheek). (Laid over the bald face instead, as layer_hair.py does: the bald skull showed under Kurenai's bun, its brows as
specks between Tachibana's bangs, and the necks showed: the veteran rows' jaw is their take's, a row lower and wider
than the bald one.)
Kurenai's cross scar is too fine to survive the shrink, so it's painted on afterwards: a 3 x 3 X in the deep skin
shade under the outer eye of the front and 3/4 views (base, blink and talk; the Developer 2026-10-30: none in the side).
Tachibana's braid tie came out nearly empty (a hole across the braid): gaps of up to 2 rows between hair above and
below are closed in the hair's deepest shade (the tie).
Run by build_gpt_c48.sh after the other rows:
  python tools/pixel_heads/named_heads.py <tmp dir>
"""
import os
import subprocess
import sys

from PIL import Image

T = "docs/art/pilots/gpt_heads/takes"
ATLAS = "assets/sprites/pilot_heads_gptc48.png"
CW, CH = 48, 64
LINE, OUTER = 1, 2
IRIS, SKIN_DEEP = 10, 6
FACE_SLOTS = {3, 4, 5}
EYES = {9, 10, 11}
EYE_ALL = {8, 9, 10, 11, 12, 13}
HAIR = {16, 17, 18, 19}
# name, take, neck row (the take's chin + 3, as combo_fo_lowpony's: its chin 505, its row's neck 508)
ROWS = [("tachibana", "named_tachibana_take1.png", 507), ("kurenai", "named_kurenai_take1.png", 503)]
REF_ROW = 17  # fo_lowpony: the veteran row whose face the named rows wear
SCAR = {"kurenai"}
CLOSE = {"tachibana"}
JAW_Y = 36  # (above the jaw the veteran face fills only inside the take's head: its ear poked out past the side locks)
BRAID_Y = 41  # (only the braid hanging below the chin: the neck point is row 38)


def slot(px, x, y):
    l, a = px[x, y]
    return l // 8 if a else 0


def hairy(px, x, y, x0, oy=0):
    """Hair, or outline touching hair (not the outline round the eyes): layer_hair.py's rule."""
    v = slot(px, x, oy + y)
    if v in HAIR:
        return True
    if v not in (LINE, OUTER):
        return False
    nb = [slot(px, q, oy + r) for q in (x - 1, x, x + 1) for r in (y - 1, y, y + 1) if x0 <= q < x0 + CW and 0 <= r < CH]
    return any(n in HAIR for n in nb) and not any(n in EYE_ALL for n in nb)


def close_gaps(row):
    px = row.load()
    hair = lambda x, y: 0 <= y < CH and px[x, y][1] and px[x, y][0] // 8 in HAIR | {LINE, OUTER}
    fill = []
    for x in range(row.width):
        for y in range(CH):
            if px[x, y][1] or y < BRAID_Y:
                continue
            for up in (1, 2):
                if hair(x, y - up) and any(hair(x, y + dn) for dn in (1, 2) if dn + up <= 3):
                    fill.append((x, y))
                    break
    for p in fill:
        px[p] = (19 * 8, 255)


def eye_y(px, x0, oy):
    ys = [y for y in range(CH) for x in range(x0, x0 + CW) if slot(px, x, oy + y) in EYES]
    return sum(ys) / len(ys) if ys else None


def line_up(row, ref, ref_y):
    """Each direction's frames moved up / down so the take's eyes sit on the reference row's (back views: the side's)."""
    px, rp = row.load(), ref.load()
    shifts = []
    for d in range(3):
        a, b = eye_y(px, d * 4 * CW, 0), eye_y(rp, d * 4 * CW, ref_y)
        shifts.append(round(b - a) if a is not None and b is not None else 0)
    shifts += [shifts[2], shifts[2]]
    out = Image.new("LA", row.size, (0, 0))
    for d, dy in enumerate(shifts):
        for f in range(4):
            x0 = (d * 4 + f) * CW
            out.paste(row.crop((x0, 0, x0 + CW, CH)), (x0, dy))
    return out, shifts


def compose(row, ref, ref_y):
    """The take's hair, the veteran row's face, the take's own elsewhere (base, blink, talk; the back layer is the take's)."""
    px, rp = row.load(), ref.load()
    for d in range(5):
        for f in range(3):
            x0 = (d * 4 + f) * CW
            new = {}
            for y in range(CH):
                for x in range(x0, x0 + CW):
                    if hairy(px, x, y, x0):
                        continue
                    rv = slot(rp, x, ref_y + y)
                    if y < JAW_Y and not slot(px, x, y):
                        continue
                    if rv and not hairy(rp, x, y, x0, ref_y):
                        new[(x, y)] = rp[x, ref_y + y]
            for p, v in new.items():
                px[p] = v


def stray_skin(row):
    """The front view's small skin bits cut off from the face by the side locks (a sliver of temple Sunburst drew
    outside Kurenai's bang read as a nodule on her cheek) become the lock's hair shade."""
    px = row.load()
    sk = lambda x, y: slot(px, x, y) in FACE_SLOTS | {SKIN_DEEP}
    for f in range(3):
        x0 = f * CW
        seen, comps = set(), []
        for y in range(JAW_Y):
            for x in range(x0, x0 + CW):
                if (x, y) in seen or not sk(x, y):
                    continue
                comp, todo = [], [(x, y)]
                seen.add((x, y))
                while todo:
                    p = todo.pop()
                    comp.append(p)
                    for q in ((p[0] + 1, p[1]), (p[0] - 1, p[1]), (p[0], p[1] + 1), (p[0], p[1] - 1)):
                        if x0 <= q[0] < x0 + CW and 0 <= q[1] < JAW_Y and q not in seen and sk(*q):
                            seen.add(q)
                            todo.append(q)
                comps.append(comp)
        comps.sort(key=len)
        for comp in comps[:-1]:
            if len(comp) <= 8:
                for p in comp:
                    px[p] = (18 * 8, 255)


def mirror_jaw(row):
    """The front view's left jaw (screen left) from its right, mirrored about the eyes' centre: the veteran face's
    left jaw corner has an outline notch and a darker skin step (the Developer 2026-10-30, circled); hair stays."""
    px = row.load()
    eyes = [x for y in range(CH) for x in range(CW) if slot(px, x, y) in EYES]
    axis2 = min(eyes) + max(eyes)  # (twice the centre: x mirrors to axis2 - x)
    for f in range(3):
        x0 = f * CW
        for y in range(JAW_Y - 4, CH):
            for x in range(0, (axis2 + 1) // 2):
                m = axis2 - x
                if not 0 <= m < CW or hairy(px, x0 + x, y, x0) or hairy(px, x0 + m, y, x0):
                    continue
                v = slot(px, x0 + m, y)
                if v in HAIR:
                    continue
                px[x0 + x, y] = px[x0 + m, y]


def scar(row):
    px = row.load()
    for d in range(2):  # front, 3/4 front
        for f in range(3):  # base, blink, talk: placed from the base frame's eyes
            x0 = (d * 4) * CW
            eyes = [(x, y) for y in range(CH) for x in range(x0, x0 + CW) if slot(px, x, y) == IRIS]
            if not eyes:
                continue
            # the outer eye: the front view's screen-right one, a turned view's back one (its left)
            mid = sum(x for x, _ in eyes) / len(eyes)
            eye = [e for e in eyes if (e[0] > mid) == (d == 0)]
            cx = round(sum(x for x, _ in eye) / len(eye)) - x0
            cy = max(y for _, y in eye) + 3
            fx = (d * 4 + f) * CW
            for dx, dy in [(-1, -1), (1, -1), (0, 0), (-1, 1), (1, 1)]:
                p = (fx + cx + dx, cy + dy)
                if slot(px, *p) in FACE_SLOTS:
                    px[p] = (SKIN_DEEP * 8, 255)


def main():
    tmp = sys.argv[1]
    at = Image.open(ATLAS).convert("LA")
    out = Image.new("LA", (at.width, at.height + CH * len(ROWS)), (0, 0))
    out.paste(at, (0, 0))
    for i, (name, take, neck) in enumerate(ROWS):
        subprocess.run([sys.executable, "tools/pixel_heads/gpt_heads.py", f"{T}/{take}", os.path.join(tmp, name),
            f"--neck-y={neck}", "--f=7.995", "--no-blush", "--old-mouth", "--only=48"], check=True, stdout=subprocess.DEVNULL)
        row = Image.open(os.path.join(tmp, name + "48.png")).convert("LA")
        if name in CLOSE:
            close_gaps(row)
        row, sh = line_up(row, at, REF_ROW * CH)
        compose(row, at, REF_ROW * CH)
        stray_skin(row)
        mirror_jaw(row)
        if name in SCAR:
            scar(row)
        out.paste(row, (0, at.height + i * CH))
        print(name, "moved", sh)
    out.save(ATLAS)


main()
