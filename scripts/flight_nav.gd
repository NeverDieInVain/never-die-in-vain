class_name FlightNav
extends RefCounted
## THE FLIGHT'S MOVEMENT LAYER (docs/flight_nav.md; the Developer 2026-10-23: "make sure things like 'movement
## between waypoints' behaviour is covered by a universal architecture that each mission uses, rather than each
## mission having their own set of rules"). One FlightNav per flown point (a Story.Lead: the story's lead, the
## other flight's, the relief flight's, a second element's point: Story.Lead.navi()). The missions say WHERE to
## go and WHAT the job is (a leg's end, a post, a ring round a group, a job's point); HOW the point moves is here:
##   guard()        THE HERD GUARD, twice a second: over a herd (in or near a formation's mass, or HG_LOOSE_N+
##                  broken-off BETA) she never brakes below HG_MIN_V at NOE, flies at HG_AGL at least (under the
##                  laser ceiling); a STOP (a leg's end, a follow post) on a herd moves out to the standoff
##                  (HG_STANDOFF m out from its edge, on the side she came from): hg_to.
##   climb()        her height over the ground toward the leg's (the guard's floor over a herd), at CLIMB m/s.
##   steer()        one frame of flight: the lerped velocity, a banked turn at speed (never harder than TURN_A,
##                  but free inside two turning circles of the leg's end: no circling the point), the slots'
##                  heading (the way she's really going, so the formation swings round with her).
##   coast()        ORDER PACE (OrderPace: the wing never moves on an order before its words are over): while it's
##                  said she carries on as she was, braking at ORDER_BRAKE if told, never below the herd floor.
##   fly()          the whole frame for a simple client (the other flight, the relief, an element's point): ease
##                  in to `to`, the guard (its floor and, for a stop, its standoff), the turn, the climb.
##   ring_post()    a ring's post: `standoff` m out from the group on the side she's on (or a given side).
##   Path           a curved route (FlightPlan.route: the HUD's curves, the banked start off her heading) and the
##                  point LOOK m ahead along it she steers for.
##   Audit          THE HERD AUDIT (tests): no AI wingman idle over a herd on a follow stretch for HA_LIMIT s;
##                  the lead's turns at speed under HA_G_LIMIT g.
## Nothing here touches the swarm's hot loops: herd_at reads the formations' boxes and the awake BETA twice a
## second per flown point.

const CLIMB := 30.0  # m/s up / down to the leg's height (the wingmen's story climb)
const TURN_A := 36.0  # m/s^2: the hardest a lead turns at speed (~3.7 g: ~580 m radius at 145 m/s)
const STOP_A := 14.0  # m/s^2: how hard she brakes into the end of a leg
const ORDER_BRAKE := 18.0  # m/s^2 she comes off the power at while an order's said (140 m/s to a crawl in ~8 s)
const ORDER_FLOOR := 45.0  # m/s: ...but at NOE never below this (a turning pace: ~60 m round at TURN_A)
const LOOK := Vector2(50.0, 150.0)  # m ahead along a curved route she steers for (min, max: ~1 s of flight)

const HG_EDGE := 250.0
const HG_LOOSE_R := 220.0
const HG_LOOSE_N := 20
const HG_MASS_N := 12  # a formation with this many in its mass is a herd
const HG_MIN_V := 85.0  # m/s (~300 km/h)
const HG_AGL := 22.0
const HG_STANDOFF := 450.0
# NO SLOWING DOWN NEAR BETA (the Developer 2026-10-25 #11: "flights going over angular waypoints and getting MUGGED
# because they slow down ... B) they SHOULDN'T SLOW DOWN"): at NOE with BETA in reach (HOT_N+ within HOT_R of her,
# or of where she'll be in HOT_AHEAD s: under her path) she flies at HOT_V at least, whatever slows her: a turn
# (the turn widens instead), an order being said, easing into a leg's end, a hold, waiting for the formation. A
# stop or a hold there becomes an orbit at speed round the point. Slower only in clear airspace (not hot).
const HOT_R := 400.0
const HOT_N := 3
const HOT_AHEAD := 2.5
const HOT_V := 115.0  # m/s: her floor while hot (the SLOW AUDIT fails a lead under SLOW_V there)
const HOT_ARM_R := 650.0  # m: the guard arms the floor this far out (a flight hovering in clear air is up to speed before they're in reach)
const HOT_ACCEL := 50.0  # m/s^2 she picks up to HOT_V at (coasting through an order, a standing start)
const FREE_TURN_V := 30.0  # m/s: slower than this she may turn on the spot (only ever in clear airspace: HOT_V > it)

var lead  # Story.Lead (pos, vel, yaw, agl, noe, alive)
var alt := 12.0  # her height over the ground now (climb())
var prefix := "STORY"  # the log lines' tag
var who := "the lead"
var log := true
# the herd guard's state (guard())
var hg := false
var hg_agl := 0.0
var hg_to := Vector3.INF  # where she stops instead of on a herd (INF: her own stop)
var hg_ext := 0.0
var hg_c := Vector3.INF  # that herd's middle (hg_ext: its reach)
var ceil_agl := INF  # m over the ground she keeps under (the laser ceiling here, guard()); INF: none
var keep_under := true  # false: a scripted climb the mission flies on purpose (Story's "climb" lead)
var _hg_t := -1.0
var _hg_was := false
var hot := false  # BETA in reach (HOT_R / HOT_N, now or HOT_AHEAD s on): guard(), twice a second
var _hot_was := false
var flown := Flown.new()  # THE PATH / SLOW AUDIT of this flown point (Flown; FlightNav.audit_all)

## Every flown point's layer this mission (the audits: audit_all, flown_report). Story.setup clears it.
static var all: Array = []


func _init(p_lead = null, p_prefix := "STORY", p_who := "the lead") -> void:
	lead = p_lead
	prefix = p_prefix
	who = p_who
	all.append(self)


## BETA in reach of a machine at pos flying at vel (flat): HOT_N+ within HOT_R of her, or of where she'll be in
## HOT_AHEAD s (under her path). The Laser-class don't count (they're the flight's job, and never close).
static func beta_near(pos: Vector3, vel: Vector3, r := HOT_R) -> bool:
	var swarm: Swarm = Game.swarm
	if swarm == null:
		return false
	if swarm.near_all(pos, r)[0] >= HOT_N:
		return true
	var ah := Vector3(vel.x, 0.0, vel.z) * HOT_AHEAD
	return ah.length() > 50.0 and swarm.near_all(pos + ah, r)[0] >= HOT_N


## The mission's clock (Story.update sets it every frame: main.gd's mission_t).
static var clock := 0.0


static func _now() -> float:
	return clock


static func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# --- THE HERD GUARD ---

## Is there a herd at pp: [yes, its centre (y 0), its half-extent (m)]. (The formations' boxes first, their masses
## counted only near one; then the awake BETA.)
static func herd_at(pp: Vector3, edge_r := HG_EDGE) -> Array:
	var swarm: Swarm = Game.swarm
	if swarm == null:
		return [false, Vector3.INF, 0.0]
	for b in swarm.blobs:
		if b.get("asleep", false):
			continue  # (a dormant section of the front, a herd lying in wait the story walks the flight up to: not this)
		var bp: Vector3 = b["pos"]
		var rx := float(b["rx"])
		var rz := float(b["rz"])
		var d := Vector2(pp.x - bp.x, pp.z - bp.z)
		if absf(d.x) > rx + edge_r + 50.0 or absf(d.y) > rz + edge_r + 50.0:
			continue
		var e := Vector2(d.x / maxf(rx, 1.0), d.y / maxf(rz, 1.0)).length()
		if (e - 1.0) * minf(rx, rz) > edge_r:
			continue
		var live := 0
		for c in b["creatures"]:
			if Swarm.balive(c) and not Swarm.bdet(c) and Swarm.bkind(c) != "laser":
				live += 1
				if live >= HG_MASS_N:
					return [true, Vector3(bp.x, 0.0, bp.z), maxf(rx, rz)]
	var n := 0
	var sum := Vector3.ZERO
	var r2 := HG_LOOSE_R * HG_LOOSE_R
	for c in swarm._active:
		var cp: Vector3 = Swarm.bpos(c)
		if Swarm.balive(c) and (cp.x - pp.x) * (cp.x - pp.x) + (cp.z - pp.z) * (cp.z - pp.z) < r2:
			n += 1
			sum += cp
	if n >= HG_LOOSE_N:
		var cc := sum / float(n)
		return [true, Vector3(cc.x, 0.0, cc.z), HG_LOOSE_R]
	return [false, Vector3.INF, 0.0]


