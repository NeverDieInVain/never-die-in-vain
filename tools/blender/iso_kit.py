"""THE ISO KIT (2026-10-26, the Developer: "build the briefing room test in the Warm Anime iso style: modular kit pieces,
half-res pixel pipeline, camera push-in when sitting"; the style: docs/art/iso_style/STYLE_GUIDE.md). Every piece of a
base room its own glb, so a room is a layout of pieces (data/iso_rooms/<room>.json, scripts/iso_room.gd) and any piece
can be moved, swapped or remade without repainting anything.

  blender -b --python tools/blender/iso_kit.py -- --props-raw   -> tools/iso/_raw/<prop>.png (the props' own textures)
  blender -b --python tools/blender/iso_kit.py                  -> assets/iso/kit/<piece>.glb, assets/iso/props/<prop>.glb
(tools/iso/build.py runs both, with tools/iso/kit_tex.py between: the textures cut to the kit's density and colours.)

Pieces (metres; Blender x east, y north, z up; a wall piece runs along +x from its origin, its room face at y = 0
facing -y (south, into the room), its thickness behind (+y)):
  floor_2x2    a 2 x 2 m floor slab, top at z 0, its edge 0.15 m deep (the cutaway's visible rim)
  wall_1       1 m of plain wall, WALL_H tall
  wall_window  1 m of wall with the high window band
  door_2       2 m of wall with the double door
  corner       the post where two walls meet (behind both faces)
  screen_4     the 4 m wall screen (its glass is the "mission_screen" surface the game draws the briefing on)
  screen_6     the 6 m one, 0.5 to 2.6 m up (most of a wall)
  emblem       the floor's winged emblem (a cut-out decal), 2 m wide
  floor_line   1 m of the floor's painted line, 0.08 m wide
Props: the briefing room's Meshy models (models-inbox/), fitted to size, front to -y.
"""
import os, sys
import bpy
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import roomkit as K

