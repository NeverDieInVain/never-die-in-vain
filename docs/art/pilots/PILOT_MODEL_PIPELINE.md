# Pilot model pipeline: how the walking Kagari was made (2026-10-27)

> **SET 4 HANDS (2026-11-02): mitten and thumb, the LAST step on every finished set 4 GLB.** Meshy fuses the four
> fingers into one block (only the thumb is free), and `kagari_meshy_rig.py` leaves the finger bones at the pack's
> offsets with all the hand's skin on `hand_<s>`. `blender -b -P tools/blender/pilot_fingers.py -- <in.glb> <out.glb>`
> lays the four finger chains side by side along the block and the thumb's chain along the thumb (off the hand's own
> mesh), rolls each so a curl turns it into the palm, weights them, and bakes the grips into the model
> (`Grip_open/fist/can/mug/pinch`, played by `Set4Pilot.own_grip`). Run it after the hair transfer / scalp / texture
> pad steps, on the body rig and every hairstyle file; then Godot `--import`. A rebuilt GLB without it simply has no
> grips (Set4Hold falls back to the rigid hand). Proof: `docs/art/pilots/set4/fingers_proof.png`.

> **SET 3 TEST (2026-11-01): Meshy sizes everything itself.** `pilot_set_meshy.mjs --set=set3 --tris=15000
> --height=1.65 <names>`: raw multi-image → remesh 15k → Meshy **Resize** (`resize()` in meshy.mjs, 1 credit, uniform
> only, feet at origin). Every figure off the same sheet lands at 1.650 m (hair barely changes the height: the feet
> decide). Body-to-body before any fit: bob 1 cm / scale 0.998 (works RAW, no fit), ponytail 1.5 cm / 2.4% (needs the
> fit), casual vs underwear bald head 1 cm / 2.7%. `tools/blender/set3_hair_test.py` measures, cuts the hair by Auto
> Split, puts it on each bald figure RAW and FIT, tucks the scalp, renders: `docs/art/pilots/set3/review_*.png`.
> GPT edits of a 4:3 sheet at 1536x1024 cut the feet off: pad the reference to 3:2 first. Sheets without divider lines:
> `pilot_sheet_split.py ... --gaps`.

> **SET 2 (2026-10-28): the route that ends the neck seam.** The Developer: "start a new set from scratch, use
> sunburst, and the new meshy/blender route". Every OUTFIT is one WHOLE figure with the bald head on it, so the neck is
> the model's own: there is no head-to-body join anywhere. Hairstyles are the only swappable part, and they sit on the
> scalp, not the neck.
>
> 1. **Sunburst sheets** (`IMAGE_MODEL=openai/gpt-image-2.5-sunburst node tools/gpt-room/sprite.mjs <out> 1536x1024
>    <prompt> <refs>`; prompts in `docs/art/pilots/set2/prompts/`): `base_bald` = `MASTER_pilot_kagari.png` with ONLY
>    the hair removed; every other sheet is an edit of `base_bald.png` (the suit: clothing only, the hardsuit sheet as
>    the 2nd reference; each hairstyle: hair only, bangs opaque, bare neck). About $0.06 each.
> 2. **Split** each sheet: `python tools/pilot_sheet_split.py <sheet> docs/art/pilots/set2/meshy_views <name>`.
> 3. **Meshy**: `node tools/gpt-room/pilot_set_meshy.mjs <names...>`: multi-image 3D at FULL detail (no remesh, 30
>    credits), then Meshy's **remesh** (`remesh()` in meshy.mjs, 5 credits) to 30k and 15k, which rebakes the textures
>    (never Blender's Decimate on a textured Meshy model). The API faces came out clean this way.
> 4. **Prep + rig the outfit figures**: `kagari_meshy_prep.py <name>_30k.glb assets/pilots/set2/<name>.glb span=0.4129`,
>    then `kagari_meshy_rig.py <name>.glb <name>_rigged.glb src/<name>_rigged.blend --tris=600000`. Prep the hair
>    figures the same way (no rig).
> 5. **Hair**: Meshy Auto Split of each hair figure's raw task (`split()`, prompt "all of the hair ... / the head, face
>    and ears / the body, clothes and boots", 10 credits), then
>    `pilot_hair_from_figure.py base_bald.glb <outfit>_rigged.glb hair_<style>.glb <split.glb> auto <outfit>_<style>.glb`.
>    It fits the hair figure's BODY onto the bald figure's body, then the bald HEAD onto the outfit's head (closest-point
>    fits of whole matching surfaces), cuts the hair along the split (dropping skin/eye texels: the bob's hair part took
>    the face), tucks the scalp in under the hair (Meshy's bald skull is a little bigger than the skull under hair: the
>    crown poked through), and binds the hair to the Head bone.
> 6. Godot `--import` twice; the set is first in KagariWalk's `MODELS`. Review sheets: `docs/art/pilots/set2/review_*.png`.
>
> Set 2 lessons: a face alone fitted onto a skull shrank the hair ~10% (fit whole matching surfaces instead); a "light
> texel" hair filter ate the hair's highlights (only bright warm skin/eye texels go); a cone test on a 30k hair shell
> misses the sparse crown (ray-cast it).

