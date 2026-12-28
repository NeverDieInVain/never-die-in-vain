"""Quick look at the head atlas with sample palettes (no Godot needed): writes shots/heads_preview.png.

  python tools/pixel_heads/preview.py [scale] [rows...]
"""
import colorsys
import sys

from PIL import Image

sys.path.insert(0, "tools/pixel_heads")
import make_heads as mh  # noqa: E402


def hexc(s):
    s = s.lstrip("#")
    return tuple(int(s[i:i + 2], 16) for i in (0, 2, 4))


def shift(c, dl, ds=0.0, dh=0.0):
    h, l, s = colorsys.rgb_to_hls(*(v / 255 for v in c))
    l = min(max(l + dl, 0), 1)
    s = min(max(s + ds, 0), 1)
    r, g, b = colorsys.hls_to_rgb((h + dh) % 1, l, s)
    return (int(r * 255), int(g * 255), int(b * 255))


def palette(hair="#4a2e24", skin="#f2c49e", eyes="#5a3a22", acc="#c8322e", kind="human", glow=None):
    p = [(0, 0, 0)] * 32
    line = (18, 15, 23)
    p[mh.LINE] = line
    p[mh.OUTER] = line
    sk = hexc(skin)
    hr = hexc(hair)
    ey = hexc(eyes)
    ac = hexc(acc)
    if kind in ("frog", "apu", "peepo"):
        sk = (106, 168, 72)
    if kind == "frog":
        sk = (95, 150, 62)
    if kind == "apu":
        sk = (94, 158, 60)
    if kind in ("wojak", "doomer"):
        sk = (240, 232, 222)
    if kind == "doge":
        sk = (217, 163, 90)
    p[mh.SKIN_HI] = shift(sk, 0.05)
    p[mh.SKIN] = sk
    p[mh.SKIN_SH] = shift(sk, -0.12, 0.05, -0.02)
    p[mh.SKIN_DEEP] = shift(sk, -0.36, 0.0, -0.03)
    p[mh.BLUSH] = shift(sk, -0.05, 0.25, -0.04)
    p[mh.EYE_W] = (240, 236, 240)
    p[mh.IRIS_D] = shift(ey, -0.22)
    p[mh.IRIS] = ey
    p[mh.IRIS_L] = shift(ey, 0.2, 0.1)
    p[mh.SHINE] = (255, 255, 255)
    p[mh.LASH] = (26, 18, 28)
    p[mh.MOUTH] = (90, 30, 40)
    p[mh.TONGUE] = (214, 96, 110)
    p[mh.HAIR_HI] = shift(hr, (0.16 if sum(hr) < 450 else 0.08) * (1.5 if kind == "human" else 1.0))
    p[mh.HAIR] = hr
    p[mh.HAIR_SH] = shift(hr, -0.1)
    p[mh.HAIR_DEEP] = shift(hr, -0.2)
    p[mh.ACC] = ac
    p[mh.ACC_D] = shift(ac, -0.15)
    p[mh.GOLD] = (212, 171, 69)
    p[mh.GOLD_D] = (150, 112, 40)
    p[mh.GREY] = (170, 170, 180)
    p[mh.WHITE] = (240, 240, 236)
    p[mh.BLACK] = (20, 20, 22)
    p[mh.LIP] = (162, 101, 79) if kind == "apu" else (168, 72, 58)
    p[mh.LIP_D] = (110, 63, 46) if kind == "apu" else (110, 42, 34)
    p[mh.CREAM] = (200, 207, 126) if kind == "frog" else (244, 230, 200)  # (Ace's pale throat)
    p[mh.CREAM_D] = (168, 176, 98) if kind == "frog" else (214, 190, 150)
    if kind == "frog":  # Ace's green-gold eyes
        p[mh.IRIS_D], p[mh.IRIS], p[mh.IRIS_L] = (60, 74, 30), (128, 140, 52), (170, 180, 80)
    p[mh.GLOW] = hexc(glow) if glow else ((90, 220, 255) if kind == "human" else (255, 110, 30))
    return p


LOOKS = {
    "f": dict(hair="#4a2e24", skin="#f2c49e", eyes="#5a3a22"),
    "m": dict(hair="#1c1a24", skin="#f2c49e", eyes="#2a5fd0"),
    "o": dict(hair="#2e2240", skin="#ffe1cc", eyes="#8a4bd0", acc="#c0392b"),
}
# Hotaru Flight (keep in sync with Chibi.CAST_LOOKS)
CAST = {
    "s1": dict(hair="#3a271e", skin="#ffe1cc", eyes="#c08a2a", acc="#b8cc30", glow="#d8f040"),
    "s2": dict(hair="#6a2e24", skin="#ffe1cc", eyes="#8a4e26", acc="#b8cc30", glow="#d8f040"),
    "s3": dict(hair="#1a1a22", skin="#f2c49e", eyes="#d09028", acc="#b8cc30", glow="#d8f040"),
    "s5": dict(hair="#17171d", skin="#ffe1cc", eyes="#6a7480", acc="#b8cc30", glow="#d8f040"),
    "s6": dict(hair="#7a5434", skin="#ffe1cc", eyes="#4a9a4a", acc="#b8cc30", glow="#d8f040"),
    "s7": dict(hair="#2a2420", skin="#c98f62", eyes="#4a3020", acc="#b8cc30", glow="#d8f040"),
    "s8": dict(hair="#c8642a", skin="#ffe1cc", eyes="#d89a28", acc="#b8cc30", glow="#d8f040"),
    # FIREFLIES' funeral (acc = the look's "suit" = the helmet / cap cloth)
    "army_helmet": dict(hair="#1e1a16", skin="#f2c49e", eyes="#3a2a1a", acc="#5a6440"),
    "kuze_cap": dict(hair="#8a8a8e", skin="#f2c49e", eyes="#3a3030", acc="#3e4632"),
    "general_cap": dict(hair="#c8c8cc", skin="#f2c49e", eyes="#2a2420", acc="#3e4a36"),
    "kuze": dict(hair="#8a8a8e", skin="#f2c49e", eyes="#3a3030", acc="#3e4632"),
}


def main():
    scale = int(sys.argv[1]) if len(sys.argv) > 1 else 4
    rows = sys.argv[2:] or mh.ROWS
    atlas = Image.open(mh.OUT).convert("LA")
    ap = atlas.load()
    out = Image.new("RGB", (mh.W * 20 * scale, mh.H * len(rows) * scale), (86, 90, 99))
    op = out.load()
    for r, row in enumerate(rows):
        ri = mh.ROWS.index(row)
        if row in CAST:
            pal = palette(**CAST[row])
        elif row in mh.MEMES:
            pal = palette(hair="#c8322e", kind=row)
        elif row.endswith("o") and row[0] == "f":
            pal = palette(**LOOKS["o"])
        else:
            pal = palette(**LOOKS[row[0]])
        for y in range(mh.H):
            for x in range(mh.W * 20):
                l, a = ap[x, ri * mh.H + y]
                if a == 0:
                    continue
                c = pal[round(l / 8)]
                for dy in range(scale):
                    for dx in range(scale):
                        op[x * scale + dx, (r * mh.H + y) * scale + dy] = c
    out.save("shots/heads_preview.png")
    print("saved shots/heads_preview.png")


if __name__ == "__main__":
    main()
