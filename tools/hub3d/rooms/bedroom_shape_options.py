"""Bedroom shape variants (tools/hub3d/plans.py with HUB3D_ROOM=bedroom_1; family A: bed west, locker east - the
family B rooms (2, 4, 6, 8) get the same shapes mirrored). World metres, Godot axes. Today every bedroom is the same
6 x 3.6 m box: north wall face at Z -0.42 (3.25 m tall, the window high in it), side walls at X -3.0 / 2.93, the low
south wall with the door at Z 3.23."""
ZN, TOP, XW, XE, ZS = -0.42, 3.25, -3.0, 2.93, 3.23
WALL = (0.4, 0.42, 0.48)
WOOD = (0.55, 0.38, 0.24)
STEEL = (0.5, 0.56, 0.64)
BED = (0.42, 0.46, 0.62)
PALE = (0.82, 0.8, 0.72)
GLASS = (0.45, 0.55, 0.75)


def B(name, x0, y0, z0, x1, y1, z1, col=WALL, **kw):
    return dict(name=name, box=[[x0, y0, z0], [x1, y1, z1]], col=col, **kw)


V1 = {"title": "Bed alcove", "about": "The bed tucked into a framed alcove: a wing wall from the north wall on its east "
      "side and a low bulkhead over it, a reading light and a niche shelf inside; the rest of the room opens up.",
      "remove": [], "add": [B("alcove wing", -1.3, 0, ZN, -1.12, 2.3, 2.75), B("alcove lintel", XW, 2.0, 2.55, -1.12, 2.3, 2.75),
                            B("alcove niche", -2.9, 1.1, ZN, -2.0, 1.16, ZN + 0.25, WOOD)],
      "labels": [["bed alcove", -2.2, 1.2], ["desk", 0.6, 0.0], ["locker", 2.5, 1.5], ["door", 0, 3.2]],
      "prompt": "- the bed now sits in a snug alcove: a panelled wing wall rising beside its east side from the north wall to the foot of the bed, a low bulkhead across the top of the alcove with a small warm reading lamp, a little wooden niche shelf on the alcove's back wall."}
V2 = {"title": "L-shaped room", "about": "A service shaft / built-in closet block takes the south-east corner, so the room "
      "is an L: the desk side opens to the north-east, the bed side keeps the door; the locker becomes the closet's door.",
      "remove": ["locker", "locker_crate"], "add": [B("closet block", 1.15, 0, 1.55, XE, TOP, ZS),
                                                    B("closet door", 1.5, 0, 1.53, 2.4, 2.2, 1.55, STEEL)],
      "labels": [["closet / shaft", 2.0, 2.4], ["bed", -2.2, 1.2], ["desk", 0.6, 0.0], ["door", 0, 3.2]],
      "prompt": "- the south-east corner of the room is now a solid built-in closet block, seen from above with its flat dark top and panelled walls, a steel closet door in its north face; the room's floor wraps round it in an L."}
V3 = {"title": "Window bay", "about": "The middle of the north wall steps back into a 1 m bay with a big window and a "
      "cushioned window seat; the desk moves beside it.",
      "remove": ["desk", "desk_lamp", "chair", "shelves", "cork_board"], "cut_solids": ["north wall"],
      "holes": [[[-1.2, 0.001, ZN - 0.3], [1.2, TOP + 1, ZN + 0.05]]],
      "add": [B("bay back", -1.2, 0, ZN - 1.2, 1.2, TOP, ZN - 1.0), B("bay W", -1.4, 0, ZN - 1.2, -1.2, TOP, ZN),
              B("bay E", 1.2, 0, ZN - 1.2, 1.4, TOP, ZN), B("bay window", -1.0, 0.9, ZN - 1.02, 1.0, 2.6, ZN - 0.98, GLASS),
              B("window seat", -1.2, 0, ZN - 1.0, 1.2, 0.45, ZN - 0.4, (0.6, 0.35, 0.3)),
              B("desk", 1.42, 0, ZN, 2.02, 0.78, 0.35, WOOD), B("chair", 1.5, 0, 0.45, 1.95, 0.5, 0.95, STEEL)],
      "floors": [[-1.2, ZN - 1.0, 1.2, ZN]], "desk_at": [1.72, 1.2],
      "labels": [["window bay + seat", 0, -1.0], ["bed", -2.2, 1.2], ["desk", 2.1, 0.0], ["door", 0, 3.2]],
      "prompt": "- the middle of the north wall now steps back into a deep bay with a big night-sky window (the same purple dusk sky as the long window) and a cushioned rust-red window seat with a couple of pillows; the desk with its chair and lamp stands beside the bay against the north wall."}
V4 = {"title": "Loft bunk", "about": "A mezzanine loft over the west half: the bed up on a steel platform with a rail and a "
      "ladder, a snug den under it (the desk or a beanbag); more floor for the rest.",
      "remove": ["bed", "chest", "poster", "plant"],
      "add": [B("loft deck", XW, 1.75, ZN, -0.7, 1.9, 2.3, STEEL), B("loft rail", -0.78, 1.9, ZN, -0.7, 2.75, 2.3, STEEL),
              B("loft rail S", XW, 1.9, 2.22, -0.7, 2.75, 2.3, STEEL), B("loft post", -0.82, 0, 2.18, -0.7, 1.75, 2.3, STEEL),
              B("loft bed", -2.9, 1.9, -0.3, -1.3, 2.25, 2.0, BED), B("ladder", -0.7, 0, 1.4, -0.55, 1.9, 1.9, WOOD),
              B("den couch", -2.9, 0, 0.6, -1.9, 0.6, 2.1, (0.6, 0.35, 0.3))],
      "labels": [["loft bed above", -1.9, 0.4], ["den under", -2.3, 1.8], ["desk", 0.6, 0.0], ["door", 0, 3.2]],
      "prompt": "- the west half of the room is now a loft: a steel mezzanine deck at head height with a railing along its edges, the bed with a blanket and pillow up on it, a wooden ladder leaning against its east edge, and under it a cosy den with a low rust-red couch."}

PLANS = {"bed_alcove": V1, "l_shape": V2, "window_bay": V3, "loft": V4}
