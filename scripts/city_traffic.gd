class_name CityTraffic
extends Node3D
## THE CITY'S TRAFFIC (the Developer 2026-11-19: "first I want you to build something that just allows the cars to drive around
## the city, and then allow for a grounded pilot on foot to get in one (it would use an f4 type perspective whilst driving)").
##
## THE LANES: every street of THE CITY PLANNER's plan (CityPlan.edges, the city's own: not a gate's map road) is two lanes, one
## each way, kept to the LEFT (Japan): a quarter of its carriageway off the centre line, from junction edge to junction edge
## (CNode.cut). At a junction a car takes another street at random (back the way it came only at a dead end), through a smooth
## curve from its lane's end to the next lane's start. One car in a junction at a time (the rest wait at its edge; after
## JAM_S s a waiting car goes anyway, so nothing locks up for good).
## THE CARS: the parked cars' bought models and repaint (CityBuild.CARS, _car_mat) and two city buses (BUSES, their own
## livery), one MultiMesh per model, moved every frame. Each keeps its distance from the one ahead, slows into its turns and
## stops for a pilot on foot standing in its lane (that's how you stop one to get in).
## DRIVING ONE (the player on foot, I within ENTER_R m of a car going under ENTER_V m/s): the pilot gets in (PilotMech.car,
## still "foot" to everything else: no shelter from the BETA) and drives it: W / S throttle and brake (reverse once stopped),
## A / D steer, Space the handbrake. The camera as F4's high chase, scaled to a car (camera()). I again, stopped, gets out on the
## driver's side (the right: a Japanese car); the car's left where it stopped (parked: the traffic drives past it, through it
## for now: no collision between traffic and a parked car). The driven car is stopped by the walls (Props.collide: the sturdy
## buildings, the solids) and the houses (Props.house_push), and bumps off the traffic.
## Host-only for now (the CITY LAB trial): nothing of it goes over the net.
## Log: TRAFFIC lines (--trafficlog: every car's state every 5 s).

const LANE_SAMPLE := 4.0  # m between a lane's points
const SPACING := 90.0  # m of lane per car spawned
const CAR_MAX := 400
const BUS_SHARE := 0.07
const BUSES := ["006", "007"]
const BUS_PATH := "res://assets/vehicles/civil_buses/transport_bus_%s.glb"
const BUS_LEN := 10.5  # m (a real city bus; the pack's are made small)
const CAR_LEN := 4.2
const CAR_W := 1.7
const BUS_W := 2.5
const GAP_MIN := 2.5  # m kept bumper to bumper when stopped
const ACCEL := 2.4  # m/s2 (a bus: 1.4)
const BRAKE := 6.0
const TURN_V := 5.5  # m/s round a junction
const JAM_S := 4.0
const LOOK_AHEAD := 30.0  # m: blockers (the pilot, the driven car) looked for this far ahead in a lane
const BLOCK_SIDE := 2.4  # m off the lane's line a blocker still stands in it
const ENTER_R := 4.5  # m from a car's middle line to get in
const ENTER_V := 2.5  # m/s: slower than this
## Driving (the player's): a light arcade car.
const DRIVE_TOP := 33.0  # m/s (~120 km/h; a bus 22)
const DRIVE_REV := 7.0
const DRIVE_ACC := 5.0  # m/s2 (a bus 2.6)
const DRIVE_BRAKE := 10.0
const DRIVE_COAST := 1.2
const STEER_MAX := 0.62  # rad at a crawl, less as it speeds up
const EXIT_V := 1.5  # m/s: slower than this to get out
const CAM_CAR := Vector3(0, 6.5, 13.0)  # (the F4 high chase, in the car's frame: +z behind)
const CAM_BUS := Vector3(0, 9.0, 21.0)
const CAM_AIM := Vector3(0, 1.0, -9.0)

static var all: Array = []  # every city's traffic on this map

class Lane:
	var pts := PackedVector2Array()
	var cum := PackedFloat32Array()
	var length := 0.0
	var from_n := -1
	var to_n := -1
	var edge := -1
	var vmax := 12.0
	var next: Array[int] = []  # lanes leaving to_n (not this street back, unless it's a dead end)
	var hs := PackedFloat32Array()  # the road's height at each point (once the city's ground is graded: _lane_h)

