# Xinba's mod, built in

Xinba's v4.1.7 (50 TSFs, 14 weapons, 7 racks, the F8 research board, co-op weapons) as part of the game: the mod's final version. Ported
from 4.1.6 as it was (tag `xinba-port-like-for-like`), then its bugs fixed for 0.8.0 (the Developer 2026-12-27); 4.1.7 merged over that
on 2026-12-29 with our fixes kept. Balance is still his:
change it only when asked.

## The switch
MOD SETTINGS > XINBA'S TECH TREE (`user://settings.cfg` `[gameplay] xinba`), read once at the start; a test run is the plain game
unless it says `--xinba=on`. On by default (the Developer 2026-12-27; `XinbaContent.DEFAULT`). Off, none of his scripts is loaded and
no data read. It also stays off, whatever the setting says, while his own mod is installed (any `ndiv_` pack loaded, or his scripts
started by an `override.cfg` beside the .exe: `XinbaContent.left_behind`) and in safe mode, which covers it as it does a mod
(`Mods.SAFE_FLAG`). The settings row says why. Crash and bug reports list it under Mods.

## Where things are
| | |
|---|---|
| `xinba/` | his data, models, art, sounds, laid out like `res://` (`xinba/tsf`, `xinba/data`, `xinba/patches` ...) |
| `scripts/xinba/research, performance, sonic, light` | his scripts. Tag `xinba-original-4.1.7` has them as they came (paths aside; `xinba-original` is 4.1.6): `git diff xinba-original-4.1.7 -- scripts/xinba` is every change of ours |
| `scripts/xinba/xinba_content.gd` | the switch, and the second place our loaders look: TsfCustom, Research, Equipment, TsfStats, Mods, Sfx |
| `scripts/xinba/xinba_boot.gd` | autoload `Xinba`: starts his two controllers, `XinbaResearch` (Pilot.gd) and `FrameStats` (Flight.gd) |
| `scripts/xinba/xinba_make.gd` | makes the sortie's machine, weapons, BETA, lasers, shield, smoke, supplies as his classes |
| `scripts/xinba/xinba_text.gd` | his English in the player's language, where it's drawn |
| `tools/xinba/import_mod.py` | how `xinba/` was made from his ZIP (hash-checked). `--scripts` would overwrite the edits above |

## New code: ask XinbaMake
In a sortie, `XinbaMake.swarm()`, `.weapons()`, `.fort()`, `.heavy_laser()`, `.shield()` ... in place of `Swarm.new()` and so on. Off,
they return the game's own. Cutscenes, the bombardment scene and display figures use the plain classes, as in his mod.

His classes extend ours, so a changed signature in `swarm.gd`, `weapons.gd`, `pilot_mech.gd` ... can break them:
`tools/quick_check.sh` parses his scripts too, and the regression tier has four jobs with it on (`xinba_*`). Two differ from his mod for that reason: `Tuning._land` (default argument) and
`Shield.cover_laser`, left out (ours is static, so his was never called).

## Languages
His text is Chinese and English side by side: `_t("中文", "English")`, `"English" if en else "中文"`, tables called `*_EN`. The English is in
`localisation/ndiv.pot` ("TSF research"; make_template.py `xinba_shown`), and drawn text goes through `XT.shown(text, en)`; Labels and
Buttons translate by themselves. New drawn text: measure it after `XT.shown`, and give `_txt` a width so a longer word shrinks. Chinese
stays Xinba's own, whatever a zh.po says. The guide (NOTICE_EN.txt) is in the template by paragraph; the patch notes stay English.

## Saves
His names, so modded players carry on: account `tech:xb_*`, `research.bal` `xb_sl` / `xb_ge`, `xinba_400`, `xinba_j8_tree`; files
`user://Xinba_*_400.cfg`, `Xinba_Melee.cfg`, `Xinba_WingFit_0711.json`, `xinba_light.cfg`. Never rename them.

