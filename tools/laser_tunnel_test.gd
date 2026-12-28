extends Node
## THE LASER-CLASS UNDERGROUND's check (0.7.12, scripts/laser_tunnels.gd): on a tunnel map, with the surface swarm's Laser-class on the
## heightmap's bed far below and TunnelSwarm's on posts in the tunnels. Every look compared with a plain march through the rock (2 m
## steps, the gates by their own plane test); then one Laser-class and the pilot: in the open, behind rock, back, low, BETA between, a
## shut gate between; the wing; the Heavy Laser-class's line; and what it costs.
##   godot --headless --audio-driver Dummy --path . res://tools/laser_tunnel_test.tscn --
##     --debug-scenes-file=res://tools/debug/laser_fire_scenes.json --debug-scene=laser_tunnel_spire   (or laser_tunnel_stab)
## LASER TUNNEL PASS / FAIL.

var l: LaserNet
var ts: TunnelSwarm
var sp
var tun
var wait := 0
var bad := 0
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	if get_parent() == get_tree().root and get_tree().current_scene == self:
		_go.call_deferred()


func _go() -> void:
	var tree := get_tree()
	var n: Node = (get_script() as GDScript).new()
	n.name = "LaserTunnelWatch"
	tree.root.add_child(n)
	tree.change_scene_to_file("res://main.tscn")


func ok(what: String, yes: bool, more := "") -> void:
	if not yes:
		bad += 1
	print("LASERTUNNEL %s  %s  %s" % ["ok  " if yes else "FAIL", what, more])


func _physics_process(_dt: float) -> void:
	if TunnelSwarm.live == null or Game.lasers == null or Game.player == null or Terrain.interior == null:
		return
	wait += 1
	if wait < 150 or TunnelSwarm.live.laser_tally().y < 8:
		return
	set_physics_process(false)
	l = Game.lasers
	ts = TunnelSwarm.live
	sp = Terrain.interior
	tun = l._tun
	rng.seed = 5
	_run()
	print("LASER TUNNEL %s" % ("PASS" if bad == 0 else "FAIL (%d)" % bad))
	get_tree().quit(0 if bad == 0 else 1)


## The plain march: open all the way?
func march(a: Vector3, b: Vector3, step := 2.0) -> bool:
	var n := maxi(ceili(a.distance_to(b) / step), 1)
	for j in n + 1:
		var p := a.lerp(b, float(j) / n)
		var free: bool = sp.sdf(p) > 0.0 if sp is VoxelTunnels else sp.is_free(p)
		if not free:
			return false
		for s in sp._solids if not (sp is VoxelTunnels or sp._solid_rounds) else []:
			if p.y > float(s["y0"]) - 2.0 and p.y < float(s["y1"]) and Vector2(p.x, p.z).distance_to(s["c"]) < float(s["r"]):
				return false
	for cp in sp._caps:
		if cp.get("machines", false):
			continue
		var pl := Plane(cp["n"], cp["p"])
		var hit = pl.intersects_segment(a, b)
		if hit != null and (hit as Vector3).distance_to(cp["p"]) < float(cp["r"]):
			return false
	return true


func seen_plain(e: Vector3, f: Vector3, top: float) -> int:
	var c := 0
	var pts: PackedVector3Array = l.LaserTunnels.body(e, f, top)
	for p in pts:
		c += 1 if march(e, p) else 0
	return c if march(e, pts[0]) else -c


## A place over a floor of the graph, up to `up` m over it, in the open.
func place(up_lo: float, up_hi: float) -> Vector3:
	for _k in 200:
		var p: Vector3 = ts.nav.pp[rng.randi() % ts.nav.pp.size()]
		p += Vector3(rng.randf_range(-15, 15), 0, rng.randf_range(-15, 15))
		p.y = sp.floor_at(p + Vector3(0, 4, 0)) + rng.randf_range(up_lo, up_hi)
		if sp.is_free(p + Vector3(0, 1.0, 0)) and sp.is_free(p + Vector3(0, 14, 0)):
			return p
	return Vector3.INF


