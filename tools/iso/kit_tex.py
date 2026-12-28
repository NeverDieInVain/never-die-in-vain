"""THE ISO KIT'S TEXTURES (2026-10-26, the Developer: "build the briefing room test in the Warm Anime iso style: modular
kit pieces, half-res pixel pipeline"). GPT's flat-on kit textures (docs/gpt/images/iso-warm-tex-*) cut down to the kit's
texel density (PX_PER_M texels a metre: the half-res render's pixel size at the iso camera, so one texel reads as about one
screen pixel) and cut to 16 colours each, no dither (snap()).

  python tools/iso/kit_tex.py   -> assets/iso/tex/<name>.png
Also `snap(img)` for the props' textures (tools/blender/iso_kit.py snaps those itself, in numpy, to the same palette).
"""
import glob, json, os
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "assets", "iso", "tex")
PX_PER_M = 64
INK = (42, 29, 18)  # the outlines' dark brown (#2a1d12)
WALL_H = 2.8  # m (tools/blender/iso_kit.py)
## name: (GPT image, metres wide, metres tall): the "-ol" redraws (2026-10-26, the Developer: "redo the assets for the room
## with the 2 px outline": dark structural lines, hard cel bands)
TEX = {
    "floor": ("iso-bc-tex-floor", 2.0, 2.0),
    "wall": ("iso-bc-tex-wall", 1.0, WALL_H),
    "wall_window": ("iso-bc-tex-wall-window", 1.0, WALL_H),
    "door": ("iso-bc-tex-door", 2.0, WALL_H),
}


def palette():
    p = json.load(open(os.path.join(ROOT, "docs", "art", "iso_style", "palette_warm_anime.json")))
    hx = p["environment"] + list(p["accents"].values())
    return [tuple(int(h[i:i + 2], 16) for i in (1, 3, 5)) for h in hx]


def snap(img, n=16):
    """Down to its own n colours, no dither: each flat area one colour, a hard pixel finish. (Locking every texture to
    the 32-colour palette lost the window's sky and the olive trims, 2026-10-26: GPT's kit art already comes from the
    style frame, so its own colours stay; the palette guides new art.)"""
    a = img.getchannel("A") if img.mode == "RGBA" else None
    out = img.convert("RGB").quantize(colors=n, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE).convert("RGBA")
    if a is not None:
        out.putalpha(a.point(lambda v: 255 if v >= 128 else 0))
    return out


## (2026-10-27, the Developer: "the right hand wall is obviously janky (different art style?)"): GPT drew the window and
## door walls apart from the plain one, so their trims, skirting and colours never lined up along the north wall (and
## the window's had scribbles along its foot). Both are rebuilt ON the plain wall: only the window band (texel rows) and
## the door's frame (a box) are kept from their own art.
WINDOW_ROWS = (19, 70)          # wall_window.png: the window frame, its ledge included
DOOR_BOX = (20, 29, 108, 179)   # door.png: the frame, its posts and the doors (x0, y0, x1, y1)


def match_walls():
    wall = Image.open(os.path.join(OUT, "wall.png")).convert("RGBA")
    win = Image.open(os.path.join(OUT, "wall_window.png")).convert("RGBA")
    out = wall.copy()
    out.paste(win.crop((0, WINDOW_ROWS[0], win.width, WINDOW_ROWS[1])), (0, WINDOW_ROWS[0]))
    snap(out).save(os.path.join(OUT, "wall_window.png"))
    door = Image.open(os.path.join(OUT, "door.png")).convert("RGBA")
    out = Image.new("RGBA", door.size)
    for x in range(0, door.width, wall.width):
        out.paste(wall, (x, 0))
    out.paste(door.crop(DOOR_BOX), DOOR_BOX[:2])
    snap(out).save(os.path.join(OUT, "door.png"))


## (2026-10-29, the Developer: "go to the cooler metal palette ... keep the graphic style": the same art, cooled: the
## cream / sand / olive surfaces turned to blue-grey steel, their light and shading kept)
COOL = ("wall", "wall_window", "door", "floor")


