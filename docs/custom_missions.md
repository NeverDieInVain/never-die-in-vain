# Custom missions (the OLD MISSION BUILDER)

This page is about the project's plan builder (`ndiv.plan.1` plans). It is **DEVELOPER MENU > OLD MISSION BUILDER**, and it shows only when the game runs from the project, never in an exported build. **Custom Missions** on the main menu lists the players' custom missions instead: their files are game operations (`data/operations/<id>.json`, see [OPERATIONS.md](../tools/mission_kit/OPERATIONS.md)). Every key a plan or an operation reads is in [MOD_REFERENCE.md](MOD_REFERENCE.md#operations-and-mission-builder).

On the plan page, select a bundled battle or use **Open Mission JSON**. You can also drop a JSON or `.ndiv` file onto this page. The preview shows the title, goal, force counts and available TSF seats. **Start Battle** uses that checked version of the file. Choose the file again to load edits.

- **Last Line at Nakamura** gives you four F-4s and three minutes to keep at least one tank alive.
- **Contact at the Crossing** has two F-15s, a withdrawal, reinforcements and no score. Contact comes early.
- **Five Lanterns at Sakaigawa** is a six-stage convoy evacuation. Bring five tanks through the crossing and hold the loading area before the six-minute deadline. The built-in plan in [data/ndiv_five_lanterns.json](../data/ndiv_five_lanterns.json) is not part of the shipped kit.
- **Ashfall: Last Watch** ([data/ndiv_ashfall_last_watch.json](../data/ndiv_ashfall_last_watch.json)) opens with an orbital drop (`"insertion": "orbital"`). It is listed when the Ashfall map is in the build.

## Desktop agents and mission mods

The Windows release includes **MISSION_KIT** beside NDIV.exe. It is the kit for game operations: OPERATIONS.md, the per-mission sheets, the examples and `check-operation.cmd` (`tools/make_mission_kit.py` builds it). The plan tools described below (`mission.py`, the install and package jobs, the plan examples) stay in the project: a local agent working on plans points at **tools/mission_kit/AGENTS.md** there. It can inspect terrain, generate a starter plan, apply orders and formations, validate, reroute, simulate, rebalance and install. No Godot editor or API key is needed. The optional Python 3.9+ helper and the direct job format are documented in [the reference](../tools/mission_kit/FAQ.md).

- Project only: **Save** keeps a private draft. **Share → Save to Mod** adds a validated copy to a new or existing compatible folder mod and enables it. Restart to mount changes.
- **Share → Export Mod ZIP** exports just the current plan, including unsaved edits, without activating a mod. **Show in Folder** reveals the new ZIP in Downloads (or the game's local mission_exports folder if Downloads is unavailable). Repeated exports keep previous files. The mod ID depends on the plan, so identical copies share an ID and revised missions can coexist. Send the ZIP as-is.
- Desktop installs leave the player's settings alone. Enable the mod in **Mods**, restart and open **OLD MISSION BUILDER → My Missions** (project only; players ship a game operation instead). The pack name appears in brackets. Editing a mounted mission makes a private draft.
- A pack is a normal folder or ZIP mod with a root `mod.json` and missions under `data/custom_missions/<mod_id>/`. Each file is a plan JSON or a shared .ndiv. ZIPs are read-only. Use different mod IDs to avoid collisions.
- The in-game planner uses the AI Chat provider settings including OpenRouter. Review each proposal before accepting. Headless missions run offline.

### Checking a release

From the Godot project root, run `python -B tools/mission_kit_smoke.py` for the planner, Share panel and library checks. Use `--case share` for only the offline ZIP round trip (the `mission_zip` regression job). The planner tests use a local HTTP fixture and the game's offline OpenRouter mock. They make no paid requests. For a transport check, run `python -B tools/openrouter_fixture.py`. It reads a development copy of the relay in memory, substitutes a loopback endpoint and checks the dummy authorization header, payload, timeout and response parsing. The game keeps the normal OpenRouter endpoint.

Run `python -B tools/make_mission_kit.py --out <clean-build-folder>` after a manual Windows export. The usual release script includes this step and checks the game against the example package, map list, unit types and CP cues. For the full suite run `python -B tools/test_mission_release.py --kit <build-folder>/MISSION_KIT --case all`. It uses temporary profiles and mod directories for terrain, route, rejection, balance, combat, installation and ZIP checks.

## Build your first mission

**Help / F1** opens Mission Builder Academy with three interactive lessons. [The player manual](../data/mission_builder_manual.txt) supplies the in-game chapters and the release copy in MISSION_KIT. Enable **Endless BETA waves** in Group setup on a herd without Laser-class. Its `repeat_s` interval (5–86400 seconds) refills casualties up to the original count from the deployment point. Enable **Progressive waves** to increase target strength, choose a mix and set first waves for Laser-class and Fort-class. Both count against herd and battlefield caps. See [Rising Tide](../tools/mission_kit/examples/rising-tide.json) and the [FAQ](../tools/mission_kit/FAQ.md) for the ramp fields. Use the **30 min** shortcut on a protection objective for a 1,800-second defence.

Open **DEVELOPER MENU → OLD MISSION BUILDER → Mission Builder**. In **Templates**, choose a battlefield and mission type, then **Create mission**. Choose Sandbox for an empty map. To change a bundled or generated plan, choose it first and press **Edit Selected Mission**.

1. Give the battle a title. Pick an F-4, F-15, A-10, Type 9X or mixed BETA herd from the left, then click the map. Hold **Shift** to keep placing that type. A count of one gives a single unit.
2. Select a group on the map or in the list. Drag its symbol to relocate it. Drag the gold arrow to turn it. Set its size, spacing or herd width, formation and arrival time in the inspector. Use **Formation** above the map to inspect individual allied positions. The herd outline estimates its spread.
3. Choose **Draw route**, **Withdraw** or **Draw advance**. Click each waypoint or drag across the map to trace a path. Finish with right click, **Esc** or **Select**. Drag a numbered point to reposition it. Numbering follows the order queue, including waits. Click an order to center its waypoint. Use the arrows to reorder, or **×** to remove it.
4. Add **Wait** for a timed stop. **Hold** is permanent and stays last. New routes go before a final hold. Arrivals count from mission start, waits from when the group reaches them. Use **Allow player takeover** on any TSF flight you want to fly.
5. Leave objectives empty and omit win and loss events for a sandbox. For a defence, select an allied group present at launch, choose **Protect this group**, then set the minimum survivors and duration. Each protection condition must pass. Removing a group also removes its objectives.
6. **Play** or **F5** tests the current draft, including unsaved changes. **Esc**, then **Enter**, returns to the editor with the plan, undo history and map view intact. A menu launch returns to the menu instead.

Wheel zooms at the cursor. Middle drag pans in any tool. **Fit** shows all groups and routes, **Zone** shows the whole 32 km map. The blue lines show water, the gold lines roads. Hover to read coordinates and terrain height. The map uses the game's terrain and tactical map layers. It does not predict collisions with individual props, path clearance or combat outcomes.

**Ctrl+Z** undoes, **Ctrl+Y** redoes and **Delete** removes the selected group. **Save** or **Ctrl+S** writes a playable JSON plan into `user://missions` on first save. **My Missions** appears on the OLD MISSION BUILDER page once this folder has plans. **Save as** or **Ctrl+Shift+S** lets you choose another filename or folder. The status bar shows the saved path. Open external files with **Open** or drop one onto the editor. Imported files outside the missions folder and bundled originals get a local copy on first Save. The editor asks before replacing an unsaved draft. Save before closing the game.

## Set up an operation

- **Templates** offers Sandbox, Laserjagd, Defensive line, Fighting retreat, Hive assault, Convoy escort, Search and rescue, and Survival. The map list reflects the current build. Hive assault uses the surface perimeter. The two-dimensional map has no floor selector for underground levels.
- **Group setup** lets you change individual offsets, name pilots and select a TSF loadout, pylons, fire policy and skill. Allied formations include diamond and echelon. Set a herd’s Laser-class count within its total size. Ctrl-drag a box to select multiple groups. Ctrl+D duplicates the selection with orders. Ctrl+C and Ctrl+V copy and paste.
- **Events** lets you order one-shot triggers. For a reinforcement, enable Reserve on the arriving group. Add a Deploy reserve event, choose the trigger and receiving group, then apply it. Chain a new objective or movement order with **After**. A timed event with a predecessor measures seconds from that event. The first terminal action ends the battle. If a Win event exists, passing the protection timers alone is insufficient. Falling below a required survival threshold still fails immediately.
- **Review** checks placements and route samples against the terrain. **Prefer roads** or **Route on dry ground** inserts waypoints for the selected group. Review the result and undo as needed. Bridges, small props and combat movement need a test flight. **Run AI trial** runs the actual battle at 4× for up to 240 simulated seconds. The optional strength adjustment uses one run. Repeat before deciding on balance.
- **AI planner** is optional. Configure the game’s AI service first. Centre the map near your area of interest. Generate sends the current plan, prompt, recent instructions, landmarks and terrain samples to that provider. The response must pass mission validation. Review the proposal before applying. You can undo it.
- **Share** edits a short briefing and imports or exports a single `.ndiv` data file. Imported packages open as local drafts. A recipient needs the same map and compatible game version. No mods, scripts, voice files or credentials are bundled.

### Command post narration

Choose a CP cue on an event to show subtitles and play a matching recording. **Listen** previews installed takes. Put approved mono Ogg Vorbis clips in `user://mission_cp/<id>.ogg`, or ship them at `res://audio/mission_cp/<id>.ogg`. The local folder takes priority. IDs and subtitles come from the [cue table](../scripts/custom_missions/command_post.gd). For example, use `hunt` when assigning a Laserjagd and `success_hunt` after the last Laser-class falls. Only the listed IDs are accepted.

## Controls

| While watching | Default controls |
|---|---|
| Select an eligible pilot | Click a roster row or use Tab and Shift + Tab |
| Follow a formation, including BETA | G |
| Cycle members or use cinematic camera | V or C |
| Spectator speed from 0.5× to 4× | Minus or plus. Takeover restores 1×. |
| Tactical pause and map | Space to open and close. Left-click a group, right-click its destination, Shift + right-click to withdraw allies, H to halt. An order replaces the queue. |
| Orbit and change distance | Right-drag and scroll |
| Free camera | F, then WASD, Q and E for height, Shift for speed |
| Take control | Hold T or hold the on-screen button |
| Hide the overlay | H |

Release movement and trigger buttons before flying. The normal cockpit, HUD, mouse aim, bindings, weapon selection and flight physics take over. With default bindings **F1** opens controls, **F3** cycles views, **Ctrl** changes flight mode, the two mouse buttons fire, **T** switches shoulder weapons, **G** changes barrels where fitted and **R** reloads. **Backspace** hands the same machine back to AI. If you rebind the skip-debrief action, that binding also changes the return key.

You inherit the TSF's actual position, velocity, damage, fuel, magazines and reload progress. Your flight continues its orders while you break away. Loss of the machine returns you to observing. **Esc** pauses the battle, then **Enter** leaves it. The final protection timer ends a successful mission. A failed protection condition ends the mission immediately. Sandboxes continue until you leave.

## Plan format

Copy [the defence](../data/ndiv_last_line.json) or [the sandbox](../data/ndiv_quick_contact.json). The [Kitayama catalogue](../data/ndiv_plan_kitayama.json) lists base units and orders. [Operations](../scripts/custom_missions/operations.gd) adds formations and reads each map’s waypoints. No Python or mission scripts are required to load a plan.

- Use UTF-8 JSON, format `ndiv.plan.1`, a supported [surface map ID](../scripts/custom_missions/operations.gd), an integer seed and named groups. Each group has a type, count, heading clockwise from north, start mark and order queue. Use `spacing_m` for friendly formations and `width_m` for herds.
- Each `at`, `to` and entry in `via` can be a catalogue location like `"front.c"` or a two-number position like `[-300, 1950]`. Coordinates are metres east and south of map center, each within ±16,000. The editor expands via points into equivalent individual orders so each one can be dragged.
- `arrival_s` is measured from mission start. A wait starts when reached. `via` marks run in order before `to`. Holds are indefinite. Routes use the supplied marks without automatic detours.
- `start.view` is `spectator`. Only F-4 or F-15 groups listed in `start.takeover` can be flown. An empty list is watch-only. Use empty `objectives` and no terminal events for a sandbox. Each `protect` objective tracks an allied group present at launch.
- Solo custom battles. Maximum 1 MiB, 16 TSFs, 128 ground units and walkers combined, 10,000 BETA, 8 km formation span, 24 hours per timer. These bounds do not guarantee a particular frame rate or exact replay across runs.

The [sortie](../scripts/custom_missions/sortie.gd) inherits the ordinary mission scene. The [director](../scripts/custom_missions/director.gd) owns the schedule, objectives and seat permissions. AI flies a PilotMech with a waypoint controller and uses that seat's weapon magazines. The normal sortie steps the human pilot and gun systems. The observer is a camera in the same world viewport. The menu and runner read plans as data and keep custom battles outside campaign progression.

## Extended plan fields

Optional `briefing` text is limited to 500 characters. Also optional: `beta_cap` (the most live BETA across the battlefield, from the largest herd count up to 10,000; delayed forces count), `supply` (`{"at": place, "interval_s": 60 to 86400}`, a supply drop at that interval) and `start.insertion` (`"ground"`, the default, or `"orbital"`: Fly Mission drops an eight-TSF opening flight from orbit; watch and trials start on the ground). Groups can have `reserve` or a timed arrival, `lasers` for a herd and `slots` for allies. Slots use zero-based string keys. Each offset is a pair of metres right and back before rotation. A herd's `repeat_s` (5 to 86400 s, mixed herds without Laser-class) refills it at its point. Its `ramp` (needs `repeat_s`) grows it: `max_alive` (the herd's count up to 10,000), `add` (0 to 10,000 a wave), `every` (1 to 86400 s), `mix` (`mixed`, `light`, `armoured`, `tank`), `lasers` (0 to 16) from wave `laser_from` (2 or later, default 4), `forts` (0 to 4) from `fort_from` (2 or later, default 8); lasers and forts together fit within `max_alive`.

Supply up to 128 `events` in order. Each entry requires an `id`, `when` and `action`. Optional `after` names an earlier event. Use `source` for the trigger group and `target` for the group receiving an order. Area checks take a `point` and optional `radius` in metres. Use `value` for elapsed seconds or casualty percentage. Set `to` for redirects and `text` for a stage. A `signal` needs a `cue` or a `radio` line (a caption of 1 to 150 characters, no voice). The [event rules](../scripts/custom_missions/operations.gd) list all options.

## Smoke test

With an imported source project, run the following in a fresh PowerShell session at the Godot project root. It redirects settings and saves to a unique temporary directory. Close that shell when finished.

```powershell
$env:NDIV_CUSTOM_TEST = Join-Path $env:TEMP ("ndiv-" + [guid]::NewGuid())
New-Item -ItemType Directory -Path $env:NDIV_CUSTOM_TEST | Out-Null
$env:APPDATA = $env:NDIV_CUSTOM_TEST
$env:LOCALAPPDATA = $env:NDIV_CUSTOM_TEST
$env:NDIV_CUSTOM_MODE = "controls"
$env:NDIV_CUSTOM_PLAN = (Resolve-Path "data/ndiv_last_line.json").Path
Godot_v4.7.2-stable_win64_console.exe --headless --audio-driver Dummy --log-file "$env:NDIV_CUSTOM_TEST/game.log" --script res://tools/custom_mission_test.gd -- --auto --no-mods
```

Use `full` mode for an unattended scored defence. For a live firefight use `fight` mode, select `data/ndiv_quick_contact.json`, and replace `--headless` with `--windowed --resolution 1440x900` for screenshots. The controls test requires two available TSFs equipped with the default rifles. Look for the return-to-menu pass and check the log for script errors.

To exercise map editing, saving, test flight, handoff and the saved mission list, use the same isolated environment and run the builder test.

```powershell
Godot_v4.7.2-stable_win64_console.exe --windowed --resolution 1280x720 --audio-driver Dummy --log-file "$env:NDIV_CUSTOM_TEST/game.log" --script res://tools/mission_builder_test.gd -- --auto --loadscreen --no-mods
```

Use the isolated profile above with `res://tools/mission_templates_test.gd` to check seven populated templates on each map. Use `res://tools/mission_operations_test.gd` with `-- --auto --loadscreen --no-mods` for an Asagiri editor and battle run. Set `NDIV_CUSTOM_MODE` to `auto` for the trial or `stress` for a 180-tick capacity check. The AI test injects a local response and makes no provider request.
