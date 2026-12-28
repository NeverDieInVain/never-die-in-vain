class_name DImpactTest
extends Node
## Test (--dimpact-test[=<suite>], in the debug scene destroyer_impact): the Destroyer-class
## collision model (DestroyerImpact) through the real contacts (Swarm._charge, main.gd _body_hit).
## One Destroyer at a time is brought in and held at a share of its own top speed and on a fixed
## heading (Swarm "dfv" / "dfy") into the TSF; then 9 s are watched: the damage to each part, the
## knock-down, the get-up, crippled, death. Each case prints a DTEST line; a DTEST SUMMARY at the end.
##   rams (default): your TSF standing, fleeing (running ahead of it), running head-on into it, a
##                  glancing contact, a blow while it's down (it stays down); at 40 / 70 / 100% of
##                  its top speed; from above (falling onto one at 50% at 5 / 15 / 25 / 40 m/s); an
##                  AI wingman (01, parked) at 70% and 100%.
##   pod_on / pod_off: your machine crippled, you eject; a Destroyer charging 01 with the pod on its
##                  line (crushed under foot) or 60 m off it (it doesn't turn for it); then (pod_off)
##                  Tank- and Soldier-class brought in nearer 01 than the pod: they go for the pod.
## Never real saves (a debug scene's run is a test: Crash.test_path). Quits when done.

var m  # main.gd
var suite := "rams"
var _cases: Array = []
var _ci := -1
var _st := ""  # "settle" | "run" | "watch" | "done"
var _t := 0.0  # s in this state
var _c: Dictionary = {}  # the Destroyer of this case
var _case: Dictionary = {}
var _p0 := Vector3.ZERO
var _yaw0 := 0.0
var _was := {}
var _hit_t := -1.0
var _res := {}
var _rows: Array = []
var _victim  # PilotMech | Wingman
var _w0 := Vector3.ZERO  # 01's spot
var _hold_y := NAN  # falling cases: the feet's height held until it's over the Destroyer
var _minpod := INF
var _pod_at := Vector3.ZERO
var _small: Array = []
var _pod_t := 0.0
var _small_log_t := 0.0
var _pod_hits := 0


func setup(main_node) -> void:
	m = main_node
	process_physics_priority = -10  # (before main.gd's tick: the held states are what it steps)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dimpact-test="):
			suite = a.substr(15)
	_p0 = m.player.pos
	_yaw0 = m.player.yaw
	var w1: Wingman = m._wingman(1)
	_w0 = w1.pos if w1 != null else _p0
	match suite:
		"pod_on", "pod_off":
			_cases = [{"id": suite, "kind": "pod"}]
		"shield_ram":  # (ShieldBlock's THE RAM; run with --shield --shieldhold: walked in (no ram), then flown in with plates at 180 km/h (no ram), 330 and 450, then at 450 with none)
			_cases.append({"id": "shield_walk", "kind": "ram", "f": 0.7, "mode": "headon"})
			for v in [50.0, 92.0, 125.0]:
				_cases.append({"id": "shield_ram_%d" % roundi(v), "kind": "ram", "f": 0.7, "mode": "stand", "fly": v})
			_cases.append({"id": "shield_ram_125_noplate", "kind": "ram", "f": 0.7, "mode": "stand", "fly": 125.0, "noplate": true})
		"corpse":  # (a DEAD Destroyer-class lying in the way: walked into at 8 m/s, flown into at 30 and 70 m/s: nothing should touch the machine)
			for v in [8.0, 30.0, 70.0]:
				_cases.append({"id": "corpse_%d" % roundi(v), "kind": "ram", "f": 0.0, "mode": "stand", "fly": v, "corpse": true})
			_cases.append({"id": "control_70_55m_wide", "kind": "ram", "f": 0.0, "mode": "stand", "fly": 70.0, "corpse": true, "across": 55.0})  # (the same flight past it: what the debug scene's ground does on its own)
		"shield_dash":  # (a hard dash and the block on a charge; run with --shield --shieldhold --hdlog, --jumpstyle=ff and =std: dashed into it, with plates and with none, then blocked standing and dashed out of the slide)
			for np in [false, true]:
				_cases.append({"id": "dash_into" + ("_noplate" if np else ""), "kind": "ram", "f": 0.7, "mode": "stand", "dash_at": 34.0, "noplate": np})
				_cases.append({"id": "dash_out" + ("_noplate" if np else ""), "kind": "ram", "f": 0.7, "mode": "stand", "dash_after": 0.25, "noplate": np})
		_:
			for f in [0.4, 0.7, 1.0]:
				_cases.append({"id": "stand_%d" % roundi(f * 100), "kind": "ram", "f": f, "mode": "stand"})
			for f in [0.4, 0.7, 1.0]:
				_cases.append({"id": "flee_%d" % roundi(f * 100), "kind": "ram", "f": f, "mode": "flee"})
			for f in [0.4, 0.7]:
				_cases.append({"id": "headon_%d" % roundi(f * 100), "kind": "ram", "f": f, "mode": "headon"})
			_cases.append({"id": "glance_100", "kind": "ram", "f": 1.0, "mode": "stand", "across": 10.0})
			_cases.append({"id": "stand_70_then_bitten", "kind": "ram", "f": 0.7, "mode": "stand", "bite": true})
			for sink in [5.0, 15.0, 25.0, 40.0]:
				_cases.append({"id": "top_sink_%d" % roundi(sink), "kind": "top", "f": 0.5, "sink": sink})
			for f in [0.7, 1.0]:
				_cases.append({"id": "wing01_%d" % roundi(f * 100), "kind": "ram", "f": f, "mode": "stand", "who": "wing"})
	print("DTEST suite %s: %d cases" % [suite, _cases.size()])
	_next()


