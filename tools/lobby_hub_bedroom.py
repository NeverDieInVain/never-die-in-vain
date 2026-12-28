"""THE PLAYER'S BEDROOM in the painted hub (2026-10-25, the Developer: roll back to the painted lobby, "go with your recco
#2": a painted room with painted furniture cut-outs you place; "make the players room like the original, not that love
cubby cut out style window (someone else can have that room)").

  python tools/lobby_hub_bedroom.py   -> assets/lounge/hub_bedroom/shell.png, items/<id>.png, posters/<id>.png

- shell.png: the original bedroom painting (assets/lounge/bedroom.png) with every loose thing painted out (GPT's cleanup,
  docs/gpt/images/hub-bedroom-empty-original-*.png), the same 1536x1024 canvas: drawn at the room's 0.6 like the others.
- items: the catalogue's furniture (data/bedroom_catalog.json) as the hub's own painted cut-outs (tools/lobby_art_src/
  sprites: the bed, the desk with its chair, the locker, the plant...; new in the same style: the BETA-BASH card box, the
  Croaka-Cola fridge and six-pack), each at the painting's pixel size for its width in the room (ITEMS[id]["w"] world px /
  0.6), so they sit in the art at the same resolution.
- posters: the bedroom's own poster art (assets/lounge/bedroom/tex: the same images as the 3D room and the cockpit),
  reduced to the painting's pixel size with a paper edge.
The game's numbers (draw width, footprint, seats, uses) are in scripts/lounge_bedroom.gd ITEMS; keep "w" in step.
"""
import glob, json, os
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
SP = os.path.join(ROOT, "tools", "lobby_art_src", "sprites")
OUT = os.path.join(ROOT, "assets", "lounge", "hub_bedroom")
S = 0.6  # the room's scale (world px per painting px)

## The ORIGINAL room's own pieces (the Developer: "use the original rooms asset style"), cut out of its painting at its
## pixel size (tools/lobby_art_src/hub_bedroom_orig: the desk with its chair and lamp, the locker, the rug, the wall's F-22A
## poster, shelves and notice board cut straight out; the bed, the crate (the BETA-BASH card box) and the plant, which hid
## each other there, reproduced whole by GPT from it and fitted to the original's size): copied as they are.
ORIG = ["bed", "desk", "wardrobe", "rug", "cardbox", "plant", "f22", "corkboard", "shelf"]
ITEMS = {  # the rest, not in the original room: (source sprite in tools/lobby_art_src/sprites, draw width in world px)
    "table": ("low_table", 70), "sofa": ("sofa4", 34), "croaka_fridge": ("croaka_fridge", 40), "croaka_crate": ("croaka_crate", 32),
}
POSTER_W, POSTER_H = 48, 62  # world px


def main():
    os.makedirs(os.path.join(OUT, "items"), exist_ok=True)
    os.makedirs(os.path.join(OUT, "posters"), exist_ok=True)
    shell = sorted(glob.glob(os.path.join(ROOT, "docs", "gpt", "images", "hub-bedroom-empty-original-*.png")))[-1]
    Image.open(shell).convert("RGB").resize((1536, 1024), Image.LANCZOS).save(os.path.join(OUT, "shell.png"))
    for iid in ORIG:
        im = Image.open(os.path.join(ROOT, "tools", "lobby_art_src", "hub_bedroom_orig", iid + ".png")).convert("RGBA")
        im.save(os.path.join(OUT, "items", iid + ".png"))
    # the desk's computer (the Developer 2026-10-26: "add a CRT computer on the desk for computer stuff"): a beige CRT and
    # keyboard in the room's style (GPT, docs/gpt/images/orig-bedroom-crt-*) on the desk top left of the lamp; the canvas
    # grows upward for the monitor (the feet, the bottom edge, stay where they were)
    desk = Image.open(os.path.join(OUT, "items", "desk.png")).convert("RGBA")
    crt = Image.open(os.path.join(ROOT, "tools", "lobby_art_src", "hub_bedroom_orig", "crt.png")).convert("RGBA")
    bottom = 82  # (the keyboard's front edge on the desk top, desk.png px)
    pad = max(0, crt.height - bottom)
    out = Image.new("RGBA", (desk.width, desk.height + pad), (0, 0, 0, 0))
    out.alpha_composite(desk, (0, pad))
    out.alpha_composite(crt, (48, pad + bottom - crt.height))
    out.save(os.path.join(OUT, "items", "desk.png"))
    im = Image.open(os.path.join(OUT, "items", "shelf.png"))
    im.save(os.path.join(OUT, "items", "shelf2.png"))  # (a second set of the same wall shelves)
    for iid, (src, w) in ITEMS.items():
        im = Image.open(os.path.join(SP, src + ".png")).convert("RGBA")
        im = im.crop(im.getbbox())
        aw = max(4, round(w / S))
        ah = max(4, round(im.height * aw / im.width))
        im.resize((aw, ah), Image.LANCZOS).save(os.path.join(OUT, "items", iid + ".png"))
    cat = json.load(open(os.path.join(ROOT, "data", "bedroom_catalog.json"), encoding="utf-8"))
    pw, ph = round(POSTER_W / S), round(POSTER_H / S)
    for pid, p in cat["posters"].items():
        src = os.path.join(ROOT, "assets", "lounge", "bedroom", "tex", p["image"] + ".png")
        im = Image.open(src).convert("RGB")
        im = im.resize((pw - 4, ph - 4), Image.LANCZOS).filter(ImageFilter.UnsharpMask(1.2, 80, 2))
        card = Image.new("RGBA", (pw, ph), (0, 0, 0, 0))
        d = ImageDraw.Draw(card)
        d.rectangle((1, 2, pw - 1, ph - 1), fill=(10, 12, 18, 140))  # (a soft shadow below and right)
        d.rectangle((0, 0, pw - 2, ph - 3), fill=(214, 206, 186, 255))  # (the paper's edge)
        card.paste(im, (1, 1))
        for (x, y) in ((2, 2), (pw - 5, 2)):  # (the pins)
            d.rectangle((x, y, x + 1, y + 1), fill=(190, 60, 40, 255))
        card.save(os.path.join(OUT, "posters", pid + ".png"))
    print("hub bedroom: shell, %d items, %d posters -> %s" % (len(ITEMS) + len(ORIG) + 1, len(cat["posters"]), OUT))


if __name__ == "__main__":
    main()
