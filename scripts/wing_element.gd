class_name WingElement
extends RefCounted
## A SECOND ELEMENT's shared pieces (the Developer 2026-10-22: REFUGEE EXTRACTION's "the squad needs to be a lot
## more aggressive and reactive", then THE CAPTAIN'S WING's "like refugees, captain's squad needs to be more
## proactive"): two AI wingmen flown on a point of their own (a Story.Lead the story hands them through
## Story.leader_for; their usual HOLD / ENGAGE fight round it) and sent where the threat is. The jobs are each
## mission's own (scripts/evac.gd _element_tick: the town; scripts/captain_element.gd: the army's line); these are
## the parts they share:
##   scan()      every question a think asks of the awake BETA in ONE walk of them (a box round the queries
##               skips the rest with four compares)
##   sky_low()   the Laser-class's open ground at a point (their ceiling under `sky` m over the ground)
##   lead_from() the pair's point put where the pair is (when the first of them takes the order up)
##   fly()       the point flown to its job's, every frame: in at NOE from far off, then on the legs
##   took_check() ORDER PACE's proof: was the order's every line off the air (and the beat gone by) when a
##               wingman took it up?
## Nothing here touches the machines (guns, aim, armour as ever): no buffs.

const NOE_GAP := 260.0  # m: further than this from its point the pair flies there at NOE
const NOE_SPEED := 105.0  # m/s at NOE
const LEG_SPEED := 28.0  # m/s at most on the legs


## Each query [name, point, r] -> [distance, where, how many] of the nearest awake BETA within r (flat) and how
## many there are, or absent. A query's 4th item, a kind ("grappler"), counts only that kind.
static func scan(qs: Array) -> Dictionary:
	var out := {}
	if qs.is_empty() or Game.swarm == null:
		return out
	var x0 := INF
	var x1 := -INF
	var z0 := INF
	var z1 := -INF
	for q in qs:
		var p: Vector3 = q[1]
		var r := float(q[2])
		x0 = minf(x0, p.x - r)
		x1 = maxf(x1, p.x + r)
		z0 = minf(z0, p.z - r)
		z1 = maxf(z1, p.z + r)
	for c in Game.swarm._active:
		var cp: Vector3 = Swarm.bpos(c)
		if cp.x < x0 or cp.x > x1 or cp.z < z0 or cp.z > z1 or not Swarm.balive(c):
			continue
		for q in qs:
			if q.size() > 3 and String(Swarm.bkind_or(c, "")) != String(q[3]):
				continue
			var p: Vector3 = q[1]
			var dx := cp.x - p.x
			var dz := cp.z - p.z
			var d2 := dx * dx + dz * dz
			var r := float(q[2])
			if d2 < r * r:
				var was: Array = out.get(q[0], [])
				if was.is_empty():
					out[q[0]] = [sqrt(d2), cp, 1]
				else:
					was[2] = int(was[2]) + 1
					if d2 < float(was[0]) * float(was[0]):
						was[0] = sqrt(d2)
						was[1] = cp
	return out


## Under the Laser-class's open ground here (their ceiling under `sky` m over it)?
static func sky_low(p: Vector3, sky: float) -> bool:
	if Game.lasers == null or p == Vector3.INF:
		return false
	var g := Terrain.height(p.x, p.z)
	var c: Array = Game.lasers.feet_ceiling(p.x, p.z, LaserNet.body_top(0.0), g)
	return bool(c[2]) or float(c[0]) - g < sky


## The pair's point where the pair is (their middle, their way), facing `yaw`. Returns its height over the ground.
static func lead_from(lead, pair: Array, yaw: float, noe: bool) -> float:
	var c := Vector3.ZERO
	var v := Vector3.ZERO
	for w in pair:
		c += w.pos
		v += w.vel
	c /= maxf(pair.size(), 1)
	lead.pos = c
	lead.vel = Vector3(v.x, 0, v.z) / maxf(pair.size(), 1)
	lead.yaw = yaw
	lead.noe = noe
	lead.agl = 12.0
	return maxf(c.y - Terrain.height(c.x, c.z), 0.0)


## Every frame: the point flown toward to_p (in at NOE from further than NOE_GAP, then on the legs). Returns the
## point's new height over the ground (pass it back next frame).
## Flown through the shared layer (FlightNav, the point's own: lead.navi()): the herd guard (a job's point is a
## fight, so no standoff), the climb, the banked turn at speed.
static func fly(lead, to_p: Vector3, alt: float, dt: float) -> float:
	var nav: FlightNav = lead.navi("ELEMENT", "the element")
	nav.alt = alt
	var dto := Vector3(to_p.x - lead.pos.x, 0, to_p.z - lead.pos.z)
	lead.noe = dto.length() > NOE_GAP
	nav.guard(Vector3.INF)
	nav.climb(dt, lead.agl)
	var spd := NOE_SPEED if lead.noe else minf(LEG_SPEED, maxf(dto.length() - 20.0, 0.0) * 0.6)
	nav.steer(dto.normalized() if dto.length() > 0.5 else Vector3.ZERO, nav.floor_speed(spd), dto.length(), dt, true, dto.length(), "dir")
	return nav.alt


## ORDER PACE's proof (tests): [early, lines] for a wingman taking up `tk` now: early = one of the order's lines
## that went on the air is still on it, or came off it under OrderPace.BEAT_MIN s ago (radio time); lines = how
## many of its lines went out.
static func took_check(tk: Dictionary) -> Array:
	if tk.is_empty() or Game.radio == null:
		return [false, 0]
	var r = Game.radio
	var now := float(r.t)
	var early := false
	var n := 0
	for id in (tk.get("lines", {}) as Dictionary):
		var l: Array = tk["lines"][id]
		if float(l[0]) < 0.0:
			if not _airing(r, String(id)):
				continue  # (never aired: dropped)
			l[0] = now  # (on the air after OrderPace let the ticket go: MAX_WAIT)
		n += 1
		if float(l[1]) < 0.0 and not _airing(r, String(id)):
			l[1] = now  # (OrderPace stops watching a released ticket's lines: its end seen here)
		if float(l[1]) < 0.0 or now < float(l[1]) + OrderPace.BEAT_MIN - 0.05:
			early = true
	return [early, n]


## Is the line on the air, or waiting for it (the radio's queue, the story's)?
static func _airing(r, id: String) -> bool:
	if not r.current.is_empty() and String(r.current[0]) == id:
		return true
	for q in r.queue:
		if String(q[0]) == id:
			return true
	var st = OrderPace._main.story if OrderPace._main != null and is_instance_valid(OrderPace._main) else null
	if st != null and is_instance_valid(st):
		for q in st._queue:
			if String(q[1]) == id:
				return true
	return false
