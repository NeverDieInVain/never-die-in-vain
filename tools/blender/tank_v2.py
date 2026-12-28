"""The Tank-class BETA, v2 (2026-10-12): modelled from scratch after the Developer's authority
references (docs/art/beta/refs/tank_ref_herd.webp, tank_ref_anime.webp) and the review of the first
pass (docs/art/beta/critique/tank_r1_gpt.md).

  blender -b --factory-startup --python tools/blender/tank_v2.py -- [--render DIR [--views a,b]] [--blend PATH]

What it is: a heavy grotesque FACE dragging itself forward. The whole front of a low, broad torso-head
is a face: brow fans of flayed muscle sweeping down from the sensor's root to the corners of an
enormous recessed grin of dirty-ivory human teeth, rounded cheek and masseter masses, a heavy
rounded jaw pouch. Off the top, behind the brow, a narrow stalk to a large fleshy oval bulb pitted
with a dozen dark holes. Two long lateral grasping arms (elbows at the brow, forearms forward and
out, a real palm, knuckled fingers, claw tips), six thick-rooted tapering legs in a low ring under
it. Lore red, flayed: an ecorche of crimson muscle bundles, blackened grooves between them, salmon
tendons at the joints.

Modelled in Godot's frame (x its left... +y up, -z its front; metres at full size, 3.5 m class:
Swarm KINDS h), converted to Blender's with vatlib (x, z, y). Each vertex carries, for the game:
  Col      sRGB colour (rgb), a: 1 flesh / 0.2 a corpse's wound (bone, torn tissue)
  part     the shader rig's part (0 body, 1 stalk + bulb, 2 jaw, 4 arm, 5 fingers, 10 + k leg k)
  surf     BetaMeshes.SURF_* (1 muscle/skin, 4 plain, 5 tooth, 6 gum, 7 lip)
  rigw     the shader rig's weight (0 a limb's root .. 1 its tip; the jaw's blend)
  fib      the fibre coordinate (metres across a muscle's fibres: the stripes run along them)
  ten      tendon (0..1), fs fibre strength (0: no striation), crease (0..1), wet (0..1)
and its armature weights (bone groups), for the authored cycles baked to a VAT (see tank_v2_anim).
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import vatlib  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


def _arg(name, default=None):
	return argv[argv.index(name) + 1] if name in argv else default


def V(x, y, z):
	return Vector((x, y, z))


def BL(p):
	"""Godot frame -> Blender (vatlib's convention: a reflection, Blender's front is -Y)."""
	return Vector((p[0], p[2], p[1]))


def smooth(e0, e1, x):
	t = max(0.0, min(1.0, (x - e0) / (e1 - e0))) if e1 != e0 else 0.0
	return t * t * (3.0 - 2.0 * t)


def lerp(a, b, t):
	return a + (b - a) * t


def hash1(n):
	v = math.sin(n * 12.9898) * 43758.5453
	return v - math.floor(v)


def mixc(a, b, t):
	t = max(0.0, min(1.0, t))
	return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


# --- Palette (sRGB; the review's: crimson muscle, scarlet ridges, burgundy recesses) -------------
MUSCLE = (0.56, 0.145, 0.155)    # #8F2528
MUSCLE_HI = (0.72, 0.21, 0.21)   # #B93635
RIDGE = (0.82, 0.33, 0.3)        # #D2554D lit ridges
RECESS = (0.21, 0.067, 0.086)    # #351116 the grooves
RECESS2 = (0.345, 0.09, 0.114)   # #58171D
TENDON = (0.79, 0.5, 0.44)       # #C98070
TENDON2 = (0.83, 0.6, 0.52)
LIP = (0.46, 0.1, 0.11)          # dark wet wine-red
LIP_HI = (0.6, 0.17, 0.17)
GUM = (0.74, 0.5, 0.44)          # restrained yellow-pink
TOOTH = (0.85, 0.82, 0.72)       # #D8D2B7 dirty ivory
TOOTH_OCC = (0.5, 0.34, 0.28)    # brown-maroon at the roots
CAVITY = (0.15, 0.03, 0.04)      # the mouth's inside
if os.environ.get("TANK_DEBUG_COLS"):  # (a diagnostic: the mouth's pieces in loud colours)
	GUM, CAVITY, TOOTH_OCC = (0.0, 0.0, 1.0), (0.0, 1.0, 0.0), (1.0, 0.0, 1.0)
BULB = (0.8, 0.36, 0.34)         # a little brighter, pinker than the body
PIT = (0.11, 0.025, 0.035)       # near-black maroon
PIT_DEEP = (0.012, 0.004, 0.006)  # (inside the pits: nearly pure black)
CLAW = (0.24, 0.08, 0.06)        # dark dried blood
HOOF = (0.035, 0.03, 0.03)       # the legs' hooves: black (the Developer 2026-10-29)
BONE = (0.86, 0.82, 0.72)
GORE = (0.3, 0.02, 0.02)
GORE2 = (0.46, 0.05, 0.04)

SURF_SKIN, SURF_PLAIN, SURF_TOOTH, SURF_GUM, SURF_LIP = 1.0, 4.0, 5.0, 6.0, 7.0


# The rest pose's bones, recorded as the live model is built (tank_v2_anim makes the armature from
# them): name -> (head, tail, roll hint, parent), Godot frame.
JOINTS = {}
RECORD = [False]


def joint(name, h, t, hint, parent):
	if RECORD[0]:
		JOINTS[name] = (Vector(h), Vector(t), Vector(hint), parent)


# --- Pieces ----------------------------------------------------------------------------------------
class Piece:
	"""A bit of mesh in Godot's frame; each vertex with the game's attributes and its bone weights."""

	def __init__(self, name, part=0.0, surf=SURF_SKIN, recalc=True, alpha=1.0):
		self.name = name
		self.part = part
		self.surf = surf
		self.recalc = recalc
		self.alpha = alpha
		self.p, self.col, self.partv, self.surfv = [], [], [], []
		self.rigw, self.fib, self.ten, self.fs, self.cr, self.wet, self.bw = [], [], [], [], [], [], []
		self.f = []

	def v(self, p, col, rigw=0.0, fib=0.0, ten=0.0, fs=1.0, cr=0.0, wet=0.0, bw=None, part=None, surf=None):
		self.p.append(Vector(p))
		self.col.append(tuple(col[:3]))
		self.partv.append(self.part if part is None else part)
		self.surfv.append(self.surf if surf is None else surf)
		self.rigw.append(rigw)
		self.fib.append(fib)
		self.ten.append(ten)
		self.fs.append(fs)
		self.cr.append(cr)
		self.wet.append(wet)
		self.bw.append(bw or {"body": 1.0})
		return len(self.p) - 1

	def face(self, *ids, out=None):
		if out is not None:
			n = (self.p[ids[1]] - self.p[ids[0]]).cross(self.p[ids[2]] - self.p[ids[0]])
			if n.dot(out) < 0.0:
				ids = tuple(reversed(ids))
		self.f.append(tuple(ids))

	def tris(self):
		return sum(len(f) - 2 for f in self.f)


def orient(pc):
	"""Every face turned outward (CCW seen from outside, in Godot's frame)."""
	if not pc.recalc or not pc.f:
		return
	bm = bmesh.new()
	vs = [bm.verts.new(p) for p in pc.p]
	fl = []
	for f in pc.f:
		try:
			fl.append(bm.faces.new([vs[i] for i in f]))
		except ValueError:
			fl.append(None)
	bm.verts.index_update()
	bmesh.ops.recalc_face_normals(bm, faces=[f for f in fl if f is not None])
	pc.f = [tuple(v.index for v in f.verts) if f is not None else of for f, of in zip(fl, pc.f)]
	bm.free()


def ring_frame(t, prev_u, ref):
	if prev_u is not None:
		u = prev_u - t * prev_u.dot(t)
		if u.length > 1e-5:
			u.normalize()
			return u, u.cross(t).normalized()
	u = t.cross(ref)
	if u.length < 1e-5:
		u = t.cross(V(1, 0, 0))
	u.normalize()
	return u, u.cross(t).normalized()


def tube(pc, pts, radii, sides, cols, bws, rigws, ys=None, ref=None, ten=None, wet=None, fs=1.0, cap1=None, phase=0.0, bulge=None, caps=(False, False)):
	"""A closed tube through pts, `sides` round (no seam), radius radii[i] (x ys[i] along the
	ring's `ref` side: a flattened palm). cols[i]: a colour or a list round the ring. bws[i] bone
	weights, rigws[i] the shader rig weight. fib: across the tube's length (round it, unwrapped
	per ring side: stripes along the limb). cap1: a tip (point) past the last ring, (pos, colour)."""
	rings = []
	n = len(pts)
	pu = None
	for i in range(n):
		if i == 0:
			t = pts[1] - pts[0]
		elif i == n - 1:
			t = pts[i] - pts[i - 1]
		else:
			t = (pts[i] - pts[i - 1]).normalized() + (pts[i + 1] - pts[i]).normalized()
		t.normalize()
		u, vv = ring_frame(t, pu, ref if ref is not None else (V(0, 1, 0) if abs(t.y) < 0.9 else V(0, 0, 1)))
		pu = u
		sy = ys[i] if ys is not None else 1.0
		ring = []
		for k in range(sides):
			a = math.tau * (k + phase) / sides
			off = u * math.cos(a) + vv * (math.sin(a) * sy)
			c = cols[i] if isinstance(cols[i][0], float) else cols[i][k % len(cols[i])]
			r = radii[i]
			if bulge is not None and bulge[i] is not None:
				bd, ba = bulge[i]
				r *= 1.0 + ba * max(0.0, off.normalized().dot(bd.normalized())) ** 1.5
			p = pts[i] + off * r
			# (fibre coordinate: the point's offset along the ring's u and v, so stripes run along the tube)
			fib = (off.dot(u) * 0.7 + off.dot(vv) * 0.7) * radii[i] + i * 0.0
			ring.append(pc.v(p, c, rigws[i], fib, ten[i] if ten else 0.0, fs, 0.0, wet[i] if wet else 0.0, dict(bws[i])))
		rings.append(ring)
	for i in range(n - 1):
		for k in range(sides):
			k2 = (k + 1) % sides
			pc.face(rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k])
	# (closed ends: an open tube end showed its black inside where one piece meets the next - the
	# wrists, the knuckles, the sensor's stalk: the Developer 2026-10-17)
	for end, on in ((0, caps[0]), (n - 1, caps[1])):
		if not on:
			continue
		c = cols[end] if isinstance(cols[end][0], float) else cols[end][0]
		ctr = pc.v(pts[end], c, rigws[end], 0.0, 0.0, fs, 0.0, wet[end] if wet else 0.0, dict(bws[end]))
		for k in range(sides):
			k2 = (k + 1) % sides
			if end == 0:
				pc.face(rings[0][k2], rings[0][k], ctr)
			else:
				pc.face(rings[-1][k], rings[-1][k2], ctr)
	if cap1 is not None:
		tip = pc.v(cap1[0], cap1[1], rigws[-1], 0.0, 0.0, 0.0, 0.0, 0.2, dict(bws[-1]))
		for k in range(sides):
			pc.face(rings[-1][k], rings[-1][(k + 1) % sides], tip)
	return rings


