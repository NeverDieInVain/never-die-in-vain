# NDIV Mission Kit reference

## Where do I start?

Use [AGENTS.md](AGENTS.md) for the complete workflow. Create UTF-8 JSON under 1 MiB. A plan starts with `"format": "ndiv.plan.1"`. A shared `.ndiv` is a wrapper containing a plan. The game checks both. Edit the plan and save it as JSON. For example, start from [Last Line](../../data/ndiv_last_line.json), [a sandbox](../../data/ndiv_quick_contact.json), [River Watch](examples/river-watch.json) or [an Asagiri package](examples/asagiri.ndiv). [Rear Guard at Nakamura](examples/rear-guard.json) is a scored withdrawal with two waves and two flyable F-15s. [First Stand](examples/first-stand.json) is a five-second systems check.

Use a fresh output filename. In these examples the working directory is MISSION_KIT. If it is read-only, use absolute paths in a writable directory for all outputs. Run `python mission.py --help` for options. Exit code 0 means the command completed. Read the JSON output for the battle result. A rejected request returns a nonzero code. The game is the final authority for references, limits and event rules.

| Command after `python mission.py` | What it does |
|---|---|
| `catalogue` | List maps, templates, unit types, formations, orders, limits, event types and CP lines. |
| `template --map asagiri --template "Convoy escort" --out draft.json` | Create a plan, optionally around `--center EAST SOUTH`. Sandbox starts empty and needs forces before validation. |
| `terrain --map asagiri --center 0 0 --grid --out ground.json` | Show nearby marks, a labelled elevation grid, waterways, hazards and roads. Omit `--grid` for raw samples. |
| `route draft.json --group steel --roads --out routed.json` | Reroute the group's movement orders through additional waypoints. Omit `--roads` for cross-country routing. |
| `validate routed.json` | Load a mission with the in-game reader. Fix each reported error before playing. |
| `review routed.json` | Inspect placement, route warnings and events that need a pilot. |
| `simulate routed.json --seconds 300` | Run the actual sortie with AI in every seat for up to 300 simulated seconds. |
| `balance routed.json --seconds 300 --target 0.25 --rounds 2 --out final.json` | Test the original and up to two changes. Write the best tested plan. |
| `install final.json --mod north_watch --key escort` | Create a folder mod or add one file to a compatible folder mod. |
| `verify --mod north_watch` | Start a separate session with the mod mounted and validate all its missions. |
| `package final.json --mod north_watch --key escort --out north_watch.zip` | Create a portable, single-mission ZIP mod with a manifest. |

Each command launches a headless game. A cold start can take a minute or more, and each balance trial starts a new session. Progress goes to standard error in interactive terminals. Use `--progress` to enable it in a script or `--no-progress` to disable it. Keep progress separate from JSON on standard output. For a durable test record use `simulate --out trial.json`. For `balance`, the output file holds the chosen plan and standard output holds the trial report.

## How do I choose terrain?

Read [maps.json](maps.json) for names and positions, then use `terrain`. Sample multiple centres along a long route. The local grid samples every 300 m for 1.5 km in each direction. Check road segments and the hazards on both flanks for possible chokepoints. A narrow valley may offer a good defence while leaving a wide formation exposed on slopes. Space the units, route, review and run the battle. Sparse samples can miss bridges, buildings and small obstacles. Inspect the map or play in spectator mode for a final visual check.

Inspect `waterways` for mapped river segments near the focus. The endpoints may extend outside the sample area. Half-width is measured from the centre line. For example, a river only 40 m wide crosses the old road at Sakaigawa. A 300 m grid can miss it entirely. Check every group's path, including attackers. A failed reroute leaves the original orders intact. The planner searches a limited area around each leg and can miss a distant safe crossing. Add intermediate destinations or move the action to one bank.

## How long will my convoy take?

The Type 9X tank can travel up to 13 m/s. A kilometre on a straight road takes about 77 seconds at that speed. Allow more for turns, acceleration and obstructions. The BETA formation centre advances at a nominal 36 m/s. Individual creatures can pursue targets independently.

