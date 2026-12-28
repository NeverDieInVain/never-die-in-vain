"""A labelled top-down schematic of the lounge layout v2 (lobby_v2_layout.py).

  python tools/lounge_props/lobby_v2_plan.py <out.png>
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, os.path.dirname(__file__))
import lobby_v2_layout as L  # noqa: E402

K = 0.25  # px per lobby px
PAD = 30


def main(out: str) -> None:
    x0, y0 = L.ORIGIN
    w, h = L.SIZE
    im = Image.new("RGB", (int(w * K) + 2 * PAD, int(h * K) + 2 * PAD + 40), (14, 20, 34))
    d = ImageDraw.Draw(im)
    try:
        f = ImageFont.truetype("C:/Windows/Fonts/bahnschrift.ttf", 13)
        fb = ImageFont.truetype("C:/Windows/Fonts/bahnschrift.ttf", 17)
    except Exception:
        f = fb = ImageFont.load_default()

    def P(x, y):
        return (PAD + (x - x0) * K, PAD + (y - y0) * K)

    def box(r, fill, outline=(150, 160, 180), label="", font=None, lc=(230, 230, 225)):
        a, b = P(r[0], r[1]), P(r[2], r[3])
        d.rectangle([a, b], fill=fill, outline=outline, width=2)
        if label:
            tb = d.multiline_textbbox((0, 0), label, font=font or f, align="center")
            d.multiline_text(((a[0] + b[0] - (tb[2] - tb[0])) / 2, (a[1] + b[1] - (tb[3] - tb[1])) / 2), label, fill=lc, font=font or f, align="center")

    floor = (70, 76, 96)
    corr = (86, 88, 100)
    hx0, hy0, hx1, hy1 = L.HALL
    # rooms behind doors (other pictures): dashed-ish dark
    box((L.BATH_AT[0] + 140, L.BATH_AT[1] + 60, L.BATH_AT[0] + 1340, L.BATH_AT[1] + 860), (40, 60, 70), label="BATHROOM\n(showers, stalls, tub)\nbehind the corridor's N door", font=fb)
    box((L.CLASS_AT[0] + 120, L.CLASS_AT[1] + 60, L.CLASS_AT[0] + 1400, L.CLASS_AT[1] + 860), (50, 52, 70), label="CLASSROOM (old lecture hall)\nbig screen, lectern, desks, 3 lore terminals\nbehind the corridor's S door", font=fb)
    # main plan
    box((hx0, hy0 - 130, hx1, hy1), floor, label="", font=fb)
    # bedrooms (behind side doors)
    for i, y in enumerate(L.BED_Y):
        box((L.SPINE[0] - L.SPINE_WALL - 300, y - 95, L.SPINE[0] - L.SPINE_WALL, y + 95), (44, 50, 64), label="BEDROOM %d" % (i + 1))
        box((L.SPINE[2] + L.SPINE_WALL, y - 95, L.SPINE[2] + L.SPINE_WALL + 300, y + 95) if i in (0, 3) else (L.SPINE[2] + L.SPINE_WALL, y - 95, L.SPINE[2] + L.SPINE_WALL + 220, y + 95), (44, 50, 64), label="%d" % (i + 5) if i in (1, 2) else "BEDROOM %d" % (i + 5))
    box(L.WEST_CORR, corr)
    box(L.SPINE, corr)
    box(L.CAPT_CORR, corr)
    # hall features
    box((560, 360, 980, 680), (110, 90, 60), label="CENTRAL\nTABLE\n(12 seats)")
    box((340, hy0 - 120, 590, hy0 + 40), (60, 90, 140), label="MISSION\nBOARD")
    box((240, hy0 - 10, 300, hy0 + 70), (70, 120, 160), label="WATCH")
    box((945, hy0 - 120, 1190, hy0 + 40), (60, 110, 130), label="ARCHIVE")
    box((716, hy0 - 190, 830, hy0), (40, 70, 140), label="BRIEFING\nROOM")
    box((1290, hy0 - 120, 1860, hy0 + 60), (120, 100, 70), label="KITCHEN (counters, fridge, coffee)")
    box((1500, 390, 1800, 500), (100, 80, 60), label="breakfast bar (3 stools)")
    box((1235, hy0 - 10, 1285, hy0 + 90), (60, 140, 80), label="PEEP")
    box((-320, hy0 - 120, 120, hy0 + 90), (90, 70, 110), label="games corner: darts, arcade")
    box((185, 545, 445, 745), (60, 70, 110), label="sofa nook\n(5 seats)")
    box((-300, 760, 290, 1050), (60, 64, 110), label="REC AREA 1\nTV + couch (4 seats)")
    box((1260, 760, 1860, 1050), (60, 90, 80), label="REC AREA 2\ncompact pool table, dance floor, jukebox")
    box((680, hy1, 855, hy1 + 200), (50, 50, 60), label="HANGAR\nstairs")
    box((L.SPINE[0], L.SPINE[1], L.SPINE[2], L.SPINE[1] + 90), (90, 80, 70), label="WARDROBE")
    # doors
    for (x, y, t) in [(L.BATH_DOOR_X, L.WEST_CORR[1] - 60, "BATHROOM door"), (L.CLASS_DOOR_X, L.WEST_CORR[3] + 60, "CLASSROOM door"),
                      (L.HEROES_DOOR_X, L.CAPT_CORR[1] - 60, "HALL OF HEROES door"), (L.OFFICE_DOOR_X, L.CAPT_CORR[1] - 60, "C.O. OFFICE")]:
        a = P(x - 50, y - 25)
        b = P(x + 50, y + 25)
        d.rectangle([a, b], fill=(200, 160, 60))
        tb = d.textbbox((0, 0), t, font=f)
        d.text(((a[0] + b[0] - (tb[2] - tb[0])) / 2, b[1] + 2 if y > L.WEST_CORR[1] and y > L.CAPT_CORR[1] else a[1] - 16), t, fill=(240, 210, 120), font=f)
    for t, r in [("BARRACKS", (L.SPINE[0], 600, L.SPINE[2], 700)), ("WEST CORRIDOR", (L.WEST_CORR[0], 620, L.WEST_CORR[2], 680)),
                 ("CAPTAIN'S CORRIDOR", (L.CAPT_CORR[0], 600, L.CAPT_CORR[2], 650)), ("THE HALL", (1000, 690, 1250, 740))]:
        a, b = P(r[0], r[1]), P(r[2], r[3])
        tb = d.textbbox((0, 0), t, font=fb)
        d.text(((a[0] + b[0] - (tb[2] - tb[0])) / 2, (a[1] + b[1] - (tb[3] - tb[1])) / 2), t, fill=(255, 255, 255), font=fb)
    d.text((PAD, im.height - 34), "NDIV lounge layout v2 (north up). Bathroom, classroom, briefing room, C.O. office, Hall of Heroes, hangar and bedrooms are behind doors.", fill=(200, 205, 215), font=f)
    im.save(out)
    print(out, im.size)


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "lounge_layout_v2_plan.png")
