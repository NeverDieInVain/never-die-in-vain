extends RefCounted
## Low-poly meshes for a rear base (scripts/hangar_base.gd): the TSF hangar (ribbed walls with worn
## paint and grime, a slab floor with warm pools of light under the lamps, bay boxes and numbers,
## gantries, catwalks, cable runs, a bridge crane, sliding doors on their tracks) and the buildings
## round it (barracks, mess hall, sheds, water and fuel tanks, radar, containers, bowsers, blast
## walls, roads, signs, numbered hardstands). Flat-shaded vertex colour like the rest of the props
## (defence_meshes.gd's MB): everything is baked into a handful of merged meshes, no textures.
## (No class_name: preloaded.)

const DM := preload("res://scripts/defence_meshes.gd")
const MB := DM.MB

# The hangar (its own frame: the door's centre on the ground, -z out of the door).
const W := 88.0  # inside width
const L := 112.0  # depth
const TUG := "res://assets/props/hangar_tug.glb"  # (the floor's tugs: tools/blender/hangar_tug.py)
const TUG_SPOTS: Array[Vector3] = [Vector3(-12.0, 0.3, 30.0), Vector3(13.0, -0.2, 64.0), Vector3(-13.0, 1.4, 88.0)]
const HW := 50.0  # wall height (a TSF is ~18 m: it's a cavern)
const RIDGE := 60.0
const WALL_T := 0.8
const DOOR_W := 56.0
const DOOR_H := 40.0
const BAY_X := 26.0
const ROW0 := 20.0
const ROW_GAP := 26.0
const TRUSS := 14.0
const LAMP_X := [-24.0, 0.0, 24.0]
const GANTRY_H := 30.0

const WALL_A := Color(0.47, 0.50, 0.46)
const INNER := Color(0.30, 0.32, 0.31)
const ROOF_OUT := Color(0.36, 0.39, 0.37)
const ROOF_IN := Color(0.13, 0.14, 0.14)
const FLOOR := Color(0.36, 0.37, 0.36)
const APRON := Color(0.52, 0.52, 0.49)
const STEEL := Color(0.24, 0.25, 0.25)
const YEL := Color(0.86, 0.68, 0.12)
const BLK := Color(0.07, 0.07, 0.07)
const LAMP := Color(1.0, 0.86, 0.6)
const WARM := Color(0.95, 0.72, 0.38)
const WHITE := Color(0.86, 0.86, 0.82)
const RUST := Color(0.40, 0.27, 0.17)
const ASPHALT := Color(0.21, 0.21, 0.22)
const HOTARU := Color(0.66, 0.8, 0.25)
const SEG := {"0": "abcdef", "1": "bc", "2": "abged", "3": "abgcd", "4": "fgbc", "5": "afgcd", "6": "afgedc",
	"7": "abc", "8": "abcdefg", "9": "abcdfg"}


static func bay_local(i: int) -> Vector3:
	var side := -1.0 if i % 2 == 0 else 1.0
	return Vector3(side * BAY_X, 0, ROW0 + (i / 2) * ROW_GAP)


static func _bx(b: MB, lo: Vector3, hi: Vector3, col: Color) -> void:
	b.box(Transform3D(Basis(), (lo + hi) * 0.5), hi - lo, col, false)


static func _k(c: Color, k: float) -> Color:
	return Color(clampf(c.r * k, 0.0, 1.0), clampf(c.g * k, 0.0, 1.0), clampf(c.b * k, 0.0, 1.0))


## A ribbed sheet-metal face: from o along u (unit) w m and up v (unit) h m, facing nrm. 1 m ribs
## in two shades, 4 m panels each a little different, grime along the bottom, rust streaks.
static func ribbed(b: MB, o: Vector3, u: Vector3, v: Vector3, w: float, h: float, nrm: Vector3, col: Color, rng: RandomNumberGenerator, streaks := true) -> void:
	var n := maxi(1, int(w))
	var panel := 1.0
	for i in n:
		if i % 4 == 0:
			panel = rng.randf_range(0.88, 1.06)
		var c := _k(col, panel * (1.0 if i % 2 == 0 else 0.84))
		var p0 := o + u * (w * i / n)
		var p1 := o + u * (w * (i + 1) / n)
		var g := minf(1.8, h * 0.3)
		b.quad(p0, p1, p1 + v * g, p0 + v * g, _k(c, 0.62), nrm)
		b.quad(p0 + v * g, p1 + v * g, p1 + v * h, p0 + v * h, c, nrm)
		if streaks and rng.randf() < 0.07:
			var top := h * rng.randf_range(0.5, 0.95)
			var len := h * rng.randf_range(0.15, 0.4)
			var off := nrm * 0.03
			b.quad(p0 + v * (top - len) + off, p1 + v * (top - len) + off, p1 + v * top + off, p0 + v * top + off, c.lerp(RUST, 0.45), nrm)


## A seven-segment numeral string, its bottom-left at o, written along r, up along u, facing nrm.
static func number(b: MB, o: Vector3, r: Vector3, u: Vector3, nrm: Vector3, h: float, s: String, col: Color) -> void:
	var w := h * 0.55
	var t := h * 0.14
	for k in s.length():
		var segs: String = SEG.get(s[k], "")
		var q := o + r * (k * h * 0.78)
		for sg in segs:
			var rc: Array
			match sg:
				"a": rc = [0.0, h - t, w, h]
				"b": rc = [w - t, h * 0.5, w, h]
				"c": rc = [w - t, 0.0, w, h * 0.5]
				"d": rc = [0.0, 0.0, w, t]
				"e": rc = [0.0, 0.0, t, h * 0.5]
				"f": rc = [0.0, h * 0.5, t, h]
				_: rc = [0.0, h * 0.5 - t * 0.5, w, h * 0.5 + t * 0.5]
			b.quad(q + r * rc[0] + u * rc[1], q + r * rc[2] + u * rc[1], q + r * rc[2] + u * rc[3], q + r * rc[0] + u * rc[3], col, nrm)


