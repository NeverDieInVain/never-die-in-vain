"""SIDE FACE SWAP (the Developer 2026-10-28: every hairstyle's side profile to match the mature low ponytail's face, and
"make sure sunburst isn't drifting with the face, the only pixels changing are around the hair"): on the finished head
atlas (palette slots, every row pinned at the same neck point and scale), the SIDE view's face is copied pixel for pixel
from one reference row, and only each target row's own HAIR is kept over it: one identical profile under every
hairstyle. Deterministic, no image model; build_gpt_c48.sh runs it after building the rows.

  python tools/pixel_heads/side_face_swap.py <atlas.png> <ref row> <target row> [<target row> ...]

In the side view's base, blink and talk frames (its back layer untouched):
  - the target's hair (its hair slots, and outline pixels touching them) stays;
  - anywhere else the reference's face (skin, eye, mouth, lash, and the outline round them) is laid in;
  - the target's own face pixels outside the reference's face become what the reference has there: empty, or skin
    where the reference's hair covered the forehead (the target's hair doesn't).
"""
import sys
from PIL import Image

CW, CH = 48, 64
SIDE = 2  # (atlas direction 2: 4 frames per direction: base, blink, talk, back)
LINE, OUTER = 1, 2
FACE = {3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14}  # skin, blush, eye, lash, mouth
HAIR = {16, 17, 18, 19}
SKIN = 4


def slot(px, x, y):
    l, a = px[x, y]
    return l // 8 if a else 0


def main():
    path, ref, targets = sys.argv[1], int(sys.argv[2]), [int(t) for t in sys.argv[3:]]
    at = Image.open(path).convert("LA")
    px = at.load()

    def near(x0, y0, row, f, kinds):
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                x, y = x0 + dx, y0 + dy
                if 0 <= x < CW and 0 <= y < CH and slot(px, (SIDE * 4 + f) * CW + x, row * CH + y) in kinds:
                    return True
        return False

    for t in targets:
        for f in range(3):
            ox = (SIDE * 4 + f) * CW
            new = {}
            for y in range(CH):
                for x in range(CW):
                    tv = slot(px, ox + x, t * CH + y)
                    rv = slot(px, ox + x, ref * CH + y)
                    t_hair = tv in HAIR or (tv in (LINE, OUTER) and near(x, y, t, f, HAIR) and not near(x, y, t, f, FACE))
                    r_face = rv in FACE or (rv in (LINE, OUTER) and near(x, y, ref, f, FACE))
                    if t_hair:
                        continue
                    if r_face:
                        new[(x, y)] = rv
                    elif tv in FACE or (tv in (LINE, OUTER) and near(x, y, t, f, FACE)):
                        new[(x, y)] = SKIN if rv in HAIR else 0
            for (x, y), v in new.items():
                px[ox + x, t * CH + y] = (v * 8, 255 if v else 0)
        print("row", t, "side face from row", ref)
    at.save(path)


if __name__ == "__main__":
    main()
