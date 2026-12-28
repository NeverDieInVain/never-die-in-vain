# Trailer plan (v7): v6 re-edited at the ending, no ducking

The Developer's notes from 2026-10-21 (docs/trailer_plan_v6.md "Pending for v7"), un-held on 2026-10-23. Shot list:
`docs/trailer_shotlist_v7.md` (also `deliverables/trailer_v7/shotlist_v7.md`). No new captures: v6's `midfight`
already has the death from the seat with the guns firing and the Laser-class beam burning through the canopy.

## The notes and what v7 does

- **"...Signal lost." out**: the subtitle and the CP radio line (bg_cp_lost) are gone from `cut_v7.json`.
- **"Overpowered" ends on its own phrase**: its bar 42 (1:59.78) is a stop chord that rings out before the next
  phrase (1:59.8-2:02.4, a cymbal riser into the next downbeat at 2:02.56). v7 lets the chord ring and fades it to
  nothing by 2:01.6 (fadeout 1.8 s, curve 1.6), before the riser: nothing is cut mid-note.
- **The death lands just after the fade**: weavelow now runs a full bar (to 1:58.39), then `midfight` @ 0.25 s from
  the seat: guns firing under the stop chord, the beam's red wash and burn-through as the music dies, and on the hit
  (capture 3.74 s, edit 2:01.89) a hard cut of the picture and every sound bus to black. Its game sound is +6 dB over
  v6 so the guns and the hit carry once the music has gone.
- **True silence, 3 s**: the plan's `"silence": [[121.89, 124.89]]` zeroes the mix there, and again after the
  master's gain and limiter. `"loudness_static": true` replaces loudnorm: one static gain found by measuring
  (ebur128 gates the silence out, so the loud parts are what gets normalised), a limiter, re-measured after the AAC
  encode. Delivered file: digital zero from 2:01.887 to 2:04.921.
- **The flare back in**: NDIV-2 from its 0:14 at 2:04.89 (+4 dB over v6), NEVER / DIE / IN / VAIN on black on its
  beats, then the current `assets/ui/title_bg.png` (the Developer's own key art, the title painted in, 2026-10-22)
  slams in on its hit (0:16.64 = 2:07.53). The four words stay on black before the slam, so they never sit on top of
  the painted title (they match its lettering: serif, DIE in red); nothing is overlaid on the art but the fan-game lines.
- **No music ducking**: `fg_duck` 0 and no "duck" windows. The story lines cut through with `fg_eq` (high-pass 160 Hz,
  +1.5 dB at 1.2 kHz, +5 dB at 3 kHz, +2 dB high shelf at 6.5 kHz) and `fg_gain` 4 (was 2). The background chatter
  still dips under the story lines (`bg_duck`).
- **Kept**: the ACE (frog) portrait in the comms-screen beat; everything before 1:55.62.

## Tooling (edit.py, v7 keys; older cut lists render as before)

- `"fg_eq"`: RBJ biquads on the fg radio bus (`["hp", Hz, Q]`, `["peak", Hz, dB, Q]`, `["hshelf", Hz, dB]`).
- `"silence"`: `[[start, end], ...]` edit times forced to digital zero, before and after the master's limiter.
- `"loudness_static": true`: static gain + limiter to `"loudness": [I, TP]`, iterated on the AAC-encoded result.
  The picture is encoded on its own and the measured AAC muxed in with a stream copy: the old single-graph encode
  (picture, subtitle overlays and sound in one ffmpeg run) drops audio packets right after the first card. v7's
  first render had a 27.8 s hole from 0:03.3; the delivered v6 master has one too, 0:03.29-0:08.71 (5.4 s with no
  audio packets: it decodes to 129.4 s of sound for 134.8 s of picture). v7's master has none.

## Re-render

    python tools/trailer/edit.py <caps_dir> <work_dir> builds/trailer/ndiv_trailer_v7.mp4 --cut tools/trailer/cut_v7.json
    python tools/trailer/contact.py cut builds/trailer/ndiv_trailer_v7.mp4 tools/trailer/cut_v7.json builds/trailer/contact_sheet_v7.jpg 8

`<caps_dir>`: the v6 captures (shots_v6.sh + the v5 ones). Measured: -14.1 LUFS integrated, -5.7 dBTP, LRA 12.4 LU.