## Twice a second: is she over a herd (hg, hg_agl), and is her stop on one (hg_to: the standoff instead)?
## stop_at: where she'd stop (INF: she doesn't, she's flying through or fighting there). tag: the log's beat.
func guard(stop_at: Vector3, tag := "") -> void:
	var now := _now()
	if now - _hg_t < 0.5 and _hg_t >= 0.0 and now >= _hg_t:
		return
	_hg_t = now
	var h := herd_at(lead.pos)
	hg = bool(h[0]) and lead.alive
	hg_agl = 0.0
	ceil_agl = INF
	if Game.lasers != null:
		# (the displayed laser ceiling here: the Laser-class's sight and a confirmed Heavy Laser-class's deck cap,
		# LaserNet._ceiling / HeavyLaser.deck_cap: she keeps under it; over a herd as high as HG_AGL, but never up
		# into it: a herd's leap is better than a beam)
		var fc: Array = Game.lasers.feet_ceiling(lead.pos.x, lead.pos.z, LaserNet.body_top(1.0))
		ceil_agl = maxf(float(fc[0]) - Terrain.height(lead.pos.x, lead.pos.z) - 4.0, 0.0)
		if hg:
			hg_agl = clampf(ceil_agl, 0.0, HG_AGL)
	if hg != _hg_was and log:
		LogBatch.out("%s %.1f herd guard %s: %s %s a herd (%s, %.0f m/s, %.0f m up)" % [prefix, now, "ON" if hg else "off", who,
			"over" if hg else "clear of", tag, Vector2(lead.vel.x, lead.vel.z).length(), alt])
	_hg_was = hg
	hot = lead.alive and (hg or beta_near(lead.pos, lead.vel, HOT_ARM_R))
	if hot != _hot_was and log:
		LogBatch.out("%s %.1f %s: %s (%s, %.0f m/s, %s)" % [prefix, now, "BETA in reach" if hot else "clear airspace", who, tag,
			Vector2(lead.vel.x, lead.vel.z).length(), "NOE: no slower than %.0f m/s" % HOT_V if hot and lead.noe else ("NOE" if lead.noe else "on the legs")])
	_hot_was = hot
	var was_to := hg_to
	hg_to = Vector3.INF
	if stop_at == Vector3.INF:
		return
	var e := herd_at(stop_at, HG_EDGE + 100.0)
	if bool(e[0]):
		var c: Vector3 = e[1]
		var away := Vector3(lead.pos.x - c.x, 0.0, lead.pos.z - c.z)
		if away.length() < 50.0:
			away = Vector3(-sin(lead.yaw), 0.0, -cos(lead.yaw)) * -1.0
		hg_ext = float(e[2])
		hg_c = c
		hg_to = c + away.normalized() * (hg_ext + HG_STANDOFF)
		hg_to.y = 0.0
		if was_to == Vector3.INF and log:
			LogBatch.out("%s %.1f herd guard: %s's stop (%.0f, %.0f) is on a herd: %s waits at the standoff (%.0f, %.0f), %.0f m out" % [prefix, now,
				tag, stop_at.x, stop_at.z, who, hg_to.x, hg_to.z, hg_ext + HG_STANDOFF])


## The guard's floor on her speed for this frame: at NOE with BETA in reach (hot) HOT_V, whatever she was doing
## (even braking into the leg's end: there she flies on and comes round at speed); over a herd HG_MIN_V unless
## she's braking into the leg's real end (only ever in clear airspace now: a herd is in reach).
func floor_speed(speed: float, braking_in := false) -> float:
	if hot and lead.noe:
		return maxf(speed, HOT_V)
	return maxf(speed, HG_MIN_V) if hg and lead.noe and not braking_in else speed


## Is the floor on (at NOE with BETA in reach)? The HUD's pace reason gives way to it.
func floored() -> bool:
	return hot and lead.noe and lead.alive


## Her height toward want_agl (at NOE; 0 on the legs), the guard's floor over a herd, under the laser ceiling
## (keep_under), at CLIMB.
func climb(dt: float, want_agl: float) -> void:
	var w := (maxf(want_agl, hg_agl) if hg else want_agl) if lead.noe else 0.0
	if keep_under and lead.noe:
		w = minf(w, maxf(ceil_agl, 2.0))
	alt = move_toward(alt, w, CLIMB * dt)


# --- the frame ---

## One frame of flight: dir (flat, unit or zero) at `speed`, the step capped at `left` m (what's left to where
## she's going). At NOE at speed the turn is always banked, never harder than TURN_A (turn: on the legs too);
## she may turn on the spot only slower than FREE_TURN_V (inside two turning circles of `end_d`, the leg's end:
## no circling it while she slows into it). BETA in reach at NOE (floored()): never slower than HOT_V, the step
## not capped (a stop becomes an orbit round the point at speed, the turn widening instead of her braking).
## face: "vel" (the way she's really going above 30 m/s, else dir), "dir", "dir_noe" (dir, at NOE only), ""
## (her heading kept).
func steer(dir: Vector3, speed: float, left: float, dt: float, turn := false, end_d := INF, face := "dir") -> void:
	var hv := Vector2(lead.vel.x, lead.vel.z)
	var hs := hv.length()
	if floored():
		speed = maxf(speed, HOT_V)
		left = INF
		end_d = INF
		turn = true
		if dir == Vector3.ZERO:
			dir = Vector3(hv.x, 0.0, hv.y) / hs if hs > 1.0 else Vector3(-sin(lead.yaw), 0.0, -cos(lead.yaw))
	var step := minf(speed * dt, left)
	var want_v := dir * (step / maxf(dt, 0.0001))
	var lim: bool = (turn or (lead.noe and hs > FREE_TURN_V)) and hs > 30.0 and (hs > FREE_TURN_V or end_d > 2.0 * hs * hs / TURN_A)
	if lim:
		var wv := Vector2(want_v.x, want_v.z)
		if wv.length() > 1.0:
			var ang := hv.angle_to(wv)
			var most := TURN_A / hs * dt / minf(dt * 1.5, 1.0)  # (the lerp below takes this share of it)
			if absf(ang) > most:
				wv = hv.normalized().rotated(signf(ang) * most) * wv.length()
				want_v = Vector3(wv.x, 0.0, wv.y)
	lead.vel = lead.vel.lerp(want_v, minf(dt * 1.5, 1.0))
	if floored() and hs < HOT_V:
		# (BETA in reach and under the floor: up to it at full power, HOT_ACCEL, not the lerp's slow tail)
		var nf := Vector2(lead.vel.x, lead.vel.z)
		var fl := minf(HOT_V, hs + HOT_ACCEL * dt)
		if nf.length() < fl:
			nf = (nf.normalized() if nf.length() > 1.0 else Vector2(dir.x, dir.z).normalized()) * fl
			lead.vel.x = nf.x
			lead.vel.z = nf.y
	if lim:
		# (the lerp toward a slower want turns her further than its share: never more than TURN_A this frame)
		var nv := Vector2(lead.vel.x, lead.vel.z)
		var mx := TURN_A / hs * dt
		var a := hv.angle_to(nv)
		if absf(a) > mx and nv.length() > 1.0:
			nv = hv.normalized().rotated(signf(a) * mx) * nv.length()
			lead.vel.x = nv.x
			lead.vel.z = nv.y
	lead.pos += lead.vel * dt
	lead.pos.y = Terrain.height(lead.pos.x, lead.pos.z) + alt  # (a climb takes its time)
	var fd := dir
	if face == "vel" and Vector2(lead.vel.x, lead.vel.z).length() > 30.0:
		fd = Vector3(lead.vel.x, 0.0, lead.vel.z).normalized()  # (the formation's slots swing round with the way she's really going)
	if fd != Vector3.ZERO and face != "" and (face != "dir_noe" or lead.noe):
		lead.yaw = lerp_angle(lead.yaw, atan2(-fd.x, -fd.z), minf(dt * 1.5, 1.0))


## ORDER PACE: an order's being said: she carries on as she was (her heading held), braking at ORDER_BRAKE if
## `brake` (at NOE to ORDER_FLOOR at the least), in clear airspace only: with BETA in reach at NOE she doesn't come
## off the power at all (HOT_V at least: braking to a hover on top of them while CP talked killed the whole
## flight, the Developer 2026-10-23 #2; slowing to 86 m/s over a herd at a waypoint killed it again, 2026-10-25 #11).
func coast(dt: float, brake: bool) -> void:
	off_route = INF  # (holding her course while the order's said: off any route on purpose)
	var hb := Vector2(lead.vel.x, lead.vel.z)
	if floored():
		if hb.length() < HOT_V:
			var hd := hb.normalized() if hb.length() > 1.0 else Vector2(-sin(lead.yaw), -cos(lead.yaw))
			hb = hd * minf(HOT_V, hb.length() + HOT_ACCEL * dt)
	elif brake:
		# (at NOE never below ORDER_FLOOR: she comes off the power to a turning pace, she doesn't stop dead in the air
		# while it's said: the Developer 2026-10-24 #3, "WHY ARE WE SLOWING DOWN AGAIN"; the HUD says why: ORDERS COMING IN)
		var fl := ORDER_FLOOR if lead.noe else 0.0
		if hb.length() > fl:
			hb = hb.move_toward(hb.normalized() * fl, ORDER_BRAKE * dt)
	lead.vel.x = hb.x
	lead.vel.z = hb.y
	lead.pos += Vector3(lead.vel.x, 0.0, lead.vel.z) * dt
	lead.pos.y = Terrain.height(lead.pos.x, lead.pos.z) + alt


## A simple client's whole frame: toward `to` at up to `speed` (NOE at `agl`, or on the legs), easing in at k x
## (the distance left - pad) in clear airspace; the herd guard (`stop`: `to` is where she stops, so a herd there
## moves it out to the standoff; otherwise she's flying through or fighting there), the banked turn at speed, the
## climb, the floor with BETA in reach (steer). Returns the flat distance to `to` (not the standoff). `passed`:
## a point she flies through (not a stop) lies inside her turning circle: she can't get onto it without circling
## back, so it counts as passed (the caller moves on: a waypoint beside her is never turned back to).
var passed := false


