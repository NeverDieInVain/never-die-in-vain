# EXcaliburK117's TSF models: conversion notes and the standard import process

**This is the standard process for bringing in any of his models** (the Developer 2026-11-10): find the joints from his black
joint pieces, move the jump units onto the pelvis, turn the inside-out side the right way out, slide the legs in along the hip
axle leaving a sliver of the bar, lengthen the legs (shins most), then rig, animate and export as below.

The creator's 3D models are free to use **with credit** (CREDITS.txt). **Written permission, 2026-11-12** (his reply to the Developer): all his Sketchfab TSF models are openly released; use in the game is fine, no fee; credit with a link to his Sketchfab page (https://sketchfab.com/EXcalibur117). He may take on reproductions (e.g. F-15/Kagerou, Shiranui) on the condition that the result is released publicly as an open asset; he takes no paid contracts, only optional donations (the Developer's own call, never through the game). The first one in is his first-generation F-4, the Type-77 Gekishin (F-4J) in Japanese service
(`art-inbox/kagerou/sketchy/muv-luv-f-4-phantom-tsf.zip`, `source/F4-TSF.fbx`). The Developer reckons all his models share one
scale and build, so the same fixes should carry over to the next one.

## What his models are like (the F-4)

- **About 17.4 m tall**, Blender units in metres, facing **-Y**, Z up, soles at about 0.11 m.
- **99 rigid parts in one parent hierarchy** rooted at the pelvis (`Cube.001`), with Chinese default names (`立方体.NNN` = cube,
  `柱体` = cylinder, `平面` = plane). No armature, no weights.
- **Every object's origin is at the world origin**, so the hierarchy says nothing about where the joints are. The joints are
  found from his **black joint pieces** (material `关节黑`), which sit at each hip, knee, ankle, shoulder and elbow.
- **Fingers**: five per hand, three segments each, modelled already curled into a fist.
- **Jump units** were parented to the thigh in his hierarchy, so they would swing with the leg. We move them onto the pelvis.
- **His right side is mirrored from the left with the faces inside out** (32 parts on the F-4). In the game they show
  see-through; the exporter flips any part whose faces point inward.
- **Proportions**: hips at 58% of the height, the same as our current Kagerou. The Developer's eye says a TSF should be closer
  to 2/3 legs.
- **Wide A-stance**: hips about 1.8 m out, ankles about 4 m out.
- **Materials** (flat colours, no textures): `基础色` base, `基础色.00N` darker base, `关节黑` joint black, `高光青` cyan highlight,
  `金属色` metal, `喷口` nozzle. Mapped to the game's livery colours lt / dk / fr / glow / groove / intake.

## What we changed on the F-4 (2026-11-10, in order)

1. **Joints and skeleton**: placed on the black joint pieces; one bone per rigid part group (20 body bones, 15 finger bones a
   hand, a gun bone a hand, two ball-joint bones per jump unit).
