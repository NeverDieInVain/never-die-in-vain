# The hybrid pilot figure: the Meshy body on our rig (2026-10-13)

**The gel outfits (`meshy_gel`, `meshy_gel_full`: the default) are now a skinned figure on Meshy's
rig: `docs/pilot_skinned.md`.** The rigid gel pieces below stay as the fallback (`--pilot-rigid`) and
the source of the figure space (the pivots, bust centre and neck seal in `meshy_gel_<sex>.json`).

The look from Meshy (meshy.ai image-to-3D of the concept, `docs/art/pilots/fortified_suit_concept.png`),
the customisation from the procedural figure (our head, hair, eyes, skin, meme heads), the
procedural rig and animation unchanged.

Code: `scripts/pilot_figure.gd` (PilotFigure). Pipeline: `tools/blender/meshy_pilot.py`.
Assets: `assets/pilots/meshy_female|male.glb` (+ `.json`, the rig). Sheets:
`builds/trailer/pilots/hybrid/`.

## Outfits

- `"meshy"`: the hybrid. The Meshy body and suit, our procedural head, hair, eyes and skin on top
  (the head 1.12x women / 1.06x men: the concept's anime proportions), its neck rising out of the
  Meshy collar; the ear units as the fortified suit's. Meme heads swap in as on any body.
- `"meshy_full"`: the Meshy body with Meshy's own head and hair (the face at full detail). No hair,
  face or skin customisation (a meme head still replaces it).
- `"meshy_gel"`: the gel-sheath fortified suit (below). Our head on top, as `"meshy"`.
- `"meshy_gel_full"`: the gel body wearing the concept pilots' Meshy heads (her red bob, his brown
  hair: the `"meshy_full"` faces), female head on the female body, male on the male. Meme heads
  still swap in. `tools/blender/meshy_gel_head.py <sex>` makes `assets/pilots/meshy_gel_<sex>_head.glb`
  from the hybrid's head: the concept's high collar taken off (its navy and blue faces under the
  jaw), a neck added (a tube from inside the jaw down through the gel body's neck seal, every UV on
  a mid skin texel of the face's own texture, so the join matches the face's tone; its ends hidden in
  the head and under the seal's cap: no gap), scaled 0.94 for the slimmer figure, the chin set over
  the seal (`seal` in the gel rig JSON, written by meshy_pilot.py) with about 5-6 cm of neck. No
  material in that GLB: the game puts the hybrid's head material on it (no second texture). Near
  ~8.9k (her) / 9.3k (him), far ~1.05k, 2 materials. Sheets: `builds/trailer/pilots/gel/full/`.
- `PilotFigure.DEFAULT_OUTFIT` is the switch (now `"meshy"`; `"fortified"` the procedural fallback);
  `--pilot-outfit=meshy` / `meshy_full` / `meshy_gel` puts every figure in it for tests and captures.

## The gel suit (`"meshy_gel"`, 2026-10-13)

The Developer's alternative reference: the slim, long-legged figure with a fuller bust, the glossy
purple body-forming gel/resin sheath down the torso front (not a plate), framed by the black suit
with blue trim, the pointed pauldrons and gauntlets with the magenta lights. The reference itself is
third-party and too explicit as drawn: it stays out of the repo. GPT redrew it tastefully as clean
front A-pose sheets (the gel one smooth surface with no anatomical detail, a plain pelvis, a bare
head, the open neckline of the Developer's edit): `docs/art/pilots/gel_suit_female.png`,
`gel_suit_male.png`. Meshy image-to-3D of each (30k tris), then the same pipeline with `VARIANT=gel`:

- **The suit ends at the neckline.** Meshy's head and neck are dropped entirely (the neck cut only
  within the neck's width, everything over the chin), no head texture. The neckline's leftover skin
  (the collarbones in the scoop) is repainted as the suit's dark under-layer and the neck's cut
  capped (a fan, facing up): a clean dark neck seal our procedural neck rises out of, in the look's
  own skin tone. Head scale 1.05x women / 1.02x men (`MESHY_GEL_HEAD_S`: the slimmer figure).
- **Feet:** Meshy gave both sexes heels; the hybrid's flat armoured boots (the male concept body's)
  are grafted on both, as on the hybrid's female (x0.86 her, x0.95 him).
- **The gel is only the chest panel** (the Developer's sketch, 2026-10-13: it's there because the
  bust is expandable). After the bake, `gel_panel_only` rasterises the body's UV triangles into a
  position map and repaints every purple texel outside the panel (the abdomen, waist, sides, back)
  as the dark navy suit, its shading kept. The panel: the front, from the neckline down to a line
  just under the bust that curves up toward the sides (`panel` per sex: z0 + curve x^2, |x| < xmax;
  her the bust, him the pecs). The male's pauldrons are grown 1.3x about each shoulder (the sketch's
  larger shoulder armour, faded in over 4 cm). Sheets: `builds/trailer/pilots/gel/panel/`.
- **The gel's sheen:** `assets/pilots/meshy_gel_<sex>_gel.png` (512 px, baked from the texture's
  lavender purple): R the gel mask, G the roughness factor (0.2 on the gel). The body's own material
  takes it as its roughness texture (G) and clearcoat texture (R: a sharp wet clear coat only on the
  gel), so no extra material or draw call.
