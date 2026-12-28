# Half-rate AI, and the sword trail (perf, 2026-12-13)

The Developer asked for the two biggest FPS routes to be tried: BETA and army on one physics tick, wing and mission on the
next (1), and the TSF animation in C++ (2). Branch `perf-half-rate-pose`.

## What came out of it

| | State | Saves |
|---|---|---|
| Sword trail in C++ (`native/swarm/src/sword_ribbon.h`) | ON, same picture | ~2.5-3 ms a frame with cuts going through (BEACHHEAD's hold: 8.1 -> 5.2 ms CPU a frame) |
| Half-rate AI (`--half-ai`) | OFF, a test flag | 1.55 ms a physics tick, ~0.8 ms a frame (THE SEAWALL's breach and BEACHHEAD's hold) |
| Pose glide (`--pose-glide`) | taken out again (in the branch's history) | 0.15 ms a frame in third person, nothing from the cockpit |

Headless, 75 s a run, the Developer's PC. The bench stops at 144 fps, so the CPU ms are the figures to go by.

## The sword trail

`mdl` ("model") was read as the TSFs' animation until now. On BEACHHEAD's hold 2.1 of its 2.5 ms were the ribbon behind a
cutting blade: rebuilt every frame in GDScript, six vertices a square, up to ~8,600 calls, 1.8 ms a ribbon. `SwordRibbon.build`
makes the same points once each with indices: 0.011 ms. The trail also forced a full pose every frame on a machine the
animation LOD had skipped (`_catch_up`, ~0.23 ms a frame): now such a machine gives it a sample on the frames it's posed.

Checked: 281,232 points against the script's, worst 0.14 mm, colours the same; drawn side by side, every pixel the same.
`--sword-trail=gd` is the old one, both parts.

## Half-rate AI (`--half-ai`)

Even ticks: the BETA, the army, the line's guns. Odd ticks: the AI wing and the mission. Each gets both ticks' time
(`half_dt`). The player, every round, the lasers on the player, the radio and the net stay on every tick. Hosts and solo only;
not in training or the showcase. `Swarm.half_ai` is the flag, `Swarm.half_on` whether it's running this tick (main.gd).

- BETA near a human are carried on along their last step on the tick between (`SwarmCore.glide`), so they move at 60 Hz.
- A wingman in a blade fight keeps every tick; the rest coast with their turn and stride (wingman.gd, `_lod_coast`).
- THE RULE for anything that counts ticks on either side: a tick is two. Halve "every Nth tick", double "N a tick".

**The bug that rule comes from.** The swarm's pass every 0.2 s has three parts, the last on its 8th tick: at half rate the next
pass starts after 6, so the last part never ran. No BETA was let go dormant again and no jammed Destroyer-class freed; about
twice as many stayed awake inside the wall. `--swarm-parity` can't see that kind of thing. The way to check it is the fight itself
over time, off against on: STORY's "hunting" line and "BETA behind the wall". Now: 94 62 46 30 24 13 off, 93 56 47 31 24 19 on.

| THE SEAWALL's breach | off | on |
|---|---|---|
| CPU a frame | 5.8 ms | 4.95 ms |
| a physics tick | 7.5 ms | 5.9 ms |
| the slowest 1% of frames | 13.8 ms | 11.5 ms |
| of the tick: mission / army / BETA / wing | 1.34 / 1.37 / 0.76 / 1.46 | 0.71 / 1.01 / 0.49 / 1.37 |

The wing hardly gains: most of it was on every 2nd-4th tick already (its LOD).

**Not done, so it stays a flag:**
- Nobody has flown it. All of this is headless.
- These move at 30 Hz with it on, and may look jerky close to: whole unbroken BETA masses, BETA leaping or swinging, army
  vehicles on the move, the evacuation's crowds.
- Co-op hasn't been run. `--swarm=gd` (no native library) isn't supported, the Hive's tunnels weren't checked.

## The pose glide, and why not

A full port of `_pose` was judged not worth it (docs/native_pose_plan.md), so this posed a TSF near the camera every 2nd frame and
eased its parts between in C++. Guessing ahead instead was off by nearly as much as the parts move. Easing looks right but draws
the limbs up to a pose late, and at a 1440p view with the wing in sight `model` went 1.18 -> 1.03 ms a frame. With the trail
fixed, all the TSFs' animation is ~0.3 ms a frame from the cockpit and ~1.1 in third person: not a big cost any more.

`--anim-view=2560x1440` makes a headless run's animation LOD go by that view; without it every machine counts as tiny.
