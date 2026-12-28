# FIREFLIES on kitayama: audit (2026-10-18)

This audit covers the Developer's sketch built on kitayama's own ground. The Developer asked for the story to
stay as it was and only the geography to change: "the story as we had it was perfect apart from the fact we
flew in circles around the base". The airfield moved for every mission (TERRAIN v3). Morishita's holed tank
is now physical.

Baselines:
- **Before:** master `34a219e2` (FIREFLIES on the old layout round the old airfield).
- **After:** this branch.

Logs used:
- story_01 `--auto=story --radiolog --classlog` runs: chain (invulnerable) and real, three of each.
- Every ff_* debug scene, through the QA sweep.
- Windowed `--prof` benchmarks at five beats on both builds.

## The layout

![as built](../media/fireflies_map/fireflies_kitayama_built.png)

The story's places are zone villages shown under the story's own names. `place_names` sets these on the tac
map; the briefing's labels follow.

| Story place | On kitayama |
|---|---|
| Kitayama Forward Airfield | Moved to (2150, 12000) on the valley floor south-east (TERRAIN v3) |
| CP Asahi | Minamida |
| CP Midori | The zone's Kamiyama, labelled MIDORI |
| "Kamiyama" village, first blood | The zone's Nakamura, labelled KAMIYAMA |
| "Nakamura", overrun | The zone's Okumura, labelled NAKAMURA |
| Kamiyama depot | (-6400, -13350), the head of the Oku-gawa |
| The Laser-class | (1500, -9400) on the east ridge |
| The farmhouse up the Nishi-sawa | The zone's own farmstead at (-4440, 6883) |

Leg distances:

| Leg | Before | After | Lead speed |
|---|---|---|---|
| Pad to Asahi | 3.1 km | 3.2 km | 85 m/s (unchanged) |
| Asahi to Midori | 3.6 km | 5.0 km | 85 m/s (unchanged) |
| Midori to the first fight's hold | 1.4 km | 4.5 km | 110 m/s (unchanged) |
| First fight to the depot | 1.8 km | 13.3 km | 120 m/s before, **160 m/s** now (+20 m/s² accel) |
| The climb | Same 47 s | Same 47 s | Over the western mountains now |
| The run | 19.9 km (r01-r35) | 19.9 km (r01-r39) | 178 m/s to the leak, then 100 m/s |

The run goes south down the main valley's west side, then west up the Nishi-sawa. Distances from the airfield:
- the depot: 26.8 km;
- where the leak is found: about 8 km;
- the farmhouse: about 8.2 km.

## Beat by beat (chain runs, beat length in s)

| Beat | Before | After | Change | Why |
|---|---|---|---|---|
| base | 64.6 | 64.3 | 0 | |
| patrol1 | 38.1 | 38.2 | 0 | |
| patrol2 | 42.5 | 58.7 | +16 | Asahi to Midori is 1.4 km longer; 2 banter lines in it |
| contact1 | 23.2 | 41.7 | +19 | 3.1 km longer. Before, the talk spilled into the fight; now it ends as they arrive |
| fight1 | 189.0 | 187.5 | -1 | |
| after1 | 86.8 | 83.9 | -3 | |
| transit2 | 23.0 | 87.3 | +64 | The 13 km run to the depot at 160 m/s; 11 banter lines, then about 20 s quiet before the depot |
| fight2 | 198.7 | 200.4 | +2 | |
| climb | 47.6 | 47.6 | 0 | |
| lasers | 38.0 | 39.8 | +2 | |
| flee | 93.9 | 125.0 | +31 | Morishita's drain, cough and flame-out: about 35 s from "I'm leaking" to "I'm going down" (before: about 11 s, all talk) |
| farm | 57.9 | 65.2 | +7 | She walks in from where she came down (about 490 m short) |
| laststand | 125.4 | 128.1 | +3 | |
| overrun | 11.7 | 11.8 | 0 | |

**Lines.** Every scripted st_* line plays in the same order as before.
- The only differences between runs are the event-driven callouts. They depend on which side the BETA come up.
- 13 new banter lines play (st_bt_*): two in patrol2 and eleven in transit2. 12 more are recorded but unused (st_bt_a1_01-04, st_bt_a2_*): the extra air in patrol2 is only about 12 s, and contact1 has none.

