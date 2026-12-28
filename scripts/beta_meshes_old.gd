extends RefCounted
## The BETA meshes as they were at gfx-beta-baseline (before the 2026-10 overhaul), kept whole for
## --beta-look=old (BetaMeshes.old_look: every public builder hands over to this script).
## Low-poly BETA built from vertex-coloured boxes, front facing -Z. Sizes follow the size
## chart (docs/art/concept/beta-sizes.png). Far-away stand-ins are single blocks.
##
## Corpse variants of the Soldier, Grappler, Destroyer and Laser-class (the damaged dead, drawn
## in Swarm's corpse chunks: Swarm.CORPSE_MESHES, its mesh variant mv = v + 1):
## corpse_variant(kind, v), v = 0..CORPSE_VARIANT_N[kind] - 1, and corpse_far(kind) far off (see
## Swarm.CORPSE_PICK for which variant goes with which weapon / hit direction). Each is the live
## model with whole parts LEFT OUT (fewer triangles, a ragged stump and bone at the break), the
## wounds added (bone, chitin ribs, pale exposed tissue: vertex alpha CORPSE_WOUND_A keeps them
## pale through the shader's dead darkening; no organs), then laid out low and flat (25-40 % of
## the live height): the mesh IS the pose, the shader only slumps it down and drapes it on the
## ground. Where a part is torn away the tissue at the join doesn't match (_GRAFT: the BETA are
## useful biological parts bolted onto one another). The generic pipeline: the live mesh built
## with each part's damage group recorded (_tagged; _grp set in the builder before each part),
## then _corpse_build(live, scale, drop, shell, pose, height, wounds). Another kind plugs in the
## same way: _grp in its builder, <kind>_dead(v) on _corpse_build,
## an entry in CORPSE_VARIANT_N / corpse_variant / corpse_far, and in Swarm's CORPSE_MESHES,
## _corpse_meshes and CORPSE_PICK. (The Tank-class's corpses are built its own way: tank_dead.)


## The Tank-class is built at the concept sheet's 2.8 m and drawn this much bigger.
const TANK_SCALE := 1.25


## Tank-class (the Developer's design): a 3.5 m red spider (built at 2.8 m, scaled by TANK_SCALE:
## Swarm's KINDS h / r follow it). A big rounded abdomen, its front all mouth: a large mouth with
## a disturbingly human set of square teeth behind fleshy lips. Up from the abdomen's front a
## thick organic stalk rises upright (a slight lean and curve, bulging and pinched, in fleshy
## bands) to a faceless alien bulb, its top crowded with clusters of black sensory pits: no face,
## nothing like eyes. Three legs a side, muscular haunches tapering thin to hooves. In front, two
## big muscular arms ending in red, disturbingly human hands, knuckles down, that pull it along,
## reach and grab. Leaps on and bites. Every piece reads as useful biological equipment bolted
## onto the next: raw stitched seams (_t_collar) where the stalk, the arms, the hands and each leg
## join, and round the mouth set into the abdomen's front. Parts tagged for the swarm shader's rig
## (UV.x): 0 the abdomen, 1 the stalk and bulb, 2 the jaw (lower lip, teeth, chin), 4 an arm and
## its palm, 5 its fingers, 10 + k leg k. <= 676 triangles (TANK_SHOULDER, TANK_JAW,
## TANK_KNUCKLE: the rig's pivots, in the shader too).
static func tank() -> ArrayMesh:
	var st := _begin()
	_part = Vector2.ZERO
	_t_abdomen(st, 1.15, 0.72, false)
	_t_mouth(st, Vector3(0, 0.98, -0.7), 1.0, 0.0, true)
	_part = Vector2(1.0, 0.0)
	_t_stalk(st, [Vector3(0, 1.45, -0.3), Vector3(0.05, 1.82, -0.35), Vector3(-0.05, 2.12, -0.28), Vector3(0.0, 2.38, -0.33)], 1.0)
	_t_collar(st, Vector3(0, 1.55, -0.31), Vector3(0.05, 1.0, -0.1), 0.42, 5)
	_t_bulb(st, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-6.0)), Vector3(0, 2.34, -0.33)), TANK_BULB_SPOTS)
	for side in [-1.0, 1.0]:
		for k in 3:
			_part = Vector2(10.0 + k, 0.0)
			var hz: float = [0.0, 0.7, 1.4][k]
			var fz: float = [-0.4, 0.9, 2.3][k]
			var hip := Vector3(side * 1.0, 1.3, hz)
			var knee := Vector3(side * 1.95, 2.3, lerpf(hz, fz, 0.45))
			_t_leg(st, hip, knee, Vector3(side * 2.62, 0.5, fz), Vector3(side * 2.75, 0.0, fz))
			_t_collar(st, hip.lerp(knee, 0.3), knee - hip, 0.42, 3)
		_part = Vector2(4.0, 0.0)
		var sh := Vector3(side * TANK_SHOULDER.x, TANK_SHOULDER.y, TANK_SHOULDER.z)
		var el := Vector3(side * 1.65, 1.2, -1.0)
		var wr := Vector3(side * 1.2, 0.4, -1.85)
		_t_arm(st, sh, el, wr, side)
		_t_collar(st, sh.lerp(el, 0.3), el - sh, 0.45, 4)
		_t_collar(st, wr, wr - el.lerp(wr, 0.42), 0.21, 3)
		_t_hand(st, Transform3D(Basis(Vector3.UP, side * 0.25), wr + Vector3(0, -0.22, -0.05)), side, 0.0, true)
	_part = Vector2.ZERO
	return _scaled(_end(st), TANK_SCALE)


## The material for a Tank-class clinging to a TSF or a vehicle (MechModel, FpArms, Allies): the
## swarm shader's Tank-class rig in its cling mode, off the ground: legs clutching, hands
## gripping, the jaw biting hard and fast.
static func cling_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/swarm.gdshader")
	m.set_shader_parameter("rig", 1)
	m.set_shader_parameter("cling", 1.0)
	m.set_shader_parameter("scuttle_speed", 12.0)
	m.set_shader_parameter("stride_len", 0.9)
	return m


## The clingers' materials (cling_material with its own cling_ph: each one eats on its own cycle),
## shared by every model: MechModel's and FpArms' clinger `i` on slot `slot` takes chew_mat(slot * 5 + i).
const CHEW_MATS := 16
static var _chew_mats: Array[ShaderMaterial] = []


static func chew_mat(k: int) -> ShaderMaterial:
	if _chew_mats.is_empty():
		for i in CHEW_MATS:
			var m := cling_material()
			m.set_shader_parameter("cling_ph", chew_ph(i))
			_chew_mats.append(m)
	return _chew_mats[posmod(k, CHEW_MATS)]


## Clinger k's phase (0..1): spread round the cycle (the golden ratio), so a pile never chews in step.
static func chew_ph(k: int) -> float:
	return fposmod(posmod(k, CHEW_MATS) * 0.618034 + 0.13, 1.0)


## Where a clinger with phase `ph` is in its eating cycle at swarm time `bt` (Swarm._bt, the
## shader's beta_t): the swarm shader's tank_munch s, the same sum (75..99 bites per 128 s).
static func chew_s(bt: float, ph: float) -> float:
	return fposmod(fposmod(bt, 128.0) * (75.0 + floorf(ph * 25.0)) / 128.0 + ph, 1.0)


## In its cycle, when the head wrenches back with a mouthful (the scraps fly) and when the jaw
## slams shut on the plating.
const CHEW_TEAR := 0.37
const CHEW_BITE := 0.27
## The bite on the hull in a clinger's own frame (its mesh, TANK_SCALE applied, before the
## clinger's own scale): where its mouth meets the plating at the bottom of the lunge.
const CHEW_MOUTH := Vector3(0, -0.8, -0.75)


## A bite scar on a TSF's plating (MechModel: where a clinger chews, growing while it does): a
## ragged dark hole with torn bright metal round its lip. Flat in its xz plane, ~1 m across, +y out.
static func bite_scar() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 9
	var rim: Array[Vector3] = []
	var lip: Array[Vector3] = []
	for i in n:
		var a := TAU * i / n
		var r := 0.5 * (0.7 + 0.3 * sin(i * 2.7 + 0.4))
		rim.append(Vector3(cos(a) * r, 0.0, sin(a) * r))
		lip.append(Vector3(cos(a) * r * 1.3, 0.04, sin(a) * r * 1.3))
	var hole := Color(0.04, 0.03, 0.03)
	var raw := Color(0.62, 0.6, 0.56)
	var burnt := Color(0.18, 0.16, 0.15)
	st.set_normal(Vector3.UP)
	for i in n:
		var j := (i + 1) % n
		st.set_color(hole)
		st.add_vertex(Vector3(0, -0.02, 0))
		st.add_vertex(rim[j])
		st.add_vertex(rim[i])
		# The torn lip: bright where the teeth scraped it, scorched between.
		st.set_color(raw if i % 2 == 0 else burnt)
		st.add_vertex(rim[i])
		st.add_vertex(rim[j])
		st.add_vertex(lip[j])
		st.add_vertex(rim[i])
		st.add_vertex(lip[j])
		st.add_vertex(lip[i])
	return st.commit()


## The rig's pivots in the built (unscaled) mesh: a shoulder (x mirrored), the jaw's hinge (y, z)
## and the fingers' knuckle line (y, z). The swarm shader's tank_shoulder / tank_jaw / tank_knuckle
## are these x TANK_SCALE.
const TANK_SHOULDER := Vector3(0.9, 1.6, -0.4)
const TANK_JAW := Vector2(0.98, -0.35)
const TANK_KNUCKLE := Vector2(0.3, -2.43)

## Tank-class colours: red / crimson chitin (the hands too), paler raw flesh on the sensor head
## and the lips, ivory teeth.
const _T_RED := Color(0.72, 0.15, 0.11)
const _T_RED2 := Color(0.55, 0.1, 0.08)
const _T_RED3 := Color(0.62, 0.12, 0.1)
const _T_HAND := Color(0.8, 0.2, 0.15)
const _T_HAND2 := Color(0.64, 0.14, 0.11)
const _T_LIP := Color(0.62, 0.3, 0.3)
const _T_GUM := Color(0.22, 0.03, 0.04)
const _T_TOOTH := Color(0.93, 0.89, 0.78)
const _T_HOOF := Color(0.2, 0.12, 0.1)
const _T_SENSOR := Color(0.78, 0.4, 0.34)
const _T_SPOT := Color(0.03, 0.02, 0.02)
const _T_SPOT2 := Color(0.1, 0.04, 0.04)
## The seams where one piece is bolted onto the next: raw dark flesh and pale scar tissue, stitched.
const _T_SEAM := Color(0.24, 0.04, 0.06)
const _T_SCAR := Color(0.66, 0.42, 0.36)
## The bulb's black pits (BetaMeshes._t_bulb): fewer on a corpse's.
const TANK_BULB_SPOTS := 40
const _T_GORE := Color(0.34, 0.03, 0.03)
const _T_GORE2 := Color(0.5, 0.06, 0.05)
const _T_BONE := Color(0.88, 0.84, 0.74)


## The abdomen: a squashed six-sided shell along z, centred at height y (ys: its squash), a flat
## front (the mouth's face) and a blunt rear. split: its back torn open (a corpse): the top two
## faces gone, the torn edges flared out and gory, and a cavity under them.
static func _t_abdomen(st: SurfaceTool, y: float, ys: float, split: bool) -> void:
	var pts := [Vector3(0, y - 0.15, -0.6), Vector3(0, y - 0.07, -0.15), Vector3(0, y + 0.1, 0.7), Vector3(0, y + 0.12, 1.55), Vector3(0, y, 2.2)]
	var radii := [0.86, 1.05, 1.32, 1.12, 0.58]
	var angs := []
	if split:
		# (corners at 30..150 degrees are the top; leave the top face pair out, flare the rim)
		for a in [150.0, 210.0, 270.0, 330.0, 390.0]:
			angs.append(Vector2(deg_to_rad(a), 1.0))
		angs[0] = Vector2(deg_to_rad(140.0), 1.25)
		angs[4] = Vector2(deg_to_rad(400.0), 1.25)
	else:
		for a in [30.0, 90.0, 150.0, 210.0, 270.0, 330.0, 390.0]:
			angs.append(Vector2(deg_to_rad(a), 1.0))
	_t_shell(st, pts, radii, angs, ys, [_T_RED, _T_RED2, _T_RED, _T_RED3], 0.0 if split else 0.08, 0.0 if split else 0.55, split)


## A shell through `pts` (rings of corners at angles angs[i].x, radius x angs[i].y; 0 = -x side,
## 90 degrees = up), squashed vertically by ys, its faces in bands of `cols`. front / back: cap
## tips that far out (x the end's radius; 0: no cap). torn: the open edges get a gory lip.
static func _t_shell(st: SurfaceTool, pts: Array, radii: Array, angs: Array, ys: float, cols: Array, front: float, back: float, torn: bool) -> void:
	var rings := []
	for i in pts.size():
		var tng: Vector3 = ((pts[mini(i + 1, pts.size() - 1)] as Vector3) - (pts[maxi(i - 1, 0)] as Vector3)).normalized()
		var u := tng.cross(Vector3.UP).normalized()
		var v := u.cross(tng).normalized()
		var ring := []
		for a in angs:
			var r: float = float(radii[i]) * (a as Vector2).y
			if torn and (a == angs[0] or a == angs[angs.size() - 1]):
				r *= 1.0 + 0.18 * sin(float(i) * 2.7 + a.x)  # ragged
			ring.append((pts[i] as Vector3) + (u * cos(a.x) + v * sin(a.x) * ys) * r)
		rings.append(ring)
	for i in pts.size() - 1:
		var c: Vector3 = ((pts[i] as Vector3) + (pts[i + 1] as Vector3)) * 0.5
		for k in angs.size() - 1:
			var q := [rings[i][k], rings[i][k + 1], rings[i + 1][k + 1], rings[i + 1][k]]
			var o: Vector3 = ((q[0] as Vector3) + (q[1] as Vector3) + (q[2] as Vector3) + (q[3] as Vector3)) * 0.25 - c
			var col: Color = cols[(k + i) % cols.size()]
			var cs := [col, col, col, col]
			if torn and k == 0:
				cs[0] = _T_GORE
				cs[3] = _T_GORE
			if torn and k == angs.size() - 2:
				cs[1] = _T_GORE
				cs[2] = _T_GORE
			_tri_c(st, q[0], q[1], q[2], o, [cs[0], cs[1], cs[2]])
			_tri_c(st, q[0], q[2], q[3], o, [cs[0], cs[2], cs[3]])
	for e in [0, pts.size() - 1]:
		var f: float = front if e == 0 else back
		if f <= 0.0:
			continue
		var nb: Vector3 = pts[1 if e == 0 else e - 1]
		var tip: Vector3 = (pts[e] as Vector3) + ((pts[e] as Vector3) - nb).normalized() * float(radii[e]) * f
		for k in angs.size() - 1:
			_tri(st, rings[e][k], rings[e][k + 1], tip, tip - (pts[e] as Vector3), _T_RED2 if k % 2 == 0 else _T_RED3)


## The mouth on the abdomen's flat front, centred at c (its face's plane at c.z), sy tall (1: the
## live one), the jaw dropped `open` m (a corpse's slack jaw): dark gums, fleshy lips, a row of
## square human teeth above and below. jaw: tag the lower lip, teeth and chin as the jaw (UV.x 2).
static func _t_mouth(st: SurfaceTool, c: Vector3, sy: float, open: float, jaw: bool) -> void:
	var z := c.z
	var s0 := _surf
	_surf = SURF_SKIN
	_quad(st, Vector3(c.x - 0.52, c.y + 0.31 * sy, z - 0.03), Vector3(c.x + 0.52, c.y + 0.31 * sy, z - 0.03),
		Vector3(c.x + 0.52, c.y - 0.31 * sy, z - 0.03), Vector3(c.x - 0.52, c.y - 0.31 * sy, z - 0.03), Vector3.FORWARD, _T_GUM)
	# (No dark seam frame round the lips: its top bar read as a moustache. The Developer, 2026-10-10.)
	_t_lip(st, Vector3(c.x, c.y + 0.34 * sy, z - 0.03), 1.12, 0.13 * sy)
	_surf = SURF_PLAIN
	for k in 6:  # upper teeth, the middle two biggest, gaps between
		var x := c.x + (k - 2.5) * 0.155
		var h := (0.21 if k == 2 or k == 3 else 0.17) * sy
		_quad(st, Vector3(x - 0.064, c.y + 0.27 * sy, z - 0.04), Vector3(x + 0.064, c.y + 0.27 * sy, z - 0.04),
			Vector3(x + 0.06, c.y + 0.27 * sy - h, z - 0.05), Vector3(x - 0.06, c.y + 0.27 * sy - h, z - 0.05), Vector3.FORWARD, _T_TOOTH)
	var p0 := _part
	if jaw:
		_part = Vector2(2.0, 0.0)
	var jy := c.y - open
	for k in 6:  # lower teeth
		var x := c.x + (k - 2.5) * 0.15
		var h := 0.16 * sy
		_quad(st, Vector3(x - 0.06, jy - 0.26 * sy, z - 0.04), Vector3(x + 0.06, jy - 0.26 * sy, z - 0.04),
			Vector3(x + 0.058, jy - 0.26 * sy + h, z - 0.05), Vector3(x - 0.058, jy - 0.26 * sy + h, z - 0.05), Vector3.FORWARD, _T_TOOTH.darkened(0.06))
	_surf = SURF_SKIN
	_t_lip(st, Vector3(c.x, jy - 0.34 * sy, z - 0.02), 1.02, 0.13 * sy)
	_surf = s0
	_cube(st, Vector3(c.x, jy - 0.42 * sy, z + 0.2), Vector3(0.9, 0.16 * sy, 0.42), _T_RED2)
	_part = p0


