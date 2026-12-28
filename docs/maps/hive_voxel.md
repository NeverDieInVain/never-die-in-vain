# THE HIVE: TUNNELS FROM VOXELS (an experiment beside the trunk)

Status 2026-12-24: a whole level, gate to core, with branches, obstacles, the trunk's gates and hazards, the Superior at the bottom, and a
director pacing it (debug scenes only; no mission on the board). The Developer: "wouldnt it be easier to produce a voxel based map with large wide
tunnel sections in it? would allow for much more variation", then "generate some voxel terrain type tunnel sections ... the existing meshy
models as a loose reference point ... include proper collision, pathfinding for beta and TSFs". THE TRUNK (docs/maps/hive_trunk.md) is
unchanged; this is a separate zone, `hive_voxel`.

**Open it:** SETTINGS > DEBUG SCENES > HIVE: VOXEL TUNNELS (PREVIEW) / SWARM TEST / FIGHT / THE DESCENT (the whole
level with the wing, 4,284 BETA in 17 waves) / HIVE: DESCENT (THE WHOLE WAY DOWN) (`hive_voxel_mission`: the directed one, the one to play) / THE LAST
STRETCH / A SURGE AT ONCE, or `-- --debug-scene=hive_voxel`.

**How it's built:** `python tools/gen_hive_voxel.py` (about 110 s on every core; `--preview` also writes top and side maps to
deliverables/hive_map/voxel/). One signed distance field (4 m voxels, + in the open) carved by smooth unions of:
- **tunnels**: curves through control points (floor centre, floor height, half width, height floor to crown); the section an ellipse cut by
  a flat, earthy floor; walls wandering (noise at two scales), the trunk's ribs partial and deeper in, strata steps. A tunnel's `splits`
  make graph vertices along one curve (one curve for the field: no seam where its edges meet).
- **caverns**: a domed blob with a flat floor and rock pillars left standing (a pillar in a BETA lane is left out: `clear_pillars`).
  Every way in must end well inside a cavern (`check_ports`), or a skin of rock is left across its mouth.
- **shafts**: the chimney (hall to deep run) and the pit (crossing to low run). Each stands over the side of the tunnel under it, so one
  wall ("wall") runs unbroken to the floor for the BETA to climb.

The union is smooth on the walls (junctions blend, no seams) but not at the floors: a smooth max of two floors at one height digs a pit
k/4 deep at every junction, so its reach shrinks to almost nothing within 30 m of either floor (`union`).

Everything comes from that one field, so it all agrees:
- **the mesh**: marching cubes in 192 m tiles, LODs at 4, 8 and 16 m to 450 / 1200 / 3600 m; normals off the field, ambient occlusion
  baked, how near the floor's conduits, how "grown" (bone-like) it is. Cut at 6.6M tris for the nearest LOD,
  then thinned to 1.5M (`tools/hive_slim.py`, meshoptimizer: within 0.22 / 0.7 / 2 m of the surface by LOD, chunk edges kept so no cracks). `shaders/hive_voxel.gdshader`: the trunk's Meshy rock texture triplanar (only the sides with any
  weight read), the grain over it, the dry green sheen on the ridges with depth; pitch black and the lamps, as the trunk.
- **sections**: every tile with open space is a HiveTunnels section, with what it can see worked out by rays in the generator (108 of 586
  on average); the rest, and the BETA in it, aren't drawn.
