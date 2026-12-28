# Trailer plan (v14): no scream, the title clear, a real ship and a red Heavy Laser beam

v13 (`docs/trailer_plan_v13.md`) with the Developer's notes on it. Cut list `tools/trailer/cut_v14.json`
(`tools/trailer/build_cut_v14.py`, from cut_v13.json); captures `tools/trailer/shots_v14.sh`; master
`builds/trailer/ndiv_trailer_v14.mp4`, alternate `builds/trailer/ndiv_trailer_v14_fortmix_v11.mp4` (v11's fade-out
under the Fort-class death); ship stills `builds/trailer/v14_ship/` (before / after).

## The notes and what v14 does

1. **"Both screams are useless, so just leave them out."** No cry and no subtitle on the drop: it hits on the music
   alone. The dip under the build, the comms screen (v11's faces, order and moods) and Capt. Kurenai's "Here they come!
   All units, on me!" (back at 1:09.9, its subtitle 1:10.0) are v11's again. (v12's and v13's scream files stay in the
   repo / builds for the record; nothing in the cut uses them.)
2. **End title:** the art raised 100 px over a black strip (`edit.py` titleseq `art_dy`), so the fan-game lines sit
   under the cast group instead of over the lowest face. Timing, hits and the silence before it unchanged.
3. **The ship the Heavy Laser-class hits (~1:01.5): a better model, and not a purple beam.**
   - The ship was REFUGEE EXTRACTION's evacuation ship, built in GDScript (`scripts/evac.gd` `_ship_mesh`: a lofted
     hull and boxes, ~1,000 triangles). Now modelled in Blender: `tools/blender/evac_ship.py` ->
     `assets/naval/evac_ship/evac_ship.glb` (src .blend beside it, gdignored): a 1990s Japanese coastal passenger-cargo
     ferry of the same 78 m, same frame (bow -z, the waterline at the origin) and the same three liveries (dark grey /
     yellow band, maroon / blue band, dark grey / white band): a flared, sheered hull with a bulb, antifouling, boot
     topping and a sheer stripe, a transom with the stern ramp; the forecastle with the windlass, bitts, hawse pipes
     and a breakwater; two hatches with folding covers and a deck crane; the foremast with crosstree, shrouds and
     masthead light; a four-deck white superstructure with chamfered fronts and window bands, an enclosed wheelhouse
     with raked windows and bridge wings, the radar mast and scanner; the funnel raked aft in the company band with its
     black top and exhaust pipes; lifeboats in gravity davits, liferaft canisters, vents, the mooring deck. 2,099
     triangles, vertex colours (exported linear; drawn with `PropDetail.vc(..., srgb false)`). `_ship_mesh` loads it
     (one mesh per livery, shared); the node, the placement, the sinking, `Sea.hull` and the Heavy Laser-class's aim are
     unchanged; the old builder stays as `_ship_mesh_old` (the fallback if the GLB is missing).
   - **The Heavy Laser-class's beam** was the Laser-class's with a violet tint (`HeavyLaser.BEAM_TINT` 0.75 / 0.25 / 1.0).
     Now the same red family, heavier: `BEAM_TINT` (1.0, 0.24, 0.08, 0.7) (a hotter core, a deep red halo) and `BEAM_W`
     1.8 -> 2.6 (thicker). Every Heavy Laser beam uses these constants (heavy_laser.gd, evac.gd, evac_pressure.gd,
     debug_scenes.gd). The creature's own charge glow (shaders/heavy_laser.gdshader) is unchanged.
   - Re-shot (same commands, names, in-points: `shots_v14.sh`): minhl3 (1:01.52: the beam on the ship at the quay),
     and, checked for the ship: minquay (0:14.36: the ships at the quay, far), mincrowd2 (0:17.13) and ddtown
     (1:46.60). No other shot shows a Heavy Laser-class's beam.
4. QA (`tools/qa_sweep.py`, the jobs touching ships and Heavy Lasers): refugee_coast_ship, lj_strain_heavy,
   dbg_heavy_laser, dbg_heavy_laser_close, menu: all OK (0 script errors, 0 errors, 0 warnings).

## Re-render

    "C:/Program Files/Blender Foundation/Blender 5.2/blender.exe" -b --python tools/blender/evac_ship.py [-- --render <dir>]
    bash tools/trailer/shots_v14.sh <v14_caps> [shot ...]          (run a copy)
    python tools/trailer/build_cut_v14.py ; python tools/trailer/build_cut_v14.py --fortmix v11
    python tools/trailer/edit.py "<v14_caps>;<v13_caps>;<v12_caps>;<v11_caps>;<v10_caps>;<v9_caps>;<v8_caps>;<v6_caps>;<v5_caps>" <work_dir> builds/trailer/ndiv_trailer_v14.mp4 --cut tools/trailer/cut_v14.json
    python tools/trailer/edit.py (same) builds/trailer/ndiv_trailer_v14_fortmix_v11.mp4 --cut tools/trailer/cut_v14_fortv11.json
