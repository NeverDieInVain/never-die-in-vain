class_name FlightPlan
extends Node3D
## The flight plan, shown in the world and on the minimap (the Developer: "for missions that have a
## flightplan, include it as a green holographic arrow thing in game, or maybe on the minimap").
##
## Data: whoever owns the mission's route calls set_plan(points, labels, agls, why) when the plan
## is made or changes, and clear(why) when there's no briefed plan (a story's lead orders:
## scripts/story.gd _plan_update; a modular sortie's beats are story beats, so it's fed the same
## way, on every machine, from the beat it entered). A new plan replaces the old one outright.
## points: ground positions (y ignored, the surface is sampled); points[0] is where the plan
## starts (the lead, when it was ordered). labels: the waypoint's name on the HUD ("" a plain turn
## point). agls: the planned height over the ground of the leg that ends at that point.
## Curved (2026-10-11, the Developer: "more curved than sudden sharp turns, easier for humans"):
## every corner becomes a circular arc (route(): up to TURN_R wide, cutting it CUT m at most, a
## beat's "to" only inside its arrive radius: Story._route_chain caps), so pts is the route as flown,
## its points along the curves too; wp marks the briefed turn points (each on its curve's apex: the
## rings, the names, the minimap's dots). The AI lead flies the same curves (Story._lead_path_aim).
##
## In the world (shaders/flight_plan.gdshader): ONE ribbon mesh along the whole plan, sampled
## every STEP m over the terrain (the surface, so it never cuts into a ridge or under the sea) at
## the leg's height (a little under it on an NOE leg, so you look down on it), rebuilt only when
## the plan changes. The shader turns it to the camera, draws scrolling chevrons along the way,
## shows only the stretch from where you are to AHEAD m on (the current leg and the next one or
## two), and fades it out close to the machine so it never clutters the canopy. The upcoming
## turn points get small holo rings on the ground (shaders/hologram.gdshader, the waypoint
## markers' look: RING_N pooled) and the HUD names them (Hud._plan_labels).
## Per frame: where you are along the plan (a couple of segment projections), one shader number,
## the rings' fade. The minimap (Hud._radar_plan) draws the same points.
## Settings: Game.flight_plan (FLIGHT PLAN: WORLD + MAP / MAP ONLY / OFF).

const GREEN := Color(0.35, 1.0, 0.55)
const STEP := 30.0  # m between ribbon samples
const MAX_LEN := 16000.0  # m of plan kept (the rest is beyond anything shown)
const AHEAD := 2800.0  # m of route shown ahead of where you are
const PASS_R := 150.0  # m: this close to the next turn point, it's passed
const RING_N := 4
const RING_SEG := 48

var pts: Array[Vector3] = []  # the route as flown, its corners curved (route(); y: the surface there)
var agls := PackedFloat32Array()  # per point: the planned height of the leg it's on
var labels := PackedStringArray()  # per point: a turn point's name (on its curve's apex), else ""
var wp := PackedByteArray()  # per point: 1 = a briefed turn point (its curve's apex) or the end
var rawp: Array[Vector3] = []  # per point: the briefed turn point itself (at a wp), else the point
var cum := PackedFloat32Array()  # m along the plan at each point
var active := false
var why := ""
var key := ""
var seg := 0  # the leg you're on: pts[seg] -> pts[seg + 1]
var progress := 0.0  # m along the plan you've come
var changes := 0  # plans set (tests)
var log_on := "--planlog" in OS.get_cmdline_user_args()  # (FLIGHTPLAN lines; were always on: their two prints were ~5 ms of a beat change's ~13 ms hitch, perf audit 2026-10-16)

var _mi: MeshInstance3D
var _mat: ShaderMaterial
var _rings: Array[MeshInstance3D] = []
var _ring_m: Array[ShaderMaterial] = []
var _fade := 0.0
var _ring_for := -1  # next_i the rings were placed for
## The only circle the plan draws on the ground (the Developer 2026-10-25: "the new waypoint system is constantly putting
## circles beneath the waypoint arrows"): one subtle ring at its end while the flight waits there orbiting at speed
## (Story sets it). No rings under turn points. THE LOOP AUDIT counts any ring shown otherwise (rings_bad_s).
var hold_ring := false
static var rings_bad_s := 0.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_mi = MeshInstance3D.new()
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/flight_plan.gdshader") as Shader
	_mat.set_shader_parameter(&"col", GREEN)
	_mat.set_shader_parameter(&"ahead", AHEAD)
	_mi.material_override = _mat
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_mi.visible = false
	add_child(_mi)
	var sh := load("res://shaders/hologram.gdshader") as Shader
	var ring := _ring_mesh()
	for i in RING_N:
		var mi := MeshInstance3D.new()
		mi.mesh = ring
		var m := ShaderMaterial.new()
		m.shader = sh
		m.set_shader_parameter(&"mode", 0)
		m.set_shader_parameter(&"col", GREEN)
		m.set_shader_parameter(&"conform", true)
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		mi.custom_aabb = AABB(Vector3(-60, -400, -60), Vector3(120, 800, 120))
		mi.visible = false
		add_child(mi)
		_rings.append(mi)
		_ring_m.append(m)


