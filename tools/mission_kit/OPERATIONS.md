# Game operations (custom missions)

A game operation is the file behind a **custom mission**: that is what the game's menus call it, and the MISSION BUILDER is the tool that makes one. It is one of NDIV's own missions, flown on its own map, with a few changes. THE SEAWALL with endless waves and no scripted breach is an example. The game runs it with its own wave director, line defences, allies, wing AI, evacuation and voiced radio. On top of the changes below you can move, add or remove units, BETA herds, defences and BETA spawn points, add Laser-class, Heavy Laser-class and Fort-class, and add events: all of it still runs on the mission's own systems.

An operation is one small JSON file. `check-operation.cmd` (in this folder) checks one with the installed game and names every problem at once, `test-operation.cmd` flies it with nobody at the controls and reports what happened, and `operation.schema.json` is its JSON Schema, for an editor or a validator. Every key the game reads in an operation is also listed in `mods/MODDING_KIT/MOD_REFERENCE.md`, next to the game; you don't need it to make one. A mod can also ship an operation as `data/operations/<id>.json`; it is listed under CUSTOM MISSIONS > FROM YOUR MODS.

With a wing, the leader picks it on the mission board's CUSTOM MISSIONS tab and primes it like any sortie. Only the leader needs the file. ASHFALL (`ashfall_city`), SADO ISLAND (`sado_island`) and the empty maps (every `open_` mission in the table below) have no standard mission: the tab lists them under OPEN MAPS, to fly with nothing on them.

## The file

```json
{
	"format": "ndiv.variant.1",
	"title": "THE SEAWALL: NO END",
	"base": "seawall",
	"zone": "seawall",
	"grade": "B",
	"seed": "fresh",
	"changes": {
		"breach": false,
		"no_end": true,
		"endless": true
	}
}
```

| Field | Value |
| --- | --- |
| `format` | Always `"ndiv.variant.1"`. |
| `title` | 1 to 60 characters. Shown in the menu and on the loading screen. |
| `author` | Optional. The maker's name, up to 32 characters. The mission board, CUSTOM MISSIONS and the briefing room show it. |
| `briefing` | Optional. The maker's own briefing, up to 600 characters and 8 lines, with `\n` between the lines. The mission board shows it before the mission's own details, CUSTOM MISSIONS shows it before FLY, and the base's briefing room says it a line at a time. Write what the pilots have to do and what they know. Don't give away what your events do. |
| `base` | The mission's id, from the table below. |
| `zone` | One of that mission's maps, from the table below. |
| `grade` | One of that mission's grades. C is the easiest, S the hardest. Leave it out (or empty) for the mission's default grade. |
| `seed` | `"fresh"` for a new roll each flight, or a whole number to fly the same roll every time. |
| `sounds` | The maker's own sounds, put there by the builder. Leave it as it is, and never write one yourself. See Own radio lines. |
| `changes` | Only the changes the player asked for. An empty object flies the mission as the game does. |

## The mission's sheet

`operations/` in this folder has one sheet per map: `operations/<mission>.json`, and LASERJAGD's three are `hunt_laser_horde_<map>.json`. A file can only name what its sheet lists.

