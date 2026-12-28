#!/bin/sh
# THE 45 PX HEADS FROM ONE BALD BASE (the Developer 2026-10-31: "a baldhead version with a similar hair positioning thing
# so we can fit on new hairstyles without mega hassle"). Every take here was drawn by Sunburst ON the pixel grid
# (tools/pixel_heads/head_template.py), so nothing is fitted or picked by hand: the grid's neck point is the seam.
#   the bald base: prompt_bald_grid70.txt on grid70_blank.png + grid70_master.png -> takes/bald_grid70_take*.png
#   a hairstyle:   prompt_hair_grid70.txt ({HAIR} = the style) on grid70_bald_master.png (+ a style reference)
#                  -> takes/hair_grid70_<style>_take*.png, then add a line below
# Each style keeps only its hair, laid over the bald base's face (layer_hair.py --face-lock: the face is never covered
# from the brows down), so every style has the same face.
#   sh tools/pixel_heads/build_hair70.sh [out atlas, default shots/pilot_heads_c70_preview.png]
# (rows in this order; the game's Chibi.GPT_C70_HAIR must list the same names to use them)
set -e
T=docs/art/pilots/gpt_heads/takes
OUT=${1:-shots/pilot_heads_c70_preview.png}
O=$(mktemp -d)
conv() { python tools/pixel_heads/neck_seam.py build "$T/$1" "$O/$2" --size=70 --scale=6 --grid --no-blush --fine-face > /dev/null; }
conv bald70v3_take1.png bald  # (the bald base, 2026-11-01 v3 from scratch: one take)
python tools/pixel_heads/symmetric.py "$O/bald70.png" --cell=70x92 > /dev/null  # (front and back mirror-symmetric)
NAMES=""
style() { conv "$2" "$1"; python tools/pixel_heads/layer_hair.py "$O/${1}70.png" "$O/bald70.png" 0 --cell=70x92 --no-shift --strands --face-lock > /dev/null; NAMES="$NAMES $1"; echo "$1"; }
style bob hair70b_bob_take1.png  # (2026-11-01: the five women's styles over the v2 bald base)
style long hair70b_long_take1.png
style lowpony hair70b_lowpony_take2.png
style wolf hair70b_wolf_take1.png
style buns hair70b_buns_take1.png
python - "$O" "$OUT" $NAMES <<'PY'
import sys
from PIL import Image
o, out, names = sys.argv[1], sys.argv[2], sys.argv[3:]
at = Image.new("LA", (70 * 20, 92 * len(names)), (0, 0))
for i, n in enumerate(names):
    at.paste(Image.open(f"{o}/{n}70.png").convert("LA"), (0, i * 92))
at.save(out)
print("saved", out, "rows:", " ".join(names))
PY
python tools/pixel_heads/neck_seam.py audit "$OUT" --size=70 --names=$(echo $NAMES | tr ' ' ',') | tail -1
rm -rf "$O"