## The new plan (see the header). Returns true if it changed (the same points again: kept as is).
## caps: per point, Vector2(the most its corner may be cut, m from the turn point to the curve's
## apex; the longest lead-in, m from the turn point to where the curve starts): see route(). Left
## out: CUT / no lead-in limit (a 0 cut keeps that corner sharp).
func set_plan(points: Array, labs: Array, alts: Array, reason: String, caps: Array = [], moved := false, head := Vector2.ZERO, speed := 0.0, keep: Array = [], rt_in := {}, force := false) -> bool:
	# (rt_in: the route already built from these points, the one the lead flies (Story._lead_path_build): ONE route
	# for the plan and the flight, never two builds that can disagree; force: drawn again even with the same legs,
	# from where she is now: she re-planned from her own position and heading)
	var rt: Dictionary = rt_in if not rt_in.is_empty() else route(points, caps, head, speed, keep)
	var kept: PackedInt32Array = rt["kept"]
	if kept.size() < 2 or (rt["pts"] as PackedVector2Array).size() < 2:
		clear(reason)  # (nothing to draw: its end beside her inside her turning circle, passed)
		return false
	var pp: Array[Vector3] = []
	var ll := PackedStringArray()
	var aa := PackedFloat32Array()
	for j in kept.size():
		var v: Vector3 = points[kept[j]]
		pp.append(Vector3(v.x, Terrain.surface(v.x, v.z), v.z))
		ll.append(String(labs[kept[j]]))
		aa.append(float(alts[kept[j]]))
	var alias: PackedInt32Array = rt["alias"]
	for i in points.size():
		if String(labs[i]) != "" and kept[alias[i]] != i:
			ll[alias[i]] = String(labs[i])  # (the same place again: one point, the later name)
	# The plan's identity: everything after its start (the lead's spot when it was ordered moves on:
	# the same legs again from a later beat are the same plan).
	var k := ""
	for i in range(1, pp.size()):
		k += "%d,%d,%d,%s;" % [roundi(pp[i].x / 10.0), roundi(pp[i].z / 10.0), roundi(aa[i]), ll[i]]
	if active and k == key and not force:
		return false
	# A run of points with the same name (Story Mission 2's RTB legs, a sortie's PUSH steps): only the
	# last is named, the rest are plain turn points on the way to it.
	for i in range(1, ll.size() - 1):
		if ll[i] != "" and ll[i] == ll[i + 1]:
			ll[i] = ""
	# The same route flown on (the next beat's plan starts at a point still ahead on this one): it
	# doesn't fade out and back in.
	var goes_on := false
	if active:
		for i in range(seg + 1, pts.size()):
			if wp[i] == 1 and _flat(rawp[i], pp[1]) < 40.0:
				goes_on = true
				break
		# (moved: the same route, its end gone on with the BETA wave it's about (Story's march re-plan, the
		# Developer's LASERJAGD notes 2026-10-22 #1): it carries on, no fade out and back in)
		if moved and not labels.is_empty() and labels[-1] == ll[-1] and _flat(rawp[-1], pp[-1]) < 400.0:
			goes_on = true
	# The route as flown: every corner a curve (route(); the Developer, 2026-10-11: "more curved than
	# sudden sharp turns, easier for humans"). Each turn point's ring and name sit on its curve's apex.
	var dp: PackedVector2Array = rt["pts"]
	var src: PackedInt32Array = rt["src"]
	var post: PackedByteArray = rt["post"]
	var dwp: PackedByteArray = rt["wp"]
	pts.clear()
	rawp.clear()
	labels = PackedStringArray()
	agls = PackedFloat32Array()
	wp = PackedByteArray()
	for i in dp.size():
		var j: int = src[i]
		pts.append(Vector3(dp[i].x, Terrain.surface(dp[i].x, dp[i].y), dp[i].y))
		rawp.append(pp[j] if dwp[i] == 1 else pts[-1])
		labels.append(ll[j] if dwp[i] == 1 else "")
		agls.append(aa[mini(j + 1, aa.size() - 1)] if post[i] == 1 else aa[j])
		wp.append(dwp[i])
	key = k
	why = reason
	active = true
	changes += 1
	cum = PackedFloat32Array([0.0])
	for i in range(1, pts.size()):
		cum.append(cum[i - 1] + _flat(pts[i - 1], pts[i]))
	while pts.size() > 2 and cum[-2] > MAX_LEN:
		pts.pop_back()
		rawp.pop_back()
		labels.resize(pts.size())
		agls.resize(pts.size())
		wp.resize(pts.size())
		cum.resize(pts.size())
	wp[-1] = 1
	seg = 0
	progress = 0.0
	if not goes_on:
		_fade = 0.0
	_ring_for = -1
	if Game.player != null:
		_snap(Game.player.pos)
	var t0 := Time.get_ticks_usec()
	_build()
	var build_ms := (Time.get_ticks_usec() - t0) / 1000.0
	if log_on:
		var legs := PackedStringArray()
		for i in range(1, pp.size()):
			legs.append("%s(%.0f,%.0f @%.0fm)" % [ll[i] if ll[i] != "" else "wp", pp[i].x, pp[i].z, aa[i]])
		var turns := turns_text(rt["turns"])
		LogBatch.out("FLIGHTPLAN %.1f %s [%s]: %d legs, %.1f km (ribbon %d verts, built in %.2f ms): %s" % [_now(), "on" if goes_on else "NEW", reason, pp.size() - 1, cum[-1] / 1000.0, (_mi.mesh as ArrayMesh).surface_get_array_len(0), build_ms, " -> ".join(legs)])
		LogBatch.out("FLIGHTPLAN %.1f corners [%s] (raw turn -> the curve: radius, cut); max heading change %.1f° per %.0f m of route" % [_now(), ", ".join(turns), max_turn_per(pts, cum, 100.0), 100.0])
	return true
