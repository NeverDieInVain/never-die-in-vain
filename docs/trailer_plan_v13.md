# Trailer plan (v13): a female cry on the drop, the new laser kill, the hard dash, a real 360, the new title art

v12 (`docs/trailer_plan_v12.md`) with the Developer's notes on it. Master merged first (the new laser kill, the hard
dash, the water, the swarm fixes, the new title art 8ba8fb71), imported twice. Cut list `tools/trailer/cut_v13.json`
(`tools/trailer/build_cut_v13.py`, from cut_v12.json); captures `tools/trailer/shots_v13.sh` (scenes
`tools/trailer/scenes_v13.py`); master `builds/trailer/ndiv_trailer_v13.mp4`, alternate
`builds/trailer/ndiv_trailer_v13_fortmix_v11.mp4` (v11's fade-out under the Fort-class death). Grid, length (2:19.83),
the radio, the silence and the title's timing as v12.

## The notes and what v13 does

1. **The drop's cry, a FEMALE voice, as aggressive.** 全機、撃てぇぇぇーーっ！, subtitled "ALL UNITS — OPEN FIIIIRE!",
   eleven_v3, Japanese, language ja. Auditioned: Capt. Kurenai (Matilda), 1st Lt. Tachibana (Tachibana (Designed)),
   Kagari (Bella), Tsukikage (Jessica), Hayabusa (Laura) (`scream_v12_build.py` -> `scream_v13_ja.json`: two writings x 3
   takes each, 30; `scream_v13b_ja.json`: fiercer writings for four of them, 24). QC as v12's Japanese round: speech-to-text
   in Japanese, the trim, Gemini one take each, then the best eight in two reels in two orders.
   **Used: Hayabusa (Zero-3), the "f" writing take 1** (`[shouting at full force] [furious] [voice cracking]
   ぜんきっ！ うてぇぇぇぇぇーーーっ！`): `audio/trailer/radio/scream_v13_hayabusa.wav`. Speech-to-text 全機撃てー！;
   Gemini 9.5 and 8.5 in the two reels ("unhinged, throat-tearing", "absolute throat-shredding"), 3/10 alone (a pitch
   warble on the long hold). The file starts at 1:13.97, the held vowel from the drop (1:15.39), 2.45 s of it riding over
   the drop. Her portrait (HAYABUSA, yelling) is the last face on the comms screen; the screen's order otherwise v11's.
   Mixed as v12's (+7 dB, the build dipped 5 dB under the words to the drop).
   **Alternates** (`builds/trailer/v13_scream/`, each with an `_ondrop.mp3`): B Tachibana "k" take 2 (8 and 9 in the
   reels; onset 0.85 s), C Tachibana "s" take 3 (7 and 7.5; 6/10 alone, the best single score; onset 1.00 s), D Tachibana
   "s" take 2 (7.5 and 6; onset 1.10 s). Swap: `build_cut_v13.py --scream <wav> --onset <s> --speaker "1LT. TACHIBANA"`.
   Kurenai, Kagari and Tsukikage scored lowest ("clean anime heroine bark", 全機 misheard).
2. **0:47.65, 02's laser death with the new laser kill** (`scripts/laser_kill.gd`). Re-shot from v12's two side angles
   with `--lk=blast` and `--lk=burn`, `--lk-spot=cockpit` (lkblast, lkblast2, lkburn, lkburn2). The BLAST from 45 m
   (lkblast2 @ 10.0) reads best: the beam punching through the cockpit, then the machine torn apart in the fireball,
   its pieces flying (LASERKILL: 28 pieces), the hulk's halves falling burning; 01 lased behind it at the end. The burn
   (the fireball out of the hole and the machine falling whole, on fire) read as v12 did.
3. **The hard dash** (`docs/hard_dash.md`), after the drop at 1:31.34 for two beats (in place of the repeats flipsh +
   gunfp): an ACE with two Type-79s (`tr13_dash`: its foe a held Grappler-class ~120 m off, so `Wingman._hd_think`'s
   lunge dashes it in): the skim low over the field throwing up a wall of dust, the retro plant and the skid into the
   Grappler-class, the blades up as it arrives (dashside @ 9.7: the dash 9.0-10.0, the plant 10.0-10.8, the cut 11.0).
   (Its third dash in the capture crashed into a Grappler-class and burned: not used.)
4. **The 360 at 1:52, re-shot as a real one.** v12's was the MELEE AI's spin and read as a forward cut. Now the player's
   own Q+E with both swords out (`tr13_spin`: the dojo's TYPE-79 SPIN ring of held Tank and Soldier-class, `hand_sword:
   both`; `PilotMech.start_spin` goes round twice in SPIN_T), filmed from outside on a world-fixed orbit (spin360 @ 1.75:
   two full turns 1.8-3.1 s, checked frame by frame: back, side, front, back, side, front, back; both blades out, the ring
   cut down). A `--trcam=me:...` camera used to hide your own machine; the new trailer-only flag `--trshowme`
   (main.gd) keeps it drawn.
5. **The new title art** (`assets/ui/title_bg.png`, master 8ba8fb71: the sky poster, the cast group at the bottom,
   NEVER DIE IN VAIN painted in as in the game): the end title (`titleseq`) reads it, now shown whole at rest
   (`edit.py`'s new titleseq `art_scale` 1.0; v3-v12 framed the middle 83 %, which cut off the cast at the bottom);
   its timing, its hits and the 3 s of silence before it unchanged.

## Tooling added in v13

- `build_cut_v13.py` (`--fortmix v11`, `--scream`, `--onset`, `--speaker`, `--scream-gain`, `--out`), `shots_v13.sh`,
  `scenes_v13.py` (tr13_spin, tr13_dash), `scream_v12_build.py`'s v13 sections (scream_v13_ja.json, scream_v13b_ja.json).
- `edit.py`: titleseq `art_scale` (1.0: the whole title art).
- `scripts/main.gd`: `--trshowme` (trailer-only capture flag: a `--trcam=me` camera shows your machine).

## Re-render

    bash tools/trailer/shots_v13.sh <v13_caps> [shot ...]          (run a copy)
    python tools/trailer/build_cut_v12.py ; python tools/trailer/build_cut_v12.py --fortmix v11
    python tools/trailer/build_cut_v13.py ; python tools/trailer/build_cut_v13.py --fortmix v11
    python tools/trailer/edit.py "<v13_caps>;<v12_caps>;<v11_caps>;<v10_caps>;<v9_caps>;<v8_caps>;<v6_caps>;<v5_caps>" <work_dir> builds/trailer/ndiv_trailer_v13.mp4 --cut tools/trailer/cut_v13.json
    python tools/trailer/edit.py (same) builds/trailer/ndiv_trailer_v13_fortmix_v11.mp4 --cut tools/trailer/cut_v13_fortv11.json
