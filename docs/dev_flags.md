# BUG NOTE (Delete) and voice-line flags

## BUG NOTE: Delete, anywhere

Saw something odd mid-run? Press **Delete** (the menus, the lounge, a sortie; every build, the
exported release included, so friends can use it too). The game grabs the frame and a snapshot of
its state at that instant, then a small window asks what happened. Type it, then **SAVE** (or
**Ctrl+Enter**); **CANCEL** (or **Esc**) throws it away. While the window is up every key goes to
it: nothing leaks into flight or the lounge. While typing in a text box (chat), Delete just deletes.

- **Solo sortie**: the game pauses (the radio, music and clocks stop where they are) and resumes
  exactly as it was. An open Esc menu or P pause stays paused after.
- **Multiplayer**: the shared world can't be paused. Only your controls are held (your machine
  holds its course, as while typing in the chat); the note says it was multiplayer.
- **Lounge / menus**: never paused (as the Esc menu); the pilot stands still.

After SAVE the window shows where it went, with **OPEN FOLDER** (the file manager, the file
selected); a toast says `Saved to <path> (report #N)`. Enter / Esc goes back to the game.

### player-debug_<session>.txt: one file per launch, to send

Every saved note is **appended** to one plain-text file, numbered `REPORT #1, #2...`, with a
`SESSION` header once per launch (version, build / commit, OS, CPU, RAM, GPU + driver, screen,
window mode, vsync / fps cap, the graphics preset and every graphics option, audio device,
input devices). Where it is:

