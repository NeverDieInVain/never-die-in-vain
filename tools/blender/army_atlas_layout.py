"""The army vehicles' shared decal atlas (assets/allies/army_atlas.png, 256 x 256, sRGB + alpha): its cells, in pixels
(x0, y0, x1, y1), y down. Painted by tools/blender/army_vehicles_tex.py (PIL), mapped by tools/blender/army_vehicles.py.
Plain python (both Blender's and the system's import it).

The shader (shaders/ally_vehicle.gdshader): albedo = mix(vertex colour, atlas.rgb, atlas.a), so a face mapped on a
cell shows its paint where the cell is clear and the decal where it's opaque. Faces that carry no decal sit on CLEAR
(texel 0, 0: transparent). NUMBERS: 8 variants side by side; a face whose UV2.x is 1 is shifted across them by the
vehicle's own number (INSTANCE_CUSTOM.b, scripts/allies.gd), so a platoon isn't one clone.
"""
W = H = 256
CLEAR = (0, 0, 32, 32)
SUN = (32, 0, 64, 32)          # a red disc, white rim
UNIT = (64, 0, 96, 32)         # a white unit diamond and bar
GRILLE = (96, 0, 160, 32)      # engine deck louvres
GLASS = (160, 0, 192, 32)      # a vision block / periscope / sight glass
LAMP = (192, 0, 224, 32)       # a headlight in its ring
TAIL = (224, 0, 256, 32)       # a tail light / reflector
NUMBERS = [(32 * i, 32, 32 * i + 32, 48) for i in range(8)]  # white turret / hull numbers, 8 variants
NUMBER_STEP = 32 / W
PLATE = (0, 48, 64, 64)        # a white registration plate
ROADWHEEL = (0, 64, 64, 128)   # a tank road wheel's face: tyre, dished disc (clear: the paint), hub, bolts
TYRE = (64, 64, 128, 128)      # a truck wheel's face: tyre, steel rim, holes, hub
HAZARD = (128, 64, 192, 96)    # yellow / black stripes
FIRE = (192, 64, 256, 96)      # the bowser's red plate: 火気厳禁
AMMO = (128, 96, 192, 112)     # the ammunition truck's yellow band: 弾薬
DEST = (192, 96, 256, 112)     # the bus's destination board: 臨時
BUSWIN = (0, 128, 128, 160)    # the bus's side windows: glass, pillars, the curtains' line
TRACK = (0, 160, 128, 176)     # the track's links, side on
CANVAS = (128, 128, 256, 192)  # a canvas tilt's folds, ropes and eyelets (partly clear: the paint shows)
VENT = (0, 176, 64, 208)       # a small louvre
WINDSCREEN = (64, 176, 128, 208)  # a cab's windscreen: glass, wipers, the frame
BUSFRONT = (128, 192, 192, 224)   # the bus's windscreen
CAB_SIDE = (192, 192, 256, 224)   # a cab's side window


def uv(cell, u0=0.0, v0=0.0, u1=1.0, v1=1.0, inset=0.6):
    """The four corners (bottom-left, bottom-right, top-right, top-left of the picture) of a part of a cell as UVs
    (image space, v down): a quad's points given bottom-left, bottom-right, top-right, top-left map upright."""
    x0, y0, x1, y1 = cell
    X = lambda u: (x0 + inset + u * (x1 - x0 - 2 * inset)) / W
    Y = lambda v: (y0 + inset + v * (y1 - y0 - 2 * inset)) / H
    return [(X(u0), Y(v1)), (X(u1), Y(v1)), (X(u1), Y(v0)), (X(u0), Y(v0))]


def centre(cell):
    x0, y0, x1, y1 = cell
    return ((x0 + x1) * 0.5 / W, (y0 + y1) * 0.5 / H)


def disc(cell):
    """uv for a point on a unit circle (x, y in -1..1) inside a square cell (a wheel's face)."""
    x0, y0, x1, y1 = cell
    cx, cy, r = (x0 + x1) * 0.5, (y0 + y1) * 0.5, (x1 - x0) * 0.5 - 0.8
    return lambda x, y: ((cx + x * r) / W, (cy - y * r) / H)
