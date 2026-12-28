# Systems added after the architecture pages

The pages in `docs/architecture/` were surveyed on 2026-11-15 and only partly updated since. This page maps the larger systems that came later (0.7.6 to 0.8.0). Each script's header has the detail; [SCRIPT_INDEX.md](../architecture/SCRIPT_INDEX.md) lists them all.

## What changed in the overall shape
- **`Mods` is now the first autoload.** It mounts mods before any other script loads, so it must not name another game script.
- **`Xinba` is the last autoload.** It starts the built-in tech tree content.
- **`scripts/` is no longer flat.** `custom_missions/`, `dive/`, `pilot_comms/`, `skyline/` and `xinba/` are subfolders.
- **More of the game is data.** Guns, shields, machine stats, research trees and BETA kinds are JSON that mods can add to or patch.

## Missions made by players: GAME OPERATIONS
The MISSION BUILDER writes an operation (`data/operations/<id>.json`). It is compiled into an ordinary story mission, so the sequencer in page 04 still runs it.

| Part | Script |
|---|---|
| The menu pages, and the files | `custom_missions/operations_page.gd`, `operations.gd` |
| The editor, and its events page | `custom_missions/operation_editor.gd`, `operation_events.gd` |
| Finding every problem in a file | `custom_missions/op_audit.gd` |
| Events while it runs | `story_events.gd` |
| Respawns, taking over an AI machine, PvP | `op_respawn.gd`, `op_takeover.gd`, `pvp_match.gd` |
| A maker's own radio lines | `custom_missions/own_radio.gd`, `own_radio_net.gd` |
| BETA dropped or moved mid-mission | `beta_drop.gd` |
| Joining a mission already running | `join_run.gd` |

- **There are two builders.** `builder.gd`, `plan.gd` and `sortie.gd` are the OLD MISSION BUILDER (`ndiv.plan.1`). It shows only when the game runs from the project. New work belongs in the operations one.
- **A new one-off network event needs a line in `join_run.gd`** (`PARTS`, and its give and take functions). Otherwise a late joiner never hears about it.

## Data registries
| Registry | Data | Notes |
|---|---|---|
| `equipment.gd` | `data/equipment/` | Every hand gun and shield a TSF can carry |
| `tsf_stats.gd` | `data/tsf_stats/` | One file per machine |
| `tsf_custom.gd`, `tsf_builder.gd` | Mods | A player's own machine, registered beside the built-in styles. Use `TsfCustom.base_of()` before comparing a style name |
| `research.gd` | `data/research/` | Tech trees with their own currencies |
| `beta_kinds.gd`, `beta_big.gd` | `data/beta_kinds.json`, `data/beta_big.json` | New BETA kinds, and one-off large ones |
| `custom_pilots.gd` | Mods | Players' VRM or GLB characters. New code that draws a pilot must go through it |

If you add or rename a key, update `tools/modkit/mod_reference.json` and run `python tools/check_mod_reference.py`. A reader of mod data must report a bad value through `Mods.problem_in`, so the MODS page can show it.

## Xinba's tech tree
49 machines, 14 weapons and a research board, first made as a mod by Xinba. It is on by default for players and off in test runs unless you pass `--xinba=on`. Its classes extend ours, so a changed signature in `swarm.gd`, `weapons.gd` or `pilot_mech.gd` can break it. In a sortie, create those systems through `XinbaMake`. Read [XINBA_MOD.md](../architecture/XINBA_MOD.md).

## Combat and the machine
| System | Script |
|---|---|
| Autofire and player-set weapon behaviour | `tsf_os.gd`, `tsf_os_console.gd` |
| Target identification on the HUD, the tactical map | `target_id.gd`, `tac_map.gd` |
| Collision warning | `collision_warn.gd` |
| Carrying a crippled wingmate | `support_carry.gd` |
| Dropped weapons | `gear_ground.gd` |
| Enemy TSFs | `tsf_fight.gd` |
| THE REAVER, a boss | `reaver.gd` |
| Orbital reinforcements, and the player's own drop | `orbital_divers.gd`, `dive/` |
| BETA in tunnels | `tunnel_swarm.gd`, `tunnel_nav.gd` |
| VR | `vr_rig.gd`, [VR_CONTROL_SCHEME.md](../VR_CONTROL_SCHEME.md) |

## Performance
- **`frame_guard.gd`** cuts work when a PC falls behind. In solo it can switch the swarm and allied AI to half rate for the rest of the mission ([half_rate.md](../half_rate.md)). It stays off in co-op, VR, Hive tunnels, benchmarks and headless runs.
- **`auto_config.gd` and `auto_config_logic.gd`** choose graphics settings from two short benchmark flights. The logic half is pure and tested by `tools/autoconfig_unit.gd`.
- **Presets** are POTATO, LOW, RETRO, SHARP, NATIVE and ULTRA. Page 06 predates ULTRA.
- **[perf_audit.md](../perf_audit.md)** is the full measurement history. Search it before optimising; many ideas have been tried and measured.

## Online
| System | Script |
|---|---|
| The public server list | `server_browser.gd`, `tools/master_server/` |
| Getting through routers, then a relay as the last way | `punch.gd`, `relay.gd` |
| What another player's machine may tell this one | `net_guard.gd` |
| Bug reports and crash reports | `bug_note.gd`, `bug_quit.gd`, `bug_send.gd`, `crash.gd` |
| The update notice | `update_check.gd` |

## Text and translation
`lang.gd` handles the game's language, and `localisation/ndiv.pot` is the template translators use. After changing text on screen, run `python tools/localisation/make_template.py`. The release script fails if the template is out of date.

## Cities
`city_plan.gd` lays out a city from `data/cities/<id>.json`, `city_build.gd` builds it, and `city_traffic.gd` moves cars and crowds. Layout is seeded and must match on every machine, so the rules in page 06 about prop order apply.