func _next() -> void:
	_ci += 1
	if _ci >= _cases.size():
		_finish()
		return
	_case = _cases[_ci]
	_st = "settle"
	_t = 0.0
	_c = {}
	_hit_t = -1.0
	_hold_y = NAN
	_victim = m._wingman(1) if String(_case.get("who", "me")) == "wing" else m.player
	_reset_me()
	if _victim is Wingman:
		_reset_wing(_victim)


## Your machine whole and standing on the start spot again (between cases).
func _reset_me() -> void:
	var p: PilotMech = m.player
	if not p.alive or p.phase != "mech":
		return
	m.last_resort.reset()
	p.parts = PilotMech.PART_MAX.duplicate()
	p.downed = false
	p.pinned = false
	p.stun_t = 0.0
	p.stun_rise = false
	p.rise_from_stun = false
	p.rise_t = 0.0
	p.roll = 0.0
	p.pitch = 0.0
	p.jump_lost = false
	p.hover = false
	p.noe = false
	p.vel = Vector3.ZERO
	p.auto = {}
	p.pos = Vector3(_p0.x, Terrain.height(_p0.x, _p0.z), _p0.z)
	p.yaw = _yaw0
	p.yaw_target = _yaw0
	p.grounded = true
	p.prev_pos = p.pos
	p._dimp_t = 0.0
	Game.swarm.shake_off(p.slot, 99)


func _reset_wing(w: Wingman) -> void:
	w.parts = PilotMech.PART_MAX.duplicate()
	w.downed = false
	w.pinned = false
	w.stun_t = 0.0
	w._rise_t = 0.0
	w._dimp_t = 0.0
	w._decide_t = -1.0
	w.vel = Vector3.ZERO
	w.pos = Vector3(_w0.x, Terrain.height(_w0.x, _w0.z), _w0.z)
	w.yaw = _yaw0
	w.story_park = true
	w.model.fallen = false
	w.model.down_lethal = false


func _fwd(yaw: float) -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


func _bring(at: Vector3, face: Vector3, v: float, prey) -> Dictionary:
	var sw: Swarm = Game.swarm
	var c: Dictionary = sw.story_bring("destroyer", at, face)
	if c.is_empty():
		print("DTEST FAIL: no Destroyer to bring")
		return c
	Swarm.set_bv(c, v)
	if v > 0.0:
		c["dfv"] = v
		c["dfy"] = float(Swarm.byaw(c))
	sw._cd[int(c["id"])] = 0.0
	if prey != null:
		sw.story_prey(c, prey)
	return c


func _physics_process(dt: float) -> void:
	if m == null or _st == "done":
		return
	_t += dt
	if String(_case.get("kind", "")) == "pod":
		_pod_tick(dt)
		return
	match _st:
		"settle":
			if _t >= 1.5:
				_start_case()
		"run":
			_run_tick()
		"watch":
			_watch_tick()


