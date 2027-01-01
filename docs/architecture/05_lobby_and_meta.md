# 05 — The base (lobby), pilots, characters, chat and romance

Line numbers are from 2026-11-15. Scope greps to `scripts scenes`, because the repo root also matches the stale copies in `.claude/worktrees/*`.

## 1. Which lobby is live
- **LIVE (default): the iso base.**
  - Scene `scenes/chibi_lobby.tscn`, script `chibi_lobby.gd` (class `ChibiLobby`), rooms in `data/iso_rooms/*.json`.
  - `LobbyLayout.iso()` is true by default. The menu's MULTIPLAYER page has a BASE / OLD LOUNGE toggle, and `--lobby=iso` also selects it.
  - Each lobby sets `Game.lobby_scene` when it opens, so a sortie returns to the lobby it left.
  - Host and client must run the same lobby (`Version` key `"lobby"`).
  - Dev flags: `--room=`, `--see-all`, `--old-pilots`, and the `--*-test` flags inside `chibi_lobby.gd`.
- **LEGACY but still needed: the old lounge.** `lounge.gd` / `lounge.tscn` (2D, top-down). Its variants are hub, h3c, base (3D, `--lobby=base`) and rooms (shelved).
  - **The iso base depends on it.** It preloads `lounge.gd` as `LoungeScript` for the consts `WINGMATES OFFICER_LOOK KURENAI_TIPS VEND MIRROR_LINES`.
  - `iso_follow.gd` extends `LoungeFollow`, and `iso_romance.gd` extends `LoungeRomance`.
  - **Don't delete or move those consts.**
  - **Stale docs:** `docs/lobby3d.md`, `docs/story/base_layout.md` and the comment in `lobby_layout.gd` still name hub or rooms as the default. The code says iso.
- **Shared "host" interface.** `SortieFlow`, `MissionBoard`, `LobbyMusic`, `PilotEnlist`, `TsfTerminal`, `LobbyNews` and `LobbyPanels` take `L` (either lobby) and call methods on it by name: `flow_*`, `board_mission_shown`, `_panel`, `_say`, `_prime`, `_sortie_compile`, `_mate_def`. **Both lobbies must keep those methods on the main node.**
- **Prototypes and test scenes, not reachable from the menu:**
  - `proto_lobby_3d`, `proto_lobby_paint`, `iso_test`, `testroom` and `lobby3d` (no outside references);
  - `kagari_walk`, `base3d`, `bedroom.gd` (marked obsolete), `wardrobe_test`.

## 2. Pilot data (autoload `Pilots`)

### Files
- `user://pilot.json` holds `Pilots.me` (slot 1). Empty means no pilot, or a dead one. Slots 2 to 4: `pilot_2.json` to `pilot_4.json`. See **Pilot slots and the campaign**.
- `user://account.json` survives pilot death. It holds unlocks, the wardrobe, `pilots_lost`, `prologue_done` and `new_pilot_due`.
- `user://server.json` is the base's shared record: rooms, the Hall of Heroes, the generated roster, deaths and romance claims. The campaign has its own, `campaign_base.json`. Only the host or a solo player writes it; clients get a copy.
- Tests use `test_*.json`.

### Pilot slots and the campaign (0.7.8)
- **Sortie pilots:** four slots (`Pilots.slots`, `slot`, `pilot_in(i)`, `select_slot`, `rename_slot`, `retire`). They fly the offline sorties and multiplayer, never the campaign. `account["pilot_slot"]` is the one flying, and `me` is always them. A death empties only its slot.
- **The campaign:** its own character and base (`campaign_pilot.json`, `campaign_base.json`). `Pilots.campaign` says which side is loaded: `me`, `server`, `PILOT_FILE` and `SERVER_FILE` are that side's. `enter_campaign`, `continue_campaign`, `new_campaign`, `enter_sorties`.
- `menu.gd` calls `enter_sorties()` each time it opens, so hosting, joining and PLAYTESTING are always the sorties' side.
- Shared by both: `account.json`, and the SORTIES FLOWN history.
- The board shows each side its own tabs (`MissionBoard.tab_open`).
- **Old saves** are converted once (`_convert_saves`), after a copy into `user://save_backup_before_pilot_slots`. Retired pilots go to `user://retired_pilots`, a campaign replaced by NEW GAME to `user://old_campaigns`.
- **CLEAR SAVE DATA** (SETTINGS, `save_clear.gd`) moves everything in `user://` but its `KEEP` and `SETTINGS` lists to `NDIV-save-<unix time>` beside the save folder. `start_check.gd` makes the move at the next start, before any script reads a save. A new file in `user://` that is a cache, a log or a setting, not progress, belongs in one of those lists.
- **Tests** have one side, as before: the split is on only with `--newgame-test` (starts in the campaign) and `--pilot-slots` (`Pilots.split()`). The test: `godot --headless --audio-driver Dummy --path . res://tools/pilot_slots_test.tscn -- --pilot-slots --flow`.

### The pilot record
- Identity: `name callsign look alive id created`.
- Progress: `sorties kills rank class grades story awards romance tsf`.
- Classes come from `PilotRanks` (`data/pilot_ranks.json`): ROOKIE → PILOT → VETERAN → ACE → ???.

