# Jackets (outer garments) for set 4 pilots: the recipe and the settings that worked

Proven on the leather flight jacket (named the MAVERICK JACKET), 2026-11-03 (commits 250214873 concept, c5e53990c build, 38d2c7bbe hands).
Read this before making any new jacket, coat or other outer layer.

## The rules learned the hard way

| Rule | Why |
|---|---|
| **Cut it on the HARDSUIT first** (the Developer's call) | The bulkier suit. A jacket drawn on the casual and stretched over the hardsuit left the shoulder plates and gauntlets poking through (82 points); drawn on the hardsuit it fits both. |
| **Fit each suit separately** | One build per suit (`jk2_hardsuit_hd.glb`, `jk2_apose_web.glb`); changing one fit mustn't touch the other ("changing one mucks up the other"). |
| **GPT edits the hardsuit master, the jacket's own sheet as reference 2** | `art-inbox/aaMeshy Masters/_Base Female/BaldHardsuit_Female_v2_piping.png` first; "change ONLY one thing"; no headset / headband (pilots never wear them). |
| **Check the split parts by eye** | `auto` picks the biggest torso part only: it MISSED the two zips (separate small parts). Render the split coloured (see below) and pass the indices. |
| **`--gloved` for a figure in gloves** | The skin hunt at the cuffs read the leather's light creases as skin and dropped 129 faces: holes in the cuffs. |
| **Export WITH animations** (the script now does) | Without the wearer's own `Grip_` clips Set4Pilot doesn't know the mitten hand and the pack clips crumple the fingers ("why do mangled fingers keep returning"). Check: `grep -a '"name":"Grip_open"'` in the output GLB. |
| **Never scan the old build into the push's input file** | `data/clothing_clip/<build>.json` is the push's input; a scan of a pushed build overwrites it. Copy scans aside / `git checkout` them back. |
| **Stop pushing when it stops moving** | Round 2 barely moved the collar rim; a third would only balloon the fur. Judge by the textured view, not the count. |

## Steps (with the commands as run)

1. **Concept**: `IMAGE_MODEL=openai/gpt-image-2.5-sunburst node tools/gpt-room/sprite.mjs <out.png> 1536x1024 <prompt.txt> <hardsuit master> <jacket ref>`
   (the prompt is a FILE path). Two takes; prompt kept beside the sheet (`docs/art/pilots/set4/sheets/jacket/prompt_leather_hardsuit.txt`).
   Brief: the jacket worn OVER the armour, shoulders round over the plates, collar clear of the high collar, cuffs ending
   just over the gloves' wrist rings, roomy, never painted-on.
2. **Views**: `python tools/pilot_sheet_split.py <sheet> docs/art/pilots/set4/meshy_views <name> --gaps`
3. **Meshy**: `node tools/gpt-room/pilot_set_meshy.mjs --set=set4 --tris=30000 <name>` (raw + 30k remesh, task ids printed).
4. **Split the RAW task** by parts, with a prompt naming every part:
   `split('<name>_split', {taskId: <raw task>, prompt: 'the leather flight jacket with its fur collar, knit cuffs and knit waistband / the head and neck / the armoured flight suit under the jacket with its high collar / the armoured gloves / the knee plates / the boots', outDir: 'models-inbox/set4'})`
5. **Prep**: `blender -b -P tools/blender/kagari_meshy_prep.py -- models-inbox/set4/<name>_30k.glb assets/pilots/set4/<name>_figure.glb`
6. **Build** (`tools/blender/pilot_jacket_from_figure.py`), the master = the hardsuit:
   ```
   D=assets/pilots/set4
   # hardsuit
   blender -b -P tools/blender/pilot_jacket_from_figure.py -- $D/hardsuit_hd.glb $D/hardsuit_hd_rigged.glb $D/<name>_figure.glb models-inbox/set4/<name>_split.glb <parts> $D/<out>_hardsuit_hd.glb $D/hardsuit_hd_rigged.glb --gloved
   # casual
   blender -b -P tools/blender/pilot_jacket_from_figure.py -- $D/hardsuit_hd.glb $D/hardsuit_hd_rigged.glb $D/<name>_figure.glb models-inbox/set4/<name>_split.glb <parts> $D/<out>_apose_web.glb $D/apose_web_rigged.glb --fit-sleeves --gloved
   ```
   Leather jacket parts: `4,8,9` (the jacket and its two zips).
7. **Add to the clothing studio** (`CLOTHES` in `scripts/clothing_studio.gd`), Godot `--import`.
8. **Scan** (the push's input, the UNPUSHED build): `godot --headless --path . res://clothing_studio.tscn -- --cs-scan --cs=model:<0 casual|1 hardsuit>,cloth:<id>`
   writes `data/clothing_clip/<build>.json` (~15 s, all the lounge's clips).
9. **Push**, round 1: rebuild with `--push=data/clothing_clip/<build>.json --push-cuffs`; import; scan again into a
   second file (`<build>_r2.json`, copy it aside first so round 1's input is kept); round 2: rebuild with both
   `--push=<build>.json --push=<build>_r2.json --push-cuffs`. Rescan for the after numbers; restore round 1's file.
10. **Shots**: old vs new front / side / back, CLIP view, hands close (idle, walk) before showing.

## The settings (her 1.10 m frame, metres) and what they did

| Setting | Value | Where / why |
|---|---|---|
| `K` | 8 | skin: each jacket vertex blends the 8 nearest body vertices' weights (top 4 kept) |
| `TUCK_GAP` / `TUCK_REACH` | 0.005 / 0.05 | the body pulled 5 mm under the jacket between hem and collar foot; never the forearms, hands, head |
| `CUFF_LEN` | 0.035 | the last 3.5 cm of each sleeve drawn in round the wrist |
| `CUFF_GAP` | 0.004 (0.008 with `--fit-sleeves`) | cuff to wrist clearance; 4 mm let the casual's wrist poke through in the walk |
| `SHIFT_FULL` / `SHIFT_LEN` | 0.05 / 0.09 | `--fit-sleeves`: the lower sleeve moved onto the casual's forearm (it runs ~2-3 cm behind the figure's sleeve: moved 22-29 mm), in full over 5 cm, fading out 9 cm up |
| `SLIM` (`SLIM_LEN`, `SLIM_KEEP`) | 0.2 (0.045, 0.004) | `--fit-sleeves`: the casual's forearm slimmed 20 % under the cuff (the bent wrist showed through) |
| `PUSH_CLEAR` | 0.003 | each pushed spot ends 3 mm clear of the body's worst |
| `PUSH_SPREAD` | 0.015 | the push fades over 1.5 cm round each spot (no dents) |
| `PUSH_MAX` | 0.012 | cap per round (body); 2 rounds = up to 2.4 cm |
| `PUSH_CUFF_MAX` | 0.025 | `--push-cuffs`: the cuffs over the hardsuit's gauntlet rings |
| Studio `CLIP_NEAR` | 0.002 | yellow: the body within 2 mm under the item (also what the push includes) |
| Studio `CLIP_REACH` / `CLIP_SIDE` | 0.025 / 0.008 | a body vertex's nearest item point within 2.5 cm, within 8 mm of its normal line |
| Studio `CLIP_FACING` | 0.5 | only where the item faces the way the skin does (the hem's underside, the lapels' lining, opening edges gave false hits) |
| Studio `CLIP_SKIP` | head, neck_01, hands, fingers | skin meant to show |
| Studio `SCAN_CLIPS` | idle, walk, jog, sitting idle / talking, idle talking, smoke rest / drag, hold, sip | 24 steps each + rest |

## Results to beat (points the body comes through in any lounge clip, deepest)

| | casual | hardsuit |
|---|---|---|
| Old jacket (cut on the casual, 1 push) | 21 (6.8 mm) | 82 (24.7 mm) |
| New (cut on the hardsuit), as built | 43 (23.6) | 73 (22.7) |
| + push round 1 | 21 | 45 |
| + push round 2 | 17 (20.5) | 36 (21.5) |

What's left on the leather jacket: the fur collar's inner rim against the hardsuit's high collar ring and the back of
the neck; nothing shows in the textured view.

## Props in the hand (the same studio)

Hold placements: `data/prop_holds.json` (the studio's SAVE HOLD: cm / degrees off `hand_r`), read by `Set4Hold`.
Place them with the prop's LOUNGE clip running (SMOKE REST for smokes, HOLD for cans / mugs; the studio switches to it
when a prop is picked): placed on the idle's hanging hand, a can lay on its side once the forearm came up.

## The BOMBER JACKET (green MA-1), 2026-11-04: the recipe run as written

Concept `sheets/jacket/bomber_hardsuit_take2.png` (prompt beside it; reference 2 = the old casual sheet `bomber_take1.png`),
views `bomberhs_*`, raw task `01a1a5cf-f2dc-7095-9706-36658e1a27a4`, split into 11 parts: the jacket is ONE part
(`1`, zip and sleeve pocket included). 8.8k tris. Builds `bm_hardsuit_hd.glb` / `bm_apose_web.glb`, same flags as above.

| | casual | hardsuit |
|---|---|---|
| As built | 44 (18.1 mm) | 71 (17.9) |
| + push round 1 | 21 | 22 |
| + push round 2 | 10 (22.9) | 21 (16.8): round 2 barely moved it, stopped |

Before / after: `jacket/bomber_before_after.png`.

## PUFFA JACKET (navy) and PINK SHERPA JACKET, 2026-11-04

No casual sheet first: the concept drawn straight on the hardsuit master from a text brief (one reference image),
`prompt_puffa_hardsuit.txt` / `prompt_cute_hardsuit.txt`, take 2 of each. Jacket part: puffa `2` (of 11), pink `10`
(of 11, its sherpa collar and cuffs included). Builds `pf_*` (14.9k tris), `ct_*` (10.6k).

| | casual | hardsuit |
|---|---|---|
| Puffa as built / r1 / r2 | 108 / 64 / 44 (24.5 mm) | 87 / 40 / 23 (23.2) |
| Pink as built / r1 / r2 | 19 / 3 / 0 | 30 / 12 / 0 |

The puffa's casual leftovers are at the hem's elastic band against the jeans' waistband; the pushed hem reads a little
lumpy from behind. Bulky padded jackets clip the most. FIXED with `--hem-flare` (2026-11-04, the Developer: "fix the hem"): the hem band
left out of the push and flared out as one smooth ring instead (how far each way round from the first scan, allowing for
the upward-facing ledge over the elastic band, up to 4 cm). Casual rebuilt with
`--push=pf_apose_web.json --push=pf_apose_web_r2.json --push-cuffs --hem-flare`: 38 points left (24 mm), the hem ones on
that ledge's top, hidden under the baffle above; the hem reads clean and even. Shot `jacket/puffa_hem_fix.png`.
Use `--hem-flare` on any jacket whose hem goes lumpy from the push.

## TWO VERSIONS PER JACKET (the Developer 2026-11-04: "you are supposed to do two versions rather than ram the same jacket on both bodies")

Each jacket gets its own concept + Meshy model on EACH body: the hardsuit master as above, and the casual master
`art-inbox/aaMeshy Masters/_Base Female/BaseCasualFemaleBald_Apose.png` (sleeveless: bare arms) with the hardsuit sheet as
reference 2 for the design (`prompt_<name>_casual.txt`). Casual build from its own figure:
`pilot_jacket_from_figure.py -- $D/apose_web.glb $D/apose_web_rigged.glb $D/<name>cs_figure.glb models-inbox/set4/<name>cs_split.glb <parts> $D/<out>_apose_web.glb $D/apose_web_rigged.glb --no-tuck-neck-arms`
(no `--fit-sleeves`: the sleeves were drawn round her own arms). Check the split keeps her HANDS as their own parts
(name "the left bare hand / the right bare hand" in the split prompt); then pass `--gloved` too, which turns off the
skin-coloured cuff drop (it also took pink and cream cloth for skin).

New build options from the boleros: `--no-tuck-neck-arms` (low open necklines showed the suit's collar ring crumpled
by the tuck; the casual's upper arms spiked through loose sleeves), `--repaint-blue` (Meshy painted the suit's blue
collar ring inside a jacket's collar), `--sleeve-clear` (sleeves moved out of her arms at rest, where the scan's points
miss: untested to the end).

## BOLEROS: SHELVED 2026-11-04 (the Developer: "shelve the boleros for now too much hassle")

Rose tweed bolero (`bl_*`, concepts `bolero_hardsuit_take2` / `bolero_casual_take1`) and black cropped jacket (`mb_*`,
`mbolero2_hardsuit_take1` / `mbolero2_casual_take1`; the first slim-sleeved `mbolero_*` dropped). Where they stand:
both hardsuit fits clean (bl 23 points, mb 4); men's casual clean from its own casual model (4); ladies' casual from
its own model (re-split `bolerocs_split2`, part 1) intact but her forearms still show through the back of the sleeves
at rest and a cream shard hangs off the right cuff. Studio entries marked (SHELVED).

## MALE BODIES (2026-11-04)
- Male hardsuit = v2 (`BaldHardsuit_Male_v2.png`, the casual master dressed in the suit so the arms and hands match the
  casual's exactly). Jacket concepts on it use the old male sheet only as the design reference ("NOT its arm pose").
- Hardsuit build: `--gloved --no-tuck-neck-arms`, two push rounds with `--push-cuffs`. When Meshy's split only keeps the
  cuffs together with the gloves (the pink sherpa), take those parts too and add `--drop-glove`.
- Casual build: NO `--gloved`, NO `--no-tuck-neck-arms` (his bare biceps came through the sleeves as skin patches), and
  `--sleeve-clear`; two push rounds with `--push-cuffs`.
- Pass every set of studio shots to GPT for a QC before showing them.
