"""The player's layered portrait (2026-11-02, the Developer: "a blank set, per hair style, same face with alterable skin
tone and eye color ... hair is put on top as a separate layer", for the player): one bald base bust per body (s5_f, s5_m:
the set 4 bob woman's and crew-cut man's busts with only the hair taken off) and, per set 4 hairstyle, a hair layer
cut from a hair-only GPT edit of that base.

Both renders are cropped by their own irises (process.py's crop: the same eye line and eye distance), so the edit lines up
with the base even when GPT shifted it a little. The layer keeps the green-keyed hair, grown a few texels to take its
outline, wherever the edit differs from the base (the lines GPT drew over the scalp, the fringe over the brow); the rest is
transparent. Writes assets/portraits/pilot/s5h_<f|m><style>.png (RGBA) and _mask.png (R = hair key, B = the skin at its
edges, for the recolour: else a light peach halo round the hair on a dark skin tone).

  python tools/portraits/layer_hair.py <f|m><style> ...      e.g. fbob fponytail mcrewcut
  (renders: docs/gpt/images/portrait5-hair-<f|m><style>-<stamp>.png on portrait5-base-<f|m>-<stamp>.png)
"""
import os
import sys
from collections import deque

from PIL import Image, ImageChops, ImageFilter

sys.path.insert(0, os.path.dirname(__file__))
import process as P  # noqa: E402

GROW = 3       # texels (384 crop) the green key is grown by to take the hair's dark outline
DIFF = 28      # how far (summed RGB) the edit must differ from the base for a texel to count as drawn over it
MIN_SEED = 40  # texels: a green-key speck smaller than this is the edit's key spill (along the shoulders), not hair


def drop_specks(green: Image.Image, least: int) -> None:
    """Clears the 8-connected islands of `green` smaller than `least` texels (in place). The edit's antialiased
    shoulder line carries a faint green spill; grown by GROW and kept wherever the edit differs from the base, those
    specks had put a dashed white contour round the shoulders and orange piping scraps on the hair layer (the
    Developer 2026-11-11: "pilot portraits seem broken, lots of weird graphical errors")."""
    w, h = green.size
    gp = green.load()
    seen = bytearray(w * h)
    for y0 in range(h):
        for x0 in range(w):
            if gp[x0, y0] == 0 or seen[y0 * w + x0]:
                continue
            island = []
            q = deque([(x0, y0)])
            seen[y0 * w + x0] = 1
            while q:
                x, y = q.popleft()
                island.append((x, y))
                for dy in (-1, 0, 1):
                    for dx in (-1, 0, 1):
                        nx, ny = x + dx, y + dy
                        if 0 <= nx < w and 0 <= ny < h and gp[nx, ny] and not seen[ny * w + nx]:
                            seen[ny * w + nx] = 1
                            q.append((nx, ny))
            if len(island) < least:
                for x, y in island:
                    gp[x, y] = 0


def piping(p) -> bool:
    """The hardsuit's orange piping (a looser test than process.trim_mask's, for its darker edges too)."""
    hh, ss, vv = P.hsv(p)
    return 10.0 <= hh * 360.0 <= 45.0 and ss > 0.6 and vv > 0.35


def key_spill(p) -> bool:
    """The magenta key's spill left on an edge texel (never recoloured, it showed pink round the hair)."""
    return p[0] > p[1] + 40 and p[2] > p[1] + 40


def latest(prefix: str) -> str:
    fs = sorted(f for f in os.listdir(P.INBOX) if f.rsplit("-", 1)[0] == prefix and f.endswith(".png"))
    return os.path.join(P.INBOX, fs[-1])


def cut(im_path: str) -> Image.Image:
    im = P.key_background(Image.open(im_path).convert("RGB"))
    return P.crop(im, P.crop_box(im, {}))


def layer(hid: str) -> None:
    body = hid[0]
    base = cut(latest("portrait5-base-" + body))
    edit = cut(latest("portrait5-hair-" + hid))
    w, h = edit.size
    ep, bp = edit.load(), base.load()
    green = Image.new("L", (w, h))
    gp = green.load()
    for y in range(h):
        for x in range(w):
            p = ep[x, y]
            if p[3] > 0 and P.hair_w(p) > 0.05:
                gp[x, y] = 255
    drop_specks(green, MIN_SEED)
    near = green.filter(ImageFilter.MaxFilter(2 * GROW + 1))
    npx = near.load()
    out = Image.new("RGBA", (w, h))
    op = out.load()
    mk = Image.new("RGB", (w, h))
    mp = mk.load()
    for y in range(h):
        for x in range(w):
            if npx[x, y] == 0:
                continue
            p, q = ep[x, y], bp[x, y]
            if p[3] == 0:
                continue
            drawn = gp[x, y] > 0 or q[3] == 0 or abs(p[0] - q[0]) + abs(p[1] - q[1]) + abs(p[2] - q[2]) > DIFF
            if drawn:
                hw = P.hair_w(p)
                if hw == 0.0 and ((p[1] > p[0] + 25 and p[1] > p[2] + 25) or (p[1] >= p[0] - 5 and p[1] > p[2] + 20)):
                    hw = 1.0  # (a greenish edge texel the key missed, or the hair's olive outline: recoloured as hair, never left green)
                if hw > 0.0 or key_spill(p):
                    hw = 1.0  # (a part-weighted key texel kept part of its green: a yellow-green line along the fringe)
                elif gp[x, y] == 0 and y > h * 0.55 and piping(p):
                    continue  # (the edit's own piping beside the hair: the base's, in the SUIT colour, shows)
                if hw == 0.0 and gp[x, y] == 0 and q[3] > 0 and abs(p[0] - q[0]) + abs(p[1] - q[1]) + abs(p[2] - q[2]) < 3 * DIFF:
                    continue  # (a near-skin fringe texel that differs from the base only a little: the base's own skin shows)
                op[x, y] = p
                sw = 0.0 if hw > 0 else P.skin_w(p)  # (the edit's own light skin at the hair's edges: recoloured as skin)
                mp[x, y] = (int(hw * 255), 0, int(sw * 255))
    out.save(os.path.join(P.OUT, "s5h_%s.png" % hid))
    mk.save(os.path.join(P.OUT, "s5h_%s_mask.png" % hid))
    print("layer", hid, "texels", sum(1 for a in out.getchannel("A").getdata() if a))


if __name__ == "__main__":
    for hid in sys.argv[1:]:
        layer(hid)
