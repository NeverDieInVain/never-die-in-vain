# Base interiors: the isometric "Warm 90s Anime" style (chosen 2026-10-26)

The Developer chose frame B of four (first A, Military Dusk, then "mm no, try the warm anime") (docs/media/iso_style_frames/contact_sheet.png) as the reference for every base
interior after moving the lobby to a Crusader-style isometric view ("3D but false 2D": real 3D, a fixed isometric
camera that can still push in when you sit, frame a briefing and so on). Rooms are built from modular pieces so they can
be edited one piece at a time, with no repainting.

**The reference sheet:** `docs/media/iso_style_frames/b-90s-anime-warm.png`. Every brief for a texture, prop or room in this
style attaches it, and nothing is re-drawn from a re-generation of it (see the memory note on art reference drift).

## Camera
- Orthographic, dimetric: about 30° down, rotated 45°. Two back walls (back-left, back-right) are shown; the near walls
  are cut away.
- The world renders at half the window size and is scaled up 2x by nearest neighbour (a hard pixel grid, no blur). The
  HUD and text render separately at full size.
- The camera can move (push in when seated, frame the briefing screen), but it snaps to whole internal pixels.

## Palette (`palette_warm_anime.json`, swatches in `palette_warm_anime.png`)
- **24 environment colours:** warm cream, sand and beige wall panels, warm grey floor tiles, olive and khaki military
  greens, dark brown-black trims.
- **8 accents, used sparingly:** low sun gold, brass, screen teal, plant green, flag navy, deep red, wood, highlight
  cream.
- Rooms, props and tiles use ONLY these colours. Characters keep their own hair and livery colours (they are the people
  in the room and should stand out).
- `frame_B_snapped_to_palette.png` shows the frame cut down to the palette: that's the bar a finished room must hit.

## Light and shadow
- Late-afternoon sun through high window bands: broad honey-gold light shapes across walls and floor, gentle
  cel-shaded shadows, the cool teal of screens as the counter-light. Warm and inviting, never flat.
- Soft cast shadows and contact shadows under every seat, prop and person; modestly darker corners.
- The floor is quiet and mid-dark; people and the things you can use are the brightest values in the room.

## Line and detail
- Thin dark outlines on silhouettes only (people, furniture, door frames). Never on internal creases, tiles or faces.
  The screen-space ink pass is gone for good: it drew squiggles over the chibis' faces.
- Texture detail sized to survive at the internal resolution (about 64 texels per metre). No fine grain, scratches or
  photo noise. Seams and markings are wide enough to read.

## Modular kit
- Floor tile, wall segment, corner, pillar, door frame, skirting and trim pieces on one grid (the tile size is set
  when the kit is made), plus props as separate pieces.
- Rooms are laid out from data (the lobby editor) and never painted whole.

## Characters
- The existing 3D chibis with simple faces and no normal detail, an outline on the silhouette only and a contact
  shadow. Pre-rendered sprites from the same rigs are the fallback if live 3D won't read at this size.
- No headsets, headbands or head units on pilots, in any brief.

## Superseded
Frame A, Military Dusk, was picked first and then dropped the same day; its palette is kept as
`palette_military_dusk.json` for reference only.
