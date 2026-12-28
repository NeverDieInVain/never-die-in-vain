extends "res://scripts/main_combat.gd"
## Part of main.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 5 of 9: latch/pin handling, trailer, BETA and corpse cameras
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is main.gd, which extends the top layer.



func _self_cleared() -> bool:
	return mission_t - _self_clear_t < SELF_CLEAR_S


func _story_id() -> String:
	return String(mission_data.get("id", Game.mission_id))


func _on_latched(count: int, parts := PackedByteArray()) -> void:
	if player.phase != "mech":
		if player.phase == "pod":
			if not player.grounded:
				count = 0  # (in the air, or in a hand: nothing's on it. A guest: the host's last count from before it heard of the J)
			if count > last_resort.pod_clingers:
				sfx.play("latch", -4.0)
			last_resort.pod_clingers = count  # on the pod's armour, gnawing at it
			if last_resort.epod != null and is_instance_valid(last_resort.epod):
				last_resort.epod.set_clingers(count, swarm.latched_seeds(player.slot) if swarm != null else PackedFloat32Array())  # (and seen on it: EjectPod.set_clingers)
				if shots_dir != "" or DebugScenes.current != "":
					LogBatch.out("POD CLINGERS at %.1f s: %d on the pod, %d drawn on the block" % [mission_t, count, last_resort.epod._clingers.size()])
		elif count > 0:
			last_resort.eaten("tank")  # a Tank-class lands on you
		return
	cling_parts = parts
	cling_spots = []
	for i in count:
		cling_spots.append(Swarm.CLING_PARTS[clampi(int(parts[i]), 0, Swarm.CLING_PARTS.size() - 1)] if i < parts.size() else "torso")
	var seeds: PackedFloat32Array = swarm.latched_seeds(player.slot) if swarm != null else PackedFloat32Array()
	var fp_spots: Array = []
	var fp_seeds := PackedFloat32Array()
	for i in cling_spots.size():
		if cling_spots[i] in FpArms.CLING_SPOTS:
			fp_spots.append(cling_spots[i])
			fp_seeds.append(seeds[i] if i < seeds.size() else 0.0)
	var cq := Hitch.t()
	fp_arms.set_clingers(fp_spots, fp_seeds)  # (the ones the cockpit can see, each its own looks)
	cq = Hitch.lap2("latch.fp_arms", cq)
	player_model.set_clingers(count, parts, seeds)  # (seen from outside: the chase view, the EXT CAM)
	cq = Hitch.lap2("latch.model", cq)
	_max_latched = maxi(_max_latched, count)
	if count > player.latched:
		sfx.play("latch", -4.0)
		if count >= 2:  # one clinger isn't worth a shout; a pair or more is
			radio.event("latched", false, true)
			_me("me_latched", 45.0)
		if count >= PilotMech.SWAMP_N and not player.downed and player.alive:
			player.knock_down("SWAMPED")  # too many at once: dragged over for good (the breach)
		elif not player.pinned and not player.downed and player.alive and player.agl < PilotMech.PIN_AGL:
			# Each new one with a pile already on might bring the machine down under them (pinned).
			var ch := PilotMech.pin_chance(player.latched)
			if ch > 0.0 and randf() < ch:
				player.pin()
			if ch > 0.0 and shots_dir != "":
				LogBatch.out("PINROLL me: %d on, chance %.0f%% -> %s" % [count, ch * 100.0, "PINNED" if player.pinned else "held"])
	elif count == 0 and player.latched > 0:
		if _max_latched >= 2 and not _self_cleared():  # (the wing's "got them off", your thanks: not when you did it yourself)
			radio.event("latched_clear")
			_me("me_clear", 45.0)
		_max_latched = 0
	player.latched = count
	hud.latched = count
	if player.pinned and count <= PilotMech.PIN_FREE:
		player.unpin()