## --- the curved route (shared with the AI lead: Story._lead_path, so following the lead and the
## plan agree) ---
## FLYABLE AT SPEED (the Developer 2026-10-25, report #11: "flights going over angular waypoints and getting
## MUGGED because they slow down. A) we shouldn't HAVE angular waypoints, that was requested dozens of times"):
## the route is CURVATURE-LIMITED. No turn on it is tighter than turn_r(speed) (v^2 / A_PATH: ~660 m at 145 m/s,
## ~450 m at 120), whatever the points: the old corner fillets shrank to fit short or doubled-back legs, down to
## 177° turns of 7 m radius (a reversal on the spot over the herd). Now each corner is either
##   - a FILLET (an arc of turn_r or wider, up to TURN_R, inside the corner: cut no more than its cap, using no
##     more than LEG_SHARE of the leg after it), or, where that won't fit,
##   - FLOWN THROUGH: straight over the turn point, then the turn at turn_r after it (the outside of the corner);
## and every leg starts with a turn off the way she's really going (head) at turn_r: Dubins-style, a turn onto
## the tangent to the next point, then straight. A point the flight can't turn onto without circling back (one
## beside her inside her turning circle, or more than SKIP_DEG behind her) is SKIPPED, never turned back to,
## unless it's one she has to reach (the beat's "to", the end, a stop): that one gets a wide sweep at turn_r
## (the long way round if it's inside the near circle). A stop (cap x 0: a landing, a leg she halts at) is
## the only sharp corner: she's at a standstill there.
## Cheap: one pass over the points, an arc's points every ARC_STEP m.
const TURN_R := 900.0  # m: the widest curve a corner gets (a gentle banked turn at 90-140 m/s)
const CUT := 260.0  # m: the most a corner is cut by default (turn point to the curve's apex)
const LEG_SHARE := 0.45  # of the leg after it a corner's curve may use
const ARC_STEP := 25.0  # m between the curve's points
const DEDUPE := 40.0  # m: points this close are one
const A_PATH := 32.0  # m/s^2: the route's turns (~3.3 g; FlightNav.steer flies up to TURN_A 36 m/s^2, so she can hold the curve)
const R_FLOOR := 120.0  # m: the tightest turn a route has, however slow its leg
const SKIP_DEG := 100.0  # a via / a later turn point this far behind her heading is passed, not turned back to
const STRAIGHT_DEG := 0.5  # a corner this straight is just a point on a straight
const HEAD_MIN_V := 25.0  # m/s: slower than this she turns on the spot (no turn off her heading)


## The tightest turn a route flown at `speed` m/s has (m).
static func turn_r(speed: float) -> float:
	return clampf(speed * speed / A_PATH, R_FLOOR, TURN_R)


