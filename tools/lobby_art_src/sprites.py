#!/usr/bin/env python3
"""The lobby build's prop sprites (H3c, 2026-10-16): each one generated ONCE by the image model with hub.png as the
style reference, checked (top-down, never isometric / 3/4, side-wall props side-on), and kept. Art drifts when it is
regenerated, so an accepted sprite is never redone: generation skips any sprite whose raw file exists.

    python tools/lobby_art_src/sprites.py gen [names...]   # generate the missing raws (parallel), never overwriting
    python tools/lobby_art_src/sprites.py cut [names...]   # raw -> sprites/<name>.png (magenta keyed out, trimmed)
    python tools/lobby_art_src/sprites.py sheet            # a contact sheet of every cut sprite (docs/media/lobby_build)

raw/ (the generator's 1024-1536 px outputs) is kept out of git; sprites/ (the cut, trimmed sprites, at most 512 px)
is committed and is what tools/lobby_art.py places. The key (OPENROUTER_API_KEY) is read by sprite.mjs, never here.
"""
import os, subprocess, sys, json
from concurrent.futures import ThreadPoolExecutor
import numpy as np
from PIL import Image, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
RAW = os.path.join(HERE, "raw")
OUT = os.path.join(HERE, "sprites")
PROMPTS = os.path.join(HERE, "prompts")
HUB = os.path.join(ROOT, "assets", "lounge", "hub.png")

STYLE = ("A single game prop sprite for a top-down 2D pixel-art game. Match the reference image's art style exactly: it is the "
         "game's own lounge, seen from directly above with the north walls' faces showing; soft-shaded detailed pixel art, a muted "
         "dark steel-blue and slate-grey palette with warm amber accents and some wood tones, crisp dark outlines, gentle warm lamp light. ")
VIEWS = {
    "top": ("VIEW: seen from STRAIGHT ABOVE (orthographic top-down, exactly like the table tops, sofas and floor tiles in the reference): "
            "we see the top surfaces, and at most a thin sliver of the side that faces the bottom of the image. NOT isometric, NOT a 3/4 "
            "angle, NO perspective, every edge axis-aligned."),
    "front": ("VIEW: it stands against the back (north) wall and is seen the way the reference shows the MISSION BOARD console, the "
              "ARCHIVE desk and the doors: its front face looks straight at the viewer and its top shows as a narrow strip above it. "
              "Straight-on and symmetric, every edge axis-aligned; NOT isometric, NOT turned to either side, no perspective."),
    "flat": ("VIEW: a flat thing on the back (north) wall, seen straight-on, face to the viewer, every edge axis-aligned, no perspective."),
    "side": ("VIEW: it stands against a SIDE wall on the LEFT and is seen from directly above, side-on: we see its top surface; the "
             "side people use (its front) faces RIGHT (east) and shows only as a narrow strip along its right edge; its bottom (south) "
             "side shows as a thin strip. NOT isometric, NOT a 3/4 angle, every edge axis-aligned, no perspective."),
}
TAIL = (" ONE object only, centred, filling about 90% of the frame. A solid flat pure magenta (#FF00FF) background everywhere "
        "around it: no floor, no wall behind it, no shadow on the background, no text unless asked for, no border, no frame.")

