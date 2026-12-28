# Room art reference: the 6 × 6 m test room (approved 2026-10-24)

The Developer, on the test room: "I think you've got it. Save this as a design reference."

**Every base room is built to this standard.**

![test room](../media/testroom/testroom_still.png)
![with chibis](../media/testroom/testroom_chibi_sitting.png)

- Demo video: `docs/media/testroom/testroom_chibi_demo.mp4`
- In-game scene: `TestRoom.bat` (`scenes/testroom.tscn`)

## Look

The look is the **original painted hub** (`assets/lounge/hub.png`): a military-industrial lobby in painted pixel art.

- **Palette:** dark navy steel walls and pilasters, cool grey tiles, amber accents (sconces, floor lines, hazard stripes, pinstripes), warm wood, dusty greens.
- **No flat colours, anywhere.** Every surface wears painted art.
- **Light:** a cool, dim ambient broken by warm amber sconce pools. Screens glow blue. Nothing clips to white.

## Camera and walls

- **Camera:** the game's fixed camera: orthographic, 38° down, from the south. It never turns.
- **North wall:** full height, facing the camera. It carries the room's identity (boards, plaques, windows, sconces).
- **Side walls:** straight, full height. They read as dark wall strips with their gunmetal cap.
  - Leaning them was tried and dropped: their south ends became slanted slabs.
- **South wall:** a **0.9 m cutaway rim**. Its door is cut at the rim too, so you see the door's front.
- **Nothing cuts away or pops** as the pilot walks.
- **Scale:** rooms are human scale (the test room: 6 × 6 m, walls 3.2 m). The game's chibis stand at **×1.45** (about 1.67 m), so seated hips (0.27 m × 1.45) land on a 0.40 m seat.

## Pipeline

1. **GPT paints the surfaces** (`room_request_art`, with `assets/lounge/hub.png` as the reference):
   - walls: a full-height elevation that tiles horizontally;
   - floor: a 4 × 4 tile texture that tiles on all edges;
   - doors: front-on, and each leaf must stand on its own;
   - a trim sheet in four horizontal bands: gunmetal frame, navy column, amber floor paint, hazard stripes;
   - wall pieces (boards, plaques, service panels, vents, lamps), as sheets cropped into `tools/lobby_art_src/<room>/`.
2. **GPT paints each prop as a concept**: one object, a three-quarter view from the front-left, on plain light grey. Then **Meshy** makes it 3D (`room_request_model`, image to 3D, 6–12k triangles). Its texture *is* the painting, so it stays on-style.
3. **Blender** builds the room from these (`tools/blender/testroom.py`):
   - UVs in metres;
   - trim-sheet bands for frames, caps and floor paint;
   - floor paint desaturated through a hue/saturation node (worn, not fresh).
4. **Grime** comes from GPT's decal shapes, softened into a falloff in a single dark tone at low strength. It darkens only.
   - Grime runs along the wall feet (dark edge against the wall), at doors, and under chairs and tables.
   - Raw pixel-speckle decals read as noise: don't use them as they are.
5. **Export** (`tools/blender/testroom_export.py`) to a glb. Godot's import uses `embedded_image_handling=3` (uncompressed).
   - Godot adds the lights: ambient Color(0.42, 0.47, 0.62) × 0.6, a cool overhead directional light, warm sconce omni lights, SSAO and linear tone mapping (`scripts/testroom.gd`).
6. **Don't** add a pixel or quantise post-pass. It made the image grainy and shifted the colours.