class Car:
	var id := 0
	var model := 0
	var bus := false
	var len := CAR_LEN
	var wid := CAR_W
	var lane := -1
	var s := 0.0
	var v := 0.0
	var vmax := 12.0
	var next := -1  # the lane after this one's end
	var turning := false
	var t_s := 0.0  # m along the turn
	var t_len := 0.0
	var t_p0 := Vector2.ZERO
	var t_p1 := Vector2.ZERO
	var t_d0 := Vector2.ZERO
	var t_d1 := Vector2.ZERO
	var node := -1  # the junction it's in (or waiting at)
	var wait := 0.0
	var pos := Vector3.ZERO
	var yaw := 0.0  # (PilotMech's: forward is (-sin, 0, -cos))
	var pitch := 0.0
	var col := Color.WHITE
	var driven := false  # the player's at the wheel
	var parked := false  # left where the player got out
	var vel := Vector3.ZERO
	var steer := 0.0
	var slot := 0  # its instance in its model's MultiMesh
	var dirty := true  # (moved since it was last written there)

var lanes: Array[Lane] = []
var cars: Array[Car] = []
var _mms: Array[MultiMesh] = []  # per model (CityBuild.CARS, then BUSES)
var _bufs: Array[PackedFloat32Array] = []  # per model: its instances' transforms and colours (16 floats each), written whole
var _rows: Array = []  # per lane: its cars this tick, nose last (reused)
var _used: Array[int] = []  # the lanes with cars in _rows
var _frame := 0
var _local: Array[Transform3D] = []  # per model: its mesh within its scene, scaled
var _busy := {}  # node -> the car in that junction
var _rng := RandomNumberGenerator.new()
var _log_t := 0.0
var _log := "--trafficlog" in OS.get_cmdline_user_args()
var _cam_yaw := INF
var _touch := {}  # (the cars the driven one was touching last step)


## One city's traffic: its lanes from the plan and its cars on them, under p (the city's node: world coordinates).
static func make(p: Node3D, cp: CityPlan) -> CityTraffic:
	if "--notraffic" in OS.get_cmdline_user_args():
		return null
	var t := CityTraffic.new()
	t.name = "CityTraffic"
	t._rng.seed = cp.seed * 31 + 7
	t._lanes(cp)
	if t.lanes.is_empty():
		t.free()
		return null
	var draw_end := float(Terrain.zone_data.get("traffic_draw_margin", 0.0))
	if draw_end > 0.0:
		var radius := 0.0
		for junction in cp.nodes:
			radius = maxf(radius, cp.centre.distance_to(junction.p))
		draw_end += radius
	t._models(draw_end)
	t._spawn()
	p.add_child(t)
	all.append(t)
	LogBatch.out("TRAFFIC %s: %d lanes (%.1f km), %d cars, %d buses" % [cp.id, t.lanes.size(), t._lane_m() / 1000.0, t.cars.size() - t._buses(), t._buses()])
	return t


func _exit_tree() -> void:
	all.erase(self)


func _lane_m() -> float:
	var m := 0.0
	for ln in lanes:
		m += ln.length
	return m


func _buses() -> int:
	var n := 0
	for c in cars:
		n += 1 if c.bus else 0
	return n


# --- the lanes ---

func _lanes(cp: CityPlan) -> void:
	var of := {}  # edge * 2 + (0: a -> b, 1: b -> a) -> lane
	for ei in cp.edges.size():
		var e: CityPlan.CEdge = cp.edges[ei]
		if e.ext_key != "" or e.a == e.b or e.pts.size() < 2:
			continue
		var cut_a := _cut(cp, e.a, ei)
		var cut_b := _cut(cp, e.b, ei)
		var cl := PackedFloat32Array([0.0])
		for i in range(1, e.pts.size()):
			cl.append(cl[i - 1] + e.pts[i].distance_to(e.pts[i - 1]))
		var tot: float = cl[cl.size() - 1]
		if tot - cut_a - cut_b < 2.0:
			cut_a = maxf(tot * 0.5 - 1.0, 0.0)
			cut_b = cut_a
		var off := e.kind.w * 0.25
		for d in 2:
			var ln := Lane.new()
			ln.edge = ei
			ln.from_n = e.a if d == 0 else e.b
			ln.to_n = e.b if d == 0 else e.a
			ln.vmax = 13.9 if e.kind.w >= 9.0 else (11.1 if e.kind.w >= 6.5 else 8.3)  # (50 / 40 / 30 km/h)
			var s0 := cut_a if d == 0 else cut_b
			var s1 := tot - (cut_b if d == 0 else cut_a)
			var n := maxi(int(ceil((s1 - s0) / LANE_SAMPLE)), 1)
			for k in n + 1:
				var u := s0 + (s1 - s0) * float(k) / float(n)
				var su := u if d == 0 else tot - u
				var at := _along(e.pts, cl, su)
				var dir: Vector2 = at[1] if d == 0 else -(at[1] as Vector2)
				ln.pts.append((at[0] as Vector2) + Vector2(dir.y, -dir.x) * off)  # (the left of the way it's going)
			ln.cum.append(0.0)
			for k in range(1, ln.pts.size()):
				ln.cum.append(ln.cum[k - 1] + ln.pts[k].distance_to(ln.pts[k - 1]))
			ln.length = ln.cum[ln.cum.size() - 1]
			of[ei * 2 + d] = lanes.size()
			lanes.append(ln)
	for ln in lanes:
		var nd: CityPlan.CNode = cp.nodes[ln.to_n]
		for ei in nd.edges:
			if ei == ln.edge:
				continue
			var e: CityPlan.CEdge = cp.edges[ei]
			var k := ei * 2 + (0 if e.a == ln.to_n else 1)
			if of.has(k):
				ln.next.append(of[k])
		if ln.next.is_empty():  # (a dead end: back the way it came)
			var back := ln.edge * 2 + (1 if cp.edges[ln.edge].a == ln.from_n else 0)
			if of.has(back):
				ln.next.append(of[back])


