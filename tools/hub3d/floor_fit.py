"""Step 1 of the hub camera solve: fit the floor's tile grid.

Dense, model-driven measurement: for every integer grid line the current camera predicts (N-S lines X = i,
E-W lines Z = j, tile units), the dark seam is searched for within +-6 px across the line, in short windows
along it (plain floor only: no yellow paint, furniture, the three mats with their own grid). The camera is
then refitted to all those samples (robust loss), and the cycle repeated. Pitch is held at 0 here (the floor
alone can't separate pitch from focal length and principal point; the verticals decide it in cam_solve.py).

Writes floor_fit.json: the camera (tile units) and the per-line samples and residuals.
"""
import sys, json
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as ndi
from scipy.optimize import least_squares

sys.path.insert(0, __file__.rsplit("\\", 1)[0].rsplit("/", 1)[0])
from camlib import Cam

ROOT, OUT = sys.argv[1], sys.argv[2]
im = np.asarray(Image.open(ROOT + "/assets/lounge/hub.png").convert("RGB")).astype(float)
Hh, Ww = im.shape[:2]
g = im @ [0.299, 0.587, 0.114]
r = ndi.gaussian_filter(g, 2.0) - g
R_, B_ = im[..., 0], im[..., 2]
sat = im.max(-1) - im.min(-1)
plain = ((R_ - B_) < 45) & (sat < 42) & (g > 70) & (g < 180)
MATS = [(566, 340, 972, 712), (172, 564, 492, 782), (1043, 396, 1424, 799)]
OTHER = [(0, 0, 1536, 185), (0, 800, 1536, 1024), (0, 0, 122, 1024), (1427, 0, 1536, 1024),
         (1226, 300, 1536, 530),  # the NE alcove
         (122, 330, 300, 545)]    # the QUARTERS nook
excl = np.zeros_like(plain)
for x0, y0, x1, y1 in MATS + OTHER:
    excl[y0:y1, x0:x1] = True
plain &= ~excl
plain = ndi.binary_erosion(plain, iterations=1)

# initial camera (tile units): see the write-up for the reasoning
cam0 = Cam(12650, 768, -11000, 0, 0, 0, [0.052, 298.7, 328.7])
HALF = 6   # search half-width across the line (px)
SEG = 7    # half-length of a window along the line (px)


def measure(cam):
    ns, ew = [], []
    # N-S lines X = i: sample rows
    for i in range(-20, 21):
        for y in range(190, 800, 6):
            # where line X=i crosses row y: intersect with the floor
            P = cam.unproject_plane([768.0], [float(y)], np.array([0, 1, 0]), 0.0)[0]
            Pz = P[2]
            p = cam.project([[i, 0, Pz]])[0]
            xp = p[0]
            if xp < 125 or xp > 1420:
                continue
            xi = int(round(xp))
            ys = slice(y - SEG, y + SEG + 1)
            xs = slice(xi - HALF - 2, xi + HALF + 3)
            sub, m = r[ys, xs], plain[ys, xs]
            if m.mean() < 0.85:
                continue
            prof = (sub * m).sum(0) / np.maximum(m.sum(0), 1)
            k = int(np.argmax(prof[2:-2])) + 2
            if prof[k] < 2.5 or k in (2, len(prof) - 3):
                continue
            a, b, c = prof[k - 1], prof[k], prof[k + 1]
            den = a - 2 * b + c
            d = 0.5 * (a - c) / den if den < 0 else 0.0
            ns.append((xi - HALF - 2 + k + d + 0.5, y + 0.5, i, float(prof[k])))
    for j in range(-12, 12):
        for x in range(130, 1420, 6):
            P = cam.unproject_plane([float(x)], [500.0], np.array([0, 1, 0]), 0.0)[0]
            p = cam.project([[P[0], 0, j]])[0]
            yp = p[1]
            if yp < 190 or yp > 795:
                continue
            yi = int(round(yp))
            xs = slice(x - SEG, x + SEG + 1)
            ys = slice(yi - HALF - 2, yi + HALF + 3)
            sub, m = r[ys, xs], plain[ys, xs]
            if m.mean() < 0.85:
                continue
            prof = (sub * m).sum(1) / np.maximum(m.sum(1), 1)
            k = int(np.argmax(prof[2:-2])) + 2
            if prof[k] < 2.5 or k in (2, len(prof) - 3):
                continue
            a, b, c = prof[k - 1], prof[k], prof[k + 1]
            den = a - 2 * b + c
            d = 0.5 * (a - c) / den if den < 0 else 0.0
            ew.append((x + 0.5, yi - HALF - 2 + k + d + 0.5, j, float(prof[k])))
    return np.array(ns), np.array(ew)