## The route through `points` (Vector3 / Vector2 [x, z]; y ignored), flyable at `speed` (see above; 0: the
## head's speed). caps: per point Vector2(the most its corner may be cut, m from the turn point to the
## curve's apex; the longest lead-in): CUT / no limit by default; a 0 cut is a STOP (sharp: she halts there).
## head: her flat velocity at points[0]. keep: the input points she must reach (never skipped: the beats'
## "to"s); the last point always is. Points within DEDUPE m of the one before are dropped (that point's corner
## is the earlier one's). Returns {pts: PackedVector2Array (x, z), src: the kept point each belongs to, wp: 1 at
## a kept point or its curve's apex, post: 1 past the apex (on the next leg), kept: input index of each kept
## point, alias: kept index of each input point, apex: the dense index of each kept point (a skipped one: where
## it was passed), turns: per corner [raw turn deg, radius (0: a stop), cut m (-1: flown through, -2: skipped)],
## r: the route's turn_r, min_r: its tightest turn at speed (INF: none), stops: dense indices of its stops}.
static func route(points: Array, caps: Array = [], head := Vector2.ZERO, speed := 0.0, keep: Array = []) -> Dictionary:
	var kp := PackedVector2Array()
	var kept := PackedInt32Array()
	var alias := PackedInt32Array()
	var kc: Array[Vector2] = []
	for i in points.size():
		var v = points[i]
		var q := Vector2(v.x, v.z) if v is Vector3 else Vector2(v)
		var cp: Vector2 = caps[i] if i < caps.size() and caps[i] is Vector2 else Vector2(CUT, INF)
		if not kp.is_empty() and q.distance_to(kp[-1]) < DEDUPE:
			alias.append(kp.size() - 1)
			kc[-1] = Vector2(minf(kc[-1].x, cp.x), minf(kc[-1].y, cp.y))
			continue
		alias.append(kp.size())
		kp.append(q)
		kept.append(i)
		kc.append(cp)
	var rt := {"pts": PackedVector2Array(), "src": PackedInt32Array(), "wp": PackedByteArray(), "post": PackedByteArray(),
		"kept": kept, "alias": alias, "apex": PackedInt32Array(), "turns": [], "r": 0.0, "min_r": INF, "stops": PackedInt32Array()}
	if kp.is_empty():
		return rt
	var keep_k := {}
	for i in keep:
		if int(i) >= 0 and int(i) < alias.size():
			keep_k[alias[int(i)]] = true
	var r := turn_r(maxf(speed, head.length()))
	rt["r"] = r
	var P := PackedVector2Array()
	var S := PackedInt32Array()
	var W := PackedByteArray()
	var A := PackedByteArray()
	var X := PackedInt32Array()
	X.resize(kp.size())
	X.fill(-1)
	var stops := PackedInt32Array()
	var turns := []
	var min_r := INF
	P.append(kp[0]); S.append(0); W.append(1); A.append(0)
	X[0] = 0
	var p := kp[0]
	var d := head.normalized() if head.length() >= HEAD_MIN_V else Vector2.ZERO
	var k := 1
	while k < kp.size():
		var t := kp[k]
		var must := k == kp.size() - 1 or keep_k.has(k) or kc[k].x <= 0.0
		if d == Vector2.ZERO:
			d = (t - p).normalized() if t.distance_to(p) > 0.5 else Vector2(0.0, -1.0)  # (from a standstill: she turns on the spot)
		# 1. the turn off her heading onto the straight to t
		var tr := _turn_to(p, d, t, r, must, k == 1)
		if not bool(tr["ok"]):
			# (beside her inside her turning circle, or behind her: passed here, not turned back to; one she must reach
			# (a beat's "to", the end) too: a route never loops onto a point, the lead flies the rest of the way to it
			# turning at speed (an orbit with BETA in reach) and the beat's arrive radius takes it)
			X[k] = P.size() - 1
			if k < kp.size() - 1:
				turns.append([rad_to_deg(absf(d.angle_to(t - p))), r, -2.0])
			k += 1
			continue
		for q in tr["pts"]:
			P.append(q); S.append(k); W.append(0); A.append(0)
		if not (tr["pts"] as PackedVector2Array).is_empty():
			min_r = minf(min_r, r)
		p = tr["p"]
		d = tr["d"]
		# 2. the corner at t
		if k == kp.size() - 1:
			X[k] = P.size()
			P.append(t); S.append(k); W.append(1); A.append(0)
			break
		var d1 := kp[k + 1] - t
		var l1 := d1.length()
		d1 /= maxf(l1, 0.01)
		var la := p.distance_to(t)
		var th := acos(clampf(d.dot(d1), -1.0, 1.0))
		var cap: Vector2 = kc[k]
		if cap.x <= 0.0:
			# (a stop: she halts here; the next leg starts from a standstill)
			X[k] = P.size()
			stops.append(P.size())
			P.append(t); S.append(k); W.append(1); A.append(0)
			turns.append([rad_to_deg(th), 0.0, 0.0])
			p = t
			d = Vector2.ZERO
			k += 1
			continue
		if th < deg_to_rad(STRAIGHT_DEG):
			X[k] = P.size()
			P.append(t); S.append(k); W.append(1); A.append(0)
			turns.append([rad_to_deg(th), INF, 0.0])
			p = t
			k += 1
			continue
		var half := th * 0.5
		var rf := 0.0
		if th < PI - 0.05:
			var r_cut := cap.x / maxf(1.0 / cos(half) - 1.0, 0.0001)
			var t_max := minf(minf(la, l1 * LEG_SHARE), cap.y)
			rf = minf(minf(TURN_R, r_cut), t_max / tan(half))
		if rf < r and not must and th < PI - 0.05 and r * tan(half) <= minf(la, l1 * 0.9):
			rf = r  # (a via: its curve may cut it deeper than its cap rather than fly a wider turn past it)
		if rf >= r:
			# a fillet inside the corner, as wide as it may be
			var tl := rf * tan(half)
			var a0 := t - d * tl
			var perp := (d1 - d * d.dot(d1)).normalized()
			var c := a0 + perp * rf
			var sgn := signf(d.cross(d1))
			var v0 := a0 - c
			var n := maxi(2, ceili(th * rf / ARC_STEP))
			if n % 2 == 1:
				n += 1  # (an even count: the apex is a point of its own)
			for j in n + 1:
				var w := 1 if j == n / 2 else 0
				if w == 1:
					X[k] = P.size()
				P.append(c + v0.rotated(sgn * th * float(j) / n)); S.append(k); W.append(w); A.append(1 if j > n / 2 else 0)
			turns.append([rad_to_deg(th), rf, rf * (1.0 / cos(half) - 1.0)])
			min_r = minf(min_r, rf)
			p = t + d1 * tl
			d = d1
		else:
			# flown through: over the turn point, the turn at r after it (the next leg's opening turn)
			X[k] = P.size()
			P.append(t); S.append(k); W.append(1); A.append(0)
			turns.append([rad_to_deg(th), r, -1.0])
			p = t
		k += 1
	for i in X.size():
		if X[i] < 0:
			X[i] = P.size() - 1
	rt["pts"] = P
	rt["src"] = S
	rt["wp"] = W
	rt["post"] = A
	rt["apex"] = X
	rt["turns"] = turns
	rt["min_r"] = min_r
	rt["stops"] = stops
	return rt


