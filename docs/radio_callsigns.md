# Radio callsign architecture (built 2026-10-07)

The Developer's idea: build radio calls from parts instead of recording every combination.

    [addressee] + [self-ID] + [body]
    "Zero-1," + "this is Zero-4." + "Laser-class spotted!"
    「ゼロワン、」 + 「こちらゼロフォー。」 + 「レーザー級発見！」

## Why
- Body lines are recorded once per voice, with no names baked in. "Four, you're hit!" only worked if the player was slot 04.
- Wings and slots are data: the player can be Frog-2, and other wings (Valkyrie) can appear in rescue missions.
- This matches real military and Japanese radio procedure (「〇〇、こちら〇〇」).

## Rules
- Formal calls (orders, mid-fight reports) use "<Wing>-<n>, this is <Wing>-<n>, <body>": "Zero-1, copy".
- Informal chatter has no callsign: screams, grief, panic, breach and laser deaths stay unaddressed.
- Routine or urgent calls can drop the self-ID ("Zero-4, you're hit!").

## Data (data/radio_lines.json)
- `callsigns.player_wing`: the player's wing, ONE value (today `ZERO`, spoken ゼロ; `FROG` is listed for later). A mission JSON can override it with `"player_wing"`.
- `callsigns.wings`: name per wing (`en`, `ja`, `say` = how the voice tools spell it). `numbers`: 1-4 / ワン・ツー・スリー・フォー. `names`: CP, Kurenai, all units (各機).
- `callsigns.self`: who each speaker is (01-03 are slots 1-3, ME is the player's slot, resolved at runtime).
- `callsigns.kana_voices`: voices that read katakana callsigns in English ("Zero three"); the tools spell names in hiragana for them (Laura, 03).
- A line with a `to` field is a call: `{speaker, tags, ja, en (body only), to, self_id, body: gen|recut, intensity?}`.
  - `to`: `player` (whoever's slot you fly) | `leader` (Zero-1; CP if the speaker is the leader or the leader is gone) | `cp` | `all` | `self` (own callsign, the sound-off form "Zero-3, still flying!") | `slot:N`.
  - Intensity (calm / urgent / scream) comes from the tags (`callsigns.intensity_tags`) unless `intensity` is set. It picks the callsign takes.
- Subtitles come from `callsigns.templates` (EN "{to}, this is {from}. {body}" / JA 「{to}、こちら{from}。{body}」) and the final "ja\nen" text goes through Game.subtitle() like every other line.

## Clips (audio/radio/)
- `cs/<voice>_<name>_<to|from>_<intensity>.wav`: callsign clips. Voices: cp, 01, 02, 03, ku, me_bright (Alice), me_cool (Sarah), me_hero (Liam), me_deep (Adam). Names: zero1-4, cp, all.
  - to-form: every voice × 6 names (CP doesn't address CP) × 3 intensities. from-form: own callsign × 3 (the player's voices: all 4 slots × 3).
- `body/<id>[_<player voice>].wav`: name-free bodies.
- `glue/sq_short_N.wav` (soft squelch at a calm call's comma), `glue/bed_long_N.wav` (open channel at a calm call's full stop).
- All are imported as plain 16-bit PCM (`compress/mode=0`): the game joins them sample by sample.

## Seams (what makes them natural)
- Every clip is cut from a CARRIER phrase spoken as a whole call ("ゼロワン、こちらゼロフォー。"), at the quietest point of the pause, found from ElevenLabs' character timestamps. Names keep their in-call prosody.
- Bodies are cut from a carrier with the line's own tags, so they start like the continuation they are.
- Every part goes through the same vox chain (voxPart: no click or burst, fixed hiss/hum level), so the bed doesn't jump at a join. Same ElevenLabs settings per speaker (eleven_v3, stability 0, similarity 0.7).
- Calm: soft squelch at the comma, open-channel bed at the full stop, 12 ms crossfades.
- Urgent and screamed: NO glue. The parts' bed pads overlap (40 ms urgent, 75 ms scream): one held key, one lungful of air. Gemini QC: a squelch inside an urgent transmission reads as the key being dropped.
- Re-cut bodies (older approved takes with no names in them) sit 1.5 dB under the callsign parts.

## Playback (scripts/radio.gd)
- At mission start every clip the mission's calls can use is loaded once (no disk access mid-fight).
- A call is assembled when it's queued, not when it starts: native byte copies plus ~300 samples of crossfade per join (0.2-0.9 ms), cached per (line, addressee). One stream, one queue item; urgent cut-ins still cut the whole call.
- If a clip is missing, the call falls back gracefully: a missing callsign is left out (and out of the subtitle); a missing body falls back to the old full take.

## Tools
- `node tools/voice/callsigns.mjs plan | glue | clips [--voice V] [--intensity I] [--force] | bodies [id...] [--takes N] | recut [id...]` (`--wing NAME` for another wing).
- Whole carrier takes land in `sound-inbox/callsigns/` for A/B against the assembled call.
- Test: `godot --path . res://main.tscn -- --calltest=DIR --quit=3` assembles every call for four player setups (slot × voice), prints subtitles and assembly times, writes sample WAVs to DIR and puts a few calls on the air.

## Changing the wing (e.g. to FROG)
1. Set `callsigns.player_wing` (or a mission's `player_wing`).
2. `node tools/voice/callsigns.mjs clips` records the missing callsign clips (bodies don't change).
3. `godot --headless --import --path .`

## Migration
- Converted (names stripped, `to` added): exposure, scrape, latched, hit, ammo_low, op_fuel_01, op_ammo_02, soundoff3/4, me_copy, me_through, me_climb, me_rtb, ku_intro, descend_now, one_down2, down_four_b, react_panic_01-03 (new bodies); hit_0N, ammo_0N, downed_01/02, me_hit, me_ammo (bodies re-cut from the approved takes, no re-record).
- Left as they are: free-form screams/grief/panic, third-person lines ("Four's down!", "Shiranui Zero-Four... signal lost"), the CP's "All Shiranui units" (the squadron), lines that end on a name ("Not bad, Zero-Four").

## Story missions and bigger wings (2026-10-07, Story Mission 1)
- A wing can be bigger than four: `callsigns.wings.<WING>.size` (HOTARU: 7) and `numbers` run 1-7 (ワン ... セブン). `leaders`: the slots that can lead it (HOTARU: 1, then 5 when Tachibana dies); `Radio.leader_slot` is who a `leader` call goes to now (the story changes it), and `Radio.preload_leader()` assembles those calls in advance.
- The story cast speak as S1, S2, S3, S5, S6, S7 (speakers table: name, portrait, voice). `callsigns.self` maps them to their slots.
- A story mission narrows the radio: `Radio.allowed` (only the cast, CP, you, and later the rescuers talk), `Radio.alias` (the game's generic calls, e.g. `latched`, `descend_now`, `signal_lost_04`, become the cast's own `st_g_*` lines, or are silenced), `Radio.tail_scale` (a shorter pause between lines).
- Tools: `node tools/voice/callsigns.mjs clips --wing HOTARU --needed st_,me_,soundoff4 [--dry]` records only the callsign clips those calls can use (48 carriers, instead of every voice x every name). `bodies --prefix st_` for the bodies. `node tools/voice/lines.mjs --prefix st_` records the free-form lines (screams, chatter) with bark.mjs's settings; `node tools/voice/briefing.mjs` the briefing lines (a line's speaker picks the voice).
- HQ (Col. Kuze) is a story voice too: `callsigns.names.hq` ("HQ", エイチキュー), `self.HQ = hq`; a story lets extra speakers talk with `radio_extra`. Per-voice ElevenLabs settings live in `callsigns.voice_settings` (Kuze: stability 0.5). `--force` / `--dry` are switches now (they no longer eat the id after them); `lines.mjs --salt N` gives a fresh take. Voices in use and spares: docs/voices.md.

## Overlapping voices (2026-10-07)
- `scripts/radio.gd` has a pool of 3 extra players (buses RadioOver0-2: each panned and EQ'd a little differently, a separate transmission). The pane (`current`) is still one line at a time.
- When the air is busy (3+ lines started in 6 s, 2+ queued, or a story's `chaos` window), a routine bark goes out at once over the top instead of waiting; it takes the pane from a routine line (which plays on underneath), never from a priority one.
- Priority (story `st_` lines, calls, urgent lines) never go over the top, always get the pane, and duck the voices under them 9 dB. A line with `"clear": true` (Kurosawa's dive order) silences every other voice while it plays, gets a bigger amber subtitle box, and `"loud"` dB up; even urgent lines wait for it.
- Voices heard over the top are logged to the datalink too (`Radio.over_started`). Calm, it's one line at a time as before. Story cues: `over` (step on whoever's talking), `cut` (a transmission dies mid-word, static burst), `chaos` (overlap everything for s seconds), `interrupt` (a reply that goes only once its prompt has actually started, s seconds in; PAIR lines in the log).

## Extra line files (2026-10-07, Tutorial 2)
- A script can live in its own file in the same `lines` format: `data/radio_lines_tutorial.json` (Tutorial 2, `tu2_*`). `Radio.EXTRA_LINES` lists them; `tools/voice/lines.mjs` and `callsigns.mjs` merge them in, so `--prefix tu2_` / `--needed tu2_` work as for `st_`. Speakers, voices and callsigns stay in radio_lines.json.

## Story Mission 2 (2026-10-08, THE MINAMIDA LINE)
- Lines in their own file, `data/radio_lines_story02.json` (`st_ml_*`: the `st_` prefix keeps them the story's own: priority, story_only), listed in `Radio.EXTRA_LINES` and both voice tools.
- The player's wing is ZERO (Zero-4); Kurenai flies with the wing as "Kurenai" (self `ku`). New name `ishigaki` (Maj. Oba's 2nd Battalion, イシガキ; self `OB`). Kurenai's calls to him and to HQ (`to: "ishigaki"`, `to: "hq"`) and Kuze's to her (`to: "ku"`) needed 5 new carriers: `node tools/voice/callsigns.mjs clips --needed st_ml_`. The army's own lines are free-form open-channel takes with a gunfire bed (`node tools/voice/lines.mjs --prefix st_ml_`).

## Modular sorties (2026-10-09)
- `data/radio_lines_sortie.json` (`st_sj_*`, in `Radio.EXTRA_LINES` and the voice tools): CP's orders are calls to all
  units with self-ID ("Taka, this is CP."), the SL's follow calls are calls to the player; everything else is free-form.
  `node tools/voice/callsigns.mjs bodies --prefix st_sj_` (bodies), `clips --wing TAKA --needed st_sj_` (no new
  carriers were needed for TAKA), `STABILITY=0.5 node tools/voice/lines.mjs --prefix st_sj_` (free-form).
- 2026-10-10: CP's orders are calls to the FLIGHT (`to: "flight"`: "Hayate, this is CP."), see below.

## Flight callsigns (2026-10-10; the Developer: "let us choose our WING callsign")
- **The board.** A sortie's CONFIGURATION has a FLIGHT CALLSIGN row by the WING: the name the radio calls the flight ("Hayate-2, break left!", "Hayate, weapons free!"). Click it (or Tab + Enter) for the 13 choices; hover one for its meaning. Whoever may change the WING may change it (before priming, or the leader until the launch countdown). A story shows its canon flight, LOCKED (HOTARU, ZERO); so does the simulator.
- **The list** is data: `callsigns.flights` (`choices` in board order, `default` TAKA): TAKA, ZERO, HAYATE (疾風 gale), SHIGURE (時雨 cold rain), OBORO (朧 moon haze), HOMURA (焔 blaze), TSURUGI (剣 sword), MOZU (百舌 shrike), FUKURO (梟 owl), VIPER, WRAITH, BANSHEE, HALBERD. Each is a `callsigns.wings` entry (`en`, `ja`, `say` = the katakana the voices read, `means`).
  - None clashes with a pilot callsign (data/pilot_pool.json, which players can take too: so no KARASU, GHOST, RAIJIN), a cast callsign (no HAYABUSA), or a franchise name (no KAGERO, the franchise's F-15J).
- **State.** `Game.flight_callsign` ("" = the default), kept for the session. `Radio.flight_for(mission)` is the one rule: a mission that flies the base's roster (`PilotGen.for_mission`: a sortie) flies the pick; anything else its own `player_wing`. Tests: `--flight=HAYATE`.
- **Where it shows.**
  - Every call and weapons free/hold (`Radio._wing_id`), CP's LASERJAGD orders, the generated pilots' slot calls.
  - The HUD's IFF tags (HAYATE-2  PEPE) and flight tally (HAYATE 4/4); the death cam.
  - The sortie's own text (`SortieGen.flightify`: every TAKA / Taka word in the compiled sortie: FOLLOW HAYATE-1, the briefing's labels and params, its title). Col. Kuze's opener plays the flight's own take (`sj_b_open_<flight>`, data/briefing_lines.json, swapped in by flightify).
  - The debrief (HAYATE FLIGHT over the pilot column), the base's sortie log (`callsign`), MISSION WATCH (the mission line) and its recent results, the lounge ticker (MISSION IN PROGRESS - LASERJAGD - HAYATE FLIGHT (...)).
- **CP's two name-baked takes** (cp_down_four, signal_lost_04) have a take per flight: `data/radio_lines_flights.json`, picked by hunt_laser's `radio_alias` (`"cp_down_four_{flight}"`, then the ZERO original).
- **Multiplayer.** The lounge's `prime` and `wing` messages and the sortie announcement carry `"flight"` (NET_PROTOCOL 16); a client in the flight takes the leader's. A name not on the list is ignored.
- **Clips.** Every voice that makes calls in a sortie has every choice's clips:
  - CP, 01-03 and the player's four voices: `node tools/voice/callsigns.mjs clips --sortie --all-flights` (or `--wing X --sortie`): every callsign the sortie's calls can use, with the player in ANY slot 1-4 (co-op). 79 clips per new flight (ZERO and TAKA's gaps filled too). Story voices (Kurenai, the Hotaru cast) don't fly sorties: no clips.
  - The 42 pool voices (generated pilots): `node tools/voice/pilotgen.mjs record --only slots`, then `bank`. For the new flights only what their calls use: to-forms for slots 1-4 at calm / urgent / scream, from-forms for slots 1-3 urgent (15 per flight per voice). They never say the bare flight name (a generated lead's weapons free is the name-free `engage` bark).
  - The fallback is unchanged: a missing callsign clip is left out of the audio and the subtitle. `--radiolog` prints each call's clips (`RADIOLOG call ... MISSING cs/...`, `RADIOLOG generated <voice> MISSING to_...`).

## "Zero wing" retired from the recordings (2026-10-23)
- Kurenai's wing is officially unnamed; "Zero" was an alpha placeholder. The default `callsigns.player_wing` is now TAKA, and Story Mission 2 sets `"flight_pick": true` (`Radio.flight_pickable`): its flight is whatever the player picks on the board (FLIGHT CALLSIGN row; default TAKA), like a sortie. ZERO stays on the board's list as an ordinary choice.
- Re-recorded without the name: briefing ml_b1-5 (one take), st_ml_01_welcome / 03_four / hq_release / cp_welcome bodies, st_ml_ku_fourdown (now a call to the flight), st_ml_ob_hear, ku_done, sd_KU. The stock grief_01a / grief_KUa are calls (`to: player`, scream) sharing the story's name-free bodies. Story 2's CP "down" lines use the flight's own takes (`alias` with `{flight}`, resolved in story.gd).
- Callsign clips for Story Mission 2's calls exist for every flight: `node tools/voice/callsigns.mjs clips --wing X --needed st_ml_,grief_01a,grief_KUa` (looped over the choices).
- Internal ids (`ZERO-1`.. in pilot_gen / pilots) are unchanged; only player-facing text and audio lost the name.

## Lines that name Taka (2026-12-22, 0.7.11)
- SHIDEN is not a choice (the Developer 2026-12-22: "just disallow shiden"): it's the other flight's name, recorded into about 20 lines. It stays in `callsigns.wings` for that flight.
- CP's, the fleet CP's (CF) and the carrier captain's (SC) lines written "Taka Flight, ..." are calls to the picked flight: `data/radio_flight_calls.json` (`to`, `self_id`, the ja / en without the name), laid over the line of the same id by `Radio._load_lines` when the flight isn't TAKA. Taka plays the full take as recorded.
- Bodies: `node tools/voice/callsigns.mjs namecut [id ...] [--force]` cuts the approved take after the name (speech-to-text finds the pause); the 17 with the name mid-sentence are `body: gen`, reworded and recorded name-free (`bodies`). Two said to all units have `to: ""` (never null: Radio reads it with String()).
- Names: `node tools/voice/callsigns.mjs clips --needed st_hh_,st_hl_ --voice CF --wing X` (SC too). CF / SC clips and the bodies were levelled afterwards (names -9 dB, bodies -9.5 dB, loudest 40 % of frames): do it again after a re-record.
- Not converted: the wing's own lines (01-03), SHIDEN's, and THE ALARM (its flight is always Taka).

## Flight names in the subtitles (2026-12-31)

- In a sortie whose FLIGHT CALLSIGN is picked (or Story Mission 2's `flight_pick`), a radio line whose text names `Taka` / `タカ` shows the picked flight's name instead: `Radio._subtitle` translates the line first (the PO key and the audio keep the recorded take), then swaps the player's flight name in. Modular calls (`to: "flight"`) already do this by building the call from the picked name.
- A line that names a separate unit called Taka sets `"flight_name": false` in its line data (the two `_taka` CP takes); it is left as written. Story missions whose wing is fixed (HOTARU, etc.) never swap.
- The briefing does the same (`BriefingScreen._shown_line`, `Radio.as_flight`): a `data/briefing_lines.json` line that says Taka shows the picked flight's name. `"flight_name": false` on the line keeps it; a step's own `en` / `ja` is never touched.
- `data/radio_flight_calls.json` is in the template (`make_template.py`), so the name-free bodies CP plays for a picked flight are translated too.

## The player's RADIO WHEEL (2026-10-22)
- Key 6: the player's own barks, addressed by the wheel (`to` set at runtime: "flight" or "slot:N"), assembled by `Radio._assemble` in the pilot's voice. Lines in `data/radio_lines_wheel.json` (both voice tools read it). See docs/radio_wheel.md.