- **Bust:** the new base is fuller (by the same chord measure as the hybrid's, 5.7 vs 4.9 raw;
  `bust_base_cm` 4.4 in the procedural figure's terms on the decimated body). `BUST_ADD` is
  unchanged, so look `bust` 0..1 is about 4.4 to 9.4 cm: the larger variants. Sheet:
  `builds/trailer/pilots/gel/bust_range.png`.

Run: `VARIANT=gel blender -b --python tools/blender/meshy_pilot.py -- female models-inbox/gel-female-faithful.glb assets/pilots/meshy_gel_female.glb`
(the male likewise; `pilot-male-concept.glb` beside them for the boots). Sheets in
`builds/trailer/pilots/gel/`. Budget: near ~5.8-6.5k (body ~4.4-4.7k + our head and hair), far
~810-920, 2 materials (the gel body, our atlas), as the hybrid.

## The pipeline (`tools/blender/meshy_pilot.py`, Blender 5.2, background)

1. Import the raw Meshy GLB, **weld it** (glTF splits it at every UV seam; unwelded, the
   decimation tears it into shards).
2. **Feet** (the standing rule: normal flat feet on every Meshy human, never heels). Meshy gave the
   female heels: her foot is cut off at the top of the boot cuff and the male Meshy figure's flat
   armoured boot grafted under each ankle (scaled x0.92, its cuff over the cut). The male's own
   flat boots are kept. `tools/gpt-room/meshy.mjs` adds "flat-soled boots, no heels" to text
   prompts for people; for image-to-3D, use a source showing flat boots.
3. **Head apart** (everything over the neck cut, plus the hair by its texture colour): only the
   hair decimated (10-11k -> 5.6k tris; the face, eyes, brows, mouth and nose untouched), its
   islands repacked and the texture baked into its own 1024 px (the face gains resolution).
4. **Body**: decimated with its UVs dropped (Blender's collapse bends round UV seams into slivers)
   to 3.3k, re-unwrapped, its texture baked from the full-detail body (1024 px; the baked colour,
   no lighting pass). Meshy's own soft shading stays in it: it reads painterly under our lights,
   so no further de-lighting.
5. **Split per pivot** (the procedural rig: hips, torso, head, arm_l/r, elbow_l/r, leg_l/r,
   knee_l/r). Rigid pieces, not a skinned mesh: the figure's animation, BreachScene's bitten-off
   limbs (it hides `leg_l` / `arm_l` pivots) and HangarBase / Embark all work on per-pivot
   meshes, and pieces cost nothing per frame (no skinning, no bone updates). Each face goes to the
   nearest limb capsule; the pauldrons stay on the torso (the arm swings under them, as armour
   does); the legs under the groin line; small stray islands rejoin their neighbours; clean cuts
   at the groin, waist, elbows and knees. The seams: the cuts sit under armour overlaps (the knee
   plates, gauntlet tops, hip plates), and a capped dark-suit sleeve runs from each parent piece on
   into its child, so a bent knee or elbow shows suit, not a hole.
6. Each piece in its pivot's space at the game's scale (women 1.61 m, men 1.70 m, sole to the
   Meshy crown); the arms turned from Meshy's A-pose to hanging straight (the idle pose spreads
   them again). The rig (each pivot's position, lengths) goes to the JSON; `_build_rig` takes the
   pivots from it (`R["at"]`).
7. Far LOD per piece (body ~650 tris, Meshy head ~450).

Run: `blender -b --python tools/blender/meshy_pilot.py -- female models-inbox/pilot-female-concept.glb assets/pilots/meshy_female.glb`
(the male likewise; the female's boots need the male GLB beside hers). `BODY_TRIS=n` overrides the
body budget.

## The bust (women)

Meshy's female bust is about the procedural figure's low end. `look["bust"]` 0..1 adds 0..5 cm
(a 4.0 to 9.0 cm swell, as `PilotFigure.bust_of` / the procedural figure; the default 0.45-0.75 per
pilot): a soft-dome push forward and a little down (the gentle (1 - r^2)^1.5 slope above, a fuller
(1 - r^2) lower half, a wide base melting into the ribs, a slight separation, no apex), the chest
plate and suit moving with it. Baked into each look's own torso copy (`_bust_mesh`; looks are
cached), so no blend-shape pass and no per-frame cost. Sheet: `bust_range_meshy.png`.

## Budget

| | near | far | materials |
|---|---|---|---|
| hybrid (`meshy`) | ~5.7-6.0k (body ~4.2-4.4k with the sleeves and cuts, our head + hair ~1.6-1.9k) | ~820 | 2 (the Meshy body, our atlas) |
| `meshy_full` | ~9.9-10k (body + Meshy head 5.6k) | ~1.1k | 2 (body, head) |
| procedural fortified | ~4.5-5.0k | ~730-840 | 1 |

Loaded once per sex (two 1024 px textures each), built once per look and cached; nothing per frame.

## Not done / limits

- The pilot's own accent stripe (and the officer's gold) on the pauldrons isn't on the Meshy suit
  (everyone wears the concept's black, charcoal and blue). A tint mask on the pauldron rims would
  do it (one more texture channel) if wanted.
- Rigid pieces: deep bends (sit, run) open small seams at the hips and shoulders (the sleeves
  cover the knees and elbows); thin hip-plate edges can show as slivers by the thigh in a sit.
- Meshy's figures are a little asymmetric (the right arm hangs further out); kept as made.
- Previews: `tools/preview_pilot3d.gd -- OUT fem:meshy,man:meshy turn|cmp|anim|bust`.
