# Big BETA for mods: how the code fits together

**These are prototypes for modders to build on** (the Developer 2026-12-23: "make it clear these are prototypes for modders to build off of"),
not finished enemies. None is in the game's own missions. Say so wherever players read about them: MODDING.md, the mod kit, the
mission builder and the changelog.

For whoever adds or changes a base. The player-facing text goes in MODDING.md.

- `scripts/beta_big.gd` (BetaBig): reads `data/beta_big.json`, checks it, makes them (`"big_beta"` in a mission, or `--big=<id>,<m ahead>,<m right>` in a test).
- `scripts/big_creature.gd` (BigCreature): the shared body of a new creature: spheres, rounds, blasts, blades, death, net.
- Each base is one script with `const MOD_NUMS` and `static func mod_make(main, d, at, yaw, id)`.

| Base | Script | What it is |
|---|---|---|
| `tunneler` | `big_tunneler.gd` | tunnels to a spot, comes up, lets BETA out |
| `spitter` | `big_spitter.gd` | ranged: a lobbed projectile, and a long whip |
| `artillery` | `big_artillery.gd` | long range: salvos on a high arc, marked where they land; the shells leave gas or smoke (`beta_smoke.gd`) |
| `alpha` | `alpha_tank.gd` | the Alpha Tank-class, the example "aberrant" |
| `fort_laser` | `big_fort_laser.gd` | a Fort-class with nine laser eyes, several firing at once; model by depibon. Its firing is its own `MOD_NUMS` (`gap_s`, `pick`, `drop_s`, the `*_block` switches), not `beta_kinds.json`'s `fire` |
| `reaver` | `reaver.gd` | THE REAVER, a TSF-shaped BETA (modders may have it: the Developer 2026-12-23) |

Every number a mod can set is a key of `MOD_NUMS`: `[min, max, the game's]`. A mod copies an entry with `"from"`.

BETA that come out of a big one (`scripts/big_reserve.gd`): the swarm makes every BETA at the mission's start, so a base with
`static func mod_reserve(d, at, id, room)` gets formations added to the mission then, asleep, and lets them out itself
(`BigTunneler._let_out`). A creature a TSF should bump off: `solid()` true. Tests: `--auto=bighunt` stands and shoots its softest part.

## Balance (2026-12-24)

A starting point, not a finished fight. A pilot standing still with three AI wingmen, on open ground: the spitter lasts about 20 s,
the BRUTE about 25 s, the artillery (from 600 m) about 55 s, the tunneler two visits. Before: the spitter 13 s, the artillery 31 s.
A blade goes through the hide (`cut_dmg`: a heavy cut's; a quick one 42 % of it): 15 to 24 heavy cuts, half that on a weak spot.
The wing: a big BETA as a target ends standing easy (`WingmanCore._update_idle`), and one stood over a downed friendly is fired on
(`_bb_on`).
