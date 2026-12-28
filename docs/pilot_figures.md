# Pilot figures (3D): the fortified suit and the new bodies (2026-10-13)

The Developer: remove the headband; keep the current outfit as a "generic/standby flight harness";
model the lore-accurate fortified suit from the concept art; the pilots were too tall and looked
like skinny beanpoles, so make them shorter and normal human proportions; female / male bodies
(hourglass vs broader shoulders), a realistic modest bust under the suit as a visual cue.

Code: `scripts/pilot_figure.gd` (PilotFigure). Authority sheet: `docs/art/pilots/fortified_suit_concept.png`.

## Outfits (`look["outfit"]`)

- **fortified** (the default everywhere): black bodysuit; charcoal plates (faceted six-sided
  pauldrons with a flared band, a yoke round the chest, flank and hip plates, a dark plate back and
  back unit, outer thigh plates, big knee plates, shin guards, armoured boots with toe caps,
  forearm guards, cuffs, a plate on the back of each black glove); the glossy blue-violet chest
  panel (its own gloss ramp in the atlas, following the bust / pectorals); the high collar with
  the blue gem; the blue-lit head units at the ears (on meme heads too) instead of the headband;
  blue lights on pauldrons, forearm guards, shin guards, toes, back unit. The lights glow through
  an emission mask of the atlas layout (one material, no extra draws). Everyone wears the lore
  colours; the pilot's own colour (`look["suit"]`) is the stripe round each pauldron's rim (gold
  for officers, whose plates are a shade darker). The cockpit's own arms and body
  (`scripts/cockpit_dress.gd`) match: black sleeves, charcoal guards, black gloves, blue-lit wrist
  cuffs, the blue chest panel.
- **harness** — the generic/standby flight harness: the old navy suit, armoured vest, webbing,
  belt and shoulder domes in the pilot's colour, on the new bodies, with no headband (and no
  temple pod). Not worn anywhere by default: it's for standby / ground roles later
  (`PilotFigure.make({..., "outfit": "harness"})`); `--pilot-outfit=harness` (or `fortified`)
  forces every figure for tests and comparisons.