def cone(pc, base, tip, r, sides, col, bw, rigw, wet=0.15):
	ax = (tip - base).normalized()
	u, vv = ring_frame(ax, None, V(0, 1, 0) if abs(ax.y) < 0.9 else V(0, 0, 1))
	ring = [pc.v(base + (u * math.cos(math.tau * k / sides) + vv * math.sin(math.tau * k / sides)) * r, col, rigw, 0, 0, 0, 0, wet, dict(bw)) for k in range(sides)]
	t = pc.v(tip, col, rigw, 0, 0, 0, 0, wet, dict(bw))
	for k in range(sides):
		pc.face(ring[k], ring[(k + 1) % sides], t)


# --- The body: base form + flayed muscle relief --------------------------------------------------------
MOUTH = V(0.0, 1.08, -1.08)   # the grin's centre (its bite line at the middle)
MOUTH_W = 0.82                # half its width (~61 % of the body's)
MOUTH_SMILE = 0.12            # the corners up this much
MOUTH_BACK = 0.44             # and back this much (round the face)
JAW_HINGE = V(0.0, 1.22, -0.5)  # (y, z: the jaw swings about the x axis through here, behind the grin's corners)

# (centre, long axis, (r along it, r across in the face, r in depth)); well-blended masses
FORM = [
	(V(0, 1.42, 0.22), V(0, 1, 0), (0.82, 1.2, 0.98)),       # the torso-head
	(V(0, 1.84, -0.34), V(1, 0, 0), (1.08, 0.4, 0.6)),       # the brow: the widest
	(V(0, 0.82, -0.44), V(1, 0, 0), (0.8, 0.5, 0.6)),        # the jaw's pouch, rounded, narrower
	(V(-0.7, 1.12, -0.62), V(0, 1, 0), (0.42, 0.42, 0.42)),  # the cheeks
	(V(0.7, 1.12, -0.62), V(0, 1, 0), (0.42, 0.42, 0.42)),
	(V(-1.12, 1.74, -0.1), V(0, 1, 0), (0.4, 0.4, 0.4)),     # the arms' roots
	(V(1.12, 1.74, -0.1), V(0, 1, 0), (0.4, 0.4, 0.4)),
	(V(0, 1.22, 0.85), V(1, 0, 0), (0.8, 0.55, 0.6)),        # the haunch
	(V(0, 2.12, -0.1), V(0, 1, 0), (0.3, 0.3, 0.32)),        # the stalk's root
	(V(-0.42, 1.62, -0.92), V(-0.86, 0.5, 0), (0.5, 0.17, 0.26)),  # the brow ridges: a V, a scowl
	(V(0.42, 1.62, -0.92), V(0.86, 0.5, 0), (0.5, 0.17, 0.26)),
	(V(-0.74, 1.3, -0.84), V(0.3, 1, 0), (0.3, 0.3, 0.3)),   # the cheeks pushing up under them
	(V(0.74, 1.3, -0.84), V(-0.3, 1, 0), (0.3, 0.3, 0.3)),
]
SLOT = (MOUTH + V(0, 0.0, 0.2), V(1, 0, 0), (0.9, 0.2, 0.55))  # (negative: the grin cut deep into the face)

MUSCLES = []  # (name, centre, fibre axis, across, normal, (r along, r across), h, tone, tendon, tendon end)


def _m(name, c, a, r, h, nv, tone=0.0, ten=0.0, tend=0.0, mirror=True):
	def one(sx, nm):
		n_ = V(nv[0] * sx, nv[1], nv[2]).normalized()
		a_ = V(a[0] * sx, a[1], a[2])
		a_ = (a_ - n_ * a_.dot(n_)).normalized()
		u_ = n_.cross(a_).normalized()
		MUSCLES.append((nm, V(c[0] * sx, c[1], c[2]), a_, u_, n_, r, h, tone, ten, tend))
	if mirror and abs(c[0]) > 1e-4:
		one(-1.0, name + "_l")
		one(1.0, name + "_r")
	else:
		one(1.0, name)


# The brow fans: four bundles a side sweeping from the sensor's root down and out to the grin's
# corners and the cheeks (the inner ones thick and steep, framing the stalk).
for i in range(3):
	s0 = V(0.06 + 0.16 * i, 2.16 - 0.05 * i, -0.52 - 0.07 * i)
	e0 = V(0.2 + 0.26 * i, 1.66 + 0.1 * i, -1.0 + 0.16 * i)
	c = (s0 + e0) * 0.5
	d = e0 - s0
	_m("browfan%d" % i, tuple(c), tuple(d), (d.length * 0.55, 0.14 + 0.015 * i), 0.1 - 0.012 * i, (0.25 + 0.25 * i, 0.45, -1), 0.08 - 0.04 * i, 0.55, -1.0)
