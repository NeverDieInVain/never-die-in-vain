"""The lounge's layout v2 (2026-10-13, the Developer's hand-drawn plan): every room's rectangle in
lobby coordinates (the hub's own pixels: the old hub picture's mess table, MISSION BOARD, BRIEFING
door and ARCHIVE stay exactly where they were, so their coordinates in the scripts still hold).

Mirrored by hand in scripts/lounge_lobby.gd (LoungeLobby): change both together.

    BARRACKS spine (N-S)  =  WEST CORRIDOR  =  HALL (the main room)  =  CAPTAIN corridor
      bedrooms 1-4 west     BATHROOM door N   mission board . briefing . kitchen   HALL OF HEROES door N
      bedrooms 5-8 east     CLASSROOM door S  rec (TV)     hangar      rec (pool)  C.O. OFFICE door N (at the end)

The bath block and the classroom (the old lecture hall) are behind their doors: drawn in the same
picture below the plan (BATH_AT, CLASS_AT), reached through a door like the briefing room's.
"""

# --- the hall (hub kit: the hub's floor and wall profile) ---
HALL = (-330, 200, 1870, 1060)  # floor x0, y0, x1, y1
HALL_WALL = 55  # side wall band thickness (outside the floor)
HUB_BAND = (305, 1232)  # the hub picture's north wall pasted as it was (board, briefing, archive)
WEST_GAP = (560, 740)  # the hall's west wall: the corridor's floor rows
EAST_GAP = (560, 690)  # the hall's east wall: the captain's corridor
STAIRS_SHIFT = 260  # the hub's hangar stairs, moved down to the new south wall (hub y + this)

# --- the corridors and the barracks (quarters kit: the dorm's floor and walls) ---
WEST_CORR = (-960, 560, -385, 740)
SPINE = (-1300, 130, -1020, 1180)
SPINE_WALL = 60
CAPT_CORR = (1925, 560, 2800, 690)
CAPT_END_WALL = 60

# Doors (x or y centres)
BATH_DOOR_X = -672  # on the west corridor's north wall
CLASS_DOOR_X = -672  # on the west corridor's south wall
HEROES_DOOR_X = 2230  # on the captain's corridor's north wall
OFFICE_DOOR_X = 2690
BED_Y = [240, 440, 870, 1070]  # side doors down the spine: bedrooms 1-4 (west wall), 5-8 (east wall)

# --- rooms behind their doors, drawn below the plan ---
BATH_AT = (-1760, 1400)  # the bath block picture (docs/gpt/images/lounge-bath-block-*)
CLASS_AT = (-180, 1400)  # the lecture hall picture -> the CLASSROOM

ORIGIN = (-1780, -140)
SIZE = (2880 - ORIGIN[0], 2440 - ORIGIN[1])


def cam_regions():
    """[name, x0, y0, x1, y1]: the camera stays inside the one you're in (the rooms behind doors never
    show each other or the plan)."""
    return [
        ["main", SPINE[0] - SPINE_WALL - 60, -140, CAPT_CORR[2] + CAPT_END_WALL + 60, 1340],
        ["bath", BATH_AT[0], BATH_AT[1] - 20, BATH_AT[0] + 1536, BATH_AT[1] + 1044],
        ["classroom", CLASS_AT[0], CLASS_AT[1] - 20, CLASS_AT[0] + 1536, CLASS_AT[1] + 1044],
    ]


def zones():
    """[name, x0, y0, x1, y1] (camera limits and the chat's "where")."""
    return [
        ["barracks", SPINE[0] - SPINE_WALL - 40, -140, SPINE[2] + SPINE_WALL, 1320],
        ["corridor", WEST_CORR[0], 300, WEST_CORR[2], 900],
        ["hall", HALL[0] - HALL_WALL, -140, HALL[2] + HALL_WALL, 1330],
        ["captain", CAPT_CORR[0], 300, CAPT_CORR[2] + CAPT_END_WALL + 20, 840],
        ["bath", BATH_AT[0], BATH_AT[1], BATH_AT[0] + 1536, BATH_AT[1] + 1024],
        ["classroom", CLASS_AT[0], CLASS_AT[1], CLASS_AT[0] + 1536, CLASS_AT[1] + 1024],
    ]
