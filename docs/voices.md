# Voices (ElevenLabs)

The cast's voices are looked up **by name** (prefix match) from `data/radio_lines.json`
(`speakers.<id>.voice` and `callsigns.voices`); per-voice settings go in
`callsigns.voice_settings` (used by `tools/voice/callsigns.mjs` and `lines.mjs`).
All takes use `eleven_v3`, similarity 0.7, stability 0.0 unless a voice's settings say otherwise.
Since 2026-10-20 the per-character voice sheets (`data/voice_sheets.json`) are the source of truth for who
has which voice and how it is performed; every generation tool drift-checks its takes against the
character's fingerprint: docs/voice_consistency.md.

## Story Mission 1 cast (in use)

| Speaker | Character | Voice name | Voice id | Settings | Notes |
|---|---|---|---|---|---|
| S1 | 1st Lt. Tachibana | Tachibana (Designed) | m37ITaTDTRWKw5Q3wKeU | stability 0.0 | Voice Design (eleven_ttv_v3): "Japanese woman, late twenties, battle-hardened officer and flight leader: assertive, commanding, punchy and fast, hard edge, dry wit; low-to-mid alto with grit." Gemini 9.5/10 assertive/dynamic/aggressive/commander (2026-10-07) |
| S2 | 2nd Lt. Morishita | Morishita (Kurea) | IgiTcMDSHJPIJjnlwIdM | stability 0.0 | Shared library "Kurea - Warm, Expressive Woman": the one that could really scream |
| HQ | Col. Kuze | Kuze (Masafumi) | nkmkwBCNHgzLGGnbmMTD | stability 0.5 | Shared "Masafumi - Clearly & Assertively"; Gemini 9.5 stern / 9.5 authoritative / 10 dismissive |

## LASERJAGD cast (hunt_laser, in use)

| Speaker | Character | Voice name | Voice id | Notes |
|---|---|---|---|---|
| AR1 | 3rd Mechanised commander | Army (Ryusei) | rRab5jkpRHptfg9j6YQ6 | Shared "Ryusei - Deep, Energetic & Warm Host". Gemini A/B winner (9.5: older, gruff, roaring, desperate) over Army (Ryu), Army (Takamasa) and Kuze (Henry). The first cast, Kuze (Makoto), read as "a tired salaryman coming home at 2am". |
| AR2 | 3rd Mechanised NCO | Army (Ryu) | D3L9PtKnIVJXdgK444Ey | Shared "Ryu - Characters" (deep samurai). Kuze (Henry) read flat for this. |
| V1 | Valkyrie-1 | Tachibana (Hiromi) | NvhgGxXb4NEIE2LNSzzn | Cool, fierce flight lead. |
| K1 | Kiji-1 | Kuze (Akio) | eRD4wLHoHH7P30TZIexm | Cocky, then frantic and fighting. |
| K2 | Kiji-2 | Kuze (Shohei) | hBikSXerFyZoO9gph3x2 | Shouting, frantic. |

## The army re-voice (2026-10-09)

The Developer: the army "still sound like tired salarymen". Every army line (AR1, AR2, OB, AS, AT, DP: 34 lines) was re-recorded faster and more panicked, and the sergeant major, the major and the depot's warrant officer were recast with gruff, older Voice Design voices (above).
- Tags: [shouting over gunfire] [panicked] [fast] [out of breath] [hoarse] on the fight; [gruff] [curt] [fast] on the quiet lines. [roaring] makes v3 open with a long wordless roar ("uwaaaa!") before the words: use [shouting over gunfire] [barking orders] for short orders.
- v3 ignores `speed` and still drawls when tagged [fast], so the speakers carry `"pace": 1.15` and `"max_gap": 0.12` (data/radio_lines.json speakers): tools/voice/lines.mjs squeezes the take's inner pauses to 0.12 s and plays it 1.15x faster (ffmpeg atempo, pitch kept) before the gunfire bed and the radio chain (both unchanged). A line's own `pace` / `max_gap` override its speaker's.
- Each line's `"salt"` is the picked take (lines.mjs seeds from the file name + salt), so `node tools/voice/lines.mjs --force <id>` reproduces it. Picked from 2-5 takes per line, the fastest that passed Gemini QC (every shipped take PASS).
- Speaking rate (spoken characters / second, clip minus the radio chain's padding): 4.5 before (34 lines: 1050 ch / 231 s, without st_ml_ob_breaking, whose old clip was truncated to 0.15 s of speech) -> 7.1 after (1069 ch / 150 s): 1.56x.
- `STABILITY=0.4 node tools/voice/lines.mjs ...` overrides every take's stability; `--outdir` is created if missing (auditions).

Army lines use `"bed": "gunfire"` (tools/voice/lines.mjs mixes gunfire under the voice before the radio chain). Audio tags carry the intensity ([roaring] [furious] [panting] [voice cracking]).

## Story Mission 2 cast (THE MINAMIDA LINE, in use)

| Speaker | Character | Voice name | Voice id | Notes |
|---|---|---|---|---|
| OB | Maj. Tetsuo Oba, 2nd Battalion (callsign Ishigaki) | Army (Oba) | 6Cyx0XEbPwpq13lUgQgx | Voice Design (eleven_ttv_v3, 2026-10-09): "Japanese man, about 55, infantry battalion commander in combat: gravelly low baritone, gruff, curt and bitter, hoarse, barking commands fast and hard." Gemini 9 gruff / 9 energy / 1 salaryman over the old cast Army (Chosuke) (6/6/4: "breathy, tired") and Kuze (Henry) (4: "a narrator"). Curt lines at stability 0.4 (line `settings`), the fight at 0. |
| AS | Sgt. Maj. Kanda, Sector Three | Army (Kanda) | WtQcUJZg3r6msSWEHK9w | Voice Design (2026-10-09): "mid-fifties career sergeant major shouting in a trench under fire: very gruff, hoarse, gravelly smoker's rasp, barking, fast and furious." Gemini 9 / 9.5 over the old cast Kuze (Piropiro) (5: "too high, a young grunt") and Army (Ryu) (a cackle on one take). |
| AT | 2nd Lt. Sone, Outpost Two | Army (Takamasa) | xeuGp5e7xzV9lMbAK8Vd | Read too young for a commander: right for a panicking junior officer. |

The main wing (Kurenai, Kagari, Tsukikage, Hayabusa) and CP, HQ, the player keep their usual voices. Hayabusa (Laura) reads flat on despair: st_ml_03_ocean needed [crying] [voice breaking] [desperate] [sobbing] and the best of two seeds (salt 5; Gemini 7.5 vs 4.5).

## The onboard system voice (audio/sfx/sys_*.wav)

River ("River - Relaxed, Neutral, Informative", an American voice) reading Japanese: `node tools/voice/line.mjs <out> River "<text>" <seed>`, then the sys filter (HP 280 Hz x2, LP 7 kHz x2, peak -2 dBFS). Simple katakana words (リロード, ジャンプモード) and common kanji (映像停止) read fine. Loanword phrases (テレインアシスト) come out as plain American English, even with `VOICE_LANG=ja`, and rarer kanji get Chinese readings (地形 as "jishen"). Write those in spaced **hiragana** instead: ちけい　ついじゅう、きどう (sys_assist_on, Gemini 9/10).

## Spare voices (on the account, not used now)

Army (Chosuke) NJe2GiH1oR1yNsBerWAd (Oba's first voice: breathy, tired on the re-voice audition). Added for the Story Mission 2 audition, unused: Army (Shimura) 3U6tYxUqUpcplL5Qep78 (casual, mid-30s; Hirano's first voice, read as a tired salaryman), Army (Ted) mQmSkjtLuwHx9jREhSzd (theatrical yakuza), Army (Goro) OixLI492Bx532sSKQRim (Kansai, young), Army (PapaJi) rDiGqdvxRVKhplqZE31x (deep but sedated).


| Voice name | Voice id | Settings used | Description |
|---|---|---|---|
| Army (Takamasa) | xeuGp5e7xzV9lMbAK8Vd | v3, stability 0.0 | Energetic 50s business owner; read too young for the army commander. |
| Tachibana (Satomi) | wcs09USXSN5Bl7FXohVZ | v3, stability 0.0, similarity 0.7 | Calm, sweet, gentle Japanese female; was Tachibana v1. Kept for another character. |
| Morishita (Fumi) | PmgfHCGeS5b7sH90BOOJ | v3, stability 0.0, similarity 0.7 | Warm, gentle young Japanese female; was Morishita v1 (lovely big-sister warmth, but can't scream). |
| Kuze (Henry) | 2UGDsJpBJAiAlF0jQQ7x | v3, stability 0.0 / 0.5 | Deep, gravelly older Japanese male; was Kuze v1 (weary field general rather than cold staff officer). Too flat for shouting (LASERJAGD army audition). |
| Kuze (Jun) | JOcmGzB8OFjY8MhjHHEf | - | Deep, resonant, dignified older male (a touch warm). Audition only. |
| Kuze (Makoto) | C6EwdDpfpjUWhKn1xeaG | - | Raspy 60s male, Kansai. Was the first 3rd Mechanised commander: read as tired, recast. |
| Kuze (Piropiro) | YkUoVuNq2782tso28g8Q | - | Anime 40s male, light. Audition only. |
| Kuze (Akio), Kuze (Shohei) | eRD4wLHoHH7P30TZIexm, hBikSXerFyZoO9gph3x2 | - | Too young / thin for a colonel. Audition only. |
| Morishita (Mei) | Raa94hHxcH2itBN60mKp | - | Soft young female. Audition only. |
| Tachibana (Hiromi), Tachibana (Ayame) | NvhgGxXb4NEIE2LNSzzn, Y1JL3teRC0POFnlfftJe | - | Cool / classy young females. Audition only. |

## Generated-pilot pool (2026-10-08, docs/pilot_gen.md)

data/pilot_pool.json `voices` lists the pool: 44 voices, 16 women and 28 men, with Japanese standard and Kansai, American, British, Australian, Indian and Russian accents.

- **Already on the account:** the Hotaru, Army and Kuze auditions, plus the premade Bella, Jessica, Laura, Charlie, Harry, Callum, George, Chris, Roger and Will.
- **Added from the shared library as "Pilot (X)":** Kuon, Kano, Seya, Akari, Ember, Blondie, Kriti, Anastasia, Ishibashi, Sawaro, Nayuta, Mitsuwo, Osaka, Minto and Daisuke.
- **Left out on purpose:**
  - Lily (CP), Matilda (Kurenai) and Kuze (Masafumi) (HQ): narrators the player must always recognise.
  - Alice, Sarah, Liam and Adam: the player's own voices.
  - Tachibana (Designed): the story lead.
  - Satomi, Fumi, Henry, Makoto and Jun: they can't scream, or they read flat or tired.
- Every pool voice records the same kit (`node tools/voice/pilotgen.mjs`) with eleven_v3 at stability 0 and similarity 0.7.

## FIREFLIES prologue (2026-10-08)

| Speaker | Character | Voice name | Notes |
|---|---|---|---|
| ME (persona h4) | 2nd Lt. Yuma Kirishima, the premade Hotaru-4 | Pilot (Daisuke) | `<id>_h4.wav` full takes (callsigns.persona_voices.h4; `lines.mjs --persona h4`). Gemini audition over Minto (limp), Ishibashi (a little older), Sawaro (too heavy), Nayuta (raspy villain): "dead-on 18-19 shonen protagonist". **Re-recorded on eleven_v4 2026-12-19** (same voice, stability 0.5): 101 lines, one GPT-picked tag each in the ME lines' `v4_tags` / `v4_says` / `v4_louds` under `"h4"` (lines.mjs reads them for that voice only, so the other player voices' picks are untouched); re-rolls kept as `salts.h4` `"rN"`; the four wordless ones (me_lasered, me_impaled, me_breached_bite, me_rw_rage_c) have no take, as with the TSF player voices. Also in the generated-pilot pool: worth pulling from the pool so no generated wingmate sounds like him. |
| DP | WO Hirano, the Kamiyama depot | Army (Hirano) (FeGSgNt15wQKVBgyizrY) | Voice Design (2026-10-09): "about sixty, old army warrant officer running a supply depot under attack: rough gravelly hoarse old voice, gruff, short-tempered, shouting fast and panicked." Gemini 8.5 gruff / 9 energy over the old cast Army (Shimura) (3 energy, 9 "tired salaryman") and Army (Ted). Gunfire bed on the fight lines. |
| SG | the funeral's honour guard sergeant | Army (PapaJi) | Recorded dry (`"dry": true`: lines.mjs skips the radio chain), then tools/voice/outdoors.py (shouted in the open, no mic). Audition: the only one that really shouted (Gemini 7.5) over Army (Ted), Kuze (Henry), Kuze (Makoto). |
| HQ (PA) | Col. Kuze's words at the funeral | Kuze (Masafumi) | data/pa_lines.json pa_fu_kuze, the lounge PA chain (tools/voice/pa.mjs). Names all eight (re-measure the funeral's NAME_MARKS with tools/voice/segments.py after a re-record). |
| S8 | Cadet Hinata Asakura, Hotaru-8 (FIREFLIES, Tutorial 2): loud, funny, fearless, Ogata's childhood friend | Pilot (Kano) | Audition (Gemini): Kano 9/10 over Seya 7.5, Ember 4.5, Akari 3. Reserved out of the generated-pilot pool (pilot_pool.json reserved_voices). Stability 0.5 except the scream. |
| N1-N4 | the army net: the Kamiyama depot's troops dying, faint under the radio (scripts/army_net.gd) | Army (Ryu), Army (Takamasa), Army (Kanda) x2 | an_* lines, fast and panicked over gunfire, stability 0; tools/voice/armynet.py puts them far off (narrow band, static, cut-offs) into audio/army_net/. Every take Gemini-checked (slow/tired/giggly ones rejected and dropped). |

