"""GPT BODY MEASURE (the Developer 2026-10-28): the chibi's 3D body rebuilt to the proportions of a body
turnaround drawn by GPT Image 2.5 Sunburst (docs/art/pilots/gpt_heads/template_body.png: FRONT / SIDE / BACK,
the top-of-hair, chin and floor guides). Measures the drawing and writes the body definition Chibi._body_def's
keys expect (metres, feet at 0): joint heights and lengths, the torso + pelvis loft sections (width from the
front view, depth and centre from the side view) and the limb girth factors. The 3D body keeps its build code,
skeleton and animations; only these numbers change. The scale comes from the head: the pilot's pixel head's
crown-to-chin (HEAD_M) = the drawing's.

  python tools/pixel_heads/gpt_body_measure.py <turnaround.png> <out.json> [--overlay shots/x.png]
"""
import json
import sys

from PIL import Image, ImageDraw

BG = (74, 80, 91)
HEAD_M = 0.25  # the GPT 64 head: crown (hair top) to chin, metres (its cell: crown row 24, chin ~row 60, 144 px/m)


def is_fig(c):
    r, g, b = c
    if abs(r - BG[0]) + abs(g - BG[1]) + abs(b - BG[2]) < 26:
        return False
    if abs(r - 110) + abs(g - 118) + abs(b - 130) < 30 or abs(r - 95) + abs(g - 102) + abs(b - 115) < 24:
        return False  # the guides
    if abs(r - 60) + abs(g - 170) + abs(b - 220) < 60:
        return False
    if r > 180 and g < 80 and b < 80:  # (the red floor line; the red piping sits inside the figure, kept by fill below)
        return None
    return True


def runs(px, y, x0, x1):
    out, start = [], None
    for x in range(x0, x1):
        f = px[x, y]
        if f and start is None:
            start = x
        elif not f and start is not None:
            out.append((start, x - 1))
            start = None
    if start is not None:
        out.append((start, x1 - 1))
    return [r for r in out if r[1] - r[0] >= 2]


