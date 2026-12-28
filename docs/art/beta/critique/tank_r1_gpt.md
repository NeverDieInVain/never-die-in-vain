The first pass captures “red spider monster with a human grin,” but it does not yet read specifically enough as the official Tank-class. The biggest problems are the missing central sensor, overly geometric face, elevated arm pose, and sparse/stilt-like locomotor legs. The procedural surface also reads as embossed fingerprints rather than exposed muscle.

## Priority 1 — Fix the silhouette

### 1. Make the body lower, broader, and more front-heavy
- Widen the main facial/body mass by roughly **20–25%**.
- Reduce its visible height by around **10–15%**.
- Bring the underside closer to the ground. The official creature looks like a **heavy face dragging itself forward**, not a torso suspended on spider stilts.
- The widest point should be around the brow/arm roots, with the body tapering beneath the mouth.
- Round the side profile. The current large triangular cheek spikes make it resemble armour or a crab shell; the references are fleshy and swollen despite their anatomical ridges.

At swarm distance, this broad, low “red face with arms” silhouette is more important than any surface detail.

### 2. Rebuild the sensor bulb and stalk
This is the most conspicuously missing identifying feature.

- Add a clear central stalk rising from behind the brow.
- The stalk should be relatively narrow, then terminate in a **large fleshy oval/teardrop sensor bulb**.
- From the front, the complete bulb should be visible above the brow rather than merging into a knotted head shape.
- Make the bulb about **20–25% of body width** and around **one third of the face height**.
- Cover its front-facing surface with large, irregular dark sensor pits. These should be actual dark spots or shallow inset polygons, not fine texture.
- Use approximately **9–14 readable pits**, varying their size. They must remain identifiable at medium distance.

The existing top mass looks like an indistinct clenched knot and will disappear entirely in a swarm.

### 3. Change the arms from raised “mantis” limbs to lateral grasping arms
The references show the arms extending outward from the upper body in a broad, oppressive arc.

- Lower both upper arms substantially.
- Make the shoulder-to-elbow segment travel mostly outward and slightly downward, not sharply upward.
- Place the elbows approximately level with the brow or upper mouth, rather than above the sensor base.
- Extend the forearms forward and outward so the hands occupy the creature’s outer silhouette.
- Increase arm thickness around the shoulder and upper arm by approximately **25–35%**.
- Keep the forearms sinewy but not uniformly tubular.
- The total fingertip-to-fingertip arm span should be around **1.8–2 times the body width**.

The current pose reads passive and puppet-like. The official pose reads as though it is simultaneously running, bracing, and reaching for the viewer.

### 4. Replace the sparse spider legs with the official dense undercarriage
The Tank-class should read as a low, multi-legged scuttling organism.

- Ensure there are **six locomotor legs**, three on each side, in addition to the two grasping arms.
- The current presentation reads as only one prominent stilt per side, with perhaps another partly hidden.
- Cluster the leg roots underneath and behind the cheeks.
- The front pair should project outward/forward, the middle pair laterally, and the rear pair backward.
- Shorten their apparent ground clearance and increase proximal thickness. Each leg should begin fleshy and muscular, then narrow toward a pointed contact end.
- Avoid identical angular zigzags. Offset the joints and vary the planted positions.
- The body should appear supported by a crowded ring of legs, not balanced on four needles.

For swarms, the legs can use simple tapered segments, but the **count, spread, and low stance** need to be visible in silhouette.

## Priority 2 — Correct the face

### 5. Enlarge and lower the mouth slightly
The current mouth is wide, but its rectangular construction and surrounding star-shaped planes make it feel attached to a mask.

- Target a mouth width of roughly **55–65% of the main body width**. Do not push it to 70% unless testing shows the body will usually be very small onscreen.
- Lower the mouth so its centre sits slightly below the body’s vertical midpoint.
- Give it a broad shallow arc: wider at the corners, with the lower lip hanging beneath it.
- Recess the entire mouth cavity into the face. It should feel like a deep cut through flesh rather than a tooth panel placed on top.
- Thicken the upper and lower gum/lip masses, especially at the corners.
- Make the mouth corners terminate in dark creases rather than pointed cheek armour.
- The lower jaw should be a heavy rounded fleshy pouch. The current sharply faceted chin is too angular.

