extends Node
## Each of your machine's arms on a Hive's own BETA (TunnelSwarm), one forced case at a time, and the ejected pod's way inside the rock
## (Hive review 2026-12-26: they asked the surface swarm alone, and did nothing in a tunnel). HIVEARMS lines, PASS / FAIL last. Headless:
##   godot --headless --audio-driver Dummy --path . res://tools/hive_arms_test.tscn -- --debug-scene=<hive_spire_solo | hive_spire>

const CASES := ["pylons", "slug", "sword", "stomp", "bash", "blast", "pod"]
var p: PilotMech
var m
var ci := -1
var t := 0.0
var st := ""
var at := Vector3.ZERO
var yaw := 0.0
var ids: Array = []
var k0 := 0
var fails := 0


func _ready() -> void:
	process_physics_priority = -20
	if get_tree().current_scene == self:
		_go.call_deferred()


func _go() -> void:
	var tr := get_tree()
	tr.root.add_child((get_script() as GDScript).new())
	tr.change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))


func _fwd() -> Vector3:
	return Vector3(-sin(yaw), 0, -cos(yaw))


func _physics_process(dt: float) -> void:
	if get_tree().current_scene == self or Game.player == null or Game.swarm == null or TunnelSwarm.live == null or st == "done":
		return
	t += dt
	if st == "":
		if t < 3.0 or not Game.player.grounded:
			return
		m = get_tree().current_scene
		p = m.player
		at = p.pos
		# (the way with the most room ahead)
		var best := -1.0
		for i in 16:
			var y := TAU * i / 16.0
			var d := Vector3(-sin(y), 0, -cos(y))
			var r: Vector3 = Terrain.interior.ray(at + Vector3(0, 9, 0), at + Vector3(0, 9, 0) + d * 200.0)
			var l := 200.0 if not r.is_finite() else r.distance_to(at + Vector3(0, 9, 0))
			if l > best:
				best = l
				yaw = y
		print("HIVEARMS at %s, %.0f m clear ahead" % [at.round(), best])
		_next()
		return
	var tun := TunnelSwarm.live
	for i in tun.n:  # (nobody else in it)
		if not i in ids and tun.alive[i] != 0 and tun.nav.a_mode[i] != TunnelNav.M_OFF:
			tun.nav.a_mode[i] = TunnelNav.M_OFF
			tun.released[i] = 0
	p.pos = at
	p.vel = Vector3.ZERO
	p.yaw = yaw
	p.yaw_target = yaw
	for w in Game.wing:
		if w is Wingman:
			w.story_park = true
			w.pos = at + Vector3(700 + 60 * w.slot, 200, 0)
	for i in ids:
		tun.nav.a_spd[i] = 0.0
		tun.cd[i] = 5.0
	var cs: String = CASES[ci]
	if cs == "pylons":
		p.auto = {"fire": false}
		if t > 0.1 and not m.weapons.pintle_auto:
			m.weapons.toggle_pintle_auto()
	elif cs == "sword":
		p.auto = {"slash": t > 1.5 and fmod(t, 1.5) < 0.1}
	if t > (7.0 if cs == "pylons" or cs == "sword" else 1.0) or (tun.kills - k0 >= ids.size() and t > 0.5):
		_row()


func _put(k: String, d: float, side := 0.0) -> void:
	var tun := TunnelSwarm.live
	var i := -1
	for q in tun.n:
		if tun.kind[q] == k and not q in ids:
			i = q
			break
	if i < 0:
		return
	tun._whole(i)
	tun.released[i] = 1
	tun._come_in(i)
	var q: Vector3 = at + _fwd() * d + Basis(Vector3.UP, yaw).x * side
	q.y = Terrain.interior.floor_at(q + Vector3(0, 4, 0))
	tun.nav.a_mode[i] = TunnelNav.M_FREE
	tun.nav.a_em[i] = 0.0
	tun.nav.a_up[i] = Vector3.UP
	tun.nav.a_fwd[i] = -_fwd()
	tun.nav.a_pos[i] = q
	ids.append(i)
	tun._ramt[i] = tun._t + 60.0  # (its legs run into nothing: only the arm on test)


