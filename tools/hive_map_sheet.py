"""The Hive map's annotated top-down plan (docs/maps/hive_plan.md): the baked hillshade (tools/gen_hive.gd --preview)
with the gates, the monument and crater, the quarries, the old river beds, the buttes, the wreck lines, the starts,
the provisional Laser-class sites, the plan's three approach routes and the assault's ground (stage (a): the staging
areas, batteries, firebases, the army's lines, the perimeter ring, the gates to seal; stage (b): the entry gate) drawn
over it, a km grid and a scale bar.

  godot --headless --path . -s tools/gen_hive.gd -- --preview=<dir>/top.png
  python tools/hive_map_sheet.py <dir>/top.png <out.png>
"""
import json
import math
import os
import sys

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
Z = json.load(open(os.path.join(ROOT, "data", "zones", "hive.json"), encoding="utf8"))
HV = Z["hive"]
S = 1600  # output size
HALF = 16000.0
FONT = "C:/Windows/Fonts/segoeui.ttf"
FONTB = "C:/Windows/Fonts/segoeuib.ttf"

# The plan's approach routes (docs/maps/hive_plan.md "Approach routes"): world x, z.
ROUTES = {
    "A  the south river bed": ([(-15500, 2600), (-11000, 4600), (-6000, 5200), (-4997, 3499)], (90, 200, 255)),
    "B  the wreck line": ([(0, 14600), (600, 11000), (2407, 8983), (-903, 5121)], (255, 210, 80)),
    "C  the quarry steps": ([(14500, 9000), (12600, 10300), (7200, 6600), (5075, 2367)], (150, 255, 140)),
}


def P(x, z):
    return ((x + HALF) / (2 * HALF) * S, (z + HALF) / (2 * HALF) * S)


