"""One contact sheet of every seam fixed across the lounge rooms (the Developer's first complaint): reads each room's
seams/seams.json and its before | after crops (docs/media/hub3d/seams, docs/media/rooms3d/<room>/seams) and writes
docs/media/rooms3d/seams_contact_sheet_<n>.png pages (+ seams_all.json). Entries with "kind": "not a seam" are listed in
seams_all.json only.
usage: python tools/hub3d/seam_sheet.py
"""
import glob, json, os
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "docs", "media", "rooms3d")
try:
    F = ImageFont.truetype("arialbd.ttf", 18)
    f = ImageFont.truetype("arial.ttf", 14)
except OSError:
    F = f = ImageFont.load_default()
W, CELL = 960, 360
dirs = [os.path.join(ROOT, "docs", "media", "hub3d", "seams")] + sorted(glob.glob(os.path.join(OUT, "*", "seams")))
items, notes = [], []
for d in dirs:
    p = os.path.join(d, "seams.json")
    if not os.path.exists(p):
        continue
    for e in json.load(open(p)):
        img = e.get("image") or e.get("after") or e.get("before")
        cand = [os.path.join(d, img)] if img else []
        if not cand or not os.path.exists(cand[0]):
            cand = sorted(glob.glob(os.path.join(d, "seam_%02d_*.png" % int(e.get("n", -1))))) if "n" in e else []
        kind = str(e.get("kind", ""))
        if "not a seam" in kind or not cand or not os.path.exists(cand[0]):
            notes.append(dict(e, folder=os.path.relpath(d, ROOT)))
            continue
        items.append((e, cand[0]))
pages, page, y = [], None, 0
for e, path in items:
    im = Image.open(path).convert("RGB")
    im.thumbnail((W, CELL - 40))
    if page is None or y + CELL > 3000:
        if page is not None:
            pages.append(page.crop((0, 0, W, y)))
        page, y = Image.new("RGB", (W, 3000), (22, 24, 30)), 0
    dr = ImageDraw.Draw(page)
    dr.text((8, y + 4), "%s - %s   (before | after)" % (e.get("room", "?"), e.get("name", "")), fill=(255, 215, 110), font=F)
    dr.text((8, y + 24), ("%s; fix: %s" % (e.get("kind", ""), e.get("fix", "")))[:140], fill=(210, 210, 210), font=f)
    page.paste(im, (0, y + 44))
    y += im.height + 54
if page is not None:
    pages.append(page.crop((0, 0, W, y)))
for i, pg in enumerate(pages):
    pg.save(os.path.join(OUT, "seams_contact_sheet_%d.png" % (i + 1)))
json.dump({"fixed": [dict(e, crop=os.path.relpath(p, ROOT)) for e, p in items], "checked_not_seams": notes},
          open(os.path.join(OUT, "seams_all.json"), "w"), indent=1)
print("%d seams on %d pages, %d checked-not-seams" % (len(items), len(pages), len(notes)))
