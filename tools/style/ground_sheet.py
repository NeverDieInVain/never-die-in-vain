"""Ground iteration sheet: the reference (whole + its foreground crop) over rows of ground_iter shots.
python tools/style/ground_sheet.py DIR OUT.png TAG [TAG ...]  (each TAG a row: low | foot | over)"""
import sys
from PIL import Image, ImageDraw, ImageFont
d, out, tags = sys.argv[1], sys.argv[2], sys.argv[3:]
W = 640
ref = Image.open("docs/art/style/painterly_concept_option3.png").convert("RGB")
crop = ref.crop((0, 470, 836, 941))
try:
    font = ImageFont.truetype("arial.ttf", 22)
except Exception:
    font = ImageFont.load_default()
def fit(im, w=W):
    return im.resize((w, int(im.height * w / im.width)), Image.LANCZOS)
rows = [[("REFERENCE", fit(ref)), ("REFERENCE: foreground", fit(crop)), ("", None)]]
for t in tags:
    rows.append([(f"{t}: {v}", fit(Image.open(f"{d}/{t}_{v}.png").convert("RGB"))) for v in ("low", "foot", "over")])
H = 360
sheet = Image.new("RGB", (W * 3, H * len(rows)), (20, 20, 22))
dr = ImageDraw.Draw(sheet)
for r, row in enumerate(rows):
    for c, (lab, im) in enumerate(row):
        if im is None:
            continue
        sheet.paste(im.crop((0, 0, W, min(H, im.height))), (c * W, r * H))
        dr.rectangle((c * W, r * H, c * W + dr.textlength(lab, font=font) + 10, r * H + 28), fill=(0, 0, 0))
        dr.text((c * W + 5, r * H + 3), lab, fill=(255, 220, 120), font=font)
sheet.save(out)
print(out)