### API
- Pilot: `create`, `finish_mission` (returns the Hall entry on death).
- Callsigns: `session_callsign`, `set_callsign`.
- Prologue: `prologue_pending`, `finish_prologue`, `campaign_state`.
- Story progress: `story_result`, `story_progress`.
- Bedrooms: `claim`, `room_of`.
- Memorials: `memorialise`, `strike_from_roll`.

### Prologue
- The campaign starts as the in-memory stand-in Kirishima (never saved). Code reading `me` must check `is_stand_in()`.
- The missions run `PROLOGUE = [prologue_01, tutorial_02, story_01]`.

### Generated pilots (`PilotGen`, `docs/pilot_gen.md`)
- `generate(seed, k)` is deterministic. The roster lives in `server.pilot_roster`.
- The Zero wing (kagari, tsukikage, hayabusa) fills AI slots first.
- A KIA recruits a replacement.

### Awards, cosmetics and death
- **Awards** (`data/awards.json`) are judged on the debrief. They are never wearable and are shown in your quarters.
- **Wardrobe** (`data/wardrobe.json`) is account-level. The old pixel-head cosmetics are mothballed.
- **Death:** a Hall entry, then `Fallen` records (which the cast remember), then the KIA card, then a new enlist.
- **Misconduct:** `misconduct.gd` → court-martial → firing squad → struck from the roll.
- **The FIREFLIES funeral** (`funeral*.gd`) is a canon story epilogue, not a funeral for each pilot.

### Figures
- `Chibi` (+ `ChibiRig`) and `Set4Pilot` (Meshy) are the base bodies.
- `PilotFigure` / `Set4Figure` are pilots outside the machine.
- `PilotPortrait` makes the dialogue portraits.

## 3. Character chat and romance
- **The chat window.** `CharChat` is a visual-novel window opened with E on an NPC.
  - The system prompt has a fixed cacheable front (voice cards, the world, `CharDossier`), then the state for this reply: `CharMemory`, mood, `Fallen`, `Romance.prompt_block`, and topic hooks from `ChatHooks`.
  - Replies are validated by `ChatHooks.check` / `scrub`.
- **Memory.** `CharMemory` keeps `user://memory/<pilot id>/<key>.json`, one per character per pilot, bounded and compacted.
- **Keys** (`AiShare`).
  - Own key (settings or `OPENROUTER_API_KEY`), or the host relays chat for guests (keys never cross the wire), or canned lines.
  - Test flags: `--chat-mock` and `--chat-relay-mock`.
- **Services** (`AiService`, SETTINGS > AI CHAT > AI CHAT SERVICE, `AiKeyPanel`).
  - OpenRouter is the default and keeps its own path in `CharChat.relay` (the model chain). Ollama, Ollama Cloud and OTHER (any OpenAI-style address) go to `AiService.relay`: one model, up to three request forms (thinking off, plain, roomy).
  - `AiShare.ready()` says whether this machine's service can answer. Each service has its own key; a new address drops the old key.
  - Test: `tools/ai_service_test.sh` (a stand-in server on this PC).
- **Romance.**
  - `Romance` covers v1: request, fly together, answer, dating. KIA ends it, and the host arbitrates claims.
  - `RomanceGen` is the same for generated pilots.
  - `LoungeRomance` / `IsoRomance` are the scenes.
  - `docs/romance_stage2.md` is design only.

## 4. Lobby multiplayer
- **Transport.** `Net.send_lounge(kind, data)` (reliable) → `lounge_msg`. `send_lounge_state(PackedFloat32Array)` sends at 10 Hz.
- **Iso base: `IsoNet`.**
  - Remote humans are `IsoWalker`s.
  - The state packet is `[x, z, yaw, move, seat, room, 0]`. Seat and room are indexes into `data/iso_rooms/base.json`, so both ends need the same data.
  - Messages: hello, server, prime, wing, ready / phase / launch, games, juke, vend, follow, chat.
- **Old lounge:** `_on_msg` / `_on_state` in `lounge.gd`.
- **Test:** `--mp-test=host:DIR` / `client:DIR` in `chibi_lobby.gd`.

## 5. Minigames and amenities
- **Games:**
  - Pool: `pool_game`, `pool_rules`, `pool_table`.
  - BETA-BASH cards: `beta_bash*`, networked.
  - Darts, arcade and washroom live in `chibi_lobby.gd`.
  - PEEPMASTER vending: `peep_vend`, `inventory`.
  - Smoking: `chibi_smoke`.
- **Terminals:** ARCHIVE (`tsf_net`), MISSION WATCH, `tsf_terminal` (paint and loadout), `wardrobe`, `mission_board`, the jukebox (`lobby_music`).
- **Life in the base:** `iso_life`, `iso_roster`, `iso_staff` (Yashiro), `iso_cast`. The shared fixtures are `lounge_fixtures` / `lounge_amenities`.

## 6. Gotchas
- **Hall, roster and deaths belong to the host.**
- **Any `--*-test` flag skips the enlist** and uses the test saves.
