#!/bin/sh
# Rebuilds assets/sprites/pilot_heads_gptc48.png (the refined pilots' heads, Chibi.GPT_C48_HAIR order) from the
# Sunburst takes in docs/art/pilots/gpt_heads/takes/: each row's own neck line (--neck-y, measured per take), one
# scale for all (--f, the approved bob's), no blush, the old 2-pixel mouth. Then run Godot --import.
#   sh tools/pixel_heads/build_gpt_c48.sh
set -e
T=docs/art/pilots/gpt_heads/takes
O=$(mktemp -d)
row() { python tools/pixel_heads/gpt_heads.py "$T/$2" "$O/$1" --neck-y="$3" --f=7.995 --no-blush --old-mouth > /dev/null; echo "$1"; }
# (later rows: the neck line measured off the take, women -6 rows, men -2, the offsets the first ones were approved at)
auto() { python tools/pixel_heads/gpt_heads.py "$T/$2" "$O/$1" --neck-auto="$3" --f=7.995 --no-blush --old-mouth > /dev/null; echo "$1"; }
row bob f4_chibi_refine_take1.png 508
row long hair_long_take2.png 484  # (3 px lower than the take's line: its neck matches the bob's, 2026-10-28)
row lowpony hair_lowpony_take2.png 508
row wolf hair_wolf_take2.png 508
row buns hair_buns_take2.png 508
row m_short m0_chibi_refine_take1.png 520
row m_crew hair_m_crew_take1.png 520
row m_undercut hair_m_undercut_take1.png 516
row m_shaggy hair_m_shaggy_take1.png 526
row m_slick hair_m_slick_take1.png 515
row mo_short m_older_take1.png 522
auto mo_crew combo_mo_crew.png -2
auto mo_undercut combo_mo_undercut.png -2
auto mo_shaggy combo_mo_shaggy.png -2
auto mo_slick combo_mo_slick.png -2
auto fo_bob f_older_take1.png -6
row fo_long combo_fo_long.png 484
auto fo_lowpony combo_fo_lowpony.png -14
auto fo_wolf combo_fo_wolf.png -22
auto fo_buns combo_fo_buns.png -14
auto a2_lowpony adult2_lowpony.png -6  # (trial: adult style 2)
auto a3_lowpony adult3_lowpony.png -6  # (trial: adult style 3)
python - "$O" <<'PY'
import sys
from PIL import Image
o = sys.argv[1]
names = ["bob", "long", "lowpony", "wolf", "buns", "m_short", "m_crew", "m_undercut", "m_shaggy", "m_slick",
         "mo_short", "mo_crew", "mo_undercut", "mo_shaggy", "mo_slick", "fo_bob", "fo_long", "fo_lowpony", "fo_wolf", "fo_buns",
         "a2_lowpony", "a3_lowpony"]
at = Image.new("LA", (48 * 20, 64 * len(names)), (0, 0))
for i, n in enumerate(names):
    at.paste(Image.open(f"{o}/{n}48.png").convert("LA"), (0, i * 64))
at.save("assets/sprites/pilot_heads_gptc48.png")
print("saved assets/sprites/pilot_heads_gptc48.png")
PY
# (the Developer 2026-10-28: every woman's side profile is the mature low ponytail's face, pixel for pixel; only the
# hair differs: rows bob, long, lowpony, wolf, buns, fo_bob, fo_long, fo_wolf, fo_buns from fo_lowpony (row 17))
# (the Developer 2026-10-28, "a baldy head version and layer hair onto that": the veteran women's face, every view,
# from one bald head (bald_fo_take1.png); each veteran row keeps only its hair over it; then the young rows' side
# profile from that face)
python tools/pixel_heads/gpt_heads.py "$T/bald_fo_take1.png" "$O/bald_fo" --neck-auto=-6 --f=7.995 --only=48 --no-blush --old-mouth > /dev/null
python tools/pixel_heads/layer_hair.py assets/sprites/pilot_heads_gptc48.png "$O/bald_fo48.png" 15 16 17 18 19
python tools/pixel_heads/side_face_swap.py assets/sprites/pilot_heads_gptc48.png 17 0 1 2 3 4
# (the Developer 2026-10-30: Tachibana's and Kurenai's own heads, rows "tachibana" and "kurenai", appended last)
python tools/pixel_heads/named_heads.py "$O"
rm -rf "$O"