_m("brow", (0.4, 1.62, -1.06), (0.86, 0.5, 0), (0.48, 0.13), 0.14, (0.2, 0.35, -1), 0.14, 0.6, 1.0)
_m("corrugator", (0.16, 1.56, -1.12), (0.4, 0.92, 0), (0.2, 0.07), 0.08, (0.1, 0.2, -1), 0.05, 0.3, -1.0)
_m("levator", (0, 1.37, -1.08), (1, 0, 0), (0.22, 0.12), 0.05, (0, 0, -1), -0.05)
_m("cheek", (0.8, 1.16, -0.9), (0.3, 1, 0), (0.42, 0.32), 0.2, (0.6, 0.1, -1), 0.12)
_m("masseter", (1.12, 1.18, -0.4), (0.1, 1, 0.2), (0.4, 0.26), 0.17, (1, 0, -0.3), -0.02, 0.3, 1.0)
_m("mentalis", (0, 0.68, -0.92), (0, 1, 0), (0.32, 0.4), 0.16, (0, -0.4, -1), 0.06)
_m("depressor", (0.46, 0.78, -0.98), (0.5, -0.85, 0), (0.28, 0.12), 0.06, (0.2, -0.2, -1), 0.0)
_m("deltoid", (1.22, 1.82, -0.1), (1, -0.2, -0.2), (0.36, 0.3), 0.2, (1, 0.5, -0.2), 0.1)
_m("trap", (0.52, 2.1, 0.25), (-0.5, 0.8, 0.3), (0.45, 0.22), 0.14, (0.3, 1, 0.3), 0.0)
_m("sterno", (0.2, 2.06, -0.3), (-0.2, 1, 0.3), (0.26, 0.09), 0.05, (0.2, 0.4, -1), -0.03, 0.3, 1.0)
_m("erector", (0.3, 1.45, 1.08), (0, 1, 0.2), (0.55, 0.17), 0.08, (0.2, 0, 1), -0.04)
_m("haunch", (0, 0.92, 1.1), (1, 0, 0), (0.5, 0.33), 0.1, (0, -0.2, 1), -0.06)
for i in range(3):
	_m("serratus%d" % i, (1.2, 1.0 + 0.24 * i, 0.15 + 0.13 * i), (0.15, 0.25, 1), (0.28, 0.08), 0.05, (1, 0, 0.2), -0.04 * i)
_m("lat", (0.9, 1.45, 0.78), (0.3, 1, 0.2), (0.5, 0.25), 0.08, (0.7, 0, 0.7), -0.06)

ORBIC_H = 0.1


def _frame(a):
	u = a.cross(V(0, 0, -1))
	if u.length < 1e-4:
		u = a.cross(V(0, 1, 0))
	u.normalize()
	return a, u, u.cross(a).normalized()


MB_K = 0.564  # (a metaball ellipsoid of size 1, radius 1, comes out 0.564 m: measured)


def build_form(res=0.03):
	mb = bpy.data.metaballs.new("tank_form")
	mb.resolution = res
	mb.render_resolution = res
	mb.threshold = 0.6
	ob = bpy.data.objects.new("tank_form", mb)
	bpy.context.scene.collection.objects.link(ob)

	def add(c, a, r, neg=False, stiff=2.0):
		a_, u, vv = _frame(a)
		m = Matrix((BL(u), BL(a_), BL(vv))).transposed()
		if m.determinant() < 0:
			m = Matrix((BL(-u), BL(a_), BL(vv))).transposed()
		e = mb.elements.new(type='ELLIPSOID')
		e.co = BL(c)
		e.radius = 1.0
		e.size_x, e.size_y, e.size_z = r[1] / MB_K, r[0] / MB_K, r[2] / MB_K
		e.rotation = m.to_quaternion()
		e.stiffness = stiff
		e.use_negative = neg

	for (c, a, r) in FORM:
		add(c, a, r)
	add(SLOT[0], SLOT[1], SLOT[2], neg=True, stiff=4.0)
	dg = bpy.context.evaluated_depsgraph_get()
	me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
	bpy.data.objects.remove(ob)
	# (a metaball comes out as loose faces: weld it into one surface, so it has smooth normals)
	bm = bmesh.new()
	bm.from_mesh(me)
	bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.0008)
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
	bm.normal_update()
	bm.to_mesh(me)
	bm.free()
	me.update()
	return me


def _bump(p, m):
	_nm, c, a, u, n, r, h, _t, _te, _td = m
	d = p - c
	x = d.dot(a) / r[0]
	q = x * x + (d.dot(u) / r[1]) ** 2 + (d.dot(n) / 0.42) ** 2
	if q >= 1.0:
		return 0.0, q, x
	return h * (1.0 - q) ** 2, q, x


def _orbic(p):
	if p.z > MOUTH.z + 0.6:
		return 0.0, 9.0
	x = p.x / (MOUTH_W + 0.12)
	yb = MOUTH.y + MOUTH_SMILE * min(x * x, 1.0)
	e = math.sqrt(x * x + ((p.y - yb) / 0.3) ** 2)
	t = (e - 1.08) / 0.3
	if abs(t) >= 1.0:
		return 0.0, e
	return ORBIC_H * (1.0 - t * t) ** 2, e


def _owner(p):
	"""(muscle index, -1 the ring round the grin, None bare; its swell; q; along; groove 0..1)"""
	best = (0.0, None, 9.0, 0.0)
	second = 0.0
	for i, m in enumerate(MUSCLES):
		b, q, x = _bump(p, m)
		if b > best[0]:
			second = best[0]
			best = (b, i, q, x)
		elif b > second:
			second = b
	ob, oe = _orbic(p)
	if ob > best[0]:
		second = best[0]
		best = (ob, -1, abs(oe - 1.08) / 0.3, 0.0)
	elif ob > second:
		second = ob
	g = second / best[0] if best[0] > 1e-6 else 1.0
	return best[1], best[0], best[2], best[3], g


def jaw_weight(p):
	return smooth(MOUTH.y + 0.04, MOUTH.y - 0.09, p.y) * smooth(0.0, -0.7, p.z) * (1.0 - 0.5 * min(abs(p.x) / 1.0, 1.0) ** 2)


