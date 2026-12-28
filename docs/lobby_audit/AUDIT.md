# The base audit (2026-11-30)

The Developer 2026-11-30: "all the clipping fixing ... everything needs checking for it, and all the assets and textures
need checking and probably redoing ... crap wall pipe texture, the TSF gantry doesnt size the TSF properly, a lot of
models made in meshy are blurry and mushy and not even 90 degreed".

Nothing was changed by the audit. What was checked, and how:

- **Clipping**: every drawn surface of the whole base (1,466 meshes, decals, signs and labels; 21 rooms) cut into flat
  patches and every pair compared (`scripts/iso_audit.gd`, `--iso-audit=<out.json>`; raw list `zfight.json`).
- **Models**: all 57 props and 26 kit pieces measured in Blender (`tools/iso/prop_audit.py`; `props/props.json`,
  pictures `props/`, sheets `props_sheet_1..5.png`, worst texture first).
- **Rooms**: 15 overviews (`rooms/`) and 63 close-ups (`close/`), looked over by three helpers; I checked the hangar,
  office, washroom and lobby ones myself. The helpers saw stills, so flicker itself was judged from the geometry.

## 1. Clipping

### A. Certain (two surfaces in exactly the same plane)

| What | Where | Size |
|---|---|---|
| Floor slabs laid twice over each other | bedhall 23 m², wing1 18 m², wing2 18 m², lobby 11.5 m², classroom 11.5 m², hangar_way 9 m², washroom 7 m², entrance 4.6 m² | 104 m² in all |
| Two doors in one doorway (the lobby's and the entrance's, leaves and frames) | lobby / entrance | 2.9 m² each layer |
| Two doorways' threshold strips in one place | lobby / entrance | 0.7 m² |
| Wall decal over wall decal (all wall decals sit at the same 12 mm) | hangar: floodlight over shutter, floodlight over the "03" | 1.3 m² |
| Four see-through quads stacked on each other 4.3 m up (a lamp's glow, by the look) | hangar | 0.2 m² each |
| Rails into columns, rail into rail | hangar | 1.6 m² |
| Wall ends and corner posts sharing a face where two rooms meet | lobby/classroom (1.2 m²), bedrooms 1-8 pairs, classroom/office, lobby/entrance, wings/bedrooms, washroom/rec, briefing/ready, briefing+ready/bedhall | 26 places, 0.04-1.2 m² each |
| Two floor labels in one place ("LOBBY" and "QUARTERS WING") | bedhall | 0.04 m² |

The floor slabs are the big one. Where the room has its own floor skin (lobby, entrance, corridors, classroom) both
layers draw the same picture, so it shows only as the faint doubled grid lines the helpers noticed; in the washroom the
two layers are tinted differently and fight outright.

### B. Likely (1 to 5 mm apart, far ortho camera)

- Floor decals are stacked at 5, 6, 7, 8 or 9 mm by the order they were added, so any two that overlap are 1 mm apart or
  level: the hangar's chevrons (pink speckle, seen in `close/hangar_6.png`), hazard tape, oil, cables; the stains and
  scuffs in the briefing room, ready room and rec.
- The floor emblem (lobby, briefing room) 4 mm over the floor; the briefing room's floor lines 3 mm.
- Each door sign's board and its lettered face 5 mm apart: every door sign of the base (24).
- Wall on wall 4 mm apart at room joins (the earlier 4 and 6 mm nudges): wing1, wing2, ready, lobby, hangar, briefing.

### C. Not clipping but reads as it

- Floor labels printed over each other: "LOBBY" over "QUARTERS WING 2" and over "QUARTERS WING 1" (bedhall),
  "WASHROOM" over "QUARTERS 06" (wing2).
- "READY ROOM" stencil cut to "ADY ROOM" by the floor's edge (hangar_way).
- Corridor floor labels showing through an open door and past the washroom's east wall.
- A black half-disc on the soak tub's water (washroom).
- The pale glow blobs on the lobby floor beside the emblem and arrows.
- The TSF's own plates overlap each other all over (28 m² under 1.5 mm): the mission model, not the base's.

## 2. The TSF and its gantry

| | wide | deep | tall |
|---|---|---|---|
| TSF as stood in the bay (scale 0.42) | 5.7 m | 7.5 m | 7.7 m |
| Gantry | 8.3 m | 2.9 m | 7.5 m |

The gantry is shorter than the machine and under half its depth, so the legs, hips and jump units pass through the
towers and nothing reaches the chest or head. Its texture is 11 px a metre against the walls' 77-105: the "camouflage
noise". One foot block shows loose in front of the tower base. It needs building for this machine, not scaling.

## 3. Textures

- **Wall pipes** (`decor/pipes.png`, `pipes_tall.png`): flat stickers with a pink outline and a hard top edge; the
  hangar_way one pokes past the wall top. Redo as modelled pipes.
- Same sticker look, lesser: hazard plaque, vents, the hangar's radar panel and floodlights.
- Hangar floor: the tyre-arc and splat stamp repeats every 2 m, plainly.
- Corridor walls (bedhall, wings): vertical banding at each 1 m piece.
- Classroom wall screen: a blurred still beside crisp pixel art.
- Oil / stain decals: smooth blots on a pixel floor.
- Shower partitions: untextured flat slabs; their shadows stair-step.
- South / east rims in the wings read as pale glass and stop abruptly.

## 4. Models

Every Meshy prop has a 256 x 256 texture whatever its size, so the bigger the prop the blurrier: the kit's walls and
floors are 105-126 px a metre, the props 27-100. And none is truly square: on a hard-surface model the flat faces should
wander under 2 degrees; the best Meshy prop here is 3, most are 4 to 8.

**Replace first (large, blurry, in plain view):**

| Prop | Room | px/m | wander | Note |
|---|---|---|---|---|
| gantry | hangar | 11 | 8.3° | see above |
| toilets | washroom | 27 | 3.7° | three dark smeared boxes, 3.3 m long |
| lockers | washroom, ready | 31 | 3.4° | blurry doors, soft edges |
| forklift | hangar | 33 | 8.1° | smeared paint |
| simpod x3 | hangar | 37 | 10.5° | lumpy shells |
| hangar_machine | hangar | 39 | 7.2° | |
| soak_tub | washroom | 40 | 3.9° | garish orange, smeared planks |
| terminal_desk | hangar | 42 | 5.4° | mushy monitors and chair |
| clutter_a / clutter_b | hangar | 51 / 45 | 6.8° / 6.5° | |
| lsofa | rec | 48 | 8.1° | a brown lump |
| whiteboard | classroom | 49 | 3.6° | muddy board face |
| workbench | hangar | 49 | 4.8° | |
| sideboard | office | 50 | 4.5° | |
| pool_table, pingpong | rec | 52 / 59 | 4.2° / 3.3° | mottled felt, bent legs |
| bookshelf | office, classroom, rec | 55 | 5.5° | |
| basins, watch_console, crt_desk, office_console, toolchest, hangar_terminal | | 60-63 | 3.9-7.4° | |

**Second batch (smaller, 70-100 px/m, still wobbly):** cabinets (the filing cabinets' beige neighbour: 73 px/m, 3.3°),
arcade, drums, crates, class_computer, class_desk, square_table, bench, lectern, tv, office_desk, coffee_table,
watercooler, armchair, plant, candle_table, statue (flat mustard, 30,000 triangles), ops_board.

**Small things, fine at their size or soft by nature:** chairs (chair, class_chair, mess_chair, office_chair), bin,
extinguisher, flags, shower heads, jukebox, peepmaster.

**Already clean (box-built, 0° wander):** archive (the tall filing cabinets), every kit wall, floor, door, screen,
column, rail. The bedroom set (bed, desk, wardrobe, shelf, cardbox) is Meshy-shaped too (3-7°) but carries 2048 px
textures, so it reads crisp; cardbox has faces doubled 0.1-1.5 mm apart.

Off the grid as placed: the forklift, a crate stack and the briefing chairs sit a few degrees round (some by design);
the three sim pods are each turned differently.

## 5. Order of repair suggested

1. Clipping A and B in one pass: de-duplicate the floor slabs; one door per doorway; give decals their own stacking
   order with real gaps; fix room joins by trimming the shared wall ends instead of nudging them.
2. Gantry rebuilt to the TSF; wall pipes modelled.
3. The "replace first" props, a room at a time, built square in Blender at the kit's texel density, renders shown first.
4. The second batch; the lesser textures.

## 6. What was done (2026-11-30, the same day)

The Developer: "complete your 1-5 checklist". Pictures: `after/`, `close2/` (every room again), `ap/` (the new props).

- **Clipping**: surfaces in one plane 212 pairs / 117 m² -> 0 (the last six were the TSF's damage smoke and spark
  quads, hidden unless it's hurt: the audit now leaves hidden things out). What's left within 3 mm is the 3 mm wall
  tiers themselves. Done at the builder (`IsoRoom._unclip`, the decals' layers, `hide_door`, the floor stencils), so a new
  room gets it too. Check any time: `--iso-audit=<json>` then `python tools/iso/zfight_report.py <json>`.
- **The gantry**: rebuilt to the machine (`ap_gantry`: 8.3 m, towers 3.4 m either side, three decks, arms that stop
  short of the hull, a bridge over the head).
- **The wall pipes**: modelled (`ap_pipes`, `ap_pipes_tall`, `ap_pipes_run`) in place of the stickers.
- **The props**: 50 authored square at 112 px a metre (`tools/blender/authored_props.py`, textures
  `tools/iso/authored_tex.py`; flat faces wander 0.0° where the Meshy ones wandered 3-10°). The PROPS style "authored"
  is the default; "toon" and "classic" are still in the TAB menu. Layout changes a name can't make:
  `tools/iso/authored_swap.py`.
- **Lesser textures** (`tools/iso/texture_fixes.py`): oil / stain / scuffs hard-edged, the hangar floor's slabs turned
  at random, the corridors' banding eased.
- **The Hall of Heroes**: built and joined north of the hangar corridor (`tools/iso/rooms.py heroes()`,
  `tools/iso/heroes_join.py`).
- **The soak tub** taken out of the washroom (the Developer: "lose the onsen for now").

Left as they were, on purpose: the statue, the jukebox and the PEEPMASTER (shaped pieces a box can't make; the last two
crisp enough), the bedroom set (2048 px textures, reads sharp), the hazard plaque / vents / radar stickers (flat signs),
the classroom screen's film, the lobby's light pools, the wings' pale rims.

Moving checks the same day: `--life-test` (pilots at the vending machine, stalls, showers, darts, arcade, sofa, pool:
no errors, shots in `life/`), the nav test (77 chairs stood up from, 0 routes through anything), `--hall-test` 8 of 8 in
the base, a seated briefing view. Not done: a walk-round by hand, and nothing is in the Play copy.

Before and after, a room a picture: `before_after/` (`tools/iso/before_after.py`). Looked over with GPT prop by prop for
the office and the rec room: four pieces kept as they were (`data/iso_rooms/prop_keep.json`: the padded swivel chair,
the armchairs, the water cooler, the CRT television: the box-built ones read as placeholders), and the new ones given
back what they lacked: the sofa its cushions, the pool table its rack, cue ball and cue, the card table its hands and
chips, the ping-pong table paddles and a ball, the plants more leaf, the red colour its crest, the desks their clutter.

## 7. The Meshy set (2026-11-30, late)

The Developer, shown the code-built props: "any asset you replaced needed an equivalent high quality model from meshy
not just code ... you can send your code models to GPT for refinement, then to meshy or tripo"; "the plant pots were
fine, the flags were fine"; "lose the arcade machine from the lounge".

- The chain (each step a tool, rerunnable a prop at a time): `tools/iso/hq_block_render.py` (the code model as a
  block-out) -> `tools/iso/hq_concepts.py` (GPT redraws it as a finished prop: `docs/art/iso_style/props_hq/`) ->
  `tools/gpt-room/hq_props.mjs` (Meshy, `models-inbox/hq-<prop>.glb`) -> `tools/blender/hq_props.py` (squared, faced,
  sized to the code model's box, texture at 140 px a metre) -> `assets/iso/props/hq_<prop>.glb`, which the game takes
  first.
- 40 props done this way (sheets: `hq/sheet_1.png`, `hq/sheet_2.png`). All sit on the axes (turned under 1 degree to
  get there, the round drums aside); flat faces wander 2-6 degrees (the old set 3-10; the code set 0), textures 140 px
  a metre and up (the old set 27-100).
- The gantry is Meshy's too. I first set it aside as too slight to fit; measured, it clears the machine (towers
  3.17 m from the centre line against the machine's 3.16, the bridge 0.10 m over its head), so it is in. Only the tall
  hangar pipes and the ceiling pipe run stay code-built (the 2.7 m pipes are Meshy's).
- Kept as they always were (`data/iso_rooms/prop_keep.json`): plant, flag, flag_red, office_chair, armchair,
  watercooler, tv; plus the statue, jukebox, PEEPMASTER and the bedroom set, never replaced. The arcade machine is out
  of the rec room, the soak tub out of the washroom.
- With the set in: clipping audit 0 pairs; nav test 77 chairs, 0 routes through anything; `--life-test` and
  `--hall-test` clean; quick check PASS.

The walk-round (`--iso-audit=walk:<dir>`, pictures in `walk/`): she is walked by the lobby's own routes to every room,
each step tried against the floor and the furniture as her own walking is. 16 rooms reached on foot over 415 m; the six
not reached are other pilots' quarters, locked to her. 58 single steps were refused on the way (a route's corner
grazing a footprint or a door frame: her own walking slides past those).

## 8. The Developer's verdict (2026-11-30, last)

Shown each room before and after: "before is better in most cases, exceptions are the TSF gantry, kurenais filing
cabinet, and keep the removal of the onsen and the arcade machine."

So, as the base now stands (`data/iso_rooms/prop_keep.json`): every replaced prop is back to its earlier model (45 of
them) but two: the gantry (Meshy's, fitted to the TSF) and the office's filing cabinets (`cabinets`). The soak tub and
the arcade machine stay out. The forklift is turned as it was. Kept from the remodel because they aren't props: the
clipping fixes, the Hall of Heroes, the modelled wall pipes (they replaced stickers, not a model), the floor labels,
the hard-edged oil / stain decals, the hangar floor's turned slabs. The code-built and Meshy sets stay in
`assets/iso/props` (ap_*, hq_*), unused but for those two: a prop comes back by taking its name out of the list.