static func _cut(cp: CityPlan, ni: int, ei: int) -> float:
	var nd: CityPlan.CNode = cp.nodes[ni]
	var k := nd.edges.find(ei)
	return nd.cut[k] if k >= 0 and k < nd.cut.size() else 0.0


## [point, direction] s m along a polyline (cl: its cumulative lengths).
static func _along(pts: PackedVector2Array, cl: PackedFloat32Array, s: float) -> Array:
	var n := pts.size()
	s = clampf(s, 0.0, cl[n - 1])
	var i := cl.bsearch(s, false) - 1
	i = clampi(i, 0, n - 2)
	var seg := cl[i + 1] - cl[i]
	var u := (s - cl[i]) / seg if seg > 0.0001 else 0.0
	var d := (pts[i + 1] - pts[i]).normalized()
	return [pts[i].lerp(pts[i + 1], u), d if d != Vector2.ZERO else Vector2.UP]


func _lane_at(ln: Lane, s: float) -> Array:
	return _along(ln.pts, ln.cum, s)


## The road's height s m along a lane (its points' heights, worked out once).
func _lane_h(ln: Lane, s: float) -> float:
	if ln.hs.is_empty():
		if CityGrade.top(ln.pts[0].x, ln.pts[0].y) == -INF:
			return _h(_lane_at(ln, s)[0])  # (the grading not in yet)
		for q in ln.pts:
			ln.hs.append(_h(q))
	var n := ln.pts.size()
	s = clampf(s, 0.0, ln.length)
	var i := clampi(ln.cum.bsearch(s, false) - 1, 0, n - 2)
	var seg := ln.cum[i + 1] - ln.cum[i]
	return lerpf(ln.hs[i], ln.hs[i + 1], (s - ln.cum[i]) / seg if seg > 0.0001 else 0.0)


# --- the models ---

func _models(draw_end: float) -> void:
	for i in CityBuild.CARS.size() + BUSES.size():
		var bus := i >= CityBuild.CARS.size()
		var path: String = BUS_PATH % BUSES[i - CityBuild.CARS.size()] if bus else CityBuild.CAR_PATH % CityBuild.CARS[i]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		var local := Transform3D.IDENTITY
		var sc := load(path) as PackedScene
		var inst: Node = sc.instantiate() if sc != null else null
		var mis: Array = inst.find_children("*", "MeshInstance3D", true, false) if inst != null else []
		if not mis.is_empty():
			var mi := mis[0] as MeshInstance3D
			mm.mesh = mi.mesh
			local = CityBuild._chain(mi, inst)
			var k := CityBuild.CAR_SCALE
			if bus:
				var ab := local * mi.mesh.get_aabb()
				k = BUS_LEN / maxf(maxf(ab.size.x, ab.size.z), 0.1)
			local = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * k), Vector3.ZERO) * local
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "Traffic_" + path.get_file().get_basename()
			# _place_all extrapolates to render time. Engine interpolation would apply a second time.
			mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			mmi.multimesh = mm
			if draw_end > 0.0:
				mmi.visibility_range_end = draw_end
				mmi.visibility_range_end_margin = 150.0
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			var mat := CityBuild._car_mat(mi.mesh)
			if mat != null:
				mat.set_shader_parameter("city_bus", bus)
				mmi.material_override = mat
			add_child(mmi)
		if inst != null:
			inst.free()
		_mms.append(mm)
		_local.append(local)


