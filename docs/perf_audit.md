# Performance & latency audit (2026-10-06)

Standing priority: FPS first, then internet-multiplayer latency.

## Baseline (RTX 4090, `--prof --disable-vsync`)
- Idle cruise: ~190 fps solo; ~150 fps with 3 AI wingmates (~100 draws per mech model)
- Combat (`--auto=full --start=3700`, ~230 individual BETA): 39-48 fps, about 10 ms of script per frame
  - swarm 2-4 ms, gore 1.2-2.7 ms, lasers 1.3-2.1 ms, weapons 0.8-1.8 ms, wingmen 0.5 ms, cockpit 0.4 ms
- It is CPU-bound, not GPU-bound. A slow frame can cause up to 3 physics steps on the next, so it gets worse.

## Ranked fixes — status
1. [in progress] Gore: loop only flying gibs, expire landed ones by timestamp, skip far kills (1-3 ms)
2. [done, pass 3] Laser ceiling: 20/10 Hz samples at the predicted position, interpolated; inlined height lookups, walls hoisted, no allocations (1.5 -> 0.2 ms per tick)
3. [todo] Sensor feeds: side and chin at 30 Hz staggered, off in chase view, shorter far plane and cull mask; [in progress] MFDs set to UPDATE_ONCE
4. [done] The host's BETA AI targets RemotePilot.sim_pos (newest packet + velocity x age, age = time since arrival + rtt/2, capped 0.2 s), not the delayed display position
5. [done] Client: stale BETA puppets are hidden (0.6 s unheard outside the radius, 4 s inside); _place only when moved; no per-tick allocation
6. [done] Reliable kills/hides/hit+splash requests batched per frame per destination; pilot states and shots batched per frame (shots 15 B/round, tracers stay exact); ENet channels; range-coder compression
7. [done] Snapshot: 8 B per creature quantized, under 1,200 B per packet, nearest 72 at 20 Hz and the rest dead-reckoned + round-robin, timestamped, interpolation buffer
8. [done] Client-predicted kills (direct hits and own splash; host confirms; ~3% taken back)
9. [in progress] Tracers, puffs and bombing fx as pooled MultiMeshes; [done, pass 3] swarm.trace: grid DDA, no allocations; remote cosmetic rounds past 1 km not traced
10. [done, perf pass 2 + TSF v2] Mech-model boxes merged per rigid part (one vertex-coloured mesh per pivot, ~94 -> ~32 draws) and a far silhouette; TSF v2 (`--tsf=v2`, [display] tsf_model) goes further: shaped armour still one mesh per pivot, both hip racks one mesh, pintle mounts in the torso mesh (35 vs v1's 44 visible meshes per model; see "TSF v2" below)

## Next tier
- [done, pass 3] Swarm per-tick allocations; per-chunk near/far LOD (700 m cells + whole-formation box HLOD)
- [done, pass 4] Swarm hot state as packed arrays (hybrid: see "Perf pass 4"); [done 2026-10-25] the host's per-creature step in C++ (GDExtension: "The native swarm" below, docs/native_swarm.md)
- [optional, not done] Mid-distance think rate (e.g. 80-160 m every other tick, drawn every tick): would need per-tick placement of the skipped ones to stay invisible, and only saves the think part (~3 us each)
- Adaptive remote-pilot interpolation delay, nudging the clock on every packet
- [in progress] HUD static/dynamic split
- Optional "responsive view": cockpit.gd smooths the head/sensor view about 100-150 ms behind the mouse

## Bandwidth (estimate, 4 humans)
- Host upload: ~1-2 Mbit/s typical, ~3.5 Mbit/s worst. Dominated by BETA snapshots (14 B per creature, 15 Hz, no compression, fragmented above about 100 BETA).
- Client upload: ~50-70 kbit/s.

## Measured (tools/mp_test.sh, --auto=full, host + 1 client)
- Host to client, cruise 9.4 KB/s; combat 100-113 KB/s, of which BETA snapshots are 88-107 KB/s (~7 KB per snapshot, ~6 fragments, 14/s)
- Client to host: 3.1 KB/s
- RTT 20 ms on LAN; ~210 ms with --netsim=150,30,2
- So with 3 clients the host would upload 300+ KB/s in combat. Snapshot redesign is the top network item.

## Test tools [done]
- `--host [--wait=N] [--timeout=S]`, `--join=IP` go straight into the mission
- `--netsim=lag,jitter,loss`, `--netstats`
- `tools/mp_test.sh [-t secs] [-a auto] [-n lag,jitter,loss] [-s shots] [-o dir] [-p port] [-c clients] [-x client args] [-y host args]`

## Netcode overhaul (measured: tools/mp_test.sh -a full, host + 1 client, host -> client in combat)
| | before | after |
|---|---|---|
| app level | 100-128 KB/s (beta 88-117) | 26-27 KB/s (beta 20-21, state 4.5, shots 0.8) |
| on the wire (ENet, range coder) | 110-130 KB/s | 22-24 KB/s |
| messages/s | 125-140 | 58-73 |
| client -> host | 3.1 KB/s | 2.2-2.5 KB/s |
| 3 clients at 150 ms, host upload | ~300 KB/s app (clients can't keep up) | 57-65 KB/s app |
| near-BETA smoothness on the client at 150/30/2 (mean accel / hitches) | 140-215 m/s2 / 7-12% | 30-110 m/s2 / 1-3% |
| same at 0 ms | | 22-30 m/s2 / 1.2-1.8% (the host's own sim: ~3 m/s2 / 0.15%) |
| client swarm cost in combat | 13-20 ms/frame | 7-9 ms/frame |
| host snapshot build | ~0.5 ms per client at 15 Hz | ~0.7 ms per client at 20 Hz, one client per physics tick |
- RTT is unchanged (~20 ms LAN, ~210-250 ms with --netsim=150,30,2): the gain is fewer, smaller, unfragmented packets.
- `--netstats` prints NET lines and SMOOTH lines (smoothness, playback delay, predicted kills); PROF has "net"/"snap" and each remote pilot's delay and sim lead.
- The host's debrief prints a TEST line in test mode.

## Perf pass 3 (solo: --auto=full --prof; ms per physics tick = ms/frame x fps / 60)
| hunt_laser | before | after |
|---|---|---|
| approach (lasers alive, no BETA near): fps / lasers | 220 / 1.49 ms | 250-266 / 0.19 ms |
| herd fight (280+ actives): fps / swarm / weapons / gore | 191 / 2.76 / 0.65 / 0.86 ms | 195-212 / 2.45-2.65 / 0.36 / 0.83 ms |
| draws (main view), approach / in the herd | 194 / 152-191 | 163 / 180-217 |
- op_three_nests --nest=3, nest fight at 280+ actives: fps 111-124, swarm 2.1-2.3 ms/tick, gore ~0.9 ms/tick (no baseline run yet).
- Host + 3 clients (mp_test -c 3 -n 150,30,2, 4 games on one PC): host 43-48 fps in combat both before and after
  (swarm ~2.8-3.2 ms/tick, snap ~1 ms, net ~1 ms); client SMOOTH 80-112 m/s2, 2.6-4.2% hitches before and after.
- The laser change keeps the same charge/fire ticks for --auto=ascend; --lasercheck prints the interpolation error.
- The per-chunk LOD trades CPU draw calls for GPU: in the herd the world view's GPU time drops ~27% (0.30 -> 0.22 ms on
  the 4090), but chunks within 1.6 km now draw detailed meshes in every view (more draws, ~3% lower fps on the 4090
  standing 1.6 km off the herd). The HLOD keeps far formations at one draw per kind.
- Host swarm: --prof prints a SWARM line; each stepped individual costs ~12 us solo, ~16 us on a busy host.
  Next steps are in "Next tier". (Pass 4: ~6 us solo, ~8-9 us on a busy host.)

## Perf pass 4: the host's BETA simulation (2026-10-07)
Profiled first (section timers inside the step): the cost was hundreds of small GDScript operations, not any one
thing: the pilots' sim_pos getter and KINDS lookups per creature, five calls per step (nearest target, terrain
height, _place, _attack, _grid_add), and the 32 m grid rebuilt every tick for every active individual, including
the ones not thinking that tick. A MultiMesh write is only ~0.1 us, so batching those was not worth it.
- Per-tick target arrays (position, pull); per-kind tables; cd, near_d, kind, ring offset, MultiMesh slot, chunk rect
  and the latched/swing/air flags in packed arrays by creature id. The creature Dictionary stays the record every
  other script reads (pos, yaw, alive, kind, hp, latched, air, lift...); cd and near_d now live only in the arrays.
- Nearest target, terrain height, MultiMesh write and grid insert inlined in the step.
- Host grid kept from tick to tick (a creature moves cell only when it crosses one; leaves when it dies, latches on
  or goes dormant; a corpse still stays until the next tick, as before). Clients still rebuild theirs every tick.
- Activation: chunks with nobody left in the mass are skipped; the dormant wake check reads the pilots once.
- Snapshots: what each client was last sent is in packed arrays by id; the extrapolation is inlined.

| solo, --prof --disable-vsync, >= 250 actives | before | after |
|---|---|---|
| op_three_nests --nest=3, nest fight: swarm step | 1.92 ms/tick (13.1 us per thinking BETA) | 0.96 ms/tick (6.3 us) |
| hunt_laser herd fight: swarm step | 2.37 ms/tick (12.4 us) | 0.91 ms/tick (6.0 us) |
| op3 after the bombing (pilots near ~750 dormant): activate | 0.25 ms/tick, worst tick ~4 ms | 0.07 ms/tick, worst ~1.1 ms |

| host + 3 clients (mp_test -c 3 -n 150,30,2), in the fight | before | after |
|---|---|---|
| swarm step | 2.82 ms/tick (16.9 us per thinking BETA) | 1.43-1.48 ms/tick (8.2-9.4 us) |
| swarm (PROF, whole update) | 3.37 ms/frame | 1.94-2.00 ms/frame |
| snap | 0.92-0.99 ms/frame | 0.83 ms/frame |
| host script total (PROF items) | 7.0 ms/frame | 5.6-5.8 ms/frame |
| host upload / client SMOOTH | 51 KB/s app, 70 KB/s wire; 63-78 m/s2, 2.4-3.4% | the same (within run-to-run noise) |
| host + 1 client (mp_test -n 150,30,2): swarm step | 2.37 ms/tick (15.7 us) | 1.25 ms/tick (8.4 us) |
| ... host upload / client SMOOTH | 22.6 KB/s app, 20.2 KB/s wire; 51 m/s2, 1.3% | 22.6 / 20.2 KB/s; 45 m/s2, 0.9% |

- No gameplay change, checked with a deterministic A/B: fixed step (--fixed-fps 60), audio off, seeded global RNG,
  cosmetic scripts on their own RNG; hunt_laser to the debrief, op_three_nests --nest=3 through the bombing, brawl
  (leaps, latches, swings) and dtest --daim=cycle (310 Destroyer hits) give bit-identical BETA positions, yaws,
  lifts, kills, leaps, latches, swings and Destroyer hits to the original, and byte-identical snapshot packets
  against the step before the snapshot change. (The packets differ from the original only in the order creatures
  sit in a grid cell, i.e. which of equidistant ones at the edge of the nearest 72 goes first.)
- Known quirk, kept as it was: a Grappler starting its swing has its hidden near-mesh instance re-placed that same
  tick (it also moved), so that instance stays drawn beside the swing mesh while it swings.
  Next steps are in "Next tier".

## Terrain overhaul: zone "kitayama" (2026-10-07, RTX 4090, --prof --disable-vsync)
| | corridor (old map) | kitayama (new zone) |
|---|---|---|
| cruise, solo (--auto=cruise --solo): fps mean / p10 | 359 / 323 | 370 / 342 |
| hunt_laser --auto=full with the wing: fps mean / p10 | 231 / 166 before, 233 / 161 after (unchanged) | 233 / 151 |
| draws (all views), cruise | ~240 | ~255 |
| world viewport GPU, cruise / combat | ~0.35 / 0.65 ms | ~0.43 / 0.75 ms |
| props build at load | 0.2-0.25 s (15.8k breakables) | ~1.05 s (137k breakables: 2,045 buildings, ~135k trees) |
- Script time per frame is the same in both: buildings cost nothing until touched; collision and round traces use the 100 m grid, and rounds more than 26 m over the ground skip the building trace.
- Buildings: one MultiMesh per kind per village / 2 km farm chunk (near, to 2.6 km), one box-per-building far LOD per group (2.6-9 km). A collapse is a transform tween plus pooled debris: no physics.
- Weather: rain is one mesh (one draw in the main view, no per-frame script beyond one uniform); fog is the environment's distance + height fog. Rain, dusk and fog all ran at 440-480 fps on the training-mission tour (about the same as clear).
- Network: a knocked-down building, tree or pole is 5 bytes (EV_PROP) inside the frame's batched reliable event message instead of its own RPC (NET_PROTOCOL 2). In the mp_test raze run the "hits" category stays at ~0.0 KB/s.

## Breakable scenery pass (2026-10-07, RTX 4090, --prof --disable-vsync; other Godot runs on the PC made GPU numbers noisy)
- Building wrecks: one wreck MultiMesh per kind (all 3 variants in one mesh; the shader collapses the unused
  ones), made on the first collapse of that kind: at most 10 extra draws once everything has been knocked down.
  A collapse animates only that building's instance (~1 s); smoke is a puff every ~0.5 s for 5-8 s from the
  shared pool. props' own update ("props" in PROF): 0.01-0.03 ms/frame in the story_01 fight, peaks ~0.15 ms
  in the second after a collapse.
- Shootable trees: only this machine's damaging rounds within 160 m of the player, below 32 m over the ground,
  are traced (lazy 12.5 m sub-cells of the tree grid). PROF "trees": 0 outside the bubble; 0.025-0.03 ms/frame
  standing 110 m off a wood firing both rifles and the 120 mm continuously (~5 traces a frame, ~5 us each);
  0.005-0.008 ms/frame in the story_01 fight2 --tough firefight.
- Network: unchanged size, 5 bytes per broken prop in the batched reliable events (the code is now id*128 +
  shatter*64 + direction, NET_PROTOCOL 4). mp_test raze and shoottrees runs: host and client end with the same
  PROPSUM (count and checksum).
- Textured trees (4 species, alpha scissor, 256 px atlas), --auto=treetour, before -> after:
  | | before | after (two runs) |
  |---|---|---|
  | NOE 25 m over the densest forest: fps / draws | 299 / 260 | 286-332 / 261-302 |
  | 90 m up, looking across: fps / draws | 313 / 208 | 322-344 / 215 |
  | forest edge: fps / draws | 312 / 207 | 292-320 / 216-256 |
  | world viewport GPU | 0.24-0.27 ms | 0.36-0.71 ms (noisy; --opaque-trees 0.35-0.71 too) |
  | story_01 fight2 --tough: fps / draws | 178 / 321 | 155-172 / 362-372 |
  Draws rise by up to ~40-50 (one MultiMesh per species per 2 km chunk instead of two); fps within run-to-run noise.

## Target identification HUD (scripts/target_id.gd, 2026-10-07)
- Scan of the swarm's individuals at ~7 Hz (squared distance + view cone into fixed arrays): 0.03 ms per scan cruising,
  0.26-0.30 ms per scan in the herd at 320 actives (~0.04-0.05 ms/frame averaged). Idle cost ~0.01 ms/frame.
- Drawing (over layer): high-threat brackets ~0.02-0.07 ms/frame for 5; an identification's reticle ~0.03 ms. Labels are
  Node2D children redrawn only when their text changes (typed 3 chars a step, range readout at 4 Hz, placement at 10 Hz):
  ~0.2-0.3 ms/frame for the ~3 s while three new classes are coming up at once, then back to the above.
- `--prof` prints a PROF targetid line every 2 s.
- 2026-12-16, small brackets on nearby BETA (any class within 150 m; 8 / 12 / 16 / 24 by EFFECTS & ANIMATION (CPU)), the army
  (green) and civilians (white) within 400 m. In a window, perf_herd_on_flight, other work running on the PC: 24 of them
  +0.07-0.08 ms/frame drawing (0.05-0.06 to ~0.13) and +0.3-0.4 ms a scan at ~7 Hz. `--marks=off` leaves them out. Measure
  in a window: headless, nothing projects onto the screen, so nothing is drawn and the figure reads too low.

## Allied ground forces (scripts/allies.gd, 2026-10-07; solo, headless --fixed-fps 60 --prof, shared busy PC)
| scene | ALLIES ms/tick, steady / heavy fire |
|---|---|
| showcase (dev/allies): 17 vehicles, 36-54 crew + dismounts | 0.30-0.45 / 0.50-0.55 |
| stress (dev/allies_stress): 32 vehicles, 69-105 crew + dismounts, 600-strong wave | 0.42-0.55 / 0.56-0.62 (was 0.65-0.92 before the passes below) |
| a mission without allies (every existing mission) | 0.00 |
- Every part of every vehicle is one instance in a MultiMesh per type and part (hull / turret / gun); crew in 2 pose
  MultiMeshes; smoke, dust, flashes and rocket trails are write-once ring buffers aged in the shader (no per-frame
  script). About 25 draw calls for the whole force.
- Brains at 5 Hz, staggered; one rotating 56-entry scan of the swarm's individuals serves all of a vehicle's guns; sight
  checks only on a new target; parked vehicles sleep until new orders; static crew are re-placed every 3rd/6th tick.
- Allied blasts burst at most 3 BETA in gore per shell (the rest die quietly, as in Swarm.blast_kill): a 155 mm shell
  into a crowd was a 5-19 ms spike.
- FINDING in existing code: starting an Ogg Vorbis voice costs ~0.55 ms of main thread (decoder set-up); an MP3 ~0.065 ms;
  a WAV (QOA import) ~0.044 ms (measured: assign + play(), 40 starts each). GunAudio plays Ogg takes
  (ar_near/ar_far/cannon_near/cannon_far) for every wingmate's and remote player's shot, up to ~14 a second each: up to
  ~8 ms of main thread per second per shooter. Re-encoding those takes as WAV would remove that. (The allied sounds are
  WAV: per fired round 300 -> 60 us.)
- Swarm.release(): Array.has() on a Dictionary compares by value, so it uses an identity flag pass instead.
- --prof timings include the Windows console: one print can cost 2-12 ms there (the ALLY DOWN "spikes").

## Allied ground forces: network (tools/mp_test.sh -a allies -y --allies-test -x --allies-test, host + 1 client, LAN)
- Host to client, "allies" category: 0.7-0.9 KB/s at app level (17 vehicles, all firing). The whole host upload was
  2.0-2.2 KB/s on the wire. Host net cost: 0.02 ms/tick.
- Approach: mission groups spawn identically on every machine (same unit ids). The host sends only the vehicle states
  that changed (11 B each, 5 Hz, unreliable, a full refresh every 2 s, so parked artillery costs nothing) and batched
  reliable events at 10 Hz: fire (unit, weapon, aim point; the client replays the burst, shell or seeded rocket salvo
  cosmetically), laser intercept, destroyed. Clients dead-reckon along heading x speed. Clients never deal damage: the BETA
  kills arrive through the existing swarm kill events. NET_PROTOCOL 5.
## Perf pass 5: FIREFLIES' last stand (2026-10-07, RTX 4090, 2560x1440)
Reported: dips to ~42 fps in story_01's "laststand" beat (long, fast streams). Measured: not steady load but hitches.
The steady state was already ~200 fps uncapped (~5 ms a frame: ~2 ms of scripts, ~3 ms of rendering on the CPU,
~1 ms GPU). One ~250 ms freeze reads as ~42 on a once-a-second fps counter; the rest were 15-60 ms single frames,
all from things built or loaded for the first time mid-fight.

| hot spot (worst single frame, --prof) | before | after |
|---|---|---|
| the rescue entrance (four machines in new paint schemes built and put in the world at once) | 150-330 ms | ~0.3 ms |
| an empty swarm chunk made mid-fight (a creature crossing into a new 700 m cell, a story_bring): its MultiMesh had never been written, so adding its node waited on the GPU | 16-46 ms | 0.1-0.2 ms |
| the first collapse of each building kind (wreck mesh built, 1-9 ms, plus the same GPU stall, 12-20 ms) | 20-30 ms | <1 ms |
| S2's breach cue (old beat: 8 Tank-class brought, 8 walks over every creature, plus a new chunk) | 15-57 ms | ~3 ms |
| first use of each sound (kill, trample, claw hit, reload...: 25 loaded from disk on first play) | 1.3-4.2 ms each | 0 |
| story formations rolling in (old beat: every corpse and hunter they left behind re-placed each tick), ms/tick by t=140 | 1.4-1.8 | 0.8-1.0 |

- Swarm: `_prime` writes one instance of a new chunk's MultiMesh before its node goes in the tree; `_grow` replaces a
  full chunk's MultiMesh with a filled bigger one instead of resizing it in place (one in-place grow measured 29 ms in
  a fight); `_repin` re-places a moved formation's pinned ones without `_place`'s lookups (~3 us each); `story_bring`
  skips by the packed kind/flags arrays first.
- Story: `_prebuild_reinforcements` builds the "reinforce" wing at setup with main.gd's `make_wingman`, in the world
  but hidden, process disabled and not in Game.wing (so not on the roster, radar, radio or the swarm's targets), and
  `_reinforce` brings each in with `add_wingman_built` (shown, placed, interpolation reset, on the wing).
- Props: each building kind's wreck MultiMesh is made in `commit_buildings`, not at its first collapse; it and the
  stumps' MultiMesh are written once before they are drawn.
- Sfx: every take in audio/sfx starts loading in the background when the mission starts (as the radio's lines do);
  the system voice's clips come from the same cache.
- The rule behind three of these: never put a MultiMesh in the tree (or resize a drawn one) before writing it from
  script; a MultiMesh with no CPU copy makes the renderer wait for the GPU (bench: 33 ms with vsync, 0.02 ms primed).
- Not costly, so not touched: gore 0.02-0.06 ms/frame (gibs capped, far kills skipped since pass 1), HUD 0.06-0.10,
  radar rebuild ~0.1 ms every few frames, kill sounds (one 24-voice round robin), story cue polling (<0.02 ms), tracers,
  puffs and casings (pooled MultiMeshes, inside weapons' 0.2-0.7 ms), transparent overdraw (the world view renders at
  854x480: 0.3-1 ms GPU in the thick of it). No effects budget was added: nothing it could cut costs anything
  measurable. BETA counts and behaviour are unchanged.

The reworked last stand (master c0a94fb: the ring, the endless tide, four laser sites), --beat=laststand --tough
--auto=story --quit=200 (through rescue_a's entrance at 182 s), PERF line (fps from every frame's wall time):
| 2560x1440 | before | after |
|---|---|---|
| vsync (60 Hz screen, as played): fps mean / 1% low / min | 59.8 / 21.7 / 3.8 | 59.9 / 40.9 / 20.2 |
| ... frames over 25 ms | 152 | 21 |
| uncapped: fps mean / 1% low / min | 203.5 / 86.9 / 5.3 | 198.4 / 89.7 / 42.2 |
| ... frames over 25 ms | 3 | 0 |
| vsync, ms per tick (t 20-200): swarm / weapons / mission / cockpit / models / lasers / wingmen | 0.75 / 0.54 / 0.31 / 0.41 / 0.34 / 0.21 / 0.16 | 0.48 / 0.54 / 0.25 / 0.41 / 0.34 / 0.21 / 0.16 |
| worst frames | rescue 264 ms; swarm new chunks 27-46 ms | 42-49 ms render+wait only (vblank misses); no script frame over 9 ms |

The rescue entrance alone (--beat=rescue_a, two runs each, _reinforce's own time / the 2 s window's worst frame, uncapped):
nothing prebuilt 149-224 ms / 155-167 ms; models warmed only 5.6-6.3 ms / 11 ms; prebuilt 0.2-0.3 ms / 7-8 ms
(the same as the windows either side). (Started at rescue_a, master's beat skip logs "no point post": not from this pass.)

The old last stand (before the rework), t = 3-150 s, same settings:
| 2560x1440 | before | after |
|---|---|---|
| vsync: fps mean / 1% low / min, frames over 25 ms | 59.7 / 28.9 / 3.2, 47 | 59.9 / 41.8-44.9 / 25.6-27.6, 5-13 |
| uncapped: fps mean / 1% low / min, frames over 25 ms | 201-209 / 67-86 / 4.8-5.2, 4-6 | 191-211 / 69-88 / 28-31, 1-2 |
| vsync ms/tick: mission (story) / weapons / swarm / models | 0.90 / 0.71 / 0.36 / 0.35 | 0.61-0.76 / 0.60-0.70 / 0.30-0.35 / 0.33-0.41 |
Run-to-run noise is large (the autopilot and the battle differ every run; other helpers' runs share the machine):
the means barely move, the hitches are what changed.

Regression sweep on the final code (1280x720, uncapped, --prof, no SCRIPT ERROR in any), fps mean / 1% low / min:
hunt_laser --auto=full --start=3700 194 / 77 / 28; op_three_nests --nest=3 254 / 84 / 35; story_01 from the start to
fight2 (330 s) 222 / 108 / 22; story_01 --beat=lasers 273 / 146 / 42; laststand --skycam 214 / 101 / 37; tutorial_02
264 / 152 / 55; training 424 / 224 / 45.

Tools (--prof):
- PROF line: per 2 s window also `passes: process / physics / render+wait` (ms per frame between the first and last
  node callbacks of each pass, and the rest of the frame), `t` (mission seconds), pipeline compilations, frames over
  17.5 ms, and the worst frame with what ran in it (top five subsystems, ticks it took, render CPU/GPU). `radio` and
  `hud` are timed apart now.
- PERF line at --quit: frames, fps mean, 1% low (mean of the slowest 1% of frames), min, median frame, frames over
  17.5 and 25 ms.
- Measure with stdout NOT going to a file or pipe: with flush_stdout_on_print each print through a pipe or a
  redirected file cost 3.6-4.8 ms (detached or `> /dev/null`: 0.015-0.1 ms), so every PROF/STORY line inflated the
  frame it landed in, in earlier passes. Write the log with `--log-file` instead (Git Bash, from the project folder;
  shots/ is ignored):
  ```
  mkdir -p shots
  source tools/godot_path.sh
  timeout 400 "$G" --path . --log-file shots/prof.log res://main.tscn -- --mission=story_01 --beat=laststand --tough --auto=story --prof --shots=shots --quit=200 > /dev/null 2>&1
  grep -E "^PERF|^PROF fps" shots/prof.log | tail -5
  ```
  Play.bat has no stdout, so this never cost real play.

Left as they are (measured, not fixed here):
- A self-destruct blast that kills 80-140 BETA in one tick: 11-14 ms that tick (hunt_laser's wingmen; 18 get full gore).
- A pipeline compiled at runtime about once a session: one ~20-25 ms frame.
- The old beat's rolling formations re-pinned 250-310 creatures a tick by its end (0.8-1.0 ms/tick after this pass):
  moving corpses to a world-space holder when they die would remove most of it (a bigger change to the chunk code).
- training: once, a 65-120 ms render-side frame on the weather tour at ~92 s (not in the final run; not looked into).
- With vsync in a window this 59 Hz screen misses an occasional vblank with no script cost in the frame.
## Front-line defences (scripts/defences.gd, defence_picture.gd; 2026-10-07)
dev_frontline: a 2.4 km two-row line (63 trench sections, 38 emplacements and structures, ~650 soldiers, 101 allied
units) against three assault waves (420 / 650 / 900 BETA). Solo host, --prof (ALLIES / DEFENCES / SWARM lines).
| | idle line (no BETA near) | assault, 150-320 individuals |
|---|---|---|
| defences + picture (whole update) | 0.17-0.26 ms/tick | 0.4-0.73 ms/tick (guns 0.1-0.18, sections 0.04-0.15, threat 0.1, picture 0.05) |
| swarm step per thinking BETA | (none) | 5.8-8.5 us (6 exposed allied targets added to the pilots; ~6 us before) |
| draws | +7 sector meshes near, 7 far, 9x2 emplacement MultiMeshes, 7 soldier groups, 3 fx pools | |
| build at load | ~0.9 s (draped trench meshes, 101 units) | |
- How: static geometry baked per 400 m sector (near mesh to 1.7 km, berms-only far mesh to 7 km); emplacements are 2 MultiMeshes
  per kind; soldiers are posed and animated entirely in shaders/soldier.gdshader (the CPU writes one only when its state
  changes); fire/smoke/explosions are fire-and-forget GPU-animated instances (defence_fx.gd; rocket smoke trails are laid
  down ahead of time along the arc). Guns aim at 20 Hz staggered, pick targets every 0.3-1 s; sections think at 1 Hz;
  the BETA picture is a counting-sorted 128 m grid rebuilt every 0.15 s; threat/exposure round-robin over 1 s.
- Only MAX_EXPOSED (6) allied units are swarm targets at once: every BETA individual looks at every target each think.
- Spikes 1-3 ms: an ammo dump cooking off / mortar blast_kill (swarm), assault formations stepped with hundreds of
  creatures out of the mass (Swarm.move_formation re-places them all), a wave of soldier deaths.
- Network (tools/mp_test.sh -a standstill, host + 1 client, dev_frontline): defences 0.6-0.8 KB/s (category "allies") app level, ~20 msg/s
  (8 B per change of what a gun shoots at, refreshed every 1.5 s; one unreliable batch per frame) plus 4 B reliable
  events in the hits batch (destroyed, strength, alert state). Host total 8-14 KB/s (BETA snapshots dominate). The
  client's soldiers-alive count matched the host's (543 at 120 s).
- Sound A/B (--write-movie, --nodefaudio vs on, TSF 230 m behind the line): +16 dB mean RMS over 80 s with the defences'
  sound (all three bands +16..+20 dB); per sound at the pilot: HMG -14 dB, autocannon -8.5, mortar -13, heavy gun +2.5
  (since toned down 4 dB), shouts -25 (180-380 m away).

## Graphics quality + mid LODs (2026-10-07, RTX 4090, 1920x1080 window, uncapped, --prof)
GRAPHICS button in the main menu (saved as [display] quality) and F6 in a sortie cycle RETRO -> SHARP -> NATIVE;
`--quality=<q>` for a test run (not saved), `--lod=off` drops the mid LODs (A/B). Game.QUALITY holds the presets:
| preset | world view | MSAA | side / chin sensors | zoom inset | BETA full / mid / boxes | TSF fittings / silhouette |
|---|---|---|---|---|---|---|
| RETRO (default) | 854x480, hard pixels | off | 320x320 / 960x480 | 640x400, 2x | <1000 / 1000-1600 / 1600+ m | 230 / 700 m |
| SHARP | 2/3 of the window (>=720 lines), smooth | 2x | x1.5 | x1.5, 2x | <1300 / -2400 / 2400+ m | 340 / 900 m |
| NATIVE | the window, smooth | 4x | x2 | up to its on-screen size, 4x | <1600 / -3000 / 3000+ m | 500 / 1100 m |
The sensors stay without MSAA (small, 30 Hz, off to the side). The cockpit's own 3D (root viewport) gets the preset's
MSAA; the HUD is drawn at the window's resolution in every preset. Distances are from the chunk's centre (BETA) or the
model (TSF). Comparison sheet: docs/art/graphics_quality_compare.png; the LODs themselves: docs/art/mid_lod_preview.png
(tools/preview_lod.gd).

Mid LODs (scripts/mesh_lod.gd): an index-only LOD over the near mesh's own vertices (biggest pieces first, limb end caps
dropped, big tubes/shells vertex-clustered), attached as a Godot mesh LOD. Same vertices, so every swarm-shader
animation (leg wave, Destroyer gallop, corpse pose, whatever the Tank/Grappler rework adds) runs on it unchanged, and
it is rebuilt from whatever BetaMeshes makes. Shares of the near triangles: Tank 164/480, Soldier 84/240, Grappler
288/648, Destroyer 390/975, Laser 156/360. Each swarm chunk has a third MultiMeshInstance3D drawing the near
MultiMesh itself with lod_bias at its minimum (so: no extra buffer, no per-tick script, one of near/mid/far drawn per
chunk). TSFs: every merged part mesh gets a mid LOD (40%, picked by the renderer per part by on-screen size), and every
fitting under 2 m (rack magazines, decals, pintle brackets) gets visibility_range_end = tsf_mid; built from whatever
MechModel produces, so a new model style gets it too. The crude far boxes / one-mesh silhouette are unchanged.

| scene, preset | fps mean (PERF) | draws | primitives | GPU world / cockpit ms | process pass ms | swarm / models ms |
|---|---|---|---|---|---|---|
| fight (`--auto=full --start=3700`), before | 146.9 | 383 | - | - | 2.23 | 0.39 / 0.47 |
| fight, RETRO --lod=off | 140.2 | 427 | 1.44 M | 0.31 / 0.23 | 2.35 | 0.41 / 0.47 |
| fight, RETRO | 156.3-163.6 | 403-430 | 0.58-0.64 M | 0.40 / 0.20 | 1.94-2.06 | 0.32 / 0.43 |
| fight, SHARP | (PROF) 139 | 385 | 0.53 M | 0.40 / 0.30 | 2.40 | 0.47 / 0.47 |
| fight, NATIVE | 149.8 | 428 | 0.64 M | 1.24 / 0.86 | 2.18 | 0.44 / 0.44 |
| Destroyer line (`--auto=dtest --start=3900`), before | (PROF) 193 | 279 | - | - | 1.73 | 0.07 / 0.47 |
| dline, RETRO --lod=off | 214.7 | 238 | 0.50 M | 0.14 / 0.12 | 1.69 | 0.06 / 0.45 |
| dline, RETRO | (PROF) 203-235 | 247-272 | 0.43-0.50 M | 0.28 / 0.15-0.31 | 1.42-1.66 | 0.06 / 0.42 |
| dline, SHARP | (PROF) 207 | 264 | 0.51 M | 0.28 / 0.22 | 1.63 | 0.07 / 0.44 |
| dline, NATIVE | 181.8 | 243 | 0.45 M | 0.42 / 0.34 | 1.87 | 0.07 / 0.48 |
| last stand (`--mission=story_01 --beat=laststand --tough --auto=story`), before | 215.1 | 370 | - | - | 1.51 | 0.06 / 0.32 |
| last stand, RETRO --lod=off | 203.9 | 374 | 1.27 M | 0.33 / 0.15 | 1.57 | 0.07 / 0.33 |
| last stand, RETRO | 192.3-201.6 | 362-395 | 1.09-1.29 M | 0.39-0.70 / 0.19-0.26 | 1.60-1.68 | 0.07 / 0.34 |
| last stand, SHARP | 205.1 | 373 | 1.14 M | 0.76 / 0.39 | 1.53 | 0.06 / 0.32 |
| last stand, NATIVE | 163.8 | 399 | 1.29 M | 0.94 / 0.29 | 1.93 | 0.11 / 0.38 |
70 s runs (`--quit=70`, logs via --log-file); "before" is master before this work. PROF means are over t >= 10 s; the
dtest runs end before --quit, so mostly no PERF line. Run-to-run noise (the autopilot's battle differs every run) is
+-10-15% on fps: the presets are all CPU-bound on this machine. What the numbers do say: RETRO costs no more script than
before (swarm/models/process unchanged or lower; the mid LOD has no per-tick work), the mid LOD cuts the fight's
primitives by more than half (1.44 M -> 0.6 M), draws are unchanged, and NATIVE's world view costs ~1 ms GPU in the
thick of it.

## Tracers: streak shader + velocity inheritance (2026-10-07, RTX 4090, 1280x720 --disable-vsync, shared busy PC)
- Still two pooled MultiMeshes (rifle 640, shell 160), one instance per round; no node per round. The instance
  transform now carries data (origin = round, basis z = head-to-tail, |x| = width, |y| = brightness) and
  shaders/tracer.gdshader lays a 4-vertex quad out in screen space per camera. Per-round CPU update measured
  0.47-0.97 us vs 1.10 us for the old looking_at().scaled() box (200k updates, headless micro-benchmark).
  Instance colour set once at spawn. Impact sparks: 1-2 per hit within 700 m, 0.1-0.3 s, same rifle pool.
- --auto=full --start=3700 --quit=120 --prof, two before/after pairs back to back: fps mean 196.8 / 195.1 before,
  215.3 / 186.8 after; 1% low 76 / 77 before, 53 / 73 after (the 53 run had a whole-process slow window at
  t 56-62: swarm and the process pass up too); weapons 0.20-0.21 ms/frame before, 0.24-0.25 after (sparks,
  launch()); render+wait 2.89 / 2.95 before, 2.84 / 3.08 after (GPU noise).
- Network: shot speed packed x40 instead of x50 (rounds carry the shooter's speed, up to ~1400 m/s): still 15 B/round.

## Tank-class rework, Grappler rig, pinned state, solid big BETA (2026-10-07, RTX 4090, --prof --disable-vsync)
What it adds per frame: the Tank-class and Grappler-class rigs in the swarm shader (a uniform branch per material, a
few rotations per vertex; the Soldier/Laser-class keep the old path); one global uniform write (beta_t) per frame;
INSTANCE_CUSTOM.z written once when a Tank-class starts its pounce crouch and once when it leaps, and for a
Grappler-class only when its pivot signal changes by a 0.1 step (near mesh only); the turn-rate limit inlined in the
step; the leap cooldown reuses `_cd` (no new state, no allocation). Body collision: one 3x3-cell grid query per pilot.
Measured interleaved against a copy of the tree before the change (7019522), same session, other helpers' Godot runs
sharing the PC (fps is noisy; the swarm step per tick is the steadier number):

| herd fight, >= 150 actives | before: fps / swarm step | after: fps / swarm step |
|---|---|---|
| hunt_laser --auto=full --start=3700, pair 1 | 141.4 / 1.42 ms/tick | 100.4 / 1.37 ms/tick (whole-process slow windows, t 56-80) |
| hunt_laser, pair 2 | 130.4 / 1.42 | 132.2 / 1.49 |
| op_three_nests --nest=3 | 110.1 / 1.23 | 121.8 / 1.23 |
| story_01 --beat=fight2 --tough --auto=story | 109.4 / 0.80 | 100.6 / 0.91 |
- GPU, world view, standing 0.85-1.8 km off the main herd (2,300 BETA, near meshes): 0.23-0.25 ms before, 0.26-0.27 after.
- Body collision (PROF "collide", the player + the host's AI wingmen): 0.01-0.036 ms/frame in the herd fights and in a
  Destroyer line (--auto=dtest).
- A first cut called a helper for the turn limit per creature: +0.27 ms/tick in the herd; inlined, it's within noise.

## TSF v2 model (2026-10-07/08, RTX 4090, --disable-vsync)
`MechModel.style` "v1" (boxes, the default) or "v2" (scripts/mech_v2.gd: lofted, chamfered, tapered armour with panel
lines in the vertex colour; same skeleton, pivots, paint, decals and hooks). Switch: `--tsf=v2`, or the saved
setting [display] tsf_model (Game.set_tsf_model). Comparison sheet: docs/art/tsf_v1_v2.png.
- Per model: 35 visible meshes vs 44 (v1, after the boarding hooks); ~7,400 vs ~3,500 triangles drawn (rifles and
  pintles included; v2's part meshes get the same MeshLod mid LOD past lod_mid, the far silhouette past lod_far).
- Grid bench (tools/bench_tsf.gd, all in view, animated; mean frame ms over 900 frames, 3 runs at 11, 2 at 40):

| models | v1 frame / objects | v2 frame / objects | GPU (measured) |
|---|---|---|---|
| 11 | 2.34 ms / 473 | 2.28 ms / 374 | 0.06-0.10 ms both |
| 40 | 7.63 ms / 1720 | 7.27 ms / 1360 | 0.17-0.21 ms both |

- In game, chase view, 3 runs each, interleaved (before the boarding/LOD merge):

| run | v1 fps (frame) | v2 fps (frame) |
|---|---|---|
| hunt_laser --auto=full (4 TSFs) | 253 (3.96 ms) | 253 (3.95 ms) |
| story_01 --beat=fight2 --tough (11 TSFs) | 168 (5.96 ms) | 181 (5.53 ms) |

- The extra triangles don't show: the GPU is nowhere near busy at the RETRO world resolution; the frame is CPU-bound and
  v2 has fewer objects to cull and submit. Posing (MechModel._pose, ~85 us per model) is the bigger per-TSF cost and is
  the same for both.

- TSF t89 (the Type-89 Kagerou, 2026-10-13, docs/tsf_t89.md): the same draws as v2 (36 visible meshes per model);
  ~13,000 vs v2's ~10,500 triangles in the visible meshes at full detail (tools/preview_tsf_v2.gd's count, rifles and
  pintles included); same LODs, no per-frame cost (one bool picks the back-fin angles).

## Story Mission 2: THE MINAMIDA LINE (story_02, 2026-10-08; solo, windowed 1280x720, vsync, --auto=story --tough --prof, RTX 4090, another helper's Godot test running alongside)
The whole mission at the 60 fps cap: every 2 s --prof window from the pad to the debrief read 58-60 fps (per-beat mean 59.9-60.0).
Scene: a 4 km two-row line (105 trench sections, 48 structures, 1,047 soldiers, 153 allied units) + 16 vehicles + the far
Okumura nest (8 Laser-class, cluster mode: one sight-line trace at 20 km) + the probe (250 / 200 / 120) + the Destroyer wave
(4 columns x 150, 32% Destroyer-class) + 5 TSFs.
| beat | swarm | allies | defences | wingmen | weapons | mission (story) | gpu world max |
|---|---|---|---|---|---|---|---|
| patrol (transit-east) | 0.14-0.16 | 0.17-0.19 | 0.13 | 0.28 | 0.11 | 0.15-0.18 | 3.95 ms |
| watch (the probe, army fighting) | 0.30 (worst window 1.35) | 0.25 (1.04) | 0.29 (0.56) | 0.33 | 0.16 | 0.19 | 3.12 ms |
| intercept (wave on the wing) | 0.79 (1.55) | 0.27 | 0.23 | 0.37 | 0.97 (1.76) | 1.08 (1.41) | 2.59 ms |
| thinned (the guns take the rest) | 0.36 | 0.24 | 0.31 | 0.35 | 0.58 | 1.05 | 3.31 ms |
| RTB legs | 0.21-0.24 | 0.16 | 0.12 | 0.30 | 0.11 | 0.15 | 3.14 ms |
(ms per frame, window means; draws 550-1,100, 2-4.8 M prims.)
- The far nest costs ~0.11 ms (LaserNet, cluster mode + tracked segments) all mission.
- "mission" in the fight was the story's per-tick "cleared" fraction over 600 creatures: now cached 0.25 s (Story._alive_fraction).

## Perf pass 6 (2026-10-12; windowed 1920x1080, vsync off, --auto=live --invuln; shared PC, other helpers' Godot runs alongside: medians)
Tool: `--cpuprof` (scripts/hitch.gd): main.gd's section timers plus the HUD layers' and MFDs' drawing, the engine-audio
synth and the contact shadows, counted from 6 s in, printed at --quit as CPUPROF lines with the frame's passes (process,
physics, render+wait) and PERF. Nothing printed mid-run (the 2 s --prof reports themselves cost 8-16 ms frames).
- Found: Godot's Font keeps only the last 64 distinct strings shaped. The HUD, MFDs, labels, comms... all drew on
  Game.font, more than 64 strings a frame, so every string was shaped again (~14 us against ~4.5 us cached).
  Game.own_font(): each busy drawer its own FontVariation (same glyphs, own cache).
- The HUD's drawing runs in the render step, invisible to the section timers: ~0.6-0.75 ms a frame in a LASERJAGD fight.

| ms/frame, medians (pre / post) | lj_nest (n=3) | lj_line_engaged (n=2) | refugee_town_hold (n=2) |
|---|---|---|---|
| HUD static layer (redrawn ~23/s) | 0.348 / 0.257 | 0.180 / 0.133 | 0.179 / 0.098 |
| HUD over layer (every frame) | 0.407 / 0.375 | 0.289 / 0.254 | 0.271 / 0.231 |
| MFDs | 0.052 / 0.033 | 0.033 / 0.021 | 0.038 / 0.018 |
| contact shadows (once per physics tick) | 0.184 / 0.077 | 0.028 / 0.007 | 0.073 / 0.017 |
| fps mean | 148 / 153 | 225 / 221 (noise) | 221 / 258 |
- master vs 0.6.3 (761f83a), same scenes, --hitchlog: lj_nest 154 vs 215 fps, refugee_town_hold 220 vs 237,
  destroyer_stampede 336 vs 431. The scenes no longer play the same (0.6.3's lj_nest has half the actives, its
  refugee hold never engages), so only destroyer_stampede compares: +0.66 ms a frame (process +0.23: contact shadows,
  engine-audio and HUD; physics +0.13: weapons/swarm; render+wait +0.33: draws 200 -> 233-246, objects 800 -> 870-940,
  world GPU 0.13 -> 0.19 ms). GPU is not the limit on this PC; the render step's CPU side and the scripts are.
- Network (tools/mp_test.sh, host + 1 client, LAN, lj_nest --auto=live): host upload 21-22 KB/s app / 18-19 KB/s wire
  in the fight (BETA snapshots 15.7-16.1 KB/s at 20 Hz, pilot states 5.3 KB/s at 30 Hz), client 2.4 KB/s; snapshot
  build ~0.1 ms/frame; nothing is sent per frame. No change made.
- Left: the HUD over layer (~0.25-0.4 ms, mostly changing strings: ranges, distances), cockpit (~0.42: the dress 0.22,
  the arms 0.07), mech models (~0.3 for four), the engine-audio synth (0.1-0.25, per sample in GDScript), swarm step,
  story _advance_groups (Swarm._repin re-placing the broken-off and dead of every moving formation each tick, ~0.4 ms a tick).

## Per-creature BETA LOD (2026-10-12; windowed 1920x1080, vsync off, --prof, RTX 4090, shared PC: other helpers' Godot runs alongside)
The problem: the swarm chose its level of detail per 700 m chunk (a near / mid / far node per cell, by the cell centre's
distance), so a whole cell switched at once and a cell straddling the edge showed the wrong LOD for hundreds of
creatures (at the box edge: animated creatures 500 m past it, boxes 500 m short of it). Also every chunk kept two
MultiMeshes (near and far boxes) and every individual's write went to both.

What the LODs really were (tools/style/lod_meshinfo.gd): every kind's near mesh is one surface with two index LODs
(keys 0.13-0.14 and 0.33-0.36 m; Tank 1762 / 426 / 106 triangles), so the renderer's own pick inside the near node is
already the lowest LOD past ~230 m (STANDARD; ~520 m at 1080p) and the near -> mid node switch at beta_near changes
nothing on screen. The visible switch is the one to the far stand-ins (boxes) at beta_mid.

Design chosen: (a), with no extra draws and no per-frame CPU work.
- MeshLod.with_far: the far stand-in (indexed first: MeshLod.welded) rides in each kind's (and corpse variant's) mesh,
  in the same vertex buffer, marked UV2.y = -1, as two more index LODs: LOW_KEY = the lowest LOD + the boxes, BOX_KEY =
  the boxes alone. Keys 1e4 / 1e16 with lod_bias 1 / 1e-9 / 1e-21 make the renderer's pick exact at any distance and
  resolution. So a chunk has ONE MultiMesh, drawn by three nodes, exactly one at a time by the cell centre (_chunk_lod):
  near (the renderer's own LODs, as before) -> low (both geometries; the shader keeps each creature's own) -> box (the
  whole cell past the fade). The near node ends, and the box node begins, CHUNK_RH (the cell's half-diagonal) clear
  of the fade, so no cell ever needs two nodes: draw calls unchanged.
- swarm.gdshader: instance uniform lod_band = (beta_mid, fade width = 6% of it). Per creature, by its own distance
  across the ground, the lowest-LOD vertices or the box vertices collapse to a point (no triangles); inside the fade
  both draw on complementary pixels (interleaved-gradient-noise screen door), so a creature dissolves from one into the
  other. Every other draw (individuals' own meshes, lineup, replay, clingers) has lod_band 0 and never shows the boxes.
- The far MultiMesh and its 11 duplicate write sites are gone (moving individuals, migrations, deaths, corpses, laser
  states, client puppets): half the MultiMesh writes and uploads. The far boxes of moving individuals used to lag up
  to 10 ticks; now they are exact.
- Why not (b) (CPU buckets with hysteresis): it needs a distance test for every creature in the mass (thousands, in
  GDScript) plus slot moves, and a creature crossing the edge would still need to be in two buffers to fade; (a) does
  it on the GPU for free and the bucket bookkeeping would add to the hottest code (c["mm"] / idx are written all over).
- Kept: beta_near / beta_mid (MODEL DETAIL), the zoom's per-formation scaling (_zoom_lod scales the edge), the
  whole-formation boxes (visibility_parent), --lod=off (the low LOD is then the full mesh), corpses (same chunks),
  --beta-look=old, beta_lineup. New flags: --lod-fade=off (hard per-creature switch), --beta-lod=near:mid (tests).
- The first cut (one low node for everything past beta_near) cost +0.15 ms world GPU in the big-herd bench: collapsed
  box vertices are not free (~1 M a frame). The box node and welding the stand-ins (SurfaceTool's flat boxes shaded
  every corner once per triangle: 36 -> 24 vertices a cube) took it back to the baseline. Discard in the shader: no
  measurable cost (A/B, 0.71 vs 0.71 ms).

| scene (2 runs each, before / after) | fps mean | 1% low | draws | prims | world GPU ms | swarm ms |
|---|---|---|---|---|---|---|
| lod_herd_hover (3,740 BETA in their mass, 700-2,400 m) | 402 / 396 -> 447 / 445 | 147 / 144 -> 157 / 153 | 295 -> 295 | 1.07 M -> 0.92 M | 0.56 / 0.57 -> 0.56 / 0.56 | 0.00 |
| lj_line_engaged --auto=live | 278 / 283 -> 312 / 314 | 78 / 81 -> 87 / 86 | 404-408 -> 404-407 | 1.19 M -> 1.17 M | 0.60 / 0.58 -> 0.54 / 0.54 | 0.05 / 0.04 -> 0.04 / 0.04 |
| --auto=full --start=3700 | 286 / 229 -> 330 / 274 | 96 / 72 -> 103 / 80 | 384-455 -> 382-458 | 1.30-1.40 M -> 1.42-1.46 M | 0.69 / 0.74 -> 0.56 / 0.67 | 0.03 / 0.21 -> 0.03 / 0.20 |
| lj_nest --auto=live | 214 / 192 -> 229 / 248 | 59 / 56 -> 67 / 70 | 458-468 -> 460 | 1.32 M -> 1.30 M | 0.79 / 1.02 -> 0.83 / 0.71 | 0.21 / 0.28 -> 0.21 / 0.18 |
| destroyer_stampede | 536 / 559 -> 587 / 589 | 169 / 170 -> 180 / 181 | 221 -> 222 | 0.46 M | 0.21 -> 0.20 | 0.01 |
| tank_herd | 554 / 536 -> 573 / 554 | 170 / 164 -> 178 / 173 | 231 | 0.50 M | 0.24 / 0.25 -> 0.24 / 0.25 | 0.01 |
(The battles differ run to run; the fps gains are partly noise, but nothing got worse: draws equal, primitives
equal or lower, world GPU equal or lower, swarm step equal or lower.)

Pop-in (tools/style/lod_scenes.json, Movie Maker 1280x720 60 fps). The approach at speed (lod_herd_approach) is
dominated by the ground streaming past (pop_check: 5,906 events before and after at the default ranges, all in the
ground); so lod_herd_roll: a 3 km column rolling at a still camera (only the BETA change), counted per pixel / 4x4
block (scratch pop_fine: pop_check's one-frame event map at full resolution), 2-29 s:
| | 4x4 blocks over 25 | pixels over 60 |
|---|---|---|
| default STANDARD (edge 1,600 m), before / after | 27,493 / 27,492 | 172,964 / 172,949 |
| edge at 600 m (--beta-lod=250:600), before / after | 40,298 / 26,761 | 253,574 / 176,873 |
At the default edge (1.6 km, 720p) the stand-ins are 1-3 px and match the mesh: no pop to measure either way. With the
edge brought in to 600 m the chunk switching adds ~12,800 one-frame block events over the still-scene floor; per
creature with the fade it adds none (26,761 vs the 27,492 floor). Frames: docs/art/beta/lod_per_creature_compare.png
(before: the cells short of 600 m still boxes; after: animated up to the edge, boxes past it).
Left: the near node's own index LODs still switch per cell (the renderer's pick by the cell's bounds; conservative,
under a pixel by construction). A known corner case: Godot's LOD pick uses distance 0 when the camera is inside a
node's bounds, and the low node would then draw the full mesh without the boxes (creatures past the edge in that cell
vanish). The cell bounds are 1,200 m tall, so it takes a camera over a cell corner and 100+ m above its bounds' middle
while the cell centre is past the near/low switch; with the switch at 1,000 m or more (STANDARD and up) it cannot
happen, only on the LOW preset (switch at ~600 m), briefly, flying high over hills. Fix if it shows: per-cell bounds
from the terrain under the cell.

## GROUND WASH / SPEED FX (2026-10-13)
The jump units' downwash, contact shadows and the near-ground rush (scripts/ground_wash.gd; docs/graphics_overhaul.md
section 7). RTX 4090, 1080p native MSAA 2X, every PAINTERLY layer, wash off / on every 4 s (tools/style/wash_bench.sh):
world GPU +0.007 ms hovering (cockpit), +0.056 ms hovering (chase, two machines), +0.027 ms NOE ~700 km/h (cockpit, three
machines); +4 to +15 draws (three per view). CPU ~30-45 us a frame with three machines (debug GDScript; SpeedFx's PROF
entry 0.05 -> 0.11 ms): no terrain query per machine (their own agl), a few new puffs a frame.

## Regression hunt after MAIN GRAPHICS (2026-10-13; windowed 1920x1080, vsync off, fps cap 0, --auto=live --prof, RTX 4090)
The Developer's numbers on master (MAIN GRAPHICS: every PAINTERLY layer, GROUND DETAIL on, SHARP): destroyer_stampede
386 fps, 3.7-5.0 M prims, world GPU ~0.85 ms (the per-creature LOD table above: 587 fps, 0.46 M, 0.20 ms);
lj_line_engaged 210 fps, 1.7-1.95 M prims (above: ~312, 1.17 M). The PC was shared all session (6-11 other helpers'
Godot runs alongside): fps moved 20-30% run to run, so every comparison below is the same session, alternated.

**The fair baseline.** The table above was taken at the then defaults: RETRO preset (pixel resolution, its model
detail), CLASSIC ground / trees / props / sky, no GROUND DETAIL. The old commit (682651f8, the LOD table's) re-measured
today against master, same flags, same session:

| destroyer_stampede, median of PROF lines | fps | draws | prims | world GPU ms | process / physics / render+wait ms |
|---|---|---|---|---|---|
| 682651f8, its defaults (RETRO, CLASSIC) | 341 | 219-282 | 0.42-0.47 M | 0.26 | 1.11 / 0.21 / 1.53 |
| 682651f8, --quality=sharp | 369 | 225-358 | 0.44-0.47 M | 0.40 | 1.02 / 0.21 / 1.44 |
| master, RETRO + every layer CLASSIC, GROUND DETAIL off | 356 | 234-290 | 0.44-0.47 M | 0.28 | 1.11 / 0.24 / 1.51 |
| master, its defaults (MAIN GRAPHICS, SHARP) | 331 | 258-386 | 2.80-4.60 M | 0.85 | 1.13 / 0.25 / 1.71 |

lj_line_engaged, --cpuprof, same session: 682651f8 SHARP 165 fps, master default 165, master RETRO + CLASSIC 171; every
script section within ~10% (and all moving together: the PC's load). So **no code regression in the scripts or the
BETA**: the 587 -> 386 / 312 -> 210 is mostly the PC (today 682651f8 runs 341, not 587) and the graphics settings.

**What did regress: GROUND DETAIL's triangles** (one A/B at a time on master's defaults, the stampede: --ground=classic
0.44 M, --gfx=grounddetail:off 0.44 M, --trees-style / --props-style / --skystyle=classic still 2.9-4.6 M). GROUND
DETAIL drew each 2 km chunk as one MultiMesh per size class of an "uber" mesh holding every kind of the class, the
shader collapsing the other kinds' vertices: every instance ran the whole class's vertices (~1,000 triangles for a
48-triangle utility pole or an 80-triangle boulder; 338,000 instances on the corridor map): 2.3-4.1 M primitives a
frame and +0.4 ms world GPU. Not the Destroyer rework: --lod=off / --beta-lod=1:2400 (every creature on its lowest
LOD) leave the stampede's primitives where they are, and the Destroyer's LODs are in place (3900 -> 900 -> 299
triangles, keys 0.13 / 0.33, then the stand-in; tools/style/lod_meshinfo.gd). (Godot's primitive counter hardly sees the
swarm's MultiMeshes: --lod=off on lod_herd_hover adds 25 k "prims" and 1.8 ms of world GPU. Judge the BETA by GPU time.)

**Fixed** (no change to the look: gd_hover, Movie Maker frame at 4 s, master vs fixed, identical but for the corner text):
- scripts/ground_detail.gd: one MultiMesh per draw group and chunk, each group's own mesh split out of the class's
  (GroundDetail.split_kinds; DRAW_GROUPS pairs kinds of about the same few triangles: post + rail, stump + log,
  jizo + sign, car + shrine); the rare kinds (under 1,500 on the map) in 6 km cells. The shader's kind test is
  unchanged. 512 -> ~2,100 nodes on the map, +30-40 draws in view. The build log prints each group's instances and
  triangles.
- scripts/landmark_rocks.gd: the BIG rocks the same way (three boulder kinds, one mesh each).
- scripts/mech_model.gd: a hidden model (the player's own machine from the cockpit: only its muzzles and parts are
  read) is posed at 60 Hz at most, its springs stepped with the time gathered (HIDDEN_HZ). Not the t89 parts.

| median of PROF lines (2 runs each, alternated, same session) | fps | 1% low | draws | prims | world GPU ms | model ms (CPUPROF) |
|---|---|---|---|---|---|---|
| destroyer_stampede, master | 277 / 294 | 79 / 99 | 245-368 | 2.80-4.60 M | 1.05 / 1.18 | 0.14 / 0.14 |
| destroyer_stampede, fixed | 318 / 334 | 105 / 105 | 283-412 | 0.82-1.11 M | 0.74 / 0.57 | 0.03 / 0.03 |
| lj_line_engaged, master | 203 / 204 | 66 / 61 | 424-536 | 1.69-2.36 M | 0.72 / 0.96 | 0.38 / 0.40 |
| lj_line_engaged, fixed | 205 / 205 | 65 / 59 | 438-553 | 0.92-1.79 M | 0.83 / 0.86 | 0.31 / 0.31 |

lj_line_engaged is CPU-bound (process + physics + render+wait ~4.8 ms against ~0.85 ms of world GPU): fps unchanged
there; the GPU saving is headroom a smaller card will see. (The remaining 0.4-0.6 M over CLASSIC: GROUND DETAIL's own
few triangles, the farm items, the painted ground.)

**CROWD LOD** (the Developer: the more BETA about, the closer they drop to lower detail; a few keep it further out).
scripts/swarm.gd crowd_lod, from main.gd's tick: twice a second n = the live BETA in the chunks within beta_mid x 1.4
of the camera (all round: turning the head doesn't change it); factor k = sqrt(300 / n) in 0.6..1.4, held unless it
moves by 12% (hysteresis), eased at 25%/s, applied in 2% steps. k always scales the renderer's own LODs (the near
nodes' lod_bias: full -> mid -> lowest at k x the distance), and the far stand-ins' edge (beta_mid, through the
per-creature fade) only when over 1. Measured live in one run (MissionStyle --mstyle-bench crowd_off / crowd_on /
crowd_<k>, 4 s each): bringing the boxes in saves nothing (lod_herd_hover, 3,700 BETA 0.7-2.4 km: 0.76 / 0.82 / 0.77 ms
world GPU at x1 / auto x0.6 / fixed x0.6, everything out there is on its lowest LOD already), hence not below 1; the
cost in a crowd is the near ones' full and mid meshes: lj_line_engaged x1 0.89 ms, x0.3 0.66 ms; auto (x0.71, 600-700
BETA near) within the battle's noise (0.80 vs 0.85 in one run, 0.94 vs 0.73 in another). A few: lod_destroyer_few
(4 Destroyers 250-700 m) x1.4 0.535 vs 0.520 ms; destroyer_stampede (x1.4 once the herd has thinned, ~20 near) 0.65
vs 0.60. So: neutral on this card where the crowds are, a little dearer with a few, by design. Flags: --crowd-lod=off
| <k>, --crowdlog.
Pop (Movie Maker 1280x720, a still camera --zonecam, --hideme, tools/style/pop_check.py, 16 px blocks over 22):
lod_herd_roll (2,854 BETA near, x0.6) 75 events on / 98 off, all explosions in the mass; lod_few_roll (8 Destroyers
rolling in from 3.8 km, x1.4: the edge at 3,360 m) 2 / 2 (the same ground flicker at 5.5 s both ways). New scenes in
tools/style/lod_scenes.json: lod_stampede_watch, lod_destroyer_few, lod_few_roll (the formations only roll with an
--auto: use --auto=live with an absolute --zonecam).

**CPU, where it goes** (lj_line_engaged, --cpuprof, ms a frame): cockpit 0.38-0.46 (CockpitDress.update 0.22: the hands
0.09, levers / lamps / dictionaries ~0.1, the body 0.02; the arms 0.07; the feeds 0.05), models 0.31 (was 0.38-0.40),
HUD 0.14 + its drawing 0.24 (over, per frame) + 0.28 (static, ~23 redraws a second at ~1.7 ms each), wingmen 0.24,
swarm 0.12-0.18, SpeedFx 0.12, engine audio 0.11, mission 0.10, defences 0.09, allies 0.08. render+wait 2.5-3.2 ms, of
which the engine's own measured render CPU is ~0.2-0.4 ms: the rest is waiting on a GPU shared with the other runs.
Left: the HUD static layer's redraw (~1.7 ms each, hitches up to 20 ms); CockpitDress writes every lever, guard and
button transform every frame whether it moved or not (~0.1 ms); the hands' 30-odd part transforms a frame.

## HUD static layer and cockpit switchgear: the 1% lows (2026-10-13, same setup, shared PC: alternated runs)
Where a static redraw went (lj_line_engaged, timed per helper, ms per redraw): radar 0.42, radio box 0.33 (the typing
line re-shaped each step), paperdoll 0.21, roster 0.11, throttle tape 0.07, the rest ~0.35: ~1.5 ms in one frame,
~20 times a second. The 14-34 ms hitches: the radio box the first time a generated wingmate (or you) spoke
(PilotPortrait builds each face and its talking frame on first use: ~13 ms and ~4.5 ms) and the laser box the first
time its big type and kanji were drawn (glyphs rasterised through the fallback font).
- scripts/hud.gd: the static layer is four CanvasItems one after another in the order it was drawn in (so the
  picture is the same): everything up to the roster / the radar / the laser box and radio / the paperdoll and the
  rest. Each redraws at 15 Hz on its own phase a quarter period apart; a key change (radio line, pilot state,
  safeties...) still redraws all four at once. Each has its own shaped-text cache. The radio faces (yours, every
  generated wingmate's, both mouth frames) are made one every 0.1 s from 0.5 s into the sortie; the laser box's type
  is drawn clear off-screen on the first redraw.
- scripts/cockpit_dress.gd: sticks, levers, safety guards, pod buttons, knob, selector, hat, self-destruct cover and
  button, eject handles, fire buttons, torso and pedals written only when the value changed (_rot / _pos / _pos_y /
  _xf); each hand's fingers re-posed only when its curls, thumb or thumb gesture changed, each arm only when the hand
  or the torso moved.
Look: Movie Maker 1080p, screenlook with gestures (F7 knob, B, Y, 3, Z, 4) at the panel (--cklook=0,-40) and ahead:
master vs fixed, frames at 3.25-8.5 s differ only in ~120 px of corner text; the first two seconds only in the
random ground-wash dust.

| lj_line_engaged, --cpuprof --hitchlog (5 runs each, alternated) | master | fixed |
|---|---|---|
| 1% low fps | 52.9 / 57.7 / 62.8 / 56.0 / 61.6 (mean 58.2) | 64.2 / 67.3 / 56.9 / 64.5 / 63.7 (mean 63.3) |
| frames over 17.5 ms | 25 / 23 / 14 / 27 / 19 | 17 / 12 / 23 / 13 / 14 |
| HUD hitches past 6 s (HITCH lines) | 40 / 39 / 38 / 40 / 39 | 7 / 3 / 9 / 3 / 10 |
| worst static redraw ms | 33.8 / 18.6 / 17.6 / 19.2 / 17.5 | 4.4 / 6.2 / 8.3 / 5.1 / 8.6 |
| HUD static ms a frame | 0.21-0.26 | 0.18-0.23 |
| cockpit ms a frame | 0.413-0.442 | 0.384-0.408 |
destroyer_stampede (2 each): HUD hitches 15 / 12 -> 3 / 4, worst static redraw 15.6 / 14.7 -> 3.0 / 8.9 ms; its 1% lows
(88 / 108 -> 81 / 92) went the other way with the rest of those runs (the cockpit's own time up too: the PC's load).
The cockpit saving is small (~0.03 ms): in a fight the sticks and hands move most frames; it pays at rest.

## THE FRONT: the war-torn band at the front line (2026-10-13)
GROUND PAINTERLY's front-line band and GROUND DETAIL's war items (scripts/front_band.gd, shaders/front_line.gdshaderinc,
shaders/front_band.gdshaderinc, scripts/ground_detail.gd C_WAR / C_WARBIG / C_WRECK; docs/graphics_overhaul.md 1d).
RTX 4090, 1080p native MSAA 2X, every PAINTERLY layer, GRASS off, front off / on swapped every 4 s
(tools/style/front_bench.sh; shared PC, other helpers' Godot runs alongside, so +-0.02 ms run to run):

| scene | world GPU off -> on (ms) | frame off -> on (ms) | draws | prims |
|---|---|---|---|---|
| fl_noe_along (cockpit, NOE east through no man's land, 96 s) | 0.547 -> 0.614 (+0.067) | 2.56 -> 2.57 | 460 -> 465 | 726k -> 844k |
| fl_hover_line (cockpit, hovering 20 m over our line, the band filling the view: the worst case) | 0.790 -> 0.939 (+0.149) | 2.51 -> 2.42 | 539 -> 558 | 2165k -> 2465k |
| fl_hover_chase (the same, chase view) | 0.856 -> 1.035 (+0.179) | 2.57 -> 2.57 | 579 -> 599 | 2171k -> 2471k |

- After merging master's per-kind GROUND DETAIL drawing (1a9ad630; the war classes follow it) and trimming the low
  stumps (17.5k -> ~12k on Kitayama, the least seen from the cockpit), 96-120 s each:

| scene | world GPU off -> on (ms) | draws | prims |
|---|---|---|---|
| fl_noe_along | 0.548 -> 0.591 (+0.043) | 491 -> 502 | 528k -> 552k |
| fl_hover_line (worst case, cockpit) | 0.729 -> 0.824 (+0.095; ground +0.093, items +0.014) | 588 -> 639 | 1106k -> 1186k |
| fl_hover_chase | 0.760 -> 0.898 (+0.138) | 627 -> 677 | 1099k -> 1179k |

  Frame time unchanged. Bigger war chunks (2 km) were worse (+0.09 items: more instances sent), so 900 / 1300 m stay.
  The table above and the split below are the pre-merge build.
- The Developer's fixes (wrecked telegraph line, burnt-out trees, fine ash): fl_hover_line front off -> on 0.695 ->
  0.787 ms (+0.092: the band's ground and items as before; the trees and poles are world data, in both). Over the
  burnt forest (fl_still 30 m up at -2600, 100, 48 s each, burnt vs the leafy trees, --front-trees=off): 0.770 vs
  0.737 ms world GPU (+0.03 ms, +16-21 draws: three per 2 km chunk), frame time unchanged. The ash: 1,000 flakes
  (was 1,400), a few pixels each instead of screen-filling blobs up close: no more fill than before.
- Split (fl_hover_line, cfgs front_ground / front_items): the ground ~+0.08 ms (with TREES PAINTERLY's dead trees),
  the war items ~+0.06 ms. Over the 0.1 ms target only hovering over the band with it filling the view; NOE through it
  is within it.
- Got there (from +0.6 ms at the first build) by: the line and the band's strength per vertex (no per-pixel polyline),
  isotropic reads for the noise (no anisotropic taps), the craters' far sizes on one cell and gone into a mottle by
  ~1.5 m a pixel, small chunks and short reaches for the dense war items (a chunk's range is its own items'), the wire
  as a texture on two cards (the procedural coil alone was +0.04 ms), fewer, cheaper meshes.
- CPU: nothing per frame (no new terrain queries). Load +~0.5-0.75 s (GROUND DETAIL's band items, ~41k on Kitayama, 0.45-0.75 s; FarmLand's
  bake +~0.1 s, only its farmland cells test the band).
- Pop-in (tools/style/pop_check.py, 8 s of the 60 fps captures, before / after): the middle third of the screen 342 ->
  789 (cockpit NOE) and 182 -> 355 (chase) block events; the worst middle-band event is the same pre-existing frame in
  both, and none of the chase run's top 200 events are in the middle band. The extra events are the near ground (the
  crater detail) streaming past in the bottom third (1467 -> 2482, 3803 -> 8480). The items dissolve by their own
  distance (screen dither), as GROUND DETAIL's always have. Results: builds/trailer/frontline/pop/.

## ROAD v2: the main road's painted tarmac (2026-10-14)

Setup: RTX 4090, 1920x1080, MSAA 2x, vsync off. The PC was shared, with other helpers' Godot runs alongside, so runs
were alternated or interleaved.

- **Terrain only** (`tools/style/road_bench.gd`):
  - What runs: TerrainView alone on Kitayama's main road, z 8600.
  - The old and new shaders were swapped on the rings block by block in one process, 16 blocks of 30 frames.
  - The best block is the least contended. The medians were 2-4 ms of contention on both shaders.

  | view | old best (ms) | new best (ms) | change |
  |---|---|---|---|
  | low, 2.6 m over the road | 0.398 (earlier runs 0.408, 0.461) | 0.292 (0.321, 0.320) | -27% |
  | NOE, 6 m, in the seat | 0.596 (0.664, 0.664) | 0.376 (0.398, 0.398) | -37% |
  | 30 m above | 0.741 | 0.719 | -3% |
  | close-up | 0.718 (0.689) | 0.296 (0.336) | -59% |

  The ground under the asphalt is no longer painted. That saves more than the new texture reads cost (tarmac, crack
  tile, a 19 m wash). The saving is biggest where the road fills the view, as in NOE along it.
- **In game** (`tools/style/ground_bench.sh g_road_cockpit 26 --ground-patch=off`, three new/old pairs alternated):
  - GROUND PAINTERLY world GPU: new 0.684 / 0.678 / 0.695 ms, old 0.681 / 0.678 / 0.691 ms.
  - Chase (a pre-trim build): new 0.750 / 0.755 / 0.763 ms, old 0.750 / 0.748 / 0.733 ms.
  - The whole world is unchanged within the noise (+/-0.01 ms), with the same draws and prims.
- **Memory**: +0.7 MB for the tarmac (512 px RGBA + mips) and +5.6 MB for the crack tile (1024 px RGBA + mips), both
  lossless.
- **Pop / shimmer** (tools/style/pop_check.py over 3.8 s of the 60 fps NOE captures, before -> after):
  - Cockpit NOE: 131 -> 133 block events, mean e 4.24 -> 4.30, the same worst frame.
  - Low chase at 2.6 m: 6890 -> 7334 events, middle third 89 -> 99, the same worst frames. The extra events are in the
    bottom third: real grain streaming past where the old road was a smear.
  - No new pops. Files: builds/trailer/road_v2/pop_*.
- **QA**: `qa_sweep --only "wingdeath$|pause-mission|lj_kitayama_11|story_story_02_chain"`: 4 OK, 0 script errors,
  0 errors.

## Perf audit 2026-10-16: the Kagerou (k89) as the default, and the 1% lows

**Setup.**
- RTX 4090. Measured overnight; the PC was quiet, so the absolute numbers are higher than the 2026-10-13 tables.
- k89 and v2 runs were alternated, three rounds each. The tables give medians.
- **TSF bench:** `tools/bench_tsf.tscn` (`k89|v2 12 600 walk`), 1280x720, vsync off. It is a scene now: the models
  read the Game autoload, which a `-s` script can't see.
- **In game:** windowed 1920x1080, `--vsync=off --prof --cpuprof --invuln`, `--tsf=k89|v2` for every machine.
  Scenes:
  - `lj_line_engaged --auto=live` (60 s): four machines in a LASERJAGD fight, from the cockpit;
  - `wing_brawl --auto=legs` (60 s): chase view, the wing fighting a herd round the player;
  - `grappler_pack --auto=live` (50 s): Grappler v3.
- PERF's fps mean and 1% low come from the whole run; the section times (ms a frame) from CPUPROF.
- **New tools:**
  - `tools/tsf_meshinfo.tscn`: what one model draws (objects, materials, triangles, LODs per mesh). `shot=`
    and `wear=` give A/B pictures.
  - `tools/pose_microbench.tscn`: posing split per function, in us a call (headless debug build).
  - `tools/lod_check_glb.gd`: a glb's imported index LODs.

**Baseline: what k89 cost against v2.**
- **Per model:** 45 visible objects against v2's 34; 7 materials; 33k triangles near against v2's 12.5k.
- **The extra objects:**
  - the two weapon pylons' 12 pieces;
  - the pylon Type-87 and the pylon Type-79;
  - 4 hip plates;
  - up to 4 livery decals (separate quads).
- **Far silhouette:** 18.5k triangles (v2: ~5k).
- **Mid LOD:** the Blender parts get MeshLod's mid LOD as v2's do.
- **Animation LOD:** k89 skips frames as every style does.
- **Textures:** the baked maps are VRAM-compressed with mipmaps (`k89_bake.png` 2048, BPTC; `k89_surface.png` 512).
- **Posing:** k89's `_pose` (walk) took 100 us against v2's 80 us. The extra 20 us:
  - `_pose_pintles` 12.4 us: re-posing both pylons and the pylon gun every frame with the same values;
  - `pose_rcs` 5.7 us: a dictionary walk over the six jets, idle or not;
  - `pose_extra` 2.6 us.
- **The Blender guns had no LODs.** The Type-87 rifles, the pylon 87-P, the 57 mm and the Type-79 lost the glb
  importer's index LODs: they were copied with `surface_get_arrays`. Each drew its full 3.2-4.4k triangles at any
  range.
- **Wingmate HOLD/ENGAGE think:** one walk of the actives every 0.3 s. Wingmen 0.09-0.11 ms a frame for three; the
  same on both styles.
- **Grappler v3:** swarm step 0.015 ms, world GPU 0.47-0.49 ms; the same on both styles.
- **The 1% lows** (lj_line_engaged `--hitchlog`): two hitches, both on every run.
  - **A 61 ms frame at ~21 s.** It was in wingmen, then `_shoot`, then `Weapons._distant_rifle`: the first
    `sfx.has("ar_shot")` loaded the takes lazily. That meant six WAVs, plus three stale `ar_shot_{1,2,3}.ogg.import`
    whose .ogg files went in 544b3263. Each of those was a failed load and an engine error.
  - **12-14 ms frames at every story beat change** (four a mission). Inside `Story._enter`, `_set_lead`, then
    `_plan_update`:
    - FlightPlan's two always-on FLIGHTPLAN prints, ~5 ms;
    - the ribbon build, ~2 ms;
    - the lead's path, ~2 ms.

| bench_tsf, 12 walking (medians of 3) | frame ms | posing ms | draws | objects |
|---|---|---|---|---|
| v2 | 1.761 | 0.759 | 37 | 388 |
| k89, before | 2.284 | 0.985 | 51 | 584 |
| k89, after | 2.088 | 0.903 | 38 | 463 |
(t89n's table of 2026-10-14: v2 1.68 ms / 0.68 ms posing / 39 draws on a busier PC.)

**Fixes.** None of them changes how anything looks or plays.
1. **Pylons and RCS posing** (7198cc58):
   - A V3 / k89 pylon at rest (stowed, its gun cold, or the sword's) is no longer re-posed every frame.
   - `pose_rcs` returns at once while every jet is out and nothing would light one.
   - `_pose_pintles` 12.4 -> 4.6 us, `pose_rcs` 5.7 -> 1.8 us, k89 `_pose` walk 100 -> 83 us (v2 80).
2. **Weapon LODs** (7198cc58): `WeaponMeshes.copy_surfaces` / `surface_lods` keep the importer's LODs on every Blender
   gun copy, the mirrored left rifle included, and on the Type-79. The renderer picks them under a pixel, as everywhere
   else.
3. **No engine error per model built** (7198cc58): the far silhouette's bake read `global_position` out of the tree.
4. **Each pylon at rest is one mesh** (2f484c95):
   - Its six pieces are baked at the build into one mesh, at the rest pose: the same vertices, colours, UVs and
     surface-detail frames, its own mid LOD, the torso's wear, cached per livery.
   - It is shown while the pylon is still; the pieces come back the moment it moves.
   - One model: 45 -> 35 objects.
   - The picture A/B (merge on against off, 900x900, behind the shoulder) differs only in scattered single pixels of the
     wear speckle: 38 px sound, 595 px at 60% wear. The same build against itself differs by 125 px.
   - `--pylon-merge=off` turns it off.
5. **The 61 ms hitch** (78ef6561): main.gd loads the other machines' gun takes (ar_shot, rifle, cannon, ap_cannon) at
   the mission's load. The sounds are the same.
6. **The beat-change hitch** (78ef6561): FLIGHTPLAN lines only with `--planlog`.
7. **Found by QA, both already broken on master:**
   - **The lounge would not load** (88eea507): lounge.gd had a parse error, the PINTLES loop's `pl` shadowing a label.
     QA mp_sortie_captain failed on it.
   - **The simulator's fresh machine** (4a143f55): after it, SwordCqb (and its grab and stomp) still held the freed
     MechModel. That was ~6,400 script errors a training run, each an engine print; the training QA job took 112-126 s
     and now takes 67 s.

| in game, medians of 3 (fps mean / 1% low / models ms) | k89 before | k89 after | v2 before | v2 after |
|---|---|---|---|---|
| lj_line_engaged | 298 / 84.1 / 0.050 | 308 / 87.4 / 0.047 | 314 / 83.3 / 0.045 | 312 / 88.7 / 0.046 |
| wing_brawl | 395 / 125 / 0.22 | 406 / 126 / 0.19 | 425 / 130 / 0.18 | 417 / 129 / 0.19 |
| grappler_pack | 450 / 144 / 0.20 | 463 / 147 / 0.18 | 473 / 154 / 0.17 | 473 / 153 / 0.17 |

- **Draws:** grappler_pack k89 297-298 -> 287-290.
- **The gap:** k89 against v2 was 5-7% slower; it is now 1-3% (v2 is the noise floor of the same runs).
- **lj_line_engaged `--hitchlog`, 60 s:**
  - worst frame 66 -> 14 ms (min fps 15 -> 71);
  - frames over 17.5 ms 2-3 -> 0;
  - beat changes 12-14 -> 7-9 ms;
  - 1% low 112 -> 117 fps.
- **Script time per system** (lj_line_engaged, after, ms a frame): cockpit 0.31, HUD over-layer drawing 0.20, HUD 0.10,
  wingmen 0.10, swarm 0.09, HUD static 0.08, SpeedFx 0.075, engine audio 0.05, models 0.047, mission 0.044, allies
  0.036, defences 0.033, player 0.033, lasers 0.027, weapons 0.025, gore under 0.01. Only the models changed.
- **Network** (tools/mp_test.sh, headless, host + 1 client, `--auto=live`): pilot state 2.5 KB/s at 30 Hz from the
  client, ~83 B a state, with the knock-down's fall code (NET_PROTOCOL 43). Nothing networked was changed here;
  NET_PROTOCOL is unchanged.

**Proposals, not applied** (each would change something you could see or hear):
- **The stale `audio/sfx/ar_shot_{1,2,3}.ogg.import` (first priority).** Their .ogg files went in 544b3263, and
  0585e239 brought the .import files back.
  - `RifleFx._load("ar_shot")`, your own rifle's crack, finds 6 WAVs and 3 nulls. About a third of your rounds pick a
    null take and play no crack.
  - `Sfx` and `GunAudio` get the same nulls, but the wing's rifles play the ar_near / ar_far takes when GunAudio is up.
  - These are also all 7 of the engine errors left in every QA job.
  - Deleting the three .import files fixes both. Every round of your rifle would then crack, so it changes what was
    heard when the gun sound was tuned on 2026-10-16.
- **Shadows on the pylon sword and gun.** The pylon Type-79 and the pylon gun cast sun shadows; every other TSF mesh
  doesn't. With SHADOWS on, only those two cast a shadow, and they cost shadow-pass draws. Turn them off, or give the
  whole machine shadows.
- **The far silhouette.** It is 18.5k triangles for k89 (v2 ~5k). It could be baked from the parts' mid LODs, which
  are under a pixel at 700 m+. The cost is load time (MeshLod on the whole machine) and a small risk of a change at the
  switch.
- **Glb-extracted gun albedos.** The `v3_type87_t87_albedo.png` family are lossless 1024 RGB with mipmaps (~5.3 MB of
  VRAM each). VRAM compression would save memory, at slight block artefacts up close. The copies without mipmaps
  beside them are not loaded at runtime.
- **The rest of a beat change** (~7-9 ms): the flight-plan ribbon (2 ms) and the lead's path (2 ms) could be built over
  a frame or two.
- **Still the biggest script items, unchanged since 2026-10-13:** the cockpit (0.31 ms) and the HUD's per-frame layer
  (0.20 ms).
- **The remaining k89 objects over v2:** the hip plates, the decal quads, and the pylon gun and sword (other
  materials). Fewer would need Blender merging or a decal atlas.

**QA** (`qa_sweep --jobs 3 --only 'wingdeath$|dbg_board_tsf|pause-mission|training|captain_wing_101|refugee_evac_101|story_02_real|lj_kitayama_11|mp_sortie_captain|dbg_firearc_noe|fireflies'`):
- k89 (the default) and `--extra=--tsf=v2`: 11 / 11 OK each, 0 script errors.
- The 7 engine errors left in every job are the stale ar_shot .ogg imports, all on master before this audit (see the
  first proposal).

## THE FRONT's ruined buildings and the tree belts (2026-10-16)
Setup: windowed 1280x720, vsync off, `--mission=hunt_laser --sortie-seed=1165962255 --weather=clear --auto=full
--invuln --prof --quit=150`, RTX 4090, shared PC.

The Developer's playtest found two things:
- no man's land's towns stood perfect;
- old tree art (FarmItems' tree belts) showed among TREES PAINTERLY's.

Now 771 of Kitayama's 2,056 breakable buildings come through the war at load (`Props._front_ruins`): 130 scarred,
102 sagging, 308 shells and 231 rubble footprints. The belts are the zone's own tree species.

| (2 runs each) | before (36efa442) | after |
|---|---|---|
| fps mean | 136.5 / 141.0 | 130.7 / 145.1 |
| 1% low | 43.9 / 44.8 | 35.6 / 42.0 |
| draws (mean of the 2 s windows) | 503 / 508 | 518 / 521 |
| primitives (mean) | 1.19 M / 1.19 M | 1.21 M / 1.22 M |
| gpu world (mean) | 1.73 / 1.55 ms | 1.91 / 1.67 ms |

- **Result:** the after numbers are within the PC's run-to-run noise.
- **The first cut was too expensive.** It put the load-time wrecks in the fight's wreck MultiMeshes: one per kind,
  drawn at every range, with every variant's vertices. That was 1.72 M primitives.
- **What changed:** the load-time wrecks now go in their own batches, one per 2 km chunk and kind. Each batch is
  drawn out to 2 km past its chunk (`RUIN_CHUNK`, `RUIN_FAR`).
- **The belts** are 24 tree batches for the whole zone (6 km chunks, `Props.cosmetic_trees`). FarmItems' chunk meshes
  no longer carry their cone trees.
- **Load time:** the ruins take about 24 ms.

## Perf pass 2026-10-17: the day's CQB / gait / pylon work
Setup: RTX 4090, shared PC (other helpers' Godot runs alongside: before / after alternated, medians of the quieter
rounds). "Before" is 54584802 (the morning's master) in a worktree.
- **TSF bench** (`bench_tsf.tscn k89 12 600 walk|pintles`, 1280x720, vsync off):
  | | frame ms | posing ms | objects |
  |---|---|---|---|
  | walk, before / after the day / after the pass | 2.6-3.0 / 3.5-3.7 / ~3.3 | 1.1 / 1.5 / 1.4 | 505 |
  | pylon guns out, before / after the day / after the pass | 2.6-2.8 / 3.7-3.9 / 3.5-3.6 | 1.35 / 1.9 / 1.8 | 612 / 828 / 735 |
- **Posing** (`pose_microbench.tscn k89`, us a call): `_pose` walk 104 before, 112-131 after the day (the planted
  IK gait), 113-120 after the pass; `pose_t87` x2 7.8 / 25 / 14-16; `pose_pintle` x2 4.9 / 11 / 7-8.
- **In game** (60 s, `--vsync=off --prof --cpuprof --invuln`, 1920x1080): wing_brawl models 0.25-0.27 -> 0.34-0.36
  ms a frame before the pass (fps 273-298 -> 254-277); lj_line_engaged the same within the noise (231 vs 235 fps,
  the second round's whole frame slower on every system: the shared PC).
- **Fixes:**
  - The clamp posts' posing: node lists and rests looked up once at the build, not `get_meta` / string keys a frame;
    the clamp run and the gun's remaining run in MechModel fields (`pyl_clamp`, `pyl_rem`), not PackedFloat32Arrays
    copied in and out of `style_state`; the posts not re-posed while the gun's lay is unchanged.
  - Far off (posed crudely: small on screen) the posts, stages and heads are hidden and not posed.
  - A gun pylon fully out (its clamps run forward) is rigid from the base to the carriage: those six pieces drawn as
    one baked mesh while it's so (`MechV3.pylon_deployed`, `PYL_CHAIN`), as the pylon at rest already is: -9 objects
    a deployed machine.
  - The planted gait: the dead forward-kinematic stride sum in `_plant_phase` (its `_pf` never read) skipped under the
    IK gait; the hips' planned height worked out once a pose for both legs.
  - The deployed bake posed the gun out of the tree: two engine errors per machine built. Fixed (`pose_t87` aim=false).
- **Left:** the planted gait (~10-20 us a machine a full pose, debug build) and the pylon's extra pieces while moving
  are the price of the look; the animation LOD poses other machines every 2nd-8th frame and not at all off screen.

## Perf audit 2026-10-18/19: after the big batch (kitayama v3, FIREFLIES rework, the 3D lobby, loading screens...)

**Setup.**
- RTX 4090, shared PC: 3-5 other helpers' Godot runs alongside for most of the night, the PC quieter in the "after"
  battery. Compare sections and counts within a pair, not whole-frame fps across the night.
- "Before" is f2891b81 (this morning's master), a copy in the scratchpad with the same measuring code; "after" is
  this branch.
- **Windowed:** the non-console exe, `--position 1900,600 --resolution 1920x1080 --audio-driver Dummy`,
  `--vsync=off --prof --cpuprof --invuln`, plus `--hitchlog` on the story scenes. The game's stdout went through a
  pipe (see finding 1).
- **Headless** (`--fixed-fps 60`) for the deterministic hitch hunts and the two-player run.
- **New measuring:**
  - `PERFMEM` (with `--prof`'s PERF line): static and video memory, objects, nodes.
  - `lounge_prof` (`--prof` in the lounge) now also walks into the hangar, briefing room and quarters and back
    (twice): each switch's ms, each room's frames, then the memory.
  - `tools/print_bench.tscn`: what one print() costs in a build.

**Measurements** (one run each; scene: fps mean / 1% low / worst ms; mean draws; mean primitives; static / video
memory MB; mission build s from the LOAD line):

| scene | before | after | draws | prims | memory | load before / after |
|---|---|---|---|---|---|---|
| LASERJAGD lj_line_engaged (60 s) | 217 / 107 / 12.1 | 238 / 110 / 13.6 | 489 | 1.24-1.27 M | 1003-1008 / 832-836 | 17.2 / 14.5 |
| LASERJAGD hunt_laser full, big herd (150 s) | 189 / 86 / 18.8 | 206 / 95 / 18.0 | 507-520 | 1.22 M | 1011-1015 / 823-827 | 16.4 / 13.2 |
| wing_brawl (60 s) | 184 / 102 / 14.6 | 241 / 119 / 31.1 | 326-338 | 1.02-1.03 M | 862-867 / 720-724 | 15.1 / 10.7 |
| grappler_pack (50 s) | 240 / 128 / 10.9 | 355 / 175 / 8.2 | 297-300 | 0.97-1.01 M | 849-854 / 559-563 | 16.0 / 13.7 |
| FIREFLIES first fight (90 s) | 187 / 86 / 15.8 | 234 / 112 / 11.9 | 413 | 0.93 M | 873-877 / 749-753 | 14.7 / 11.3 |
| FIREFLIES depot, fight2 (200 s) | 111 / 48 / 53.5 | 125 / 42 / 104 | 503-506 | 0.92-0.93 M | 886-890 / 788-792 | 12.5 / 12.5 |
| FIREFLIES depot, 140 s, alternated x2 | 138-140 / 63-66 / 22-23 | 135-140 / 59-64 / 26-32 | 474-482 | 0.92 M | | |
| FIREFLIES NOE run (90 s) | 186 / 85 / 26.3 | 206 / 90 / 23.4 | 451-458 | 0.98 M | 871-876 / 748-753 | 13.6 / 10.7 |
| FIREFLIES last stand (120 s) | 142 / 66 / 59.9 | 208 / 75 / 31.4 | 485-488 | 1.0 M | 878-884 / 719-751 | 13.1 / 11.1 |
| REFUGEE last convoy (120 s) | 199 / 81 / 19.8 | 228 / 93 / 22.2 | 477-480 | 1.47-1.51 M | 1019-1027 / 827-831 | 17.1 / 19.3 |
| THE CAPTAIN'S WING C, seed 616 (150 s) | 216 / 96 / 21.6 | 235 / 104 / 17.7 | 433-436 | 1.24-1.27 M | 908-913 / 759-795 | 15.2 / 12.6 |
| THE MINAMIDA LINE (story_02, 150 s) | 218 / 114 / 18.2 | 214 / 108 / 16.3 | 451 | 1.21 M | 985-990 / 805-809 | 15.4 / 12.4 |

- **Against the earlier baselines:**
  - lj_line_engaged 217-238 fps sits with 2026-10-17's 231-235 on a shared PC (2026-10-16's 298-308 was a quiet
    overnight PC).
  - Every section scaled together with the PC's load (cockpit 0.47-0.50 ms against 0.31 on 2026-10-16, the HUD's
    over-layer 0.32 against 0.20, the models 0.079 against 0.047). Nothing stood out on its own: no per-system
    regression in the LASERJAGD, CAPTAIN'S WING, REFUGEE or Minamida scenes.
  - A frame is still ~1.3-1.5 ms process, 0.5-1.0 ms physics, 2.3-2.6 ms render CPU (GPU 0.2-0.4 ms). The render
    CPU side is the biggest single part, as on 2026-10-13.
  - The FIREFLIES depot is the heaviest scene in the game. At its peak (100-130 s: 8 machines, 250 actives,
    500 awake) the physics tick is 8-13 ms (wingmen, weapons and swarm ~0.6 ms a frame each), so a slow frame
    takes two ticks.
- **The lobby** (lounge `--prof`, windowed): the hub 491-683 fps (worst 6-17 ms), 171-179 draws, a room 900-1300
  fps. Memory: static 506-516 MB, **video 1.5-1.6 GB** (textures 1.26-1.33 GB: the 3D rooms; see the proposals).
- **The carrier** (`--carrier-bench`, 10 TSFs): 343-538 fps a camera, 61-165 draws, 0.15-0.48 M triangles, posing
  0.64 ms a frame; worst 31 ms once (the chase camera's start).
- **The fleet bombardment** (`--bship-bench`): 292-443 fps, 71-163 draws, 0.27-0.64 M triangles. Worst frames 28-42
  ms on the overhead, barrels, shore and combined cameras (the salvos landing: see the proposals).
- **Two players** (host + 1 client, headless, LAN; `wing_brawl --auto=legs`, then `--auto=full` cruising):
  - host to client in combat: 17-20 KB/s app level, 64-80 msg/s (BETA snapshots 10-13 KB/s at 22 Hz, ~590 B each;
    pilot states 5.9 KB/s at 30 Hz: the host's own and its 3 AI machines, ~197 B a message);
  - cruising 6.5 KB/s, 43 msg/s; client to host 2.6 KB/s, 34 msg/s (pilot state 2.5 KB/s, as on 2026-10-16);
  - on the wire (ENet, range coder) 3.6-4.4 KB/s cruising; RTT 5-20 ms.
  - Nothing networked changed in the batch or here: no regression against the netcode table (26-27 KB/s app with a
    bigger herd). NET_PROTOCOL unchanged.

**Findings, by cost** (the ones fixed are marked):
1. **Load times: 12.5-17 s a mission, the wing alone 5.2-5.4 s (fixed in part).** MechModel's mid LOD
   (`MeshLod.simplify`) re-clustered every part for every machine: ~600 ms a machine, as each slot's livery made
   its meshes new. Fixed (fd6ad5e7): ~2-3 s off every mission with a wing.
2. **The lobby: 3.3-4.1 s of every lobby load building all 17 3D rooms, and a 45-85 ms stall at every door
   (fixed).** Each Hub3DRoom built its viewport, model and textures at the lounge's load (~130-300 ms a room). Each
   area switch loaded the room's painting from disk (it isn't held between visits: ~35-40 ms), and the hangar rebuilt
   the whole TSF model with the livery it already wore (~18 ms). Fixed (af7ca65f, 50c060a4).
3. **print() and `flush_stdout_on_print` (lead 1): not a cost in normal play.**
   - The 2 ms is a debug build's `FlushFileBuffers()` on stdout after every print (Godot's WindowsTerminalLogger,
     DEBUG_ENABLED). The project setting doesn't change it on Windows: flush on and off measured the same.
   - It only costs when stdout is redirected to a file: the QA harness, mp_test.sh and these measurements. That's
     2.1 ms a print; through a pipe that is read at once it's ~10 us.
   - In normal play: the editor's windowed exe with no redirect ~30 us a print, the console exe in its own window
     ~28 us. The release export has no stdout flush, and the file log's per-line flush measured free (log on and off
     the same).
   - A mission prints 1-2 lines a second outside the profiling lines (LogBatch already makes the story and radio
     lines one print a frame). That is under 0.1 ms a second.
   - **Kept on:** it keeps user://logs/godot.log whole when the game is killed, and Crash's reports read that log.
   - **Fixed for the tools:** qa_sweep pipes its Godot jobs (d64be282), and this audit's runs used a pipe.
4. **FIREFLIES depot (lead 2): the wing thought on one tick (fixed).**
   - Every wingman started with `_think = 0`, so all eight scanned the swarm, read the Destroyer-class and ran their
     stress on the same tick every 0.3 s. That was ~2-2.5 ms of one tick. Fixed (3b4ed08d).
   - The rest of the peak is spread out: per frame, wingmen 0.55-0.66 ms (their `_shoot` 0.2), weapons 0.6 ms (the
     tracers' traces and hits 0.4), swarm 0.6 ms, models 0.45-0.49 ms, cockpit 0.5 ms.
   - The one-off 45-104 ms frames in the windowed runs were the GPU: the world view at 22-63 ms in one frame, at
     different times each run (110 s, 25 s), no pipeline compiled. That is the shared PC's GPU, or an effect we
     couldn't pin down: not the wing or the swarm.
5. **FIREFLIES last stand: a 41-44 ms frame at Morishita's death, in 2 of 3 runs (reported).**
   - About 18-19 ms process pass, 16-17 ms render, and 2-4 pipelines compiled the first time: swarm.gdshader meshes
     plus a vertex-coloured StandardMaterial3D. The first breach inset is 8-9 ms on top.
   - With markers in every script's _process (Hitch.enter) the third run had no such frame, so the source isn't
     confirmed. The pipelines point at the warm-up list (scripts/warmup.gd); see the proposals.
6. **FIREFLIES first fight (lead 3): not reproduced.** Windowed worst 15.8 / 11.9 ms; headless `--fixed-fps 60`
   worst 17.7 ms. No 32 ms frame at the touchdown.
7. **Mech model posing (lead 4): not reproduced windowed.**
   - The sortie audit's repro (REFUGEE seed 18600, 270 s): the models' worst call was 0.7 ms and the worst frame 15.7
     ms.
   - Across every scene the models' worst was 0.5-2.8 ms. The 20-109 ms headless spikes were the loaded machine
     (hitch.gd's own note on random single-section spikes).
8. **Engine audio (lead 5): no 74 ms spike with real audio (one 150 s depot run each way, the run the Developer
   allowed).** The worst was 1.0 ms before and 1.6 ms after.
   - What it does do: after a stall (the load, a long frame) the synth refilled the whole drained buffer at once. That
     was 10-12 ms with the Dummy driver at a mission's start, more with a firefight's thumps.
   - Fixed (a86277cc): at most two usual frames' worth plus 30 ms a frame. Now 3-4 ms.
9. **Smaller ones, reported:**
   - Every mission run logs `ERROR: No loader found for resource: res://audio/sfx/promotion_fanfare.wav` during the
     load (after PILOTGEN). That's a failed load each time, though its .import and imported file are present: worth a
     look.
   - The lobby's `UNSTUCK (walk)` print fired every frame while lounge_prof teleported the pilot. That's the
     profiler's fault, not play.

**Fixes** (none changes what's seen, heard or played):
1. **MeshLod's colour-blind half kept per geometry** (fd6ad5e7).
   - `MeshLod.simplify` splits into the pieces and each big piece's clustering, memoised by vertices, indices, UVs
     and leg_y, and the colour-dependent pick, which still runs every time.
   - Every part's LOD index lists hash the same before and after, for four liveries.
   - A machine after the first: 860-920 -> 205 ms (headless).
   - The wing's load stage: lj_line windowed 5442 -> 3191 ms (headless 6849 ms on a busy PC -> 1217 ms). A whole mission build:
     17.2 -> 14.5 s (lj_line), 15.1 -> 10.7 s (wing_brawl).
2. **The lobby's room switches** (af7ca65f).
   - A 3D room no longer loads its painting for the background. The doors' painting is loaded once a lounge visit
     (`_painting`).
   - `MechSprite.set_livery` with the livery the model already wears rebuilds nothing.
   - Switches before: hangar 53-75, quarters 71-86, hub 73-80 ms. After: first visits hangar 18-30, quarters 41-49
     (its painting's first load), hub 9-14 ms; repeat visits 0.2-9 ms.
3. **The lobby's 3D rooms built when first shown** (50c060a4).
   - The hub is built at once. Every other room loads its model and textures in the background (Prefetch) and builds
     its viewport on its first `set_active(true)` / `texture()` / `refresh()`.
   - Collision and depth are read at the load as before.
   - Headless there's no background load (fa60e708): the dummy renderer's resource owners aren't thread-safe. QA
     caught two jobs with broken RIDs. Headless, a room loads when first shown; windowed, the background load ran
     clean.
   - The lounge's room build: 3255-4098 -> 818 ms. First visits cost the same as before within the noise.
4. **The wing's think staggered by slot** (3b4ed08d).
   - Same 0.3 s cadence and work; each machine starts at a slot-fixed phase (up to 0.3 s later at the very start).
   - Headless depot (200 s): wingmen ticks over 3 ms 442 -> 71, over 4 ms 151 -> 13; 1% low 75.7 -> 83.5 fps.
   - Windowed, alternated twice (140 s each): wingmen ticks over 3 ms 256-284 -> 23-61, over 4 ms 83-131 -> 1-13.
     The whole frame's fps and 1% low are the same within the noise (135-140 / 59-66). The wing was one of several
     ~0.6 ms systems at the peak.
5. **The cockpit synth's refill capped after a stall** (a86277cc). engine_audio's first-seconds refills 10-12 -> 3-4
   ms; nothing audible changes (steady play never reaches the cap).
6. **The tools.**
   - qa_sweep pipes its Godot jobs' output (d64be282). In a QA run every print was a 2 ms disk flush: the jobs' frame
     times and their wall time paid for it.
   - mp_test.sh and sortie_test.sh still write straight to files.
   - Indicative: this sweep's LASERJAGD rolls took 48-107 s against 95-208 s in the previous sweep. The missions'
     outcomes differ from run to run, so it isn't a like-for-like timing.
   - Run from PowerShell, the serial jobs need `BASH_EXE` (e.g. `C:\Program Files\Git\bin\bash.exe`): `bash` isn't
     on its PATH.
   - Also added: `PERFMEM`, lounge_prof's rooms, tools/print_bench.

**Proposals, not applied** (each changes what's seen, or is a bigger change):
- **The lobby's VRAM (1.5-1.6 GB, 1.26-1.33 GB of it room textures).**
  - Every room's 10-90 lossless 1024-2048 px textures are loaded, uncompressed and without mipmaps: 826 MB of RGBA8
    across the 17 rooms.
  - Options:
    - VRAM-compress them (BPTC keeps the painted look closest; it's a visible change, and they're pixel-exact on
      purpose);
    - free a room's textures when you leave it (each re-entry then reloads, ~100-300 ms);
    - load only your own bedroom of the eight (the other seven are ~330 MB).
- **A mission's load is still 11-19 s windowed.**
  - The stages: "the land" (Props) 2.1-2.9 s, "the front line and the BETA" 2.0-5.1 s (the swarm's meshes and LODs
    ~1.35 s headless, the defences ~1.5-1.75 s where a mission has them), "ground detail and farm fields" 2.8-4.5 s,
    the wing 1.1-3.2 s.
  - Windowed, each machine costs ~2 s more than headless: the first machine's shaders and uploads.
  - Candidates:
    - build the swarm's per-kind meshes and LODs once a session (they're the same every mission; the geometry memo
      already skips their clustering on the second mission);
    - bake the BETA's mid LODs into their meshes at import (as vat_import does for the Destroyer and Grappler);
    - warm the TSF materials in the menu.
- **The FIREFLIES depot peak** (two physics ticks in a slow frame). The next-biggest pieces:
  - the wing's `_shoot` (0.2 ms a frame for 7);
  - `Swarm.destroyer_ahead`: it walks every creature of every nearby formation a think, for the 1-2 Destroyer-class.
    A per-formation list of its Destroyer-class would make it ~free, but the list must follow every spawn and death.
  - the tracers' hits (0.4 ms).
  A frame cap or a physics-tick cap at the peak would stop the spiral, but that changes how the game runs.
- **Morishita's death frame (41-44 ms, 2 of 3 runs).**
  - Add the death's new combinations to the warm-up (scripts/warmup.gd's extra list): the swarm.gdshader meshes and
    the vertex-coloured material that compiled.
  - Pre-make the breach inset's SubViewport at the load (8-9 ms the first time, plus its pipelines).
- **The bombardment cinematic's 28-42 ms frames** when the salvos land: worth a `--hitchlog`-style pass if the
  trailer is recorded live (a `--write-movie` recording is unaffected).
- **mp_test.sh / sortie_test.sh** could pipe their Godot output through `cat` (`2>&1 | cat > log &`) for the same 2 ms
  a print; their kill-by-PID logic would need the Godot PID rather than `$!`.

**QA** (`python tools/qa_sweep.py --jobs 3 --only 'story|ff_|lj_|refugee|captain|training|wingdeath|lounge|lobby|bugnote|mp_'`):
- **All 134 jobs OK, 0 script errors.**
- **The 118 parallel jobs.** Two of them logged dummy-renderer RID errors from the threaded room loads (above); after
  fa60e708 the 36 lounge / romance / lobby / bug note jobs were re-run: 36 / 36 OK, 0 errors.
- **The 16 serial jobs** (mp_* and lobby_net, with `BASH_EXE` set): all OK.
- **mp_sortie_watch's error** ("The multiplayer instance isn't currently active", x2) was in the previous sweep too.

## Perf follow-ups 2026-10-19: the audit's proposals that change nothing seen or heard

Setup as above: RTX 4090, windowed non-console exe at 1920x1080, every run muted (no real-audio
run here). The PC was quieter than in the audit's night.

**1. The lobby's video memory (a9b553f6).**
- **The cause.** The lounge held all 17 3D rooms: their pictures, models and lossless textures, ~1.3 GB.
- **What changed.** A room is held only while it's shown or a door away.
  - Hub3DRoom.preload_bg loads a room a door away in the background: its model, textures and depth.
  - Hub3DRoom.release lets every other room go, except the hub.
  - Of the eight bedrooms, only your own is kept near. Another's, or a free one, loads as you walk in.
  - The doors' paintings work the same way: this area's and the ones a door away are kept and prefetched
    (Prefetch.forget lets the rest go).
  - Headless there are no background loads (the dummy renderer).
- **No compression.** The textures stay pixel-exact.

| lounge `--prof`, windowed | before | after |
|---|---|---|
| video memory (the hub, its 5 neighbours loaded) | 1546-1597 MB | 893-922 MB |
| video memory in another room | 1546-1597 MB | 578-869 MB |
| door into the hangar (a door away) | 18-30 ms | 24 ms |
| door into the briefing room | 5.1-8.4 ms | 5.7 ms |
| door into the quarters (first visit) | 41-49 ms | 4.9-7.2 ms (its painting prefetched) |
| door back to the hub | 9-14 ms | 13-20 ms |

- A jump to a room no door leads to (the profiler's quarters to hangar, impossible on foot) builds it from disk:
  354 ms.
- The hangar's TSF (MechSprite) rendered its viewport and posed its model in every room while hidden. It doesn't now
  (74a0ac7e). Hub draw calls: 171-177 -> 134-140.

**2. The load stages (74a0ac7e).**
- **The BETA's corpse meshes and their mid LODs are made once a session.** They were ~1.4-1.5 s of every mission's
  "front line and the BETA" stage (Swarm._ready). Each mission still joins its far stand-in to its own copy.
- **The mid LODs aren't baked at import.**
  - The only heavy ones were the corpse variants, and BetaMeshes builds those in code, not from an import.
  - The live meshes' mid LODs cost 1-12 ms (the Destroyer and Grappler bring theirs from vat_import; the geometry memo
    covers the rest).
  - So the session cache is the safe equivalent.
- **The TSF warm-up already happens in the lobby.**
  - The lounge's hangar TSF builds a MechModel at the lobby's load. That warms the shared Kagerou resources: shaders,
    baked textures, gun meshes, the LOD geometry memo.
  - A REFUGEE load from the lounge spent 1.64 s in "the wing" against 2.90 s straight from the command line.
  - What's left is per livery (each slot's merged parts and pylons). Doing that in the menu would be a visible
    1-2 s stall there, so it isn't.
- **New test flag:** `--reload-at=<s>` reloads the mission once, s seconds in. That's the session's second load.

| lj_line_engaged windowed, `--reload-at=3` | first load | second load |
|---|---|---|
| whole build | 14.2-15.3 s | 8.9-9.1 s |
| "front line and the BETA" | 3.9-4.2 s | 2.29-2.36 s (corpses 1528 -> 32 ms) |
| "the wing" | 2.8-2.9 s | 97-101 ms (MechModel's caches, by livery) |

- **Left:** "the land" (2.4-2.9 s) and "ground detail" (3.0-3.7 s) are built again for every mission. They depend on
  the zone and the mission's clearings.

**3. Morishita's death frame (d046fa40).**
- **The cause** (markers in every script's _process, ff_morishita).
  - It wasn't the inset. It was `BreachScene._bite`: the first bitten limb made PilotFigure build its stump mesh (a
    GDScript tube) and its vertex-coloured material, 16-25 ms. The renderer then built that material's pipeline,
    another ~17 ms.
- **The fix.** These now join the mission's warm-up (BreachScene.warm_items / warm_figure):
  - the stumps;
  - the drag-out's Tank-class (a plain mesh in the cling rig);
  - the Soldier-class puppet;
  - the cockpit diorama's materials;
  - a pilot figure.
- **The breach inset** is made at setup and kept, hidden and not drawn between breaches. Its first opening was 8-12 ms.
- **Verified** (windowed `--hitchlog --pipelog`):
  - before: ff_morishita 28-51 ms at the bite in 6 / 6 runs, ff_laststand 41-60 ms in 2 / 3;
  - after: 3 x ff_morishita and 3 x ff_laststand, worst 13.9-17.4 ms, no frame over 25 ms.
  - What still compiles at a breach's start is specialisations (built in the background) and the CQB knife; neither
    stalls.

**4. The bombardment's salvo frames: not reproduced on a quieter PC.**
- Three `--bship-bench` runs: worst 6.7-10.3 ms a camera (overhead 10.0-10.3, shore 7.8-8.7), against 28-42 ms on
  the audit's busy night.
- The 10 ms frames are salvos landing. `Swarm.blast_kill` is 4-6 ms when two or three shells land in one frame, the
  first landing ~8 ms.
- At 450-670 fps a camera, nothing needs changing. Spreading the kills over frames would delay a shell's dead by a
  frame, so I left it.

**5. `promotion_fanfare.wav` "No loader found": not a game bug.**
- It only appeared in the audit's "before" copy: a git archive with a copied .godot.
- None of the worktree's runs, the main checkout or the Play copy showed it.
- After the merge and a re-import, windowed and headless loads (`--verbose`) load it cleanly.
- Its .import and imported .sample are present and valid everywhere.

**6. mp_test.sh / sortie_test.sh (e6737a0b).**
- Each Godot's output goes through a pipe: `> >(cat > log)`. That's process substitution, so `$!` is still the Godot
  process and the kill-by-PID is unchanged.
- A second's wait at the end lets the cats finish.
- QA mp_sortie_alone, mp_sortie_alonekia and mp_test: OK, logs whole.

**7. `Swarm.destroyer_ahead` (865d618a).**
- Each formation keeps its Destroyer-class in `dest`, filled where its creatures are made. That's the one place; a
  creature's kind never changes and nothing leaves a formation's list.
- Same creatures, same order, same answer.
- FIREFLIES depot, headless `--cpuprof`, 140 s: 0.091 -> 0.006 ms a frame (worst call 0.8 -> 0.2 ms); the wing
  1.04 -> 0.95 ms a frame.

**QA** (`python tools/qa_sweep.py --jobs 3 --only 'story|ff_|lj_|refugee|captain|training|wingdeath|lounge|lobby|bugnote|mp_'`,
`BASH_EXE` set): **134 / 134 OK, 0 script errors, 0 engine errors in every job** (mp_sortie_watch's
old "multiplayer instance isn't active" pair didn't show this time). The whole sweep took 83 min: with every
Godot's output now through a pipe, that sweep is the first to finish in under 1.5 hours.


## Load hitches and load times (2026-10-19 evening)

**What was slow** (the Developer's player-debug report, and LOAD DETAIL: a new line with every stage's parts):
- **GROUND DETAIL**: 4.0-4.9 s of every corridor load (338,037 items; 1.6-2.0 s on the zones), all on the
  main thread in one frame: 3.3-3.8 s of placement rules, then ~0.9 s of 338k `set_instance_*` calls.
  That was the "4410 ms hitch right after the screen came up": the next mission's build stage under its
  loading screen. The 796 / 385 / 333 / 258 ms "hitches" were that load's other stages (the bug note
  printed them with the old mission's clock); the 349 / 219 ms at T+0:00 the pipeline warm-up's frames,
  under the loading screen too.
- **FARM FIELDS** (asagiri): the land-use bake 1.2-1.5 s, the farm items 1.0-1.6 s.
- **Mid LODs**: `MeshLod.simplify` ~1.1 s of the swarm's build (corpse variants) and most of the player's
  model, every session's first load.
- **The front line**: asagiri's standing line 2.7-2.9 s, 1.0 s of it building 6 m wire runs beam by beam
  (millions of vertices), 0.5 s committing them.
- **The radio**: ~280 call clips loaded one blocking load at a time and every call assembled, 0.4-0.6 s
  of "cockpit and weapons".
- **The props** (zones): 2.3-2.9 s in one frame (the forests' tree list 0.3 s of it).
- **"cockpit and weapons" 6.1 s** (the session's first load): not reproduced. Windowed it measured 0.72-1.19 s
  in seven runs, including a fully cold user folder (no shader or pipeline cache: `APPDATA` pointed at a
  scratch folder) at NATIVE. Cold shaders cost 2.8-4.0 s of "frames waited" and ~1.7 s of warm-up frames, all
  under the loading screen, but not this stage. A GPU readback (`surface_get_arrays`) measured 0.4 ms, so
  that isn't it either. Most likely CPU contention from the helpers' runs on the same PC: the second load
  in the report was 0.79 s. LOAD DETAIL now names each part (audio, weapons, fp arms, weather, cockpit,
  speed fx, radio...), so the next report will show which one it is.

**What changed** (nothing seen or heard changes; co-op worlds identical: every cached build is the exact output):
1. **BuildCache** (scripts/build_cache.gd): user://build_cache/<kind>_<key>.bin.
   - Contents: var_to_bytes of a Dictionary of packed arrays, zstd-compressed.
   - Header: magic, format, the key, length and md5.
   - Written to a temporary file and renamed.
   - The key is a SHA-256 over every input the builder reads (terrain arrays, landmark raster/roads/rivers/
     routes/front, the props' boxes, the farm land use, FrontBand, the zone data and knobs), plus the
     builder's `CODE` constant, the game and engine versions, and the md5 of every script the build runs
     through. An export uses its build tag instead.
   - Corrupt, short, wrong-format or wrong-key entries are a miss: deleted and rebuilt.
   - Capped at 384 MB, oldest first.
   - Tests: the run's own test folder (gone with it). `--build-cache=<name>`: a shared test folder (the
     cold / warm benches). `--build-cache=off`: none.
   - `--build-cache-verify`: every hit is rebuilt fresh and compared byte for byte.
   - Kinds cached: ground_detail (20.6 MB corridor, 4.3-4.9 MB zones), farm_items (0.3-1.9 MB),
     farm_land (0.1 MB), zone_trees (3.1-3.6 MB), mesh_lod (one entry, 0.1 MB).
2. **GROUND DETAIL and FARM ITEMS on WorkerThreadPool** from right after "the land".
   - Their stage takes the result and only makes the nodes. Each MultiMesh's buffer is set whole, and the
     smash index is a packed CSR (SmashHash.set_all / load_frozen).
   - FrontBand / FarmLand.ensure are no-ops on a worker. Main waits drawing frames, the link serviced.
3. **MeshLod.simplify's results** in the build cache, written back on a worker after each load.
4. **The front line's wire**: one MultiMesh instance per run of a per-length wire mesh (same coils and
   posts), not millions of vertices. Hedgehogs moved into place from one template.
5. **The radio**: clips Prefetch'd, calls assembled ~0.7 ms a frame after the load.
6. **The loading screen keeps drawing**:
   - `LoadingScreen.breathe()` between a stage's slow parts (a frame if the last was 120 ms+ ago).
   - The props build in five parts (`Props.staged`).
   - Load-time frames are "(loading)" in bug notes (EventLog -2).
   - `main._build_link` serviced the link only when `is_node_ready()` was false, which is never inside
     _ready. Now it does.
7. **Shader warm-up**: already complete for these scenes. Godot 4.7's ubershaders compile specialisations in
   the background, and scripts/warmup.gd draws every combination in the first frames under the loading screen.
   `--pipelog`, windowed, gun_range_beta for a minute, before and after: the warm-up frames compile 72 draw
   pipelines (plus 168 background specialisations), then one canvas pipeline at 0.6 s, and nothing else. No
   first-use stall in the first minute. The new wire MultiMesh is in the tree at the warm-up, so it's swept.
8. **The trenches** (after the captain's wing's wider line came in: its defences 2.8-3.0 s): DefenceMeshes.trench
   cached per run by its points, front, style and the defences' RNG seed + state; a hit appends the same vertices
   and sets the RNG's state to what the run left, so every later draw is the same (verified, vertices, normals,
   colours and state). One entry per ground and line-up (13 MB for the captain's three lines). Defences 2.8-3.0 s
   -> 1.7 s cold -> 0.6-0.8 s cached.
9. **Deferred far detail**: not needed. A cached GROUND DETAIL stage is 0.18-0.4 s in all, its nodes 11-121 ms.

**Measurements.**
- **Headless** (`--hitchlog`): before = b61a2895, after = this branch, run alternately scene by scene on a
  busy shared PC (9-14 other Godot runs, CPU ~70-75%). Absolute times are high and frame spikes are machine
  noise; compare within a row.
- **Columns:** after cold = a fresh build cache (and session); after cached = the next run with the same cache.

| scene | load before | after, cold cache | after, cached | worst frames after control, ms (before / cold / cached) |
|---|---|---|---|---|
| debug laser_death (corridor) | 13.1 s | 8.9 s | 2.7 s | <25 / <25 / <25 |
| debug gun_range_beta (corridor) | 11.4 s | 7.2 s | 2.9 s | 72 / 116 / 86 (random sections: the PC) |
| LASERJAGD kitayama, seed 101 | 15.3 s | 10.8 s | 8.2 s | 84 / 30 / 89 |
| SEARCH AND DESTROY asagiri, seed 173 | 22.9 s | 16.0 s | 10.0 s | 131 / 82 / 117 |
| story_02 THE MINAMIDA LINE | 26.5 s | 10.2 s | 5.9 s | 168 / 68 / 72 |
| THE CAPTAIN'S WING C, seed 616 (before = master with its 2,023-soldier line) | 10.5-11.4 s | 7.5 s | 4.4-6.4 s | <25 in all |

- **Earlier, on a quieter PC** (same flags; cached): laser_death 8.9 -> 2.2 s, gun_range 9.0 -> 2.0 s,
  LASERJAGD 11.6 -> 5.8 s, SEARCH AND DESTROY 14.3 -> 6.8 s. No frame over 25 ms after control in any of
  them, before or after (the headless story/sortie first minute is light).
- **Windowed** (gun_range_beta, 1920x1080, `--loadscreen --hitchlog --pipelog`, brawl autopilot, 60 s):
  - load 9.5-10.1 s -> 5.7 s with a cold cache -> 4.4 s cached (GROUND DETAIL stage 4.3-4.9 s -> 0.33-0.38 s);
  - first minute after control without `--prof`: before worst 47 ms, 2 frames over 25 ms; after worst 39 ms,
    2 frames over 25 ms; 0 over 50 ms in both (both physics ticks of the fight, not loading);
  - with `--prof`, both before and after show a ~90 ms process pass every 2 s: --prof's own report prints
    (the Developer's play has none: his report's last 10 s had a 19.9 ms worst frame);
  - GROUND DETAIL's buffer layout checked against the renderer (`--build-cache-verify` windowed: PASS).

**QA** (`python tools/qa_sweep.py --jobs 3 --groups story,sortie,debug,mp`, merged with master): **290 / 291 OK, 0
script errors** (134 min). The one FAIL, misconduct_ff_incidental's "friendly-fire warning lifted" line, fails the
same way on master. After the next master merge: 13 jobs re-run (story_02, captain's wing C/D, S&D asagiri,
LASERJAGD, the debug scenes, the cache jobs, mp_sortie_together, mp_test), all OK. New jobs cache_twice_corridor /
_kitayama / _asagiri load a mission twice (`--reload-at=3 --build-cache-test --build-cache-verify`): the second
load must hit every cached build (BUILDCACHE SECOND LOAD PASS) and every hit must match a fresh build.

**Left** (each still one frame of the loading screen, cached): the zone's trees in Props.zone_trees (~1.1 s:
120k breakables registered with their colliders), the landmarks (0.75-0.9 s), the wing's
models (0.5 s for three).

## Perf audit 2026-10-20/21: the LASERJAGD spikes, then the whole game (GPU readbacks on the main thread)

**Why.** The Developer's report (LASERJAGD grade C, kitayama, RTX 4090, 2560x1440 NATIVE, vsync): a 1% low of
41-46 fps and hitches of 50-124 ms (T+2:02, a cluster of five at T+2:19-2:20, T+2:53, T+4:15).

**Setup.**
- RTX 4090, i5-12400. Nothing else heavy ran during the measuring runs; each run was checked for other
  Godot/ffmpeg processes first.
- "Before" is master 15fbfe8a, a copy in the scratchpad with PERF's new fields only. "After" is this branch.
- **Windowed:** the non-console exe, `--audio-driver Dummy --position 1900,600`, `--hitchlog --invuln`.
  - LASERJAGD C seed 909 was run as the Developer plays: vsync on, the default window, 420 s.
  - Everything else was run uncapped: `--vsync=off --resolution 1920x1080`, 90-300 s, at the default SHARP
    quality.
- **stdout went to NUL, and the log came through `--log-file`.** That matches normal play: no flush to a file
  after each print. See finding 6.
- **New measuring:**
  - `PERF` now also gives the 0.1% low and the frames over 33 and 50 ms.
  - `PROF` lines carry objects and static/video memory, so a leak shows over a mission.
  - `--hitchlog` adds a `NOTE ... RADIO COLD <path>` line for any take, call clip or voice bank read from disk
    mid-mission.
  - `--hitchlog` / `--cpuprof` now print their summary when a mission ends without `--quit`: a death, or the
    debrief.

**Findings (the spikes, by cause; all fixed):**
1. **GPU readbacks on the main thread: the LASERJAGD spikes.**
   - Reading anything the renderer holds only on the GPU makes Godot wait for every frame in flight. That costs
     20-33 ms in a running mission and almost nothing under a loading screen.
   - This covers MultiMesh `get_instance_*`, the first per-instance set on a MultiMesh whose buffer was set
     whole, `Mesh.surface_get_arrays` and `Texture2D.get_image`.
   - A micro test showed it directly: the first `get_instance_custom_data` on a buffer-set MultiMesh took 33 ms,
     the second 0.01 ms. A physics-interpolated MultiMeshInstance3D first put on such a MultiMesh also took
     33 ms.
   - Four places did it mid-mission:
     - **GROUND DETAIL's smash** (`gdsmash` 25-30 ms, 7-9 times a sortie through the war-torn band). Since
       2026-10-19 each MultiMesh's buffer is set whole (the build cache), and `_smash` read the item's custom
       data back. It now reads it from the packed buffer it was built from (737a7a4a).
     - **The AL rounds' chaff clouds** (`mission` 28-30 ms at the barrage). The mist's draw nodes were made on
       the first cloud, on the buffer-set specks MultiMesh. The pool is now made at the load (9e387152).
     - **A wingmate's first sword draw** (`wingmen` 29-34 ms). `MechV3.fist_mesh` read the fist GLB's surfaces
       back for every new palette. The GLB is now read once, and each machine's fists are made with its build
       (4638a0cd). These are most likely the Developer's T+2:19 cluster: three wingmates drawing blades at the
       nest.
     - **The radio faces** (13-32 ms in the first second, and 16-17 ms twice at each other-flight pilot's first
       line). `PilotPortrait` read its SubViewport back with `get_image()`. It now uses
       `RenderingDevice.texture_get_data_async`, with the old read kept for the Compatibility renderer
       (f7b1047b). Portraits checked by eye.
2. **First-use builds mid-mission** (CPU work and new pipelines on the event's frame):
   - **Prologue II's paint exercise:** 29-218 ms at `paint_land`. The splats are now built with the range at
     the load, and their material is in the warm-up (db3a5ca6). The setup now costs 0.6 ms and compiles
     nothing.
   - **A self-destruct:** 21-23 ms. `TsfDebris` made its pools on the first blast (11.7 ms) and compiled a
     pipeline. They are now made at the first frame, under the warm-up (65bb7f1a), and the blast takes 7.6 ms.
   - **The supply convoy's reloading frame:** 26-33 ms when the convoy came in (`resupply` 25.6 ms and 4
     pipelines). Its meshes are now made at setup, its materials are in the warm-up (ed81db48), and the deploy
     takes 0.9 ms.
3. **The radio faces' layers** were read from disk on the spot (5-13 ms a face). The HUD now loads them in the
   background before it makes the faces (08ddd6bf).
4. **A story sortie's own cast lines** (the strike lead, the line, the FDC, the cut-off platoon) were left out of
   Radio's preload. Each was read from disk as it went on air: 0.6-1.9 ms a line on this SSD, more on a slow
   drive. `Radio.preload_story` now loads every line the story data names, and their other takes, at setup
   (f1da63a1). LASERJAGD C: 50 lines named, 12 takes added.
5. **Not causes:**
   - **The GPU.** At NATIVE 2560x1440 MSAA 4x, LASERJAGD's world view takes 1.2 ms (246 fps uncapped, no frame
     over 17.5 ms). The Developer's drops were CPU stalls.
   - **Average CPU.** It is 3-5 ms a frame in every sortie.
6. **"23.7% of frames over 17.5 ms" was not stutter.** The capture that reported it had stdout redirected to a
   file, plus `--prof`'s report prints every 2 s. In a debug build each print then costs ~2 ms (finding 3 of the
   2026-10-18 audit). Those runs showed `swarm`, `story._march_tick` and `ss` "spikes" exactly every 2 s.
   - With stdout going nowhere, LASERJAGD at vsync has 9-10% of frames over 17.5 ms both before and after. That
     is the windowed compositor's frame pacing: the CPU frame is ~4 ms.
   - Uncapped, there are 0 frames over 17.5 ms in every sortie after the fixes.
   - Piping through MSYS `cat` was worse still (10-40 ms print stalls), so measure with `--log-file` and stdout
     to NUL.

**Measurements** (before -> after; LASERJAGD at vsync, the rest uncapped 1920x1080; "worst section" is the
costliest section in one frame after 3 s):

| scenario | 1% low (fps) | 0.1% low | worst frame (ms) | >25 / >33 / >50 ms | load (s) | GPU world (ms) | draws | worst section after 3 s (ms) |
|---|---|---|---|---|---|---|---|---|
| LASERJAGD C (vsync, 420 s) | 47.2 -> 49.2 | 31.8 -> 44.1 | 46.3 -> 28.7 | 11/10/0 -> 2/0/0 | 9.7 -> 9.4 | 4.19 / 4.17 | 500 | gdsmash 28.9, mission 27.5 -> engine_audio 7.3, footfalls 5.7 |
| LASERJAGD B kitayama + other flight | 71.9 -> 71.5 | 52.9 -> 56.8 | 37.3 -> 22.9 | 8/1/0 -> 0/0/0 | 10.8 -> 10.6 | 1.15 / 1.19 | 568 | hud_draw_static 17.2 (faces) -> swarm 13.0 (once) |
| CAPTAIN'S WING C | 117.4 -> 116.7 | 94.0 -> 89.2 | 15.8 -> 14.6 | 0/0/0 -> 0/0/0 | 10.7 -> 10.7 | 0.85 / 0.85 | 450 | defences 6.9 -> footfalls 6.9 |
| CAPTAIN'S WING zoom promote | 106.7 -> 107.2 | 85.7 -> 85.0 | 39.2 -> 33.4 | 1/1/0 -> 1/1/0 | 10.5 -> 10.4 | 0.91 / 0.95 | 510 | (one render-side frame: left, 5) |
| SEARCH AND DESTROY kitayama | 129.2 -> 132.7 | 106.6 -> 104.3 | 13.0 -> 13.2 | 0/0/0 -> 0/0/0 | 9.0 -> 9.0 | 0.67 / 0.69 | 421 | engine_audio 6.0 -> 6.8 |
| SEARCH AND DESTROY coast | 113.1 -> 115.3 | 82.3 -> 89.0 | 71.9 -> 16.0 | 2/2/1 -> 0/0/0 | 8.9 -> 8.9 | 0.76 / 0.74 | 415 | mission 34.3 (the debrief: left, 3) -> engine_audio 6.4 |
| SEARCH AND DESTROY asagiri | 107.4 -> 114.5 | 88.6 -> 92.8 | 15.1 -> 14.4 | 0/0/0 -> 0/0/0 | 11.6 -> 11.6 | 0.78 / 0.79 | 458 | engine_audio 7.2 -> 6.8 |
| REFUGEE | 136.9 -> 135.5 | 111.0 -> 111.9 | 12.4 -> 12.5 | 0/0/0 -> 0/0/0 | 9.8 -> 10.3 | 0.69 / 0.77 | 465 | mission 6.6 -> engine_audio 6.3 |
| PROLOGUE I | 146.6 -> 145.1 | 121.8 -> 116.0 | 11.9 -> 13.6 | 0/0/0 -> 0/0/0 | 8.0 -> 8.2 | 0.72 / 0.74 | 405 | engine_audio 6.3 -> 6.6 |
| PROLOGUE II (240 s) | 138.6 -> 141.9 | 111.0 -> 112.8 | 27.5 -> 12.1 | 1/0/0 -> 0/0/0 | 8.3 -> 8.3 | 0.76 / 0.75 | 444 | cue.paint 21.4 -> engine_audio 6.3 |
| PROLOGUE II from leg3 (the paint setup) | 135.8 -> 145.6 | 101.4 -> 118.2 | 28.7 -> 11.2 | 1/0/0 -> 0/0/0 | 8.5 -> 8.4 | 0.77 / 0.77 | 450 | cue.paint 22.2 -> engine_audio 5.9 |
| FIREFLIES (story_01) | 134.3 -> 131.3 | 112.4 -> 109.6 | 12.7 -> 11.8 | 0/0/0 -> 0/0/0 | 8.3 -> 8.7 | 0.73 / 0.75 | 414 | engine_audio 6.5 -> 6.5 |
| THE MINAMIDA LINE (story_02) | 126.9 -> 130.7 | 103.1 -> 108.2 | 12.1 -> 11.8 | 0/0/0 -> 0/0/0 | 9.6 -> 9.5 | 0.76 / 0.78 | 489 | engine_audio 6.2 -> 6.5 |
| lj_bombing_run (the payoff) | 137.6 -> 135.8 | 115.0 -> 107.9 | 11.4 -> 12.4 | 0/0/0 -> 0/0/0 | 10.1 -> 10.0 | 0.79 / 0.80 | 512 | engine_audio 5.7 -> 6.5 |
| lj_line_engaged (the line under attack) | 99.9 -> 103.4 | 79.9 -> 85.3 | 16.0 -> 14.0 | 0/0/0 -> 0/0/0 | 10.0 -> 9.9 | 0.93 / 0.92 | 536 | footfalls 6.5 -> 6.3 |
| wing_brawl | 187.8 -> 186.3 | 154.0 -> 150.7 | 10.3 -> 8.8 | 0/0/0 -> 0/0/0 | 7.0 -> 6.8 | 0.59 / 0.58 | 308 | - -> wingmen 3.0 |
| destroyer_stampede | 200.0 -> 200.9 | 165.3 -> 168.0 | 7.4 -> 7.7 | 0/0/0 -> 0/0/0 | 5.5 -> 5.5 | 0.62 / 0.61 | 280 | footfalls 4.2 -> 5.3 |
| bld_port (building smash) | 259.1 -> 272.4 | 204.4 -> 219.1 | 6.8 -> 5.7 | 0/0/0 -> 0/0/0 | 7.3 -> 7.4 | 0.45 / 0.46 | 284 | - |
| grappler_pack | 210.2 -> 207.7 | 147.4 -> 149.4 | 10.4 -> 10.2 | 0/0/0 -> 0/0/0 | 5.4 -> 5.3 | 0.58 / 0.58 | 307 | footfalls 6.6 -> 6.3 |
| ff_depot | 76.3 -> 74.4 | 65.6 -> 61.4 | 18.0 -> 19.7 | 0/0/0 -> 0/0/0 | 8.6 -> 8.4 | 1.26 / 1.25 | 491 | footfalls 6.4 -> swarm 5.9 |
| ff_laststand | 113.5 -> 113.6 | 97.0 -> 97.0 | 12.9 -> 11.8 | 0/0/0 -> 0/0/0 | 8.4 -> 8.4 | 0.87 / 0.86 | 483 | footfalls 5.5 -> 5.1 |

- **The events, one scene each** (after; `--pipelog`; 26 debug scenes: deaths, breaches, clingers, the CQB,
  the Fort-class, the bombers shot down, the convoy, the bridge...):
  - Nothing over 30 ms after the first 2 s.
  - `wing_sd_latched`: 20.9 -> 7.6 ms. `lj_resupply_convoy`: 32.5 -> 9 ms.
  - Left are a few 25-29 ms render-side frames with no pipeline compiled: `wing_eaten` 21.9 s, `heavy_laser`
    7.2 s. There are also small background pipeline specialisations (2-8) at a breach and a downed crew.
- **NATIVE** (2560x1440 MSAA 4x, LASERJAGD C, 240 s uncapped):
  - 246 fps mean, a 1% low of 104, 0 frames over 17.5 ms;
  - GPU world 1.22 ms, 512 draws;
  - video memory 1.39 GB, against 0.73-0.86 GB at SHARP.
- **The lobby** (`lounge.tscn -- --prof`, the lounge_prof walk, before / after the same):
  - The hub idle/walk run at 858-872 fps, a p95 of 3.2-3.3 ms and 134-142 draws. The rooms run at
    854-1507 fps.
  - Switching through a door costs 2-18 ms.
  - **The tool's own jump** from the quarters straight to the hangar costs 282-284 ms, then a 122-123 ms frame,
    before and after. The hangar isn't a door away from the quarters, so it was released and is rebuilt from
    disk. Play only goes through doors.
  - Memory: static 574-576 MB, video 0.86-0.93 GB.
  - lounge_prof's own phases for the newer lobby map are skipped, because their points aren't on today's floor.
- **Co-op** (`tools/mp_test.sh`, host + 3 clients headless on this PC, LASERJAGD C, 150 s):
  - Each client receives 7.5-13 KB/s at app level (5.5-9 KB/s on the wire) and sends 2.5 KB/s. The peak was
    63 KB/s in one 2 s window of the swarm's catch-up.
  - The host sends 18-20 KB/s at app level in the fight and 20-32 KB/s on the wire for three clients.
  - The host's own sections are swarm 0.9-1.0 ms, net 0.15 ms and snapshot 0.13 ms a frame. The four games on
    one PC set its fps, so it isn't comparable.
  - Nothing networked changed. NET_PROTOCOL is unchanged.
- **Memory over a mission:** LASERJAGD S on kitayama, 403 s until the debrief.
  - Nodes went from 5892 to 6459 and objects from 16765 to 18180. Static memory went from 997 to 1016 MB and
    video memory from 766 to 805 MB.
  - The growth follows the fighting (corpses, fx pools) and is flat from 300 s on. There is no unbounded
    growth.
- **Load times** are unchanged: LASERJAGD 9.4-9.7 s. The new load-time work (the chaff pool, the fists, the
  frame's meshes, the debris pools) is a few ms.

**Left for decisions (ranked by player impact):**
1. **`engine_audio` 4-8.4 ms** in a barrage or right after a slow frame.
   - The cockpit synth's per-sample GDScript loop is the cause, mostly the thumps: each boom rings for up to
     3.5 s, and dozens overlap.
   - At 60 Hz it never drops a frame on its own. At high refresh it sets the 1% low.
   - Options:
     - cap the thumps ringing at once, dropping the quietest. The tails under fresh booms are inaudible, but
       it is a sound change.
     - pre-render the thumps as one-shot streams through a small player pool. Their pitch would come from a
       few pre-rendered frequencies instead of a random one.
2. **`footfalls` 4-7 ms every 0.2 s** with 300+ BETA active.
   - `_aggregate` walks every active creature in one frame.
   - It could be spread over the 0.2 s window into double-buffered sums. Nothing heard would change; it is about
     half a day of careful work.
3. **The debrief transition:** a 34-60 ms frame as the simulation stops (SEARCH AND DESTROY coast at 294-297 s,
   and the FIREFLIES end's `funeral.prep` 31.5 ms). It sits under the radio's fade, so it is low priority.
4. **The first-second costs:** the HUD's first static draw (14-19 ms, the glyph warm) and the first radio face
   (~9 ms). Both land in the intro, before PERF's window.
5. **One 30-39 ms render-side frame** in the captain's wing zoom-promote roll, around 200-220 s, in both runs.
   No pipeline compiles then and no section spikes; it is unattributed.
6. **Story sortie lines built in code** (the SL's group counts, the winddown) still read from disk the first
   time if the story data doesn't name them: 0.6 ms each.
7. **The hub's walk masks:** 17 `get_image()` readbacks at the lobby's load. Importing the masks as Image would
   remove them.

**QA** (merged with master, `--import` twice; `python tools/qa_sweep.py --jobs 4`, with the LASERJAGD, captain's
wing and S&D sorties, the story missions and prologues, mp_sortie_together, mp_test, radio_gating, and the
debug scenes touched: wing_sd_latched, lj_resupply_convoy/drop, lj_bombing_run, wing_brawl, grappler_pack,
sword_dual*):
- **77 / 77 OK, 0 script errors** (42 min).
- One engine ERROR in cw_real_D and lounge-hangar, headless only: "Attempting to initialize the wrong RID". This
  is the dummy renderer's texture owner racing a background load at the mission's `_ready`, the known headless
  issue noted in hub3d_room.gd.

### Follow-ups 2026-10-21 (the ranked list's 2-7; 1, the synth's thumps, waits on the Developer)

Same method as above: windowed, uncapped 1920x1080, the same seeds; before = the logs above.

1. **footfalls 4-6.6 ms (item 2).**
   - Timing showed `_aggregate` (the pass over the actives) costs 0.1 ms. Spreading it was tried, measured and
     dropped.
   - The spikes were `AudioStreamPlayer.play(from)`: the canopy rattle loop coming back in at a random point.
     An Ogg Vorbis seek decodes on the main thread. A micro test measured play(2.9 s) on the rattle at 6.8 ms,
     against 0.5 ms from 0, and 2.2-3.5 ms on the other Ogg loops; WAV costs 0.07 ms.
   - Fixed with `Sfx.loop_prime / loop_on / loop_off`: started once at its random point when made, then only
     paused and resumed, so the sound is the same (785efefe, a174a4d9). It covers footfalls' and the cockpit's
     rattle, the front's battle bed and its rifle crackle.

   | scene | footfalls worst | engine_audio worst | 1% low |
   |---|---|---|---|
   | lj_line_engaged | 6.5 -> 0.9 ms | 6.4 -> 1.7 ms | 99.9 -> 105.0 |
   | grappler_pack | 6.6 -> 0.3 ms | 1.9 -> 2.2 ms | 210.2 -> 224.7 |
   | destroyer_stampede | 4.2 -> 0.7 ms | 0.7 -> 0.7 ms | 200.0 -> 211.3 |
   | CAPTAIN'S WING C | 6.5 -> 0.6 ms | 3.6 -> 2.9 ms | 117.4 -> 113.1 |
   | ff_depot | 6.4 -> 1.9 ms | 2.3 -> 2.5 ms | 76.3 -> 80.2 |

   - Part of item 1's `engine_audio` was this rattle too: the cockpit's own, inside that section. The barrage
     thumps' remaining 4-8 ms stays with item 1.
2. **The end of a mission (item 3).**
   - The debrief's own frame is 11-14 ms: the hush 4 ms, the victory music 4 ms, the rewards 3 ms.
   - The 26-60 ms frames were the reward cards. Each cosmetic card built its pilot figure (a ChibiSprite: its
     viewport, model and first pipelines) as it popped in on the table.
   - The figures are now built once the fade to black is 85% done, drawn off-screen, then moved into their
     cards (c64dc49e). Test: SEARCH AND DESTROY kitayama, 330 s.
   - The pops now cost nothing. The one 50-60 ms build frame happens on the near-black screen.
3. **First-second costs (item 4).**
   - The HUD's first static draw was 14-19 ms: the laser box's glyph raster. The HUD now shapes that text at
     its `_ready`.
   - The first radio face was 9 ms: the recolour shader's compile. `PilotPortrait.warm` now compiles it at
     load (ba76953e).
   - CAPTAIN'S WING C now has no section over 3 ms in its first 3 s. Before, it had 14.3 ms at frame 8 and
     8.7 ms at 0.6 s.
4. **The 30-39 ms frame in the captain's wing zoom-promote roll (item 5) is not the game's work.**
   - PROF's worst-frame record for it shows render CPU 0.2 ms, GPU 0.2 ms and the world view 1.1 ms. The whole
     31.6 ms was "render+wait": presenting, with vsync off.
   - It fell at 201, 212 and 219 s in three runs, with no common event. The zoom inset showed at 122 s with no
     hitch, and no pipeline was compiled.
   - A 118 ms frame of the same kind (process 1.4 ms, physics 0, render+wait 2 ms, the rest outside the frame's
     passes) came once in an S&D run. These are OS/driver presentation stalls on this PC, not fixable in the
     game.
5. **Story lines built in code (item 6).** A story SORTIE now preloads its whole line family (`st_sj_`,
   `st_cw_`, `st_sd_`, `st_rf_`...), found from the mission's own data (e1db535c).
   - The captain's wing keeps its ambient chatter pool outside the story block, and S&D builds ids in code.
   - CAPTAIN'S WING C now has 96 more takes in memory, static memory 1048 -> 1055 MB, and no RADIO COLD in
     300 s. Before, it had 5.
6. **The hub's walk masks (item 7).** The 17 walk masks are imported as Images (`importer="image"`), so the
   lobby's load reads them without `get_image()` (54d7604e).
   - A mask still imported as a texture is read back as before.
   - lounge_prof (the hub, then the rooms and back) runs as before. A pull of this needs `--import` twice.

**QA** (`--import` twice; qa_sweep `--jobs 4`): 46 / 46 OK, 0 script errors, 0 engine errors (17 min). The jobs
were LASERJAGD C, kitayama, coast and the other flight; the captain's wing C, real and zoom promote; S&D
kitayama, coast and asagiri; prologues I-II; story_01/02; every lounge and lobby test, lobby_net included;
radio_gating, mp_sortie_together and mp_test; and the line, Destroyer, grappler and brawl debug scenes.

## The FPS benchmark, the perf guard and presets that scale the CPU (2026-10-21)

**The FPS / PERFORMANCE debug scenes** (SETTINGS > DEBUG SCENES, first category; `-- --debug-scene=<id>`; data in
data/debug_scenes.json, the flow in scripts/fps_bench.gd):

| preset | what's in it |
|---|---|
| `stress_full_battle` STRESS: FULL BATTLE | Asagiri's line at the Yuru-gawa bridges: 700 Tank, 500 Soldier, 40 Grappler-class and two Destroyer stampedes (96) rolling at the trenches, endless (`tide`: a spent herd is recycled with Swarm.story_revive and rolls in again, never grown), 12 Laser-class in a 300-strong rear mass burning the shells, the wing (3) and a second flight (4, slots 5-8), the zone's standing line and the army (8 MBT, 6 IFV, 6 howitzers, 4 SPG, 4 MLRS) on timed barrages. Invulnerable; free play, F10 for the results. |
| `stress_swarm` STRESS: SWARM | The corridor: 4,240 BETA (2,400 Tank, 1,600 Soldier, 160 Destroyer, 80 Grapplers) as rolling streams, endless. |
| `stress_town_fx` STRESS: TOWN + FX | Asagiri town from its south edge: herds through the streets, 8 howitzers and 4 MLRS shelling the town every 12 / 25 s (the houses coming down), the carpet (Bombing.start_carpet, repeatable with Bombing.reset) every 90 s. |
| `bench_flythrough` BENCHMARK: FLY-THROUGH (AUTO) | The full battle (`base`) with your machine on rails: NOE, 30 m over the ground, 65 m/s, a fixed route over the line and the herds, firing, 90 s; seed 1337. Compare runs. |

The flow: a warm-up lock (paused, can't be dismissed; Delete still works) of at least 5 s or until the mission's
pipeline warm-up has run (scripts/warmup.gd), the world view has been turned through a full circle, every background
audio load is in and the radio's calls are built, and no pipeline has compiled for 30 frames; then GO (the same
seed), a live panel (fps, frame ms, 1% low and worst so far; F11), and at the end (the route's 90 s, or F10) the
results: average fps, 1% / 0.1% lows, median / 99th / worst frame, frames over 25 / 33 / 50 ms, the CPU frame (the
process pass + physics ticks, timed by marker nodes) and its parts, GPU (window, world view), draws, primitives,
memory, the pipelines compiled during the run, the herds recycled, and the 8 worst frames by Hitch section (Hitch's
new per-frame tally, on only in these scenes). Saved to `<base>/benchmarks/bench_<date>_<scene>.txt` (the
player-debug folder's base) with BugNote.machine_info (the bug report's header). Tests: `--bench-test`
(the test folder, BENCHFILE lines, BENCH FLOW PASS, quit), `--bench-warm=`, `--bench-end=`, `--bench-duration=`,
`--bench-shots=DIR`.

**The windowed fly-through** (RTX 4090, i5-12400, 1920x1080 window, SHARP, `--vsync=off`, 90 s; one other
helper's Godot running): 139.9 fps mean, 1% low 64.1, 0.1% low 53.5, median 6.05 ms, 99th 14.24 ms, worst 21.3 ms,
0 frames over 25 ms; CPU frame 3.70 ms mean (process 1.74, physics 1.96), GPU world view 1.22 ms; 577 draws,
1.26M primitives; static memory 1034 -> 1043 MB, video 751 -> 756 MB. 316 pipelines compiled in the lock, 4 in the
run. The worst frames are all `swarm` (5.5-9.4 ms: the herds' simulation, the 1% low's cause).

**PERF GUARD** (tools/perf_guard.py; data/perf_baseline.json; qa_sweep group `perf`, run last and alone):
- Runs the fly-through and the full battle N times (QA: 2; by hand: 3) on their fixed seeds and a pinned preset
  (`--quality`, default SHARP: never the settings file's), headless `--fixed-fps 60` (one physics tick a frame,
  the same simulated seconds every run). It compares the MEDIAN against the baseline:
  CPU frame mean (+15% +0.3 ms), its 1% / 0.1% lows (+25% +1 / +8 ms), worst CPU frame after GO (+25% +8 ms),
  CPU frames over 25 / 33 ms (baseline + max(2, 50%)), load time (+20% +0.5 s), static memory peak (+10% +30 MB).
- `--windowed`: a muted window, uncapped, adding the frame-time lows and worst (the GPU's share); its own baseline key.
- It waits (`--wait`, 300 s) for other Godot / ffmpeg processes before each run; if they don't go it runs anyway
  and marks it NOISY; a noisy failure is retried once (another run, the median of all), then a NOISY FAIL (exit 2).
- First run in QA (2 runs, 3 other helpers busy): the fly-through passed every check; the full battle's 0.1% and worst
  CPU frame (23-35 ms against 15.5) failed on the old +2 / +5 ms slack: one PC hiccup in 2,700 frames. Hence +8 ms
  and the retry.
- The baseline is per machine (the CPU's name in it); elsewhere the comparison is skipped until rebaselined.
- `python tools/perf_guard.py --rebaseline` writes the new medians: deliberately, committed with the reason.

**Graphics presets that scale the CPU.** The audit of the knobs: every existing quality knob (RENDER RESOLUTION,
ANTI-ALIASING, SHADOWS, VIEW DISTANCE, MODEL DETAIL, SWARM ZOOM DETAIL, BUILDING DETAIL, GORE & DEBRIS, PARTICLES,
CROWD DENSITY, VEGETATION, COCKPIT SCREENS, SKY / WEATHER FX) scales GPU work, or CPU spawn counts (gore, particles,
dust, chaff, the carpet's blasts) and draw distances; none touched the CPU spent animating and sounding the fight.
New knob, in every preset: **EFFECTS & ANIMATION (CPU)** (LOW: LOW, RETRO / SHARP: STANDARD, NATIVE: HIGH):

| | LOW | STANDARD (as before) | HIGH |
|---|---|---|---|
| BETA close-up animation step (Swarm.anim_every) | 0.2 s | 0.1 s | 0.1 s |
| ...its reach (Swarm.anim_r: reaching, biting, idling) | 100 m | 160 m | 220 m |
| a herd mass's walk / stand pose step (Swarm.still_every) | 1.0 s | 0.5 s | 0.5 s |
| TSF animation LOD thresholds (MechModel.anim_px_k x ANIM_PX) | x1.6 | x1.0 | x0.8 |
| explosion voices at once (shells and the far front give way) | 10 | 16 | 16 |
| sfx round-robin voices | 14 | 24 | 24 |
| cockpit synth thumps ringing at once (the quietest dropped; the live synth only, --cockpit-synth=live: master's baked cockpit audio, CockpitBaked, plays them from its own pool) | 10 | no cap | no cap |

Presentation only: nothing simulated, networked or decided changes (Swarm's think LOD, separation, attention,
the AI's rates and every count stay as they are, so co-op stays identical). The audit's other candidates, left:
the simulation LODs (LOD_NEAR / LOD_FAR, the allies' THINK_HZ: they'd change AI decisions); ground detail and
grass (display knobs inside LOOK: a preset changing them would read EXPERIMENTAL); ground-detail density (zone
data: it places smashable items).

Measured (the fly-through, windowed 1920x1080 uncapped, 60 s each, interleaved; 1-3 other helpers' Godot runs on
the PC throughout, so read across a row's neighbours, not absolute):

| preset | fps | 1% low | 0.1% low | worst ms | CPU frame ms | CPU 1% ms | GPU world ms | video MB | static MB |
|---|---|---|---|---|---|---|---|---|---|
| LOW (x2) | 155 | 64 | 52 | 21-24 | 3.33 | 11.8 | 0.82 | 699 | 1042 |
| RETRO | 136 | 58 | 50 | 21.0 | 3.89 | 12.8 | 1.04 | 677 | 1043 |
| SHARP (x2) | 134 | 59 | 40 | 28-63 | 3.90 | 12.0 | 1.21 | 757-789 | 1043 |
| NATIVE | 134 | 55 | 42 | 26.0 | 3.96 | 13.1 | 1.30 | 821 | 1043 |
| LOW, 2 threads (affinity 0x3, x2) | 139 | 56 | 43 | 24-31 | 3.80 | 13.5 | 0.99 | 698 | 1042 |
| SHARP, 2 threads (x2) | 127 | 56 | 42 | 25-30 | 4.19 | 13.2 | 1.29 | 756 | 1043 |

(The first LOW run, with three other Godot runs at full tilt, measured 8.4 ms CPU and 73 fps: noise, re-run.)
LOW's CPU frame is ~15% under SHARP's (3.33 vs 3.90 ms; 3.80 vs 4.19 ms on two threads). On this PC every preset
holds well over 60 fps even on two threads, so "LOW holds 60 where HIGH doesn't" can't be shown here: the 1% low
(55-64 fps everywhere) is set by the swarm's simulation spikes (5-9 ms frames as herds break off), which no
preset may touch. The GPU side (render scale, MSAA, screens) is what separates the presets on a weaker GPU; on the
4090 the world view is 0.8-1.3 ms at every preset.

**The baseline committed** (headless, SHARP, 45 s after GO, median of 3; recorded NOISY: 1-3 other helpers'
Godot runs throughout, so rebaseline on a quiet PC when there is one): fly-through CPU frame 5.80 ms, 1% 15.6,
0.1% 28.5, worst 35.6 ms, load 9.3 s, static peak 1195 MB; full battle 3.91 ms, 1% 9.8, 0.1% 15.5, worst 15.6 ms,
load 9.6 s, 1193 MB. (Headless the fly-through costs more than windowed: its CPU frame includes the cockpit and
HUD work the headless dummy renderer doesn't skip, and no GPU wait hides it.)

**A fresh machine** (APPDATA pointed at an empty folder: no shader cache, no build cache, no settings; windowed
full battle, SHARP): the shaders compile under the loading screen (810 ms of frames waited) and 316 pipelines under
the warm-up lock, 4 in the run (the same 4 as with a warm cache), then 203 fps, 1% low 80, 0 frames over 25 ms.
The lock's cap was raised to 90 s (from 40) so a slow laptop's first run still compiles everything inside it.

**Calibrating for the Developer's laptop** (ASUS GL702VMK: i7-7700HQ 4C/8T, GTX 1060 mobile, 1080p; its single
thread ~55-65% of the i5-12400's). Simulated here with the game held to 8 logical CPUs (affinity 0xFF; the clock
can't be lowered, so the CPU times are scaled by 1 / 0.6), full battle, 60 s, uncapped:

| preset | CPU frame mean | CPU 99th | CPU worst 1% | GPU world (4090) | est. laptop CPU mean / worst 1% | est. laptop GPU world (x8-10) |
|---|---|---|---|---|---|---|
| LOW | 2.21 ms | 7.1 | 8.0 | 0.67 | 3.7 / 13.3 ms | 5-7 ms |
| RETRO | 2.37 | 7.3 | 8.3 | 0.84 | 4.0 / 13.8 | 7-8 |
| SHARP | 2.54 | 8.0 | 9.6 | 0.88 | 4.2 / 16.0 | 7-9 (+ MSAA 2x at 1280x720) |

So on the laptop LOW and RETRO should hold 60 fps even through the full battle's worst 1% (13-14 ms, under 16.7),
with the mean ~4x under budget; SHARP sits right at 60 in the worst 1% of the heaviest scene, and a normal sortie
(LASERJAGD: 3-5 ms CPU a frame here, perf audit 2026-10-20/21) is lighter still. The GPU column is a guess (a mobile
1060 is roughly an eighth to a tenth of a 4090); the laptop's own benchmark runs will say, and each results file
names its CPU and GPU (BugNote.machine_info).

## The cockpit synth baked (2026-10-21; the ranked list's item 1, approved by the Developer)

The per-sample GDScript synth in `scripts/cockpit_audio.gd` is now baked. `tools/bake_cockpit_audio.py` runs the
synth's own maths offline into `audio/cockpit_baked/` (56 WAVs, 22050 Hz mono, imported as PCM).
`scripts/cockpit_baked.gd` plays them through Godot's mixer. Per frame, GDScript only sets about 30 volumes and
pitches. The old synth stays behind `--cockpit-synth=live`. `--cockpit-synth=both` plays both at once on the
Cockpit and CockpitLive buses, for matched A/B recordings with `--mixrec`.

**What was baked:**
- **The noise bed.** One AudioStreamSynchronized of 25 six-second seamless loops, all filtered from one white
  sequence and played in sync, so they sum as coherently as the synth's layers did. The layers are white,
  brown, the wind's high-pass, the breath band, the one- and two-pole low-passes at 7 cut-offs, and the
  whistle's band-pass at 7 centres. The synth's per-sample filter sweeps became a per-frame crossfade between
  the two nearest cut-offs (within 0.1 dB of the true filter). Roar, wind, whistle and gusts, scrape, the slam,
  dead air, bombing rumble and breathing are all gains on this bed.
- **The thumps.** Their tones are one-shots: 6 thump pitches, 4 and 4 for the boom's two parts, the 57 mm
  and 120 mm, and the lub and dub. They play on a 24-voice pool (the live synth rang up to 22 at once in the
  fight), re-pitched to the random pitch. Thumps arriving in the same frame merge into one voice per kind.
- **The thumps' noise.** It rides the bed's white layer as their summed envelopes. The synth drew every
  thump's noise from the same white sample, so a pile of hits added up coherently and clipped. As separate
  voices they came out 3-4 dB quiet.
- **Loops and one-shots.** The laser alarms are loops (the warble crossfades exposed to blocked), as are the
  klaxon, the charge whine and the roar's hum (re-pitched per frame). The squelch, static burst and HAF tones
  are one-shots. The heartbeat is retriggered from bpm.
- **The clamp.** A clipper at 0 dBFS on the Cockpit bus stands in for the generator's clamp. A limiter came
  out 5 dB quiet on a slam.

**A/B** (`deliverables/cockpit_ab/<scene>_live.wav` / `_baked.wav`, `tools/cockpit_ab.py`). Both paths were
recorded in the same run, before their faders, lined up for the generator's lag:

| scene | LUFS live / baked | third-octave gap, mean | envelope corr. |
|---|---|---|---|
| LASERJAGD C at the nest, the wing firing (45 s) | -12.8 / -13.3 | 0.5 dB | 0.99 |
| NOE boosted (27 s) | -16.3 / -16.3 | 0.3 dB | 0.99 |
| laser: blocked warble, exposed, charge, strike, dead air (16 s) | -9.3 / -9.5 | 0.5 dB | 1.00 |
| on foot, heartbeat and breathing (22 s) | -23.1 / -23.1 | 0.6 dB | 0.50 (the beats' phase) |

- The baked sound comes out 150-270 ms sooner. The live generator ran up to a 4096-sample buffer ahead of the
  mixer.
- The random thump pitches and noise differ between the two paths, so single low bands under a lone boom
  differ by up to 3 dB.

**Cost** (windowed, `--audio-driver Dummy`, 60 s, `--hitchlog --cockpitprof`, the same presets and seeds):

| scene | engine_audio mean | p99.9 | worst | HITCHes over 3 ms |
|---|---|---|---|---|
| lj_nest grade C, live | 0.26-0.41 ms | 8.7-10.4 | 10.1-15.3 | 21-34 |
| lj_nest grade C, baked | 0.055 ms | 0.19 | 0.34 | 0 |
| lj_barrage, live | 0.20-0.31 ms | 1.9-3.3 | 2.5-4.2 | 0-7 |
| lj_barrage, baked | 0.057 ms | 0.17 | 0.26 | 0 |

- Two more fixes came out of the timing. The jet loops are now paused and resumed: an Ogg's `play()` from the
  top cost 1.1-1.4 ms when the jets relit. The slide loops and the kicks' takes now load up front.
- `--cockpitprof` prints the mean, percentiles, worst and slow frames by part. `engine_audio` now splits into
  `.loops`, `.state`, `.synth` and `.thumps` laps.
- The baked path draws no `randf()`: it has its own RandomNumberGenerator. The live synth's draws depended on
  the mixer's timing, so nothing reproducible depended on them.

**QA** (merged with master, `--import` twice; 32 jobs): all OK, 0 script errors. The jobs were
audit_wav_headers, audit_radio_audio, every dbg_lj_*, the laser, hard-landing, breach, board and self-destruct
debug scenes, cqb_draw, tacmap-key, retro_burn(_boost), foot_steps and mp_sortie_together. The only errors were
foot_steps' 2 headless-only engine errors (the known wrong-RID race and a null "mem"), both seen before in
untouched jobs.

## Docket: threading (parked 2026-10-21, after the benchmark / presets / perf guard and the cockpit audio bake)

Nearly all per-frame work runs on the main thread. That covers the GDScript game logic, plus render submission under Godot's default single-safe thread model. The other cores carry only the audio mixer, the Vulkan driver's own threads and the load-time workers (ground detail, farm items, mesh LOD).

The Developer's call: note these, run the benchmark work first.

1. **Multi-threaded renderer.** Set `rendering/driver/threads/thread_model` to multi-threaded. Measure it with the stress benchmark and a full QA sweep, and keep it only if it's faster and stable. Expected gain is about 1-2 ms a frame.
2. **Swarm update across cores.** Use `WorkerThreadPool.add_group_task` per herd, still in GDScript. It must stay deterministic for co-op, with no shared-state writes from workers. Do this only if weaker-PC benchmarks show the swarm is the bottleneck.
3. **C++ GDExtension swarm.** Port only the hottest functions, and only if low-end data still demands it after step 2.

## Status 2026-10-21: performance wrapped up, open notes

**Done this round**
- The GPU-readback hitch hunt and its follow-ups.
- The cockpit synth baked (`--cockpit-synth=live` keeps the old synth).
- The FPS / PERFORMANCE debug category: stress scenes plus the auto fly-through, writing results files.
- The perf guard (`tools/perf_guard.py`, QA group `perf`; baseline re-recorded on a quiet i5-12400 at 7fbac006).
- The EFFECTS & ANIMATION (CPU) knob in every graphics preset.
- Build 0.6.4-alpha exported for the laptop test (builds/NDIV_0.6.4-alpha_win64.zip).

**Open**
1. **The Developer's laptop benchmark** (i7-7700HQ, GTX 1060 mobile). Results are pending. Run order: LOW fly-through x2, RETRO, SHARP, then the full battle at LOW and RETRO. Retune LOW and RETRO from its `benchmarks/` files.
2. **The threading docket above**, decided by the laptop data:
   - the multi-threaded renderer experiment;
   - the swarm on worker threads;
   - C++ only if still needed.
3. **The remaining 1% lows (55-64 fps uncapped)** come from swarm simulation spikes (5.5-9.4 ms), which no preset may touch. These are the first target if the laptop struggles.
4. **The perf guard's tolerances** were not re-run after the 8 ms slack and retry. Watch the first few sweeps for false NOISY FAILs.

**The Developer's own fly-through, 2026-10-21 13:14** (i5-12400 + RTX 4090, 2560x1440, NATIVE preset, vsync on). File: `benchmarks/bench_2026-10-21_13-14-29_bench_flythrough.txt`.
- **Frame rate:** average 59.8 fps, but 1% low 38.4 and 0.1% low 31.4. 25 frames went over 25 ms and 2 over 33 ms.
- **CPU:** mean 8.92 ms, against 3.70 ms for the helper's run at SHARP 1080p. Physics ticks took 5.49 ms of that and the process pass 3.43 ms.
- **GPU:** the world view took 4.42 ms.
- **Worst frames:** wingmen 4-5, swarm 3-11, model ~3, weapons 2-3 and defences ~2 ms, all stacking in the same frames.

**Notes to follow up:**
5. **Physics ticks at 5.5 ms a frame.** That's more than all the game logic, and the earlier profiles didn't show it. Find out what runs in `_physics_process` on this route.
6. **Cost of NATIVE's settings** (EFFECTS & ANIMATION HIGH plus MODEL DETAIL FARTHEST). Compare against SHARP and LOW on the same route. If HIGH is what costs the 1% low, NATIVE should use STANDARD.
7. **Spikes stacking with vsync on.** Wingmen, swarm and model spikes stack, and any frame over 16.7 ms drops to 30 fps. Time-slice the wingmen and swarm peaks so they don't coincide.

(5-7 answered in "The laptop pass" below.)

## The laptop pass (2026-10-21): the catch-up spiral, the swarm's spikes, threads

**The laptop's benchmark** (`inbox/laptop_bench_2026-10-21/`, i7-7700HQ 4C/8T + GTX 1060 mobile, 1080p 75 Hz, build
0.6.4-alpha, the fly-through x5): LOW 41-42 fps, 1% low 14-14.5; RETRO 39 / 14; SHARP 37.8 / 13.7; NATIVE 33 / 13. CPU
frame 18-22 ms at every preset, of it physics ticks 15.7 ms a frame at ~1.46 ticks a frame (~10.7 ms a tick, 13-16 ms
in the heaviest stretch). The GPU only matters at NATIVE. The worst frames (72-84 ms) were 3 ticks run in one frame.

**Co-op is host-authoritative, not lockstep** (net.gd's header, Swarm.authority, RemotePilot): the host runs the BETA,
the AI wingmen, the army, the defences and the mission and sends snapshots and events; each pilot owns its own
machine's movement; clients puppet the rest (Swarm._puppet, Allies._puppet). Nothing simulated has to match bit for
bit across machines (two headless --fixed-fps runs of the same seed on one machine already differ: `--swarm-hash=<tick>`).
So host-side work may be reordered, cached or spread over ticks as long as what a pilot can see near them is the same.
Nothing on the wire changed in this pass (NET_PROTOCOL stays 64).

**A laptop on this PC** (every "laptop sim" number below): the game held to 4 cores / 8 threads (affinity 0xFF, the
laptop's 4C/8T) and `--cpu-scale=1.8` (scripts/frame_guard.gd: every physics tick and process pass stretched to 1.8x
its cost by spinning at its end), windowed 1280x720, vsync on, LOW. Calibrated against the laptop's own files: before
this pass it measured 47-49 fps, 1% low 16.6-19.0, CPU frame 15.8-16.7 ms, ~10.9 ms a tick (the laptop: 41 fps, 14.3,
18.3 ms, 10.7 ms): a little kinder than the laptop, so read the changes, not the absolutes.

### 1. The catch-up guard (scripts/frame_guard.gd)

main.gd already capped `Engine.max_physics_steps_per_frame` at 3. With 11-15 ms ticks that cap is the spiral: a slow
frame owes 2-3 ticks, running them makes the next frame 40+ ms, which owes 3 again. The laptop sim with a 200 ms stall
showed every frame at 3 ticks before and after it (game time at ~70%). FrameGuard times every physics tick (markers
first and last in the physics pass) and keeps a ~0.5 s mean: over SPIRAL_TICK_MS (7 ms) the cap is 2, else 3 (cheap
ticks: catching up costs little and keeps game time true, e.g. a GPU-bound frame). `--max-steps=N` pins it.
- `--spiral-test[=S]` stalls one frame 200 ms at S s and judges the frames after it: SPIRAL TEST PASS / FAIL (max ticks
  within the cap; the debt dropped, not paid back over the next frames; back to the usual ticks a frame; the heavy cap
  in force; not every frame at a cap of 3 before it). QA job `spiral_guard` (full battle, real time, `--cpu-scale=2.5`):
  PASS. With `--max-steps=3` it FAILs ("paid back over 2 more frames"); `--max-steps=8` shows the spiral (8, 4, 2 ticks).
- Laptop sim, 60 s, cap 3 against the guard (with the stall): 46.0 -> 47.1 fps, 1% low 14.4 -> 18.7, 99th frame
  57 -> 44 ms, frames over 50 ms 68 -> 4.
- (The engine's own work between two ticks of one frame, the physics server and the interpolation pump: ~0.2 ms here.)

### 2. The multi-threaded renderer: rejected

`--render-thread separate` (= thread_model 2) on Godot 4.7.2 floods `buffer_update can only be called from the render
thread`, about one per physics tick (52,961 in a 60 s run): the physics-interpolated MultiMeshes (the BETA, the army,
the defences, the fx pools) are pumped from the main thread. The laptop sim ran the fly-through at 6.6 fps (49.6 with
the default thread model in the same setup; 4.3 with the bench's render timing on, which also syncs every frame). Not
kept: project.godot is unchanged. Revisit only with an engine whose MultiMesh interpolation is render-thread safe.
`--bench-no-rs` (fps_bench.gd) skips the bench's render timing and counters for such A/B runs.
(2026-10-23: made to work, see "The multi-threaded renderer, second try" at the end: the cause was Godot running
MultiMesh interpolation off the render thread. Now the RENDER THREAD setting.)

### 3. The swarm on worker threads (two phases), and what the swarm's spike really was

The `--cpuprof` sub-sections (`swarm.*`, `wing.*`, `weap.*`: Hitch.ts / lap_s / lap2, only with --cpuprof or
--hitchsub, so a plain benchmark doesn't pay for them) split the swarm's 0.2 s spike: `_activate_destroyers` was 60%
of it (every Destroyer-class in a mass near the line searched every target object and every one of the line's points:
2.8 ms a pass, worst 4.7 ms on the i5), then the dormant wake (every dormant individual against ~30 targets: worst
2.9 ms) and letting the far ones go (worst 2.7 ms). The formations' own scan was only ~0.3 ms a pass.
- **Two phases**: the formation scans (`_act_scan`: which chunks and creatures a pilot's circle reaches; `_dact_scan`:
  which Destroyer-class break off, with their vanguard goals) run as `WorkerThreadPool.add_group_task`, one formation
  per task, reading the world and the targets packed on the main thread (`_act_tg`, `_dg_pil`, `_dg_all`) and writing
  only their own formation's result (b["_act"], b["_dact"]). The main thread then applies them formation by formation,
  in order, with the same MAX_ACTIVE and MAX_ACTIVE + D_ACTIVE_EXTRA cuts as the serial loop. Neither phase draws a
  random number, so no per-herd RNG was needed and nothing depends on the threads' timing. `--swarm-threads=0` runs
  them on the main thread (A/B).
- **`--swarm-thread-verify`**: every threaded pass is redone on the main thread, the Destroyer-class scan with the old
  code (`_d_goal_ref`: every target object, every line point), and compared. SWARM THREAD VERIFY PASS: 554 passes,
  2,493 formation scans, 0 different.
- **The vanguard goal** (`_d_goal`) reads the packed pilots and the line's points through a 1.4 km grid, visiting the
  candidates in the line's order (the same goal, ties included): act.destroyers 0.213 -> 0.036 ms a tick, worst
  4.7 -> 0.8 ms.
- **The dormant wake** checks only the targets in the 3x3 704 m cells round each (which target wakes it never mattered,
  only whether one does): worst 2.9 -> 1.3 ms. **Letting go**: at most 48 a pass (FORGET_MAX; the rest 0.2 s later,
  all 440 m+ from every pilot): worst 2.7 -> 1.3 ms.
- **Three phases**: the break-offs, the dormant wake and letting go now run 4 ticks apart (ACT_PHASE), each still once
  every 0.2 s: the pass's worst tick 3.3 -> 2.0 ms.
- What threads bought by themselves: little. The costs were the searches above; the individuals' step (`swarm.step`,
  ~0.3 ms a tick) writes MultiMeshes, the grid and hits on pilots, and was not split into a pure phase here. The
  threaded scans stay (verified, deterministic).

### 4. The Developer's desktop at NATIVE (2560x1440, vsync on)

Reproduced here: 59.8 fps, 1% low 38.8, CPU frame 8.2 ms (physics 6.0 a frame at one tick a frame, process 2.2), GPU
world 3.4 ms. The "physics 5.5 ms against SHARP's 2.0" was per frame, not per tick: at 140 fps uncapped there are
0.43 ticks a frame (4.6 ms a tick), at 60 fps vsync one (5.5-6 ms). Headless, NATIVE and SHARP cost the same a tick
(5.14 / 5.13 ms). At 1440p NATIVE costs ~0.65 ms a frame more CPU than SHARP (process 2.20 against 1.93; the TSF
animation, `model`, 0.64 against 0.46). EFFECTS & ANIMATION HIGH -> STANDARD at NATIVE saves ~0.1 ms (model 0.64 ->
0.52; 1% low 38.8 -> 40.1, noise level). **Preset decision for the Developer: changing NATIVE's HIGH isn't worth it**;
the 38 fps 1% low is ticks spiking past ~14 ms (frames missing the 16.7 ms vsync), not the preset.

### Before / after (the same runs: 90 s fly-through, seed 1337; "before" = master's swarm, wingman and weapons with the cap at 3)

| run | fps | 1% low | 0.1% low | CPU frame (process / physics) | CPU worst 1% | frames > 25 / 33 / 50 ms |
|---|---|---|---|---|---|---|
| laptop sim LOW, before (x2) | 47.0 / 49.3 | 16.6 / 19.0 | 13.6 / 15.7 | 16.7 / 15.8 ms | 53.9 / 47.4 ms | 1120/372/84, 1060/250/26 |
| laptop sim LOW, after (x2) | 53.4 / 52.7 | 24.2 / 24.1 | 19.7 / 20.6 | 14.1 / 14.3 ms | 36.6 / 36.6 ms | 584/259/1, 631/248/1 |
| laptop sim RETRO, before | 43.2 | 15.6 | 12.5 | 18.4 ms | 58.0 ms | 1416/445/101 |
| laptop sim RETRO, after | 50.4 | 24.0 | 20.6 | 15.1 ms | 36.9 ms | 832/333/1 |
| desktop NATIVE 1440p vsync, before | 59.9 | 38.2 | 32.4 | 8.0 ms (2.2 / 5.8) | 18.0 ms | 36/0/0 |
| desktop NATIVE 1440p vsync, after | 59.9 | 43.9 | 34.4 | 7.9 ms (2.1 / 5.7) | 15.0 ms | 8/0/0 |
| headless --fixed-fps LOW 4C/8T, before | 138 | 62.8 | 47.7 | 6.37 ms (1.50 / 4.88 a tick) | 14.9 ms | 1/0/0 |
| headless --fixed-fps LOW 4C/8T, after | 139 | 70.6 | 50.1 | 6.34 ms (1.49 / 4.85 a tick) | 13.0 ms | 1/0/0 |

Per tick (headless, ms, mean / worst): swarm 0.87 / 11.2 -> 0.69 / 4.4; weapons 0.75 / 11.4 -> 0.74 / 3.7; wingmen
1.29 / 3.8 -> 1.56 / 4.6 (untouched; the fight differs run to run); defences 0.36 / 3.1 -> 0.32 / 5.4; allies 0.26 ->
0.26. The mean tick barely moved: the pass took out the spikes (the lows and the frames over 50 ms), not the steady
cost. That is spread thin and all of it AI or hits near the players: wingmen ~0.13 ms each x 12 AI TSFs, tracers 0.4,
each TSF's node-tree transform ~25 us.

**The laptop, estimated** (the sim ran ~15% kinder than the laptop before the pass): the full-battle fly-through at
LOW ~45 fps average, 1% low ~19-20 (from 14), frames over 50 ms from ~170 to a handful, no catch-up spiral; RETRO about
the same. Still not 60 in the full battle: a tick there is still ~10 ms on the laptop. Build 0.6.5-alpha for the re-run.

**QA** (merged with master twice, `--import` twice each): story, sortie and mp groups (128 jobs), the bench_ jobs,
spiral_guard, radio_gating, romance-follow after the second merge: all OK bar two. misconduct_ff_incidental FAILs as it
did on 2026-10-19 (the incidental strays never reach a warning, so "lifted" is never printed); sd_force_end_rtb timed
out once (the autopilot out of ammo, the last group 360 m off) and passed on the re-run. The mp run found a client bug
(not from this pass): a puppet's air velocity and _anim_step's level shared the key c["alv"], ~1,000-4,400
"Nonexistent 'int' constructor" script errors a client sortie (mp_sortie_snd, mp_sortie_otherwing); the air velocity
is c["avl"] now and both jobs pass clean.
**Perf guard**: NOISY FAIL (10-25 other Godot processes from other helpers throughout: the fly-through's CPU mean 8.6 ms
and load 11.2 s against 6.37 / 8.6 s, the full battle within limits). On the quiet runs above the same build measured
6.34 ms against master's 6.37 (headless, the same settings). Not rebaselined: rebaseline on a quiet PC.

**Not done / next**: 30 Hz for the heavy subsystems (allies, defences, far AI): their rounds and tracers are drawn near
the players, so a half-rate update would show as stepping without per-subsystem interpolation. The swarm's individual
step as a pure phase (threads). The wingmen's per-tick model and transform work for TSFs far from every camera.

## Laptop re-run with 0.6.5 (2026-10-22, the Developer's i7-7700HQ / GTX 1060, NATIVE, fly-through 90 s)

| | 0.6.4 (2026-10-21) | 0.6.5 |
|---|---|---|
| Average | 33.2 fps | 39.7 fps |
| 1% / 0.1% low | 13.2 / 12.2 fps | 20.0 / 18.1 fps |
| Worst frame | 83.6 ms | 56.2 ms |
| Frames over 33 / 50 ms | 950 / 256 | 688 / 13 |
| CPU frame mean / 99th | 21.9 / 62.7 ms | 16.9 / 39.8 ms |
| Physics ticks mean | 18.8 ms | 13.9 ms |
| GPU world view | 18.4 ms | 18.1 ms |

The catch-up spiral is gone (over-50 ms frames 256 -> 13). On NATIVE the laptop is now limited by both: the CPU at ~17 ms and the GPU at ~18 ms (1080p, MSAA 4x). The worst frames are still the T+24-30 s battle cluster: swarm 8-15 ms, wingmen 6-11 ms, defences 4-9 ms. Next levers: host-side sim LOD for far units (swarm/defences), a cheaper wingman think tick; for laptop players, SHARP or RETRO halves the GPU cost.

Same laptop, 0.6.5, LOW and RETRO (vs 0.6.4 on 2026-10-21):

| | LOW 0.6.4 | LOW 0.6.5 | RETRO 0.6.4 | RETRO 0.6.5 |
|---|---|---|---|---|
| Average | 42.1 | 50.6 fps | 39.0 | 49.1 fps |
| 1% low | 14.5 | 20.9 fps | 14.0 | 21.2 fps |
| Frames over 50 ms | 176 | 6 | 209 | 6 |
| CPU frame mean | 17.8 | 14.0 ms | 19.1 | 14.2 ms |
| GPU world view | 6.4 | 6.2 ms | 8.1 | 7.8 ms |

On LOW/RETRO the GPU is idle (6-8 ms), so the laptop is purely CPU-bound and the presets barely differ. The 1% lows (~21 fps, ~48 ms) all come from the T+23-30 s battle cluster: swarm 10-16 ms, defences 7-10 ms, wingmen 7-10 ms, weapons 4-6 ms in the same frame. That is the target for the next pass (host sim LOD for far swarm + defences, a staggered wingman think).

## AUTO-CONFIGURE GRAPHICS (2026-10-22)

The Developer asked for a player-facing button that runs the benchmark and sets the graphics for the best balance of
performance and picture. **MAIN MENU > AUTO-CONFIGURE GRAPHICS** (also a button on SETTINGS > GRAPHICS & PERFORMANCE
in the main menu; not in a sortie's Esc menu). An intro screen, START TEST FLIGHT / CANCEL, then two passes of the
fly-through (`bench_flythrough`, seed 1337, 45 s each after a 3 s minimum warm-up lock; about 2 minutes with the loads),
then the results: before (measured) / after (predicted), the target frame rate, every setting it would change
(from -> to) and why, APPLY / RUN AGAIN TO VERIFY (one more pass at the picks, the after measured) / KEEP MY CURRENT
SETTINGS. Esc during a pass cancels.

- **The passes** (`scripts/auto_config.gd`): pass 1 the player's own settings; pass 2 a probe: if pass 1 was GPU-bound
  (GPU over 65% of the frame) or already near NATIVE, preset LOW's GPU knobs (the CPU side measured clean), otherwise
  NATIVE's (how this GPU scales). Both uncapped (VSYNC off, FPS CAP unlimited) as a trial (`Game.gfx_trial`): never
  saved; the player's own settings come back at the end, on Esc, or when the menu finds an unfinished run. Only APPLY
  saves (`Game.set_gfx_many`, the settings page's way).
- **The decision** (`scripts/auto_config_logic.gd`, pure): frame = F + max(0, G - 0.65 F), F the CPU side (the frame time
  of the pass whose GPU was freest), G the GPU (world + window). G for any settings = a x fixed + b x pixels over a
  table of reference costs (the laptop at 1080p: LOW ~6, RETRO ~8.5, SHARP ~11.6, NATIVE ~17.8 ms), a and b fitted to the
  two passes' measured GPU times (no GPU timing: read off the frame times). The CPU knob (EFFECTS & ANIMATION) that
  holds the highest steady rate on 240 / 165 / 144 / 120 / 100 / 90 / 75 / 60 / 50 / 45 / 40 / 30 up to the monitor's
  refresh (and the player's FPS CAP); at 60 and under, a richer knob only with 15% to spare. Then the GPU spends what
  the CPU leaves: the richest preset's GPU knobs whose predicted time (+8%) fits, then single steps, cheapest first.
  Gore and particles follow the CPU (LOW at 60 fps or under: REDUCED; nothing holds 30: MINIMAL; a CUSTOM player's own
  are only ever lowered). Never touched: LOOK and every style (SKY / WEATHER FX stays under LOOK ORIGINAL), the display
  knobs, SHADOWS (off in every preset: a look choice), CROWD DENSITY (refugee missions only, the next mission).
- **Synthetic machines** (`tools/autoconfig_unit.gd`, QA job `autoconfig_unit`): a strong desktop (CPU 8 ms, RTX 4090)
  at 60 Hz: NATIVE + CPU knob HIGH; at 144 Hz: NATIVE GPU knobs + CPU knob LOW for a 100 fps target; the Developer's
  laptop (CPU 14 ms, GTX 1060): SHARP (2/3 window, MSAA 2X) with FARTHEST models, CPU knob LOW, gore / particles
  REDUCED, a 45 fps target; a weak 4-core iGPU PC (CPU 30 ms, GPU 25 ms at LOW): everything at its lightest.
- **QA**: `menu-autoconfig` (button -> START -> both passes -> results -> APPLY, saved and read back), `-verify` (with the
  verify pass), `-cancel` (Esc in pass 1: back to the menu, the player's settings untouched); test settings files only.

## Perf pass 3 (2026-10-22): sim LOD + wingman stagger

The target: the laptop's 1% lows, all from the fly-through's battle cluster (T+23-30 s), where swarm, defences, wingmen
and weapons spiked in the same frames. Measured headless on the i5-12400, `--fixed-fps 60 --quality=low`, the 90 s
fly-through and 60 s of the full battle, **A/B interleaved** (master 34fc541d and this branch swapped run by run:
1-6 other helpers' Godot runs were on the PC all day, so only neighbouring runs compare).

**What the sub-sections said** (`--hitchsub --hitchlog`, before): the cluster frames were not the far fight. In the
fly-through ~300 BETA are active, all within a few hundred metres of the player (the herds break off at him), ~100-150
stepped a tick; the army (28 vehicles) and the line (70 guns, 227 sections) were 0.3 ms a tick each with nothing in
contact. The spikes were bursts:
- `wing.shoot` 7-9 ms in one tick: an AI machine with nothing it could pick (none in reach, in its arc or in sight)
  re-ran `_pick_target` (every live BETA, up to 4 sight traces) **every tick**, and at the battle's edge all twelve
  AI TSFs (the wing, the second flight and the scene's others) did so in the same ticks.
- `wing.vertical` 3-9 ms: each machine's Laser-class ceiling trace (every 0.25 s, a random phase): with twelve,
  three or four landed on one tick.
- `defences` 1-1.5 ms every 0.15 s: the BETA picture's counting sort walked every grid cell twice (up to 25,600 a
  picture, in GDScript) whatever the BETA count.
- `allies` 3-5 ms: a battery's shells landing in the same tick (blasts, craters, the swarm's and the buildings'
  damage).
- The wing's 0.3 s think was already staggered (setup's golden-ratio phase by slot) and never showed.

**What changed**
1. **Host simulation LOD for far units** (main.gd `_ai_lod`, every 0.5 s; host only; `--ai-lod-off` for the A/B,
   `--ailodlog` prints the counts). The humans' eyes: every human pilot in the co-op (the host's and each client's
   machine) and this machine's camera, into `Swarm.eyes`. Then, by the distance to the nearest eye:
   - every AI TSF (OtherWing's flights keep their own, `lod_ext`) steps every tick within 1.2 km, every 2nd to
     2.6 km, then every 3rd, with the skipped ticks' time (OtherWing's LOD, now for all of them), and its `lod_k`
     for the BETA round it;
   - the swarm (`_cache_targets`) gives an allied unit's fight that far off the same `lod_k` (1.5 / 2), so the BETA
     on the army or the line kilometres from everyone think at the further-off rates: those in contact (under
     80-107 m) still every tick, the ones closing at a third or a sixth;
   - the army's vehicles (Allies `_lod_tick`) drive, lay, fire and are placed every 2nd tick past 1.2 km (every 3rd
     past 2.6 km out of contact; latched on: every tick), their brains at THINK_HZ as before;
   - the line's guns (Defences `_gun_lod`) follow their targets and slew at 10 Hz past 1.2 km (20 Hz near).
   Same rates (time accumulated, cooldowns carry their remainder), coarser steps: the far fights resolve as before.
   Nothing on the wire changed (NET_PROTOCOL stays 64); clients interpolate the host's snapshots as ever, and on a
   client the eyes are empty (no LOD). In the fly-through's cluster `--ailodlog` shows all 28 army vehicles and all
   70 line guns on the LOD, the twelve AI TSFs all within 1.2 km (full rate).
2. **The wing's work staggered** (wingman.gd): an empty-handed target pick waits 0.10-0.15 s (by slot) before the
   next; the wing makes at most 2 picks a tick (`PICK_BUDGET`), 2 thinks a tick (`THINK_BUDGET`; a latched-on
   machine thinks at once) and 2 ceiling traces a tick (`CEIL_BUDGET`); one over the budget goes the next tick.
   Reaction: a pick at most ~0.15 s + a tick or two later, under the REACT delay that follows it (0.3-0.65 s);
   radio orders keep their human beat (OrderPace); a machine with BETA on its hull is never held, the rest's 0.3 s
   think (the Destroyer-class reads included) at most a tick or two late. `--pick-every-tick` /
   `--think-unbudgeted`: the old way.
3. **Bursts spread**: at most 3 army shells / rockets and 4 line shells land a tick (the rest a tick later, where
   they fell); the defences' BETA picture is a linked list per cell (one native fill, one pass over the BETA).

**Before / after** (headless, LOW; median of 3 interleaved pairs, the final code; CPU frame = process + physics):

| fly-through, 90 s | CPU mean | 1% | 0.1% | worst | CPU frames > 25 / 33 ms | frames > 33 / 50 ms |
|---|---|---|---|---|---|---|
| before (34fc541d) | 7.01 ms | 14.05 | 28.42 | 36.7 | 2 / 2 | 2 / 0 |
| after | 6.89 ms | 13.21 | 17.19 | 20.2 | 0 / 0 | 0 / 0 |

| full battle, 60 s | CPU mean | 1% | 0.1% | worst | CPU frames > 25 / 33 ms | frames > 33 / 50 ms |
|---|---|---|---|---|---|---|
| before | 5.13 ms | 10.28 | 18.83 | 22.8 | 0 / 0 | 0 / 0 |
| after | 4.98 ms | 8.67 | 14.96 | 20.5 | 0 / 0 | 0 / 0 |

(An earlier interleaved set, with the pick / think budgets but not yet the ceiling budget, in a quieter hour:
fly-through 1% 14.43 -> 11.87 ms; full battle mean 5.98 -> 4.28, 1% 11.06 -> 8.19, worst 29.3 -> 17.8 ms.)

Sections over the run (ms a frame, median of the 3): fly-through wingmen 1.58 -> 1.42, swarm 0.72 -> 0.75,
weapons 0.80 -> 0.83, **defences 0.34 -> 0.24**, allies 0.29 -> 0.28; full battle wingmen 1.46 -> 1.36, swarm 0.38 ->
0.39, **defences 0.26 -> 0.18**, allies 0.30 -> 0.28.

**The battle cluster** (the fly-through's T+20-34 s frames among each run's 8 worst; mean / max ms per section in them):

| | cluster frame (median / max) | swarm | wingmen | defences | weapons | allies |
|---|---|---|---|---|---|---|
| before (6 runs, 26 frames) | 20.6 / 43.9 | 3.7 / 12.6 | 5.3 / 12.4 | 1.5 / 7.8 | 2.0 / 7.3 | 0.7 / 3.8 |
| after (3 runs, 15 frames) | 16.8 / 23.2 | 2.8 / 5.1 | 4.2 / 10.6 | 0.1 / 1.0 | 1.4 / 2.8 | 0.0 / 0.7 |

Defences and allies are gone from the cluster; the swarm's and the weapons' peaks halved. What's left is steady work
near the player, which no LOD may touch: the twelve AI TSFs within a few hundred metres (~0.1 ms each a tick:
vertical, the node-tree transform, model, shoot) and the ~150 BETA stepped a tick round him (`swarm.step` 1.5-2.5 ms,
the 0.2 s activation pass 1-2 ms). The means moved little for the same reason.

**The laptop, estimated** (its ticks ~1.7-1.8x the i5's): the cluster's worst frames from ~45-75 ms to ~30-40 ms, the
over-50 ms frames to none, the 1% low up a little (~21 fps -> mid-20s); confirm with its own benchmark files.
Gameplay risk: low. Far fights are stepped coarser but at the same rates (a far Destroyer-class's charge in 2-3 tick
hops, a far battery firing on 2-3 tick boundaries); near / visible units are untouched; an AI machine picks a new
target up to ~0.15 s later when it had nothing to shoot.

**QA** (`--import` twice; story, sortie and mp groups, 133 jobs, plus bench_/dbg_ fly-through and full battle,
spiral_guard, radio_gating): all OK, 0 script errors, bar misconduct_ff_incidental, which FAILs as it has since
2026-10-19 (the incidental strays never reach a warning). Every mp co-op job (sortie together / watch / otherwing /
snd / captain, the death orders, netpanel, mp_test) passes clean.
**Perf guard** (SHARP, 3 runs + retry): NOISY FAIL, 3-13 other helpers' Godot processes throughout. The fly-through
passed every check; the full battle failed with its load time +29% as well (11.0 s against 8.5: load work this
pass doesn't touch) and one run at 16 ms a frame: the PC, not the build. Not rebaselined; the interleaved A/B above
is the comparison. Rebaseline on a quiet PC.

**Next**: the near AI TSFs' per-tick model and transform work (an off-screen AI machine near the player still poses
every tick), the swarm's individual step as a pure phase on worker threads.

## The 0.6.7 session's FPS drops (2026-10-22, the Developer's player-debug_2026-10-22_13-56-11, 4 reports)

LASERJAGD B (kitayama, seed 409686539), i5-12400 / RTX 4090, 2560x1440 exclusive fullscreen, NATIVE (MSAA 4x),
vsync. "I had some quite bad FPS drops, not sure why, they seem new." Reproduced headless (`--hitchlog --hitchsub
--prof`, the same roll, `--invuln --tough`, 720 s), windowed 1280x720 NATIVE (`--pipelog --hitchlog --framelog`,
360 s, A/B), and CPU A/B against 17adb632 (the 0.6.5-era master, a `git archive` copy, imported) on
`stress_full_battle --cpuprof --hitchsub`, interleaved x2.

**Each hitch, what it was** (the report's hitch list):

| hitch | when | cause | fix |
|---|---|---|---|
| 1554 ms | T+0:24 | report #2 itself: the BUG NOTE's save (the 2560x1440 PNG encode + the zip's deflate on the main thread) | PNG + zip on a WorkerThreadPool task (BugNote._pack). Windowed 1280x720 `--bugnote-at=15,25`: the save frame 361-364 ms inline -> gone with the worker (`--bugnote-async`) |
| 1462 ms | T+5:37 | report #3 itself (the same) | the same |
| 91 / 77 ms | T+0:24 / T+5:37 | the note's open (the screenshot's GPU read-back, the window built: 85-120 ms windowed) | kept (the game is paused, once a note); now tagged "(the bug note itself)" |
| 711 + 83 + 72 ms | "T+12:06" | the debrief -> lounge scene change (the lounge loading), labelled with the mission's stale clock (EventLog's 4 Hz poll) | tagged "(scene change)" (EventLog._hitch_tag) |
| 1292 ms | lounge, before report #1 | the lounge rebuilt after ENLIST (the new pilot: `_enter()`; ROSTER / SORTIE primed printed twice): a menu transition | not changed (noted) |
| 60-170 ms | lounge, every few s | windowed lounge (`--briefing-test=hunt_laser:- --cast-newcomers=3 --framelog`): the tactical briefing's open 82-87 ms (+3 pipelines; ~25 ms of it the zone's heights and map read and zstd-decompressed); a batch of chibis built in one frame (4 x ~25 ms: a SubViewport each + GDScript SurfaceTool meshes: 98-126 ms) | the zone read on a worker when the sortie is primed (BriefingScreen.prefetch): the open 42 ms. Chibi batches not changed (every room's cast builds them; a per-look mesh cache is the next step) |
| 133 / 70 / 94 / 84 / 57 ms | T+0:31, 0:51, 8:48, 10:01, 11:38 | not reproduced windowed at 1280x720 (the early mission's worst frame 28 ms; mid-run pipeline compiles 4-7 in 360 s, at most 3 in a frame, none at those moments); one artillery-blast frame at T+218 (~150 ms, render side, no compile) in both A/B runs | nothing found to fix |

**The LASER-CLASS camera** (the prime suspect: a SubViewport made on its first show): `--pipelog` A/B with a load-time
warm-up of its viewport vs without: its first show at T+147 compiles **no** pipelines either way (its no-MSAA
framebuffer's pipelines are FlightReplay.warm's). The viewport is now kept (UPDATE_DISABLED while hidden) instead of
made and freed each show; no extra warm-up (it would have cost ~450 ms of load for nothing).

**The sustained dip at T+5:25-5:37** (42.6 fps avg, median 21.4 ms, physics 9.5 ms, 666 draws, 1.97 M primitives):
the hold wave reaching the line (241 BETA loose within 1 km, 1195 awake, 23 kills in 3.2 s, the line's guns on a fire
mission, the flight fighting at the hold) at 2560x1440 MSAA 4x. Headless at the same moment the top sections are the
swarm, the weapons' tracers (rounds through the herd: trace + hit), the army and the wing, all pre-existing. The CPU
A/B against 17adb632 (`stress_full_battle --cpuprof`, x2 each) shows no regression: wingmen 1.131 -> 0.972 ms/frame,
wing.shoot 0.137 -> 0.069, defences 0.176 -> 0.113, allies 0.194 -> 0.168 (perf pass 3); nothing up by more than
0.013 ms (zoom). The supply convoy / frame / pad service: `resupply` 0.049 ms/frame, worst 20 ms (headless). Windowed
720p the hold held 60 fps with the world view's GPU at 1.5-5 ms; 2560x1440 MSAA 4x is four times the pixels: the dip
is the battle's load at that resolution, not a new system. (The relief flight: not in this roll, extra:none.)

**The sword out** (report #2): `stress_full_battle --sword --cpuprof`: the CQB module 0.254 ms/frame (no sword
0.038): the reach ring rebuilt every physics tick (146 terrain heights + a fresh ImmediateMesh). Now rebuilt only after
a metre's move, a reach change or an origin shift (slid along under a metre): 0.070 ms/frame. Its material and vertex
format are in the pipeline warm-up (SwordCqb.warm_items). Windowed `--sword` (70 s): no sword pipeline mid-run.

**Tools**: `--framelog` prints each scene's pipelines compiled and, per worst frame, `+n pipes` and the nodes added in
it (`new: SubViewport x4, ...`); `--briefing-test=<mission>:-` takes no screenshots (the shots were the test's own
300-450 ms frames); `--bugnote-async` (tests) takes the worker path; the bug report's hitch list tags
"(the bug note itself)" and "(scene change)"; `--aa-die-after-end` + QA job aa_after_end (the after-action fix).

## Near simulation (2026-10-22, the Developer's 0.6.7 report #1: "beta movement being simulated here even though it's so close")

The report: THE CAPTAIN'S WING (coast, seed 2307273102), a Tank-class herd 250-400 m off looked "simulated". Not perf
pass 3: `Swarm.eyes` held the player and the camera (world space, `+ Game.origin`) and in co-op every human; no BETA
within 1.2 km of a human ever got a far-LOD `lod_k` (`--nearlog`'s "far-LOD k up close" stayed 0, solo and co-op).
The causes were older, all presentation of a coarse step:
1. **The think-rate LOD's individuals jumped.** Broken-off BETA past `LOD_NEAR` 160 m step every 3rd tick, past
   `LOD_FAR` 360 m every 6th, with that many ticks' time. Physics interpolation smooths one tick, so between steps they
   stood still and then jumped: 20 / 10 Hz motion at 160-1000 m, in plain view. **THE GLIDE** (in `Swarm.update`'s step
   loop): one within `GLIDE_R` 1.2 km of a human glides on at its last step's velocity on the ticks it doesn't
   think (drawn and hit where it is); its next step starts back where the last left it (minus only the glide), so
   the simulation's steps are exactly as before. Cost: one instance write a glided creature a tick (swarm.step
   +0.15 ms a frame in the fly-through's 270-active cluster, `--cpuprof`).
2. **Formations' masses rolled in lurches.** Defences' assault driver stepped a mass every 30th tick once 24 had left
   it (6 m jumps 300-480 m from the player in the report's roll: `LURCH` lines with `--near-old`), Story's rolls and
   creeps every 3rd tick past 600 m of *this machine's* pilot (a co-op guest's herds always), the hunt's groups in
   0.5 s steps. Within `Swarm.ROLL_NEAR` 1.2 km of any human (`Swarm.humans`, main.gd every 0.5 s): every tick.
3. **Statues.** Broken-off individuals left far from their target were let go dormant (not simulated, standing) at
   442-680 m, and woke only with a pilot within 340 m: in the report's roll 14-17 stood 800-900 m off for minutes
   (and, never killed, held `main_gr_fight`'s clear count up). Within `KEEP_R` 1 km of a human, while the swarm isn't
   crowded (under 80% of MAX_ACTIVE; wake under 70%), they stay active (or rejoin their mass if at their place) and
   dormant ones wake.

The masses themselves (formation members past the 340 m break-off) stay masses: that is the swarm's design (hundreds
to thousands per herd); they now move every tick within 1.2 km.

QA: `--nearlog` (NEARSIM lines every 2 s, NEARSIM CHECK PASS / FAIL: no far-LOD k, no lurch, no statue uncrowded,
the coarse ones gliding, within 1 km of every human): `near_sim_cw` (the report's roll), `near_sim_snd`,
`near_sim_refugee`, `mp_near_sim_captain` (co-op, 2 humans). `--near-old` is the A/B (all of it as before),
`--glide-off` the glide alone.

**Before / after** (headless, LOW, `--fixed-fps 60`, 3 interleaved pairs on a quiet PC, `--near-old` = before; CPU frame
= process + physics):

| | CPU mean | 1% | 0.1% | worst | CPU frames > 25 ms |
|---|---|---|---|---|---|
| fly-through 90 s, before | 6.72 ms | 14.65 | 22.71 | 28.0 | 1 |
| fly-through 90 s, after | 6.78 ms | 13.28 | 17.44 | 19.9 | 0 |
| full battle 60 s, before | 4.39 ms | 8.50 | 16.64 | 18.7 | 0 |
| full battle 60 s, after | 4.22 ms | 8.20 | 14.43 | 18.8 | 0 |

Within the noise: no regression (the glide's swarm.step +0.15 ms a frame in the 270-active cluster doesn't show in the
frame totals). An earlier set taken while four other helpers' Godot runs were on the PC showed 74-80 ms worst frames
in two "after" fly-throughs; `--hitchlog` put them on frames where wingmen, swarm and allies all spiked together (the
machine, not one section), and the quiet re-run has none.

## The hold-wave dip, measured (2026-10-22 evening: bench_lj_hold)

The 43 fps of report #3 (T+5:25-5:37, LASERJAGD kitayama B, seed 409686539, 2560x1440 NATIVE vsync) followed up, and
the earlier "GPU load at 1440p" conclusion above corrected: it was never measured at 1440p.

**The new benchmark: `bench_lj_hold`** (FPS / PERFORMANCE, data/debug_scenes.json). A story preset with a bench block:
the Developer's exact sortie (the roll from the report's Picks, seed 409686539, tier B), beat `exit_sd_hold` 6 s in, the
earlier waves and the nest awake (`pre` wake cues: ~1430 awake, as the real run's ~1200-1600), the nest's Laser-class
down, the player invulnerable and the wing tough, flown NOE at 45 m on a world-space rail over the Nakamura Line
(40 m/s, firing), 60 s: the hold wave woken and rolling onto the line, the line's guns on their fire missions every
10 s, the supply convoy on the road, ~300 BETA active at the peak. Run it:

    Godot --headless --audio-driver Dummy --fixed-fps 60 --path . -- --debug-scene=bench_lj_hold --bench-test   (CPU)
    Godot --resolution 1280x720 --path . -- --debug-scene=bench_lj_hold --bench-test --quality=native --vsync=off
    (the menu: SETTINGS > DEBUG SCENES > FPS / PERFORMANCE > BENCHMARK: LASERJAGD HOLD WAVE)

`tools/perf_guard.py` runs it (SCENES; routed, so `--bench-duration`); `--rebaseline --scenes X` now replaces just
those scenes. QA: `bench_bench_lj_hold` / `dbg_bench_lj_hold` (generated from the preset). New test flags:
`--cpuprof-from=<s>` (a late window of a long story run: `--cpuprof-from=320 --quit=362`), `--world-res=WxH` (the world
view at a big screen's size in a small window: GPU checks without covering the Developer's screen),
`--bench-path=x:z,...` (a routed benchmark flown elsewhere in its scene). It matches the real run's moment: the full
sortie flown by `--auto=story --invuln --tough` windowed at fixed 60 fps, T+324-362: process 2.4, physics 4.3 (5.5 at
the peak), render+wait 3.5 ms a frame; the benchmark: 2.1 / 4.3 / 3.4.

**Where a frame goes at that moment** (i5-12400, 1280x720 NATIVE, one physics tick a frame, ms):

| | ms | of which |
|---|---|---|
| physics tick | 4.3 (peak 5.5) | swarm 1.5-2.3 (its step 1.0-1.9: ~130 BETA stepped at 13-15 us each, GDScript `_behave`), weapons 1.0-1.2 (tracers 0.7: ~30 rounds in flight, ~23 us each; swarm.trace 40% of it), wing 0.5, story 0.3-0.4, defences 0.3, allies 0.3, player 0.2 |
| process pass | 2.1 | cockpit 0.5 (dress/gestures 0.2, lamps 0.15), HUD _draw 0.55 (static 0.27, over 0.27), models 0.3, speed fx 0.1, footfalls, engine audio, BETA shadows ~0.07 each |
| render + wait | 3.4 | render submit 1.0, frame setup 0.5, the HUD's canvas ~0.9 (A/B `--nohud`: 3.43 -> 2.50), the rest the renderer's own (physics interpolation: 0 at one tick a frame, `--xp` A/B) |
| GPU | world 1.0-2.9 at 720p, **1.9 at 2560x1440** (`--world-res=2560x1440`) | not the cause (nowhere near pixel-bound) |

**The infantry (the trench soldiers, 1377 of them)**: not a cost. They pose in the shader (CPU writes only on a state
change), the defences' `sections` (their state) 0.01-0.05 ms a tick, LOD every 0.15 s over 14 groups. A/B `--no-infantry`,
flown over the trench itself (`--bench-path=300:1680,1100:1680,...`: near 50 / mid 170 / far 450 figures drawn): 10.18 vs
10.22 ms a frame, i.e. nothing; at the Developer's spot (400 m behind the trench) they're 6 card nodes. CROWD DENSITY
scales the refugee crowds only (EvacCrowd); with this measured, the soldiers weren't tied to it.

**Why 43 fps then**: the measured frame (~10 ms at one tick a frame) fits 60 Hz with room. The Developer's own
"process 15.5 ms" is Godot's TIME_PROCESS: the *worst* frame of the last second, and it includes RenderingServer.draw
and the vsync wait, not just scripts. The dip reproduces with the CPU slowed 2x (`--cpu-scale=2.0`, vsync on): 42-47 fps
for ~10 s as the wave hits the line, 1% low 23-25 fps, then back to 60, the report's shape. At 1.6x it holds 59.4 fps. So
the PC had about half its usual CPU for the game then: other processes (helpers' headless QA / benchmark Godots ran on
it all afternoon: crash_test reports at 13:56-14:20; 3-4 were running when this pass began) on a 6-core CPU. At its
own speed the moment has ~6 ms of headroom; the cuts below add a little, a C++ swarm step would add ~1.5 ms a tick.

**Fixes** (each small; together the 1% low): HUD radio typing redrew all four static parts (now only the radio's: static
redraws 4510 -> 3584 a minute, 0.35 -> 0.27 ms a frame); the cockpit's six lamps wrote their materials every frame
(~25 us each: now on change); `Swarm._trace_cell` pre-tests each creature's flat distance from the round's line against
its hit volumes' reach (pure pre-filter: 46,000 traces checked against the unfiltered trace, 0 mismatches); the SORTIE /
RESUPPLY log lines go through LogBatch (each print to a file is ~2 ms with flush_stdout_on_print: every fire mission's
start and end showed as a 5-8 ms frame in tests) and LogBatch holds the log through a benchmark's run.

| bench_lj_hold | before (ebbf3354) | after |
|---|---|---|
| headless CPU mean (2 runs) | 5.19 / 4.59 ms | 4.90 / 5.05 ms (within noise) |
| headless CPU 1% low | 10.8 / 10.0 ms | 8.8 / 9.1 ms |
| headless CPU 0.1% low | 17.9 / 20.1 ms | 15.5 / 16.1 ms |
| headless CPU p99 | 9.2 / 7.9 ms | 7.6 / 7.7 ms |
| vsync, `--cpu-scale=2.0` (the Developer's case) | 58.1 fps, 178 frames > 25 ms, 50 > 33 | 58.4 fps, 159 > 25 ms, 41 > 33 |

(Earlier in the pass, with other helpers' runs on the PC, the same code read 6.7 ms mean: compare runs made together.)

**C++ verdict**: now justified for the swarm's per-tick step. At the hold wave it is the largest single item (1.0-1.9 ms
a tick, ~130 creatures at 13-15 us each in `_behave`), it is per tick (it doubles in a two-tick frame: the 30-fps trap
when frames miss vsync), and it's already packed (SoA, no mission logic in the loop). The rounds' trace (`trace`,
`_trace_cell`, `_trace_one`, `trace_mass`) is the second candidate (~0.3 ms a tick at 30 rounds). Everything else at
this moment is spread thin (no other item over 0.5 ms).

**Not done (options)**: `--max-steps=1` at 2x CPU held 51-57 fps instead of 42-47 (frames over 25 ms 280 -> 124) by
letting game time slip in a hiccup instead of catching up: a frame-pacing policy change (vsync on, two ticks don't fit
but one does: cap the catch-up at one) for the Developer to decide on; the multi-threaded renderer (perf docket) would
take most of the 3.4 ms render+wait off the main thread.

## POTATO: a preset below LOW for very weak PCs (2026-10-23)

For friends on a 4-core laptop with integrated graphics or an old dual-core-era CPU. **SETTINGS > GRAPHICS &
PERFORMANCE > PRESET: POTATO** (left of LOW; F6 cycles it too; `--quality=potato`). Every POTATO choice is a new
lowest step on an existing knob (cheapest first, so ADVANCED can mix them); a value no choice knows still falls back
to the old first choice, never to POTATO's.

| knob | LOW | POTATO |
|---|---|---|
| RENDER RESOLUTION | 640x360 | **~480x270**: the window divided by the whole number nearest 270 lines (1080p 480x270 at 4x, 720p 427x240 at 3x, 768p 456x256 at 3x): every world pixel the same size, hard pixels as LOW |
| ANTI-ALIASING / SHADOWS / SWARM ZOOM / SKY FX | off / off / off / LOW | the same |
| VIEW DISTANCE | 14 km | 8 km (the existing NEAR: the far plane and its fog. Not shorter: Laser-class shoot from far out and must stay visible) |
| MODEL DETAIL | SHORT (BETA 700 / 1200, TSF 160 / 500 m) | **SHORTEST** (BETA 450 / 800, TSF 110 / 320 m). Swarm.set_lod_ranges is render-only (visibility ranges, the chunk LOD) |
| BUILDING DETAIL | 260 m | **160 m** |
| GORE & DEBRIS / PARTICLES | REDUCED | **LOWEST** (0.15 / 0.2 of FULL; chaff blocks beams the same) |
| CROWD DENSITY | HALF | QUARTER |
| VEGETATION | 2.6 km | **1.4 km**, and no GROUND DETAIL scatter and no GRASS (looks only: nothing to collide with; the LOOK knob is left as the player set it, so it never reads EXPERIMENTAL) |
| COCKPIT SCREENS | LOW (x0.75, 20 Hz) | **LOWEST** (x0.5, 10 Hz; the Laser-class camera inset off, as at LOW) |
| EFFECTS & ANIMATION (CPU) | LOW | **POTATO**: BETA close-up animation every 0.3 s (LOW 0.2) out to 70 m (100), a herd's walk / stand pose every 1.5 s (1.0), far TSFs posed less often (anim_px_k 2.4, LOW 1.6), 8 explosion voices (10), 12 sfx voices (14), 6 hull thumps (10); new levers, presentation only: the HUD's static layer at ~8 Hz (Hud.static_dt; 15 Hz elsewhere) and the radio box's typing redrawn at most every 1/12 s (Hud.radio_gap; the line still types out whole), the army crews' idle motions every 6 / 12 ticks (Allies.crew_every; 3 / 6), at most 96 BETA blob shadows (BetaShadows.cap; 256), gore chunks lie half as long before they sink (Gore.life_k) |

Left to the player (style, not cost): LOOK and every style knob, SPEED SMEAR ("no GPU difference"), SPEED FX (its
fx_k = 0 doesn't skip its CPU work anyway: `_air_update`, `_screens`, `_shadow_update`, `_whooshes` run regardless),
the display knobs.

**Deliberately not touched (gameplay; a POTATO host and a NATIVE client play the same game):** the physics tick rate
(60 Hz), the catch-up cap (FrameGuard), the BETA count and every spawn, Swarm's think / sim LODs (LOD_NEAR / LOD_FAR,
EYE_LOD), the allies' THINK / STATE / EVENT rates and lod_n, the defences' gun LOD and assault re-place,
DefencePicture's EXPOSE / BETA rates (they feed threat logic), the wingmen, every round fired and its trace (tracers
are drawn from the same pool slot that simulates them: a "draw fewer" cap would need the slot split from the
round), allies' `_place` (gun origins read its transforms). Every POTATO lever is local presentation: nothing on the
wire changed (NET_PROTOCOL unchanged).

**AUTO-CONFIGURE** (scripts/auto_config_logic.gd): POTATO is the last tier (TIERS) and its choices are the cheapest in
CHOICES (pixels() knows the integer-divided size). The CPU knob POTATO (CPU_K 0.88 of STANDARD, measured ~0.95 of
LOW below) is only ever the last resort: when even LOW can't hold 30 fps. When no GPU tier fits, the fallback is
POTATO's GPU knobs (was: every knob's first choice); with the CPU knob also POTATO, gore and particles go LOWEST and
CROWD DENSITY QUARTER too, so the pick reads POTATO. tools/autoconfig_unit.gd: the weak machine (CPU 30 ms, GPU 25 ms
at LOW) now expects POTATO on every knob, a 30 fps target (predicted 32.9); a new "weakish" machine (CPU 24 ms, GPU
x2.5) must not get POTATO; the laptop never sees a POTATO knob. AUTOCONFIG UNIT PASS.

**Measured** (i5-12400 + RTX 4090, `--cpu-scale` = every physics tick and process pass stretched K x; 45 s after GO;
windowed 1280x720 `--vsync=off` uncapped at `--position 1900,600`; headless `--fixed-fps 60` for the CPU alone, one
tick a frame; other helpers' Godot / Blender on the PC, so +-5% is noise):

| run | LOW fps / 1% low | POTATO fps / 1% low | CPU frame mean ms LOW -> POTATO (process / physics) | GPU world view ms LOW -> POTATO |
|---|---|---|---|---|
| fly-through, win, x3.0 | 20.4 / 11.8 | 20.7 / 12.6 | 43.7 -> 44.0 (7.1 / 36.5 -> 7.1 / 36.9) | 5.38 -> 2.33 |
| full battle, win, x3.0 | 34.6 / 20.1 | 41.5 / 20.5 | 24.8 -> 20.7 (6.0 / 18.9 -> 5.4 / 15.2) | 2.26 -> 3.56 (4090 clocking down) |
| LJ hold, win, x3.0 | 25.1 / 14.5 | 21.6 / 13.8 | 35.7 -> 42.4 (6.6 / 29.1 -> 7.5 / 34.9: the fight differed) | 6.38 -> 1.98 |
| fly-through, win, x4.0 | 16.5 / 9.7 | 17.6 / 11.2 | 55.7 -> 52.9 (9.1 / 46.6 -> 8.6 / 44.3) | 2.73 -> 1.26 |
| full battle, win, x4.0 | 25.2 / 16.8 | 25.4 / 17.3 | 35.7 -> 35.7 (7.7 / 28.0 both) | 1.33 -> 1.14 |
| LJ hold, win, x4.0 | 19.3 / 13.1 | 19.3 / 13.1 | 47.8 -> 48.4 (8.7 / 39.1 -> 8.7 / 39.7) | 1.24 -> 0.94 |
| fly-through, headless, x3.0 | (CPU) | | 24.95 -> 23.92 (6.57 / 18.38 -> 6.23 / 17.69 a tick) | - |
| full battle, headless, x3.0 | | | 16.89 -> 15.73 (5.73 / 11.16 -> 5.38 / 10.35) | - |
| LJ hold, headless, x3.0 | | | 19.96 -> 19.29 (5.76 / 14.20 -> 5.56 / 13.73) | - |

**What it says:**
- **The GPU side works**: the world view is 2-3x cheaper at POTATO (5.4 -> 2.3 ms, 6.4 -> 2.0 ms where the 4090 was
  actually loaded). On an iGPU that's the difference: the laptop's GTX 1060 ran LOW's world view at ~6 ms, an Intel
  UHD-class iGPU is ~4-5x slower (~25-30 ms at LOW, the autoconfig unit's weak machine), POTATO puts it near 10-13 ms,
  under a 30 fps frame. A weak-GPU / decent-CPU PC (most iGPU laptops of the last ~6 years) gets its 30 fps from POTATO.
- **The CPU side can't reach 30 fps at x3 in the fly-through and the hold wave, and no preset can**: POTATO's
  presentation cuts take ~4-7% off the CPU frame headless (24.95 -> 23.92 ms, 16.9 -> 15.7, 20.0 -> 19.3; the
  process pass ~5%), but the physics tick alone is ~18 ms (fly-through) / ~14 ms (hold) at x3: 60 ticks a second
  need 1.1 s / 0.85 s of CPU every second, before anything is drawn. The catch-up guard then runs 2 ticks a frame and
  lets game time slip (~20 fps, the world at ~70% speed). Windowed the presets land within noise of each other there.
  The full battle (~10 ms ticks at x3) holds 41 fps at POTATO, 35 at LOW; at x4 it's 25 at either.
- So: a "dual-core-era" CPU (x3-x4 slower than the i5-12400 single-threaded) can't run the host's 60 Hz simulation of
  the big fights in real time. Its owner should **join as a client, not host**: co-op is host-authoritative
  (clients puppet the BETA, the army and the AI wingmen from snapshots), so a client's physics tick is a fraction of
  the host's (not measured in this pass).

**Levers found but not shipped (gameplay-neutral but need care, or change what's simulated):**
- `--max-steps=1` for POTATO (no catch-up: game time slips instead of 2-tick frames): ~25-35% more fps at x2-x3, but
  a slow host slows the whole co-op world and a slow client's own machine moves slower than the others see: co-op
  must agree on game time. A Developer decision (it was already on the 2026-10-22 list).
- Tracers drawn separately from simulated (a draw cap per frame): needs the round's pool slot split from its trace.
- The wingmen's per-tick model / transform work for TSFs far from every camera (~25 us each) and a C++ swarm step
  (the 2026-10-22 verdict): the real CPU wins, both in the physics tick.
- Chibis in the lounge: each is its own SubViewport at UPDATE_ALWAYS (chibi_sprite.gd); a POTATO update every other
  frame would be pure presentation; not measured here (the lounge isn't in the benchmarks).
- Infantry LOD_EVERY / NEAR_R / FAR_R, defences FX_R: render-only consts; the infantry measured as no cost (2026-10-22).

**Screenshots** (deliverables/potato/, 1280x720, x1 CPU): `potato_flythrough/run_*.png` against
`low_flythrough/run_*.png` (the same route and seconds), `potato_full_battle/run_*.png` (the Laser-class mass burning
the shells), `potato_lj_hold/run_*.png` (the hold wave). `--bench-shot-times=8,18,...` (new, fps_bench.gd) takes
clean shots at those seconds after GO with the live panel hidden.

**QA**: new jobs `bench_potato_flythrough` / `bench_potato_lj_hold` (the bench flow at POTATO: BENCH FLOW PASS, the
sweep's script-error scan); `menu-gfx` steps LOW -> POTATO -> LOW through the keys. The sweep (menu-gfx,
menu-autoconfig x3, autoconfig_unit, every bench_ job incl. the two POTATO ones, spiral_guard, mp_sortie_together,
lj_grade_B): 15 / 15 OK, 0 script errors.

## The multi-threaded renderer, second try (2026-10-23): made to work, now the RENDER THREAD setting

Rejected on 2026-10-21 (the laptop pass, section 2) for flooding `buffer_update` errors. Tried properly this time
(the Developer: "putting stuff on other threads is free real estate"). `--render-thread separate` (thread_model 2:
the RenderingServer on its own thread, drawing one frame while the main thread works out the next).

**Root causes found** (Godot 4.7.2, every one reproduced windowed at 1280x720):
1. **MultiMesh physics interpolation runs off the render thread (an engine bug).** The main loop calls
   `RenderingServer.tick()` and `pre_draw()` directly on the main thread: only `draw()` goes through the render
   thread's queue (servers/rendering/rendering_server_default.cpp). Both run the MultiMesh interpolation
   (RendererSceneCull -> RendererMeshStorage::update_interpolation_tick / _frame), which pushes each interpolated
   MultiMesh's buffer with `RenderingDevice::buffer_update`: `ERROR: This function (buffer_update) can only be called
   from the render thread` once per interpolated MultiMesh per frame, and the upload is dropped (those MultiMeshes
   never reach the GPU), while the render thread writes the same MultiMesh data (a race). Node3D interpolation is
   not affected (SceneTree-side since 4.5). The 12.6 fps / 6.6 fps runs were the error spam (7,800 lines in 20 s).
   **Fix (scripts/render_thread.gd):** with a separate render thread every MultiMeshInstance3D is switched to
   PHYSICS_INTERPOLATION_MODE_OFF as it enters the tree (SceneTree.node_added; the node pushes it to its MultiMesh),
   so MultiMesh writes go straight through the queue. Cost: MultiMesh instances (the BETA acting individually, the
   army, the defences, the fx pools) move at the 60 Hz physics step instead of being smoothed between steps. At
   60 fps and under there's nothing to smooth; above 60 fps (uncapped, a 75 / 144 Hz screen) a close BETA can step.
   The formations' blob movement (node transforms) and everything else stay interpolated. Single-thread runs: no
   change at all (the hook isn't installed).
2. **RenderingDevice calls from the main thread.** pilot_portrait.gd's async readback called `rd.texture_get_format`
   / `texture_get_data_async` on the main thread (`texture_get_format can only be called from the render thread`).
   **Fix:** started via `RenderingServer.call_on_render_thread` (runs at once with one thread), the pixels handed back
   with call_deferred.
3. **Per-frame RenderingServer reads (syncs).** Any call that returns a value waits for the render thread to drain
   its queue (Godot warns: "causing RenderingServer synchronizations on every frame"). The only per-frame ones in play
   were the FPS benchmark's render timing (`viewport_get_measured_render_time_*`, the render info monitors): 752
   syncs in a 15 s run, 25 fps. **Fix:** fps_bench reads them on the render thread (`_rs_read`, a frame or two late,
   under a mutex); `--bench-no-rs` no longer needed. The rest are one-offs (MultiMesh.get_instance_* in chunk
   migration, props destruction, story), profiling (--prof) or the FPS counter's DETAILED line (twice a second).
4. **Images written while the render thread reads them.** `ImageTexture.update(img)` is queued with the Image itself;
   ceiling_holo.gd and farm_items.gd write the same Image again next tick (set_pixel). **Fix:** `RenderThread.img()`
   hands the update a copy with a separate render thread (no change with one).
5. **Not ours, left as is:** Godot's own TextServer does the same with its glyph cache (`tex.texture->update(tex.image)`
   then rasterises more glyphs into tex.image in place): `Condition "p_image.is_null() || p_image->is_empty()"` 1-15
   times a run, when new text sizes / glyphs appear (GO, the results panel, the lounge). Reproduced in a bare project
   (13 in 400 frames of new label sizes; 0 with one thread). Pixel-diffed glyph tests: identical final text (the next
   glyph upload repairs the page). Engine shutdown also prints `finalize can only be called from the render thread`.
6. **Headless breaks (an engine limit).** The dummy renderer (--headless: QA runs, a dedicated server) with a
   separate thread initialises mesh RIDs out of order: "Attempting to initialize the wrong RID", empty mesh arrays,
   SCRIPT errors in mech_model.gd _pmesh, and the co-op client failing to fly (the QA sweep with an override.cfg:
   7 of 12 jobs SCRIPT, mp_sortie_together FAIL). So the choice must never reach headless runs: see the setting.

**Checked windowed with SEPARATE** (no SCRIPT errors, nothing but #5 and the usual exit leaks): stress_full_battle,
bench_flythrough, bench_lj_hold (benchmarks, BENCH FLOW PASS), the lounge tour (every room shot), a LASERJAGD sortie
(hunt_laser B, 200 s, cockpit view throughout), a co-op sortie (tools/sortie_test.sh -m together, both windows
SEPARATE: host and client wing PASS). Captures A/B (the bench's live-panel shot at T+8 s, same seed): 0.18% of pixels
differ, all in the FPS readout; the lounge shots look identical. No flicker, no missing meshes, no late instances
(MultiMesh writes and node moves go down the same queue, in order).

**A/B** (windowed 1280x720, NATIVE, vsync off, 30 s each, 3 interleaved runs, medians; this PC: 12 threads. NOISY: the
other helpers ran 6-14 busy Godot processes the whole time, so read the ratios, not the absolutes; "other" = frame
time minus the CPU frame, i.e. the main thread's time outside the game's own work: the render submit, the engine,
syncs):

| scene, CPU | model | fps | 1% low | 0.1% low | CPU frame mean / 1% / worst ms | other ms |
|---|---|---|---|---|---|---|
| flythrough, 1x | single | 52.4 | 20.2 | 18.9 | 12.27 / 35.6 / 40.8 | 6.82 |
| flythrough, 1x | separate | 93.4 | 23.4 | 21.4 | 8.66 / 38.9 / 42.9 | 2.04 |
| full battle, 1x | single | 107.4 | 61.7 | 52.3 | 4.88 / 11.0 / 29.6 | 4.43 |
| full battle, 1x | separate | 219.2 | 83.2 | 66.2 | 3.29 / 10.2 / 23.9 | 1.27 |
| LJ hold, 1x | single | 98.3 | 53.2 | 49.8 | 5.99 / 13.2 / 32.1 | 4.18 |
| LJ hold, 1x | separate | 207.6 | 72.9 | 60.3 | 3.81 / 12.8 / 34.1 | 1.01 |
| flythrough, 2x 8 thr | single | 34.6 | 15.7 | 15.1 | 23.50 / 56.6 / 60.6 | 5.43 |
| flythrough, 2x 8 thr | separate | 37.2 | 12.5 | 11.6 | 24.75 / 76.5 / 82.2 | 2.16 |
| full battle, 2x 8 thr | single | 35.8 | 20.5 | 17.4 | 22.11 / 44.7 / 86.6 | 5.79 |
| full battle, 2x 8 thr | separate | 46.8 | 23.3 | 22.1 | 19.07 / 44.7 / 92.2 | 2.27 |
| LJ hold, 2x 8 thr | single | 23.4 | 15.9 | 14.3 | 36.24 / 61.8 / 111.8 | 6.49 |
| LJ hold, 2x 8 thr | separate | 24.4 | 15.8 | 14.4 | 38.71 / 69.8 / 134.5 | 2.30 |

("2x 8 thr": `--cpu-scale=2.0` and the process held to 8 threads, the laptop sim.) An earlier, quieter pair (15 s,
the full battle): single 147-165 fps, separate 273-306 fps. **Reading:** the main thread's render submit and
engine time drops from 4-7 ms to 1-2 ms a frame in every case (that's the win: it's now the render thread's). Where
the game's own CPU work isn't the whole frame (1x) that's ~2x the frames and better lows. Where the game's work is
the wall (the laptop sim, ~23-36 ms a frame of script) the gain is that same ~3-4 ms: +3% to +30% fps, the lows
flat, one worse (fly-through 1% low 15.7 -> 12.5 with the PC this contended: the extra thread competes for cores
other processes held). The game's work itself doesn't get cheaper (the CPU frame is the same within noise).

**The setting** (SETTINGS > GRAPHICS & PERFORMANCE > RENDER THREAD: SINGLE / SEPARATE, in the SIMPLE menu too).
The engine reads the thread model only at startup, so the pick is written to Godot's **override.cfg**
(`[rendering] driver/threads/thread_model`): in the project folder when run from source (res://: that checkout only,
e.g. the Play copy; helpers' worktrees have their own folders, so it never reaches their headless runs), beside the
executable when exported. Untracked (.gitignore). The row says RESTART while the pick isn't what's running, and the
hint says it applies at the next start (and what's running now). Tests write a test-folder copy instead (menu-gfx
steps it and checks). `--render-thread` on the command line beats the file (the A/B; perf_guard now passes
`--render-thread safe` by default, `--render-thread separate` has its own baseline key). A headless run that still
starts separate warns.
**AUTO-CONFIGURE** recommends SEPARATE (applied at the next start) when the single-thread CPU side can't hold the
target's top rung (the monitor's refresh or the FPS CAP): the laptop and weak-PC cases in tools/autoconfig_unit.gd;
never on a PC that already holds it (desktop at 60 Hz) and never back to SINGLE.
**Default: SINGLE** (project.godot unchanged). The data says SEPARATE is the faster choice everywhere it was
measured, but: Godot calls it experimental; it costs the MultiMesh smoothing above 60 fps; and a project.godot default
of SEPARATE would put every helper's headless QA run on the broken dummy path (#6) unless every tool passed
`--render-thread safe`. Next: the Developer tries SEPARATE on the laptop (75 Hz); if it plays clean, either make
AUTO-CONFIGURE's pick the norm or flip the default (project.godot `rendering/driver/threads/thread_model=2` plus
`--render-thread safe` in qa_sweep / sortie_test / the other headless tools).

## AUTO-CONFIGURE over-picked on the laptop (2026-10-23): resolution and the "GPU" knobs' CPU

The Developer's laptop (i7-7700HQ / GTX 1060, 0.6.8 export, 75 Hz screen), `F:\NDIV Backups\benchmarks\bench_2026-10-23_*`:
the two passes ran in a **1280x720 window** (11-45-00 RETRO 48.6 fps, CPU 14.3 ms, GPU 7.8 + 0.5; 11-45-59 the NATIVE
probe 46.5 fps, GPU 13.2 + 0.7), the applied CUSTOM pick (FULL WINDOW, MSAA 2X, MODEL DETAIL FAR, SWARM ZOOM HIGH,
BUILDINGS FAR, SCREENS HIGH, SKY HIGH, CPU knob LOW) was then played **maximized at 1920x1009**: 33.2 fps, 1% 16.8,
CPU 21.7 ms (process pass 5.6 against 2.8; the `model` section 3.15 against 0.54), GPU 16.8 + 1.1. POTATO there: 52.9 fps.

**Cause 1, resolution.** Every pass's GPU was fitted and every pick predicted in the window the passes flew in
(`env.window` = the root's size at decision time). The laptop's window was 1280x720 then (likely because every
graphics change, the passes' trial settings too, ran `Game._apply_display`, which set WINDOWED over a MAXIMIZED
window and so un-maximized it), and the game was played at 2.1x the pixels. The old reference costs also had no
window term at all: RETRO and POTATO's world views are fixed sizes, so they "cost" the same at any window, yet the
laptop's four files need ~2.2 ms per window megapixel (the cockpit is drawn at the window's size, MSAA included).
**Fix:** each pass records its own window (FpsBench summary `window`); the fit uses each pass's own size; the pick is
predicted at the play size (`AutoConfig.play_window`: BORDERLESS / FULLSCREEN the screen; WINDOWED the window
maximized (usable screen minus the title bar) unless it's already that big; tests: this window or
`--autoconfig-play=WxH`). Reference costs re-derived from the four files: `G = 2.7 + EXTRA + 2.24 x window MP +
2.09 x world MP x AA_K` (all four within 0.15 ms: 8.33 / 13.88 / 17.82 / 6.10 predicted against 8.33 / 13.88 / 17.96 /
5.96). The results screen shows `RESOLUTION  MEASURED 1280x720  PREDICTED FOR 1920x1009 (...)`. And
`_apply_display` now leaves a maximized window maximized under WINDOWED.

**Cause 2, the "GPU" knobs' CPU.** The logic took the CPU side as fixed (one number, from the freest pass, scaled
only by EFFECTS & ANIMATION) and spent the GPU on MODEL DETAIL, SWARM ZOOM, BUILDINGS and SCREENS as if they were free
for the CPU. Two things were missing:
- **Ticks per frame.** A frame runs 60 / fps physics ticks (at most 2 with heavy ticks, FrameGuard). The laptop's tick
  is ~9.3 ms (physics 11.50 ms at 1.235 ticks a frame), so 1 ms of per-frame work costs ~2.2 ms of frame: the CPU
  side is now `F = X + tick x ticks(frame)`, solved for the frame (`op_frame`), the target rung checked with the
  rung's own tick count. The bench summary carries `process_ms`, `physics_ms`, `ticks` (and the report line
  "physics ticks ... (N ticks a frame)").
- **A CPU cost table** (`CPU_PROC`, `CPU_RENDER`, laptop ms a frame, scaled to another CPU by its tick / 9.3):
  MODEL DETAIL potato 0 / low 0.3 / retro 0.6 / FAR 2.4 / FARTHEST 3.0 at a 1009-line world view, x clamp((lines -
  400) / 609, 0.12, 1.5); SWARM ZOOM 0 / 0.2 / 0.5; VIEW 0 / 0.2 / 0.4; VEGETATION 0 / 0.15 / 0.25 / 0.4; BUILDINGS
  0 / 0 / 0.05 / 0.15; SCREENS 0 / 0.05 / 0.1 / 0.15 / 0.25 (x4 in COCKPIT VIEW CLASSIC); and the window itself,
  0.003 ms a line over 720 (HUD / cockpit at its size). Under the top rung (CPU-bound) the knobs may add only 1% of a
  frame over their floor (LOW's knobs), never past the target rung; holding the top rung, up to its frame.
  TICK_K (the CPU knob on a tick) from the laptop: STANDARD 9.31, LOW 8.90, POTATO 9.13 ms.

**Measured on the i5-12400** (fly-through, headless `--fixed-fps 60`, and windowed with `--cpu-scale=2.5`; the PC
had 10-28 other helpers' Godot runs on it, so the timings are noisy and the counts are what's solid). New in the
bench: `TSF poses N a frame full, M crude` (MechModel.poses_full / poses_crude). Poses go with the world view's
height, not MODEL DETAIL's distances: 1.4 full + 0.5 crude a frame at 480 lines (RETRO, FARTHEST alike), 2.9 + 0.0
at 1009 lines (SHORTEST, STANDARD, FAR, FARTHEST alike), 1.6 at 1009 lines with the CPU knob LOW (its px 1.6), 1.0 at
POTATO; the `model` section 0.80 -> 1.04-1.09 ms (480 -> 1009 lines). The process pass 3.36 (RETRO 480) / 3.46-3.67
(1009 lines). The laptop's own 3.15 ms `model` (5.8x RETRO's) did **not** reproduce here (windowed 90 s, vsync on
and off: 0.6-0.8 ms; vsync on slowed every section ~30% alike), so the MODEL DETAIL row is calibrated to the
laptop's files, conservatively (it predicts the NATIVE probe at 41 fps against the measured 46.5).

**The model against the laptop's four runs** (tools/autoconfig_unit.gd `laptop_real`, from the two 1280x720 passes
only): RETRO 1280x720 48.6 predicted / 48.6 measured; the NATIVE probe 41.1 / 46.5; the old pick at 1920x1009 36.6 /
33.2 (played with VSYNC on); POTATO at 1920x1009 55.7 / 52.9.

**The laptop's new pick** (from those passes, for 1920x1009 at 75 Hz): RENDER RESOLUTION RETRO (854x480) with MSAA
4X, MODEL DETAIL STANDARD, SKY HIGH, VIEW 14 KM, VEGETATION 2.6 KM, SWARM ZOOM OFF, BUILDINGS STANDARD, SCREENS LOW,
EFFECTS & ANIMATION LOW, gore / particles REDUCED, RENDER THREAD SEPARATE; target 40 fps, **predicted 49.3 fps**
(CPU side 20.3 ms; GPU 11.2 of a 13.2 ms limit). No FAR / FARTHEST, no SWARM ZOOM HIGH. (POTATO measured 52.9; the
old pick 33.2.)

**Validation on this PC** (the flow from the menu, windowed, 15 s passes): `--cpu-scale=2.5` on the loaded PC made a
~17 ms tick (slower than the laptop): 1280x720 and 1600x900 both pick POTATO all round (target 0, ~22 fps). Pixel
scaling, from the 1280x720 run's passes (SHARP 8.06 ms, LIGHT 4.50 ms, fit a 0.81 / b 0.32): predicted at 1600x900
SHARP 9.0 ms (measured there 8.19) and the NATIVE probe 10.7 ms (measured 9.99); the old model would have predicted
SHARP's 1600x900 at 8.06 and NATIVE's with no window term at all. Unscaled (tick 6.2 ms, about the laptop's), passes
at 1280x720, `--autoconfig-play=1920x1009`: RETRO + MSAA 4X, CPU knob LOW, 60 fps target, predicted 69 fps.

Open: the passes are 45 s of the 90 s route (the laptop's heavy `model` frames were at T+50-90 s in the 90 s runs;
headless here the second half posed no more machines). If a 90 s pair on the laptop still reads 5x the `model` time
of the 45 s passes, the passes should fly the whole route.

## The native swarm: the host's per-creature step in C++ (2026-10-25)

The Developer approved the port for the weak PCs (docs/native_swarm.md has the line drawn, the switch, the parity
test and the build). `update()`'s loop, `_behave` with its movement / steering / targeting / state machine, and the
separation run in C++ (`native/swarm`); the rare branches (an attack starting, a leap, a swing, a contact, a chunk
migration, a grid cell change) are the GDScript's own functions called back. The attention budget's pass stays
GDScript: measured at 0.012-0.015 ms a frame (4 passes a second), not worth porting. Default since the parity suite
passed: `--swarm=cpp` (`--swarm=gd` the old step).

**Parity:** `--swarm-parity` (the C++ step shadows every think and separation pass on the same state, compared field
by field, exactly): the two stall-report sorties, the three soaks, a LASERJAGD (B), a LASERJAGD (NEW) with its hold,
the Destroyer-class forest / crowd scenes, the Laser-class march, NOE over Grapplers and the hold-wave bench: about
4.2 million thinks compared, 0 divergences (about 4 % of thinks call back into GDScript and are its own code).

**Measured** (i5-12400 / RTX 4090, the machine shared with other sessions' runs; `--fixed-fps 60 --prof --cpuprof`,
headless unless said; "swarm tick": the host's swarm update after activation, i.e. the attention pass, the step, the
separation and the animation step, per tick; gd then cpp back to back):

| Benchmark | | swarm tick | stepped / tick | CPU frame mean | fps | 1% low fps |
|---|---|---|---|---|---|---|
| STRESS: SWARM (60 s; ~30 broken off, the streams mostly in their masses headless) | gd | 0.89 ms | 20 | 4.50 ms | 195 | 75 |
| | **cpp** | **0.28 ms** | 17 | **3.82 ms** | **225** | 79 |
| LASERJAGD HOLD WAVE (bench_lj_hold, 60 s, ~90-100 broken off) | gd | 0.70 ms | 19 | 8.55 ms | 104 | 43 |
| | **cpp** | **0.33 ms** | 22 | 8.29 ms | 107 | 44 |
| the coast `find_exact` sortie (the Developer's 41 fps case: stall_lj_coast_report's roll, the 2 s windows with 200+ broken off) | gd | 1.99 ms (19 us a creature) | 104 | | | |
| | **cpp** | **0.84 ms (7.9 us)** | 106 | | | |
| ... the whole 330 s run, the step section alone (`swarm.step`, per frame) | gd / **cpp** | 0.42 / **0.18 ms** | | | | |
| POTATO: the hold wave (60 s) | gd | 0.82 ms | 23 | 8.49 ms | 108 | 43 |
| | **cpp** | **0.32 ms** | 22 | 8.06 ms | 113 | 44 |
| POTATO: the fly-through (60 s) | gd | 0.97 ms | 23 | 10.06 ms | 89 | 41 |
| | **cpp** | **0.32 ms** | 22 | **8.66 ms** | **103** | 46 |
| POTATO fly-through, windowed 1280x720 uncapped (40 s, two pairs) | gd | | | 6.5 / 6.1 ms | 96 / 101 | 29 / 32 |
| | **cpp** | | | **5.3 / 5.6 ms** | **111 / 107** | **55 / 53** |
| POTATO hold wave, windowed (40 s) | gd / **cpp** | | | 2.68 / 2.57 ms | 196 / 201 | 80 / 84 |

The step's own cost per creature falls from ~19 us to ~8 us (what's left: the Dictionary and pilot-property reads
through the engine's API, the callbacks, the GDScript around the loop). The swarm tick is 2.4-3x cheaper; the
fly-through's worst frames (its 99th percentile, 23-27 -> 12-13 ms) halve, since the big swarm ticks were its spikes.
In the scenes where the swarm is a small part of the frame the fps gain is a few percent; on a laptop whose swarm
tick was 4-5 ms (the Developer's 41 fps) it is 2.5-3 ms a frame.

## The BEACHHEAD bluff bench's 1% low and the spikes (2026-11-04)

The rounds' trace was already native (f4c5a5d41): `weap.tr.swarm` 0.11 + `weap.tr.mass` 0.12 ms a frame in the bluff
fight, the whole physics pass ~5.8 ms. The 35.5 fps 1% low first reported was the measurement: `--prof` prints from
cockpit / zoom / main / swarm / OTHERWING every 2-10 s, and with `application/run/flush_stdout_on_print` on every print()
is a flush (~2 ms headless; a file flush in a player's build too), plus another session's import alongside. On a quiet
machine without `--prof` (`--bench-test --hitchsub --bench-spikes=18`, 60 s): **1% low 73.2 fps**, worst frame 16.6 ms.

- `--bench-spikes=<ms>` (fps_bench.gd): every frame that long as a BENCHSPIKE line (process / physics / ticks / rest,
  the sections and sub-sections in it, objects and memory added). Sections `fort_class`, `heavy_laser`, `fleet_damage`
  (their `_process`, untimed before: Fort-class 0.30-0.37 ms a frame over 24).
- `spike_hl_wing` (debug scene): the bluff fight for 30 s with 02 knocked down at 10 s, BLADES at 12 s, 03 down at 20 s.
  Story benchmarks now take their own `triggers`.
- **wing.downed**: the 5.9-12 ms frame was the wingman's own print() lines (CLEAR / UP AGAIN as it gets up, two flushes).
  All Wingman prints now go through LogBatch (one print a frame; the exit-time DOWNCALL VERDICT stays direct):
  `wing.downed` worst 5.9 -> 0.3 ms in spike_hl_wing, the same events at the same moments. Melee start (BLADES): no
  spike (`wing.ml.tick` worst 0.8-0.9 ms); `wing.melee` is split into `wing.ml.setup` / `.tick` / `.shield` + the rest.
- **OTHERWING**: its 30 log lines (the 10 s status line, phases, radio, KIA ...) now go through LogBatch too (the
  exit-time SUMMARY stays direct). `mission.sortie.helpers` is split: `mission.sortie.otherwing` (its tick),
  `.helpers` (SKY look, fire missions over), `.al_rounds` (the AL shells' chaff clouds: the next suspect for the
  one-off 13.7 ms at T+55). spike_hl_wing (30 s, `--bench-spikes=8`): at the 10 / 20 / 30 s status lines no frame
  carries `otherwing` at all (was 3.4 ms); its worst anywhere 0.9 ms; `.helpers` / `.al_rounds` never in a spike.
- bench_hl_bluff 60 s after it (`--bench-spikes=12`): `.helpers` and `.al_rounds` never in a spike, so the old 13.7 ms
  `helpers` frame was OTHERWING's prints (its tick sat inside that section). A noisy run (1% low 45 fps, frames with
  every system up at once), but single-system spikes worth a look: `mission.sortie.strains` 10.2 ms (T+6,
  StrainWatch), `weap.tracers` 20 ms / `weap.tr.mass` 8.6 ms (T+36), `mission.move_lead` 7.8 ms (T+39),
  `swarm.bl.engage` 6.2 / `swarm.act.dormant` 6.0 ms, `mission.sortie.otherwing` 3.5 ms (its own logic now, no print).
- **StrainWatch**: its STRAINS / STRAIN lines through LogBatch. The 10.2 ms was the noisy run: on a quiet one each
  event (hl_spot T+0.5, fort_spot T+6.2 / 8.3) cost 3.2 / 2.7 / 2.2 ms, its print's flush plus a little (no RADIO
  COLD under --hitchlog: its lines are preloaded). After: `mission.sortie.strains` in no spike (under 0.3 ms), the
  same events at the same moments (spike_hl_wing).
- Left (not fixed): the rest of those; a Fort-class fight's frames (`fort_class` 10 ms, `weap.tr.fort` 5 ms, `mission.advance` 7 ms); an
  intermittent early stall (T+1-2 s, every system 5-10x at once, 2 runs of 5). The 1% low swings 55-73 fps between
  runs with which events land in the 60 s.
- **The Fort-class fight** (the bluff bench re-routed round Fort-class #11 at (500, 4900), 40 s:
  `--bench-path=500:5800,900:5350,500:5500,100:5350,... --bench-duration=40`, it wakes, aims, strikes and slaps at the
  flight): `fort_class` worst 0.7-3.0 ms a frame over 24 of them (new sub-sections fort.pieces / .wake / .stab / .pick /
  .move / .state / .clouds / .toss / .cord), `weap.tr.fort` worst 0.8-1.7 ms, `mission.advance` worst 1.1-5.3 ms. The
  10-25 ms frames at T+41 in that earlier bench were not the Fort-class's own work: the dense moment of the fight
  (a Heavy Laser-class, the swarm, ~3 ms of rounds a tick) with one-off spikes elsewhere (`wing.latched` 15 ms,
  `weap.fx` 5.7, `weap.tr.hlaser` 5.2, `swarm.react` 4.0 in the forced run). Its print() lines (awake, knees, DOWN, DEAD,
  and the --fortlog ones) and OtherWing's (its 10 s status line and the rest; the exit SUMMARY stays direct) now go
  through LogBatch (`otherwing`: 2-3.4 ms frames at its 10 s lines before; worst 1.2 ms in the forced run after).

## The clinger-latch spike (2026-11-05, the Developer approved via the main build chat)

Reported: `wing.latched` 15.3 ms (wingmen 29.5, a 46.8 ms frame) at T+37 in the forced Fort-class fight, clingers on
a wingmate. Forced repros (debug scenes, `--bench-test --hitchsub --bench-spikes=8`):
- `spike_wing_latch`: the bluff fight, 4 Tank-class put on 02 at 10 s, 6 on 03 at 18 s, 3 leap at 02 at 24 s (also
  run on the route round Fort-class #11): `wing.latched` worst 0.4-0.5 ms (2.5 once). Latching itself is cheap.
- `spike_fort_latch`: fort_wing (the Fort-class striking the parked wing) + 24 Tank-class, clingers forced on: one
  11.8 ms frame, `latch.wing` 8.0 ms (main.gd _on_swarm_latched -> Wingman.set_latched) at T+1.3: the first wingmate
  SWAMPED. Timed down: knock_down's "downed_03" call 7.8 ms, all of it PilotRadio.heard(), whose FIRST call built
  its look-up of every pilot-pool line (`_pool_keys`). Not a disk load (no RADIO COLD). Any first radio line of a
  sortie paid it.
- Fix: PilotRadio.warm() builds it at PilotGen.begin_sortie (after reset). The same downing: knock_down 7.9 -> 0.4
  ms, `latch.wing` gone from the spikes, no frame over 8 ms in the run; the same events at the same moments.
- `wing.latched` now has sub-sections `wing.lt.handle / .slam / .fort / .break` (_handle_latched, _slam_dodge,
  _fort_dodge, _maybe_break).
- Not reproduced: the reported 15.3 ms itself (no wingmate went down in that run, so it was something else in that
  section; the sub-sections will name it next time), `weap.fx` 5.7 + `swarm.react` 4.0, `weap.tr.hlaser` 5.2 (all
  0.6 ms or under in these runs). That run had --hitchlog on, whose HITCH lines are prints of their own.

## The print sweep (2026-11-05)

Three of the day's spikes were one print() each (Wingman's, OTHERWING's, StrainWatch's: with
`application/run/flush_stdout_on_print` on, every print is a flush, ~2 ms headless, a file flush in a player's build).
Swept: every `print("...")` with a single string argument in the mission's scripts -> `LogBatch.out` (1440 lines, 196
files; one print a frame while a mission runs, at once outside one). Left alone: lobby / lounge / menu / chat / pool /
romance / dance / *_test.gd scripts, fps_bench.gd, hitch.gd, log_batch.gd, and print() calls with several arguments or a
non-string first argument. Exit-time lines still print (main.gd _exit_tree flushes, then LogBatch prints directly).
Checked: all 196 load and compile in the project (autoloads present), spike_hl_wing runs clean with its log lines. Not
yet A/B'd: another Godot was running alongside (CPU 87%), so the bench numbers that evening were noise.

## The Fort-class's round test in C++ (2026-11-05)

`FortClass.trace_all` (every round of every gun, every tick; 24 Fort-class on BEACHHEAD) was the largest piece of
`weap.tracers` left in GDScript. Moved to the swarm's GDExtension as its own class, `FortTrace`
(native/swarm/src/fort_trace.cpp): trace_all's world-space skip (`FortTrace.skip`) and trace()'s quick reject, leg /
knee / HIDE-sphere tests (`FortTrace.trace`, returning best / code / seg for the GDScript to rebuild the same
`[what, point]`). Geometry3D's get_closest_point_to_segment, segment_intersects_sphere and
get_closest_points_between_segments are the engine's 4.7.2 code copied line for line; every float type is the
GDScript's (Vector3 maths in float, best and the 75 / 2.6 / 2.2 limits in double). Stays GDScript: the caches
(`_tr_xi`, `_tr_kf`, `_tr_lr`, the per-tick skip spheres), the nearest-of-all pick, the lerp to the hit point. Native
with the native swarm (the default); `--fort-trace=gd` or `--swarm=gd` the GDScript (the old code, unchanged).

**Parity** (`--fort-trace-parity`: both on every call, compared exactly: what, point bit for bit, which Fort-class;
`--fort-trace-fuzz=N`: N random segments a frame through and round them): fort_pair with `--fort-sever=L0@1,L1@1`
(two, legs severed, later shot to death) 87,125 traces / 24,855 hits (hide 15,204, knee 4,338, leg 5,313), 0 different;
fort_legs (the same cuts) 87,120 / 25,497, 0 different; bench_hl_bluff round Fort-class #11 (real rounds + fuzz 20,
24 Fort-class) 106,770 / 14,199, 0 different. PASS.

**Measured** (bench_hl_bluff, `--bench-path=500:5800,...` round #11, 40 s, `--bench-test --hitchsub --cpuprof`,
back to back, other sessions' Godots running alongside):

| | `weap.tr.fort` ms/frame |
|---|---|
| GDScript (`--fort-trace=gd`), two runs | 0.214 / 0.193 |
| **native**, two runs | **0.157 / 0.104** |

In-process A/B, the same frame (`--fort-trace-fuzz=1 --fort-trace-micro`, 2000 segments x 3): a call well clear of
them all (the skip only) 4.7-5.3 -> 1.3-1.4 us; a call through and round them 9.7-10.0 -> 3.0 us. `fort_class`
(_process_body) untouched: 0.27 ms/frame over 24; its listed sub-sections fort.stab 0.054, fort.pieces 0.027,
fort.move 0.027, the rest each under the top 80 (most of it the 23 asleep ones' idle frames and the laps). What's left
of `weap.tr.fort` is the GDScript call itself (~1.3 us a round); a next step would be one native call per tick for
all the rounds (a bigger change to weapons.gd's loop, since a hit can sever a leg before the next round).


## The tracers' pass in C++ (2026-11-05)

`Weapons._move_tracers` (`weap.tracers`, ~1.4-1.7 ms a physics tick on the BEACHHEAD hold, ~65 rounds in flight) was a
GDScript loop over Dictionary rounds with a dozen per-round tests. Now ONE native call a tick flies every round that
only flies: `TracerCore` (native/swarm/src/tracer_core.cpp, the swarm's dll) keeps a mirror of each round's flight
numbers (index for index with `_tracers`) and, from the last round down in the loop's order, does gravity and the step,
`Swarm.trace` / `_trace_mass` (SwarmCore's own C++, called directly: the same calls, the same "pos" writes), the
quick rejects of every other test (the clingers, the slug's crack, the buildings' cells, the trees' cells
(`Props.trace_tree`'s walk, its count kept), the Fort-class's skip spheres (`FortClass.sk_refresh`, now built before the
rounds fly), the Heavy Laser-class's spheres, the army's grid, `mass_strike`'s coarse grid / footprints, the ground),
`Terrain.height` (ported; exact on every check), and the streak (`_place_streak`). The first round that hits or MIGHT
hit anything, or needs a test only the GDScript has, is handed back: its pos / vel / life / age written to its
Dictionary, `_tracer_step` (the old loop body, moved into its own function, unchanged) runs it on the state the earlier
rounds left, and `resume` goes on after it. So every consequence (damage, gore, sounds, randf, AP penetration, the
screen, removals) is the GDScript's, in the same order; a reject "on the limit" (a millimetre's band) hands over. The
Dictionaries stay every round's record; a round that only flew keeps pos / vel / life / age in the mirror until its
next hand-over (written back to all of them if the GDScript loop takes over). `Swarm.hit_cause` is set as the last
round left it before each hand-over and at the end.

Stays GDScript: every hit and its consequences; the rare tests (`Prologue.step_round` marker rounds, the screen,
`--glog`); maps / modes the pass doesn't run on (the Hive's tunnels, the plywood targets, `--prof`, `--trace-parity`,
clients without the native trace): the old loop. `--tracers=gd` or `--swarm=gd`: the old loop. `--tracer-stats`: why
rounds were handed over (TRACER STATS at exit).

**Parity** (`--tracer-parity`: the GDScript loop runs; before each round the native pass predicts it on the same state;
a round it would fly alone must come out of `_tracer_step` with the same pos, vel, life, age, streak transform, hit
cause and tree-trace count, having done nothing else (no branch, no cache built: `_tq`); the mirror checked against the
Dictionary every round):

| scene | rounds compared | flown natively | handed over | different |
|---|---|---|---|---|
| bench_hl_hold | 223,683 | 215,286 | 8,397 | 0 |
| bench_hl_bluff | 87,263 | 73,811 | 13,452 | 0 |
| fort_wing_free (the wing firing at a Fort-class, 40 s) | 100,286 | 86,647 | 13,639 | 0 |
| slug120_range (120 mm slugs, AP through bodies) | 55 | 32 | 23 | 0 |
| fort_pair | 0 (its `fort_fire` triggers call `trace_all` directly; no rounds fly) | | | |

`Terrain.height`'s port: equal to the GDScript's on every flown round checked. slug120_range's SLUG CHECK lines (incl.
the pre-existing "slug 1 destroyer alive" FAIL) are identical with the old weapons.gd, the parity loop and the native
pass.

**Measured** (bench_hl_hold, `--headless --fixed-fps 60 -- --debug-scene=bench_hl_hold --bench-test --cpuprof
--hitchsub`, old weapons.gd and new interleaved; one other session's Godot running throughout; the first old run
overlapped a release dll build and is left out):

| | `weap.tracers` ms/frame | physics pass ms/frame |
|---|---|---|
| old, runs 2 / 3 | 1.660 / 1.397 | 4.870 / 4.189 |
| **native**, runs 1 / 2 / 3 | **0.535 / 0.517 / 0.471** | **3.758 / 3.677 / 3.251** |

Of the new 0.47-0.53: `weap.tr.native` 0.20-0.23 (the native pass itself, ~3 us a round: the swarm grid walk through
the Dictionary API and the height's engine sins), the rest the ~2.4 rounds a tick handed to the GDScript (real hits,
rounds coming down into a formation's mass, the ground) and the sparks / puffs. Hand-over reasons on the hold
(`--tracer-stats`): mass_strike candidates ~3.8k, the ground ~3.1k, swarm hits ~0.5k, of ~200k round-steps.

**On master after the merge (4bb488f99, 2026-11-05):** `--tracer-parity` on bench_hl_hold: 207,022 rounds compared,
198,637 flown by the native pass alone, 0 different. Timing, `--tracers=gd` / native interleaved (four other sessions'
Godot runs alongside, so the whole-pass numbers are noisy): `weap.tracers` 1.63 / 0.72 ms and (a loaded run) 4.47 /
0.69 ms a frame. The native pass stays ~0.7 ms however busy the machine is; the GDScript loop balloons under load.


## The Laser-class's sight and the wing's BETA grid in C++ (2026-11-05)

Measured first (bench_hl_bluff, ~1,800 BETA awake, 7 AI TSFs, `--cpuprof --hitchsub`, new sub-sections): `wing.vertical`
~0.48 ms a frame (worst 2.5-3.3) was nearly all `wing.v.ceil` (0.37-0.41: `LaserNet.feet_both` every 0.25 s per machine, the
look-ahead `feet_ceiling` at NOE speed), and that was `ln.ceil`, `_ceiling`'s loop over every site: a 128-sample sight
trace per Laser-class site in GDScript (`ceiling_from`), 0.69-0.80 ms a frame with the player's own ceiling. `shooter_at`
(`wing.v.shooter`, `ln.mask`, `ln.burn`), `floor_at` (`wing.v.floor`) and HAF (`wing.v.haf`) never ran in the bench (no
machine above the line). `wing.shoot` ~0.27: the target pick (`wing.sh.pick`, all of `_pick_target` with `_fort_pick` /
`_hl_pick`) only ~0.04 of it (`wing.pick.pool` 0.013-0.021, `wing.pick.score` 0.021-0.027, `wing.pick.sight` 0.002,
`wing.pg.build` 0.007); the rest is the aim and the guns after the pick (not touched here).

**What moved.** `LaserSight` (native/swarm/src/laser_sight.cpp): `ceiling_from`'s trace, envelope and range fade (`ceil_one`,
and `ceil_all`: every site in one call from `_ceiling`), and `near_d`. Same doubles in the same order; the height field's
float32 samples; the sample fractions' sin, `exp`, `tan` and `smoothstep` are the engine's (UtilityFunctions; the sins worked
out once per sample count). The height field is the one `ceiling_from` reads (`_cover` or `Terrain.heights`, bilinear), not
`Terrain.height` (the trace never used it). Stays GDScript: the chaff (`Game.chaff.blocks`, applied after the trace, a pure
query), which ceiling is which (`_ceiling`'s confirmed / unreported / ops / Heavy Laser-class choice), `floor_at`'s curve,
`masked_line`, `shooter_at`'s choice and cache, every firing decision and radio call. `WingGrid` (src/wing_grid.cpp):
`Wingman._pg_fresh`'s rebuild and `_pg_near` / `_pg_nearest`, a mirror of the GDScript grid.

**Why not the swarm's own grid for the pick (as first planned).** The pick's pool comes from the wing's 150 m grid, rebuilt
every 15 ticks: a creature's cell can be 15 ticks old, a newly woken one isn't in it till the rebuild, and each cell lists
`_active`'s order. The swarm's 32 m grid (`_grid`, `_gput` / `_gdel`) is live and keeps its cells in swap-remove order. Asking
it would change which creatures make the pool, and its order: the PICK_CAP sample (`randf` and an even stride over the
pool), the order `screened` is asked in (its cache and counters) and every tie between equal scores (`>`: the first wins)
would differ, so the chosen target would. The mirror keeps the exact pool instead (same membership, same cells, same walk,
the same float `distance_to` test), so the pick is the same pick; the scoring, the screen and the sight traces are untouched.

**Flags.** `--laser-sight=gd` / `--wing-pick=gd` (or `--swarm=gd`, or no dll): the GDScript (the old bodies, kept as
`_ceiling_from_gd`, `_near_d_gd`, `_pg_near_gd`, `_pg_nearest_gd`). `--laser-sight-parity`: every call runs both, compared bit
for bit (LASER SIGHT PARITY at exit, LaserNet._exit_tree). `--wing-pick-parity`: both grids built, every query compared
creature for creature in order (WING PICK PARITY at exit, main.gd). Neither depends on the native swarm step's state, so
both run on clients as on the host (`--swarm=gd` still turns them off, as FortTrace). `--cpuprof-all`: every CPUPROF
section printed, not the top 80 (the small `wing.pick.*` ones fall off the end). New Hitch sub-sections: `wing.v.ceil`,
`wing.v.hop`, `wing.v.haf`, `wing.v.shooter`, `wing.v.floor`, `wing.sh.pick`, `wing.pick.pool` / `.score` / `.sight`,
`wing.pg.build`, `ln.ceil`, `ln.burn`, `ln.mask`.

**Gotchas.** `_sites_pk` (the sites, packed for the native call) is rebuilt in `_place`, the only writer of `sites`: a new
writer of `sites` must rebuild it too (`_ls_ceils` / `near_d` only re-pack on a size change). The ceiling's shaping numbers
(max_range, earth_k, far_from, far_elev, near_skim_r) and the height field are passed on every call (stories change them
mid-mission; a breached wall rewrites `_cover`), so nothing native can go stale. A change to `ceiling_from`'s / `envelope`'s /
`near_d`'s maths, or to the `_pg` grid, needs the C++ changed too (and the parity run).

**Parity** (0 different everywhere):

| scene | LASER SIGHT (traces compared) | WING PICK (rebuilds / queries / creatures compared) |
|---|---|---|
| bench_hl_bluff | 63,729 | 224 / 7,532 / 254,820 |
| bench_hl_hold | (no Laser-class sight asked) | 227 / 8,747 / 329,792 |
| bench_lj_hold (LASERJAGD hold wave, the nest down) | 54 | 227 / 6,740 / 22,962 |
| laser_herd (four Laser-class in a herd, hovering over the ceiling, 40 s) | 1,162 | (no wing) |
| seawall_ridge_lasers (the tech sources' sight checks, 40 s) | 5,425 | (no wing) |

**Measured** (`--headless --fixed-fps 60 -- --debug-scene=<scene> --bench-test --cpuprof --hitchsub`, old = `--laser-sight=gd
--wing-pick=gd`, interleaved old / new; other sessions' Godot runs on the machine; ms a frame, worst in brackets):

| bench_hl_bluff | old 1 / 2 / 3 / 4 | **new 1 / 2 / 3 / 4** |
|---|---|---|
| `wing.vertical` | 0.478 (2.5) / 0.490 (2.7) / 0.486 (2.9) / 0.460 (3.3) | **0.114 (0.7) / 0.104 (0.2) / 0.119 (0.3) / 0.110 (0.3)** |
| `wing.v.ceil` | 0.393 / 0.411 / 0.406 / 0.372 | **0.027 / 0.024 / 0.024 / 0.027** |
| `ln.ceil` (wing + player) | 0.769 / 0.783 / 0.795 / 0.694 | **0.040 / 0.038 / 0.036 / 0.040** |
| `lasers` (the player's LaserNet tick) | 0.484 / 0.469 / 0.496 / 0.434 | **0.173 / 0.171 / 0.163 / 0.171** |
| `wing.shoot` | 0.278 / 0.256 / 0.281 / 0.264 | 0.272 / 0.253 / 0.277 / 0.243 |
| `wing.sh.pick` | - / 0.038 / 0.042 / 0.040 | 0.034 / 0.034 / 0.034 / 0.035 |
| `wingmen` | 1.570 / 1.497 / 1.556 / 1.565 | **1.301 / 1.110 / 1.179 / 1.075** |
| physics pass | 4.923 / 4.715 / 4.937 / 4.965 | **4.245 / 3.988 / 4.059 / 3.903** |

(run 4 with `--cpuprof-all`: `wing.pick.pool` 0.013 -> 0.009, `wing.pg.build` 0.007 -> 0.003, `wing.think` 0.123 -> 0.087.)

| bench_hl_hold (no Laser-class sight) | old 1 / 2 | new 1 / 2 |
|---|---|---|
| `wing.pick.pool` | 0.021 / 0.022 | 0.014 / 0.012 |
| `wing.pg.build` | 0.007 / 0.008 | 0.004 / 0.003 |
| `wing.think` (its scan: `_pg_near` / `_pg_nearest`) | 0.136 / 0.135 | 0.096 / 0.087 |
| `wing.shoot` | 0.211 / 0.212 | 0.215 / 0.177 |
| `wingmen` | 1.013 / 1.010 | 0.983 / 1.044 (one 14 ms outlier frame) |
| physics pass | 3.853 / 3.981 | 3.974 / 3.998 |

So: the sight trace was the whole of `wing.vertical`'s cost and its spikes (0.48 -> 0.11, worst ~3 -> 0.3 ms) and two thirds
of the player's own LaserNet tick; the physics pass on the bluff ~4.9 -> ~4.0 ms. The grid saves ~0.04-0.05 ms a frame
(the pick's pool and the think's scan), within the noise of `wingmen` on the hold. What is left of `wing.shoot` (~0.2 ms) is
the aim and the guns after the pick (`_shoot`'s body: arcs, `iff_scan`, `_fire_mg_pylon`, the rounds), the next thing to
profile if the wing is to get cheaper; the pick's own scoring loop is ~0.02.

## Finding for the Performance Agent chat (THE SEAWALL playtest 2026-11-08, not fixed here)

The Developer's "big fps hitch here" at T+10:14 (report in player-debug_2026-11-08_15-36-59.txt): one 652 ms frame, at the moment `SORTIE 614.4 allies ashore: a10 (3 groups)` fires (THE SURGE's "ally_spawn" a10 cue, 25 s in). The three A-10 mechs are built at runtime then; prewarming them at load (their models and materials) is the likely fix.

**FIXED 2026-11-08** (`Allies.prewarm_mechs`, called from `StorySortie._prewarm_allies_later`): the first A-10 baked its part meshes on the cue's frame. Built once in the load instead (~455 ms of loading). Measured on sw_surge_prof, the cue's `spawn_group` calls: 819 ms -> 13 ms (`--nomechwarm` = the old way; the "allies ashore" log line now prints the ms). Headless, so a first-draw pipeline compile of the A-10's materials is not covered by that number.

**The 258 ms hitch at T+11:19, same playtest, FIXED 2026-11-09:** 90 s into THE SURGE, on the "heavy_go" cue: `spawn_held_heavy` read the Heavy Laser-class's VAT pack, albedo and far mesh off the disk and generated its warning sound on the cue's frame, and the warm-up had never drawn it. `HeavyLaser.prewarm()` does that in the load, `HeavyLaser.warm_items()` adds its pipelines to `main._warmup`, and the sound is shared. Measured headless (sw_surge_prof at t 85, the cue's call, two runs each): 140 / 115 ms -> 1 / 1 ms (`--nohlwarm` = the old way). The rest of the 258 ms is presumably first-draw GPU work, which the warm-up now covers but headless can't time.

**The 383 ms hitch at T+7:51, OPERATION: BEACHHEAD playtest, FIXED 2026-11-09:** on the "heavy_raise" cue. Each Fort-class's `_build_track` re-read the 4096 px albedo and every vertex (105-130 ms each, three of them), and the Heavy Laser-class's pack came off the disk on the cue's frame. The track is worked out once (`FortClass._track_once`, by the Fort-class already on the map at load), `HeavyLaser.prewarm()` runs for any mission with "heavy_ship". The cue's call, windowed: 544 ms -> 4 ms (debug scene `beachhead_heavy_raise`).

## THE SEAWALL, the Developer's playtest 2026-11-09 (note for the Performance Agent)
"big fps hitch when spiked": a 2632 ms frame at T+18:05 as a Fort-class's tail spike took the player (report player-debug_2026-11-09_03-42-03.txt, the last one). Also `scripts/laser_kill.gd:500` calls `instance_geometry_get_shader_parameter` every frame during a Laser-class kill replay (Godot's warning: forces RenderingServer syncs). Not touched here.

"this herd right here is probably too dense, fps dropped" / "fps 29" (THE SEAWALL, T+17:14 to T+17:52, report player-debug_2026-11-09_04-52-26.txt): 60-90 ms frames every few seconds with up to 548 BETA behind the wall and tier 4-5 waves on the beach. Formation footprint widened (same numbers); the rest is for the Performance Agent.

## Full audit of what's new since 2026-11-09 (2026-11-12, the Developer: "do a full performance audit of everything new added and how well the hive beach and seawall missions run")

~400 commits since the last pass: the Gekishin (F-4) as everyone's machine, BATTLE EFFECTS, LIGHT SHAFTS, MATERIAL DETAIL, the clean image
(SMAA / FSR / TAA), BETA CLARITY, the damage hologram, Fort-class collision, the A-10's barrels, BEACHHEAD's gate rework, THE TRUNK's routes.
Each graphics pass measured its own GPU cost at the time (all within noise); this pass looked at the CPU, the hitches and the missions.

**Headless benches** (`--headless --fixed-fps 60 -- --debug-scene=<bench> --bench-test --cpuprof --cpuprof-all`, physics ms a frame):

| bench | physics | notes |
|---|---|---|
| bench_hl_bluff (BEACHHEAD) | 3.91 | was ~4.0 on 2026-11-05: no regression |
| bench_hl_hold (BEACHHEAD) | 3.72 | the 41 ms frame at t=28 is six `ally_order` cues naming groups this bench never spawns: `push_warning` costs ~6 ms each (its script backtrace). Not in a real run |
| bench_hl_gate (BEACHHEAD's new gate) | 3.03 | clean |
| bench_trunk_fight / core / foundry (the hive) | 3.73 / 2.91 / 1.40 | clean; earlier 17-24 ms worsts were other sessions' runs on the machine (none in a quiet rerun) |

**THE SEAWALL** was the one that had grown. Surge (sw_surge_prof, from 150 s): ~+2.6 ms a tick since 2026-11-08, mostly content (more
Fort-class, waves along the whole wall), but `swarm.mf.repin` x7, `swarm.wall` x5. Breach (new preset: story beat town_breach, from 120 s,
the Developer's "fps 29" state): ~7.9 ms a tick. Fixed (dec8073b4, 26fdd7ef1):
- `Swarm._repin`: the whole-formation far box written every 10th tick, as the step writes it (~30% off each call).
- `FortClass._pick`: `root()` (a posed bone) per allied unit in `in_reach`: ~1 ms a pick. Once a pick, distance first: 0.39 -> 0.06 ms a tick.
- `SeawallSite._fort_wall`: the two all-segment walks every 4th tick per Fort-class, staggered; the acid every tick on the cached face: 0.43 -> 0.16.
- `SeawallSite.swarm_pass`: the skip a read-only end tick; an empty grid cell's BETA skip by their real margin. ~1.36 -> ~0.86 (noisy).
- Breach physics ~7.9 -> ~7.4 ms a tick on a busier machine (the cockpit's fixed cost +9% that run).

What's left in the breach is the Tank-class on the wall: 225-290 of them a tick through `swarm_pass`'s climb / walkway branch at ~6 us each
(`_lift` ~2 us of it, `Terrain.height` 0.8). The swarm's own step still moves them and this pass overrides, so a far-LOD here would let the
step's move show between passes: left alone (the Developer still tunes that behaviour). A native port of the pass is the real fix if needed.

**The wall's pass in C++ (2026-11-12, later; the Developer: "do the tank class climbing and walking wall to c++, dress it up a bit"):**
`SeawallSite.swarm_pass` is `SwarmCore.wall_pass` (native/swarm/src/wall_pass.cpp, docs/native_swarm.md) with the native step;
`--wall-gd` the GDScript one. Breach (sw_breach_prof, from 100 s, 40 s): `swarm.wall` 1.33 ms a frame on the GDScript pass,
0.32-0.35 on the native one (worst 1.2-3.9 ms; a first native run's 0.57 / 18 ms was one rare event: a later run of the same build
didn't repeat it). With `--prof`: a Tank-class on the walkway ~1.8 us a tick (was ~6), climbing ~2.0, leaping ~2.2; a creature
pressed to a face and not moved since is now tested first (three reads, no more). The same change gave the Tank-class on top their
own roles (a gun, the land edge and a leap into the city, or a prowl first; their own line and pace): seawall_site.gd `_tank_top`.

**The Developer's BEACHHEAD report (2026-11-12, 8 notes, i5-12400 / 4090, 1440p MSAA 4X):** the "fps drop here" at T+7:07 was a 373 ms
frame as the relief flight came inbound: `ReliefFlight.prewarm` built its machine without `Livery.as_ai` (the AI's markings, 2026-11-11),
so the first relief machine baked its livery on the spawn's frame (relief.machines 470-520 -> ~21 ms, baa74ef87). The 36-55 fps in the
hold with the relief on station: no one cause (headless the same state is ~8 ms of CPU a frame: wing 1.0, mission 0.9, swarm 0.8, army
with the A-10s 0.7; the graphics' scripts under 0.5 ms and their draw submission 0.4 ms); other sessions' Godot runs were using ~40% of the
CPU while measuring. The first F3 (68 + 70 ms in the report) didn't reproduce at a 1440p world view with a warm shader cache.

**Hitches:**
- A death in the seat compiled its pipelines on the frame (CockpitDeath built its stinger, acid, sparks, burn layers then). With an empty
  shader cache (a fresh APPDATA) an 81-93 ms render stall three frames after an impale; gone with `CockpitDeath.warm_items` / `warm_canvas`
  in main._warmup (windowed, 2 runs each, `--nodeathwarm` = old). Likely the 2026-11-09 "big fps hitch when spiked" (2.6 s at MSAA 4X with a
  stale cache). The impale's own CPU frame is ~40 ms (6 ms of it the setup; the rest the radio / audio cut), left.
- LaserKill read its hole's centre back with `get_instance_shader_parameter` every tick (a render-thread sync on SEPARATE: Godot's warning
  in the reports): kept in metadata.
- THE SEAWALL's opening (the tube, the catapult) windowed at 1280x720: no frame over 25 ms here; the Developer's 50-180 ms frames there
  (2026-11-11) were at 1440p MSAA 4X and not reproduced.

Measuring notes: `print` costs ~2 ms a call in a headless run piped to a file (time into an array, print once); HITCHFRAME lines start 3 s
into a mission (a debug trigger at 2 s shows none); a fresh `APPDATA` gives a cold shader cache for first-draw tests.

## THE SEAWALL's city overrun (2026-11-12, the Developer: "generally improve the scene and optimise for performances")

Measured on the new debug scene THE CITY OVERRUN (`seawall_overrun`: ~170 BETA put in Shiomi's streets 14 s into the pour),
windowed, `--prof`, seconds 16-58:

| | before | after |
|---|---|---|
| average fps | 55.4 | 60.1 |
| mission ms a frame | 1.97 | 1.12 |
| 2 s windows with a frame over 40 ms | 18 of 22 | 1 of 22 |

- A crowd that had run from the BETA searched the whole walking grid to the square (it lies off the grid's corner): 20-78 ms an
  A* each, a ~50 ms hitch every second or two once the streets were full. Now `Evac._walk_muster` rejoins the nearest of the
  ways worked out at setup (straight onto it when the line's clear, else a short search).
- The run itself (`_crowd_check`) searched to a point 70 m off that could fall in a walled-in yard: the search flooded the grid,
  100-240 ms. Now `Evac._run_from`: straight down the clearest way (`EvacPaths.clear_walk`), no search.
- The crowds out of step (each their own pace, heading and drift, arms up running) are in the figure's vertex shader: no CPU.
- Left: the one-off `SeawallSite.overrun` (the debug scene's, ~80 ms once); the shelters' and town's ways at load (~0.5 s).

## Performance sweep 2026-11-13 (LASERJAGD, BEACHHEAD, THE SEAWALL, start to debrief)

The Developer: "do a full performance sweep playtesting laserjagd, beach assault and seawall defence and find and fix any FPS drops". Each
sortie flown on the story autopilot, invulnerable, headless, `--hitchlog --hitchsub --cpuprof-all` (one at a time, nothing else running):

| sortie | flown | CPU a frame (process + physics) | frames over 50 ms |
|---|---|---|---|
| LASERJAGD (hunt_laser_v2) | 11 min, ending B | 2.1 + 4.2 ms | 1 (55 ms: the carpet's bombers called) |
| BEACHHEAD (hive_landing) | 9.5 min, ending X (aborted after the hold) | 3.2 + 4.8 ms | 1 (260 ms outside the game's passes: not ours) |
| THE SEAWALL | 19 min, ending F | 3.5 + 6.1 ms | 0 |

Fixed (8ed8a1e6b): BEACHHEAD's A-6s ashore at T+0:01 (walkers' glbs loaded and instanced on the cue: 139-239 -> 4-5 ms; with the
relief flight's fix, baa74ef87, the Developer's 461 ms and 373 ms hitches of 2026-11-12); BEACHHEAD's first landing craft (glb from
disk: 22.5 -> 3.2 ms); LASERJAGD's kill pressure (a script error every strike roll: 23 a sortie, each a backtrace).
Left: LASERJAGD's carpet call is one 35-55 ms frame made of several parts (the call itself ~6 ms: the carpet 4-5, the follow-on wave
1.5; then 1,250-1,400 BETA of the follow-on placed); one 27-42 ms wing frame in BEACHHEAD's hold; THE SEAWALL's A-10s at the surge
27 ms. GPU not covered (headless); the Developer's 1440p MSAA 4X frames are ~9 ms of drawing at BEACHHEAD's hold.

## Future (the Developer 2026-11-13: "once things are more or less finished"): the C++ swarm across cores

Today the swarm's activation and Destroyer-class scans run on WorkerThreadPool; the per-frame C++ surface movement
(SwarmCore, incl. wall_pass) is single-threaded on the main thread. Spread it across cores once the game is near done.
- First: profile the swarm's share at THE SEAWALL's surge/breach to confirm the saving (estimate 1-3 ms a frame at peaks).
- Mainly for the POTATO / weak-PC target; this PC's CPU frame is already 6-10 ms.
- Must stay deterministic for co-op: workers write only their own BETA, callbacks into GDScript stay on the main thread,
  with a verify A/B like --swarm-thread-verify.

## LASERJAGD audit 2026-11-17 (the Developer: "its getting spikes and quite low averages")

Measured with nothing else running (other sessions' Godot runs had been taking a big share of the 6-core CPU: the
Developer's 2026-11-16 report had physics 14.5 ms a tick, ~2.5x a clean run). The Developer's own sortie (coast, harder,
seed 584143532, from kill_in), story autopilot, their own settings (`--settings-from-player`, new: a run on a copy of
user://settings.cfg, theirs never written; MSAA 4X, render thread SEPARATE), windowed 1920x1080 and 2560x1440:
- Holds 60 (vsync): process ~2.8 ms + physics ~6 ms a frame; the GPU's world pass 3-8 ms. Headless the same stretch is
  ~4 ms of physics (the RenderingServer calls are free there).
- One frame in ~2 s is 20-33 ms: mostly a periodic mission / wingmen / swarm tick landing together, or two physics
  ticks in one frame after a slow one.
Fixed:
- **The other flight's faces on the radio** (HUD `_warm_cast_looks`): SHIDEN's pilots (Radio.CAST "21".., the SD
  operator) were never warmed, so their first line built both mouth frames mid-fight, a pair of 4-6 ms frames (32-42 ms
  each in one run, cold). Now listed with the wing's at the start, and any flight registered later within a second.
- **A self-destruct wrecked the machine twice** (TsfDebris' breakup, then Wingman._die): MechModel.wreck painted it
  again, 3.9 ms more in that frame (and the plain materials' paint taken down to 0.09). Painted once now
  (`_wreck_painted`). The LASERJAGD self-destruct frame: wingmen 16.5 ms -> ~12 (the breakup's own paint, 2-5 ms, stays).
- New Hitch sections for it: `wing.sd.blast`, `wing.die.wreck`, `wing.die.radio`, `wing.die.died`.
Left: `swarm.step` 8-9 ms once at T+21 s of kill_in in every run (deterministic, not found yet); the breakup's material
copies (2-5 ms a self-destruct: a darkened duplicate per material); `mission`'s 3-5 ms ticks (~1/s, spread over its parts).
Then (the same day, "progress the stuff not fixed yet"):
- **The `swarm.step` spike** was the first Grappler swipe: its smear (the claw's pale arc) has a Shader of its own, made in
  code, compiled in that frame (12 ms windowed, nothing headless). In Swarm.warm_items now: the step's worst 12.9 -> 3.2 ms.
  Found with `--swarmspike` (new, with --hitchsub): a native step over 4 ms prints its calls back into GDScript by cost.
- **The wreck's darkened paint**: one static copy per material (`MechModel._dark_of`), made when the machine is built
  (`warm_wreck_paint`), not in the frame it dies; and the clingers freed by the same wreck (queued, still in the tree)
  are no longer painted (four swarm-shader copies). The self-destruct's paint 2.2 -> 0.6 ms (headless).
- **The mission's half-second bump** in test runs was the autopilot's own audits (`FlightNav.audit_all` +
  `_route_audits`, 1-1.5 ms every 31 frames): `audit_on` is Game.automated() only, so never in a player's game.
  `--no-flight-audit` (new) times a story-autopilot run as a player's; `--hitch-us=<us>` (new) lowers the HITCH line
  threshold to see a tick's small parts. What's left of `mission` is spread over every frame (move_lead ~0.5 ms the
  biggest), not periodic; not worth more until it can be timed on a quiet machine.

## Cockpit death's first frame 2026-11-17 (the Developer: "fps hitch on death", a 406 ms frame impaled by a Fort-class)
The impale's first frame (fort_impale_death, windowed, their settings): 61 ms of script, ~1 ms now (`death.impale.*` laps).
The warm-up made the stinger, the acid and the sparks' materials, then let them go: the death loaded the glb again (41
ms), and its BaseMaterial3D shaders and the acid's canvas shader were generated and compiled again (10 + 10 ms).
`CockpitDeath._keep` holds them for the mission, `_st_mesh` the stinger's mesh. (Report #2 of the same session, 47 fps
at kill_done: physics 14.75 ms while other sessions ran Godot: a script check, a run and a terrain build, 19:19-19:22.)

## CULLING OPERATION v2 (THE GREAT CULL), 2026-11-22 (RTX 4090, i5-12400, windowed, --vsync=off, --auto=story --persona=decent --invuln --prof --framelog)

| run | length | fps mean | 1% low | frames > 17.5 / 25 ms | awake max |
|---|---|---|---|---|---|
| full mission, B, seed 7300 (both events), SHARP 1920x1080 | 35 min | 179.3 | 53.3 | 0.4% / 415 | 1,528 |
| cull_stampede, A (heavy basin, the wall), SHARP 1920x1080 | 5.5 min | 145.7 | 51.4 | 0.3% / 13 | 1,484 |
| the same, POTATO 1280x720 | 3.3 min | 144.4 | - | - | 1,002 |
| the same, POTATO, pinned to 2 CPU threads | 3.3 min | 141.2 | 47.7 | 0.5% / 10 | 991 |
| reference: LASERJAGD: HORDE ljh_strike, SHARP 1920x1080 | 5.5 min | 98.5 | 33.8 | 3.4% / 207 | 1,447 |

- Main-thread bound: POTATO and 2 threads change nothing on this machine; CPU frame ~2 ms process + 1-3 ms physics; GPU world ~1-3 ms.
- New code's cost: hunt 0.02-0.19 ms a tick (worst 2.3 ms, its reports step ~1.3 ms now and then), otherwing 0.03 ms, the background
  war's far flights 0.07-0.08 ms a frame, director not visible in the parts.
- Memory: static 1530 -> 1592 MB over 35 min, nodes 4,857 -> 6,161, most of it in the first 6 min (then ~+2 a min): no leak worth chasing.
- Not reproducible: a 60 s stretch at 17 min where every CPU part AND the GPU time doubled together (external load), and 80-120 ms
  "render+wait" stalls with the GPU idle (484 s, 1,320 s; 42-46 s in the A run) that didn't recur on the same seed (--hitchlog rerun).
- Invulnerable pilot: up to 84 BETA latched at worst (FpArms caps the cost), so the lows are slightly pessimistic.

## THE SEAWALL's hold in the fight, 2026-11-22 (the Overnight agent's 43.6 fps over 23 min of town_hold)

Not the shared machine: the same fighting window (75-125 s) ran 46.7 fps beside other Godot runs and 48.1 nearly alone.
CPU-bound: physics ~11 ms a frame, spread over wingmen 1.85, weapons 1.47, mission 1.47, swarm 1.27, allies 0.93 ms a tick;
the BETA count barely moves it (600-800 awake 51 fps, 800-1,000 46-48). Measured with `--beat=town_hold --invuln
--cpuprof --cpuprof-all --cpuprof-from=70 --quit=130` (only the fight; `--prof` puts the tracers on the GDScript loop).
Fixed (4b1953172): 49.4 -> 51-54 fps in that window (+-3 fps run to run):
- The army hand-over in TracerCore (10,675 of 19,000 hand-overs a minute): a per-unit grown-cylinder test natively
  (Misconduct._grid_pk). Parity PASS. Weapons 1.64 -> ~1.2-1.3 ms.
- Props.trace_building walks only the cells its segment crosses.
- Wingmen's guns that don't bear retry 2 ticks later (wing.shoot 0.74 -> 0.50); wing.sh.* sections.
- A rolling mass's dust re-laid every 2 m (swarm.mf.dust 0.16 -> 0.08).
Left: swarm.mf.repin (~0.29: every pinned member re-offset on each roll step), ally.drive (~0.47), model (~0.6),
mission.sortie.evac + evac.crowds (~0.46), the pylons' firing itself (~0.19). THE SURGE and the breach not measured.

## THE BETA STORE: the port's measured result (2026-12-08, the Performance Agent; the Developer: "60 fps on THE SEAWALL")

The port (docs/beta_store_plan.md, stages 0-5, landed 2026-12-07) put a BETA's hot fields in per-id packed arrays on
Swarm and the weapons', missions', wingmen's and allies' per-BETA walks in C++ (TracerCore, AreaScan, WingGrid.pick_score
/ AllyPick, SwarmCore.sturdy_*). Measured on THE SEAWALL's whole mission (`--fixed-fps 60 -- --debug-scene=sw_full
--auto=story --quality=native --gfx=buildings:high,swarm:high --fpslog --quit=1000`, headless), two builds started
together in pairs (the same load on both; the numbers carry the pair's contention, so they're higher than a run alone).
One run to the next spreads by up to ~1 ms a phase: read the pooled numbers, not a single pair.

Late mission (480-990 s: the hold's end, the surge, the breach, the exit), each run's mean, pooled:

| Build | Runs | CPU frame mean | Frames over 16.7 ms |
|---|---|---|---|
| Before the port (b708cb3fc) | 5 | 14.06 ms (12.98-15.31) | 16.0% |
| The port as landed (0fba8480c) | 5 | 14.43 ms (13.74-15.12) | 18.9% |
| The port + the hot loops read the arrays (021e82709) | 4 | 13.56 ms (13.18-13.75) | 12.0% |

By phase, before (5 runs) -> now (4 runs): hold 12.8 -> 11.8 ms (6.9% -> 2.4% over 16.7 ms), surge 13.6 -> 12.8
(12.3% -> 5.2%), breach 14.5 -> 14.7 (18.8% -> 19.1%), exit 14.7 -> 14.3 (20.7% -> 17.5%), at the same BETA fighting
(~240 at the breach). **The plan's target (every phase under 12 ms and 2%) is met only in the hold.** The breach and exit
differences in the pairs are inside the run-to-run spread; run alone (below) the breach is a little faster and the exit level.
The plan's estimate (3-5 ms at 400 fighting) was far off: the walks that went to C++ were a smaller share of the frame
than counted, and the port's GDScript accessors added a tax that ate most of what they saved.

- **The accessor tax (found by this measurement, fixed in 021e82709):** a late-mission profile pair (`--cpuprof
  --cpuprof-all --cpuprof-from=700`) had a dozen sections outside the swarm 0.03-0.25 ms dearer at the same call counts
  (beta_shadows 0.11 -> 0.34 ms). `Swarm.bpos(c)` is a static call plus two Dictionary lookups, ~5x the old `c["pos"]`;
  a temporary counter (script backtraces, in a worktree) found ~2,600 a tick at the breach. The hot loops now read
  `Swarm._cur._pos[id]` etc.: beta_shadows, sea, radar_plot, defence_picture, allies_units._stray_aim, seawall_site
  (_ramp_swarm, _break_lists), beta_dust, target_id, and four in the swarm. Port vs fix, 2 pairs from 700 s: 64.7 -> 68.2
  and 65.3 -> 67.4 fps, frames over 17.5 ms 21.8% -> 13.0% and 20.9% -> 14.5%. The rule is in docs/native_swarm.md.
- **perf_guard** (3 runs, medians, CPU mean; fly-through / full battle / LASERJAGD hold): before 6.76 / 3.92 / 4.44 ms,
  the port as landed 7.23 / 4.26 / 4.70, with the fix 6.87 / 3.94 / 4.50: level with before. Its `load_ms` and
  `mem_static_peak_mb` FAILs (~11.5 s, 2.5-2.8 GB against the 2026-10-23 baseline's 8.8 s, 1.25 GB; fly-through worst
  frame ~30 ms against a 29.6 limit) are the same on the build before the port (b708cb3fc: 2,641 / 2,540 / 2,762 MB,
  11.6 / 11.6 / 10.2 s load, worst 30.0 ms; the fix: 2,563 / 2,559 / 2,862 MB, 11.7 / 11.6 / 10.2 s, worst 32.4 ms; the
  static peak moves ~100 MB and that one worst frame 29-33 ms run to run on every build): drift since that baseline, not the port.
- **Two more batches of direct reads, from the benches (2026-12-08 morning):** db11dd8a2 (the defences' gun loops) and
  a88d17a66 (Swarm.blast_kill, Hud._priority_targets, the debrief's _laser_centre, the footfalls' recount, the
  Destroyer-class fell / scan / unjam passes, the mass pose, the dust feed, the barks' head count, the allies' mass hit:
  ~1,000,000 accessor calls a fly-through run; the first counter's tick window had missed that bench, ~160,000 ticks).
- **Final, run alone and alternating the builds (A B B A ..., quiet machine), before (b708cb3fc) -> now (a88d17a66):**

  | Test | Before | Now |
  |---|---|---|
  | THE SEAWALL's breach scene (`seawall_breach --quit=150 --fpslog`, 3 each) | 11.44 ms, 2.19% over 16.7 ms | 10.95 ms, 1.25% |
  | The exit's last minute (`seawall_evac_close --quit=90 --fpslog`, 4 each) | 8.81 ms, 0.39% | 8.70 ms, 0.32% |
  | Fly-through bench (perf_guard's, 5 each) | 6.83 ms | 6.78 ms |
  | Full battle bench (3 each) | 3.94 ms | 3.91 ms |
  | LASERJAGD hold bench (19 each, two sets) | 4.50 ms | 4.54 ms (+0.03, t 1.8: first set of 9 +0.05, second of 10 +0.02) |

  The LASERJAGD hold: +0.03 ms (0.7%) pooled, not significant; the second set alone was +0.016 (t 0.55). Isolated by
  section (both builds with the profiler's sub-laps off, a temporary `--nosub` in the worktrees, 4 each alternating,
  one run dropped for a 2.1 s mission stall it alone had): no section moved more than 0.025 ms (wingmen -0.025,
  defences -0.011, hud -0.009, allies +0.008, weapons +0.010, mission +0.007), total 4.555 -> 4.526. Not the
  accessors (~40 calls a frame left there, counted) and not WINGPICK (`--wing-pick=gd` is slower, 4.54 against 4.47
  ms). The worst frame on both builds is the same event, T+44.3 s, mission ~18 ms. Profiled A/Bs overstate the port in
  light scenes: it has ~25-50 more profiler laps a frame (`weap.tr.ground` a round, `ally.th.*` a think...), so
  compare light scenes unprofiled. Checks on a88d17a66: quick_check, the parity flags, store check, the 14-scene
  batch, regress (29 jobs) PASS.
- **The whole mission on the final build** (`sw_full --auto=story`, 480-990 s, b708cb3fc -> a88d17a66): side by
  side (4 pairs started together) it read 13.15 -> 13.96 ms. Run alone, alternating A B B A A B B A, with the
  profiler's top-level sections only (a temporary `--nosub`, both worktrees): 12.80 -> 12.11 ms (frames over
  16.7 ms 8.1% -> 5.9%); CPUPROF total 11.72 -> 11.07 (swarm -0.22, allies -0.13, seawall -0.08, beta_shadows
  -0.03, fort_class -0.03; nothing up more than weapons +0.04; mission 1.67 both). The runs spread 9.9-12.9 ms
  on both builds, and the spread is the wing and the TSF models (wingmen 0.55-1.45, model 0.63-1.08 a run: how
  much of the wing is alive and fighting, the roll of the run), equal on average (wingmen 0.90 / 0.91, model
  0.81 / 0.79). The store's own sections were cheaper in every run on the port (swarm 1.41-1.60 against
  1.60-1.84), so the side-by-side reading was the runs' rolls, not the port. Tested on all 16 runs (a least-squares
  fit of the late mean on the build, side by side or alone, the wing pilots alive over 480-990 s from the SORTIE KIA
  lines, and the other flights' losses): port -0.46 ms (t -1.5), side by side +1.11, each wing pilot alive +0.84
  (t 3.7), each other-flight loss -0.42 (t -3.1); residual sd 0.91 -> 0.56. The side-by-side port runs had kept
  more of the wing alive (1.89 pilots against 1.27).
- **The fighting cap is no longer a lever (2026-12-08):** the breach scene with every cap scaled (pace cap, POUR_ACTIVE,
  MAX_ACTIVE; a temporary `--cap-scale` in a worktree), 2 runs each unprofiled: x1.0 11.85 ms (170 fighting), x0.85
  11.81 (147), x0.7 12.50 (125), x0.55 11.90 (104). Profiled (sections only, 3 each): x1.0 -> x0.55, 137 -> 93
  fighting, total 11.36 -> 11.54, swarm 0.97 -> 0.90 (-0.07), nothing else down. Since the store, a BETA fighting
  costs about what one in the mass does; the 2026-11-22 finding (cost follows the fighters) predates it. A settings
  option for the cap (BETA FIGHTERS, POTATO / LOW / STANDARD) was built and parked unshipped:
  archive/mothballed/2026-12-08/beta_fighters_option.patch. The plan for the frame now: docs/multicore_plan.md.
- **Where the breach's frame goes now** (021e82709, CPUPROF from 700 s, ms a frame): mission 2.3 (the sortie's
  evacuation 1.2, its crowds 0.55; march 0.37; resupply 0.37), swarm 1.9-2.0 (separation 0.36-0.43, most of it the
  building push 0.32-0.39; the step 0.41), allies 1.3-1.4 (drive 0.43-0.51), wingmen 0.84-1.03, model 0.67, Fort-class
  0.62, weapons 0.60, cockpit 0.51, seawall 0.38. No single big one: the remaining cost is spread over GDScript systems
  that each scale with the BETA fighting.
- Checks on 021e82709: quick_check PASS; seawall_breach `--swarm-parity --store-check --wing-pick-parity` PASS;
  bench_hl_hold parity + store check PASS; the 14-scene batch rc 0, no SCRIPT ERROR; regress PASS (smoke_story_02 STILL,
  audit_radio_audio KNOWN, smoke_hive flaky beside the others, OK alone).

## THE SEAWALL's hold: the 40 fps dips and the wingmen's spread-out ticks (2026-12-10, the Performance Agent)

The Developer's report (player-debug 2026-12-10 16:08, T+3:39, town_hold): avg 59.9 fps, 1% low 37 fps, physics 10.7 ms a
tick, world GPU 5.5 ms: CPU-bound single-frame judders (a late frame, then two ticks). Headless on a quiet machine the hold
(130-330 s) keeps ~98% of frames under 16.7 ms; the first profile runs' big "worst" spikes (tracer puffs 28 ms, crowd
figures 18 ms) were another process on the CPU, not the game. The one repeat offender: the wingmen on the AI LOD stepped
by (own count + slot), so slots 1 and 3 stepped on the same frames (wingmen 3.3 ms there against 1.5).
Fix 24134e6cb: `Wingman.lod_spread` gives each machine on 2nd / 3rd ticks the phase where the fewest others step
(`--wing-lod-phase=old` the old stagger). The early hold, 120-330 s, run alone and alternating (old 3 runs / new 3 runs):
frames over 16.7 ms 5.3 / 6.2 / 1.5% -> 4.0 / 1.8 / 0.8%; frames with the wingmen at 3 ms or more 226 / 567 / 64 -> 57 / 54 / 14.
Left: a downed wingman's first tick of the breach or the decision (`wing.dn.breach` 55 ms once, `wing.dn.decide` 24 ms
once): a one-off stutter when a wingman goes down.

## HORDE's stutters: noted, not worked on (2026-12-10 22:12, for the Performance Agent)

The Developer's report (player-debug 2026-12-10 21:52, report #2, hive_landing_horde, dead at T+7:48): "slight fps stutters". Avg 59.8 fps, 1% low
25.5 fps, 5 frames over 50 ms in the last 30 s. Twelve hitches listed from T+5:00 on, nearly all 63-69 ms, and in every one ~48-52 ms of it (91-94 in
the two over 100 ms) is "before the ticks" (other nodes' _process, render, present); the mission's own sections are normal (14-16 ms, 2-3 ticks).
No pipelines built. GPU 4-5 ms. Two runs of them come ~4.8 s apart (T+6:18 / 6:22 / 6:27 and T+7:35 / 7:40 / 7:43 / 7:48), so maybe something
on a timer; the log names nothing at those times. The last is the death itself. Not reproduced. A headless run won't show the render / present part.

### HORDE's stutters flown (2026-12-11, the Performance Agent): two causes found, one open

A bug report's hitches now split "before the ticks" into the scripts, the wait for the render thread, the timers and freed
nodes, the rest (0351ecb81). `--stall-log=<ms>` (a test flag, in a window: headless draws nothing, so it can't see these)
prints every long frame with the node whose _process ran longest. Two flights of play_hive_horde on --auto=story, 9 and 10
minutes, windowed, vsync, the Developer's graphics (FIXED the same day: below):

- **THE FPS COUNTER'S DETAILED MODE** (on in the Developer's reports of 12-09 and 12-10, SEAWALL's included): each twice-a-second
  refresh can hold the main thread 8-16 ms (fps_counter.gd / main_prof.gd `_prof_detail`: RenderingServer reads that return a
  value wait for the render thread, scripts/render_thread.gd). 200 of the second flight's 346 frames of 26 ms or more (26-36 ms,
  about 30-40 fps), a whole number of refreshes apart. The earlier headless profiles of the 40 fps dips couldn't show it.
- **EFFECT MATERIALS THROWN AWAY AND REMADE**: when the last StandardMaterial3D of a kind is freed, so is its shader; the next
  one compiles again on the main thread: 7-18 ms a kind, every time, against 0.1 ms with one kept (measured in a blank
  project). PlateBurst makes four (44-53 ms in the swarm section, 4 of 4 bursts with none alive; none for one soon after),
  A10Javelin's first fire 50 ms then ~40 ms the next frame, a pod's BreachScene 49 ms. All of both flights' frames over 50 ms.
- **OPEN**: the Developer's own twelve 63-114 ms frames (~50 ms before the ticks) didn't come on the autopilot. The next
  report of one names its part.

**FIXED (79c3069df, a60bdd8a0), each checked in a short windowed scene with --stall-log, not flown again for long:**

- The counter reads its GPU times on the render thread (call_on_render_thread) and shows them on the next refresh: none of
  its frames in the log on DETAILED.
- One set of each effect's materials kept for the run and drawn in the load's warm-up: a plate burst 70 -> 0.4 ms (its first
  in a mission: a 19 ms frame), DefenceFx (the Javelin) 45 + 31 -> 0.7 ms (shaders shared by their code), the breach's
  Tank-class 17 -> 0.5 ms, the shield's husk, the hive's cloud. Warmup holds the materials it warmed (Warmup.held): freed
  with their specks, they were compiled again mid-fight all the same.
- **A THIRD, found on the way: EVERY GRAPPLER-CLASS SWING WAITED FOR THE RENDER THREAD, 16 ms.** Its own copy of the swarm
  material was Resource.duplicate(), which asks the renderer for the shader's parameter list. Swarm.mat_copy has the names
  from the load: 17 -> 0.1 ms, the same 94 parameters. Likely most of the 61 long frames (11-20 ms in the swarm section)
  of the second flight that weren't the counter's.
- The rule: with a separate render thread, duplicate() of a ShaderMaterial or a MeshInstance3D, MultiMesh.get_instance_*,
  get_property_list on either: each waits up to a whole frame. Left, not measured: MultiMesh.get_instance_transform when a
  tree or building comes down (props_damage.gd break_prop, _collapse), a dropped gun's duplicate() (mech_model_arms.gd).

## What an allied TSF costs: the stress scenes (2026-12-14, the Performance Agent; the Developer: "run a full profile of allied TSF costs", "need a full granular breakdown of the entire ms cost")

**The scenes** (tools/perf/tsf_stress_scenes.json, not in the menu): stress_full_battle's scene (ASAGIRI, the player parked,
invulnerable) with 0 / 3 / 7 / 15 / 27 AI TSFs. `tsff_<n>`: the herds 500-1300 m ahead, in contact inside 30 s (about 1,000
BETA awake), 90 s, profiled from 30 s. `tsfs_<n>`: the herds out of reach, nobody fires (standing by). `tsfs_15_idle`: no BETA.

    Godot --headless --audio-driver Dummy --path . --fixed-fps 60 -- --debug-scenes-file=tools/perf/tsf_stress_scenes.json
      --debug-scene=tsff_15 --bench-test --cpuprof --cpuprof-all --cpuprof-from=30 --anim-view=2560x1440

Two runs a count with the sub-sections, one with `--cpuprof-nosub` (0, 15, 27). Two other sessions' Godot runs were on the CPU
all through (~35%): a run now and then is ~1.3x dearer in every section (27 b here), so read the pairs.

**The timers cost.** The wing's sub-laps are ~29% of what `wingmen` reads with them on (27 TSFs: 6.1 ms with, 4.36 without; 15:
4.47 / 3.31). The totals below are the no-sub runs'; the parts are shares from the sub runs.

**New sub-sections** (wingman.gd): `wing.hd.*` (the update's opening: mate / logs / timers / fuel / rest), `wing.coast` (a tick
the AI LOD skips), `wing.dead`, `wing.out`, `wing.so.*` (exposure / solids / houses), `wing.md.*` (turn / set / parts / aim),
`wing.xf.place`, `wing.v.want`, `wing.sh.pre / .reload / .target / .aim / .guns`, `wing.mv.nav`. With them ~91% of
`wing.all_updates` is labelled at every count; the rest is the laps' own cost and the loop in main.gd.

**In the fight, CPU a frame (process pass + physics ticks, no sub-laps):**

| AI TSFs | CPU a frame | over 0 | a TSF |
|---|---|---|---|
| 0 | 6.3 ms | | |
| 3 | ~8.1 ms (sub run less the laps) | ~1.8 | ~0.6 |
| 15 | 17.7 ms | 11.4 | 0.76 |
| 27 | 18.8 ms | 12.4 | 0.46 |

The first fifteen cost ~0.75 ms each; the twelve after them ~0.1 each: they stand further back, so the AI LOD steps them every
2nd / 3rd tick and the animation LOD poses them less often (full poses a frame: 1.0 / 1.8 / 4.4 / 7.8 / 12.1). The
2026-12-08 figure ("each wing pilot alive +0.84 ms" on THE SEAWALL) holds: it is the whole frame's, and over half of it is
the animation.

**Where the 11.4 ms of 15 TSFs goes** (15 less 0, no sub-laps): the TSFs' animation (`model`) 5.2; the wing's update
(`wingmen`) 3.3; weapons 0.5 (their rounds); swarm 0.4; `tsfbody` 0.2 (TSF against TSF: it grows with the square of the
count: 0.02 / 0.07 / 0.22 / 0.42 ms at 3 / 7 / 15 / 27); the HUD's two draws 0.27; player 0.16; collide 0.10; gdsmash 0.08;
recorder 0.07; the rest under 0.1 each and inside the noise.

**The animation** (`model`, 5.2 ms for 15: ~0.6-0.75 ms a full pose of an AI machine in a fight, against the player's own
0.55): legs 19% (the IK kernel 5 of it), gait 15%, arms 14%, motion 13%, hands 12%, pintles 11%, jump units 7%, V3's extras 3%,
feet 3%, catch-up poses 2.5%, the rest 2.5%. Spread as docs/native_pose_plan.md found it; what's new is the count: with 3
wingmen it was ~0.7 ms, with 15 in view it is the frame's biggest section. `--anim-view=2560x1440`: a machine over 110 px
tall (inside ~170 m) is posed every frame, over 55 px (~340 m) every 2nd.

**The wing's update** (`wing.all_updates`, 3.3 ms for 15, ~0.22 ms a TSF; shares of the labelled time at 15 / 27):
shooting 20 / 17% (the guns' part and the pick most of it; `wing.sh.reload`, the cooldowns and `_tick_reloads` every tick, 4%
on its own); the model hand-off 12.5% (`wing.md.set` 7.5: stance, throttle, SlideMarks.feed, the nozzles); height keeping 9.5%
(`wing.v.want`, the ground under and ahead, about half); collisions and the Laser-class's exposure 9.5%; moving 9%; thinking
9-11% (every 0.3 s; `wing.th.tac` a third of it); placing it in the world 8.5-9% (`_place`: the Node3D transform write);
the opening 6% (`PilotMech.mate_steps` every tick for every machine, coasting or not, half of it); clingers and dodges 5.5%;
the blade AI 4-5%; coasted ticks 4-5.5%; the mode choice 2%. No part is over a fifth: the same picture as the animation.

**Standing by costs nearly as much as fighting, for the update:** 15 TSFs with the BETA out of reach 2.85 ms (sub), with no
BETA at all 2.35, in the fight 4.4. The every-tick part (hand-off, height, collisions, placing, the opening) doesn't care
whether there's anything to shoot. The animation is the other way: standing still, 1.05 full poses a frame for all of them.

**Single frames** (not chased, the machine was busy): `wing.so.exposure` 58 ms once, `mdl.kernel` 44 ms once, both in 27 b,
the run that was dear all over.

**Leads, in order of what's there:** (1) the animation of AI machines near the camera: 5 ms at 15; a cheaper pose for an AI
machine (no finger hands, no pintle detail, legs at half rate past some size) or the full port, now that the count makes it
the top cost; (2) the every-tick part of the update for a machine standing by or coasting; (3) `tsfbody`'s pair walk before
bigger flights; (4) `PilotMech.mate_steps` and `_tick_reloads` running every tick for every machine.

### The TSFs' animation by distance: THE NEARER TIERS (2026-12-14, the Developer: "distance based animation fidelity", "you cant see much beyond 50 metres from the player really so cheapies could be gained")

**The census first** (`--pose-census`, a test flag: POSECENSUS lines at the end, MechModel.census_report): of the ~6.5 AI poses
a frame in the 15-TSF fight only ~0.4 were of a machine inside 60 m; 60-125 m 2.8, 125-200 m 2.7, 200-400 m 1.0. Off screen
~3 machines a frame, none posed bar the catch-ups (0.03-0.06 a frame: a gun's muzzle read). **Hidden behind the land or a
building: 0 of ~3,500 looks**: ASAGIRI's farmland hides nothing, so an occlusion test pays only in a city; not built, to be
counted in a city scene first. The pose budget (3) is not a cap: one that waited goes through at its next turn, so 15 near
machines were each posed every 2nd frame.

**The change** (mech_model_state.gd ANIM_TIERS, on; `--anim-tiers=old` the old ones): by on-screen height, every frame over
300 px, every 2nd over 150, every 3rd over 92, every 4th over 46 (crude, as before), every 8th below. At 1440p: 62 / 123 /
200 / 400 m, where the old tiers were 168 / 337 / 712 m. EFFECTS & ANIMATION (CPU) scales them as it did (HIGH 0.8: 77 / 154 /
250 / 500 m). A zoomed-in machine still counts as near. No pose code touched: the same poses, less often past 60 m.

| `model`, ms a frame (no sub-laps, two runs each) | old | new |
|---|---|---|
| 15 AI TSFs in the fight | 4.83 / 5.39 | 3.82 / 3.52 (-1.4) |
| 7 AI TSFs | 3.09 / 3.07 | 2.09 / 2.45 (-0.8) |

Full poses a frame 7.5 -> 4.9 (15) and 4.6 -> 3.0 (7), one of them your own machine's. Less than the pose count says: a pose
that comes less often is no cheaper (~0.6-0.8 ms each, its springs stepped with the time gathered).

**Tried, not kept: the crude pose from 62 m** (`--anim-crude-from=2`, the flag left in): a crude pose is hardly cheaper than
a full one (hands, pintles, arms, motion all still run; it only drops the feet's ground IK and the plume clearance), for feet
off the ground at 60-200 m. **A lite pose that skips the finger hands and the pintles** wasn't built: both carry state from
pose to pose (the hand's hold changing gun to sword, the pintle's deploy servo), so skipping them is a rewrite of each, not a
switch.

**What would take the next bite:** a pose is ~0.6 ms of GDScript whatever its rate. Either a short far pose of its own (past
~125 m: the hull, the legs' swing from the gait phase, the arms on the aim, nothing else), or the port. The clip for the
Developer's eye: recordings/perf/anim_tiers_before_after.mp4 (the 7-TSF fight, a 1440p view's middle, old beside new).

### What one TSF pose is made of: THE SUBTRACTIVE PROFILE (2026-12-14)

The Developer's brief: "Granular profiling of individual pose execution to establish where the 0.6 ms is being spent ...
Prioritise profiling before implementation." The `mdl.*` timers cost about a third of what they read, so this one takes
parts OUT instead: `--pose-skip=<parts>` (MechModel.pose_skip, tests, the picture wrong on purpose) poses every machine past
20 m from the camera without them, and `model` under `--cpuprof-nosub` shows the difference. tsff_15 (15 AI TSFs in the
fight), `--gfx=tsfanim:far` for more poses to measure: 7.7 full poses a frame, about 6.7 of them AI machines. One run each
(two of the base), headless, other sessions' Godot running: read the steps to about 0.1 ms a frame.

| posed without | `model` ms a frame | the step | a pose of an AI TSF |
|---|---|---|---|
| nothing (4.54, 4.36) | 4.45 | | 0.59 ms |
| finger hands | 4.23 | 0.22 | 0.03 |
| + pintles (the back guns' arms) | 3.75 | 0.48 | 0.07 |
| + V3 extras (pauldrons, unit LOD, sheathes, RCS), feet on the ground and plume clearance, unit smoke / sparks / retro | 2.96 | 0.79 | 0.12 |
| + arms | 2.24 | 0.72 | 0.11 |
| + jump units | 1.72 | 0.52 | 0.08 |
| + legs, gait, hips / torso / head (nothing past `_motion`) | 1.04 | 0.69 | 0.10 |
| what is left: your own machine's pose 0.5, the springs (`_motion`) and `_process` of the other 15 | 0.5 | | 0.08 |

- `--pose-probe` in the same fight: 0.588 ms a wingman's pose (0.456 your own), 26.6 of 182 parts changed a pose, writing
  them all again 0.011 ms: **2%**. Node writes, transform updates and the engine calls are not the cost (as on 2026-11-29);
  the finger hands' skeleton is written only when a hand's pose changes. It is GDScript arithmetic, spread evenly.
- No part is over a fifth. A distant pose that keeps legs, gait, body, arms and jump units and drops the rest: 2.96 against
  4.45, **0.59 -> about 0.37 ms a pose**. 0.1-0.2 ms needs the arms and units cut down as well, or C++.
- The LOD is already by projected size on screen, the zoom's magnification included (`_anim_period`: px, `ZoomView.mag_at`).
- With the parts out the whole frame fell further than `model` (13.1 -> 10.7 ms without hands / pintles / extras), `wingmen`
  a little with it; not chased, one run each.

### THE DISTANT POSE (2026-12-14, the Developer: "build the cheap pose")

MechModel._lite: a machine posed every 2nd frame or less (past about 60 m at 1440p on TSF ANIMATION RANGE NEAR) is posed
without the feet laid on the slope and the plumes swung clear (what `_crude` did from every 4th), and without the back guns'
arms while those are still (`_pintles_quiet`: laid again every 0.25 s, and at once when they fire, deploy, are hit or a
sword / gun is drawn from them). Legs, gait, body, arms, hands, jump units, knee guards and pauldrons as ever.
`--lite-pose=0`: off.

Less than the profile promised. The V3 extras turned out to be the knee guards, pauldrons and hip plates following the
limbs (they stay; leaving them out alone saved nothing measurable), the finger hands re-seat the hand when a weapon changes
(they stay, 0.03 ms), and in a fight the back guns are firing, so seldom still. tsff_15, NEAR, nosub, on / off alternated:

| | `model` ms a frame | poses a frame | an AI machine's pose |
|---|---|---|---|
| on | 2.77, 2.37 | 5.0, 4.4 | 0.57, 0.55 ms |
| off | 2.78, 2.80 | 4.4, 4.8 | 0.67, 0.60 ms |

About a tenth off a pose, 0.2-0.3 ms a frame at 15 TSFs, inside the runs' own scatter. No script errors. Not looked at on
screen (flat farmland here: the feet on a slope past 60 m are the thing to look at). What is left in a pose is the limbs'
own arithmetic: cheaper only in C++.

## AUTO-CONFIGURE predicted too low with RENDER THREAD SEPARATE (2026-12-15)

Two players' own auto-configure runs (0.7.4, both passes' benchmark files), replayed through the decision. The model's
CPU / GPU overlap (0.65) was fitted on the laptop with the renderer on one thread; on SEPARATE the frame is nearly the
larger of the two. Solved from four players' files it is 0.87-0.95: `OVERLAP_SEPARATE` 0.92, used when the passes flew
on SEPARATE. SINGLE keeps 0.65.

| | measured | predicted at 0.65 | predicted at 0.92 |
|---|---|---|---|
| RX 580, SHARP | 47.0 fps | 39.1 | 47.2 |
| RX 580, light probe | 81.5 | 65.7 | 81.5 |
| GTX 1650, NATIVE | 35.5 | 27.4 | 34.4 |
| GTX 1650, light probe | 62.8 | 63.0 | 63.0 |

Picks: the RX 580 (100 Hz) POTATO -> LOW with MSAA 4X, target 60, 72.4 fps predicted; the GTX 1650 LOW at 640x360 ->
LOW at 854x480, 67.6 predicted both ways; the RTX 3050 laptop at 144 Hz keeps RETRO with a 75 fps target (was 60).
The laptop on SINGLE picks as before. Also: a step-down that can't reach RETRO keeps the highest target its tier fits
at, and the results no longer say "the picture kept at RETRO or better" when it isn't.

Not flown on those machines. `tools/autoconfig_unit.gd` has both (testers_two_pass).

## The fly-through's "swarm" spikes are falling trees waiting for the renderer (2026-12-16)

Traced from three players' benchmark files (0.7.4, RENDER THREAD SEPARATE): frames with 6-29 ms in `swarm`, the size
following the GPU's frame time, not the CPU (GTX 1650: to 28.7 ms at NATIVE, 27 ms of GPU; to 8.3 at 640x360, 7.4 ms).

**Cause:** `Props.break_prop` (props_damage.gd) reads the tree's place back with `MultiMesh.get_instance_transform` as it
falls. On SEPARATE that waits for the render thread to finish. Destroyer-class fell trees inside main.gd's `swarm`
section (`swarm.fell_trees`), so the swarm was charged for it. It was on the 2026-12-11 list as "left, not measured".

**Shown with `--rt-slow=20`** (new: the render thread held 20 ms ahead of each draw, with `--stall-log`): 36 s of
bench_flythrough windowed, 41 swarm ticks over 6 ms, all 41 with a tree read in them (16.6-34.1 ms; the rest of the tick
0.5-2 ms), 48 reads in all. The moments match the players' worst frames (T+ 9.1, 16.8, 17.9, 18.7, 20.1, 21.2, 24.8, 26.4,
26.7, 27.0, 28.2 s). Without the flag, on an RTX 4090, the same reads cost under 1 ms: neither a headless run nor a fast
card shows it. The swarm's own worst tick there: 3.9 ms, `_activate`'s passes.

Also seen once, not traced: `ally.proj` 26 ms (a shell; likely the same read). The same call is in `_collapse` (buildings),
`_shatter`'s path and props_buildings.gd. 

**FIXED the same day:** Props keeps the lists its instances were laid from (`_mm_xf`, `_mm_cu`) and reads those (`prop_xf`,
`prop_far_xf`, `prop_cu`); `_bld_xf`, `_far_xf` and `_ruin_tint` write both. Trees, poles, houses, ruins and the big blocks
(building_wounds.gd). The same `--rt-slow=20` flight: swarm ticks over 6 ms 41 -> 0 (worst 34.8 -> 5.5 ms), `swarm` 2.57 ->
1.97 ms a frame, no `prop.read` at all, the `ally.proj` one gone too. `--prop-check` (new, windowed) holds each use against
the MultiMesh: 2,725 compared over bench_flythrough and TAKANE's ruins, 0 differ; none either with houses brought down in
the city lab and, on KUNIHARA, 3 tops off and 4 big blocks down. A prop attached without its list still reads back:
ashfall.gd's (not in git yet) should pass `batch[0], batch[1]` to `_attach`.

**Left, seen in the same flight:** `hud` waits 11-26 ms eight times in the mission's first 1.5 s, `zoom` 16 ms once, `model`
19 ms once at the start. Not traced.

New timing labels (`--hitchsub`): `swarm.trees`, `prop.read`.

## The HUD's waits at a mission's start: SubViewport.new() (2026-12-16)

On RENDER THREAD SEPARATE, `SubViewport.new()` waits for the renderer. Each call a portrait makes was timed with the render
thread held 20 ms: that one took 39 ms, the rest (textures, materials, size, adding its parts) 0.00-0.20 ms, bar a texture's
first load from disk.

- **The portraits:** `HUD._warm_portraits` makes the radio faces from T+0.5 s, one every 0.1 s, and `PilotPortrait._render` makes a
  SubViewport for each and frees it. Four pilots x two mouth frames = the eight `hud` waits (11-26 ms held at 20). A flight
  registered later costs two more a pilot, mid-mission.
- **Likely the one `zoom` wait too** (T+15.6 s): laser_cam.gd / pintle_cam.gd make theirs the first time they're shown, and
  keep it. By reading, not timed.
- Other cameras made mid-mission the same way, by reading: death_cam, event_cam, hatch_cam, pod_feed, move_cam, soldier_in_cam.

**FIXED the same day:**
- PilotPortrait keeps four viewports, made in the HUD's load (`warm`), emptied and used again; the HUD leaves a face for the next
  frame while all four are out (`busy`). laser_cam / pintle_cam make theirs in the load (`set_quality`; not at COCKPIT SCREENS LOW).
- With the waits gone, 5-14 ms a face was left: its `_trim` and separate hair pictures loaded from disk on the spot. `layer_paths`
  lists them now, so the background load has them.

bench_flythrough with `--rt-slow=20`: `hud` waits at the start 8 (11-26 ms) -> 0, one 5 ms frame left (T+0.52, the faces
listed); the laser cam came up at T+15.7 s without its 16 ms. 24 faces drawn through the kept viewports against new ones, at
the HUD's pace with the render thread held and all at once: every pixel the same, on SEPARATE and on one thread.

**Left:** the other cameras above, and `model` ~20 ms once at T+0.03 (`mdl.arms`), not traced.

## THE SEAWALL since 0.7.4: not slower, short of video memory (2026-12-16)

A player's RTX 3050 laptop: about 60 fps on THE SEAWALL before an update, under 30 after it, the same settings.
The released 0.7.4 and 0.7.5 builds against each other on an RTX 4090 (DX12, RENDER THREAD SEPARATE, NATIVE, LORE cockpit
on both, seed 4242, two runs each, the world view at 7680x4320 so the GPU is the limit):

| | 0.7.4 fps | 0.7.5 fps | world GPU ms |
|---|---|---|---|
| the hold at the wall | 60.2 / 61.8 | 61.3 / 60.5 | 15.4-15.5 / 15.5-15.6 |
| hovering over the city | 58.4 / 57.3 | 62.6 / 61.7 | 15.2-15.6 / 15.1-15.2 |

So neither the models, the trees nor the longer building shader cost it. Not covered: the mission past its first minutes
(the autopilot died), a card short of memory.

Video memory (RENDER_VIDEO_MEM_USED), the hold at LOW (640x360): **DX12 3,300-3,710 MB, Vulkan 2,470-2,490 MB** (LORE cockpit),
3,136 against 2,457 (CLASSIC). The whole card's use rose by 3.2 GB on DX12, 2.4 GB on Vulkan. Textures and buffers are the
same on both; DX12's count has about 1.2 GB over them (why isn't traced; a guess: its 64 KB minimum a buffer). POTATO saves nothing
(3,468). 0.7.5 holds 120-360 MB more than 0.7.4 in most like pairs (the spread between runs is about 300, from the pilots
picked): the LORE cockpit's new Type-92 suit is six uncompressed 2048 pictures, 96 MB. Her benchmark: 4,099 MB at its
peak, 26 ms a frame waiting on neither CPU nor GPU. Likely, not proven: over a 4 GB card's budget, Windows swaps.

`--vram-list[=SECONDS]` lists the pictures loaded and what each takes (scripts/vram_list.gd): about 1 GB, most of it
uncompressed: set4 pilots 340-440 MB, the LORE cockpit 240, others about 200. BC7 takes a quarter.

### The pilots' and LORE cockpit's textures, shared and compressed (2026-12-16)

The same hold at LOW, LORE cockpit: DX12 3,300-3,710 -> **2,820-2,830 MB**, Vulkan 2,470-2,490 -> **1,910 MB**. 796 of the pilots'
picture files were copies; 203 shared ones (BC7, roughness / metal BC1) stand in (tools/pilot_tex.py). The encrypted pack doesn't zip, so
the download grows: pilots and cockpit 673 -> 1,183 MB, about +510 MB (worked out from the imported files, no build made).

### DX12's extra 0.9 GB: small buffers rounded up to 64 KB (2026-12-16; for 0.7.7)

Traced: Godot's D3D12 driver gives each buffer a resource of its own, rounded up to 64 KB. The hold has 15,233 of 64 KB or less:
80 MB asked for, **952 MB taken**. Vulkan doesn't round. The trial engine (tools/engine/README.md) packs those up to 256 KB into
shared 4 MB pages. The same hold, LOW, LORE cockpit, RTX 4090, quiet PC, three runs each, alternating:

| | fps | RENDER_VIDEO_MEM_USED |
|---|---|---|
| DX12, not packed | 231.5 / 227.2 / 222.7 | 2,958-3,039 MB |
| DX12, packed | 237.8 / 249.1 / 246.6 | 1,944-2,111 MB |
| Vulkan, the same engine | not measured | 1,916 MB |

On the card at HIGH, not packed -> packed: the hold 2,684 -> 1,752 MB, BEACHHEAD's hold 2,792 -> 1,819, the trunk fight 1,950 -> 1,430.
DirectX's checker (`--gpu-validation`) finds nothing new in the hold, BEACHHEAD's hold, the trunk fight and a mission reload
(`--reload-at`). Its messages only reach a debugger: a test build has to read the info queue itself. The first version, with no
pages apart for what the transfer queue fills, broke the rule that two queues may not write one resource (id 1047).
Pictures alike in all three scenes. Not tried: a 4 GB card, AMD or Intel, a whole mission, VR. Without enhanced barriers
(older Windows or drivers) it changes nothing.

`--vram-shot=FILE.png` with `--vram-list` saves the screen at that moment.

## 0.7.10 against 0.7.9, the released builds (2026-12-22, for 0.7.11; nothing changed in the game)

Both zips on the i5-12400 / RTX 4090, their own empty APPDATA, alternating. Harness: recordings/perf_0710 (ab.py, sec.py, scenes.json).

**On screen** (1080p, SHARP, RENDER THREAD SEPARATE, uncapped, a test pilot, 2 runs each; THE SEAWALL 2 + 3 with --cpuprof):

| | fps | 1% low | world GPU ms | video MB |
|---|---|---|---|---|
| fly-through | 221.9 -> 212.1 (-4.4%) | 90.3 -> 85.5 | 1.43 -> 1.51 | 2,425 -> 2,469 |
| BEACHHEAD hold | 190.2 -> 181.8 (-4.4%) | 68.9 -> 67.3 | 1.64 -> 1.72 | 3,185 -> 3,246 |
| SEAWALL hold | 183.9 -> 169.2 (-8.0%), again 168.5 -> 158.1 (-6%) | 76.6 -> 71.2 | 1.75 -> 1.87 | 3,052 -> 3,128 |

Headless CPU mean with a pilot (2 runs each, --cpuprof): fly-through +2.4%, BEACHHEAD +1.1%, FULL BATTLE +1.1%, SEAWALL hold and breach 0%.

- **The HUD's new marks** (FLIGHT PATH MARKER + COLLISION WARNING, both on by default): off -> on in 0.7.10's fly-through 220.5 -> 213.9 fps
  (-3.0%, 2 runs each), about 0.14 ms a frame. Most of that scene's loss. Not split between the two.
- The rest is thin: no other section over 0.04 ms headless. `wing.th.tree` (the AI's look for trees) 0.005-0.007 ms: nothing.
- NOT traced: why THE SEAWALL loses more on screen than headless; every section reads a little higher there.
- **A trap:** a bench with no pilot loaded shows `weapons` +0.09-0.18 ms (+3-5% CPU). Since 4216d60e7 `WeaponMeshes.player_type` normalises the livery with no
  pilot too; with one (`--test-callsign=REAPER`) both versions pay it. Bench with a pilot from now on.

**Old costs found on the way (in 0.7.9 too):**
- `player_type()` runs `Livery.normalize` over the whole fit each call, several calls a tick (marksman, two_handed, rack_ok...): about 0.1-0.15 ms a frame
  (the no-pilot 0.7.9 runs are the "without" case). Keep the answer until the fit changes. A fit with much paint or many decals not measured.
- BEACHHEAD's mop-up: `StoryDeaths._mop_tick` every 0.18 s takes 8-10 ms at first, over 5 ms for ~6 s, ~3 ms after (charged to `mission.follow`). It asks
  `los_exact` for every BETA left, also when its nearest wingman has already fired this turn. Cause by reading, matched by the timer and the cue.
- An AI TSF's pose: `mdl.arms` 13-15 ms once or twice a run (through wing.sh.pylon's catch-up, or its own frame). Not traced.
- THE SEAWALL breach bench: 81-93 ms once at T+30.0 in most runs of both, outside every section. Not traced.
- By reading, not timed: `HeavyLaser._pick` checks sight to every target before choosing the nearest, and 0.7.10's sight takes twice the samples
  plus the hard props. Sorted by score first, it could stop at the first it can hit.

**Fixed for 0.7.11 (2026-12-22; tools/perf_0711_test.gd is old against new, recordings/perf_0711 the runs):**
- The FLIGHT PATH MARKER was the HUD marks' cost, not the COLLISION WARNING (its look: ~20 us, 48 a second). Its smoothed strokes were rebuilt every
  frame: now two baked meshes moved and tinted (Hud._fp_mesh): 51 -> 3 us a frame, draws 655 -> 645. Worst pixel 0.09 off the old one. The fps gain
  was not measured: identical windowed runs differed by ~10% that morning.
- The gun: Pilots.sortie_gun works out only the hands (Livery.hands_only), once a frame or when the fit is replaced: 18 -> 0.6 us; launch options read
  once, no list made for "issued". player_type is ~10 us a call in all. 3,003 random fits give the same guns.
- _mop_tick: ~11 -> ~5.5 ms a turn over the first seconds (dev engine, old and new run side by side), same end (14.0 s, 913 out of reach). CORRECTION to
  the above: most of it was finding each BETA's nearest pilot (~960 left), not the sight lines.

**Traced after that (2026-12-22; nothing changed in the game, all in 0.7.9 too):**
- THE SEAWALL breach's 81-102 ms at T+30: `PilotRadio._banter`, the pick of a lull's exchange. For every exchange (92) and every pair of living
  generated pilots it asks `can_cat`, and each `pick` walks all 729 pool lines for the category's few. With timers on: 181 ms once, 566 can_cat, 168 ms
  of it there. Found by probes between nodes, 3 of 3 stalls caught by name or timer. By reading, any mission's lull with two or more generated
  pilots can do it, every 30-60 s (15 s after a lull with nothing to say); measured only in this scene. Fix: the pool's lines listed by category once.
- The AI TSF's arms, 12-14 ms once: `MechV3.sword_obstacles`, the first time a machine shape has a two-handed sword in hand. Fix: made at load.
- `HeavyLaser._pick`: 8.3-8.5 ms a pick (hh_heavy_site, 2 picks). Fix: score first, test sight best first, stop at the first it can hit.
- THE SEAWALL hold's on-screen loss (+0.39 ms a frame, the 3 + 3 --cpuprof runs re-read): ~0.15 ms is more physics ticks a frame, because the frames
  are longer (0.357 -> 0.380 at ~6.6 ms); ~0.08 the HUD (mostly the marker, since fixed); the rest small rises (a tick: wingmen +0.11 ms, swarm
  +0.05), no single cause. The world's GPU time +0.13 ms alongside. NOT re-measured on screen with the fixes: other chats' runs had the PC busy.

**Those three fixed for 0.7.11 (2026-12-22; tools/perf_0711b_test.gd is old against new):**
- PilotRadio: `cat_lines` lists the pool by category once (237-535 -> 3-6 us a look, 440 categories alike), and `_banter` asks each pilot and
  category once a pick (~565 -> ~285). The long pick in the breach: 181 ms -> 14 ms with the timers on, the PC at 100% from other runs in the second.
- `MainProf._warm_swords` makes `sword_obstacles` for every machine flying on the first frame (~26 ms there on the busy PC, none later; before, 28 ms at
  T+7 in the same scene). Its boxes against a mid-fight one's: the chest within 1.4 mm, the head within 7 mm. A machine shape that arrives later still pays once.
- `HeavyLaser._pick` scores first and stops at the first it can hit: worst 8.5 -> 1.2 ms in hh_heavy_site; 5,000 random picks alike, ties too, a quarter of the
  sight checks. With nothing in sight it still asks everyone.
- Not measured: the fps on screen.

## AUTO-CONFIGURE GRAPHICS after the crash reports (2026-12-23, for 0.7.12)

**What the reports said** (Sentry, 0.7.7 to 0.7.11, up to 2026-12-23 11:58 UTC): 13 events inside a test flight, 9 on Intel
integrated graphics, and all 7 confirmed lost devices there; they died loading, warming up or just after, never well into a
flight; light settings didn't always save them (UHD 620 at POTATO, Iris Xe at RETRO). In play, 7 of a day's 8 graphics
failures were integrated chips already on POTATO or RETRO, two of them out of memory with 2 GB or less free. An RTX 4090 at
0.7 ms of GPU a frame died loading pass 2 (i9-13900K, not a graphics load) and was held to POTATO for it.

**What the stress test and the missions said**: 30,000 BETA against 2,000 (RTX 4090 / i5-12400, 1080p SHARP, one thread, Vulkan):
78 against 103 fps, CPU 7.6 against 5.3 ms, GPU 3.0 against 2.2 ms; approximate, another Godot was running. BEACHHEAD and SEAWALL
run 16-30% longer frames than the fly-through and use about 700 MB more video memory, so "the heaviest fight in the game" was wrong.

**What changed** (scripts/auto_config_logic.gd, auto_config.gd, auto_config_panel.gd):
- Ceilings by the kind of card (gpu_class, limits_for): old / mid / strong integrated, 8 GB PCs one lighter, cards with 2 GB
  and 4 GB of their own. Video memory comes from Windows' registry (adapters). A second flight that would repeat the first isn't flown.
- Room for the biggest missions (_decide_room) where it costs neither the target nor a clear picture. The first version
  always kept it: a CPU just short of 60 there dropped a 4090 to RETRO at 50 fps. The results give an estimate for them.
- MODEL DETAIL's CPU cost at TSF ANIMATION RANGE NEAR x 0.73: it was measured before NEAR existed, so picks were too low.
- LIT GROUND, LIGHT SHAFTS, HEAT HAZE, BETA CLARITY and TSF ANIMATION RANGE are set too (a POTATO pick left them on). SHADOWS and
  VOLUMETRIC HAZE go off at RETRO and under. ANTI-ALIASING waits until the resolution can't go up.
- A CPU-bound rung with a picture under RETRO now steps the target down too (it only did when the top rung held).
- A crash record holds for the card whatever the renderer, until the driver or the game changes, and isn't held against a card
  that was hardly working. USE SAFE SETTINGS: a light pick with no flight.
- Crash reports have a "Graphics test:" line (flight, settings, phase) and the video memory in use.
- On integrated graphics the paused warm-up is drawn at 30 fps: a precaution, not proven to help.

**Estimates, not measured**: the four small GPU knobs' costs, VOLUMETRIC HAZE's, the ceilings themselves. No integrated GPU was
here to test on: the weak paths ran with --autoconfig-gpu=old on the RTX 4090. Tests: tools/autoconfig_unit.gd, the
menu-autoconfig cases in tools/qa_sweep.py.

## 0.7.12 so far against 0.7.11, and what a mission's load is made of (2026-12-24, the Performance Agent)

**In a mission: no slower.** Master 5b85f7d5b (147 commits on) beside the released 0.7.11, headless, both at once, one round, no
script errors. Mean CPU ms a frame, old -> new (a busy PC: only the differences count): sea wall hold 21.38 -> 21.72, sea wall breach
20.90 -> 21.19, BEACHHEAD hold 17.41 -> 17.75, LASERJAGD hold 13.70 -> 13.77, fly-through 14.14 -> 14.06. No section moved by more than
0.13 ms. The new features' code only runs while they're in use. Not measured: the screen's side, and the big spire battle.

**A new tool: Godot's own profiler, function by function, from the command line.** `godot --headless -d --profiling ... -- <flags>`:
the first FRAME block is the whole load, then one sampled frame a second. "self" includes engine calls, and scripts started through
them (add_child -> _ready, .new() -> _init). The log's own crash.gd lines (_log_message, _redact) are the profiler printing: ignore them.
A test run has an empty build cache of its own; for a normal load give it --build-cache=<name> and run it twice.

**Fixed (the same result each time):**
- 8e63bd77c: THE SEAWALL's art was preloaded by its scripts on every map. Loaded by the map's build now: 139 MB less elsewhere.
- 72f01f1dd: the machines' meshes. MechV2.append_mesh, MechV3._glb_meshes and MechModel._bake_silhouette went corner by corner in
  script; they hand Godot whole arrays now (a packed array times a Transform3D, SurfaceTool.create_from_arrays). MeshLod's clustering
  used an Array as every vertex's key and sorted every triangle: 3x faster, and its hopeless rounds are skipped. A paint the disk
  cache hasn't seen pays for it, so does every first load after an update.
- 0d2d8a32d: PilotPortrait looks a picture up once (11 ms in one frame as a flight checked in), DebugScenes.preset is kept
  by id (a debug or PLAYTESTING scene read all the scene files ~30 times).

THE SEAWALL's build, headless, old and new in turn, two rounds: **10.5 -> 9.15 s** with a warm cache, **16.1 -> 13.2 s** with an empty one.
Checked byte for byte: every surface of ten machines in two paints, 417 LODs, 1,955 parts; --build-cache-verify: 405 LODs match.

**What's left in a load:** the script graph itself compiles once a launch (~4 s here with the profiler on), zone_trees' cached path
(1.1-1.6 s: ground_kind, _add_tree_solid), zone_props._free (0.6-0.9), Vat.fetch (0.5-0.8), CityBuild (~1.0). VOX_ALBEDO
(voxel_tunnels.gd, 16 MB) is still preloaded on every map: its files were being worked on.

## 0.8.1: what an AI TSF costs now, the far pose and the third tick (2026-12-30, both ON from 0.8.1; `--far-pose=0 --ai-third=0`: as before)

**The released 0.8.0** (headless, tsff_<n>): 15 AI TSFs add ~4.4 ms a frame, ~0.3 ms each (0.76 in December's profile): the AI's
update 2.7, the animation 1.1. 27 add ~7.2. Moving a machine is only ~3 us; the update is spread thin over script, no part over a fifth.

**THE FAR POSE** (`--far-pose=1`, scripts/far_pose.gd): under 186 px on screen (~100 m at 1440p; the zoom brings the full pose back) a
TSF is posed from a table of the real animation, the aim live. ~90 us a pose against ~250; the crude pose it replaces is hardly cheaper
than the full one. 72-81% of what asks can use it (no table for a sword out, a shield, a slide, a reload, a lost part).
**THE THIRD TICK** (`--ai-third=100`): an AI TSF past 100 m that updates every 2nd tick takes every 3rd, its turn carried on between.
Not with the half-rate AI on (every 4th tick would cost it rounds). From 250 m it did nothing here: the fight is nearer than that.
Another machine's footprints are looked for every 6 ticks (`--prints-slow=0`: as before): too small to see in the totals.

Old and new at once, ms a frame, a busy PC (only the differences count):

| TSFs | trials | animation | AI update | process + physics |
|---|---|---|---|---|
| 15 | far pose + third tick from 250 m | 2.01 -> 1.66 | 3.56 -> 3.51 | 14.52 -> 14.08 |
| 15 | far pose + third tick from 100 m | 1.85 -> 1.30 | 3.12 -> 2.68 | 12.47 -> 11.41 |
| 27 | far pose | 2.82 -> 2.02 | 5.57 -> 5.47 | 17.88 -> 17.08 |

**The tables** (done later the same day): made in the mission's load for every machine flying (main_prof.gd _warm_swords -> FarPose.warm),
~0.4 s a machine shape and gun fit the first time after an update, ~9 ms from the build cache after. A machine that comes in later has
its own made 1 ms a frame (the longest slice seen 4 ms, its machine built in one frame of ~9 ms), on the full pose until then.

**The fight's outcome** (tools/perf/fight_ab.py, old and new at once, 45 s fights of mortal AI pilots, 116 fights, no script errors):

| fights | trials | lost | kills a pilot | rounds a second |
|---|---|---|---|---|
| 32 of 12 pilots, every class, half under a Laser-class | both | 4 of 192 -> 0 of 192 | 44.5 -> 45.0 | 18.7 -> 18.5 |
| 28 of 4 ROOKIE / PILOT against ~600 BETA | both | 7 of 56 -> 2 of 56 | 51.5 -> 52.0 | 17.8 -> 17.9 |
| 56 of the same | third tick only | 8 of 112 -> 8 of 112 | 53.4 -> 49.3 (p 0.06) | 18.5 -> 18.3 |

No difference shown. The first two rows' fewer losses (p 0.02 together) didn't come back in a fresh set, all told 19 -> 10 of 360 (p 0.13);
the last row's kills are the one to watch. Pilots were on every 3rd tick 57-71% of the time.

**Still open**: neither is flown by a person, and the diagonal walk is the loosest match.
Tools: tools/far_pose_check.tscn (time and joints, move by move), tools/far_pose_clip.tscn (the clip, recordings/perf/far_pose_now_vs_baked.mp4),
tools/perf/fight_ab.py (fights, old against new).
