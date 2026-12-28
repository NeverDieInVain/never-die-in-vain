extends RefCounted
## A HIVE's SPIRE, AS THE BETA GO ROUND IT (a player's report 2026-12-24, THE HIVE (COAST): "the beta walk through the hive"; the
## Developer on spires: "its a large structure and should function as such"). HiveSpireShape's outline at the height of a BETA's body,
## worked out once a map (HiveSpireShape.foot) into what the swarm already asks, nothing new per BETA:
##   field     a RoadRails field (Swarm._behave's one look-up, the C++ step's too): RING m round the spire's hull each cell's way is
##             along it, the shorter way to the goal's, and out of it closer in. So a herd parts before the rock and closes behind it
##   boxes     the drawn outline as turned boxes, the sturdy buildings' own test and push (Swarm._spire_push): the few that reach the
##             rock (a prey within RoadRails.NEAR, the press of a crowd, a charge) are put back out and slide along it
##   deep      the grid cells well inside: anything that got there (a leap, a mass's member let go in the rock) comes out at the face
##   round     a formation's mass on its way (Swarm.move_formation, its own march): along the hull, its own width off it
##   clear     a formation's member whose place at the start is in the rock: out to the face (every machine works out the same)
## The Hive's gates and burrows all stand well clear of it (the nearest, ASHFALL's, 225 m out of a spire 67 m wide). Host's business but
## for clear(): a guest draws the BETA where the host has them.

const RING := 64.0  # m round the hull the BETA start turning
const TURN_IN := 40.0  # m off the hull: closer than this, outward too
const TALL := 14.0  # m: the outline's furthest from a foot up to a Grappler-class's back
const EDGE := 48.0  # m: a box's longest face
const DEPTH := 60.0  # m: a box's depth into the rock at most
const TOL := 3.0  # m: how far a face may stray from the drawn outline
const DEEP := 20.0  # m in: too deep for the boxes' push
const MASS_CLEAR := 200.0  # m: a wide mass's middle keeps this far off the hull at most (its flanks may brush the rock)
const BACK := 0.8  # how steeply a mass comes back onto its line behind it
const TAIL := 450.0  # m: how much of a mass's rear waits to be past it (a few stragglers can make its "er" 2 km)
const D_REACH := 15.0  # m from a Destroyer-class's middle to the rock (the biggest body's: the boxes' cells reach that far out)
const N := 256

static var off := "--spire-beta=off" in OS.get_cmdline_user_args()  # (A/B: the BETA through it, as before)

var c := Vector2.ZERO
var r := PackedFloat32Array()  # the outline's distance from c, N ways round
var r_max := 0.0
var hull := PackedVector2Array()  # (counter-clockwise or not: _hn says which way is out)
var _hn := PackedVector2Array()  # each hull edge's way out
var field: Array = []  # [Rect2i cells, ax1, ax2, pull, on, roof], as RoadRails._f's
var cells := {}  # 32 m grid cell -> box ids
var boxes := PackedFloat32Array()  # 6 a box: centre x, z, cos, sin, hx, hz (Swarm._st_c's)
var whole := PackedByteArray()  # (none ever broken)
var deep: Array[Vector2i] = []


## sp: a HiveSpireShape.
func _init(sp) -> void:
	c = Vector2(sp.c.x, sp.c.z)
	r.resize(N)
	var foot_b := -1
	for b in sp.bands.size():  # (a round the ground's own height there: THE NAVAL HIVE's lowest two bands are bits under the floor)
		if sp.c.y + (b + 1) * sp.dy < _ground(sp) + 1.0:
			continue
		if foot_b < 0:
			foot_b = b
		if sp.c.y + b * sp.dy > _ground(sp) + TALL:
			break
		_add_band(sp, b)
	for k in N:
		r_max = maxf(r_max, r[k])
	var pts := PackedVector2Array()
	for k in N:
		pts.append(c + Vector2.from_angle(TAU * k / N) * r[k])
	hull = Geometry2D.convex_hull(pts)
	hull.remove_at(hull.size() - 1)  # (its first again)
	for i in hull.size():
		var e := hull[(i + 1) % hull.size()] - hull[i]
		var nn := Vector2(e.y, -e.x).normalized()
		_hn.append(nn if nn.dot(hull[i] - c) > 0.0 else -nn)
	_boxes(pts, D_REACH + 1.0)
	_field()
	for gz in range(floori((c.y - r_max) / 32.0), floori((c.y + r_max) / 32.0) + 1):
		for gx in range(floori((c.x - r_max) / 32.0), floori((c.x + r_max) / 32.0) + 1):
			if depth(gx * 32.0 + 16.0, gz * 32.0 + 16.0) > 8.0:
				deep.append(Vector2i(gx, gz))


