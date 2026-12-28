# Trailer plan (v4): "Overpowered"

Music: `music-inbox/01 - Overpowered.mp3` (2:25.9, left where it is; the edit reads it in place), then the
title theme `audio/music/neverdieinvain2.mp3` from its 0:16.5 for the title.
Cut list: `tools/trailer/cut_v4.json`. Captures: `tools/trailer/shots_v4.sh`. Output:
`docs/media/trailer_v4/ndiv_trailer_v4.mp4` (1920x1080, 60 fps) + `contact_sheet.jpg`.

## Music map: "Overpowered"

Measured here (onset / RMS / low-band envelopes and a comb-fitted beat grid over 3-134 s, scratch tools; the
plots were checked by eye), cross-checked with Gemini listening to the track with a burned-in clock.

- **Tempo 86.5 BPM** (a half-time feel over 173 BPM hats and double kicks), 4/4. **Beat 0.6936 s, bar 2.7742 s.**
- **Bar lines: 3.261 + n x 2.7742 s** (bar 0 = the first downbeat after the fade-in). The fit is the same
  over the intro (3-45 s) and the drop (75-120 s): a fixed grid, no drift. The cut list writes times as
  `@b<bar>` (fractions for beats: `@b26.25` is bar 26, beat 2).
- Gemini heard "150 BPM, bar 1.6 s" and a drop at 1:15.8. Its section *times* are mostly close; its tempo is
  wrong (the measured grid lines up with every section change below, its 1.6 s bar does not).

| Time | Bar | Section | What's there |
|---|---|---|---|
| 0.0-3.26 | | Fade-in | Drone swelling in |
| 3.26-25.45 | 0-8 | **Build-up** | Low pulse, braams every two bars; steady |
| 25.45-47.65 | 8-16 | **Rising** | A step up at bar 8, another at bar 12 (36.6); the climb to a peak at 45-47.5 |
| 47.65-50.42 | 16-17 | Dip | The peak breaks off (48.5) into a hole |
| 50.42-61.52 | 17-21 | Breakdown | Quiet: pulse and pads, no kick |
| 61.52-72.61 | 21-25 | Build | Kick and bass back, rising to the riser |
| 72.61-75.39 | 25-26 | **Riser + suck-back** | The riser peaks at 73.1, then a two-second downward sweep, energy falling away to 75.1 |
| **75.39** | **26** | **THE DROP** | Full beat, bass. The energy surges from 75.2, the downbeat at 75.39 |
| 75.39-97.58 | 26-34 | Drop, part 1 | Heavy half-time groove |
| 97.58-119.78 | 34-42 | Drop, part 2 | A step up again (bar 34): the densest part |
| **119.78** | **42** | **2:00** | The track itself breaks down here (120-122.4 a hole) |
| 122.4-133.8 | | Last drop | (unused) |
| 133.8-146 | | Tail | Decay to silence |

## Music map: "neverdieinvain2" around 0:17

144 BPM (bar 1.6638 s). 14-16.5 s is the hush before its beat comes in; **the beat lands at 16.64** with
two big kicks (16.637, 16.939), then kicks at 17.28, 17.97, 18.55, 18.98, ... 26.48 (the next big one).
The edit enters at **16.55**: the title art slams in on 16.637, punches on 16.939, 18.982 and 26.48 would be
past the end. Its own swell continues under the title.

## Structure (the Developer's notes, on the bars)