The Python helper's `review` command reports `tank_routes` for starting movement queues. It adds leg lengths, waits and scheduled arrival times. For reserves the clock starts at deployment. `nominal_win_s` also counts timed actions leading from a route trigger to a win. An event can replace the queue, so use these estimates for planning and check actual checkpoint times in the simulation.

## Which units can I use?

Use `mbt` for tanks, `a10` for TSAs, `f4` or `f15` for TSFs and `beta_mixed` for a herd. The limits across all groups are 16 TSFs, 128 other allies and 10,000 BETA, including delayed forces. For allies use line, column, wedge, diamond or echelon and the orders move, wait, withdraw and hold. For BETA use cluster, front or column and the orders advance and wait. See [the schema](plan.schema.json) for spelling, ranges and required fields.

## How do units and orders work?

- Group keys are stable IDs. Use lower-case letters, digits and underscores, beginning with a letter. A renamed ID needs every reference updated. New groups get fresh IDs.
- `at`, `to` and entries in `via` accept a catalogue ID or a pair of numbers in metres `[east, south]` within ±16,000. On Kitayama, `"front.c"` and `[-300, 1950]` are the same place. Heading is clockwise from north. Ground level is assumed. The editor expands `via` into individual orders when you edit a plan.
- For allies set `spacing_m` between members. For BETA set `width_m` across the herd. The count includes all members. A count of one gives a single unit. The seed records the requested variation.
- Arrival defaults to launch. Each group's queue starts at its arrival and runs in order. A wait takes `seconds`. Move, withdraw and advance take a destination in `to`. Hold lasts indefinitely and must be last.
- With an empty or finished queue, allies hold and defend themselves. BETA hunt locally. A group's orders never create an objective automatically.
- Keep `start.view` set to `spectator` in the file. Watch Battle and automated tests use this setting. Fly Mission starts the player in the lead seat of the first group in `start.takeover` that deploys at zero seconds outside reserve. Put the intended player flight first. Only allied groups of class `tsf` can offer a takeover. A-10s here are TSAs. A live F-4 or F-15 must belong to a group listed in `start.takeover`. An empty list keeps the entire battle watch-only.
- On any surface map in a build with the orbital sequence, use `"insertion":"orbital"` in `start` for an eight-TSF opening flight. Only Fly Mission plays the drop. Smaller or larger flights, Watch Battle and headless trials start on the ground. Omit the field or use `"ground"` for a cockpit start. Map and drop assets stay in the game.
- Each `protect` objective starts on the ground. The named allied group must stay at or above `min_alive` for the entire interval. All objectives must pass. Falling below the requirement fails the mission immediately. Camera and seat choices have no effect on the clock.

## How do I make waves get harder?

Copy [Rising Tide](examples/rising-tide.json). Read the JSON schema and run `validate`. For a repeating `beta_mixed` group, omit top-level `lasers`. Set `count` to 24, `repeat_s` to 30 and add this `ramp` object.

```json
{"max_alive":120,"add":12,"every":2,"mix":"mixed","lasers":2,"laser_from":4,"forts":1,"fort_from":8}
```

Wave 1 is deployment. Wave N targets `min(max_alive, count + floor((N-1)/every)*add)` living BETA. Count every check including full intervals. Choose mixed, light (Warriors and Tanks), armoured (more Destroyers) or tank. Set add to zero for timed class changes only. The optional specialist limits default to 0. First eligible waves default to 4 and 8 respectively, minimum 2. Each open slot goes to a Fort, then a Laser, then an ordinary unit in that priority order. Living members keep fighting. No class can force a full wave to spawn.

The optional plan-level `beta_cap` is shared by all herds. Reserve the total starting counts including reserves. The 10,000 pool budget is the sum of each ramp's max_alive plus its reserved lasers, plus all other herd counts. Keep max_alive at least count and at least the sum of both specialist limits. Test long enough to exercise the unlocks. Check wave_no, target_alive, alive, live_lasers, live_forts, laser_deployments, fort_deployments and deployed. The waves field counts actual deployments only. Set --seconds 300 to run Rising Tide through the last wave.

