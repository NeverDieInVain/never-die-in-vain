# Trailer plan (v12): no swarm before the drop, the laser death exploding, the scream on the drop, the spin

The Developer on v11 (2026-10-25: "trailer, very kino now, few fixes"). Shot list: `docs/trailer_shotlist_v12.md`; cut list
`tools/trailer/cut_v12.json` (built by `tools/trailer/build_cut_v12.py` from cut_v11.json); master
`builds/trailer/ndiv_trailer_v12.mp4` (main checkout, untracked). v11's beat grid, length (2:19.83), the radio, the 3 s
of digital silence, NDIV-2 and the title are kept.

## The notes and what v12 does

1. **0:43, "save that stuff for after the beat drop. Flying is fine, just let the tension build first."** No BETA herd
   on screen before the drop (1:15.39). Swapped for flying over real ground with no BETA (new captures of v9's
   `tr9_kita_transit` / `tr9_asa_transit`): 0:42.10 kitalow (low under the wing), 0:44.87 kitatop (top-down over the
   paddies), 1:02.90 kitafp (from the seat, the wing ahead), 1:04.30 asashld (over the Royal Guard's shoulder), 1:09.85
   kitatele (long lens), 1:11.23 asalow (low under the Royal Guard; "Here they come!" now plays over it, moved from 1:09.9
   to 1:07.8 so it's done before the scream). The herd shots moved after the drop, in place of repeats (re-shot with the
   current assets): 1:26.14 loneside (half beat, was flipchase), 1:34.12 noefp (was bntfp), 1:39.66 noechase (was
   flipchase), 1:42.44 noetop (was fliptop), 1:46.60 ddtown (was guns4fp's second use). Left before the drop, by
   design: the Laser-class's beams (0:47.65, 1:08.45: the dread, no herd in frame) and the Heavy Laser-class's beam on
   the ship (1:01.52).
2. **0:49, "shouldn't the TSF explode here".** The game does blow it up: `Wingman.lasered()` -> 0.35 s later
   `Game.bombing.explosion(pos + 6 m, 0.6)` round the machine, then `_die("LASER STRIKE")`: the burning hulk falls
   (nose down, trailing fire) and a 0.7 explosion when it hits the ground. v11's chase camera sat 55 m behind 02, inside
   the 24-96 m fireball, so it read as an orange screen wash with the machine intact in it. Re-shot from the side,
   80 m out (lasedx2 @ 10.10, 0:47.65): the beam at 0:47.95, the fireball bursting round the machine at 0:48.25, the
   blackened hulk falling out of it trailing fire and smoke, 01 lased behind it at 0:50.25.
   **Game note (not changed: a game fix):** the TSF laser death is weak as a death. The machine is not torn apart (it
   stays whole, darkened, `MechModel.wreck`), and the 0.6 fireball is the same one a lost part gets; the strongest
   in-game TSF destruction is the self-destruct's `LastResort.blast` (explosion 1.0 + `TsfDebris.on_blast`, the
   machine broken up). Suggest the laser kill use the breakup (a smaller `TsfDebris` version) or a bigger cook-off.
3. **The drop: "ALL UNITS, OPEN FIIIIRE", the best voice, a throat-ripping scream.** Screamed in **Japanese**, as every
   radio line in the game and the trailer is (the first v12 render had it in English: the Developer caught it),
   subtitled "ALL UNITS — OPEN FIIIIRE!": 全機、撃てぇぇぇーーっ！ ("zenki, uteeee!"). See "The scream" below. The held
   vowel starts exactly on the drop (1:15.39): the file starts at 1:14.05 (75.39 - its onset 1.34 s), "zenki, u-" over
   the last beats of the comms screen (ACE's face moved last, yelling, as he screams), "-teeee" through the drop and
   ringing on after it. The mix (v8's rules: the radio inside the music, the speech band just over it): the scream is
   pushed +7 dB with the build dipped 5 dB under its words (to the drop, not after: the drop hits at full); the RADIO
   line in the render log is in "Measured" below.
4. **Re-recorded with the new assets** (master merged first: infantry v2 39f4019b was already in; the same commands,
   names and in-points, the v12 captures folder first on edit.py's path): infantry v2 (Type 88 helmets, camouflage) in
   the trench (0:18.52 ljtrenchguns) and the howitzer crew (0:53.20 allyhow); the k89 exteriors from v6's captures
   (2026-10-21: before the back door split, the belly doors and the climbing legs): weavelow (1:25.79, 1:55.62),
   bladeside (1:20.25, 1:47.99), lineshld (1:34.81), bladeace (1:36.89), brguard (1:41.05), ringlow (1:43.13), dfront
   (1:48.68), bladeorder (1:50.77), ringorbit (1:53.53); the herd shots moved after the drop (above) too. Civilians v2
   and vehicles v2 were already current in v9/v10's captures (2026-10-24, after both merged). The Hive monument and the
   tunnels: no shot in the trailer shows them.
   **The sea shots, re-shot last** with the water upgrade (master a1c63605 merged, imported twice, `SEA=1 bash
   tools/trailer/shots_v12.sh`, the same commands, names and in-points as their versions): fleet (0:03.26, 0:21.29,
   0:55.97), cardeck (0:11.58), minquay (0:14.36), carlift (0:28.23), carchase (0:31.00), fleetbar (0:54.58), minhl3
   (1:01.52: the beam still hits the ship at the same moment), ddtown (1:46.60).
5. **"Showcase a 360 sword spin with dual swords."** The game's own move: an AI pilot with a Type-79 in each hand spins
   a full 360 low, both blades cutting round (`MeleeAI._spin`: the "arc" act over `PilotMech.SPIN_T` 1 s), when three or
   more small BETA are within 15 m and it's fighting on foot. New scene `tr12_spin` (scenes_v12.py): an ACE ringed by
   held Tank-class, a held Grappler-class 22 m off as its foe, fours of live Tank-class arriving. The AI's choice is
   random (it often boosts or goes NOE out of a crowd instead: `MeleeAI._sensible`), so it took several tries
   (`--meleelog` shows the "arc" cuts); the kept one (spinorbit try 1) spins at 3.9-4.9 s, the camera orbiting: in the
   cut at 1:52.15 for two beats (it replaced flipsh + gunfp), the blades sweeping round through the Tank-class.
   From the seat (Q+E with both swords out: two turns) was tried (spinfp): the view clipped into the hull mid-spin, so
   v8's swordfp (dual cuts and the double spin, 1:27.18) stays the seat's version.
6. **The Fort-class death: "try fading out the overpowered soundtrack less (but I may change mind)".** v11 faded
   Overpowered out completely over 2.6 s, gone at 1:59.84 before the hit. v12: the same fade starts at 1:57.24 but only
   down to -7 dB (`edit.py`'s new music `floor` / `fadeat`), held under the stinger and the held cockpit death, and cut
   with the picture at the hard cut (2:01.89); the 3 s of digital silence and NDIV-2 unchanged.
   **Alternate:** `builds/trailer/ndiv_trailer_v12_fortmix_v11.mp4`: v12 with v11's fade-out
   (`cut_v12_fortv11.json`, `build_cut_v12.py --fortmix v11`); otherwise identical.

## Measured (the delivered file)

-14.1 LUFS integrated, -3.9 dBTP true peak (after AAC); 139.833 s, as v11. The scream (RADIO line): -0.2 dB against the
music broadband, +7.7 dB in the 1-4 kHz band (the story lines -4.5 to -6.5 / -1.6 to +1.7): about 5 dB further forward
than any other line. A speech-to-text of the whole mix (language auto-detected): Japanese (probability 1), no English
word in it; it reads the scream as 全機撃て！. Under the held Fort-class death (1:59.6-2:01.8)
the master is 0.9 dB louder than v11's (the music at -7 dB under the game's own impact and alarms).

## The scream

**Japanese (what's in the cut).** `scream_v12_build.py` -> `scream_v12_ja.json` / `scream_v12_ja2.json`, recorded with
`record.mjs` as the game's Japanese lines are (eleven_v3, Japanese text, language ja, stability 0, the clean chain);
37 generations in all:
- JA round 1 (14): 全機、撃てぇぇぇーーっ！ by Ace (5) and 全機、射撃開始ーーっ！ by Ace (3), the first line also by Col. Kuze
  (3) and the Nakamura Line's officer, Army (Ryusei) (3), with "screaming" tags: nearly every take screamed an "aaah"
  straight into the line (no break to cut it at), and the speech-to-text heard 全機 as チェンジ / 天智 / 電気.
- JA round 2 (23): lighter tags (`[shouting at full force] [commanding]` or `[shouting] [furious] [battle cry]`), the
  line also written in kana (ぜんきっ！ うてぇぇぇぇーーっ！) so "zenki" is said plainly before the vowel tears: Ace 6 + 6
  (kanji / kana) + 3 (射撃開始), Kuze 4, the Nakamura officer 4.

QC: `scream_stt.mjs --ja` (speech-to-text in Japanese: 全機 + 撃て / 射撃開始 after at most a warm-up yell: 5 takes read
exactly so, all of them round 2's kana writing); `scream_trim.py --ja-loose --break-db=-15` (the verb exact, a misheard
stand-in for the screamed 全機 allowed, the warm-up cut at a break down to -15 dB with a 25 ms fade-in: 19 kept, two with a
plainly wrong word dropped by hand); `scream_judge.mjs --ja` (Gemini, one take each, the words checked: "zenji" /
"tenji" takes scored 1); then the best eight in two reels, in two orders.

**Used: Ace ("Ace (Designed)"), the kana writing, take 6** (`[shouting at full force] [commanding] ぜんきっ！
うてぇぇぇぇーーっ！`): `audio/trailer/radio/scream_v12_ja_ace.wav` (3.11 s: "zenki, u-" 0-1.34 s, the held "-teeee" from
1.34 s for 1.24 s, its own tail after). Speech-to-text: 全機撃てー！. Gemini: 4/10 alone, 9 and 7.5 in the two reels, the
words right in both ("thunderous diaphragm support, terrifying guttural fury").

**Alternates** (`builds/trailer/v12_scream/`, each with an `_ondrop.mp3`: Overpowered 70-80 s, the vowel on the drop):
- B `scream_ja_B_ace_ute_k1.wav`: Ace, kana, take 1 (STT 全機撃て; 5/10 alone, 7 and 9 in the reels; onset 1.22 s);
- C `scream_ja_C_ace_ute_k3.wav`: Ace, kana, take 3 (5/10 alone, 6 and 8; onset 1.20 s);
- D `scream_ja_D_ace_shageki_kaishi_s1.wav`: the other line, 全機、射撃開始ーーっ！, Ace (4/10 alone, 2 and 6 in the reels:
  its "zenki" smears; onset 1.94 s);
- E `scream_ja_E_nakamura_officer_ute_k1.wav`: the Nakamura Line's officer (STT 全機撃てー; 5/10 alone, 4 in both reels;
  onset 1.35 s). Col. Kuze's best scored lower.

To swap one in: copy it under audio/trailer/radio/ and `python tools/trailer/build_cut_v12.py --scream <wav> --onset <s>`.
No take reached a real 9/10 alone: the TTS keeps a performed polish (v4's note: a human take through speech-to-speech is
still the way to a really torn voice).

**English (superseded).** The first v12 render screamed it in English, "ALL UNITS, OPEN FIRE!" (scream_v12.json /
scream_v12b.json: 12 voices, 204 takes; Ace won there too). Those files moved to
`builds/trailer/v12_scream/english_superseded/`.

**Nothing else in English:** every foreground and background radio line is Japanese (the game's own lines and v4's
trailer radio), and the captures run with the game's radio bus muted. A speech-to-text of the whole v12 mix, language
auto-detected, is in "Measured" above.

## Tooling added in v12

- `build_cut_v12.py` (`--fortmix v11`, `--scream`, `--onset`, `--scream-gain`, `--out`), `shots_v12.sh` (`SEA=1`: only
  the sea shots), `scenes_v12.py` (tr12_spin).
- `scream_v12_build.py`, `scream_stt.mjs` (`--ja`), `scream_trim.py` (`--ja`, `--ja-loose`, `--break-db=`), `scream_judge.mjs` (`--ja`).
- `edit.py`: a music piece's `floor` (dB) and `fadeat` (s): fade down to a level and hold, instead of out.

## Re-render

    bash tools/trailer/shots_v12.sh <v12_caps> [shot ...]          (run a copy; SEA=1 for the sea shots)
    python tools/trailer/build_cut_v12.py ; python tools/trailer/build_cut_v12.py --fortmix v11
    python tools/trailer/edit.py "<v12_caps>;<v11_caps>;<v10_caps>;<v9_caps>;<v8_caps>;<v6_caps>;<v5_caps>" <work_dir> builds/trailer/ndiv_trailer_v12.mp4 --cut tools/trailer/cut_v12.json
    python tools/trailer/edit.py (same) builds/trailer/ndiv_trailer_v12_fortmix_v11.mp4 --cut tools/trailer/cut_v12_fortv11.json
    python tools/trailer/contact.py cut builds/trailer/ndiv_trailer_v12.mp4 tools/trailer/cut_v12.json builds/trailer/contact_sheet_v12.jpg 8

(Windows-style paths, `C:/...`, in edit.py's search list: a `/c/...` path doesn't exist for Windows Python, so every
capture falls through to the first folder.)
