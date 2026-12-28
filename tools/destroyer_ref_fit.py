"""Fits the Destroyer (tools/blender/destroyer_v2.py, v12) to the Developer's Meshy reference, from
the measurements tools/blender/destroyer_ref_sample.py took (the reference itself is third-party and
never committed; only these derived numbers are: docs/art/beta/destroyer_ref_fit.json).

  python tools/destroyer_ref_fit.py <sample.pkl> <out.json> [--png <dir>]

- The crest: the reference's crest surface is sampled on a cylindrical map round a curved axis (the
  sampler's AXIS_Y): smooth (crest) cells told from the lumpy body by the normals' roughness, split into
  plates along the creases between them (eroded, labelled, grown back), each plate assigned a role by
  where it lies: the prow lens' two halves (the dome), an upper and a lower leaf a side. Each plate becomes
  a grid of rows along the length and columns across it, its points on the reference's outer surface:
  destroyer_v2.py builds its own closed slabs on them (the reference is asymmetric: each side its own).
- The body: the reference's volume (voxels), less the crest's, packed with spheres (largest first):
  destroyer_v2.py's lobes.
- The legs: the six columns under the body (their centres at a few heights): the rig's joints.
"""
import json
import math
import os
import pickle
import sys

import numpy as np
from scipy import ndimage as ndi

argv = sys.argv[1:]
SRC, OUT = argv[0], argv[1]
PNG = argv[argv.index("--png") + 1] if "--png" in argv else None
d = pickle.load(open(SRC, "rb"))
cyl = d["cyl"]
nz, nphi = len(cyl), len(cyl[0])
z0, dz = d["cyl_z0"], d["cyl_dz"]
PH = np.array(d["phis"])
PHD = np.degrees(PH)
ZS = z0 + dz * np.arange(nz)
AX = np.array(d["axis"])
R1 = np.full((nz, nphi), np.nan)
NRM = np.zeros((nz, nphi, 3))
for i in range(nz):
    for j in range(nphi):
        rs, n = cyl[i][j]
        if rs:
            R1[i, j] = rs[0]
            NRM[i, j] = n
HAS = ~np.isnan(R1)


def point(i, j, dr=0.0):
    """The reference's outer surface at cell (i, j) (fractional), plus dr along the ray (j past the
    map's last column: that column's radius at its own angle: the underside's keel at +-180)."""
    jr = j
    j = float(np.clip(j, 0, nphi - 1))
    i0 = int(np.clip(math.floor(i), 0, nz - 2)); j0 = int(np.clip(math.floor(j), 0, nphi - 2))
    fi, fj = i - i0, j - j0
    rr = R1[i0:i0 + 2, j0:j0 + 2]
    w = np.array([[(1 - fi) * (1 - fj), (1 - fi) * fj], [fi * (1 - fj), fi * fj]])
    ok = ~np.isnan(rr)
    r = float((np.nan_to_num(rr) * w * ok).sum() / max((w * ok).sum(), 1e-9))
    z = z0 + dz * i
    ph = PH[0] + (PH[1] - PH[0]) * jr
    ay = float(np.interp(i, np.arange(nz), AX))
    r += dr
    return [r * math.sin(ph), ay + r * math.cos(ph), z]


# --- the crest's cells and its plates ---------------------------------------------------------
m = np.stack([ndi.uniform_filter(NRM[..., c], 7) for c in range(3)], -1)
m /= np.maximum(np.linalg.norm(m, axis=-1, keepdims=True), 1e-6)
dev = 1 - np.sum(NRM * m, -1)
dev[~HAS] = 1
rough = ndi.uniform_filter(dev, 5)
smooth = HAS & (rough < 0.03)
smooth = ndi.binary_closing(smooth, iterations=2) & HAS
smooth = ndi.binary_opening(smooth, iterations=2)
smooth &= ZS[:, None] < 6.0
E = 3
lab0, n = ndi.label(ndi.binary_erosion(smooth, iterations=E))


def cell(z, phd):
    return int(round((z - z0) / dz)), int(round((phd - PHD[0]) / (PHD[1] - PHD[0])))