ROOT = K.ROOT
TEX = os.path.join(ROOT, "assets", "iso", "tex")
RAW = os.path.join(ROOT, "tools", "iso", "_raw")
KIT = os.path.join(ROOT, "assets", "iso", "kit")
PROPS = os.path.join(ROOT, "assets", "iso", "props")
WALL_H = 2.8  # (tools/iso/kit_tex.py)
WALL_T = 0.2
SLAB = 0.15
RAW_MODE = "--props-raw" in sys.argv
## prop: (Meshy model, fit axis and size)
PROP_LIST = {"lectern": ("briefing-lectern", ("z", 1.15)), "flag": ("briefing-flag", ("z", 2.2)),
             "chair": ("briefing-chair", ("z", 0.72)), "plant": ("testroom-plant", ("z", 1.0)),
             # (2026-10-29, the Developer: "use Meshy for 3D objects": the briefing room's furniture as real props)
             "extinguisher": ("briefing-extinguisher", ("z", 1.05)), "watercooler": ("briefing-watercooler", ("z", 1.25)),
             "bin": ("briefing-bin", ("z", 0.55)), "cabinets": ("office-cabinets", ("z", 1.3)),
             "crates": ("hall-crates", ("z", 0.95)),
             # (2026-10-29, the Developer: "build some other rooms": the base's existing Meshy furniture, reused, and four new)
             "pool_table": ("lobby-pool-table", ("xy", 2.75)), "jukebox": ("lobby-jukebox", ("z", 1.6)),
             "sofa": ("testroom-sofa", ("z", 0.85)), "armchair": ("lobby-armchair", ("z", 0.85)),
             "tv": ("lobby-tv", ("z", 1.25)), "mess_table": ("lobby-mess-table", ("z", 0.78)),
             "mess_chair": ("lobby-mess-chair", ("z", 0.82)), "fridge": ("croaka-fridge", ("z", 1.05)),
             "coffee_table": ("testroom-table", ("z", 0.5)), "vending": ("briefing-vending", ("z", 1.85)),
             "class_chair": ("class-chair", ("z", 0.85)), "class_desk": ("class-desk", ("z", 0.75)),
             "class_computer": ("class-computer", ("z", 1.15)), "whiteboard": ("briefing-whiteboard", ("z", 1.8)),
             "bookshelf": ("bedroom-shelf", ("z", 1.8)), "office_desk": ("office-desk", ("z", 1.25)),  # (to its lamp top: the desktop 0.76 m)
             "office_chair": ("office-chair", ("z", 1.15)), "office_console": ("office-console", ("z", 1.7)),
             "sideboard": ("office-sideboard", ("z", 1.25)), "flag_red": ("office-flag-red", ("z", 2.0)),
             "toilets": ("briefing-toilets", ("z", 2.0)), "basins": ("wash-basins", ("z", 0.95)),
             "shower": ("wash-shower", ("z", 2.1)), "lockers": ("wash-lockers", ("z", 1.9)),
             "bench": ("hall-bench", ("z", 0.45)), "gantry": ("hangar-gantry", ("z", 7.5)),
             "hangar_machine": ("hangar-machine", ("z", 1.3)), "hangar_terminal": ("hangar-terminal", ("z", 1.4)),
             "workbench": ("hangar-workbench", ("z", 1.4)), "clutter_a": ("hangar-clutter-a", ("z", 1.6)),
             "clutter_b": ("hangar-clutter-b", ("z", 1.5)), "simpod": ("briefing-simpod", ("z", 2.4)),
             "terminal_desk": ("testroom-terminal", ("z", 1.2)),
             # (2026-10-29 audit, the Developer "some furniture a tad large, e.g. the rec room table": the square table
             # by its height (it came out 1.19 m tall fitted by its footprint), the pool table to a real 2.75 m, the
             # mess chairs and the ping-pong table a little smaller beside the 1.4 m pilots)
             # (2026-10-29: the rec room's L sofa and ping-pong table, the hangar's tool chest, drums and forklift)
             "lsofa": ("rec-lsofa", ("z", 0.72)), "pingpong": ("rec-pingpong", ("z", 0.92)),
             "toolchest": ("hangar-toolchest", ("z", 1.05)), "drums": ("hangar-drums", ("z", 1.05)),
             "forklift": ("hangar-forklift", ("z", 2.2)),
             "square_table": ("rec-square-table", ("z", 0.84)), "peepmaster": ("lobby-peepmaster", ("z", 1.85)),
             # (the ready room's: the sortie board, the radio watch console, the archive, the computer desk)
             "mission_board": ("ready-mission-board", ("xy", 2.4)), "watch_console": ("ready-watch-console", ("xy", 1.6)),
             # (2026-11-02, the Developer: "nicer looking mission board asset": the ready room's wall-hung OPS BOARD,
             # a Sunburst concept docs/art/iso_style/props_toon/mission_board.png through Meshy; hung "y" up the wall)
             "ops_board": ("ready-ops-board", ("xy", 2.4)),
             "crt_desk": ("ready-crt-desk", ("xy", 1.4)),
             "memorial": ("quarters-memorial", ("xy", 0.5)),  # (the flowers outside a fallen pilot's sealed room)
             # (2026-10-30, the HALL OF HEROES room as the old lounge's: the long table of candles and the wreath under the names)
             "candle_table": ("heroes-candle-table", ("z", 1.05)),
             # (2026-10-30, the Developer: "add a statue": the lobby's bronze pilot on her granite plinth, the toon set's)
             "statue": ("toon-statue", ("z", 2.4)), "statue_dark": ("toon-statue", ("z", 2.4)),
             # (2026-10-31, the Developer: "finish the lobby ... same level as the old lobby": the old lounge's arcade
             # cabinet and soaking tub, toon set only)
             "arcade": ("toon-arcade", ("z", 1.75)), "soak_tub": ("toon-soak_tub", ("xy", 1.7))}
