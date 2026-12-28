# Trailer plan (v16): machines getting ready

v15 (`docs/trailer_plan_v15.md`) with the Developer's notes on it. Master merged, imported twice. Cut list
`tools/trailer/cut_v16.json` (`tools/trailer/build_cut_v16.py`, from cut_v15.json); captures `tools/trailer/shots_v16.sh`;
master `builds/trailer/ndiv_trailer_v16.mp4`, alternate `builds/trailer/ndiv_trailer_v16_fortmix_v11.mp4` (v11's fade-out
under the Fort-class death); stills `builds/trailer/v16_stills/`.

## The notes and what v16 does

- **Cut** the civilians walking down the street (mincrowd2, 0:17.13) and the briefing-room walk and sit (lobbysit, 0:07.42).
- **In their place, "machines getting ready"**: PROLOGUE II's Hangar Four (`--mission=tutorial_02`: the FIREFLIES
  prologue's hangar start, `scripts/hangar_base.gd`), filmed with the hangar's own capture cameras (`--basecam`):
  - 0:07.42-0:09.50 (1.5 beats, v15's slot): hgtour @ 6.4 (`--basecam=tour`, its "bays" view): the flight standing in its
    gantries down both walls, the bay numbers and the squadron's 4, the crew at their feet, a machine stepping out of its
    bay toward the camera;
  - 0:17.13-0:18.52 (1 beat, v15's slot): hgdoor @ 46.6 (`--basecam=door`): the doors rolled open (the "doors" cue at
    27 s), a machine walking out onto the pad, the column filing out behind it (1.12x crop: the player's own machine stood
    at the frame's right edge).
- Same grid, same slots: the cut stays on the beat; nothing else changes.
- Tried and not used: `--basecam=rookie:S2` (a close-up of a rookie riding up to board): the camera sat inside the
  hangar's wall.

## Re-render

    bash tools/trailer/shots_v16.sh <v16_caps> [shot ...]          (run a copy)
    python tools/trailer/build_cut_v16.py ; python tools/trailer/build_cut_v16.py --fortmix v11
    python tools/trailer/edit.py "<v16_caps>;<v15_caps>;...;<v5_caps>" <work_dir> builds/trailer/ndiv_trailer_v16.mp4 --cut tools/trailer/cut_v16.json
    python tools/trailer/edit.py (same) builds/trailer/ndiv_trailer_v16_fortmix_v11.mp4 --cut tools/trailer/cut_v16_fortv11.json
