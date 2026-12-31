# State and known issues

As of 2026-12-28, from the original author's notes and the code. "Not tested" means exactly that.

## Where 0.8.0 stands
0.7.13 is the last release. 0.8.0 is feature-complete on its branch but not released. Its changes are in `CHANGELOG.txt`. Still to do before a release:
- A full export with the regression gate, with Xinba's content on.
- The update zip tried on a second PC.
- Real people playing co-op: the smoother BETA movement for guests has only been measured by tools.
- The automatic half-rate AI flown by a person.
- A quiet-PC frame rate test of everything together.

## Known problems
| Problem | What is known |
|---|---|
| Intel Arc cards drop out mid-mission on DirectX 12 | Cause unknown. The 0.8.0 engine logs `NDIV: device removed, Windows' reason ...`: look for it in reports |
| Some AMD cards crash inside AMD's Vulkan driver as a mission loads | DirectX 12 is the default in exported builds for this reason |
| A rare crash or hang on closing the game on Vulkan | Seen twice in 19 runs, then not once in 106. Cause unknown |
| A crash in `Dictionary.keys()` | Probably two threads writing one dictionary. The 0.8.0 engine survives it and logs `NDIV: a damaged dictionary` with the script's name |
| A crash in the MISSION BUILDER (0.7.12 and 0.8.0) | Fixed after 0.8.0: a warning wrapping differently beside the panel's scroll bar looped for good (issue #5, `tools/builder_panel_test.gd`). Memory use of 9 to 15 GB in the same report is not explained |
| Long silence before a custom mission's briefing | Not reproduced. Suspects: steps with no recording, or a pilot who isn't ready |
| Sound stutter on devices above 48 kHz | Changed in the 0.8.0 engine, never tried on a real 96 or 192 kHz device |
| 30,000 BETA in one mass | Occasional stutters of about 50 to 100 ms on a mid-range PC |

## Unfinished work
- **Pilot chatter.** About 60 drafted exchanges and 10 topics for set dialogue. Not in the game, and not in this repo.
- **Join in progress** works for custom co-op missions only, and hasn't been tried over the real internet. Ordinary sorties need every one-off event added to `join_run.gd` first.
- **`override.cfg`.** Godot reads this file beside the exe, so it can start outside scripts. Blocking it was discussed and parked, because RENDER THREAD saves its choice there.
- **Romance stage 2** is a design only: [romance_stage2.md](../romance_stage2.md).
- **VR** works on Quest 3 but is less tested than the rest. Several 0.8.0 changes haven't been seen in it.

## Technical debt
- `pilot_mech.gd`, `resupply.gd`, `seawall_site.gd`, `weapons.gd`, `sword_cqb.gd` and `evac.gd` are each over 5,000 lines. `tools/split_gd.py` can split them as it did the first eight.
- The old lounge (`lounge*.gd`) can't be deleted: the live base inherits from parts of it.
- `beta_meshes_old.gd` and the mothballed machine styles remain for comparison flags.
- About two dozen scripts have no header comment. `SCRIPT_INDEX.md` marks them.
- The older docs aren't all current. `docs/roadmap.md`, the `lounge_*` and `lobby_*` pages and the `trailer_plan_*` files are history. Trust the code, then the architecture pages, then the rest.