## What will the player see at launch?

Use `briefing` for the orders shown on the loading screen. Include the objective, first approach and timing. The chart uses starting positions and first destinations. Use a slot 0 offset of [0,0] if you want the pilot at the anchor. Check for overlapping wingmen.

A pilot launching directly uses their own hangar fit unless the mission specifies a loadout or pylons. AI sections repeat the wing defaults every four seats (shield, shield, sword, twin rifles). `STRIKER` gives two rifles, `GUNNER` adds 57 mm pylons and `VANGUARD` pairs a rifle with a sword. An explicit `pylons` overrides the role. Taking over an existing TSF preserves that machine's equipment.

Use an event's optional `radio` string for a plain CP caption of 1–150 characters on one line. It replaces the stock cue and voice. Calls share the game's radio queue, portrait subtitles and comms log. Allow time to read successive lines. For example, `{"id":"east_warning","when":"time","value":12,"action":"signal","radio":"Raven, watch the east road. The tanks are still ten minutes out."}` Use reviewed cue IDs for recordings.

## How many BETA can be on the map?

`beta_cap` limits total living BETA. A formation can contain hundreds of BETA moving together as a swarm. The game aims to simulate about 200 individuals at once in custom battles, with room for charging Destroyers, Laser-class and Fort-class. Special behaviours can briefly exceed that target. A large formation still costs something to draw, target and hit.

Run `simulate` and check the `swarm` report. `alive` counts every live BETA, `mass` counts the ones moving in formation, and `active` counts native AI slots plus living Fort-class. Detached BETA can also be dormant or latched. The peaks are independent. `peak_active` is checked every physics step. `peak_mass` and `peak_alive` are sampled each simulation second and at the result.

When a moving herd still has more survivors in formation than can safely break away, its refill waits until another scheduled check. Check `groups.<id>.deferred_refills`. Stagger approaches from different roads to keep pressure on the defenders. For a long approach, allow enough time for each wave to reach combat before refilling its formation.

## Can I schedule recurring supply rockets?

Set `"supply":{"interval_s":300,"at":[0,2150]}` on the plan or select a TSF and use Group setup → Recurring supply rockets → Pick drop zone. Pick open ground away from the formation. Two rockets launch at each interval of 60–86400 simulation seconds until the mission ends. The first launch is one interval after the start. There is no total limit. Lasers can intercept the rockets. Take a seat, land within 15 metres of a surviving container, and stand still for four seconds to open it. The cockpit marks available containers. In the simulation report, check `supply.salvos`, `rockets`, `landed` and `opened`.

## How do I build a mission in stages?

For a 30-minute defence, give an allied group present at launch a protect objective with `seconds: 1800`. Omit explicit win events for automatic survival victory. Add `"repeat_s": 60` to a `beta_mixed` group without Laser-class. Use an integer from 5 to 86400. Each interval after deployment replaces dead units at the original spawn and replays the original route. Survivors fight on. A full herd skips that interval. Without a ramp the starting count caps the live population. A reserve starts its clock when deployed. Without objectives or terminal events you can run indefinitely.

Events remain one-shot, including destruction and casualty triggers. In simulation results, `groups.<id>.total` is capacity, `deployed` includes replacements and `waves` includes the first deployment. For a full check use `simulate plan.json --seconds 1800`. The in-editor AI trial stops after four simulated minutes.

Add a short `briefing` of up to 500 characters. Put up to 128 single-use events in `events`. Events run in list order. Each needs a unique `id`, a `when` and an `action`. An optional `after` refers to an earlier event. A time trigger then counts from that event. A stage can mark a map destination with `to`. Every action can carry a `cue` from [the CP bank](cp.json).

