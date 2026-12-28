# THE MINAMIDA LINE (story_02): the Developer's fixes, round 2 (2026-10-13)

The Developer's notes on Story Mission 2 were queued on 2026-10-11. A first pass that night (commit 0fa98d0c)
covered all seven. This round checked each one in captures and fixed what still didn't hold up.
Captures are in `builds/trailer/minamida/before/` (master as it was) and `builds/trailer/minamida/after/`.

## 1. Comms vs placement: the wing is now on a real hill
- **Before:** the first pass's "overwatch" was a shelf on the east valley wall (3230, 7080). It was a gentle
  slope with a cleared brown patch on it. From the cockpit and from outside it read as a field. The fight was
  out of sight behind a tree line (`before/hillcam.avi`, `before/watchfp.avi`).
- **Now:** the wing uses the knoll in front of the east half of the line.
  - It is an east-west ridge 600 m long, with its crest at 150-155 m. It rises 60-70 m over the valley floor on
    every side.
  - It is the most prominent ground within 3 km of the line. I found it from a height grid, using
    `--ceilmap --ceilpt=x,z;...`, a new test switch in `story_front.gd`.
- **The posts:** the wing stands line abreast along the knoll's steep west shoulder, 30 m apart, at 128-135 m.
  - Kurenai is in the middle and Four is on her right.
  - Everyone faces west over the valley: Outpost Two is 0.65 km below, Sector Three 1 km to the south-west.
  - Nobody blocks anyone's line of sight. In the first placement, Kurenai's optics (the zoom inset) were filled
    by a wingmate's back.
- **Laser-class:** a standing TSF on its post is 62-69 m under the Okumura group's far ceiling.
  - That keeps it clear of the ceiling hologram's 40 m SHOW_MARGIN. On the very top it would be 43 m, and the
    red sheet would hang over the whole view while they watch.
- **The probe:** the probe and its two echelons moved 350-500 m west, so their nearest edge is 480 m or more from
  the posts. Swarm ACTIVE_R is 340 m, so nothing breaks off to hunt the wing. Outpost Two is still in their path.
  The front's shells (front_life `impact`) moved with them.
