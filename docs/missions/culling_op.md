# CULLING OPERATION (THE CULL): THE DUSTBOWL

The Developer, 2026-11-20: "a search and destroy / culling operation. It would be longer than a laserjagd, but less
intense, so a different flavour and rhythm. You use the whole map, and go around finding swarms of beta to kill. Odd
laserclass here and there with occasional larger clusters to vary it up, sometimes your relatively safer high, sometimes
not. Fort class present, with a chance to drop laser class when you approach. Rhythm is hunt a pack, destroy it, move to
new area, hunt that pack, maybe get a resupply cannisters called in, restock ammo. We could make fuel scarce due to not
nearby resupply, so fighting on foot and being conservative more a priority". Then: "more like 25-30 minutes, between
2-5 fort class per run depending on rolls".

**Status:** superseded 2026-11-22 by v2 (docs/missions/culling_op_v2.md: the herds, the droves, SHIDEN, the wall). This file is v1, kept for its history. The new lines are **written, not
recorded** (`"unvoiced": true` in `data/radio_lines_cull.json` and the `cl_b_*` pieces in `data/briefing_lines.json`); they
show as subtitles. Voice them after approval (docs/VOICE_PROMPTING.md), and add the generated pilots' stand-ins if any
flight line is added.

## Files
- `tools/sortie/gen_cull.py` writes everything: the packs (`data/sorties/cull/`), the template
  (`data/missions/culling_op.json`), THE DUSTBOWL's role table (`data/sorties/zones/dustbowl.json`, written whole), the
  lines, the FS / RP speakers. Edit it and re-run it.
- `SortieGen._cull_layout` (scripts/sortie_gen.gd): the layout from the zone's `"cull"` spots, seeded.
- `SortieHunt` cull mode (scripts/sortie_hunt.gd, knobs `"cull"`): SEARCH AND DESTROY's hunt with no targets.
- `StrainWatch` "fort_drop" (scripts/strain_watch.gd): a Fort-class's cargo of Laser-class, let out when it wakes. Any
  sortie can use it: a mission Fort-class with `"drop": <a lurking Laser-class group>`.
- Tests: `tools/sortie/cull_probe.gd` (layouts per grade, slopes, `--png=` maps, `--spots` audit),
  `tools/sortie/cull_map.gd` (the relief with the table drawn on it); debug scenes `play_cull`, `cull_hunt`,
  `cull_fort_drop`; `--mission=culling_op --sortie-validate`.

## How it flies
- **Start:** FARP Sunada (south rim) or the rim post (south-west hills). A long NOE transit into the basin.
- **Recon:** good (every pack on the map from the start) or patchy (half; the rest as the recon flights pass, every
  2-3 min). Circles are a few hundred metres wide; the packs don't move until a pilot is within 950 m.
- **Packs:** scattered (8-9 small), herds (6 large, Grappler-class), mixed (7-8). Totals 600-1,600 BETA by grade.
- **Laser-class:** odd (2-3 stations of 1-2 with a small screen, on high ground first), cluster (+ one of 5-8), two (two
  clusters). Awake from the start, on nobody's map: found by sight, by firing, or by a late seismic circle (6-12 min in).
  A Laser-class group isn't done while one of them stands.
- **Fort-class:** 2 / 3-4 / 5 (FORTS stage). About two-thirds stand with a pack. Each has a chance of carrying
  Laser-class (grade: C 25 %, B 40 %, A 55 %, S 70 %; 2-4 of them) that it drops the moment it wakes (a pilot within
  1.4 km). They're not part of the objective.
- **The hunt:** the lead takes the nearest pack it knows of, rings it, the flight kills it (down to 12 %: the mop-up takes
  the rest), next. No circles left: it sweeps the five sectors.
- **Fuel:** `propellant_capacity` 90 (a light tank), nothing to refuel from. Bingo on the flight's lowest tank ends it
  (FAILURE - WITHDRAWN with packs left).
- **Ammunition:** each flight's emergency salvo (2 canisters, ammo only), not before 2 min; the AI lead calls it when half
  the flight is low; THE RALLY.
- **End:** all culled (A) or the clock (END recall: 28-35 min of hunting by grade).
- **Grade:** rolled from the flight's experience and hidden (LASERJAGD (NEW)'s `grade_roll`).

## Not checked yet
- A full run's length (aim 25-30 min). The packs' sizes, the tank and the clock are first guesses.
- The salvo in this mission (it can't be called before 2 min; the short checks never got there).