```json
[
  {"id":"line","when":"time","value":0,"action":"stage","text":"Get Steel to the crossing.","cue":"escort"},
  {"id":"help","when":"loss","source":"steel","value":50,"action":"spawn","target":"relief","cue":"reinforce"},
  {"id":"lost","when":"destroyed","source":"steel","action":"lose","cue":"lost"},
  {"id":"safe","when":"enter","source":"steel","point":[-300,1950],"radius":200,"action":"win","cue":"convoy_safe"}
]
```

This fragment assumes a `steel` group, a `relief` group with `reserve: true` and a route to the crossing. The player may still add independent forces.

| Trigger | Additional fields and behaviour |
|---|---|
| time | `value` in seconds, 0–86400 |
| enter, player | `point` and optional `radius` in metres, default 250. Enter checks any living member of `source`. Player requires a human pilot. |
| loss, destroyed | `source`, plus integer `value` from 1–100 percent for loss |
| lasers | `source` whose `lasers` count starts above zero. The count is included in the herd total. |
| route | Living `source` group is holding. It can trigger immediately for an empty queue or after a hold command. Use an `enter` trigger for arrival by any one survivor. |
| seat | Human is flying a TSF from `source` |
| protected | All protection timers for `source` passed |

Use `stage` with `text` of up to 100 characters, `signal` with a `cue` or `radio` line, `spawn` with a reserve `target`, or `hold` with a target. Redirect allies with `move` or `withdraw` and BETA with `advance`. Each redirect needs a target and `to` and replaces its queue. A reserve needs a spawn event and a zero arrival time. Chain redirects after deployment. A protection failure ends the battle immediately. A `win` action takes over from automatic protection success. First terminal event wins. Check that spectator-only play can reach an ending unless the brief specifically requires a human pilot.

## Can I customise individual TSFs?

Allies also support `diamond` and `echelon`. A group's optional `slots` object uses zero-based string indices. For example, `"slots":{"0":{"pilot":"Crow","offset":[125,0],"loadout":"GUNNER","pylons":"t87","policy":"guard","skill":"veteran"}}`. Offsets are metres right and back before rotation. Ground vehicles accept offsets only. The [schema](plan.schema.json) lists choices. Group references always use group IDs.

Use an explicit deadline when a missed checkpoint could otherwise leave the mission running forever. A conditional reserve needs a spawn event and enough time to arrive. Test the contingency as well as the normal path. For example, save a separate trial with a lower loss threshold and confirm that the reserve can deploy. Retest the original threshold before installing. Distinguish these diagnostic trials from actual wins.

## Worked example

[Five Lanterns at Sakaigawa](../../data/ndiv_five_lanterns.json) is a six-stage evacuation. Follow the event IDs in the file. The protection objective, checkpoint triggers and hard deadline work together.

| Phase | What starts it | What changes |
|---|---|---|
| 1. Repairs | `stand` at launch | Lantern waits for 26 seconds. The `protect_wick` objective fails immediately if fewer than two Wick tanks survive during that interval. |
| 2. Departure | `ford` when Wick is protected | The convoy's wait ends. A pursuit herd appears. Wick withdraws and Kite covers the rear. |
| 3. Road gap | `cut` after departure | Any surviving Lantern tank reaching the circle releases the northern attack. Two flights intercept. |
| 4. Turnoff | `switch` after the road gap | The southern herd attacks and the escorts change orders. |
| 5. Last bend | `gate` after the turnoff | The defenders at the lift face a northern attack. The flights return to cover extraction. |
| 6. Loading | `loading` after the bend, when Lantern finishes its route | A final herd approaches from the southeast. The `clear` event wins 24 seconds after loading begins. |

The optional `mayday` event deploys Match if Wick loses three of its six tanks. Subsequent Match orders depend on that deployment. The main path never requires Match. The `broken` event defeats the player at 50 percent convoy losses, so at least five of eight tanks must survive. The explicit win event keeps the game running after protection passes. The unconditional `missed` deadline ends a stalled evacuation at 360 seconds. A first-to-arrive trigger would start loading too early, so this group keeps its original route and uses a route trigger.