lens_id = lab0[cell(-15.0, 0.0)]
assert lens_id > 0, "no lens at the prow"
role = np.zeros(n + 1, int)  # 0 none; 1 lens; 2 upper R; 3 lower R; 4 upper L; 5 lower L
ROLES = {1: ("dome", 0), 2: ("panelU", 1), 3: ("panelL", 1), 4: ("panelU", -1), 5: ("panelL", -1)}
for k in range(1, n + 1):
    ii, jj = np.where(lab0 == k)
    if len(ii) < 15:
        continue
    zc, pc = ZS[ii].mean(), PHD[jj].mean()
    if k == lens_id:
        role[k] = 1
    elif zc > 2.0 and abs(pc) > 120:
        role[k] = 0  # (the legs)
    elif pc >= 0:
        role[k] = 2 if pc < 90 else 3
    else:
        role[k] = 4 if pc > -80 else 5
# grow the labelled cores back over the smooth cells and the creases between them
plates_core = role[lab0]
dist, (ii_, jj_) = ndi.distance_transform_edt(plates_core == 0, return_indices=True)
grown = np.where(HAS & (ZS[:, None] < 5.5) & (dist <= E + 4), plates_core[ii_, jj_], 0)
grown[~(smooth | (dist <= E + 4))] = 0
# (the smooth underside straight under the axis behind the prow is the belly and the face, not the
# leaves: the leaves end by 150 deg (the upper ones by 115))
ap = np.abs(PHD)[None, :].repeat(nz, 0)
grown[((grown == 3) | (grown == 5)) & (ap > 150)] = 0
grown[((grown == 2) | (grown == 4)) & (ap > 115)] = 0
# (and behind the beak's underside (z > -12.5) the low cells under the axis are the face's)
HY0 = np.where(HAS, AX[:, None] + np.nan_to_num(R1) * np.cos(PH)[None, :], 99.0)
grown[(grown == 1) & (HY0 < 6.2) & (ZS[:, None] > -12.5)] = 0
# the lower blades (the reference's lowest layer a side, under the lower leaves, their front points
# low by the beak): the cells under the axis whose hit is low (under 4.6 m), between the beak and the
# legs
HY = np.where(HAS, AX[:, None] + np.nan_to_num(R1) * np.cos(PH)[None, :], 99.0)
blade = HAS & (ap >= 120) & (ZS[:, None] > -14.2) & (ZS[:, None] < -4.5) & (HY < 4.6)
grown[blade & (PHD[None, :] > 0)] = 7
grown[blade & (PHD[None, :] < 0)] = 8
# (the lower leaves start behind the gap under the lens: what's ahead of it is the blades')
grown[((grown == 3) | (grown == 5)) & (ZS[:, None] < -7.6)] = 0
# (nor low at the back: that's the flank and the legs; the lower leaves' rear edges stand ~8 m up)
grown[((grown == 3) | (grown == 5)) & (ZS[:, None] > -1.0) & (HY < 7.0)] = 0
ROLES[7] = ("panelB", 1)
ROLES[8] = ("panelB", -1)
# the lens: split at the keel; its left half bounded by the right half's mirrored rear edge (the left
# upper leaf joins it without a crease on the reference: its inner half is that leaf's)
phi_cols = PHD
B1 = np.full(nphi, -99.0)
for j in range(nphi):
    if phi_cols[j] >= 0:
        zz = ZS[grown[:, j] == 1]
        if len(zz):
            B1[j] = zz.max()


def b1(phd):
    jm = int(round((abs(phd) - PHD[0]) / (PHD[1] - PHD[0])))
    return B1[np.clip(jm, 0, nphi - 1)]


lab = grown.copy()
for i in range(nz):
    for j in range(nphi):
        if lab[i, j] == 1 and PHD[j] < 0 and ZS[i] > b1(PHD[j]) + 0.3:
            lab[i, j] = 4
# the dome halves: 1 (+x), 6 (-x)
lab[(lab == 1) & (PHD[None, :] < 0)] = 6
ROLES[6] = ("dome", -1)
ROLES[1] = ("dome", 1)


def plate_region(L):
    """The plate's cells: its largest connected piece, across its midrib's crease, holes filled."""
    reg = ndi.binary_closing(lab == L, iterations=6) & (HAS | (lab == L))
    cl, nc = ndi.label(reg)
    if nc > 1:
        sz = ndi.sum(reg, cl, range(1, nc + 1))
        reg = cl == (np.argmax(sz) + 1)
    return ndi.binary_fill_holes(ndi.binary_closing(reg, iterations=2)) & (reg | ndi.binary_dilation(reg, iterations=2))


