extends Node
## A Hive's BETA, one forced case at a time (Hive review 2026-12-26): one shot in mid-leap comes down, one far from every way walks back to
## them, whoever stands short of a shut sealer is reached, one flying high is as near the core as the floor under them, no surge where
## nothing can come, no pack put down in plain sight. HIVEBETA lines, PASS / FAIL last. Headless:
##   godot --headless --audio-driver Dummy --path . res://tools/hive_beta_test.tscn -- --mission=black_marrow --bench-test --invuln

const CASES := ["core", "surge", "leapdead", "lost", "gate", "unseen"]
var ci := -1
var t := 0.0
var st := ""
var p: PilotMech
var ids: Array = []
var hold := Vector3.INF
var start := Vector3.INF
var from := Vector3.ZERO
var best := INF
var fails := 0


func _ready() -> void:
	process_physics_priority = -20
	if get_tree().current_scene == self:
		_go.call_deferred()


func _go() -> void:
	var tr := get_tree()
	tr.root.add_child((get_script() as GDScript).new())
	tr.change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))


func _physics_process(dt: float) -> void:
	if get_tree().current_scene == self or Game.player == null or TunnelSwarm.live == null or st == "done":
		return
	t += dt
	p = Game.player
	if not start.is_finite():
		start = p.pos
	var tun := TunnelSwarm.live
	var nav := tun.nav
	if st == "":
		if t > 4.0:
			_next()
		return
	if tun.director != null and String(CASES[ci]) != "surge":
		tun.director.phase = "quiet"
		tun.director.t_in = 0.0
		tun.director._tell = 0.0
	for i in tun.n:  # (nobody else in it)
		if not i in ids and tun.alive[i] != 0 and nav.a_mode[i] != TunnelNav.M_OFF:
			nav.a_mode[i] = TunnelNav.M_OFF
			tun.released[i] = 0
	if hold.is_finite():
		p.pos = hold
		p.vel = Vector3.ZERO
	for w in Game.wing:
		if w is Wingman:
			w.story_park = true
			w.hold_fire = true
			w.cease_fire = true
			w.pos = start + Vector3(20.0 * w.slot, 0, 0)  # (out of it, where they began)
	match String(CASES[ci]):
		"leapdead":
			if t > 2.5:
				var q := nav.a_pos[ids[0]]
				var fl: float = Terrain.interior.floor_at(q)
				_row(absf(q.y - fl) < 1.5, "%.1f m over the floor after 2.5 s" % (q.y - fl))
		"lost":
			if t > 6.0:
				var d := nav.a_pos[ids[0]].distance_to(from)
				_row(d > 25.0, "%.0f m on its way in 6 s, mode %d" % [d, nav.a_mode[ids[0]]])
		"gate":
			best = minf(best, nav.a_pos[ids[0]].distance_to(p.pos))
			if nav.held[ids[0]] != 0 and t > 1.0:  # (the sealer pushes whoever stands at it some way back: what counts is the bite)
				_row(true, "biting its prey after %.1f s" % t)
			elif t > 22.0:
				_row(false, "never nearer than %.0f m, mode %d" % [best, nav.a_mode[ids[0]]])


func _put(k: String, at: Vector3) -> int:
	var tun := TunnelSwarm.live
	for q in tun.n:
		if tun.kind[q] == k and not q in ids:
			tun._whole(q)
			tun.released[q] = 1
			tun._come_in(q)
			tun.nav.a_mode[q] = TunnelNav.M_FREE
			tun.nav.a_em[q] = 0.0
			tun.nav.a_up[q] = Vector3.UP
			tun.nav.a_pos[q] = at
			tun.nav.a_crawl[q] = 0
			ids.append(q)
			return q
	return -1


