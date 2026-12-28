# The two-flight wing, recruitment and flight 2's sorties (2026-10-22)

The Developer: "add a recruitment terminal somewhere (maybe a tab in the mission board). I want to have ~7 AI
pilots around, i.e. a full wing of 2 flights, of which you are one pilot. But it would be nice to recruit a few
candidates. Have the game periodically start a sortie that sends out the OTHER wing (i.e. you are wing 1, so it
sends out wing 2) but base it on whether it's their turn, i.e. if you've just done a mission, it will be their
turn eventually. But don't spam it, and have it configurable, and their mission should be viewable from the
mission console."

Code: `scripts/recruitment.gd` (the roster's strength, candidates, recruiting), `scripts/flight_two.gd` (the two
flights, flight 2's turn, its off-screen sortie), `scripts/board_wing_tabs.gd` (the board's two new tabs).
Data: `data/two_flight_wing.json`. Tests: `tools/two_flight_test.tscn` (QA job `two_flight`) and
`--lounge-test-flight2=<dir>` (the board's tabs, shots).

## 1. The wing: two flights of four
- **Kurenai's wing** (Captain Kurenai is its C.O. and wing leader: she commands from the office and never flies a
  sortie wingmate's slot, as before) = **flight 1** (the player's) + **flight 2**.
- **Flight 1**: slot 01 the flight lead (THE FLIGHT LEAD rule, docs/pilot_gen.md: the base's most senior
  credible AI pilot), 02, 03 (AI) and the player in 04. 3 AI pilots.
- **Flight 2**: 4 AI pilots under their own FLIGHT CALLSIGN (picked once per base from
  `flight2.callsigns`, never the player's flight's: e.g. SHIDEN) and their own lead: the most senior of the four.
- **Strength**: 7 AI pilots (`wing.max_ai`) besides the player. Zero wing count only once the host recruits them
  (`PilotGen.zero_flies`: section 2, THE CAPTAIN'S WINGMATES). Until then they're the base's and in neither flight
  (`FlightTwo.in_wing`; the rule since 2026-11-23); `organise()` takes an older save's `flight` off them (a 0.7.8 save had
  Tsukikage and Hayabusa holding flight 1's places), and off one sent BACK TO THE BASE.
- **Who's in which flight** is a `flight` (1 / 2) on each roster member, kept stable (nobody bounces between
  flights each sortie). `FlightTwo.organise()` (host, whenever the roster changes) only fixes what's wrong:
  - the base's most senior lead candidate is in flight 1 (they fly 01); if that's a generated pilot, Kagari
    (who only flies 01) goes to flight 2, where she can lead;
  - Zero wing's Tsukikage and Hayabusa (recruited) sit in flight 1 while it has room (their own slots 02 / 03);
  - flight 1 is kept at 3 (new members first; else the most experienced of flight 2 who isn't its lead);
  - everyone else is flight 2. Pilots airborne with flight 2 are never moved.
  - With all three of Zero wing recruited and Kagari the senior lead: flight 1 = Kagari, Tsukikage, Hayabusa; flight 2 =
    the generated pilots. (A fresh base: none recruited, flight 1 = the generated pilots.)
- **The board's WING** fills from flight 1 first (Zero wing in their own slots, then flight 1's generated
  pilots), then anyone home. A flight 2 pilot can still be picked (attached for this sortie: the pick list
  tags them `FLIGHT 2`). Out with flight 2: greyed `OUT WITH SHIDEN FLIGHT`.

## 2. Recruitment (the RECRUITMENT tab of the MISSION BOARD)
- **Vacancies** = 7 - living AI pilots. Only with a vacancy can anyone be recruited (never above 7).
- **Command's floor** (unchanged, `pilot_roster.json size` 3): when deaths drop the living generated pilots below
  3, command assigns replacements straight away (the first candidates, else new recruits): flight 1 can always
  fly. They're shown as **ASSIGNED BY COMMAND**.
- **The transfer-in veteran** (THE FLIGHT LEAD): when there are vacancies and nobody living is a credible lead,
  command assigns a transfer-in veteran at once (`PilotGen.make_lead`), shown **ASSIGNED BY COMMAND: FLIGHT LEAD**.
  It is never left to the player's choice.