def main():
    src, out = sys.argv[1], sys.argv[2]
    im = Image.open(src).convert("RGB").resize((S, S), Image.LANCZOS)
    d = ImageDraw.Draw(im, "RGBA")
    f = ImageFont.truetype(FONT, 17)
    fs = ImageFont.truetype(FONT, 14)
    fb = ImageFont.truetype(FONTB, 22)
    ft = ImageFont.truetype(FONTB, 30)
    # km grid labels
    for k in range(-16, 17, 4):
        x, _ = P(k * 1000, 0)
        d.text((x + 3, 3), "%+d km" % k if k else "0", font=fs, fill=(220, 230, 240))
        _, y = P(0, k * 1000)
        d.text((3, y + 2), "%+d km" % k if k else "0", font=fs, fill=(220, 230, 240))
    cx, cz = HV["c"]
    # the stab's reach (Phase 4: ~10 km) and the apron
    for r, col, lab in [(10000, (255, 120, 90, 150), "the stab's reach, ~10 km (Phase 4, Integral Works)"),
                        (HV["crater"]["apron_r"], (255, 255, 255, 90), None), (HV["crater"]["rim_r"], (255, 255, 255, 200), None)]:
        a, b = P(cx - r, cz - r), P(cx + r, cz + r)
        d.ellipse([a, b], outline=col, width=2)
        if lab:
            d.text((P(cx, cz - r)[0] + 8, P(cx, cz - r)[1] + 4), lab, font=f, fill=col[:3])
    # river beds
    for key in ["riverbed", "riverbed2"]:
        rb = HV[key]
        d.line([P(*q) for q in rb["pts"]], fill=(120, 170, 220, 110), width=7)
        q = rb["pts"][1]
        d.text((P(*q)[0] + 6, P(*q)[1] - 24), rb["name"], font=f, fill=(170, 210, 250))
    # quarries
    for q in HV["quarries"]:
        x, y = P(*q["c"])
        d.text((x - 22, y - 9), "pit", font=fs, fill=(255, 235, 200))
    # buttes
    for b in HV["buttes"]:
        x, y = P(*b["c"])
        d.text((x - 40, y - 10), "butte +%d m" % b["h"], font=fs, fill=(255, 245, 220))
    # wreck lines
    for wf in HV["wrecks"]["fields"]:
        if "a" in wf:
            d.line([P(*wf["a"]), P(*wf["b"])], fill=(40, 40, 40, 200), width=int(max(3, wf["w"] / 32000 * S)))
            mx = ((wf["a"][0] + wf["b"][0]) / 2, (wf["a"][1] + wf["b"][1]) / 2)
            d.text((P(*mx)[0] - 120, P(*mx)[1] + 10), "wrecks: " + wf["name"], font=fs, fill=(30, 30, 30))
        else:
            x, y = P(*wf["c"])
            rr = wf["r"] / 32000 * S
            d.ellipse([x - rr, y - rr, x + rr, y + rr], fill=(40, 40, 40, 90))
    # routes
    for name, (pts, col) in ROUTES.items():
        q = [P(*p) for p in pts]
        d.line(q, fill=col + (230,), width=4)
        for i in range(len(q) - 1):
            ax, ay = q[i]
            bx, by = q[i + 1]
            ang = math.atan2(by - ay, bx - ax)
            mx, my = (ax + bx) / 2, (ay + by) / 2
            d.polygon([(mx + 12 * math.cos(ang), my + 12 * math.sin(ang)), (mx + 9 * math.cos(ang + 2.4), my + 9 * math.sin(ang + 2.4)),
                       (mx + 9 * math.cos(ang - 2.4), my + 9 * math.sin(ang - 2.4))], fill=col)
        d.text((min(q[0][0] + 8, S - 300), q[0][1] - 30), name, font=fb, fill=col)
    # gates
    pts = json.load(open(os.path.join(ROOT, "data", "zones", "hive_points.json"), encoding="utf8"))["waypoints"]
    for g in HV["gates"]:
        x, y = P(*g["c"])
        rr = max(6, g["r"] / 32000 * S * 1.8)
        d.ellipse([x - rr, y - rr, x + rr, y + rr], fill=(0, 0, 0), outline=(255, 90, 40), width=3)
        dist = pts["gate_" + g["id"]]["dist"] / 1000.0
        d.text((x + rr + 4, y - 10), "%s  %.1f km" % (g["id"].upper(), dist), font=f, fill=(255, 140, 90))
    # laser sites
    for k, w in Z["waypoints"].items():
        if w.get("role") == "laser":
            x, y = P(w["x"], w["z"])
            d.polygon([(x, y - 9), (x + 8, y + 6), (x - 8, y + 6)], outline=(255, 60, 60), fill=(255, 60, 60, 120))
        if w.get("role") in ("start", "extract"):
            x, y = P(w["x"], w["z"])
            d.rectangle([x - 7, y - 7, x + 7, y + 7], fill=(60, 220, 255))
            d.text((x + 10, y - 10), k, font=f, fill=(60, 220, 255))
    # the assault (stage (a): staging, batteries, firebases, lines, the ring, the gates to seal; stage (b): the entry)
    ops = HV.get("ops", {})
    for s in ops.get("staging", []) + ops.get("artillery", []):
        (x0, y0), (x1, y1) = P(s["c"][0] - s["half"][0], s["c"][1] - s["half"][1]), P(s["c"][0] + s["half"][0], s["c"][1] + s["half"][1])
        stg = s["id"].startswith("stage")
        d.rectangle([x0, y0, x1, y1], outline=(80, 200, 255) if stg else (120, 255, 200), width=3, fill=(80, 200, 255, 50) if stg else (120, 255, 200, 60))
        d.text((x1 + 4, y0 - 4), ("STAGING " + s.get("edge", "").upper()) if stg else "battery", font=f if stg else fs, fill=(140, 220, 255) if stg else (150, 255, 210))
    for fb_ in ops.get("firebases", []):
        x, y = P(*fb_["c"])
        rr = max(5, fb_["r"] / 32000 * S)
        d.ellipse([x - rr, y - rr, x + rr, y + rr], outline=(120, 255, 200), width=3)
        d.text((x + rr + 3, y - 8), "FB", font=fs, fill=(150, 255, 210))
    for ln in ops.get("lines", []):
        d.line([P(*q) for q in ln["pts"]], fill=(120, 255, 200, 220), width=3)
    rg = ops.get("ring")
    if rg:
        r = rg["r"]
        a, b = P(cx - r, cz - r), P(cx + r, cz + r)
        d.arc([a, b], 0, 180, fill=(255, 230, 90), width=4)
        d.text((P(cx + r * 0.72, cz + r * 0.72)[0] + 8, P(cx + r * 0.72, cz + r * 0.72)[1]), "THE RING (stage a), 6.3 km", font=fb, fill=(255, 230, 90))
    for gid in ops.get("seal", []):
        g = [q for q in HV["gates"] if q["id"] == gid][0]
        x, y = P(*g["c"])
        d.text((x - 14, y + 12), "SEAL", font=fs, fill=(255, 230, 90))
    if ops.get("entry"):
        g = [q for q in HV["gates"] if q["id"] == ops["entry"]][0]
        x, y = P(*g["c"])
        d.ellipse([x - 16, y - 16, x + 16, y + 16], outline=(255, 255, 255), width=3)
        d.text((x - 150, y - 34), "ENTRY (stage b)", font=fb, fill=(255, 255, 255))
    # the monument
    x, y = P(cx, cz)
    d.text((x + 24, y - 30), "THE MONUMENT  %d m" % HV["monument"]["h"], font=fb, fill=(255, 255, 255))
    # scale bar + title + legend
    a, _ = P(-15000, 0)
    b, _ = P(-10000, 0)
    d.rectangle([a, S - 40, b, S - 32], fill=(255, 255, 255))
    d.text((a, S - 30), "5 km", font=f, fill=(255, 255, 255))
    d.rectangle([0, 0, S, 44], fill=(0, 0, 0, 150))
    d.text((12, 4), "THE HIVE, SURFACE: THE ASSAULT  -  PREVIEW BUILD (north up, x east, z south)", font=ft, fill=(255, 255, 255))
    leg = ["black/orange: gates (surface mouths of the drifts)", "red triangles: provisional Laser-class sites",
           "white rings: crater rim 1.75 km, apron 4.8 km", "dark bands: wreck lines of failed offensives", "arrows: approach routes A / B / C (the plan)",
           "blue: staging (south: land spearhead; west: landing)", "green: batteries, firebases, the army's lines",
           "yellow: the ring to take and hold, the gates to seal"]
    for i, t in enumerate(leg):
        d.text((S - 470, S - 222 + i * 24), t, font=fs, fill=(255, 255, 255))
    im.save(out)
    print("wrote", out)


main()
