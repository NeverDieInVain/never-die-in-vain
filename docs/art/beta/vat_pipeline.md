# BETA in Blender, baked to vertex animation textures (VAT)

The swarm draws BETA as MultiMeshes, hundreds at a time, so no skeletons at runtime: a model is
rigged and animated in Blender, every frame of every cycle is baked to two textures, and
`shaders/swarm.gdshader` plays them back per instance (its own cycle, phase and blend). First used by
the Destroyer-class (`tools/blender/destroyer_v2.py`); the same pipeline is meant for the Tank-class
and the rest.

## 1. Blender: model, rig, actions (`tools/blender/vatlib.py`)

Write a `tools/blender/<kind>.py` that builds the mesh, an armature and its actions, and imports
`vatlib` (see `destroyer_v2.py` for a full example). Run headless:

    blender -b --python tools/blender/<kind>.py -- build        # (Blender 5.2: C:\Program Files\Blender Foundation\Blender 5.2\blender.exe)

What `vatlib` gives you:

- `G(x, y, z)`: a point given in Godot's frame (x right, y up, z back; the creature faces -z) as a
  Blender vector (Blender: front -Y, up +Z). Author in Godot numbers so they match the game's
  constants (collision boxes, pivots).
- `Rig(armature)`: pose from armature-space rigid transforms. `rig.reset()`, then `rig.set(bone, T)`
  for any bones you move (T: 4x4, rest -> posed, armature space; untouched bones stay at rest, not
  following their parent - set every bone you want carried), then `rig.key(frame)` keys location /
  quaternion / scale on every bone (quaternions kept continuous). `rot_about(pivot, mat3)`,
  `euler3(pitch, yaw, roll)` (pitch + nose up, yaw + to its left) and `frame(head, tail, hint)` (for
  T = frame(posed) @ frame(rest)^-1 on a bone placed by its joints) build T's.
- `two_bone_ik(root, target, la, lb, pole)`: the knee for a leg (solve the joint, place the bones
  with `frame`).
- `new_action(arm, name)` / `use_action(arm, act)`: one Blender action per cycle (fake user), keyed
  at your own frame numbers (store them as custom props, e.g. `act["vat_first"]`).
- `bake_vat(arm, mesh_obj, cycles, pack_dir, extra_meta)`: evaluates the skinned mesh (armature
  modifier) at each frame of each cycle and writes the **pack**. `cycles` =
  `[{name, action, first, frames, fps, loop}]`; a loop samples `frames` keys (`first` ..
  `first + frames - 1`, its last key repeating the first is not baked), a one-shot samples its end
  pose too.
- `vertex_colour_material`, `setup_render`, `look_at`, `render_still`: EEVEE review renders.