## Pinned under the Tank-class (or back up): the pilot's panic, the wing's answer.
func _on_pinned(on: bool) -> void:
	if player.stun_t > 0.0 or player.stun_rise:
		# Knocked flat by a Destroyer-class (PilotMech.stun), not under Tank-class: its own calls (_destroyer_blow).
		if shots_dir != "" or _dimpact_log:
			LogBatch.out("%s me at %.1f s (%d on the hull)" % ["FLAT" if on else "GETTING UP", mission_t, player.latched])
		return
	if on:
		sfx.play("trample", -6.0, 0.05)
		# Tsukikage: "They're on you! Hold still, I'll shoot them off!" (unless it's on the air
		# already), after the pilot's own scream (both urgent: the last one queued goes first).
		var on_air: bool = (not radio.current.is_empty() and radio.current[0] == "latched") or radio.queue.any(func(q): return q[0] == "latched")
		if not on_air:
			radio.event("latched", true, true)
		_me("me_getoff", 15.0, true)
	elif not player.downed:
		# Free: a scream still waiting its turn would come too late.
		radio.queue = radio.queue.filter(func(q): return q[0] != "me_getoff")
		if not _self_cleared():
			radio.event("latched_clear", true)
	else:
		return  # (pinned, then swamped: the knock-down has its own calls)
	if shots_dir != "":
		LogBatch.out("%s me at %.1f s (%d on the hull)" % ["PINNED" if on else "UNPINNED", mission_t, player.latched])