> **THE WORKING RECIPE (the hardsuit, 2026-10-27, "you nailed it in one go"): one uniform = one headless body, a pilot
> keeps her OWN head in place.** See "A new uniform" below. The other sections are the history behind it.

## CHECKLIST: mistakes made 2026-10-27 that must NOT be repeated

| Mistake | What happened | The rule |
|---|---|---|
| Loose Meshy heads | random size and place, never fit the neck | a head always comes from a WHOLE figure built off the master |
| Heads from the Meshy API | blobby noses and mouths, even at 200k | the Developer makes head figures in the Meshy WEB app |
| Welding / decimating a remesh export | its normals and normal map broke: a lumpy face | rig with `--tris=600000`; never pass `--head-tris` for a web head |
| Scaling a head figure by height | the hair changes the height | prep head figures with `span=0.4129` (arm span) |
| Head placement by eyes / chin alone | a figure whose eyes sit higher on its face sank (long: chin in the collar); chin-only floated it | add `--seat` (after `--chin`): the neck goes 2.2 cm into the stump, MEASURED from Kagari (0.022) and medium (0.024); this decides the height |
| A bald head through the hair steps | its skin crown read as "hair": shoulders and arms came with the head | bald heads skip hair detection (automatic); place with `--face-chin=assets/pilots/kagari/kagari_rigged.glb --dz=-0.018` (chin at Kagari's chin, then 1.8 cm lower per the Developer's mock-up) `--neck-cut` (the suit sliced and capped at its collar fabric line, the neck sliced just inside it: tidy) |
| A different figure's head at a fixed cut | a longer neck stands the head too high | `pilot_head_swap.py ... --chin=assets/pilots/kagari/kagari_rigged.glb` (eye height to Kagari's) |
| Body "hair" check on a uniform body | silver armour on the back flattened as if it were hair | never pass `--body-hair` for a headless uniform body |
| A `.blend` in a folder without `.gdignore` | Godot's import stops: new GLBs never import, KagariWalk crashes | every `src/` folder gets a `.gdignore` (check: no un-ignored `.blend` under `assets/`) |
| Long hair cut by colour | the shaded back hair and the side hair at the neck were lost | get the Developer's EXPLODED export too, and cut with `--parts=<exploded.fbx>` (hair + head parts, exact) |
| Hair figure in a turtleneck | the head part has almost no neck: a gap or black band above the uniform's collar | draw hair figures with a BARE neck down to the collarbone (a low neckline), like the headless master's stump |
| An anime see-through fringe | eyes and brows drawn over the bangs confuse Meshy | every hair sheet: keep the bangs, but OPAQUE: nothing of the brows or eyes drawn through the hair |
| GPT drawing from scratch | drifts to 7-heads-tall, invents clothes | always EDIT a locked master (`docs/art/pilots/masters/`); change ONLY what's named |
| Blender-scripted clothes or bodies | "it will be shit" | GPT + Meshy make the art; Blender only rigs and assembles |
| Viewer test before importing | the new model is null in KagariWalk | `--import` after every new GLB, then check its `.glb.import` exists |