## THE TOON SET (2026-10-30, the Developer: "a new class of assets via sunburst-->meshy, sliiightly more cartoonish and
## still pixely"): Sunburst concepts (docs/art/iso_style/props_toon) through Meshy (tools/gpt-room/toon_props.mjs),
## each toon_<prop> the same size as its classic one; IsoRoom.prop_path picks them in the TAB menu's PROPS: TOON
for _p in ("vending", "watercooler", "armchair", "coffee_table", "tv", "plant", "jukebox", "office_desk", "peepmaster"):
    if os.path.exists(os.path.join(ROOT, "models-inbox", "toon-%s.glb" % _p.replace("_", "-"))) or             os.path.exists(os.path.join(ROOT, "models-inbox", "toon-%s.glb" % _p)):
        _m = "toon-%s" % _p if os.path.exists(os.path.join(ROOT, "models-inbox", "toon-%s.glb" % _p)) else "toon-%s" % _p.replace("_", "-")
        PROP_LIST["toon_" + _p] = (_m, PROP_LIST[_p][1])
## THE FUNERAL GROUND'S BUILDINGS AND THINGS (2026-11-06, the Developer: "create a suitable outdoor area"): the same
## pipeline from docs/art/funeral (tools/gpt-room/funeral_props.mjs; tools/iso/funeral_tex.py cuts the textures)
for _p, _f in (("hangar", ("xy", 15.0)), ("tower", ("z", 10.0)), ("coffin", ("xy", 2.1)), ("tree", ("z", 4.5)), ("lamp", ("z", 0.8))):
    if os.path.exists(os.path.join(ROOT, "models-inbox", "funeral-%s.glb" % _p)):
        PROP_LIST["funeral_" + _p] = ("funeral-" + _p, _f)
## --only=<prefix>: just the props whose names start so (and no kit pieces): a set rebuilt alone
ONLY = next((a[7:] for a in sys.argv if a.startswith("--only=")), None)
if ONLY is not None:
    PROP_LIST = {k: v for k, v in PROP_LIST.items() if k.startswith(ONLY)}
TEX_PX = 256  # a prop's texture, at most (about the kit's 64 texels a metre over a Meshy atlas)
TEX_PX_PROP = {"statue": 768, "statue_dark": 768, "toon_peepmaster": 1024, "ops_board": 512, "funeral_hangar": 1024, "funeral_tower": 1024,
               "funeral_coffin": 1024, "funeral_tree": 512}  # (the lobby statue's face, the Developer 2026-10-31: "the head looks janky"; the PEEPMASTER's lettering and frog,
# "a bit more crisp": tools/iso/kit_tex.py's SNAP_N too)
## (the Developer 2026-10-31: "make the plinth more granite") props standing on a plinth: everything up to its top in
## the lobby floor's granite darkened, box-mapped, instead of the Meshy texture's palette-snapped guess at stone
GRANITE_PLINTH = {"statue_dark": "dark"}  # (the stone: "floor" as the floor, or "dark"; 2026-10-31 the Developer: "neither go back to the original plinth": the statue keeps its Meshy plinth)


