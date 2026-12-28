"""PROPS STYLE (graphics layer 3) before / after sheets from tools/style/props_all.sh's grabs.
python tools/style/props_sheets.py <dir> [width]
-> <dir>/sheet_<shot>.png (CLASSIC left, PAINTERLY right, full 1080p halves), <dir>/sheet_all.png (every
shot, a row each, small), <dir>/sheet_reference.png (the painterly reference beside a PAINTERLY grab)."""
import glob
import os
import sys
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
REF = os.path.join(HERE, "..", "..", "docs", "art", "style", "painterly_concept_option3.png")


def label(im, text):
    d = ImageDraw.Draw(im)
    d.rectangle((0, 0, 12 + 9 * len(text), 26), fill=(16, 17, 22))
    d.text((6, 7), text, fill=(235, 235, 235))


def main():
    root = sys.argv[1]
    w = int(sys.argv[2]) if len(sys.argv) > 2 else 960
    h = w * 9 // 16
    rows = []
    for d in sorted(glob.glob(os.path.join(root, "*"))):
        if not os.path.isdir(d):
            continue
        a = sorted(glob.glob(os.path.join(d, "*_props_classic.png")))
        b = sorted(glob.glob(os.path.join(d, "*_props_painterly.png")))
        if not a or not b:
            continue
        name = os.path.basename(d)
        ia = Image.open(a[0]).convert("RGB")
        ib = Image.open(b[0]).convert("RGB")
        full = Image.new("RGB", (ia.width * 2 + 8, ia.height), (16, 17, 22))
        full.paste(ia, (0, 0))
        full.paste(ib, (ia.width + 8, 0))
        label(full, "%s  CLASSIC" % name.upper())
        d2 = ImageDraw.Draw(full)
        d2.rectangle((ia.width + 8, 0, ia.width + 8 + 12 + 9 * 20, 26), fill=(16, 17, 22))
        d2.text((ia.width + 14, 7), "PROPS STYLE PAINTERLY", fill=(235, 235, 235))
        full.save(os.path.join(root, "sheet_%s.png" % name))
        rows.append((name, ia.resize((w, h), Image.LANCZOS), ib.resize((w, h), Image.LANCZOS)))
    if rows:
        sheet = Image.new("RGB", (2 * w + 8, len(rows) * (h + 8)), (16, 17, 22))
        for k, (name, ia, ib) in enumerate(rows):
            sheet.paste(ia, (0, k * (h + 8)))
            sheet.paste(ib, (w + 8, k * (h + 8)))
            t = Image.new("RGB", (1, 1))
            dr = ImageDraw.Draw(sheet)
            dr.rectangle((0, k * (h + 8), 12 + 9 * (len(name) + 10), k * (h + 8) + 22), fill=(16, 17, 22))
            dr.text((6, k * (h + 8) + 5), name.upper() + "  CLASSIC | PAINTERLY", fill=(235, 235, 235))
        sheet.save(os.path.join(root, "sheet_all.png"))
        # the reference beside the most reference-like grab (a village, the countryside)
        pick = next((r for r in rows if r[0] == "village_noe"), rows[0])
        ref = Image.open(REF).convert("RGB").resize((w, h), Image.LANCZOS)
        s2 = Image.new("RGB", (2 * w + 8, h), (16, 17, 22))
        s2.paste(ref, (0, 0))
        s2.paste(pick[2], (w + 8, 0))
        label(s2, "THE PAINTERLY REFERENCE")
        dr = ImageDraw.Draw(s2)
        dr.rectangle((w + 8, 0, w + 8 + 12 + 9 * 30, 22), fill=(16, 17, 22))
        dr.text((w + 14, 5), "PAINTERLY: " + pick[0].upper(), fill=(235, 235, 235))
        s2.save(os.path.join(root, "sheet_reference.png"))


if __name__ == "__main__":
    main()