| Edit time | Bars | Section | Picture | Sound |
|---|---|---|---|---|
| 0:00-0:25 | 0-8 | Build-up | the briefing (Kurenai), the carrier (PLACEHOLDERS: hangar deck, elevator rise, the deck), the cockpit start-up with the hands on the switches, the hands on the controls | deck PA, launch control, CP's system check, HQ's orders, AWACS contact, the fleet loading: dense, low |
| 0:25-0:48 | 8-16 | Rising | the carrier lift-off (PLACEHOLDER), the wing into position NOE: chase, long lens, crane, under, top, from the seat | CP's launch clearance, the flight lead's "on me", the fleet opens fire, artillery, AWACS laser warning |
| 0:48-0:50 | 16-17 | The dip | NOE over the herd; a card on the hole | |
| 0:50-1:12 | 17-25 | Faster | the army's line under attack (flyby), Tank-class leaping on 02, a wingman lasered, the 57 mm and AC Type 87 at work, Grappler-class lunging, the Destroyer-class line, the Type-79 drive-by, accelerating from bars to half bars to beats | army barks over gunfire, the wing's callouts, AWACS, CP |
| 1:12-1:15 | 25-26 | The cry | a slow-motion charge; **"DON'T UNDERESTIMATE HUMANS!"** (人類を…なめるなァッ！) ending on the drop | the music ducked under the cry |
| 1:15-2:00 | 26-42 | HARDCORE | beat cuts (0.69 s) and half bars, flashes on the downbeats: brawl, Destroyer ricochets, the bombers' carpet, Laser-class kills from the seat, the sword, 02 eaten | music up front; the radio thick underneath |
| 2:00-2:06 | | The death | the music falls away in ~1.2 s; the cockpit death plays with its own sound; cut to black | the game's sound only, then CP: "...signal lost." |
| 2:06-2:07 | | Black | silence | |
| 2:07-2:18 | | Title | neverdieinvain2 from 0:16.55: the title slams in on its beat, then the real main menu | |

## Carrier placeholders (waiting for the carrier helper's branch)

Four slots in the cut, all `["ph", ...]` pieces in `tools/trailer/cut_v4.json` (a labelled slate, so the
timing is final): replace each with a `["shot", <capture>, in, len, {}]` of the same length when the carrier
scene is merged, and add its captures to `shots_v4.sh`.

| Slot | Edit time | Length | Wanted |
|---|---|---|---|
| CARRIER 1 | @b2 - @b3 (8.81-11.58) | 1 bar | the hangar deck: TSFs on the elevators, crews |
| CARRIER 2 | @b4 - @b5.5 (14.36-18.52) | 1.5 bars | the elevator rise: a TSF coming up onto the deck (low angle) |
| CARRIER 3 | @b6.5 - @b8 (21.29-25.45) | 1.5 bars | the deck: up to 10 TSFs lined up, the deck PA |
| CARRIER 4 | @b8 - @b9 (25.45-28.23) | 1 bar | lift-off: the first TSFs going up off the deck (on the section change) |

## Radio

- **Foreground** (subtitled): the game's own lines (`audio/radio/st_sj_*.wav`: CP's launch clearance, the
  flight lead, the line's commander, the wing's callouts) and the battle cry, with the music dipping under them.
- **Background** (trailer-only: `audio/trailer/radio/bg_*.wav`, script `tools/trailer/radio_bg.json`, recorded
  with `tools/trailer/record.mjs`): 41 lines of mission control (CP), HQ (Col. Kuze), the carrier's deck PA,
  launch control, AWACS ("Hagoromo"), the fleet, the artillery and the army nets, Japanese, in the game's
  tone, rising from procedure to panic. Layered densely, overlapping, panned, low (-13 to -19 dB), ducked under
  the foreground. Gemini QC: every take PASS (the first CP / AWACS takes were all rejected as too slow: re-read
  1.15x faster with the inner pauses squeezed, three takes each, the best kept: the line's `"take"`).
- The captures' own game sound (guns, thrusters, their radio) sits under the music at `game_gain`.

## The battle cry (1:12-1:15)

**The line (the Developer, rounds 2-4):** Japanese only, 人間侮っていけないッ！ ("Ningen anadotte ikenai"),
screamed fast in one breath, no gaps, the end hanging on a torn "aiii" of 0.5-1.5 s (1.5 s max). Voice: Tachibana.
**Timing:** the scream **ends right before the drop**: the take's file starts at **75.39 - 0.08 - voice_end** (voice_end
from `tools/trailer/cry_gaps.py`), so the drop slams in the instant the scream stops. The music dips ~6 dB under it.
Subtitle on screen: DON'T UNDERESTIMATE HUMANITY!