## Hotaru's firefly: a dark green disc, the glowing tail, the wings.
static func emblem(b: MB, c: Vector3, r: Vector3, u: Vector3, nrm: Vector3, rad: float) -> void:
	var off := nrm * 0.02
	for i in 12:
		var a0 := TAU * i / 12.0
		var a1 := TAU * (i + 1) / 12.0
		b.tri(c, c + (r * cos(a0) + u * sin(a0)) * rad, c + (r * cos(a1) + u * sin(a1)) * rad, Color(0.14, 0.22, 0.13), nrm)
		b.tri(c + off - u * rad * 0.3, c + off - u * rad * 0.3 + (r * cos(a0) + u * sin(a0)) * rad * 0.28,
			c + off - u * rad * 0.3 + (r * cos(a1) + u * sin(a1)) * rad * 0.28, HOTARU, nrm)
	b.quad(c + off - r * rad * 0.1 - u * rad * 0.1, c + off + r * rad * 0.1 - u * rad * 0.1, c + off + r * rad * 0.1 + u * rad * 0.55, c + off - r * rad * 0.1 + u * rad * 0.55, BLK, nrm)
	for sd: float in [-1.0, 1.0]:
		b.tri(c + off + u * rad * 0.35, c + off + r * sd * rad * 0.75 + u * rad * 0.6, c + off + r * sd * rad * 0.6 + u * rad * 0.05, Color(0.8, 0.84, 0.78), nrm)


## A floor grid quad with its own colour per corner (the light pools).
static func _floor_quad(b: MB, ps: Array, cs: Array) -> void:
	for idx in [0, 1, 2, 0, 2, 3]:
		b.v.append(ps[idx])
		b.n.append(Vector3.UP)
		b.c.append(cs[idx])


static func _pool(x: float, z: float, lamps: Array) -> float:
	var s := 0.0
	for l in lamps:
		var d2: float = (x - l.x) * (x - l.x) + (z - l.y) * (z - l.y)
		s += exp(-d2 / 130.0)
	return minf(s, 1.2)