func fly(to: Vector3, speed: float, dt: float, noe: bool, agl: float, k := 1.5, pad := 5.0, stop := false, face := "dir", tag := "") -> float:
	off_route = INF  # (no route of hers: a point she flies to)
	lead.noe = noe
	guard(to if stop else Vector3.INF, tag)
	climb(dt, agl)
	var dist := flat(to, lead.pos)
	var aim := to
	if hg_to != Vector3.INF:
		aim = hg_to  # (her stop's on a herd: she waits out at the standoff)
	var d := Vector3(aim.x - lead.pos.x, 0, aim.z - lead.pos.z)
	var dl := d.length()
	var sp := minf(speed, maxf(dl - pad, 0.0) * k)
	var v := Vector2(lead.vel.x, lead.vel.z).length()
	var braking_in := dl < v * v / (2.0 * STOP_A) + 15.0
	if speed > 0.0 and dl > pad + 1.0:
		sp = floor_speed(sp, braking_in)
	passed = not stop and inside_turn(Vector2(d.x, d.z))
	steer(d.normalized() if dl > 0.5 else Vector3.ZERO, sp, dl, dt, true, dl, face)
	return dist


## `speed`, or the most she can fly and still turn onto a point `rel` (flat, from her) with her turns capped at
## TURN_A: the circle from her heading through it (abeam or behind: half the way to it). Never under FREE_TURN_V.
func turn_speed(rel: Vector3, speed: float) -> float:
	var hv := Vector2(lead.vel.x, lead.vel.z)
	var to := Vector2(rel.x, rel.z)
	if hv.length() < FREE_TURN_V or to.length() < 1.0:
		return speed
	var a := absf(hv.angle_to(to))
	var r := to.length() * 0.5 / (maxf(sin(a), 0.01) if a < PI * 0.5 else 1.0)
	return minf(speed, maxf(sqrt(TURN_A * r), FREE_TURN_V))


## Is a point `rel` (flat, from her) inside her turning circle on its side (at her speed, TURN_A)? Then she can't
## turn onto it without going round again.
func inside_turn(rel: Vector2) -> bool:
	var hv := Vector2(lead.vel.x, lead.vel.z)
	var hs := hv.length()
	if hs <= FREE_TURN_V or rel.length() < 1.0:
		return false
	var r := hs * hs / TURN_A
	var h := hv / hs
	var side := signf(h.cross(rel)) if absf(h.cross(rel)) > 0.001 else 1.0
	return (rel - Vector2(-h.y, h.x) * side * r).length() < r * 0.98


## A FLIGHT'S OWN ROUTE (the other flight's waypoints, its way home: one route authority for every flight, the
## Developer 2026-10-25: "TSFs not following them, sharp turns, not being in the right place"): through `points`
## (her waypoints from here on, the last its end) the same curvature-limited route the player's flight flies
## (FlightPlan.route from her position and heading, at `speed`), steering for the point LOOK m ahead along it, at
## NOE at `agl`, the herd guard and the floor as ever. Rebuilt when the points change or she's been put 400 m+
## off it. Returns how many of the points she's passed this frame (a turn point at its curve's apex; the end
## within END_R m, or once she's flown past it).
const END_R := 160.0
var path := Path.new()
var off_route := INF  # m off the route she's flying now (INF: she isn't on one): THE FOLLOW AUDIT


func fly_route(points: Array, speed: float, dt: float, agl: float, tag := "") -> int:
	if points.is_empty():
		off_route = INF
		return 0
	var k := "%d" % points.size()
	for q in points:
		k += "|%d,%d" % [roundi(q.x / 20.0), roundi(q.z / 20.0)]
	var v := maxf(speed, Vector2(lead.vel.x, lead.vel.z).length())
	if hot:
		v = maxf(v, HOT_V)
	if k != path.key or path.size() < 2 or path.far:
		_route_build(points, v, k, tag)
	lead.noe = true
	guard(Vector3.INF, tag)
	climb(dt, agl)
	var aim := path.aim(lead.pos, v)
	if path.far:
		_route_build(points, v, k, tag)
		aim = path.aim(lead.pos, v)
	var n := path.passed
	var last: Vector3 = points[-1]
	var dl := flat(last, lead.pos)
	if aim == Vector3.INF or path.s >= path.cum[-1] - 1.0:
		aim = last
	var d := Vector3(aim.x - lead.pos.x, 0, aim.z - lead.pos.z)
	steer(d.normalized() if d.length() > 0.5 else Vector3.ZERO, floor_speed(speed), INF, dt, true, INF, "vel")
	off_route = path.off
	if dl < END_R or (path.s >= path.cum[-1] - 5.0 and n == 0 and path.via_s.is_empty()):
		n += 1  # (the end: reached, or flown through)
	return n


func _route_build(points: Array, v: float, k: String, tag: String) -> void:
	var pp: Array = [lead.pos]
	pp.append_array(points)
	var head := Vector2(lead.vel.x, lead.vel.z)
	var rt := FlightPlan.route(pp, [], head, v, [pp.size() - 1])
	path.build(rt, pp.size() - 1, pp.size() - 2)
	path.key = k
	path_check(prefix, "%s %s" % [who, tag], path.pts, head, v, rt["stops"], rt["apex"])


## A timed rush (the reinforcements racing to a downed pilot: Story._move_rescue): further than `near` m off, the
## velocity set straight at `speed` toward `to` at NOE (no lerp: its ETA was promised); inside it, down on the
## legs, braking at `brake` m/s^2 to fight there.
func rush(to: Vector3, speed: float, near: float, brake: float, dt: float) -> void:
	var d := Vector3(to.x - lead.pos.x, 0.0, to.z - lead.pos.z)
	if d.length() > near:
		lead.noe = true
		lead.vel = d.normalized() * speed
		lead.yaw = atan2(-d.x, -d.z)
	else:
		lead.noe = false  # over them: down into jump mode and fight
		lead.vel = lead.vel.move_toward(Vector3.ZERO, brake * dt)
	alt = lead.agl if lead.noe else 0.0
	lead.pos += lead.vel * dt
	lead.pos.y = Terrain.height(lead.pos.x, lead.pos.z) + alt


## A ring's post round centre: `standoff` m out on the side `from` is on (or along `side`, a direction).
static func ring_post(centre: Vector3, from: Vector3, standoff: float, side := Vector3.ZERO) -> Vector3:
	var away := Vector3(from.x - centre.x, 0, from.z - centre.z)
	if side != Vector3.ZERO:
		away = side
	return Vector3(centre.x, 0, centre.z) + (away.normalized() * standoff if away.length() > 1.0 else Vector3.ZERO)


## Closing on a ring's post `d` m off (the Developer 2026-10-24 #3, "WHY ARE WE SLOWING DOWN AGAIN": the ring's own
## pace, 32 m/s for the shuffle round it, was the whole run in from a kilometre out): at the flight's transit pace
## (RING_CLOSE_V, NOE: the caller's) while she's far off, braking (STOP_A) to the ring's pace `ring_v` by RING_SLOW_R
## m out, then the old ease onto the post. Every flown point's ring uses it.
const RING_NOE_R := 260.0  # m from the post: in at NOE beyond, onto the legs inside (Story's detour / cover rule)
const RING_CLOSE_V := 120.0
const RING_SLOW_R := 150.0


static func ring_speed(ring_v: float, d: float) -> float:
	var v := maxf(ring_v, minf(RING_CLOSE_V, sqrt(2.0 * STOP_A * maxf(d - RING_SLOW_R, 0.0))))
	return minf(v, maxf(d - 10.0, 0.0) * 0.6 if d < RING_SLOW_R else v)


# --- a curved route ---