func still(p: PilotMech, at: Vector3) -> void:
	p.pos = at
	p.vel = Vector3.ZERO
	p.ground_h = sp.floor_at(at + Vector3(0, 2, 0))
	p.agl = at.y - p.ground_h
	l._firing = false
	l._charge_t = 0.0
	l._charging = false
	l.seen_by = -1
	l.level = 0
	l._mask_cache.clear()
	tun.feet.clear()
	tun._left = tun.BUDGET


func step(p: PilotMech, secs: float, stop := Callable()) -> float:
	var t := 0.0
	while t < secs:
		ts._t += 1.0 / 60.0
		ts._laser_tick(1.0 / 60.0)
		l.update_player(p, 1.0 / 60.0)
		t += 1.0 / 60.0
		if stop.is_valid() and stop.call():
			return t
	return -1.0


func _run() -> void:
	var p: PilotMech = Game.player
	p.phase = "mech"
	p.alive = true
	for w in Game.wing:
		w.alive = w.alive
	l._place()
	var beds := 0
	for id in l._who_id:
		beds += 1 if id < LaserNet.TUN_ID else 0
	var tl := ts.laser_tally()
	ok("the surface swarm's are in the rock: no site", beds == 0 and Game.swarm.lasers_alive() == 8, "%d of them, %d sites; %d in the tunnels" % [Game.swarm.lasers_alive(), l.sites.size(), tl.x])
	var stood := 0
	for i in ts.lasers:
		if ts.laser_up(i):
			var f: Vector3 = ts.nav.a_pos[i]
			stood += 1 if absf(sp.floor_at(f + Vector3(0, 2, 0)) - f.y) < 0.6 and sp.is_free(f + Vector3(0, 4.5, 0)) else 0
	ok("each stands on its floor in the open", stood == tl.x, "%d of %d" % [stood, tl.x])

	# --- the looks against the march
	var looks := 0
	var seen := 0
	var through := 0
	var missed := 0
	var edge := 0
	var t0 := Time.get_ticks_usec()
	var us := 0
	for k in 240 if sp is VoxelTunnels else 60:
		var f := place(12.0, 45.0)
		if not f.is_finite():
			continue
		var top := 16.0 if k % 2 == 0 else 6.0
		var e: Vector3
		for i in l.sites.size():
			e = l.sites[i]
			if e.distance_to(f) > 700.0 and k % 12 != 0:
				continue
			looks += 1
			t0 = Time.get_ticks_usec()
			var g: bool = tun.look(e, f, top, false)
			us += Time.get_ticks_usec() - t0
			var c := seen_plain(e, f, top)
			seen += 1 if g else 0
			if g and c <= 0:
				through += 1
			elif g and c < 3 or not g and c >= 4:
				edge += 1
			elif not g and c >= 5:
				missed += 1
	ok("no look through rock", through == 0, "%d looks, %d seen, %d through rock, %d a point apart at an edge, %.1f us a look" % [looks, seen, through, edge, us / maxf(looks, 1.0)])
	ok("the two agree on nearly all", edge <= looks / 100 + 1 and missed == 0)

	if Terrain.zone_data.get("waypoints", {}).has("spire_rim"):
		# the crater: one at its rim against a machine over the open pit
		var rim := 0
		var pit := 0
		for k in 400:
			var i := rng.randi() % l.sites.size()
			var e2: Vector3 = l.sites[i]
			if e2.y < 0.0:
				continue
			var f := Vector3(rng.randf_range(-700, 700), rng.randf_range(0.0, 120.0), rng.randf_range(-700, 700) + 700.0)
			if not sp.is_free(f + Vector3(0, 8, 0)):
				continue
			rim += 1
			if tun.look(e2, f, 16.0, false):
				pit += 1 if seen_plain(e2, f, 16.0) > 0 else -1000
		ok("the open crater: one at the rim sees over the pit", pit > 0, "%d of %d" % [pit, rim])

	# --- the report: nobody in sight, no ceiling, no warning (and the 2D questions: open sky)
	var warned := 0
	var asked := 0
	for k in 60:
		var f := place(20.0, 40.0)
		var any := false
		for e in l.sites:
			any = any or seen_plain(e, f, LaserNet.body_top(p.stance)) != 0 or seen_plain(e, f, 16.0) != 0
		if any:
			continue
		asked += 1
		still(p, f)
		step(p, 0.2)
		if l.level != 0 or not is_inf(l.margin) or not is_inf(l.margin_ahead) or l.ops_on or l.charge > 0.0 or l.ceil_src != 0:
			warned += 1
			if warned < 6:
				print("  at %s: level %d margin %s ahead %s ops %s charge %.2f src %d by %s" % [f, l.level, l.margin, l.margin_ahead, l.ops_on, l.charge, l.ceil_src, tun.feet[p.slot].by])
		var r := l.feet_at(f, 16.0, 1)
		if not is_inf(float(r[0])) or int(r[4]) >= 0 or not is_inf(float(l.feet_both(f.x, f.z, 16.0)[0])):
			warned += 1
	ok("nobody in sight: no level, no ceiling, no charge", warned == 0 and asked > 20, "%d places" % asked)

	# --- one that has the pilot
	var pair := _pair(60.0, 420.0, 14.0, 60.0)
	if pair.is_empty():
		ok("a clear line found", false)
		return
	var li: int = pair[0]
	var at: Vector3 = pair[1]
	var only := _only(li)
	still(p, at)
	var shots := l.shots_fired
	var got := step(p, 14.0, func():
		if Engine.get_physics_frames() >= 0 and int(ts._t * 60.0) % 60 == 0:
			print("  t %.1f level %d charge %.2f off %.0f deg masked %s by %s" % [ts._t, l.level, l.charge, rad_to_deg(l.aim_off), l.masked, l.mask_by])
		return l.shots_fired > shots)
	ok("a clear line: it turns, charges and fires", got > 0.0, "%.0f m off, fired after %.2f s" % [ts.nav.a_pos[li].distance_to(at), got])
	ok("... and rests", l.recharging_id(LaserNet.TUN_ID + li))
	l._ready_at.clear()
	l._firing = false
	# round a corner mid-charge
	still(p, at)
	step(p, 12.0, func(): return l.charge > 0.5)
	var c1 := l.charge
	var hid := _hidden(li, at)
	p.pos = hid
	p.ground_h = sp.floor_at(hid + Vector3(0, 2, 0))
	var off := step(p, 6.0, func(): return l.charge <= 0.0)
	ok("behind rock mid-charge: it runs off", c1 > 0.5 and off > 0.0 and l.shots_fired == shots + 1, "%.2f, gone in %.2f s, level %d" % [c1, off, l.level])
	step(p, 1.2)
	ok("... and the HUD's clear", l.level == 0 and is_inf(l.margin) and is_inf(l.margin_ahead), "level %d" % l.level)
	# low over its floor
	still(p, Vector3(at.x, sp.floor_at(at + Vector3(0, 2, 0)) + 4.0, at.z))
	step(p, 3.0)
	var has: bool = not (tun.feet[p.slot].by as PackedInt32Array).is_empty()
	ok("low over the floor: no target", l.charge == 0.0 and l.shots_fired == shots + 1 and (l.level == 1 or not has), "in sight %s, level %d, %d m to spare" % [has, l.level, int(l.room_m()) if has else 0])
	# BETA in between
	var tank := -1
	for i in ts.n:
		if ts.kind[i] == "tank" and ts.alive[i] != 0 and ts.released[i] != 0:
			tank = i
	if tank >= 0:
		still(p, at)
		var was: Vector3 = ts.nav.a_pos[tank]
		var e2: Vector3 = l.eye_at(int(tun.ix.get(LaserNet.TUN_ID + li, 0)))
		ts.nav.a_pos[tank] = e2.lerp(at + Vector3(0, 5, 0), 0.5) - Vector3(0, 1.8, 0)
		ts.nav.a_up[tank] = Vector3.UP
		ts._grid_dirty = true
		step(p, 6.0)
		ok("BETA in the line: held", l.shots_fired == shots + 1 and l.charge < 0.2 and l.masked and l.alarm() == 3, "charge %.2f, by %s" % [l.charge, l.mask_by])
		ts.nav.a_pos[tank] = was
		ts._grid_dirty = true
		l._mask_cache.clear()
		var g2 := step(p, 14.0, func(): return l.shots_fired > shots + 1)
		ok("... gone from it: it fires", g2 > 0.0, "%.2f s" % g2)
	else:
		ok("a Tank-class to stand in the line", false)
	l._ready_at.clear()
	# the wing
	var w: Wingman = null
	for q in Game.wing:
		if q is Wingman:
			w = q
	if w != null:
		tun.feet.clear()
		var r := []
		for _k in 30:
			l.now += 1.0 / 60.0
			tun.place()
			r = l.feet_at(at, 16.0, w.slot)
		var fl: float = sp.floor_at(at + Vector3(0, 2, 0))
		ok("the wing: held under the floor rule while it has her", absf(float(r[0]) - fl - LaserNet.floor_feet(16.0)) < 0.01 and int(r[4]) >= 0 and l.shooter_at(at, 16.0, int(r[4]), w.slot) >= 0, "%.0f m over the floor" % (float(r[0]) - fl))
		var keep := 0.0
		for _k in 330:
			l.now += 1.0 / 60.0
			tun.place()
			r = l.feet_at(hid, 16.0, w.slot)
			keep += 0.0 if is_inf(float(r[0])) else 1.0 / 60.0
		ok("... behind rock: no target at once, low a few seconds more", int(r[4]) < 0 and is_inf(float(r[0])) and keep > 3.0 and keep < 5.0, "%.1f s" % keep)
	# a shell
	l._ready_at.clear()
	l._busy.clear()
	tun.place()
	var up := at + Vector3(0, 3, 0)
	var hit := l._pick(up, LaserNet.SHELL_REACH, LaserNet.IC_OPEN)
	var not_hit := l._pick(hid + Vector3(0, 3, 0), LaserNet.SHELL_REACH, LaserNet.IC_OPEN)
	ok("ordnance: the one in sight is taken, the one behind rock isn't", hit == LaserNet.TUN_ID + li and not_hit < 0, "%d %d" % [hit, not_hit])
	# the Heavy Laser-class's and the fort-laser's line
	var e3: Vector3 = ts.nav.a_pos[li] + Vector3(0, 4.6, 0)
	ok("the Heavy's and the fort-laser's line: the same", HeavyLaser.sight(e3, at + Vector3(0, 8, 0)) == march(e3, at + Vector3(0, 8, 0)) and not HeavyLaser.sight(e3, hid + Vector3(0, 8, 0))
		and not HeavyLaser.sight(Vector3(at.x, Terrain.height(at.x, at.z) + 60.0, at.z), at + Vector3(0, 8, 0)))
	_undo(only)
	# a shut gate
	_gates(p)
	# the cost
	for many in [8, 64]:
		_cost(p, many)
	var died := ts.kills
	var i0 := ts.lasers[0]
	var st0: float = float(Game.stats.get(1, {}).get("lasers", 0.0)) if "stats" in Game else 0.0
	for _k in 12:
		ts.hit(i0, 10.0, ts.nav.a_pos[i0], Vector3.FORWARD, 1)
	l._place()
	ok("shot dead: a kill, a Laser-class on the pilot's count, and no site any more", ts.kills == died + 1 and float(Game.stats.get(1, {}).get("lasers", 0.0)) == st0 + 1.0 and not l._who_id.has(LaserNet.TUN_ID + i0), "tally %s, stat %.0f" % [ts.laser_tally(), (float(Game.stats.get(1, {}).get("lasers", 0.0)) if "stats" in Game else 0.0) - st0])