## The hangar in its own frame. labels: bay i's number ("01"...). Returns its collision boxes as
## [lo, hi] pairs (hangar frame; the door's box last). xb: where the outside goes (the cladding, gables, roof,
## ridge vent, markings, door tracks); the base kit (scripts/base_kit.gd: hangar4_shell) passes a throwaway one,
## the random draws staying the same so nothing else in the base moves.
static func hangar(b: MB, lb: MB, labels: Array, rng: RandomNumberGenerator, xb: MB = null) -> Array:
	if xb == null:
		xb = b
	var solids := []
	var hx := W * 0.5
	var nt := int(L / TRUSS)
	var lamps := []
	for k in range(1, nt):
		for x in LAMP_X:
			lamps.append(Vector2(x, k * TRUSS))
	# The slab: 4 m cells, worn, warm under the lamps; joints every 8 m; the apron outside.
	var cell := 4.0
	for iz in int(L / cell):
		for ix in int(W / cell):
			var x0 := -hx + ix * cell
			var z0 := iz * cell
			var ps := [Vector3(x0, 0.05, z0), Vector3(x0 + cell, 0.05, z0), Vector3(x0 + cell, 0.05, z0 + cell), Vector3(x0, 0.05, z0 + cell)]
			var cs := []
			var wear := rng.randf_range(0.9, 1.04)
			for p in ps:
				var k := _pool(p.x, p.z, lamps)
				cs.append(_k(FLOOR, wear * (0.82 + 0.1 * sin(p.x * 0.7 + p.z * 0.4))).lerp(WARM, k * 0.38))
			_floor_quad(b, ps, cs)
	for k in range(1, int(W / 8.0)):
		_bx(b, Vector3(-hx + k * 8.0 - 0.06, 0.05, 0), Vector3(-hx + k * 8.0 + 0.06, 0.06, L), _k(FLOOR, 0.6))
	for k in range(1, int(L / 8.0)):
		_bx(b, Vector3(-hx, 0.05, k * 8.0 - 0.06), Vector3(hx, 0.06, k * 8.0 + 0.06), _k(FLOOR, 0.6))
	_bx(b, Vector3(-hx - 1.0, -0.3, -WALL_T), Vector3(hx + 1.0, 0.04, L + WALL_T), _k(FLOOR, 0.8))
	_bx(b, Vector3(-40, -0.3, -60), Vector3(40, 0.04, -WALL_T), APRON)
	for k in 6:
		var z := -60.0 + k * 10.0
		_bx(b, Vector3(-40, 0.04, z - 0.05), Vector3(40, 0.05, z + 0.05), _k(APRON, 0.75))
	# Walls: ribbed outside, a darker ribbed liner inside; the door's gap and the header over it.
	ribbed(xb, Vector3(-hx - WALL_T, 0, L + WALL_T), Vector3(0, 0, -1), Vector3.UP, L + WALL_T * 2.0, HW, Vector3.LEFT, WALL_A, rng)
	ribbed(xb, Vector3(hx + WALL_T, 0, -WALL_T), Vector3(0, 0, 1), Vector3.UP, L + WALL_T * 2.0, HW, Vector3.RIGHT, WALL_A, rng)
	ribbed(xb, Vector3(hx + WALL_T, 0, L + WALL_T), Vector3(-1, 0, 0), Vector3.UP, W + WALL_T * 2.0, HW, Vector3.BACK, WALL_A, rng)
	ribbed(b, Vector3(-hx, 0.05, 0.1), Vector3(0, 0, 1), Vector3.UP, L - 0.2, HW, Vector3.RIGHT, INNER, rng, false)
	ribbed(b, Vector3(hx, 0.05, L - 0.1), Vector3(0, 0, -1), Vector3.UP, L - 0.2, HW, Vector3.LEFT, INNER, rng, false)
	ribbed(b, Vector3(hx - 0.1, 0.05, L), Vector3(-1, 0, 0), Vector3.UP, W - 0.2, HW, Vector3.FORWARD, _k(INNER, 0.92), rng, false)
	var dw := DOOR_W * 0.5
	for sd: float in [-1.0, 1.0]:
		ribbed(xb, Vector3(sd * (hx + WALL_T), 0, -WALL_T), Vector3(-sd, 0, 0), Vector3.UP, hx + WALL_T - dw, HW, Vector3.FORWARD, WALL_A, rng)
		ribbed(b, Vector3(sd * dw, 0.05, 0.05), Vector3(sd, 0, 0), Vector3.UP, hx - dw, HW, Vector3.BACK, INNER, rng, false)
		_bx(xb, Vector3(minf(sd * dw, sd * (dw + 1.2)), 0, -WALL_T), Vector3(maxf(sd * dw, sd * (dw + 1.2)), DOOR_H, 0), STEEL)  # jamb
	ribbed(xb, Vector3(dw, DOOR_H, -WALL_T), Vector3(-1, 0, 0), Vector3.UP, DOOR_W, HW - DOOR_H, Vector3.FORWARD, WALL_A, rng, false)
	ribbed(b, Vector3(-dw, DOOR_H, 0.05), Vector3(1, 0, 0), Vector3.UP, DOOR_W, HW - DOOR_H, Vector3.BACK, INNER, rng, false)
	_bx(xb, Vector3(-dw - 1.2, DOOR_H - 1.0, -WALL_T - 0.3), Vector3(dw + 1.2, DOOR_H, 0.3), STEEL)  # lintel
	# Gables, the roof (dark underneath), the ridge vent.
	for z: float in [-WALL_T, L + WALL_T]:
		var nz := Vector3(0, 0, -1 if z < 0.0 else 1)
		xb.tri(Vector3(-hx - WALL_T, HW, z), Vector3(hx + WALL_T, HW, z), Vector3(0, RIDGE, z), _k(WALL_A, 0.9), nz)
		b.tri(Vector3(-hx, HW, z - nz.z), Vector3(hx, HW, z - nz.z), Vector3(0, RIDGE - 0.6, z - nz.z), ROOF_IN, -nz)
	for side: float in [-1.0, 1.0]:
		var e := Vector3(side * (hx + 1.5), HW - 0.3, 0)
		var r := Vector3(0, RIDGE, 0)
		var up := Vector3(side * (RIDGE - HW), hx, 0).normalized()
		for k in int((L + 4.0) / 2.0):
			var z0 := -2.0 + k * 2.0
			var c := ROOF_OUT if k % 2 == 0 else _k(ROOF_OUT, 0.88)
			xb.quad(e + Vector3(0, 0, z0), r + Vector3(0, 0, z0), r + Vector3(0, 0, z0 + 2.0), e + Vector3(0, 0, z0 + 2.0), c, up)
		b.quad(e + Vector3(0, -0.4, -1.0), r + Vector3(0, -0.4, -1.0), r + Vector3(0, -0.4, L + 1.0), e + Vector3(0, -0.4, L + 1.0), ROOF_IN, -up)
		# Skylight strip, faintly lit.
		var s0 := e.lerp(r, 0.45)
		var s1 := e.lerp(r, 0.55)
		lb.quad(s0 + Vector3(0, -0.45, 8.0), s1 + Vector3(0, -0.45, 8.0), s1 + Vector3(0, -0.45, L - 8.0), s0 + Vector3(0, -0.45, L - 8.0), Color(0.42, 0.46, 0.48), -up)
	_bx(xb, Vector3(-2.4, RIDGE - 0.3, -2.0), Vector3(2.4, RIDGE + 1.4, L + 2.0), _k(ROOF_OUT, 0.8))
	# Markings outside: "4" over the door, the firefly, hazard jambs, beacons, "4" down each side.
	number(xb, Vector3(10.0, DOOR_H + 1.2, -WALL_T - 0.08), Vector3(-1, 0, 0), Vector3.UP, Vector3.FORWARD, 7.5, "4", WHITE)
	emblem(xb, Vector3(-8.0, DOOR_H + 5.0, -WALL_T - 0.08), Vector3(1, 0, 0), Vector3.UP, Vector3.FORWARD, 4.0)
	for sd: float in [-1.0, 1.0]:
		var x := sd * (dw + 2.0)
		for k in int(DOOR_H / 1.6):
			_bx(xb, Vector3(x - 0.8, k * 1.6, -WALL_T - 0.2), Vector3(x + 0.8, k * 1.6 + 1.6, -WALL_T), YEL if k % 2 == 0 else BLK)
		_bx(lb, Vector3(x - 0.6, DOOR_H + 2.0, -WALL_T - 1.0), Vector3(x + 0.6, DOOR_H + 3.0, -WALL_T - 0.2), Color(1.0, 0.3, 0.1))
		number(xb, Vector3(sd * (hx + WALL_T + 0.08), 18.0, 5.0 if sd < 0.0 else 14.0), Vector3(0, 0, -sd), Vector3.UP, Vector3(sd, 0, 0), 16.0, "4", WHITE)
	# Inside: the big "4" and the firefly on the back wall.
	number(b, Vector3(10.0, 14.0, L - 0.2), Vector3(-1, 0, 0), Vector3.UP, Vector3.FORWARD, 20.0, "4", _k(WHITE, 0.8))
	if not BaseKit.has("hangar4_shell"):  # (the kit's shell paints GPT's stencil here instead)
		emblem(b, Vector3(-14.0, 26.0, L - 0.25), Vector3(-1, 0, 0), Vector3.UP, Vector3.FORWARD, 9.0)
	# Door tracks: the top rail out past both corners on its hangers, two rails in the apron.
	_bx(xb, Vector3(-hx - 22.0, DOOR_H + 0.4, -WALL_T - 2.6), Vector3(hx + 22.0, DOOR_H + 1.6, -WALL_T - 0.2), STEEL)
	for k in 9:
		var x := -hx - 20.0 + k * (W + 40.0) / 8.0
		_bx(xb, Vector3(x - 0.3, DOOR_H + 1.6, -WALL_T - 2.0), Vector3(x + 0.3, DOOR_H + 4.0, -WALL_T - 0.2), STEEL)
	for zr: float in [-WALL_T - 0.8, -WALL_T - 2.0]:
		_bx(xb, Vector3(-hx - 22.0, 0.04, zr - 0.2), Vector3(hx + 22.0, 0.14, zr + 0.2), _k(STEEL, 1.3))
	# Columns, trusses, the lamps (and the light they throw is in the floor's colours).
	for k in nt + 1:
		var z := k * TRUSS
		for side: float in [-1.0, 1.0]:
			_bx(b, Vector3(side * hx - (1.0 if side > 0.0 else 0.0), 0, z - 0.6), Vector3(side * hx + (0.0 if side > 0.0 else 1.0), HW, z + 0.6), STEEL)
		if k == 0 or k == nt:
			continue
		var yb := HW - 2.0
		b.beam(Vector3(-hx, yb, z), Vector3(hx, yb, z), 0.7, STEEL)
		for side: float in [-1.0, 1.0]:
			b.beam(Vector3(side * hx, HW - 0.3, z), Vector3(0, RIDGE - 1.0, z), 0.7, STEEL)
			for xi: float in [11.0, 22.0, 33.0]:
				var x: float = side * xi
				var yt := HW - 0.3 + (RIDGE - 1.0 - HW + 0.3) * (1.0 - xi / hx)
				b.beam(Vector3(x, yb, z), Vector3(x, yt, z), 0.35, STEEL)
				var x2: float = side * (xi - 11.0)
				var yt2 := HW - 0.3 + (RIDGE - 1.0 - HW + 0.3) * (1.0 - (xi - 11.0) / hx)
				b.beam(Vector3(x, yb, z), Vector3(x2, yt2, z), 0.3, STEEL)
		for x in LAMP_X:
			b.beam(Vector3(x, yb, z), Vector3(x, yb - 3.0, z), 0.1, STEEL)
			b.prism(Vector3(x, yb - 3.6, z), Vector3(x, yb - 3.0, z), 1.6, 0.5, 6, _k(STEEL, 0.8))
			lb.prism(Vector3(x, yb - 3.62, z), Vector3(x, yb - 3.5, z), 1.35, 1.2, 6, LAMP)
	# Longitudinal purlins under the roof.
	for xi: float in [-33.0, -11.0, 11.0, 33.0]:
		b.beam(Vector3(xi, HW - 2.0, 0.5), Vector3(xi, HW - 2.0, L - 0.5), 0.35, STEEL)
	# High catwalks down both walls (with ladders), cable runs under them.
	for side: float in [-1.0, 1.0]:
		var cx := side * (hx - 1.6)
		_bx(b, Vector3(cx - 1.4, 34.0, 1.0), Vector3(cx + 1.4, 34.3, L - 1.0), _k(YEL, 0.75))
		b.beam(Vector3(cx - side * 1.4, 35.3, 1.0), Vector3(cx - side * 1.4, 35.3, L - 1.0), 0.08, YEL)
		for k in nt + 1:
			b.beam(Vector3(cx - side * 1.4, 34.3, maxf(k * TRUSS, 1.0)), Vector3(cx - side * 1.4, 35.3, maxf(k * TRUSS, 1.0)), 0.07, YEL)
		for z: float in [6.0, L - 6.0]:
			b.beam(Vector3(cx, 0.0, z), Vector3(cx, 34.0, z), 0.12, STEEL)
			b.beam(Vector3(cx + 0.6, 0.0, z), Vector3(cx + 0.6, 34.0, z), 0.12, STEEL)
		for k in 3:
			var y := 30.0 + k * 0.5
			b.beam(Vector3(side * (hx - 0.4), y, 0.5), Vector3(side * (hx - 0.4), y, L - 0.5), 0.14, Color(0.1, 0.1, 0.1) if k != 1 else Color(0.35, 0.14, 0.1))
		for k in nt:
			var z := k * TRUSS + 7.0
			b.beam(Vector3(side * (hx - 0.4), 30.0, z), Vector3(side * (hx - 0.4), 0.5, z), 0.12, Color(0.1, 0.1, 0.1))
			_bx(b, Vector3(side * (hx - 0.9) - 0.4, 1.0, z - 0.6), Vector3(side * (hx - 0.9) + 0.4, 2.4, z + 0.6), Color(0.5, 0.52, 0.48))  # junction box
	# Crane rails on brackets, a bridge crane with its trolley and hook, high above everything.
	var ry := 42.0
	for side: float in [-1.0, 1.0]:
		var rx := side * (hx - 3.0)
		_bx(b, Vector3(rx - 0.6, ry, 0.5), Vector3(rx + 0.6, ry + 1.4, L - 0.5), STEEL)
		for k in nt + 1:
			_bx(b, Vector3(minf(rx, side * hx) - 0.5, ry - 1.0, k * TRUSS - 0.5), Vector3(maxf(rx, side * hx) + 0.5, ry, k * TRUSS + 0.5), STEEL)
	var cz := 58.0
	for k in int((W - 6.0) / 4.0) + 1:
		var x0 := -hx + 3.0 + k * 4.0
		_bx(b, Vector3(x0, ry + 1.4, cz - 1.2), Vector3(minf(x0 + 4.0, hx - 3.0), ry + 3.4, cz + 1.2), YEL if k % 2 == 0 else BLK)
	for side: float in [-1.0, 1.0]:
		_bx(b, Vector3(side * (hx - 3.0) - 1.0, ry + 1.4, cz - 4.0), Vector3(side * (hx - 3.0) + 1.0, ry + 3.0, cz + 4.0), STEEL)
	_bx(b, Vector3(6.0, ry + 3.4, cz - 2.0), Vector3(10.0, ry + 5.0, cz + 2.0), _k(YEL, 0.8))
	b.beam(Vector3(7.6, ry + 1.4, cz), Vector3(7.6, 27.0, cz), 0.12, BLK)
	b.beam(Vector3(8.4, ry + 1.4, cz), Vector3(8.4, 27.0, cz), 0.12, BLK)
	_bx(b, Vector3(7.2, 25.0, cz - 0.7), Vector3(8.8, 27.0, cz + 0.7), YEL)
	_bx(b, Vector3(7.7, 23.6, cz - 0.2), Vector3(8.3, 25.0, cz + 0.2), STEEL)
	# Floor markings: hazard-edged aisle, a dashed lead line out of the door, the door's threshold.
	for side: float in [-1.0, 1.0]:
		var k := 0
		var z := 3.0
		while z < L - 4.0:
			_bx(b, Vector3(side * 17.0 - 0.35, 0.05, z), Vector3(side * 17.0 + 0.35, 0.075, z + 2.0), YEL if k % 2 == 0 else BLK)
			z += 2.0
			k += 1
	var zz := -58.0
	while zz < L - 8.0:
		_bx(b, Vector3(-0.3, 0.05, zz), Vector3(0.3, 0.08, zz + 3.0), YEL)
		zz += 6.0
	for k in int(DOOR_W / 1.6):
		var x0 := -DOOR_W * 0.5 + k * 1.6
		_bx(b, Vector3(x0, 0.05, 0.3), Vector3(x0 + 1.6, 0.075, 1.8), YEL if k % 2 == 0 else BLK)
	# The bays.
	for i in 8:
		_bay(b, i, String(labels[i]) if i < labels.size() else "", rng, solids)
	# Tool carts, a fuel bowser and a tug in the aisle's edges.
	for s: Vector3 in TUG_SPOTS:  # (s: x, turn, z; HangarBase puts the model at the same spots, the draws from the rng as ever)
		if ResourceLoader.exists(TUG):
			rng.randi()
		else:
			cart(b, Transform3D(Basis(Vector3.UP, s.y), Vector3(s.x, 0, s.z)), rng)
	bowser(b, Transform3D(Basis(Vector3.UP, PI), Vector3(12.0, 0, 96.0)))
	# Collision: walls, the header, the roof, the closed doors (last).
	solids.append([Vector3(-hx - WALL_T, -1.0, -WALL_T), Vector3(-hx, HW, L + WALL_T)])
	solids.append([Vector3(hx, -1.0, -WALL_T), Vector3(hx + WALL_T, HW, L + WALL_T)])
	solids.append([Vector3(-hx, -1.0, L), Vector3(hx, HW, L + WALL_T)])
	solids.append([Vector3(-hx, -1.0, -WALL_T), Vector3(-dw, HW, 0)])
	solids.append([Vector3(dw, -1.0, -WALL_T), Vector3(hx, HW, 0)])
	solids.append([Vector3(-dw, DOOR_H, -WALL_T), Vector3(dw, HW, 0)])
	solids.append([Vector3(-hx - 1.5, HW, -2.0), Vector3(hx + 1.5, RIDGE + 1.0, L + 2.0)])
	solids.append([Vector3(-dw, -1.0, -WALL_T - 3.0), Vector3(dw, DOOR_H, 0)])
	return solids


