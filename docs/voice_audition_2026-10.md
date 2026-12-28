# Generated-pilot voice audition (2026-10-10)

The Developer: *"cull the voice actor list (for random-generated pilots) to 12 F and 12 M for the time
being, don't delete any old work. Work out the best actors (focusing on intensity, panic, emotion,
acting ability, and how well they scream)..."* and, as a hard rule: the chosen 24 *"should be Japanese
speaking, i.e. sound native Japanese"*.

## Result: the active casting

| | Female (12) | Male (12) |
|---|---|---|
| 1 | Mithiru (new) 40 | Chosuke 44 |
| 2 | Mio (new) 39 | Ted 39 |
| 3 | Hiromi 38 | Akira 39 |
| 4 | Rei (new) 38 | Ryusei 38 |
| 5 | Kurea 37 | Nayuta 37 |
| 6 | Yuki (new) 36 | Ryu 37 |
| 7 | Motoko (new) 36 | Ishibashi 36 |
| 8 | Miki (new) 36 | Sora 36 |
| 9 | Mitsuki (new) 35 | Goro 36 |
| 10 | Tsuki (new) 35 | Piropiro 35 |
| 11 | Sakuya (new) 35 | Sawaro 34 |
| 12 | Itsuki 34 | Shimura 33 |

Scores are intensity + panic + emotion + acting + scream (each 1-10, Gemini), out of 50.

- `data/pilot_pool.json` `voices[].active` marks them. The other 30 voices are **retired** (`"active": false`
  plus a `"retired"` reason). Nothing was deleted: their entries, account voices and banks
  (`audio/pilots/<key>.*`) all stay.
