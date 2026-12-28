class_name FlightRoute
extends RefCounted
## A TARGET PLAN (docs/laserjagd_v2.md; docs/flight_nav.md "Routes"; MISSION_RULES 1 and 2): the lead mode "plan" on top
## of THE ROUTE AUTHORITY. The route itself (its curves, the vias passed, the turns at speed) is FlightPlan.route, the
## one curvature-limited builder every flight and the HUD use (2026-10-25: this planner had its own arc + straight
## builder; folded into the shared one, so there is one geometry and one set of audits: FlightNav's PATH / SLOW /
## FOLLOW / PLACE). What's this class's own is the target: the plan from her pose, the way she's going and how fast,
## through the objective's vias to its LIVE target (a Laser-class group marching, the line's hold), built again from her
## pose once the target has moved REPLAN_M (smooth: it starts tangent to the way she's flying), and what she does at
## the end: "orbit" (waiting: round the point at speed, passing over it each lap), "post" (a fight on the legs: inside
## FlightNav.RING_NOE_R she comes down onto them at her post), "land" (clear airspace only: easing in to the pad /
## FARP; BETA in reach: she orbits instead), "through" (she flies on; the beat moves on as she arrives).
## Speed: at NOE with BETA in reach (FlightNav.beta_near) never under FlightNav.HOT_V (FlightNav.steer's floor).
## The audits are FlightNav's (path_check on every build; the flown, SLOW and FOLLOW samples of every flown point;
## place_plan_sample for this plan's end on its live target): one set for every flight.

const REPLAN_M := 60.0  # m the target may move before the plan is built again
const REPLAN_S := 0.75  # s between rebuilds at most
const LOST_M := 320.0  # m off the plan: she's been put elsewhere (a cover, a scene's start): built again from there
const HOT_EVERY := 0.5
const ORBIT_R := 420.0  # m: the least radius she waits round a point at
## (build: a near end only a long way round reaches at her speed is flown slower, tighter)
const TIGHTEN_NEAR := 1500.0  # m: an end this near
const TIGHTEN_RATIO := 2.0  # whose route is over twice the straight (+400 m)
const TIGHTEN_MIN_V := 45.0  # m/s: the slowest she's planned at for it (R_FLOOR's turn)
const ORBIT_JUMP := 250.0  # m: the orbit's target moving this far at once is a new target (a new plan)

var prefix := "STORY"
var who := "the lead"
var pts := PackedVector2Array()  # the plan as flown (x, z): FlightPlan.route's points
var cum := PackedFloat32Array()
var marks := PackedInt32Array()  # index of each objective point on the plan (the last: its end)
var raw: Array = []  # the points it was built through (her pose, the vias, the end): the HUD's set_plan takes them with rt
var rt := {}  # FlightPlan.route's result: the HUD draws this very route (FlightPlan.set_plan rt_in)
var path := FlightNav.Path.new()  # (the shared steering: the point LOOK m ahead along it)
var target := Vector3.INF  # the live target the plan ends on (the marker's)
var end_at := Vector3.INF  # where the plan ends (the target, or a post off it)
var built_end := Vector3.INF
var built_t := -99.0
var built_v := 0.0
var cap_v := 0.0  # > 0: the leg's end is too near and too far round for her speed's turn: flown at this (build)
var builds := 0
var mode := "orbit"
var hot := false
var orbiting := false
var _orbit_c := Vector3.INF
var _orbit_sgn := 1.0
var _hot_t := -1.0
var changed := false  # a new plan the HUD hasn't taken yet


func _init(p_prefix := "STORY", p_who := "the lead") -> void:
	prefix = p_prefix
	who = p_who


## The radius she waits round a point at, at v.
static func radius_for(v: float) -> float:
	return maxf(ORBIT_R, FlightPlan.turn_r(v))


