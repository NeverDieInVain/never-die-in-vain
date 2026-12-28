# Type-89 rebuilt from scratch (MechModel style "t89n", round 4)

The Developer, 2026-10-14: "Meshy was TOO detailed; start from scratch, old work is no good; use that image as
a reference." The Meshy skinned body of rounds 1-3 (docs/tsf_t89_meshy.md) is gone (its GLB and rig.json
deleted); the style id and the hidden menu slot ("TYPE-89 NEW SKELETON (TEST)", `--tsf=t89n`) stay.

References (untracked, never committed):
- `models-inbox/t89n/simplifieddesign-GPT.png`, `simplifieddesign-GPT2-withsideon.png`: the design (front, side,
  back). A guide, not a spec ("YOU change as you see fit").
- `models-inbox/t89n/t89-simplified.fbx`: a Meshy 3D version of the design, used ONLY to measure (joint
  centres, sections, silhouettes), never cut up.
- `art-inbox/kagerou/shoulderinside.png`: the figure kit's shoulder (a hollow shell, the joint drum inside).

## How it's built

`scripts/mech_t89n.gd` (MechT89N.build), the v2 way: every armour plate is a MechV2 loft (chamfered, tapered,
faceted) recorded WHOLE on one pivot; each pivot's plates merge into one mesh (one draw per part, the shared
armour shader, MechModel's automatic mid LOD and far silhouette). No skinning.

Pivots: MechModel's own (hips, torso, hatch, head, arms, forearms, legs, shins, feet) plus MechT89N's:
- `ShoulderBlockL/R` (torso, at the shoulder): the shoulder unit, a thick-walled shell (top slab rising outward,
  closed octagonal outer cap, a front wall over the joint with the joint's hexagonal cap seated in it, a shorter
  back wall, open underneath and at the inner end onto a dark interior and an internal drum). Follows 30% of the
  arm's pitch, clamped to -9..+17 degrees (HAF and falls never swing it into the chest), nods a beat after
  each footfall.
- `HipGuardL/R` (hips, at the hip joint): the tall thigh plates, 80% of the thigh's forward swing, 25% back,
  60% of its splay; they kick out on each footfall.
- `FrontSkirt` (hips, hinged along its top edge): swings forward ahead of the leading thigh (75% past 15 deg).
- `Toe` (foot, hinged at the ball): kept flat on the ground as the heel lifts (gated by its height off the
  ground), so the foot rolls over the hinge.

Joints are seated (the Developer: "joints floaty and disconnected"): the knee drum turns inside a drum
housing on the thigh between two round cheeks on the hinge axis, its caps showing through them; the shin's top
is a cradle under it; the kneecap is pinned to the shin. The elbow the same (hood and cheeks). The hip ball sits
in a cup on the pelvis; the ankle drum is set into the foot's outer wall; the shoulder drum hangs under the
shoulder unit's front wall.

Surface: one smooth faceted shell per plate (the Developer: "a segmented look not present in the source"):
MechT89N marks its lofts `"shell"`; MechV2 writes facet value 0.8 for them and `shaders/mech.gdshader` gives a
shell no plate seams, rivet rows, edge chips, catch-light/crease or per-facet tone (grime, mottle, the odd
stencil and wear stay). Every other style is untouched (0.9 / 1.0 as before). Joint drums are 12-sided n-gon
lofts (MechV2 `_ring` takes `"n"`; the hexagonal shoulder cap is 6).

Paint: the Livery roles as every style (lt main, lo the legs, dk/fr dark and frame, red the accent, a pale
"pl" for face panels); `Livery.for_kagerou` gives the KAGEROU palette by default. Decals: shoulders (the units'
outer caps), legs (shin outer faces), chest (the breastplate), back (the backpack).

No jump units or pintles: `no_units` / `no_pintles` (their pivots stay, hidden).

## The skeleton (MechModel.RIG_T89N, MechT89N.J)

Measured off the Meshy simplified model (rendered and sliced in Blender at the design's scale: pod tops at
19.2 m) and the design sheets:

| joint (height above the soles) | first pass | after the Meshy fit |
|---|---|---|
| hip joint | 11.9 | 11.95 (hips node 12.45) |
| knee (at the thigh / kneecap seam) | 7.1 | 7.1 |
| ankle | 2.1 | 1.8 |
| shoulder | 16.3 | 16.9 (2.5 out, 0.65 back) |
| elbow (arm hanging) | 13.1 | 13.18 |
| palm (arm hanging) | 9.6 | 9.13 (hands to mid-thigh) |