def cool(path, out_path):
    import colorsys
    im = Image.open(path).convert("RGBA")
    px = im.load()
    for y in range(im.height):
        for x in range(im.width):
            r, g, b, a = px[x, y]
            h, l, s = colorsys.rgb_to_hls(r / 255, g / 255, b / 255)
            if "floor" not in path:  # (the walls a step darker, steel; the floor stays light concrete, as the game's room)
                l = 0.05 + l * 0.42  # (dark steel, as the game's room)
            r2, g2, b2 = colorsys.hls_to_rgb(0.6, l, min(s, 1.0) * 0.16 + 0.05)
            px[x, y] = (round(r2 * 255), round(g2 * 255), round(b2 * 255), a)
    im.save(out_path)


## THE HANGAR'S OWN SURFACES (2026-10-29, the Developer: "make the hangar look more like a hangar rather than a normal
## room"): Sunburst's corrugated steel wall (1 m x 3 m a tile, repeated up the 8.4 m wall) and poured concrete floor
## (one 2 x 2 m slab), docs/art/iso_style/decor/hangar_*_src.png
HANGAR = {"wall_hangar": ("hangar_wall_src", 1.0, 3.0), "floor_hangar": ("hangar_floor_src", 2.0, 2.0)}


def hangar():
    for name, (src, w, h) in HANGAR.items():
        im = Image.open(os.path.join(ROOT, "docs", "art", "iso_style", "decor", src + ".png")).convert("RGB")
        im = im.resize((round(w * PX_PER_M), round(h * PX_PER_M)), Image.BOX)
        snap(im, 12).save(os.path.join(OUT, name + ".png"))
        print(name, im.size)


## props kept in more colours than the usual 24 (the PEEPMASTER's lettering and frog, the Developer 2026-10-31: "a bit
## more crisp and cartoonish")
SNAP_N = {"toon_peepmaster": 64}


def main():
    os.makedirs(OUT, exist_ok=True)
    hangar()
    for name, (src, w, h) in TEX.items():
        f = sorted(glob.glob(os.path.join(ROOT, "docs", "gpt", "images", src + "-2*.png")))[-1]
        src_im = Image.open(f).convert("RGB")
        size = (round(w * PX_PER_M), round(h * PX_PER_M))
        im = src_im.resize(size, Image.BOX)
        # the redraws' ink lines kept through the cut: any texel whose source block holds ink is ink (averaging them
        # away left faint grey seams)
        ink = src_im.convert("L").point(lambda v: 255 if v < 60 else 0).resize(size, Image.BOX).point(lambda v: 255 if v > 10 else 0)
        im.paste(Image.new("RGB", size, INK), (0, 0), ink)
        snap(im).save(os.path.join(OUT, name + ".png"))
        print(name, im.size, os.path.basename(f))
    match_walls()
    for n in COOL:  # (as their own "_cool" textures: the warm kit stays, KagariWalk's room keeps it)
        cool(os.path.join(OUT, n + ".png"), os.path.join(OUT, n + "_cool.png"))
    # the floor's emblem and the amber line (the briefing room's own, as decals)
    em = Image.open(os.path.join(ROOT, "tools", "lobby_art_src", "briefing", "emblem.png")).convert("RGBA")
    em = em.crop(em.getbbox()).resize((2 * PX_PER_M, round(2 * PX_PER_M * em.height / em.width)), Image.BOX)
    snap(em).save(os.path.join(OUT, "emblem.png"))
    # the props' own textures (tools/blender/iso_kit.py --props-raw: already cut to 256 px), to the same finish
    for f in sorted(glob.glob(os.path.join(ROOT, "tools", "iso", "_raw", "*.png"))):
        n = SNAP_N.get(os.path.basename(f).rsplit("_", 1)[0], 24)
        snap(Image.open(f).convert("RGBA"), n).save(os.path.join(OUT, "prop_" + os.path.basename(f)))
    cols = palette()
    gold = min(cols, key=lambda c: (c[0] - 200) ** 2 + (c[1] - 150) ** 2 + (c[2] - 70) ** 2)
    Image.new("RGBA", (4, 4), gold + (255,)).save(os.path.join(OUT, "floor_line.png"))


if __name__ == "__main__":
    main()