## The sensor stalk: a thick, organic six-sided column through pts (upright, leaning a little),
## its girth swelling and pinching along it (x r), in fleshy bands of red.
static func _t_stalk(st: SurfaceTool, pts: Array, r: float) -> void:
	var s0 := _surf
	_surf = SURF_SKIN
	var girth := [0.36, 0.28, 0.32, 0.26, 0.3]
	var rings := []
	for i in pts.size():
		var tng: Vector3 = ((pts[mini(i + 1, pts.size() - 1)] as Vector3) - (pts[maxi(i - 1, 0)] as Vector3)).normalized()
		var u := tng.cross(Vector3.FORWARD if absf(tng.z) < 0.9 else Vector3.UP).normalized()
		var v := u.cross(tng).normalized()
		var ring := []
		for k in 6:
			var a := TAU * (k + 0.5 * (i % 2)) / 6.0
			var rr: float = float(girth[i % girth.size()]) * r * (1.0 + 0.1 * sin(float(k * 3 + i)))
			ring.append((pts[i] as Vector3) + (u * cos(a) + v * sin(a)) * rr)
		rings.append(ring)
	for i in pts.size() - 1:
		var c: Vector3 = ((pts[i] as Vector3) + (pts[i + 1] as Vector3)) * 0.5
		var col: Color = [_T_RED2, _T_RED3, _T_RED, _T_RED3][i % 4]
		for k in 6:
			var q := [rings[i][k], rings[i][(k + 1) % 6], rings[i + 1][(k + 1) % 6], rings[i + 1][k]]
			var o: Vector3 = ((q[0] as Vector3) + (q[1] as Vector3) + (q[2] as Vector3) + (q[3] as Vector3)) * 0.25 - c
			_tri_c(st, q[0], q[1], q[2], o, [col, col, col.darkened(0.25)])
			_tri_c(st, q[0], q[2], q[3], o, [col, col.darkened(0.25), col.darkened(0.25)])
	_surf = s0


## A fleshy lip: a four-sided bar `w` wide and `h` tall along x, centred at c (its ends hidden in
## the mouth's corners). 8 triangles.
static func _t_lip(st: SurfaceTool, c: Vector3, w: float, h: float) -> void:
	var y := h * 0.5
	var zz := 0.08
	var pts := [Vector3(0, y, 0), Vector3(0, 0, -zz), Vector3(0, -y, 0), Vector3(0, 0, zz)]
	for k in 4:
		var a: Vector3 = pts[k]
		var b: Vector3 = pts[(k + 1) % 4]
		var l := Vector3(-w * 0.5, 0, 0)
		_quad(st, c + l + a, c - l + a, c - l + b, c + l + b, a + b, _T_LIP if k < 2 else _T_LIP.darkened(0.15))


## The sensor bulb on top of the stalk, in its own frame (xf: its root at the origin, up its local
## +y): a raw stitched seam where it is grafted onto the stalk, then a faceless alien swelling
## closing to a rounded top, nothing on it but `spots` black sensory pits crowded in clusters all
## over its top and upper sides (insect ocelli: no face, nothing in a face's arrangement). One
## triangle a pit.
static func _t_bulb(st: SurfaceTool, xf: Transform3D, spots: int) -> void:
	var s0 := _surf
	_surf = SURF_SKIN
	var hs := [0.0, 0.13, 0.4]
	var rs := [0.32, 0.5, 0.48]
	var tip := Vector3(0, 0.7, 0)
	var rings := []
	for i in hs.size():
		var ring := []
		for k in 6:
			var a := TAU * (k + 0.5) / 6.0
			ring.append(Vector3(cos(a) * float(rs[i]), float(hs[i]), sin(a) * float(rs[i])))
		rings.append(ring)
	for i in hs.size() - 1:
		for k in 6:
			var k2 := (k + 1) % 6
			var q := [rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k]]
			var o: Vector3 = (q[0] + q[1] + q[2] + q[3]) * 0.25 - Vector3(0, (float(hs[i]) + float(hs[i + 1])) * 0.5, 0)
			var col: Color
			if i == 0:
				col = _T_SCAR if k % 2 == 0 else _T_RED3  # (the graft: stitched scar and raw flesh)
			else:
				col = _T_SENSOR if k % 2 == 0 else _T_SENSOR.darkened(0.08)
			_quad(st, xf * q[0], xf * q[1], xf * q[2], xf * q[3], xf.basis * o, col)
	for k in 6:
		var a: Vector3 = rings[2][k]
		var b: Vector3 = rings[2][(k + 1) % 6]
		_tri(st, xf * a, xf * b, xf * tip, xf.basis * ((a + b) * 0.5 + tip - Vector3(0, 0.4, 0)), _T_SENSOR.lightened(0.06) if k % 2 == 0 else _T_SENSOR)
	# The pits: on each face of the top a big one with smaller ones crowded round it, on each face
	# of the side band a few more; each a dark triangle laid flat on its face, lifted a touch. Made biggest first round the faces, so fewer `spots` still spreads them all over.
	var made := 0
	for j in 6:
		for f in 6:
			for top in [true, false]:
				var n := (5 + f % 2) if top else (2 + (f + 1) % 2)
				if j >= n or made >= spots:
					continue
				var a0: Vector3 = rings[2 if top else 1][f]
				var a1: Vector3 = rings[2 if top else 1][(f + 1) % 6]
				var b0: Vector3 = tip if top else rings[2][f]
				var b1: Vector3 = tip if top else rings[2][(f + 1) % 6]
				var e1 := (a1 - a0).normalized()
				var nrm := e1.cross(b0.lerp(b1, 0.5) - a0.lerp(a1, 0.5)).normalized()
				if nrm.dot(a0.lerp(b1, 0.5) - Vector3(0, 0.2, 0)) < 0.0:
					nrm = -nrm
				var e2 := nrm.cross(e1)
				var hj := _hash(f * 41 + j * 17 + (0 if top else 300))
				var ang := hj * TAU + j * 2.1
				# (each face's cluster somewhere different on it: no row of matching pits, nothing like eyes)
				var uc := 0.35 + 0.3 * _hash(f * 59 + (0 if top else 7))
				var tc := (0.18 + 0.3 * _hash(f * 61 + 3)) if top else (0.35 + 0.3 * _hash(f * 67 + 5))
				var u := uc + (0.0 if j == 0 else cos(ang) * 0.24) + (_hash(f * 13 + j * 7 + 1) - 0.5) * 0.12
				var t := tc + (0.0 if j == 0 else sin(ang) * (0.17 if top else 0.28))
				u = clampf(u, 0.12, 0.88)
				t = clampf(t, 0.06, 0.78 if top else 0.95)
				var p := a0.lerp(a1, u).lerp(b0.lerp(b1, u), t)
				var sz := (0.065 + 0.02 * hj if j == 0 else 0.03 + 0.022 * hj) * (1.0 - 0.4 * t if top else 1.0)
				var r := hj * TAU
				var d1 := (e1 * cos(r) + e2 * sin(r)) * sz
				var d2 := (e2 * cos(r) - e1 * sin(r)) * sz
				var c := p + nrm * 0.008
				_tri(st, xf * (c + d1 * 1.3), xf * (c - d1 * 0.65 + d2 * 1.1), xf * (c - d1 * 0.65 - d2 * 1.1), xf.basis * nrm, _T_SPOT if j == 0 else _T_SPOT2)
				made += 1
	_surf = s0


## A seam where one piece of equipment is bolted onto the next: a short band round the join at
## `at` (along dir, r round, `sides` to match the limb's), stitched in raw dark flesh and pale scar.
static func _t_collar(st: SurfaceTool, at: Vector3, dir: Vector3, r: float, sides: int) -> void:
	var d := dir.normalized() * 0.07
	var s0 := _surf
	_surf = SURF_SKIN
	_tube(st, [at - d, at + d], [r, r], sides, [_T_SEAM, _T_SCAR] if sides % 2 == 0 else [_T_SEAM, _T_SCAR, _T_SEAM.lerp(_T_SCAR, 0.4)], 1.0, false)
	_surf = s0


## A leg: a jumper's haunch, thick bulging muscle swelling out of the hip up to the knee (it
## leaps), then the shin tapering thin to the ankle, and a dark hoof flaring from the ankle down
## to the ground. One four-sided tube, 24 triangles, and the hoof's 4.
static func _t_leg(st: SurfaceTool, hip: Vector3, knee: Vector3, ankle: Vector3, foot: Vector3) -> void:
	var thigh := hip.lerp(knee, 0.5) + Vector3(0, 0.08, 0)
	_tube(st, [hip, thigh, knee, ankle], [0.3, 0.42, 0.19, 0.07], 4, [_T_RED, _T_RED3, _T_RED2], 1.0, false)
	_spike_open(st, foot, ankle + (ankle - foot) * 0.15, 0.34, _T_HOOF)


## A big muscular arm: one four-sided tube from the shoulder over a bulging upper arm, the
## elbow and a thick forearm to the wrist.
static func _t_arm(st: SurfaceTool, sh: Vector3, el: Vector3, wr: Vector3, side: float) -> void:
	var bi := (sh + el) * 0.5 + Vector3(side * 0.05, 0.1, 0)
	var fa := el.lerp(wr, 0.42) + Vector3(side * 0.06, 0, 0)
	_tube(st, [sh, bi, el, fa, wr], [0.36, 0.44, 0.28, 0.31, 0.16], 4, [_T_RED, _T_RED3, _T_RED2], 1.0, false)


## A human hand, in its own frame (xf): the wrist at the origin, fingers forward along -z, the
## palm down, the thumb on the inner side (-side x). curl 0: knuckles down, fingertips on the
## ground; 1: a fist. tag: the fingers are UV.x 5 (they close in the shader).
static func _t_hand(st: SurfaceTool, xf: Transform3D, side: float, curl: float, tag: bool) -> void:
	_cube_xf(st, xf * Transform3D(Basis(), Vector3(0, 0.12, -0.28)), Vector3(0.48, 0.15, 0.56), _T_HAND2)
	var p0 := _part
	if tag:
		_part = Vector2(5.0, 0.0)
	var lens := [0.32, 0.42, 0.45, 0.4]  # little finger (outer side) to forefinger
	for i in 4:
		var x := side * (0.18 - i * 0.12)
		var l: float = lens[i]
		var a1 := 0.3 + curl * 1.2
		var a2 := a1 + 0.65 + curl * 1.3
		var k0 := Vector3(x, 0.13, -0.54)
		var k1 := k0 + Vector3(0, -sin(a1), -cos(a1)) * l * 0.55
		var k2 := k1 + Vector3(0, -sin(a2), -cos(a2)) * l * 0.5
		_tube(st, [xf * k0, xf * k1, xf * k2], [0.065, 0.058, 0.045], 3, [_T_HAND, _T_HAND2], 1.0, false)
	# The thumb, out from the inner side and forward.
	var t0 := Vector3(-side * 0.22, 0.1, -0.16)
	var t1 := t0 + Vector3(-side * 0.16, -0.06, -0.14)
	var t2 := t1 + Vector3(-side * 0.04, -0.06 - curl * 0.05, -0.16 + curl * 0.1)
	_tube(st, [xf * t0, xf * t1, xf * t2], [0.07, 0.06, 0.048], 3, [_T_HAND, _T_HAND2], 1.0, false)
	_part = p0


## Two triangles (a, b, c, d in order round the quad), facing `out`.
static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3, col: Color) -> void:
	_tri(st, a, b, c, out, col)
	_tri(st, a, c, d, out, col)


## The far stand-in (past the mid LOD): the abdomen, the legs and arms as one low wide block, the
## stalk's bulb up on top (dark with its pits). 36 triangles.
static func tank_far() -> ArrayMesh:
	var st := _begin()
	_cube(st, Vector3(0, 1.35, 0.75), Vector3(2.3, 1.6, 2.9), _T_RED2)
	_cube(st, Vector3(0, 1.0, 0.3), Vector3(5.2, 0.9, 4.4), Color(0.48, 0.1, 0.08))
	_cube(st, Vector3(0, 2.3, -0.33), Vector3(0.6, 1.2, 0.6), _T_SENSOR.darkened(0.45))
	return _scaled(_end(st), TANK_SCALE)


# --- Tank-class corpses -------------------------------------------------------------------
# Prebuilt meshes, drawn in their own swarm chunks (Swarm.CORPSE_MESHES: a death moves the
# creature to its variant's chunk). Flat: sprawled and slumped at 25-40 % of the live height so
# a big fight's dead don't pile up into a wall, legs splayed flat, arms and hands flopped out,
# the sensor stalk down on the ground, its bulb lying at its end. Parts blown off are simply not in the mesh (a ragged stump
# with a bone end at the break): every variant is missing something, and is cheaper than the
# live mesh. No organs: the inside is dark gore and bone/chitin ribs.

## How many corpse meshes (tank_dead(1..n)), and which ones heavy and light kills leave.
const TANK_DEAD_VARIANTS := 4
const TANK_DEAD_HEAVY := [1, 4]  # 120 mm, 57 mm, blasts: limbs blown off, blown apart
const TANK_DEAD_LIGHT := [2, 3]  # rifle fire: split open, stalk snapped


## Corpse variant v (1..TANK_DEAD_VARIANTS).
static func tank_dead(v: int) -> ArrayMesh:
	match v:
		1:
			return tank_dead_limbs()
		2:
			return tank_dead_split()
		3:
			return tank_dead_stalk()
		_:
			return tank_dead_blown()


## Limbs blown off: the left arm and the two front left legs gone (stumps), the rest sprawled.
static func tank_dead_limbs() -> ArrayMesh:
	return _tank_corpse({"lose": ["la", "l0", "l1"], "seed": 1})


## Split open: the back torn open along its length, bone ribs and the spine sticking up out of
## the dark cavity; the right hand blown off at the wrist, a middle leg gone.
static func tank_dead_split() -> ArrayMesh:
	return _tank_corpse({"split": true, "lose": ["rh", "l1"], "seed": 2})


## The sensor stalk snapped off (the bulb gone, a ragged bone-ended stump) and a hind leg gone.
static func tank_dead_stalk() -> ArrayMesh:
	return _tank_corpse({"snap": true, "lose": ["r2"], "seed": 3})


## Blown apart: split open, the stalk snapped, the right arm and both hind legs gone.
static func tank_dead_blown() -> ArrayMesh:
	return _tank_corpse({"split": true, "snap": true, "lose": ["ra", "l2", "r2"], "seed": 4})


## The corpses' far stand-in: a flat slab with the splayed legs round it. 24 triangles.
static func tank_dead_far() -> ArrayMesh:
	var st := _begin()
	_cube(st, Vector3(0, 0.5, 0.7), Vector3(2.5, 1.0, 2.9), _T_RED2.darkened(0.2))
	_cube(st, Vector3(0, 0.15, 0.2), Vector3(5.8, 0.3, 4.6), Color(0.4, 0.08, 0.07))
	return _scaled(_end(st), TANK_SCALE)