## Tests
- `NDIV_XINBA=on python tools/regress.py --all`: our own suite with it on, as players have it. Without that the suite is the plain game.
- `tools/xinba_check.tscn -- --xinba=on | --xinba=off`: every machine, gun, node, 1960 stat figures (`tools/xinba/parity_stats.json`, worked
  out from his files on their own), buying, payouts, a modded account.
- `tools/xinba_owed.sh [name ...]`: board, hangar, weapons, racks, machines, co-op pairs. `tools/xinba_speed.py`: what it costs, off against on.
- `tools/xinba_sorties.sh [scene:tsf ...]`: real missions, his classes bound, no script errors.

## His bugs, fixed 2026-12-27
- `Account.gd`: a new account with nothing unlocked stopped his whole research side. A purchase is paid before it is granted; the J-8F
  migration leaves a read-only account alone.
- `Account.gd`: a new player's board opens in the game's language, not always in Chinese.
- `PartPaint.gd`: the BMPT can be painted in ADVANCED (rack mounts and hinges sit among its hull parts).
- `TacEffects.gd`, `Light.gd`: script errors while a mission loads and when his sunlight starts.
- `WingFit.gd`: a guest's bought wingman, `AuxPylons.watch` follows the swapped machine (each of its rounds was a script error).
- `GunFit.gd`: Type-94 Phase 3's inner 120 mm fire beside our Type 87-P.
- `Warhead.gd`: contact missiles (AIM-54C++, R-376M, the BMPT's) keep to their last dive; they bobbed at the aim point until the fuel ran
  out. A pod missile with no lock flies where the pilot aimed (`_unlocked`).
- `Board.gd`, the guide: "3.0/12", the game's version, two long titles, the ZIP's install steps. Its "Money and unlocks" section (editing
  account.json by hand) is out, in both languages (the Developer 2026-12-27).
- `XinbaMake.board_open()`: the hangar, quarters and equipment picker leave the keys to the open F8 board. A new scene with an `_input` of
  its own under the board asks it too.

## Fixed with 4.1.7 (2026-12-29)
- `WingPanel.gd`: the cockpit's blackout and red-out at high G read a `paused` the mission doesn't have, and failed every tick, in the
  mod's own release too. It shows now.
- `Pilot.gd`: the start checks for Sonic.gd and Light.gd are out: an exported build has no .gd files, so both would have stayed off.
- `NOTICE_*.txt`: the R6 paragraph stood above the guide's title.

## What it costs (2026-12-27, tools/xinba_speed.py, this PC)
- Off: nothing measurable. On: about 0.7 ms of CPU a frame, spread thin (his flight model 0.16, weapons 0.11, his own steps 0.15), and
  180 MB. Drawn at 1280x720 in the flythrough bench: 122 FPS off, 103 on, 110 on without his lighting.
- His lighting is off with nothing saved (`XinbaLighting`, scripts/xinba/xinba_lighting.gd). A preset picked, or AUTO-CONFIGURE's
  APPLY, sets it: on from MEDIUM up. AUTO-CONFIGURE's check flight flies with it, and drops it if the pick falls short that way.
- His lighting froze the first second of a mission (~140 ms of pipelines, plus late stalls of 40-55 ms). It's now set up before our
  warm-up, behind the loading screen (`XinbaMake.light_up`), and done again seven frames in, his own moment, since the mission sets its
  weather in between. Same values either way (`tools/xinba_sortie.tscn --xb-dump=`, against `--xb-light-late`).

## Left as they are
- jf120: its listed 27 damage and 1510 m/s never apply, as every 120 mm AP round is set to 82.5 at 1100 (may be meant).
- Leaving a practice range takes back what was earned there, which can include an unrelated gain.
- Co-op trusts what each player's machine says it owns, as ours does. Its handshake keeps asking a machine that never answers; his orders
  stay off for that match, nothing hangs.