def granite_plinth(o, tone="floor"):
    """The plinth, made properly (the Developer 2026-10-31: "do a better plinth"): Meshy's plinth (every face at or
    under its top: the big flat upward face lowest above a fifth of the height) cut away and an authored one built in
    its place at its top's height and footprint: a wide low base step, a moulding, the die with a bronze plaque on its
    front, a brushed steel band, a cornice and the top slab. The stone the lobby floor's granite ("floor", as the floor)
    or that darkened ("dark"), box-mapped 3 m a repeat (no grout lines on it)."""
    import bmesh
    import numpy as np
    h = max(v.co.z for v in o.data.vertices)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    tops = {}
    for f in bm.faces:
        if f.normal.z > 0.95 and 0.2 * h < f.calc_center_median().z < 0.5 * h:
            k = round(f.calc_center_median().z, 2)
            tops[k] = tops.get(k, 0.0) + f.calc_area()
    top = max(tops, key=tops.get)
    near = [v.co for v in bm.verts if top - 0.12 < v.co.z <= top + 0.01]
    x0, x1 = min(c.x for c in near), max(c.x for c in near)
    y0, y1 = min(c.y for c in near), max(c.y for c in near)
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    W, D = x1 - x0 - 0.1, y1 - y0 - 0.1  # (the die; the cornice and the slab stand out over it to the old top's edge)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.calc_center_median().z <= top + 0.01], context="FACES")
    path = os.path.join(ROOT, "assets", "iso", "skin", "floor_granite.png")
    if tone == "dark":
        path = os.path.join(TEX, "prop_plinth_granite.png")  # (the floor's granite darkened: polished black on the grey)
        src = bpy.data.images.load(os.path.join(ROOT, "assets", "iso", "skin", "floor_granite.png"))
        px = np.array(src.pixels[:]).reshape(-1, 4)
        px[:, :3] = px[:, :3] ** 1.15 * 0.72
        img = bpy.data.images.new("plinth_granite", src.size[0], src.size[1], alpha=True)
        img.pixels = px.ravel()
        img.filepath_raw = path
        img.file_format = "PNG"
        img.save()
    stone = closest(K.mat_file("granite_" + tone, path, rough=0.35))
    steel = K.mat("plinth_steel", color=(0.3, 0.32, 0.36, 1.0), rough=0.4)
    bronze = K.mat("plinth_bronze", color=(0.42, 0.28, 0.12, 1.0), rough=0.45)
    mats = []
    for m in (stone, steel, bronze):
        o.data.materials.append(m)
        mats.append(len(o.data.materials) - 1)
    uv = bm.loops.layers.uv.active
    t = top
    boxes = [  # (half width out over the die, half depth out, z0, z1, material)
        (0.12, 0.12, 0.0, 0.1, 0), (0.07, 0.07, 0.1, 0.14, 0), (0.0, 0.0, 0.14, t - 0.17, 0),
        (0.015, 0.015, t - 0.17, t - 0.12, 1), (0.0, 0.0, t - 0.12, t - 0.09, 0), (0.035, 0.035, t - 0.09, t - 0.06, 0),
        (0.05, 0.05, t - 0.06, t, 0),
    ]
    pw, ph = min(0.42, W * 0.55), 0.15  # (the plaque on the die's front, -y)
    zc = (0.14 + t - 0.17) / 2
    boxes_xyz = [(cx - W / 2 - ox, cx + W / 2 + ox, cy - D / 2 - oy, cy + D / 2 + oy, z0, z1, mi) for ox, oy, z0, z1, mi in boxes]
    boxes_xyz.append((cx - pw / 2, cx + pw / 2, cy - D / 2 - 0.012, cy - D / 2, zc - ph / 2, zc + ph / 2, 2))
    for bx0, bx1, by0, by1, bz0, bz1, mi in boxes_xyz:
        r = bmesh.ops.create_cube(bm, size=1.0)
        for v in r["verts"]:
            v.co.x = bx0 if v.co.x < 0 else bx1
            v.co.y = by0 if v.co.y < 0 else by1
            v.co.z = bz0 if v.co.z < 0 else bz1
        fs = {f for v in r["verts"] for f in v.link_faces}
        for f in fs:
            f.material_index = mats[mi]
            f.normal_update()
            a = max(range(3), key=lambda i: abs(f.normal[i]))
            u, w = [i for i in range(3) if i != a]
            for l in f.loops:
                l[uv].uv = (l.vert.co[u] / 3.0 + 0.1, l.vert.co[w] / 3.0 + 0.1)
            f.smooth = False
    bm.to_mesh(o.data)
    bm.free()
    print("plinth (%s): top %.2f m of %.2f, die %.2f x %.2f" % (tone, top, h, W, D))


def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def closest(m):
    """Nearest-pixel sampling on every texture (the glb's sampler: the game reads hard pixels)."""
    for n in m.node_tree.nodes:
        if n.type == "TEX_IMAGE":
            n.interpolation = "Closest"
    return m


def tex(name, alpha=False, emit=0.0):
    return closest(K.mat_file(name, os.path.join(TEX, name + ".png"), alpha=alpha, emit=emit))