func _next() -> void:
	ci += 1
	if ci >= CASES.size():
		st = "done"
		print("HIVEARMS %s" % ("PASS" if fails == 0 else "FAIL (%d)" % fails))
		get_tree().quit()
		return
	var tun := TunnelSwarm.live
	for i in ids:
		tun.nav.a_mode[i] = TunnelNav.M_OFF
		tun.released[i] = 0
	ids = []
	t = 0.0
	st = "run"
	k0 = tun.kills
	p.auto = {}
	match String(CASES[ci]):
		"pylons":
			for s in [-12.0, 0.0, 12.0]:
				_put("tank", 60.0, s)
		"slug":
			for d in [40.0, 48.0, 56.0]:
				_put("tank", d)
			_slug.call_deferred()
		"sword":
			m.sword.draw()
			for s in [-5.0, 0.0, 5.0]:
				_put("tank", 13.0, s)
		"stomp":
			_put("tank", 1.0)
			_stomp.call_deferred()
		"bash":
			_put("tank", 9.0)
			_put("grappler", 11.0)
			(func() -> void: print("HIVEARMS bash hit %d" % ShieldBlock.bash_hits(p.slot, at, _fwd(), Vector3(-_fwd().z, 0, _fwd().x), 0, true))).call_deferred()
		"blast":
			for s in [-20.0, 0.0, 20.0]:
				_put("tank", 30.0, s)
			(func() -> void: m.last_resort.blast(at, 75.0, p.slot, 1.0, false)).call_deferred()
		"pod":
			_pods()


func _stomp() -> void:
	print("HIVEARMS stomp: %d underfoot" % m.sword.stomp._under(at, ["tank", "warrior"]))


func _slug() -> void:
	var tn := TunnelSwarm.live
	var y := at.y + 3.0
	for i in ids:
		y = maxf(y, tn.nav.a_pos[i].y)
	for i in ids:  # (in one line over the floor, whatever it does under them)
		tn.nav.a_pos[i].y = y
		tn.nav.a_mode[i] = TunnelNav.M_HOLD  # (or the next step puts it back down on its slope)
	var c: Vector3 = tn._centre(ids[0])
	print("HIVEARMS slug, rock in the way: %s" % Terrain.interior.ray(Vector3(at.x, c.y, at.z), tn._centre(ids[2])).is_finite())
	m.weapons.test_slug(Vector3(at.x, c.y, at.z), tn._centre(ids[2]))


## The pod's flight every way round: in the open, over a floor, at rest on one.
func _pods() -> void:
	var bad := 0
	for i in 16:
		var y := TAU * i / 16.0
		var back := Vector3(sin(y), 0, cos(y))
		var pl := EjectPod.plan(at + Vector3(0, 10, 0) + back * 2.0, Basis(Vector3.UP, y), at, back)
		var why := ""
		var q := Vector3.ZERO
		var u := EjectPod.T_MOTOR
		while u < 20.0:
			q = EjectPod.state(pl, u)[0]
			if not Terrain.interior.is_free(q + Vector3(0, 1.0, 0)):
				why = "in the rock at %.1f s, %s" % [u, (q - at).round()]
				break
			if EjectPod.down(q, u):
				break
			u += 0.05
		if why == "" and u >= 20.0:
			why = "never down"
		if why == "" and absf(q.y - Terrain.interior.floor_at(q)) > 4.0:
			why = "down %.1f m off its floor" % (q.y - Terrain.interior.floor_at(q))
		if why != "":
			bad += 1
			print("HIVEARMS   pod %.0f deg: %s" % [rad_to_deg(y), why])
	fails += 1 if bad > 0 else 0
	print("HIVEARMS %s pod: %d of 16 ways bad" % ["ok " if bad == 0 else "BAD", bad])


func _row() -> void:
	var cs: String = CASES[ci]
	if cs != "pod":
		var got: int = TunnelSwarm.live.kills - k0
		var need := 1 if cs == "bash" or cs == "sword" else ids.size()
		fails += 0 if got >= need and need > 0 else 1
		print("HIVEARMS %s %-7s killed %d of %d in %.1f s" % ["ok " if got >= need and need > 0 else "BAD", cs, got, ids.size(), t])
	if cs == "pylons" and m.weapons.pintle_auto:
		m.weapons.toggle_pintle_auto()
	_next()