def unpack(p, fixed):
    f, cx, cy, yaw, pitch, roll, X, Y, Z = p
    return Cam(f, cx, cy, fixed.get("yaw", yaw), fixed.get("pitch", pitch), fixed.get("roll", roll), [X, Y, Z])


def residuals(p, ns, ew, fixed):
    cam = unpack(p, fixed)
    res = []
    # N-S: x on line X=i at the measured row: intersect the row's ray... use the line through two floor points
    if len(ns):
        i = ns[:, 2]
        A = cam.project(np.c_[i, np.zeros_like(i), np.full_like(i, -40.0)])
        Bp = cam.project(np.c_[i, np.zeros_like(i), np.full_like(i, 40.0)])
        t = (ns[:, 1] - A[:, 1]) / (Bp[:, 1] - A[:, 1])
        res.append(ns[:, 0] - (A[:, 0] + t * (Bp[:, 0] - A[:, 0])))
    if len(ew):
        j = ew[:, 2]
        A = cam.project(np.c_[np.full_like(j, -40.0), np.zeros_like(j), j])
        Bp = cam.project(np.c_[np.full_like(j, 40.0), np.zeros_like(j), j])
        t = (ew[:, 0] - A[:, 0]) / (Bp[:, 0] - A[:, 0])
        res.append(ew[:, 1] - (A[:, 1] + t * (Bp[:, 1] - A[:, 1])))
    return np.concatenate(res)


if __name__ == "__main__":
    cam = cam0
    # E-W seams are horizontal in the picture to 0.0002 px/px at every row: no roll, no yaw (with pitch 0)
    fixed = {"pitch": 0.0, "yaw": 0.0, "roll": 0.0}
    p = np.array([cam.f, cam.cx, cam.cy, 0, 0, 0, *cam.C])
    for it in range(6):
        ns, ew = measure(cam)
        # f is not separable from the camera distance with pitch 0 + floor only?  (it is: square tiles); keep free
        sol = least_squares(residuals, p, args=(ns, ew, fixed), loss="soft_l1", f_scale=1.5,
                            x_scale=[1000, 10, 1000, 0.01, 0.01, 0.01, 1, 10, 10])
        p = sol.x
        cam = unpack(p, fixed)
        rr = residuals(p, ns, ew, fixed)
        rn = rr[:len(ns)]
        re = rr[len(ns):]
        print("it %d: %d N-S samples rms %.2f (med |r| %.2f), %d E-W samples rms %.2f (med %.2f)" % (
            it, len(ns), np.sqrt((rn ** 2).mean()), np.median(np.abs(rn)), len(ew), np.sqrt((re ** 2).mean()), np.median(np.abs(re))))
        print("   f %.1f cx %.1f cy %.1f yaw %.5f roll %.5f C %s" % (cam.f, cam.cx, cam.cy, cam.yaw, cam.roll, np.round(cam.C, 3)))
    # per-line mean residuals
    rows = []
    for i in sorted(set(ns[:, 2])):
        m = ns[:, 2] == i
        rows.append(("NS", int(i), int(m.sum()), float(rn[m].mean()), float(rn[m].std())))
    for j in sorted(set(ew[:, 2])):
        m = ew[:, 2] == j
        rows.append(("EW", int(j), int(m.sum()), float(re[m].mean()), float(re[m].std())))
    for rw in rows:
        print("%s %3d n=%3d mean %+6.2f sd %5.2f" % rw)
    json.dump({"cam": cam.as_dict(), "ns": ns.tolist(), "ew": ew.tolist(), "lines": rows}, open(OUT + "/floor_fit.json", "w"))
    vis = Image.open(ROOT + "/assets/lounge/hub.png").convert("RGB")
    d = ImageDraw.Draw(vis)
    for i in range(-20, 21):
        a, b = cam.project([[i, 0, -12], [i, 0, 12]])
        d.line([tuple(a), tuple(b)], fill=(0, 255, 255))
    for j in range(-12, 13):
        a, b = cam.project([[-20, 0, j], [20, 0, j]])
        d.line([tuple(a), tuple(b)], fill=(255, 60, 60))
    for x, y, i, s in ns:
        d.point((x, y), fill=(255, 255, 0))
    for x, y, j, s in ew:
        d.point((x, y), fill=(0, 255, 0))
    vis.save(OUT + "/floor_fit.png")