def solid(name, rgb):
    return K.mat(name, color=(rgb[0] / 255, rgb[1] / 255, rgb[2] / 255, 1.0))


def export(obj, path):
    bpy.ops.object.select_all(action="DESELECT")
    for o in [obj] + list(obj.children_recursive):
        o.select_set(True)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True, use_selection=True,
                              export_lights=False, export_cameras=False)
    print("exported", os.path.relpath(path, ROOT))


def U(u0, u1, v0, v1):
    return lambda p: [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]


def wall(name, w, tex_name, cap_rgb=(58, 55, 43), h=WALL_H, tile_h=WALL_H):
    """w m of wall: its face textured (the whole texture across it, repeated up a taller wall every tile_h m), the top
    and ends the cap's colour."""
    M = K.Mesh(name)
    face = tex(tex_name)
    cap = solid("cap" + str(cap_rgb[0]), cap_rgb)
    K.box(M, 0, w, 0, WALL_T, 0, h, {"s": (face, U(0, 1, 0, h / tile_h)), "top": (cap, U(0, 1, 0, 1)),
                                          "e": (cap, U(0, 1, 0, 1)), "w": (cap, U(0, 1, 0, 1))})
    return M.obj()


## (2026-10-29, the Developer: "the cooler metal palette, keep the graphic style"): every structural piece also as a
## "_cool" variant: the same art cooled to steel grey (tools/iso/kit_tex.py cool()), steel-grey caps, rims and frames
VARIANTS = {"": {"cap": (58, 55, 43), "rim": (45, 44, 37), "frame": (58, 55, 43)},
            "_cool": {"cap": (46, 50, 58), "rim": (34, 37, 43), "frame": (46, 50, 58)}}


