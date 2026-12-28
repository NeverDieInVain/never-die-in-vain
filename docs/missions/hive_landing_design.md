# OPERATION: BEACHHEAD (working title), the naval Hive landing, design draft

Status: BUILT 2026-11-03 (phase 1, all stages; text-only lines; the deck launch by scripts/carrier_start.gd + scripts/zone_fleet.gd). Phase 2, the Hive assault proper through the drift mouth, is not built. Read docs/MISSION_RULES.md first. The map is THE HIVE (COAST)
(data/zones/hive_naval.json). Shared systems only: the route authority (FlightRoute, the lead's "plan"), the wave
director (WaveDirector), line posts (LinePosts), Allies, Defences, HeavyLaser / LaserNet, the carrier's launch
(CarrierLaunch), the fleet's guns (Bombardment). Nothing per-mission.

## What it's about (the briefing)
A Hive stands 8 km inland from a bare, scraped coast. The fleet is offshore: the TSF carrier and the battleships.
Tonight's job isn't the Hive. It is the ground the attack on the Hive will need.

- The flight launches off the carrier's deck at dawn, crosses the water NOE under the battleships' shells, and goes
  in over the strand.
- **Secure the beachhead.** The bluff top above the strand (the staging ground) has to be cleared and held, so the
  landing force (tanks, IFVs, artillery) can come ashore and dig in behind the flight.
- **Hold it** while the landing craft run in and the guns are set up, against what the Hive sends down the plain.
- When the beachhead's line is up and the army holds it, the flight goes back to the carrier.
- In-world framing (1998): the first foothold for a later assault on the Hive. Nobody says how the Hive itself will
  be taken. "Even the nukes barely dented it" is fine; no G-bombs, ever.

## Phases
| # | Phase | What happens |
|---|---|---|
| 0 | Briefing | Col. Kuze (and the fleet's ops officer, later): the Hive, the coast, the beachhead, why it matters. |
| 1 | The launch | On the carrier's deck: the elevator, the pad, lift-off, the wing forms up over the bow (CarrierLaunch). Step 1 starts the flight just off the carrier instead. |
| 2 | The run in | NOE over the water, ~5 km, the battleships firing over the flight at the bluff (Bombardment). Laser-class on the plain reach the water: stay low. |
| 3 | Clear the bluff | BETA already on the bluff top and the strand: kill them, the landing's craft are coming. |
| 4 | Hold the beachhead | The landing force comes ashore in waves (Allies driving up off the strand); waves from the Hive down the plain (WaveDirector, ramp); the flight on line posts along the beachhead's line. |
| 5 | Back to the carrier | The army holds; the flight flies back out over the water and lands on the deck. |

## Rolls (hidden, like LASERJAGD: the grade rolled from the flight's experience, never shown)
First guesses, to tune after playtests (never toward easy):
- **Laser-class on the plain:** the run in under a low ceiling (the flight hugs the water) or a clear one.
- **The landing goes wrong:** a landing craft hit, the army's first wave thinner; the flight holds longer.
- **Destroyer-class charge** at the beachhead's line (an occasional set piece, MISSION_RULES 3.1).
- **Heavy Laser-class** in reach of the fleet: the battleships or the carrier are targeted; a wing must kill it.

## Build order (show after each step)
1. Skeleton: the briefing (text), the fleet at sea as scenery, the flight starts off the carrier, the run in, clear
   the bluff, hold the beachhead (director waves), back to the carrier. No rolls.
2. The deck launch (CarrierLaunch from the mission start) and the landing back on the deck.
3. The fleet's guns on the bluff (Bombardment), the landing force coming ashore (Allies), the beachhead line built.
4. The rolls, one at a time. 5. Voiced briefing and radio (one-take sessions, the voice script process).

## As built (2026-11-03; the Developer: "launch from the carrier (the elevator up, then off the ship), flight to the shore,
## initial fighting (low laser ceiling), secure a beachhead as tanks and equipment unload, restock / refuel, push to a tunnel
## entrance for phase 2 ... fun, exciting, challenging not frustrating, lots of atmosphere"; GPT's critique folded in)
Generator: tools/sortie/gen_hive_landing.py -> data/sorties/hive_landing/, data/missions/hive_landing.json,
data/radio_lines_landing.json (53 lines, text), Kuze's briefing in data/briefing_lines.json (hl_b_*).

| Stage | Variants (hidden rolls) | What happens |
|---|---|---|
| start | carrier | The deck launch (story carrier_start), the battleships firing on the bluff (cue fleet_fire), the run in on the water: the apron's Laser-class see the water (the low ceiling taught by radio first: "Climb and you're dead"). |
| beach | armour / guns / damaged | CLEAR THE BLUFF (until 12% left), then HOLD THE BEACHHEAD (130 s; 150 s when damaged): three readable sectors (W / C / E) on the line, the landing force ashore in three waves (cue ally_spawn: off the strand, up the bluff), the director's waves down the plain. armour: a third tank platoon; guns: rockets + SPGs; damaged: a landing craft hit, two tanks burning on the strand. |
| supply | drop | THE RESTOCK: the fleet fires 3 canisters onto the bluff top (Resupply's drop, the battery at sea: Laser-class can burn them); open one. |
| push | front / flank / counter | Kill the apron's Laser-class (the army advancing behind); THE CEILING LIFTS: one exhilarating high jump to the gate; TAKE THE DRIFT MOUTH (gate g02); KEEP IT OPEN until the engineers arrive, then HOLD IT 125 s while they mark the way in. front: a Grappler-heavy guard; flank: a Tank-class mass round the west at the army's line mid-push; counter: a thin guard, then the Hive's counterattack. |
| rtb | fleet | Back out to the carrier. |
Sub-roll lz (the grade's chance 15-85 %): a second Laser-class group west on the apron. Weather: clear / overcast / dusk / rain.

Since built (2026-11-03): the landing craft, the distant flights, the backup flights, grade-scaled holds, the Destroyer set
piece, the deck landing, all lines voiced.

## The fleet (2026-11-03; the Developer: "a good naval presence i.e. multiple tsf carriers for all the TSFs, battleships
## firing periodically etc. Heavy laser class firing back at the ships etc")
- Ships (story "fleet", scripts/zone_fleet.gd): our carrier, two more carriers down the coast, four battleships, six
  destroyers (scripts/destroyer.gd). Scenery with their own LODs.
- Guns: the near two battleships shell the bluff on the run in, then follow the push with the cue fleet_aim: the plain
  ahead of the line in the hold, the apron in the Laser-class push (the shells draw their fire: CP says use the
  recharge), the drift mouth's approaches. Check fire inside 380 m of the flight or the landing force. The far two
  shell the other beaches all mission ("far_bombard": flashes and smoke only).
- Under fire (scripts/fleet_damage.gd): every 12-24 s a ship is a Laser-class target (LaserNet.intercept: a real
  Laser-class's beam costs it its recharge; out of every one's reach, the front's cosmetic beam). Hits set fires and
  smoke columns; five gut a ship (blast, list, guns silent), at most one every 150 s, not before 200 s. Our carrier only
  gets two scars.
- The Heavy Laser-class roll (data/sorties/strains.json "hive_landing": B 12 %, A 30 %, S 45 %): on the high ground west
  of the beachhead, firing on the battleships and destroyers 50 s apart; the first hit guts a ship, the second sinks it.
  CP sends the flight for it (st_hl_cp_hl_fleet); StrainWatch marks it. Never our carrier.
- Online: the host decides; Net fx "flt" (NET_PROTOCOL 88). Test scene: BEACHHEAD: THE FLEET UNDER FIRE (TEST).

## The wait on the pads and the A-6s (2026-11-04; the Developer: "right before we launch give a minute or so of tension
## build up for the player, ship guns fires and tries to thin out the herds. TSFs launch and begin assault, A-6 intruders
## emerge from water to assist and secure beach head, other assets unload and setup forward positions")
- The deck (scripts/carrier_start.gd "hold" / "deck"): up on the pads ~13 s in, the flight holds behind the blast
  deflectors until 80 s (each machine its stagger after). Meanwhile, by clock time: the battleships open on the bluff (2 s),
  CP holds them (st_hl_cp_deck_hold), the A-6s go in (14 s, st_hl_cp_deck_a6), 02 and 03 on the Hive, 02's shaking hands
  and 01 steadying her, CP's thirty seconds, 01's "All units, on me" just before the spool. Control at ~87 s. SPACE / G
  skips the wait (the guns and the A-6s still come). FleetDamage keeps CP's "laser fire on the fleet" till after the launch.
- The A-6 Intruder TSA (Type-81 Wadatsumi; data/allies.json "a6", the walker in scripts/allies.gd): allies_later "a6",
  two groups of three (a6_w, a6_e), walk in along the seabed from ~45 m down, break the surface behind the flight as it
  hits the bluff (CP st_hl_cp_a6_up 15 s into the bluff fight), wade out and plant on the strand over the landing craft's
  beaches (st_hl_cp_a6_posts late in the hold).
- The run in: the apron's Laser-class come out at the hand-off (the first cues), again (a no-op) as the bluff fight starts.
  The 2026-11-04 playtest found them never out: their cue sat behind the radio's lines and the beat ended first, so the
  Laser-class push passed at once.

## Playtest round 2 (2026-11-04; the Developer's 13 reports + "pretty good honestly")
- The hangar wait (carrier_start "hangar" 55 s): the BEACH FEED (scripts/beach_feed.gd) on the cockpit's screen, helmet cams on
  the A-6s and drones over the strand; the mouse looks round on the ship (Cockpit.ship_look). Then the elevators, the pads till
  125 s (walk about the port side of the deck meanwhile; back onto your pad by itself), the captain's "launch" (SC). The dread
  (audio/music/radio_static.mp3, NDIV-RadioStatic, since 2026-11-05) under the wait, Burn the Horizon on the run in, played in full, then
  Landfall for TAKE THE BEACH. The elevators travel on the physics tick (the
  cockpit shake). Our carrier never lased while you're aboard.
- The radio: the captain (SC: general quarters, the elevators, the launch), Wadatsumi-1 (W1: dive, surface, swamped ashore), 02's
  fear, 03 and 01 on what's at stake. CP's "lasing the canisters" at most once in 45 s.
- The A-6s go in at 1 s (z 9500 / 9100: surfacing 45-80 s, on the feed), two battalions more on the far beaches (a6_far, sea grey)
  against their own BETA (far_w / far_e). a6_gate walks up from the start and a6_e from the beachhead's hold, both at 8 m/s, to their posts ~1 km behind the gate (their 2.2 km pods reach past it). a6_w digs in by the FOB.
- The beach: bluff 480, strand 260 (Grapplers in both), the director's "beach" waves down the plain while you clear it; no
  sandbag line (the army lands after you).
- Laser-class: the apron 8, the west group (lz) 6, always. The Heavy Laser-class always; a Fort-class (count rolled by grade,
  1-3) out on the push between the apron and the drift mouth.
- The restock only when wanted (supply_check: rounds under 60 % or a tank under 45 %; else supply_skip), and a second check at
  the drift mouth (gate_supply -> gate_restock behind the gate).
- TAKA 5-8: the second element (OtherWing in formation, data/sorties/hive_landing/other_wing.json), up on the starboard pads,
  its station 1.1 km west; the split takes the west Laser-class group. The escort fills the last pads.
- The engineers (the Developer 2026-11-06): their own carriers (data/allies.json "eng"): lf_eng (3, wave 2) come up the plain with the army, lf_eng_2 (2, wave 3) behind it. gate_wait: the flight keeps the mouth open until a carrier is within 90 m of ENG_POST (the panel shows how far off, 7 min at most), and only then does the hold's clock run; the squads get out there. All of lf_eng lost: gate_wait2, the second team comes up and the clock starts again; that lost too: gate_hold3, sappers on foot. Never a mission failure. Test: debug scene beachhead_engineers, --kill-allies=group,group@s.
- The army's and the TSAs' orders to the gate are Allies "go" (all the way there, then hold). "advance" is a bound of 500 m that stops 900 m short.

## How the BETA are spread (MISSION_RULES 3.6: the reference for every mission)

The Developer 2026-11-05: "the dispersed beta layout is exactly what ive been after". A constant low-level threat everywhere,
punctuated by denser packs, never a few big balls. Don't tidy it into fewer, denser groups. It is four layers, all in
`tools/sortie/gen_hive_landing.py` (commit aad38046e) plus one engine multiplier:

1. **The thin layer** (`thin()`): a few very wide ellipses laid over the whole front, about one BETA per 60 m. The bluff
   has 3 cells of 900-1000 x 400-480 m with 120 each. The strand has 2 of 1100 x 320 m with 130 each. Inland (asleep till
   the Heavy Laser-class rise) has 4 of 1300 x 900-1000 m with 60 each.
2. **Denser packs inside it** (`scatter(group, n, box, total, mix, seed, r)`): n packs dropped at seeded random points in a
   box, at least 260 m apart, the total shared out ±40 % each (never under 6). Each pack's ellipse is r x 0.8-1.25.
   - The bluff has 4 packs, 200 BETA in all, r 110 x 85 m.
   - The strand has 3 packs, 160 in all.
   - Inland has 7 packs, 240 in all. They keep 900 m off the line and the bluff, and 450 m off each Heavy Laser-class.
   - The beach's Laser-class are 7 small packs, 100 BETA in all, each with 2-3 Laser-class, r 60 x 45 m, lurking.
   - Every placed formation has `"drift": 0.0`: it stays where it was put until it engages.
3. **The engine's loosening** (`scripts/swarm.gd` `FORM_SPREAD` 1.45): every formation without Laser-class and not a line
   is laid over 1.45 x the ground it asked for.
4. **The live stream** (the generator's `"director"`, `scripts/wave_director.gd`):
   - Small formations of 40 (pool 24, 1 Destroyer-class) come out of the nearest tunnel every 6-11 s, each spread
     420 x 320 m (was 170 x 110: the "loose, not balls" fix). Caps: max_alive 900, max_total 1500.
   - The bursts on top are the waves. A tier's formation is 420 + 60·i by 240 + 30·i m.
   - The Destroyer-class run loose: packs of 6 at 90 x 60 m, re-aimed at the nearest TSF.
   - `roll_on` 2500: a mass left idle goes for the nearest TSF within 2.5 km, so nothing just stands around.

The lead's "engage the nearest pack" (`scripts/story.gd` `_near_point`, `NEAR_DENSE` 40) only pulls toward a dense pack
(rx under 300 m). A thin-layer cell scores on distance alone, so the flight hunts the packs and meets the thin layer on the
way.

**To copy it** into another mission: lay `thin()` cells over the whole fighting area at about 1 BETA per 60 m, `scatter()`
3-7 denser packs of 40-80 into each area with r about 110 x 85 m, set `"drift": 0.0` on all of them, and give the
director a stream of small loose formations (about 40 each over 420 x 320 m, every 6-11 s) with the waves as the bursts.

- **Engineers (2026-11-06):** both teams carry `held_back` (allies.json spec key on the group): BETA ignore them and they cannot be hurt until cue `ally_order <group> expose`, sent as they are ordered to ENG_POST. They wait at ENG_STAGE, behind the TSAs, during the gate fight.
- **Nerves banter (2026-11-06):** `st_hl_bt_*`, played by beat `lulls` (scripts/story_lulls.gd), helper `nerves()` in the generator; the generic idle banter stays off.