## Builds the plan: from `from` going `vel` (flat) at about `v` m/s, through `vias` (passed ones skipped) to `to`
## (FlightPlan.route: the end always reached; a via beside or behind her passed, never turned back to).
func build(from: Vector3, vel: Vector3, v: float, vias: Array, to: Vector3, why := "") -> void:
	raw = [Vector3(from.x, 0.0, from.z)]
	for q in vias:
		raw.append(Vector3(q.x, 0.0, q.z))
	raw.append(Vector3(to.x, 0.0, to.z))
	var head := Vector2(vel.x, vel.z)
	rt = FlightPlan.route(raw, [], head, v, [raw.size() - 1])
	# (an end close beside her, inside her turn at speed: not the teardrop out and the one wide turn back (4.4 km to a
	# point 500 m off, the Developer 2026-11-03, player-debug 10-33-41 #3: "where is the flight going, very long
	# waypoint here"): she comes off the power and turns in tighter, the plan built at the speed whose turn reaches it)
	cap_v = 0.0
	var straight := Vector2(to.x - from.x, to.z - from.z).length()
	if vias.is_empty() and straight < TIGHTEN_NEAR and _len(rt["pts"]) > straight * TIGHTEN_RATIO + 400.0:
		var v2 := maxf(v, head.length())
		while v2 > TIGHTEN_MIN_V:
			v2 = maxf(v2 * 0.85, TIGHTEN_MIN_V)
			var rt2 := FlightPlan.route(raw, [], head.normalized() * v2, v2, [raw.size() - 1])
			if _len(rt2["pts"]) <= straight * TIGHTEN_RATIO + 400.0 or v2 <= TIGHTEN_MIN_V:
				rt = rt2
				cap_v = v2
				v = v2
				break
	pts = rt["pts"]
	var apex: PackedInt32Array = rt["apex"]
	var alias: PackedInt32Array = rt["alias"]
	marks = PackedInt32Array()
	for i in range(1, raw.size()):
		var k := alias[i]
		marks.append(apex[k] if k < apex.size() else pts.size() - 1)  # (a via passed: where it was passed)
	path.build(rt, raw.size() - 1, raw.size() - 2)
	cum = path.cum
	end_at = Vector3(to.x, 0.0, to.z)
	built_end = end_at
	built_t = FlightNav.clock
	built_v = v
	builds += 1
	orbiting = false
	changed = true
	# (THE PATH AUDIT asks for no turn tighter than the speed the route is BUILT FOR allows. A plan turned in tighter above
	# (cap_v: she comes off the power for an end close beside her) is built for cap_v, not for the speed she has this
	# frame: judged at her speed, every such plan failed (THE LINE's posts stand close along the front: smoke_line, 12 of
	# 21 routes, while the turns she FLEW stayed inside the limit). An uncapped plan: the faster of the two, as before.)
	FlightNav.path_check(prefix, "%s plan %s" % [who, why], path.pts, head, v if cap_v > 0.0 else maxf(v, head.length()), rt["stops"], rt["apex"])
	LogBatch.out("%s %.1f plan (%s): %d points, %.1f km, r %.0f m at %.0f m/s, corners [%s], end (%.0f, %.0f)" % [prefix, FlightNav.clock, why, pts.size(),
		(cum[-1] if not cum.is_empty() else 0.0) / 1000.0, float(rt["r"]), v, ", ".join(FlightPlan.turns_text(rt["turns"])), to.x, to.z])


static func _len(p: PackedVector2Array) -> float:
	var l := 0.0
	for i in range(1, p.size()):
		l += p[i].distance_to(p[i - 1])
	return l


## Is she hot (BETA in reach, now or under her path: FlightNav.beta_near, the guard's arming radius)? Looked at every
## HOT_EVERY s.
func hot_check(pos: Vector3, vel: Vector3) -> bool:
	if FlightNav.clock - _hot_t < HOT_EVERY and _hot_t >= 0.0 and FlightNav.clock >= _hot_t:
		return hot
	_hot_t = FlightNav.clock
	hot = FlightNav.beta_near(pos, vel, FlightNav.HOT_ARM_R)
	return hot


## Where she steers for (flat) along the plan at `speed`, or round the end. `end_mode`: orbit / post / land / through.
func aim(pos: Vector3, vel: Vector3, speed: float) -> Vector3:
	if pts.size() < 2:
		return end_at
	var on_end := path.s >= cum[-1] - maxf(speed, FlightNav.LOOK.x) * 1.2
	if mode == "orbit" and (orbiting or on_end):
		return _orbit_aim(pos, vel, speed)
	var a := path.aim(pos, speed)
	if a == Vector3.INF:
		return end_at
	if on_end and mode == "through":
		# (flown through: on along her last heading, never back round onto it)
		var d := pts[-1] - pts[-2]
		var hd := Vector3(d.x, 0.0, d.y).normalized()
		return Vector3(end_at.x, 0.0, end_at.z) + hd * maxf(speed, 80.0) * 2.0 + hd * maxf(path.s - cum[-1], 0.0)
	return a


