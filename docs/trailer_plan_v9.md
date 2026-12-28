# Trailer plan (v9): the better models, real places, the loadouts, the losses, a Fort-class death

The Developer on v8 (2026-10-24, "looking quite based"): re-record the scenes with the better models (ships, tanks,
people); too much happens on the same test / forest map, so take it to more interesting places (the city in the coast
refugee mission); show different loadouts firing ("4 x machine guns blazing away"); TSFs being destroyed ("a wing shot
out of the air by Laser-class etc."); and "redo the laser death as a Fort-class stabber death". Shot list:
`docs/trailer_shotlist_v9.md` (also `deliverables/trailer_v9/shotlist_v9.md`); contact sheet
`deliverables/trailer_v9/contact_sheet_v9.jpg`; cut list `tools/trailer/cut_v9.json` (built by
`tools/trailer/build_cut_v9.py`); master `builds/trailer/ndiv_trailer_v9.mp4` (main checkout, untracked).

## What v9 does

v8's cut, beat grid, mix and radio are kept piece for piece (the drop at 1:15.39, the beat-cut montage after it, the
death from the seat, the hard cut, the 3 s of silence, NDIV-2). 34 shots are swapped in place, same in / out points:

- **The new models**: the army's rockets and howitzer re-shot with vehicles v2 (olive drab, decals), an MBT close with
  its commander sat still in the hatch (the allies gallery camera), the refugee buses re-shot; civilians v2 in Minato.
- **Real places instead of the test corridor**: MINATO (the coast by sea): the wing dropping into the quay with the
  ships alongside, the crowd walking down the streets, a Destroyer-class pack charging down the streets (two angles),
  the Heavy Laser-class's beam hitting a loaded ship at the quay; KITAYAMA: over Kamiyama village, a crane up over the
  valley; ASAGIRI: long lens over the town's rooftops, the Royal Guard over the temple grove, Shiden Flight over the
  basin; BOARDING B on the airfield pad (the pilot walks under the knelt Kagerou, the belly doors, the hoist) in place
  of the carrier elevator. The loadout and loss scenes are set in Kitayama's paddies north of the Midori line.
- **Loadouts** (fitted by hand in the scenes: a preset can't name a board loadout): GUN SWEEPER (`"pylons": "t87"`:
  both rifles and both pylon 87-Ps; outside from the front, broadside, over the shoulder, and from the seat with T and
  both triggers), sword + rifle (`"hand_sword": "right"`), STORM VANGUARD (`t87sword` + the shield on the left), HEAVY
  SWEEPER (`ac57`: the 57 mm into the Destroyers). The 120 mm pylon cannon is mothballed (Livery.normalize turns it
  into the 57 mm), so it isn't in.
- **Losses**: before the drop the dread: 02 popping over the laser ceiling under "Laser-class! All units, get down!"
  (the beam, the machine white-hot, 01 hit behind it), 01's hulk falling, burning; after the drop, for contrast: 01
  struck by the beam, a downed TSF under a Destroyer-class charge, Grapplers on a downed TSF, the Fort-class's stinger
  running a wingman through (lifted, flung, going up), ejection v2 (the pod's smoke trail; the abandoned machine
  walking at the camera and self-destructing).
- **The death from the seat** (the Developer: "redo the laser death as a Fort-class stabber death"): on the legs 80 m
  from a Fort-class, both rifles firing into it as it looms; its stinger comes out, sways, locks, and drives through
  the front screen (FortClass._impale -> CockpitDeath.impale, invuln off). The hard cut lands on the impact frame
  (the barb in 3.80-3.87 s of the capture, the screen breaking at 3.89, the cut at 3.92 -> 2:01.87). A cockpit-only
  death reads better than a split-second exterior here: the barb fills the screen for five frames before the impact.

## Measured (the delivered file)

-14.1 LUFS integrated, -4.5 dBTP true peak, LRA 8.2 LU; video and AAC streams both 139.833 s (8390 frames), the audio
decodes to 139.833 s; digital zero 2:01.887-2:04.921 (3.035 s), the only stretch under -60 dBFS besides the first
second of the card (the track's soft start, as in v7 / v8). The story radio lines measure 4.5-6.5 dB under the music
broadband (-1.1 to +1.7 dB in the 1-4 kHz band), as v8.

## Tooling added in v9

- `scenes_v9.py` -> trailer_scenes.json tr9_kita_transit, tr9_asa_transit, tr9_asa_shiden (a preset's "zone" +
  "start" on real ground), tr9_guns4, tr9_guns4_fp, tr9_mixed, tr9_heavy (loadouts), tr9_lased, tr9_ddcrush,
  tr9_grcrush, tr9_eject, tr9_fort_impale (losses: mortal wingmen, no "tough" / "scripted"), tr9_minato_dd (Minato's
  streets), tr9_fort_death / tr9_fort_death_close (the player impaled from the seat).
- `wingman.gd`: `--wing-climb=<slot>@<s>[,<slot>@<s>...]` takes several wingmen over the ceiling (was one).
- `evac_pressure.gd`: `--hl-ships-after=<s>` (captures): the Heavy Laser-class goes for the ships that far into the
  evacuation instead of 100 s (with `--beat=exit_ships_call`, seed 616 / strain:heavy: the beam hits ship 1 at 72.2 s).
- `shots_v9.sh` (TRAILER_HERE=<repo> for a copy run from elsewhere), `build_cut_v9.py`.

## Re-render

    bash tools/trailer/shots_v9.sh <v9_caps> [shot ...]          (run a copy; v8 / v6 captures as before)
    python tools/trailer/build_cut_v9.py
    python tools/trailer/edit.py "<v9_caps>;<v8_caps>;<v6_caps>" <work_dir> builds/trailer/ndiv_trailer_v9.mp4 --cut tools/trailer/cut_v9.json
    python tools/trailer/contact.py cut builds/trailer/ndiv_trailer_v9.mp4 tools/trailer/cut_v9.json builds/trailer/contact_sheet_v9.jpg 8

## Notes for later

- `--trcam=<slot>` only takes a wingman; the player is slot 4 in the debug scenes (a wing entry in slot 4 clashes).
- `--ejcam` only works for the player's own ejection; a wingman's is filmed with `--trcam=<slot>`.
- `--evaccam=ships` washes out (the laser net's haze over the bay): the ship shot carries its own grade in the cut.
- `--trcam=destroyer` in a sortie locks only once a pack breaks off near the wing: the town's Destroyer pack is a
  scene of its own (tr9_minato_dd) rather than the evacuation event.
- The Midori line has no trench geometry of its own (it's a map line in story_01); the trench shot stays dev_frontline's.
