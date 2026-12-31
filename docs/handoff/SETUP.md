# Setup

## What you need
| For | Install |
|---|---|
| Running and editing | Godot 4.7.2 stable, standard build (not .NET). `winget install GodotEngine.GodotEngine` puts it where the scripts look; check the version it gives you |
| Test scripts | Git Bash and Python 3 |
| The C++ library | Python with SCons (`pip install scons`) and Visual Studio 2022 C++ tools |
| Models | Blender 5.2 |
| Voice, art and chat tools | Node.js, and your own API keys |

You only need the first two rows to run the game and change GDScript. The built C++ library is committed.

## First run
1. Clone the repository.
2. **Get the assets.** Models, textures, sounds and terrain are not in git: they are zips on the repository's Releases page, about 10 GB. This fetches them, checks them and puts them in place:

       python tools/assets.py get

   `--sources` adds the Blender and other source files, only needed to edit models. If it stops, run it again and it carries on.
3. Run the same command after every pull, and when you try someone's branch. It fetches only what changed, and keeps files you changed yourself. Uploading your own, and what its messages mean: [ASSET_SYNC.md](ASSET_SYNC.md).

   By hand instead: unzip every `ndiv-assets-*.zip` and `ndiv-by-*.zip` into the project folder, the ones with `update` in the name last and in name order, then run `python tools/public_snapshot.py --verify-assets .`. The `ndiv-extras-*` zips are old models and retired files: skip them.
4. Import once. This takes a long time the first time:

       godot --headless --path . --import

   Run it a second time if a scene reports a missing model.
5. Start it with `Play.bat`, or `godot --path .`.

Without the assets the game won't run, and scripts that `preload` one don't parse. `python tools/ci/fetch_preloads.py` downloads only those files (about 21 MB), which is enough for the parse check.

## Paths to change
| What | Where | Change it by |
|---|---|---|
| Godot's console exe | `tools/godot_path.sh` and some `tools/*.sh`, `tools/*.py` | They default to the winget folder in your home folder. Set `GODOT`, and also `G` for the scripts that read that name |
| Godot in the launchers | `Play.bat`, `PlayVR.bat`, `ClothingStudio.bat` | Edit the path if you didn't use winget |
| The patched release engine | `export_presets.cfg` `custom_template/release`, and `tools/export_release.sh` | Build it (`tools/engine/README.md`), or blank the setting to use Godot's own template |
| `C:/Claude Code/...` in docs and Blender scripts | Source files on the original PC | Not needed to run the game. Most are inputs to one-off conversions |

## Keys (all optional)
Keys come from environment variables and are never stored in the repo.

| Variable | Used by |
|---|---|
| `OPENROUTER_API_KEY` | In-game AI chat (a player can also paste a key in SETTINGS), and `tools/gpt-room` |
| `ELEVENLABS_API_KEY` | Recording voice lines (`tools/voice/`) |
| `MESHY_API_KEY` | Generating models (`tools/gpt-room/meshy.mjs`) |

The voice tools refer to voices by ElevenLabs ID. Voices designed in the original account won't exist in yours: [VOICES.md](VOICES.md) lists every character's voice ID and what you can do about it.

## Running tests
| Command | Does | Takes |
|---|---|---|
| `tools/quick_check.sh` | Every script parses, RPC senders are checked, format strings and decals are right | About 1 min |
| `tools/quick_check.sh full` | The above, plus the menu and nine debug scenes booted headless | About 6 min |
| `python tools/regress.py --list --all` | Lists the regression jobs (39) | Seconds |
| `python tools/regress.py --since <rev>` | Runs the jobs your changes touch; only new failures count | Minutes |
| `python tools/qa_sweep.py --only parity_` | C++ against GDScript, bit for bit | Minutes |

`data/regress/baseline.json` and `data/perf_baseline.json` were recorded on the original PC. Record your own before trusting a timing result: `perf_guard` fails on slower hardware without anything being wrong.

Any run with arguments after `--` uses separate `test_*` save files, so tests don't touch your own saves. All flags: [docs/dev_flags.md](../dev_flags.md) and each script's header.

## Building the C++ library
Close Godot, then run `tools/build_native.sh`. It fetches godot-cpp at a pinned commit. Changing a tuning number doesn't need a rebuild, because the C++ reads constants from GDScript when it starts.