def kit():
    pieces = {}
    for sfx, c in VARIANTS.items():
        # the floor slab: the tile texture on top (2 x 2 tiles), the rim's dark sides
        M = K.Mesh("floor_2x2" + sfx)
        rim = solid("rim" + sfx, c["rim"])
        K.box(M, 0, 2, -2, 0, -SLAB, 0, {"top": (tex("floor" + sfx), U(0, 1, 0, 1)), "s": (rim, U(0, 1, 0, 1)),
                                        "n": (rim, U(0, 1, 0, 1)), "e": (rim, U(0, 1, 0, 1)), "w": (rim, U(0, 1, 0, 1))})
        pieces["floor_2x2" + sfx] = M.obj()
        pieces["wall_1" + sfx] = wall("wall_1" + sfx, 1.0, "wall" + sfx, c["cap"])
        pieces["wall_window" + sfx] = wall("wall_window" + sfx, 1.0, "wall_window" + sfx, c["cap"])
        pieces["door_2" + sfx] = wall("door_2" + sfx, 2.0, "door" + sfx, c["cap"])
        # (the hangar's walls: three times the height, the same panels repeated up them)
        pieces["wall_tall" + sfx] = wall("wall_tall" + sfx, 1.0, "wall" + sfx, c["cap"], WALL_H * 3)
        M = K.Mesh("corner" + sfx)
        cap = solid("cap" + str(c["cap"][0]), c["cap"])
        K.box(M, -WALL_T, 0, 0, WALL_T, 0, WALL_H, {k: (cap, U(0, 1, 0, 1)) for k in ("s", "n", "e", "w", "top")})
        pieces["corner" + sfx] = M.obj()
        # the screen: a frame standing 0.08 m off the wall, the glass inside it (the briefing's picture in the game)
        fr = solid("screen_frame" + sfx, c["frame"])
        glass = closest(K.mat_file("mission_screen", os.path.join(ROOT, "tools", "lobby_art_src", "briefing", "screen.png"), emit=0.9))
        # (screen_6, 2026-10-27, the Developer: "make the briefing screen much bigger (most of the wall)": 6 m, nearly floor to ceiling)
        # (screen_5, 2026-10-29, the Developer: "briefing screen a bit wider and taller": 5 m, 0.55 to 2.6 m up)
        for name, z0, z1, x1 in (("screen_4", 0.85, 2.45, 4.0), ("screen_5", 0.55, 2.6, 5.0), ("screen_6", 0.5, 2.6, 6.0)):
            M = K.Mesh(name + sfx)
            for (a, b, cc, d) in ((0, x1, z0 - 0.08, z0), (0, x1, z1, z1 + 0.08), (-0.08, 0, z0 - 0.08, z1 + 0.08), (x1, x1 + 0.08, z0 - 0.08, z1 + 0.08)):
                K.box(M, a, b, -0.08, 0, cc, d, {k: (fr, U(0, 1, 0, 1)) for k in ("s", "e", "w", "top")})
            M.quad([(0, -0.06, z0), (x1, -0.06, z0), (x1, -0.06, z1), (0, -0.06, z1)], K.UV1, glass)
            pieces[name + sfx] = M.obj()
    # THE HANGAR (2026-10-29, the Developer: "make the hangar look more like a hangar rather than a normal room"): its
    # corrugated wall (8.4 m, the 3 m tile repeated up it) and concrete slab, the steel columns down its walls, the
    # crane rail along their tops; and the washroom's shower partitions
    c = VARIANTS["_cool"]
    pieces["wall_hangar_cool"] = wall("wall_hangar_cool", 1.0, "wall_hangar", c["cap"], WALL_H * 3, 3.0)
    M = K.Mesh("floor_hangar_cool")
    rim = solid("rim_cool", c["rim"])
    K.box(M, 0, 2, -2, 0, -SLAB, 0, {"top": (tex("floor_hangar"), U(0, 1, 0, 1)), "s": (rim, U(0, 1, 0, 1)),
                                    "n": (rim, U(0, 1, 0, 1)), "e": (rim, U(0, 1, 0, 1)), "w": (rim, U(0, 1, 0, 1))})
    pieces["floor_hangar_cool"] = M.obj()
    steel, dark, amber = solid("col_steel", (64, 72, 84)), solid("col_dark", (36, 40, 48)), solid("col_amber", (196, 150, 52))
    allf = lambda m: {k: (m, U(0, 1, 0, 1)) for k in ("s", "n", "e", "w", "top")}
    M = K.Mesh("column")  # an I-beam standing against the wall (its back at y 0), a hazard-amber foot
    K.box(M, -0.2, 0.2, -0.1, 0, 0, WALL_H * 3, allf(steel))
    K.box(M, -0.06, 0.06, -0.34, -0.1, 0, WALL_H * 3, allf(dark))
    K.box(M, -0.2, 0.2, -0.44, -0.34, 0, WALL_H * 3, allf(steel))
    K.box(M, -0.22, 0.22, -0.46, 0.0, 0, 0.5, allf(amber))
    pieces["column"] = M.obj()
    M = K.Mesh("rail")  # 1 m of the crane rail: a box girder on brackets, high on the wall
    K.box(M, 0, 1, -0.55, 0, 6.9, 7.3, allf(dark))
    K.box(M, 0, 1, -0.5, -0.05, 7.3, 7.38, allf(amber))
    pieces["rail"] = M.obj()
    tile = solid("divider_tile", (104, 114, 128))
    M = K.Mesh("divider")  # a shower partition: a tiled panel out from the wall, 1.3 m deep, 2.1 tall, steel-capped
    K.box(M, -0.04, 0.04, -1.3, 0, 0.12, 2.1, allf(tile))
    K.box(M, -0.05, 0.05, -1.32, 0, 2.1, 2.16, allf(steel))
    K.box(M, -0.05, 0.05, -1.32, -1.24, 0, 2.16, allf(steel))
    pieces["divider"] = M.obj()
    # the floor's decals: just over the floor (cut-outs: hard alpha)
    pieces.update(decals())
    for name, o in pieces.items():
        export(o, os.path.join(KIT, name + ".glb"))


