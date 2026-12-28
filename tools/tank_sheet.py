"""A side-by-side review sheet for the Tank-class rebuild: the Developer's authority references next
to our renders (Blender stills or game captures), labelled.

  python tools/tank_sheet.py OUT.png "label=path" ["label=path" ...]  [--cols N] [--refs]

--refs puts docs/art/beta/refs/tank_ref_herd.webp and tank_ref_anime.webp first.
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))


def main():
	args = sys.argv[1:]
	out = args.pop(0)
	cols = 3
	if "--cols" in args:
		i = args.index("--cols")
		cols = int(args[i + 1])
		del args[i:i + 2]
	items = []
	if "--refs" in args:
		args.remove("--refs")
		items += [("REFERENCE: official herd", os.path.join(ROOT, "docs/art/beta/refs/tank_ref_herd.webp")),
			("REFERENCE: anime still", os.path.join(ROOT, "docs/art/beta/refs/tank_ref_anime.webp"))]
	for a in args:
		lab, p = a.split("=", 1)
		items.append((lab, p))
	cw, ch = 640, 520
	rows = (len(items) + cols - 1) // cols
	sheet = Image.new("RGB", (cw * cols, (ch + 30) * rows), (14, 12, 12))
	d = ImageDraw.Draw(sheet)
	try:
		font = ImageFont.truetype("arial.ttf", 20)
	except OSError:
		font = ImageFont.load_default()
	for i, (lab, p) in enumerate(items):
		im = Image.open(p).convert("RGB")
		im.thumbnail((cw - 8, ch - 8), Image.LANCZOS)
		x = (i % cols) * cw
		y = (i // cols) * (ch + 30)
		sheet.paste(im, (x + (cw - im.width) // 2, y + 30 + (ch - im.height) // 2))
		d.text((x + 8, y + 5), lab, fill=(235, 220, 200), font=font)
	os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
	sheet.save(out)
	print("sheet", out, sheet.size)


if __name__ == "__main__":
	main()