Kurosawa's KAEDE scream: salt 26 (the voice breaks at 2.5-3.8 s, Gemini 8.5), then tools/voice/tear.py. Everything the prologue added or re-recorded: `sh tools/voice/prologue_audio.sh` (FORCE=1 redoes the seed picks).

## The prologue arc (2026-10-09)

PROLOGUE I: FIRST STEPS (prologue_01, p1_*) and Prologue II's paint exercise (tutorial_02, p2_*): 135 lines in data/radio_lines_prologue.json, all with the cast's established voices (Kirishima: his persona takes, `<id>_h4.wav`, Pilot (Daisuke)). Ordinary speech at stability 0.5 (consistency), excited and shouted lines at 0 (each line's `settings`). Tachibana's briefings pb1-pb3 and tb5 (data/briefing_lines.json) with `STABILITY=0.5 node tools/voice/briefing.mjs`.
- QC: `node tools/voice/lines_qc.mjs <ids>` (contact sheets to Gemini in the gpt-room, a brief per line from its speaker, text and tags; `brief:<id>` for briefing lines). First pass 129/135 PASS; the rejects re-rolled with `lines.mjs --force --salt N <id>` and the picked `salt` stored on the line (all PASS now). Fujimura (Asahi) would not do flustered panic in four takes: p2_s7_sorry became a sheepish mumble (in character, PASS).
- Always pass ids to `lines.mjs --force`: with none it re-records the whole library. Revert docs/rooms/ after a QC run (the room log and attachments are tracked).

## Briefings as one take (2026-10-10): Tachibana, Kurenai, Kuze

The Developer's idea: the actor reads the whole briefing in one go, then it's cut into the step files, so one
performance runs through it (same pitch, mood, pace) instead of separately generated lines. Now the case for
prologue_01 (pb1-3), tutorial_02 (tb1,2,5,3,4) and story_01 (hb/fb in the mission's step order).
- Record: `node tools/voice/onetake.mjs <mission> [takes] [first_seed]`: every step's `say`/`ja` with its v3
  tags, a paragraph break between steps, one eleven_v3 request (story_01: 13 steps, ~870 characters, ~85 s:
  fits one request, no stitching needed), the voice's `voice_settings` stability (0.5), `/with-timestamps`
  for the character alignment. -> sound-inbox/onetake/<mission>/take<seed>.wav + .json.
- Transcribe first: `node tools/voice/onetake_stt.mjs <take>` (ElevenLabs scribe_v1, per-character times).
- Split: `python tools/voice/onetake_split.py sound-inbox/onetake/<set>/take<seed> --target-db <dB> [--per-piece] [--install]`.
  With the transcript, the steps' `ja` texts are matched to it and the break lies between the start of step
  i's last matched character and the end of step i+1's first; the cut goes in the middle of the longest quiet
  run (< -45 dB re peak) there, and every matched character must land in its own piece (else "STT CHARS
  OUTSIDE"). Without one, v3's own TTS timestamps bracket the break: fine for a short briefing, but they drift
  0.5-2 s on long takes (a step's opening 以上 slipped into the step before), so always transcribe first.
  Each piece keeps 0.10 s before its first sound and up to 0.30 s after its last (threshold -52 dB: soft
  openings like うん / し / あ stay whole), 10 / 40 ms fades in the silence. One gain per take (the read's own
  dynamics stay); `--per-piece` levels each piece on its own (modules recombined in any order). v3 often stops
  the audio before the take's last sound has died away: prefer a take whose last piece ends quietly (the
  splitter fades a cut-short end over 120 ms and says so).
- Check: `python tools/voice/onetake_check.py <take> [--quiet]`: each piece's words vs its step (`say` and
  `ja`), and words straddling a cut (scribe smears a character next to a pause into it, e.g. "。AL", so a
  straddle is a hint, not proof).
  `python tools/voice/briefing_consistency.py <mission | name=id,...> <dir> ...`: per-step pitch / pace / level spread.
- QC: `node tools/voice/onetake_qc.mjs <mission> old=<full.wav> takeN=<full.wav> ...` (fresh-context Gemini,
  room "sound", shuffled letters). Gemini goes lazy with 3+ long renders ("identical takes") and, primed with
  a word to watch, "hears" the error everywhere (緒方 as おおがた): judge long briefings one or two at a time,
  check a suspect word with a blind transcription. Per piece (modules): `node tools/voice/onetake_pieceqc.mjs
  <take>` (sheets of 6, PASS / REJECT per piece and a SESSION score per sheet).
- Shipped: prologue_01 take 7, tutorial_02 take 2, story_01 take 8 (raw takes + alignment stay local in
  sound-inbox/onetake/, gitignored). The per-line takes they replaced are in
  audio/briefing/_pre_onetake/ (.gdignore: not imported); to go back, move them over the new files.
- Text fixes for the reads (`say` only): fb3 がいしゅう, fb5 きとう, fb6 くいき, hb3 says おがた / ベータ.
- Sets that are not one mission's briefing: `onetake.mjs <name>=<id>,<prefix>*,...` (tools/voice/onetake_set.mjs;
  the same syntax in the QC and consistency tools). Kurenai (Matilda, 0.5): story_02 (ml_b1-5, take 1),
  training (tr1-3: the old slides briefing, take 5; tr2 now says ほこう / ちょうやく / エヌ・オー・イー: 歩行 was read
  ばこう / はこう), her welcomes as one session `kurenai_welcome=welcome_*` (take 2). Kuze (Masafumi, 0.5,
  `--per-piece`, -16 dB): his sortie modules as two sessions, `kuze_sj=sj_b_*` (all 37 incl. the 14 openers,
  ~2400 characters in one request, ~5 min of audio, take 4) and `kuze_rf=rf_b_*` (18, take 1); sj_b_kill now says
  ちょうやく (跳躍 was read ひょうやく in every take). Kurenai -16.5 / Kuze -16 dB: their old sets' level.
  Kurenai's lj_b1-5 (only a debug scene uses them) and op_three_nests (obsolete: b1, o1-o9, b4, p3, b8) re-recorded as one take 2026-10-20 when their "nest" became "Laser-class group" (群れ, 第一群...): `kurenai_lj=lj_b1,...,lj_b5` take 3, op_three_nests take 4 (-16.5 dB; the old takes in archive/voice_revert_2026-10-20). The radio lines op_* and lj_* still say "nest" (both missions retired, not re-recorded).

## LASERJAGD: HORDE's briefing, Kurenai (2026-12-01)

HORDE has its own briefing, read by Kurenai (Chihiro, v4) instead of Kuze: `lh_b_*` in data/briefing_lines.json
(script by GPT's rewrite and Japanese pass, one `v4_tag` each), recorded as one session
`node tools/voice/onetake.mjs "kurenai_lh=lh_b_*" 2 1`, STT'd, split `--per-piece --target-db -16.5`, take 1
installed (take 2's close ended short); suite_stt 0 misreads. The slides are data/sorties/laserjagd_horde/sortie.json
(`briefing_open`, `pack_briefing` over LASERJAGD (NEW)'s packs, `briefing_close`, `intel`, `mission` briefer and
params, `params_over`) with the plotter's new "horde" / "est" / "sat" elements (scripts/briefing.gd).

## Briefings in natural speech (2026-10-23, docs/dialogue_style.md, docs/briefing_rewrite_1023.md)

The modular briefings were re-written as flowing sentences (source: tools/sortie/briefing_1023.py, which
writes data/briefing_lines.json; the older gen_*_lines.py generators no longer own these pieces) and
re-recorded as one-take sessions, every piece split out and levelled on its own (`--per-piece`):
Kuze (Masafumi, 0.5, -16 dB) `kuze_sjo12` (sj_b_open, sj_b_open_v2 and their 13 flight takes each),
`kuze_sjo3` (sj_b_open_v3 x14), `kuze_sja1` / `kuze_sja2` (the other sj_b_* pieces), `kuze_sjb` (their
_v2s), `kuze_rf1` / `kuze_rf2` (rf_b_*), `kuze_sd` (sd_b_*); Kurenai (Matilda, 0.5, -16.5 dB)
`kurenai_cw` (cw_b_*, per piece) and story_02's ml_b1-5 as one take (`kurenai_ml`, one gain). All take 1;
the piece-QC rejects (misreads: 両方, 砲は, 潰し, 生きている, 期限, 補給所, 補給の間 read ほきゅうのま,
ひどく read ひろく) re-read as pickup sessions `kuze_fix1` / `kurenai_fix1` take 2 after their `say` was
fixed (the reading table READ in briefing_1023.py). Kuze's tags are `[cold] [measured] ...` now:
`[curt]` chopped his reads. Each piece has a `_v2` (openers and closes a `_v3`) that sortie_gen picks
by the roll's seed, so record a new piece's variants in the same session as the piece.

## Modular LASERJAGD (2026-10-09, docs/sortie_modules.md)

New speakers on existing voices (data/radio_lines.json speakers, lines in data/radio_lines_sortie.json):
LN (the Nakamura Line's company commander: Army (Ryusei)), PT (the Hill 512 post's crew chief: Army (Ryu)),
FP (the FARP crew chief: Army (Ryu)), FD (the corps artillery's fire direction: Army (Takamasa)). The SL
and the wing are slots 01-03 (Kagari / Tsukikage / Hayabusa's own voices, or a generated pilot's bank: the
new sl_* categories). CP is Lily; Col. Kuze (Masafumi) briefs it (sj_b_*). Free-form takes at STABILITY=0.5
(the 2026-10-09 rule for normal lines; none are screams); the calls' bodies at callsigns.mjs's own
settings (matching the callsign clips they're glued to).

## Re-casts for weak male acting (2026-10-21, REFUGEE EXTRACTION report #16: "weak male voice acting")
Strict Gemini QC (tools/voice/clip_qc.mjs, a refugee-combat tone brief) rejected most of the male lines in the playtest's
last minute: the convoy driver's screams (Army (Goro): 4-5/10, "booth-restrained", "thin falsetto") and the player's own
'deep' voice (Adam, an English voice: 1-5/10, flat, a Mandarin read of me_close, misread words). Re-takes with stronger
v3 tags didn't fix either voice (two rounds, every take rejected), so both were re-cast with Voice Design and every line
re-recorded (voice_registry.mjs assign, then voiceprint.py build --repick):
- **DR** (the convoy driver, REFUGEE EXTRACTION and SEARCH AND DESTROY): **Driver (Kansai)** (sBIa3gosnsnWSI4BWdvV):
  "Japanese man in his fifties from Osaka, a civilian bus driver caught in a war zone, Kansai dialect: rough, loud,
  gravelly working-class baritone with a smoker's rasp, shouting at full chest voice in raw terror". Audition 9/10 over
  two other previews (5, 6). All 20 DR lines re-recorded: 20/20 PASS (8.5-9/10) after one or two re-rolls.
- **ME_deep** (the player's 'deep' voice): **Player (Deep)** (95NP5WAWa518qx0bZr0k): "young Japanese man around twenty, a
  mech pilot: deep, gravelly, battle-worn low baritone, native Tokyo Japanese, shouting hard from the chest". Audition 8/10
  over two (5, 5). The 54 full takes (`lines.mjs --force --me deep`), the 10 call bodies (`callsigns.mjs bodies --voice
  ME_deep --force`) and the callsign clips (`callsigns.mjs clips --voice ME_deep --force`, with `--sortie --all-flights`
  and `--wing HOTARU --needed st_,me_`): 54/54 full takes PASS (after re-rolls), the bodies 10/10, a sample of clips 13/13.
  An ME line's `"salts": {"deep": "N"}` is that voice's picked take (lines.mjs), over the line's `"salt"`.

## The army net, wider (2026-11-04, after the OPERATION: BEACHHEAD playtest: "more background ambient barks, not just men but women, the lines repeat a bit")

42 new lines in data/radio_lines_armynet.json (28 women, 14 men): `an_f_*` / `an_m_*` anywhere, `an_beach_*` a beach
landing (landing craft, ramps, naval gunfire, the Wadatsumi), `an_hive_*` a Hive assault (tunnels, the tower, Laser-class).
GPT human-speech pass first (9 lines reworded). New voices, Voice Design (eleven_ttv_v3), three previews each judged by Gemini:

| Speaker | Character | Voice name | Voice id | Notes |
|---|---|---|---|---|
| NF1 | signals corporal, command-post radio operator, mid 20s | Army (Aoi) | 0U7TleXDj8q9bLmJti5f | "Young Japanese woman, twenty-four, mezzo-soprano, army radio operator yelling into a field radio while her post is overrun". Preview 9/10. Two earlier casts failed: Army (Mika) nhqKL0q8bo4cD1QNL46E (preview 9/10, but every real take a calm "station announcer", 0/20 PASS) and Army (Natsuki) 1NCSzqScbcfuxHTHcPrI (preview female, real takes a male baritone). **Always test a designed voice with a real 2-line take before a session.** |
| NF2 | a 19-year-old private in her first battle | Army (Haruna) | Q6JAQyOzaDa2TkJqlCQJ | "high thin frightened voice, breathless, crying and screaming in raw terror". 9/10, screams and sobs on cue. |
| NF3 | infantry company commander (captain), 30s | Army (Saeko) | E284HYPHRp9meYWMzOcv | "low husky alto, hard and commanding, hoarse from shouting". 9/10. |
| N1-N3 | the FIREFLIES net's men | Army (Ryu), Army (Takamasa), Army (Kanda) | | As above. |

- Recorded as one take per speaker (`STABILITY=0 node tools/voice/onetake.mjs an_nf3=an_f_hold,...`), transcribed, split
  `--per-piece --target-db -16`, piece-QC'd (onetake_pieceqc.mjs); rejects re-read as pickup sessions after a `say` fix
  (煙, 銃, 開かない, 砲撃, 着弾, 上陸艇, 光線級 in kana). Each line's `"take"` names the session/take its piece came from
  (sound-inbox/onetake/<take>_split/<id>.wav, local). Then `node tools/voice/radioize.mjs <piece> <radio.wav> <id>` and
  `python tools/voice/armynet.py <radio.wav>=<id>` into audio/army_net/.
- In one long take, the N1 / N2 voices and NF1 drifted calm under `[shouting over gunfire] [urgent]`; `[screaming] [panicked]
  [frantic] [shouting] [out of breath]` and shorter sessions (3-5 lines) fixed the men.
- No gunfire bed (armynet.py's static and crackle carry it). No voiceprint refs for NF1-3 yet (sheets have empty refs).
- Selection (scripts/army_net.gd): every net builds its pool with `ArmyNet.pool_for(prefixes, ctx)`; `an_<ctx>_*` only where
  the context has it (`ctx_of_zone`: hive* -> hive, *naval* -> beach as well; or front_life's `"net_ctx"` / a story's
  `army_net.ctx`). No repeats: a static memory shared by every net excludes the last 24 takes heard (two thirds of a
  smaller pool), across stages and missions.

## The fleet net (2026-11-04, OPERATION: BEACHHEAD's ship sequence: "have lots of CP background chatter (not just CP's voice, ships captains, other female CP officers) during the ship sequence, planning and lots of orders and chatter going on")

43 lines `fn_*` in data/radio_lines_armynet.json (23 women, 20 men): firing plans and gun corrections, the bombardment
phases, landing-craft wave timings, the deck cycle, other carriers' squadrons launching, a lased destroyer's damage
reports, the A-6s' progress under the water, radio checks. GPT human-speech pass (27 reworded). Six new Voice Design
voices, three previews each judged by Gemini (BEST 8.5-9/10), then a real 2-line test take each before the sessions:

| Speaker | Character | Voice name | Voice id |
|---|---|---|---|
| NV1 | the flagship's operations officer (CIC), woman, 30s | Fleet (Rinko) | RV1uDnbCHB5DpQ4jhhkK |
| NV2 | the TSF carrier's deck control / CIC watch officer, woman, 20s | Fleet (Mio) | Biwvag41gDDNyBfc4BAM |
| NV3 | landing-craft wave control, woman, 40s, raspy alto | Fleet (Kyoko) | Ktyc77N4cqKR3Bvc344W |
| NV4 | a destroyer captain, man, late 50s, gravelly | Fleet (Genzo) | 0NjMjoiu1t66Qn4D6tWA |
| NV5 | the carrier's air boss, man, 40s | Fleet (Tsuda) | SiBpaauhVulf7GP47KY0 |
| NV6 | the A-6 Wadatsumi battalion's ops officer, man, 30s | Fleet (Isao) | 15WTWmZnLSkfEedYxWyM |

- Same recipe as the army net above (sessions of 2-4 lines, 2 takes each; `say` in kana for the navy terms: 照射, 発艦,
  着岸, 弾着, 艦砲, 艦橋, 斉射, 効力射, AL弾...). NV6 read flat on `[shouting] [panicked] [urgent]`; the army men's
  `[screaming] [panicked] [frantic] [shouting] [out of breath]` fixed it.
- In the game (scripts/army_net.gd): `ArmyNet.fleet()` swaps a net to the fn_* takes as a steady bed (`chatter`: a
  transmission every gap x FLEET_GAP_K 0.3, i.e. 1.8-4.2 s apart, nothing needed to set it off); `army(ctx)` puts it back
  to the army's takes paced by deaths. Story cue `[t, "army_net", "fleet"]` (makes the story a net if it has none, so
  it works from CarrierStart's "deck" cues before the beats run) and `[t, "army_net", "beach" | "hive" | "army"]` back.
  Only one net talks at a time (`_air_until`, shared): front_life's own net and the story's never talk over each other.

## The eject jam, voiced (2026-11-04: "check the self destruct / eject AI for pilots ... is it fully voiced e.g. the eject is malfunctioning")

New lines (GPT human-speech pass first, 7 of 12 reworded), every take Gemini-checked (clip_qc.mjs / pilotgen_qc.mjs `--per 1`):
- **Pool** (data/pilot_pool.json): `jam.a` (everyone) and a personality variant each, `jam.b` hothead, `.c` nervous,
  `.d` joker, `.e` grim, `.f` steady, so a voice has 2-4 takes; `bail.a` for the three active voices without one
  (ishibashi, sawaro, tsuki). Map `jam_0{n}` -> `jam`; `jam_0{n}` and `bail_0{n}` fall back to the voice's `panic`
  (alt), never to `eject`'s "Self-destruct set!".
- **Zero wing** (data/radio_lines.json): `jam_01` / `jam_02` / `jam_03` / `jam_KU`, and `bail_KU` (Kurenai bailed out
  with eject_KU's "Self-destruct set!" before).
- **The player**: `me_eject_jam` (bright / cool / hero / deep).
- 脱出 was read とうしゅつ / たっしゅつ by most voices: every `say` spells it だっしゅつ.
- In the game: Wingman._bail_roll -> `_jammed` (jam_<cs>, then react_down_<cs> from a mate unless one just went out)
  -> `_jam_tick` pulls again after 4-6 s, up to 3 pulls, while the hatch is still theirs to open (past SD_RESORT_HATCH
  it's _last_resort_roll's, as before). LastResort.press_eject: `me_eject_jam` on a jammed pull, at most every 5 s.
  `jam_` / `bail_KU` are crisis (tier 3) and urgent. Debug scene `wing_eject_jam` (the `eject` trigger's `jam` on a
  wingman), and `eject_v2_jam` for yours.

## CP re-cast audition (2026-11-04, OPERATION: BEACHHEAD playtest: "voice acting here weak, she's not baking a cake ... she needs to SELL it")

Lily (an English narrator voice reading Japanese) averaged ~4/10 on six representative CP lines with stronger tags
(st_hl_cp_hl_fleet, st_hl_cp_fleet_sunk, st_hl_cp_dd, st_hl_cp_deck_30, st_cp_ceiling, st_cp_alone): "drama CD
voice actress", "zero chest resonance". Seven Voice Design (eleven_ttv_v3) voices, three previews per brief judged by
Gemini, then the same six lines as real radio takes (line.mjs + radioize.mjs), each scored in a fresh context:

| Voice name | Voice id | Six-line mean (stability 0.3) | Notes |
|---|---|---|---|
| CP (Mayumi) | sKLLsy4pYK8nqbqp0BuD | **7.75** (7-9, none below 7) | "low husky gravelly, chest-heavy, mature". Most consistent; best on st_cp_ceiling (9) and st_cp_alone (8.5). |
| CP (Kasumi) | F5KgjAte2wftCGNGFsJ9 | 6.7 (4-9) | late-20s mezzo with bite: 9 on st_hl_cp_dd, but goes shrill/teenage on some lines. |
| CP (Junko) | fhApRvt6h1xyBst70FKK | 6.7 (4-8.5) | deep alto brief; 8.5 on dd/ceiling, shrill and a misread 貴官 on st_cp_alone. |
| CP (Reiko) | 183bbcStbHynvt2CdV4S | 6.5 | stilted on deck_30. |
| CP (Akane), CP (Shizuru) | FAIdKWIr3l3Lzd3ZknGc, WRJmBo9UphmA10wn8bwq | ~6.5 (stability 0 only) | "thin, booth read". |
| CP (Tomoe) | pDhHWcZWggxj30aAh8xq | 5.7 | youthful, staged. |

At stability 0 every voice swung wildly (Kasumi 9 / 4 / 4); 0.3 is steadier. Gemini's standing complaint for all of
them: "too young, thin, no chest voice": Japanese Voice Design leans young even when asked for 45. Reels for the
Developer: deliverables/cp_voice_audition_2026-11-04/ (local, gitignored).

### BEACHHEAD's CP officer: CF (2026-11-04, the Developer: "you aren't re-recording CP, this is another CP officer")

Lily's CP stays everywhere. OPERATION: BEACHHEAD's control officer is a new speaker **CF** (name "CP", voice CP (Mayumi),
portrait assets/portraits/cp_fleet(_talk).png, sheet CF in data/voice_sheets.json, stability 0.3; radio.gd / order_pace.gd
treat CF like CP). The carrier captain SC has his own naval portrait (assets/portraits/sc(_talk).png).
- All 41 st_hl_cp_* re-recorded as four one-take sessions (`SPEAKER=CF STABILITY=0.3 node tools/voice/onetake.mjs cf1=...`
  through cf4, 2 takes each), split `--per-piece --target-db -16`, piece-QC'd (`SPEAKER=CF onetake_pieceqc.mjs`), the passing
  piece radioized into audio/radio/. Takes: cf1 t1, cf2 t1, cf3 t1 (guns t2), cf4 t1; pickups cf5 take5 (wave1, wave2,
  gate_contact, read in context with neighbours: alone she drifts young) with `SAY_FILE` readings (ちゃくがん; wave2 says
  「機甲部隊は」, gate_contact ends 「くるぞ」: without them both takes read 着岸 as かくがん / くる as くれ); supply_gate a
  line.mjs take (うちこむ), Gemini 9/10.
- `SPEAKER=<id>` (onetake.mjs, onetake_pieceqc.mjs) reads a set as another speaker; `SAY_FILE=<json>` overrides readings
  for one session without touching generated line data.
- The lines are speaker CF in tools/sortie/gen_hive_landing.py (data/radio_lines_landing.json): the new portrait shows with them.

## Kurenai recast (2026-11-19): Matilda -> Chihiro on eleven_v4

The Developer after a 6-line before/after: "replace her, its vastly better". Chihiro is a library voice not saved to the
account, so the KU sheet's voice is its id (Ol5Qb9bUqOrBVYTa8Sa1); lines.mjs, callsigns.mjs, onetake.mjs and intro_vo.mjs
take a raw id. Everything re-recorded the docs/VOICE_PROMPTING.md way: 332 radio lines (breached_KU_bite skipped: no
words), 40 bodies, every ku_* callsign clip (each flight), 38 intro-scene lines, and the briefing sessions as one take
each (take 11, -16.5 dB: kurenai_cw per piece, kurenai_ml, kurenai_al, kurenai_tr, kurenai_welcome, kurenai_lj,
op_three_nests). STT-checked; re-rolls for a v4 jingle and misreads. v4 reads 紅 as べに: "v4_say" (lines.mjs, onetake.mjs,
intro_vo.mjs) gives the reading v4 needs (クレナイ; in_arrival_go_01's military times). Her base PA announcements moved to
CP (the Developer: "she doesnt have PA announcements"). b2, b3, b5-b7, p1, p2 (a retired mission's leftovers) stay Matilda.


## Kurenai recast (2026-12-12): Chihiro -> Kurenai 1, one tag per line

The Developer 2026-12-11: "switch to kurenai 1 and re-record all lines in her voice with tags appropriate to the situation,
e.g. if its calm, dont have her yelling and emoting like crazy, if its paniced and aprpopriate, she can be more urgent".
Kurenai 1 (jJH9j1J5pEC0SFXDPiIE) is the voice designed on the account 2026-12-01 (Tokyo, early-to-mid 30s squadron
commander, steady, quietly warm, mid-low and slightly husky); until now only the trailer used it. eleven_v4, stability 0.5.

- Tags: GPT picked one v4 delivery tag per KU line from its mission and moment (room kurenai-recast-tags, batches of 45):
  "v4_tag" / "v4_loud" on all 373 (f9cfeb0d5). The simulator's lines keep one relaxed register ([calm], [gentle], [warm],
  [wry]); loud tags only when she's breached, eaten, jammed, bailing out, or a mate is down or lost. Her intro-scene lines
  have their tag in data/intro/*.json; gen_talks2.py keeps them on a regenerate, and arrival_* / briefing_kagari are
  hand-written. `lines.mjs --tag "[x]"` auditions another tag without touching the data.
- Recorded: 332 radio lines (breached_KU_bite has no words, so it keeps the Chihiro take), 40 bodies, her callsign clips
  for every wing (`callsigns.mjs clips --voice KU --force --wing W` for each of the 16; the whole-flight calm clips
  through `--needed weapons_hold_ku`), 267 welcome names (ku_names.mjs, ku_names_pack.py), 33 intro-scene lines, and
  the 7 briefing sessions as one take each, -16.5 dB (kurenai_cw and kurenai_lh per piece): take 31 for tr, ml, lj, lh
  and cw, take 32 for welcome, and take 33 for al.
- Listening check: openai/gpt-audio through OpenRouter (`input_audio`; gpt-5.6-sol can't hear audio) judges each take
  against its context and tag. It refuses some clips; Gemini (clip_qc.mjs) judged those. First pass: 297/333 radio lines,
  31/40 bodies, 29/33 intro lines, 52/65 briefing pieces. Rejects were re-rolled at salts 2-4 and the winning salt is
  written on the line ("salt").
  - Both judges ask for the いやあああ tails that are cut by design (no wordless screams). eaten_KU and
    react_breach_KU_sob kept the best delivery of the rest; react_breach_KU_sob is on [desperate].
  - st_ml_ku_grief_a's body is grief_KUa's take: its own came out as a gasp.
  - GPT's "clipped ending" calls on briefing pieces were false: each piece has 0.3-0.4 s of silence after its last word.
  - v4 read 隼 as はやと in al_b5, so it now has "v4_say" with ハヤブサ (also in gen_alarm.py).
  - Names: STT plus gpt-audio. oof (ウーフ) always drops its devoiced フ; kept as is.
- Levels, new minus old (median): radio -0.2 dB, bodies -0.5, callsign clips -0.6, intro +0.7, names +0.1, briefings
  +0.0 (speech -16.6 dB).
- Left alone: Matilda-era clips that no call uses (ku_<flight>_to_urgent, ku_hq_*, ku_ishigaki_*).

## The Hive sequence recast (2026-11-21: "revoice any and all missing lines from the hive mission sequence")

Sorties mute v3 voices (scripts/voice_mute.gd), so OPERATION: BEACHHEAD and HIVE BEACH: HORDE were nearly silent. Every
non-wing speaker in them is now on eleven_v4. New voices were designed through the API (eleven_ttv_v3, 3 previews each,
picked by measured pitch) and are all in the Developer's ElevenLabs collection **Claude Actors** (`D61pslg2CPVGnWZdokky`).
Previews, the briefs and the picks are in voice/auditions/hive_cast_2026-11-21/jobs.json.

| Speaker | Who | Voice |
|---|---|---|
| CF | the fleet CP, recast: a cool woman lieutenant commander, late 30s (new portrait cp_fleet, ponytail and glasses) | Claude Actors - BEACHHEAD Fleet CP `EcqwfdOHasIiUZHgwSmw` |
| SC | the carrier captain, very deep bass | Claude Actors - Carrier Captain `rgWjnV24AzeiTEnNmw3j` |
| NV4 | the destroyer captain on the fleet net, gravelly | Claude Actors - Destroyer Captain `82WwgrKaQzfLi1IzDPZj` |
| WA / WB | A-6 Wadatsumi pilots on the army net (an_beach_wd_*, new) | Claude Actors - Wadatsumi Pilot A `RkkiNLf8eqZ6BYK8mrdZ` / B `6Sj5XM1TOxlqD6mUx8OV` |
| TA / TB | A-10 pilots on the army net (an_beach_tb_*, new) | Claude Actors - A-10 Pilot A `dH7CaYeeJS75rZ7CshXK` / B `fm9857zkdz21YZxNFCaS` |
| W1 | Wadatsumi-1 (the A-6 lead) | Japanese Female TSF Pilot 1 |
| SH1 / SH2 / SH3 | Shiden Flight in the drift ambush | Japanese Male TSF Pilot 4 / Female Pilot 3 / Male Pilot 7 |
| NF1-3, NV1-3, NV5, NV6 | the army and fleet nets | their own designed voices, now on v4 |

- HORDE's own CP lines (st_hh_cp_*) are CF's now, so both Hive missions have the fleet CP. The shared CP lines HORDE also
  plays (st_sx_cp_*, st_rf_cp_*, st_sj_cp_*) stay the usual CP.
- tools/voice/lines.mjs now loads data/radio_lines_horde.json (HORDE's lines had never been recorded).
- v4 reads `v4_say`, not `say`: kana readings for a v4 speaker go in `v4_say` (紫電1 -> しでんワン, 重金属, 照射...).
- Every take STT-checked (tools/voice/suite_stt.mjs); the remaining low scores are homophones (紫電/市電, 工兵/航平).
- The wing's story lines (speakers 01-03, st_hl_01_* etc.) are NOT voiced: generated pilots fly those slots and the
  lines have no pool stand-ins (tools: PilotGen map).

## THE SEAWALL on v4 (2026-11-29: "fill any unrecorded lines with quality ElevenLabs takes (use new actors where necessary)")

Every SEAWALL line had a file, but sorties mute v3 voices (scripts/voice_mute.gd), so evacuation control, the wall's
commander, SHIDEN and the general were subtitles only. Four new voices designed through the API (eleven_ttv_v3, 3 previews
each, picked by measured pitch; previews and briefs in voice/auditions/seawall_cast_2026-11-29/), all in **Claude Actors**:

| Speaker | Who | Voice |
|---|---|---|
| SWE | Shiomi's civil-defence evacuation control (st_sw_ev_*, 14 lines with st_sw_ev_none) | Claude Actors - SEAWALL Evac Control (warm alto, 40s) `D7DlNc07P3n4UHcoa4by` |
| SWA | the sea wall's garrison commander (st_sw_wall_*, 9) | Claude Actors - SEAWALL Wall Commander (gravel, 50s) `QeHH7YpFcQz2GBbczQiB` |
| SD | SHIDEN flight's lead (st_sw_sd_*, 8) | Claude Actors - SHIDEN Flight Lead (firm, 20s) `JC0833DrjsULXI36R8Xn` |
| GN | Maj. Gen. Arima, Eleventh Army HQ (st_sw_gn_*, 2) | Claude Actors - Maj. Gen. Arima (cold, 60) `mukzM9iWr9Za6EKgGRHo` |

- SWE / SWA are new speaker codes (EV's and AO's name, portrait and colour) because EV and AO also speak in REFUGEE
  EXTRACTION, S&D, the captain's wing and conduct on their v3 sheets: those stay as they were (muted in sorties).
  SEAWALL's failure end plays st_sw_ev_none (REFUGEE's st_rf_ev_none line in SWE's voice) instead of st_rf_ev_none.
- Source: tools/sortie/gen_seawall_lines.py (the `V4` table: one tag per line, GPT's pick from the scene, routine barks
  kept [tense]; `v4_say` kana for the class names and しでん; `V4_SALT` the picked re-rolls). Record: `node
  tools/voice/lines.mjs --force <ids>`. Every take STT-checked (scribe_v1, all >= 0.77, the rest homophones such as
  シデン/紫電/市電); loudness peak-normalised like CP's v4 takes (speech within ~2 dB of CP's).
- The wing's 38 st_sw_01/02/03_* lines (the Developer 2026-11-29, yes to pool stand-ins): each is its own pool category
  `sw_0N_<x>` with one take `sw_0N_<x>.a` (data/pilot_pool.json lines + map, written by gen_seawall_lines.py's `POOL_V4`
  table: the line's own words for every voice, one GPT-picked v4 tag, loud only for 01_surge / 01_city / 02_left /
  03_breach), recorded in all 19 v4 pool voices (tsf_m1-8, tsf_f1-8, kaori, kontomo, orange): `node tools/voice/suite.mjs
  <voice_id> voice/auditions/sw_pool_2026-11-29/<key> <gender> --only <ids>`, STT-checked (suite_stt.mjs), then
  `suite_to_pool.mjs` on that folder and `pilotgen.mjs bank --voices <key>` (the cache matched every bank before).
  Zero wing (sheets 01/02/03, v3) still plays the old v3 st_sw_0N_* files, muted in sorties.

## THE SEAWALL's shared-system speakers on v4 (2026-11-29: "make sure non TSF pilot actors are voice acted as well in the mission")

The SEAWALL audit above covered the ids named in its own data. Lines played at runtime by shared systems were found by
tracing Radio.say callers and by headless `--radiolog` runs of every beat (start_farp, town_arrive, town_hold, town_surge,
town_breach, exit_wall_last, rtb_home; RADIOLOG "no audio, not a v4 voice (VoiceMute)"). Silent there (v3 sheets, muted):
- **EV** (evacuation control, scripts/evac.gd / evac_pressure.gd: st_rf_ev_board, _board_20, the end verdict
  st_rf_ev_v_good / _mixed / _bad heard in the runs; the convoy, BETA-in-town and ship calls can fire too) and
  **st_mc_ev_*** (MISCONDUCT: the flight firing on civilians).
- **DR** (the convoy drivers, st_rf_dr_*: Shiomi's buses leave through evac.gd's convoys).
- **GU** (MISCONDUCT's army unit under friendly fire, st_mc_ar_*; misconduct is off in debug scenes, on in the real sortie).

Done: the three sheets on eleven_v4 and ALL their lines re-recorded (they now speak in every sortie): EV in SWE's voice
(Claude Actors - SEAWALL Evac Control `D7DlNc07P3n4UHcoa4by`, so Shiomi has one evacuation officer; was Tachibana
(Ayame)), DR (Driver (Kansai)) and GU (Army (Ryusei)) the same voices, v3 refs and fingerprints dropped. 82 lines with
lines.mjs plus the two calls (st_rf_ev_hello, st_rf_dr_moving: `callsigns.mjs bodies`, and EV / DR's flight-name clips
for all 14 board callsigns: `callsigns.mjs clips --needed st_rf_ev_hello,st_rf_dr_moving --wing <W> --force`). One
v4_tag per line, GPT's pick from the scene (loud only for people dying, being overrun, fratricide), written into the
line data (radio_lines_refugee / _conduct / _captain / _snd .json; gen_refugee_lines.py is stale against that json since
2026-11-03 hand edits and must not be re-run blindly: it also rewrites data/pilot_pool.json). callsigns.mjs bodies now
honour a line's v4_tag. v4_say readings: BETA as ベータ (STT heard ブーメラン / ZETA), いちごうしゃ, しゅっこう, しゃしゅ,
ようげききゅう, みちが, よける, and quiet lines' trailing … ended on 。. STT (scribe_v1): all >= 0.76, the rest kana vs
kanji/latin homophones; loudness peak-normalised like CP's v4 takes (speech within ~2 dB). Old takes not kept in git.

Not done, out of reach in THE SEAWALL: AO (its outskirts positions and ammo truck are off in evac "plain" mode), RC
(the relief-column event: SEAWALL rolls 0 events), HQ (Col. Kuze's misconduct lines: Kuze stays v3 by choice, memory
kuze-stays-v3), and the player's own ME lines (me_lasered had no file in town_surge; pilot voices are another helper's).

## HALBERD-1, the orbital divers' lead (2026-12-13)

The Developer: "go with cocky masculine american male voice", "in english language", then "needs to be more manly and macho", "more urgent", "patheticly flat" (of the v3 takes), and "use C texan". Speaker OD speaks ENGLISH on the net (its lines' `v4_say`; `ja` is only the meaning); CP (CF) calls the drop in Japanese.

- Voice: **Claude Actors - HALBERD-1 (macho Texan, 40s)** `AWE3RsmP8a6PnRDdiWsB`, eleven_v4, in the Claude Actors collection. Auditions and briefs: voice/auditions/halberd_macho_2026-12-13 (texan, preview 1). Not used: the first voice (cocky American, 30s) and auditions A, B, D.
- Lines: data/radio_lines_orbital.json (st_od_*), all three `[shouting]` with the key words in CAPITALS. The clips in the game are the exact takes the Developer picked: seeds 42 / 52 / 61 and stability 0.25 / 0.25 / 0.5 (drop / split / down), made outside lines.mjs, so re-recording with it gives a different read. Dry masters: voice/auditions/halberd_macho_2026-12-13/final_dry.
- His radio: the speaker's `radio_low: 200` (data/radio_lines.json) lowers the radio chain's low cut from 480 Hz, so a deep voice keeps its chest. Only OD has it. Clips levelled to CP's, -9 LUFS: do it again after a re-record.
- The brief (eleven_ttv_v3): "Native English, General American. Male, 38-45. Studio quality. Persona: hard-bitten Texan fighter ace, all muscle and nerve. Emotion: cocky, amused, utterly unafraid. A very low, heavy, rumbling bass with a rough gravel texture and a slight Texan drawl. Speaks with big-chested, manly confidence and a hard edge, unhurried swagger between the words, and a booming bark when he gives an order."

## Drill sergeant (2026-12-16)

The Developer: "gruff military sergeant type voice, yelling". Speaks English. Not cast in the game yet.

- Voice: **Claude Actors - Drill sergeant (gruff gravel, 50s)** `axXkXhVpg61kbQ1q1XWk`, eleven_v4, in the Claude Actors collection (design preview 1 of 0-2).
- Line: `[shouting] REMEMBER YOUR TRAINING... AND YOU WILL MAKE IT BACK ALIVE!`, seed 23, stability 0.25, dry: voice/auditions/sergeant_2026-12-16/sergeant_remember_your_training.mp3. The brief is in that folder's design/previews.json.

## Teito News anchor, Reiko Hanamura (2026-12-19)

The Developer: "rescript the news segments as they were done pre-jap language fixes", "the takes want to be v4 in a new custom voice", then (of an English read in a British voice) "save the voice but it needed to be japanese language / jap accent". The lounge TV's five segments are read in JAPANESE as before (data/cutscenes/news/script.json "text": GPT's broadcast Japanese of 2026-10-20; "en" the English, shown as subtitles per sentence from subs.json), now on eleven_v4 in a designed voice instead of Anchor (Akari) on v3 (that read: sound-inbox/news/take11).

- Voice: **Claude Actors - Teito News Anchor Hanamura (Japanese, clear warm mid, 30s)** `hhcHjgU6JqmNYT3kHqGh`, eleven_v4, in the Claude Actors collection (design preview 2 of brief J1, which won all four of GPT's three-way comparisons; then 6 of 8 head-to-heads on a v4 test read against brief J2's preview 1, "News Anchor JA trial J2" `aUOfAnHSUUNC3p5uehDJ`, still in the account, not in the collection). Auditions and test reads: voice/auditions/news_anchor_ja_2026-12-19.
- The brief (eleven_ttv_v3): "Native Japanese, standard Tokyo Japanese. Female, 32-40. Studio quality. Persona: composed evening television news anchor. Emotion: calm, measured, quietly serious. A clear, warm mid-pitched voice with crisp, precise diction and a polished, authoritative broadcast tone. Speaks at a steady, natural newsreading pace with even, controlled intonation in the style of a national broadcaster's evening news, sober for hard news, with a hint of warmth for a lighter story." Preview text: the front segment's opening.
- The read: one take (tools/voice/news_take.mjs, take 54 of four, stability 0.5), one GPT-picked tag a segment: front none, rlf `[serious]`, cat `[warm]`, ministry `[formal]`, kashgar `[solemn]`. v4 read the Latin "BETA" as a short ベタ, so the read text and subs.json's Japanese write it ベータ. Speech-to-text check clean (only same-sound spellings differ), ベータ long both times, every segment PASS in two listens by GPT's audio model, pace judged NHK-like (about 12% quicker than the v3 read).
- The English read's voice (the Developer: "save the voice") now reads BWS World News: see the next section.

## BWS World News anchor, Clare Whitfield (2026-12-19)

The Developer: "can you do a BBC news channel since the other actor you did was good, can be news focusing on other parts of the world", "in english language", "and a different news anchor woman". The lounge TV's channel 5: the British World Service's World News from London (an in-world stand-in, not the BBC's name or look), five stories in English (data/cutscenes/worldnews/script.json: Japan and the UN, the Channel coast and the refugee camps in Scotland, the Suez line and the Nile camps, Australia taking 20,000 refugees, a refugee's rose flowering at Kew). Drafted by me, GPT's human-speech and 1998-lore pass merged (script_v1.md, script_v2.md), approved ("Record it").

- Voice: **Claude Actors - BWS Anchor Clare Whitfield (clear warm British mid, 30s)** `zptuAtbSUqIqq8ElZHOH`, eleven_v4, stability 0.5, in the Claude Actors collection: the voice designed for the English Teito News read (d6b56c75d), renamed for her. The brief (eleven_ttv_v3): "Native English, standard British English. Female, 32-40. Studio quality. Persona: composed evening television news anchor ..." (voice/auditions/news_anchor_2026-12-19). Its unused sibling "News Anchor trial A1" `9uhsnrOPHTywBKDqNYOJ` is in the account only.
- The read: one take (tools/voice/news_take.mjs), take 2 of two (sound-inbox/worldnews), one GPT-picked tag a story: japan none, channel `[serious]`, suez `[grave]`, australia none, kew `[warm]`. Speech-to-text clean (spellings and numerals only), every story PASS in GPT's listen bar one Kew REJECT for "rushed" in one of two rounds. Measured it: 4.2-4.5 syllables a second throughout, Kew the slowest; Kew read alone and with no tag, `[gently]` or `[softly]` came out no slower (sound-inbox/worldnews takes 11-26), so v4's pace here is the text's.
- Her pictures: GPT, anime like Reiko Hanamura's but a different woman (chestnut hair, freckles, burgundy jacket, a navy London studio with a world map and a wall clock); talk and blink frames are GPT edits with only the mouth / eyes pasted onto the base (tools/news_anchor_frames.py).

## Cockpit system voices by country (2026-12-21, list item 46)

The Developer: country cockpit voices "based on common TSF makers", "all female", then "design and record with created elevenlabs voices (preexisting elevenlabs voices seem to suck)". SysVoice's 15 lines (scripts/sys_voice.gd) in four more languages, picked by SETTINGS > AUDIO > COCKPIT VOICE (JAPANESE, the default, stays River's) or a custom TSF's tsf.json `"cockpit_voice"`. Texts: list item 46's drafts as written (engaged / disengaged split into the on / off lines, one line per class). Clips: audio/sfx/sys_<en|ru|de|zh>_<name>_1.wav.

| Language | Voice | Preview picked |
|---|---|---|
| American English | Claude Actors - TSF System Voice American (crisp cool mid, 30s) `2RqaSlCECYkeREkvdqym` | 1 of 0-2 |
| Russian | Claude Actors - TSF System Voice Russian (crisp cool mid, 30s) `YktPORUUcj4uCP9lqRhg` | 1 |
| German | Claude Actors - TSF System Voice German (crisp cool mid, 30s) `IiPZsGm6qfnjWiZvR4ce` | 0 |
| Mandarin (Beijing) | Claude Actors - TSF System Voice Chinese (crisp cool mid, 30s) `MkgcKYAs1oCeqQ6jiZ9K` | 0 |

- The brief (eleven_ttv_v3, the same for all four bar the first line): "Native English, General American. [Native Russian, standard Moscow Russian. / Native German, standard High German. / Native Mandarin Chinese, standard Beijing Mandarin (Putonghua).] Female, 30–38. Studio quality. Persona: onboard computer of a military aircraft. Emotion: calm, neutral, precise. A clear, crisp, smooth mid-pitched woman's voice with clean diction and a cool, even, polished tone, with the faint, controlled precision of an automated system. Speaks at a steady, measured pace in short, level announcements, every syllable distinct and evenly weighted, never hurried, never emotional." Preview text: a systems check in each language (100+ characters). Briefs, previews and listens: voice/auditions/cockpit_voices_2026-12-21/design/<lang>.
- The picks: speech-to-text of every preview (all word-perfect bar Chinese 2), GPT's audio model scoring the three three times (clarity, native pronunciation, cockpit-computer fit), then head-to-heads in both orders where it was close, and the pitch's spread (an evener read sounds more like a machine). American 1 (beat 2 3-1, the evenest), Russian 1 (81 of 90 against 72 / 75, the evenest by far), German 0 (83 against 78 / 77, beat 2 4-0; against 1 it only ever picked the second file played), Chinese 0 (82 against 79 / 69, beat 1 3-1). Every preview's noise floor measured clean (about -87 dBFS): GPT's "hiss" and "breath" notes were not in the files.
- The read: eleven_v4, stability 0.5, no tag, `language_code` set, three seeds a line (180 takes; the scripts are in the review folder's scripts/); speech-to-text on every take, GPT's audio model scoring each line's takes three times with their order rotated, the highest total kept (all 60 at 24-28 of 30). Speech-to-text heard the same sounds throughout: "Safety's off", "N-O-E mode" (v4 spells NOE out), "G-Modus" for Gehmodus, 庄田 for 装填, 要积极 for 要击级. One Chinese take (地形跟随，启动 take 3, heard "B型") was dropped; none needed a re-roll.
- Treatment as the Japanese clips (3f40f0a86: high-pass ~280 Hz, low-pass 7 kHz, peak -2 dBFS; about 40 ms before the first sound), mono 44.1 kHz, then each clip's loudness set to its Japanese counterpart's (louder ones turned down; four quieter ones brought up through a limiter holding -2 dBFS): every clip within 1.1 dB of the Japanese line it replaces. Review copy: voice/auditions/cockpit_voices_2026-12-21 (reel_<lang>.wav, the 15 lines in order; final/; the picked preview).

## The command lines of INTERCEPT, CULLING OPERATION, DEEP STRIKE and INCURSION on v4 (2026-12-21)

The Developer: "record them all but make sure japanese kanji etc is done properly and suitable voices are used (not crappy pre-recorded ones on v3 in most cases)". The 77 lines the regression gate's radio audit listed as missing that aren't the flight's (01-04, still undecided): CP 66, HX 8, FS, RP, FB.

| Speaker | Who | Voice |
|---|---|---|
| CP | the usual CP, unchanged so she sounds the same in every mission | Tachibana (Hiromi), eleven_v4 (her sheet since 2026-11-19) |
| HX | INTERCEPT's unlisted flight leader, a cold, tired Japanese man (had no voice) | Claude Actors - INTERCEPT Rogue Leader (dry hoarse baritone, 40s) `9TlxsDLHh8lw7EHnwuWI` |
| FS / RP | CULLING OPERATION's crew chief at the start (one or the other per sortie; was Army (Ryu) on v3) | Claude Actors - CULL Crew Chief (gravel, 50s) `iukjNedy0ye6L3P1YcRh` |
| FB | Firebase Hagane's radio operator when the Destroyer wall breaks in (was Army (Ryu) on v3) | Claude Actors - Firebase Radio Operator (tense tenor, 20s) `a0tzgPvMgnhrnfS9TWdx` |

- The three new voices: eleven_ttv_v3 designs (the VOICE_PROMPTING.md recipe, previews >= 100 characters), picked by speech-to-text of the three previews and three rounds of GPT's audio model (openai/gpt-audio) with the order rotated: HX preview 1, crew preview 2 (3 of 3 rounds), FB preview 1 (the only one with no misread word). Briefs, previews and listens: voice/auditions/cmdvoice_2026-12-21/{hx,crew,fb}. New sheets HX, FS (speakers FS and RP) and FB in data/voice_sheets.json, so VoiceMute lets them speak in sorties.
- The Japanese: each line rewritten from its English as spoken radio Japanese, then GPT's naturalness pass (5 lines changed). One `v4_tag` per line, GPT's pick from when the line plays: routine lines [crisp] / [calm] / [firm], contacts and warnings [tense], loud ([shouting], `v4_loud`) only for st_cl_cp_fort_drop (a Fort-class letting Laser-class out) and st_cl_fb_hit (the firebase overrun). `v4_say` readings: ハガネ / はがね火力基地, くにはら, ひがしだい, さわの, にしはら, きき (貴機), ベータ (BETA), ようげききゅう, しでん, ふち (縁); HX's opening …… dropped from what v4 reads.
- QC: STT (scribe_v1) and a GPT audio listen on every take; 21 lines re-rolled at salts 2 and 3 (12 listen rejects, mostly "too flat"; 9 STT suspects), the best take's salt is on the line. The radio filter fools STT: データ for ベータ, 警察 for 偵察, 電気 for 全機, 東大 for ひがしだい; a clean render of the same seed (`lines.mjs --clean`) settled each one. Speech level: CP's new takes median -10.2 dB against -10.4 for her 278 others (lines.mjs peak-normalises every take).
- st_ic_hx_silent (……, HX not answering the challenge) has no words: its take is the radio chain's open mic alone (key-up click, 1.4 s of carrier, the end burst, at a voiced take's bed level), so the channel opens and nobody speaks.
- Data: data/radio_lines_intercept.json, _cull.json and _strike.json by hand (their generators are mothballed, archive/mothballed/2026-11-27/tools/sortie/); INCURSION through tools/sortie/gen_incursion.py's V4 table. lines.mjs now loads the intercept, cull and incursion files. Reels: deliverables/voice_review/cmdvoice_2026-12-21/.

## The wing's stand-ins for HORDE, INCURSION, INTERCEPT, THE LINE, CULL and DEEP STRIKE, in every pool voice (2026-12-21)

The Developer: "Record every voice". The gate's radio audit listed 82 wing lines (speakers 01-04) with no take. In sorties the
generated pilot in the slot says them, so THE SEAWALL's way (above): each line is its own pool category, its id without st_
(st_hh_01_beach -> hh_01_beach), with ONE take hh_01_beach.a, the line's own words for every voice (data/pilot_pool.json
lines + map, written by tools/sortie/gen_wing_pool_lines.py). The 21 HORDE / THE LINE lines that had a generic stand-in
keep it as the map's alt.

- The Japanese: spoken radio Japanese from each English line, worded for a man or a woman (no わ / のよ / ぜ / かよ), CP's own
  terms kept (HORDE's trench is the 溝 of CP's 採掘溝, DEEP STRIKE's screen CP's 遮蔽網). GPT checked every line (room kurenai-recast-tags) and picked its one v4 tag from the
  scene: orders and contacts [tense] / [calm], quiet beats [grim] / [relieved] / [sad] / [wry] / [gentle] / [nervous] /
  [exhausted]; none loud. v4_say: しでん, わだつみ, くにはら, かみおか, ちょうやく, へいげん, よごれ, いっき, ベータ, ひだり
  (v4 said 左 "sori"), しゃへいもう (v4 said 遮蔽網 "shabii"); a trailing …… ends on 。 in v4_say.
- Recorded: `node tools/voice/wing_pool.mjs record` (then `cache`, then `node tools/voice/pilotgen.mjs bank --voices <keys>
  --fresh line_cl_0,line_hh_0,line_in_0,line_ic_0,line_ic_hit_me,line_lc_0,line_sk_0`). All 62 pool voices with a bank
  (leira, romaco, aki have none and are never drawn) x 82 = 5,084 takes on eleven_v4, stability 0.5. Dry takes and the
  manifest (seed, what was sent, what STT heard) in voice/auditions/wing_pool_2026-12-21/.
- QC: every take word-checked by scribe_v1 (homophones folded: 紫電 / 鷹 / 前期 / β ...; under 0.85, music, a sound such as
  [ため息], or far too long or short is re-rolled, the last try read from all-hiragana tools/voice/wing_pool_kana.json, an
  English "kana" voice's every re-roll): ~207 re-rolls, all 5,084 pass. Level matched to each bank's own lines by the radio
  chain's drive (voxPart wear 0.3-1.8; four loud old v3 banks also +1.3 dB): every voice within 1.8 dB. GPT listen
  (tools/voice/gpt_listen/wing_listen.mjs): 2 per voice plus every take players hear now (45 live lines x 19 v4 voices);
  90 rejects re-rolled; the 13 still at 5-6/10 ("too flat", mostly st_ic_03_kill, a shout then a quiet turn) then took the
  best of 4 new seeds by GPT listen: all 7-9/10 now (st_ic_03_kill 7-8, no tag or wording change needed). Candidates and
  scores: voice/auditions/wing_pool_2026-12-21/_cands/results.json.
- Muted: 43 of the 62 are retired v3-sheet voices, which VoiceMute silences in sorties; their takes are v4 recordings, ready
  if their sheets go v4. 37 of the 82 lines belong to mothballed missions (CULLING OPERATION, DEEP STRIKE, 9 INTERCEPT-only
  lines, HORDE's two laser calls with no caller). Reels (01 tsf_f7, 02 tsf_m2, 03 tsf_f3, 04 tsf_m6):
  deliverables/voice_review/wingvoice_2026-12-21/.

## The wing inside a hive: four lines for each of the 16 voices (2026-12-23)

The Developer: "Record a few lines for each of the pilot voices ... commenting on the vibe of the hive, the stress, paranoia". 64
clips: hive_vibe, hive_paranoia, hive_stress (quiet) and hive_surge (a contact call) for tsf_m1-8 and tsf_f1-8, each voice its
own words in its own character: data/pilot_pool.json lines "hive_vibe.tsf_m1" ..., with "voice" (nobody else records or says it).
- Played by scripts/hive_lines.gd: `HiveLines.say(wingman, "hive_vibe")`, false if that voice has none (every older voice) or the air isn't free.
- Words and tags: GPT's pass (room kurenai-recast-tags), then the long ones cut (most takes are 4-6 s, the longest 6.4 s).
- Recorded: `node tools/voice/wing_pool.mjs record --set hive`, `cache --set hive` (each clip's level matched on its own, within
  1 dB of the voice's bank), `node tools/voice/pilotgen.mjs bank --voices <keys> --fresh line_hive_`. Dry takes and the manifest:
  voice/auditions/hive_lines_2026-12-23/. All pass the STT word check and GPT's listen (`wing_listen.mjs --set hive`, 8-9/10).
- Test: tools/hive_lines_test.tscn (its header has the command).
- 2026-12-25, 32 more: hive_gate (st_hl_02_gate_look: a glance into the Hive's gate) and hive_hear (st_hl_03_hear: the Alpha
  Tank-class chattering in the dark), one each a voice. Both ids had borrowed the convoy escort's false alarm, "Movement, two
  o'clock, the trees!" ("scare"), where there are no trees; "scare" is now the forest convoy's alone. Played by the story ids
  through the pool's map, not by HiveLines. Same recipe, GPT's listen 9/10 on all 32.

## BLACK MARROW (2026-12-25)

The whole mission's words live in tools/sortie/black_marrow_script.py; `python tools/sortie/gen_black_marrow.py` writes them out
(data/radio_lines_marrow.json, the bm_ lines of data/pilot_pool.json and data/briefing_lines.json, the sortie).
- 118 lines: 7 briefing (Kuze, v3), 15 radio (CP and HALBERD-1; four of them on the way down from orbit), 96 pilot lines: bm_rim,
  bm_gate, bm_basin, bm_nursery, bm_core and bm_win for tsf_m1-8 and tsf_f1-8, each voice its own words.
- The script was reviewed by GPT-6.2 Sol, Gemini 4 Neon, Claude Fable 5.2, Kimi K3.1 Pro and Qwen4 Max: about 55 changes.
- Pilots: `node tools/voice/wing_pool.mjs record --set marrow`, `cache --set marrow`, `node tools/voice/pilotgen.mjs bank --voices <keys>
  --fresh line_bm_`. Dry takes: voice/auditions/black_marrow_2026-12-25/. Played by HiveLines.say, from scripts/op_tunnels.gd "words".
- bm_cp_last (CP cut off as the signal goes) is recorded whole and cut by tools/sortie/marrow_cut.py: written cut short, the
  voice misread the last word.
- QC: all pass the word check. GPT's listen passes all but tsf_f5's bm_core (5/10, "too calm"): kept, that voice is a languid senior.
