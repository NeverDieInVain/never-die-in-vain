# TSF standing stance presets

The TSF's standing idle stance (`MechModel`, scripts/mech_model.gd) is laid over the upright key
pose while it stands on its legs. It fades out as a walk or run builds, in a crouch, in the air and
in NOE. Every TSF uses it: the player, AI wingmen and remote players.

The presets live in `MechModel.STANCE_PRESETS`. `STANCE_ACTIVE` names the one in use. For a single
run, `--stance=<name>` overrides it, for A/B renders and play tests:

    godot --path . res://main.tscn -- --stance=v1 ...
    PREVIEW_ONLY=tsf_front godot --path . --resolution 1280x720 -s tools/preview_tank.gd -- <dir> --stance=classic

| preset    | abduct | toe-out (R extra) | pelvis drop | stagger | weight | torso | head | arm L / R | notes |
|-----------|-------:|------------------:|------------:|--------:|-------:|------:|-----:|----------:|-------|
| `classic` | 0      | 0 (0)             | 0           | 0       | 0      | 0     | 0    | 0 / 0     | the original: legs plumb, feet under the hips, symmetric |
| `v1`      | 5      | 7 (3)             | 1.5 %       | 0.08    | 0.12 m | -2    | -3   | 7 / 0     | subtle battle-ready (fb444f8; Gemini 8.5/10) |
| `wide`    | 11     | 11 (3)            | 3.5 %       | 0.08    | 0.12 m | -2    | -3   | 12 / 7    | the active one: spread, planted A-frame after the Developer's pose reference (Gemini 9/10) |

What each column means (angles in degrees):

- **abduct:** how far each leg swings out at the hip.
- **toe-out:** how far each leg turns out at the hip; the right (rifle-side) leg gets the extra.
- **pelvis drop:** as a fraction of the leg's height. The splay accounts for 1 - cos(abduct) of it and the knees bend for the rest.
- **stagger:** how far the right foot is set back, times the leg's length.
- **weight:** how far the pelvis rides over the left foot; the feet stay where they are.
- **torso, head:** pitch, negative forward. The head's figure is net, including the chest's pitch.
- **arm L / R:** how far the upper arms swing out from the body. The forearms and rifles still aim.

The leg angles are worked out once per run by two-bone IK (`_stance_ik`), so changing a preset never
costs anything per frame.

## Feet on uneven ground

On a sortie, `main.gd` sets `MechModel.ground_fn` to the terrain height. While a TSF stands on its legs:

- It samples the ground under each ankle (one height sample per foot per frame).
- It samples the ground's slope with four more samples, only after the model has moved 2 m.
- Each sole is laid on the slope, turning about the ankle.
- The hips settle to the lower foot, and the leg on higher ground folds at the knee (`_shorten_leg`).
  This uses IK, capped at 3 m.
- The soles are held `FOOT_CLEAR` (6 cm) above the sampled ground.

While striding, the planted leg sets the hips as before.

Measured results:

- Scratch check of four headings on planes of 0 to 27 degrees: every sole corner sits 0.5 to 5.5 cm
  above the ground, none under it.
- In-game, standing on a 19 to 24 degree hillside: soles 0 to 10 cm above the terrain.

To check it in-game:

    godot --path . res://main.tscn -- --auto=standstill --chase --solo --start=2312.5,2875,90 --footlog --shots=<dir> --quit=8

Here `--start=<x>,<z>[,<yaw deg>]` stands the TSF at a point, and `--footlog` prints the soles
against the terrain twice a second.

The hook is cleared when the mission ends. In the lounge and hangar the TSFs stand on their own
floors, and a model whose origin isn't on `ground_fn`'s ground ignores it.