# the regions made disjoint, the outer layer keeping the cells two claim: the lens, then the upper
# leaves, the lower, the blades (the reference's layering)
PRIORITY = [1, 6, 2, 4, 3, 5, 7, 8]
REG = {}
taken = np.zeros_like(HAS)
for L_ in PRIORITY:
    if (lab == L_).any():
        r_ = plate_region(L_) & ~taken
        cl_, nc_ = ndi.label(r_)
        if nc_ > 1:
            sz_ = ndi.sum(r_, cl_, range(1, nc_ + 1))
            r_ = cl_ == (np.argmax(sz_) + 1)
        REG[L_] = r_
        taken |= r_
# the global rows: closer toward the beak (its front edge curves forward and down), 1.5 m behind
ZROWS = [-17.4, -16.8, -16.0, -15.0, -13.8] + [-12.4 + 1.5 * k for k in range(13)]


def plate_grid(L, rows, cols, keel=False):
    """Rows along z over the plate's cells (REG), each row its own phi interval (the run
    overlapping the row before it most), cols across."""
    reg = REG[L]
    ii, jj = np.where(reg)
    za, zb = ZS[ii].min(), ZS[ii].max()
    if keel:  # (from the very point of the beak: the smoothing ate the front rows' edges)
        za = ZS[HAS.any(1)].min() + dz
    # Rows on the global row set (ZROWS) within the plate's span, plus its two ends: every plate's
    # rows at the same z, so where two meet their edges are sampled at the same points (rows of their
    # own crossed each other's chords at every seam)
    zr = [z_ for z_ in ZROWS if za + 0.35 < z_ < zb - 0.35]
    zlist = [za] + zr + [zb]
    out = []
    prev = None
    rows = len(zlist)
    for r, z in enumerate(zlist):
        i = (z - z0) / dz
        ir = int(np.clip(round(i), 0, nz - 1))
        js = np.where(reg[ir])[0]
        if keel and z < za + 1.4:
            sgn = PHD >= 0 if L == 1 else PHD <= 0
            js = np.where(HAS[ir] & sgn)[0]
        if len(js) == 0:
            js = np.where(reg[max(ir - 2, 0):ir + 3].max(0))[0]
        runs = np.split(js, np.where(np.diff(js) > 2)[0] + 1)
        if keel:
            # (the dome: the run along from its keel, not past another plate's cells to an
            # underside beyond them)
            jk = (0.0 - PHD[0]) / (PHD[1] - PHD[0])
            run = min(runs, key=lambda q: min(abs(q.min() - jk), abs(q.max() - jk)))
        elif prev is None:
            run = max(runs, key=len)
        else:
            run = max(runs, key=lambda q: (min(q.max(), prev[1]) - max(q.min(), prev[0]), len(q)))
        ja, jb = run.min(), run.max()
        prev = (ja, jb)
        row = [point(i, ja + (jb - ja) * c / (cols - 1)) for c in range(cols)] if not keel else None
        if row is not None and out and r == rows - 1:
            # (the tip: where the last row strays (a separate piece), the row before's middle)
            pm = np.mean(out[-1], 0)
            if np.linalg.norm(np.mean(row, 0) - pm) > 3.0:
                out.append([pm.tolist()] * cols)
                continue
        if keel:  # (the dome's keel edge: exactly at phi 0 / the far edge at the underside)
            j0 = (0.0 - PHD[0]) / (PHD[1] - PHD[0])
            jf = (180.0 - PHD[0]) / (PHD[1] - PHD[0])  # (the underside's keel, phi +-180: straight down)
            if L == 1:
                ja = j0
                if PHD[int(jb)] >= 168:
                    jb = min(jf, nphi - 1.0)
            else:
                jb = j0
                if PHD[int(ja)] <= -168:
                    ja = max((-180.0 - PHD[0]) / (PHD[1] - PHD[0]), 0.0)
        out.append([point(i, ja + (jb - ja) * c / (cols - 1)) for c in range(cols)])
    if not keel and ROLES[L][0] in ("panelU", "panelL"):
        # the leaf's rear tip (thin: the smooth mask loses it): the highest (upper leaves) or the
        # furthest out and up (lower) surface point just behind its last full row, near its phi
        zl = out[-2][0][2]
        pa = min(PHD[prev[0]], PHD[prev[1]]) - 25
        pb = max(PHD[prev[0]], PHD[prev[1]]) + 25
        best, bp = -1e9, None
        for i2 in range(nz):
            if not (zl - 1.0 <= ZS[i2] <= zl + 3.5):
                continue
            for j2 in range(nphi):
                if HAS[i2, j2] and pa <= PHD[j2] <= pb:
                    q = point(i2, j2)
                    sc = q[1] if ROLES[L][0] == "panelU" else q[1] + 0.5 * abs(q[0])
                    if ROLES[L][0] == "panelL" and q[1] < max(p_[1] for p_ in out[-2]) - 1.0:
                        continue  # (not a leg: the lower leaves' tips stand up at the back too)
                    if sc > best:
                        best, bp = sc, q
        if bp is not None:
            out[-1] = [bp] * cols
            if ROLES[L][0] == "panelU" and len(out) > 3:
                # (the row before the tip strays onto the lower leaf's tip: halfway to the tip instead)
                out[-2] = [[a + (b - a) * 0.88 for a, b in zip(out[-3][c], bp)] for c in range(cols)]
                # (and the row before that, its outer side drawn toward the tip: the reference's
                # upper and lower leaves end in two separate points, a notch between them)
                r3 = out[-3]
                out[-3] = [r3[c] if c < 2 else [a + (b - a) * 0.6 * (c - 1) / (cols - 2) for a, b in zip(r3[c], r3[1])] for c in range(cols)]
    return out