def decals():
    out = {}
    img = bpy.data.images.load(os.path.join(TEX, "emblem.png"), check_existing=True)
    h = 2.0 * img.size[1] / img.size[0]
    m = tex("emblem", alpha=True)
    if hasattr(m, "blend_method"):
        m.blend_method = "CLIP"
    M = K.Mesh("emblem")
    M.quad([(0, -h, 0.004), (2, -h, 0.004), (2, 0, 0.004), (0, 0, 0.004)], K.UV1, m)
    out["emblem"] = M.obj()
    M = K.Mesh("floor_line")
    M.quad([(0, -0.08, 0.003), (1, -0.08, 0.003), (1, 0, 0.003), (0, 0, 0.003)], K.UV1, tex("floor_line"))
    out["floor_line"] = M.obj()
    return out


def props():
    for name, (model, fit) in PROP_LIST.items():
        o = K.import_prop(model, fit, name)
        imgs = {n.image for m in o.data.materials if m and m.use_nodes for n in m.node_tree.nodes if n.type == "TEX_IMAGE" and n.image}
        for i, img in enumerate(sorted(imgs, key=lambda x: x.name)):
            raw = os.path.join(RAW, "%s_%d.png" % (name, i))
            if RAW_MODE:
                os.makedirs(RAW, exist_ok=True)
                px = TEX_PX_PROP.get(name, TEX_PX)
                if max(img.size) > px:
                    img.scale(px, px)
                img.filepath_raw = raw
                img.file_format = "PNG"
                img.save()
                continue
            done = os.path.join(TEX, "prop_%s_%d.png" % (name, i))  # (tools/iso/kit_tex.py: cut to the kit's colours)
            if os.path.exists(done):  # (the glb's own image is packed: point its nodes at the processed file instead)
                new = bpy.data.images.load(done, check_existing=True)
                for m in o.data.materials:
                    if m and m.use_nodes:
                        for n in m.node_tree.nodes:
                            if n.type == "TEX_IMAGE" and n.image == img:
                                n.image = new
        if RAW_MODE:
            bpy.data.objects.remove(o)
            continue
        for m in o.data.materials:
            if m and m.use_nodes:
                closest(m)
        if name in GRANITE_PLINTH:
            granite_plinth(o, GRANITE_PLINTH[name])
        export(o, os.path.join(PROPS, name + ".glb"))
        bpy.data.objects.remove(o)


def archive():
    """The ready room's ARCHIVE, authored (the Developer 2026-10-29: Meshy's cabinets were "a bit melty, don't have right
    angles"): three 1.8 m steel filing cabinets side by side, their drawer fronts a flat texture, and a microfiche reader
    on top of the right one. Front to -y (the game's +z)."""
    steel, top = solid("cab_steel", (92, 98, 104)), solid("cab_top", (78, 82, 88))
    front = tex("cabinet_front")
    beige, glass = solid("fiche_beige", (176, 166, 140)), solid("fiche_glass", (30, 38, 34))
    M = K.Mesh("archive")
    W, D, H = 0.47, 0.62, 1.8
    for i in range(3):
        x0 = -1.5 * W + i * W + 0.005
        K.box(M, x0, x0 + W - 0.01, -D / 2, D / 2, 0, H, {"s": (front, U(0, 1, 0, 1)), "n": (steel, U(0, 1, 0, 1)),
              "e": (steel, U(0, 1, 0, 1)), "w": (steel, U(0, 1, 0, 1)), "top": (top, U(0, 1, 0, 1))})
    # the microfiche reader: a beige hood, its dark screen to the front
    K.box(M, 0.3, 0.68, -0.22, 0.2, H, H + 0.36, {k: (beige, U(0, 1, 0, 1)) for k in ("n", "e", "w", "top")} |
          {"s": (glass, U(0, 1, 0, 1))})
    o = M.obj()
    for m in o.data.materials:
        if m and m.use_nodes:
            closest(m)
    export(o, os.path.join(PROPS, "archive.glb"))
    bpy.data.objects.remove(o)


clear()
if RAW_MODE:
    props()
elif ONLY is not None:
    props()
else:
    kit()
    props()
    archive()