## The turn off a machine at p heading d onto a straight to t, at radius r (Dubins CS: round the turning circle
## on t's side to the tangent through t). {ok, pts (after p, every ARC_STEP m; the last where the straight
## begins), p (there), d (the straight's way), r}. ok false: t can't be turned onto without a loop: inside the turning
## circle (passed beside her, must or not: NO LOOPS, the most any leg turns is the one turn onto it), or (not `must`,
## the route's first point after her: `first`) more than SKIP_DEG behind her (a turn point after a corner flown through
## is the turn itself, never "behind").
static func _turn_to(p: Vector2, d: Vector2, t: Vector2, r: float, must: bool, first := false) -> Dictionary:
	var out := PackedVector2Array()
	var q := t - p
	if q.length() < 1.0:
		return {"ok": true, "pts": out, "p": p, "d": d, "r": r}
	var ang := d.angle_to(q)
	if absf(ang) < deg_to_rad(STRAIGHT_DEG):
		return {"ok": true, "pts": out, "p": p, "d": q.normalized(), "r": r}
	if not must and first and absf(ang) > deg_to_rad(SKIP_DEG):
		return {"ok": false}
	# (the turn onto it the shorter way of the two that work: never a loop (the Developer 2026-10-25: "constantly
	# putting circles beneath the waypoint arrows"), no turn over MAX_TURN_DEG; a point inside her turning circle, or
	# one only a loop reaches, is passed beside her unless she must reach it: then she flies on (a teardrop: out past
	# it, the one wide turn back at speed))
	var tn: Array = _turn_pick(p, d, t, r)
	if tn.is_empty() and must:
		for hop in 6:
			p += d * r * 0.5
			out.append(p)
			tn = _turn_pick(p, d, t, r)
			if not tn.is_empty():
				break
	if tn.is_empty():
		return {"ok": false}
	var sgn: float = tn[0]
	var c: Vector2 = tn[1]
	var u: Vector2 = tn[2]
	var phi: float = tn[3]
	var v0 := p - c
	if phi > deg_to_rad(0.2) and phi < TAU - deg_to_rad(0.2):
		var n := maxi(1, ceili(phi * r / ARC_STEP))
		for j in range(1, n + 1):
			out.append(c + v0.rotated(sgn * phi * float(j) / n))
	var pe := c + u
	return {"ok": true, "pts": out, "p": pe, "d": (t - pe).normalized() if t.distance_to(pe) > 0.5 else d, "r": r}


