# Trailer plan (v17): Hangar Four's machines walking

v16 (`docs/trailer_plan_v16.md`) piece for piece. The Developer on v16: "at 17 seconds a mech is sliding across the floor
with no walk anim; that never happens."

## Why it slid

A capture artefact, not the game. `--basecam` (scripts/hangar_base.gd's test cameras) moves the chase camera in
HangarBase._process at process_priority 1100: after main.gd placed it behind the player and after the machines had posed
for the frame. Their animation LOD (MechModel._anim_period) reads the viewport's camera when they pose, so it judged them
from main.gd's chase camera, 170 m off on the pad and looking away: off screen, not posed. The walk-out's own walking
(HangarBase._walk: the position stepped at WALK, the model's stride and grounded set) was right; only the legs were
frozen. Proof: the same capture with `--anim-lod=off` steps cleanly. In play the camera is placed before the machines
pose, so their gait runs.

Fix (capture only): `--basecam` turns the animation LOD off (`MechModel.anim_lod = false`, scripts/hangar_base.gd).

## What v17 does

hgtour (0:07.42, the bays) and hgdoor (0:17.13, the walk-out) re-captured with `tools/trailer/shots_v16.sh` (same names,
commands and in-points) and checked frame by frame: the walking-out machine's legs step in time with its 10 m/s walk, the
one stepping out of its bay too. Cut list `tools/trailer/cut_v17.json` (`build_cut_v17.py`: v16's); master
`builds/trailer/ndiv_trailer_v17.mp4`, alternate `builds/trailer/ndiv_trailer_v17_fortmix_v11.mp4`; stills
`builds/trailer/v17_stills/`. QA: embark_hangar OK.