static func _ground(sp) -> float:
	var h := 0.0
	for k in 16:
		var v: Vector2 = Vector2.from_angle(TAU * k / 16) * (sp.rway[mini(2, sp.rway.size() - 1)] + 30.0)
		h += Terrain.height(sp.c.x + v.x, sp.c.z + v.y) / 16.0
	return h


## One band's outline into r: the furthest out of them all, way by way round c.
func _add_band(sp, b: int) -> void:
	var pa: PackedFloat32Array = sp.bands[b]
	var o := Vector2(pa[0], pa[1])
	var was := Vector2.ZERO
	for k in sp.n + 1:
		var l: Vector2 = o + sp._dir[k % sp.n] * pa[2 + k % sp.n]
		var w: Vector3 = sp._world_dir(Vector3(l.x, 0.0, l.y))
		var q := Vector2(w.x, w.z)
		if k > 0:
			var a0 := was.angle()
			var da := angle_difference(a0, q.angle())
			var u0 := a0 / TAU * N
			var u1 := u0 + da / TAU * N
			for i in range(ceili(minf(u0, u1)), floori(maxf(u0, u1)) + 1):
				var d := Vector2.from_angle(TAU * i / N)
				var e := q - was
				var cr := d.cross(e)
				if absf(cr) > 1e-6:
					var j := posmod(i, N)
					r[j] = maxf(r[j], was.cross(e) / cr)
		was = q


## How far in the rock (x, z) is, along the line from its middle; under 0 outside.
func depth(x: float, z: float) -> float:
	var v := Vector2(x - c.x, z - c.y)
	var d := v.length()
	if d > r_max:
		return r_max - d - 1.0
	return at_way(v.angle()) - d


func at_way(ang: float) -> float:
	var u := fposmod(ang / TAU, 1.0) * N
	var k := int(u) % N
	return lerpf(r[k], r[(k + 1) % N], u - floorf(u))


## (x, z) put out at the face, `gap` m clear of it, if it's in the rock; else as it was.
func out_of(p: Vector2, gap: float) -> Vector2:
	if depth(p.x, p.y) < 0.0:
		return p
	var v := p - c
	return c + (v.normalized() if v.length() > 0.1 else Vector2.RIGHT) * (at_way(v.angle()) + gap)


## A formation's member at mid + off_, at the start: out of the rock.
func clear(mid: Vector3, off_: Vector3) -> Vector3:
	var p := Vector2(mid.x + off_.x, mid.z + off_.z)
	var q := out_of(p, 12.0 + fposmod(off_.x * 7.3 + off_.z * 3.1, 30.0))  # (not all on one line)
	return off_ + Vector3(q.x - p.x, 0.0, q.y - p.y)


## [m off the hull (under 0: in it), the way out].
func _hull_at(p: Vector2) -> Array:
	var best := -INF
	var bn := Vector2.RIGHT
	for i in hull.size():
		var s := (p - hull[i]).dot(_hn[i])
		if s > best:
			best = s
			bn = _hn[i]
	if best <= 0.0:
		return [best, bn]
	var bd := INF
	var q := p
	for i in hull.size():
		var g := Geometry2D.get_closest_point_to_segment(p, hull[i], hull[(i + 1) % hull.size()])
		var d := g.distance_squared_to(p)
		if d < bd:
			bd = d
			q = g
	bd = sqrt(bd)
	return [bd, (p - q) / bd if bd > 0.01 else bn]