## A bay: gantry towers either side of the TSF with decks at the cockpit and the shoulders and a
## catwalk across the top, arms reaching forward, the yellow box and its number on the floor and
## the wall, cabinets and crates.
static func _bay(b: MB, i: int, label: String, rng: RandomNumberGenerator, solids: Array) -> void:
	var bl := bay_local(i)
	var side := signf(bl.x)
	var tx := side * (BAY_X + 3.5)
	for dz: float in [-9.5, 9.5]:
		var z: float = bl.z + dz
		for c in [Vector2(-0.8, -0.8), Vector2(0.8, -0.8), Vector2(0.8, 0.8), Vector2(-0.8, 0.8)]:
			_bx(b, Vector3(tx + c.x - 0.2, 0, z + c.y - 0.2), Vector3(tx + c.x + 0.2, GANTRY_H, z + c.y + 0.2), STEEL)
		for k in int(GANTRY_H / 3.0):
			var y := k * 3.0 + 1.5
			_bx(b, Vector3(tx - 1.0, y, z - 1.0), Vector3(tx + 1.0, y + 0.25, z + 1.0), YEL if k % 2 == 0 else _k(STEEL, 1.2))
		solids.append([Vector3(tx - 1.1, -1.0, z - 1.1), Vector3(tx + 1.1, GANTRY_H, z + 1.1)])
		for yy: float in [10.0, 16.5]:
			var x1 := side * (BAY_X - 3.0)
			_bx(b, Vector3(minf(tx, x1) - 1.0, yy - 0.3, z - 1.1), Vector3(maxf(tx, x1) + 1.0, yy, z + 1.1), _k(YEL, 0.8))
			b.beam(Vector3(tx, yy + 1.1, z - 1.1), Vector3(x1, yy + 1.1, z - 1.1), 0.07, YEL)
			b.beam(Vector3(tx, yy + 1.1, z + 1.1), Vector3(x1, yy + 1.1, z + 1.1), 0.07, YEL)
			# Hoses and cables hanging off the arms.
			b.beam(Vector3(x1, yy - 0.3, z + 0.6 * side), Vector3(x1 + side * 0.4, 0.2, z + 1.4 * side), 0.1, Color(0.1, 0.1, 0.1))
	for yy: float in [10.0, 16.5, GANTRY_H - 1.0]:
		_bx(b, Vector3(tx - 1.2, yy - 0.3, bl.z - 9.5), Vector3(tx + 1.2, yy, bl.z + 9.5), _k(YEL, 0.8))
		b.beam(Vector3(tx + side * 1.2, yy + 1.1, bl.z - 9.5), Vector3(tx + side * 1.2, yy + 1.1, bl.z + 9.5), 0.07, YEL)
	# Floor: the box, the number in front of the machine, a stop line.
	var ax := side * (BAY_X - 9.0)
	for e in [[Vector3(side * (BAY_X - 9.0), 0, bl.z - 11.8), Vector3(side * (BAY_X + 9.0), 0, bl.z - 11.4)],
			[Vector3(side * (BAY_X - 9.0), 0, bl.z + 11.4), Vector3(side * (BAY_X + 9.0), 0, bl.z + 11.8)],
			[Vector3(side * (BAY_X - 9.0), 0, bl.z - 11.8), Vector3(side * (BAY_X - 8.6), 0, bl.z + 11.8)]]:
		var lo: Vector3 = e[0]
		var hi: Vector3 = e[1]
		_bx(b, Vector3(minf(lo.x, hi.x), 0.05, minf(lo.z, hi.z)), Vector3(maxf(lo.x, hi.x), 0.08, maxf(lo.z, hi.z)), YEL)
	if label != "":
		# Read from the aisle, looking into the bay.
		var r := Vector3(0, 0, side)
		var up := Vector3(side, 0, 0)
		var o := Vector3(ax + side * 1.0, 0.085, bl.z - side * 3.0)
		number(b, o, r, up, Vector3.UP, 4.0, label, WHITE)
		# On the wall above the bay, facing the aisle.
		number(b, Vector3(side * (W * 0.5 - 0.3), 36.5, bl.z - side * 4.5), Vector3(0, 0, side), Vector3.UP, Vector3(-side, 0, 0), 5.0, label, _k(WHITE, 0.85))
	var wx := side * (W * 0.5 - 1.2)
	_bx(b, Vector3(wx - 0.6, 0, bl.z - 4.5), Vector3(wx + 0.6, 2.2, bl.z - 1.5), Color(0.55, 0.16, 0.12))
	_bx(b, Vector3(wx - 0.6, 0, bl.z + 1.5), Vector3(wx + 0.6, 1.6, bl.z + 5.0), DM.OLIVE)
	DM.crates(b, Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(side * (BAY_X + 9.5), 0, bl.z + rng.randf_range(-6.0, 6.0))), rng)
	if label == "":
		# The spare bay: a jump unit on a stand, an arm on blocks.
		_bx(b, Vector3(side * BAY_X - 2.0, 0, bl.z - 2.0), Vector3(side * BAY_X + 2.0, 1.2, bl.z + 2.0), STEEL)
		b.prism(Vector3(side * BAY_X, 1.2, bl.z), Vector3(side * BAY_X, 6.5, bl.z), 1.4, 1.1, 8, Color(0.42, 0.44, 0.42))
		b.prism(Vector3(side * BAY_X, 0.6, bl.z + 4.5), Vector3(side * BAY_X, 1.6, bl.z + 4.5), 1.0, 1.3, 8, BLK)
		_bx(b, Vector3(side * BAY_X - 1.0, 0, bl.z - 8.0), Vector3(side * BAY_X + 1.0, 1.4, bl.z - 3.5), Color(0.62, 0.64, 0.6))


