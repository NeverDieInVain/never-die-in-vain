# The cockpit pilot body (2026-10-13)

The pilot's own first-person body in the cockpit (`scripts/cockpit_dress.gd`, CockpitDress): the arms and
gloved hands on the sticks (every key's hand gesture and switch flip), the torso, thighs, shins and
the boots on the pedals. The Developer's call: keep this body (no rebuild), smooth it, dress it in
the pilot's suit, give it the pilot's bust, take the harness off.

## What changed

- **Rounder, still very low poly.** Every arm part is one instance of a shared unit mesh, as before,
  but the mesh is now a smooth-shaded octagonal prism (28 tris; the forearm and wrist sleeves without
  their ends, 16, the ends always inside a pad or the cuff) or, for the fingers, thumb, knuckle plate
  and trim, a box with rounded (smooth) shading (12). The old box + 45-degree box pairs on the upper
  arm, forearm and wrist are gone (6 parts fewer per arm). On the body (the atlas mesh), the pelvis,
  waist, chest, yoke, shoulder caps, thighs and shins are octagonal prisms (`_oc`), smooth-shaded.
- **The suit.** Navy-black sleeves (darker than the body's: the console flood light sits right by the
  arms), charcoal plates, the blue-lit cuff, and the suit's blue trim: a line down each gauntlet guard,
  a light on the back of each glove, lines along the thigh and shin plates. On the Meshy outfits
  (`meshy`, `meshy_gel`, `*_full`: PilotFigure.outfit_of) the accents are the suit's blue (no player
  colour, as on the 3D figure), the chest unit and chest flashes are left off, and the chest panel is
  the hybrid's blue plate or, on the gel suits, the lavender gel (only the chest panel). The procedural
  fortified suit keeps the player's suit colour on the caps and flashes.