- each launch writes its own file, `player-debug\player-debug_<YYYY-MM-DD_HH-MM-SS>.txt` (reports numbered from #1), in:
- exported build: next to the game's .exe; if that folder isn't writable, `Documents\NeverDieInVain\`
- dev / editor runs: the project's user data folder (`%APPDATA%\Godot\app_userdata\NDIV\player-debug\`)
- tests: a per-process test file (`user://test_saves/<pid>/`), never the real one

Each entry is readable text: the typed note (multi-line), the screenshot's path, WHEN / WHERE
(real and mission time, mission, sortie roll, zone, beat, MP, paused or not), MULTIPLAYER (role,
callsigns, ping / loss), PLAYER (position, altitude / AGL, speed, heading, mode, health per part,
propellant, heat, clingers, weapons and ammo per gun, pintles, TSF), VIEW (cockpit / chase /
outside, the tactical map), WING (each pilot's state, where from you, damage, ammo, the AI's
state), BETA (counts by class within 0.5 / 1 / 3 km, the nearest of each, clinging, the herds),
LASER-CLASS / CEILING (confirmed groups only, the ceiling), OBJECTIVES, PERFORMANCE (fps, average
/ 1% low / worst frame over the last 10 and 30 s, the hitches, draw calls, GPU when measured,
memory, objects, the mission profiler's sections when the FPS COUNTER is DETAILED), EVENTS (the
last 60 s from `scripts/event_log.gd`: radio lines, kills, damage taken, deaths, mode / phase /
weapon / view changes, warnings, keys), ERRORS, and the last 150 engine log lines. Same privacy
scrubbing as below. Over 8 MB it's moved to `player-debug.old.txt` at the next launch's first
report. Delete the file to start fresh.

**EventLog** (`scripts/event_log.gd`) is the only always-on part: a fixed 256-entry ring
(preallocated arrays, no allocation per event) plus a 4096-frame time ring; a 4 Hz poll of a few
fields logs changes. Measured (headless, debug build): ~0.6 us a frame, ~1 us an event, ~11 us a
poll: about 0.12 ms per second at 144 fps.

    user://bug_snapshots/<YYYYMMDD_HHMMSS>/       (%APPDATA%\Godot\app_userdata\NDIV\bug_snapshots)
        note.txt        the same text as its player-debug.txt entry (+ the session header), the
                        flagged voice line
        screenshot.png  the frame from the moment Delete was pressed (not in headless test runs)
        state.json      the game state at the press: player (pos, vel, mode, stance, parts, fuel,
                        heat, weapons and ammo), each wing pilot (slot, callsign, pilot class/rank,
                        pos, parts, ammo, state), BETA (alive by kind, groups, latched, the 16
                        nearest), story (beat, objective, detour, marker, queued lines), laser
                        ceiling, radio (last 10 lines), net (role, slot, callsigns), settings, FPS;
                        in the lounge: room, nearby people, terminals
        log_tail.txt    the last 400 lines of this session's log
    user://bug_snapshots/<YYYYMMDD_HHMMSS>.zip    the same files in one zip: what a friend sends

The last 40 snapshots are kept. **Privacy:** nothing secret goes in. Secret-looking settings keys
(key / token / password / secret) are left out of state.json, and every file (and the flag's note)
is scrubbed: the secrets the game knows (the OpenRouter key, the DuckDNS token, the lobby password),
the settings file's secret values, the API-key environment variables, key-like strings (sk-or-...,
long hex or base64, UUIDs) -> `[REDACTED]`; IP addresses -> `[IP]`; the user's home folder
(C:\Users\<name>) -> `<HOME>`. Other players appear by slot and callsign only.

Code: `scripts/bug_note.gd` (class `BugNote`, set up by `Game._ready`; no per-frame cost).
Test: `--bugnote-test=sortie --mission=story_02 --auto=story`, `--bugnote-test=lounge`, and
`--bugnote-test=mp` in a two-copy sortie (`SORTIE_EXTRA=--bugnote-test=mp tools/sortie_test.sh -m together`).
Each prints `BUGNOTE TEST <mode>: PASS`; tests write `user://bug_snapshots_test`, never the real folder.
Heavy moments: `--bugnote-at=<mission t>[,<t>...]` with any mission or `--debug-scene=` (windowed too, so the
real screenshot is taken) presses Delete at each time, saves and closes, and prints
`BUGNOTE AT <t>: open <ms> ms, <n> BETA clinging on you, ...` (e.g. `--debug-scene=ff_kurosawa
--bugnote-at=3,10,20,30 --quit=45`: up to 69 clinging). Ends with `--quit`.

## Voice-line flags

Hear a weak take or a bad line? Press **Delete** while it plays, or up to about 3 s after it ends:
the BUG NOTE window lists the line(s) on the air at the press. Tick **FLAG THIS VOICE LINE** (and
pick a reason: VOICE, LINE, TIMING, MIX, or none) and SAVE: the usual record goes to
`dev_flags.jsonl` (with the note and the snapshot's folder name in `note` / `bug_note`) and the
flagged line goes into note.txt. With nothing on the air you still get a "no line" entry with the
context.

**Shift+Delete** (dev runs only) is the quick key: it flags straight away, no window, with a reason.
Press it again within 2 s to cycle the reason: VOICE, LINE, TIMING, MIX. The flag is written once
you stop pressing. A small amber toast confirms it: `FLAGGED: <speaker> — <first words>`. (Shift is
also boost, so in flight you get a short boost as well.)

It works everywhere a voice plays: the mission radio (including lines heard over the top, assembled
callsign calls and generated pilots' takes), the briefing-room projector and the lounge slide
briefing, the lounge PA, the funeral, the cockpit death (your own plea and scream, the scream
pool), the onboard system voice, the army net, MISSION WATCH, and the menus.

## When it's on

- The voice hooks record in **every** build, exports included (one array append per voice line; the
  "still audible" check runs at 10 Hz), so the BUG NOTE's tick box works for friends too: their
  flags go to their own `user://dev_flags.jsonl` and into the bug note.
- The **Shift+Delete** quick key: on when you run the project folder with the Godot binary (e.g.
  `Play.bat`: no `template` feature tag); off in exported builds.
- `--devflags` forces the quick key on; `--no-devflags` turns the hooks and the tick box off (each
  hook is then one bool test).
- `--devflags-log=<path>` writes somewhere else.

## The log

One JSON object per flag, appended to `user://dev_flags.jsonl`:

    %APPDATA%\Godot\app_userdata\NDIV\dev_flags.jsonl
    (C:\Users\<you>\AppData\Roaming\Godot\app_userdata\NDIV\dev_flags.jsonl)

The game prints the full path on start-up (`DEVFLAGS on: ...`) and on each flag. Tests and
automated runs write `test_saves/<pid>/test_dev_flags.jsonl` under the same folder (one folder per test
process, removed when it quits), never the real log.

Each entry has:

- `wall`, `unix`, `session_s`, `build` (version + commit), `commit`, `reason` ("" for none),
  `no_line`; from the BUG NOTE also `note` (the typed note, scrubbed) and `bug_note` (its folder)
- `context`: `scene`, `mission`, `paused`; in a mission `mission_t`, `beat` / `beat_t` (story
  missions), `radio_t`, `radio_current`; in the lounge `area`, `phase`
- `lines` (newest first): every voice line that was audible or ended within 3 s:
  - `id`: the line id (radio_lines*.json, briefing_lines.json, pa_lines.json; the bank line id for
    a generated pilot is in `generated.lid`)
  - `where`: radio, radio_over, briefing, lounge_briefing, pa, funeral, cockpit_death, eaten_vox,
    sys_voice, army_net, mission_watch
  - `speaker`, `speaker_name`, `voice` (the ElevenLabs voice: radio_lines.json speakers, the
    player's chosen voice or a story persona's, or the generated pilot's pool voice)
  - `files`: what actually played. An assembled call lists its callsign clip(s)
    (`audio/radio/cs/...`) and its body (`audio/radio/body/<id>.wav`); a generated pilot lists
    `audio/pilots/<voice>.wav#<clip>` for each part
  - `ja`, `en` (the script), `subtitle` (what was on screen), `audible`, `started_s_ago`,
    `ended_s_ago`, `clip_s`, `game_t`

## Triage

    python tools/dev_flags_report.py                 # the real log
    python tools/dev_flags_report.py <path.jsonl>    # any log
    python tools/dev_flags_report.py --since 2026-10-10 --all

The report groups flags by voice and by line id (with files, text, reasons and the last context),
counts the reasons, and lists the "no line" flags. By default each flag counts its most likely
line: the first one still audible, else the newest; `--all` counts every line in each flag.

## Code

`scripts/dev_flags.gd` (class `DevFlags`, set up by `Game._ready`). Voice hooks are one line where
a voice starts: `DevFlags.radio(...)` in radio.gd, `DevFlags.gen_take(...)` in pilot_radio.gd,
`DevFlags.note(where, id, player, info)` elsewhere.

Test: `--devflags-test=radio` (in a mission: a call, a late press after a plain take, the
Shift+Delete reason, a "no line" press; plain presses go through the BUG NOTE's tick box),
`--devflags-test=off --no-devflags` (no tick box, nothing logged),
`--devflags-test=briefing --briefing-test=story_01:<dir>` (the briefing projector). Each prints
`DEVFLAGS TEST <mode>: PASS`. Run them headless with `--audio-driver Dummy`.