# name: (size, view, what it is)
SPRITES = {
    # --- the lobby
    "board_console": ("1536x1024", "front", "The MISSION BOARD console: a dark steel desk-console with a glowing blue tactical map screen in the middle, rows of small keys and amber buttons either side, cables at its feet. About 1.5 times as wide as tall."),
    "wall_map": ("1536x1024", "flat", "A very wide wall-mounted mission pinboard, about 5 times as wide as it is tall: a big paper map of a northern Japanese coastline in blue with red route lines and pins, typed mission papers, photographs and notes pinned along both sides, in a dark steel frame."),
    "recruit": ("1024x1536", "front", "A switched-off RECRUITMENT wall terminal, tall and narrow: a dark dead screen, a small keypad below it, a stencilled 'RECRUITMENT' plate on top, yellow-and-black hazard tape stuck diagonally across the front (not in service yet)."),
    "archive": ("1536x1024", "front", "The ARCHIVE workstation: a long desk against the wall with three blue-glowing computer monitors side by side showing documents, a keyboard and mouse, a short bookshelf of coloured binders at the right end, a dark office chair pushed in at the front."),
    "bench4": ("1536x1024", "top", "A long padded waiting bench for four people, about 6 times as wide as deep: dark navy upholstered seat cushions on a steel frame, a low padded backrest along its TOP (north) edge, the four seats facing DOWN (south, towards the viewer)."),
    "computer_desk": ("1024x1536", "side", "A small computer desk against the left wall: a steel desk with a beige 1980s CRT monitor whose screen faces RIGHT (east), a keyboard at the desk's right edge, a few floppy disks; about 1.4 times as long (top to bottom) as it is deep."),
    "chair": ("1024x1024", "top", "An office chair seen from directly above: round dark seat cushion, the backrest along the TOP edge, five-star base legs peeking out; the sitter would face DOWN (south)."),
    "wardrobe_front": ("1024x1536", "front", "The WARDROBE terminal: a tall slate-grey steel clothes locker, about twice as tall as wide, with a small glowing cyan screen and a coat-hanger icon on its door, a stencilled 'WARDROBE' plate at the top."),
    "tv_side": ("1024x1536", "side", "A big flat-screen TV on a low black stand against the left wall, the screen facing RIGHT (east) into the room: from above we see the TV's thin top edge, the stand's top with a couple of game consoles, and a soft blue glow spilling off its right side. About 2.7 times as long (top to bottom) as deep."),
    "low_table": ("1024x1024", "top", "A low coffee table: dark wood top with steel edges, a couple of magazines, a mug and a TV remote on it."),
    "sofa4": ("1024x1536", "top", "A long four-seat sofa seen from directly above, dark navy leather: its backrest runs along its RIGHT (east) edge and its four seat cushions open towards the LEFT (west); padded armrests at the top and bottom ends. About 3 times as long (top to bottom) as deep."),
    "card_table": ("1024x1024", "top", "A square card table: a dark wood rim around green felt, a deck box and a few trading cards (bright collectible game cards) fanned out on it, a score pad."),
    "jukebox_side": ("1024x1536", "side", "A classic 1950s-style jukebox standing against the left wall, its glowing front (record window, chrome grille, amber and red bubble lights) facing RIGHT (east): from above we see its rounded glowing top and its front only as a bright lit strip along its right edge. About 1.5 times as long (top to bottom) as deep."),
    "plant": ("1024x1024", "front", "A potted plant: a lush green fern-like palm in a square dark steel planter with a gold band, exactly like the potted plants beside the doors in the reference."),
    "lamp": ("1024x1024", "flat", "A small wall sconce lamp glowing warm amber, a short metal bracket and a rounded glass shade, like the wall lamps in the reference."),
    "door_front": ("1536x1024", "flat", "A pair of closed sliding blast doors in a steel door frame, like the QUARTERS and BRIEFING doors in the reference: two dark slate door leaves meeting in a vertical seam, small handle bars, a thin amber light strip over the top of the frame. About 1.4 times as wide as tall."),
    # --- the quarters
    "bench2": ("1024x1536", "top", "A short padded bench for two people seen from directly above: dark navy cushions on a steel frame, a low backrest along its LEFT (west) edge, the two seats facing RIGHT (east). About 3.5 times as long (top to bottom) as deep."),
    "nook_table": ("1536x1024", "top", "A low common-room table, 1.5 times as wide as deep: dark wood, a chess board mid-game, two mugs, a stack of paperback books and a deck of cards."),
    "lockers_side": ("1024x1536", "side", "A bank of grey steel lockers against the left wall, their doors facing RIGHT (east): from above we see the lockers' tops in a row and their doors only as a narrow strip with vents along the right edge, a squadron emblem sticker. About 3 times as long (top to bottom) as deep."),
    "wardrobe_side": ("1024x1536", "side", "The WARDROBE terminal as a tall steel clothes locker standing against the left wall, its door (with a small glowing cyan screen and a coat-hanger icon) facing RIGHT (east): from above we see its top and the door only as a narrow lit strip on its right edge. About 2.3 times as long (top to bottom) as deep."),
    "window_strip": ("1536x1024", "flat", "A wide window strip set in a steel wall, about 3.5 times as wide as tall: through it the night sky over a military air base, stars, two searchlight beams, dark hangar silhouettes and a violet-blue horizon."),
    # --- the showers
    "shower": ("1024x1536", "front", "A shower cubicle against the back wall: pale blue-grey tiles, a chrome shower head and two taps on the back wall, a pale blue curtain pulled open to one side on a steel rail, a floor drain in the tiled floor. About 1.9 times as tall as wide."),
    "stall": ("1024x1536", "front", "A toilet stall seen from the front: slate-grey steel partitions and a closed narrow stall door with a small round lock indicator and a coat hook, tiled wall above. About 2 times as tall as wide."),
    "basin_counter": ("1536x1024", "front", "A long washroom counter, about 4 times as wide as tall: a light grey stone top with three white basins and chrome taps, soap dispensers, a steel cabinet front below."),
    "mirror": ("1536x1024", "flat", "A long wall mirror, about 6 times as wide as tall, in a brushed steel frame, softly reflecting a dim tiled washroom."),
    "bench3": ("1536x1024", "top", "A changing-room bench for three seen from directly above, about 5 times as wide as deep: wooden slats on a steel frame, no backrest, a folded towel at one end."),
    "towel_rack": ("1024x1536", "side", "A towel rack fixed to the left wall seen from directly above: a steel rail with folded white and blue towels on it, about 4 times as long (top to bottom) as deep."),
    # --- the hangar
    "gantry": ("1024x1536", "top", "A maintenance gantry tower for a giant mech, seen from directly above: a tall narrow steel scaffold with yellow-and-black hazard stripes, a ladder, walkway gratings, cable reels and a small control box. Very tall and narrow, about 4.5 times as long (top to bottom) as wide."),
    "crates": ("1024x1536", "top", "A stack of olive-green military supply crates and ammunition boxes seen from directly above, stencilled markings on their lids, a tarp over one, about 1.7 times as long (top to bottom) as wide."),
    "workbench": ("1024x1536", "side", "A long steel workbench against the left wall with its working edge facing RIGHT: tools, a vice, a toolbox, coiled cables and spare parts on top. About 2.8 times as long (top to bottom) as deep."),
    "tool_racks": ("1024x1536", "side", "Tall tool racks and pegboards against the left wall, facing RIGHT, seen from above: spanners, power tools, gas cylinders chained beside them. About 2.8 times as long (top to bottom) as deep."),
    "apron_door": ("1536x1024", "flat", "A huge open hangar door seen from inside, about 3 times as wide as tall: a heavy steel frame with hazard stripes, and through it a night-time runway apron under a violet sky, rows of blue taxiway lights, a distant control tower."),
    "terminal_desk": ("1536x1024", "top", "A small free-standing steel console desk seen from above, about twice as wide as deep, for a computer terminal to stand on: rivets, a cable bundle trailing off the back edge, a coffee mug."),
    # --- the briefing room, the office, the hall, the bedroom
    "briefing_screen": ("1536x1024", "flat", "A huge wall-mounted briefing screen in a heavy steel frame, about 2.5 times as wide as tall, its screen dark blue on standby with a faint grid; small status lamps along the bottom of the frame."),
    "podium": ("1024x1024", "front", "A briefing lectern facing the viewer: dark steel and wood, two gooseneck microphones on top, the squadron's gold winged emblem on its front panel."),
    "flag": ("1024x1536", "front", "A standing flag on a brass pole with a round brass base: a navy banner with a white winged squadron emblem and gold fringe, hanging straight down."),
    "brief_chair": ("1024x1024", "top", "A padded briefing-room armchair seen from directly above and behind: its backrest along the BOTTOM edge (towards the viewer) and two armrests, the seat facing UP (north), dark navy upholstery on a steel frame."),
    "exec_desk": ("1536x1024", "front", "A big executive desk of dark polished wood, about 1.8 times as wide as deep: on it two flat monitors, a desk lamp, papers, a coffee mug; the squadron's gold winged emblem on its front panel."),
    "exec_chair": ("1024x1024", "top", "A high-backed black leather executive office chair seen from directly above, the backrest along the TOP edge, facing DOWN (south)."),
    "bookcase": ("1024x1536", "side", "A tall dark wood bookcase against the left wall, its shelves facing RIGHT: from above we see its top and the book spines only as a strip on its right edge. About 2.6 times as long (top to bottom) as deep."),
    "cabinets": ("1024x1536", "side", "A row of grey steel filing cabinets against the left wall, drawers facing RIGHT: from above we see their tops in a row and the drawer fronts only as a strip along the right edge. About 5 times as long (top to bottom) as deep."),
    "map_console": ("1024x1536", "side", "A command console with three tall wall screens showing blue maps and data, standing against the left wall and facing RIGHT: from above we see the console's top with keyboards and the screens' glow along its right edge. About 2.2 times as long (top to bottom) as deep."),
    "rug": ("1536x1024", "top", "A navy blue floor rug with a thin gold border and a large gold winged squadron emblem in the middle, flat on the floor, about 2 times as wide as deep."),
    "memorial_shelf": ("1536x1024", "front", "A long low memorial shelf against the wall, about 9 times as wide as tall: white lilies in small vases, rows of lit candles, a wreath with a navy ribbon in the middle."),
    "banner_navy": ("1024x1536", "flat", "A long hanging cloth banner on a brass rod: navy blue with a white winged squadron emblem and a gold fringe at its pointed bottom."),
    "banner_red": ("1024x1536", "flat", "A long hanging cloth banner on a brass rod: red and white stripes with a navy canton holding a white winged emblem, a pointed bottom."),
    "hall_bench": ("1536x1024", "top", "A long backless wooden bench seen from directly above, about 4 times as wide as deep, warm brown wood planks on dark steel legs."),
    "bed": ("1024x1536", "top", "A single military bed seen from directly above: a steel frame, a grey wool blanket folded neat, a white pillow at the TOP end. About 2.5 times as long (top to bottom) as wide."),
    "bed_desk": ("1536x1024", "front", "A small wooden writing desk against the wall with drawers, a desk lamp glowing, a notebook, and an office chair pushed in at the front."),
    "bed_locker": ("1024x1536", "side", "A tall steel personal locker standing against the left wall, its door (vents, a red squadron emblem) facing RIGHT: from above we see its top and the door as a strip on its right edge. About 2.6 times as long (top to bottom) as deep."),
    "pinboard": ("1536x1024", "flat", "A cork pinboard in a wooden frame on the wall, about 1.3 times as wide as tall, empty but for a few pins."),
    # --- the original hub's fixes (2026-10-16, tools/lobby_hub_art.py places them): the floor insignia, the bedrooms'
    # personal touches, the quarters corridor's extras, the classroom's desks
    "floor_insignia": ("1024x1024", "top", "A squadron insignia stencil for painting on a floor: a pair of spread wings with a star above a short upright sword in the middle, like the gold winged emblem on the mess table in the reference, as ONE flat solid pale-yellow shape with no shading, no outline, no texture, no text. About 1.6 times as wide as tall."),
    "poster_tsf": ("1024x1536", "flat", "A wall poster of a giant humanoid fighting mech (a Tactical Surface Fighter) in a heroic pose against a big red sun, bold limited colours, a white border, slightly faded, no readable text."),
    "poster_idol": ("1024x1536", "flat", "A wall poster of a 1980s pop idol singer in a pastel stage outfit holding a microphone, sparkles, a pink and pale blue colour scheme, a white border, a little faded and curled at one corner, no readable text."),
    "poster_recruit": ("1024x1536", "flat", "A wartime recruitment poster: a pilot in a flight helmet saluting, blocky lettering shapes in red and cream (no readable words), a white border, faded."),
    "guitar": ("1024x1536", "top", "An acoustic guitar lying flat on the floor: a warm honey-brown wood body, a dark round sound hole, the long neck with its tuning pegs at the TOP end. About 2.8 times as long (top to bottom) as wide."),
    "rag_rug": ("1536x1024", "top", "A small oval woven rag rug flat on the floor, in muted red, blue and cream stripes, about 1.6 times as wide as deep."),
    "clothes_pile": ("1024x1024", "top", "A messy pile of clothes on the floor: a crumpled olive flight jacket, a white T-shirt, grey trousers and a pair of socks."),
    "exercise_mat": ("1024x1536", "top", "A dark green exercise mat flat on the floor with a pair of iron dumbbells and a skipping rope on it, about 2.2 times as long (top to bottom) as wide."),
    "plush_toy": ("1024x1024", "top", "A small round plush toy: a chubby green frog with big round eyes, sitting."),
    "photo_shelf": ("1536x1024", "flat", "A small wall shelf with three framed family photographs, a small model of a fighting mech and a folded paper crane, about 2.2 times as wide as tall."),
    "cassette_radio": ("1536x1024", "top", "A portable 1980s cassette boombox lying on the floor: silver and black, two round speakers, a cassette deck between them, its carry handle along the TOP edge. About 2 times as wide as deep."),
    "quilt_bed": ("1024x1536", "top", "A single military bed with a patchwork quilt from home in muted reds, blues and mustard, a white pillow at the TOP end, a steel frame. About 2.5 times as long (top to bottom) as wide."),
    "water_cooler": ("1024x1536", "front", "A water cooler against the wall: a slate-grey steel cabinet with a big pale-blue water bottle upside-down on top, a stack of paper cups at its side. About 2.2 times as tall as wide."),
    "laundry_cart": ("1536x1024", "top", "A wheeled canvas laundry cart: a grey canvas bin on a steel frame, full of folded white towels and grey uniforms, about 1.5 times as wide as deep."),
    "notice_board": ("1536x1024", "flat", "A cork notice board in a steel frame on the wall, about 1.6 times as wide as tall, crowded with pinned notices: duty rosters, a small map, photographs, memos and one red alert card, coloured pins, no readable text."),
    # round 2 (the Developer: "add some decoration to walls like posters etc"): flat things on the back walls
    "wall_clock": ("1024x1024", "flat", "A round military wall clock: a black steel rim, a pale cream face with bold black hour marks and hands, a small red second hand, seen straight-on."),
    "safety_sign": ("1024x1536", "flat", "A small rectangular industrial safety sign on a wall: a yellow-and-black hazard border, a pictogram of a person under a falling crate in a warning triangle, blocky lettering shapes beneath (no readable words), slightly scuffed."),
    "duty_roster": ("1024x1536", "flat", "A duty roster clipboard board hanging on a nail: a grey metal board with a sheet of printed grid tables (rows of tiny shapes, no readable text), a few names ticked in red, a pencil on a string."),
    "crest_plaque": ("1024x1024", "flat", "A squadron crest plaque on a wall: a dark wood shield with a gold winged emblem with a star above a short upright sword, a small brass nameplate below (no readable text)."),
    "poster_propaganda": ("1024x1536", "flat", "A 1980s wartime propaganda poster: a giant humanoid mech standing guard over a city skyline at dawn, bold flat colours in navy, red and cream, blocky slogan shapes (no readable words), a white border, faded and a little torn at one corner."),
    "class_desk": ("1536x1024", "top", "A classroom desk for two students: a steel-framed desk with a wood-grain top, two open notebooks and a pencil case on it, and two small dark chairs tucked in along its BOTTOM edge (the students sit facing UP, north). About 2 times as wide as deep."),
}


