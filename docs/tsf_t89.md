# TSF t89: the Type-89 Kagerou

A second TSF on the Raijin's rig: `MechModel.style == "t89"`, built by `scripts/mech_t89.gd`
(`MechT89.build_kagerou`). It uses the same skeleton, pivots, animation, hooks and draw layout as v2
(`scripts/mech_v2.gd`). Only the armour on each pivot is new, made the v2 way: lofted, chamfered, tapered
panels with panel lines in the vertex colour, merged into one mesh per rigid part.

- **Concept:** `docs/art/tsf/type89_kagerou_concept.png`. It is the authority for styling, colours and details.
- **Proportions reference:** the canonical Type-89 (the Developer's, untracked: `art-inbox/type 89 -
  reference.webp`). It guides silhouette and proportions: the long, flat-topped horizontal shoulder blocks,
  massive thighs, long tapered greaves and big broad feet.
- **Mount pylon concept:** also the Developer's, untracked: `art-inbox/mountpylon-conceptart*.png`.
- Sheets (copies in `builds/trailer/tsf/t89/`; round 4's in `builds/trailer/tsf/t89/round4/`):
  - `docs/art/tsf/t89_concept_vs_model.png`: the concept's front, side and back over the model's front, 3/4,
    side and back, standing, with the pintle cannons hidden. The builds copy (`round4/concept_vs_t89.png`) also
    shows the untracked reference in the 3/4 slot.
  - `docs/art/tsf/t89_round4.png`: round 3's front, round 4's front and the concept's.
  - `docs/art/tsf/t89_idle_stance.png`: the idle stance, round 3 (crouched) against round 4 (upright), front and side.
  - `docs/art/tsf/mount_pylon_sequence.png`: our deploy sequence, t89 and v2. The builds copy
    (`round4/mount_pylon_sequence.png`) also shows the untracked concept's sequence above them.
  - `docs/art/tsf/t89_pintle_clearance.png`: the deployed cannon at the aim limits, the EMPTY cradle, stowed.
  - `docs/art/tsf/t89_pintle_heights.png`: the pintles stowed and deployed, round 3 against round 4.
  - `docs/art/tsf/t89_round3.png`: round 2's front, round 3's front and the concept's, with the pelvis and
    skirt measurements.
  - `docs/art/tsf/t89_units.png`: the jump units close up, round 3 and round 4.
  - `docs/art/tsf/t89_pintles.png`: the cannons on the Kagerou's own mounts, stowed and deployed.
  - `docs/art/tsf/t89_empty_pintles.png`: the EMPTY pintle load, stowed, deployed, and laying on the aim.
  - `docs/art/tsf/t89_v2_vs_t89.png`: v2 and t89 standing, in the NOE glide and firing.
  - In game (`builds/trailer/tsf/t89/ingame/`): `t89_ingame_front.png` and `t89_ingame_empty.png`, frames
    from `TRAILER_RES=1280x720 bash tools/trailer/capture.sh OUT NAME 8 --mission=free --auto=front --invuln
    --quit=600 --tsf=t89` (the EMPTY one adds `--pintle=empty --pintlesweep=2`).
- Rebuild the sheets with `python tools/tsf_t89_sheet.py [OUT_DIR] [--skip-render]`.
- One-off views: `godot --path . --resolution 1280x720 -s tools/preview_tsf_v2.gd -- out.png VIEW - t89`.
  VIEW can be front, side, back, quarter, close, units (the jump units close up), pintles (the pintles
  close up, deployed), deploy (pintles out, nothing fired), noe, haf, fire, reload, walk, hatch, fallen or
  broken. The 4th argument is a comma list of styles, e.g. `v2,t89`. A 5th argument `nocannon` hides the
  pintle cannons (preview only; the mounts stay). A 6th argument `stand` idles the jump units so the standing
  stance shows in full. A 7th argument `empty` gives the livery the EMPTY pintle load. An 8th, `pitch,yaw` in
  degrees, sets the aim (e.g. `25,0` up, `0,40` left). A 9th holds the pintles at a point of their deploy
  sequence (0 stowed to 1 deployed); the `pylon` view shows the near shoulder's mount pylon side on.
- In game, standing on the road: `bash tools/trailer/capture.sh OUT NAME 8 --debug-scene=tr_stand --invuln
  --quit=600 --tsf=t89 --trcam=2:front:30` (the `tr_stand` trailer scene: the wing parked on the road).

## Switching to it
- Per run: `--tsf=t89` (the last `--tsf=` on the command line wins).
- Saved: the TSF MODEL setting (Options), which cycles V2, V1 (OLD) and TYPE-89 KAGEROU (TEST). It is stored as
  `[display] tsf_model_v2` through `Game.set_tsf_model`. v2 stays the default.
- These switches are local: each client builds every machine it sees, its own and its wingmates', in its own
  chosen style.

## What was adapted from the concept
The rig is unchanged, so the result is a recognisable Kagerou rather than a ratio copy. GPT's recognisability
score went 6.5, 7.5 (round 1), then 7.5 and 8.5 out of 10 (round 2: the concept's shoulders, the V torso, the
stance, the jump units and the pylon mounts).

| Part (pivot) | Kagerou shape |
|---|---|
| head | bigger and on a longer neck (round 4: 48% wider, 44% taller, 28% deeper than the Raijin's); a single swept blade crest; a strong dark V brow over a narrow yellow V visor in a narrow dark face; layered side fins (a long one swept up and back, a shorter one under it); cheek plates pointing down round the face |
| torso | a hard V tapering to a dark ribbed waist about half the chest's width (round 4: no longer a stalk), dark under the pectorals; the hatch prow is two pectoral plates facing outward and meeting in a forward point (round 4: they faced inward before, which read as a crushed chest), each narrow at its inner lower tip, with a dark sternum projecting between them and a yellow chevron; twin yellow lamp strips in a dark recess on each plate, sloping down toward the sternum; slate shoulder yokes with collar-root fairings; a narrower backpack in three sections with slate side shells and framing plates either side of the spine |
| pintle mounts | the Kagerou's own: dark shoulder pylons behind the shoulders with layered slate plates and a yellow stripe, a rearward bracket and a mount ring on top (see below) |
| back fins | none (round 4: the Developer had the wing binders off). The pivots stay, empty, so nothing that reads them changes |
| shoulders | round 4, from the canonical reference's proportions: a long, flat-topped horizontal box per side, 4.8 m long, from over the chest corner to well past the arm. It is low over the arm, its top about 0.6 m lower than round 3's. A thinner inset slab is stacked under its outer half. The inner end has a big round vent (rim, dark throat, yellow vane). Its centre line drops 0.6 m outward, so it sits level with the idle arm's outward swing. The face has a pale inner panel with two yellow lamps, a slate outer panel and a dark recessed strip along the lower front edge; the yellow strip and the decal are on the outer end. A dark collar ties the vent housing to the upper arm. No blades |
| arms | round 4: armoured upper arms with the concept's bulk (the Developer: they read skinny), reaching down over the elbow, a narrow pale front inset; forearms tapering to the wrist with a narrow pale inset, an outer guard and a fin off the elbow |
| hips | round 4 added a longer codpiece, hip plates either side angled down and out to a sharp outer point (blue with a pale cap), and a long tapered rear skirt between the thighs. Round 3: a solid pelvis as wide as the concept's, out to the thighs' inner edges (3.0 m, round 2's was 2.0 m and read as a thin stalk), a slate belt over a dark crotch and keel; a tall pale front skirt from the belt to well between the thighs, pointed downward, a centre ridge and a small yellow mark; short blade side skirts. The magazine rails and racks are unchanged |
| thighs | pale front plates, and long blades down the outside, angled out. These are the concept's skirt blades. They sit on the thigh so they swing with the leg and never cut through it |
| thighs, round 4 | massive (the reference's) long wedges, their mass shifted outboard, narrow at the hip and the knee, a narrow pale inset outboard, the outside blade broader at the top so it flows from the hip plate, a small rear skirt |
| shins | spiked knees with yellow joint rings; long greaves (round 3: down over the ankle, on the same joints; round 4: a high outer calf, narrowing over the lower third into a slim ankle, a forward ridge raking back as it descends, a narrow pale inset); the calf's high rear bulge |
| feet | the ankle joint's caps (yellow rings) showing at the sides under the greave hem; big, broad boots (round 4, the reference's) with a broad slate upper plate, a slate toe wedge on a split toe, broad side-toe wedges, a deeper heel, and a bolted ankle guard wrapping round the front and sides |
| jump units | the Kagerou's own (`MechT89.build_units`), round 4: much thinner (a 0.84 m core against round 3's 1.28) and 0.65 m longer, each with TWO long, slender, swept control surfaces on the fin pivot (one rising up and back off the top, one canted out and down off the outer side; slate with a yellow band and a pale tip) and blue root fairings. A slim dark core under slate shells, a pale side plate, yellow stripes, a slim squared nozzle bell with a yellow band. The pivots, the nozzle exit (`NOZZLE_Z`), the gimbal and swivel behaviour and the plumes are v2's, so the plume and ground-wash effects line up |
| stance | round 4: upright and heroic at rest (`STANCE_PRESETS["t89_idle"]` via `STYLE_STANCE`: legs nearly straight, chest up, head level, arms relaxed), sinking smoothly into the wide, knees-bent braced crouch (`"t89"` via `STYLE_BRACE`) as it fires, deploys its pintles or sets off (see below). v2 keeps "wide". An explicit `--stance=` still applies to every model, unblended |
| rifle | the livery's rifle type (Type-18A by default), as on every TSF |

Paint: the Kagerou's stock colours are `Livery.KAGEROU` (slate blue-grey `#7484a8`, charcoal `#2a2e38`, yellow
`#e6a81c`). `Livery.for_kagerou` applies them only when a machine still has the stock Raijin colours. A pilot's
own scheme, pattern, decals and rifle stay as they are. "Pale" is the main colour lightened, for the concept's
light grey plates, so any scheme still drives it. The hangar has a matching preset, KAGEROU SLATE.