func _start_case() -> void:
	var sw: Swarm = Game.swarm
	var who = _victim
	var top := Swarm._d_top(0)  # (replaced below by the one brought's own)
	var at: Vector3 = who.pos
	var f := float(_case.get("f", 1.0))
	if String(_case["kind"]) == "top":
		# One running across under you at f of its top speed; you're held 1.5 m over its back,
		# sinking, until it's under you: then you drop onto it.
		var dir := _fwd(_yaw0 + PI * 0.5)
		_c = _bring(at - dir * 140.0, dir, 0.0, who)
		top = Swarm._d_top(int(_c["id"]))
		_c["dfv"] = f * top
		_c["dfy"] = atan2(-dir.x, -dir.z)
		Swarm.set_bv(_c, f * top)
		_hold_y = Swarm.bpos(_c).y + 16.4  # (its feet just under the top of its frill: it runs into them)
	else:
		var dir := -_fwd(_yaw0)  # (it comes from ahead of you, heading the way you face's opposite)
		var start: Vector3 = at - dir * 160.0 + Vector3(-dir.z, 0.0, dir.x) * float(_case.get("across", 0.0))
		_c = _bring(start, dir, 1.0, who)
		top = Swarm._d_top(int(_c["id"]))
		_c["dfv"] = f * top
		_c["dfy"] = atan2(-dir.x, -dir.z)
		Swarm.set_bv(_c, f * top)
		if bool(_case.get("corpse", false)):
			sw.hit(_c, 99999.0, Vector3.ZERO)  # (dead where it stands, in the machine's way)
		if who == m.player:
			match String(_case.get("mode", "stand")):
				"flee":
					m.player.yaw = _yaw0 + PI
					m.player.yaw_target = m.player.yaw
					m.player.auto = {"w": 1.0, "dodge": false}
				"headon":
					m.player.auto = {"w": 1.0, "dodge": false}
	_case["top"] = top
	_was = who.parts.duplicate()
	_st = "run"
	_t = 0.0


func _run_tick() -> void:
	var who = _victim
	var p: PilotMech = m.player
	if not is_nan(_hold_y):
		var cp: Vector3 = Swarm.bpos(_c)
		var flat := Vector2(cp.x - p.pos.x, cp.z - p.pos.z).length()
		if flat > 21.0:
			p.pos.y = _hold_y
			p.vel = Vector3(0.0, -float(_case["sink"]), 0.0)
			p.grounded = false
			p.hover = false
		else:
			_hold_y = NAN  # (released, sinking: its frill comes under it)
	if _case.has("fly") and who == p and p._dimp_t <= 0.0 and p.tumble_t <= 0.0:
		p.vel = _fwd(_yaw0) * float(_case["fly"])  # (held at that speed along the ground, at the Destroyer)
		if ShieldBlock.me != null:
			ShieldBlock.me.plates = 0 if bool(_case.get("noplate", false)) else ShieldBlock.PLATES
	if suite == "shield_dash" and ShieldBlock.me != null and p._dimp_t <= 0.0:
		ShieldBlock.me.plates = 0 if bool(_case.get("noplate", false)) else ShieldBlock.PLATES
		var dc: Vector3 = Swarm.bpos(_c)
		if _case.has("dash_at") and not _case.has("dashed") and Vector2(dc.x - p.pos.x, dc.z - p.pos.z).length() <= float(_case["dash_at"]):
			_case["dashed"] = true
			p._hd_start(HardDash.K_FWD)
	if who._dimp_t > 0.0 or (who == p and (p.downed or p.pinned)) or (who is Wingman and (who.downed or who.pinned)) or not who.alive:
		_hit_t = _t
		_res = {"v": float(Swarm.bv_or(_c, 0.0)), "vme": Vector2(who.vel.x, who.vel.z).length()}
		_res["at"] = who.pos
		_st = "watch"
		_t = 0.0
		if bool(_case.get("bite", false)):
			_case["bite_at"] = 3.5
		return
	if _case.has("corpse") and (Swarm.bpos(_c) - p.pos).dot(_fwd(_yaw0)) < -40.0:
		_row("PASSED THE CORPSE (stopped 40 m beyond it)", {})  # (the flight goes no further: later scenery is not the corpse)
		_cleanup()
		return
	if _t > (34.0 if String(_case.get("mode", "")) == "flee" else (30.0 if _case.has("corpse") else 12.0)):
		_row("NO CONTACT" + (" (outran it)" if String(_case.get("mode", "")) == "flee" else ""), {})
		_cleanup()


