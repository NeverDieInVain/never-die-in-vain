class_name DSlope
extends RefCounted
## THE DESTROYER-CLASS AND THE LIE OF THE LAND (the Developer 2026-12-24: "make destroyers not be able to charge up
## unrealistically high slopes"). Host only (Swarm._d_slope_pass): the step itself, GDScript's or the C++'s, knows nothing of
## slopes, so this only does what a building's push already does to it: holds its speed down (_v) and swings it off its line
## (dsw, dsd). A guest draws the Destroyer-class where the host has them; blocked() is the same on both.
##
## The slope is measured over its own length (BODY), on the heightmap (31 m cells) without the metre-high bumps, ahead of it
## as far as it needs to slow down in (a face steeper than WALK_MAX: whichever way it's crossed, only down it is a way):
##   up to CHARGE_EASY   it charges as on the flat
##   to CHARGE_MAX       slower the steeper, down to CHARGE_END_V
##   to WALK_MAX         no charge: a walk, and only where there's no gentler way
##   steeper             not at all: it goes along the foot of it till the way's clear
## Down a slope: free to DOWN_EASY, held to CHARGE_END_V by DOWN_MAX. Across: as on the flat.
## Never left at the foot for good: PATIENCE s without getting nearer, and it climbs what it can (PUSH_MAX, at PUSH_V) for PUSH_T s;
## no nearer for a third time, and no human near enough to see it: whatever's in its way.
## Not after a pilot it hunts: up a cliff they're safe from it, and it goes round the foot.
## A face over PUSH_MAX is a wall to one by it, whatever shoves it (Swarm._d_slope_wall).

const CHARGE_EASY := 15.0  # degrees, along its way
const CHARGE_MAX := 32.0
const WALK_MAX := 42.0
const PUSH_MAX := 50.0
const DOWN_EASY := 30.0
const DOWN_MAX := 50.0
const CHARGE_END_V := 9.0  # m/s (Swarm.D_CRAWL)
const WALK_V := 4.0
const PUSH_V := 3.0
const BRAKE := 18.0  # m/s2 it slows by before a slope (its own legs and the climb)
const BODY := 36.0  # m: its length
const EVERY := 6  # ticks between two looks at the ground ahead
const SEEK := 0.5  # s between two looks round for a way
const HOLD := 0.9  # s it keeps to the way it found (over SEEK, and over the far ones' step)
const PATIENCE := 25.0
const PUSH_T := 20.0
const NEARER := 15.0  # m nearer its goal: it's getting on
const FAN: Array[float] = [0.0, 0.4, 0.8, 1.2, 1.57, 2.0, 2.5]  # rad off the straight way

static var off := "--d-slope=off" in OS.get_cmdline_user_args()  # (A/B: up anything at full charge, as before)
static var T_EASY := tan(deg_to_rad(CHARGE_EASY))
static var T_CHARGE := tan(deg_to_rad(CHARGE_MAX))
static var T_WALK := tan(deg_to_rad(WALK_MAX))
static var T_PUSH := tan(deg_to_rad(PUSH_MAX))
static var T_DOWN := tan(deg_to_rad(DOWN_EASY))
const T_ANY := 1.0e6
const T_DROP := -0.1  # (on a face steeper than WALK_MAX: any way but down it is no way, or it zigzags up a cliff)


## One Destroyer-class on or before a steep slope.
class On:
	var cap := INF  # m/s
	var side := 0.0  # which way round it's going: + left
	var turn := 0.0  # rad off the straight way
	var seek_t := -1.0  # when it looks round next
	var seen := 0.0  # when the ground ahead of it was last looked at
	var best := INF  # m: the nearest it's been to its goal
	var best_t := 0.0
	var push_t := -1.0  # climbing what it can till then ...
	var lim := 0.0  # ... which is this steep (a tangent; 0: not climbing)
	var fails := 0  # times it's run out of PATIENCE
	var hit := INF  # m from its goal when it last had to go round
	var at := Vector3.INF  # where it was a tick ago (Swarm._d_slope_wall)
	var shut := false  # the straight way is too steep to charge
	var open := false  # there's a way it can go, at a walk at least ...
	var head := 0.0  # ... and its heading