- **Candidates**: `recruitment.candidates` (3) generated pilots, seeded from the roster (the same save always
  offers the same people). Each: portrait, callsign, full name, rank, PILOT CLASS, personality, age, origin, a
  short service record line (1998: training schools pushed classes through early since Kyushu; volunteers from
  abroad; a few transfers from units broken in Kyushu), and a **VOICE SAMPLE** button (one bark from their own
  voice bank, loaded on the click). Mostly rookies and PILOTs (the recruits' usual class odds); `veteran_chance`
  (0.2) that one of them is a transfer with a service record (a VETERAN 1ST LT.): a real choice, rare.
- **Refreshed** after every base sortie (either flight's): the unpicked candidates go elsewhere ("posted to other
  units") and new ones are listed. Never more than 3 at a time: losses can't be undone at will.
- **RECRUIT** puts a candidate on the roster: a newcomer (`"new"`: seated in the briefing room, welcomed at the
  next sortie briefing, docs/pilot_gen.md) placed in the flight that's short (flight 1 first).
- **Co-op**: the roster is the host's (server record). Guests see the tab read-only; the host recruits. A guest who
  leads the primed sortie asks the host (`recruit` lounge message, checked on the host: a vacancy, a listed
  candidate, the sender the leader).
- **THE CAPTAIN'S WINGMATES** (the Developer 2026-12-21: "kagari, tsuki hayabusa all quite popular and people want them
  in their general multiplayer sorties ... can you add them so they can be recruited"). Kagari, Tsukikage and Hayabusa
  have stayed out of the sorties since 2026-11-23 ("never use single player characters like Kagari etc unless I
  specifically say so"); now the host can recruit them, one by one. Never by default: every save, old and new, starts
  with none recruited.
  - The tab lists the living ones in their own group under the candidates: portrait, name, rank, class, temper, `FLIES 0n
    ONLY`, where she is (`AT THE BASE`, `IN FLIGHT 1 (YOURS)`, `IN FLIGHT 2 (SHIDEN)`, `OUT WITH ...`), a VOICE SAMPLE
    (one of her own radio takes). The dead aren't listed: `PilotGen.kia` takes them off the roster for good.
  - **RECRUIT** (`Recruitment.recruit("zero:<id>")`) takes a vacancy like a candidate (greyed `NO VACANCY` / `THE HOST
    RECRUITS` the same way; a guest leading the primed sortie asks the host with the same `recruit` message). It sets
    `"flies": true` on her roster member (saved and synced with the roster: no protocol change). She isn't a newcomer.
    From then on she's in the wing as before 2026-11-23: her own slot only (picks, the default fill; Kagari 01 as the
    lead), `organise()` puts Tsukikage / Hayabusa in flight 1 (a generated pilot steps down to flight 2 if it's full)
    and Kagari in flight 1 when she's the base's senior lead, else flight 2. She can fly flight 2's sorties and die in
    any sortie like anyone else. She's about the base's sortie side (online, or a sortie primed) with the wing.
  - **BACK TO THE BASE** (the host, on her row; `Recruitment.release`): `"flies"` and her flight off, the vacancy back.
    Not while she's out (airborne with flight 2, or on someone's sortie). Her record stays hers.
  - Romance: `Romance.waits_at_home` follows her flag: at the base, any sortie the pilot comes home from counts for her
    answer; recruited, it waits on a sortie flown together, as for the generated pilots.
  - Story missions keep their canon cast whatever the flag. `PilotGen.ZERO_RECRUIT` false puts the 2026-11-23 rule
    back whole (none listed, a recruited one stays at the base).
  - Her lines in the air are her slot's recorded takes (data/radio_lines.json "01"-"03", eleven_v3): while the v4
    assessment mute is on (data/voice_mute.json), a sortie plays them as subtitles only.

## 3. Flight 2's sorties: by turn, never spam
- **The turn.** Each sortie the player's flight brings home (any non-training mission recorded in SORTIES FLOWN,
  the host's own or a client's own) counts; after `every` of them it's flight 2's turn. The turn comes due
  `delay` minutes later (wall clock, from when the player's flight came home), and never sooner than `gap`
  minutes after flight 2's last landing. One flight 2 sortie per turn; never two in a row without the player's
  flight flying in between; one at a time.
- **SETTINGS** (main menu SETTINGS and the lounge's Esc > SETTINGS, saved in settings.cfg `[wing]`; the host's
  apply: the base is the host's):
  - `FLIGHT 2 SORTIES`: OFF / RARELY / NORMAL (default) / OFTEN
    - RARELY: every 2nd sortie of yours, due 15 min after, at least 40 min between, flies 12-18 min
    - NORMAL: every sortie of yours, due 6 min after, at least 15 min between, flies 8-12 min
    - OFTEN: every sortie of yours, due 2 min after, at least 5 min between, flies 5-8 min
  - `FLIGHT 2: ASK ME FIRST` (ON / OFF, default OFF): when the turn is due, a lounge notice and the FLIGHT 2 tab
    asks: SEND THEM / NOT THIS TIME (the turn passes). OFF: they go when due.
- **Launch** (host, in the lounge): the crew is flight 2's pilots at home (not out with anyone, not seated in a
  primed sortie). Fewer than `min_crew` (3): STOOD DOWN - UNDERSTRENGTH (the tab says so and points to
  RECRUITMENT); the turn waits. Newcomers in the crew are welcomed by their own flight's briefing.
- **The mission**: drawn from the sortie pool (`flight2.missions`: LASERJAGD, SEARCH AND DESTROY, REFUGEE
  EXTRACTION; THE CAPTAIN'S WING is Kurenai's own and isn't drawn), its DIFFICULTY grade (weighted C / B / A / S)
  and the sortie roll itself (`SortieGen.roll`: the map, the stage picks, the threat), so it's a real sortie of
  the pool, just not flown on screen.
- **The resolution** (`FlightTwo.resolve`, pure, seeded): the after-action machinery (`AfterAction._risk` /
  `_cause`, data/after_action.json) per pilot on a synthetic state for the whole sortie (hull wear, density and
  depth by the grade and threat, their class and experience, leaderless after the lead falls, the cascade),
  scaled by `resolve.scale` (a whole sortie flown by a full flight, not the last stand after the player died).
  First whether the objective falls (the grade, the crew's class and experience, the threat). Outcome: VICTORY /
  PYRRHIC VICTORY / FAILURE - WITHDRAWN / TOTAL LOSS (MissionStatus). Kills per pilot. Events: the roll's picks
  in words ("the bombers were late").
  Calibrated so losses matter (`--two-flight-sweep`): see "Odds" below.
- **While they fly**: they're not in the lounge (out_ids: off the hub, greyed on the board), the ticker shows
  `FLIGHT 2 (SHIDEN) - LASERJAGD - IN CONTACT`, lounge characters know ("Shiden Flight's still out": the hub's
  banter, the chat prompt's WING block).
- **Landing** (host, in the lounge; or the next time the lounge loads, if the game was closed): the record is
  written then. Survivors: sorties, kills, rank at 4 / 10 sorties, PILOT CLASS credit (the sortie's grade letter,
  completed only). The dead: `PilotGen.kia` (Hall of Heroes, the death record with flight 2 as the squad, the
  romance claim ends, the moods of their partners and friends: the existing systems; there is no generated
  pilots' funeral scene, the wall is theirs). SORTIES FLOWN gets the entry (`"f2": true`), so moods / traits /
  memories follow. Command's floor recruits if needed. PERSONNEL notice + a FLIGHT 2 notice.

## 4. The MISSION BOARD's FLIGHT 2 tab
- Flight 2's roster (portraits, lead first) and status: AT BASE / TURN DUE IN n MIN / AIRBORNE / STOOD DOWN.
- Out: the mission, map, grade, who's flying, launched / elapsed / ETA, a status line (LAUNCHED, TRANSIT,
  CROSSING THE LINE, IN CONTACT, OBJECTIVE, WITHDRAWING, RTB, LANDED) and the radio log so far (text from the
  resolution: CP and the flight's calls, "Shiden-3, respond!", losses as they happen, the objective's word).
- Back: its debrief (outcome, who died and how, kills, events) and the last few flight 2 sorties.
- The settings (host) and SEND THEM / NOT THIS TIME when asking.

## Co-op
Host-authoritative: the roster (flights, candidates) and flight 2's state live in the server record
(`Pilots.server["pilot_roster"]` and `Pilots.server["flight2"]`), synced to every guest with each change
("server"); the history with "flown_add". Guests read; the host schedules, resolves and recruits. NET_PROTOCOL 71
(the `recruit` message and the new record keys; renumber to the next free at merge if 71 is taken).

## Odds (`--two-flight-sweep`: 2000 sorties per grade; a crew of a 1ST LT. VETERAN lead, 2 PILOTs, a ROOKIE)
`resolve.scale` 0.27 (0.42 gave a death a sortie at B: the roster churned every sortie).

| grade | objective done | mean lost of 4 | wiped out | VICTORY / PYRRHIC / WITHDRAWN |
|---|---|---|---|---|
| C | 80 % | 0.47 | 0.1 % | 52 / 29 / 20 % |
| B | 64 % | 0.65 | 0.2 % | 37 / 28 / 36 % |
| A | 51 % | 0.80 | 0.1 % | 23 / 27 / 49 % |
| S | 39 % | 0.88 | 0.4 % | 16 / 23 / 60 % |

So at NORMAL (a flight 2 sortie per sortie of yours) flight 2 loses a pilot roughly every second sortie: the
list (3, refreshed each sortie, mostly rookies) keeps up, but the wing gets greener, and Zero wing's sisters can
die out there too (Kagari, when a generated captain leads flight 1, flies with flight 2).

## Tests
- `godot --headless --audio-driver Dummy --path . res://tools/two_flight_test.tscn -- --two-flight-test [--two-flight-sweep]`
  (QA `two_flight`): strength and the list, RECRUIT and NO VACANCY, determinism, topping up to 7, the trim to 7,
  command's floor (the first candidate, ASSIGNED BY COMMAND) and its transfer-in lead, Kagari benched to flight 2,
  the turn (delay, gap, OFF, RARELY, ASK ME FIRST, NOT THIS TIME, understrength), a simulated 4-hour evening (19
  sorties of yours, 9 of flight 2, never closer than 24 min), the sortie (deterministic, the status / log / ticker /
  chat while out, greyed on the board, the record at landing), the odds, co-op (the wire copy, a guest can't recruit
  or schedule, the leader's request). Prints `TWO FLIGHT TEST PASS`.
- `godot --headless --audio-driver Dummy --path . res://tools/zero_recruit_test.tscn -- --zero-recruit-test` (QA `zero_recruit`):
  THE CAPTAIN'S WINGMATES: a fresh base lists the three, none in the wing; RECRUIT Tsukikage (flight 1, slot 02 on the
  board), Kagari under a generated senior lead (flight 2); BACK TO THE BASE (out of the flights, waits at home); a full
  wing greys them; the dead aren't listed; a save with none recruited flies as before. Prints `ZERO RECRUIT TEST PASS`.
  Windowed with `--zero-recruit-shot=<dir>`: the tab before and after a recruit (`recruit_zero_before / _after.png`).
  `--zero-fly=tsukikage,kagari` (any test run) recruits them as the base loads: a sortie flies them.
- `godot --path . res://lounge.tscn -- --lounge-test-flight2=<dir> --pilot-seed=42 --chat-nokey` (QA `lounge-flight2`):
  the tabs in the real lounge, RECRUIT clicked, the lounge's own tick launching and landing flight 2, the hub without
  them, the ticker, the notice. Windowed it saves `lounge_recruit_tab / recruit_done / flight2_out / flight2_back.png`
  (deliverables/two_flight_wing/).

## Where it plugs in
- `PilotGen.ensure` (command's floor takes the list's first candidate, `assigned`; the lead transfer with a vacancy;
  organise), `_trim` (to `Recruitment.max_generated()`), `assign` (flight 1 first), `lead_candidates` (equal rank and
  class: flight 1's first, so flight 2's extra sorties don't swap the leads), `out_ids` / `_protected_ids` (airborne
  with flight 2), `_taken` (the candidates' names, faces, voices), `_def_of` (the service record, the flight).
- `SortiesFlown.append` -> `FlightTwo.note_sortie` (the turn); `clean` keeps `"f2"`.
- lounge.gd: the two tabs, `_flight2_tick` (1 s, host), `_flight2_notice`, the `recruit` message, a guest's news
  on each server copy, `open_recruitment` (the lobby build's RECRUIT console and the CRT's [4] RECRUITMENT).
- SETTINGS (menu.gd, pause_menu.gd), the ticker (sortie_ticker.gd), the chat prompt (char_chat.gd: THE OTHER
  FLIGHT), the hub's banter (lounge_roster.gd: data `talk.out`).