func _watch_tick() -> void:
	var who = _victim
	var p: PilotMech = m.player
	if who == p:
		p.auto = {}
	if suite == "shield_dash":
		_dash_watch(p)
	if _t > 1.2 and not _c.is_empty() and Swarm.balive(_c):
		Game.swarm.hit(_c, 99999.0, Vector3.ZERO)  # (gone: it doesn't come round for another go)
	if _case.has("bite_at") and _t >= float(_case["bite_at"]):
		_case.erase("bite_at")
		var flat: bool = p.pinned and p.stun_t > 0.0
		var before := p.stun_t
		m._on_player_hit("legs", 6.0, "warrior")  # (a Soldier-class at it while it lies there)
		print("DTEST %s: bitten at +%.1f s while %s (stun %.1f -> %.1f)" % [_case["id"], _t, "flat" if flat else "up", before, p.stun_t])
	var flat_now: bool = who.pinned if who is Wingman else p.pinned
	var down_now: bool = who.downed
	if flat_now:
		_res["flat"] = true
		_res["flat_t"] = float(_res.get("flat_t", 0.0)) + get_physics_process_delta_time()
	if down_now:
		_res["down"] = true
	if _res.get("flat", false) and not flat_now and not down_now and who.alive and not _res.has("up_at"):
		_res["up_at"] = _t
	if who is Wingman and (who as Wingman).panic != "":
		_res["panic"] = (who as Wingman).panic
	if _t >= 9.0 or (not who.alive) or (who.phase != "mech"):
		_row("", _res)
		_cleanup()


## shield_dash: how long the machine's units dash after the block met the Destroyer-class, and how far that takes it.
func _dash_watch(p: PilotMech) -> void:
	if _case.has("dash_after") and not _case.has("dashed") and _t >= float(_case["dash_after"]):
		_case["dashed"] = true
		_res["at"] = p.pos
		p._hd_start(HardDash.K_RIGHT)
	if p.hd_phase == HardDash.PHASE_BURN:
		_res["burn"] = float(_res.get("burn", 0.0)) + get_physics_process_delta_time()
		_res["burn_v"] = maxf(float(_res.get("burn_v", 0.0)), Vector2(p.vel.x, p.vel.z).length())
	if _t >= 1.9 and not _res.has("moved"):
		var mv: Vector3 = p.pos - Vector3(_res["at"])
		_res["moved"] = mv.length()
		print("DTEST SHIELD DASH %s: the units burning %.2f s after the block, %.0f m/s at most, moved %.0f m ahead and %.0f m right, tumbled %s" % [_case["id"],
			float(_res.get("burn", 0.0)), float(_res.get("burn_v", 0.0)), mv.dot(_fwd(_yaw0)), mv.dot(_fwd(_yaw0 - PI * 0.5)), p.tumble_t > 0.0 or p.pinned])


func _row(note: String, r: Dictionary) -> void:
	var who = _victim
	var dl := ""
	var tot := 0.0
	for pn in ["torso", "head", "l_arm", "r_arm", "l_leg", "r_leg", "l_jump", "r_jump", "l_pintle", "r_pintle"]:
		if who.parts.has(pn):
			var d := float(_was.get(pn, 0.0)) - float(who.parts[pn])
			tot += d
			dl += " %s %.0f" % [pn.replace("_", ""), d]
	var crip: bool = (who.crippled() if who == m.player else (who.downed or who._crippled())) or bool(r.get("down", false))
	var line := "DTEST %-22s %s v %4.1f m/s (%3.0f%% top)  dmg[%s ] total %.0f  knocked %s  flat %.1f s  got_up %s  down_for_good %s  crippled %s  dead %s%s%s" % [
		_case["id"], "me" if who == m.player else who.callsign, float(r.get("v", 0.0)), float(r.get("v", 0.0)) / float(_case.get("top", 56.0)) * 100.0,
		dl, tot, "yes" if r.get("flat", false) or r.get("down", false) else "no", float(r.get("flat_t", 0.0)),
		("yes (+%.1f s)" % float(r["up_at"])) if r.has("up_at") else "no", "yes" if r.get("down", false) else "no", "yes" if crip else "no",
		("yes (%s)" % who.cause) if not who.alive else "no", (" panic %s" % r["panic"]) if r.has("panic") else "", (" " + note) if note != "" else ""]
	print(line)
	_rows.append({"id": _case["id"], "dead": not who.alive, "got_up": r.has("up_at"), "down": r.get("down", false), "flat": r.get("flat", false), "note": note})