## FlightPlan.route's curves as a path she follows, steering for a point LOOK m ahead of her along it; a via is
## passed at its curve's apex (aim() returns how many it passed).
class Path:
	var pts: Array[Vector3] = []  # flat (y 0)
	var cum := PackedFloat32Array()
	var seg := 0
	var s := 0.0
	var via_s := PackedFloat32Array()  # m along the path of each via's apex
	var key := ""
	var passed := 0  # vias passed in the last aim()
	var far := false  # the last aim() found her 400 m+ off it
	var off := 0.0  # how far off it the last aim() found her (m, flat: THE FOLLOW AUDIT)

	func clear() -> void:
		pts.clear()
		cum = PackedFloat32Array()
		via_s = PackedFloat32Array()
		seg = 0
		s = 0.0

	func size() -> int:
		return pts.size()

	## From FlightPlan.route(points, caps, head): up to its point to_i; n_via vias after the first point.
	func build(rt: Dictionary, to_i: int, n_via: int) -> void:
		clear()
		var alias: PackedInt32Array = rt["alias"]
		var to_k: int = alias[to_i]
		var dp: PackedVector2Array = rt["pts"]
		var src: PackedInt32Array = rt["src"]
		var apex: PackedInt32Array = rt["apex"]
		for i in dp.size():
			if src[i] > to_k:
				break
			pts.append(Vector3(dp[i].x, 0.0, dp[i].y))
		cum.append(0.0)
		for i in range(1, pts.size()):
			cum.append(cum[i - 1] + FlightNav.flat(pts[i - 1], pts[i]))
		for vi in n_via:
			var k: int = alias[vi + 1]
			via_s.append(cum[mini(apex[k], pts.size() - 1)] if k < apex.size() else 0.0)

	## Where she steers for at `speed` (flat), INF with no path (or `far`: 400 m+ off it); `passed`: the vias
	## passed since the last call.
	func aim(at: Vector3, speed: float) -> Vector3:
		passed = 0
		far = false
		var n := pts.size()
		if n < 2:
			return Vector3.INF
		for g in 8:
			if seg >= n - 2:
				break
			var a := _proj(at, seg)
			var b := _proj(at, seg + 1)
			if a.x >= 1.0 or (b.x > 0.0 and b.y < a.y):
				seg += 1
			else:
				break
		var c := _proj(at, seg)
		off = c.y
		far = c.y > 400.0
		if far:
			return Vector3.INF  # (she was put somewhere else (a scene's start, the cover over): the caller builds it again from there)
		s = maxf(s, cum[seg] + clampf(c.x, 0.0, 1.0) * (cum[seg + 1] - cum[seg]))
		while not via_s.is_empty() and s >= via_s[0] - 5.0:
			via_s.remove_at(0)
			passed += 1
		var la := s + clampf(speed, FlightNav.LOOK.x, FlightNav.LOOK.y)
		for i in range(seg + 1, n):
			if cum[i] >= la:
				var t := (la - cum[i - 1]) / maxf(cum[i] - cum[i - 1], 0.01)
				return pts[i - 1].lerp(pts[i], clampf(t, 0.0, 1.0))
		return pts[-1]

	func _proj(at: Vector3, i: int) -> Vector2:
		var a := Vector2(pts[i].x, pts[i].z)
		var b := Vector2(pts[i + 1].x, pts[i + 1].z)
		var q := Vector2(at.x, at.z)
		var ab := b - a
		var t := (q - a).dot(ab) / maxf(ab.length_squared(), 0.01)
		return Vector2(t, q.distance_to(a + ab * clampf(t, 0.0, 1.0)))


# --- THE RESUPPLY APPROACH ---

## Going to rearm and back (the Developer 2026-10-23: the resupply approach is the shared layer's too). WHO is
## low and WHAT the supply has is the mission's (REFUGEE's ammunition truck: Evac; the reloading frame and the
## supply drops: Resupply); taking an AI wingman off to it and back is here:
##   send(w, at, face, by)  her post moved to the supply's spot (Wingman.story_post: she walks and hops straight
##                          in, fighting on the way and at it; in jump mode even on a follow stretch: Wingman.rearming),
##                          her old post and facing kept;
##   back(w, why)           her old post back;
##   tick()                 once a second from a supply: the dead dropped, anyone out over TIMEOUT s sent back.
## And the test autopilot's approach (Story._ap_rearm): from far off in at NOE, then on the legs, standing still
## beside it (or walking onto a bay's mark), whatever the beat's mode.
class Rearm:
	const TIMEOUT := 75.0
	static var out := {}  # Wingman -> {post, face, t, by, at}

	## allow: s it may be out before tick() sends it back (0: TIMEOUT); a supply with its own longer clock (THE SEAWALL's lift pad,
	## kilometres off) gives its own, so the safety net never cuts its trip short.
	static func send(w, at: Vector3, face: float, by: String, allow := 0.0) -> void:
		if out.has(w) or FlightNav.clock < float(_hot.get(w, -1.0)) or in_herd(at) or w.puppet is SupportCarry.Hauler:  # (Hauler: carrying someone home)
			return  # (THE FAIR DEATH AUDIT, 2026-10-26: never sent to walk to a supply in among the BETA)
		out[w] = {"post": w.story_post, "face": w.story_face, "t": FlightNav.clock, "by": by, "at": at, "allow": allow if allow > 0.0 else TIMEOUT}
		w.story_post = Vector3(at.x, Terrain.height(at.x, at.z), at.z)
		w.story_face = face
		w.rearming = true
		if "story_hover" in w:
			# (down onto the bay, not hovering over it: THE SEAWALL's rear job holds its post 18 m up off the beach, and that height
			# went to the supply with it: in over the bay at 18 m, never in it (a bay takes a machine on its feet), it stood there
			# till the claim ran out, back to the beach, and again a minute later (list item 24). The line's posts put it back up.)
			w.story_hover = 0.0

	static func back(w, why := "") -> void:
		var e: Dictionary = out.get(w, {})
		if e.is_empty():
			return
		out.erase(w)
		if is_instance_valid(w):
			var at: Vector3 = e["at"]
			if w.story_post == Vector3.INF or FlightNav.flat(w.story_post, at) < 1.0:
				w.story_post = e["post"]  # (unless the story gave her a new post meanwhile: that one stands)
				w.story_face = float(e["face"])
			w.rearming = false
		if why != "":
			LogBatch.out("REARM %.1f %s back to %s (%s)" % [FlightNav.clock, w.callsign if is_instance_valid(w) else "?",
				"its post" if e["post"] != Vector3.INF else "the flight", why])

	static func is_out(w, by := "") -> bool:
		return out.has(w) and (by == "" or String(out[w]["by"]) == by)

	## The wingmen out to `by` (a supply's name).
	static func of(by: String) -> Array:
		var r: Array = []
		for w in out:
			if is_instance_valid(w) and String(out[w]["by"]) == by:
				r.append(w)
		return r

	## Once a second (any supply's tick): the dead or vanished dropped, anyone out over TIMEOUT s sent back; anyone
	## whose supply the BETA have reached (HERD_N+ within HERD_R of it: KillDoctrine's herd) sent back and not sent
	## to one again for HOT_T s (a wingman on her legs at a canister in the herd was the FAIR DEATH AUDIT's cheese).
	static func tick() -> void:
		for w in out.keys():
			if not is_instance_valid(w) or not w.alive:
				out.erase(w)
			elif FlightNav.clock - float(out[w]["t"]) > float(out[w].get("allow", TIMEOUT)):
				back(w, "timeout")
			elif in_herd(out[w]["at"]):
				_hot[w] = FlightNav.clock + HOT_T
				back(w, "the BETA are on the supply")

	const HOT_T := 20.0
	static var _hot := {}

	static func in_herd(at: Vector3) -> bool:
		if Game.swarm == null:
			return false
		var n := 0
		for c in Game.swarm.near(at, KillDoctrine.HERD_R):
			if Swarm.balive(c) and Swarm.bkind(c) != "laser":
				n += 1
				if n >= KillDoctrine.HERD_N:
					return true
		return false

	## A new mission: nobody's out.
	static func reset() -> void:
		out.clear()
		_hot.clear()


# --- THE PATH AUDIT and THE SLOW AUDIT (the Developer 2026-10-25 #11: no angular waypoints, no slowing down) ---

## Tests (on in every automated run, "--flight-audit" otherwise). At the end of the run (Story._exit_tree):
##   PATH AUDIT PASS / FAIL: every route a flight lead is given (path_check: Story's lead path, built by
##     FlightPlan.route) has no turn tighter than PA_A allows at the speed it's built for (radius v^2 / PA_A,
##     FlightPlan.min_radius: a kink between two legs is a radius of ~0), stops aside; and every flown point
##     (Flown, all of them: the player's flight's lead, the other flight's, the relief's, an element's, the
##     reinforcements') at NOE over FA_V never turns harder than PA_A sustained over FA_DT s (a snap round onto a
##     waypoint behind her, a hairpin).
##   SLOW AUDIT PASS / FAIL: no flown point at NOE slower than SLOW_V with BETA in reach (beta_near: HOT_N+ within
##     HOT_R, now or under her path) for more than SLOW_LIMIT s at a stretch. Slower only in clear airspace.
const LOOP_DEG := 300.0  # a leg whose net heading change is over this is a loop (THE LOOP AUDIT)
const PA_A := 40.0  # m/s^2 (~4 g): the hardest turn a route may ask for, or a lead may fly, at speed
const FA_V := 60.0  # m/s: the flown turns count above this (at NOE)
const FA_DT := 0.5  # s between the flown samples
const SLOW_V := 100.0
const FOLLOW_D := 200.0  # m off her own route (the one shown)...
const FOLLOW_S := 5.0  # ...for this long at a stretch: THE FOLLOW AUDIT fails
const SLOW_LIMIT := 2.0
static var audit_on := false  # (audit_reset: Game.automated() or --flight-audit)
static var _pa := {"n": 0, "worst": INF, "worst_need": 0.0, "fails": 0, "tag": ""}


# THE FOLLOW AUDIT's wing half (MISSION_RULES 1.4: the wing flies the path that's shown, no lagging or wandering):
# an AI wingman of the player's flight on a follow stretch, flying (not down, pinned, off to a supply), more than
# WING_LAG_D m from her lead for more than WING_LAG_S s at a stretch. Story._route_audits feeds it.
const WING_LAG_D := 900.0
const WING_LAG_S := 15.0
static var _fw := {"fails": 0, "worst": 0.0, "who": ""}
static var _wl := {}
static var _wd := {}  # callsign -> her distance from the lead at the last sample
const WING_CLOSE_V := 20.0  # m/s she's closing on her lead at, at least: catching up, not lagging