**LOCKED (the Developer, 2026-10-18): `audio/trailer/battlecry_final.wav`** = round 4's hold1.5s_1 (Tachibana, pass B
take 4, trimmed to a 1.55 s hold with a natural fade; Gemini "absolute tonsil-ripping distortion"). Then (the Developer:
"cut the 'ughhh' weird thing at the start") the 0.78 s grunt before にんげん cut off at its natural break (a -69 dB dip),
6 ms fade-in, no click; the speech-to-text now reads 人間… from the first word. The original is
`audio/trailer/battlecry_final_untrimmed.wav` (the 0.22 s-fade version with the grunt).
Then (the Developer: "make the aiii fade out less quickly since it kinda cuts off") the end rebuilt from the raw take
(scratch cry4b_h15_t4, whose vowel ran on to 4.22 s): the grunt cut as before, the vowel untouched for 1.30 s, then the
raw vowel's own continuation decaying exponentially (linear in dB, 0 to -45 dB) over 0.65 s instead of the 0.22 s fade.
The previous file is `audio/trailer/battlecry_final_v1.wav`. Now: file 3.53 s, rush 1.46 s, ai_onset 1.48 s, hold (within
10 dB) 1.42 s, the tail -30 dB at 3.18 s, **-40 dB at 3.29 s**, the last whisper (< -40 dB) to 3.43 s.
**Placement: the file starts at 75.39 - 0.065 - 3.29 = 72.04 s**: the words from 72.04, the held "aiii" from 73.52, the
tail below -30 dB at 75.22, inaudible (-40 dB) at 75.325, the drop at 75.39 (only the sub -40 dB remnant, 0.14 s, runs
under the drop). In cut_v4.json: `{"at": 72.04, "file": "audio/trailer/battlecry_final.wav", "fg": true}` plus a music
duck of ~-6 dB from 72.04 to 75.39.
Preview: `docs/media/trailer_v4/battlecry_final_ondrop.mp3` ("Overpowered" 70-80 s with the cry placed so).

**Carry-over variants (the Developer, latest: "the aii carry over and end naturally as the beat drops, so it persists a
second or two after the beat drop").** The held "aiii" runs THROUGH the drop: the drop lands 0.45-0.6 s into the strong
vowel, then it dies away 1-2 s after. Built with `tools/trailer/cry_tail.py` from the same raw take (grunt cut as
before; no stretching). The raw vowel runs at full power to the raw file's end (the TTS truncates it, 1.96 s of vowel),
so there is no recorded natural decay: the release is an exponential (dB-linear) fade of the vowel's own continuation,
and for the longer tails a small room (decaying-noise reverb) under the release so it blooms off instead of stopping.
The music is not ducked at the drop (a slight dip only before it). Times on the track; "end" = the tail at -40 dB:

| file | build | starts | drop into the hold | -30 dB | -40 dB end (after the drop) | preview |
|---|---|---|---|---|---|---|
| `audio/trailer/battlecry_carry_1.0s.wav` | full 0.9 s, release 0.65 s, dry | **73.46** | 0.45 s | 76.24 | 76.39 (+1.00) | `docs/media/trailer_v4/battlecry_carry_1.0s_ondrop.mp3` |
| `audio/trailer/battlecry_carry_1.5s.wav` | full 1.3 s, release 0.66 s, room 0.12 | **73.46** | 0.45 s | 76.73 | 76.89 (+1.50) | `..._1.5s_ondrop.mp3` |
| `audio/trailer/battlecry_carry_2.0s.wav` | full 1.3 s, release 0.66 s, room 0.30 (RT60 2.4 s) | **73.31** | 0.60 s | 77.07 | 77.41 (+2.02) | `..._2.0s_ondrop.mp3` |

(The words start at the file start; the held "aiii" 1.48 s in.) Cut entry: `{"at": <starts>, "file": <file>, "fg": true}`,
the music dip only from <starts> to 75.39. The earlier "ends before the drop" versions stay: battlecry_final.wav (72.04 s),
battlecry_final_v1.wav, battlecry_final_untrimmed.wav. The Developer picks.

**Natural-ending takes (round 5, the Developer: "you are still cutting off the aiii ... let it end naturally and the
beat rise up with it").** The carry-over tails above were built on a raw take the TTS cut off at full power, so they
are superseded. Re-recorded instead: Tachibana, the fast one-breath line, written and tagged so the last vowel dies on
its own (`tools/trailer/battlecry_v5.json`: e.g. いけなァァァァァァァァァァいぃぃ… with [scream trailing off as breath runs
out] [voice fading]), 104 takes. Gate (`tools/trailer/cry_decay.py`): the file's last 50 ms under -40 dB (no TTS
cut-off), the fall from the scream's -6 dB point to -40 dB in 0.8-2.0 s, no rebound of 8 dB or more (no second
syllable or sob), no gap over 0.12 s in the words: 7 passed (most takes either stopped dead or tacked on a separate
"ぃ…" whimper). The model often screams "aaa" warm-ups before the line: cut at the silent break before 人間 (6 ms fade-in),
as the grunt before. No other processing: no fades, no reverb; each voice ends in its own silence (-53 to -76 dB).
Gemini on the five clean ones (natural ending / rawness / words): 1 = 10 / 9.5 / 9 "dissolves organically into empty
breath", 2 = 9 / 9 / 9, 3 = 8.5 / 8 / 8.5; the one that stopped "with an intentional vocal stop" ranked last.
Placement: the drop lands 0.25 s before the scream leaves its -6 dB peak (still strong), its natural decay rides over
the drop, the music undipped from the drop on (a slight dip only before it):