def body_piece(target=480, groove=0.045, corpse=False):
	me = build_form()
	nrm = [v.normal.copy() for v in me.vertices]  # (read first: they're recomputed as the points move)
	cos = [v.co.copy() for v in me.vertices]
	for i, co in enumerate(cos):
		p = Vector((co.x, co.z, co.y))
		mi, b, q, x, g = _owner(p)
		d = b - groove * smooth(0.7, 0.98, g) - (0.02 if mi is None else 0.0)
		# (the middle of the brow, between the V ridges: the grooves there met in sharp folds that the
		# cut left as two dark slits - the Developer 2026-10-17 - eased out)
		fz = smooth(0.45, 0.15, abs(p.x)) * smooth(1.2, 1.4, p.y) * smooth(2.1, 1.9, p.y) * smooth(-0.5, -0.8, p.z)
		d = d * (1.0 - 0.85 * fz) if d < 0.0 else d
		me.vertices[i].co = co + nrm[i] * d
	me.update()
	ob = bpy.data.objects.new("form_hi", me)
	bpy.context.scene.collection.objects.link(ob)
	# A voxel remesh first (one clean even skin: the collapse decimator keeps its swells round,
	# where straight off the metaball's marching cubes it leaves flat planes), then down to budget.
	vm = ob.modifiers.new("vox", 'REMESH')
	vm.mode = 'VOXEL'
	vm.voxel_size = 0.025
	dg = bpy.context.evaluated_depsgraph_get()
	vme = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
	ob.modifiers.remove(vm)
	ob.data = vme
	nt = sum(len(pl.vertices) - 2 for pl in vme.polygons)
	mod = ob.modifiers.new("dec", 'DECIMATE')
	mod.ratio = min(1.0, target / max(nt, 1))
	mod.use_symmetry = True
	mod.symmetry_axis = 'X'
	mod.use_collapse_triangulate = True
	bpy.context.view_layer.update()
	dg = bpy.context.evaluated_depsgraph_get()
	lo = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
	bm = bmesh.new()
	bm.from_mesh(lo)
	bmesh.ops.triangulate(bm, faces=bm.faces[:])
	bm.verts.ensure_lookup_table()
	pc = Piece("body", 0.0, SURF_SKIN)
	for bv in bm.verts:
		p = Vector((bv.co.x, bv.co.z, bv.co.y))
		mi, b, q, x, g = _owner(p)
		cr = smooth(0.74, 0.98, g) if mi is not None else 0.35
		tn = 0.0
		if mi is None:
			col = mixc(MUSCLE, RECESS2, 0.4)
			fib = p.x
		elif mi == -1:
			col = mixc(MUSCLE, MUSCLE_HI, 0.6 * (1.0 - q))
			fib = _orbic(p)[1] * 0.4
		else:
			_nm, c, a, u, n, r, h, tone, ten, tend = MUSCLES[mi]
			sw = 1.0 - q
			col = mixc(MUSCLE, MUSCLE_HI, 0.25 + 0.75 * sw + tone * 3.0)
			col = mixc(col, RIDGE, smooth(0.55, 0.95, sw) * 0.55)
			fib = p.dot(u)
			if ten > 0.0:
				tn = ten * (smooth(0.45, 0.9, x * tend) if tend != 0.0 else smooth(0.4, 0.9, q))
		col = mixc(col, RECESS, cr * 0.85)
		tn *= 1.0 - cr
		col = mixc(col, TENDON, tn * 0.75)
		sd = p - SLOT[0]
		inside = (sd.x / (SLOT[2][0] + 0.05)) ** 2 + (sd.y / (SLOT[2][1] + 0.1)) ** 2 + (sd.z / (SLOT[2][2] + 0.05)) ** 2
		mouth_in = 1.0 - smooth(0.7, 1.15, inside)
		col = mixc(col, CAVITY, mouth_in)
		col = mixc(col, RECESS2, smooth(0.95, 0.3, p.y) * 0.45)  # (underneath, in shadow)
		jw = 0.0 if corpse else jaw_weight(p)
		part = 2.0 if jw > 0.001 else 0.0
		bw = {"body": 1.0 - jw}
		if jw > 0.0:
			bw["jaw"] = jw
		pc.v(p, col, jw, fib, tn, 1.0 - mouth_in, cr, 0.25 * tn + 0.2 * mouth_in, bw, part=part)
	for f in bm.faces:
		pc.face(*[v.index for v in f.verts])
	bm.free()
	bpy.data.objects.remove(ob)
	bpy.data.meshes.remove(me)
	bpy.data.meshes.remove(lo)
	unfold(pc)
	return pc


def unfold(pc, rounds=12):
	"""The decimator (mirrored on x) leaves a few faces folded over backwards, mostly down the middle: drawn they're
	dark slivers - the one across the brow's middle (the Developer 2026-11-13, circled: "glitchy bit"). A face that
	faces against its corners' normals has its corners eased toward their neighbours' middle until none is left."""
	orient(pc)
	nb = [set() for _ in pc.p]
	for f in pc.f:
		for i in f:
			nb[i].update(j for j in f if j != i)
	for _ in range(rounds):
		vn = [V(0, 0, 0) for _ in pc.p]
		fn = []
		for f in pc.f:
			a, b, c = pc.p[f[0]], pc.p[f[1]], pc.p[f[2]]
			n = (b - a).cross(c - a)
			fn.append(n)
			for i in f:
				vn[i] += n
		bad = set()
		for fi, f in enumerate(pc.f):
			n = fn[fi]
			avg = V(0, 0, 0)
			for i in f:
				if vn[i].length > 1e-9:
					avg += vn[i].normalized()
			if n.length < 1e-9 or avg.length < 1e-9 or n.normalized().dot(avg.normalized()) < 0.2:
				bad.update(f)
		if not bad:
			break
		new = {}
		for i in bad:
			if nb[i]:
				m = sum((pc.p[j] for j in nb[i]), V(0, 0, 0)) / len(nb[i])
				new[i] = pc.p[i].lerp(m, 0.6)
		for i, q in new.items():
			pc.p[i] = q
	print("TANK body unfold: %d folded corners left" % len(bad))


# --- The grin ----------------------------------------------------------------------------------------------
def arch(t, dz=0.0, dy=0.0):
	a = t * 1.2
	x = MOUTH_W * math.sin(a) / math.sin(1.2)
	z = MOUTH.z + MOUTH_BACK * (1.0 - math.cos(a)) / (1.0 - math.cos(1.2)) + dz
	return V(x, MOUTH.y + MOUTH_SMILE * t * t + dy, z)


def jaw_w(t):
	return 1.0 - 0.45 * t * t


def _jbw(w):
	return {"jaw": w, "body": 1.0 - w} if w < 0.999 else {"jaw": 1.0}


N_TEETH = 12


def teeth_piece():
	"""Two rows of human teeth set back in the cut: each tooth a domed front (3 across, root and
	tip), its own width / length / lean, browned at the root; following the arch into perspective."""
	pc = Piece("teeth", 0.0, SURF_TOOTH, recalc=False)
	for up in (True, False):
		sg = 1.0 if up else -1.0
		hb = 0.19 if up else 0.16
		ws = [0.85 + 0.3 * hash1(i * 3.1 + (0 if up else 50)) for i in range(N_TEETH)]
		tot = sum(ws)
		t0 = -1.0
		for i in range(N_TEETH):
			t1 = t0 + 2.0 * ws[i] / tot
			tc = (t0 + t1) * 0.5
			sd = i * 7 + (0 if up else 91)
			hh = hb * (1.0 - 0.3 * tc * tc) * (0.95 + 0.1 * hash1(sd + 1))
			lean = (hash1(sd + 2) - 0.5) * 0.01
			drop = (hash1(sd + 3) - 0.5) * 0.008
			jw = 0.0 if up else jaw_w(tc)
			part = 0.0 if up else 2.0
			bw = {"body": 1.0} if up else _jbw(jw)
			dz = 0.0 if up else 0.018  # (an overbite: the lower row just behind the upper)
			a = arch(t0 + 0.004, dz)
			b = arch(t1 - 0.004, dz)
			m = arch(tc, dz - 0.022)
			y0 = sg * hh  # (the roots, up in the gum)
			y1 = -sg * 0.004 + drop * 0.3  # (the biting edge, on the bite line)
			out = (m - MOUTH - V(0, 0, 0.8)).normalized()
			vs = []
			for row, (yy, cz) in enumerate(((y0, 0.012), (y1, 0.02))):
				for col_i, (pp, cc) in enumerate(((a, TOOTH_OCC if row == 0 else mixc(TOOTH, TOOTH_OCC, 0.4)), (m, mixc(TOOTH, TOOTH_OCC, 0.6) if row == 0 else TOOTH), (b, TOOTH_OCC if row == 0 else mixc(TOOTH, TOOTH_OCC, 0.4)))):
					q = pp + V(lean * (row - 0.5) * 2.0, yy, cz * row)
					vs.append(pc.v(q, cc, jw, 0, 0, 0, 0, 0.7, dict(bw), part=part))
			pc.face(vs[0], vs[1], vs[4], vs[3], out=out)
			pc.face(vs[1], vs[2], vs[5], vs[4], out=out)
			t0 = t1
	return pc