static func h(th: PackedFloat32Array, x: float, z: float) -> float:
	var fx := clampf((x + 16000.0) / 31.25, 0.0, 1023.999)
	var fz := clampf((z + 16000.0) / 31.25, 0.0, 1023.999)
	var i := int(fx)
	var j := int(fz)
	var tx := fx - i
	var k := j * 1025 + i
	return lerpf(lerpf(th[k], th[k + 1], tx), lerpf(th[k + 1025], th[k + 1026], tx), fz - j)


## The most it may run at going straight on, `v` now: INF, or held by the ground under it and ahead. wary: it's on or by a
## steep slope already, so the face it's on counts too (run along, a cliff rises nowhere). lim: what it climbs at PUSH_V (a tangent; On.lim).
static func ahead(th: PackedFloat32Array, x: float, z: float, yaw: float, v: float, wary := false, lim := 0.0) -> float:
	var dx := -sin(yaw)
	var dz := -cos(yaw)
	var a := h(th, x - dx * 18.0, z - dz * 18.0)
	var b := h(th, x + dx * 18.0, z + dz * 18.0)
	var c := h(th, x + dx * 54.0, z + dz * 54.0)
	var g1 := (b - a) / BODY
	var g2 := (c - b) / BODY
	var g3 := 0.0
	if v > 25.0:  # (at a run: as far on as it takes to slow down)
		g3 = (h(th, x + dx * 108.0, z + dz * 108.0) - c) / 54.0
	if not wary and maxf(maxf(g1, g2), g3) < T_EASY and minf(minf(g1, g2), g3) > -T_DOWN:
		return INF
	var cap := _cap(th, x, z, dx, dz, g1, wary, lim)
	cap = minf(cap, _before(_cap(th, x + dx * 36.0, z + dz * 36.0, dx, dz, g2, wary, lim), 10.0))
	if g3 != 0.0:
		cap = minf(cap, _before(_cap(th, x + dx * 81.0, z + dz * 81.0, dx, dz, g3, wary, lim), 46.0))
	return cap


## The speed it may still have `m` metres before a place it may only cross at `cap`.
static func _before(cap: float, m: float) -> float:
	return sqrt(cap * cap + 2.0 * BRAKE * m) if cap < 100.0 else INF


## The most it may run at where the ground rises `g` (a tangent) along (dx, dz).
static func _cap(th: PackedFloat32Array, x: float, z: float, dx: float, dz: float, g: float, wary: bool, lim: float) -> float:
	var f := _steep(th, x, z, dx, dz, g) if g > T_EASY or wary and g > T_DROP else 0.0
	if f > T_WALK:
		return PUSH_V if f <= lim else 0.0
	if g > T_CHARGE:
		return WALK_V
	if g < T_EASY:
		if g > -T_DOWN:
			return INF
		return lerpf(56.0, CHARGE_END_V, clampf((rad_to_deg(atan(-g)) - DOWN_EASY) / (DOWN_MAX - DOWN_EASY), 0.0, 1.0))
	return lerpf(56.0, CHARGE_END_V, (rad_to_deg(atan(g)) - CHARGE_EASY) / (CHARGE_MAX - CHARGE_EASY))


## Which way is up at (x, z), as long as its tangent, over a few metres.
static func up(th: PackedFloat32Array, x: float, z: float) -> Vector2:
	return Vector2(h(th, x + 6.0, z) - h(th, x - 6.0, z), h(th, x, z + 6.0) - h(th, x, z - 6.0)) / 12.0


## The face's own steepness, whichever way it's crossed.
static func _steep(th: PackedFloat32Array, x: float, z: float, dx: float, dz: float, g: float) -> float:
	var l := (h(th, x - dz * 18.0, z + dx * 18.0) - h(th, x + dz * 18.0, z - dx * 18.0)) / BODY
	return sqrt(g * g + l * l)


