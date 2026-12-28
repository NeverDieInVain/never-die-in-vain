# INCURSION: KUNIHARA

The Developer 2026-12-13: "build a mission for it, a BETA incursion where some have slipped past a front line and need destroying, im
thinking streams that come in from 2 or 3 directions, fightingin the city, working up a kill count until mission complete, no laser
ceiling beyond the standard one so it will be easier mission".

Sortie type and mission id `incursion`, zone `kunihara` (tools/gen_kunihara.py, docs/maps/kunihara/). Everything is written by `tools/sortie/gen_incursion.py`
(type, packs, mission file, radio lines); the places by `tools/gen_kunihara.py` (`data/sorties/zones/kunihara.json`). Edit those, re-run,
never hand-edit their JSON.

## The shape

1. THE WAY UP: the forward pad (13 km south) or FARP TOGAWA (7 km), up the south road, low. The north stream is already on its way in.
2. THE CITY: the flight goes for the nearest pack in KUNIHARA, the count running. The ways in, rolled: north then east, north then west
   (1,500 kills), or all three (1,800). Each opens on a CP call; the last stretch starts when the front has closed the gap and the streams thin.
3. HOME down the south road.

The count is everyone's: both flights, the tanks. No Laser-class, no strains: the standing 100 m ceiling alone (`LaserNet.OPS_CEIL`).

## Easier, how

- No Laser-class anywhere. Grade C offered most (75 % for a new pilot), its streams 10-14 s apart, 800 BETA awake at most; S: 6-9 s, 1,250.
- One Destroyer-class in a formation of 62 (the cap of 5 stands), a second flight abreast, tanks at the south end, one supply drop as the
  second stream opens and one more by radio.

## THE LANES (scripts/wave_director.gd)

A director with `"lanes": {id: {at, from}}` and a pace whose stream names `"lanes": [ids]` sends its stream formations down those roads in
turn: each forms up out along at -> from and rolls through the city's edge toward `lanes_to`. Any sortie type can use it.

ROLL ON (`"roll_on"`, idle masses sent on to the nearest TSF) reaches the director only for a type with lanes. BEACHHEAD's and its HORDE's
own `roll_on` has never been passed on by `SortieGen._director_compile`; they were tuned without it, so it is left alone.

## Tests

Debug scenes: PLAYTESTING `play_incursion`; MISSIONS `inc_city`, `inc_three`, `inc_done`. `--mission=incursion --sortie-validate`.
Pictures: `SHOT_ARGS="--weather=clear" bash tools/map_shots/shoot.sh kunihara <dir> kuni_inc_three`.
2026-12-13: 91 s for the first 300 kills (headless, C, the player idle), so about 8-10 min for the count: an estimate, never played through.
Frame rate, three streams in the city (2560x1440, native): 86 fps, 1 % low 55 (BEACHHEAD HOLD on the same PC: 85, 1 % low 47).

## GPT's review, two rounds (2026-12-13, "past it to gpt for bug fixing, and quality passes e.g. road looks a little broken in places")

