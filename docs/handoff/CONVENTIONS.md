# Conventions

## What the game is meant to be
These were the original author's intentions. You may take it elsewhere, but much of the tuning only makes sense in this light.
- **Hard on purpose.** Not a power fantasy. Ammo, fuel and wingmates run out, and mistakes cost limbs and lives. AI wingmates are competent but mortal.
- **Two halves.** Brutal sorties, then a calm base to wind down in. Rewards are cosmetic or collectible, never power. (Xinba's research tree is the exception.)
- **Calm against chaos.** Quiet when nothing is happening. Alarms, radio and warnings stack up when it goes wrong.
- **Weak PCs must run it.** Playing with friends is the point, and some have old laptops. Frame rate comes first, then network latency.
- **Free.** No sales, donations or paid items. It uses someone else's setting.

## Code
1. **One shared system per behaviour.** Missions say where to go and what the job is; shared code does the moving, holding, resupplying and shooting. Per-mission copies meant fixing the same bug several times.
2. **A note about one mission is a note about all of them.** When you fix a track, line or setting, search every mission and sortie that uses it.
3. **Lockstep pairs.** Change both sides:
   - `swarm.gd` and `native/swarm/src/swarm_core.cpp`
   - `Terrain.height()` and the height shader
   - `PilotMech` and `Wingman` movement rules
   - `seawall_site.gd` and `wall_pass.cpp`
4. **Co-op depends on determinism.** Anything random in building the world uses the mission seed, or runs on the host and is sent.
5. **Header comments are the documentation.** Say what the script is for, its design doc, its data file and its test flags. `SCRIPT_INDEX.md` is generated from them.
6. **Typed classes over Dictionaries,** gradually, when you're reworking a system anyway. The swarm's creature records stay Dictionaries, because the C++ reads them.
7. **Test flags** are read from the arguments after `--`. Add new automated ones to `Game.automated()`.
8. **Trace a random event by forcing it.** Add a debug scene that makes it happen; don't fly missions hoping.
9. **Bump `BuildCache` `CODE`** when a cached builder's output changes, or old results are reused.

## Measuring performance
- Compare whole missions, several pairs of runs, on an otherwise idle PC. Missions are random, so one pair proves nothing, and 30-second benchmarks have missed real slowdowns.
- `--prof` forces rounds onto the slow GDScript path. Use `--cpuprof` for weapons.
- Headless runs can't show stutter from the graphics card or the separate render thread.
- Cutting BETA numbers is the last resort. Make them cheaper first.

## Names and tone
- Class names are "Laser-class", "Tank-class" and so on. A Laser-class group is never a "nest" in player-facing text, though the code uses `nest` for a formation.
- Speeds shown to people are in km/h. The code uses m/s.
- Japanese characters are voiced in Japanese with subtitles.
- Read [dialogue_style.md](../dialogue_style.md) before writing lines and [VOICE_PROMPTING.md](../VOICE_PROMPTING.md) before recording them.

## Git
- Commit messages and PR titles use Conventional Commits: `type(scope): lowercase summary`. The body says what changed and why, in plain sentences.
- `mothball` and `archive` folders held retired files in the original repository. They aren't in the public one.
- Before the public release the project had about 8,000 commits. That history isn't published: it was over 30 GB and held private material. Commit hashes in comments and docs refer to it and can't be looked up.