**Overlaps.** 54 lines overlap after the change, against 59 before. All of them are the designed interruptions (interrupt/over cues: the zoom, the deaths, the panic, Fujimura's struggle).

**Dead air over 15 s.** Each gap is listed with its length after the change, then before.

| Where | After | Before | What it is |
|---|---|---|---|
| fight1 waiting on posts | 16 s | 21 s | |
| fight1 lull | 27 s | 16 s | |
| transit2 after the banter | 20 s | none | |
| Morishita's coughing | 12 s (was 24 s before the trim) | none | Her units cutting out and the plume flickering, between "How much?" and "Not enough..." |
| The farm, waiting for her to walk in | about 7 s more than the others (was about 15 s) | none | |

**Checks:**
- **The waypoint after CP's call:** yes. contact1's marker appears on st_cp_contact1 (marker_say); transit2's marker appears after st_cp_contact2.
- **CP on the leak:** never. The leak exchange is S2/S5 only: st_s2_leak, st_s5_howmuch, then st_s2_notenough at the flame-out, st_s5_allland and st_s5_order.
- **Death reactions:** all fire as before. These include Ogata, Asakura, Iwasaki, Tachibana and Fujimura, plus the last stand's Morishita and Kurosawa (rdx_* reactions, st_me_* reactions).

## Morishita's holed tank (physical)

Trimmed after review: the leak is found 3.5 s later (after st_s5_forward + 8 s), the lead eases only to 172 m/s, and the run's approach is steeper (r 200, k 0.25, hold 300; her dry point 360 m short). From "How much?" to "I'm going down!" is now 12 s of coughing; she flames out at 14 m and 132 m/s about 465 m out, and walks in about 7 s after the others land. The table below is the earlier (r3) run.

Her tank is set to 33 % and vents at a rate the story schedules. The schedule makes it run dry 480 m short of
the farmhouse along the lead's route, and never sooner than 30 s after the hole is found. Measured in the r3
chain run:

| t | Propellant | State | Height / speed | Radio |
|---|---|---|---|---|
| +0 (910.4) | 33 % | Venting (a white plume off the hip tank), PROP shown on the roster | NOE 6-27 m, 174 m/s | "Rin... I'm leaking propellant." |
| +11 | 22 % | Steady | 100 m/s (lead eases off) | "How much?" |
| +18 | 14.8 % | Coughing starts: thrust cuts for 0.25-1 s; plume out (sputter shader); a choked cough on each cut and a ragged burst on each relight | Sags (gravity while out), bleeds speed | |
| +34.9 | 0 % | **Flame-out** after 10 cuts: units dead, no NOE or hover; drops and skids | 3 m agl, 74 m/s | "Not enough... I can't hold it, Rin, I'm going down!" |
| | | On her legs; walks to her post | | "We all land." then "Everyone down! There, that farm!" |

How it works in the AI and physics (wingman.gd):
- `fuel_real`: propellant is the truth for this machine only. For every other wingman it stays an estimate.
- `fuel_cut()` zeroes `_thrust_base()` while she is coughing or flamed out. Every flying behaviour checks it (NOE height tracking, hover, ENGAGE/HOLD flying, dashes).
- `flamed_out` forces NOE off and the skid-to-stop. A later beat started by skip (farm, laststand) starts her dry.

Clip: `docs/media/fireflies_map/fireflies_leak.mp4` (follow camera on Morishita, 85 s, from ff_leak). Key
frames are in `fireflies_leak_keys.png`.

## BETA spawn rules (--classlog)

| Rule | Result (r3 chain; the real runs agree) |
|---|---|
| No Grapplers before Tachibana's zoom (fight2 57.5 s) | First awake at fight2 48 s: g2, woken 3.6 km out so the zoom has something to show. First within 1.5 km of the pilot at fight2 78 s. None in any formation, tide or reserve before that. |
| No Destroyer-class except Kurosawa's | Removed from w3, w4 and tide2. One Destroyer (kd, count 1) is woken 0.2 s before the gallop kill and brought to her. It is the only Destroyer awake in the whole mission: laststand 110 s on. |

## Consistency

**Place names agree:**
- the tac map (place_names), the briefing area labels (KAMIYAMA at the zone's Nakamura, NAKAMURA at Okumura) and the radio (Kamiyama village, the Kamiyama depot, Nakamura overrun);
- Kurenai's later line "a farmhouse up the Nishi-sawa" (THE MINAMIDA LINE) and the Hall's "Nishi-sawa farmhouse".

**Directions:**
- "head south" (CP) is the run;
- "climb to three hundred... run for home" is the climb south over the mountains;
- st_s5_positions' north / east / south-west posts are unchanged relative to the farm.

**Lines re-recorded for the geography** (CP's voice, same delivery, clip QC):
- `st_cp_contact2`: "...a large group heading west, up the Oku-gawa for the Kamiyama depot" (was "heading south"; QC 10/10).
- `st_cp_more`: "New seismic contact to the east" (was "to the north-west"; QC 9/10).
- The turn west up the Nishi-sawa has no line (the coordinator's call: `st_s5_west` stays unused).

**The wing behaves the same as before:**
- formation flight and the form_lock in the climb;
- HOLD / ENGAGE in the fights;
- the posts at the first fight, the depot and the farm (all LANDED within 15-25 s).

Tachibana's veteran skill holds: 526 kills at the depot after the change, 492 before. The depot stream (tide, tide1, then tide2 at 95 s) runs as before.

**Debug scenes:** all 16 ff_* scenes start on the new route. ff_fujimura starts at r23 heading r24; ff_leak at r31 heading r32.

## The depot's army net (background, under the radio)

Four officers' calls were added to the pool. They are faint, filtered, ducked under every main-radio line, and never start over a critical one:
- an_cmd_east: "Kamiyama depot to any unit! Support on the east wire!"
- an_cmd_wire: "They're through the wire! Not one step back!"
- an_cmd_pullback: "All sections, pull back to the tank farm!"
- an_cmd_trucks: "Get the fuel trucks moving!"

Timeline in the r3 chain run (fight2 starts at 561.6):

| t | Net take | Length | Under |
|---|---|---|---|
| 588.0 | an_notstop | 4.2 s | (a follow call) |
| 603.8 | death_7 (a scream) | 4.5 s | st_s2_crossfire |
| 625.7 | an_cmd_wire | 6.1 s | st_s6_zoom |
| 643.0 | death_e5 | 3.9 s | clear |
| 659.1 | cv_7 | 6.3 s | st_s6_caught |
| 679.4 | death_6 | 3.7 s | st_hq_deny1 |
| 694.6 | death_2 | 7.0 s | st_s8_owe |
| 708.7 | death_5 | 6.8 s | st_s1_req3 |
| 722.0 | cv_8 | 2.3 s | st_hq_expend |
| 734.1 | an_dragged | 5.9 s | clear |
| 747.2 | death_e2 | 3.9 s | st_s1_broken |
| 764.2 | death_1 | 5.3 s | st_hq_court (the climb) |

Twelve takes in 200 s:
- sparse at first (one every 15-20 s);
- every 13-15 s once the Grapplers are on the line;
- never more than one at a time.

## Performance

Windowed runs at 1600x900, vsync off, `--prof`, one at a time, the same machine. Results are FPS mean / 1 % low / min. Draws and prims are the medians of the 2 s PROF rows.

| Beat | Before | After | Draws (before / after) | Prims (before / after) |
|---|---|---|---|---|
| start (pad, patrol) | 389 / 202 / 138 | **405 / 214 / 140** | 354 / 339 | 0.99M / 0.87M |
| fight1 | 293 / 138 / 102<br>292 / 123 / 95 | 289 / 131 / 89<br>288 / 125 / 79 | 462 / 495 | 1.04M / 1.35M |
| fight2 (depot) | 172 / 76 / 59<br>171 / 78 / 61 | **192 / 88 / 49**<br>**187 / 88 / 64** | 484 / 442 | 1.16M / 0.87M |
| flee (the run) | 327 / 160 / 75<br>327 / 164 / 78 | 310 / 147 / 58<br>309 / 152 / 77 | 446 / 460 | 0.80M / 0.97M |
| laststand | 262 / 111 / 81 | **310 / 142 / 106** | 474 / 394 | 0.88M / 0.89M |

Load time (process start to the first beat) is 19.1-19.4 s on both builds. Peak working set is 2.32 GB after against 2.34 GB before; commit is 3.28 GB against 3.30 GB.

- **Better:** start, the depot and the last stand.
- **fight1:** the same within run-to-run noise.
- **flee: 5.5 % lower mean, 5-8 % lower 1 % low.** The world GPU time is +0.1 ms: 0.65-0.78 ms against 0.53-0.64 ms, because more terrain and trees are in view along the west side's ridges than over the old basin. That is the scenery of the Developer's route, not the mission's content. Every flee frame is still under 13 ms (min 58-77 FPS).

## Other kitayama missions (the airfield move)

These were moved with the airfield (3650 m east, 500 m south):
- Prologue I's and the training flight's hangar set, apron marks, range and HAF end;
- THE MINAMIDA LINE's pad spot, with its RTB's last turn brought across the valley;
- the capture scenes' pad starts.

Sorties use the zone's waypoints (start_1, extract_1, resupply_1), which moved in the v3 overlay.

Two fixes found by QA:
1. **The control tower.** On the apron's north-east corner it stood in the climb-out north-west to Asahi. In v3 it is at the south-east corner (`base.tower`).
2. **The training flight's launch.** The flight swung back over the 61 m Hangar Four on the turn. It now climbs out north first (via `dep`); 3 of 3 runs are clean.

## QA

`python tools/qa_sweep.py --jobs 3 --only 'story|ff_|lj_|refugee|captain|tutorial|prologue|training|wingdeath|mp_'` ran 107 jobs. 106 were OK.
- **mp_netpanel FAIL** ("lounge host: rows 1"). It fails identically on master `34a219e2`, so it is not this change.
- **story_tutorial_02_real:** re-run after the two fixes and clean (3 of 3).

Story runs:
- Full story_01 runs: 3 chain and 3 real. All reached the epilogue and debrief (TOTAL LOSS - NOBODY CAME BACK, the story's ending).
- The ff_* scenes: all OK.
- prologue_01, tutorial_02, story_02, captain_wing, refugee_evac, LASERJAGD on kitayama: all OK.

## QA re-test (2026-10-18, later): three route fixes

Five real `--auto=story` runs (fixed 60 fps, headless) found the lead doubling back in three places. ORDER PACE caused two of them. On arrival, the next beat's post order is a ticket, and the lead carries on as she was until it has been said (up to about 11 s). The third was in the dive.

| Where | Before | Fix |
|---|---|---|
| Depot arrival (transit2 into fight2) | At 160 m/s she ran 0.8-0.9 km past the depot (to about (-6600, -14200)), then turned back | transit2's lead `approach` {r 220, k 0.25, min 50}: she eases in and stops at the depot |
| First fight (contact1 into fight1) | At 110 m/s she ran about 320 m past the village, then turned back. Iwasaki's st_s6_okay was cut by st_s1_posts in 5 of 5 runs | contact1's lead `approach` {r 200, k 0.1, min 40}: no overshoot, and contact1 runs about 3 s longer, so st_s6_okay finishes |
| The dive (lasers, `pick_up`) | The laser hit is about 1 km west of the run's first legs. The end of the nearest leg (r04) lay behind her: she turned north and flew about 600 m back before heading south-east | New lead option `"ahead": true` (story.gd): after the pick-up she skips any turn point behind her direction of travel. She now turns east onto r05 with no northward run. Only story_01 uses it |

Verified in four more real runs and ff_climb. All four reached the epilogue and debrief with 0 script errors. Morishita's leak fired every run: holed, then 5-6 cut-outs, then the flame-out within 2 s of the lead holding short (about 465 m out), and she walks in and lands 9-11 s into farm.

## Kurosawa's Destroyer brought forward; the frame spikes (2026-10-18, later)

**The Destroyer.** The Developer: "bring it forward but only if there's time, spawn it quite far out as all players are probably out of ammo".
- `gallop_bring` (laststand, as Morishita dies + 0.8 s) wakes kd and brings it 750 m out beyond Kurosawa's post. It charges in across the fields, paced to be about 130 m off her when her scream's cue comes (about 14 s later). Her gallop kill then takes it the rest of the way: impact 3-4 s into the scream.
- **Only if there's time.** Four already down (down_b), she's already going, or it's too far out at her cue (over 300 m): the claw, as before. Nothing wakes the Destroyer otherwise, so it's still the only one in the mission.
- **Reliability.**
  - It's held at 40x hp and never dropped as "left behind" while it's the story's prey (swarm.gd: F_PREY creatures aren't demoted to dormant).
  - If she's knocked down out there, she isn't breached on the spot: it runs her over where she lies.
- **Results:**
  - **Destroyer kill:** 4 of 4 runs that reach her death in laststand (2 chain, 2 `--tough`), ff_kurosawa and ff_laststand.
  - **Claw:** real runs where Four is downed before Morishita dies, so the story is in down_b. That was every untoughened real run.

**The frame spikes** (headless, `--prof --hitchlog`, story_01 real):

| | Before | After |
|---|---|---|
| The switch to the run (lasers +11.6 s) | 40.5 ms (~2 ms of it per log line) | under 25 ms |
| The lasers beat start | 35.8 ms | under 25 ms |
| The funeral's cue (built in one frame: 37 chibis 98 ms, the painted ground 31 ms, audio 17 ms) | 116.5 ms | 3 ms (built a person a frame while the epilogue plays, the files loaded on a thread: Funeral.prepare) |
| contact1's frames over 30 ms | 3 | 0 |

- **The print cost.** With `flush_stdout_on_print` on, every `print()` is about 2 ms headless. The story's and the radio's log lines are now held for the frame and printed as one block (LogBatch).
- **Left:** fight2's heaviest moments (45-65 ms, once or twice in 200 s, in the wingmen's or the swarm's own work, at random moments that change from run to run), and a 32 ms frame as the flight's all down at the first fight.
