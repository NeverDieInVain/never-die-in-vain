extends "res://tools/xinba_weapons.gd"
## XINBA'S MOD, BUILT IN: his missile racks, the P100's arm guns, the CAWS and his blades, in a sortie (tools/xinba_weapons_racks.sh).
##   --xb-cases=<tsf>/<rack or built-in>[/key=value ...][;...]     at=tank|fort|heavy, range=<m>, blade=1, caws=1
##   nolock=1: nothing to lock, aimed at the ground range= ahead: every missile must come down there.
## A rack: held 2 s and let go (a lock each, a missile each), then a tap a missile until it's empty, then a press on nothing, then the
## RELOADING FRAME's refill. Every missile followed to its end.

var fly := {}
var log_m: Array = []
var taps := 0
var step_t := 0.0
var last_left := -1
var forts0 := {}
var mark := Vector3.INF


func _scene() -> void:
	DebugScenes.preset(SCENE)
	var r := float(cs.opt.get("range", "500"))
	var at: String = cs.opt.get("at", "tank")
	var d := {"id": SCENE, "category": "GUN RANGE", "name": "XB RANGE", "about": "", "zone": "dustbowl_flat", "start": {"x": 0, "z": 600, "yaw": 0},
		"weather": "clear", "player": {"state": "ground", "invuln": true}, "wing": [], "allies": [], "view": "cockpit", "beta": []}
	if cs.opt.has("nolock"):
		pass
	elif at == "tank":
		for k in 5:
			d.beta.append({"kind": "tank", "count": 40, "at": [-60, r + k * 30], "layout": "line", "step": [3, 0], "hold": true, "face": "me"})
	elif at == "fort":
		d["forts"] = [{"at": [0, r]}, {"at": [60, r + 60]}] + ([{"at": [-90, r + 60]}, {"at": [150, r + 90]}] if cs.opt.has("pin") else [])
	elif at == "heavy":
		d["heavy_lasers"] = [{"at": [0, r]}, {"at": [40, r + 60]}] + ([{"at": [-60, r + 60]}, {"at": [100, r + 90]}] if cs.opt.has("pin") else [])
	if at != "tank" or cs.opt.has("ring"):  # (the heavy racks don't fire without a lock: more to shoot at all round, further apart than their 210 m burst)
		for k in range(1, 16):
			var a := TAU * k / 16.0
			d.beta.append({"kind": "tank", "count": 6, "at": [sin(a) * 800.0 - 8.0, cos(a) * 800.0], "layout": "line", "step": [3, 0], "hold": true, "face": "me"})
	DebugScenes._kept[SCENE] = d
	DebugScenes.select(SCENE)


func _aim(m: Node) -> void:
	var at: String = cs.opt.get("at", "tank")
	if cs.opt.has("nolock"):
		m.player.yaw = 0.0
		m.player.yaw_target = 0.0
		var from: Vector3 = m.weapons.aim_from()
		mark = Vector3(from.x, 0, from.z - float(cs.opt.get("range", "500")))
		mark.y = Terrain.ground(mark)
		m.player.aim_pitch = atan2(mark.y - from.y, from.z - mark.z)
		return
	if at == "tank":
		super(m)
		return
	var best = null
	for b in _bigs():
		if best == null or b.global_position.distance_to(m.player.pos) < best.global_position.distance_to(m.player.pos):
			best = b
	if best == null:
		super(m)
		return
	var to: Vector3 = (best.body_at() if best is FortClass else best.eye_world()) - m.weapons.aim_from()
	m.player.yaw = atan2(-to.x, -to.z)
	m.player.yaw_target = m.player.yaw
	m.player.aim_pitch = atan2(to.y, Vector2(to.x, to.z).length())


func _bigs() -> Array:
	return get_tree().current_scene.find_children("*", "", true, false).filter(func(f): return (f is FortClass and not f.dead) or (f is HeavyLaser and f.hp > 0.0))


## pin=1: the big ones never die, so a rack that needs a lock has one till it is empty.
func _pin() -> void:
	for b in _bigs():
		if b is FortClass:
			for k in b.knee_hp.size():
				b.knee_hp[k] = 1.0e6
		else:
			b.hp = 1.0e6


func _big_hp() -> String:
	var out: Array = []
	for b in get_tree().current_scene.find_children("*", "", true, false):
		if b is FortClass:
			out.append("fort knees %s dead %s" % [b.knee_hp, b.dead])
		elif b is HeavyLaser:
			out.append("heavy laser hp %.1f" % b.hp)
	return "; ".join(out)


func _track(w) -> void:
	var pj = w.get("_pj")
	if not is_instance_valid(pj):
		return
	for p in pj._live:
		if p.mine and p.pk.kind == ProjectileKind.MISSILE and not fly.has(p.mid):
			fly[p.mid] = {"p": p, "t0": t, "from": p.pos, "top": 0.0, "last": p.pos, "r": p.pk.radius, "d": p.pk.damage, "f": p.pk.falloff}
	for k in fly.keys():
		var f: Dictionary = fly[k]
		if f.has("end"):
			continue
		if f.p in pj._live and f.p.mid == k:
			f.top = maxf(f.top, f.p.vel.length())
			f.last = f.p.pos
			if t - f.t0 > 4.0 and not f.has("slow") and f.p.vel.length() > 60.0:  # (one still about long after it should have struck: where it is, tick by tick)
				f.slow = 0
			if f.has("slow") and f.slow < 6:
				f.slow += 1
				print("XBW lingers #%d at %.2f s: pos %s vel %s fuel %.1f" % [k, t - f.t0, f.p.pos.snapped(Vector3.ONE * 0.1), f.p.vel.snapped(Vector3.ONE), f.p.fuel])
		else:
			f.end = t
			log_m.append(f)