## A new hairstyle (proven: medium, 2026-10-27, after the fixes above)

1. GPT edits ONLY the hair on `docs/art/pilots/masters/MASTER_pilot_kagari.png` (no cowlick unless asked).
2. Split into front / side / back (`docs/art/pilots/heads/<style>/meshy_views/`) and send them to the Developer, who builds
   the figure in the **Meshy web app** (30k export is fine) and drops the zip in `models-inbox/heads/`.
3. `kagari_meshy_prep.py <fbx> assets/pilots/heads/figure_<style>.glb span=0.4129`
4. `kagari_meshy_rig.py figure_<style>.glb figure_<style>_rigged.glb --tris=600000`
5. `pilot_head_swap.py assets/pilots/bodies/body_<uniform>_rigged.glb figure_<style>_rigged.glb assets/pilots/outfits/<uniform>_<style>.glb --chin=assets/pilots/kagari/kagari_rigged.glb --seat`
   (long hair: add `--parts=<exploded.fbx>`). Then check the neck depth against Kagari's (2.2 cm into the stump) before showing.
6. Godot `--import`, add to `MODELS` in `scripts/kagari_walk.gd`, walk-test, render front / back / face before showing.

## A new uniform (proven: Kagari's hardsuit, first try)

1. **GPT edits the LOCKED headless master** (`docs/art/pilots/masters/MASTER_body_headless_casual.png`, always the FIRST
   reference), with the uniform's reference image second (e.g. `docs/art/pilots/bodies/hardsuit/hardsuit_reference_crop.png`).
   The brief says "Change ONLY the clothing", lists the garment pieces plainly, and keeps the figure headless with a
   bare-skin neck stump above the collar. Keep the body, pose, panels, camera, look and background exactly. Brief and
   result: `docs/gpt/images/body-hardsuit-headless-*.png`, copied to `docs/art/pilots/bodies/hardsuit/sheet.png`.
2. **Split the sheet** at its two divider lines into front / side / back, each padded square in the background grey
   (`docs/art/pilots/bodies/<uniform>/meshy_views/`).
3. **Meshy multi-view** (`makeModelMulti` in `tools/gpt-room/meshy.mjs`, front first), polycount 30000 for the hardsuit
   (10k and 15k under trial), about 2 minutes and 30 credits.
4. **Prep to the neck-stump height:** `kagari_meshy_prep.py <raw.glb> assets/pilots/bodies/body_<uniform>.glb 0.88`.
   At 0.88 m to the top of the stump, a headless body off the master lines up with Kagari's joints. Check with the
   grid overlay against her render before rigging.
5. **Rig:** `kagari_meshy_rig.py body_<uniform>.glb body_<uniform>_rigged.glb src/body_<uniform>_rigged.blend`, with
   Kagari's JOINTS unchanged.
6. **Her own head on it:** `pilot_head_swap.py body_<uniform>_rigged.glb <pilot>_rigged.glb <pilot>_<uniform>.glb`.
   The head is HER model's own head, cut at the neck and left exactly where it is, which is why it fits. (Loose
   Meshy heads, at a random size and place, never fit.) Don't pass `--body-hair` for a headless uniform body: light
   armour on its back would read as hair.
7. Add it to `MODELS` in `scripts/kagari_walk.gd` and check walk / jog / idle in KagariWalk.bat.

