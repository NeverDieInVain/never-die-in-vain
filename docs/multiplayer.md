# Multiplayer: the MULTIPLAYER panel, and dying in co-op

The netcode itself (messages, channels, rates, `--netsim`, `--netstats`) is described at the top of
`scripts/net.gd`; the measured costs are in `docs/perf_audit.md` (Netcode overhaul). This page covers
what a player sees of the connection, and what happens when a human pilot dies in a co-op sortie.

## The MULTIPLAYER panel (F2, or MULTIPLAYER in the Esc menu)

`scripts/net_panel.gd`, owned by the Esc menu (`scripts/pause_menu.gd`), so it exists in the lounge
and in a sortie. Online only (F2 offline: "MULTIPLAYER ONLY"). It never blocks: in a sortie you fly on
with it up. F2 or Esc closes it (Esc closes it before it opens the menu).

| Shows | From |
|---|---|
| Our role (HOST / CLIENT) | `Net.role` |
| The server: the host's DuckDNS name (or THIS PC) and port; a client's host name, or DIRECT ADDRESS if it joined by an IP | `Hosting.duck_domain()`, `Net.server_label` (never an address, a token or a password) |
| The build and NET PROTOCOL | `Version.number()`, `Net.NET_PROTOCOL` |
| One row per human in the lobby: slot, callsign (YOU marked), class, ping to the host, loss, a quality light, where they are | `Net.lobby_pilots()`, `Net.classes`, `Net.link_of(slot)` |
| Our bandwidth, up / down (kB/s on the wire, after compression) | `Net.wire_totals()` (ENet's host statistics) |

* **Ping** is the round trip to the HOST: the host measures each client itself (our 2 Hz unreliable
  ping, smoothed: `Net.ping_ms`); a client measures its own and learns the other clients' from the
  host, which sends every client's ping and loss to every client once a second (`Net._link_q`, about
  6 bytes a pilot; only when there are two or more clients; NET_PROTOCOL 35). It includes `--netsim`.
* **Loss** is the worse of our own pings' loss (2 s unanswered = lost, smoothed over ~10 pings; this is
  what `--netsim`'s drops show in) and ENet's packet loss for that peer.