## The way (dx, dz) from (x, z), `m` metres of it: 0 it can charge it, 1 walk it, 2 only by pushing (`lim`, as ahead()), 3 not at all.
static func way(th: PackedFloat32Array, x: float, z: float, dx: float, dz: float, m: float, lim := T_PUSH) -> int:
	var out := 0
	var a := h(th, x, z)
	var s := 0.0
	while s < m:
		var b := h(th, x + dx * (s + BODY), z + dz * (s + BODY))
		var g := (b - a) / BODY
		if g > T_DROP:
			var f := _steep(th, x + dx * (s + 18.0), z + dz * (s + 18.0), dx, dz, g)
			var k := 0
			if f > maxf(lim, T_PUSH):
				k = 3
			elif f > T_WALK:
				k = 2
			elif g > T_CHARGE:
				k = 1
			out = maxi(out, k)
			if out == 3:
				break
		a = b
		s += BODY
	return out


## Its way from here: `to` its goal, flat, `dist` m off; lean: the side it takes when either will do; climbs: PATIENCE counts. Sets o.turn (rad off the straight way, + left), o.side, o.shut.
static func seek(th: PackedFloat32Array, o: On, x: float, z: float, to: Vector2, dist: float, now: float, lean: float, climbs := true, unseen := false) -> void:
	if dist < o.best - NEARER or dist > o.best + 400.0:  # (nearer; or its goal is another one now)
		o.best = dist
		o.best_t = now
		o.fails = 0
	elif climbs and now - o.best_t > PATIENCE:
		o.push_t = now + PUSH_T
		o.fails += 1
		o.side = -o.side  # (and the other way round after it)
		o.best = dist
		o.best_t = now + PUSH_T
	var push := now < o.push_t
	o.lim = 0.0 if not push else (T_ANY if unseen and o.fails > 2 else T_PUSH)
	var d := to / maxf(dist, 0.1)
	var m := clampf(dist - BODY * 0.5, BODY, BODY * 3.0)
	var k0 := way(th, x, z, d.x, d.y, m, o.lim)
	o.shut = k0 > 0
	o.open = k0 < 2
	o.head = atan2(-d.x, -d.y)
	if k0 == 0 or push and k0 < 3:
		o.turn = 0.0
		if dist < o.hit - NEARER:
			o.side = 0.0  # (past what it went round; else it's a bay in it: the same way round again)
			o.hit = INF
		return
	if o.hit == INF:
		o.hit = dist
	var bk := 9
	var bt := 0.0
	for i in range(1, FAN.size()):
		for q in 2:
			var s := (o.side if o.side != 0.0 else lean) * (1.0 if q == 0 else -1.0)
			if q == 1 and o.side != 0.0:
				continue  # (the way round it's begun first; the other only if that's shut: below)
			var k := _turned(th, x, z, d, FAN[i] * s)
			if k < bk:
				bk = k
				bt = FAN[i] * s
		if bk == 0:
			break
	if bk > 0 and o.side != 0.0:
		for i in range(1, FAN.size()):
			var k := _turned(th, x, z, d, -FAN[i] * o.side)
			if k < bk:
				bk = k
				bt = -FAN[i] * o.side
			if bk == 0:
				break
	if k0 == 1 and (bk > 0 or absf(bt) > 1.3):
		o.turn = 0.0  # (no gentler way but back: it walks up)
		return
	o.turn = bt
	o.side = signf(bt)
	o.open = bk < 2
	o.head += bt


static func _turned(th: PackedFloat32Array, x: float, z: float, d: Vector2, a: float) -> int:
	var e := d.rotated(-a)  # (+ left, seen from over it: x right, z back)
	return way(th, x, z, e.x, e.y, BODY * 2.0)


## Is there a slope too steep to charge up between a Destroyer-class at `a` and `p`? (the charge warnings: none for one that can't come)
static func blocked(a: Vector3, p: Vector3) -> bool:
	if off or Terrain.interior != null:
		return false
	var th := Terrain.heights
	var v := Vector2(p.x - a.x, p.z - a.z)
	var d := v.length()
	if d < BODY * 0.5:
		return false
	var n := maxi(1, roundi(d / BODY))
	var st := v / n
	var was := h(th, a.x, a.z)
	for i in range(1, n + 1):
		var b := h(th, a.x + st.x * i, a.z + st.y * i)
		if (b - was) / maxf(d / n, BODY) > T_CHARGE:
			return true
		was = b
	return false