# --- the cars ---

func _spawn() -> void:
	var spacing := maxf(SPACING, float(Terrain.zone_data.get("traffic_spacing_m", SPACING)))
	var n := clampi(int(_lane_m() / spacing), 4, CAR_MAX)
	var nb := maxi(int(n * BUS_SHARE), 2)
	var taken := {}  # lane -> [s, ...]
	var tries := 0
	while cars.size() < n and tries < n * 20:
		tries += 1
		var li := _rng.randi() % lanes.size()
		var ln := lanes[li]
		if ln.length < 16.0:
			continue
		var bus := cars.size() < nb
		var s := _rng.randf_range(6.0, ln.length - 6.0)
		var ok := true
		for o in taken.get(li, []):
			ok = ok and absf(float(o) - s) > (BUS_LEN + 4.0)
		if not ok:
			continue
		if not taken.has(li):
			taken[li] = []
		(taken[li] as Array).append(s)
		var c := Car.new()
		c.id = cars.size()
		c.bus = bus
		c.model = CityBuild.CARS.size() + (_rng.randi() % BUSES.size()) if bus else _rng.randi() % CityBuild.CARS.size()
		c.len = BUS_LEN if bus else CAR_LEN
		c.wid = BUS_W if bus else CAR_W
		c.lane = li
		c.s = s
		c.vmax = ln.vmax * (0.8 if bus else _rng.randf_range(0.85, 1.1))
		c.v = c.vmax * 0.5
		c.col = CityBuild._car_paint(_rng.randi() % 1000) if not bus else Color.WHITE
		c.next = _pick_next(ln)
		cars.append(c)
	var per: Array = []
	per.resize(_mms.size())
	per.fill(0)
	for c in cars:
		c.slot = per[c.model]
		per[c.model] = int(per[c.model]) + 1
	var r := Rect2(lanes[0].pts[0], Vector2.ZERO)
	for ln in lanes:
		for q in ln.pts:
			r = r.expand(q)
	r = r.grow(60.0)
	var lo := INF
	var hi := -INF
	for k in range(0, lanes.size(), 7):
		var h := _h(lanes[k].pts[0])
		lo = minf(lo, h)
		hi = maxf(hi, h)
	for i in _mms.size():
		_mms[i].instance_count = per[i]
		# (the whole city's box: the cars move every frame, a box worked out from them would be stale or a cost)
		_mms[i].custom_aabb = AABB(Vector3(r.position.x, lo - 80.0, r.position.y), Vector3(r.size.x, hi - lo + 200.0, r.size.y))
		var buf := PackedFloat32Array()
		buf.resize(int(per[i]) * 16)
		_bufs.append(buf)
	_rows.resize(lanes.size())
	for i in lanes.size():
		_rows[i] = []
	_place_all()


func _pick_next(ln: Lane) -> int:
	if ln.next.is_empty():
		return -1
	return ln.next[_rng.randi() % ln.next.size()]


var _us := 0  # (--trafficlog: the last 5 s's cost, usec)
var _us_n := 0


var _odd := false
var _tick_ms := 0  # (when the traffic last thought: drawn on from there, _place_all)


func _physics_process(dt: float) -> void:
	if dt <= 0.0:
		return
	_odd = not _odd
	if _odd:
		return  # (the traffic thinks 30 times a second, two physics steps at a time: plenty for cars, half the cost)
	dt *= 2.0
	_tick_ms = Time.get_ticks_msec()
	var t0 := Time.get_ticks_usec()
	for li in _used:
		(_rows[li] as Array).clear()
	_used.clear()
	for c in cars:
		if c.driven or c.parked or c.turning:
			continue
		var row: Array = _rows[c.lane]
		if row.is_empty():
			_used.append(c.lane)
		row.append(c)
	for li in _used:
		var row: Array = _rows[li]
		if row.size() > 1:
			row.sort_custom(func(a: Car, b: Car) -> bool: return a.s < b.s)
	var blockers := _blockers()
	for li in _used:
		var row: Array = _rows[li]
		for i in row.size():
			_drive_lane(row[i], row[i + 1] if i + 1 < row.size() else null, blockers, dt)
	for c in cars:
		if c.turning and not c.driven:
			_drive_turn(c, blockers, dt)
	_us += Time.get_ticks_usec() - t0
	_us_n += 1
	if _log:
		_log_t -= dt
		if _log_t <= 0.0:
			_log_t = 5.0
			var moving := 0
			var waiting := 0
			for c in cars:
				moving += 1 if c.v > 0.5 else 0
				waiting += 1 if c.wait > 0.0 else 0
			LogBatch.out("TRAFFIC %d cars: %d moving, %d waiting at a junction, %d junctions taken; %.2f ms a tick, %.2f ms a frame placing them" % [cars.size(), moving, waiting, _busy.size(), _us / 1000.0 / maxf(_us_n, 1), _place_us / 1000.0 / maxf(_place_n, 1)])
			_us = 0
			_us_n = 0
			_place_us = 0
			_place_n = 0


