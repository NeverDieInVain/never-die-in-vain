# New central lobby: floorplan options (Phase 1, 2026-10-16)

**Status:** after C, C2 and C3, the Developer's direction is: "Go back to the original very first chibi lobby, that was about right; just need to redesign around that. Main area can be quite big, we need space." That became **Option H**, then H2 and H3. The current plan is **H3b**: H3 with its unrequested changes reverted, now under a layout lock (the next sections after the file list). H3, H2, H, C3, C2 and round 1 (A-D) follow for reference.

The Developer's brief (2026-10-16): a full redesign. Keep the style, but make new assets so everything
matches. The chibi avatars stay; they may get more sitting and orientation animations. The central
table goes. The new lobby is centralised and feels good to walk around. Hangar, briefing room and the
other areas stay as separate instanced rooms. Floorplans come first, then the build.

Two later rules from the Developer shape every plan here:

- **"The top-down layout makes it hard to use / interact with things on the bottom side of the screen."** This is handled in **Bottom-side readability** below.
- **"Make sure walkability and collision is correct so I can move around easily."** This is handled in **Walkability and collision** below.

**Phase 1 only:** nothing in the game, its scenes or its art has changed. Read this with
`docs/lounge_floorplan.md`, which maps the original hub and lists what depends on the lobby.

| File | What it is |
|---|---|
| `overview.png` | All four options side by side, at one scale |
| `option_A.png` .. `option_D.png` | One sheet per option, showing:<br>• the lobby plan: walls and south rims, doors and thresholds with their triggers, furniture art and its collision, the walk outline, pinch dots (none left), E points with their 80 px interaction radius, numbered seats with facings, arrival points, measured routes, one camera screen;<br>• the legend, the measurements and the checks;<br>• the readability, walkability and pros/cons notes;<br>• the separate rooms;<br>• the sealed doors kept for later. |
| `mood_A.png` .. `mood_D.png` | MOOD ONLY: GPT image-model impressions, made with `hub.png` as the style reference. They were drawn from the **first** layout draft, before the bottom-side rule, so some props still sit on the south wall. They show the feel only, not the plan, and are not art to build from. |
| `option_H3c.png` | **The current plan: H3b minus the two floor arrows at the HALL OF HEROES and HANGAR exits.** Its CHANGED THIS ROUND box shows only those two removals. |
| `option_H3b.png` | H3 with the unrequested changes reverted. It carries a **CHANGED THIS ROUND** box (H3 -> H3b, from `diff()`). From now on, every revision is built from the previous one plus only the named edits. |
| `option_H3.png` | Round 6 (audited; its unrequested changes were reverted in H3b). Its sheet now also carries its H2 -> H3 change box. The TV corner faces its TV; the jukebox is in the rec corner; HANGAR and MAIN ENTRANCE are swapped; the south exits get sliding doors and hanging signs. It shows a `hub.png` inset. See the H3 section directly below. |
| `mood_H3.png` | MOOD ONLY: H3, made by GPT with `hub.png`, the plan and the old `peepmaster.png` as references. Not art to build from.<br>It matches the plan on:<br>• **the TV sofa faces the TV**: its backrest is on the side away from the screen, and the screen faces the room (checked close up);<br>• the jukebox in the rec corner below the PEEPMASTER;<br>• the old-style PEEPMASTER right of the C.O. door;<br>• the watch beside the board;<br>• a top-down pool table;<br>• the MAIN ENTRANCE with the hub's stairs at the bottom centre, the hazard-striped HANGAR door bottom-right, and the HALL OF HEROES bottom-left, each with a **hanging sign** and its name on the floor.<br>Where it differs from the plan: it gives the card table a fourth (south) chair. |
| `option_H2.png` | Round 5 (revised into H3): H revised. The PEEPMASTER in its old style, a new top-down pool table with its cue room, and the MISSION WATCH beside the board. It shows a `hub.png` inset. See the H2 section directly below. |
| `mood_H2.png` | MOOD ONLY: H2, made by GPT with `hub.png` as the primary reference and the old `peepmaster.png` sprite as a reference. Not art to build from.<br>It shows the H2 changes:<br>• the PEEPMASTER in its old style (the green frog machine, front-facing, right of the C.O. door);<br>• the MISSION WATCH beside the board;<br>• a top-down pool table in open space;<br>• the computer desk, wardrobe, side-on TV and jukebox.<br>Where it differs from the plan:<br>• it draws the south wall with a face rather than as a low rim;<br>• it gives the card table a fourth (south) chair. |
| `option_H.png` | Round 4: the original hub, bigger (revised into H2). |
| `mood_H.png` | MOOD ONLY: "the same lobby, bigger", made by GPT with `hub.png` as the primary reference. Not art to build from.<br>It matches the plan on:<br>• the hub's stepped outline, wall kit and lit signs;<br>• the stairs, and the QUARTERS and C.O. OFFICE doors in the arms' north walls;<br>• the TV side-on on the west wall, the jukebox and wardrobe;<br>• the open middle with its painted zone;<br>• the floor-painted HALL OF HEROES and MAIN ENTRANCE thresholds.<br>It omits the computer desk. |
| `option_C3.png` | Round 3 (rejected: "even worse"). |
| `mood_C3.png` | MOOD ONLY: a GPT impression of C3. Not art to build from.<br>What it gets right:<br>• the square lobby, the corridors and the clear HANGAR -> BRIEFING lane;<br>• side-wall doors (quarters, hall) only as edge-on openings, with only north doors showing faces.<br>Where it differs from the plan:<br>• it omits the east-wall main entrance;<br>• the TV faces south instead of standing side-on;<br>• the card table has a south chair. |
| `option_C2.png` | Round 2 (superseded by C3). |
| `mood_C2.png` | MOOD ONLY: a GPT impression of C2, with `hub.png` as the style reference. Not art to build from.<br>Differences from the plan:<br>• it draws the east and west doors as small front-facing alcoves (the plan has side doors with blade signs);<br>• it simplifies the seating;<br>• the floor, the low south rim, the floor arrows and the lit signs are as intended. |
| `tools/lobby_redesign.py` | Regenerates every PNG above except the mood images, and prints the metrics and checks. It needs Pillow, numpy and scipy, and reuses `tools/lounge_floorplan.py`'s renderer. |

## The layout lock (from H3 on, 2026-10-16)

The Developer's complaint: "each iteration changes things slightly I didn't say to change, making it impossible to keep consistent." From now on:

1. **The layout is data, and each revision is an exact copy plus the named edits.**
   - In `tools/lobby_redesign.py`, a revision's builder **calls the previous revision's builder** (e.g. `option_h3b()` starts with `p = option_h3()`). It then applies only the Developer's named edits as explicit statements.
   - Reverts copy items straight from the earlier plan (`revert_items`).
   - Nothing is re-typed by hand, so nothing can drift.
   - If a requested change would force another item to move (a collision or clearance), the report says so and asks, instead of moving it quietly.
2. **An automatic change list:**
   - `snapshot(plan)` records every item with its geometry, under a stable key: doors (side, centre, width, wall line), props (rects), seats (position, facing), signs, zones, floor marks, walls (floor rects, outline vertices), standing spots, arrival points, plants, lamps, decor, keep-clear zones and flags.
   - `diff(a, b)` lists every item added, removed or changed.
   - Each revised sheet carries a **CHANGED THIS ROUND** box, and the script prints the diff.
   - Anything in it that the Developer didn't ask for is a bug, reverted before reporting.
3. **Mood images:** stop regenerating them every round. GPT redraws the whole room each time, so the outline, the furniture style and the extras drift even when the prompt doesn't change.
   - **Recommendation:** no mood image per round. Make **one**, from the final locked layout, once the Developer signs it off. Phase 2 can then use it as the style target, alongside `hub.png`.
   - The existing mood images stay in the folder as history, each marked MOOD ONLY. H3b has none.

## Phase 2 room plans: the quarters, the showers, the hangar (2026-10-16, with the "Go")

The Developer said "Go" on H3c, with two changes: redo the bedroom area behind the QUARTERS door ("use your imagination, make it a more interesting layout; don't forget a shower/toilet room in the bedroom zone"), and open up the HANGAR "so you can get to the terminal easier". The lobby itself is H3c exactly. The three room plans are drawn by the same generator with the same rules (`python tools/lobby_redesign.py --rooms`, builders `room_quarters()`, `room_showers()`, `room_hangar()`):