Mesh conventions (as `BetaMeshes` / the shader's header): a point colour attribute **`Col`**
holding the game's COLOR values (sRGB; alpha 0.5 = chitin, 1 flesh), float point attributes
**`part`** (UV.x, the rig part) and **`surf`** (UV.y, the surface: `BetaMeshes.SURF_*`), int
**`grp`** (corpse damage group). One Godot vertex per Blender vertex (the VAT column is the vertex
index): make hard edges by building separate vertices, not by split normals.

## 2. The pack (format)

`pack_dir/`: `mesh.json` (rest mesh in Godot's frame: verts, normals, colors rgba, uv, groups,
tris, vertex_count), `pos.bin` / `nrm.bin` (float32 xyz per vertex per frame, cycles back to back),
`cycles.json` (`vertex_count`, `total_frames`, `cycles: [{name, start, frames, fps, loop}]` and
whatever `extra_meta` you passed - e.g. the Destroyer's footfall phases). Packs are build output:
keep them out of git (scratch or `builds/`).

## 3. Godot: import (`tools/vat_import.gd`)

    "$G" --headless --audio-driver Dummy --path . --script tools/vat_import.gd -- \
        --pack=<pack dir> --out=res://assets/beta/vat/<kind>

writes (committed) `assets/beta/vat/<kind>_mesh.res` (ArrayMesh: UV2 = (VAT column, 1); custom AABB
over every frame; meta `vat` = cycles.json + `w`, `rpf`; meta `vat_groups`), `<kind>_pos.res`
(RGBAH) and `<kind>_nrm.res` (RGBA8). Texel of vertex i in frame f: `(i % w, f * rpf + i / w)`, w =
min(vertices, 4096).

### Levels of detail (`--lods`)

Lower LODs are index lists over the same vertices (so the VAT animates them unchanged): the
vertices clustered on a grid within their corpse group (legs on finer cells so they stay as
walking stubs, the crest a little finer than the body), each cell snapped onto its existing
vertex nearest the cell's middle; teeth, gums, lips and bristles dropped. The grid is coarsened
until the triangle target fits. Each is a Godot mesh LOD whose key is set so it switches at the
given distance at 1080p: key = d x 2 tan(fov / 2) / 1080 (fov 66: the cockpit camera; Godot's
mesh_lod_threshold 1 px; at a higher resolution it switches further out by itself, and the zoom
inset, being the rendering camera, gets its own screen-size choice). They're also kept in the
mesh's meta `vat_lod_idx`; `Vat.lod_mesh(vat, level)` gives each as a mesh of its own (for a
future per-creature distance banding). `tools/preview_destroyer_lod.gd` shows them side by side.

Caveat: the swarm draws each kind in 700 m chunk MultiMeshes and Godot picks a MultiMesh's LOD
for the whole MultiMeshInstance by its distance (to the chunk's bounds), so today the switch is
per chunk, not per creature: everything in the player's own chunk draws full. The swarm's mid node
(`lod_bias` at its minimum, beta_near .. beta_mid) draws the lowest LOD; the far block beyond.
Per-creature distance bands (moving creatures between per-band MultiMeshes) are a separate task.

| Destroyer (v12) | triangles | switch (1080p, fov 66) |
| --- | --- | --- |
| full VAT mesh | 3805 (budget 3900) | - |
| mid LOD (VAT) | ~900 | 110 m |
| low LOD (VAT, still galloping) | ~300 | 275 m (and the swarm's mid node, beta_near .. beta_mid) |
| far block (`BetaMeshes._destroyer_far_hex`, static) | 216 | beyond beta_mid (and the whole-formation boxes) |

At 1080p / fov 66 a 19 m Destroyer is ~140 px tall at 110 m, ~55 px at 275 m, ~27 px at 550 m.

## 4. Runtime (`scripts/vat.gd`, `shaders/swarm.gdshader`)

- `Vat.fetch("<kind>")` -> `{mesh, pos, nrm, info}` (or `{}`), `Vat.apply(material, vat)` sets the
  generic uniforms (`vat_on`, `vat_pos`, `vat_nrm`, `vat_w`, `vat_rpf`, `vat_cyc[8]`),
  `Vat.cycle(vat, "gallop")` the index to use in the shader, `Vat.frame_positions(vat, frame)` /
  `frame_normals` read a frame on the CPU (corpses from a death's last frame).
- In the shader: the generic block at the top (`vat_vertex(UV2)`, `vat_add(cycle, u, vertex, w, p,
  n)`). Each kind's own branch picks the cycles, phases and weights from its INSTANCE_CUSTOM state
  and blends them; procedural extras (flinch, lean, size jitter) go on top of the result. A mesh
  without UV2 (far boxes, the procedural fallback) is never VAT-driven.

Cost: one texel fetch per vertex per channel per frame sampled - a single cycle is 4 fetches
(two frames x position, normal); blend only cycles with weight > 0. Texture memory: vertices x
frames x 12 bytes (Destroyer v12: 3438 x 222 = 8.7 MB: 5.8 MB positions RGBAH, 2.9 MB normals RGBA8).

## The Destroyer-class (first user)

`tools/blender/destroyer_v2.py` (`build` / `render <dir> [cycles|none]` / `bake <pack>`), `.blend`
in `docs/art/beta/blender/destroyer_v2.blend`; then

    "$G" --headless --audio-driver Dummy --path . --script tools/vat_import.gd --         --pack=<pack> --out=res://assets/beta/vat/destroyer --lods=900:110,300:275

A six-legged hexapod (the Developer's paint-overs, docs/art/beta/refs/destroyer_paintover_*.png, and
anime ref 2): a big angular crest shell skirting six short stubby legs, about a TSF tall.
`blender -b --python tools/blender/destroyer_v2.py -- clipcheck` tests every baked frame of every cycle
for anything poking out through the crest (0 as committed); `render` also writes an orthographic
front view beside an 18 m TSF stand-in (model_scale_tsf.png). No downloaded animation or model was
used: everything is built and authored by the script.
Cycles idle, walk (a front-to-back metachronal ripple), trot (tripods), gallop (the pair bound:
hind, middle, front, then the suspension), skid (loops; walk / trot / gallop on Swarm's stride
clock, phase 0 the left front plant in each, blended by speed: walk .. trot over 7-13 m/s, trot ..
gallop over 20-30), windup (from Swarm._d_wind's code, z = -2 - beta_t), death (on the live mesh
from its fall, Swarm._falling_d, then the corpse mesh: BetaMeshes._destroyer_dead_vat, built from
the death's last frame). Its shader branch is the Destroyer's (`bound`) block; `--destroyer-vat=off`
falls back to the procedural model, gallop and fit (Swarm._D_VAT). Footfalls / dust:
BetaFootfalls._d6_feet (the plants from the pack, on the shader's own stride clock).

### The crest rework (2026-10-13: holes from behind, plates clipping and flickering)

What was wrong, and what `destroyer_v2.py` does now:

- **Inner faces in the outer faces' plane.** Each plate's inner face was pulled toward the plate's
  middle, so near its ends and all up its fins it lay in the outer face's own surface: two surfaces
  of different colours at one depth (z-fighting, worst at range). Now (`plate`) the inner face sits
  behind the outer one along the plate's own surface normal (plus a smaller pull inward, so the rims
  stay bevelled), and the dome thins toward its prow (the mouth sits right behind the point).
- **Half the faces wound inward.** Both sides were built from the same grids mirrored, so one side's
  facets, inner faces and rims faced in: lit as their own backs (the dark / blown-out facets that
  flicked as the crest moved). Every face is now wound outward (`_tri`).
- **Plates cutting through each other.** The upper panel's lower edge ended level with the lower
  panel's upper edge (they crossed all along the seam); the seam tissue ran from a plate's outer
  edge to a point a set height off the shell, inside the plate above; the lifting panels swung about
  their middle line, driving their upper edge in through the plate above. Now the upper panel's edge
  tips out less (`slope` 0.3) and the lower panel stands off 2.0 m; each panel is kept PLATE_CLEAR
  off the plates it lies over (sampled across its whole inner face, lifted by at most PUSH_CAP so the
  silhouette stays the approved one); the tissue runs from under the plate's upper edge straight down
  onto the plate below; the panels hinge on their upper edge (`Poser.hinge`); the dome's fins flare
  up rather than out across the panels' fins (`FIN_DIR`); the dome halves meet exactly at the keel.
- **The levels of detail.** `vat_import.gd`'s grid clustering collapsed each plate's outer face,
  inner face, rim and seam tissue onto the same few vertices: coincident triangles of different
  colours (the white speckle at range) and holes; the low LOD's crest was a flat lid. The crest now
  brings its own LODs (mesh.json `crest_lod`: each plate's outer face on a coarser grid of its own
  rows, the mid LOD with its inner face too; no rims, no tissue), the clustering only does the rest.
- **The idle shudder** moved each vertex along its own normal: the faceted plates cracked open and
  crossed. It now pushes out from the body's long axis, a function of position alone.

Not depth precision: Forward+ has a reversed-Z float depth buffer (swarm cameras near 0.5 m), and the
far stand-in's dithered hand-off draws the LOD and the stand-in on complementary pixels (no overlap).

Checks: in the rest pose and baked frames
of every cycle, crest triangles lying within 12 cm of a near-parallel crest triangle from another
surface 64 -> 4; crest triangle pairs intersecting 273 -> ~159 (what's left is mostly the seam
tissue's root sunk into the plate it grows from); `clipcheck` 1 (a front toe at the skirt's edge in
one walk frame). Measured by `tools/blender/destroyer_crestcheck.py`. Look: `tools/preview_destroyer_shots.gd` (rear by LOD, close up frame by frame, at
range).

The gallop's flow (the Developer: "still stilted"): the heavy parts follow the body a beat late and
overshoot (`pose_gallop`: the crest and head lag its pitch, the tail's two halves trail it as a wave),
the landings sink into the legs that take them, and a swinging foot carries the stance's speed into
its swing (`foot_cycle`, a Hermite curve: no dead stop at toe-off or touchdown). Swarm KINDS
destroyer accel 28 -> accel_top 10 m/s2 (~3.2 s to its top speed, was ~5 s; top speed unchanged).

### v11: the Developer's Meshy reference and paintings (2026-10-13)

References (third-party / raw, untracked, never committed): `models-inbox/destroyer-meshy.fbx` (a Meshy
model, 1.4 M triangles, face broken: "it shows you the overall size and scale of the creature including its
crest ... adapt the model you've got") and `art-inbox/destroyer/1.png`, `2.png` (front and rear 3/4
paintings). Used for measurement and look only: the crest is redrawn procedurally and low-poly in
`destroyer_v2.py` (no imported or decimated reference geometry); our face kept.

Measured (the Meshy model scaled to our 20.15 m height; ours before in brackets): 35.7 m long, 22.7 m wide
(43.5, 31.0); the crest from the prow back over ~0.6 of the length (0.635), peaking at the rear tips ~0.61
of the way back (0.635); an arrowhead from above, ~9.7 m half-width at most (15.6 with v10's outward fins),
narrowing steadily to the prow; the prow a hooked beak ~2.2-2.4 m off the ground (1.8); three layers of
pointed, leaf-shaped plates (a narrow keeled prow leaf, an upper and a lower leaf a side, each starting
further back), their rear tips standing up into a crown ~4 m over the hump; the back highest right behind
the crest (~16 m) sloping to a blunt rump (ours: highest at the rear); six thick ringed legs, the front pair
~0.4 of the way back (0.26), ~4-4.8 m thick, the belly 3.6-5.5 m up (2.4-3.4), the feet +-8.5-9.9 m out
(+-7.8-9.0). (The paintings draw four legs; the lore's six kept, as the Meshy model has.)

Kept: the in-game size (height ~20.2 m, length ~44 m: Swarm's hit boxes, crest surface, spacing and weak
points unchanged), the face, the rig and every cycle (the gallop's bound and follow-through), the crest's
quality rules (closed slabs, outward winding, PLATE_CLEAR, top-edge hinges, own LODs), the budgets, one
material. Changed in `destroyer_v2.py`: HELMET (final numbers, CREST_SCALE 1) narrower, rising steadily to the
rear, a hooked beak; PANELS a narrow dome (t 0..0.4) and bigger leaves; FIN_DIR / FIN_LEN the tips standing
up (the dome's one tip on its keel; `plate(keel=True)`: the two halves share the keel's normal, so they meet
exactly underneath); LEGDEF set back and longer, thicker ringed legs (ring lobes); the hump behind the crest,
the rump; the mouth set 1.4 m further back and narrower under the narrower prow; `build_shards` (rows of dark
green scale-shards on the flanks, plain surface: dropped in the LODs like the bristles), more bristles;
BODY_TRIS 2530 (2700). The death's front legs fold under, not out (the skirt is right over them).
Colours (the paintings): vertex colours sea-green washed magenta-purple toward each leaf's lower edge and
point; the swarm shader's Destroyer crest branch reads that wash, adds magenta blotches, big dark purple spots
with orange-red centres haloed magenta, and fine streaks; its body palette a warmer tan; its plain surfaces
(bristles, shards) keep their own colour (no eye gloss). The creases stay the BETA family's wet dark red,
a little browner. BetaMeshes: the far block and the corpse wounds' hip / tail points follow (v11).

Checks (before -> after): crest z-fighting tris (rest / gallop frames) 4 -> 3, windup 9 -> 8 / 6; crest
interpenetrating pairs 157-162 -> 33-48 (no crest-body pair in any checked frame; what's left is the seam
tissue's roots); clipcheck 1 -> 2 (two flank-shard vertices in one death frame). Triangles 3900 -> 3835 (crest
656, its LODs 176 / 96), mid 900, low 299. Sheets: builds/trailer/destroyer_ref/ (local, untracked).

### v12: the Meshy model copied (2026-10-14)

The Developer: "copy the destroyer mesh exactly; yes 6 legs"; the coordinator: at our 20.15 m height, the
reference's proportions (~35 x 23.5 m; Swarm KINDS len was already 36). Still our own low-poly geometry
(no reference triangle is used): its shape is measured and rebuilt.

1. `blender -b --python tools/blender/destroyer_ref_sample.py -- models-inbox/destroyer-meshy.fbx <sample.pkl>`:
   the reference scaled to 20.15 m in Godot's frame, sampled: every surface crossing along rays cast in
   onto a curved axis inside it (a cylindrical map of its outer surface), its volume (voxels), its feet.
2. `python tools/destroyer_ref_fit.py <sample.pkl> docs/art/beta/destroyer_ref_fit.json`: the crest's cells
   told from the lumpy body by the surface's roughness, split into plates along the creases between them,
   each given its role by where it lies (the lens' two halves, an upper and a lower leaf and a blade a
   side; the reference is asymmetric, each side its own), made disjoint (the outer layer keeps a cell two
   claim), and gridded on one shared set of rows (so where two plates meet their edges are sampled at the
   same points), each point on the reference's outer surface; the leaves' rear tips found as the highest
   point behind each; the body's volume less the crest's packed with spheres; the six leg columns. The
   JSON (~40 KB of derived numbers, committed) is all destroyer_v2.py needs: the .fbx stays untracked.
3. `destroyer_v2.py build`: each plate our own closed slab on its grid (`plate`, outward winding, keels on
   both of the lens' edges shared exactly, edges drawn in where plates meet, leaf points kept TIP_WIDTH
   wide, the lower leaves' and blades' edges kept up over the front legs), its own LODs; the body our lobes
   on the spheres (kept clear under the plates), the legs' columns as lobes, our face under the crest; the
   rig's legs on the columns (LEGDEF per side), the same cycles.

Silhouettes (rest, orthographic, 1 px = 4 cm): the reference's outline within 0.5 m of ours for 83% of
its length (its hair-thin bristles are most of the rest), ours within 0.5 m of its for 95-98%; IoU front
/ side / top / 3/4 0.91 / 0.90 / 0.94 / 0.89; more than 0.5 m out: front 3.1 m2, side 5.5, top 3.1, 3/4 5.8, rear 3.1
(the lens' underside behind the gap under it, the lowest blade edges, the leaf points, bristles).
Triangles 3805 (crest 1180, its LODs 272 / 60; body 1970), mid 900, low 300; 3438 vertices, 8.7 MB VAT.
Crest checks: z-fighting crest tris 12, crossing pairs 25-31 crest-crest (the lens' rims against the upper
leaves' front edges) plus 6 / 14 crest-body in two gallop frames (v11 3 / 33-48, v10 4 / 159).

Gameplay (scripts/swarm.gd, size and damage constants only): D_BOXES (5 boxes: legs, lens, leaves,
body, haunches), D_FRILL, D_CREST_COVER, D_BACK_Z 5, D_RIM_Y 6.5, D_LIP_X 6, D_LEG_Z, D_BELLY_*,
D_SPACING 30 -> 27, mouth_at; the damage zones `d_damage` / `d_zone` (KINDS hp 40 -> 60): see the table
there; `tools/destroyer_ttk.tscn` measures time to kill per direction, aim and weapon. BetaMeshes: the
far block, the corpse rules (D_HIP); the swarm shader: a corpse's wounds no longer painted as crest (the
bright magenta slab at the corpse swap). `tools/preview_destroyer_death.gd`: the death and the swap.

Damage (the Developer: "they die too easily to guns"), multipliers [36 mm, 120 mm]: the crest from ahead
(within CREST_ARC_DEG 65 of its nose, or any shot the crest covers, D_CREST_COVER) [0.02, 0.05], a 120 mm
round meeting it square (D_CREST_AP_SQUARE 0.25 of the way off its normal) 0.85 instead; the flanks under
the side leaves [0.35, 1.0]; legs [0.5, 1.0]; belly [0.8, 1.25]; the back (behind D_BACK_Z, or plunging)
[1.0, 1.5]; hp 40 -> 60. A crest hit glances (sparks, `Weapons._ricochet` via `Swarm.d_zone`), the rest
bleed. Time to kill, one TSF with two weapons (`tools/destroyer_ttk.tscn -- --x [--rules=old]`), before ->
after, 100-300 m: rifles from ahead at the crest never -> never (legs past it 0.5 -> 7-44 s), flank body
0.8 -> 3.2 s, legs 0.5 -> 2.2 s, rear 0.5 -> 1.1 s; 120 mm from ahead never -> 2.1-2.5 s (square on the
lens), flank 0.4 -> 0.6 s, rear 0.4 -> 0.4 s.

Fixed after v12 (it showed it): `Swarm.story_bring` keeps the creature in its formation, so one brought
5 km from its formation's centre (destroyer_impact `--dimpact-test`) drew as the whole-formation far boxes
(`ffar_*`, visible past `_lod_mid` + the formation's reach from its centre) even up close. Chunks wholly
outside the formation's extent are now "out" (`Swarm._chunk_out`, `_ffar_redirect`): no visibility parent,
and their creatures' whole-formation slots go to an undrawn sink, so their own chunk draws them at every
distance. Every kind.

## The Tank-class (second user)

`tools/blender/tank_v2.py` (the model: metaball base form + flayed-muscle relief, decimated; the
grin, sensor, arms, legs as pieces), `tank_v2_tex.py` (UVs, split along the seams, the 1024 albedo
baked from the analytic muscle field), `tank_v2_anim.py` (armature from the recorded joints, the
cycles idle, walk, run, crouch, air, land, cling, death; the pack), `tank_v2_extra.py` (the mid LOD
as an index list over the same vertices, the four corpses, HatchCam's hand parts). `.blend` in
`docs/art/beta/blender/tank_v2.blend`. Rebuild everything:

    blender -b --factory-startup --python tools/blender/tank_v2_anim.py -- --out <pack> --tex <pack>/albedo.png
    "$G" --headless --audio-driver Dummy --path . --script tools/vat_import.gd -- --pack=<pack> --out=res://assets/beta/vat/tank --albedo=<pack>/albedo.png
    (and each <pack>/corpse_deadN -> res://assets/beta/vat/tank_deadN, <pack>/hand_X -> res://assets/beta/vat/tank_hand_X)

HatchCam's reaching arm (`tools/blender/tank_hand.py`, also run by the full rebuild: closed, welded
forearm, palm + thumb and four fingers on knuckle balls round their pivots, its own 512 albedo) on its own:

    blender -b --factory-startup --python tools/blender/tank_hand.py -- --out <pack> [--render DIR]
    for X in forearm palm finger0 finger1 finger2 finger3: vat_import.gd -- --pack=<pack>/hand_X --out=res://assets/beta/vat/tank_hand_X
    (the albedo with any one of them: --albedo=<pack>/hand_albedo.png --albedo-out=res://assets/beta/vat/tank_hand_albedo.res)

The importer's extras it added: mesh.json `custom0` (ARRAY_CUSTOM0: the Tank's texture uv, the
procedural rig's weight, a vertex-colour flag), `lod_mid` / `lod_key` (metas MeshLod.with_mid
uses), `static: true` (no pos.bin: a corpse or a part), `meta` (copied onto the mesh),
`--albedo=<png>` (a mipmapped texture resource). Its shader branch: the Tank-class v2 block
(`tank_vat`, TV_*), the procedural rig as the fallback (`--tank-vat=off`, and the puppets the
caller places). See BetaMeshes.tank_setup.

### The Tank-class's LOD chain (the scheme for the other kinds to follow)

All on the VAT mesh's own vertices (index lists: the VAT, rig and colours work unchanged), made in
Blender by `tank_v2_extra.lod_chain` and attached by `MeshLod.with_mid` from the mesh's metas:

| level | triangles | what's kept | Godot LOD key | switches at (1080p, ~75 deg view) |
|---|---|---|---|---|
| full | ~1760 | everything (texture up close) | - | under ~100 m |
| mid | ~430 | body/pod decimated per piece, limbs + fingers as crossed ribbons, grin bands | 0.14 m | ~100 m |
| low | ~106 | body, pod, legs and arms as flat ribbons, a grin band each row | 0.36 m | ~250 m |
| far | 60 | `BetaMeshes.tank_far`: boxes (face-body, pod, raised arms, legs' ring) | (swarm far node) | past `beta_mid` (1200-3000 m by quality) |

A key k switches where k is under `mesh_lod_threshold` (1 px) on screen: about 700 x k metres at
1080p with a ~75 degree view; Godot measures it with the rendering camera, so a zoomed view (the
scope inset) keeps the fuller mesh further out. The swarm's mid node (lod_bias ~0, from `beta_near`)
always takes the lowest index LOD (the low). Caveats: Godot picks a MultiMesh's LOD per
MultiMeshInstance from its chunk's bounds (700 m chunks), so everything in the camera's own chunk
draws full; per-creature distance bands are a later Swarm change (keep the LOD index lists on the
mesh: metas `lod_mid` / `lod_low`). Past ~70-100 m the shader drops the texture for the vertex
colours (the LODs' corners straddle UV islands), the same colours, flat.

## The Laser-class (third user)

`tools/blender/laser_v2.py` (the model after `docs/art/beta/refs/laser_ref_dev.png`: metaball body and
eye pods with a two-lobed trunk, ~30 sac domes a flank, eyeballs + lids, bulb-tipped tendrils, the
ribbed underbelly, legs; its texture computed per texel through tank_v2_tex's
`bake_texture(texel_fn=)`), `tools/blender/laser_v2_anim.py` (the armature from its joints via
`tank_v2_anim.build_armature(J)`, the cycles idle, walk, fire, death; the LOD chain; four corpses from
the death's last pose; review renders and clip). `.blend` in `docs/art/beta/blender/laser_v2.blend`.

    blender -b --factory-startup --python tools/blender/laser_v2_anim.py -- --out <pack> --tex <pack>/albedo.png [--render DIR] [--clip DIR] [--blend PATH]
    "$G" --headless --audio-driver Dummy --path . --script tools/vat_import.gd -- --pack=<pack> --out=res://assets/beta/vat/laser --albedo=<pack>/albedo.png
    (and each <pack>/corpse_deadN -> res://assets/beta/vat/laser_deadN)

~2330 triangles near (over the usual budget, for the reference's sacs and tendrils: only a handful of
Laser-class a formation), mid ~515 (the 24 biggest sacs as fans), low ~106 (the eyes as discs out from
the pupil vertex), far `BetaMeshes.laser_far` (72: bright eye slabs). Its shader block (`laser_v2`,
LV_*): INSTANCE_CUSTOM.z the formation's walking speed (0 standing: the idle), x the irradiation code
(Swarm.laser_firing, from LaserNet's charge and beams): the fire cycle blended in, its last frame held
and trembling, the eyes' emission (lglow). Dying plays the death cycle over DEATH_T. `--laser-vat=off`:
the rig-0 leg swing on the v2 mesh. Check: `tools/laser_v2_check.gd`; look + bench: `tools/preview_laser_v2.gd`.

## The Grappler-class (third user)

`tools/blender/grappler_v2.py` (`build [--bake <pack>] [--render <dir> [views/cycles]]` / `render` /
`bake`), `.blend` in `docs/art/beta/blender/grappler_v2.blend`; then

    "$G" --headless --audio-driver Dummy --path . --script tools/vat_import.gd -- --pack=<pack> --out=res://assets/beta/vat/grappler --lods=700:115,200:280

After the Developer's authority art (docs/art/beta/refs/grappler_ref_dev.png, followed closely), with
their two changes: the head stalk rises from the REAR, the ovipositor hangs BELOW MID-TORSO. The flesh
body is lobes (torso, face masses, cream bone plates) voxel-remeshed and decimated, coloured by the lobe
that owns each vertex; the brow shell, the maws' teeth and fangs, horns, rock spikes, stalk and brain
bulb (its yellow-toothed mouth), ovipositor, arms, the two rock clubs (rigid, each on its own bone: they
break off) and four legs on hooves are pieces. The legs stay where they stand; everything else is
authored LIFT m low and raised (VL()). Comparison: docs/art/beta/overhaul/grappler_v2_vs_ref.png.

| Grappler v2 | triangles | switch (1080p, fov 66) |
| --- | --- | --- |
| full VAT mesh | 2889 | - |
| mid LOD (VAT) | 700 | 115 m |
| low LOD (VAT) | 200 | 280 m (and the swarm's mid node) |
| far block (`BetaMeshes._grappler_v2_far`, static) | ~130 | beyond beta_mid |

Cycles (the game's timings): idle 3.2 s, walk 1.1 s and charge 0.78 s (diagonal pairs), pin 3.0 s,
swipe_r / swipe_l 0.95 s (Swarm SWIPE_*), slam 2.0 s (the rear-up from 0.1 s, down at 1.2 s, the impact
at 1.34 s = SLAM_WINDUP + 0.7 SLAM_STRIKE), death 2.5 s. Texture: 1942 vertices x 276 frames, 6.1 MB.
The clubs are kept above the ground in every frame (Poser: the arm raised until the club clears).
Its shader branch is the Grappler's (`rig == 2`, `g_vat`): the swarm's instances play idle (braced:
hunkered), walk, charge (hunting: Swarm.G_RUN_Z in z), pin; an attack's own mesh (Swarm._do_swing)
plays the swing on the blow's own clock (`g_swing`; a missed slam holds the impact frame); a claw shot
off draws that arm in onto its shoulder vertex (`g_anchor`) as baked. The death plays on the live mesh
(the Destroyer's generic VAT death branches) and its corpses are built from the last frame
(`BetaMeshes._grappler_dead_v2` on `_destroyer_dead_vat`). `--grappler-vat=off`: `grappler_rig` on the
v2 mesh, its pivots refitted (`BetaMeshes.G2_*`); `--beta-look=old`: the old mesh, as before.
Pass 2 (the Developer's notes): the legs' and arms' outer faces bone-cream (`bone_outer`), a fuller
collar at the stalk's root skinned to the body, swipes arcing clear of the other club and the face,
the stalk flopping over its side on death; the head looking about with insect twitches on its own
clock (shader `g_look`, on top of any cycle). Checks: `blender -b --python tools/blender/grappler_v2.py
-- clipswipe` (club vertices inside the body / other club per swipe frame: 1 in the wind-up) and
`-- stalkcheck [<dir>]` (the stalk root's stand-off from the body in every frame, close-ups).

## The Soldier-class (fourth user)

`tools/blender/soldier_v2.py` (the model after `docs/art/beta/refs/soldier_ref_dev.png`, keeping the lore
design: the abdomen ONE distended sac with three lobular swellings (the Developer: not a ball dress,
and not three separate masses either): a large front swelling carrying the slit and two side / rear
ones, one metaball body with shallow folds between them, its voxel skin pushed out by a wart field and
a lumpy noise before decimation (`sac_piece`; the texture shades the same `wart_field`), a lobe bone
each weighted smoothly across the folds; the chest / neck / chin a metaball form; decimated; the mushroom / hammerhead dome built ring by ring (a decimated metaball faceted it); the
wide-open mouth (lips, cavity, two rows of orange pointed teeth on the head and jaw); black bead eyes
and the red ribbed slit placed by rays onto the built surfaces; long arms with hands, six stubby legs;
its texture computed per texel: lobe-seam creases, pores, the ribbed neck, lavender and red veins),
`tools/blender/soldier_v2_anim.py` (the armature from its joints, the cycles idle, walk, run, search,
strike, climb, death, gape; the LOD chain; four corpses; review renders and clip). `.blend` in
`docs/art/beta/blender/soldier_v2.blend`.

    blender -b --factory-startup --python tools/blender/soldier_v2_anim.py -- --out <pack> --tex <pack>/albedo.png [--render DIR] [--clip DIR] [--blend PATH]
    "$G" --headless --audio-driver Dummy --path . --script tools/vat_import.gd -- --pack=<pack> --out=res://assets/beta/vat/soldier --albedo=<pack>/albedo.png
    (and each <pack>/corpse_deadN -> res://assets/beta/vat/soldier_deadN)

~1780 triangles near (a numerous kind: the LODs carry the crowds), mid ~395, low ~125, far
`BetaMeshes.soldier_far` (96). 2.8 m to the top of the dome (KINDS warrior h). Disposable infantry
(the Developer): no leap. Its shader block (`soldier_v2`, SV_*) picks the cycle from Swarm._anim_step's
anim_x level (visual only, near the machine's own pilot): 0 on the move (run, or the walk's shamble for
~40 % of them), 1 reaching for a machine within 10 m and biting (the strike, on the bite clock W_STRIKE_T),
2 climbing a downed machine, 3 standing still: crouched, searching. Dying plays the death cycle over
DEATH_T. The cockpit / datalink / breach puppets (BreachScene._soldier_v2_puppet) are a one-instance
MultiMesh on the gape cycle (w_puppet; their jaw.rotation.x opens the real mouth: w_gape), not stood
on the terrain. `--soldier-vat=off`: the rig-0 gait and reach on the v2 mesh (its pivots SOLDIER2_*);
`--beta-look=old`: the pre-overhaul builder. Check: `tools/soldier_v2_check.gd`; look + bench:
`tools/preview_soldier_v2.gd`.
