# Trailer plan (v15): the briefing room, the bombers' sticks, heavy shells, firing sounds, the new tank crew

v14 (`docs/trailer_plan_v14.md`) with the Developer's notes on it. Master merged (tank crews v2, LASERJAGD (NEW), ...),
imported twice. Cut list `tools/trailer/cut_v15.json` (`tools/trailer/build_cut_v15.py`, from cut_v14.json); captures
`tools/trailer/shots_v15.sh`; master `builds/trailer/ndiv_trailer_v15.mp4`, alternate
`builds/trailer/ndiv_trailer_v15_fortmix_v11.mp4`; before / after stills `builds/trailer/v15_stills/`.

## The notes and what v15 does

1. **0:07, the lobby** ("cut the chibi running around the lobby and teleporting to the chair"): now THE ROOMS' lobby
   (daytime): your pilot walks round the lobby's table and through the briefing room's door (real input, steered: the
   new trailer capture `--lounge-test-trailersit=DIR` with `--lobby=rooms`, `scripts/lounge_trailer_sit.gd`), up the
   aisle and sits down. In the cut: the briefing room part (lobbysit @ 7.8, a 1.35x crop), 1.5 beats (7.42-9.50; boardpad
   after it from 0.69 s later, so the cut stays on the grid). **Game change:** sitting (`Lounge._sit`) used to jump the
   chibi onto the seat; it now eases from where you stood onto the seat over 0.12-0.35 s (a jump of 140 px or more, a
   load's or a test's, still lands at once). The in-game prompts ("E Sit down for the briefing", then "No sortie primed
   yet") show, as they do in the game.
2. **0:34, the bombers** ("looks like it's doing a poo"): the game's bombers rebuilt (a helper: `tools/blender/bombers.py`
   -> `assets/aircraft/bombers.glb`, V groups of three, a stick of 4-8 bombs per bomber falling away nose down, the
   carpet's gameplay unchanged: `scripts/bombing.gd`, `shaders/bomb_stick.gdshader`). In the cut: stream4 @ 14.0
   (a group from below, the stick falling) for 2 beats (0:33.78-0:35.17), then the carpet from the front (carpet @ 14.0:
   the stream's contrails fanning overhead, the walls of blasts walking down the valley) for 2 beats (to 0:36.55).
3. **Firing sounds for the rocket trucks and the guns** (not too loud): `explosion_audio.gd` `gun_fire` / `rocket_fire`
   (new takes `audio/sfx/arty_fire_1-4.mp3`, `mlrs_fire_1-4.mp3`), delayed by distance at 343 m/s, ~10 dB under a shell
   landing at the same range; the army's howitzers and rocket trucks and the far front's batteries use them. In the cut:
   allymlrs (0:50.42) and allyhow (0:53.20) re-captured (their game sound under the music as ever).
4. **~1:00, the MBT's commander:** allygal re-captured: the tank crew v2 in the hatch.
5. **1:34, the TSF through a Destroyer-class:** lineshld from 12.3 s (v14's 11.4-12.1 had 02's neighbour overlapping a
   Destroyer-class); the re-capture checked frame by frame, no overlap in 12.3-13.0.
6. **0:56, the barrage** ("yellow nerf darts ... explosions weak and tiny"): the game's heavy shells rebuilt (a helper:
   `scripts/shell_impact.gd`, `shaders/shell_streak.gdshader`, `bombardment.gd`, `bombard_scene.gd`, `allies.gd`,
   `front_life.gd`): the shells a faint fast streak; each impact a white flash, a fireball, a dust column and skirt, a
   shockwave ring, hot fragments, a crater, Tank-class thrown; LOD by distance and the PARTICLES setting; the beach's
   flashes fog-free so they read through its dust. In the cut: fleetshore @ 13.6 (the shells landing on the beach) at
   0:55.97; the fleet's other shots (fleet @ 0.6 / 3.9, fleetbar) re-captured with the new shells.
   NET_PROTOCOL unchanged (nothing on the wire changed).

## QA

- The helper's (artillery, bombers, LASERJAGD): lj_grade_B, all 16 ljv2_*, dbg_fleet_bombardment(_night),
  dbg_lj_bombing_run, menu, mp_sortie_together: 22 / 22 OK, 0 script errors.
- The lounge (the sitting change): lounge-seats and menu OK; lounge-tour / lounge-walk / lounge-lobby fail exactly as
  on master without the change (the same 6 / 2 / 10 script errors and FAILs: missing MAPS areas, livery "splinter";
  pre-existing, not this change).

## Re-render

    bash tools/trailer/shots_v15.sh <v15_caps> [shot ...]          (run a copy)
    python tools/trailer/build_cut_v15.py ; python tools/trailer/build_cut_v15.py --fortmix v11
    python tools/trailer/edit.py "<v15_caps>;<v14_caps>;...;<v5_caps>" <work_dir> builds/trailer/ndiv_trailer_v15.mp4 --cut tools/trailer/cut_v15.json
    python tools/trailer/edit.py (same) builds/trailer/ndiv_trailer_v15_fortmix_v11.mp4 --cut tools/trailer/cut_v15_fortv11.json