static func wing_sample(step: float, members: Dictionary, ld, follow: bool) -> void:
	if not audit_on:
		return
	for cs in members:
		var wm = members[cs]
		var on: bool = follow and ld.noe and wm.alive and wm.phase == "mech" and not wm.downed and not wm.pinned and not wm.rearming and String(wm.get("panic")) == ""  # (one breaking off in a panic or retreating hurt: the wingman's own rules)
		var dd := flat(wm.pos, ld.pos)
		var closing: bool = _wd.has(cs) and float(_wd[cs]) - dd > WING_CLOSE_V * step  # (catching up after a split: not lagging)
		_wd[cs] = dd
		if on and dd > WING_LAG_D and not closing:
			_wl[cs] = float(_wl.get(cs, 0.0)) + step
			if float(_wl[cs]) > float(_fw["worst"]):
				_fw["worst"] = _wl[cs]
				_fw["who"] = "%s %.0f m behind at t %.1f" % [cs, flat(wm.pos, ld.pos), clock]
			if float(_wl[cs]) > WING_LAG_S and float(_wl[cs]) - step <= WING_LAG_S:
				_fw["fails"] = int(_fw["fails"]) + 1
				LogBatch.out("STORY %.1f follow audit: wingman %s %.0f m from the lead for %.0f s on a follow stretch" % [clock, cs, flat(wm.pos, ld.pos), _wl[cs]])
		else:
			_wl[cs] = 0.0


static func _fw_text() -> String:
	return "the wing furthest off its lead (over %.0f m) %.1f s at a stretch%s (limit %.0f s)" % [WING_LAG_D, float(_fw["worst"]),
		(" (%s)" % _fw["who"]) if String(_fw["who"]) != "" else "", WING_LAG_S]


# THE PLACE AUDIT (MISSION_RULES 1.3 / 1.4 / 1.5): a waypoint on a BETA group sits on that group's living BETA (within
# PLACE_Z m of where they really are, not the formation's empty centre); it never points at a group that's all dead
# (for more than PLACE_S s: the beat moves on at once); and the route the player sees (the flight plan) goes through
# the very point the AI lead is flying to (within PLACE_HUD m). Story._route_audits feeds it twice a second.
const PLACE_Z := 450.0
const PLACE_HUD := 150.0
const PLACE_S := 6.0
## (the Developer 2026-10-26 08-15-26 #2, "waypoint here is pointing nowhere near the marker for the Laser-class
## (tracked)": the lead's own point on a Laser-class beat, her leg's "to", within PLACE_MARK m of the HUD's marker for
## the tracked area / the revealed group, the one point every system reads: Story._wp_to_tick)
const PLACE_MARK := 300.0
static var _pl := {}


static func place_sample(step: float, tag: String, group: bool, wp: Vector3, live_n: int, live_c: Vector3, hud_off: float, mark_off := INF) -> void:
	if not audit_on:
		return
	var off_g := flat(wp, live_c) if live_n > 0 else 0.0
	var checks := [["dead", group and live_n == 0, "the waypoint on a group with nobody left alive"],
		["off", group and live_n > 0 and off_g > PLACE_Z, "the waypoint %.0f m from its group's living BETA" % off_g],
		["hud", hud_off < INF and hud_off > PLACE_HUD, "the plan shown %.0f m from the lead's point" % (hud_off if hud_off < INF else 0.0)],
		["mark", mark_off < INF and mark_off > PLACE_MARK, "the lead's waypoint %.0f m from the HUD's Laser-class marker" % (mark_off if mark_off < INF else 0.0)]]
	if mark_off < INF:
		_pl["mark_n"] = int(_pl.get("mark_n", 0)) + 1
		_pl["mark_max"] = maxf(float(_pl.get("mark_max", 0.0)), mark_off)
	_pl["n"] = int(_pl.get("n", 0)) + 1
	for c in checks:
		var k: String = c[0]
		if bool(c[1]):
			_pl[k] = float(_pl.get(k, 0.0)) + step
			if float(_pl[k]) > float(_pl.get(k + "_w", 0.0)):
				_pl[k + "_w"] = _pl[k]
				_pl[k + "_t"] = "%s, %s, t %.1f" % [c[2], tag, clock]
			if float(_pl[k]) > PLACE_S and float(_pl[k]) - step <= PLACE_S:
				_pl[k + "_f"] = int(_pl.get(k + "_f", 0)) + 1
				LogBatch.out("STORY %.1f place audit: %s (%s), %.0f s" % [clock, c[2], tag, _pl[k]])
		else:
			_pl[k] = 0.0


## A target plan's PLACE (FlightRoute, the lead mode "plan"; every frame it's flown): its end (built_end) within
## PLACE_PLAN_D m of where it should be now (live: the target, or the post off it; INF: gone), for no more than
## PLACE_PLAN_S s at a stretch; and a dead target's waypoint gone within PLACE_DEAD_S s.
const PLACE_PLAN_D := 150.0
const PLACE_PLAN_S := 3.0
const PLACE_DEAD_S := 2.0


static func place_plan_sample(dt: float, tag: String, built_end: Vector3, live: Vector3, dead: bool) -> void:
	if not audit_on:
		return
	var off := INF if live == Vector3.INF or live.is_equal_approx(Vector3.ZERO) else flat(live, built_end)
	for c in [["plan", off > PLACE_PLAN_D, PLACE_PLAN_S, ("the plan's end %.0f m off its target" % off) if off < INF else "the plan's end on nothing"],
			["gone", dead, PLACE_DEAD_S, "the waypoint still up on a dead target"]]:
		var k: String = c[0]
		if bool(c[1]):
			_pl[k] = float(_pl.get(k, 0.0)) + dt
			if float(_pl[k]) > float(_pl.get(k + "_w", 0.0)):
				_pl[k + "_w"] = _pl[k]
				_pl[k + "_t"] = "%s, %s, t %.1f" % [c[3], tag, clock]
			if float(_pl[k]) > float(c[2]) and float(_pl[k]) - dt <= float(c[2]):
				_pl[k + "_f"] = int(_pl.get(k + "_f", 0)) + 1
				LogBatch.out("STORY %.1f place audit: %s (%s), %.1f s" % [clock, c[3], tag, _pl[k]])
		else:
			_pl[k] = 0.0


static func _place_text() -> String:
	var fails := int(_pl.get("dead_f", 0)) + int(_pl.get("off_f", 0)) + int(_pl.get("hud_f", 0)) + int(_pl.get("plan_f", 0)) + int(_pl.get("gone_f", 0)) + int(_pl.get("mark_f", 0))
	var worst := PackedStringArray()
	for k in ["dead", "off", "hud", "plan", "gone", "mark"]:
		if float(_pl.get(k + "_w", 0.0)) > 0.0:
			worst.append("%s %.1f s (%s)" % [k, float(_pl[k + "_w"]), _pl.get(k + "_t", "")])
	return "PLACE AUDIT %s: waypoints on a dead group / off its living BETA (over %.0f m) / the plan shown off the lead's point (over %.0f m) / the lead's waypoint off the HUD's Laser-class marker (over %.0f m) for more than %.0f s: %d times; worst %s; %d samples (%d on a Laser-class beat, the lead's point at most %.0f m off the marker)" % [
		"PASS" if fails == 0 else "FAIL", PLACE_Z, PLACE_HUD, PLACE_MARK, PLACE_S, fails, ", ".join(worst) if not worst.is_empty() else "none", int(_pl.get("n", 0)),
		int(_pl.get("mark_n", 0)), float(_pl.get("mark_max", 0.0))]


# THE WAYPOINT AUDIT (the Developer 2026-10-26: "check the waypoints are sensible: no back-and-forth zig-zagging when
# the Laser-class are plainly ahead in sight"). Story._route_audits feeds it twice a second with the lead, the beat's
# waypoint (the one the HUD marks and the plan ends on), what it's on (its key: the spec and, for a Laser-class point,
# the group it picked) and the living Laser-class groups. It fails:
#   ZIGZAG   the waypoint's bearing from the lead swings over ZZ_DEG and comes back within ZZ_BACK of where it was,
#            within ZZ_S s or ZZ_D m flown, in one beat (a new beat's waypoint is the mission moving on);
#   JUMPS    the waypoint changes target more than WJ_N times in WJ_S s;
#   AWAY     on a hunt beat, a revealed (or plainly visible: within WV_D m) Laser-class group sits in front of her
#            (within WA_DEG of her heading) and within reach (WR_D m) while the waypoint is on none of them and points
#            over WA_OFF degrees off it, for over WA_S s at a stretch (flying away from or across the obvious target).
# The bearing counts only with the waypoint over WZ_NEAR m off (close in, the bearing swings as she passes it).
const ZZ_DEG := 60.0
const ZZ_BACK := 35.0
const ZZ_S := 25.0
const ZZ_D := 2500.0
const WZ_NEAR := 700.0
const WJ_N := 4
const WJ_S := 60.0
const WA_DEG := 45.0
const WA_OFF := 70.0
const WR_D := 3500.0
const WV_D := 2000.0
const WA_S := 6.0
const WP_MOVE := 400.0  # m the waypoint may move between samples and still be on the same target (a group marching)
static var _wpa := {}
static var wp_orbiting := false  # (Story: the lead is orbiting the plan's end (FlightRoute "orbit", the kill doctrine's strike runs): the bearing to it swings round every lap by design, not a zig-zag)