func _cleanup() -> void:
	if not _c.is_empty() and Swarm.balive(_c):
		Game.swarm.hit(_c, 99999.0, Vector3.ZERO)
	if _victim is Wingman:
		var w: Wingman = _victim
		if w.alive and w.phase == "mech" and (w.panic != "" or w._sd_t > 0.0):
			print("DTEST %s: 01 chose %s (its own last resort)" % [_case["id"], w.panic])
	if not m.player.alive:
		print("DTEST: you're dead: the rest can't run")
		_finish()
		return
	_next()


func _finish() -> void:
	_st = "done"
	var bad := []
	for r in _rows:
		var id := String(r["id"])
		if String(r["note"]) == "NO CONTACT":
			bad.append(id + " no contact")
		elif bool(r["dead"]) and not id.begins_with("wing"):
			bad.append(id + " died")
		if id.begins_with("top_") and bool(r["dead"]):
			bad.append(id + " killed from above")
	if suite == "rams":
		print("DTEST SUMMARY %s: %d cases%s" % ["PASS" if bad.is_empty() else "FAIL", _rows.size(), ("; " + ", ".join(bad)) if not bad.is_empty() else ""])
	get_tree().create_timer(1.0).timeout.connect(func() -> void: get_tree().quit())


# --- the pod ---

func _pod_tick(dt: float) -> void:
	var p: PilotMech = m.player
	var sw: Swarm = Game.swarm
	match _st:
		"settle":
			if _t >= 1.5 and p.phase == "mech":
				p.break_part("legs")  # crippled (down on its stumps): it may eject
				if m.last_resort.can_eject():
					m.last_resort.press_eject()
					print("DTEST pod: ejected at %.1f s" % m.mission_t)
				_st = "eject"
				_t = 0.0
		"eject":
			if p.phase == "pod" and p.grounded and _t > 1.0:
				_pod_at = p.pos
				var w1: Wingman = m._wingman(1)
				var to_w: Vector3 = Vector3(w1.pos.x - _pod_at.x, 0.0, w1.pos.z - _pod_at.z).normalized()
				# 01 parked 140 m beyond the pod (its charge's last stretch is dead straight: Swarm D_WEAVE_NEAR)
				var wp: Vector3 = _pod_at + to_w * 140.0
				w1.pos = Vector3(wp.x, Terrain.height(wp.x, wp.z), wp.z)
				_w0 = w1.pos
				var side := Vector3(-to_w.z, 0.0, to_w.x)
				var off := 0.0 if suite == "pod_on" else 60.0
				var start: Vector3 = _pod_at - to_w * 120.0 + side * off
				var aim: Vector3 = w1.pos + side * off - start  # (its charge at 01, on the line through the pod or 60 m off it)
				_c = _bring(start, aim, 0.0, null)  # (no prey given: it picks its own)
				print("DTEST pod: pod landed at %s, 01 %.0f m beyond it; a Destroyer %.0f m behind the pod, %.0f m off the line, charging (its own choice of target)" % [
					_pod_at.round(), Vector2(w1.pos.x - _pod_at.x, w1.pos.z - _pod_at.z).length(), 120.0, off])
				_st = "run"
				_t = 0.0
		"run":
			if not _c.is_empty() and Swarm.balive(_c):
				var cp: Vector3 = Swarm.bpos(_c)
				var dpod := Vector2(cp.x - _pod_at.x, cp.z - _pod_at.z).length()
				_minpod = minf(_minpod, dpod)
				if fmod(_t, 1.0) < dt:
					var yaw := float(Swarm.byaw(_c))
					var f := _fwd(yaw)
					var to_pod := Vector3(_pod_at.x - cp.x, 0.0, _pod_at.z - cp.z)
					var to_w: Vector3 = m._wingman(1).pos - cp
					print("DTEST pod t %.0f: destroyer v %.1f, %.0f m from the pod; heading off the pod %.0f deg, off 01 %.0f deg; its prey %s" % [_t, float(Swarm.bv_or(_c, 0.0)),
						dpod, rad_to_deg(f.angle_to(to_pod)), rad_to_deg(f.angle_to(Vector3(to_w.x, 0, to_w.z))), _prey_of(_c)])
			var gone := false
			if not _c.is_empty() and Swarm.balive(_c):
				var cp2: Vector3 = Swarm.bpos(_c)
				var past := (cp2 - _pod_at).dot(_fwd(float(Swarm.byaw(_c))))
				gone = past > 45.0  # (past the pod and on its way: taken away before it reaches 01)
			if not p.alive or _t > 14.0 or gone:
				print("DTEST POD %s: closest pass %.1f m; pilot %s%s" % [suite, _minpod, "dead (%s)" % p.cause if not p.alive else "alive",
					", pod hull %.0f" % m.last_resort.pod_hull if p.alive else ""])
				var ok: bool = (suite == "pod_on" and not p.alive and p.cause == "TRAMPLED") or (suite == "pod_off" and p.alive and _minpod > 20.0)
				print("DTEST POD %s %s" % [suite, "PASS" if ok else "FAIL"])
				if suite == "pod_off" and p.alive:
					if not _c.is_empty() and Swarm.balive(_c):
						sw.hit(_c, 99999.0, Vector3.ZERO)
					_bring_small()
					_st = "small"
					_t = 0.0
				else:
					_finish()
		"small":
			_pod_hits = maxi(_pod_hits, m.last_resort.pod_clingers)
			_small_log_t -= dt
			if _small_log_t <= 0.0:
				_small_log_t = 2.0
				var s := ""
				for c in _small:
					if Swarm.balive(c):
						var cp: Vector3 = Swarm.bpos(c)
						s += " %s %.0f/%.0f" % [String(Swarm.bkind(c)).substr(0, 1), Vector2(cp.x - _pod_at.x, cp.z - _pod_at.z).length(),
							Vector2(cp.x - m._wingman(1).pos.x, cp.z - m._wingman(1).pos.z).length()]
				print("DTEST small t %.0f: (kind pod-m/01-m)%s  pod hull %.0f clingers %d" % [_t, s, m.last_resort.pod_hull, m.last_resort.pod_clingers])
			if not p.alive or _t > 30.0:
				var nearer := 0
				for c in _small:
					var cp: Vector3 = Swarm.bpos(c)
					if Vector2(cp.x - _pod_at.x, cp.z - _pod_at.z).length() < Vector2(cp.x - m._wingman(1).pos.x, cp.z - m._wingman(1).pos.z).length():
						nearer += 1
				var ok: bool = not p.alive or m.last_resort.pod_hull < LastResort.POD_HULL or _pod_hits > 0
				print("DTEST SMALL %s: %d of %d small BETA ended nearer the pod than 01; pod hull %.0f, most clingers %d, pilot %s" % ["PASS" if ok else "FAIL",
					nearer, _small.size(), m.last_resort.pod_hull, _pod_hits, "dead (%s)" % p.cause if not p.alive else "alive"])
				_finish()


