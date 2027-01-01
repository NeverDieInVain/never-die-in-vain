# NEVER DIE IN VAIN: mod reference, the largest files

The full key tables of the files with more than 150 keys. Their sections, notes and top-level keys are in [MOD_REFERENCE.md](MOD_REFERENCE.md), with how to read the tables. Made from `tools/modkit/mod_reference.json` by `python tools/check_mod_reference.py --write-md`: don't edit it by hand.

<a id="beta-kinds"></a>

### BETA classes: `data/beta_kinds.json`

- **Path:** `data/beta_kinds.json`
- **Status:** mod
- **Patchable:** yes
- **Multiplayer key:** yes
- **New files:** no
- **Read by:** `scripts/beta_kinds.gd:_load`, `scripts/swarm_state.gd:SIZE_K`, `scripts/swarm_state.gd:_kinds_scaled`, `scripts/swarm_state.gd:TURN_DEG`, `scripts/fort_class.gd:BODY_HP`, `scripts/heavy_laser.gd:BODY_HP`, `scripts/weapons.gd:SLUG_COST`, `scripts/weapons.gd:AP_COST`, `scripts/swarm_state.gd:SOAK`, `scripts/swarm_state.gd:PARTS_K`, `scripts/fort_class.gd:SOAK`, `scripts/heavy_laser.gd:SOAK`
- **Docs:** `docs/MODDING.md#beta-classes`, `tools/modkit/README.txt 5b`

The BETA classes' numbers: how tough, fast and big each is, how quickly it turns, what its attacks do and where its armour is. The game's file holds the game's own numbers; a patch changes only what it names.

Notes:

- Read once at launch (BetaKinds; scripts/beta_kinds.gd SPEC holds every key's range) through Mods.read_json: whole-file mods and patch files both work.
- Checked at load: a value out of range goes to the nearest, a non-number or an unknown key is left out (a "_note" inside "kinds" too: harmless, one log line), one "BETA KINDS: ..." line each. Every number that differs from the game's is logged: "BETA KINDS: tank.hp 4.0 (the game's 2.0)".
- Only the keys listed exist: the Laser-class's size, speed and turn on foot, leap reach and the Fort- and Heavy Laser-class's other numbers stay code. The lasers' firing (0.7.12) is kinds.laser.fire and kinds.heavy_laser.fire: switches are the numbers 0 and 1. The HUD's ceiling, the wing and the carrier follow the same numbers.
- The host runs the BETA; the file is in the multiplayer key, so every player needs the same mod.
- Armour a mod may add (0.7.10): every class's soak / soak_floor (a flat amount off each hit on its hit points), the Tank-, Soldier-, Laser- and Grappler-class's parts (front / flank / back / legs, rifle and heavy shares). Parts are settled on the machine that fired, the soak on the host; --armourlog logs each hit they changed.

Example:

```json
{
  "kinds": {
    "tank": {
      "hp": 4.0
    },
    "grappler": {
      "attack": {
        "slam_torso": 70
      }
    }
  }
}
```

| Key | Type | Default | Range | Meaning |
|---|---|---|---|---|
| `about` | `string` | - | - | Not read by the game (a note). |
| `_<comment>` | `any` | - | - | A comment: not read. |
| `classes` | `object` | - | - | A mod's own BETA classes, beside the game's (at most 16). |
| `classes.<class>` | `object` | - | - | One new class, by its id (1 to 32 of a-z, 0-9, _). What it leaves out is its base's. |
| `classes.<class>.base` | `string` | required | one of `tank`, `warrior`, `grappler`, `destroyer`, `laser` | The game's class it is based on: its model, attacks and behaviour. |
| `classes.<class>.name` | `string` | - | - | Its name on the sensor computer and in the MISSION BUILDER, at most 24 letters. Left out: its id. |
| `classes.<class>.tint` | `string` | - | - | Its colour, "#rrggbb", laid over its base's light and dark. |
| `classes.<class>.hp` | `number` | - | 0.1 to 2000 | Hit points. |
| `classes.<class>.speed` | `number` | - | 1 to 60 | Its run, m/s (tank, warrior, grappler). |
| `classes.<class>.damage` | `number` | `1.0` | 0 to 5 | x its base's damage to a TSF (tank, warrior, grappler). |
| `classes.<class>.size` | `number` | `1.0` | 0.75 to 1.35 | x its base's model (not a laser). Only the look: its hit volumes and reach stay its base's. |
| `classes.<class>.fire` | `object` | - | - | Based on laser only: its own share of kinds.laser.fire. Only the six keys below. |
| `classes.<class>.fire.targets` | `object` | - | - | What it fires at. |
| `classes.<class>.fire.sight` | `object` | - | - | What stops it. |
| `classes.<class>.fire.charge_s` | `number` | - | 0.3 to 30 | This class's own kinds.laser.fire.charge_s. Left out: the Laser-class's. |
| `classes.<class>.fire.cooldown_s` | `number` | - | 1 to 300 | This class's own kinds.laser.fire.cooldown_s. Left out: the Laser-class's. |
| `classes.<class>.fire.cooldown_spread_s` | `number` | - | 0 to 120 | This class's own kinds.laser.fire.cooldown_spread_s. Left out: the Laser-class's. |
| `classes.<class>.fire.damage` | `number` | - | 0 to 1000 | This class's own kinds.laser.fire.damage. Left out: the Laser-class's. |
| `classes.<class>.fire.targets.shells` | `number` | - | 0 to 1 | This class's own kinds.laser.fire.targets.shells. Left out: the Laser-class's. |
| `classes.<class>.fire.sight.bodies` | `number` | - | 0 to 1 | This class's own kinds.laser.fire.sight.bodies. Left out: the Laser-class's. |
| `classes.<class>.role` | `string` | - | one of `none`, `spearhead`, `flanker`, `hanger` | What each of them does (tank, warrior, grappler): spearhead out in front, flanker round the side, hanger (tank) hanging back. Left out: its base's mix of them. |
| `classes.<class>.flinch` | `bool` | - | - | Whether a hit staggers it (tank, warrior). Left out: most of them, as its base's. |
| `classes.<class>.armour` | `object` | - | - | Its armour, over its base's. |
| `classes.<class>.armour.soak` | `number` | - | 0 to 100 | A flat amount taken off each hit. |
| `classes.<class>.armour.soak_floor` | `number` | - | 0 to 1 | The share of a hit that always gets through. |
| `classes.<class>.armour.<part>` | `object` | - | one of `front`, `flank`, `back`, `legs` | A part (not a destroyer's). |
| `classes.<class>.armour.<part>.rifle` | `number` | - | 0 to 10 | Share of a 36 mm round that gets through there. |
| `classes.<class>.armour.<part>.heavy` | `number` | - | 0 to 10 | The same for the 120 mm, AP rounds, shells, blasts and blades. |
| `kinds` | `object` | required | - | The BETA classes' numbers; a file without it is skipped (the game's numbers). |
| `kinds.<kind>` | `object` | - | one of `tank`, `warrior`, `grappler`, `destroyer`, `laser`, `fort`, `heavy_laser` | One BETA class (tank = Tank-class, warrior = Soldier-class, fort = Fort-class, heavy_laser = Heavy Laser-class). |
| `kinds.tank.hp` | `number` | `2.0` | 0.1 to 2000 | Hit points. |
| `kinds.tank.speed` | `number` | `22.2` | 1 to 100 | Its run (top speed), m/s. |
| `kinds.tank.size` | `number` | `1.25` | 0.5 to 2 | x its model's size; its hit volumes, reach and spacing follow. |
| `kinds.tank.turn` | `number` | `150.0` | 10 to 720 | How fast it swings round, deg/s. |
| `kinds.tank.attack` | `object` | - | - | The Tank-class's leap and ram. |
| `kinds.tank.attack.wind_min` | `number` | `0.42` | 0.05 to 3 | Shortest crouch before a leap (the tell), s. |
| `kinds.tank.attack.wind_max` | `number` | `0.7` | 0.05 to 3 | Longest crouch before a leap, s. |
| `kinds.tank.attack.leap_cd_min` | `number` | `4.0` | 0 to 30 | Shortest wait after a missed leap, s. |
| `kinds.tank.attack.leap_cd_max` | `number` | `8.0` | 0 to 30 | Longest wait after a missed leap, s. |
| `kinds.tank.attack.ram_dmg` | `number` | `1.0` | 0 to 100 | Damage to a TSF's legs ramming through one (plus ram_dmg_v x the speed). |
| `kinds.tank.attack.ram_dmg_v` | `number` | `0.06` | 0 to 2 | Extra ram damage per m/s of impact speed. |
| `kinds.tank.armour` | `object` | - | - | How rounds go through it, and the soak and parts a mod may give it. |
| `kinds.tank.armour.slug_cost` | `number` | `0.25` | 0 to 20 | Share of the hand gun's 120 mm slug's energy (1.0 at the muzzle) spent going through one. |
| `kinds.tank.armour.ap_cost` | `number` | `0.3` | 0 to 20 | The same for the pintle cannons' AP rounds (a round with under 0.12 left stops). |
| `kinds.tank.armour.soak` | `number` | `0.0` | 0 to 100 | A flat amount taken off each hit on its hit points, after its other armour's shares (a 36 mm round does 1.5). |
| `kinds.tank.armour.soak_floor` | `number` | `0.0` | 0 to 1 | The share of a hit that always gets through, however big the soak. |
| `kinds.tank.armour.front.rifle` | `number` | `1.0` | 0 to 10 | Share of a 36 mm (or other light) round's damage on its front (its line within 45 degrees of head on). |
| `kinds.tank.armour.front.heavy` | `number` | `1.0` | 0 to 10 | Share of the 120 mm, AP rounds, shells, blasts and blades on its front (its line within 45 degrees of head on). |
| `kinds.tank.armour.flank.rifle` | `number` | `1.0` | 0 to 10 | Share of a 36 mm (or other light) round's damage on its flank (between the front and the back). |
| `kinds.tank.armour.flank.heavy` | `number` | `1.0` | 0 to 10 | Share of the 120 mm, AP rounds, shells, blasts and blades on its flank (between the front and the back). |
| `kinds.tank.armour.back.rifle` | `number` | `1.0` | 0 to 10 | Share of a 36 mm (or other light) round's damage on its back (its line within 45 degrees of straight behind). |
| `kinds.tank.armour.back.heavy` | `number` | `1.0` | 0 to 10 | Share of the 120 mm, AP rounds, shells, blasts and blades on its back (its line within 45 degrees of straight behind). |
| `kinds.tank.armour.legs.rifle` | `number` | `1.0` | 0 to 10 | Share of a 36 mm (or other light) round's damage on its legs (a round through the lower part of it, from any side; not a blast's). |
| `kinds.tank.armour.legs.heavy` | `number` | `1.0` | 0 to 10 | Share of the 120 mm, AP rounds, shells, blasts and blades on its legs (a round through the lower part of it, from any side; not a blast's). |
| `kinds.warrior.hp` | `number` | `1.0` | 0.1 to 2000 | Hit points. |
| `kinds.warrior.speed` | `number` | `13.0` | 1 to 100 | Its run (top speed), m/s. |
| `kinds.warrior.size` | `number` | `1.0` | 0.5 to 2 | x its model's size; its hit volumes, reach and spacing follow. |
| `kinds.warrior.turn` | `number` | `200.0` | 10 to 720 | How fast it swings round, deg/s. |
| `kinds.warrior.attack` | `object` | - | - | The Soldier-class's bite. |
| `kinds.warrior.attack.bite` | `number` | `6.0` | 0 to 100 | Its bite on a pilot on foot or an allied unit. |
| `kinds.warrior.armour` | `object` | - | - | How rounds go through it, and the soak and parts a mod may give it. |
| `kinds.warrior.armour.slug_cost` | `number` | `0.2` | 0 to 20 | Share of the hand gun's 120 mm slug's energy (1.0 at the muzzle) spent going through one. |
| `kinds.warrior.armour.ap_cost` | `number` | `0.2` | 0 to 20 | The same for the pintle cannons' AP rounds (a round with under 0.12 left stops). |
| `kinds.warrior.armour.soak` | `number` | `0.0` | 0 to 100 | A flat amount taken off each hit on its hit points, after its other armour's shares (a 36 mm round does 1.5). |
| `kinds.warrior.armour.soak_floor` | `number` | `0.0` | 0 to 1 | The share of a hit that always gets through, however big the soak. |
| `kinds.warrior.armour.front.rifle` | `number` | `1.0` | 0 to 10 | Share of a 36 mm (or other light) round's damage on its front (its line within 45 degrees of head on). |
| `kinds.warrior.armour.front.heavy` | `number` | `1.0` | 0 to 10 | Share of the 120 mm, AP rounds, shells, blasts and blades on its front (its line within 45 degrees of head on). |
| `kinds.warrior.armour.flank.rifle` | `number` | `1.0` | 0 to 10 | Share of a 36 mm (or other light) round's damage on its flank (between the front and the back). |
| `kinds.warrior.armour.flank.heavy` | `number` | `1.0` | 0 to 10 | Share of the 120 mm, AP rounds, shells, blasts and blades on its flank (between the front and the back). |
| `kinds.warrior.armour.back.rifle` | `number` | `1.0` | 0 to 10 | Share of a 36 mm (or other light) round's damage on its back (its line within 45 degrees of straight behind). |
| `kinds.warrior.armour.back.heavy` | `number` | `1.0` | 0 to 10 | Share of the 120 mm, AP rounds, shells, blasts and blades on its back (its line within 45 degrees of straight behind). |
| `kinds.warrior.armour.legs.rifle` | `number` | `1.0` | 0 to 10 | Share of a 36 mm (or other light) round's damage on its legs (a round through the lower part of it, from any side; not a blast's). |
| `kinds.warrior.armour.legs.heavy` | `number` | `1.0` | 0 to 10 | Share of the 120 mm, AP rounds, shells, blasts and blades on its legs (a round through the lower part of it, from any side; not a blast's). |
| `kinds.grappler.hp` | `number` | `6.0` | 0.1 to 2000 | Hit points. |
| `kinds.grappler.speed` | `number` | `30.0` | 1 to 100 | Its run (top speed), m/s. |
| `kinds.grappler.size` | `number` | `0.95` | 0.5 to 2 | x its model's size; its hit volumes, reach and spacing follow. |
| `kinds.grappler.turn` | `number` | `450.0` | 10 to 720 | How fast it swings round, deg/s. |
| `kinds.grappler.attack` | `object` | - | - | The Grappler-class's blows (damage on a TSF's parts: torso 150, head / arms / legs 100, pintles 60). |
| `kinds.grappler.attack.slam_torso` | `number` | `55.0` | 0 to 1000 | The two-claw slam on a standing TSF's hull. |
| `kinds.grappler.attack.slam_down_torso` | `number` | `60.0` | 0 to 1000 | The slam on the hull of a TSF already down. |
| `kinds.grappler.attack.slam_leg` | `number` | `36.0` | 0 to 1000 | The slam on each leg. |
| `kinds.grappler.attack.slam_pintle` | `number` | `18.0` | 0 to 1000 | The slam on each shoulder pintle. |
| `kinds.grappler.attack.swipe_arm` | `number` | `62.0` | 0 to 1000 | The swipe on the arm on the side it lands. |
| `kinds.grappler.attack.swipe_torso` | `number` | `24.0` | 0 to 1000 | The swipe on the hull's flank. |
| `kinds.grappler.attack.swipe_head` | `number` | `34.0` | 0 to 1000 | The swipe on the head (on some full blows). |
| `kinds.grappler.attack.swipe_pintle` | `number` | `26.0` | 0 to 1000 | The swipe on the pintle on that side. |
| `kinds.grappler.attack.pounce_pin` | `number` | `18.0` | 0 to 1000 | The hull when a pounce drags a machine down. |
| `kinds.grappler.attack.ally_slam` | `number` | `120.0` | 0 to 5000 | One slam on an allied vehicle or a defence. |
| `kinds.grappler.attack.ally_swipe` | `number` | `60.0` | 0 to 5000 | One swipe on an allied vehicle or a defence. |
| `kinds.grappler.armour` | `object` | - | - | Its claws, how rounds go through it, and the soak and parts a mod may give it. |
| `kinds.grappler.armour.claw_hp` | `number` | `12.0` | 0.5 to 500 | Each claw's HP (part of a round through a claw reaches the body). |
| `kinds.grappler.armour.slug_cost` | `number` | `0.5` | 0 to 20 | Share of the hand gun's 120 mm slug's energy (1.0 at the muzzle) spent going through one. |
| `kinds.grappler.armour.ap_cost` | `number` | `0.6` | 0 to 20 | The same for the pintle cannons' AP rounds (a round with under 0.12 left stops). |
| `kinds.grappler.armour.soak` | `number` | `0.0` | 0 to 100 | A flat amount taken off each hit on its hit points, after its other armour's shares (a 36 mm round does 1.5). |
| `kinds.grappler.armour.soak_floor` | `number` | `0.0` | 0 to 1 | The share of a hit that always gets through, however big the soak. |
| `kinds.grappler.armour.front.rifle` | `number` | `1.0` | 0 to 10 | Share of a 36 mm (or other light) round's damage on its front (its line within 45 degrees of head on). |
| `kinds.grappler.armour.front.heavy` | `number` | `1.0` | 0 to 10 | Share of the 120 mm, AP rounds, shells, blasts and blades on its front (its line within 45 degrees of head on). |
| `kinds.grappler.armour.flank.rifle` | `number` | `1.0` | 0 to 10 | Share of a 36 mm (or other light) round's damage on its flank (between the front and the back). |
| `kinds.grappler.armour.flank.heavy` | `number` | `1.0` | 0 to 10 | Share of the 120 mm, AP rounds, shells, blasts and blades on its flank (between the front and the back). |
| `kinds.grappler.armour.back.rifle` | `number` | `1.0` | 0 to 10 | Share of a 36 mm (or other light) round's damage on its back (its line within 45 degrees of straight behind). |
| `kinds.grappler.armour.back.heavy` | `number` | `1.0` | 0 to 10 | Share of the 120 mm, AP rounds, shells, blasts and blades on its back (its line within 45 degrees of straight behind). |
| `kinds.grappler.armour.legs.rifle` | `number` | `1.0` | 0 to 10 | Share of a 36 mm (or other light) round's damage on its legs (a round through the lower part of it, from any side; not a blast's). |
| `kinds.grappler.armour.legs.heavy` | `number` | `1.0` | 0 to 10 | Share of the 120 mm, AP rounds, shells, blasts and blades on its legs (a round through the lower part of it, from any side; not a blast's). |
| `kinds.destroyer.hp` | `number` | `60.0` | 0.1 to 2000 | Hit points. |
| `kinds.destroyer.speed` | `number` | `56.0` | 5 to 100 | Its run (top speed), m/s. |
| `kinds.destroyer.size` | `number` | `1.0` | 0.5 to 2 | x its model's size; its hit volumes, reach and spacing follow. |
| `kinds.destroyer.accel` | `number` | `28.0` | 1 to 100 | Its charge's acceleration off the mark, m/s2. |
| `kinds.destroyer.accel_top` | `number` | `10.0` | 1 to 100 | Its acceleration near its top speed, m/s2. |
| `kinds.destroyer.brake` | `number` | `5.0` | 0.5 to 50 | How hard it brakes after overshooting, m/s2. |
| `kinds.destroyer.turn` | `number` | `4.0` | 0.5 to 60 | Its turn at speed, deg/s. |
| `kinds.destroyer.turn_slow` | `number` | `24.0` | 1 to 180 | Its turn at a crawl, deg/s. |
| `kinds.destroyer.attack` | `object` | - | - | Its trample. |
| `kinds.destroyer.attack.trample_v` | `number` | `10.0` | 0 to 100 | Above this speed it tramples a machine in its path instead of shoving it, m/s. |
| `kinds.destroyer.armour` | `object` | - | - | Its damage zones: each zone's share of a 36 mm round (rifle) and of the 120 mm, shells and blasts (heavy); and a soak. |
| `kinds.destroyer.armour.crest` | `object` | - | - | Damage share on the armoured front leaves. |
| `kinds.destroyer.armour.crest.rifle` | `number` | `0.02` | 0 to 10 | Share of a 36 mm round's damage on the armoured front leaves. |
| `kinds.destroyer.armour.crest.heavy` | `number` | `0.05` | 0 to 10 | Share of the 120 mm, shells and blasts on the armoured front leaves. |
| `kinds.destroyer.armour.flank` | `object` | - | - | Damage share on the body under the side leaves. |
| `kinds.destroyer.armour.flank.rifle` | `number` | `0.35` | 0 to 10 | Share of a 36 mm round's damage on the body under the side leaves. |
| `kinds.destroyer.armour.flank.heavy` | `number` | `1.0` | 0 to 10 | Share of the 120 mm, shells and blasts on the body under the side leaves. |
| `kinds.destroyer.armour.back` | `object` | - | - | Damage share on the bare back behind the crest. |
| `kinds.destroyer.armour.back.rifle` | `number` | `1.0` | 0 to 10 | Share of a 36 mm round's damage on the bare back behind the crest. |
| `kinds.destroyer.armour.back.heavy` | `number` | `1.5` | 0 to 10 | Share of the 120 mm, shells and blasts on the bare back behind the crest. |
| `kinds.destroyer.armour.legs` | `object` | - | - | Damage share on the legs. |
| `kinds.destroyer.armour.legs.rifle` | `number` | `0.5` | 0 to 10 | Share of a 36 mm round's damage on the legs. |
| `kinds.destroyer.armour.legs.heavy` | `number` | `1.0` | 0 to 10 | Share of the 120 mm, shells and blasts on the legs. |
| `kinds.destroyer.armour.belly` | `object` | - | - | Damage share on the belly between the legs. |
| `kinds.destroyer.armour.belly.rifle` | `number` | `0.8` | 0 to 10 | Share of a 36 mm round's damage on the belly between the legs. |
| `kinds.destroyer.armour.belly.heavy` | `number` | `1.25` | 0 to 10 | Share of the 120 mm, shells and blasts on the belly between the legs. |
| `kinds.destroyer.armour.crest_slug_square` | `number` | `0.25` | 0 to 10 | Share of the 120 mm slug striking the crest square on. |
| `kinds.destroyer.armour.side_back_ttk` | `number` | `0.7` | 0.1 to 10 | Time to kill from the flank and back against the zones alone, x (0.7: 30 % quicker). |
| `kinds.destroyer.armour.slug_cost` | `number` | `0.8` | 0 to 20 | Share of the hand gun's 120 mm slug's energy (1.0 at the muzzle) spent going through one. |
| `kinds.destroyer.armour.ap_cost` | `number` | `9.0` | 0 to 20 | The same for the pintle cannons' AP rounds (a round with under 0.12 left stops). |
| `kinds.destroyer.armour.soak` | `number` | `0.0` | 0 to 100 | A flat amount taken off each hit on its hit points, after its other armour's shares (a 36 mm round does 1.5). |
| `kinds.destroyer.armour.soak_floor` | `number` | `0.0` | 0 to 1 | The share of a hit that always gets through, however big the soak. |
| `kinds.laser.hp` | `number` | `3.0` | 0.1 to 2000 | Hit points. |
| `kinds.laser.armour` | `object` | - | - | How rounds go through it, and the soak and parts a mod may give it. |
| `kinds.laser.armour.slug_cost` | `number` | `0.25` | 0 to 20 | Share of the hand gun's 120 mm slug's energy (1.0 at the muzzle) spent going through one. |
| `kinds.laser.armour.ap_cost` | `number` | `0.35` | 0 to 20 | The same for the pintle cannons' AP rounds (a round with under 0.12 left stops). |
| `kinds.laser.armour.soak` | `number` | `0.0` | 0 to 100 | A flat amount taken off each hit on its hit points, after its other armour's shares (a 36 mm round does 1.5). |
| `kinds.laser.armour.soak_floor` | `number` | `0.0` | 0 to 1 | The share of a hit that always gets through, however big the soak. |
| `kinds.laser.armour.front.rifle` | `number` | `1.0` | 0 to 10 | Share of a 36 mm (or other light) round's damage on its front (its line within 45 degrees of head on). |
| `kinds.laser.armour.front.heavy` | `number` | `1.0` | 0 to 10 | Share of the 120 mm, AP rounds, shells, blasts and blades on its front (its line within 45 degrees of head on). |
| `kinds.laser.armour.flank.rifle` | `number` | `1.0` | 0 to 10 | Share of a 36 mm (or other light) round's damage on its flank (between the front and the back). |
| `kinds.laser.armour.flank.heavy` | `number` | `1.0` | 0 to 10 | Share of the 120 mm, AP rounds, shells, blasts and blades on its flank (between the front and the back). |
| `kinds.laser.armour.back.rifle` | `number` | `1.0` | 0 to 10 | Share of a 36 mm (or other light) round's damage on its back (its line within 45 degrees of straight behind). |
| `kinds.laser.armour.back.heavy` | `number` | `1.0` | 0 to 10 | Share of the 120 mm, AP rounds, shells, blasts and blades on its back (its line within 45 degrees of straight behind). |
| `kinds.laser.armour.legs.rifle` | `number` | `1.0` | 0 to 10 | Share of a 36 mm (or other light) round's damage on its legs (a round through the lower part of it, from any side; not a blast's). |
| `kinds.laser.armour.legs.heavy` | `number` | `1.0` | 0 to 10 | Share of the 120 mm, AP rounds, shells, blasts and blades on its legs (a round through the lower part of it, from any side; not a blast's). |
| `kinds.laser.fire` | `object` | - | - | How it picks targets, charges, aims and fires. |
| `kinds.laser.fire.charge_s` | `number` | `2.5` | 0.3 to 30 | Seconds it has a TSF in sight before it fires. |
| `kinds.laser.fire.cooldown_s` | `number` | `12.0` | 1 to 300 | Seconds a Laser-class rests after a shot. A mission with its own rest keeps it, times this / 12. |
| `kinds.laser.fire.cooldown_spread_s` | `number` | `0.0` | 0 to 120 | Up to this many more seconds of rest, different each shot. |
| `kinds.laser.fire.group_gap_s` | `number` | `0.0` | 0 to 60 | After one of a group fires, the rest of that group hold their fire this long. 0: no wait. |
| `kinds.laser.fire.beam_s` | `number` | `0.2` | 0.05 to 1 | Seconds the beam takes to burn through (every BETA laser's). |
| `kinds.laser.fire.damage` | `number` | `150.0` | 0 to 1000 | A beam's damage to a TSF. 150 or more kills at once, less comes off its hull. |
| `kinds.laser.fire.turn` | `number` | `35.0` | 2 to 720 | Degrees a second a Laser-class turns its eyes onto a target. |
| `kinds.laser.fire.cone` | `number` | `25.0` | 1 to 180 | It charges with the target within this many degrees of its aim. |
| `kinds.laser.fire.range` | `number` | `12000.0` | 500 to 40000 | How far it fires at TSFs, m. A mission with its own range keeps it. |
| `kinds.laser.fire.range_fade` | `number` | `2000.0` | 1 to 20000 | Over the last this many m of its range the ceiling opens up. |
| `kinds.laser.fire.lost_rate` | `number` | `1.5` | 0.1 to 20 | Seconds of charge it loses each second with its target out of sight. |
| `kinds.laser.fire.masked_rate` | `number` | `0.35` | 0 to 20 | Share of the charge that still builds with BETA in its line. 0: none. |
| `kinds.laser.fire.grace_s` | `number` | `0.0` | 0 to 20 | Its charge holds this long after it loses sight of its target, then drops. |
| `kinds.laser.fire.targets` | `object` | - | - | What it fires at. |
| `kinds.laser.fire.targets.tsf_first` | `number` | `1.0` | 0 to 1 | 1: a Laser-class with a TSF over its line lets shells by. 0: it takes either. |
| `kinds.laser.fire.targets.busy_s` | `number` | `1.0` | 0 to 30 | How long after it last had a TSF over its line it still counts as busy with it, s. |
| `kinds.laser.fire.targets.shells` | `number` | `1.0` | 0 to 1 | How often a look at a shell, rocket, supply container or missile is a try at it. 0: they let them all by, 1: always. Each sort has its own under ordnance. |
| `kinds.laser.fire.targets.shell_range` | `number` | `4500.0` | 100 to 40000 | How far off they shoot down shells and rockets, m. |
| `kinds.laser.fire.targets.ships` | `number` | `1.0` | 0 to 1 | 1: they fire at a mission's ships. |
| `kinds.laser.fire.targets.installations` | `number` | `1.0` | 0 to 1 | 1: they fire at a mission's installations. |
| `kinds.laser.fire.targets.installation_gap_min` | `number` | `12.0` | 1 to 600 | Shortest wait between shots at installations, s. |
| `kinds.laser.fire.targets.installation_gap_max` | `number` | `20.0` | 1 to 600 | Longest wait between shots at installations, s. |
| `kinds.laser.fire.ordnance` | `object` | - | - | What they shoot down besides TSFs. |
| `kinds.laser.fire.ordnance.rockets` | `number` | `1.0` | 0 to 1 | How often a look at a rocket is a try at it. 0 never, 1 always. Times targets.shells. |
| `kinds.laser.fire.ordnance.chaff_shells` | `number` | `1.0` | 0 to 1 | The same for the anti-laser shells that burst into chaff. |
| `kinds.laser.fire.ordnance.containers` | `number` | `1.0` | 0 to 1 | The same for supply containers on their way in. |
| `kinds.laser.fire.ordnance.missiles` | `number` | `0.0` | 0 to 1 | The same for pilots' homing missiles, which only mods have. The game's own Laser-class let them by. |
| `kinds.laser.fire.ordnance.tries` | `number` | `4.0` | 1 to 12 | How many of the nearest charged Laser-class check their line to each one. More costs more. |
| `kinds.laser.fire.ordnance.rest` | `number` | `1.0` | 0.25 to 10 | Times its rest after a shot at one. |
| `kinds.laser.fire.ordnance.low` | `number` | `0.0` | 0 to 5000 | They leave alone any lower than this above the ground, m. |
| `kinds.laser.fire.ordnance.envelope` | `number` | `1.0` | 0 to 1 | 1: the ceiling's envelope protects them as it does a TSF. 0: only hills do. |
| `kinds.laser.fire.ordnance.bodies` | `number` | `1.0` | 0 to 1 | 1: they hold their fire for BETA in the way. 0: they fire at ordnance through them. |
| `kinds.laser.fire.ceiling` | `object` | - | - | How high you can be. |
| `kinds.laser.fire.ceiling.ops` | `number` | `100.0` | 10 to 5000 | The ceiling with no Laser-class about, m above the ground. A mission's own stands. |
| `kinds.laser.fire.ceiling.floor` | `number` | `10.0` | -1 to 500 | Nothing this low is fired at, m above the ground. -1: a TSF standing on the ground can be. |
| `kinds.laser.fire.ceiling.floor_top` | `number` | `20.0` | 0 to 500 | The ceiling the HUD shows is never lower than this in sight of one, m above the ground. |
| `kinds.laser.fire.ceiling.blend` | `number` | `24.0` | 1 to 200 | How softly the ceilings of several Laser-class run into each other, m. |
| `kinds.laser.fire.ceiling.envelope` | `number` | `1.0` | 0 to 1 | 1: near the ground they can only fire over a height that rises with distance (the envelope). 0: no envelope, a clear line is enough. |
| `kinds.laser.fire.ceiling.envelope_height` | `number` | `150.0` | 0 to 5000 | The envelope's height far away, m. |
| `kinds.laser.fire.ceiling.envelope_length` | `number` | `1100.0` | 50 to 50000 | How fast the envelope rises with distance, m. Bigger: slower, so they fire lower. |
| `kinds.laser.fire.ceiling.near_k` | `number` | `0.27` | 0 to 1 | Share of the envelope's height close to them. |
| `kinds.laser.fire.ceiling.near_from` | `number` | `1000.0` | 0 to 40000 | That share holds out to this distance, m. |
| `kinds.laser.fire.ceiling.near_to` | `number` | `3000.0` | 1 to 40000 | From this distance on the whole envelope counts, m. |
| `kinds.laser.fire.ceiling.point_blank` | `number` | `100.0` | 0 to 5000 | Within this distance there is no safe height, m. 0: no such rule. |
| `kinds.laser.fire.ceiling.point_blank_crowd` | `number` | `25.0` | 0 to 60 | Point blank doesn't count for a TSF with BETA this close round it, m. |
| `kinds.laser.fire.sight` | `object` | - | - | What hides you from it. |
| `kinds.laser.fire.sight.ground` | `number` | `1.0` | 0 to 1 | 1: hills, buildings and trees hide you. 0: they see through everything. The ceiling follows. |
| `kinds.laser.fire.sight.buildings` | `number` | `1.0` | 0 to 1 | 1: buildings hide you from it (THE SEAWALL's concrete goes with ground). 0: only hills, trees and that wall do. |
| `kinds.laser.fire.sight.trees` | `number` | `0.85` | 0 to 3 | How much of a wood's height hides you. 0: trees hide nothing. |
| `kinds.laser.fire.sight.eye` | `number` | `6.0` | 1 to 60 | Height of its eye above the ground, m. Higher sees over more. |
| `kinds.laser.fire.sight.near_eye` | `number` | `40.0` | 1 to 500 | Ground this close to its eye never blocks its line, m. |
| `kinds.laser.fire.sight.near_target` | `number` | `30.0` | 1 to 500 | Ground this close to its target never blocks its line, m. Bigger: hiding behind a wall stops working. |
| `kinds.laser.fire.sight.bodies` | `number` | `1.0` | 0 to 1 | Share of the Laser-class that hold their fire for BETA in the way. 1: all. 0: none, they fire through them. |
| `kinds.laser.fire.sight.bodies_margin` | `number` | `3.0` | 0 to 12 | How near a BETA's body the beam's line may pass, m. Bigger: they hold their fire more. |
| `kinds.laser.fire.sight.bodies_contact` | `number` | `8.0` | 0 to 20 | BETA this close to the target count as in the way, m. |
| `kinds.laser.fire.sight.bodies_ends` | `number` | `320.0` | 50 to 1500 | BETA are looked for this far from each end of the line, m. Bigger costs more. |
| `kinds.fort.hp` | `number` | `1500.0` | 10 to 20000 | Hit points. |
| `kinds.fort.attack` | `object` | - | - | The Fort-class's cord. |
| `kinds.fort.attack.slam` | `number` | `30.0` | 0 to 1000 | The cord's slam on a TSF's hull. |
| `kinds.fort.armour` | `object` | - | - | Its knees, hide and soak. |
| `kinds.fort.armour.knee_hp` | `number` | `120.0` | 1 to 5000 | Each knee's HP. |
| `kinds.fort.armour.hide_k` | `number` | `0.5` | 0 to 10 | Share of a hit on its hide while it stands (down: all of it). |
| `kinds.fort.armour.leg_k` | `number` | `0.35` | 0 to 10 | Share of a hit on a leg (not the knee) that reaches its knee. |
| `kinds.fort.armour.soak` | `number` | `0.0` | 0 to 100 | A flat amount taken off each hit on its hit points, after its other armour's shares (a 36 mm round does 1.5). |
| `kinds.fort.armour.soak_floor` | `number` | `0.0` | 0 to 1 | The share of a hit that always gets through, however big the soak. |
| `kinds.heavy_laser.hp` | `number` | `600.0` | 10 to 20000 | Hit points. |
| `kinds.heavy_laser.armour` | `object` | - | - | Its hide, eye and soak. |
| `kinds.heavy_laser.armour.hide_k` | `number` | `0.25` | 0 to 10 | Share of a lighter round's damage on its hide. |
| `kinds.heavy_laser.armour.eye_k` | `number` | `5.0` | 0 to 50 | x a round's damage in its eye (the weak spot). |
| `kinds.heavy_laser.armour.heavy_dmg` | `number` | `5.0` | 0 to 1000 | A round this hard or harder (57 mm, 120 mm) counts in full on its hide. |
| `kinds.heavy_laser.armour.soak` | `number` | `0.0` | 0 to 100 | A flat amount taken off each hit on its hit points, after its other armour's shares (a 36 mm round does 1.5). |
| `kinds.heavy_laser.armour.soak_floor` | `number` | `0.0` | 0 to 1 | The share of a hit that always gets through, however big the soak. |
| `kinds.heavy_laser.fire` | `object` | - | - | How it picks targets, charges, aims and fires. |
| `kinds.heavy_laser.fire.charge_s` | `number` | `4.0` | 1 to 60 | Seconds it charges at a TSF before it fires. |
| `kinds.heavy_laser.fire.cooldown_s` | `number` | `45.0` | 3 to 600 | Seconds it rests after a shot at a TSF. |
| `kinds.heavy_laser.fire.cooldown_spread_s` | `number` | `0.0` | 0 to 300 | Up to this many more seconds of rest, at random. |
| `kinds.heavy_laser.fire.first_s` | `number` | `3.0` | 0 to 600 | Seconds before its first charge. |
| `kinds.heavy_laser.fire.drop_s` | `number` | `0.0` | 0 to 60 | It gives its charge up once its target has been out of sight this long. 0: never, it fires where they were. |
| `kinds.heavy_laser.fire.damage` | `number` | `150.0` | 0 to 1000 | A beam's damage to a TSF. 150 or more kills at once, less comes off its hull. |
| `kinds.heavy_laser.fire.range` | `number` | `40000.0` | 500 to 40000 | How far it fires at a TSF above its deck, m. |
| `kinds.heavy_laser.fire.low_range` | `number` | `3000.0` | 0 to 40000 | How far it fires at one below its deck, m. |
| `kinds.heavy_laser.fire.targets` | `object` | - | - | What it fires at. |
| `kinds.heavy_laser.fire.targets.players` | `number` | `1.0` | 0 to 10 | How much it wants players. 2: as if they were half as far off. 0: it never picks them. |
| `kinds.heavy_laser.fire.targets.wing` | `number` | `1.0` | 0 to 10 | The same for AI wingmen. |
| `kinds.heavy_laser.fire.targets.flyers_first` | `number` | `1.0` | 0 to 1 | 1: TSFs above its deck before the ones below it. |
| `kinds.heavy_laser.fire.targets.ships` | `number` | `1.0` | 0 to 1 | 1: it fires at a mission's ships. |
| `kinds.heavy_laser.fire.targets.ships_first` | `number` | `0.0` | 0 to 1 | 1: ships before TSFs. |
| `kinds.heavy_laser.fire.targets.ship_charge_s` | `number` | `12.0` | 1 to 120 | Seconds it charges at a ship. |
| `kinds.heavy_laser.fire.targets.ship_cooldown_s` | `number` | `160.0` | 3 to 1200 | Seconds it rests after a shot at a ship. A mission with its own keeps it, times this / 160. |
| `kinds.heavy_laser.fire.targets.ship_spoil` | `number` | `30.0` | 1 to 10000 | Damage to it while it charges at a ship that makes it give up. |
| `kinds.heavy_laser.fire.ceiling` | `object` | - | - | How high you can be. |
| `kinds.heavy_laser.fire.ceiling.deck` | `number` | `30.0` | 0 to 1000 | Its deck, m above the ground: a TSF above it can be hit from `range` away, one below it only from `low_range`. |
| `kinds.heavy_laser.fire.ceiling.height_cap` | `number` | `100.0` | 0 to 20000 | A TSF higher than this above the ground is out of its reach, m. Never less than the deck. |
| `kinds.heavy_laser.fire.sight` | `object` | - | - | What hides you from it. |
| `kinds.heavy_laser.fire.sight.ground` | `number` | `1.0` | 0 to 1 | 1: hills hide you from it. |
| `kinds.heavy_laser.fire.sight.buildings` | `number` | `1.0` | 0 to 1 | 1: buildings hide you from it. |
| `kinds.heavy_laser.fire.sight.bodies` | `number` | `0.0` | 0 to 1 | 1: it holds its fire for BETA in the way. |
| `kinds.heavy_laser.fire.sight.look_s` | `number` | `0.25` | 0.1 to 5 | How often it checks that it still sees its target while it charges, s. |
| `kinds.heavy_laser.fire.sight.near_eye` | `number` | `10.0` | 1 to 300 | Ground this close to its eye never blocks its line, m. |
| `kinds.heavy_laser.fire.sight.near_target` | `number` | `12.0` | 1 to 300 | Ground this close to its target never blocks its line, m. |

<a id="pilot-pool"></a>

### Generated pilots: callsigns, voices, barks: `data/pilot_pool.json`

- **Path:** `data/pilot_pool.json`
- **Status:** content
- **Patchable:** yes
- **Multiplayer key:** yes
- **New files:** no
- **Read by:** `scripts/pilot_gen.gd:pool`, `scripts/pilot_gen.gd:generate`, `scripts/pilot_gen.gd:_revoice`, `scripts/pilot_gen.gd:voice_def`, `scripts/pilot_gen.gd:_playtest_wing`, `scripts/pilot_gen.gd:welcome_steps`, `scripts/pilot_gen.gd:_def_of`, `scripts/pilot_radio.gd:warm`, `scripts/pilot_radio.gd:pick`, `scripts/pilot_radio.gd:_freshest`, `scripts/pilot_radio.gd:_lookup`, `scripts/pilot_radio.gd:line_for`, `scripts/pilot_radio.gd:build`, `scripts/pilot_radio.gd:_intensity`, `scripts/pilot_radio.gd:_banter`, `scripts/pilot_radio.gd:_banter_player`, `scripts/pilot_radio.gd:_when_ok`, `scripts/other_wing.gd:_build`, `scripts/pilots.gd:pool_callsigns`, `scripts/callsign_picker.gd:_groups`, `scripts/romance_gen.gd:profile`, `scripts/board_wing_tabs.gd:_pers`, `scripts/board_wing_tabs.gd:_recruit`, `scripts/char_chat.gd:system_prompt`, `scripts/char_chat.gd:board_talk_steps`, `scripts/dev_flags.gd:gen_take`, `scripts/dev_flags.gd:_describe`, `scripts/dev_flags.gd:_voice_of`, `scripts/bark_repeat_test.gd:run`, `scripts/radio_gating_test.gd:run`
- **Docs:** `docs/pilot_gen.md (Data: data/pilot_pool.json, Audio, Radio, Banter)`, `docs/player_callsigns.md`, `docs/radio_callsigns.md`, `docs/voices.md`

Everything the generated wingmates are made from: callsigns, the voice pool, personalities, faces, colours, names and ranks for new recruits, plus the bark set they say on the radio, which game radio lines they speak, and their lull banter. Changing it changes who gets recruited and what they say; existing pilots keep their callsign, face and name.

Notes:

- Patches work (every reader goes through Mods.read_json, read once and kept). callsigns[] and voices[] have no "id", so __merge_by_id can't target them: a patch that changes either gives the whole list. banter[] exchanges have an id and merge by it; lines, map, personalities, portraits and names are objects keyed by id: a patch adds or changes single entries.
- Everything a pilot says is a clip in its voice's bank: `audio/pilots/<key>.wav` (mono 8/16-bit PCM or QOA) + `<key>.json` ({"clips": {clip: [first sample, samples]}}): `line_<line_id>`, `name_/namec_/names_<CALLSIGN>`, `to_<wing><n>_<calm|urgent|scream>`, from_..., to_cp_*. Text without recorded clips is silent: a new line id or category says nothing until every voice records it; a new callsign is called by slot ("Taka-2") on the radio and only shown in Kurenai's welcome subtitle (her clips: `audio/briefing/names/<callsign>.ogg`); a voice with no bank is never drawn while a banked one exists. The clips come from the voice tools (tools/voice/pilotgen.mjs, ElevenLabs), not in the kit.
- A NEW sound or picture at a path the game hasn't got isn't loaded from a plain file yet (MODDING.md, Replacing a texture or a sound), so a new voice bank or a new portrait needs a Godot export with its .import. Replacing an existing bank's .wav and .json works like any sound.
- Script errors (recruiting breaks) if callsigns, a palette list, an origin's names lists, ranks or a voice's fits is empty, or a line has no en, a map entry no cat, a portrait no body.
- Personality ids: hothead, steady, joker, nervous, grim are also hard-coded in the wing AI (scripts/wingman_state.gd, scripts/wingman_damage.gd, scripts/kill_doctrine.gd).
- data/player_callsigns.json (the campaign's picks) keeps only callsigns on this list. The player's callsign picker cleans a pick to 12 characters of A-Z 0-9 - and spaces (Pilots.clean_callsign): a pool callsign outside that no longer matches and counts as custom.
- Generation is seeded per save: a changed pool changes the recruits a save makes from then on. The roster is the host's; the file is in the multiplayer join key, so everyone needs the same.
- Keys marked not read are for the voice-recording and portrait tools (tools/voice/, tools/portraits/).
- A line id holds a dot: `<category>.<take>` ("kill.a"), so `lines.<line_id>` is one key, not two levels.

Example:

```json
{
  "personalities": {
    "joker": {
      "bio": "Never serious. Not even now."
    }
  },
  "palette": {
    "suit": [
      "#3a6fe0",
      "#c8322e"
    ]
  },
  "banter": {
    "__merge_by_id": [
      {
        "id": "awake",
        "__remove": true
      }
    ]
  }
}
```

| Key | Type | Default | Range | Meaning |
|---|---|---|---|---|
| `_<comment>` | `any` | - | - | A comment: not read. |
| `version` | `int` | - | - | Not read by the game (a note / leftover). |
| `callsigns` | `array<object>` | required | - | The personal callsigns generated pilots are named from, and the list a sortie pilot picks theirs from. Must not be empty. |
| `callsigns[].en` | `string` | required | - | The callsign (upper case, A-Z 0-9 - and single spaces, 12 at most): the name on screen, and the clips each voice says it with (`name_/namec_/names_<EN>`, spaces as _). |
| `callsigns[].ja` | `string` | required | - | Its Japanese form for subtitles when someone is called by it. |
| `callsigns[].style` | `string` | `""` | one of `mil`, `grim`, `jp`, `animal`, `food`, `meme` | Its group in the callsign picker (MILITARY, GRIM, JAPANESE, ANIMAL, FOOD, MEME). Left out: under ALL; another word: not in the picker. grim makes the pilot a little less open to romance, meme and food a little more. |
| `callsigns[].head` | `string` | `""` | one of `chad`, `wojak`, `doomer`, `apu`, `peepo`, `frog`, `doge` | A meme head: an AI pilot with this callsign gets that head and portrait 60% of the time (`assets/portraits/pilot/<head>.png` must exist). frog and doge are the player's only: ignored here. |
| `callsigns[].casual` | `string` | `""` | - | A short form (MAV for MAVERICK) said in calm banter when the voice has the `namec_<EN>` clip; AI chat also calls the player by it among friends. |
| `callsigns[].ja_casual` | `string` | - | - | The short form's Japanese subtitle. Left out: the ja form. |
| `playtest_pin` | `object` | `{}` | - | PLAYTESTING starts (debug scenes): voices a fresh random wing may use besides the active casting. |
| `playtest_pin._<comment>` | `any` | - | - | A comment: not read. |
| `playtest_pin.voices` | `array<string>` | `[]` | - | Voice keys (voices[].key) a PLAYTESTING wing may draw even when they aren't active. |
| `reserved_voices` | `object` | - | - | Not read by the game (a note / leftover). Voices taken out of the pool (story characters' own), for the voice tools; the game re-voices any living pilot whose voice isn't in voices[]. |
| `reserved_voices.<key>` | `string` | - | - | Not read by the game (a note / leftover). |
| `voices` | `array<object>` | required | - | The voices recruits are drawn from, one recorded bank each (`audio/pilots/<key>.wav` + `<key>.json`). The voice decides the pilot's gender and personality. |
| `voices[].key` | `id` | required | - | The voice's id: its bank's file name, kept on each pilot's record. Taking a key out re-voices the living pilots who had it, for good (saved on the base's roster). |
| `voices[].name` | `string` | - | - | Its name in VOICE-LINE FLAG / bug note reports. Left out: the key. |
| `voices[].voice_id` | `string` | - | - | Not read by the game (a note / leftover). The voice tool (tools/voice/pilotgen.mjs) reads it: the ElevenLabs voice. |
| `voices[].gender` | `string` | required | one of `female`, `male` | A recruit with this voice is a woman (female) or a man (male): the body, portrait and given name follow it. |
| `voices[].age` | `string` | - | - | Not read by the game (a note / leftover). A casting note (young, adult, old). |
| `voices[].accent` | `string` | - | - | Not read by the game (a note / leftover). A casting note (ja, en-us...). |
| `voices[].fits` | `array<string>` | required | one of `hothead`, `steady`, `joker`, `nervous`, `grim` | Personalities this voice plays: a recruit with it takes one at random. Must not be empty. |
| `voices[].note` | `string` | - | - | Not read by the game (a note / leftover). |
| `voices[].active` | `bool` | `true` | - | In the casting new recruits are drawn from (only voices with a bank). false: retired: no new recruits get it; pilots who have it keep it. |
| `voices[].player` | `bool` | - | - | Not read by the game (a note / leftover). The voice tool (tools/voice/pilotgen.mjs) reads it: it's also a voice the player can fly with. |
| `voices[].boost` | `string` | - | - | Not read by the game (a note / leftover). The voice tool (tools/voice/pilotgen.mjs) reads it: extra delivery tags for loud takes. |
| `voices[].boost_tier` | `object` | - | - | Not read by the game (a note / leftover). The voice tool (tools/voice/pilotgen.mjs) reads it: extra delivery tags per loudness. |
| `voices[].boost_tier.scream` | `string` | - | - | Not read by the game (a note / leftover). |
| `voices[].boost_tier.shout` | `string` | - | - | Not read by the game (a note / leftover). |
| `voices[].boost_tier.urgent` | `string` | - | - | Not read by the game (a note / leftover). |
| `voices[].boost_combat` | `string` | - | - | Not read by the game (a note / leftover). The voice tool (tools/voice/pilotgen.mjs) reads it: extra tags for lines marked combat. |
| `voices[].audition` | `object` | - | - | Not read by the game (a note / leftover). The 2026-10 audition's scores. |
| `voices[].audition.acting` | `int` | - | - | Not read by the game (a note / leftover). |
| `voices[].audition.emotion` | `int` | - | - | Not read by the game (a note / leftover). |
| `voices[].audition.intensity` | `int` | - | - | Not read by the game (a note / leftover). |
| `voices[].audition.native_source` | `bool` | - | - | Not read by the game (a note / leftover). |
| `voices[].audition.panic` | `int` | - | - | Not read by the game (a note / leftover). |
| `voices[].audition.rank` | `any` | - | - | Not read by the game (a note / leftover). |
| `voices[].audition.score` | `any` | - | - | Not read by the game (a note / leftover). |
| `voices[].audition.scream` | `int` | - | - | Not read by the game (a note / leftover). |
| `voices[].group_pick` | `object` | - | - | Not read by the game (a note / leftover). The voice tool (tools/voice/pilotgen.mjs) reads it: which take of a line group this voice records. |
| `voices[].group_pick.<group>` | `string` | - | - | Not read by the game (a note / leftover). |
| `voices[].line_settings` | `object` | - | - | Not read by the game (a note / leftover). The voice tool (tools/voice/pilotgen.mjs) reads it: recording settings per line category. |
| `voices[].line_settings.<category>` | `object` | - | - | Not read by the game (a note / leftover). |
| `voices[].line_settings.<category>.stability` | `number` | - | - | Not read by the game (a note / leftover). |
| `voices[].retired` | `string` | - | - | Not read by the game (a note / leftover). Why the voice was retired. |
| `voices[].kana` | `bool` | - | - | Not read by the game (a note / leftover). The voice tool (tools/voice/pilotgen.mjs) reads it: Japanese names spelled in hiragana for it. |
| `voices[].tempo` | `number` | - | - | Not read by the game (a note / leftover). The voice tool (tools/voice/pilotgen.mjs) reads it: its takes sped up by this much. |
| `personalities` | `object` | required | - | The personalities a pilot can have. |
| `personalities.<pers>` | `object` | - | one of `hothead`, `steady`, `joker`, `nervous`, `grim` | One personality. Only these five have combat traits (ejecting, self-destruct, kill doctrine); a new id gets the defaults and only takes with no pers. |
| `personalities.<pers>.label` | `string` | `""` | - | Its name on the WING board, the welcome card and the chat sheet. |
| `personalities.<pers>.persona` | `string` | `""` | - | How the AI chat plays a pilot with it. |
| `personalities.<pers>.greet` | `array<string>` | `["..."]` | - | Canned greetings in the lounge chat. |
| `personalities.<pers>.bio` | `string` | `""` | - | One line on the chat sheet and the RECRUITMENT card. |
| `lines` | `object` | required | - | The bark set: everything a generated pilot can say, recorded in each voice's bank. |
| `lines.<line_id>` | `object` | - | - | One take, id `<category>.<take>` (kill.a): the game asks for a category and picks a take this voice has recorded (bank clip `line_<line_id>`); none recorded: silence. |
| `lines.<line_id>._<comment>` | `any` | - | - | A comment: not read. |
| `lines.<line_id>.en` | `string` | required | - | English subtitle; also what the no-repeat check compares. Every line needs it. |
| `lines.<line_id>.ja` | `string` | required | - | Japanese subtitle. |
| `lines.<line_id>.say` | `string` | - | - | Not read by the game (a note / leftover). The voice tool (tools/voice/pilotgen.mjs) reads it: the Japanese words spoken, with tags. |
| `lines.<line_id>.tags` | `string` | `""` | - | Delivery tags for recording; the game only reads them to guess the intensity when intensity is left out (data/radio_lines.json callsigns.intensity_tags), and a [focused] take never yells the callsign. |
| `lines.<line_id>.v4_tag` | `string` | - | - | Not read by the game (a note / leftover). The voice tool (tools/voice/pilotgen.mjs) reads it: tags for the v4 model. |
| `lines.<line_id>.v4_say` | `string` | - | - | Not read by the game (a note / leftover). The voice tool (tools/voice/pilotgen.mjs) reads it: the words for the v4 model. |
| `lines.<line_id>.v4_loud` | `bool` | - | - | Not read by the game (a note / leftover). A note for the v4 recording. |
| `lines.<line_id>.intensity` | `string` | `"calm"` | one of `calm`, `urgent`, `scream` | How it's said: picks the callsign clip (calm namec_, scream names_, else name_) and how tightly the clips join. Left out: guessed from tags, else calm. |
| `lines.<line_id>.to` | `string` | `""` | one of `name`, `slot`, `player`, `pair`, `self`, `leader` | Who it's addressed to, said first by name or slot; left out: no address. |
| `lines.<line_id>.en_tpl` | `string` | - | - | English subtitle when it's addressed: {to} is the name or slot said. |
| `lines.<line_id>.self_id` | `bool` | `false` | - | Adds 'this is &lt;my slot>' after the address (needs the voice's from_ clip). |
| `lines.<line_id>.pers` | `array<string>` | `[]` | one of `hothead`, `steady`, `joker`, `nervous`, `grim` | Personalities this take suits; empty: anyone. A pilot says their own personality's take about 70% of the time. |
| `lines.<line_id>.need` | `string` | `""` | - | When it may be said, comma-separated, all must hold: lost, clean, not_done, lasers, lasers_up, laserjagd, hurt, fought, danger. Left out: always. |
| `lines.<line_id>.theme` | `string` | `""` | - | A topic (sleep, food...): a theme said this sortie isn't brought up again, and one said within 2 sorties ranks lower. |
| `lines.<line_id>.min_gap` | `int` | `4` | - | Chatter categories only: sorties before this take may be heard again. |
| `lines.<line_id>.combat` | `bool` | - | - | Not read by the game (a note / leftover). The voice tool (tools/voice/pilotgen.mjs) reads it: adds the voice's combat tags. |
| `lines.<line_id>.gender` | `string` | - | - | Not read by the game (a note / leftover). The voice tool (tools/voice/pilotgen.mjs) reads it: recorded only by voices of this gender. |
| `lines.<line_id>.group` | `string` | - | - | Not read by the game (a note / leftover). The voice tool (tools/voice/pilotgen.mjs) reads it: each voice records one take of the group. |
| `lines.<line_id>.min_s` | `number` | - | - | Not read by the game (a note / leftover). The voice tool (tools/voice/pilotgen.mjs) reads it: shortest take, s. |
| `lines.<line_id>.max_s` | `number` | - | - | Not read by the game (a note / leftover). The voice tool (tools/voice/pilotgen.mjs) reads it: longest take, s. |
| `lines.<line_id>.trim_level` | `number` | - | - | Not read by the game (a note / leftover). The voice tool (tools/voice/pilotgen.mjs) reads it: trimming. |
| `lines.<line_id>.trim_onset` | `number` | - | - | Not read by the game (a note / leftover). The voice tool (tools/voice/pilotgen.mjs) reads it: trimming. |
| `lines.<line_id>.settings` | `object` | - | - | Not read by the game (a note / leftover). The voice tool (tools/voice/pilotgen.mjs) reads it: ElevenLabs settings for this line. |
| `lines.<line_id>.settings.stability` | `number` | - | - | Not read by the game (a note / leftover). |
| `lines.<line_id>.settings.style` | `number` | - | - | Not read by the game (a note / leftover). |
| `lines.<line_id>.settings.use_speaker_boost` | `bool` | - | - | Not read by the game (a note / leftover). |
| `lines.<line_id>.banter` | `bool` | - | - | Not read by the game (a note / leftover). |
| `map` | `object` | `{}` | - | The game's own radio lines a generated pilot says in their own voice. |
| `map.<radio_id>` | `object` | - | - | A radio line id ({n} = slots 1-7) that, said by a slot a generated pilot flies, becomes a line from the bark set. An id not here: that pilot stays silent. |
| `map.<radio_id>.cat` | `string` | required | - | The category they say (the lines' `<category>`). |
| `map.<radio_id>.target` | `string` | `""` | - | Who a line that names someone names: slot:N (or slot:{n}) or player. Left out: the player's slot. |
| `map.<radio_id>.alt` | `string` | `""` | - | A fallback category when this voice has no take of cat, or all were just said. |
| `banter` | `array<object>` | `[]` | - | Lull chatter in quiet moments. |
| `banter[].id` | `string` | - | - | With an id: two generated pilots trade it (A says a to B by callsign, B replies b, A may close with c); also its key in the cross-sortie memory. Without: an older pair, one pilot to the player (only a is used). |
| `banter[].a` | `string` | required | - | The category A opens with. Each category needs a take `<cat>.a` in the voice's bank. |
| `banter[].b` | `string` | - | - | The category B replies with (exchanges with an id). |
| `banter[].c` | `string` | - | - | A's closing category. |
| `banter[].c_grief` | `string` | `""` | one of `now`, `past` | Gate on the close: now = only after a loss this sortie; past = also an older loss, not once the job's done. |
| `banter[].a_pers` | `array<string>` | - | one of `hothead`, `steady`, `joker`, `nervous`, `grim` | Only when A has one of these personalities. |
| `banter[].b_pers` | `array<string>` | - | one of `hothead`, `steady`, `joker`, `nervous`, `grim` | Only when B has one of these personalities. |
| `banter[].subdued` | `bool` | `false` | - | May play after a loss this sortie; the player never adds a last word. |
| `banter[].relief` | `bool` | `false` | - | For the way home with nobody lost (only these play then); the player's last word is a laugh. |
| `banter[].theme` | `string` | `""` | - | A topic: skipped when it was talked about this sortie. |
| `banter[].when` | `object` | `{}` | - | Conditions, all must hold; any but grief makes it 4x as likely when it fits. |
| `banter[].when.sortie` | `string` | - | - | Only in this sortie type (the mission's sortie, e.g. laserjagd). |
| `banter[].when.stage` | `array<string>` | - | - | Only in these stages (the story beat id's first word: start, find, front, push, arty, rtb...). |
| `banter[].when.fact` | `string` | - | - | Only once a revealed sortie fact contains this text. |
| `banter[].when.hunt_done` | `bool` | - | - | Must match whether the hunt is done. |
| `banter[].when.joker` | `bool` | - | - | Must match whether the JOKER propellant call was made. |
| `banter[].when.lost` | `bool` | - | - | Must match whether someone in the flight died this sortie. |
| `banter[].when.lasers` | `bool` | - | - | Must match whether this sortie had Laser-class. |
| `banter[].when.grief` | `string` | - | one of `now`, `past` | now = only after a loss this sortie; past = also an older loss, never once the job's done unless someone died this sortie. |
| `banter[].when.kills_a` | `int` | - | - | A has at least this many kills this sortie. |
| `banter[].when.kills_b` | `int` | - | - | B has at least this many kills this sortie. |
| `palette` | `object` | required | - | Colours a recruit's look is drawn from. |
| `palette.hair` | `array<string>` | required | - | Hair colours (#rrggbb); repeats weight the draw. Must not be empty. |
| `palette.eyes` | `array<string>` | required | - | Eye colours (#rrggbb). Must not be empty. |
| `palette.suit` | `array<string>` | required | - | Suit colours (#rrggbb). Must not be empty. |
| `portraits` | `object` | required | - | The faces recruits draw from (one nobody living has, if any). |
| `portraits.<portrait_id>` | `object` | - | - | A face: `assets/portraits/pilot/<id>.png` must exist or it's skipped, with its tint mask `<id>_mask.png` (a talking frame `<id>_talk.png` is optional). Ids starting with g are 3x as likely. |
| `portraits.<portrait_id>.body` | `string` | required | one of `female`, `male` | Which recruits may get it. |
| `portraits.<portrait_id>.hair_style` | `int` | `0` | 0 to 4 | The hairstyle that matches the drawing (0 Short, 1 Long, 2 Ponytail, 3 Twin tails, 4 Bob). |
| `portraits.<portrait_id>.skin` | `int` | `-1` | -1 to 3 | The skin tone that matches the drawing (used 80% of the time); -1: any. |
| `portraits.<portrait_id>.about` | `string` | - | - | Not read by the game (a note / leftover). The portrait maker's description (tools/portraits). |
| `portraits.<portrait_id>.origin` | `string` | `""` | one of `jp`, `kr`, `sea`, `sa`, `ee`, `we`, `af`, `pl` | Where the pilot is from: picks the name list and the FROM shown. Left out or no such list: drawn by names.weights. |
| `ranks` | `array<string>` | `["2ND LT."]` | one of `2ND LT.`, `1ST LT.`, `CAPT.` | A recruit's rank, drawn from the list (repeats weight it). A 1ST LT. who is steady or grim may wear an officer's look. |
| `wings` | `array<string>` | - | - | Not read by the game (a note / leftover). The voice tool (tools/voice/pilotgen.mjs) reads it: the wing callsigns each voice records its to_/from_ clips for. |
| `names` | `object` | required | - | Full names: Given "Callsign" Family. |
| `names._<comment>` | `any` | - | - | A comment: not read. |
| `names.weights` | `object` | `{"jp": 1}` | - | How likely each origin is for a pilot whose face has none (a meme head). |
| `names.weights.<origin>` | `number` | - | - | That origin's weight. |
| `names.<origin>` | `object` | - | one of `jp`, `kr`, `sea`, `sa`, `ee`, `we`, `af`, `pl` | The name lists for one origin (a portrait's origin or a weights key). |
| `names.<origin>.female` | `array<string>` | required | - | Given names for women. Must not be empty. |
| `names.<origin>.male` | `array<string>` | required | - | Given names for men. Must not be empty. |
| `names.<origin>.family` | `array<string>` | required | - | Family names. Must not be empty. |
| `reserved_voice_entries` | `object` | - | - | Not read by the game (a note / leftover). Old voices[] entries kept for the record. |
| `reserved_voice_entries.<key>` | `object` | - | - | Not read by the game (a note / leftover). |
| `reserved_voice_entries.<key>.key` | `id` | - | - | Not read by the game (a note / leftover). |
| `reserved_voice_entries.<key>.name` | `string` | - | - | Not read by the game (a note / leftover). |
| `reserved_voice_entries.<key>.gender` | `string` | - | - | Not read by the game (a note / leftover). |
| `reserved_voice_entries.<key>.age` | `string` | - | - | Not read by the game (a note / leftover). |
| `reserved_voice_entries.<key>.accent` | `string` | - | - | Not read by the game (a note / leftover). |
| `reserved_voice_entries.<key>.fits` | `array<string>` | - | - | Not read by the game (a note / leftover). |
| `reserved_voice_entries.<key>.note` | `string` | - | - | Not read by the game (a note / leftover). |
| `reserved_voice_entries.<key>.active` | `bool` | - | - | Not read by the game (a note / leftover). |
| `reserved_voice_entries.<key>.retired` | `string` | - | - | Not read by the game (a note / leftover). |
| `reserved_voice_entries.<key>.kana` | `bool` | - | - | Not read by the game (a note / leftover). |
| `reserved_voice_entries.<key>.audition` | `object` | - | - | Not read by the game (a note / leftover). |
| `reserved_voice_entries.<key>.audition.acting` | `int` | - | - | Not read by the game (a note / leftover). |
| `reserved_voice_entries.<key>.audition.emotion` | `int` | - | - | Not read by the game (a note / leftover). |
| `reserved_voice_entries.<key>.audition.intensity` | `int` | - | - | Not read by the game (a note / leftover). |
| `reserved_voice_entries.<key>.audition.native_source` | `bool` | - | - | Not read by the game (a note / leftover). |
| `reserved_voice_entries.<key>.audition.panic` | `int` | - | - | Not read by the game (a note / leftover). |
| `reserved_voice_entries.<key>.audition.rank` | `any` | - | - | Not read by the game (a note / leftover). |
| `reserved_voice_entries.<key>.audition.score` | `int` | - | - | Not read by the game (a note / leftover). |
| `reserved_voice_entries.<key>.audition.scream` | `int` | - | - | Not read by the game (a note / leftover). |
| `reserved_voice_entries.<key>.group_pick` | `object` | - | - | Not read by the game (a note / leftover). |
| `reserved_voice_entries.<key>.group_pick.<group>` | `string` | - | - | Not read by the game (a note / leftover). |
| `reserved_voice_entries.<key>.line_settings` | `object` | - | - | Not read by the game (a note / leftover). |
| `reserved_voice_entries.<key>.line_settings.<category>` | `object` | - | - | Not read by the game (a note / leftover). |
| `reserved_voice_entries.<key>.line_settings.<category>.stability` | `number` | - | - | Not read by the game (a note / leftover). |

<a id="missions-mission"></a>

### The game's missions: `data/missions/<id>.json`

- **Path:** `data/missions/<id>.json`
- **Also:** `data/missions/dev/<id>.json`
- **Status:** content
- **Patchable:** partly
- **Multiplayer key:** yes
- **New files:** yes
- **Read by:** `scripts/sortie_gen.gd:load_mission`, `scripts/mission_board.gd:load_mission`, `scripts/main.gd:_ready`, `scripts/main_core.gd`, `scripts/briefing.gd:_ready`, `scripts/brief_slide.gd`, `scripts/radio.gd:_load`, `scripts/radio.gd:flight_pickable`, `scripts/radio.gd:flight_of`, `scripts/radio.gd:_preload_takes (raw text)`, `scripts/pilot_gen.gd:for_mission`, `scripts/pilot_gen.gd:zero_story`, `scripts/loading_screen.gd:mission_title`, `scripts/tac_map.gd:_build_places`, `scripts/cosmetics.gd`, `scripts/flight_two.gd:plan`, `scripts/landmarks.gd`, `scripts/swarm_core.gd:formations_for`, `scripts/swarm.gd:_ready`, `scripts/allies_units.gd:spawn_mission`, `scripts/defences.gd:setup`, `scripts/front_band.gd:ensure`, `scripts/zone_fleet.gd:block_of`, `scripts/landing_craft.gd`, `scripts/weapons_order.gd:begin`, `scripts/embark.gd`, `scripts/pad_service.gd:setup`, `scripts/ground_ride.gd:reset`, `scripts/orbital_divers.gd`, `scripts/lounge_cast.gd`, `scripts/iso_cast.gd`, `scripts/lounge_guest.gd`, `scripts/chibi_lobby.gd`, `scripts/operation.gd:setup`, `scripts/allies_showcase.gd`, `scripts/seawall_site.gd:launch_of`, `scripts/strain_watch.gd`, `scripts/story_sortie.gd`, `scripts/pvp_match.gd`, `scripts/op_respawn.gd`, `scripts/op_flights.gd`, `scripts/op_herds.gd`, `scripts/main_debrief.gd`, `scripts/after_action.gd`, `scripts/misconduct.gd`, `scripts/awards.gd`, `scripts/sorties_flown.gd`, `scripts/pilot_radio.gd`, `scripts/custom_missions/variant.gd`, `scripts/main.gd:42 (--sortie-validate, raw)`, `scripts/debug_scenes.gd:441 (a debug preset's forced roll, raw)`, `scripts/beach_feed.gd`, `scripts/carrier_start.gd`, `scripts/death_cam.gd`, `scripts/depot.gd`, `scripts/drift_ambush.gd`, `scripts/drill_mimic.gd`, `scripts/evac.gd`, `scripts/evac.gd:cue`, `scripts/formation.gd`, `scripts/front_life.gd`, `scripts/front_life.gd:setup`, `scripts/hangar_base.gd`, `scripts/last_resort.gd`, `scripts/livery.gd`, `scripts/objective_holo.gd:setup`, `scripts/other_wing.gd`, `scripts/prologue.gd`, `scripts/prologue.gd:cue`, `scripts/radio.gd`, `scripts/radio.gd:preload_leader`, `scripts/resupply.gd`, `scripts/resupply.gd:cue`, `scripts/sim_bout.gd`, `scripts/sim_bout.gd:cue`, `scripts/sortie_gen.gd:compile`, `scripts/sortie_hunt.gd`, `scripts/sortie_hunt.gd:cue`, `scripts/story.gd`, `scripts/story.gd:_cue`, `scripts/story.gd:_drill`, `scripts/story.gd:_enter`, `scripts/story.gd:_follow`, `scripts/story.gd:_march_setup`, `scripts/story.gd:_next`, `scripts/story.gd:_pt_static`, `scripts/story.gd:_skip_to`, `scripts/story.gd:_slave_on`, `scripts/story.gd:setup`, `scripts/story_core.gd`, `scripts/story_core.gd:_marker`, `scripts/story_core.gd:_optics_who`, `scripts/story_core.gd:_waypoint`, `scripts/story_core.gd:persona_of`, `scripts/story_core.gd:success`, `scripts/story_deaths.gd`, `scripts/story_debug.gd:_drift_bark`, `scripts/story_debug.gd:_nag`, `scripts/story_debug.gd:_set_lead`, `scripts/story_debug.gd:autopilot`, `scripts/story_endings.gd`, `scripts/story_endings.gd:_disabled`, `scripts/story_events.gd`, `scripts/story_events.gd:_do`, `scripts/story_follow.gd`, `scripts/story_follow.gd:_drill_done`, `scripts/story_follow.gd:_follow_easy`, `scripts/story_front.gd`, `scripts/story_front.gd:cue`, `scripts/story_front.gd:setup`, `scripts/story_groups.gd`, `scripts/story_lead.gd:_pace_order`, `scripts/story_lulls.gd`, `scripts/story_route.gd`, `scripts/story_sortie.gd:_ceiling_fall_tick`, `scripts/story_sortie.gd:cue`, `scripts/story_sortie.gd:on_enter`, `scripts/story_state.gd`, `scripts/strain_watch.gd:_marks`, `scripts/tac_map.gd`, `scripts/tsf_fight.gd`, `scripts/tsf_fight.gd:cue`, `scripts/tutorial.gd`, `scripts/tutorial.gd:cue`, `scripts/tutorial.gd:keys`, `scripts/wave_director.gd`, `scripts/wave_director.gd:_sea_setup`, `scripts/wingman_state.gd`, `scripts/zone_fleet.gd`, `scripts/zone_props.gd`
- **Docs:** `docs/MODDING.md#a-squads-style`

One mission on the MISSION BOARD: its board text, map, start, sky, flight, briefing, BETA, allies, defences and (in a story mission) the story script. A file with "sortie" is a template that the game rolls and compiles from data/sorties. A new file adds a mission to the board.

Notes:

- Read in play through Mods.read_json (SortieGen.load_mission, MissionBoard.load_mission, Radio, PilotGen, LoadingScreen, TacMap, Cosmetics, FlightTwo, Landmarks), so patches work on every key. Read raw: main.gd:42 (--sortie-validate, a test flag), debug_scenes.gd:441 (a DEBUG SCENES preset with a forced sortie roll rolls the unpatched template) and radio.gd:_preload_takes (looks for the text "story" in the file to pick which voice takes to preload). Hence patchable "partly".
- A new file here goes on the board (unless dev, obsolete, intro or operation_only) and into the multiplayer key; its "id" must be the file name.
- A file with "sortie" is a template: the type's data/sorties files are rolled and compiled into an ordinary story mission at prime (the type's "mission" block fills keys the file doesn't have; its formations, allies, defences and params always win). The compiled mission also gets the keys marked "Written by the sortie compiler".
- Points (briefing "at", "pts", "to", "from", "cam"): [x, z] in m; a zone place (waypoint, village id, "base"); "`story:<point>`" (the story's points); "`formation:<n>`"; "`nest:<n>`"; "`road:<z>`"; "start"; "`op:<key>`"; "`wing:<name>`"; "ally:&lt;group name>"; {"p": point, "dx": m, "dz": m}. In a sortie's pieces also "`role:<path>`" (resolved at compile).
- Coordinates: x east, z south (north is -z), metres. Degrees: 0 = north.
- The story block (story.*) is the story sequencer's script: beats, cues, the lead's orders, end conditions. Its cue kinds and their positions are listed in the notes starting "Cue kind".
- Every story.* key is read through Mods.read_json on the mission file (patchable); the story block is part of the mission file, so mission packs and patches can change any of it.
- Cue format: [time, kind, args...]. The kind is at position [1]; [0] is the time. Time forms: a number (s into the beat); "+s" (s after the beat's queued lines are said); "`dead:<cs>`+s"; "landed+s" (the whole flight down); "landed&`<cond>`+s"; "mopped+s"; "after:&lt;line id>+s" (after that line went out); "`when:<cond>`+s" (Prologue conditions: noe, jump, legs, air, he, `near:<place>``:<m>`, `low:<cs>`, `dry:<cs>`, `contact:<m>`, `beta:<place>``:<m>`, `seen:<place>``:<m>`, landed, `behind:<group>``:<m>`, `<cs>.<event>`, `ever:<cs>.<event>`; join with &).
- Cue dispatch order: Story._cue (scripts/story.gd), then Resupply, StorySortie (its own, then TsfFight, SortieHunt, Evac), StoryFront, Tutorial, Prologue (and SimBout). A kind name handled earlier wins: "flank" is story.gd's flank-arrows cue, never Tutorial's [t, "flank", cs, [x, y, z]]; "mop_up" is story.gd's [t, "mop_up", groups, max s] (StoryFront's [t, "mop_up", group, s] is never reached).
- A cue kind no dispatcher knows is ignored silently.
- until: any one condition met moves to "next" (or to the beat the condition names). Checked in order: the sortie's objective gone, downed, gone, t, min_t (holds), requires_dead (holds), all_cues (holds), then the rest; then Resupply, StorySortie (and its parts), StoryFront, Tutorial, Prologue.
- Places (lead.to, via, waypoint, start, cue places): [x, z] m; a story point name; a zone place name ("base", pads, villages; optional "zone:" prefix); "farm:x,z"; "farm_open:x,z,d"; "@waypoint" (the HUD marker); "@front"; "drift_cavern". Waypoints also take "lead", "`group:<g>`", "`mass:<g>`", "`near:<spec>`" (with beat near_c / near_r), "`alive:<g>`", "`lasers:<g>`", "`tracked:<g>`", "fort:marching".
- Sortie pieces (`data/sorties/<type>/<stage>_<variant>.json`) carry "beats" in this same language; SortieGen.compile joins them with sortie.json's "story" block into one story (sortie: true). Pieces may also use the compile placeholders "`role:<path>`", "@next", "@`stage:<id>`", "@prev_exit", resolved before the story runs.
- Line ids anywhere in a story are radio line ids (data/radio_lines and the voice folders); "{flight}" in an alias id is filled with the flight name.
- Keys marked "Sortie" are written by SortieGen.compile or sortie.json and are meant for modular sorties; hand-written stories rarely need them. Their deep sub-keys (director, other_wing, fleet, fire_plan, tsf_fight, march, sea) belong with the sortie files' own reference.
- beats[].pilot, beats[].ground, beats[].start / start_heading / dead / awake / leader / leak / skill / skip_lead only matter to tests and to starting a story part-way (--beat, debug scenes): they do nothing in a normal run.
- Test flags that read story keys: --beat=`<id>`, --auto=story, --pace-off, --pacelog, --story-shots, --ceilmap, --deathcam-all.

| Cue kind | Form | Meaning |
|---|---|---|
| `say` | `[t, "say", line(, delay s(, expire s))]` | queue a radio line (scripts/story.gd:_cue) |
| `urgent` | `[t, "urgent", line]` | a line said at once, ahead of the queue (scripts/story.gd:_cue) |
| `say_once` | `[t, "say_once", line]` | queued, once a run (scripts/story.gd:_cue) |
| `urgent_once` | `[t, "urgent_once", line]` | urgent, once a run (scripts/story.gd:_cue) |
| `urgent_heard` | `[t, "urgent_heard", line, after line]` | only if the line it answers went out (scripts/story.gd:_cue) |
| `say_exit` | `[t, "say_exit", {kills\|t\|"": line}]` | the line that fits how the beat before ended (scripts/story.gd:_cue) |
| `over` | `[t, "over"]` | the radio queue cleared (scripts/story.gd:_cue) |
| `cut` | `[t, "cut", speaker(, "gone")]` | that speaker's line cut off (gone: off the air for good) (scripts/story.gd:_cue) |
| `interrupt` | `[t, "interrupt", on-air line, s, line(, "over")]` | cut the line s in and say another (scripts/story.gd:_cue) |
| `drop_queue` | `[t, "drop_queue"]` | everything queued dropped (scripts/story.gd:_cue) |
| `allow` | `[t, "allow", speaker...]` | only these speakers' barks (scripts/story.gd:_cue) |
| `story_radio` | `[t, "story_radio", on]` | only story lines on the radio (scripts/story.gd:_cue) |
| `music` | `[t, "music", path, from s, loop from s, loop to s, dB]` | play a track (scripts/story.gd:_cue) |
| `alarm` | `[t, "alarm", path, dB, full s, dB after(, length s)]` | the base alarm (scripts/story.gd:_cue) |
| `music_after` | `[t, "music_after", ...]` | music queued after the current track (scripts/story.gd:_cue) |
| `music_out` | `[t, "music_out", s(, false)]` | fade the music out over s (scripts/story.gd:_cue) |
| `music_cut` | `[t, "music_cut"]` | music off at once (scripts/story.gd:_cue) |
| `music_swell` | `[t, "music_swell", dB, s]` | music up by dB over s (scripts/story.gd:_cue) |
| `objective` | `[t, "objective", text(, key(, note))]` | the HUD objective (scripts/story.gd:_cue) |
| `goto` | `[t, "goto", beat]` | jump to that beat (scripts/story.gd:_cue) |
| `end` | `[t, "end", ending(, s 12)]` | the story ends with that ending id, debrief s later (scripts/story.gd:_cue) |
| `the_end` | `[t, "the_end"]` | the final surge / the end sequence (scripts/story.gd:_cue) |
| `final_surge` | `[t, "final_surge"]` | the final surge (scripts/story.gd:_cue) |
| `funeral` | `[t, "funeral"]` | the funeral scene (scripts/story.gd:_cue) |
| `lead` | `[t, "lead", {lead order}]` | a new lead order mid-beat (keys as beats[].lead) (scripts/story.gd:_cue) |
| `lead_speed` | `[t, "lead_speed", m/s(, accel)]` | the lead's speed (scripts/story.gd:_cue) |
| `leader` | `[t, "leader", callsign]` | who leads (scripts/story.gd:_cue) |
| `pilot` | `[t, "pilot", mode]` | the test pilot's mode (tests) (scripts/story.gd:_cue) |
| `flightplan` | `[t, "flightplan", "off"\|"on"\|"auto"]` | the flight plan for the rest of the beat (scripts/story.gd:_cue) |
| `perimeter` | `[t, "perimeter", place, {callsign: [deg, m]}]` | perimeter posts round a place (scripts/story.gd:_cue) |
| `posts_off` | `[t, "posts_off"]` | the posts cleared (scripts/story.gd:_cue) |
| `hold_fire` | `[t, "hold_fire", on(, "quiet")]` | the wing holds fire (scripts/story.gd:_cue) |
| `weapons` | `[t, "weapons", "hold"\|"free"(, "quiet")]` | weapons hold / free (scripts/story.gd:_cue) |
| `safeties` | `[t, "safeties", "safe"\|"armed"(, "quiet")]` | safeties on / off (scripts/story.gd:_cue) |
| `form_lock` | `[t, "form_lock", [x, y, z], s]` | the player's slot locked for s (scripts/story.gd:_cue) |
| `fire_order` | `[t, "fire_order", place, r1, line1, r2, line2]` | fire orders as the BETA close within r1 / r2 of the place (scripts/story.gd:_cue) |
| `callouts` | `[t, "callouts", place, r, {N\|E\|S\|W: [lines]}] or [t, "callouts", "off"]` | contact calls by direction (scripts/story.gd:_cue) |
| `spot` | `[t, "spot", place, kind, r, line]` | a line when that BETA kind is spotted within r (scripts/story.gd:_cue) |
| `berserk` | `[t, "berserk", callsign, m(, {skill})]` | that pilot charges (scripts/story.gd:_cue) |
| `lasers_down` | `[t, "lasers_down", s(, delay)]` | the Laser-class hold fire for s (scripts/story.gd:_cue) |
| `shred` | `[t, "shred", r, s]` | BETA within r shredded over s (scripts/story.gd:_cue) |
| `rescue_hold` | `[t, "rescue_hold"]` | the rescue system held (scripts/story.gd:_cue) |
| `skill` | `[t, "skill", {skill overrides}(, [callsigns])]` | AI skill changes (scripts/story.gd:_cue) |
| `slots` | `[t, "slots", {callsign: [x, y, z]}]` | formation slots (scripts/story.gd:_cue) |
| `jam` | `[t, "jam", callsign]` | that pilot's gun jams (scripts/story.gd:_cue) |
| `hit` | `[t, "hit", callsign, part, amount]` | damage to a part (scripts/story.gd:_cue) |
| `struggle` | `[t, "struggle", callsign, s(, k)]` | that pilot struggles for s (scripts/story.gd:_cue) |
| `ring` | `[t, "ring", radius]` | the ring radius (scripts/story.gd:_cue) |
| `stream` | `[t, "stream", groups, to\|"flight", every s, speed, from m(, [bearings])(, {low, r, gap})] or [t, "stream", "off"]` | a stream of BETA (scripts/story.gd:_cue) |
| `chaos` | `[t, "chaos", s]` | chaos for s (scripts/story.gd:_cue) |
| `wake` | `[t, "wake", group]` | wake a group (scripts/story.gd:_cue) |
| `advance` | `[t, "advance", group, to\|"flight", speed 18(, from m(, stop m))(, {abreast, weave})]` | send a group in (scripts/story.gd:_cue) |
| `park` | `[t, "park", on]` | the flight parked / unparked (scripts/story.gd:_cue) |
| `alt` | `[t, "alt", callsign\|"all", m]` | hover height (scripts/story.gd:_cue) |
| `cover` | `[t, "cover", callsign, other(, m 16)]` | one pilot covers another (scripts/story.gd:_cue) |
| `all_up` | `[t, "all_up"(, callsigns...)]` | everyone (or those) airborne (scripts/story.gd:_cue) |
| `shake` | `[t, "shake", callsign(, "hold")]` | that pilot shaken (scripts/story.gd:_cue) |
| `catch` | `[t, "catch", callsign, n 3]` | n BETA catch that pilot (scripts/story.gd:_cue) |
| `flank` | `[t, "flank"(, false)]` | the flank arrows (story.flank_arrows) on / off. (Tutorial's [t, "flank", cs, [x, y, z]] is shadowed by this) (scripts/story.gd:_cue) |
| `lasers_known` | `[t, "lasers_known"(, group)]` | the Laser-class known (scripts/story.gd:_cue) |
| `advisory` | `[t, "advisory", m(, note)]` | a laser ceiling advisory (scripts/story.gd:_cue) |
| `charge_scale` | `[t, "charge_scale", k]` | Laser-class charge time (scripts/story.gd:_cue) |
| `laser_hold` | `[t, "laser_hold", line, frac, scale]` | the Laser-class hold (scripts/story.gd:_cue) |
| `laser_tell` | `[t, "laser_tell", s]` | the laser warning time (scripts/story.gd:_cue) |
| `chaff` | `[t, "chaff", callsign]` | that pilot drops chaff (scripts/story.gd:_cue) |
| `laser_salvo` | `[t, "laser_salvo", n, gap s, callsign]` | n laser shots at that pilot (scripts/story.gd:_cue) |
| `laser_wing` | `[t, "laser_wing", callsign, part]` | a laser hit on a part (scripts/story.gd:_cue) |
| `zoom_show` | `[t, "zoom_show", target, x 10, s 4(, after line, after s)(, {locked})]` | the zoom view on a target (scripts/story.gd:_cue) |
| `kill` | `[t, "kill", callsign, how, line(, extra...)]` | a scripted death (gallop, blindside, laser, grappler, crash, destroyer, breach) (scripts/story.gd:_cue) |
| `gallop_bring` | `[t, "gallop_bring", callsign, group, m 750, eta 18]` | bring a gallop on that pilot (scripts/story.gd:_cue) |
| `mop_up` | `[t, "mop_up", [groups], max s 6]` | the flight finishes off a group (story.gd's wins over StoryFront's) (scripts/story.gd:_cue) |
| `rush` | `[t, "rush", callsign, n 3, m 160, line, s 10]` | BETA rush that pilot (scripts/story.gd:_cue) |
| `leak` | `[t, "leak", callsign(, {from, dry_at, dry_r, min_rate, min_t})]` | a propellant leak (scripts/story.gd:_cue) |
| `reinforce` | `[t, "reinforce", eta 45(, from m)]` | the orbital divers (story.reinforce) (scripts/story.gd:_cue) |
| `depot` | `[t, "depot", fight\|siege\|rupture\|burn_all\|detonate\|detonate_far\|cook x z]` | the depot set-piece (scripts/story.gd:_cue) |
| `jump_wreck` | `[t, "jump_wreck", line, line]` | the player's jump units wrecked (scripts/story.gd:_cue) |
| `sd_allow` | `[t, "sd_allow"]` | the self-destruct allowed (scripts/story.gd:_cue) |
| `settle` | `[t, "settle", on]` | the flight settles (scripts/story.gd:_cue) |
| `deck_recover` | `[t, "deck_recover"]` | the deck landing (scripts/story.gd:_cue) |
| `convoy_call` | `[t, "convoy_call"(, {overrides})]` | the supply convoy rolls (scripts/resupply.gd:cue) |
| `convoy_pack` | `[t, "convoy_pack"]` | the frame packs up (scripts/resupply.gd:cue) |
| `supply_drop` | `[t, "supply_drop", place\|"flight"(, n(, {delay, rounds, sigma, wild, fail, torn, chute_agl, battery, pack}))]` | supply missiles (scripts/resupply.gd:cue) |
| `frame_all` | `[t, "frame_all"(, false)]` | every AI rearms at the frames (scripts/resupply.gd:cue) |
| `reveal` | `[t, "reveal", group]` | Laser-class revealed (scripts/story_sortie.gd:cue) |
| `relief` | `[t, "relief", post, from(, profile)]` | a relief flight (scripts/story_sortie.gd:cue) |
| `drift_squad` | `[t, "drift_squad", ...]` | the drift ambush squad (scripts/story_sortie.gd:cue) |
| `barrage` | `[t, "barrage", group, place, r, s(, {keep, keep_r, adjust, shot, splash})]` | an artillery barrage (scripts/story_sortie.gd:cue) |
| `al_rounds` | `[t, "al_rounds", place, r, n, delay]` | anti-laser rounds (scripts/story_sortie.gd:cue) |
| `bombers` | `[t, "bombers", group, eta]` | the bombers (scripts/story_sortie.gd:cue) |
| `bombers_lost` | `[t, "bombers_lost", group, hit s, shooter, eta]` | the bombers shot down (scripts/story_sortie.gd:cue) |
| `hunt_done` | `[t, "hunt_done"]` | the hunt's over (scripts/story_sortie.gd:cue) |
| `mark_end` | `[t, "mark_end", A\|B\|H\|R\|X]` | the sortie's ending (scripts/story_sortie.gd:cue) |
| `end_sortie` | `[t, "end_sortie", s]` | the sortie ends (scripts/story_sortie.gd:cue) |
| `supply_watch` | `[t, "supply_watch", on]` | watch the flight's supply (scripts/story_sortie.gd:cue) |
| `recall_call` | `[t, "recall_call"]` | the recall (scripts/story_sortie.gd:cue) |
| `laser_tally` | `[t, "laser_tally"]` | the Laser-class tally (scripts/story_sortie.gd:cue) |
| `nest_support` | `[t, "nest_support"]` | the nest's artillery support (story.nest_support) (scripts/story_sortie.gd:cue) |
| `sl_window` | `[t, "sl_window"]` | the SL's window call (scripts/story_sortie.gd:cue) |
| `fire_mission` | `[t, "fire_mission"]` | the fire plan now (story.fire_plan) (scripts/story_sortie.gd:cue) |
| `winddown` | `[t, "winddown", min, max]` | the wind-down talk (scripts/story_sortie.gd:cue) |
| `ally_spawn` | `[t, "ally_spawn", name]` | bring on a reserve allied unit (scripts/story_sortie.gd:cue) |
| `ally_order` | `[t, "ally_order", group, what(, place)]` | orders for allies (hold, advance, retreat) (scripts/story_sortie.gd:cue) |
| `ally_rearm` | `[t, "ally_rearm", group]` | allies rearm (scripts/story_sortie.gd:cue) |
| `craft_run` | `[t, "craft_run", wave]` | a landing-craft run (scripts/story_sortie.gd:cue) |
| `heavy_raise` | `[t, "heavy_raise", [{x, z, first, fort, fort_wake, wall, rise}](, again)]` | Heavy Laser-class raised; again true: on top of the ones a cue raised before (scripts/story_sortie.gd:cue) |
| `heavy_kill_rest` | `[t, "heavy_kill_rest", why]` | the rest of the Heavy Laser-class killed (scripts/story_sortie.gd:cue) |
| `heavy_go` | `[t, "heavy_go"(, s 6)]` | the Heavy Laser-class start (scripts/story_sortie.gd:cue) |
| `fleet_fire` | `[t, "fleet_fire", on]` | the fleet fires (scripts/story_sortie.gd:cue) |
| `fleet_aim` | `[t, "fleet_aim", [points]] or [t, "fleet_aim", "forts", [x, z], r]` | the fleet's aim (scripts/story_sortie.gd:cue) |
| `fleet_forts` | `[t, "fleet_forts", [x, z], r, share]` | the fleet on Fort-class (scripts/story_sortie.gd:cue) |
| `unlurk` | `[t, "unlurk", group]` | a lurking group comes out (scripts/story_sortie.gd:cue) |
| `line_guns` | `[t, "line_guns", group, s(, r)]` | the line's guns on a group for s (scripts/story_sortie.gd:cue) |
| `battery_watch` | `[t, "battery_watch", group, s(, r, every, ...)]` | a battery watches a group (scripts/story_sortie.gd:cue) |
| `rolled` | `[t, "rolled", sub, cue...]` | a cue only if that sub was rolled (scripts/story_sortie.gd:cue) |
| `hangar_seq` | `[t, "hangar_seq", mode]` | the box hangar sequence (scripts/story_sortie.gd:cue) |
| `hangar_first` | `[t, "hangar_first"]` | the box hangar's first step (scripts/story_sortie.gd:cue) |
| `hangar_walk` | `[t, "hangar_walk"]` | the walk to the plates (scripts/story_sortie.gd:cue) |
| `tube_seq` | `[t, "tube_seq", mode]` | the launch tube sequence (scripts/story_sortie.gd:cue) |
| `tube_sfx` | `[t, "tube_sfx", sound, dB, jolt]` | a launch tube sound (scripts/story_sortie.gd:cue) |
| `catapult` | `[t, "catapult", m/s]` | the catapult launch (scripts/story_sortie.gd:cue) |
| `cat_lock` | `[t, "cat_lock"]` | locked on the catapult (scripts/story_sortie.gd:cue) |
| `fort_go` | `[t, "fort_go"(, line, n, carrier, keep)]` | Fort-class sent marching (scripts/story_sortie.gd:cue) |
| `fort_keep` | `[t, "fort_keep", n, s]` | Fort-class kept (scripts/story_sortie.gd:cue) |
| `pour` | `[t, "pour"]` | the BETA pour in (scripts/story_sortie.gd:cue) |
| `wall_breakable` | `[t, "wall_breakable", bool(, share)]` | the wall can be breached; share: worn sections braced back up to this much of full first, 0 to 1 (0.5) (scripts/story_sortie.gd:cue) |
| `breach_force` | `[t, "breach_force"(, place(, true))]` | force a breach (scripts/story_sortie.gd:cue) |
| `evac_when` | `[t, "evac_when", n, k, cap, cues]` | evacuation pacing (scripts/story_sortie.gd:cue) |
| `overrun` | `[t, "overrun"]` | the position overrun (scripts/story_sortie.gd:cue) |
| `ow_hold` | `[t, "ow_hold", place\|false]` | the other wing holds (scripts/story_sortie.gd:cue) |
| `ow_mode` | `[t, "ow_mode", flank\|hunt\|false]` | the other wing's mode (scripts/story_sortie.gd:cue) |
| `line_marks` | `[t, "line_marks", [[place, label, col]...]] or [t, "line_marks", "off"]` | marks on the maps (scripts/story_sortie.gd:cue) |
| `tsf_engage` | `[t, "tsf_engage"]` | the hostile TSFs engage (scripts/tsf_fight.gd:cue) |
| `tsf_break` | `[t, "tsf_break"]` | they break (scripts/tsf_fight.gd:cue) |
| `tsf_runner` | `[t, "tsf_runner"]` | one runs (scripts/tsf_fight.gd:cue) |
| `tsf_more` | `[t, "tsf_more", n, place\|"flank"(, class)]` | more arrive (scripts/tsf_fight.gd:cue) |
| `tsf_calloff` | `[t, "tsf_calloff"]` | they're called off (scripts/tsf_fight.gd:cue) |
| `hunt_start` | `[t, "hunt_start"]` | the hunt starts (scripts/sortie_hunt.gd:cue) |
| `hunt_twist` | `[t, "hunt_twist", kind]` | the hunt's twist (scripts/sortie_hunt.gd:cue) |
| `hunt_end_call` | `[t, "hunt_end_call", kind]` | the hunt's end lines (scripts/sortie_hunt.gd:cue) |
| `hunt_done_check` | `[t, "hunt_done_check"]` | check if the hunt's done (scripts/sortie_hunt.gd:cue) |
| `hunt_phase` | `[t, "hunt_phase", n]` | the hunt's phase (scripts/sortie_hunt.gd:cue) |
| `strike_drop` | `[t, "strike_drop"]` | the strike's drop (scripts/sortie_hunt.gd:cue) |
| `civ_cars` | `[t, "civ_cars", n]` | the next n fleeing cars (scripts/evac.gd:cue) |
| `evac_start` | `[t, "evac_start"]` | the evacuation starts (scripts/evac.gd:cue) |
| `air_raid` | `[t, "air_raid"]` | the sirens (scripts/evac.gd:cue) |
| `evac_cam` | `[t, "evac_cam", ...]` | the evacuation camera (scripts/evac.gd:cue) |
| `evac_alerts` | `[t, "evac_alerts", ...]` | evacuation alerts (scripts/evac.gd:cue) |
| `raze` | `[t, "raze", r]` | Destroyer-class within r level the town (scripts/evac.gd:cue) |
| `evac_breakdown` | `[t, "evac_breakdown", ...]` | a breakdown on the road (scripts/evac.gd:cue) |
| `evac_bridge` | `[t, "evac_bridge"(, group, cap s)]` | the bridge down (scripts/evac.gd:cue) |
| `evac_trapped` | `[t, "evac_trapped", ...]` | people trapped (scripts/evac.gd:cue) |
| `evac_last` | `[t, "evac_last", ...]` | the last convoy (scripts/evac.gd:cue) |
| `evac_ships` | `[t, "evac_ships", ...]` | the ships (scripts/evac.gd:cue) |
| `evac_follow` | `[t, "evac_follow", ...]` | follow the convoy (scripts/evac.gd:cue) |
| `evac_net_last` | `[t, "evac_net_last", take]` | that take, then the net goes dead (scripts/evac.gd:cue) |
| `evac_close` | `[t, "evac_close", ...]` | the evacuation closes (scripts/evac.gd:cue) |
| `evac_abandon` | `[t, "evac_abandon", ...]` | abandoned (scripts/evac.gd:cue) |
| `spot_road` | `[t, "spot_road", ...]` | spot on the road (scripts/evac.gd:cue) |
| `evac_boarding_say` | `[t, "evac_boarding_say", line]` | only while the last convoy is loading (scripts/evac.gd:cue) |
| `evac_left_say` | `[t, "evac_left_say", line(, else line(, urgent))]` | only if anyone was left behind (scripts/evac.gd:cue) |
| `evac_calm` | `[t, "evac_calm", line, r]` | only if nothing's awake within r (scripts/evac.gd:cue) |
| `evac_verdict` | `[t, "evac_verdict", ...]` | the evacuation's verdict lines (scripts/evac.gd:cue) |
| `evac_verdict_bd` | `[t, "evac_verdict_bd", ...]` | verdict: the breakdown (scripts/evac.gd:cue) |
| `evac_verdict_tr` | `[t, "evac_verdict_tr", ...]` | verdict: the trapped (scripts/evac.gd:cue) |
| `evac_verdict_last` | `[t, "evac_verdict_last", ...]` | verdict: the last convoy (scripts/evac.gd:cue) |
| `evac_verdict_ships` | `[t, "evac_verdict_ships", ...]` | verdict: the ships (scripts/evac.gd:cue) |
| `army_loss` | `[t, "army_loss", {group, n} \| {at, r, sections, guns}]` | scripted losses for the army (scripts/story_front.gd:cue) |
| `beta_speed` | `[t, "beta_speed", k]` | the BETA's pace from here (scripts/story_front.gd:cue) |
| `dist_call` | `[t, "dist_call", group, place, m, line(, "urgent")]` | a line once the group is within m of the place (scripts/story_front.gd:cue) |
| `dist_call_off` | `[t, "dist_call_off"(, group)]` | waiting distance calls dropped (scripts/story_front.gd:cue) |
| `mark` | `[t, "mark", id]` | remember an ending (scripts/story_front.gd:cue) |
| `say_marked` | `[t, "say_marked", {ending: line}]` | the line for the remembered ending (scripts/story_front.gd:cue) |
| `end_marked` | `[t, "end_marked", s 8]` | end with the remembered ending (scripts/story_front.gd:cue) |
| `holo` | `[t, "holo", on]` | the objective holo (story.holo) in / out (scripts/story_front.gd:cue) |
| `front_life` | `[t, "front_life", on\|"wind"]` | the front's life (story.front_life) on / off / dying down (scripts/story_front.gd:cue) |
| `army_net` | `[t, "army_net", on\|siege\|calm\|off\|fleet(, gap_k)\|army\|beach\|hive]` | the army net (story.army_net) (scripts/story_front.gd:cue) |
| `haf_allow` | `[t, "haf_allow"]` | HAF authorised (scripts/tutorial.gd:cue) |
| `haf_deny` | `[t, "haf_deny"]` | HAF withdrawn (scripts/tutorial.gd:cue) |
| `wing_haf` | `[t, "wing_haf", on]` | the flight into / out of HAF (scripts/tutorial.gd:cue) |
| `hangar` | `[t, "hangar", doors\|moveout\|land\|overshoot:<cs>:<m>\|walkin\|hatches]` | the hangar start (story.hangar) (scripts/tutorial.gd:cue) |
| `thud` | `[t, "thud", callsign]` | a hard landing (scripts/tutorial.gd:cue) |
| `range` | `[t, "range", group, from, toward, dist, gap, [kinds](, "winch")]` | plywood targets in a row (scripts/prologue.gd:cue) |
| `range_clear` | `[t, "range_clear"]` | every range target gone (scripts/prologue.gd:cue) |
| `safe` | `[t, "safe", on]` | both weapon groups SAFE / ARMED (scripts/prologue.gd:cue) |
| `ppark` | `[t, "ppark", callsign, on]` | that pilot parked or not (scripts/prologue.gd:cue) |
| `ppost` | `[t, "ppost", callsign, place(, alt m)]` | off to a post (scripts/prologue.gd:cue) |
| `pfree` | `[t, "pfree", callsign]` | back to the formation (scripts/prologue.gd:cue) |
| `paint` | `[t, "paint", setup\|start\|wave\|oops\|stop\|result...]` | the paint exercise (story.paint) (scripts/prologue.gd:cue) |
| `sfx` | `[t, "sfx", sound, dB]` | a sound (scripts/prologue.gd:cue) |
| `simbout` | `[t, "simbout", setup\|go\|ask\|callbacks\|next\|home(, arg)]` | the sim bout (story.sim_bout) (scripts/sim_bout.gd:cue) |
| `win` | `` | ["win"] (events' do only, no time): goto story.win_beat (scripts/story_events.gd:_do) |
| `lose` | `` | ["lose"] (events' do only): goto story.lose_beat (scripts/story_events.gd:_do) |
| `packsay` | `` | ["packsay", speaker, caption(, clip path)] (events' do only): an own radio line (scripts/story_events.gd:_do) |
| `sound` | `` | ["sound", clip path(, place or [x, z](, dB))] (events' do only): a mission pack's own sound (scripts/story_events.gd:_do) |
| `watch` | `` | ["watch"] (events' do only): the builder's WATCH (scripts/story_events.gd:_do) |
| `release` | `` | ["release", herd] (events' do only): a placed reserve herd comes on (scripts/story_events.gd:_do) |

Example:

```json
{
  "squad_style": {
    "wing": "close",
    "other": "ranged"
  },
  "weather": "rain,fog=0.4"
}
```

| Key | Type | Default | Range | Meaning |
|---|---|---|---|---|
| `_<comment>` | `any` | - | - | A comment: not read. |
| `id` | `id` | required | - | The mission's id; must be the file's own name (the board loads `data/missions/<id>.json` by it). |
| `name` | `string` | required | - | The mission's title on the board, the loading screen, the debrief and the base's log. |
| `name_ja` | `string` | `""` | - | The title in Japanese, under the name on the board and the briefing wall. |
| `description` | `string` | `""` | - | The board's description. In a sortie whose flight callsign is picked, the word Taka / TAKA becomes the flight's name. |
| `category` | `string` | - | one of `story`, `training`, `sortie` | The board tab it goes on. Left out: story if story_mission, tutorial or simulation is true, else sortie. |
| `order` | `int` | `99` | - | Its place in the board's list (lower first). |
| `difficulty` | `string` | `"?"` | one of `E`, `D`, `C`, `B`, `A`, `S`, `-` | The grade letter shown on the board when the mission has no grades table (a sortie type's grades win). |
| `difficulty_name` | `string` | `""` | - | Words shown after the grade letter ("SIMULATOR - OPTIONAL"). |
| `board_art` | `res_path` | `""` | - | A picture shown over the name on the board (res://...png), the game's or a plain file of the mod's own; none if the file isn't there. A patch on this key alone isn't compared in multiplayer. |
| `simulation` | `bool` | `false` | - | A simulator mission: the SIM tag, no after-action report, off the pilot's record. |
| `tutorial` | `bool` | `false` | - | A tutorial: no after-action report, off the record; goes on the story tab when it has no category. |
| `story_mission` | `bool` | `false` | - | Goes on the story tab when it has no category. |
| `intro` | `bool` | `false` | - | The intro's own exercise: kept off the board (the intro flies it). |
| `dev` | `bool` | `false` | - | A test mission: kept off the board (--mission=`<id>` still flies it). |
| `obsolete` | `bool` | `false` | - | Retired: kept off the board; if it was the selected mission the board picks another. |
| `operation_only` | `bool` | `false` | - | No standard mission of its own: kept off the board (unless open_map), offered as a base for a custom mission. |
| `open_map` | `bool` | `false` | - | With operation_only: on the board's CUSTOM MISSIONS tab all the same, under OPEN MAPS, to fly with nothing on it (off the record). |
| `about` | `string` | - | - | Not read by the game (a note / leftover). |
| `seed` | `int` | `0` | - | A seed for the briefing's satellite-photo grain and the flown-sorties record (a sortie's roll has its own). |
| `sortie` | `id` | - | - | Makes this file a sortie TEMPLATE: the sortie type (`data/sorties/<type>/sortie.json`) is rolled and compiled into the mission when it's primed. |
| `zones` | `object` | - | - | A template's maps and their weights: the map is rolled from these (and the board's MAP picks among them). |
| `zones.<zone>` | `number` | - | at least 0 | That map's weight in the roll (a zone id with `data/zones/<zone>.json`). |
| `zone_sortie` | `object` | - | - | A template's maps flown as another sortie type: {zone: type}. |
| `zone_sortie.<zone>` | `id` | - | - | The sortie type flown when that map is rolled. |
| `zone` | `id` | `"corridor"` | - | The map: `data/zones/<zone>.json`. A template's map when it has no "zones". |
| `weather` | `string` or `object` | `"clear"` | one of `clear`, `overcast`, `rain`, `storm`, `dusk`, `dusk_rain`, `fog` | The sky: a preset name, with optional number overrides ("rain,fog=0.4"), or an object of the keys below. |
| `time_of_day` | `string` | - | one of `dawn`, `day`, `dusk`, `night` | The time the mission is set at, with any weather; left out: the weather's own light. Looks only. |
| `weather.preset` | `string` | `"clear"` | one of `clear`, `overcast`, `rain`, `storm`, `dusk`, `dusk_rain`, `fog` | The preset; its own values fill the keys not given. |
| `weather.rain` | `number` | `0` | 0 to 1 | Rain, 0 to 1. |
| `weather.fog` | `number` | `0` | 0 to 1 | Valley fog, 0 to 1. |
| `weather.sky` | `string` | `"clear"` | one of `clear`, `overcast`, `storm`, `dusk` | The sky and light (clear: the zone's own fair sky, if it has one). |
| `weather.wind` | `number` | - | at least 0 | Wind speed (m/s); default per preset. |
| `weather.wind_dir` | `number` | - | - | Where the wind comes from (deg, 0 = from the north); default from the zone. |
| `weather.lightning` | `number` | `0` | at least 0 | Lightning strikes per about 12 s (storm 1). |
| `weather.ash` | `number` | - | 0 to 1 | Ash and smoke haze everywhere, 0 to 1 (default: only thicker near the front line). |
| `weather.shafts` | `number` | `1` | at least 0 | Light shafts through the cloud (strength; 0 none). Overcast and storm skies only. |
| `weather.shafts_at` | `array<array<number>>` | - | - | Light shafts placed by hand: their feet [[x, z], ...] (m). |
| `weather.shafts_at[]` | `array<number>` | - | - | One shaft's foot [x, z]. |
| `weather.shafts_at[][]` | `number` | - | - | A coordinate (m). |
| `weather.smoke` | `int` | `3` | 0 to 4 | War smoke columns on the horizon, 0 to 4. |
| `start` | `string` or `object` | `""` | - | Where the flight starts: a zone place name (data/zones waypoints / villages), or {x, z, yaw, ground}. None: the corridor road, or the story's start. |
| `start.x` | `number` | required | - | World x (m). |
| `start.z` | `number` | required | - | World z (m). |
| `start.yaw` | `number` | `0` | - | Facing (deg). |
| `start.ground` | `bool` | `false` | - | Standing on the ground, engines idle (else flying in NOE). |
| `launch` | `string` | - | one of `hangar`, `tube` | THE SEAWALL's launch site: the box hangar or the launch tubes. None: by the sortie's start (farp: the tubes), else the hangar. |
| `clearings` | `array` | - | - | Bare ground cleared before the props are placed (no trees): each a rectangle [x0, z0, x1, z1, edge m] or an object {c, r, edge, seed, stretch}. |
| `clearings[]` | `array<number>` or `object` | - | - | One clearing: [x0, z0, x1, z1, edge] (edge default 40 m) or an irregular blob. |
| `clearings[][]` | `number` | - | - | A rectangle corner coordinate or its soft edge (m). |
| `clearings[].c` | `array<number>` | required | - | The blob's centre [x, z] (m). |
| `clearings[].r` | `number` | `150` | - | The blob's radius (m). |
| `clearings[].edge` | `number` | `50` | - | Its soft edge (m). |
| `clearings[].seed` | `int` | `0` | - | Its ragged outline's seed. |
| `clearings[].trees` | `bool` | `false` | - | Only cleared if there's forest in it (a field stays as it is). |
| `clearings[].stretch` | `array<number>` | `[1, 1]` | - | [x, z] stretch of the blob (x). |
| `front_band` | `object` | - | - | The war-torn ground band at this mission's own front line (else the zone's / the defences' trench line). |
| `front_band.line` | `array<array<number>>` | required | - | The band's line [[x, z], ...] (m); at least 2 points. |
| `front_band.line[]` | `array<number>` | - | - | One point [x, z]. |
| `front_band.line[][]` | `number` | - | - | A coordinate (m). |
| `front_band.front` | `array<number>` | `[0, -1]` | - | [dx, dz]: the way the enemy side lies. |
| `front_band.front[]` | `number` | - | - | One axis. |
| `front_band.trench` | `bool` | `true` | - | Draw the trench along it. |
| `front_band._<comment>` | `any` | - | - | A comment: not read. |
| `front_lines` | `array<object>` | - | - | The tactical map's front lines for this mission (only on its own zone); none: the zone's front; an empty list: no front line at all. |
| `front_lines[]` | `object` | - | - | One line. |
| `front_lines[].line` | `array<array<number>>` | - | - | Its points [[x, z], ...] (m). |
| `front_lines[].line[]` | `array<number>` | - | - | One point. |
| `front_lines[].line[][]` | `number` | - | - | A coordinate (m). |
| `front_lines[].zone` | `bool` | `false` | - | Use the zone's own front line instead of "line". |
| `front_lines[].front` | `array<number>` | `[0, -1]` | - | [dx, dz] toward the enemy. |
| `front_lines[].front[]` | `number` | - | - | One axis. |
| `front_lines[].label` | `string` | `"FRONT  前線"` | - | Its label on the map. |
| `front_lines[].col` | `string` | `"amber"` | one of `red`, `amber` | Its colour. |
| `front_lines[].kind` | `string` | - | - | Not read by the game (a note / leftover). |
| `player_wing` | `id` | `"ZERO"` | - | The flight's radio callsign (a wings key: ZERO, TAKA ...). In a sortie whose callsign the board picks, the pick wins. |
| `flight_pick` | `bool` | `false` | - | The board lets the player pick the flight's callsign (a story whose wing is unnamed). |
| `radio_alias` | `object` | - | - | Stand-ins for generic radio lines: {line id: [line ids to say instead]}; "{flight}" becomes this flight's own name. A story's alias wins. |
| `radio_alias.<line_id>` | `array<string>` | - | - | The lines said in place of that one (the first recorded one is used). |
| `radio_alias.<line_id>[]` | `string` | - | - | A radio line id; {flight} = this flight's name in lower case. |
| `idle_banter` | `bool` | `true` | - | The wing's idle chatter in quiet moments (false: none). |
| `solo` | `bool` | `false` | - | No AI wingmen and no generated pilots: the player flies alone. |
| `generated_wing` | `bool` | `true` | - | The base's generated pilots fly the AI slots (false: the canon wing). |
| `zero_wing` | `bool` | `false` | - | Zero wing flies this story: they're out with the player, not in the lounge. |
| `formation` | `object` | - | - | The flight's own slot spots and flank spots. |
| `formation.slots` | `object` | - | - | {slot: [x, y, z]}: each slot's place in the flight (m; x right, z behind slot 1). |
| `formation.slots.<slot>` | `array<number>` | - | - | [x, y, z] (m) for that slot number. |
| `formation.slots.<slot>[]` | `number` | - | - | One axis (m). |
| `formation.flanks` | `object` | - | - | {slot: [x, y, z]}: the AI wing's flank spots in the fight. |
| `formation.flanks.<slot>` | `array<number>` | - | - | [x, y, z] (m) for that slot. |
| `formation.flanks.<slot>[]` | `number` | - | - | One axis (m). |
| `squad_style` | `string` or `object` | `"mid"` | one of `close`, `mid`, `ranged`, `long` | The AI flight's fighting range: a word for the player's flight, or {flight: word} by flight name (wing, other, relief, orbital, op). A pilot's own range wins. |
| `squad_style.<flight>` | `string` | - | one of `close`, `mid`, `ranged`, `long` | That flight's range: close (stands off about 140 m), mid (330 m), ranged or long (420 m); any other word: mid. Lower case only here. |
| `slot_loadouts` | `object` | - | - | {slot: loadout key}: an AI slot's weapons over its paint (data/loadouts.json); none: its place's own fit. |
| `slot_loadouts.<slot>` | `id` | - | - | A loadout key in data/loadouts.json. |
| `haf` | `bool` | `false` | - | HAF (the high-altitude flight) is allowed from the start (a story cue can allow it later). |
| `hide_laser_charge` | `bool` | `false` | - | No Laser-class charge bar or whine: the pilot guesses when it fires. Default: true for ids starting "story". |
| `propellant_capacity` | `number` | `100` | at least 1 | The tank's size: 100 is normal; bigger burns slower (fuel use x 100 / this). |
| `weapons` | `string` | `"free"` | one of `hold`, `free` | The flight's weapons order at the start. |
| `weapons_auto` | `bool` | `true` | - | An AI lead calls weapons free on its own (false: only a story cue does). |
| `weapons_free_r` | `number` | `2500` | - | An AI lead calls weapons free this close to the objective (m). |
| `embark` | `bool` or `string` | `false` | one of `true`, `false`, `board`, `boot` | The start's intro when standing on the ground: true / "board" the lift ride, boarding and start-up; "boot" the start-up only; false none. |
| `embark_at` | `number` | - | at least 0 | A hangar start: seconds into the lift's timeline the boarding begins (the lift already down). |
| `pad_service` | `object` | - | - | The ground crew fuelling and arming the flight where it starts (only when it starts on the ground). |
| `pad_service.kind` | `string` | `"pad"` | one of `pad`, `farp`, `post`, `none` | pad: bowsers and ammo trucks; farp / post: a reloading frame round each TSF; none: nobody. |
| `pad_service.waiting` | `array<number>` or `string` | - | - | A row of bowsers parked waiting at another place: [x, z] (m) or "role:..." in a sortie. |
| `pad_service.waiting[]` | `number` | - | - | A coordinate (m). |
| `lift_rearm` | `bool` | `false` | - | Bingo or dry: the flight is lifted out to rearm instead of being recalled. |
| `fob_rearm` | `bool` | `false` | - | Bingo while the supply convoy's frame is coming or up: the flight goes back to the frames, no recall. |
| `ride_home` | `object` | - | - | A tank that picks up a pilot on foot and drives them home (THE TANK RESCUE). |
| `ride_home.x` | `number` | required | - | Home's world x (m). |
| `ride_home.z` | `number` | required | - | Home's world z (m). |
| `ride_home.name` | `string` | `"HOME"` | - | Home's name on the radio. |
| `reinforce` | `object` | - | - | UN orbital divers come down when the other flight is wiped out and the player's flight has lost enough. |
| `reinforce.kind` | `string` | - | one of `orbital` | The reinforcement kind. |
| `reinforce.own_lost` | `int` | `2` | at least 0 | How many of the player's own flight must be down. |
| `reinforce.stages` | `array<string>` | `["beach", "deploy", "reload", "heavy", "push"]` | - | The sortie stages they may come in. |
| `reinforce.stages[]` | `id` | - | - | A stage id. |
| `briefer` | `object` | - | - | Who gives the briefing (portrait, name plate, mouth). |
| `briefer.name` | `string` | `"CAPT. KURENAI"` | - | The name plate. |
| `briefer.portrait` | `id` | `"kurenai"` | - | `assets/portraits/<id>.png` (and `<id>_talk.png`); s1 / hq / kurenai bring their own lounge figure. |
| `briefer.mouth` | `array<number>` | - | - | [x, y, width] of the mouth on the 256 px portrait. |
| `briefer.mouth[]` | `number` | - | - | Pixels. |
| `briefing` | `array<object>` | - | - | The briefing room's steps, in order: each drives the wall screen and plays a line. |
| `briefing[]` | `object` | - | - | One step. |
| `briefing[].line` | `id` | - | - | A line in data/briefing_lines.json (voice `audio/briefing/<id>.wav`). |
| `briefing[].en` | `string` | - | - | English subtitle text instead of (or over) the line's. |
| `briefing[].ja` | `string` | - | - | Japanese text instead of (or over) the line's. |
| `briefing[].clips` | `array<res_path>` | - | - | Voice clips played back to back as the step's voice. |
| `briefing[].clips[]` | `res_path` | - | - | One clip. |
| `briefing[].title` | `string` | - | - | The step's caption on the map. |
| `briefing[].chip` | `int` | - | at least 0 | Lights this entry of the mission's "steps" (the phase chips). |
| `briefing[].params` | `array<string>` | - | - | Rows of the mission's "params" (by KEY) revealed and lit on this step. |
| `briefing[].params[]` | `string` | - | - | A params KEY. |
| `briefing[].secs` | `number` | - | at least 0 | Least seconds on screen (default: the voice's length, or a reading time). |
| `briefing[].briefer` | `object` | - | - | This step's own speaker (as "briefer"). |
| `briefing[].cam` | `array` or `object` | - | - | Where the map camera eases to: [point, span m], [x, z, span m], {"fit": [points], "pad": m} or {"at": point, "span": m}. |
| `briefing[].cam[]` | `any` | - | - | A point (see points) or a number (m). |
| `briefing[].cam.fit` | `array` | - | - | Points the view frames. |
| `briefing[].cam.fit[]` | `array<number>` or `string` or `object` | - | - | A point. |
| `briefing[].cam.fit[][]` | `number` | - | - | A coordinate (m). |
| `briefing[].cam.pad` | `number` | `1200` | - | Margin round them (m). |
| `briefing[].cam.at` | `array<number>` or `string` or `object` | - | - | The view's centre. |
| `briefing[].cam.span` | `number` | `10000` | - | The view's width (m). |
| `briefing[].slide` | `object` | - | - | A slide over the whole screen in place of the map (the simulator's briefings). |
| `briefing[].slide.kind` | `string` | - | one of `cover`, `cards` | cover: the wireframe TSF and bullet points; cards: up to six cards lit in turn. |
| `briefing[].slide.head` | `string` | - | - | The heading. |
| `briefing[].slide.sub` | `string` | - | - | The sub-heading (cover). |
| `briefing[].slide.figs` | `array<string>` | - | - | The wireframe TSF's poses in turn (cover). |
| `briefing[].slide.figs[]` | `string` | - | one of `stand`, `walk`, `leap`, `hover`, `skim`, `noe`, `down` | A pose. |
| `briefing[].slide.points` | `array<string>` | - | - | Bullet points coming up one by one (cover). |
| `briefing[].slide.points[]` | `string` | - | - | One point. |
| `briefing[].slide.cards` | `array<object>` | - | - | The cards (cards). |
| `briefing[].slide.cards[]` | `object` | - | - | One card. |
| `briefing[].slide.cards[].pic` | `string` | - | - | A pose (walk, leap, hover, skim, noe, stand, down) or a diagram (pivot, spin, dash, fall, kick, back, holster, sword, cut, parry, shield, shot, shell, chaff, low, radio, eject, target). |
| `briefing[].slide.cards[].name` | `string` | - | - | The card's title. |
| `briefing[].slide.cards[].key` | `string` | - | - | The keys that fly it. |
| `briefing[].do` | `array<object>` | - | - | Map elements drawn from this step on (each animates in on its own step). |
| `briefing[].do[]` | `object` | - | - | One element. |
| `briefing[].do[].t` | `string` | required | one of `route`, `mark`, `beta`, `advance`, `laser`, `ally`, `objective`, `note`, `area`, `bombers`, `horde`, `est`, `sat`, `clear` | The element kind. |
| `briefing[].do[].id` | `string` | - | - | Its id (for "clear"; sat: its own random seed). |
| `briefing[].do[].ids` | `array<string>` | - | - | clear: the ids of elements taken off. |
| `briefing[].do[].pts` | `array` | - | - | route: its points. |
| `briefing[].do[].label` | `string` | `""` | - | Its label (beta: "BETA ~n"; objective: OBJECTIVE; est: LASER-CLASS (EST.)). |
| `briefing[].do[].label_at` | `int` | - | - | route: which point the label sits by (default the middle). |
| `briefing[].do[].col` | `string` | - | one of `amber`, `cyan`, `red`, `laser`, `ally`, `green`, `white` | Its colour. |
| `briefing[].do[].dashed` | `bool` | `false` | - | route: dashed. |
| `briefing[].do[].flight` | `int` | `0` | - | route: n moving pips along it. |
| `briefing[].do[].at` | `array<number>` or `string` or `object` | - | - | Where it is (a point). |
| `briefing[].do[].kind` | `string` | - | - | mark: cp, base, lz, rally, x (default cp); ally: flight or armour (default flight). |
| `briefing[].do[].nest` | `int` | - | - | beta / laser / objective: the formations of that nest. |
| `briefing[].do[].formation` | `int` | - | - | beta / laser / objective: that formation (index into "formations"). |
| `briefing[].do[].rx` | `number` | `300` | - | beta at a point: half width (m). |
| `briefing[].do[].rz` | `number` | `300` | - | beta at a point: half depth (m; default rx). |
| `briefing[].do[].count` | `int` | `0` | - | beta at a point: its size for the label. |
| `briefing[].do[].lasers` | `int` | `0` | - | beta at a point: Laser-class in it. |
| `briefing[].do[].to` | `array<number>` or `string` or `object` | - | - | beta / horde / sat: where it advances; advance / bombers: the arrow's end. |
| `briefing[].do[].move` | `number` | `1` | - | beta: share of the way to "to" it moves (x); horde: its march (x). |
| `briefing[].do[].from` | `array<number>` or `string` or `object` | - | - | advance / bombers: the arrow's start. |
| `briefing[].do[].rings` | `array<array>` | - | - | laser: [[metres, note], ...] threat rings (default one ring of "r"). |
| `briefing[].do[].r` | `number` | - | - | objective / area / laser: radius (m). |
| `briefing[].do[].text` | `string` | `""` | - | note: its text (\n for lines). |
| `briefing[].do[].dx` | `number` | `30` | - | note: label offset x (px). |
| `briefing[].do[].dy` | `number` | `-24` | - | note: label offset y (px). |
| `briefing[].do[].size` | `int` | `10` | - | note: font size (px). |
| `briefing[].do[].lx` | `number` | `0` | - | mark / ally: label nudge x (px). |
| `briefing[].do[].ly` | `number` | `0` | - | mark / ally: label nudge y (px). |
| `briefing[].do[].frames` | `int` | `3` | - | sat: satellite passes shown. |
| `briefing[].do[].every` | `number` | `2.4` | - | sat: seconds a pass. |
| `briefing[].do[].delay` | `number` | `0` | - | Seconds into the step before it animates in. |
| `briefing[].do[].secs` | `number` | `1.8` | - | Its animate-in time (s). |
| `briefing[].do[].keep` | `bool` | `false` | - | Stays bright on later steps. |
| `briefing[].do[].pts[]` | `array<number>` or `string` or `object` | - | - | A point. |
| `briefing[].do[].pts[][]` | `number` | - | - | A coordinate (m). |
| `briefing[].do[].ids[]` | `string` | - | - | An element id. |
| `briefing[].do[].at[]` | `number` | - | - | A coordinate (m). |
| `briefing[].do[].to[]` | `number` | - | - | A coordinate (m). |
| `briefing[].do[].from[]` | `number` | - | - | A coordinate (m). |
| `briefing[].do[].rings[]` | `array` | - | - | [metres, note]. |
| `briefing[].do[].at.p` | `array<number>` or `string` | - | - | A point to offset from. |
| `briefing[].do[].at.dx` | `number` | - | - | East offset (m). |
| `briefing[].do[].at.dz` | `number` | - | - | South offset (m). |
| `params` | `array<array<string>>` | - | - | MISSION PARAMETERS rows: [KEY, text]; on the board and the briefing (revealed by step). |
| `params[]` | `array<string>` | - | - | One row: [0] KEY, [1] text. |
| `params[][]` | `string` | - | - | The key or the text. |
| `steps` | `array<string>` | - | - | The SORTIE PHASES chips on the briefing screen; a step's "chip" lights one. |
| `steps[]` | `string` | - | - | A phase's name. |
| `slides` | `array<object>` | - | - | The old wall projector's slides; only their "lines" are still used (the lounge's lines when there's no "briefing"). |
| `slides[]` | `object` | - | - | One slide. |
| `slides[].lines` | `array<id>` | - | - | Briefing line ids said when the mission has no "briefing" steps. |
| `slides[].lines[]` | `id` | - | - | A line in data/briefing_lines.json. |
| `slides[].title` | `any` | - | - | Not shown in the game now (read only by the old wall projector, scripts/projector.gd, which nothing opens). |
| `slides[].show` | `any` | - | - | Not shown in the game now (read only by the old wall projector, scripts/projector.gd, which nothing opens). |
| `slides[].step` | `any` | - | - | Not shown in the game now (read only by the old wall projector, scripts/projector.gd, which nothing opens). |
| `slides[].focus` | `any` | - | - | Not shown in the game now (read only by the old wall projector, scripts/projector.gd, which nothing opens). |
| `slides[].rally` | `any` | - | - | Not shown in the game now (read only by the old wall projector, scripts/projector.gd, which nothing opens). |
| `lounge_cast` | `object` | - | - | Hotaru Flight in the lounge while this mission is selected or primed; Tachibana briefs. |
| `lounge_cast.cast` | `id` | - | one of `hotaru` | The cast. |
| `lounge_cast.lobby` | `string` | `"first_time_only"` | one of `first_time_only`, `always`, `never` | Where they wait: first_time_only (the lobby until the progress mission was attempted on this base, then the briefing room), always (the lobby), never (the briefing room). |
| `lounge_cast.progress` | `id` | - | - | The mission whose first attempt moves them out of the lobby (default this one). |
| `lounge_cast.banter` | `string` | `""` | - | Their banter lines' id prefix ("t_", "p_"). |
| `lounge_cast._<comment>` | `any` | - | - | A comment: not read. |
| `formations` | `array<object>` | - | - | The BETA formations (herds). None: the corridor demo's three waves and main herd. |
| `formations[]` | `object` | - | - | One formation, moving as one blob. |
| `formations[].z` | `number` | required | - | Its centre's world z (m). |
| `formations[].x` | `number` | `0` | - | Its centre's offset from the corridor road (m); used when there's no "wx". |
| `formations[].wx` | `number` | - | - | Its centre's world x (m). |
| `formations[].rx` | `number` | required | at least 0 | Half width (m). |
| `formations[].rz` | `number` | required | at least 0 | Half depth (m). |
| `formations[].count` | `int` | required | at least 0 | How many BETA (Laser-class come on top). |
| `formations[].mix` | `object` | required | - | Share of each kind: {kind: fraction}; each kind gets int(count x share). |
| `formations[].classes` | `object` | - | - | A mod's own BETA classes (data/beta_kinds.json "classes") in it. |
| `formations[].classes.<class>` | `number` | - | 0 to 1 | That class's share of its BETA of the class it's based on. |
| `formations[].lasers` | `int` | `0` | at least 0 | Laser-class in it (a Laser-class group keeps its ground, moves slowly). |
| `formations[].laser_spread` | `number` | `70` | at least 0 | How far apart its Laser-class stand (m). |
| `formations[].pack` | `number` | - | at least 0 | Body-to-body spacing (m): the small kinds stand in a tight block. |
| `formations[].line` | `bool` | `false` | - | A line's wave: keeps its own ground (not spread out). |
| `formations[].column` | `array<number>` | - | - | [x, z, length]: a stream rolling up on (x, z) instead of a blob, length m deep. |
| `formations[].nest` | `int` | `-1` | - | The operation's nest it belongs to (woken with it). |
| `formations[].asleep` | `bool` | `false` | - | Hidden and not simulated until a cue (or wake_r) wakes it. |
| `formations[].wake_r` | `number` | - | at least 0 | Asleep: wakes, with its nest, when a pilot is this near its edge (m). |
| `formations[].shown` | `bool` | `false` | - | Asleep but drawn where it stands. |
| `formations[].lurk` | `bool` | `false` | - | Asleep and off every sensor until let out. |
| `formations[].unreported` | `bool` | `false` | - | A Laser-class group nobody has reported yet. |
| `formations[].hidden` | `bool` | `false` | - | On nobody's radar or map until found. |
| `formations[].late` | `number` | `-1` | - | Laser-class brought in this many seconds into the kill (the wave director). |
| `formations[].face` | `array<number>` | - | - | [dx, dz]: the way it will travel when not south (its Destroyer-class on that edge). |
| `formations[].drift` | `number` | - | - | Its speed along z when it holds its ground (m/s). |
| `formations[].heading` | `number` | - | - | Advance some other way than south (deg, 0 north, 90 west). |
| `formations[].ashore` | `bool` | `false` | - | Comes out of the sea: walks on till it's on dry land. |
| `formations[].dust` | `number` | `1` | at least 0 | Its dust bands (x; 0 none). |
| `formations[].assault` | `bool` | `false` | - | Driven at the defence line instead of halting out of reach. |
| `formations[].assault_speed` | `number` | `9` | at least 0 | The assault's speed (m/s). |
| `formations[].assault_delay` | `number` | `0` | at least 0 | Seconds before the assault starts. |
| `formations[].at` | `array<number>` or `string` | - | - | A sortie type's own formations only: its place (resolved by the compile into x/wx and z). |
| `formations[].group` | `string` | `""` | - | Its group name: story cues wake / send a group. |
| `formations[].roll` | `string` | - | - | A sortie type's own: the formation exists only when that sub-roll came up. |
| `formations[].nest_slot` | `int` | `0` | at least 0 | A sortie type's own: kept only when the grade's nest has more groups than this. |
| `formations[].mix.<kind>` | `number` | - | 0 to 1; one of `tank`, `warrior`, `grappler`, `destroyer` | That kind's share (0 to 1). |
| `formations[].at[]` | `number` | - | - | A coordinate (m). |
| `formations[].column[]` | `number` | - | - | x, z (m) or the length (m). |
| `formations[].face[]` | `number` | - | - | One axis. |
| `formations[]._<comment>` | `any` | - | - | A comment: not read. |
| `big_beta` | `array<object>` | - | - | Big BETA on the map (data/beta_big.json), at most 12, in order (every machine the same). |
| `big_beta[]` | `object` | - | - | One big BETA. |
| `big_beta[].class` | `id` | required | - | Which: an id in data/beta_big.json. |
| `big_beta[].at` | `array<number>` | - | - | [x, z] in m (or give x and z). |
| `big_beta[].x` | `number` | - | - | World x (m), without at. |
| `big_beta[].z` | `number` | - | - | World z (m), without at. |
| `big_beta[].yaw` | `number` | - | - | Facing (deg, 0 north, 90 west). Left out: facing the flight's start. |
| `big_beta[].wake_r` | `number` | `0` | at least 0 | It sleeps until a pilot is this near, m. 0: awake from the start. |
| `heavy_lasers` | `array<object>` | - | - | Heavy Laser-class on the map, in order (every machine the same). |
| `heavy_lasers[]` | `object` | - | - | One Heavy Laser-class. |
| `heavy_lasers[].at` | `string` | - | - | A zone place name (or give x and z). |
| `heavy_lasers[].x` | `number` | `0` | - | World x (m). |
| `heavy_lasers[].z` | `number` | `0` | - | World z (m). |
| `heavy_lasers[].yaw` | `number` | - | - | Facing (deg); default: facing the flight's start. |
| `heavy_lasers[].first` | `number` | - | at least 0 | Seconds before its first charge; over 9000: held back until the story's "heavy_go". |
| `heavy_ship` | `object` | - | - | Heavy Laser-class fire on ships. |
| `heavy_ship.cool` | `number` | - | - | Seconds between its shots at ships. |
| `heavy_ship.hits` | `int` | `1` | at least 1 | Hits a ship takes to sink. |
| `heavy_ship.first` | `bool` | `false` | - | Ships are its first targets. |
| `forts` | `array<object>` | - | - | Fort-class on the map (each its place in the list as its id). |
| `forts[]` | `object` | - | - | One Fort-class. |
| `forts[].x` | `number` | `0` | - | World x (m). |
| `forts[].z` | `number` | `0` | - | World z (m). |
| `forts[].yaw` | `number` | - | - | Facing (deg); default: facing the flight's start. |
| `forts[].wake_r` | `number` | `0` | at least 0 | Asleep until a pilot is this close (m); 0: awake. |
| `forts[].goal` | `array<number>` | - | - | [x, z]: it marches there on the story's "fort_go". |
| `forts[].goal[]` | `number` | - | - | A coordinate (m). |
| `forts[].hunt_r` | `number` | `450` | - | Marching: it turns on targets this near (m). |
| `forts[].surf` | `number` | `0` | - | Starts under the sea this deep (m) until sent. |
| `hl_spot_charge` | `bool` | `false` | - | The strain watch's Heavy Laser-class charge calls stay quiet. |
| `hl_calls_scripted` | `bool` | `false` | - | The story says the Heavy Laser-class alarm and "it's down" itself: the strain watch doesn't. |
| `allies` | `array<object>` | - | - | Allied ground groups spawned at the start (in this order on every machine). |
| `allies[]` | `object` | - | - | One allied group. |
| `allies[].type` | `id` | `"mbt"` | - | The vehicle type: a key of data/allies.json (mbt, ifv, jeep, truck, mlrs, howitzer, spg, a6, a10, bus ...). |
| `allies[].name` | `string` | `"<type>_<n>"` | - | Its name: cues and orders use it. |
| `allies[].at` | `array<number>` or `string` or `object` | `[0, 0]` | - | Where it forms up: [x, z] (m), {x, z} or a zone place name. |
| `allies[].count` | `int` | `1` | - | How many vehicles. |
| `allies[].orders` | `string` | `"hold"` | one of `hold`, `advance`, `retreat`, `fire_at`, `patrol`, `go`, `silent` | Its first orders. |
| `allies[].face` | `number` or `string` | `0` | - | Facing (deg, 0 = north / -z). |
| `allies[].offset` | `array<number>` | `[0, 0]` | - | [x, z] offset in its facing frame (m). |
| `allies[].formation` | `string` | `"line"` | one of `line`, `column`, `wedge` | How it forms up. |
| `allies[].spacing` | `number` | - | - | Gap between vehicles (m; default from its size). |
| `allies[].route` | `array` | `[]` | - | Points it drives in column first, then forms up at "at". |
| `allies[].target` | `array<number>` or `string` | - | - | fire_at: the point its guns shell. |
| `allies[].rally` | `array<number>` or `string` | - | - | retreat: where it falls back to (default 800 m from the threat). |
| `allies[].distance` | `number` | `500` | - | advance: how far it moves toward the threat (m). |
| `allies[].speed` | `number` | - | - | Its top speed cap (m/s). |
| `allies[].pace` | `number` | - | - | Its own pace over the type's speed (m/s). |
| `allies[].wrecked` | `int` | `0` | - | The first N start as burning wrecks. |
| `allies[].delay` | `number` | - | - | Holds fire this long at the start (s). |
| `allies[].range_k` | `number` | `1` | - | Its weapons' reach (x). |
| `allies[].ammo_k` | `number` | `1` | - | Its magazines (x); a rearm refills to this. |
| `allies[].go_spacing` | `number` | - | - | "go" orders: the line this wide where it's sent (m). |
| `allies[].held_back` | `any` | - | - | Present: kept out of the fight until ordered in. |
| `allies[].livery` | `string` or `object` | - | - | A walker's livery (over the type's). |
| `allies[].leash` | `number` | - | - | A walker's leash from its post (m). |
| `allies[].a10_rack` | `bool` | `false` | - | A reloading stand in front of it (walkers with a mech). |
| `allies[].at[]` | `number` | - | - | A coordinate (m). |
| `allies[].offset[]` | `number` | - | - | Offset (m). |
| `allies[].route[]` | `array<number>` or `string` | - | - | A route point. |
| `allies[].route[][]` | `number` | - | - | A coordinate (m). |
| `allies[].target[]` | `number` | - | - | A coordinate (m). |
| `allies[].rally[]` | `number` | - | - | A coordinate (m). |
| `allies[].at.x` | `number` | - | - | World x (m). |
| `allies[].at.z` | `number` | - | - | World z (m). |
| `allies[]._<comment>` | `any` | - | - | A comment: not read. |
| `allies_later` | `object` | - | - | Groups that come later by wave: {wave: [groups]} (landing craft bring them ashore on "craft_run"). |
| `allies_later.<wave>` | `array<object>` | - | - | That wave's groups (craft i brings group i). |
| `allies_later.<wave>[]` | `object` | - | - | One allied group. |
| `allies_later.<wave>[].type` | `id` | `"mbt"` | - | The vehicle type: a key of data/allies.json (mbt, ifv, jeep, truck, mlrs, howitzer, spg, a6, a10, bus ...). |
| `allies_later.<wave>[].name` | `string` | `"<type>_<n>"` | - | Its name: cues and orders use it. |
| `allies_later.<wave>[].at` | `array<number>` or `string` or `object` | `[0, 0]` | - | Where it forms up: [x, z] (m), {x, z} or a zone place name. |
| `allies_later.<wave>[].count` | `int` | `1` | - | How many vehicles. |
| `allies_later.<wave>[].orders` | `string` | `"hold"` | one of `hold`, `advance`, `retreat`, `fire_at`, `patrol`, `go`, `silent` | Its first orders. |
| `allies_later.<wave>[].face` | `number` or `string` | `0` | - | Facing (deg, 0 = north / -z). |
| `allies_later.<wave>[].offset` | `array<number>` | `[0, 0]` | - | [x, z] offset in its facing frame (m). |
| `allies_later.<wave>[].formation` | `string` | `"line"` | one of `line`, `column`, `wedge` | How it forms up. |
| `allies_later.<wave>[].spacing` | `number` | - | - | Gap between vehicles (m; default from its size). |
| `allies_later.<wave>[].route` | `array` | `[]` | - | Points it drives in column first, then forms up at "at". |
| `allies_later.<wave>[].target` | `array<number>` or `string` | - | - | fire_at: the point its guns shell. |
| `allies_later.<wave>[].rally` | `array<number>` or `string` | - | - | retreat: where it falls back to (default 800 m from the threat). |
| `allies_later.<wave>[].distance` | `number` | `500` | - | advance: how far it moves toward the threat (m). |
| `allies_later.<wave>[].speed` | `number` | - | - | Its top speed cap (m/s). |
| `allies_later.<wave>[].pace` | `number` | - | - | Its own pace over the type's speed (m/s). |
| `allies_later.<wave>[].wrecked` | `int` | `0` | - | The first N start as burning wrecks. |
| `allies_later.<wave>[].delay` | `number` | - | - | Holds fire this long at the start (s). |
| `allies_later.<wave>[].range_k` | `number` | `1` | - | Its weapons' reach (x). |
| `allies_later.<wave>[].ammo_k` | `number` | `1` | - | Its magazines (x); a rearm refills to this. |
| `allies_later.<wave>[].go_spacing` | `number` | - | - | "go" orders: the line this wide where it's sent (m). |
| `allies_later.<wave>[].held_back` | `any` | - | - | Present: kept out of the fight until ordered in. |
| `allies_later.<wave>[].livery` | `string` or `object` | - | - | A walker's livery (over the type's). |
| `allies_later.<wave>[].leash` | `number` | - | - | A walker's leash from its post (m). |
| `allies_later.<wave>[].a10_rack` | `bool` | `false` | - | A reloading stand in front of it (walkers with a mech). |
| `allies_later.<wave>[].at[]` | `number` | - | - | A coordinate (m). |
| `allies_later.<wave>[].offset[]` | `number` | - | - | Offset (m). |
| `allies_later.<wave>[].route[]` | `array<number>` or `string` | - | - | A route point. |
| `allies_later.<wave>[].route[][]` | `number` | - | - | A coordinate (m). |
| `allies_later.<wave>[].target[]` | `number` | - | - | A coordinate (m). |
| `allies_later.<wave>[].rally[]` | `number` | - | - | A coordinate (m). |
| `allies_later.<wave>[].at.x` | `number` | - | - | World x (m). |
| `allies_later.<wave>[].at.z` | `number` | - | - | World z (m). |
| `allies_later.<wave>[].of` | `int` | `1` | - | A convoy placeholder: how many groups it stands for. |
| `allies_later.<wave>[]._<comment>` | `any` | - | - | A comment: not read. |
| `allies_later.<wave>[]._convoy` | `any` | - | - | A convoy placeholder's marker (read as data, not a comment). |
| `ally_aim` | `object` | - | - | The army's aim: less accurate at range. |
| `ally_aim.near` | `number` | - | - | Full accuracy within this (m). |
| `ally_aim.far` | `number` | - | - | The worst accuracy from this (m). |
| `ally_aim.spread_x` | `number` | - | - | Direct fire's spread at "far" (x). |
| `ally_aim.shell_scatter` | `number` | - | - | A main gun's shell lands up to this share of the range off at "far". |
| `allies_spectator` | `bool` | `false` | - | The player isn't BETA prey (the allies test scene). |
| `landing_craft` | `object` | - | - | Landing craft that bring "allies_later" waves ashore. |
| `landing_craft.from` | `array<number>` | `[0, 12600]` | - | Where they set out (the fleet) [x, z]. |
| `landing_craft.from[]` | `number` | - | - | A coordinate (m). |
| `landing_craft.speed` | `number` | `9` | - | Their speed (m/s). |
| `landing_craft.waves` | `object` | - | - | {wave: {beach, eta, hit}}. |
| `landing_craft.waves.<wave>` | `object` | - | - | One wave of craft (the story cue [t, "craft_run", wave] sends it). |
| `landing_craft.waves.<wave>.beach` | `array<array<number>>` | - | - | One beaching point per craft [[x, z], ...]. |
| `landing_craft.waves.<wave>.beach[]` | `array<number>` | - | - | A point. |
| `landing_craft.waves.<wave>.beach[][]` | `number` | - | - | A coordinate (m). |
| `landing_craft.waves.<wave>.eta` | `number` | - | - | Seconds from the cue to grounding. |
| `landing_craft.waves.<wave>.hit` | `array<int>` | - | - | Craft (indices) hit on the way in: they burn and their group never lands. |
| `landing_craft.waves.<wave>.hit[]` | `int` | - | - | A craft index. |
| `fleet` | `object` | - | - | A fleet standing off the coast (the story's "fleet" wins; else this; else the zone's). |
| `fleet.carrier` | `array<number>` | `[0, 0, 0]` | - | The TSF carrier [x, z, heading deg]. |
| `fleet.carrier[]` | `number` | - | - | x, z (m) or heading (deg). |
| `fleet.carrier_model` | `id` | `"tsf_carrier"` | - | The carrier's hull. |
| `fleet.carriers` | `array<array>` | - | - | More carriers [x, z, heading, allies' pad bool]. |
| `fleet.carriers[]` | `array` | - | - | One carrier. |
| `fleet.carriers[][]` | `number` or `bool` | - | - | x, z, heading; true: its deck is ground for the allies. |
| `fleet.carriers_model` | `id` | - | - | Those carriers' hull (default carrier_model). |
| `fleet.battleships` | `array<array>` | - | - | [[x, z, heading, hull number], ...]. |
| `fleet.battleships[]` | `array<number>` | - | - | One battleship. |
| `fleet.battleships[][]` | `number` | - | - | x, z (m), heading (deg), hull number. |
| `fleet.escorts` | `array<array>` | - | - | Destroyer escorts [[x, z, heading], ...]. |
| `fleet.escorts[]` | `array<number>` | - | - | One escort. |
| `fleet.escorts[][]` | `number` | - | - | x, z (m), heading (deg). |
| `fleet.bombard` | `object` | - | - | The battleships' shelling (story cue [t, "fleet_fire", true/false]). |
| `fleet.bombard.at` | `array<array<number>>` | - | - | Points shelled [[x, z], ...]. |
| `fleet.bombard.at[]` | `array<number>` | - | - | A point. |
| `fleet.bombard.at[][]` | `number` | - | - | A coordinate (m). |
| `fleet.bombard.gap` | `number` | `9` | - | Seconds between salvos. |
| `fleet.bombard.tof` | `number` | `8` | - | Shell flight time (s). |
| `fleet.bombard.first` | `number` | `3` | - | Seconds before the first. |
| `fleet.bombard.stagger` | `number` | `1.4` | - | Seconds between guns. |
| `fleet.bombard.seed` | `number` | `46` | - | Its random seed. |
| `fleet.bombard.ships` | `array<int>` | - | - | Which battleships fire (bombard default: all but the far_bombard's). |
| `fleet.bombard.ships[]` | `int` | - | - | A battleship index. |
| `fleet.far_bombard` | `object` | - | - | The far battleships' shelling down the coast (flashes only), on all mission. |
| `fleet.far_bombard.at` | `array<array<number>>` | - | - | Points shelled [[x, z], ...]. |
| `fleet.far_bombard.at[]` | `array<number>` | - | - | A point. |
| `fleet.far_bombard.at[][]` | `number` | - | - | A coordinate (m). |
| `fleet.far_bombard.gap` | `number` | `16` | - | Seconds between salvos. |
| `fleet.far_bombard.tof` | `number` | `10` | - | Shell flight time (s). |
| `fleet.far_bombard.first` | `number` | `6` | - | Seconds before the first. |
| `fleet.far_bombard.stagger` | `number` | `5` | - | Seconds between guns. |
| `fleet.far_bombard.seed` | `number` | `47` | - | Its random seed. |
| `fleet.far_bombard.ships` | `array<int>` | - | - | Which battleships fire (bombard default: all but the far_bombard's). |
| `fleet.far_bombard.ships[]` | `int` | - | - | A battleship index. |
| `fleet.damage` | `object` | - | - | The fleet under fire: the Laser-class burn the ships, a Heavy Laser-class cripples one (our carrier only scarred). |
| `fleet.damage.protect` | `any` | - | - | Not read by the game (a note / leftover): our carrier is always the protected ship. |
| `fleet.damage.seed` | `int` | `77` | - | Its random seed. |
| `fleet.damage.far_lasers` | `array<array<number>>` | - | - | Where the front's far-off beams come from, for ships out of every real Laser-class's reach [[x, z], ...]. |
| `fleet.damage.far_lasers[]` | `array<number>` | - | - | One point. |
| `fleet.damage.far_lasers[][]` | `number` | - | - | A coordinate (m). |
| `zone_defences` | `bool` | `true` | - | Build the zone's standing defence line when the mission has no "defences" (false: none). |
| `defences` | `object` | - | - | Front-line defences: trenches, guns, bunkers and their soldiers. A single line may sit at the top level (line, depth, guns...). |
| `defences.seed` | `int` | `1` | - | Its random seed. |
| `defences.garrison` | `string` | `"full"` | one of `full`, `half`, `skeleton`, `none` | How many soldiers man the lines. |
| `defences.aim` | `object` | - | - | The guns' aim, less accurate at range. |
| `defences.aim.near` | `number` | `300` | - | Full accuracy within this (m). |
| `defences.aim.far` | `number` | `900` | - | The worst from this (m). |
| `defences.aim.far_hit` | `number` | `1` | - | The hit chance's share left at "far". |
| `defences.lines` | `array<object>` | - | - | Trench lines. |
| `defences.lines[]` | `object` | - | - | One trench line. |
| `defences.lines[].line` | `array<array<number>>` | - | - | The trench line's points [[x, z], ...] (or zone place names). |
| `defences.lines[].front` | `array<number>` | `[0, -1]` | - | [dx, dz] toward the enemy. |
| `defences.lines[].enemy` | `array<number>` | - | - | Or: a point [x, z] the line faces. |
| `defences.lines[].depth` | `int` | `2` | 1 to 3 | Trench rows (1 to 3). |
| `defences.lines[].row_gap` | `number` | `70` | - | Gap between rows (m). |
| `defences.lines[].comm_every` | `number` | `220` | - | A communication trench every this many m. |
| `defences.lines[].bunkers` | `int` | `0` | - | Bunkers along it. |
| `defences.lines[].pillboxes` | `int` | `0` | - | Pillboxes along it. |
| `defences.lines[].wire` | `bool` | `true` | - | Wire belts in front. |
| `defences.lines[].hedgehogs` | `bool` | `true` | - | Hedgehog fields in front. |
| `defences.lines[].mines` | `bool` | `true` | - | Minefield signs in front. |
| `defences.lines[].searchlights` | `number` | `600` | - | Searchlights this many m apart (0: none). |
| `defences.lines[].command` | `bool` | `true` | - | A command post with its radio mast. |
| `defences.lines[].ammo` | `int` | `2` | - | Ammo dumps. |
| `defences.lines[].garrison` | `string` | - | one of `full`, `half`, `skeleton`, `none` | This line's own garrison. |
| `defences.lines[].hasty` | `bool` | `false` | - | No trenches: sandbagged gun pits every "every" m. |
| `defences.lines[].pits` | `array<string>` | `["hmg", "hmg", "autocannon"]` | - | hasty: the pits' gun kinds in turn. |
| `defences.lines[].every` | `number` | `90` | - | hasty: a pit every this many m. |
| `defences.lines[].guns` | `array<object>` | - | - | Guns along it: {type, count} or {type, every m}, or one at a place. |
| `defences.lines[].line[]` | `array<number>` or `string` | - | - | A point. |
| `defences.lines[].line[][]` | `number` | - | - | A coordinate (m). |
| `defences.lines[].front[]` | `number` | - | - | One axis. |
| `defences.lines[].enemy[]` | `number` | - | - | A coordinate (m). |
| `defences.lines[].pits[]` | `string` | - | - | A gun kind. |
| `defences.lines[].guns[]` | `object` | - | - | One gun spec. |
| `defences.lines[].guns[].type` | `string` | `"hmg"` | one of `hmg`, `autocannon`, `heavy`, `mortar`, `rockets`, `bunker`, `pillbox`, `command`, `ammo` | The gun. |
| `defences.lines[].guns[].count` | `int` | `0` | - | How many along the line. |
| `defences.lines[].guns[].every` | `number` | - | - | Or: one every this many m. |
| `defences.lines[].guns[].offset` | `number` | `0` | - | Moved this far back from its usual place (m). |
| `defences.lines[].guns[].group` | `int` | `1` | - | Guns per pit (mortars 2). |
| `defences.lines[].guns[].at` | `array<number>` or `string` | - | - | One gun at this place instead. |
| `defences.lines[].guns[].at[]` | `number` | - | - | A coordinate (m). |
| `defences.lines[].guns[].facing` | `number` | - | - | That gun's facing (deg). |
| `defences.line` | `array<array<number>>` | - | - | The trench line's points [[x, z], ...] (or zone place names). |
| `defences.front` | `array<number>` | `[0, -1]` | - | [dx, dz] toward the enemy. |
| `defences.enemy` | `array<number>` | - | - | Or: a point [x, z] the line faces. |
| `defences.depth` | `int` | `2` | 1 to 3 | Trench rows (1 to 3). |
| `defences.row_gap` | `number` | `70` | - | Gap between rows (m). |
| `defences.comm_every` | `number` | `220` | - | A communication trench every this many m. |
| `defences.bunkers` | `int` | `0` | - | Bunkers along it. |
| `defences.pillboxes` | `int` | `0` | - | Pillboxes along it. |
| `defences.wire` | `bool` | `true` | - | Wire belts in front. |
| `defences.hedgehogs` | `bool` | `true` | - | Hedgehog fields in front. |
| `defences.mines` | `bool` | `true` | - | Minefield signs in front. |
| `defences.searchlights` | `number` | `600` | - | Searchlights this many m apart (0: none). |
| `defences.command` | `bool` | `true` | - | A command post with its radio mast. |
| `defences.ammo` | `int` | `2` | - | Ammo dumps. |
| `defences.hasty` | `bool` | `false` | - | No trenches: sandbagged gun pits every "every" m. |
| `defences.pits` | `array<string>` | `["hmg", "hmg", "autocannon"]` | - | hasty: the pits' gun kinds in turn. |
| `defences.every` | `number` | `90` | - | hasty: a pit every this many m. |
| `defences.guns` | `array<object>` | - | - | Guns along it: {type, count} or {type, every m}, or one at a place. |
| `defences.line[]` | `array<number>` or `string` | - | - | A point. |
| `defences.line[][]` | `number` | - | - | A coordinate (m). |
| `defences.front[]` | `number` | - | - | One axis. |
| `defences.enemy[]` | `number` | - | - | A coordinate (m). |
| `defences.pits[]` | `string` | - | - | A gun kind. |
| `defences.guns[]` | `object` | - | - | One gun spec. |
| `defences.guns[].type` | `string` | `"hmg"` | one of `hmg`, `autocannon`, `heavy`, `mortar`, `rockets`, `bunker`, `pillbox`, `command`, `ammo` | The gun. |
| `defences.guns[].count` | `int` | `0` | - | How many along the line. |
| `defences.guns[].every` | `number` | - | - | Or: one every this many m. |
| `defences.guns[].offset` | `number` | `0` | - | Moved this far back from its usual place (m). |
| `defences.guns[].group` | `int` | `1` | - | Guns per pit (mortars 2). |
| `defences.guns[].at` | `array<number>` or `string` | - | - | One gun at this place instead. |
| `defences.guns[].at[]` | `number` | - | - | A coordinate (m). |
| `defences.guns[].facing` | `number` | - | - | That gun's facing (deg). |
| `defences.positions` | `array<object>` | - | - | Single placed positions. |
| `defences.positions[]` | `object` | - | - | One position. |
| `defences.positions[].prefab` | `string` | `"hmg"` | one of `hmg`, `autocannon`, `heavy`, `mortar`, `rockets`, `bunker`, `pillbox`, `command`, `ammo`, `strongpoint`, `mortar_battery`, `heavy_battery` | What's placed. |
| `defences.positions[].at` | `array<number>` or `string` | `[0, 0]` | - | Where: [x, z] (m) or a zone place name. |
| `defences.positions[].at[]` | `number` | - | - | A coordinate (m). |
| `defences.positions[].facing` | `number` | - | - | Facing (deg, 0 north, 90 east). |
| `defences.positions[].front` | `array<number>` | - | - | Or: the way it faces [dx, dz]. |
| `defences.positions[].front[]` | `number` | - | - | One axis. |
| `defences.positions[].id` | `string` | - | - | Its name, for a custom mission's "loss" event (`post:<id>`). |
| `defences.positions[].hp` | `number` | - | - | Each structure's health, over its kind's own. |
| `defences.positions[].mast` | `bool` | `false` | - | A radio mast beside it. |
| `defences.ridge` | `array<object>` | - | - | THE SEAWALL's ridge sites (batteries, radars, masts): see the zone's defences. |
| `defences.ridge_front` | `array<number>` | - | - | The way the ridge sites face [dx, dz]. |
| `defences.ridge_reach` | `number` | - | - | How far the ridge sites reach (m). |
| `defences._<comment>` | `any` | - | - | A comment: not read. |
| `resupply` | `object` | - | - | The supply convoy, the supply drop and the flight's own drop request (keys as a sortie piece's "resupply": see sorties-piece). |
| `supply_pods` | `array<object>` | - | at most 8 | Supply containers on the ground from the start: {id, at: [x, z], face, load: rifles \| melee \| fuel, refill_s: 30 to 1800, or none to be used once}. |
| `operation` | `object` | - | - | An old multi-nest operation (no mission in the game uses it now): nests taken one by one, then a carpet bombing from a rally point. |
| `operation.nests` | `array<object>` | - | - | The Laser-class nests in order (formations with that "nest" index). |
| `operation.nests[]` | `object` | - | - | One nest. |
| `operation.nests[].name` | `string` | - | - | Its name. |
| `operation.nests[].name_ja` | `string` | - | - | Its name in Japanese. |
| `operation.nests[].where` | `string` | - | - | Where it is (the projector caption). |
| `operation.nests[].call_assault` | `id` | - | - | The radio line on the assault. |
| `operation.nests[].call_clear` | `id` | - | - | The radio line when it's clear. |
| `operation.nests[].react_assault` | `array<id>` | - | - | Replies to the assault call. |
| `operation.nests[].react_clear` | `array<id>` | - | - | Replies to the clear call. |
| `operation.nests[].wrecks` | `array<array<number>>` | - | - | Dead TSF dropped in as it wakes [[x, z, yaw], ...]. |
| `operation.rally` | `array<number>` | - | - | The rally point [x, z] the wing pulls back to. |
| `operation.rally_r` | `number` | - | - | Its radius (m; default 700). |
| `operation.radio_script` | `array<array>` | - | - | The launch chatter: [[t s, line id], ...]. |
| `operation.commit_t` | `number` | - | - | The bombers' commit point (mission s); -1 none. |
| `operation.abort_call` | `id` | - | - | CP's line when the strike is aborted. |
| `operation.window_call` | `id` | - | - | CP's line as the window closes. |
| `operation.bomb_eta` | `number` | - | - | Bombers' time to the target (s). |
| `operation.bomb_stagger` | `number` | - | - | Seconds between the bombers. |
| `operation.no_barks` | `bool` | - | - | No ambient barks. |
| `operation.divert` | `object` | - | - | Sent to a failing wing's nest. |
| `operation.divert.wing` | `string` | - | - | The wing. |
| `operation.divert.after_nest` | `int` | - | - | After this nest. |
| `operation.divert.calls` | `array` | - | - | Its radio calls. |
| `operation.wings` | `array<object>` | - | - | Other flights hitting their own nests (not simulated: a timeline of calls). |
| `operation.wings[]` | `object` | - | - | One wing. |
| `operation.wings[].name` | `string` | - | - | Its callsign. |
| `operation.wings[].target` | `array<number>` | - | - | Its nest [x, z]. |
| `operation.wings[].events` | `array<array>` | - | - | [t, id, status, fx] calls. |
| `operation.wings[].fails` | `bool` | - | - | It loses its fight. |
| `operation.regiment` | `object` | - | - | An allied unit being overrun on the way in. |
| `operation.regiment.name` | `string` | - | - | Its name. |
| `operation.regiment.at` | `array<number>` | - | - | Where it is. |
| `operation.regiment.groups` | `array<string>` | - | - | Its allies groups. |
| `operation.regiment.blob` | `int` | - | - | The formation rolling onto it. |
| `operation.regiment.calls` | `array` | - | - | Its open-channel calls. |
| `operation.regiment.call_r` | `number` | - | - | Calls within this (m). |
| `operation.regiment.help_r` | `number` | - | - | A pilot this near is helping (m). |
| `operation.regiment.attrition` | `number` | - | - | Scripted losses while nobody helps. |
| `operation.regiment.retreat_to` | `array<number>` | - | - | Survivors fall back here. |
| `operation.regiment.saved_frac` | `number` | - | - | Share left that counts as saved. |
| `operation.regiment.wave_speed` | `number` | - | - | The wave's speed (m/s). |
| `active_cap` | `int` | - | 320 to 2000 | Most BETA fighting one by one at once, all mission long, over the paces' own active_cap; left out: the mission's own (320, or its paces'). Raise with caution: it costs CPU, and in multiplayer the host's PC does all of that work, so the host needs a good rig. |
| `respawns` | `int` | `0` | -1 to 99 | ARCADE RESPAWNS: each human pilot's machine lost n more times (-1 unlimited, 0 off). Set by a GAME OPERATION. |
| `pvp` | `string` | - | one of `teams`, `ffa` | PvP between the human pilots (a GAME OPERATION's change; works only on a game operation). |
| `kill_goal` | `int` | `0` | 0 to 99 | With pvp: first to this many kills wins (0: the mission's own end). |
| `game_operation` | `object` | - | - | The GAME OPERATION's changes as applied (set by the game; the logs and PvP read it). |
| `op_flights` | `array<object>` | - | - | A GAME OPERATION's placed flights (see the operations reference). |
| `op_herds` | `array<object>` | - | - | A GAME OPERATION's placed herds (see the operations reference). |
| `pod_points` | `array<object>` | - | - | Pod drop points: where AI pilots take an ejected pilot's pod, and where a pod set down is saved: {at: [x, z]}. The nearest with no BETA within 300 m; none: the flight's home. |
| `fcp` | `array<object>` | - | - | A GAME OPERATION's Forward Command Posts and FARPs: {id, at: [x, z], face, farp: true for a FARP (no respawns), service: false for one out of use}. A frame that refits a TSF and, with respawns, sends out fresh ones, until the defences position named `op_<id>` is destroyed. |
| `sortie_type` | `id` | - | - | Written by the sortie compiler, not for a hand-written file: the sortie type compiled. |
| `sortie_roll` | `object` | - | - | Written by the sortie compiler, not for a hand-written file: the roll flown (seed, zone, picks, grade...): travels in the prime. |
| `sortie_facts` | `array<object>` | - | - | Written by the sortie compiler, not for a hand-written file: the facts the briefing and the flight reveal. |
| `sortie_stages` | `array<object>` | - | - | Written by the sortie compiler, not for a hand-written file: the stages and the variants picked. |
| `sortie_objective` | `object` | - | - | Written by the sortie compiler, not for a hand-written file: the type's objective. |
| `sortie_abort_stages` | `array` | - | - | Written by the sortie compiler, not for a hand-written file: the type's abort stages. |
| `sortie_knobs` | `object` | - | - | Written by the sortie compiler, not for a hand-written file: the grade's BETA knobs. |
| `sortie_tier` | `string` | - | - | Written by the sortie compiler, not for a hand-written file: the grade letter flown. |
| `sortie_tier_desc` | `string` | - | - | Written by the sortie compiler, not for a hand-written file: the grade's description. |
| `sortie_prop_start` | `number` | - | - | Written by the sortie compiler, not for a hand-written file: a start already flying a while: its tank. |
| `grade_rolled` | `bool` | - | - | Written by the sortie compiler, not for a hand-written file: the grade was rolled, not picked. |
| `hardship` | `object` | - | - | Written by the sortie compiler, not for a hand-written file: the debrief's FINAL grade spec (a rolled grade). |
| `hunt` | `object` | - | - | Written by the sortie compiler, not for a hand-written file: sEARCH AND DESTROY / THE CULL's block (from the type's "hunt"). |
| `evac` | `object` | - | - | Written by the sortie compiler, not for a hand-written file: the evacuation (from the type's and the town piece's "evac"). |
| `captain` | `object` | - | - | Written by the sortie compiler, not for a hand-written file: tHE CAPTAIN'S WING's block (from the type's "captain"). |
| `wave_line` | `object` | - | - | Written by the sortie compiler, not for a hand-written file: the broad front's layout (from the type's "wave_line"). |
| `front_life` | `object` | - | - | Written by the sortie compiler, not for a hand-written file: the front's life far off (from the type's "front_life"). |
| `d_budget` | `object` | - | - | Written by the sortie compiler, not for a hand-written file: the Destroyer-class budget a wave. |
| `wave_line.safe` | `array<number>` | - | - | Written by the sortie compiler: the carpet bombing's safe side (the extraction point). |
| `story` | `object` | - | - | A mission's story: the beat-by-beat script (lines, cues, the lead's orders, what ends each beat). Present = the mission runs on the story sequencer. |
| `story._<comment>` | `any` | - | - | A comment: not read. |
| `story.air_start` | `bool` | `false` | - | The flight starts in the air (NOE) instead of parked. |
| `story.alias` | `object` | - | - | Line swaps for this story: {line id: [ids...]} (a pool; "{flight}" in an id is filled with the flight name). |
| `story.alias._<comment>` | `any` | - | - | A comment: not read. |
| `story.alias.<line_id>` | `array<string>` or `string` | - | - | The line(s) said in place of that line id. |
| `story.alias.<line_id>[]` | `string` | - | - | A line id. |
| `story.army_net` | `object` | - | - | The line's own radio net faint under the radio (ArmyNet). |
| `story.army_net._<comment>` | `any` | - | - | A comment: not read. |
| `story.army_net.ctx` | `string` | - | - | Context (default: the zone's). |
| `story.army_net.gap_k` | `number` | `1.0` | at least 0 | Gap multiplier between transmissions. |
| `story.army_net.on` | `bool` | `false` | - | On from the start. |
| `story.army_net.siege_death_p` | `number` | - | 0 to 1 | Siege mode: chance a death is heard. |
| `story.army_net.takes` | `array<string>` | `["an_", "death_"]` | - | Line id prefixes its takes come from. |
| `story.army_net.takes[]` | `string` | - | - | A prefix. |
| `story.beat_alias` | `object` | - | - | Named alias sets a beat can switch on with its "alias": {set: {line id: [ids]}}. |
| `story.beat_alias.<beat>` | `object` | - | - | One alias set (its name is what a beat's "alias" names). |
| `story.beat_alias.<beat>.<line_id>` | `array<string>` or `string` | - | - | The line(s) said in place of that line id while the set is on. |
| `story.beat_alias.<beat>.<line_id>[]` | `string` | - | - | A line id. |
| `story.beats` | `array<object>` | required | - | The beats in order: each runs its cues and lead order until its "until" sends it to "next". |
| `story.beats[]` | `object` | - | - | One beat. |
| `story.beats[]._<comment>` | `any` | - | - | A comment: not read. |
| `story.beats[].alias` | `string` or `object` | - | - | Line swaps for this beat: a set name in story.beat_alias, or {line id: [ids]}. |
| `story.beats[].allies_note` | `array` | - | - | Sortie: [group, place, label]: "`<label>` n.n KM OUT" as the objective note. |
| `story.beats[].allies_note[]` | `string` or `array<number>` | - | - | The group, the place, the label. |
| `story.beats[].allies_note[][]` | `int` | - | - | One element of allies_note (see that key). |
| `story.beats[].awake` | `array<string>` | - | - | Groups awake when started here (their first wave). |
| `story.beats[].awake[]` | `string` | - | - | A group name. |
| `story.beats[].beta_speed` | `number` | - | at least 0 | BETA pace multiplier from this beat (default: story.beta_speed, else 1). |
| `story.beats[].chase` | `object` | - | - | The lead keeps behind a group's columns. |
| `story.beats[].chase.behind` | `number` | - | - | Metres behind its columns. |
| `story.beats[].chase.clear` | `number` | - | - | Clearance off the group's end (m). |
| `story.beats[].chase.group` | `string` | - | - | The group chased. |
| `story.beats[].chase.round` | `string` | - | - | Go round that end of the group first (e.g. "west"). |
| `story.beats[].chase.tail` | `number` | - | - | Distance off its tail (m). |
| `story.beats[].cues` | `array<array>` | - | - | Timed actions: [time, kind, args...]; see the cue kinds. |
| `story.beats[].cues[]` | `array` | - | one of `advance`, `advisory`, `air_raid`, `al_rounds`, `alarm`, `all_up`, `allow`, `ally_order`, `ally_rearm`, `ally_spawn`, `alt`, `army_loss`, `army_net`, `barrage`, `battery_watch`, `berserk`, `beta_speed`, `bombers`, `bombers_lost`, `breach_force`, `callouts`, `cat_lock`, `catapult`, `catch`, `chaff`, `chaos`, `charge_scale`, `civ_cars`, `convoy_call`, `convoy_pack`, `cover`, `craft_run`, `cut`, `deck_recover`, `depot`, `dist_call`, `dist_call_off`, `drift_squad`, `drop_queue`, `end`, `end_marked`, `end_sortie`, `evac_abandon`, `evac_alerts`, `evac_boarding_say`, `evac_breakdown`, `evac_bridge`, `evac_calm`, `evac_cam`, `evac_close`, `evac_follow`, `evac_last`, `evac_left_say`, `evac_net_last`, `evac_ships`, `evac_start`, `evac_trapped`, `evac_verdict`, `evac_verdict_bd`, `evac_verdict_last`, `evac_verdict_ships`, `evac_verdict_tr`, `evac_when`, `final_surge`, `fire_mission`, `fire_order`, `flank`, `fleet_aim`, `fleet_fire`, `fleet_forts`, `flightplan`, `form_lock`, `fort_go`, `fort_keep`, `frame_all`, `front_life`, `funeral`, `gallop_bring`, `goto`, `haf_allow`, `haf_deny`, `hangar`, `hangar_first`, `hangar_seq`, `hangar_walk`, `heavy_go`, `heavy_kill_rest`, `heavy_raise`, `hit`, `hold_fire`, `holo`, `hunt_done`, `hunt_done_check`, `hunt_end_call`, `hunt_phase`, `hunt_start`, `hunt_twist`, `interrupt`, `jam`, `jump_wreck`, `kill`, `laser_hold`, `laser_salvo`, `laser_tally`, `laser_tell`, `laser_wing`, `lasers_down`, `lasers_known`, `lead`, `lead_speed`, `leader`, `leak`, `line_guns`, `line_marks`, `mark`, `mark_end`, `mop_up`, `music`, `music_after`, `music_cut`, `music_out`, `music_swell`, `nest_support`, `objective`, `over`, `overrun`, `ow_hold`, `ow_mode`, `paint`, `park`, `perimeter`, `pfree`, `pilot`, `posts_off`, `pour`, `ppark`, `ppost`, `range`, `range_clear`, `raze`, `recall_call`, `reinforce`, `relief`, `rescue_hold`, `reveal`, `ring`, `rolled`, `rush`, `safe`, `safeties`, `say`, `say_exit`, `say_marked`, `say_once`, `sd_allow`, `settle`, `sfx`, `shake`, `shred`, `simbout`, `skill`, `sl_window`, `slots`, `spot`, `spot_road`, `story_radio`, `stream`, `strike_drop`, `struggle`, `supply_drop`, `supply_watch`, `the_end`, `thud`, `tsf_break`, `tsf_calloff`, `tsf_engage`, `tsf_more`, `tsf_runner`, `tube_seq`, `tube_sfx`, `unlurk`, `urgent`, `urgent_heard`, `urgent_once`, `wake`, `wall_breakable`, `weapons`, `winddown`, `wing_haf`, `zoom_show` | [0] time; [1] kind; see the cue kinds below. |
| `story.beats[].cues[][].` | `string` | - | - | The key "" (empty): say_exit: the line when the beat before ended some other way. |
| `story.beats[].cues[][].<callsign>` | `array<number>` | - | - | slots: [x, y, z] slot; perimeter: [deg, m] post; per-pilot values keyed by callsign. |
| `story.beats[].cues[][].<callsign>[]` | `number` | - | - | A value. |
| `story.beats[].cues[][].A` | `string` | - | - | say_marked: the line if ending A was marked. |
| `story.beats[].cues[][].B` | `string` | - | - | say_marked: the line if ending B was marked. |
| `story.beats[].cues[][].E` | `array<string>` | - | - | callouts: from the east. |
| `story.beats[].cues[][].E[]` | `any` | - | - | An element. |
| `story.beats[].cues[][].ME` | `array<number>` | - | - | perimeter: the player's post [deg, m]. |
| `story.beats[].cues[][].N` | `array<string>` | - | - | callouts: lines for a contact from the north. |
| `story.beats[].cues[][].N[]` | `any` | - | - | An element. |
| `story.beats[].cues[][].S` | `array<string>` | - | - | callouts: from the south. |
| `story.beats[].cues[][].S[]` | `any` | - | - | An element. |
| `story.beats[].cues[][].W` | `array<string>` | - | - | callouts: from the west. |
| `story.beats[].cues[][].W[]` | `any` | - | - | An element. |
| `story.beats[].cues[][].abreast` | `any` | - | - | advance: the group comes on abreast. |
| `story.beats[].cues[][].accel` | `number` | - | - | lead cue: as beats[].lead.accel. |
| `story.beats[].cues[][].agl` | `number` | - | - | lead cue: as beats[].lead.agl. |
| `story.beats[].cues[][].ahead` | `bool` | - | - | lead cue: as beats[].lead.ahead. |
| `story.beats[].cues[][].approach` | `object` | - | - | lead cue: as beats[].lead.approach. |
| `story.beats[].cues[][].approach.hold` | `any` | - | - | As beats[].lead.approach.hold. |
| `story.beats[].cues[][].approach.k` | `number` | - | - | As beats[].lead.approach.k. |
| `story.beats[].cues[][].approach.min` | `number` | - | - | As beats[].lead.approach.min. |
| `story.beats[].cues[][].approach.r` | `number` | - | - | As beats[].lead.approach.r. |
| `story.beats[].cues[][].approach.stay` | `bool` | - | - | As beats[].lead.approach.stay. |
| `story.beats[].cues[][].at` | `string` or `array<number>` | - | - | army_loss: the place whose line sections are overrun. |
| `story.beats[].cues[][].battery` | `any` | - | - | supply_drop: which battery fires. |
| `story.beats[].cues[][].chute_agl` | `number` | - | - | supply_drop: the separation height (m). |
| `story.beats[].cues[][].damp` | `number` | - | - | skill: as flight[].skill.damp. |
| `story.beats[].cues[][].delay` | `number` | - | - | supply_drop: seconds before the guns fire. |
| `story.beats[].cues[][].drift` | `number` | - | - | skill: as flight[].skill.drift. |
| `story.beats[].cues[][].dry_at` | `any` | - | - | leak: where it runs dry. |
| `story.beats[].cues[][].dry_r` | `number` | - | - | leak: within this of dry_at (m, default 700). |
| `story.beats[].cues[][].fail` | `number` | - | - | supply_drop: chance a retro fails (default 0.06). |
| `story.beats[].cues[][].fight_accel` | `number` | - | - | skill: as flight[].skill.fight_accel. |
| `story.beats[].cues[][].fire_cone` | `number` | - | - | berserk: as flight[].skill.fire_cone. |
| `story.beats[].cues[][].freeze` | `number` | - | - | skill / berserk: as flight[].skill.freeze. |
| `story.beats[].cues[][].from` | `number` | - | - | leak: propellant % the tank drops to (default 35). |
| `story.beats[].cues[][].gap` | `number` | - | - | stream: seconds between (default 3). |
| `story.beats[].cues[][].group` | `string` | - | - | army_loss: the allies group that loses vehicles. |
| `story.beats[].cues[][].guns` | `int` | - | - | army_loss: emplacements overrun. |
| `story.beats[].cues[][].hesitate` | `number` | - | - | skill / berserk: as flight[].skill.hesitate. |
| `story.beats[].cues[][].kills` | `string` | - | - | say_exit: the line when it ended on kills. |
| `story.beats[].cues[][].locked` | `bool` | - | - | zoom_show: the view stays locked on. |
| `story.beats[].cues[][].low` | `bool` | - | - | stream: the stream runs low. |
| `story.beats[].cues[][].min_rate` | `number` | - | - | leak: least venting rate. |
| `story.beats[].cues[][].min_t` | `number` | - | - | leak: least seconds to run dry. |
| `story.beats[].cues[][].mode` | `string` | - | - | lead cue: as beats[].lead.mode. |
| `story.beats[].cues[][].n` | `int` | - | - | army_loss: vehicles lost (default 99). |
| `story.beats[].cues[][].order_lag` | `number` | - | - | skill: as flight[].skill.order_lag. |
| `story.beats[].cues[][].pack` | `string` | - | - | supply_drop: the group drawn to the container. |
| `story.beats[].cues[][].pick_up` | `bool` | - | - | lead cue: as beats[].lead.pick_up. |
| `story.beats[].cues[][].r` | `number` | - | - | stream: spread (m, default 600); army_loss: radius round at (m, default 250). |
| `story.beats[].cues[][].react` | `number` | - | - | skill / berserk: as flight[].skill.react. |
| `story.beats[].cues[][].rounds` | `int` | - | - | supply_drop: missiles fired (default 3). |
| `story.beats[].cues[][].sections` | `int` | - | - | army_loss: trench sections overrun. |
| `story.beats[].cues[][].sigma` | `number` | - | - | supply_drop: aim error (m, default 60). |
| `story.beats[].cues[][].speed` | `number` | - | - | lead cue: as beats[].lead.speed. |
| `story.beats[].cues[][].spread` | `number` | - | - | skill / berserk: as flight[].skill.spread. |
| `story.beats[].cues[][].steer` | `number` | - | - | skill: as flight[].skill.steer. |
| `story.beats[].cues[][].t` | `string` | - | - | say_exit: the line when it ended on time. |
| `story.beats[].cues[][].tie` | `string` | - | - | say_marked: the line on a tie. |
| `story.beats[].cues[][].to` | `string` or `array<number>` | - | - | lead cue: as beats[].lead.to. |
| `story.beats[].cues[][].torn` | `number` | - | - | supply_drop: chance of a weak retro (default 0.1). |
| `story.beats[].cues[][].via` | `array` | - | - | lead cue: as beats[].lead.via. |
| `story.beats[].cues[][].via[]` | `any` | - | - | An element. |
| `story.beats[].cues[][].weave` | `array<number>` | - | - | advance: [deg, s(, phase)]: weaving. |
| `story.beats[].cues[][].weave[]` | `any` | - | - | An element. |
| `story.beats[].cues[][].wild` | `number` | - | - | supply_drop: chance of a far miss (default 0.18). |
| `story.beats[].cues[][].x` | `number` | - | - | heavy_raise: x (m). |
| `story.beats[].cues[][].z` | `number` | - | - | heavy_raise: z (m). |
| `story.beats[].dead` | `array<string>` | - | - | Pilots already dead when started here. |
| `story.beats[].dead[]` | `string` | - | - | A flight callsign (S1-S8, ME, KU, 01-03, C5-C8...: the story's flight[].cs). |
| `story.beats[].decoys` | `array<string>` | - | - | Pilots the Laser-class aim at first (they draw fire). |
| `story.beats[].decoys[]` | `string` | - | - | A flight callsign (S1-S8, ME, KU, 01-03, C5-C8...: the story's flight[].cs). |
| `story.beats[].director` | `string` | `""` | - | Sortie: the wave director's pace id this beat (empty: no waves). |
| `story.beats[].disembark` | `bool` | - | - | The pilot gets out on landing (default: pilot is "wait"). |
| `story.beats[].drift_r` | `number` | - | at least 0 | This beat's drift radius (m; over story.drift.r). |
| `story.beats[].drill` | `object` | - | - | A drill: waits, then reminder calls, until the player does it. |
| `story.beats[].drill.after` | `number` | `20` | at least 0 | Seconds before the first reminder. |
| `story.beats[].drill.done` | `object` | - | - | When the player's part counts as done. |
| `story.beats[].drill.done.landed` | `number` | - | at least 0 | Down on the legs and stopped within this of the waypoint (m). |
| `story.beats[].drill.every` | `number` | `7` | at least 0 | Seconds between reminders. |
| `story.beats[].drill.move_on` | `number` | - | at least 0 | Seconds after which the flight moves on anyway. |
| `story.beats[].drill.move_say` | `string` or `array<string>` | - | - | Line (or pool) said when it moves on. |
| `story.beats[].drill.move_say[]` | `string` | - | - | A line id. |
| `story.beats[].drill.say` | `array` | - | - | Reminder lines in order (a list item: a pool). |
| `story.beats[].drill.say[]` | `string` or `array<string>` | - | - | A line id or a pool. |
| `story.beats[].drill.slave` | `bool` | `true` | - | The slave override can end the drill. |
| `story.beats[].ending` | `string` | `"S"` | - | Epilogue beat: the ending id it gives. |
| `story.beats[].flightplan` | `bool` | - | - | Shows (true) or hides (false) the flight plan this beat, over story.flightplan. |
| `story.beats[].follow` | `object` | - | - | This beat's own follow block, over the story's "follow". |
| `story.beats[].follow._<comment>` | `any` | - | - | A comment: not read. |
| `story.beats[].follow.after` | `number` | `3` | at least 0 | Seconds lagging before the first call (story_follow: 12). |
| `story.beats[].follow.back_r` | `number` | `260` | at least 0 | Within this of the flight counts as back (m; story_follow: 400). |
| `story.beats[].follow.closing` | `number` | - | - | Seconds closing in on the flight that reset the call count. |
| `story.beats[].follow.every` | `number` | `9` | at least 0 | Least seconds between calls (story_follow: 30). |
| `story.beats[].follow.far` | `object` | - | - | Far-out handling: a warning, then the slave override. |
| `story.beats[].follow.far.after` | `number` | `10` | at least 0 | Seconds far out (not heading in) before the override. |
| `story.beats[].follow.far.cap_r` | `number` | `10000` | at least 0 | Past this the override comes at once (m). |
| `story.beats[].follow.far.heading` | `number` | `35` | at least 0 | Closing speed (m/s) that counts as heading back in. |
| `story.beats[].follow.far.r` | `number` | `3500` | at least 0 | Past this distance counts as far (m). |
| `story.beats[].follow.far.wander_after` | `number` | `60` | at least 0 | Seconds wandering before the override. |
| `story.beats[].follow.far.wander_r` | `number` | `1800` | at least 0 | Past this counts as wandering (m). |
| `story.beats[].follow.far.warn` | `array<string>` | - | - | Warning line pool. |
| `story.beats[].follow.far.warn[]` | `string` | - | - | A line id. |
| `story.beats[].follow.far.warn_lead` | `number` | `8` | at least 0 | The warning goes this many seconds before the override. |
| `story.beats[].follow.forgive` | `number` | `45` | at least 0 | Seconds back in formation that forgive one call (story_follow: 60). |
| `story.beats[].follow.haf` | `bool` | `false` | - | A HAF beat: the reminder is the call to engage HAF. |
| `story.beats[].follow.r` | `number` | `450` | at least 0 | Distance from the flight that counts as lagging (m). |
| `story.beats[].follow.reset_after` | `number` | - | - | Seconds back in formation after which the call count resets. |
| `story.beats[].follow.ring_r` | `number` | - | - | The same in a ring beat (m). |
| `story.beats[].follow.say` | `array` | - | - | The calls in order (a string: said every time; a list: a pool). |
| `story.beats[].follow.say[]` | `string` or `array<string>` | - | - | A line id, or a pool of line ids. |
| `story.beats[].follow.say[][]` | `string` | - | - | A line id. |
| `story.beats[].follow.slave` | `object` | - | - | The slave override: the lead flies the player's machine back into formation. |
| `story.beats[].follow.slave.drill_max` | `number` | `90` | at least 0 | Most seconds in a drill beat. |
| `story.beats[].follow.slave.grace` | `number` | `15` | at least 0 | Seconds after an override before another can start. |
| `story.beats[].follow.slave.hold` | `number` | `1.5` | at least 0 | Seconds in formation before control is handed back. |
| `story.beats[].follow.slave.label` | `string` | `"HOTARU 01"` | - | Who the HUD shows as flying the player (SLAVE CONTROL). |
| `story.beats[].follow.slave.max` | `number` | `45` | at least 0 | Most seconds an override lasts. |
| `story.beats[].follow.slave.min` | `number` | `5` | at least 0 | Least seconds an override lasts. |
| `story.beats[].follow.slave.release` | `string` or `array<string>` | `""` | - | Line (or pool) said as control is handed back. |
| `story.beats[].follow.slave.release[]` | `string` | - | - | A line id. |
| `story.beats[].follow.slave.ride` | `array<string>` | `[]` | - | Pool: one line during each override. |
| `story.beats[].follow.slave.ride[]` | `string` | - | - | A line id. |
| `story.beats[].follow.slave.say` | `string` or `array<string>` | `""` | - | Line (or pool) said as the override starts. |
| `story.beats[].follow.slave.say[]` | `string` | - | - | A line id. |
| `story.beats[].follow.slave.tease` | `array<string>` | `[]` | - | Pool: the rookies' digs during an override. |
| `story.beats[].follow.slave.tease[]` | `string` | - | - | A line id. |
| `story.beats[].follow.slave.tease_n` | `int` | `1` | at least 0 | Tease lines per override. |
| `story.beats[].follow.who` | `string` | `"S1"` | - | Who makes the calls (and flies the override). A flight callsign (S1-S8, ME, KU, 01-03, C5-C8...: the story's flight[].cs). |
| `story.beats[].fort_kills` | `int` | `0` | at least 0 | Sortie: Fort-class kills the objective counts. |
| `story.beats[].from` | `array<string>` | - | - | Epilogue beat: dying in any of these beats runs this beat instead. |
| `story.beats[].from[]` | `string` | - | - | A beat id. |
| `story.beats[].ground` | `bool` or `string` | - | - | --beat start on the ground: true (flight on the apron too) or "here" (the player only). |
| `story.beats[].hover` | `object` | - | - | {callsign: m}: those pilots fight this beat on their jump units, m over the ground. |
| `story.beats[].hover.<callsign>` | `number` | - | - | Height (m). |
| `story.beats[].hunt` | `bool` | `false` | - | Sortie: the first hunt beat (SEARCH AND DESTROY's clock starts). |
| `story.beats[].id` | `string` | required | - | The beat's id (unique; next / goto / until targets name it). |
| `story.beats[].key` | `string` | `""` | - | A short objective key under it (e.g. a count). |
| `story.beats[].keys` | `string` or `object` | - | - | The big key banner: a string, or by mode {walk, jump, noe, haf, done, any, safe, armed, rifles, pintles, zoom, zoomed, g36, g120}. |
| `story.beats[].keys.any` | `string` | - | - | Banner text when: Any other state. |
| `story.beats[].keys.armed` | `string` | - | - | Banner text when: Weapons ARMED. |
| `story.beats[].keys.done` | `string` | - | - | Banner text when: The drill done. |
| `story.beats[].keys.g120` | `string` | - | - | Banner text when: Type 87 on 120 mm. |
| `story.beats[].keys.g36` | `string` | - | - | Banner text when: Type 87 on 36 mm. |
| `story.beats[].keys.haf` | `string` | - | - | Banner text when: In HAF. |
| `story.beats[].keys.jump` | `string` | - | - | Banner text when: In jump mode. |
| `story.beats[].keys.noe` | `string` | - | - | Banner text when: In NOE. |
| `story.beats[].keys.pintles` | `string` | - | - | Banner text when: Shoulder cannons selected. |
| `story.beats[].keys.rifles` | `string` | - | - | Banner text when: Rifles selected. |
| `story.beats[].keys.safe` | `string` | - | - | Banner text when: Weapons SAFE. |
| `story.beats[].keys.walk` | `string` | - | - | Banner text when: On the legs. |
| `story.beats[].keys.zoom` | `string` | - | - | Banner text when: Zoom off. |
| `story.beats[].keys.zoomed` | `string` | - | - | Banner text when: Zoom on. |
| `story.beats[].keys_hide` | `number` | `-1` | - | Hide the banner this many s after the drill's done (-1: never). |
| `story.beats[].kills_all` | `bool` | `false` | - | Sortie: every kill counts for the objective, not only its group. |
| `story.beats[].land_wait` | `object` | - | - | Calls while the flight waits for the player to land. |
| `story.beats[].land_wait._<comment>` | `any` | - | - | A comment: not read. |
| `story.beats[].land_wait.after` | `number` | `4` | at least 0 | Seconds before the first call. |
| `story.beats[].land_wait.cap` | `number` | - | at least 0 | Seconds into the beat after which it goes on regardless. |
| `story.beats[].land_wait.every` | `number` | `8` | at least 0 | Seconds between calls. |
| `story.beats[].land_wait.max` | `number` | `45` | at least 0 | Seconds after the rest are down before it goes on without the player. |
| `story.beats[].land_wait.r` | `number` | `150` | at least 0 | Within this of the waypoint counts (m). |
| `story.beats[].land_wait.say` | `array<string>` | - | - | The calls. |
| `story.beats[].land_wait.say[]` | `string` | - | - | A line id. |
| `story.beats[].lead` | `object` | - | - | The lead's order: how she flies this beat. |
| `story.beats[].lead._<comment>` | `any` | - | - | A comment: not read. |
| `story.beats[].lead.accel` | `number` | `0` | - | Acceleration (m/s^2; 0: the default). |
| `story.beats[].lead.agl` | `number` | `12` | - | NOE height (m). |
| `story.beats[].lead.ahead` | `bool` | `false` | - | Joined from off to the side: the next point ahead. |
| `story.beats[].lead.approach` | `object` | - | - | Ease in near the point. |
| `story.beats[].lead.approach.hold` | `any` | - | - | Hold at the point. |
| `story.beats[].lead.approach.k` | `number` | `0.15` | - | Slow-down factor. |
| `story.beats[].lead.approach.min` | `number` | `40` | - | Least speed (m/s). |
| `story.beats[].lead.approach.r` | `number` | `300` | - | Ease in within this (m). |
| `story.beats[].lead.approach.stay` | `bool` | `false` | - | Stay at the point after arriving. |
| `story.beats[].lead.end` | `string` | `"orbit"` | one of `orbit`, `post`, `land`, `through` | plan: orbit / post / land / through (what she does at the end). |
| `story.beats[].lead.give` | `object` | - | - | hold: give ground back toward a place. |
| `story.beats[].lead.give.standoff` | `number` | `260` | - | Distance kept (m). |
| `story.beats[].lead.give.to` | `string` | - | - | The place. |
| `story.beats[].lead.intercept` | `bool` | `true` | - | A hold post: false keeps her on the post (no intercept). |
| `story.beats[].lead.land` | `bool` | `false` | - | Lands at the end. |
| `story.beats[].lead.mode` | `string` | `"hold"` | one of `route`, `climb`, `flee`, `fight`, `hold`, `ring`, `plan` | route / climb / flee: NOE to "to"; fight: jump mode on the spot; hold; ring: round a group; plan: the flight route system. |
| `story.beats[].lead.no_retreat` | `bool` | `false` | - | Never falls back. |
| `story.beats[].lead.pick_up` | `bool` | `false` | - | A long route joined wherever she is on it. |
| `story.beats[].lead.ring_dir` | `array<number>` or `string` | - | - | ring: [x, z] side, or "back" (behind the group's columns). |
| `story.beats[].lead.ring_dir[]` | `number` | - | - | A direction component. |
| `story.beats[].lead.short_of` | `object` | - | - | Stop short of a pilot's position. |
| `story.beats[].lead.short_of.left` | `number` | `3000` | - | Metres left. |
| `story.beats[].lead.short_of.min` | `number` | `30` | - | Least m/s. |
| `story.beats[].lead.short_of.while` | `string` | - | - | The pilot. A flight callsign (S1-S8, ME, KU, 01-03, C5-C8...: the story's flight[].cs). |
| `story.beats[].lead.speed` | `number` | `90` | - | Cruise (m/s; plan 120). |
| `story.beats[].lead.standoff` | `number` | `250` | - | ring: the ring's radius round the group (m; plan 0). |
| `story.beats[].lead.stop` | `number` | `0` | - | Stops this short of the point (m). |
| `story.beats[].lead.to` | `string` or `array<number>` | - | - | Where she goes. A place: [x, z] m, a story point name, a zone place name, "farm:x,z", "@waypoint" / "@front", or a sortie placeholder (role:..., @next...). |
| `story.beats[].lead.to[]` | `number` | - | - | A coordinate (m). |
| `story.beats[].lead.via` | `array` | `[]` | - | Places flown through first. |
| `story.beats[].lead.via[]` | `string` or `array<number>` | - | - | A place. |
| `story.beats[].lead.via[][]` | `number` | - | - | A coordinate (m). |
| `story.beats[].leader` | `string` | - | - | Who leads when started here. |
| `story.beats[].leak` | `array<string>` | - | - | Pilots already run dry when started here. |
| `story.beats[].leak[]` | `string` | - | - | A flight callsign (S1-S8, ME, KU, 01-03, C5-C8...: the story's flight[].cs). |
| `story.beats[].leash` | `bool` | `false` | - | The fall-in calls and override also act in a hold beat. |
| `story.beats[].line_posts` | `bool` | `true` | - | The flight takes firing posts along the line in a hold. |
| `story.beats[].listen` | `bool` | `false` | - | The drill counts only once its first line has been heard. |
| `story.beats[].live` | `object` | - | - | Objective key counting down: the group's distance to the line and how far it's been thinned. |
| `story.beats[].live.goal` | `number` | - | - | Thinning goal (%). |
| `story.beats[].live.group` | `string` | - | - | The group. |
| `story.beats[].live.line` | `string` | - | - | A line in story.lines. |
| `story.beats[].lulls` | `object` | - | - | Banter in quiet moments: lines that go out when nothing's near. |
| `story.beats[].lulls._<comment>` | `any` | - | - | A comment: not read. |
| `story.beats[].lulls.after` | `number` | `4` | at least 0 | Quiet seconds before a lull line. |
| `story.beats[].lulls.calm` | `number` | `450` | at least 0 | No BETA within this (m). |
| `story.beats[].lulls.roll` | `number` | `0` | at least 0 | No formation rolling in within this, its contact call not yet out (m). |
| `story.beats[].lulls.say` | `array<object>` | `[]` | - | The lull lines, in order. |
| `story.beats[].lulls.say[]` | `object` | - | - | One lull exchange. |
| `story.beats[].lulls.say[].after` | `number` | - | at least 0 | This exchange's own after (over the lulls block's). |
| `story.beats[].lulls.say[].calm` | `number` | - | at least 0 | This exchange's own calm (over the lulls block's). |
| `story.beats[].lulls.say[].from` | `number` | `0` | at least 0 | Least seconds into the beat. |
| `story.beats[].lulls.say[].ids` | `array<string>` | required | - | The lines said in order. |
| `story.beats[].lulls.say[].ids[]` | `string` | - | - | A line id. |
| `story.beats[].lulls.say[].needs` | `string` | - | - | A condition that must be true: "`said:<line>`", "landed" or a when: condition. |
| `story.beats[].lulls.say[].roll` | `number` | - | at least 0 | This exchange's own roll (m). |
| `story.beats[].lulls.say[].short` | `array<string>` | - | - | The shorter version said when the whole wouldn't be out before the next story line. |
| `story.beats[].lulls.say[].short[]` | `string` | - | - | A line id. |
| `story.beats[].lulls.say[].soon` | `number` | - | at least 0 | This exchange's own soon (over the lulls block's). |
| `story.beats[].lulls.say[].until` | `string` | - | - | Once this condition is true the exchange is skipped. |
| `story.beats[].lulls.soon` | `number` | `6` | at least 0 | Least seconds into the beat. |
| `story.beats[].marker` | `string` | - | one of `spot`, `near`, `route` | The waypoint marker's kind (default: inferred from until). |
| `story.beats[].marker_goal` | `array<number>` | - | - | [m up(, x, z)]: the goal mark inside a near area. |
| `story.beats[].marker_goal[]` | `number` | - | - | Height, then x, z (m). |
| `story.beats[].marker_label` | `string` | - | - | The marker's label. |
| `story.beats[].marker_r` | `number` | - | at least 0 | The marker's radius (m). |
| `story.beats[].marker_say` | `string` or `array` | - | - | A line designating the marker: an id, or [id, s \| "cue"]. |
| `story.beats[].marker_say[]` | `string` or `number` | - | - | The line id, then s or "cue". |
| `story.beats[].max` | `number` | `120` | at least 0 | An epilogue beat's longest run before the story ends (s). |
| `story.beats[].me_db` | `number` | `0` | - | Volume boost for the player's own lines this beat (dB). |
| `story.beats[].me_duck` | `number` | `0` | - | Ducking under the player's lines this beat (dB). |
| `story.beats[].merge` | `string` or `array<string>` | - | - | Sortie compile: tags whose merged cues go into this beat. |
| `story.beats[].merge[]` | `string` | - | - | A tag. |
| `story.beats[].nag` | `object` | - | - | A line repeated while the player hasn't done what the beat asks. |
| `story.beats[].nag.agl` | `number` | `60` | at least 0 | "high": height over the ground (m). |
| `story.beats[].nag.every` | `number` | `20` | at least 0 | Seconds between nags. |
| `story.beats[].nag.if` | `string` | `""` | one of `grounded`, `far`, `high` | The condition (on the ground / far from the lead / too high). |
| `story.beats[].nag.r` | `number` | `700` | at least 0 | "far": distance from the lead (m). |
| `story.beats[].nag.say` | `string` | required | - | The line id. |
| `story.beats[].near_c` | `array<number>` | - | - | [x, z] centre for a "near:" waypoint. |
| `story.beats[].near_c[]` | `number` | - | - | A coordinate (m). |
| `story.beats[].near_r` | `number` | - | at least 0 | Radius for a "near:" waypoint (m). |
| `story.beats[].next` | `string` | `""` | - | The beat that follows when an until condition is met (empty: the story waits). |
| `story.beats[].no_drift` | `bool` | `false` | - | No drift calls this beat. |
| `story.beats[].no_follow` | `bool` | `false` | - | No fall-in calls or slave override this beat. |
| `story.beats[].no_mark` | `bool` | `false` | - | No waypoint marker this beat. |
| `story.beats[].note` | `string` | - | - | An objective note line. |
| `story.beats[].objective` | `string` | - | - | The HUD objective text from this beat on. |
| `story.beats[].pilot` | `string` | - | - | The --auto=story test pilot's mode this beat (tests only). |
| `story.beats[].plan_label` | `string` | - | - | The waypoint's name on the HUD / tac map for this beat. |
| `story.beats[].post_nudge` | `object` | - | - | Calls to take up the perimeter post. |
| `story.beats[].post_nudge._<comment>` | `any` | - | - | A comment: not read. |
| `story.beats[].post_nudge.after` | `number` | `5` | at least 0 | Seconds before the first call. |
| `story.beats[].post_nudge.every` | `number` | `10` | at least 0 | Seconds between calls. |
| `story.beats[].post_nudge.say` | `string` or `array<string>` | - | - | The call(s). |
| `story.beats[].post_nudge.say[]` | `string` | - | - | A line id. |
| `story.beats[].range` | `string` | `""` | - | The range group the test pilot shoots at. |
| `story.beats[].reprieves` | `int` | `1` | at least 0 | With decoys: laser shots a decoy survives. |
| `story.beats[].rescue` | `string` | `""` | - | A beat to go to when the player is downed (the rescue). |
| `story.beats[].rescue_hold` | `bool` | `false` | - | Holds the rescue system from this beat on. |
| `story.beats[].reveal` | `array<string>` | - | - | Sortie: Laser-class groups revealed on entering. |
| `story.beats[].reveal[]` | `string` | - | - | A group. |
| `story.beats[].show_km` | `bool` | `true` | - | Show the distance to the waypoint as the objective key (when no key or timer). |
| `story.beats[].skill` | `object` | - | - | Skill overrides applied when started here (as the skill cue). |
| `story.beats[].skill.damp` | `number` | - | at least 0 | As story.flight[].skill.damp. |
| `story.beats[].skill.drift` | `number` | - | at least 0 | As story.flight[].skill.drift. |
| `story.beats[].skill.fight_accel` | `number` | - | at least 0 | As story.flight[].skill.fight_accel. |
| `story.beats[].skill.freeze` | `number` | - | at least 0 | As story.flight[].skill.freeze. |
| `story.beats[].skill.hesitate` | `number` | - | at least 0 | As story.flight[].skill.hesitate. |
| `story.beats[].skill.order_lag` | `number` | - | at least 0 | As story.flight[].skill.order_lag. |
| `story.beats[].skill.react` | `number` | - | at least 0 | As story.flight[].skill.react. |
| `story.beats[].skill.steer` | `number` | - | at least 0 | As story.flight[].skill.steer. |
| `story.beats[].skip_lead` | `object` | - | - | A lead order used when the story is started at this beat. |
| `story.beats[].skip_lead.accel` | `number` | `0` | - | Acceleration (m/s^2; 0: the default). |
| `story.beats[].skip_lead.agl` | `number` | `12` | - | NOE height (m). |
| `story.beats[].skip_lead.ahead` | `bool` | `false` | - | Joined from off to the side: the next point ahead. |
| `story.beats[].skip_lead.approach` | `object` | - | - | Ease in near the point. |
| `story.beats[].skip_lead.approach.hold` | `any` | - | - | Hold at the point. |
| `story.beats[].skip_lead.approach.k` | `number` | `0.15` | - | Slow-down factor. |
| `story.beats[].skip_lead.approach.min` | `number` | `40` | - | Least speed (m/s). |
| `story.beats[].skip_lead.approach.r` | `number` | `300` | - | Ease in within this (m). |
| `story.beats[].skip_lead.approach.stay` | `bool` | `false` | - | Stay at the point after arriving. |
| `story.beats[].skip_lead.end` | `string` | `"orbit"` | one of `orbit`, `post`, `land`, `through` | plan: orbit / post / land / through (what she does at the end). |
| `story.beats[].skip_lead.give` | `object` | - | - | hold: give ground back toward a place. |
| `story.beats[].skip_lead.give.standoff` | `number` | `260` | - | Distance kept (m). |
| `story.beats[].skip_lead.give.to` | `string` | - | - | The place. |
| `story.beats[].skip_lead.intercept` | `bool` | `true` | - | A hold post: false keeps her on the post (no intercept). |
| `story.beats[].skip_lead.land` | `bool` | `false` | - | Lands at the end. |
| `story.beats[].skip_lead.mode` | `string` | `"hold"` | one of `route`, `climb`, `flee`, `fight`, `hold`, `ring`, `plan` | route / climb / flee: NOE to "to"; fight: jump mode on the spot; hold; ring: round a group; plan: the flight route system. |
| `story.beats[].skip_lead.no_retreat` | `bool` | `false` | - | Never falls back. |
| `story.beats[].skip_lead.pick_up` | `bool` | `false` | - | A long route joined wherever she is on it. |
| `story.beats[].skip_lead.ring_dir` | `array<number>` or `string` | - | - | ring: [x, z] side, or "back" (behind the group's columns). |
| `story.beats[].skip_lead.ring_dir[]` | `number` | - | - | A direction component. |
| `story.beats[].skip_lead.short_of` | `object` | - | - | Stop short of a pilot's position. |
| `story.beats[].skip_lead.short_of.left` | `number` | `3000` | - | Metres left. |
| `story.beats[].skip_lead.short_of.min` | `number` | `30` | - | Least m/s. |
| `story.beats[].skip_lead.short_of.while` | `string` | - | - | The pilot. A flight callsign (S1-S8, ME, KU, 01-03, C5-C8...: the story's flight[].cs). |
| `story.beats[].skip_lead.speed` | `number` | `90` | - | Cruise (m/s; plan 120). |
| `story.beats[].skip_lead.standoff` | `number` | `250` | - | ring: the ring's radius round the group (m; plan 0). |
| `story.beats[].skip_lead.stop` | `number` | `0` | - | Stops this short of the point (m). |
| `story.beats[].skip_lead.to` | `string` or `array<number>` | - | - | Where she goes. A place: [x, z] m, a story point name, a zone place name, "farm:x,z", "@waypoint" / "@front", or a sortie placeholder (role:..., @next...). |
| `story.beats[].skip_lead.to[]` | `number` | - | - | A coordinate (m). |
| `story.beats[].skip_lead.via` | `array` | `[]` | - | Places flown through first. |
| `story.beats[].skip_lead.via[]` | `string` or `array<number>` | - | - | A place. |
| `story.beats[].skip_lead.via[][]` | `number` | - | - | A coordinate (m). |
| `story.beats[].stage` | `string` | - | - | Sortie compile: the stage this beat came from. |
| `story.beats[].start` | `string` or `array<number>` | `"base"` | - | Where the flight is put when the story starts at this beat (--beat / debug scenes). |
| `story.beats[].start[]` | `number` | - | - | A coordinate (m). |
| `story.beats[].start_heading` | `string` or `array<number>` | - | - | Faced when started here (default: the start). |
| `story.beats[].start_heading[]` | `number` | - | - | A coordinate (m). |
| `story.beats[].stay_down` | `bool` | `false` | - | The player can't get up again this beat (downs don't kill). |
| `story.beats[].story_radio` | `bool` | `false` | - | Only story lines on the radio this beat (barks muted). |
| `story.beats[].stragglers` | `bool` | `false` | - | The last of the BETA keep coming on (host). |
| `story.beats[].stray` | `object` | - | - | THE STRAY: the player too far from a pilot too long: Tank-class come for them and their jump units are wrecked. |
| `story.beats[].stray.after` | `number` | `3` | at least 0 | Seconds out before the call. |
| `story.beats[].stray.from` | `string` | - | - | Whose distance counts. A flight callsign (S1-S8, ME, KU, 01-03, C5-C8...: the story's flight[].cs). |
| `story.beats[].stray.line` | `string` | - | - | The pilot's line after it. |
| `story.beats[].stray.me` | `string` | - | - | The player's own line as it happens. |
| `story.beats[].stray.r` | `number` | `350` | at least 0 | Distance that counts as straying (m). |
| `story.beats[].tally` | `array<number>` | - | - | [before, of]: the objective counts kills from "before" up to "of". |
| `story.beats[].tally[]` | `number` | - | - | A count. |
| `story.beats[].tally_cleared` | `bool` | `false` | - | With until.cleared: the objective shows how many of the groups are down. |
| `story.beats[].timer` | `number` | - | at least 0 | A countdown on the HUD (s); until "timer" moves on when it runs out. |
| `story.beats[].timer_calls` | `object` | - | - | {seconds left: line}: lines at those marks of the timer. |
| `story.beats[].timer_calls.<seconds>` | `string` | - | - | A line id. |
| `story.beats[].until` | `object` | - | - | What ends the beat (any one condition met goes to "next", unless it names its own beat). |
| `story.beats[].until.after_dead` | `array` | - | - | [callsign, s]: s seconds after that pilot died. |
| `story.beats[].until.after_dead[]` | `any` | - | - | An element (see the key above). |
| `story.beats[].until.airborne` | `any` | - | - | The player is in the air. |
| `story.beats[].until.all_cues` | `bool` or `int` | - | - | Every cue (true) or this many must have fired first. |
| `story.beats[].until.allies_at` | `array` | - | - | Sortie: [group, place, r]: one of them got there. |
| `story.beats[].until.allies_at[]` | `any` | - | - | An element (see the key above). |
| `story.beats[].until.allies_at[][]` | `int` | - | - | One element of allies_at (see that key). |
| `story.beats[].until.allies_lost` | `array` | - | - | Sortie: [group, beat]: all of them dead: that beat. |
| `story.beats[].until.allies_lost[]` | `any` | - | - | An element (see the key above). |
| `story.beats[].until.alpha_gone` | `any` | - | - | Drift ambush: the alpha squad gone. |
| `story.beats[].until.armed` | `any` | - | - | Both weapon groups ARMED. |
| `story.beats[].until.arms_armed` | `any` | - | - | The hand guns ARMED. |
| `story.beats[].until.arrive` | `number` | - | - | The lead within this of her point (m). |
| `story.beats[].until.assisted` | `number` | - | - | m in jump mode with terrain assist. |
| `story.beats[].until.boarded` | `number` | - | - | Everyone boarded, radio quiet s. |
| `story.beats[].until.bombs_done` | `any` | - | - | Sortie: the bombing's done. |
| `story.beats[].until.bout_ready` | `any` | - | - | The bout's machines on their start lines. |
| `story.beats[].until.breach_to` | `string` | - | - | Evac: the wall breached: that beat. |
| `story.beats[].until.breakdown_done` | `any` | - | - | Evac: the breakdown scene done. |
| `story.beats[].until.card` | `number` | - | - | Controls card up s. |
| `story.beats[].until.carpet_done` | `number` | - | - | Sortie: s since the carpet bombing. |
| `story.beats[].until.cleared` | `array` | - | - | [group or [groups], fraction]: down to that fraction alive. |
| `story.beats[].until.cleared[]` | `any` | - | - | An element (see the key above). |
| `story.beats[].until.cleared[][]` | `string` | - | - | One element of cleared (see that key). |
| `story.beats[].until.climbed` | `number` | - | - | Up on the units m over the ground. |
| `story.beats[].until.convoy_done` | `any` | - | - | Resupply: the convoy packed / gone / lost. |
| `story.beats[].until.convoy_lost` | `string` | - | - | Resupply: the convoy lost: that beat. |
| `story.beats[].until.convoy_open` | `any` | - | - | Resupply: the frame is up. |
| `story.beats[].until.convoy_out` | `any` | - | - | Evac: the convoy out. |
| `story.beats[].until.convoy_rolling` | `any` | - | - | Evac: the convoy rolling. |
| `story.beats[].until.cues` | `number` | - | - | Every cue fired, every line said, then this many s. |
| `story.beats[].until.dodged` | `any` | - | - | An Alt dash / jink. |
| `story.beats[].until.down` | `number` | - | - | On the legs s. |
| `story.beats[].until.downed` | `string` | - | - | The player downed: go to this beat. |
| `story.beats[].until.drop_landed` | `any` | - | - | Resupply: the last salvo down. |
| `story.beats[].until.drop_lost` | `string` | - | - | Resupply: the drop lost: that beat. |
| `story.beats[].until.drop_secured` | `int` | - | - | Resupply: n canisters opened. |
| `story.beats[].until.drop_secured_new` | `int` | - | - | Resupply: n opened since the beat began. |
| `story.beats[].until.evac_out` | `any` | - | - | Evac: everyone out. |
| `story.beats[].until.evac_released` | `any` | - | - | Evac: released. |
| `story.beats[].until.evac_t` | `number` | - | - | Evac: s since it began. |
| `story.beats[].until.facing` | `array` | - | - | [group, deg]: in jump mode facing the group within deg. |
| `story.beats[].until.facing[]` | `any` | - | - | An element (see the key above). |
| `story.beats[].until.flight_down` | `number` | - | - | Landed at the waypoint, wing on its hardstands, radio quiet s. |
| `story.beats[].until.flight_rearmed` | `any` | - | - | Resupply: the whole flight rearmed at the frames. |
| `story.beats[].until.fob_lost` | `string` | - | - | Resupply: the FOB lost: that beat. |
| `story.beats[].until.fort_down` | `any` | - | - | Sortie: every Fort-class sent marching is dead. |
| `story.beats[].until.found` | `number` | - | - | Sortie: the Laser-class found by eye (m). |
| `story.beats[].until.found_to` | `string` | - | - | Sortie: the beat finding them goes to. |
| `story.beats[].until.gone` | `array` | - | - | [group, fraction, beat]: the group already down to that fraction: go to that beat. |
| `story.beats[].until.gone[]` | `any` | - | - | An element (see the key above). |
| `story.beats[].until.haf` | `any` | - | - | The player is in HAF. |
| `story.beats[].until.hangar` | `any` | - | - | Sortie: the flight on its hangar plates. |
| `story.beats[].until.he` | `array` | - | - | [group, n]: 120 mm HE fired and n targets down. |
| `story.beats[].until.he[]` | `any` | - | - | An element (see the key above). |
| `story.beats[].until.heavy_dead` | `any` | - | - | Sortie: every Heavy Laser-class dead (or [x, z]: those within 900 m). |
| `story.beats[].until.heavy_dead[]` | `any` | - | - | An element (see the key above). |
| `story.beats[].until.heavy_one` | `int` | - | - | Sortie: n raised Heavy Laser-class dead. |
| `story.beats[].until.hopped` | `any` | - | - | A jump on the legs. |
| `story.beats[].until.hover` | `number` | - | - | Held jump mode for s. |
| `story.beats[].until.hunt_clear` | `any` | - | - | Hunt: every target cleared. |
| `story.beats[].until.hunt_recall` | `any` | - | - | Hunt: recalled. |
| `story.beats[].until.in_bays` | `number` | - | - | Walk-in done, radio quiet s. |
| `story.beats[].until.in_drift` | `any` | - | - | Drift ambush: in the drift. |
| `story.beats[].until.kills` | `int` | - | - | This many BETA killed since the beat began. |
| `story.beats[].until.landed` | `number` | - | - | Standing on the legs, stopped, within m of the waypoint. |
| `story.beats[].until.lasers_dead` | `string` | - | - | Every Laser-class of that group dead. |
| `story.beats[].until.look` | `object` | - | - | {yaw, pitch}: turned / aimed that many degrees in all. |
| `story.beats[].until.look.pitch` | `number` | - | at least 0 | Degrees of aim pitch. |
| `story.beats[].until.look.yaw` | `number` | - | at least 0 | Degrees of hull turn. |
| `story.beats[].until.low` | `number` | - | - | Out of HAF and under m over the ground. |
| `story.beats[].until.min_t` | `number` | - | - | Nothing ends it before this many seconds. |
| `story.beats[].until.near` | `number` | - | - | The player within this of the waypoint (m). |
| `story.beats[].until.near_line` | `array` | - | - | [group(s), place, m(, beat)]: any of them within m of the place. |
| `story.beats[].until.near_line[]` | `any` | - | - | An element (see the key above). |
| `story.beats[].until.on_deck` | `any` | - | - | The carrier deck landing done. |
| `story.beats[].until.package_lost` | `number` | - | - | Sortie: s after the bomber package was lost. |
| `story.beats[].until.paint_over` | `any` | - | - | The paint exercise is over. |
| `story.beats[].until.past_line` | `array` | - | - | [group(s), line, beat]: any of them past the line: that beat. |
| `story.beats[].until.past_line[]` | `any` | - | - | An element (see the key above). |
| `story.beats[].until.pintles` | `any` | - | - | Shoulder cannons selected. |
| `story.beats[].until.pivoted` | `int` | - | - | n pivot burns. |
| `story.beats[].until.posted` | `number` | - | - | The player on their post within this (m). |
| `story.beats[].until.posted_after` | `number` | - | - | "posted" counts only after this many s. |
| `story.beats[].until.r` | `number` | - | - | Radius for flight_down (m, default 30). |
| `story.beats[].until.ran` | `number` | - | - | Skimmed s on Shift. |
| `story.beats[].until.recalled` | `string` | - | - | Sortie: recalled: that beat. |
| `story.beats[].until.relief` | `string` or `any` | - | - | Sortie: the relief done (a string: the beat when on station). |
| `story.beats[].until.reloaded` | `any` | - | - | A magazine change. |
| `story.beats[].until.requires_dead` | `array<string>` | - | - | Nothing ends it while any of these pilots is alive. |
| `story.beats[].until.requires_dead[]` | `any` | - | - | An element (see the key above). |
| `story.beats[].until.road_clear` | `any` | - | - | Evac: the road clear. |
| `story.beats[].until.rolled_for` | `number` | - | - | Evac: rolled for s. |
| `story.beats[].until.ships_out` | `any` | - | - | Evac: the ships out. |
| `story.beats[].until.sim_over` | `any` | - | - | The sim bout is over. |
| `story.beats[].until.slip` | `object` | - | - | Sortie: {p, at, to}: a chance roll to slip to a beat. |
| `story.beats[].until.slip.at` | `number` | - | - | Seconds into the beat. |
| `story.beats[].until.slip.p` | `number` | - | 0 to 1 | Chance it slips. |
| `story.beats[].until.slip.to` | `string` | - | - | The beat it slips to. |
| `story.beats[].until.slow` | `number` | - | - | Walked m with the steady walk. |
| `story.beats[].until.squad_lost` | `string` | - | - | Drift ambush: the squad lost: that beat. |
| `story.beats[].until.strike_drop` | `any` | - | - | Hunt: the strike's drop. |
| `story.beats[].until.supply` | `object` | - | - | Sortie: {ok, low, ammo, prop}: beats by whether the flight is low on supply. |
| `story.beats[].until.supply.ammo` | `number` | - | 0 to 1 | Low under this share of rounds. |
| `story.beats[].until.supply.low` | `string` | - | - | Beat when low. |
| `story.beats[].until.supply.ok` | `string` | - | - | Beat when supplied. |
| `story.beats[].until.supply.prop` | `number` | - | 0 to 100 | Low under this propellant %. |
| `story.beats[].until.t` | `number` | - | - | After this many seconds. |
| `story.beats[].until.tagged` | `array` | - | - | [group, n]: n range targets down. |
| `story.beats[].until.tagged[]` | `any` | - | - | An element (see the key above). |
| `story.beats[].until.timer` | `any` | - | - | The beat's timer ran out. |
| `story.beats[].until.town_empty` | `any` | - | - | Evac: the town empty. |
| `story.beats[].until.trapped_done` | `any` | - | - | Evac: the trapped scene done. |
| `story.beats[].until.tsf_breaking` | `any` | - | - | TSF fight: they break. |
| `story.beats[].until.tsf_contact` | `any` | - | - | TSF fight: contact. |
| `story.beats[].until.tsf_down` | `any` | - | - | TSF fight: all down. |
| `story.beats[].until.tsf_escaped` | `any` | - | - | TSF fight: they escaped. |
| `story.beats[].until.tsf_escaped_to` | `string` | - | - | TSF fight: the beat for tsf_escaped. |
| `story.beats[].until.tsf_gone` | `any` | - | - | TSF fight: none left on the field. |
| `story.beats[].until.tsf_gone_to` | `string` | - | - | TSF fight: the beat for tsf_gone. |
| `story.beats[].until.tsf_left` | `any` | - | - | TSF fight: they left. |
| `story.beats[].until.tsf_left_to` | `string` | - | - | TSF fight: the beat for tsf_left. |
| `story.beats[].until.wall_lost` | `string` | - | - | Evac: the wall lost: that beat. |
| `story.beats[].until.wall_lost_after` | `number` | - | - | Evac: wall_lost only after s. |
| `story.beats[].until.winddown` | `any` | - | - | Sortie: the wind-down talk over and on deck. |
| `story.beats[].until.window` | `array` | - | - | Sortie: [group, frac]: the artillery window open. |
| `story.beats[].until.window[]` | `any` | - | - | An element (see the key above). |
| `story.beats[].until.zoomed` | `number` | - | - | Zoom up s. |
| `story.beats[].watch_post` | `bool` | `false` | - | Test pilot: stand on the perimeter post in a watch beat. |
| `story.beats[].waypoint` | `string` or `array<number>` | `"lead"` | - | The HUD waypoint: a place, or lead / `group:<g>` / `mass:<g>` / `near:<spec>` / `alive:<g>` / `lasers:<g>` / `tracked:<g>` / fort:marching. |
| `story.beats[].waypoint[]` | `number` | - | - | A coordinate (m). |
| `story.beta_speed` | `number` | `1.0` | at least 0 | BETA pace multiplier (a beat's beta_speed wins). |
| `story.carrier_start` | `object` | - | - | THE DECK START: the flight launches from a TSF carrier (elevators, the deck, the bow). |
| `story.carrier_start.at` | `array<number>` | - | - | [x, z] the carrier (m). |
| `story.carrier_start.at[]` | `number` | - | - | A coordinate (m). |
| `story.carrier_start.deck` | `array<array>` | `[]` | - | [[t, cue...], ...]: story cues run at those clock times during the wait. |
| `story.carrier_start.deck[]` | `array` | - | - | [t, kind, args...] (as a beat cue, t from the mission start). |
| `story.carrier_start.escort` | `object` | - | - | Another wing's models on the free pads, launching with the flight. |
| `story.carrier_start.escort.livery` | `object` | - | - | Their livery. |
| `story.carrier_start.escort.to` | `array<number>` | - | - | [x, z] where they fly off to (m). |
| `story.carrier_start.escort.to[]` | `number` | - | - | A coordinate (m). |
| `story.carrier_start.feed` | `object` | - | - | The BEACH FEED on the cockpit screen: {title, shots}. |
| `story.carrier_start.feed.shots` | `array<object>` | - | - | Camera shots in turn. |
| `story.carrier_start.feed.shots[]` | `object` | - | - | One shot. |
| `story.carrier_start.feed.shots[].drift` | `any` | - | - | Camera drift. |
| `story.carrier_start.feed.shots[].eye` | `any` | - | - | The camera's position (place or [x, y, z]). |
| `story.carrier_start.feed.shots[].eye[]` | `int` | - | - | One element of eye (see that key). |
| `story.carrier_start.feed.shots[].follow` | `any` | - | - | What it follows. |
| `story.carrier_start.feed.shots[].fov` | `any` | - | - | Field of view (deg). |
| `story.carrier_start.feed.shots[].label` | `any` | - | - | Caption. |
| `story.carrier_start.feed.shots[].look` | `any` | - | - | Where it looks. |
| `story.carrier_start.feed.shots[].look[]` | `int` | - | - | One element of look (see that key). |
| `story.carrier_start.feed.title` | `string` | - | - | The feed's title. |
| `story.carrier_start.hangar` | `number` | `0` | at least 0 | Seconds the elevators wait before the first goes up. |
| `story.carrier_start.heading` | `number` | - | - | The carrier's heading (deg). |
| `story.carrier_start.hold` | `number` | `0` | at least 0 | Mission-clock seconds before anyone spools up (the wait on the pads). |
| `story.carrier_start.launch_side` | `string` | `"bow"` | - | Which end they launch off. |
| `story.carrier_start.mode` | `string` | `""` | one of ``, `free` | free: the player launches themself (dark cockpit, power up with I). |
| `story.carrier_start.model` | `string` | `"tsf_carrier"` | - | The carrier model (tsf_carrier10: the 10-lift one). |
| `story.carrier_start.second_first` | `bool` | `false` | - | The second flight goes up first. |
| `story.ceiling_fall` | `object` | - | - | Sortie: the ops ceiling drops as a Laser-class group closes on a point. |
| `story.ceiling_fall.c` | `array<number>` | - | - | [x, z] the point (m). |
| `story.ceiling_fall.c[]` | `number` | - | - | A coordinate (m). |
| `story.ceiling_fall.done_line` | `string` | - | - | Line when they're all dead (default st_rf_01_lasers_done). |
| `story.ceiling_fall.far` | `number` | - | - | Distance where it's highest (m). |
| `story.ceiling_fall.group` | `string` | - | - | The Laser-class group. |
| `story.ceiling_fall.low` | `number` | - | - | Lowest ceiling (m). |
| `story.ceiling_fall.near` | `number` | - | - | Distance where the ceiling is lowest (m). |
| `story.ceiling_fall.top` | `number` | - | - | Highest ceiling (m; default the ops ceiling). |
| `story.column_creep` | `bool` | `false` | - | A column that has stopped short keeps its tail creeping on. |
| `story.commander_slot` | `int` | `0` | - | THE CAPTAIN'S WING: the slot of the story's commander who leads the formation while alive (0 = none). |
| `story.count_barks` | `object` | - | - | Kill-count barks: a pilot calls the flight's tally at ladder steps. |
| `story.count_barks.beats` | `array<string>` | - | - | Beat ids in which the calls are on. |
| `story.count_barks.beats[]` | `string` | - | - | A beat id. |
| `story.count_barks.cs` | `string` | - | - | Who calls the count. A flight callsign (S1-S8, ME, KU, 01-03, C5-C8...: the story's flight[].cs). |
| `story.count_barks.gap` | `number` | `10` | at least 0 | Least seconds between two calls. |
| `story.count_barks.ladder` | `array<number>` | - | - | The counts called, in order. |
| `story.count_barks.ladder[]` | `number` | - | - | A kill count. |
| `story.count_barks.line` | `string` | - | - | The line id pattern, %d = the count (e.g. "kc_%d"). |
| `story.count_barks.wait` | `number` | `1.5` | at least 0 | Delay after the count is reached before the call (s). |
| `story.cp_casualty_reports` | `bool` | `true` | - | CP's casualty reports on the radio. |
| `story.death_cam_skip` | `array<string>` | `[]` | - | Pilots whose deaths the inset doesn't show. |
| `story.death_cam_skip[]` | `string` | - | - | A flight callsign (S1-S8, ME, KU, 01-03, C5-C8...: the story's flight[].cs). |
| `story.death_cams` | `bool` | `false` | - | Show wingmen's scripted deaths in an inset camera. |
| `story.death_debrief` | `number` | `9` | at least 0 | Seconds from the player's death to the debrief. |
| `story.debrief_note` | `string` | `""` | - | An extra note line on the debrief. |
| `story.debrief_sub` | `string` | `""` | - | The debrief's subtitle. |
| `story.debrief_title` | `string` | `"MISSION OVER"` | - | The debrief's title. |
| `story.depot` | `object` | - | - | The fuel depot set-piece (Depot): tanks, props, soldiers, the blast. |
| `story.depot._<comment>` | `any` | - | - | A comment: not read. |
| `story.depot.at` | `string` or `array<number>` | `"depot"` | - | Its place. |
| `story.depot.blast` | `object` | - | - | The explosion. |
| `story.depot.blast.beta_r` | `number` | `450` | at least 0 | BETA kill radius (m). |
| `story.depot.blast.chain` | `array<number>` | `[0, 0.55, 0.9, 1.5]` | - | Seconds of each tank's blast in the chain. |
| `story.depot.blast.chain[]` | `number` | - | - | Seconds. |
| `story.depot.blast.kill_r` | `number` | `380` | at least 0 | Kill radius (m). |
| `story.depot.blast.shock_r` | `number` | `1500` | at least 0 | Shock radius (m). |
| `story.depot.face` | `number` | `0` | - | Facing (deg). |
| `story.depot.fort` | `string` | `"data/depot_fort.json"` | - | The depot's fortification file. |
| `story.depot.name` | `string` | `"DEPOT"` | - | Its name. |
| `story.depot.props` | `array<object>` | - | - | Props placed. |
| `story.depot.props[]` | `object` | - | - | One prop. |
| `story.depot.props[].a0` | `number` | - | - | Arc start (deg). |
| `story.depot.props[].a1` | `number` | - | - | Arc end (deg). |
| `story.depot.props[].at` | `array<number>` | `[0, 0]` | - | [x, z] (m). |
| `story.depot.props[].at[]` | `number` | - | - | A coordinate (m). |
| `story.depot.props[].col` | `string` | - | - | Colour. |
| `story.depot.props[].elev` | `number` | - | - | Elevation (deg; searchlight). |
| `story.depot.props[].face` | `number` | `0` | - | Facing (deg). |
| `story.depot.props[].floors` | `number` | - | - | Storeys. |
| `story.depot.props[].h` | `number` | - | - | Height (m; default by kind). |
| `story.depot.props[].len` | `number` | - | - | Length (m). |
| `story.depot.props[].n` | `number` | - | - | Count. |
| `story.depot.props[].nx` | `number` | - | - | Columns (default 6). |
| `story.depot.props[].nz` | `number` | - | - | Rows (default 4). |
| `story.depot.props[].pts` | `array` | - | - | wall / road: its points [[x, z], ...]. |
| `story.depot.props[].pts[]` | `array<number>` | - | - | [x, z] (m). |
| `story.depot.props[].pts[][]` | `number` | - | - | A coordinate (m). |
| `story.depot.props[].r` | `number` | `4` | at least 0 | Radius (m). |
| `story.depot.props[].to` | `array<number>` | - | - | wall / road: [x, z] the far end (m). |
| `story.depot.props[].to[]` | `number` | - | - | A coordinate (m). |
| `story.depot.props[].type` | `string` | required | one of `barracks`, `mess`, `shed`, `water_tower`, `fuel_tank`, `radar`, `container`, `bowser`, `cart`, `generator`, `wall`, `road`, `sign`, `hardstand`, `command`, `ammo`, `autocannon`, `searchlight`, `mast`, `crates`, `tent`, `gate`, `bags`, `bag_ring`, `drums` | The prop's kind. |
| `story.depot.props[].w` | `number` | - | - | Width (m). |
| `story.depot.props[].wid` | `number` | - | - | Width (m). |
| `story.depot.soldiers` | `array<object>` | - | - | Soldiers placed. |
| `story.depot.soldiers[]` | `object` | - | - | One group of soldiers. |
| `story.depot.soldiers[].at` | `array<number>` | `[0, 0]` | - | [x, z] (m). |
| `story.depot.soldiers[].at[]` | `number` | - | - | A coordinate (m). |
| `story.depot.soldiers[].face` | `number` | `0` | - | Facing (deg). |
| `story.depot.soldiers[].n` | `int` | `4` | at least 0 | How many. |
| `story.depot.soldiers[].pose` | `string` | `"idle"` | one of `idle`, `aim`, `load`, `point`, `walk`, `mix` | Pose. |
| `story.depot.soldiers[].r` | `number` | `5` | at least 0 | Spread (m). |
| `story.depot.tanks` | `array<array>` | - | - | Fuel tanks: [[x, z, r, h], ...] (m). |
| `story.depot.tanks[]` | `array<number>` | - | - | [x, z, radius, height] (m). |
| `story.depot.tanks[][]` | `number` | - | - | A value (m). |
| `story.description_doc` | `any` | - | - | Not read by the game (a note / leftover). |
| `story.director` | `object` | - | - | Sortie: the wave director's set-up (paces, lanes, spawns, reserves...), compiled; documented with the sortie files. |
| `story.disabled` | `object` | - | - | The player's machine disabled (down, jump units gone, or out of it): the wing covers, calls, ejection. |
| `story.disabled._<comment>` | `any` | - | - | A comment: not read. |
| `story.disabled.doom_after` | `number` | - | at least 0 | Out of the machine: after this the BETA are sent for the pilot (no pickup). |
| `story.disabled.down` | `object` | - | - | {leader callsign: line}: the leader's call. |
| `story.disabled.down.<callsign>` | `string` | - | - | A line id. |
| `story.disabled.eject` | `object` | - | - | {leader callsign: line}: the order to eject. |
| `story.disabled.eject.<callsign>` | `string` | - | - | A line id. |
| `story.disabled.eject_after` | `number` | `5` | at least 0 | Seconds down before the eject order. |
| `story.disabled.end_s` | `number` | `7` | at least 0 | Seconds to the debrief after the pickup (9 after a recovery). |
| `story.disabled.fail` | `object` | - | - | {leader callsign: line}: the pickup failed. |
| `story.disabled.fail.<callsign>` | `string` | - | - | A line id. |
| `story.disabled.pick` | `object` | - | - | {leader callsign: line}: the pickup call. |
| `story.disabled.pick.<callsign>` | `string` | - | - | A line id. |
| `story.disabled.pick_r` | `number` | `45` | at least 0 | Pickup reach (m). |
| `story.disabled.pick_s` | `number` | `2.5` | at least 0 | Seconds the pickup takes. |
| `story.disabled.recover` | `string` | `""` | - | The recovery call (ends the story R). |
| `story.disabled.recover_s` | `number` | - | at least 0 | Seconds disabled, safe and covered before the recovery. |
| `story.disabled.rookie` | `string` | `""` | - | A rookie's call. |
| `story.drift` | `object` | - | - | Drift calls: too far from the flight in a flying leg. |
| `story.drift.after` | `number` | `3` | at least 0 | Seconds out before the first call. |
| `story.drift.every` | `number` | `14` | at least 0 | Least seconds between calls. |
| `story.drift.r` | `number` | `1500` | - | Distance that counts as drifting (m; a beat's drift_r wins). |
| `story.drift.say` | `array<string>` | - | - | Calls, each sharper than the last. |
| `story.drift.say[]` | `string` | - | - | A line id. |
| `story.end_line` | `string` | `"st_me_end"` | - | The player's last line at the hatch ("": no words). |
| `story.epilogue` | `string` | - | - | A beat id: dying in one of its "from" beats runs it instead of the death debrief. |
| `story.events` | `array<object>` | - | - | Conditions that fire the story's own cues beside the beats (game operations' events). |
| `story.events[]` | `object` | - | - | One event. |
| `story.events[].after` | `array<string>` | - | - | Events that must have fired first. |
| `story.events[].after[]` | `string` | - | - | An event id. |
| `story.events[].do` | `array<array>` | - | - | Cues without their time ([kind, args...]); plus win and lose (the mission ends, won or lost), release, and mark [x, z] or place, name, ring m (the waypoint on every HUD and map, until the next mark, unmark or beat), obj_add / obj_done / obj_fail with the id of one of changes.objectives (added, done, failed). |
| `story.events[].do[]` | `array` | - | - | [kind, args...]. |
| `story.events[].every` | `number` | - | at least 0 | Fire again every s while it holds. |
| `story.events[].id` | `string` | required | - | Its id. |
| `story.events[].times` | `int` | - | at least 1 | Times in all. |
| `story.events[].show` | `string` | - | - | Words for the HUD while it waits, with its time left or count. |
| `story.events[].chance` | `int` | - | 1 to 99 | How likely it is to happen, in 100. |
| `story.events[].one_of` | `string` | - | - | A group's name: one of its events is picked each flight. |
| `story.events[].when` | `object` | - | - | Conditions, all must hold (none: at once). |
| `story.events[].when.beat` | `string` | - | - | That beat is running. |
| `story.events[].when.superior` | `string` | - | one of `dead` | A tunnel map (BLACK MARROW): the Superior is dead. |
| `story.events[].when.gates` | `int` | - | at least 0 | A tunnel map: this many living gates are open. |
| `story.events[].when.depth` | `number` | - | at least 0 | A tunnel map: the deepest of the flight is this many metres below the rim. |
| `story.events[].when.superior` | `string` | - | one of `dead` | A tunnel map (BLACK MARROW): the Superior is dead. |
| `story.events[].when.gates` | `int` | - | at least 0 | A tunnel map: this many living gates are open. |
| `story.events[].when.depth` | `number` | - | at least 0 | A tunnel map: the deepest of the flight is this many metres below the rim. |
| `story.events[].when.civ_dead` | `int` | - | at least 0 | Civilians dead. |
| `story.events[].when.enter` | `object` | - | - | {who, at, r}: who is within r of at. |
| `story.events[].when.enter.at` | `array<number>` | - | - | [x, z] (m). |
| `story.events[].when.enter.r` | `number` | `250` | at least 0 | Radius (m). |
| `story.events[].when.enter.who` | `string` | `"player"` | - | player, flight, `tsf:<name>`, `ally:<name>` or beta. |
| `story.events[].when.key` | `int` | - | 1 to 4 | A pilot presses this MISSION KEY (CONTROLS; the numpad's 1 to 4) while the rest of when holds. |
| `story.events[].when.kills` | `int` | - | at least 0 | The flight's kills. |
| `story.events[].when.loss` | `object` | - | - | {of, pct}: at least pct % of it lost. |
| `story.events[].when.loss.of` | `string` | - | - | `ally:<name>`, `tsf:<name>`, tsf, `post:<name>`, `group:<group>` or flight. |
| `story.events[].when.loss.pct` | `number` | `100` | 0 to 100 | Percent. |
| `story.events[].when.arrive` | `object` | - | - | {of, pct}: that much of `ally:<name>` is at the end of its route, or of `tsf:<name>` got away. |
| `story.events[].when.arrive.of` | `string` | - | - | `ally:<name>`, `tsf:<name>` or tsf. |
| `story.events[].when.arrive.pct` | `number` | `100` | - | Percent. |
| `story.events[].when.reached` | `string` | - | - | That beat was entered. |
| `story.events[].when.saved` | `int` | - | at least 0 | Civilians out. |
| `story.events[].when.t` | `number` | - | at least 0 | Seconds since active (or since "reached"). |
| `story.farmsteads` | `array<object>` | - | - | Extra farmsteads placed for this story. |
| `story.farmsteads[]` | `object` | - | - | One farmstead. |
| `story.farmsteads[].at` | `array<number>` | - | - | [x, z] (m). |
| `story.farmsteads[].at[]` | `number` | - | - | A coordinate (m). |
| `story.farmsteads[].yaw_deg` | `number` | - | - | Facing (deg). |
| `story.fire_plan` | `object` | - | - | Sortie: the artillery plan (the arty pick's "fire": aim, battery, cues...), compiled. |
| `story.flank_arrows` | `array<object>` | - | - | Arrows drawn for the flank cue. |
| `story.flank_arrows[]` | `object` | - | - | One arrow. |
| `story.flank_arrows[].col` | `string` | `"red"` | - | red, amber or #hex. |
| `story.flank_arrows[].pts` | `array` | - | - | Its points [[x, z], ...] (m). |
| `story.flank_arrows[].pts[]` | `array<number>` | - | - | [x, z] (m). |
| `story.flank_arrows[].pts[][]` | `number` | - | - | A coordinate (m). |
| `story.flank_arrows[].w` | `number` | `2.5` | at least 0 | Line width. |
| `story.fleet` | `object` | - | - | The fleet offshore (battleships, carriers, bombardment); wins over mission.fleet and the zone's. |
| `story.fleet.battleships` | `any` | - | - | Battleships (count or list). |
| `story.fleet.battleships[]` | `array<number>` | - | - | One element of battleships (see that key). |
| `story.fleet.battleships[][]` | `int` | - | - | One element of battleships (see that key). |
| `story.fleet.bombard` | `object` | - | - | Shore bombardment {at, ships, first 3, gap 9, stagger 1.4, tof 8, seed 46}. |
| `story.fleet.bombard.at` | `any` | - | - | Where the shells fall. |
| `story.fleet.bombard.at[]` | `array<number>` | - | - | One element of at (see that key). |
| `story.fleet.bombard.at[][]` | `int` | - | - | One element of at (see that key). |
| `story.fleet.bombard.first` | `any` | - | - | Seconds to the first salvo. |
| `story.fleet.bombard.gap` | `any` | - | - | Seconds between salvos. |
| `story.fleet.bombard.seed` | `any` | - | - | Random seed. |
| `story.fleet.bombard.ships` | `any` | - | - | Ships firing. |
| `story.fleet.bombard.ships[]` | `int` | - | - | One element of ships (see that key). |
| `story.fleet.bombard.stagger` | `any` | - | - | Seconds between ships. |
| `story.fleet.bombard.tof` | `any` | - | - | Shell flight time (s). |
| `story.fleet.carrier` | `array<number>` | - | - | [x, z, heading] the main carrier. |
| `story.fleet.carrier[]` | `number` | - | - | x, z (m), heading (deg). |
| `story.fleet.carrier_model` | `string` | - | - | Carrier model. |
| `story.fleet.carriers` | `any` | - | - | Carriers. |
| `story.fleet.carriers[]` | `array<any>` | - | - | One element of carriers (see that key). |
| `story.fleet.carriers[][]` | `bool` or `int` | - | - | One element of carriers (see that key). |
| `story.fleet.carriers_model` | `string` | - | - | Other carriers' model. |
| `story.fleet.damage` | `object` | - | - | Damage to the fleet {far_lasers, seed}. |
| `story.fleet.damage.far_lasers` | `any` | - | - | Far Laser-class hits on the fleet. |
| `story.fleet.damage.far_lasers[]` | `array<number>` | - | - | One element of far_lasers (see that key). |
| `story.fleet.damage.far_lasers[][]` | `int` | - | - | One element of far_lasers (see that key). |
| `story.fleet.damage.seed` | `int` | - | - | Random seed. |
| `story.fleet.escorts` | `any` | - | - | Escort ships. |
| `story.fleet.escorts[]` | `array<number>` | - | - | One element of escorts (see that key). |
| `story.fleet.escorts[][]` | `int` | - | - | One element of escorts (see that key). |
| `story.fleet.far_bombard` | `object` | - | - | Far bombardment {at, ships, first 6, gap 16, stagger 5, tof 10, seed 47}. |
| `story.fleet.far_bombard.at` | `any` | - | - | Where the shells fall. |
| `story.fleet.far_bombard.at[]` | `array<number>` | - | - | One element of at (see that key). |
| `story.fleet.far_bombard.at[][]` | `int` | - | - | One element of at (see that key). |
| `story.fleet.far_bombard.first` | `any` | - | - | Seconds to the first salvo. |
| `story.fleet.far_bombard.gap` | `any` | - | - | Seconds between salvos. |
| `story.fleet.far_bombard.seed` | `any` | - | - | Random seed. |
| `story.fleet.far_bombard.ships` | `any` | - | - | Ships firing. |
| `story.fleet.far_bombard.ships[]` | `int` | - | - | One element of ships (see that key). |
| `story.fleet.far_bombard.stagger` | `any` | - | - | Seconds between ships. |
| `story.fleet.far_bombard.tof` | `any` | - | - | Shell flight time (s). |
| `story.flight` | `array<object>` | required | - | The flight: one entry per machine (the player's slot included). |
| `story.flight[]` | `object` | - | - | One pilot of the flight. |
| `story.flight[]._<comment>` | `any` | - | - | A comment: not read. |
| `story.flight[].blade` | `string` | `""` | - | Melee style ("last_resort"; default: story.flight_blade). |
| `story.flight[].class` | `string` | - | - | Pilot rank / class id (PilotRanks). |
| `story.flight[].cs` | `string` | required | - | Callsign: the id cues and lines use (ME = the player's). |
| `story.flight[].fate` | `string` | `"KILLED IN ACTION"` | - | How this pilot's on-screen death is written ("": as they are). |
| `story.flight[].flank` | `array<number>` | - | - | [x, y, z] jump-mode flank spot on the lead (m). |
| `story.flight[].flank[]` | `number` | - | - | A coordinate (m). |
| `story.flight[].hurt` | `bool` | `false` | - | A tough pilot still takes visible damage (default: story.flight_hurt). |
| `story.flight[].label` | `string` | `"0<slot>"` | - | Short label on the HUD. |
| `story.flight[].livery` | `string` or `object` or `int` | - | - | Paint: a name in story.liveries, a livery object, or an AI livery slot number. |
| `story.flight[].loadout` | `string` | - | - | A loadout id in data/loadouts.json. |
| `story.flight[].name` | `string` | - | - | Name on the roster (default: the callsign). |
| `story.flight[].offset` | `array<number>` | `[0, 0, 0]` | - | [x, y, z] formation slot on the lead (m; x right, z behind). |
| `story.flight[].offset[]` | `number` | - | - | A coordinate (m). |
| `story.flight[].park` | `array<number>` | `[0, 0]` | - | [x, z] parking spot on the apron (m, the apron's frame). |
| `story.flight[].park[]` | `number` | - | - | A coordinate (m). |
| `story.flight[].skill` | `object` | - | - | AI skill overrides on the VETERAN defaults (Wingman). |
| `story.flight[].skill.aim_turn` | `number` | `1` | at least 0 | Multiplier on aim turn speed. |
| `story.flight[].skill.blind` | `number` | `0` | at least 0 | Chance of not seeing a threat (0-1). |
| `story.flight[].skill.chaff_at` | `number` | `0.6` | at least 0 | Laser warning time before it drops chaff (s). |
| `story.flight[].skill.damp` | `number` | `1` | at least 0 | Multiplier on formation damping. |
| `story.flight[].skill.dash` | `number` | `1` | at least 0 | Multiplier on dash use. |
| `story.flight[].skill.drift` | `number` | `1` | at least 0 | Multiplier on formation drift. |
| `story.flight[].skill.fidget` | `number` | `1` | at least 0 | Multiplier on idle fidgeting. |
| `story.flight[].skill.fight_accel` | `number` | `1` | at least 0 | Multiplier on acceleration in a fight. |
| `story.flight[].skill.fire_cone` | `number` | `4` | at least 0 | Cone it will fire inside (degrees). |
| `story.flight[].skill.flank` | `number` | `0` | at least 0 | Tendency to flank (0-1). |
| `story.flight[].skill.freeze` | `number` | `0` | at least 0 | Chance per second of freezing near a Grappler-class. |
| `story.flight[].skill.guard` | `number` | `0` | at least 0 | Tendency to guard the player (0-1). |
| `story.flight[].skill.hd` | `number` | `0.7` | at least 0 | Hard dash use (0-1). |
| `story.flight[].skill.hesitate` | `number` | `0` | at least 0 | Chance per second of a 0.6-1.6 s stall. |
| `story.flight[].skill.jink` | `number` | `1` | at least 0 | Multiplier on jinking. |
| `story.flight[].skill.lead_err` | `number` | `0` | at least 0 | Error in leading a target (radians). |
| `story.flight[].skill.order_lag` | `number` | `0` | at least 0 | Delay before obeying an order (s). |
| `story.flight[].skill.poor_pick` | `number` | `0` | at least 0 | Chance (0-1) of a poor target pick. |
| `story.flight[].skill.qd_chain` | `number` | `1` | at least 0 | Multiplier on chained quick dashes. |
| `story.flight[].skill.qd_combat` | `number` | `0` | at least 0 | Quick-dash use in combat (0-1). |
| `story.flight[].skill.react` | `number` | `1` | at least 0 | Multiplier on the delay before firing. |
| `story.flight[].skill.reverse` | `number` | `0.6` | at least 0 | Chance of reversing out of danger (0-1). |
| `story.flight[].skill.shake` | `number` | `1` | at least 0 | Multiplier on shaken behaviour. |
| `story.flight[].skill.spread` | `number` | `0` | at least 0 | Extra shot spread (radians). |
| `story.flight[].skill.steer` | `number` | `1` | at least 0 | Multiplier on the pull back into formation. |
| `story.flight[].skill.wobble` | `number` | `1` | at least 0 | Multiplier on aim wobble. |
| `story.flight[].slot` | `int` | required | 1 to 8 | Roster slot (1-8). |
| `story.flight[].tough` | `bool` | `false` | - | Can't die before the story kills them (default: story.flight_tough). |
| `story.flight_blade` | `string` | `""` | - | Default for every flight[].blade. |
| `story.flight_flanks` | `object` | - | - | Sortie: {callsign: [x, y, z]} jump-mode flank spots. |
| `story.flight_flanks.<callsign>` | `array<number>` | - | - | [x, y, z] on the lead (m). |
| `story.flight_flanks.<callsign>[]` | `number` | - | - | A coordinate (m). |
| `story.flight_hurt` | `bool` | `false` | - | Default for every flight[].hurt. |
| `story.flight_name` | `string` | - | - | The flight's name on the HUD roster and debrief (e.g. HOTARU). |
| `story.flight_slots` | `object` | - | - | Sortie: {callsign: [x, y, z]} formation slots replacing the flight's offsets. |
| `story.flight_slots.<callsign>` | `array<number>` | - | - | [x, y, z] on the lead (m). |
| `story.flight_slots.<callsign>[]` | `number` | - | - | A coordinate (m). |
| `story.flight_tough` | `bool` | `false` | - | Default for every flight[].tough. |
| `story.flightplan` | `bool` | `true` | - | Show the flight plan on the HUD. |
| `story.follow` | `object` | - | - | Fall-in calls when the player strays from the flight (outside the training missions only the far / slave parts act). |
| `story.follow._<comment>` | `any` | - | - | A comment: not read. |
| `story.follow.after` | `number` | `3` | at least 0 | Seconds lagging before the first call (story_follow: 12). |
| `story.follow.back_r` | `number` | `260` | at least 0 | Within this of the flight counts as back (m; story_follow: 400). |
| `story.follow.closing` | `number` | - | - | Seconds closing in on the flight that reset the call count. |
| `story.follow.every` | `number` | `9` | at least 0 | Least seconds between calls (story_follow: 30). |
| `story.follow.far` | `object` | - | - | Far-out handling: a warning, then the slave override. |
| `story.follow.far.after` | `number` | `10` | at least 0 | Seconds far out (not heading in) before the override. |
| `story.follow.far.cap_r` | `number` | `10000` | at least 0 | Past this the override comes at once (m). |
| `story.follow.far.heading` | `number` | `35` | at least 0 | Closing speed (m/s) that counts as heading back in. |
| `story.follow.far.r` | `number` | `3500` | at least 0 | Past this distance counts as far (m). |
| `story.follow.far.wander_after` | `number` | `60` | at least 0 | Seconds wandering before the override. |
| `story.follow.far.wander_r` | `number` | `1800` | at least 0 | Past this counts as wandering (m). |
| `story.follow.far.warn` | `array<string>` | - | - | Warning line pool. |
| `story.follow.far.warn[]` | `string` | - | - | A line id. |
| `story.follow.far.warn_lead` | `number` | `8` | at least 0 | The warning goes this many seconds before the override. |
| `story.follow.forgive` | `number` | `45` | at least 0 | Seconds back in formation that forgive one call (story_follow: 60). |
| `story.follow.haf` | `bool` | `false` | - | A HAF beat: the reminder is the call to engage HAF. |
| `story.follow.r` | `number` | `450` | at least 0 | Distance from the flight that counts as lagging (m). |
| `story.follow.reset_after` | `number` | - | - | Seconds back in formation after which the call count resets. |
| `story.follow.ring_r` | `number` | - | - | The same in a ring beat (m). |
| `story.follow.say` | `array` | - | - | The calls in order (a string: said every time; a list: a pool). |
| `story.follow.say[]` | `string` or `array<string>` | - | - | A line id, or a pool of line ids. |
| `story.follow.say[][]` | `string` | - | - | A line id. |
| `story.follow.slave` | `object` | - | - | The slave override: the lead flies the player's machine back into formation. |
| `story.follow.slave.drill_max` | `number` | `90` | at least 0 | Most seconds in a drill beat. |
| `story.follow.slave.grace` | `number` | `15` | at least 0 | Seconds after an override before another can start. |
| `story.follow.slave.hold` | `number` | `1.5` | at least 0 | Seconds in formation before control is handed back. |
| `story.follow.slave.label` | `string` | `"HOTARU 01"` | - | Who the HUD shows as flying the player (SLAVE CONTROL). |
| `story.follow.slave.max` | `number` | `45` | at least 0 | Most seconds an override lasts. |
| `story.follow.slave.min` | `number` | `5` | at least 0 | Least seconds an override lasts. |
| `story.follow.slave.release` | `string` or `array<string>` | `""` | - | Line (or pool) said as control is handed back. |
| `story.follow.slave.release[]` | `string` | - | - | A line id. |
| `story.follow.slave.ride` | `array<string>` | `[]` | - | Pool: one line during each override. |
| `story.follow.slave.ride[]` | `string` | - | - | A line id. |
| `story.follow.slave.say` | `string` or `array<string>` | `""` | - | Line (or pool) said as the override starts. |
| `story.follow.slave.say[]` | `string` | - | - | A line id. |
| `story.follow.slave.tease` | `array<string>` | `[]` | - | Pool: the rookies' digs during an override. |
| `story.follow.slave.tease[]` | `string` | - | - | A line id. |
| `story.follow.slave.tease_n` | `int` | `1` | at least 0 | Tease lines per override. |
| `story.follow.who` | `string` | `"S1"` | - | Who makes the calls (and flies the override). A flight callsign (S1-S8, ME, KU, 01-03, C5-C8...: the story's flight[].cs). |
| `story.front_life` | `object` | - | - | The front alive round the line (guns, rockets, tracers, flares; cosmetic). |
| `story.front_life._<comment>` | `any` | - | - | A comment: not read. |
| `story.front_life.arty` | `string` | `"none"` | - | Artillery style (none, conventional...). |
| `story.front_life.arty_k` | `number` | `1.0` | - | Artillery amount multiplier. |
| `story.front_life.batteries` | `int` | - | - | Batteries (default 4 conventional, else 5). |
| `story.front_life.c` | `array<number>` | `[0, 0]` | - | [x, z] centre (m). |
| `story.front_life.c[]` | `any` | - | - | An element. |
| `story.front_life.flights` | `any` | - | - | Other flights far off. |
| `story.front_life.follow` | `array<string>` | - | - | Groups the shells follow. |
| `story.front_life.follow[]` | `any` | - | - | An element. |
| `story.front_life.front_dir` | `array<number>` | `[0, -1]` | - | [x, z] the way the front faces. |
| `story.front_life.front_dir[]` | `any` | - | - | An element. |
| `story.front_life.front_pick` | `string` | `"quiet"` | - | Which part of the front plays. |
| `story.front_life.impact` | `array` | `[]` | - | [[x, z, half span], ...] where the shells land. |
| `story.front_life.impact[]` | `any` | - | - | An element. |
| `story.front_life.impact[][]` | `number` | - | - | A value (m). |
| `story.front_life.line` | `string` or `array` | `[]` | - | The line (a name in story.lines or points). |
| `story.front_life.line[]` | `any` | - | - | An element. |
| `story.front_life.line[][]` | `int` | - | - | One element of line (see that key). |
| `story.front_life.net` | `bool` | `true` | - | Its own army net. |
| `story.front_life.net_ctx` | `string` | - | - | The net's context (default: the zone's). |
| `story.front_life.on` | `bool` | `false` | - | On from the start. |
| `story.front_life.rocket_sites` | `int` | `2` | - | Rocket sites. |
| `story.front_life.seed` | `int` | `0` | - | Random seed. |
| `story.groups` | `object` | - | - | BETA group names for the cues: {name: index}. |
| `story.groups.<group>` | `int` | - | at least 0 | The group's index in the mission's BETA formations ("nests") list, 0-based. |
| `story.guard_from` | `string` | - | - | A beat id from which the wing guards the downed player. |
| `story.guard_while` | `array<string>` | - | - | Pilots who guard while alive. |
| `story.guard_while[]` | `string` | - | - | A flight callsign (S1-S8, ME, KU, 01-03, C5-C8...: the story's flight[].cs). |
| `story.hangar` | `object` | - | - | The hangar start: the flight boards in a hangar and walks out (HangarBase). |
| `story.hangar._<comment>` | `any` | - | - | A comment: not read. |
| `story.hangar.apron` | `string` | `"pad"` | - | The apron's place. |
| `story.hangar.apron_heading` | `string` | `"runway_n"` | - | A place the apron faces. |
| `story.hangar.at` | `array<number>` | `[0, 0]` | - | [x, z] the hangar (m). |
| `story.hangar.at[]` | `number` | - | - | A coordinate (m). |
| `story.hangar.base` | `object` | - | - | The base round the hangar: {props, soldiers, seed}. |
| `story.hangar.base.props` | `array<object>` | - | - | Props placed. |
| `story.hangar.base.props[]` | `object` | - | - | One prop. |
| `story.hangar.base.props[].a0` | `number` | - | - | Arc start (deg). |
| `story.hangar.base.props[].a1` | `number` | - | - | Arc end (deg). |
| `story.hangar.base.props[].at` | `array<number>` | `[0, 0]` | - | [x, z] (m). |
| `story.hangar.base.props[].at[]` | `number` | - | - | A coordinate (m). |
| `story.hangar.base.props[].col` | `string` | - | - | Colour. |
| `story.hangar.base.props[].elev` | `number` | - | - | Elevation (deg; searchlight). |
| `story.hangar.base.props[].face` | `number` | `0` | - | Facing (deg). |
| `story.hangar.base.props[].floors` | `number` | - | - | Storeys. |
| `story.hangar.base.props[].h` | `number` | - | - | Height (m; default by kind). |
| `story.hangar.base.props[].len` | `number` | - | - | Length (m). |
| `story.hangar.base.props[].n` | `number` | - | - | Count. |
| `story.hangar.base.props[].nx` | `number` | - | - | Columns (default 6). |
| `story.hangar.base.props[].nz` | `number` | - | - | Rows (default 4). |
| `story.hangar.base.props[].pts` | `array` | - | - | wall / road: its points [[x, z], ...]. |
| `story.hangar.base.props[].pts[]` | `array<number>` | - | - | [x, z] (m). |
| `story.hangar.base.props[].pts[][]` | `number` | - | - | A coordinate (m). |
| `story.hangar.base.props[].r` | `number` | `4` | at least 0 | Radius (m). |
| `story.hangar.base.props[].to` | `array<number>` | - | - | wall / road: [x, z] the far end (m). |
| `story.hangar.base.props[].to[]` | `number` | - | - | A coordinate (m). |
| `story.hangar.base.props[].type` | `string` | required | one of `barracks`, `mess`, `shed`, `water_tower`, `fuel_tank`, `radar`, `container`, `bowser`, `cart`, `generator`, `wall`, `road`, `sign`, `hardstand`, `command`, `ammo`, `autocannon`, `searchlight`, `mast`, `crates`, `tent`, `gate`, `bags`, `bag_ring`, `drums` | The prop's kind. |
| `story.hangar.base.props[].w` | `number` | - | - | Width (m). |
| `story.hangar.base.props[].wid` | `number` | - | - | Width (m). |
| `story.hangar.base.seed` | `int` | - | - | Random seed for the base dressing. |
| `story.hangar.base.soldiers` | `array<object>` | - | - | Soldiers placed. |
| `story.hangar.base.soldiers[]` | `object` | - | - | One group of soldiers. |
| `story.hangar.base.soldiers[].at` | `array<number>` | `[0, 0]` | - | [x, z] (m). |
| `story.hangar.base.soldiers[].at[]` | `number` | - | - | A coordinate (m). |
| `story.hangar.base.soldiers[].face` | `number` | `0` | - | Facing (deg). |
| `story.hangar.base.soldiers[].n` | `int` | `4` | at least 0 | How many. |
| `story.hangar.base.soldiers[].pose` | `string` | `"idle"` | one of `idle`, `aim`, `load`, `point`, `walk`, `mix` | Pose. |
| `story.hangar.base.soldiers[].r` | `number` | `5` | at least 0 | Spread (m). |
| `story.hangar.base.soldiers[].run` | `number` | `0` | - | Running speed (m/s; 0 = standing). |
| `story.hangar.boarding` | `object` | - | - | {callsign: s}: each pilot's boarding time. |
| `story.hangar.boarding.<callsign>` | `number` | - | at least 0 | Seconds. |
| `story.hangar.column` | `array<string>` | `["S1", "S2", "S3", "ME", "S5", "S6", "S7"]` | - | The walk-out order. |
| `story.hangar.column[]` | `string` | - | - | A flight callsign (S1-S8, ME, KU, 01-03, C5-C8...: the story's flight[].cs). |
| `story.hangar.face` | `number` | `0` | - | Facing (deg). |
| `story.hangar.hardstands` | `object` | - | - | {callsign: [x, z]}: landing spots. |
| `story.hangar.hardstands.<callsign>` | `array<number>` | - | - | [x, z] (m). |
| `story.hangar.hardstands.<callsign>[]` | `number` | - | - | A coordinate (m). |
| `story.hangar.return` | `array<string>` | - | - | The walk-in order (default: column). |
| `story.hangar.return[]` | `string` | - | - | A flight callsign (S1-S8, ME, KU, 01-03, C5-C8...: the story's flight[].cs). |
| `story.hangar.start` | `string` | `"bays"` | one of `bays`, `apron` | Where the flight starts. |
| `story.hangar.walk_in` | `object` | - | - | {callsign: m}: how far each walks in. |
| `story.hangar.walk_in.<callsign>` | `number` | - | - | Metres. |
| `story.hl_hunt` | `bool` | `false` | - | Sortie: the Heavy Laser-class hunt is on. |
| `story.holo` | `object` | - | - | The objective drawn in the world and minimap: an approach lane and a red line. |
| `story.holo._<comment>` | `any` | - | - | A comment: not read. |
| `story.holo.lane` | `object` | - | - | The approach lane. |
| `story.holo.lane.from` | `array<number>` | - | - | [x, z] start (m). |
| `story.holo.lane.from[]` | `number` | - | - | A coordinate (m). |
| `story.holo.lane.half_w` | `number` | `600` | at least 0 | Half width (m). |
| `story.holo.lane.label` | `string` | `"BETA APPROACH"` | - | Its label. |
| `story.holo.lane.to` | `array<number>` | - | - | [x, z] end (m). |
| `story.holo.lane.to[]` | `number` | - | - | A coordinate (m). |
| `story.holo.line` | `string` or `array` | `[]` | - | The red line: a name in story.lines or [[x, z], ...]. |
| `story.holo.line[]` | `array<number>` | - | - | [x, z] (m). |
| `story.holo.line[][]` | `number` | - | - | A coordinate (m). |
| `story.holo.line_label` | `string` | `"STOP THEM HERE"` | - | The line's label. |
| `story.kd_packs` | `object` | - | - | Sortie: kill-zone packs {strike_max}. |
| `story.kd_packs.strike_max` | `int` | `6` | at least 0 | Most packs at a strike. |
| `story.laser` | `object` | - | - | Sortie: Laser-class tuning {recharge, charge} (compiled). |
| `story.laser.charge` | `number` | - | at least 0 | Charge-time multiplier. |
| `story.laser.recharge` | `number` | - | at least 0 | Recharge multiplier. |
| `story.laser_cluster_n` | `int` | - | at least 0 | Sortie compile: Laser-class per cluster. |
| `story.laser_far` | `object` | - | - | The far Laser-class horizon rule. |
| `story.laser_far._<comment>` | `any` | - | - | A comment: not read. |
| `story.laser_far.earth_k` | `number` | `1` | at least 0 | Earth-curvature factor. |
| `story.laser_far.from` | `number` | `8000` | at least 0 | Distance past which the far rule applies (m). |
| `story.laser_far.min_elev_deg` | `number` | `0` | - | Least elevation a far Laser-class fires at (deg). |
| `story.laser_far.range` | `number` | - | at least 0 | Laser-class reach (m; default LaserNet.EFFECTIVE_RANGE). |
| `story.laser_near` | `object` | - | - | Sortie: near-miss rules {skim_r, kill_r, skim_feet}. |
| `story.laser_near.kill_r` | `number` | `0` | at least 0 | Kill radius (m). |
| `story.laser_near.skim_feet` | `number` | `3` | at least 0 | Skim height (feet). |
| `story.laser_near.skim_r` | `number` | `0` | at least 0 | Skim radius (m). |
| `story.lasers_reveal` | `string` | `""` | - | Sortie: "fire": each Laser-class group is revealed when it fires. |
| `story.lasers_secret` | `bool` | `false` | - | The Laser-class aren't shown or known until revealed. |
| `story.last_stand` | `string` | - | - | A beat id marked as the last stand (logs and the test pilot only). |
| `story.lines` | `object` | - | - | Named front lines: {name: [[x, z], ...]} west to east ("past_line", "live", holo). |
| `story.lines.<line>` | `array` | - | - | The line's points, west to east, [x, z] each (m). |
| `story.lines.<line>[]` | `array<number>` | - | - | One point [x, z] (m). |
| `story.lines.<line>[][]` | `number` | - | - | A coordinate (m). |
| `story.liveries` | `object` | - | - | Named liveries flight[].livery can use: {name: livery}. |
| `story.liveries._<comment>` | `any` | - | - | A comment: not read. |
| `story.liveries.<name>` | `object` | - | - | A livery (as data/liveries.json: main, trim, accent, pattern, decals). |
| `story.liveries.<name>.accent` | `string` | - | - | Accent colour. |
| `story.liveries.<name>.decals` | `object` | - | - | {part: decal id}: decals per body part. |
| `story.liveries.<name>.decals.<part>` | `string` | - | - | The decal on that part (chest, back, jump, l_leg, l_shoulder, r_shoulder...). |
| `story.liveries.<name>.main` | `string` | - | - | Main colour (#hex or a palette name). |
| `story.liveries.<name>.pattern` | `string` | - | - | Camouflage pattern id. |
| `story.liveries.<name>.trim` | `string` | - | - | Trim colour. |
| `story.lose_beat` | `string` | - | - | The beat ["lose"] goes to. |
| `story.march` | `object` | - | - | Sortie: a group's march on the line {pts, group, toward, speed, line_r, line_speed, assault_creep, surge_*}. |
| `story.markers` | `object` | - | - | How waypoint markers look: {places: {place: {kind, r, label}}, say: {beat id: line}}. |
| `story.markers._<comment>` | `any` | - | - | A comment: not read. |
| `story.markers.places` | `object` | - | - | Per-place marker settings. |
| `story.markers.places.<place>` | `object` | - | - | One place's marker. |
| `story.markers.places.<place>.kind` | `string` | - | one of `spot`, `near`, `route` | The marker's kind (spot: a point to reach; near: an area; route: a route point). |
| `story.markers.places.<place>.label` | `string` | - | - | The marker's label. |
| `story.markers.places.<place>.r` | `number` | - | at least 0 | The marker's radius (m). |
| `story.markers.say` | `object` | - | - | {beat id: line}: a character designates the beat's marker on the radio. |
| `story.markers.say.<beat>` | `string` or `array` | - | - | A line id, or [line id, s \| "cue"] (queued: s seconds in at the earliest / said by the beat's own cues). |
| `story.markers.say.<beat>[]` | `string` or `number` | - | - | The line id, then s or "cue". |
| `story.mimic` | `bool` | - | - | The flight copies each drill beside the player. |
| `story.music_doc` | `any` | - | - | Not read by the game (a note / leftover). |
| `story.nest_support` | `object` | - | - | Sortie: artillery support on the nest {until, cfg...}. |
| `story.no_eject` | `bool` | `false` | - | No way out of the machine at all (the last resort offers no eject). |
| `story.none_return` | `bool` | `false` | - | A story everyone dies in: reaching any ending counts as complete, dead or not. |
| `story.objective_group` | `string` | `"nest"` | - | Sortie: the objective's group. |
| `story.open_map` | `bool` | `false` | - | A map with no route of its own (ASHFALL, SADO ISLAND, the empty maps): the AI wing follows the host's TSF. |
| `story.ops_ceiling` | `any` | - | - | Sortie: the Laser-class ceiling rule (LaserNet.OPS_CEIL). |
| `story.other_wing` | `object` | - | - | Sortie: the other flight (`data/sorties/<type>/other_wing.json`, copied in by the compile). |
| `story.pace` | `object` | - | - | THE CAPTAIN'S WING: order pace on route beats (turn, accel, order_turn, stagger, catch, level, top, lag, stop, mode_t; built-in ORDER_PACE: turn 50, accel 25, order_turn 45, catch 40). |
| `story.pace.accel` | `number` | - | at least 0 | Spool-up (m/s^2). |
| `story.pace.catch` | `number` | - | at least 0 | Most m/s over the lead's speed a wingman catches up at. |
| `story.pace.lag` | `number` | - | at least 0 | Player this far behind slows her (m). |
| `story.pace.level` | `number` | - | at least 0 | Player within this many m behind counts as level (m). |
| `story.pace.mode_t` | `number` | - | at least 0 | Seconds in jump mode before she drops to it too. |
| `story.pace.order_turn` | `number` | - | at least 0 | A turn past this (deg) makes a leg a move order. |
| `story.pace.stagger` | `array<number>` | - | - | [from, to] s: each wingman's delay after her. |
| `story.pace.stagger[]` | `number` | - | - | Seconds. |
| `story.pace.stop` | `number` | - | at least 0 | She stops by this lag (m). |
| `story.pace.top` | `number` | - | at least 0 | Highest pace the player can set (m/s). |
| `story.pace.turn` | `number` | - | at least 0 | Turn rate onto it (deg/s). |
| `story.paint` | `object` | - | - | The paint exercise (marker rounds against plywood BETA or the other team). |
| `story.paint._<comment>` | `any` | - | - | A comment: not read. |
| `story.paint.at` | `string` or `array<number>` | - | - | Where. |
| `story.paint.at[]` | `any` | - | - | An element. |
| `story.paint.bark_gap` | `number` | `5` | - | Least seconds between barks. |
| `story.paint.bout` | `bool` | `false` | - | Team v team (the intro's bout), not boards. |
| `story.paint.duration` | `number` | `60` | - | Seconds the exercise runs. |
| `story.paint.field` | `object` | - | - | The plywood boards. |
| `story.paint.field.every` | `array<number>` | `[0.6, 1.3]` | - | [min, max] s between boards. |
| `story.paint.field.every[]` | `any` | - | - | An element. |
| `story.paint.field.hold` | `number` | `8` | - | Seconds a board stays up. |
| `story.paint.field.kinds` | `array<string>` | `["warrior", "tank", "warrior", "warrior", "tank", "grappl...` | - | Board kinds. |
| `story.paint.field.kinds[]` | `any` | - | - | An element. |
| `story.paint.field.n` | `int` | `14` | - | Boards. |
| `story.paint.field.rails` | `int` | `3` | - | Rails. |
| `story.paint.field.rest` | `number` | `3` | - | Seconds before the next. |
| `story.paint.field.up` | `int` | `4` | - | Up at once. |
| `story.paint.field.x` | `array<number>` | `[-200, 200]` | - | [min, max] x (m). |
| `story.paint.field.x[]` | `any` | - | - | An element. |
| `story.paint.field.z` | `array<number>` | `[80, 170]` | - | [min, max] z (m). |
| `story.paint.field.z[]` | `any` | - | - | An element. |
| `story.paint.flank` | `object` | - | - | {callsign: [x, z]}: bout flank posts. |
| `story.paint.flank.<callsign>` | `array<number>` | - | - | [x, z] (m). |
| `story.paint.flank.<callsign>[]` | `number` | - | - | A coordinate (m). |
| `story.paint.ground` | `object` | - | - | The exercise ground. |
| `story.paint.ground.berm` | `number` | `215` | - | The berm's z (m). |
| `story.paint.ground.x` | `array<number>` | `[-300, 300]` | - | [min, max] x (m). |
| `story.paint.ground.x[]` | `number` | - | - | A coordinate (m). |
| `story.paint.ground.z` | `array<number>` | `[-160, 240]` | - | [min, max] z (m). |
| `story.paint.ground.z[]` | `number` | - | - | A coordinate (m). |
| `story.paint.heading` | `string` or `number` | - | - | Which way the field faces. |
| `story.paint.hit_lines` | `object` | - | - | {callsign: line}: that pilot's line on a hit. |
| `story.paint.hit_lines.<callsign>` | `string` | - | - | A line id. |
| `story.paint.line` | `array<string>` | `[]` | - | The callsign order on the line. |
| `story.paint.line[]` | `any` | - | - | An element. |
| `story.paint.me` | `string` | `"paint_me"` | - | The player's marker place. |
| `story.paint.me_hit` | `array<string>` | `[]` | - | The player's lines when hit. |
| `story.paint.me_hit[]` | `any` | - | - | An element. |
| `story.paint.out_hits` | `int` | `4` | - | Bout: hits that put a machine out. |
| `story.paint.out_lines` | `object` | - | - | {callsign: line}: that pilot's line on being put out. |
| `story.paint.out_lines.<callsign>` | `string` | - | - | A line id. |
| `story.paint.quick_lines` | `array<string>` | `[]` | - | Quick barks. |
| `story.paint.quick_lines[]` | `any` | - | - | An element. |
| `story.paint.radius` | `number` | `330` | - | Bout area radius (m). |
| `story.paint.referee` | `array` | `[]` | - | [callsign, x, z]: the referee. |
| `story.paint.referee[]` | `any` | - | - | An element. |
| `story.paint.result` | `object` | - | - | {team \| tie: [lines]}: the result's lines. |
| `story.paint.result.<team>` | `array<string>` | - | - | Line ids if that team wins. |
| `story.paint.result.<team>[]` | `string` | - | - | A line id. |
| `story.paint.result.tie` | `array<string>` | - | - | Line ids on a tie. |
| `story.paint.result.tie[]` | `string` | - | - | A line id. |
| `story.paint.size` | `number` | `1.0` | - | Field scale. |
| `story.paint.skill` | `object` | - | - | {callsign: skill}: AI shooting in the exercise. |
| `story.paint.skill.<callsign>` | `object` | - | - | One pilot's. |
| `story.paint.skill.<callsign>.burst` | `int` | `3` | at least 1 | Rounds a burst. |
| `story.paint.skill.<callsign>.pause` | `number` | `1.0` | at least 0 | Seconds between bursts. |
| `story.paint.skill.<callsign>.react` | `array<number>` | `[0.6, 1.4]` | - | [min, max] reaction (s). |
| `story.paint.skill.<callsign>.react[]` | `number` | - | - | Seconds. |
| `story.paint.skill.<callsign>.spread` | `number` | `0.03` | at least 0 | Shot spread (rad). |
| `story.paint.spacing` | `number` | `30` | - | Spacing of the line (m; 40 in places). |
| `story.paint.steal_lines` | `object` | - | - | {team: line}: a board stolen. |
| `story.paint.steal_lines.<team>` | `string` | - | - | A line id. |
| `story.paint.tag_lines` | `object` | - | - | {callsign: line}: that pilot's line on a tag. |
| `story.paint.tag_lines.<callsign>` | `string` | - | - | A line id. |
| `story.paint.teams` | `object` | - | - | {team key: team}. |
| `story.paint.teams.<team>` | `object` | - | - | One team. |
| `story.paint.teams.<team>.colour` | `string` | `"#ff4fa8"` | - | Paint colour. |
| `story.paint.teams.<team>.members` | `array<string>` | - | - | Its callsigns. |
| `story.paint.teams.<team>.members[]` | `string` | - | - | A flight callsign (S1-S8, ME, KU, 01-03, C5-C8...: the story's flight[].cs). |
| `story.paint.teams.<team>.name` | `string` | - | - | Its name (default: the key). |
| `story.paint.teams.<team>.x` | `number` or `array<number>` | `0` | - | Its start x (m). |
| `story.paint.teams.<team>.x[]` | `number` | - | - | A coordinate (m). |
| `story.paint.teams.<team>.z` | `number` | `0` | - | Its start z (m). |
| `story.persona` | `string` or `object` | - | - | The player's premade pilot: an id in data/personas.json, or an entry written out here (same keys). |
| `story.persona.about` | `string` | - | - | A short description. |
| `story.persona.callsign` | `string` | - | - | Callsign. |
| `story.persona.full` | `string` | - | - | Full name. |
| `story.persona.look` | `string` | - | - | Pilot look id. |
| `story.persona.name` | `string` | - | - | Name on the HUD and roll. |
| `story.persona.rank` | `string` | - | - | Rank. |
| `story.persona.rank_posthumous` | `string` | - | - | Rank on the roll after death. |
| `story.persona.tsf` | `string` or `object` | - | - | The machine's livery: a name in story.liveries, or a livery object. |
| `story.place_names` | `object` | - | - | Names for zone villages on the tac map: {village id: NAME or [NAME, Japanese name]}. |
| `story.place_names.<village>` | `string` or `array<string>` | - | - | NAME, or [NAME, name_ja]. |
| `story.place_names.<village>[]` | `string` | - | - | A name (English, then Japanese). |
| `story.plan_labels` | `object` | - | - | Waypoint names on the HUD and tac map: {place: "NAME"}. |
| `story.plan_labels.<place>` | `string` | - | - | The label shown for that place's waypoint. |
| `story.player_fate` | `string` | `"KILLED IN ACTION"` | - | How the player's on-screen death is written ("": as they are). |
| `story.player_label` | `string` | `"0<slot>"` | - | The player's label on the roster (default 0 plus their slot number). |
| `story.player_loadout` | `string` | - | - | A loadout id (data/loadouts.json) put on the persona's machine. |
| `story.player_spot` | `array<number>` | `[0, 0]` | - | [x, z] offset of the player's start from the flight's start point (m). |
| `story.player_spot[]` | `number` | - | - | One element of player_spot (see that key). |
| `story.pod_lines` | `array<string>` | - | - | Line ids said from the escape pod. |
| `story.pod_lines[]` | `string` | - | - | A line id. |
| `story.pod_swap` | `object` | - | - | {line id: line id}: swaps while in the pod. |
| `story.pod_swap.<line_id>` | `string` | - | - | The line said instead. |
| `story.points` | `object` | - | - | Named places for this story: {name: place}. |
| `story.points.<place>` | `array<number>` or `string` | - | - | A named point: [x, z] m (or [x, y, z]), or another place name / "farm:x,z". |
| `story.points.<place>[]` | `number` | - | - | A coordinate (m). |
| `story.protect_until` | `string` | - | - | A beat id: the player can't die before it. |
| `story.queue_expire` | `number` | `0` | at least 0 | Queued lines older than this are dropped (s; 0 = never). |
| `story.radio_command` | `array<string>` | `[]` | - | Line ids that are the story's orders: never cut by a bark, never stale. |
| `story.radio_command[]` | `string` | - | - | A line id. |
| `story.radio_critical` | `array<string>` | `[]` | - | Line ids at the top tier (a death's scream and its reactions): never cut. |
| `story.radio_critical[]` | `string` | - | - | A line id. |
| `story.radio_extra` | `array<string>` | `[]` | - | Speakers off the flight allowed on the radio (HQ, CP...). |
| `story.radio_extra[]` | `string` | - | - | A speaker id. |
| `story.radio_keep` | `array<string>` | `[]` | - | Stock line ids still allowed in a story_radio beat. |
| `story.radio_keep[]` | `string` | - | - | A line id. |
| `story.radio_low` | `array<string>` | `[]` | - | Line ids at the low tier, under the plot. |
| `story.radio_low[]` | `string` | - | - | A line id. |
| `story.radio_tail` | `number` | `0.35` | at least 0 | Gap after each radio line (s). |
| `story.range_size` | `number` | - | at least 0 | Scale of the training range. |
| `story.react_burst` | `object` | - | - | {callsign: {scream, follow}}: what that wingman being hit hard sets off on the radio. |
| `story.react_burst.<callsign>` | `object` | - | - | One pilot's hit reactions. |
| `story.react_burst.<callsign>.follow` | `array<string>` | - | - | Line ids: the others' reactions after it. |
| `story.react_burst.<callsign>.follow[]` | `string` | - | - | A line id. |
| `story.react_burst.<callsign>.scream` | `array<string>` | - | - | Line ids: the death scream (one picked). |
| `story.react_burst.<callsign>.scream[]` | `string` | - | - | A line id. |
| `story.react_dead` | `object` | - | - | {callsign: {scream, follow}}: what that wingman's death sets off on the radio. |
| `story.react_dead.<callsign>` | `object` | - | - | One pilot's death reactions. |
| `story.react_dead.<callsign>.follow` | `array<string>` | - | - | Line ids: the others' reactions after it. |
| `story.react_dead.<callsign>.follow[]` | `string` | - | - | A line id. |
| `story.react_dead.<callsign>.scream` | `array<string>` | - | - | Line ids: the death scream (one picked). |
| `story.react_dead.<callsign>.scream[]` | `string` | - | - | A line id. |
| `story.reinforce` | `object` | - | - | Orbital divers: {from, wing: [{slot, cs, offset, flank, label, name, livery}]} called by the reinforce cue. |
| `story.reinforce.from` | `any` | - | - | Where the divers come in from. |
| `story.reinforce.wing` | `array<object>` | - | - | The divers. |
| `story.reinforce.wing[]` | `object` | - | - | One diver. |
| `story.reinforce.wing[].cs` | `any` | - | - | Callsign. |
| `story.reinforce.wing[].flank` | `any` | - | - | [x, y, z] flank spot. |
| `story.reinforce.wing[].label` | `any` | - | - | HUD label. |
| `story.reinforce.wing[].livery` | `any` | - | - | AI livery slot (default 1). |
| `story.reinforce.wing[].name` | `any` | - | - | Name. |
| `story.reinforce.wing[].offset` | `any` | - | - | [x, y, z] slot on the lead. |
| `story.reinforce.wing[].slot` | `any` | - | - | Roster slot. |
| `story.sat_fix` | `object` | - | - | Sortie: a satellite fix {at, line}: the plan is armed only once it's in. |
| `story.sat_fix.at` | `any` | - | - | Where the fix is. |
| `story.sat_fix.line` | `string` | - | - | Line when it's in. |
| `story.sea` | `object` | - | - | Sortie: the sea of BETA bands down the valley {bands, near, far, width, env_r, env_share, env_ring, env_k}. |
| `story.second_leader` | `int` | `1` | 1 to 8 | Roster slot whose leader calls are preloaded as the second leader (the one who takes over). |
| `story.sim_bout` | `object` | - | - | The simulator bout (two teams in the sim). |
| `story.sim_bout.at` | `array<number>` | - | - | [x, z] (m). |
| `story.sim_bout.at[]` | `number` | - | - | A coordinate (m). |
| `story.sim_bout.duration` | `number` | `210` | at least 0 | Seconds. |
| `story.sim_bout.me_role` | `string` | `"shield"` | - | The player's role. |
| `story.sim_bout.names` | `object` | - | - | {callsign: name} shown. |
| `story.sim_bout.names.<callsign>` | `string` | - | - | A name. |
| `story.sim_bout.round` | `int` | `1` | at least 1 | Which round. |
| `story.sim_bout.teams` | `object` | - | - | {A, B}: the teams. |
| `story.sim_bout.teams.<team>` | `object` | - | - | One team. |
| `story.sim_bout.teams.<team>.colour` | `string` | - | - | Colour. |
| `story.sim_bout.teams.<team>.cols` | `any` | - | - | Formation columns. |
| `story.sim_bout.teams.<team>.cols[]` | `int` | - | - | One element of cols (see that key). |
| `story.sim_bout.teams.<team>.edge` | `any` | - | - | Its start edge. |
| `story.sim_bout.teams.<team>.members` | `array<string>` | - | - | Callsigns. |
| `story.sim_bout.teams.<team>.members[]` | `string` | - | - | A flight callsign (S1-S8, ME, KU, 01-03, C5-C8...: the story's flight[].cs). |
| `story.sim_bout.teams.<team>.name` | `string` | - | - | Name. |
| `story.sortie` | `bool` | `false` | - | Set by the sortie compiler: the story is a modular sortie (StorySortie, the director, tsf_fight...). Not for hand-written stories. |
| `story.sortie_park` | `object` | - | - | Sortie: {slot: [x, z]} parking spots by roster slot. |
| `story.sortie_park.<slot>` | `array<number>` | - | - | [x, z] (m). |
| `story.sortie_park.<slot>[]` | `number` | - | - | A coordinate (m). |
| `story.start` | `string` or `array<number>` | `"base"` | - | Where the flight starts. A place: [x, z] m, a story point name, a zone place name, "farm:x,z", "@waypoint" / "@front", or a sortie placeholder (role:..., @next...). |
| `story.start[]` | `number` | - | - | A coordinate (m). |
| `story.start_heading` | `string` or `array<number>` | - | - | A place the flight faces at the start (default: the start itself, i.e. north). |
| `story.start_heading[]` | `number` | - | - | A coordinate (m). |
| `story.status_objective` | `string` | - | - | The objective text the debrief's status panel shows for this story. |
| `story.strain_marks` | `bool` | `true` | - | Mark confirmed Heavy Laser-class / Fort-class on the maps. |
| `story.success_endings` | `array<string>` | `[]` | - | Ending ids that count as a success (empty: any ending); dying fails unless none_return. |
| `story.success_endings[]` | `string` | - | - | An ending id. |
| `story.title` | `string` | `"STORY"` | - | Shown on the HUD as "`<title>` - OBJECTIVE". |
| `story.tsf_fight` | `object` | - | - | Sortie: a fight with hostile TSFs (TsfFight). Compiled; its pieces set the rest. |
| `story.tsf_fight.agl` | `number` | - | - | Height (m). |
| `story.tsf_fight.at` | `any` | - | - | Where they are. |
| `story.tsf_fight.auto_engage` | `bool` | `true` | - | They engage on sight. |
| `story.tsf_fight.break` | `bool` | `true` | - | They scatter at half down or their leader down. |
| `story.tsf_fight.classes` | `array<string>` | - | - | Their skill classes. |
| `story.tsf_fight.classes[]` | `string` | - | - | A class (VETERAN...). |
| `story.tsf_fight.count` | `int` | - | - | How many. |
| `story.tsf_fight.engage_r` | `number` | - | - | Engage range (m). |
| `story.tsf_fight.escape_at_end` | `bool` | `false` | - | Survivors escape at the end. |
| `story.tsf_fight.face` | `any` | - | - | Facing. |
| `story.tsf_fight.flee` | `any` | - | - | Where they flee. |
| `story.tsf_fight.go_r` | `number` | - | - | Go radius (m). |
| `story.tsf_fight.groups` | `array<object>` | - | - | Several groups, each on its own (MISSION BUILDER's enemy TSFs): [{id, at, count, class, face, orders, route, runs, reserve}]. With it, the keys beside it are defaults for all of them. |
| `story.tsf_fight.off` | `any` | - | - | Offset. |
| `story.tsf_fight.parked` | `bool` | - | - | Parked at the start. |
| `story.tsf_fight.route` | `any` | - | - | Their route. |
| `story.tsf_fight.speed` | `number` | - | - | Their speed (m/s). |
| `story.tsf_fight.style` | `string` | - | - | Fight style. |
| `story.win_beat` | `string` | - | - | The beat ["win"] goes to. |
| `story.zoom_who` | `string` | - | - | Who the zoom feed's tag says slaved the optics (default: the flight's lead). |
| `story.beats[].cues[][]` | `any` | - | - | One position of a cue: [0] time (s), [1] kind, [2] on: the kind's arguments (numbers, names, points, lists or objects). |
| `story.beats[].cues[][][]` | `any` | - | - | An item of a list argument: a point's coordinate, a name, a point [x, z], or (heavy_raise) one Heavy Laser-class. |
| `story.beats[].cues[][][][]` | `number` | - | - | A coordinate (m). |
| `story.carrier_start.deck[][]` | `any` | - | - | One position of the cue: [0] clock time (s), [1] kind, [2] on: its arguments. |
| `story.carrier_start.deck[][][]` | `any` | - | - | An item of a list argument. |
| `story.beats[].cues[][][].x` | `number` | `0` | - | heavy_raise: its world x (m). |
| `story.beats[].cues[][][].z` | `number` | `0` | - | heavy_raise: its world z (m). |
| `story.beats[].cues[][][].first` | `number` | `2` | - | heavy_raise: seconds to its first charge. |
| `story.beats[].cues[][][].fort` | `array<number>` | - | - | heavy_raise: [x, z] of a Fort-class guarding it (none: no guard). |
| `story.beats[].cues[][][].fort[]` | `number` | - | - | A coordinate (m). |
| `story.beats[].cues[][][].fort_wake` | `number` | `1200` | - | heavy_raise: the guard wakes when a pilot is this close (m; 0 awake). |
| `story.beats[].cues[][][].wall` | `bool` | `false` | - | heavy_raise: this Heavy Laser-class goes for THE SEAWALL's wall before A-10s and ships. |
| `story.beats[].cues[][][].rise` | `number` | `0` | - | heavy_raise: seconds it takes to come up out of the water (0: there at once). |
| `allies_showcase` | `object` | - | - | The allies test scene's script (dev missions only). |
| `allies_showcase.player` | `array<number>` | - | - | The player's spot [x, z, yaw deg]. |
| `allies_showcase.player[]` | `number` | - | - | x, z (m) or yaw (deg). |
| `allies_showcase.waves` | `array<object>` | - | - | Formations rolled in. |
| `allies_showcase.waves[]` | `object` | - | - | One wave. |
| `allies_showcase.waves[].formation` | `int` | - | - | Formation index. |
| `allies_showcase.waves[].to` | `array<number>` or `string` | - | - | Where it goes. |
| `allies_showcase.waves[].to[]` | `number` | - | - | A coordinate (m). |
| `allies_showcase.waves[].speed` | `number` | - | - | Its speed (m/s; default 12). |
| `allies_showcase.waves[].at` | `number` | - | - | Seconds in. |
| `allies_showcase.orders` | `array<object>` | - | - | Orders given on time. |
| `allies_showcase.orders[]` | `object` | - | - | One order. |
| `allies_showcase.orders[].at` | `number` | - | - | Seconds in. |
| `allies_showcase.orders[].group` | `string` | - | - | The group's name. |
| `allies_showcase.orders[].order` | `string` | - | - | The order (default hold). |
| `allies_showcase.orders[].target` | `array<number>` or `string` | - | - | Its target place. |
| `allies_showcase.orders[].target[]` | `number` | - | - | A coordinate (m). |
| `allies_showcase.tour` | `array<object>` | - | - | Scripted camera shots (--allycam=tour). |
| `allies_showcase.tour[]` | `object` | - | - | One shot. |
| `allies_showcase.tour[].t` | `number` | - | - | Seconds it holds. |
| `allies_showcase.tour[].kind` | `string` | - | - | chase (a vehicle), fixed (a world spot) or sky (default chase). |
| `allies_showcase.tour[].name` | `string` | - | - | The shot's name. |
| `allies_showcase.tour[].unit` | `string` | - | - | chase: "type:n" (default mbt). |
| `allies_showcase.tour[].off` | `array<number>` | - | - | chase: offset in the vehicle's frame. |
| `allies_showcase.tour[].off[]` | `number` | - | - | m. |
| `allies_showcase.tour[].look` | `array<number>` | - | - | chase: the look point in its frame. |
| `allies_showcase.tour[].look[]` | `number` | - | - | m. |
| `allies_showcase.tour[].from` | `array<number>` | - | - | fixed: the camera [x, y over the ground, z]. |
| `allies_showcase.tour[].from[]` | `number` | - | - | m. |
| `allies_showcase.tour[].at` | `array<number>` | - | - | fixed: the look point [x, y, z]. |
| `allies_showcase.tour[].at[]` | `number` | - | - | m. |
| `allies_showcase.tour[].fov` | `number` | - | - | Field of view (deg; default 62). |
| `allies_showcase.tour[].ahead` | `number` | - | - | sky: ahead of the line (m; default 420). |
| `allies_showcase.tour[].back` | `number` | - | - | sky: behind (m; default 230). |
| `allies_showcase.tour[].height` | `number` | - | - | sky: height (m; default 150). |
| `resupply.convoy` | `object` | - | - | A supply convoy driving up to a frame behind the line. |
| `resupply.convoy.ai_max_flight` | `int` | `0` | at least 0 | Most AI wingmen rearming at once (0: no limit). |
| `resupply.convoy.ai_reach` | `number` | `2500.0` | at least 0 | AI wingmen further than this don't come to rearm (m). |
| `resupply.convoy.allies` | `array<string>` | - | - | Allied groups escorting it. |
| `resupply.convoy.allies_stop` | `bool` | `false` | - | The escorts stop with the trucks. |
| `resupply.convoy.ambush` | `object` | - | - | BETA sprung on the trucks (rolled per sortie: odds by grade). |
| `resupply.convoy.ambush.ahead` | `number` | `260.0` | at least 0 | How far ahead of the trucks it strikes (m). |
| `resupply.convoy.ambush.at` | `number` | `0.4` | 0 to 1 | Share of the road driven when it's sprung (the roll rewrites it). |
| `resupply.convoy.ambush.group` | `string` | - | - | The formation group that ambushes. |
| `resupply.convoy.ambush.speed` | `number` | `17.0` | at least 0 | Its charge speed (m/s). |
| `resupply.convoy.bays` | `int` | `2` | 1 to 4 | Rearming bays on the frame. |
| `resupply.convoy.clear` | `number` | `0` | - | Ground cleared round the frame (m). |
| `resupply.convoy.frame` | `string` or `array<number>` | - | - | Where the supply frame stands: A place: [x, z] in metres, or "`role:<path>`" (the zone's role table), a story point name, or a placeholder (@prev_exit ...). |
| `resupply.convoy.later` | `bool` | `false` | - | The convoy comes later, not at the start. |
| `resupply.convoy.other_wing` | `bool` | `false` | - | The other flight may rearm here too. |
| `resupply.convoy.park` | `string` or `array` | - | - | Where the trucks park. |
| `resupply.convoy.rigs` | `bool` | `false` | - | Rearming rigs instead of a frame. |
| `resupply.convoy.route` | `string` or `array` | - | - | The road the trucks drive (places). |
| `resupply.convoy.speed` | `number` | `14.0` | at least 0 | Convoy speed (m/s). |
| `resupply.convoy.stock_k` | `number` | `1.0` | at least 0 | Multiplies what each truck carries. |
| `resupply.convoy.trucks` | `array<string>` | `["frame", "ammo", "fuel"]` | - | The trucks in order (frame, rig, ammo, fuel). |
| `resupply.convoy.trucks[]` | `string` | - | one of `frame`, `rig`, `ammo`, `fuel` | One truck. |
| `resupply.convoy.yaw` | `string` or `number` | `0` | - | The frame's facing (deg) or a role giving it. |
| `resupply.drop` | `object` | - | - | A supply drop fired by the guns (canisters on chutes). |
| `resupply.drop._<comment>` | `any` | - | - | A comment: not read. |
| `resupply.drop.battery` | `string` or `array<number>` | - | - | The guns that fire it: A place: [x, z] in metres, or "`role:<path>`" (the zone's role table), a story point name, or a placeholder (@prev_exit ...). |
| `resupply.drop.chute_agl` | `number` | - | at least 0 | Height the chute opens (m). |
| `resupply.drop.clear` | `string` | - | - | The group that must be dead before the drop is fired. |
| `resupply.drop.delay` | `number` | `35.0` | at least 0 | Seconds from the call to the drop. |
| `resupply.drop.fail` | `number` | `0.06` | 0 to 1 | Chance a canister's chute fails. |
| `resupply.drop.max_hold` | `number` | `120.0` | at least 0 | Longest wait for that group (s). |
| `resupply.drop.pack` | `string` | - | - | What the canisters carry. |
| `resupply.drop.quiet` | `bool` | `false` | - | No radio calls for the drop. |
| `resupply.drop.rounds` | `int` | `3` | at least 1 | Canisters fired. |
| `resupply.drop.sigma` | `number` | `60.0` | at least 0 | Scatter of the canisters (m). |
| `resupply.drop.team` | `object` | - | - | A ground team that collects the canisters. |
| `resupply.drop.team.back` | `string` | `"st_sj_01_hold"` | - | Radio line when the team is back. |
| `resupply.drop.team.call` | `string` | `"st_rs_01_team"` | - | Radio line when the team goes. |
| `resupply.drop.torn` | `number` | `0.1` | 0 to 1 | Chance a chute tears. |
| `resupply.drop.wild` | `number` | `0.18` | 0 to 1 | Chance a canister lands wide. |
| `resupply.quiet` | `bool` | `false` | - | No supply radio calls. |
| `resupply.request` | `object` | - | - | The flight may call for its own drop (same keys as drop). |
| `resupply.request._<comment>` | `any` | - | - | A comment: not read. |
| `resupply.request.battery` | `string` or `array<number>` | - | - | The guns that fire it. |
| `resupply.request.chute_agl` | `number` | - | at least 0 | Height the chute opens (m). |
| `resupply.request.cp_answer` | `bool` | - | - | CP answers the request on the radio. |
| `resupply.request.delay` | `number` | `35.0` | at least 0 | Seconds from the call to the drop. |
| `resupply.request.fail` | `number` | `0.06` | 0 to 1 | Chance a chute fails. |
| `resupply.request.max` | `int` | `1` | at least 0 | Requests allowed a sortie. |
| `resupply.request.min_t` | `number` | `0` | at least 0 | Seconds into the mission before a request is allowed. |
| `resupply.request.pack` | `string` | - | - | What the canisters carry. |
| `resupply.request.rounds` | `int` | `3` | at least 1 | Canisters fired. |
| `resupply.request.sigma` | `number` | `60.0` | at least 0 | Scatter (m). |
| `resupply.request.torn` | `number` | `0.1` | 0 to 1 | Chance a chute tears. |
| `resupply.request.wild` | `number` | `0.18` | 0 to 1 | Chance a canister lands wide. |
| `resupply.convoy.allies[]` | `string` | - | - | A group name. |
| `resupply.convoy.frame[]` | `number` | - | - | A coordinate (m). |
| `resupply.convoy.park[]` | `array<number>` or `string` | - | - | A place. |
| `resupply.convoy.park[][]` | `number` | - | - | A coordinate (m). |
| `resupply.convoy.route[]` | `array<number>` or `string` | - | - | A place on the road. |
| `resupply.convoy.route[][]` | `number` | - | - | A coordinate (m). |
| `resupply.drop.battery[]` | `number` | - | - | A coordinate (m). |
| `resupply.request.battery[]` | `number` | - | - | A coordinate (m). |

<a id="sorties-piece"></a>

### Sortie pieces (stage variants): `data/sorties/<type>/<stage>_<variant>.json`

- **Path:** `data/sorties/<type>/<stage>_<variant>.json`
- **Status:** content
- **Patchable:** yes
- **Multiplayer key:** yes
- **New files:** yes
- **Read by:** `scripts/sortie_gen.gd:pack`, `scripts/sortie_gen.gd:roll`, `scripts/sortie_gen.gd:compile`, `scripts/sortie_gen.gd:with_picks`, `scripts/sortie_gen.gd:check`, `scripts/other_wing.gd:compile_into`, `scripts/custom_missions/variant.gd:capabilities`

One variant of one stage of a sortie type: the beats, places, BETA, allies, briefing and facts it adds when the roll picks it. A type rolls one piece per stage; a piece missing from a type falls back to its base type's.

Notes:

- beats[] items use the story beat language (see missions-story); only the sortie-only beat keys are listed here.
- Placeholders the compile resolves in a piece (beats, points, places): "@next" (the next stage's entry beat), "@`stage:<id>`" (that stage's entry beat), "@prev_exit" (where the previous stage's piece ended: its exit.at), "@next_to|`<fallback>`" (where the next stage's entry beat first sends the lead), "`role:<path>`" (the zone's role table: start.this, rtb.this.out/back/first, front.*, `push.<route>.<n>`, nest.c / reserve / g0-3 / c0-7 / h0-7 / search / sector / straggler / deep / approach / aim / sweep, `rel.<name>`, `town.<path>`, `battery.<name>`, resupply.*, exit.*, city.*; a role naming a list is spliced into the list it sits in), {name} labels in text (the role table's names, the nest's, the town's), and a plain string that is a role table or nest alias. "@waypoint" and "@front" are the story's own (resolved in flight).
- A new piece only flies if the type's stages[].variants lists its variant id (patch the sortie.json with it).
- Beat ids must be unique across the whole sortie; the first beat of a piece is its stage's entry.
- briefing / formations / allies use the mission languages (briefing step, formation, allies group): only the keys the game's files use are listed under them.

Example:

```json
{
  "threat": 2,
  "weight": {
    "all": 1,
    "brutal": 2
  },
  "facts": [
    {
      "en": "LASER-CLASS CONFIRMED AT THE NEST",
      "when": "brief"
    }
  ]
}
```

| Key | Type | Default | Range | Meaning |
|---|---|---|---|---|
| `_<comment>` | `any` | - | - | A comment: not read. |
| `about` | `string` | - | - | Not read by the game (a note / leftover). |
| `aim` | `string` | `"exact"` | one of `exact`, `search`, `sector` | How well the nest's place is known (role nest.aim; the fire plan's aim). |
| `allies` | `array<object>` | - | - | Allied groups this piece adds. |
| `allies[]` | `object` | - | - | One allied group (tanks, guns, aircraft...). |
| `allies[].at` | `string` or `array<number>` | - | - | Where it stands: A place: [x, z] in metres, or "`role:<path>`" (the zone's role table), a story point name, or a placeholder (@prev_exit ...). |
| `allies[].count` | `int` | `1` | at least 1 | How many units. |
| `allies[].face` | `number` or `string` | `0` | - | Facing in degrees (0 = north; at a front that faces elsewhere the front's yaw is added). |
| `allies[].name` | `string` | - | - | The group's name: cues give it orders by it. |
| `allies[].offset` | `array<number>` | - | - | [x, z] offset in its facing frame (m). |
| `allies[].offset[]` | `number` | - | - | Offset (m). |
| `allies[].orders` | `string` | - | one of `hold`, `advance`, `retreat`, `fire_at`, `patrol` | Its first orders. |
| `allies[].spacing` | `number` | - | at least 0 | Gap between units (m). |
| `allies[].type` | `string` | required | - | Unit type, a key of data/allies.json (mbt, ifv, a10, bus ...). |
| `beats` | `array<object>` | - | - | The stage's story beats, in order (the first is the stage's entry). |
| `beats[]` | `object` | - | - | One beat: the story beat language (see missions-story), placeholders resolved at compile. |
| `beats[].<key>` | `any` | - | - | Any story beat key (see missions-story); "@next", "@`stage:<id>`", "@prev_exit" and "role:" placeholders allowed in it. |
| `beats[].allies_note` | `array` | - | - | Sortie-only: [group, place, "NAME"]: how far off they are on the objective panel. |
| `beats[].awake` | `array<string>` | - | - | Sortie-only: groups counted as awake in this beat (the chatter's state). |
| `beats[].merge` | `string` or `array<string>` | - | - | Sortie-only: tags whose pieces' "merge" cues this beat takes. |
| `beats[].stage` | `id` | - | - | Set by the compile to the piece's stage (don't write it). |
| `briefing` | `array<object>` | - | - | This piece's briefing steps (a type's pack_briefing can replace them). |
| `briefing[]` | `object` | - | - | One briefing step: a voiced line with what it draws on the map. |
| `briefing[]._<comment>` | `any` | - | - | A comment: not read. |
| `briefing[].cam` | `object` or `array` | - | - | Camera: [place, span m], [x, z, span m] or {fit, pad}. |
| `briefing[].cam.fit` | `array` | - | - | Places the camera frames together. |
| `briefing[].cam.fit[]` | `string` or `array<number>` | - | - | A place: [x, z] in metres, or "`role:<path>`" (the zone's role table), a story point name, or a placeholder (@prev_exit ...). |
| `briefing[].cam.pad` | `number` | - | at least 0 | Margin round the framed places (m). |
| `briefing[].cam[]` | `any` | - | - | A camera list item: a place or a span in metres. |
| `briefing[].cam[][]` | `number` | - | - | A coordinate of a camera place. |
| `briefing[].chip` | `int` | - | at least 0 | Index into the mission's "steps" chips that lights with this step. |
| `briefing[].do` | `array<object>` | - | - | Map elements drawn from this step on. |
| `briefing[].do[]` | `object` | - | - | One map element; "t" picks the kind. |
| `briefing[].do[].at` | `string` or `array<number>` | - | - | A place: [x, z] in metres, or "`role:<path>`" (the zone's role table), a story point name, or a placeholder (@prev_exit ...). (mark, note, area, ally, objective, laser, beta) |
| `briefing[].do[].at[]` | `number` | - | - | A coordinate (m). |
| `briefing[].do[].col` | `string` | - | one of `amber`, `cyan`, `red`, `laser`, `ally`, `green`, `white` | Colour. |
| `briefing[].do[].dashed` | `bool` | `false` | - | kind route: a dashed line. |
| `briefing[].do[].delay` | `number` | `0` | at least 0 | Seconds into the step before it draws. |
| `briefing[].do[].dx` | `number` | - | - | kind note: label nudge across (px). |
| `briefing[].do[].dy` | `number` | - | - | kind note: label nudge down (px). |
| `briefing[].do[].flight` | `int` | - | at least 0 | kind route: moving pips along it (a flight of n). |
| `briefing[].do[].from` | `string` or `array<number>` or `object` | - | - | kind advance / bombers: where the arrow starts (a place, or {p, dx, dz}). |
| `briefing[].do[].id` | `string` | - | - | The element's id (for "clear"). |
| `briefing[].do[].keep` | `bool` | `false` | - | Stays bright on later steps. |
| `briefing[].do[].kind` | `string` | - | - | kind mark: cp, base, lz, rally or x; kind ally: flight or armour. |
| `briefing[].do[].label` | `string` | - | - | The element's label ({front_name} and other names are filled in). |
| `briefing[].do[].label_at` | `int` | - | at least 0 | kind route: the route point the label sits at. |
| `briefing[].do[].pts` | `string` or `array` | - | - | kind route: the route's places in order (a "role:" list splices in). |
| `briefing[].do[].pts[]` | `string` or `array<number>` | - | - | A place: [x, z] in metres, or "`role:<path>`" (the zone's role table), a story point name, or a placeholder (@prev_exit ...). |
| `briefing[].do[].pts[][]` | `number` | - | - | A coordinate (m). |
| `briefing[].do[].r` | `number` | - | at least 0 | kind area / objective: radius (m). |
| `briefing[].do[].rx` | `number` | - | at least 0 | kind beta: half width of the drawn herd (m). |
| `briefing[].do[].rz` | `number` | - | at least 0 | kind beta: half depth of the drawn herd (m). |
| `briefing[].do[].secs` | `number` | - | at least 0 | Seconds it takes to animate in. |
| `briefing[].do[].t` | `string` | required | one of `route`, `mark`, `beta`, `advance`, `laser`, `ally`, `objective`, `note`, `area`, `bombers`, `clear`, `horde`, `est`, `sat`, `hunt_breaches`, `hunt_targets`, `hunt_sectors` | The element's kind (hunt_*: a SEARCH AND DESTROY sortie's own marks, filled in by the compile). |
| `briefing[].do[].text` | `string` | - | - | kind note: its text. |
| `briefing[].do[].to` | `string` or `array<number>` | - | - | kind advance / bombers / beta / horde / sat: where it heads. |
| `briefing[].en` | `string` | - | - | Subtitle text in English when the step has no recorded line. |
| `briefing[].focus` | `object` | - | - | Not read by the game (a note / leftover). |
| `briefing[].focus.pad` | `number` | - | - | Not read by the game (a note / leftover). |
| `briefing[].focus.pts` | `array` | - | - | Not read by the game (a note / leftover). |
| `briefing[].focus.pts[]` | `string` | - | - | Not read by the game (a note / leftover). |
| `briefing[].ja` | `string` | - | - | Subtitle text in Japanese when the step has no recorded line. |
| `briefing[].line` | `string` | - | - | The voiced line's id in data/briefing_lines.json (a roll picks its _v2 / _v3 takes at random). |
| `briefing[].params` | `array<string>` | - | - | Mission "params" rows (by key) revealed and lit with this step. |
| `briefing[].params[]` | `string` | - | - | One params row key. |
| `briefing[].secs` | `number` | - | at least 0 | Least seconds on screen (default: the voice's length or a reading time). |
| `briefing[].title` | `string` | - | - | The step's caption on the map. |
| `briefing_mute` | `array<string>` | - | - | Line ids of the type's briefing left unspoken with this piece. |
| `briefing_mute[]` | `string` | - | - | A briefing line id. |
| `carpet_sweep` | `array<string>` | - | - | Its groups the bombers' carpet also sweeps. |
| `carpet_sweep[]` | `string` | - | - | A formation group. |
| `defences` | `object` | - | - | Trench lines and gun positions (merged onto the type's). |
| `defences.positions` | `array<object>` | - | - | Single positions. |
| `defences.positions[]` | `object` | - | - | One position. |
| `defences.positions[].at` | `string` or `array<number>` | - | - | A place: [x, z] in metres, or "`role:<path>`" (the zone's role table), a story point name, or a placeholder (@prev_exit ...). |
| `defences.positions[].at[]` | `number` | - | - | A coordinate (m). |
| `defences.positions[].facing` | `number` | - | - | Facing in degrees (0 = north, 90 = east). |
| `defences.positions[].front` | `string` or `array<number>` | - | - | [dx, dz] toward the enemy (or a role giving it). |
| `defences.positions[].front[]` | `number` | - | - | Direction part. |
| `defences.positions[].prefab` | `string` | - | - | Kind: hmg, autocannon, heavy, mortar, rockets, bunker, pillbox, command, ammo, strongpoint, mortar_battery, heavy_battery. |
| `else` | `id` | - | - | The variant flown instead when "needs" isn't met. |
| `entry` | `object` | - | - | How the stage is entered (the validator's check only). |
| `entry.mode` | `string` | `"any"` | one of `any`, `noe`, `ground` | Must match the previous stage's exit mode. |
| `evac` | `object` | - | - | Over the type's evacuation (lists add up). |
| `evac.axes` | `string` or `object` | - | - | The ways the BETA come in (usually "role:town.axes": {axis: {to, from, name, side}}). |
| `evac.breakdown` | `string` or `array<number>` | - | - | Where a bus breaks down (default: the centre). |
| `evac.breakdown_s` | `number` | `70.0` | at least 0 | Seconds a breakdown blocks the road. |
| `evac.bridge` | `string` or `array<number>` | - | - | The bridge on the way out (default: the centre). |
| `evac.bus_cap` | `int` | `60` | at least 1 | People per bus. |
| `evac.by` | `string` | `""` | one of ``, `sea` | "sea": the people leave by ship from the port, not by road. |
| `evac.c` | `string` or `array<number>` | - | - | The town's centre: A place: [x, z] in metres, or "`role:<path>`" (the zone's role table), a story point name, or a placeholder (@prev_exit ...). |
| `evac.civilians` | `int` | `1500` | at least 0 | People to get out (the grade's civ_k multiplies it). |
| `evac.convoys_max` | `int` | `16` | at least 0 | Most convoys sent. |
| `evac.districts` | `string` or `array` | - | - | The town's districts (usually "role:town.districts"). |
| `evac.duration` | `number` | `450.0` | at least 0 | Seconds the evacuation is planned to take (the grade's time_k multiplies it). |
| `evac.exit` | `string` or `array<number>` | - | - | Where the buses leave the town: A place: [x, z] in metres, or "`role:<path>`" (the zone's role table), a story point name, or a placeholder (@prev_exit ...). |
| `evac.fig_budget` | `int` | `760` | at least 0 | Most civilian figures drawn at once. |
| `evac.grade_knobs` | `object` | - | - | The town's own knobs per grade, over the grade's "evac" knobs. |
| `evac.grade_knobs.<grade>` | `object` | - | one of `D`, `C`, `B`, `A`, `S` | Knobs at that grade (keys as a grade's "evac"). |
| `evac.grade_knobs.<grade>.board_k` | `number` | `1.0` | at least 0 | Boarding time multiplier. |
| `evac.grade_knobs.<grade>.release_k` | `number` | `0.6` | at least 0 | How fast waiting people are released to board. |
| `evac.grade_knobs.<grade>.waiting0` | `number` | - | 0 to 1 | Share already waiting at the start. |
| `evac.grade_knobs.<grade>.walk_k` | `number` | `1.0` | at least 0 | Walking time multiplier. |
| `evac.hold` | `string` or `array<number>` | - | - | Where the flight holds over the town (default: the centre). |
| `evac.lot` | `string` or `array<number>` | - | - | The bus park (default: the centre). |
| `evac.mix` | `array<string>` | `["bus", "bus", "evac_truck"]` | - | Vehicle types the convoys are drawn from. |
| `evac.mix[]` | `string` | - | - | An allies.json vehicle type. |
| `evac.muster` | `string` or `array<number>` | - | - | Where the people gather to board (default: the centre). |
| `evac.name` | `string` | `"THE TOWN"` | - | The town's name. |
| `evac.name_ja` | `string` | - | - | The town's name in Japanese. |
| `evac.plain` | `bool` | `false` | - | No ammo truck or town extras (a plain town). |
| `evac.port` | `string` or `object` | - | - | The port: {berths, sail} (usually "role:town.port"). |
| `evac.r` | `string` or `number` | `380.0` | - | The town's radius (m) or a role giving it. |
| `evac.routes` | `string` or `object` | - | - | The roads out (usually "role:town.routes"). |
| `evac.sea_in_d` | `number` | - | at least 0 | How far out to sea the ships come in from (m). |
| `evac.shelter_out_s` | `number` | - | - | Seconds before people come out of the shelters. |
| `evac.shelter_run` | `number` | - | - | Shelter run speed (m/s). |
| `evac.shelters` | `bool` | `false` | - | People run for shelters when the BETA get in. |
| `evac.ship_cap` | `int` | `400` | at least 0 | People per ship. |
| `evac.ships` | `int` | `0` | at least 0 | Ships at the port (3 when the evacuation goes by sea). |
| `evac.siren` | `string` | `"evac_siren"` | - | The siren sound id. |
| `evac.spare_buses` | `int` | `0` | at least 0 | Extra buses waiting. |
| `evac.stops` | `bool` | `false` | - | Buses pick people up at stops round the town (scripts/evac_stops.gd). |
| `evac.traffic` | `object` | - | - | Civilian cars on the roads (scripts/civ_traffic.gd). |
| `evac.traffic.cap` | `int` | `16` | at least 0 | Most cars at once. |
| `evac.traffic.kinds` | `array<string>` | - | - | Car types. |
| `evac.traffic.kinds[]` | `string` | - | - | An allies.json vehicle type. |
| `evac.traffic.roadblock` | `string` | `""` | - | A roadblock the cars stop at. |
| `evac.traffic.route` | `array` | - | - | The road the cars drive ([x, z] points). |
| `evac.traffic.route[]` | `array<number>` | - | - | A road point. |
| `evac.traffic.route[][]` | `number` | - | - | A coordinate (m). |
| `evac.traffic.wake_r` | `number` | `450.0` | at least 0 | Cars move once a pilot is this near (m). |
| `evac.trapped` | `string` or `array<number>` | - | - | Where people get trapped (default: the centre). |
| `evac.truck_cap` | `int` | `40` | at least 1 | People per truck. |
| `evac.voices` | `string` | - | - | Path of the town's voices file (res://data/town_voices.json). |
| `evac.waiting0` | `number` | `0.2` | 0 to 1 | Share of the people already waiting at the start (a grade knob wins). |
| `excludes` | `array<string>` | - | - | Picks this one rules out for later stages. |
| `excludes[]` | `string` | - | - | "`<stage>``:<variant>`". |
| `exit` | `object` | - | - | Where and how the stage ends. |
| `exit.at` | `string` or `array<number>` | - | - | Where the stage ends (the next piece's "@prev_exit"): A place: [x, z] in metres, or "`role:<path>`" (the zone's role table), a story point name, or a placeholder (@prev_exit ...). |
| `exit.at[]` | `number` | - | - | A coordinate (m). |
| `exit.mode` | `string` | `"any"` | one of `any`, `noe`, `ground` | How the flight leaves (the validator's check only). |
| `facts` | `array<object>` | - | - | Facts this piece adds (the briefing's FACTS list). |
| `facts[]` | `object` | - | - | One fact. |
| `facts[].en` | `string` | required | - | The fact in English ({names} filled in). |
| `facts[].ja` | `string` | - | - | The fact in Japanese. |
| `facts[].when` | `string` | - | - | "brief" (told in the briefing) or "`beat:<id>`" (revealed as that beat begins). |
| `fire` | `object` | - | - | The arty pick's fire mission, timed to the flight's run in (the story's fire_plan). |
| `fire._<comment>` | `any` | - | - | A comment: not read. |
| `fire.aim_at` | `string` or `array<number>` | - | - | Where the shells land. |
| `fire.approach` | `string` or `array<number>` | - | - | The place whose ETA times the shells. |
| `fire.arm` | `array<string>` | `["push", "find"]` | - | Stages during which the ETA watch is armed. |
| `fire.arm[]` | `id` | - | - | A stage id. |
| `fire.battery` | `string` or `array<number>` | - | - | Where the guns are. |
| `fire.cues` | `array` | `[]` | - | Cues fired with the mission (s after the call). |
| `fire.cues[]` | `array` | - | - | A story cue. |
| `fire.cues[][]` | `number` or `string` | - | - | Its time, name or an argument. |
| `fire.lead` | `number` | `6.0` | at least 0 | Shells land this long before the flight gets there (s). |
| `formations` | `array<object>` | - | - | BETA formations this piece adds. |
| `formations[]` | `object` | - | - | One BETA formation (a herd). |
| `formations[].asleep` | `bool` | `false` | - | Hidden and not simulated until a cue wakes its group. |
| `formations[].assault` | `bool` | `false` | - | Driven at the defence line instead of halting out of reach. |
| `formations[].assault_speed` | `number` | `9.0` | at least 0 | Speed of the assault (m/s; the grade's assault knob multiplies it). |
| `formations[].at` | `string` or `array<number>` | required | - | Where it stands: A place: [x, z] in metres, or "`role:<path>`" (the zone's role table), a story point name, or a placeholder (@prev_exit ...). |
| `formations[].at[]` | `number` | - | - | A coordinate (m). |
| `formations[].count` | `int` | - | at least 1 | How many BETA (the grade's knobs multiply it). |
| `formations[].drift` | `number` | - | - | How fast the herd wanders while idle (m/s). |
| `formations[].group` | `string` | - | - | Its group name: cues wake / send a group; the formations of one group wake together. |
| `formations[].laser_spread` | `number` | `70.0` | at least 0 | How far apart its Laser-class stand (m). |
| `formations[].classes` | `object` | - | - | A mod's own BETA classes (data/beta_kinds.json "classes") in it. |
| `formations[].classes.<class>` | `number` | - | 0 to 1 | That class's share of its BETA of the class it's based on. |
| `formations[].lasers` | `int` | - | at least 0 | Laser-class in the herd. |
| `formations[].lurk` | `bool` | `false` | - | Asleep and off every sensor until let out (unlurk). |
| `formations[].mix` | `object` | - | - | Share of each kind (fractions; the rest stays Tank-class). |
| `formations[].mix.destroyer` | `number` | - | 0 to 1 | Share of Destroyer-class (the Destroyer budget caps it per wave). |
| `formations[].mix.grappler` | `number` | - | 0 to 1 | Share of Grappler-class. |
| `formations[].mix.tank` | `number` | - | 0 to 1 | Share of Tank-class. |
| `formations[].mix.warrior` | `number` | - | 0 to 1 | Share of Soldier-class. |
| `formations[].rx` | `number` | - | at least 0 | Half width of the herd (m). |
| `formations[].rz` | `number` | - | at least 0 | Half depth of the herd (m). |
| `formations[].unreported` | `bool` | `false` | - | A Laser-class group nobody has reported yet. |
| `guns` | `bool` | - | - | The arty pick fires guns (the validator and the other flight read it). |
| `hunt` | `object` | - | - | SEARCH AND DESTROY knobs this piece sets (over the type's). |
| `hunt.<knob>` | `any` | - | - | A hunt knob. |
| `id` | `id` | required | - | The variant id (the file is `<stage>_<id>.json`). |
| `intro` | `string` | - | one of `board`, `boot` | The start's intro: board = the lift ride up and boot at base; boot = start-up only. |
| `merge` | `object` | - | - | Cues for beats in other stages: {tag: [cue, ...]}; every beat whose "merge" names the tag gets them. |
| `merge.<tag>` | `array` | - | - | The cues for that tag. |
| `merge.<tag>[]` | `array` | - | - | A story cue. |
| `merge.<tag>[][]` | `number` or `string` or `object` | - | - | Its time, name, an argument, or an options object. |
| `merge.<tag>[][].adjust` | `number` | `1500.0` | at least 0 | barrage cue: aims at the densest BETA within this of the planned point (m). |
| `merge.<tag>[][].keep` | `string` | - | - | barrage cue: the place the guns keep off (danger close). |
| `merge.<tag>[][].keep_r` | `number` | `700.0` | at least 0 | barrage cue: never this near "keep" (m). |
| `merge.<tag>[][].shot` | `string` | - | - | barrage cue: the FD's "shot" line. |
| `merge.<tag>[][].splash` | `string` | - | - | barrage cue: the "splash" line. |
| `merge.<tag>[][].splash_s` | `number` | `7.0` | at least 0 | barrage cue: seconds from shot to splash. |
| `name` | `string` | - | - | Its name (kept in the compiled mission's sortie_stages; not shown today). |
| `needs` | `string` | - | - | What the zone must have: chaff_allowed, evac_road, evac:&lt;town kind>, `town:<path>` (joined by &). Not met: "else" flies. |
| `params` | `array` | - | - | Briefing params rows: [KEY, text, ...]; a row replaces the same KEY. |
| `params[]` | `array<string>` | - | - | One row: its KEY then its text. |
| `params[][]` | `string` | - | - | KEY or text. |
| `points` | `object` | - | - | Story points this piece adds (beats name them). |
| `points.<name>` | `string` or `array<number>` | - | - | A place: [x, z] in metres, or "`role:<path>`" (the zone's role table), a story point name, or a placeholder (@prev_exit ...). |
| `points.<name>[]` | `number` | - | - | A coordinate (m). |
| `prelude` | `array` | - | - | Cues put before the first beat's own (story cue language). |
| `prelude[]` | `array` | - | - | A story cue [t, "cue", args...]. |
| `prelude[][]` | `number` or `string` | - | - | Its time, name or an argument. |
| `prop_start` | `number` | - | at least 0 | A start already flying a while: seconds of propellant used. |
| `resupply` | `object` | - | - | The supply convoy, the supply drop and the flight's own request (merged into the mission's "resupply"). |
| `resupply.convoy` | `object` | - | - | A supply convoy driving up to a frame behind the line. |
| `resupply.convoy.ai_max_flight` | `int` | `0` | at least 0 | Most AI wingmen rearming at once (0: no limit). |
| `resupply.convoy.ai_reach` | `number` | `2500.0` | at least 0 | AI wingmen further than this don't come to rearm (m). |
| `resupply.convoy.allies` | `array<string>` | - | - | Allied groups escorting it. |
| `resupply.convoy.allies_stop` | `bool` | `false` | - | The escorts stop with the trucks. |
| `resupply.convoy.ambush` | `object` | - | - | BETA sprung on the trucks (rolled per sortie: odds by grade). |
| `resupply.convoy.ambush.ahead` | `number` | `260.0` | at least 0 | How far ahead of the trucks it strikes (m). |
| `resupply.convoy.ambush.at` | `number` | `0.4` | 0 to 1 | Share of the road driven when it's sprung (the roll rewrites it). |
| `resupply.convoy.ambush.group` | `string` | - | - | The formation group that ambushes. |
| `resupply.convoy.ambush.speed` | `number` | `17.0` | at least 0 | Its charge speed (m/s). |
| `resupply.convoy.bays` | `int` | `2` | 1 to 4 | Rearming bays on the frame. |
| `resupply.convoy.clear` | `number` | `0` | - | Ground cleared round the frame (m). |
| `resupply.convoy.frame` | `string` or `array<number>` | - | - | Where the supply frame stands: A place: [x, z] in metres, or "`role:<path>`" (the zone's role table), a story point name, or a placeholder (@prev_exit ...). |
| `resupply.convoy.later` | `bool` | `false` | - | The convoy comes later, not at the start. |
| `resupply.convoy.other_wing` | `bool` | `false` | - | The other flight may rearm here too. |
| `resupply.convoy.park` | `string` or `array` | - | - | Where the trucks park. |
| `resupply.convoy.rigs` | `bool` | `false` | - | Rearming rigs instead of a frame. |
| `resupply.convoy.route` | `string` or `array` | - | - | The road the trucks drive (places). |
| `resupply.convoy.speed` | `number` | `14.0` | at least 0 | Convoy speed (m/s). |
| `resupply.convoy.stock_k` | `number` | `1.0` | at least 0 | Multiplies what each truck carries. |
| `resupply.convoy.trucks` | `array<string>` | `["frame", "ammo", "fuel"]` | - | The trucks in order (frame, rig, ammo, fuel). |
| `resupply.convoy.trucks[]` | `string` | - | one of `frame`, `rig`, `ammo`, `fuel` | One truck. |
| `resupply.convoy.yaw` | `string` or `number` | `0` | - | The frame's facing (deg) or a role giving it. |
| `resupply.drop` | `object` | - | - | A supply drop fired by the guns (canisters on chutes). |
| `resupply.drop._<comment>` | `any` | - | - | A comment: not read. |
| `resupply.drop.battery` | `string` or `array<number>` | - | - | The guns that fire it: A place: [x, z] in metres, or "`role:<path>`" (the zone's role table), a story point name, or a placeholder (@prev_exit ...). |
| `resupply.drop.chute_agl` | `number` | - | at least 0 | Height the chute opens (m). |
| `resupply.drop.clear` | `string` | - | - | The group that must be dead before the drop is fired. |
| `resupply.drop.delay` | `number` | `35.0` | at least 0 | Seconds from the call to the drop. |
| `resupply.drop.fail` | `number` | `0.06` | 0 to 1 | Chance a canister's chute fails. |
| `resupply.drop.max_hold` | `number` | `120.0` | at least 0 | Longest wait for that group (s). |
| `resupply.drop.pack` | `string` | - | - | What the canisters carry. |
| `resupply.drop.quiet` | `bool` | `false` | - | No radio calls for the drop. |
| `resupply.drop.rounds` | `int` | `3` | at least 1 | Canisters fired. |
| `resupply.drop.sigma` | `number` | `60.0` | at least 0 | Scatter of the canisters (m). |
| `resupply.drop.team` | `object` | - | - | A ground team that collects the canisters. |
| `resupply.drop.team.back` | `string` | `"st_sj_01_hold"` | - | Radio line when the team is back. |
| `resupply.drop.team.call` | `string` | `"st_rs_01_team"` | - | Radio line when the team goes. |
| `resupply.drop.torn` | `number` | `0.1` | 0 to 1 | Chance a chute tears. |
| `resupply.drop.wild` | `number` | `0.18` | 0 to 1 | Chance a canister lands wide. |
| `resupply.quiet` | `bool` | `false` | - | No supply radio calls. |
| `resupply.request` | `object` | - | - | The flight may call for its own drop (same keys as drop). |
| `resupply.request._<comment>` | `any` | - | - | A comment: not read. |
| `resupply.request.battery` | `string` or `array<number>` | - | - | The guns that fire it. |
| `resupply.request.chute_agl` | `number` | - | at least 0 | Height the chute opens (m). |
| `resupply.request.cp_answer` | `bool` | - | - | CP answers the request on the radio. |
| `resupply.request.delay` | `number` | `35.0` | at least 0 | Seconds from the call to the drop. |
| `resupply.request.fail` | `number` | `0.06` | 0 to 1 | Chance a chute fails. |
| `resupply.request.max` | `int` | `1` | at least 0 | Requests allowed a sortie. |
| `resupply.request.min_t` | `number` | `0` | at least 0 | Seconds into the mission before a request is allowed. |
| `resupply.request.pack` | `string` | - | - | What the canisters carry. |
| `resupply.request.rounds` | `int` | `3` | at least 1 | Canisters fired. |
| `resupply.request.sigma` | `number` | `60.0` | at least 0 | Scatter (m). |
| `resupply.request.torn` | `number` | `0.1` | 0 to 1 | Chance a chute tears. |
| `resupply.request.wild` | `number` | `0.18` | 0 to 1 | Chance a canister lands wide. |
| `service` | `object` | - | - | Ground crew fuelling the flight at the start (scripts/pad_service.gd). |
| `service.kind` | `string` | `"pad"` | one of `pad`, `farp`, `post`, `none` | Where it happens. |
| `service.waiting` | `any` | - | - | What the crew waits for. |
| `stage` | `id` | required | - | The stage it belongs to. |
| `strip_cues` | `array<string>` | - | - | Cue names taken out of this piece's beats. |
| `strip_cues[]` | `string` | - | - | A cue name. |
| `threat` | `int` | `0` | at least 0 | Threat points: the picks' sum must sit in the grade's min_threat..max_threat. |
| `town` | `string` | - | - | The town kind this piece is about: role:town.* are that town's (the zone table's `evac.<kind>`). |
| `tsf_fight` | `object` | - | - | A fight with rogue TSFs (scripts/tsf_fight.gd); a piece's goes over the story's. |
| `tsf_fight.agl` | `number` | `12.0` | at least 0 | Their height above ground (m). |
| `tsf_fight.at` | `string` or `array<number>` | `"start"` | - | Where they are: A place: [x, z] in metres, or "`role:<path>`" (the zone's role table), a story point name, or a placeholder (@prev_exit ...). |
| `tsf_fight.at[]` | `number` | - | - | A coordinate (m). |
| `tsf_fight.auto_engage` | `bool` | `true` | - | They engage on their own. |
| `tsf_fight.break` | `bool` | `true` | - | They break off when they lose. |
| `tsf_fight.classes` | `array<string>` | `["VETERAN"]` | - | Pilot classes, one per machine (the last repeats). |
| `tsf_fight.classes[]` | `string` | - | one of `ACE`, `VETERAN`, `PILOT`, `ROOKIE` | A pilot class. |
| `tsf_fight.count` | `int` | `4` | at least 1 | Machines. |
| `tsf_fight.engage_r` | `number` | - | at least 0 | Range they engage from (m). |
| `tsf_fight.escape_at_end` | `bool` | `false` | - | They fly off when the mission ends. |
| `tsf_fight.face` | `number` | `0.0` | - | Their facing (deg). |
| `tsf_fight.flee` | `string` or `array<number>` | - | - | Where they run to. |
| `tsf_fight.flee[]` | `number` | - | - | A coordinate (m). |
| `tsf_fight.go_r` | `number` | `0.0` | at least 0 | They set off once the flight is this near (m; 0 at once). |
| `tsf_fight.off` | `array` | `[]` | - | Their offsets from "at". |
| `tsf_fight.parked` | `bool` | `false` | - | They start parked on the ground. |
| `tsf_fight.route` | `array` | `[]` | - | A route they fly first. |
| `tsf_fight.speed` | `number` | `120.0` | at least 0 | Their speed (km/h). |
| `tsf_fight.style` | `string` | `"mix"` | - | How they fight. |
| `weight` | `number` or `object` | `1.0` | at least 0 | Its roll weight, or per tier word {hard, harder, brutal, all} (a grade's "weights" for the stage win). |
| `weight.<tier>` | `number` | - | at least 0; one of `hard`, `harder`, `brutal`, `all` | Weight at that tier ("all": any other); grade-letter keys (D..S) found in some files are not read. |
| `with` | `object` | - | - | Keys used only with another pick: {"`<stage>``:<variant>`": {keys}} replace this piece's. |
| `with.<cond>` | `object` | - | - | Keys over the piece when that pick was rolled. |
| `with.<cond>.<key>` | `any` | - | - | Any piece key, replacing the piece's own (briefing, formations, params, resupply, strip_cues ...). |
| `with.<cond>.briefing` | `array<object>` | - | - | This piece's briefing steps (a type's pack_briefing can replace them). |
| `with.<cond>.briefing[]` | `object` | - | - | One briefing step: a voiced line with what it draws on the map. |
| `with.<cond>.briefing[].cam` | `object` or `array` | - | - | Camera: [place, span m], [x, z, span m] or {fit, pad}. |
| `with.<cond>.briefing[].cam.fit` | `array` | - | - | Places the camera frames together. |
| `with.<cond>.briefing[].cam.fit[]` | `string` or `array<number>` | - | - | A place: [x, z] in metres, or "`role:<path>`" (the zone's role table), a story point name, or a placeholder (@prev_exit ...). |
| `with.<cond>.briefing[].cam.pad` | `number` | - | at least 0 | Margin round the framed places (m). |
| `with.<cond>.briefing[].chip` | `int` | - | at least 0 | Index into the mission's "steps" chips that lights with this step. |
| `with.<cond>.briefing[].do` | `array<object>` | - | - | Map elements drawn from this step on. |
| `with.<cond>.briefing[].do[]` | `object` | - | - | One map element; "t" picks the kind. |
| `with.<cond>.briefing[].do[].at` | `string` or `array<number>` | - | - | A place: [x, z] in metres, or "`role:<path>`" (the zone's role table), a story point name, or a placeholder (@prev_exit ...). (mark, note, area, ally, objective, laser, beta) |
| `with.<cond>.briefing[].do[].col` | `string` | - | one of `amber`, `cyan`, `red`, `laser`, `ally`, `green`, `white` | Colour. |
| `with.<cond>.briefing[].do[].dashed` | `bool` | `false` | - | kind route: a dashed line. |
| `with.<cond>.briefing[].do[].flight` | `int` | - | at least 0 | kind route: moving pips along it (a flight of n). |
| `with.<cond>.briefing[].do[].id` | `string` | - | - | The element's id (for "clear"). |
| `with.<cond>.briefing[].do[].kind` | `string` | - | - | kind mark: cp, base, lz, rally or x; kind ally: flight or armour. |
| `with.<cond>.briefing[].do[].label` | `string` | - | - | The element's label ({front_name} and other names are filled in). |
| `with.<cond>.briefing[].do[].pts` | `string` or `array` | - | - | kind route: the route's places in order (a "role:" list splices in). |
| `with.<cond>.briefing[].do[].pts[]` | `string` or `array<number>` | - | - | A place: [x, z] in metres, or "`role:<path>`" (the zone's role table), a story point name, or a placeholder (@prev_exit ...). |
| `with.<cond>.briefing[].do[].secs` | `number` | - | at least 0 | Seconds it takes to animate in. |
| `with.<cond>.briefing[].do[].t` | `string` | required | one of `route`, `mark`, `beta`, `advance`, `laser`, `ally`, `objective`, `note`, `area`, `bombers`, `clear`, `horde`, `est`, `sat`, `hunt_breaches`, `hunt_targets`, `hunt_sectors` | The element's kind (hunt_*: a SEARCH AND DESTROY sortie's own marks, filled in by the compile). |
| `with.<cond>.briefing[].line` | `string` | - | - | The voiced line's id in data/briefing_lines.json (a roll picks its _v2 / _v3 takes at random). |
| `with.<cond>.briefing[].title` | `string` | - | - | The step's caption on the map. |
| `with.<cond>.formations` | `array<object>` | - | - | BETA formations this piece adds. |
| `with.<cond>.formations[]` | `object` | - | - | One BETA formation (a herd). |
| `with.<cond>.formations[].asleep` | `bool` | `false` | - | Hidden and not simulated until a cue wakes its group. |
| `with.<cond>.formations[].assault` | `bool` | `false` | - | Driven at the defence line instead of halting out of reach. |
| `with.<cond>.formations[].assault_speed` | `number` | `9.0` | at least 0 | Speed of the assault (m/s; the grade's assault knob multiplies it). |
| `with.<cond>.formations[].at` | `string` or `array<number>` | required | - | Where it stands: A place: [x, z] in metres, or "`role:<path>`" (the zone's role table), a story point name, or a placeholder (@prev_exit ...). |
| `with.<cond>.formations[].count` | `int` | - | at least 1 | How many BETA (the grade's knobs multiply it). |
| `with.<cond>.formations[].drift` | `number` | - | - | How fast the herd wanders while idle (m/s). |
| `with.<cond>.formations[].group` | `string` | - | - | Its group name: cues wake / send a group; the formations of one group wake together. |
| `with.<cond>.formations[].classes` | `object` | - | - | A mod's own BETA classes (data/beta_kinds.json "classes") in it. |
| `with.<cond>.formations[].classes.<class>` | `number` | - | 0 to 1 | That class's share of its BETA of the class it's based on. |
| `with.<cond>.formations[].lasers` | `int` | - | at least 0 | Laser-class in the herd. |
| `with.<cond>.formations[].lurk` | `bool` | `false` | - | Asleep and off every sensor until let out (unlurk). |
| `with.<cond>.formations[].mix` | `object` | - | - | Share of each kind (fractions; the rest stays Tank-class). |
| `with.<cond>.formations[].mix.destroyer` | `number` | - | 0 to 1 | Share of Destroyer-class (the Destroyer budget caps it per wave). |
| `with.<cond>.formations[].mix.grappler` | `number` | - | 0 to 1 | Share of Grappler-class. |
| `with.<cond>.formations[].mix.tank` | `number` | - | 0 to 1 | Share of Tank-class. |
| `with.<cond>.formations[].mix.warrior` | `number` | - | 0 to 1 | Share of Soldier-class. |
| `with.<cond>.formations[].rx` | `number` | - | at least 0 | Half width of the herd (m). |
| `with.<cond>.formations[].rz` | `number` | - | at least 0 | Half depth of the herd (m). |
| `with.<cond>.params` | `array` | - | - | Briefing params rows: [KEY, text, ...]; a row replaces the same KEY. |
| `with.<cond>.params[]` | `array<string>` | - | - | One row: its KEY then its text. |
| `with.<cond>.params[][]` | `string` | - | - | KEY or text. |
| `with.<cond>.resupply` | `object` | - | - | The supply convoy, the supply drop and the flight's own request (merged into the mission's "resupply"). |
| `with.<cond>.resupply.convoy` | `object` | - | - | A supply convoy driving up to a frame behind the line. |
| `with.<cond>.resupply.convoy.ambush` | `object` | - | - | BETA sprung on the trucks (rolled per sortie: odds by grade). |
| `with.<cond>.resupply.convoy.ambush.ahead` | `number` | `260.0` | at least 0 | How far ahead of the trucks it strikes (m). |
| `with.<cond>.resupply.convoy.ambush.at` | `number` | `0.4` | 0 to 1 | Share of the road driven when it's sprung (the roll rewrites it). |
| `with.<cond>.resupply.convoy.ambush.group` | `string` | - | - | The formation group that ambushes. |
| `with.<cond>.resupply.convoy.ambush.speed` | `number` | `17.0` | at least 0 | Its charge speed (m/s). |
| `with.<cond>.resupply.convoy.bays` | `int` | `2` | 1 to 4 | Rearming bays on the frame. |
| `with.<cond>.resupply.convoy.frame` | `string` or `array<number>` | - | - | Where the supply frame stands: A place: [x, z] in metres, or "`role:<path>`" (the zone's role table), a story point name, or a placeholder (@prev_exit ...). |
| `with.<cond>.resupply.convoy.park` | `string` or `array` | - | - | Where the trucks park. |
| `with.<cond>.resupply.convoy.route` | `string` or `array` | - | - | The road the trucks drive (places). |
| `with.<cond>.resupply.convoy.speed` | `number` | `14.0` | at least 0 | Convoy speed (m/s). |
| `with.<cond>.resupply.convoy.trucks` | `array<string>` | `["frame", "ammo", "fuel"]` | - | The trucks in order (frame, rig, ammo, fuel). |
| `with.<cond>.resupply.convoy.trucks[]` | `string` | - | one of `frame`, `rig`, `ammo`, `fuel` | One truck. |
| `with.<cond>.resupply.convoy.yaw` | `string` or `number` | `0` | - | The frame's facing (deg) or a role giving it. |
| `with.<cond>.strip_cues` | `array<string>` | - | - | Cue names taken out of this piece's beats. |
| `with.<cond>.strip_cues[]` | `string` | - | - | A cue name. |
| `beats[]._<comment>` | `any` | - | - | A comment: not read. |
| `beats[].alias` | `string` or `object` | - | - | Line swaps for this beat: a set name in story.beat_alias, or {line id: [ids]}. |
| `beats[].allies_note[]` | `string` or `array<number>` | - | - | The group, the place, the label. |
| `beats[].allies_note[][]` | `int` | - | - | One element of allies_note (see that key). |
| `beats[].awake[]` | `string` | - | - | A group name. |
| `beats[].beta_speed` | `number` | - | at least 0 | BETA pace multiplier from this beat (default: story.beta_speed, else 1). |
| `beats[].chase` | `object` | - | - | The lead keeps behind a group's columns. |
| `beats[].chase.behind` | `number` | - | - | Metres behind its columns. |
| `beats[].chase.clear` | `number` | - | - | Clearance off the group's end (m). |
| `beats[].chase.group` | `string` | - | - | The group chased. |
| `beats[].chase.round` | `string` | - | - | Go round that end of the group first (e.g. "west"). |
| `beats[].chase.tail` | `number` | - | - | Distance off its tail (m). |
| `beats[].cues` | `array<array>` | - | - | Timed actions: [time, kind, args...]; see the cue kinds. |
| `beats[].cues[]` | `array` | - | one of `advance`, `advisory`, `air_raid`, `al_rounds`, `alarm`, `all_up`, `allow`, `ally_order`, `ally_rearm`, `ally_spawn`, `alt`, `army_loss`, `army_net`, `barrage`, `battery_watch`, `berserk`, `beta_speed`, `bombers`, `bombers_lost`, `breach_force`, `callouts`, `cat_lock`, `catapult`, `catch`, `chaff`, `chaos`, `charge_scale`, `civ_cars`, `convoy_call`, `convoy_pack`, `cover`, `craft_run`, `cut`, `deck_recover`, `depot`, `dist_call`, `dist_call_off`, `drift_squad`, `drop_queue`, `end`, `end_marked`, `end_sortie`, `evac_abandon`, `evac_alerts`, `evac_boarding_say`, `evac_breakdown`, `evac_bridge`, `evac_calm`, `evac_cam`, `evac_close`, `evac_follow`, `evac_last`, `evac_left_say`, `evac_net_last`, `evac_ships`, `evac_start`, `evac_trapped`, `evac_verdict`, `evac_verdict_bd`, `evac_verdict_last`, `evac_verdict_ships`, `evac_verdict_tr`, `evac_when`, `final_surge`, `fire_mission`, `fire_order`, `flank`, `fleet_aim`, `fleet_fire`, `fleet_forts`, `flightplan`, `form_lock`, `fort_go`, `fort_keep`, `frame_all`, `front_life`, `funeral`, `gallop_bring`, `goto`, `haf_allow`, `haf_deny`, `hangar`, `hangar_first`, `hangar_seq`, `hangar_walk`, `heavy_go`, `heavy_kill_rest`, `heavy_raise`, `hit`, `hold_fire`, `holo`, `hunt_done`, `hunt_done_check`, `hunt_end_call`, `hunt_phase`, `hunt_start`, `hunt_twist`, `interrupt`, `jam`, `jump_wreck`, `kill`, `laser_hold`, `laser_salvo`, `laser_tally`, `laser_tell`, `laser_wing`, `lasers_down`, `lasers_known`, `lead`, `lead_speed`, `leader`, `leak`, `line_guns`, `line_marks`, `mark`, `mark_end`, `mop_up`, `music`, `music_after`, `music_cut`, `music_out`, `music_swell`, `nest_support`, `objective`, `over`, `overrun`, `ow_hold`, `ow_mode`, `paint`, `park`, `perimeter`, `pfree`, `pilot`, `posts_off`, `pour`, `ppark`, `ppost`, `range`, `range_clear`, `raze`, `recall_call`, `reinforce`, `relief`, `rescue_hold`, `reveal`, `ring`, `rolled`, `rush`, `safe`, `safeties`, `say`, `say_exit`, `say_marked`, `say_once`, `sd_allow`, `settle`, `sfx`, `shake`, `shred`, `simbout`, `skill`, `sl_window`, `slots`, `spot`, `spot_road`, `story_radio`, `stream`, `strike_drop`, `struggle`, `supply_drop`, `supply_watch`, `the_end`, `thud`, `tsf_break`, `tsf_calloff`, `tsf_engage`, `tsf_more`, `tsf_runner`, `tube_seq`, `tube_sfx`, `unlurk`, `urgent`, `urgent_heard`, `urgent_once`, `wake`, `wall_breakable`, `weapons`, `winddown`, `wing_haf`, `zoom_show` | [0] time; [1] kind; see the cue kinds below. |
| `beats[].cues[][].` | `string` | - | - | The key "" (empty): say_exit: the line when the beat before ended some other way. |
| `beats[].cues[][].<callsign>` | `array<number>` | - | - | slots: [x, y, z] slot; perimeter: [deg, m] post; per-pilot values keyed by callsign. |
| `beats[].cues[][].<callsign>[]` | `number` | - | - | A value. |
| `beats[].cues[][].A` | `string` | - | - | say_marked: the line if ending A was marked. |
| `beats[].cues[][].B` | `string` | - | - | say_marked: the line if ending B was marked. |
| `beats[].cues[][].E` | `array<string>` | - | - | callouts: from the east. |
| `beats[].cues[][].E[]` | `any` | - | - | An element. |
| `beats[].cues[][].ME` | `array<number>` | - | - | perimeter: the player's post [deg, m]. |
| `beats[].cues[][].N` | `array<string>` | - | - | callouts: lines for a contact from the north. |
| `beats[].cues[][].N[]` | `any` | - | - | An element. |
| `beats[].cues[][].S` | `array<string>` | - | - | callouts: from the south. |
| `beats[].cues[][].S[]` | `any` | - | - | An element. |
| `beats[].cues[][].W` | `array<string>` | - | - | callouts: from the west. |
| `beats[].cues[][].W[]` | `any` | - | - | An element. |
| `beats[].cues[][].abreast` | `any` | - | - | advance: the group comes on abreast. |
| `beats[].cues[][].accel` | `number` | - | - | lead cue: as beats[].lead.accel. |
| `beats[].cues[][].agl` | `number` | - | - | lead cue: as beats[].lead.agl. |
| `beats[].cues[][].ahead` | `bool` | - | - | lead cue: as beats[].lead.ahead. |
| `beats[].cues[][].approach` | `object` | - | - | lead cue: as beats[].lead.approach. |
| `beats[].cues[][].approach.hold` | `any` | - | - | As beats[].lead.approach.hold. |
| `beats[].cues[][].approach.k` | `number` | - | - | As beats[].lead.approach.k. |
| `beats[].cues[][].approach.min` | `number` | - | - | As beats[].lead.approach.min. |
| `beats[].cues[][].approach.r` | `number` | - | - | As beats[].lead.approach.r. |
| `beats[].cues[][].approach.stay` | `bool` | - | - | As beats[].lead.approach.stay. |
| `beats[].cues[][].at` | `string` or `array<number>` | - | - | army_loss: the place whose line sections are overrun. |
| `beats[].cues[][].battery` | `any` | - | - | supply_drop: which battery fires. |
| `beats[].cues[][].chute_agl` | `number` | - | - | supply_drop: the separation height (m). |
| `beats[].cues[][].damp` | `number` | - | - | skill: as flight[].skill.damp. |
| `beats[].cues[][].delay` | `number` | - | - | supply_drop: seconds before the guns fire. |
| `beats[].cues[][].drift` | `number` | - | - | skill: as flight[].skill.drift. |
| `beats[].cues[][].dry_at` | `any` | - | - | leak: where it runs dry. |
| `beats[].cues[][].dry_r` | `number` | - | - | leak: within this of dry_at (m, default 700). |
| `beats[].cues[][].fail` | `number` | - | - | supply_drop: chance a retro fails (default 0.06). |
| `beats[].cues[][].fight_accel` | `number` | - | - | skill: as flight[].skill.fight_accel. |
| `beats[].cues[][].fire_cone` | `number` | - | - | berserk: as flight[].skill.fire_cone. |
| `beats[].cues[][].freeze` | `number` | - | - | skill / berserk: as flight[].skill.freeze. |
| `beats[].cues[][].from` | `number` | - | - | leak: propellant % the tank drops to (default 35). |
| `beats[].cues[][].gap` | `number` | - | - | stream: seconds between (default 3). |
| `beats[].cues[][].group` | `string` | - | - | army_loss: the allies group that loses vehicles. |
| `beats[].cues[][].guns` | `int` | - | - | army_loss: emplacements overrun. |
| `beats[].cues[][].hesitate` | `number` | - | - | skill / berserk: as flight[].skill.hesitate. |
| `beats[].cues[][].kills` | `string` | - | - | say_exit: the line when it ended on kills. |
| `beats[].cues[][].locked` | `bool` | - | - | zoom_show: the view stays locked on. |
| `beats[].cues[][].low` | `bool` | - | - | stream: the stream runs low. |
| `beats[].cues[][].min_rate` | `number` | - | - | leak: least venting rate. |
| `beats[].cues[][].min_t` | `number` | - | - | leak: least seconds to run dry. |
| `beats[].cues[][].mode` | `string` | - | - | lead cue: as beats[].lead.mode. |
| `beats[].cues[][].n` | `int` | - | - | army_loss: vehicles lost (default 99). |
| `beats[].cues[][].order_lag` | `number` | - | - | skill: as flight[].skill.order_lag. |
| `beats[].cues[][].pack` | `string` | - | - | supply_drop: the group drawn to the container. |
| `beats[].cues[][].pick_up` | `bool` | - | - | lead cue: as beats[].lead.pick_up. |
| `beats[].cues[][].r` | `number` | - | - | stream: spread (m, default 600); army_loss: radius round at (m, default 250). |
| `beats[].cues[][].react` | `number` | - | - | skill / berserk: as flight[].skill.react. |
| `beats[].cues[][].rounds` | `int` | - | - | supply_drop: missiles fired (default 3). |
| `beats[].cues[][].sections` | `int` | - | - | army_loss: trench sections overrun. |
| `beats[].cues[][].sigma` | `number` | - | - | supply_drop: aim error (m, default 60). |
| `beats[].cues[][].speed` | `number` | - | - | lead cue: as beats[].lead.speed. |
| `beats[].cues[][].spread` | `number` | - | - | skill / berserk: as flight[].skill.spread. |
| `beats[].cues[][].steer` | `number` | - | - | skill: as flight[].skill.steer. |
| `beats[].cues[][].t` | `string` | - | - | say_exit: the line when it ended on time. |
| `beats[].cues[][].tie` | `string` | - | - | say_marked: the line on a tie. |
| `beats[].cues[][].to` | `string` or `array<number>` | - | - | lead cue: as beats[].lead.to. |
| `beats[].cues[][].torn` | `number` | - | - | supply_drop: chance of a weak retro (default 0.1). |
| `beats[].cues[][].via` | `array` | - | - | lead cue: as beats[].lead.via. |
| `beats[].cues[][].via[]` | `any` | - | - | An element. |
| `beats[].cues[][].weave` | `array<number>` | - | - | advance: [deg, s(, phase)]: weaving. |
| `beats[].cues[][].weave[]` | `any` | - | - | An element. |
| `beats[].cues[][].wild` | `number` | - | - | supply_drop: chance of a far miss (default 0.18). |
| `beats[].cues[][].x` | `number` | - | - | heavy_raise: x (m). |
| `beats[].cues[][].z` | `number` | - | - | heavy_raise: z (m). |
| `beats[].dead` | `array<string>` | - | - | Pilots already dead when started here. |
| `beats[].dead[]` | `string` | - | - | A flight callsign (S1-S8, ME, KU, 01-03, C5-C8...: the story's flight[].cs). |
| `beats[].decoys` | `array<string>` | - | - | Pilots the Laser-class aim at first (they draw fire). |
| `beats[].decoys[]` | `string` | - | - | A flight callsign (S1-S8, ME, KU, 01-03, C5-C8...: the story's flight[].cs). |
| `beats[].director` | `string` | `""` | - | Sortie: the wave director's pace id this beat (empty: no waves). |
| `beats[].disembark` | `bool` | - | - | The pilot gets out on landing (default: pilot is "wait"). |
| `beats[].drift_r` | `number` | - | at least 0 | This beat's drift radius (m; over story.drift.r). |
| `beats[].drill` | `object` | - | - | A drill: waits, then reminder calls, until the player does it. |
| `beats[].drill.after` | `number` | `20` | at least 0 | Seconds before the first reminder. |
| `beats[].drill.done` | `object` | - | - | When the player's part counts as done. |
| `beats[].drill.done.landed` | `number` | - | at least 0 | Down on the legs and stopped within this of the waypoint (m). |
| `beats[].drill.every` | `number` | `7` | at least 0 | Seconds between reminders. |
| `beats[].drill.move_on` | `number` | - | at least 0 | Seconds after which the flight moves on anyway. |
| `beats[].drill.move_say` | `string` or `array<string>` | - | - | Line (or pool) said when it moves on. |
| `beats[].drill.move_say[]` | `string` | - | - | A line id. |
| `beats[].drill.say` | `array` | - | - | Reminder lines in order (a list item: a pool). |
| `beats[].drill.say[]` | `string` or `array<string>` | - | - | A line id or a pool. |
| `beats[].drill.slave` | `bool` | `true` | - | The slave override can end the drill. |
| `beats[].ending` | `string` | `"S"` | - | Epilogue beat: the ending id it gives. |
| `beats[].flightplan` | `bool` | - | - | Shows (true) or hides (false) the flight plan this beat, over story.flightplan. |
| `beats[].follow` | `object` | - | - | This beat's own follow block, over the story's "follow". |
| `beats[].follow._<comment>` | `any` | - | - | A comment: not read. |
| `beats[].follow.after` | `number` | `3` | at least 0 | Seconds lagging before the first call (story_follow: 12). |
| `beats[].follow.back_r` | `number` | `260` | at least 0 | Within this of the flight counts as back (m; story_follow: 400). |
| `beats[].follow.closing` | `number` | - | - | Seconds closing in on the flight that reset the call count. |
| `beats[].follow.every` | `number` | `9` | at least 0 | Least seconds between calls (story_follow: 30). |
| `beats[].follow.far` | `object` | - | - | Far-out handling: a warning, then the slave override. |
| `beats[].follow.far.after` | `number` | `10` | at least 0 | Seconds far out (not heading in) before the override. |
| `beats[].follow.far.cap_r` | `number` | `10000` | at least 0 | Past this the override comes at once (m). |
| `beats[].follow.far.heading` | `number` | `35` | at least 0 | Closing speed (m/s) that counts as heading back in. |
| `beats[].follow.far.r` | `number` | `3500` | at least 0 | Past this distance counts as far (m). |
| `beats[].follow.far.wander_after` | `number` | `60` | at least 0 | Seconds wandering before the override. |
| `beats[].follow.far.wander_r` | `number` | `1800` | at least 0 | Past this counts as wandering (m). |
| `beats[].follow.far.warn` | `array<string>` | - | - | Warning line pool. |
| `beats[].follow.far.warn[]` | `string` | - | - | A line id. |
| `beats[].follow.far.warn_lead` | `number` | `8` | at least 0 | The warning goes this many seconds before the override. |
| `beats[].follow.forgive` | `number` | `45` | at least 0 | Seconds back in formation that forgive one call (story_follow: 60). |
| `beats[].follow.haf` | `bool` | `false` | - | A HAF beat: the reminder is the call to engage HAF. |
| `beats[].follow.r` | `number` | `450` | at least 0 | Distance from the flight that counts as lagging (m). |
| `beats[].follow.reset_after` | `number` | - | - | Seconds back in formation after which the call count resets. |
| `beats[].follow.ring_r` | `number` | - | - | The same in a ring beat (m). |
| `beats[].follow.say` | `array` | - | - | The calls in order (a string: said every time; a list: a pool). |
| `beats[].follow.say[]` | `string` or `array<string>` | - | - | A line id, or a pool of line ids. |
| `beats[].follow.say[][]` | `string` | - | - | A line id. |
| `beats[].follow.slave` | `object` | - | - | The slave override: the lead flies the player's machine back into formation. |
| `beats[].follow.slave.drill_max` | `number` | `90` | at least 0 | Most seconds in a drill beat. |
| `beats[].follow.slave.grace` | `number` | `15` | at least 0 | Seconds after an override before another can start. |
| `beats[].follow.slave.hold` | `number` | `1.5` | at least 0 | Seconds in formation before control is handed back. |
| `beats[].follow.slave.label` | `string` | `"HOTARU 01"` | - | Who the HUD shows as flying the player (SLAVE CONTROL). |
| `beats[].follow.slave.max` | `number` | `45` | at least 0 | Most seconds an override lasts. |
| `beats[].follow.slave.min` | `number` | `5` | at least 0 | Least seconds an override lasts. |
| `beats[].follow.slave.release` | `string` or `array<string>` | `""` | - | Line (or pool) said as control is handed back. |
| `beats[].follow.slave.release[]` | `string` | - | - | A line id. |
| `beats[].follow.slave.ride` | `array<string>` | `[]` | - | Pool: one line during each override. |
| `beats[].follow.slave.ride[]` | `string` | - | - | A line id. |
| `beats[].follow.slave.say` | `string` or `array<string>` | `""` | - | Line (or pool) said as the override starts. |
| `beats[].follow.slave.say[]` | `string` | - | - | A line id. |
| `beats[].follow.slave.tease` | `array<string>` | `[]` | - | Pool: the rookies' digs during an override. |
| `beats[].follow.slave.tease[]` | `string` | - | - | A line id. |
| `beats[].follow.slave.tease_n` | `int` | `1` | at least 0 | Tease lines per override. |
| `beats[].follow.who` | `string` | `"S1"` | - | Who makes the calls (and flies the override). A flight callsign (S1-S8, ME, KU, 01-03, C5-C8...: the story's flight[].cs). |
| `beats[].fort_kills` | `int` | `0` | at least 0 | Sortie: Fort-class kills the objective counts. |
| `beats[].from` | `array<string>` | - | - | Epilogue beat: dying in any of these beats runs this beat instead. |
| `beats[].from[]` | `string` | - | - | A beat id. |
| `beats[].ground` | `bool` or `string` | - | - | --beat start on the ground: true (flight on the apron too) or "here" (the player only). |
| `beats[].hover` | `object` | - | - | {callsign: m}: those pilots fight this beat on their jump units, m over the ground. |
| `beats[].hover.<callsign>` | `number` | - | - | Height (m). |
| `beats[].hunt` | `bool` | `false` | - | Sortie: the first hunt beat (SEARCH AND DESTROY's clock starts). |
| `beats[].id` | `string` | required | - | The beat's id (unique; next / goto / until targets name it). |
| `beats[].key` | `string` | `""` | - | A short objective key under it (e.g. a count). |
| `beats[].keys` | `string` or `object` | - | - | The big key banner: a string, or by mode {walk, jump, noe, haf, done, any, safe, armed, rifles, pintles, zoom, zoomed, g36, g120}. |
| `beats[].keys.any` | `string` | - | - | Banner text when: Any other state. |
| `beats[].keys.armed` | `string` | - | - | Banner text when: Weapons ARMED. |
| `beats[].keys.done` | `string` | - | - | Banner text when: The drill done. |
| `beats[].keys.g120` | `string` | - | - | Banner text when: Type 87 on 120 mm. |
| `beats[].keys.g36` | `string` | - | - | Banner text when: Type 87 on 36 mm. |
| `beats[].keys.haf` | `string` | - | - | Banner text when: In HAF. |
| `beats[].keys.jump` | `string` | - | - | Banner text when: In jump mode. |
| `beats[].keys.noe` | `string` | - | - | Banner text when: In NOE. |
| `beats[].keys.pintles` | `string` | - | - | Banner text when: Shoulder cannons selected. |
| `beats[].keys.rifles` | `string` | - | - | Banner text when: Rifles selected. |
| `beats[].keys.safe` | `string` | - | - | Banner text when: Weapons SAFE. |
| `beats[].keys.walk` | `string` | - | - | Banner text when: On the legs. |
| `beats[].keys.zoom` | `string` | - | - | Banner text when: Zoom off. |
| `beats[].keys.zoomed` | `string` | - | - | Banner text when: Zoom on. |
| `beats[].keys_hide` | `number` | `-1` | - | Hide the banner this many s after the drill's done (-1: never). |
| `beats[].kills_all` | `bool` | `false` | - | Sortie: every kill counts for the objective, not only its group. |
| `beats[].land_wait` | `object` | - | - | Calls while the flight waits for the player to land. |
| `beats[].land_wait._<comment>` | `any` | - | - | A comment: not read. |
| `beats[].land_wait.after` | `number` | `4` | at least 0 | Seconds before the first call. |
| `beats[].land_wait.cap` | `number` | - | at least 0 | Seconds into the beat after which it goes on regardless. |
| `beats[].land_wait.every` | `number` | `8` | at least 0 | Seconds between calls. |
| `beats[].land_wait.max` | `number` | `45` | at least 0 | Seconds after the rest are down before it goes on without the player. |
| `beats[].land_wait.r` | `number` | `150` | at least 0 | Within this of the waypoint counts (m). |
| `beats[].land_wait.say` | `array<string>` | - | - | The calls. |
| `beats[].land_wait.say[]` | `string` | - | - | A line id. |
| `beats[].lead` | `object` | - | - | The lead's order: how she flies this beat. |
| `beats[].lead._<comment>` | `any` | - | - | A comment: not read. |
| `beats[].lead.accel` | `number` | `0` | - | Acceleration (m/s^2; 0: the default). |
| `beats[].lead.agl` | `number` | `12` | - | NOE height (m). |
| `beats[].lead.ahead` | `bool` | `false` | - | Joined from off to the side: the next point ahead. |
| `beats[].lead.approach` | `object` | - | - | Ease in near the point. |
| `beats[].lead.approach.hold` | `any` | - | - | Hold at the point. |
| `beats[].lead.approach.k` | `number` | `0.15` | - | Slow-down factor. |
| `beats[].lead.approach.min` | `number` | `40` | - | Least speed (m/s). |
| `beats[].lead.approach.r` | `number` | `300` | - | Ease in within this (m). |
| `beats[].lead.approach.stay` | `bool` | `false` | - | Stay at the point after arriving. |
| `beats[].lead.end` | `string` | `"orbit"` | one of `orbit`, `post`, `land`, `through` | plan: orbit / post / land / through (what she does at the end). |
| `beats[].lead.give` | `object` | - | - | hold: give ground back toward a place. |
| `beats[].lead.give.standoff` | `number` | `260` | - | Distance kept (m). |
| `beats[].lead.give.to` | `string` | - | - | The place. |
| `beats[].lead.intercept` | `bool` | `true` | - | A hold post: false keeps her on the post (no intercept). |
| `beats[].lead.land` | `bool` | `false` | - | Lands at the end. |
| `beats[].lead.mode` | `string` | `"hold"` | one of `route`, `climb`, `flee`, `fight`, `hold`, `ring`, `plan` | route / climb / flee: NOE to "to"; fight: jump mode on the spot; hold; ring: round a group; plan: the flight route system. |
| `beats[].lead.no_retreat` | `bool` | `false` | - | Never falls back. |
| `beats[].lead.pick_up` | `bool` | `false` | - | A long route joined wherever she is on it. |
| `beats[].lead.ring_dir` | `array<number>` or `string` | - | - | ring: [x, z] side, or "back" (behind the group's columns). |
| `beats[].lead.ring_dir[]` | `number` | - | - | A direction component. |
| `beats[].lead.short_of` | `object` | - | - | Stop short of a pilot's position. |
| `beats[].lead.short_of.left` | `number` | `3000` | - | Metres left. |
| `beats[].lead.short_of.min` | `number` | `30` | - | Least m/s. |
| `beats[].lead.short_of.while` | `string` | - | - | The pilot. A flight callsign (S1-S8, ME, KU, 01-03, C5-C8...: the story's flight[].cs). |
| `beats[].lead.speed` | `number` | `90` | - | Cruise (m/s; plan 120). |
| `beats[].lead.standoff` | `number` | `250` | - | ring: the ring's radius round the group (m; plan 0). |
| `beats[].lead.stop` | `number` | `0` | - | Stops this short of the point (m). |
| `beats[].lead.to` | `string` or `array<number>` | - | - | Where she goes. A place: [x, z] m, a story point name, a zone place name, "farm:x,z", "@waypoint" / "@front", or a sortie placeholder (role:..., @next...). |
| `beats[].lead.to[]` | `number` | - | - | A coordinate (m). |
| `beats[].lead.via` | `array` | `[]` | - | Places flown through first. |
| `beats[].lead.via[]` | `string` or `array<number>` | - | - | A place. |
| `beats[].lead.via[][]` | `number` | - | - | A coordinate (m). |
| `beats[].leader` | `string` | - | - | Who leads when started here. |
| `beats[].leak` | `array<string>` | - | - | Pilots already run dry when started here. |
| `beats[].leak[]` | `string` | - | - | A flight callsign (S1-S8, ME, KU, 01-03, C5-C8...: the story's flight[].cs). |
| `beats[].leash` | `bool` | `false` | - | The fall-in calls and override also act in a hold beat. |
| `beats[].line_posts` | `bool` | `true` | - | The flight takes firing posts along the line in a hold. |
| `beats[].listen` | `bool` | `false` | - | The drill counts only once its first line has been heard. |
| `beats[].live` | `object` | - | - | Objective key counting down: the group's distance to the line and how far it's been thinned. |
| `beats[].live.goal` | `number` | - | - | Thinning goal (%). |
| `beats[].live.group` | `string` | - | - | The group. |
| `beats[].live.line` | `string` | - | - | A line in story.lines. |
| `beats[].lulls` | `object` | - | - | Banter in quiet moments: lines that go out when nothing's near. |
| `beats[].lulls._<comment>` | `any` | - | - | A comment: not read. |
| `beats[].lulls.after` | `number` | `4` | at least 0 | Quiet seconds before a lull line. |
| `beats[].lulls.calm` | `number` | `450` | at least 0 | No BETA within this (m). |
| `beats[].lulls.roll` | `number` | `0` | at least 0 | No formation rolling in within this, its contact call not yet out (m). |
| `beats[].lulls.say` | `array<object>` | `[]` | - | The lull lines, in order. |
| `beats[].lulls.say[]` | `object` | - | - | One lull exchange. |
| `beats[].lulls.say[].after` | `number` | - | at least 0 | This exchange's own after (over the lulls block's). |
| `beats[].lulls.say[].calm` | `number` | - | at least 0 | This exchange's own calm (over the lulls block's). |
| `beats[].lulls.say[].from` | `number` | `0` | at least 0 | Least seconds into the beat. |
| `beats[].lulls.say[].ids` | `array<string>` | required | - | The lines said in order. |
| `beats[].lulls.say[].ids[]` | `string` | - | - | A line id. |
| `beats[].lulls.say[].needs` | `string` | - | - | A condition that must be true: "`said:<line>`", "landed" or a when: condition. |
| `beats[].lulls.say[].roll` | `number` | - | at least 0 | This exchange's own roll (m). |
| `beats[].lulls.say[].short` | `array<string>` | - | - | The shorter version said when the whole wouldn't be out before the next story line. |
| `beats[].lulls.say[].short[]` | `string` | - | - | A line id. |
| `beats[].lulls.say[].soon` | `number` | - | at least 0 | This exchange's own soon (over the lulls block's). |
| `beats[].lulls.say[].until` | `string` | - | - | Once this condition is true the exchange is skipped. |
| `beats[].lulls.soon` | `number` | `6` | at least 0 | Least seconds into the beat. |
| `beats[].marker` | `string` | - | one of `spot`, `near`, `route` | The waypoint marker's kind (default: inferred from until). |
| `beats[].marker_goal` | `array<number>` | - | - | [m up(, x, z)]: the goal mark inside a near area. |
| `beats[].marker_goal[]` | `number` | - | - | Height, then x, z (m). |
| `beats[].marker_label` | `string` | - | - | The marker's label. |
| `beats[].marker_r` | `number` | - | at least 0 | The marker's radius (m). |
| `beats[].marker_say` | `string` or `array` | - | - | A line designating the marker: an id, or [id, s \| "cue"]. |
| `beats[].marker_say[]` | `string` or `number` | - | - | The line id, then s or "cue". |
| `beats[].max` | `number` | `120` | at least 0 | An epilogue beat's longest run before the story ends (s). |
| `beats[].me_db` | `number` | `0` | - | Volume boost for the player's own lines this beat (dB). |
| `beats[].me_duck` | `number` | `0` | - | Ducking under the player's lines this beat (dB). |
| `beats[].merge[]` | `string` | - | - | A tag. |
| `beats[].nag` | `object` | - | - | A line repeated while the player hasn't done what the beat asks. |
| `beats[].nag.agl` | `number` | `60` | at least 0 | "high": height over the ground (m). |
| `beats[].nag.every` | `number` | `20` | at least 0 | Seconds between nags. |
| `beats[].nag.if` | `string` | `""` | one of `grounded`, `far`, `high` | The condition (on the ground / far from the lead / too high). |
| `beats[].nag.r` | `number` | `700` | at least 0 | "far": distance from the lead (m). |
| `beats[].nag.say` | `string` | required | - | The line id. |
| `beats[].near_c` | `array<number>` | - | - | [x, z] centre for a "near:" waypoint. |
| `beats[].near_c[]` | `number` | - | - | A coordinate (m). |
| `beats[].near_r` | `number` | - | at least 0 | Radius for a "near:" waypoint (m). |
| `beats[].next` | `string` | `""` | - | The beat that follows when an until condition is met (empty: the story waits). |
| `beats[].no_drift` | `bool` | `false` | - | No drift calls this beat. |
| `beats[].no_follow` | `bool` | `false` | - | No fall-in calls or slave override this beat. |
| `beats[].no_mark` | `bool` | `false` | - | No waypoint marker this beat. |
| `beats[].note` | `string` | - | - | An objective note line. |
| `beats[].objective` | `string` | - | - | The HUD objective text from this beat on. |
| `beats[].pilot` | `string` | - | - | The --auto=story test pilot's mode this beat (tests only). |
| `beats[].plan_label` | `string` | - | - | The waypoint's name on the HUD / tac map for this beat. |
| `beats[].post_nudge` | `object` | - | - | Calls to take up the perimeter post. |
| `beats[].post_nudge._<comment>` | `any` | - | - | A comment: not read. |
| `beats[].post_nudge.after` | `number` | `5` | at least 0 | Seconds before the first call. |
| `beats[].post_nudge.every` | `number` | `10` | at least 0 | Seconds between calls. |
| `beats[].post_nudge.say` | `string` or `array<string>` | - | - | The call(s). |
| `beats[].post_nudge.say[]` | `string` | - | - | A line id. |
| `beats[].range` | `string` | `""` | - | The range group the test pilot shoots at. |
| `beats[].reprieves` | `int` | `1` | at least 0 | With decoys: laser shots a decoy survives. |
| `beats[].rescue` | `string` | `""` | - | A beat to go to when the player is downed (the rescue). |
| `beats[].rescue_hold` | `bool` | `false` | - | Holds the rescue system from this beat on. |
| `beats[].reveal` | `array<string>` | - | - | Sortie: Laser-class groups revealed on entering. |
| `beats[].reveal[]` | `string` | - | - | A group. |
| `beats[].show_km` | `bool` | `true` | - | Show the distance to the waypoint as the objective key (when no key or timer). |
| `beats[].skill` | `object` | - | - | Skill overrides applied when started here (as the skill cue). |
| `beats[].skill.damp` | `number` | - | at least 0 | As story.flight[].skill.damp. |
| `beats[].skill.drift` | `number` | - | at least 0 | As story.flight[].skill.drift. |
| `beats[].skill.fight_accel` | `number` | - | at least 0 | As story.flight[].skill.fight_accel. |
| `beats[].skill.freeze` | `number` | - | at least 0 | As story.flight[].skill.freeze. |
| `beats[].skill.hesitate` | `number` | - | at least 0 | As story.flight[].skill.hesitate. |
| `beats[].skill.order_lag` | `number` | - | at least 0 | As story.flight[].skill.order_lag. |
| `beats[].skill.react` | `number` | - | at least 0 | As story.flight[].skill.react. |
| `beats[].skill.steer` | `number` | - | at least 0 | As story.flight[].skill.steer. |
| `beats[].skip_lead` | `object` | - | - | A lead order used when the story is started at this beat. |
| `beats[].skip_lead.accel` | `number` | `0` | - | Acceleration (m/s^2; 0: the default). |
| `beats[].skip_lead.agl` | `number` | `12` | - | NOE height (m). |
| `beats[].skip_lead.ahead` | `bool` | `false` | - | Joined from off to the side: the next point ahead. |
| `beats[].skip_lead.approach` | `object` | - | - | Ease in near the point. |
| `beats[].skip_lead.approach.hold` | `any` | - | - | Hold at the point. |
| `beats[].skip_lead.approach.k` | `number` | `0.15` | - | Slow-down factor. |
| `beats[].skip_lead.approach.min` | `number` | `40` | - | Least speed (m/s). |
| `beats[].skip_lead.approach.r` | `number` | `300` | - | Ease in within this (m). |
| `beats[].skip_lead.approach.stay` | `bool` | `false` | - | Stay at the point after arriving. |
| `beats[].skip_lead.end` | `string` | `"orbit"` | one of `orbit`, `post`, `land`, `through` | plan: orbit / post / land / through (what she does at the end). |
| `beats[].skip_lead.give` | `object` | - | - | hold: give ground back toward a place. |
| `beats[].skip_lead.give.standoff` | `number` | `260` | - | Distance kept (m). |
| `beats[].skip_lead.give.to` | `string` | - | - | The place. |
| `beats[].skip_lead.intercept` | `bool` | `true` | - | A hold post: false keeps her on the post (no intercept). |
| `beats[].skip_lead.land` | `bool` | `false` | - | Lands at the end. |
| `beats[].skip_lead.mode` | `string` | `"hold"` | one of `route`, `climb`, `flee`, `fight`, `hold`, `ring`, `plan` | route / climb / flee: NOE to "to"; fight: jump mode on the spot; hold; ring: round a group; plan: the flight route system. |
| `beats[].skip_lead.no_retreat` | `bool` | `false` | - | Never falls back. |
| `beats[].skip_lead.pick_up` | `bool` | `false` | - | A long route joined wherever she is on it. |
| `beats[].skip_lead.ring_dir` | `array<number>` or `string` | - | - | ring: [x, z] side, or "back" (behind the group's columns). |
| `beats[].skip_lead.ring_dir[]` | `number` | - | - | A direction component. |
| `beats[].skip_lead.short_of` | `object` | - | - | Stop short of a pilot's position. |
| `beats[].skip_lead.short_of.left` | `number` | `3000` | - | Metres left. |
| `beats[].skip_lead.short_of.min` | `number` | `30` | - | Least m/s. |
| `beats[].skip_lead.short_of.while` | `string` | - | - | The pilot. A flight callsign (S1-S8, ME, KU, 01-03, C5-C8...: the story's flight[].cs). |
| `beats[].skip_lead.speed` | `number` | `90` | - | Cruise (m/s; plan 120). |
| `beats[].skip_lead.standoff` | `number` | `250` | - | ring: the ring's radius round the group (m; plan 0). |
| `beats[].skip_lead.stop` | `number` | `0` | - | Stops this short of the point (m). |
| `beats[].skip_lead.to` | `string` or `array<number>` | - | - | Where she goes. A place: [x, z] m, a story point name, a zone place name, "farm:x,z", "@waypoint" / "@front", or a sortie placeholder (role:..., @next...). |
| `beats[].skip_lead.to[]` | `number` | - | - | A coordinate (m). |
| `beats[].skip_lead.via` | `array` | `[]` | - | Places flown through first. |
| `beats[].skip_lead.via[]` | `string` or `array<number>` | - | - | A place. |
| `beats[].skip_lead.via[][]` | `number` | - | - | A coordinate (m). |
| `beats[].start` | `string` or `array<number>` | `"base"` | - | Where the flight is put when the story starts at this beat (--beat / debug scenes). |
| `beats[].start[]` | `number` | - | - | A coordinate (m). |
| `beats[].start_heading` | `string` or `array<number>` | - | - | Faced when started here (default: the start). |
| `beats[].start_heading[]` | `number` | - | - | A coordinate (m). |
| `beats[].stay_down` | `bool` | `false` | - | The player can't get up again this beat (downs don't kill). |
| `beats[].story_radio` | `bool` | `false` | - | Only story lines on the radio this beat (barks muted). |
| `beats[].stragglers` | `bool` | `false` | - | The last of the BETA keep coming on (host). |
| `beats[].stray` | `object` | - | - | THE STRAY: the player too far from a pilot too long: Tank-class come for them and their jump units are wrecked. |
| `beats[].stray.after` | `number` | `3` | at least 0 | Seconds out before the call. |
| `beats[].stray.from` | `string` | - | - | Whose distance counts. A flight callsign (S1-S8, ME, KU, 01-03, C5-C8...: the story's flight[].cs). |
| `beats[].stray.line` | `string` | - | - | The pilot's line after it. |
| `beats[].stray.me` | `string` | - | - | The player's own line as it happens. |
| `beats[].stray.r` | `number` | `350` | at least 0 | Distance that counts as straying (m). |
| `beats[].tally` | `array<number>` | - | - | [before, of]: the objective counts kills from "before" up to "of". |
| `beats[].tally[]` | `number` | - | - | A count. |
| `beats[].tally_cleared` | `bool` | `false` | - | With until.cleared: the objective shows how many of the groups are down. |
| `beats[].timer` | `number` | - | at least 0 | A countdown on the HUD (s); until "timer" moves on when it runs out. |
| `beats[].timer_calls` | `object` | - | - | {seconds left: line}: lines at those marks of the timer. |
| `beats[].timer_calls.<seconds>` | `string` | - | - | A line id. |
| `beats[].until` | `object` | - | - | What ends the beat (any one condition met goes to "next", unless it names its own beat). |
| `beats[].until.after_dead` | `array` | - | - | [callsign, s]: s seconds after that pilot died. |
| `beats[].until.after_dead[]` | `any` | - | - | An element (see the key above). |
| `beats[].until.airborne` | `any` | - | - | The player is in the air. |
| `beats[].until.all_cues` | `bool` or `int` | - | - | Every cue (true) or this many must have fired first. |
| `beats[].until.allies_at` | `array` | - | - | Sortie: [group, place, r]: one of them got there. |
| `beats[].until.allies_at[]` | `any` | - | - | An element (see the key above). |
| `beats[].until.allies_at[][]` | `int` | - | - | One element of allies_at (see that key). |
| `beats[].until.allies_lost` | `array` | - | - | Sortie: [group, beat]: all of them dead: that beat. |
| `beats[].until.allies_lost[]` | `any` | - | - | An element (see the key above). |
| `beats[].until.alpha_gone` | `any` | - | - | Drift ambush: the alpha squad gone. |
| `beats[].until.armed` | `any` | - | - | Both weapon groups ARMED. |
| `beats[].until.arms_armed` | `any` | - | - | The hand guns ARMED. |
| `beats[].until.arrive` | `number` | - | - | The lead within this of her point (m). |
| `beats[].until.assisted` | `number` | - | - | m in jump mode with terrain assist. |
| `beats[].until.boarded` | `number` | - | - | Everyone boarded, radio quiet s. |
| `beats[].until.bombs_done` | `any` | - | - | Sortie: the bombing's done. |
| `beats[].until.bout_ready` | `any` | - | - | The bout's machines on their start lines. |
| `beats[].until.breach_to` | `string` | - | - | Evac: the wall breached: that beat. |
| `beats[].until.breakdown_done` | `any` | - | - | Evac: the breakdown scene done. |
| `beats[].until.card` | `number` | - | - | Controls card up s. |
| `beats[].until.carpet_done` | `number` | - | - | Sortie: s since the carpet bombing. |
| `beats[].until.cleared` | `array` | - | - | [group or [groups], fraction]: down to that fraction alive. |
| `beats[].until.cleared[]` | `any` | - | - | An element (see the key above). |
| `beats[].until.cleared[][]` | `string` | - | - | One element of cleared (see that key). |
| `beats[].until.climbed` | `number` | - | - | Up on the units m over the ground. |
| `beats[].until.convoy_done` | `any` | - | - | Resupply: the convoy packed / gone / lost. |
| `beats[].until.convoy_lost` | `string` | - | - | Resupply: the convoy lost: that beat. |
| `beats[].until.convoy_open` | `any` | - | - | Resupply: the frame is up. |
| `beats[].until.convoy_out` | `any` | - | - | Evac: the convoy out. |
| `beats[].until.convoy_rolling` | `any` | - | - | Evac: the convoy rolling. |
| `beats[].until.cues` | `number` | - | - | Every cue fired, every line said, then this many s. |
| `beats[].until.dodged` | `any` | - | - | An Alt dash / jink. |
| `beats[].until.down` | `number` | - | - | On the legs s. |
| `beats[].until.downed` | `string` | - | - | The player downed: go to this beat. |
| `beats[].until.drop_landed` | `any` | - | - | Resupply: the last salvo down. |
| `beats[].until.drop_lost` | `string` | - | - | Resupply: the drop lost: that beat. |
| `beats[].until.drop_secured` | `int` | - | - | Resupply: n canisters opened. |
| `beats[].until.drop_secured_new` | `int` | - | - | Resupply: n opened since the beat began. |
| `beats[].until.evac_out` | `any` | - | - | Evac: everyone out. |
| `beats[].until.evac_released` | `any` | - | - | Evac: released. |
| `beats[].until.evac_t` | `number` | - | - | Evac: s since it began. |
| `beats[].until.facing` | `array` | - | - | [group, deg]: in jump mode facing the group within deg. |
| `beats[].until.facing[]` | `any` | - | - | An element (see the key above). |
| `beats[].until.flight_down` | `number` | - | - | Landed at the waypoint, wing on its hardstands, radio quiet s. |
| `beats[].until.flight_rearmed` | `any` | - | - | Resupply: the whole flight rearmed at the frames. |
| `beats[].until.fob_lost` | `string` | - | - | Resupply: the FOB lost: that beat. |
| `beats[].until.fort_down` | `any` | - | - | Sortie: every Fort-class sent marching is dead. |
| `beats[].until.found` | `number` | - | - | Sortie: the Laser-class found by eye (m). |
| `beats[].until.found_to` | `string` | - | - | Sortie: the beat finding them goes to. |
| `beats[].until.gone` | `array` | - | - | [group, fraction, beat]: the group already down to that fraction: go to that beat. |
| `beats[].until.gone[]` | `any` | - | - | An element (see the key above). |
| `beats[].until.haf` | `any` | - | - | The player is in HAF. |
| `beats[].until.hangar` | `any` | - | - | Sortie: the flight on its hangar plates. |
| `beats[].until.he` | `array` | - | - | [group, n]: 120 mm HE fired and n targets down. |
| `beats[].until.he[]` | `any` | - | - | An element (see the key above). |
| `beats[].until.heavy_dead` | `any` | - | - | Sortie: every Heavy Laser-class dead (or [x, z]: those within 900 m). |
| `beats[].until.heavy_dead[]` | `any` | - | - | An element (see the key above). |
| `beats[].until.heavy_one` | `int` | - | - | Sortie: n raised Heavy Laser-class dead. |
| `beats[].until.hopped` | `any` | - | - | A jump on the legs. |
| `beats[].until.hover` | `number` | - | - | Held jump mode for s. |
| `beats[].until.hunt_clear` | `any` | - | - | Hunt: every target cleared. |
| `beats[].until.hunt_recall` | `any` | - | - | Hunt: recalled. |
| `beats[].until.in_bays` | `number` | - | - | Walk-in done, radio quiet s. |
| `beats[].until.in_drift` | `any` | - | - | Drift ambush: in the drift. |
| `beats[].until.kills` | `int` | - | - | This many BETA killed since the beat began. |
| `beats[].until.landed` | `number` | - | - | Standing on the legs, stopped, within m of the waypoint. |
| `beats[].until.lasers_dead` | `string` | - | - | Every Laser-class of that group dead. |
| `beats[].until.look` | `object` | - | - | {yaw, pitch}: turned / aimed that many degrees in all. |
| `beats[].until.look.pitch` | `number` | - | at least 0 | Degrees of aim pitch. |
| `beats[].until.look.yaw` | `number` | - | at least 0 | Degrees of hull turn. |
| `beats[].until.low` | `number` | - | - | Out of HAF and under m over the ground. |
| `beats[].until.min_t` | `number` | - | - | Nothing ends it before this many seconds. |
| `beats[].until.near` | `number` | - | - | The player within this of the waypoint (m). |
| `beats[].until.near_line` | `array` | - | - | [group(s), place, m(, beat)]: any of them within m of the place. |
| `beats[].until.near_line[]` | `any` | - | - | An element (see the key above). |
| `beats[].until.on_deck` | `any` | - | - | The carrier deck landing done. |
| `beats[].until.package_lost` | `number` | - | - | Sortie: s after the bomber package was lost. |
| `beats[].until.paint_over` | `any` | - | - | The paint exercise is over. |
| `beats[].until.past_line` | `array` | - | - | [group(s), line, beat]: any of them past the line: that beat. |
| `beats[].until.past_line[]` | `any` | - | - | An element (see the key above). |
| `beats[].until.pintles` | `any` | - | - | Shoulder cannons selected. |
| `beats[].until.pivoted` | `int` | - | - | n pivot burns. |
| `beats[].until.posted` | `number` | - | - | The player on their post within this (m). |
| `beats[].until.posted_after` | `number` | - | - | "posted" counts only after this many s. |
| `beats[].until.r` | `number` | - | - | Radius for flight_down (m, default 30). |
| `beats[].until.ran` | `number` | - | - | Skimmed s on Shift. |
| `beats[].until.recalled` | `string` | - | - | Sortie: recalled: that beat. |
| `beats[].until.relief` | `string` or `any` | - | - | Sortie: the relief done (a string: the beat when on station). |
| `beats[].until.reloaded` | `any` | - | - | A magazine change. |
| `beats[].until.requires_dead` | `array<string>` | - | - | Nothing ends it while any of these pilots is alive. |
| `beats[].until.requires_dead[]` | `any` | - | - | An element (see the key above). |
| `beats[].until.road_clear` | `any` | - | - | Evac: the road clear. |
| `beats[].until.rolled_for` | `number` | - | - | Evac: rolled for s. |
| `beats[].until.ships_out` | `any` | - | - | Evac: the ships out. |
| `beats[].until.sim_over` | `any` | - | - | The sim bout is over. |
| `beats[].until.slip` | `object` | - | - | Sortie: {p, at, to}: a chance roll to slip to a beat. |
| `beats[].until.slip.at` | `number` | - | - | Seconds into the beat. |
| `beats[].until.slip.p` | `number` | - | 0 to 1 | Chance it slips. |
| `beats[].until.slip.to` | `string` | - | - | The beat it slips to. |
| `beats[].until.slow` | `number` | - | - | Walked m with the steady walk. |
| `beats[].until.squad_lost` | `string` | - | - | Drift ambush: the squad lost: that beat. |
| `beats[].until.strike_drop` | `any` | - | - | Hunt: the strike's drop. |
| `beats[].until.supply` | `object` | - | - | Sortie: {ok, low, ammo, prop}: beats by whether the flight is low on supply. |
| `beats[].until.supply.ammo` | `number` | - | 0 to 1 | Low under this share of rounds. |
| `beats[].until.supply.low` | `string` | - | - | Beat when low. |
| `beats[].until.supply.ok` | `string` | - | - | Beat when supplied. |
| `beats[].until.supply.prop` | `number` | - | 0 to 100 | Low under this propellant %. |
| `beats[].until.t` | `number` | - | - | After this many seconds. |
| `beats[].until.tagged` | `array` | - | - | [group, n]: n range targets down. |
| `beats[].until.tagged[]` | `any` | - | - | An element (see the key above). |
| `beats[].until.timer` | `any` | - | - | The beat's timer ran out. |
| `beats[].until.town_empty` | `any` | - | - | Evac: the town empty. |
| `beats[].until.trapped_done` | `any` | - | - | Evac: the trapped scene done. |
| `beats[].until.tsf_breaking` | `any` | - | - | TSF fight: they break. |
| `beats[].until.tsf_contact` | `any` | - | - | TSF fight: contact. |
| `beats[].until.tsf_down` | `any` | - | - | TSF fight: all down. |
| `beats[].until.tsf_escaped` | `any` | - | - | TSF fight: they escaped. |
| `beats[].until.tsf_escaped_to` | `string` | - | - | TSF fight: the beat for tsf_escaped. |
| `beats[].until.tsf_gone` | `any` | - | - | TSF fight: none left on the field. |
| `beats[].until.tsf_gone_to` | `string` | - | - | TSF fight: the beat for tsf_gone. |
| `beats[].until.tsf_left` | `any` | - | - | TSF fight: they left. |
| `beats[].until.tsf_left_to` | `string` | - | - | TSF fight: the beat for tsf_left. |
| `beats[].until.wall_lost` | `string` | - | - | Evac: the wall lost: that beat. |
| `beats[].until.wall_lost_after` | `number` | - | - | Evac: wall_lost only after s. |
| `beats[].until.winddown` | `any` | - | - | Sortie: the wind-down talk over and on deck. |
| `beats[].until.window` | `array` | - | - | Sortie: [group, frac]: the artillery window open. |
| `beats[].until.window[]` | `any` | - | - | An element (see the key above). |
| `beats[].until.zoomed` | `number` | - | - | Zoom up s. |
| `beats[].watch_post` | `bool` | `false` | - | Test pilot: stand on the perimeter post in a watch beat. |
| `beats[].waypoint` | `string` or `array<number>` | `"lead"` | - | The HUD waypoint: a place, or lead / `group:<g>` / `mass:<g>` / `near:<spec>` / `alive:<g>` / `lasers:<g>` / `tracked:<g>` / fort:marching. |
| `beats[].waypoint[]` | `number` | - | - | A coordinate (m). |
| `beats[].cues[][]` | `any` | - | - | One position of a cue: [0] time (s), [1] kind, [2] on: the kind's arguments (numbers, names, points, lists or objects). |
| `beats[].cues[][][]` | `any` | - | - | An item of a list argument: a point's coordinate, a name, a point [x, z], or (heavy_raise) one Heavy Laser-class. |
| `beats[].cues[][][][]` | `number` | - | - | A coordinate (m). |
| `beats[].cues[][][].x` | `number` | `0` | - | heavy_raise: its world x (m). |
| `beats[].cues[][][].z` | `number` | `0` | - | heavy_raise: its world z (m). |
| `beats[].cues[][][].first` | `number` | `2` | - | heavy_raise: seconds to its first charge. |
| `beats[].cues[][][].fort` | `array<number>` | - | - | heavy_raise: [x, z] of a Fort-class guarding it (none: no guard). |
| `beats[].cues[][][].fort[]` | `number` | - | - | A coordinate (m). |
| `beats[].cues[][][].fort_wake` | `number` | `1200` | - | heavy_raise: the guard wakes when a pilot is this close (m; 0 awake). |
| `beats[].cues[][][].wall` | `bool` | `false` | - | heavy_raise: this Heavy Laser-class goes for THE SEAWALL's wall before A-10s and ships. |
| `beats[].cues[][][].rise` | `number` | `0` | - | heavy_raise: seconds it takes to come up out of the water (0: there at once). |

<a id="sorties-type"></a>

### Sortie types: `data/sorties/<type>/sortie.json`

- **Path:** `data/sorties/<type>/sortie.json`
- **Status:** content
- **Patchable:** yes
- **Multiplayer key:** yes
- **New files:** yes
- **Read by:** `scripts/sortie_gen.gd:definition`, `scripts/sortie_gen.gd:roll`, `scripts/sortie_gen.gd:compile`, `scripts/sortie_gen.gd:grade_table`, `scripts/sortie_grade.gd:roll_for`, `scripts/sortie_grade.gd:final`, `scripts/custom_missions/variant.gd:capabilities`, `scripts/mission_board.gd:board_grade`, `scripts/flight_two.gd:plan`
- **Docs:** `tools/mission_kit/OPERATIONS.md#missions-and-what-each-can-change`

A modular sortie: its stages (each rolls one piece), its difficulty grades, its fixed mission and story keys and the rules that shape the rolled mission (director waves, march, sea, wave line, evacuation, strains...). A mission file with "sortie": "`<type>`" flies it; every machine rolls and compiles the same mission from the seed.

Notes:

- A type with "base" takes every key it lacks from the base type (story and mission merged key by key) and the base's pieces for stages it has no file for.
- The compiled mission is built at prime time: the type's "mission" keys, then each stage's rolled piece, then the grade's knobs, then the shared rules (convoy ambush, Destroyer-class budget).
- mission.* and story.* keys are the mission file's and the story's own languages (see those entries); only their top keys are listed here.
- briefing_open / briefing_close / pack_briefing steps use the mission briefing step language, nest_formations the mission formation language, allies_extra the allies language: only the keys the game's files use are listed under them.
- Grade-letter keys (`<grade>`) are D, C, B, A, S; the board shows grades.order and hides allowed: false ones.
- Validator: --mission=`<id>` --sortie-validate (SortieGen.check) walks every combination and lists what breaks.

Example:

```json
{
  "grades": {
    "B": {
      "beta": {
        "count": 1.3
      },
      "director": {
        "pace": {
          "hold": {
            "every": 35
          }
        }
      }
    }
  }
}
```

| Key | Type | Default | Range | Meaning |
|---|---|---|---|---|
| `_<comment>` | `any` | - | - | A comment: not read. |
| `abort_stages` | `array<string>` | - | - | Stages during which a bingo / no-ammo abort can happen. |
| `abort_stages[]` | `id` | - | - | A stage id. |
| `allies_extra` | `array<object>` | - | - | Allied groups added on top of the mission's. |
| `allies_extra[]` | `object` | - | - | One allied group (tanks, guns, aircraft...). |
| `allies_extra[].at` | `string` or `array<number>` | - | - | Where it stands: A place: [x, z] in metres, or "`role:<path>`" (the zone's role table), a story point name, or a placeholder (@prev_exit ...). |
| `allies_extra[].count` | `int` | `1` | at least 1 | How many units. |
| `allies_extra[].face` | `number` or `string` | `0` | - | Facing in degrees (0 = north; at a front that faces elsewhere the front's yaw is added). |
| `allies_extra[].leash` | `number` | - | - | How far a walking machine may stray from its post (m). |
| `allies_extra[].name` | `string` | - | - | The group's name: cues give it orders by it. |
| `allies_extra[].offset` | `array<number>` | - | - | [x, z] offset in its facing frame (m). |
| `allies_extra[].offset[]` | `number` | - | - | Offset (m). |
| `allies_extra[].orders` | `string` | - | one of `hold`, `advance`, `retreat`, `fire_at`, `patrol` | Its first orders. |
| `allies_extra[].spacing` | `number` | - | at least 0 | Gap between units (m). |
| `allies_extra[].type` | `string` | required | - | Unit type, a key of data/allies.json (mbt, ifv, a10, bus ...). |
| `base` | `id` | - | - | Another type this one is built on: every key it lacks comes from the base (story and mission merged key by key); its pieces fall back to the base's. |
| `beta_trials` | `object` | - | - | Test-only BETA trials, flown when a roll forces `beta:<id>`. |
| `beta_trials.<id>` | `object` | - | - | One trial. |
| `beta_trials.<id>.k` | `number` | - | at least 0 | Multiplies the BETA counts. |
| `beta_trials.<id>.keep` | `array<string>` | - | - | Groups left as they are. |
| `beta_trials.<id>.keep[]` | `string` | - | - | A formation group. |
| `briefing_close` | `array<object>` | - | - | Briefing steps after the pieces' own. |
| `briefing_close[]` | `object` | - | - | One briefing step: a voiced line with what it draws on the map. |
| `briefing_close[].do` | `array<object>` | - | - | Map elements drawn from this step on. |
| `briefing_close[].do[]` | `object` | - | - | One map element; "t" picks the kind. |
| `briefing_close[].do[].at` | `string` or `array<number>` | - | - | A place: [x, z] in metres, or "`role:<path>`" (the zone's role table), a story point name, or a placeholder (@prev_exit ...). (mark, note, area, ally, objective, laser, beta) |
| `briefing_close[].do[].col` | `string` | - | one of `amber`, `cyan`, `red`, `laser`, `ally`, `green`, `white` | Colour. |
| `briefing_close[].do[].delay` | `number` | `0` | at least 0 | Seconds into the step before it draws. |
| `briefing_close[].do[].dx` | `number` | - | - | kind note: label nudge across (px). |
| `briefing_close[].do[].dy` | `number` | - | - | kind note: label nudge down (px). |
| `briefing_close[].do[].id` | `string` | - | - | The element's id (for "clear"). |
| `briefing_close[].do[].ids` | `array<string>` | - | - | kind clear: the ids taken off the map. |
| `briefing_close[].do[].ids[]` | `string` | - | - | An element id. |
| `briefing_close[].do[].t` | `string` | required | one of `route`, `mark`, `beta`, `advance`, `laser`, `ally`, `objective`, `note`, `area`, `bombers`, `clear`, `horde`, `est`, `sat`, `hunt_breaches`, `hunt_targets`, `hunt_sectors` | The element's kind (hunt_*: a SEARCH AND DESTROY sortie's own marks, filled in by the compile). |
| `briefing_close[].do[].text` | `string` | - | - | kind note: its text. |
| `briefing_close[].en` | `string` | - | - | Subtitle text in English when the step has no recorded line. |
| `briefing_close[].ja` | `string` | - | - | Subtitle text in Japanese when the step has no recorded line. |
| `briefing_close[].line` | `string` | - | - | The voiced line's id in data/briefing_lines.json (a roll picks its _v2 / _v3 takes at random). |
| `briefing_close[].params` | `array<string>` | - | - | Mission "params" rows (by key) revealed and lit with this step. |
| `briefing_close[].params[]` | `string` | - | - | One params row key. |
| `briefing_close[].secs` | `number` | - | at least 0 | Least seconds on screen (default: the voice's length or a reading time). |
| `briefing_close[].title` | `string` | - | - | The step's caption on the map. |
| `briefing_open` | `array<object>` | - | - | Briefing steps before the pieces' own. |
| `briefing_open[]` | `object` | - | - | One briefing step: a voiced line with what it draws on the map. |
| `briefing_open[].cam` | `object` or `array` | - | - | Camera: [place, span m], [x, z, span m] or {fit, pad}. |
| `briefing_open[].cam.fit` | `array` | - | - | Places the camera frames together. |
| `briefing_open[].cam.fit[]` | `string` or `array<number>` | - | - | A place: [x, z] in metres, or "`role:<path>`" (the zone's role table), a story point name, or a placeholder (@prev_exit ...). |
| `briefing_open[].cam.fit[][]` | `number` | - | - | A coordinate (m). |
| `briefing_open[].cam.pad` | `number` | - | at least 0 | Margin round the framed places (m). |
| `briefing_open[].cam[]` | `any` | - | - | A camera list item: a place or a span in metres. |
| `briefing_open[].do` | `array<object>` | - | - | Map elements drawn from this step on. |
| `briefing_open[].do[]` | `object` | - | - | One map element; "t" picks the kind. |
| `briefing_open[].do[].at` | `string` or `array<number>` | - | - | A place: [x, z] in metres, or "`role:<path>`" (the zone's role table), a story point name, or a placeholder (@prev_exit ...). (mark, note, area, ally, objective, laser, beta) |
| `briefing_open[].do[].at[]` | `number` | - | - | A coordinate (m). |
| `briefing_open[].do[].col` | `string` | - | one of `amber`, `cyan`, `red`, `laser`, `ally`, `green`, `white` | Colour. |
| `briefing_open[].do[].dashed` | `bool` | `false` | - | kind route: a dashed line. |
| `briefing_open[].do[].delay` | `number` | `0` | at least 0 | Seconds into the step before it draws. |
| `briefing_open[].do[].dx` | `number` | - | - | kind note: label nudge across (px). |
| `briefing_open[].do[].dy` | `number` | - | - | kind note: label nudge down (px). |
| `briefing_open[].do[].every` | `number` | - | at least 0 | kind sat: seconds between passes. |
| `briefing_open[].do[].frames` | `int` | - | at least 1 | kind sat: satellite passes in the inset. |
| `briefing_open[].do[].from` | `string` or `array<number>` or `object` | - | - | kind advance / bombers: where the arrow starts (a place, or {p, dx, dz}). |
| `briefing_open[].do[].id` | `string` | - | - | The element's id (for "clear"). |
| `briefing_open[].do[].ids` | `array<string>` | - | - | kind clear: the ids taken off the map. |
| `briefing_open[].do[].ids[]` | `string` | - | - | An element id. |
| `briefing_open[].do[].keep` | `bool` | `false` | - | Stays bright on later steps. |
| `briefing_open[].do[].kind` | `string` | - | - | kind mark: cp, base, lz, rally or x; kind ally: flight or armour. |
| `briefing_open[].do[].label` | `string` | - | - | The element's label ({front_name} and other names are filled in). |
| `briefing_open[].do[].label_at` | `int` | - | at least 0 | kind route: the route point the label sits at. |
| `briefing_open[].do[].move` | `number` | - | - | kind horde: how far the wall advances toward "to" (0..1). |
| `briefing_open[].do[].pts` | `string` or `array` | - | - | kind route: the route's places in order (a "role:" list splices in). |
| `briefing_open[].do[].pts[]` | `string` or `array<number>` | - | - | A place: [x, z] in metres, or "`role:<path>`" (the zone's role table), a story point name, or a placeholder (@prev_exit ...). |
| `briefing_open[].do[].pts[][]` | `number` | - | - | A coordinate (m). |
| `briefing_open[].do[].r` | `number` | - | at least 0 | kind area / objective: radius (m). |
| `briefing_open[].do[].secs` | `number` | - | at least 0 | Seconds it takes to animate in. |
| `briefing_open[].do[].t` | `string` | required | one of `route`, `mark`, `beta`, `advance`, `laser`, `ally`, `objective`, `note`, `area`, `bombers`, `clear`, `horde`, `est`, `sat`, `hunt_breaches`, `hunt_targets`, `hunt_sectors` | The element's kind (hunt_*: a SEARCH AND DESTROY sortie's own marks, filled in by the compile). |
| `briefing_open[].do[].text` | `string` | - | - | kind note: its text. |
| `briefing_open[].do[].to` | `string` or `array<number>` | - | - | kind advance / bombers / beta / horde / sat: where it heads. |
| `briefing_open[].en` | `string` | - | - | Subtitle text in English when the step has no recorded line. |
| `briefing_open[].ja` | `string` | - | - | Subtitle text in Japanese when the step has no recorded line. |
| `briefing_open[].line` | `string` | - | - | The voiced line's id in data/briefing_lines.json (a roll picks its _v2 / _v3 takes at random). |
| `briefing_open[].params` | `array<string>` | - | - | Mission "params" rows (by key) revealed and lit with this step. |
| `briefing_open[].params[]` | `string` | - | - | One params row key. |
| `briefing_open[].secs` | `number` | - | at least 0 | Least seconds on screen (default: the voice's length or a reading time). |
| `briefing_open[].title` | `string` | - | - | The step's caption on the map. |
| `captain` | `object` | - | - | THE CAPTAIN'S WING: the captain flies with the flight (scripts/sortie_captain.gd); no game type has it. |
| `captain.cs` | `string` | `"KU"` | - | Her callsign. |
| `captain.dmg_k` | `number` | `1.0` | - | Damage she takes (x). |
| `captain.lines` | `object` | `{}` | - | Her lines by event. |
| `captain.press_k` | `number` | `0.0` | - | How hard she presses. |
| `captain.recall_at` | `number` | `0.5` | - | Hull share she's recalled at. |
| `captain.slot` | `number` | `11` | - | Her wing slot. |
| `captain.warn_at` | `number` | `0.65` | - | Hull share she warns at. |
| `clearings` | `object` | - | - | Bare ground per zone where the flight stands and holds. |
| `clearings.<zone>` | `array<object>` | - | - | That zone's clearings. |
| `clearings.<zone>[]` | `object` | - | - | One irregular clearing (Terrain.clear_blob). |
| `clearings.<zone>[].c` | `string` or `array<number>` | required | - | Its centre: A place: [x, z] in metres, or "`role:<path>`" (the zone's role table), a story point name, or a placeholder (@prev_exit ...). |
| `clearings.<zone>[].edge` | `number` | `50.0` | at least 0 | Soft edge (m). |
| `clearings.<zone>[].off` | `array<number>` | - | - | [x, z] offset from c (m). |
| `clearings.<zone>[].off[]` | `number` | - | - | Offset (m). |
| `clearings.<zone>[].r` | `number` | `150.0` | at least 0 | Radius (m). |
| `clearings.<zone>[].seed` | `int` | `0` | - | Shape seed. |
| `clearings.<zone>[].stretch` | `array<number>` | `[1.0, 1.0]` | - | [x, z] stretch. |
| `clearings.<zone>[].stretch[]` | `number` | - | at least 0 | Stretch. |
| `d_budget` | `object` | - | - | The type's Destroyer-class budget rules. |
| `d_budget._<comment>` | `any` | - | - | A comment: not read. |
| `d_budget.exempt` | `array<string>` | `[]` | - | Groups the budget leaves alone. |
| `d_budget.exempt[]` | `string` | - | - | A formation group. |
| `d_budget.wall_groups` | `array<string>` | `[]` | - | Groups that are the Destroyer walls (set pieces). |
| `d_budget.wall_groups[]` | `string` | - | - | A formation group. |
| `director` | `object` | - | - | THE WAVE DIRECTOR: waves of BETA sent at the line while a beat names a pace (compiled into the story's "director"; a grade's director goes over it key by key). |
| `director._<comment>` | `any` | - | - | A comment: not read. |
| `director.cap` | `int` | `5` | at least 0 | Most director formations awake at once. |
| `director.count` | `int` | `150` | at least 2 | BETA in each formation of the pool. |
| `director.default_pace` | `string` | - | - | The pace used when a beat says "director" with no pace of its own. |
| `director.destroyers` | `int` | `2` | at least 0 | Exact Destroyer-class in each formation. |
| `director.dir` | `array<number>` | - | - | [dx, dz] the way the waves come (default: the zone's front_dir). |
| `director.dir[]` | `number` | - | - | Direction part. |
| `director.dust` | `number` | `1.0` | at least 0 | Dust the formations raise (x). |
| `director.escort_d_free` | `bool` | `false` | - | Destroyer-class escorting a set piece don't count against the Destroyer budget. |
| `director.follow_on` | `object` | `{"pool": 4}` | - | Follow-on waves after a breach. |
| `director.follow_on._<comment>` | `any` | - | - | A comment: not read. |
| `director.follow_on.<wave key>` | `any` | - | - | Any wave key (count, destroyers, pool, mix, rx, rz, lasers_every, lasers, dust) as the director's own. |
| `director.follow_on.count` | `int` | `150` | at least 2 | BETA in each formation of the pool. |
| `director.follow_on.destroyers` | `int` | `2` | at least 0 | Exact Destroyer-class in each formation. |
| `director.follow_on.pool` | `int` | - | at least 0 | Formations in the pool (waves 6, trickle 8, stream 10, follow-on 4, packs 2). |
| `director.follow_on.rx` | `number` | `200.0` | at least 0 | Half width of each formation (m). |
| `director.follow_on.rz` | `number` | `110.0` | at least 0 | Half depth of each formation (m). |
| `director.follow_on.total` | `int` | - | at least 0 | Most follow-on BETA in all. |
| `director.hold` | `string` or `array<number>` | `"role:front.hold"` | - | Where the flight holds: A place: [x, z] in metres, or "`role:<path>`" (the zone's role table), a story point name, or a placeholder (@prev_exit ...). |
| `director.hold[]` | `number` | - | - | A coordinate (m). |
| `director.lanes` | `string` or `object` | - | - | The ways in, {id: {at, from}} or a role giving them (role:city.streams); a pace's stream names the open ones. |
| `director.lanes_to` | `string` or `array<number>` | - | - | The middle the lanes make for (default: hold). |
| `director.lasers` | `array<number>` | `[2, 3]` | - | [lo, hi] Laser-class in those formations. |
| `director.lasers[]` | `number` | - | - | Low or high count. |
| `director.lasers_every` | `int` | `0` | at least 0 | Every n-th formation carries Laser-class (0: none). |
| `director.line` | `string` or `array<number>` | `"role:front.c"` | - | The line the waves press: A place: [x, z] in metres, or "`role:<path>`" (the zone's role table), a story point name, or a placeholder (@prev_exit ...). |
| `director.line[]` | `number` | - | - | A coordinate (m). |
| `director.mix` | `object` | `{"tank": 0.62, "warrior": 0.3, "grappler": 0.08}` | - | Kind shares of the rest (Destroyer-class are set by "destroyers"). |
| `director.mix.destroyer` | `number` | - | at least 0 | Ignored here: "destroyers" sets them. |
| `director.mix.grappler` | `number` | - | at least 0 | Share of Grappler-class. |
| `director.mix.tank` | `number` | - | at least 0 | Share of Tank-class. |
| `director.mix.warrior` | `number` | - | at least 0 | Share of Soldier-class. |
| `director.mixes` | `array<object>` | - | - | Kind mixes the pool cycles through (in place of one mix). |
| `director.mixes[]` | `object` | - | - | One mix (tank, warrior, grappler shares). |
| `director.mixes[].grappler` | `number` | - | at least 0 | Share of Grappler-class. |
| `director.mixes[].tank` | `number` | - | at least 0 | Share of Tank-class. |
| `director.mixes[].warrior` | `number` | - | at least 0 | Share of Soldier-class. |
| `director.pace` | `object` | - | - | The paces by id (a beat's "director" names one). |
| `director.pace.<pace>` | `object` | - | - | One pace: how the waves come while a beat names it (beat "director"). |
| `director.pace.<pace>._<comment>` | `any` | - | - | A comment: not read. |
| `director.pace.<pace>.active_cap` | `int` | - | at least 0 | Most BETA simulated at once during this pace. |
| `director.pace.<pace>.arrive` | `array<number>` | `[2400.0, 3000.0]` | - | [near, far] m out from the target where a wave forms. |
| `director.pace.<pace>.arrive[]` | `number` | - | at least 0 | Distance (m). |
| `director.pace.<pace>.break_k` | `number` | `0.4` | 0 to 1 | It breaks once this share of it is alive. |
| `director.pace.<pace>.break_r` | `number` | `0` | at least 0 | A wave this close to the line may break (0: off) (m). |
| `director.pace.<pace>.break_s` | `number` | `20.0` | at least 0 | Seconds at the line before it breaks. |
| `director.pace.<pace>.calls` | `object` | - | - | Radio lines by wave number. |
| `director.pace.<pace>.calls.<n>` | `string` | - | - | Line said as wave n comes. |
| `director.pace.<pace>.charge` | `number` | - | at least 0 | Speed of the final charge (m/s). |
| `director.pace.<pace>.charge_to` | `number` | `600.0` | at least 0 | Distance from the target where the charge starts (m). |
| `director.pace.<pace>.every` | `number` | `45.0` | at least 0 | Seconds between waves. |
| `director.pace.<pace>.every_ramp` | `array<number>` | - | - | The gaps wave by wave (shortening), in place of "every". |
| `director.pace.<pace>.every_ramp[]` | `number` | - | at least 0 | A gap (s). |
| `director.pace.<pace>.first` | `number` | `5.0` | at least 0 | Seconds before the first wave. |
| `director.pace.<pace>.label` | `string` | - | - | The pace's name for people (the MISSION BUILDER); none: its id in capitals. Not read in play. The editor and the mission sheets (pace_during) show the objectives each pace runs during. |
| `director.pace.<pace>.focus_wide` | `number` | - | - | How wide the perimeter's focus spreads in this pace (0..1). |
| `director.pace.<pace>.from` | `string` | `""` | - | Where they come from: "" over the horizon, "behind" / "beyond" (the horde's droves), "tunnels". |
| `director.pace.<pace>.held_tiers` | `array<number>` | - | - | Tiers held back until the wall is breached (THE SEAWALL). |
| `director.pace.<pace>.held_tiers[]` | `int` | - | at least 0 | A tier index. |
| `director.pace.<pace>.max_alive` | `int` | `400` | at least 0 | A wave holds off while this many of the director's BETA are near the target. |
| `director.pace.<pace>.max_total` | `int` | - | at least 0 | A wave holds off while this many BETA are awake in all. |
| `director.pace.<pace>.quiet` | `number` | `20.0` | at least 0 | Length of that quiet stretch (s). |
| `director.pace.<pace>.quiet_every` | `int` | `0` | at least 0 | Every n waves a quiet stretch follows (0: never). |
| `director.pace.<pace>.ramp` | `array<number>` | - | - | THE RAMP: the tier each wave is drawn from, in order. |
| `director.pace.<pace>.ramp[]` | `int` | - | at least 0 | A tier index. |
| `director.pace.<pace>.speed` | `number` | - | at least 0 | The waves' walking speed (m/s, before the speed knob). |
| `director.pace.<pace>.spread` | `number` | `900.0` | at least 0 | How far either side of the line of approach waves form (m). |
| `director.pace.<pace>.stream` | `object` | - | - | THE STREAM: small formations between the waves. |
| `director.pace.<pace>.stream.arrive` | `array<number>` | - | - | [near, far] m out where they form. |
| `director.pace.<pace>.stream.arrive[]` | `number` | - | at least 0 | Distance (m). |
| `director.pace.<pace>.stream.every` | `array<number>` | - | - | [lo, hi] seconds between stream formations. |
| `director.pace.<pace>.stream.every[]` | `number` | - | at least 0 | Seconds. |
| `director.pace.<pace>.stream.from` | `string` | - | - | Where they come from (as the pace's "from"). |
| `director.pace.<pace>.stream.keep_off` | `number` | `0.05` | at least 0 | Share of the line kept clear of them. |
| `director.pace.<pace>.stream.lanes` | `array<string>` | - | - | Lanes (the director's "lanes") they come along. |
| `director.pace.<pace>.stream.lanes[]` | `string` | - | - | A lane name. |
| `director.pace.<pace>.stream.max_alive` | `int` | - | at least 0 | Held off while this many are near the target. |
| `director.pace.<pace>.stream.max_total` | `int` | `1450` | at least 0 | Held off while this many BETA are awake. |
| `director.pace.<pace>.stream.sea_ok` | `bool` | `false` | - | They may come out of the sea. |
| `director.pace.<pace>.stream.speed` | `number` | - | at least 0 | Their speed (m/s). |
| `director.pace.<pace>.stream.spread` | `number` | - | at least 0 | Spread either side (m). |
| `director.pace.<pace>.stream.strays` | `array<number>` | - | - | Odds / ranges for strays aimed off the line. |
| `director.pace.<pace>.stream.strays[]` | `number` | - | - | A stray setting. |
| `director.pace.<pace>.stream.top_up` | `object` | - | - | Keep at least "min" BETA in play. |
| `director.pace.<pace>.stream.top_up.max_n` | `int` | - | at least 0 | Most formations a top-up sends. |
| `director.pace.<pace>.stream.top_up.min` | `int` | - | at least 0 | Fewest BETA in play before a top-up. |
| `director.pace.<pace>.toward` | `string` | `"line"` | one of `line`, `hold`, `objective`, `ring`, `player`, `hunt` | What the waves press. |
| `director.pace.<pace>.tunnels` | `array` | - | - | Tunnel mouths the waves come out of ([x, z] each). |
| `director.pace.<pace>.tunnels[]` | `array<number>` | - | - | A tunnel mouth. |
| `director.pace.<pace>.tunnels[][]` | `number` | - | - | A coordinate (m). |
| `director.pace.<pace>.wave_room` | `int` | `200` | at least 0 | Room a wave needs under max_total. |
| `director.pace.<pace>.waves` | `int` | `99` | at least 0 | Most waves this pace sends. |
| `director.packs` | `object` | - | - | THE PACKS: small fast groups with their own calls. |
| `director.packs._<comment>` | `any` | - | - | A comment: not read. |
| `director.packs.pace` | `object` | - | - | Pack timing by pace id. |
| `director.packs.pace.<pace>` | `object` | - | - | Packs during that pace. |
| `director.packs.pace.<pace>.every` | `number` | - | at least 0 | Seconds between packs. |
| `director.packs.pace.<pace>.first` | `number` | - | at least 0 | Seconds before the first pack. |
| `director.packs.pace.<pace>.most` | `int` | `2` | at least 0 | Most packs out at once. |
| `director.packs.pace.<pace>.order` | `array<string>` | `["ram"]` | - | Pack kinds in order. |
| `director.packs.pace.<pace>.order[]` | `string` | - | - | A pack kind (a key of packs.types). |
| `director.packs.types` | `object` | - | - | Pack kinds by name. |
| `director.packs.types.<kind>` | `object` | `{"pool": 2}` | - | One pack kind (count, destroyers, mix, rx, rz, pool as the director's). |
| `director.packs.types.<kind>.<wave key>` | `any` | - | - | Any wave key (count, destroyers, pool, mix, rx, rz, lasers_every, lasers, dust) as the director's own. |
| `director.packs.types.<kind>.call` | `string` | `""` | - | Radio line when it's seen. |
| `director.packs.types.<kind>.call_r` | `number` | `1800.0` | at least 0 | Range it's called at (m). |
| `director.packs.types.<kind>.chance` | `number` | - | 0 to 1 | Chance it comes when its turn is up. |
| `director.packs.types.<kind>.count` | `int` | `150` | at least 2 | BETA in each formation of the pool. |
| `director.packs.types.<kind>.destroyers` | `int` | `2` | at least 0 | Exact Destroyer-class in each formation. |
| `director.packs.types.<kind>.goal` | `string` | `"line"` | - | What it goes for. |
| `director.packs.types.<kind>.mix` | `object` | `{"tank": 0.62, "warrior": 0.3, "grappler": 0.08}` | - | Kind shares of the rest (Destroyer-class are set by "destroyers"). |
| `director.packs.types.<kind>.mix.grappler` | `number` | - | at least 0 | Share of Grappler-class. |
| `director.packs.types.<kind>.mix.tank` | `number` | - | at least 0 | Share of Tank-class. |
| `director.packs.types.<kind>.mix.warrior` | `number` | - | at least 0 | Share of Soldier-class. |
| `director.packs.types.<kind>.pool` | `int` | - | at least 0 | Formations in the pool (waves 6, trickle 8, stream 10, follow-on 4, packs 2). |
| `director.packs.types.<kind>.rx` | `number` | `200.0` | at least 0 | Half width of each formation (m). |
| `director.packs.types.<kind>.rz` | `number` | `110.0` | at least 0 | Half depth of each formation (m). |
| `director.packs.types.<kind>.set_piece` | `bool` | `false` | - | It counts as a set piece. |
| `director.packs.types.<kind>.speed` | `number` | `24.0` | at least 0 | Its speed (m/s). |
| `director.park` | `string` or `array<number>` | `"role:nest.deep"` | - | Where the pool waits asleep: A place: [x, z] in metres, or "`role:<path>`" (the zone's role table), a story point name, or a placeholder (@prev_exit ...). |
| `director.park[]` | `number` | - | - | A coordinate (m). |
| `director.pool` | `int` | - | at least 0 | Formations in the pool (waves 6, trickle 8, stream 10, follow-on 4, packs 2). |
| `director.ring` | `object` | - | - | THE PERIMETER: waves round a ring (the flight holds a perimeter). |
| `director.ring.arc` | `array<number>` | `[0.0, 180.0]` | - | [from, to] degrees of the ring waves come at. |
| `director.ring.arc[]` | `number` | - | - | Degrees. |
| `director.ring.c` | `string` or `array<number>` | - | - | The ring's centre. |
| `director.ring.c[]` | `number` | - | - | A coordinate (m). |
| `director.ring.focus` | `number` | `0.5` | - | How much waves focus on one place (-1 off). |
| `director.ring.focus_grow` | `number` | `0.01` | - | Focus growth per wave. |
| `director.ring.focus_max` | `number` | `0.3` | - | Most focus. |
| `director.ring.focus_w` | `number` | `0.02` | - | Focus width. |
| `director.ring.line` | `string` or `array` | - | - | The perimeter's line points. |
| `director.ring.line[]` | `array<number>` | - | - | A point. |
| `director.ring.line[][]` | `number` | - | - | A coordinate (m). |
| `director.ring.off` | `number` | `40.0` | - | Offset of the aim point off the line (m). |
| `director.ring.r` | `number` | `600.0` | at least 0 | The ring's radius (m). |
| `director.ring.rest` | `string` or `array<number>` | - | - | Where the flight rests between waves. |
| `director.ring.rest[]` | `number` | - | - | A coordinate (m). |
| `director.ring.sea` | `string` or `array<number>` | - | - | A point at sea the ring keeps off. |
| `director.ring.sea[]` | `number` | - | - | A coordinate (m). |
| `director.ring.sea_ok` | `bool` | `false` | - | Waves may come out of the sea. |
| `director.ring.span` | `array<number>` | `[0.1, 0.9]` | - | [from, to] share of the line waves aim at. |
| `director.ring.span[]` | `number` | - | 0 to 1 | Share. |
| `director.roll_on` | `number` | `0.0` | at least 0 | Seconds before a reserve rolls on. |
| `director.rx` | `number` | `200.0` | at least 0 | Half width of each formation (m). |
| `director.rz` | `number` | `110.0` | at least 0 | Half depth of each formation (m). |
| `director.setpiece` | `object` | - | - | THE SET PIECE: one big charge, timed by the hold. |
| `director.setpiece.<wave key>` | `any` | - | - | Any wave key (count, destroyers, pool, mix, rx, rz, lasers_every, lasers, dust) as the director's own. |
| `director.setpiece.after` | `number` | `30.0` | at least 0 | Seconds into the hold before it may come. |
| `director.setpiece.gap` | `number` | `180.0` | at least 0 | Least seconds between set pieces. |
| `director.setpiece.line` | `string` | `"st_cw_cp_charge"` | - | Radio line when it comes. |
| `director.setpiece.ln` | `string` | - | - | A second radio line id. |
| `director.setpiece.pace` | `string` | `"hold"` | - | The pace it belongs to. |
| `director.setpiece.resolved_k` | `number` | `0.3` | 0 to 1 | It counts as beaten when this share is left. |
| `director.setpiece.toward` | `string` | `"hold"` | - | What it charges. |
| `director.shields` | `object` | - | - | Destroyer-class shields at the front of waves. |
| `director.shields.d` | `int` | - | at least 0 | Destroyer-class in a shield. |
| `director.shields.g` | `int` | - | at least 0 | Grappler-class in a shield. |
| `director.speed` | `number` | `15.0` | at least 0 | The waves' walking speed (m/s). |
| `director.stream` | `object` | `{"pool": 10}` | - | The stream's formation pool (a pace's "stream" sends them). |
| `director.stream.<wave key>` | `any` | - | - | Any wave key (count, destroyers, pool, mix, rx, rz, lasers_every, lasers, dust) as the director's own. |
| `director.stream.count` | `int` | `150` | at least 2 | BETA in each formation of the pool. |
| `director.stream.destroyers` | `int` | `2` | at least 0 | Exact Destroyer-class in each formation. |
| `director.stream.lasers` | `array<number>` | `[2, 3]` | - | [lo, hi] Laser-class in those formations. |
| `director.stream.lasers[]` | `number` | - | - | Low or high count. |
| `director.stream.lasers_every` | `int` | `0` | at least 0 | Every n-th formation carries Laser-class (0: none). |
| `director.stream.mix` | `object` | `{"tank": 0.62, "warrior": 0.3, "grappler": 0.08}` | - | Kind shares of the rest (Destroyer-class are set by "destroyers"). |
| `director.stream.mix.grappler` | `number` | - | at least 0 | Share of Grappler-class. |
| `director.stream.mix.tank` | `number` | - | at least 0 | Share of Tank-class. |
| `director.stream.mix.warrior` | `number` | - | at least 0 | Share of Soldier-class. |
| `director.stream.mixes` | `array<object>` | - | - | Mixes the stream's pool cycles through. |
| `director.stream.mixes[]` | `object` | - | - | One mix. |
| `director.stream.mixes[].grappler` | `number` | - | at least 0 | Share of that kind. |
| `director.stream.mixes[].tank` | `number` | - | at least 0 | Share of that kind. |
| `director.stream.mixes[].warrior` | `number` | - | at least 0 | Share of that kind. |
| `director.stream.pool` | `int` | - | at least 0 | Formations in the pool (waves 6, trickle 8, stream 10, follow-on 4, packs 2). |
| `director.stream.rx` | `number` | `200.0` | at least 0 | Half width of each formation (m). |
| `director.stream.rz` | `number` | `110.0` | at least 0 | Half depth of each formation (m). |
| `director.tiers` | `array<object>` | - | - | Wave pools by tier (a pace's "ramp" draws from them). |
| `director.tiers[]` | `object` | `{"pool": 2}` | - | One tier's pool (keys as the director's own). |
| `director.tiers[].<wave key>` | `any` | - | - | Any wave key (count, destroyers, pool, mix, rx, rz, lasers_every, lasers, dust) as the director's own. |
| `director.tiers[].count` | `int` | `150` | at least 2 | BETA in each formation of the pool. |
| `director.tiers[].destroyers` | `int` | `2` | at least 0 | Exact Destroyer-class in each formation. |
| `director.tiers[].lasers` | `array<number>` | `[2, 3]` | - | [lo, hi] Laser-class in those formations. |
| `director.tiers[].lasers[]` | `number` | - | - | Low or high count. |
| `director.tiers[].lasers_every` | `int` | `0` | at least 0 | Every n-th formation carries Laser-class (0: none). |
| `director.tiers[].mix` | `object` | `{"tank": 0.62, "warrior": 0.3, "grappler": 0.08}` | - | Kind shares of the rest (Destroyer-class are set by "destroyers"). |
| `director.tiers[].mix.grappler` | `number` | - | at least 0 | Share of Grappler-class. |
| `director.tiers[].mix.tank` | `number` | - | at least 0 | Share of Tank-class. |
| `director.tiers[].mix.warrior` | `number` | - | at least 0 | Share of Soldier-class. |
| `director.tiers[].pool` | `int` | - | at least 0 | Formations in the pool (waves 6, trickle 8, stream 10, follow-on 4, packs 2). |
| `director.tiers[].rx` | `number` | `200.0` | at least 0 | Half width of each formation (m). |
| `director.tiers[].rz` | `number` | `110.0` | at least 0 | Half depth of each formation (m). |
| `director.trickle` | `object` | - | - | THE TRICKLE: small groups refilling the BETA round the objective. |
| `director.trickle._<comment>` | `any` | - | - | A comment: not read. |
| `director.trickle.<wave key>` | `any` | - | - | Any wave key (count, destroyers, pool, mix, rx, rz, lasers_every, lasers, dust) as the director's own. |
| `director.trickle.call` | `string` | `""` | - | Radio line when one comes. |
| `director.trickle.clear` | `number` | `2600.0` | at least 0 | They form at least this far from every pilot (m). |
| `director.trickle.count` | `int` | `150` | at least 2 | BETA in each formation of the pool. |
| `director.trickle.destroyers` | `int` | `2` | at least 0 | Exact Destroyer-class in each formation. |
| `director.trickle.every` | `number` | `28.0` | at least 0 | Seconds between trickle groups. |
| `director.trickle.first` | `number` | `5.0` | at least 0 | Seconds before the first. |
| `director.trickle.max_near` | `int` | `520` | at least 0 | Held off while this many BETA are near. |
| `director.trickle.max_total` | `int` | - | - | Held off while this many trickle BETA are alive (default: max_near). |
| `director.trickle.mix` | `object` | `{"tank": 0.62, "warrior": 0.3, "grappler": 0.08}` | - | Kind shares of the rest (Destroyer-class are set by "destroyers"). |
| `director.trickle.mix.grappler` | `number` | - | at least 0 | Share of Grappler-class. |
| `director.trickle.mix.tank` | `number` | - | at least 0 | Share of Tank-class. |
| `director.trickle.mix.warrior` | `number` | - | at least 0 | Share of Soldier-class. |
| `director.trickle.near_r` | `number` | `1200.0` | at least 0 | Radius counted as near the objective (m). |
| `director.trickle.out` | `array<number>` | `[1700.0, 2400.0]` | - | [near, far] m out where they form. |
| `director.trickle.out[]` | `number` | - | at least 0 | Distance (m). |
| `director.trickle.pool` | `int` | - | at least 0 | Formations in the pool (waves 6, trickle 8, stream 10, follow-on 4, packs 2). |
| `director.trickle.refill` | `object` | - | - | Refill share by the flight's kill doctrine: {"grind": k, "strike": k, "": default 0.6}. |
| `director.trickle.refill.` | `number` | `0.6` | at least 0 | The empty key "": refill share with no doctrine picked. |
| `director.trickle.refill.grind` | `number` | - | at least 0 | Refill share when the flight grinds. |
| `director.trickle.refill.strike` | `number` | - | at least 0 | Refill share when the flight strikes. |
| `director.trickle.rx` | `number` | `200.0` | at least 0 | Half width of each formation (m). |
| `director.trickle.rz` | `number` | `110.0` | at least 0 | Half depth of each formation (m). |
| `director.trickle.speed` | `number` | `18.0` | at least 0 | Their speed (m/s). |
| `evac` | `object` | - | - | The evacuation block (see the piece's evac keys). |
| `evac.axes` | `string` or `object` | - | - | The ways the BETA come in (usually "role:town.axes": {axis: {to, from, name, side}}). |
| `evac.breakdown` | `string` or `array<number>` | - | - | Where a bus breaks down (default: the centre). |
| `evac.breakdown_s` | `number` | `70.0` | at least 0 | Seconds a breakdown blocks the road. |
| `evac.bridge` | `string` or `array<number>` | - | - | The bridge on the way out (default: the centre). |
| `evac.bus_cap` | `int` | `60` | at least 1 | People per bus. |
| `evac.by` | `string` | `""` | one of ``, `sea` | "sea": the people leave by ship from the port, not by road. |
| `evac.c` | `string` or `array<number>` | - | - | The town's centre: A place: [x, z] in metres, or "`role:<path>`" (the zone's role table), a story point name, or a placeholder (@prev_exit ...). |
| `evac.civilians` | `int` | `1500` | at least 0 | People to get out (the grade's civ_k multiplies it). |
| `evac.convoys_max` | `int` | `16` | at least 0 | Most convoys sent. |
| `evac.districts` | `string` or `array` | - | - | The town's districts (usually "role:town.districts"). |
| `evac.duration` | `number` | `450.0` | at least 0 | Seconds the evacuation is planned to take (the grade's time_k multiplies it). |
| `evac.exit` | `string` or `array<number>` | - | - | Where the buses leave the town: A place: [x, z] in metres, or "`role:<path>`" (the zone's role table), a story point name, or a placeholder (@prev_exit ...). |
| `evac.fig_budget` | `int` | `760` | at least 0 | Most civilian figures drawn at once. |
| `evac.grade_knobs` | `object` | - | - | The town's own knobs per grade, over the grade's "evac" knobs. |
| `evac.grade_knobs.<grade>` | `object` | - | one of `D`, `C`, `B`, `A`, `S` | Knobs at that grade (keys as a grade's "evac"). |
| `evac.grade_knobs.<grade>.board_k` | `number` | `1.0` | at least 0 | Boarding time multiplier. |
| `evac.grade_knobs.<grade>.release_k` | `number` | `0.6` | at least 0 | How fast waiting people are released to board. |
| `evac.grade_knobs.<grade>.waiting0` | `number` | - | 0 to 1 | Share already waiting at the start. |
| `evac.grade_knobs.<grade>.walk_k` | `number` | `1.0` | at least 0 | Walking time multiplier. |
| `evac.hold` | `string` or `array<number>` | - | - | Where the flight holds over the town (default: the centre). |
| `evac.lot` | `string` or `array<number>` | - | - | The bus park (default: the centre). |
| `evac.mix` | `array<string>` | `["bus", "bus", "evac_truck"]` | - | Vehicle types the convoys are drawn from. |
| `evac.mix[]` | `string` | - | - | An allies.json vehicle type. |
| `evac.muster` | `string` or `array<number>` | - | - | Where the people gather to board (default: the centre). |
| `evac.name` | `string` | `"THE TOWN"` | - | The town's name. |
| `evac.name_ja` | `string` | - | - | The town's name in Japanese. |
| `evac.plain` | `bool` | `false` | - | No ammo truck or town extras (a plain town). |
| `evac.port` | `string` or `object` | - | - | The port: {berths, sail} (usually "role:town.port"). |
| `evac.r` | `string` or `number` | `380.0` | - | The town's radius (m) or a role giving it. |
| `evac.routes` | `string` or `object` | - | - | The roads out (usually "role:town.routes"). |
| `evac.sea_in_d` | `number` | - | at least 0 | How far out to sea the ships come in from (m). |
| `evac.shelter_out_s` | `number` | - | - | Seconds before people come out of the shelters. |
| `evac.shelter_run` | `number` | - | - | Shelter run speed (m/s). |
| `evac.shelters` | `bool` | `false` | - | People run for shelters when the BETA get in. |
| `evac.ship_cap` | `int` | `400` | at least 0 | People per ship. |
| `evac.ships` | `int` | `0` | at least 0 | Ships at the port (3 when the evacuation goes by sea). |
| `evac.siren` | `string` | `"evac_siren"` | - | The siren sound id. |
| `evac.spare_buses` | `int` | `0` | at least 0 | Extra buses waiting. |
| `evac.stops` | `bool` | `false` | - | Buses pick people up at stops round the town (scripts/evac_stops.gd). |
| `evac.traffic` | `object` | - | - | Civilian cars on the roads (scripts/civ_traffic.gd). |
| `evac.traffic.cap` | `int` | `16` | at least 0 | Most cars at once. |
| `evac.traffic.kinds` | `array<string>` | - | - | Car types. |
| `evac.traffic.kinds[]` | `string` | - | - | An allies.json vehicle type. |
| `evac.traffic.roadblock` | `string` | `""` | - | A roadblock the cars stop at. |
| `evac.traffic.route` | `array` | - | - | The road the cars drive ([x, z] points). |
| `evac.traffic.route[]` | `array<number>` | - | - | A road point. |
| `evac.traffic.route[][]` | `number` | - | - | A coordinate (m). |
| `evac.traffic.wake_r` | `number` | `450.0` | at least 0 | Cars move once a pilot is this near (m). |
| `evac.trapped` | `string` or `array<number>` | - | - | Where people get trapped (default: the centre). |
| `evac.truck_cap` | `int` | `40` | at least 1 | People per truck. |
| `evac.voices` | `string` | - | - | Path of the town's voices file (res://data/town_voices.json). |
| `evac.waiting0` | `number` | `0.2` | 0 to 1 | Share of the people already waiting at the start (a grade knob wins). |
| `evac_names` | `object` | - | - | The evacuation's {label} words (a town's names go over them). |
| `evac_names.<name>` | `string` | - | - | Text for {`<name>`} ({town_name} filled in). |
| `facts_doc` | `string` | - | - | Not read by the game (a note / leftover). |
| `front_life` | `object` | - | - | The front alive in the background: batteries, rockets, other flights (scripts/front_life.gd). |
| `front_life._<comment>` | `any` | - | - | A comment: not read. |
| `front_life.arty_k` | `number` | `1.0` | at least 0 | Multiplies the background artillery. |
| `front_life.batteries` | `int` | - | at least 0 | Batteries firing (default 4, 5 with conventional arty). |
| `front_life.c` | `string` or `array<number>` | `[0, 0]` | - | The front's centre: A place: [x, z] in metres, or "`role:<path>`" (the zone's role table), a story point name, or a placeholder (@prev_exit ...). |
| `front_life.c[]` | `number` | - | - | A coordinate (m). |
| `front_life.flights` | `object` | - | - | Other TSF flights fighting along the front (scripts/front_flights.gd). |
| `front_life.flights.agl` | `array<number>` | `[25, 70]` | - | [lo, hi] height (m). |
| `front_life.flights.areas` | `array<object>` | - | - | Where they fight. |
| `front_life.flights.areas[]` | `object` | - | - | One area. |
| `front_life.flights.areas[].c` | `array<number>` | - | - | Its centre [x, z]. |
| `front_life.flights.areas[].c[]` | `number` | - | - | A coordinate (m). |
| `front_life.flights.areas[].dir` | `array<number>` | `[1, 0]` | - | Their heading. |
| `front_life.flights.areas[].dir[]` | `number` | - | - | Direction part. |
| `front_life.flights.areas[].r` | `number` | `2000.0` | at least 0 | Its radius (m). |
| `front_life.flights.beaches` | `array` | - | - | Beaches they work over ([x, z] each). |
| `front_life.flights.beaches[]` | `array<number>` | - | - | A place. |
| `front_life.flights.beaches[][]` | `number` | - | - | A coordinate (m). |
| `front_life.flights.lasers` | `array` | - | - | Laser-class they keep low near ([x, z] each). |
| `front_life.flights.lasers[]` | `array<number>` | - | - | A place. |
| `front_life.flights.lasers[][]` | `number` | - | - | A coordinate (m). |
| `front_life.flights.loss_every` | `array<number>` | `[35, 70]` | - | [lo, hi] seconds between losses heard. |
| `front_life.flights.loss_every[]` | `number` | - | at least 0 | Seconds. |
| `front_life.flights.n` | `int` | - | at least 0 | Flights (default: one per area). |
| `front_life.flights.scale` | `number` | `1.0` | at least 0 | Scales the whole show. |
| `front_life.flights.size` | `array<number>` | `[3, 4]` | - | [lo, hi] machines per flight. |
| `front_life.flights.size[]` | `int` | - | at least 1 | A count. |
| `front_life.flights.speed` | `number` | `150.0` | at least 0 | Their speed (km/h). |
| `front_life.front_dir` | `string` or `array<number>` | `[0, -1]` | - | Toward the enemy. |
| `front_life.front_dir[]` | `number` | - | - | Direction part. |
| `front_life.impact` | `array` | - | - | Impact areas [[x, z, half span], ...]. |
| `front_life.line` | `string` or `array` | - | - | The front line's points. |
| `front_life.line[]` | `array<number>` | - | - | A point. |
| `front_life.line[][]` | `number` | - | - | A coordinate (m). |
| `front_life.net` | `bool` | `true` | - | Shared over the network. |
| `front_life.rocket_sites` | `int` | `2` | at least 0 | Rocket sites. |
| `generic_alias` | `object` | - | - | Line aliases on a zone with no hand role table (derived). |
| `generic_alias.<name>` | `string` | - | - | The line said instead. |
| `grade_roll` | `object` | - | - | THE ROLLED GRADE: the grade is rolled from the flight's record, not picked (scripts/sortie_grade.gd). |
| `grade_roll._<comment>` | `any` | - | - | A comment: not read. |
| `grade_roll.class_pts` | `object` | - | - | Points per pilot class. |
| `grade_roll.class_pts.<class>` | `number` | - | - | Points for that class (ACE, VETERAN, PILOT, ROOKIE). |
| `grade_roll.curve` | `array` | - | - | [[score, {grade: weight}], ...] by rising score (empty: B). |
| `grade_roll.curve[]` | `array` | - | - | [score, weights]. |
| `grade_roll.curve[][]` | `number` or `object` | - | - | The score, then {grade: weight}. |
| `grade_roll.curve[][].A` | `number` | - | at least 0 | Weight of A. |
| `grade_roll.curve[][].B` | `number` | - | at least 0 | Weight of B. |
| `grade_roll.curve[][].C` | `number` | - | at least 0 | Weight of C. |
| `grade_roll.curve[][].D` | `number` | - | at least 0 | Weight of D. |
| `grade_roll.curve[][].S` | `number` | - | at least 0 | Weight of S. |
| `grade_roll.kills_full` | `int` | `600` | at least 1 | Kills for the full points. |
| `grade_roll.kills_pts` | `number` | `0.25` | - | Points for a full kill record. |
| `grade_roll.loss` | `object` | - | - | After a loss. |
| `grade_roll.loss.k` | `object` | - | - | Grade -> weight multiplier. |
| `grade_roll.loss.k.<grade>` | `number` | - | at least 0 | Multiplier. |
| `grade_roll.new` | `object` | - | - | A new flight's first sorties. |
| `grade_roll.new.k` | `object` | - | - | Grade -> weight multiplier. |
| `grade_roll.new.k.<grade>` | `number` | - | at least 0 | Multiplier. |
| `grade_roll.new.sorties` | `int` | `3` | at least 0 | How many sorties count as new. |
| `grade_roll.score_full` | `number` | `3.0` | at least 0 | The top score. |
| `grade_roll.sorties_full` | `int` | `20` | at least 1 | Sorties for the full points. |
| `grade_roll.sorties_pts` | `number` | `0.5` | - | Points for a full sortie record. |
| `grade_roll.streak` | `object` | - | - | After a run of these grades the odds shift. |
| `grade_roll.streak.after` | `array<string>` | - | - | The grades that count. |
| `grade_roll.streak.after[]` | `string` | - | one of `D`, `C`, `B`, `A`, `S` | A grade. |
| `grade_roll.streak.k` | `object` | - | - | Grade -> weight multiplier. |
| `grade_roll.streak.k.<grade>` | `number` | - | at least 0 | Multiplier. |
| `grades` | `object` | - | - | THE DIFFICULTY grades the board offers (D, C, B, A, S). |
| `grades.<grade>` | `object` | - | one of `D`, `C`, `B`, `A`, `S` | One grade's rules. |
| `grades.<grade>._<comment>` | `any` | - | - | A comment: not read. |
| `grades.<grade>.allowed` | `bool` | `true` | - | false: the board doesn't offer it. |
| `grades.<grade>.ambush` | `object` | - | - | The supply convoy ambush roll. |
| `grades.<grade>.ambush.chance` | `number` | `0.0` | 0 to 1 | Chance of the ambush. |
| `grades.<grade>.ambush.when` | `string` | `""` | - | Only with this pick ("`<stage>``:<variant>`"). |
| `grades.<grade>.beta` | `object` | - | - | BETA knobs over every formation. |
| `grades.<grade>.beta.assault` | `number` | `1.0` | at least 0 | Multiplies assault speeds. |
| `grades.<grade>.beta.count` | `number` | `1.0` | at least 0 | Multiplies every formation's count. |
| `grades.<grade>.beta.groups` | `object` | - | - | Knobs for one group's formations. |
| `grades.<grade>.beta.groups.<group>` | `object` | - | - | That group's knobs. |
| `grades.<grade>.beta.groups.<group>.count` | `number` | - | at least 0 | Multiplies its counts (over the grade's). |
| `grades.<grade>.beta.groups.<group>.lasers` | `int` | - | at least 0 | Sets its Laser-class. |
| `grades.<grade>.beta.groups.<group>.mix` | `object` | - | - | Replaces its mix. |
| `grades.<grade>.beta.groups.<group>.mix.destroyer` | `number` | - | 0 to 1 | Share of that kind. |
| `grades.<grade>.beta.groups.<group>.mix.grappler` | `number` | - | 0 to 1 | Share of that kind. |
| `grades.<grade>.beta.groups.<group>.mix.tank` | `number` | - | 0 to 1 | Share of that kind. |
| `grades.<grade>.beta.groups.<group>.mix.warrior` | `number` | - | 0 to 1 | Share of that kind. |
| `grades.<grade>.beta.mix_cap` | `object` | - | - | Most share of a kind in any mix (the rest become Tank-class). |
| `grades.<grade>.beta.mix_cap.destroyer` | `number` | - | 0 to 1 | Cap on that kind's share. |
| `grades.<grade>.beta.mix_cap.grappler` | `number` | - | 0 to 1 | Cap on that kind's share. |
| `grades.<grade>.beta.mix_cap.warrior` | `number` | - | 0 to 1 | Cap on that kind's share. |
| `grades.<grade>.beta.speed` | `number` | `1.0` | at least 0 | Multiplies the story's BETA speed. |
| `grades.<grade>.captain` | `object` | - | - | Over the type's "captain" at this grade. |
| `grades.<grade>.captain.<key>` | `any` | - | - | A captain key (recall_at, warn_at, dmg_k ...). |
| `grades.<grade>.convoy_ambush` | `number` | - | 0 to 1 | Odds of a convoy ambush (default D 0.12, C 0.2, B 0.3, A 0.4, S 0.5). |
| `grades.<grade>.d_budget` | `object` | - | - | The Destroyer-class budget at this grade (over the built-in table). |
| `grades.<grade>.d_budget.charge_max` | `int` | - | at least 0 | Most Destroyer-class in that charge (D 10 .. S 28). |
| `grades.<grade>.d_budget.charge_odds` | `number` | - | 0 to 1 | Chance of one set-piece charge (D 0.1 .. S 0.75). |
| `grades.<grade>.d_budget.promote` | `number` | - | 0 to 1 | Chance a fit wave is promoted to a charge (D/C 0 .. S 0.4). |
| `grades.<grade>.d_budget.wave` | `int` | - | at least 0 | Destroyer-class per wave (D 2, C 3, B 4, A/S 5). |
| `grades.<grade>.desc` | `string` | - | - | The board's line for the grade. |
| `grades.<grade>.desc_ja` | `string` | - | - | Not read by the game (a note / leftover). |
| `grades.<grade>.director` | `object` | - | - | Over the type's director, key by key (trickle and pace merged). |
| `grades.<grade>.director.<key>` | `any` | - | - | Any director key (see director.*), over the type's. |
| `grades.<grade>.director.count` | `int` | `150` | at least 2 | BETA in each formation of the pool. |
| `grades.<grade>.director.destroyers` | `int` | `2` | at least 0 | Exact Destroyer-class in each formation. |
| `grades.<grade>.director.pace` | `object` | - | - | The paces by id (a beat's "director" names one). |
| `grades.<grade>.director.pace.<pace>` | `object` | - | - | One pace: how the waves come while a beat names it (beat "director"). |
| `grades.<grade>.director.pace.<pace>.arrive` | `array<number>` | `[2400.0, 3000.0]` | - | [near, far] m out from the target where a wave forms. |
| `grades.<grade>.director.pace.<pace>.arrive[]` | `number` | - | at least 0 | Distance (m). |
| `grades.<grade>.director.pace.<pace>.every` | `number` | `45.0` | at least 0 | Seconds between waves. |
| `grades.<grade>.director.pace.<pace>.first` | `number` | `5.0` | at least 0 | Seconds before the first wave. |
| `grades.<grade>.director.pace.<pace>.max_alive` | `int` | `400` | at least 0 | A wave holds off while this many of the director's BETA are near the target. |
| `grades.<grade>.director.pace.<pace>.max_total` | `int` | - | at least 0 | A wave holds off while this many BETA are awake in all. |
| `grades.<grade>.director.pace.<pace>.speed` | `number` | - | at least 0 | The waves' walking speed (m/s, before the speed knob). |
| `grades.<grade>.director.pace.<pace>.spread` | `number` | `900.0` | at least 0 | How far either side of the line of approach waves form (m). |
| `grades.<grade>.director.pace.<pace>.stream` | `object` | - | - | THE STREAM: small formations between the waves. |
| `grades.<grade>.director.pace.<pace>.stream.arrive` | `array<number>` | - | - | [near, far] m out where they form. |
| `grades.<grade>.director.pace.<pace>.stream.arrive[]` | `number` | - | at least 0 | Distance (m). |
| `grades.<grade>.director.pace.<pace>.stream.every` | `array<number>` | - | - | [lo, hi] seconds between stream formations. |
| `grades.<grade>.director.pace.<pace>.stream.every[]` | `number` | - | at least 0 | Seconds. |
| `grades.<grade>.director.pace.<pace>.stream.from` | `string` | - | - | Where they come from (as the pace's "from"). |
| `grades.<grade>.director.pace.<pace>.stream.lanes` | `array<string>` | - | - | Lanes (the director's "lanes") they come along. |
| `grades.<grade>.director.pace.<pace>.stream.lanes[]` | `string` | - | - | A lane name. |
| `grades.<grade>.director.pace.<pace>.stream.max_total` | `int` | `1450` | at least 0 | Held off while this many BETA are awake. |
| `grades.<grade>.director.pace.<pace>.stream.sea_ok` | `bool` | `false` | - | They may come out of the sea. |
| `grades.<grade>.director.pace.<pace>.stream.speed` | `number` | - | at least 0 | Their speed (m/s). |
| `grades.<grade>.director.pace.<pace>.stream.spread` | `number` | - | at least 0 | Spread either side (m). |
| `grades.<grade>.director.pace.<pace>.stream.top_up` | `object` | - | - | Keep at least "min" BETA in play. |
| `grades.<grade>.director.pace.<pace>.stream.top_up.max_n` | `int` | - | at least 0 | Most formations a top-up sends. |
| `grades.<grade>.director.pace.<pace>.stream.top_up.min` | `int` | - | at least 0 | Fewest BETA in play before a top-up. |
| `grades.<grade>.director.pace.<pace>.toward` | `string` | `"line"` | one of `line`, `hold`, `objective`, `ring`, `player`, `hunt` | What the waves press. |
| `grades.<grade>.director.pace.<pace>.waves` | `int` | `99` | at least 0 | Most waves this pace sends. |
| `grades.<grade>.director.pool` | `int` | - | at least 0 | Formations in the pool (waves 6, trickle 8, stream 10, follow-on 4, packs 2). |
| `grades.<grade>.director.setpiece` | `object` | - | - | THE SET PIECE: one big charge, timed by the hold. |
| `grades.<grade>.director.setpiece.after` | `number` | `30.0` | at least 0 | Seconds into the hold before it may come. |
| `grades.<grade>.director.setpiece.count` | `int` | `150` | at least 2 | BETA in each formation of the pool. |
| `grades.<grade>.director.setpiece.destroyers` | `int` | `2` | at least 0 | Exact Destroyer-class in each formation. |
| `grades.<grade>.director.setpiece.gap` | `number` | `180.0` | at least 0 | Least seconds between set pieces. |
| `grades.<grade>.director.setpiece.line` | `string` | `"st_cw_cp_charge"` | - | Radio line when it comes. |
| `grades.<grade>.director.setpiece.ln` | `string` | - | - | A second radio line id. |
| `grades.<grade>.director.setpiece.mix` | `object` | `{"tank": 0.62, "warrior": 0.3, "grappler": 0.08}` | - | Kind shares of the rest (Destroyer-class are set by "destroyers"). |
| `grades.<grade>.director.setpiece.mix.grappler` | `number` | - | at least 0 | Share of Grappler-class. |
| `grades.<grade>.director.setpiece.mix.tank` | `number` | - | at least 0 | Share of Tank-class. |
| `grades.<grade>.director.setpiece.pace` | `string` | `"hold"` | - | The pace it belongs to. |
| `grades.<grade>.director.setpiece.resolved_k` | `number` | `0.3` | 0 to 1 | It counts as beaten when this share is left. |
| `grades.<grade>.director.setpiece.rx` | `number` | `200.0` | at least 0 | Half width of each formation (m). |
| `grades.<grade>.director.setpiece.rz` | `number` | `110.0` | at least 0 | Half depth of each formation (m). |
| `grades.<grade>.director.setpiece.toward` | `string` | `"hold"` | - | What it charges. |
| `grades.<grade>.director.shields` | `object` | - | - | Destroyer-class shields at the front of waves. |
| `grades.<grade>.director.shields.d` | `int` | - | at least 0 | Destroyer-class in a shield. |
| `grades.<grade>.director.shields.g` | `int` | - | at least 0 | Grappler-class in a shield. |
| `grades.<grade>.director.tiers` | `array<object>` | - | - | Wave pools by tier (a pace's "ramp" draws from them). |
| `grades.<grade>.director.tiers[]` | `object` | `{"pool": 2}` | - | One tier's pool (keys as the director's own). |
| `grades.<grade>.director.tiers[].count` | `int` | `150` | at least 2 | BETA in each formation of the pool. |
| `grades.<grade>.director.tiers[].destroyers` | `int` | `2` | at least 0 | Exact Destroyer-class in each formation. |
| `grades.<grade>.director.tiers[].lasers` | `array<number>` | `[2, 3]` | - | [lo, hi] Laser-class in those formations. |
| `grades.<grade>.director.tiers[].lasers[]` | `number` | - | - | Low or high count. |
| `grades.<grade>.director.tiers[].lasers_every` | `int` | `0` | at least 0 | Every n-th formation carries Laser-class (0: none). |
| `grades.<grade>.director.tiers[].mix` | `object` | `{"tank": 0.62, "warrior": 0.3, "grappler": 0.08}` | - | Kind shares of the rest (Destroyer-class are set by "destroyers"). |
| `grades.<grade>.director.tiers[].mix.grappler` | `number` | - | at least 0 | Share of Grappler-class. |
| `grades.<grade>.director.tiers[].mix.tank` | `number` | - | at least 0 | Share of Tank-class. |
| `grades.<grade>.director.tiers[].mix.warrior` | `number` | - | at least 0 | Share of Soldier-class. |
| `grades.<grade>.director.tiers[].pool` | `int` | - | at least 0 | Formations in the pool (waves 6, trickle 8, stream 10, follow-on 4, packs 2). |
| `grades.<grade>.director.tiers[].rx` | `number` | `200.0` | at least 0 | Half width of each formation (m). |
| `grades.<grade>.director.tiers[].rz` | `number` | `110.0` | at least 0 | Half depth of each formation (m). |
| `grades.<grade>.director.trickle` | `object` | - | - | THE TRICKLE: small groups refilling the BETA round the objective. |
| `grades.<grade>.director.trickle.destroyers` | `int` | `2` | at least 0 | Exact Destroyer-class in each formation. |
| `grades.<grade>.director.trickle.every` | `number` | `28.0` | at least 0 | Seconds between trickle groups. |
| `grades.<grade>.director.trickle.refill` | `object` | - | - | Refill share by the flight's kill doctrine: {"grind": k, "strike": k, "": default 0.6}. |
| `grades.<grade>.director.trickle.refill.` | `number` | `0.6` | at least 0 | The empty key "": refill share with no doctrine picked. |
| `grades.<grade>.director.trickle.refill.grind` | `number` | - | at least 0 | Refill share when the flight grinds. |
| `grades.<grade>.director.trickle.refill.strike` | `number` | - | at least 0 | Refill share when the flight strikes. |
| `grades.<grade>.else` | `object` | - | - | Stand-ins at this grade for a variant the zone can't have: {"`<stage>``:<variant>`": variant}. |
| `grades.<grade>.else.<pick>` | `id` | - | - | The stand-in variant. |
| `grades.<grade>.evac` | `object` | - | - | The evacuation's knobs at this grade. |
| `grades.<grade>.evac.board_k` | `number` | `1.0` | at least 0 | Boarding time multiplier. |
| `grades.<grade>.evac.bus_hp` | `number` | `1.0` | at least 0 | How much damage a bus takes (x). |
| `grades.<grade>.evac.civ_k` | `number` | `1.0` | at least 0 | Multiplies the civilians. |
| `grades.<grade>.evac.early_go` | `bool` | `true` | - | Convoys may leave before they are full. |
| `grades.<grade>.evac.escort_ambush` | `number` | `1.0` | at least 0 | Multiplies ambushes on escorted convoys. |
| `grades.<grade>.evac.escort_stall` | `bool` | `true` | - | An unescorted convoy stalls. |
| `grades.<grade>.evac.events` | `object` | - | - | The evacuation's rolled events. |
| `grades.<grade>.evac.events.n` | `array<number>` | `[1, 2]` | - | [lo, hi] events rolled. |
| `grades.<grade>.evac.events.n[]` | `int` | - | at least 0 | A count. |
| `grades.<grade>.evac.events.w` | `object` | `{"lasers": 2, "destroyers": 3, "relief": 2}` | - | Weight of each event kind. |
| `grades.<grade>.evac.events.w.<event>` | `number` | - | at least 0 | Weight of that kind (lasers, destroyers, relief ...). |
| `grades.<grade>.evac.lull_board` | `number` | `1.8` | at least 0 | Boarding speed during a lull (x). |
| `grades.<grade>.evac.lull_every` | `number` | `110.0` | at least 0 | Seconds between lulls in the pressure. |
| `grades.<grade>.evac.lull_first` | `number` | `80.0` | at least 0 | Seconds before the first lull. |
| `grades.<grade>.evac.lull_s` | `number` | `28.0` | at least 0 | Length of a lull (s). |
| `grades.<grade>.evac.release_k` | `number` | `0.6` | at least 0 | How fast waiting people are released to board. |
| `grades.<grade>.evac.relief` | `array` | `[["mbt", 2], ["ifv", 2], ["jeep", 1]]` | - | The relief column: [[vehicle type, count], ...]. |
| `grades.<grade>.evac.relief[]` | `array` | - | - | [type, count]. |
| `grades.<grade>.evac.relief[][]` | `string` or `int` | - | - | Vehicle type or count. |
| `grades.<grade>.evac.time_k` | `number` | `1.0` | at least 0 | Multiplies the evacuation's time. |
| `grades.<grade>.evac.waiting0` | `number` | - | 0 to 1 | Share already waiting at the start. |
| `grades.<grade>.evac.walk_k` | `number` | `1.0` | at least 0 | Walking time multiplier. |
| `grades.<grade>.hold_timer` | `object` | - | - | Caps on timed holds: {beat id: seconds}. |
| `grades.<grade>.hold_timer.<beat>` | `number` | - | at least 0 | That beat's timer is no longer than this (s). |
| `grades.<grade>.hunt` | `object` | - | - | SEARCH AND DESTROY knobs at this grade (over the type's and the pieces'). |
| `grades.<grade>.hunt.<knob>` | `any` | - | - | A hunt knob (see hunt.knobs). |
| `grades.<grade>.laser` | `object` | - | - | The Laser-class' firing window (to the story's "laser"). |
| `grades.<grade>.laser.charge` | `number` | - | at least 0 | Laser-class charge time (s). |
| `grades.<grade>.laser.recharge` | `number` | - | at least 0 | Laser-class recharge time (s). |
| `grades.<grade>.lz` | `number` | `0.0` | 0 to 1 | Chance of the Laser-class roll (the falling ceiling). |
| `grades.<grade>.march` | `object` | - | - | Over the type's "march" at this grade. |
| `grades.<grade>.march.speed` | `number` | - | at least 0 | As the type's march.speed. |
| `grades.<grade>.march.surge_r` | `number` | - | at least 0 | As the type's march.surge_r. |
| `grades.<grade>.march.surge_speed` | `number` | - | at least 0 | As the type's march.surge_speed. |
| `grades.<grade>.max_threat` | `int` | `999` | at least 0 | Most threat. |
| `grades.<grade>.min_threat` | `int` | `0` | at least 0 | Least threat (sum of the picks' "threat"). |
| `grades.<grade>.nest` | `object` | - | - | The nest formations' knobs. |
| `grades.<grade>.nest.count` | `number` | - | at least 0 | Multiplies the nest formations' counts. |
| `grades.<grade>.nest.mix` | `object` | - | - | Replaces the nest formations' mix. |
| `grades.<grade>.nest.mix.destroyer` | `number` | - | 0 to 1 | Share of that kind. |
| `grades.<grade>.nest.mix.grappler` | `number` | - | 0 to 1 | Share of that kind. |
| `grades.<grade>.nest.mix.tank` | `number` | - | 0 to 1 | Share of that kind. |
| `grades.<grade>.nest.mix.warrior` | `number` | - | 0 to 1 | Share of that kind. |
| `grades.<grade>.nest_groups` | `object` | - | - | The nest's size: groups of four Laser-class -> weight. |
| `grades.<grade>.nest_groups.<n>` | `number` | - | at least 0 | Weight of n groups. |
| `grades.<grade>.nest_support` | `object` | - | - | The battery on the nest (the kill beat's nest_support cue). |
| `grades.<grade>.nest_support.arms` | `any` | - | - | When it may be called. |
| `grades.<grade>.nest_support.arty` | `array<string>` | - | - | The arty picks it fires with. |
| `grades.<grade>.nest_support.arty[]` | `string` | - | - | An arty variant id. |
| `grades.<grade>.nest_support.back` | `number` | `120.0` | at least 0 | Seconds before it can fire again. |
| `grades.<grade>.nest_support.danger` | `number` | `260.0` | at least 0 | Holds fire with a pilot this near the aim (m). |
| `grades.<grade>.nest_support.r` | `number` | `120.0` | at least 0 | Scatter (m). |
| `grades.<grade>.nest_support.secs` | `number` | `60.0` | at least 0 | Seconds it fires. |
| `grades.<grade>.resupply` | `object` | - | - | Not read by the game (a note / leftover). |
| `grades.<grade>.resupply.convoy` | `object` | - | - | Not read by the game (a note / leftover). |
| `grades.<grade>.resupply.convoy.stock_k` | `number` | - | - | Not read by the game (a note / leftover). |
| `grades.<grade>.tier` | `string` | `"hard"` | one of `hard`, `harder`, `brutal` | The tier word the pieces' weights use at this grade. |
| `grades.<grade>.wall_lost` | `int` | - | - | Not read by the game (a note / leftover). |
| `grades.<grade>.walls` | `object` | - | - | THE DESTROYER WALLS: how many set pieces -> weight. |
| `grades.<grade>.walls.<n>` | `number` | - | at least 0 | Weight of n walls (0, 1, 2). |
| `grades.<grade>.weights` | `object` | - | - | Variant weights per stage at this grade (a stage listed here: a variant missing is never picked). |
| `grades.<grade>.weights.<stage>` | `object` | - | - | Weights for that stage. |
| `grades.<grade>.weights.<stage>.<variant>` | `number` | - | at least 0 | That variant's weight (0 never). |
| `grades.<grade>.why` | `string` | `"Not offered for this sortie."` | - | The board's tooltip when not allowed. |
| `grades.default` | `string` | - | one of `D`, `C`, `B`, `A`, `S` | The grade picked when none is chosen. |
| `grades.order` | `array<string>` | - | - | The grades in board order. |
| `grades.order[]` | `string` | - | one of `D`, `C`, `B`, `A`, `S` | A grade letter. |
| `hardship` | `object` | - | - | The debrief's FINAL grade: hardships that lift it. |
| `hardship._<comment>` | `any` | - | - | A comment: not read. |
| `hardship.reasons` | `array<object>` | - | - | The hardships. |
| `hardship.reasons[]` | `object` | - | - | One hardship. |
| `hardship.reasons[].after` | `number` | `0` | at least 0 | ... and lasted this long (s). |
| `hardship.reasons[].beat` | `string` | - | - | Counts when this beat was reached. |
| `hardship.reasons[].en` | `string` | - | - | The debrief's line. |
| `hardship.reasons[].grades` | `array<string>` | - | - | Only at these grades. |
| `hardship.reasons[].grades[]` | `string` | - | one of `D`, `C`, `B`, `A`, `S` | A grade. |
| `hardship.reasons[].id` | `string` | required | - | Its id. |
| `hardship.reasons[].pick` | `string` | - | - | Only with this pick ("`<stage>``:<variant>`"). |
| `hardship.reasons[].pts` | `number` | `1.0` | - | Points it gives. |
| `hardship.reasons[].setpiece` | `bool` | - | - | Only when a set-piece charge came. |
| `hardship.reasons[].strain` | `string` | - | - | Only with this strain rolled. |
| `hardship.reasons[].sub` | `string` | - | - | Only when this sub-roll is true. |
| `hardship.reasons[].sub_eq` | `array` | - | - | [sub-roll, value]: only when it equals. |
| `hardship.reasons[].sub_eq[]` | `string` or `int` | - | - | Name or value. |
| `hardship.step` | `object` | - | - | Points to step up a grade, per grade. |
| `hardship.step.<grade>` | `number` | `99` | at least 0 | Points needed at that grade. |
| `horde_n` | `int` | `6` | at least 1 | THE HORDE: slices across the front (role nest.h0..). |
| `horde_stagger` | `number` | `260.0` | at least 0 | Every other slice this far back (m). |
| `horde_w` | `number` | `760.0` | at least 0 | Width of each slice (m). |
| `hunt` | `object` | - | - | SEARCH AND DESTROY / THE CULL (scripts/sortie_hunt.gd); no game type has it. |
| `hunt.knobs` | `object` | - | - | The hunt's knobs (a piece's and the grade's "hunt" go over them). |
| `hunt.knobs.<knob>` | `any` | - | - | A knob: n, size, speed, lasers, twist (split/leak/convoy/cutoff/none), end (rtb/divert/recall), cull, strike, archetypes ... |
| `hunt.mode` | `string` | - | one of `snd`, `cull` | "cull": THE CULL (the zone's cull table), else SEARCH AND DESTROY (its snd table). |
| `id` | `id` | required | - | The type's id: its folder name under data/sorties/ (a mission file's "sortie" names it). |
| `intel` | `object` | - | - | How well the nest is known, by grade (scripts/sortie_grade.gd). |
| `intel._<comment>` | `any` | - | - | A comment: not read. |
| `intel.levels` | `object` | - | - | Grade -> intel level. |
| `intel.levels.<grade>` | `string` | - | - | The level at that grade. |
| `intel.order` | `array<string>` | - | - | The levels from best to worst. |
| `intel.order[]` | `string` | - | - | A level. |
| `intel.steps` | `object` | - | - | Briefing step and fact per level. |
| `intel.steps.<level>` | `object` | - | - | For that level. |
| `intel.steps.<level>.en` | `string` | - | - | The fact in English. |
| `intel.steps.<level>.ja` | `string` | - | - | The fact in Japanese. |
| `intel.steps.<level>.line` | `string` | - | - | The briefing line id. |
| `intel.steps.<level>.note` | `string` | - | - | A map note. |
| `intel.understate` | `number` | `0.0` | 0 to 1 | Chance the estimate is a level too low. |
| `kd_packs` | `object` | - | - | THE PACKS kill doctrine (to the story). |
| `kd_packs._<comment>` | `any` | - | - | A comment: not read. |
| `kd_packs.strike_max` | `int` | `6` | at least 0 | Groups this size or smaller count as packs. |
| `laser_cluster` | `array<number>` | - | - | [lo, hi] Laser-class in the objective group's first Laser-class formation. |
| `laser_cluster[]` | `int` | - | at least 0 | Low or high count. |
| `laser_cluster_herd` | `number` | `0.0` | at least 0 | Its escort herd grows by this factor per Laser-class. |
| `laser_near` | `object` | - | - | THE NEAR FIELD: Laser-class can't hit what skims low and close (to the story). |
| `laser_near.kill_r` | `number` | `0.0` | at least 0 | Within this range nothing is safe (m). |
| `laser_near.skim_feet` | `number` | `3.0` | at least 0 | How low counts as skimming (m). |
| `laser_near.skim_r` | `number` | `0.0` | at least 0 | Within this range a low TSF is safe (m). |
| `march` | `object` | - | - | The wave on the move: where it marches and how fast (to the story). |
| `march.assault_creep` | `bool` | `false` | - | Its assault creeps. |
| `march.group` | `string` | `"nest"` | - | The group that marches. |
| `march.line_r` | `number` | `2000.0` | at least 0 | Near the line it walks faster (m). |
| `march.line_speed` | `number` | `11.0` | at least 0 | That speed (m/s). |
| `march.speed` | `number` | `4.0` | at least 0 | March speed (m/s). |
| `march.surge_creep` | `bool` | `false` | - | It creeps instead of surging. |
| `march.surge_nearest` | `bool` | `false` | - | It surges at the nearest pilot. |
| `march.surge_r` | `number` | `1400.0` | at least 0 | A pilot this near makes it surge (m). |
| `march.surge_speed` | `number` | `9.0` | at least 0 | Surge speed (m/s). |
| `march.surge_stop` | `number` | `240.0` | at least 0 | It stops surging this near (m). |
| `march.toward` | `string` or `array<number>` | - | - | Where it marches: A place: [x, z] in metres, or "`role:<path>`" (the zone's role table), a story point name, or a placeholder (@prev_exit ...). |
| `min_threat` | `object` | - | - | Least threat (sum of the picks' "threat") per tier word, when the grade sets none. |
| `min_threat.<tier>` | `int` | - | at least 0; one of `hard`, `harder`, `brutal` | Least threat at that tier. |
| `mission` | `object` | - | - | Mission-file keys for the compiled mission: a mission file's own keys win, except formations / allies / defences / params, which these replace. |
| `mission._<comment>` | `any` | - | - | A comment: not read. |
| `mission.<key>` | `any` | - | - | Any `data/missions/<id>.json` top key, same meaning (see the missions file entry). |
| `mission.allies` | `array` | - | - | As the mission file's "allies" (see the missions file entry). |
| `mission.allies_later` | `object` | - | - | As the mission file's "allies_later" (see the missions file entry). |
| `mission.ally_aim` | `object` | - | - | As the mission file's "ally_aim" (see the missions file entry). |
| `mission.briefer` | `object` | - | - | As the mission file's "briefer" (see the missions file entry). |
| `mission.defences` | `object` | - | - | As the mission file's "defences" (see the missions file entry). |
| `mission.fleet` | `object` | - | - | As the mission file's "fleet" (see the missions file entry). |
| `mission.fob_rearm` | `bool` | - | - | As the mission file's "fob_rearm" (see the missions file entry). |
| `mission.formations` | `array` | - | - | As the mission file's "formations" (see the missions file entry). |
| `mission.forts` | `array` | - | - | As the mission file's "forts" (see the missions file entry). |
| `mission.generated_wing` | `bool` | - | - | As the mission file's "generated_wing" (see the missions file entry). |
| `mission.heavy_lasers` | `array` | - | - | As the mission file's "heavy_lasers" (see the missions file entry). |
| `mission.heavy_ship` | `object` | - | - | As the mission file's "heavy_ship" (see the missions file entry). |
| `mission.hl_calls_scripted` | `bool` | - | - | As the mission file's "hl_calls_scripted" (see the missions file entry). |
| `mission.hl_spot_charge` | `bool` | - | - | As the mission file's "hl_spot_charge" (see the missions file entry). |
| `mission.landing_craft` | `object` | - | - | As the mission file's "landing_craft" (see the missions file entry). |
| `mission.lift_rearm` | `bool` | - | - | As the mission file's "lift_rearm" (see the missions file entry). |
| `mission.params` | `array` | - | - | As the mission file's "params" (see the missions file entry). |
| `mission.player_wing` | `string` | - | - | As the mission file's "player_wing" (see the missions file entry). |
| `mission.propellant_capacity` | `number` | - | - | As the mission file's "propellant_capacity" (see the missions file entry). |
| `mission.reinforce` | `object` | - | - | As the mission file's "reinforce" (see the missions file entry). |
| `mission.resupply` | `object` | - | - | As the mission file's "resupply" (see the missions file entry). |
| `mission.ride_home` | `object` | - | - | As the mission file's "ride_home" (see the missions file entry). |
| `mission.steps` | `array` | - | - | As the mission file's "steps" (see the missions file entry). |
| `mission.weather` | `string` | - | - | As the mission file's "weather" (see the missions file entry). |
| `mission.zone` | `string` | - | - | As the mission file's "zone" (see the missions file entry). |
| `nest_formations` | `array<object>` | - | - | The nest's own formations (in place of the base mission's formations). |
| `nest_formations[]` | `object` | - | - | One BETA formation (a herd). |
| `nest_formations[].asleep` | `bool` | `false` | - | Hidden and not simulated until a cue wakes its group. |
| `nest_formations[].assault` | `bool` | `false` | - | Driven at the defence line instead of halting out of reach. |
| `nest_formations[].assault_speed` | `number` | `9.0` | at least 0 | Speed of the assault (m/s; the grade's assault knob multiplies it). |
| `nest_formations[].at` | `string` or `array<number>` | required | - | Where it stands: A place: [x, z] in metres, or "`role:<path>`" (the zone's role table), a story point name, or a placeholder (@prev_exit ...). |
| `nest_formations[].at[]` | `number` | - | - | A coordinate (m). |
| `nest_formations[].column` | `array` | - | - | [place, length m] or [x, z, length]: a stream rolling up on that place. |
| `nest_formations[].column[]` | `number` or `array<number>` | - | - | A place or the column's length (m). |
| `nest_formations[].count` | `int` | - | at least 1 | How many BETA (the grade's knobs multiply it). |
| `nest_formations[].drift` | `number` | - | - | How fast the herd wanders while idle (m/s). |
| `nest_formations[].group` | `string` | - | - | Its group name: cues wake / send a group; the formations of one group wake together. |
| `nest_formations[].laser_spread` | `number` | `70.0` | at least 0 | How far apart its Laser-class stand (m). |
| `nest_formations[].classes` | `object` | - | - | A mod's own BETA classes (data/beta_kinds.json "classes") in it. |
| `nest_formations[].classes.<class>` | `number` | - | 0 to 1 | That class's share of its BETA of the class it's based on. |
| `nest_formations[].lasers` | `int` | - | at least 0 | Laser-class in the herd. |
| `nest_formations[].lasers_roll` | `array<number>` | - | - | [lo, hi] Laser-class, rolled per sortie (replaces "lasers"). |
| `nest_formations[].lasers_roll[]` | `number` | - | - | Low or high count. |
| `nest_formations[].late` | `number` | `-1` | - | THE LATE LASER-CLASS: brought in this many seconds into the kill (-1 never). |
| `nest_formations[].lurk` | `bool` | `false` | - | Asleep and off every sensor until let out (unlurk). |
| `nest_formations[].mix` | `object` | - | - | Share of each kind (fractions; the rest stays Tank-class). |
| `nest_formations[].mix.destroyer` | `number` | - | 0 to 1 | Share of Destroyer-class (the Destroyer budget caps it per wave). |
| `nest_formations[].mix.grappler` | `number` | - | 0 to 1 | Share of Grappler-class. |
| `nest_formations[].mix.tank` | `number` | - | 0 to 1 | Share of Tank-class. |
| `nest_formations[].mix.warrior` | `number` | - | 0 to 1 | Share of Soldier-class. |
| `nest_formations[].nest_slot` | `int` | `0` | at least 0 | Only flies when the rolled nest has more than this many groups. |
| `nest_formations[].rx` | `number` | - | at least 0 | Half width of the herd (m). |
| `nest_formations[].rz` | `number` | - | at least 0 | Half depth of the herd (m). |
| `nest_groups` | `object` | - | - | Per nest size (the rolled groups of four Laser-class): names, aliases and facts. |
| `nest_groups.<n>` | `object` | - | - | For that many groups. |
| `nest_groups.<n>.alias` | `object` | - | - | Radio line aliases: line id -> line id. |
| `nest_groups.<n>.alias.<name>` | `string` | - | - | The line said instead. |
| `nest_groups.<n>.facts` | `array<object>` | - | - | Facts added to a stage's piece. |
| `nest_groups.<n>.facts[]` | `object` | - | - | One fact. |
| `nest_groups.<n>.facts[].en` | `string` | - | - | The fact in English. |
| `nest_groups.<n>.facts[].ja` | `string` | - | - | The fact in Japanese. |
| `nest_groups.<n>.facts[].stage` | `id` | - | - | The stage whose piece gets it. |
| `nest_groups.<n>.facts[].when` | `string` | - | - | "brief" (in the briefing) or "`beat:<id>`" (revealed as that beat begins). |
| `nest_groups.<n>.names` | `object` | - | - | {label} names over the role table's. |
| `nest_groups.<n>.names.<name>` | `string` | - | - | Text for {`<name>`}. |
| `objective` | `object` | - | - | The sortie's objective. |
| `objective._<comment>` | `any` | - | - | A comment: not read. |
| `objective.en` | `string` | - | - | Not read by the game (a note / leftover). |
| `objective.group` | `string` | `"nest"` | - | The formation group that is the objective. |
| `objective.ja` | `string` | - | - | Not read by the game (a note / leftover). |
| `objective.kind` | `string` | `"lasers"` | one of `lasers`, `hold`, `evac`, `tsf` | What it is (the validator's check). |
| `objective.min_saved` | `number` | `0.5` | 0 to 1 | Share of the civilians that must get out. |
| `pack_briefing` | `object` | - | - | A type's own briefing for a piece: {"`<stage>_<variant>`": steps} in place of the piece's "briefing". |
| `pack_briefing.<pick>` | `array<object>` | - | - | The steps for that piece. |
| `pack_briefing.<pick>[]` | `object` | - | - | One briefing step: a voiced line with what it draws on the map. |
| `pack_briefing.<pick>[]._<comment>` | `any` | - | - | A comment: not read. |
| `pack_briefing.<pick>[].cam` | `object` or `array` | - | - | Camera: [place, span m], [x, z, span m] or {fit, pad}. |
| `pack_briefing.<pick>[].cam.fit` | `array` | - | - | Places the camera frames together. |
| `pack_briefing.<pick>[].cam.fit[]` | `string` or `array<number>` | - | - | A place: [x, z] in metres, or "`role:<path>`" (the zone's role table), a story point name, or a placeholder (@prev_exit ...). |
| `pack_briefing.<pick>[].cam.pad` | `number` | - | at least 0 | Margin round the framed places (m). |
| `pack_briefing.<pick>[].cam[]` | `any` | - | - | A camera list item: a place or a span in metres. |
| `pack_briefing.<pick>[].chip` | `int` | - | at least 0 | Index into the mission's "steps" chips that lights with this step. |
| `pack_briefing.<pick>[].do` | `array<object>` | - | - | Map elements drawn from this step on. |
| `pack_briefing.<pick>[].do[]` | `object` | - | - | One map element; "t" picks the kind. |
| `pack_briefing.<pick>[].do[].at` | `string` or `array<number>` | - | - | A place: [x, z] in metres, or "`role:<path>`" (the zone's role table), a story point name, or a placeholder (@prev_exit ...). (mark, note, area, ally, objective, laser, beta) |
| `pack_briefing.<pick>[].do[].col` | `string` | - | one of `amber`, `cyan`, `red`, `laser`, `ally`, `green`, `white` | Colour. |
| `pack_briefing.<pick>[].do[].dashed` | `bool` | `false` | - | kind route: a dashed line. |
| `pack_briefing.<pick>[].do[].delay` | `number` | `0` | at least 0 | Seconds into the step before it draws. |
| `pack_briefing.<pick>[].do[].flight` | `int` | - | at least 0 | kind route: moving pips along it (a flight of n). |
| `pack_briefing.<pick>[].do[].from` | `string` or `array<number>` or `object` | - | - | kind advance / bombers: where the arrow starts (a place, or {p, dx, dz}). |
| `pack_briefing.<pick>[].do[].from.dz` | `number` | - | - | Offset north-south from the base place (m). |
| `pack_briefing.<pick>[].do[].from.p` | `string` | - | - | The base place of an offset place. |
| `pack_briefing.<pick>[].do[].id` | `string` | - | - | The element's id (for "clear"). |
| `pack_briefing.<pick>[].do[].ids` | `array<string>` | - | - | kind clear: the ids taken off the map. |
| `pack_briefing.<pick>[].do[].ids[]` | `string` | - | - | An element id. |
| `pack_briefing.<pick>[].do[].keep` | `bool` | `false` | - | Stays bright on later steps. |
| `pack_briefing.<pick>[].do[].kind` | `string` | - | - | kind mark: cp, base, lz, rally or x; kind ally: flight or armour. |
| `pack_briefing.<pick>[].do[].label` | `string` | - | - | The element's label ({front_name} and other names are filled in). |
| `pack_briefing.<pick>[].do[].label_at` | `int` | - | at least 0 | kind route: the route point the label sits at. |
| `pack_briefing.<pick>[].do[].pts` | `string` or `array` | - | - | kind route: the route's places in order (a "role:" list splices in). |
| `pack_briefing.<pick>[].do[].pts[]` | `string` or `array<number>` | - | - | A place: [x, z] in metres, or "`role:<path>`" (the zone's role table), a story point name, or a placeholder (@prev_exit ...). |
| `pack_briefing.<pick>[].do[].pts[][]` | `number` | - | - | A coordinate (m). |
| `pack_briefing.<pick>[].do[].r` | `number` | - | at least 0 | kind area / objective: radius (m). |
| `pack_briefing.<pick>[].do[].secs` | `number` | - | at least 0 | Seconds it takes to animate in. |
| `pack_briefing.<pick>[].do[].t` | `string` | required | one of `route`, `mark`, `beta`, `advance`, `laser`, `ally`, `objective`, `note`, `area`, `bombers`, `clear`, `horde`, `est`, `sat`, `hunt_breaches`, `hunt_targets`, `hunt_sectors` | The element's kind (hunt_*: a SEARCH AND DESTROY sortie's own marks, filled in by the compile). |
| `pack_briefing.<pick>[].do[].to` | `string` or `array<number>` | - | - | kind advance / bombers / beta / horde / sat: where it heads. |
| `pack_briefing.<pick>[].en` | `string` | - | - | Subtitle text in English when the step has no recorded line. |
| `pack_briefing.<pick>[].ja` | `string` | - | - | Subtitle text in Japanese when the step has no recorded line. |
| `pack_briefing.<pick>[].line` | `string` | - | - | The voiced line's id in data/briefing_lines.json (a roll picks its _v2 / _v3 takes at random). |
| `pack_briefing.<pick>[].params` | `array<string>` | - | - | Mission "params" rows (by key) revealed and lit with this step. |
| `pack_briefing.<pick>[].params[]` | `string` | - | - | One params row key. |
| `pack_briefing.<pick>[].secs` | `number` | - | at least 0 | Least seconds on screen (default: the voice's length or a reading time). |
| `pack_briefing.<pick>[].title` | `string` | - | - | The step's caption on the map. |
| `params_over` | `object` | - | - | A piece's params row worded for this type: {KEY: text}. |
| `params_over.<row_key>` | `string` | - | - | The row's text. |
| `rel_places` | `object` | - | - | Places relative to the zone's line: name -> [ahead m, right m] (`role:rel.<name>`). |
| `rel_places.<name>` | `array` | - | - | [ahead, right] in metres, or a list of them; "fixed" 4th item: not mirrored by the side roll. |
| `retired` | `object` | - | - | Retired variants: {"`<stage>``:<old>`": new variant} (a roll naming the old flies the new). |
| `retired.<pick>` | `id` | - | - | The variant that flies instead. |
| `sat_fix` | `object` | - | - | THE SATELLITE FIX (to the story). |
| `sat_fix._<comment>` | `any` | - | - | A comment: not read. |
| `sat_fix.at` | `array<number>` or `number` | `25` | - | [lo, hi] seconds in (rolled per sortie). |
| `sat_fix.at[]` | `number` | - | at least 0 | Seconds. |
| `sat_fix.line` | `string` | - | - | Radio line when the fix comes. |
| `sea` | `object` | - | - | THE SEA: bands of BETA out of the sea (to the director). |
| `sea._<comment>` | `any` | - | - | A comment: not read. |
| `sea.bands` | `int` | `32` | at least 0 | How many bands. |
| `sea.count` | `array<number>` | `[80, 200]` | - | [lo, hi] BETA per band. |
| `sea.count[]` | `int` | - | at least 0 | A count. |
| `sea.dust` | `number` | `0.3` | at least 0 | Dust (x). |
| `sea.env_k` | `number` | `1.6` | at least 0 | Envelopment speed factor. |
| `sea.env_r` | `number` | `1800.0` | at least 0 | Envelopment radius (m). |
| `sea.env_ring` | `number` | `450.0` | at least 0 | Envelopment ring width (m). |
| `sea.env_share` | `number` | `0.4` | 0 to 1 | Share of bands that envelop. |
| `sea.far` | `number` | `1500.0` | at least 0 | How far past the line bands may start (m). |
| `sea.mix` | `object` | `{"tank": 0.85, "grappler": 0.12, "warrior": 0.01, "destro...` | - | Kind shares. |
| `sea.mix.destroyer` | `number` | - | 0 to 1 | Share of that kind. |
| `sea.mix.grappler` | `number` | - | 0 to 1 | Share of that kind. |
| `sea.mix.tank` | `number` | - | 0 to 1 | Share of that kind. |
| `sea.mix.warrior` | `number` | - | 0 to 1 | Share of that kind. |
| `sea.near` | `number` | `2500.0` | at least 0 | Nearest a band starts (m from the objective). |
| `sea.rx` | `number` | `110.0` | at least 0 | Half width of a band (m, grows with its count). |
| `sea.rz` | `number` | `70.0` | at least 0 | Half depth of a band (m). |
| `sea.speed` | `array<number>` | `[4.0, 7.0]` | - | [lo, hi] speed (m/s). |
| `sea.speed[]` | `number` | - | at least 0 | Speed. |
| `sea.width` | `number` | `1300.0` | at least 0 | Width of the sea lane (m). |
| `stages` | `array<object>` | required | - | The sortie's stages in order; each rolls one variant (piece). |
| `stages[]` | `object` | - | - | One stage. |
| `stages[]._<comment>` | `any` | - | - | A comment: not read. |
| `stages[].id` | `id` | required | - | The stage id (the pieces are `<stage>_<variant>.json`). |
| `stages[].name` | `string` | - | - | Not read by the game (a note / leftover). |
| `stages[].variants` | `array<string>` | required | - | The variant ids it can roll. |
| `stages[].variants[]` | `id` | - | - | A variant id. |
| `story` | `object` | - | - | The story block's fixed keys (beats, points and groups come from the pieces). |
| `story._<comment>` | `any` | - | - | A comment: not read. |
| `story.<key>` | `any` | - | - | Any story key, same meaning as in a mission's "story" (see missions-story). |
| `story.air_start` | `bool` | - | - | As the story's "air_start" (see missions-story). |
| `story.beta_speed` | `number` | - | - | As the story's "beta_speed" (see missions-story). |
| `story.carrier_start` | `object` | - | - | As the story's "carrier_start" (see missions-story). |
| `story.ceiling_fall` | `object` | - | - | As the story's "ceiling_fall" (see missions-story). |
| `story.death_cams` | `bool` | - | - | As the story's "death_cams" (see missions-story). |
| `story.death_debrief` | `number` | - | - | As the story's "death_debrief" (see missions-story). |
| `story.debrief_title` | `string` | - | - | As the story's "debrief_title" (see missions-story). |
| `story.fleet` | `object` | - | - | As the story's "fleet" (see missions-story). |
| `story.flight` | `array` | - | - | As the story's "flight" (see missions-story). |
| `story.flight_flanks` | `object` | - | - | As the story's "flight_flanks" (see missions-story). |
| `story.flight_name` | `string` | - | - | As the story's "flight_name" (see missions-story). |
| `story.flight_slots` | `object` | - | - | As the story's "flight_slots" (see missions-story). |
| `story.flightplan` | `bool` | - | - | As the story's "flightplan" (see missions-story). |
| `story.follow` | `object` | - | - | As the story's "follow" (see missions-story). |
| `story.laser_far` | `object` | - | - | As the story's "laser_far" (see missions-story). |
| `story.lasers_reveal` | `string` | - | - | As the story's "lasers_reveal" (see missions-story). |
| `story.open_map` | `bool` | `false` | - | A map with no route of its own (ASHFALL, SADO ISLAND, the empty maps): the AI wing follows the host's TSF. |
| `story.plan_labels` | `object` | - | - | As the story's "plan_labels" (see missions-story). |
| `story.player_label` | `string` | - | - | As the story's "player_label" (see missions-story). |
| `story.player_spot` | `array` | - | - | As the story's "player_spot" (see missions-story). |
| `story.queue_expire` | `number` | - | - | As the story's "queue_expire" (see missions-story). |
| `story.radio_tail` | `number` | - | - | As the story's "radio_tail" (see missions-story). |
| `story.sortie` | `bool` | - | - | As the story's "sortie" (see missions-story). |
| `story.sortie_park` | `object` | - | - | As the story's "sortie_park" (see missions-story). |
| `story.strain_marks` | `bool` | - | - | As the story's "strain_marks" (see missions-story). |
| `story.success_endings` | `array` | - | - | As the story's "success_endings" (see missions-story). |
| `story.title` | `string` | - | - | As the story's "title" (see missions-story). |
| `story.tsf_fight` | `object` | - | - | As the story's "tsf_fight" (see missions-story). |
| `subrolls` | `object` | - | - | Extra rolls: "nest_site" (which nest site), "side" (which end of the line). |
| `subrolls.nest_site` | `any` | - | - | Present: the nest site is rolled among the zone's nest_sites. |
| `subrolls.side` | `any` | - | - | Present: a side (+1 / -1) is rolled (mirrors role:rel.*). |
| `tier_knobs` | `object` | - | - | Old tier knobs per tier word (types without grades). |
| `tier_knobs.<tier>` | `object` | - | one of `hard`, `harder`, `brutal` | Knobs at that tier (beta_k ...). |
| `tier_knobs.<tier>.beta_k` | `number` | `1.0` | at least 0 | Multiplies the BETA counts. |
| `tier_name` | `string` | `" - %s TIER"` | - | Added to the mission name with the grade (%s = the grade letter). |
| `tiers` | `object` | `{"hard": 1}` | - | A type without grades: tier word -> weight. |
| `tiers.<tier>` | `number` | - | at least 0; one of `hard`, `harder`, `brutal` | Weight of that tier. |
| `wave_line` | `object` | - | - | The BETA wave as a broad front: dormant flanks either side of the crossing waves. |
| `wave_line._<comment>` | `any` | - | - | A comment: not read. |
| `wave_line.carpet_after` | `number` | `12.0` | at least 0 | The bombers' carpet this long after the ETA (s). |
| `wave_line.gap` | `number` | `700.0` | at least 0 | Kept clear either side of a lead route (m). |
| `wave_line.groups` | `array<string>` | `[]` | - | The groups whose waves become ranks. |
| `wave_line.groups[]` | `string` | - | - | A formation group. |
| `wave_line.half_w` | `number` | `2600.0` | at least 0 | How far either side the flanks reach (m). |
| `wave_line.keep_clear` | `array<string>` | `[]` | - | Places the flanks keep clear of. |
| `wave_line.keep_clear[]` | `string` | - | - | A place: [x, z] in metres, or "`role:<path>`" (the zone's role table), a story point name, or a placeholder (@prev_exit ...). |
| `wave_line.mix` | `object` | `{"tank": 0.66, "warrior": 0.27, "grappler": 0.07}` | - | The flanks' mix. |
| `wave_line.mix.destroyer` | `number` | - | 0 to 1 | Share of that kind. |
| `wave_line.mix.grappler` | `number` | - | 0 to 1 | Share of that kind. |
| `wave_line.mix.tank` | `number` | - | 0 to 1 | Share of that kind. |
| `wave_line.mix.warrior` | `number` | - | 0 to 1 | Share of that kind. |
| `wave_line.per_km` | `number` | `170.0` | at least 0 | BETA per km of flank. |
| `wave_line.rank_at` | `array<string>` | `[]` | - | The carpet's ranks at these places, no standing flanks. |
| `wave_line.rank_at[]` | `string` | - | - | A place: [x, z] in metres, or "`role:<path>`" (the zone's role table), a story point name, or a placeholder (@prev_exit ...). |
| `wave_line.rz` | `number` | `95.0` | at least 0 | Depth of a rank (m). |
| `wave_line.seg_w` | `number` | `800.0` | at least 0 | Width of one flank segment (m). |
| `wave_line.valley_gap` | `number` | `0.0` | at least 0 | Carpet rows this far apart up the valley (m; 0 none). |
| `weather_facts` | `object` | - | - | A briefed fact per rolled sky. |
| `weather_facts.<preset>` | `object` | - | - | The fact for that preset. |
| `weather_facts.<preset>.en` | `string` | - | - | The fact in English. |
| `weather_facts.<preset>.ja` | `string` | - | - | The fact in Japanese. |
| `weathers` | `object` | - | - | The sky, rolled per sortie: preset -> weight. |
| `weathers.<preset>` | `number` | - | at least 0 | Weight of a scripts/weather.gd preset. |
| `mission.allies[]` | `object` | - | - | One allied group. |
| `mission.allies[].type` | `id` | `"mbt"` | - | The vehicle type: a key of data/allies.json (mbt, ifv, jeep, truck, mlrs, howitzer, spg, a6, a10, bus ...). |
| `mission.allies[].name` | `string` | `"<type>_<n>"` | - | Its name: cues and orders use it. |
| `mission.allies[].at` | `array<number>` or `string` or `object` | `[0, 0]` | - | Where it forms up: [x, z] (m), {x, z} or a zone place name. |
| `mission.allies[].count` | `int` | `1` | - | How many vehicles. |
| `mission.allies[].orders` | `string` | `"hold"` | one of `hold`, `advance`, `retreat`, `fire_at`, `patrol`, `go`, `silent` | Its first orders. |
| `mission.allies[].face` | `number` or `string` | `0` | - | Facing (deg, 0 = north / -z). |
| `mission.allies[].offset` | `array<number>` | `[0, 0]` | - | [x, z] offset in its facing frame (m). |
| `mission.allies[].formation` | `string` | `"line"` | one of `line`, `column`, `wedge` | How it forms up. |
| `mission.allies[].spacing` | `number` | - | - | Gap between vehicles (m; default from its size). |
| `mission.allies[].route` | `array` | `[]` | - | Points it drives in column first, then forms up at "at". |
| `mission.allies[].target` | `array<number>` or `string` | - | - | fire_at: the point its guns shell. |
| `mission.allies[].rally` | `array<number>` or `string` | - | - | retreat: where it falls back to (default 800 m from the threat). |
| `mission.allies[].distance` | `number` | `500` | - | advance: how far it moves toward the threat (m). |
| `mission.allies[].speed` | `number` | - | - | Its top speed cap (m/s). |
| `mission.allies[].pace` | `number` | - | - | Its own pace over the type's speed (m/s). |
| `mission.allies[].wrecked` | `int` | `0` | - | The first N start as burning wrecks. |
| `mission.allies[].delay` | `number` | - | - | Holds fire this long at the start (s). |
| `mission.allies[].range_k` | `number` | `1` | - | Its weapons' reach (x). |
| `mission.allies[].ammo_k` | `number` | `1` | - | Its magazines (x); a rearm refills to this. |
| `mission.allies[].go_spacing` | `number` | - | - | "go" orders: the line this wide where it's sent (m). |
| `mission.allies[].held_back` | `any` | - | - | Present: kept out of the fight until ordered in. |
| `mission.allies[].livery` | `string` or `object` | - | - | A walker's livery (over the type's). |
| `mission.allies[].leash` | `number` | - | - | A walker's leash from its post (m). |
| `mission.allies[].a10_rack` | `bool` | `false` | - | A reloading stand in front of it (walkers with a mech). |
| `mission.allies[].at[]` | `number` | - | - | A coordinate (m). |
| `mission.allies[].offset[]` | `number` | - | - | Offset (m). |
| `mission.allies[].route[]` | `array<number>` or `string` | - | - | A route point. |
| `mission.allies[].route[][]` | `number` | - | - | A coordinate (m). |
| `mission.allies[].target[]` | `number` | - | - | A coordinate (m). |
| `mission.allies[].rally[]` | `number` | - | - | A coordinate (m). |
| `mission.allies[].at.x` | `number` | - | - | World x (m). |
| `mission.allies[].at.z` | `number` | - | - | World z (m). |
| `mission.allies[]._<comment>` | `any` | - | - | A comment: not read. |
| `mission.allies_later.<wave>` | `array<object>` | - | - | That wave's groups (craft i brings group i). |
| `mission.allies_later.<wave>[]` | `object` | - | - | One allied group. |
| `mission.allies_later.<wave>[].type` | `id` | `"mbt"` | - | The vehicle type: a key of data/allies.json (mbt, ifv, jeep, truck, mlrs, howitzer, spg, a6, a10, bus ...). |
| `mission.allies_later.<wave>[].name` | `string` | `"<type>_<n>"` | - | Its name: cues and orders use it. |
| `mission.allies_later.<wave>[].at` | `array<number>` or `string` or `object` | `[0, 0]` | - | Where it forms up: [x, z] (m), {x, z} or a zone place name. |
| `mission.allies_later.<wave>[].count` | `int` | `1` | - | How many vehicles. |
| `mission.allies_later.<wave>[].orders` | `string` | `"hold"` | one of `hold`, `advance`, `retreat`, `fire_at`, `patrol`, `go`, `silent` | Its first orders. |
| `mission.allies_later.<wave>[].face` | `number` or `string` | `0` | - | Facing (deg, 0 = north / -z). |
| `mission.allies_later.<wave>[].offset` | `array<number>` | `[0, 0]` | - | [x, z] offset in its facing frame (m). |
| `mission.allies_later.<wave>[].formation` | `string` | `"line"` | one of `line`, `column`, `wedge` | How it forms up. |
| `mission.allies_later.<wave>[].spacing` | `number` | - | - | Gap between vehicles (m; default from its size). |
| `mission.allies_later.<wave>[].route` | `array` | `[]` | - | Points it drives in column first, then forms up at "at". |
| `mission.allies_later.<wave>[].target` | `array<number>` or `string` | - | - | fire_at: the point its guns shell. |
| `mission.allies_later.<wave>[].rally` | `array<number>` or `string` | - | - | retreat: where it falls back to (default 800 m from the threat). |
| `mission.allies_later.<wave>[].distance` | `number` | `500` | - | advance: how far it moves toward the threat (m). |
| `mission.allies_later.<wave>[].speed` | `number` | - | - | Its top speed cap (m/s). |
| `mission.allies_later.<wave>[].pace` | `number` | - | - | Its own pace over the type's speed (m/s). |
| `mission.allies_later.<wave>[].wrecked` | `int` | `0` | - | The first N start as burning wrecks. |
| `mission.allies_later.<wave>[].delay` | `number` | - | - | Holds fire this long at the start (s). |
| `mission.allies_later.<wave>[].range_k` | `number` | `1` | - | Its weapons' reach (x). |
| `mission.allies_later.<wave>[].ammo_k` | `number` | `1` | - | Its magazines (x); a rearm refills to this. |
| `mission.allies_later.<wave>[].go_spacing` | `number` | - | - | "go" orders: the line this wide where it's sent (m). |
| `mission.allies_later.<wave>[].held_back` | `any` | - | - | Present: kept out of the fight until ordered in. |
| `mission.allies_later.<wave>[].livery` | `string` or `object` | - | - | A walker's livery (over the type's). |
| `mission.allies_later.<wave>[].leash` | `number` | - | - | A walker's leash from its post (m). |
| `mission.allies_later.<wave>[].a10_rack` | `bool` | `false` | - | A reloading stand in front of it (walkers with a mech). |
| `mission.allies_later.<wave>[].at[]` | `number` | - | - | A coordinate (m). |
| `mission.allies_later.<wave>[].offset[]` | `number` | - | - | Offset (m). |
| `mission.allies_later.<wave>[].route[]` | `array<number>` or `string` | - | - | A route point. |
| `mission.allies_later.<wave>[].route[][]` | `number` | - | - | A coordinate (m). |
| `mission.allies_later.<wave>[].target[]` | `number` | - | - | A coordinate (m). |
| `mission.allies_later.<wave>[].rally[]` | `number` | - | - | A coordinate (m). |
| `mission.allies_later.<wave>[].at.x` | `number` | - | - | World x (m). |
| `mission.allies_later.<wave>[].at.z` | `number` | - | - | World z (m). |
| `mission.allies_later.<wave>[].of` | `int` | `1` | - | A convoy placeholder: how many groups it stands for. |
| `mission.allies_later.<wave>[]._<comment>` | `any` | - | - | A comment: not read. |
| `mission.allies_later.<wave>[]._convoy` | `any` | - | - | A convoy placeholder's marker (read as data, not a comment). |
| `mission.ally_aim.near` | `number` | - | - | Full accuracy within this (m). |
| `mission.ally_aim.far` | `number` | - | - | The worst accuracy from this (m). |
| `mission.ally_aim.spread_x` | `number` | - | - | Direct fire's spread at "far" (x). |
| `mission.ally_aim.shell_scatter` | `number` | - | - | A main gun's shell lands up to this share of the range off at "far". |
| `mission.briefer.name` | `string` | `"CAPT. KURENAI"` | - | The name plate. |
| `mission.briefer.portrait` | `id` | `"kurenai"` | - | `assets/portraits/<id>.png` (and `<id>_talk.png`); s1 / hq / kurenai bring their own lounge figure. |
| `mission.briefer.mouth` | `array<number>` | - | - | [x, y, width] of the mouth on the 256 px portrait. |
| `mission.briefer.mouth[]` | `number` | - | - | Pixels. |
| `mission.defences.seed` | `int` | `1` | - | Its random seed. |
| `mission.defences.garrison` | `string` | `"full"` | one of `full`, `half`, `skeleton`, `none` | How many soldiers man the lines. |
| `mission.defences.aim` | `object` | - | - | The guns' aim, less accurate at range. |
| `mission.defences.aim.near` | `number` | `300` | - | Full accuracy within this (m). |
| `mission.defences.aim.far` | `number` | `900` | - | The worst from this (m). |
| `mission.defences.aim.far_hit` | `number` | `1` | - | The hit chance's share left at "far". |
| `mission.defences.lines` | `array<object>` | - | - | Trench lines. |
| `mission.defences.lines[]` | `object` | - | - | One trench line. |
| `mission.defences.lines[].line` | `array<array<number>>` | - | - | The trench line's points [[x, z], ...] (or zone place names). |
| `mission.defences.lines[].front` | `array<number>` | `[0, -1]` | - | [dx, dz] toward the enemy. |
| `mission.defences.lines[].enemy` | `array<number>` | - | - | Or: a point [x, z] the line faces. |
| `mission.defences.lines[].depth` | `int` | `2` | 1 to 3 | Trench rows (1 to 3). |
| `mission.defences.lines[].row_gap` | `number` | `70` | - | Gap between rows (m). |
| `mission.defences.lines[].comm_every` | `number` | `220` | - | A communication trench every this many m. |
| `mission.defences.lines[].bunkers` | `int` | `0` | - | Bunkers along it. |
| `mission.defences.lines[].pillboxes` | `int` | `0` | - | Pillboxes along it. |
| `mission.defences.lines[].wire` | `bool` | `true` | - | Wire belts in front. |
| `mission.defences.lines[].hedgehogs` | `bool` | `true` | - | Hedgehog fields in front. |
| `mission.defences.lines[].mines` | `bool` | `true` | - | Minefield signs in front. |
| `mission.defences.lines[].searchlights` | `number` | `600` | - | Searchlights this many m apart (0: none). |
| `mission.defences.lines[].command` | `bool` | `true` | - | A command post with its radio mast. |
| `mission.defences.lines[].ammo` | `int` | `2` | - | Ammo dumps. |
| `mission.defences.lines[].garrison` | `string` | - | one of `full`, `half`, `skeleton`, `none` | This line's own garrison. |
| `mission.defences.lines[].hasty` | `bool` | `false` | - | No trenches: sandbagged gun pits every "every" m. |
| `mission.defences.lines[].pits` | `array<string>` | `["hmg", "hmg", "autocannon"]` | - | hasty: the pits' gun kinds in turn. |
| `mission.defences.lines[].every` | `number` | `90` | - | hasty: a pit every this many m. |
| `mission.defences.lines[].guns` | `array<object>` | - | - | Guns along it: {type, count} or {type, every m}, or one at a place. |
| `mission.defences.lines[].line[]` | `array<number>` or `string` | - | - | A point. |
| `mission.defences.lines[].line[][]` | `number` | - | - | A coordinate (m). |
| `mission.defences.lines[].front[]` | `number` | - | - | One axis. |
| `mission.defences.lines[].enemy[]` | `number` | - | - | A coordinate (m). |
| `mission.defences.lines[].pits[]` | `string` | - | - | A gun kind. |
| `mission.defences.lines[].guns[]` | `object` | - | - | One gun spec. |
| `mission.defences.lines[].guns[].type` | `string` | `"hmg"` | one of `hmg`, `autocannon`, `heavy`, `mortar`, `rockets`, `bunker`, `pillbox`, `command`, `ammo` | The gun. |
| `mission.defences.lines[].guns[].count` | `int` | `0` | - | How many along the line. |
| `mission.defences.lines[].guns[].every` | `number` | - | - | Or: one every this many m. |
| `mission.defences.lines[].guns[].offset` | `number` | `0` | - | Moved this far back from its usual place (m). |
| `mission.defences.lines[].guns[].group` | `int` | `1` | - | Guns per pit (mortars 2). |
| `mission.defences.lines[].guns[].at` | `array<number>` or `string` | - | - | One gun at this place instead. |
| `mission.defences.lines[].guns[].at[]` | `number` | - | - | A coordinate (m). |
| `mission.defences.lines[].guns[].facing` | `number` | - | - | That gun's facing (deg). |
| `mission.defences.line` | `array<array<number>>` | - | - | The trench line's points [[x, z], ...] (or zone place names). |
| `mission.defences.front` | `array<number>` | `[0, -1]` | - | [dx, dz] toward the enemy. |
| `mission.defences.enemy` | `array<number>` | - | - | Or: a point [x, z] the line faces. |
| `mission.defences.depth` | `int` | `2` | 1 to 3 | Trench rows (1 to 3). |
| `mission.defences.row_gap` | `number` | `70` | - | Gap between rows (m). |
| `mission.defences.comm_every` | `number` | `220` | - | A communication trench every this many m. |
| `mission.defences.bunkers` | `int` | `0` | - | Bunkers along it. |
| `mission.defences.pillboxes` | `int` | `0` | - | Pillboxes along it. |
| `mission.defences.wire` | `bool` | `true` | - | Wire belts in front. |
| `mission.defences.hedgehogs` | `bool` | `true` | - | Hedgehog fields in front. |
| `mission.defences.mines` | `bool` | `true` | - | Minefield signs in front. |
| `mission.defences.searchlights` | `number` | `600` | - | Searchlights this many m apart (0: none). |
| `mission.defences.command` | `bool` | `true` | - | A command post with its radio mast. |
| `mission.defences.ammo` | `int` | `2` | - | Ammo dumps. |
| `mission.defences.hasty` | `bool` | `false` | - | No trenches: sandbagged gun pits every "every" m. |
| `mission.defences.pits` | `array<string>` | `["hmg", "hmg", "autocannon"]` | - | hasty: the pits' gun kinds in turn. |
| `mission.defences.every` | `number` | `90` | - | hasty: a pit every this many m. |
| `mission.defences.guns` | `array<object>` | - | - | Guns along it: {type, count} or {type, every m}, or one at a place. |
| `mission.defences.line[]` | `array<number>` or `string` | - | - | A point. |
| `mission.defences.line[][]` | `number` | - | - | A coordinate (m). |
| `mission.defences.front[]` | `number` | - | - | One axis. |
| `mission.defences.enemy[]` | `number` | - | - | A coordinate (m). |
| `mission.defences.pits[]` | `string` | - | - | A gun kind. |
| `mission.defences.guns[]` | `object` | - | - | One gun spec. |
| `mission.defences.guns[].type` | `string` | `"hmg"` | one of `hmg`, `autocannon`, `heavy`, `mortar`, `rockets`, `bunker`, `pillbox`, `command`, `ammo` | The gun. |
| `mission.defences.guns[].count` | `int` | `0` | - | How many along the line. |
| `mission.defences.guns[].every` | `number` | - | - | Or: one every this many m. |
| `mission.defences.guns[].offset` | `number` | `0` | - | Moved this far back from its usual place (m). |
| `mission.defences.guns[].group` | `int` | `1` | - | Guns per pit (mortars 2). |
| `mission.defences.guns[].at` | `array<number>` or `string` | - | - | One gun at this place instead. |
| `mission.defences.guns[].at[]` | `number` | - | - | A coordinate (m). |
| `mission.defences.guns[].facing` | `number` | - | - | That gun's facing (deg). |
| `mission.defences.positions` | `array<object>` | - | - | Single placed positions. |
| `mission.defences.positions[]` | `object` | - | - | One position. |
| `mission.defences.positions[].prefab` | `string` | `"hmg"` | one of `hmg`, `autocannon`, `heavy`, `mortar`, `rockets`, `bunker`, `pillbox`, `command`, `ammo`, `strongpoint`, `mortar_battery`, `heavy_battery` | What's placed. |
| `mission.defences.positions[].at` | `array<number>` or `string` | `[0, 0]` | - | Where: [x, z] (m) or a zone place name. |
| `mission.defences.positions[].at[]` | `number` | - | - | A coordinate (m). |
| `mission.defences.positions[].facing` | `number` | - | - | Facing (deg, 0 north, 90 east). |
| `mission.defences.positions[].front` | `array<number>` | - | - | Or: the way it faces [dx, dz]. |
| `mission.defences.positions[].front[]` | `number` | - | - | One axis. |
| `mission.defences.ridge` | `array<object>` | - | - | THE SEAWALL's ridge sites (batteries, radars, masts): see the zone's defences. |
| `mission.defences.ridge_front` | `array<number>` | - | - | The way the ridge sites face [dx, dz]. |
| `mission.defences.ridge_reach` | `number` | - | - | How far the ridge sites reach (m). |
| `mission.defences._<comment>` | `any` | - | - | A comment: not read. |
| `mission.fleet.carrier` | `array<number>` | `[0, 0, 0]` | - | The TSF carrier [x, z, heading deg]. |
| `mission.fleet.carrier[]` | `number` | - | - | x, z (m) or heading (deg). |
| `mission.fleet.carrier_model` | `id` | `"tsf_carrier"` | - | The carrier's hull. |
| `mission.fleet.carriers` | `array<array>` | - | - | More carriers [x, z, heading, allies' pad bool]. |
| `mission.fleet.carriers[]` | `array` | - | - | One carrier. |
| `mission.fleet.carriers[][]` | `number` or `bool` | - | - | x, z, heading; true: its deck is ground for the allies. |
| `mission.fleet.carriers_model` | `id` | - | - | Those carriers' hull (default carrier_model). |
| `mission.fleet.battleships` | `array<array>` | - | - | [[x, z, heading, hull number], ...]. |
| `mission.fleet.battleships[]` | `array<number>` | - | - | One battleship. |
| `mission.fleet.battleships[][]` | `number` | - | - | x, z (m), heading (deg), hull number. |
| `mission.fleet.escorts` | `array<array>` | - | - | Destroyer escorts [[x, z, heading], ...]. |
| `mission.fleet.escorts[]` | `array<number>` | - | - | One escort. |
| `mission.fleet.escorts[][]` | `number` | - | - | x, z (m), heading (deg). |
| `mission.fleet.bombard` | `object` | - | - | The battleships' shelling (story cue [t, "fleet_fire", true/false]). |
| `mission.fleet.bombard.at` | `array<array<number>>` | - | - | Points shelled [[x, z], ...]. |
| `mission.fleet.bombard.at[]` | `array<number>` | - | - | A point. |
| `mission.fleet.bombard.at[][]` | `number` | - | - | A coordinate (m). |
| `mission.fleet.bombard.gap` | `number` | `9` | - | Seconds between salvos. |
| `mission.fleet.bombard.tof` | `number` | `8` | - | Shell flight time (s). |
| `mission.fleet.bombard.first` | `number` | `3` | - | Seconds before the first. |
| `mission.fleet.bombard.stagger` | `number` | `1.4` | - | Seconds between guns. |
| `mission.fleet.bombard.seed` | `number` | `46` | - | Its random seed. |
| `mission.fleet.bombard.ships` | `array<int>` | - | - | Which battleships fire (bombard default: all but the far_bombard's). |
| `mission.fleet.bombard.ships[]` | `int` | - | - | A battleship index. |
| `mission.fleet.far_bombard` | `object` | - | - | The far battleships' shelling down the coast (flashes only), on all mission. |
| `mission.fleet.far_bombard.at` | `array<array<number>>` | - | - | Points shelled [[x, z], ...]. |
| `mission.fleet.far_bombard.at[]` | `array<number>` | - | - | A point. |
| `mission.fleet.far_bombard.at[][]` | `number` | - | - | A coordinate (m). |
| `mission.fleet.far_bombard.gap` | `number` | `16` | - | Seconds between salvos. |
| `mission.fleet.far_bombard.tof` | `number` | `10` | - | Shell flight time (s). |
| `mission.fleet.far_bombard.first` | `number` | `6` | - | Seconds before the first. |
| `mission.fleet.far_bombard.stagger` | `number` | `5` | - | Seconds between guns. |
| `mission.fleet.far_bombard.seed` | `number` | `47` | - | Its random seed. |
| `mission.fleet.far_bombard.ships` | `array<int>` | - | - | Which battleships fire (bombard default: all but the far_bombard's). |
| `mission.fleet.far_bombard.ships[]` | `int` | - | - | A battleship index. |
| `mission.fleet.damage` | `object` | - | - | The fleet under fire: the Laser-class burn the ships, a Heavy Laser-class cripples one (our carrier only scarred). |
| `mission.fleet.damage.protect` | `any` | - | - | Not read by the game (a note / leftover): our carrier is always the protected ship. |
| `mission.fleet.damage.seed` | `int` | `77` | - | Its random seed. |
| `mission.fleet.damage.far_lasers` | `array<array<number>>` | - | - | Where the front's far-off beams come from, for ships out of every real Laser-class's reach [[x, z], ...]. |
| `mission.fleet.damage.far_lasers[]` | `array<number>` | - | - | One point. |
| `mission.fleet.damage.far_lasers[][]` | `number` | - | - | A coordinate (m). |
| `mission.formations[]` | `object` | - | - | One formation, moving as one blob. |
| `mission.formations[].z` | `number` | required | - | Its centre's world z (m). |
| `mission.formations[].x` | `number` | `0` | - | Its centre's offset from the corridor road (m); used when there's no "wx". |
| `mission.formations[].wx` | `number` | - | - | Its centre's world x (m). |
| `mission.formations[].rx` | `number` | required | at least 0 | Half width (m). |
| `mission.formations[].rz` | `number` | required | at least 0 | Half depth (m). |
| `mission.formations[].count` | `int` | required | at least 0 | How many BETA (Laser-class come on top). |
| `mission.formations[].mix` | `object` | required | - | Share of each kind: {kind: fraction}; each kind gets int(count x share). |
| `mission.formations[].classes` | `object` | - | - | A mod's own BETA classes (data/beta_kinds.json "classes") in it. |
| `mission.formations[].classes.<class>` | `number` | - | 0 to 1 | That class's share of its BETA of the class it's based on. |
| `mission.formations[].lasers` | `int` | `0` | at least 0 | Laser-class in it (a Laser-class group keeps its ground, moves slowly). |
| `mission.formations[].laser_spread` | `number` | `70` | at least 0 | How far apart its Laser-class stand (m). |
| `mission.formations[].pack` | `number` | - | at least 0 | Body-to-body spacing (m): the small kinds stand in a tight block. |
| `mission.formations[].line` | `bool` | `false` | - | A line's wave: keeps its own ground (not spread out). |
| `mission.formations[].column` | `array<number>` | - | - | [x, z, length]: a stream rolling up on (x, z) instead of a blob, length m deep. |
| `mission.formations[].nest` | `int` | `-1` | - | The operation's nest it belongs to (woken with it). |
| `mission.formations[].asleep` | `bool` | `false` | - | Hidden and not simulated until a cue (or wake_r) wakes it. |
| `mission.formations[].wake_r` | `number` | - | at least 0 | Asleep: wakes, with its nest, when a pilot is this near its edge (m). |
| `mission.formations[].shown` | `bool` | `false` | - | Asleep but drawn where it stands. |
| `mission.formations[].lurk` | `bool` | `false` | - | Asleep and off every sensor until let out. |
| `mission.formations[].unreported` | `bool` | `false` | - | A Laser-class group nobody has reported yet. |
| `mission.formations[].hidden` | `bool` | `false` | - | On nobody's radar or map until found. |
| `mission.formations[].late` | `number` | `-1` | - | Laser-class brought in this many seconds into the kill (the wave director). |
| `mission.formations[].face` | `array<number>` | - | - | [dx, dz]: the way it will travel when not south (its Destroyer-class on that edge). |
| `mission.formations[].drift` | `number` | - | - | Its speed along z when it holds its ground (m/s). |
| `mission.formations[].heading` | `number` | - | - | Advance some other way than south (deg, 0 north, 90 west). |
| `mission.formations[].ashore` | `bool` | `false` | - | Comes out of the sea: walks on till it's on dry land. |
| `mission.formations[].dust` | `number` | `1` | at least 0 | Its dust bands (x; 0 none). |
| `mission.formations[].assault` | `bool` | `false` | - | Driven at the defence line instead of halting out of reach. |
| `mission.formations[].assault_speed` | `number` | `9` | at least 0 | The assault's speed (m/s). |
| `mission.formations[].assault_delay` | `number` | `0` | at least 0 | Seconds before the assault starts. |
| `mission.formations[].at` | `array<number>` or `string` | - | - | A sortie type's own formations only: its place (resolved by the compile into x/wx and z). |
| `mission.formations[].group` | `string` | `""` | - | Its group name: story cues wake / send a group. |
| `mission.formations[].roll` | `string` | - | - | A sortie type's own: the formation exists only when that sub-roll came up. |
| `mission.formations[].nest_slot` | `int` | `0` | at least 0 | A sortie type's own: kept only when the grade's nest has more groups than this. |
| `mission.formations[].mix.<kind>` | `number` | - | 0 to 1; one of `tank`, `warrior`, `grappler`, `destroyer` | That kind's share (0 to 1). |
| `mission.formations[].at[]` | `number` | - | - | A coordinate (m). |
| `mission.formations[].column[]` | `number` | - | - | x, z (m) or the length (m). |
| `mission.formations[].face[]` | `number` | - | - | One axis. |
| `mission.formations[]._<comment>` | `any` | - | - | A comment: not read. |
| `mission.forts[]` | `object` | - | - | One Fort-class. |
| `mission.forts[].x` | `number` | `0` | - | World x (m). |
| `mission.forts[].z` | `number` | `0` | - | World z (m). |
| `mission.forts[].yaw` | `number` | - | - | Facing (deg); default: facing the flight's start. |
| `mission.forts[].wake_r` | `number` | `0` | at least 0 | Asleep until a pilot is this close (m); 0: awake. |
| `mission.forts[].goal` | `array<number>` | - | - | [x, z]: it marches there on the story's "fort_go". |
| `mission.forts[].goal[]` | `number` | - | - | A coordinate (m). |
| `mission.forts[].hunt_r` | `number` | `450` | - | Marching: it turns on targets this near (m). |
| `mission.forts[].surf` | `number` | `0` | - | Starts under the sea this deep (m) until sent. |
| `mission.heavy_lasers[]` | `object` | - | - | One Heavy Laser-class. |
| `mission.heavy_lasers[].at` | `string` | - | - | A zone place name (or give x and z). |
| `mission.heavy_lasers[].x` | `number` | `0` | - | World x (m). |
| `mission.heavy_lasers[].z` | `number` | `0` | - | World z (m). |
| `mission.heavy_lasers[].yaw` | `number` | - | - | Facing (deg); default: facing the flight's start. |
| `mission.heavy_lasers[].first` | `number` | - | at least 0 | Seconds before its first charge; over 9000: held back until the story's "heavy_go". |
| `mission.heavy_ship.cool` | `number` | - | - | Seconds between its shots at ships. |
| `mission.heavy_ship.hits` | `int` | `1` | at least 1 | Hits a ship takes to sink. |
| `mission.heavy_ship.first` | `bool` | `false` | - | Ships are its first targets. |
| `mission.landing_craft.from` | `array<number>` | `[0, 12600]` | - | Where they set out (the fleet) [x, z]. |
| `mission.landing_craft.from[]` | `number` | - | - | A coordinate (m). |
| `mission.landing_craft.speed` | `number` | `9` | - | Their speed (m/s). |
| `mission.landing_craft.waves` | `object` | - | - | {wave: {beach, eta, hit}}. |
| `mission.landing_craft.waves.<wave>` | `object` | - | - | One wave of craft (the story cue [t, "craft_run", wave] sends it). |
| `mission.landing_craft.waves.<wave>.beach` | `array<array<number>>` | - | - | One beaching point per craft [[x, z], ...]. |
| `mission.landing_craft.waves.<wave>.beach[]` | `array<number>` | - | - | A point. |
| `mission.landing_craft.waves.<wave>.beach[][]` | `number` | - | - | A coordinate (m). |
| `mission.landing_craft.waves.<wave>.eta` | `number` | - | - | Seconds from the cue to grounding. |
| `mission.landing_craft.waves.<wave>.hit` | `array<int>` | - | - | Craft (indices) hit on the way in: they burn and their group never lands. |
| `mission.landing_craft.waves.<wave>.hit[]` | `int` | - | - | A craft index. |
| `mission.params[]` | `array<string>` | - | - | One row: [0] KEY, [1] text. |
| `mission.params[][]` | `string` | - | - | The key or the text. |
| `mission.reinforce.kind` | `string` | - | one of `orbital` | The reinforcement kind. |
| `mission.reinforce.own_lost` | `int` | `2` | at least 0 | How many of the player's own flight must be down. |
| `mission.reinforce.stages` | `array<string>` | `["beach", "deploy", "reload", "heavy", "push"]` | - | The sortie stages they may come in. |
| `mission.reinforce.stages[]` | `id` | - | - | A stage id. |
| `mission.resupply.convoy` | `object` | - | - | A supply convoy driving up to a frame behind the line. |
| `mission.resupply.convoy.ai_max_flight` | `int` | `0` | at least 0 | Most AI wingmen rearming at once (0: no limit). |
| `mission.resupply.convoy.ai_reach` | `number` | `2500.0` | at least 0 | AI wingmen further than this don't come to rearm (m). |
| `mission.resupply.convoy.allies` | `array<string>` | - | - | Allied groups escorting it. |
| `mission.resupply.convoy.allies_stop` | `bool` | `false` | - | The escorts stop with the trucks. |
| `mission.resupply.convoy.ambush` | `object` | - | - | BETA sprung on the trucks (rolled per sortie: odds by grade). |
| `mission.resupply.convoy.ambush.ahead` | `number` | `260.0` | at least 0 | How far ahead of the trucks it strikes (m). |
| `mission.resupply.convoy.ambush.at` | `number` | `0.4` | 0 to 1 | Share of the road driven when it's sprung (the roll rewrites it). |
| `mission.resupply.convoy.ambush.group` | `string` | - | - | The formation group that ambushes. |
| `mission.resupply.convoy.ambush.speed` | `number` | `17.0` | at least 0 | Its charge speed (m/s). |
| `mission.resupply.convoy.bays` | `int` | `2` | 1 to 4 | Rearming bays on the frame. |
| `mission.resupply.convoy.clear` | `number` | `0` | - | Ground cleared round the frame (m). |
| `mission.resupply.convoy.frame` | `string` or `array<number>` | - | - | Where the supply frame stands: A place: [x, z] in metres, or "`role:<path>`" (the zone's role table), a story point name, or a placeholder (@prev_exit ...). |
| `mission.resupply.convoy.later` | `bool` | `false` | - | The convoy comes later, not at the start. |
| `mission.resupply.convoy.other_wing` | `bool` | `false` | - | The other flight may rearm here too. |
| `mission.resupply.convoy.park` | `string` or `array` | - | - | Where the trucks park. |
| `mission.resupply.convoy.rigs` | `bool` | `false` | - | Rearming rigs instead of a frame. |
| `mission.resupply.convoy.route` | `string` or `array` | - | - | The road the trucks drive (places). |
| `mission.resupply.convoy.speed` | `number` | `14.0` | at least 0 | Convoy speed (m/s). |
| `mission.resupply.convoy.stock_k` | `number` | `1.0` | at least 0 | Multiplies what each truck carries. |
| `mission.resupply.convoy.trucks` | `array<string>` | `["frame", "ammo", "fuel"]` | - | The trucks in order (frame, rig, ammo, fuel). |
| `mission.resupply.convoy.trucks[]` | `string` | - | one of `frame`, `rig`, `ammo`, `fuel` | One truck. |
| `mission.resupply.convoy.yaw` | `string` or `number` | `0` | - | The frame's facing (deg) or a role giving it. |
| `mission.resupply.drop` | `object` | - | - | A supply drop fired by the guns (canisters on chutes). |
| `mission.resupply.drop._<comment>` | `any` | - | - | A comment: not read. |
| `mission.resupply.drop.battery` | `string` or `array<number>` | - | - | The guns that fire it: A place: [x, z] in metres, or "`role:<path>`" (the zone's role table), a story point name, or a placeholder (@prev_exit ...). |
| `mission.resupply.drop.chute_agl` | `number` | - | at least 0 | Height the chute opens (m). |
| `mission.resupply.drop.clear` | `string` | - | - | The group that must be dead before the drop is fired. |
| `mission.resupply.drop.delay` | `number` | `35.0` | at least 0 | Seconds from the call to the drop. |
| `mission.resupply.drop.fail` | `number` | `0.06` | 0 to 1 | Chance a canister's chute fails. |
| `mission.resupply.drop.max_hold` | `number` | `120.0` | at least 0 | Longest wait for that group (s). |
| `mission.resupply.drop.pack` | `string` | - | - | What the canisters carry. |
| `mission.resupply.drop.quiet` | `bool` | `false` | - | No radio calls for the drop. |
| `mission.resupply.drop.rounds` | `int` | `3` | at least 1 | Canisters fired. |
| `mission.resupply.drop.sigma` | `number` | `60.0` | at least 0 | Scatter of the canisters (m). |
| `mission.resupply.drop.team` | `object` | - | - | A ground team that collects the canisters. |
| `mission.resupply.drop.team.back` | `string` | `"st_sj_01_hold"` | - | Radio line when the team is back. |
| `mission.resupply.drop.team.call` | `string` | `"st_rs_01_team"` | - | Radio line when the team goes. |
| `mission.resupply.drop.torn` | `number` | `0.1` | 0 to 1 | Chance a chute tears. |
| `mission.resupply.drop.wild` | `number` | `0.18` | 0 to 1 | Chance a canister lands wide. |
| `mission.resupply.quiet` | `bool` | `false` | - | No supply radio calls. |
| `mission.resupply.request` | `object` | - | - | The flight may call for its own drop (same keys as drop). |
| `mission.resupply.request._<comment>` | `any` | - | - | A comment: not read. |
| `mission.resupply.request.battery` | `string` or `array<number>` | - | - | The guns that fire it. |
| `mission.resupply.request.chute_agl` | `number` | - | at least 0 | Height the chute opens (m). |
| `mission.resupply.request.cp_answer` | `bool` | - | - | CP answers the request on the radio. |
| `mission.resupply.request.delay` | `number` | `35.0` | at least 0 | Seconds from the call to the drop. |
| `mission.resupply.request.fail` | `number` | `0.06` | 0 to 1 | Chance a chute fails. |
| `mission.resupply.request.max` | `int` | `1` | at least 0 | Requests allowed a sortie. |
| `mission.resupply.request.min_t` | `number` | `0` | at least 0 | Seconds into the mission before a request is allowed. |
| `mission.resupply.request.pack` | `string` | - | - | What the canisters carry. |
| `mission.resupply.request.rounds` | `int` | `3` | at least 1 | Canisters fired. |
| `mission.resupply.request.sigma` | `number` | `60.0` | at least 0 | Scatter (m). |
| `mission.resupply.request.torn` | `number` | `0.1` | 0 to 1 | Chance a chute tears. |
| `mission.resupply.request.wild` | `number` | `0.18` | 0 to 1 | Chance a canister lands wide. |
| `mission.resupply.convoy.allies[]` | `string` | - | - | A group name. |
| `mission.resupply.convoy.frame[]` | `number` | - | - | A coordinate (m). |
| `mission.resupply.convoy.park[]` | `array<number>` or `string` | - | - | A place. |
| `mission.resupply.convoy.park[][]` | `number` | - | - | A coordinate (m). |
| `mission.resupply.convoy.route[]` | `array<number>` or `string` | - | - | A place on the road. |
| `mission.resupply.convoy.route[][]` | `number` | - | - | A coordinate (m). |
| `mission.resupply.drop.battery[]` | `number` | - | - | A coordinate (m). |
| `mission.resupply.request.battery[]` | `number` | - | - | A coordinate (m). |
| `mission.ride_home.x` | `number` | required | - | Home's world x (m). |
| `mission.ride_home.z` | `number` | required | - | Home's world z (m). |
| `mission.ride_home.name` | `string` | `"HOME"` | - | Home's name on the radio. |
| `mission.steps[]` | `string` | - | - | A phase's name. |
| `mission.weather.preset` | `string` | `"clear"` | one of `clear`, `overcast`, `rain`, `storm`, `dusk`, `dusk_rain`, `fog` | The preset; its own values fill the keys not given. |
| `mission.weather.rain` | `number` | `0` | 0 to 1 | Rain, 0 to 1. |
| `mission.weather.fog` | `number` | `0` | 0 to 1 | Valley fog, 0 to 1. |
| `mission.weather.sky` | `string` | `"clear"` | one of `clear`, `overcast`, `storm`, `dusk` | The sky and light (clear: the zone's own fair sky, if it has one). |
| `mission.weather.wind` | `number` | - | at least 0 | Wind speed (m/s); default per preset. |
| `mission.weather.wind_dir` | `number` | - | - | Where the wind comes from (deg, 0 = from the north); default from the zone. |
| `mission.weather.lightning` | `number` | `0` | at least 0 | Lightning strikes per about 12 s (storm 1). |
| `mission.weather.ash` | `number` | - | 0 to 1 | Ash and smoke haze everywhere, 0 to 1 (default: only thicker near the front line). |
| `mission.weather.shafts` | `number` | `1` | at least 0 | Light shafts through the cloud (strength; 0 none). Overcast and storm skies only. |
| `mission.weather.shafts_at` | `array<array<number>>` | - | - | Light shafts placed by hand: their feet [[x, z], ...] (m). |
| `mission.weather.shafts_at[]` | `array<number>` | - | - | One shaft's foot [x, z]. |
| `mission.weather.shafts_at[][]` | `number` | - | - | A coordinate (m). |
| `mission.weather.smoke` | `int` | `3` | 0 to 4 | War smoke columns on the horizon, 0 to 4. |
| `story.carrier_start.at` | `array<number>` | - | - | [x, z] the carrier (m). |
| `story.carrier_start.at[]` | `number` | - | - | A coordinate (m). |
| `story.carrier_start.deck` | `array<array>` | `[]` | - | [[t, cue...], ...]: story cues run at those clock times during the wait. |
| `story.carrier_start.deck[]` | `array` | - | - | [t, kind, args...] (as a beat cue, t from the mission start). |
| `story.carrier_start.escort` | `object` | - | - | Another wing's models on the free pads, launching with the flight. |
| `story.carrier_start.escort.livery` | `object` | - | - | Their livery. |
| `story.carrier_start.escort.to` | `array<number>` | - | - | [x, z] where they fly off to (m). |
| `story.carrier_start.escort.to[]` | `number` | - | - | A coordinate (m). |
| `story.carrier_start.feed` | `object` | - | - | The BEACH FEED on the cockpit screen: {title, shots}. |
| `story.carrier_start.feed.shots` | `array<object>` | - | - | Camera shots in turn. |
| `story.carrier_start.feed.shots[]` | `object` | - | - | One shot. |
| `story.carrier_start.feed.shots[].drift` | `any` | - | - | Camera drift. |
| `story.carrier_start.feed.shots[].eye` | `any` | - | - | The camera's position (place or [x, y, z]). |
| `story.carrier_start.feed.shots[].eye[]` | `int` | - | - | One element of eye (see that key). |
| `story.carrier_start.feed.shots[].follow` | `any` | - | - | What it follows. |
| `story.carrier_start.feed.shots[].fov` | `any` | - | - | Field of view (deg). |
| `story.carrier_start.feed.shots[].label` | `any` | - | - | Caption. |
| `story.carrier_start.feed.shots[].look` | `any` | - | - | Where it looks. |
| `story.carrier_start.feed.shots[].look[]` | `int` | - | - | One element of look (see that key). |
| `story.carrier_start.feed.title` | `string` | - | - | The feed's title. |
| `story.carrier_start.hangar` | `number` | `0` | at least 0 | Seconds the elevators wait before the first goes up. |
| `story.carrier_start.heading` | `number` | - | - | The carrier's heading (deg). |
| `story.carrier_start.hold` | `number` | `0` | at least 0 | Mission-clock seconds before anyone spools up (the wait on the pads). |
| `story.carrier_start.launch_side` | `string` | `"bow"` | - | Which end they launch off. |
| `story.carrier_start.mode` | `string` | `""` | one of ``, `free` | free: the player launches themself (dark cockpit, power up with I). |
| `story.carrier_start.model` | `string` | `"tsf_carrier"` | - | The carrier model (tsf_carrier10: the 10-lift one). |
| `story.carrier_start.second_first` | `bool` | `false` | - | The second flight goes up first. |
| `story.carrier_start.deck[][]` | `any` | - | - | One position of the cue: [0] clock time (s), [1] kind, [2] on: its arguments. |
| `story.carrier_start.deck[][][]` | `any` | - | - | An item of a list argument. |
| `story.ceiling_fall.c` | `array<number>` | - | - | [x, z] the point (m). |
| `story.ceiling_fall.c[]` | `number` | - | - | A coordinate (m). |
| `story.ceiling_fall.done_line` | `string` | - | - | Line when they're all dead (default st_rf_01_lasers_done). |
| `story.ceiling_fall.far` | `number` | - | - | Distance where it's highest (m). |
| `story.ceiling_fall.group` | `string` | - | - | The Laser-class group. |
| `story.ceiling_fall.low` | `number` | - | - | Lowest ceiling (m). |
| `story.ceiling_fall.near` | `number` | - | - | Distance where the ceiling is lowest (m). |
| `story.ceiling_fall.top` | `number` | - | - | Highest ceiling (m; default the ops ceiling). |
| `story.fleet.battleships` | `any` | - | - | Battleships (count or list). |
| `story.fleet.battleships[]` | `array<number>` | - | - | One element of battleships (see that key). |
| `story.fleet.battleships[][]` | `int` | - | - | One element of battleships (see that key). |
| `story.fleet.bombard` | `object` | - | - | Shore bombardment {at, ships, first 3, gap 9, stagger 1.4, tof 8, seed 46}. |
| `story.fleet.bombard.at` | `any` | - | - | Where the shells fall. |
| `story.fleet.bombard.at[]` | `array<number>` | - | - | One element of at (see that key). |
| `story.fleet.bombard.at[][]` | `int` | - | - | One element of at (see that key). |
| `story.fleet.bombard.first` | `any` | - | - | Seconds to the first salvo. |
| `story.fleet.bombard.gap` | `any` | - | - | Seconds between salvos. |
| `story.fleet.bombard.seed` | `any` | - | - | Random seed. |
| `story.fleet.bombard.ships` | `any` | - | - | Ships firing. |
| `story.fleet.bombard.ships[]` | `int` | - | - | One element of ships (see that key). |
| `story.fleet.bombard.stagger` | `any` | - | - | Seconds between ships. |
| `story.fleet.bombard.tof` | `any` | - | - | Shell flight time (s). |
| `story.fleet.carrier` | `array<number>` | - | - | [x, z, heading] the main carrier. |
| `story.fleet.carrier[]` | `number` | - | - | x, z (m), heading (deg). |
| `story.fleet.carrier_model` | `string` | - | - | Carrier model. |
| `story.fleet.carriers` | `any` | - | - | Carriers. |
| `story.fleet.carriers[]` | `array<any>` | - | - | One element of carriers (see that key). |
| `story.fleet.carriers[][]` | `bool` or `int` | - | - | One element of carriers (see that key). |
| `story.fleet.carriers_model` | `string` | - | - | Other carriers' model. |
| `story.fleet.damage` | `object` | - | - | Damage to the fleet {far_lasers, seed}. |
| `story.fleet.damage.far_lasers` | `any` | - | - | Far Laser-class hits on the fleet. |
| `story.fleet.damage.far_lasers[]` | `array<number>` | - | - | One element of far_lasers (see that key). |
| `story.fleet.damage.far_lasers[][]` | `int` | - | - | One element of far_lasers (see that key). |
| `story.fleet.damage.seed` | `int` | - | - | Random seed. |
| `story.fleet.escorts` | `any` | - | - | Escort ships. |
| `story.fleet.escorts[]` | `array<number>` | - | - | One element of escorts (see that key). |
| `story.fleet.escorts[][]` | `int` | - | - | One element of escorts (see that key). |
| `story.fleet.far_bombard` | `object` | - | - | Far bombardment {at, ships, first 6, gap 16, stagger 5, tof 10, seed 47}. |
| `story.fleet.far_bombard.at` | `any` | - | - | Where the shells fall. |
| `story.fleet.far_bombard.at[]` | `array<number>` | - | - | One element of at (see that key). |
| `story.fleet.far_bombard.at[][]` | `int` | - | - | One element of at (see that key). |
| `story.fleet.far_bombard.first` | `any` | - | - | Seconds to the first salvo. |
| `story.fleet.far_bombard.gap` | `any` | - | - | Seconds between salvos. |
| `story.fleet.far_bombard.seed` | `any` | - | - | Random seed. |
| `story.fleet.far_bombard.ships` | `any` | - | - | Ships firing. |
| `story.fleet.far_bombard.ships[]` | `int` | - | - | One element of ships (see that key). |
| `story.fleet.far_bombard.stagger` | `any` | - | - | Seconds between ships. |
| `story.fleet.far_bombard.tof` | `any` | - | - | Shell flight time (s). |
| `story.flight[]` | `object` | - | - | One pilot of the flight. |
| `story.flight[]._<comment>` | `any` | - | - | A comment: not read. |
| `story.flight[].blade` | `string` | `""` | - | Melee style ("last_resort"; default: story.flight_blade). |
| `story.flight[].class` | `string` | - | - | Pilot rank / class id (PilotRanks). |
| `story.flight[].cs` | `string` | required | - | Callsign: the id cues and lines use (ME = the player's). |
| `story.flight[].fate` | `string` | `"KILLED IN ACTION"` | - | How this pilot's on-screen death is written ("": as they are). |
| `story.flight[].flank` | `array<number>` | - | - | [x, y, z] jump-mode flank spot on the lead (m). |
| `story.flight[].flank[]` | `number` | - | - | A coordinate (m). |
| `story.flight[].hurt` | `bool` | `false` | - | A tough pilot still takes visible damage (default: story.flight_hurt). |
| `story.flight[].label` | `string` | `"0<slot>"` | - | Short label on the HUD. |
| `story.flight[].livery` | `string` or `object` or `int` | - | - | Paint: a name in story.liveries, a livery object, or an AI livery slot number. |
| `story.flight[].loadout` | `string` | - | - | A loadout id in data/loadouts.json. |
| `story.flight[].name` | `string` | - | - | Name on the roster (default: the callsign). |
| `story.flight[].offset` | `array<number>` | `[0, 0, 0]` | - | [x, y, z] formation slot on the lead (m; x right, z behind). |
| `story.flight[].offset[]` | `number` | - | - | A coordinate (m). |
| `story.flight[].park` | `array<number>` | `[0, 0]` | - | [x, z] parking spot on the apron (m, the apron's frame). |
| `story.flight[].park[]` | `number` | - | - | A coordinate (m). |
| `story.flight[].skill` | `object` | - | - | AI skill overrides on the VETERAN defaults (Wingman). |
| `story.flight[].skill.aim_turn` | `number` | `1` | at least 0 | Multiplier on aim turn speed. |
| `story.flight[].skill.blind` | `number` | `0` | at least 0 | Chance of not seeing a threat (0-1). |
| `story.flight[].skill.chaff_at` | `number` | `0.6` | at least 0 | Laser warning time before it drops chaff (s). |
| `story.flight[].skill.damp` | `number` | `1` | at least 0 | Multiplier on formation damping. |
| `story.flight[].skill.dash` | `number` | `1` | at least 0 | Multiplier on dash use. |
| `story.flight[].skill.drift` | `number` | `1` | at least 0 | Multiplier on formation drift. |
| `story.flight[].skill.fidget` | `number` | `1` | at least 0 | Multiplier on idle fidgeting. |
| `story.flight[].skill.fight_accel` | `number` | `1` | at least 0 | Multiplier on acceleration in a fight. |
| `story.flight[].skill.fire_cone` | `number` | `4` | at least 0 | Cone it will fire inside (degrees). |
| `story.flight[].skill.flank` | `number` | `0` | at least 0 | Tendency to flank (0-1). |
| `story.flight[].skill.freeze` | `number` | `0` | at least 0 | Chance per second of freezing near a Grappler-class. |
| `story.flight[].skill.guard` | `number` | `0` | at least 0 | Tendency to guard the player (0-1). |
| `story.flight[].skill.hd` | `number` | `0.7` | at least 0 | Hard dash use (0-1). |
| `story.flight[].skill.hesitate` | `number` | `0` | at least 0 | Chance per second of a 0.6-1.6 s stall. |
| `story.flight[].skill.jink` | `number` | `1` | at least 0 | Multiplier on jinking. |
| `story.flight[].skill.lead_err` | `number` | `0` | at least 0 | Error in leading a target (radians). |
| `story.flight[].skill.order_lag` | `number` | `0` | at least 0 | Delay before obeying an order (s). |
| `story.flight[].skill.poor_pick` | `number` | `0` | at least 0 | Chance (0-1) of a poor target pick. |
| `story.flight[].skill.qd_chain` | `number` | `1` | at least 0 | Multiplier on chained quick dashes. |
| `story.flight[].skill.qd_combat` | `number` | `0` | at least 0 | Quick-dash use in combat (0-1). |
| `story.flight[].skill.react` | `number` | `1` | at least 0 | Multiplier on the delay before firing. |
| `story.flight[].skill.reverse` | `number` | `0.6` | at least 0 | Chance of reversing out of danger (0-1). |
| `story.flight[].skill.shake` | `number` | `1` | at least 0 | Multiplier on shaken behaviour. |
| `story.flight[].skill.spread` | `number` | `0` | at least 0 | Extra shot spread (radians). |
| `story.flight[].skill.steer` | `number` | `1` | at least 0 | Multiplier on the pull back into formation. |
| `story.flight[].skill.wobble` | `number` | `1` | at least 0 | Multiplier on aim wobble. |
| `story.flight[].slot` | `int` | required | 1 to 8 | Roster slot (1-8). |
| `story.flight[].tough` | `bool` | `false` | - | Can't die before the story kills them (default: story.flight_tough). |
| `story.flight_flanks.<callsign>` | `array<number>` | - | - | [x, y, z] on the lead (m). |
| `story.flight_flanks.<callsign>[]` | `number` | - | - | A coordinate (m). |
| `story.flight_slots.<callsign>` | `array<number>` | - | - | [x, y, z] on the lead (m). |
| `story.flight_slots.<callsign>[]` | `number` | - | - | A coordinate (m). |
| `story.follow._<comment>` | `any` | - | - | A comment: not read. |
| `story.follow.after` | `number` | `3` | at least 0 | Seconds lagging before the first call (story_follow: 12). |
| `story.follow.back_r` | `number` | `260` | at least 0 | Within this of the flight counts as back (m; story_follow: 400). |
| `story.follow.closing` | `number` | - | - | Seconds closing in on the flight that reset the call count. |
| `story.follow.every` | `number` | `9` | at least 0 | Least seconds between calls (story_follow: 30). |
| `story.follow.far` | `object` | - | - | Far-out handling: a warning, then the slave override. |
| `story.follow.far.after` | `number` | `10` | at least 0 | Seconds far out (not heading in) before the override. |
| `story.follow.far.cap_r` | `number` | `10000` | at least 0 | Past this the override comes at once (m). |
| `story.follow.far.heading` | `number` | `35` | at least 0 | Closing speed (m/s) that counts as heading back in. |
| `story.follow.far.r` | `number` | `3500` | at least 0 | Past this distance counts as far (m). |
| `story.follow.far.wander_after` | `number` | `60` | at least 0 | Seconds wandering before the override. |
| `story.follow.far.wander_r` | `number` | `1800` | at least 0 | Past this counts as wandering (m). |
| `story.follow.far.warn` | `array<string>` | - | - | Warning line pool. |
| `story.follow.far.warn[]` | `string` | - | - | A line id. |
| `story.follow.far.warn_lead` | `number` | `8` | at least 0 | The warning goes this many seconds before the override. |
| `story.follow.forgive` | `number` | `45` | at least 0 | Seconds back in formation that forgive one call (story_follow: 60). |
| `story.follow.haf` | `bool` | `false` | - | A HAF beat: the reminder is the call to engage HAF. |
| `story.follow.r` | `number` | `450` | at least 0 | Distance from the flight that counts as lagging (m). |
| `story.follow.reset_after` | `number` | - | - | Seconds back in formation after which the call count resets. |
| `story.follow.ring_r` | `number` | - | - | The same in a ring beat (m). |
| `story.follow.say` | `array` | - | - | The calls in order (a string: said every time; a list: a pool). |
| `story.follow.say[]` | `string` or `array<string>` | - | - | A line id, or a pool of line ids. |
| `story.follow.say[][]` | `string` | - | - | A line id. |
| `story.follow.slave` | `object` | - | - | The slave override: the lead flies the player's machine back into formation. |
| `story.follow.slave.drill_max` | `number` | `90` | at least 0 | Most seconds in a drill beat. |
| `story.follow.slave.grace` | `number` | `15` | at least 0 | Seconds after an override before another can start. |
| `story.follow.slave.hold` | `number` | `1.5` | at least 0 | Seconds in formation before control is handed back. |
| `story.follow.slave.label` | `string` | `"HOTARU 01"` | - | Who the HUD shows as flying the player (SLAVE CONTROL). |
| `story.follow.slave.max` | `number` | `45` | at least 0 | Most seconds an override lasts. |
| `story.follow.slave.min` | `number` | `5` | at least 0 | Least seconds an override lasts. |
| `story.follow.slave.release` | `string` or `array<string>` | `""` | - | Line (or pool) said as control is handed back. |
| `story.follow.slave.release[]` | `string` | - | - | A line id. |
| `story.follow.slave.ride` | `array<string>` | `[]` | - | Pool: one line during each override. |
| `story.follow.slave.ride[]` | `string` | - | - | A line id. |
| `story.follow.slave.say` | `string` or `array<string>` | `""` | - | Line (or pool) said as the override starts. |
| `story.follow.slave.say[]` | `string` | - | - | A line id. |
| `story.follow.slave.tease` | `array<string>` | `[]` | - | Pool: the rookies' digs during an override. |
| `story.follow.slave.tease[]` | `string` | - | - | A line id. |
| `story.follow.slave.tease_n` | `int` | `1` | at least 0 | Tease lines per override. |
| `story.follow.who` | `string` | `"S1"` | - | Who makes the calls (and flies the override). A flight callsign (S1-S8, ME, KU, 01-03, C5-C8...: the story's flight[].cs). |
| `story.laser_far._<comment>` | `any` | - | - | A comment: not read. |
| `story.laser_far.earth_k` | `number` | `1` | at least 0 | Earth-curvature factor. |
| `story.laser_far.from` | `number` | `8000` | at least 0 | Distance past which the far rule applies (m). |
| `story.laser_far.min_elev_deg` | `number` | `0` | - | Least elevation a far Laser-class fires at (deg). |
| `story.laser_far.range` | `number` | - | at least 0 | Laser-class reach (m; default LaserNet.EFFECTIVE_RANGE). |
| `story.plan_labels.<place>` | `string` | - | - | The label shown for that place's waypoint. |
| `story.player_spot[]` | `number` | - | - | One element of player_spot (see that key). |
| `story.sortie_park.<slot>` | `array<number>` | - | - | [x, z] (m). |
| `story.sortie_park.<slot>[]` | `number` | - | - | A coordinate (m). |
| `story.success_endings[]` | `string` | - | - | An ending id. |
| `story.tsf_fight.agl` | `number` | - | - | Height (m). |
| `story.tsf_fight.at` | `any` | - | - | Where they are. |
| `story.tsf_fight.auto_engage` | `bool` | `true` | - | They engage on sight. |
| `story.tsf_fight.break` | `bool` | `true` | - | They scatter at half down or their leader down. |
| `story.tsf_fight.classes` | `array<string>` | - | - | Their skill classes. |
| `story.tsf_fight.classes[]` | `string` | - | - | A class (VETERAN...). |
| `story.tsf_fight.count` | `int` | - | - | How many. |
| `story.tsf_fight.engage_r` | `number` | - | - | Engage range (m). |
| `story.tsf_fight.escape_at_end` | `bool` | `false` | - | Survivors escape at the end. |
| `story.tsf_fight.face` | `any` | - | - | Facing. |
| `story.tsf_fight.flee` | `any` | - | - | Where they flee. |
| `story.tsf_fight.go_r` | `number` | - | - | Go radius (m). |
| `story.tsf_fight.off` | `any` | - | - | Offset. |
| `story.tsf_fight.parked` | `bool` | - | - | Parked at the start. |
| `story.tsf_fight.route` | `any` | - | - | Their route. |
| `story.tsf_fight.speed` | `number` | - | - | Their speed (m/s). |
| `story.tsf_fight.style` | `string` | - | - | Fight style. |

<a id="sorties-variant"></a>

### Operation hooks for a sortie type: `data/sorties/<type>/variant.json`

- **Path:** `data/sorties/<type>/variant.json`
- **Status:** content
- **Patchable:** yes
- **Multiplayer key:** yes
- **New files:** yes
- **Read by:** `scripts/custom_missions/variant.gd:_hold`, `scripts/custom_missions/variant.gd:_no_breach`, `scripts/custom_missions/variant.gd:apply`, `scripts/custom_missions/variant.gd:capabilities`, `scripts/custom_missions/variant.gd:hooks`, `scripts/custom_missions/variant.gd:landing`
- **Docs:** `tools/mission_kit/OPERATIONS.md#changes`

How a game operation (the MISSION BUILDER's changes to one of the game's missions) takes the scripted breach out and runs a timed or open-ended hold on this type, and where its ORBITAL DROP lands. A type without one uses its base type's, else the built-in defaults.

Notes:

- THE SEAWALL's is the only one in the game with a breach and a hold (the others hold only their landing zones); hold.end is a story beat (see missions-story).
- The hold's beats get one countdown carried from beat to beat; win_beat / lose_beat are where a custom mission's own win and loss go.
- Looked up for the type, then up its `data/sorties/<type>/sortie.json` base chain (5 levels); the first variant.json found is used whole.
- capabilities() also reads the type's definition and stage packs: breach is offered if a pack has a breach_force cue or this file has breach; endless and wave_* if it has a director; lasers / heavy_lasers / forts if they appear; a type whose job is killing Laser-class (lasers_dead / heavy_dead) can't drop them or take a clock.

Example:

```json
{
  "hold": {
    "min_s": 600,
    "max_s": 3600,
    "default_s": 900
  }
}
```

| Key | Type | Default | Range | Meaning |
|---|---|---|---|---|
| `_<comment>` | `any` | - | - | A comment: not read. |
| `breach` | `object` | - | - | How MISSION BUILDER's "no breach" change takes the wall's breach out. |
| `breach.beats` | `array<string>` | - | - | Beats skipped when there's no breach. |
| `breach.beats[]` | `string` | - | - | A beat id. |
| `breach.drop_brief` | `array<string>` | - | - | Briefing steps naming these words are dropped. |
| `breach.drop_brief[]` | `string` | - | - | A word or phrase. |
| `breach.steps` | `object` | - | - | Objective step renames: {old: new}. |
| `breach.steps.<step>` | `string` | - | - | The new step text. |
| `hold` | `object` or `bool` | - | - | The timed hold the builder can set (false: none). |
| `hold.beats` | `array<string>` | - | - | The hold's beats in order. |
| `hold.beats[]` | `string` | - | - | A beat id. |
| `hold.default_s` | `number` | `900.0` | at least 0 | Default hold length (s). |
| `hold.drop_cues` | `array<string>` | `[]` | - | Cue names dropped from the hold's beats. |
| `hold.drop_cues[]` | `string` | - | - | A cue name. |
| `hold.end` | `object` | - | - | A beat put at the hold's end (story beat language). |
| `hold.end.<key>` | `any` | - | - | Any story beat key (see missions-story). |
| `hold.evac_lead_s` | `number` | `30.0` | at least 0 | Seconds before the hold starts the evacuation is ordered. |
| `hold.evac_paced` | `bool` | `false` | - | The town's evacuation is timed to end with the hold. |
| `hold.evac_spare_s` | `number` | `75.0` | at least 0 | Seconds to spare at the end. |
| `hold.fact` | `object` | `{"en": "HOLD FOR {min} MINUTES"}` | - | The briefed fact ({min} = minutes). |
| `hold.fact.en` | `string` | - | - | In English. |
| `hold.fact.ja` | `string` | - | - | In Japanese. |
| `hold.max_s` | `number` | `3600.0` | at least 0 | Longest hold (s). |
| `hold.min_s` | `number` | `300.0` | at least 0 | Shortest hold (s). |
| `hold.needs_no_breach` | `bool` | `true` | - | The hold only with the breach taken out. |
| `hold.no_end_fact` | `object` | `{"en": "HOLD AS LONG AS YOU CAN"}` | - | The fact for an open-ended hold. |
| `hold.no_end_fact.en` | `string` | - | - | In English. |
| `hold.no_end_fact.ja` | `string` | - | - | In Japanese. |
| `hold.no_end_steps` | `object` | - | - | Step renames for an open-ended hold. |
| `hold.no_end_steps.<step>` | `string` | - | - | The new step text. |
| `hold.split` | `array<number>` | `[]` | - | Share of the hold per beat. |
| `hold.split[]` | `number` | - | at least 0 | A share. |
| `hold.start_cues` | `array` | `[]` | - | Cues added at the hold's start. |
| `hold.start_cues[]` | `array` | - | - | A story cue. |
| `hold.start_cues[][]` | `number` or `string` or `bool` | - | - | Its time, name or an argument. |
| `hold.steps` | `object` | - | - | Step renames for a timed hold: {old: new}. |
| `hold.steps.<step>` | `string` | - | - | The new step text. |
| `hold.then` | `string` | - | - | The beat after the hold (default: the last hold beat's next). |
| `hold.then_drop_lines` | `array<string>` | `[]` | - | Radio lines dropped after the hold. |
| `hold.then_drop_lines[]` | `string` | - | - | A line id. |
| `lose_beat` | `string` | `"rtb_abort"` | - | The beat a lost custom mission goes to. |
| `orbital` | `object` | - | - | The ORBITAL DROP start ("insertion": "orbital"): where the flight lands. Without it the type offers the drop only with a "start" unit placed. |
| `orbital.zones` | `object` | - | - | The landing zone on each map: {map id: {...}}. A map not listed doesn't offer the drop. |
| `orbital.zones.<zone>` | `object` | - | - | One map's landing zone; {} lands on the mission's own start. |
| `orbital.zones.<zone>.at` | `array<number>` | - | - | [x, z] of the landing zone. The flight lands line abreast on it, 60 m apart: keep it clear of buildings. |
| `orbital.zones.<zone>.face` | `array<number>` | - | - | [x, z] the flight looks at. Required with at. |
| `orbital.zones.<zone>.first` | `string` | - | - | The beat the story starts on. Left out: the first beat after the opening's waits (stage "start", pilot "wait"). |
| `orbital.zones.<zone>.min_t` | `number` | - | - | That beat runs at least this long (s), so its cues aren't cut short by a landing near its waypoint. |
| `win_beat` | `string` | `"@stage:rtb"` | - | The beat a won custom mission goes to. |
| `hold.end._<comment>` | `any` | - | - | A comment: not read. |
| `hold.end.alias` | `string` or `object` | - | - | Line swaps for this beat: a set name in story.beat_alias, or {line id: [ids]}. |
| `hold.end.allies_note` | `array` | - | - | Sortie: [group, place, label]: "`<label>` n.n KM OUT" as the objective note. |
| `hold.end.allies_note[]` | `string` or `array<number>` | - | - | The group, the place, the label. |
| `hold.end.allies_note[][]` | `int` | - | - | One element of allies_note (see that key). |
| `hold.end.awake` | `array<string>` | - | - | Groups awake when started here (their first wave). |
| `hold.end.awake[]` | `string` | - | - | A group name. |
| `hold.end.beta_speed` | `number` | - | at least 0 | BETA pace multiplier from this beat (default: story.beta_speed, else 1). |
| `hold.end.chase` | `object` | - | - | The lead keeps behind a group's columns. |
| `hold.end.chase.behind` | `number` | - | - | Metres behind its columns. |
| `hold.end.chase.clear` | `number` | - | - | Clearance off the group's end (m). |
| `hold.end.chase.group` | `string` | - | - | The group chased. |
| `hold.end.chase.round` | `string` | - | - | Go round that end of the group first (e.g. "west"). |
| `hold.end.chase.tail` | `number` | - | - | Distance off its tail (m). |
| `hold.end.cues` | `array<array>` | - | - | Timed actions: [time, kind, args...]; see the cue kinds. |
| `hold.end.cues[]` | `array` | - | one of `advance`, `advisory`, `air_raid`, `al_rounds`, `alarm`, `all_up`, `allow`, `ally_order`, `ally_rearm`, `ally_spawn`, `alt`, `army_loss`, `army_net`, `barrage`, `battery_watch`, `berserk`, `beta_speed`, `bombers`, `bombers_lost`, `breach_force`, `callouts`, `cat_lock`, `catapult`, `catch`, `chaff`, `chaos`, `charge_scale`, `civ_cars`, `convoy_call`, `convoy_pack`, `cover`, `craft_run`, `cut`, `deck_recover`, `depot`, `dist_call`, `dist_call_off`, `drift_squad`, `drop_queue`, `end`, `end_marked`, `end_sortie`, `evac_abandon`, `evac_alerts`, `evac_boarding_say`, `evac_breakdown`, `evac_bridge`, `evac_calm`, `evac_cam`, `evac_close`, `evac_follow`, `evac_last`, `evac_left_say`, `evac_net_last`, `evac_ships`, `evac_start`, `evac_trapped`, `evac_verdict`, `evac_verdict_bd`, `evac_verdict_last`, `evac_verdict_ships`, `evac_verdict_tr`, `evac_when`, `final_surge`, `fire_mission`, `fire_order`, `flank`, `fleet_aim`, `fleet_fire`, `fleet_forts`, `flightplan`, `form_lock`, `fort_go`, `fort_keep`, `frame_all`, `front_life`, `funeral`, `gallop_bring`, `goto`, `haf_allow`, `haf_deny`, `hangar`, `hangar_first`, `hangar_seq`, `hangar_walk`, `heavy_go`, `heavy_kill_rest`, `heavy_raise`, `hit`, `hold_fire`, `holo`, `hunt_done`, `hunt_done_check`, `hunt_end_call`, `hunt_phase`, `hunt_start`, `hunt_twist`, `interrupt`, `jam`, `jump_wreck`, `kill`, `laser_hold`, `laser_salvo`, `laser_tally`, `laser_tell`, `laser_wing`, `lasers_down`, `lasers_known`, `lead`, `lead_speed`, `leader`, `leak`, `line_guns`, `line_marks`, `mark`, `mark_end`, `mop_up`, `music`, `music_after`, `music_cut`, `music_out`, `music_swell`, `nest_support`, `objective`, `over`, `overrun`, `ow_hold`, `ow_mode`, `paint`, `park`, `perimeter`, `pfree`, `pilot`, `posts_off`, `pour`, `ppark`, `ppost`, `range`, `range_clear`, `raze`, `recall_call`, `reinforce`, `relief`, `rescue_hold`, `reveal`, `ring`, `rolled`, `rush`, `safe`, `safeties`, `say`, `say_exit`, `say_marked`, `say_once`, `sd_allow`, `settle`, `sfx`, `shake`, `shred`, `simbout`, `skill`, `sl_window`, `slots`, `spot`, `spot_road`, `story_radio`, `stream`, `strike_drop`, `struggle`, `supply_drop`, `supply_watch`, `the_end`, `thud`, `tsf_break`, `tsf_calloff`, `tsf_engage`, `tsf_more`, `tsf_runner`, `tube_seq`, `tube_sfx`, `unlurk`, `urgent`, `urgent_heard`, `urgent_once`, `wake`, `wall_breakable`, `weapons`, `winddown`, `wing_haf`, `zoom_show` | [0] time; [1] kind; see the cue kinds below. |
| `hold.end.cues[][].` | `string` | - | - | The key "" (empty): say_exit: the line when the beat before ended some other way. |
| `hold.end.cues[][].<callsign>` | `array<number>` | - | - | slots: [x, y, z] slot; perimeter: [deg, m] post; per-pilot values keyed by callsign. |
| `hold.end.cues[][].<callsign>[]` | `number` | - | - | A value. |
| `hold.end.cues[][].A` | `string` | - | - | say_marked: the line if ending A was marked. |
| `hold.end.cues[][].B` | `string` | - | - | say_marked: the line if ending B was marked. |
| `hold.end.cues[][].E` | `array<string>` | - | - | callouts: from the east. |
| `hold.end.cues[][].E[]` | `any` | - | - | An element. |
| `hold.end.cues[][].ME` | `array<number>` | - | - | perimeter: the player's post [deg, m]. |
| `hold.end.cues[][].N` | `array<string>` | - | - | callouts: lines for a contact from the north. |
| `hold.end.cues[][].N[]` | `any` | - | - | An element. |
| `hold.end.cues[][].S` | `array<string>` | - | - | callouts: from the south. |
| `hold.end.cues[][].S[]` | `any` | - | - | An element. |
| `hold.end.cues[][].W` | `array<string>` | - | - | callouts: from the west. |
| `hold.end.cues[][].W[]` | `any` | - | - | An element. |
| `hold.end.cues[][].abreast` | `any` | - | - | advance: the group comes on abreast. |
| `hold.end.cues[][].accel` | `number` | - | - | lead cue: as beats[].lead.accel. |
| `hold.end.cues[][].agl` | `number` | - | - | lead cue: as beats[].lead.agl. |
| `hold.end.cues[][].ahead` | `bool` | - | - | lead cue: as beats[].lead.ahead. |
| `hold.end.cues[][].approach` | `object` | - | - | lead cue: as beats[].lead.approach. |
| `hold.end.cues[][].approach.hold` | `any` | - | - | As beats[].lead.approach.hold. |
| `hold.end.cues[][].approach.k` | `number` | - | - | As beats[].lead.approach.k. |
| `hold.end.cues[][].approach.min` | `number` | - | - | As beats[].lead.approach.min. |
| `hold.end.cues[][].approach.r` | `number` | - | - | As beats[].lead.approach.r. |
| `hold.end.cues[][].approach.stay` | `bool` | - | - | As beats[].lead.approach.stay. |
| `hold.end.cues[][].at` | `string` or `array<number>` | - | - | army_loss: the place whose line sections are overrun. |
| `hold.end.cues[][].battery` | `any` | - | - | supply_drop: which battery fires. |
| `hold.end.cues[][].chute_agl` | `number` | - | - | supply_drop: the separation height (m). |
| `hold.end.cues[][].damp` | `number` | - | - | skill: as flight[].skill.damp. |
| `hold.end.cues[][].delay` | `number` | - | - | supply_drop: seconds before the guns fire. |
| `hold.end.cues[][].drift` | `number` | - | - | skill: as flight[].skill.drift. |
| `hold.end.cues[][].dry_at` | `any` | - | - | leak: where it runs dry. |
| `hold.end.cues[][].dry_r` | `number` | - | - | leak: within this of dry_at (m, default 700). |
| `hold.end.cues[][].fail` | `number` | - | - | supply_drop: chance a retro fails (default 0.06). |
| `hold.end.cues[][].fight_accel` | `number` | - | - | skill: as flight[].skill.fight_accel. |
| `hold.end.cues[][].fire_cone` | `number` | - | - | berserk: as flight[].skill.fire_cone. |
| `hold.end.cues[][].freeze` | `number` | - | - | skill / berserk: as flight[].skill.freeze. |
| `hold.end.cues[][].from` | `number` | - | - | leak: propellant % the tank drops to (default 35). |
| `hold.end.cues[][].gap` | `number` | - | - | stream: seconds between (default 3). |
| `hold.end.cues[][].group` | `string` | - | - | army_loss: the allies group that loses vehicles. |
| `hold.end.cues[][].guns` | `int` | - | - | army_loss: emplacements overrun. |
| `hold.end.cues[][].hesitate` | `number` | - | - | skill / berserk: as flight[].skill.hesitate. |
| `hold.end.cues[][].kills` | `string` | - | - | say_exit: the line when it ended on kills. |
| `hold.end.cues[][].locked` | `bool` | - | - | zoom_show: the view stays locked on. |
| `hold.end.cues[][].low` | `bool` | - | - | stream: the stream runs low. |
| `hold.end.cues[][].min_rate` | `number` | - | - | leak: least venting rate. |
| `hold.end.cues[][].min_t` | `number` | - | - | leak: least seconds to run dry. |
| `hold.end.cues[][].mode` | `string` | - | - | lead cue: as beats[].lead.mode. |
| `hold.end.cues[][].n` | `int` | - | - | army_loss: vehicles lost (default 99). |
| `hold.end.cues[][].order_lag` | `number` | - | - | skill: as flight[].skill.order_lag. |
| `hold.end.cues[][].pack` | `string` | - | - | supply_drop: the group drawn to the container. |
| `hold.end.cues[][].pick_up` | `bool` | - | - | lead cue: as beats[].lead.pick_up. |
| `hold.end.cues[][].r` | `number` | - | - | stream: spread (m, default 600); army_loss: radius round at (m, default 250). |
| `hold.end.cues[][].react` | `number` | - | - | skill / berserk: as flight[].skill.react. |
| `hold.end.cues[][].rounds` | `int` | - | - | supply_drop: missiles fired (default 3). |
| `hold.end.cues[][].sections` | `int` | - | - | army_loss: trench sections overrun. |
| `hold.end.cues[][].sigma` | `number` | - | - | supply_drop: aim error (m, default 60). |
| `hold.end.cues[][].speed` | `number` | - | - | lead cue: as beats[].lead.speed. |
| `hold.end.cues[][].spread` | `number` | - | - | skill / berserk: as flight[].skill.spread. |
| `hold.end.cues[][].steer` | `number` | - | - | skill: as flight[].skill.steer. |
| `hold.end.cues[][].t` | `string` | - | - | say_exit: the line when it ended on time. |
| `hold.end.cues[][].tie` | `string` | - | - | say_marked: the line on a tie. |
| `hold.end.cues[][].to` | `string` or `array<number>` | - | - | lead cue: as beats[].lead.to. |
| `hold.end.cues[][].torn` | `number` | - | - | supply_drop: chance of a weak retro (default 0.1). |
| `hold.end.cues[][].via` | `array` | - | - | lead cue: as beats[].lead.via. |
| `hold.end.cues[][].via[]` | `any` | - | - | An element. |
| `hold.end.cues[][].weave` | `array<number>` | - | - | advance: [deg, s(, phase)]: weaving. |
| `hold.end.cues[][].weave[]` | `any` | - | - | An element. |
| `hold.end.cues[][].wild` | `number` | - | - | supply_drop: chance of a far miss (default 0.18). |
| `hold.end.cues[][].x` | `number` | - | - | heavy_raise: x (m). |
| `hold.end.cues[][].z` | `number` | - | - | heavy_raise: z (m). |
| `hold.end.dead` | `array<string>` | - | - | Pilots already dead when started here. |
| `hold.end.dead[]` | `string` | - | - | A flight callsign (S1-S8, ME, KU, 01-03, C5-C8...: the story's flight[].cs). |
| `hold.end.decoys` | `array<string>` | - | - | Pilots the Laser-class aim at first (they draw fire). |
| `hold.end.decoys[]` | `string` | - | - | A flight callsign (S1-S8, ME, KU, 01-03, C5-C8...: the story's flight[].cs). |
| `hold.end.director` | `string` | `""` | - | Sortie: the wave director's pace id this beat (empty: no waves). |
| `hold.end.disembark` | `bool` | - | - | The pilot gets out on landing (default: pilot is "wait"). |
| `hold.end.drift_r` | `number` | - | at least 0 | This beat's drift radius (m; over story.drift.r). |
| `hold.end.drill` | `object` | - | - | A drill: waits, then reminder calls, until the player does it. |
| `hold.end.drill.after` | `number` | `20` | at least 0 | Seconds before the first reminder. |
| `hold.end.drill.done` | `object` | - | - | When the player's part counts as done. |
| `hold.end.drill.done.landed` | `number` | - | at least 0 | Down on the legs and stopped within this of the waypoint (m). |
| `hold.end.drill.every` | `number` | `7` | at least 0 | Seconds between reminders. |
| `hold.end.drill.move_on` | `number` | - | at least 0 | Seconds after which the flight moves on anyway. |
| `hold.end.drill.move_say` | `string` or `array<string>` | - | - | Line (or pool) said when it moves on. |
| `hold.end.drill.move_say[]` | `string` | - | - | A line id. |
| `hold.end.drill.say` | `array` | - | - | Reminder lines in order (a list item: a pool). |
| `hold.end.drill.say[]` | `string` or `array<string>` | - | - | A line id or a pool. |
| `hold.end.drill.slave` | `bool` | `true` | - | The slave override can end the drill. |
| `hold.end.ending` | `string` | `"S"` | - | Epilogue beat: the ending id it gives. |
| `hold.end.flightplan` | `bool` | - | - | Shows (true) or hides (false) the flight plan this beat, over story.flightplan. |
| `hold.end.follow` | `object` | - | - | This beat's own follow block, over the story's "follow". |
| `hold.end.follow._<comment>` | `any` | - | - | A comment: not read. |
| `hold.end.follow.after` | `number` | `3` | at least 0 | Seconds lagging before the first call (story_follow: 12). |
| `hold.end.follow.back_r` | `number` | `260` | at least 0 | Within this of the flight counts as back (m; story_follow: 400). |
| `hold.end.follow.closing` | `number` | - | - | Seconds closing in on the flight that reset the call count. |
| `hold.end.follow.every` | `number` | `9` | at least 0 | Least seconds between calls (story_follow: 30). |
| `hold.end.follow.far` | `object` | - | - | Far-out handling: a warning, then the slave override. |
| `hold.end.follow.far.after` | `number` | `10` | at least 0 | Seconds far out (not heading in) before the override. |
| `hold.end.follow.far.cap_r` | `number` | `10000` | at least 0 | Past this the override comes at once (m). |
| `hold.end.follow.far.heading` | `number` | `35` | at least 0 | Closing speed (m/s) that counts as heading back in. |
| `hold.end.follow.far.r` | `number` | `3500` | at least 0 | Past this distance counts as far (m). |
| `hold.end.follow.far.wander_after` | `number` | `60` | at least 0 | Seconds wandering before the override. |
| `hold.end.follow.far.wander_r` | `number` | `1800` | at least 0 | Past this counts as wandering (m). |
| `hold.end.follow.far.warn` | `array<string>` | - | - | Warning line pool. |
| `hold.end.follow.far.warn[]` | `string` | - | - | A line id. |
| `hold.end.follow.far.warn_lead` | `number` | `8` | at least 0 | The warning goes this many seconds before the override. |
| `hold.end.follow.forgive` | `number` | `45` | at least 0 | Seconds back in formation that forgive one call (story_follow: 60). |
| `hold.end.follow.haf` | `bool` | `false` | - | A HAF beat: the reminder is the call to engage HAF. |
| `hold.end.follow.r` | `number` | `450` | at least 0 | Distance from the flight that counts as lagging (m). |
| `hold.end.follow.reset_after` | `number` | - | - | Seconds back in formation after which the call count resets. |
| `hold.end.follow.ring_r` | `number` | - | - | The same in a ring beat (m). |
| `hold.end.follow.say` | `array` | - | - | The calls in order (a string: said every time; a list: a pool). |
| `hold.end.follow.say[]` | `string` or `array<string>` | - | - | A line id, or a pool of line ids. |
| `hold.end.follow.say[][]` | `string` | - | - | A line id. |
| `hold.end.follow.slave` | `object` | - | - | The slave override: the lead flies the player's machine back into formation. |
| `hold.end.follow.slave.drill_max` | `number` | `90` | at least 0 | Most seconds in a drill beat. |
| `hold.end.follow.slave.grace` | `number` | `15` | at least 0 | Seconds after an override before another can start. |
| `hold.end.follow.slave.hold` | `number` | `1.5` | at least 0 | Seconds in formation before control is handed back. |
| `hold.end.follow.slave.label` | `string` | `"HOTARU 01"` | - | Who the HUD shows as flying the player (SLAVE CONTROL). |
| `hold.end.follow.slave.max` | `number` | `45` | at least 0 | Most seconds an override lasts. |
| `hold.end.follow.slave.min` | `number` | `5` | at least 0 | Least seconds an override lasts. |
| `hold.end.follow.slave.release` | `string` or `array<string>` | `""` | - | Line (or pool) said as control is handed back. |
| `hold.end.follow.slave.release[]` | `string` | - | - | A line id. |
| `hold.end.follow.slave.ride` | `array<string>` | `[]` | - | Pool: one line during each override. |
| `hold.end.follow.slave.ride[]` | `string` | - | - | A line id. |
| `hold.end.follow.slave.say` | `string` or `array<string>` | `""` | - | Line (or pool) said as the override starts. |
| `hold.end.follow.slave.say[]` | `string` | - | - | A line id. |
| `hold.end.follow.slave.tease` | `array<string>` | `[]` | - | Pool: the rookies' digs during an override. |
| `hold.end.follow.slave.tease[]` | `string` | - | - | A line id. |
| `hold.end.follow.slave.tease_n` | `int` | `1` | at least 0 | Tease lines per override. |
| `hold.end.follow.who` | `string` | `"S1"` | - | Who makes the calls (and flies the override). A flight callsign (S1-S8, ME, KU, 01-03, C5-C8...: the story's flight[].cs). |
| `hold.end.fort_kills` | `int` | `0` | at least 0 | Sortie: Fort-class kills the objective counts. |
| `hold.end.from` | `array<string>` | - | - | Epilogue beat: dying in any of these beats runs this beat instead. |
| `hold.end.from[]` | `string` | - | - | A beat id. |
| `hold.end.ground` | `bool` or `string` | - | - | --beat start on the ground: true (flight on the apron too) or "here" (the player only). |
| `hold.end.hover` | `object` | - | - | {callsign: m}: those pilots fight this beat on their jump units, m over the ground. |
| `hold.end.hover.<callsign>` | `number` | - | - | Height (m). |
| `hold.end.hunt` | `bool` | `false` | - | Sortie: the first hunt beat (SEARCH AND DESTROY's clock starts). |
| `hold.end.id` | `string` | required | - | The beat's id (unique; next / goto / until targets name it). |
| `hold.end.key` | `string` | `""` | - | A short objective key under it (e.g. a count). |
| `hold.end.keys` | `string` or `object` | - | - | The big key banner: a string, or by mode {walk, jump, noe, haf, done, any, safe, armed, rifles, pintles, zoom, zoomed, g36, g120}. |
| `hold.end.keys.any` | `string` | - | - | Banner text when: Any other state. |
| `hold.end.keys.armed` | `string` | - | - | Banner text when: Weapons ARMED. |
| `hold.end.keys.done` | `string` | - | - | Banner text when: The drill done. |
| `hold.end.keys.g120` | `string` | - | - | Banner text when: Type 87 on 120 mm. |
| `hold.end.keys.g36` | `string` | - | - | Banner text when: Type 87 on 36 mm. |
| `hold.end.keys.haf` | `string` | - | - | Banner text when: In HAF. |
| `hold.end.keys.jump` | `string` | - | - | Banner text when: In jump mode. |
| `hold.end.keys.noe` | `string` | - | - | Banner text when: In NOE. |
| `hold.end.keys.pintles` | `string` | - | - | Banner text when: Shoulder cannons selected. |
| `hold.end.keys.rifles` | `string` | - | - | Banner text when: Rifles selected. |
| `hold.end.keys.safe` | `string` | - | - | Banner text when: Weapons SAFE. |
| `hold.end.keys.walk` | `string` | - | - | Banner text when: On the legs. |
| `hold.end.keys.zoom` | `string` | - | - | Banner text when: Zoom off. |
| `hold.end.keys.zoomed` | `string` | - | - | Banner text when: Zoom on. |
| `hold.end.keys_hide` | `number` | `-1` | - | Hide the banner this many s after the drill's done (-1: never). |
| `hold.end.kills_all` | `bool` | `false` | - | Sortie: every kill counts for the objective, not only its group. |
| `hold.end.land_wait` | `object` | - | - | Calls while the flight waits for the player to land. |
| `hold.end.land_wait._<comment>` | `any` | - | - | A comment: not read. |
| `hold.end.land_wait.after` | `number` | `4` | at least 0 | Seconds before the first call. |
| `hold.end.land_wait.cap` | `number` | - | at least 0 | Seconds into the beat after which it goes on regardless. |
| `hold.end.land_wait.every` | `number` | `8` | at least 0 | Seconds between calls. |
| `hold.end.land_wait.max` | `number` | `45` | at least 0 | Seconds after the rest are down before it goes on without the player. |
| `hold.end.land_wait.r` | `number` | `150` | at least 0 | Within this of the waypoint counts (m). |
| `hold.end.land_wait.say` | `array<string>` | - | - | The calls. |
| `hold.end.land_wait.say[]` | `string` | - | - | A line id. |
| `hold.end.lead` | `object` | - | - | The lead's order: how she flies this beat. |
| `hold.end.lead._<comment>` | `any` | - | - | A comment: not read. |
| `hold.end.lead.accel` | `number` | `0` | - | Acceleration (m/s^2; 0: the default). |
| `hold.end.lead.agl` | `number` | `12` | - | NOE height (m). |
| `hold.end.lead.ahead` | `bool` | `false` | - | Joined from off to the side: the next point ahead. |
| `hold.end.lead.approach` | `object` | - | - | Ease in near the point. |
| `hold.end.lead.approach.hold` | `any` | - | - | Hold at the point. |
| `hold.end.lead.approach.k` | `number` | `0.15` | - | Slow-down factor. |
| `hold.end.lead.approach.min` | `number` | `40` | - | Least speed (m/s). |
| `hold.end.lead.approach.r` | `number` | `300` | - | Ease in within this (m). |
| `hold.end.lead.approach.stay` | `bool` | `false` | - | Stay at the point after arriving. |
| `hold.end.lead.end` | `string` | `"orbit"` | one of `orbit`, `post`, `land`, `through` | plan: orbit / post / land / through (what she does at the end). |
| `hold.end.lead.give` | `object` | - | - | hold: give ground back toward a place. |
| `hold.end.lead.give.standoff` | `number` | `260` | - | Distance kept (m). |
| `hold.end.lead.give.to` | `string` | - | - | The place. |
| `hold.end.lead.intercept` | `bool` | `true` | - | A hold post: false keeps her on the post (no intercept). |
| `hold.end.lead.land` | `bool` | `false` | - | Lands at the end. |
| `hold.end.lead.mode` | `string` | `"hold"` | one of `route`, `climb`, `flee`, `fight`, `hold`, `ring`, `plan` | route / climb / flee: NOE to "to"; fight: jump mode on the spot; hold; ring: round a group; plan: the flight route system. |
| `hold.end.lead.no_retreat` | `bool` | `false` | - | Never falls back. |
| `hold.end.lead.pick_up` | `bool` | `false` | - | A long route joined wherever she is on it. |
| `hold.end.lead.ring_dir` | `array<number>` or `string` | - | - | ring: [x, z] side, or "back" (behind the group's columns). |
| `hold.end.lead.ring_dir[]` | `number` | - | - | A direction component. |
| `hold.end.lead.short_of` | `object` | - | - | Stop short of a pilot's position. |
| `hold.end.lead.short_of.left` | `number` | `3000` | - | Metres left. |
| `hold.end.lead.short_of.min` | `number` | `30` | - | Least m/s. |
| `hold.end.lead.short_of.while` | `string` | - | - | The pilot. A flight callsign (S1-S8, ME, KU, 01-03, C5-C8...: the story's flight[].cs). |
| `hold.end.lead.speed` | `number` | `90` | - | Cruise (m/s; plan 120). |
| `hold.end.lead.standoff` | `number` | `250` | - | ring: the ring's radius round the group (m; plan 0). |
| `hold.end.lead.stop` | `number` | `0` | - | Stops this short of the point (m). |
| `hold.end.lead.to` | `string` or `array<number>` | - | - | Where she goes. A place: [x, z] m, a story point name, a zone place name, "farm:x,z", "@waypoint" / "@front", or a sortie placeholder (role:..., @next...). |
| `hold.end.lead.to[]` | `number` | - | - | A coordinate (m). |
| `hold.end.lead.via` | `array` | `[]` | - | Places flown through first. |
| `hold.end.lead.via[]` | `string` or `array<number>` | - | - | A place. |
| `hold.end.lead.via[][]` | `number` | - | - | A coordinate (m). |
| `hold.end.leader` | `string` | - | - | Who leads when started here. |
| `hold.end.leak` | `array<string>` | - | - | Pilots already run dry when started here. |
| `hold.end.leak[]` | `string` | - | - | A flight callsign (S1-S8, ME, KU, 01-03, C5-C8...: the story's flight[].cs). |
| `hold.end.leash` | `bool` | `false` | - | The fall-in calls and override also act in a hold beat. |
| `hold.end.line_posts` | `bool` | `true` | - | The flight takes firing posts along the line in a hold. |
| `hold.end.listen` | `bool` | `false` | - | The drill counts only once its first line has been heard. |
| `hold.end.live` | `object` | - | - | Objective key counting down: the group's distance to the line and how far it's been thinned. |
| `hold.end.live.goal` | `number` | - | - | Thinning goal (%). |
| `hold.end.live.group` | `string` | - | - | The group. |
| `hold.end.live.line` | `string` | - | - | A line in story.lines. |
| `hold.end.lulls` | `object` | - | - | Banter in quiet moments: lines that go out when nothing's near. |
| `hold.end.lulls._<comment>` | `any` | - | - | A comment: not read. |
| `hold.end.lulls.after` | `number` | `4` | at least 0 | Quiet seconds before a lull line. |
| `hold.end.lulls.calm` | `number` | `450` | at least 0 | No BETA within this (m). |
| `hold.end.lulls.roll` | `number` | `0` | at least 0 | No formation rolling in within this, its contact call not yet out (m). |
| `hold.end.lulls.say` | `array<object>` | `[]` | - | The lull lines, in order. |
| `hold.end.lulls.say[]` | `object` | - | - | One lull exchange. |
| `hold.end.lulls.say[].after` | `number` | - | at least 0 | This exchange's own after (over the lulls block's). |
| `hold.end.lulls.say[].calm` | `number` | - | at least 0 | This exchange's own calm (over the lulls block's). |
| `hold.end.lulls.say[].from` | `number` | `0` | at least 0 | Least seconds into the beat. |
| `hold.end.lulls.say[].ids` | `array<string>` | required | - | The lines said in order. |
| `hold.end.lulls.say[].ids[]` | `string` | - | - | A line id. |
| `hold.end.lulls.say[].needs` | `string` | - | - | A condition that must be true: "`said:<line>`", "landed" or a when: condition. |
| `hold.end.lulls.say[].roll` | `number` | - | at least 0 | This exchange's own roll (m). |
| `hold.end.lulls.say[].short` | `array<string>` | - | - | The shorter version said when the whole wouldn't be out before the next story line. |
| `hold.end.lulls.say[].short[]` | `string` | - | - | A line id. |
| `hold.end.lulls.say[].soon` | `number` | - | at least 0 | This exchange's own soon (over the lulls block's). |
| `hold.end.lulls.say[].until` | `string` | - | - | Once this condition is true the exchange is skipped. |
| `hold.end.lulls.soon` | `number` | `6` | at least 0 | Least seconds into the beat. |
| `hold.end.marker` | `string` | - | one of `spot`, `near`, `route` | The waypoint marker's kind (default: inferred from until). |
| `hold.end.marker_goal` | `array<number>` | - | - | [m up(, x, z)]: the goal mark inside a near area. |
| `hold.end.marker_goal[]` | `number` | - | - | Height, then x, z (m). |
| `hold.end.marker_label` | `string` | - | - | The marker's label. |
| `hold.end.marker_r` | `number` | - | at least 0 | The marker's radius (m). |
| `hold.end.marker_say` | `string` or `array` | - | - | A line designating the marker: an id, or [id, s \| "cue"]. |
| `hold.end.marker_say[]` | `string` or `number` | - | - | The line id, then s or "cue". |
| `hold.end.max` | `number` | `120` | at least 0 | An epilogue beat's longest run before the story ends (s). |
| `hold.end.me_db` | `number` | `0` | - | Volume boost for the player's own lines this beat (dB). |
| `hold.end.me_duck` | `number` | `0` | - | Ducking under the player's lines this beat (dB). |
| `hold.end.merge` | `string` or `array<string>` | - | - | Sortie compile: tags whose merged cues go into this beat. |
| `hold.end.merge[]` | `string` | - | - | A tag. |
| `hold.end.nag` | `object` | - | - | A line repeated while the player hasn't done what the beat asks. |
| `hold.end.nag.agl` | `number` | `60` | at least 0 | "high": height over the ground (m). |
| `hold.end.nag.every` | `number` | `20` | at least 0 | Seconds between nags. |
| `hold.end.nag.if` | `string` | `""` | one of `grounded`, `far`, `high` | The condition (on the ground / far from the lead / too high). |
| `hold.end.nag.r` | `number` | `700` | at least 0 | "far": distance from the lead (m). |
| `hold.end.nag.say` | `string` | required | - | The line id. |
| `hold.end.near_c` | `array<number>` | - | - | [x, z] centre for a "near:" waypoint. |
| `hold.end.near_c[]` | `number` | - | - | A coordinate (m). |
| `hold.end.near_r` | `number` | - | at least 0 | Radius for a "near:" waypoint (m). |
| `hold.end.next` | `string` | `""` | - | The beat that follows when an until condition is met (empty: the story waits). |
| `hold.end.no_drift` | `bool` | `false` | - | No drift calls this beat. |
| `hold.end.no_follow` | `bool` | `false` | - | No fall-in calls or slave override this beat. |
| `hold.end.no_mark` | `bool` | `false` | - | No waypoint marker this beat. |
| `hold.end.note` | `string` | - | - | An objective note line. |
| `hold.end.objective` | `string` | - | - | The HUD objective text from this beat on. |
| `hold.end.pilot` | `string` | - | - | The --auto=story test pilot's mode this beat (tests only). |
| `hold.end.plan_label` | `string` | - | - | The waypoint's name on the HUD / tac map for this beat. |
| `hold.end.post_nudge` | `object` | - | - | Calls to take up the perimeter post. |
| `hold.end.post_nudge._<comment>` | `any` | - | - | A comment: not read. |
| `hold.end.post_nudge.after` | `number` | `5` | at least 0 | Seconds before the first call. |
| `hold.end.post_nudge.every` | `number` | `10` | at least 0 | Seconds between calls. |
| `hold.end.post_nudge.say` | `string` or `array<string>` | - | - | The call(s). |
| `hold.end.post_nudge.say[]` | `string` | - | - | A line id. |
| `hold.end.range` | `string` | `""` | - | The range group the test pilot shoots at. |
| `hold.end.reprieves` | `int` | `1` | at least 0 | With decoys: laser shots a decoy survives. |
| `hold.end.rescue` | `string` | `""` | - | A beat to go to when the player is downed (the rescue). |
| `hold.end.rescue_hold` | `bool` | `false` | - | Holds the rescue system from this beat on. |
| `hold.end.reveal` | `array<string>` | - | - | Sortie: Laser-class groups revealed on entering. |
| `hold.end.reveal[]` | `string` | - | - | A group. |
| `hold.end.show_km` | `bool` | `true` | - | Show the distance to the waypoint as the objective key (when no key or timer). |
| `hold.end.skill` | `object` | - | - | Skill overrides applied when started here (as the skill cue). |
| `hold.end.skill.damp` | `number` | - | at least 0 | As story.flight[].skill.damp. |
| `hold.end.skill.drift` | `number` | - | at least 0 | As story.flight[].skill.drift. |
| `hold.end.skill.fight_accel` | `number` | - | at least 0 | As story.flight[].skill.fight_accel. |
| `hold.end.skill.freeze` | `number` | - | at least 0 | As story.flight[].skill.freeze. |
| `hold.end.skill.hesitate` | `number` | - | at least 0 | As story.flight[].skill.hesitate. |
| `hold.end.skill.order_lag` | `number` | - | at least 0 | As story.flight[].skill.order_lag. |
| `hold.end.skill.react` | `number` | - | at least 0 | As story.flight[].skill.react. |
| `hold.end.skill.steer` | `number` | - | at least 0 | As story.flight[].skill.steer. |
| `hold.end.skip_lead` | `object` | - | - | A lead order used when the story is started at this beat. |
| `hold.end.skip_lead.accel` | `number` | `0` | - | Acceleration (m/s^2; 0: the default). |
| `hold.end.skip_lead.agl` | `number` | `12` | - | NOE height (m). |
| `hold.end.skip_lead.ahead` | `bool` | `false` | - | Joined from off to the side: the next point ahead. |
| `hold.end.skip_lead.approach` | `object` | - | - | Ease in near the point. |
| `hold.end.skip_lead.approach.hold` | `any` | - | - | Hold at the point. |
| `hold.end.skip_lead.approach.k` | `number` | `0.15` | - | Slow-down factor. |
| `hold.end.skip_lead.approach.min` | `number` | `40` | - | Least speed (m/s). |
| `hold.end.skip_lead.approach.r` | `number` | `300` | - | Ease in within this (m). |
| `hold.end.skip_lead.approach.stay` | `bool` | `false` | - | Stay at the point after arriving. |
| `hold.end.skip_lead.end` | `string` | `"orbit"` | one of `orbit`, `post`, `land`, `through` | plan: orbit / post / land / through (what she does at the end). |
| `hold.end.skip_lead.give` | `object` | - | - | hold: give ground back toward a place. |
| `hold.end.skip_lead.give.standoff` | `number` | `260` | - | Distance kept (m). |
| `hold.end.skip_lead.give.to` | `string` | - | - | The place. |
| `hold.end.skip_lead.intercept` | `bool` | `true` | - | A hold post: false keeps her on the post (no intercept). |
| `hold.end.skip_lead.land` | `bool` | `false` | - | Lands at the end. |
| `hold.end.skip_lead.mode` | `string` | `"hold"` | one of `route`, `climb`, `flee`, `fight`, `hold`, `ring`, `plan` | route / climb / flee: NOE to "to"; fight: jump mode on the spot; hold; ring: round a group; plan: the flight route system. |
| `hold.end.skip_lead.no_retreat` | `bool` | `false` | - | Never falls back. |
| `hold.end.skip_lead.pick_up` | `bool` | `false` | - | A long route joined wherever she is on it. |
| `hold.end.skip_lead.ring_dir` | `array<number>` or `string` | - | - | ring: [x, z] side, or "back" (behind the group's columns). |
| `hold.end.skip_lead.ring_dir[]` | `number` | - | - | A direction component. |
| `hold.end.skip_lead.short_of` | `object` | - | - | Stop short of a pilot's position. |
| `hold.end.skip_lead.short_of.left` | `number` | `3000` | - | Metres left. |
| `hold.end.skip_lead.short_of.min` | `number` | `30` | - | Least m/s. |
| `hold.end.skip_lead.short_of.while` | `string` | - | - | The pilot. A flight callsign (S1-S8, ME, KU, 01-03, C5-C8...: the story's flight[].cs). |
| `hold.end.skip_lead.speed` | `number` | `90` | - | Cruise (m/s; plan 120). |
| `hold.end.skip_lead.standoff` | `number` | `250` | - | ring: the ring's radius round the group (m; plan 0). |
| `hold.end.skip_lead.stop` | `number` | `0` | - | Stops this short of the point (m). |
| `hold.end.skip_lead.to` | `string` or `array<number>` | - | - | Where she goes. A place: [x, z] m, a story point name, a zone place name, "farm:x,z", "@waypoint" / "@front", or a sortie placeholder (role:..., @next...). |
| `hold.end.skip_lead.to[]` | `number` | - | - | A coordinate (m). |
| `hold.end.skip_lead.via` | `array` | `[]` | - | Places flown through first. |
| `hold.end.skip_lead.via[]` | `string` or `array<number>` | - | - | A place. |
| `hold.end.skip_lead.via[][]` | `number` | - | - | A coordinate (m). |
| `hold.end.stage` | `string` | - | - | Sortie compile: the stage this beat came from. |
| `hold.end.start` | `string` or `array<number>` | `"base"` | - | Where the flight is put when the story starts at this beat (--beat / debug scenes). |
| `hold.end.start[]` | `number` | - | - | A coordinate (m). |
| `hold.end.start_heading` | `string` or `array<number>` | - | - | Faced when started here (default: the start). |
| `hold.end.start_heading[]` | `number` | - | - | A coordinate (m). |
| `hold.end.stay_down` | `bool` | `false` | - | The player can't get up again this beat (downs don't kill). |
| `hold.end.story_radio` | `bool` | `false` | - | Only story lines on the radio this beat (barks muted). |
| `hold.end.stragglers` | `bool` | `false` | - | The last of the BETA keep coming on (host). |
| `hold.end.stray` | `object` | - | - | THE STRAY: the player too far from a pilot too long: Tank-class come for them and their jump units are wrecked. |
| `hold.end.stray.after` | `number` | `3` | at least 0 | Seconds out before the call. |
| `hold.end.stray.from` | `string` | - | - | Whose distance counts. A flight callsign (S1-S8, ME, KU, 01-03, C5-C8...: the story's flight[].cs). |
| `hold.end.stray.line` | `string` | - | - | The pilot's line after it. |
| `hold.end.stray.me` | `string` | - | - | The player's own line as it happens. |
| `hold.end.stray.r` | `number` | `350` | at least 0 | Distance that counts as straying (m). |
| `hold.end.tally` | `array<number>` | - | - | [before, of]: the objective counts kills from "before" up to "of". |
| `hold.end.tally[]` | `number` | - | - | A count. |
| `hold.end.tally_cleared` | `bool` | `false` | - | With until.cleared: the objective shows how many of the groups are down. |
| `hold.end.timer` | `number` | - | at least 0 | A countdown on the HUD (s); until "timer" moves on when it runs out. |
| `hold.end.timer_calls` | `object` | - | - | {seconds left: line}: lines at those marks of the timer. |
| `hold.end.timer_calls.<seconds>` | `string` | - | - | A line id. |
| `hold.end.until` | `object` | - | - | What ends the beat (any one condition met goes to "next", unless it names its own beat). |
| `hold.end.until.after_dead` | `array` | - | - | [callsign, s]: s seconds after that pilot died. |
| `hold.end.until.after_dead[]` | `any` | - | - | An element (see the key above). |
| `hold.end.until.airborne` | `any` | - | - | The player is in the air. |
| `hold.end.until.all_cues` | `bool` or `int` | - | - | Every cue (true) or this many must have fired first. |
| `hold.end.until.allies_at` | `array` | - | - | Sortie: [group, place, r]: one of them got there. |
| `hold.end.until.allies_at[]` | `any` | - | - | An element (see the key above). |
| `hold.end.until.allies_at[][]` | `int` | - | - | One element of allies_at (see that key). |
| `hold.end.until.allies_lost` | `array` | - | - | Sortie: [group, beat]: all of them dead: that beat. |
| `hold.end.until.allies_lost[]` | `any` | - | - | An element (see the key above). |
| `hold.end.until.alpha_gone` | `any` | - | - | Drift ambush: the alpha squad gone. |
| `hold.end.until.armed` | `any` | - | - | Both weapon groups ARMED. |
| `hold.end.until.arms_armed` | `any` | - | - | The hand guns ARMED. |
| `hold.end.until.arrive` | `number` | - | - | The lead within this of her point (m). |
| `hold.end.until.assisted` | `number` | - | - | m in jump mode with terrain assist. |
| `hold.end.until.boarded` | `number` | - | - | Everyone boarded, radio quiet s. |
| `hold.end.until.bombs_done` | `any` | - | - | Sortie: the bombing's done. |
| `hold.end.until.bout_ready` | `any` | - | - | The bout's machines on their start lines. |
| `hold.end.until.breach_to` | `string` | - | - | Evac: the wall breached: that beat. |
| `hold.end.until.breakdown_done` | `any` | - | - | Evac: the breakdown scene done. |
| `hold.end.until.card` | `number` | - | - | Controls card up s. |
| `hold.end.until.carpet_done` | `number` | - | - | Sortie: s since the carpet bombing. |
| `hold.end.until.cleared` | `array` | - | - | [group or [groups], fraction]: down to that fraction alive. |
| `hold.end.until.cleared[]` | `any` | - | - | An element (see the key above). |
| `hold.end.until.cleared[][]` | `string` | - | - | One element of cleared (see that key). |
| `hold.end.until.climbed` | `number` | - | - | Up on the units m over the ground. |
| `hold.end.until.convoy_done` | `any` | - | - | Resupply: the convoy packed / gone / lost. |
| `hold.end.until.convoy_lost` | `string` | - | - | Resupply: the convoy lost: that beat. |
| `hold.end.until.convoy_open` | `any` | - | - | Resupply: the frame is up. |
| `hold.end.until.convoy_out` | `any` | - | - | Evac: the convoy out. |
| `hold.end.until.convoy_rolling` | `any` | - | - | Evac: the convoy rolling. |
| `hold.end.until.cues` | `number` | - | - | Every cue fired, every line said, then this many s. |
| `hold.end.until.dodged` | `any` | - | - | An Alt dash / jink. |
| `hold.end.until.down` | `number` | - | - | On the legs s. |
| `hold.end.until.downed` | `string` | - | - | The player downed: go to this beat. |
| `hold.end.until.drop_landed` | `any` | - | - | Resupply: the last salvo down. |
| `hold.end.until.drop_lost` | `string` | - | - | Resupply: the drop lost: that beat. |
| `hold.end.until.drop_secured` | `int` | - | - | Resupply: n canisters opened. |
| `hold.end.until.drop_secured_new` | `int` | - | - | Resupply: n opened since the beat began. |
| `hold.end.until.evac_out` | `any` | - | - | Evac: everyone out. |
| `hold.end.until.evac_released` | `any` | - | - | Evac: released. |
| `hold.end.until.evac_t` | `number` | - | - | Evac: s since it began. |
| `hold.end.until.facing` | `array` | - | - | [group, deg]: in jump mode facing the group within deg. |
| `hold.end.until.facing[]` | `any` | - | - | An element (see the key above). |
| `hold.end.until.flight_down` | `number` | - | - | Landed at the waypoint, wing on its hardstands, radio quiet s. |
| `hold.end.until.flight_rearmed` | `any` | - | - | Resupply: the whole flight rearmed at the frames. |
| `hold.end.until.fob_lost` | `string` | - | - | Resupply: the FOB lost: that beat. |
| `hold.end.until.fort_down` | `any` | - | - | Sortie: every Fort-class sent marching is dead. |
| `hold.end.until.found` | `number` | - | - | Sortie: the Laser-class found by eye (m). |
| `hold.end.until.found_to` | `string` | - | - | Sortie: the beat finding them goes to. |
| `hold.end.until.gone` | `array` | - | - | [group, fraction, beat]: the group already down to that fraction: go to that beat. |
| `hold.end.until.gone[]` | `any` | - | - | An element (see the key above). |
| `hold.end.until.haf` | `any` | - | - | The player is in HAF. |
| `hold.end.until.hangar` | `any` | - | - | Sortie: the flight on its hangar plates. |
| `hold.end.until.he` | `array` | - | - | [group, n]: 120 mm HE fired and n targets down. |
| `hold.end.until.he[]` | `any` | - | - | An element (see the key above). |
| `hold.end.until.heavy_dead` | `any` | - | - | Sortie: every Heavy Laser-class dead (or [x, z]: those within 900 m). |
| `hold.end.until.heavy_dead[]` | `any` | - | - | An element (see the key above). |
| `hold.end.until.heavy_one` | `int` | - | - | Sortie: n raised Heavy Laser-class dead. |
| `hold.end.until.hopped` | `any` | - | - | A jump on the legs. |
| `hold.end.until.hover` | `number` | - | - | Held jump mode for s. |
| `hold.end.until.hunt_clear` | `any` | - | - | Hunt: every target cleared. |
| `hold.end.until.hunt_recall` | `any` | - | - | Hunt: recalled. |
| `hold.end.until.in_bays` | `number` | - | - | Walk-in done, radio quiet s. |
| `hold.end.until.in_drift` | `any` | - | - | Drift ambush: in the drift. |
| `hold.end.until.kills` | `int` | - | - | This many BETA killed since the beat began. |
| `hold.end.until.landed` | `number` | - | - | Standing on the legs, stopped, within m of the waypoint. |
| `hold.end.until.lasers_dead` | `string` | - | - | Every Laser-class of that group dead. |
| `hold.end.until.look` | `object` | - | - | {yaw, pitch}: turned / aimed that many degrees in all. |
| `hold.end.until.look.pitch` | `number` | - | at least 0 | Degrees of aim pitch. |
| `hold.end.until.look.yaw` | `number` | - | at least 0 | Degrees of hull turn. |
| `hold.end.until.low` | `number` | - | - | Out of HAF and under m over the ground. |
| `hold.end.until.min_t` | `number` | - | - | Nothing ends it before this many seconds. |
| `hold.end.until.near` | `number` | - | - | The player within this of the waypoint (m). |
| `hold.end.until.near_line` | `array` | - | - | [group(s), place, m(, beat)]: any of them within m of the place. |
| `hold.end.until.near_line[]` | `any` | - | - | An element (see the key above). |
| `hold.end.until.on_deck` | `any` | - | - | The carrier deck landing done. |
| `hold.end.until.package_lost` | `number` | - | - | Sortie: s after the bomber package was lost. |
| `hold.end.until.paint_over` | `any` | - | - | The paint exercise is over. |
| `hold.end.until.past_line` | `array` | - | - | [group(s), line, beat]: any of them past the line: that beat. |
| `hold.end.until.past_line[]` | `any` | - | - | An element (see the key above). |
| `hold.end.until.pintles` | `any` | - | - | Shoulder cannons selected. |
| `hold.end.until.pivoted` | `int` | - | - | n pivot burns. |
| `hold.end.until.posted` | `number` | - | - | The player on their post within this (m). |
| `hold.end.until.posted_after` | `number` | - | - | "posted" counts only after this many s. |
| `hold.end.until.r` | `number` | - | - | Radius for flight_down (m, default 30). |
| `hold.end.until.ran` | `number` | - | - | Skimmed s on Shift. |
| `hold.end.until.recalled` | `string` | - | - | Sortie: recalled: that beat. |
| `hold.end.until.relief` | `string` or `any` | - | - | Sortie: the relief done (a string: the beat when on station). |
| `hold.end.until.reloaded` | `any` | - | - | A magazine change. |
| `hold.end.until.requires_dead` | `array<string>` | - | - | Nothing ends it while any of these pilots is alive. |
| `hold.end.until.requires_dead[]` | `any` | - | - | An element (see the key above). |
| `hold.end.until.road_clear` | `any` | - | - | Evac: the road clear. |
| `hold.end.until.rolled_for` | `number` | - | - | Evac: rolled for s. |
| `hold.end.until.ships_out` | `any` | - | - | Evac: the ships out. |
| `hold.end.until.sim_over` | `any` | - | - | The sim bout is over. |
| `hold.end.until.slip` | `object` | - | - | Sortie: {p, at, to}: a chance roll to slip to a beat. |
| `hold.end.until.slip.at` | `number` | - | - | Seconds into the beat. |
| `hold.end.until.slip.p` | `number` | - | 0 to 1 | Chance it slips. |
| `hold.end.until.slip.to` | `string` | - | - | The beat it slips to. |
| `hold.end.until.slow` | `number` | - | - | Walked m with the steady walk. |
| `hold.end.until.squad_lost` | `string` | - | - | Drift ambush: the squad lost: that beat. |
| `hold.end.until.strike_drop` | `any` | - | - | Hunt: the strike's drop. |
| `hold.end.until.supply` | `object` | - | - | Sortie: {ok, low, ammo, prop}: beats by whether the flight is low on supply. |
| `hold.end.until.supply.ammo` | `number` | - | 0 to 1 | Low under this share of rounds. |
| `hold.end.until.supply.low` | `string` | - | - | Beat when low. |
| `hold.end.until.supply.ok` | `string` | - | - | Beat when supplied. |
| `hold.end.until.supply.prop` | `number` | - | 0 to 100 | Low under this propellant %. |
| `hold.end.until.t` | `number` | - | - | After this many seconds. |
| `hold.end.until.tagged` | `array` | - | - | [group, n]: n range targets down. |
| `hold.end.until.tagged[]` | `any` | - | - | An element (see the key above). |
| `hold.end.until.timer` | `any` | - | - | The beat's timer ran out. |
| `hold.end.until.town_empty` | `any` | - | - | Evac: the town empty. |
| `hold.end.until.trapped_done` | `any` | - | - | Evac: the trapped scene done. |
| `hold.end.until.tsf_breaking` | `any` | - | - | TSF fight: they break. |
| `hold.end.until.tsf_contact` | `any` | - | - | TSF fight: contact. |
| `hold.end.until.tsf_down` | `any` | - | - | TSF fight: all down. |
| `hold.end.until.tsf_escaped` | `any` | - | - | TSF fight: they escaped. |
| `hold.end.until.tsf_escaped_to` | `string` | - | - | TSF fight: the beat for tsf_escaped. |
| `hold.end.until.tsf_gone` | `any` | - | - | TSF fight: none left on the field. |
| `hold.end.until.tsf_gone_to` | `string` | - | - | TSF fight: the beat for tsf_gone. |
| `hold.end.until.tsf_left` | `any` | - | - | TSF fight: they left. |
| `hold.end.until.tsf_left_to` | `string` | - | - | TSF fight: the beat for tsf_left. |
| `hold.end.until.wall_lost` | `string` | - | - | Evac: the wall lost: that beat. |
| `hold.end.until.wall_lost_after` | `number` | - | - | Evac: wall_lost only after s. |
| `hold.end.until.winddown` | `any` | - | - | Sortie: the wind-down talk over and on deck. |
| `hold.end.until.window` | `array` | - | - | Sortie: [group, frac]: the artillery window open. |
| `hold.end.until.window[]` | `any` | - | - | An element (see the key above). |
| `hold.end.until.zoomed` | `number` | - | - | Zoom up s. |
| `hold.end.watch_post` | `bool` | `false` | - | Test pilot: stand on the perimeter post in a watch beat. |
| `hold.end.waypoint` | `string` or `array<number>` | `"lead"` | - | The HUD waypoint: a place, or lead / `group:<g>` / `mass:<g>` / `near:<spec>` / `alive:<g>` / `lasers:<g>` / `tracked:<g>` / fort:marching. |
| `hold.end.waypoint[]` | `number` | - | - | A coordinate (m). |
| `hold.end.cues[][]` | `any` | - | - | One position of a cue: [0] time (s), [1] kind, [2] on: the kind's arguments (numbers, names, points, lists or objects). |
| `hold.end.cues[][][]` | `any` | - | - | An item of a list argument: a point's coordinate, a name, a point [x, z], or (heavy_raise) one Heavy Laser-class. |
| `hold.end.cues[][][][]` | `number` | - | - | A coordinate (m). |
| `hold.end.cues[][][].x` | `number` | `0` | - | heavy_raise: its world x (m). |
| `hold.end.cues[][][].z` | `number` | `0` | - | heavy_raise: its world z (m). |
| `hold.end.cues[][][].first` | `number` | `2` | - | heavy_raise: seconds to its first charge. |
| `hold.end.cues[][][].fort` | `array<number>` | - | - | heavy_raise: [x, z] of a Fort-class guarding it (none: no guard). |
| `hold.end.cues[][][].fort[]` | `number` | - | - | A coordinate (m). |
| `hold.end.cues[][][].fort_wake` | `number` | `1200` | - | heavy_raise: the guard wakes when a pilot is this close (m; 0 awake). |
| `hold.end.cues[][][].wall` | `bool` | `false` | - | heavy_raise: this Heavy Laser-class goes for THE SEAWALL's wall before A-10s and ships. |
| `hold.end.cues[][][].rise` | `number` | `0` | - | heavy_raise: seconds it takes to come up out of the water (0: there at once). |
| `breach.steps.<chip>` | `string` | - | - | The new name of that step chip. |
| `hold.steps.<chip>` | `string` | - | - | New name of that chip. |
| `hold.no_end_steps.<chip>` | `string` | - | - | New name of that chip. |
| `hold.end.<beat_key>` | `any` | - | - | Any other story beat key (objective, key, pilot, cues, until...), as in the sortie's own beats. |

<a id="sorties-zone-roles"></a>

### Sortie role tables (per map): `data/sorties/zones/<zone>.json`

- **Path:** `data/sorties/zones/<zone>.json`
- **Status:** content
- **Patchable:** yes
- **Multiplayer key:** yes
- **New files:** yes
- **Read by:** `scripts/sortie_gen.gd:roles`, `scripts/sortie_gen.gd:_role`, `scripts/sortie_gen.gd:_nest_role`, `scripts/sortie_gen.gd:compile`, `scripts/sortie_gen.gd:needs_ok`, `scripts/sortie_gen.gd:_hunt_layout`, `scripts/other_wing.gd:compile_into`, `scripts/other_wing.gd:_dump_map`, `scripts/front_band.gd:ensure`, `scripts/landmarks.gd:_gather`, `scripts/mission_style.gd:_front`, `scripts/tac_map.gd:_read_zone`, `scripts/weather.gd:_zone_roles`

The places a sortie uses on one map, named by role: starts, the front line, push routes, nest sites, the way out, towns to evacuate, guns. Pieces point at them with "`role:<path>`"; a map without a table gets one derived from its role points.

Notes:

- Any place in the table can be named by a `role:<path>` placeholder (dots into objects, numbers into lists), so places no game piece uses are still readable.
- A zone's own `data/zones/<zone>.json` "roles" {"front.c": [x, z]} win over this table.
- extends_derived: true keeps the derived table (from the zone's start_*, front_*, `push_<route>_<n>`, laser_*, safe_*, extract_*, resupply_*, overwatch_* role points) and lays this one over it.
- snd / cull / strike are read only by a type with "hunt" (SEARCH AND DESTROY / THE CULL); no game type has one today.

Example:

```json
{
  "front": {
    "hold": [
      1200,
      -8400
    ]
  },
  "names": {
    "front_name": "THE RIVER LINE"
  }
}
```

| Key | Type | Default | Range | Meaning |
|---|---|---|---|---|
| `_<comment>` | `any` | - | - | A comment: not read. |
| `alias` | `object` | - | - | Radio line aliases on this zone: line id -> line id. |
| `alias.<name>` | `string` | - | - | The line said instead. |
| `battery` | `object` | - | - | The guns: name -> place (`role:battery.<name>`). |
| `battery._<comment>` | `any` | - | - | A comment: not read. |
| `battery.<name>` | `array<number>` | - | - | A place for `role:battery.<name>` (guns, rockets) placeholders. |
| `battery.<name>[]` | `number` | - | - | A coordinate (m). |
| `chaff_allowed` | `bool` | `false` | - | AL (chaff) rounds allowed here (the zone file's own key wins). |
| `city` | `object` | - | - | A city's places (role:city.*: INCURSION). |
| `city.c` | `array<number>` | - | - | A place for role:city.c placeholders. |
| `city.c[]` | `number` | - | - | A coordinate (m). |
| `city.crossing` | `array<number>` | - | - | A place for role:city.crossing placeholders. |
| `city.crossing[]` | `number` | - | - | A coordinate (m). |
| `city.gate` | `array<number>` | - | - | A place for role:city.gate placeholders. |
| `city.gate[]` | `number` | - | - | A coordinate (m). |
| `city.r` | `number` | - | at least 0 | The city's radius (m; role:city.r). |
| `city.south` | `array<number>` | - | - | A place for role:city.south placeholders. |
| `city.south[]` | `number` | - | - | A coordinate (m). |
| `city.streams` | `object` | - | - | Where the BETA stream in: name -> {at, from, name, name_ja}. |
| `city.streams.<stream>` | `object` | - | - | One stream. |
| `city.streams.<stream>.at` | `array<number>` | - | - | Where it enters. |
| `city.streams.<stream>.at[]` | `number` | - | - | A coordinate (m). |
| `city.streams.<stream>.from` | `array<number>` | - | - | Where it comes from. |
| `city.streams.<stream>.from[]` | `number` | - | - | A coordinate (m). |
| `city.streams.<stream>.name` | `string` | - | - | Not read by the game (a note / leftover). |
| `city.streams.<stream>.name_ja` | `string` | - | - | Not read by the game (a note / leftover). |
| `cull` | `object` | - | - | THE CULL's places (only a type with "hunt": {"mode": "cull"}; none today). |
| `cull._<comment>` | `any` | - | - | A comment: not read. |
| `cull.cutoffs` | `array<object>` | - | - | Cut-off places (as snd's). |
| `cull.cutoffs[]` | `object` | - | - | One place. |
| `cull.cutoffs[].at` | `array<number>` | - | - | Where the unit parks. |
| `cull.cutoffs[].at[]` | `number` | - | - | A coordinate (m). |
| `cull.cutoffs[].from` | `array<number>` | - | - | The way the group comes. |
| `cull.cutoffs[].from[]` | `number` | - | - | A coordinate (m). |
| `cull.cutoffs[].name` | `string` | - | - | Its name. |
| `cull.firebase` | `object` | - | - | The fire base the flight works from. |
| `cull.firebase.allies` | `array<object>` | - | - | Its garrison (allied groups placed round it). |
| `cull.firebase.allies[]` | `object` | - | - | One allied group (tanks, guns, aircraft...). |
| `cull.firebase.allies[].at` | `string` or `array<number>` | - | - | Where it stands: A place: [x, z] in metres, or "`role:<path>`" (the zone's role table), a story point name, or a placeholder (@prev_exit ...). |
| `cull.firebase.allies[].at[]` | `number` | - | - | A coordinate (m). |
| `cull.firebase.allies[].count` | `int` | `1` | at least 1 | How many units. |
| `cull.firebase.allies[].face` | `number` or `string` | `0` | - | Facing in degrees (0 = north; at a front that faces elsewhere the front's yaw is added). |
| `cull.firebase.allies[].formation` | `string` | - | one of `line`, `column`, `wedge` | How the units stand. |
| `cull.firebase.allies[].leash` | `number` | - | - | How far a walking machine may stray from its post (m). |
| `cull.firebase.allies[].name` | `string` | - | - | The group's name: cues give it orders by it. |
| `cull.firebase.allies[].offset` | `array<number>` | - | - | [x, z] offset in its facing frame (m). |
| `cull.firebase.allies[].offset[]` | `number` | - | - | Offset (m). |
| `cull.firebase.allies[].orders` | `string` | - | one of `hold`, `advance`, `retreat`, `fire_at`, `patrol` | Its first orders. |
| `cull.firebase.allies[].route` | `array` | - | - | Places it drives in column first, then forms up at "at". |
| `cull.firebase.allies[].route[]` | `string` or `array<number>` | - | - | A place: [x, z] in metres, or "`role:<path>`" (the zone's role table), a story point name, or a placeholder (@prev_exit ...). |
| `cull.firebase.allies[].route[][]` | `number` | - | - | A coordinate (m). |
| `cull.firebase.allies[].spacing` | `number` | - | at least 0 | Gap between units (m). |
| `cull.firebase.allies[].speed` | `number` | - | at least 0 | Top speed cap (m/s). |
| `cull.firebase.allies[].type` | `string` | required | - | Unit type, a key of data/allies.json (mbt, ifv, a10, bus ...). |
| `cull.firebase.allies[].wrecked` | `int` | - | at least 0 | The first n start as burning wrecks. |
| `cull.firebase.at` | `array<number>` | - | - | Its place. |
| `cull.firebase.at[]` | `number` | - | - | A coordinate (m). |
| `cull.firebase.face` | `number` | - | - | Its facing (deg). |
| `cull.firebase.name` | `string` | - | - | Its name. |
| `cull.firebase.name_ja` | `string` | - | - | Its name in Japanese. |
| `cull.firebase.pop` | `int` | - | at least 0 | People there. |
| `cull.firebase.r` | `number` | - | at least 0 | Its radius (m). |
| `cull.sectors` | `array<object>` | - | - | Sweep sectors. |
| `cull.sectors[]` | `object` | - | - | One sector. |
| `cull.sectors[].c` | `array<number>` | - | - | Its centre. |
| `cull.sectors[].c[]` | `number` | - | - | A coordinate (m). |
| `cull.sectors[].name` | `string` | - | - | Its name. |
| `cull.sectors[].r` | `int` | - | at least 0 | Its radius (m). |
| `cull.spots` | `array<object>` | - | - | Places a pack can stand. |
| `cull.spots[]` | `object` | - | - | One spot. |
| `cull.spots[].at` | `array<number>` | - | - | Its place. |
| `cull.spots[].at[]` | `number` | - | - | A coordinate (m). |
| `cull.spots[].high` | `bool` | `false` | - | A ridge bench or mesa top the Laser-class like. |
| `cull.spots[].id` | `string` | - | - | Its id. |
| `cull.spots[].jit` | `int` | - | at least 0 | Seeded wander (m). |
| `cull.spots[].lasers_only` | `bool` | `false` | - | Only Laser-class stand here. |
| `cull.spots[].name` | `string` | - | - | Its name. |
| `derived` | `bool` | - | - | Set on a derived table: generic_alias lines apply. |
| `evac` | `object` | - | - | The towns to evacuate: kind -> town (a piece's "town" picks one; role:town.*). |
| `evac.<town>` | `object` | - | - | One town. |
| `evac.<town>.army` | `array<object>` | - | - | Army positions in the town (`role:town.army.<n>.at` / .face). |
| `evac.<town>.army[]` | `object` | - | - | One position. |
| `evac.<town>.army[].at` | `array<number>` | - | - | Its place. |
| `evac.<town>.army[].at[]` | `number` | - | - | A coordinate (m). |
| `evac.<town>.army[].face` | `number` | - | - | Its facing (deg). |
| `evac.<town>.arrive` | `array<number>` | - | - | A place for role:town.arrive placeholders. |
| `evac.<town>.arrive[]` | `number` | - | - | A coordinate (m). |
| `evac.<town>.axes` | `object` | - | - | The ways the BETA come in: axis -> places ({`axis_<axis>`} names). |
| `evac.<town>.axes.<axis>` | `object` | - | - | One axis (main, flank, sea ...). |
| `evac.<town>.axes.<axis>.fire` | `array<number>` | - | - | A place for `role:town.axes.<axis>.fire` placeholders. |
| `evac.<town>.axes.<axis>.fire[]` | `number` | - | - | A coordinate (m). |
| `evac.<town>.axes.<axis>.from` | `array<number>` | - | - | A place for `role:town.axes.<axis>.from` placeholders. |
| `evac.<town>.axes.<axis>.from[]` | `number` | - | - | A coordinate (m). |
| `evac.<town>.axes.<axis>.front` | `array<number>` | - | - | [dx, dz] the axis faces. |
| `evac.<town>.axes.<axis>.front[]` | `number` | - | - | A coordinate (m). |
| `evac.<town>.axes.<axis>.name` | `string` | - | - | Its name ({`axis_<axis>`}). |
| `evac.<town>.axes.<axis>.name_ja` | `string` | - | - | Its name in Japanese. |
| `evac.<town>.axes.<axis>.near` | `array<number>` | - | - | A place for `role:town.axes.<axis>.near` placeholders. |
| `evac.<town>.axes.<axis>.near[]` | `number` | - | - | A coordinate (m). |
| `evac.<town>.axes.<axis>.post` | `array<number>` | - | - | A place for `role:town.axes.<axis>.post` placeholders. |
| `evac.<town>.axes.<axis>.post[]` | `number` | - | - | A coordinate (m). |
| `evac.<town>.axes.<axis>.side` | `string` | `"N"` | - | The side of town it comes from. |
| `evac.<town>.axes.<axis>.to` | `array<number>` | - | - | A place for `role:town.axes.<axis>.to` placeholders. |
| `evac.<town>.axes.<axis>.to[]` | `number` | - | - | A coordinate (m). |
| `evac.<town>.bay` | `array` | - | - | A place for role:town.bay placeholders. (a list of [x, z]). |
| `evac.<town>.bay[]` | `array<number>` | - | - | A point [x, z]. |
| `evac.<town>.bay[][]` | `number` | - | - | A coordinate (m). |
| `evac.<town>.breakdown` | `array<number>` | - | - | A place for role:town.breakdown placeholders. |
| `evac.<town>.breakdown[]` | `number` | - | - | A coordinate (m). |
| `evac.<town>.bridge` | `array<number>` | - | - | A place for role:town.bridge placeholders. |
| `evac.<town>.bridge[]` | `number` | - | - | A coordinate (m). |
| `evac.<town>.c` | `array<number>` | - | - | A place for role:town.c placeholders. |
| `evac.<town>.c[]` | `number` | - | - | A coordinate (m). |
| `evac.<town>.districts` | `array` | - | - | A place for role:town.districts placeholders. (a list of [x, z]). |
| `evac.<town>.districts[]` | `array<number>` | - | - | A point [x, z]. |
| `evac.<town>.districts[][]` | `number` | - | - | A coordinate (m). |
| `evac.<town>.exit` | `array<number>` | - | - | A place for role:town.exit placeholders. |
| `evac.<town>.exit[]` | `number` | - | - | A coordinate (m). |
| `evac.<town>.high` | `array<number>` | - | - | A place for role:town.high placeholders. |
| `evac.<town>.high[]` | `number` | - | - | A coordinate (m). |
| `evac.<town>.hold` | `array<number>` | - | - | A place for role:town.hold placeholders. |
| `evac.<town>.hold[]` | `number` | - | - | A coordinate (m). |
| `evac.<town>.lines` | `object` | - | - | The town's takes of generic lines: line id -> line id (aliases). |
| `evac.<town>.lines.<name>` | `string` | - | - | The line said instead. |
| `evac.<town>.lot` | `array<number>` | - | - | A place for role:town.lot placeholders. |
| `evac.<town>.lot[]` | `number` | - | - | A coordinate (m). |
| `evac.<town>.muster` | `array<number>` | - | - | A place for role:town.muster placeholders. |
| `evac.<town>.muster[]` | `number` | - | - | A coordinate (m). |
| `evac.<town>.name` | `string` | `"THE TOWN"` | - | Its name ({town_name}). |
| `evac.<town>.name_ja` | `string` | - | - | Its name in Japanese. |
| `evac.<town>.names` | `object` | - | - | Its {label} words over the type's evac_names. |
| `evac.<town>.names.<name>` | `string` | - | - | Text for {`<name>`}. |
| `evac.<town>.port` | `object` | - | - | The port (evacuation by sea). |
| `evac.<town>.port.berths` | `array` | - | - | Berths. |
| `evac.<town>.port.berths[]` | `array<number>` | - | - | A point [x, z]. |
| `evac.<town>.port.berths[][]` | `number` | - | - | A coordinate (m). |
| `evac.<town>.port.sail` | `array` | - | - | The ships' way out. |
| `evac.<town>.port.sail[]` | `array<number>` | - | - | A point [x, z]. |
| `evac.<town>.port.sail[][]` | `number` | - | - | A coordinate (m). |
| `evac.<town>.r` | `number` | - | at least 0 | Its radius (m; role:town.r). |
| `evac.<town>.routes` | `object` | - | - | The roads out: route -> points. |
| `evac.<town>.routes.<route>` | `array` | - | - | That road's points (main, alt ...). |
| `evac.<town>.routes.<route>[]` | `array<number>` | - | - | A point [x, z]. |
| `evac.<town>.routes.<route>[][]` | `number` | - | - | A coordinate (m). |
| `evac.<town>.strike` | `array` | - | - | A place for role:town.strike placeholders. (a list of [x, z]). |
| `evac.<town>.strike[]` | `array<number>` | - | - | A point [x, z]. |
| `evac.<town>.strike[][]` | `number` | - | - | A coordinate (m). |
| `evac.<town>.style` | `string` | - | - | Not read by the game (a note / leftover). |
| `evac.<town>.trapped` | `array<number>` | - | - | A place for role:town.trapped placeholders. |
| `evac.<town>.trapped[]` | `number` | - | - | A coordinate (m). |
| `evac.<town>.via` | `object` | - | - | Ways in from each start kind (`role:town.via.<kind>`). |
| `evac.<town>.via.<kind>` | `array` | - | - | Points (farp, pad, station). |
| `evac.<town>.via.<kind>[]` | `array<number>` | - | - | A point [x, z]. |
| `evac.<town>.via.<kind>[][]` | `number` | - | - | A coordinate (m). |
| `evac.<town>.wall` | `array<number>` | - | - | A place for role:town.wall placeholders. |
| `evac.<town>.wall[]` | `number` | - | - | A coordinate (m). |
| `evac_by` | `string` | `"road"` | one of `road`, `sea` | How this zone's evacuations go ("needs": "evac_road"). |
| `exit` | `object` | - | - | The way out. |
| `exit.divert_from` | `array<number>` | - | - | A place for role:exit.divert_from placeholders. |
| `exit.divert_from[]` | `number` | - | - | A coordinate (m). |
| `exit.extract` | `array<number>` | - | - | A place for role:exit.extract placeholders. |
| `exit.extract[]` | `number` | - | - | A coordinate (m). |
| `exit.extract_alt` | `array<number>` | - | - | A place for role:exit.extract_alt placeholders. |
| `exit.extract_alt[]` | `number` | - | - | A coordinate (m). |
| `exit.extract_alt_name` | `string` | - | - | Not read by the game (a note / leftover). |
| `exit.far` | `array<number>` | - | - | A place for role:exit.far placeholders. |
| `exit.far[]` | `number` | - | - | A coordinate (m). |
| `exit.far_name` | `string` | - | - | Not read by the game (a note / leftover). |
| `exit.safe_line` | `array<number>` | - | - | A place for role:exit.safe_line placeholders. |
| `exit.safe_line[]` | `number` | - | - | A coordinate (m). |
| `extends_derived` | `bool` | `false` | - | true: the table only adds to the one derived from the zone's role points; false: it is the whole table. |
| `front` | `object` | - | - | The front: its line and the places round it. |
| `front._<comment>` | `any` | - | - | A comment: not read. |
| `front.approach` | `array<number>` | - | - | A place for role:front.approach placeholders. |
| `front.approach[]` | `number` | - | - | A coordinate (m). |
| `front.assault` | `array<number>` | - | - | A place for role:front.assault placeholders. |
| `front.assault[]` | `number` | - | - | A coordinate (m). |
| `front.assault_far` | `array<number>` | - | - | A place for role:front.assault_far placeholders. |
| `front.assault_far[]` | `number` | - | - | A coordinate (m). |
| `front.c` | `array<number>` | - | - | A place for role:front.c placeholders. |
| `front.c[]` | `number` | - | - | A coordinate (m). |
| `front.cross` | `array<number>` | - | - | A place for role:front.cross placeholders. |
| `front.cross[]` | `number` | - | - | A coordinate (m). |
| `front.front_dir` | `array<number>` | - | - | [dx, dz] toward the enemy. |
| `front.front_dir[]` | `number` | - | - | A coordinate (m). |
| `front.hold` | `array<number>` | - | - | A place for role:front.hold placeholders. |
| `front.hold[]` | `number` | - | - | A coordinate (m). |
| `front.hold_watch` | `array<number>` | - | - | A place for role:front.hold_watch placeholders. |
| `front.hold_watch[]` | `number` | - | - | A coordinate (m). |
| `front.line` | `array` | - | - | The front line's points (also the briefing map, the background front, the weather's smoke). |
| `front.line[]` | `array<number>` | - | - | A point [x, z]. |
| `front.line[][]` | `number` | - | - | A coordinate (m). |
| `front.name` | `string` | - | - | Not read by the game (a note / leftover). |
| `front.name_ja` | `string` | - | - | Not read by the game (a note / leftover). |
| `front.positions` | `array<object>` | - | - | Defence positions on the line (role:front.positions). |
| `front.positions[]` | `object` | - | - | One position (as a defences position). |
| `front.positions[].at` | `array<number>` | - | - | Its place [x, z]. |
| `front.positions[].at[]` | `number` | - | - | A coordinate (m). |
| `front.positions[].front` | `array<number>` | - | - | [dx, dz] toward the enemy. |
| `front.positions[].front[]` | `number` | - | - | A coordinate (m). |
| `front.positions[].prefab` | `string` | - | - | Its kind. |
| `front.wide` | `object` | - | - | The wide line's parts (`role:front.wide.<side>`). |
| `front.wide._<comment>` | `any` | - | - | A comment: not read. |
| `front.wide.<side>` | `array` | - | - | A place for `role:front.wide.<side>` (all, left, right) placeholders. |
| `front.wide.<side>[]` | `array<number>` | - | - | A point [x, z]. |
| `front.wide.<side>[][]` | `number` | - | - | A coordinate (m). |
| `horde` | `array<object>` | - | - | THE HORDE's slices on this zone: their spread and the valley each fills. |
| `horde[]` | `object` | - | - | One slice. |
| `horde[].c` | `array<number>` | - | - | Its centre. |
| `horde[].c[]` | `number` | - | - | A coordinate (m). |
| `horde[].rx` | `number` | - | at least 0 | Half width (m). |
| `horde[].rz` | `number` | - | at least 0 | Half depth (m). |
| `horde_clusters` | `array` | - | - | THE HORDE's Laser-class clusters (role:nest.c0..c7). |
| `horde_clusters[]` | `array<number>` | - | - | A point [x, z]. |
| `horde_clusters[][]` | `number` | - | - | A coordinate (m). |
| `names` | `object` | - | - | {label} names for this zone (front_name, post_name, route_valley ...). |
| `names.<name>` | `string` | - | - | Text for {`<name>`}. |
| `nest` | `object` | - | - | Not read by the game (a note / leftover). |
| `nest.<name>` | `array<number>` | - | - | Not read by the game (a note / leftover). |
| `nest.<name>[]` | `number` | - | - | Not read by the game (a note / leftover). |
| `nest_sites` | `array<object>` | - | - | Where the nest can be (the nest_site sub-roll picks one; role:nest.*). |
| `nest_sites[]` | `object` | - | - | One site. |
| `nest_sites[].c` | `array<number>` | - | - | Its centre (role:nest.c). |
| `nest_sites[].c[]` | `number` | - | - | A coordinate (m). |
| `nest_sites[].groups` | `array` | - | - | Its Laser-class groups' places (role:nest.g0..). |
| `nest_sites[].groups[]` | `array<number>` | - | - | A point [x, z]. |
| `nest_sites[].groups[][]` | `number` | - | - | A coordinate (m). |
| `nest_sites[].id` | `string` | - | - | Its id. |
| `nest_sites[].name` | `string` | - | - | Its name ({straggler_name} for the next site). |
| `nest_sites[].reserve` | `array<number>` | - | - | S's reserve group (role:nest.reserve; default 650 m behind). |
| `nest_sites[].reserve[]` | `number` | - | - | A coordinate (m). |
| `nest_sites[].search` | `array<number>` | - | - | Where a search starts (role:nest.search). |
| `nest_sites[].search[]` | `number` | - | - | A coordinate (m). |
| `nest_sites[].straggler` | `array<number>` | - | - | The straggler's place (role:nest.straggler). |
| `nest_sites[].straggler[]` | `number` | - | - | A coordinate (m). |
| `push` | `object` | - | - | The push routes: route -> points (`role:push.<route>.<n>`). |
| `push.<route>` | `array` | - | - | That route's points (valley, east, west). |
| `push.<route>[]` | `array<number>` | - | - | A point [x, z]. |
| `push.<route>[][]` | `number` | - | - | A coordinate (m). |
| `push_waves` | `object` | - | - | Where the push's crossing waves stand, per route (`role:push_waves.<route>.<n>`). |
| `push_waves.<route>` | `array` | - | - | That route's wave places. |
| `push_waves.<route>[]` | `array<number>` | - | - | A point [x, z]. |
| `push_waves.<route>[][]` | `number` | - | - | A coordinate (m). |
| `rtb` | `object` | - | - | The way home from the front per start (home itself not in it). |
| `rtb.<start>` | `array` | - | - | `role:rtb.<start>` (back), .out (reversed), .first (first point out). |
| `rtb.<start>[]` | `array<number>` | - | - | A point [x, z]. |
| `rtb.<start>[][]` | `number` | - | - | A coordinate (m). |
| `search_sector` | `object` | - | - | The area the nest is searched in. |
| `search_sector.c` | `array<number>` | - | - | Its centre. |
| `search_sector.c[]` | `number` | - | - | A coordinate (m). |
| `search_sector.r` | `number` | `2500.0` | at least 0 | Its radius (m). |
| `snd` | `object` | - | - | SEARCH AND DESTROY's places (only a type with "hunt" reads it; none does today). |
| `snd._<comment>` | `any` | - | - | A comment: not read. |
| `snd.breaches` | `array<object>` | - | - | Where the line broke (3+). |
| `snd.breaches[]` | `object` | - | - | One breach. |
| `snd.breaches[].at` | `array<number>` | - | - | On the line where it broke. |
| `snd.breaches[].at[]` | `number` | - | - | A coordinate (m). |
| `snd.breaches[].id` | `string` | - | - | Its id. |
| `snd.breaches[].name` | `string` | - | - | Its briefing label. |
| `snd.breaches[].spawn` | `array` | - | - | 1-3 areas behind the line where the leaked groups start. |
| `snd.breaches[].spawn[]` | `array<number>` | - | - | A point [x, z]. |
| `snd.breaches[].spawn[][]` | `number` | - | - | A coordinate (m). |
| `snd.cutoffs` | `array<object>` | - | - | Where an army unit can be cut off (the cutoff twist). |
| `snd.cutoffs[]` | `object` | - | - | One place. |
| `snd.cutoffs[].at` | `array<number>` | - | - | Where the unit parks. |
| `snd.cutoffs[].at[]` | `number` | - | - | A coordinate (m). |
| `snd.cutoffs[].from` | `array<number>` | - | - | The way the group comes. |
| `snd.cutoffs[].from[]` | `number` | - | - | A coordinate (m). |
| `snd.cutoffs[].name` | `string` | - | - | Its name ({cutoff_name}). |
| `snd.cutoffs[].name_ja` | `string` | - | - | Its name in Japanese. |
| `snd.roads` | `array<object>` | - | - | Evacuation roads (the convoy twist). |
| `snd.roads[]` | `object` | - | - | One road. |
| `snd.roads[].id` | `string` | - | - | Its id. |
| `snd.roads[].name` | `string` | - | - | Its name ({road_name}). |
| `snd.roads[].name_ja` | `string` | - | - | Its name in Japanese. |
| `snd.roads[].pts` | `array` | - | - | The road from the front town to the rear. |
| `snd.roads[].pts[]` | `array<number>` | - | - | A point [x, z]. |
| `snd.roads[].pts[][]` | `number` | - | - | A coordinate (m). |
| `snd.roads[].threat` | `array<number>` | - | - | The side the attacking group comes from. |
| `snd.roads[].threat[]` | `number` | - | - | A coordinate (m). |
| `snd.sectors` | `array<object>` | - | - | Search sectors over the rear (3-5). |
| `snd.sectors[]` | `object` | - | - | One sector. |
| `snd.sectors[].c` | `array<number>` | - | - | Its centre. |
| `snd.sectors[].c[]` | `number` | - | - | A coordinate (m). |
| `snd.sectors[].name` | `string` | - | - | Its name. |
| `snd.sectors[].r` | `int` | - | at least 0 | Its radius (m). |
| `snd.targets` | `array<object>` | - | - | What the groups walk to (5+). |
| `snd.targets[]` | `object` | - | - | One target. |
| `snd.targets[].at` | `array<number>` | - | - | Its place. |
| `snd.targets[].at[]` | `number` | - | - | A coordinate (m). |
| `snd.targets[].id` | `string` | - | - | Its id. |
| `snd.targets[].kind` | `string` | - | one of `town`, `road`, `depot`, `guns`, `farp`, `post` | What it is. |
| `snd.targets[].name` | `string` | - | - | Its name. |
| `snd.targets[].name_ja` | `string` | - | - | Its name in Japanese. |
| `snd.targets[].pop` | `int` | - | at least 0 | People there (the casualty count). |
| `snd.targets[].r` | `int` | - | at least 0 | Within 0.8 r a group is there (m). |
| `start` | `object` | - | - | Where the flight starts: start pick (pad, farp, post ...) -> place. |
| `start.<start>` | `object` | - | - | One start (role:start.this when picked). |
| `start.<start>.ground` | `bool` | - | - | Starts on the ground. |
| `start.<start>.home` | `string` | - | - | What it calls home (pad, farp, post). |
| `start.<start>.name` | `string` | - | - | Its name (the other flight's start_name). |
| `start.<start>.name_ja` | `string` | - | - | Its name in Japanese. |
| `start.<start>.x` | `number` | required | - | East (m). |
| `start.<start>.yaw` | `number` | `0.0` | - | Facing (deg). |
| `start.<start>.z` | `number` | required | - | South (m). |
| `strike` | `object` | - | - | THE STRIKE's places (knobs "strike"; no game type today). |
| `strike._<comment>` | `any` | - | - | A comment: not read. |
| `strike.drops` | `array<object>` | - | - | Drop points. |
| `strike.drops[]` | `object` | - | - | One drop point. |
| `strike.drops[].at` | `array<number>` | - | - | Its place. |
| `strike.drops[].at[]` | `number` | - | - | A coordinate (m). |
| `strike.drops[].name` | `string` | - | - | Its name. |
| `strike.horde` | `array<number>` | - | - | The horde's ground (kept clear of the packs). |
| `strike.horde[]` | `number` | - | - | A coordinate (m). |
| `zone` | `id` | - | - | The zone id (`data/zones/<zone>.json`). |
| `open` | `object` | - | - | Where the flight starts on the empty map of this zone (`data/missions/open_<zone>.json`). |
| `open.start` | `array<number>` | - | - | The start [x, z] (m). |
| `open.start[]` | `number` | - | - | A coordinate (m). |
| `open.heading` | `array<number>` | - | - | The point the flight faces [x, z] (m). |
| `open.heading[]` | `number` | - | - | A coordinate (m). |
| `open.name` | `string` | - | - | The start's name, under the objective. |
| `open.map` | `string` | - | - | The map's name, as the objective. |

<a id="zones-zone"></a>

### Maps (zones): `data/zones/<id>.json`

- **Path:** `data/zones/<id>.json`
- **Also:** `data/zones/<id>_v<n>.json`
- **Status:** content
- **Patchable:** yes
- **Multiplayer key:** yes
- **New files:** yes
- **Read by:** `scripts/terrain.gd:set_zone`, `scripts/briefing.gd:_read_zone`, `scripts/sortie_gen.gd:_json`, `scripts/resupply.gd:_zone`, `scripts/flight_two.gd:launch`, `scripts/custom_missions/operations.gd`, `scripts/custom_missions/variant.gd`, `scripts/zone_props.gd:build_a`, `scripts/landmarks.gd:_on`, `scripts/tac_map.gd:_read_zone`, `scripts/hive_site.gd:attach`, `scripts/hive_tunnels.gd:attach`, `scripts/seawall_site.gd:attach`
- **Docs:** `docs/zone_builder.md`, `docs/terrain_versions.md`

One map (a 32 km square zone): its baked height and ground maps, sea, sky and colours, named places (waypoints), and the features the game builds on it: towns, cities, roads, the sea wall, the Hive. A mission picks it with "zone": "`<id>`". A `_v<n>` file is an overlay for terrain version n: its keys replace the zone's (waypoints merge by name).

Notes:

- Overlay: the newest `data/zones/<id>_v<n>.json` with n from the terrain version down to 2 is laid over the zone; its keys replace the zone's whole, except "waypoints" (merged by name) and "_doc", "relief", "version" (skipped). A mod may add a _v file.
- Waypoints come from three places, the later winning on the same name: `<id>_points.json`, the zone's own "waypoints", the overlay's. Each village adds `town_<id>` unless that name exists.
- A new zone needs: this file with "heights" and "map" (both baked 1025 x 1025 Godot zstd files: tools/gen_zone.gd -- --zone=`<id>` makes them from a zone-builder file), a start waypoint, and front / laser role points (or "no_front": true) for sorties. A mission then uses "zone": "`<id>`". The sortie map list itself is fixed (kitayama, coast, asagiri and the template zones).
- A missing zone falls back to the empty corridor with an error in the log; heights or map missing or the wrong size: the error "zone isn't baked" and flat ground.
- Keys read only by the map tools (tools/zone_builder.gd, tools/gen_zone.gd, tools/gen_hive.gd, tools/gen_dustbowl.gd, tools/relief_v2.py) are listed as not read: the game uses the baked .bin files, so a mod changing them changes nothing until the zone is baked again.
- Multiplayer: every machine reads the same file (the join key covers it); the map is built locally from it.

Example:

```json
{
  "waypoints": {
    "start_west": {
      "x": -6000,
      "z": 2400,
      "role": "start",
      "yaw": 90,
      "ground": true
    }
  }
}
```

| Key | Type | Default | Range | Meaning |
|---|---|---|---|---|
| `_<comment>` | `any` | - | - | A comment: not read. |
| `id` | `string` | - | - | The zone's id, shown only in the log; the game knows a zone by its file name. |
| `name` | `string` | - | - | The map's name on the tactical map, the briefing map, the sortie map list and the flight plan (default: the file name in capitals). |
| `name_ja` | `string` | - | - | Not read by the game (a note / leftover). |
| `about` | `string` | - | - | Not read by the game (a note / leftover). |
| `seed` | `int` | `1` | - | The zone's random seed for its scatter: ground detail, farm items, trees, landmarks, rocks (the same on every machine). |
| `version` | `int` | - | - | In a `_v<n>` overlay: the terrain version it is (default: the version asked for); the base zone file doesn't need it. |
| `heights` | `res_path` | required | - | The height map: a Godot zstd-compressed file (FileAccess COMPRESSION_ZSTD, starts 'GCPF') of 1025 x 1025 32-bit floats, row by row from the north-west corner, 31.25 m apart (the map is 32 km square). Without it the zone isn't baked and loads flat. |
| `map` | `res_path` | required | - | The ground map: a Godot zstd-compressed file of 1025 x 1025 RGBA8 pixels: R flat ground (towns, fields, sites: 1 = levelled), G farmland, B water, A forest. |
| `patch` | `object` | - | - | An overlay's patch: a window of heights (and ground map) written over the zone's own bins after they load. |
| `patch.rect` | `array<number>` | required | - | The window in map cells: [first column, first row, columns, rows]; a patch that doesn't fit the 1025 grid is skipped with an error. |
| `patch.rect[]` | `int` | - | - | One of the four cell numbers. |
| `patch.heights` | `res_path` | required | - | The window's heights: a Godot zstd-compressed file of columns x rows 32-bit floats. |
| `patch.map` | `res_path` | - | - | The window's ground map: a Godot zstd-compressed file of columns x rows RGBA8 pixels (optional). |
| `micro` | `object` | - | - | Micro-relief (the small terraces on terrain version 2 and up). |
| `micro.off` | `bool` | `false` | - | true: no micro-relief on this zone (a reshaped site). |
| `micro.terrace` | `number` | `1.6` | - | The micro-relief's terrace step, in m. |
| `relief` | `object` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `relief.<setting>` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `relief.sections[]` | `number` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `relief.sea_fade[]` | `number` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `road` | `array<number>` | `[900, 5200, 400, 2100, 1.3, 0]` | - | The old main road's curve, x = A1 sin(z/P1) + A2 sin(z/P2 + PH) + X0: [A1 m, P1 m, A2 m, P2 m, PH rad, X0 m]; X0 of 100000 or more means no main road. |
| `road[]` | `number` | - | - | One of the road curve's six numbers (see road). |
| `road_z` | `array<number>` | `[-1000000000.0, 1000000000.0]` | - | [z0, z1] m: where the main road runs from and to (north to south); also bounds the micro-relief and the clutter's road mask. |
| `road_z[]` | `number` | - | - | One end of the main road, z in m. |
| `road_style` | `string` | - | one of `city` | "city": the main road is drawn as a city street (kerbs, paint) instead of a country road. |
| `sea` | `object` | - | - | The sea: present = the zone has a sea at sea.level (else no sea at all). |
| `sea.level` | `number` | `0.0` | - | The sea's surface height, in m. |
| `sea.colour_deep` | `color` | - | - | The deep water's colour [r, g, b], 0 to 1. |
| `sea.colour_deep[]` | `number` | - | 0 to 1 | One colour channel, 0 to 1. |
| `sea.colour_shallow` | `color` | - | - | The shallow water's colour [r, g, b], 0 to 1. |
| `sea.colour_shallow[]` | `number` | - | 0 to 1 | One colour channel, 0 to 1. |
| `sea.waves` | `number` | `0.5` | - | The swell's height, in m. |
| `beach_paint` | `res_path` | - | - | The beach paint: a Godot zstd-compressed file of 1025 x 1025 RGBA8 (R sand, G rock, B wet sand) drawn on the ground; a file of the wrong size paints nothing. |
| `beach_obstacles` | `bool` | `false` | - | true: the beach gets anti-landing obstacles along the zone's "wall" feature's sea side. |
| `mountain` | `object` | - | - | The mountain paint: from alt0 up to alt1 the grass dries to upland grass, scree and bare rock. Absent: off. |
| `mountain.alt0` | `number` | `150.0` | - | Where the mountain paint starts, in m above sea level. |
| `mountain.alt1` | `number` | `500.0` | - | Where the mountain paint is bare rock, in m. |
| `mountain._<comment>` | `any` | - | - | A comment: not read. |
| `ranges` | `object` | - | - | The painted backdrop's colours on this zone (SKY STYLE PAINTERLY): each key is a colour of the backdrop shader. |
| `ranges.<colour>` | `color` | - | one of `near_lit`, `near_sh`, `mid_lit`, `mid_sh`, `far_lit`, `far_sh`, `sky_h` | One backdrop colour [r, g, b], 0 to 1: near_lit / near_sh (near hills lit and shaded), mid_lit / mid_sh, far_lit / far_sh, sky_h (the horizon sky). |
| `ranges.<colour>[]` | `number` | - | 0 to 1 | One colour channel, 0 to 1. |
| `ranges._<comment>` | `any` | - | - | A comment: not read. |
| `horizon` | `object` | - | - | The CLASSIC sky style's ridgeline colours on this zone. |
| `horizon.<colour>` | `color` | - | one of `near_col`, `far_col` | near_col (the near ridges) or far_col (the far ones) as [r, g, b], 0 to 1. |
| `horizon.<colour>[]` | `number` | - | 0 to 1 | One colour channel, 0 to 1. |
| `horizon._<comment>` | `any` | - | - | A comment: not read. |
| `horizon_sea` | `array<array>` | `[]` | - | Bearings with open sea on the horizon (no ridges drawn there): [[from, to], ...] in degrees, 0 north, 90 east, -180 to 180. |
| `horizon_sea[]` | `array<number>` | - | - | [from deg, to deg]. |
| `horizon_sea[][]` | `number` | - | -180 to 180 | A bearing in degrees. |
| `backdrop_spire` | `object` | - | - | A Hive spire's silhouette on the painted backdrop (scenery only, not in the map). |
| `backdrop_spire.az` | `number` | `0.0` | - | Its bearing in degrees, 0 north, clockwise. |
| `backdrop_spire.r` | `number` | `0.93` | - | How far out on the backdrop ring, as a share of its radius. |
| `backdrop_spire.h` | `number` | `0.3` | - | Its top, as a share of the ring's radius. |
| `backdrop_spire.w` | `number` | `0.05` | - | Its base's half-width, in radians. |
| `backdrop_spire.layer` | `number` | `1.5` | 0 to 2 | 0 near to 2 far: its colour and haze, and which ranges stand in front of it. |
| `backdrop_spire._<comment>` | `any` | - | - | A comment: not read. |
| `sky` | `string` | - | one of `clear`, `overcast`, `storm`, `dusk`, `dust`, `dustbowl` | The zone's own fair-weather sky, used when the mission's weather says "clear". |
| `ambient_ash` | `number` | `0.0` | 0 to 1 | Ash drifting in the air on this zone, 0 to 1 (less in rain); the mission's own "ash" wins. |
| `crisp` | `bool` | `false` | - | true: buildings' faces are lit flat (a wide city reads better). |
| `fell` | `bool` | `false` | - | true: big buildings can come apart when Destroyer-class charges hit them. |
| `far_roads` | `bool` | `false` | - | true: country roads are drawn so they read from far off (city street shader lines). |
| `arterial_streets` | `bool` | `false` | - | true: paved "road" features are built as city streets (kerbs, pavements) and linked to the towns' ring roads. |
| `traffic_spacing_m` | `number` | `90.0` | at least 90 | City traffic: metres of lane per car (never under 90). |
| `traffic_draw_margin` | `number` | `0.0` | - | City traffic: cars are only drawn within the city's radius plus this many m (0: no limit). |
| `city_ground` | `string` | - | one of `grass` | "grass": the ground between a city's buildings is grass, not packed earth. |
| `chaff_allowed` | `bool` | `false` | - | Whether sorties on this map may carry AL (anti-laser chaff) rounds; wins over the sortie role table's own (neither: no). |
| `no_front` | `bool` | `false` | - | true: the zone has no front line, so sorties don't derive one from its waypoints. |
| `front_band` | `bool` or `object` | - | - | The war-torn band at the front: false = none on this zone; an object tunes it. |
| `front_band.deep` | `number` | `0.0` | 0 to 1 | 0 to 1: how far the wrecked ground carries on past the front on the BETA's side. |
| `front_band._<comment>` | `any` | - | - | A comment: not read. |
| `landmarks_off` | `array<string>` | `[]` | - | Landmark kinds this zone doesn't get (see data/landmarks.json features). |
| `landmarks_off[]` | `string` | - | one of `rail`, `bridges`, `viaduct`, `power`, `dam`, `shrines`, `ruins`, `rocks` | A landmark kind to leave out. |
| `roles` | `object` | `{}` | - | Sortie role points this zone exports itself, by role path ("front.c": [x, z], ...); each wins over the one derived from the waypoints. |
| `roles.<path>` | `any` | - | - | The value for that role path (a point [x, z], a list of points...). |
| `fleet` | `object` | - | - | A fleet standing off the coast for any mission on this zone (the story's or the mission's "fleet" block wins); same keys as the mission's "fleet". |
| `defences` | `object` | - | - | The zone's standing defence line, built when the mission has no "defences" of its own (and doesn't set "zone_defences": false). Same keys as a mission's "defences" block. |
| `defences.seed` | `int` | `1` | - | The line's random seed. |
| `defences.garrison` | `string` | - | one of `full`, `half`, `skeleton`, `none` | How many soldiers man the line. |
| `defences.lines` | `array<object>` | - | - | Trench lines (see the mission "defences" block for every key). |
| `defences.lines[]` | `object` | - | - | One trench line. |
| `defences.lines[].line` | `array<array>` | - | - | The trench line's points [[x, z], ...] in m. |
| `defences.lines[].line[]` | `array<number>` | - | - | One point [x, z]. |
| `defences.lines[].line[][]` | `number` | - | - | A coordinate, in m. |
| `defences.lines[].front` | `array<number>` | `[0, -1]` | - | The way the line faces (toward the enemy) [dx, dz]; default north. |
| `defences.lines[].front[]` | `number` | - | - | One axis. |
| `defences.lines[].enemy` | `array<number>` | - | - | Or: a point [x, z] the line faces. |
| `defences.lines[].enemy[]` | `number` | - | - | A coordinate, in m. |
| `defences.lines[].depth` | `int` | `2` | - | Trench rows. |
| `defences.lines[].row_gap` | `number` | `70` | - | Gap between rows, in m. |
| `defences.lines[].comm_every` | `number` | `220` | - | A communication trench every this many m. |
| `defences.lines[].bunkers` | `int` | `4` | - | Bunkers along the line. |
| `defences.lines[].pillboxes` | `int` | `0` | - | Pillboxes along the line. |
| `defences.lines[].wire` | `bool` | `true` | - | Wire belts in front. |
| `defences.lines[].hedgehogs` | `bool` | `true` | - | Hedgehog fields in front. |
| `defences.lines[].mines` | `bool` | `true` | - | Minefield signs in front. |
| `defences.lines[].searchlights` | `number` | `600` | - | Searchlights this many m apart (0 none). |
| `defences.lines[].command` | `bool` | `true` | - | A command post. |
| `defences.lines[].ammo` | `int` | `2` | - | Ammo dumps. |
| `defences.lines[].garrison` | `string` | - | one of `full`, `half`, `skeleton`, `none` | This line's own garrison. |
| `defences.lines[].guns` | `array<object>` | - | - | Guns along the line: {type, count} or {type, every m}. |
| `defences.lines[].guns[]` | `object` | - | - | One gun spec. |
| `defences.lines[].guns[].type` | `string` | `"hmg"` | one of `hmg`, `autocannon`, `heavy`, `mortar`, `rockets` | The gun. |
| `defences.lines[].guns[].count` | `int` | - | - | How many along the line. |
| `defences.lines[].guns[].every` | `number` | - | - | Or: one every this many m. |
| `defences.lines[].guns[].offset` | `number` | `0.0` | - | Offset from the line, in m. |
| `defences.positions` | `array<object>` | - | - | Single placed positions (prefab, at, facing); THE SEAWALL's casemates read them too. |
| `defences.positions[]` | `object` | - | - | One position. |
| `defences.positions[].prefab` | `string` | - | one of `hmg`, `autocannon`, `heavy`, `mortar`, `rockets`, `bunker`, `pillbox`, `command`, `ammo`, `strongpoint`, `mortar_battery`, `heavy_battery` | What's placed. |
| `defences.positions[].at` | `array<number>` or `string` | - | - | Where: [x, z] m or a zone point name. |
| `defences.positions[].at[]` | `number` | - | - | A coordinate, in m. |
| `defences.positions[].facing` | `number` | - | - | Facing in degrees, 0 north, 90 east. |
| `defences.positions[].front` | `array<number>` | - | - | Or: the way it faces [dx, dz]. |
| `defences.positions[].front[]` | `number` | - | - | One axis. |
| `defences.positions[].id` | `string` | - | - | Its name, for a custom mission's "loss" event (`post:<id>`). |
| `defences.positions[].hp` | `number` | - | - | Each structure's health, over its kind's own. |
| `defences.positions[].mast` | `bool` | `false` | - | A radio mast beside it. |
| `defences.ridge` | `array<object>` | - | - | THE SEAWALL's ridge sites (batteries, radars, comm masts). |
| `defences.ridge[]` | `object` | - | - | One ridge site. |
| `defences.ridge[].at` | `array<number>` | - | - | Where [x, z] m. |
| `defences.ridge[].at[]` | `number` | - | - | A coordinate, in m. |
| `defences.ridge[].kind` | `string` | - | one of `battery`, `radar`, `comm` | What stands there. |
| `defences.ridge[].placed` | `bool` | - | - | Already placed on the map. |
| `defences.ridge_front` | `array<number>` | - | - | [dx, dz]: the way the ridge sites face (toward the enemy). |
| `defences.ridge_front[]` | `number` | - | - | One axis of the facing. |
| `defences.ridge_reach` | `number` | `3000.0` | - | How far the ridge sites reach, in m. |
| `defences._<comment>` | `any` | - | - | A comment: not read. |
| `base` | `object` | - | - | The zone's airbase: the runway, the apron, the tower; the tactical map marks it. |
| `base.x` | `number` | - | - | The base's map point x, in m (the tactical map's label and the "base" point). |
| `base.z` | `number` | - | - | The base's map point z, in m. |
| `base.name` | `string` | `"BASE"` | - | The base's name on the tactical map. |
| `base.name_ja` | `string` | - | - | Not read by the game (a note / leftover). |
| `base.height` | `number` | - | - | The airfield's ground height, in m. |
| `base.flat` | `array<number>` | required | - | [x0, z0, x1, z1] m: the levelled airfield area (landmarks keep out of it). |
| `base.flat[]` | `number` | - | - | A corner coordinate, in m. |
| `base.apron` | `array<number>` | - | - | [x0, z0, x1, z1] m: the paved apron. |
| `base.apron[]` | `number` | - | - | A corner coordinate, in m. |
| `base.runway` | `object` | - | - | The runway. |
| `base.runway.x` | `number` | required | - | The runway's centre line x, in m. |
| `base.runway.z0` | `number` | required | - | The runway's north end z, in m. |
| `base.runway.z1` | `number` | required | - | The runway's south end z, in m. |
| `base.runway.half_width` | `number` | required | - | Half the runway's width, in m. |
| `base.tower` | `array<number>` | - | - | [x, z] m: the control tower. |
| `base.tower[]` | `number` | - | - | A coordinate, in m. |
| `villages` | `array<object>` | `[]` | - | Simple villages: houses round a point. Each also becomes a waypoint `town_<id>` (role town). |
| `villages[]` | `object` | - | - | One village. |
| `villages[].id` | `string` | required | - | The village id (its waypoint is `town_<id>`). |
| `villages[].name` | `string` | `""` | - | Its name on the maps. |
| `villages[].name_ja` | `string` | - | - | Not read by the game (a note / leftover). |
| `villages[].x` | `number` | required | - | Centre x, in m. |
| `villages[].z` | `number` | required | - | Centre z, in m. |
| `villages[].r` | `number` | `200.0` | - | Radius, in m. |
| `villages[].houses` | `int` | required | - | How many houses. |
| `waypoints` | `object` | `{}` | - | The zone's named places, by name: sortie roles (start, front, push...), mission targets, story places. Merged over the `<id>_points.json` ones (the zone's own win on the same name). |
| `waypoints.<name>` | `object` | - | - | One named place; a mission names it in "at", "start" and the like. |
| `waypoints.<name>.x` | `number` | required | - | x, in m (east). |
| `waypoints.<name>.z` | `number` | required | - | z, in m (south). |
| `waypoints.<name>.y` | `number` | - | - | Height, in m (tunnel maps: the floor there; also the tunnel swarm's wave trigger point). |
| `waypoints.<name>.role` | `string` | - | one of `start`, `front`, `push`, `laser`, `extract`, `help`, `overwatch`, `beta`, `landing`, `resupply`, `safe_line`, `landmark`, `fleet`, `beach`, `town`, `tunnel`, `gate`, `wall`, `firebase`, `ring`, `artillery`, `seal`, `burrow`, `entry`, `staging`, `industry` | What the place is for the sortie generator and the maps. |
| `waypoints.<name>.yaw` | `number` | `0.0` | - | Facing in degrees (a start: the way you face; a front point: toward the enemy). |
| `waypoints.<name>.ground` | `bool` | - | - | A start: begin standing on the ground (false: in the air). |
| `waypoints.<name>.name` | `string` | - | - | The place's display name. |
| `waypoints.<name>.route` | `string` | - | - | A push point's route id (default: from its name, `push_<route>_<n>`). |
| `waypoints.<name>.kind` | `string` | `"post"` | - | A resupply point: post, farp or airfield (its map label); an industry point: its yard kind. |
| `waypoints.<name>.r` | `number` | `40.0` | - | The place's radius, in m (landmarks keep this far off a start, resupply or overwatch point). |
| `waypoints.<name>.style` | `string` | - | - | A town point's style (village, city, works). |
| `waypoints.<name>.mouth_y` | `number` | - | - | A Hive gate or burrow: the ground height at its mouth, in m. |
| `waypoints.<name>.out` | `array<number>` | - | - | A Hive burrow: the way its mouth faces [x, y, z]. |
| `waypoints.<name>.out[]` | `number` | - | - | One axis. |
| `waypoints.<name>.note` | `string` | - | - | Not read by the game (a note / leftover). (written by the map tools for reference) |
| `waypoints.<name>.line` | `array<array>` | - | - | Not read by the game (a note / leftover). (written by the map tools for reference) |
| `waypoints.<name>.line[]` | `array<number>` | - | - | Not read by the game (a note / leftover). (written by the map tools for reference) |
| `waypoints.<name>.line[][]` | `number` | - | - | Not read by the game (a note / leftover). (written by the map tools for reference) |
| `waypoints.<name>.side` | `array<number>` | - | - | Not read by the game (a note / leftover). (written by the map tools for reference) |
| `waypoints.<name>.side[]` | `number` | - | - | Not read by the game (a note / leftover). (written by the map tools for reference) |
| `waypoints.<name>.sea` | `array<number>` | - | - | Not read by the game (a note / leftover). (written by the map tools for reference) |
| `waypoints.<name>.sea[]` | `number` | - | - | Not read by the game (a note / leftover). (written by the map tools for reference) |
| `waypoints.<name>.alt` | `number` | - | - | Not read by the game (a note / leftover). (written by the map tools for reference) |
| `waypoints.<name>.auto` | `bool` | - | - | Not read by the game (a note / leftover). (written by the map tools for reference) |
| `waypoints.<name>.dist` | `number` | - | - | Not read by the game (a note / leftover). (written by the map tools for reference) |
| `waypoints.<name>.edge` | `string` | - | - | Not read by the game (a note / leftover). (written by the map tools for reference) |
| `waypoints.<name>.gate` | `string` | - | - | Not read by the game (a note / leftover). (written by the map tools for reference) |
| `waypoints.<name>.guns` | `int` | - | - | Not read by the game (a note / leftover). (written by the map tools for reference) |
| `waypoints.<name>.level` | `number` | - | - | Not read by the game (a note / leftover). (written by the map tools for reference) |
| `waypoints.<name>.links` | `int` | - | - | Not read by the game (a note / leftover). (written by the map tools for reference) |
| `waypoints.<name>.spawn` | `array<number>` | - | - | Not read by the game (a note / leftover). (written by the map tools for reference) |
| `waypoints.<name>.spawn[]` | `number` | - | - | Not read by the game (a note / leftover). (written by the map tools for reference) |
| `waypoints.<name>.top` | `number` | - | - | Not read by the game (a note / leftover). (written by the map tools for reference) |
| `waypoints.<name>.w` | `number` | - | - | Not read by the game (a note / leftover). (written by the map tools for reference) |
| `features` | `array<object>` | `[]` | - | The zone builder's features: towns, cities, sites, roads, rivers, the sea wall... The game builds the ones it knows; shaping-only ones are already in the baked heights. |
| `features[]` | `object` | - | - | One feature; "type" picks what it is. |
| `features[].type` | `string` | required | one of `town`, `city`, `farp`, `post`, `pad`, `road`, `river`, `wall`, `gallery`, `industry`, `sado_terminal`, `ashfall`, `airfield`, `lift_deck`, `valley`, `range`, `hills`, `plateau`, `basin`, `flatten`, `coast`, `bay`, `islands`, `delta` | The feature's kind. The game builds town, city, farp, post, pad, road, river, wall, gallery, industry, sado_terminal, ashfall, lift_deck (airfield: a map label only); range, hills, plateau, basin, flatten, valley, coast, bay, islands, delta only shape the ground when the zone is baked. |
| `features[].id` | `string` | - | - | town, city, industry, farp, post, pad: its id (groups, phases, `town_<id>` points). |
| `features[].name` | `string` | - | - | Its name on the maps (town, city, road, river...). |
| `features[].name_ja` | `string` | - | - | Not read by the game (a note / leftover). |
| `features[].c` | `array<number>` | - | - | [x, z] m: the centre (town, city, farp, post, pad, industry, gallery, lift_deck; also shaping kinds). |
| `features[].c[]` | `number` | - | - | A coordinate, in m. |
| `features[].r` | `number` | - | - | Radius, in m (town, city, sites, industry). |
| `features[].pts` | `array<array>` | - | - | road, river, wall, valley (and range, coast for baking): the line's points [[x, z], ...] in m. |
| `features[].pts[]` | `array<number>` | - | - | One point [x, z] in m. |
| `features[].pts[][]` | `number` | - | - | A coordinate, in m. |
| `features[].w` | `number` | `9.0` | - | road: width in m (landmarks keep clear of it); valley: width in m. |
| `features[].hw` | `number` | - | - | river: half-width in m (default 18); wall: half-width in m (default 20). |
| `features[].style` | `string` | `"village"` | one of `village`, `city`, `port`, `works` | town: "village" (houses round a point), "city" (a street grid), "port" (with a harbour) or "works" (an industrial estate). |
| `features[].houses` | `int` | - | - | town: how many buildings (village default 24, grid towns 60). |
| `features[].lots` | `number` | `0.12` | - | town (grid): share of blocks left as lots or pocket parks. |
| `features[].flats` | `number` | `0.3` | - | town (grid): share of blocks that are flats. |
| `features[].tall` | `array<number>` | `[11.0, 19.0]` | - | town (grid): [edge m, centre m]: the flats' height from the edge to the centre. |
| `features[].tall[]` | `number` | - | - | A height, in m. |
| `features[].long` | `bool` | `false` | - | town (grid): long blocks. |
| `features[].dress` | `bool` | `false` | - | town (grid): a dressed town (an old quarter, a grove, street trees, urban blocks). |
| `features[].urban` | `object` | - | - | town (dressed): {core m, mid m}: inside core, office towers; inside mid, perimeter blocks. |
| `features[].urban.core` | `number` | `0.0` | - | Radius of the tower core, in m. |
| `features[].urban.mid` | `number` | `0.0` | - | Radius of the perimeter blocks, in m. |
| `features[].old` | `object` | - | - | town (dressed): the old quarter {c [x, z], r m}; the street grid keeps out of it. |
| `features[].old.c` | `array<number>` | - | - | Its centre [x, z] in m. |
| `features[].old.c[]` | `number` | - | - | A coordinate, in m. |
| `features[].old.r` | `number` | - | - | Its radius, in m. |
| `features[].grove` | `object` | - | - | town (dressed): a grove of trees {c [x, z], r m}; the street grid keeps out of it. |
| `features[].grove.c` | `array<number>` | - | - | Its centre [x, z] in m. |
| `features[].grove.c[]` | `number` | - | - | A coordinate, in m. |
| `features[].grove.r` | `number` | - | - | Its radius, in m. |
| `features[].streets` | `string` | - | one of `asphalt` | town: "asphalt" streets with paint (else gravel lanes). |
| `features[].ring` | `bool` | - | - | town (dressed, asphalt): a ring road round the built-up edge (default: on when the town is 600 m or more across). |
| `features[].block_scale` | `number` | `1.0` | at least 0.25 | town: block size multiplier (at least 0.25). |
| `features[].height_scale` | `number` | `1.0` | - | town: building height multiplier when block_scale isn't 1. |
| `features[].rough` | `number` | `0.0` | 0 to 0.4 | town: how rough the ground under it is, 0 to 0.4. |
| `features[].gardens` | `bool` | `false` | - | town: its ground painted as town lots (lawns, hedges, car parks) instead of packed earth. |
| `features[].ground` | `string` | - | one of `paved`, `concrete` | town or industry: "paved" or "concrete" ground. |
| `features[].level` | `number` | - | - | town (port): quay height in m; gallery: its floor height in m; pad: its height. |
| `features[].harbour_extra` | `bool` | `false` | - | town (port): an extra harbour (cranes, piers). |
| `features[].landmarks` | `array<object>` | - | - | town or city: landmarks inside it: {at [x, z], kind}. |
| `features[].landmarks[]` | `object` | - | - | One landmark. |
| `features[].landmarks[].at` | `array<number>` | required | - | [x, z] in m. |
| `features[].landmarks[].at[]` | `number` | - | - | A coordinate, in m. |
| `features[].landmarks[].kind` | `string` | - | one of `water_tower`, `mast`, `fire_tower`, `castle`, `school` | What stands there. |
| `features[].yaw` | `number` | - | - | farp, post, pad: facing in degrees; gallery: the way its mouths face (default 90). |
| `features[].start` | `any` | - | - | farp: marks it as a start site. |
| `features[].paved` | `bool` | `false` | - | road: paved (else a dirt track). |
| `features[].class` | `string` | `"expressway"` | one of `expressway`, `arterial` | road (paved): "expressway" (12.2 m half-width) or "arterial" (6.6 m). |
| `features[].smooth` | `bool` | `false` | - | road: draw it as a smooth curve through its points. |
| `features[].gate_w` | `number` | - | - | road: its width where it enters a city's street plan, in m (default: twice its half-width). |
| `features[].plan` | `res_path` | required | - | city: its street plan, a `data/cities/<city>.json` file. |
| `features[].offset` | `array<number>` | - | - | city: shifts the plan by [x, z] m (wins over the plan's own offset). |
| `features[].offset[]` | `number` | - | - | A shift, in m. |
| `features[].outline` | `array<array>` | - | - | city: its edge [[x, z], ...] (3 points or more) for the ground paint. |
| `features[].outline[]` | `array<number>` | - | - | One point [x, z] in m. |
| `features[].outline[][]` | `number` | - | - | A coordinate, in m. |
| `features[].cars` | `bool` | `true` | - | city: parked cars. |
| `features[].traffic` | `bool` | `true` | - | city: cars and buses driving its streets. |
| `features[].lorries` | `bool` | `true` | - | city: lorries in its yards. |
| `features[].ruin` | `object` | - | - | city: a ruined town (wrecked and scarred buildings, more near the centre). |
| `features[].ruin.houses` | `number` | `0.0` | - | Share of small buildings wrecked, 0 to 1. |
| `features[].ruin.big` | `number` | `0.0` | - | Share of big buildings wrecked, 0 to 1. |
| `features[].ruin.core` | `number` | `0.3` | - | How much more wrecked toward the centre (0 even). |
| `features[].ruin.scarred` | `number` | `0.8` | - | Share of the standing big buildings holed and scorched. |
| `features[].ruin._<comment>` | `any` | - | - | A comment: not read. |
| `features[].sea` | `array<number>` | - | - | wall: a point [x, z] on its sea side. |
| `features[].sea[]` | `number` | - | - | A coordinate, in m. |
| `features[].top` | `number` | - | - | wall: its top's height, in m. |
| `features[].hp` | `number` | `1000.0` | - | wall: each section's hit points. |
| `features[].ramps` | `array<array>` | `[]` | - | wall: ramps up its land face: [[share 0 to 1 along it, +1 rising onward / -1 back], ...]; 24 m wide, 1 in 10. |
| `features[].ramps[]` | `array<number>` | - | - | [share along, direction]. |
| `features[].ramps[][]` | `number` | - | - | A share or a direction. |
| `features[].land_band` | `number` | `0.0` | - | wall: a band this many m wide behind it kept as the city's edge (no fields or woods). |
| `features[].kind` | `string` | `"factory"` | one of `factory`, `warehouses`, `junkyard`, `tanks`, `yard` | industry: what's built. |
| `features[].shelter` | `array<number>` | required | - | sado_terminal: the shelter's muster point [x, z]. |
| `features[].shelter[]` | `number` | - | - | A coordinate, in m. |
| `features[].junction` | `array<number>` | required | - | sado_terminal: the last line's junction [x, z]. |
| `features[].junction[]` | `number` | - | - | A coordinate, in m. |
| `features[].quay` | `array<number>` | required | - | sado_terminal: the quay's middle [x, z]. |
| `features[].quay[]` | `number` | - | - | A coordinate, in m. |
| `features[].piers` | `array<number>` | required | - | sado_terminal: each pier's x, in m. |
| `features[].piers[]` | `number` | - | - | A pier's x, in m. |
| `features[]._<comment>` | `any` | - | - | A comment: not read. |
| `features[].export` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].at_risk` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].dunes` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].dune_w` | `number` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].plain` | `number` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].shelf` | `number` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].shelf_depth` | `number` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].depth` | `number` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].wiggle` | `number` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].cliffs` | `array<object>` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].cliffs[]` | `object` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].cliffs[].c` | `array<number>` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].cliffs[].c[]` | `number` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].cliffs[].h` | `number` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].cliffs[].r` | `number` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].beach` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].bank` | `number` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].levee` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].levee_at` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].levee_span` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].face` | `number` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].back` | `number` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].env_hw` | `number` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].env_run` | `number` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].env_top` | `number` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].apron` | `number` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].headland` | `number` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].edge` | `number` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].scale` | `number` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].wild` | `number` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].wobble` | `number` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].h` | `number` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].floor` | `number` or `array<number>` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].floor[]` | `number` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].side` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].settled` | `bool` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].rz` | `number` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].list` | `array<object>` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].list[]` | `object` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].list[].c` | `array<number>` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].list[].c[]` | `number` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].list[].h` | `number` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].list[].r` | `number` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].dir` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].dir[]` | `number` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].channels` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].pitch` | `number` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].rect` | `array<number>` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].rect[]` | `number` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].export[]` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].levee_at[]` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].levee_span[]` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `features[].at_risk[]` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `tunnels` | `object` | - | - | A tunnel map: the Hive's tunnels are built from a layout file instead of the open ground. |
| `tunnels.layout` | `res_path` | `"res://data/zones/hive_tunnels_layout.json"` | - | The tunnel layout file (see `data/zones/<id>_layout.json`). |
| `tunnels.voxel` | `bool` | `false` | - | true: a voxel-cave layout (VoxelTunnels; default layout res://data/zones/hive_voxel_layout.json). |
| `tunnels.gate` | `string` | - | - | The surface gate these tunnels are entered from (its id on the surface zone). |
| `tunnels.surface_zone` | `string` | - | - | Not read by the game (a note / leftover). |
| `hive` | `object` | - | - | THE HIVE: bare rock ground, the monument (spire), gates, burrows, wrecks, rocks and the army's positions. Needs c and crater.rim_r. |
| `hive.c` | `array<number>` | required | - | The Hive's centre [x, z] in m. |
| `hive.c[]` | `number` | - | - | A coordinate, in m. |
| `hive.plain` | `number` | required | - | The mined-down plain's height, in m. |
| `hive.ground_tone` | `number` | `0.0` | - | The bare ground's tone (terrain shader). |
| `hive.ground_slate` | `number` | `0.0` | - | How slate-grey the bare ground is (terrain shader). |
| `hive.city_pitch` | `number` | `0.0` | - | Darkening of a city's ground on a Hive zone (terrain shader). |
| `hive.army_dressing` | `bool` | `true` | - | The army's dressing round the Hive (vehicles, artillery, positions from hive.ops); false: none (a mission's own landing force instead). |
| `hive.monument` | `object` | - | - | The spire (monument). |
| `hive.monument.model` | `res_path` | - | - | The spire's model (.glb). |
| `hive.monument.shape` | `res_path` | - | - | The spire's collision shape file (`data/zones/<id>_spire_shape.json`). |
| `hive.monument.yaw` | `number` | `0.0` | - | The spire's turn, in degrees. |
| `hive.monument.sink` | `number` | `0.0` | - | How far the spire sits down into the ground, in m. |
| `hive.monument.own_material` | `bool` | `false` | - | true: keep the model's own material. |
| `hive.monument.albedo_gain` | `number` | - | - | The spire's colour brightness multiplier. |
| `hive.monument.haze_k` | `number` | - | - | How strongly the haze takes the spire with distance. |
| `hive.monument.haze_max` | `number` | - | - | The most haze over the spire, 0 to 1. |
| `hive.monument.r` | `number` | - | - | The spire's radius at the foot, in m (the rocks keep clear). |
| `hive.monument.h` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive.monument.p` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive.monument.core_in` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive.monument.core_k` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive.monument.core_top` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive.monument.hole_k` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive.monument.hull_top` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive.monument.shaft_floor` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive.monument.shaft_r` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive.monument._<comment>` | `any` | - | - | A comment: not read. |
| `hive.crater` | `object` | required | - | The crater round the spire. |
| `hive.crater.rim_r` | `number` | required | - | The crater rim's radius, in m. |
| `hive.crater.floor_h` | `number` | - | - | The crater floor's height, in m. |
| `hive.crater.apron_r` | `number` | - | - | The apron's radius round the rim, in m (rocks keep clear). |
| `hive.crater.floor_r` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive.crater.lip_h` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive.crater.lip_w` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive.crater.rim_h` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive.crater.rim_var` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive.crater.bowl_p` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive.crater.grooves` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive.crater.grooves.<key>` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive.crater.pocks` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive.crater.pocks.<key>` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive.crater.pocks.<key>[]` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive.crater.trenches` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive.crater.trenches.<key>` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive.crater.trenches.<key>[]` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive.gate_model` | `res_path` | - | - | The model for the Hive's gates. |
| `hive.drift_model` | `res_path` | - | - | The model for drift-style gates (its hard boxes come from data/hive_drift_boxes.json). |
| `hive.gates` | `array<object>` | `[]` | - | The Hive's gates (each needs a waypoint `gate_<id>`). |
| `hive.gates[]` | `object` | - | - | One gate. |
| `hive.gates[].id` | `string` | required | - | Its id: the waypoint `gate_<id>` gives x, z, y and mouth_y. |
| `hive.gates[].c` | `array<number>` | required | - | [x, z] in m: the keep-clear disc round the mouth (the gate itself stands at its waypoint). |
| `hive.gates[].c[]` | `number` | - | - | A coordinate, in m. |
| `hive.gates[].r` | `number` | required | - | Radius, in m (wrecks and rocks keep clear of it). |
| `hive.gates[].style` | `string` | - | one of `drift` | "drift": a drift mouth (a sloping tunnel into a cavern). |
| `hive.gates[].face` | `number` | `40.0` | - | The gate face's size, in m. |
| `hive.gates[].cavern` | `object` | - | - | Present: the drift gate opens into a cavern (data/drift_cavern_kit.json's shape). Its keys aren't read. |
| `hive.gates[].cavern.<key>` | `any` | - | - | Not read by the game (a note / leftover). |
| `hive.gates[].cavern.<key>[]` | `any` | - | - | Not read by the game (a note / leftover). |
| `hive.gates[].cavern._<comment>` | `any` | - | - | A comment: not read. |
| `hive.gates[]._<comment>` | `any` | - | - | A comment: not read. |
| `hive.burrows` | `array<object>` | `[]` | - | Burrows (small tunnel mouths), each with a waypoint `tunnel_<id>`. |
| `hive.burrows[]` | `object` | - | - | One burrow. |
| `hive.burrows[].id` | `string` | required | - | Its id (waypoint `tunnel_<id>`). |
| `hive.burrows[].c` | `array<number>` | - | - | [x, z] in m. |
| `hive.burrows[].c[]` | `number` | - | - | A coordinate, in m. |
| `hive.burrows[].out` | `array<number>` | - | - | Not read by the game (a note / leftover). (the facing comes from the waypoint `tunnel_<id>`'s out) |
| `hive.burrows[].out[]` | `number` | - | - | Not read by the game (a note / leftover). |
| `hive.wrecks` | `object` | - | - | Wreck fields (destroyed TSFs and tanks) round the Hive. |
| `hive.wrecks.seed` | `int` | `1` | - | The wrecks' random seed. |
| `hive.wrecks.fields` | `array<object>` | - | - | Wreck fields. |
| `hive.wrecks.fields[]` | `object` | - | - | One field: a line a to b, or a circle c, r. |
| `hive.wrecks.fields[].a` | `array<number>` | - | - | Line start [x, z] in m. |
| `hive.wrecks.fields[].a[]` | `number` | - | - | A coordinate, in m. |
| `hive.wrecks.fields[].b` | `array<number>` | - | - | Line end [x, z] in m. |
| `hive.wrecks.fields[].b[]` | `number` | - | - | A coordinate, in m. |
| `hive.wrecks.fields[].c` | `array<number>` | - | - | Circle centre [x, z] in m. |
| `hive.wrecks.fields[].c[]` | `number` | - | - | A coordinate, in m. |
| `hive.wrecks.fields[].r` | `number` | - | - | Circle radius, in m. |
| `hive.wrecks.fields[].w` | `number` | - | - | The line's width, in m. |
| `hive.wrecks.fields[].clusters` | `int` | `1` | - | How many clusters. |
| `hive.wrecks.fields[].tsf` | `int` | - | - | TSF wrecks. |
| `hive.wrecks.fields[].tank` | `int` | - | - | Tank wrecks. |
| `hive.wrecks.fields[].name` | `string` | - | - | Not read by the game (a note / leftover). |
| `hive.ops` | `object` | - | - | The army's positions round the Hive (staging areas, artillery, firebases, lines); drawn when army_dressing is on. |
| `hive.ops.staging` | `array<object>` | - | - | Staging areas: {c [x, z], half [w, d], edge, id}. |
| `hive.ops.staging[]` | `object` | - | - | One. |
| `hive.ops.staging[].<key>` | `any` | - | - | One of its keys (see above). |
| `hive.ops.staging[].<key>[]` | `any` | - | - | A coordinate or size. |
| `hive.ops.artillery` | `array<object>` | - | - | Gun lines: {c, half, guns (default 6), id}; an id ending 1 is self-propelled guns, 2 howitzers, else rocket launchers. |
| `hive.ops.artillery[]` | `object` | - | - | One. |
| `hive.ops.artillery[].<key>` | `any` | - | - | One of its keys (see above). |
| `hive.ops.artillery[].<key>[]` | `any` | - | - | A coordinate or size. |
| `hive.ops.firebases` | `array<object>` | - | - | Firebases: {c, r, id}. |
| `hive.ops.firebases[]` | `object` | - | - | One. |
| `hive.ops.firebases[].<key>` | `any` | - | - | One of its keys (see above). |
| `hive.ops.firebases[].<key>[]` | `any` | - | - | A coordinate or size. |
| `hive.ops.entry` | `any` | - | - | Not read by the game (a note / leftover). (the map's planning notes) |
| `hive.ops.entry_alt` | `any` | - | - | Not read by the game (a note / leftover). (the map's planning notes) |
| `hive.ops.lasers` | `any` | - | - | Not read by the game (a note / leftover). (the map's planning notes) |
| `hive.ops.lines` | `any` | - | - | Not read by the game (a note / leftover). (the map's planning notes) |
| `hive.ops.lines[]` | `any` | - | - | Not read by the game (a note / leftover). (the map's planning notes) |
| `hive.ops.lines[].<key>` | `any` | - | - | Not read by the game (a note / leftover). (the map's planning notes) |
| `hive.ops.lines[].<key>[]` | `any` | - | - | Not read by the game (a note / leftover). (the map's planning notes) |
| `hive.ops.lines[].<key>[][]` | `any` | - | - | Not read by the game (a note / leftover). (the map's planning notes) |
| `hive.ops.ring` | `any` | - | - | Not read by the game (a note / leftover). (the map's planning notes) |
| `hive.ops.ring.<key>` | `any` | - | - | Not read by the game (a note / leftover). (the map's planning notes) |
| `hive.ops.ring.<key>[]` | `any` | - | - | Not read by the game (a note / leftover). (the map's planning notes) |
| `hive.ops.ring.<key>[][]` | `any` | - | - | Not read by the game (a note / leftover). (the map's planning notes) |
| `hive.ops.seal` | `any` | - | - | Not read by the game (a note / leftover). (the map's planning notes) |
| `hive.ops.entry[]` | `any` | - | - | Not read by the game (a note / leftover). (the map's planning notes) |
| `hive.ops.entry_alt[]` | `any` | - | - | Not read by the game (a note / leftover). (the map's planning notes) |
| `hive.ops.lasers[]` | `any` | - | - | Not read by the game (a note / leftover). (the map's planning notes) |
| `hive.ops.lasers[][]` | `any` | - | - | Not read by the game (a note / leftover). (the map's planning notes) |
| `hive.ops.seal[]` | `any` | - | - | Not read by the game (a note / leftover). (the map's planning notes) |
| `hive.ops._<comment>` | `any` | - | - | A comment: not read. |
| `hive.rocks` | `object` | - | - | Loose rocks and ruins on the plain. |
| `hive.rocks.density` | `number` | `1.0` | - | Rock density multiplier. |
| `hive.rocks.seed` | `int` | - | - | The rocks' seed (default: the zone seed + 777). |
| `hive.rocks.ruins` | `array<object>` | - | - | Ruined spots: {c [x, z], r m, name}. |
| `hive.rocks.ruins[]` | `object` | - | - | One ruin. |
| `hive.rocks.ruins[].c` | `array<number>` | - | - | [x, z] in m. |
| `hive.rocks.ruins[].c[]` | `number` | - | - | A coordinate, in m. |
| `hive.rocks.ruins[].r` | `number` | - | - | Radius, in m. |
| `hive.rocks.ruins[].name` | `string` | - | - | Its name (log only). |
| `hive.rocks._<comment>` | `any` | - | - | A comment: not read. |
| `hive.buttes` | `array<object>` | - | - | Buttes (rock towers): the rocks keep clear of them. |
| `hive.buttes[]` | `object` | - | - | One butte. |
| `hive.buttes[].c` | `array<number>` | - | - | [x, z] in m. |
| `hive.buttes[].c[]` | `number` | - | - | A coordinate, in m. |
| `hive.buttes[].r` | `number` | - | - | Radius, in m. |
| `hive.buttes[].h` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive.buttes[].skirt` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive.buttes[].steps` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive.tunnels` | `object` | - | - | Which tunnel map each gate leads into: {&lt;gate id>: {start, zone}}. |
| `hive.tunnels.<gate>` | `object` | - | - | The tunnel entry for that gate. |
| `hive.tunnels.<gate>.<key>` | `any` | - | - | start (the waypoint) and zone (the tunnel zone id). |
| `hive.phase` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive.gate_depth` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive.coast` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive.coast.<key>` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive.embankments` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive.embankments[]` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive.embankments[].<key>` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive.embankments[].<key>[]` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive.embankments[].<key>[][]` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive.quarries` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive.quarries[]` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive.quarries[].<key>` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive.quarries[].<key>[]` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive.riverbed` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive.riverbed.<key>` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive.riverbed.<key>[]` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive.riverbed.<key>[][]` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive.riverbed2` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive.riverbed2.<key>` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive.riverbed2.<key>[]` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive.riverbed2.<key>[][]` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive.terraces` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive.terraces.<key>` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive.scour_h` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `hive._<comment>` | `any` | - | - | A comment: not read. |
| `dustbowl` | `object` | - | - | Present: the dust-bowl ground and sky (no forests, dust shader, thinner fog). Its keys are only for the map tools. |
| `dustbowl.floor` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `dustbowl.city` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `dustbowl.city[]` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `dustbowl.city_r` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `dustbowl.canyon` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `dustbowl.canyon[]` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `dustbowl.canyon[][]` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `dustbowl.buttes` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `dustbowl.buttes[]` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `dustbowl.buttes[][]` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `dustbowl._<comment>` | `any` | - | - | A comment: not read. |
| `cover` | `object` | - | - | Vegetation and clutter density on this zone. |
| `cover.trees` | `number` | `1.0` | - | Share of forest trees kept. |
| `cover.tree_near` | `number` | `140.0` | - | Full trees out to this many m. |
| `cover.tree_mid` | `number` | `300.0` | - | Simple trees out to this many m. |
| `cover.lone_trees` | `number` | `1.0` | - | Share of lone trees and hedgerows on open ground. |
| `cover.farm_items` | `number` | `1.0` | - | Density of farm items (hay bales, sheds...). |
| `cover.ground_detail` | `number` | `1.0` | - | Density of ground detail (rocks, fences, wrecks...). |
| `cover.farm` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `cover.forest` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `cover.treeline` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `cover.farm_max` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `cover.hill_min` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `cover.city_farm` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `cover.city_farm[]` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `terrain` | `object` | - | - | The bake's ground settings. |
| `terrain.base` | `number` | `0.0` | - | The base ground height, in m (tree placement's floor when the zone has no valley). |
| `terrain.roll` | `number` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `terrain.rough` | `number` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `valley` | `object` | - | - | The main valley (Kitayama): its floor heights. |
| `valley.floor_south` | `number` | required | - | The valley floor's height at the south end, in m. |
| `valley.floor_north` | `number` | required | - | The valley floor's height at the north end, in m. |
| `valley.offset` | `number` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `valley.width` | `number` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `valley.width_swing` | `number` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `river` | `object` | - | - | The main river along the old road (Kitayama): x = road + offset + swing sin(z/period + 1). |
| `river.offset` | `number` | `0.0` | - | Its offset from the road, in m. |
| `river.swing` | `number` | `0.0` | - | How far it swings, in m. |
| `river.period` | `number` | `1500.0` | - | The swing's period, in m. |
| `river.half_width` | `number` | `20.0` | - | Half its width, in m. |
| `river.name` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `river.depth` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `rivers` | `array<object>` | `[]` | - | Rivers as lines (terrain version 2 maps): the landmarks bridge them and keep off them. |
| `rivers[]` | `object` | - | - | One river. |
| `rivers[].pts` | `array<array>` | required | - | Its line [[x, z], ...] in m. |
| `rivers[].pts[]` | `array<number>` | - | - | One point. |
| `rivers[].pts[][]` | `number` | - | - | A coordinate, in m. |
| `rivers[].hw` | `number` | `15.0` | - | Half its width, in m. |
| `rivers[].name` | `string` | - | - | Its name on the tactical map. |
| `rivers[].c` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `rivers[].c[]` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `rivers[].dir` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `rivers[].dir[]` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `rivers[].kind` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `rivers[].km2` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `rivers[].r` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `valleys` | `array<object>` | `[]` | - | Valleys as lines (terrain version 2): where the landmarks' dam may go. |
| `valleys[]` | `object` | - | - | One valley. |
| `valleys[].pts` | `array<array>` | required | - | Its line [[x, z], ...] in m. |
| `valleys[].pts[]` | `array<number>` | - | - | One point. |
| `valleys[].pts[][]` | `number` | - | - | A coordinate, in m. |
| `valleys[].w` | `number` | `800.0` | - | Its width, in m (the game's own files give hw, which isn't read, so 800 is used). |
| `valleys[].hw` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `valleys[].kind` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `valleys[].km2` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `valleys[].name` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `tributaries` | `array<object>` | `[]` | - | Side valleys with streams (Kitayama). |
| `tributaries[]` | `object` | - | - | One side valley. |
| `tributaries[].pts` | `array<array>` | required | - | Its line [[x, z], ...] in m. |
| `tributaries[].pts[]` | `array<number>` | - | - | One point. |
| `tributaries[].pts[][]` | `number` | - | - | A coordinate, in m. |
| `tributaries[].w` | `number` | `800.0` | - | The valley's width, in m. |
| `tributaries[].name` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `tributaries[].rise` | `any` | - | - | Not read by the game (a note / leftover): only the map tools read it when they bake the zone, so changing it in a mod does nothing. |
| `expressways` | `array<object>` | `[]` | - | Elevated expressways on piers over a city, each into a hillside at both ends. |
| `expressways[]` | `object` | - | - | One expressway. |
| `expressways[].name` | `string` | - | - | Its name (log only). |
| `expressways[].pts` | `array<array>` | required | - | Its line [[x, z], ...] in m. |
| `expressways[].pts[]` | `array<number>` | - | - | One point. |
| `expressways[].pts[][]` | `number` | - | - | A coordinate, in m. |
| `expressways[].y` | `array<number>` | required | - | The deck's height at each point, in m (an error if under the ground). |
| `expressways[].y[]` | `number` | - | - | A height, in m. |
| `expressways[].w` | `number` | `22.0` | - | The deck's width, in m. |
| `roads` | `array<object>` | `[]` | - | Extra roads as lines (terrain version 2): {pts, hw}; landmarks keep off them, the tactical map draws them. |
| `roads[]` | `object` | - | - | One road. |
| `roads[].pts` | `array<array>` | required | - | Its line [[x, z], ...] in m. |
| `roads[].pts[]` | `array<number>` | - | - | One point. |
| `roads[].pts[][]` | `number` | - | - | A coordinate, in m. |
| `roads[].hw` | `number` | `7.0` | - | Half its width, in m. |
| `farms` | `int` | `0` | - | How many farmsteads to scatter. |
| `basin` | `any` | - | - | Not read by the game (a note / leftover). |
| `basin.x` | `any` | - | - | Not read by the game (a note / leftover). |
| `basin.z` | `any` | - | - | Not read by the game (a note / leftover). |
| `basin.r` | `any` | - | - | Not read by the game (a note / leftover). |
| `barren` | `any` | - | - | Not read by the game (a note / leftover). |
| `barren.<key>` | `any` | - | - | Not read by the game (a note / leftover). |
| `barren.<key>[]` | `any` | - | - | Not read by the game (a note / leftover). |
| `search_and_destroy` | `any` | - | - | Not read by the game (a note / leftover). |
| `army_dressing` | `any` | - | - | Not read by the game (a note / leftover). |

<a id="zones-layout"></a>

### Hive tunnel layouts: `data/zones/<id>_layout.json`

- **Path:** `data/zones/<id>_layout.json`
- **Status:** content
- **Patchable:** yes
- **Multiplayer key:** yes
- **New files:** yes
- **Read by:** `scripts/hive_tunnels.gd:_build`, `scripts/voxel_tunnels.gd:_build`, `scripts/tunnel_nav.gd:from_layout`, `scripts/tunnel_navmesh.gd`, `scripts/tunnel_swarm.gd`, `scripts/hive_defences.gd:setup`

A tunnel map's layout: the kit pieces placed, the open volumes, lights, gates and seals, the BETA route graph, the walkable floors, the sections drawn by sight, the Hive's defences and the Superior. A zone's tunnels.layout names it (hive_tunnels, hive_trunk, hive_voxel).

Notes:

- Generated by tools/gen_hive_tunnels.gd / tools/gen_hive_trunk.py / tools/gen_hive_voxel.py; the piece transforms, graph and floors must agree with each other, so hand edits beyond look, lights and gate hit points are risky.
- The voxel layout's binary files (voxel.sdf / floors / mesh) are read raw; see the zones-binary entry.

Example:

```json
{
  "look": {
    "fog": 0.0008,
    "ambient": 0.05
  }
}
```

| Key | Type | Default | Range | Meaning |
|---|---|---|---|---|
| `_<comment>` | `any` | - | - | A comment: not read. |
| `kit` | `res_path` | `"res://assets/hive/hive_tunnel_kit.glb"` | - | The tunnel pieces' model kit (.glb): every piece's mesh by name. |
| `pieces` | `array<object>` | required | - | Every tunnel piece placed: its mesh and frame. |
| `pieces[]` | `object` | - | - | One piece. |
| `pieces[].m` | `string` | required | - | The kit mesh's name (its _lod0 / _lod1 meshes are used). |
| `pieces[].x` | `vec3` | required | - | The piece's x axis (its rotation and scale). |
| `pieces[].x[]` | `number` | - | - | One component. |
| `pieces[].y` | `vec3` | required | - | The piece's y axis (its rotation and scale). |
| `pieces[].y[]` | `number` | - | - | One component. |
| `pieces[].z` | `vec3` | required | - | The piece's z axis (its rotation and scale). |
| `pieces[].z[]` | `number` | - | - | One component. |
| `pieces[].o` | `vec3` | required | - | The piece's origin, in m. |
| `pieces[].o[]` | `number` | - | - | One component, in m. |
| `pieces[].k` | `number` | `0.5` | - | The piece's rock tint, 0 to 1. |
| `pieces[].sec` | `int` | `-1` | - | The section it belongs to (drawn only when its section is in sight); -1 none. |
| `look` | `object` | - | - | The tunnels' light and draw distances. |
| `look.fog` | `number` | `0.0034` | - | Fog density. |
| `look.ambient` | `number` | `0.42` | - | Ambient light. |
| `look.lod0_end` | `number` | `900.0` | - | Big pieces' full mesh out to this many m. |
| `look.lod1_end` | `number` | `1400.0` | - | Pieces' simple mesh out to this many m. |
| `look.lamp_range` | `number` | `380.0` | - | The TSF lamp's range, in m. |
| `look.lamp_energy` | `number` | `21.0` | - | The TSF lamp's strength. |
| `look.lamp_angle` | `number` | `36.0` | - | The TSF lamp's cone, in degrees. |
| `look.fill_range` | `number` | `90.0` | - | The fill light's range, in m. |
| `look.fill_energy` | `number` | `2.0` | - | The fill light's strength. |
| `look.material` | `string` | `""` | one of `trunk`, `voxel` | The rock material: "trunk" (the trunk tunnels) or "voxel"; anything else the plain tunnels'. |
| `look.lod_end` | `array<number>` | - | - | Voxel caves: where each mesh LOD ends, in m (3 values). |
| `look.lod_end[]` | `number` | - | - | A distance, in m. |
| `vols` | `array<object>` | - | - | The open volumes (what counts as inside the tunnel: floors and walls for walking, rounds and the camera). |
| `vols[]` | `object` | - | - | One volume; t picks its shape. |
| `vols[].t` | `string` | - | one of `seg`, `room`, `well` | Its shape: seg (a tube a to b), room, well. |
| `vols[].a` | `vec3` | - | - | seg: its start [x, y, z] m. |
| `vols[].a[]` | `number` | - | - | One component. |
| `vols[].b` | `vec3` | - | - | seg: its end [x, y, z] m. |
| `vols[].b[]` | `number` | - | - | One component. |
| `vols[].c` | `vec3` | - | - | room / well: its centre [x, y, z] m. |
| `vols[].c[]` | `number` | - | - | One component. |
| `vols[].r` | `number` | - | - | Radius, in m. |
| `vols[].r2` | `number` | - | - | seg: the radius at b, in m. |
| `vols[].rf` | `number` | - | - | Floor radius, in m. |
| `vols[].rw` | `number` | - | - | Wall radius, in m. |
| `vols[].h` | `number` | - | - | Height, in m. |
| `vols[].w` | `number` | - | - | Width, in m. |
| `vols[].l` | `number` | - | - | Length, in m. |
| `vols[].y0` | `number` | - | - | Bottom, in m. |
| `vols[].y1` | `number` | - | - | Top, in m. |
| `vols[].fy` | `number` | - | - | Floor offset at a, in m. |
| `vols[].fy2` | `number` | - | - | Floor offset at b, in m. |
| `vols[].floor` | `bool` | `true` | - | Has a floor to walk on (default true). |
| `vols[].flat` | `bool` | - | - | A flat floor. |
| `vols[].hole` | `number` | - | - | A hole in the floor, radius m. |
| `vols[].yaw` | `number` | - | - | Its turn, in degrees. |
| `vols[].sec` | `int` | - | - | Its section. |
| `solids` | `array<object>` | `[]` | - | Solid columns inside the tunnels (rounds and TSFs stop on them): {c [x, z], r, y0, y1}. |
| `solids[]` | `object` | - | - | One column. |
| `solids[].c` | `array<number>` | required | - | [x, z] in m. |
| `solids[].c[]` | `number` | - | - | A coordinate, in m. |
| `solids[].r` | `number` | required | - | Radius, in m. |
| `solids[].y0` | `number` | required | - | Bottom, in m. |
| `solids[].y1` | `number` | required | - | Top, in m. |
| `solid_rounds` | `bool` | `false` | - | Rounds stop on the solids too. |
| `lights` | `array<object>` | `[]` | - | Lights placed in the tunnels. |
| `lights[]` | `object` | - | - | One light. |
| `lights[].p` | `vec3` | required | - | Where, [x, y, z] m. |
| `lights[].p[]` | `number` | - | - | One component. |
| `lights[].range` | `number` | required | - | Its range, in m. |
| `lights[].kind` | `string` | `"glow"` | one of `glow`, `daylight`, `shaft`, `green`, `blue`, `teal` | Its kind: glow (default), daylight, shaft, green, blue, teal. |
| `lights[].k` | `number` | `0.5` | - | Its strength, 0 to 1. |
| `lights[].sec` | `int` | `-1` | - | Its section. |
| `caps` | `array<object>` | `[]` | - | Caps (seals) over openings: {p, n, r, machines, gate}; a cap with "gate" is that gate's breakable seal. |
| `caps[]` | `object` | - | - | One cap. |
| `caps[].p` | `vec3` | - | - | Its centre [x, y, z] m. |
| `caps[].p[]` | `number` | - | - | One component. |
| `caps[].n` | `vec3` | - | - | Its facing (normal). |
| `caps[].n[]` | `number` | - | - | One component. |
| `caps[].r` | `number` | - | - | Radius, in m. |
| `caps[].machines` | `bool` | - | - | Blocks TSFs too (else only rounds). |
| `caps[].gate` | `int` | - | - | The gate (gates[] index) it seals. |
| `gates` | `array<object>` | `[]` | - | Gates (sealers) that open when shot: their closed and open meshes, hit points and the graph edge they shut. |
| `gates[]` | `object` | - | - | One gate. |
| `gates[].hp` | `int` | `-1` | - | Hit points (-1: never opens). |
| `gates[].edge` | `int` | - | - | The graph edge it shuts while closed (the BETA route round it). |
| `gates[].sec` | `int` | `-1` | - | Its section. |
| `gates[].closed` | `object` | - | - | The closed mesh: {m, o, x, y, z, k} like a piece. |
| `gates[].closed.m` | `string` | - | - | Kit mesh name. |
| `gates[].closed.o` | `vec3` | - | - | Origin (o) or axis (x, y, z). |
| `gates[].closed.o[]` | `number` | - | - | One component. |
| `gates[].closed.x` | `vec3` | - | - | Origin (o) or axis (x, y, z). |
| `gates[].closed.x[]` | `number` | - | - | One component. |
| `gates[].closed.y` | `vec3` | - | - | Origin (o) or axis (x, y, z). |
| `gates[].closed.y[]` | `number` | - | - | One component. |
| `gates[].closed.z` | `vec3` | - | - | Origin (o) or axis (x, y, z). |
| `gates[].closed.z[]` | `number` | - | - | One component. |
| `gates[].closed.k` | `number` | - | - | Rock tint. |
| `gates[].open` | `object` | - | - | The open mesh: {m, o, x, y, z, k} like a piece. |
| `gates[].open.m` | `string` | - | - | Kit mesh name. |
| `gates[].open.o` | `vec3` | - | - | Origin (o) or axis (x, y, z). |
| `gates[].open.o[]` | `number` | - | - | One component. |
| `gates[].open.x` | `vec3` | - | - | Origin (o) or axis (x, y, z). |
| `gates[].open.x[]` | `number` | - | - | One component. |
| `gates[].open.y` | `vec3` | - | - | Origin (o) or axis (x, y, z). |
| `gates[].open.y[]` | `number` | - | - | One component. |
| `gates[].open.z` | `vec3` | - | - | Origin (o) or axis (x, y, z). |
| `gates[].open.z[]` | `number` | - | - | One component. |
| `gates[].open.k` | `number` | - | - | Rock tint. |
| `graph` | `object` | - | - | The BETA's route graph through the tunnels (scripts/tunnel_nav.gd). |
| `graph._<comment>` | `any` | - | - | A comment: not read. |
| `graph.axis_k` | `number` | `0.6` | - | How strongly BETA keep to the tunnel's axis. |
| `graph.walls_n` | `int` | `0` | - | Wall samples per edge point. |
| `graph.verts` | `array<object>` | required | - | Graph vertices: {p [x, y, z], n node index or -1}. |
| `graph.verts[]` | `object` | - | - | One vertex. |
| `graph.verts[].p` | `vec3` | required | - | Where, in m. |
| `graph.verts[].p[]` | `number` | - | - | One component. |
| `graph.verts[].n` | `int` | required | - | The node it belongs to (-1 none). |
| `graph.nodes` | `array<object>` | required | - | Graph nodes (hubs, caverns, the gate): {id, kind, c, k, ports, well}. |
| `graph.nodes[]` | `object` | - | - | One node. |
| `graph.nodes[].id` | `string` | - | - | Its id (tunnel swarm waves name it). |
| `graph.nodes[].kind` | `string` | - | - | Its kind (gate, hub_*, cavern_*, ...). |
| `graph.nodes[].c` | `vec3` | - | - | Its centre, in m. |
| `graph.nodes[].c[]` | `number` | - | - | One component. |
| `graph.nodes[].k` | `number` | - | - | Its tint. |
| `graph.nodes[].ports` | `array<int>` | - | - | Its vertices that lead out. |
| `graph.nodes[].ports[]` | `int` | - | - | A vertex index. |
| `graph.nodes[].well` | `array<number>` | - | - | A well's [x, z, r, y0, y1] (default all 0). |
| `graph.nodes[].well[]` | `number` | - | - | One value. |
| `graph.edges` | `array<object>` | required | - | Graph edges between vertices. |
| `graph.edges[]` | `object` | - | - | One edge. |
| `graph.edges[].a` | `int` | required | - | From vertex. |
| `graph.edges[].b` | `int` | required | - | To vertex. |
| `graph.edges[].t` | `string` | required | one of `bore`, `chamber`, `climb` | bore, chamber or climb. |
| `graph.edges[].rmin` | `number` | required | - | Narrowest radius, in m. |
| `graph.edges[].pts` | `array<array>` | required | - | Its centre line [[x, y, z], ...] m. |
| `graph.edges[].pts[]` | `vec3` | - | - | One point. |
| `graph.edges[].pts[][]` | `number` | - | - | One component. |
| `graph.edges[].node` | `int` | - | - | The node it runs through (-1 none). |
| `graph.edges[].size` | `string` | - | one of `n`, `m`, `w` | n, m or w (narrow, medium, wide; default m). |
| `graph.edges[].rad` | `array<number>` | - | - | Radius at each point, in m. |
| `graph.edges[].rad[]` | `number` | - | - | A radius. |
| `graph.edges[].modes` | `array<int>` | - | - | Movement mode at each point. |
| `graph.edges[].modes[]` | `int` | - | - | A mode. |
| `graph.edges[].open` | `array<int>` | - | - | Open-sided flags per point. |
| `graph.edges[].open[]` | `int` | - | - | A flag. |
| `graph.edges[].walls` | `array<number>` | - | - | Wall distances per point. |
| `graph.edges[].walls[]` | `number` | - | - | A distance. |
| `graph.edges[].len` | `number` | - | - | Its length, in m. |
| `graph.edges[].rmax` | `number` | - | - | Widest radius, in m. |
| `graph.spawns` | `array<object>` | required | - | Where BETA can come out: {kind, node, v, p, dir, piece, k}. |
| `graph.spawns[]` | `object` | - | - | One spawn. |
| `graph.spawns[].kind` | `string` | - | - | mouth, skin_* ... (a wave's "from" picks). |
| `graph.spawns[].node` | `int` | - | - | Its node. |
| `graph.spawns[].v` | `int` | - | - | Its vertex. |
| `graph.spawns[].p` | `vec3` | - | - | Where, in m. |
| `graph.spawns[].p[]` | `number` | - | - | One component. |
| `graph.spawns[].dir` | `vec3` | - | - | The way out. |
| `graph.spawns[].dir[]` | `number` | - | - | One component. |
| `graph.spawns[].piece` | `string` | - | - | The piece's mesh (reference). |
| `graph.spawns[].k` | `number` | - | - | Its tint (reference). |
| `graph.sizes` | `object` | - | - | Tunnel size classes by letter. |
| `graph.sizes.<size>` | `object` | - | - | One size class: {name, r}. |
| `graph.sizes.<size>.name` | `string` | - | - | Its name. |
| `graph.sizes.<size>.r` | `number` | - | - | Its radius, in m. |
| `graph.names` | `object` | - | - | Node names to node indices. |
| `graph.names.<name>` | `int` | - | - | A node index. |
| `nav` | `object` | - | - | Walkable floors per section for the TSF navmesh (scripts/tunnel_navmesh.gd). |
| `nav._<comment>` | `any` | - | - | A comment: not read. |
| `nav.clear` | `number` | - | - | Not read by the game (a note / leftover). (written by the layout tool for reference) |
| `nav.sections` | `array<object>` | - | - | One floor region per section: {name, verts, polys}. |
| `nav.sections[]` | `object` | - | - | One region. |
| `nav.sections[].name` | `string` | - | - | The section's name. |
| `nav.sections[].verts` | `array<array>` | - | - | Floor vertices [[x, y, z], ...] m. |
| `nav.sections[].verts[]` | `vec3` | - | - | One vertex. |
| `nav.sections[].verts[][]` | `number` | - | - | One component. |
| `nav.sections[].polys` | `array<array>` | - | - | Floor polygons as vertex index lists. |
| `nav.sections[].polys[]` | `array<int>` | - | - | One polygon. |
| `nav.sections[].polys[][]` | `int` | - | - | A vertex index. |
| `sections` | `array<object>` | - | - | The tunnel's sections (drawn only when in sight): {name, from, into, pieces}. |
| `sections[]` | `object` | - | - | One section. |
| `sections[].name` | `string` | - | - | Its name (log, nav test). |
| `sections[].from` | `string` | - | - | Not read by the game (a note / leftover). (written by the layout tool for reference) |
| `sections[].into` | `string` | - | - | Not read by the game (a note / leftover). (written by the layout tool for reference) |
| `sections[].pieces` | `array<int>` | - | - | Not read by the game (a note / leftover). (written by the layout tool for reference) |
| `sections[].pieces[]` | `int` | - | - | Not read by the game (a note / leftover). (written by the layout tool for reference) |
| `pvs` | `array<array>` | `[]` | - | Per section: the sections seen from it (only those are drawn). |
| `pvs[]` | `array<int>` | - | - | One section's visible list. |
| `pvs[][]` | `int` | - | - | A section index. |
| `sec_next` | `array<array>` | `[]` | - | Per section: its neighbours. |
| `sec_next[]` | `array<int>` | - | - | One section's neighbours. |
| `sec_next[][]` | `int` | - | - | A section index. |
| `ports` | `object` | - | - | Named openings of the sections ("outer.in", "core.out", ...): {p, th, v}. The lead path aims at core.out (or deep.out) when there's no lead_to. |
| `ports.<section>` | `object` | - | - | The part of an opening's name before its dot: an opening's key is one string with a dot in it ("outer.in", "core.out"). |
| `ports.<section>.<end>` | `object` | - | - | One opening, keyed "`<section>.<end>`" as one string ("outer.in"). Read: outer.in, core.out (else deep.out) and side.out. |
| `ports.<section>.<end>.p` | `vec3` | - | - | Where, in m. |
| `ports.<section>.<end>.p[]` | `number` | - | - | One component. |
| `ports.<section>.<end>.th` | `number` | - | - | Not read by the game (a note / leftover). (written by the layout tool for reference) |
| `ports.<section>.<end>.v` | `int` | - | - | Not read by the game (a note / leftover). (written by the layout tool for reference) |
| `lead_to` | `vec3` | - | - | Where the lead path guides the player, [x, y, z] m (default: ports core.out). |
| `lead_to[]` | `number` | - | - | One component. |
| `core_room` | `object` | - | - | The core room: {c [x, y, z], r}. |
| `core_room.c` | `vec3` | - | - | Its centre, in m. |
| `core_room.c[]` | `number` | - | - | One component. |
| `core_room.r` | `number` | - | - | Its radius, in m. |
| `defences` | `array<object>` | `[]` | - | The Hive's own defences in the tunnels: pustules and turrets (tentacles). |
| `defences[]` | `object` | - | - | One defence. |
| `defences[].kind` | `string` | required | one of `pustule`, `turret` | pustule, or anything else a turret. |
| `defences[].p` | `vec3` | required | - | Where, in m. |
| `defences[].p[]` | `number` | - | - | One component. |
| `defences[].prop` | `int` | required | - | The props[] index of its mesh. |
| `defences[].sec` | `int` | `-1` | - | Its section. |
| `defences[].h` | `number` | - | - | Not read by the game (a note / leftover). (written by the layout tool for reference) |
| `superior` | `object` | - | - | The Superior (the Hive's core) with its tentacles: {p, r, h, sec}. |
| `superior.p` | `vec3` | - | - | Where, in m. |
| `superior.p[]` | `number` | - | - | One component. |
| `superior.r` | `number` | - | - | Its radius, in m. |
| `superior.h` | `number` | - | - | Its height, in m. |
| `superior.sec` | `int` | - | - | Its section. |
| `props` | `array<object>` | `[]` | - | Props placed in the tunnels: {m, o, x, y, z, k, sec, big}. |
| `props[]` | `object` | - | - | One prop. |
| `props[].m` | `string` | required | - | The props kit's mesh name. |
| `props[].o` | `vec3` | required | - | Origin (o) or axis (x, y, z). |
| `props[].o[]` | `number` | - | - | One component. |
| `props[].x` | `vec3` | required | - | Origin (o) or axis (x, y, z). |
| `props[].x[]` | `number` | - | - | One component. |
| `props[].y` | `vec3` | required | - | Origin (o) or axis (x, y, z). |
| `props[].y[]` | `number` | - | - | One component. |
| `props[].z` | `vec3` | required | - | Origin (o) or axis (x, y, z). |
| `props[].z[]` | `number` | - | - | One component. |
| `props[].k` | `number` | `0.0` | - | Its tint. |
| `props[].sec` | `int` | `-1` | - | Its section. |
| `props[].big` | `bool` | `false` | - | A big prop (drawn further out). |
| `props_kits` | `array<string>` | `[]` | - | The props' model kits (.glb). |
| `props_kits[]` | `res_path` | - | - | One kit. |
| `holes` | `array<object>` | `[]` | - | Holes in the walls BETA can come out of: {p, n, floor, side}. |
| `holes[]` | `object` | - | - | One hole. |
| `holes[].p` | `vec3` | - | - | Where, in m. |
| `holes[].p[]` | `number` | - | - | One component. |
| `holes[].n` | `vec3` | - | - | Its facing. |
| `holes[].n[]` | `number` | - | - | One component. |
| `holes[].floor` | `number` | - | - | The floor height there, in m. |
| `holes[].side` | `int` | - | - | Which side (+1 / -1). |
| `prof` | `array<number>` | `[]` | - | The trunk's cross-section profile (wall distance per angle). |
| `prof[]` | `number` | - | - | One value. |
| `prof_r` | `number` | `1.0` | - | The profile's scale, in m. |
| `voxel` | `object` | - | - | Voxel caves: the baked binary files and the tile grid. |
| `voxel.sdf` | `res_path` | required | - | The distance field file (magic HVS2). |
| `voxel.floors` | `res_path` | required | - | The floor heights file (magic HVF2). |
| `voxel.mesh` | `res_path` | required | - | The cave meshes file (magic HVM2). |
| `voxel.tile` | `number` | required | - | Tile size, in m. |
| `voxel.lo` | `vec3` | required | - | The tile grid's low corner, in m. |
| `voxel.lo[]` | `number` | - | - | One component. |
| `voxel.tiles` | `array<array>` | required | - | The tiles that exist, [i, j, k] each. |
| `voxel.tiles[]` | `array<int>` | - | - | One tile. |
| `voxel.tiles[][]` | `int` | - | - | A tile index. |
| `R` | `number` | - | - | Not read by the game (a note / leftover). (written by the layout tool for reference) |
| `gate` | `string` | - | - | Not read by the game (a note / leftover). (written by the layout tool for reference) |
| `seed` | `int` | - | - | Not read by the game (a note / leftover). (written by the layout tool for reference) |
| `mouths` | `array<object>` | - | - | Not read by the game (a note / leftover). (written by the layout tool for reference) |
| `mouths[]` | `object` | - | - | Not read by the game (a note / leftover). (written by the layout tool for reference) |
| `mouths[].at` | `vec3` | - | - | Not read by the game (a note / leftover). (written by the layout tool for reference) |
| `mouths[].at[]` | `number` | - | - | Not read by the game (a note / leftover). (written by the layout tool for reference) |
| `mouths[].piece` | `int` | - | - | Not read by the game (a note / leftover). (written by the layout tool for reference) |
| `stats` | `object` | - | - | Not read by the game (a note / leftover). (written by the layout tool for reference) |
| `stats.<stat>` | `any` | - | - | Not read by the game (a note / leftover). (written by the layout tool for reference) |
| `stats.<stat>[]` | `any` | - | - | Not read by the game (a note / leftover). (written by the layout tool for reference) |
| `stats.<stat>.<key>` | `any` | - | - | Not read by the game (a note / leftover). (written by the layout tool for reference) |

<a id="operations-game-operation"></a>

### Game operations (CUSTOM MISSIONS): `data/operations/<id>.json`

- **Path:** `data/operations/<id>.json`
- **Status:** mod
- **Patchable:** yes
- **Multiplayer key:** no (Mods.LOCAL_ONLY)
- **New files:** yes
- **Read by:** `scripts/custom_missions/variant.gd:load_doc`, `scripts/custom_missions/variant.gd:validate`, `scripts/custom_missions/variant.gd:check`, `scripts/custom_missions/variant.gd:roll_for`, `scripts/custom_missions/variant.gd:apply`, `scripts/custom_missions/variant.gd:files`, `scripts/custom_missions/placements.gd:check_shape`, `scripts/custom_missions/placements.gd:check_targets`, `scripts/custom_missions/placements.gd:check_events`, `scripts/custom_missions/placements.gd:apply`, `scripts/story_events.gd:setup`, `scripts/story_events.gd:tick`, `scripts/story_events.gd:_holds`, `scripts/story_events.gd:_do`, `scripts/op_respawn.gd:setup`, `scripts/pvp_match.gd:setup`, `scripts/op_herds.gd:setup`, `scripts/main_core.gd:_formation_flanks`, `scripts/custom_missions/operations_page.gd:_files`, `scripts/custom_missions/mission_job.gd:check_operation`
- **Docs:** `tools/mission_kit/OPERATIONS.md`, `tools/mission_kit/kit_README.md`, `tools/mission_kit/kit_AGENTS.md`, `docs/MODDING.md#a-squads-style`

A game operation: one of the game's own sortie missions (THE SEAWALL, LINE CULL, LASERJAGD - HORDE ...) on one of its maps, with a short list of changes, placed units and events. CUSTOM MISSIONS on the main menu lists the player's own files (`user://operations/<title>.json`, written by DEVELOPER MENU > MISSION BUILDER or by hand) and then every data/operations/*.json: a mod's under FROM YOUR MODS, the game's under EXAMPLES. The MISSION BOARD's CUSTOM MISSIONS tab lists the same ones for a wing. It flies on the mission's own systems, off the record.

Notes:

- Where they're read: CUSTOM MISSIONS lists user://operations/*.json (the player's, %APPDATA%\Godot\app_userdata\NDIV\operations) first, then data/operations/*.json (a loaded mod's under FROM YOUR MODS, the game's under EXAMPLES); SAVE writes an example's copy to user://operations. A mod adds an operation by shipping data/operations/&lt;new id>.json; `data/custom_missions/<mod_id>/` is NOT read for operations.
- Checked as the file opens and before each flight (Variant.check): the shape, then every unit id, group, beat and radio line against the compiled mission; the first problem is shown in one line and the operation can't fly. Nothing is clamped silently except hold_s (300-3600) and kill_goal (0-99) at apply.
- A key the game doesn't know is refused, not ignored: at the top level only _ comments are allowed; place and events next to changes (not inside) are refused too.
- Which changes a mission offers comes from Variant.capabilities (its sortie packs and `data/sorties/<type>/variant.json`): a change the mission doesn't offer is refused whatever its value. wave_* need a wave director (same as endless).
- Multiplayer: the host sends the rolled operation in the prime (SortieGen roll variant), so guests don't need the file, and since 0.8.0 a mod's data/operations files aren't part of the join key. What the mission uses from the mod (BETA, guns, radio lines, a pack's sounds) still is.
- With respawns 0 and no pvp no FCP is built at all (OpRespawn, the only thing that builds FCPs, only exists with respawns on).
- Off the record: no campaign progress, awards or pilot deaths. A win gives XP by its grade and your own kills (`data/pilot_ranks.json` "custom_xp"). It pays commissary credits by your own kills (`data/sortie_payout.json` "custom") and the drops of its grade for a win; WATCH pays nothing.
- The mission's own ids (`ally:<name>`, `herd:<n>`, `defence:<n>`), beats, groups, paces, places and voiced lines are listed per mission in `tools/mission_kit/operations/<base>.json` (seed 1).
- The events format is the story's own 'events' (scripts/story_events.gd); the operation's win / lose go to the mission's win_beat / lose_beat (`data/sorties/<type>/variant.json`, defaults @stage:rtb / rtb_abort).
- chance and one_of go by a number rolled at each launch (whatever seed says) and sent with the sortie's roll, so every machine picks the same.
- Event action say: [0] "say", [1] line id (a cp_op_ line or one of the mission's own voiced lines), [2] delay s (optional), [3] expires after s (optional): queued on the radio. (scripts/story.gd:_cue)
- Event action urgent: [0] "urgent", [1] line id: the line cuts in at once. (scripts/story.gd:_cue)
- Event action objective: [0] "objective", [1] the HUD objective (capitals), [2] key line (optional), [3] note (optional). (scripts/story.gd:_cue)
- Event action wake: [0] "wake", [1] BETA group (the sheet's groups, or `op_<id>` of your herd or laser group): wakes it now. (scripts/story.gd:_cue)
- Event action advance: [0] "advance", [1] BETA group, [2] to: a place name, [x, z] or "flight", [3] speed m/s (18), [4] start this far out m, [5] stop this far short m; without [2] it does nothing. (scripts/story.gd:_cue)
- Event action release: [0] "release", [1] `op_<id>` of a placed reserve herd: it forms up at its point and comes in (or keeps its orders). (scripts/story_events.gd:_do)
- Event action raise: [0] "raise", [1] `op_<id>` of a placed Heavy Laser-class or Fort-class of yours with reserve true: it comes up at its spot (a Fort-class group all of it), on every machine on the host's word (scripts/op_strains.gd).
- Event action ally_spawn: [0] "ally_spawn", [1] `op_<id>` of a placed reserve unit, or one of the mission's own reserves (THE SEAWALL's a10), which brings its radio calls with it. (scripts/story_sortie.gd:cue)
- Event action tsf_spawn: [0] "tsf_spawn", [1] `op_<id>` of a placed enemy_tsf group with reserve true: it flies in at its point. (scripts/tsf_fight.gd:cue)
- Event action teleport: [0] "teleport", [1] `op_<id>` of a placed herd or laser group, [2] [x, z] in m within 13000, [3] optional height 20 to 2000 m: everyone alive in it is there at once, falling from that height if given. A reserve not released yet isn't moved. (scripts/beta_drop.gd:teleport)
- Event action mark: [0] "mark", [1] [x, z] or "`ally:op_<id>`" (the mark goes along with it), [2] its name (optional), [3] ring in m (optional); unmark takes it away. (scripts/story_events.gd:_do)
- Event action ally_order: [0] "ally_order", [1] allied unit name without ally: (`op_<id>` or the mission's own), [2] hold, advance, retreat or patrol (a convoy of yours: drive or stop), [3] place (optional). (scripts/story_sortie.gd:cue)
- Event action supply_drop: [0] "supply_drop", [1] place or "flight" (default), [2] rockets (optional), [3] {"delay": s} (optional); missions with a supply system only. (scripts/resupply.gd:cue)
- Event action barrage: [0] "barrage", [1] artillery unit name, [2] place or [x, z], [3] radius m, [4] seconds; the bare ["barrage"] (as the MAP page writes it) does nothing. (scripts/story_sortie.gd:cue)
- Event action bombers: [0] "bombers", [1] BETA group to bomb, [2] ETA s; once a mission; the bare ["bombers"] (as the MAP page writes it) does nothing. (scripts/story_sortie.gd:cue)
- Event action alarm: [0] "alarm", [1] a sound path the mission's own beats already use, [2] dB, [3] full s, [4] dB after, [5] length s; bare it does nothing. (scripts/story_music.gd:_alarm_start)
- Event action music: [0] "music", [1] an imported track under res://audio/ or a pack file `res://data/custom_missions/<mod_id>/audio/<file>`, [2] from s, [3] loop from s, [4] loop to s (0: the whole track), [5] dB; missing numbers are 0. (scripts/story_events.gd:setup)
- Event action music_out: [0] "music_out", [1] fade s (default 4): the track fades and the mission's own music comes back. (scripts/story_events.gd:_do)
- Event action win/lose: [0] "win" (the mission's own way home) or "lose" (its withdrawal); the first ending fired counts. (scripts/story_events.gd:_do)
- Event action packsay: [0] "packsay", [1] speaker (CP, @`<id>` for one of changes.radio.speakers or a ready-made one, or a name, 12 letters shown), [2] caption 1-200 letters, [3] `own:<id>` of one of the mission's sounds or a pack clip path (optional), [4] urgent true/false (optional). (scripts/custom_missions/pack_audio.gd:say)
- Event action pilotsay: [0] "pilotsay", [1] one of the pilots' general lines (data/pilot_pool.json lines "`pl_<x>.a`", named without the .a): one of the flight's AI pilots says it. (scripts/pilot_says.gd:say)
- Event action sound: [0] "sound", [1] pack clip path, [2] place name or [x, z] (none: plays in the cockpit), [3] dB -40 to 12 (default 0); at most 6 at once. (scripts/custom_missions/pack_audio.gd:sound)
- Event action waves: [0] "waves", [1] one of changes.director.sets, `op_<id>` of a placed generator or "mission" (the mission's own waves), [2] "on" (a set starts afresh: its first wave after its first s, its waves counted again; already running, it runs on) or "off" (nothing new comes from it): from now on, the waves already out go on. The MAP page's SWITCH WAVES. (scripts/wave_director.gd:set_waves)

Example:

```json
{
  "format": "ndiv.variant.1",
  "title": "THE SEAWALL: RELIEF",
  "base": "seawall",
  "zone": "seawall",
  "seed": "fresh",
  "changes": {
    "breach": false,
    "hold_s": 900,
    "place": {
      "add": {
        "relief": {
          "kind": "ally",
          "type": "mbt",
          "at": [
            0,
            -8300
          ],
          "count": 6,
          "from": [
            300,
            -6800
          ],
          "reserve": true
        }
      }
    },
    "events": [
      {
        "id": "relief_in",
        "when": {
          "reached": "town_hold",
          "t": 180
        },
        "do": [
          [
            "say",
            "cp_op_armour_coming"
          ],
          [
            "ally_spawn",
            "op_relief"
          ]
        ]
      }
    ]
  }
}
```

| Key | Type | Default | Range | Meaning |
|---|---|---|---|---|
| `_<comment>` | `any` | - | - | A comment: not read. Allowed at the file's top level only (inside changes, place and events any unknown key is refused). |
| `format` | `string` | required | one of `ndiv.variant.1` | Marks the file as a game operation. |
| `title` | `string` | required | - | The name in the list and on the loading screen, 1 to 60 characters; also the saved file's name. |
| `author` | `string` | `""` | - | The maker's name, up to 32 characters: shown with the mission (CUSTOM MISSIONS, the mission board). |
| `briefing` | `string` | `""` | - | The maker's own briefing, up to 600 characters and 8 lines (\n between them): CUSTOM MISSIONS and the mission board show it, and the briefing room says it a line at a time, before the mission's own. |
| `base` | `id` | required | one of `seawall`, `line_cull`, `incursion`, `hunt_laser_horde`, `hive_landing_horde`, `sado_island`, `ashfall_city`, `open_asagiri`, `open_coast`, `open_dustbowl`, `open_hive_naval`, `open_kitayama`, `open_kunihara`, `open_sakaigawa`, `open_seawall`, `open_takane` | The mission it is made from: any `data/missions/<id>.json` with a sortie type that isn't dev or obsolete (a mod's new sortie mission becomes a base too). |
| `zone` | `id` | required | one of `seawall`, `sakaigawa`, `kunihara`, `kitayama`, `coast`, `hive_naval`, `sado`, `ashfall` | The map it flies on: one of that mission's own maps. |
| `grade` | `string` | `""` | one of `C`, `B`, `A`, `S` | Difficulty, one of that mission's grades (C easiest, S hardest); left out or empty: the mission's default grade. |
| `seed` | `string` or `int` | `"fresh"` | - | Any text ("fresh") rolls the mission anew each flight; a whole number flies the same roll every time (needed to move or remove the mission's own units). |
| `changes` | `object` | `{}` | - | The changes; empty or left out flies the mission as the game does. Only keys listed here are accepted. |
| `changes.breach` | `bool` | `true` | - | false: no scripted breach, the wall can't be broken (THE SEAWALL only); needs hold_s or no_end with it. |
| `changes.hold_s` | `number` | - | 300 to 3600 | Hold out this many s with a countdown, then the mission's own ending; the range is the mission's own (THE SEAWALL 600-3600 s), and with a breach it needs breach false. |
| `changes.no_end` | `bool` | `false` | - | true: hold with no clock and no scripted end, until the flight withdraws or dies; not with hold_s. |
| `changes.endless` | `bool` | `false` | - | true: the wave director never runs out of waves (missions with a wave director only). |
| `changes.lasers` | `bool` | `true` | - | false: no Laser-class of the mission's own, and their briefing words and radio calls go; placed ones stay. |
| `changes.heavy_lasers` | `bool` | `true` | - | false: no Heavy Laser-class of the mission's own; left out it follows lasers (so lasers false alone removes both). |
| `changes.forts` | `bool` | `true` | - | false: no Fort-class of the mission's own (and their cues and lines); placed ones stay. |
| `changes.evac_all` | `bool` | `false` | - | true: the evacuation runs until the town is empty, with 6 spare buses (THE SEAWALL, with hold_s or no_end). |
| `changes.weather` | `string` | - | one of `clear`, `overcast`, `rain`, `storm`, `dusk`, `dusk_rain`, `fog` | Weather in place of the rolled one; left out: the mission's own. |
| `changes.time_of_day` | `string` | - | one of `dawn`, `day`, `dusk`, `night` | The time the mission is set at, with any weather; left out: the mission's own light. Looks only. |
| `changes.tunnel_start` | `string` | `"rim"` | one of `rim`, `tunnel` | BLACK MARROW only: the flight starts on the crater's rim, or inside the tunnels. |
| `changes.tunnel_beta` | `number` | `1` | 0 to 2 | BLACK MARROW only: how many BETA live in the tunnels; 0 none, 1 the mission's own. |
| `changes.tunnel_win` | `string` | `"superior"` | one of `superior`, `events` | BLACK MARROW only: the Superior's death wins it, or only an event's win. |
| `changes.tunnel_start` | `string` | `"rim"` | one of `rim`, `tunnel` | BLACK MARROW only: the flight starts on the crater's rim, or inside the tunnels. |
| `changes.tunnel_beta` | `number` | `1` | 0 to 2 | BLACK MARROW only: how many BETA live in the tunnels; 0 none, 1 the mission's own. |
| `changes.tunnel_win` | `string` | `"superior"` | one of `superior`, `events` | BLACK MARROW only: the Superior's death wins it, or only an event's win. |
| `changes.squad_style` | `string` | `"mid"` | one of `close`, `mid`, `ranged` | How close the player's AI wingmen fight: close about 140 m, mid 330 m, ranged 420 m; a custom pilot's own range wins. Only the word form (not a per-flight object). |
| `changes.respawns` | `int` | `0` | -1 to 99 | Arcade respawns per human pilot: a fresh TSF about 10 s after a loss at the nearest forward command post or respawn point, else the flight's start; -1 unlimited, 0 off. |
| `changes.pvp` | `string` | - | one of `teams`, `ffa` | PvP between the human pilots against the mission's BETA (no AI wingmen); always respawns (unlimited when respawns is left out); left out: co-op. |
| `changes.kill_goal` | `int` | `0` | 0 to 99 | With pvp: the first team or pilot to this many kills wins and the operation ends; 0 plays to the mission's own end. |
| `changes.takeover` | `bool` | `false` | - | Co-op only, needs a TSF flight of yours on the map: a pilot whose TSF is lost can take over a machine of the operation's own TSF flights (Tab picks, hold T takes it): in their own loadout, with the machine's damage and fuel. Each machine can be taken once; in multiplayer the host decides. With respawns too, whichever comes first. |
| `changes.insertion` | `string` | - | one of `orbital` | "orbital": the flight comes down from orbit at the type's landing zone (its variant.json "orbital") in place of its own start, or at the file's own "start" unit. The drop is played alone and online: in a wing everyone drops together and the mission starts when they are all down (a player still loading by then starts there on the ground). Co-op only: ignored with pvp. |
| `changes.director` | `object` | - | - | THE OPERATION'S OWN WAVES (any mission, any map; the MAP page's WAVES tab): wave sets of its own, run by the game's wave director alongside the mission's own waves, each started and stopped by itself (its start, events' waves action), and the mission's own waves on or off. A mission with no wave director of its own (ASHFALL, SADO ISLAND) gets one, so its BETA SPAWN points and reserve herds work too. |
| `changes.director.mission_waves` | `bool` | `true` | - | false: the mission's own waves don't come (its paces send nothing) till an event's ["waves", "mission", "on"]. Herds, hunts and the rest of the mission go on. |
| `changes.director.sets` | `object` | `{}` | at most 6 | Your own wave sets by name, at most 6, each running alongside the mission's own waves on its own clock. A name is 1 to 24 of a-z, 0-9 and _, never one of the mission's own paces, mission, on or off. Each keeps 2 to 5 formations ready off the map (max_alive / size + 1); all of them together at most 4000 BETA. |
| `changes.director.sets.<name>` | `object` | - | - | One wave set. Every field is optional (defaults below). With no spawn point of its own (or one with no pace) its waves come over the horizon on the mission's BETA side; a mission with no director of its own needs a spawn point for it. |
| `changes.director.sets.<name>.label` | `string` | - | - | Its name in the editor, at most 24 letters; none: its name in capitals. |
| `changes.director.sets.<name>.start` | `bool` | `true` | - | true: it starts when the fight does; false: it waits for an event's ["waves", "`<name>`", "on"]. |
| `changes.director.sets.<name>.size` | `int` | `300` | 10 to 800 | BETA in each wave. |
| `changes.director.sets.<name>.mix` | `string` | `"mixed"` | one of `light`, `mixed`, `heavy` | The waves' mix, as a herd's. |
| `changes.director.sets.<name>.tank` | `number` | - | 0 to 1 | Tank-class share 0 to 1 (0: none), as a herd's; the classes not set fill the rest. |
| `changes.director.sets.<name>.grappler` | `number` | - | 0 to 0.6 | Grappler-class share, as a herd's (the rest Tank-class). |
| `changes.director.sets.<name>.warrior` | `number` | - | 0 to 0.6 | Warrior-class share, as a herd's. |
| `changes.director.sets.<name>.destroyer` | `number` | - | 0 to 0.6 | Destroyer-class share, as a herd's. |
| `changes.director.sets.<name>.spread` | `number` | `1.0` | 0.4 to 3 | The waves' footprint, x their size's. |
| `changes.director.sets.<name>.classes` | `object` | - | - | A mod's own BETA classes (data/beta_kinds.json "classes") in it. |
| `changes.director.sets.<name>.classes.<class>` | `number` | - | 0 to 1 | That class's share of its BETA of the class it's based on. |
| `changes.director.sets.<name>.lasers` | `int` | `0` | 0 to 4 | Laser-class with each wave, on top of its size; out of sight and quiet till it's sent. |
| `changes.director.sets.<name>.first` | `number` | `20` | 0 to 900 | s from the set starting (the fight, or its event) to its first wave. |
| `changes.director.sets.<name>.every` | `number` | `60` | 10 to 900 | s between waves. |
| `changes.director.sets.<name>.waves` | `int` | `0` | 0 to 200 | Waves each time it's started, then it stops sending; 0: no end. |
| `changes.director.sets.<name>.max_alive` | `int` | `600` | 50 to 3000 | Its own BETA alive within 1.5 km of the target at most: past it the next wave waits. |
| `changes.director.sets.<name>.min_players` | `int` | - | 2 to 8 | The set is only there when at least this many players launched. Left out: always. |
| `changes.director.sets.<name>.max_total` | `int` | `0` | 0 to 6000 | Awake BETA on the whole map at most before the next wave goes (it waits for room for a wave); 0: no such limit. |
| `changes.director.sets.<name>.toward` | `string` or `array<number>` | `"flight"` | - | Where the waves go: "flight" (the human pilots, a wave each in turn, re-aimed every 10 s at the flight's machine nearest it, AI wingmen too, while it has a mass), [x, z] a map point, or "line" / "hold" (the mission's own, only where it has a director of its own). |
| `changes.director.sets.<name>.speed` | `number` | `15` | 6 to 40 | m/s the waves walk in at. |
| `changes.scale_players` | `int` | - | 1 to 8 | How many players it's built for: with fewer the herds, waves, generators and events' kills shrink, with more they grow (x the square root of players / this, 2 at most; no herd or wave shrinks under 300). Left out: the same for everyone. Counted at launch, without AI wingmen and watchers. |
| `changes.wing_speed` | `number` | - | 60 to 200 | m/s: the fastest the player's AI wingmen cruise holding formation. No limit with BETA within 1300 m, in a panic, going home or in HAF; an AI lead keeps to it on the mission's own routes. Left out: none. |
| `changes.active_cap` | `int` | - | 320 to 2000 | Most BETA fighting one by one at once, all mission long, over the paces' own active_cap; left out: the mission's own (320, or its paces'). Raise with caution: it costs CPU, and in multiplayer the host's PC does all of that work, so the host needs a good rig. |
| `changes.wave_size` | `number` | `1.0` | 0.5 to 2 | The wave director's waves this many x the mission's own size (its live caps grow with it). |
| `changes.wave_spread` | `number` | `1.0` | 0.4 to 3 | How spread out each wave is, x the mission's own (0.4 packed tight, 3 scattered). |
| `changes.wave_gap` | `number` | `1.0` | 0.5 to 2 | Time between waves, x the mission's own (0.5 twice as often). |
| `changes.wave_tank` | `number` | - | 0 to 1 | Tank-class share of every wave (0 none); the classes left out fill the rest in the mission's proportions; all shares together at most 1. |
| `changes.wave_grappler` | `number` | - | 0 to 0.6 | Grappler-class share of every wave; without wave_tank the three class shares together must stay at or under 0.95. |
| `changes.wave_warrior` | `number` | - | 0 to 0.6 | Warrior-class share of every wave. |
| `changes.wave_destroyer` | `number` | - | 0 to 0.6 | Destroyer-class share of every wave. |
| `changes.place` | `object` | - | - | What is added, moved or removed on the map (only add, update and remove are accepted). |
| `changes.place.add` | `object` | `{}` | - | New items by name, at most 64. |
| `changes.place.add.<id>` | `object` | - | - | One placed item; its name (letters, digits, underscores, no ':') becomes `op_<id>` for events. |
| `changes.place.add.<id>.kind` | `string` | required | one of `ally`, `herd`, `defence`, `spawn`, `laser`, `heavy`, `fort`, `fcp`, `flight`, `respawn`, `pod_drop`, `start`, `farp`, `supply`, `enemy_tsf`, `big`, `generator` | What it is (generator: a hole that keeps a herd of BETA round it, more coming up as they are killed, at most 8; big: a big BETA, a prototype for modders, at most 12; farp: a refit bay with no respawns, at most 4; enemy_tsf: a group of hostile TSFs, INTERCEPT's own, at most 12 machines in all; supply: a supply container or fuel tank there from the start, at most 8): allied ground unit, BETA herd, defence, wave spawn point, Laser-class group, Heavy Laser-class, Fort-class or forward command post, a friendly AI TSF flight (at most 2 flights placed), a respawn point (at most 8: with respawns on, a lost pilot's TSF comes out at the nearest respawn point or command post; nothing built there), or a pod drop point (at most 8: where AI pilots take an ejected pilot's pod, safe to set one down), or the start point (at most 1: the flight starts there in place of the mission's own start, and an orbital drop lands there). |
| `changes.place.add.<id>.at` | `array<number>` | required | -12999 to 12999 | Every kind: [x, z] in m from the map's middle, x east, z south, each within 13000. |
| `changes.place.add.<id>.type` | `string` | - | one of `mbt`, `ifv`, `spg`, `howitzer`, `mlrs`, `truck`, `jeep`, `a10` | ally (required there): the unit type; a10 are A-10 Thunderbolts standing 380 m apart. |
| `changes.place.add.<id>.min_players` | `int` | - | 2 to 8 | Every kind but spawn and start: it's only there when at least this many players launched. Left out: always. |
| `changes.place.add.<id>.count` | `int` | `1` | 1 to 2000 | ally 1-12 (default 1); herd 10-2000 (required); laser 1-32 (required); fort 1-3, 140 m apart (default 1); flight 2-4 (default 4); enemy_tsf 1-12 (default 4); generator 10-300 (required): how many it keeps round it. |
| `changes.place.add.<id>.face` | `number` | `0` | - | ally, heavy, fort, big, fcp, farp, supply, flight, respawn, start: facing in deg, 0 north, 90 east (heavy, fort and big left out: toward the flight's start). |
| `changes.place.add.<id>.service` | `string` | `"full"` | one of `full`, `none` | farp: full refuels, repairs and rearms whoever stands in its bay and lets them change loadout; none only stands there. |
| `changes.place.add.<id>.load` | `string` | `"rifles"` | one of `rifles`, `melee`, `fuel` | supply: a container with six rifles, one with a shield and two swords (both with magazines, pylon rounds and three quarters of a tank), or a fuel tank. |
| `changes.place.add.<id>.refill_s` | `number` | - | 30 to 1800 | supply: seconds from the first thing taken out of it until it is full again, as often as you like. Left out: used once. |
| `changes.place.add.<id>.facing` | `number` | `0` | - | defence: facing in deg, 0 north. |
| `changes.place.add.<id>.orders` | `string` | `"hold"` | one of `hold`, `advance`, `patrol`, `wait`, `escort`, `attack`, `convoy`, `route` | enemy_tsf: hold (default, landed at its point), patrol (round its route), route (along it once, gone at the end) or attack (at your flight); ally: convoy (drives its route once and stops at the end: mbt, ifv, spg, mlrs, truck, jeep), hold, advance (toward the BETA, stops about 900 m short) or patrol, default hold; herd: wait (default, asleep till a pilot is within 1.2 km), hold (awake at its point) or advance (walks route); flight: hold (default: stays and fights what comes), patrol (flies route round and round, setting down to fight what it meets), escort (flies with the player's flight) or attack (flies to the herd named by target and fights it). |
| `changes.place.add.<id>.route` | `array<any>` | - | - | herd with orders advance, flight with orders patrol, ally with orders convoy, enemy_tsf with orders patrol or route (required there); ally with orders patrol (optional): 1 to 8 [x, z] points. A herd's mass walks them in order at about 10 m/s from the start of the fight, holding at the last; a patrolling flight flies them round and round. |
| `changes.place.add.<id>.speed` | `number` | - | 2 to 200 | m/s. ally: the fastest it drives, on roads and off, 2 to 34, never over its own top speed (a truck, jeep or rocket launcher: its road_speed in data/allies.json, 30, 33.4 and 25) (not a howitzer or an A-10). flight on a patrol or an attack: its speed on the way, 60 to 200 (110 left out). |
| `changes.place.add.<id>.waits` | `bool` | `false` | - | ally with orders convoy: parked at its point until an event does ["ally_order", "`op_<id>`", "drive"]. |
| `changes.place.add.<id>.class` | `string` | `"PILOT"` | one of `ROOKIE`, `PILOT`, `VETERAN`, `ACE`, `KENSEI` | enemy_tsf: how good its pilots are. |
| `changes.place.add.<id>.beta` | `id` | - | - | big (required there): which big BETA, an id in data/beta_big.json (the game's or a mod's). |
| `changes.place.add.<id>.runs` | `bool` | `true` | - | enemy_tsf: with half of them or their leader down the rest run, and one 3.5 km clear of every TSF of yours got away; false: they fight to the last. |
| `changes.place.add.<id>.target` | `id` | - | - | flight with orders attack (required there, and only there): the id of a herd of yours that the flight flies to and fights. |
| `changes.place.add.<id>.ramp` | `object` | - | - | herd of yours, any orders: it grows once it is on. Every `every` seconds up to `add` more BETA join it while fewer than `max` are alive (the rest wait as a second formation stowed far out). |
| `changes.place.add.<id>.ramp.add` | `int` | - | 10 to 500 | BETA that join each time (required with ramp). |
| `changes.place.add.<id>.ramp.every` | `number` | - | 15 to 600 | Seconds between joinings (required with ramp). |
| `changes.place.add.<id>.ramp.max` | `int` | - | at most 2000 | The most alive at once: more than the herd's count, at most 2000 (required with ramp). |
| `changes.place.add.<id>.repeat_s` | `number` | - | 60 to 1800 | herd of yours, any orders: every so often a fresh copy forms at its point (its dead back whole, its route again). laser, heavy, fort of yours: this long after it's killed (a laser group: after its first loss), a fresh one at its spot, once no pilot is within 1.6 km (laser) or 2.5 km (heavy, fort) of the spot (scripts/op_strains.gd). |
| `changes.place.add.<id>.height` | `number` | - | 20 to 2000 | herd and laser of yours: it falls onto its point from this many m over the ground and lands unhurt: at the start of the fight, on its release (reserve), on its wake (a laser asleep), and each fresh copy of a herd (repeat_s). Left out: it comes on the ground. |
| `changes.place.add.<id>.rate` | `number` | - | 6 to 600 | generator (required there): how many BETA a minute come up while fewer than count are round it. |
| `changes.place.add.<id>.total` | `int` | - | 10 to 20000 | generator: how many come up in all after the first herd. Left out: no end. |
| `changes.place.add.<id>.off` | `bool` | `false` | - | generator: nothing there until an event does ["waves", "`op_<id>`", "on"]. |
| `changes.place.add.<id>.hole` | `bool` | `true` | - | generator: false draws no hole, for a place with an opening of its own. |
| `changes.place.add.<id>.reserve` | `bool` | `false` | - | ally, herd, heavy, fort and enemy_tsf of yours: kept off the map until an event brings it on (ally_spawn / release / raise / tsf_spawn `op_<id>`). |
| `changes.place.add.<id>.from` | `array<number>` | - | -12999 to 12999 | ally: [x, z] it drives in from in column before forming up at at (A-10s fly in). |
| `changes.place.add.<id>.mix` | `string` | `"mixed"` | one of `light`, `mixed`, `heavy` | herd: its class mix (light mostly Tank-class, heavy more Grappler- and Destroyer-class). |
| `changes.place.add.<id>.spread` | `number` | `1.0` | 0.4 to 3 | herd: how widely it's spread, x the usual for its size. |
| `changes.place.add.<id>.tank` | `number` | - | 0 to 1 | herd: Tank-class share (0 none); classes left out fill the rest. |
| `changes.place.add.<id>.grappler` | `number` | - | 0 to 0.6 | herd: Grappler-class share over the mix's (Tank-class fills the rest). |
| `changes.place.add.<id>.warrior` | `number` | - | 0 to 0.6 | herd: Warrior-class share. |
| `changes.place.add.<id>.destroyer` | `number` | - | 0 to 0.6 | herd: Destroyer-class share. |
| `changes.place.add.<id>.classes` | `object` | - | - | herd: A mod's own BETA classes (data/beta_kinds.json "classes") in it. |
| `changes.place.add.<id>.classes.<class>` | `number` | - | 0 to 1 | That class's share of its BETA of the class it's based on. |
| `changes.place.add.<id>.lasers` | `int` | `0` | 0 to 32 | herd: Laser-class with it on top of count (all placed Laser-class together at most 128; more than 32 cost frame rate on every player's PC, near or far). |
| `changes.place.add.<id>.prefab` | `string` | - | one of `strongpoint`, `bunker`, `pillbox`, `hmg`, `autocannon`, `heavy`, `mortar`, `rockets`, `mortar_battery`, `heavy_battery`, `command`, `ammo` | defence (required there): which defence. |
| `changes.place.add.<id>.pace` | `string` | `""` | - | spawn: one of the mission's director paces (its sheet's paces) or one of the operation's wave sets (changes.director.sets), or empty for all; waves form up at spawn points in turn. A wave set keeps to its own points (and those for all). |
| `changes.place.add.<id>.asleep` | `bool` | `false` | - | laser: true keeps it off the field until an event's wake `op_<id>`. big: true, it sleeps until a pilot is within 1.2 km. |
| `changes.place.add.<id>.awake` | `bool` | `false` | - | fort: true hunts from the start, or as soon as it arrives; left out or false, asleep until a pilot is within 1.2 km, one that arrives on an event too. The MISSION BUILDER writes true into every one put down there (at most 6 Fort-class, 4 Heavy Laser-class, 4 FCPs placed). |
| `changes.place.update` | `object` | `{}` | - | Fields changed on the mission's own items (`ally:<name>`, `herd:<n>`, `defence:<n>`, from the sheet; needs a fixed seed) or on your added ones. |
| `changes.place.update.<id>` | `object` | - | - | The fields to change on that item. |
| `changes.place.update.<id>.<field>` | `any` | - | one of `type`, `at`, `count`, `face`, `orders`, `mix`, `spread`, `tank`, `grappler`, `warrior`, `destroyer`, `lasers`, `prefab`, `facing`, `reserve`, `from`, `route`, `pace`, `asleep`, `awake` | Same rules as in add; on the mission's own units only type/at/count/face/orders (ally), at/count/mix/shares/spread/lasers (herd), prefab/at/facing (defence) take effect, and its own herds refuse orders and route. |
| `changes.place.remove` | `array<string>` | `[]` | - | Ids of the mission's own items to take out (not ones marked locked; needs a fixed seed). |
| `sounds` | `object` | - | at most 40 | The maker's own sounds by id (the first 16 bytes of the bytes' SHA-256 in hex): {name, s, data}. The MISSION BUILDER writes them from a WAV or MP3; 30 s each, 3 MB in all. |
| `changes.radio` | `object` | - | - | The mission's own radio: speakers, its CP and that CP's recordings (the builder's RADIO tab). |
| `changes.radio.speakers` | `object` | - | at most 12 | Speakers of the maker's own by id; a packsay names one as "@`<id>`". |
| `changes.radio.speakers.<id>.name` | `string` | required | at most 20 | The name on the subtitle, up to 20 letters. |
| `changes.radio.speakers.<id>.role` | `string` | required | one of `cp`, `officer`, `civilian`, `military` | What they are: the colour of the name. |
| `changes.radio.speakers.<id>.face` | `id` | `""` | - | One of the game's portraits (FACES in the script), "" for none. |
| `changes.radio.cp` | `id` | - | - | The speaker who is this mission's CP. CP's calls go out under that name, as text unless cp_lines has a sound; left out: the game's CP. |
| `changes.radio.cp_lines` | `object` | - | - | CP line id -> the id of one of the mission's sounds. |
| `changes.objectives` | `object` | - | - | Several objectives at once, in place of the mission's one (the builder's OBJECTIVES tab) |
| `changes.objectives.list` | `array<object>` | required | at most 12 | The objectives, 1 to 12, the main one first. |
| `changes.objectives.list[].id` | `id` | required | - | Its name for the events, up to 32 letters, digits and _. |
| `changes.objectives.list[].words` | `string` | required | at most 40 | What to do, up to 40 letters, shown in capitals. |
| `changes.objectives.list[].at` | `string` or `array<number>` | - | - | Its marker: [x, z], `ally:op_<id>` (goes along with the unit), `post:op_<id>` (a command post, FARP or defence of yours) or one of the mission's places. Left out: none. |
| `changes.objectives.list[].ring` | `number` | `300` | 50 to 3000 | The marker's ring in m. |
| `changes.objectives.list[].optional` | `bool` | `false` | - | true: shown as optional, never needed to win. |
| `changes.objectives.list[].start` | `bool` | `true` | - | false: an event adds it (["obj_add", id]). |
| `changes.objectives.win` | `string` | `"all"` | one of `all`, `events` | all: won when every one that counts is done. events: only by a ["win"]. |
| `changes.objectives.fail` | `string` | `"lose"` | one of `lose`, `go_on` | lose: lost when one that counts fails. go_on: the rest still count, and it's lost when all of them have failed. |
| `changes.events` | `array<object>` | - | at most 128 | Things that happen when conditions hold: at most 128, run on every machine beside the mission's own beats. |
| `changes.events[].id` | `string` | required | - | The event's unique name (the MAP page's arrival events are arrive_&lt;unit id>). |
| `changes.events[].after` | `array<string>` | `[]` | - | Earlier events (listed before it) that must all have fired first; its t then counts from then. |
| `changes.events[].when` | `object` | `{}` | - | Conditions, all must hold; empty fires as soon as it's active. |
| `changes.events[].when.t` | `number` | - | at least 0 | s since the mission's start (hangar and flight out included), since its after events, or with reached since that beat began. |
| `changes.events[].when.beat` | `id` | - | - | That beat of the mission is running now (beat ids in the mission's sheet). |
| `changes.events[].when.reached` | `id` | - | - | That beat has been reached at some time. |
| `changes.events[].when.enter` | `object` | - | - | Someone is within r m of a point. |
| `changes.events[].when.enter.who` | `string` | `"player"` | one of `player`, `flight`, `beta`, `ally:<name>`, `tsf:op_<id>` | Who must be there: the player, anyone of the flight, awake BETA, a group of hostile TSFs of yours, or an allied unit (your own are `ally:op_<id>`). |
| `changes.events[].when.enter.at` | `array<number>` | required | - | [x, z] of the point in m. |
| `changes.events[].when.enter.r` | `number` | `250` | - | Radius in m. |
| `changes.events[].when.loss` | `object` | - | - | At least pct % of something is lost. |
| `changes.events[].when.loss.of` | `string` | required | one of `flight`, `ally:<name>`, `group:<group>`, `post:op_<id>`, `tsf:op_<id>`, `tsf` | The player's flight, an allied unit (`ally:op_<id>` for yours), a BETA story group, a group of hostile TSFs of yours (tsf: all of them, the ones still to come too; down or got away), or a forward command post, FARP or defence of the file's own (how damaged it is; 100 is destroyed). |
| `changes.events[].when.loss.pct` | `number` | `100` | 0 to 100 | Percent lost. |
| `changes.events[].when.arrive` | `object` | - | - | At least pct % of a convoy is at the end of its route, or of a group of hostile TSFs got away. |
| `changes.events[].when.arrive.of` | `string` | required | one of `ally:op_<id>`, `tsf:op_<id>`, `tsf` | A convoy of yours, a group of hostile TSFs of yours, or all of those. |
| `changes.events[].when.arrive.pct` | `number` | `100` | 1 to 100 | Percent of what it set out with. |
| `changes.events[].when.kills` | `int` | - | at least 0 | The flight has killed this many BETA since the start. |
| `changes.events[].when.saved` | `int` | - | at least 0 | THE SEAWALL's evacuation: this many civilians out. |
| `changes.events[].when.key` | `int` | - | 1 to 4 | A pilot presses this MISSION KEY (CONTROLS; the numpad's 1 to 4) while the rest of when holds. |
| `changes.events[].when.objectives` | `string` | - | one of `done` | Every one of the mission's own objectives that counts, of those added so far, is done. |
| `changes.events[].when.superior` | `string` | - | one of `dead` | A tunnel map (BLACK MARROW): the Superior is dead. |
| `changes.events[].when.gates` | `int` | - | at least 0 | A tunnel map: this many living gates are open. |
| `changes.events[].when.depth` | `number` | - | at least 0 | A tunnel map: the deepest of the flight is this many metres below the rim. |
| `changes.events[].when.superior` | `string` | - | one of `dead` | A tunnel map (BLACK MARROW): the Superior is dead. |
| `changes.events[].when.gates` | `int` | - | at least 0 | A tunnel map: this many living gates are open. |
| `changes.events[].when.depth` | `number` | - | at least 0 | A tunnel map: the deepest of the flight is this many metres below the rim. |
| `changes.events[].when.civ_dead` | `int` | - | at least 0 | THE SEAWALL's evacuation: this many civilians dead. |
| `changes.events[].do` | `array<any>` | required | - | One or more actions, each a list [action, args...], run in order. |
| `changes.events[].do[]` | `array` | required | one of `say`, `urgent`, `objective`, `wake`, `advance`, `release`, `ally_spawn`, `ally_order`, `supply_drop`, `barrage`, `bombers`, `alarm`, `music`, `music_out`, `win`, `lose`, `surge`, `surge`, `packsay`, `sound`, `waves`, `raise`, `mark`, `unmark`, `tsf_spawn`, `teleport`, `obj_add`, `obj_done`, `obj_fail`, `pilotsay` | One action as a list: [0] the action's name, then its arguments in order (each action's positions are in the notes). |
| `changes.events[].every` | `number` | - | at least 5 | Fire again every this many s while when still holds. |
| `changes.events[].times` | `int` | `1` | at least 1 | How many times in all (with every; with every and no times: no limit); without every it can't fire again. |
| `changes.events[].show` | `string` | `""` | - | Up to 24 letters for every pilot's HUD while the event waits, with the time left (when.t, or every) or the count (kills, loss, arrive, saved, civ_dead); 4 rows at most. |
| `changes.events[].chance` | `int` | - | 1 to 99 | How likely it is to happen when its moment comes, in 100; one with every rolls each time. Not with one_of. |
| `changes.events[].one_of` | `string` | - | - | A group's name, up to 24 letters: one of all the events with it is picked each flight, the others never happen. |

<a id="cutscenes"></a>

### Cutscenes: `data/cutscenes/<id>.json`

- **Path:** `data/cutscenes/<id>.json`
- **Also:** `data/cutscenes/trailer_stills/<id>.json`
- **Status:** content
- **Patchable:** yes
- **Multiplayer key:** yes
- **New files:** yes
- **Read by:** `scripts/cutscene.gd:load_id`, `scripts/cutscene.gd:list`, `scripts/cutscene.gd:_from`, `scripts/cutscene.gd:pose_at`, `scripts/cutscene.gd:point`, `scripts/cutscene.gd:camera_at`, `scripts/cutscene_stage.gd:open`, `scripts/cutscene_stage.gd:_add_actor`, `scripts/cutscene_stage.gd:_events`, `scripts/cutscene_stage.gd:overlay_at`, `scripts/cutscene_panels.gd:_draw`, `scripts/stage_fireworks.gd:setup`, `scripts/cutscene_viewer.gd:_draw_over`, `scripts/lounge_amenities.gd:TvView._build_cutscene`, `scripts/lounge_amenities.gd:TvView._expand`
- **Docs:** `docs/cutscenes.md`

A cutscene as data: actors on keyframed paths, timed events and a camera track, played in the game's own world with its models, BETA, effects and sounds, plus a 2D layer of stills, dialogue and news graphics. The lounge TV plays the news (news_*), BWS World News (worldnews_*) and Frog Squad from these files; every top-level file is listed in DEVELOPER MENU > CUTSCENES.

Notes:

- Every reader goes through Mods.read_json, so patches work. The example is patches/&lt;mod id>/data/cutscenes/frog_squad_ep1_alt.json: actors have an id and merge by it; events and camera have none, so a patch replaces those lists whole.
- A new top-level `data/cutscenes/<id>.json` is listed in DEVELOPER MENU > CUTSCENES (the viewer's L list). An id starting news_ joins the lounge TV's TEITO NEWS channel, worldnews_ its BWS channel; FROG SQUAD plays only frog_squad_ep1_alt and frog_squad_ep1. No mission or story beat plays a cutscene.
- Subfolders aren't listed: `trailer_stills/<id>.json` load only with --cutscene=`trailer_stills/<id>` (tools/cutscene/render_trailer_stills.sh, the trailer's stills), so that family is dev only.
- Positions are scene-local [x, h, z] metres round origin, h above the ground (over the sea, above its surface); yaw in degrees, 0 facing -Z (north), + turning left.
- A point (camera at and look; an event's target, at, from, to) is an actor id (its middle, mid m up), a local [x, h, z], or {actor, offset, hull}; an unknown actor id is the scene's origin.
- Every record in keys, events, camera, flares, fireworks, fountains, confetti and dance needs its t. An a6 whose scene doesn't load, a fireworks kind other than peony, ring or willow, or a herd area given as a bare number breaks the scene.
- On-screen words (sub, card, say, face, fx text, lower, ticker, box label) go through Lang.t, so a language file can translate them.
- The lounge TV builds no props, shows the picture through its VHS or broadcast filter (tv_filter) and plays its channel's programmes in turn.
- Several files are written by tools: news_* (tools/news_segments.py), worldnews_* (tools/worldnews_segments.py), trailer_beachhead (tools/cutscene/gen_trailer.py), hive_footage (tools/cutscene/gen_hive_footage.py), trailer_stills/* (tools/cutscene/gen_trailer_stills.py); running the tool again overwrites hand edits.
- Not read by the game: news (a marker the news tools write), cockpit_spans and cut_t (hive_footage, for tools/cutscene/mix_hive_audio.py and record_hive_footage.sh), events' line (gen_hive_footage.py) and note.
- These files only change what this machine shows (the lounge TV, the viewer), yet as data/ files they count in the multiplayer key: a cutscene-only mod keeps its player out of unmodded games (a candidate for Mods.LOCAL_ONLY).
- The .md files in news/ and worldnews/ (script_v1.md, script_v2.md) are script drafts; nothing reads them.

> **TODO** (`actors[].look (outfit, hat and eyewear keys)`): In progress: Set4Figure.setup calls a new Set4Pilot.wear(look) (scripts/wardrobe_fit.gd dress, Set4Hat.wear / wear_eyes, look cos...), so pilot actors may take wardrobe keys; uncommitted (git diff scripts/set4_figure.gd scripts/set4_pilot.gd scripts/set4_hat.gd; scripts/wardrobe_fit.gd untracked).

Example:

```json
{
  "actors": {
    "__merge_by_id": [
      {
        "id": "ace",
        "livery": "RED ACE"
      }
    ]
  }
}
```

| Key | Type | Default | Range | Meaning |
|---|---|---|---|---|
| `_<comment>` | `any` | - | - | A comment: not read. |
| `title` | `string` | - | - | Name shown in the viewer's list and title bar (default the file's id). |
| `about` | `string` | `""` | - | One line under the title in the viewer's list. |
| `zone` | `id` | `"asagiri"` | - | The map it's filmed on (`data/zones/<zone>.json`). |
| `heights` | `string` | `""` | one of `world` | world: every height in the file is a world height, not above the ground (a tunnel set). |
| `origin` | `array<number>` | `[0, 0]` | - | World [x, z] (m) that the scene's local [0, 0] sits on. |
| `length` | `number` | `10` | - | Its length (s). |
| `fps` | `int` | `30` | - | Frames a second for the viewer's timeline, frame steps and frame grabs. |
| `filter` | `string` | `"clean"` | one of `clean`, `vhs`, `gun_cam`, `broadcast` | The viewer's starting picture filter (V switches it); another value is clean. |
| `tv_filter` | `string` | `"vhs"` | one of `vhs`, `broadcast` | The lounge TV's look: vhs a played tape, broadcast an on-air show. |
| `tod` | `string` | `"day"` | one of `day`, `dusk`, `overcast`, `night` | Time of day: sky, sun and ambient light; another value is day. |
| `stamp` | `string` | `""` | - | VHS filter: the date stamp burnt into the picture. |
| `tape_clock` | `int` | `0` | - | VHS filter: seconds added to the tape counter. |
| `gun_cam_label` | `string` | `"GUN CAM"` | - | Gun camera filter: the label after REC. |
| `props` | `bool` | `true` | - | Build the zone's trees and buildings (slow to load; the lounge TV never does). |
| `studio` | `bool` | `false` | - | All 2D: no ground, no BETA meshes, no props, so it loads at once (the news). |
| `tracer_width` | `number` | `0.5` | - | Width of the tracer streaks (m). |
| `glow` | `number` | - | - | Bloom strength (bright things bleed light); no bloom when left out. |
| `cam_lamp_from` | `number` | - | - | From this time (s) a lamp shines from the camera (a shot from inside a machine). |
| `actors` | `array<object>` | `[]` | - | The machines, BETA, models and people in it. |
| `events` | `array<object>` | `[]` | - | Timed events, sorted by t (the file's order breaks ties). |
| `camera` | `array<object>` | `[]` | - | Camera keys, sorted by t; with none, a fixed view from [0, 30, 60] at the origin. |
| `set` | `array<object>` | `[]` | - | Game buildings placed by hand; built only when the zone's props aren't (props false, studio, the lounge TV). |
| `set[].kind` | `string` | `"house2"` | one of `house1`, `house2`, `shed`, `kura`, `shop`, `hall`, `flats`, `barn` | Building type; an unknown one is skipped. |
| `set[].at` | `vec3` | `[0, 0, 0]` | - | Where: local [x, h, z] (m), h above the ground. |
| `set[].yaw` | `number` | `0` | - | Turn (deg). |
| `set[].size` | `array<number>` | - | - | Width, height, depth (m); default the kind's own size (house2 10 x 8.6 x 8). |
| `set[].wall` | `color` | `"#d8d0c0"` | - | Wall colour. |
| `set[].roof` | `int` | `2` | - | Roof code 0 to 7 for the building shader. |
| `slabs` | `array<object>` | `[]` | - | Stage platforms: concrete blocks reaching 8 m into the ground. |
| `slabs[].at` | `vec3` | `[0, 0, 0]` | - | Middle of its top: local [x, h, z] (m), h above the ground. |
| `slabs[].size` | `array<number>` | `[40, 20]` | - | Width and depth (m). |
| `slabs[].yaw` | `number` | `0` | - | Turn (deg). |
| `slabs[].col` | `color` | `"#8a8680"` | - | Block colour. |
| `slabs[].rim` | `color` | `"#3a3c40"` | - | Colour of the band round its top edge. |
| `slabs[].rim_h` | `number` | `0.6` | - | Height of that band (m). |
| `slabs[].text` | `string` | - | - | Words on its front face, a newline between lines. |
| `slabs[].text_col` | `color` | `"#ffd23c"` | - | Colour of those words. |
| `slabs[].text_h` | `number` | `2.4` | - | Line height of those words (m). |
| `lights` | `array<object>` | `[]` | - | Point lights of the scene's own (a room's lamp, a TV's glow). |
| `lights[].at` | `vec3` | `[0, 2, 0]` | - | Where: local [x, h, z] (m), h above the ground. |
| `lights[].color` | `color` | `"#ffd9a0"` | - | Light colour. |
| `lights[].energy` | `number` | `1.5` | - | Brightness. |
| `lights[].range` | `number` | `8` | - | Reach (m). |
| `lights[].shadows` | `bool` | `false` | - | Casts shadows. |
| `lights[].flicker` | `number` | `0` | - | 0 to 1: how much it flickers, like a TV's changing picture. |
| `flares` | `array<object>` | `[]` | - | Flares lobbed from a machine: they fall, then burn 18 s on the floor. |
| `flares[].t` | `number` | required | - | When it's thrown (s). |
| `flares[].at` | `vec3` | required | - | Where it starts: WORLD [x, y, z] (m), not scene-local. |
| `flares[].floor` | `number` | required | - | World height (m) of the floor it lands on. |
| `flares[].v` | `array<number>` | `[0, 0]` | - | Sideways speed [x, z] (m/s) while it falls. |
| `fireworks` | `array<object>` | `[]` | - | Firework shells bursting in the sky. |
| `fireworks[].t` | `number` | required | - | When it bursts (s); it climbs for 0.9 s before. |
| `fireworks[].at` | `vec3` | required | - | Burst point: local [x, h, z] (m). |
| `fireworks[].r` | `number` | `15` | - | Burst radius (m). |
| `fireworks[].col` | `color` | `"#ffd27a"` | - | Main colour (and its flash). |
| `fireworks[].col2` | `color` | - | - | Colour of every third star (default col). |
| `fireworks[].kind` | `string` | `"peony"` | one of `peony`, `ring`, `willow` | Burst shape; another name breaks the show. |
| `fountains` | `array<object>` | `[]` | - | Spark fountains (a stage's edge). |
| `fountains[].t` | `number` | required | - | Start (s). |
| `fountains[].dur` | `number` | `3` | - | How long it sprays (s). |
| `fountains[].at` | `vec3` | required | - | Its base: local [x, h, z] (m). |
| `fountains[].h` | `number` | `2.2` | - | Spray height (m). |
| `fountains[].col` | `color` | `"#ffc35a"` | - | Spark colour. |
| `confetti` | `array<object>` | `[]` | - | Confetti falling over an area. |
| `confetti[].t` | `number` | required | - | Start (s). |
| `confetti[].dur` | `number` | `5` | - | How long it keeps falling (s). |
| `confetti[].at` | `vec3` | required | - | Middle of its floor: local [x, h, z] (m). |
| `confetti[].size` | `array<number>` | `[8, 7, 6]` | - | Width, drop height and depth of the area (m). |
| `confetti[].n` | `int` | `300` | - | Pieces of confetti. |
| `news` | `bool` | - | - | Not read by the game (a note / leftover). |
| `cockpit_spans` | `array<array>` | - | - | Not read by the game (a note / leftover). |
| `cockpit_spans[]` | `array<number>` | - | - | Not read by the game (a note / leftover). |
| `cut_t` | `number` | - | - | Not read by the game (a note / leftover). |
| `actors[].id` | `string` | - | - | Its name, for events and points (default a0, a1... in order). |
| `actors[].kind` | `string` | `"tsf"` | one of `tsf`, `tank`, `warrior`, `grappler`, `destroyer`, `laser`, `soldier`, `tank_class`, `herd`, `fort`, `heavy_laser`, `model`, `pilot`, `a6` | What it is (soldier = warrior, tank_class = tank); an unknown kind is skipped with a warning. |
| `actors[].keys` | `array<object>` | `[]` | - | Its keyframes, sorted by t; a channel's value holds until a later key sets it. |
| `actors[].mid` | `number` | `9` | - | Height (m) of its middle, where a point naming it aims (a model's kill gore: default 2). |
| `actors[].abs` | `bool` | `false` | - | Its key heights are world heights, not above the ground. |
| `actors[].seabed` | `bool` | `false` | - | Over the sea its heights are above the seabed, not the surface (wading). |
| `actors[].mode` | `string` | `"ground"` | one of `ground`, `jump`, `noe`, `haf`, `auto` | tsf: its movement mode until a key sets one. |
| `actors[].dance` | `array<object>` | `[]` | - | tsf, pilot: dance clips, each looped until the next starts. |
| `actors[].dance[].t` | `number` | required | - | When this clip starts (s). |
| `actors[].dance[].clip` | `string` | `""` | - | Clip name (`assets/anim/dance/<clip>.json`); empty goes back to its own pose. |
| `actors[].dance[].from` | `number` | `0` | - | Seconds into the clip to start at. |
| `actors[].dance[].speed` | `number` | `1` | - | Playback speed (x). |
| `actors[].dance[].blend` | `number` | `0.5` | - | Seconds to mix in from the clip before. |
| `actors[].dance[].travel` | `number` | - | - | Scales the dancer's wander over the floor (0.25 a tight group); unset keeps it whole. |
| `actors[].livery` | `string` or `object` | - | - | tsf: a scheme name (IMPERIAL WHITE, KAGEROU SLATE, UN BLUE, DESERT, NIGHT OPS, RED ACE, ROYAL GUARD, FROG WING, WARTHOG CAMO, WARTHOG GREY) or a scheme object, default the plain scheme with AI markings (an A-10: WARTHOG CAMO); a6: charcoal, imperial, un_white, sea_grey or burnt. |
| `actors[].livery.<key>` | `any` | - | - | tsf scheme object: any other hangar livery key works (lights, marks, paint...). |
| `actors[].livery.main` | `color` | `"#d6d4c7"` | - | tsf scheme: main armour colour. |
| `actors[].livery.trim` | `color` | `"#2b3347"` | - | tsf scheme: frame colour. |
| `actors[].livery.accent` | `color` | `"#b81f1a"` | - | tsf scheme: accent colour. |
| `actors[].livery.pattern` | `string` | `"solid"` | one of `solid`, `split`, `stripes`, `digital`, `splinter` | tsf scheme: paint pattern. |
| `actors[].livery.decals` | `object` | `{"l_shoulder": "tri", "r_shoulder": "number"}` | - | tsf scheme: a decal per slot. |
| `actors[].livery.decals.<slot>` | `string` | - | one of `l_shoulder`, `r_shoulder`, `chest`, `back`, `l_leg`, `r_leg`, `jump` | tsf scheme: this slot's decal: number, tri, insignia, lead, wings, frog, skull, sakura, star, tally, hazard, ace, firefly, hinomaru or none. |
| `actors[].rifle` | `id` | - | - | tsf: the hand gun id it carries, over its scheme's. |
| `actors[].pintle` | `string` | - | - | tsf: its pylon loadout (t87, bare...), over its scheme's. |
| `actors[].style` | `string` | - | - | tsf: which machine (k89, s94, f4, f15, f16, j16, t94, t89, t89n, v1, v2, v3, a10, a10k, or a custom machine's id); default the AI's machine. |
| `actors[].number` | `int` | `1` | - | tsf: its unit number. |
| `actors[].lamps` | `bool` | `false` | - | tsf: its own lamps on (a beam ahead, a spill on itself). |
| `actors[].lamps_off` | `number` | - | - | tsf: time (s) its lamps go out. |
| `actors[].unarmed` | `bool` | `false` | - | tsf: bare hands, no guns or holsters. |
| `actors[].sword` | `string` | - | one of `two`, `dual`, `one` | tsf (Type-89 family machines): two = a Type-79 in both hands, dual = one in each hand, one = sword right and rifle left. |
| `actors[].stride_k` | `number` | `1` | - | tsf: how fast its legs stride on the ground (x). |
| `actors[].beta` | `string` | `"tank"` | one of `tank`, `warrior`, `grappler`, `destroyer`, `laser`, `soldier`, `tank_class` | herd: which BETA class; an unknown one drops the herd. |
| `actors[].count` | `int` | `60` | - | herd: how many. |
| `actors[].area` | `array<number>` | `[60, 40]` | - | herd: ellipse radii [x, z] (m) they're scattered over round its path (one value: a circle). |
| `actors[].far` | `bool` | `false` | - | herd: the far, low-detail mesh. |
| `actors[].wander` | `number` | `4` | - | herd: how far (m) each strays off its line. |
| `actors[].own_pace` | `bool` | `false` | - | herd: each walks the path at its own pace. |
| `actors[].attrition` | `array<array>` | `[]` | - | herd: shares of it dying over spans of time. |
| `actors[].attrition[]` | `array<number>` | - | - | [0] start (s), [1] end (s), [2] share 0 to 1 of the herd that drops between them. |
| `actors[].sink` | `number` | `0` | - | fort: lowered into the ground (m). |
| `actors[].die_len` | `number` | `3.5` | - | fort: length of its death (s). |
| `actors[].scene` | `res_path` | - | - | model: the .glb or scene shown (the actor is skipped without one); a6: its model (default res://assets/units/a6/a6_wadatsumi.glb). |
| `actors[].scale` | `number` | `1` | - | model, pilot: size (x). |
| `actors[].model_yaw` | `number` | `0` | - | model: turn (deg) for a model not built facing -Z. |
| `actors[].toon` | `bool` | `false` | - | model: toon-shaded materials. |
| `actors[].vc` | `string` | - | one of `metal`, `rough`, `gravel`, `wood`, `vehicle`, `hull`, `aircraft` | model: painted with the game's vertex-colour material of this kind. |
| `actors[].hide` | `array<string>` | `[]` | - | model: names of parts not drawn. |
| `actors[].hull` | `array<number>` | - | - | model: [half beam, half length] (m) of hull kept clear of the sea. |
| `actors[].screens` | `object` | `{}` | - | model: pictures on screen parts. |
| `actors[].screens.<node>` | `res_path` | - | - | model: a glowing picture (a res:// image) on the part with this name. |
| `actors[].rig` | `object` | `{}` | - | model: which parts move; the defaults fit the Sigmoid (tools/blender/sigmoid.py). |
| `actors[].rig.jaw` | `array<any>` | `["jaw", "x", -1]` | - | model: [0] part name, [1] axis x, y or z, [2] sign 1 or -1. |
| `actors[].rig.arm_l` | `array<any>` | `["arm_l", "z", -1]` | - | model: left arm as [0] part, [1] axis, [2] sign. |
| `actors[].rig.arm_r` | `array<any>` | `["arm_r", "z", 1]` | - | model: right arm as [0] part, [1] axis, [2] sign. |
| `actors[].rig.claw_l` | `array<any>` | `["claw_l", "z", 1]` | - | model: left claw as [0] part, [1] axis, [2] sign. |
| `actors[].rig.claw_r` | `array<any>` | `["claw_r", "z", -1]` | - | model: right claw as [0] part, [1] axis, [2] sign. |
| `actors[].rig.legs` | `array<string>` | `["leg_fl", "leg_fr", "leg_bl", "leg_br"]` | - | model: leg parts that walk. |
| `actors[].rig.eyes` | `string` | `"eyes"` | - | model: the eyes part, hidden after a kill. |
| `actors[].look` | `object` | `{}` | - | pilot: the figure's look (roster look keys), in the hardsuit. |
| `actors[].look.<key>` | `any` | - | - | pilot: any other roster look key. |
| `actors[].look.body` | `string` | `"female"` | one of `female`, `male` | pilot: body. |
| `actors[].look.head` | `string` | `"human"` | - | pilot: head: human, or doge or frog for the pets. |
| `actors[].look.head_row` | `string` | - | - | pilot: a named cast look used in its place (s1). |
| `actors[].look.set4_hair` | `string` | - | - | pilot: hairstyle (female bob, ponytail, pigtails, medium, pixie, braid, twintails, topbun, spacebuns; male crewcut, spiky, medium, sidepart, slickback, messy). |
| `actors[].look.hair_style` | `int` | - | - | pilot: old hairstyle number, used when set4_hair is missing. |
| `actors[].look.hair` | `color` | - | - | pilot: hair colour. |
| `actors[].look.hair_tint` | `bool` | `false` | - | pilot: tint the hair exactly the hair colour. |
| `actors[].look.skin` | `int` | `1` | 0 to 3 | pilot: skin tone, 0 lightest to 3 darkest. |
| `actors[].look.eyes` | `color` | - | - | pilot: eye colour. |
| `actors[].look.who` | `string` | - | - | pilot: a roster id; that pilot's custom model (MODS > CUSTOM PILOTS) shows instead. |
| `actors[].anim_speed` | `number` | `1` | - | a6: its animation speed (x). |
| `actors[].keys[].t` | `number` | required | - | Time (s) of this key. |
| `actors[].keys[].at` | `vec3` | - | - | Path point: local [x, h, z] (m), h above the ground or sea; keys without it don't move it. |
| `actors[].keys[].path` | `string` | - | one of `line` | line: straight to this point instead of the smooth curve through the keys. |
| `actors[].keys[].ease` | `string` | - | one of `smooth`, `linear`, `in`, `out`, `step` | Easing into this key; default linear on the path, smooth on the other channels. |
| `actors[].keys[].cut` | `bool` | `false` | - | Jump to this key at its time, holding the last one until then. |
| `actors[].keys[].face` | `string` | `"yaw"` | - | Heading from this key on: yaw (the yaw channel), path (along its motion) or an actor's id (towards it). |
| `actors[].keys[].yaw` | `number` | `0` | - | Heading (deg): 0 north (-Z), + turns left. |
| `actors[].keys[].yaw_off` | `number` | `0` | - | With face on an actor: turned this far off it (deg). |
| `actors[].keys[].spin` | `any` | - | - | Present (any value, even false): the turn to this key's yaw goes the long way round. |
| `actors[].keys[].pitch` | `number` | `0` | - | Pitch (deg). |
| `actors[].keys[].roll` | `number` | `0` | - | Roll (deg). |
| `actors[].keys[].mode` | `string` | - | one of `ground`, `jump`, `noe`, `haf`, `auto` | tsf, from this key on: on the ground, airborne, NOE, high-altitude flight, or auto (on the ground when under 1 m). |
| `actors[].keys[].throttle` | `number` | `-1` | - | tsf: thrust 0 to 1; -1 works it out from its speed. |
| `actors[].keys[].aim_pitch` | `number` | `0` | - | tsf: gun aim up (deg) while no aim or fire event is on it. |
| `actors[].keys[].aim_yaw` | `number` | `0` | - | tsf: gun aim left (deg). |
| `actors[].keys[].arms_up` | `number` | `0` | - | tsf: arms raised, 0 to 1. |
| `actors[].keys[].pintles` | `number` | `0` | - | tsf: pylon guns deployed above 0.5. |
| `actors[].keys[].gait` | `string` | `"auto"` | one of `auto`, `idle`, `guard`, `walk`, `run` | grappler: its gait from this key on (auto: from its speed). |
| `actors[].keys[].show` | `number` | `1` | - | Any actor: 0 hides it, 1 shows it, from this key on. |
| `actors[].keys[].anim` | `string` | - | - | a6: its animation from this key on (walk, idle, lie_back); default walk while moving, else idle. |
| `actors[].keys[].squash` | `number` | `1` | - | model: height (x); below 1 it flattens and spreads. |
| `actors[].keys[].jaw` | `number` | `0` | - | model: jaw open (rad). |
| `actors[].keys[].arms` | `number` | `0` | - | model: arms, 0 down to 1 overhead. |
| `actors[].keys[].flail` | `number` | `0` | - | model: limbs thrashing, 0 to 1. |
| `events[].t` | `number` | required | - | Time (s). |
| `events[].do` | `string` | required | one of `fire`, `aim`, `boost`, `salute`, `slash`, `parry`, `guard`, `arc`, `ready`, `sheathe`, `draw`, `sweep`, `slam`, `swipe`, `kill`, `sever`, `stab`, `charge`, `hl_fire`, `roar`, `attack`, `flail`, `burst`, `cull`, `boom`, `sound`, `beam`, `music`, `voice`, `say`, `sub`, `card`, `cg`, `fx`, `face`, `anchor`, `box`, `lower`, `ticker` | What happens: fire, aim, boost, salute and the sword moves (slash to sweep) on a TSF; slam, swipe on a Grappler; kill on BETA, models, forts, Heavy Lasers; sever, stab on a fort; charge, hl_fire on a Heavy Laser; roar, attack, flail, burst on a model; cull on a herd; the rest need no actor. |
| `events[].actor` | `string` | - | - | The id of the actor it acts on (the kinds above that name one). |
| `events[].dur` | `number` | - | - | How long (s): fire, aim and model events 1, beam 1.2, charge 3, hl_fire 2, a Heavy Laser's kill 3, salute 2, stab 0.6 held out, cg 3, fx 0.5, boost 0; music, anchor, box, lower, ticker to the end. |
| `events[].secs` | `number` | `3` | - | sub, card, say, face: seconds on screen (3); voice, or say with a voice: seconds counted as talking for the music's ducking (2.5). |
| `events[].target` | `string` or `array<number>` or `object` | - | - | fire, aim: the point aimed at. |
| `events[].rate` | `number` | `10` | - | fire: rounds a second. |
| `events[].arms` | `string` | `"both"` | one of `both`, `left`, `right`, `pintles`, `pintle_l`, `pintle_r` | fire: which guns (both and pintles alternate). |
| `events[].spread` | `number` | `2.5` | - | fire: scatter (m) round the target. |
| `events[].hit` | `bool` or `string` | - | - | fire: gore where the rounds land (default true); slash, arc: the actor id it cuts (gore at the blow). |
| `events[].raise` | `number` | - | - | fire: s the arms come up before (0.5); salute: s to raise the hand (0.45). |
| `events[].from` | `string` or `number` or `array<number>` or `object` | - | - | fire: rounds leave from this point, not the guns; beam: its start point; cg, anchor: start [zoom, centre x, centre y] (default [1, 0.5, 0.5]); burst: [x, y, z] in the model's frame (default [0, 1, 0]); music: s into the track (0). |
| `events[].to` | `string` or `array<number>` or `object` | - | - | beam: its end point; cg, anchor: end [zoom, centre x, centre y] (default from). |
| `events[].snd` | `string` | - | - | fire with from: a sound (audio/sfx name) each round. |
| `events[].snd_db` | `number` | `-2` | - | fire with from: that sound's volume (dB). |
| `events[].rotaries` | `bool` | `false` | - | fire: an A-10's shoulder rotaries fire; its arms stay down. |
| `events[].col` | `color` | - | - | fire: tracer colour (#ffd173); fx: its colour (text #ffde3a, else #ffffff); box, ticker: the channel colour (#bf1414); lower: the headline bar (#b3121a). |
| `events[].speed` | `number` | - | - | fire: tracer speed (700 m/s); ticker: scroll speed (110 px a second at 720p). |
| `events[].len` | `number` | - | - | fire: tracer length (12 m); sword moves: the move's length (s, default the move's own). |
| `events[].flash` | `number` | `1` | - | fire: muzzle flash size (x). |
| `events[].boom` | `number` | - | - | fire: shells: a blast this size (m) where each lands. |
| `events[].at` | `string` or `array<number>` or `object` | - | - | boom, sound, cull, stab: a point; fx: screen centre [x, y], 0 to 1 (default [0.5, 0.5]). |
| `events[].size` | `number` | - | - | boom: blast size (12 m); fx text: px at 720p (120); fx shake: px (10); fx bars: share of the frame's height (0.11); say: text px (36); face: text px (30). |
| `events[].name` | `string` | - | - | sound: the sound's name in audio/sfx. |
| `events[].db` | `number` | - | - | voice, say, sound: volume (0 dB); music: volume (-6 dB). |
| `events[].miss` | `bool` | `false` | - | slam: it misses, claws stuck in the dirt. |
| `events[].side` | `number` or `string` | - | - | slam, swipe: which side, 1 or -1 (1); say: the face on the left or right (left). |
| `events[].width` | `number` | `1.6` | - | beam: width (m) of the plain beam. |
| `events[].fine` | `bool` | `false` | - | beam: the game's thin Laser-class beam instead. |
| `events[].herd` | `string` | - | - | cull: the herd actor's id. |
| `events[].r` | `number` | - | - | cull: radius (20 m); sword moves: a one-handed cut's direction (deg: 0 down, 90 left to right, 180 rising). |
| `events[].bursts` | `int` | `14` | - | cull: how many of the kills burst apart. |
| `events[].gore` | `bool` | `true` | - | cull: blood and chunks. |
| `events[].leg` | `int` | `0` | 0 to 7 | sever: which leg comes off. |
| `events[].hand` | `string` | `"r"` | one of `r`, `l` | sword moves: l drives the left sword of a dual pair, else the right. |
| `events[].var` | `int` | `0` | - | slash: 0 down across, 1 rising, 2 flat. |
| `events[].drop` | `number` | `0.4` | - | salute: s to lower the hand. |
| `events[].open` | `number` | `0.5` | - | roar: jaw open (rad). |
| `events[].prefix` | `string` | `"wall_chunk_"` | - | burst: the model's parts whose names start with this fly off. |
| `events[].force` | `number` | `12` | - | burst: throw speed (m/s). |
| `events[].dir` | `vec3` | `[0, 0, 0]` | - | burst: direction the chunks are pushed. |
| `events[].floor` | `number` | `0` | - | burst: floor height (m, the model's frame) they land on. |
| `events[].hide_after` | `number` | `1000` | - | burst: s the chunks lie before they vanish. |
| `events[].lamp` | `string` | `"lamp"` | - | burst: the part that swings. |
| `events[].file` | `res_path` | - | - | music: the track. |
| `events[].fade` | `number` | - | - | cg, music: fade in (s, 0); face: fade in (0.35 s). |
| `events[].fade_out` | `number` | - | - | cg, music: fade out (s, 0); face: fade out (0.45 s). |
| `events[].muffle` | `bool` | `false` | - | music: heard through a wall or from a TV (14 dB quieter). |
| `events[].duck` | `number` | `9` | - | music: dB lower while a voice line plays. |
| `events[].voice` | `res_path` | - | - | voice, say: a voice line (an audio file) played straight to the ear. |
| `events[].who` | `string` | - | - | sub, say, face: the speaker's name. |
| `events[].text` | `string` | - | - | sub, card, say, face: the words (card: a newline between lines); fx text: the sound effect (!!). |
| `events[].accent` | `color` | `"#ffbf4d"` | - | say, face: the name plate's colour. |
| `events[].cps` | `number` | `32` | - | say: letters typed a second. |
| `events[].portrait` | `res_path` | - | - | say: the speaker's portrait. |
| `events[].talk` | `res_path` | - | - | say: the portrait's mouth-open frame; anchor: the presenter talking. |
| `events[].bust` | `bool` | `false` | - | say: the bust stands on the box instead of a face window in it. |
| `events[].face_crop` | `number` | `0.72` | - | say: the face window's width, a share of the portrait's width. |
| `events[].face_x` | `number` | `0` | - | say: the face window's shift across the portrait (share of its width). |
| `events[].face_y` | `number` | `0.04` | - | say: the face window's top (share of the portrait's height). |
| `events[].image` | `res_path` | - | - | cg, box, face: the picture. |
| `events[].ease` | `string` | `"smooth"` | one of `smooth`, `linear` | cg, anchor: the pan's easing; anything but smooth is linear. |
| `events[].fit` | `bool` | `false` | - | cg, anchor: the whole picture in the frame with bars, not cropped to fill. |
| `events[].shake` | `number` | `0` | - | cg, fx text, face: shake (px at 720p). |
| `events[].label` | `string` | - | - | cg: words on the storyboard frame shown when there's no image (STILL); box: its caption. |
| `events[].kind` | `string` | - | one of `speedlines`, `flash`, `impact`, `text`, `fade`, `shake`, `bars` | fx: speed lines, a flash, impact frames, a big sound effect, a fade to black, a frame shake or letterbox bars. |
| `events[].lines` | `int` | `70` | - | fx speedlines: how many. |
| `events[].clear` | `number` | `0.22` | - | fx speedlines: clear radius in the middle (share of the frame's height). |
| `events[].alpha` | `number` | - | - | fx speedlines (0.85), flash (1): opacity. |
| `events[].tilt` | `number` | `-8` | - | fx text: tilt (deg). |
| `events[].ramp` | `number` | `1` | - | fx fade: s to go to black (or clear). |
| `events[].out` | `bool` | `false` | - | fx fade: from black, clearing. |
| `events[].rect` | `array<number>` | - | - | box: [x, y, w, h], 0 to 1 of the frame ([0.05, 0.1, 0.38, 0.4]); face: the same ([0.6, 0.09, 0.4, 0.42]). |
| `events[].style` | `string` | - | one of `flashback` | face: flashback is warm and soft, with no scanlines or flicker. |
| `events[].zoom` | `array<number>` | `[1, 1.07]` | - | face: slow push-in [from, to] (x). |
| `events[].focus` | `array<number>` | `[0.5, 0.45]` | - | face: the picture's centre [x, y], 0 to 1 of the image. |
| `events[].feather` | `number` | `0.22` | - | face: soft edge, a share of the box (flashback 0.32). |
| `events[].base` | `res_path` | - | - | anchor: the presenter's still. |
| `events[].blink` | `res_path` | - | - | anchor: the presenter's blink frame. |
| `events[].lips` | `array<number>` | `[]` | - | anchor: mouth openness 0 to 9, 15 values a second. |
| `events[].lip_t` | `number` | - | - | anchor: when lips starts (s); default the event's t. |
| `events[].open_at` | `int` | `3` | - | anchor: the lips value from which the mouth shows open. |
| `events[].censored` | `bool` | `false` | - | box: drawn withheld (black, hatched, stamped). |
| `events[].withheld` | `array<string>` | `["IMAGE WITHHELD", "WARTIME INFORMATION ACT", "MINISTRY O...` | - | box: the censored stamp's lines. |
| `events[].title` | `string` | `""` | - | lower: the headline. |
| `events[].sub` | `string` | `""` | - | lower: the line under it. |
| `events[].tag` | `string` | `"TNS"` | - | ticker: the channel name on its left. |
| `events[].items` | `array<string>` | `[]` | - | ticker: the scrolling headlines. |
| `events[].clock` | `string` | `""` | - | ticker: the clock's start (HH:MM), ticking on from there; empty for none. |
| `events[].note` | `any` | - | - | Not read by the game (a note / leftover). |
| `events[].line` | `any` | - | - | Not read by the game (a note / leftover). |
| `camera[].t` | `number` | required | - | Time (s) of this key. |
| `camera[].name` | `string` | `"SHOT"` | - | The shot's label on the viewer's timeline. |
| `camera[].at` | `string` or `array<number>` or `object` | `[0, 30, 60]` | - | Where the camera is (a point); default the key before's. |
| `camera[].look` | `string` or `array<number>` or `object` | - | - | What it looks at (a point); default the key before's (the first key: its own at). |
| `camera[].fov` | `number` | `50` | - | Field of view (deg). |
| `camera[].roll` | `number` | `0` | - | Roll (deg). |
| `camera[].shake` | `number` | `0` | - | Handheld sway (m). |
| `camera[].cut` | `bool` | `false` | - | A hard cut to this key at its time (a new shot). |
| `camera[].ease` | `string` | `"smooth"` | one of `smooth`, `linear`, `in`, `out`, `step` | Easing into this key. |
| `camera[].at.actor` | `string` | - | - | Point form: the actor it's placed from. |
| `camera[].at.offset` | `vec3` | `[0, 0, 0]` | - | Point form: [right, up, back] (m) in that actor's heading frame. |
| `camera[].at.hull` | `bool` | `false` | - | Point form: the offset turns with the actor's pitch and roll too. |
| `camera[].look.actor` | `string` | - | - | Point form: the actor it's placed from. |
| `camera[].look.offset` | `vec3` | `[0, 0, 0]` | - | Point form: [right, up, back] (m) in that actor's heading frame. |
| `camera[].look.hull` | `bool` | `false` | - | Point form: the offset turns with the actor's pitch and roll too. |
| `events[].at.actor` | `string` | - | - | Point form: the actor it's placed from. |
| `events[].at.offset` | `vec3` | `[0, 0, 0]` | - | Point form: [right, up, back] (m) in that actor's heading frame. |
| `events[].at.hull` | `bool` | `false` | - | Point form: the offset turns with the actor's pitch and roll too. |
| `events[].from.actor` | `string` | - | - | Point form: the actor it's placed from. |
| `events[].from.offset` | `vec3` | `[0, 0, 0]` | - | Point form: [right, up, back] (m) in that actor's heading frame. |
| `events[].from.hull` | `bool` | `false` | - | Point form: the offset turns with the actor's pitch and roll too. |
| `events[].to.actor` | `string` | - | - | Point form: the actor it's placed from. |
| `events[].to.offset` | `vec3` | `[0, 0, 0]` | - | Point form: [right, up, back] (m) in that actor's heading frame. |
| `events[].to.hull` | `bool` | `false` | - | Point form: the offset turns with the actor's pitch and roll too. |
| `events[].target.actor` | `string` | - | - | Point form: the actor it's placed from. |
| `events[].target.offset` | `vec3` | `[0, 0, 0]` | - | Point form: [right, up, back] (m) in that actor's heading frame. |
| `events[].target.hull` | `bool` | `false` | - | Point form: the offset turns with the actor's pitch and roll too. |

<a id="dev-debug-scenes"></a>

### Debug scenes (SETTINGS > DEBUG SCENES): `data/debug_scenes.json`

- **Path:** `data/debug_scenes.json`
- **Also:** `data/debug_scenes_melee.json`, `data/debug_scenes_radio.json`, `data/debug_scenes_tutorials.json`
- **Status:** dev
- **Patchable:** partly
- **Multiplayer key:** yes
- **New files:** no
- **Read by:** `scripts/debug_scenes.gd:presets`, `scripts/landmarks.gd (SortieGen._json)`, `scripts/main_core.gd`, `scripts/fps_bench.gd`, `scripts/story.gd:debug_start`, `scripts/carrier_scene.gd`, `scripts/bombard_scene.gd`, `scripts/cockpit_dress.gd`, `scripts/pilot_gen.gd`, `scripts/cutscene_viewer.gd`, `scripts/drift_cavern.gd`, `scripts/stall_watch.gd`, `scripts/tunnel_swarm.gd`, `scripts/terrain_view.gd`, `scripts/ground_ride.gd`

Preset test situations loaded straight into the game from SETTINGS > DEBUG SCENES or --debug-scene=`<id>`: zone, start, your state, the wing, BETA groups and timed triggers. Off the record: no stats, no story progress. The full schema is the header of scripts/debug_scenes.gd.

Notes:

- DebugScenes.presets reads all four files raw (FileAccess): a patch does nothing there; a whole-file mod replaces them. Only landmarks.gd reads debug_scenes.json through Mods.read_json.
- Positions are [right, ahead] m in the player's start frame unless said otherwise.
- The _melee, _radio and _tutorials files only add presets ('presets' lists appended; '_doc' a comment). HEAD: debug_scenes 565, debug_scenes_melee 16, debug_scenes_radio 1, debug_scenes_tutorials 4 presets.
- Keys were listed from every preset in HEAD; trigger keys name the 'do' kinds that use them in these files. scripts/debug_scenes.gd _fire is the full list.
- 'Read' was judged by the key's quoted name appearing in a HEAD script: a key so marked could still be ignored by the particular reader.

> **TODO** (`presets[].orbital_insertion`): in progress (git diff scripts/debug_scenes.gd, untracked scripts/dive/): an orbital dive start

> **TODO** (`presets[].triggers[].xz`): in progress (git diff scripts/debug_scenes.gd): do 'alt' and the new do 'fort' take a world [x, z]; 'alt' also 'yaw'

> **TODO** (`presets[].triggers[].face`): in progress (git diff scripts/debug_scenes.gd): the new do 'fort' (a Fort-class brought in): xz | at, face

> **TODO** (`presets[].allies[].callsign`): in progress: used by the uncommitted ORBITAL DROP presets (git diff data/debug_scenes.json); read by the dive work (scripts/dive/, untracked).

> **TODO** (`presets[].allies[].park`): in progress: used by the uncommitted ORBITAL DROP presets (git diff data/debug_scenes.json); read by the dive work (scripts/dive/, untracked).

> **TODO** (`presets[].beta[].dust`): in progress: used by the uncommitted ORBITAL DROP presets (git diff data/debug_scenes.json); read by the dive work (scripts/dive/, untracked).

| Key | Type | Default | Range | Meaning |
|---|---|---|---|---|
| `_doc` | `any` | - | - | A comment: not read. |
| `about` | `string` | - | - | Not read by the game (a note: the file's description). |
| `presets` | `array<object>` | `[]` | - | The scenes. |
| `presets[].id` | `string` | required | - | The scene's id (--debug-scene=`<id>`). |
| `presets[].category` | `string` | - | - | The menu's group (BETA, CQB, TSF, COCKPIT ...; none: MISC). |
| `presets[].sub` | `string` | - | - | A folder inside the category. |
| `presets[].name` | `string` | required | - | The menu's title. |
| `presets[].about` | `string` | - | - | One line under the title. |
| `presets[].zone` | `string` | - | - | `data/zones/<zone>.json` (default the corridor). |
| `presets[].start` | `object` or `string` | - | - | A named point in the zone, or {x, z, yaw}, or {road_z, off, yaw} (default the highway at z 9000). |
| `presets[].start.x` | `number` | - | - | x, m. |
| `presets[].start.z` | `number` | - | - | z, m. |
| `presets[].start.yaw` | `number` | - | - | Facing, degrees. |
| `presets[].weather` | `string` | - | - | As a mission's ('clear', 'rain' ...). |
| `presets[].player` | `object` | - | - | Your state at the start. |
| `presets[].player.state` | `string` | - | one of `ground`, `hover`, `noe`, `foot`, `weev` | How you start. |
| `presets[].player.invuln` | `bool` | - | - | Can't be killed. |
| `presets[].player.prey` | `bool` | - | - | false: the BETA ignore you. |
| `presets[].beta` | `array<object>` | - | - | BETA groups; absent: none. |
| `presets[].music` | `bool` | - | - | false: no music. |
| `presets[].mute_radio` | `bool` | - | - | No radio at all. |
| `presets[].beta[]` | `object` | - | - | An item of beta. |
| `presets[].beta[].kind` | `string` | - | one of `tank`, `warrior`, `grappler`, `destroyer`, `laser` | The BETA kind. |
| `presets[].beta[].count` | `int` | - | - | How many. |
| `presets[].beta[].at` | `array<number>` | - | - | [right, ahead] m. |
| `presets[].beta[].at[]` | `number` | - | - | An item of beta[].at. |
| `presets[].beta[].spread` | `number` | - | - | m. |
| `presets[].beta[].prey` | `string` | - | - | me \| `wing:<slot>` \| null (nearest). |
| `presets[].triggers` | `array<object>` | - | - | Timed events. |
| `presets[].triggers[]` | `object` | - | - | An item of triggers. |
| `presets[].triggers[].t` | `number` | - | - | At s. |
| `presets[].triggers[].do` | `string` | required | one of `aim`, `alt`, `ammo`, `auto`, `barrage`, `bash`, `blades`, `blast`, `blastcheck`, `breach`, `break`, `carpet`, `chaff`, `chase`, `chase_side`, `check`, `citycheck`, `collapse`, `crush`, `cutunits`, `down`, `drain`, `dsepcheck`, `dsepreset`, `eat`, `eject`, `fellcheck`, `forest_run`, `fort_fire`, `grabcheck`, `gunlog`, `guns`, `hdaicheck`, `hdcheck`, `heavies`, `heavy_kill`, `hitcheck`, `hold_i`, `home`, `hp`, `hurt`, `impaled`, `kill`, `kill_group`, `lase`, `lasered`, `laserfollow`, `latch`, `latchcheck`, `leap`, `navcheck`, `panic`, `partlog`, `pin`, `pitch`, `pod_gap`, `pod_grab`, `podcheck`, `podgrab`, `podtrample`, `poselog`, `prey`, `preylog`, `r36check`, `r36fire`, `refractcheck`, `rejoin`, `retrocheck`, `reverse`, `revive`, `rifles`, `say`, `sd`, `shed`, `shield_rip`, `shoot_town`, `shootwall`, `shot`, `slugcheck`, `slugdrop`, `slugfire`, `slugstorm`, `stress`, `sword`, `test_cliff`, `test_wall`, `throw`, `toast`, `traffic`, `treerow`, `watch`, `weapons`, `wflip`, `wheel`, `wingcap`, `wingdumb`, `wspin`, `zoom` | What it does. |
| `presets[].triggers[].min` | `int` | - | - | Trigger option (used by do: citycheck, fellcheck, refractcheck). |
| `presets[].view` | `string` | - | - | Starting view. |
| `presets[].wing` | `array<object>` | - | - | Your flight's AI slots; absent: you fly alone. |
| `presets[].wing[]` | `object` | - | - | An item of wing. |
| `presets[].wing[].slot` | `int` | - | - | 2..4. |
| `presets[].wing[].at` | `array<number>` | - | - | [right, ahead] m of your start. |
| `presets[].wing[].at[]` | `int` | - | - | An item of wing[].at. |
| `presets[].triggers[].from` | `array<number>` | - | - | Trigger option (used by do: lase, navcheck). |
| `presets[].triggers[].from[]` | `number` | - | - | An item of triggers[].from. |
| `presets[].triggers[].to` | `array<number>` | - | - | Trigger option (used by do: navcheck). |
| `presets[].triggers[].to[]` | `int` | - | - | An item of triggers[].to. |
| `presets[].triggers[].at` | `array<any>` | - | - | Trigger option (used by do: alt, barrage, blast, chaff, collapse, home, shootwall, test_wall, treerow). |
| `presets[].triggers[].at[]` | `array<number>` or `int` | - | - | An item of triggers[].at. |
| `presets[].triggers[].gap` | `number` | - | - | Trigger option (used by do: grabcheck, latchcheck, treerow). |
| `presets[].triggers[].h` | `int` | - | - | Trigger option (used by do: treerow). |
| `presets[].triggers[].step` | `string` | - | - | Trigger option (used by do: traffic). |
| `presets[].triggers[].keys` | `object` | - | - | Trigger option (used by do: traffic). |
| `presets[].triggers[].keys.<key>` | `bool` or `number` | - | - | Trigger option (used by do: traffic). |
| `presets[].player.alt` | `number` | - | - | Hover height, m. |
| `presets[].player.speed` | `number` | - | - | NOE speed, m/s. |
| `presets[].triggers[].set` | `object` | - | - | Trigger option (used by do: auto). |
| `presets[].triggers[].set.<key>` | `bool` or `number` | - | - | Trigger option (used by do: auto). |
| `presets[].triggers[].clear` | `array<string>` | - | - | Trigger option (used by do: auto). |
| `presets[].triggers[].clear[]` | `string` | - | - | An item of triggers[].clear. |
| `presets[].triggers[].r` | `number` | - | - | Trigger option (used by do: collapse, fort_fire). |
| `presets[].triggers[].max` | `object` or `int` | - | - | Trigger option (used by do: collapse, wingdumb). |
| `presets[].triggers[].n` | `int` | - | - | Trigger option (used by do: latch, leap, pin, podgrab, prey, shootwall, zoom). |
| `presets[].triggers[].dmg` | `number` | - | - | Trigger option (used by do: fort_fire, kill, shootwall). |
| `presets[].triggers[].spread` | `int` | - | - | Trigger option (used by do: shootwall). |
| `presets[].triggers[].blast` | `int` | - | - | Trigger option (used by do: shootwall). |
| `presets[].triggers[].look` | `int` | - | - | Trigger option (used by do: shootwall). |
| `presets[].player.side` | `int` | - | - | On foot: m to the right. |
| `presets[].player.walk` | `int` | - | - | On foot: m ahead of the lift. |
| `presets[].triggers[].bus` | `bool` | - | - | Trigger option (used by do: traffic). |
| `presets[].pilot_look` | `object` | - | - | Whose body the cockpit wears. |
| `presets[].pilot_look.body` | `string` | - | - | female \| male. |
| `presets[].pilot_look.bust` | `number` | - | - | 0..1. |
| `presets[].start.road_z` | `int` | - | - | On the highway at this z, m. |
| `presets[].beta[].layout` | `string` | - | one of `scatter`, `line`, `ring` | How they're placed. |
| `presets[].beta[].inert` | `bool` | - | - | No AI. |
| `presets[].beta[].idle` | `bool` | - | - | Inert, standing idling. |
| `presets[].beta[].hold` | `bool` | - | - | Held in place. |
| `presets[].beta[].step` | `array<number>` | - | - | Line spacing [right, ahead] m. |
| `presets[].beta[].step[]` | `number` | - | - | An item of beta[].step. |
| `presets[].triggers[].who` | `string` | - | - | Trigger option (used by do: ammo, breach, break, check, down, eject, home, hurt, lase, latch, leap, panic, pin, pod_gap, pod_grab, podcheck, podgrab, podtrample, prey, sd, shed, stress, throw). |
| `presets[].player.ejected` | `bool` | - | - | Option of 'player'. |
| `presets[].ride_home` | `array<number>` | - | - | [right, ahead] of the start: THE RIDE HOME's point. |
| `presets[].ride_home[]` | `int` | - | - | An item of ride_home. |
| `presets[].allies` | `array<object>` | - | - | Army groups (a mission's 'allies' entries; at / route / target as [right, ahead]). |
| `presets[].allies[]` | `object` | - | - | An item of allies. |
| `presets[].allies[].type` | `string` | - | - | As the mission file's key of the same name (positions as [right, ahead] m). |
| `presets[].allies[].count` | `int` | - | - | As the mission file's key of the same name (positions as [right, ahead] m). |
| `presets[].allies[].name` | `string` | - | - | As the mission file's key of the same name (positions as [right, ahead] m). |
| `presets[].allies[].orders` | `string` | - | - | As the mission file's key of the same name (positions as [right, ahead] m). |
| `presets[].allies[].at` | `array<number>` | - | - | As the mission file's key of the same name (positions as [right, ahead] m). |
| `presets[].allies[].at[]` | `int` | - | - | An item of allies[].at. |
| `presets[].allies[].route` | `array<any>` | - | - | As the mission file's key of the same name (positions as [right, ahead] m). |
| `presets[].allies[].route[]` | `array<number>` | - | - | An item of allies[].route. |
| `presets[].allies[].route[][]` | `int` | - | - | An item of allies[].route. |
| `presets[].triggers[].group` | `string` or `int` | - | - | Trigger option (used by do: aim, barrage, eat, hitcheck, hp, kill, kill_group, prey, preylog, r36check, r36fire, rejoin, revive, slugdrop, slugfire). |
| `presets[].triggers[].s` | `number` | - | - | Trigger option (used by do: breach). |
| `presets[].triggers[].jam` | `int` | - | - | Trigger option (used by do: eject). |
| `presets[].wing[].park` | `bool` | - | - | Stands there. |
| `presets[].weapons` | `string` | - | one of `hold`, `free` | The flight's starting weapons order. |
| `presets[].weapons_auto` | `bool` | - | - | false: only a trigger frees the weapons. |
| `presets[].wing[].tough` | `bool` | - | - | Gets back up when knocked down. |
| `presets[].flight2` | `array<object>` | - | - | Option of 'flight2'. |
| `presets[].flight2[]` | `object` | - | - | An item of flight2. |
| `presets[].flight2[].at` | `array<number>` | - | - | Option of 'flight2[]'. |
| `presets[].flight2[].at[]` | `int` | - | - | An item of flight2[].at. |
| `presets[].flight2[].tough` | `bool` | - | - | Option of 'flight2[]'. |
| `presets[].beta[].column` | `int` | - | - | A stream this long, m. |
| `presets[].beta[].roll` | `number` | - | - | Rolls on at you, m/s. |
| `presets[].beta[].nest` | `int` | - | - | A group the 'carpet' trigger's sweep takes. |
| `presets[].beta[].active` | `bool` | - | - | false: left in the herd's mass. |
| `presets[].beta[].tide` | `bool` | - | - | With roll: an endless stream. |
| `presets[].allies[].formation` | `string` | - | - | As the mission file's key of the same name (positions as [right, ahead] m). |
| `presets[].allies[].spacing` | `number` | - | - | As the mission file's key of the same name (positions as [right, ahead] m). |
| `presets[].triggers[].at[][]` | `int` | - | - | An item of triggers[].at. |
| `presets[].triggers[].every` | `number` | - | - | Trigger option (used by do: barrage, blast, carpet, heavies, preylog, slugstorm). |
| `presets[].radio_script` | `bool` | - | - | The sortie's timed radio script on. |
| `presets[].bench` | `object` | - | - | An FPS benchmark (scripts/fps_bench.gd). |
| `presets[].bench.seed` | `int` | - | - | Seed. |
| `presets[].bench.warm` | `number` | - | - | Warm-up s. |
| `presets[].beta[].aim` | `array<number>` | - | - | The column's aim [right, ahead]. |
| `presets[].beta[].aim[]` | `int` | - | - | An item of beta[].aim. |
| `presets[].heavy_lasers` | `array<object>` | - | - | Heavy Laser-class. |
| `presets[].heavy_lasers[]` | `object` | - | - | An item of heavy_lasers. |
| `presets[].heavy_lasers[].at` | `array<number>` | - | - | [right, ahead] m. |
| `presets[].heavy_lasers[].at[]` | `int` | - | - | An item of heavy_lasers[].at. |
| `presets[].fort` | `object` | - | - | A Fort-class there. |
| `presets[].fort.at` | `array<number>` | - | - | [right, ahead] m. |
| `presets[].fort.at[]` | `int` | - | - | An item of fort.at. |
| `presets[].forts` | `array<object>` | - | - | More Fort-class. |
| `presets[].forts[]` | `object` | - | - | An item of forts. |
| `presets[].forts[].at` | `array<number>` | - | - | [right, ahead] m. |
| `presets[].forts[].at[]` | `int` | - | - | An item of forts[].at. |
| `presets[].beta[].pack` | `number` | - | - | A square block, rows this far apart, m. |
| `presets[].beta[].charge` | `int` | - | - | With roll and aim: stops there; the mass within this many m charges. |
| `presets[].beta[].reserve` | `bool` | - | - | A stowed reserve for 'waves'. |
| `presets[].shorts_hud` | `bool` | - | - | A big BETA KILLED count and FPS for a 9:16 crop. |
| `presets[].music_track` | `string` | - | - | This track (looped) instead of the battle music. |
| `presets[].waves` | `object` | - | - | New waves from the reserve groups. |
| `presets[].waves.to` | `int` | - | - | Up to this many. |
| `presets[].waves.min` | `int` | - | - | At least. |
| `presets[].waves.every` | `int` | - | - | s. |
| `presets[].waves.ahead` | `array<number>` | - | - | [min, max] m ahead. |
| `presets[].waves.ahead[]` | `int` | - | - | An item of waves.ahead. |
| `presets[].waves.side` | `int` | - | - | m to the side. |
| `presets[].waves.mix` | `object` | - | - | Kind -> share. |
| `presets[].waves.mix.<kind>` | `number` | - | - | Its share. |
| `presets[].waves.far` | `int` | - | - | Option of 'waves'. |
| `presets[].triggers[].rows` | `array<any>` | - | - | Trigger option (used by do: carpet). |
| `presets[].triggers[].rows[]` | `array<number>` | - | - | An item of triggers[].rows. |
| `presets[].triggers[].rows[][]` | `int` | - | - | An item of triggers[].rows. |
| `presets[].triggers[].rz` | `int` | - | - | Trigger option (used by do: carpet). |
| `presets[].triggers[].half_w` | `int` | - | - | Trigger option (used by do: carpet). |
| `presets[].triggers[].nests` | `array<number>` | - | - | Trigger option (used by do: carpet). |
| `presets[].triggers[].nests[]` | `int` | - | - | An item of triggers[].nests. |
| `presets[].triggers[].eta` | `number` | - | - | Trigger option (used by do: carpet, heavies). |
| `presets[].base` | `string` | - | - | Another preset's id: its keys under this one's. |
| `presets[].bench.duration` | `number` | - | - | Run s (none: free play). |
| `presets[].bench.auto` | `object` | - | - | A fixed route. |
| `presets[].bench.auto.speed` | `int` | - | - | Option of 'bench.auto'. |
| `presets[].bench.auto.alt` | `int` | - | - | Option of 'bench.auto'. |
| `presets[].bench.auto.fire` | `bool` | - | - | Option of 'bench.auto'. |
| `presets[].bench.auto.path` | `array<any>` | - | - | Option of 'bench.auto'. |
| `presets[].bench.auto.path[]` | `array<number>` | - | - | An item of bench.auto.path. |
| `presets[].bench.auto.path[][]` | `int` | - | - | An item of bench.auto.path. |
| `presets[].story` | `object` | - | - | A story mission started part-way (Story.debug_start). |
| `presets[].story.mission` | `string` | - | - | `data/missions/<id>.json`. |
| `presets[].story.roll` | `string` | - | - | A modular sortie's variants. |
| `presets[].story.seed` | `string` or `int` | - | - | Its seed ('fresh': a new one). |
| `presets[].story.tier` | `string` | - | - | Option of 'story'. |
| `presets[].story.beat` | `string` | - | - | The beat it starts at. |
| `presets[].story.t` | `number` | - | - | The beat's clock, s. |
| `presets[].story.player` | `string` | - | - | Option of 'story'. |
| `presets[].story.speed` | `number` | - | - | Option of 'story'. |
| `presets[].story.invuln` | `bool` | - | - | Invulnerable. |
| `presets[].story.tough` | `bool` | - | - | Option of 'story'. |
| `presets[].story.pre` | `array<any>` | - | - | Earlier cues applied: each [seconds ago, cue ...]. |
| `presets[].story.pre[]` | `array<any>` | - | - | An item of story.pre. |
| `presets[].story.pre[][]` | `array<any>` or `string` or `bool` or `number` | - | - | An item of story.pre. |
| `presets[].story.resupply` | `object` | - | - | Option of 'story'. |
| `presets[].story.resupply.nest_down` | `bool` | - | - | Option of 'story.resupply'. |
| `presets[].bench.auto.world` | `bool` | - | - | Option of 'bench.auto'. |
| `presets[].triggers[].on` | `bool` | - | - | Trigger option (used by do: blades). |
| `presets[].canon_wing` | `bool` | - | - | The AI slots are the Zero wing's own three. |
| `presets[].soak` | `object` | - | - | A soak test. |
| `presets[].soak.watch` | `bool` | - | - | Option of 'soak'. |
| `presets[].triggers[].no_panic` | `bool` | - | - | Trigger option (used by do: down). |
| `presets[].scene` | `string` | - | - | Not a mission: this scene (res://...tscn) instead. |
| `presets[].player.pylons` | `string` | - | - | The pintle load (Livery PINTLE_LOADS). |
| `presets[].cutscene` | `string` | - | - | A cutscene id for the cutscene viewer. |
| `presets[].carrier` | `object` | - | - | The TSF carrier's launch scene. |
| `presets[].carrier.tod` | `string` | - | - | Option of 'carrier'. |
| `presets[].carrier.cam` | `string` | - | - | Option of 'carrier'. |
| `presets[].carrier.timing` | `string` | - | - | Option of 'carrier'. |
| `presets[].bship` | `object` | - | - | The fleet's bombardment scene. |
| `presets[].bship.tod` | `string` | - | - | Option of 'bship'. |
| `presets[].triggers[].zones` | `array<any>` | - | - | Trigger option (used by do: heavies). |
| `presets[].triggers[].zones[]` | `array<number>` | - | - | An item of triggers[].zones. |
| `presets[].triggers[].zones[][]` | `int` | - | - | An item of triggers[].zones. |
| `presets[].triggers[].stagger` | `number` | - | - | Trigger option (used by do: heavies). |
| `presets[].story.from` | `string` | - | - | Start at this cue. |
| `presets[].story.alt` | `number` | - | - | Option of 'story'. |
| `presets[].story.start` | `string` | - | - | Option of 'story'. |
| `presets[].story.start_heading` | `string` | - | - | Option of 'story'. |
| `presets[].story.open_fire` | `bool` | - | - | Option of 'story'. |
| `presets[].story.jump_wreck` | `bool` | - | - | Option of 'story'. |
| `presets[].wing[].shield` | `bool` | - | - | Option of 'wing[]'. |
| `presets[].triggers[].heavy` | `bool` | - | - | Trigger option (used by do: lase). |
| `presets[].beta[].near` | `string` | - | - | me \| `wing:<slot>`: what 'at' is measured from. |
| `presets[].wing[].scripted` | `bool` | - | - | Never panics or self-destructs. |
| `presets[].mute_lasers` | `bool` | - | - | Laser-class never fire. |
| `presets[].triggers[].release` | `bool` | - | - | Trigger option (used by do: prey). |
| `presets[].wing[].class` | `string` | - | - | PILOT CLASS: ROOKIE \| PILOT \| VETERAN \| ACE. |
| `presets[].beta[].hp` | `number` | - | - | Each one's health. |
| `presets[].triggers[].tag` | `string` | - | - | Trigger option (used by do: grabcheck, hdaicheck, hdcheck, hitcheck, latchcheck, retrocheck, wingdumb). |
| `presets[].triggers[].max.<reason>` | `int` | - | - | Trigger option (used by do: wingdumb). |
| `presets[].triggers[].m` | `number` | - | - | Trigger option (used by do: alt, wingcap). |
| `presets[].story.resupply.drop_delay` | `number` | - | - | Option of 'story.resupply'. |
| `presets[].story.resupply.no_convoy` | `bool` | - | - | Option of 'story.resupply'. |
| `presets[].story.resupply.drain` | `bool` | - | - | Option of 'story.resupply'. |
| `presets[].story.resupply.kind` | `string` | - | - | Option of 'story.resupply'. |
| `presets[].triggers[].rifle` | `int` | - | - | Trigger option (used by do: ammo). |
| `presets[].triggers[].mags` | `int` | - | - | Trigger option (used by do: ammo). |
| `presets[].triggers[].he` | `int` | - | - | Trigger option (used by do: ammo). |
| `presets[].triggers[].panic` | `array<string>` | - | - | Trigger option (used by do: check). |
| `presets[].triggers[].panic[]` | `string` | - | - | An item of triggers[].panic. |
| `presets[].triggers[].dry_up` | `bool` | - | - | Trigger option (used by do: check). |
| `presets[].triggers[].alive` | `array<number>` or `bool` | - | - | Trigger option (used by do: check, slugcheck). |
| `presets[].triggers[].cannon` | `int` | - | - | Trigger option (used by do: ammo). |
| `presets[].triggers[].part` | `string` | - | - | Trigger option (used by do: break, hurt, latch). |
| `presets[].triggers[].player_free` | `bool` | - | - | Trigger option (used by do: wingdumb). |
| `presets[].triggers[].saved` | `int` | - | - | Trigger option (used by do: wingdumb). |
| `presets[].triggers[].pod` | `string` | - | - | Trigger option (used by do: pod_grab). |
| `presets[].triggers[].input` | `bool` | - | - | Trigger option (used by do: pod_grab). |
| `presets[].triggers[].hold_i` | `bool` | - | - | Trigger option (used by do: pod_grab). |
| `presets[].triggers[].max_m` | `number` | - | - | Trigger option (used by do: laserfollow). |
| `presets[].triggers[].min_walked` | `int` | - | - | Trigger option (used by do: laserfollow). |
| `presets[].triggers[].off` | `array<number>` or `number` | - | - | Trigger option (used by do: forest_run, slugdrop). |
| `presets[].triggers[].max_inside` | `int` | - | - | Trigger option (used by do: dsepcheck). |
| `presets[].triggers[].min_contacts` | `int` | - | - | Trigger option (used by do: dsepcheck). |
| `presets[].beta[].face` | `string` | - | - | me \| away \| `wing:<slot>`. |
| `presets[].triggers[].push` | `array<number>` | - | - | Trigger option (used by do: throw). |
| `presets[].triggers[].push[]` | `number` | - | - | An item of triggers[].push. |
| `presets[].triggers[].spin` | `number` | - | - | Trigger option (used by do: throw). |
| `presets[].triggers[].dur` | `number` | - | - | Trigger option (used by do: throw). |
| `presets[].triggers[].amount` | `number` | - | - | Trigger option (used by do: hurt, stress). |
| `presets[].player.invuln_downs` | `bool` | - | - | Unkillable, but still knocked down. |
| `presets[].player.invulnerable` | `bool` | - | - | Not read by the game (a note / leftover: the key is 'invuln'). |
| `presets[].player.climb` | `number` | - | - | Hover: climb rate, m/s. |
| `presets[].player.climb_margin` | `number` | - | - | Hover: rise to this close to the laser ceiling, m. |
| `presets[].beta[].t` | `number` | - | - | Brought in at s. |
| `presets[].beta[].walk` | `int` | - | - | The mass advances south, m/s. |
| `presets[].beta[].ashore` | `bool` | - | - | Walks on out of the sea. |
| `presets[].triggers[].up` | `number` | - | - | Trigger option (used by do: slugfire, watch). |
| `presets[].triggers[].hp` | `int` | - | - | Trigger option (used by do: hp). |
| `presets[].triggers[].min_hits` | `int` | - | - | Trigger option (used by do: hitcheck). |
| `presets[].triggers[].min_kills` | `int` | - | - | Trigger option (used by do: hitcheck). |
| `presets[].triggers[].share` | `number` | - | - | Trigger option (used by do: kill). |
| `presets[].ground_patch` | `object` | - | - | The GROUND test patch. |
| `presets[].ground_patch.x` | `number` | - | - | Option of 'ground_patch'. |
| `presets[].ground_patch.z` | `number` | - | - | Option of 'ground_patch'. |
| `presets[].ground_patch.half` | `number` | - | - | Option of 'ground_patch'. |
| `presets[].triggers[].reset` | `bool` | - | - | Trigger option (used by do: alt). |
| `presets[].player.boost` | `bool` | - | - | Shift held all through. |
| `presets[].tunnel_swarm` | `object` | - | - | BETA through a tunnel map's graph (scripts/tunnel_swarm.gd). |
| `presets[].tunnel_swarm.waves` | `array<object>` | - | - | A tunnel-swarm option (scripts/tunnel_swarm.gd). |
| `presets[].tunnel_swarm.waves[]` | `object` | - | - | An item of tunnel_swarm.waves. |
| `presets[].tunnel_swarm.waves[].t` | `number` | - | - | A tunnel-swarm option (scripts/tunnel_swarm.gd). |
| `presets[].tunnel_swarm.waves[].from` | `string` | - | - | A tunnel-swarm option (scripts/tunnel_swarm.gd). |
| `presets[].tunnel_swarm.waves[].dist` | `int` | - | - | A tunnel-swarm option (scripts/tunnel_swarm.gd). |
| `presets[].tunnel_swarm.waves[].spread` | `int` | - | - | A tunnel-swarm option (scripts/tunnel_swarm.gd). |
| `presets[].tunnel_swarm.waves[].kinds` | `object` | - | - | A tunnel-swarm option (scripts/tunnel_swarm.gd). |
| `presets[].tunnel_swarm.waves[].kinds.<kind>` | `int` | - | - | A tunnel-swarm option (scripts/tunnel_swarm.gd). |
| `presets[].tunnel_swarm.waves[].crawl` | `number` | - | - | A tunnel-swarm option (scripts/tunnel_swarm.gd). |
| `presets[].tunnel_swarm.waves[].ceiling` | `number` | - | - | A tunnel-swarm option (scripts/tunnel_swarm.gd). |
| `presets[].tunnel_swarm.waves[].min` | `int` | - | - | A tunnel-swarm option (scripts/tunnel_swarm.gd). |
| `presets[].tunnel_swarm.waves[].every` | `number` | - | - | A tunnel-swarm option (scripts/tunnel_swarm.gd). |
| `presets[].tunnel_swarm.waves[].size` | `string` | - | - | A tunnel-swarm option (scripts/tunnel_swarm.gd). |
| `presets[].tunnel_swarm.waves[].max` | `int` | - | - | A tunnel-swarm option (scripts/tunnel_swarm.gd). |
| `presets[].tunnel_swarm.waves[].holes` | `int` | - | - | A tunnel-swarm option (scripts/tunnel_swarm.gd). |
| `presets[].tunnel_swarm.lose` | `number` | - | - | A tunnel-swarm option (scripts/tunnel_swarm.gd). |
| `presets[].tunnel_swarm.waves[].at` | `string` | - | - | A tunnel-swarm option (scripts/tunnel_swarm.gd). |
| `presets[].tunnel_swarm.waves[].r` | `int` | - | - | A tunnel-swarm option (scripts/tunnel_swarm.gd). |
| `presets[].tunnel_swarm.waves[].node` | `string` | - | - | A tunnel-swarm option (scripts/tunnel_swarm.gd). |
| `presets[].tunnel_swarm.waves[].nth` | `int` | - | - | A tunnel-swarm option (scripts/tunnel_swarm.gd). |
| `presets[].beta[].bring` | `bool` | - | - | Option of 'beta[]'. |
| `presets[].triggers[].pick` | `int` | - | - | Trigger option (used by do: slugfire). |
| `presets[].triggers[].from_up` | `number` | - | - | Trigger option (used by do: slugfire). |
| `presets[].triggers[].dead` | `array<number>` | - | - | Trigger option (used by do: slugcheck). |
| `presets[].triggers[].dead[]` | `int` | - | - | An item of triggers[].dead. |
| `presets[].triggers[].alive[]` | `int` | - | - | An item of triggers[].alive. |
| `presets[].triggers[].expect` | `array<object>` | - | - | Trigger option (used by do: slugcheck). |
| `presets[].triggers[].expect[]` | `object` | - | - | An item of triggers[].expect. |
| `presets[].triggers[].expect[].min_kills` | `int` | - | - | Trigger option (used by do: slugcheck). |
| `presets[].triggers[].expect[].max_kills` | `int` | - | - | Trigger option (used by do: slugcheck). |
| `presets[].triggers[].expect[].first` | `string` | - | - | Trigger option (used by do: slugcheck). |
| `presets[].triggers[].expect[].zone` | `string` | - | - | Trigger option (used by do: slugcheck). |
| `presets[].triggers[].expect[].first_dead` | `bool` | - | - | Trigger option (used by do: slugcheck). |
| `presets[].triggers[].expect[].first_through` | `bool` | - | - | Trigger option (used by do: slugcheck). |
| `presets[].triggers[].direct` | `bool` | - | - | Trigger option (used by do: slugdrop). |
| `presets[].triggers[].off[]` | `number` | - | - | An item of triggers[].off. |
| `presets[].triggers[].remote` | `bool` | - | - | Trigger option (used by do: slugdrop). |
| `presets[].triggers[].beside` | `array<number>` | - | - | Trigger option (used by do: slugfire). |
| `presets[].triggers[].beside[]` | `int` | - | - | An item of triggers[].beside. |
| `presets[].triggers[].guns` | `int` | - | - | Trigger option (used by do: slugstorm). |
| `presets[].triggers[].lost` | `array<number>` | - | - | Trigger option (used by do: r36check). |
| `presets[].triggers[].lost[]` | `number` | - | - | An item of triggers[].lost. |
| `presets[].allies[].leash` | `number` | - | - | As the mission file's key of the same name (positions as [right, ahead] m). |
| `presets[].allies[].ammo_k` | `number` | - | - | As the mission file's key of the same name (positions as [right, ahead] m). |
| `presets[].allies[].a10_rack` | `bool` | - | - | As the mission file's key of the same name (positions as [right, ahead] m). |
| `presets[].triggers[].alt` | `bool` | - | - | Trigger option (used by do: guns). |
| `presets[].player.sword` | `bool` | - | - | The Type-79 drawn at the start. |
| `presets[].triggers[].pintles` | `bool` | - | - | Trigger option (used by do: guns). |
| `presets[].triggers[].name` | `string` | - | - | Trigger option (used by do: shot). |
| `presets[].player.shield` | `bool` | - | - | Option of 'player'. |
| `presets[].triggers[].mask` | `int` | - | - | Trigger option (used by do: rifles). |
| `presets[].player.sweep` | `string` | - | - | Option of 'player'. |
| `presets[].triggers[].left` | `int` | - | - | Trigger option (used by do: drain, grabcheck). |
| `presets[].triggers[].arms_safe` | `bool` | - | - | Trigger option (used by do: drain). |
| `presets[].player.shed_all` | `bool` | - | - | Every clinger thrown off at once. |
| `presets[].triggers[].text` | `string` | - | - | Trigger option (used by do: toast). |
| `presets[].log` | `number` | - | - | Print a WEIGHT line this often, s. |
| `presets[].player.w` | `number` | - | - | W held this much with boost. |
| `presets[].player.tsf` | `string` | - | - | Your machine (a scene whose machine isn't in the build is hidden). |
| `presets[].player.livery` | `string` | - | - | Option of 'player'. |
| `presets[].wing[].tsf` | `string` | - | - | Its own machine. |
| `presets[].player.unarmed` | `bool` | - | - | No rifles: bare hands. |
| `presets[].player.walk_slow` | `bool` | - | - | Option of 'player'. |
| `presets[].triggers[].deg` | `int` | - | - | Trigger option (used by do: pitch). |
| `presets[].triggers[].by` | `string` | - | - | Trigger option (used by do: crush). |
| `presets[].triggers[].choice` | `string` | - | - | Trigger option (used by do: panic). |
| `presets[].triggers[].phase` | `string` | - | - | Trigger option (used by do: check). |
| `presets[].triggers[].sd` | `bool` | - | - | Trigger option (used by do: check). |
| `presets[].triggers[].force` | `bool` | - | - | Trigger option (used by do: panic). |
| `presets[].triggers[].dying` | `bool` | - | - | Trigger option (used by do: check). |
| `presets[].player.voice_as` | `string` | - | - | Your own death in that pilot's voice. |
| `presets[].player.weightless` | `bool` | - | - | Clingers have no weight. |
| `presets[].triggers[].order` | `string` | - | - | Trigger option (used by do: weapons). |
| `presets[].triggers[].side` | `number` | - | - | Trigger option (used by do: watch). |
| `presets[].triggers[].back` | `number` | - | - | Trigger option (used by do: watch). |
| `presets[].lineup` | `bool` | - | - | The BETA lineup: labels, corpses, ] steps them through idle and death. |
| `presets[].beta[].label` | `string` | - | - | Lineup: its label. |
| `presets[].beta[].corpse` | `bool` | - | - | Lineup: killed where it stands. |
| `presets[].player.pintles` | `string` | - | - | 'empty': nothing on the pintles. |
| `presets[].player.hand_sword` | `string` | - | - | right \| left \| both \| two: a Type-79 in the hand from the launch. |
| `presets[].wing[].hand_sword` | `string` | - | - | A Type-79 in its hand. |
| `presets[].player.hands` | `object` | - | - | Each hand's item. |
| `presets[].player.hands.left` | `string` | - | - | gun \| shield \| sword. |
| `presets[].player.hands.right` | `string` | - | - | gun \| shield \| sword. |
| `presets[].wing[].hands` | `object` | - | - | Each hand's item. |
| `presets[].wing[].hands.left` | `string` | - | - | gun \| shield \| sword. |
| `presets[].wing[].hands.right` | `string` | - | - | gun \| shield \| sword. |
| `presets[].player.shield_kind` | `string` | - | - | Option of 'player'. |
| `presets[].triggers[].sword` | `bool` | - | - | Trigger option (used by do: kill). |
| `presets[].triggers[].fort` | `int` | - | - | Trigger option (used by do: fort_fire). |
| `presets[].triggers[].legs` | `array<number>` | - | - | Trigger option (used by do: fort_fire). |
| `presets[].triggers[].legs[]` | `int` | - | - | An item of triggers[].legs. |
| `presets[].triggers[].splash` | `bool` | - | - | Trigger option (used by do: fort_fire). |
| `presets[].triggers[].aim` | `string` | - | - | Trigger option (used by do: fort_fire). |
| `presets[].wing[].post` | `bool` | - | - | Option of 'wing[]'. |
| `presets[].wing[].melee` | `bool` | - | - | Option of 'wing[]'. |
| `presets[].wing[].pylons` | `string` | - | - | Its pintle load. |
| `presets[].defences` | `object` | - | - | Front-line defences (a mission's 'defences' block; points as [right, ahead]). |
| `presets[].defences.seed` | `int` | - | - | As the mission file's key of the same name (positions as [right, ahead] m). |
| `presets[].defences.garrison` | `string` | - | - | As the mission file's key of the same name (positions as [right, ahead] m). |
| `presets[].defences.lines` | `array<object>` | - | - | As the mission file's key of the same name (positions as [right, ahead] m). |
| `presets[].defences.lines[]` | `object` | - | - | An item of defences.lines. |
| `presets[].defences.lines[].line` | `array<any>` | - | - | As the mission file's key of the same name (positions as [right, ahead] m). |
| `presets[].defences.lines[].line[]` | `array<number>` | - | - | An item of defences.lines[].line. |
| `presets[].defences.lines[].line[][]` | `int` | - | - | An item of defences.lines[].line. |
| `presets[].defences.lines[].enemy` | `array<number>` | - | - | As the mission file's key of the same name (positions as [right, ahead] m). |
| `presets[].defences.lines[].enemy[]` | `int` | - | - | An item of defences.lines[].enemy. |
| `presets[].defences.lines[].depth` | `int` | - | - | As the mission file's key of the same name (positions as [right, ahead] m). |
| `presets[].defences.lines[].bunkers` | `int` | - | - | As the mission file's key of the same name (positions as [right, ahead] m). |
| `presets[].defences.lines[].wire` | `bool` | - | - | As the mission file's key of the same name (positions as [right, ahead] m). |
| `presets[].defences.lines[].hedgehogs` | `bool` | - | - | As the mission file's key of the same name (positions as [right, ahead] m). |
| `presets[].defences.lines[].mines` | `bool` | - | - | As the mission file's key of the same name (positions as [right, ahead] m). |
| `presets[].defences.lines[].searchlights` | `int` | - | - | As the mission file's key of the same name (positions as [right, ahead] m). |
| `presets[].defences.lines[].command` | `bool` | - | - | As the mission file's key of the same name (positions as [right, ahead] m). |
| `presets[].defences.lines[].ammo` | `int` | - | - | As the mission file's key of the same name (positions as [right, ahead] m). |
| `presets[].defences.lines[].guns` | `array<object>` | - | - | As the mission file's key of the same name (positions as [right, ahead] m). |
| `presets[].defences.lines[].guns[]` | `object` | - | - | An item of defences.lines[].guns. |
| `presets[].defences.lines[].guns[].type` | `string` | - | - | As the mission file's key of the same name (positions as [right, ahead] m). |
| `presets[].defences.lines[].guns[].count` | `int` | - | - | As the mission file's key of the same name (positions as [right, ahead] m). |
| `presets[].dummies` | `array<object>` | - | - | CQB training dummies facing you. |
| `presets[].dummies[]` | `object` | - | - | An item of dummies. |
| `presets[].dummies[].at` | `array<number>` | - | - | [right, ahead] m. |
| `presets[].dummies[].at[]` | `number` | - | - | An item of dummies[].at. |
| `presets[].dummies[].yaw` | `int` | - | - | Degrees. |
| `presets[].dummies[].scale` | `number` | - | - | Size (1 = an 18 m TSF's). |
| `presets[].wing[].duel` | `bool` | - | - | A sparring TSF walking at you. |
| `presets[].triggers[].burns` | `int` | - | - | Trigger option (used by do: retrocheck). |
| `presets[].triggers[].max_land` | `number` | - | - | Trigger option (used by do: retrocheck). |
| `presets[].triggers[].min_v0` | `number` | - | - | Trigger option (used by do: retrocheck). |
| `presets[].triggers[].max_heat` | `number` | - | - | Trigger option (used by do: hdcheck, retrocheck). |
| `presets[].triggers[].min_prop` | `number` | - | - | Trigger option (used by do: retrocheck). |
| `presets[].triggers[].dashes` | `int` | - | - | Trigger option (used by do: hdcheck). |
| `presets[].triggers[].dist` | `object` | - | - | Trigger option (used by do: hdcheck). |
| `presets[].triggers[].dist.<slot>` | `array<number>` | - | - | Trigger option (used by do: hdcheck). |
| `presets[].triggers[].dist.<slot>[]` | `int` | - | - | An item of triggers[]`.dist.<slot>`. |
| `presets[].triggers[].prop` | `array<number>` | - | - | Trigger option (used by do: hdcheck). |
| `presets[].triggers[].prop[]` | `number` | - | - | An item of triggers[].prop. |
| `presets[].triggers[].refused` | `int` | - | - | Trigger option (used by do: hdcheck). |
| `presets[].triggers[].refused_max` | `int` | - | - | Trigger option (used by do: hdcheck). |
| `presets[].triggers[].dv` | `object` | - | - | Trigger option (used by do: hdcheck). |
| `presets[].triggers[].dv.<slot>` | `array<number>` | - | - | Trigger option (used by do: hdcheck). |
| `presets[].triggers[].dv.<slot>[]` | `int` | - | - | An item of triggers[]`.dv.<slot>`. |
| `presets[].triggers[].prop_k` | `object` | - | - | Trigger option (used by do: hdcheck). |
| `presets[].triggers[].prop_k.<slot>` | `array<number>` | - | - | Trigger option (used by do: hdcheck). |
| `presets[].triggers[].prop_k.<slot>[]` | `number` | - | - | An item of triggers[]`.prop_k.<slot>`. |
| `presets[].triggers[].v_end` | `object` | - | - | Trigger option (used by do: hdcheck). |
| `presets[].triggers[].v_end.<slot>` | `array<number>` | - | - | Trigger option (used by do: hdcheck). |
| `presets[].triggers[].v_end.<slot>[]` | `int` | - | - | An item of triggers[]`.v_end.<slot>`. |
| `presets[].triggers[].min_agl` | `number` | - | - | Trigger option (used by do: hdcheck). |
| `presets[].triggers[].reach_max` | `number` | - | - | Trigger option (used by do: hdcheck). |
| `presets[].triggers[].kicks` | `int` | - | - | Trigger option (used by do: latchcheck). |
| `presets[].triggers[].ang` | `array<number>` | - | - | Trigger option (used by do: latchcheck). |
| `presets[].triggers[].ang[]` | `int` | - | - | An item of triggers[].ang. |
| `presets[].triggers[].x` | `array<number>` | - | - | Trigger option (used by do: latchcheck). |
| `presets[].triggers[].x[]` | `int` | - | - | An item of triggers[].x. |
| `presets[].triggers[].z` | `array<number>` | - | - | Trigger option (used by do: latchcheck). |
| `presets[].triggers[].z[]` | `int` | - | - | An item of triggers[].z. |
| `presets[].triggers[].in_max` | `number` | - | - | Trigger option (used by do: latchcheck). |
| `presets[].triggers[].over` | `object` or `bool` | - | - | Trigger option (used by do: hdcheck, latchcheck). |
| `presets[].triggers[].hover` | `bool` | - | - | Trigger option (used by do: latchcheck). |
| `presets[].triggers[].grounded` | `bool` | - | - | Trigger option (used by do: latchcheck). |
| `presets[].triggers[].size` | `array<number>` or `number` | - | - | Trigger option (used by do: blast, test_wall). |
| `presets[].triggers[].size[]` | `int` | - | - | An item of triggers[].size. |
| `presets[].triggers[].turn_deg` | `int` | - | - | Trigger option (used by do: test_wall). |
| `presets[].triggers[].latches` | `int` | - | - | Trigger option (used by do: latchcheck). |
| `presets[].triggers[].noe` | `bool` | - | - | Trigger option (used by do: latchcheck). |
| `presets[].triggers[].apex` | `array<number>` | - | - | Trigger option (used by do: hdcheck). |
| `presets[].triggers[].apex[]` | `int` | - | - | An item of triggers[].apex. |
| `presets[].triggers[].land_max` | `number` | - | - | Trigger option (used by do: hdcheck). |
| `presets[].triggers[].dir` | `object` | - | - | Trigger option (used by do: hdcheck). |
| `presets[].triggers[].dir.<slot>` | `array<number>` | - | - | Trigger option (used by do: hdcheck). |
| `presets[].triggers[].dir.<slot>[]` | `int` | - | - | An item of triggers[]`.dir.<slot>`. |
| `presets[].triggers[].chained` | `int` | - | - | Trigger option (used by do: hdcheck). |
| `presets[].triggers[].overheat` | `bool` | - | - | Trigger option (used by do: hdcheck). |
| `presets[].triggers[].over.peak` | `array<number>` | - | - | Trigger option (used by do: hdcheck). |
| `presets[].triggers[].over.peak[]` | `int` | - | - | An item of triggers[].over.peak. |
| `presets[].triggers[].over.at1` | `array<number>` | - | - | Trigger option (used by do: hdcheck). |
| `presets[].triggers[].over.at1[]` | `int` | - | - | An item of triggers[].over.at1. |
| `presets[].triggers[].over.at2` | `array<number>` | - | - | Trigger option (used by do: hdcheck). |
| `presets[].triggers[].over.at2[]` | `int` | - | - | An item of triggers[].over.at2. |
| `presets[].triggers[].over.at3` | `array<number>` | - | - | Trigger option (used by do: hdcheck). |
| `presets[].triggers[].over.at3[]` | `int` | - | - | An item of triggers[].over.at3. |
| `presets[].triggers[].g_min` | `object` | - | - | Trigger option (used by do: hdcheck). |
| `presets[].triggers[].g_min.<slot>` | `int` | - | - | Trigger option (used by do: hdcheck). |
| `presets[].triggers[].shed` | `int` | - | - | Trigger option (used by do: hdcheck). |
| `presets[].triggers[].fewer` | `bool` | - | - | Trigger option (used by do: hdcheck). |
| `presets[].triggers[].min_ace` | `int` | - | - | Trigger option (used by do: hdaicheck). |
| `presets[].triggers[].min_heat` | `number` | - | - | Trigger option (used by do: retrocheck). |
| `presets[].triggers[].latched` | `int` | - | - | Trigger option (used by do: grabcheck). |
| `presets[].triggers[].right` | `int` | - | - | Trigger option (used by do: grabcheck). |
| `presets[].civilians` | `array<object>` | - | - | People standing about. |
| `presets[].civilians[]` | `object` | - | - | An item of civilians. |
| `presets[].civilians[].beta` | `int` | - | - | A beta group index: placed in front of it. |
| `presets[].civilians[].front` | `number` | - | - | m in front of that group. |
| `presets[].civilians[].n` | `int` | - | - | Figures. |
| `presets[].triggers[].civ` | `int` | - | - | Trigger option (used by do: eat). |
| `presets[].tsf_kneel` | `number` | - | - | Your machine kneeling (0 standing .. 1 on its knee). |
| `presets[].pilot_figures` | `array<object>` | - | - | Your pilot standing there. |
| `presets[].pilot_figures[]` | `object` | - | - | An item of pilot_figures. |
| `presets[].pilot_figures[].at` | `array<number>` | - | - | [right, ahead] m. |
| `presets[].pilot_figures[].at[]` | `number` | - | - | An item of pilot_figures[].at. |
| `presets[].pilot_figures[].yaw` | `int` | - | - | Degrees. |
| `presets[].infantry` | `array<object>` | - | - | Army soldiers standing there. |
| `presets[].infantry[]` | `object` | - | - | An item of infantry. |
| `presets[].infantry[].at` | `array<number>` | - | - | [right, ahead] m. |
| `presets[].infantry[].at[]` | `number` | - | - | An item of infantry[].at. |
| `presets[].infantry[].yaw` | `int` | - | - | Degrees (default 180: at you). |
| `presets[].civilians[].at` | `array<number>` | - | - | [right, ahead] m. |
| `presets[].civilians[].at[]` | `number` | - | - | An item of civilians[].at. |
| `presets[].allies[].face` | `number` | - | - | As the mission file's key of the same name (positions as [right, ahead] m). |
| `presets[].story.resupply.convoy_ago` | `number` | - | - | Option of 'story.resupply'. |
| `presets[].launch` | `string` | - | - | 'tube': THE SEAWALL's launch tubes, else the hangar. |
| `presets[].story.inspect` | `bool` | - | - | AI off, BETA frozen. |
| `presets[].story.pre[][][]` | `object` or `int` | - | - | An item of story.pre. |
| `presets[].story.pre[][][].x` | `int` | - | - | Option of 'story.pre[][][]'. |
| `presets[].story.pre[][][].z` | `int` | - | - | Option of 'story.pre[][][]'. |
| `presets[].story.pre[][][].first` | `number` | - | - | Option of 'story.pre[][][]'. |
| `presets[].story.pre[][][].fort` | `array<number>` | - | - | Option of 'story.pre[][][]'. |
| `presets[].story.pre[][][].fort[]` | `int` | - | - | An item of story.pre[][][].fort. |
| `presets[].story.pre[][][].fort_wake` | `number` | - | - | Option of 'story.pre[][][]'. |
| `presets[].story.divers_test` | `object` | - | - | Option of 'story'. |
| `presets[].story.divers_test.at` | `number` | - | - | Option of 'story.divers_test'. |
| `presets[].story.divers_test.own` | `array<number>` | - | - | Option of 'story.divers_test'. |
| `presets[].story.divers_test.own[]` | `int` | - | - | An item of story.divers_test.own. |
| `presets[].story.solo` | `bool` | - | - | Option of 'story'. |
| `presets[].story.spectate` | `bool` | - | - | Autopilot and free camera. |
| `presets[].alpha` | `object` | - | - | THE ALPHA TANK-CLASS in the drift's cavern. |
| `presets[].alpha.in` | `number` | - | - | Option of 'alpha'. |
| `presets[].alpha.lat` | `int` | - | - | Option of 'alpha'. |
| `presets[].cavern_start` | `object` | - | - | Put in the drift's cavern once. |
| `presets[].cavern_start.bk` | `number` | - | - | Option of 'cavern_start'. |
| `presets[].cavern_start.lat` | `number` | - | - | Option of 'cavern_start'. |
| `presets[].cavern_start.alt` | `number` | - | - | Option of 'cavern_start'. |
| `presets[].triggers[].kind` | `string` | - | - | Trigger option (used by do: blast). |
| `presets[].wing[].ace` | `string` | - | - | An ace style (data/pilot_ranks.json ace_styles). |
| `presets[].wing[].hostile` | `bool` | - | - | An enemy TSF (MeleeAI). |
| `presets[].wing[].foe` | `string` | - | - | me \| wing \| any. |
| `presets[].wing[].spar` | `bool` | - | - | Option of 'wing[]'. |
| `presets[].hostiles` | `array<object>` | - | - | Enemy TSFs beyond the four slots. |
| `presets[].hostiles[]` | `object` | - | - | An item of hostiles. |
| `presets[].hostiles[].at` | `array<number>` | - | - | [right, ahead] m. |
| `presets[].hostiles[].at[]` | `int` | - | - | An item of hostiles[].at. |
| `presets[].hostiles[].class` | `string` | - | - | PILOT CLASS. |
| `presets[].hostiles[].ace` | `string` | - | - | Ace style. |
| `presets[].hostiles[].pylons` | `string` | - | - | Pintle load. |
| `presets[].hostiles[].foe` | `string` | - | - | me \| wing \| any. |
| `presets[].triggers[].id` | `string` | - | - | Trigger option (used by do: say). |