- **meshy** / **meshy_full** — the hybrid: the Meshy-generated body and suit on this rig, with our
  procedural head (or Meshy's own head). `docs/pilot_hybrid.md`. `PilotFigure.DEFAULT_OUTFIT` is the
  switch between the procedural fortified suit and the hybrid.

## Bodies

| | old | new |
|---|---|---|
| women | 1.67 m, long thin legs | **1.56 m**: legs ~50% to the hip joint, narrower shoulders, waist 0.21 m, hips 0.36 m, a modest bust (~5 cm swell) under the chest panel, arms held a little out past the hips |
| men | 1.74 m | **1.65 m**: shoulders 0.40 m, chest 0.36 m, a straighter waist, thicker arms (x1.14) and legs, pauldrons x1.1 |

A straight 15% cut gives 1.42 / 1.48 m: child-sized next to the 1.75 m infantry and the hangar,
so the cut is about 6% in height, while the shorter legs, fuller limbs and trunk, and a smaller
head (x0.92, about 6.9 heads) make the figure read much less tall. To go further, change
`_rig_of` (the legs and trunk) and `"height"` together.

## Adapted for the new size

- `PilotMech.FOOT_EYE` 1.7 -> 1.5 m (first person on foot; the props' collision height).
- DebugScenes' foot_chase camera: over the shoulder at 0.84 x the figure's height (was a fixed 1.45 m).
- Embark's cameras look at the figure's chest (0.95 m, was 1.1).
- SoldierInCam's diorama scales the figure to 1.45 m, keeping its framing; BreachScene already
  scales to PILOT_H (2 m, bigger than life for the feed).
- The "sit" pose sits at the new lower-leg length; the walk, run, climb and squirm poses are unchanged.
- Pivots are unchanged (body, hips, torso, head, arm_l/r, elbow_l/r, leg_l/r, knee_l/r), so
  BreachScene's bitten-off parts, HangarBase's lifts and Embark's climb work as before.

## Budget

Near about 3,000-3,500 tris (the hair is ~1,500 of it; the harness ~3,050), far about 750,
built once per look (~15-20 ms) and cached; no new per-frame work.

## Previews

`tools/preview_pilot3d.gd -- OUT ids [turn]`: `fem` / `man` are the concept's PILOT 01 / 02; any
id + `:harness` wears the harness; `turn` writes `pilot_turnaround.png` (the concept beside a row
per id: the lobby chibi, front, 3/4, side, back with a height ruler at 0.1 m marks, a close 3/4 of
the head and chest) and a per-part tri breakdown.

## Refinements (2026-10-13, the Developer's review of the turnaround)

1. **Pauldrons flatter** ("too round"): three straight-walled, flat-topped six-sided plates stepping
   down over the shoulder (a cap, a wider plate under it, a flared rim with the pilot's stripe), a
   flat face to the front; no dome.
2. **Bust** ("flat as pancakes"): a per-figure `look["bust"]` 0..1 (a 0.045 m swell at 0, 0.09 m
   at 1); unset, `PilotFigure.bust_of` gives 0.45..0.75 from the look itself (each pilot a little
   different, always the same). The chest panel (finer rows now) and the yoke follow the shape.
3. **Faces** (the portraits' style, no dopey eyes): narrow almond eyes, the outer corner higher, a
   heavy upper lid with a thick lash line and an outer flick, the iris cut by both lids with a small
   highlight; low straight brows angled down to the nose; a small nose and mouth; a narrower, more
   angular jaw and chin (`_skull_secs`).
4. **Sleeker limbs**: ten sides round each limb near (far LOD unchanged), tapered: narrow wrists,
   elbows, knees and ankles, the forearm, calf and thigh swelling between; the forearm guards, knee
   plates, shin guards and the plate over the knee are curved shells on the limb's surface, not
   flat boxes.

**Bust shape, round not pointed** (the Developer: "boobs that don't look like they can put out
someones eyes, and showcase the min and max size range"): each side is a broad soft dome,
(1 - r^2)^1.5 above the fullest point (the long gentle slope from the upper chest) and
(1 - r^2)^1 below it (a fuller, rounder lower half and underside), over a wide ellipse (0.6 rad
round, 13.5 cm tall) that meets the ribs, sides and underarm with no crease and has no apex point;
the two blend by a soft max (a slight separation in the middle on the body; the chest panel blends
fuller and drapes across). The torso's front is meshed finer than its back (14 columns, rows every
2 cm through the bust) so the silhouette reads as a curve. The range: look.bust 0..1 = a 4.0 to
9.0 cm swell (default 0.45..0.75 per pilot = 6.3..7.8 cm). Showcase:
`tools/preview_pilot3d.gd -- OUT fem bust` -> OUT/bust_range.png (0, 0.5, 1 in side, 3/4, front).

Budget then: female ~4,250 near (long hair to ~4,550), male ~4,000, far ~770.

## Closer to the concept: five rounds with GPT (2026-10-13)

The Developer: "getting the ingame model closer to the 2d concept art as possible, run passes by
GPT for feedback". Each round: `tools/preview_pilot3d.gd -- OUT fem,man cmp` -> OUT/pilot_compare.png
(the concept's own PILOT 01 / 02 | ours front | 3/4 | side | chest close-up | forearm close-up),
posted with the concept to GPT (gpt-room "main"), the worthwhile points applied. GPT's match:
round 1 55-60%, round 2 72%, round 3 80%, round 4 87%, round 5 91% ("approve the model and move
on ... another comparison-sheet iteration is unlikely to produce a meaningful return").

What changed:
- **Material**: a matte suit, satin plates, a controlled gloss on the chest plate: GGX specular and
  a rim through an atlas mask (R rim, G its tint, B roughness; the face, hair and gloves matte),
  the same one material. The lights ~25% dimmer.
- **Pauldrons**: after domes, curved shells and too-big prisms (the Developer: "absurdly huge, they
  need trimming right down"), two small angular plates hugging the shoulder ball, barely an arm's
  width out: a flat top, a short downward wedge, a thin lower plate with the pilot's stripe; the
  shoulder line only a little wider than the torso. Any V-taper comes from the waist.
- **Chest plate**: one faceted shell (flat-shaded patches), the woman's bridging the bust as one
  shield (`T.bridge`), clipped upper corners, a concave top, a thick lower edge in a charcoal frame;
  the man's a narrower, taller faceted pentagon.
- **Torso**: waists pinched; segmented abdomen plates narrowing to the pelvis, inward seams, flank
  panels; oblique hip plates (no "shorts"); a slimmer, darker, angular collar, a smaller gem.
- **Arms**: slimmer, pinched above the elbow; small upper-arm plates; gauntlets wrapped round the
  outer front, broad at the elbow, cut diagonally at the wrist, a raised blue triangle; broader,
  shorter gloves with a thumb.
- **Legs**: 5 cm longer (1.61 m women / 1.70 m men, from 1.56 / 1.65); fuller high thighs, a
  pinch below the knee; front and outer thigh plates; small lighter inset knee plates; a long blade
  down the outer calf; narrower, longer-toed boots with toe caps and armoured sides; lit bevels
  (`edge()`) on the plates' edges.

Budget: near ~4,450 (men) to ~4,700 (women), long hair up to ~5,000; far ~730-840 (unchanged);
harness ~3,600-3,750. Built once per look (~30 ms) and cached; no per-frame cost.
