# Instructions for AI coding agents

You are working on NEVER DIE IN VAIN, a Godot 4.7.2 game. Read [HANDOFF.md](HANDOFF.md) first.

## Finding things
- Search `docs/architecture/SCRIPT_INDEX.md` before grepping. Several scripts are over 5,000 lines: read the header and the function you need, not the whole file.
- Big classes are split into layers, each extending the next (`swarm.gd` > `swarm_state.gd` ...). To find a function: `grep -n "func name" scripts/<stem>*.gd`.
- A number in a `docs/architecture` page may be old. The code is the authority.

## Before you edit
- Models, textures and sounds are not in git. If one is missing, or after a pull or a change of branch: `python tools/assets.py get` ([ASSET_SYNC.md](docs/handoff/ASSET_SYNC.md)). The first run is about 10 GB: ask first.
- Read the script's header comment. It usually names the design doc and the test flags.
- Missions, routes, waves or waypoints: `docs/MISSION_RULES.md` is binding.
- RPCs, lounge messages or anything a guest sends: `docs/architecture/NET_RULES.md` is binding.
- `swarm.gd` functions mirrored in `native/swarm/src/swarm_core.cpp` must be changed in both, then rebuilt and parity-tested.

## Never
- Rename "private" functions without searching for callers: many underscore names are used from other files, and the C++ calls some by name.
- Reorder `main.gd`'s `_physics_process` stages, or the seeded build order in props, sorties and pilot generation. Either breaks co-op.
- Make a per-mission copy of a shared behaviour.
- Commit keys, `.godot/export_credentials.cfg`, player reports or save files.
- Run `tools/assets.py put` unless the person you work for asked for that upload: it publishes the files for good.
- Commit models or sounds listed as held back in `docs/handoff/ASSETS_AND_LICENCES.md`.
- Add payments, donation links or paid items.

## Checking your work
- `tools/quick_check.sh` after any script change: parses every script and lints RPCs and format strings.
- `tools/quick_check.sh full` also boots the menu and nine debug scenes (about 6 minutes).
- `python tools/regress.py --since <commit>` runs the regression jobs your changes touch.
- Pull requests run `.github/workflows/ci.yml`: the lints, a file check, and a parse of every script. It never boots the game, so still run the checks above.
- After adding, removing or re-describing a script: `python tools/script_index.py`.
- Run Godot headless with a timeout, one instance at a time: `godot --headless --audio-driver Dummy --path . -- --debug-scene=<id> --quit=12`.
- A headless run can't show visual bugs, stutter or render-thread faults. Say so if that is all you ran.

## Commits and pull requests
- Use Conventional Commits for commit messages and PR titles: `type(scope): lowercase summary`, e.g. `fix(audio): keep the jukebox silent while the base loads`.
- In the body, say what changed and why, in plain sentences.
- Follow `.github/pull_request_template.md` for PR descriptions.