| file (`audio/trailer/`) | starts | the drop, into the file | the voice dies (-40 dB) | after the drop | preview (`docs/media/trailer_v4/`) |
|---|---|---|---|---|---|
| battlecry_natural_1.wav | **72.22** | 3.17 s | 77.39 | +2.00 s | battlecry_natural_1_ondrop.mp3 |
| battlecry_natural_2.wav | **72.00** | 3.39 s | 76.65 | +1.26 s | battlecry_natural_2_ondrop.mp3 |
| battlecry_natural_3.wav | **72.93** | 2.46 s | 76.92 | +1.53 s | battlecry_natural_3_ondrop.mp3 |

Cut entry: `{"at": <starts>, "file": "audio/trailer/battlecry_natural_N.wav", "fg": true}`, the music dip only from
<starts> to 75.39. The Developer picks.

**Round 6 (the Developer rejected round 5: "voice acting is terrible ... whining about having to get out of bed";
a battle cry yelled at full exertion and volume, the WHOLE line yelled fast): nothing passed.** 160 takes:
- Actors: four new Voice Design voices made for a full-power battle cry (Cry (Officer), (Heroine), (Sergeant), (Valkyrie):
  `tools/trailer/voice_design.mjs`), two library voices (Avani, Itsuki), Tachibana as the control. Writings: the line in
  one run with full-volume tags (no fading tags), each word shouted on its own beat, one katakana run with only
  [shouting] [furious], and eleven_multilingual_v2 (style 1.0) as a different engine.
- Gate (`tools/trailer/cry_power.py`, against the round 4 favourite): the words within 6 dB of the held vowel (yelled, not
  spoken), the words in 0.7-1.7 s, the held vowel at least as dense as the favourite's, no gaps. 26 passed.
- Gemini recalibrated (`tools/trailer/cry_judge_prompt.txt`: every reel opens with REF A = the round 4 favourite as
  "getting there" (~6) and REF B-D = round 5's picks as the Developer's 2-3/10; a pass is 8+ and must beat REF A;
  spoken / slow / whiny scores 3 or less). Its best was 4/10. Every take: "ningen anadotte" spoken in a measured
  cadence, then a scream tacked on. Verdicts and reel keys: `docs/media/trailer_v4/battlecry_round6/`.
