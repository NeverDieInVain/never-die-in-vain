# Player callsigns (built 2026-10-09)

The Developer's request: a pilot picks their callsign when they enlist, from a list or typed. Since 0.7.8 a pilot has one callsign, the same offline and online (the Developer 2026-12-17, with the pilot slots: `docs/architecture/05_lobby_and_meta.md` 2). Sortie pilots pick from the whole list; the campaign's own character picks from a short one of the coolest.

## The two kinds
- **List callsign:** one of the 273 in `data/pilot_pool.json` (the five Discord mods BOBO, RAT, NEMO, KACO and EXCALIBUR added 2026-12-18; XINBA 2026-12-28, so far only in the voice tsf_f1, urgent `name_` and calm `namec_`: the other voices call that pilot by slot). Every AI voice has a name clip for it (`name_<CALLSIGN>` in `audio/pilots/<voice>.wav`), so the generated wingmates say it on the radio: "Reaper, BEHIND YOU!"
- **Custom callsign:** typed by the player. It's sanitised to uppercase letters, digits, hyphens and single spaces, at most 12 characters (`Pilots.clean_callsign`).
  - It's shown as text everywhere (HUD tag, lounge, debrief, memorial, LLM chat).
  - On the radio that pilot is called by their wing slot ("Zero-4, behind you!"). There's never a silence or a broken join: `PilotRadio.build` only uses a name clip that exists in that voice, otherwise it uses the slot clips.
  - The voices have no bare-number clips ("Four"), so the informal form is the slot form too. Recording `to_<n>` number clips per voice (tools/voice/pilotgen.mjs) would add it.

## Which list, when
- **The campaign's character** (`Pilots.whole_pool()` false): the curated picks in `data/player_callsigns.json`, under headings. Not seen in play for now: the campaign stops at the prologue, flown as Kirishima. The Developer can condense or reorder that file freely. An entry that isn't in the pool is skipped.
  The Developer culled it to nine on 2026-11-06: KAGE, RONIN, FROST, ACE, JINX, FLARE, TAMA, ROOSTER, MAVERICK. A save already flying a culled callsign keeps it, and its voices.
  The seven two-word callsigns (NIGHT SHIFT, TOE TAG...) left the pool the same day. A pilot who already has one keeps it: recruits keep their banked clips, and a player is treated as custom (called by slot).
- **Short forms:** a pool entry can carry `casual` + `ja_casual`. MAVERICK is "Maverick" in formal and urgent calls and "Mav" in calm banter (its `namec_` clip) and in AI chat.
- **A sortie pilot**, offline and online: the whole pool, with style filters (MILITARY / GRIM / JAPANESE / ANIMAL / FOOD / MEME) and a search box. It's used in two places:
  - the enlist step in the base;
  - CALLSIGN on the main menu's PILOTS page (`scripts/pilots_page.gd`), for any slot. MULTIPLAYER > PILOT opens the same page.
- **Both:** RANDOM, and OR TYPE YOUR OWN.

## Where it's stored (`scripts/pilots.gd`)
- `me["callsign"]`: the one callsign. `Pilots.set_callsign(cs)` changes the pilot flying, `Pilots.rename_slot(i, cs)` any slot's.
- `Pilots.session_callsign()`: online, the host's roster entry for my slot; else `callsign`.
- `Pilots.flying_callsign()`: a story's premade pilot's callsign while one is flown.

## Where it's shown
- **HUD:** the IFF tag on another human shows `ZERO-3  REAPER` (`Net.roster[slot]["cs"]`).
- **Lounge:** the ID card, the locker and the terminal text, plus the `hello` data that others see.
- **Debrief:** `SAKURA "REAPER"`. The name shrinks to fit its column.
- **Memorial:** the Hall of Heroes entry carries the session callsign.
- **LLM chat:** CharChat's player line uses the session callsign. Generated pilots' personas already say "You call the player by their callsign".

## Uniqueness (the host is the authority online)
- **Living-callsign lock:** no two living pilots share a callsign. That covers:
  - the generated roster;
  - the other humans in the lobby;
  - my own other slots' pilots (`Pilots.slot_callsigns`; a guest online may still use a resting pilot's);
  - the living cast (`Pilots.LIVING_CAST_CALLSIGNS`: Kurenai, Kagari, Tsukikage, Hayabusa, ZERO-1..3).

  The picker greys these out (`Pilots.taken_callsigns()`). Online, the host checks each pilot's wanted callsign in `Net._free_callsign`. If it's taken, the host hands out a free list callsign, and the client takes it from the roster (the lounge resends its `hello`).

  The generator (`PilotGen._taken`) also skips the players' callsigns. Dead pilots' callsigns may come back to players. The generator itself still never reissues a fallen recruit's callsign.
- **Full-identity lock:** a new pilot whose NAME + callsign matches anyone who ever served is refused with "That pilot already served. Choose another name or callsign."
  - "Anyone" covers the story cast (`data/characters.json`), every generated recruit (living or KIA), the Hall of Heroes and my own pilot.
  - The key is `Pilots.identity_key`: the whole name (ranks dropped) + "|" + the callsign. The player's NAME field holds first and last name together.
  - Online, the host also applies this lock when it settles a client's callsign.
- **Chat memory:** CharChat keys its history by character id (`gen:<pilot id>` for recruits), never by callsign. The history is kept in memory only, so there are no per-pilot memory files yet. When the VN/memory helper adds them, key them by `Pilots.me["id"]` / the recruit's `id`.

## Older saves
- A save whose callsign is empty, or equal to the pilot's name (the old creator's default), gets a random callsign on load (`Pilots._one_callsign`).
- A save from before 0.7.8 with a multiplayer callsign of its own (`mp_callsign`) keeps that one everywhere.
- The first kind also gets `callsign_prompt`, so the lounge opens the callsign step once (CONFIRM) on the next visit.

## Network
- The roster wire carries the callsign as a 4th field, and `Net.rename(name, cs)` sends it.
- `NET_PROTOCOL` is now 12.

## Tests
- `godot --path . --resolution 1280x720 res://lounge.tscn -- --lounge-test-callsign=DIR --chat-nokey` runs the enlist steps and saves screenshots: single-player, the identity refusal, the multiplayer look with a filter and a taken callsign, a custom callsign, then a voiced enlist. It also runs a migration check.
- `godot --path . res://main.tscn -- --shots=DIR --auto=full --mission=hunt_laser --radiolog --pilot-seed=42 --test-callsign=REAPER --callsign-calls=15 --quit=32`: at 15 s each generated wingmate says a by-name line to the player, on the air, and the debrief rows are printed. With a custom callsign (`--test-callsign=NIGHT-OWL`), the same lines use the slot form.
- `--lounge-test-mp=host:DIR` and `client:DIR` with `--test-callsign=REAPER` on both: the host gives the client a free callsign (`NET callsign REAPER is taken...`).
- `godot --path . res://menu.tscn -- --menu-test=DIR:callsign` shoots the menu's picker.
