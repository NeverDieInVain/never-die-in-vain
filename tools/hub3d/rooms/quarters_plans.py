"""Floorplan options for the QUARTERS corridor's architecture (tools/hub3d/plans.py). World metres, Godot axes:
X east, Y up, Z south. Today: a plain 34 x 14 m rectangle, the north wall's face at Z -3.09 with the eight bedroom doors
in a row (door centres X below, 1.6 m wide, ~4 m apart), the leaning side walls with the WASHROOM (west) and LOUNGE
(east) doors at Z ~1.7..4.0, the low south wall at Z 10.78, walls 4.68 m tall. The side walls and their doors are
kept exactly as painted in every option (never straightened)."""
MEDIA = "quarters"
DOORS = [-13.93, -10.05, -6.05, -1.94, 2.06, 6.14, 10.12, 14.23]
ZN, TOP, XW, XE, ZS = -3.09, 4.68, -16.2, 16.84, 10.78
WALL = (0.36, 0.38, 0.44)
DOOR = (0.46, 0.48, 0.52)
SILL = (0.86, 0.66, 0.22)
STEEL = (0.5, 0.56, 0.64)
WOOD = (0.55, 0.38, 0.24)
RED = (0.62, 0.24, 0.18)
PALE = (0.86, 0.84, 0.74)
GREEN = (0.32, 0.5, 0.28)
PIT = (0.5, 0.48, 0.44)
NORTH_PROPS = ["poster_04", "poster_06", "clipboard_08", "crates_n", "plant_n", "jacket"]
PILLARS = NORTH_PROPS + ["pillar %d %s" % (c, k) for c in (264, 422, 585, 748, 911, 1073, 1236) for k in ("plinth", "shaft")]


def B(name, x0, y0, z0, x1, y1, z1, col=WALL, **kw):
    return dict(name=name, box=[[x0, y0, z0], [x1, y1, z1]], col=col, **kw)


def door(n, X, Z):
    """Bedroom door n on a south-facing wall face at Z: the leaf and its yellow sill."""
    return [B("door %d" % n, X - 0.8, 0.0, Z, X + 0.8, 2.7, Z + 0.06, DOOR),
            B("sill %d" % n, X - 0.8, 0.0, Z, X + 0.8, 0.03, Z + 0.45, SILL)]


def north_bays(groups, depth):
    """The north wall rebuilt as recessed bays: groups = [[door numbers]], each bay `depth` m deep, piers between."""
    add, x = [], XW
    zb = ZN - depth
    add.append(B("north back", XW, 0, zb - 0.3, XE, TOP, zb))
    for gi, g in enumerate(groups):
        xs = [DOORS[n - 1] for n in g]
        b0, b1 = min(xs) - 1.6, max(xs) + 1.6
        add.append(B("pier %d" % gi, x, 0, zb, b0, TOP, ZN))
        for n in g:
            add += door(n, DOORS[n - 1], zb)
        x = b1
    add.append(B("pier end", x, 0, zb, XE, TOP, ZN))
    return add


def doors_on_north():
    out = []
    for n, X in enumerate(DOORS, 1):
        out += door(n, X, ZN)
    return out


# ------------------------------------------------------------------ A: paired bays + a sunken lounge pit
A_add = north_bays([[1, 2], [3, 4], [5, 6], [7, 8]], 2.6)
PZ = -0.8  # (the pit sits 0.8 m north of where it was first drawn: clear of the south wall's props)
A_add += [B("pit step N", -5.4, -0.62, 2.8 + PZ, 5.4, -0.25, 3.4 + PZ, PIT), B("pit step S", -5.4, -0.62, 7.6 + PZ, 5.4, -0.25, 8.2 + PZ, PIT),
          B("pit step W", -5.4, -0.62, 3.4 + PZ, -4.8, -0.25, 7.6 + PZ, PIT), B("pit step E", 4.8, -0.62, 3.4 + PZ, 5.4, -0.25, 7.6 + PZ, PIT),
          B("pit floor", -4.8, -0.62, 3.4 + PZ, 4.8, -0.6, 7.6 + PZ, (0.56, 0.5, 0.44)),
          B("pit sofa N", -3.8, -0.6, 3.5 + PZ, 3.8, -0.05, 4.4 + PZ, RED), B("pit sofa W", -4.7, -0.6, 4.4 + PZ, -3.8, -0.05, 7.0 + PZ, RED),
          B("pit table", -1.2, -0.6, 5.2 + PZ, 1.2, -0.2, 6.4 + PZ, WOOD),
          B("platform", 11.0, 0, 6.2, XE, 0.45, ZS, (0.5, 0.52, 0.58)), B("platform step", 10.4, 0, 6.8, 11.0, 0.22, ZS, (0.5, 0.52, 0.58))]