var _place_us := 0
var _place_n := 0


func _process(_dt: float) -> void:
	var t0 := Time.get_ticks_usec()
	_place_all()
	_place_us += Time.get_ticks_usec() - t0
	_place_n += 1


## The pilot on foot and the driven car: what the traffic stops for. [xz, radius]
func _blockers() -> Array:
	var out: Array = []
	var p = Game.player
	if p != null and p.alive and p.phase == "foot":
		var dc: Car = p.car
		if dc != null:
			out.append([Vector2(dc.pos.x, dc.pos.z), dc.wid * 0.5 + 0.5, dc])
		else:
			out.append([Vector2(p.pos.x, p.pos.z), 0.6, null])
	return out


## How far ahead in its lane (or its turn) the nearest blocker stands: INF if none.
func _blocked(c: Car, at: Vector2, dir: Vector2, blockers: Array) -> float:
	var best := INF
	for b in blockers:
		if b[2] == c:
			continue
		var r: Vector2 = (b[0] as Vector2) - at
		var ahead := r.dot(dir)
		if ahead < c.len * 0.25 or ahead > LOOK_AHEAD:  # (in front of its nose: not one beside it or behind it)
			continue
		if absf(r.cross(dir)) < BLOCK_SIDE + float(b[1]):
			best = minf(best, ahead - c.len * 0.5 - float(b[1]))
	return best


## A blocker (_blockers) within reach of c at all (its last place): only then is its lane looked down for one.
func _near_blocker(c: Car, blockers: Array) -> bool:
	for b in blockers:
		if b[2] != c and Vector2(c.pos.x, c.pos.z).distance_squared_to(b[0]) < (LOOK_AHEAD + 15.0) * (LOOK_AHEAD + 15.0):
			return true
	return false


func _drive_lane(c: Car, ahead: Car, blockers: Array, dt: float) -> void:
	var ln := lanes[c.lane]
	var gap := INF
	if ahead != null:
		gap = ahead.s - c.s - (ahead.len + c.len) * 0.5
	else:
		var left := ln.length - c.s
		if c.next >= 0 and left < 40.0:
			for o in _rows[c.next]:  # (the last one into the next street: its tail)
				gap = minf(gap, left + 12.0 + (o as Car).s - ((o as Car).len + c.len) * 0.5)
				break
	if _near_blocker(c, blockers):
		var here := _lane_at(ln, c.s)
		gap = minf(gap, _blocked(c, here[0], here[1], blockers))
	var to_end := ln.length - c.s
	var v_end := sqrt(TURN_V * TURN_V + 2.0 * BRAKE * 0.6 * maxf(to_end, 0.0))
	var want := minf(c.vmax, v_end)
	var free_jn: bool = c.next < 0 or not _busy.has(ln.to_n) or _busy[ln.to_n] == c
	if not free_jn and c.wait < JAM_S:
		want = minf(want, sqrt(2.0 * BRAKE * 0.6 * maxf(to_end - 1.0, 0.0)))  # (stop at the junction's edge)
	if gap < INF:
		want = minf(want, sqrt(2.0 * BRAKE * 0.6 * maxf(gap - GAP_MIN, 0.0)))
	_speed(c, want, dt)
	c.s += c.v * dt
	if to_end < 1.5 and not free_jn:
		c.wait += dt
	if c.s >= ln.length:
		if c.next < 0:
			c.s = ln.length
			c.v = 0.0
			return
		if free_jn or c.wait >= JAM_S:
			_start_turn(c)
		else:
			c.s = ln.length
			c.v = 0.0


func _speed(c: Car, want: float, dt: float) -> void:
	var acc := ACCEL * (0.6 if c.bus else 1.0)
	c.v = move_toward(c.v, want, (acc if want > c.v else BRAKE) * dt)
	c.v = maxf(c.v, 0.0)