def prompt_of(name):
    size, view, what = SPRITES[name]
    return STYLE + what + " " + VIEWS[view] + TAIL


def gen_one(name):
    raw = os.path.join(RAW, name + ".png")
    if os.path.exists(raw) or os.path.exists(os.path.join(OUT, name + ".png")):
        return name, "kept (exists: never regenerated)"
    os.makedirs(PROMPTS, exist_ok=True)
    pf = os.path.join(PROMPTS, name + ".txt")
    with open(pf, "w", encoding="utf-8") as f:
        f.write(prompt_of(name))
    size = SPRITES[name][0]
    r = subprocess.run(["node", os.path.join(ROOT, "tools", "gpt-room", "sprite.mjs"), raw, size, pf, HUB], capture_output=True, text=True, timeout=600)
    return name, (r.stdout.strip().splitlines() or [""])[-1] + (" ERR " + r.stderr.strip()[-300:] if r.returncode else "")


def cut_one(name):
    raw = os.path.join(RAW, name + ".png")
    if not os.path.exists(raw):
        return name, "no raw"
    im = np.array(Image.open(raw).convert("RGBA")).astype(np.float32)
    rgb = im[..., :3]
    # magenta key: how magenta a pixel is (high red and blue, low green), with a soft edge and the pink fringe despilled
    mag = np.clip(((rgb[..., 0] + rgb[..., 2]) * 0.5 - rgb[..., 1] - 60.0) / 90.0, 0, 1)
    a = 1.0 - mag
    spill = np.clip((np.minimum(rgb[..., 0], rgb[..., 2]) - rgb[..., 1]) * mag, 0, 255)
    rgb[..., 0] -= spill * 0.8
    rgb[..., 2] -= spill * 0.8
    alpha = (a * 255).astype(np.uint8)
    alpha = np.array(Image.fromarray(alpha).filter(ImageFilter.MinFilter(3)))  # (eat the anti-aliased fringe)
    out = np.dstack([np.clip(rgb, 0, 255).astype(np.uint8), alpha])
    ys, xs = np.where(alpha > 40)
    if len(xs) == 0:
        return name, "empty after keying"
    x0, x1, y0, y1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
    img = Image.fromarray(out).crop((x0, y0, x1, y1))
    s = min(1.0, 512.0 / max(img.size))
    if s < 1.0:
        img = img.resize((max(1, int(img.width * s)), max(1, int(img.height * s))), Image.LANCZOS)
    os.makedirs(OUT, exist_ok=True)
    img.save(os.path.join(OUT, name + ".png"), optimize=True)
    return name, "cut %dx%d" % img.size