- **The bust** (women): `PilotFigure.bust_of(look)` as the 3D figure: 0..1 -> a soft dome 0..7.5 cm
  deep under each chest panel (the cockpit body runs ~1.3x the figure's scale), rounder below, the
  apex a little low, the upper half a touch lighter (the gel's gloss). 40 tris a side; none at 0 or
  for men.
- **No harness or seat belt** (shoulder straps, chest strap, lap belt, crotch strap, buckles, leg
  loops): removed. The pedal straps stay (they hold the boots).
- The poses, pivots and gestures are untouched (`_pose_arm`, `_pose_hand`, `_update_body`).

## Numbers (`--ckbody-bench`: the body shown / hidden every half second in one run; 1920x1080, vsync off, RTX 4090)

| | body primitives | body draws | body GPU (median, cockpit view) | posing CPU |
|---|---|---|---|---|
| before (boxes, harness) | +1248 | +11 | within noise (-0.02..+0.07 ms) | 120-150 us/frame |
| after, male | +1208 | +14 | within noise | 110-135 us/frame |
| after, female bust 1 (gel) | +1312 | +14 | within noise | 110-135 us/frame |

(Godot auto-instances the arm parts: same mesh + material = one draw; three more unit meshes and
the lit trim make the +3.) The body costs about what it did.

## Tests

- `--ck-look=<female|male>[:<bust 0..1>][:<outfit>]` dresses the cockpit body as that look (e.g.
  `female:1:meshy_gel_full`), for captures.
- `--ckbody-bench`: the CKBODY line at exit (above).
- Captures: `builds/trailer/pilots/cockpit_body/` (`cockpit_body_before_after.jpg`: before; male;
  female bust 0; female bust 1 - hands on the sticks, the 3 order lever, the F button, looking down;
  `cockpit_body_breach.jpg`; full-size `sticks_*.png`, `lookdown_*.png`).
  e.g. `godot --path . -- --debug-scene=empty_field --nohud --ck-look=female:1 --cklook=25,-75 --shots=DIR --at=2.5 --quit=3`.

## Not done

- An ultra-low-poly rebuild from the Meshy body (one skinned mesh, ~830 tris, one draw, the same
  pivots) was prototyped and then dropped on the Developer's call: it is parked, unmerged, on the
  branch `ckbody-lowpoly-proto` (`scripts/cockpit_lowpoly.gd`, `tools/blender/cockpit_lowpoly.py`).

## 2026-10-19: rebuilt as one connected skinned body (the default)

The Developer: "ditch the existing model, just keep the arm positions"; "the arms just hover and aren't
connected to the torso"; "legs need redoing so they aren't rectangles". `scripts/cockpit_body.gd`
(CockpitBody) is now the default body; the prisms above are `--ck-body=classic`, and the fallback whenever the
assets are missing.

- **The mesh**: the 3D pilot's hardsuit body (`assets/pilots/rigged/gel_<sex>.glb`), cut down and posed for the
  seat in Blender: `blender -b --python tools/blender/cockpit_body.py -- <female|male>` ->
  `assets/pilots/cockpit_body_<sex>.json`. The GLB's seams welded and the body thinned (collapse, 0.55: weights
  and UVs carried), the hands cut just past the wrists, the high collar and the shoulder plates' tops pressed
  down (the eye sits where the head was) and the neck capped, the faces the eye can never see (the back, under
  the seat) dropped. One linear-blend skin from the figure's rest to the cockpit's rest (17 bones:
  CockpitBody.B_*), the figure ~1.36x, each limb stretched to the cockpit's bone lengths. Female ~1650 tris,
  male ~1610, one draw. The bust: the 3D figure's own blend shape (matched vertex for vertex), at the look's
  `PilotFigure.bust_of`.
- **The rest pose** comes from the game itself: `--ckbody-dump=<path>` writes the pose code's bone frames at rest
  (`tools/blender/data/cockpit_body_rest.json`, also the figure's bust shape). Re-dump and re-run the Blender
  script if the sticks, the seat or the arm IK ever move.
- **Driven from the existing pose code**: `_pose_arm` / `_pose_hand` / `_update_body` / `_update_hands` are
  unchanged; `_ckb_frames` turns the joints into bone frames (the shoulders turned with the torso, the upper arm
  toward the elbow's inside, the forearm's twist half the hand's, the hands the hand nodes, the feet the
  pedals) and CockpitBody skins by frame-now x frame-at-rest inverse (a bare RenderingServer skeleton).
- **The hands**: the articulated fingers, thumb and palm stay (every gesture), in the gloves' near-black,
  six-sided fingers; the sleeve ends inside the palm.
- **The look**: the hardsuit's own textures (the TRIM piping, the RANK bars on the shoulder plates: PilotFigure's
  `_hardsuit_look`), through the figure's shader made matte for the cockpit (no clearcoat, no specular, albedo
  x0.6: the figure's gloss mirrored the open sky as silver in here).
- **Numbers** (`--ckbody-bench --cklook=25,-60`, female bust 1): classic +16 draws, +1128 primitives, GPU within
  noise, posing ~45 us; skinned +3 draws, +1876 primitives, +0.02..0.05 ms GPU (noise level), posing ~58 us.
- **Tests**: `--ck-gesture=<name>@<s>[,...]` (GESTURES or the pod switches: noe, hover, assist, sply, wpn,
  sa_arms, sa_pntl, sdsw), `--ck-hold` (held at contact), `--ck-cam=x,y,z@tx,ty,tz` (an outside view; the culled
  back faces show as holes from there), `tools/blender/cockpit_body_views.py` (Blender previews).
- **Round 2 (the Developer's notes)**: the shoulder plates (the hardsuit mask's G region) scaled whole to 0.5 toward
  the shoulder joints, eased into the suit (no squash; only the high collar round the neck is pressed down);
  decimation eased to 0.8 (~2340 tris: 0.55 crumpled the male); the figure's colours at full strength, the
  piping glowing (0.6), the upper torso's near-black throat panel lifted to navy and its pale yoke toned down
  (vertex colour mask); the gloves #101014, low specular, per-pixel, a rounded palm. Bench: skinned +4 draws,
  ~+2820 primitives, GPU -0.05..+0.14 ms (noise), posing ~56 us. `--ck-look=<sex>:<bust>:<outfit>:<hex>` sets the
  pilot's colour (the piping) for captures; `--ckbody-unlit` / `--ckbody-raw` / `--ckbody-uv` debug the texture.
- Sheet: `docs/art/suits/cockpit_body_rebuild.png` (classic vs skinned, female and male, looking down + Tab's
  hand to the visor).
- **Round 3**: the neck cut away flat at the shoulder line (the high collar ring, the neck opening's inside, the yoke's top round it, |x| < 0.105 m of the figure; no plate), the rim snapped onto the cut plane and capped flat with a plain texel; the upper torso painted the suit's navy #262e40 in the cockpit shader (the plates and the piping kept); the plates scaled to 0.4. ~2030 / 2110 tris (female / male).
- **Feet and pedals**: the boots re-weighted to the pedals below the ankle (the rig left them on the shins: thin stubs), squared on the pedal from the figure's toe line, sized 0.29 x 0.115 m, sole on the plate, heel in the cup; new rudder pedals (_rudder_pedal: ribbed plate, heel cup, toe clamp and strap, hazard toe edge, hinge block and arm; atlas boxes). `--ck-rudder=<-1..1>` holds the pedals for captures.
- **Polish (2026-10-19 eve)**: the shoulder plates laid onto a smooth ellipsoid cap round each shoulder joint (the Meshy pauldron's wing and spikes relaxed: Taubin smoothing, then projected), painted as a clean ellipse from the mesh (vertex colour g, the rank bars on UV2: no ragged texture edge; one even #8f97a6); the neck top domed (a middle ring and a lifted centre); the boots Taubin-smoothed with their soles flattened onto the pedal plane. `--ck-look` takes a 5th field, the rank (e.g. ACE). Sheet: `docs/art/suits/cockpit_body_polish.png`. Bench: +4 draws, ~+2700 primitives (2206 / 2233 tris), +0.05..0.14 ms GPU, posing ~54 us.
- **Limbs (2026-10-19 late)**: the arms, legs and boots kept at full resolution (the decimation's vertex group: only the torso thinned), the limbs' skin weights smoothed (4 passes), the posed sleeves and boots relaxed (8 Taubin passes on the rest the game skins from), and each boot squared on its pedal by its own long axis with one even scale in plan (the rig's toe joint had the left boot 27-37 degrees off, then squeezed: the crushed look). Sheet: `docs/art/suits/cockpit_body_limbs.png`.
- **Ankles and sticks (2026-10-19 night)**: the boot squared and sized on its pedal as geometry eased in by the boot's own weight (the ankle's blend band no longer between two disagreeing maps: it gapped and folded the shin through the cuff), the ankles relaxed harder, Meshy debris shells dropped, and a near-black cuff collar 5 mm proud of the shin (vertex colour b). The flight sticks are a Blender model (tools/blender/cockpit_stick.py -> assets/cockpit/stick_grip.glb: a tapered shaft with a yellow ring, a canted contoured grip with finger grooves and a thumb rest, a flat button platform at the old height, a bellows boot; vertex colours, one material; the left mirrored); the buttons, hat, selector, trigger and the hands' grip frame unchanged; `--ck-sticks=classic` keeps the boxes, `--ck-fire` holds the fire buttons. Bench: same draws, +~1500 primitives for both sticks. Sheet: `docs/art/suits/cockpit_sticks_ankles.png`.
- **Sticks v2 (2026-10-20)**: a bolder grip (forward-swept light grey head cap overhanging the index finger with an amber edge line, a flared palm swell, a pinky shelf at the heel, a slim neck), a yellow / black hazard band on the shaft, a trigger guard and a curved trigger blade on its own pivot (pulled back as the stick fires), the fire button, hat and selector seated in dark bezels in the cap (their places and animations unchanged; the old trigger and collar boxes dropped with the model). `--ck-capture-light` adds a bright neutral key and fills for close-up captures. Sheet: `docs/art/suits/cockpit_sticks_v2.png`.
- **Ankles and sticks, the playtest fixes (2026-10-20, the Developer's reports #1 and #2)**: #1 "see-through area where the leg joins the boot": the figure's grafted boots are their own open shells, the shin ran into the boot's open top and its ragged rim, flaps and slivers left gaps (the boot's inside is a culled back face; on the male the shaft flared 10-19 cm behind the shin). `tools/blender/cockpit_body.py` now centres an axis on each shin, draws the boot's top and its flaps in round the shin (behind and to the sides; the instep left), drops the faces wholly inside the ankle band, and adds an authored closed gaiter there (a padded tube from the boot's top to a rolled bead, its lip closed under the shin's surface, capped below; skinned from the nearest vertices' weights; the boot's near-black). +~350 tris (2671 / 2631). #2: the grip is straight on the shaft's axis (no forward sweep), the pinky-shelf flare and the inboard thumb bump are gone, the pinched neck is a straight shaft into a metal collar, the stick one closed piece (the head cap could be seen through from the front when pulled back), and the static bellows (the shaft cut through its wall at full travel, its open top showed the console) is a static skirt (`boot`) plus a bellows riding with the stick (`boot_top`, its foot inside the skirt to ~0.5 rad). Trigger, buttons, bezels and the hands' grip frame unchanged. Tests: `--ck-stick=<fwd>,<side>` holds the right stick; `--ck-seq=<s>:<cmd>;...` (stick=, rud=, look=, cam=x,y,z@tx,ty,tz | cam=eye) for one capture run; Blender previews `cockpit_body_views.py` with BFC=1 FEET=1 (back faces culled, the boots and ankles) and `tools/blender/cockpit_stick_views.py` (the stick at neutral / back / fwd / side / diag, culled).
- **Shoulders, elbows and reaches (2026-12-25, a player's report)**: the figure's sleeve was torn open between the shoulder ball and a quarter of the way down the upper arm, and fins stood out behind the elbow (the arms' rest pose was from before the consoles were shortened, 2026-10-31). `tools/blender/cockpit_body.py` now drops the torn root, lofts a closed upper sleeve from the ball into the whole sleeve and rounds the elbow off; the arms in `cockpit_body_rest.json` re-dumped at today's sticks. The hands come at the pod switches from the stick's inboard side (`CockpitDress.REACH`) and rise over the stick's head on the way (`OVER_STICK`). Free-look stops at 90 degrees each side.