| Sheet | What it is |
|---|---|
| `room_quarters.png` | **The barracks atrium.** The hub's stepped shape at quarters scale (1.15 M px²). All eight bedroom doors are in north walls, so faces, lamps and nameplates read: 01-02 in the west arm, 03-06 in the upper block, 07-08 in the east arm. A window strip between 04 and 05 with the common nook in front of it (two 2-seat benches side-on across a low table). Lockers and the WARDROBE on the upper block's west wall, a notice board on its east wall, a 2-seat bench side-on in each arm (the old corridor's 4 seats). The SHOWERS door is edge-on in the west arm's end wall; the lobby door is a sliding door in the south rim. 8 seats, 9 standing spots; lobby door to any bedroom 6.5 s, to the wardrobe 4.7 s. All checks clean. |
| `room_showers.png` | **The showers**, their own room: 4 shower cubicles, 3 locking toilet stalls and a counter of 3 basins under a long mirror, all on the north wall facing the camera; a 3-seat changing bench facing south; a towel rack. The door back to the quarters is edge-on in the east wall. The old bath block's seat values return: showering 1000+, stalls 1100+. All checks clean. |
| `room_hangar.png` | **The hangar, opened up**: one open bay floor (1300 x 720). Your TSF is on its pad between two gantries, with the hangar door open behind it. The TSF TERMINAL is a free-standing console, front to the camera, 215 px (1.4 s) from the lobby door. The lane from the door straight up to the TSF (272 px, 1.8 s) stays clear. Crates, a workbench and tool racks are flush against the side walls. All checks clean. |

## H3c-fix: the plan the build uses (2026-10-16)

The phase 2 build's export found two items in H3c that a pilot can't use as drawn. Both were leftovers of our own revisions, not design choices, so the coordinator asked for a minimal fix. `option_h3c_fix()` is H3c plus exactly these two edits; `python tools/lobby_redesign.py --fix` writes `option_H3c-fix.png` and prints the diff:

```
~ plant#6 | at (1690, 1130) -> (1840, 1130)
~ stand:jukebox#0 | at (2250, 960) -> (2270, 880)
```

- **The jukebox's standing spot** sat on the BETA-BASH table. H3b put the table back at its H2 spot but kept H3's spot. It now stands just in front of the jukebox.
- **The plant at (1690, 1130)** was in the HANGAR blast door's approach. The H3 door swap had put the door on it; it had stood beside the old main entrance. It now stands against the south rim beside the door.

All checks are still clean. The export (`tools/lobby_export.py`) now reports any such item as a **plan issue** (a standing spot on furniture, a plant in a doorway's approach), and the walk test lists them apart. H3c-fix has none.

## Phase 2: the build (2026-10-16)

- **One source of truth.** `tools/lobby_export.py` turns the plans into `assets/lounge/h3c/<room>.json`: the lobby (H3c-fix), the quarters, the showers and the hangar, plus the briefing room, office, Hall of Heroes and bedroom on their kept layouts.
  - The game reads them (`scripts/lobby_layout.gd`) for walk areas, collision (the art inset 6 px), seats, standing spots, doors and interactables.
  - The art is composed from the same files (`tools/lobby_art.py`): one picture per room, plus one atlas of the tall props, drawn y-sorted over the pilots.
  - Each room also gets an art-vs-collision check, `<room>_artcheck.json`.
- **Sprites.** 51 props, each generated once with `hub.png` as the reference (`tools/lobby_art_src/sprites.py`); accepted sprites are never regenerated. The PEEPMASTER, the MISSION WATCH cabinet and the TSF terminal reuse their old sprites. Contact sheet: `docs/media/lobby_build/sprites_sheet.png`.
- **The debug overlay:** `--lobby-debug`, or F9 in a dev build. It draws the collision, the walk area, doorways, triggers, E radii, seats and standing spots over the art. The composer's twin is `python tools/lobby_art.py --debug`, which writes `docs/media/lobby_build/<room>_collision_over_art.png`.
- **Tests:**
  - `--lounge-test-lobby` (the walk test): every door, seat, standing spot and interactable in every room, then random walkers, the doors, the TV view, the CRT terminal and the showers.
  - `tools/lobby_mp_test.sh`: two pilots online.

## H3c: H3b minus two floor arrows (the current plan)

The Developer said "use your best judgement" on the floor arrows that overlapped the hanging signs. The call: **drop the floor arrows at the HALL OF HEROES and HANGAR exits.** Each of those exits already has a hanging sign plus its name painted on the floor, so the arrows were redundant clutter there. Every other arrow stays.

`diff(option_h3b(), option_h3c())`, the whole change list:

```
- mark:HALL OF HEROES#0 | removed (was at (590, 1010), dir S)
- mark:HANGAR#0 | removed (was at (1660, 1060), dir S)
```

Nothing else moved. Seats (12), standing spots (29), walking times and all checks are identical to H3b.

## H3b: H3, unrequested changes reverted

### The H2 -> H3 audit (`diff(option_h2(), option_h3())`, 45 item changes)

| Changed in H3 | Requested? | H3b |
|---|---|---|
| TV corner: TV moved and widened (100,790 60x120 -> 100,880 60x160), its table moved, sofa 1 lengthened to 4 seats and moved, sofa 2 removed, TV seats 0-5 -> 0-3 at the new sofa, the TV LOUNGE zone moved and resized, TV sight lines and check added | **Yes** (TV in the bottom-left corner, every seat facing the TV) | kept |
| Jukebox moved (west wall -> east arm's east wall) and its standing spot | **Yes** (move the jukebox) | kept |
| Doors: HANGAR c 1225 -> 1660, MAIN ENTRANCE c 1660 -> 1225, MAIN ENTRANCE width 170 -> 140, their "leads to" text; their floor-name plates moved and resized with them | **Yes** (swap, smaller entrance) | kept |
| Arrival points moved to the hangar; the third route is now BRIEFING -> HANGAR | **Yes** (pilots return and head out through the hangar) | kept |
| South exits' sliding panels (flag) | **Yes** (animated south doors) | kept |
| 3 hanging signs added | **Yes** (south-door signs) | kept |
| **BETA-BASH table, 3 chairs, 3 seats, its zone, 2 onlooker spots** moved 30 px | **No.** I moved them to clear the jukebox's first spot. Re-tested: **not forced**, as the jukebox's final spot fits beside the H2 table (no pinch). | **reverted to H2** |
| **Floor arrows** HALL OF HEROES (590,1010) and the one at (1660,1060) **removed** | **No.** Removed to avoid overlapping the new hanging signs. | **restored at H2's positions.** The arrow at 1660 points at the door there, which the requested swap made the HANGAR, so its text now reads HANGAR. **Question:** the restored arrows overlap the hanging signs on the plan. Keep both, or drop the arrows for those exits? |
| **TV lounge zone label text** "TV LOUNGE (the hub's sofa corner)" -> "TV LOUNGE" | **No** | **reverted** (the zone's new rectangle, from the requested move, stays) |

`diff(option_h3(), option_h3b())` lists exactly these reverts and nothing else: card table group, the two arrows, the zone label (the sheet's CHANGED THIS ROUND box).

`diff(option_h2(), option_h3b())` now lists only the requested changes and their direct consequences.

### H3b numbers
The same as H3, except the card table is back at H2's spot:
- 12 seats + 29 standing spots, all checks clean, all 4 TV seats facing the TV.
- Hangar -> Briefing 7.6 s; Hangar -> C.O. Office 4.9 s; Hangar -> Quarters 10.0 s; Hangar -> Hall of Heroes 7.3 s.
- Kurenai 8.0 s; the wing, ready bench -> briefing, 2.0 s.

## H3: the hub, bigger, round 6 (audited; see H3b, 2026-10-16)

H3 is H2 with the Developer's notes applied. The shape, the north side, the pool table and cue room, the PEEPMASTER (old sprite), the watch beside the board and all the rules are unchanged.

### 1. The TV lounge: the bottom-left corner, every seat facing the TV
The Developer's note: "TV now has a couch facing away from it." In H2 the second sofa stood behind the first, looking at its back.

H3 puts the lounge in the **west arm's bottom-left corner**:
- a **wide TV** (160 px screen) on a side-on stand against the **west wall**, its screen facing east into the room;
- a low table;
- **one 4-seat sofa** east of it **facing west**: side-on, so faces show. It is the only allowed layout under the top-down rules (a TV north of the group would make the sitters show their backs).

**All 4 seats sit level with the screen.** The plan draws each seat's sight line (green dots) to the screen. A new check confirms that every TV seat's facing points at the screen's span and that no furniture blocks the line: 4 of 4 pass. There is no second row.

**Clearances:**
- the sofa ends 90 px above the south rim;
- it is clear of the HALL OF HEROES exit (the sofa ends at x 485, the hall's trigger starts at 495);
- the wardrobe and the QUARTERS door are 180 px north of the TV.

TV seats: 4 (H2 had 6).

### 2. The jukebox: the rec corner
The jukebox moves from beside the TV to the **east arm's east wall**, side-on, between the PEEPMASTER and the card table and next to the pool table. That makes it the music for the rec corner (pool, cards, vending), where people stand around, rather than competing with the TV. It is against a wall with its front readable and out of the walkways. The card table shifted slightly to keep its 84 px gaps.

### 3. HANGAR and MAIN ENTRANCE swapped
- **MAIN ENTRANCE: bottom centre.** It keeps the hub's **stairs**: a stair down to the bus stop reads as a grand way in, and the main entrance is the room's centre line. It is **narrower** than before (140 px, the hangar is 220).
- **HANGAR: bottom right**, as a **wide heavy blast door** (220 px, hazard stripes), straight down from the pool and cards side.
- **Routes:**
  - pilots back from a sortie **arrive through the HANGAR** (the 8 arrival points sit inside it);
  - after the briefing, **the wing heads out through the HANGAR** (Briefing to Hangar is the third measured route on the sheet).

### 4. Animated doors on the south exits
HALL OF HEROES, MAIN ENTRANCE and HANGAR get doors that open and close, like the north doors.

**What the camera sees:** a south-wall door is a door *in the low rim*, seen from above. It is drawn as **two thick slabs in the rim's top edge** that slide apart sideways into the wall (each slab parks in the rim beside the opening) and close behind you. On the plan they are drawn open: two slabs either side, with the closed position dashed. The HANGAR is a wider, heavier pair with hazard stripes (optionally a vertical-lift blast door: in top-down, a slab that shortens into the wall top).

**Behaviour** (`LoungeDoor`'s logic, a new RIM kind):
- **Opens** when any pilot (you, NPCs, other players) is within **about 80 px** of the exit's trigger rect.
- **Timing:**
  - normal doors open in **0.35 s** and close **0.6 s** after the last pilot leaves the 80 px zone, closing in 0.45 s;
  - the HANGAR opens in **0.8 s** with an ease-in (heavy) and closes **1.0 s** after, in 1.0 s.
- **Sound:**
  - normal doors: the north doors' pneumatic hiss;
  - the HANGAR: a heavier motor whine plus a clunk at the end of travel;
  - both quiet in the lounge mix and positional.
- **The status lamp** on the rim beside each door is green when open and dim when shut.

**Asset frames per door** (top-down, in `hub.png`'s pixel scale):
- the rim segment with the opening;
- a left slab and a right slab, each in **4 frames** (closed, 1/3, 2/3, open), or a single slab sprite moved by code;
- a lamp on / off pair;
- for the HANGAR: a wide slab pair with hazard stripes, 6 frames.

The sliding is a sprite-position tween, so it costs nothing extra.

### 5. Signs for the south exits (and how they work in this camera)
In this top-down camera, everything that faces south shows its front to the viewer. A sign on the inside face of a south wall would face north, away from the camera, so it can't be read. Three ways round that:

| Option | What it is | Verdict |
|---|---|---|
| **(a) Hanging sign** | A lit plate hung from the ceiling on two rods, just inside each south exit and above it in screen space, facing the camera (south). Seen from inside the room you see its front, like an airport gate sign. It is drawn over everything below it, with no collision. | **Recommended** |
| **(b) Floor-painted name** | The exit's name painted on the floor inside the threshold (as in H and H2). | **Recommended**, together with (a) |
| (c) Sign post | A free-standing sign on a post beside the door, facing the camera. | Not used: it adds collision and clutter by the doors |

**Recommendation: (a) + (b), drawn on the plan.**
- The hanging plate is 24 px tall, sits about 116 px above the rim, and uses the room's colour: HANGAR hazard yellow, MAIN ENTRANCE white, HALL OF HEROES warm white, with the same plate style and font as the north wall plates.
- The floor name sits just inside the opening.

### Numbers (H3)
- **12 seats:** ready 4, computer 1, TV 4, BETA-BASH 3. All face south or side-on, and **all 4 TV seats face the TV**.
- **29 standing spots.**
- **Floor:** 2.09 M px² (about 4.1 screens).

**Walking times (walk):**

| From | To | Distance | Walk |
|---|---|---|---|
| **HANGAR** (pilots back from a sortie) | BRIEFING | 1194 px | 8.0 s |
| | C.O. OFFICE | 750 px | 5.0 s |
| | MAIN ENTRANCE | 432 px | 2.9 s |
| | HALL OF HEROES | 1072 px | 7.1 s |
| | QUARTERS | 1526 px | 10.2 s |
| **BRIEFING** (the wing heading out) | HANGAR | 1194 px | 8.0 s |
| **MAIN ENTRANCE** (new pilots) | BRIEFING | 1016 px | 6.8 s |
| | HALL OF HEROES | 640 px | 4.3 s |
| | QUARTERS | 1094 px | 7.3 s |
| | C.O. OFFICE | 1182 px | 7.9 s |

Other routes:
- **Kurenai**, office to briefing: 1206 px, 8.0 s.
- **The wing**, ready bench to briefing: 307 px, 2.0 s.
- **Any seat to briefing:** mean 956 px, worst 1434 px.

**Checks:** all clean.
- interactables against a south wall: none;
- pinch points under 84 px: none;
- targets not reachable 84 px wide: none;
- unreachable pockets: none;
- seat approach spots on the routes: 0;
- the pool cue room: clear;
- **TV seats not facing the screen: none.**

### H3 asset additions (on top of H2's list)
- A **wide TV** on a side-on stand (160 px screen).
- A **4-seat sofa**, side-on facing west.
- **Rim sliding doors:**
  - a normal pair (4 frames) ×2;
  - the HANGAR's wide hazard-striped blast pair (6 frames);
  - rim lamps.
- **Hanging signs:** a plate with two rods, in the plate style. The text comes from the bitmap sign font, as for the wall plates.
- The **MAIN ENTRANCE stairs:** the hub's stairs, narrowed to 140 px.

### Open questions (H3)
1. **The TV corner seats 4.** If more is wanted, should there be a second, shorter sofa side-on at the screen's other end (still facing the TV), or an armchair?
2. **The hangar door:** wide sliding pair or vertical-lift blast door?
3. Should the hanging signs also go over the north doors, or do the wall plates stay there?

## H2: the hub, bigger, revised (round 5, revised into H3, 2026-10-16)

H2 is Option H (next section) with the Developer's three notes applied. Everything else in H stands: the shape, doors, zones, signs and rules.

### 1. PEEPMASTER, "in the old style"
- **The art:** the original lounge sprite, `assets/lounge/peepmaster.png` (150 x 220). It is the green PEEPMASTER machine with the frog face peeping over the top, the lit yellow name sign, the drinks and snacks behind glass, and the keypad on the right. It is a **front-facing** sprite, placed by `lounge.gd`'s `_prop(... 150.0 ...)` at 150 px tall in the world.
- **Placement:** front-facing art belongs on a **north wall**. H2 stands it against the **east arm's north wall, right of the C.O. OFFICE door**. Its front faces the camera, as it was drawn to. It is the first thing on the right as you come up from the hangar. Pilots pass it on the way to the C.O. and to the cards, and it sits beside the BETA-BASH table, where people wait between hands.
- H's side-on vending machine (and the mood image's odd new machine) are gone.
- **Asset note:** the build **reuses `peepmaster.png` as-is**, at its original 150 px height. If the bigger room needs a higher-resolution copy, it is **redrawn exactly in that old style**: same silhouette, frog, sign, colours and pixel scale. It is not reinterpreted.

### 2. A new pool table
- **The asset:** a **new** pool table, strictly top-down in `hub.png`'s style: green felt, wooden rails with sights, six pockets, and no visible side panels or legs. It replaces the old `pool_table.png`, which shows its sides (3/4).
- **Size:** 240 x 130 px in the world (a 2:1 table at chibi scale; a pilot is 28 px).
- **Placement:** the right-hand side of the upper block, between the open middle and the east arm (table x 1640-1880, y 655-785).
- **Cue room** (dashed green on the plan) is 540 x 610 px and must stay free of furniture:
  - a **full table length (240 px)** off each long side (north and south);
  - **150 px** off each end, which also leaves room to walk round.

  The script checks that nothing with collision sits inside it and that it lies entirely on the floor: both pass. The nearest pieces outside it are the ready bench (north-west), the PEEPMASTER and the C.O. door (east) and the card table (south-east).
- **Player spots:** 6 standing spots (2 per long side, 1 per end, teal diamonds). `PoolGame` (8-ball, 1v1 / 2v2, bots) drives it. The lounge's existing `pool_spots` hook gets these 6 points, so the table is used from any side, as LoungeFixtures did for the v2 table.
- Walkers may cross the cue room when nobody is playing. Kurenai's office-to-briefing walk does: 8.0 s, passing north of the table. While a game is on, LoungeWalk should route round the cue room; that is a Phase 2 nav weight, not a wall.

### 3. MISSION WATCH beside the board
The watch is a wall unit **directly to the right of the board's wall map** on the north wall (x 930-1000), not in the corner. The board and the watch share one painted standing-room box in front, with no seats.

### Also changed
- The **main entrance** threshold moved to bottom-right of centre (x 1660), so its floor name doesn't collide with the hangar stairs'.
- The **open-floor zone** is trimmed so it doesn't overlap the cue room.

### Numbers (H2)
- **14 seats:** ready 4, computer 1, TV 6, BETA-BASH 3. All face south or sit side-on.
- **29 standing spots**, 6 of them at the pool table. Capacity 43.
- **Floor:** 2.09 M px² (about 4.1 screens).

**Walking times (walk):**

| From | To | Distance | Walk |
|---|---|---|---|
| **HANGAR** | BRIEFING | 1016 px | 6.8 s |
| | QUARTERS | 1094 px | 7.3 s |
| | C.O. OFFICE | 1182 px | 7.9 s |
| | HALL OF HEROES | 640 px | 4.3 s |
| | MAIN ENTRANCE | 432 px | 2.9 s |
| **MAIN ENTRANCE** | BRIEFING | 1194 px | 8.0 s |
| | C.O. OFFICE | 750 px | 5.0 s |
| | HALL OF HEROES | 1072 px | 7.1 s |
| | QUARTERS | 1526 px | 10.2 s |

Other routes:
- **Kurenai**, office to briefing: 1206 px, 8.0 s.
- **The wing**, ready bench to briefing: 307 px, 2.0 s.
- **Any seat to briefing:** mean 939 px, worst 1456 px.

**Checks:** all clean.
- interactables against a south wall: none;
- pinch points under 84 px: none;
- targets not reachable 84 px wide: none;
- unreachable pockets: none;
- seat approach spots on the routes: 0;
- **the pool cue room: nothing inside it, entirely on the floor.**

### H2 asset additions (on top of H's list)
- **The PEEPMASTER:** `assets/lounge/peepmaster.png` reused as-is, or redrawn identically at a higher resolution if needed. Front-facing, on a north wall.
- **A new top-down pool table** (felt, rails, pockets, no sides), plus a cue rack on a wall nearby (optional).
- The existing pool panel art (`assets/pool`, the full-screen 8-ball view from `tools/pool_bake.py`) is already top-down and stays as it is.

### Open questions (H2)
1. Is the pool table's spot (right of the open middle) right, or should it go further into the east arm, with the cards moving?
2. Should the PEEPMASTER be reused at exactly its old 150 px, or redrawn larger for the bigger room?
3. Should the pool's cue room show as a painted floor zone in the art, or stay invisible (gameplay only)?

## H: the original hub, bigger (round 4, revised into H2, 2026-10-16)

**The base is the original hub** (`assets/lounge/hub.png`, mapped in `docs/lounge_floorplan.md`). H keeps its structure and character and scales its footprint by **about 1.75x** in each direction. The sheet shows `hub.png` beside the plan at the same orientation.

### Shape
The hub's walk area is two rectangles: an upper block 920 x 610 and a wide lower arm 1310 x 300 sharing its bottom. Scaled up:
- the **upper block** is 1610 x 1070 (x 420-2030, y 100-1170);
- the **lower arm** is 2290 x 530 (x 100-2390, y 640-1170).

That keeps the same stepped cross: the west and east arms are lower alcoves, as in the hub. There is one room and no new corridors.

| | The hub | H |
|---|---|---|
| Walkable floor | 0.68 M px² (about 1.3 screens) | 2.09 M px² (about 4.1 screens) |
| Width across the arm | 1310 px | 2290 px |
| Height | 610 px | 1070 px |

### Kept from the hub (same placement logic)

| Hub feature | In H |
|---|---|
| BRIEFING door, centre north, lit blue sign | Same: north wall centre (x 1225) |
| MISSION BOARD north-west (wall map + console) | Same, with the MISSION WATCH beside it (corner) and a painted standing-room box in front; no seats |
| ARCHIVE north-east | Same |
| QUARTERS door, west arm | Same: in the **west arm's north wall** |
| C.O. OFFICE door, east arm | Same: in the **east arm's north wall** |
| HALL OF HEROES bottom-left | Same: an open threshold in the south rim |
| HANGAR stairs bottom centre | Same: an open threshold (the stairs) in the south rim; pilots walk back up here after a sortie |
| Sofa corner, west | Becomes the TV lounge (below) |
| Mess table, centre | **Removed.** The middle stays open floor, with the hub's painted zone line kept around it |
| Painted yellow zones, plants, lamps | Kept, scaled |
| East mat (free floor) | Holds the BETA-BASH table and the PEEPMASTER |

**A note on the side doors.** In `hub.png`, the QUARTERS and C.O. OFFICE doors are not on west or east walls. They sit in the **north walls of the two side arms** and you walk north through them (`docs/lounge_floorplan.md`: gate 162,430 and 1311,430, "walk through north"). So their front faces are correct under the top-down rules, and H keeps them that way, with lit wall plates above them as the hub has. Neither H nor the hub has an east- or west-wall door. If one is added later (for example a bath or a recruit-room door at an arm's end), it is drawn edge-on (an opening with jambs and a threshold strip) with a blade sign, as specced for C3.

### Added (in the hub's logic: things against walls, zones by the walls, the middle open)

| What | Where | Why there |
|---|---|---|
| **TV lounge** (6 TV seats) | West arm, the hub's sofa corner. The TV is on a side-on stand against the arm's west end wall, with a small table and two 3-seat sofas facing it, side-on so faces show. | The hub's social corner, now with a reason to sit. TV seats open the **TV view** (spec in C3 below: about 60% of the screen in a TV bezel, the lounge news-and-ticker feed, Esc or stand to close, rendered only while open). |
| **JUKEBOX** | West end wall, below the TV, side-on | The lounge's music corner, beside the sofas. Not free-standing and not on the south rim. |
| **WARDROBE** | West arm's north wall, beside the QUARTERS door, front to the camera | Pilots' personal side: change your look on the way to your room. The quarters keeps its own copy too. |
| **Computer desk** (1 seat) | Upper block's west wall, below the board, side-on | On the ops side, by the board and watch. Sitting + E opens the **CRT terminal** (Archive, Pilot's Manual, Mission Watch; spec in C3 below). More computers can come later with a classroom. |
| **Ready bench** (4) | Just east of the BRIEFING door, facing south, under the recruit spot | The wing (Zero wing seats 0-2, you 3) waits 2.0 s from the briefing. It is **not** in front of the board. |
| **RECRUIT** (reserved) | North wall, between the briefing door and the archive | Next to where newcomers are welcomed. |
| **BETA-BASH table** (3) | East arm (the hub's free "east mat") | Its own spot, clear of the middle and of the main entrance's path. |
| **PEEPMASTER** | East arm's east wall, side-on | The hub's own spot, by the C.O.'s door and the card table, where pilots pass and wait. |
| **MAIN ENTRANCE** (arrivals) | South rim, bottom right (mirroring the Hall of Heroes) | Open threshold with its name on the floor. The bus arrives from the south; the HANGAR stays the everyday way in. |

### Seats and standing spots
- **14 seats**, all facing south or side-on:

  | Seats | Group |
  |---|---|
  | 0-3 | ready bench |
  | 4 | computer |
  | 5-10 | TV |
  | 11-13 | BETA-BASH |

- **23 standing spots:** board ×3, watch, recruit, archive ×2, PEEPMASTER ×2, wardrobe, jukebox, card-table onlookers ×2, by the briefing door ×2, wall leans ×3, a chat group in the open middle ×3, by the entrance, by the C.O.'s door.
- **Capacity: 37.** The roster idle plan is the same as C3: a suitable free seat, otherwise a standing spot with its idle, otherwise away in another room.

### Walking times (measured, walk / run)

| From | To | Distance | Walk / run |
|---|---|---|---|
| **HANGAR** (back from a sortie) | BRIEFING | 1016 px | 6.8 / 3.8 s |
| | QUARTERS | 1094 px | 7.3 / 4.1 s |
| | C.O. OFFICE | 1222 px | 8.2 / 4.5 s |
| | HALL OF HEROES | 640 px | 4.3 / 2.4 s |
| | MAIN ENTRANCE | 632 px | 4.2 s |
| **MAIN ENTRANCE** (new pilots) | BRIEFING | 1277 px | 8.5 s |
| | C.O. OFFICE | 642 px | 4.3 s |
| | HANGAR | 632 px | 4.2 s |
| | HALL OF HEROES | 1272 px | 8.5 s |
| | QUARTERS | 1726 px | 11.5 s |

Other routes:
- **Kurenai**, office to briefing: 1246 px, 8.3 s, across the east arm and the upper block's north side.
- **The wing**, ready bench to briefing: 307 px, 2.0 s.
- **Any seat to briefing:** mean 916 px, worst 1348 px.

**Checks:** all clean.
- interactables against a south wall: none (the jukebox was first drawn flush to the rim and moved up);
- pinch points under 84 px: none (the watch and PEEPMASTER were moved flush into their corners or clear of them);
- targets not reachable through 84 px-wide space: none;
- unreachable pockets: none;
- seat approach spots on the measured routes: 0.

Collision is 6 px inside the art, and door triggers are 25 px wider than their openings.

### Signs (H)
- **Wall plates** above the three north-wall doors: BRIEFING blue, QUARTERS green, C.O. OFFICE amber, as the hub's lit signs.
- **Floor-painted names** in the three south thresholds: HANGAR in hazard yellow with the hub's chevrons, HALL OF HEROES, MAIN ENTRANCE.
- **Floor wayfinding** in the open middle: BRIEFING north; QUARTERS / TV LOUNGE west; C.O. OFFICE / CARDS east; HALL OF HEROES and MAIN ENTRANCE south.
- Sizes, font and colours as in the C2 sign spec below.

### Separate rooms (as in the hub)
- BRIEFING, QUARTERS (the bedroom corridor, with the showers hanging off its west door), C.O. OFFICE, HALL OF HEROES and HANGAR are each their own instanced room, as now.
- The rooms keep their layouts and get new matching art. Their doors back to the lobby are south thresholds inside those rooms.
- No sealed doors are needed. A later room (rec room, classroom) can open off the quarters, or through a new north or side-wall door.

### Changes to the gameplay-critical list (H)
H is the closest of all the options to today's hub code (`MAPS["lounge"]` is still two walk rects).

- **Coordinates:**
  - the hub's coordinates scale by about 1.75 and shift;
  - the restored quarters area and doors come back from `8ae44da4^` (as in `docs/lounge_floorplan.md`);
  - NET_PROTOCOL 43 -> 44.
- **Seats:**
  - seats 0-16 change to H's 14;
  - `ZERO_SEATS` is the ready bench;
  - `LoungeRoster` uses the free seats, then standing spots;
  - `LoungeCast` waypoints scale with the room;
  - BETA-BASH moves from "any mess-table seat 0-11" to seats 11-13.
- **Kurenai:** her hub leg (office door to briefing door) scales with the room: 1246 px.
- **Arrival:** pilots back from a sortie appear at the hangar stairs and walk in; newcomers use the main entrance threshold.
- **New:** the TV view and the CRT terminal overlays, rendered only while open; the hangar stairs, Hall of Heroes and main entrance work as thresholds.
- **Unchanged:** the briefing, office, hall, hangar and bedroom rooms and their flows.

### H asset list (top-down, `hub.png` style)
The hub's own kit, redrawn at the same pixel scale for the bigger room:
- floor and painted zone lines;
- the north wall with alcove arms;
- the south rim;
- the HANGAR stairs threshold;
- the HALL OF HEROES and MAIN ENTRANCE floor thresholds;
- lit wall plates;
- board + map, watch, archive, recruit;
- plants and lamps.

New props:
- a TV on a side-on stand;
- 3-seat sofas (side-on);
- a small table;
- the jukebox (side-on);
- the wardrobe (north-wall face);
- a computer desk with CRT (side-on);
- a 4-seat bench;
- the BETA-BASH table + 3 chairs;
- the PEEPMASTER (side-on).

UI: the TV bezel and the CRT bezel (C3 below).

Chibi animations: sitting side-on and facing south; at a desk; standing idles.

### Open questions (H)
1. **Scale:** is 1.75x right (about 4.1 screens), or bigger or smaller?
2. **Main entrance** as a bottom-right threshold mirroring the Hall of Heroes: OK?
3. Keep the hub's painted mess-table zone in the open middle as decoration, or drop it?
4. The TV lounge in the west arm, and the cards and vending in the east arm: or swap them?

## C3: square lobby + two corridors (round 3, rejected, 2026-10-16)

The Developer's feedback on C2 was: "random couches everywhere", and "the doors are front facing despite being sideways walls". Their direction for C3:
- **A square lobby:** BRIEFING at the north, the HANGAR at the south, and a clear axis between them.
- **Corridors left and right:**
  - the right one leads to the C.O.'s office (south side) and a classroom (north side);
  - the left one leads to the showers and the bedroom wing.
- **Furniture with purpose:** a few zones, open floor between them, and fewer seats, with standing spots instead.
- **Side-wall doors drawn edge-on.**
- **PEEPMASTER, jukebox and wardrobe** in places that make sense.
- **A TV corner and computer desks** that open a big view when you sit.

All earlier rules still hold, and the script rechecks them.

### Layout
- **The lobby:** a 1300 x 1300 square (x 700-2000, y 100-1400) with one grey/blue floor and no divider.
  - **The main axis:** pilots walk in from the **HANGAR** (an open threshold at the south centre, its name painted on the floor in hazard yellow with chevrons). A clear painted lane leads up to **BRIEFING** (the north wall's centre door, with its lit blue sign).
  - **Main entrance (arrivals from the bus stop):** an edge-on opening in the east wall's lower half.
- **The west corridor** (600 x 220, walked space):
  - **SHOWERS** (the old bath block, its own room) off its north wall;
  - a **LOCKERS / WARDROBE** bank on its north wall, between the showers and the bedrooms;
  - the **QUARTERS** bedroom wing (its own room: 8 bedrooms, claim and memorial doors, benches, its own wardrobe) through an edge-on opening at its far west end;
  - a taped-off **REC ROOM** threshold (later) on its south side.
- **The east corridor** (600 x 220, walked space):
  - the **C.O. OFFICE** (Captain Kurenai, its own room) as an open threshold on its south side, near the mouth;
  - the **CLASSROOM** (its own room, now real: desks, big screen, computers) off its north wall;
  - the **HALL OF HEROES** (its own room) through an edge-on opening at its far east end.
- **Instances:** the two corridors are part of the **lobby instance**: one walked space with no loading when you step into a corridor. Showers, quarters, rec room, classroom, office, hall, briefing and hangar stay their own instanced rooms behind their doors. This is the recommended split: the fewest transitions on the everyday routes.

### Zones (seven, each with a job; open floor between them)

| Zone | Where | Why there |
|---|---|---|
| **Ops wall** | North wall, either side of BRIEFING: BOARD (map + console) and WATCH west of the door, RECRUIT and ARCHIVE east of it | Duty terminals face the camera and sit by the briefing door. **Standing room only**, with a painted box in front and no seats. |
| **Ready bench** (4) | Just east of the briefing door, facing south | The wing (Zero wing 0-2, you 3) waits a 2.1 s walk from the briefing. It is off the board and off the axis. |
| **PEEPMASTER** | East wall, at the east corridor's mouth, beside the ready bench | Where people pass (corridor traffic) and wait (the wing). Side-on, front readable, not in a walkway. |
| **Lounge: TV corner + jukebox** | South-west, against the west wall | One group: the TV on a side-on stand, a small table, two 3-seat sofas facing it (side-on), and an armchair. The **jukebox** is side-on on the same wall just south of the TV, as the lounge's music corner. |
| **Computer desk** (1) | West wall, upper half | A quiet spot by the ops side; the sitter is side-on. |
| **BETA-BASH** (3) | South-east, its own table | Clear of the arrival path from the main entrance, and in view of the plaza. |
| **Directory** | East wall, just inside the MAIN ENTRANCE (between it and the corridor mouth) | The first thing a newcomer sees, against a wall, not free-standing. |
| **Lockers / WARDROBE** | West corridor, north wall, between the showers and the bedroom wing | A locker-room spot by the pilots' personal space. **Recommendation: this copy plus the one inside the quarters**, and no separate lobby-wall copy. This one is on the way between the lobby and the bedrooms anyway. |

### Seats and standing spots
- **15 seats**, all facing south or side-on:

  | Seats | Group |
  |---|---|
  | 0-3 | ready bench |
  | 4-9 | TV seats (green on the plan) |
  | 10 | armchair |
  | 11 | computer (violet) |
  | 12-14 | BETA-BASH |

- **26 standing / idle spots** (teal diamonds):
  - board ×3, watch, recruit, archive ×2, PEEPMASTER ×2;
  - lockers ×2, directory, jukebox, card-table onlookers ×2;
  - wall leans ×3, by the briefing door ×2, by the hangar threshold ×2;
  - corridor leans ×4.
- **Capacity:** 41, which covers the old worst case of 32. Many pilots will also be away in the briefing room, quarters or hangar.
- **Roster idle behaviour (Phase 2):** a roster pilot takes a free seat that suits them (the TV, the cards with a partner, the ready bench only when in the primed wing). Otherwise they take a standing spot with its idle: studying the board, leaning on a wall, chatting in pairs, queuing at the PEEPMASTER, browsing the lockers.
  - Each spot has a facing and an idle animation name in the layout data. `LoungeSeats` gets a sibling for spots, so nobody stands on anybody.
  - Pilots move between spots now and then; some walk into a corridor and out of sight (into the quarters or classroom), which also keeps the visible count down.

### The TV view (TV seats 4-9)
- **Enter:** sit on a TV seat (E at the sofa). After a 0.4 s ease, a large TV picture fades up: about **60% of the screen width, 16:10**, centred slightly above the middle. It is framed in a chunky **TV bezel** (dark plastic, rounded corners, a small brand plate and a power LED), and the room dims to about 50% behind it.
- **Content:** the lounge TV's existing news-and-ticker feed (lobby v2's TV unit in `lounge.gd`, with the news ticker clipped to the screen), drawn into the bezel at full size, so it can actually be read.
- **Leave:** stand up (move, or E again) or Esc. It fades out in 0.2 s. Others in the room see only the small TV, as now.
- **Perf:** the big view's viewport/texture exists and renders only while open, and is freed on close. The small TV keeps its current cheap render.

### The CRT terminal (lobby computer seat 11; classroom computers ×4)
- **Enter:** sit at the desk, then E. A full-screen UI opens framed in a **retro CRT monitor**:
  - a chunky military-grey case with a beige variant;
  - a curved-glass vignette;
  - scanlines and a faint phosphor glow (green or amber);
  - a power-on "bloom" (0.3 s).

  The screen area is about **75% of the screen height, 4:3**, centred, with the case's rim visible all round.
- **Content:** a small menu of the existing terminals: **ARCHIVE** (lore), **PILOT'S MANUAL**, **MISSION WATCH** (when a sortie is out). Each opens its current panel inside the CRT frame, restyled with a monospaced pixel font. The classroom computers open the same menu (lore study).
- **Leave:** Esc (back out of the menu, or close), or stand up. Power-off "collapse to a line" (0.2 s).
- **Perf:** the CRT shader (scanlines, curvature) runs only on the overlay while it is open, never on the game view, and is freed on close.

### Walking times (measured; walk / run)

| From | To | Distance | Walk / run |
|---|---|---|---|
| **HANGAR** (the everyday arrival: back from a sortie) | BRIEFING | 1248 px | 8.3 / 4.6 s |
| | MAIN ENTRANCE | 696 px | 4.6 s |
| | C.O. OFFICE | 1049 px | 7.0 s |
| | CLASSROOM | 1366 px | 9.1 s |
| | HALL OF HEROES | 1485 px | 9.9 s |
| | SHOWERS | 1389 px | 9.3 s |
| | QUARTERS | 1524 px | 10.2 / 5.6 s |
| **MAIN ENTRANCE** (new pilots, recruits) | BRIEFING | 1290 px | 8.6 s |
| | HANGAR | 600 px | 4.0 s |
| | C.O. OFFICE | 598 px | 4.0 s |
| | CLASSROOM | 915 px | 6.1 s |
| | HALL OF HEROES | 1034 px | 6.9 s |
| | SHOWERS | 1798 px | 12.0 s |
| | QUARTERS | 1932 px | 12.9 / 7.2 s |

Other routes:
- **Kurenai**, office to briefing (via the east corridor): 1162 px, 7.7 s.
- **The wing**, ready bench to briefing: 310 px, 2.1 s.
- **Any seat to briefing:** mean 803 px, worst 1085 px.

**Floor:** 1.95 M px² in all (~3.9 screens). The lobby is 1.69 M of that and the corridors 0.26 M. Running takes 0.56x as long.

**Checks:** all clean.
- interactables against a south wall: none;
- pinch points under 84 px: none;
- targets not reachable 84 px wide: none;
- unreachable pockets: none;
- seat approach spots on the measured routes: 0.

### Doors and signs (C3)
- **North-wall doors show their face:** BRIEFING (lobby), and SHOWERS and CLASSROOM (the corridors' north walls). Each has a lit plate above it.
- **East/west-wall doors are edge-on:** MAIN ENTRANCE, QUARTERS and HALL OF HEROES are drawn as an opening in the wall's top edge, with dark jambs either side and a threshold strip on the floor. No door leaf and no door face. Their sign is an overhead **blade sign** beside the opening (no collision), and optionally the name painted on the floor across the threshold strip.
- **South-side exits are open thresholds** with floor-painted names: HANGAR (lobby), C.O. OFFICE (east corridor) and REC ROOM (west corridor, taped off). South-facing walls of the lobby and of both corridors are low rims.
- **Floor wayfinding:**
  - "SHOWERS · QUARTERS" (west) and "C.O. OFFICE · CLASSROOM · HALL" (east) at the corridor mouths;
  - BRIEFING / HANGAR along the axis, LOBBY inside the main entrance;
  - QUARTERS and HALL OF HEROES inside the corridors.
- **Sign style:** as specced for C2 below (plate sizes, font, room colours). SHOWERS and CLASSROOM use a pale blue `#9fd4ff`.

### C3's changes to the gameplay-critical list (beyond C / C2)
- **Areas:**
  - the lobby area now includes both corridors' coordinates;
  - SHOWERS and CLASSROOM become real areas (`AREAS` gets "showers" and "classroom"; the shower and stall seat values 1000+ / 1100+ return inside the showers room);
  - NET_PROTOCOL 44 covers it.
- **Kurenai:** her lounge leg becomes C.O. threshold, then west along the corridor, then across the lobby to the briefing door (1162 px).
- **Pilots back from a sortie** appear at the HANGAR threshold and walk to a seat or standing spot. New pilots and recruits use the main entrance.
- **Seats:** 15 plus standing spots; `ZERO_SEATS` is the ready bench (0-2). `LoungeRoster` spreads the roster over free seats, then standing spots.
- **BETA-BASH:** seats 12-14 only.
- **New UI:** the TV view and the CRT terminal overlays (above). The ARCHIVE and MISSION WATCH panels are reused inside the CRT.
- **The classroom** reuses `LectureProjector` (big screen) and the old lore terminals; its desks face the side-wall screen (side-on).

### C3 asset list (top-down, `hub.png` style)
- **Lobby:**
  - floor;
  - north wall face, side bands, south rim;
  - an **edge-on side opening** (jambs + threshold strip) and its variants: main entrance (wide), quarters, hall;
  - the north-door face with lit plate (briefing);
  - the hangar threshold floor art (hazard yellow, chevrons, name);
  - the axis lane paint and floor arrows.
- **Props:**
  - board + wall map, watch, recruit, archive;
  - a 4-seat bench;
  - a 3-seat sofa (side-on);
  - an armchair (south-facing);
  - a small table;
  - a **TV on a side-on stand**;
  - the jukebox (side-on);
  - the PEEPMASTER (side-on);
  - a **computer desk with CRT monitor (side-on)**;
  - the BETA-BASH table + 3 chairs;
  - a directory (side-on);
  - a **locker bank with the WARDROBE terminal** (north-wall face);
  - plants and lamps.
- **Corridors:** corridor floor and walls, the north-door faces (SHOWERS, CLASSROOM), the C.O. office threshold, the taped REC ROOM threshold.
- **Classroom (new room):**
  - floor and walls;
  - a side-wall big screen + lectern;
  - 12 student desks (side-on);
  - **4 computer desks with CRTs**;
  - lore terminals.
- **Showers:** redraw the old bath block (showers, stalls, basins + mirror, tub) in the matching style.
- **UI art:**
  - the **TV bezel** overlay (9-slice);
  - the **CRT monitor bezel** (grey and beige case, curved-glass vignette mask);
  - the scanline / phosphor shader parameters;
  - a monospaced pixel font for CRT screens.
- **Chibi animations:**
  - sitting side-on and facing south;
  - sitting at a desk (hands on keyboard);
  - standing idles: lean on a wall, arms crossed, study the board, chat pair, queue.

### Open questions (C3)
1. Is a 1300 x 1300 lobby (~3.4 screens, ~3.9 with the corridors) the right size?
2. Is the main entrance in the east wall OK? It puts the arrivals beside the C.O. corridor.
3. Should the corridors be walked space in the lobby instance (recommended), or their own rooms?
4. Should the C.O. office's door be an open threshold on the corridor's south side (the south rule), or would you rather it were on the corridor's east end?
5. **The TV view:** is 60% of the screen right? Should the news feed stay as it is, or get more channels?
6. **The CRT terminal menu:** Archive, Manual and Mission Watch. Anything else (the recruit system later)?

## C2: the chosen layout (round 2, superseded by C3)

The Developer picked Option C, with four changes:
1. **No brown floor:** one consistent grey/blue floor in the hub's style. The two-tone ops-deck vs commons split is gone.
2. **No middle divider:** the rail and the raised step are gone. It is one open room, and zones come from the layout, the furniture and the hub's painted yellow floor lines.
3. **No seats by the Mission Board** ("it's a board"). There is clear standing room in front of the board and the Mission Watch.
4. **Signage that reads:** a sign for every exit, floor wayfinding at the junctions, and a directory board by the entrance.

All the earlier rules still hold, and the script rechecks them.

### Layout

One rectangle, 1800 x 1100, with one floor throughout.

**North wall** (fronts face the camera), west to east:
- WATCH nook in the corner, with standing room in front;
- a sealed BATH BLOCK door (moved here from C's east wall to free the hangar side);
- the MISSION BOARD (wall map + console), with a painted **BOARD: STANDING ROOM** box in front: 360 x 215 px with nothing in it;
- BRIEFING;
- RECRUIT (reserved);
- C.O. OFFICE;
- ARCHIVE.

**West wall:**
- HALL OF HEROES;
- QUARTERS, with the WARDROBE beside it.

**East wall:**
- HANGAR. Pilots walk back in through this door after a sortie;
- a hangar-side sofa (3, facing west);
- the PEEPMASTER (side-on);
- the south-east sofa corner.

**South rim:**
- the MAIN ENTRANCE (open threshold) in the middle;
- taped-off REC ROOM and CLASSROOM thresholds either side.

**The wing's READY SOFA:** 4 seats facing south, free-standing just east of the briefing door and clear of the board. Seats 0-2 are the Zero wing (Tsukikage, Kagari, Hayabusa) and seat 3 is yours. It is 2.3 s from the briefing door, the shortest wing walk of any option.

**The commons:**
- two 4-seat **plaza sofas** facing south across the middle;
- the **lounge pit** (7) by the quarters;
- the **jukebox** island;
- **one BETA-BASH table** (3 chairs: west, north, east);
- the **directory board** island facing the entrance;
- the **south-east corner** (7).

**Seats: 32, every one facing south or side-on.** That meets the worst case exactly.

| Seats | Group |
|---|---|
| 0-3 | ready sofa |
| 4-11 | plaza sofas |
| 12-18 | lounge pit |
| 19-21 | BETA-BASH |
| 22-24 | hangar side |
| 25-31 | south-east corner |

### Walking times (measured, walk / run)

| From -> to | C2 | (C, for comparison) |
|---|---|---|
| arrival -> BRIEFING | 968 px, 6.5 s / 3.6 s | 968 px, 6.5 s |
| arrival -> C.O. OFFICE | 1146 px, 7.6 s / 4.2 s | 1133 px, 7.6 s |
| arrival -> HANGAR | 1208 px, 8.1 s / 4.5 s | 1203 px, 8.0 s |
| arrival -> QUARTERS | 966 px, 6.4 s / 3.6 s | 966 px, 6.4 s |
| arrival -> HALL OF HEROES | 1251 px, 8.3 s / 4.6 s | 1265 px, 8.4 s |
| Kurenai, office -> briefing | 426 px, 2.8 s / 1.6 s | 426 px, 2.8 s |
| wing, ready sofa -> briefing | 347 px, 2.3 s / 1.3 s | 705 px, 4.7 s |
| any seat -> briefing, mean / worst | 853 / 1465 px | 821 / 1413 px |
| seats (facing the camera or side-on) | 32 (32) | 32 (32) |
| walkable floor | 1.97 M px² (~3.9 screens) | 1.97 M px² |

**Checks:** all four are clean.
- interactables against a south wall: none;
- pinch points under 84 px: none;
- targets not reachable through 84 px-wide space: none;
- seat approach spots on the three measured routes: 0.

Collision is 6 px inside the art, and door triggers are 25 px wider than their openings.

### Bottom-side readability (C2)
- The south wall is a low rim. Its three exits are open thresholds with their names painted on the floor, and they trigger when you step on them.
- No interactable is against a south wall:
  - the duty terminals are on the north wall;
  - the wardrobe and PEEPMASTER are side-on;
  - the jukebox and the DIRECTORY are free-standing islands whose fronts face the camera.
- E prompts float above the target, work from any side and use an 80 px radius.
- The camera has look-ahead, and its bottom limit sits below the rim.
- Every seat faces south or sits side-on. The BETA-BASH table has no south chair.

### Signage spec (C2)

Signs are drawn on the plan. Sizes are in world px; at the camera's 1.35 zoom, 12 px caps show as about 16 screen px.

| Sign | Where | Size | Look |
|---|---|---|---|
| **Wall plate** (north doors: BRIEFING, C.O. OFFICE, sealed BATH BLOCK) | On the wall face directly above the door, as the hub's BRIEFING sign | 24 px tall, the text width + 20 px (at least the door width + 20) | Dark plate `#0e1a2e`, 1 px border and lit lettering in the room's colour, 2 px glow at about 40%. Blocky all-caps pixel font: 12 px cap height, 2 px stroke, 1 px letter spacing, 1 px dark outline. |
| **Blade sign** (east and west doors: HALL OF HEROES, QUARTERS, HANGAR) | Hung overhead just inside the room, beside (south of) the door, facing the camera | Same plate | Drawn above the avatars, with no collision and a faint shadow on the floor. Side walls have no readable face, so the sign comes off the wall into view. |
| **Floor name** (south thresholds: MAIN ENTRANCE, REC ROOM, CLASSROOM) | Painted on the floor inside the opening, never on the rim | 26 px band, 16 px caps | Hub yellow `#d9b45a` paint (about 80%, worn edges) plus 3 chevrons 40 px wide pointing out. Sealed doors: red `#ff7a6b` "... - SEALED" and hazard tape across the threshold. |
| **Floor wayfinding** | At the junctions: plaza centre (BRIEFING / C.O. / ARCHIVE north, HANGAR east), by the entrance (QUARTERS / HALL west), in front of the briefing door, the west lane (HALL OF HEROES, QUARTERS), the north-east (HANGAR) | 2 chevrons, 36 px wide each, 5 px stroke; names in 14 px caps | Hub yellow paint, like the hub's HANGAR chevron. |
| **Directory board** | A free-standing island facing south, between the entrance and the plaza | 140 x 36 px | A lit lobby map with the room list in the sign colours. E opens the same map as a panel (optional). |

**Room colours:**

| Room | Colour |
|---|---|
| BRIEFING | `#5fb4ff` blue (as the hub) |
| C.O. OFFICE | `#ffc861` amber |
| HALL OF HEROES | `#f2e6c4` warm white |
| HANGAR | `#ffd23f` hazard yellow, with black stripes at the plate's ends |
| QUARTERS | `#8fe39a` green |
| MAIN ENTRANCE | `#ffffff` white |
| SEALED | `#ff7a6b` red |

The same colour appears on the wall or blade sign, the floor arrow names near it, and the directory, so a room is one colour everywhere.

### Settled with defaults (unless the Developer says otherwise)
- **One BETA-BASH table** (3 seats). A challenge needs both players seated at it; the third chair is the bot dealer or a watcher.
- **Pilots walk in from the hangar after a sortie.** Returning pilots appear just inside the HANGAR door and walk to their seat (LoungeWalk). New pilots and recruits arrive at the MAIN ENTRANCE.
- **The wardrobe is in the lobby (by QUARTERS) and in the quarters corridor.** It is the same terminal and the same panel in both places.
- **South and side sitting facings only.** No north-facing seats and no diagonals (A's half ring is moot).
- **NET_PROTOCOL 43 -> 44 is OK.**

### C2's changes to the gameplay-critical list
These are the same as C (see the table further down), plus:
- **Seats:**
  - `ZERO_SEATS` = ready sofa 0-2;
  - `LoungeRoster.SEATS` re-picked from the plaza, pit, hangar-side and south-east groups;
  - BETA-BASH "any table seat" means seats 19-21 only.
- **Arrival:** a new return-from-sortie arrival at the hangar door, plus a walk to the seat. The lounge's spawn-by-slot becomes "hangar door -> seat"; the main-entrance spawns are for new pilots.
- **Signs:** sign plates and floor paint are part of the room art and its layout data. The blade signs are an overhead layer drawn above the avatars, with no collision.
- **Kurenai:** her lounge leg is 426 px along the north wall, office door to briefing door, past the ready sofa.

### C2 asset delta (on top of the "every option" list below)
- One floor tile set only; the deck tile, step edge, rail and commons floor are dropped.
- **Sign plates:** wall plate, blade sign (with hanger brackets) and hazard-striped hangar plate, as a 9-slice frame plus a pixel font sheet. The lettering is rendered from a bitmap font, so sign text can change without new art.
- **Floor paint:** the threshold name band, chevrons, the wayfinding arrow and the zone-box line, as decals over the floor.
- The **directory board** island.
- A 4-seat sofa (for the ready sofa and the plaza).

### Open questions still for the Developer
1. **Size:** about 3.9 camera screens. Is that right?
2. **Main entrance:** arrivals only (new pilots, the recruit bus cutscene), or can players walk out to an exterior?
3. **Hangar and other room doors:** is the HANGAR as a normal door OK? Are the other rooms' doors back to the lobby OK as south thresholds inside those rooms?
4. **Later rooms:** which first behind the sealed doors (rec room, bath block, classroom, kitchen), or none for now?
5. **Camera look-ahead:** how strong? (Proposed: about 60-90 px, eased.)
6. **Directory board:** just a sign, or E opens a lobby map?

Round 1 (the four options the Developer chose from) follows unchanged for reference.

**Units** are game world px, as in the hub doc:
- a pilot is 28 px wide;
- walking is 150 px/s and running 270 px/s;
- "one screen" is the lounge camera at 1.35x, about 950 x 530 px.

**Distances are measured.** The script draws each plan's floor, walls, holes and collision rects onto an 8 px grid and shrinks the free space by the pilot's radius. It then finds the shortest 8-way paths with Dijkstra.

## What every option shares

- **Separate instanced rooms** (as now, each its own picture and area):
  - BRIEFING room;
  - C.O. OFFICE (Captain Kurenai);
  - HANGAR (your TSF, the paint terminal);
  - HALL OF HEROES;
  - QUARTERS corridor, restored as its own area as before `8ae44da4`: bedrooms 01-08 with the claim, occupied and sealed memorial doors, 2 benches, and a west door kept for a bath block;
  - the BEDROOM.

  Each room keeps its current layout, walk rects, seats and interactable points. It gets new art in the matching style, and its door back to the lobby lands wherever the option puts that door.
- **The MAIN ENTRANCE is an open threshold in the south rim and is the arrival point:**
  - new pilots spawn there;
  - the recruit system's bus-arrival cutscene walks the recruit in through it (docket item 11).
- **The HANGAR is a door**, like every exit that isn't on the south side. The hub's open stairs go.
- **Everything that was on the central table finds a home:**
  - two CARD TABLES, one carrying the BETA-BASH cards (`cards_prop`), so two games can run at once;
  - a READY BENCH pair flanking the MISSION BOARD side-on, where the Zero wing (Kagari, Tsukikage, Hayabusa) and you wait for the briefing call.
- **Lobby interactables:**
  - MISSION BOARD (wall map + console);
  - MISSION WATCH;
  - ARCHIVE;
  - WARDROBE (next to the QUARTERS door; `reward_strip.gd`'s "in the barracks" changes);
  - PEEPMASTER;
  - JUKEBOX (the only lobby music picker, so it stays);
  - BETA-BASH.
- **Reserved:** a RECRUIT terminal spot (dashed teal) on the ops side.
- **Sealed doors** (dashed grey, or taped-off thresholds in the south rim) for later rooms built from the parked extras.
- **Seats:** 27-32. The worst case all at once is 32:
  - 14 roster pilots;
  - 3 Zero wing;
  - up to 8 pilots online;
  - 7 seated Hotaru cast while FIREFLIES' cast is in the lounge.

  C seats them all. B is 1 short. A and D are 4-5 short; a bench fixes either.

## Bottom-side readability (all options)

In the old top-down art, anything on the bottom (south) side of the screen shows only its back. Your avatar faces away from it, and it reads badly. Every plan follows these rules.

1. **No interactable against a south wall.** Terminals, boards, desks and vending go:
   - on north walls, whose fronts face the camera;
   - on east or west walls, seen side-on;
   - or on a free-standing ISLAND whose front faces south, which you use from below (A, C, D's jukebox; B's archive).

   The script checks this (`south_bad`): all four options have none.
2. **South walls are low cutaway rims** (the grey band on the plans): a thin wall top with no face. Nothing behind it is hidden, and avatars near it stay visible. In A, the two south chamfers are rims too.
3. **South exits are open thresholds**, like the hub's HANGAR stairs: a floor mark with chevrons and a big label under the rim, and no door face to read. They trigger when you step on the mark. Sealed later doors in the south rim are drawn as taped-off thresholds.
4. **The interaction prompt** floats above its target and highlights it. It works from any side, within a generous 80 px radius (the dashed circles on the plans), so facing never matters. This is a Phase 2 code change; the plans leave room for an 80 px approach all round every E point.
5. **Camera:**
   - follow the avatar with a little look-ahead towards where it walks (about 60-90 px, eased);
   - no edge clamp that pins you to the bottom: the camera limit runs about 60 px below the south rim, so the rim, thresholds and anyone standing by them stay in view.

   This is Phase 2 code.
6. **Seats face the camera or sit side-on, so seated chibis show their faces:**
   - sofas and benches with their backs to the north;
   - facing pairs side-on;
   - card tables have only west, north and east chairs, with no south chair.

   All seats in all four options pass this test.

   (The game's "facing north" points up the screen, so a north-facing sitter shows their back. The plans therefore use south and side facings.)

Per option:

- **A (Atrium):**
  - Rims: the south wall and both south chamfers. The MAIN ENTRANCE and the taped REC ROOM and CLASSROOM thresholds are in the rim.
  - Terminals: board, watch, archive and recruit are on the north wall. The wardrobe (west) and PEEPMASTER (east) are side-on. The jukebox is an island facing the arrival plaza.
  - Seats: the well's bench is a half ring on its south side, seats facing out towards the camera. The ready benches are side-on.
- **B (Concourse):**
  - Rim: the long south wall, with HALL OF HEROES as an open threshold and two taped thresholds.
  - Terminals: wardrobe, PEEPMASTER, jukebox, watch, board and recruit are all on the north wall. The ARCHIVE is an island in the south strip, used from below.
  - Seats: the south-strip seating is facing sofa pairs (side-on) or faces south.
- **C (Ops deck + Commons):**
  - Rim: the south wall, with the MAIN ENTRANCE and two taped thresholds.
  - Terminals: all duty terminals are on the deck's north wall. The wardrobe and PEEPMASTER are side-on. The jukebox is an island beside the plaza.
  - Seats: the rail benches face south over the plaza; the rest are side-on.
- **D (Ring):**
  - Rim: the south wall, with the MAIN ENTRANCE and two taped thresholds.
  - The garden's glass is see-through, so nothing hides behind it.
  - The garden benches sit on the glass's north side, facing south (into the garden and the camera).

## Walkability and collision (all options)

**What the plans hold to (shown on every sheet):**

- **Collision** is a simple rectangle 6 px inside each piece's art footprint (red dashes), so you never snag on empty space. Walk areas are outlined in green. These are the same overlays as `tools/lounge_floorplan.py --collision`.
- **Gaps:** every gap between pieces of furniture, or between furniture and a wall, is either flush (0) or at least 3 pilots wide (84 px).
  - The **pinch check** marks in red every walkable spot narrower than that. It is a morphological opening of the free floor by a 42 px radius, excluding only the seat sockets themselves.
  - It found and fixed two (A's watch beside the north-west chamfer, and an armchair 27 px off B's west wall).
  - All four options now show **0 pinch points**.
- **Comfort reach:** every door, threshold and interactable is reached from the arrival point through 84 px-wide space only. The result is 0 failures in all four. There are no unreachable pockets.
- **Triggers:** door and threshold triggers are 25 px wider than the opening on each side (dashed boxes).
- **Seat approaches:** the three measured routes (arrival to the hangar, wing to the briefing, Kurenai to the briefing) cross **0** seat approach spots (the point 40 px in front of each seat).

**Planned into Phase 2 (the build):**

1. **One source of truth.** The layout data (a JSON per room, as `lobby_v2.json` was) lists each prop's art rect. The build composes the art from it, and the code derives collision from it (the art rect inset 6 px), so the two can't drift apart. No hand-typed block rects.
2. **Sliding movement.** Avatars slide along walls and furniture edges instead of stopping dead: resolve per axis, or project the move onto the contact edge. A small corner-rounding nudge stops snagging on rect corners.
3. **Smooth diagonals:** a normalised diagonal speed, with no stair-stepping when one axis is blocked.
4. **An automated walk test**, in `lounge_lobby_test.gd`'s style, run headless:
   - it walks from the arrival point to every door, threshold, seat (and sits) and E point;
   - it then runs random walks with several avatars at once;
   - it reports any stuck spot (no progress for 1 s), unreachable target, or place where the art and the collision disagree (sampled from the layout data against the composed art's alpha).
5. **A debug overlay** (a dev flag) that draws collision, walk rects, triggers and interaction radii over the art, for screenshots. It is the in-game twin of these sheets.

## The numbers

| | A Atrium | B Concourse | C Ops deck + Commons | D Ring |
|---|---|---|---|---|
| arrival -> briefing | 1280 px, 8.5 s | 2006 px, 13.4 s | 968 px, 6.5 s | 1577 px, 10.5 s |
| arrival -> C.O. office | 1224 px, 8.2 s | 2350 px, 15.7 s | 1133 px, 7.6 s | 1358 px, 9.1 s |
| arrival -> hangar | 1004 px, 6.7 s | 2376 px, 15.8 s | 1203 px, 8.0 s | 997 px, 6.7 s |
| arrival -> quarters | 996 px, 6.6 s | 436 px, 2.9 s | 966 px, 6.4 s | 989 px, 6.6 s |
| arrival -> hall of heroes | 1207 px, 8.0 s | 1359 px, 9.1 s | 1265 px, 8.4 s | 1360 px, 9.1 s |
| Kurenai, office -> briefing | 1031 px, 6.9 s | 344 px, 2.3 s | 426 px, 2.8 s | 941 px, 6.3 s |
| wing, ready bench -> briefing | 458 px, 3.1 s | 384 px, 2.6 s | 705 px, 4.7 s | 518 px, 3.5 s |
| any seat -> briefing, mean / worst | 829 / 1195 px | 966 / 2187 px | 821 / 1413 px | 753 / 1427 px |
| seats (all facing the camera or side-on) | 27 | 31 | 32 | 28 |
| walkable floor (before furniture) | 2.15 M px² (~4.3 screens) | 1.80 M (~3.6) | 1.97 M (~3.9) | 1.81 M (~3.6) |
| interactables against a south wall | 0 | 0 | 0 | 0 |
| pinch points under 84 px | 0 | 0 | 0 | 0 |
| targets not reachable 84 px wide | 0 | 0 | 0 | 0 |
| seat approach spots on the routes | 0 | 0 | 0 | 0 |

For comparison:
- the old hub was 0.68 M px² (about 1.3 screens);
- the rejected v2 hall was 1.89 M px², not counting its corridors.

Running takes 0.56x as long as walking.

## Option A: THE ATRIUM

**Shape:** one octagonal hall, 1800 x 1300, with 300 px chamfers.
- BRIEFING on the north wall.
- C.O. OFFICE and HANGAR on the east wall.
- HALL OF HEROES and QUARTERS on the west wall.
- In the south rim: the MAIN ENTRANCE threshold, with taped REC ROOM and CLASSROOM thresholds either side.

**Zones:**
- The heart is THE WELL: a planter with a small tree under a skylight, and a 5-seat half-ring bench on its south side.
- North: WATCH, BOARD with the side-on ready benches (6), ARCHIVE, RECRUIT. A north-west window sofa (3).
- South-west: the LOUNGE PIT (7) by the quarters, with the WARDROBE on the west wall.
- South-east: GAMES (2 tables, 6), the JUKEBOX island and the PEEPMASTER (east wall).

**Navigation:**
- From the arrival point, every door is 6.6-8.5 s away.
- The wing reaches the briefing in 3.1 s.
- Kurenai crosses the north-east in the open in 6.9 s.

**For:** the most "central" design. It has a strong landmark and open sightlines.

**Against:**
- It has the biggest floor (about 4.3 screens).
- The pixel-art wall kit needs four diagonal wall runs.
- The half-ring seats face diagonals (8-way sitting, or snap to 4).
- At 27 seats it is 5 short of the worst case.

## Option B: THE CONCOURSE

**Shape:** a long west-east hall, 2500 x 720, with a painted aisle.
- MAIN ENTRANCE on the west end wall (a side-on door), HANGAR on the east end wall.
- North wall: QUARTERS, a sealed REC ROOM door, BRIEFING and C.O. OFFICE.
- South rim: HALL OF HEROES as an open threshold, and taped BATH BLOCK and CLASSROOM thresholds.

**Zones:**
- Every wall terminal is on the north wall.
- The south strip holds seating (a lounge, the games tables, a hall nook of facing sofas, a hangar waiting sofa) and the ARCHIVE island.

**Navigation:**
- Kurenai's walk is the shortest (2.3 s).
- Arrival to the hangar is 15.8 s walking, and the worst seat to the briefing is 2187 px.

**For:** the simplest walls, and the camera scrolls one way.

**Against:**
- It has the longest walks.
- The social and ops ends never see each other. It is a corridor, not a centre: the opposite of the brief.

## Option C: OPS DECK + COMMONS (recommended)

**Shape:** one rectangle, 1800 x 1100, in two halves split by a low rail with three wide openings and one step down.

**The OPS DECK** (north, steel deck plate) holds all the duty doors and terminals on its north wall:
- WATCH;
- BOARD, flanked by the side-on ready benches (4: the Zero wing and you);
- BRIEFING;
- RECRUIT (reserved);
- C.O. OFFICE;
- ARCHIVE.

HALL OF HEROES opens off the deck's west end and HANGAR off its east end.

**The COMMONS** (south, warmer floor) is for downtime:
- 2 x 4 rail benches facing south over the plaza;
- the LOUNGE PIT (7) by QUARTERS, with the WARDROBE beside it;
- the JUKEBOX island by the plaza;
- GAMES (2 tables, 6);
- the PEEPMASTER side-on on the east wall;
- a south-east sofa corner (7).

In the south rim are the MAIN ENTRANCE threshold and taped REC ROOM and CLASSROOM thresholds. A sealed BATH BLOCK door is on the east wall.

**Navigation:**
- From the arrival point, every door is 6.4-8.4 s away, the shortest spread overall.
- The mean seat-to-briefing distance is 821 px.
- The wing walks 4.7 s along the deck.
- Kurenai's 2.8 s walk runs along the deck in full view of the commons.

**For:**
- It reads at a glance: duty up there, downtime down here.
- It seats the worst case (32).
- Its bottom-side handling is simplest, because only seats, the plaza and an island face the rim.
- Its art is the cheapest (straight walls, a deck tile, a commons tile, a rail).
- Its migration is the simplest: one walk rect plus collision.

**Against:**
- Of the four, it is the closest in feel to the old hub. The novelty is in the zoning.
- The deck edge must read clearly in the art.
- The deck is busy, with 4 doors and 4 terminals.

## Option D: THE RING

**Shape:** a square hall, 1800 x 1200, round a glass-walled indoor garden (800 x 440: trees, a koi pond) that can't be walked into. The floor is a loop with no dead ends.
- BRIEFING on the north wall.
- HALL OF HEROES and QUARTERS on the west wall.
- C.O. OFFICE and HANGAR on the east wall.
- In the south rim: the MAIN ENTRANCE threshold and taped thresholds.

**Zones:**
- North: ops terminals, the side-on ready benches (4), and two 4-seat garden benches on the glass's north side facing south.
- West: a lounge of facing sofas (6), the WARDROBE, and a south-west sofa corner (4).
- East: GAMES (2 tables, 6) and the PEEPMASTER.
- South: the arrival plaza and the JUKEBOX island.

**Navigation:**
- Arrival to the briefing goes round the garden: 10.5 s.
- Kurenai's walk is 6.3 s along the north side.
- The loop is an ideal idle stroll for NPCs.

**For:** the calmest centrepiece, a natural sound bed, and a clear job for each side.

**Against:**
- The centre can't be crossed, and the camera can't see across it.
- It needs the most new art (a glass wall kit, the garden).
- At 28 seats it is 4 short.

## Recommendation

**Option C (OPS DECK + COMMONS).** It fits the brief and both new rules best:
- the shortest, most even walks;
- every seat in the worst case;
- the sortie flow (board, ready bench, briefing, hangar) on one visible line;
- Kurenai's walk in view;
- nothing important by the south rim;
- the cheapest top-down art.

The room is a plain rectangle, so collision and walk tests are simplest, with no navigation machinery.

If the Developer wants a stronger centre, the best hybrid is **C with A's heart**: a small planter well with a half-ring bench in C's plaza. It would replace the jukebox island, with the jukebox moving side-on onto the west wall. That gives the room a landmark without the octagon's diagonal walls.

Runner-up: **A**. B is not recommended. D is the mood pick if calm matters more than walking time.

## What each option changes on the gameplay-critical list (`docs/lounge_floorplan.md`)

All four options change the same things. Only the numbers and the shape differ.

| Item | Change (all options) | Option-specific |
|---|---|---|
| **Seats** (`MAPS["lounge"]["seats"]`) | New seat list:<br>• the Zero wing on the ready benches (renumbered to 0-2 in the build);<br>• `LoungeRoster.SEATS` re-picked;<br>• `ZERO_SEATS` points at the ready bench;<br>• `LoungeCast` hub seats and `out` walk points re-picked;<br>• `lounge_lobby_test.gd`'s "roster pilot on seat 29" assert changes.<br>`LoungeSeats` logic and `BRIEF_SEATS` are untouched. | A: half-ring diagonal seats. A/B/D: add a bench for the worst case. |
| **Area codes / NET_PROTOCOL** | • `AREAS` gets "quarters" back (plus "rec" / "bath" / "classroom" only if built).<br>• The lobby coordinates move: NET_PROTOCOL 43 -> **44**.<br>• The seat values 1000+ / 1100+, the -10 dance seats and the `proj`, `pl_*`, `dnpc` messages go quiet until their rooms return.<br>• `bb_*` carries on at the card tables. | none |
| **Captain Kurenai's route** | `lounge_captain.gd` TO_BRIEF "lounge" leg: a new polyline from the C.O. door to the briefing door (pink on each sheet; the "office" and "briefing" legs are unchanged). | A 1031 px, B 344, C 426, D 941 |
| **Quarters / bedrooms** | The quarters corridor returns as its own area behind the QUARTERS door. The claim, occupied and sealed prompts move from `LoungeLobby.bed_at` into that map, and the bedroom's return door lands there. | none |
| **Jukebox** | Kept in every option (as an island in A/C/D, on the north wall in B). | none |
| **bug_note.gd** | Same prop names (`tsf_console, watch_console, wardrobe_prop, jukebox, cards_prop, peepmaster`), new places. | none |
| **LoungeLobby v2 machinery** | `lobby_v2.json`'s zones, camera regions and JUMP links retire. A new per-room layout JSON (art + collision from one source, see Walkability) feeds a plain `MAPS["lounge"]`. `LoungeFixtures`, `DanceFloor`, `PoolGame` and `LectureProjector` stay in the repo, unplaced. | A: the octagon is a polygon or stacked rects. D: the ring is 4 walk rects round the hole, so LoungeWalk legs must route round it. |
| **Doors and thresholds** | `LoungeDoor` FRONT doors stay on north walls; SIDE doors (east / west) need top-down art. South exits become THRESHOLDS (a new kind: a floor mark, triggered on step, no leaf). The hangar stairs become a door. | B: the main entrance is a side door (west end). |
| **Interaction + camera** | The E prompt floats over the target, with highlighting, any side, 80 px radius (not facing-based). The camera gets look-ahead, and its bottom limit sits below the south rim. | none |
| **BETA-BASH** | "Sit at the mess table" becomes "sit at a card table". Two tables means two games at once. | none |
| **Tests and tools** | Rewrite `lounge_lobby_test.gd` as the walk test above.<br>Also update: `tools/lobby_mp_test.sh`, `lounge.gd`'s hub tests (board, archive, seats, door walks, `SEAT_VIEWS`) and `lounge_prof.gd` PHASES.<br>`dance_mp_test.sh` and `pool_test.sh` park with the rec room. | none |
| **Text** | `reward_strip.gd`: "in the barracks" becomes "in the lounge, by the quarters door". | none |
| **Not affected** | Story beats, the briefing-room flow (Tachibana / Kuze, newcomers), the Hall of Heroes, the hangar and TSF terminal, ARCHIVE lore, MISSION WATCH. | none |

## Asset list (Phase 2: every new top-down prop and tile, in `hub.png`'s style)

**The rule:** every image is strictly top-down (looking down, with north wall faces showing as in `hub.png`), in hub.png's palette and pixel scale. Give the generator `hub.png` as the style reference, and check each result's perspective before using it. No isometric or 3/4 views. South walls are rims, so no south wall faces are needed at all.

### Needed by every option
- **Floor and walls:**
  - the lobby floor tile (plus a worn variant);
  - painted zone lines;
  - 2 rugs;
  - a wall kit: north wall face, east/west side bands, inner and outer corners, a wall cap;
  - the **south rim** piece and its corners;
  - wall lamps and vents.
- **Exits:**
  - a top-down sliding blast door for north walls and one for east/west walls (open/closed halves for LoungeDoor, status lamp);
  - a heavy HANGAR door;
  - a sealed-door variant;
  - an **open threshold** floor mark (the main entrance's is wider, with a crest), and a **taped-off threshold**.
- **Seating:**
  - a 3-seat sofa facing south, east and west (3 sprites; no north-facing needed);
  - an armchair (3 facings);
  - a coffee table;
  - 2-, 3- and 4-seat benches (south / east / west);
  - a square card table, and its chair in 3 facings;
  - the BETA-BASH card spread.
- **"Fronts" overlays** drawn over sitters: sofa and armchair arms for the side facings, and the card table top over laps.
- **Terminals:**
  - MISSION BOARD wall map + console desk;
  - MISSION WATCH nook;
  - ARCHIVE desk + shelf + CRT;
  - WARDROBE locker (side-on);
  - PEEPMASTER (side-on, redrawn);
  - JUKEBOX as a free-standing island, front to the south;
  - RECRUIT terminal (later);
  - 3 plant kinds;
  - a floor lamp.
- **The prompt:** a floating E-prompt highlight / outline treatment for props.
- **The separate rooms, redrawn to match**, each keeping its walk rects, with south walls as rims and south exits as thresholds:
  - `briefing.png` (+ `brief_chair.png`);
  - `office.png` (+ `office_fronts.png`);
  - `hangar.png`;
  - `hall.png` (+ plaque and bare-wall pieces);
  - `quarters.png` (the corridor: 8 bedroom doors and nameplates, benches);
  - `bedroom.png`.

  Their current lobby doors are on their south walls, so they become thresholds too.
- **Chibi animations** (the Developer's "maybe"):
  - sitting facing south, east and west, with sofa (sunk in) and bench/chair (upright) variants;
  - cards in hand at a table;
  - idle turns;
  - optionally 8-way facing.

### Per option, on top of that
- **A:**
  - 4 diagonal chamfer runs (the two north ones as wall faces, the two south ones as rims);
  - the planter well with a skylight pool;
  - a half-ring bench;
  - octagon floor edging.
- **B:**
  - a long-hall floor with aisle marks;
  - end-wall door pieces (side-on main entrance and hangar);
  - the ARCHIVE as an island;
  - extra bench lengths.
- **C:**
  - deck plate floor;
  - the step edge (shadow line);
  - rail segments with posts and planter ends;
  - a warm commons floor;
  - a bench backed onto the rail.
- **D:**
  - a top-down glass wall kit (4 runs, 4 corners);
  - the courtyard garden (trees from above, koi pond, gravel, stone lantern);
  - garden lighting.

## Parked extras: optional separate rooms later

Any sealed or taped door can take one of these, as its own instance; the old scripts are still in the repo:
- **REC ROOM:**
  - pool (`PoolGame`, 8-ball 1v1 / 2v2, bots);
  - darts;
  - TV + couch;
  - the STAR GUARDIAN '86 arcade;
  - the dance floor (`DanceFloor`).
- **BATH BLOCK:**
  - showers, stalls, basins + mirror, a soaking tub (seat values 1000+ / 1100+);
  - it could equally hang off the quarters corridor's west door.
- **CLASSROOM:** the old lecture hall (15 desks, lectern + big screen, 3 lore terminals).
- **KITCHEN / MESS:** kitchen run + breakfast bar. It could share the rec room.

## Open questions for the Developer

1. Which option, or the hybrid (C with A's planter well in the plaza)?
2. **Size:** about 3.5-4 camera screens in every option, with the camera following you. Is that right, or should it be smaller and denser?
3. **BETA-BASH:** two card tables (two games at once), or one?
4. **Main entrance:**
   - arrivals only (new pilots, the recruit bus cutscene), or can players walk out (an exterior or bus-stop scene)?
   - Do pilots back from a sortie walk in from the hangar door, or appear at their seat as now?
5. Is the HANGAR as a normal door OK? Are the other rooms' lobby doors OK as south thresholds inside those rooms?
6. **HALL OF HEROES:** next to ops, so you pass the names before a sortie (C), or on the quiet side?
7. **Later rooms:** which first (rec room, bath block, classroom, kitchen), or none for now? Should the bath block hang off the quarters corridor instead?
8. **WARDROBE:** in the lobby by the quarters door (as drawn), in the quarters corridor, or both?
9. **Chibi sitting:**
   - south and side facings only, or also diagonals (A's half ring)?
   - Sitting variants (sunk into a sofa, upright, cards in hand)?
10. **Camera look-ahead:** how strong? (Proposed: about 60-90 px, eased.)
11. Is NET_PROTOCOL 44 acceptable? It refuses older peers.