def mouth_inside_piece():
	"""The cut's inside: the dark maroon cavity behind the teeth (static), a gum strip over each row."""
	pc = Piece("cavity", 0.0, SURF_GUM, recalc=False)
	seg = 6
	for k in range(seg):
		t0 = -1.0 + 2.0 * k / seg
		t1 = t0 + 2.0 / seg
		a, b = arch(t0, 0.09), arch(t1, 0.09)
		i0 = pc.v(a + V(0, 0.3, 0), CAVITY, 0, 0, 0, 0, 0, 0.5)
		i1 = pc.v(b + V(0, 0.3, 0), CAVITY, 0, 0, 0, 0, 0, 0.5)
		# (its lower edge goes with the jaw: the throat stretching open behind the lower teeth)
		i2 = pc.v(b + V(0, -0.6, 0.06), CAVITY, jaw_w(t1), 0, 0, 0, 0, 0.5, _jbw(jaw_w(t1)), part=2.0)
		i3 = pc.v(a + V(0, -0.6, 0.06), CAVITY, jaw_w(t0), 0, 0, 0, 0, 0.5, _jbw(jaw_w(t0)), part=2.0)
		pc.face(i0, i1, i2, i3, out=V(0, 0, -1))
	# gums: over the upper teeth's roots, under the lower's
	for up in (True, False):
		sg = 1.0 if up else -1.0
		for k in range(seg):
			t0 = -1.0 + 2.0 * k / seg
			t1 = t0 + 2.0 / seg
			w0 = 0.0 if up else jaw_w(t0)
			w1 = 0.0 if up else jaw_w(t1)
			part = 0.0 if up else 2.0
			gz = 0.012 if up else 0.05  # (behind its row of teeth all along: the lower row sits 0.018 back)
			a, b = arch(t0, gz), arch(t1, gz)
			g0 = 0.17 if up else 0.14
			ids = [pc.v(a + V(0, sg * g0, 0), GUM, w0, 0, 0, 0, 0, 0.8, _jbw(w0) if not up else None, part=part),
				pc.v(b + V(0, sg * g0, 0), GUM, w1, 0, 0, 0, 0, 0.8, _jbw(w1) if not up else None, part=part),
				pc.v(b + V(0, sg * (g0 + 0.08), 0.03), mixc(GUM, LIP, 0.5), w1, 0, 0, 0, 0, 0.8, _jbw(w1) if not up else None, part=part),
				pc.v(a + V(0, sg * (g0 + 0.08), 0.03), mixc(GUM, LIP, 0.5), w0, 0, 0, 0, 0, 0.8, _jbw(w0) if not up else None, part=part)]
			pc.face(*ids, out=V(0, 0, -1))
	return pc


def lips_piece():
	"""Thick wet lips round the cut, thickest at the corners (compressed there, ending in creases)."""
	pcs = []
	for up in (True, False):
		sg = 1.0 if up else -1.0
		pc = Piece("lip_up" if up else "lip_lo", 0.0 if up else 2.0, SURF_LIP)
		n = 9
		pts, radii, ws, bws, cols = [], [], [], [], []
		for k in range(n):
			t = -1.04 + 2.08 * k / (n - 1)
			at = abs(t) / 1.04
			pts.append(arch(t, -0.05 + 0.03 * at, sg * (0.2 + 0.03 * (1.0 - at)) * (1.0 - 0.3 * at ** 3)))
			radii.append((0.075 if up else 0.07) * (1.0 - 0.35 * at * at) + 0.035 * at ** 4)
			w = 0.0 if up else jaw_w(min(abs(t), 1.0))
			ws.append(w)
			bws.append({"body": 1.0} if up else _jbw(w))
			cols.append([MUSCLE_HI, LIP, mixc(LIP, CAVITY, 0.5), mixc(LIP, MUSCLE, 0.5)])
		tube(pc, pts, radii, 4, cols, bws, ws, ys=[0.38] * n, ref=V(0, 0, -1), wet=[0.9] * n, phase=0.5)
		for i, p in enumerate(pc.p):
			pc.fib[i] = (p - MOUTH).length * 0.6  # (fibres round the mouth)
		pcs.append(pc)
	return pcs


# --- The sensor ------------------------------------------------------------------------------------------
STALK = [V(0, 2.0, -0.16), V(0, 2.2, -0.22), V(0, 2.36, -0.27), V(0, 2.46, -0.3)]
BULB_C = V(0, 2.92, -0.36)
BULB_R = (0.44, 0.5)   # (across, up: an oval, a little teardrop)
PITS = 12


def sensor_piece(xf=None, spots=PITS):
	pc = Piece("sensor", 1.0, SURF_SKIN)
	joint("stalk", STALK[0], STALK[-1], V(0, 0, -1), "body")
	joint("bulb", STALK[-1], BULB_C + V(0, BULB_R[1], 0), V(0, 0, -1), "stalk")
	sb = lambda w: {"stalk": 1.0 - w, "bulb": w} if w > 0.001 else {"stalk": 1.0}
	tube(pc, [STALK[0] - V(0, 0.18, -0.04)] + STALK[1:] + [STALK[-1] + V(0, 0.14, -0.03)], [0.26, 0.2, 0.19, 0.22, 0.2], 6,
		[MUSCLE, MUSCLE_HI, MUSCLE, MUSCLE, MUSCLE], [sb(0), sb(0), sb(0.3), sb(0.8), sb(1.0)],
		[0.0, 0.3, 0.6, 0.8, 0.9], ten=[0.0, 0.0, 0.3, 0.5, 0.5], caps=(True, True))
	seg, rows = 10, 7
	rr = []
	for j in range(1, rows):
		ph = math.pi * j / rows
		row = []
		for k in range(seg):
			th = math.tau * (k + 0.5 * (j % 2)) / seg
			d = V(math.sin(ph) * math.cos(th), math.cos(ph), math.sin(ph) * math.sin(th))
			tear = 1.0 - 0.18 * smooth(0.0, -1.0, d.y)  # (narrower below: a teardrop)
			p = BULB_C + V(d.x * BULB_R[0] * tear, d.y * BULB_R[1], d.z * BULB_R[0] * tear)
			col = mixc(BULB, MUSCLE, 0.35 * smooth(0.2, -0.9, d.y) + 0.15 * hash1(j * 11 + k))
			row.append(pc.v(p, col, 1.0, th * 0.3, 0.0, 0.5, 0, 0.6, {"bulb": 1.0}))
		rr.append(row)
	top = pc.v(BULB_C + V(0, BULB_R[1], 0), BULB, 1.0, 0, 0, 0.5, 0, 0.6, {"bulb": 1.0})
	bot = pc.v(BULB_C - V(0, BULB_R[1], 0), MUSCLE, 1.0, 0, 0, 0.5, 0, 0.6, {"bulb": 1.0})
	for k in range(seg):
		pc.face(rr[0][k], rr[0][(k + 1) % seg], top)
		pc.face(rr[-1][k], rr[-1][(k + 1) % seg], bot)
	for j in range(len(rr) - 1):
		A, Bv = rr[j], rr[j + 1]
		for k in range(seg):
			k1 = (k + 1) % seg
			if j % 2 == 0:
				pc.face(A[k], A[k1], Bv[k])
				pc.face(Bv[k], A[k1], Bv[k1])
			else:
				pc.face(Bv[k], Bv[k1], A[k])
				pc.face(A[k], Bv[k1], A[k1])
	pits = Piece("pits", 1.0, SURF_PLAIN, recalc=False)
	# A dozen pits of varied size over the front, top and sides: near-black maroon discs.
	placed = []
	n_try = 60
	for i in range(n_try):
		y = 1.0 - 2.0 * (i + 0.5) / n_try
		rr_ = math.sqrt(max(0.0, 1.0 - y * y))
		th = i * 2.39996 + 0.7
		d = V(rr_ * math.cos(th), y, rr_ * math.sin(th))
		if d.z > 0.25 or d.y < -0.5 or d.y > 0.93:  # (the front, top and sides)
			continue
		if hash1(i * 7.7) < 0.25:  # (irregular: not every slot)
			continue
		placed.append((d, 0.06 + 0.04 * hash1(i * 3.9)))
	placed = placed[:spots]
	for d, r in placed:
		tear = 1.0 - 0.18 * smooth(0.0, -1.0, d.y)
		n = V(d.x / (BULB_R[0] * tear), d.y / BULB_R[1], d.z / (BULB_R[0] * tear)).normalized()
		c = BULB_C + V(d.x * BULB_R[0] * tear, d.y * BULB_R[1], d.z * BULB_R[0] * tear)
		u, vv = ring_frame(n, None, V(0, 1, 0) if abs(n.y) < 0.9 else V(1, 0, 0))
		# (the Developer 2026-11-13: "improve the sensor stalks so they actually stick to the head with some depth, and keep
		# them very black to stand out" - they were flat pentagons laid on the bulb) Each pit a crater: its outer ring sunk
		# into the bulb's skin, a dark lip raised round it, and inside the lip a very black hollow whose floor sits low,
		# so it reads as a hole in the head.
		sides = 7
		rings = []
		for ring_k, (rr_k, h, col) in enumerate(((1.45, -0.012, mixc(BULB, PIT, 0.55)), (1.0, 0.04, mixc(PIT, MUSCLE, 0.35)), (0.72, 0.022, PIT_DEEP), (0.42, 0.006, PIT_DEEP))):
			ring = []
			for k in range(sides):
				a = math.tau * k / sides + hash1(r * 77) * 3.0
				rk = r * rr_k * (0.88 + 0.24 * hash1(k * 5.3 + r * 91))
				ring.append(pits.v(c + (u * math.cos(a) + vv * math.sin(a)) * rk + n * h, col, 1.0, 0, 0, 0, 0, 0.5 if ring_k > 1 else 0.3, {"bulb": 1.0}))
			rings.append(ring)
		for j in range(len(rings) - 1):
			A, Bn = rings[j], rings[j + 1]
			for k in range(sides):
				k2 = (k + 1) % sides
				pits.face(A[k], A[k2], Bn[k2], Bn[k], out=n)
		ctr = pits.v(c + n * 0.003, PIT_DEEP, 1.0, 0, 0, 0, 0, 0.5, {"bulb": 1.0})
		for k in range(sides):
			pits.face(rings[-1][k], rings[-1][(k + 1) % sides], ctr, out=n)
	return [pc, pits]