## groups: [{pos, revealed, blob}] the living Laser-class groups; hunt: the beat hunts them (its waypoint "lasers:" /
## "tracked:").
static func waypoint_sample(step: float, tag: String, lead_pos: Vector3, lead_vel: Vector3, wp: Vector3, key: String, hunt: bool, groups: Array) -> void:
	if not audit_on or wp == Vector3.INF:
		return
	var a := _wpa
	a["n"] = int(a.get("n", 0)) + 1
	a["flown"] = float(a.get("flown", 0.0)) + Vector2(lead_vel.x, lead_vel.z).length() * step
	var rel := Vector2(wp.x - lead_pos.x, wp.z - lead_pos.z)
	# JUMPS: a new target (its key changed, or the point leapt)
	var lw = a.get("last_wp", null)
	var lk := String(a.get("last_key", ""))
	# (a flap, not progress: in the same beat, off a target that's still there: a herd with living Laser-class
	# left for another, or for the tracked area; a new beat, a herd killed, the area handing over to the first herd
	# revealed are the mission moving on)
	var flap := false
	if lw != null and lk != key and String(a.get("last_tag", "")) == tag:
		if lk.contains("@herd "):
			var ob := int(lk.get_slice("@herd ", 1))
			for g in groups:
				if int(g["blob"]) == ob:
					flap = true
		elif not lk.ends_with("@area"):
			flap = true
	a["last_tag"] = tag
	if lw != null and lk != key and not flap and int(a.get("moves_logged", 0)) < 60:
		a["moves_logged"] = int(a.get("moves_logged", 0)) + 1
		LogBatch.out("STORY %.1f waypoint audit: the waypoint moves on to %s (from %s, %.0f m, %s)" % [clock, key, lk, flat(lw, wp), tag])
	if lw != null and (flap or (lk == key and flat(lw, wp) > WP_MOVE * maxf(step / 0.5, 1.0))):
		var js: Array = a.get("jumps", [])
		js.append(clock)
		while not js.is_empty() and clock - float(js[0]) > WJ_S:
			js.pop_front()
		a["jumps"] = js
		a["jumps_max"] = maxi(int(a.get("jumps_max", 0)), js.size())
		if js.size() > WJ_N and not bool(a.get("jumps_on", false)):
			a["jumps_on"] = true
			a["jumps_f"] = int(a.get("jumps_f", 0)) + 1
			_wpa_note("the waypoint changed target %d times in %.0f s (%s -> %s, %s, t %.1f)" % [js.size(), WJ_S, String(a.get("last_key", "")), key, tag, clock])
		elif js.size() <= WJ_N:
			a["jumps_on"] = false
		if int(a.get("jumps_logged", 0)) < 60:
			a["jumps_logged"] = int(a.get("jumps_logged", 0)) + 1
			LogBatch.out("STORY %.1f waypoint audit: the waypoint moves to %s (from %s, %.0f m, %s)" % [clock, key, String(a.get("last_key", "")), flat(lw, wp), tag])
	a["last_wp"] = wp
	a["last_key"] = key
	# ZIGZAG: the bearing to the waypoint swings ZZ_DEG+ and comes back
	if wp_orbiting:
		a.erase("bear")
		a.erase("swing")
	elif rel.length() > WZ_NEAR:
		var b := rad_to_deg(atan2(rel.x, -rel.y))
		if a.has("bear"):
			var sw := absf(wrapf(b - float(a["bear"]), -180.0, 180.0))
			if sw > ZZ_DEG:
				var prev = a.get("swing", null)
				# (in one beat: a new beat's waypoint, the mission moving on, is never a zig-zag)
				var recent: bool = prev is Array and String(prev[3]) == tag and (clock - float(prev[1]) <= ZZ_S or float(a["flown"]) - float(prev[2]) <= ZZ_D)
				if recent and absf(wrapf(b - float(prev[0]), -180.0, 180.0)) < ZZ_BACK:
					a["zz_f"] = int(a.get("zz_f", 0)) + 1
					_wpa_note("the waypoint swung %.0f° and back within %.0f s (%s, t %.1f)" % [sw, clock - float(prev[1]), tag, clock])
					a.erase("swing")
				else:
					a["swing"] = [float(a["bear"]), clock, float(a["flown"]), tag]
		a["bear"] = b
	# AWAY: a Laser-class group plainly ahead, the waypoint off it
	var why := ""
	var hv := Vector2(lead_vel.x, lead_vel.z)
	if hunt and hv.length() > 30.0 and rel.length() > 1.0:
		var hd := hv.normalized()
		var on_one := false
		for g in groups:
			if flat(g["pos"], wp) < WZ_NEAR:
				on_one = true
		if not on_one:
			for g in groups:
				var c: Vector3 = g["pos"]
				var gr := Vector2(c.x - lead_pos.x, c.z - lead_pos.z)
				var gd := gr.length()
				if gd < 1.0 or gd > WR_D or not (bool(g["revealed"]) or gd < WV_D):
					continue
				if absf(rad_to_deg(hd.angle_to(gr))) > WA_DEG:
					continue
				var off := absf(rad_to_deg(rel.angle_to(gr)))
				if off > WA_OFF:
					why = "a Laser-class group (blob %d, %s) %.0f m ahead, the waypoint (%s) %.0f° off it" % [int(g["blob"]), "revealed" if bool(g["revealed"]) else "in sight", gd, key, off]
					break
	if why != "":
		a["away"] = float(a.get("away", 0.0)) + step
		if float(a["away"]) > float(a.get("away_w", 0.0)):
			a["away_w"] = a["away"]
			a["away_t"] = "%s, %s, t %.1f" % [why, tag, clock]
		if float(a["away"]) > WA_S and float(a["away"]) - step <= WA_S:
			a["away_f"] = int(a.get("away_f", 0)) + 1
			_wpa_note("%s for %.0f s (%s, t %.1f)" % [why, a["away"], tag, clock])
	else:
		a["away"] = 0.0


static func _wpa_note(text: String) -> void:
	var nl: Array = _wpa.get("notes", [])
	if nl.size() < 8:
		nl.append(text)
	_wpa["notes"] = nl
	LogBatch.out("STORY %.1f waypoint audit: %s" % [clock, text])


static func _waypoint_text() -> String:
	var a := _wpa
	var fails := int(a.get("zz_f", 0)) + int(a.get("jumps_f", 0)) + int(a.get("away_f", 0))
	return "WAYPOINT AUDIT %s: zig-zags (the waypoint %.0f°+ off and back within %.0f s / %.0f m) %d; target changes at most %d in %.0f s (limit %d), %d times over; off a Laser-class group plainly ahead (within %.0f m, %.0f° of her heading) at most %.1f s%s (limit %.0f s), %d times; %d samples%s" % [
		"PASS" if fails == 0 else "FAIL", ZZ_DEG, ZZ_S, ZZ_D, int(a.get("zz_f", 0)), int(a.get("jumps_max", 0)), WJ_S, WJ_N, int(a.get("jumps_f", 0)), WR_D, WA_DEG,
		float(a.get("away_w", 0.0)), (" (%s)" % a.get("away_t", "")) if float(a.get("away_w", 0.0)) > 0.0 else "", WA_S, int(a.get("away_f", 0)), int(a.get("n", 0)),
		(": " + "; ".join(a.get("notes", []))) if fails > 0 else ""]


## A new mission: the flown points and the path audit start over (Story.setup).
static func audit_reset() -> void:
	_fw = {"fails": 0, "worst": 0.0, "who": ""}
	_wl = {}
	_wd = {}
	_pl = {}
	_wpa = {}
	audit_on = (Game.automated() and not "--no-flight-audit" in OS.get_cmdline_user_args()) or "--flight-audit" in OS.get_cmdline_user_args()  # (--no-flight-audit: a perf run timed as a player's, 0.5-1.5 ms of audits every half second off)
	all.clear()
	_pa = {"n": 0, "worst": INF, "worst_need": 0.0, "fails": 0, "tag": ""}
	FlightPlan.rings_bad_s = 0.0