Fixed:
- A road folded three deep outside the north gate, others bent on a 7 m radius: `lay()` in gen_kunihara.py (no bend under ~190 m; it stops the
  bake if one can't be eased).
- The ground standing up through the roads: near, finer cells where it would (`Props._country_poly`); far, a small lift and the thin lines faded
  (the zone's `far_roads`, city_street.gdshader).
- Thin brown tracks beside every paved road, on EVERY map that has them: the distance map blended through 0 at its far side (`paved_mend`,
  height.gdshaderinc).
- Slabs and car parks in a checkerboard round the city: the zone's `city_ground: grass`.
- A 13 m road meeting a 27 m avenue: the last 130 m widen to it (`gate_w`).
- The expressway a bare slab: tarmac, lane lines.
- The streams up to 360 m off the roads they're named for: in by the roads' own gates (`streams()`).
- Found on the way, any city map, rare: an untyped sum on the worker threads could leave a town with no buildings (`CityBuild._floor_of`).

Checked, no fault: the count can't stall at the end (the last stretch run on C and A); the director runs on the host alone. Left: the open
concrete courts, one formation over the awake cap, the ground's colour patches (every map's), corpses lying through trees (every map's).
Frame rate after: 85 fps, 1 % low 57. `tools/map_shots/kunihara_roads.json`: the six gates, for pictures.

## The buildings (2026-12-14, "a bit more interesting ... sleeker glass buildings ... destructability or damage modelling ... but check its cheap. This wont go in 0.7.4")

On master only: never bring it to release-slim for 0.7.4. Two switches, both this map's alone; every other city looks and stands as it did.

THE LOOKS: a city plan's `"looks"` {pattern: {look: weight}} (`LOOKS` in gen_kunihara.py): flats, ribbon offices, brick, concrete grid, glass
towers (the tallest most often). Drawn by building.gdshaderinc on the same blocks; the glass tower alone is a new mesh (`Props._glass_tower`).
The zone's `"crisp"`: flat shading on the big blocks. `--plain-city` puts every block back to flats, for an A/B.

THE BIG BLOCKS COME APART: the zone's `"fell"`, scripts/building_wounds.gd (its head says how). Holes with the floors and rooms behind them
(the shader's, no mesh), fires, the top floors gone on a tower over 44 m at 45 % left, then down into a mound. `TOUGH` is the one to tune.
A 100 m slab takes about 15 s of both 36 mm rifles (or 40 rounds of 120 mm), the tallest tower 36 s (or 97); by the numbers, not
flown. A BETA's shove still fells the low ones, as on any map.
Two minutes of all three streams (headless, the player idle, TOUGH 3 then): 15 buildings marked, the worst at 76 %, 3 low ones shoved
down, none shot down.
Left: the wing still flies round where a fallen tower stood, as for any building shoved down.

Tests: `--wounds-log` (a tally every 10 s); debug scene triggers `shootwall`, `shoot_town`.
Frame rate (2560x1440, NATIVE, all three streams): no cost big enough to see, but not settled closer than about 1 ms, as another session's
Godot shared the PC in every run but one. Best like-for-like set, three runs each: the new looks 106 / 99 / 107 fps, `--plain-city`
105 / 102 / 111 (9.6 against 9.5 ms a frame). `--plain-city` only takes the looks off: the damage is on in both. The one run with the PC to
itself was the worst case, 161 buildings shot up at once with 24 fires: 97.5 fps, 1 % low 50. Its one long frame (67 ms) is the test itself,
1,278 hits in a frame; past it and the 32 ms frame behind it, none went over 30 ms (the `--stall-log` run). Not tried on a weak PC, nor in co-op.

## The text (a draft: the Developer hasn't approved it; every radio line is a subtitle only, not recorded)

Briefing (Col. Kuze; the two-direction roll from the pad):

- Early this morning the BETA broke through part of the Kitamata line. The front is closing the gap now, but several thousand of them are already past it and moving south down the valley.
- Kunihara is right in their path. The city was evacuated last week, so the only people left there are our own tank crews. No Laser-class came through, so you only have the usual ceiling to worry about. Stay under a hundred metres.
- You launch from the forward pad in the south and follow the road up to the city. There are no BETA between here and there.
- They aren't moving as one mass. They follow the low ground between the hills, so they'll reach the city in streams, from two directions.
- Meet them in the city. The streets there are very wide, so you'll have room to move. Kill fifteen hundred of them, and there won't be enough left to go any further south.
- We'll send you a supply drop once the fighting's under way, and you can call for one more by radio. Good luck.

Radio:

| id | who | line |
|---|---|---|
| st_in_cp_launch | CP | Taka Flight, you're cleared to launch. Follow the south road up to Kunihara. There's nothing in your way until you reach the city. |
| st_in_01_launch | 01 | All Taka, follow me up the road. The second flight is coming with us. |
| st_in_02_city | 02 | I've seen photos of Kunihara. They'd only just finished building it. |
| st_in_03_city | 03 | Then let's try not to knock too much of it down. |
| st_in_01_ceiling | 01 | No Laser-class got through the gap. The ones at the front can still see you if you climb, so stay under a hundred metres. |
| st_in_01_in | 01 | There they are, all through the streets. Taka, weapons free. Use the wide roads and keep moving. |
| st_in_cp_north | CP | CP to Taka. The main stream is coming down the north road, straight at the city. Kill them as they come in. |
| st_in_cp_east | CP | CP to all flights. There's a second stream coming down the Higashidai road. They'll reach the city from the east. |
| st_in_cp_west | CP | CP to all flights. There's a second stream crossing the river on the Sawano road. They'll reach the city from the west. |
| st_in_01_two | 01 | Two sides now. Go for whichever group is closest, and don't let them get behind you. |
| st_in_cp_third | CP | CP to all flights. We've got a third stream. They've crossed the river and they're coming in from the west. |
| st_in_02_three | 02 | Three sides? How many of them got through? |
| st_in_01_three | 01 | We knew there'd be a lot of them. Stay close to each other and keep shooting. |
| st_in_cp_closed | CP | CP to all flights. The front has closed the gap. Nothing else is getting through. What's in the valley now is all that's left. |
| st_in_01_closed | 01 | You heard them. Let's finish this. |
| st_in_cp_done | CP | CP to all flights. That's enough of them. The infantry can handle what's left. Good work, come home. |
| st_in_03_done | 03 | Hey, look. Most of the city's still standing. |
| st_in_cp_abort | CP | Understood, Taka. Break off and come home. Another flight will take over in the city. |
| st_in_03_abort | 03 | There are still so many of them down there. |