## One sliding door leaf (centred on its local x, bottom at y 0): ribbed, hazard foot, the firefly.
static func door_leaf(rng: RandomNumberGenerator) -> ArrayMesh:
	var b := MB.new()
	var hw := DOOR_W * 0.25 + 0.6
	ribbed(b, Vector3(-hw, 0, -0.4), Vector3(1, 0, 0), Vector3.UP, hw * 2.0, DOOR_H + 0.4, Vector3.FORWARD, WALL_A.lightened(0.04), rng)
	ribbed(b, Vector3(hw, 0, 0.4), Vector3(-1, 0, 0), Vector3.UP, hw * 2.0, DOOR_H + 0.4, Vector3.BACK, INNER, rng, false)
	for k in int(hw * 2.0 / 1.6):
		var x0 := -hw + k * 1.6
		_bx(b, Vector3(x0, 0.0, -0.5), Vector3(x0 + 1.6, 1.4, 0.5), YEL if k % 2 == 0 else BLK)
	_bx(b, Vector3(-hw, DOOR_H - 0.2, -0.5), Vector3(hw, DOOR_H + 0.6, 0.5), STEEL)
	for x: float in [-hw + 0.3, hw - 0.3]:
		_bx(b, Vector3(x - 0.3, 0, -0.5), Vector3(x + 0.3, DOOR_H + 0.4, 0.5), STEEL)
	emblem(b, Vector3(0, 20.0, -0.45), Vector3(1, 0, 0), Vector3.UP, Vector3.FORWARD, 4.5)
	return b.commit()


