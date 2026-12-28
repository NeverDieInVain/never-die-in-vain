# Trailer plan (v8): the radio inside the music, a calmer build, a beat-cut action montage

The Developer's notes on v7 (2026-10-23, "pretty good so far"). Shot list: `docs/trailer_shotlist_v8.md` (also
`deliverables/trailer_v8/shotlist_v8.md`); contact sheet `deliverables/trailer_v8/contact_sheet_v8.jpg`; cut list
`tools/trailer/cut_v8.json`; master `builds/trailer/ndiv_trailer_v8.mp4` (main checkout, untracked).

## The notes and what v8 does

- **"Radio barks more prominent over the soundtrack, e.g. at 9 seconds"**: the music dominates, still no ducking. fg_gain
  +4 -> -3 dB, fg_eq down to a high-pass (160 Hz) and +2.5 dB at 3 kHz (v7: +1.5 @ 1.2k, +5 @ 3k, +2 shelf), the 0:09
  "Dinner's on me" line -1 -> -6 dB, the lasers call and the sergeant -3 / -5, the launch / wire lines -2 / -4, bg_gain
  -1 -> -3. edit.py now prints a RADIO line per take (its RMS against the music's over it, broadband and in the 1-4 kHz
  speech band). v7 -> v8, voice minus music: 0:09 +7.6 -> -5.6 dB (speech band +13.9 -> -0.2); every story line now
  -4.4 to -6.5 dB broadband, -1.1 to +2.7 dB in the speech band (v7 +8.6 to +13.9): inside the track, just intelligible,
  the subtitles carrying the words. The chatter sits 9.6-14 dB under the music in the speech band.
- **"Silly bobbing tank man at 20 seconds"**: allies @ 3.0 (the tank column) out; refbus (the buses rolling out) in.
  The second tank shot (allies @ 48.6) and the tank firing into the charge (allymbt) are gone too.
- **"26 s turns on screen straight into too much action"**: the start-up (boot) runs 22.68-28.23 in one shot: the
  system check, then the HUD comes up on a quiet field and holds a bar (WEAPONS HOLD, nothing moving) while the
  music builds; the hands-with-the-herd shot is out, the lift-off follows without its white flash.
- **Artillery and rockets earlier**: the rocket launcher, the howitzers, the battleship broadside and the fleet's shells
  on the beach play 0:50.42-0:57.36, the breakdown after "Laser-class! All units, get down!" (the opening barrage); the
  fleet's fire / salvo chatter follows them there.
- **"After the beat drop far more rapid cuts" / "ultra high speed TSF manoeuvres and fighting"**: 1:15.39-1:55.62 is
  58 shots, one beat (0.69 s) each, two beats for a few key moments, half-beat bursts at phrase ends; mostly new:
  - the wing's NOE **burn-and-turns** over the herd: each TSF whips round 180 at the rotation burn's rate and flies on
    backwards firing into the herd, then spins (flipchase / flipfront / flipside / fliptop; flipsh: Shiden Flight in
    UN BLUE) - the debug scenes' new `wflip` / `wspin` triggers;
  - **from the seat** (bntfp): real Q+D and A+E chords (pivots), a Q+E spin, D+E / A+Q hard banked rolls that go
    inverted, Alt jinks, the boost in stretches and the guns firing throughout;
  - the **sword frenzy**: an ACE with a Type-79 in each hand in a live pack of Soldier, Tank and Grappler-class (frzwhip,
    frzshld; frzlow / frzside in RED ACE), and from the seat (swordfp: dual cuts and the double spin);
  - a **Destroyer-class charge** dodged (ddfp from the seat, ddside an ACE hopping out of it, ddchase the line charging
    past), both rifles firing **on the boost** (gunfp), ACE pilots brawling (aceshld);
  - cut with v6's best (the weave, the ring, the Fort-class, the line, the blades, the squads in their liveries).
- **Kept**: the death from the seat, the hard cut, 3 s of true silence, NDIV-2 with NEVER / DIE / IN / VAIN on black,
  the key art, no "Signal lost", the Ace portrait, -14 LUFS, true peak under -1 dBTP, the picture / audio encoded apart.

## Structure

| Time | Section |
|---|---|
| 0:00-0:22.7 | Card, the fleet, briefing, lounge, carrier, refugees, trench, the buses rolling out, the fleet |
| 0:22.7-0:28.2 | The start-up: system check, the HUD comes up on a quiet field and holds |
| 0:28.2-0:50.4 | Lift-off, off the deck, the bombers, NOE to the herd, "Laser-class! Get down!" |
| 0:50.4-0:57.4 | The opening barrage: rockets, howitzers, the battleship, the shells on the beach |
| 0:57.4-1:15.4 | The squads in their liveries at NOE, the lone ace, the pilots on the comms screen |
| 1:15.39 | THE DROP |
| 1:15.4-1:55.6 | Beat-cut montage: burn-and-turns, the seat, sword frenzies, dodges, guns, the line, the Fort-class |
| 1:55.6-2:19.8 | v7's ending: weavelow, the death, silence 2:01.89-2:04.92, NDIV-2, the title |

## Measured (the delivered file)

-14.1 LUFS integrated, -4.5 dBTP true peak, LRA 8.1 LU; video and AAC streams both 139.833 s (8390 frames), the audio
decodes to 139.833 s (no packet holes); digital zero 2:01.887-2:04.921 (3.035 s), the only stretch under -60 dBFS
besides the first second of the card (the track's soft start, as in v7).

## Tooling added in v8

- `wingman.gd`: `tr_flip` (trailer-only; 0 unless a scene sets it): in NOE the hull whips round 180 at the player's
  rotation-burn rate (PilotMech.PIVOT_T) and flies on backwards while it lasts, then back; the units lit hard.
- `debug_scenes.gd`: triggers `wflip {who, s}` and `wspin {who, dir}` (a wingman's Q+E spin on cue).
- `scenes_v8.py` -> trailer_scenes.json tr8_flip, tr8_flip_shiden, tr8_bnt_fp, tr8_frenzy, tr8_frenzy_red,
  tr8_sword_fp, tr8_ddodge, tr8_ddodge_fp, tr8_gunboost_fp, tr8_acebrawl, tr8_acebrawl_guard. The lead's weave
  uses `{"d": -1}` for left (v6's `"a"` did nothing).
- `shots_v8.sh`: the 18 v8 captures (windowed at 1900,600, self-quitting Movie Maker runs, 10-20 s each, test saves).
- `edit.py`: `<captures_dir>` may be several folders joined with `;` (the first that has a capture wins); the RADIO
  level report.

## Re-render

    bash tools/trailer/shots_v8.sh <v8_caps> [shot ...]          (run a copy; v6 / v5 captures as before)
    python tools/trailer/edit.py "<v8_caps>;<v6_caps>" <work_dir> builds/trailer/ndiv_trailer_v8.mp4 --cut tools/trailer/cut_v8.json
    python tools/trailer/contact.py cut builds/trailer/ndiv_trailer_v8.mp4 tools/trailer/cut_v8.json builds/trailer/contact_sheet_v8.jpg 8

## Notes for later

- The frenzy captures take ~9 s for the pack to close on the ace: the usable cuts are from 9.5 s on.
- The player's sword-frenzy-from-the-seat is short on kills (the held rings are mostly cut on the spin); a staged
  scene with live Soldier-class rushing in could give more from the seat.