## A corpse lying flat. o: "lose" (limbs gone: "la"/"ra" an arm, "lh"/"rh" a hand, "l0".."r2"
## a leg, front to back), "split" (the back torn open), "snap" (the stalk snapped, no bulb),
## "seed" (how the limbs lie).
static func _tank_corpse(o: Dictionary) -> ArrayMesh:
	var st := _begin()
	_part = Vector2.ZERO
	var lose: Array = o.get("lose", [])
	var sd: int = o.get("seed", 0)
	var split: bool = o.get("split", false)
	var y := 0.5
	_t_abdomen(st, y, 0.34, split)
	if split:
		# The cavity: a dark gory floor, the spine down it and broken ribs jutting up and out.
		_quad(st, Vector3(-0.8, 0.4, -0.4), Vector3(0.8, 0.4, -0.4), Vector3(0.7, 0.44, 1.9), Vector3(-0.7, 0.44, 1.9), Vector3.UP, _T_GORE)
		_limb(st, Vector3(0.05, 0.5, -0.2), Vector3(-0.05, 0.48, 1.85), 0.14, _T_BONE.darkened(0.1))
		for k in 4:
			var z := -0.05 + k * 0.55
			for side in [-1.0, 1.0]:
				var h := _hash(sd * 31 + k * 7 + int(side + 1.0))
				var tip := Vector3(side * (0.8 + 0.35 * h), 0.75 + 0.22 * h, z + (h - 0.5) * 0.3)
				_spike(st, Vector3(side * 0.18, 0.48, z), tip, 0.13, _T_BONE if h > 0.3 else _T_BONE.darkened(0.25))
	# The mouth agape on the front.
	_t_mouth(st, Vector3(0, y - 0.08, -0.68), 0.58, 0.1, false)
	# The stalk down on the ground, the bulb lying on its side; or snapped short.
	if o.get("snap", false):
		# (the thick column snapped near its base, the stub slumped forward)
		_t_stalk(st, [Vector3(0, y + 0.18, -0.3), Vector3(0.1, y + 0.34, -0.5), Vector3(0.28, y + 0.36, -0.78)], 0.85)
		_t_collar(st, Vector3(0.03, y + 0.24, -0.36), Vector3(0.1, 0.16, -0.2), 0.36, 5)
		_t_stump(st, Vector3(0.28, y + 0.36, -0.78), Vector3(0.45, 0.1, -0.88).normalized(), 0.24)
	else:
		# (the column toppled over onto the ground, the bulb lying on its side at its end)
		_t_stalk(st, [Vector3(0, y + 0.18, -0.3), Vector3(0.2, 0.42, -0.8), Vector3(0.42, 0.34, -1.25), Vector3(0.58, 0.32, -1.65)], 0.9)
		_t_collar(st, Vector3(0.06, y + 0.12, -0.45), Vector3(0.2, -0.1, -0.5), 0.36, 5)
		var dir := Vector3(0.18, 0.02, -0.5).normalized()
		var hb := Basis(Vector3.UP.cross(dir).normalized(), Vector3.UP.angle_to(dir)) * Basis(Vector3.UP, 0.8)
		_t_bulb(st, Transform3D(hb, Vector3(0.6, 0.4, -1.62)), TANK_BULB_SPOTS * 2 / 3)
	for side in [-1.0, 1.0]:
		var sname := "l" if side < 0.0 else "r"
		# Legs splayed out flat, each a little differently.
		for k in 3:
			var hz: float = [0.0, 0.7, 1.4][k]
			var hip := Vector3(side * 0.95, y - 0.02, hz)
			var spread: float = [-0.55, 0.15, 0.8][k] + (_hash(sd * 13 + k * 5 + int(side + 1.0)) - 0.5) * 0.35
			var out := Vector3(side * cos(spread), 0, sin(spread))
			if lose.has(sname + str(k)):
				_t_stump(st, hip + out * 0.2, (out + Vector3(0, 0.25, 0)).normalized(), 0.2)
				continue
			_t_collar(st, hip + out * 0.3, out, 0.38, 3)
			var bend := (_hash(sd * 17 + k * 3 + int(side + 1.0)) - 0.5) * 0.9
			var out2 := Vector3(side * cos(spread + bend * side), 0, sin(spread + bend * side))
			var knee := hip + out * 1.05 + Vector3(0, 0.12 + 0.3 * absf(bend), 0)
			var ankle := knee + out2 * 1.1 + Vector3(0, -knee.y + 0.18, 0)
			_tube(st, [hip, hip.lerp(knee, 0.5) + Vector3(0, 0.05, 0), knee, ankle], [0.28, 0.38, 0.18, 0.07], 4, [_T_RED, _T_RED3, _T_RED2], 1.0, false)
			_spike(st, ankle + out2 * 0.32 + Vector3(0, -0.04, 0), ankle, 0.3, _T_HOOF)
		# The arm flopped out forward and to the side, the hand palm up, fingers half curled.
		var sh := Vector3(side * 0.85, y + 0.02, -0.42)
		if lose.has(sname + "a"):
			_t_stump(st, sh + Vector3(side * 0.25, 0, -0.1), Vector3(side * 0.8, 0.45, -0.4).normalized(), 0.3)
			continue
		var h2 := _hash(sd * 7 + int(side + 1.0))
		var el := Vector3(side * (1.75 + 0.2 * h2), 0.34, -1.0 - 0.3 * h2)
		var wr := Vector3(side * (1.95 + 0.3 * h2), 0.2, -1.95 + 0.2 * h2)
		_t_arm(st, sh, el, wr, side)
		_t_collar(st, sh.lerp(el, 0.3), el - sh, 0.44, 4)
		if lose.has(sname + "h"):
			_t_stump(st, wr, (wr - el).normalized(), 0.16)
			continue
		var fwd := (wr - el).normalized()
		_t_collar(st, wr, fwd, 0.21, 3)
		var hb := Basis.looking_at(fwd, Vector3.UP) * Basis(Vector3.BACK, PI)  # palm up
		_t_hand(st, Transform3D(hb, wr + Vector3(0, 0.12, 0)), -side, 0.55, false)
	_part = Vector2.ZERO
	return _scaled(_end(st), TANK_SCALE)


## A limb's ragged end where it was blown off: a short stub of the limb (r thick) out along dir, a
## jagged gory end and a splintered bone sticking out of it.
static func _t_stump(st: SurfaceTool, at: Vector3, dir: Vector3, r: float) -> void:
	var end := at + dir * r * 1.4
	_tube(st, [at, end], [r, r * 0.9], 4, [_T_RED2, _T_RED], 1.0, false)
	var u := dir.cross(Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT).normalized()
	var v := dir.cross(u).normalized()
	var ring := []
	for k in 4:
		var a := TAU * (k + 0.5) / 4.0
		ring.append(end + (u * cos(a) + v * sin(a)) * r * 0.9)
	for k in 4:
		var jag := end + dir * r * (0.25 + 0.35 * float(k % 2)) + (u * cos(TAU * (k + 1) / 4.0) + v * sin(TAU * (k + 1) / 4.0)) * r * 0.3
		_tri_c(st, ring[k], ring[(k + 1) % 4], jag, dir, [_T_GORE2, _T_GORE2, _T_GORE])
	_spike(st, end - dir * r * 0.2, end + dir * r * 1.7 + u * r * 0.3, r * 0.6, _T_BONE)


## The mesh with every vertex scaled about the origin (the feet stay on the ground).
static func _scaled(m: ArrayMesh, s: float) -> ArrayMesh:
	var arr := m.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i in v.size():
		v[i] *= s
	arr[Mesh.ARRAY_VERTEX] = v
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return out


## Soldier-class (docs/art/concept/soldierclass-ref.png), built by warrior() since the game calls
## it that: 2.4 m, pale lavender. A mushroom-cap head on a short neck with a small toothy mouth,
## a thin hunched torso, spindly arms reaching down, and a big round lower body (with a pink slit)
## sitting on the ground.
static func warrior() -> ArrayMesh:
	var st := _begin()
	var pale := Color(0.88, 0.84, 0.9)
	var pale2 := Color(0.74, 0.68, 0.8)
	var shade := Color(0.6, 0.54, 0.66)
	var pink := Color(0.8, 0.32, 0.42)
	var mouth := Color(0.85, 0.5, 0.2)
	# The big round lower body on the ground. (_grp: the corpse variants' damage groups, W_*)
	_grp = W_LOWER
	_surf = SURF_SKIN
	_cube(st, Vector3(0, 0.55, 0.15), Vector3(1.7, 0.9, 1.5), pale2)
	_cube(st, Vector3(0, 0.55, 0.15), Vector3(1.3, 1.1, 1.8), pale2)
	_cube_xf(st, Transform3D(Basis(Vector3.UP, PI / 4.0), Vector3(0, 0.55, 0.15)), Vector3(1.35, 1.0, 1.35), shade)
	_cube(st, Vector3(0, 0.55, -0.62), Vector3(0.5, 0.75, 0.1), pink)
	_cube(st, Vector3(0, 0.55, -0.67), Vector3(0.12, 0.6, 0.06), Color(0.45, 0.1, 0.18))
	# Thin hunched torso and neck.
	_grp = W_TORSO
	_limb(st, Vector3(0, 1.05, 0.25), Vector3(0, 1.75, -0.05), 0.55, pale)
	_cube(st, Vector3(0, 1.7, -0.05), Vector3(0.85, 0.3, 0.45), pale)  # shoulders
	# (Rig parts, UV.x, for the swarm shader's new-look reach, strike and death: 1 the neck and head,
	# 2 an upper arm, 3 a forearm and hand; pivots BetaMeshes.SOLDIER_NECK_BASE / SOLDIER_SHOULDER /
	# SOLDIER_ELBOW, keep them in step. Nothing reads them in the old look.)
	_part = Vector2(1.0, 0.0)
	_grp = W_NECK
	_limb(st, Vector3(0, 1.8, -0.05), Vector3(0, 2.05, -0.15), 0.22, pale2)
	# Mushroom head: face stem with a little mouth, wide cap on top.
	_grp = W_HEAD
	_cube(st, Vector3(0, 2.07, -0.15), Vector3(0.42, 0.34, 0.38), pale)
	_cube(st, Vector3(0, 2.02, -0.35), Vector3(0.26, 0.16, 0.05), mouth)
	_surf = SURF_PLAIN
	_cube(st, Vector3(0, 2.02, -0.38), Vector3(0.2, 0.05, 0.04), Color(0.98, 0.95, 0.85))
	_surf = SURF_CHITIN
	_cube(st, Vector3(0, 2.3, -0.15), Vector3(0.95, 0.18, 0.75), pale)
	_cube(st, Vector3(0, 2.4, -0.15), Vector3(0.65, 0.12, 0.5), pale)
	_surf = SURF_SKIN
	_cube(st, Vector3(0, 2.2, -0.15), Vector3(0.75, 0.06, 0.6), shade)  # gills under the cap
	# Thin arms reaching down onto the lower body.
	for side in [-1.0, 1.0]:
		var sh := Vector3(side * 0.42, 1.7, -0.05)
		var el := Vector3(side * 0.85, 1.2, -0.15)
		var hand := Vector3(side * 0.7, 0.75, -0.6)
		_grp = W_ARM_L if side < 0.0 else W_ARM_R
		_part = Vector2(2.0, 0.0)
		_limb(st, sh, el, 0.15, pale)
		_grp += 1  # (the forearm and hand)
		_part = Vector2(3.0, 0.0)
		_limb(st, el, hand, 0.13, pale)
		_cube(st, hand, Vector3(0.22, 0.12, 0.26), pale2)
	_grp = 0
	_part = Vector2.ZERO
	_surf = SURF_CHITIN
	return _end(st)


## The Grappler-class is built at 12 m and drawn this much bigger (15.6 m tall; its legs span
## about 19 m, 1.6x a TSF's width).
const GRAPPLER_SCALE := 1.3
## Its build geometry (builder units, before GRAPPLER_SCALE), shared with its corpses and kept in
## step with the swarm shader's rig (g_shoulder, g_wrist, g_waist, g_hip, g_abd: these x the scale).
const G_SHOULDER := Vector3(3.7, 6.6, -0.6)
const G_WRIST := Vector3(4.9, 5.4, -3.0)
const G_HIP_X := 3.2
const G_HIP_Y := 4.6
const G_HEAD_C := Vector3(0, 10.4, -1.1)  # the head's middle (its face looks down the -z of a 0.2 rad tilt)
const G_ABD_Z := 2.6  # where the abdomen leaves the body (it sways about here)
## The abdomen's spine (centre, half-width, half-height), body to tip; the ovipositor hangs off its end.
const G_ABD := [[Vector3(0, 5.6, 2.6), 3.4, 2.2], [Vector3(0, 5.6, 4.9), 3.7, 2.5], [Vector3(0, 5.2, 7.3), 3.3, 2.3],
	[Vector3(0, 4.6, 9.5), 2.6, 1.9], [Vector3(0, 3.9, 11.4), 1.9, 1.4], [Vector3(0, 3.2, 13.0), 1.2, 1.0]]
const G_OVI := [Vector3(0, 3.2, 13.0), Vector3(0, 2.5, 14.5), Vector3(0, 1.7, 15.6), Vector3(0, 1.0, 16.3)]


## Grappler-class (docs/art/concept/grappler-ref.png; 2026-10-09 the Developer's redesign): 15.6 m
## (built at 12, GRAPPLER_SCALE), wider than a TSF by half again. Pale flesh, a tall upright neck
## topped by a head that is almost a face and wrong: no eyes, only puckered folds where they'd be,
## deep creases over the brow, and a wide grimace of clenched square teeth, lips pulled back, the
## corners turned down. A broad ribbed torso bristling with dark spikes; two short thick arms
## ending in HUGE crude boulders of rock with long curved chitin scythes growing out of them; legs
## splayed wide; behind, a long segmented abdomen, banded with chitin, tapering and drooping to a
## wet pink ovipositor, slightly open. Smashes limbs. Parts for the swarm shader's rig (UV.x): 0
## the belly, 1 the upper body, 2 an arm, 3 its rock club and scythe (it flexes at the wrist), 4
## the abdomen (it sways), 5 the ovipositor (it sways and pulses), 10 + k leg k.
static func grappler() -> ArrayMesh:
	var st := _begin()
	var skin := Color(0.86, 0.78, 0.62)
	var skin2 := Color(0.72, 0.63, 0.5)
	var rib := Color(0.55, 0.46, 0.38)
	var spike := Color(0.12, 0.13, 0.14)
	var crease := Color(0.38, 0.3, 0.24)
	var fold := Color(0.93, 0.86, 0.74)
	var lip := Color(0.62, 0.32, 0.3)
	var gum := Color(0.3, 0.06, 0.07)
	var tooth := Color(0.95, 0.92, 0.8)
	var band := Color(0.46, 0.37, 0.3)
	var flesh := Color(0.8, 0.62, 0.55)
	var pink := Color(0.86, 0.5, 0.52)
	var wet := Color(0.98, 0.78, 0.8)
	var scythe := Color(0.16, 0.14, 0.13)
	# Broad ribbed torso (the belly under it is the lower body; the rest rocks over the hips).
	_part = Vector2.ZERO
	_surf = SURF_SKIN
	_grp = G_BELLY
	_cube(st, Vector3(0, 4.7, 0.6), Vector3(5.8, 1.0, 4.0), skin2)
	_part = Vector2(1.0, 0.0)
	_grp = G_CHEST
	_cube(st, Vector3(0, 5.9, 0.6), Vector3(8.0, 2.8, 5.0), skin)
	_grp = G_BACK
	_cube(st, Vector3(0, 7.6, 0.8), Vector3(6.4, 1.6, 4.0), skin)
	_grp = G_RIBS
	_surf = SURF_RIDGE
	for k in 3:
		_cube(st, Vector3(0, 5.0 + k * 0.85, -1.95), Vector3(6.4 - k * 0.6, 0.3, 0.12), rib)
	_surf = SURF_SKIN
	# Tall neck, craned forward, and the head: a lumpy mass of pale flesh that's almost a face and
	# wrong, tipped down at you. (Built in its own frame hx: face toward -z.)
	_grp = G_HEAD
	_limb(st, Vector3(0, 7.8, 0.2), Vector3(0, 9.5, -0.7), 1.5, skin2)
	var hx := Transform3D(Basis(Vector3.RIGHT, -0.2), G_HEAD_C)
	var hb := hx.basis
	_cube_xf(st, hx * Transform3D(Basis(), Vector3(0, 0.35, 0)), Vector3(2.5, 2.0, 2.1), skin)  # the cranium
	_cube_xf(st, hx * Transform3D(Basis(), Vector3(0, -0.95, -0.05)), Vector3(2.2, 1.3, 1.9), skin2)  # the jaw
	_cube_xf(st, hx * Transform3D(Basis(Vector3.BACK, 0.12), Vector3(0.1, 1.45, 0.2)), Vector3(1.9, 0.7, 1.7), skin)  # lumps on top,
	_cube_xf(st, hx * Transform3D(Basis(), Vector3(0.95, 1.05, 0.1)), Vector3(0.9, 0.9, 1.0), skin2)  # lopsided
	_cube_xf(st, hx * Transform3D(Basis(), Vector3(0, 0.72, -1.02)), Vector3(2.6, 0.42, 0.45), fold)  # the brow, overhanging
	# The grimace: clenched square teeth (two ivory rows, their gaps not lined up), the lips pulled
	# back off them and the corners dragged down.
	var fz := -1.07
	_plate(st, hx * Vector3(0, -0.8, fz), 2.0, 0.95, 0.0, gum, hb)
	_surf = SURF_PLAIN
	_plate(st, hx * Vector3(0, -0.58, fz - 0.02), 1.8, 0.42, 0.0, tooth, hb)
	_plate(st, hx * Vector3(0, -1.02, fz - 0.02), 1.6, 0.4, 0.0, tooth, hb)
	_surf = SURF_SKIN
	for gx in [-0.6, -0.2, 0.25, 0.62]:
		_plate(st, hx * Vector3(gx, -0.58, fz - 0.04), 0.07, 0.42, 0.0, gum, hb)
	for gx in [-0.45, -0.02, 0.4]:
		_plate(st, hx * Vector3(gx, -1.02, fz - 0.04), 0.07, 0.4, 0.0, gum, hb)
	_cube_xf(st, hx * Transform3D(Basis(), Vector3(0, -0.26, fz - 0.03)), Vector3(2.1, 0.22, 0.18), lip)
	_cube_xf(st, hx * Transform3D(Basis(), Vector3(0, -1.33, fz - 0.03)), Vector3(1.1, 0.22, 0.18), lip)
	for side in [-1.0, 1.0]:
		# (the lower lip's ends sag, and the corners are dragged down past them: the frown)
		_cube_xf(st, hx * Transform3D(Basis(Vector3.BACK, side * 0.32), Vector3(side * 0.72, -1.41, fz - 0.03)), Vector3(0.5, 0.2, 0.17), lip)
		_cube_xf(st, hx * Transform3D(Basis(Vector3.BACK, side * 1.05), Vector3(side * 1.08, -1.2, fz - 0.01)), Vector3(0.75, 0.17, 0.15), lip)
	# No eyes: puckered pits where they'd be (a dark crease, a sagging fold over it and another
	# under, a sunken hole), a crease down between them and deep fold bands across the brow.
	for side in [-1.0, 1.0]:
		_plate(st, hx * Vector3(side * 0.6, 0.2, fz), 0.6, 0.16, -side * 0.1, crease, hb)
		_plate(st, hx * Vector3(side * 0.62, 0.36, fz - 0.02), 0.82, 0.15, -side * 0.28, fold, hb)
		_plate(st, hx * Vector3(side * 0.58, 0.04, fz - 0.02), 0.62, 0.12, side * 0.16, fold, hb)
		_plate(st, hx * Vector3(side * 0.66, 0.2, fz - 0.03), 0.16, 0.16, 0.0, Color(0.16, 0.08, 0.07), hb)
	_plate(st, hx * Vector3(0, 0.3, fz - 0.01), 0.12, 0.5, 0.0, crease, hb)
	for k in 3:
		var y := 1.0 + k * 0.24
		_cube_xf(st, hx * Transform3D(Basis(Vector3.BACK, 0.04 * (k - 1)), Vector3(0, y, fz + 0.02)), Vector3(2.2 - k * 0.35, 0.12, 0.12), fold)
		_plate(st, hx * Vector3(0, y + 0.12, fz + 0.03), 2.0 - k * 0.35, 0.07, 0.0, crease, hb)
	# Dark spikes jutting from the shoulders and back.
	var spikes := [[Vector3(4.1, 8.2, 0.0), Vector3(0, 0, -50)], [Vector3(-4.1, 8.2, 0.0), Vector3(0, 0, 50)],
		[Vector3(4.6, 7.0, 2.4), Vector3(30, 0, -70)], [Vector3(-4.6, 7.0, 2.4), Vector3(30, 0, 70)],
		[Vector3(2.2, 8.8, 2.4), Vector3(40, 0, -25)], [Vector3(-2.2, 8.8, 2.4), Vector3(40, 0, 25)]]
	_grp = G_SPIKES
	_surf = SURF_CHITIN
	for sp in spikes:
		var b := Basis.from_euler(Vector3(deg_to_rad(sp[1].x), deg_to_rad(sp[1].y), deg_to_rad(sp[1].z)))
		_cube_xf(st, Transform3D(b, sp[0]), Vector3(0.5, 2.6, 0.5), spike)
	# The abdomen: long, segmented, banded with chitin (flesh and dark band in turn), tapering and
	# drooping behind it...
	_part = Vector2(4.0, 0.0)
	_grp = G_ABDOMEN
	_surf = SURF_SKIN
	for i in G_ABD.size() - 1:
		var a: Array = G_ABD[i]
		var b: Array = G_ABD[i + 1]
		var w := (float(a[1]) + float(b[1])) * 0.5
		var h := (float(a[2]) + float(b[2])) * 0.5
		var d: Vector3 = (b[0] as Vector3) - (a[0] as Vector3)
		var xf := Transform3D(Basis.looking_at(d, Vector3.UP), ((a[0] as Vector3) + (b[0] as Vector3)) * 0.5)
		_cube_xf(st, xf, Vector3(w * 2.0, h * 2.0, d.length() * 0.8), flesh if i % 2 == 0 else skin2)
		_surf = SURF_CHITIN
		_cube_xf(st, Transform3D(xf.basis, (b[0] as Vector3) - d.normalized() * 0.15), Vector3(float(b[1]) * 2.1, float(b[2]) * 2.1, 0.6), band)
		_surf = SURF_SKIN
	# ...to the ovipositor: a wet pink tube curling down, its tip slightly open (lips peeled back
	# round a dark red slit, a glistening bead at it).
	_part = Vector2(5.0, 0.0)
	_grp = G_OVI_GRP
	for i in G_OVI.size() - 1:
		_limb(st, G_OVI[i], G_OVI[i + 1], 1.1 - i * 0.2, pink if i % 2 == 0 else flesh)
	var tip: Vector3 = G_OVI[G_OVI.size() - 1]
	var ax: Vector3 = (tip - (G_OVI[G_OVI.size() - 2] as Vector3)).normalized()
	for k in 3:
		var u := Basis(ax, TAU * k / 3.0) * Vector3(1, 0, 0).slide(ax).normalized()
		_spike(st, tip + u * 0.2, tip + ax * 0.9 + u * 0.75, 0.5, pink.lightened(0.1))
	_cube_xf(st, Transform3D(Basis.looking_at(ax, Vector3.UP), tip + ax * 0.3), Vector3(0.35, 0.35, 0.5), Color(0.45, 0.05, 0.1))
	_cube(st, tip + ax * 0.55 + Vector3(0, -0.15, 0), Vector3(0.22, 0.22, 0.22), wet)
	for side in [-1.0, 1.0]:
		# Short thick arm down and forward to the wrist...
		_part = Vector2(2.0, 0.0)
		_grp = G_ARM_L if side < 0.0 else G_ARM_R
		var sh := Vector3(side * G_SHOULDER.x, G_SHOULDER.y, G_SHOULDER.z)
		var wr := Vector3(side * G_WRIST.x, G_WRIST.y, G_WRIST.z)
		_surf = SURF_RIDGE
		_limb(st, sh, wr, 1.6, skin2)
		_surf = SURF_ROCK
		# ...a HUGE boulder of a club on it (a lumpy faceted mass, widest just past the wrist,
		# tapering forward and a little inward to a blunt wedge), and growing out of its end a
		# long curved chitin scythe, hooking down and in, with a shorter talon off its outside.
		_part = Vector2(3.0, 0.0)
		_grp += 1  # (its club)
		var o: float = side * 0.5
		_rock(st, [Vector3(side * 4.4 + o, 5.4, -2.6), Vector3(side * 4.9 + o, 5.2, -4.1), Vector3(side * 4.6 + o, 5.4, -6.0),
			Vector3(side * 3.9 + o, 5.7, -7.7), Vector3(side * 3.2 + o, 5.9, -8.9)], [1.3, 2.5, 2.3, 1.6, 0.8], 6, 11 + int(side))
		for k in 3:  # crude shards of rock jutting off it
			var sb := Vector3(side * (4.7 + 0.9 * k * 0.5) + o, 6.7 - k * 0.9, -4.0 - k * 1.5)
			_spike(st, sb, sb + Vector3(side * 2.3, 1.2 - k * 0.6, -0.5), 1.1, _ROCK_EDGE.darkened(0.15 * k))
		_surf = SURF_RIDGE
		var c0 := Vector3(side * 3.2 + o, 5.9, -8.6)
		var c1 := Vector3(side * 3.0 + o, 5.4, -10.8)
		var c2 := Vector3(side * 2.5 + o, 4.1, -12.5)
		_limb(st, c0, c1, 0.95, scythe)
		_limb(st, c1, c2, 0.75, scythe.lightened(0.08))
		_spike(st, c2, Vector3(side * 1.9 + o, 2.0, -13.2), 0.6, Color(0.3, 0.27, 0.24))
		var t0 := Vector3(side * 5.6 + o, 5.0, -5.6)
		_spike(st, t0, Vector3(side * 6.2 + o, 3.4, -8.6), 0.6, scythe)
		# Legs: thigh out from the belly, splayed wide, shin down to a dark foot.
		for k in 3:
			_part = Vector2(10.0 + k, 0.0)
			_grp = (G_LEG_L if side < 0.0 else G_LEG_R) + k
			var z := -1.1 + k * 2.0
			var hip := Vector3(side * G_HIP_X, G_HIP_Y, z)
			var knee := Vector3(side * 5.8, 5.3, z * 1.15)  # (arched high, like a spider's)
			var foot := Vector3(side * 6.6, 0.7, z * 1.25)
			_surf = SURF_SKIN
			_limb(st, hip, knee, 1.0, skin2)
			_limb(st, knee, foot, 0.85, skin)
			_surf = SURF_CHITIN
			_cube(st, Vector3(foot.x, 0.55, foot.z), Vector3(1.2, 1.1, 1.3), spike)
	_part = Vector2.ZERO
	_grp = 0
	_surf = SURF_CHITIN
	return _scaled(_end(st), GRAPPLER_SCALE)