def main():
    src, out = sys.argv[1], sys.argv[2]
    im = Image.open(src).convert("RGB")
    W, H = im.size
    pw = W // 3
    raw = im.load()
    fig = Image.new("1", im.size)
    fp = fig.load()
    for y in range(H):
        for x in range(W):
            v = is_fig(raw[x, y])
            fp[x, y] = 1 if v else 0
    # red pixels: figure if they have figure on both sides within a few px (piping), else the floor line
    for y in range(H):
        for x in range(1, W - 1):
            if is_fig(raw[x, y]) is None and (any(fp[x - k, y] for k in range(1, 14) if x - k >= 0) and any(fp[x + k, y] for k in range(1, 14) if x + k < W)):
                fp[x, y] = 1
    cxf, cxs = pw // 2, pw + pw // 2

    def rows_with(x0, x1):
        return [y for y in range(H) if runs(fp, y, x0, x1)]
    fr = rows_with(0, pw)
    top_px = next(y for y in fr if any(b - a > 30 for a, b in runs(fp, y, 0, pw)))  # the hair top (not the cowlick)
    floor_px = max(fr)
    # the chin: in the side view, the lowest row of the face before the neck (the silhouette narrows to the neck)
    sr = rows_with(pw, 2 * pw)
    def wid(y, x0, x1):
        r = runs(fp, y, x0, x1)
        return (r[0][0], r[-1][1]) if r else None
    # the neck: the narrowest front run between the head and the shoulders
    best, neck_px = 1e9, top_px
    for y in range(top_px + 60, top_px + 220):
        r = [q for q in runs(fp, y, 0, pw) if q[0] <= cxf <= q[1]]
        if r and r[0][1] - r[0][0] < best:
            best, neck_px = r[0][1] - r[0][0], y
    chin_px = neck_px - 8
    k = HEAD_M / (chin_px - top_px)
    m = lambda y: (floor_px - y) * k

    def front_runs(y):
        return runs(fp, y, 0, pw)

    def torso_run(y):
        r = [q for q in front_runs(y) if q[0] <= cxf <= q[1]]
        return r[0] if r else None
    # the armpit: the first row under the shoulders with a gap between the arm and the torso (3 runs)
    # (held for 15 rows: the shoulder caps' tops make short-lived separate runs)
    armpit = next(y for y in range(neck_px + 20, floor_px) if all(len(front_runs(y + i)) >= 3 for i in range(15)))
    # hand-read rows win (--rows name=y,...: read off the --overlay when a landmark is misdetected)
    over = {}
    if "--rows" in sys.argv:
        for kv in sys.argv[sys.argv.index("--rows") + 1].split(","):
            a, b = kv.split("=")
            over[a] = int(b)
    armpit = over.get("armpit", armpit)
    # the crotch: the first row under the waist where the centre line is background (two legs)
    crotch = next(y for y in range(armpit + 60, floor_px) if not fp[cxf, y] and not fp[cxf - 1, y] and not fp[cxf + 1, y])
    # arms (screen-left arm in the front view): from the armpit down while the run is outside the torso
    arm_c, arm_w = [], []
    for y in range(armpit + 4, crotch + 40):
        rs = front_runs(y)
        if len(rs) >= 3 and rs[0][1] < cxf - 30:
            arm_c.append((rs[0][0] + rs[0][1]) / 2.0)
            arm_w.append(rs[0][1] - rs[0][0])
    # the cuff (wrist): the grey band on the arm: grey pixels (r~g~b > 150) in the outer run
    def grey_on_arm(y):
        rs = front_runs(y)
        if len(rs) < 3:
            return False
        a, b = rs[0]
        return sum(1 for x in range(a, b + 1) if min(raw[x, y]) > 150 and max(raw[x, y]) - min(raw[x, y]) < 30) > (b - a) * 0.5
    cuff = [y for y in range(armpit + 100, crotch + 60) if grey_on_arm(y)]
    wrist = cuff[0] if cuff else armpit + int((crotch - armpit) * 0.9)
    hand_end = max(y for y in range(wrist, crotch + 200) if front_runs(y) and front_runs(y)[0][1] < cxf - 100)
    sh_px = neck_px + int((armpit - neck_px) * 0.45)  # the shoulder joint, inside the shoulder cap
    sh_px = over.get("shoulder", sh_px)
    # the elbow: the grey elbow band on the arm between the armpit and the wrist (else ~52 % of the arm)
    eb = [y for y in range(armpit + 20, wrist - 40) if grey_on_arm(y) or (front_runs(y) and len(front_runs(y)) >= 3
          and sum(1 for x in range(front_runs(y)[0][0], front_runs(y)[0][1] + 1) if 85 < min(raw[x, y]) < 140) > 0.5 * (front_runs(y)[0][1] - front_runs(y)[0][0]))]
    elbow = (eb[0] + eb[-1]) // 2 if eb else sh_px + int((wrist - sh_px) * 0.52)
    # legs
    legs = runs(fp, crotch + 12, 0, pw)
    legs = [q for q in legs if q[0] > cxf - 120 and q[1] < cxf + 120 and q[1] - q[0] > 20]
    leg_x = abs(((legs[0][0] + legs[0][1]) / 2.0) - cxf) * k if legs else 0.07
    thigh_w = (legs[0][1] - legs[0][0]) * k if legs else 0.12
    hip_y = m(crotch) + 0.05
    knee_h = (hip_y - 0.02) * 0.53   # the knee at ~53 % of the hip joint's height (anatomy; the drawing has no mark)
    thigh = hip_y - 0.02 - knee_h
    shin = knee_h
    sh_y = m(sh_px) - hip_y
    # torso + pelvis sections: width from the front, depth + centre from the side (the side faces screen LEFT = -Z)
    def side_run(y):
        rs = runs(fp, y, pw, 2 * pw)
        if not rs:
            return None
        return rs[0][0], rs[-1][1]
    def section(y):
        tr = torso_run(y)
        sr_ = side_run(y)
        w = (tr[1] - tr[0]) * k if tr else 0.1
        if y < armpit:  # (above the armpit the front run includes the arms: take the armpit's width)
            t2 = torso_run(armpit + 18)
            w = (t2[1] - t2[0]) * k if t2 else w
        d = (sr_[1] - sr_[0]) * k if sr_ else 0.1
        zc = ((sr_[0] + sr_[1]) / 2.0 - cxs) * k if sr_ else 0.0
        return [round(m(y) - hip_y, 4), round(w, 4), round(d, 4), round(zc, 4)]
    top_y_px = neck_px + 6  # the torso's top: the collar's base
    n = 9
    torso = [section(int(crotch - (crotch - top_y_px) * (0.18 + 0.82 * i / (n - 1)))) for i in range(n)]
    torso = sorted(torso, key=lambda s: s[0])
    torso[0][0] = max(torso[0][0], 0.03)
    # above the armpit the front view can't separate the arms: widen to the shoulders, then in to the collar
    ap, shd = m(armpit) - hip_y, m(sh_px) - hip_y
    wa = torso_run(armpit + 18)
    wa = (wa[1] - wa[0]) * k if wa else 0.2
    sh_w = abs((arm_c[0] if arm_c else cxf - 60) - cxf) * k * 2 * 0.98  # (to the arm sockets: narrower left the arms hanging off)
    for sec in torso:
        if sec[0] > ap:
            t = min((sec[0] - ap) / max(shd - ap, 1e-3), 1.0)
            sec[1] = round(wa + (sh_w - wa) * t, 4)
    torso[-1][1] = round(sh_w * 0.62, 4)  # the collar's base
    pelvis = [section(int(crotch - 0.02 / k)), section(int(crotch - 0.06 / k)), section(int(crotch - (crotch - top_y_px) * 0.16))]
    pelvis = sorted(pelvis, key=lambda s: s[0])
    pelvis[0][0], pelvis[1][0], pelvis[2][0] = -0.05, -0.012, 0.035
    upper_w = sorted(arm_w[: max(len(arm_w) // 3, 1)])[len(arm_w[: max(len(arm_w) // 3, 1)]) // 2] * k
    # limb sections [local y, width, depth, z]: the screen-left leg / arm in the front view (width), the side
    # view (depth, centre); local y from the limb's own joint (hip joint, knee, shoulder, elbow), down = negative
    def leg_run(y):
        rs = [q for q in runs(fp, y, 0, pw) if q[1] < cxf + 4 and q[0] > cxf - 140 and q[1] - q[0] > 6]
        return rs[-1] if rs else None
    def limb_secs(y0, y1, joint_m, run_fn, n, side_depth=True):
        out = []
        for i in range(n):
            y = int(y0 + (y1 - y0) * i / (n - 1))
            r = run_fn(y)
            if not r:
                continue
            w = (r[1] - r[0]) * k
            d, zc = w * 1.05, 0.0
            if side_depth:
                sr_ = side_run(y)
                if sr_:
                    d, zc = (sr_[1] - sr_[0]) * k, ((sr_[0] + sr_[1]) / 2.0 - cxs) * k
            out.append([round(m(y) - joint_m, 4), round(w, 4), round(min(d, w * 1.4), 4), round(zc, 4)])
        # drop misreads (piping, bands and outlines can split a run): far off the median width
        med = sorted(q[1] for q in out)[len(out) // 2] if out else 0.05
        out = [q for q in out if 0.6 * med < q[1] < 1.6 * med]
        return sorted(out, key=lambda q: q[0])
    hipj = hip_y - 0.02
    knee_w = hipj - thigh
    knee_px = int(floor_px - knee_w / k)
    boot_top = next((y for y in range(knee_px + 40, floor_px) if leg_run(y) and
                     sum(1 for x in range(leg_run(y)[0], leg_run(y)[1] + 1) if min(raw[x, y]) > 150) > 3), floor_px - int(0.12 / k))
    thigh_secs = limb_secs(crotch + 4, knee_px + int(0.01 / k), hipj, leg_run, 10)
    shin_secs = limb_secs(knee_px - int(0.02 / k), boot_top - 2, knee_w, leg_run, 10)
    def arm_run(y):
        rs = front_runs(y)
        return rs[0] if len(rs) >= 3 and rs[0][1] < cxf - 30 else None
    shj = m(sh_px)
    elbow_m = shj - (m(sh_px) - m(elbow))
    upper_secs = limb_secs(armpit + 6, elbow - 4, shj, arm_run, 6, False)
    if upper_secs:  # (under the cap: the arm carries its armpit width up to the joint)
        upper_secs.append([0.02, upper_secs[-1][1], upper_secs[-1][2], 0.0])
    fore_secs = limb_secs(elbow + 4, wrist - 2, elbow_m, arm_run, 8, False)
    body = {
        "thigh_secs": thigh_secs, "shin_secs": shin_secs, "upper_secs": upper_secs, "fore_secs": fore_secs,
        "hip_y": round(hip_y, 4), "leg_x": round(leg_x, 4), "thigh": round(thigh, 4), "shin": round(shin, 4),
        "head_s": 0.72, "sh_x": round(abs(arm_c[0] - cxf) * k * 0.92, 4) if arm_c else 0.12,
        "sh_y": round(sh_y, 4), "head_y": round(m(chin_px) - 0.015 - hip_y, 4), "arm_w": round(upper_w / 0.064, 3),
        "upper": round((m(sh_px) - m(elbow)), 4), "fore": round(m(elbow) - m(wrist), 4),
        "leg_w": round(thigh_w / 0.108, 3), "k": 0.8 * round(upper_w / 0.064, 3),
        "pelvis": pelvis, "torso": torso,
        "plate": [[torso[2][0], 0.05], [torso[4][0], 0.07], [torso[6][0], 0.06]],
        "_measured": {"px_per_m": round(1 / k, 1), "height_m": round(m(top_px), 3), "heads": round((floor_px - top_px) / (chin_px - top_px), 2),
                      "rows": {"top": top_px, "chin": chin_px, "neck": neck_px, "shoulder": sh_px, "armpit": armpit, "elbow": elbow,
                               "wrist": wrist, "hand_end": hand_end, "crotch": crotch, "floor": floor_px}},
    }
    with open(out, "w") as f:
        json.dump(body, f, indent=1)
    print(json.dumps({k2: v for k2, v in body.items() if k2 not in ("torso", "pelvis") and not k2.endswith("_secs")}, indent=1))
    if "--overlay" in sys.argv:
        ov = im.copy()
        dr = ImageDraw.Draw(ov)
        for name, y in body["_measured"]["rows"].items():
            dr.line([(0, y), (W, y)], fill=(255, 255, 0))
            dr.text((4, y - 12), name, fill=(255, 255, 0))
        ov.save(sys.argv[sys.argv.index("--overlay") + 1])


if __name__ == "__main__":
    main()
