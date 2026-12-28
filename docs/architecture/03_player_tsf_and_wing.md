# 03 — The player's TSF, its model, the cockpit, melee and the AI wing

Line numbers are from 2026-11-15.
Deeper docs: `docs/wing_ai.md`, `docs/cqb_module.md`, `docs/hard_dash.md`, `docs/flight_nav.md`, `docs/cockpit_body.md`, `docs/excalibur_models.md`.

## 0. Simulation and body are separate
- **`PilotMech`** (a plain `Node`) is the player's physics and state. It has no meshes.
- **`MechModel`** (a `Node3D`) is the visible TSF. It has no physics.
  - Every frame, `main._process` copies the state across (`broken unit_health stance haf throttle stride run_mode sliding fallen set_damage(…)`) and places the model at `player.render_origin()`.
  - The player's own model is hidden in the cockpit view.
- **`Wingman`** is a `Node3D` that owns a `MechModel` as `model`. It re-implements the movement rules, reusing `PilotMech`'s static helpers (`mate_steps load_sink crippled_legs pin_chance` and the `HardDash` constants).
  - **A fix to a shared rule (load, leg tanks, dash, pin, knock-down) usually has to go in both places.**

## 1. Player machine (`pilot_mech.gd`)
- **Input.** `_unhandled_input` handles presses. `step(dt)`, called from main's physics tick, polls held keys and runs the physics.
  - It is about 580 lines and the biggest function in the file.
  - Rendering blends between ticks with `render_pos` / `render_basis`.
- **`step` exits early, in this order:** dead, `phase == "pod"` (ejected), `phase == "foot"` (or riding a unit), downed, pinned, tumbling, wall latch. After those come the test autopilot, the HAF cut-out and the hard-dash input.
- **Movement modes.**
  - Legs: walk, run and skid.
  - **JUMP mode** (`hover`). `assist` holds height. A double-tap of Space lights the units, and C C cuts them for a dead drop.
  - **NOE** (Ctrl). Glide with bank-to-turn and roll auto-level.
  - **HAF** (H). A sub-mode of NOE, flat out at 400 m, gated by `haf_allowed`.
  - Pivot and spin burns.
  - **Hard dash** (Alt + WASD/Space/C). A phase machine (WIND → BURN → BRAKE → recovery) with constants in `hard_dash.gd`. It chains, and leads into the wall latch (`_wl_*`).
  - Formation lock: the machine flies itself into a slot.