## A flat face detail: one quad at c facing -z (w x h, rolled by `roll` about z). Two triangles
## where a box would be twelve: the Grappler's grimace, its creases and folds.
static func _plate(st: SurfaceTool, c: Vector3, w: float, h: float, roll: float, col: Color, frame := Basis()) -> void:
	var b := frame * Basis(Vector3.BACK, roll)
	var u := b * Vector3(w * 0.5, 0, 0)
	var v := b * Vector3(0, h * 0.5, 0)
	var f := frame * Vector3.FORWARD
	_tri(st, c - u - v, c + u - v, c + u + v, f, col)
	_tri(st, c - u - v, c + u + v, c - u + v, f, col)


## Rock: dark grey-brown, lighter on the ridges between facets, a few dark cracks.
const _ROCK := Color(0.34, 0.29, 0.24)
const _ROCK_DARK := Color(0.19, 0.16, 0.13)
const _ROCK_EDGE := Color(0.66, 0.6, 0.52)
const _ROCK_CRACK := Color(0.08, 0.06, 0.05)


## A crude boulder along `pts`: rings of `sides` corners at radii `radii`, each corner pushed in
## or out at random (sd) so the faces come out irregular and faceted; corners pushed out are
## lit pale (the facet edges catch the light), and a few faces are cracks. Both ends capped, the
## last one blunt.
static func _rock(st: SurfaceTool, pts: Array, radii: Array, sides: int, sd: int) -> void:
	var rings := []
	var bumps := []
	for i in pts.size():
		var tng: Vector3 = ((pts[mini(i + 1, pts.size() - 1)] as Vector3) - (pts[maxi(i - 1, 0)] as Vector3)).normalized()
		var ref := Vector3.UP if absf(tng.y) < 0.9 else Vector3.BACK
		var u := tng.cross(ref).normalized()
		var v := u.cross(tng).normalized()
		var ring := []
		var bump := []
		for k in sides:
			var h := _hash(sd * 131 + i * 17 + k)
			var a := TAU * (k + 0.3 * h) / sides
			var r := float(radii[i]) * (0.7 + 0.55 * h)
			ring.append((pts[i] as Vector3) + (u * cos(a) + v * sin(a)) * r + tng * (_hash(sd * 7 + i * 29 + k * 3) - 0.5) * 0.5)
			bump.append(h)
		rings.append(ring)
		bumps.append(bump)
	for i in pts.size() - 1:
		var c: Vector3 = ((pts[i] as Vector3) + (pts[i + 1] as Vector3)) * 0.5
		for k in sides:
			var k2 := (k + 1) % sides
			var q := [rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k]]
			var bq := [bumps[i][k], bumps[i][k2], bumps[i + 1][k2], bumps[i + 1][k]]
			var cols := []
			var crack := _hash(sd * 53 + i * 11 + k) < 0.12
			for j in 4:
				cols.append(_ROCK_CRACK if crack else (_ROCK_EDGE if float(bq[j]) > 0.62 else (_ROCK if float(bq[j]) > 0.3 else _ROCK_DARK)))
			var o: Vector3 = ((q[0] as Vector3) + (q[1] as Vector3) + (q[2] as Vector3) + (q[3] as Vector3)) * 0.25 - c
			_tri_c(st, q[0], q[1], q[2], o, [cols[0], cols[1], cols[2]])
			_tri_c(st, q[0], q[2], q[3], o, [cols[0], cols[2], cols[3]])
	for e in [0, pts.size() - 1]:
		var back: Vector3 = pts[1 if e == 0 else e - 1]
		var tip: Vector3 = (pts[e] as Vector3) + ((pts[e] as Vector3) - back).normalized() * float(radii[e]) * 0.5
		for k in sides:
			var a: Vector3 = rings[e][k]
			var b: Vector3 = rings[e][(k + 1) % sides]
			_tri_c(st, a, b, tip, tip - (pts[e] as Vector3), [_ROCK_EDGE if float(bumps[e][k]) > 0.6 else _ROCK, _ROCK, _ROCK_DARK])


## The far stand-in: body and neck, the two rock clubs and their scythes held out in front, the
## legs splayed wide, the abdomen trailing behind.
static func grappler_far() -> ArrayMesh:
	var st := _begin()
	var skin := Color(0.6, 0.55, 0.5)
	_cube(st, Vector3(0, 5.6, 0.6), Vector3(8.0, 5.0, 5.0), skin)
	_cube(st, Vector3(0, 10.4, -0.55), Vector3(2.5, 4.0, 2.1), skin)
	_cube(st, Vector3(0, 4.9, 7.0), Vector3(6.0, 4.2, 8.8), Color(0.62, 0.5, 0.44))
	_cube(st, Vector3(0, 2.8, 13.6), Vector3(2.0, 2.4, 5.0), Color(0.7, 0.45, 0.45))
	for side in [-1.0, 1.0]:
		_cube(st, Vector3(side * 4.9, 5.5, -5.6), Vector3(3.6, 3.6, 6.0), _ROCK)
		_cube(st, Vector3(side * 3.3, 5.4, -11.3), Vector3(1.0, 1.4, 5.4), Color(0.16, 0.14, 0.13))
		_cube(st, Vector3(side * 4.9, 2.4, 0.9), Vector3(3.6, 4.8, 5.2), skin)
	return _scaled(_end(st), GRAPPLER_SCALE)


## Destroyer-class (docs/art/destroyer_custom_ref.png, the authority sheet): the heavy charger, an
## armoured triceratops of a quadruped. About a TSF's height (17 m to the top of its frill) and
## twice its width (a 24 m frill), ~31 m long. One giant frill-shield dominates the front: an
## arrowhead's sharp prow low over the ground (its lip at Swarm.D_RIM_Y) rising up and back over
## the head and shoulders, fanning out wide to pointed corners, made of a few large cracked
## mottled purple chitin plates with dark red membrane in the seams. Behind it the body is long,
## low and heavy, slung between four thick pillar legs of dark red striated muscle, its back bare
## flesh but for a modest bony ridge down the spine. Two small pale skull faces peer out under
## the prow. Only the frill is armour: the legs low down and out past its lip (Swarm.D_LIP_X) and
## the bare back and flanks behind it are its weak points (Swarm.weak_point, Swarm.back_point).
## ~1k triangles.
## Leg vertices below DESTROYER_LEG_Y are the ones the swarm shader swings (the lip stays above).
const DESTROYER_LEG_Y := 2.2
## The frill's lofted rows, bottom (the prow's lip) to top: left edge, middle, centre (the right
## half mirrors). Each row is a shallow V pointing forward; the rows climb, widen and sweep back.
## Swarm's D_FRILL (the deflection surface) follows the same numbers.
const _D_SECTIONS := [
	[Vector3(-6.0, 5.6, -11.8), Vector3(-3.0, 5.0, -15.0), Vector3(0, 4.6, -17.6)],
	[Vector3(-10.4, 9.0, -9.8), Vector3(-5.2, 9.4, -13.2), Vector3(0, 9.6, -15.8)],
	[Vector3(-12.2, 13.6, -7.6), Vector3(-6.1, 14.3, -10.6), Vector3(0, 14.6, -13.0)],
	[Vector3(-10.0, 15.8, -5.6), Vector3(-5.0, 16.8, -8.0), Vector3(0, 17.6, -10.0)],
]
const _D_CENTRE := Vector3(0, 7.0, -2.0)
## The top of the bare back, (z, height), from under the frill to the tail (the body's tube).
const _D_SPINE := [Vector2(-5.0, 11.0), Vector2(0.0, 11.5), Vector2(7.0, 11.4), Vector2(12.0, 10.0), Vector2(15.0, 8.0)]
## The legs, front then rear, left side (x mirrors): [shoulder, thigh, knee, shin, ankle] and the
## radius at each: thick pillars, the forelimbs the heaviest.
const _D_LEGS := [
	[[Vector3(-5.6, 9.4, -6.8), Vector3(-8.6, 7.4, -7.4), Vector3(-10.6, 4.8, -8.0), Vector3(-11.0, 2.8, -8.4), Vector3(-11.2, 1.3, -8.6)],
		[4.0, 4.6, 3.4, 2.9, 3.1]],
	[[Vector3(-5.4, 9.6, 6.0), Vector3(-7.4, 8.0, 7.0), Vector3(-9.2, 5.0, 6.2), Vector3(-9.9, 2.8, 6.8), Vector3(-10.3, 1.3, 6.6)],
		[3.4, 3.8, 2.9, 2.6, 2.8]],
]
## Chitin: purple living armour with a hint of green, oily like a beetle's shell, mottled. Alpha
## 0.5 marks it for the swarm shader's iridescent sheen (purple face-on, green at a glance).
const _D_PEARL := [Color(0.5, 0.34, 0.58, 0.5), Color(0.36, 0.44, 0.44, 0.5), Color(0.44, 0.3, 0.5, 0.5), Color(0.56, 0.4, 0.6, 0.5), Color(0.38, 0.4, 0.46, 0.5)]
const _D_SILVER := Color(0.47, 0.33, 0.55, 0.5)
const _D_EDGE := Color(0.26, 0.18, 0.28, 0.5)
const _D_CHITIN_DARK := Color(0.2, 0.13, 0.24)
const _D_CHITIN_GREEN := Color(0.3, 0.5, 0.4)
const _D_VEIN := Color(0.36, 0.07, 0.15)
## Pale plated claws and the armour caps on the legs.
const _D_PALE := Color(0.76, 0.74, 0.76)
const _D_SEAM := Color(0.24, 0.03, 0.05)
const _D_FLESH := [Color(0.44, 0.14, 0.15), Color(0.3, 0.08, 0.1), Color(0.52, 0.2, 0.2), Color(0.36, 0.11, 0.13)]
const _D_BONE := Color(0.9, 0.87, 0.82)


