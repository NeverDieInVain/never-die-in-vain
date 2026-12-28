# Voice consistency (2026-10-20)

The Developer: a voice may do several performances, but each stays on ONE character. "Deep Jessica should never slip into high-pitched Jessica on the same character." Extreme performances (screams, agony) get more leeway.

## The sheets: `data/voice_sheets.json`
There is one sheet per character, and it is the single source of truth for that character's voice.

**Sheet ids:**
- the radio speaker ids (`KU`, `02`, `S1`, `AR1` ...);
- the player's voices (`ME_bright` ... `ME_deep`) and Kirishima's persona (`ME_h4`);
- `pool:<key>`, one for each generated-pilot pool voice.

**Fields:**
- `voice` and `speakers`: the ElevenLabs voice and the radio ids it speaks for.
- `settings`:
  - `model` is eleven_v3 and `similarity_boost` is 0.7.
  - `stability_default` is used when a line sets none.
  - `stability` holds a `[min, max]` band for each tier. A line's own stability is clamped into it, and every shipped line is already inside.
- `descriptor`: v3 tags put in front of every line. It is set only where a test showed it helps (see Descriptors below).
- `exclusive`: the voice is never in the generated-pilot pool (CP, KU, HQ, S1, S8, the player's voices, `ME_h4`).
- `refs`: the 3-11 reference clips.
- `fingerprint`: computed from the refs.
- `leeway` (optional): `{f0: extra st, sim: lower floor}`, to loosen one sheet.

**One voice, several characters.** Each character gets its own sheet and print. For example, Army (Ryusei) has five: AR1, LN, GU, AW and pool:ryusei.

**Generated pilots.**
- A pilot's sheet is its pool voice's sheet. Every pilot with that voice speaks from the same bank, so a pool entry means one voice plus ONE performance.
- The roster's `voice` key already pins the sheet, so the game needs no new field.
- **A second performance of a voice** needs a second pool entry: the same `name` with a new `key`. Give it its own sheet and descriptor, then record its own bank with `pilotgen.mjs record --voices <newkey>`.

## The registry: `node tools/voice/voice_registry.mjs check | sync | assign`
The game and the older tools still read voices from these fields, which mirror the sheets:
- in `radio_lines.json`: `speakers.*.voice`, `callsigns.voices`, `callsigns.persona_voices` and `callsigns.voice_settings`;
- in `pilot_pool.json`: `voices[].name`.

**`check` fails when:**
- a mirror differs from its sheet;
- a speaker has no sheet;
- a `reserved_voices` voice (Daisuke, Kano) is back in the pool, or has no exclusive sheet;
- an exclusive voice is ACTIVE in the pool. A retired entry is only a warning, because living pilots keep their voice.

**`sync`** writes the sheets into the mirrors.

**`assign <sheet> <voice>`** recasts a character: it clears the refs and the print. Then re-record and run `voiceprint.py build <sheet> --repick`.

## The fingerprint: `tools/voice/voiceprint.py`
It runs in its own venv, always with `-I`. Models are stored in `%LOCALAPPDATA%\ndiv_voiceprint\models` (`VOICEPRINT_HOME`, `VOICEPRINT_PY`). The feature cache is `.voiceprint_cache/` (gitignored). To set the venv up:
```
python -m venv "%LOCALAPPDATA%\ndiv_voiceprint\venv"
<venv>\Scripts\python.exe -m pip install torch torchaudio --index-url https://download.pytorch.org/whl/cpu
<venv>\Scripts\python.exe -m pip install numpy scipy speechbrain
```
Run `build`, `train` and `calibrate` after a large batch of new takes, then `audit`.

**Dry takes are not kept.** `lines.mjs` and `pilotgen` write only the processed take. So prints are built from the shipped, processed clips, one per domain: `radio`, `clean` (briefings and dry lines) and `pa`. Each new take is checked as it ships, after the same chain.

**Pitch.**
- Clips are converted to 16 kHz and band-passed to 300-3400 Hz, so radio clips, dry clips and the 8 kHz pilot banks compare alike.
- F0 comes from a harmonic comb: per frame, the sum of the whitened log spectrum at k·f0, minus the sum at (k+½)·f0. Voiced frames are those whose autocorrelation repeats at the chosen period.
- Autocorrelation and pYIN alone fail here. The radio chain's 480 Hz high-pass and its clipping remove a man's fundamental, and both lock onto a 600-900 Hz formant. The comb is within 0.3 st of full-band pYIN on clean briefings.
- The print stores:
  - the median F0 and the 10-90 % range;
  - `f0_calm`, the refs brought to a calm read;
  - `tiers`, the median offset and spread of the character's accepted takes for each tier.

**Identity.**
- The embedding is speechbrain's ECAPA (VoxCeleb), passed through an LDA trained on the accepted takes with the voice as the class (`tools/voice/voiceprint_lda.npz`).
- On held-out takes it names the right one of 67 voices 79 % of the time for calm lines (resemblyzer managed 45 % of 30).
- The score is the similarity to the character's print minus the best similarity to any other voice's print. This cohort-normalised score lets through about 4 times fewer other voices than the raw similarity, at the same false-positive rate.

**Refs.** The 3-11 most central accepted calm and urgent full lines are picked automatically. Edit `refs` by hand to pin others.

## The drift check: every generation path
**Where it runs.** `tools/voice/voice_sheet.mjs keepConsistent` wraps every generation tool:
- `lines.mjs`;
- `callsigns.mjs` (clips and bodies, judged on the whole carrier);
- `pilotgen.mjs` (every carrier, against sheet `pool:<key>`);
- `bark.mjs`;
- `line.mjs` and `briefing.mjs`;
- `pa.mjs` and `onetake.mjs`.

**What it checks.** Each take is checked after it is generated and before Gemini QC:
1. **Pitch.** The take's median F0 must sit in the character's band for the tier. With 15 or more accepted takes at that tier, the band is centred on their median, ± max(min width, k × their spread). Otherwise it is `f0_calm` + the cast's tier offset, with fixed widths.
2. **Identity.** The cohort score must be at or above the tier's floor.
3. **Sibling slip** (calm and urgent only). A take clearly nearer another performance of the same voice fails. "Clearly" means: the two centres are at least 3 st apart, and the take is nearer the sibling's centre by a third of that gap.
   - Only between two PERFORMANCES: the two sheets' calm prints must also be 3+ st apart (as `calibrate` counts siblings). Hayabusa and the Laura pool are one performance (calm prints 0.1 st apart); their urgent centres differ only by line mix, so before 2026-10-20 every urgent Hayabusa take above ~265 Hz failed as "nearer pool:laura".

**Re-rolls.**
- A take that fails is re-rolled with a fresh salt (`~d<k>` on the seed source), up to `tiers.max_attempts` times (4).
- ElevenLabs v3 does not repeat itself exactly for the same seed, so re-rolls vary run to run.
- If no attempt passes, the least-bad take is kept and flagged in `sound-inbox/voice_drift/flags.json`. `lines_qc`, `clip_qc` and `pilotgen_qc` print these as `DRIFT` and put them on the REDO list.
- Every score is logged to `sound-inbox/voice_drift/log.jsonl`.
- `VOICE_DRIFT=off` skips the check. `VOICE_DRIFT=strict` fails if the venv is missing.

**Tiers.** The tier comes from the line's v3 tags (`tiers.words`), in order calm < urgent < shout < scream. Screams, agony, sobbing and voice-breaking lines count as scream. Callsign carriers are calm, shout or scream.

**Thresholds.** These are the current values from `calibrate`, fitted on half of the accepted clips:

| tier | min width ± st | k (spreads) | fallback band st | identity floor |
|---|---|---|---|---|
| calm | 2.0 | 4.06 | -5.6 / +10.7 | -0.15 |
| urgent | 3.0 | 4.06 | -7.0 / +13.8 | -0.18 |
| shout | 4.0 | 4.06 | -8.1 / +13.8 | -0.26 |
| scream | 6.0 | 4.5 | -12.0 / +13.8 | -0.36 |

Short clips (names and callsigns under a second) get +1.5 st of pitch leeway and an identity floor 0.09 lower.

## How well it works (`calibrate`, on the held-out half)
- **False positives on accepted full lines: 2.6 %** (148 of 5,802), so about 1 good take in 40 costs a re-roll. Short clips: 0.8 %. Everything shipped: 1.1 %. At quantile 0.995 instead of 0.99 the held-out rate is 1.5 %, but more slips get through.
- **Another voice:** the voice nearest in pitch is accepted 28 % of the time, a random other voice 14 %.
- **Another performance of the same voice:** accepted 69 % of the time when the two are 3-5 st apart, and 50 % at 5-8 st. The cast's same-voice performances are all within 8 st of each other.
  - The check catches clear slips, such as Morishita taking the generated pilots' lower Kurea register.
  - It cannot separate two performances that overlap in pitch.

## Audit: `voiceprint.py audit`
The audit writes `docs/voice_audit.md` and `docs/voice_audit.csv` (the outliers, worst first). It checks every shipped clip against its sheet: audio/radio, the bodies, the callsign clips, briefings, PA and every pilot-bank clip. The army-net clips are left out because they are the radio takes again. The audit never re-records anything.

## Descriptors (`node tools/voice/descriptor_test.mjs <sheet> "<tags>"`)
The test records the same lines with and without the descriptor, on the same seeds, and scores them against the sheet. A descriptor goes on a sheet only if it tightens the pitch or raises the pass rate. The result is noted in the sheet's `descriptor_test`.
- **02 Tsukikage (Jessica), `[low voice]`: kept.**
  - 12/12 takes passed against 10/12 without it, the pitch spread fell from 6.0 to 4.4 st, and identity rose from 0.039 to 0.064.
  - Without it, `st_rf_02_bus` came out as high-pitched Jessica (370-430 Hz) in every take.
- **S2 Morishita (Kurea), `[high-pitched voice] [young girl]`: not kept.** It passed 9/12 against 10/12 without it, with a wider spread, and `st_s2_nogood` still slipped.
- **Every other sheet: none yet.**
## Leeway set by hand
- **AO Armour: `{f0: 3.5}`** (2026-10-20). His print comes from shouts only, and the cast's calm-to-shout offset (+7.5 st) is about half this deep voice's real gap (the PapaJi pool: +14.5 st). So his calm band sat ~3 st too high, and every calm take (86-95 Hz, identity +0.10) failed.

## Revert archive: `tools/voice/revert_voice.py`
The 2026-10-20 re-record of the audit outliers kept every replaced take in `archive/voice_revert_2026-10-20/` (committed, with its own `.gdignore`), under the same relative path. A pilot-bank clip is kept as its own 8 kHz 8-bit wav (`audio/pilots/<voice>/<clip>.wav`). `manifest.csv` there lists the old and new voiceprint scores and the new take's salt.
- `python tools/voice/revert_voice.py revert radio/st_s1_grappler`: one line (an audit key, or a path; a bank clip is `audio/pilots/<voice>.wav#<clip>`).
- `... revert --sheet 03`: one character. `... revert --all`: everything. `--dry-run` only lists.
- A revert first moves the take it replaces to `archive/.../_replaced/` (not committed). Re-import in Godot afterwards (`--import`, twice).
- `backup` archives the current takes before a re-record (an already-archived clip keeps its ORIGINAL take); `scores` fills the new scores in after an audit.