func _start_turn(c: Car) -> void:
	var ln := lanes[c.lane]
	var nx := lanes[c.next]
	c.turning = true
	c.wait = 0.0
	c.node = ln.to_n
	_busy[c.node] = c
	var a := _lane_at(ln, ln.length)
	var b := _lane_at(nx, 0.0)
	c.t_p0 = a[0]
	c.t_d0 = a[1]
	c.t_p1 = b[0]
	c.t_d1 = b[1]
	c.t_s = c.s - ln.length
	var l := c.t_p0.distance_to(c.t_p1)
	c.t_len = 0.0
	var prev := c.t_p0
	for k in range(1, 9):
		var q := _herm(c, float(k) / 8.0)
		c.t_len += q.distance_to(prev)
		prev = q
	c.t_len = maxf(c.t_len, 0.1 if l < 0.2 else l)


func _herm(c: Car, u: float) -> Vector2:
	var l := c.t_p0.distance_to(c.t_p1)
	var u2 := u * u
	var u3 := u2 * u
	return c.t_p0 * (2 * u3 - 3 * u2 + 1) + c.t_d0 * l * (u3 - 2 * u2 + u) + c.t_p1 * (-2 * u3 + 3 * u2) + c.t_d1 * l * (u3 - u2)


func _drive_turn(c: Car, blockers: Array, dt: float) -> void:
	var gap := INF
	if _near_blocker(c, blockers):
		var u := clampf(c.t_s / c.t_len, 0.0, 1.0)
		var at := _herm(c, u)
		var dir := (_herm(c, minf(u + 0.05, 1.0)) - _herm(c, maxf(u - 0.05, 0.0))).normalized()
		gap = _blocked(c, at, dir if dir != Vector2.ZERO else c.t_d0, blockers)
	for o in _rows[c.next]:  # (the tail of the street it's turning into)
		gap = minf(gap, (c.t_len - c.t_s) + (o as Car).s - ((o as Car).len + c.len) * 0.5)
		break
	var want := TURN_V
	if gap < INF:
		want = minf(want, sqrt(2.0 * BRAKE * 0.6 * maxf(gap - GAP_MIN, 0.0)))
	_speed(c, want, dt)
	c.t_s += c.v * dt
	if c.t_s >= c.t_len:
		if _busy.get(c.node) == c:
			_busy.erase(c.node)
		c.turning = false
		c.lane = c.next
		c.s = c.t_s - c.t_len
		c.next = _pick_next(lanes[c.lane])
		c.node = -1


static func _h(q: Vector2) -> float:
	return maxf(Terrain.height(q.x, q.y), CityGrade.top(q.x, q.y))


## Every car into its model's buffer (one write per model a frame): a stopped one only when it's moved, one past MID m from
## the camera every other frame, past FAR m every fourth.
const MID := 150.0
const FAR := 500.0


func _place_all() -> void:
	_frame += 1
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var eye := (cam.global_position + Game.origin) if cam != null else Vector3.INF
	var touched: Array = []
	touched.resize(_mms.size())
	touched.fill(false)
	var ahead := clampf((Time.get_ticks_msec() - _tick_ms) / 1000.0, 0.0, 0.05)  # (s since it last thought: each drawn that far on)
	for c in cars:
		var moving := c.driven or (not c.parked and (c.v > 0.01 or c.turning))
		if not moving and not c.dirty:
			continue
		if moving and not c.driven and eye != Vector3.INF:
			var d2 := Vector2(c.pos.x - eye.x, c.pos.z - eye.z).length_squared()
			if d2 > MID * MID and (c.id + _frame) % (4 if d2 > FAR * FAR else 2) != 0:
				continue
		c.dirty = moving
		if not c.driven and not c.parked:
			var at: Vector2
			var dir: Vector2
			var y: float
			if c.turning:
				var u := clampf((c.t_s + c.v * ahead) / c.t_len, 0.0, 1.0)
				at = _herm(c, u)
				dir = (_herm(c, minf(u + 0.05, 1.0)) - _herm(c, maxf(u - 0.05, 0.0))).normalized()
				if dir == Vector2.ZERO:
					dir = c.t_d1
				var l0 := lanes[c.lane]
				y = lerpf(_lane_h(l0, l0.length), _lane_h(lanes[c.next], 0.0), u)
				c.pitch = lerpf(c.pitch, 0.0, 0.1)
			else:
				var ln := lanes[c.lane]
				var s := minf(c.s + c.v * ahead, ln.length)
				var a := _lane_at(ln, s)
				at = a[0]
				dir = a[1]
				y = _lane_h(ln, s)
				c.pitch = atan2(_lane_h(ln, s + c.len * 0.4) - _lane_h(ln, s - c.len * 0.4), c.len * 0.8)
			c.yaw = atan2(-dir.x, -dir.y)
			c.pos = Vector3(at.x, y, at.y)
			c.vel = Vector3(dir.x, 0, dir.y) * c.v
		var bs := Basis(Vector3.UP, c.yaw + PI) * Basis(Vector3.RIGHT, -c.pitch)
		var xf := Transform3D(bs, c.pos + Vector3(0, 0.05, 0)) * _local[c.model]
		var buf := _bufs[c.model]
		var k := c.slot * 16
		buf[k] = xf.basis.x.x
		buf[k + 1] = xf.basis.y.x
		buf[k + 2] = xf.basis.z.x
		buf[k + 3] = xf.origin.x
		buf[k + 4] = xf.basis.x.y
		buf[k + 5] = xf.basis.y.y
		buf[k + 6] = xf.basis.z.y
		buf[k + 7] = xf.origin.y
		buf[k + 8] = xf.basis.x.z
		buf[k + 9] = xf.basis.y.z
		buf[k + 10] = xf.basis.z.z
		buf[k + 11] = xf.origin.z
		buf[k + 12] = c.col.r
		buf[k + 13] = c.col.g
		buf[k + 14] = c.col.b
		buf[k + 15] = c.col.a
		touched[c.model] = true
	for i in _mms.size():
		if touched[i] and _mms[i].instance_count > 0:
			RenderingServer.multimesh_set_buffer(_mms[i].get_rid(), _bufs[i])


