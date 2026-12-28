"""Contact sheets of tools/cosmetics_sheet.gd's renders (one PNG per item), grouped by WARDROBE slot.

  python tools/pixel_heads/cosmetics_sheets.py IN_DIR OUT_DIR [--scale 2] [--check] [--before OLD_DIR]

Each item: a label, then its render (columns: heads, rows: front, 3/4, side, 3/4 back, back, walking x2).
--before also writes wardrobe_<slot>_before_after.png (OLD_DIR: an older run of the renders).
--check prints the cells whose sprite touches the top edge (an item cut off by the sprite's viewport).
"""
import json
import os
import sys

from PIL import Image, ImageDraw

CW = 80  # (a sprite column; the row height is the render's height / 7: 120, or 132 with the headroom)
BG = (0x4a, 0x4e, 0x57)
COLS = ["f Short", "f Long", "f Pony", "f Twin", "f Bob", "m Short", "m Long", "m Bob", "frog", "apu", "peepo", "wojak", "doomer", "doge", "chad"]
HAIR_COLS = ["f", "m", "f beanie", "m beanie", "f helmet", "m helmet", "f peaked", "m peaked", "f tophat", "m tophat", "f catears", "m catears",
             "f crown", "m crown", "f halo"]
ROWS = ["front", "3/4", "side", "3/4 back", "back", "walk 3/4", "walk back"]


def main():
    a = sys.argv[1:]
    src, dst = a[0], a[1]
    scale = int(a[a.index("--scale") + 1]) if "--scale" in a else 1
    check = "--check" in a
    items = json.load(open("data/cosmetics.json", encoding="utf-8"))["items"]
    os.makedirs(dst, exist_ok=True)
    cut = []
    for slot in ["hair", "hat", "eyes", "face", "acc", "aura"]:
        ims = []
        for it in items:
            p = os.path.join(src, it["id"] + ".png")
            if it["slot"] != slot or not os.path.exists(p):
                continue
            im = Image.open(p).convert("RGB")
            CELL = (CW, im.height // len(ROWS))
            if check:
                for c in range(im.width // CELL[0]):
                    for r in range(im.height // CELL[1]):
                        x0, y0 = c * CELL[0], r * CELL[1]
                        if any(im.getpixel((x0 + i, y0)) != BG for i in range(CELL[0])):
                            cut.append((it["id"], c, ROWS[r]))
            ims.append((it, im))
        if not ims:
            continue
        lab = 18
        hdr = 16
        w = ims[0][1].width * scale + 70
        h = sum(im.height * scale + lab + hdr for _, im in ims)
        sheet = Image.new("RGB", (w, h), (24, 24, 28))
        d = ImageDraw.Draw(sheet)
        y = 0
        for it, im in ims:
            d.text((6, y + 3), "%s  [%s]  %s  (%s)" % (it["id"], it["tier"], it["name"], it.get("render")), fill=(255, 220, 90))
            y += lab
            cols = HAIR_COLS if it["render"] == "hair" else COLS
            for c, n in enumerate(cols):
                d.text((70 + c * CW * scale + 4, y + 2), n, fill=(150, 200, 255))
            y += hdr
            sheet.paste(im.resize((im.width * scale, im.height * scale), Image.NEAREST), (70, y))
            for r, n in enumerate(ROWS):
                d.text((4, y + r * (im.height // len(ROWS)) * scale + 8), n, fill=(200, 200, 200))
            y += im.height * scale
        out = os.path.join(dst, "wardrobe_%s.png" % slot)
        sheet.save(out)
        print("saved", out, sheet.size)
    if "--before" in a:
        compare(a[a.index("--before") + 1], src, dst, items)
    if check:
        print("cut at the top edge: %d cells" % len(cut))
        by = {}
        for i, c, r in cut:
            by.setdefault(i, []).append("%s/%s" % ((HAIR_COLS if i.startswith("hair") else COLS)[c], r))
        for i, l in by.items():
            print(" ", i, len(l), l[:6])


CMP_COLS = [0, 3, 5, 8, 10, 11, 13, 14]        # f Short, f Twin, m Short, frog, peepo, wojak, doge, chad
CMP_HAIR_COLS = [0, 1, 2, 4, 8, 12]            # f, m, f beanie, f helmet, f tophat, f crown
CMP_ROWS = [0, 1, 2, 4]                        # front, 3/4, side, back


def compare(before, after, dst, items, scale=2):
    """BEFORE | AFTER per item, grouped by slot (wardrobe_<slot>_before_after.png): a few heads, four views."""
    for slot in ["hair", "hat", "eyes", "face", "acc", "aura"]:
        its = [it for it in items if it["slot"] == slot and os.path.exists(os.path.join(after, it["id"] + ".png"))]
        if not its:
            continue
        mesh = slot in ("acc", "aura")
        ch = 132 if mesh else 66                 # (heads only for the head items: the sprite's top 66 px)
        blocks = []
        for it in its:
            cols = CMP_HAIR_COLS if it["render"] == "hair" else CMP_COLS
            half = []
            for src in (before, after):
                p = os.path.join(src, it["id"] + ".png")
                b = Image.new("RGB", (len(cols) * CW * scale, len(CMP_ROWS) * ch * scale), (40, 42, 48))
                if os.path.exists(p):
                    im = Image.open(p).convert("RGB")
                    rh = im.height // len(ROWS)
                    top = rh - 132                   # (the old 120 px sprites had no headroom: align on the feet)
                    for ci, c in enumerate(cols):
                        for ri, r in enumerate(CMP_ROWS):
                            y0 = r * rh + top
                            t = Image.new("RGB", (CW, ch), BG)
                            t.paste(im.crop((c * CW, max(y0, r * rh), c * CW + CW, y0 + ch)), (0, max(0, r * rh - y0)))
                            b.paste(t.resize((CW * scale, ch * scale), Image.NEAREST), (ci * CW * scale, ri * ch * scale))
                half.append(b)
            blocks.append((it, half))
        bw = blocks[0][1][0].width
        lab = 20
        W = bw * 2 + 24
        H = sum(h[0].height + lab for _, h in blocks) + 30
        sheet = Image.new("RGB", (W, H), (24, 24, 28))
        d = ImageDraw.Draw(sheet)
        d.text((8, 8), "BEFORE", fill=(255, 120, 120))
        d.text((bw + 24 + 8, 8), "AFTER", fill=(120, 255, 140))
        y = 30
        for it, (b0, b1) in blocks:
            d.text((8, y + 4), "%s  [%s]  %s" % (it["id"], it["tier"], it["name"]), fill=(255, 220, 90))
            y += lab
            sheet.paste(b0, (0, y))
            sheet.paste(b1, (bw + 24, y))
            y += b0.height
        out = os.path.join(dst, "wardrobe_%s_before_after.png" % slot)
        sheet.save(out)
        print("saved", out, sheet.size)


if __name__ == "__main__":
    main()