2. **Shoulder blocks ride the upper arms** (as the new Kagerou's pauldrons do), so they swing with the arm.
3. **Legs slid in 0.15 m** along the hip axle, leaving a sliver of the bar showing so the thighs clear the pelvis.
4. **Legs lengthened 15%**: shins x1.20, thighs x1.09, stretched upright piecewise (feet untouched, everything above the hips
   raised). Hips now 11.3 m, the machine about 18.7 m, legs about 60%. To go further toward 2/3, raise `SHIN_K` / `THIGH_K`.
5. **Inside-out right side** turned the right way out on export.
6. **Knee hinge** straight across the machine (the near-straight, splayed rest legs made the hip-knee-ankle plane tilt and the
   shin swing round).

## The pipeline

- `tools/blender/f4_excalibur_rig.py <fbx> <out>`: the import, the fixes above (`LEG_IN`, `SHIN_K`, `THIGH_K`), the skeleton,
  walk / run / armed walk / armed run (the new Kagerou's gait from `kagerou_anim.py`), renders. Out: `art-inbox/kagerou/sketchy/rig/`.
- `tools/blender/f4_gimbal_test.py`: the jump units' collision-free ball-joint ranges.
- `tools/blender/f4_game_export.py <rig blend>`: the game's model (`assets/tsf/f4/`), and the joint table for `MechModel.RIG_F4`.
  After re-exporting, copy the printed numbers into `RIG_F4` and run Godot `--import`.
- In game: TSF style `"f4"`, debug scene TSF > MACHINES & LABS > F-4 TEST MACHINE. The jump units are fixed to the hips there so far.
- **THE DEFAULT TSF from 2026-11-11** (the Developer: "yes for now, then when I get more models imported we can change"): every pilot and flight flies it, the Kagerou ("k89") mothballed (SETTINGS "(OLD)", `--tsf=k89`). The one choice point is `MechModel.style_for(who)`; per-pilot / slot / flight / role models from `data/tsf_models.json`. Lore: 1st-gen on paper, so many upgrade lines by 1998 that it is quasi 2nd-gen; old, reliable, the workhorse.

For his next model: change the part names in `L` (the +X side's parts) at the top of the rig script, and check the legs,
materials and inside-out faces the same way.

## The J-16 (OD-J16 Lurking Dragon), 2026-11-11

The Developer picked it as the closest of his to the F-15 (big boxy shoulder blocks, heavy legs). 19.1 m, hips at 58% like the F-4.
It comes **flat**: most parts at the top of the hierarchy with their own origins, not chained like the F-4's. The rig script's
`MODELS["j16"]` names its parts and hangs the leg parts and the fingers in chains first (`leg_chain`, `fingers`), then the same steps run.
Its thighs already cover the hip axle (no slide in); the legs get the F-4's +5%. Jump units sit behind the hips on a ball mount.

Run: `blender -b -P tools/blender/f4_excalibur_rig.py -- <J16-TSF.fbx> art-inbox/kagerou/sketchy/rig_j16 j16` (the F-4 is still the default).
Not in the game yet.

## The F-16 (his WIP), 2026-11-11

In game as style "f16" (debug scene F-16 TEST MACHINE). Lore (the Developer): a 2nd-generation TSF, a lighter variant of the F-15
Eagle / Kagerou. Japan probably didn't use it, but it stands in for the F-15 family until he makes an F-15. Its feet are brought in
0.59 m for its narrower hips and its strides are 8% shorter for its shorter legs (`MODELS["f16"]` foot_dx, stride_k).

## The F-15 (the Type-89 / F-15J Kagerou), 2026-12-03

In game as style "f15": SETTINGS > TSF MODEL, the hangar's LOADOUT > MACHINE, debug scene TYPE-89 KAGEROU / F-15J TEST MACHINE.
The Developer: "keep his legs", "test machine / selectable by players from the hangar for now", "full livery system", its
animations "saved as its own variants as they will need slight tweaks probably".

It came as **his own work file**, not a released FBX (`art-inbox/kagerou/sketchy/F-15 fixed from excalibur 27-11-2026.blend`):
47 top-level parts with live modifiers and their own origins, the machine 20 m off the origin, each hand one mesh, no nozzle piece.

1. `blender -b "<his .blend>" -P tools/blender/f15_prep.py -- art-inbox/kagerou/sketchy/rig_f15/f15_prepped.blend`: modifiers
   applied, centred, the hands split into a palm and 15 finger segments, the jump units and their mounts into shells.
2. `F4_NORENDER=1 blender -b -P tools/blender/f4_excalibur_rig.py -- <f15_prepped.blend> art-inbox/kagerou/sketchy/rig_f15 f15`
   (`MODELS["f15"]`: no leg stretch; the knee at his shin's own pivot, the hips at his thighs'; the waist at the top of the pelvis).
3. `blender -b art-inbox/kagerou/sketchy/rig_f15/f15_excalibur_rig.blend -P tools/blender/f4_game_export.py`, the printed joints
   into `MechModel.RIG_F15`, then Godot `--import`.
4. `python tools/f4_decals.py f15` (its decal spots) and `python tools/f15_grips.py` (the F-4's posed holds re-fitted to it: the
   "f15" entry of `data/tsf_hand_grips.json`; from then on its own, the Pose Lab's saves on the F-15 replace them).

Its own: the gait tables and finger table in `assets/tsf/f15`, `RIG_F15`, the grips' "f15" entry, `ACCENT_ZONES` "f15".
Open: **the knee guard** (the long plate up the front of the thigh) rides the shin, as his pivot has it, so it stands out ahead of
the knee when the leg bends; **cockpit access (2026-12-05)**: the chest prow slides straight out 1.5 m on rails, from Giovanni Rossi's ("Nemo") cockpit model (art-inbox/kagerou/sketchy/nemo_type_xx/tinker.obj; credit him): f4_game_export.py F15_ACCESS cuts the prow off the hull at z -1.6 (the Developer's line, lower jaw included) as part "hatch", his rails as "hrail", his cabin as "cabin" in the room behind (decimated to ~2.5k tris); RIG_F15 hatch_slide / hatch_beats (1.5 m confirmed right); the strips either side of the prow slide out with it (F15_WIDE, part "hflank"; RIG_F15 hatch_flanks false = the first cut); rail_stages: the rails a three-stage drawer runner (fixed in the chest, a middle stage out half way, the rail with the prow); boards STANDING (board_kneel 0; the one-knee kneel_r / kneel_l kept); foot_fix (5.1 deg, 0.26 m) puts its raised heels flat; the telescoping pole hangs under the opening's left side on an arm from the rail (ladder_on "hrail", ladder x -1.5, pole_bracket), clear of the groin, legs and guns, drawn in to entry_sill so the step in is level; no eject door yet;
the pylons' places are the F-16's moved down, not tuned.

## The Type-94 Shiranui, 2026-12-12

In game as style "t94": SETTINGS > TSF MODEL, the hangar's LOADOUT > MACHINE, the Pose Lab, debug scenes TYPE-94 SHIRANUI TEST MACHINE
and SHIRANUI BESIDE AN F-4. The home-made one ("s94") stays in SETTINGS, marked OLD. From `art-inbox/kagerou/sketchy/Type-94 Shiranui.blend`:
the same geometry as his public Sketchfab release (CC-BY 4.0), so it goes in the public build, unlike the F-15.

1. `blender -b "<his .blend>" -P tools/blender/t94_prep.py -- art-inbox/kagerou/sketchy/rig_t94/t94_prepped.blend`. `SCALE` 1.06: as
   he modelled it only the antennas stood over the F-15 (the Developer: "taller than the f15 by a metre"). Standing straight, head /
   shoulders: F-4 17.3 / 17.5 m, F-15 18.6 / 18.8, Shiranui 19.5 / 19.9 (antennas 20.8).
2. `F4_NORENDER=1 blender -b -P tools/blender/f4_excalibur_rig.py -- <t94_prepped.blend> art-inbox/kagerou/sketchy/rig_t94 t94`
3. `F4_BAKE=1 blender -b art-inbox/kagerou/sketchy/rig_t94/t94_excalibur_rig.blend -P tools/blender/f4_game_export.py` (over 2
   minutes), the printed joints into `MechModel.RIG_T94` (and the intake floor into `MechV3.T94_RETRO`), then Godot `--import`.
4. `python tools/f4_decals.py t94`, `python tools/f15_grips.py t94` (the F-4's holds re-fitted to its arm and fist), then the cockpit's
   copy: `--debug-scene=cockpit_poser --cposer-hands=guns|support --tsf=t94 --fp-snap-grip` (`data/fp_gun_grip.json` "t94|...").

Gotchas: his left jump unit arm isn't the right's mirror (its ball floats): replaced by the mirror. The burnt metal is only the slot
between a jump unit's flaps and the intake (`dark_ends`, `DARK_Z`): its unit is deeper than the F-15's, so the axes have to be picked by
direction, not size, or the outer flap's grooves go dark too. The wrist and shoulder are his own pivots, not box middles (the knife
sheath is in the forearm's box).
Shots of any machines side by side, any livery or hold: `tools/tsf_sheet.tscn` (its header has the options).
Open: no cockpit hatch of its own (the plain lift in front of the chest) and no back plate for the eject.

## The WS-16C assault cannon, 2026-12-04

His WS-16C (`Asset Packs Purchased/excalibur/muv-luv_ws-16c_assualt_cannon_system.glb`, outside the repo, read-only) is the game's
**`ws16c`** (the Developer: "use excalibur's as the ws16c, rossi's keep under different name"; Giovanni Rossi's own WS-16 is
`ws16_rossi`, docs/rossi_models.md). Credit: EXcaliburK117, as his TSFs (CREDITS.txt).

- As it comes: 6 mesh parts under scaled empties, 3,240 triangles, four flat materials (two greys, a black, a glowing red on the
  sight's front panel), the muzzle along Blender's +Y, 7.7 units long.
- `blender -b -P tools/blender/ws16c_excalibur.py -- [--shots=recordings/rossi_guns]`, then Godot `--import`. **Not reduced**:
  every triangle his. The parts joined into one mesh "rifle" in the Type 87's frame (rifle units, the barrel along -z, the grip's
  top centre on (0, 0.82, -0.2); 1.55 rifle units a unit of his: 11.96 long, 7.4 m on the machine), unwrapped afresh, and baked as
  the Type 87 is (its palette by side-view regions, AO, edge wear, grime; his red sight panel and his black kept).
- Out: `assets/tsf/ws16c/ws16c.glb` (+ `ws16c_albedo.png`, `ws16c_orm.png`, 1024 px, written by Godot's import).
- **An asset only so far**: not in `WeaponMeshes.TYPES` / `POINTS`, no hand boxes. The foremost muzzle (the big lower barrel's
  mouth): `Vector3(-0.02, 0.77, -5.70)`.

## Reference renders (2026-11-12)

`docs/excalibur_ref/`: the original F-4 (Blender, as imported) against the in-game Gekishin, bare-handed: front, side, back, and
`compare_sheet.png`. Taken after the bare arms were fixed to match the original (the elbow hinge square across the machine, the
knife housings on the backs of the forearms; the hands in line with the forearms, `MechModel.BARE_HAND_TILT`). The Developer:
"looks better, save for reference later".
