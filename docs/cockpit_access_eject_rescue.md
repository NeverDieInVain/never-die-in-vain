# Cockpit access, ejection and rescue: design proposal (2026-10-22)

Status: **(b) the ejection is BUILT (2026-10-22, "eject v2", see 2b below).** **Boarding B, the belly shaft hoist, is BUILT
(2026-10-23, see the last section).** The rest (the rescue, the front opening, the jump seat) is still DESIGN ONLY: the
Developer approves it before any work starts. (2a's ladder is superseded by B.)
Captures of the current system are in `deliverables/cockpit_systems/current/`. The proposal block-outs are in
`deliverables/cockpit_systems/proposal/`. The Blender block-out scripts are in `tools/blender/design/`. They are
mockups only and are not game meshes.

**How the captures were made:**
- **The in-game embark:** `-- --shots=DIR --auto=ground --embark=board --at=...`
- **The eject:** `--auto=selfdestruct` (the J at 10.6 s)
- **The interior:** `--auto=ground --noembark --nohud --nocomms --vlook=...`
- **The model-only boarding hooks and the pod arc:** `res://tools/capture_cockpit_systems.tscn -- --out=DIR`, windowed, quits by itself
- **The block-outs:** `blender -b --python tools/blender/design/mock_cockpit_access_{ext,int}.py -- OUTDIR`

The Developer's brief:
- Replace the elevator-platform boarding with a simpler **telescopic ladder that has a rail you step on to ride up**, closer to lore.
- Detail **how the cockpit block is ejected**.
- Add a way to **rescue a downed teammate into your own cockpit**: power the screens off, open the block and let
  them in. This is very risky and needs cover, which also explains why FIREFLIES' rookies never did it.
- Decide **where the passenger sits**.

The Developer's later steers, all applied below:
- The passenger sits on a **fold-down seat with webbing on the right side**, very cramped.
- **The cockpit interior is locked.** The only interior changes are:
  1. that jump seat, stowed flat when it is not in use;
  2. extra photo slots on the left wall (placements only, no new structures);
  3. the front panel visibly **opening while you sit in the seat**, with the real outside visible through it.
- The right-hand keepsake photo slot **stays where it is**.

---

## 0. What exists today (measured, captured)

### Boarding (`scripts/embark.gd` + the `MechModel` boarding hooks, `scripts/mech_model.gd` ~5505)

| piece | today |
|---|---|
| hatch | `HatchPivot` is the upper half of the V prow, hinged at its top edge (torso frame `(0, 4.3, -1.55)`). It swings **105 deg** up and forward into an awning. |
| block | `CockpitBlock` is a 1.6 x 1.5 x 2.2 m box (the outside model). Over the last 60 % of `set_hatch` it slides out from `BLOCK_SHUT (0,3.0,-0.3)` to `BLOCK_OUT (0,2.85,-1.85)`. Its front is open, so you climb straight in over the lip. |
| lift | `BoardingLift` has 3 telescoping rail pairs and a 1.8 x 1.5 m platform with hand rails, hung under the block's front lip (`LIFT_MOUNT (0,-0.8,-1.25)`), always plumb. **These are GDScript boxes, not a Blender mesh.** |
| sill height | about **13 m** above the feet (hips 10.35 + torso 0.6 + block floor about 2.05) |
| timeline | `E_HATCH` 0-1.4 s, `E_LIFT_DOWN` 1.0-2.8, walk 0.5-3.0, `E_RIDE` 3.1-5.4 (about 5.6 m/s), `E_CLIMB` 5.4-6.2, then the cut inside (dark screens), seal 6.9, boot 7.3, feed 10.2, control 10.5. Disembark is about 6.6 s. |
| k89 | The Kagerou's Blender build (`tools/blender/k89_torso.py`) puts the upper V plates and the hatch faces on the `hatch` part (seam at y 2.15) and keeps the bay `torso_bay` open behind it. The block and the lift come from MechModel's shared GDScript hooks. |

Captures: `current/sheet_1_boarding_ingame.png` (the mission-start embark, frame by frame) and
`current/sheet_2_boarding_hooks.png` (the hatch, block and lift on the Kagerou, from `tools/capture_cockpit_systems.tscn`).

### Eject (`scripts/last_resort.gd`, `PilotMech.eject`)

- **J** works once the self-destruct is running or the machine is doomed or crippled. It does not work in FIREFLIES (`no_eject`).
- **The jam:** when downed and being breached, `eject_works(h)` rolls against `smoothstep(hatch integrity)`. A failure shows
  "EJECT FAILURE - HATCH JAMMED", plays a dull thunk, and blocks a retry for 1.2 s.
- **The flight:** the pod spawns **13 m up and 2.5 m behind** the hull's origin. It launches back at 19-24 m/s, up at 24-28 m/s, plus side scatter
  and half the hull's velocity, then flies a pure ballistic arc. In game it took **about 5 s, peaked about 45 m up, and landed about 110 m back**
  (log: `POD LANDED at 15.5 s, 109 m from the mech`). It lands with a jolt. Pod armour is 150, and clingers can gnaw it.
- **The pod mesh** (`pod_node`) is a 2.4 x 2.2 x 3.6 m box with a hatch, orange stripes and a "spent motor". **That is bigger than the
  1.6 x 1.5 x 2.2 m block it is supposed to be.**
- **The pilot's view:** both hands yank the yellow-black handles (`pull_eject`). After 0.35 s the view becomes an outside "pod camera"
  looking back at the machine (EJECTED 緊急脱出, altitude and speed).

Captures: `current/sheet_3_eject.png` (the arc from the side, the landed pod, and the in-game pilot view through to the self-destruct).

### The cockpit interior (`scripts/cockpit.gd`, `cockpit_dress.gd`, its own little world: eye at the origin, -z ahead)

| item | where (m) |
|---|---|
| front screen | z -1.6, 3.6 wide, y -1.0 .. 1.25. The side screens are hinged on its edges at 60 deg; the far edge reaches **x ±2.8, z 0.13**. |
| chin screen | slopes back from the sill (y -1.0) under the feet |
| floor / roof | y -1.75 (5 x 3 m, z -1.5..1.5) / y 2.2 |
| side walls | x **±2.85**, z -0.6 .. 2.4, y -1.4 .. 1.8 |
| side consoles (pods) | x ±0.6..1.2, z -1.0..0.3, top about y -1.0. The right "status" MFD is at (1.3, -1.05, -0.2). |
| seat | pan y -0.98 at z 0.05 (0.58 wide), back at z 0.37, headrest wings at x ±0.25 |
| left wall | Ace's polaroid (-2.77, 0.45, 0.9), the post-it under it, the FRONTLINE pinup (-2.775, 0.4, 1.6), 0.84 x 1.26 |
| right wall | KeepsakePhoto `PLACES`: "wall" (2.77, 0.45, 0.9), "back" (2.775, 0.4, 1.6), "high" (2.77, 1.0, 1.25), each 0.46 x 0.56 |

The space **to the right of and behind the seat** is clear: x 1.2..2.85 by z 0.2..2.4, floor to roof.
Captures: `current/sheet_4_cockpit_interior.png` (free-look round the seat).

> **Scale note.** The first-person interior is drawn about **3.5x wider** than the outside block (5.7 m wall to wall, against 1.6 m).
> That is fine for a stylised cockpit, but it means "cramped" has to be sold by placement and posture, not by real
> clearances. In the outside block's true size, the jump seat would be a 0.35 m gap behind the right console, which really is cramped.

---

## 1. Lore findings (Muv-Luv)

Sources were hard to reach. The Muv-Luv Fandom wiki returns HTTP 402 to automated fetches (its API and mirrors too), so
the wiki claims below come from **search-engine summaries of the wiki page**, not from reading it. I could not verify any
scene directly. Treat everything here as "probably canon, check before quoting it in game text".

| claim | status | source |
|---|---|---|
| The cockpit is a standard **Control Unit** (Japan: "Type-92 Control Unit"), designed and patented by Markin-Berger, used worldwide | canon (secondhand) | [Muv-Luv Wiki: Pilot Systems](https://muvluv.fandom.com/wiki/Pilot_Systems) (search summary) |
| It holds the electronics that slave the TSF's optics to the pilot suit's **retinal projectors** (a head-mounted display, so there is no windscreen) | canon (secondhand) | same |
| It is **fully ejectable, usually from the rear** of the TSF | canon (secondhand) | same |
| **Air-inflated cushions** can deploy to soften the landing after ejection | canon (secondhand) | same |
| An **exoskeleton system** is usually fitted to help a ground escape after ejection | canon (secondhand) | same |
| In a rescue, **allied TSFs can carry off the whole Control Unit** | canon (secondhand) | same |
| The fortified suit's midsection hardens on sudden shock, and the suit is **bolted into the seat** (2 at the lower back, 4 at the lower legs) | canon (secondhand) | same |
| Propulsion of the ejected unit (rocket, gas), any chute, what the ejected unit looks like | **not found** | no |
| How pilots board (gantry, ladder, winch), how the chest opens | **not found**. Hangar gantries are the usual depiction as I remember it, but that is unverified. | no |
| Two-seat Control Unit variant, or tandem TSFs | **not canon as found**. One page describes an "elongated Control Unit for two people", but it is a fan tabletop setting. | [fables.gg (fan setting, NOT canon)](https://fables.gg/worlds/93966463-37a3-4adc-828a-b27525b8e9f8/lore/pilot-systems) |
| Riding double, or rescuing a pilot into another TSF's cockpit | **not found**. I believe the XG-70 has room for more than one person, but it is a different machine and I could not verify it. | no |

**Our inventions** (said plainly):
- the telescopic ladder and step rail;
- the rear eject door, its charges and motor;
- the drogue;
- the jump seat and webbing;
- the rescue procedure;
- the first-person front opening.

The canon pieces we lean on are rear ejection, landing cushions, the post-eject exoskeleton, allied TSFs carrying a Control
Unit, retinal projection, and the suit bolted to the seat.

---

## 2a. Boarding v2: the telescopic ladder and step rail

`proposal/sheet_A_boarding_v2.png` (b0..b7)

**The hardware.** The **boarding rail** (a telescopic ladder that hauls you up: nobody climbs it) has **7 nested sections, each 2.0 m long**.
The count comes from packing: 13 m of reach has to stow in a 2.2 m floor. In play it reads as one rattle, not seven clacks.
At the foot is a **step rail**:
- a red 0.95 m tread you stand on, and a grip bar 1.15 m above it on two posts;
- fully extended, it reaches the ground from a 13 m sill.

It stows **flat under the cockpit block's floor**, lengthwise. The nest is 2.0 m long and the floor is 2.2 m deep. It hangs from a
pivot under the front lip, the same mount point the lift uses today. While the block is home, it is out of sight inside the chest.

**How it deploys:**
1. The hatch swings up. This is unchanged: the 105 deg awning.
2. The block slides out. Also unchanged.
3. The ladder unlatches and **swings down 90 deg** to hang plumb (b1 to b2).
4. The sections **drop out under gravity** on a damped cable, so they rattle out one after another (b3).

**How the pilot rides it:**
1. Walk to the foot and put **one boot on the tread**, both hands on the grip bar. The suit's thigh clip snaps onto the post.
2. A winch in the block **reels the sections back in**, so the step rail and the pilot ride up the face of the chest (b4). This is a ladder that hauls you up: not an elevator, and not a climb.
3. At the top the tread stops level with the sill. Step over the hazard-striped lip into the footwell, then turn and drop into the seat (b5).
4. The ladder swings back up under the floor as the block slides home.

**Timings.** The total is about the same as today. The ride is a little slower, which reads as more "machine".

| s | event |
|---|---|
| 0.0-1.4 | the hatch opens (unchanged) |
| 0.6-1.4 | the block slides out |
| 1.2-1.8 | the ladder unlatches and swings plumb (clunk, then a swinging creak) |
| 1.6-3.2 | the sections drop out (a ratchet rattle, 7 clacks) |
| 0.5-3.2 | the pilot walks in (unchanged) |
| 3.2-3.6 | boot on the tread, hands on the bar (a figure pose) |
| 3.6-6.2 | the winch hauls up: a slow take-up, a peak of about 6 m/s, and a long ease-in at the top, so it reads as weight rather than a fast elevator. The cable whine pitches up as it slows. |
| 6.2-6.9 | step over the sill and in (the climb anim); the ladder swings up under the floor |
| 7.0 | cut inside, then the seal and boot as today (all later times +0.7 s; control at about 11.2 s) |

Disembark is the reverse: the pilot steps onto the tread at the sill, the winch pays out, and they ride down. It still takes about 6.6 s.

**Why it is better.** It is a lighter, more plausible thing to pack into a block that has to be ejectable. It reads well at
distance as a thin silver line with a red rider. It is the same piece of kit the rescue uses (2c). And it drops the big
platform that clips through the shins.

**Build notes.**
- The ladder is a **Blender** part (`tools/blender/k89_ladder.py`): 7 section meshes and the step rail, in the block frame.
- MechModel's hooks keep their API (`set_lift(0..1)`, `lift_point()`, `entry_point()`). Only what they move changes: the swing angle, then the section offsets.
- The GDScript lift boxes are deleted.
- `PilotFigure` needs a "ride the rail" pose (one foot on the tread, both hands up).

## 2b. The ejection sequence

> **BUILT 2026-10-22 (eject v2, the Developer: "try it, let me see what you come up with").** B1, the rear exit, with
> the low flat arc and the drogue; the jam kept exactly as the Developer set it on 2026-10-15 (option ii). Captures and
> contact sheets: `deliverables/eject_v2/`. What changed:
>
> | piece | where | what |
> |---|---|---|
> | the back door | `tools/blender/k89_torso.py` (EJECT_DOOR; `EJECT_DOOR=0` builds the old pack), `assets/tsf/k89/k89_torso.glb` | the pack's centre between the jump units, under the rear RCS pair (\|x\| < 0.86, y 1.85..3.44, its outer 0.4-1 m), is cut out of the same hull as part `door` (pivot `MechModel.DOOR_PIVOT` (0, 2.65, 2.7)); behind it a 1.68 x 1.57 m tunnel through the pack and the ribcage's back to the block (walls the bay's black, the frame round the opening frame grey). Shut it is the same surface: the before/after renders differ only by the surface grain (the bake atlas re-packed), no seam (`deliverables/eject_v2/closed_back_before_after.png`). |
> | the pod | `tools/blender/k89_pod.py` -> `src/k89_pod.blend`, then `tools/blender/k89_pod_bake.py` -> `assets/tsf/k89/k89_pod.glb` + `k89_pod_albedo.png` | the real block, **1.6 x 1.5 x 2.2 m** (MechModel's CockpitBlock), 1.4k tris (1.9k with the bags and drogue). **A sleek sarcophagus (the Developer 2026-11-09, second pass):** one smooth lofted armour shell, its shoulders at the hatch end (the full width and height) tapering to the foot (the tail, 1.25 x 1.3 m), a crowned lid sloping down to the foot over a flat floor, no window (retinal projection), a proud rim at the hatch and a collar at the tail. What the lore and the code need is sunk in or painted: the sealed hatch, its hinge strip, grab slot and the rescue's red release (a white ring round it), the airbag bay doors low on the flanks, the upper rail channel, the lug pockets (four low bars on the lid's shoulders: a machine's hand, a hoist), the charge frame's struck plate on the tail, small hazard strips at both sills; as geometry only the floor rails, the keel under the floor housing the solid motor (its nozzle in the keel's nose, angled down and forward), the drogue housing a faired blister on the lid's front with the riser mount at its lip (`EjectPod.RISER` (0, 0.8, -1.02)), and the camera lens sunk in the tail face (`CAM_MOUNT` (0.3, 0.4, 1.12)); parts `bags` (4 airbags, inflated) and `chute` (riser, 4 lines, an 8-gore canopy 6 m out). **Paint:** one 1024 block-compressed atlas (`k89_pod_bake.py`) from GPT's tiles (`src/pod_tex/`: gunmetal armour laid triplanar in a worn olive-grey, rescue orange, scorched motor metal), the one orange band round the shoulders the only bright colour, panel lines by world position, one small RESCUE per flank drawn with a real font (`k89_pod_marks.py`), AO, soot round the motor. What the outside looks like is our invention: the lore says only that it is one sealed block, ejected rearward, cushioned by airbags and carried off whole. Shots: `docs/shots/pod_model/`. |
> | the flight | `scripts/eject_pod.gd` (`EjectPod.plan` / `state`) | exact, frame-rate free: 0.15 s the door's charges; 0.30 s the ram shoves the block 4.3 m back (and 0.34 m down, under the RCS pair) along its own rails in 0.3 s (about 29 m/s out); 0.60-1.60 s the motor (its thrust solved at the J so the apex is APEX 17 m over the machine's ground and the landing RANGE 90 m back on that ground; it also kills any sideways drift); 1.75 s the drogue; the airbags below 4.5 m; down on them at REST_H 1.15 m. Measured: lands **90.1 m back, apex 18.4 m, 3.97 s after the J** (standing) / 4.45 s (downed). A breached BACK ARMOUR is a partial burn (0.6: lands short); terrain in the way ends it early. |
> | the picture | `EjectPod` (node) | the block on its rails through the ram, then tail-first along the flight, a hard flickering plume and the game's smoke puffs through the burn, the drogue snapping open and the block swaying under it, the bags firing, a bounce on them and their slow deflation, the drogue lying down. `MechModel.blow_back_panel`: a flash, sparks and smoke at the opening, the door thrown back tumbling (`EjectPod.Debris`) to lie on the ground; the hull's CockpitBlock hidden. |
> | first person | `LastResort._on_pod_beat` / `_fp_ride`, `scripts/pod_feed.gd`, `FeedSplash` "fault", `Cockpit.set_emergency` | the pilot STAYS in the seat (no cut to an outside camera; the cockpit interior unchanged). J: both hands yank the yellow-black handles by the seat's front corners (the "floor handles": `CockpitDress._handles`, now a 0.22 m pull; a jam yanks them again). The screens drop to the fault page (SYS FAULT, MAIN FEED LOST 主映像 喪失, the eject sequence's steps lighting up, flicker, red flares on each knock), the cabin light to a pulsing red lamp. The kicks: the door BANG (jolt, a recoil kick, the screens flash red, the mix muffled and the ears ringing for ~3 s); the ram (thrown forward into the straps: a pitch kick, the seat's shove felt through `PilotMech.accel`); the motor (a second of heavy shaking and a grey-out at the edges); the drogue snap; the landing slam and the bounce on the bags. All through the cockpit's own shake / recoil, so they scale with the player's shake setting. **The corner POD CAM**: the block's own camera (200 x 150 at 12 Hz, one SubViewport on the world, freed with the pod feed), grainy near-monochrome green, a wide fisheye, POD CAM 1, REC, a T+ clock and ALT / speed; it drops to snow on the bang, the ram and the landing; flying it looks along the flight, down it slews round to the machine it left (you watch it go up). J in the landed pod climbs out as before (then the outside view). |
> | sounds | existing SFX | the bang (`shell_blast`, `expl_part`, `hull_tear`), the ram (`sd_slam`, `metal_twist`), the motor (`ally_rocket`, `jet_burst`, `jet_hard`), burn-out (`whoosh`), the drogue (`rs_chute`), the bags (`tank_hiss`, `hop_kick`), the landing (`ground_hit`, `crash_impact`, `rs_canister_land`); other pilots' pods play theirs by distance. No new generation needed. |
> | the jam | `LastResort.press_eject` | unchanged rule (`eject_works(hatch integrity)`, `EJECT_RETRY` 1.2 s, retry as before). A jam now fires the door's charges (the door's gone for good) and the ram slams into the bent rails: "EJECT FAILURE - BLOCK JAMMED", the hands yank again on every try. |
> | AI wingmen | `Wingman._eject` / `_update_out` | the same plan, the same EjectPod, their door blown at its beat. |
> | co-op | `RemotePilot._leave_machine`, `main._on_fx`, `Net` | the others see the door blow and the pod fly the same arc (the pilot's network position flies it; the pod times its own beats; the door from the phase change, and Net fx `ejdoor` when it jams). **NET_PROTOCOL 68 -> 69.** |
> | tests | `data/debug_scenes.json` `eject_v2`, `eject_v2_chase`, `eject_v2_jam`, `eject_v2_wing`; `tools/qa_sweep.py` `eject_v2_flight` / `_jam` / `_wing` | the EJECTV2 lines: range 85-95 m, apex under 20 m, outside the 75 m radius; the jam: 2 jams, 1 pull refused inside the retry, then out. Captures: `--ejcam=behind|far|side|close|pod` (with `"view": "chase"`), `--ejwho=<slot>`, `--podcamdump`. |
>
> Not done (said plainly): the boarding block that slides out of the chest is still MechModel's GDScript boxes (the same
> size and colour as the Blender pod; swapping it for the Blender block belongs with boarding v2). The s94 Shiranui has no
> door split yet (its pod still flies out of the back; nothing is thrown). The FP after-landing view stays in the seat with the
> corner camera; the old outside "pod camera" is gone.

`proposal/sheet_B_eject_v2.png` (e1..e4)

### Options

**B1. Rear ejection through the back door (RECOMMENDED; canon says "usually from the rear").**
The block already slides fore and aft on rails: forward to board. For the eject it runs **backward on the same rails**,
through an **eject door in the back armour** between the backpack halves. This needs one new split in `k89_torso.py`: the
back plate behind the block becomes its own part, `door`.

**B2. Forward ejection.** The hatch is jettisoned and the block fires up and forward out of the chest, reusing the boarding
motion exactly. It is cheap, but it launches you **toward** the BETA you were fighting and over the Tank-class chewing the hatch. It is not
lore. Not recommended.

**B3. Up through the collar.** The head and collar blow off, and the block goes straight up like a canopy ejection. It is spectacular, but it is
not lore, it is a near-vertical climb into the Laser-class' sky, and it needs a head-jettison build. Not recommended.

### B1 step by step

| t (s) | the machine | first person | sound |
|---|---|---|---|
| J | the suit bolts drive home (canon: the suit is bolted to the seat) | both hands yank the yellow-black handles (`pull_eject`, as now). The screens flash a red EJECT and drop to black. | handle clunk, two-tone eject alarm |
| 0.15 | **door charges**: the frame of linear charges round the back door fires and the door spins away | a hard BANG through the seat; the dark screens jolt | sharp crack plus a metal shriek |
| 0.30 | rail locks blown; a **gas ram shoves the block back** along its rails | thrown **forward** against the bolts (you are moving backward); a camera lunge forward | rail screech (0.2 s) |
| 0.50 | clear of the hull: the **solid motor** under the block's tail fires for 1.0 s | crushing G, everything shakes; the main screen comes up on the **pod's emergency camera** (grainy, mono-green, rear-facing) | motor roar |
| 1.5 | burn out; a **drogue** streams to keep it nose-up (stability only, no float) | the emergency camera steadies on the sky, then the ground | wind roar, drogue snap |
| about 3 | **airbags** pop under the block just before the ground (canon cushions) | a heavy thump, then still | airbag bang, crunch, then silence and the BETA |
| after | the pod sits on its spent bags; J opens it and you climb out | "J: OPEN POD / LEAVE" (as now) | |

### Keep it low: no main chute

The Laser-class shoot anything in the air. A pod floating under a main chute at 40 m would be lasered. That is the right
kind of punishing, but it is also an instant, cheap death.

So the recommendation is a **lower, flatter arc**:
- apex **about 15-20 m** instead of today's 45;
- launch about 32 m/s back and 15 m/s up;
- about 3 s of flight;
- only a drogue for stability;
- the canon airbags for the landing.

**A full burn always clears the self-destruct radius**: the landing is held to **85-95 m** back (the 75 m radius plus a margin), with no side
scatter that can drop you inside it. Only a damaged eject lands short:
- a **partial burn**, because the machine's back was hit, or
- a **collision** with terrain or a building behind you.

So a death by your own blast is always the machine's state, never a dice roll. The current `pod_safe` and flight-recorder logic is unchanged.

**The jam (`eject_works`).** The chest being chewed and the hatch being pried **bends the block's rails**, so the rear exit can bind.
- **(i) Recommended, after GPT's critique:** the first pull fires the door and starts a **straining ram** for up to about 1.5 s.
  - The rails screech, the block judders and the screens shake.
  - Within that window it either breaks free (the chance comes from the integrity, as now) or **fails for good**: "EJECT FAILURE - BLOCK RAILS BOUND".
  - There is no retry: rails do not straighten themselves.
  - A failed eject also leaves the back **door-less**, open to clingers.
- **(ii) Today's model, kept as the alternative:** a dull thunk, then a retry after 1.2 s (`EJECT_RETRY`).

This changes the Developer's 2026-10-15 rule, so it is an open question.

**What the pilot sees** is the cockpit interior, unchanged, lit only by the red emergency lamps, with the main screen showing the
pod camera's feed. That keeps the "inside" feeling rather than cutting to an outside camera. The outside pod camera stays as it is
when the pod has landed, so you can see what is coming.

**What wingmates see:**
1. a flash at the TSF's back and a door tumbling away;
2. the block sliding out backward;
3. a short motor plume with a smoke trail (`LastResort.trail`);
4. a low arc, and a puff of dust and airbag on landing.

The radio says "04, ejecting!" as now.

**The pod mesh** should be the **real block** built in Blender: the 1.6 x 1.5 x 2.2 m shell with the motor and airbag housings.
That fixes today's oversized box.

**After landing.** The canon "exoskeleton for a ground escape" is our existing on-foot mode. It is a nice lore hook for why
an ejected pilot can move at all. It must not make them strong (the difficulty rule).

## 2c. Rescue: picking up a downed teammate

### Two cases

**C0 is the normal rescue. C1 is the desperate exception**, for when there is no pod to carry.

**C0. They are still in their pod: carry the pod (CANON).**
- Walk or land next to it and hold I. One hand (it must be empty: the gun is holstered or dropped) closes on the block.
- You fly with it in that hand: the hand cannot fire, there is no sword on that side, and no HAF.
- Put it down at an evac point or a FARP.
- It is cheap, it is lore, and it needs no seat.

**C1. They are on foot (the pod was breached, or they had to leave it): let them into your cockpit.** This is the procedure the Developer described, below.

### C1 flow, long and risky by design

**Target: 10-14 s if the casualty is at your feet**, blind for about 9 s. **The casualty's own movement sets the length**: their walk to the
ladder is the variable part, and the machine's steps are kept tight. The table below is the first, slower draft, with times measured from
the commit. The tightened steps are:
- the commit hold is 0.5 s;
- standby takes 0.6 s;
- the front and block are out by 2.2 s;
- the ladder is down by 3.0 s;
- the ride is 2.5 s;
- the climb-in and webbing take 2 s;
- the seal is 1.2 s;
- the quick boot is 2 s.

**Consent.** A human casualty must accept: "02 is picking you up: I to board". They can refuse or ignore it.

| t (s) | step | first person (front opening: section 2d) |
|---|---|---|
| | **Conditions:** you are on the legs (not NOE or hover), stopped, and within about 30 m of the teammate. Clingers on the hull are allowed, but deadly. | |
| 0.0 | **hold I for 1 s** next to a pilot on foot (the context prompt is "I: PICK UP 03"). This commits you. You auto-key the radio: "**Cover me, I'm picking up 03!**" (a PTT gesture). The AI wing gets a **COVER** order: they ring you at 60-120 m and shoot anything inside 250 m. | left thumb on the comm hat |
| 1.0 | **screens to standby**: the right hand throws the master lever (the existing "order" lever on the right pod, a new gesture entry) | the feed dies to SYSTEM STANDBY (`FeedSplash` "down"), then black. You are **blind**. Fans spool down. |
| 1.8 | **hatch release**: the left hand pulls the existing jump-unit master (the "units" lever) | a clunk, the seal hisses; daylight cracks under the front panel |
| 2.0-3.4 | **the front opens**: the hatch swings up outside, and inside the front panel lifts with it. The block slides out. | the real outside floods in: smoke, light, unfiltered gunfire and the BETA |
| 3.0-5.0 | **the ladder drops** (2a) | the top of the rails is visible beyond the sill |
| 3-9 | **the teammate comes to the foot.** An AI walks or runs by itself. A human uses on-foot controls and presses I at the foot to grab the rail. | lean to the sill (look down) to see them |
| about 9-11.5 | the winch hauls them up | hands appear on the sill, then a helmet |
| 11.5-13.5 | they **climb over the sill**, squeeze past the right console, drop the jump seat and pull the webbing over (canon: they are not bolted in) | free-look right: them strapping in |
| 13.5-15 | **seal**: the block slides home, the hatch shuts, the front panel comes down | daylight narrows to a slit, then black |
| 15-18 | **reboot**: the boot log (the `start_boot` timeline, a short form: 3 s) | the feed comes up through static |

**Abort.** Press I again at any time before the seal:
- the front closes, the block retracts and the ladder hauls in **with whoever is on it**;
- if they were still on the ground, they are left behind.

**Risks.** You are blind and immobile, and the cockpit is open.

| threat | effect while open |
|---|---|
| Soldier-class / Warrior-class within about 15 m | They go for the open block. One at the sill is a **cockpit death for both** (the `CockpitDeath` breach scene). |
| Tank-class on the hull | They make for the open cockpit fast. Starting the pickup with clingers on is allowed but is close to suicide. |
| Laser-class | No change from standing on the ground (they only fire above their elevation floor). Standing still on a rise is a laser risk as it always is. |
| torso hits | While open, torso damage also hurts the pilot directly (a light wound on any hit; no armour between you and the world) |
| the teammate | they can be killed on the ladder; the BETA hunt pilots on foot as they always do |

**The wingmen.** The COVER order is the point: rescue is a team action. COVER is an ordinary wing order:
- the AI moves and shoots within its usual limits (ammunition, line of fire, its reaction delay after the radio line finishes);
- there is no teleporting into a ring and no aggro reset, so it cannot be used as a free defensive formation.
- An AI flight leader may refuse if a herd is close: "Negative, too hot, they're on top of us!" That keeps the "no time, no cover" truth alive.
- An AI wingman can also **perform** the rescue on a downed AI or human, and asks for cover the same way.

### Edge cases (added after GPT's critique)

| case | rule |
|---|---|
| the carrier disconnects | the host puts the passenger on foot at the block's sill point, or in the pod if the carrier was airborne (as if ejected), and plays the usual "lost contact" bark |
| the carrier dies | as a normal death. A passenger in the seat dies with them unless the eject fired (see above). |
| the casualty refuses, or does not come in time | after 20 s with nobody at the ladder, "03's not coming!" and an auto-seal prompt. Nothing auto-seals while someone is on the ladder. |
| a heavy torso hit while open | a stagger. The ladder shudders, and a rider below 6 m may be thrown off (injured). A Soldier-class at the sill ends it (both die). |
| the ladder is blocked (slope, rubble, a BETA at the foot) | the sections stop on contact. Within 3 m of the foot it can still be boarded; otherwise "LADDER FOUL" and the casualty must come round. |
| a seal is ordered with the casualty halfway (on the ladder or at the sill) | **the seal waits** until they are past the sill. An **abort** retracts the ladder with them clinging (they reach the sill: they are in) or, if they are still on the ground, leaves them. Nobody is ever cut in half by the hatch. |

### Why FIREFLIES' rookies did not

The procedure takes 15-20 s of being blind with the cockpit open, and it **needs a wing covering you**. In FIREFLIES the
flank collapsed in seconds, the herd was on every machine, and nobody had cover to give. The rookies also had no drill for it: it is a veteran's
trick, never trained. (FIREFLIES' `no_eject` story lock gets a matching `no_rescue`.)

### Where the passenger sits (RECOMMENDED: right-wall fold-down jump seat)

`proposal/sheet_C_jump_seat.png` (plan, overview, eye views, stowed)

**The jump seat:**
- **Where:** on the **right wall** (x 2.85), centred **z 1.25**. That is behind and to the right of the pilot, aft of the right side screen's frame (which ends at z 0.13).
- **The pan:** 0.5 m along the wall by 0.42 m deep, at **y -1.15**, which is only 0.6 m off the floor, so the knees come up high.
- **The back:** a thin pad on the wall. The pan folds down on two struts.
- **Stowed:** the pan folds **flat against the wall** (6 cm proud), with the webbing rolled in a strap pack on its top edge. It sits below the photo slots and is visible only on a long free-look right.

**The webbing:**
- a cargo net from **four wall anchors** (y -0.15 and -0.6, z 0.83 and 1.67) down to **two floor rings** at x 1.95, in front of the seat;
- plus a chest strap across. It is pulled over the passenger like a cargo net.

**The posture:** back to the wall, facing the pilot (-x), knees up, shins down to the floor, hands on the net. They are very cramped, as the Developer asked.

**The clearances (measured):**

| against | clearance |
|---|---|
| the right console, its MFD (x ≤ 1.3, z ≤ 0.3) and every right-hand switch gesture | ≥ **0.6 m** away: no clash with `order`, `lcam`, `blade` or `holster` |
| the keepsake photo slots | **all three stay**. Their lowest edges are y 0.12 ("back") and y 0.17 ("wall"). The passenger's helmet top is about y -0.3, which leaves **about 0.4 m under the photos**, and "high" (y 0.72 and up) is far above. The photo is visible over the passenger's head in free-look (`i2_eye_right_back_occupied`). |
| the pilot's seat and headrest wings (x ≤ 0.34) | about 1.9 m (in the stylised scale) |

**Alternatives (brief):**
- crouched on the floor behind the seat (z 1.0-1.5), strapped to the seat back: no new part, but they would be invisible from the seat and the floor there is under the roof's dark;
- kneeling in the footwell: blocks the chin screen and the pedals, so no;
- a left-wall seat: clashes with Ace's polaroid and the pinup.

**The gameplay cost of carrying someone:**
- **G limits**: no HAF and no hard boosts. A sustained boost or landing over a set G hurts the passenger. Their **injury** is a bar the passenger HUD shows. Today's G load (`Cockpit.g_load`) is the input.
- **Weight**: none. GPT pointed out that extra propellant is bookkeeping without play, so it is cut.
- **Their wounds**: an injured passenger groans, and may pass out over a hard landing.
- **What they can do**: an AI passenger calls out threats ("Tank-class, your four o'clock!") and can work your radio (repeat orders, call CP). A human passenger has a passenger view (2e), can use the radio wheel, and can **ping or mark** targets on your map: something to do, co-op fun.
- **If you eject with a passenger**, they are **not bolted in**: a rear rocket ejection and an airbag landing in webbing is a critical
  injury at best. The recommendation is that J still works, but the HUD warns "PASSENGER NOT SECURED", and the passenger lands
  **critically wounded or dead**. That is a hard choice in keeping with the game. The alternative is that the rescue disables the eject (an open question).
- **Drop-off**: at an evac point, a FARP, or the mission end; or onto another TSF's hand (C0 style).

### Add-on: more cockpit photo slots on the LEFT wall (placements only)

The cyan slots in `i5_eye_left_wall_slots`, all on the left wall's inner face (x -2.77) and clear of Ace's polaroid, the post-it, the pinup and
every left-hand gesture (the left pod is at x -0.9, the helmet visor gesture is at the head):

| id | name | at (x, y, z) | why it fits |
|---|---|---|---|
| `l_high` | ABOVE ACE | (-2.77, 1.15, 0.80) | over the polaroid (whose top edge is 0.73) |
| `l_low` | UNDER THE NOTE | (-2.77, -0.50, 0.95) | under the post-it (whose bottom edge is -0.005), above the pod line |
| `l_top` | OVER THE PINUP | (-2.77, 1.45, 1.65) | above the pinup (whose top edge is 1.03), under the roof |
| `l_rear` | PINUP'S CORNER | (-2.775, 0.30, 2.15) | taped over the pinup's back corner (a 0.1 m overlap, deliberately a little messy) |

These are `KeepsakePhoto.PLACES` entries plus `PLACE_ORDER`. The hangar's TSF terminal (COCKPIT PHOTO) offers the side, then the place.
`build_3d` needs the side's facing (+x on the left). This is a small job.

## 2d. The front opening as seen from the seat (first person)

`proposal/sheet_D_front_opening_fp.png` (f1..f5). The interior layout is unchanged; only the front panel moves.

1. **The screens go dark.** This exists already: `set_screens("dark")`, `FeedSplash` "down" (SYSTEM STANDBY, the lines going out).
2. **The front lifts.** The main front screen, its brow beam and its sill form **one panel hinged at the brow**, the inner face of the hatch.
   It swings **up and forward to about 85-100 deg**, in step with the outside hatch (the same `set_hatch` value drives both).
   The side screens, chin screen, consoles and walls stay put.
3. **The real outside.** Through the opening you see the world from the block's real position, 13 m up at the chest:
   - smoke and light spill in, and the cockpit's cool light gets a warm daylight fill;
   - the audio loses its "in the armour" muffle;
   - **leaning forward to the sill** (the free-look pitch down pushes the head forward about 0.6 m while the front is open) shows the ladder's
     top, the ground and the teammate coming (f4); then their hands and helmet appear at the sill (f5).
4. **The seal** is the reverse: the panel comes down, the slit of light narrows to black, then the boot.

**How to show the world cheaply:**
- Put one quad, the "window", just behind the front panel, filling the opening.
- Its texture is the **main feed's existing SubViewport**. While the front is open, the sensor camera is moved from the head to the
  **block's eye point** (render space, from `entry_point()` plus the eye height), with the feed's processing off (no static, scanlines or false colour)
  and its FOV matched to the opening's angle from the eye.
- That viewport already renders every frame, so there is **zero extra cost**. The camera's yaw and pitch follow the pilot's head the way the screens already do,
  so free-look works.
- The window camera simply **follows the head**, including the lean to the sill. There is no separate look-down camera and no cut
  (GPT: a cut would feel synthetic).
- Do not oversell it as literal sight. The opening stays framed by the dark panel edges, the hatch underside and smoke, so the parallax
  error of a flat window never gets a clean look.
- The figure, the ladder and the BETA are real world objects, so they appear in it for free.
- **No new geometry in the cockpit.** The front panel's existing pieces are re-parented to a hinge node.

The same opening is used at the **embark** (a short glimpse before the seal, if the Developer wants the cut to stay inside), at the
**disembark**, and in the **rescue**. The eject does **not** open the front.

## 2e. Network / co-op

- `PilotMech.board_bits` already carries hatch-open and lift-down. Add:
  - a **rescue** bit;
  - the ladder phase;
  - `passenger_slot` (0 = none).
- New pilot phase **"passenger"** (alongside mech / pod / foot): the passenger's position follows the carrier's.
- NET_PROTOCOL bumps once.
- **Host authority:** the pickup starts on the carrier's request. The host checks the distance, the phases and that the seat is free, and
  confirms it to both clients. The climb-in is complete when the host sees the passenger at the sill.
- **A human passenger's view:** the carrier's `Cockpit` world rendered from the jump-seat eye (about (2.45, -0.45, 1.25), looking -x),
  using the carrier's synced state (the screens mode, the feed from the carrier's sensor stream as already shared for the views, and the hands from
  gesture events).
  - Cheap version first: the passenger sees the interior with the main screen showing the carrier's feed, plus the radio wheel and map pings.
- **An AI passenger** (`Wingman`) goes to a "carried" state: it is not simulated as a body, and its callouts come from the carrier's position.
- **A human carrier with an AI teammate down:** the AI walks to the ladder by itself. **A human teammate down with an AI carrier:** the AI wingman
  can volunteer ("03, hold on, I'm coming!"), and the human walks over.
- Every human plays their own first-person opening locally. Nothing waits on the net beyond the host's confirms.

## 2f. Cockpit gestures (hands per keypress; the interior is locked, so existing switchgear only)

| action | gesture | switch (existing) |
|---|---|---|
| radio "cover me" | the left thumb keys the comm hat and holds PTT for the line | `ptt` / `ptt_hold` |
| screens to standby | right hand, lever, heavy | the right pod's master lever (`order` position, new name `standby`) |
| hatch release | left hand, a two-stage pull (guard up, then pull) | the left pod's units master (`units` position, new name `hatch`) |
| ladder down / up | right hand, button | an existing right-pod button (the `lcam` row) |
| seal | left hand slaps the hatch lever back | as hatch release, reversed |
| eject (B1) | both hands yank the handles (as now) | the existing handles |
| reboot | `BOOT_HANDS` (as now) | as now |

The passenger is drawn as a seated figure, visible in free-look. They flinch on hits and grab the net on hard landings.

## 2g. A rough build plan (each a session-sized step, in order; show after each)

1. **Ladder v2** (Blender `k89_ladder.py`, a hooks swap, the embark timeline, the figure's ride pose). About 1 session.
2. **FP front opening** (a hinge node for the front panel, the window quad plus the feed camera move, the audio unmuffle). About 1 session.
3. **Eject B1**:
   - the door split in `k89_torso.py`;
   - the real block as the pod in Blender, with its motor and airbags;
   - the door fly-off, the rails, the motor, the low arc, the airbags, the jam text;
   - the FP emergency camera.

   About 1.5 sessions.
4. **Rescue C1, solo with AI**: `rescue.gd` state machine, the COVER order, the AI walk and climb, the jump seat and webbing in Blender, the seated
   passenger figure, the carrying penalties, the risks. About 2 sessions.
5. **Co-op**: the passenger phase, the protocol, the host confirms, the passenger view (cheap version). About 1.5 sessions.
6. **C0 pod carry** (canon). About 1 session.
7. **Left photo slots.** About 0.25 session.

Tests use the existing patterns: `--embark=board`, `--auto=selfdestruct`, `--vlook`, `--nohud`, plus a debug scene "RESCUE: 03 ON FOOT BESIDE
YOU" with BETA timed in. Tests never write real saves.

## 2h. Boarding alternatives: "a hatch to climb up into" (2026-10-23, design only)

The Developer finds 2a's big fold-out "a bit goofy when it all folds up" (2a stays as a variant). His idea: **minimal movement**:
something folds or sticks out just enough to expose a hatch you climb up into. Four block-outs on the real Kagerou parts, posed into a
**boarding kneel** (right knee up, left knee down). Sheets are in `deliverables/cockpit_systems/boarding_alts/` (frames alongside). The
script is `tools/blender/design/mock_boarding_alts.py` (`blender -b --python ... -- OUTDIR A B C D`). It uses a small FK rig on the glb's
own pivots. It carves the block's room out of the ribcage hull, which is solid today because MechModel slides the block out of it.

**What the kneel buys:** the sill drops from about 13 m to **about 8.4 m** (8.0 m with B's 20 deg lean). Kneeling is a new pose. It takes
about 2.5 s from standing, and at a mission start the machine can already be parked kneeling. Every option still needs a winch or a climb
of about 7-8 m.

**The geometry finding that shapes everything:** a **top-hinged** hatch that opens only part-way hangs low in front of the opening.
- At 65 deg, its lip is only about 0.7 m above the step. So anything hung from the hatch (a pulley or a ladder hook) can't lift you level with the step.
- Leaning the kneel forward makes this worse: the chest faces the ground, so the hatch hangs closer to vertical.
- The 2d front panel (hinged at the brow, swinging forward) can only go as high as the hatch allows: about 80 deg at a 65 deg hatch, and about 70 deg at 40 deg.

| | A: step + hoist | B: belly shaft | C: leg rungs + flank door | D: hatch ladder |
|---|---|---|---|---|
| sheet | `sheet_A_kneel_step_hoist.png` | `sheet_B_belly_shaft_hoist.png` | `sheet_C_leg_rungs_flank_door.png` | `sheet_D_hatch_ladder.png` |
| what moves | hatch 65 deg (today 105); a 0.45 m step flap on the lower prow's top; 2 grab bars; a 0.3 m rail tip with the pulley | the block backs **0.55 m on its eject rails**; the hatch cracks 15 deg; the lower V prow flips up 65 deg; a drum in the shaft top | rungs fold out of the thigh; stand-off rungs on the ribcage; a flank door slides back 0.9 m; the block backs 1.2 m | hatch 65 deg; a 4 x 2.4 m rung ladder nested on the hatch's inner face drops, hooks the sill, telescopes |
| block | stays home | backs off, then rolls home | backs off | stays home |
| ride / climb | hoist about 7 m (eased, peak about 4 m/s), **stops with the step at the waist**, mantle onto it, duck through a 1.1 m gap | straight up about 7 m between the knees, inside the silhouette; climb in over the sill | climb about 8 m, **about 11 s**; the last 2.5 m is an overhang (the ribcage flares out under the arm) | climb about 8 m, 8-10 s |
| embark (to the seat) | about 7.0 s (today's climb-in is at 6.2) | about 7.3 s | about 16 s | about 13 s |
| first person | 2d works: lean out over the sill and you see the step, the hoist line and the ground 8 m down; the step hides the mate until their hands reach it | you look **down a lit shaft**, not out at the world: the mate rises toward you (a strong horror beat, but 2d's "real outside" view goes) | from the seat, nothing opens ahead; the door is off to the side | as A, but you see only the hook; the ladder is under the lip |
| rescue (same opening) | poor for a casualty: they can't mantle; needs the trolley to swing them in | **best**: a dead lift; a casualty just clips in or is strapped in | **unusable** for a hurt pilot | poor: a casualty can't climb |
| looks | small, believable change; the waist-high stop and the duck read awkward every time | **the cleanest**: almost nothing changes the silhouette; a helicopter-hoist read | industrial, Patlabor-ish; the rungs and the door barely read; the arm has to be posed clear | another telescoping fold-out, the thing we're trying to lose |
| interior lock | OK | OK (the 2d panel swings out over the shaft) | OK only via a passage across the front of the backed-off block; a door in the block's wall would break the lock | OK |

**Why the literal D doesn't work:** a top-hinged hatch's inner face points down-back when open. So rungs on it can't be climbed in place, and they have to drop out as a ladder. Making the inner face a cleated ramp
would need the hatch hinged at its bottom, and the hatch is 1.2 m thick (V prow to inner face). Opened forward, it becomes a porch at brow
height. That is a bigger change, not a smaller one.

**B's own constraints (measured in the mock):**
- The straight hoist line has to pass **in front of the codpiece** (the front hip plate, right under the chest), with about 0.75 m of clearance.
- That only works if the kneel leans about **20 deg forward** and the shaft runs from the lower prow's footprint up to the space in front of the backed-off block.
- The hatch must crack about 15 deg so its lower edge clears the shaft top.

**Recommendation: B, the belly shaft**, with GPT's tweaks:
- **Use split belly doors or a short sliding plate** instead of the big prow flip, so even less moves.
- **Add a recessed fairlead and a steadying second line**, so the rider can't swing into the armour.
- **Make the 20 deg lean a named "boarding kneel"**, so it reads as deliberate.
- **Let the winch take a rescue strop or litter** for an unconscious casualty.

It keeps lore's wire winch, the move is tiny, and it reuses the eject rails for the 0.55 m back-off. That matches the 2b architecture: the block lives in the ribcage, the rear tunnel is for ejection, and the same rails move the block both ways. It's also the only option that's good for rescue.

**The cost:** the 2d first-person moment becomes "looking down a shaft", not "the real outside". If the Developer wants that window, **A is
the fallback**. Keep A's hatch at 65 deg and accept the waist-high step, or add a short davit/trolley so the rider is swung in level (more parts).

**Open questions:**
1. Is **B's 20 deg forward-lean boarding kneel** OK as a standard pose, including in the hangar and at the LZ?
2. Losing 2d's outside view at boarding in B: OK? Or keep it for disembark and rescue only, where the hatch could open fully?
3. Should the belly doors be split doors or the prow flip as mocked?
4. Should the TSF stand back up on its own after the seal (adding about 2.5 s before control), or start the mission kneeling?
5. A fifth idea, not mocked: the kneeling TSF **lowers its open hand** and lifts you to the hatch. It's very canon-flavoured, there's nothing on the hull, and it pairs with C0's pod carry. But it needs the empty machine to move its arm under automation. Worth a look?

**GPT critique (gpt-room, openai/gpt-5.6-sol, 2026-10-23), summarised:**
- **Ranking:** B > A > D > C.
- **B:** the least goofy and the most lore-plausible. It keeps the familiar wire winch, keeps the pilot inside the silhouette, moves the existing eject hardware only 0.55 m, and is far better for casualties.
  - Risks: marginal codpiece clearance, the rider swinging into armour, and moving the block straining its services and locks.
- **A:** credible, but the waist-high stop, the mantle and the duck "feel like geometry forcing choreography". Poor for an injured pilot.
- **D:** a near-10 m telescoping ladder is exactly the over-engineered fold-out we want to drop. It's also slow and vulnerable.
- **C:** the weakest. An exposed 8 m climb, undignified, useless for casualties, and the arm pose and the flank passage fight the design.
- **GPT's tweaks:** adopted above (split or sliding doors, fairlead plus a steadying line, a named boarding kneel, a rescue strop or litter).

## 3. Open questions for the Developer

1. The eject arc: **low and flat** (apex 15-20 m, the recommendation) or keep today's high lob (about 45 m)?
2. A chute at all? The recommendation is a drogue only, no floating.
3. The rescue key: hold **I** next to a pilot on foot (I is the embark key)? Or a radio-wheel order first ("cover me"), then I?
4. C0 (carry the pod in a hand) as well as C1? It is canon and cheap.
5. Should the AI wingmen also **rescue each other and you**, and may an AI lead **refuse** when it is too hot?
6. While carrying: no HAF and passenger injury from G (the recommendation), or a hard cap on boosts?
7. The embark: keep the cut to the inside at the climb-in, or play the first-person seal (the front coming down) every time?
8. The pod mesh: replace today's oversized box with the real block? (Recommended.)
9. The scale mismatch: the interior is about 3.5x wider than the block. Leave it stylised? (Recommended: yes.)

10. The jam: (i) one straining ram that either breaks free or fails for good (GPT's view and the recommendation), or (ii) keep the retry every 1.2 s?
11. Ejecting with a passenger: allowed but likely fatal to them (recommended), or does the rescue disable the eject?
12. Embark, disembark and the rescue all use the boarding rail. Should the field "boot" start (FARP) stay as it is? (Recommended: yes.)

## 4. GPT critique (the gpt-room, openai/gpt-5.6-sol, 2026-10-22), and my response

GPT's critique, summarised. I sent it the doc and the four proposal sheets.

- **Overall:** A and B strengthen the fiction. C could be the game's best co-op story generator, but it is overdesigned. D is worth it only as a presentation trick, not a simulation system.
- **A:** Call it a powered boarding rail, not a ladder (nobody climbs it). Seven visible sections and seven clacks are needless detail, so use 4-5 unless the packing needs 7. 5 m/s risks looking comical: sell the weight with slow acceleration and deceleration, not a longer wait. Keep the embark near today's length, or it becomes dead time.
- **B:** Rear eject, the real block, airbags and bent rails are strong lore fits, and the low arc is better drama. But 60-80 m against the 75 m self-destruct radius causes arbitrary deaths from scatter: guarantee clearance on a full burn, and let a partial burn, a collision or rail damage cause failures. Retry rolls every 1.2 s after the door has blown are gamey, because rails don't straighten. Make one straining ram that succeeds or fails for good. The sheet's "main chute" contradicted the drogue-only text.
- **C:** Make carrying the Control Unit the normal, canon rescue and the cockpit pickup the desperate exception. 16-20 s of mostly non-interactive animation is too long: aim for 10-14 s, set by the casualty's movement. AI COVER must not become a free aggro reset or formation exploit. Require the human's consent to board. An unbolted passenger surviving a rocket ejection is not plausible: either the eject kills or maims them, or the rescue disables the eject. Cut the propellant cost. Keep the callouts and pings.
- **D:** An excellent horror payoff: keep the darkness, the raw audio and the exposure. Don't oversell the window as literal sight, and avoid a special look-down camera cut.
- **Missing:** carrier disconnect or death, the casualty refusing, interruption by torso damage, a blocked ladder, and sealing with the passenger halfway aboard.

**My response.** Almost all of it is adopted above.

| point | response |
|---|---|
| "boarding rail" | **Adopted** in the text. **Kept 7 sections**: 13 m of reach has to stow in a 2.2 m floor, so 4-5 sections would need 3 m+ lengths that don't fit. It will read as one rattle, not seven clacks. |
| ride speed | **Adopted.** Eased take-up and arrival, total timing near today's. |
| clearance | **Adopted.** A full burn always lands 85-95 m back (past 75 m) with no inward scatter. Only a damaged eject lands short. |
| retry vs one ram | **Adopted as the recommendation, (i).** It changes the Developer's rule from 2026-10-15, so it is open question 10. |
| main chute label | **Fixed.** The render is now `e3_low_arc_drogue_only`. |
| C0 primary, C1 exception | **Adopted.** |
| 10-14 s | **Adopted.** The steps are tightened and the casualty's walk sets the length. |
| COVER exploit, consent | **Adopted.** COVER is an ordinary order with the AI's usual limits, and a human must accept. |
| passenger and eject | **Adopted, the harsher half.** J works, the passenger is not secured, and they land critically wounded or dead. That fits "hard, not a power fantasy". Open question 11. |
| propellant | **Cut.** |
| no look-down cut | **Adopted.** The window camera follows the head, lean included. |
| missing cases | **Added** as the edge-case table. |

## The Developer's decisions (2026-10-22)
- **Q3, starting a rescue:** through the **radio wheel**. A RESCUE option appears only when you're within a fairly close radius of a downed TSF or pilot. Picking it sends the "cover me, I'm picking up 0N" call, then the pickup begins.
- **Q4:** build **both**: carrying the ejected pod in your free hand, and the cockpit pickup of a pilot on foot.
- **Q5:** **yes**, AI wingmen rescue each other and the player, and **yes**, an AI leader can refuse when it's too hot.
- **Q6, carrying a passenger:**
  - The HUD shows a **passenger G-force bar and a heartbeat**.
  - **Any sudden high-G manoeuvre adds strain.** Strain builds with G over time: hard boosts, HAF, sharp turns, C dives and hard landings.
  - **Too much strain and the passenger flatlines.**
  - So it's a skill test, not a flat ban on boosting.
- **Q7, the first-person seal at boarding:** pending. The Developer is checking the current boarding first.
- **Q9:** **leave** the cockpit interior's stylised scale.
- **Q11, ejecting with a passenger:** allowed, but **fatal for the passenger**.
- **Q12:** keep the field "boot" start as it is.
- **The extra question:** OK. The hatch release reuses the jump-unit master switch's position and hand motion.

Already settled by ejection v2: Q1 low and flat, Q2 drogue and airbags, Q8 the real-size pod, Q10 the 2026-10-15 jam and retry rule kept.

**Build:** boarding v2 (ladder with step-rail) and the rescue, after the friends' multiplayer release.

## 2026-10-23: the Developer picked boarding B (the belly shaft hoist)
These open questions were settled with the recommendations (the Developer may veto any):
1. The boarding kneel with a 20° forward lean is the standard pose.
2. Boarding looks down the lit shaft. The "real outside through the opened front" view (2d) is kept for disembarking and rescue.
3. Split or sliding belly doors (GPT's tweak), not the big prow flip. There's a recessed cable guide plus a second steadying line, and a rescue strap or stretcher on the winch.
4. After the seal, the machine stands up by itself (about 2.5 s).
5. No hand-lift for now.

The earlier ladder (A), today's platform lift and the other alternatives stay as possible variants.

## 2026-10-23 (later): boarding B BUILT

Sheets in `deliverables/boarding_b/`:
- `sheet_1_embark_wide.png`, `sheet_2_embark_close.png`: the embark, third person.
- `sheet_3_first_person.png`: the end of the climb.
- `sheet_4_belly_closed_before_after.png`: the closed belly, before and after.
- `sheet_5_disembark.png`: getting out.
- `sheet_6_ingame_embark.png`, `sheet_7_ingame_disembark.png`: the same in the real game.

The model-only frames come from `res://tools/capture_boarding_b.tscn -- --out=DIR --set=belly|seq` (windowed, quits by itself).

**What it is:**
- **The boarding kneel** (`MechModel.set_kneel` / `_kneel_pose`): the right knee up, the left knee down, the chest leaned 20 deg
  forward. It is laid over the locked gait after the pose, the way a fall is: the gait code is untouched.
  - The right foot stays planted. The hips go back about 2.3 m and down to about 5 m.
  - The left foot steps back onto its toes, then the knee comes down onto the instep. Both legs are two-bone IK, so it eases
    out of whatever the legs were doing.
  - Played backwards, it is the stand-up.
  - The codpiece is held low while knelt, so the hoist line passes in front of it.
- **The belly** (Blender, `tools/blender/k89_torso.py`, `BELLY`):
  - The lower V prow is cut out of its one hull into two door leaves, `bdoorl` / `bdoorr`. They split down the keel and are
    hinged on their outer front edges.
  - The leaves swing 95 deg out and forward, like a pair of cupboard doors.
  - The fixed rest of the prow is cut by the shaft. The block's room and the winch bay are carved out of the ribcage.
  - The winch drum (two grooves), its brackets and motor, the two fairleads (the cable's recessed guide) and the work lamp sit
    over the block's front.
  - Shut, the belly renders as before (sheet 4). The in-game diff is the re-baked AO atlas's texel noise over the whole torso,
    with nothing at the seams.
  - `BELLY=0` builds the old one-piece prow.
- **The hoist:**
  - `bcable` is 1 m of cable plus the steadying line 0.3 m beside it, scaled to the length paid out.
  - `bstirrup` is the clip, the T-grip, a strap and the tread.
  - Both hang plumb from the fairlead.
  - They replace the old GDScript `BoardingLift` boxes, which stay behind `--board=lift` with the 105 deg hatch awning.
- **On the block's eject rails:** the block backs 0.55 m along its own +z (`BLOCK_BACK`), and the hatch cracks 18 deg.

**Timings** (`scripts/boarding_b.gd`; Embark plays them; `--board=lift` gives the old lift):

| | s |
|---|---|
| embark from a machine parked on its knee (the mission start; G by your knelt TSF) | hatch 0.9, block 0.9-1.8, doors 1.3-2.3, cable down 2.2-3.4, walk 0.4-3.5, clip 3.5-4.1, ride 4.1-6.3 (~7.5 m), climb 6.3-7.1, **first person down the shaft 7.1-8.0**, cut 8.0, doors shut / cable in 7.3-8.4, block home + hatch 8.2-8.9, seal 8.9, boot 9.3, **stands up 9.2-11.7**, feed 12.0, control **12.3** |
| embark from standing | the kneel first (2.5 s), then the above: 14.8 |
| disembark (G) | kneel 0-2.5, dark 2.5, out 2.9, block / hatch / doors 2.9-3.9, onto the stirrup 3.9-4.6, ride down 4.6-6.8, off 6.8-7.3, walk clear to 8.4 (on foot) |
| stow (after you're out) | the cable in 0.4-1.6, the doors 1.4-2.2, the block home and the hatch 2.0-2.7. The machine stays down on its knee. |

**Where it plays:**
- The mission start on the pad starts parked kneeling.
- In the hangar start (tutorial_02, `embark_at`), you join mid-ride. The rookies board by the hoist too, and stand up before the
  column moves out.
- After G-out, the machine waits on its knee. G-in from where you stand plays the walk.
- `"embark": "boot"` (the story and FIREFLIES field starts) is unchanged.

**First person:**
- After the climb, a short beat (0.9 s) from the seat, leaning over the sill: down the lit shaft, with the doors closing at its
  foot (`BoardingB.fp_view`).
- Then the usual dark screens, the seal, the boot and the switches.
- The cockpit interior is untouched.
- The "real outside" front-opening view (2d) is still reserved for disembark and rescue. It is not built yet.

**Co-op:**
- `PilotMech.board_code` is the timeline's number and its time, as the state's two new fields.
- **NET_PROTOCOL 72.**
- RemotePilot plays the same timeline on its copy of the model, running its own clock between packets. That covers the kneel,
  the doors, the cable and the pilot walking in, riding up, or riding down and walking off.
- `--boardlog` prints `REMOTE BOARD` lines.

**QA** (`tools/qa_sweep.py`):
- `boarding_b` (`--boarding-b-test`): every stage, G out and back in.
- `foot_steps` (now expects `FOOTTEST done`) and `foot_steps_lift` (the old lift).
- `embark_story_01` and `embark_hangar`.
- `mp_boarding_b`: both copies see the other's rider on the cable.

## 2026-11-11: the F-4's hatch and eject door (the Developer's paint-overs)

The F-4 (EXcaliburK117's model, `--tsf=f4`) boards and ejects through the same shared code as the Kagerou; only data and its
Blender split are its own.

- **The split** (`tools/blender/f4_game_export.py` ACCESS; `F4_ACCESS=0` builds the old one-piece hull):
  - the chest nose is part `hatch`; the slotted bolt head in its round hole is part `hbolt`, with a 0.5 m shank behind it;
  - its rails are part `hrail` (`MechModel.hatch_rail`): two bars under the nose's top corners, in slots in the hull under its footprint,
    with a lug at each tip up to the hinge. They slide out with the nose, and it hinges on their tips;
  - the hexagonal plate on the back and the skin round it (|x| < 0.86, y 1.8 .. 3.85, from z 2.75 back) are part `door`. The plate
    alone is 1.25 m wide and the block 1.6 m, so the hole is the block's size and the two cyan lamps go with the door;
  - behind the nose, the hull is cut for the block's room and its way out. The opening is inside the nose's footprint, so it
    can't be seen while the nose is shut. Behind the door is the eject tunnel (walls the bay's black, the openings' frame grey).
- **Boarding** (`MechModel.set_hatch`, beats `HATCH_BEATS` of its 0..1, on a rig with `hatch_slide`):
  1. the bolt backs out 0.22 m (0 .. 0.14);
  2. the nose slides 0.5 m forward (0.12 .. 0.32);
  3. it hinges up 105 deg on its top back edge (0.3 .. 0.64);
  4. the block lowers 0.42 m in its room, then runs 2.1 m out through the chest's face (0.5 .. 0.88).
  The rest is the old lift (`lift_show` 0.85: it appears once the block is out). All of it is data on `RIG_F4`: `hatch`,
  `hatch_slide`, `hatch_bolt`, `hatch_deg`, `cockpit`, `block_out`, `block_drop`, `lift_show`, `door`.
- **Eject**: unchanged code. The block sits shut at torso (0, 2.95, 0.3), on the plate's line, so EjectPod's ram (4.3 m back, 0.3 m down)
  takes it out through the hole. `blow_back_panel` throws the door from `back_door`'s own place.
- **Tests**: `f4_access` (`--hatch=<0..1>[,<lift>]`, `--debug-keys=G@1`) and `f4_eject_chase` (`--ejcam=close_back|close_side`). Sheets:
  `art-inbox/kagerou/sketchy/rig/f4_board_*.png`, `f4_eject_*.png`, `f4_access_shut_before_after.png`.