- **Fuel and heat.** `propellant` runs 0–100, spent through `_burn(x)` (scaled by the mission's `propellant_capacity`). `heat` comes from boost only and locks out at 100. Each leg has its own tank and leaks when damaged.
- **Damage.** The `parts` dict, `take_damage`, `_hit_part`, `break_part`, `crash`, `kill`. Clinger load (`load_sap lift_cap load_sink`) and knock-down, pin, stun and tumble live here too. `pack_state` serialises the player for the network.
- **Weapons link.** `weapons.gd` fires from `model.rifle_muzzle()`. main sets `weapons.model = player_model` each frame and calls `player_model.fire_rifle(...)` for the outside kick and flash.

## 2. The TSF model
- **`MechModel` (`mech_model.gd`) is the only runtime class.** The type of machine is the string `style`.
  - `STYLES` = `v1 v2 v3 k89 s94 a10 a10k t89 t89n f4 j16 f16`.
  - `style_default = "f4"` (the Gekishin).
  - The families are `is_v3`, `is_k89` (`k89 s94 a10 a10k f4 j16 f16`, all built by `MechV3.build_v3`) and `is_a10`.
- **The builders are static helpers.** `MechV2` (box and loft helpers) and `MechV3 extends MechV2`.
  - **`MechV3` is effectively MechModel's second half.** It holds the sword, knife, shield, pylons, RCS and jump units, is called about 80 times, and pokes MechModel's private members.
  - `MechT89` and `MechT89N` (the one skinned mesh) are separate.
- **Blender versus code.**
  - `MechV3.ASSETS` maps each style to its glb set (for example `assets/tsf/f4/`). Plates named `<part>_<colour>` are merged per rigid part into one vertex-coloured mesh (`_merge_parts`, `_merge`), and the livery recolours them.
  - Code builds everything else: rifles, pintles, holsters, mags, the boarding hatch/lift/belly, clingers, scars and plumes.
- **The rig is not a Skeleton3D.** It is a tree of `Node3D` pivots, posed procedurally every frame.
  - `RIG_*` consts (pasted in by hand from `tools/blender/f4_game_export.py`) hold the joint numbers, collected in `RIGS`.
  - `TsfHands` adds a 16-bone finger skeleton for each hand.
- **Animation.** `_process` → `_motion` (gait) → `_pose` (about 600 lines). `_pose` runs the leg IK and planted gait, `_pose_arms`, then `MechV3.pose_extra`. Run cycles come from Blender JSON. Knock-down and get-up are procedural keyframes. There is animation LOD and a mid/far mesh LOD.
- **Liveries.** `Livery` (static) is a dict `{main trim accent pattern decals …}`. `normalize()` fills in defaults and `materials()` builds the paint. `Livery.ai(slot)` gives the AI wing's paint.
- **Choosing a model happens in exactly one place: `MechModel.style_for(who)`.**
  - It checks, in order: a forced `--tsf=` or the debug scene, then `data/tsf_models.json` by pilot, slot, flight or role, then `style_default`.
  - The style is never sent over the network; every machine computes it from the same data.
  - **Never pick a style anywhere else.**
- **Adding a TSF** needs: an entry in `STYLES` and in the right `is_*` family, a `RIG_*` const plus its `RIGS` entry, a `MechV3.ASSETS` entry, `assets/tsf/<id>/`, and maybe a line in `data/tsf_models.json`.

## 3. First person, in layers
1. **World** (`world_vp`, low res). It holds `sensor_cam` and **`FpArms`**: the machine's own arms, guns, sword and fists as the head sensor sees them, with recoil, sway and lost limbs. `HandGrab`, `SwordCqb` and `CqbKnife` drive it.
2. **Sensor feeds.** The main, left, right and chin sensors render to textures. NEW view mode (`--cockpit-view=`) fits the main frustum to the pilot's eye.
3. **`Cockpit`** (its own small 3D scene). Display panels showing the feeds, consoles, and the head springs (recoil, landing kick, shake).
   - `CockpitDress`: furnishings plus the gloved hands, posed for each key gesture.
   - `CockpitBody`: the pilot's skinned body.
   - `CockpitAudio`: hull sounds.
   - `CockpitDeath`: the death the cockpit itself shows.
4. **`Hud`** (a full-rect Control). `_draw_static` (cached) plus `_draw_over`, and the radar. main wires it: `hud.p = player`, plus lasers, radio, cockpit and weapons. Overlays are ZoomView (Z), RadioWheel (6), PodFeed and Comms.
5. **Leaving the seat.** `EjectPod` and `LastResort` (K K self-destruct, J eject, then on foot). `PilotMech.phase` goes mech → pod → foot.

## 4. Melee (CQB)
- **Player: `SwordCqb`** (RefCounted, one instance in `main.sword`).
  - 5 draws the Type-79 into both hands. LMB held readies a cut, with the mouse moving the blade cursor; release cuts. RMB parries.
  - A double-tap direction plus click picks the attack, and a dash counts as the double-tap.
- **`SwordMoves`** holds the keyed poses. `MechV3.sword_pose` runs two-bone IK on the arms. Remote players' moves come from the synced `sword_act`, `sword_u` and `sword_seq`.
- **Other hand tools.** `CqbKnife` (5 with no sword), `HandGrab` (punch or grab), H + click to holster, G for the 120 mm.
- **AI: `MeleeAI`.** Each v3-family wingman makes one (`wingman.melee`). It uses the same poses and damage numbers. While it is engaged, the wingman's gun logic is skipped.

## 5. Wing AI (host only; `docs/wing_ai.md`)
- **The frame loop.** main calls `wm.update(dt, pairs.lead_for(wm, leader), lasers)` for each wingman. The leader comes from `story.leader_for` or is the player.
- **`Wingman.update`, in order:**
  1. `PilotMech.mate_steps`, run before the LOD skip. **Per-frame state that must never be skipped goes before the LOD gate.**
  2. Dead, out and downed branches; melee and shield ticks.
  3. **Think every 0.3 s:** fort, then fight-or-formation (`WingDecide`), then `_scan`. Then `pic.refresh` (the **WingPicture** summary), the rule modules (`_tac_think _dry_think _rescue_think _flip_think _brk_think`), skill stalls, Destroyer awareness, dash and stress.
  4. **Move, every frame:** a priority chain (escape, retreat, flamed out, fort, tunnel, rescue, `_move_fight`, `_move_formation`). Then `_move_limits` clamps it, `_vertical` sets height, followed by solids, houses, shooting and clinger handling.
  5. Drive the model.
- **`WingDecide`** (static) scores options from WingPicture: supply, fight-or-formation, keep-target, rescue. **It is a partial migration:** much of the deciding is still Wingman's own rules.
- **Target picking** (`_pick_target`).
  - It pools BETA from the C++ `WingGrid`, scores them (distance, yaw, focus, stickiness, Laser-class bonus) and sight-checks the best 4.
  - `keep_target` keeps the current target unless a new one is clearly better.
  - The kill doctrine (`kill_doctrine.gd`) and orders push the choice.
- **Formation and elements.**
  - `FlightNav` is the flown lead point's movement layer.
  - `WingPairs` splits the flight into two elements.
  - `OtherWing` is LASERJAGD's second flight (slots 21–24).
  - `OrderPace` makes the wing wait until a radio order has finished.
- **WINGDUMB watchdog** (`wing_watch.gd`, every 0.5 s).
  - It flags RAM, IDLE, SLOW, WIDEARC, SATOUT, DEADTGT, ORBIT, DRYIDLE, IGNORED, SUICIDE and PODLEFT, one episode at a time.
  - It prints a `WINGDUMB SUMMARY` at quit. The seeds are in `docs/wing_ai.md`.

## 6. Gotchas
- **`MechModel.GF_*` consts are used about 200 times outside the file.** Keep them reachable as `MechModel.X`.
- **Outside code calls private members:**
  - `Wingman._pick_target`, `_sight`, `_shoot`, `_pg_near`, `_aim_point`;
  - `MechModel._sx`, `_cling_mesh`, `_pmesh`, `_merge`, `_paint`.
- **Static vars are shared across instances.** `fire_stats`, `hd_stats` and the `_pgn*` grid state are examples.
- **The player model has physics interpolation OFF** and is placed by hand. Don't add it to the interpolated tree.
- **Edge rules:**
  - HAF needs `HAF_MIN_AGL` and `haf_allowed`.
  - There is no hard dash in HAF.
  - The TSA (A-10) has no NOE or HAF.