### 6. Make the teeth organic rather than a uniform grille
- Reduce the rigid “piano keyboard” regularity.
- Keep the iconic dense row of pale human-like teeth, but introduce small width, height, and alignment variations.
- Use slightly rounded or bevelled tooth faces.
- Let the outer teeth follow the mouth curvature and turn into perspective.
- Add a dark maroon mouth cavity behind them.
- Include a muted yellow-pink gum strip, particularly visible above the teeth.
- Keep the teeth high contrast because they are one of the three critical swarm identifiers: **red mass, black-spotted bulb, white grin**.

Do not spend many polygons separating every tooth. A curved tooth strip with texture/UV divisions will likely read better and cost less.

### 7. Rebuild the brow and cheeks as muscle groups
The official face has large radiating anatomical bundles; the current version has thin triangular shards.

- Build two huge brow/cheek fans descending from the sensor base toward the mouth corners.
- Each side should contain approximately **3–5 major fleshy bundles**, not dozens of tiny ridges.
- Make the inner brow thicker and more vertical, framing the sensor stalk.
- Sweep the outer brow fibres diagonally down and outward toward the cheeks and arm roots.
- Add rounded cheek masses beside the mouth, compressing around its corners.
- Remove or soften the star-shaped central planes above the mouth.
- Avoid long isolated spikes unless they correspond to a clear tendon or limb attachment.

Think “temporalis, masseter, and pectoral fibres grotesquely reorganised into a face,” not crystalline armour.

## Priority 3 — Make the écorché treatment anatomically readable

The current fine directional pattern is the wrong solution. It produces moiré, follows individual triangles inconsistently, and makes the surface look wood-grained or fingerprinted.

### Use three levels of muscle information

#### A. Large forms in geometry
Spend polygons on:
- paired brow fans;
- thick shoulder/upper-arm masses;
- biceps/triceps-like upper-arm separation;
- major forearm flexor bundle;
- rounded cheek/masseter masses;
- thick proximal leg muscles;
- heavy lower-jaw/lip mass.

These should still read with a flat material and no normal map.

#### B. Fibre direction in the texture
Paint broad fibre bands, around **4–8 pixels wide at final texture resolution**, following each muscle:

- Brow: sensor base diagonally toward mouth corners.
- Cheek: mostly vertical/diagonal around the mouth.
- Upper arm: shoulder to elbow along the limb.
- Forearm: elbow to wrist/finger roots.
- Fingers: lengthwise.
- Thigh/proximal leg: body attachment toward the first joint.
- Distal leg: joint to pointed end.
- Sensor stalk: vertical.
- Sensor bulb: fibres radiating around the dark pits.

Do not let one global procedural pattern flow across muscle boundaries.

#### C. Tendons and fascia as sparse pale accents
- Add narrow desaturated pink or beige tendons at wrists, elbows, finger joints, ankle-like joints, and around the mouth corners.
- Use pale fascia only to separate major muscle groups.
- Avoid outlining every fibre. At this polycount and swarm density, that becomes noise.

### Surface finish
- Reduce specular intensity and tighten highlights.
- The current glossy surface resembles lacquered meat or plastic.
- Use mostly rough, damp flesh with occasional small wet highlights on the lips, gums, sensor bulb, and tendon edges.
- Bake broad lighting information into the albedo if needed, but avoid directional highlights that conflict when the creature rotates.

## Priority 4 — Colour correction

The model is currently too uniformly brown-maroon.

Recommended palette structure:

- **Main exposed muscle:** saturated dark crimson/red, approximately `#8F2528` to `#B93635`.
- **Lit muscle ridges:** warm fleshy scarlet, approximately `#D2554D`.
- **Deep separations/recesses:** blackened burgundy, approximately `#351116` to `#58171D`.
- **Tendons/fascia:** muted salmon-beige, approximately `#C98070` or `#D39A84`.
- **Lips/gums:** darker wet wine-red with restrained yellow-pink gum accents.
- **Teeth:** dirty ivory, not neutral grey; around `#D8D2B7`, with brown-maroon occlusion.
- **Sensor bulb:** slightly brighter pink-red than the body.
- **Sensor pits:** near-black maroon, not pure black.
- **Claw/contact tips:** dark dried-blood brown rather than neutral black.