func _trailer_cam(dt: float) -> void:
	var at: Vector3
	var syaw := 0.0
	if _tr_cam[0] == "me":  # (v6: the player's spot, its machine hidden: the middle of a ring of TSFs)
		at = player.pos
		syaw = player.yaw
	elif _tr_cam[0] == "fort":
		var fo: Node = null
		for n in world_root.get_children():
			if n is FortClass:
				fo = n
				break
		if fo == null:
			return
		at = fo.pos
		syaw = float(fo.yaw)
	elif _tr_cam[0].begins_with("at"):  # ("at<x>_<z>": a fixed spot on the ground, facing -Z; captures of a place)
		var xz := _tr_cam[0].substr(2).split("_")
		at = Vector3(float(xz[0]), 0.0, float(xz[1]))
		at.y = Terrain.height(at.x, at.z)
		syaw = 0.0
	elif _tr_cam[0].begins_with("ally_"):  # ("ally_<type>": the first live allied unit of that type, e.g. ally_a10: a walker TSA filmed)
		var su = null
		if Game.allies != null:
			for u in Game.allies.vehicles:
				if u != null and u.alive and String(u.type) == _tr_cam[0].substr(5):
					su = u
					break
		if su == null:
			return
		at = su.pos
		syaw = float(su.yaw)
	elif _tr_cam[0].is_valid_int():
		var w: Wingman = _wingman(int(_tr_cam[0]))
		if w == null:
			return
		at = w.pos  # (world; the camera follows it as drawn)
		syaw = w.yaw
	else:
		if _tr_beta.is_empty() or not Swarm.balive(_tr_beta):
			_tr_beta = {}
			var ref: Wingman = _wingman(2)
			var from: Vector3 = _tr_beta_last if _tr_beta_last != Vector3.INF else (ref.pos if ref else player.pos)  # (its last one gone: the nearest to where it was)
			var bd := 1.0e9
			for c in swarm.creatures:
				if Swarm.bkind(c) == String(_tr_cam[0]) and Swarm.balive(c):
					var d := Swarm.bpos(c).distance_to(from)
					if d < bd:
						bd = d
						_tr_beta = c
		if _tr_beta.is_empty():
			return
		at = Swarm.bpos(_tr_beta)
		_tr_beta_last = at
		syaw = float(Swarm.byaw(_tr_beta))
	_tr_t += dt
	var mode := String(_tr_cam[1]) if _tr_cam.size() > 1 else "chase"
	var a := float(_tr_cam[2]) if _tr_cam.size() > 2 else NAN
	var b := float(_tr_cam[3]) if _tr_cam.size() > 3 else NAN
	if _tr_yaw == INF:
		_tr_yaw = syaw
	_tr_yaw = lerp_angle(_tr_yaw, syaw, clampf(dt * 2.0, 0.0, 1.0))
	var yb := Basis(Vector3.UP, _tr_yaw)
	var eye := at
	var look := at + Vector3(0, 8, 0)
	var fov := 62.0
	match mode:
		"chase":
			eye = at + yb * Vector3(0, b if not is_nan(b) else 13.0, a if not is_nan(a) else 40.0)
			look = at + yb * Vector3(0, 5, -90)
		"low":
			eye = at + yb * Vector3(9, 2.5, a if not is_nan(a) else 24.0)
			look = at + yb * Vector3(-2, 12, -70)
			fov = 66.0
		"side":
			eye = at + yb * Vector3(-(a if not is_nan(a) else 45.0), 9, 4)
			look = at + Vector3(0, 8, 0)
			fov = 50.0
		"front":
			eye = at + yb * Vector3(0.35 * (a if not is_nan(a) else 23.0), b if not is_nan(b) else 10.0, -(a if not is_nan(a) else 50.0))
			look = at + Vector3(0, float(_tr_cam[4]) if _tr_cam.size() > 4 else 8.0, 0)  # (b its height, a 5th the look's: a small subject's close-up)
			fov = 58.0
		"flyby":
			if _tr_fix == Vector3.INF:
				_tr_fix = at + yb * Vector3(b if not is_nan(b) else 30.0, 0, -(a if not is_nan(a) else 240.0))
				_tr_fix.y = Terrain.height(_tr_fix.x, _tr_fix.z) + 4.0
			eye = _tr_fix
			look = at + Vector3(0, 8, 0)
			fov = 50.0
		"orbit":
			var ang := mission_t * 0.35
			var r := a if not is_nan(a) else 45.0
			eye = at + Vector3(sin(ang) * r, b if not is_nan(b) else 10.0, cos(ang) * r)
			look = at + Vector3(0, float(_tr_cam[4]) if _tr_cam.size() > 4 else 8.0, 0)  # (a 5th: the look's height, a small subject's close-up)
			fov = 55.0
		"dolly":
			eye = at + yb * Vector3(a if not is_nan(a) else 28.0, 7.0, -(b if not is_nan(b) else 40.0) + _tr_t * 14.0)
			look = at + Vector3(0, 9, 0)
			fov = 54.0
		"crane":
			var s := smoothstep(0.0, a if not is_nan(a) else 6.0, _tr_t)
			eye = at + yb * Vector3(5.0, lerpf(2.0, b if not is_nan(b) else 45.0, s), lerpf(16.0, 55.0, s))
			look = at + yb * Vector3(0, lerpf(14.0, 0.0, s), -120)
			fov = 60.0
		"top":
			eye = at + Vector3(0, a if not is_nan(a) else 70.0, 0) + yb * Vector3(0, 0, 8)
			look = at + yb * Vector3(0, 0, -12)
			fov = 62.0
		"under":
			if _tr_fix == Vector3.INF:
				_tr_fix = at + yb * Vector3(b if not is_nan(b) else 6.0, 0, -(a if not is_nan(a) else 160.0))
				_tr_fix.y = Terrain.height(_tr_fix.x, _tr_fix.z) + 1.6
			eye = _tr_fix
			look = at + Vector3(0, 9, 0)
			fov = 74.0
		"tele":
			eye = at + yb * Vector3(a if not is_nan(a) else 260.0, b if not is_nan(b) else 14.0, -30.0)
			look = at + Vector3(0, 9, 0)
			fov = 12.0
		"shoulder":
			eye = at + yb * Vector3(5.5, 17.5, a if not is_nan(a) else 12.0)
			look = at + yb * Vector3(-1, 8, -80)
			fov = 64.0
		"whip":
			var ang2 := _tr_t * 1.1
			var r2 := a if not is_nan(a) else 28.0
			eye = at + Vector3(sin(ang2) * r2, b if not is_nan(b) else 6.0, cos(ang2) * r2)
			look = at + Vector3(0, 9, 0)
			fov = 60.0
	look += yb * _tr_look
	if _tr_shake > 0.0:
		var n := mission_t
		eye += Vector3(sin(n * 1.7) + 0.5 * sin(n * 4.3), 0.6 * sin(n * 2.3 + 1.0), cos(n * 1.3) + 0.4 * sin(n * 5.1)) * 0.35 * _tr_shake
	if _tr_fov > 0.0:
		fov = _tr_fov
	if _tr_smooth > 0.0:
		# (eased relative to a smoothed subject point: no lag behind a machine doing 95 m/s, only its jolts)
		if _tr_eye_s == Vector3.INF:
			_tr_eye_s = eye - at
			_tr_look_s = look - at
			_tr_at_s = at
			_tr_at_v = Vector3.ZERO
		var k := 1.0 - exp(-dt / _tr_smooth)
		var v := (at - _tr_at_s) / maxf(dt, 0.001)
		_tr_at_v = _tr_at_v.lerp(v, k)
		_tr_at_s = (_tr_at_s + _tr_at_v * dt).lerp(at, k)
		_tr_eye_s = _tr_eye_s.lerp(eye - at, k)
		_tr_look_s = _tr_look_s.lerp(look - at, k)
		eye = _tr_at_s + _tr_eye_s
		look = _tr_at_s + _tr_look_s
	if DriftCavern.on and DriftCavern.inside(at):
		# (in BEACHHEAD's drift cavern: over its floor and under its roof, never thrown up onto the hill over it)
		eye.y = clampf(eye.y, DriftCavern.floor_at(eye.x, eye.z, at.y) + 1.5 if DriftCavern.floor_at(eye.x, eye.z, at.y) > -INF else at.y,
			maxf(DriftCavern.ceil_at(eye.x, eye.z) - 3.0, at.y + 2.0) if DriftCavern.ceil_at(eye.x, eye.z) > -INF else at.y + 6.0)
	elif SeawallHangar.inside(at):
		eye = SeawallHangar.cam_fix(eye, at)  # (in THE SEAWALL's box hangar: inside its walls and under its roof, not up on the hill over it)
	else:
		eye.y = maxf(eye.y, Terrain.height(eye.x, eye.z) + 1.5)
		eye = Terrain.cam_fix(at + Vector3(0, 8, 0), eye)
	chase_cam.global_position = Game.to_render(eye)
	chase_cam.look_at(Game.to_render(look))
	var roll := _tr_roll
	if _tr_bank != 0.0 or _tr_sway.x != 0.0:
		if _tr_prev_yaw == INF:
			_tr_prev_yaw = syaw
		var yr := rad_to_deg(angle_difference(_tr_prev_yaw, syaw)) / maxf(dt, 0.001)
		_tr_prev_yaw = syaw
		_tr_bank_r = lerpf(_tr_bank_r, clampf(yr * _tr_bank, -14.0, 14.0), clampf(dt * 3.0, 0.0, 1.0))
		roll += _tr_bank_r + _tr_sway.x * sin(_tr_t * TAU * _tr_sway.y)
	if roll != 0.0:
		chase_cam.rotate_object_local(Vector3(0, 0, 1), deg_to_rad(roll))
	chase_cam.fov = fov
	hud.visible = false
	if comms is CanvasItem:
		comms.visible = false


