# Taking over NEVER DIE IN VAIN (NDIV)

Start here if you are the new maintainer, human or LLM. This page says what the project is, what to read, and how to make a first change safely.

## What it is
A co-op mech combat game in Godot 4.7.2: you fly an 18 m machine (a TSF) against an alien swarm (the BETA), solo or with friends, from a walkable base between sorties. It is an unofficial, free Muv-Luv fan game. It has never taken money.

| | |
|---|---|
| Engine | Godot 4.7.2, Forward+. Exported builds use a patched engine (`tools/engine/`) |
| Code | GDScript, about 525,000 lines in 892 scripts, plus about 12,000 lines of C++ (`native/swarm/`) for the hot loops |
| Platform | Windows x86_64. The native library is only built for Windows; without it the game falls back to slower GDScript |
| Version | 0.8.0-alpha, in development. The last release was 0.7.13-alpha |
| Multiplayer | Host-authoritative over ENet, `NET_PROTOCOL` 121 |

## Who made it
NEVER DIE IN VAIN was created, designed and directed by **Cigar-Frog Games**, the original author, called "the Developer" in comments and docs. The code was written with AI coding assistants working to the author's direction, and those quoted requests are the author's own words. If you carry the project on, keep the author's credit, say plainly that yours is a continuation, and don't use the Cigar-Frog Games name for your own releases.

**You can copy, change and continue this project.** The code is under the GNU GPL (version 3 or later), so a version you pass on has to keep its code open. The author's own art, sound and writing are free to use with credit, but not to sell (CC BY-NC 4.0). `LICENSE.txt` has the terms. Making your own copy doesn't let you change this one: only people invited to the repository can do that.

Other people's models, sounds and scripts are here by their permission, and **they can withdraw it**. Read [PERMISSIONS.md](PERMISSIONS.md) before you publish anything.

## Read in this order
1. [docs/handoff/SETUP.md](docs/handoff/SETUP.md): get it running, and the paths to change on your PC.
2. [docs/architecture/README.md](docs/architecture/README.md): how the code fits together, then the page for the area you're changing.
3. [docs/handoff/NEWER_SYSTEMS.md](docs/handoff/NEWER_SYSTEMS.md): what was added after those pages were written.
4. [docs/handoff/CONVENTIONS.md](docs/handoff/CONVENTIONS.md): the rules that keep it working, and what the game is meant to feel like.
5. [docs/handoff/STATE_AND_KNOWN_ISSUES.md](docs/handoff/STATE_AND_KNOWN_ISSUES.md): what's unfinished, unproven or broken.

When you need them:
- [docs/handoff/ASSET_SYNC.md](docs/handoff/ASSET_SYNC.md): downloading and sharing models, textures and sounds, one command each.
- [docs/architecture/SCRIPT_INDEX.md](docs/architecture/SCRIPT_INDEX.md): every script and what it says it does. Search this first.
- [docs/handoff/ASSETS_AND_LICENCES.md](docs/handoff/ASSETS_AND_LICENCES.md): whose assets these are, and which aren't in the public repo.
- [PERMISSIONS.md](PERMISSIONS.md): who let the project use what, and how to take it out if they change their mind.
- [docs/handoff/SERVICES_AND_RELEASES.md](docs/handoff/SERVICES_AND_RELEASES.md): the online services, and how to build a release.
- [docs/handoff/REPORTS_AND_ACCOUNTS.md](docs/handoff/REPORTS_AND_ACCOUNTS.md): the Del key's bug reports, and handing over Sentry and Cloudflare.
- [docs/handoff/VOICES.md](docs/handoff/VOICES.md): every character's ElevenLabs voice ID, and how another account can use or remake them.
- [docs/MISSION_RULES.md](docs/MISSION_RULES.md): binding rules for any mission, route or wave.
- [docs/MODDING.md](docs/MODDING.md) and [docs/MOD_REFERENCE.md](docs/MOD_REFERENCE.md): every data file and key. Also the best reference for the JSON formats.

## Your first change
1. Find the script in the index and read its header comment. Headers hold the design and its test flags.
2. Reproduce what you're changing in a debug scene: `godot --path . -- --debug-scene=<id>`. The ids are in `data/debug_scenes*.json`.
3. Make the change in the shared system, not in one mission.
4. Run `tools/quick_check.sh` (Git Bash, about a minute).
5. If you touched networking, read [NET_RULES.md](docs/architecture/NET_RULES.md) and bump `NET_PROTOCOL`. If you touched the swarm step, change the C++ too and run the parity tests.

## Words you'll meet
| Word | Meaning |
|---|---|
| TSF / TSA | The player's kind of mech / a heavier, slower attacker (A-10, A-6) |
| BETA | The enemy. Tank-, Warrior-, Grappler-, Destroyer-, Laser-, Heavy Laser- and Fort-class |
| Laser ceiling | The height above which Laser-class can see and burn you. It shapes the whole game |
| NOE / HAF | Low fast flight / flat-out high flight |
| Sortie | One mission flight. "Modular" sorties are compiled from stages in `data/sorties/` |
| Operation | A mission made in the MISSION BUILDER (`data/operations/`) |
| The lounge, the base | The hub between sorties. The live one is the isometric base (`chibi_lobby.gd`) |
| CP | Command post, the radio voice that gives orders |
| "The Developer" | The original author, as quoted in comments and docs. Those quotes are the reasons behind decisions |

## About the comments
Many comments quote a request with a date. They record why something is the way it is, so read them before changing it. Some docs name tools, folders or chats that existed only on the original PC. SETUP.md lists the ones that matter.