- **New recruits draw only active voices** (`PilotGen.voice_active`). A living pilot who already has a
  retired voice keeps it (a known pilot's voice never changes); `_revoice` (a reserved voice) also draws
  from the active casting.
- The female share (0.75) and "a recruit avoids voices already in use" still work: 12 female voices for a
  3-pilot roster. `--pilotgen-test`: 400 recruits, 76 % women, no retired voice drawn.

## Native Japanese: the gate
- Only voices whose source is a native Japanese speaker were eligible: the "Pilot (...)", "Army (...)" and
  story-cast voices from ElevenLabs' Japanese library. The 14 English / foreign voice models reading
  Japanese through v3 (Bella, Laura, Jessica, Ember, Blondie, Kriti, Anastasia, Charlie, Harry, Callum,
  George, Chris, Roger, Will) were not, however well they acted (Ember scored 42, the best of any).
- **Gemini could not hear the difference.** In the scoring pass it marked all 54 voices NATIVE YES. A
  dedicated accent pass (dry takes, told some were foreign models) rated all of N01-N18 10/10, foreign ones
  included. Told it had missed some, it then flagged six of N19-N36 as foreign, five of them actually
  native Japanese voices (Ryusei, Akio, Asahi, Sakuya, Chosuke), and passed Blondie and Laura. So the gate
  is the voice's provenance, and Gemini's scores rank the eligible voices. GPT (the main room) can't hear
  audio.
- **Shortfall and the fix:** the pool had only 8 native female voices. 12 more were found in the shared
  library (`node tools/voice/shared_search.mjs --gender female --language ja`, Japanese character /
  narration voices) and added to the account as "Pilot (Name)" (`tools/voice/add_shared_voice.mjs`): Mitsuki,
  Yuki, Sakuya, Mio, Mithiru, Motoko, Rei, Miki, Leira, Romaco, Tsuki, Aki. All 12 were auditioned the
  same way; 9 made the casting. Males: 20 native voices, enough.

## The audition
- Script (the same text for every voice; gender-neutral Japanese):
  1. STATUS (calm, stability 0.5): 「こちら二番。推進剤、残り四割。異常なし、編隊を維持する。」
  2. PANIC (stability 0.5): 「取りつかれた！背中に何かいる！誰か撃ってくれ、早く、早くッ！」
  3. GRIEF (stability 0.5): 「返事して…お願い、返事してよ…！一緒に帰るって、約束したのに…」
  4. SCREAM (stability 0, style 1.0): 「いやだ——ぎゃあああああああッ——」
- Recorded with `node tools/voice/audition.mjs [--extra "Pilot (Name)=key:female,..."]`: eleven_v3, the
  delivery tags in the text, the pilots' radio chain (`voxPart`, wear 0.7). 54 voices x 4 takes.
- **The samples** are in `deliverables/voice_audition_2026-10/` (gitignored, 177 MB, not in the repo):
  `<key>_<n>.wav` (radio, as the game plays it), `<key>_<n>_dry.wav`, `<key>_sheet.wav` (the four with a beep
  between). Kept out of git: 486 WAVs are reference material, not game data.
- **Gemini** (gpt-room, room "sound", 9 anonymous sheets per message, 30 MB limit): per voice native,
  intensity, panic, emotion, acting, scream, artefacts. Then a male-scream-only pass in a fresh room: in the
  first pass Gemini called nine male screams in a row "a female voice". Pitch analysis showed them at
  333-480 Hz, ordinary for a man screaming (Ishibashi, not flagged, was 333 Hz), so that was drift. The
  second pass's scream score replaces the first for the native males, except where it marked down only a
  dropped opening word (one take's TTS slip, not the voice): Ryu, Piropiro, Mitsuwo, Ishibashi keep the
  first pass's.
- **My own checks** (`audition.mjs stats`, a pitch and noise-floor script): durations 1.6-10.6 s, no empty or
  silent takes. Screams clip in the dry take for most voices (expected; the radio chain saturates anyway).
  Noise floors: Hiromi -38 dB, Mithiru -43 dB, Yuki -46 dB, Akari -36 dB (the others -60 to -88 dB). Under
  the radio's own hiss (about -31 dB) it doesn't show.

## Ratings (Gemini, 2026-10-10)

### Female

| # | voice | account voice | source | Gemini native | int | panic | emo | acting | scream | total | result | artefacts (Gemini) |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | mithiru (new) | Pilot (Mithiru) | ja (native) | 9 YES | 8 | 8 | 8 | 8 | 8 | 40 | ACTIVE | none |
| 2 | mio (new) | Pilot (Mio) | ja (native) | 9 YES | 8 | 8 | 8 | 8 | 7 | 39 | ACTIVE | none |
| 3 | hiromi | Tachibana (Hiromi) | ja (native) | 9 YES | 7 | 8 | 8 | 8 | 7 | 38 | ACTIVE | none |
| 4 | rei (new) | Pilot (Rei) | ja (native) | 9 YES | 8 | 8 | 8 | 7 | 7 | 38 | ACTIVE | take3 dropped henji |
| 5 | kurea | Morishita (Kurea) | ja (native) | 8 YES | 8 | 8 | 7 | 7 | 7 | 37 | ACTIVE | take3 misread henji |
| 6 | yuki (new) | Pilot (Yuki) | ja (native) | 9 YES | 7 | 8 | 7 | 7 | 7 | 36 | ACTIVE | none |
| 7 | motoko (new) | Pilot (Motoko) | ja (native) | 9 YES | 7 | 8 | 7 | 7 | 7 | 36 | ACTIVE | none |
| 8 | miki (new) | Pilot (Miki) | ja (native) | 9 YES | 7 | 8 | 7 | 7 | 7 | 36 | ACTIVE | take1 clipped kochira |
| 9 | mitsuki (new) | Pilot (Mitsuki) | ja (native) | 9 YES | 7 | 7 | 7 | 7 | 7 | 35 | ACTIVE | none |
| 10 | tsuki (new) | Pilot (Tsuki) | ja (native) | 9 YES | 7 | 7 | 8 | 7 | 6 | 35 | ACTIVE | none |
| 11 | sakuya (new) | Pilot (Sakuya) | ja (native) | 8 YES | 7 | 8 | 7 | 6 | 7 | 35 | ACTIVE | take1 dropped kochira |
| 12 | itsuki | Kurosawa (Itsuki) | ja (native) | 9 YES | 7 | 7 | 7 | 7 | 6 | 34 | ACTIVE | none |
| 13 | ayame | Tachibana (Ayame) | ja (native) | 9 YES | 7 | 7 | 7 | 7 | 6 | 34 | retired | none |
| 14 | aki (new) | Pilot (Aki) | ja (native) | 9 YES | 7 | 7 | 7 | 6 | 7 | 34 | retired | none |
| 15 | akari | Pilot (Akari) | ja (native) | 8 YES | 6 | 7 | 6 | 6 | 5 | 30 | retired | dropped words take3/4 |
| 16 | leira (new) | Pilot (Leira) | ja (native) | 8 YES | 6 | 7 | 6 | 5 | 6 | 30 | retired | none |
| 17 | kuon | Pilot (Kuon) | ja (native) | 9 YES | 6 | 7 | 6 | 5 | 6 | 30 | retired | none |
| 18 | romaco (new) | Pilot (Romaco) | ja (native) | 9 YES | 6 | 7 | 6 | 5 | 6 | 30 | retired | none |
| 19 | mei | Morishita (Mei) | ja (native) | 9 YES | 6 | 7 | 6 | 5 | 6 | 30 | retired | none |
| 20 | seya | Pilot (Seya) | ja (native) | 9 YES | 6 | 6 | 6 | 5 | 6 | 29 | retired | none |
| - | ember | Pilot (Ember) | en-us (foreign model) | 9 YES | 8 | 8 | 9 | 9 | 8 | 42 | retired (not native) | none |
| - | blondie | Pilot (Blondie) | en-gb (foreign model) | 9 YES | 8 | 8 | 8 | 8 | 8 | 40 | retired (not native) | none |
| - | kriti | Pilot (Kriti) | en-in (foreign model) | 9 YES | 8 | 8 | 7 | 7 | 7 | 37 | retired (not native) | take4 dropped iyada |
| - | anastasia | Pilot (Anastasia) | en-ru (foreign model) | 9 YES | 7 | 7 | 8 | 7 | 6 | 35 | retired (not native) | dropped iyada |
| - | jessica | Jessica | en (foreign model) | 9 YES | 6 | 7 | 7 | 7 | 4 | 31 | retired (not native) | scream cut off early |
| - | laura | Laura | en (foreign model) | 8 YES | 6 | 7 | 6 | 5 | 6 | 30 | retired (not native) | take3 misread henji |
| - | bella | Bella | en (foreign model) | 9 YES | 6 | 5 | 6 | 6 | 5 | 28 | retired (not native) | none |

### Male

| # | voice | account voice | source | Gemini native | int | panic | emo | acting | scream | total | result | artefacts (Gemini) |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | chosuke | Army (Chosuke) | ja (native) | 9 YES | 9 | 9 | 8 | 9 | 9 (1st pass 8) | 44 | ACTIVE | none |
| 2 | ted | Army (Ted) | ja (native) | 9 YES | 8 | 8 | 8 | 8 | 7 (1st pass 6) | 39 | ACTIVE | none |
| 3 | akira | Ogata (Akira) | ja (native) | 9 YES | 8 | 8 | 8 | 8 | 7 (1st pass 8) | 39 | ACTIVE | none |
| 4 | ryusei | Army (Ryusei) | ja (native) | 9 YES | 7 | 8 | 7 | 7 | 9 (1st pass 2) | 38 | ACTIVE | 'female scream' (pitch 378 Hz: male) |
| 5 | nayuta | Pilot (Nayuta) | ja (native) | 9 YES | 8 | 8 | 8 | 8 | 5 (1st pass 2) | 37 | ACTIVE | 'female scream' (pitch 400 Hz: male) |
| 6 | ryu | Army (Ryu) | ja (native) | 9 YES | 8 | 8 | 7 | 7 | 7 | 37 | ACTIVE | take3/4 dropped words |
| 7 | ishibashi | Pilot (Ishibashi) | ja (native) | 9 YES | 7 | 8 | 7 | 8 | 6 | 36 | ACTIVE | none |
| 8 | sora | Iwasaki (Sora) | ja (native) | 9 YES | 7 | 7 | 7 | 7 | 8 (1st pass 2) | 36 | ACTIVE | 'female scream' (pitch 480 Hz: male) |
| 9 | goro | Army (Goro) | ja (native) | 9 YES | 7 | 7 | 7 | 7 | 8 (1st pass 2) | 36 | ACTIVE | 'female scream' (pitch 369 Hz: male) |
| 10 | piropiro | Kuze (Piropiro) | ja (native) | 9 YES | 7 | 8 | 7 | 7 | 6 | 35 | ACTIVE | scream fades early |
| 11 | sawaro | Pilot (Sawaro) | ja (native) | 8 YES | 7 | 8 | 7 | 7 | 5 (1st pass 7) | 34 | ACTIVE | take3 misread henji |
| 12 | shimura | Army (Shimura) | ja (native) | 8 YES | 6 | 6 | 6 | 6 | 9 (1st pass 5) | 33 | ACTIVE | none |
| 13 | osaka | Pilot (Osaka) | ja (native) | 8 YES | 6 | 6 | 6 | 6 | 8 (1st pass 6) | 32 | retired | none |
| 14 | shohei | Kuze (Shohei) | ja (native) | 8 YES | 7 | 7 | 6 | 6 | 6 (1st pass 2) | 32 | retired | 'female scream' (pitch check: 533 Hz, male falsetto) |
| 15 | mitsuwo | Pilot (Mitsuwo) | ja (native) | 8 YES | 7 | 8 | 6 | 6 | 5 | 32 | retired | clipped syllables take3/4 |
| 16 | minto | Pilot (Minto) | ja (native) | 8 YES | 6 | 7 | 5 | 6 | 7 (1st pass 4) | 31 | retired | scream cut early |
| 17 | asahi | Fujimura (Asahi) | ja (native) | 8 YES | 7 | 7 | 6 | 5 | 6 (1st pass 2) | 31 | retired | dropped words; 'female scream' (pitch 333 Hz: male) |
| 18 | papaji | Army (PapaJi) | ja (native) | 8 YES | 7 | 7 | 6 | 6 | 4 | 30 | retired | take3 misread henji |
| 19 | akio | Kuze (Akio) | ja (native) | 9 YES | 5 | 5 | 4 | 5 | 7 (1st pass 4) | 26 | retired | none |
| 20 | takamasa | Army (Takamasa) | ja (native) | 9 YES | 4 | 4 | 4 | 4 | 6 (1st pass 3) | 22 | retired | dropped kochira, scream cut early |
| - | chris | Chris | en-us (foreign model) | 9 YES | 8 | 8 | 8 | 8 | 7 | 39 | retired (not native) | none |
| - | harry | Harry | en-us (foreign model) | 9 YES | 8 | 8 | 8 | 8 | 7 | 39 | retired (not native) | none |
| - | roger | Roger | en-us (foreign model) | 8 YES | 7 | 8 | 7 | 7 | 6 | 35 | retired (not native) | swallowed syllable take3 |
| - | callum | Callum | en-us (foreign model) | 8 YES | 7 | 8 | 7 | 7 | 2 | 31 | retired (not native) | 'female scream' (not re-rated: not eligible) |
| - | charlie | Charlie | en-au (foreign model) | 9 YES | 7 | 8 | 7 | 7 | 2 | 31 | retired (not native) | 'female scream' (not re-rated: not eligible) |
| - | will | Will | en-us (foreign model) | 8 YES | 5 | 5 | 5 | 5 | 4 | 24 | retired (not native) | dropped iyada |
| - | george | George | en-gb (foreign model) | 9 YES | 4 | 3 | 4 | 4 | 3 | 18 | retired (not native) | none |

## What was recorded (2026-10-10)
All for the 24 active voices, cached in `sound-inbox/pilotgen/<voice>/` (not in git) and banked into
`audio/pilots/<voice>.wav/.json`. 21,967 final clips (plus a few thousand re-rolls):

| kind | clips | what |
|---|---|---|
| `namec_<CALLSIGN>` | 6,600 | every callsign (275) calm, at a comma, in every voice: banter's address |
| `names_<CALLSIGN>` | 6,600 | every callsign screamed in anguish: a dead mate ("HOTDOG!—") |
| `name_<CALLSIGN>` | 2,475 | the urgent calls, for the 9 new voices (the old 15 had them) |
| banter bodies | 2,688 | 112 lines x 24 voices |
| other lines | 1,498 | the 9 new voices' full bark set; the new categories (`n_react_hit`, `n_grief`, `weapons_hold`, `ack_free`, `ack_hold`, `chaff_ack`, common variants of the by-name lines) in all 24; the death and terror lines re-voiced |
| slot callsigns | 2,106 | the 9 new voices' ZERO / TAKA / flight-name slot calls |

- Why every callsign in every voice: a recruit can get any of the 275 callsigns, and any two of them can fly
  together, so the speaker's voice must be able to say the listener's callsign. 275 x 24 x 2 forms =
  13,200 clips, six calm (three screamed) to a carrier request: about 3,300 requests. Cheap next to the
  benefit, and nothing has to be recorded when a recruit arrives.
- The banks grew from about 6 MB to 14-20 MB per active voice (377 MB for the 24, was 93 MB). Only the
  flying pilots' banks are loaded (3 at most). The retired voices' banks are untouched.
- Before / after (clips per bank): the 15 kept voices 614-630 -> 1,289-1,307 (nothing lost: every
  clip of master's restored banks is still there); the 9 new voices 0 -> 1,294-1,307.

## QC (Gemini, rooms "sound" and "gemini")
- Banter and the new lines, a random sample per voice: first pass 102 / 120. The rejects were misread words
  (AL弾, 縁起, 昨夜, 下の, 畑: fixed with kana readings in `say` and re-recorded in all 24 voices), a few
  wrong-word takes, and a clipped first mora. Second sample 86 / 96.
- **Clipped first mora** (うん, し, あ): the carrier's lead cut. Fixed in the tools: a free line is now the
  whole take, and the cut before a segment that opens on a soft sound (フ し す ひ う ん) goes early. Every line
  starting with one was re-recorded in all 24 voices (480 takes) and all were QC'd: 459 / 480 PASS, then two
  re-roll rounds left 10.
- **Callsign forms:** the calm names first lost a mora at the cut too (about 1 in 10); every carrier now
  pauses after each name ("……"), and `tools/voice/onset_check.py` flagged 300 suspects (a clip that starts
  loud), all re-rolled. Sample QC: 62 / 96, the rejects mostly the men's screamed names, which Gemini heard as
  a woman's scream (330-380 Hz falsetto). The men's 3,300 screamed names were re-recorded twice: as
  "roaring, deep chest voice" they read flat (19 / 48), as "screaming in anguish, voice breaking, raw, man
  screaming" with a pause after each: 57 / 60 in a sample, the 3 rejects re-rolled and passed.
- **Death and terror lines** (lasered, eaten, breached, panic, downed) were weak in the old banks too (a
  blind comparison scored the old voices' takes 2-4 / 10 next to Kurea's 8). All re-voiced in the 24 voices
  at style 1.0 with speaker boost and inline scream tags, all QC'd, rejects re-rolled for three rounds:
  `lasered.a` (the short "あ——" before the scream) stays the hardest; 8 voices keep a take Gemini still
  marks down.
- The new voices' breach pleas and bite screams: re-rolled; Kurea's and Goro's missing breach pleas
  (never passed in 2026-10-08) now recorded (c, a) and PASS.
- About 20 takes still carry a Gemini reject after the rounds (kept: the category stays voiced). Gemini
  repeats itself within a room (a run of the same verdict, "female scream", "thin anime screech"), so a
  fresh room and pitch checks were used to tell its drift from real faults.
- Tools: `tools/voice/pilotgen_qc.mjs --cats bt,namec,names,<cat> --sample N`, `tools/voice/qc_loop.sh`,
  `tools/voice/onset_check.py`, `tools/voice/pilotgen_coverage.mjs`.

## Coverage
`node tools/voice/pilotgen_coverage.mjs`: every bark category a generated pilot can need (105), for every
personality each voice plays, in all 24 active voices: **2520 / 2520 (100 %)**, and all 275 callsigns in all
three forms, the slot callsigns and the 112 banter bodies in every voice. The table is in the appendix.

## Appendix: coverage (category x active voice)

| category | kurea | hiromi | itsuki | ryusei | ryu | goro | akira | sora | ishibashi | nayuta | shimura | chosuke | ted | piropiro | sawaro | mitsuki | yuki | sakuya | mio | mithiru | motoko | rei | miki | tsuki |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| contact | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| engage | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| kill | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| destroyer | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| through | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| inside | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| destroyers | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| grappler | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| bridge | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| in_sight | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| warning | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| latched_clear | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| onme | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| thanks | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| bump | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| panic | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| lasered | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| eaten | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| breached | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| downed | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| eject | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| sd | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| grief | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| wingdown | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| quiet | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| fuel | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| ammo | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| tired | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| more | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| relief | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| loss | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| bombers | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| home | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| lull | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| plateau | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| wake | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| gripe | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| humour | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| humour_reply | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| wrecks | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| shock | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| protest | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| proceed | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| divert | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| intro_lead | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| intro_nerves | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| intro_sky | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| intro_dirt | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| ack | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| reply_on | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| reply_shut | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| reply_alive | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| reply_jinx | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| n_drinks | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| n_wing | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| n_nice | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| n_alive | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| n_locker | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| n_fuel | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| n_behind | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| n_cover | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| n_slow | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| n_quiet | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| n_stop | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| n_food | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| n_promise | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| n_scared | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| n_react_sd | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| n_react_eject | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| n_react_down | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| n_react_dead | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| n_react_panic | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| c_hit | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| c_ammo | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| c_downed | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| c_soundoff | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| c_exposure | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| c_descend | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| c_scrape | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| c_latched | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| c_phit | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| c_pammo | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| c_fuel | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| c_short | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| c_back | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| c_fire | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| c_cover | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| c_grief | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| c_holdon | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| c_respond | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| breach_plea | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| bite_scream | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| sl_gonow | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| sl_search | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| sl_hold | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| sl_joker | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| sl_bingo | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| sl_winchester | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| sl_recall | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| n_react_hit | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| n_grief | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| weapons_hold | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| ack_free | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| ack_hold | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| chaff_ack | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y | Y |
| names (urgent) /275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 |
| namec (calm) /275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 |
| names_ (screamed) /275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 | 275 |
| slot callsigns | 234 | 234 | 234 | 234 | 234 | 234 | 234 | 234 | 234 | 234 | 234 | 234 | 234 | 234 | 234 | 234 | 234 | 234 | 234 | 234 | 234 | 234 | 234 | 234 |
| banter bodies /112 | 112 | 112 | 112 | 112 | 112 | 112 | 112 | 112 | 112 | 112 | 112 | 112 | 112 | 112 | 112 | 112 | 112 | 112 | 112 | 112 | 112 | 112 | 112 | 112 |

COVERAGE categories 2520/2520 (100.0%), 24 voices, 105 categories

## 2026-11-02: Mithiru out, Yuna in
The Developer (bug note #3): *"remove meatballs voice from the pool and save it for a special purpose, its a bit
deep and silly, replace with a higher pitched female japanese voice"*. "Meatball" (Ingrid Murphy) was voiced by
**Mithiru**.
- Mithiru is now a **reserved** voice (`reserved_voices` + its entry parked in `reserved_voice_entries`; its sheet
  is `reserved:mithiru`, exclusive). Its bank and bed lines stay. A living pilot who had it is re-voiced
  (`PilotGen._revoice`) from the active casting.
- Seven higher-pitched native Japanese library voices auditioned with the same script (`audition.mjs`): Yuko,
  Nao, Yuna, Pipi, Yui, Ayaka, Suzu (Irohauta is already on the account as a story voice, "Hana"). Calm pitch
  253-357 Hz against Mithiru's 199. Gemini (room "sound", anonymous sheets) ranked **Yuna** first (it scores
  generously: the other six also lost marks for dropped words, Yuna dropped none); her four takes passed STT word
  for word. Pipi and Yuko sounded too cute/childish for the war.
- Yuna recorded the full kit (`pilotgen.mjs record --voices yuna`, 1561 clips) and the six bed lines
  (`bed_lines.mjs`). QC: strict per-clip Gemini on every bark line (`pilotgen_qcp.mjs`), Gemini sheets on every
  callsign clip (`pilotgen_qc.mjs --cats name,namec,names`), and speech-to-text on every clip
  (`tools/voice/pilotgen_stt.mjs`, new: bark lines against their script; through the radio chain single
  callsigns are too short for STT, so those rely on Gemini; slot calls listed and read by hand).- Yuna got Hiromi's intensity tags (`boost_tier`): the first QC rejected 24 % of her bark lines, mostly "too calm /
  too cute for a shouted line". Results after the re-rolls (fresh seeds each round): bark lines 511, 133 re-rolled
  over up to 9 rounds; 6 still failing dropped from the bank (each category has sibling variants: ammo.b, c_grief.a,
  n_grief.a, relief.g, shock.a, x_jump.d). Callsigns 816, 71 re-rolled, 9 left (screamed names ending in ン lose the
  ン: COFFIN, DAIKON, PISTON, PUDDING, RONIN, SCORPION, SHURIKEN, TOMBSTONE, UDON). Slot calls 234 (Gemini,
  `pilotgen_qcp.mjs --slots`, new), 44 re-rolled, 3 left (from_taka1_scream, to_wraith4_calm, from_mozu2_urgent).
  Bank: audio/pilots/yuna.* (1557 clips); coverage 100 %, banter 170/170. Bed lines: all six passed STT (worst 0.87)
  and the sound room.
- Kana readings (`say`) added to bt_funeral_b.a (棺 read ひつじ), plateau.a (縁 read えん), ack_free.a: v3 kept
  misreading them (they change future recordings only).