func _beta_camera() -> void:
	if _beta_cam.is_valid_int():
		var wm := _wingman(int(_beta_cam))
		if wm:
			var wb := Basis(Vector3.UP, wm.yaw)
			chase_cam.global_position = Game.to_render(wm.pos) + wb * Vector3(-30, 14, -22)
			chase_cam.look_at(Game.to_render(wm.pos) + Vector3(0, 4, 0))
			chase_cam.fov = 55.0
		return
	hud.visible = false  # (a clean look at the creature)
	if comms is CanvasItem:
		comms.visible = false
	if _beta_cam.begins_with("dead:"):
		_corpse_camera(_beta_cam.substr(5))
		return
	if _beta_cam == "ptop" or _beta_cam.begins_with("ptop:"):
		# (ptop: straight down over the player from 150 m, north up: a pack round it, the
		# separation and attack slots, swarm.gd _separate; ptop:<m> from that high: a herd going
		# past, docs/beta_attention.md)
		var ph := float(_beta_cam.substr(5)) if _beta_cam.begins_with("ptop:") else 150.0
		chase_cam.global_position = Game.to_render(player.pos + Vector3(0, ph, 0))
		chase_cam.look_at(Game.to_render(player.pos), Vector3(0, 0, -1))
		chase_cam.fov = 50.0
		return
	var kind := "tank" if _beta_cam == "pounce" else ("grappler" if _beta_cam in ["gside", "gtop"] else _beta_cam)
	if _beta_cam == "pounce" and not _beta_cam_c.is_empty():
		# (pounce: held on one Tank-class from its crouch through its leap, then the next one)
		if Swarm.bfx(_beta_cam_c, Swarm.X_WU, "wu") or Swarm.bair(_beta_cam_c):
			_beta_hold = 1.0
		else:
			_beta_hold -= get_process_delta_time()
			if _beta_hold <= 0.0:
				_beta_cam_c = {}
	if _beta_cam_c.is_empty() or not Swarm.balive(_beta_cam_c) or Swarm.blatched(_beta_cam_c):
		_beta_cam_c = {}
		var bd := 260.0
		for c in swarm.near(player.pos, 260.0):
			if Swarm.bkind(c) == kind and not Swarm.blatched(c) and (_beta_cam != "pounce" or Swarm.bfx(c, Swarm.X_WU, "wu")):
				var d := Swarm.bpos(c).distance_to(player.pos)
				if d < bd:
					bd = d
					_beta_cam_c = c
		if not _beta_cam_c.is_empty():
			LogBatch.out("BETACAM on #%d (frame %d)" % [_beta_cam_c["id"], Engine.get_frames_drawn()])
	if _beta_cam_c.is_empty():
		return
	var h := float(Swarm.KINDS[kind]["h"])
	var cp: Vector3 = Swarm.bpos(_beta_cam_c)
	var yb := Basis(Vector3.UP, float(Swarm.byaw(_beta_cam_c)))
	var off := Vector3(h * 2.4, h * 0.35, -h * 0.9) if _beta_cam == "pounce" else Vector3(h * 1.6, h * 0.55, -h * 2.2)
	if _beta_cam == "gside" or _beta_cam == "gtop":
		# (gside: a Grappler-class side on, its prey ahead of it in frame: its slams; gtop: from
		# high over its shoulder, looking down on it and its prey: its swipes)
		off = Vector3(h * 3.4, h * 0.5, -h * 0.9) if _beta_cam == "gside" else Vector3(-h * 2.0, h * 2.6, -h * 0.4)
		var tp: Vector3 = player.pos - cp
		cp += Vector3(tp.x, 0.0, tp.z) * 0.4
	chase_cam.global_position = Game.to_render(cp) + yb * off
	chase_cam.look_at(Game.to_render(cp) + Vector3(0, h * 0.4 + float(Swarm.blift_or(_beta_cam_c, 0.0)), 0))
	chase_cam.fov = 50.0