## The turn off (p, heading d) onto the straight to t at radius r, the shorter of the two ways that work (t outside
## that turning circle, the turn under MAX_TURN_DEG): [sign, centre, tangent point - centre, turn rad], or [] if none.
const MAX_TURN_DEG := 270.0


static func _turn_pick(p: Vector2, d: Vector2, t: Vector2, r: float) -> Array:
	var best: Array = []
	for si in 2:
		var sgn := 1.0 if si == 0 else -1.0
		var c :=p + Vector2(-d.y, d.x) * sgn * r
		var dt := t - c
		var l := dt.length()
		if l <= r * 1.02:
			continue
		var v0 := p - c
		var u := dt.normalized().rotated(-sgn * acos(clampf(r / l, -1.0, 1.0))) * r
		var phi := fposmod(sgn * (u.angle() - v0.angle()), TAU)
		if phi > TAU - deg_to_rad(0.2):
			phi = 0.0
		if phi > deg_to_rad(MAX_TURN_DEG):
			continue
		if best.is_empty() or phi < float(best[3]):
			best = [sgn, c, u, phi]
	return best


## THE PATH AUDIT's measure: the tightest turn along a flown polyline (flat; Vector2 or Vector3 points), m. At
## each point its heading change over the shorter of the chords beside it (capped at 2 x ARC_STEP: a sharp
## corner between two long legs is a kink, radius ~0, not a long gentle bend). head: the machine's way into
## the first point (her velocity; a kink off it counts). skip: dense indices not counted (stops).
## Returns [radius m, the index].
static func min_radius(p: Array, head := Vector2.ZERO, skip := PackedInt32Array()) -> Array:
	var best := INF
	var at := -1
	for i in p.size() - 1:
		var b := Vector2(p[i + 1].x, p[i + 1].z) if p[i + 1] is Vector3 else Vector2(p[i + 1])
		var a := Vector2(p[i].x, p[i].z) if p[i] is Vector3 else Vector2(p[i])
		var h1 := b - a
		var h0 := Vector2.ZERO
		var l0 := 2.0 * ARC_STEP
		if i == 0:
			h0 = head
		else:
			var z := Vector2(p[i - 1].x, p[i - 1].z) if p[i - 1] is Vector3 else Vector2(p[i - 1])
			h0 = a - z
			l0 = h0.length()
		if h0.length() < 0.5 or h1.length() < 0.5 or i in skip:
			continue
		var th := absf(h0.angle_to(h1))
		if th < 0.0005:
			continue
		# (the chord beside it, at least ARC_STEP: a metre-long joint where an arc meets its straight bends by its half step,
		# a discretisation, not a turn; a real kink between legs or a tight hairpin still reads as one)
		var rr := clampf(minf(l0, h1.length()), ARC_STEP, 2.0 * ARC_STEP) / th
		if rr < best:
			best = rr
			at = i
	return [best, at]

## THE LOOP AUDIT's measure: the largest net heading change (degrees, signed sum of the turns) along any one leg of a
## polyline, between consecutive `marks` (dense indices: the route's turn points, apex); a loop is over 300.
static func max_leg_turn(p: Array, marks := PackedInt32Array()) -> float:
	var mk := {}
	for m in marks:
		mk[int(m)] = true
	var best := 0.0
	var acc := 0.0
	for i in range(1, p.size() - 1):
		var a := Vector2(p[i].x - p[i - 1].x, p[i].z - p[i - 1].z) if p[i] is Vector3 else Vector2(p[i]) - Vector2(p[i - 1])
		var b := Vector2(p[i + 1].x - p[i].x, p[i + 1].z - p[i].z) if p[i] is Vector3 else Vector2(p[i + 1]) - Vector2(p[i])
		if a.length() > 0.5 and b.length() > 0.5:
			acc += a.angle_to(b)
			best = maxf(best, absf(rad_to_deg(acc)))
		if mk.has(i):
			acc = 0.0
	return best


## route()'s corners for the logs: "<deg>° r<radius>m" (a fillet), "... over r<radius>m" (flown through, the
## turn after it), "... skipped" (passed, not turned back to), "... STOP" (she halts there).
static func turns_text(turns: Array) -> PackedStringArray:
	var out := PackedStringArray()
	for c in turns:
		if float(c[1]) <= 0.0:
			out.append("%.0f° STOP" % c[0])
		elif float(c[2]) == -2.0:
			out.append("%.0f° skipped" % c[0])
		elif float(c[2]) == -1.0:
			out.append("%.0f° over r%.0fm" % [c[0], c[1]])
		elif float(c[1]) >= INF:
			out.append("%.0f° straight" % c[0])
		else:
			out.append("%.0f° r%.0fm" % [c[0], c[1]])
	return out