func _prey_of(c: Dictionary) -> String:
	var sw: Swarm = Game.swarm
	var id := int(c["id"])
	var d := float(sw._nd[id])
	var best := ""
	for t in sw.targets:
		if t.alive and absf(Vector2(t.sim_pos.x - Swarm.bpos(c).x, t.sim_pos.z - Swarm.bpos(c).z).length() - d) < 2.0:
			best = "me (%s)" % t.phase if t == m.player else String(t.get("callsign"))
	return best if best != "" else "?"


## Tank- and Soldier-class brought in nearer 01 than the pod (by distance), with no prey given.
func _bring_small() -> void:
	var w1: Wingman = m._wingman(1)
	var mid: Vector3 = _pod_at.lerp(w1.pos, 0.62)
	var side := Vector3(-(w1.pos - _pod_at).z, 0.0, (w1.pos - _pod_at).x).normalized()
	for i in 4:
		for kind in ["tank", "warrior"]:
			var at: Vector3 = mid + side * (40.0 + 12.0 * i) * (1.0 if kind == "tank" else -1.0)
			var c: Dictionary = Game.swarm.story_bring(kind, _p0 + _fwd(_yaw0) * 5000.0, w1.pos - at)  # (one still in its formation)
			if not c.is_empty():
				Swarm.set_bpos(c, Vector3(at.x, Terrain.height(at.x, at.z), at.z))
				Game.swarm._place(c)
				_small.append(c)
	print("DTEST small: %d Tank- and Soldier-class brought in %.0f m from 01, %.0f m from the pod" % [_small.size(),
		Vector2(mid.x - w1.pos.x, mid.z - w1.pos.z).length(), Vector2(mid.x - _pod_at.x, mid.z - _pod_at.z).length()])