# --- the player's car ---

## I on foot (Main.g_key): out of the car you're driving (stopped), or into the one beside you. True: it was the car's.
static func key(m) -> bool:
	var p = m.player
	if p == null or p.phase != "foot" or not p.alive or p.ride_unit >= 0 or all.is_empty():
		return false
	if p.car != null:
		var dc: Car = p.car
		if absf(dc.v) > EXIT_V:
			m.hud.toast("STOP FIRST")
			return true
		var t := owner_of(dc)
		if t != null:
			t.leave(dc)
		p.car_out(door(dc))
		return true
	var c := near_car(p.pos)
	if c == null:
		return false
	owner_of(c).take(c)
	p.car_in(c)
	return true


## The HUD's line (every frame): the way in by a car; the speed and the way out at the wheel.
static func hint(m) -> void:
	var p = m.player
	var text := ""
	if not all.is_empty() and p != null and p.alive and p.phase == "foot" and p.ride_unit < 0 and p.scooter == null:
		if p.car != null:
			var dc: Car = p.car
			text = "%d km/h   -   I: GET OUT%s" % [roundi(absf(dc.v) * 3.6), "" if absf(dc.v) <= EXIT_V else " (STOP FIRST)"]
		else:
			var c := near_car(p.pos)
			if c != null:
				text = "I: GET IN THE %s" % ("BUS" if c.bus else "CAR")
	m.hud.car_hint = text

## The car nearest p (xz) the pilot can get into (slow enough, its side within ENTER_R m), or null.
static func near_car(p: Vector3) -> Car:
	var best: Car = null
	var bd := ENTER_R
	for t in all:
		for c in (t as CityTraffic).cars:
			if c.v > ENTER_V and not c.parked:
				continue
			var fwd := Vector2(-sin(c.yaw), -cos(c.yaw))
			var r := Vector2(p.x - c.pos.x, p.z - c.pos.z)
			var along := clampf(r.dot(fwd), -c.len * 0.5, c.len * 0.5)
			var d := (r - fwd * along).length() - c.wid * 0.5
			if d < bd and absf(p.y - c.pos.y) < 3.0:
				bd = d
				best = c
	return best


static func owner_of(c: Car) -> CityTraffic:
	for t in all:
		if (t as CityTraffic).cars.has(c):
			return t
	return null


## The pilot gets in: the car out of the traffic, stopped where it is.
func take(c: Car) -> void:
	if c.turning and _busy.get(c.node) == c:
		_busy.erase(c.node)
	c.turning = false
	c.driven = true
	c.parked = false
	c.v = 0.0
	c.steer = 0.0
	_cam_yaw = INF
	LogBatch.out("TRAFFIC the pilot got into car %d (%s) at (%.0f, %.0f)" % [c.id, "a bus" if c.bus else "a car", c.pos.x, c.pos.z])


