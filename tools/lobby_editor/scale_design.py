"""Spread a layout-editor room out (bigger rooms, the SAME furniture): the Developer 2026-10-23, the 3D rooms "look so
small and tiny compared to the previous 2D stuff".

usage: python tools/lobby_editor/scale_design.py <room.json> <factor> [face_h] [door_factor]   (rewrites the file)

  - the floor, the wall lines and every door's centre scale by <factor> (door widths by door_factor, default factor);
  - furniture keeps its size: each prop moves so its centre scales; seats, E points, standing spots, the TV's view
    point and named points go with the prop they belong to (inside it, or the nearest within 120 px);
  - painted lanes (zones) and keep-clear areas wrap their props' new extent with their old margins;
  - wall decor slides along its wall; floor decor (rugs, insignia) moves with its centre; spawns and routes scale;
  - door geometry the editor derives (face, gate, trigger) is dropped: Save the room in the editor once.
"""
import json, sys


def main():
    path, f = sys.argv[1], float(sys.argv[2])
    face_h = float(sys.argv[3]) if len(sys.argv) > 3 else None
    kd = float(sys.argv[4]) if len(sys.argv) > 4 else f
    d = json.load(open(path, encoding="utf-8"))
    S = lambda v: round(v * f, 1)
    d["floor"] = [[S(r[0]), S(r[1]), S(r[2]), S(r[3])] for r in d["floor"]]
    for dr in d["doors"]:
        dr["c"], dr["line"], dr["w"] = S(dr["c"]), S(dr["line"]), round(dr["w"] * kd)
        for k in ("face", "gate", "trigger", "kind", "dir"):
            dr.pop(k, None)
        dr["_rescaled"] = True
    shift = []  # (old rect, delta)
    for p in d["props"]:
        r = p["rect"]
        cx, cy = r[0] + r[2] / 2, r[1] + r[3] / 2
        dx, dy = cx * f - cx, cy * f - cy
        old = list(r)
        p["rect"] = [round(r[0] + dx, 1), round(r[1] + dy, 1), r[2], r[3]]
        p.pop("coll", None)
        shift.append((old, (dx, dy)))

    def owner(x, y, reach=120.0):
        best, bd = None, reach
        for old, dl in shift:
            ex = max(old[0] - x, 0, x - (old[0] + old[2]))
            ey = max(old[1] - y, 0, y - (old[1] + old[3]))
            dist = (ex * ex + ey * ey) ** 0.5
            if dist < bd:
                best, bd = dl, dist
        return best

    def move_pt(pt, reach=120.0):
        dl = owner(pt[0], pt[1], reach)
        return [round(pt[0] + dl[0], 1), round(pt[1] + dl[1], 1)] if dl else [S(pt[0]), S(pt[1])]

    for s in d.get("seats", []):
        s["at"] = move_pt(s["at"], 60.0)
        s.pop("approach", None)
    for k in ("uses", "stands"):
        for u in d.get(k, []):
            u["at"] = move_pt(u["at"])
    if d.get("tv_at"):
        d["tv_at"] = move_pt(d["tv_at"], 200.0)
    for k, v in list((d.get("points") or {}).items()):
        d["points"][k] = move_pt(v, 200.0)
    for key in ("zones", "keep_clear"):
        for z in d.get(key, []):
            r = z["rect"]
            inside = [(old, dl) for old, dl in shift if old[0] >= r[0] - 5 and old[1] >= r[1] - 5 and old[0] + old[2] <= r[0] + r[2] + 5 and old[1] + old[3] <= r[1] + r[3] + 5]
            if inside:
                ox0 = min(o[0] for o, _ in inside); oy0 = min(o[1] for o, _ in inside)
                ox1 = max(o[0] + o[2] for o, _ in inside); oy1 = max(o[1] + o[3] for o, _ in inside)
                nx0 = min(o[0] + dl[0] for o, dl in inside); ny0 = min(o[1] + dl[1] for o, dl in inside)
                nx1 = max(o[0] + o[2] + dl[0] for o, dl in inside); ny1 = max(o[1] + o[3] + dl[1] for o, dl in inside)
                ml, mt, mr, mb = ox0 - r[0], oy0 - r[1], r[0] + r[2] - ox1, r[1] + r[3] - oy1
                z["rect"] = [round(nx0 - ml, 1), round(ny0 - mt, 1), round(nx1 - nx0 + ml + mr, 1), round(ny1 - ny0 + mt + mb, 1)]
            else:
                cx, cy = r[0] + r[2] / 2, r[1] + r[3] / 2
                z["rect"] = [round(cx * f - r[2] / 2, 1), round(cy * f - r[3] / 2, 1), r[2], r[3]]
    for dc in d.get("decor", []):
        r = dc["rect"]
        cx, cy = r[0] + r[2] / 2, r[1] + r[3] / 2
        if "line" in dc:
            dc["line"] = S(dc["line"])
            dc["rect"] = [round(cx * f - r[2] / 2, 1), round(r[1] * f, 1), r[2], r[3]]
        else:
            dc["rect"] = [round(cx * f - r[2] / 2, 1), round(cy * f - r[3] / 2, 1), r[2], r[3]]
    for k in ("signs", "floor_marks"):
        for sg in d.get(k, []):
            if "rect" in sg:
                r = sg["rect"]; sg["rect"] = [round((r[0] + r[2] / 2) * f - r[2] / 2, 1), S(r[1]), r[2], r[3]]
            if "at" in sg:
                sg["at"] = [S(sg["at"][0]), S(sg["at"][1])]
    d["spawns"] = [[S(p[0]), S(p[1])] for p in d.get("spawns", [])]
    d["lamps"] = [[S(p[0]), S(p[1])] for p in d.get("lamps", [])]
    d["plants"] = [[S(p[0]), S(p[1])] for p in d.get("plants", [])]
    for k, route in list((d.get("routes") or {}).items()):
        d["routes"][k] = [[S(p[0]), S(p[1])] for p in route]
    if face_h:
        d["face_h"] = face_h
    for k in ("image", "walk_poly", "art_floor", "plan_issues"):
        d.pop(k, None)
    json.dump(d, open(path, "w", encoding="utf-8", newline="\n"), indent=1)
    print("scaled", path, "x%.2f" % f, "floor", d["floor"])


if __name__ == "__main__":
    main()