# --- Arms: long, lateral, grasping ----------------------------------------------------------------------------
SHOULDER = V(1.14, 1.98, -0.3)
ELBOW = V(1.72, 2.78, -0.98)  # (raised up and over, then forward: the hands well ahead of the front legs, framing the face)
WRIST = V(1.32, 2.0, -1.92)
KNUCKLE = V(1.16, 1.7, -2.24)


def _chain_w(bones, ts, t):
	"""Bone weights at fraction t along a chain whose bone i spans ts[i]..ts[i+1]: blended at joints."""
	for i in range(len(bones)):
		if t <= ts[i + 1] or i == len(bones) - 1:
			w = {bones[i]: 1.0}
			blend = 0.06
			if i + 1 < len(bones) and t > ts[i + 1] - blend:
				k = smooth(ts[i + 1] - blend, ts[i + 1] + blend, t)
				w = {bones[i]: 1.0 - k, bones[i + 1]: k}
			if i > 0 and t < ts[i] + blend:
				k = smooth(ts[i] - blend, ts[i] + blend, t)
				w = {bones[i - 1]: 1.0 - k, bones[i]: k}
			return {b: x for b, x in w.items() if x > 0.001}
	return {bones[-1]: 1.0}


def arm_pieces(side, sh=None, el=None, wr=None, kn=None, curl=0.0, hand=True, tag=True):
	sx = "L" if side > 0 else "R"
	m = lambda p: V(p.x * side, p.y, p.z)
	sh = sh or m(SHOULDER)
	el = el or m(ELBOW)
	wr = wr or m(WRIST)
	kn = kn or m(KNUCKLE)
	lu = (el - sh).length
	lf = (wr - el).length
	lh = (kn - wr).length
	L = lu + lf + lh + 0.65
	ts = [0.0, lu / L, (lu + lf) / L, (lu + lf + lh) / L, 1.0]
	bones = ["upperarm." + sx, "forearm." + sx, "hand." + sx]
	arm = Piece("arm" + sx, 4.0, SURF_SKIN)
	joint("upperarm." + sx, sh, el, V(0, 0, -1), "body")
	joint("forearm." + sx, el, wr, V(side, 0, 0), "upperarm." + sx)
	joint("hand." + sx, wr, kn, V(side, 0, 0), "forearm." + sx)
	# Heavily muscled: a bulging deltoid cap over the root, a big biceps belly (front) and triceps
	# (back) parted by a groove, a bony elbow with a tendon sheet, the forearm's thick flexor and
	# brachioradialis mass near the elbow, tapering to a sinewy wrist.
	fu = [0.0, 0.14, 0.34, 0.55, 0.8, 1.0]
	ff = [0.13, 0.36, 0.62, 0.86, 1.0]
	pts = [sh.lerp(el, f) for f in fu] + [el.lerp(wr, f) for f in ff]
	pts[2] = pts[2] + V(0, 0.04, 0)
	radii = [0.36, 0.4, 0.3, 0.33, 0.24, 0.19, 0.29, 0.26, 0.19, 0.15, 0.11]
	front = V(0, 0.35, -1.0)
	inner = V(-side, 0.2, -0.3)
	bulge = [None, (V(side, 0.6, 0), 0.25), (-front, 0.3), (front, 0.42), (front, 0.2), None, (inner, 0.35), (V(side, 0.4, 0), 0.25), (inner, 0.2), None, None]
	cols = [MUSCLE, [MUSCLE_HI, RIDGE, MUSCLE_HI, MUSCLE, MUSCLE, MUSCLE_HI, RIDGE], RECESS2, [RIDGE, MUSCLE_HI, MUSCLE, RECESS2, MUSCLE, MUSCLE_HI, RIDGE],
		MUSCLE, mixc(MUSCLE, TENDON, 0.6), [RIDGE, MUSCLE_HI, MUSCLE, RECESS2, MUSCLE, MUSCLE_HI, RIDGE], MUSCLE_HI, mixc(MUSCLE, RECESS2, 0.4),
		mixc(MUSCLE, TENDON, 0.4), mixc(MUSCLE, TENDON, 0.7)]
	acc = [0.0]
	for i in range(1, len(pts)):
		acc.append(acc[-1] + (pts[i] - pts[i - 1]).length)
	rw = [a / L for a in acc]
	bws = [_chain_w(bones, ts, r) for r in rw]
	bws[0] = {"body": 0.5, bones[0]: 0.5}
	pts = pts + [wr + (kn - wr).normalized() * 0.09]
	radii = radii + [0.1]
	bulge = bulge + [None]
	cols = cols + [mixc(MUSCLE, TENDON, 0.7)]
	rw = rw + [rw[-1] + 0.02]
	bws = bws + [{bones[1]: 0.3, bones[2]: 0.7}]
	tube(arm, pts, radii, 6, cols, bws, rw, ten=[0, 0, 0, 0, 0.2, 0.8, 0, 0, 0.2, 0.5, 0.8, 0.8], wet=[0, 0, 0.1, 0, 0, 0.35, 0, 0, 0, 0.2, 0.35, 0.35], bulge=bulge, caps=(False, True))
	if not hand:
		return [arm]
	# The palm: wide and flat, the back up, from the wrist to the knuckles.
	pd = (kn - wr).normalized()
	across = pd.cross(V(0, 1, 0)).normalized()
	if across.x * side < 0:
		across = -across
	pnorm = across.cross(pd).normalized()  # (the back of the hand)
	if pnorm.y < 0:
		pnorm = -pnorm
	palm = Piece("palm" + sx, 4.0, SURF_SKIN)
	hb = {"hand." + sx: 1.0}
	wb = {"forearm." + sx: 0.5, "hand." + sx: 0.5}
	# (the knuckle end as wide as the fingers' spread and a little past their roots: the Developer 2026-10-26,
	# "big gaps and seams" - the fingers stood off the narrower palm's end)
	tube(palm, [wr - pd * 0.07, wr.lerp(kn, 0.5), kn - pd * 0.02, kn + pd * 0.05], [0.11, 0.17, 0.205, 0.17], 6,
		[mixc(MUSCLE, TENDON, 0.4), [MUSCLE_HI, MUSCLE, RECESS2], [mixc(MUSCLE, TENDON, 0.5), MUSCLE], mixc(MUSCLE, TENDON, 0.45)],
		[wb, hb, hb, hb], [ts[2], ts[2] + 0.05, ts[3] - 0.01, ts[3]], ys=[0.7, 0.42, 0.44, 0.42], ref=pnorm, ten=[0.6, 0.2, 0.5, 0.5], caps=(True, True))
	fing = Piece("fingers" + sx, 5.0 if tag else 4.0, SURF_SKIN)
	down = -pnorm
	for i, (off, ln, spread) in enumerate([(-0.13, 0.72, -0.28), (-0.045, 0.82, -0.08), (0.045, 0.8, 0.1), (0.13, 0.66, 0.3)]):
		fb = ["finger%d_1.%s" % (i, sx), "finger%d_2.%s" % (i, sx)]
		base = kn + across * off - pd * 0.05
		cv = curl + 0.12 * hash1(i * 3.3 + side)
		d0 = (pd * math.cos(0.35 + cv * 0.6) + down * math.sin(0.35 + cv * 0.6) + across * spread).normalized()
		k1 = base + d0 * ln * 0.42
		d1 = (pd * math.cos(0.85 + cv * 0.9) + down * math.sin(0.85 + cv * 0.9) + across * spread * 0.6).normalized()
		k2 = k1 + d1 * ln * 0.33
		d2 = (pd * math.cos(1.25 + cv * 0.8) + down * math.sin(1.25 + cv * 0.8) + across * spread * 0.3).normalized()
		k3 = k2 + d2 * ln * 0.2
		w0 = ts[3]
		joint(fb[0], base, k1, across, "hand." + sx)
		joint(fb[1], k1, k3, across, fb[0])
		# (its root sunk into the palm's knuckle end, so no gap opens as the finger curls; 3 round: the swarm's budget)
		tube(fing, [base - d0 * 0.07, base, k1, k2, k3], [0.06, 0.078, 0.066, 0.058, 0.044], 3,
			[mixc(MUSCLE, TENDON, 0.45), mixc(MUSCLE, TENDON, 0.45), mixc(MUSCLE_HI, TENDON, 0.5), mixc(MUSCLE, TENDON, 0.45), MUSCLE],
			[{"hand." + sx: 0.5, fb[0]: 0.5}, {fb[0]: 1.0}, {fb[0]: 0.5, fb[1]: 0.5}, {fb[1]: 1.0}, {fb[1]: 1.0}], [w0 - 0.02, w0, w0 + 0.1, w0 + 0.18, w0 + 0.24],
			ten=[0.5, 0.5, 0.75, 0.6, 0.2], wet=[0.2, 0.2, 0.4, 0.3, 0.1], phase=0.5, caps=(True, True))
		cone(fing, k3 - d2 * 0.01, k3 + d2 * 0.13 + down * 0.02, 0.032, 3, CLAW, {fb[1]: 1.0}, w0 + 0.28)
	tbn = ["thumb_1." + sx, "thumb_2." + sx]
	tb = wr.lerp(kn, 0.4) - across * 0.13
	td = (pd * 0.55 - across * 0.6 + down * 0.5).normalized()
	t1 = tb + td * 0.24
	t2 = t1 + (pd * 0.6 + down * 0.7 - across * 0.2).normalized() * 0.18
	joint(tbn[0], tb, t1, down, "hand." + sx)
	joint(tbn[1], t1, t2, down, tbn[0])
	tube(fing, [tb + across * 0.03, tb + td * 0.04, t1, t2], [0.055, 0.07, 0.056, 0.04], 3, [MUSCLE, MUSCLE, mixc(MUSCLE_HI, TENDON, 0.5), MUSCLE],
		[{"hand." + sx: 1.0}, {tbn[0]: 1.0}, {tbn[0]: 0.5, tbn[1]: 0.5}, {tbn[1]: 1.0}], [ts[3] - 0.05, ts[3] - 0.04, ts[3] + 0.04, ts[3] + 0.1],
		ten=[0.3, 0.3, 0.7, 0.2], phase=0.5, caps=(True, True))  # (the root inside the palm, closed: no open end showing)
	cone(fing, t2, t2 + (pd * 0.4 + down).normalized() * 0.11, 0.03, 3, CLAW, {tbn[1]: 1.0}, ts[3] + 0.14)
	return [arm, palm, fing]