- **collision** (`scripts/voxel_tunnels.gd`, a HiveTunnels: everything else talks to it as before): the field in 8^3 bricks (a byte a
  voxel, 0.5 m steps; 15 MB). `collide` pushes a machine out along the field's gradient, `ray` sphere-traces rounds, `is_free`,
  `bore_r_at` (a 16 m grid of the bores' widths: Destroyer-class kept out of the burrow). The lookups run in C++ (`VoxField`, docs/native_swarm.md; `--voxel-gd`: the
  script's own, same answers). A call, script / C++: sdf 2.6 / 0.7 us, floor_at 4.1 / 1.4, collide 20 / 1.4, ray 6.7 / 0.6.
- **floors**: every floor of every 4 m column (levels over one another: the deep run under the hall), floor_at blending four columns.
- **the TSFs' navmesh**: every 12 m column's floors where a machine's middle (16 m up) is 10 m clear of the rock, joined as quads where all
  four corners are and the slope is under 37 degrees; only pieces joined along edges kept (that's all the navigation server joins). One
  piece, about 25,000 quads, through the squeeze and down the ramp. The wing follows over it (`_tunnel_move`) like the trunk's.
- **the BETA's graph** (TunnelNav): the curves' floor lines, the hall's lanes port to middle, the chimney a climb. Each point also carries
  the rock's distance from the axis at 16 angles round the section (`walls`): a creature stands on the floor's own spread or on the wall
  and crown as they really are, not on a circle (`TunnelNav._wall_at`), and "open" where there's no wall to crawl on (caverns, side mouths): crawlers
  come down to the floor before it. Spawns: `mouth` at the burrows and the core's three dead-end ways, `den` in the vault, `shaft_top` / `shaft_bottom`.

**The stretch** (`stretch()`, 2026-12-24, "make the tunnels long, and with some Z level verticality"): TUNNELS, CAVERNS, POINTS and LIGHTS are laid out by
hand at the first size, then drawn out 1.4 times, across and down, the caverns keeping theirs; between its control points every tunnel climbs and
dives (ROLL). `check_apart()` prints CLOSE where two bores that don't meet nearly do. Coordinates in the tables are the first size's, in game the stretched.
tools/gen_hive_spire.py builds on this file: keep its names.

**The level** (17 km gate to core, 1,200 m down): the gate run (a burrow off it) to THE FORK; the east trunk or the west drift, rejoining in
THE HALL; the chimney or the spiral ramp down to THE DEEP RUN; THE GALLERY; then THE NAVE (big) or THE WARREN (small; THE CUT joins the
two); THE CROSSING, with the pit in its floor; THE LONG SPIRAL or the pit, down to THE LOW RUN; THE CORE, a 1.5 km cavern, the Superior
(60% of the trunk's size) at its far side. Ways past the big rooms, each tighter than what it skips:
- THE PLUNGE: west drift to the deep run, past the hall. THE SHOULDER: east trunk to the ramp's far side, round the outside of the hall.
- THE UNDERCROFT: a level of its own under the gallery, the nave and the crossing (4 km); THE WELL, a shaft in the nave's floor, drops into it.
- THE LONG DROP: the warren to the low run, past the crossing and the spiral. THE BACK WAY: through the vault to the core's west wall.

**What stands in the way** (`plan` in the generator: OBSTACLES, GATES, TURRETS, PUSTULES, HOLE_*; planned along each curve, carved into the
same field): baffles (a wall from one side, the next from the other), lintels (a comb down to 44 m over the floor), humps (a ridge with a
lintel over it), irises, columns, fangs, one about every 170 m, so there's no straight run for NOE. The BETA's line goes through the gaps
(`lane_at`); no gap is under 62 m wide (the navmesh's 12 m cells broke at 42). Ten sealers (shot open: they clench when hit, then draw
back into their rim like a ring of muscle, `gape` in shaders/hive_machine.gdshader; each on a short graph edge of its own), turrets with a stinger, pustules: the trunk's own (HiveTunnels, HiveDefences). A pustule or turret that's gone takes its solids with it.

**The burrows** (layout `holes`, about 560): s (8.5 m, anywhere round the walls: Tank- and Warrior-class), m (15 m: Grapple-class), l (31 m, at the
floor: Destroyer-class). `TunnelSwarm.spawn_hole` brings one BETA up a burrow's bore and out onto the wall it opens in.

**The BETA's new ways** (TunnelNav, this map only): M_SURF, near its prey a Tank-class (and a third of the Warrior-class) goes over the rock itself,
floor, wall or crown, every third one making for over your head; M_LEAP, a Tank-class crouches half a second and springs, from up to 82 m off a
wall or the crown, 42 m off a floor. One that hits holds on as a surface one does (`Swarm._latch_on`: the sword meets it, the shake throws
it), through a sleeping formation of 48 the debug scene makes (`TunnelSwarm.LEAP_NEST`).

**The director** (`scripts/hive_director.gd`; a scene's `"tunnel_swarm": {"pool": {...}, "director": {...}}`): QUIET, TRICKLE, FIGHT, TRICKLE, SURGE (340, the
rock shaking 4 s before), then QUIET again always. High strain cuts a fight short. A shut sealer in front of you brings one surge.
Over 150 km/h toward the core for 8 s, BETA drop into the way ahead, more each time. The wing's hive lines (`HiveLines`) go with the turns.
Its BETA are a pool, used again once dead and gone (3 bits in the snapshots tell a client one lives again).

**BETA at full size** (scripts/tunnel_swarm.gd, both hive maps): only those in (`TunnelNav.act`) are stepped; only those in a visible
section are drawn, in two bands (full mesh, middle LOD past 150 m). Waves can wait for a place: `"at"` a named point, `"r"` m. `"lose"`: m
left behind, out of sight, after which a BETA is taken away.

**Costs** (2026-12-10, RTX 4090 / i5-12400, 1280x720): carried through empty, 587k tris a frame (the 4 km first network: 708k). The
descent's first fight 60 fps, 1% low 41, 661k tris. 1,500-2,400 BETA in: the swarm 2.7 ms a frame.

**The optimising pass** (2026-12-24; old and new run headless side by side, HIVE: DESCENT, A SURGE): physics 3.94 -> 3.16 ms a tick, the
defences 0.73 -> 0.26, the wing 1.08 -> 0.79. Triangles a frame 1.03M -> 0.67M; load of the map 2.4 -> 1.5 s; the .bin files 116 -> 52 MB. Frame
rates on the 4090 differ by less than one run does from the next, so no figure for them.
- The navmesh goes to the server in 384 m blocks; a way shorter than 700 m is asked for among the blocks round it (0.4 ms, 2.4 before), and
  a wing machine keeps its way 2 s while its place hasn't moved.
- MODEL DETAIL potato / low: the rock shader's LITE variant (no second tiling, layers or relief).
- Resting tails move every 4th or 10th tick far off; a pustule gone takes its solids out of its own grid cells only (20 ms in a tick before).
- Every mission: the 96 clinging Tank-class (Allies) and the 700 gore chunks are drawn only as far as they're in use (271k and 56k tris a frame before).

**Tests:** `--voxel-test` (VOXEL TEST at 1 s: every named point on a floor and out of the rock, a navmesh path between every pair, a
machine on every navmesh vertex not pushed, every graph point on a floor with its axis in the open, rounds stopped by the floor, the
costs). `--tunnel-swarm-check` (SWARM CHECK every 5 s: each BETA's body, along the normal it stands on, in the open; floor walkers not under
a floor; how many on the walls and the crown). `--tunnel-lead=<m/s>` with HIVE: VOXEL TUNNELS, FIGHT (WING TEST: you carried from the hall
down the ramp to the deep run, the layout's `lead_to`). `--tunnel-tour=DIR` screenshots at every named point.
`--voxel-parity` with `--voxel-test`: the C++ lookups against the script's at 12,000 places.

**The wing in there** (2026-12-24): it turns onto a tunnel target standing easy too (it faced the surface's threat bearing), picks what its guns can be
brought to bear on, and lines a shot up before it looks for another. HIVE: DESCENT, A SURGE, 44 s, the player standing still: 134 kills and none lost (23 and two before).

**Not done yet:** co-op untested with the director, the leaps and the pool (built for it, never run with two machines). A BETA cutting a shaft's rim
can dip into the rock for a tick (0.05% of samples), so the strict swarm check reads FAIL. The .bin files (mesh 18 MB, field 19 MB, floors
2.4 MB) are committed as of 2026-12-11, for the release build (the Developer's OK; the look itself isn't approved yet).

## The rock's look, second round (2026-12-24)

The Developer: "improve graphical quality and try to match the pieces with the walls, and check any lumpy terrain".
- Shapes: nothing under about 20 m across goes into the field (4 m voxels turn it to teeth). Obstacles are blended 24 m into the wall (`smin`), the wall's foot 8 m
  into the floor; only lips and tips are worn pale. A cavern's buttresses fade before its crown (they all ran into one point over the core).
- `tools/hive_rough.py`: the metres of sharp edge a 1000 m2 and the worst places. 25.9 m over 45 degrees before, 3.3 after. Left: a ragged floor lip by the hall's east port (792, -120, -2472).
- `tools/gen_hive_rock_normals.py` bakes the relief (`assets/hive/tex/hive_rock_n.png`): taken from the screen's own pixels it speckled up close. GPU at 1080p: 0.21 -> 0.25 ms, LITE 0.20 -> 0.17.
- Turrets, pustules and sealers turn into the same rock where they meet it (`rock_at` in shaders/hive_machine.gdshader, set by VoxelTunnels only); the floor's heaped round their feet.
- The conduits: one stops short where two come within 16 m; no wandering near a tunnel's ends; the thinner judges the whole 24 m of `line_m` (`W_LINE`), or the drawn line kinks.
- BETA come out of a burrow by way of its mouth (`TunnelNav.emerge`): straight to their place they cut up to 15 m through the rock. They still graze it by about 1 m squeezing out.
- `python tools/hive_look.py OUTDIR [spots]`: a few spots carved and photographed in a minute, no full bake (`--shoot`: a shader change only). `HIVE_RAW=file` on a bake keeps the mesh unthinned.
