# Trailer plan (v5): "Overpowered", the complete cut

The Developer (2026-10-20): resume the trailer, drop the battle-cry line at the drop, best judgement on the scenes.
v4's battle-cry work (docs/trailer_plan_v4.md) is not used. Shot list with timestamps: `docs/trailer_shotlist_v5.md`.

- Music: "Overpowered" in one piece (edit time = track time; the bar grid and section map are in trailer_plan_v4.md).
- **The drop (75.39 s, bar 26):** the LASERJAGD carpet slamming down across the valley (`carpet4a`, the first row of
  blasts lands 0.05 s after the cut), with a bomb SFX and a white flash. The riser before it: a bomber and its contrail
  (`stream4`), then the contrail fan over the empty valley (`carpet4c`) under "Bombers coming in! Everybody down!".
- End: the cockpit laser death into the track's own hole (119.78), black, "...Signal lost.", NEVER / DIE / IN / VAIN on the
  beats, the title art (`assets/ui/title_bg.png`) slamming in on the last drop (122.55) with the menu's legal wording.
- Rules kept: your own TSF only from the seat (exteriors film the AI wing with --trcam); no HUD in the exteriors
  (--trcam, or --nohud --nocomms); the flight-plan ribbon off for the late re-shoots (--flightplan=map).

## Tooling added in v5

- `tools/trailer/shots_v5.sh` (rounds 1-5), `capture_v4.sh` TRAILER_SCENE (the carrier / fleet / funeral scenes) and
  TRAILER_BARE (lounge, menu), muted (`--audio-driver Dummy`, `--position 1900,600`).
- `main.gd`: `--trsmooth=<s>` (the trailer camera eased round a smoothed subject), `--nocomms` (with --nohud).
- `front_life.gd`: `--frontcam-at=<back>,<up>[,<side>]` (the carpet's camera closer and lower than the 2.2 km default).
- `edit.py`: a cut-wide grade + vignette, per-piece cache, the sfx bus, several legal lines on the title, and a two-pass
  linear loudnorm master (-14 LUFS, -1.5 dBTP; v4 came out near -7 LUFS). `contact.py` reads `@b` cut times.

## Known limits

- The carrier's TSFs hold their rifles muzzle-up on the deck (the carrier scene's ground pose).
- The carpet's blasts are soft billboards at 0.5-1.5 km; graded and zoomed (1.15-1.2) to fill the frame.
- The FIREFLIES last-stand scenes (ff_laststand, ff_kurosawa) had no filmable wingman slot for --trcam: not used.
- Captures are not deterministic run to run; in-points in cut_v5.json match the captures in the helper's scratch folder.

## Re-render

    bash tools/trailer/shots_v5.sh <caps_dir> [shot ...]
    python tools/trailer/edit.py <caps_dir> <work_dir> deliverables/trailer/ndiv_trailer_v5.mp4 --cut tools/trailer/cut_v5.json
    python tools/trailer/contact.py cut deliverables/trailer/ndiv_trailer_v5.mp4 tools/trailer/cut_v5.json deliverables/trailer/contact_sheet_v5.jpg 8
