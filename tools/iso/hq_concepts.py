"""THE HQ PROPS, STEP 2: GPT redraws each code-built block-out as a finished prop's concept (the Developer 2026-11-30:
"you can send your code models to GPT for refinement, then to meshy or tripo"). The block-out
(docs/art/iso_style/props_hq/<prop>_block.png, tools/iso/hq_block_render.py) fixes the proportions, the right angles and
the facing; GPT adds what a box can't: bevels, panel lines, fittings, wear, the things on a desk.

  python tools/iso/hq_concepts.py <prop> [<prop> ...]   -> docs/art/iso_style/props_hq/<prop>.png (+ prompt_<prop>.txt)
  (a concept already there is left alone: delete it to redraw)

Uses tools/gpt-room/sprite.mjs (the image model through OpenRouter; the key from the environment, never printed), the
block-out and the PEEPMASTER sprite (the base's prop style) attached.
"""
import os, subprocess, sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
DIR = os.path.join(ROOT, "docs", "art", "iso_style", "props_hq")
STYLE_REF = os.path.join(ROOT, "assets", "lounge", "peepmaster.png")

# what each prop is, for the concept (the block-out shows its shape; this says what it's made of and what's on it)
WHAT = {
    "lockers": "a bank of six tall steel personnel lockers on a low plinth: grey-green painted steel doors with louvre vents top and bottom, recessed handles, card-holder name labels, a little chipped paint and scuffing",
    "forklift": "a small 1990s warehouse forklift truck: safety-yellow body with black counterweight, black rubber tyres with grey hubs, black vinyl seat, steering wheel, an overhead guard of black steel bars with a mesh roof, the twin mast and two steel forks at the front, hazard stripes on the back",
    "lsofa": "a big L-shaped 1990s lounge sofa: olive-khaki fabric, separate plump seat cushions and back cushions with piped seams, broad padded arms, short dark wooden feet",
    "toilets": "a row of three toilet cubicles: grey laminate partition panels on short steel legs, three pale green doors with chrome latches, a steel head rail across the top, a white toilet with a black seat and a cistern seen inside each open-topped stall",
    "basins": "a washroom vanity unit with three white ceramic basins on a black stone counter over grey steel cupboard doors, a chrome tap behind each basin",
    "shower": "one shower place: a white tiled partition wall panel with a steel kerb, a chrome riser pipe with a shower head arm and a mixer valve beside it",
    "bench": "a changing-room bench: three pale wooden slats on a black steel frame with four legs",
    "bin": "a round dark grey steel waste bin with a lighter rolled rim and a swing lid",
    "simpod": "a flight simulator pod: a black armoured capsule on a steel plinth, a dark glass canopy panel at the front, a yellow and black hazard band round its waist, a small control panel with coloured buttons on its side, a step up at the front, a cable trunk up its back, a grey steel roof cap",
    "hangar_machine": "a military ground power unit: an olive-drab steel housing on a dark skid, a control panel with gauges and switches and a ventilation grille on its front, a short exhaust stack on top, a black cable reel between steel flanges at one end",
    "crates": "three stacked military supply crates in olive drab and dark green with steel lids, corner brackets, rope handles and stencilled bands",
    "drums": "two 200-litre steel oil drums standing together, one safety yellow and one blue-grey, with ribbed bands and dark lids",
    "clutter_a": "a stores pile: blue-grey and olive steel cases stacked two high, a small red tool case, and a tall grey gas cylinder with a red valve cap standing in a ring base",
    "clutter_b": "a wooden pallet loaded with olive and grey steel cases stacked two high, a red tool case and a dark steel drum",
    "workbench": "a fitters' workbench: a dark steel frame with a thick scarred wooden top, a bank of steel drawers under one side, a steel back board with a shelf, a red metal tool box and a bench vice on top",
    "toolchest": "a red roller tool cabinet with five wide drawers with long chrome pulls, a grey steel top with a small black tool tray, on four black castors",
    "hangar_terminal": "a hangar computer terminal: a navy-blue steel pedestal cabinet, a boxy screen housing on top showing a teal data display, a keyboard shelf in front",
    "terminal_desk": "a control desk: a steel desk with drawer pedestals each end and a pale laminate top, three beige CRT monitors showing teal and green displays, a beige keyboard and a stack of forms",
    "pool_table": "a pool table: dark red-brown wooden body on four chunky legs, green baize bed with six pockets, a triangle of coloured balls racked at one end, a white cue ball and a cue lying on the cloth",
    "pingpong": "a table-tennis table: dark green top with white edge and centre lines on a black steel folding frame, a black net across the middle, two red paddles and a white ball on it",
    "square_table": "a square card table: dark wooden frame and legs with a green baize top, a deck of cards, four dealt hands and two stacks of chips on it",
    "chair": "a plain 1990s stacking chair: navy fabric seat and back pad on a dark steel tube frame with four legs",
    "mess_chair": "a canteen chair: navy fabric seat and back pad on a dark steel tube frame with four legs",
    "class_chair": "a school classroom chair: navy moulded seat and back on a dark steel tube frame with four legs",
    "crt_desk": "a 1990s computer desk: grey steel desk with a drawer pedestal and pale laminate top, a beige CRT monitor showing green text, a beige keyboard and mouse, a beige tower PC, print-outs and a red mug",
    "coffee_table": "a low coffee table in red-brown wood with square legs and a lower shelf, a magazine and a white mug on top",
    "bookshelf": "an open steel shelving unit: four dark upright posts and four wooden shelves loaded with rows of colourful book spines, a cardboard archive box on one shelf",
    "sideboard": "a walnut bookcase cabinet: three shelves packed with colourful book spines, a moulded red-brown top with a small mantel clock and a gold trophy on it",
    "office_desk": "a commanding officer's desk: green-grey steel pedestals with three drawers each under a polished red-brown wooden top, a brass banker's lamp with a green glass shade, a black rotary telephone, papers, a manila file and a pen stand",
    "office_console": "a military communications console: a dark steel cabinet with drawers, a sloping control panel of coloured buttons, dials and a small screen, and three wide blue data screens stacked on a steel frame above it",
    "cabinets": "two grey steel four-drawer filing cabinets side by side, each drawer with a chrome bar handle and a card label holder, slightly worn paint",
    "watch_console": "a radio watch desk: a grey steel desk with drawer pedestals, a low rack of radio sets with dials, two small monitors showing green and amber text, a keyboard and a desk microphone",
    "ops_board": "an operations board on a steel stand: an olive framed board with a green tactical map with coloured pins on the left and a dark status table with amber text and coloured lamps on the right",
    "lectern": "a briefing lectern: dark walnut with a red-brown sloping top with a raised back lip, a brass unit crest plate on its front, papers on top, a plinth base",
    "whiteboard": "a mobile whiteboard on a black steel wheeled frame: a white board with a grey frame and pen tray, tactical arrows and notes drawn in blue, red and black marker",
    "class_desk": "a two-seat school desk: a pale wooden top on a dark steel tube frame with a steel book shelf underneath",
    "class_computer": "a classroom computer station: grey steel desk with a drawer pedestal and pale laminate top, a beige CRT monitor showing amber text, a beige keyboard",
    "extinguisher": "a fire point: a red fire extinguisher with a black hose and handle standing at the foot of a dark steel backboard carrying a red and white fire sign",
    "pipes": "a wall-mounted run of three vertical industrial pipes on steel brackets: two grey pipes with bolted flange collars and one red fire main with a red hand-wheel valve",
    "gantry": "a TSF maintenance gantry: two tall dark steel lattice towers with three grated work decks each, yellow safety rails, yellow ladders, joined over the top by a bridge beam with a yellow hoist trolley",
}