## --betacam=dead:<kind>: looking down over the corpses of that kind nearest the player (the
## death pose variety); it picks again every 4 s as the field grows. dead:<kind>:<n>: only its
## corpse variant n (0-based: Swarm.CORPSE_MESHES' mesh variant n + 1). dead:field: high over the corpse field round the player.
func _corpse_camera(kind: String) -> void:
	if kind == "field":
		var fwd := Vector3(-sin(player.yaw), 0, -cos(player.yaw))
		var at: Vector3 = player.pos + fwd * 70.0
		at.y = Terrain.height(at.x, at.z)
		chase_cam.global_position = Game.to_render(player.pos - fwd * 30.0 + Vector3(0, 55.0, 0))
		chase_cam.look_at(Game.to_render(at))
		chase_cam.fov = 60.0
		return
	var want := -1
	if ":" in kind:
		want = int(kind.get_slice(":", 1))
		kind = kind.get_slice(":", 0)
	_beta_hold -= get_process_delta_time()
	if _beta_cam_c.is_empty() or _beta_hold <= 0.0:
		_beta_hold = 4.0
		var bd := 1500.0
		for c in swarm.creatures:
			if Swarm.bkind(c) == kind and not Swarm.balive(c) and (want < 0 or int(c.get("mv", 0)) - 1 == want) and not Swarm.blatched(c):
				var d := Swarm.bpos(c).distance_to(player.pos)
				if d < bd:
					bd = d
					_beta_cam_c = c
	if _beta_cam_c.is_empty():
		return
	var h := float(Swarm.KINDS[kind]["h"])
	var s := 2.2 if h > 10.0 else (2.6 if kind == "laser" else 6.0)  # (the Laser-class: closer, its death and its dull eyes)
	var cp: Vector3 = Swarm.bpos(_beta_cam_c)
	chase_cam.global_position = Game.to_render(cp) + Vector3(h * s, h * s * 0.8, h * s * 0.9)
	chase_cam.look_at(Game.to_render(cp))
	chase_cam.fov = 55.0