The official art gets much of its readability from pale teeth against dark red flesh and the dotted sensor against a brighter bulb. Preserve those value contrasts aggressively.

## Arm joints and hands

- Give the shoulders a clear fleshy socket integrated into the brow/upper body.
- Define one readable elbow, even if only through a bend and tendon patch.
- Widen the palm. The current palm is almost absent, making the digits look like wires attached directly to the wrist.
- Use long, human-adjacent grasping fingers with knuckle breaks, matching the official count visible in the reference.
- Slightly splay and curl them toward the ground/viewer.
- Fingers should taper but remain fleshy for most of their length; only the terminal section should become claw-like.
- Avoid perfectly parallel hanging fingers.
- For cockpit-clinging animations, make the finger roots and two primary joints sufficiently separated to support convincing wrapping poses.

Close-up encounters will live or die on the hands, mouth cavity, and sensor bulb. Those deserve more geometry than the distal walking legs.

## Polygon-budget priorities

For a 1,000–1,400 triangle target, I would allocate visual complexity in this order:

1. **Broad body and mouth silhouette**
2. **Sensor stalk and spotted bulb**
3. **Long lateral arms and articulated hands**
4. **Six-leg silhouette and joint placement**
5. **Brow/cheek muscle masses**
6. **Mouth depth and curved teeth strip**
7. Distal leg shaping
8. Small fibre and tendon detail

Potential savings:
- Use a textured curved strip for each tooth row rather than individually modelled teeth.
- Use simple 3–5-sided tapered distal legs.
- Keep hidden underside geometry extremely simple.
- Put fibre detail in albedo, not geometry.
- The sensor pits can be painted or shallow inset dark polygons; they do not need deep cavities.
- Reserve extra loops for mouth opening, hands, shoulder deformation, and the sensor silhouette.

## What matters by viewing distance

### Swarm distance
Only these will consistently survive:

- Broad, low red body.
- Wide white grin.
- Obvious spotted sensor bulb.
- Huge lateral arms.
- Dense six-legged scuttling silhouette.
- Strong dark-red/light-red separation.

Fine muscle fibres will alias and should not be relied upon. Consider a simplified swarm material or mip treatment that preserves broad muscle bands rather than averaging everything into brown.

### Mid-range
Players will begin to read:

- Mouth curvature and gums.
- Brow/cheek fans.
- Hand silhouettes.
- Sensor pits.
- Major limb muscle bands.
- Individual leg count and gait.

### Cockpit/clinging close-up
Prioritise:

- Deep dark mouth cavity behind the teeth.
- Slight tooth irregularity and stained gums.
- Thick wet lips and compressed mouth corners.
- Sensor pits and fleshy stalk transition.
- Palm volume, knuckles, finger joints, and tendons.
- Directional muscle fibres that correctly follow anatomy.
- Limited wet highlights rather than full-body gloss.

## Recommended next-pass order

1. Block out a wider, lower body with no surface detail.
2. Add the large spotted sensor bulb and clean stalk.
3. Repose and thicken the arms into the low lateral reference silhouette.
4. Establish all six locomotor legs in a dense, low stance.
5. Lower and recess the mouth; reshape it into a curved grin.
6. Replace the star-shaped face planes with large paired brow and cheek muscles.
7. Correct palms, finger joints, and grasping poses.
8. Replace the procedural ridges with hand-authored muscle groups and directional fibres.
9. Shift the palette toward brighter scarlet muscle, deeper burgundy recesses, ivory teeth, and a pink-red sensor.
10. Test the model as an unlit silhouette, at swarm size, and pressed directly against the cockpit camera before adding further detail.

The fastest route to the official look is not more texture detail. It is the **low broad body, dotted sensor bulb, lateral grasping arms, crowded six-legged stance, and recessed human-toothed grin**.