## A Laser-class up and a place it has a plain clear line to all of a machine: [its number, the feet].
func _pair(lo: float, hi: float, up_lo: float, up_hi: float) -> Array:
	for _k in 4000:
		var i := ts.lasers[rng.randi() % ts.lasers.size()]
		if not ts.laser_up(i):
			continue
		var f := place(up_lo, up_hi)
		var e: Vector3 = ts.nav.a_pos[i] + Vector3(0, LaserTell.eye_height(), 0)
		var d := e.distance_to(f)
		if d < lo or d > hi or seen_plain(e, f, 16.0) < 5 or seen_plain(e, f, 6.0) < 5:
			continue
		var h := _hidden(i, f)
		if h.is_finite():
			return [i, f]
	return []


## Somewhere near it that Laser-class can't see at all.
func _hidden(i: int, from: Vector3) -> Vector3:
	var e: Vector3 = ts.nav.a_pos[i] + Vector3(0, LaserTell.eye_height(), 0)
	var best := Vector3.INF
	for _k in 300:
		var f := place(14.0, 40.0)
		if f.is_finite() and seen_plain(e, f, 16.0) == 0 and seen_plain(e, f, 6.0) == 0 and (not best.is_finite() or f.distance_squared_to(from) < best.distance_squared_to(from)):
			best = f
	return best