**A new hairstyle (medium, 2026-10-27):** GPT edits only the hair on `MASTER_pilot_kagari.png`. The Developer makes the
figure in the **Meshy web app** (the API's faces come out blobby). Prep with `span=0.4129` (by arm span: hair changes
the height), rig with `--tris=600000` (no decimation), then `pilot_head_swap.py ... --chin=assets/pilots/kagari/kagari_rigged.glb` onto the uniform body: it moves the head so its eyes sit at Kagari's eye height, the same place as hers (a figure with a longer neck otherwise puts the head too high). The rig script now leaves a
mesh it doesn't decimate untouched and computes the skin weights on a welded copy: welding a Meshy remesh export
broke its normals and normal map and turned the face lumpy. Never decimate a remesh export's head either.

Kagari in the hardsuit: about 40.7k triangles (body 30k, head and hair 10.7k). Meshy at 15k and 10k bodies holds the suit just as well (2026-10-27, `kagari_hardsuit_15k.glb`, `kagari_hardsuit_10k.glb`): about 21k triangles with the head at 10k.


The first pilot that works in the iso rooms as a real 3D character: the Developer's Meshy model, on the Quaternius
skeleton, playing the Quaternius animations. See it with **KagariWalk.bat** (WASD walk, Shift jog, E sit).

## What did NOT work (don't repeat)

- **Hand-modelling her in Blender** (`tools/blender/kagari_build.py`: lofted rings, hair shell, the sheet's face
  projected on): "horrific". Retired.
- **Dressing the Quaternius female base body** (`tools/blender/ubc_kagari_test.py`): reads as a realistic western
  figure, not anime; clothes poke through. Benched.
- **Outlines on the Meshy model** (the iso test's `Mesh.create_outline` prop outline): turned her into a black blob.
  No outline on her ("forget the dang outline").
- **The chibi's pixel head on the Meshy body** (`kagari_meshy_headless.py`): worked technically, but the Meshy head won.

## What worked, step by step

1. **The source model: Meshy, made by the Developer** from the upgraded chibi sheet
   (`docs/art/pilots/kagari/kagari_chibi_sheet.webp`, about 4 heads tall). Meshy's "Crimson Sentinel", downloaded as
   FBX into `models-inbox/kagari3dmodel/` (untracked). 595k triangles, one textured material, A-pose, flat feet.
2. **Prep: scale and seat it** with `tools/blender/kagari_meshy_prep.py <fbx> assets/pilots/kagari/kagari_crimson.glb`.
   That scales her to 1.10 m (the chibi's height), puts her feet on the origin and centres her. It does no decimation.
3. **Rig: `tools/blender/kagari_meshy_rig.py kagari_crimson.glb kagari_rigged.glb src/kagari_rigged.blend`.**
   - Scales her up so her hip joint sits at the Quaternius female's (S = 0.944 / 0.593), because the animations move
     the hips to the pack's own hip height.
   - Decimates to 30k triangles (a plain collapse).
   - Loads the pack's skeleton (`assets/quaternius/ubc/characters/Superhero_Female_FullBody.gltf`, 65 bones,
     Unreal-style names) and bends it onto her joints (`JOINTS`, read off front and side renders with a 5 cm grid):
     - **Limbs are rotated, never re-rolled.** That keeps each bone's own axes, so the pack's animations, which set
       absolute bone rotations, bend her limbs the same way they bend theirs. (The Blender glTF round trip of the pack's
       rig is exact: worst error 0.04°.)
     - **The trunk** (pelvis, spine, neck, head: `KEEP_DIR`) **keeps the pack's angles** and is only moved and
       stretched. Bent to her straighter posture, the animation bent it back and tipped her head forward.
   - Applies Blender's automatic weights. Everything above the neck goes wholly to `Head` (the bob moves with it), and
     the fingers' weights go to their hand.
   - **Gotcha:** clear the imported mesh's parent *before* baking its transform. Otherwise she comes out 1.73x too big
     and the walk folds her legs.
4. **In Godot** (`scripts/kagari_walk.gd`):
   - The rigged GLB is shown at `PILOT_SCALE / S`.
   - An AnimationPlayer gets the pack's library (`assets/quaternius/ual/UAL1_Standard.glb`): `Idle`, `Walk`, `Jog_Fwd`
     and `Sitting_Idle`. All 175 animations in UAL1 and UAL2 play on her the same way.
   - The only position track is `pelvis`, so her proportions stay her own.
   - **Head fix:** the pack's animations look down about 15°. On a big anime head under the iso camera that shows only
     the crown, so each copied animation has its `Head` track tipped back 25° (`HEAD_UP`).

## A new pilot: master sheet → GPT → Meshy multi-view → rig (proven on Tsukikage, 2026-10-27)

1. **The master sheet:** `docs/art/pilots/kagari/kagari_master_sheet.png`, the Developer's Kagari three-view (front,
   side facing left, back; 1536 x 1024). Every pilot's sheet is GPT's EDIT of this image, never a fresh drawing. Fresh
   drawings drift to realistic proportions: GPT drew Tsukikage about 7 heads tall from scratch.