def sheet():
    names = [n for n in SPRITES if os.path.exists(os.path.join(OUT, n + ".png"))]
    cols = 8
    cw, ch = 220, 240
    rows = (len(names) + cols - 1) // cols
    sh = Image.new("RGB", (cols * cw, rows * ch), (40, 44, 56))
    from PIL import ImageDraw
    d = ImageDraw.Draw(sh)
    for i, n in enumerate(names):
        im = Image.open(os.path.join(OUT, n + ".png")).convert("RGBA")
        s = min(200 / im.width, 200 / im.height)
        im = im.resize((max(1, int(im.width * s)), max(1, int(im.height * s))), Image.LANCZOS)
        x, y = (i % cols) * cw + 10, (i // cols) * ch + 10
        sh.paste(im, (x + (200 - im.width) // 2, y + (200 - im.height) // 2), im)
        d.text((x, y + 205), n, fill=(230, 230, 230))
    os.makedirs(os.path.join(ROOT, "docs", "media", "lobby_build"), exist_ok=True)
    p = os.path.join(ROOT, "docs", "media", "lobby_build", "sprites_sheet.png")
    sh.save(p, optimize=True)
    print("wrote", p, len(names), "sprites")


def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else "cut"
    names = sys.argv[2:] or list(SPRITES)
    if cmd == "gen":
        os.makedirs(RAW, exist_ok=True)
        with ThreadPoolExecutor(6) as ex:
            for name, res in ex.map(gen_one, names):
                print("%-16s %s" % (name, res), flush=True)
    elif cmd == "cut":
        for n in names:
            print("%-16s %s" % cut_one(n))
    elif cmd == "sheet":
        sheet()


if __name__ == "__main__":
    main()