## A route handed to a flight lead (FlightPlan.route's points as she'll fly them): its tightest turn against the
## radius its speed needs. head: her flat velocity at its start (a kink off it counts); stops: dense indices of its
## stops (she's at a standstill there).
static func path_check(prefix: String, tag: String, pts: Array, head: Vector2, speed: float, stops := PackedInt32Array(), marks := PackedInt32Array()) -> void:
	if not audit_on or pts.size() < 2:
		return
	# THE LOOP AUDIT: no leg of it turns round on itself (a net heading change over LOOP_DEG between two turn points)
	var lt := FlightPlan.max_leg_turn(pts, marks)
	_pa["loop_max"] = maxf(float(_pa.get("loop_max", 0.0)), lt)
	if lt > LOOP_DEG:
		_pa["loops"] = int(_pa.get("loops", 0)) + 1
		if int(_pa["loops"]) <= 6:
			LogBatch.out("%s %.1f loop audit: %s's route loops %.0f° in one leg" % [prefix, clock, tag, lt])
	var need := minf(speed * speed / PA_A, FlightPlan.TURN_R * 0.95)
	var mr: Array = FlightPlan.min_radius(pts, head if head.length() >= FlightPlan.HEAD_MIN_V else Vector2.ZERO, stops)
	_pa["n"] = int(_pa["n"]) + 1
	if float(_pa["worst_need"]) <= 0.0 or float(mr[0]) / maxf(need, 1.0) < float(_pa["worst"]) / maxf(float(_pa["worst_need"]), 1.0):
		_pa["worst"] = float(mr[0])
		_pa["worst_need"] = need
		_pa["tag"] = tag
	if float(mr[0]) < need:
		_pa["fails"] = int(_pa["fails"]) + 1
		if int(_pa["fails"]) <= 12:
			var q = pts[maxi(int(mr[1]), 0)]
			LogBatch.out("%s %.1f path audit: %s's route has a turn of radius %.0f m at (%.0f, %.0f), point %d of %d (needs %.0f m at %.0f m/s)" % [prefix, clock,
				tag, float(mr[0]), q.x, q.z if q is Vector3 else q.y, int(mr[1]), pts.size(), need, speed])
			var near := PackedStringArray()
			for i in range(maxi(int(mr[1]) - 2, 0), mini(int(mr[1]) + 3, pts.size())):
				near.append("%.0f,%.0f" % [pts[i].x, pts[i].z if pts[i] is Vector3 else pts[i].y])
			LogBatch.out("%s %.1f path audit: there: head (%.0f, %.0f), points %s" % [prefix, clock, head.x, head.y, "; ".join(near)])


## Every frame (Story.update): each flown point's samples.
static func audit_all(dt: float) -> void:
	if not audit_on:
		return
	for nv in all:
		if nv != null and nv.lead != null:
			nv.flown.sample(dt, nv)


## The verdict lines ("" when they never ran).
static func flown_report() -> String:
	if not audit_on:
		return ""
	var worst_a := 0.0
	var worst_a_who := ""
	var slow := 0.0
	var slow_who := ""
	var n := 0
	var pts := 0
	var offw := 0.0
	var offm := 0.0
	var off_who := ""
	for nv in all:
		if nv == null:
			continue
		var f: Flown = nv.flown
		n += f.n
		pts += 1 if f.n > 0 else 0
		offm = maxf(offm, f.off_max_all)
		if f.off_worst > offw:
			offw = f.off_worst
			off_who = "%s %s, %s" % [nv.prefix, nv.who, f.off_tag]
		if f.worst_a > worst_a:
			worst_a = f.worst_a
			worst_a_who = "%s %s, %s" % [nv.prefix, nv.who, f.worst_a_tag]
		if f.slow_worst > slow:
			slow = f.slow_worst
			slow_who = "%s %s, %s" % [nv.prefix, nv.who, f.slow_tag]
	if n <= 0:
		return ""
	var pr := float(_pa["worst"])
	var path_ok := int(_pa["fails"]) == 0 and worst_a <= PA_A
	var out := "PATH AUDIT %s: %d routes given, %d with a turn too tight for their speed (tightest %s m, needed %.0f m%s); flown turns at most %.1f m/s^2 (%.1f g) at NOE over %.0f m/s%s (limit %.0f m/s^2), %d samples of %d flown points" % [
		"PASS" if path_ok else "FAIL", int(_pa["n"]), int(_pa["fails"]), ("%.0f" % pr) if pr < INF else "-", float(_pa["worst_need"]),
		(", %s" % _pa["tag"]) if String(_pa["tag"]) != "" else "", worst_a, worst_a / 9.81, FA_V, (" (%s)" % worst_a_who) if worst_a_who != "" else "", PA_A, n, pts]
	out += "\nSLOW AUDIT %s: a flight lead at NOE under %.0f m/s with BETA in reach (%d+ within %.0f m, or under her path) at most %.1f s at a stretch%s (limit %.1f s)" % [
		"PASS" if slow <= SLOW_LIMIT else "FAIL", SLOW_V, HOT_N, HOT_R, slow, (" (%s)" % slow_who) if slow_who != "" else "", SLOW_LIMIT]
	out += "\nFOLLOW AUDIT %s: a flight lead more than %.0f m off her own route (the one shown) at most %.1f s at a stretch%s (limit %.1f s), the furthest off %.0f m; %s" % [
		"PASS" if offw <= FOLLOW_S and int(_fw["fails"]) == 0 else "FAIL", FOLLOW_D, offw, (" (%s)" % off_who) if off_who != "" else "", FOLLOW_S, offm, _fw_text()]
	out += "\n" + _place_text()
	out += "\n" + _waypoint_text()
	out += "\nLOOP AUDIT %s: %d routes with a leg that loops (net turn over %.0f°; the most any leg turned %.0f°); circles drawn on the ground outside a hold %.1f s" % [
		"PASS" if int(_pa.get("loops", 0)) == 0 and FlightPlan.rings_bad_s <= 0.0 else "FAIL", int(_pa.get("loops", 0)), LOOP_DEG, float(_pa.get("loop_max", 0.0)), FlightPlan.rings_bad_s]
	return out


## One flown point's audit samples (FlightNav.flown).
class Flown:
	var n := 0
	var _t := 0.0
	var _v := Vector2.ZERO
	var _pos := Vector3.INF
	var _noe := false
	var worst_a := 0.0
	var worst_a_tag := ""
	var slow_run := 0.0
	var slow_worst := 0.0
	var slow_tag := ""
	var off_run := 0.0
	var off_worst := 0.0
	var off_max := 0.0
	var off_max_all := 0.0
	var off_tag := ""

	func sample(dt: float, nv) -> void:
		var ld = nv.lead
		_t += dt
		if _t < FlightNav.FA_DT:
			return
		var step := _t
		_t = 0.0
		var v := Vector2(ld.vel.x, ld.vel.z)
		var alive: bool = ld.alive
		var noe: bool = ld.noe
		var moved := FlightNav.flat(ld.pos, _pos) if _pos != Vector3.INF else 0.0
		var jumped := _pos != Vector3.INF and moved > maxf(v.length(), _v.length()) * step * 1.6 + 30.0  # (put somewhere: a scene's start, a respawn)
		# (a point nobody's flying this frame (an element with no job: left where it was, its last velocity on it) isn't
		# a flight going slow: only a point that moves as its velocity says counts)
		if _pos != Vector3.INF and v.length() > 5.0 and moved < v.length() * step * 0.3:
			jumped = true
		n += 1
		# the flown turn: the heading change over the step at speed
		if alive and noe and _noe and not jumped and v.length() > FlightNav.FA_V and _v.length() > FlightNav.FA_V:
			var a := absf(_v.angle_to(v)) / step * minf(v.length(), _v.length())
			if a > worst_a:
				worst_a = a
				worst_a_tag = "%.0f m/s at (%.0f, %.0f), t %.1f" % [v.length(), ld.pos.x, ld.pos.z, FlightNav.clock]
				if a > FlightNav.PA_A and nv.log:
					LogBatch.out("%s %.1f path audit: %s turned %.1f m/s^2 (%.1f g) at %.0f m/s at (%.0f, %.0f)" % [nv.prefix, FlightNav.clock, nv.who, a, a / 9.81, v.length(), ld.pos.x, ld.pos.z])
		# BETA in reach (its own look, not the guard's: what's there, whatever the layer thinks)
		var hot: bool = alive and noe and FlightNav.beta_near(ld.pos, ld.vel)
		# (picking up at full power off the legs or a standstill isn't slowing down: only a lead that stays slow counts)
		var climbing_out := v.length() > _v.length() + 10.0
		if hot and not jumped and v.length() < FlightNav.SLOW_V and not climbing_out:
			slow_run += step
			if slow_run > slow_worst:
				slow_worst = slow_run
				slow_tag = "%.0f m/s at (%.0f, %.0f), t %.1f" % [v.length(), ld.pos.x, ld.pos.z, FlightNav.clock]
				if slow_run > FlightNav.SLOW_LIMIT and slow_run - step <= FlightNav.SLOW_LIMIT and nv.log:
					LogBatch.out("%s %.1f slow audit: %s at %.0f m/s with BETA in reach for %.1f s at (%.0f, %.0f)" % [nv.prefix, FlightNav.clock, nv.who, v.length(), slow_run, ld.pos.x, ld.pos.z])
		else:
			slow_run = 0.0
		# off her own route (the one she was given, the one shown: nv.off_route, INF when she isn't flying one)
		var off: float = nv.off_route
		if alive and off < INF:
			off_max_all = maxf(off_max_all, off)
		if alive and off < INF and off > FlightNav.FOLLOW_D and not jumped:
			off_run += step
			off_max = maxf(off_max, off)
			if off_run > off_worst:
				off_worst = off_run
				off_tag = "%.0f m off at (%.0f, %.0f), t %.1f" % [off, ld.pos.x, ld.pos.z, FlightNav.clock]
				if off_run > FlightNav.FOLLOW_S and off_run - step <= FlightNav.FOLLOW_S and nv.log:
					LogBatch.out("%s %.1f follow audit: %s %.0f m off her route for %.1f s at (%.0f, %.0f)" % [nv.prefix, FlightNav.clock, nv.who, off, off_run, ld.pos.x, ld.pos.z])
		else:
			off_run = 0.0
		_v = v
		_pos = ld.pos
		_noe = noe