static func destroyer() -> ArrayMesh:
	var st := _begin()
	_part = Vector2.ZERO
	var frill := _d_profiles(_D_SECTIONS)
	var dark := Color(0.2, 0.03, 0.04)
	# The long, low body slung between the legs: bare red muscle along the back and flanks.
	_grp = D_BODY
	_surf = SURF_SKIN
	_tube(st, [Vector3(0, 7.0, -13.0), Vector3(0, 7.6, -7.0), Vector3(0, 7.8, 0.0), Vector3(0, 7.8, 7.0), Vector3(0, 7.4, 12.0), Vector3(0, 7.0, 15.0)],
		[3.4, 6.0, 6.6, 6.4, 4.6, 1.8], 8, _D_FLESH, 0.56, true)
	_surf = SURF_CHITIN
	# A pale armoured keel under the belly.
	_spike(st, Vector3(0, 4.4, -1.0), Vector3(0, 2.9, 1.4), 2.6, _D_EDGE)
	# The frill: a few big cracked plates over the red membrane, its back dull dark chitin.
	_grp = D_FRILL
	_d_shell(st, frill, _D_CENTRE, 0.5, 0.55, 11)
	_loft(st, frill, [_D_EDGE], _D_CENTRE, -0.7)
	# The keel: a raised ridge up the frill's middle from the prow to the top.
	for i in frill.size() - 1:
		var a: Vector3 = frill[i][2]
		var b: Vector3 = frill[i + 1][2]
		var up := ((a + b) * 0.5 - _D_CENTRE).normalized()
		var sd := Vector3(1.0, 0, 0)
		_tri(st, a - sd, b - sd, b + up * 0.9, up - sd, _D_SILVER)
		_tri(st, a - sd, b + up * 0.9, a + up * 0.9, up - sd, _D_SILVER)
		_tri(st, a + sd, b + sd, b + up * 0.9, up + sd, _D_PEARL[i % 5])
		_tri(st, a + sd, b + up * 0.9, a + up * 0.9, up + sd, _D_PEARL[i % 5])
	# The frill's pointed edges: flat points drawn out in its own plane at the side corners and
	# along the top.
	var n := frill.size()
	for side in [0, 4]:
		var sx := -1.0 if side == 0 else 1.0
		for i in [1, 2]:
			var p: Vector3 = frill[i][side]
			var along: Vector3 = (frill[i + 1][side] - frill[i - 1][side]).normalized()
			_tri(st, p - along * 1.8, p + along * 1.8, p + Vector3(sx * 3.0, 0.3, 2.2), Vector3.UP, _D_SILVER)
	for j in 5:
		var p: Vector3 = frill[n - 1][j]
		var q: Vector3 = frill[n - 2][j]
		var tip := p + (p - q).normalized() * (2.6 if j == 2 else 1.8) + Vector3((j - 2.0) * 0.6, 0, 0)
		var w := Vector3(1.5, 0, 0)
		_tri(st, p - w, p + w, tip, Vector3.BACK, _D_SILVER if j % 2 == 0 else _D_PEARL[j])
	# A modest bony ridge down the spine.
	_grp = D_SPINE
	for k in 8:
		var t := k / 7.0
		var z := lerpf(-3.0, 13.0, t)
		var y := _row_y(_D_SPINE, z) - 0.2
		var hgt := lerpf(1.6, 0.7, t)
		_blade(st, Vector3(0, y, z), 1.6, 0.6, Vector3(0, hgt, 1.0), _D_SILVER if k % 2 == 0 else _D_PEARL[k % 5])
	# Two small pale skull faces peering out low under the prow.
	_grp = D_FACES
	for sx in [-1.0, 1.0]:
		# (angled a little outward, a jagged faceted skull: brow, cheekbones, a pointed jaw)
		_surf = SURF_SKIN
		_tube(st, [Vector3(sx * 1.6, 7.0, -11.0), Vector3(sx * 2.4, 5.2, -14.0)], [1.8, 1.4], 6, [_D_FLESH[1], _D_FLESH[0]], 1.0, false)
		_surf = SURF_CHITIN
		_tube(st, [Vector3(sx * 2.4, 5.0, -14.0), Vector3(sx * 3.0, 4.1, -16.4), Vector3(sx * 3.4, 3.0, -17.9)], [1.9, 1.5, 0.45], 5,
			[_D_BONE, Color(0.8, 0.77, 0.72)], 1.0, true)
		_spike(st, Vector3(sx * 2.9, 5.0, -15.6), Vector3(sx * 3.1, 5.3, -17.0), 1.6, _D_BONE)  # brow
		for ex in [-0.7, 0.7]:
			_spike(st, Vector3(sx * 3.0 + ex, 3.9, -15.8), Vector3(sx * 3.0 + ex * 2.0, 3.6, -16.4), 0.9, Color(0.82, 0.78, 0.72))  # cheekbones
			var e := Vector3(sx * 3.0 + ex * 0.8, 4.4, -16.6)
			_spike(st, e, e + Vector3(ex * 0.3, 0.0, -0.5), 0.6, Color(0.55, 0.05, 0.06))
		_spike(st, Vector3(sx * 3.3, 3.2, -17.4), Vector3(sx * 3.5, 2.8, -18.4), 0.8, dark)  # the mouth
	# Four thick pillar legs of dark red striated muscle, broad pale plates on the shoulders,
	# haunches and knees, and pale claws dug in forward.
	for side in [-1.0, 1.0]:
		for li in _D_LEGS.size():
			_part = Vector2(1.0 + li, 0.0)
			_grp = D_LEG + li * 2 + (0 if side < 0.0 else 1)
			var lg: Array = _D_LEGS[li]
			var pts: Array = []
			for p in lg[0]:
				pts.append(Vector3(p.x * -side, p.y, p.z))
			_surf = SURF_SKIN
			_tube(st, pts, lg[1], 8, _D_FLESH, 1.0, false)
			_surf = SURF_CHITIN
			var out := Vector3(side, 0, 0)
			var fwd := Vector3(0, 0, -1)
			var th: Vector3 = pts[1]
			var r: float = lg[1][1]
			var pb := th + (out * 0.75 + Vector3.UP * 0.66).normalized() * (r - 0.2)
			_spike(st, pb, pb + (out * 0.75 + Vector3.UP * 0.66).normalized() * 0.7, r * 1.1, _D_SILVER)
			var kn: Vector3 = pts[2]
			var kd := (out * 0.7 + fwd).normalized()
			_spike(st, kn + kd * (float(lg[1][2]) - 0.3), kn + kd * (float(lg[1][2]) + 0.4), 2.2, _D_PEARL[li + 2])
			var an: Vector3 = pts[4]
			for k in 3:
				var a := deg_to_rad(-25.0 + k * 30.0)
				var dir := fwd * cos(a) + out * sin(a)
				var base := Vector3(an.x, 1.6, an.z) + dir * 1.8
				_spike(st, base, Vector3(an.x, 0.0, an.z) + dir * 4.0, 1.9, _D_PALE if k != 1 else _D_PALE.darkened(0.15))
	_part = Vector2.ZERO
	_grp = 0
	return _end(st)


## The far stand-in: the same frill, body and legs in ~60 triangles.
static func destroyer_far() -> ArrayMesh:
	var st := _begin()
	var secs := []
	for i in [0, 2, 3]:
		var s: Array = _D_SECTIONS[i]
		secs.append([s[0], s[2], Vector3(-s[0].x, s[0].y, s[0].z)])
	_loft(st, secs, [_D_SILVER, _D_PEARL[1]], _D_CENTRE, 0.0)
	_loft(st, secs, [_D_EDGE], _D_CENTRE, -0.4)
	_cube(st, Vector3(0, 7.8, 1.0), Vector3(12.0, 7.0, 26.0), _D_FLESH[0])
	for z in [-8.0, 6.6]:
		_cube(st, Vector3(0, 3.8, z), Vector3(24.0, 7.6, 5.0), _D_FLESH[1])
	return _end(st)


## Each section as a full profile, left edge over the centre to the right edge.
static func _d_profiles(half: Array) -> Array:
	var out := []
	for s in half:
		var p: Array = s.duplicate()
		for j in range(s.size() - 2, -1, -1):
			p.append(Vector3(-s[j].x, s[j].y, s[j].z))
		out.append(p)
	return out


## The back's height at z (_D_SPINE, for the spine's ridge).
static func _row_y(pts: Array, z: float) -> float:
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		if z <= b.x or i == pts.size() - 2:
			return lerpf(a.y, b.y, clampf((z - a.x) / (b.x - a.x), 0.0, 1.0))
	return 0.0


## Cracked armour over lofted profiles: each quad a big plate, some cracked across a diagonal,
## each shrunk toward its middle, lifted a touch (some more than others) with a thin dark edge,
## its corners tinted toward different pearl hues. Inner points are nudged about (`jitter`) so
## the plates come out irregular. Under them a dark red membrane fills the seams.
static func _d_shell(st: SurfaceTool, secs: Array, centre: Vector3, jitter: float, thick: float, sd: int) -> void:
	var rows := []
	for r in secs.size():
		rows.append((secs[r] as Array).duplicate())
	for r in range(1, rows.size() - 1):
		for j in range(1, rows[r].size() - 1):
			var hj := Vector3(_hash(sd + r * 41 + j * 3) - 0.5, _hash(sd + r * 43 + j * 5 + 1) - 0.5, _hash(sd + r * 47 + j * 7 + 2) - 0.5)
			rows[r][j] = rows[r][j] + hj * jitter * 2.0
	for i in rows.size() - 1:
		var r0: Array = rows[i]
		var r1: Array = rows[i + 1]
		for j in r0.size() - 1:
			var q := [r0[j], r0[j + 1], r1[j + 1], r1[j]]
			var mid: Vector3 = (q[0] + q[1] + q[2] + q[3]) * 0.25
			var out := (mid - centre).normalized()
			var lin := []
			for p in q:
				lin.append(p - out * 0.25)
			_tri(st, lin[0], lin[1], lin[2], out, _D_SEAM)
			_tri(st, lin[0], lin[2], lin[3], out, _D_SEAM)
			var h := _hash(sd + i * 97 + j * 7)
			var parts := [q]
			if h < 0.3:
				parts = [[q[0], q[1], q[2]], [q[0], q[2], q[3]]]
			elif h < 0.5:
				parts = [[q[0], q[1], q[3]], [q[1], q[2], q[3]]]
			for k in parts.size():
				_d_plate(st, parts[k], out, _hash(sd * 3 + i * 13 + j * 17 + k), thick)


## One plate (a triangle or quad): shrunk toward its middle, lifted, a thin dark edge.
static func _d_plate(st: SurfaceTool, t: Array, out: Vector3, h: float, thick: float) -> void:
	var m := t.size()
	var g := Vector3.ZERO
	for p in t:
		g += p
	g /= m
	var nrm: Vector3 = (t[1] - t[0]).cross(t[m - 1] - t[0])
	if m == 4:
		nrm += (t[3] - t[2]).cross(t[1] - t[2])
	nrm = nrm.normalized()
	if nrm.dot(out) < 0.0:
		nrm = -nrm
	var lift := 0.05 + h * 0.35
	var top := []
	var bot := []
	for p in t:
		var q: Vector3 = g + (p - g) * 0.93
		top.append(q + nrm * lift)
		bot.append(q - nrm * thick)
	# The face as a fan round its middle (corners, edge midpoints, centre) so the colour can be
	# mottled across it: brighter and more alive in the middle, duller and darker to the edges,
	# dark red veins creeping in from some seams.
	var ctr: Vector3 = g + nrm * lift
	var ring := []
	var rc := []
	for k in m:
		var k2 := (k + 1) % m
		ring.append(top[k])
		rc.append(_d_chitin(top[k], h, 1.0))
		var mp: Vector3 = (top[k] + top[k2]) * 0.5
		ring.append(mp)
		var mc := _d_chitin(mp, h, 0.7)
		if _hash(int(h * 9973.0) + k * 31) < 0.35:
			mc = mc.lerp(_D_VEIN, 0.7)
		rc.append(mc)
	var cc := _d_chitin(ctr, h, 0.0)
	cc = cc.lerp(Color(0.8, 0.7, 0.92, 0.5) if h < 0.6 else Color(0.62, 0.86, 0.8, 0.5), 0.4)  # the oily sheen's highlight
	for k in ring.size():
		var k2 := (k + 1) % ring.size()
		_tri_c(st, ctr, ring[k], ring[k2], nrm, [cc, rc[k], rc[k2]])
	for k in m:
		var k2 := (k + 1) % m
		var side_out: Vector3 = ((top[k] + top[k2]) * 0.5 - g)
		_tri(st, top[k], top[k2], bot[k2], side_out, _D_EDGE)
		_tri(st, top[k], bot[k2], bot[k], side_out, _D_EDGE)


## A chitin colour at p on a plate (h: the plate's own random number; edge: 0 middle .. 1 rim):
## purple with blotches of green, lighter and darker patches, duller toward the rim.
static func _d_chitin(p: Vector3, h: float, edge: float) -> Color:
	var wave := sin(p.x * 0.55 + p.y * 0.4 + h * 6.3) * cos(p.z * 0.5 - p.y * 0.35 + h * 3.1)
	var green := clampf(0.15 + 0.45 * wave + (h - 0.5) * 0.5, 0.0, 0.75)
	var c := _D_SILVER.lerp(_D_CHITIN_GREEN, green)
	var blot := _hash(int(floorf(p.x * 0.8) * 7.0 + floorf(p.y * 0.8) * 131.0 + floorf(p.z * 0.8) * 977.0) + int(h * 50.0))
	c = c * (0.9 + blot * 0.5)
	c = c.lerp(_D_CHITIN_DARK, edge * 0.4)
	c.a = 0.5
	return c


static func _hash(n: int) -> float:
	var v := sin(float(n) * 12.9898) * 43758.5453
	return v - floorf(v)


## A tube through `pts` with a ring of `sides` at each (radius `radii`), its faces in bands of
## `cols` running along it (striated muscle). `ys` squashes the rings' vertical axis; `caps`
## closes both ends.
static func _tube(st: SurfaceTool, pts: Array, radii: Array, sides: int, cols: Array, ys: float, caps: bool) -> void:
	var rings := []
	for i in pts.size():
		var tng: Vector3
		if i == 0:
			tng = pts[1] - pts[0]
		elif i == pts.size() - 1:
			tng = pts[i] - pts[i - 1]
		else:
			tng = (pts[i] - pts[i - 1]).normalized() + (pts[i + 1] - pts[i]).normalized()
		tng = tng.normalized()
		var ref := Vector3.UP if absf(tng.y) < 0.9 else Vector3.BACK
		var u := tng.cross(ref).normalized()
		var v := u.cross(tng).normalized()
		var ring := []
		for k in sides:
			var a := TAU * (k + 0.5) / sides
			var off: Vector3 = (u * cos(a) + v * sin(a) * ys) * float(radii[i])
			ring.append(pts[i] + off)
		rings.append(ring)
	for i in pts.size() - 1:
		var c: Vector3 = (pts[i] + pts[i + 1]) * 0.5
		for k in sides:
			var k2 := (k + 1) % sides
			var col: Color = cols[k % cols.size()]
			var a: Vector3 = rings[i][k]
			var b: Vector3 = rings[i][k2]
			var cc: Vector3 = rings[i + 1][k2]
			var d: Vector3 = rings[i + 1][k]
			var o := (a + b + cc + d) * 0.25 - c
			_tri(st, a, b, cc, o, col)
			_tri(st, a, cc, d, o, col)
	if caps:
		for e in [0, pts.size() - 1]:
			var tip: Vector3 = pts[e] + (pts[e] - pts[1 if e == 0 else e - 1]).normalized() * float(radii[e]) * 0.6
			for k in sides:
				_tri(st, rings[e][k], rings[e][(k + 1) % sides], tip, tip - pts[e], cols[k % cols.size()])


## A four-sided spike from a square base (w across) at `base` to `tip`.
static func _spike(st: SurfaceTool, base: Vector3, tip: Vector3, w: float, col: Color) -> void:
	var ax := (tip - base).normalized()
	var ref := Vector3.UP if absf(ax.y) < 0.9 else Vector3.BACK
	var u := ax.cross(ref).normalized() * w * 0.5
	var v := u.cross(ax).normalized() * w * 0.5
	var cs := [base + u, base + v, base - u, base - v]
	for k in 4:
		var a: Vector3 = cs[k]
		var b: Vector3 = cs[(k + 1) % 4]
		var mid := (a + b) * 0.5 - base
		_tri(st, a, b, tip, mid, col.darkened(0.12 * (k % 2)))
	_tri(st, cs[0], cs[1], cs[2], -ax, col.darkened(0.3))
	_tri(st, cs[0], cs[2], cs[3], -ax, col.darkened(0.3))


## _spike without its base (a hoof planted on the ground: never seen). 4 triangles.
static func _spike_open(st: SurfaceTool, base: Vector3, tip: Vector3, w: float, col: Color) -> void:
	var ax := (tip - base).normalized()
	var ref := Vector3.UP if absf(ax.y) < 0.9 else Vector3.BACK
	var u := ax.cross(ref).normalized() * w * 0.5
	var v := u.cross(ax).normalized() * w * 0.5
	var cs := [base + u, base + v, base - u, base - v]
	for k in 4:
		var a: Vector3 = cs[k]
		var b: Vector3 = cs[(k + 1) % 4]
		_tri(st, a, b, tip, (a + b) * 0.5 - base, col.darkened(0.12 * (k % 2)))


## A flat serrated blade standing on `base`, `len` long along z, `w` thick, its point at base + tip.
static func _blade(st: SurfaceTool, base: Vector3, len: float, w: float, tip: Vector3, col: Color) -> void:
	var f := base + Vector3(0, 0, -len * 0.5)
	var b := base + Vector3(0, 0, len * 0.5)
	var l := base + Vector3(-w * 0.5, 0, 0)
	var r := base + Vector3(w * 0.5, 0, 0)
	var t := base + tip
	_tri(st, f, l, t, Vector3(-1, 0, -0.3), col)
	_tri(st, l, b, t, Vector3(-1, 0, 0.3), col.darkened(0.15))
	_tri(st, f, r, t, Vector3(1, 0, -0.3), col)
	_tri(st, r, b, t, Vector3(1, 0, 0.3), col.darkened(0.15))


## Skin between successive profiles (same point count), facing away from `centre`. `inset`
## pulls the skin toward the centre (a negative inset: a lining just inside).
static func _loft(st: SurfaceTool, secs: Array, cols: Array, centre: Vector3, inset: float) -> void:
	for i in secs.size() - 1:
		var s0: Array = secs[i]
		var s1: Array = secs[i + 1]
		for j in s0.size() - 1:
			var col: Color = cols[(i + j) % cols.size()]
			var q := [s0[j], s0[j + 1], s1[j + 1], s1[j]]
			if inset != 0.0:
				for k in 4:
					q[k] = q[k] + (centre - q[k]).normalized() * -inset
			var mid: Vector3 = (q[0] + q[1] + q[2] + q[3]) * 0.25
			var out: Vector3 = (mid - centre) * (1.0 if inset >= 0.0 else -1.0)
			_tri(st, q[0], q[1], q[2], out, col)
			_tri(st, q[0], q[2], q[3], out, col)


