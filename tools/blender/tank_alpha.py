"""The ALPHA Tank-class (2026-11-13, the Developer: "a tank class maybe double the current in game size, and instead of
human hands its got pincers more like the grappler class. Maybe some hardened skin plates. Bigger, faster, meaner";
"the leap wouldnt be a cling on though, it would be more of a leaping smash i.e. it slams with its rocky pincers (as it
has no hands)").

  blender -b --factory-startup --python tools/blender/tank_alpha.py -- [--render DIR [--views a,b]] [--blend PATH]

The Tank-class v2 (tools/blender/tank_v2.py: its face, grin, sensor bulb, legs, palette and armature) with:
  - the human hands gone: each forearm ends in a ROCK PINCER, the Grappler-class's black rock (grappler_v2 ROCK /
    ROCK_HI / ROCK_DK, ochre cracks): a big crescent upper jaw rigid on the hand bone, a shorter lower jaw on the
    second finger's bone (the cycles' finger curl opens and shuts it), a rock cuff over the wrist, a crust of shards;
  - hardened plates: dark scutes overlapping down the back, plates over the shoulders and over each thigh.
Built at the Tank-class's own model size (the game draws it bigger: Swarm). The bone names are the v2's, every joint
recorded as before, so tank_v2_anim's cycles drive it unchanged (tank_alpha_anim.py: the bake).
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import tank_v2 as T  # noqa: E402

V = T.V
Piece = T.Piece
ROCK = (0.11, 0.1, 0.095)
ROCK_HI = (0.22, 0.21, 0.2)
ROCK_DK = (0.06, 0.055, 0.05)
OCHRE = (0.42, 0.27, 0.11)
PLATE = (0.16, 0.075, 0.07)  # dark hardened hide, a little of the red left in it
PLATE_HI = (0.3, 0.17, 0.14)
PLATE_DK = (0.07, 0.035, 0.035)
SURF_ROCK = 3.0
KIND_ROCK = 12  # (tank_v2_tex: a kind it has no field for keeps its vertex colours)

_orig_arm = T.arm_pieces
_orig_live = T.live_pieces
_orig_leg = T.leg_piece
_orig_tube = T.tube

# (the Developer 2026-11-13: "make the legs longer and generally beefier too") Each leg's bones LEG_K2 longer from the
# hip than the Tank-class's (the whole creature lifted again so the hooves stand on the ground), the limbs thicker:
# legs LEG_THICK, arms ARM_THICK (their tubes' radii).
LEG_K2 = 1.25
LEG_THICK = [1.0, 1.0, 1.0, 1.3, 1.45, 1.45, 1.45, 1.4]  # (per ring, hip to hoof: the thighs the Tank-class's - "dont make them beefier at the top, just at the shin level" - the shins thicker)
ARM_THICK = 1.2
LIFT0 = T.LEG_LIFT  # (the Tank-class's own lift: the texture's muscle field sits on it, tank_alpha_tex_shift)
HEAD = T._arg("--head", "glass")  # (the head's variants: "glass" - a translucent bulb, organs inside: picked by the Developer 2026-11-13; "feelers" - the pits grown into feelers)
# (the Developer 2026-11-13: "put it on a longer neck stalk") The sensor stalk NECK_K m longer (model), leaning a little
# forward, the bulb carried up on it (tank_v2's STALK and BULB_C, read by sensor_piece, the joints, the crown, the
# feelers and the glass head alike).
NECK_K = float(T._arg("--neck", "0.85"))
_s0 = T.STALK[0]
T.STALK = [_s0, _s0 + V(0, 0.42 + NECK_K * 0.3, -0.1), _s0 + V(0, 0.68 + NECK_K * 0.65, -0.18), _s0 + V(0, 0.46 + NECK_K, -0.14 - NECK_K * 0.12)]
T.BULB_C = T.BULB_C + V(0, NECK_K, -NECK_K * 0.12)
SHIN_K = float(T._arg("--shin-k", "1.4"))  # (the shin alone this much longer again, knee to hoof: x1.4 picked by the Developer 2026-11-13 from 1.0-1.6)
_legs = [(h, h + (kn - h) * LEG_K2, h + (ft - h) * LEG_K2) for h, kn, ft in T.LEGS]
_legs = [(h, kn, kn + (ft - kn) * SHIN_K) for h, kn, ft in _legs]
T.LEG_LIFT = max(-ft.y for h, kn, ft in _legs)
T.LEGS = [(h, kn, V(ft.x, -T.LEG_LIFT, ft.z)) for h, kn, ft in _legs]
_thick = [1.0]


def _tube(pc, pts, radii, *a, **kw):
	k = _thick[0]
	return _orig_tube(pc, pts, [r * (k[min(i, len(k) - 1)] if isinstance(k, list) else k) for i, r in enumerate(radii)], *a, **kw)


T.tube = _tube


def alpha_leg(k, side, hip=None, knee=None, foot=None):
	_thick[0] = LEG_THICK
	try:
		pc = _orig_leg(k, side, hip, knee, foot)
	finally:
		_thick[0] = 1.0
	# The foot's HOOK (the Developer 2026-11-13: "do something with the feet so they are bit more interesting e.g. have
	# like a curved hook for hanging onto walls"): a black talon off the hoof's front, arching out and curling down to a
	# point at the ground, and a short spur behind; rigid on the shin.
	sx = "L" if side > 0 else "R"
	h, kn, ft = T.LEGS[k]
	m = lambda q: V(q.x * side, q.y, q.z)
	foot = foot or m(ft)
	kn = knee or m(kn)
	o = V(foot.x - kn.x, 0, foot.z - kn.z)
	o = o.normalized() if o.length > 1e-4 else V(side, 0, 0)
	up = V(0, 1, 0)
	bw = {"shin%d.%s" % (k, sx): 1.0}
	tal = Piece("talon%d%s" % (k, sx), 10.0 + k, SURF_ROCK)  # (its own piece: the rock-metal tile's, not the leg's flesh)
	tal.kind = KIND_ROCK
	TALONS.append(tal)
	hk = _curve(foot + up * 0.2 + o * 0.04, o, up, -o, 0.62, 0.2, 0.42, 0.22, n=7)
	rock_blade(tal, hk, [0.1, 0.11, 0.1, 0.08, 0.06, 0.035, 0.012], [0.12, 0.13, 0.11, 0.08, 0.06, 0.035, 0.012], V(0, 0, 1) if abs(o.z) < 0.9 else V(1, 0, 0), bw, 1.0, 500 + k * 2 + int(side > 0), sides=6)
	sp = _curve(foot + up * 0.16 - o * 0.06, -o, up, o, 0.28, 0.06, 0.2, 0.05, n=4)
	rock_blade(tal, sp, [0.07, 0.06, 0.035, 0.01], [0.08, 0.06, 0.035, 0.01], V(0, 0, 1) if abs(o.z) < 0.9 else V(1, 0, 0), bw, 1.0, 520 + k * 2 + int(side > 0), sides=5)
	for vi in range(len(tal.p)):  # (hoof black)
		tal.col[vi] = T.mixc(T.HOOF, ROCK_DK, 0.5)
	return pc


TALONS = []  # (the talons built with the legs, added as their own pieces: alpha_live)


def _rock_col(rng, bmp):
	if rng.random() < 0.06:
		return OCHRE
	return ROCK_HI if bmp > 1.06 else (ROCK if bmp > 0.86 else ROCK_DK)


def rock_blade(pc, spine, rh, rv, up_hint, bw, rigw, seed, sides=7, crust=None):
	"""A lumpy faceted rock crescent along spine (points), rh across / rv up-down radii, rigid on bw."""
	rng = random.Random(seed)
	rings = []
	n = len(spine)
	pu = None
	for i, c in enumerate(spine):
		d = (spine[min(i + 1, n - 1)] - spine[max(i - 1, 0)]).normalized()
		u, w = T.ring_frame(d, pu, up_hint)
		pu = u
		ring = []
		for k in range(sides):
			a = math.tau * (k + 0.25 * (rng.random() - 0.5)) / sides
			bmp = 0.74 + 0.5 * rng.random() if 0 < i < n - 1 else 0.9
			p = c + (u * math.cos(a) * rh[i] + w * math.sin(a) * rv[i]) * bmp + d * (rng.random() - 0.5) * 0.05
			ring.append(pc.v(p, _rock_col(rng, bmp), rigw, 0.0, 0.0, 0.0, 0.0, 0.05, dict(bw), surf=SURF_ROCK))
		rings.append(ring)
	for i in range(n - 1):
		for k in range(sides):
			k2 = (k + 1) % sides
			pc.face(rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k])
	d0 = (spine[0] - spine[1]).normalized()
	d1 = (spine[-1] - spine[-2]).normalized()
	a = pc.v(spine[0] + d0 * rh[0] * 0.4, ROCK_DK, rigw, 0, 0, 0, 0, 0.05, dict(bw), surf=SURF_ROCK)
	b = pc.v(spine[-1] + d1 * max(rh[-1], 0.04) * 1.6, ROCK_DK, rigw, 0, 0, 0, 0, 0.05, dict(bw), surf=SURF_ROCK)
	for k in range(sides):
		k2 = (k + 1) % sides
		pc.face(rings[0][k2], rings[0][k], a)
		pc.face(rings[-1][k], rings[-1][k2], b)
	for t, dirv, ln, r in (crust or []):
		i = min(int(t * (n - 1)), n - 2)
		base = spine[i].lerp(spine[i + 1], t * (n - 1) - i)
		T.cone(pc, base, base + dirv.normalized() * ln, r, 4, ROCK, bw, rigw, wet=0.05)
		for vi in range(len(pc.p) - 5, len(pc.p)):
			pc.surfv[vi] = SURF_ROCK
	return rings


def _curve(p0, f, up, inn, L, bend_up, drop, curl_in, n=8):
	"""A crescent: out along f, rising then dropping, curling inward."""
	pts = []
	for i in range(n):
		t = i / (n - 1)
		pts.append(p0 + f * (L * t) + up * (bend_up * math.sin(math.pi * min(t * 1.1, 1.0)) - drop * t * t) + inn * (curl_in * t * t))
	return pts


def alpha_arm(side, sh=None, el=None, wr=None, kn=None, curl=0.0, hand=True, tag=True):
	_thick[0] = ARM_THICK
	try:
		ps = _orig_arm(side, sh, el, wr, kn, curl, hand, tag)  # (records every joint: the cycles key the fingers' bones)
	finally:
		_thick[0] = 1.0
	if not hand:
		return ps
	arm = ps[0]
	sx = "L" if side > 0 else "R"
	m = lambda p: V(p.x * side, p.y, p.z)
	wr = wr or m(T.WRIST)
	kn = kn or m(T.KNUCKLE)
	el = el or m(T.ELBOW)
	f = V(side * 0.58, -0.22, -1.0).normalized()  # (forward and a little down: reaching, not the hand's knuckles-down)
	up = V(0, 1, 0)
	inn = V(-side, 0, 0)
	pc = Piece("pincer" + sx, 4.0, SURF_ROCK)
	pc.kind = KIND_ROCK
	hb = {"hand." + sx: 1.0}
	lb = {"finger1_1." + sx: 1.0}
	# The cuff: a rock collar over the forearm's end and the wrist, the pincer grown out of it.
	cuff = [el.lerp(wr, 0.55), el.lerp(wr, 0.8), wr, wr + f * 0.18]
	rock_blade(pc, cuff, [0.24, 0.27, 0.3, 0.3], [0.22, 0.25, 0.28, 0.3], up, {"forearm." + sx: 0.6, "hand." + sx: 0.4}, 0.8, 11 + int(side > 0), sides=7)
	# The upper jaw: big, heavy, curving out and down and in to a blunt hooked point.
	sp = _curve(wr + f * 0.1 + up * 0.08, f, up, inn, 1.7, 0.3, 0.55, 0.45)
	rock_blade(pc, sp, [0.3, 0.36, 0.38, 0.35, 0.3, 0.23, 0.15, 0.06], [0.34, 0.4, 0.4, 0.36, 0.3, 0.22, 0.14, 0.06], up, hb, 0.95, 21 + int(side > 0),
		crust=[(0.18, up * 1.0 + f * 0.3 + V(side * 0.3, 0, 0), 0.42, 0.11), (0.38, up * 0.9 + V(side * 0.6, 0, 0), 0.34, 0.09),
			(0.55, V(side, 0.4, 0), 0.28, 0.08), (0.28, V(side, -0.2, 0), 0.25, 0.08)])
	# The lower jaw: shorter, under it, curving up to meet the upper's point (it bites shut on the finger bone).
	lp = _curve(wr + f * 0.12 - up * 0.2, f, -up, inn, 1.35, 0.1, 0.12, 0.3, n=7)
	rock_blade(pc, lp, [0.2, 0.24, 0.24, 0.2, 0.15, 0.09, 0.04], [0.2, 0.22, 0.22, 0.18, 0.13, 0.08, 0.04], up, lb, 1.0, 31 + int(side > 0),
		crust=[(0.45, -up + V(side * 0.4, 0, 0), 0.22, 0.07)])
	# (the hinge: a rock knuckle where the two jaws meet the cuff, so the lower reads as jointed to the upper)
	T.cone(pc, wr + f * 0.1 - up * 0.08 + V(side * 0.3, 0, 0), wr + f * 0.1 - up * 0.08 - V(side * 0.32, 0, 0), 0.2, 6, ROCK_DK, hb, 0.95, wet=0.05)
	T.cone(pc, wr + f * 0.1 - up * 0.08 - V(side * 0.3, 0, 0), wr + f * 0.1 - up * 0.08 + V(side * 0.32, 0, 0), 0.2, 6, ROCK, hb, 0.95, wet=0.05)
	for vi in range(len(pc.p) - 14, len(pc.p)):
		pc.surfv[vi] = SURF_ROCK
	return [arm, pc]


def _surface_y(body, x, z, r=0.22):
	best = None
	for p in body.p:
		if abs(p.x - x) < r and abs(p.z - z) < r and (best is None or p.y > best):
			best = p.y
	return best


def plate(pc, centre, nrm, along, w, l, bw, rigw, seed, rows=3, cols=4, curve=0.25, thick=0.07):
	"""A curved scute: a faceted shell over (w across, l along), bowed down at its edges by `curve`, with a lip."""
	rng = random.Random(seed)
	nrm = nrm.normalized()
	along = (along - nrm * along.dot(nrm)).normalized()
	across = nrm.cross(along).normalized()
	top = []
	for j in range(rows + 1):
		row = []
		for i in range(cols + 1):
			u = i / cols * 2 - 1
			v = j / rows * 2 - 1
			edge = max(abs(u), abs(v))
			p = centre + across * (u * w * 0.5) + along * (v * l * 0.5) - nrm * (curve * (u * u * 0.7 + v * v * 0.3)) + nrm * (rng.random() - 0.5) * 0.03
			col = PLATE_HI if edge > 0.99 and v > 0 else (PLATE_DK if rng.random() < 0.15 else PLATE)
			row.append(pc.v(p, col, rigw, 0, 0, 0, 0, 0.1, dict(bw), surf=SURF_ROCK))
		top.append(row)
	for j in range(rows):
		for i in range(cols):
			pc.face(top[j][i], top[j][i + 1], top[j + 1][i + 1], top[j + 1][i], out=nrm)
	# (the lip: the rim pushed down into the hide, so no edge floats)
	rim = [top[0][i] for i in range(cols + 1)] + [top[j][cols] for j in range(1, rows + 1)] + [top[rows][i] for i in range(cols - 1, -1, -1)] + [top[j][0] for j in range(rows - 1, 0, -1)]
	low = [pc.v(pc.p[a] - nrm * thick * 2.5, PLATE_DK, rigw, 0, 0, 0, 0, 0.1, dict(bw), surf=SURF_ROCK) for a in rim]
	for k in range(len(rim)):
		k2 = (k + 1) % len(rim)
		pc.face(rim[k], rim[k2], low[k2], low[k])


def alpha_live(body_tris=480):
	TALONS.clear()
	ps = _orig_live(body_tris)
	up = V(0, T.LEG_LIFT, 0)
	for tal in TALONS:  # (built inside the base build but not in its list: lifted with the rest here)
		tal.p = [q + up for q in tal.p]
	ps += TALONS
	body = ps[0]
	pl = Piece("plates", 0.0, SURF_ROCK)
	pl.kind = KIND_ROCK
	# Scutes down the back, front to back, overlapping (each a little over the one behind), behind the sensor stalk.
	for k, (z, w, l) in enumerate(((0.05, 1.5, 0.62), (0.5, 1.75, 0.66), (0.95, 1.8, 0.66), (1.38, 1.55, 0.58))):
		y = _surface_y(body, 0.0, z)
		if y is None:
			continue
		ya = _surface_y(body, 0.0, z - 0.3) or y
		yb = _surface_y(body, 0.0, z + 0.3) or y
		along = V(0, yb - ya, 0.6)
		nrm = V(0, 0.6, -(yb - ya)).normalized()
		plate(pl, V(0, y + 0.03, z), nrm, along, w, l, {"body": 1.0}, 0.0, 101 + k, curve=0.38)
	for side in (1.0, -1.0):
		sx = "L" if side > 0 else "R"
		# Shoulder plates over the arms' roots.
		sh = T.JOINTS.get("upperarm." + sx)
		if sh:
			h, t = sh[0], sh[1]
			c = h.lerp(t, 0.22) + V(0, 0.43, 0)
			plate(pl, c, V(side * 0.4, 1.0, 0.1), t - h, 0.7, 0.85, {"body": 0.4, "upperarm." + sx: 0.6}, 0.2, 201 + int(side > 0), rows=2, cols=3, curve=0.22)
		# Thigh plates on each leg.
		for k in range(3):
			th = T.JOINTS.get("thigh%d.%s" % (k, sx))
			if not th:
				continue
			h, t = th[0], th[1]
			c = h.lerp(t, 0.42) + V(0, 0.55, 0)
			plate(pl, c, V(side * 0.35, 1.0, 0), t - h, 0.55, 0.8, {"thigh%d.%s" % (k, sx): 1.0}, 0.3, 301 + k * 2 + int(side > 0), rows=2, cols=3, curve=0.2)
	ps.append(pl)
	ps += dressing(body)
	if HEAD == "glass":
		glass_hide(ps)
	neck_split(ps)
	return ps


# --- The dressing (the Developer 2026-11-13: "give him some more dressing up to differentiate him from normal tank class,
# you have free reign"): what marks the pack's leader at a glance, from far off as well as close.
#   a CROWN of rock horns round the sensor stalk's root (its silhouette from any side: no Tank-class has one);
#   a row of SPINES down the back scutes, raking back;
#   (tusks and TSF trophies tried 2026-11-13 and removed: "they dont work, cant tell what they are"; on the head a rock
#   cowl - "looks silly" - then an agonised face on the sensor bulb, both removed: the Tank-class's bulb as it was)
#   its TEETH gone bad (alpha_teeth): jagged, uneven, some long and sharp, some broken, yellowed and stained;
#   an older, darker, scarred hide (tex_shift: the body's texels darkened, pale scars across them).
def _spike(pc, base, d, ln, r, bw, rigw, seed, col=ROCK, sides=5):
	"""A rough rock horn: a bent cone of two segments, jittered."""
	rng = random.Random(seed)
	d = d.normalized()
	mid = base + d * ln * 0.55 + V(rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1)) * ln * 0.06
	rock_blade(pc, [base - d * r * 0.5, base + d * ln * 0.2, mid, base + d * ln], [r, r * 0.9, r * 0.55, r * 0.08], [r, r * 0.85, r * 0.5, r * 0.08],
		V(0, 1, 0) if abs(d.y) < 0.9 else V(0, 0, 1), bw, rigw, seed, sides=sides)


def dressing(body):
	up = V(0, 1, 0)
	lift = V(0, T.LEG_LIFT, 0)
	out = []
	cr = Piece("crown", 0.0, SURF_ROCK)
	cr.kind = KIND_ROCK
	# The crown: seven horns round the stalk's root, up and out and raked back, the front ones shorter (it still sees).
	root = T.STALK[0] + lift
	for i in range(7):
		a = math.tau * (i + 0.5) / 7.0
		ox, oz = math.sin(a), math.cos(a)  # (oz > 0: behind)
		base = root + V(ox * 0.36, -0.2, oz * 0.32)  # (sunk into the root: grown, not stuck on)
		d = V(ox * 0.55, 1.0, oz * 0.5 + 0.35)
		ln = 0.8 + 0.5 * max(oz, 0.0) + 0.15 * abs(ox)
		_spike(cr, base, d, ln, 0.15, {"body": 1.0}, 0.0, 400 + i)
	# Spines down the back: a pair on each scute, raking back, the middle ones tallest.
	for k, (z, ht) in enumerate(((0.25, 0.42), (0.7, 0.55), (1.12, 0.5), (1.5, 0.36))):
		y = _surface_y(body, 0.0, z)
		if y is None:
			continue
		for side in (1.0, -1.0):
			_spike(cr, V(side * 0.32, y + 0.05, z), V(side * 0.35, 1.0, 0.75), ht, 0.1, {"body": 1.0}, 0.0, 420 + k * 2 + int(side > 0))
		_spike(cr, V(0.0, y + 0.08, z + 0.12), V(0.0, 1.0, 0.9), ht * 0.7, 0.08, {"body": 1.0}, 0.0, 440 + k)
	out.append(cr)
	out.append(glass_organs() if HEAD == "glass" else feelers())
	return out


FEELER_SEGS = 4
FEELER_N = 6


def pit_spots(spots=None):
	"""Where tank_v2.sensor_piece puts the bulb's pits (the same recipe): [(centre, outward normal, radius)], model frame
	before the lift."""
	spots = spots or T.PITS
	placed = []
	n_try = 60
	for i in range(n_try):
		y = 1.0 - 2.0 * (i + 0.5) / n_try
		rr_ = math.sqrt(max(0.0, 1.0 - y * y))
		th = i * 2.39996 + 0.7
		d = V(rr_ * math.cos(th), y, rr_ * math.sin(th))
		if d.z > 0.25 or d.y < -0.5 or d.y > 0.93:
			continue
		if T.hash1(i * 7.7) < 0.25:
			continue
		placed.append((d, 0.06 + 0.04 * T.hash1(i * 3.9)))
	out = []
	for d, r in placed[:spots]:
		tear = 1.0 - 0.18 * T.smooth(0.0, -1.0, d.y)
		n = V(d.x / (T.BULB_R[0] * tear), d.y / T.BULB_R[1], d.z / (T.BULB_R[0] * tear)).normalized()
		c = T.BULB_C + V(d.x * T.BULB_R[0] * tear, d.y * T.BULB_R[1], d.z * T.BULB_R[0] * tear)
		out.append((c, n, r))
	return out


FEELER = (0.62, 0.2, 0.22)       # (raw, pinker than the hide: new growth)
FEELER_DK = (0.3, 0.06, 0.08)
FEELER_TIP = (0.86, 0.6, 0.5)    # (pale toward the end)
FEELER_HAIR = (0.93, 0.82, 0.72)  # (the filaments, nearly white)


def feelers():
	"""THE FEELERS (the Developer 2026-11-13, his crown-of-feelers reference: "the feelers that come off are the black
	spots themselves, they've grown into grotesque moving sensory tentacle type organs that constantly twitch and
	articulate on their own"; then "give them delicate feeler ends (it senses vibrations in air or something), not
	eyeballs, have less stalks it looks a bit goofy, make the stalks more bent and crooked"): out of FEELER_N of the
	bulb's pits (every other one: the rest stay pits) a tentacle - dark where it leaves the pit, raw and knuckled
	along its length (a knot at each joint), bent hard at every joint and arced between, thinning to a tip that splits
	into a fan of fine pale filaments (it feels the air). Each on its own chain of FEELER_SEGS bones off the bulb
	(feelerN_k), so each can twitch on its own (tank_alpha_twitch.py: the preview; the Alpha's bake)."""
	lift = V(0, T.LEG_LIFT, 0)
	pc = Piece("feelers", 1.0, T.SURF_SKIN)
	pc.kind = KIND_ROCK
	T.RECORD[0] = True
	spots = pit_spots()
	for i, (c0, n, r) in enumerate(spots[::2][:FEELER_N]):
		rng = random.Random(900 + i)
		c = c0 + lift
		r = max(r, 0.075)
		ln = rng.uniform(1.0, 1.55)
		up = V(0, 1, 0)
		d = (n + up * 0.1).normalized()
		side = n.cross(up)
		side = side.normalized() if side.length > 1e-4 else V(1, 0, 0)
		pts = [c - n * 0.04]
		dirs = []
		sgn = 1.0 if rng.random() < 0.5 else -1.0
		for k in range(FEELER_SEGS):
			# (crooked: each joint kinked hard, alternating side to side, sagging, the last ones hooking)
			sgn = -sgn if rng.random() < 0.7 else sgn
			bend = side * sgn * rng.uniform(0.5, 1.0) + up * rng.uniform(-0.6, 0.3) - n * (0.15 * k)
			d = (d + bend * (0.4 if k == 0 else 0.85)).normalized()
			dirs.append(d)
			pts.append(pts[-1] + d * ln / FEELER_SEGS * rng.uniform(0.8, 1.2))
		bones = ["feeler%d_%d" % (i, k + 1) for k in range(FEELER_SEGS)]
		for k in range(FEELER_SEGS):
			T.joint(bones[k], pts[k], pts[k + 1], side, "bulb" if k == 0 else bones[k - 1])
		rp, rad, cols, bws, rws = [], [], [], [], []
		for k in range(FEELER_SEGS):
			sd = dirs[k].cross(side)
			sd = sd.normalized() if sd.length > 1e-4 else up
			arc = rng.uniform(0.5, 1.0) * (1 if rng.random() < 0.5 else -1) * 0.12 * (pts[k + 1] - pts[k]).length
			for f, kn in ((0.0, True), (0.35, False), (0.7, False)):
				q = pts[k].lerp(pts[k + 1], f) + (sd * arc * math.sin(math.pi * f) if f > 0 else V(0, 0, 0))
				t = (k + f) / FEELER_SEGS
				rp.append(q)
				rad.append(r * (0.9 - 0.7 * t) * (1.35 if kn and k > 0 else 1.0))
				cols.append(FEELER_DK if k == 0 and f == 0.0 else (T.mixc(FEELER, FEELER_DK, 0.4) if kn else FEELER))
				w = {bones[k]: 1.0} if f > 0.0 or k == 0 else {bones[k - 1]: 0.5, bones[k]: 0.5}
				if k == 0 and f == 0.0:
					w = {"bulb": 1.0}
				bws.append(w)
				rws.append(1.0)
		tipc = pts[-1]
		rp.append(tipc)
		rad.append(r * 0.16)
		cols.append(T.mixc(FEELER, FEELER_TIP, 0.5))
		bws.append({bones[-1]: 1.0})
		rws.append(1.0)
		T.tube(pc, rp, rad, 5, cols, bws, rws, wet=[0.6] * len(rp), phase=rng.random(), caps=(True, True))
		# The filaments: a fan of fine pale hairs off the tip, each curling its own way.
		kd = dirs[-1]
		u0 = kd.cross(up)
		u0 = u0.normalized() if u0.length > 1e-4 else side
		w0 = kd.cross(u0).normalized()
		nf = rng.randint(5, 7)
		for h in range(nf):
			a = math.tau * h / nf + rng.uniform(-0.3, 0.3)
			spread = rng.uniform(0.5, 0.95)
			fd = (kd + (u0 * math.cos(a) + w0 * math.sin(a)) * spread).normalized()
			fl = rng.uniform(0.28, 0.5)
			curl = (u0 * math.cos(a + 1.6) + w0 * math.sin(a + 1.6)) * rng.uniform(0.2, 0.5)
			fp = [tipc + fd * 0.01]
			for m in range(1, 5):
				fp.append(fp[-1] + (fd + curl * (m / 4.0)).normalized() * fl / 4.0)
			T.tube(pc, fp, [r * 0.07, r * 0.055, r * 0.04, r * 0.028, r * 0.015], 3,
				[T.mixc(FEELER, FEELER_TIP, 0.6), FEELER_TIP, FEELER_TIP, FEELER_HAIR, FEELER_HAIR], [{bones[-1]: 1.0}] * 5, [1.0] * 5,
				wet=[0.7] * 5, caps=(False, True))
	T.RECORD[0] = False
	return pc


GUT = (0.2, 0.05, 0.08)          # dark sacs
GUT_HI = (0.42, 0.12, 0.16)
GUT_PURPLE = (0.22, 0.08, 0.2)
NERVE = (0.86, 0.66, 0.58)       # the pale knot
VEIN = (0.5, 0.06, 0.1)


def glass_organs():
	"""THE GLASS HEAD (variant, --head=glass; the Developer 2026-11-13, his blind-observer reference: "a translucent
	sensory head / bulb, where you can see various organs inside and it looks gross"): the bulb's own skin and pits
	drawn in out of sight (glass_hide) and, inside where it was, what a translucent shell (glass_shell: the review
	render's own object) lets you see - a cluster of dark lumpy sacs hanging low, a pale knotted nerve mass at the
	crown, and veins winding up out of the stalk round them and along the inside of the shell. All on the bulb bone."""
	lift = V(0, T.LEG_LIFT, 0)
	C = T.BULB_C + lift
	R0, R1 = T.BULB_R
	pc = Piece("organs", 1.0, T.SURF_SKIN)
	pc.kind = KIND_ROCK
	bw = {"bulb": 1.0}
	rng = random.Random(4242)

	def blob(c, r, col, col2, seed, lumps=0.25, seg=8, rings=6):
		rr = random.Random(seed)
		ids = []
		for j in range(rings + 1):
			ph = math.pi * j / rings
			row = []
			for k in range(seg):
				th = math.tau * k / seg
				d = V(math.sin(ph) * math.cos(th), math.cos(ph), math.sin(ph) * math.sin(th))
				bmp = 1.0 + lumps * (rr.random() - 0.5) * 2.0
				row.append(pc.v(c + d * r * bmp, col if rr.random() > 0.3 else col2, 1.0, 0, 0, 0, 0, 0.8, dict(bw)))
			ids.append(row)
		for j in range(rings):
			for k in range(seg):
				k2 = (k + 1) % seg
				q = (pc.p[ids[j][k]] + pc.p[ids[j + 1][k2]]) * 0.5
				pc.face(ids[j][k], ids[j][k2], ids[j + 1][k2], ids[j + 1][k], out=q - c)

	# The sacs: hanging low and forward, crowded together.
	for i in range(7):
		a = rng.uniform(0, math.tau)
		c = C + V(math.cos(a) * R0 * rng.uniform(0.15, 0.5), -R1 * rng.uniform(0.05, 0.45), math.sin(a) * R0 * rng.uniform(0.15, 0.5))
		blob(c, rng.uniform(0.09, 0.16), GUT if i % 3 else GUT_PURPLE, GUT_HI, 50 + i)
	# The nerve knot: pale lumps packed at the crown.
	for i in range(9):
		c = C + V(rng.uniform(-0.16, 0.16), R1 * rng.uniform(0.3, 0.55), rng.uniform(-0.14, 0.16))
		blob(c, rng.uniform(0.05, 0.085), NERVE, T.mixc(NERVE, VEIN, 0.4), 80 + i, lumps=0.35, seg=6, rings=4)
	# The veins: out of the stalk's top, winding up round the organs and along the inside of the shell.
	root = T.STALK[-1] + lift
	for i in range(8):
		a0 = math.tau * i / 8 + rng.uniform(-0.3, 0.3)
		pts = [root + V(0, 0.02, 0)]
		for m in range(1, 7):
			t = m / 6.0
			el = -1.1 + 2.3 * t
			a = a0 + rng.uniform(-0.35, 0.35) + 0.4 * t
			rad = 0.86 if i % 2 == 0 else rng.uniform(0.35, 0.65)
			d = V(math.cos(a) * math.cos(el), math.sin(el), math.sin(a) * math.cos(el))
			pts.append(C + V(d.x * R0 * rad, d.y * R1 * rad, d.z * R0 * rad))
		T.tube(pc, pts, [0.03, 0.026, 0.022, 0.018, 0.015, 0.011, 0.006], 4, [VEIN] * 7, [dict(bw)] * 7, [1.0] * 7, wet=[0.8] * 7, caps=(True, True))
	return pc


def neck_split(ps):
	"""The long neck bends (the Developer 2026-11-13: "have the neck stalk move around slightly"): its one stalk bone
	split at the middle into stalk (lower) and stalk2 (upper, the bulb now hung off it), the stalk's skin weighted
	between them by its height, so a sway curves the neck rather than swinging it like a pole."""
	lift = V(0, T.LEG_LIFT, 0)
	s0, s1 = T.STALK[0] + lift, T.STALK[-1] + lift
	mid = s0.lerp(s1, 0.5) + (T.STALK[2] + lift - s0.lerp(s1, 0.66)) * 0.5
	h, t, hint, par = T.JOINTS["stalk"]
	T.JOINTS["stalk"] = (h, mid, hint, par)
	T.JOINTS["stalk2"] = (mid, t, hint, "stalk")
	bh, bt, bhint, _bp = T.JOINTS["bulb"]
	T.JOINTS["bulb"] = (bh, bt, bhint, "stalk2")
	span = max(s1.y - s0.y, 1e-3)
	for pc in ps:
		if pc.name != "sensor":
			continue
		for i, w in enumerate(pc.bw):
			ws = w.get("stalk", 0.0)
			if ws <= 0.0:
				continue
			k = max(0.0, min(1.0, (pc.p[i].y - s0.y) / span * 1.6 - 0.3))
			nw = dict(w)
			nw["stalk"] = ws * (1.0 - k)
			nw["stalk2"] = ws * k
			pc.bw[i] = {b: x for b, x in nw.items() if x > 1e-4}


def glass_hide(ps):
	"""The glass head: the bulb's own skin and pits (tank_v2.sensor_piece's, bulb-weighted) drawn in to its middle."""
	C = T.BULB_C + V(0, T.LEG_LIFT, 0)
	for pc in ps:
		if pc.name not in ("sensor", "pits"):
			continue
		for i, w in enumerate(pc.bw):
			if w.get("bulb", 0.0) > 0.99:
				pc.p[i] = C + (pc.p[i] - C) * 0.15


def glass_shell(name="glass_shell"):
	"""The glass head's translucent shell, as its own object for the review renders (the baked mesh can't hold a
	see-through surface: the game's would be a shader matter)."""
	import bpy
	C = T.BULB_C + V(0, T.LEG_LIFT, 0)
	R0, R1 = T.BULB_R
	bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=20, radius=1.0, location=T.BL(C))
	ob = bpy.context.active_object
	ob.name = name
	ob.scale = (R0 * 1.06, R0 * 1.06, R1 * 1.06)  # (Blender's z is up)
	bpy.ops.object.shade_smooth()
	m = bpy.data.materials.new(name)
	m.use_nodes = True
	bs = m.node_tree.nodes["Principled BSDF"]
	bs.inputs["Base Color"].default_value = (0.55, 0.08, 0.08, 1)
	bs.inputs["Roughness"].default_value = 0.08
	bs.inputs["Alpha"].default_value = 0.32
	try:
		bs.inputs["Specular IOR Level"].default_value = 0.8
		bs.inputs["Coat Weight"].default_value = 0.6
	except KeyError:
		pass
	try:
		m.surface_render_method = 'BLENDED'
	except AttributeError:
		m.blend_method = 'BLEND'
	ob.data.materials.append(m)
	return ob


# --- Its teeth gone bad (the Developer 2026-11-13: "make them not perfect, jagged, some sharper and longer etc, yellowed and
# stained and a bit disgusting"): tank_v2's two rows of human teeth (each 6 vertices: root a, m, b then edge a, m, b),
# each tooth then made one of: a FANG (longer, drawn to a point), BROKEN (snapped short, the edge ragged), CROOKED (leant
# and twisted), or worn (a little longer or shorter, its edge uneven); every one yellowed, browned to the root, some
# rotted dark, blood at the gum.
_orig_teeth = T.teeth_piece
YELLOW = (0.74, 0.63, 0.38)
YELLOW_HI = (0.82, 0.74, 0.5)
ROOT_BROWN = (0.36, 0.22, 0.12)
ROT = (0.17, 0.11, 0.07)
GUM_BLOOD = (0.38, 0.07, 0.05)


def alpha_teeth():
	pc = _orig_teeth()
	rng = random.Random(1313)
	n = len(pc.p) // 6
	for t in range(n):
		b0 = t * 6
		sg = 1.0 if t < n // 2 else -1.0  # (the upper row first: its edge below its root)
		root = [pc.p[b0 + i].copy() for i in range(3)]
		edge = [pc.p[b0 + 3 + i].copy() for i in range(3)]
		ln = [(edge[i] - root[i]) for i in range(3)]
		r = rng.random()
		if r < 0.28:  # a fang: longer, to a point
			k = rng.uniform(1.45, 1.9)
			tip = root[1] + ln[1] * k
			edge = [tip.lerp(root[0] + ln[0] * k * 0.55, 0.25), tip, tip.lerp(root[2] + ln[2] * k * 0.55, 0.25)]
		elif r < 0.48:  # broken: snapped short, ragged
			k = rng.uniform(0.35, 0.6)
			edge = [root[i] + ln[i] * (k + rng.uniform(-0.15, 0.15)) for i in range(3)]
		elif r < 0.66:  # crooked: leant over and twisted
			sh = V(rng.uniform(-0.05, 0.05), 0, rng.uniform(-0.03, 0.02))
			edge = [edge[i] + sh + ln[i] * rng.uniform(-0.1, 0.25) for i in range(3)]
		else:  # worn: uneven
			edge = [root[i] + ln[i] * rng.uniform(0.85, 1.25) for i in range(3)]
		for i in range(3):
			pc.p[b0 + 3 + i] = edge[i]
		rot = rng.random() < 0.22
		blood = rng.random() < 0.35
		for i in range(3):
			pc.col[b0 + i] = GUM_BLOOD if blood and i == 1 else (ROT if rot else ROOT_BROWN)
			hi = YELLOW_HI if i == 1 else YELLOW
			pc.col[b0 + 3 + i] = T.mixc(hi, ROT, 0.65) if rot else T.mixc(hi, ROOT_BROWN, rng.uniform(0.0, 0.35))
	return pc


T.teeth_piece = alpha_teeth
T.arm_pieces = alpha_arm
T.live_pieces = alpha_live
T.leg_piece = alpha_leg


SCARS = [((-0.9, 1.9, -0.6), (-0.2, 1.4, -1.05)), ((0.3, 2.0, 0.3), (1.0, 1.4, 0.9)), ((-0.6, 1.2, 1.4), (0.2, 1.7, 1.1)),
	((0.55, 1.6, -0.75), (0.95, 1.05, -0.5))]  # (the Tank-class's own frame, before the lift: the texture's field's)


def tex_shift():
	"""tank_v2_tex colours the body from its muscle field at each texel's point, the field laid out on the Tank-class's
	own lift: the Alpha's longer legs lift it further, so its points are put back down by the difference first."""
	import tank_v2_tex as TX
	if getattr(TX, "_alpha_shift", False):
		return
	orig = TX.body_texels
	dy = T.LEG_LIFT - LIFT0

	def shifted(P, N):
		import numpy as np
		Q = P.copy()
		Q[:, 1] -= dy
		rgb, wet = orig(Q, N)
		# (older and darker than a Tank-class: the hide deepened, a little browner)
		rgb = rgb * np.array([0.7, 0.62, 0.62])
		# (scars: pale raised seams across it, old wounds, each a segment on the body; a dark edge round the pale)
		for a, b in SCARS:
			a = np.array(a)
			b = np.array(b)
			ab = b - a
			t = np.clip(((Q - a) @ ab) / (ab @ ab), 0.0, 1.0)
			d = np.linalg.norm(Q - (a + t[:, None] * ab), axis=1)
			rgb = np.where((d < 0.12)[:, None], rgb * 0.5, rgb)
			rgb = np.where((d < 0.06)[:, None], np.array([0.66, 0.46, 0.4]), rgb)
		return rgb, wet

	TX.body_texels = shifted
	TX.FIELD_DY = dy  # (the GPT flesh tile's fibre layout reads the same field)
	TX.HOOF_GAIN = 1.0  # (its leg ends stay dark)
	TX.ROCK_TILE = True
	TX.TEETH_TILE = "teeth_rot"  # (its yellow crooked teeth: rotten, plaque, decay, blood)  # (the rock-metal tile on its rock parts: pincers, horns, spines, plates, talons)
	lim = TX.limb_texels

	def limbs(*a):
		import numpy as np
		rgb, wet = lim(*a)
		return rgb * np.array([0.72, 0.64, 0.64]), wet  # (the limbs' hide the same older red)

	TX.limb_texels = limbs
	TX._alpha_shift = True


def alpha_views():
	"""The review cameras raised by the Alpha's extra lift and pulled back a quarter (its long shins: the head was cropped)."""
	dy = T.LEG_LIFT - LIFT0
	T.VIEWS["face_head"] = (T.BULB_C + V(0.0, 0.6, -3.6), T.BULB_C + V(0, 0.1, 0), 55)  # (the head and its feelers, close)
	T.VIEWS["face_head_q"] = (T.BULB_C + V(-2.6, 1.0, -2.6), T.BULB_C + V(0, 0.1, 0), 55)
	T.VIEWS["face_neck"] = (T.BULB_C + V(-4.2, 0.0, -5.2), T.BULB_C + V(0, -0.45, 0), 50)  # (the neck and head, swaying)
	for k, (e, a, lens) in list(T.VIEWS.items()):
		a2 = a + V(0, dy, 0)
		e2 = a2 + (e - a) * (1.0 if k.startswith("face") else 1.25)
		T.VIEWS[k] = (e2, a2, lens)


def main():
	import bpy
	import tank_v2_tex as TX
	tex_shift()
	alpha_views()
	bpy.ops.wm.read_factory_settings(use_empty=True)
	m, img = T.build(int(T._arg("--body-tris", "480")), T._arg("--tex"))
	print("TANK ALPHA vertices %d (split), tris %d" % (len(m.p), m.tris()))
	ob = TX.to_object("tank_alpha", m, material=TX.tex_material(img))
	if HEAD == "glass":
		glass_shell()
	rd = T._arg("--render")
	if rd:
		os.makedirs(rd, exist_ok=True)
		vs = T._arg("--views")
		T.render_views(ob, rd, vs.split(",") if vs else None)
	bl = T._arg("--blend")
	if bl:
		os.makedirs(os.path.dirname(bl), exist_ok=True)
		img.pack()
		bpy.ops.wm.save_as_mainfile(filepath=bl)


if __name__ == "__main__":
	main()