func _beta_bodies(dt: float) -> void:
	_bump_t -= dt
	# (Down, pinned or getting up, the machine isn't shoved about: it lies where it fell, a
	# hulk in the way, as the wingmen's do below. A Destroyer-class going over it crushes it:
	# its charge contact, Swarm._charge, which a shove would have pushed it clear of.)
	# Down on its stumps (_immobile) it's the same: it can't get out of the way, so nothing
	# shoves it along. A Destroyer-class driving into a TSF never pushes it ahead of itself
	# either (_run_down): it goes under the frill.
	if player.alive and not player.downed and not player.pinned and player.rise_t <= 0.0 and not _immobile(player) and not DriftCavern.inside(player.pos):  # (down in BEACHHEAD's drift cavern: the swarm's on the land far over it)
		var hb := Hitch.ts()  # (--cpuprof: col.push the search, col.hit what a body hit does; perf 2026-11-29, a one-off 22 ms 'collide' in THE SEAWALL)
		var pushed: bool = swarm.body_push(player.pos, BODY_R, LaserNet.body_top(player.stance), sword != null and sword.spin_turning())
		hb = Hitch.lap2("col.push", hb)
		if pushed:
			var under := _run_down(swarm.push_c, swarm.push_out.normalized())
			_dpush_log(player, swarm.push_c, Vector3.ZERO if under else swarm.push_out)
			if not under:
				player.pos += swarm.push_out
			if _body_hit(player, Net.my_slot, swarm.push_c, swarm.push_out.normalized(), _bump_t <= 0.0, under):
				_bump_t = 0.8
			Hitch.lap_s("col.hit", hb)
	if not Net.is_host():
		return
	for w in Game.wing:
		# (getting up, like the player's rise_t above: not shoved or run down by a body it can't
		# move out of yet; a charge's own contact, Swarm._charge, still reaches it)
		if not (w is Wingman) or not w.alive or w.phase != "mech" or w.downed or w.pinned or _immobile(w) or (w as Wingman).rising() or DriftCavern.inside(w.pos):
			continue  # (DriftCavern: down in the drift's cavern, under the swarm's land, never shoved by it)
		var wm: Wingman = w
		if not swarm.body_push(wm.pos, BODY_R, LaserNet.body_top(wm.model.stance)):
			continue
		var under := _run_down(swarm.push_c, swarm.push_out.normalized())
		_dpush_log(wm, swarm.push_c, Vector3.ZERO if under else swarm.push_out)
		if not under:
			wm.pos += swarm.push_out
		if _body_hit(wm, wm.slot, swarm.push_c, swarm.push_out.normalized(), wm.bump_t <= 0.0, under):
			wm.bump_t = 0.8


func _run_down(c: Dictionary, n: Vector3) -> bool:
	if Swarm.bkind(c) != "destroyer" or float(Swarm.bv_or(c, c.get("pvs", 0.0))) <= D_PUSH_V:
		return false
	var yaw := float(Swarm.byaw(c))
	return n.dot(Vector3(-sin(yaw), 0, -cos(yaw))) > cos(deg_to_rad(Swarm.CREST_ARC_DEG))
