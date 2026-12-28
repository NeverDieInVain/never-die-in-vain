# REFUGEE (NEW): the Minato boats, design draft

Status: DRAFT for the Developer's approval (2026-11-02). Nothing built yet.
Read docs/MISSION_RULES.md first. Every behaviour below uses the shared systems (line_posts, Evac, EvacPressure,
HeavyLaser, LaserNet, OtherWing, Allies); nothing is a per-mission copy.

2026-11-03: the old REFUGEE EXTRACTION (refugee_evac) is OBSOLETE, off the board (--mission=refugee_evac still flies it);
this one is REFUGEE EXTRACTION now. Like LASERJAGD it has NO board grade: the leader's prime rolls it from the flight's
experience (sortie.json "grade_roll", LASERJAGD's table; scripts/sortie_grade.gd) and the rolls and grade stay hidden.

## Shape
One map: **coast**. One town: **Minato**, the port, at [5000,-3150]. Sea to the north.
Start: the **western FARP** [-5600,3100], about 12 km out. The wings are SHIDEN (flight 2, AI, OtherWing) and the
player's wing.

| # | Phase | Length | What happens |
|---|---|---|---|
| 0 | Scramble | ~20 s | At the FARP. CP: Minato's line has broken and the town is still full. Go now. |
| 1 | Dash | ~90-120 s | NOE at full boost to Minato. The sirens fade in from about 3 km out. The radio is chaos: EV control, MPs, army armour, panicked civilian cross-talk. Columns of smoke. The first cars stream the other way along the coast road. |
| 2 | Positions | ~30 s | **THE PERIMETER** (the Developer 2026-11-02): a HASTY line all round Minato's land side, no trenches (a civilian town, never defended: sandbagged gun pits, tanks and IFVs), 650 m out (never the sea side). Each wave comes at a **random bearing** on it, and the flight's post follows the wave pressing hardest round the ring (the "@front" point, WaveDirector "ring"). SHIDEN (later) takes the wave nearest its half. A tank and an IFV sit behind each of its five sections, and an MP checkpoint stands at the head of the quay. |
| 3 | Waves and lulls | ~8-10 min | Waves alternate with lulls (below). The ships load one at a time. |
| 4 | Last boat | — | The last ship sails; the army falls back to the quay. The wings cover it out to SEA_OUT. |
| 5 | RTB | — | The usual way home. |

### Waves (Phase 3)
Small at first, growing each time. MISSION_RULES 3: pressure comes from the small classes, with a fair tell for
every arrival.
1. **W1-W2:** Soldier-class and Tank-class only. Easy, so the town's chaos is the focus.
2. **W3:** Grapplers appear (a few).
3. **W4 and on:** 2-5 Destroyers per wave as normal, plus everything above in bigger numbers.

**Leakers eat people.** Anything past the posts goes for the crowds (Evac already makes crowds BETA targets). Kills
are positional screams; the wails bed swells with the recent dead. The Developer wants this graphic: **new
screams and a gore pass** (blood bursts and remains on the ground where a crowd is hit; the old one said "no gore").

**Lulls** (EvacPressure lulls, about 30-45 s): the down beats. The camera stays on the player, but the radio and the
town carry it: EV control and MPs bark loading orders, a ship calls full and casts off, the next pulls in to the
quay, there are civilian voices, the army regroups and the wing rearms at canisters by the quay
(MISSION_RULES 4.4).

### Ships
**Why boats:** the briefing says it plainly. The BETA have cut the roads out of Minato, so the sea is the only way out
(the Developer 2026-11-02). It's a fact line and the CIVILIANS param now; a voiced Kuze line comes with the voice pass.

Loading is **one at a time** at the quay: a ship fills, calls full, sails the existing route north, and the next
comes alongside (4-5 ships in all, so a sunk ship really costs people). Every ship in the bay or still sailing out
is a Heavy Laser target.

### Atmosphere (all shared and data-driven)
- **The siren bed** is town-wide and never stops until the last boat.
- **The crowd panic bed**, plus one-shot screams and shouts.
- **MP barks (NEW voice set, about 30-40 lines):** "Women and children to the quay!", "Keep moving, don't stop
  for bags!", "Back! Get back behind the line!". High-stress acting (voice-acting rule).
- **Civilian chatter (NEW, about 20 short lines):** "Where's my son?!", "The boat's full, they're closing it!"
- **Army presence:** Allies' tank platoons and mechanised infantry on both sides, firing, calling contacts,
  dying. More of them, and louder on the radio, than the old mission.
- **Fleeing cars (NEW, shared vehicle traffic):** civilian cars and trucks race out along the coast road and the
  inland road in Phase 1 and after each wave. Most are caught. A destroyed car kills everyone aboard (Evac already
  counts vehicle deaths). Some do get out, counted as OUT in the ledger.

## Rolls (independent, drawn at the sortie's start)
Grades D/C/B/A/S, rolled and hidden (never picked on the board, never shown). Odds are a first guess, to tune after
playtests. Never toward easy (difficulty philosophy).

| Roll | D | C | B | A | S |
|---|---|---|---|---|---|
| **Destroyer wall**: none / one / two | 100/0/0 | 75/25/0 | 50/50/0 | 30/60/10 | 15/60/25 |
| **Fort-class** | 0 | 5 | 15 | 30 | 45 |
| **Laser-class** (ceiling) | 0 | 20 | 45 | 70 | 90 |
| **Heavy Laser** | 0 | 0 | 10 | 25 | 40 |

**Two walls: approved by the Developer (2026-11-02), if spaced out, never two at once.** The second wall can't be called
until the first is beaten or broken through, and it comes at least 3 minutes after the first arrived. It hits the
other side of town from the first. MISSION_RULES 3.1 has this as a named exception.

### A. Destroyer wall (set piece) - BUILT 2026-11-03 (WaveDirector set pieces 'n', sub-roll 'walls'; first at 150 s into the hold)
- **Tell:** CP calls seismic contact about 60 s ahead. A dust wall shows on the horizon, and the HUD marks the axis.
- **About 12-18 Destroyers** in a line, charging one side (never during a lull). If they reach the town, they level
  houses and the people in them (EvacPressure's destroyer event already does this).
- **Answer:** a wing leader announces they're taking it on and breaks their wing off to meet it head on. The other
  wing spreads thin over both sides, so the leak goes up. Artillery (FD) fires on it during the approach, so it
  arrives thinned and doesn't wipe the town on its own.
- **Balance:** a wall is beatable by 4 TSFs that commit. Ignoring it costs a big slice of the town, not instant
  failure.

### B. Fort-class - BUILT 2026-11-03 (strains 'fort' for refugee_v2; FortClass THE MARCH, story 'fort_go'; Evac crushes crowds within 75 m, stops the gangways)
It walks in from inland, slow and visible from a long way off, at the head of a wave. It drives into the town
unless 4 TSFs bring it down. Fort-class itself already exists (fort_class.gd); this roll only places and paces it.

### C. Laser-class: the falling ceiling (NEW mechanic) - BUILT 2026-11-03 (sub-roll 'lz', formation 'roll', cue 'rolled', story 'ceiling_fall'; ships not lased yet)
- **Mid-mission**, CP warns that Laser-class groups have come ashore. Each group is revealed when it fires
  (MISSION_RULES 1b).
- The ceiling starts at the ops ceiling (100 m) and **lowers as the groups close on the town**, down to about 30 m.
  It's computed from the groups' real distance, not a timer, so it lives in LaserNet's ops ceiling for every mission.
- Ships at sea are in reach too: a lowered ceiling over the bay means a ship can be lased (lighter damage than the
  Heavy Laser).

### D. Heavy Laser (the "oh no" roll) - BUILT 2026-11-03 (strains heavy at the headland's seaward slope [10800,-6000]; heavy_ship 45 s / 3 hits; story hl_hunt: Taka-1 takes the flight via "@front"; SHIDEN volunteering waits for the second flight)
- It stands far off (**6-10 km**, on high ground with a line to the bay), guarded by a **Fort-class** and an escort.
- After about 100 s of loading it begins on the ships: a 12 s charge, then **about 45 s between shots** (the
  Developer 2026-11-02: time for the players to save the ship). It takes **3 hits** to sink a loaded ship (now 1),
  so a ship lasts about 2 minutes once targeted. That's the window to kill the Heavy Laser or spoil its charge.
  The ShipMark machinery exists (heavy_laser.gd). The 45 s cooldown and 3 hits become per-mission settings, so other
  missions keep COOL_SHIP 160 s and 1 hit unless asked.
- **The decision:** CP calls it out. One wing must go: a long NOE run under its reach, then the Fort and the escort,
  then back. Meanwhile the town has one wing.
  - The player's wing lead decides by radio order (GO / STAY).
  - If the player stays, SHIDEN's lead volunteers after a beat and goes (they may die).
- **If the Heavy Laser and the wall roll together,** both wings are pulled. That's the S-grade nightmare, and meant.

## New work (vs reuse)
| New | Reuses |
|---|---|
| Mission template + gen script (refugee_v2) | SortieGen / StorySortie |
| Sequential ship loading | Evac's ships, SEA_BOARD, the sail route |
| SHIDEN as a town-side hold flight + "go hunt X" phase | OtherWing (adds HOLD and HUNT phases, shared) |
| Destroyer-wall set piece + wing-leader commit | Swarm groups, EvacPressure destroyer event |
| Falling ceiling by Laser-class distance | LaserNet ops ceiling (shared) |
| Heavy Laser 3-hit sink + GO/STAY order | HeavyLaser ShipMark, strain placement |
| Fleeing civilian cars | Evac vehicles and ledger |
| MP barks + civilian chatter voice sets; more screams; gore pass | radio_lines_refugee, rf_scream_*, wails |
| Army platoons on both lines | Allies, line_posts |

## Build order (show after each step)
1. Skeleton: FARP → dash → posts → three waves → one ship → RTB, with no rolls.
2. Sequential ships + lulls + the ledger.
3. Atmosphere: sirens, beds, MPs, civilians, the army, cars.
4. Waves ramp: grapplers, Destroyers.
5. Rolls, one at a time: wall → Fort → falling ceiling → Heavy Laser + GO/STAY.
6. Gore / screams pass. - BUILT 2026-11-03 (EvacPressure THE CIVILIAN GORE at every death, human red from Game.gore; 6 new screams + 4 panics, 8 voices, 1.8 s gap)