# --- equipment (any transform: origin on the ground, facing -z) ---

static func cart(b: MB, xf: Transform3D, rng: RandomNumberGenerator) -> void:
	var col: Color = [Color(0.62, 0.15, 0.12), Color(0.2, 0.3, 0.5), DM.OLIVE][rng.randi() % 3]
	b.box(Transform3D(xf.basis, xf * Vector3(0, 0.9, 0)), Vector3(1.2, 0.8, 2.0), col)
	b.box(Transform3D(xf.basis, xf * Vector3(0, 1.45, 0.3)), Vector3(1.1, 0.3, 1.2), _k(col, 0.8))
	b.beam(xf * Vector3(-0.5, 1.3, -1.0), xf * Vector3(0.5, 1.3, -1.0), 0.06, STEEL)
	for c in [Vector3(-0.5, 0.2, -0.8), Vector3(0.5, 0.2, -0.8), Vector3(-0.5, 0.2, 0.8), Vector3(0.5, 0.2, 0.8)]:
		b.box(Transform3D(xf.basis, xf * c), Vector3(0.12, 0.4, 0.4), BLK)


## A fuel bowser: cab, a tank on the back, hose reel.
static func bowser(b: MB, xf: Transform3D) -> void:
	var olive := DM.OLIVE
	b.box(Transform3D(xf.basis, xf * Vector3(0, 1.6, -3.2)), Vector3(2.4, 2.0, 2.0), olive)
	b.box(Transform3D(xf.basis, xf * Vector3(0, 2.0, -3.9)), Vector3(2.2, 0.8, 0.1), Color(0.2, 0.28, 0.32))
	b.box(Transform3D(xf.basis, xf * Vector3(0, 0.9, 0.4)), Vector3(2.2, 0.5, 6.4), STEEL)
	b.prism(xf * Vector3(0, 2.0, -1.6), xf * Vector3(0, 2.0, 3.4), 1.15, 1.15, 8, Color(0.58, 0.6, 0.55))
	b.box(Transform3D(xf.basis, xf * Vector3(0, 2.0, 3.6)), Vector3(1.4, 1.4, 0.4), Color(0.75, 0.6, 0.12))
	for z: float in [-3.0, 0.0, 2.6]:
		for sd: float in [-1.05, 1.05]:
			b.box(Transform3D(xf.basis, xf * Vector3(sd, 0.5, z)), Vector3(0.4, 1.0, 1.0), BLK)


# --- the base's buildings (world: p on the ground, yaw; local x along, -z its front) ---

## A building's footprint as a world collision box (yaw a quarter turn: axis-aligned).
static func _foot(p: Vector3, yaw: float, hx: float, hz: float, h: float) -> AABB:
	var ex := absf(cos(yaw)) * hx + absf(sin(yaw)) * hz
	var ez := absf(sin(yaw)) * hx + absf(cos(yaw)) * hz
	return AABB(Vector3(p.x - ex, p.y - 1.0, p.z - ez), Vector3(ex * 2.0, h + 1.0, ez * 2.0))


## A box building with a gable roof: walls in `col`, a band of windows per floor along both long
## sides, a door at the front. len along x, wid along z.
static func block(b: MB, xf: Transform3D, len: float, wid: float, h: float, floors: int, col: Color, roof: Color, rng: RandomNumberGenerator) -> void:
	var hx := len * 0.5
	var hz := wid * 0.5
	b.box(Transform3D(xf.basis, xf * Vector3(0, h * 0.5, 0)), Vector3(len, h, wid), col)
	b.box(Transform3D(xf.basis, xf * Vector3(0, 0.5, 0)), Vector3(len + 0.3, 1.0, wid + 0.3), _k(col, 0.7))  # plinth, grime
	var fh := h / floors
	for f in floors:
		var y := f * fh + fh * 0.45
		for sd: float in [-1.0, 1.0]:
			var nrm: Vector3 = xf.basis * Vector3(0, 0, sd)
			var k := -hx + 2.0
			while k < hx - 2.5:
				var lit := rng.randf() < 0.15
				var c0 := xf * Vector3(k, y, sd * (hz + 0.03))
				var c1 := xf * Vector3(k + 1.5, y, sd * (hz + 0.03))
				var up: Vector3 = xf.basis * Vector3(0, fh * 0.35, 0)
				b.quad(c0, c1, c1 + up, c0 + up, Color(0.62, 0.56, 0.36) if lit else Color(0.16, 0.2, 0.24), nrm)
				k += 3.0
	b.box(Transform3D(xf.basis, xf * Vector3(0, 1.1, -hz - 0.02)), Vector3(1.6, 2.2, 0.1), Color(0.25, 0.2, 0.15))
	b.box(Transform3D(xf.basis, xf * Vector3(0, 2.4, -hz - 0.8)), Vector3(3.0, 0.15, 1.6), _k(roof, 0.9))
	var rise := wid * 0.22
	for sd: float in [-1.0, 1.0]:
		var e0 := xf * Vector3(-hx - 0.4, h, sd * (hz + 0.5))
		var e1 := xf * Vector3(hx + 0.4, h, sd * (hz + 0.5))
		var r0 := xf * Vector3(-hx - 0.4, h + rise, 0)
		var r1 := xf * Vector3(hx + 0.4, h + rise, 0)
		b.quad_auto(e0, e1, r1, r0, roof if sd < 0.0 else _k(roof, 0.88), xf.basis * Vector3(0, 1, sd * 0.6))
	for sx: float in [-1.0, 1.0]:
		b.tri(xf * Vector3(sx * hx, h, -hz), xf * Vector3(sx * hx, h, hz), xf * Vector3(sx * hx, h + rise, 0), _k(col, 0.9), xf.basis * Vector3(sx, 0, 0))