Limbs: thigh 4.85, shin 5.3 (near-equal), ankle 1.8; upper arm 3.72, elbow to palm 4.05. Foot: 1.85 m behind the
ankle ("toe" key: MechModel._leg_h's sense, the sole behind), 2.8 ahead ("heel"), the toe hinge ("ball") 1.55
ahead and 0.35 up. `arm_out` 0.16 (the held arms wider), `crouch_splay` 7 deg (knees out in the crouch).
`cockpit` (0,-1.1,0.05): the cockpit block inside the slimmer chest (eye height stays Cockpit's 15 m).

## Budget

`tools/bench_tsf.gd`: ~12.8k triangles a machine (rifles included), 27 draws for one machine (v2: 11.2k, 35);
24 machines: 2.39 ms a frame, 32 draws (v2: 3.12 ms, 80).

## The gait (MechModel's planted IK gait, tuned for this rig)

New in MechModel (planted_gait styles only):
- Walk: the hull vaults over a near-straight planted leg (PG_VAULT 0.998 of the leg at mid-stance), lowest
  at the strike (PG_STRIKE_SPAN) with a load dip after it (PG_LOAD, fast in, slow out).
- `_pg_roll`: the sole rolls about the heel at the strike and about the toe hinge ("ball") at the toe-off, the
  ankle riding over the planted point (no slide); `_leg_h` knows the ball.
- Run: its own hull path (`_pg_hip`'s run: down onto the leading leg, a squat, a drive off a near straight
  trailing leg, a float with the whole machine off the ground: `_pg_float`); stance 0.2 of the cycle, reach
  0.38 / 0.58 of the leg, the heel tucked early in the swing.
- The chest nods after each strike and twists against the legs, the head stabilised against both, the guns
  dip a beat after each strike (more on the striking side, not while firing) and swing with the twist; the
  pelvis shifts and rolls over the planted foot (both taken back out of the legs so the feet stay put) and
  yaws in the run (`_pg_dx` takes the yaw out of the planted ankle).
- Planted soles slide 0.07-0.1 m (walk 13 m/s) and 0.08-0.14 m (run 33 m/s).

Cadence at the game's speeds: walk 13 m/s 1.39 steps/s, 9.4 m a step; run 33 m/s 1.47 steps/s, 22 m a step.

### Reviews (google/gemini-4-argon on 8x slow-motion cuts, tools: scratch review scripts)

Gemini samples video at ~1 frame a second, so a review gets 3 s of the gait slowed 8x. Its scores are noisy
(+-1 on the same clip) and strongly swayed by the prompt: with the measured numbers in the prompt the walk
reached 8.5 and the run 8 (rounds r9/r14 and r10); without them the same kind of clip scores 4 and the text
contradicts the clip (it misses the heel strike, the gun dip). A/B comparisons flip with left/right. Treat
the scores as a rough signal; the Developer's art-director reviewer judges motion.

Walk 13 m/s: 3.5 -> 4 -> 4.5 -> 5.5 -> 7.5 -> 7.5 -> 8 -> 8 -> 8.5 -> 8 -> 8 -> 8.5 (with numbers).
Run 33 m/s: 4 -> 7.5 -> 5.5 -> 4 -> 8 -> 8 (two reviews); on the round-11 rig 6.5 / 5.5.

Speeds: 13 m/s is a run for a machine this size (Froude ~1.5); the walk reads heavier slower. Recommendation for
the Developer (gameplay decision): a walk of ~8-9 m/s and a run of ~20-25 m/s would look heavier; untested
in play, the gait adapts to whatever --walkspeed / --runspeed (PilotMech's speeds) say.

## The look (GPT against the original reference, every round)

`tools/preview_t89s.gd` (orthographic turnaround: the design's A-pose with open hands, or the game's stance),
a scratch compare script (the design's front/side/back over our front/3-4/side/back at the same height) and a
silhouette-IoU script against the Meshy model's renders.

GPT (overall): 7.2 -> 7.8 -> 8.3 -> 8.7 -> 9.0; strict proportions/silhouette: 8.5 -> 9.1 -> 9.3 -> 9.5 (style
9.4); the Developer's four notes round: 8.7. IoU vs the Meshy model: 0.68 -> 0.75 (0.72 with the bigger shoulder
shells). The Developer's own notes (seated joints, no invented segmentation, wedge feet, the shoulder shell)
and an art-director reviewer (4 -> 5.5, the knee the gate) outrank GPT.

## Tools

- `tools/preview_t89s.gd OUT.png [ref|game] [grey|game] [STYLE]`: the turnaround.
- `tools/preview_t89s_moves.gd OUT.png [STYLE]`: every movement as a contact sheet (stand, crouch, leg jump,
  hover legs, NOE, HAF, firing, reload, sidestep, turning, knock-down, get-up, limb loss, hatch open).
- `tools/preview_t89n_skin.gd OUT.png MODE [SPEED] [STYLE]`: cycle strips, `joints` (knee 0/30/60/90, ankle
  +-30, the hip at 0 and 60 from behind), `video` (the side-on Movie Maker clip, now 20 deg round to the front).
- `tools/preview_tsf_skeleton.gd --tsf=t89n`: the skeleton overlay.

## Open

- The run on the final rig scores lower than on the first-pass rig in Gemini's eyes; needs the reviewer's
  judgement and maybe another tuning pass.
- The generic knock-down / get-up keyframes (kneel with the rifles through a thigh) are MechModel's, shared by
  every style.
- Hip magazine racks: MechModel's game feature; moved to sit by the hip guards (`rack`).