| In the sheet | What it is |
| --- | --- |
| `changes` | Every rule this mission takes. `[true, false]`: either one. `{"min", "max"}`: a number in that range, with `usual` the game's own value and `unlimited` the value for no limit. A list of words: one of them. A rule that isn't there is refused. `director`, `place` and `events` work on every mission. |
| `front` | Which way the fight faces. `beta_come_from`, `safe_side` (behind the defence line), `line` (the middle of the line) and `home` (the flight's base). |
| `fight_beat` | The stage where the fight starts. A time counted from the fight is `{"reached": "<fight_beat>", "t": 300}`. |
| `beats` | The mission's stages in order, for `beat` and `reached`. |
| `flight_start` | Where the player's flight comes in. |
| `places` | Towns, cities, bases and waypoints with their `[x, z]`; a town or city also has its radius `r`. |
| `walls` | Sea walls, on THE SEAWALL and SADO ISLAND only: each one's `line` from end to end, and `sea`, a point on its sea side. BETA on the sea side have to break through or climb over. |
| `paces`, `pace_during` | The mission's own waves and the objectives each runs during. "(and every beat that names no pace)" is the one that runs the rest of the time. |
| `groups` | The mission's own BETA herds, for `wake`, `advance`, `bombers` and `loss` (`group:<name>`). |
| `units` | The mission's own units. `locked`: it can be moved but not removed. `orders: "silent"`: a battery that holds its fire until a `barrage`. |
| `voiced_lines` | The mission's own radio lines, for `say` and `urgent`. |

Which way each map faces:

| Mission | BETA come from | The line | Behind the line |
| --- | --- | --- | --- |
| `seawall` | north (the sea) | the wall, z -8800 | south |
| `line_cull`, `hunt_laser_horde` on `sakaigawa` | west | x 350 | east |
| `hunt_laser_horde` on `kitayama` | north | z 1950 | south |
| `hunt_laser_horde` on `coast` | north | z -450 | south |
| `incursion` | north | z 1500 | south |
| `hive_landing_horde` | north | z 5650 | south |
| `ashfall_city` and every `open_` map | wherever you put them | none | wherever you like |
| `sado_island` | wherever you put them. Start them inland of the walls | none. Two sea walls cross Mano Bay in the west (`walls`) | wherever you like, inland |

## What players ask for

| The player says | In the file |
| --- | --- |
| "Endless waves" | The mission's own waves: `"endless": true`. Waves you choose the size, mix and direction of: a wave set in `director`. |
| "A calm start", "no BETA for the first 2 minutes" | The mission's own waves can start before the fight does. `"director": {"mission_waves": false}` keeps them away, and `["waves", "mission", "on"]` in an event lets them come. |
| "At minute 5" | `"when": {"reached": "<fight_beat>", "t": 300}`. `"t"` on its own also counts the hangar and the flight out. |
| "Every 4 minutes" | `"every": 240` on the event, next to `when` and `do`. |
| "It gets harder over time" | Several wave sets, each bigger or heavier than the last, started by events. See below. |
| "Go to this place", "move the OBJ marker" | `["objective", "TAKE THE BRIDGE", [x, z]]` changes the words and moves the marker. For a named waypoint, `["mark", [x, z], "WAYPOINT ALPHA-1"]` with `["say", "cp_op_wp_alpha_1"]`. |
| "Two things to do at once", "hold the FARP while the convoy gets out", "a bonus objective" | `objectives` in `"changes"`: up to 12, each with its words, its marker and whether it's needed. See Several objectives below. |
| "Clear this nest, then the next one" | A herd with `"orders": "hold"` for each, and events chained with `after` and `loss`. See below. |
| "Artillery" | A battery of yours and a `barrage` event. See below. |
| "Reinforcements at minute 5" | An `ally` with `"reserve": true` and an event with `ally_spawn`. AI TSFs that fly with the player are a `flight`. |
| "A respawn point" | `"respawns"` and a `respawn` on the safe side of the line, 1 to 3 km behind it and at least 1.5 km from any herd. |
| "For me and 3 friends" | Nothing to set. The mission board flies it with whoever joins, and AI pilots fill the empty seats. |
| "Easier alone, harder with a full wing" | `"scale_players": 4`: built for 4, smaller herds and waves with fewer, bigger with more. See SCALE TO PLAYERS below. |
| "A second Fort-class if there are 4 of us" | `"min_players": 4` on that unit. It works on every unit of yours but a `spawn` and the `start`, and on wave sets. |
| "Let people join halfway" | Nothing to set in the file. The host ticks it in HOST SETTINGS. It works in co-op on the `open_` maps, ASHFALL, SADO ISLAND, LASERJAGD: HORDE and HIVE BEACH: HORDE, but not with a BIG BETA placed. A `respawn` or an `fcp` near the fight is where they land, else the flight's start. |
| "Let us respawn" | `"respawns": 3`. It counts for each player. An AI wingman who is lost stays lost. |
| "Somewhere to rearm" | `["supply_drop"]` works on every map. A `supply` container stands there from the start and fills up again after a cooldown (`refill_s`). An `fcp` or a `farp` rearms, repairs and refuels whoever stands still in its bay. |
| "An FOB", "a base", "somewhere to rearm" | An `fcp`, with `"respawns"` if they want to come back there. Tanks, IFVs and a `defence` beside it make it a base. |
| "An empty map", "just the map" | An `open_` mission: the same ground with no BETA, no allies and no objectives. Everything on it is yours. |
| "Start us here", "let me drop anywhere" | A `start` where they want it, and `"insertion": "orbital"` for the drop. |
| "Escort the trucks", "a convoy" | An `ally` with `"orders": "convoy"` and a `route`, and events with `arrive` (the win) and `loss` (the end). See below. |
| "Enemy TSFs", "human enemies", "an intercept", "a dogfight" | An `enemy_tsf`. See below. |
| "Hold for 10 minutes, with a countdown", "show how many are left" | `"show": "HOLD OUT"` on the event it's about. The HUD shows those words with the time left, or with the count for kills, losses and arrivals. |
| "Different every time", "a 50% chance", "one of these three" | `"chance": 50` on an event, or the same `"one_of": "AMBUSH"` on several. See below. |
| "BETA falling from the sky", "an ambush out of nowhere", "teleport them" | `"height"` on a herd or a Laser-class group, and `teleport` in an event. See "BETA from above" below. |
| "Put my name on it", "my own briefing" | `author` and `briefing`, at the top of the file beside `title`. |
| "Kill 500 to win" | `"when": {"kills": 500}, "do": [["win"]]`. It counts the flight's kills, not the tanks' or the guns'. The flight has to meet that many BETA: one herd of 700 at the far end of the wall gave 3 kills in 15 minutes, so keep the mission's own waves on or send yours at the flight. Kills count from the start of the mission. In test flights a flight of four in the thick of it killed 60 to 160 a minute, so 500 can be over in 4 minutes. |
| "When we fall back, a new wave comes out of a tunnel", "none of them on the map before that" | A `spawn` where the tunnel exit is, a wave set of its own with `"start": false`, and an event that switches it on when the flight gets there. There is no tunnel to see: BETA form up at the spot. See below. |
| "If the BETA reach the town we lose" | `enter` with `"who": "beta"` at the town's `at` and `r`, and `["lose"]`. |
| "A FARP", "somewhere to refuel" | A `farp`: the `fcp`'s refit without respawns. Or a `supply` container with `"load": "fuel"`. |
| "Unlimited ammo, but not all at once" | `supply` containers with `refill_s`. One holds one TSF's rifle load and three quarters of a tank, so count them against the size of the wing. |
| "Kill the Fort-class" | A `fort`, an objective with `"at": "fort:op_<name>"`, and `{"id": "fort_dead", "when": {"loss": {"of": "fort:op_<name>", "pct": 100}}, "do": [["obj_done", "<the objective>"]]}`. |
| "Kill the Heavy Laser-class" | The same with a `heavy`: `heavy:op_<name>` in both places. |
| "Kill the Fort-Laser" | The same with a `big` whose `beta` is `fort_laser`: `fort:op_<name>` in both places (0.8.1). It's a prototype, not a finished enemy. No other `big` can be named this way. |
| "We lose if the command post falls" | An `fcp`, and `{"id": "lost_<name>", "when": {"loss": {"of": "post:op_<name>", "pct": 100}}, "do": [["lose"]]}`. With that id the builder shows it as the command post's own IF LOST: YOU LOSE. BETA have to get to it: send a wave set `toward` it. |
| "Win within 25 minutes" | A second event: `"when": {"reached": "<fight_beat>", "t": 1500}, "do": [["lose"]]`. The first ending to fire counts. With `"show": "TIME LEFT"` on it, the pilots see the clock. It works on every map. |
| "No time limit" | `"no_end": true` where the sheet has it. ASHFALL, SADO ISLAND and the `open_` maps never end by themselves. |

**One nest after another.** The next herd stays off the map until the one before is nearly gone. Use 90%, not 100%: the last few can be hard to find.

```json
"place": {"add": {
	"nest1": {"kind": "herd", "at": [-1800, 1000], "count": 300, "orders": "hold"},
	"nest2": {"kind": "herd", "at": [1900, -400], "count": 300, "orders": "hold", "reserve": true}
}},
"events": [
	{"id": "first", "when": {"reached": "deploy", "t": 5}, "do": [["objective", "DESTROY NEST 1"], ["mark", [-1800, 1000], "NEST 1"], ["say", "cp_op_engage_herd"]]},
	{"id": "nest1_dead", "after": ["first"], "when": {"loss": {"of": "group:op_nest1", "pct": 90}}, "do": [["release", "op_nest2"], ["objective", "DESTROY NEST 2"], ["mark", [1900, -400], "NEST 2"], ["supply_drop"]]},
	{"id": "nest2_dead", "after": ["nest1_dead"], "when": {"loss": {"of": "group:op_nest2", "pct": 90}}, "do": [["say", "cp_op_success"], ["win"]]}
]
```

**Harder over time.** Each set has its own clock, so later ones add to the first. Switch the first off to swap instead.

```json
"director": {"sets": {
	"light": {"label": "FIRST WAVES", "size": 300, "mix": "light", "every": 90},
	"heavy": {"label": "HEAVY WAVES", "start": false, "size": 500, "mix": "heavy", "every": 120}
}},
"events": [
	{"id": "heavier", "when": {"reached": "push_in", "t": 480}, "do": [["waves", "heavy", "on"], ["say", "cp_op_more_coming"]]}
]
```

**Hold, fall back, then a new wave from somewhere else.** Two wave sets, each with its own `spawn`. The second one's BETA are nowhere on the map until the event. `examples/sado-fall-back.json` is the whole mission.

```json
"place": {"add": {
	"town_tanks": {"kind": "ally", "type": "mbt", "at": [-430, -60], "count": 4, "face": 0, "orders": "hold"},
	"mano_tanks": {"kind": "ally", "type": "mbt", "at": [-2900, 1875], "count": 8, "face": 270, "orders": "hold"},
	"north_gate": {"kind": "spawn", "at": [-430, -4200], "pace": "assault"},
	"tunnel_exit": {"kind": "spawn", "at": [-5600, 500], "pace": "flank"}
}},
"director": {"sets": {
	"assault": {"label": "ASSAULT", "size": 400, "mix": "mixed", "first": 30, "every": 75, "toward": [-430, -60]},
	"flank": {"label": "FLANK", "start": false, "size": 300, "mix": "heavy", "first": 10, "every": 120, "waves": 3, "toward": [-2900, 1875]}
}},
"events": [
	{"id": "town_lost", "when": {"enter": {"who": "beta", "at": [-430, -60], "r": 310}}, "do": [["waves", "assault", "off"], ["objective", "FALL BACK"], ["mark", [-2900, 1875], "FALL BACK"], ["say", "cp_op_fall_back"]]},
	{"id": "tanks_back", "after": ["town_lost"], "when": {"t": 5}, "do": [["ally_order", "op_town_tanks", "retreat", [-2900, 1875]]]},
	{"id": "flank_on", "after": ["town_lost"], "when": {"enter": {"who": "flight", "at": [-2900, 1875], "r": 400}}, "do": [["waves", "flank", "on"], ["objective", "HOLD HERE"], ["urgent", "cp_op_flank"]]}
]
```

Give them something to fall back to, and time between the waves. With the new waves a minute apart, nothing at the mark and BETA within 150 m of it losing the mission, test flights lost it in two or three minutes. The example has them two minutes apart, eight tanks at the mark and 75 m: that is still hard, held for its 8 minutes in one test flight of three. For an easier one, let them lose a command post there instead of the mark (`fcp`, below): one BETA getting through only damages it, and four test flights of four held it.

On SADO ISLAND keep a `spawn` inland of the sea walls. The same three waves sent from between the two walls were still there after 8 minutes. From inland they arrived in five and a half.

**Drop in where you like and hold a command post you can lose.** An `open_` map, a `start` for the drop, an `fcp` with a wave set sent at it. `examples/kitayama-hold-the-post.json` is the whole mission.

```json
"insertion": "orbital", "respawns": 3,
"place": {"add": {
	"drop_zone": {"kind": "start", "at": [-250, 3300], "face": 0},
	"post": {"kind": "fcp", "at": [-150, 2300], "face": 0},
	"post_guns": {"kind": "defence", "prefab": "strongpoint", "at": [-250, 2050], "facing": 0},
	"valley": {"kind": "spawn", "at": [-300, -1400], "pace": "assault"}
}},
"director": {"sets": {
	"assault": {"label": "ASSAULT", "size": 350, "mix": "mixed", "first": 20, "every": 75, "toward": [-150, 2300]}
}},
"events": [
	{"id": "lost_post", "when": {"loss": {"of": "post:op_post", "pct": 100}}, "do": [["lose"]]},
	{"id": "held", "when": {"reached": "deploy", "t": 600}, "do": [["say", "cp_op_success_held"], ["win"]]}
]
```

**Escort a convoy, and never the same way twice.** The trucks wait at `at` until an event sends them off, then drive through the points of their `route` and stop at the last one. The mark goes with them. One of three things meets them on the road. `examples/kitayama-escort.json` is the whole mission.

```json
"place": {"add": {
	"trucks": {"kind": "ally", "type": "truck", "at": [600, 3400], "count": 6, "orders": "convoy", "waits": true, "route": [[520, 1200], [100, -300], [-420, -1900]]},
	"west_herd": {"kind": "herd", "at": [-1500, 300], "count": 300, "mix": "light", "reserve": true},
	"east_herd": {"kind": "herd", "at": [2000, 500], "count": 300, "mix": "light", "reserve": true},
	"raiders": {"kind": "enemy_tsf", "at": [-300, -4500], "count": 2, "orders": "attack", "reserve": true}
}},
"events": [
	{"id": "off", "when": {"reached": "deploy", "t": 20}, "do": [["objective", "ESCORT THE TRUCKS"], ["ally_order", "op_trucks", "drive"], ["mark", "ally:op_trucks", "CONVOY", 250], ["say", "cp_op_escort_armour"]]},
	{"id": "from_west", "after": ["off"], "one_of": "AMBUSH", "when": {"t": 60}, "do": [["release", "op_west_herd"], ["say", "cp_op_wave_west"]]},
	{"id": "from_east", "after": ["off"], "one_of": "AMBUSH", "when": {"t": 60}, "do": [["release", "op_east_herd"], ["say", "cp_op_wave_east"]]},
	{"id": "from_the_air", "after": ["off"], "one_of": "AMBUSH", "when": {"t": 60}, "do": [["tsf_spawn", "op_raiders"], ["urgent", "st_ic_cp_weapons"]]},
	{"id": "through", "show": "TRUCKS THROUGH", "when": {"arrive": {"of": "ally:op_trucks", "pct": 65}}, "do": [["say", "cp_op_success"], ["win"]]},
	{"id": "trucks_lost", "when": {"loss": {"of": "ally:op_trucks", "pct": 50}}, "do": [["lose"]]}
]
```

`pct` counts the vehicles it set out with, rounded up: 65% of 6 trucks is 4. Make sure both endings can't be missed: with 65% to win and 50% to lose, one of them always comes.

**Stop the enemy TSFs.** A group on a route is gone at its last point, so letting half of it get there loses. `examples/takane-intercept.json` is the whole mission.

```json
"place": {"add": {
	"raiders": {"kind": "enemy_tsf", "at": [1500, -9500], "count": 4, "class": "PILOT", "orders": "route", "route": [[-500, -5400], [-2600, -1200], [-3600, 3500]], "runs": false},
	"escort": {"kind": "enemy_tsf", "at": [2500, -8600], "count": 2, "class": "VETERAN", "orders": "attack", "runs": false, "reserve": true}
}},
"events": [
	{"id": "second", "when": {"loss": {"of": "tsf:op_raiders", "pct": 50}}, "do": [["tsf_spawn", "op_escort"], ["say", "cp_op_second_group"]]},
	{"id": "all_down", "show": "TSFs DOWN", "when": {"loss": {"of": "tsf", "pct": 100}}, "do": [["say", "st_ic_cp_clear"], ["win"]]},
	{"id": "through", "when": {"arrive": {"of": "tsf:op_raiders", "pct": 50}}, "do": [["lose"]]}
]
```

**Artillery every 4 minutes.** The battery is one of yours, well behind the line. The shells hurt BETA and buildings, not TSFs. Four howitzers fire about 25 to 30 rounds in 30 seconds, so aim where the BETA bunch up on their way in.

```json
"place": {"add": {"guns": {"kind": "ally", "type": "howitzer", "at": [4200, 600], "count": 4, "face": 270, "orders": "hold"}}},
"events": [
	{"id": "shells", "when": {"reached": "push_in", "t": 240}, "every": 240, "do": [["say", "cp_op_artillery"], ["barrage", "op_guns", [-900, 0], 200, 30]]}
]
```

## Changes

| Change | Meaning |
| --- | --- |
| `"breach": false` | No scripted breach. The wall cannot be broken, by the script or by the BETA. |
| `"hold_s": 900` | Hold out for this many seconds, with a countdown on the HUD. Then the mission's own ending and the flight home. |
| `"no_end": true` | Hold with no countdown and no scripted end. The mission ends when the flight withdraws (CP's withdrawal on the radio wheel: out of ammo, bingo fuel or flight lost) or the pilots die. Do not combine with `hold_s`. |
| `"endless": true` | The wave director never runs out of BETA waves. Waves still come at the mission's own pace, sizes and approach routes, and wait while the field is full. |
| `"lasers": false` | No Laser-class anywhere, including the briefing and the radio calls about them. On its own it also takes away the Heavy Laser-class (older files rely on this); add `"heavy_lasers": true` to keep them. |
| `"heavy_lasers": false` | No Heavy Laser-class (THE SEAWALL's own, or one the roll brings). `true` keeps them when `"lasers": false`. Leave it out to follow `lasers`. |
| `"forts": false` | No Fort-class. |
| `"evac_all": true` | THE SEAWALL only, with `hold_s` or `no_end`: Shiomi's evacuation runs until everyone is out. With `hold_s` the hold goes on past its time until the town is empty (or no bus is left), then the mission's own ending. Six spare buses wait to replace ones the BETA destroy. |
| `"wave_size": 1.5` | The wave director's waves, bigger or smaller: 0.5 to 2 times the mission's own. |
| `"wave_spread": 1.6` | How spread out each wave is: 0.4 (packed tight) to 3 (scattered), 1 is the mission's own. |
| `"wave_gap": 0.75` | The time between waves: 0.5 (twice as often) to 2 (half as often). |
| `"wave_grappler": 0.2`, `"wave_warrior"`, `"wave_destroyer"` | That class's share of every wave, 0 to 0.6 (Tank-class makes up the rest). Leave one out to keep the mission's own mix for it, which changes wave by wave. Without `wave_tank` the three together must stay under 0.95. |
| `"wave_tank": 0.5` | The Tank-class share of every wave, 0 to 1; 0 means no Tank-class. The classes you leave out fill the rest in the mission's own proportions. All the shares together must stay at or under 1. These seven `wave_` changes need a mission with a wave director: the same ones that allow `endless`. |
| `"active_cap": 1000` | How many BETA can fight one by one at once, 320 to 2000, for the whole mission. The rest move as part of their herd until a place frees up. Leave it out for the mission's own (320, or 200 in most of THE SEAWALL's fights). **Raise it with caution:** every active BETA costs CPU, and a big battle costs more than a quiet one. In multiplayer the host's PC does all of that work (guests only draw the BETA it sends them), so the host needs a good rig. Try 500 first. |
| `"weather": "rain"` | Override the rolled weather: `clear`, `overcast`, `rain`, `storm`, `dusk`, `dusk_rain` or `fog`. Leave it out for the mission's own. |
| `"time_of_day": "night"` | The time the mission is set at: `dawn`, `day`, `dusk` or `night`, on any map, with any `weather` (a clear night, a rainy dawn). Leave it out for the mission's own light. It stays that time for the whole mission and changes only how things look: BETA, Laser-class and AI pilots see as they do by day. For dusk use this, not the older `"weather": "dusk"` and `"dusk_rain"`, which still work; with both set, `time_of_day` picks the light and the old ones count as clear and rainy weather. The game's own radio lines and briefings don't change with it. |
| `"tunnel_start": "tunnel"` | BLACK MARROW only: the flight starts on the crater's rim (`rim`, the mission's own) or inside, already underground (`tunnel`). |
| `"tunnel_beta": 1.5` | BLACK MARROW only: how many BETA live in the tunnels. 0 is none (the Hive's own defences stay), 1 the mission's own, 2 twice as many. |
| `"tunnel_win": "events"` | BLACK MARROW only: `superior` (the mission's own: killing the Superior wins it) or `events` (only a `win` of yours does). |
| `"wing_speed": 97` | The fastest the AI wingmen of the player's flight cruise in formation, 60 to 200 m/s (97 is about 350 km/h). They fly as fast as they need with BETA within 1.3 km, going home or in HAF. If you fly faster than this, they fall behind and catch up when you slow down. Leave it out for no limit. Any mission. |
| `"squad_style": "close"` | How the AI wingmen of the player's flight fight: `close` (they push in to about 140 m from the BETA), `ranged` (they stand off at about 420 m and back away from what comes nearer) or `mid` (the game's usual 330 m). A custom pilot's own range wins over it. Any mission. |
| `"respawns": 3` | Arcade respawns for every pilot: `3`, `5` or `10` (any whole number from 1 to 99), or `-1` for unlimited. Leave it out (or `0`) for none, as in every other mission. A pilot whose TSF is lost, or who ejects, gets a fresh one about 10 seconds later, flown by a reserve pilot under the same callsign: at the nearest forward command post (`fcp`, below) or respawn point (`respawn`, below), or where that pilot's flight started. Operations are off the record, so nothing is lost for good. |
| `"takeover": true` | TAKEOVER (not with `pvp`; it needs a `flight` of yours on the map). A pilot whose TSF is lost can take over a machine of one of the operation's own TSF flights instead of waiting: Tab picks which (the view follows it), hold T to take it. The pilot flies on in their own loadout as that machine's pilot, with the machine's damage and fuel. Each machine can be taken once; in multiplayer the host decides who gets it. With `"respawns"` too, whichever comes first (a takeover gives the respawn back). |
| `"insertion": "orbital"` | ORBITAL DROP (not with `pvp`). The flight comes down from orbit at the mission's own landing zone, near the front, or at your `start` if you placed one, in place of its pad, hangar or carrier opening, and the mission's clock starts at touchdown. The drop takes about 40 seconds; Enter skips it, V changes the view. In multiplayer everyone drops together and the mission starts when they're all down. Only the host can skip it, for everyone, and a player still loading after a while starts on the ground at the landing zone. The shells kill the BETA they land on. Any mission in the table below. Leave it out for the mission's own start. |
| `"pvp": "teams"` | PvP between the human pilots, against the mission's own BETA: `teams` (two even teams: 01-04 against 05-08 when both halves of an 8-pilot wing are filled, else alternating as the wing filled, the host's first) or `ffa` (free for all). No AI wingmen fly. The BETA fight everyone, and a pilot killed by BETA counts a death with no killer. PvP always respawns: without `"respawns"` it is unlimited. Leave it out for co-op, as in every other mission. Any mission. |
| `"kill_goal": 10` | With `"pvp"`: the first team (or pilot, in `ffa`) to this many kills wins, and the operation ends on a results screen (any whole number from 1 to 99). Leave it out (or `0`) to play to the mission's own end. |
| `"director": {...}` | Your own BETA waves, on any mission and any map: see "Your own waves" below. |
| `"objectives": {...}` | Several objectives at once, on any mission: see "Several objectives" below. |

On THE SEAWALL, `"breach": false` goes with either `hold_s` or `no_end`, and each of those needs `"breach": false`. Leave out any change the mission doesn't offer, even to state its normal value. "Endless with no end" means both `no_end` and `endless`.

## SCALE TO PLAYERS and MINIMUM PLAYERS

`"scale_players": 4` in `"changes"` says the mission is built for 4 players (1 to 8). `"min_players": 4` on a unit in `place.add`, or on a wave set, says it's only there when 4 or more launched (2 to 8). Each works without the other, and a file with neither plays the same for everyone.

The game counts the players when the mission launches. AI wingmen don't count, and neither does anyone who picked WATCH on the mission board. The number then stays for the whole mission: nobody joining or dropping changes it.

Herds and waves are multiplied by the square root of players / built for, 2 at most:

| Built for | 1 player | 2 | 3 | 4 | 5 | 6 | 7 | 8 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 2 | 0.71 | 1 | 1.22 | 1.41 | 1.58 | 1.73 | 1.87 | 2 |
| 4 | 0.5 | 0.71 | 0.87 | 1 | 1.12 | 1.22 | 1.32 | 1.41 |
| 8 | 0.35 | 0.5 | 0.61 | 0.71 | 0.79 | 0.87 | 0.94 | 1 |

- **What changes:** your herds, generators and wave sets, the mission's own herds and waves (BLACK MARROW's tunnel BETA too), how many of them come at once, and the `kills` your events wait for (and count on the HUD).
- **What doesn't:** Laser-class, Heavy Laser-class, Fort-class, big BETA, enemy TSFs, your own side, times, places and `kill_goal`. For those use `min_players`.
- **Floor:** a herd or a wave never shrinks below 300. One you made smaller than 300 stays as it is.
- **Ceiling:** a herd stays at 2000 or less, a wave at 800, and your wave sets together at 4000.
- **Words don't change.** A briefing or an objective that says "kill 1,000" is wrong for any other number of players. Leave the number out, and give the event a `show`: the HUD has the right count.