static func tank(b: MB, p: Vector3, r: float, h: float, col: Color) -> void:
	b.prism(p, p + Vector3(0, h, 0), r, r, 12, col)
	b.prism(p + Vector3(0, h, 0), p + Vector3(0, h + r * 0.25, 0), r, r * 0.15, 12, _k(col, 0.9))
	b.prism(p, p + Vector3(0, 0.8, 0), r + 0.3, r + 0.3, 12, _k(col, 0.6), false)
	b.beam(p + Vector3(r + 0.1, 0, 0), p + Vector3(r + 0.1, h, 0), 0.08, STEEL)  # ladder rails
	b.beam(p + Vector3(r + 0.1, 0, 0.5), p + Vector3(r + 0.1, h, 0.5), 0.08, STEEL)


static func prop(b: MB, ty: String, pr: Dictionary, p: Vector3, yaw: float, rng: RandomNumberGenerator, solids: Array) -> bool:
	var xf := Transform3D(Basis(Vector3.UP, yaw), p)
	match ty:
		"barracks":
			var len := float(pr.get("len", 40.0))
			var wid := float(pr.get("wid", 12.0))
			var fl := int(pr.get("floors", 2))
			block(b, xf, len, wid, 3.4 * fl, fl, Color(0.66, 0.64, 0.56), Color(0.32, 0.36, 0.33), rng)
			solids.append(_foot(p, yaw, len * 0.5, wid * 0.5, 3.4 * fl + wid * 0.22))
		"mess":
			block(b, xf, 32.0, 18.0, 6.0, 1, Color(0.72, 0.70, 0.62), Color(0.45, 0.22, 0.17), rng)
			b.prism(xf * Vector3(10.0, 6.0, 3.0), xf * Vector3(10.0, 12.0, 3.0), 0.6, 0.5, 6, STEEL)  # the kitchen's flue
			b.box(Transform3D(xf.basis, xf * Vector3(-6.0, 4.6, -9.1)), Vector3(6.0, 1.2, 0.1), Color(0.7, 0.14, 0.1))  # its sign
			for k in 3:
				cart(b, Transform3D(xf.basis, xf * Vector3(8.0 + k * 1.6, 0, -11.0)), rng)
			solids.append(_foot(p, yaw, 16.0, 9.0, 10.0))
		"shed":
			var len := float(pr.get("len", 24.0))
			var hgt := float(pr.get("h", 12.0))
			var hz := 8.0
			ribbed(b, xf * Vector3(-len * 0.5, 0, hz), xf.basis * Vector3(1, 0, 0), Vector3.UP, len, hgt, xf.basis * Vector3(0, 0, 1), WALL_A, rng)
			for sx: float in [-1.0, 1.0]:
				ribbed(b, xf * Vector3(sx * len * 0.5, 0, -hz * sx), xf.basis * Vector3(0, 0, sx), Vector3.UP, hz * 2.0, hgt, xf.basis * Vector3(sx, 0, 0), WALL_A, rng)
			b.quad(xf * Vector3(-len * 0.5, 0.05, -hz), xf * Vector3(len * 0.5, 0.05, -hz), xf * Vector3(len * 0.5, hgt, -hz), xf * Vector3(-len * 0.5, hgt, -hz), Color(0.06, 0.06, 0.07), xf.basis * Vector3(0, 0, -1))
			b.box(Transform3D(xf.basis, xf * Vector3(0, hgt - 1.2, -hz - 0.1)), Vector3(len, 2.4, 0.2), WALL_A)
			b.box(Transform3D(xf.basis, xf * Vector3(0, hgt + 0.2, 0)), Vector3(len + 1.0, 0.4, hz * 2.0 + 1.5), ROOF_OUT)
			b.box(Transform3D(xf.basis, xf * Vector3(-len * 0.25, 0.9, -hz + 4.0)), Vector3(4.0, 1.8, 7.0), DM.OLIVE)  # a truck in for work
			solids.append(_foot(p, yaw, len * 0.5, hz, hgt))
		"water_tower":
			var h := float(pr.get("h", 20.0))
			for c in [Vector3(-3, 0, -3), Vector3(3, 0, -3), Vector3(3, 0, 3), Vector3(-3, 0, 3)]:
				b.beam(p + c, p + c * 0.7 + Vector3(0, h, 0), 0.4, STEEL)
			for y: float in [h * 0.33, h * 0.66]:
				b.beam(p + Vector3(-2.6, y, -2.6), p + Vector3(2.6, y, 2.6), 0.15, STEEL)
				b.beam(p + Vector3(2.6, y, -2.6), p + Vector3(-2.6, y, 2.6), 0.15, STEEL)
			tank(b, p + Vector3(0, h, 0), 4.5, 6.0, Color(0.62, 0.66, 0.62))
			solids.append(AABB(p - Vector3(4.5, 1.0, 4.5), Vector3(9.0, h + 8.0, 9.0)))
		"fuel_tank":
			var r := float(pr.get("r", 6.0))
			var h := float(pr.get("h", 10.0))
			tank(b, p, r, h, Color(0.66, 0.66, 0.6))
			b.bag_ring(p, r + 4.0, 1.4, 0.0, TAU * 0.88, rng, 0.8)
			solids.append(AABB(p - Vector3(r, 1.0, r), Vector3(r * 2.0, h + r * 0.25 + 1.0, r * 2.0)))
		"radar":
			b.prism(p, p + Vector3(0, 6.0, 0), 2.2, 1.6, 8, DM.CONCRETE)
			b.prism(p + Vector3(0, 6.0, 0), p + Vector3(0, 9.0, 0), 0.5, 0.5, 6, STEEL)
			var tilt: Vector3 = xf.basis * Vector3(0, 0.55, -1).normalized()
			var c := p + Vector3(0, 9.5, 0)
			b.prism(c - tilt * 0.4, c + tilt * 1.6, 0.6, 5.0, 12, Color(0.82, 0.83, 0.8), false)
			b.beam(c + tilt * 1.4, c + tilt * 4.5, 0.12, STEEL)
			solids.append(AABB(p - Vector3(2.5, 1.0, 2.5), Vector3(5.0, 11.0, 5.0)))
		"container":
			var cols := [Color(0.55, 0.2, 0.14), Color(0.22, 0.34, 0.5), Color(0.33, 0.4, 0.25), Color(0.6, 0.5, 0.25)]
			var n := int(pr.get("n", 1))
			for k in n:
				var q := xf * Vector3(0, (k / 2) * 2.6, (k % 2) * 2.6)
				var cc: Color = cols[rng.randi() % cols.size()]
				b.box(Transform3D(xf.basis, q + Vector3(0, 1.3, 0)), Vector3(12.0, 2.6, 2.44), cc)
				for s in 10:
					var x := -5.4 + s * 1.2
					b.box(Transform3D(xf.basis, q + xf.basis * Vector3(x, 1.3, 0)), Vector3(0.3, 2.4, 2.54), _k(cc, 0.85))
			solids.append(_foot(p + xf.basis * Vector3(0, 0, 1.3 * mini(n - 1, 1)), yaw, 6.0, 1.2 + 1.3 * mini(n - 1, 1), 2.6 * ((n + 1) / 2)))
		"bowser":
			bowser(b, xf)
		"cart":
			cart(b, xf, rng)
		"generator":
			b.box(Transform3D(xf.basis, xf * Vector3(0, 1.0, 0)), Vector3(3.0, 1.8, 1.6), DM.OLIVE)
			b.box(Transform3D(xf.basis, xf * Vector3(0.4, 1.0, -0.81)), Vector3(1.4, 0.8, 0.05), Color(0.12, 0.12, 0.12))
			b.beam(xf * Vector3(-1.0, 1.9, 0.3), xf * Vector3(-1.0, 3.2, 0.3), 0.15, STEEL)
			b.beam(xf * Vector3(1.5, 0.3, 0), xf * Vector3(5.0, 0.05, 2.0), 0.1, BLK)  # its cable off across the ground
		"wall":
			# Concrete T-walls (blast walls) from p to "to", 3.6 m tall, 1.5 m sections.
			var e: Array = pr.get("to", [p.x, p.z])
			var q := Vector3(float(e[0]), p.y, float(e[1]))
			var d := q - p
			var n := maxi(1, int(d.length() / 1.55))
			var yw := atan2(-d.x, -d.z)
			for k in n:
				var c := p + d * ((k + 0.5) / n)
				var cc := _k(DM.CONCRETE, rng.randf_range(0.82, 1.0))
				b.box(Transform3D(Basis(Vector3.UP, yw), c + Vector3(0, 1.8, 0)), Vector3(0.35, 3.6, 1.45), cc)
				b.box(Transform3D(Basis(Vector3.UP, yw), c + Vector3(0, 0.35, 0)), Vector3(1.6, 0.7, 1.45), _k(cc, 0.9))
			solids.append(AABB(Vector3(minf(p.x, q.x) - 0.9, p.y - 1.0, minf(p.z, q.z) - 0.9), Vector3(absf(d.x) + 1.8, 4.6, absf(d.z) + 1.8)))
		"road":
			var pts: Array = pr.get("pts", [])
			var w := float(pr.get("w", 8.0)) * 0.5
			for k in pts.size() - 1:
				var a := Vector3(float(pts[k][0]), 0, float(pts[k][1]))
				var c := Vector3(float(pts[k + 1][0]), 0, float(pts[k + 1][1]))
				a.y = Terrain.height(a.x, a.z) + 0.06
				c.y = Terrain.height(c.x, c.z) + 0.06
				var f := (c - a)
				f.y = 0.0
				var len := f.length()
				f = f / maxf(len, 0.01)
				var s := Vector3(-f.z, 0, f.x)
				b.quad(a - s * w - f * w, c - s * w + f * w, c + s * w + f * w, a + s * w - f * w, ASPHALT, Vector3.UP)
				var u := 4.0
				while u < len - 4.0:
					var m0 := a + f * u + Vector3(0, 0.02, 0)
					b.quad(m0 - s * 0.15, m0 - s * 0.15 + f * 3.0, m0 + s * 0.15 + f * 3.0, m0 + s * 0.15, Color(0.8, 0.7, 0.3), Vector3.UP)
					u += 9.0
		"sign":
			var col := Color.html(String(pr.get("col", "#e8e6dc")))
			for sx: float in [-0.9, 0.9]:
				b.beam(xf * Vector3(sx, 0, 0), xf * Vector3(sx, 2.8, 0), 0.1, STEEL)
			b.box(Transform3D(xf.basis, xf * Vector3(0, 2.4, 0)), Vector3(2.4, 1.2, 0.08), col)
			b.box(Transform3D(xf.basis, xf * Vector3(0, 2.4, -0.05)), Vector3(1.8, 0.2, 0.02), Color(0.15, 0.15, 0.15))
			if pr.has("n"):
				number(b, xf * Vector3(0.6, 1.95, -0.06), xf.basis * Vector3(-1, 0, 0), Vector3.UP, xf.basis * Vector3(0, 0, -1), 0.8, String(pr["n"]), Color(0.1, 0.1, 0.1))
		"hardstand":
			# A numbered landing spot: a lighter square, a broken yellow ring, the number, a lead-in.
			var hs := 12.0
			b.quad(xf * Vector3(-hs, 0.07, -hs), xf * Vector3(hs, 0.07, -hs), xf * Vector3(hs, 0.07, hs), xf * Vector3(-hs, 0.07, hs), Color(0.62, 0.62, 0.58), Vector3.UP)
			for k in 20:
				if k % 5 == 4:
					continue
				var a0 := TAU * k / 20.0
				var a1 := TAU * (k + 0.7) / 20.0
				var r0 := 8.0
				var r1 := 9.0
				b.quad(xf * Vector3(cos(a0) * r0, 0.09, sin(a0) * r0), xf * Vector3(cos(a1) * r0, 0.09, sin(a1) * r0),
					xf * Vector3(cos(a1) * r1, 0.09, sin(a1) * r1), xf * Vector3(cos(a0) * r1, 0.09, sin(a0) * r1), YEL, Vector3.UP)
			var lab := String(pr.get("n", ""))
			var nh := 5.0
			number(b, xf * Vector3(-lab.length() * nh * 0.39, 0.1, nh * 0.5), xf.basis * Vector3(1, 0, 0), xf.basis * Vector3(0, 0, -1), Vector3.UP, nh, lab, WHITE)
			b.quad(xf * Vector3(-0.3, 0.09, hs - 3.0), xf * Vector3(0.3, 0.09, hs - 3.0), xf * Vector3(0.3, 0.09, hs + 6.0), xf * Vector3(-0.3, 0.09, hs + 6.0), YEL, Vector3.UP)
		_:
			return false
	return true