## The pilot gets out: the car left parked where it stopped.
func leave(c: Car) -> void:
	c.dirty = true
	c.driven = false
	c.parked = true
	c.v = 0.0
	c.vel = Vector3.ZERO
	LogBatch.out("TRAFFIC the pilot got out of car %d at (%.0f, %.0f)" % [c.id, c.pos.x, c.pos.z])


## Where the pilot stands getting out: beside the driver's door (the right).
static func door(c: Car) -> Vector3:
	var right := Vector3(cos(c.yaw), 0, -sin(c.yaw))
	return c.pos + right * (c.wid * 0.5 + 0.9)


## One step of the player driving: throttle (W +1 / S -1), steer (D +1 / A -1), the handbrake.
func drive(c: Car, dt: float, throttle: float, steer: float, handbrake: bool) -> void:
	var top := DRIVE_TOP * (0.66 if c.bus else 1.0)
	var acc := DRIVE_ACC * (0.52 if c.bus else 1.0)
	if throttle > 0.05:
		c.v = (move_toward(c.v, top, acc * throttle * dt) if c.v >= -0.2 else move_toward(c.v, 0.0, DRIVE_BRAKE * dt))
	elif throttle < -0.05:
		c.v = (move_toward(c.v, -DRIVE_REV, acc * 0.6 * dt) if c.v <= 0.2 else move_toward(c.v, 0.0, DRIVE_BRAKE * -throttle * dt))
	else:
		c.v = move_toward(c.v, 0.0, DRIVE_COAST * dt)
	if handbrake:
		c.v = move_toward(c.v, 0.0, DRIVE_BRAKE * 1.3 * dt)
	var sw := STEER_MAX / (1.0 + absf(c.v) / 11.0)
	c.steer = move_toward(c.steer, steer * sw, dt * 2.2)
	var base := c.len * 0.62
	c.yaw -= c.v / base * tan(c.steer) * dt
	var fwd := Vector3(-sin(c.yaw), 0, -cos(c.yaw))
	var np := c.pos + fwd * c.v * dt
	var r := c.wid * 0.5 + 0.2
	if Game.props:
		for k in [-0.3, 0.3]:  # (its nose and its tail)
			var q: Vector3 = np + fwd * c.len * k
			var push: Vector3 = Game.props.collide(Vector3(q.x, c.pos.y + 0.3, q.z), r, 1.4)
			push += Game.props.house_push(Vector3(q.x, c.pos.y + 0.3, q.z), r)
			push.y = 0.0
			if push.length() > 0.01:
				np += push
				if absf(c.v) > 4.0:
					LogBatch.out("TRAFFIC the driven car hit a wall at %.0f km/h" % (absf(c.v) * 3.6))
				c.v *= 0.25
	var touching := {}
	for o in cars:  # (the traffic: bumped off; the speed lost once, as it hits, then it slides along)
		if o == c:
			continue
		var d := Vector2(np.x - o.pos.x, np.z - o.pos.z)
		var need := (c.len + o.len) * 0.3
		if d.length() < need and d.length() > 0.01:
			var away := Vector3(d.x, 0, d.y).normalized()
			np += away * (need - d.length())
			touching[o] = true
			if not _touch.has(o) and fwd.dot(away) * signf(c.v) < 0.0:
				c.v *= 0.5
	_touch = touching
	if Terrain.in_bounds(np.x, np.z):
		var q2 := Vector2(np.x, np.z)
		np.y = _h(q2)
		var hf := _h(q2 + Vector2(fwd.x, fwd.z) * c.len * 0.4)
		var hb := _h(q2 - Vector2(fwd.x, fwd.z) * c.len * 0.4)
		c.pitch = lerpf(c.pitch, atan2(hf - hb, c.len * 0.8), minf(dt * 8.0, 1.0))
		c.vel = (np - c.pos) / dt
		c.pos = np
	else:
		c.v = 0.0
		c.vel = Vector3.ZERO


## The F4 view for a car: high behind it, looking down over it and the street ahead; swings round after it.
func camera(c: Car, cam: Camera3D, dt: float) -> void:
	if _cam_yaw == INF:
		_cam_yaw = c.yaw
	_cam_yaw = lerp_angle(_cam_yaw, c.yaw, 1.0 - exp(-3.5 * dt))
	var b := Basis(Vector3.UP, _cam_yaw)
	var off := CAM_BUS if c.bus else CAM_CAR
	var at := Game.to_render(c.pos)
	cam.global_position = at + b * off
	cam.look_at(at + b * CAM_AIM)