* **The light**: green under 80 ms, amber under 160 ms (or over 1.5% loss), red above (or over 5% loss).
* **Where they are**: LOUNGE, IN SORTIE (out on a sortie I'm not in), and in my own sortie FLYING, KIA,
  RELIEVED (arrested: scripts/misconduct.gd) or LEFT.
* **Cost**: a Timer refreshes it 3 times a second while it's open; nothing at all while it's closed.

Test: `--netpanel-test` opens it in the lounge (once another pilot is in) and in a sortie (5 s in) and
prints `NETPANEL ...` rows; `NETPANEL TEST <scene> <role>: PASS` once every ping is measured.
qa_sweep job `mp_netpanel` (the co-op sortie test under `--netsim=60,10,2`).

## Losing the host, and getting back in

`scripts/rejoin.gd` (its header has the rules and the times), on the main menu. 0.7.11.

* **Lost or ended?** `Net._note_lost`: a goodbye ends the link at once, a dead line only after ENet's timeout, so 6 s with no
  ping before the end (`LOST_AFTER`) means lost. A guest that was refused, kicked or never seated has nothing to rejoin.
* **What's kept**: how the guest joined and the password, in `Net.rejoin`, in memory only.
* **Waiting** is by the host's status port, or by the public list for a game found there. No knock and no relay key while the
  host is out. A host tells the list at once when it goes out or comes back (`Hosting.PHASE_HOLD`, `MASTER_GAP`).
* **The relay**: at most 2 goes a rejoin, with the key this guest already has for that game (`ServerBrowser._relay_key`; a key
  works for 8 hours), so the usual rejoin takes none.
* **The host** keeps the slot in mind by the pilot's name (`Net._lost_pilots`), and its hosting status names who was lost.
* In the first 90 s of a sortie a dead line is only noticed after up to 120 s (`Net.LOAD_TIMEOUT_MS`).

Test: `tools/rejoin/run.sh all` (two or three headless copies, a line that can go dead, a local public list and relay).

### JOIN IN PROGRESS (`scripts/join_run.gd`, 0.7.12)

A player joins a MISSION BUILDER operation that's already being flown, from the server list. Co-op only, off by default (HOST SETTINGS).
* **Which operations**: a sortie type whose own `variant.json` says `"join_running": true`,
  with no BIG BETA (`BetaBig`) in it: what one has done so far isn't in the state sent.
* **Who**: `Net._auth_host` checks version, mods, kicks and password as ever, then asks `JoinRun.refusal`: an ending under way, no free
  slot (an AI wingman's is theirs, dead or alive), one at a time, 120 s between two joins from one address.
* **The steps**: `hello` (seated in the lobby) > `load` (`Net._late`: what to load; it isn't in `sortie_group` yet, so nothing of the
  sortie is sent to it) > `catch` (in the group; the state so far in pieces, sortie event "jr") > `wait` (for an orbital or carrier
  opening) > in (one "go" with what must be the same moment, its `RemotePilot` made on every machine).
* **The state so far**: one entry in `PARTS` (adds up only, sent over many frames) or `PARTS_NOW` (with the "go"), with a `_give_` and a
  `_take_` function each. A feature that changes the world mid-mission, or keeps a state a guest is only told changes of, needs one.
* **Switch off**: no `JoinRun` node on the host, no message of its own, the old refusal.

Test: `tools/join_test.py` (a host and a later copy, headless; it sets what the two have side by side).

## How many players a custom mission is for

A custom mission can fit itself to its players (`scripts/custom_missions/player_scale.gd`: `scale_players`, `min_players`). The host
counts them once, in `Net.begin`: the launched group less those who picked WATCH, never AI wingmen. The number goes out as the last
argument of `Net._begin`. Each machine checks it (1 to 8, else the group's size) and puts it in the sortie's roll as the variant's
`players` before the mission is compiled, so all of them make the same one. A late joiner is sent that roll with the rest
(`SortieGen.roll_issue` checks it). Nothing changes it after the launch. A mission with neither setting has no `players` in its roll.

Tests: `tools/player_scale/test.sh` (the numbers, the builder's page, a host and a guest, a late joiner).

## A mission maker's own objectives

`scripts/story_objectives.gd`. The host's events add them and mark them done or failed, and the host decides the win and the loss; a
guest's own events never touch them. Sortie event `opob`: `{"o": [[place in the mission's list, state], ...], "e": ending}`, state 0 active,
1 done, -1 failed, ending 1, -1 or 0. All of it goes each time, on a change and every 5 s. A guest checks the lengths, places and states and
takes the words and markers from its own copy of the mission, so no text crosses here. JOIN IN PROGRESS carries the same list (`objs` in
`join_run.gd`'s events), and what a late joiner first gets isn't announced as news. The waypoint is the `opmk` of any maker's mark.

Tests: `tools/objectives/test.sh` (the rules, the builder's page, a mission won and one lost, a host and a guest, a late joiner).

## A mission maker's own sounds

A custom mission travels in the prime (or a late joiner's launch) without its sounds: its lines name them by id, the first 16 bytes of the
sound's SHA-256. `scripts/custom_missions/own_radio_net.gd` fetches the bytes over the decal channel (`Net._decal_msg`, message kinds 16 to
19): a guest asks the host, and the host asks the guest who primed it. 64 KB/s to each player in the lounge, 16 KB/s in all once anyone is
flying. Size, form and hash are checked (`OwnRadio.take`), nothing is written to disk, and nothing is decoded but the game's own form (IMA
ADPCM, 22 kHz mono): a guest never parses another player's WAV or MP3. A line whose sound isn't there shows its words.
WHEN a line goes out is the host's word (sortie event `opln`, `story_events.gd`). A guest that hears nothing 8 s after its own event fires
says the line itself.

Tests: `tools/own_radio/test.sh` (files, saving, the builder's page, flights, a guest without the sounds, a guest who leads, a late joiner,
and what a stranger could send).

## Players' own decal images

A TSF's decals travel with its livery (the last field of `Livery.pack`, `TsfDecals.pack_marks`); a player's own image is named
there by its id, the SHA-256 of its pixels. The pictures go separately, through `scripts/decal_net.gd` (NET_PROTOCOL 107): read
its header before changing anything, and treat every byte as a stranger's.

* A guest asks the host for the ids it hasn't got; the host asks their wearer, checks the PNG (size and header before decoding,
  then the id against the pixels), packs it again and sends that on. Guests never hear each other. Nothing unasked-for is taken.
* 128 px, 40 KB an image; 8 images a TSF; 24 from one player and 64 (or 2 MB) in a session; 48 KB a second to each player, on
  channel `CH_DECAL`, and only while the sender is in the lobby. What isn't across by the launch isn't drawn that sortie.
* In memory for the session; another player's image is never written to disk.
* **SETTINGS > GAMEPLAY > OTHER PLAYERS' DECALS**: PRIVATE GAMES (the default), ALWAYS, NEVER. The host says whether its game is
  on the public list (`Hosting._master`, now or earlier in the session); a guest that hasn't been told yet, or found the game on
  the list itself (`ServerBrowser`), counts it as public. While they're hidden, none is asked for.

Tests: `tools/decals/net_test.sh` (two or three copies on this PC), `tools/decals/test.sh` (codes, saves, malformed images).

## When a human dies in a co-op sortie

### The dead pilot

1. The death itself as solo: the black (HatchCam / CockpitDeath) where there is one, the radio stops
   (`radio.mourn`), one living AI wingmate's grief call, and 5 s later CP's "signal lost" call.
   The screen: SIGNAL LOST and the cause over the dying feed.
2. **SPECTATING** (`scripts/spectate.gd`), 9 s after the death, if another pilot still flies: you ride
   in a living human's cockpit (no living human but the sortie still running: the AI wing). Our own
   cockpit seated on their machine's pose, which `RemotePilot` already plays back smoothed (jitter
   buffer, interpolated position / heading / roll / stance; their aim and head look from the same
   state). The HUD: SPECTATING: <callsign>, their speed, altitude, mode and lost parts (propellant and
   heat aren't on the wire, so they aren't shown), the wing roster, the radio. Space / left click: the
   next pilot, right click: back. The radio comes out of mourning (the flight's radio again); the
   world's sound follows the camera. Nothing reaches the watched machine, and **no new network traffic**:
   it all comes from the pilot states every machine already receives.
   **F6 (KeyBinds `free_camera`): the free camera** (`FreeCam.lost`, `scripts/free_cam.gd`), and back to the cockpit. It opens
   behind the TSF you were riding with. WASD / E / Q move, the wheel zooms, Shift goes faster, a left click follows a TSF
   (again: the next one), a right click the one before. It's the camera only: your lost machine, the respawn countdown and the
   TAKE OVER prompt (TAB, T) work as in the cockpit view, and it ends whenever spectating does. Not in PvP. The host can turn it
   off: HOST SETTINGS, `[host] free_cam`, on by default, read when the session is made and carried to guests in the base's record
   (`Pilots.server["free_cam"]`), or in JOIN IN PROGRESS's first word (`"fc"`).
3. **A dead CLIENT can RETURN TO LOBBY** (Backspace, or the Esc menu; a confirm): the pilot goes on the
   record as killed in action, the lounge shows the KIA card, then the enlist for a new pilot. The new
   pilot can't go back into that sortie from the lounge (its roster is fixed at launch, but for JOIN IN PROGRESS, below). On the host, the
   client's machine stays on the field as a wreck, the debrief still lists them as KIA, and their death
   record reaches the host's Hall of Heroes even though the host is still flying (`Net._on_lounge_net`
   "kia"). When the sortie ends, BASE NETWORK reads its result out in the lounge (the host's
   `Net.post_result`, the line MISSION WATCH shows).
4. **The dead HOST can't leave**: its game runs the sortie (the BETA, the AI wing, the story). It
   spectates, and is told "HOST: your game runs this sortie - you'll return when it ends". R no longer
   ends the sortie for the pilots still flying; the Esc menu's RETURN WING TO BASE still can, behind a
   confirm that says so.

### Watching with a wing (`scripts/watch_along.gd`)

A custom co-op mission primed online: the MISSION BOARD has FLY / WATCH for each player, till the launch. A watcher's TSF is
flown on its own machine by the story's autopilot with the custom missions' test pilot over it, the free camera on. F6 takes the
controls and hands them back. TAB follows the next TSF. The TSF can be hurt and lost; then the watcher is a lost pilot in the free
camera (4.5 s after the loss), and back to watching after a respawn. A lost watcher counts as any lost pilot does: the mission goes
on while a human is alive. No rewards, even after F6. No live map, stop or speed: the others are flying in real time.
Not in PvP, not with the host's free camera off, not for a player who joins in progress. The orbital drop, the deck start and the
boarding play first. On the wire: only the lounge message "watching" {on}, for the board's WATCHING line.

### The survivors

* On the host, the nearest living AI wingmate grieves for the dead human (its radio only: clients don't
  hear AI grief for a human; see the proposals in the 2026-10-11 report).
* The roster shows the dead pilot red; their machine falls as it died (a wreck; a pod or a figure if
  they ejected); the FLIGHT RECORDER (L) can replay their last moments.
* The sortie goes on as long as one human is alive. When the last one dies, the host resolves the
  rest of the sortie (`scripts/after_action.gd`: the AFTER-ACTION board on every machine), then the
  debrief, then R / the host's return to base.

### Records

* Each machine records its own pilot (`Pilots.finish_mission` on the way back): KIA, the pilot gone
  (permadeath), no class credit for that sortie, the romance ends with the pilot.
* The host keeps the base's record: the Hall of Heroes / the Fallen (`Pilots.memorialise`), the room
  sealed, a partner released. A client's KIA goes to the host as a lounge "kia" message.

### Tests

* `tools/sortie_test.sh -m together` with `HOST_EXTRA` / `CLIENT_EXTRA` (arguments for one copy):
  * client dies first: `HOST_EXTRA="--invuln" CLIENT_EXTRA="--kia=me@15 --spectate-leave=20"
    SORTIE_EXTRA="--spectate-test --sortie-test-rtb=80"` (qa_sweep `mp_death_client_first`)
  * host dies first: `HOST_EXTRA="--kia=me@15" CLIENT_EXTRA="--invuln"
    SORTIE_EXTRA="--spectate-test --sortie-test-rtb=70"` (qa_sweep `mp_death_host_first`)
* The free camera and watching: `tools/lostcam/mp.sh` (a host and a guest, `--lostcam-test`, `--lostcam-stay`, `--watch-along`,
  `--watch-f6=S`; `LOSTCAM` and `WATCHER` lines) with the missions beside it, `tools/lostcam/menu.gd` (WATCH from the main menu),
  and `tools/sortie_test.sh -m together` with `--sortie-op=<file> --watch-pick` (the board's choice).
* `SPECTATE ...` lines: the target, the camera's distance from their cockpit, their speed and mode.
