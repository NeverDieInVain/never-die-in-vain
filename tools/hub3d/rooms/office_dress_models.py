"""The C.O.'s office's redone prop (tools/hub3d/rooms/office_dress.json): the low bookcase along the west wall, to the
new standard (the painted one was mushy and flattened against the wall). Metres x the config's "scale"; round its
origin on the floor, facing south (-Y) before its "rot"."""
from dresslib import box, cyl, plane

WOOD = (0.42, 0.26, 0.14)
WOOD_D = (0.3, 0.18, 0.1)
BRASS = (0.75, 0.6, 0.3)


def bookcase(p):
    """A low wooden bookcase: three shelves of books (spines in navy, oxblood, olive, cream), a row of box files, a
    framed photograph and a brass desk clock on its top, a model aircraft."""
    L, D, H = 1.75, 0.55, 0.8
    parts = [box(L, D, 0.05, (0, 0, 0), WOOD_D), box(L, D, 0.04, (0, 0, H - 0.04), WOOD, bevel=0.01),
             box(0.04, D, H, (-L / 2, 0, 0), WOOD), box(0.04, D, H, (L / 2, 0, 0), WOOD),
             box(L, 0.03, H, (0, D / 2 - 0.015, 0), WOOD_D),
             box(L, D - 0.04, 0.03, (0, 0, H / 2 - 0.02), WOOD)]
    cols = [(0.16, 0.2, 0.34), (0.5, 0.14, 0.12), (0.3, 0.34, 0.2), (0.85, 0.8, 0.66), (0.2, 0.25, 0.3), (0.55, 0.4, 0.2)]
    x = -L / 2 + 0.06
    k = 0
    while x < L / 2 - 0.1:
        w = 0.04 + 0.02 * ((k * 7) % 3)
        h = 0.26 + 0.04 * ((k * 5) % 3)
        parts.append(box(w, D - 0.12, h, (x + w / 2, -0.02, 0.05), cols[k % len(cols)]))
        parts.append(box(w, D - 0.12, h - 0.04, (x + w / 2, -0.02, H / 2 + 0.01), cols[(k + 3) % len(cols)]))
        x += w + 0.005
        k += 1
    # (the camera looks down along the wall, so the shelves' fronts are edge-on: the books that read are on its top,
    #  standing in two rows between brass bookends, with a few lying in stacks)
    x = -L / 2 + 0.12
    k = 0
    while x < -0.05:
        w = 0.035 + 0.015 * ((k * 7) % 3)
        h = 0.2 + 0.03 * ((k * 5) % 3)
        parts.append(box(w, 0.2, h, (x + w / 2, -0.1, H), cols[(k + 1) % len(cols)]))
        x += w + 0.004
        k += 1
    parts += [box(0.02, 0.2, 0.22, (-L / 2 + 0.1, -0.1, H), BRASS), box(0.02, 0.2, 0.22, (x + 0.01, -0.1, H), BRASS)]
    for j, c in enumerate([(0.5, 0.14, 0.12), (0.85, 0.8, 0.66), (0.16, 0.2, 0.34)]):
        parts.append(box(0.3 - 0.03 * j, 0.22 - 0.02 * j, 0.05, (0.38, 0.12, H + 0.05 * j), c, rz=(-1) ** j * 6))
    parts += [box(0.22, 0.04, 0.28, (-0.6, 0.05, H), WOOD_D, rx=-12), plane(0.16, 0.2, (-0.6, 0.02, H + 0.04), (0.7, 0.68, 0.6), rx=78),
              cyl(0.07, 0.14, (0.1, 0.0, H), BRASS, n=16), cyl(0.055, 0.01, (0.1, -0.07, H + 0.07), (0.9, 0.88, 0.8), rx=90),
              box(0.36, 0.08, 0.05, (0.6, 0.0, H + 0.08), (0.5, 0.52, 0.5)), box(0.08, 0.3, 0.02, (0.6, 0.0, H + 0.1), (0.5, 0.52, 0.5)),
              cyl(0.01, 0.08, (0.6, 0.0, H), (0.2, 0.2, 0.2))]
    return parts


MODELS = {"bookcase": bookcase}