## The largest change of heading over any `span` m along a polyline (degrees): the corner-angle figure
## for the logs (a sharp corner: its whole turn at once).
static func max_turn_per(p: Array, cm: PackedFloat32Array, span: float) -> float:
	var best := 0.0
	var j := 1
	for i in range(1, p.size() - 1):
		var h0 := Vector2(p[i].x - p[i - 1].x, p[i].z - p[i - 1].z)
		if h0.length() < 0.5:
			continue
		j = maxi(j, i + 1)
		while j < p.size() - 1 and cm[j] - cm[i] < span:
			j += 1
		var h1 := Vector2(p[j].x - p[j - 1].x, p[j].z - p[j - 1].z)
		if h1.length() < 0.5:
			continue
		best = maxf(best, rad_to_deg(absf(h0.angle_to(h1))))
	return best


func clear(reason: String) -> void:
	if not active:
		return
	active = false
	key = ""
	_mi.visible = false
	for r in _rings:
		r.visible = false
	if log_on:
		LogBatch.out("FLIGHTPLAN %.1f cleared [%s]" % [_now(), reason])


## The next turn point's index (pts: its curve's apex), or -1.
func next_i() -> int:
	return wp_after(seg) if active else -1


## The first turn point (a wp index) after point i, or -1.
func wp_after(i: int) -> int:
	for j in range(i + 1, pts.size()):
		if wp[j] == 1:
			return j
	return -1


## The plan's point `s` m along it.
func point_at(s: float) -> Vector3:
	for i in range(1, pts.size()):
		if cum[i] >= s:
			var t := (s - cum[i - 1]) / maxf(cum[i] - cum[i - 1], 0.01)
			return pts[i - 1].lerp(pts[i], clampf(t, 0.0, 1.0))
	return pts[-1] if not pts.is_empty() else Vector3.ZERO


## Per frame (Hud._process_hud): where `at` is along the plan; what shows. world: draw it in the world.
func tick(at: Vector3, world: bool, dt: float) -> void:
	if not active:
		return
	_advance(at)
	_fade = minf(_fade + dt * 0.8, 1.0)
	_mi.visible = world
	if world:
		_mat.set_shader_parameter(&"prog", progress)
		_mat.set_shader_parameter(&"fade", _fade)
	var ni := next_i()
	var i := ni
	for k in RING_N:
		if k > 0 and i >= 0:
			i = wp_after(i)  # (the turn points after it, on their curves)
		var r := _rings[k]
		var ahead := cum[i] - progress if i >= 0 and i < pts.size() else INF
		if not world or ahead > AHEAD * 1.15:
			r.visible = false
			continue
		if _ring_for != ni:
			r.position = pts[i]
			_ring_m[k].set_shader_parameter(&"r", 22.0 if labels[i] != "" or i == pts.size() - 1 else 14.0)
			_ring_m[k].set_shader_parameter(&"wall_h", 7.0 if k == 0 else 4.5)
		if not hold_ring or k > 0 or i != pts.size() - 1:
			r.visible = false  # (one subtle ring, at a hold's end only)
			continue
		var d := _flat(at, pts[i])
		var a := (1.0 - smoothstep(AHEAD * 0.8, AHEAD * 1.15, ahead)) * smoothstep(60.0, 220.0, d) * _fade
		r.visible = a > 0.01
		_ring_m[k].set_shader_parameter(&"strength", a * 0.45)
		if r.visible and not hold_ring:
			rings_bad_s += dt
	_ring_for = ni


## Hide it (out of the machine, dead, the debrief) without forgetting the plan.
func hide_world() -> void:
	_mi.visible = false
	for r in _rings:
		r.visible = false


func _advance(at: Vector3) -> void:
	var n := pts.size()
	var guard := 0
	while seg < n - 2 and guard < 8:
		guard += 1
		var a := _proj(at, seg)
		var b := _proj(at, seg + 1)
		# On to the next leg: the turn point's reached, this leg's run out, or the next one's nearer.
		# (a point along a curve is passed by flying by it, not by coming near it: the curve is followed)
		if _flat(at, pts[seg + 1]) < (PASS_R if wp[seg + 1] == 1 else 30.0) or a.x >= 1.0 or (b.x > 0.0 and b.y < a.y):
			seg += 1
		else:
			break
	var c := _proj(at, seg)
	progress = maxf(progress, cum[seg] + clampf(c.x, 0.0, 1.0) * (cum[seg + 1] - cum[seg]))
	if seg == n - 2 and _flat(at, pts[n - 1]) < PASS_R:
		progress = maxf(progress, cum[n - 1])