# --- Legs: six, thick at the root, tapering to a point, in a low ring -------------------------------------------
LEGS = [  # hip, knee, foot (the +x side), front to back
	(V(0.76, 0.86, -0.32), V(1.42, 1.06, -0.98), V(1.74, 0.0, -1.38)),
	(V(0.92, 0.8, 0.3), V(1.78, 1.08, 0.38), V(2.18, 0.0, 0.5)),
	(V(0.74, 0.82, 0.88), V(1.38, 1.0, 1.5), V(1.66, 0.0, 1.98)),
]
# (the Developer 2026-10-29: "make the actual leg longer too") Both bones scaled by LEG_K from the hip; the whole
# Tank-class then lifted (LEG_LIFT) so the hooves stand on the ground again.
LEG_K = float(_arg("--leg-k", "1.2"))  # (+20% picked 2026-10-29)
LEGS = [(h, h + (kn - h) * LEG_K, h + (ft - h) * LEG_K) for h, kn, ft in LEGS]
LEG_LIFT = max(-ft.y for h, kn, ft in LEGS)
LEGS = [(h, kn, V(ft.x, -LEG_LIFT, ft.z)) for h, kn, ft in LEGS]


def leg_piece(k, side, hip=None, knee=None, foot=None):
	sx = "L" if side > 0 else "R"
	h, kn, ft = LEGS[k]
	m = lambda p: V(p.x * side, p.y, p.z)
	hip = hip or m(h)
	knee = knee or m(kn)
	foot = foot or m(ft)
	pc = Piece("leg%d%s" % (k, sx), 10.0 + k, SURF_SKIN)
	joint("thigh%d.%s" % (k, sx), hip, knee, V(0, 1, 0), "body")
	joint("shin%d.%s" % (k, sx), knee, foot, V(side, 0, 0), "thigh%d.%s" % (k, sx))
	bones = ["thigh%d.%s" % (k, sx), "shin%d.%s" % (k, sx)]
	# (the Developer 2026-10-29, the anime still: rounder, muscular at the top, tapering to slender poles over the
	# bottom third, ending in black hooves)
	th = hip.lerp(knee, 0.3) + V(0, 0.08, 0)
	th2 = hip.lerp(knee, 0.68) + V(0, 0.04, 0)
	sh = knee.lerp(foot, 0.22)
	pole = knee.lerp(foot, 0.5)
	an = knee.lerp(foot, 0.86)
	hoof = foot + V(0, 0.07, 0)
	pts = [hip, th, th2, knee, sh, pole, an, hoof]
	L = (knee - hip).length + (foot - knee).length
	acc = [0.0]
	for i in range(1, len(pts)):
		acc.append(acc[-1] + (pts[i] - pts[i - 1]).length)
	rw = [a / L for a in acc]
	ts = [0.0, (knee - hip).length / L, 1.0]
	bws = [_chain_w(bones, ts, r) for r in rw]
	bws[0] = {"body": 0.6, bones[0]: 0.4}
	up = V(0, 1, 0)
	tube(pc, pts, [0.4, 0.46, 0.36, 0.2, 0.13, 0.085, 0.075, 0.115], 6,
		[MUSCLE, [MUSCLE_HI, RIDGE, MUSCLE, RECESS2, MUSCLE, MUSCLE_HI], [MUSCLE_HI, MUSCLE, RECESS2, MUSCLE, RIDGE, MUSCLE], mixc(MUSCLE, TENDON, 0.6),
		 MUSCLE_HI, mixc(MUSCLE, TENDON, 0.25), HOOF, HOOF], bws, rw,
		ten=[0, 0, 0, 0.75, 0, 0.5, 0, 0], wet=[0, 0, 0, 0.3, 0, 0, 0.2, 0.2], cap1=(foot - V(0, 0.01, 0), HOOF), phase=0.5,
		bulge=[(up, 0.2), (up, 0.45), (up, 0.3), None, (V(0, 0, 1), 0.25), None, None, None])
	# (darken the tip's last ring toward the dark point)
	return pc