## One triangle, wound to face `out` (Godot's front faces are clockwise).
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, out: Vector3, col: Color) -> void:
	_tri_c(st, a, b, c, out, [col, col, col])


## One triangle with a colour per corner.
static func _tri_c(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, out: Vector3, cols: Array) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-6:
		return
	var order := [0, 2, 1] if n.dot(out) > 0.0 else [0, 1, 2]
	var vs := [a, b, c]
	for k in order:
		st.set_color(cols[k])
		st.set_uv(Vector2(_part.x, _surf))
		st.add_vertex(vs[k])
	if _rec:
		_tags.append(_grp)
		_tags.append(_grp)
		_tags.append(_grp)


## The part the triangles (and boxes) being built belong to, in UV.x, for the swarm shader: the
## Destroyer's gallop (0 the body, 1 a foreleg, 2 a hind leg, each swinging about its own
## shoulder or hip), the Tank-class and Grappler-class rigs (see tank(), grappler()).
static var _part := Vector2.ZERO
## The surface the triangles being built are made of, in UV.y, for the swarm shader's detail
## texture (assets/beta/beta_detail.png): SURF_CHITIN plates (grain, pits, worn scuffs; the default),
## SURF_SKIN fleshy parts (mottled, veined, pores), SURF_RIDGE ridged shell (bands across it),
## SURF_ROCK cracked plates (as the Destroyer's armour, which vertex alpha 0.5 marks anyway),
## SURF_PLAIN none (teeth, eyes: kept clean).
const SURF_CHITIN := 0.0
const SURF_SKIN := 1.0
const SURF_RIDGE := 2.0
const SURF_ROCK := 3.0
const SURF_PLAIN := 4.0
static var _surf := SURF_CHITIN
## Corpse variants: the damage group the triangles being built belong to (a limb, the head...),
## recorded per vertex into _tags while _rec is on (corpse builds only: the live meshes carry
## nothing extra). Set in the builders; 0 = ungrouped. (The Tank-class's corpses are its own:
## tank_dead, _tank_corpse.)
static var _grp := 0
static var _rec := false
static var _tags := PackedInt32Array()


## Laser-class (docs/art/concept/laserclass-ref.png): 3 m. Green and hairy, a stubby upright
## body topped by two huge bulbous eyes side by side, a red underside, thin legs.
static func laser() -> ArrayMesh:
	var st := _begin()
	var green := Color(0.42, 0.7, 0.52)
	var green2 := Color(0.3, 0.55, 0.4)
	var fur := Color(0.78, 0.9, 0.82)
	var red := Color(0.6, 0.1, 0.12)
	var eye := Color(0.86, 0.9, 0.88)
	var pupil := Color(0.04, 0.04, 0.06)
	# Stubby body with lumpy pale fur tufts.
	_grp = L_BODY
	_surf = SURF_SKIN
	_cube(st, Vector3(0, 1.75, 0.05), Vector3(1.3, 1.3, 1.0), green)
	_cube(st, Vector3(0, 1.75, 0.05), Vector3(1.05, 1.5, 1.2), green2)
	for p in [Vector3(-0.62, 1.95, -0.25), Vector3(0.62, 1.6, -0.2), Vector3(-0.55, 1.4, 0.3),
			Vector3(0.6, 2.1, 0.35), Vector3(0.2, 2.15, -0.6), Vector3(-0.25, 1.55, -0.62)]:
		_cube(st, p, Vector3(0.35, 0.3, 0.3), fur)
	# Red underside.
	_grp = L_UNDER
	_cube(st, Vector3(0, 1.0, 0.0), Vector3(0.95, 0.4, 0.8), red)
	# Head with the two huge bulging eyes.
	_grp = L_HEAD
	_cube(st, Vector3(0, 2.5, 0.05), Vector3(1.4, 0.4, 0.9), green)
	for side in [-1.0, 1.0]:
		_grp = L_EYE_L if side < 0.0 else L_EYE_R
		var c := Vector3(side * 0.46, 2.55, -0.2)
		_cube(st, c, Vector3(0.92, 0.88, 0.85), green2)
		_surf = SURF_PLAIN
		_cube(st, c + Vector3(0, 0.02, -0.1), Vector3(0.8, 0.78, 0.78), eye)
		_cube(st, c + Vector3(side * -0.06, 0.0, -0.5), Vector3(0.46, 0.48, 0.06), pupil)
		_cube(st, c + Vector3(side * -0.15, 0.12, -0.54), Vector3(0.12, 0.12, 0.04), Color(1, 1, 1))
		_surf = SURF_SKIN
		# Long stray hairs.
		_grp = L_HAIR
		_cube_xf(st, Transform3D(Basis(Vector3.BACK, side * deg_to_rad(-60.0)), Vector3(side * 1.05, 2.0, 0.0)), Vector3(0.05, 0.9, 0.05), fur)
		_cube_xf(st, Transform3D(Basis(Vector3.BACK, side * deg_to_rad(-110.0)), Vector3(side * 1.0, 1.45, 0.2)), Vector3(0.05, 0.8, 0.05), fur)
		# Little arms and thin legs.
		_grp = L_ARM
		_limb(st, Vector3(side * 0.6, 1.9, -0.3), Vector3(side * 0.7, 1.3, -0.5), 0.14, green)
		_grp = L_LEG_L if side < 0.0 else L_LEG_R
		_surf = SURF_CHITIN
		_limb(st, Vector3(side * 0.3, 1.0, 0.0), Vector3(side * 0.42, 0.5, -0.12), 0.18, green)
		_limb(st, Vector3(side * 0.42, 0.5, -0.12), Vector3(side * 0.4, 0.08, 0.0), 0.16, green)
		_cube(st, Vector3(side * 0.4, 0.06, -0.1), Vector3(0.26, 0.12, 0.38), green2)
		_surf = SURF_SKIN
	_grp = 0
	_surf = SURF_CHITIN
	return _end(st)


static func block(size: Vector3, col: Color) -> ArrayMesh:
	var st := _begin()
	_cube(st, Vector3(0, size.y * 0.5, 0), size, col)
	return _end(st)


static func _begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


static func _end(st: SurfaceTool) -> ArrayMesh:
	st.generate_normals()
	return st.commit()


## A box spanning from a to b, t thick.
static func _limb(st: SurfaceTool, a: Vector3, b: Vector3, t: float, col: Color) -> void:
	var d := b - a
	var up := Vector3.UP if absf(d.normalized().y) < 0.95 else Vector3.BACK
	_cube_xf(st, Transform3D(Basis.looking_at(d, up), (a + b) * 0.5), Vector3(t, t, d.length() + t * 0.5), col)


## A box with its own rotation and position.
static func _cube_xf(st: SurfaceTool, xf: Transform3D, s: Vector3, col: Color) -> void:
	var h := s * 0.5
	var corners := []
	for i in 8:
		corners.append(xf * Vector3(h.x * (1 if i & 1 else -1), h.y * (1 if i & 2 else -1), h.z * (1 if i & 4 else -1)))
	var faces := [[0, 2, 6, 4], [1, 5, 7, 3], [0, 4, 5, 1], [2, 3, 7, 6], [0, 1, 3, 2], [4, 6, 7, 5]]
	st.set_color(col)
	st.set_uv(Vector2(_part.x, _surf))
	for f in faces:
		for idx in [f[0], f[1], f[2], f[0], f[2], f[3]]:
			st.add_vertex(corners[idx])
	if _rec:
		for i in 36:
			_tags.append(_grp)


static func _cube(st: SurfaceTool, c: Vector3, s: Vector3, col: Color) -> void:
	var h := s * 0.5
	var faces := [
		[Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)],
		[Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1)],
		[Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(1, 0, 0)],
		[Vector3(0, -1, 0), Vector3(0, 0, -1), Vector3(1, 0, 0)],
		[Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)],
		[Vector3(0, 0, -1), Vector3(-1, 0, 0), Vector3(0, 1, 0)],
	]
	for f in faces:
		var n: Vector3 = f[0]
		var uu: Vector3 = f[1] * h
		var vv: Vector3 = f[2] * h
		var o := c + n * h
		var quad := [o - uu - vv, o + uu - vv, o + uu + vv, o - uu + vv]
		st.set_color(col)
		st.set_uv(Vector2(_part.x, _surf))
		for idx in [0, 2, 1, 0, 3, 2]:
			st.add_vertex(quad[idx])
	if _rec:
		for i in 36:
			_tags.append(_grp)


static func soft_dot() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 0.0)
	t.width = 64
	t.height = 64
	return t


# --- Corpse variants -------------------------------------------------------------------------
# (See the header. The Tank-class's own variants slot in beside these: tank_dead(v) on the same
# _corpse_build, a "tank" entry in CORPSE_VARIANT_N / corpse_variant.)

## Damage groups (_grp) of each kind's parts, set in the live builders.
const W_LOWER := 1  # Soldier-class: the round lower body
const W_TORSO := 2
const W_NECK := 3
const W_HEAD := 4
const W_ARM_L := 5  # (+1: its forearm and hand)
const W_ARM_R := 7
const G_BELLY := 1  # Grappler-class
const G_CHEST := 2
const G_BACK := 3  # the carapace over the shoulders
const G_RIBS := 4
const G_HEAD := 5  # the neck and the all-mouth head
const G_SPIKES := 6
const G_ARM_L := 7  # (+1: its rock club)
const G_ARM_R := 9
const G_LEG_L := 11  # (+k: leg k, front to back)
const G_LEG_R := 14
const G_ABDOMEN := 17  # the segmented abdomen behind
const G_OVI_GRP := 18  # the ovipositor on its end
const D_BODY := 1  # Destroyer-class: the body tube and its keel
const D_FRILL := 2
const D_SPINE := 3
const D_FACES := 4
const D_LEG := 10  # + leg * 2 + side (0: -x, 1: +x): 10 / 11 the forelegs, 12 / 13 the hind legs
const L_BODY := 1  # Laser-class
const L_UNDER := 2
const L_HEAD := 3
const L_EYE_L := 4
const L_EYE_R := 5
const L_HAIR := 6
const L_ARM := 7
const L_LEG_L := 8
const L_LEG_R := 9

## How many corpse variants each of these kinds has (Swarm.CORPSE_MESHES).
const CORPSE_VARIANT_N := {"warrior": 4, "grappler": 4, "destroyer": 4, "laser": 4}

## Vertex alpha of exposed bone and tissue: the swarm shader keeps it pale on a corpse (the rest
## of a corpse is darkened and bloodied).
const CORPSE_WOUND_A := 0.2
const _BONE := Color(0.95, 0.92, 0.84, CORPSE_WOUND_A)
const _BONE_DARK := Color(0.78, 0.72, 0.62, CORPSE_WOUND_A)
const _TISSUE := Color(0.93, 0.74, 0.72, CORPSE_WOUND_A)
const _TISSUE2 := Color(0.8, 0.52, 0.52, CORPSE_WOUND_A)
const _RAW := Color(0.6, 0.07, 0.09, CORPSE_WOUND_A)
const _PIT := Color(0.16, 0.01, 0.02, CORPSE_WOUND_A)
const _CHITIN_RIB := Color(0.86, 0.82, 0.64, CORPSE_WOUND_A)
## Grafted tissue: the BETA look built from useful biological parts bolted onto one another, and
## where one is torn off the tissue at the join doesn't match its neighbour: a sickly olive and a
## yellow fatty one, beside the raw red.
const _GRAFT := Color(0.5, 0.56, 0.36, CORPSE_WOUND_A)
const _GRAFT2 := Color(0.82, 0.74, 0.46, CORPSE_WOUND_A)


## The far stand-in for a kind's corpses: a flat slab or two, a few dozen triangles.
static func corpse_far(kind: String) -> ArrayMesh:
	var st := _begin()
	match kind:
		"warrior":
			_cube(st, Vector3(0, 0.25, 0.0), Vector3(2.0, 0.5, 2.2), Color(0.6, 0.52, 0.62))
			_cube(st, Vector3(0, 0.12, -1.3), Vector3(1.0, 0.24, 1.0), Color(0.7, 0.64, 0.72))
		"grappler":
			_cube(st, Vector3(0, 1.1, 0.6), Vector3(9.0, 2.2, 6.5), Color(0.62, 0.5, 0.4))
			_cube(st, Vector3(0, 0.4, 0.0), Vector3(17.0, 0.8, 9.0), Color(0.5, 0.4, 0.34))
			_cube(st, Vector3(0, 0.8, -7.5), Vector3(10.0, 1.6, 4.0), _ROCK)
		"destroyer":
			_cube(st, Vector3(0, 1.4, 2.0), Vector3(15.0, 2.8, 26.0), _D_FLESH[0])
			_cube(st, Vector3(0, 0.5, 0.0), Vector3(30.0, 1.0, 12.0), _D_FLESH[1])
			_cube_xf(st, Transform3D(Basis(Vector3.RIGHT, 0.95), Vector3(0, 3.4, -12.0)), Vector3(20.0, 1.2, 8.0), _D_SILVER)
		"laser":
			_cube(st, Vector3(0, 0.35, 0.4), Vector3(1.4, 0.7, 2.0), Color(0.36, 0.52, 0.4))
	return _end(st)


## Every corpse variant mesh of a kind, built once (index = variant).
static func corpse_variants(kind: String) -> Array:
	var out := []
	for v in int(CORPSE_VARIANT_N.get(kind, 0)):
		out.append(corpse_variant(kind, v))
	return out


## One variant; v = -1: the intact corpse (laid out the same, nothing missing: tools compare).
static func corpse_variant(kind: String, v: int) -> ArrayMesh:
	match kind:
		"warrior":
			return warrior_dead(v)
		"grappler":
			return grappler_dead(v)
		"destroyer":
			return destroyer_dead(v)
		"laser":
			return laser_dead(v)
	return null


## The live mesh `build` makes, with each vertex's damage group: [ArrayMesh, PackedInt32Array].
static func _tagged(build: Callable) -> Array:
	_rec = true
	_tags = PackedInt32Array()
	var m: ArrayMesh = build.call()
	_rec = false
	var t := _tags
	_tags = PackedInt32Array()
	return [m, t]


## While a corpse's wounds are built: live point (and its group) -> where it lies in the corpse.
static var _lay := Callable()


## A corpse from a tagged live mesh (_tagged), worked in the builder's own units (`scale`: what
## the builder scaled by at the end):
## 1. its triangles minus the ones `drop` (group, centre) says are gone (left out of the mesh);
## 2. plus `shell` (SurfaceTool): body geometry added in the live pose (a body's split halves,
##    torn plates; set _grp so it moves with its part);
## 3. every vertex moved by `pose` (point, group) -> point, then the whole grounded and squashed
##    to at most `height`;
## 4. plus `wounds` (SurfaceTool): bone, ribs, stumps, holes, built where they lie in the corpse
##    (_at / _dir map a live point onto it) at their own size, so bone pokes up out of the mush;
## and scaled back. Normals are generated; vertex colours and UV carry over.
static func _corpse_build(live: Array, scale: float, drop: Callable, shell: Callable, pose: Callable, height: float, wounds: Callable) -> ArrayMesh:
	var arr := (live[0] as ArrayMesh).surface_get_arrays(0)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var cs: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var tags: PackedInt32Array = live[1]
	var idx = arr[Mesh.ARRAY_INDEX]
	if idx != null and not (idx as PackedInt32Array).is_empty():
		var dv := PackedVector3Array()
		var dc := PackedColorArray()
		var du := PackedVector2Array()
		for i in idx:
			dv.append(vs[i])
			dc.append(cs[i])
			du.append(uvs[i])
		vs = dv
		cs = dc
		uvs = du
	assert(tags.size() == vs.size(), "corpse build: the groups recorded don't match the mesh")
	var st := _begin()
	_rec = true
	_tags = PackedInt32Array()
	var inv := 1.0 / scale
	for i in range(0, vs.size(), 3):
		var g := tags[i]
		if drop.call(g, (vs[i] + vs[i + 1] + vs[i + 2]) * (inv / 3.0)):
			continue
		for k in 3:
			st.set_color(cs[i + k])
			st.set_uv(uvs[i + k])
			st.add_vertex(vs[i + k] * inv)
			_tags.append(g)
	_part = Vector2.ZERO
	shell.call(st)
	var tg := _tags
	var lo := INF
	var hi := -INF
	var arrs := st.commit_to_arrays()
	var pv: PackedVector3Array = arrs[Mesh.ARRAY_VERTEX]
	for i in pv.size():
		var p: Vector3 = pose.call(pv[i], tg[i])
		pv[i] = p
		lo = minf(lo, p.y)
		hi = maxf(hi, p.y)
	var k := minf(1.0, height / maxf(hi - lo, 0.001))
	var sink := height * 0.04
	# The laid-out body, then the wounds built straight into it.
	var st2 := _begin()
	var pc: PackedColorArray = arrs[Mesh.ARRAY_COLOR]
	var pu: PackedVector2Array = arrs[Mesh.ARRAY_TEX_UV]
	for i in pv.size():
		st2.set_color(pc[i])
		st2.set_uv(pu[i])
		st2.add_vertex(Vector3(pv[i].x, (pv[i].y - lo) * k - sink, pv[i].z))
	_lay = func(p: Vector3, g: int) -> Vector3:
		var q: Vector3 = pose.call(p, g)
		q.y = (q.y - lo) * k - sink
		return q
	_tags = PackedInt32Array()
	wounds.call(st2)
	_lay = Callable()
	_rec = false
	_tags = PackedInt32Array()
	_grp = 0
	var out := st2.commit_to_arrays()
	var ov: PackedVector3Array = out[Mesh.ARRAY_VERTEX]
	for i in ov.size():
		ov[i] *= scale
	out[Mesh.ARRAY_VERTEX] = ov
	var st3 := SurfaceTool.new()
	st3.create_from_arrays(out)
	st3.generate_normals()
	return st3.commit()