A = {"title": "Paired door bays + sunken lounge pit",
     "about": "The north wall broken into four 2.6 m deep bays, two doors each, with solid piers between them (each "
              "pair of rooms gets its own little vestibule with a lamp). In the middle a sunken lounge pit three steps "
              "down with a built-in red sofa and a low table; in the south-east corner a raised platform (the reading "
              "nook / tea corner). Side doors, WARDROBE and the south benches as now.",
     "remove": ["north wall"] + PILLARS, "add": A_add, "holes": [[[-5.4, -0.7, 2.8 + PZ], [5.4, 0.1, 8.2 + PZ]]],
     "labels": [["01", DOORS[0], -5.2], ["02", DOORS[1], -5.2], ["03", DOORS[2], -5.2], ["04", DOORS[3], -5.2],
                ["05", DOORS[4], -5.2], ["06", DOORS[5], -5.2], ["07", DOORS[6], -5.2], ["08", DOORS[7], -5.2],
                ["LOUNGE PIT", 0, 4.8], ["PLATFORM", 14, 8.5], ["WASHROOM >", -15, 2.8], ["< LOUNGE", 15.5, 2.8],
                ["WARDROBE", -15, 10.2], ["benches", -9.5, 10.2]],
     "prompt": "- the north wall is now four recessed bays, each holding two numbered bedroom doors (01 02 | 03 04 | 05 06 | 07 08 from left to right), separated by thick panelled piers; each bay is a small warm vestibule with an amber wall lamp between its two doors and a doormat; the bays' floors continue the grey tiles.\n- in the middle of the floor a sunken lounge pit, three shallow steps down with metal step edges, a built-in rust-red upholstered sofa along its north and west sides, a low wooden coffee table, a warm pool of light on it.\n- in the south-east corner a raised platform one step up, grey metal deck plates with a yellow-black edge stripe."}

# ------------------------------------------------------------------ B: staggered door alcoves + a locker island
B_add = []
for n, X in enumerate(DOORS, 1):
    deep = 1.9 if n % 2 else 0.9
    zb = ZN - deep
    B_add.append(B("alcove back %d" % n, X - 1.3, 0, zb - 0.3, X + 1.3, TOP, zb))
    B_add += door(n, X, zb)
xs = [XW] + [x for X in DOORS for x in (X - 1.3, X + 1.3)] + [XE]
for i in range(0, len(xs), 2):
    B_add.append(B("pier %d" % i, xs[i], 0, ZN - 2.2, xs[i + 1], TOP, ZN))
B_add += [B("lockers W", -7.0, 0, 3.6, -1.0, 2.2, 4.6, STEEL), B("lockers E", 1.0, 0, 3.6, 7.0, 2.2, 4.6, STEEL),
          B("partition", XW, 0, 6.6, -12.6, 1.4, 6.9, WALL), B("partition b", -11.0, 0, 6.6, -8.4, 1.4, 6.9, WALL),
          B("planter", 9.0, 0, 6.4, 12.2, 0.5, 8.8, (0.45, 0.42, 0.36)), B("tree", 10.0, 0.5, 7.0, 11.2, 2.4, 8.2, GREEN)]