# --- THE HERD AUDIT ---

## Tests (on in every automated run; HERD AUDIT PASS / FAIL at the end, report()): no AI wingman of the flight
## idles (flat speed under HA_V) with HA_N+ BETA within HA_R of her on a follow stretch (the flight's mode, not a
## fight) for more than HA_LIMIT s at a stretch; and the lead flying a route at speed (over 60 m/s) never turns
## harder than HA_G_LIMIT g sustained over a second (the corners bounded: the Developer 2026-10-23 #2).
class Audit:
	const HA_V := 12.0
	const HA_N := 15
	const HA_R := 120.0
	const HA_LIMIT := 4.0
	const HA_G_LIMIT := 5.0
	var on := Game.automated() or "--herd-audit" in OS.get_cmdline_user_args()
	var log := true
	var prefix := "STORY"
	var _t := 0.0
	var n := 0
	var _run := {}  # callsign -> s idle over a herd so far, this stretch
	var worst := {}
	var g := 0.0
	var _yaw := INF
	var _yaw_t := 0.0
	var _v := 0.0

	## Every frame. lead: the flight's lead; route_fast: she's flying a route (her turns count); members:
	## callsign -> Wingman; follow: the flight's on a follow stretch now; tag: the beat (the log).
	func sample(dt: float, lead, route_fast: bool, members: Dictionary, follow: bool, tag: String, detail: Callable = Callable()) -> void:
		var swarm: Swarm = Game.swarm
		if not on or swarm == null:
			return
		_t += dt
		_yaw_t += dt
		var lv := Vector2(lead.vel.x, lead.vel.z)
		if _yaw_t >= 1.0:
			var yw := atan2(-lv.x, -lv.y) if lv.length() > 1.0 else INF
			if _yaw != INF and yw != INF and route_fast and lv.length() > 60.0 and _v > 60.0:
				var gg := absf(angle_difference(_yaw, yw)) / _yaw_t * minf(lv.length(), _v) / 9.81
				if gg > g:
					g = gg
					if gg > HA_G_LIMIT and log:
						LogBatch.out("%s %.1f herd audit: the lead turned %.1f g at %.0f m/s (%s)" % [prefix, FlightNav._now(), gg, lv.length(), tag])
			_yaw = yw
			_v = lv.length()
			_yaw_t = 0.0
		if _t < 0.5:
			return
		var step := _t
		_t = 0.0
		n += 1
		for cs in members:
			var wm = members[cs]
			var idle_over := false
			if follow and wm.alive and wm.phase == "mech" and not wm.downed and not wm.pinned and Vector2(wm.vel.x, wm.vel.z).length() < HA_V:
				idle_over = swarm.near_all(wm.pos, HA_R)[0] >= HA_N
			if idle_over:
				_run[cs] = float(_run.get(cs, 0.0)) + step
				if float(_run[cs]) > float(worst.get(cs, 0.0)):
					worst[cs] = _run[cs]
					if float(_run[cs]) > HA_LIMIT and float(_run[cs]) - step <= HA_LIMIT and log:
						LogBatch.out("%s %.1f herd audit: %s idle over a herd %.1f s (%s, %d BETA within %.0f m%s)" % [prefix, FlightNav._now(), cs, _run[cs], tag,
							swarm.near_all(wm.pos, HA_R)[0], HA_R, ("; " + String(detail.call(wm))) if detail.is_valid() else ""])
			else:
				_run[cs] = 0.0
			# THE DRY AUDIT (Wingman's DRY RULE): any beat, a dry wingman (no rounds) standing on the ground among
			# BETA (DA_N+ within HA_R), not on her way to a supply nor at it, not down: never more than HA_LIMIT s.
			var dry_idle := false
			if wm.alive and wm.phase == "mech" and not wm.downed and not wm.pinned and wm.has_method("dry") and wm.dry() and not wm.rearming \
					and float(wm.agl) < 4.0 and Vector2(wm.vel.x, wm.vel.z).length() < HA_V:
				dry_idle = swarm.near_all(wm.pos, HA_R)[0] >= DA_N
			if wm.alive and wm.has_method("dry") and wm.dry():
				dry_seen[cs] = true
			if dry_idle:
				_dry_run[cs] = float(_dry_run.get(cs, 0.0)) + step
				if float(_dry_run[cs]) > float(dry_worst.get(cs, 0.0)):
					dry_worst[cs] = _dry_run[cs]
					if float(_dry_run[cs]) > HA_LIMIT and float(_dry_run[cs]) - step <= HA_LIMIT and log:
						LogBatch.out("%s %.1f dry audit: %s dry and standing among BETA %.1f s (%s, %d within %.0f m, agl %.1f)" % [prefix, FlightNav._now(), cs, _dry_run[cs], tag,
							swarm.near_all(wm.pos, HA_R)[0], HA_R, float(wm.agl)])
			else:
				_dry_run[cs] = 0.0

	const DA_N := 5
	var _dry_run := {}
	var dry_worst := {}
	var dry_seen := {}  # callsign -> true: ran dry at some point (the verdict says who)

	## The dry audit's verdict ("" when it never ran).
	func dry_report() -> String:
		if not on or n <= 0:
			return ""
		var worst_cs := ""
		var w := 0.0
		for cs in dry_worst:
			if float(dry_worst[cs]) > w:
				w = float(dry_worst[cs])
				worst_cs = String(cs)
		return "DRY AUDIT %s: a dry AI wingman standing on the ground with %d+ BETA within %.0f m at most %.1f s%s (limit %.0f s); ran dry: %s" % [
			"PASS" if w <= HA_LIMIT else "FAIL", DA_N, HA_R, w, (" (%s)" % worst_cs) if worst_cs != "" else "", HA_LIMIT,
			", ".join(PackedStringArray(dry_seen.keys().map(func(k): return str(k)))) if not dry_seen.is_empty() else "nobody"]

	## THE LEAD'S PACE (the Developer 2026-10-24 #3, "WHY ARE WE SLOWING DOWN AGAIN"): the lead crawling (under
	## PACE_V) while still over PACE_D m from where she's going (a leg's end, a ring's post), not holding and with no
	## reason given (her `why`: Story._lead_why, the HUD's), for over PACE_LIMIT s at a stretch is a FAIL. Every frame.
	## leg_v: a route leg's own pace as the mission wrote it; one set under PACE_V is slow on purpose (THE MINAMIDA
	## LINE's walk along the line at 45 m/s, Major Oba on the radio): flying it is her reason, and only under
	## PACE_LEG_K of it is a crawl. A ring's shuffle isn't passed (from 1 km out it's still a crawl).
	const PACE_V := 50.0
	const PACE_D := 500.0
	const PACE_LIMIT := 6.0
	const PACE_LEG_K := 0.8
	var crawl := 0.0
	var crawl_worst := 0.0
	var crawl_tag := ""
	var pace_n := 0

	func pace(dt: float, lead, dist: float, why: String, going: bool, tag: String, leg_v: float = INF) -> void:
		if not on:
			return
		pace_n += 1
		var v := Vector2(lead.vel.x, lead.vel.z).length()
		if going and why == "" and dist > PACE_D and v < minf(PACE_V, leg_v * PACE_LEG_K):
			crawl += dt
			if crawl > crawl_worst:
				crawl_worst = crawl
				crawl_tag = tag
				if crawl > PACE_LIMIT and crawl - dt <= PACE_LIMIT and log:
					LogBatch.out("%s %.1f pace audit: the lead crawling at %.0f m/s %.0f m from where she's going, no reason given, %.1f s (%s)" % [prefix, FlightNav._now(), v, dist, crawl, tag])
		else:
			crawl = 0.0

	func pace_report() -> String:
		if not on or pace_n <= 0:
			return ""
		return "LEAD PACE AUDIT %s: the lead crawled (under %.0f m/s or %.0f%% of a slower leg's own pace, over %.0f m from her point, no reason given) at most %.1f s%s (limit %.0f s)" % [
			"PASS" if crawl_worst <= PACE_LIMIT else "FAIL", PACE_V, PACE_LEG_K * 100.0, PACE_D, crawl_worst, (" (%s)" % crawl_tag) if crawl_tag != "" else "", PACE_LIMIT]

	## The verdict line ("" when it never ran).
	func report() -> String:
		if not on or n <= 0:
			return ""
		var worst_cs := ""
		var w := 0.0
		for cs in worst:
			if float(worst[cs]) > w:
				w = float(worst[cs])
				worst_cs = String(cs)
		return "HERD AUDIT %s: the AI wing idle over a herd (slower than %.0f m/s with %d+ BETA within %.0f m, a follow beat) at most %.1f s%s (limit %.0f s); the lead's turns at most %.1f g at speed (limit %.1f g), %d samples" % [
			"PASS" if w <= HA_LIMIT and g <= HA_G_LIMIT else "FAIL", HA_V, HA_N, HA_R, w, (" (%s)" % worst_cs) if worst_cs != "" else "", HA_LIMIT, g, HA_G_LIMIT, n]