## Where the live point p (of group g) lies in the corpse being built (wounds only).
static func _at(p: Vector3, g: int) -> Vector3:
	return _lay.call(p, g)


## The direction d at the live point p (group g) in the corpse, tipped `up` toward the sky (so
## bone sticks up out of a flattened body rather than lying in it).
static func _dir(p: Vector3, d: Vector3, g: int, up := 0.5) -> Vector3:
	var q := _at(p + d.normalized() * 0.2, g) - _at(p, g)
	q.y = maxf(q.y, 0.0)
	return (q.normalized() + Vector3(0, up, 0)).normalized()


## p turned by `ang` about `axis` through `pivot`.
static func _rot(p: Vector3, pivot: Vector3, axis: Vector3, ang: float) -> Vector3:
	return pivot + (p - pivot).rotated(axis, ang)


## Bent down onto the ground outside the body's footprint (the half-extents `half` round `c`
## in x / z): whatever stuck out past it slumps toward `floor`, the further the more.
static func _droop(p: Vector3, c: Vector3, half: Vector2, reach: float, floor: float) -> Vector3:
	var ox := maxf(absf(p.x - c.x) - half.x, 0.0)
	var oz := maxf(absf(p.z - c.z) - half.y, 0.0)
	var t := clampf(maxf(ox, oz) / reach, 0.0, 1.0)
	p.y = lerpf(p.y, floor + (p.y - floor) * 0.3, t)
	return p


## Crumpled: every corner pushed about by a hash of where it is (shared corners move together,
## so nothing tears open): `amt` across, and its height over `base` squashed by 0.5..1.
static func _crumple(p: Vector3, amt: float, base: float, sd: int) -> Vector3:
	var q := Vector3i(roundi(p.x * 50.0), roundi(p.y * 50.0), roundi(p.z * 50.0))
	var n := q.x * 73856093 ^ q.y * 19349663 ^ q.z * 83492791 ^ sd * 2654435
	var hx := _hash(n % 1000003) - 0.5
	var hz := _hash((n / 7) % 1000003) - 0.5
	var hy := _hash((n / 13) % 1000003)
	return Vector3(p.x + hx * amt, base + (p.y - base) * (0.5 + 0.5 * hy), p.z + hz * amt)


## A ragged stump where a part was torn away (`at`, `d`: where and which way, in the corpse): a
## mound of torn raw flesh, pale tissue inside it, a splintered bone sticking out (bone: its
## length; 0 for none).
static func _stump(st: SurfaceTool, at: Vector3, d: Vector3, r: float, bone: float) -> void:
	var sd := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
	# (the join of a grafted part: raw red and mismatched graft tissue round the break)
	_mound(st, at - d * r * 0.4, at + d * r * 0.7, r * 2.2, _RAW, _TISSUE, _GRAFT if absf(at.x + at.z) * 7.0 - floorf(absf(at.x + at.z) * 7.0) < 0.5 else _GRAFT2)
	if bone > 0.0:
		_bar(st, at - d * r * 0.3, at + d * bone, r * 0.42, _BONE)
		_spike(st, at + d * bone * 0.9, at + d * bone * 1.25 + sd * bone * 0.15, r * 0.36, _BONE_DARK)  # the splintered end


## A low four-sided mound from a square base (w across) to a point: raw red at the base shading
## to `top` at the point (torn flesh round pale tissue); `alt` (if given) at every other corner
## (patchy, mismatched tissue). 4 triangles: no base.
static func _mound(st: SurfaceTool, base: Vector3, tip: Vector3, w: float, col: Color, top: Color, alt := Color(0, 0, 0, 0)) -> void:
	var ax := (tip - base).normalized()
	var u := ax.cross(Vector3.UP if absf(ax.y) < 0.9 else Vector3.BACK).normalized() * w * 0.5
	var v := u.cross(ax).normalized() * w * 0.5
	var cs := [base + u, base + v, base - u, base - v]
	for k in 4:
		var a: Vector3 = cs[k]
		var b: Vector3 = cs[(k + 1) % 4]
		var cb := alt if alt.a > 0.0 else col.darkened(0.2)
		_tri_c(st, a, b, tip, (a + b) * 0.5 - base, [col if k % 2 == 0 else cb, cb if k % 2 == 0 else col, top])


## A three-sided bar (6 triangles, no caps) from a to b, w across.
static func _bar(st: SurfaceTool, a: Vector3, b: Vector3, w: float, col: Color) -> void:
	var ax := (b - a).normalized()
	var u := ax.cross(Vector3.UP if absf(ax.y) < 0.9 else Vector3.BACK).normalized()
	var v := u.cross(ax)
	var ca := []
	for k in 3:
		var ang := TAU * k / 3.0
		ca.append((u * cos(ang) + v * sin(ang)) * w * 0.5)
	for k in 3:
		var p: Vector3 = ca[k]
		var q: Vector3 = ca[(k + 1) % 3]
		var o := (p + q) * 0.5
		_tri(st, a + p, a + q, b + q, o, col.darkened(0.1 * k))
		_tri(st, a + p, b + q, b + p, o, col.darkened(0.1 * k))


## Broken ribs standing up out of a split-open body (in the corpse): n pairs along the spine a..b,
## each from the side (half-width w along `across`) curving up (h) and in, snapped off short of
## meeting. 12 triangles a rib.
static func _ribs(st: SurfaceTool, a: Vector3, b: Vector3, across: Vector3, w: float, h: float, n: int, t: float, col: Color, sd: int) -> void:
	for i in n:
		var c := a.lerp(b, (i + 0.5) / n)
		for s in [-1.0, 1.0]:
			var r := _hash(sd * 31 + i * 7 + int(s + 1.0))
			if r < 0.12:
				continue  # (shot away)
			var base: Vector3 = c + across * s * w
			var bend: Vector3 = c + across * s * w * (1.05 + 0.2 * r) + Vector3.UP * h * (0.55 + 0.25 * r)
			var tip: Vector3 = c + across * s * w * (0.25 + 0.4 * r) + Vector3.UP * h * (0.85 + 0.35 * r) + (b - a).normalized() * (r - 0.5) * w * 0.3
			_bar(st, base, bend, t, col)
			_spike(st, bend, tip, t * 1.2, col if r > 0.45 else _BONE)


## A torn hole or bullet wound on a surface facing `nrm` (in the corpse): a ragged raw red rim
## round a dark pit, r across. 5 triangles.
static func _hole(st: SurfaceTool, at: Vector3, nrm: Vector3, r: float, sd: int) -> void:
	var u := nrm.cross(Vector3.UP if absf(nrm.y) < 0.9 else Vector3.BACK).normalized()
	var v := u.cross(nrm)
	var ring := []
	for k in 5:
		var ang := TAU * (k + 0.4 * _hash(sd + k)) / 5.0
		ring.append(at + (u * cos(ang) + v * sin(ang)) * r * (0.6 + 0.6 * _hash(sd * 3 + k)) + nrm * r * 0.12)
	for k in 5:
		_tri_c(st, at - nrm * r * 0.2, ring[k], ring[(k + 1) % 5], nrm, [_PIT, _RAW, _RAW])


## n holes scattered over a part (live box centre c, half-extents half, group g), on top of it
## in the corpse.
static func _holes(st: SurfaceTool, c: Vector3, half: Vector3, g: int, r: float, n: int, sd: int) -> void:
	for i in n:
		var p := c + Vector3((_hash(sd + i * 13) - 0.5) * 2.0 * half.x, half.y, (_hash(sd + i * 29 + 5) - 0.5) * 2.0 * half.z)
		_hole(st, _at(p, g), Vector3.UP, r * (0.7 + 0.6 * _hash(sd + i * 7)), sd + i * 17)


## One half of a body split open (live pose): the shell (`col`) as a box tipped outward by `ang`
## about its inner bottom edge, its cut face lined with pale tissue.
static func _half(st: SurfaceTool, c: Vector3, size: Vector3, side: float, ang: float, col: Color) -> void:
	var pivot := Vector3(c.x - side * size.x * 0.5, c.y - size.y * 0.5, c.z)
	var b := Basis(Vector3.BACK, -side * ang)
	_cube_xf(st, Transform3D(b, pivot + b * (c - pivot)), size, col)
	# The cut face: one quad just proud of the box's inner side.
	var lc := c + Vector3(-side * size.x * 0.52, 0, 0)
	var hy := size.y * 0.45
	var hz := size.z * 0.46
	var q := []
	for k in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		q.append(pivot + b * (lc + Vector3(0, k.x * hy, k.y * hz) - pivot))
	var o := b * Vector3(-side, 0, 0)
	_tri(st, q[0], q[1], q[2], o, _TISSUE)
	_tri(st, q[0], q[2], q[3], o, _GRAFT2)  # (two tissues that don't match: a graft's join)


## A flat level quad (2 triangles) at c, size x by z, facing up: an opened body's pale floor.
static func _floor(st: SurfaceTool, c: Vector3, sx: float, sz: float, col: Color) -> void:
	var a := c + Vector3(-sx * 0.5, 0, -sz * 0.5)
	var b := c + Vector3(sx * 0.5, 0, -sz * 0.5)
	var d := c + Vector3(-sx * 0.5, 0, sz * 0.5)
	var e := c + Vector3(sx * 0.5, 0, sz * 0.5)
	_tri(st, a, b, e, Vector3.UP, col)
	_tri(st, a, e, d, Vector3.UP, col)


## Soldier-class dead (warrior()): 0 riddled (head shot off, a forearm gone, holes all over); 1
## split open (the round body burst in two, spine and ribs out, a forearm gone); 2 blown apart
## (both arms and the head gone); 3 torn in two at the waist (an arm gone). Face down, burst flat.
static func warrior_dead(v: int) -> ArrayMesh:
	var live := _tagged(warrior)
	var gone := {}
	match v:
		0:
			gone = {W_HEAD: 1, W_ARM_R + 1: 1}
		1:
			gone = {W_LOWER: 1, W_ARM_L: 1, W_ARM_L + 1: 1}
		2:
			gone = {W_HEAD: 1, W_ARM_L: 1, W_ARM_L + 1: 1, W_ARM_R: 1, W_ARM_R + 1: 1}
		3:
			gone = {W_ARM_R: 1, W_ARM_R + 1: 1, W_ARM_L: 1, W_ARM_L + 1: 1}
	var pale2 := Color(0.74, 0.68, 0.8)
	var shell := func(st: SurfaceTool) -> void:
		if v == 1:
			_grp = W_LOWER
			for s in [-1.0, 1.0]:
				_half(st, Vector3(s * 0.45, 0.55, 0.15), Vector3(0.8, 1.05, 1.6), s, 0.8, pale2)
			_floor(st, Vector3(0, 0.3, 0.15), 0.85, 1.5, _TISSUE2)
	var pose := func(p: Vector3, g: int) -> Vector3:
		if g >= W_ARM_L and g <= W_ARM_R + 1:
			# The arms flung out wide.
			var s := -1.0 if g < W_ARM_R else 1.0
			p = _rot(p, Vector3(s * 0.42, 1.7, -0.05), Vector3.BACK, s * 1.1)
		if g == W_LOWER:
			# The round body burst and sagged flat, spread out, crumpled.
			p = _crumple(p, 0.3, 0.0, 3 + v)
			p = Vector3(p.x * 1.2, p.y * 0.6, (p.z - 0.15) * 1.15 + 0.15)
		else:
			# The upper body pitched forward onto its face over the front of the lower body.
			p = _rot(p, Vector3(0, 1.0, 0.0), Vector3.RIGHT, -1.35)
			if v == 3:
				p += Vector3(0.35, -0.2, -0.75)  # torn off: it lies a step away
				p = _rot(p, Vector3(0, 0, -1.2), Vector3.UP, 0.5)
			p = _droop(p, Vector3(0, 0, 0.15), Vector2(0.9, 0.8), 0.8, 0.1)
		return p
	var wounds := func(st: SurfaceTool) -> void:
		match v:
			0:
				_stump(st, _at(Vector3(0, 2.05, -0.15), W_NECK), _dir(Vector3(0, 2.05, -0.15), Vector3(0, 1, -0.3), W_NECK), 0.14, 0.32)
				var el := Vector3(0.85, 1.2, -0.15)
				_stump(st, _at(el, W_ARM_R), _dir(el, Vector3(-0.15, -0.45, -0.45), W_ARM_R), 0.09, 0.25)
				_holes(st, Vector3(0, 0.55, 0.15), Vector3(0.6, 0.55, 0.55), W_LOWER, 0.13, 6, 7)
				_hole(st, _at(Vector3(0, 1.4, 0.2), W_TORSO), Vector3.UP, 0.14, 3)
			1:
				var a := _at(Vector3(0, 0.3, -0.7), W_LOWER)
				var b := _at(Vector3(0, 0.3, 0.95), W_LOWER)
				_bar(st, a + Vector3(0, 0.12, 0), b + Vector3(0, 0.12, 0), 0.14, _BONE)  # the spine
				_ribs(st, a.lerp(b, 0.15), a.lerp(b, 0.8), Vector3.RIGHT, 0.24, 0.42, 2, 0.07, _CHITIN_RIB, 5)
				var sh := Vector3(-0.45, 1.68, -0.05)
				_stump(st, _at(sh, W_TORSO), _dir(sh, Vector3(-1, -0.3, 0), W_TORSO), 0.11, 0.3)
				_hole(st, _at(Vector3(0, 1.4, 0.2), W_TORSO), Vector3.UP, 0.16, 11)
			2:
				_stump(st, _at(Vector3(0, 2.05, -0.15), W_NECK), _dir(Vector3(0, 2.05, -0.15), Vector3(0, 1, -0.3), W_NECK), 0.15, 0.3)
				for s in [-1.0, 1.0]:
					var sh := Vector3(s * 0.45, 1.68, -0.05)
					_stump(st, _at(sh, W_TORSO), _dir(sh, Vector3(s, -0.3, 0), W_TORSO), 0.12, 0.34)
				_holes(st, Vector3(0, 0.55, 0.15), Vector3(0.55, 0.55, 0.5), W_LOWER, 0.18, 3, 23)
			3:
				var sh := Vector3(0.45, 1.68, -0.05)
				_stump(st, _at(sh, W_TORSO), _dir(sh, Vector3(1, -0.3, 0), W_TORSO), 0.12, 0.3)
				var wa := Vector3(0, 1.02, 0.27)
				_stump(st, _at(wa, W_TORSO), _dir(wa, Vector3(0, -1, 0.3), W_TORSO, 0.2), 0.24, 0.0)  # the torso's torn end
				var top := _at(Vector3(0, 1.08, 0.2), W_LOWER)
				_stump(st, top, Vector3(0.1, 1, -0.35).normalized(), 0.28, 0.6)  # the spine out of the lower body
				_ribs(st, top + Vector3(0, -0.05, 0.1), top + Vector3(0, -0.05, -0.2), Vector3.RIGHT, 0.24, 0.32, 1, 0.06, _CHITIN_RIB, 9)
				var sl := Vector3(-0.45, 1.68, -0.05)
				_stump(st, _at(sl, W_TORSO), _dir(sl, Vector3(-1, -0.3, 0), W_TORSO), 0.11, 0.22)
	return _corpse_build(live, 1.0, func(g: int, _c: Vector3) -> bool: return gone.has(g), shell, pose, 2.5 * 0.3, wounds)