When a unit or a wave set isn't there:

- An event that waits for its `loss`, `arrive` or `enter` can't happen, and neither can one that comes only `after` such an event. One that comes after several waits for the ones that can happen.
- An action on it is skipped, and the rest of that event still happens.
- A flight sent to `attack` it holds where it is.
- So a `win` that waits on it needs another way to win. The check warns you when some number of players has none.

## Your own waves

Most missions send their BETA in waves. The game's wave director sends them: it keeps formations of BETA ready off the map, sends one in when it's time, walks it at its target, and reuses it once it's dead and out of sight. Each mission runs its own waves in stretches called paces. Each beat of the mission's story names the pace that runs while it plays (on HIVE BEACH: HORDE, `hh_push` runs from KILL THE APRON'S LASER-CLASS to HOLD THE DRIFT MOUTH). The mission's sheet lists its paces (`paces`) and the objectives each runs during (`pace_during`).

The `director` change gives an operation **wave sets** of its own. They run **alongside** the mission's own waves on the same director, and each is switched on and off by itself. A set says how big its waves are and what they're made of, how often they come and how many, where they form up (your BETA SPAWN points) and what they go for. They work on any mission and any map, including ASHFALL and SADO ISLAND, which have no waves of their own. On those the game makes a director just for your sets.

### In the game: MISSION BUILDER > WAVES

1. Press **NEW WAVE SET**. It runs from the start of the fight, 300 BETA a wave, one a minute, with no end, rolling on your flight.
2. Give it a **NAME**. Events and spawn points show this name.
3. Set its rows:

| Row | What it does |
| --- | --- |
| SIZE | BETA in each wave (300 to 800). |
| MIX, TANKS, GRAPPLERS, WARRIORS, DESTROYERS | What the waves are made of, as for a herd. A class row set to a share of its own wins over the MIX. |
| LASER-CLASS | Laser-class with each wave, on top of its SIZE. They stay hidden until the wave is sent. |
| FIRST WAVE | How long after the set starts its first wave sets off. |
| EVERY | The time between its waves. |
| WAVES | How many waves it sends each time it's started. NO END: it keeps going until it's switched off. |
| MAX NEAR TARGET | While this many of its own BETA are alive within 1.5 km of the target, its next wave waits. The map shows that 1.5 km ring around a target point. |
| TARGET | YOUR FLIGHT: each wave goes for the nearest TSF of your flight, AI wingmen included, and turns as you move. A POINT: a place on the map (PICK THE POINT, then click the map). THE MISSION'S LINE: where the mission's own waves go (only on missions with waves of their own). |
| SPEED | How fast they walk in. |
| RUNS | FROM THE START: it starts when the fight does. ON AN EVENT: it waits for an event's SWITCH WAVES. |

4. Press **ADD SPAWN POINT** and click the map where its waves should form up. With two or more, they take turns. On the map, the set's spawn points show a dashed line to a target point. Spawn points belong to one set (their WAVES row on the UNITS tab). One set to EVERY WAVE serves every set and the mission's own waves.
5. Under **THE MISSION'S OWN WAVES**, each of the mission's paces is listed with the objectives it runs during. **MISSION'S WAVES: OFF** stops them from coming at all, so only your sets come.
6. On the **EVENTS** tab, **DO: SWITCH WAVES** starts or stops a set, or the mission's own waves, when its WHEN happens: at a time, after so many kills, when someone reaches a point.

### In the file

```json
"director": {
	"mission_waves": true,
	"sets": {
		"north": {"label": "NORTH PUSH", "size": 300, "mix": "mixed", "first": 30, "every": 75, "max_alive": 600, "toward": "flight"},
		"flank": {"label": "HEAVY FLANK", "start": false, "size": 400, "mix": "heavy", "lasers": 1, "every": 60, "waves": 3, "toward": [0, 0], "speed": 12}
	}
},
"place": {"add": {
	"north_gate": {"kind": "spawn", "at": [0, -6000], "pace": "north"},
	"east_rail": {"kind": "spawn", "at": [6500, 500], "pace": "flank"}
}},
"events": [
	{"id": "flank_on", "when": {"reached": "deploy", "t": 300}, "do": [["waves", "flank", "on"]]},
	{"id": "north_off", "when": {"reached": "deploy", "t": 900}, "do": [["waves", "north", "off"]]}
]
```

`examples/ashfall-own-waves.json` (a map with no waves of its own) and `examples/hive-horde-flank.json` (a set alongside a mission's own waves, then the mission's waves switched off) are whole files.

| Key | Meaning |
| --- | --- |
| `mission_waves` | `false`: the mission's own waves don't come, until an event's `["waves", "mission", "on"]`. Left out: `true`. |
| `sets` | Your wave sets by name, at most 6. A name is 1 to 24 of a-z, 0-9 and `_`. It can't be one of the mission's own paces (its sheet's `paces`), or `mission`, `on` or `off`. Spawn points and events use the name; people see the `label`. |
| `label` | Its name in the game, up to 24 letters. Left out: the name in capitals. |
| `start` | `true` (the default): it starts when the fight does. `false`: it waits for an event's `["waves", "<name>", "on"]`. |
| `size` | BETA in each wave, 10 to 800 (300). The game's own groups are 300 or more. |
| `mix`, `tank`, `grappler`, `warrior`, `destroyer`, `spread` | The waves' mix and footprint, as a herd's (`mixed`). |
| `classes` | A mod's own BETA classes in the waves, as a herd's. |
| `lasers` | Laser-class with each wave, 0 to 4, on top of its size. They stay out of sight until the wave is sent. |
| `first` | Seconds from the set starting to its first wave, 0 to 900 (20). |
| `every` | Seconds between waves, 10 to 900 (60). |
| `waves` | Waves each time it's started, 1 to 200. 0 or left out: no end. |
| `max_alive` | The most of its own BETA alive within 1.5 km of its target, 50 to 3000 (600). Past that, its next wave waits. |
| `min_players` | The set is only there when at least this many players launched, 2 to 8. Left out: always. |
| `max_total` | The most awake BETA on the whole map, the mission's own included, before its next wave goes, 0 to 6000 (0: no such limit). |
| `toward` | Where its waves go. `"flight"` (the default) sends each wave at the next human pilot in turn, then re-aims it about every 10 seconds at the TSF of your flight nearest it, AI wingmen included. `[x, z]` is a point on the map. `"line"` and `"hold"` are the mission's own line and hold post, only where the mission has waves of its own. |
| `speed` | Metres a second its waves walk in at, 6 to 40 (15, about 54 km/h). |

A `spawn` with `"pace": "<set name>"` belongs to that set: the set's waves form up only at its own points, taking them in turn, and at points with no `pace` (those serve every set and the mission's own waves). A set with no points of either kind comes in over the horizon on the mission's BETA side. On a mission with no waves of its own (ASHFALL, SADO ISLAND) there is no such side, so every set needs a spawn point: its own, or one with no `pace`.

### How it runs

- Each set keeps its own clock. When it starts, its first wave goes `first` seconds later, then one every `every` seconds until it has sent `waves`. Started again after that, it counts afresh.
- A wave that can't go yet (MAX NEAR TARGET or `max_total` reached, or all its formations still out) waits, and the set tries again every 5 seconds.
- Switching a set off stops new waves. Waves already out walk on and fight. The same goes for `mission_waves` and `["waves", "mission", "off"]`.
- Each set keeps 2 to 5 formations of `size` BETA ready off the map, reused once dead and out of sight: `max_alive` / `size` rounded up, plus 1, and no more than `waves`. A `size` of 500 with a `max_alive` of 600 is 3 formations, 1500 BETA. All your sets together can keep at most 4000 BETA ready, the ones that are switched off too.
- The director runs on the host. In multiplayer every pilot sees the same waves.
- Your sets don't change the mission's own waves. `wave_size`, `wave_gap` and the other `wave_` changes apply only to those.

### When the game refuses a file

| The game says | Fix |
| --- | --- |
| The mission has its own pace called X: name your wave set something else | The set's name is one of the mission's paces (its sheet's `paces`). Rename it, and the spawn points and events that name it. |
| X: this mission has no BETA side of its own: put a BETA SPAWN on the map for it | An open map: add a `spawn` with `"pace": "X"`, or one with no `pace`. |
| X: this map has no waves of its own: give it a wave set (WAVES) | A `spawn` on an open map with no wave set in `director`. Add a set (the MAP page: the spawn point's MAKE A WAVE SET FOR IT button), or take the spawn out. |
| X: this mission has no line of its own: send the waves at the flight or a point | `"toward": "line"` or `"hold"` on a mission with no waves of its own. Use `"flight"` or `[x, z]`. |
| Your wave sets keep N BETA ready off the map, more than 4000 | Make the waves smaller, lower `max_alive`, or use fewer sets. |
| E: waves names one of your wave sets (...) or mission, not X | An event's `waves` action names a set that isn't in `sets`. |

## Placing units, spawn points and defences

In the game, DEVELOPER MENU > MISSION BUILDER > UNITS does the same thing on the tactical map, and writes the same `"place"`. When it gives one of your units an arrival time, it also writes an event with the id `arrive_<unit id>`, which brings the unit on at that time. Times the game writes count from the start of the fight: `{"reached": <the mission's first beat after the start_ ones>, "t": 300}`. Keep those events if you edit a file the game wrote. A Laser-class group, Heavy Laser-class or Fort-class of yours has a REPEATS row there (`repeat_s`); a Heavy Laser-class or Fort-class also has ARRIVES (at the start, at a time, or on an event: `"reserve": true`, and at a time the `arrive_` event with `raise`). ADD > RESPAWN POINT places a `respawn`.

Its EVENTS tab builds the same `"events"` from plain choices: a WHEN (a time, kills, losses, or someone reaching a point you pick on the map), an optional AFTER (an earlier event), and a DO (bring on a reserve, an order, wake a herd, switch waves, a CP line, an objective, a supply drop, barrage or bombers, win or lose). Its WAVES tab builds `"director"` (see "Your own waves" above). An event it can't show as choices, such as one with several conditions, is still listed and kept; edit that one in the file.

`"place"` and `"events"` go inside `"changes"`, like the other changes; the game refuses them anywhere else. `examples/seawall-relief-column.json` has both.

`"place"` changes what is on the map. The mission still runs on the game's own systems: placed tanks are the game's allied units, placed BETA are the game's herds, and placed spawn points feed the game's own wave director.

```json
"place": {
	"add": {
		"west_reef": {"kind": "spawn", "at": [-5200, -12400], "pace": "surge"},
		"reserve_tanks": {"kind": "ally", "type": "mbt", "at": [300, -8300], "count": 4, "face": 0, "orders": "hold"},
		"reef_herd": {"kind": "herd", "at": [0, -12000], "count": 200, "mix": "heavy", "reserve": true},
		"centre_point": {"kind": "defence", "prefab": "strongpoint", "at": [-600, -8900], "facing": 0}
	},
	"update": {"ally:wall_4": {"at": [200, -8750]}},
	"remove": ["defence:0"]
}
```

Positions are `[x, z]` in metres: x east, z south (so a more negative z is further north), within 13000 of the map's middle. The sheet's `places` say where the towns, the base and the mission's waypoints are: on THE SEAWALL the sea and the wall are in the north (`beach_c` at z -9400, `wall_top` at -8800), the Shiomi towns and THE WORKS are about 4 km south of the wall, and inland goes on south from there. The flight's `start_1` (0, -3000) is a good point to bring units up from "behind the towns". Name each added item with letters, numbers and underscores.

| Kind | Fields |
| --- | --- |
| `ally` | `type`: `mbt`, `ifv`, `spg`, `howitzer`, `mlrs`, `truck`, `jeep` or `a10` (A-10 Thunderbolts: they stand 380 m apart along a line, like THE SEAWALL's own on the wall, and hover in when given `from`); `at`; `count` 1 to 12; `face` in degrees, 0 north (toward the sea on THE SEAWALL), 90 east; `orders`: `hold` (stays at `at`), `advance` (pushes on toward the BETA, stopping about 900 m short of them), `patrol` (round about its point, or round its `route` if it has one) or `convoy`; `route`: 1 to 8 `[x, z]` points, for `convoy` (which needs it) and `patrol`; `speed`: the fastest it drives, on roads and off, 2 to 34 m/s (27.8 is 100 km/h), never over its own top speed and not for a `howitzer` or an `a10` (left out: a `truck` does 108 km/h on a road, a `jeep` 120 and an `mlrs` 90, and 50 to 70 km/h across country); `waits`: true for a convoy that stays parked until an event's `["ally_order", "op_<name>", "drive"]`; `from`: `[x, z]` to drive in from there first. With `"reserve": true` it arrives only when an event's `["ally_spawn", "op_<name>"]` calls it. Events call it `op_<name>`. **A convoy** drives from `at` through its `route` in a column, straight from point to point, and stops at the last. It shoots at what comes near but never stops to fight, so it needs an escort. Without a `speed`, trucks drive at 54 km/h and tanks at 47, so 5 km takes trucks about 5 and a half minutes. An `mbt`, `ifv`, `spg`, `mlrs`, `truck` or `jeep` can drive one. Keep its way out of the sea and off steep slopes. |
| `herd` | `at`; `count` 10 to 2000 (the game's own packs are 300 or more); `mix`: `light`, `mixed` or `heavy`; optional `grappler`, `warrior`, `destroyer`: that class's share of the herd, 0 to 0.6, over the mix's (Tank-class makes up the rest); optional `tank`: the Tank-class share, 0 to 1, 0 for none (the classes left out fill the rest); optional `lasers`: 0 to 32 Laser-class with it, on top of `count`; optional `classes`: a mod's own BETA classes, `{"mymod_bulwark": 0.5}`: how much of the herd's BETA of the class it's based on are that class, 0 to 1 (`BETA CLASSES` in the modding guide; everyone who flies it needs the mod, and without it the mission won't load); optional `spread`: 0.4 to 3, how widely it's spread out (1 is the mission's usual for its size). It waits asleep and unseen until a TSF comes within 1.2 km of it, then the whole herd attacks. Optional `orders`: `hold` (awake and in sight from the start, standing at its point) or `advance`, which needs `route`: 1 to 8 `[x, z]` points it walks to in order from the start of the fight, at about 10 m/s, holding at the last one. Its BETA still break off at any TSF that comes within reach. Leave `orders` out for the sleeping herd. With `"reserve": true` it stays off the map until an event releases it; with `orders` it then holds where it formed up, or walks its route. Optional `ramp`: `{"add": 50, "every": 30, "max": 800}`: once the herd is on (woken, the fight started, or released), every `every` seconds (15 to 600) up to `add` more BETA (10 to 500) join it while it has fewer than `max` alive (more than its `count`, at most 2000); they come up out of every pilot's sight and walk on with it. Optional `repeat_s` (60 to 1800): every that many seconds a fresh copy of the herd at its point: its dead come back there and it sets off on its route again (a reserve without `orders` is launched again by the wave director). It waits while the old herd is still mostly whole in a pilot's sight. Nothing grows or repeats while 2000 BETA are awake on the map. Optional `height` (20 to 2000): it falls onto `at` from that many metres up (see "BETA from above"). Events call it `op_<name>`. |
| `laser` | `at`; `count` 1 to 32. A Laser-class group on its own, up and firing from the start. With `"asleep": true` it isn't there until an event's `["wake", "op_<name>"]`. Optional `repeat_s` (60 to 1800): once it loses any of its Laser-class, they all stand whole again at its spot that many seconds after the first loss, but only once no pilot is within 1.6 km of the spot (it waits until then). Optional `height` (20 to 2000), as a `herd`'s. |
| `heavy` | `at`; optional `face` in degrees (left out: it faces the flight's start). One Heavy Laser-class, firing from the start. At most 4. Optional `repeat_s` (60 to 1800): that many seconds after it's killed, a fresh one at its spot, but only once no pilot is within 2.5 km of the spot (it waits until then). Optional `"reserve": true`: not there at the start; an event's `["raise", "op_<name>"]` brings it up (its first shot about 8 seconds later). |
| `fort` | `at`; `count` 1 to 3 (side by side, 140 m apart); optional `face`. `"awake": true` hunts from the start, or as soon as it arrives. **Left out, it is asleep** and stands still until a pilot is within 1.2 km, even one that arrives on an event, so write `"awake": true` unless you want that. The MISSION BUILDER writes it into every Fort-class put down there. At most 6 placed in all. Optional `repeat_s` and `"reserve": true`, as a `heavy`'s: each Fort-class of the group comes again at its own place on its own, and `["raise", "op_<name>"]` brings up the whole group. |
| `big` | `at`; `beta`: which one; optional `face` in degrees (left out: it faces the flight's start). A big BETA. **These are prototypes for modders to build on, not finished enemies.** `beta` is `tunneler` (comes up out of the ground and lets BETA out), `spitter` (spits from range and has a long whip), `artillery` (shells from up to 3 km that leave gas), `fort_laser` (a Fort-class with nine lasers; model by depibon), `aberrant_alpha` or `aberrant_brute` (big, fast Tank-class), `reaver` (a TSF-shaped BETA), or the id of one a mod adds (`Big BETA` in the modding guide; everyone who flies it needs the mod, and without it the mission won't load). Awake from the start; `"asleep": true` sleeps until a pilot is within 1.2 km. It can't be held back as a reserve or come again. At most 12. |
| `generator` | `at`; `count` 10 to 300: how many BETA it keeps round it; `rate` 6 to 600: how many a minute come up while there are fewer. All Tank-class, or `grappler`, `warrior`, `destroyer`, `tank` and `classes` as for a herd. Optional `total` (10 to 20000): how many come up in all after the first herd; left out, there's no end. Optional `"off": true`: nothing there until an event turns it on. Optional `"hole": false`: no hole is drawn. At most 8. See "A BETA generator". |
| `defence` | `prefab`: `strongpoint`, `bunker`, `pillbox`, `hmg`, `autocannon`, `heavy`, `mortar`, `rockets`, `mortar_battery`, `heavy_battery`, `command` or `ammo`; `at`; `facing` in degrees. |
| `spawn` | `at`; `pace`: one of the mission's paces or one of your wave sets (`director`), or leave it out for all of them. BETA waves form up at these points instead of the director's own, taking them in turn. A point in sight of anyone is moved back until it isn't. It can be in the sea on any map: the wave forms up in the water and wades ashore (from 1.5 km out at 15 m/s, about two minutes). The mission's own waves walk in at about 10 m/s (a wave set of yours at its `speed`, 15 if left out), so the distance sets the pace: 1.5 to 3 km from the defence plays like the mission's own waves, while 9 km out each wave takes 15 minutes to arrive. |
| `fcp` | `at`; optional `face` in degrees (0 north, 90 east: the way its open front faces). A forward command post: a one-bay reloading frame with a command bunker and a radio mast 24 m behind it. Any pilot who stands still in its bay for 6 seconds is repaired, rearmed and refuelled, and can change their loadout there. With `"respawns"` on, a lost pilot's fresh TSF comes out at the one nearest where they fell. BETA attack the bunker when they get near it, and the pilots are told when it is hit and when it is lost. With a whole herd of 600 on it and nobody helping it falls in under a minute, so give the pilots time to get there and something to hold with: a `defence` or tanks beside it. A lost one takes no refit and no respawn for the rest of the mission. Losing it ends the mission only if you say so: `"loss": {"of": "post:op_<name>", "pct": 100}` with `["lose"]`. At most 4. |
| `farp` | `at`; optional `face` in degrees (0 north, 90 east: the way its open front faces); optional `service`: `full` (the default) or `none`. A forward arming and refuelling point: the `fcp`'s reloading frame with a fuel bowser and an ammunition truck beside it. With `full`, any pilot who stands still in its bay for 6 seconds is refuelled, repaired and rearmed, and can change their loadout there. With `none` it only stands there, as the FARPs on the game's own maps do. Lost pilots never come out of it. BETA attack its ammunition dump, 24 m behind it, as they do an `fcp`'s bunker, and with the dump gone it takes no refit. `"loss": {"of": "post:op_<name>", "pct": 100}` sees that. The AI wing doesn't use it. At most 4. |
| `supply` | `at`; optional `face` in degrees (the way its rack slides out); optional `load`: `rifles` (the default: six Type 87s on its rack), `melee` (a shield and two swords) or `fuel` (a fuel tank, two and a half fills). `rifles` and `melee` also hold 4 magazines, 60% of a pylon load and three quarters of a tank of propellant, as a supply drop's do. It is on the ground from the start and nothing can destroy it. Stand still by it to open it. Optional `refill_s` (30 to 1800): that many seconds after someone first takes something from it, everything is back in it, as often as you like; what's left can be taken meanwhile, and the pilots see the time left. The MISSION BUILDER puts new ones down with 180. Leave it out and it is used once. AI wingmen low on rounds or fuel use it when it's within 1.5 km. At most 8. |
| `start` | `at`; optional `face` in degrees (0 north, 90 east: the way the flight looks). The start point: the flight starts here in place of the mission's own pad, hangar or carrier, already in its TSFs, side by side 60 m apart (each one moved clear of a building it would stand in). With `"insertion": "orbital"` the drop lands here. The hangar and the flight out are skipped, and the fight's clock (`"reached": "<fight_beat>"`) starts once the flight is on the ground. At least 1.2 km from any BETA, or the fight starts at once. One at most. |
| `respawn` | `at`; optional `face` in degrees (0 north, 90 east: the way the TSF faces). A respawn point: a lost pilot's fresh TSF comes out at the respawn point or forward command post nearest where they fell. Nothing is built there, so there is no refit. It does anything only with `"respawns"` on (or a `"pvp"` mode). At most 8. |
| `pod_drop` | `at`. A pod drop point: an AI pilot carrying an ejected pilot's pod takes it to the nearest one, and a pod set down within 160 m of it is saved, a player's carry too. One with BETA within 300 m is passed over for the next nearest; with none left they go where they would without any. In the sea it does nothing. Nothing is built there. At most 8. |
| `flight` | `at`; optional `count` (2 to 4 TSFs, 4 if left out), `face` in degrees, `orders` and what they need. A friendly AI flight of the game's own AI wingmen, in the AI's own TSF with the wing's loadouts, standing at its point at the start. `orders`: `"hold"` (the default: it stays and fights what comes), `"patrol"` with `route` (1 to 8 `[x, z]` points: from the start of the fight it flies them round and round, setting down to fight the BETA it meets and flying on once they're dealt with; one point: it flies there and holds), `"escort"` (it flies with the player's flight and sets down beside it when it stops), `"attack"` with `target` (the name of one of your own `herd`s: it flies at that herd wherever it has got to and fights it; once the herd is gone it holds where it is). `speed`: how fast it flies on a patrol or to its attack, 60 to 200 m/s (110, about 400 km/h, if left out). `callsign`: its name on the HUD and the map, 12 letters at most (`"TSURUGI"`, or one you make up); left out, or if the player's flight has the same one: a free one. `class` as an `enemy_tsf`'s, for all of them (left out: a VETERAN, two PILOTs and a ROOKIE). `loadout`, `armour` and `essential` are below the table. At most 2 flights. |
| `enemy_tsf` | `at`; optional `count` (1 to 12, 4 if left out), `class` (`ROOKIE`, `PILOT`, `VETERAN`, `ACE` or `KENSEI`: how good they are, `PILOT` if left out), `face` in degrees, `orders`, `route`, `runs` and `reserve`. A group of enemy TSFs, the ones INTERCEPT has: red, called UNKNOWN on the HUD. `orders`: `hold` (the default: landed at `at`), `patrol` (round and round its `route`), `route` (flies its `route` once and is gone at the last point) or `attack` (comes for your flight). Whatever its orders, a group fights once one of your TSFs is in sight within 1.4 km of it, or hits it. They fight your flight, your `flight`s and BETA that come at them; tanks, trucks and defences they leave alone. `runs` (true if left out): with half of them or their leader down, the rest run for it. One that is 3.5 km clear of every TSF of yours got away. With `false` they fight to the last. With `"reserve": true` they aren't there until an event's `["tsf_spawn", "op_<name>"]`. As many as your flight has, at `PILOT`, is a fair fight. `loadout`, `armour` and `essential` are below the table. At most 12 in all, and none on a mission that has enemy TSFs of its own. |

**What a `flight` or an `enemy_tsf` carries, and how much it takes.** Each is for every TSF in the group; for one special pilot among others, place a group for them alone (an `enemy_tsf` can be 1, a `flight` is 2 at least).

- `loadout`: `"gun_sweeper"` (four machine guns), `"heavy_sweeper"` (57 mm autocannons on the pylons), `"storm_vanguard"` (shield, gun and sword), `"cadet"`, or one a mod adds. Or a fit of your own as an object, e.g. `{"hand_sword": "both", "pintle": "t87"}`: the easy way is LOADOUT: YOUR OWN in the MISSION BUILDER, which copies your TSF's weapons. A player without the mod a loadout comes from sees the usual one.
- `armour`: 0.25 to 10. 2 means every hit does half its damage. A Laser-class beam, a Destroyer-class running over them, or being pulled down and eaten still kills.
- `essential`: `true` for a TSF the story needs. It is hurt and knocked down like any other, but never lost. Don't make winning depend on shooting down an essential enemy.

`"lasers": false` and `"forts": false` take away the mission's own; ones you place stay. Placed Laser-class (groups and herds' `lasers` together) are at most 128. **They cost performance:** every player's PC, the host's and each guest's, works through every Laser-class all the time, near or far, firing or not. The cost is on the processor and grows with the number. Up to 32 is light. Go past that only when the mission needs it, and try it on a weak PC before you share it. The audit warns past 32. A Laser-class group, Heavy Laser-class or Fort-class that comes again (`repeat_s`) counts once: its fresh one takes its place. `examples/ashfall-come-again.json` has two respawn points, a Laser-class group and a Heavy Laser-class that come again, and a Fort-class pair that arrives at 3:00.

Mind the live AI cap: at most 320 BETA think one by one at once (200 on THE SEAWALL), and 100 of those places go to BETA near the pilots. Herds that wake together past that move as one mass and wait, so fights away from the pilots stall. Keep herds that are there from the start 1500 m or more apart, or hold some back as reserves. The check's `warnings` names herds close enough together to pass it. One big herd by itself is fine, and reserves aren't counted.

The sheet's `places` lists the map's named towns and cities, its base and its waypoints, each with its `[x, z]` and, for a town or city, its radius `r` in metres. Use them for anything the player names by place: "if the BETA reach Shiomi" is an `enter` with `who` `beta` at SHIOMI's `at` and `r`. A city can be wide (MANO's `r` is 2500): use a smaller `r` for one spot in it.

To move or remove the mission's own units, use the ids in `operations/<mission>.json` in this folder (`units`), and set `"seed": 1`: the ids belong to that seed. An `update` on the mission's own units changes only these fields: `type`, `at`, `count`, `face`, `orders` (an ally); `at`, `count`, `mix`, the class shares, `spread`, `lasers` (a herd); `prefab`, `at`, `facing` (a defence). `from` and `reserve` are accepted and ignored there, and `orders` or `route` on the mission's own herds are refused. A unit marked `"locked": true` is part of the mission's story: you can move it but not remove it.

## Events

`"events"` makes things happen when conditions are met: chained orders, reinforcements, and your own win and lose conditions. Limits: at most 128 events and 64 placed items, an `every` of at least 5 seconds, and `times` only together with `every`. Keys starting with `_` (comments) are allowed at the top level only; inside `changes`, a placed item or an event, any unknown key (a `_note` too) is refused.

```json
"events": [
	{"id": "surge_on", "when": {"reached": "town_surge", "t": 5}, "do": [["say", "st_sw_cp_hold"]]},
	{"id": "reserve_in", "after": ["surge_on"], "when": {"t": 40}, "do": [["release", "op_reef_herd"]]},
	{"id": "tanks_lost", "when": {"loss": {"of": "ally:op_reserve_tanks", "pct": 100}}, "do": [["lose"]]},
	{"id": "enough", "after": ["reserve_in"], "when": {"kills": 250}, "do": [["win"]]}
]
```

An event fires once, when every condition in `when` holds. `do` is a list of actions, run in order. The player can edit an event in the MISSION BUILDER when it has one condition and at most 4 actions; split a longer one into two events with the same `when`. `t` counts from the mission's start, and that clock includes the hangar and the flight out: THE SEAWALL's fight starts about two minutes in. With `"reached": <beat>`, `t` counts from that beat instead, so "five minutes into the hold" is `{"reached": "town_hold", "t": 300}`. With `after` (earlier events, listed first) it counts from when those fired.

The sheet lists the beats in order. Those starting with `start_` are the hangar, the launch and the flight out; the fight begins at the next one. On THE SEAWALL the hold countdown starts at `town_hold`. **On the HUD.** `"show": "HOLD OUT"` on an event puts those words (up to 24 letters) on every pilot's HUD while the event is waiting, with what its condition waits for: a countdown for `t`, or a count such as `120 / 500` for `kills`, `loss`, `arrive`, `saved` and `civ_dead`. It goes when the event fires. With `after` it comes up once those have fired, and with `reached` once that stage starts. The countdown turns amber for its last 10 seconds. Four at once at most, in the file's order. The event needs one of those conditions, or an `every` (then it counts down to the next time).

**Chance.** `"chance": 50` gives an event 50 chances in 100 (1 to 99) of happening when its moment comes; an event with `every` rolls each time. `"one_of": "AMBUSH"` on two or more events is a group: one of them is picked each flight, evenly, and the others never happen. An event uses one or the other. Every pilot's game has the same luck, and it is rolled anew for each flight, whatever `seed` says. An event `after` one that doesn't happen never happens either, and a `show` for one that won't happen isn't shown. Always leave a way to win and to lose that doesn't go by luck.

**Mission keys.** Every player has four keys for custom missions, MISSION KEY 1 to 4: the numpad's 1 to 4, unless they changed them in SETTINGS > CONTROLS. What they do is up to the mission:

```json
{"id": "call_tanks", "when": {"key": 1}, "show": "CALL THE TANKS", "do": [["ally_spawn", "op_reserve_tanks"]]},
{"id": "call_supplies", "when": {"key": 2, "t": 60}, "every": 180, "times": 3, "show": "CALL SUPPLIES", "do": [["supply_drop"]]}
```

Any pilot can press it, and it happens for everyone. A press before the rest of `when` holds does nothing. With `show`, the row is on the HUD while the key does something, and each pilot sees their own key next to it. One press never sets off two events where one is `after` the other. With a controller or in VR, the key is at the top of the quick menu while it does something. The builder's A KEY IS PRESSED.

To repeat an event, put `"every": 60` and `"times": 5` on the event itself, next to `when` and `do`: after it fires, it fires again 60 seconds later while `when` still holds, 5 times in all (without `times`, for the rest of the mission). The first firing is at its `t`; the repeats count from the one before.

| Condition | Meaning |
| --- | --- |
| `"t": 30` | Seconds since the mission started, since the `reached` beat, or since its `after` events fired. |
| `"beat": id` / `"reached": id` | The mission's beat is running now / has been reached. Beat ids are in the mission's sheet. `"reached"` alone is the builder's A STAGE STARTS: the moment that stage begins. |
| `"enter": {"who", "at", "r"}` | `who` (`player`, `flight`, `beta`, `ally:<name>` or `tsf:op_<name>`; left out: `player`) is within `r` metres of `at` (`r` left out: 250). `beta` counts only awake BETA. Your own added units are `ally:op_<name>`. |
| `"loss": {"of", "pct"}` | At least `pct` % (left out: 100) of `of` is lost: `ally:<name>` (the sheet's units; your own are `ally:op_<name>`), `group:op_<name>` (a herd or Laser-class group of yours), `group:<group>` (one of the mission's own, the sheet's `groups`), `post:op_<name>` (an `fcp` or a `defence` of yours: how damaged it is, 100 is destroyed), `fort:op_<name>` (Fort-class of yours, or a `big` that is a `fort_laser`: how many of them have been killed; one that comes again counts once), `heavy:op_<name>` (a Heavy Laser-class of yours: killed), `tsf:op_<name>` (a group of enemy TSFs of yours, shot down or got away, so 100 is none left), `tsf` (all of them together, the ones still to come too, but not a group whose event didn't come up this flight) or `flight`. For vehicles, TSFs and Fort-class the `pct` is rounded up to whole ones: 60% of 8 tanks is 5. |
| `"arrive": {"of", "pct"}` | At least `pct` % (left out: 100) of a convoy of yours (`ally:op_<name>`) is at the end of its route, counted from what it set out with; or that much of a group of enemy TSFs got away (`tsf:op_<name>`, or `tsf` for all of them): past the end of their route, or clear of you once they ran. |
| `"kills": n` | The flight has killed n BETA. |
| `"superior": "dead"` | BLACK MARROW: the Superior is dead. |
| `"gates": n` | BLACK MARROW: n of the living gates have been shot open, any of them (13 in all). |
| `"depth": m` | BLACK MARROW: the deepest of the flight is m metres below the rim. The Superior is about 2,000 m down. |
| `"key": n` | A pilot presses MISSION KEY n (1 to 4) while the rest of `when` holds. See "Mission keys" below. |
| `"objectives": "done"` | Every one of your own `objectives` that counts, of those added so far, is done. It holds a moment before the mission is won, so this event can add the next ones. |
| `"saved": n` / `"civ_dead": n` | THE SEAWALL's evacuation: civilians out / dead. |

| Action | Meaning |
| --- | --- |
| `["say", line(, delay s(, expiry s))]`, `["urgent", line]` | A radio line (`say` can wait `delay` seconds, and is dropped if it still hasn't gone out `expiry` seconds after it was due): one of CP's general lines below (any mission), or the mission's own voiced lines (`voiced_lines` in its sheet). No new text. |
| `["pilotsay", line]` | One of the flight's AI pilots says a short line in their own voice, whoever is flying and has it recorded. The lines are under "Pilots' general lines". With no AI pilot in the flight, nobody says it. |
| `["objective", "TEXT", [x, z], ring]` | A new objective: its words on the HUD, in capitals like the game's, and the marker at `[x, z]`, with a ring of `ring` metres round it (50 to 3000, 300 if left out). The AI flight lead flies there. |
| `["objective", "TEXT"(, key line(, note))]` | The words alone: the marker stays where it is. The optional key line and note are shown with it. |
| `["obj_add", "<id>"]`, `["obj_done", "<id>"]`, `["obj_fail", "<id>"]` | Add one of your `objectives`, or mark it done or failed. See Several objectives. |
| `["mark", [x, z], "NAME", ring]` | Mark a place: it becomes the waypoint on every pilot's HUD and map, under that name (up to 24 letters, `WAYPOINT` if left out), with a ring of `ring` metres round it (50 to 3000, 300 if left out). The AI flight lead flies there too, and fights from the edge of a herd that's on it. In place of `[x, z]` it can be a unit of yours, `"ally:op_<name>"`: the mark goes along with it. It stays until the next `mark` or an `objective` with a place, an `unmark`, a win or a loss, or the flight home. On an open map the wing follows the host's TSF, so only the marker moves. CP's lines that say "the marked waypoint" or "waypoint Bravo-3" mark nothing by themselves, so send a `mark` with them. |
| `["unmark"]` | Take your mark away: the marker and the AI flight lead go back to the mission's own. While a mark is up, a stage of the mission's that waits for the flight to reach a place (`start_farp_go` on THE SEAWALL) goes on waiting, unless you go there yourself. |
| `["release", "op_<herd>"]` | Bring on a reserve herd: it forms up at its point and attacks. On ASHFALL, SADO ISLAND and the `open_` maps it goes after your flight; on the other missions, at their own line. With `orders` it holds or walks its `route` instead. It never forms up within 1.9 km of a pilot: it starts up to 2.25 km farther out instead (allow for the longer walk), or waits until there's room. |
| `["raise", "op_<name>"]` | Bring up a Heavy Laser-class or Fort-class of yours that has `"reserve": true`. It comes up at its spot, whoever is near. |
| `["tsf_spawn", "op_<name>"]` | Bring on a group of enemy TSFs of yours that has `"reserve": true`. They fly in at their point. |
| `["waves", set, "on"]`, `["waves", set, "off"]` | Start or stop one of your wave sets (`director`). Started, its first wave comes after its `first` seconds and it sends its `waves` afresh. `"mission"` in place of a set starts or stops the mission's own waves, and `"op_<name>"` a BETA generator of yours. Stopping sends nothing new; waves already out go on. The builder's SWITCH WAVES. |
| `["ally_spawn", "op_<unit>"]` | Bring on a reserve allied unit (from its `from` point, if it has one). Tanks drive at about 45 km/h, so each kilometre from `from` to `at` adds about 80 seconds. |
| `["ally_spawn", "<the mission's own reserve>"]` | Bring on one of the mission's own reserves sooner than its story does. THE SEAWALL has one, `a10`: its three A-10 Thunderbolts, which fly in through the city and park on the middle of the wall. Without this they arrive at the mission's surge. Their own radio calls (CP announcing them, and the flight lead's reply) move with them. |
| `["wake", group]` | Wake a herd that sleeps: yours (`op_<name>`) or one of the sheet's `groups`. A Laser-class group of yours with `"asleep": true` comes up on it. |
| `["teleport", "op_<name>", [x, z](, height)]` | Put what's left of a herd or Laser-class group of yours at `[x, z]` at once, on the ground, or falling from `height` metres (20 to 2000). See "BETA from above". The builder's MOVE A HERD. |
| `["advance", group, to(, speed(, from(, stop)))]` | Send a herd in. `to` is required: a place name, `[x, z]` or `"flight"` (wherever the flight is now); `speed` m/s (18), `from` m (puts it that far out first), `stop` m (it halts that far short). `["advance", group]` alone does nothing. |
| `["ally_order", "op_<name>", "advance"(, place)]` | Orders for allied units: `hold`, `advance`, `retreat` or `patrol`, with an optional place. `retreat` with a place falls back to it; without one, 800 m away from the BETA. It can also order the mission's own units, by their sheet ids without `ally:`. For a convoy of yours: `["ally_order", "op_<name>", "drive"]` sends it off, or on again, and `["ally_order", "op_<name>", "stop"]` halts it on the road. |
| `["supply_drop"]` | Supply containers land by the flight about a minute later, on any map. `["supply_drop", place, how many]` sends them to a place name or `[x, z]` (3 if left out). A TSF that stands at one opens it and rearms. Laser-class that can see them on the way down shoot at them. ASHFALL and SADO ISLAND have no other resupply, and a flight that keeps fighting is out of rounds in about 6 minutes, so bring one every few minutes. |
| `["barrage", unit, place, radius, seconds]` | A fire mission: the allied battery `unit` shells `place` (a place name or `[x, z]`) for `seconds`, its shells falling within `radius` metres of it. `unit` is a `howitzer`, `spg` or `mlrs` of yours (`op_<name>`), or the mission's own battery by its sheet id without `ally:` (`battery_guns`). The bare `["barrage"]` does nothing. |
| `["bombers", group, eta]` | Bombers onto a BETA group's formations, arriving in `eta` seconds. The bare `["bombers"]` does nothing. |
| `["alarm", path, dB, full s, dB after(, length s)]` | A warning sounding in the cockpit. It needs a track path and its timing. |
| `["packsay", speaker, caption(, clip(, urgent))]` | An own radio line: the caption (up to 200 letters) with an optional sound. `speaker`: `CP`, or `@` and the id of a speaker, yours or a ready-made one. Any other name shows as you write it, up to 12 letters. The clip is one of the mission's own sounds (`own:<id>`) or a file in a mission pack's audio folder. See Own radio lines. `["sound", clip(, place or [x, z](, dB))]` plays a pack sound (dB -40 to 12). See MODDING.md, "A pack's own music, radio lines and sounds". |
| `["music", "<track>"]` | Play one of the game's tracks in place of the music now playing, which fades out under it. It loops until another `music` or a `music_out`. The tracks: `res://audio/music/running_out_of_time_1.mp3` (RUNNING OUT OF TIME), `res://audio/music/running_out_of_time_2.mp3` (RUNNING OUT OF TIME (II)), `res://audio/music/last_stand_1.mp3` (LAST STAND), `res://audio/music/last_stand_2.mp3` (LAST STAND (II)), `res://audio/music/brass_and_steel.mp3` (BRASS AND STEEL), `res://audio/music/break_the_heavens.mp3` (BREAK THE HEAVENS), `res://audio/music/were_going_under.mp3` (WE'RE GOING UNDER), `res://audio/music/decisive_final_hit.mp3` (DECISIVE FINAL HIT), `res://audio/music/ndiv_city_is_breached.mp3` (THE CITY IS BREACHED), `res://audio/music/burn_the_horizon_1.mp3` (BURN THE HORIZON), `res://audio/music/the_shore_is_burning_1.mp3` (THE SHORE IS BURNING), `res://audio/music/landfall.mp3` (LANDFALL), `res://audio/music/hl_dread.mp3` (DREAD), `res://audio/music/siege_pulse.mp3` (SIEGE PULSE), `res://audio/music/rescue_1.mp3` (RESCUE), `res://audio/music/rescue_2.mp3` (RESCUE (II)), `res://audio/music/le_poids_du_silence.mp3` (LE POIDS DU SILENCE), `res://audio/music/neverdieinvain2.mp3` (NEVER DIE IN VAIN), `res://audio/lounge_music/NDIV-Battle1.mp3` (BATTLE I), `res://audio/lounge_music/NDIV-Battle2.mp3` (BATTLE II), `res://audio/lounge_music/NDIV-Battle3.mp3` (BATTLE III), `res://audio/lounge_music/Phrygian_Assault.mp3` (PHRYGIAN ASSAULT). The builder also writes each track's own start, loop and level after the path, as the game's stories play it (`["music", path, from s, loop from s, loop to s, dB]`; a loop to of 0 loops the whole track). |
| `["music_out", 6]` | Fade the track out over that many seconds (left out: 4), and bring the mission's own music back. |
| `["surge"]` | BLACK MARROW: the BETA in the tunnels come at the flight from all round. Not with `tunnel_beta` at 0. |
| `["win"]`, `["lose"]` | End the mission as won or lost, whatever its own objective says. The flight goes home first (about a minute); on the open maps the debrief comes about 15 seconds later. The first ending to fire counts, and no event fires after it. |

## Several objectives

`"objectives"` in `"changes"` puts a list of the mission's own on the HUD, in place of its one objective. Events get them done. "Hold the FARP while the trucks get out, and kill 100 BETA if you can":

```json
"objectives": {"list": [
	{"id": "farp", "words": "HOLD THE FARP", "at": "post:op_farp_1"},
	{"id": "convoy", "words": "GET THE TRUCKS OUT", "at": "ally:op_trucks", "ring": 200},
	{"id": "kills", "words": "KILL 100 BETA", "optional": true}
]},
"events": [
	{"id": "out", "when": {"arrive": {"of": "ally:op_trucks", "pct": 50}}, "do": [["obj_done", "convoy"], ["obj_done", "farp"]]},
	{"id": "farp_lost", "when": {"loss": {"of": "post:op_farp_1", "pct": 100}}, "do": [["obj_fail", "farp"]]},
	{"id": "trucks_lost", "when": {"loss": {"of": "ally:op_trucks", "pct": 66}}, "do": [["obj_fail", "convoy"]]},
	{"id": "shot", "when": {"kills": 100}, "do": [["obj_done", "kills"]]}
]
```

| Field of an objective | Meaning |
| --- | --- |
| `id` | Its name for the events: letters, digits and `_`, 32 at most. |
| `words` | What to do, up to 40 letters. Shown in capitals. |
| `at` | Its marker: `[x, z]`, `ally:op_<name>` (it goes along with the unit), `fort:op_<name>` (it goes along with your Fort-class or Fort-Laser, the nearest one alive of several), `heavy:op_<name>` (a Heavy Laser-class of yours), `post:op_<name>` (an `fcp`, a `farp` or a `defence` of yours) or one of the sheet's places. Left out: no marker. BLACK MARROW takes none. |
| `ring` | The marker's ring in metres, 50 to 3000, 300 if left out. |
| `optional` | `true`: shown as optional, and it never wins or loses the mission. |
| `start` | `false`: it's not there until an event does `["obj_add", "<id>"]`. |

- At most 12 in a mission. The HUD shows 4 at a time and says how many more there are. The mission board and the briefing list the ones that are there from the start.
- `"win": "all"` (left out: this) wins the mission once every one that counts is done. It waits for one that an event still adds, unless only a loss of the player's side or BETA reaching a place would bring it. `"win": "events"` leaves winning to a `["win"]`.
- `"fail": "lose"` (left out: this) loses the mission when one that counts fails. With `"go_on"` the rest still count, and it's lost only when all of them have failed.
- `["win"]` and `["lose"]` end the mission at once, whatever the objectives say. If the mission ends by its own story with one not done, it isn't won, unless `win` is `events`.
- The first result counts: one that's done can't fail later. `obj_done` on one that wasn't added yet adds it, done.
- For a second part, `"when": {"objectives": "done"}` with `["obj_add", ...]`.
- The first one in the list that's active, counts and has a marker is the main one: the waypoint is on it and an AI flight lead goes there. A `mark` of yours comes before it until `["unmark"]`.
- `["objective", "TEXT"]` words don't show while the list is up.
- With `min_players`, an objective only a missing unit could get done is left out, and a marker on one goes. If that leaves only optional ones, those are needed.

## Own radio lines

`["packsay", "@tank_crew", "Bridge is clear. Move up."]` has a tank crew say it on the radio. Without a sound the words show alone.

**Ready-made speakers**: `@civ_man`, `@civ_woman`, `@civ_elder`, `@civ_child`, `@bus_driver`, `@police`, `@infantry`, `@tank_crew`, `@artillery`, `@medic`, `@tsf_pilot`, `@duty_officer`, `@evac_control`, `@fleet` and `@unknown`.

**Speakers of your own**, and a CP of your own, go in `changes.radio`:

```json
"radio": {
	"speakers": {"kaji": {"name": "LT. KAJI", "role": "cp", "face": "cp_fleet"}},
	"cp": "kaji"
}
```

- `speakers`: 12 at most. The id is lowercase letters, digits and `_`, and a line names it as `@kaji`. `name` is up to 20 letters. `role` is `cp`, `officer`, `civilian` or `military`, and sets the colour of the name. `face` is one of the pictures in operation.schema.json, or `""` for none.
- `cp`: the speaker who is this mission's CP. Leave it out for the game's CP. With one, every CP call goes out under that name as text, because the game's CP recordings are another person's voice.
- `cp_lines`: a sound for a CP call, `{"cp_op_hold_position": "<sound id>"}`. The builder writes it.

**Sounds**: only the builder can bring one in, from a WAV or MP3 file (30 seconds each, 40 sounds and 3 MB in a mission). So write the lines without one, and tell the player to open the mission in the MISSION BUILDER, go to the event, and press USE A SOUND FILE. If a file you're changing has `sounds` or an `own:` id already, keep them exactly as they are.

A line goes out once for everyone, when the host's event fires. Civilians have never been told what the BETA are, so don't have one name them.

## BETA from above

A `herd` or a `laser` group of yours can fall out of the sky, and an event can move one anywhere on the map:

```json
"place": {"add": {
	"first_fall": {"kind": "herd", "at": [0, -900], "count": 300, "height": 600},
	"late_fall": {"kind": "herd", "at": [900, 300], "count": 300, "reserve": true, "height": 900}
}},
"events": [
	{"id": "late", "when": {"reached": "deploy", "t": 90}, "do": [["release", "op_late_fall"]]},
	{"id": "again", "when": {"reached": "deploy", "t": 150}, "do": [["teleport", "op_first_fall", [0, 1200], 500]]}
]
```

- `height` is metres above the ground at that point, 20 to 2000. Left out, they come on the ground as always. They fall as fast as anything does, up to 80 m/s: 500 m takes about 10 seconds, 1000 m about 17.
- A herd with `height` falls when the fight starts. With `"reserve": true` it falls when its event releases it, exactly on its point, even beside a pilot. A Laser-class group with `"asleep": true` falls when it's woken. A herd without `orders` lands awake and attacks: it doesn't wait for a pilot to come near.
- With `repeat_s`, each fresh copy of a herd falls too, once none of the last one is hunting near a pilot. What a `ramp` adds, and a Laser-class group that comes again, come up on the ground.
- In the air they can be seen and shot, but they don't fire and aren't on the sensors. One that's killed falls with the rest and lies where it lands. The fall doesn't hurt them, and they don't hurt what they land on.
- `teleport` takes everyone in the group who is still alive, the ones fighting a pilot too. Then they carry on: a herd with a `route` walks on to its next point from there. A herd that is asleep and moved on the ground stays asleep there. One still held in reserve isn't moved: `release` it first.
- A point off the map is refused. BETA that would come down in a building that's still standing land beside it.
- It works on herds and Laser-class groups you placed, not on the mission's own BETA, wave sets, a Heavy Laser-class or Fort-class.

`examples/ashfall-from-above.json` has all of it: a herd that falls at the start and again at 0:40, one that turns up close by at 1:00, and one that falls at 1:30.

## A BETA generator

A hole that BETA keep coming out of, so there's always a herd round it. For a Hive's tunnel mouth, or a place the flight has to pass or hold.

```json
"north_hole": {"kind": "generator", "at": [0, -900], "count": 100, "rate": 60},
"east_hole": {"kind": "generator", "at": [1200, 200], "count": 60, "rate": 90, "grappler": 0.2, "off": true}
```

- It starts with `count` BETA round it, awake. As they're killed, more climb out one at a time, each at its own moment, about `rate` a minute. When `count` are there again it stops until the next one dies.
- Ones that chase a pilot more than 600 m away no longer count, so more come up behind them, up to half as many again as `count` (at least 10 and at most 100 more).
- `["waves", "op_<name>", "on"]` and `"off"` turn it on and off. Off, what's already out stays and fights. With `"off": true` it starts empty and fills up at its `rate` once it's turned on.
- It can't be destroyed. To end it, give it a `total` or turn it off with an event.
- It isn't a herd: `release`, `wake`, `teleport` and a loss don't take its name.
- A `count` of 60 to 150 suits most places. Several big ones close together cost frame rate on every pilot's PC.
- `"hole": false` is for a spot that already has an opening on the map.

`examples/ashfall-beta-generator.json` has two: one that runs from the start, and one an event turns on at 1:00 and off at 3:00.

## CP's general lines

CP (the control officer) has these lines for any operation on any map. The radio puts the flight's name and "this is CP" in front, so they name no one; say which objective or place on the HUD with `["objective", "TEXT"]`. `cp_op_withdraw` goes to all units. Use the cue in the second column.

| Line | Cue | What CP says |
| --- | --- | --- |
| `cp_op_move_waypoint` | `say` | Proceed to the marked waypoint and hold there until you get further orders. |
| `cp_op_move_objective` | `say` | Your objective is marked on the map. Move up to it and report any contact on the way. |
| `cp_op_hold_position` | `say` | Hold your position. Nothing gets through, and nobody pulls back until I give the order. |
| `cp_op_hold_line` | `say` | Move up to the line and hold it, because the ground units can't stop this on their own. |
| `cp_op_engage_herd` | `say` | A herd is holding at the marked position. Move in and clear it out. |
| `cp_op_sweep` | `say` | Sweep the area around the objective and take out any contacts that are still left. |
| `cp_op_escort_armour` | `say` | Our armour is moving up. Stay with them and keep the BETA off their flanks. |
| `cp_op_fall_back` | `say` | Fall back to the next marked position, and keep firing as you withdraw. |
| `cp_op_new_orders` | `say` | There's been a change of plan. Your new orders are on the map, so get moving. |
| `cp_op_no_lasers` | `say` | Satellite imaging shows no Laser-class anywhere in the area. You're clear to gain altitude, but stay alert. |
| `cp_op_lasers_present` | `say` | Laser-class are active in the area. Stay low and keep out of their line of sight. |
| `cp_op_no_forts` | `say` | Reconnaissance hasn't found any Fort-class with this group, so the heaviest you'll see is Destroyer-class. |
| `cp_op_forts_present` | `say` | Fort-class are confirmed in the area. Keep your distance and leave them to the artillery. |
| `cp_op_big_herd` | `say` | A large herd is heading your way, and it's bigger than anything we've seen today. |
| `cp_op_wave_north` | `say` | The seismic sensors are picking up another wave coming in from the north. |
| `cp_op_wave_south` | `say` | The seismic sensors are picking up another wave coming in from the south. |
| `cp_op_wave_east` | `say` | The seismic sensors are picking up another wave coming in from the east. |
| `cp_op_wave_west` | `say` | The seismic sensors are picking up another wave coming in from the west. |
| `cp_op_wave_sea` | `say` | Another wave is coming ashore from the sea. |
| `cp_op_second_group` | `say` | A second group is moving up behind the first, so be ready for it. |
| `cp_op_quiet` | `say` | The sensors have gone quiet for now. Reload while you've got the chance. |
| `cp_op_more_coming` | `say` | There are more coming up behind this group. Keep the pressure on. |
| `cp_op_armour_coming` | `say` | Reinforcements are on the way. An armoured company is moving up to support you. |
| `cp_op_armour_arrived` | `say` | The armoured division is almost at your position. They'll give you fire support once they're in range. |
| `cp_op_supply_inbound` | `say` | A supply container is inbound to your position. Reload as soon as it lands. |
| `cp_op_artillery` | `say` | Artillery is firing on the marked area. Stay clear until the barrage lifts. |
| `cp_op_bombers` | `say` | Bombers are inbound. Stay clear of the target area until they've finished their run. |
| `cp_op_hold_long` | `say` | Hold for as long as you can. There's no relief on the way yet. |
| `cp_op_hold_five` | `say` | You need to hold out for five more minutes. |
| `cp_op_hold_two` | `say` | Two more minutes and it's over. Keep the line together. |
| `cp_op_hold_one` | `say` | Just one more minute. Hold on. |
| `cp_op_holding_well` | `say` | You're doing well, and the line is still holding. |
| `cp_op_halfway` | `say` | You're halfway through. Keep it going. |
| `cp_op_ally_attacked` | `urgent` | Our ground units are under attack. Get over there and support them. |
| `cp_op_ally_lost` | `urgent` | We've lost one of the armoured units. Protect the ones that are left. |
| `cp_op_line_breaking` | `urgent` | The line's about to break. Get to the gap, now! |
| `cp_op_flank` | `urgent` | They're moving around your flank. Watch your side. |
| `cp_op_civilians` | `say` | There are still civilians in the area, so watch your fire. |
| `cp_op_success` | `say` | The objective is complete. Good work. Form up and return to base. |
| `cp_op_success_held` | `say` | You held the line, and the area is secure. Return to base. |
| `cp_op_withdraw` | `say` | We can't hold this position any longer. Withdraw now. |
| `cp_op_objective_lost` | `say` | The objective is lost. Pull back to base while the route is still open. |
| `cp_op_rtb` | `say` | Return to base, and stay low on the way back. |
| `cp_op_next_waypoint` | `say` | Continue to the next waypoint. |
| `cp_op_wp_reached` | `say` | We have you at the waypoint. Stand by for further orders. |
| `cp_op_off_course` | `say` | You're drifting off course. Check your map and get back on the route. |
| `cp_op_hurry` | `say` | You're behind schedule, so pick up the pace. |
| `cp_op_wait` | `say` | Wait where you are. We're still confirming the situation ahead. |
| `cp_op_proceed` | `say` | You're clear to proceed. |
| `cp_op_regroup` | `say` | Regroup at the marked position before you go any further. |
| `cp_op_launch` | `say` | You're cleared to launch. |
| `cp_op_split` | `say` | Split up and cover both of the marked positions. |
| `cp_op_avoid` | `say` | Go around the marked area. You don't have the numbers to fight what's in there. |
| `cp_op_stealth` | `say` | They haven't noticed you yet. Don't fire unless you have to. |
| `cp_op_cross_line` | `say` | You're about to cross the front line. We can't send help to you beyond that point. |
| `cp_op_leaving_area` | `say` | You're leaving the operation area. Turn back. |
| `cp_op_route_blocked` | `say` | Your planned route is blocked. Use the new route on your map. |
| `cp_op_extract` | `say` | Proceed to the marked extraction point. |
| `cp_op_obj_done` | `say` | That objective is complete. |
| `cp_op_obj_next` | `say` | Good work. Your next objective is on the map. |
| `cp_op_obj_one_left` | `say` | You have one objective left. |
| `cp_op_obj_failed` | `say` | We've lost that objective. Carry on with the others. |
| `cp_op_obj_optional` | `say` | There's another target nearby. Deal with it if you have the ammunition to spare. |
| `cp_op_obj_defend` | `say` | Defend the marked position until you're relieved. |
| `cp_op_obj_destroy` | `say` | Destroy the marked target. |
| `cp_op_obj_search` | `say` | Search the marked area and tell us what you find. |
| `cp_op_obj_search_none` | `say` | If there's nothing there, move on to the next area. |
| `cp_op_obj_rescue` | `say` | A pilot is down near your position. Find them and bring them home. |
| `cp_op_obj_convoy` | `say` | A convoy is about to pass through your area. Make sure it gets there. |
| `cp_op_obj_convoy_safe` | `say` | The convoy has arrived safely. |
| `cp_op_obj_convoy_lost` | `say` | We've lost contact with the convoy. |
| `cp_op_obj_evac` | `say` | The evacuation is still under way. We need you to buy them more time. |
| `cp_op_obj_evac_done` | `say` | The last of the evacuees are out. You can withdraw now. |
| `cp_op_obj_recon` | `say` | We only need to know what's there, so don't start a fight. |
| `cp_op_contact` | `say` | We're picking up BETA near your position. |
| `cp_op_contact_lost` | `say` | We've lost track of the herd. Keep your eyes open. |
| `cp_op_herd_turned` | `say` | The herd has changed direction, and it's now heading for you. |
| `cp_op_herd_passing` | `say` | The herd is going to pass you by. Let it go. |
| `cp_op_underground` | `say` | We're picking up vibrations directly below you. They may be tunnelling. |
| `cp_op_surfaced` | `say` | BETA have come up behind our lines. |
| `cp_op_all_sides` | `say` | They're closing in on you from every direction. |
| `cp_op_last_wave` | `say` | This looks like the last wave. |
| `cp_op_wave_beaten` | `say` | That wave is finished. Another one may follow it. |
| `cp_op_lasers_dead` | `say` | The Laser-class are gone, and the sky is clear. |
| `cp_op_lasers_new` | `say` | More Laser-class have just appeared. Get down low. |
| `cp_op_destroyers` | `say` | A group of Destroyer-class is charging towards you. |
| `cp_op_forts_moving` | `say` | The Fort-class are on the move. |
| `cp_op_area_clear` | `say` | We're not detecting any more BETA in the area. |
| `cp_op_no_data` | `say` | We have no information on that area, so you'll be going in blind. |
| `cp_op_radio_bad` | `say` | Your signal is breaking up. Say again. |
| `cp_op_hold_fire` | `say` | Hold your fire until we confirm the target. |
| `cp_op_cease_fire` | `say` | Cease fire. Friendly units are entering the area. |
| `cp_op_friendly_down` | `say` | One of our TSFs is down. We're marking its position now. |
| `cp_op_sup_flight` | `say` | Another flight is on its way to support you. |
| `cp_op_sup_flight_here` | `say` | The other flight has reached your area. Work with them. |
| `cp_op_sup_none` | `say` | We have no reinforcements to send. You'll have to manage with what you have. |
| `cp_op_sup_delayed` | `say` | Your reinforcements have been delayed. |
| `cp_op_sup_supply_down` | `say` | The supply container is on the ground. Its position is on your map. |
| `cp_op_sup_supply_none` | `say` | That was the last supply container, so make it count. |
| `cp_op_sup_arty_ready` | `say` | The artillery is ready and waiting for your target. |
| `cp_op_sup_arty_out` | `say` | The artillery is out of shells. |
| `cp_op_sup_arty_done` | `say` | The barrage is over. You can move in. |
| `cp_op_sup_fleet` | `say` | The fleet is about to open fire. Stay clear of the marked area. |
| `cp_op_sup_infantry` | `say` | Friendly infantry is operating near you. Watch your fire and your footing. |
| `cp_op_map_ruins` | `say` | That city was lost some time ago. Don't expect to find survivors. |
| `cp_op_map_ruins_unstable` | `say` | The buildings there are unstable, so keep your distance from them. |
| `cp_op_map_hive` | `say` | You're entering the area around the Hive. Expect contact at any time. |
| `cp_op_map_hive_gate` | `say` | BETA are coming out of the gates. |
| `cp_op_map_desert` | `say` | There's very little cover ahead of you. Use the ground as best you can. |
| `cp_op_map_dust` | `say` | Visibility is poor in your area, so rely on your sensors. |
| `cp_op_map_coast` | `say` | Watch the shoreline. We expect them to land there. |
| `cp_op_map_wall` | `say` | The wall has to hold. If it falls, everyone behind it is exposed. |
| `cp_op_map_city` | `say` | The city behind you is still being evacuated. Don't let anything through. |
| `cp_op_map_mountains` | `say` | The mountains may cut off your signal. If we lose you, carry on with the mission. |
| `cp_op_map_forest` | `say` | Our sensors can't see much through that forest. |
| `cp_op_map_night` | `say` | You'll be operating in the dark, so stay close together. |
| `cp_op_urg_get_out` | `urgent` | Get out of there now! |
| `cp_op_urg_low` | `urgent` | You're too high! Get down! |
| `cp_op_urg_breakthrough` | `urgent` | They've broken through the line! |
| `cp_op_urg_base` | `urgent` | The base is under attack! Return and defend it! |
| `cp_op_urg_convoy` | `urgent` | The convoy is under attack! |
| `cp_op_urg_civilians` | `urgent` | They're heading straight for the civilians! Stop them! |
| `cp_op_urg_time` | `urgent` | You're almost out of time! |
| `cp_op_urg_incoming` | `urgent` | Artillery is about to land on your position! Move! |
| `cp_op_end_all_home` | `say` | Every one of you made it back. Well done. |
| `cp_op_end_losses` | `say` | The mission was a success. We'll remember the ones who didn't come back. |
| `cp_op_end_failed` | `say` | The mission has failed. Come home while you still can. |
| `cp_op_end_late` | `say` | You were too late. There's nothing more you can do there. |
| `cp_op_end_relieved` | `say` | Your relief has arrived. Hand over to them and come home. |
| `cp_op_end_welcome` | `say` | Welcome back. |
| `cp_op_wp_<letter>_<number>` | `say` | Head to waypoint Bravo-3. (`cp_op_wp_bravo_3`; letters `alpha` to `zulu` in the NATO alphabet, spelt `juliett` and `xray`; numbers 1 to 5) |

Pilots' general lines, for `pilotsay`:

| Line | They say |
| --- | --- |
| `pl_move_next` | Moving to the next waypoint. |
| `pl_move_objective` | I'm heading for the objective now. |
| `pl_move_reached` | I'm at the waypoint. |
| `pl_move_position` | I'm in position. |
| `pl_ack_moving` | Understood, I'm moving now. |
| `pl_see_nothing` | I don't see anything out here. |
| `pl_see_movement` | Something's moving up ahead. |
| `pl_job_clear` | This area's clear. |
| `pl_job_need_help` | We need some help over here. |
| `pl_job_done` | The objective's complete. |

With enemy TSFs of yours on the map, INTERCEPT's own CP lines work too:

| Line | Cue | What CP says |
| --- | --- | --- |
| `st_ic_cp_challenge` | `say` | Unidentified TSFs, this is CP. You are flying without clearance. Land immediately and power down. I say again, land now. |
| `st_ic_cp_weapons` | `urgent` | You're cleared to engage. I say again, cleared to engage. |
| `st_ic_cp_break` | `say` | The rest are running. Chase them as far as you can. |
| `st_ic_cp_second` | `urgent` | New contacts, four of them, coming over the hills! There was a second element! (Only for a second group of four. For any other, `cp_op_second_group`.) |
| `st_ic_cp_clear` | `say` | All of them confirmed down. ...Who they were, that's for the people upstairs. Come home. |
| `st_ic_cp_abort` | `urgent` | Copy, withdraw. The intercept's off. Just get home alive. |

## Missions and what each can change

| `base` | Name | `zone` | Grades (default) | Changes offered |
| --- | --- | --- | --- | --- |
| `seawall` | THE SEAWALL | `seawall` | C B A S (B) | breach, hold_s (600 to 3600), no_end, evac_all, endless, lasers, heavy_lasers, forts, weather |
| `line_cull` | CULLING OPERATION: THE LINE | `sakaigawa` | C B A S (B) | hold_s (300 to 3600), no_end, endless, lasers, heavy_lasers, forts, weather |
| `incursion` | INCURSION: KUNIHARA | `kunihara` | C B A S (C) | hold_s (300 to 3600), no_end, endless, weather |
| `hunt_laser_horde` | OPERATION: LASERJAGD - HORDE | `kitayama`, `coast`, `sakaigawa` | C B A S (B) | endless, weather |
| `hive_landing_horde` | HIVE BEACH: HORDE | `hive_naval` | C B A S (B) | endless, forts, weather |
| `sado_island` | SADO ISLAND | `sado` | B (B) | weather. An open map: the flight starts on the Kuninaka reserve pad and everything else is placed and evented |
| `ashfall_city` | ASHFALL | `ashfall` | B (B) | weather. An open map: the flight starts on South Avenue, 3 km south of the Hive, and everything else is placed and evented |
| `black_marrow` | BLACK MARROW | `hive_spire` | B (B) | tunnel_start, tunnel_beta, tunnel_win, weather, respawns, pvp, kill_goal, squad_style, events, radio. The way down into a Hive, to its Superior |
| `open_kitayama` | KITAYAMA VALLEY | `kitayama` | B (B) | weather. An empty map: the flight starts at FARP Kamiyama, halfway up the valley road |
| `open_coast` | HAMANOURA COAST | `coast` | B (B) | weather. An empty map: the flight starts at the FARP on the coastal plain, 6 km from the beach |
| `open_asagiri` | ASAGIRI BASIN | `asagiri` | B (B) | weather. An empty map: the flight starts at FARP Mizuho, on the west side of the basin |
| `open_kunihara` | KUNIHARA | `kunihara` | B (B) | weather. An empty map: the flight starts at FARP Togawa, south of the new towns |
| `open_sakaigawa` | THE SAKAIGAWA LINE | `sakaigawa` | B (B) | weather. An empty map: the flight starts at FARP Minose, 2 km behind the front line |
| `open_seawall` | THE SEAWALL (EMPTY) | `seawall` | B (B) | weather. An empty map: the flight starts in Shiomi, behind the wall |
| `open_dustbowl` | THE DUSTBOWL | `dustbowl` | B (B) | weather. An empty map: the flight starts among the mesas, south of the open basin |
| `open_takane` | TAKANE | `takane` | B (B) | weather. An empty map: the flight starts in the open country south of Kamioka's ruins |
| `open_hive_naval` | THE HIVE (COAST) | `hive_naval` | B (B) | weather. An empty map: the flight starts above the landing beach, 7 km from the monument |

BLACK MARROW is all underground. It takes no `place`, `director`, `insertion`, `takeover` or `active_cap`, and its events can use only `t`, `beat`, `reached`, `kills`, `superior`, `gates`, `depth`, `key`, `enter` for `player` or `flight` (measured on the flat, whatever the depth) and `loss` of `flight`, and the actions `say`, `urgent`, `pilotsay`, `objective` (words only, no place), `music`, `music_out`, `packsay`, `sound`, `surge`, `win` and `lose`.

Every other mission also takes `respawns`, `takeover`, `insertion`, `pvp`, `kill_goal`, `squad_style`, `scale_players`, `active_cap`, `director`, `place`, `events` and `radio`, and every one that offers `endless` takes the seven `wave_` changes.

LASERJAGD and HIVE BEACH cannot drop the Laser-class or run on a clock: destroying the Laser-class is the mission. A map that is not in this table cannot be used for an operation, except the player's own from MAP IMPORT (0.8.1): base `open_map_<name>_<letters>`, zone `map_<name>_<letters>`, both named in that map's mod. Every mission here takes a `director` change (your own waves), and the open maps get a wave director with it. The `open_` maps are the other missions' ground without their armies. Only THE SEAWALL's keeps something: the guns in the wall itself.

## Saving and checking

Save the file as `<title>.json`, using letters, numbers and spaces, in the player's operations folder:

- Windows: `%APPDATA%\Godot\app_userdata\NDIV\operations\` (create the `operations` folder if it is missing)

Before saving it there, check it from a folder of your own:

```
MISSION_KIT\check-operation.cmd "C:\absolute\path\to\your operation.json"
```

It prints the result as one JSON line, the last one; the lines before it are the game starting up. With `"ok": true`, `orders` says what it will fly, `added`, `moved`, `removed` and `events` count your placements and events, and `warnings` lists anything that flies but may not play as meant: herds that would wake together past the live AI cap, a reserve no event brings on, a wave set nothing starts, a convoy nothing sends off or that drives through the sea, no way to win, or only by luck, a unit in the sea or on ground too steep for it. With `"ok": false`, `problems` has every problem found, not only the first:

```json
{"ok": false, "error": "tanks_1: no unit type tank (...)", "problems": [
	{"path": "changes.place.add.tanks_1.type", "problem": "no unit type tank (mbt, ifv, ...)", "value": "tank", "try": "mbt", "allowed": ["mbt", "ifv", "spg", "howitzer", "mlrs", "truck", "jeep", "a10"]},
	{"path": "changes.events[2].when.t", "problem": "\"t\" must be a number, 0 or more", "value": -5}
]}
```

| Key | What it is |
| --- | --- |
| `path` | Where it is in the file. `changes.events[2]` is the third event. |
| `problem` | The same message the game would show. |
| `value` | What the file has there. |
| `try` | The nearest value the game takes, when it can tell. |
| `allowed` | Every value it takes there, when there are only a few. |

Fix them all, then check again: a fixed field can uncover another. A file that isn't JSON gets the line it breaks on. `error` is the first problem on its own.

To see the map, add a picture's path. The game draws the mission from above with every unit's id, the wave sets' ways, the circles events watch, and where the flight starts:

```
MISSION_KIT\check-operation.cmd "C:\absolute\path\to\your operation.json" "C:\absolute\path\to\map.png"
```

It takes under a minute. The check runs with mods off, so an operation that names a mod's mission, map or lines fails it here, and the file must be `.json` and under 256 KiB.

The player opens it from **Custom Missions** on the main menu, where it is listed by its title. The game checks the file as it opens. If it is fine, its rules appear, ready for **FLY**, **WATCH** or **EDIT** (EDIT opens it in the MISSION BUILDER). If anything is wrong it shows one line saying what, for example `Hold time must be 10 to 60 minutes`. Fix that field and save again. Operations fly off the record: no campaign progress, no board changes.

The game also checks every unit id, group, beat and radio line the file names against the mission itself.

### Fly it before you hand it over

A file that passes the check can still play badly: an event that never fires, waves that never come, a win nobody can reach. Fly it with nobody at the controls and read what happened:

```
MISSION_KIT\test-operation.cmd "C:\absolute\path\to\your operation.json" 15 "C:\absolute\path\to\report.json" 1
```

15 is how many minutes of the mission to fly (10 if you leave it out). The report's path can be left out too: it is printed either way, after the game's start-up lines. The last number is the flight's luck, for `chance` and `one_of`: 1, 2, 3 and so on each pick their own events, and the same number picks the same ones every time (`luck` in the report). Leave it out for a random one. A fifth number flies it as that many players launched it (1 to 8, for `scale_players` and `min_players`): the numbers only, there's still one flight. It runs faster than the clock with nothing on the screen, but a long mission with a lot of BETA is slow: 25 minutes of it can take 20. Run a long one in the background. The AI flies the player's TSF, which can't be hurt. Under so many BETA that a player would be lost, it comes back after 10 seconds where a lost pilot would (the nearest respawn point or command post, or the start), and `log`, `notes` and `swamped_s` say so. It follows the mission's stages, and goes where your events need the flight: to an `enter` point, to a herd that holds or sleeps when a `loss` waits for it, and on an open map to a point where BETA would lose you the mission (it guards it), else to the nearest BETA or enemy TSF. It stays with a convoy whose loss would end the mission. `log` says where it heads. An AI flight kills fewer BETA than a good player, so a kills event it doesn't reach may still be fine.

| In the report | What it says |
| --- | --- |
| `notes` | What to look at first, in words: each event that never fired and what it was still waiting for, each wave set that never sent a wave, and how long the player's TSF was out of rounds or propellant. A time limit that "wasn't due yet" is fine. |
| `ended` | `won`, `lost`, `over`, or `time` when the minutes ran out. |
| `players` | How many players it was flown as, if the mission changes with them. |
| `fight_starts_s` | When the fight started. `ran_s`, `at_s` and the waves' `t` count from the mission's start: take this off them for the times the file uses. `log` has it taken off already: `-1:30` is a minute and a half before the fight. |
| `events` | Each event: what it does in words, how often it fired, when, and `waiting_for` if it never did. Words an event shows on the HUD are in its text. `not_this_time`: it goes by luck and wasn't picked, so there's nothing to fix. Fly it again with another luck number for the others. |
| `wave_sets`, `waves` | Each set: how many waves it sent and what held it back when the flight ended (`held_by`). "N of its own near the target": `max_alive`. "no formation could go": all of its formations are still out fighting, or pilots are too close to every one of its spawn points. Each wave: when, how many BETA, from where to where. |
| `big_ones` | Heavy Laser-class, Fort-class, and Laser-class that come again: how many were killed, arrived and came again, and how many were there at the end. |
| `allies`, `flight` | How many of each unit of yours were left, and when the first and the last were lost. `flight.lost` has your own flight's TSFs by callsign, with the second each was lost: `YOU` is the player, the rest are AI wingmen. A convoy also has `arrived`: how many got to the end of its route. The mission's own units are listed only if they lost somebody. `flight` also has `swamped_s`: each time the player's TSF was swamped, where a player would have been lost. More often than the mission gives respawns: it's too hard for one pilot. |
| `enemy_tsfs` | Each group of enemy TSFs of yours: how many there were, how many were shot down and got away, and when they came (`came_s`, -1: never; with `not_this_time`, luck kept them away). |
| `posts` | Each command post and defence of yours: how much of it was left, when it was first hit and when it was lost (-1: never). |
| `beta` | BETA killed by the flight, the most awake at once, and the Laser-class: the most at once and how many were left. |

The mission's own rolls differ from flight to flight while `seed` is `"fresh"`. Set a number while you work on it, then put `"fresh"` back. It doesn't set the luck of `chance` and `one_of`: the last number of `test-operation.cmd` does.

The player can watch the same test in the game: **WATCH** in the MISSION BUILDER (TEST) or CUSTOM MISSIONS. In a co-op game each player can also pick WATCH on the mission board once it's primed. M in the solo WATCH opens a map with the events, the waves and what has happened so far. The builder's TEST tab lists the same problems and warnings as `check-operation.cmd`.

If you can't write files, give the player the whole JSON in one code block. They copy it, open the main menu's **DEVELOPER MENU > MISSION BUILDER** and press **PASTE TEXT** (MISSION tab): words around the block don't matter. Then they open the **TEST** tab, which lists the same problems and warnings as `check-operation.cmd`, and can paste you what it says. **COPY AS TEXT** gives you theirs to change.

Report to the player: the file's path, the mission, map and grade, each change you made, what the test flight showed (how long, which events fired and which didn't), and anything they asked for that an operation cannot do.