# --- Assembly ---------------------------------------------------------------------------------------------------
BODY_PIVOT = V(0, 1.2, 0.25)


def live_pieces(body_tris=480):
	RECORD[0] = True
	JOINTS.clear()
	joint("root", V(0, 0, 0), V(0, 0.6, 0), V(0, 0, -1), None)
	joint("body", BODY_PIVOT, BODY_PIVOT + V(0, 0.8, 0), V(0, 0, -1), "root")
	joint("jaw", JAW_HINGE, V(0, 0.75, -1.0), V(1, 0, 0), "body")
	ps = [body_piece(body_tris), teeth_piece(), mouth_inside_piece()]
	ps += lips_piece()
	ps += sensor_piece()
	for side in (1.0, -1.0):
		ps += arm_pieces(side)
		for k in range(3):
			ps.append(leg_piece(k, side))
	RECORD[0] = False
	if LEG_LIFT > 0.0:
		up = V(0, LEG_LIFT, 0)
		for pc in ps:
			pc.p = [q + up for q in pc.p]
		for n, (h, t, hint, par) in list(JOINTS.items()):
			if n != "root":
				JOINTS[n] = (h + up, t + up, hint, par)
	return ps


def tri_count(ps):
	return sum(p.tris() for p in ps)


# --- Review renders -----------------------------------------------------------------------------------------------
def setup_scene():
	sc = bpy.context.scene
	sc.render.engine = 'BLENDER_EEVEE'
	sc.render.resolution_x = 900
	sc.render.resolution_y = 800
	try:
		sc.view_settings.view_transform = 'Standard'
	except TypeError:
		pass
	w = bpy.data.worlds.new("w")
	sc.world = w
	w.use_nodes = True
	w.node_tree.nodes["Background"].inputs[0].default_value = (0.02, 0.017, 0.016, 1)
	w.node_tree.nodes["Background"].inputs[1].default_value = 1.0
	for nm, rot, en, col in (("key", (52, 0, -28), 3.2, (1.0, 0.95, 0.88)), ("fill", (70, 0, 150), 1.1, (0.7, 0.75, 0.9)), ("rim", (115, 0, 190), 2.6, (1.0, 0.88, 0.82))):
		ld = bpy.data.lights.new(nm, 'SUN')
		ld.energy = en
		ld.color = col
		lo = bpy.data.objects.new(nm, ld)
		lo.rotation_euler = [math.radians(a) for a in rot]
		sc.collection.objects.link(lo)
	me = bpy.data.meshes.new("ground")
	me.from_pydata([(-200, -200, 0), (200, -200, 0), (200, 200, 0), (-200, 200, 0)], [], [(0, 1, 2, 3)])
	g = bpy.data.objects.new("ground", me)
	sc.collection.objects.link(g)
	gm = bpy.data.materials.new("ground")
	gm.use_nodes = True
	gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.045, 0.038, 0.032, 1)
	gm.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.95
	g.data.materials.append(gm)
	cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
	sc.collection.objects.link(cam)
	sc.camera = cam
	return cam


def look(cam, eye_g, at_g, lens=50.0):
	vatlib.look_at(cam, BL(eye_g), BL(at_g), lens)


def render(path):
	vatlib.render_still(path)


VIEWS = {
	"front": (V(0, 1.7, -9.5), V(0, 1.45, 0), 50),
	"three_q": (V(-6.2, 2.8, -6.6), V(0, 1.4, 0), 50),
	"side": (V(-9.5, 1.8, 0.2), V(0, 1.4, 0.2), 50),
	"face": (V(-0.9, 1.45, -3.9), V(0, 1.3, -0.9), 50),
	"top": (V(0.0, 9.0, -2.5), V(0, 1.0, 0.2), 45),
	"face_front": (V(0.0, 1.3, -3.6), V(0, 1.2, -0.9), 50),
}


def render_views(ob, rd, only=None):
	cam = setup_scene() if bpy.context.scene.camera is None else bpy.context.scene.camera
	for k, (e, a, lens) in VIEWS.items():
		if only and k not in only:
			continue
		look(cam, e, a, lens)
		render(os.path.join(rd, k + ".png"))
	if not only or "herd" in only:
		import random
		rnd = random.Random(4)
		dup = []
		for i in range(12):
			o2 = ob.copy()
			bpy.context.scene.collection.objects.link(o2)
			row = i // 4
			x = (i % 4 - 1.5) * 5.4 + rnd.uniform(-0.9, 0.9) + (row % 2) * 2.2
			z = row * 5.6 + rnd.uniform(-0.6, 0.6)
			o2.location = BL(V(x, 0, z))
			o2.rotation_euler = (0, 0, rnd.uniform(-0.35, 0.35))
			s = rnd.uniform(0.92, 1.08)
			o2.scale = (s * (-1 if rnd.random() < 0.5 else 1), s, s)
			dup.append(o2)
		ob.hide_render = True
		look(cam, V(-2.0, 3.4, -14.0), V(0, 0.6, 6.0), 40)
		render(os.path.join(rd, "herd.png"))
		for o2 in dup:
			bpy.data.objects.remove(o2)
		ob.hide_render = False


def build(body_tris=480, tex_path=None):
	import tank_v2_tex as TX
	ps = live_pieces(body_tris)
	print("TANK v2 live tris %d" % tri_count(ps))
	for p in ps:
		print("  %-12s %4d" % (p.name, p.tris()))
	m = TX.Model(ps)
	TX.unwrap(m)
	m = TX.split_uv(m)
	img = TX.bake_texture(m, TX.TEX, tex_path)
	return m, img


def main():
	import tank_v2_tex as TX
	bpy.ops.wm.read_factory_settings(use_empty=True)
	m, img = build(int(_arg("--body-tris", "480")), _arg("--tex"))
	print("TANK v2 vertices %d (split), tris %d" % (len(m.p), m.tris()))
	ob = TX.to_object("tank_v2", m, material=TX.tex_material(img))
	rd = _arg("--render")
	if rd:
		os.makedirs(rd, exist_ok=True)
		vs = _arg("--views")
		render_views(ob, rd, vs.split(",") if vs else None)
	bl = _arg("--blend")
	if bl:
		os.makedirs(os.path.dirname(bl), exist_ok=True)
		img.pack()
		bpy.ops.wm.save_as_mainfile(filepath=bl)


if __name__ == "__main__":
	main()