## Grappler-class dead (grappler()): 0 riddled (the carapace burst, ribs out, the right claw arm
## shot off); 1 split open down the middle (the right legs gone, the ovipositor torn off); 2 blown
## apart (both claw arms, three legs and the ovipositor gone); 3 the head blown off, the left claw
## arm gone, the carapace burst. All sprawled flat on its belly, the clubs and legs splayed out
## on the ground, the abdomen slumped behind.
static func grappler_dead(v: int) -> ArrayMesh:
	var live := _tagged(grappler)
	var gone := {}
	match v:
		0:
			gone = {G_BACK: 1, G_SPIKES: 1, G_ARM_R: 1, G_ARM_R + 1: 1}
		1:
			gone = {G_CHEST: 1, G_BACK: 1, G_SPIKES: 1, G_RIBS: 1, G_LEG_R: 1, G_LEG_R + 1: 1, G_LEG_R + 2: 1, G_OVI_GRP: 1}
		2:
			gone = {G_BACK: 1, G_SPIKES: 1, G_ARM_L: 1, G_ARM_L + 1: 1, G_ARM_R: 1, G_ARM_R + 1: 1, G_LEG_L: 1, G_LEG_L + 2: 1, G_LEG_R + 1: 1, G_OVI_GRP: 1}
		3:
			gone = {G_HEAD: 1, G_BACK: 1, G_ARM_L: 1, G_ARM_L + 1: 1}
	var skin := Color(0.86, 0.78, 0.62)
	var shell := func(st: SurfaceTool) -> void:
		if v == 0 or v == 2 or v == 3:
			# The carapace burst open: torn shell plates peeled back round a pale cavity.
			_grp = G_CHEST
			_floor(st, Vector3(0, 7.35, 0.6), 5.8, 4.2, _TISSUE2)
			for k in 4:
				var s := -1.0 if k % 2 == 0 else 1.0
				var z := -0.6 if k < 2 else 2.0
				var b := Basis(Vector3.BACK, -s * (1.1 + 0.25 * k)) * Basis(Vector3.RIGHT, (z - 0.7) * 0.25)
				_cube_xf(st, Transform3D(b, Vector3(s * 3.9, 7.6, z + 0.1)), Vector3(2.8, 0.35, 2.3), skin)
		elif v == 1:
			# Split down the middle: the two halves of the chest fallen apart, the inside open.
			_grp = G_CHEST
			for s in [-1.0, 1.0]:
				_half(st, Vector3(s * 2.1, 6.4, 0.6), Vector3(3.8, 3.6, 4.6), s, 1.0, skin)
			_floor(st, Vector3(0, 5.2, 0.6), 3.4, 4.6, _TISSUE2)
	var pose := func(p: Vector3, g: int) -> Vector3:
		if g >= G_LEG_L and g <= G_LEG_R + 2:
			# The legs flung out flat to the sides.
			var s := -1.0 if g < G_LEG_R else 1.0
			p = _rot(p, Vector3(s * G_HIP_X, G_HIP_Y, p.z), Vector3.BACK, s * 1.25)
		elif g >= G_ARM_L and g <= G_ARM_R + 1:
			# The claw arms sprawled forward and out, the clubs lying on the ground.
			var s := -1.0 if g < G_ARM_R else 1.0
			p = _rot(p, Vector3(s * G_SHOULDER.x, G_SHOULDER.y, G_SHOULDER.z), Vector3.UP, s * 0.6)
			p = _rot(p, Vector3(s * G_SHOULDER.x, G_SHOULDER.y, G_SHOULDER.z), Vector3.RIGHT, 0.3)
		elif g == G_HEAD:
			# The neck and head flopped forward onto the ground.
			p = _rot(p, Vector3(0, 7.8, 0.2), Vector3.RIGHT, -1.45)
		elif g == G_ABDOMEN or g == G_OVI_GRP:
			# The abdomen slumped flat behind it, kinked off to one side, the tip curled.
			var k := clampf((p.z - G_ABD_Z) / 14.0, 0.0, 1.0)
			p.y = lerpf(p.y, p.y * 0.55 + 1.6, k)
			p = _rot(p, Vector3(0, p.y, G_ABD_Z), Vector3.UP, (0.35 if v % 2 == 0 else -0.4) * k)
			p = _crumple(p, 0.8, 2.0, 23 + v)
		elif g != G_SPIKES:
			p = _crumple(p, 1.8, 4.2, 11 + v)
		# The whole of it dropped onto its belly, burst and spread.
		p.y -= 4.1
		p.x *= 1.15
		p = _droop(p, Vector3(0, 0, 0.6), Vector2(3.8, 2.8), 3.0, 0.3)
		return p
	var wounds := func(st: SurfaceTool) -> void:
		if v == 0 or v == 2 or v == 3:
			# Chitin ribs standing up out of the burst carapace, the spine down its middle.
			var a := _at(Vector3(0, 7.4, -1.4), G_CHEST)
			var b := _at(Vector3(0, 7.4, 2.6), G_CHEST)
			_bar(st, a, b, 0.6, _BONE)
			_ribs(st, a.lerp(b, 0.05), a.lerp(b, 0.95), Vector3.RIGHT, 2.0, 1.9, 2 if v == 2 else 3, 0.4, _CHITIN_RIB, 3 + v)
		if v == 0:
			var sh := Vector3(3.8, 6.5, -0.7)
			_stump(st, _at(sh, G_CHEST), _dir(sh, Vector3(1, -0.6, -1.4), G_CHEST), 0.8, 2.6)
			_holes(st, Vector3(0, 5.9, 0.6), Vector3(3.2, 1.4, 2.2), G_CHEST, 0.6, 5, 31)
		elif v == 1:
			var a := _at(Vector3(0, 5.2, -1.8), G_BELLY)
			var b := _at(Vector3(0, 5.2, 3.0), G_BELLY)
			_bar(st, a + Vector3(0, 0.4, 0), b + Vector3(0, 0.4, 0), 0.7, _BONE)
			_ribs(st, a.lerp(b, 0.05), a.lerp(b, 0.95), Vector3.RIGHT, 1.5, 2.2, 4, 0.4, _CHITIN_RIB, 17)
			for k in 3:
				var hip := Vector3(G_HIP_X, G_HIP_Y, -1.1 + k * 2.0)
				_stump(st, _at(hip, G_BELLY), _dir(hip, Vector3(1, -0.3, 0), G_BELLY), 0.55, 1.8 if k != 1 else 0.0)
		elif v == 2:
			for s in [-1.0, 1.0]:
				var sh := Vector3(s * 3.9, 6.5, -0.8)
				_stump(st, _at(sh, G_CHEST), _dir(sh, Vector3(s, -0.6, -1.2), G_CHEST), 0.85, 2.4 if s > 0.0 else 1.4)
			_holes(st, Vector3(0, 7.6, 0.8), Vector3(2.4, 0.8, 1.8), G_BACK, 0.8, 4, 37)
			for e in [[-1.0, 0], [-1.0, 2], [1.0, 1]]:
				var hip := Vector3(float(e[0]) * G_HIP_X, G_HIP_Y, -1.1 + int(e[1]) * 2.0)
				_stump(st, _at(hip, G_BELLY), _dir(hip, Vector3(float(e[0]), -0.3, 0), G_BELLY), 0.55, 1.5)
		if v == 3:
			var nk := Vector3(0, 7.9, 0.1)
			_stump(st, _at(nk, G_CHEST), Vector3(0, 0.5, -1).normalized(), 0.9, 1.6)  # the neck
			var sh := Vector3(-3.8, 6.5, -0.7)
			_stump(st, _at(sh, G_CHEST), _dir(sh, Vector3(-1, -0.6, -1.4), G_CHEST), 0.8, 2.0)
		if v == 1 or v == 2:
			# The ovipositor torn off the end of the abdomen: a ragged wet stump.
			var ov: Vector3 = G_OVI[0]
			_stump(st, _at(ov, G_ABDOMEN), _dir(ov, Vector3(0, -0.45, 1), G_ABDOMEN), 0.9, 0.9)
	return _corpse_build(live, GRAPPLER_SCALE, func(g: int, _c: Vector3) -> bool: return gone.has(g), shell, pose, 12.0 * 0.3, wounds)


## Destroyer-class dead (destroyer()): 0 riddled (a corner of the frill sheared off, a foreleg
## gone); 1 the back split open, ribs standing out of the cavity, the tail gone (shot from
## behind: its bare back); 2 blown apart (a foreleg and a hind leg gone, the frill's top sheared,
## the tail gone); 3 the frill split, half of it gone, both hind legs gone. The body mushed flat,
## the legs splayed, the frill fallen back and tilted: the only thing still standing up.
static func destroyer_dead(v: int) -> ArrayMesh:
	var live := _tagged(destroyer)
	var drop := func(g: int, c: Vector3) -> bool:
		match v:
			0:
				return g == D_LEG + 1 or (g == D_FRILL and c.x > 5.0 and c.y > 11.0)
			1:
				return g == D_SPINE or g == D_LEG + 3 or (g == D_BODY and ((c.y > 9.0 and c.z > -6.0) or c.z > 12.5))
			2:
				return g == D_LEG or g == D_LEG + 3 or (g == D_FRILL and c.y > 14.8) or (g == D_BODY and c.z > 11.0)
			3:
				return g == D_LEG + 2 or g == D_LEG + 3 or (g == D_FRILL and c.x < -0.8 and c.y > 6.5)
		return false
	var shell := func(st: SurfaceTool) -> void:
		_grp = D_BODY
		if v == 1:
			_floor(st, Vector3(0, 8.8, 4.0), 10.0, 17.5, _TISSUE2)  # the cavity's floor
			_floor(st, Vector3(0, 9.1, 4.0), 5.5, 15.0, _TISSUE)
		elif v == 3:
			_floor(st, Vector3(0, 11.0, 6.0), 6.5, 8.0, _TISSUE2)
	var pose := func(p: Vector3, g: int) -> Vector3:
		if g == D_FRILL:
			# The frill comes down with the body and falls back over it, tipped to one side.
			p.y -= 4.0
			p = _rot(p, Vector3(0, 0.6, -17.6), Vector3.RIGHT, 0.62)
			p = _rot(p, Vector3(0, 0.6, -12.0), Vector3.BACK, 0.14 if v != 3 else -0.1)
			return p
		if g >= D_LEG:
			# The legs folded out flat to the sides.
			var s := -1.0 if p.x < 0.0 else 1.0
			p.x += s * (9.5 - p.y) * 0.55
			p.y = 0.4 + p.y * 0.28
			return _crumple(p, 0.8, 0.0, 21 + g)
		# The body mushed down flat and spread.
		p = _crumple(p, 1.6, 4.0, 19 + v)
		p.y = 0.5 + maxf(p.y - 4.0, 0.0) * 0.42
		p.x *= 1.15
		return p
	var wounds := func(st: SurfaceTool) -> void:
		match v:
			0:
				for k in 4:  # the sheared edge: raw membrane and splintered chitin
					var p := _at(Vector3(5.0 + k * 1.4, 11.2 + k * 0.9, -9.8 + k * 0.6), D_FRILL)
					_spike(st, p, p + Vector3(0.5, 1.6, 0.4), 1.5, [_RAW, _GRAFT, _BONE_DARK, _GRAFT2][k])
				var sh := Vector3(5.8, 9.0, -6.8)
				_stump(st, _at(sh, D_BODY), _dir(sh, Vector3(1, -0.4, -0.2), D_BODY), 2.6, 5.0)
				_holes(st, Vector3(0, 7.8, 4.0), Vector3(5.5, 3.7, 7.0), D_BODY, 1.2, 7, 41)
			1:
				var a := _at(Vector3(0, 9.2, -5.5), D_BODY)
				var b := _at(Vector3(0, 9.2, 12.5), D_BODY)
				_bar(st, a + Vector3(0, 0.6, 0), b + Vector3(0, 0.6, 0), 1.2, _BONE)  # the spine
				_ribs(st, a.lerp(b, 0.06), a.lerp(b, 0.94), Vector3.RIGHT, 5.0, 3.6, 4, 0.75, _BONE, 29)
				var hp := Vector3(5.4, 9.3, 6.0)
				_stump(st, _at(hp, D_BODY), _dir(hp, Vector3(1, -0.4, 0.2), D_BODY), 2.3, 3.4)
				var tl := Vector3(0, 7.2, 12.5)
				_stump(st, _at(tl, D_BODY), Vector3(0, 0.45, 1).normalized(), 3.0, 3.4)  # the tail
				for k in 4:  # torn flesh along the opening
					var s := -1.0 if k % 2 == 0 else 1.0
					var p := _at(Vector3(s * 5.8, 9.0, -3.0 + k * 4.2), D_BODY)
					_mound(st, p, p + Vector3(s * 0.9, 1.4, 0.5), 2.6, _RAW, _TISSUE2, _GRAFT if k < 2 else _GRAFT2)
			2:
				for e in [[Vector3(-5.8, 9.0, -6.8), Vector3(-1, -0.4, -0.2), 2.6, 4.4], [Vector3(5.6, 9.2, 6.0), Vector3(1, -0.4, 0.2), 2.3, 3.6],
						[Vector3(0, 7.3, 11.0), Vector3(0, 0.1, 1), 3.6, 2.8]]:
					_stump(st, _at(e[0], D_BODY), _dir(e[0], e[1], D_BODY), e[2], e[3])
				_holes(st, Vector3(0, 7.8, 3.0), Vector3(4.0, 3.7, 6.0), D_BODY, 1.6, 5, 43)
				for k in 5:
					var p := _at(Vector3(-8.0 + k * 4.0, 14.6 - absf(k - 2.0) * 0.4, -11.5 + absf(k - 2.0) * 1.6), D_FRILL)
					_spike(st, p, p + Vector3(0.3, 1.4, 0.6), 1.8, [_RAW, _GRAFT, _BONE_DARK, _GRAFT2, _RAW][k])
			3:
				for k in 5:  # the split down the frill
					var p := _at(Vector3(-0.6, 7.0 + k * 2.4, -15.8 + k * 1.3), D_FRILL)
					_spike(st, p, p + Vector3(-1.4, 0.8, 0.3), 1.8, [_RAW, _GRAFT2, _BONE_DARK, _GRAFT, _RAW][k])
				for s in [-1.0, 1.0]:
					var hp := Vector3(s * 5.4, 9.3, 6.0)
					_stump(st, _at(hp, D_BODY), _dir(hp, Vector3(s, -0.4, 0.2), D_BODY), 2.3, 4.0)
				var a := _at(Vector3(0, 10.8, 3.0), D_BODY)
				var b := _at(Vector3(0, 10.8, 9.0), D_BODY)
				_ribs(st, a, b, Vector3.RIGHT, 3.2, 3.6, 2, 0.7, _BONE, 47)
	return _corpse_build(live, 1.0, drop, shell, pose, 17.0 * 0.45, wounds)


## Laser-class dead (laser()): 0 an eye burst, a leg gone, holes; 1 split open (the body in two
## halves, ribs, the fur shot away); 2 the eye stalk blown off (head and both eyes) and both
## legs gone; 3 an eye burst, the body torn open down one side, a leg gone. Over on its back
## and collapsed, low.
static func laser_dead(v: int) -> ArrayMesh:
	var live := _tagged(laser)
	var gone := {}
	match v:
		0:
			gone = {L_EYE_R: 1, L_LEG_L: 1, L_HAIR: 1}
		1:
			gone = {L_BODY: 1, L_HAIR: 1}
		2:
			gone = {L_HEAD: 1, L_EYE_L: 1, L_EYE_R: 1, L_HAIR: 1, L_LEG_L: 1, L_LEG_R: 1}
		3:
			gone = {L_EYE_L: 1, L_LEG_R: 1, L_HAIR: 1}
	var green := Color(0.42, 0.7, 0.52)
	var eye := Color(0.86, 0.9, 0.88)
	var shell := func(st: SurfaceTool) -> void:
		_grp = L_BODY
		if v == 1:
			for s in [-1.0, 1.0]:
				_half(st, Vector3(s * 0.36, 1.75, 0.05), Vector3(0.62, 1.4, 1.1), s, 0.75, green)
			_floor(st, Vector3(0, 1.35, 0.05), 0.6, 1.0, _TISSUE2)
		elif v == 3:
			_cube(st, Vector3(0.62, 1.7, 0.05), Vector3(0.14, 1.1, 0.9), _TISSUE2)  # torn open down the side
	var pose := func(p: Vector3, g: int) -> Vector3:
		if g == L_LEG_L or g == L_LEG_R:
			# The thin legs splayed out flat.
			var s := -1.0 if g == L_LEG_L else 1.0
			p = _rot(p, Vector3(s * 0.3, 1.0, 0.0), Vector3.BACK, s * 1.2)
		elif g == L_BODY or g == L_UNDER:
			p = _crumple(p, 0.18, 0.6, 31 + v)
		# Over onto its back, the eyes to the sky, and sunk in on itself.
		p = _rot(p, Vector3(0, 0.6, 0.55), Vector3.RIGHT, 1.25)
		p = _droop(p, Vector3(0, 0, 0.6), Vector2(0.7, 1.0), 0.8, 0.1)
		return p
	var burst := func(st: SurfaceTool, c: Vector3, sd: int) -> void:
		# A burst eye: a raw socket, pale jelly, shards of the eye's white skin splayed out.
		_hole(st, c + Vector3(0, 0.05, 0), Vector3.UP, 0.42, sd)
		_spike(st, c, c + Vector3(0, 0.22, 0), 0.4, _TISSUE)
		for k in 4:
			var a := TAU * (k + _hash(sd + k)) / 4.0
			var d := Vector3(cos(a), 0.0, sin(a))
			_cube_xf(st, Transform3D(Basis(Vector3.UP, a) * Basis(Vector3.BACK, 0.5), c + d * 0.45 + Vector3(0, 0.06, 0)), Vector3(0.34, 0.05, 0.24), eye)
	var wounds := func(st: SurfaceTool) -> void:
		match v:
			0:
				burst.call(st, _at(Vector3(0.46, 2.55, -0.2), L_HEAD), 5)
				var hip := Vector3(-0.3, 0.95, 0.0)
				_stump(st, _at(hip, L_UNDER), _dir(hip, Vector3(-0.2, -1, 0), L_UNDER), 0.1, 0.26)
				_holes(st, Vector3(0, 1.75, 0.05), Vector3(0.5, 0.65, 0.45), L_BODY, 0.12, 4, 53)
			1:
				var a := _at(Vector3(0, 1.3, -0.45), L_BODY)
				var b := _at(Vector3(0, 1.3, 0.55), L_BODY)
				_bar(st, a + Vector3(0, 0.08, 0), b + Vector3(0, 0.08, 0), 0.1, _BONE)
				_ribs(st, a.lerp(b, 0.1), a.lerp(b, 0.9), (b - a).cross(Vector3.UP).normalized(), 0.26, 0.42, 3, 0.06, _CHITIN_RIB, 59)
			2:
				var top := Vector3(0, 2.4, 0.05)
				_stump(st, _at(top, L_BODY), _dir(top, Vector3(0, 1, 0), L_BODY), 0.32, 0.5)  # the stalk's stump
				for s in [-1.0, 1.0]:
					var hip := Vector3(s * 0.3, 0.95, 0.0)
					_stump(st, _at(hip, L_UNDER), _dir(hip, Vector3(s * 0.2, -1, 0), L_UNDER), 0.1, 0.24)
			3:
				burst.call(st, _at(Vector3(-0.46, 2.55, -0.2), L_HEAD), 11)
				var hip := Vector3(0.3, 0.95, 0.0)
				_stump(st, _at(hip, L_UNDER), _dir(hip, Vector3(0.2, -1, 0), L_UNDER), 0.1, 0.26)
				var a := _at(Vector3(0.55, 1.4, -0.3), L_BODY)
				var b := _at(Vector3(0.55, 1.4, 0.4), L_BODY)
				_ribs(st, a, b, (b - a).cross(Vector3.UP).normalized(), 0.18, 0.36, 2, 0.05, _CHITIN_RIB, 67)
	return _corpse_build(live, 1.0, func(g: int, _c: Vector3) -> bool: return gone.has(g), shell, pose, 3.0 * 0.3, wounds)
