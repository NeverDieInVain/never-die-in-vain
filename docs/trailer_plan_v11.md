# Trailer plan (v11): the stinger in the body's own red

v10 with one change: the Fort-class's stinger read a lighter salmon red than the body's deep red spike (the cord
shader's rim and red glow lifted the barb). Fixed in the game (`shaders/fort_tentacle.gdshader`: the barb, masked by
the mesh's UV u from `tools/blender/fort_v1.py`, is shaded exactly as `shaders/fort.gdshader` shades the body; the
cockpit death's stinger likewise, `shaders/fort_stinger_wet.gdshader`; in-game check
`deliverables/fort_stinger/match/colour_after.png`), and only the shots showing it re-captured:

- fortimpale (1:29.26, 1:49.37), fortfp (1:30.65), fortsword2 (1:50.07), fortdeath2 (the death, 1:56.62: the stinger
  through the screen at 2:00.09, then the 1.8 s cockpit death hold).

Same commands as v10 (`tools/trailer/shots_v11.sh`), same in-points, lengths, framing; everything else (the cut, the beat
grid, the mix, the radio, the music, the 3 s of digital silence, NDIV-2, the title) is v10's piece for piece:
`tools/trailer/cut_v11.json` (`build_cut_v11.py`) differs from cut_v10.json only in its notes.

Outputs: `builds/trailer/ndiv_trailer_v11.mp4` (main checkout, untracked), `docs/trailer_shotlist_v11.md`
(also `deliverables/trailer_v11/shotlist_v11.md`), `deliverables/trailer_v11/contact_sheet_v11.jpg`.

## Measured (the delivered file)

-14.1 LUFS integrated, -4.3 dBTP true peak, LRA 8.0 LU; video and AAC streams both 139.833 s (8390 frames), the audio
decodes to 139.833 s (6,712,000 samples at 48 kHz); digital zero 2:01.89-2:04.93 (3.04 s). A frame diff against v10
(320x180, MSE > 2) finds the picture changed only at 1:29.27-1:31.27, 1:49.37-1:50.77 and 1:56.62-2:01.88 (the
re-shot pieces) plus three frames at the card's cut (0:03.22, encoder variance).

## Re-render

    bash tools/trailer/shots_v11.sh <v11_caps> [shot ...]          (run a copy)
    python tools/trailer/build_cut_v11.py
    python tools/trailer/edit.py "<v11_caps>;<v10_caps>;<v9_caps>;<v8_caps>;<v6_caps>" <work_dir> builds/trailer/ndiv_trailer_v11.mp4 --cut tools/trailer/cut_v11.json
    python tools/trailer/contact.py cut builds/trailer/ndiv_trailer_v11.mp4 tools/trailer/cut_v11.json builds/trailer/contact_sheet_v11.jpg 8
