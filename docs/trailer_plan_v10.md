# Trailer plan (v10): the authored stinger, neutral climbing legs, the death held, v9's weak spots

The Developer on v9 (2026-10-24): the Fort-class's stinger looked weird front on (fixed in the game model:
`tools/blender/fort_v1.py` authored_spike, renders `deliverables/fort_stinger/`); at 1:48 the TSF jetting straight up curled
its legs back into its own exhaust (fixed in `scripts/mech_model.gd`: the climb's neutral hang, `deliverables/climb_legs/`);
"when stabbed, keep a second or two of the cockpit death rather than an instant cut to black". Shot list:
`docs/trailer_shotlist_v10.md` (also `deliverables/trailer_v10/shotlist_v10.md`); contact sheet
`deliverables/trailer_v10/contact_sheet_v10.jpg`; cut list `tools/trailer/cut_v10.json` (built by
`tools/trailer/build_cut_v10.py`); master `builds/trailer/ndiv_trailer_v10.mp4` (main checkout, untracked).

## What v10 does

v9's cut, beat grid, mix and radio kept piece for piece, except:

- **The stinger re-shot** with the authored barb (round, segmented, two rows of swept-back barbs: a star front on):
  fortimpale (1:29.26, 1:49.37), fortfp (1:30.65), fortsword2 (1:50.07), the death (1:56.62).
- **The climbs re-shot** with the legs hanging neutral: carlift (0:28.23), carchase (0:31.00), weavechase (1:15.39 and
  1:47.29 - v9's "1:48").
- **The death held**: the stinger drives through the screen at 2:00.09 (the capture's 3.89 s), then 1.80 s of the cockpit
  dying - the jolt, the screen bursting, the pictures tearing to static, the red emergency light, the acid welling in - and
  the hard cut to black at 2:01.89 as before. weavelow (1:55.62) trimmed from 2.77 s to 1.00 s to make room, so the cut,
  the 3 s of digital silence (2:01.89-2:04.92), NDIV-2 and the title don't move and the length stays 2:19.83. The music:
  Overpowered now ends at 1:59.84 on a 2.6 s fade (was 2:01.6 on 1.8 s, under the impact), so it's gone before the hit and
  only the game's own sound (the impact, the alarms, the acid) plays over the held death; the gap to NDIV-2 is 5.05 s.
- **v9's weak spots**:
  - Minato's ship hit (1:01.52): re-shot as minhl3 with `--weather=clear,fog=0,ash=0` and the orbit camera closer
    (`--evaccam-at=70,16,34`): the ship fills the frame in clear air, the beam crossing it at 1:01.9; the haze grade dropped.
  - The crowd (0:17.13): mincrowd2, `--evaccam-at=24,5,30` plus a 1.3x crop: the civilians read as people.
  - The pod (1:37.58, 1:51.45): ejectside2 (`side:38`, fov 40, cropped onto the machine as the door blows) and ejectfar2
    (`front:60`, fov 36, a 1.6x crop: the pod under its chute, the smoke trail).
  - The trench (0:18.52): the Midori line has no trench geometry of its own; the shot is now LASERJAGD's Nakamura Line
    (DEFENCES: a two-row zigzag fire trench with its garrison) while engaged (`tr10_trench`, lj_line_engaged's roll), filmed
    by the defences' showcase camera (`--dcam=guns`): the zigzag trench with infantry on the fire step and a gun pit, the
    wire and the shell-cratered ground beyond. The line's MBTs and IFVs (vehicles v2) never came into this camera's view; the
    army's vehicles v2 are still in the cut at 0:50.42 (MLRS), 0:53.20 (howitzer) and 1:00.13 (MBT).

## Measured (the delivered file)

-14.1 LUFS integrated, -4.3 dBTP true peak, LRA 8.0 LU; video and AAC streams both 139.833 s (8390 frames), the audio
decodes to 139.833 s; digital zero 2:01.89-2:04.92 (3.03 s), the only stretch under -60 dBFS besides the first 0.94 s of the
card (the track's soft start, as in v7-v9).

## Tooling added in v10

- `scenes_v10.py` -> trailer_scenes.json tr10_climb (02 lifting straight up on `--wing-climb`), tr10_trench (LASERJAGD's
  line engaged; needs `--chase --auto=story`: the story debug scene's view and `--chase` only switch with an autopilot).
- `shots_v10.sh` (TRAILER_HERE=<repo> for a copy run from elsewhere), `build_cut_v10.py` (DEATH_IN / DEATH_HIT /
  DEATH_HOLD / CUT_AT: the held death, weavelow and the music worked out from them).
- `tools/blender/fort_stinger_views.py`: front / 3/4 / side / top renders of the stinger GLB, with cross-section widths.

## Re-render

    bash tools/trailer/shots_v10.sh <v10_caps> [shot ...]          (run a copy; v9 / v8 / v6 captures as before)
    python tools/trailer/build_cut_v10.py
    python tools/trailer/edit.py "<v10_caps>;<v9_caps>;<v8_caps>;<v6_caps>" <work_dir> builds/trailer/ndiv_trailer_v10.mp4 --cut tools/trailer/cut_v10.json
    python tools/trailer/contact.py cut builds/trailer/ndiv_trailer_v10.mp4 tools/trailer/cut_v10.json builds/trailer/contact_sheet_v10.jpg 8

## Notes for later

- `--dcam` (the defences' showcase camera) works in a story debug scene only with `--chase --auto=story`.
- `--dcam=guns` cycles emplacements every 4 s: 16-20 s into tr10_trench is the zigzag trench with infantry.
- A camera on the line's tanks (Allies line_tanks at role:front.c) would need its own mode (--allycam only runs in
  --allies-test).