Bopt = {"title": "Staggered door alcoves + locker island",
        "about": "Each bedroom door in its own alcove, alternately deep and shallow, so the north wall steps in and "
                 "out. A central island of lockers splits the floor into a loop, with a pass-through in its middle. "
                 "A half-height partition with a gap closes off a laundry / wardrobe corner in the south-west. A "
                 "light-well over a planter with a small tree in the south-east.",
        "remove": ["north wall"] + PILLARS, "add": B_add,
        "labels": [["%02d" % n, X, ZN - (2.3 if n % 2 else 1.3)] for n, X in enumerate(DOORS, 1)] +
                  [["LOCKERS", -4, 4.1], ["LOCKERS", 4, 4.1], ["laundry corner", -13.5, 8.8], ["light-well", 10.6, 9.4],
                   ["WASHROOM >", -15, 2.8], ["< LOUNGE", 15.5, 2.8], ["WARDROBE", -15, 10.2]],
        "prompt": "- the north wall is now a row of door alcoves stepping in and out: each numbered bedroom door (01..08 left to right) sits at the back of its own alcove, the odd ones deeper, the even ones shallower, panelled metal side walls between them, an amber lamp in each alcove.\n- in the middle a long island of tall grey-blue steel lockers in two blocks with a pass-through gap between them.\n- in the south-west a half-height panelled partition with an opening, closing off a small laundry corner.\n- in the south-east a square planter with a small leafy tree, a bright square of daylight falling on it from a light-well above."}

# ------------------------------------------------------------------ C: L-shape: a corridor wing + a common room
C_add = []
for n in (1, 2, 3, 4):
    C_add += door(n, DOORS[n - 1], ZN)
C_add += [B("north W", XW, 0, ZN - 0.3, 0.2, TOP, ZN), B("north E back", 0.2, 0, -5.6, XE, TOP, -5.3),
          B("north step", 0.2, 0, -5.3, 0.6, TOP, ZN)]
for n in (5, 6, 7, 8):
    C_add += door(n, DOORS[n - 1], -5.3)
C_add += [B("annex", -12.0, 0, 4.0, 0.2, 3.3, ZS, WALL), B("annex lip", -12.0, 3.3, 3.8, 0.2, 3.5, ZS, (0.3, 0.32, 0.37)),
          B("platform", 3.8, 0, 3.6, 11.4, 0.45, 9.2, (0.5, 0.52, 0.58)), B("platform step", 3.2, 0, 4.2, 3.8, 0.22, 8.6, (0.5, 0.52, 0.58)),
          B("sofa", 4.6, 0.45, 7.6, 10.6, 1.0, 8.6, RED), B("rug", 5.4, 0.45, 4.6, 9.8, 0.47, 7.2, (0.55, 0.3, 0.25))]
Copt = {"title": "L-shape: corridor wing + common room",
        "about": "The west half becomes a corridor wing (doors 01-04 as now) with a block of service rooms filling its "
                 "south side; the east half opens into a common room: its north wall set back 2.2 m with doors 05-08, "
                 "and a raised lounge platform with a sofa and rug. WASHROOM door and WARDROBE stay in the corridor "
                 "wing's west end; the benches move to the corridor.",
        "remove": ["north wall"] + PILLARS, "add": C_add,
        "labels": [["01", DOORS[0], -4.0], ["02", DOORS[1], -4.0], ["03", DOORS[2], -4.0], ["04", DOORS[3], -4.0],
                   ["05", DOORS[4], -6.2], ["06", DOORS[5], -6.2], ["07", DOORS[6], -6.2], ["08", DOORS[7], -6.2],
                   ["SERVICE ROOMS (block)", -6, 7.5], ["COMMON ROOM", 7.6, 1.5], ["platform", 7.6, 6.2],
                   ["WASHROOM >", -15, 2.8], ["< LOUNGE", 15.5, 2.8], ["WARDROBE", -14.6, 10.2]],
        "prompt": "- the west half is a corridor wing: doors 01..04 on its north wall as now; its south side is a solid block of service rooms seen from above (a flat dark roof with a metal rim and vents), its wall face along the corridor panelled metal.\n- the east half is a wider common room: its north wall set back further, doors 05..08 along it with amber lamps between; a raised lounge platform one step up with grey deck plates and a yellow-black edge stripe, a long rust-red sofa and a faded red rug on it, warm lamp light pooling on it."}

PLANS = {"A": A, "B": Bopt, "C": Copt}
