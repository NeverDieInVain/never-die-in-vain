# Playtest notes

The Developer's findings while playing, newest first. Fixed items keep their commit.

## 2026-10-15

- **120 mm on Destroyers: no feedback; impact sound weak; Destroyer corpses go to flesh-and-ribs too fast.**
  FIXED (d355b78a): flesh blast on leg / back hits, crest hits crack and rock it, new impact sounds,
  a surviving Grappler knocked flat, dead Destroyers keep their body 40 s.
- **Downed: 3 Soldier-class + 2 Tank-class at the chest was too much.** FIXED (d7ade4ad): 6 chest slots,
  Tank-class 3, Soldier-class 2.
- **Eject can jam by hatch integrity; C C cuts the units for a dead drop.** ADDED (7f6a8e9d, c4ef857c).
- **Radio: right after I'd saved a wingmate by shooting Tank-class off her, she said "watch your fire".**
  FIXED (7238a5c1: 15 s grace after a mate had clingers). The bark (pilot_radio.gd ~line 524, category "c_fire") fires when IFF holds your guns because
  you're aiming through a teammate with a trigger down, on a 20 s cooldown of its own. Shooting
  clingers off someone is exactly that. Fix idea: no "watch your fire" to a mate who has Tank-class on
  them or had them shot off in the last ~15 s, nor within ~15 s of her "thanks" (a per-slot cooldown).
- **A wingmate with a few Tank-class on them flew around, then self-destructed.** FIXED (7238a5c1: a fit, flying wingmate keeps shaking them off; 7f6a8e9d: downed, they call for help, may bail while the hatch holds, self-destruct only as the hatch gives, by personality). Probably the
  panic rule working as written but looking wrong: a wingman carrying clingers with its torso under
  65% (or crippled) can crack (wingman.gd _check_panic ~line 680): with a small crowd it picks
  "escape" (flies off) only if it has thrust, else a self-destruct; with clingers counted x3 a few
  Tank-class already push it to "sdeject" / "sd". During the 8 s countdown it keeps flying in
  formation as normal (_move_formation), so it reads as "flew about, then blew up for no reason".
  To decide: should a flying machine that can still shake them off (boost, spin) try that first, and
  should the countdown stand down once they're off (_sd_abort_tick does this only when "rescuable")?
  The wing / last-resort code is the other session's area right now (wingman.gd, last_resort.gd).
- **Flying backwards: the jump units gimbal too far and the plumes clip through the legs.** FIXED (a8fb9f1d: retro swing 40 deg for V3 / the Kagerou, leg clearance on while swung forward).
  The units swing to point the exhaust against the commanded thrust; a backwards (retro) command uses
  the far end of their pitch range (MechModel GIMBAL_PITCH.z, mech_model.gd ~line 1874), which on
  V3 / the Kagerou puts the flame through the shins. Fix ideas: a smaller retro limit for V3-style
  units, or clamp the swing by where the legs are (the plume's line kept clear of the shins).
- **Holding LMB + RMB: recoil shake builds until the view convulses.** FIXED. Each 36 mm round added
  camera shake (Cockpit.trauma +0.03) faster than it drains (1.5/s) once the pylon 87-Ps fire with
  the hand guns (~64 rounds/s), so a held burst climbed to the cap. Now each round only tops the
  shake up to Weapons.FIRE_SHAKE (0.3): a steady buzz whatever's firing (measured: holds at ~0.28 over
  a 5 s four-gun burst). The first-person 87-Ps also kick like rifles now, not a full 120 mm slam per round.