PLATE_RES = {"dome": (0, 5), "panelU": (0, 4), "panelL": (0, 4), "panelB": (0, 3)}  # (rows: ZROWS)
plates = []
for L, (name, side) in sorted(ROLES.items()):
    if not (lab == L).any():
        print("no plate", L, name, side)
        continue
    rows, cols = PLATE_RES[name]
    g = plate_grid(L, rows, cols, keel=(name == "dome"))
    # (the columns run from each plate's upper / inner edge (the dome: its keel) outward and down)
    if side < 0:  # (every -x plate: columns from its upper / inner edge outward, as the +x ones)
        g = [row[::-1] for row in g]
    plates.append({"name": name, "side": side, "grid": g})
    ii, jj = np.where(lab == L)
    print("PLATE %-6s side %+d: z %.1f..%.1f phi %.0f..%.0f  %d cells" % (name, side, ZS[ii].min(), ZS[ii].max(), PHD[jj].min(), PHD[jj].max(), len(ii)))

# --- the body: voxels less the crest's, packed with spheres ------------------------------------
gx, gy, gz = np.array(d["gx"]), np.array(d["gy"]), np.array(d["gz"])
occ_y = np.zeros((len(gx), len(gy), len(gz)), bool)
for (ix, iz), ivs in d["coly"].items():
    for a, b in ivs:
        occ_y[ix, (gy >= a) & (gy <= b), iz] = True
occ_x = np.zeros_like(occ_y)
for (iy, iz), ivs in d["rowx"].items():
    for a, b in ivs:
        occ_x[(gx >= a) & (gx <= b), iy, iz] = True
occ = occ_y & occ_x
# the crest's voxels: in a crest cell of the map, outside the axis by more than r1 - depth (the lens: all)
X, Y, Z = np.meshgrid(gx, gy, gz, indexing="ij")
ay = np.interp(Z, ZS, AX)
rho = np.hypot(X, Y - ay)
phi = np.degrees(np.arctan2(X, Y - ay))
ci = np.clip(np.round((Z - z0) / dz).astype(int), 0, nz - 1)
cj = np.clip(np.round((phi - PHD[0]) / (PHD[1] - PHD[0])).astype(int), 0, nphi - 1)
cl = lab[ci, cj]
r1v = np.nan_to_num(R1[ci, cj])
DEPTH = 2.4
crest = (cl > 0) & ((cl == 1) | (cl == 6) | (rho > r1v - np.where((cl == 7) | (cl == 8), 1.0, DEPTH)))
# (never the legs: nothing low down, nor out at the sides behind the face)
crest &= (Y > 2.5) & ~((np.abs(phi) > 115) & (Z > -6.0))
body = occ & ~crest
print("VOX occupied", occ.sum(), "body", body.sum(), "crest", (occ & crest).sum())
vox = d["vox"]
edt = ndi.distance_transform_edt(body) * vox
spheres = []
cover = np.zeros_like(body)
left = body.copy()
MINR = 0.6
while True:
    e = np.where(left, edt, 0)
    k = np.argmax(e)
    r = e.flat[k]
    if r < MINR:
        break
    ix, iy, iz = np.unravel_index(k, e.shape)
    c = (gx[ix], gy[iy], gz[iz])
    spheres.append([float(c[0]), float(c[1]), float(c[2]), float(r)])
    dd = (X - c[0]) ** 2 + (Y - c[1]) ** 2 + (Z - c[2]) ** 2
    left &= dd > (r * 1.15) ** 2
    if len(spheres) > 400:
        break
