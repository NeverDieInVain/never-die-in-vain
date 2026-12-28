"""The base kit's texture layers, shared by tools/blender/base_kit_tex.py (which paints them) and
tools/blender/base_kit.py (which maps the models onto them). No imports: Blender's Python reads this too.

Two Texture2DArrays (sized to what reaches the screen, 2026-10-18: memory first):
  SURFACES  assets/base/tex/base_albedo.png (RGB, 512 px a layer, a vertical strip) + base_normal.png (normal + roughness,
            256 px): the tiling GPT surfaces, layers 0..SURF_COUNT-1. At a 4 m tile 512 px is 128 px a metre, more than
            a PS2-era wall ever shows; VRAM-compressed (BC1 / BC3) with mipmaps.
  ATLASES   assets/base/tex/base_atlas.png (RGBA, 1024 px a layer): the facade parts, the stencils (alpha cut out), the
            lamp palette: UV2.x = ATLAS0 + its index, so the shader knows which array to read. 1024 keeps the signs'
            Japanese legible on 256 px cells.

  name: (layer, tile_u metres, tile_v metres, roughness)   tile 0: an atlas (UVs are cells, never tiled)
"""
LAYERS = {
    "concrete": (0, 4.0, 4.0, 0.92),
    "corr_wall": (1, 4.0, 4.0, 0.62),
    "corr_roof": (2, 4.0, 4.0, 0.55),
    "olive": (3, 3.0, 3.0, 0.72),
    "steel": (4, 3.0, 3.0, 0.55),
    "apron": (5, 10.0, 10.0, 0.9),
    "sandbag": (6, 1.8, 2.0, 1.0),
    "prefab": (7, 4.8, 4.8, 0.8),
    "roof": (8, 4.0, 4.0, 0.68),
    "tank": (9, 8.0, 8.0, 0.6),
    "charred": (10, 3.0, 3.0, 1.0),
    "rust": (11, 3.0, 3.0, 0.85),
    "paint": (12, 2.0, 2.0, 0.6),  # light neutral painted steel: the vertex colour is its paint
    "container": (13, 2.4, 2.4, 0.5),  # pale neutral corrugated steel (the shipping containers): the vertex colour paints it
    # Hangar Four's outside (the Developer 2026-11-09: "proper GPT textures relevant to its scale"): corr_wall's tile and
    # normals (shaders/base_kit.gdshader reads layer 19 as layer 1) under one GPT painting of the whole 90 x 60 m wall.
    "h4_clad": (19, 4.0, 4.0, 0.62),
    "h4_roof": (17, 4.0, 4.0, 0.55),  # Hangar Four's roof: corr_roof's tile and normals under the same painting
    "ha_clad": (18, 4.0, 4.0, 0.62),  # the arch hangars (54 m wide, 17 m tall): the same painting at half its size
    "facade": (20, 0.0, 0.0, 0.5),  # windows, doors, shutters, vents, signs, glass: 4 x 4 cells
    "marks": (21, 0.0, 0.0, 0.7),  # stencils with alpha (digits, emblem, hazard, text): 4 x 4 cells, cut out
    "lamps": (22, 0.0, 0.0, 0.3),  # flat lit colours (8 x 8 palette cells), the emissive faces
}
SURF_COUNT = 14
SURF_PX = 512
NORMAL_PX = 256
ATLAS0 = 20
ATLAS_COUNT = 3
ATLAS_PX = 1024

# facade cells (4 x 4)
F_WIN, F_WIN_LIT, F_DOOR, F_DOOR_OLIVE, F_SHUTTER, F_VENT, F_BOX, F_TOWER_GLASS = range(8)
F_WIN_BARS, F_SKY, F_SIGN_WHITE, F_SIGN_RED, F_SIGN_YELLOW, F_SIGN_BLUE, F_HANGAR_DOOR, F_PANEL = range(8, 16)
# marks cells (4 x 4): digits 0-9 are cells 0-9
M_HAZARD, M_EMBLEM, M_REDWHITE, M_NOFLAME, M_KITAYAMA, M_CHEVRON = range(10, 16)
# lamps palette (8 x 8 cells of the layer): albedo = the emission colour
L_WHITE, L_WARM, L_RED, L_AMBER, L_GREEN, L_GLASS, L_SODIUM, L_BLUE, L_BLACK, L_WHITE_PAINT, L_YELLOW_PAINT = range(11)