func _next() -> void:
	ci += 1
	t = 0.0
	st = "run"
	best = INF
	var tun := TunnelSwarm.live
	var nav := tun.nav
	var sp = Terrain.interior
	for i in ids:
		nav.a_mode[i] = TunnelNav.M_OFF
		tun.released[i] = 0
	ids = []
	if ci >= CASES.size():
		st = "done"
		print("HIVEBETA %s" % ("PASS" if fails == 0 else "FAIL (%d)" % fails))
		get_tree().quit()
		return
	var dr := tun.director
	match String(CASES[ci]):
		"core":
			if dr == null:
				_row(true, "no director here")
				return
			var bad := 0
			var seen := 0
			for v in nav.vp.size():
				var a: Vector3 = nav.vp[v] + Vector3(0, 2, 0)
				if sp.ray(a, a + Vector3(0, 60, 0)).is_finite():
					continue
				seen += 1
				if absf(dr._core_dist(a) - dr._core_dist(a + Vector3(0, 55, 0))) > 40.0:
					bad += 1
			var used := 0
			for h in dr._holes:
				used += 1 if float(h["core"]) < INF and nav.locate(h["p"] if h["cav"] else Vector3(h["p"].x, h["floor"], h["p"].z), 0, 320.0).x >= 0.0 else 0
			_row(bad == 0, "%d of %d high places off the way; %d of %d burrows on it" % [bad, seen, used, dr._holes.size()])
		"surge":
			if dr == null:
				_row(true, "no director here")
				return
			var was := dr._dist
			dr._dist = INF
			dr._start_surge()
			var none := dr.phase
			dr._dist = was
			_row(none == "quiet", "nowhere to come from: %s" % none)
		"leapdead":
			hold = p.pos
			var i := _put("tank", p.pos + Vector3(0, 22, 0) + Vector3(0, 0, 14))
			nav.start_leap(i, Vector3(0, 6, 0))
			nav.a_up[i] = Vector3.UP
			nav.kill(i)
			tun.alive[i] = 0
		"lost":
			var grp := int(TunnelNav.KIND_GROUP["grappler"])
			var rng := RandomNumberGenerator.new()
			rng.seed = 5
			from = Vector3.INF
			for q in 40000:
				var v: Vector3 = nav.vp[rng.randi() % nav.vp.size()]
				var a := v + Vector3(rng.randf_range(-260, 260), 10, rng.randf_range(-260, 260))
				a.y = sp.floor_at(a)
				if absf(a.y - v.y) < 25.0 and sp.is_free(a + Vector3(0, 8, 0)) and nav.locate(a, grp).x < 0.0 and not nav.in_hall(a) and nav._way_near(a, grp).distance_to(a) < 200.0 \
						and not sp.ray(a + Vector3(0, 8, 0), nav._way_near(a, grp) + Vector3(0, 8, 0)).is_finite():
					from = a
					break
			if not from.is_finite():
				_row(true, "nowhere in it is that far from every way")
				return
			hold = p.pos
			_put("grappler", from)
		"gate":
			var e := -1
			var at := Vector3.INF
			var v := -1
			for q in nav.shut:
				for side in 2:
					var vv: int = nav.ea[q] if side == 0 else nav.eb[q]
					for f in [0.4, 0.36, 0.32]:
						var a: Vector3 = nav.edge_point(q, nav.elen[q] * (f if side == 0 else 1.0 - f))
						if a.distance_to(nav.vp[vv]) > 15.0 and a.distance_to(nav.vp[vv]) < 120.0 and not sp.ray(nav.vp[vv] + Vector3(0, 6, 0), a + Vector3(0, 6, 0)).is_finite() and at == Vector3.INF:
							for j in range(nav.adj0[vv], nav.adj0[vv + 1]):
								if nav.allowed(nav.adje[j], 0) and nav.elen[nav.adje[j]] > 40.0:
									e = nav.adje[j]
									at = a
									v = vv
									break
			if e < 0:
				_row(true, "no shut sealer with a way up to it here")
				return
			hold = at
			p.pos = at
			var i := _put("tank", nav.vp[v])
			nav.put_on_edge(i, e, 35.0 if nav.ea[e] == v else nav.elen[e] - 35.0, -1.0 if nav.ea[e] == v else 1.0, 0.0, 0.0)
			print("HIVEBETA   the prey %.0f m past the last fork, short of the sealer; the BETA %.0f m before it" % [at.distance_to(nav.vp[v]), nav.a_pos[i].distance_to(nav.vp[v])])
		"unseen":
			var bad := 0
			var n := 0
			for q in range(0, nav.vp.size(), 3):
				p.pos = nav.vp[q]
				nav.set_targets(PackedVector3Array([p.pos]), 0.0, true)
				var c := nav.route_points(320.0, 0)
				if c.is_empty():
					continue
				var hid := c.filter(func(x): return not tun.seen(nav.edge_point(int(x[0]), float(x[1]))))
				if hid.is_empty():
					continue
				n += 1
				var g: Array = tun.unseen(c, true)
				bad += 1 if tun.seen(nav.edge_point(int(g[0][0]), float(g[0][1]))) else 0
			_row(bad == 0 and n > 0, "%d of %d packs put down in plain sight with a hidden place to hand" % [bad, n])


func _row(ok: bool, note: String) -> void:
	fails += 0 if ok else 1
	print("HIVEBETA %s %-8s %s" % ["ok " if ok else "BAD", CASES[ci], note])
	_next()