Try `python mission.py review ../../data/ndiv_five_lanterns.json` and `python mission.py simulate ../../data/ndiv_five_lanterns.json --seconds 365 --progress`. Compare the reported checkpoints with the estimate. Check that `clear` follows `loading` by 24 seconds. A successful run should leave the loss events unfired. To make a variant, work on a copy, change the arrival pressure or release timing, and compare trials.

## How should I interpret a playtest?

- The kit starts a fresh headless game under a temporary profile. It uses the game's simulation at 60 physics ticks per second. A run can take time. The allowed horizon is 1–3600 seconds, default 180.
- Inspect `status`, `objectives`, `events` (firing ticks), `events_s` (seconds in the Python helper), `unfired`, and `groups`. A sandbox can run indefinitely. For a scored mission still running, try more time or inspect unreachable triggers. A human-only event needs a manual test.
- `center_m` is the centre of living allies or the herd anchor in [east, south] metres. For a group still moving, compare it with `destination_m` and check the one-based `order_number` and `queue_length`. Waypoints count as orders. A group with `active: false` never deployed and is excluded from both the casualty count and the denominator of `ratio`.
- Balance uses the game's allied casualty ratio. A defeat or losses more than 10 percentage points over target suggest reducing active herd counts by about 20 percent. Low losses suggest increasing them. It preserves laser counts and force limits. It skips changes for unfinished scored missions. Use 1–4 rounds. The helper prefers a completed victory, then a timeout, then a defeat, and breaks ties by distance from target. `selected_index` is zero-based. A tie keeps the earlier plan.
- These tests estimate spectator difficulty. They cannot grade cockpit feel or guarantee results with a human player. Try different seeds and longer trials before sharing.

## How do mods work?

`install` writes a normal mod with `mod.json` and `data/custom_missions/<mod_id>/<key>.json`. Add another mission by changing the key. Keep IDs short, lowercase and unique. Use letters, digits, internal underscores or hyphens. The mod ID limit is 40 characters and the key limit is 64. ZIP mods are read-only. The optional `--author` goes into a new manifest. Reusing a key fails unless the player requested an update and you supply `--replace` with an explicit key. Keep a backup.

Verify the installed mod, then have the player enable it in **Mods** and restart. Headless jobs keep the player's normal settings intact. For testing, pass the same `--mods-dir PATH` to install and verify. To test the ZIP separately, place it alone in a new directory and verify with that directory. Avoid duplicate mod IDs.

## Without Python

The game accepts a UTF-8 JSON request up to 64 KiB. Make a fresh directory for each job. Create `request.json` there, for example

```json
{"action":"simulate","plan":"C:/Missions/escort.json","seconds":300,"write_result":true}
```

From the kit folder run `run-job.cmd "C:\Missions\test1\request.json"`. Read `result.json` beside the request. Supply the mod ID as the second argument for a verify job, e.g. `run-job.cmd "C:\Missions\test2\request.json" north_watch`. The launcher isolates settings in the job directory. Use a new directory for every run.

- Set `action` to a command from the table. Use absolute paths for `plan` and `zip`. Use `mod`, `key`, `author`, `group`, `map` and `template` as strings, `center` as [east, south], `roads` and `replace` as booleans, and `target` and `seconds` as numbers. Include `"write_result":true` on every job.
- For template and route, save the returned `plan` object alone as a new JSON file. For package, use `zip` for the new ZIP path. For verify, set both the request's `mod` field and the second launcher argument.
- A raw balance job runs one trial and returns a proposed `plan`. If `balance.retest` is true, save and rerun it before deciding which file to keep. The Python helper automates this comparison and implements `--rounds` and `--out`.

## Does the game need an AI key?

The desktop workflow uses the player's own agent. For generation inside the game, configure the provider and model under **Settings → AI Chat**. Generate sends the prompt, recent instructions, plan and local map context to that provider. Inspect the proposed changes before accepting. Keep credentials out of plans, prompts and mods.