2. **GPT** (`room_request_art`, references: the master sheet first, then the pilot's portrait from `assets/portraits/`).
   **It changes ONLY what the brief names, and invents nothing** (the Developer, 2026-10-27: "just do what its told,
   i.e. keep clothing the same"). The clothing stays the master's unless a new outfit is asked for. Everything else stays exact (body, poses, panel layout, render
   look, background). Long hair stays behind the shoulders and arms. No head gear, flat soles. Tsukikage's brief:
   `docs/gpt/images/tsukikage-master-sheet-*.png` (the prompt is in the room's chatlog).
3. **Split** the sheet into three panels at its divider lines (x 553 / 558, 979 / 984), each padded to 1024² in the
   background grey: `docs/art/pilots/<pilot>/meshy_views/<pilot>_{front,side,back}.png`.
4. **Meshy multi-view**: `makeModelMulti` in `tools/gpt-room/meshy.mjs`, images front first, then side and back,
   polycount 30000 (Meshy's own remesh, about 2 minutes and 30 credits) → `models-inbox/<pilot>/`.
5. **Prep** (`kagari_meshy_prep.py`, to 1.10 m), then a grid render beside Kagari's. Off the master sheet, the
   hips, knees and shoulders land within a centimetre or two of hers. Only differences need a `joints.json` (Tsukikage:
   her arms hang a little wider).
6. **Rig**: `kagari_meshy_rig.py <pilot>_meshy.glb <pilot>_rigged.glb src/<pilot>_rigged.blend src/joints.json`. At
   30k triangles the decimate does nothing.
7. Add the GLB to `MODELS` in `scripts/kagari_walk.gd`; Tab switches between pilots in KagariWalk.bat.

## The untextured base, for the other characters

`tools/blender/kagari_untextured.py` writes:
- `assets/pilots/kagari/kagari_rigged_untextured.glb`: 30k triangles, same skeleton and weights, one flat grey
  material, UVs kept. The game base.
- `assets/pilots/kagari/kagari_crimson_untextured.glb`: 595k triangles, static. The full-detail mesh, for retextures.

What that base is and isn't:
- **The face is blank.** Her eyes, brows and mouth were all texture, so a new face is a texture job, not a mesh job.
- **Her hair, clothes and boots are mesh.** The bob, ahoge, sleeveless top, belt, cargo pockets and boots are geometry.
  A retexture can recolour them (another character in the same outfit with different colours), but can't change their
  shape. A different hairstyle or outfit needs a new Meshy model, then steps 2–4 again. The rig script only needs her
  `JOINTS` re-measured if the proportions differ.
- **Meshy's own tools** (remesh to a target triangle count, retexture, UV tools) are probably better than step 3's
  Blender decimate. They keep the texture clean, and her face lost some sharpness in the collapse. Untried so far.

## Known limits

- The hair is stiff, since it moves only with the head.
- Arms may clip the hips in some animations.
- No collisions in KagariWalk; she walks through furniture.
- Only Idle, Walk, Jog_Fwd and Sitting_Idle have been checked on her.

## Heads and bodies as separate pieces (trial, 2026-10-27)

The plan: one body per uniform and one head per hairstyle, swapped freely on the shared skeleton.
- **Cutting by height** (`pilot_head_swap.py`) works for short hair: Kagari's body with Tsukikage's head looks right,
  and the body's skin is recoloured to the head's tone. It fails for a body whose long hair was modelled into its back:
  there is no back surface under the hair, and both the hole fill and the flattened hair looked bad.
- **Meshy's Auto Split** (`split()` in `tools/gpt-room/meshy.mjs`, `by_parts` "the head with all of its hair / the
  body", 10 credits) separates the head and all of its hair cleanly. Its pieces come back untextured, so
  `pilot_split_parts.py` uses them as a guide to cut the textured, rigged model. Tsukikage's head piece
  (`assets/pilots/tsukikage/tsukikage_head.glb`) came out clean. Her body piece still has a hole at the top of the back,
  where the hair lay right on it.
- **So: bodies are made with short hair** (nothing hangs past the collar), split, and the head thrown away. Heads, one
  per hairstyle, are split off their own models, long hair included.

## Quaternius clothing on our pilots (fit test, 2026-10-27)

The pack: Modular Character Outfits – Fantasy (Standard, CC0, quaternius.itch.io), unpacked in
`models-inbox/quaternius_outfits/` (untracked). The free Standard version has two outfits, Peasant and Ranger (male
and female), split into body / arms / legs / feet / extras. They are built for the Universal Base Characters' skeleton,
which is the one our pilots are rigged on.

- **`tools/blender/pilot_fit_outfit.py`** poses the outfit's armature into the pilot's own rest pose, bone by bone,
  which bends the clothes onto her proportions. It then bakes that, binds it to her armature (the pack's skin weights
  kept, same bone names), and keeps only her head, as the pack's readme says.
- **Result:** both outfits fit Kagari's proportions with no clipping in the walk, jog or idle. The gloves stretch a
  little long, because her hands sit lower than the pack's. See `KagariWalk.bat`: Tab to the peasant, ranger and
  fatigues pilots.
- **`tools/blender/pilot_outfit_recolour.py`** tints each piece one colour, keeping its folds. That's fine for colour
  variants (`kagari_fatigues.glb`), but the cut stays fantasy (corset, peplum, laced boots).
- **So:** the pack proves our skeleton takes swappable clothing cleanly. Modern 1998 outfits need modern garment meshes
  made for the same skeleton (rigged on the Quaternius body, or Meshy garments fitted the same way). Any outfit built
  for this skeleton then goes on any pilot head with `pilot_fit_outfit.py`.

## VRoid hair on the bald base head (works, 2026-10-28)

1. In VRoid Studio: open or make an avatar, pick the hairstyle, then use the export button (top right) → Export, which saves a
   `.vrm` (e.g. `models-inbox/vrstudio/AvatarSample_H.vrm`).
2. `pilot_vroid_hair.py <pilot with the bald head .glb> <hair.vrm> <out.glb>`: VRoid's separate "Hair" mesh, fitted by
   matching VRoid's Face to the bald head (scale by chin-to-crown, lined up at the nose tip and chin), bound to the
   Head bone. VRoid's MToon shading becomes plain textured materials.
3. One bald head and one body per uniform: every hairstyle is a VRoid export (about 20k triangles each, so lower them
   in VRoid's export "Reduce Polygons" for the game).

## A whole VRoid character as a pilot (works, 2026-10-28)

1. Export the `.vrm` from VRoid Studio into `models-inbox/vrstudio/`.
2. `vroid_to_pilot.py <in.vrm> <ABSOLUTE path>/assets/pilots/vroid/src/<name>.blend assets/pilots/vroid/src/<name>_joints.json`.
   This writes one mesh at 1.10 m with VRoid's OWN skin weights, renamed onto the Quaternius bones, plus her joints read
   from VRoid's skeleton. (A .blend, because glTF drops weights without an armature.)
3. `kagari_meshy_rig.py <that .blend> assets/pilots/vroid/<name>_rigged.glb src/<name>_rigged.blend src/<name>_joints.json --tris=600000 --keep-weights`.
   Blender's automatic weights fail on VRoid's overlapping meshes and leave her in a T-pose, so always pass `--keep-weights`.
4. Add to `MODELS` in `scripts/kagari_walk.gd`. She walks, jogs and idles with the Quaternius animations.
   She's about 91k triangles: use VRoid's export "Reduce Polygons" for the game.

## A VRoid character in the hardsuit (works, 2026-10-28)

`pilot_head_swap.py assets/pilots/bodies/body_hardsuit_10k_rigged.glb assets/pilots/vroid/<name>_rigged.glb assets/pilots/outfits/hardsuit_<name>.glb --vroid-head --face-chin=assets/pilots/kagari/kagari_rigged.glb`

- `--vroid-head` keeps only VRoid's face and hair materials, so her own clothes don't come along.
- `--face-chin` puts her chin at Kagari's chin.

Judge VRoid models in GODOT (KagariWalk), not Blender's preview: VRoid's alpha materials render as see-through there.

## VRoid materials: not blurry or jagged (2026-10-28)

VRoid exports EVERY material alpha-blended (skin and clothes too), which drew them blurry and jagged in Godot. Fixed in
two places, for every VRoid .glb (whole character and hardsuit version):

1. `vroid_to_pilot.py` sets each material's glTF alpha: eye highlights blend; hair, lashes, brows, eyeline, mouth, iris
   and any texture with holes (a frayed hem) are cut-outs; the rest solid.
2. In the .glb's `.import`, set `import_script/path="res://tools/vroid_post_import.gd"` (after the first `--import`,
   then `--import` again). That gives toon shading, hair drawn with depth pre-pass (smooth edges with no MSAA) and
   anisotropic filtering. Check with `tools/_dbg/vroid_mat_check.gd` (hair should print tr=4, diff=3).

The ponytail test (`models-inbox/vrstudio/ponytailtest.vrm`, exported at about 31k triangles) is built this way:
`assets/pilots/vroid/ponytail_rigged.glb` and `assets/pilots/outfits/hardsuit_vroid_ponytail.glb` (KagariWalk 19, 20).
The long-hair VRoid girl is rebuilt the same way. KagariWalk now holds ONLY the VRoid heads, each on the hardsuit and
on the tank top / blue trousers body (`assets/pilots/outfits/{hardsuit,casual}_vroid_{girl,ponytail}.glb`); the older
pilots' files are kept, just not listed. `--vroid-head` takes the head's skin tone from VRoid's Face SKIN texture (the
first material is the mouth: the tank-top arms came out salmon-red before).

## Head-swapped pilots must have their animation tracks re-aimed (2026-10-28)

`pilot_head_swap.py` names the armature `body_arm`, but the Quaternius animations point at `Armature/Skeleton3D`, so a
head-swapped pilot stood still in KagariWalk. `kagari_walk.gd _anims` now re-aims every track at the pilot's own
skeleton. Any other scene that plays our animations on a head-swapped pilot needs the same re-aim (or rename the
armature to `Armature` at export). `tools/_dbg/pilot_tree_dump.gd` prints each pilot's skeleton path.

## After adding or changing a pilot .glb: share and compress its pictures

`python tools/pilot_tex.py`, then import (`godot --headless --path . --import`). Each different picture is kept once, compressed, in
`assets/pilots/set4/shared/`, and the .glb import points at it; a pilot not set up keeps its own, uncompressed (16-22 MB each on the
graphics card). `--check` says what is missing; `tools/export_release.sh` stops on it. Iris masks: 8-bit grey .png, lossless.
