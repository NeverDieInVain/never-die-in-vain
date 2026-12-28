# Jump mode style: TSF Forefront (proposed branch)

The Developer, 2026-11-16: make jump-mode flight feel like TSF FOREFRONT (YouTube 5BCsosYSJR8, action from 4:53).
This is kept as a **proposed branch** off the standard jump mode: **9** toggles STANDARD / TSF FOREFRONT STYLE
(saved as `[controls] jump_style_ff`; `--jumpstyle=ff|std` for one run). The standard mode is unchanged and is the default.

What the video showed (frames at 2 fps, HUD speed read every 0.5 s):
- Speeds about like ours (~70-395 km/h). Burn, coast, burn: e.g. 109 -> 234 -> 282 km/h in 1 s, then a coast
  395 -> 288 -> 183 -> 141 -> 67 km/h over ~2 s. Let go and you drift; you don't stop dead.
- The body lies into its thrust: near-horizontal pushing forward, rolled right over pushing sideways, units
  swung against the push. Camera banks with it. Aim stays on target while strafing.

What the style changes (PilotMech `FF_*`, `_jet_move`, `_ff_lean_step`):
1. Letting go of W/A/S/D coasts on drag (12 + 0.25 x speed m/s^2: ~4 g at 350 km/h, a soft tail) instead of the
   6 g retro-brake. Pushing against the drift still gets the hard retro-brake. Fuel unchanged.
2. The drawn machine leans into its push (up to 55 deg nose-down, 30 back, 40 rolled) plus a lean carried with
   its speed, about the chest. Drawn only: physics, cockpit and aim stay level. The chase cameras (F3 / F4) bank
   with 35% of the roll (SpeedFx.chase_extra).

`ref_tsf_forefront_5m00.png`: the reference, 5:00-5:08 at 2 fps. `ours_ff_check.png`: the debug check
(hover at 60 m: boost forward, coast, boost right, coast, push back).

Speed lines (SpeedFx air streaks and wisps) are off in this style's jump flight and fade back in for NOE / HAF (the Developer 2026-11-16). `speed_lines_off.png`: before (left) / after (right).

## Quicker units and the hard burn (2026-11-16)

- Jump-mode acceleration in this style: WASD 0 -> 350 km/h in ~1 s (10 g), Shift 0 -> 450 km/h in ~1 s (12.7 g). Fuel and heat per second unchanged.
- Their 7:18 (`ref_tsf_forefront_7m17.png`, HUD at 10 fps): 333 -> 60 km/h in 0.4 s turning round, then 60 -> 486 km/h in 0.5 s (~24 g), then bled off to ~300.
- **Alt + W/A/S/D up in jump mode is a HARD BURN in this style** (`PilotMech._hd_ffb_step`, `FF_HB_*`), in place of the fixed-distance air dash: the whole flat velocity is driven toward 510 km/h that way at ~24 g (whatever was going another way swings round with it), held 0.12 s at the top, then let go: no retro, no brace, it coasts on the drag (over the top, pushing on with it only bleeds it at the drag). Same tell, fuel, heat (25%), chaining and latch as the dash. On the legs and in NOE the dash is unchanged.
- The burn's plume: 2.6x as long, 35% wider, at the afterburner's colour (`MechModel.burn_k`). Your machine only for now (the wing and other players draw the normal flame).
- Checked (`hard_burn_check.png`): 350 km/h forward to 510 km/h back in 1.0 s; from a stop to 510 km/h sideways in 0.68 s.