## Where `at` projects on leg i: (t along it 0..1 unclamped, flat distance from it).
func _proj(at: Vector3, i: int) -> Vector2:
	var a := Vector2(pts[i].x, pts[i].z)
	var b := Vector2(pts[i + 1].x, pts[i + 1].z)
	var q := Vector2(at.x, at.z)
	var ab := b - a
	var l2 := maxf(ab.length_squared(), 0.01)
	var t := (q - a).dot(ab) / l2
	return Vector2(t, q.distance_to(a + ab * clampf(t, 0.0, 1.0)))


## How far `at` is off the plan (flat, m): the nearest of its legs (THE FOLLOW AUDIT; INF with no plan).
func off_route(at: Vector3) -> float:
	if not active or pts.size() < 2:
		return INF
	var best := INF
	for i in pts.size() - 1:
		best = minf(best, _proj(at, i).y)
	return best


## The nearest leg to `at` on a fresh plan (a lagging pilot, or one already part-way along it).
func _snap(at: Vector3) -> void:
	var best := INF
	for i in pts.size() - 1:
		var c := _proj(at, i)
		if c.y < best - 1.0:
			best = c.y
			seg = i
	var c := _proj(at, seg)
	progress = cum[seg] + clampf(c.x, 0.0, 1.0) * (cum[seg + 1] - cum[seg])


## The ribbon: two vertices per sample (the shader spreads them across the camera), NORMAL the
## way along, UV (m along the plan, side -1 / 1).
func _build() -> void:
	var v := PackedVector3Array()
	var nr := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	for i in range(1, pts.size()):
		var a := pts[i - 1]
		var b := pts[i]
		var sl := _flat(a, b)
		var dir := Vector3(b.x - a.x, 0, b.z - a.z) / maxf(sl, 0.01)
		var n := maxi(ceili(sl / STEP), 1)
		var h0 := _leg_h(agls[i - 1] if i > 1 else agls[i])  # (a leg that changes height, a descent: eased from the last leg's)
		var h1 := _leg_h(agls[i])
		for j in (n + 1 if i == pts.size() - 1 else n):
			var t := float(j) / n
			var q := a.lerp(b, t)
			var y := _ground(q, dir, maxf(agls[i - 1], agls[i]) if i > 1 else agls[i]) + lerpf(h0, h1, smoothstep(0.0, 1.0, t))
			var at := Vector3(q.x, y, q.z)
			var tg := dir
			if j == 0 and i > 1:
				var pd := Vector3(a.x - pts[i - 2].x, 0, a.z - pts[i - 2].z).normalized()
				tg = (pd + dir).normalized() if (pd + dir).length() > 0.1 else dir
			var s := cum[i - 1] + sl * t
			var base := v.size()
			v.append_array([at, at])
			nr.append_array([tg, tg])
			uv.append_array([Vector2(s, -1.0), Vector2(s, 1.0)])
			if base >= 2:
				idx.append_array([base - 2, base - 1, base, base - 1, base + 1, base])
			lo = lo.min(at)
			hi = hi.max(at)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nr
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_mi.mesh = m
	_mi.custom_aabb = AABB(lo - Vector3(20, 20, 20), hi - lo + Vector3(40, 40, 40))


## The ribbon's height over the ground for a leg flown `agl` m up: an NOE leg a little under the
## flight (you look down on it), a high one at its height.
static func _leg_h(agl: float) -> float:
	return agl if agl >= 100.0 else maxf(agl - 5.0, 3.0)


## The surface under q, the highest of it close by along the way (a crest between two samples
## doesn't poke through); a high leg looks further round (it holds its height over the hills).
func _ground(q: Vector3, dir: Vector3, agl: float) -> float:
	var reach := 150.0 if agl >= 100.0 else STEP * 0.5
	var g := Terrain.surface(q.x, q.z)
	for k in [-1.0, 1.0]:
		var o: Vector3 = q + dir * reach * k
		g = maxf(g, Terrain.surface(o.x, o.z))
	return g


func _ring_mesh() -> ArrayMesh:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	for i in RING_SEG + 1:
		var a := TAU * i / RING_SEG
		v.append(Vector3(cos(a), 0, sin(a)))
		v.append(Vector3(cos(a), 1, sin(a)))
		uv.append(Vector2(float(i) / RING_SEG, 0))
		uv.append(Vector2(float(i) / RING_SEG, 1))
	for i in RING_SEG:
		var b := i * 2
		idx.append_array([b, b + 1, b + 2, b + 1, b + 3, b + 2])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _now() -> float:
	var m = get_tree().current_scene if is_inside_tree() else null
	return float(m.get("mission_t")) if m != null and m.get("mission_t") != null else 0.0