PROMPT = ("Redraw the attached grey-background 3D BLOCK-OUT as a finished game prop: {what}. "
          "KEEP EXACTLY the block-out's proportions, silhouette, part layout, straight edges, right angles and viewing angle: every "
          "face that is flat and square in the block-out stays flat and square; do not round, bend, taper, lean or soften the main "
          "forms, and do not add or remove major parts. ADD what a box model lacks: small bevels on edges, panel seams, bolts, "
          "handles, hinges, labels without readable text, light wear and grime, and convincing materials. "
          "Shown alone, whole, centred, filling most of the image, on a plain pure white background, no floor, no cast shadow, no "
          "text, no logos, no letters. STYLE: a crisp 1990s anime game prop like the attached vending machine sprite: clean "
          "hard-surface forms, thin dark outlines, flat cel-shaded colours in 3-4 tones per material with hard-edged highlights, "
          "a clean pixel-art finish; matte materials; readable simple shapes suitable for image-to-3D modelling. Palette: a 1998 "
          "Japanese military base: steel greys, olive, navy, walnut, with small safety-yellow and red accents.")

for name in sys.argv[1:]:
    out = os.path.join(DIR, name + ".png")
    block = os.path.join(DIR, name + "_block.png")
    if os.path.exists(out):
        print("kept", name)
        continue
    if name not in WHAT or not os.path.exists(block):
        print("SKIP", name, "(no description or no block-out)")
        continue
    pf = os.path.join(DIR, "prompt_%s.txt" % name)
    open(pf, "w", encoding="utf8", newline="\n").write(PROMPT.format(what=WHAT[name]) + "\n")
    env = dict(os.environ)
    env.setdefault("IMAGE_MODEL", "openai/gpt-image-2.5-sunburst")
    r = subprocess.run(["node", os.path.join(ROOT, "tools", "gpt-room", "sprite.mjs"), out, "1024x1024", pf, block, STYLE_REF],
                       env=env, capture_output=True, text=True)
    print(name, "ok" if os.path.exists(out) else "FAILED", (r.stdout + r.stderr).strip()[-200:])