- Conclusion: the TTS (v3 and v2) will not yell the whole line at full exertion. Suggested next step: a human
  performance of the line (the Developer or a voice actor, any voice) converted to the chosen voice with ElevenLabs
  speech-to-speech, which keeps the human's exertion and timing; or keep the round 4 favourite (REF A) for now.

Rounds (each with a ranking.txt, Gemini's notes and the reel key):
1. `battlecry_auditions/`: 10 voices x EN / JA x 3, "人類を…なめるな" (superseded: some English, the "humans" flat).
2. `battlecry_auditions_v2/`: JA "Ningen anadotte ikenai", 10 voices x 4 (superseded: too much gap).
3. `battlecry_auditions_v3/`: one breath, gaps squeezed (`pace` [tempo, max_gap] in record.mjs); Tachibana won.
4. `battlecry_auditions_v4/`: Tachibana only, held "ai" at 0.5 / 1.0 / 1.5 s, the throat-tearing tags; long holds shortened
   with a natural fade (`tools/trailer/cry_trim.py`); each take with a `_ondrop.mp3` preview over the music (70-80 s,
   `tools/trailer/cry_preview.py`). **The Developer picks the final take**; it goes in cut_v4.json as the `"cry"` radio
   entry (fg, at = 75.39 - 0.08 - voice_end).

## The death (2:00)

Candidates captured: the Destroyer-class crush from the seat (tr3_crush), the Soldier-class getting into the
cockpit (soldier_in_fp), the laser death (laser_death), the Tank-class breaking in (tank_in_fp). See the cut
list for the one used and why.

## Status (2026-10-18: PAUSED by the Developer)

Done: the music maps above; the camera rig (main.gd `_trailer_cam`, trailer-only args); `capture_v4.sh` /
`shots_v4.sh` / the tr4_* scenes; the v4 mix, placeholders, subtitles and `@b` bar times in `edit.py`
(tested on a short cut); `contact.py`; the 41 background radio lines (all Gemini PASS) and the battle-cry
auditions. Captured and checked (raw .avi, untracked, in the helper's scratch folder): brief, boot, hands,
swordnoe, menu, trchase, trtele, trcrane, trunder, trtop, trfp, noechase, noedolly, noetop, noefp, noecrane,
leapside, lasered, brshld (the rest of the batch was stopped). Usable in-points noted: trtele 0.5-6,
trcrane 0.5-4, trunder 0.3-3, trtop 2-6, trfp 2-6, noechase 3.5-6.5, noedolly 2-6.5, noetop 3.5-6.5,
noefp 4.5-8 (into the herd), noecrane 2.5-6, leapside 1-5, lasered 4.5-7.5, boot 0.3-4.5, swordnoe 2-6,
brief 26-44 (Kurenai at the projector).

Left: lineflyby / lineshld were dull (the flight waits at the beat's start: re-shoot later in the beat or
use lj_hold); capture brlow, brwhip, brtele, livefp, grside, grlow, dlow, dside, dfront, bombs, bombstop,
eaten, captchase, captdolly and the death candidates (crush, soldier, laserdeath, tankin); write
`tools/trailer/cut_v4.json` from the structure above; render; contact sheet; Gemini review and a second pass.

## Re-render

    bash tools/trailer/shots_v4.sh <caps_dir> [shot ...]        # captures (1080p60 Movie Maker, ~3 min each)
    python tools/trailer/edit.py <caps_dir> <work_dir> docs/media/trailer_v4/ndiv_trailer_v4.mp4 --cut tools/trailer/cut_v4.json
    python tools/trailer/contact.py cut docs/media/trailer_v4/ndiv_trailer_v4.mp4 tools/trailer/cut_v4.json docs/media/trailer_v4/contact_sheet.jpg
    node tools/trailer/record.mjs tools/trailer/radio_bg.json audio/trailer/radio [--force id ...]   # the background radio