func _orbit_aim(pos: Vector3, vel: Vector3, speed: float) -> Vector3:
	var ro := maxf(ORBIT_R, radius_for(maxf(speed, Vector2(vel.x, vel.z).length())))
	if not orbiting or _orbit_c == Vector3.INF:
		orbiting = true
		var hv := Vector2(vel.x, vel.z)
		if hv.length() < 5.0:
			hv = Vector2(end_at.x - pos.x, end_at.z - pos.z)
		hv = hv.normalized() if hv.length() > 0.01 else Vector2(0, -1)
		_orbit_sgn = 1.0
		var perp := Vector2(-hv.y, hv.x) * _orbit_sgn
		_orbit_c = Vector3(end_at.x + perp.x * ro, 0.0, end_at.z + perp.y * ro)  # (round a circle through the point)
		LogBatch.out("%s %.1f plan: %s orbits the point at speed (r %.0f m)" % [prefix, FlightNav.clock, who, ro])
	var rad := Vector2(pos.x - _orbit_c.x, pos.z - _orbit_c.z)
	if rad.length() < 1.0:
		rad = Vector2(1, 0)
	var ang := clampf(speed, FlightNav.LOOK.x, FlightNav.LOOK.y) / ro
	var q := rad.normalized().rotated(_orbit_sgn * ang) * ro
	return Vector3(_orbit_c.x + q.x, 0.0, _orbit_c.z + q.y)


## The target moved (a Laser-class group marching, the post shifting): the orbit's circle goes with it (and so does the
## plan's shown end while she's orbiting it: the PLACE audit's).
func shift_end(to: Vector3) -> void:
	var d := Vector3(to.x - end_at.x, 0.0, to.z - end_at.z)
	if _orbit_c != Vector3.INF:
		_orbit_c += d
	end_at = Vector3(to.x, 0.0, to.z)
	if orbiting:
		built_end = end_at


## Into the orbit round the end now, wherever she is on the plan (the kill doctrine's strike, close to its group: the
## laps over it start at once, not after the plan's run to the point, which a marching group kept moving away).
func start_orbit(pos: Vector3, vel: Vector3, speed: float) -> void:
	if mode == "orbit" and not orbiting:
		_orbit_aim(pos, vel, speed)


## Should the plan be built again (the target moved REPLAN_M from where it was built for, she's lost it, or she's
## flying faster than it was built for: its turns too tight for her)?
func stale(to: Vector3, pos: Vector3, v := 0.0) -> String:
	if FlightNav.clock - built_t < REPLAN_S and FlightNav.clock >= built_t:
		return ""  # (a plan with nothing to fly (its end beside her inside her turning circle) waits its turn too)
	if pts.size() < 2:
		return "new"
	if orbiting:
		# (round the end: the circle follows a moving target (shift_end); only a target that's somewhere else now (the
		# next group, the next place) ends the orbit for a new plan)
		if FlightNav.flat(to, end_at) > ORBIT_JUMP:
			orbiting = false
			_orbit_c = Vector3.INF
			return "the target's elsewhere now (%.0f m)" % FlightNav.flat(to, end_at)
		return ""
	if v > built_v * 1.05 and v > 60.0:
		return "she's faster than it was built for (%.0f m/s)" % v
	if FlightNav.flat(to, built_end) > REPLAN_M:
		return "the target moved %.0f m" % FlightNav.flat(to, built_end)
	if off_plan(pos) > LOST_M and not orbiting:
		return "she's %.0f m off it" % off_plan(pos)
	return ""


## How far she is off the plan (flat m): her nearest point on it.
func off_plan(pos: Vector3) -> float:
	if pts.size() < 2:
		return 0.0
	var q := Vector2(pos.x, pos.z)
	var best := INF
	var i0 := maxi(path.seg - 2, 0)
	for i in range(i0, mini(path.seg + 6, pts.size() - 1)):
		var a := pts[i]
		var b := pts[i + 1]
		var ab := b - a
		var t := clampf((q - a).dot(ab) / maxf(ab.length_squared(), 0.01), 0.0, 1.0)
		best = minf(best, q.distance_to(a + ab * t))
	return best