## Every other one put out of it (and back).
func _only(li: int) -> PackedByteArray:
	var was := ts._stale.duplicate()
	for i in ts.lasers:
		ts._stale[i] = 0 if i == li else 1
	return was


func _undo(was: PackedByteArray) -> void:
	ts._stale = was


func _gates(_p: PilotMech) -> void:
	var n := 0
	var shut := 0
	var opened := 0
	for cp in (sp._caps as Array).duplicate():
		if not cp.has("gate") or cp.get("machines", false):
			continue
		var a: Vector3 = cp["p"] - cp["n"] * 25.0
		var b: Vector3 = cp["p"] + cp["n"] * 25.0
		n += 1
		shut += 0 if HeavyLaser.sight(a, b) or HeavyLaser.sight(b, a) else 1
		var keep: Array = sp._caps
		sp._caps = keep.filter(func(q): return not is_same(q, cp))
		opened += 1 if HeavyLaser.sight(a, b) == march(a, b) else 0
		sp._caps = keep
	ok("shut gates stop it both ways, open ones don't", shut == n and opened == n, "%d gates" % n)


func _cost(p: PilotMech, many: int) -> void:
	var was := ts._stale.duplicate()
	var c := 0
	for i in ts.lasers:
		if ts.laser_up(i):
			c += 1
			if c > many:
				ts._stale[i] = 1
	var worst := 0
	var sum := 0
	var place_us := 0
	var r0: int = tun.rays
	var f := place(14.0, 30.0)
	still(p, f)
	for k in 600:
		if k % 120 == 0:
			f = place(14.0, 30.0)
		f += Vector3(0.6, 0, 0.3)
		p.pos = f
		ts._t += 1.0 / 60.0
		var t0 := Time.get_ticks_usec()
		l.update_player(p, 1.0 / 60.0)
		for s in 3:
			if (k + s) % 15 == 0:
				l.feet_at(f + Vector3(20.0 * s, 0, 10), 16.0, 1 + s)
		var us := Time.get_ticks_usec() - t0
		sum += us
		worst = maxi(worst, us)
		t0 = Time.get_ticks_usec()
		tun.place()
		place_us += Time.get_ticks_usec() - t0
	print("LASERTUNNEL cost: %d Laser-class, a pilot and three wingmen: %.3f ms a tick, worst %.3f ms; the sites' part %.3f ms; %.1f rays a tick" % [mini(c, many), sum / 600000.0, worst / 1000.0, place_us / 600000.0, (tun.rays - r0) / 600.0])
	ts._stale = was