- **The rest:** the clearing is now tight round the posts, so the knoll keeps its trees and reads as a wooded
  hill. The ROUTE param now says "the knoll in front of the east end". The voiced lines ("the high ground", "sat
  on that hill") already fit.
- **Captures:** `after/hillcam2.avi` (the wing on the crest, the valley below), `after/knollcam.avi` (the knoll
  from the valley floor), `after/hillwing.avi`, `after/watchfp.avi`.

## 2. Calmer TSF pilots
The first pass already gave Zero wing FIREFLIES' instructor steadiness plus `fidget` 0.3. On the hill they stand
on posts (`perimeter` and `settle`). The captures show them standing still on their posts and riding with the
lead in flight. Nothing more was needed.

## 3. More army presence
- **Artillery:** `front_life` now takes `batteries`, `rocket_sites` and `arty_k` from the spec.
  - Story Mission 2 has 6 batteries (was 4) and 4 rocket-truck sites (was 2), firing 1.4x as often.
  - These are cosmetic GPU ring-buffer effects with no new nodes.
- **Death screams on the net:** `army_net` gap_k went from 0.75 to 0.55, and siege_death_p from 0.7 to 0.8.
- **Death screams in the world:** every soldier the line loses within 650 m of the pilot can now be heard where
  he dies, through the hull.
  - Code: `defences.gd _lose` plays `def_scream`, using the shared `intense_male_death_*` takes.
  - It plays at most one every 0.9 s, so a section going under is a few screams, not a wall of them.
  - It uses the defences' positional audio pool: no allocation, and it's dropped first under load.
- **The battle line:** the first pass's tanks and IFVs behind the trench are now in plain view from the knoll.

## 4. Long-range tracers as giant cubes
- **The cause:** `defence_fx.gd`'s streak, which draws the front's MG posts, the trench guns, mortars and rockets.
  - Its width grew in metres with distance, 0.5 m x (1 + 0.004 d), which is 6.5 m wide at 3 km.
  - It was a hard-edged flat quad. A round flying toward or away from the camera foreshortens to its width,
    leaving a glowing square: a "giant cube".
  - It was worst through the narrow field of view of the zoom inset, and at the RETRO resolution, where each
    square becomes a block of pixels.
- **The fix:** the streak is its true width, or 1.1 px of a 480-high view if that is thinner. It is dimmer
  rather than wider when it's that thin, and soft across its width.
  - The pixel size is measured by projecting a metre at the round, so a zoomed view sees the true width.
  - Watch out: `PROJECTION_MATRIX[1][1]` and `VIEWPORT_SIZE` read in this vertex() gave a metres-per-pixel value
    hundreds of times too big. Every far tracer became a slab hundreds of metres tall (caught in the first after
    capture; the shader comment records it).
- **Weapons tracers:** `tracer.gdshader` (the weapons' tracers, which the army's guns use too) now shrinks the far
  glow's true width to 25% over 450-1600 m (`far_wk`). The near glow stays as big as the Developer asked for.
  Magnified kilometres off, a round no longer shows as a fat blob.

## 5. Kurenai and the three: no bare "Four"
- **Already done in the first pass:** the briefing ("Zero-Four", re-recorded) and every in-flight call to the
  player. Those are callsign calls with a `to` field.
- **What still said "Four":** the stock grief screams that play when the player dies, with no story alias in
  story_02.
  - Kurenai: "Four...! ZERO-FOUR!" and "Four! FOUUUR!"
  - The three: "FOUR! NOOO!"
- **The fix:** the story's alias now swaps those for its own grief calls, `st_ml_{ku,01,02,03}_grief_{a,b}`.
  - These are calls to the player: `to: player`, scream intensity.
  - The callsign clip is stitched on the front, so the subtitle reads "ZERO-4, NOOOOO!" for whatever slot and
    wing the player flies.
- **Third-person lines:** CP's and Kagari's "Four's down / Four's ejected / Four's jump units / Four, we're
  reading a self-destruct" are silenced. The story's own disabled-block lines carry those moments.
- **Mourning filter:** `radio.gd _mourn_ok` now lets a story's `*_grief*` alias through. Without that, the
  mourning filter dropped the swapped line.

## 6. Objective marking
The first pass's ObjectiveHolo is on from the seismic alert. It shows:
- a red lane with chevrons down the valley, labelled DESTROYER-CLASS WAVE;
- a red curtain 800 m out from the trench, labelled RED LINE: STOP THEM HERE;
- the same lines on the minimap.

From the knoll the lane runs straight out ahead of the wing to the north, and the red line runs under their
feet. See `after/reveal.avi`.

## 7. The Destroyers as a more discrete line
- **Before:** four formations, 170 m half-width and 260 m deep, with 48 Destroyers each.
  - The herd layout (`Swarm.herd_layout`, untouched) sets its depth from how many Destroyers there are per metre
    of front: about 10 ranks, 310 m deep.
  - Four mobs with gaps between them.
- **Now:** five formations abreast, 400 m apart and 400 m wide, shoulder to shoulder. They make one unbroken 2 km
  front, a shallow crescent.
  - The herds run about 7 deep (210 m), with the tanks and warriors 170 m behind.
  - It is the same 600 BETA, 190 of them Destroyers (was 192).
- **The meander:** the weave is now 12 degrees either side over 48 s.
  - A new third value is the phase step between neighbouring formations (`story.gd` advance). At 0.5 rad, the
    whole line sways left and right together with a slow ripple, instead of each mob on its own beat.
- **Captures:** `before/wavenear.avi` vs `after/wavenear.avi`, from the line's side as the wave arrives.
- **What wasn't touched:** the creature's gait and speed (other helpers own them).

## Also fixed
- **Ending B was never remembered.** The `mark` cue in `story_front.gd` had lost its case label in a merge. Its body
  was left under `dist_call_off`, so every `[t, "mark", "A"|"B"]` was an "unknown cue". A breached line still got
  Oba's ending-A thanks and an ending-A debrief. The case is restored.

## New audio
- 8 grief bodies in `audio/radio/body/`.
  - Tsukikage's (02) and Hayabusa's (03) (`st_ml_02_grief_*`, `st_ml_03_grief_*`) are new ElevenLabs bodies
    (`node tools/voice/callsigns.mjs bodies ...`). Gemini clip QC passed them 9-10/10.
  - Kurenai's and Kagari's (01) are cut from their own approved stock grief takes, after the name (`body_from`).
    New generated takes came out flat (3-5/10 three times), and the cuts scored 8-9/10.
- No other voice lines are needed.

## Captures (`builds/trailer/minamida/`, Movie Maker at native 1080p; mp4 copies in `mp4/`)
- **before/:**
  - `hillcam`: the old shelf from behind.
  - `hillwing`: an orbit of the wing.
  - `watchfp`: the cockpit on overwatch, the probe and the zoom inset.
  - `reveal`.
  - `wavecam`, `wavelow`: the intercept as a skip-to starts it.
  - `wavefront`, `waveside`, `wavenear`: the charge from fixed cameras.
  - `brief`.
- **after/:** `hillcam2`, `knollcam`, `hillwing`, `watchfp`, `reveal`, `wavenear`, `fight` (race to intercept,
  chasing Kurenai, 150 s) and `brief`.
- **Script:** the captures were driven by `tools/trailer/capture.sh` (TRAILER_NATIVE=1) from a scratch script.
  - Camera recipes: `--beat=watch --zonecam=2330,205,6110,1350,90,6400` (the wing on the knoll) and
    `--beat=reveal --zonecam=900,260,2700,900,60,1100` (the charge arriving).

## QA (2026-10-13)
`python tools/qa_sweep.py --only "story_02|wingdeath$|mp_sortie_together$|briefing|audit|pause-mission|devflags-radio|devflags-off|bugnote-sortie|captain_wing"`:
24/24 OK, no script errors, no warnings.
- `story_story_02_chain` is a VICTORY, ending A. The old "unknown cue mark" warning is gone.
- `story_story_02_real`: the test pilot was knocked down and swarmed in the intercept in both sweep runs. A third
  run on this branch came home with ending A. Master's real run is the same coin toss: one ending A, one crash on
  the pad landing.