print("SPHERES", len(spheres), "left uncovered", left.sum())

# --- the legs: columns under the belly ----------------------------------------------------------
low = np.array(d["low"])
feet = []
# cluster the low points on a 1 m grid
from scipy.cluster.vq import kmeans2
pts2 = low[:, [0, 2]]
cent, labk = kmeans2(pts2, 6, minit="++", seed=4)
legs = []
for k in range(6):
    P = low[labk == k]
    cx, cz = P[:, 0].mean(), P[:, 2].mean()
    col = []
    for h in (0.5, 2.0, 3.5, 5.0, 6.5):
        iy = int(np.argmin(np.abs(gy - h)))
        # the occupied voxels in this slice near the foot
        sl = body[:, iy, :]
        xs_, zs_ = np.where(sl)
        if len(xs_) == 0:
            continue
        px, pz = gx[xs_], gz[zs_]
        near = (px - cx) ** 2 + (pz - cz) ** 2 < 4.0 ** 2
        if near.sum() < 3:
            continue
        col.append([float(px[near].mean()), h, float(pz[near].mean()), float(math.sqrt(near.sum() * vox * vox / math.pi))])
    legs.append({"foot": [float(cx), 0.0, float(cz)], "column": col})
legs.sort(key=lambda L: (L["foot"][2], L["foot"][0]))
for L in legs:
    print("LEG foot x %.2f z %.2f  column %s" % (L["foot"][0], L["foot"][2], " ".join("(%.1f,%.1f,%.1f r%.1f)" % tuple(c) for c in L["column"])))

json.dump({"source": "the Developer's Meshy Destroyer (models-inbox/destroyer-meshy.fbx), scaled to 20.15 m; measured by tools/destroyer_ref_fit.py",
           "bounds": d["bounds"], "axis_z": [float(z) for z in ZS[::5]], "axis_y": [float(y) for y in AX[::5]],
           "plates": plates, "spheres": spheres, "legs": legs},
          open(OUT, "w"), indent=0)
print("FIT ->", OUT)

if PNG:
    from PIL import Image, ImageDraw
    os.makedirs(PNG, exist_ok=True)
    cols_ = {0: (0, 0, 0), 1: (120, 200, 120), 6: (80, 160, 80), 2: (90, 150, 230), 3: (230, 120, 90), 4: (60, 110, 200), 5: (200, 90, 60)}
    img = np.zeros((nz, nphi, 3), np.uint8)
    for k, c in cols_.items():
        img[lab == k] = c
    img[(lab == 0) & HAS] = (50, 50, 55)
    S = 4
    im = Image.fromarray(img).resize((nphi * S, nz * S), Image.NEAREST)
    dr = ImageDraw.Draw(im)
    for zz in range(-15, 10, 5):
        y = (zz - z0) / dz * S
        dr.line([(0, y), (nphi * S, y)], fill=(255, 255, 255)); dr.text((2, y + 1), "z%d" % zz, fill=(255, 255, 255))
    for a in range(-150, 151, 30):
        x = (a - PHD[0]) / (PHD[1] - PHD[0]) * S
        dr.line([(x, 0), (x, nz * S)], fill=(255, 255, 255)); dr.text((x + 2, 2), "%d" % a, fill=(255, 255, 255))
    im.save(os.path.join(PNG, "plates_map.png"))