func _field() -> void:
	var cs := RoadRails.CELL
	var x0 := floori((c.x - r_max - RING) / cs)
	var z0 := floori((c.y - r_max - RING) / cs)
	var nx := ceili((c.x + r_max + RING) / cs) - x0 + 1
	var nz := ceili((c.y + r_max + RING) / cs) - z0 + 1
	var ax1 := PackedVector2Array()
	var ax2 := PackedVector2Array()
	var pull := PackedVector2Array()
	var on := PackedByteArray()
	ax1.resize(nx * nz)
	ax2.resize(nx * nz)
	pull.resize(nx * nz)
	on.resize(nx * nz)
	for gz in nz:
		for gx in nx:
			var h := _hull_at(Vector2((gx + x0 + 0.5) * cs, (gz + z0 + 0.5) * cs))
			var d: float = h[0]
			if d > RING:
				continue  # (straight on)
			var k := gz * nx + gx
			var nn: Vector2 = h[1]
			on[k] = 1
			# (square to the way from the middle, not along the face: whichever way it starts, it's the shorter one all the way round.
			# Along the face, those opposite their prey turned back at the middle of a flat one for good: ASHFALL, 2026-12-24)
			ax1[k] = (Vector2((gx + x0 + 0.5) * cs, (gz + z0 + 0.5) * cs) - c).normalized().orthogonal()
			pull[k] = nn * (clampf((TURN_IN - d) / TURN_IN, 0.0, 1.0) if d > 0.0 else 1.5)
	field = [Rect2i(x0, z0, nx, nz), ax1, ax2, pull, on, 1.0e9]


## The outline's faces (straightened to TOL, EDGE m at most) as boxes, each no deeper than the rock is behind it.
func _boxes(pts: PackedVector2Array, grow: float) -> void:
	var keep := PackedInt32Array()
	var i0 := 0
	while i0 < N:
		var i1 := i0 + 1
		while i1 < N and _straight(pts, i0, i1 + 1):
			i1 += 1
		keep.append(i0)
		i0 = i1
	for q in keep.size():
		var a := pts[keep[q]]
		var b := pts[keep[(q + 1) % keep.size()]]
		var parts := maxi(1, ceili(a.distance_to(b) / EDGE))
		for i in parts:
			_box(a.lerp(b, float(i) / parts), a.lerp(b, float(i + 1) / parts), grow)


func _straight(pts: PackedVector2Array, i0: int, i1: int) -> bool:
	var a := pts[i0]
	var b := pts[i1 % N]
	for i in range(i0 + 1, i1):
		if Geometry2D.get_closest_point_to_segment(pts[i % N], a, b).distance_to(pts[i % N]) > TOL:
			return false
	return true


func _box(a: Vector2, b: Vector2, grow: float) -> void:
	var ln := a.distance_to(b)
	if ln < 0.5:
		return
	var e := (b - a) / ln
	var nn := Vector2(e.y, -e.x)
	if nn.dot((a + b) * 0.5 - c) < 0.0:
		nn = -nn
	var deep_ := DEPTH
	for u: float in [0.02, 0.25, 0.5, 0.75, 0.98]:
		var p := a.lerp(b, u)
		var d := 4.0
		while d < deep_ and depth(p.x - nn.x * d, p.y - nn.y * d) > 0.0:
			d += 4.0
		deep_ = minf(deep_, d)
	var hz := deep_ * 0.5
	var m := (a + b) * 0.5 - nn * hz
	var id := whole.size()
	whole.append(0)
	# (Swarm._st_hits_gd's turn: the box's own z is (sin, cos), here the way out)
	boxes.append_array([m.x, m.y, nn.y, nn.x, ln * 0.5, hz])
	var hx := absf(nn.y) * ln * 0.5 + absf(nn.x) * hz + grow
	var hy := absf(nn.x) * ln * 0.5 + absf(nn.y) * hz + grow
	for gz in range(floori((m.y - hy) / 32.0), floori((m.y + hy) / 32.0) + 1):
		for gx in range(floori((m.x - hx) / 32.0), floori((m.x + hx) / 32.0) + 1):
			var k := Vector2i(gx, gz)
			if not cells.has(k):
				cells[k] = []
			(cells[k] as Array).append(id)


## Where a formation `b` sent to `goal` comes to stand: there, or for a place in the rock or closer to it than its mass comes (round), the
## nearest its middle can get, on its own side for one in the rock. Whoever walks a mass to a place asks for this first (StoryGroups.
## _advance_groups, the old builder's director): else it never "arrives", and a herd's route ended at the spire (audit 2026-12-25).
func stand(b: Dictionary, goal: Vector3) -> Vector3:
	var gap := minf(float(b["er"]), MASS_CLEAR) + 2.0
	var g := Vector2(goal.x, goal.z)
	if g.distance_squared_to(c) < (r_max + gap) * (r_max + gap):
		var h := _hull_at(g)
		var d: float = h[0]
		if d <= 0.0:
			var at := Vector2((b["pos"] as Vector3).x, (b["pos"] as Vector3).z)
			var v := at - g
			v = v.normalized() if v.length() > 1.0 else (h[1] as Vector2)
			var lo := 0.0
			var hi := r_max * 2.0 + gap
			for _k in 16:
				var m := (lo + hi) * 0.5
				if float(_hull_at(g + v * m)[0]) < gap:
					lo = m
				else:
					hi = m
			g += v * hi
		elif d < gap:
			g += (h[1] as Vector2) * (gap - d)
	b["spire_g"] = g
	return Vector3(g.x, goal.y, g.y)


