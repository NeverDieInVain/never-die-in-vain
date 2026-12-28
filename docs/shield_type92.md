# Type-92 multipurpose additional armour (the Kagerou's shield)

The Developer, 2026-10-18.

## Fitting
- Left arm only. It replaces the left-hand weapon (`MechModel.shield_fitted`: no left rifle).
- Fitted before the sortie. It is too big for a pylon, so it is never deployed or stowed in the field.
- Model: `tools/blender/k89_shield.py`, built into `k89_torso.glb` as part `shield` and baked with the Kagerou.
  `MechV3.set_shield`; grey room `--gr=shield`.

## Mechanics (built: scripts/shield_block.gd)
- **LMB block:** a poised block stance. The shield is tucked up and incoming attack damage is cut by 95% (tunable).
- **Hidden poise meter:** too many hits too fast and the shield is knocked aside. The pilot then has a few seconds
  before they can block again.
- **With the Type-79 sword:** blocking uses the shield instead of the blade.
  - Perfect blocks (parries) still work.
  - A standard block reduces damage much more than blocking with the sword alone.
  - The poise meter still applies.

## Direction (the Developer 2026-10-18)
- The **active block** (LMB, or the sword's guard through the shield) only stops blows from the front: within
  about 75 degrees of straight ahead.
- **Carried and not blocking**, the shield covers only the side where it hangs, the left: blows from the left
  are taken at 30%, and the poise still applies.
- A blow's direction is taken from the nearest live BETA when it lands (for a Grappler-class blow, the nearest
  Grappler-class). Something clinging on top of the machine is never blocked.

## Shape
- Turned end for end on 2026-10-18: the wide end runs past the fist (above it when blocking, below it at rest),
  and the honeycomb tip points toward the elbow. The poses follow art-inbox/shield/2.png.
- The back: a spine, two rails, two cradles the forearm lies in, and the sprung handle bar the fist closes round.

## 2026-10-19 (the Developer's playtest)
- **The hand on the handle**: the Blender closed fist the Type-79 is held with (tools/blender/v3_sword_fist.py),
  closed round the handle bar, the thumb forward, the palm to the machine (`MechV3.shield_fist_xf`); the cockpit's
  fist closes round the bar too (FpArms fist mode 3). It was a 0.9 m stand-in box, hidden in the cuff.
- **Speed**: carried, the shield costs nothing; actively up (its button held, or the sword's guard through it) the legs
  go no faster than a walk (`PilotMech.shield_blocking`, set by ShieldBlock).
- With the sword in the other hand: both side cuts (the far one a backhand), and a clinger is scraped off by the blade
  with nothing pressed (docs/cqb_module.md, 2026-10-19).

## 2026-10-20: a Type-79 in the other hand from the launch
- The hangar's TYPE-79 IN HAND (OTHER HAND) puts a sword in the shield's other hand from the start, drawn, no pylon;
  like the shield it is never stowed (docs/cqb_module.md, "Hand-carried Type-79"). H + the shield's button is refused
  (no rifle there) for every loadout now.