## Round 3: the Developer's markup (2026-10-13)
The Developer marked up the concept's front against the model's (cannons hidden):

- **Greaves:** longer, by geometry only: the greave runs down over the ankle and the boot is lower. The leg
  lengths and hip height are unchanged (see the skeleton section).
- **Jump units:** sleeker (thinner, a little longer), with bigger fins.
- **Shoulders:** the big blades are gone. The blocks are rounded-square, with a dark upper rear and a
  yellow strip on the outer face.
- **Yellow lights:** a strip on each outer shoulder face, and two strips on the upper chest either side of
  the V.
- **Waist and crotch:** a narrow dark waist over a solid pelvis as wide as the concept's, with a tall pale
  front skirt plate, pointed downward, with a small yellow mark.

The pelvis widths were measured on `t89_round3.png`: pelvis width (to the thighs' inner edges) over chest width.

| | pelvis / chest | skirt plate / height |
|---|---|---|
| round 2 | 1.96 / 4.84 m = 0.40 | 2.15 / 19.5 m = 0.11 |
| round 3 | 3.04 / 4.84 m = 0.63 | 4.0 / 19.5 m = 0.21 |
| concept front | ~105 / 190 px = 0.55 to 0.60 | ~180 / 740 px = 0.24 |

## Pintle load: EMPTY
The shoulder pintle arms can carry nothing: Livery `"pintle"`, `"cannon"` (the default) or `"empty"`
(`Livery.PINTLE_LOADS`). It is ready for pintle swords in CQB later. It works on every style (v1, v2, t89),
because it lives in `MechModel`, not in the t89 build.

- **Choosing it:** the hangar's TSF terminal has a PINTLES row (120 MM CANNON / EMPTY MOUNT) under the rifle
  row. It is saved with the livery, and a paint preset keeps it. For tests, use `--pintle=empty`.
- **Sync:** it travels as a seventh field of `Livery.pack` (`...R.L`). Old codes without it mean the cannon,
  and old readers ignore it, as with the rifle. Wingmates and other players build the same mount from it.
  `NET_PROTOCOL` is unchanged: no message changed shape, and a mismatched build is refused by version
  anyway.
- **The model:** `MechModel.empty_pintle` hides the gun and puts an empty weapon cradle on the yoke: a hub on
  the trunnion pin, a saddle and rail, open clamp jaws and a painted nose. It is one draw, against the gun's
  three. The arms deploy, lift and stow on the normal toggle (T) exactly as before. `_pintle_aim` turns only
  the yoke (never the gun), so the cradle visibly lays on the aim with the same yaw and pitch following and the
  same limits. `fire_pintle` and `fire_pintle_near` do nothing on an empty mount (no flash, no recoil). Torn off,
  the cradle goes and the stump sparks as before, but nothing falls away.
- **Weapons:** `Weapons.pintle_load` fits two `EMPTY MOUNT` entries as the pintle guns. They are "melee"
  entries, the same slot a sword will use, so they are never fired and never counted as ammunition:
  resupply, the low-ammo warning and the HUD all skip them. The HUD and MFD rows read EMPTY MOUNT; the fire
  keys fire the rifles only, with no errors. Pintle damage (jam, torn off) still applies to the arms.
- **First person:** `FpArms.set_pintle_load` gives the cockpit view's pintles the same cradle.
- **AI wingmates:** with an empty livery they get no cannon shells, so they never deploy the arms for a heavy target.

QA (round 3 with EMPTY, 2026-10-13): `tools/qa_sweep.py --jobs 2 --only "wingdeath|dbg_board_tsf|pause|mp_sortie_together"`,
plain and with `--game-args="--tsf=t89 --pintle=empty"`, gave every job OK with 0 script errors. One
wingdeath-gen run with EMPTY failed (a wingmate eaten before its clip, a generated sortie's luck) and passed
on a re-run, as did the plain one. An in-game run with `--pintle=empty --pintlesweep=2` deployed, swept and
"fired" the empty arms with no errors: the HUD rows read EMPTY MOUNT and the rifles fired.

Draws, t89 with EMPTY pintles: 32 visible mesh instances and 11,200 triangles, against 36 and 12,800 with
the cannons.

## Round 4: the Developer's notes on the Play copy (2026-10-13)
The Developer's notes, from an in-game screenshot:

- **Skinny places:** the upper arms under the shoulder block, and the dark waist between chest and pelvis, were too thin.
- **Shoulders:** they were "a bit of a mess", and needed a total rework. The new blocks are lower and a bit wider out to the sides.
- **Chest front:** it was crushed inwards. It should be slightly pointed and facing outward.
- **Shoulder wings:** the wings off the back of the shoulders go.
- **Jump drives:** much thinner, a bit longer, with two long control surfaces each.
- **Pintles:** they rode too high. They are lower now, with the lower shoulder blocks.
- **Stance:** the machine was "a bit crouched all the time". It now stands upright at rest.

Then GPT reviewed it in iterative passes, as the Developer asked. Each pass compared the model's front, 3/4, side and
back (cannons hidden) with the ORIGINAL concept sheet, never an earlier render. Each pass carried the Developer's
constraints, so these GPT notes were skipped:

- the shoulder wings and binders (it twice mistook the concept's binders for jump units);
- slimmer upper arms;
- a narrower pelvis;
- leg length and hip height.

From pass 6, each sheet was scored side by side with the previous one, because single scores drifted: pass 4's 7.8
re-scored as 6.8 next to pass 6.

| Pass | Score | What changed |
|---|---|---|
| 1 | 5.0 | the Developer's fixes: thicker waist and upper arms, clean shoulders, outward prow, no binders, the new jump units, upright idle |
| 2 | 6.2 | narrower lower chest, deeper prow, tapered backpack, wider head, smaller pale insets, wedge thighs, feet |
| 3 | 7.1 | shoulders rebuilt lower (pintles lowered), dark under the chest, codpiece and hip plates, tapered forearms and shins, darker blue |
| 4 | 7.8 (6.8 side by side) | shoulders wider (the Developer), pectoral wedges, waist gap closed, rear skirt, calf bulge, broad toe wedges |
| 5 | 6.6 | deeper V, flatter shoulders, wider hip plates, narrower insets |
| 6 | 7.2 | crisper shoulders, narrow face, shin taper |
| 7 | 7.6 | steeper V, lower and flatter shoulders, larger hip plates, narrower feet, brow |
| 8 | 7.9 | squarer shoulders, sternum, collar fairings, calf shift |
| 9 | 8.2 | narrower pectorals with sloping lamps, thigh blade flow, slate toe, shoulders settled lower, bigger helmet |
| 10 | 8.5 | shoulders tucked in at the inner end, bigger head, slimmer ankles, the surfaces angled down, back framing |
| 11 | 8.8 | angled outer shoulder caps, projecting sternum, layered side fins, upper arm over the elbow, deeper hip plates |
| 12 | 9.0 | lamp V, hip plate roots, longer thighs, lower shins, overlapping back plates |

Then the Developer added the canonical Type-89 reference for proportions. From pass 13, each pass sent both images,
the concept for styling and the reference for proportions, and was scored on that combined basis. On that basis,
pass 12 re-scored 7.8.

| Pass | Score (combined) | What changed |
|---|---|---|
| 13 | 8.8 | the reference's long horizontal shoulder blocks with a stacked lower slab and a round inner vent; massive thighs; big broad feet with a bolted ankle guard |
| 14 | 9.2 | the shoulders level in the idle stance, flatter, inset lower slab, a big vent, face panels and the dark lower strip; the collar to the upper arm; wider upper greaves; a unified foot plate and a wrapping ankle guard; bigger chest lamp recesses; back transition plates |
| 15 | 9.3 | the mount pylons (see below) replace the old dark pylon towers. GPT: "design change approved; modest improvement" |

The pass sheets are in `builds/trailer/tsf/t89/round4/gpt/` (pass01.png to pass15.png).

## The idle stance and the brace (round 4)
- **The two presets:** a style can have a rest preset (`STYLE_STANCE`) and a braced one (`STYLE_BRACE`). The t89 has
  `t89_idle` at rest (abduct 9, drop 0.018, chest +2, arms 9 / 7) and `t89` braced (the round-2 crouch).
- **The blend:** `MechModel._brace` (0..1) follows how braced the machine is, at `BRACE_RATE` (1.6/s), eased. It is
  braced when the arms are up or firing, when the pintles are out, or when it sets off (`_amp`).
- **When the values change:** `_blend_stance` writes the model's own stance arrays only when the blend changes, so
  a machine at rest costs nothing per frame.
- **The feet:** the hips follow the legs (`_hip_y` from the planted foot), so the feet stay on the ground at either
  end and between.
- **Unchanged:** the gait, the landing squash and crouching keep their own poses. v1 and v2 have no brace preset, so
  their stance is unchanged.
- **Overrides:** an explicit `--stance=` applies its preset unblended.

## Pintle mount height (round 4)
`PINTLE_MOUNT_T89` is now (2.3, 4.8, 3.3), 0.45 m lower than before.

- **Deployed:** the mount pylon's arm leans forward and carries the weapon about 2.5 m forward. It rides at
  torso height 7.3, against round 3's 7.65, ahead of the pylon over the shoulder block's rear half.
- **Clearance:** the deployed cannon and the EMPTY cradle were checked on `pintle_clearance.png`: ahead, up 30,
  down 40, left 60 and right 60. They clear the head and the shoulder blocks. At down 40 the barrels pass in front
  of the blocks, not through them. The drum magazine stays above the blocks.
- **Stowed:** stowed behind, they clear the units' control surfaces.
- **Before and after:** `pintle_heights.png` shows the old and new heights.

## The mount pylon (all TSFs: v1, v2, t89)
The Developer's concept ("Б-87 mount pylon deployment sequence") is built into the shared `MechModel` pintle code,
so every style gets it. Each model keeps its own mount point. The t89 now uses the shared pylons in place of its own
towers (`MechV2.strip(m)` merges them into the torso mesh).

- **The look:**
  - The pylon is a grey armoured slab on the back of the shoulder, painted in the livery. It has a stepped,
    narrower foot, a layered top plate, two rimmed recessed holes, a hinge knuckle, the forward rail and a
    hazard-striped tab.
  - The arm is the telescoping post with slab cheeks (with holes) and the trunnion pin.
  - A slab clamp with holes and a tab sits under the cannon's receiver. The EMPTY cradle is the same clamp, empty.
  - The parts are merged into the existing meshes, so there are no extra draws.
- **The nodes:** `root` (the pylon), then `arm`, new (leans forward on the knuckle), then `mast` (the clamp
  carrier: slides on the rail, rises as the arm telescopes), then `yoke`, then the gun.
- **The sequence** (`pose_pintle`, the same `PINTLE_TRAVEL` 0.72 s servo as before; stowing plays it backwards):
  - Stowed: the weapon hangs behind the shoulder, barrel retracted, muzzle down.
  - 1: up and over to lie along the top, muzzle back (upside down).
  - 2: the clamp slides forward on the rail (`PINTLE_SLIDE`).
  - 3: the arm telescopes out (`PINTLE_LIFT`, now 2.4).
  - 4: the clamp rotates.
  - 5: the arm leans forward (`PINTLE_SWING_DEG`), swinging the weapon over and forward, upright, barrel forward.
    Then the barrel runs out.
- **The aim:** `_pintle_aim` takes over only once the swing is done, the same yaw and pitch following and limits
  as before. Only the yoke turns, relative to the clamp carrier.
- **The cockpit view:** the first-person pintles (`fp_arms.gd`) play the same sequence without the forward lean,
  so the view keeps its framing.
- **Multiplayer:** the deploy state syncs as before (the pilot state's `pintles_out` bit); each client poses the
  sequence locally.
- **QA (2026-10-13):** `tools/qa_sweep.py --jobs 2 --only "wingdeath|dbg_board_tsf|pause|mp_sortie_together"` gave
  every job OK with 0 script errors, plain, with `--tsf=t89 --pintle=empty`, and with `--tsf=t89`. Earlier runs
  showed an intermittent wingdeath-gen failure on some generated FARP / post starts: the player was caught in 02's
  self-destruct blast and 03 was eaten after the sortie ended, so it had no clip. It passed on re-runs, with t89 and
  without.
- **Adapted from the concept:** the concept's last step leaves the weapon in front of the shoulder, lower. Ours
  ends above and forward of the shoulder, so it clears the held rifles and the long shoulder blocks at every aim.

## The stance is per model now
Before this, the stance values were static, shared by every TSF. They are now per model:

- `MechModel._apply_stance()` runs once in `_init`, copying the worked-out values of the style's preset.
- `_stance_of()` works out each preset once, cached in `_stance_cache`.

There is still no per-frame cost, and v2's stance is unchanged.

## Everything else is unchanged
The node tree, names and transforms are v1's, so everything that works on v2 works on t89:

- the stance and NOE pose, walking and knock-downs
- recoil, and reloads from the hip racks (both racks are one mesh, as on v2)
- the jump units and plumes, and the pintle guns: deploy spring, aim, recoil, jam and torn-off stump,
  on the new mounts
- the hatch, cockpit block and boarding lift
- damage zones, blown-off parts, the unit stubs and smoke
- decals, the mid LOD and far silhouette (baked from the part meshes), and the BETA clingers and breach
  scenes (torso and hatch positions)
- the flight recorder and replays, which store the style

QA (`tools/qa_sweep.py --jobs 2 --only "wingdeath$|mp_sortie_together$|dbg_board_tsf|dbg_breach_fp|dbg_terrain_flyover"`)
gave the same results with `--game-args=--tsf=t89` and without: every job OK, with 0 script errors, errors
and warnings. mp_sortie_together's "Four dies COLLISION at start_pad" note comes and goes between runs on v2
and t89 alike.

## Performance
- Draws: 34 visible mesh instances per model after round 4 (the binders' meshes are gone), against v2's 36
  (30 with EMPTY pintles). The mount pylon adds no draws to any style.
- Triangles, full detail, all visible meshes (rifles and pintles included): t89 14,100 after round 4 (round 3:
  12,800) against v2's 10,950 (v2 was 10,500 before the mount pylon). Built in total, including hidden parts:
  22,900 against 16,550.
- The mid LOD and far silhouette work as on v2. Per-frame cost is unchanged: the only per-frame difference
  is one bool test choosing the back-fin angles.

## The pintle mounts and swords (future)
The Developer's note: the shoulder pintles are articulated arms used as weapon mounts, and may one day swing
a sword round and hand it to the TSF's hand.

The Kagerou's mount is its own, but what rides on it is not:

- **The mount:** the shared mount pylon (above), merged into the torso mesh by `MechV2.strip(m)`.
- **The mount ring position:** `MechModel.PINTLE_MOUNT_T89`, (2.3, 4.8, 3.3) in the torso frame (round 4: 0.45 m
  lower, with the lower shoulder blocks). That is 0.5 m higher than v2's and 0.4 m further back. Only the pintle root's position differs; v2 keeps
  `PINTLE_MOUNT`.
- **What rides on it:** the arm, mast, yoke, cannon and the cannon's pivots (root, arm, mast, yoke, gun, rec,
  tele, bar) are `MechModel.build_pintle`'s. The deploy spring, aim, recoil, jam and torn-off stump all work
  unchanged.

Nothing in the t89 build assumes the yoke carries a gun. A sword would attach at the yoke in place of
`gun`.

## Per-pilot or per-squad machine types (not built)
`MechModel.new(..., p_style)` already takes a style; today only replays pass one. To make the machine type
per pilot or per squad:

1. Store it with the paint, e.g. `Pilots.me["tsf"]["type"]`.
2. Carry it on the wire as a seventh field in `Livery.pack` / `unpack`. Old readers ignore extra fields, as
   with the rifle.
3. Pass it from `main.gd` (player_model), `remote_pilot.gd`, `wingman.gd` and `mech_sprite.gd`.

`default_style()` stays as the fallback and as the `--tsf` override for tests.

## The skeleton: does matching the concept need rig changes?
No joint has to move for the Kagerou to read as the concept: GPT scored it 8.5/10 on the current rig.
Everything in this round was done with geometry, a per-style stance preset, and one per-style pivot offset
(the pintle root).

The remaining gap is the concept's long, elegant legs; ours are the Raijin's shorter legs.

Per-style joint positions vary a lot in how safe they are:

| Change | Verdict | What it touches |
|---|---|---|
| Pintle root, back-fin offsets, any purely visual offset | Safe | Done for the pintle root (`PINTLE_MOUNT_T89`). Only the position read at build time differs. |
| Shoulder width (arm pivots at x = ±3.0) | Medium headache | The reload keyframes reach the hip racks (x = ±3.0) from the current shoulder, so a wider shoulder would need retuned reach angles. The rifle aim follows the nodes, so it would be fine. |
| Leg length (THIGH_L, SHIN_L, ANKLE_H) and hip height (HIP_HEIGHT 10.35) | Real headache | See the list below. |

The leg lengths and hip height are shared constants. Changing them per style would ripple through:

- **Shared animation:** the leg IK, the stance IK, the gait and stride lengths, the jump crouch, the
  knock-down and get-up keyframes, and the feet-on-ground solve (`_reach`). These would have to become
  per-model values.
- **Hatch and cockpit:** the boarding lift height and the hatch, cockpit block and cockpit camera heights,
  which hang off hip height.
- **BETA scenes and physics:** the BETA grab and breach positions (`part_world`, the breach scenes), the
  collision boxes, and the formation spacing.
- **Multiplayer and replays:** state that assumes one TSF height.
- **First-person arms:** `fp_arms.gd` already uses its own arm and pintle positions, so it is unaffected.

If the long leg line is wanted, the cheaper route is visual: longer greaves and feet and a lower knee armour,
on the same joints.

## Left to do
- In-game screenshots in real missions (the sheets come from the preview tool).
- A pass on the shoulder-blade and binder clearance in extreme poses: hover leg swings and a full HAF dive.
  Nothing clipped in the walk, NOE, fire, reload, hatch, fallen and broken views.
- The first-person arms and pintles (scripts/fp_arms.gd) are still the Raijin's. A t89 set would need the
  Kagerou's forearm and shoulder shapes there.
- The lower-body leg line: round 3 lengthened the greaves on the same joints. The thighs could still be
  tapered.
- Pintle swords: the EMPTY mount's cradle is where one would ride (a sword at the yoke in place of `gun`).
- Reloading lifts the shoulder block with the arm, as on v2. With the Kagerou's big blocks it shows more.
- If the triangle count matters later: drop the inner rings of the ankle and knee rings, and give the
  binders fewer sections.