## Is `b`, stepping `st` from `at`, on its way to a place (stand) with the rock still in between?
func _behind(b: Dictionary, at: Vector2, st: Vector2, ln: float) -> bool:
	if not b.has("spire_g"):
		return false
	var g: Vector2 = b["spire_g"]
	if st.dot((g - at).normalized()) < 0.999 * ln:
		return false  # (off somewhere else since)
	for i in hull.size():
		if Geometry2D.segment_intersects_segment(at, g, hull[i], hull[(i + 1) % hull.size()]) != null:
			return true
	return false


## Where a formation `b` stepping to `to` goes: there, or along the hull with its own width clear (MASS_CLEAR at most), the side nearer
## its way. Put down somewhere (a long step), or on its way out: as asked. One sent to a place beside the rock stops at the nearest it
## can come (its members in reach of a pilot break off and go on as themselves). One that only ever goes one way (a march, a scene's
## roll) is brought back onto its line behind the spire, so it still meets what it was sent at.
func round(b: Dictionary, to: Vector3) -> Vector3:
	var clear_m := minf(float(b["er"]), MASS_CLEAR)
	var p := Vector2(to.x, to.z)
	var far := p.distance_squared_to(c) > (r_max + clear_m) * (r_max + clear_m)
	if far and not b.has("spire_l"):
		return to
	var at := Vector2((b["pos"] as Vector3).x, (b["pos"] as Vector3).z)
	var st := p - at
	var ln := st.length()
	if ln < 1e-5:
		return to
	if ln > 60.0:
		b.erase("spire_l")
		return to
	if far:
		return _back(b, at, st, ln, to, clear_m)
	var h := _hull_at(p)
	var d: float = h[0]
	var nn: Vector2 = h[1]
	if d >= clear_m or st.dot(nn) >= 0.0:
		return _back(b, at, st, ln, to, clear_m) if b.has("spire_l") else to
	var t := Vector2(-nn.y, nn.x)
	var vt := st.dot(t)
	if not b.has("spire_l"):
		b["spire_l"] = [at, st / ln, 1.0 if vt >= 0.0 else -1.0]
	var s: float = b["spire_l"][2]
	var rd := (at - c).normalized()
	var held := vt * s < -0.02 * ln  # (its goal's this side: no further than the nearest place to it)
	if not held and st.dot(rd) < -0.985 * ln and absf(((b["spire_l"][0] as Vector2) - c).angle_to(rd)) > PI / 4.0:
		held = true  # (sent into the middle of it, "the monument" on a map: it stops there, not round and round)
	if held and _behind(b, at, st, ln):
		held = false  # (its place is behind the rock: on round; along a flat face it stopped, or turned back)
	var go := t * (vt if held else s * ln) + nn * minf((clear_m - d) * 0.1, ln * 0.5)
	return Vector3(at.x + go.x, to.y, at.y + go.y)


## Past the rock: back towards the line it came on, if it's still going that very way (one going for a place turns to it by itself).
func _back(b: Dictionary, at: Vector2, st: Vector2, ln: float, to: Vector3, clear_m: float) -> Vector3:
	var l: Array = b["spire_l"]
	var way: Vector2 = l[1]
	var lat := at - (l[0] as Vector2)
	lat -= way * lat.dot(way)
	var m := lat.length()
	if m < 3.0 or st.dot(way) < 0.9995 * ln:
		if not _behind(b, at, st, ln):  # (else the same way round still)
			b.erase("spire_l")
		return to
	var go := (way - lat / m * BACK).normalized() * ln
	var e := minf(float(b["er"]), TAIL)
	for tail: float in [0.0, e * 0.5, e]:  # (its middle, and the rear of it: a column's still beside the rock when its middle's past)
		var h := _hull_at(at + go - way * tail)
		if float(h[0]) < clear_m and go.dot(h[1]) < 0.0:
			return to  # (not past it yet)
	return Vector3(at.x + go.x, to.y, at.y + go.y)