func _physics_process(dt: float) -> void:
	var m := get_tree().current_scene
	if not loading or m == null or not m.has_method("my_tsf") or not m.is_node_ready() or not is_instance_valid(m.get("player")) or not is_instance_valid(m.get("weapons")):
		return
	if cs.opt.has("pin") and Engine.get_physics_frames() % 5 == 0:
		_pin()
	var w = m.weapons
	if bound_w == null:
		if w.get_instance_id() == base.get("wid", 0):
			return
		base = {"wid": w.get_instance_id()}
		bound_w = w
		fly = {}
		log_m = []
		taps = 0
	t += dt
	if t > 1.0:
		_aim(m)
	_track(w)
	var r = w.pauldron
	match phase:
		0:
			if t > 3.0:
				print("XBW fit: %s rack asked %s, livery '%s'; launcher %s" % [m.player_model.style_id(), cs.hands[0], m.player_model.livery.get("rack", ""), "none" if r == null else "%s %s per %d cap %d left %d nodes %d salvo %d gap %.2f range %.0f speed %.0f r %.0f dmg %.0f cone %.0f" % [
					r.get_script().resource_path.get_file(), r.id, r.per, r.cap, r.left, r.nodes.size(), r.salvo, r.gap, r.pk.lock_range, r.pk.speed, r.pk.radius, r.pk.damage, r.pk.lock_cone]])
				if cs.opt.has("none"):
					check(r == null, "%s carries no %s" % [cs.tsf, cs.hands[0]])
					phase = 9
					return
				check(r != null and r.has_method("xb_draw"), "%s flies with %s" % [cs.tsf, cs.hands[0]])
				if r == null:
					phase = 9
					return
				base.st = _stats()
				print("XBW before: ", _big_hp())
				last_left = r.left
				Input.action_press("rack_fire")
				step_t = t + float(cs.opt.get("hold", "2.0"))
				phase = 1
		1:
			if t > step_t:
				base.n = w.missile_lock.n if w.missile_lock != null else -1
				base.open = r.aperture
				Input.action_release("rack_fire")
				step_t = t + 6.0
				phase = 2
		2:
			if t > step_t or (r.left < last_left and w._pj._live.is_empty() and r._queue <= 0):
				print("XBW held %.1f s: %d locks, lids %.2f, %d missiles gone, %d left" % [float(cs.opt.get("hold", "2.0")), base.n, base.open, last_left - r.left, r.left])
				check(cs.opt.has("nolock") or base.n > 0 and last_left - r.left == base.n, "%s a missile a lock" % r.id)
				check(near(base.open, 1.0), "%s lids open before the launch" % r.id)
				print("XBW salvo dealt: ", _diff(base.st, _stats()), "  ", _big_hp())
				step_t = t + 0.5
				phase = 3
				base.id = r.id
				base.cap = r.cap
		3:  # a tap a missile
			if r.id != base.id or r.left <= 0:
				if Input.is_action_pressed("rack_fire"):
					Input.action_release("rack_fire")
				step_t = t + 9.0
				phase = 4
			elif t > step_t:
				if Input.is_action_pressed("rack_fire"):
					Input.action_release("rack_fire")
					step_t = t + 1.0
				else:
					taps += 1
					Input.action_press("rack_fire")
					step_t = t + 0.7
					if taps > 60:
						phase = 4
		4:
			if t > step_t:
				print("XBW emptied: launcher now %s left %d / %d after %d more presses" % [r.id, r.left, r.cap, taps])
				_flights(r)
				if cs.opt.has("nolock"):
					var off: Array = log_m.map(func(f): return snappedf(f.last.distance_to(mark), 0.1))
					check(not off.is_empty() and off.max() < 60.0, "%s with no lock: each missile comes down where it was aimed, m off: %s" % [r.id, off])
				else:
					var ts: Array = log_m.map(func(f): return snappedf(f.end - f.t0, 0.01))
					check(ts.is_empty() or ts.max() < 7.0, "%s: no missile hangs about over its target, s flown: %s" % [r.id, ts])
				print("XBW all dealt: ", _diff(base.st, _stats()), "  ", _big_hp())
				if r.id == base.id:
					check(r.left == 0 and log_m.size() == r.cap, "%s fires its %d and no more (%d flew)" % [r.id, r.cap, log_m.size()])
					Input.action_press("rack_fire")
				step_t = t + 1.0
				phase = 5
		5:
			if t > step_t:
				Input.action_release("rack_fire")
				step_t = t + 1.0
				phase = 6
		6:
			if t > step_t:
				check(fly.size() == log_m.size(), "%s empty: a press fires nothing" % r.id)
				r.refill()
				check(r.left == r.cap or cs.tsf == "su30t4", "%s refilled %d / %d" % [r.id, r.left, r.cap])
				phase = 9
		9:
			loading = false
			_next()


func _flights(_r) -> void:
	for f in log_m:
		var d: float = f.from.distance_to(f.last)
		print("XBW missile: flew %.0f m in %.2f s, top %.0f m/s, burst r %.0f dmg %.0f falloff %.1f" % [d, f.end - f.t0, f.top, f.r, f.d, f.f])


func _next() -> void:
	Input.action_release("rack_fire")
	if ci + 1 < cases.size():
		var c: Dictionary = cases[ci + 1]
		c["rack"] = c.hands[0]
	super()


## The base puts the hands' guns in the livery: here the rack goes in its place.
func _livery(liv: Dictionary) -> Dictionary:
	liv = {"rifle": "type87v3", "rifle_r": "type87v3", "rifle_l": "type87v3", "pintle": "t87", "rack": cs.rack}
	return liv
