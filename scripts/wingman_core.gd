extends "res://scripts/wingman_guns.gd"
## Part of wingman.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 6 of 6: the rest of the wingman: scan, think rules, formation and fight movement helpers, solids, houses, logging
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is wingman.gd, which extends the top layer.



func _frame_yaw(leader) -> float:
	if face_at != Vector3.INF:
		var d: Vector3 = face_at - leader.pos
		if Vector2(d.x, d.z).length() > 30.0:
			return atan2(-d.x, -d.z)
	return float(leader.yaw)


func _fray() -> float:
	return minf(fray_t / 60.0 * FRAY_M, FRAY_MAX) * float(FRAY_CLS.get(pilot_class, 1.0))


func _flip_think(swarm: Swarm) -> void:
	if flip_off or doctrine != "strike" or not noe or haf or panic != "" or scripted or jump_lost or downed or dry():
		return
	var hv := Vector3(vel.x, 0, vel.z)
	if hv.length() < 40.0:
		return
	var fwd := hv.normalized()
	var behind := 0
	var ahead := 0
	for c in _pg_near(swarm, pos, FLIP_R):
		var to := Vector3(Swarm.bpos(c).x - pos.x, 0.0, Swarm.bpos(c).z - pos.z)
		var k := fwd.dot(to.normalized()) if to.length() > 1.0 else 0.0
		if k < -0.2:
			behind += 1
		elif k > 0.3:
			ahead += 1
	if tr_flip > 0.0:
		if behind >= FLIP_N:
			tr_flip = maxf(tr_flip, FLIP_HOLD)  # (still behind her: she stays turned)
		return
	if behind < FLIP_N:
		return
	if ahead >= FLIP_N and randf() >= float(sk.get("blind", 0.0)):
		return  # (more ahead of her: she keeps her nose on them; a green pilot doesn't always look)
	if randf() < float(sk.get("reverse", 0.6)):
		tr_flip = FLIP_HOLD
		flip_n += 1
		if flip_log:
			LogBatch.out("FLIP %.1f %s (%s) turns: %d behind, %d ahead, %.0f m/s" % [_t, callsign, pilot_class, behind, ahead, hv.length()])


## The propellant estimate: the player's burn rates for the same flying (NOE cruise, faster is
## costlier; hovering; nothing standing), times the mission's tank size (PilotMech.burn_scale).
func _burn_estimate(dt: float) -> void:
	if story_park or home_safe:
		return
	var b := 0.0
	var hs := Vector2(vel.x, vel.z).length()
	if noe:
		b = PilotMech.NOE_BURN + PilotMech.NOE_BOOST_BURN * 0.5 * clampf(hs / 150.0 - 0.7, 0.0, 1.0)
	elif agl > 2.5:
		b = PilotMech.HOVER_BURN + (PilotMech.AIR_BOOST_BURN * 0.5 if hs > 30.0 else 0.0)
		if hs > PilotMech.HOVER_SPEED * 1.05 and not _tac_off:
			b += PilotMech.AIR_BOOST_BURN * 0.5  # (Shift in the air: the rest of the boost)
		if vel.y > 1.0 and not _tac_off:
			b += PilotMech.V_BURN * clampf(vel.y / PilotMech.CLIMB_MAX, 0.0, 1.0)  # (climbing: the vertical work)
	elif hs > PilotMech.RUN_SPEED * 1.15 and not _tac_off:
		b = PilotMech.SKATE_BURN  # (on the legs faster than a run: boost-skimming the ground, as the player's)
	var k: float = Game.player.burn_scale if Game.player != null else 1.0
	var ph := parts.hash()
	if ph != _tank_hash:
		# (what the parts make of the tanks, worked out again only when a part changed: the perf pass 2026-11-04)
		_tank_hash = ph
		_tank = PackedFloat32Array([PilotMech.imbalance_burn(parts), PilotMech.leak_rate(parts, PART_MAX),
			PilotMech.leak_floor(parts, PART_MAX), PilotMech.cap_of(parts)])
	propellant = maxf(propellant - b * dt * k * _tank[0], 0.0)
	# (THE LEG TANKS: a cracked leg leaks its share away; nothing fills past the tanks it still has)
	var lr := _tank[1]
	var lf := _tank[2]
	if lr > 0.0 and propellant > lf:
		propellant = maxf(propellant - PilotMech.leak_now(lr, propellant) * dt, lf)
	propellant = minf(propellant, _tank[3])


## Rifle rounds left as a fraction of the sortie's load (both arms: the loaded magazines and the
## spares on the hip rack), for the supply checks.
## The hull as a share (torso and legs: what keeps her flying and fighting), for the kill doctrine's pick.
func hull_frac() -> float:
	var t := 0.0
	var mx := 0.0
	for k in ["torso", "l_leg", "r_leg", "l_jump", "r_jump"]:
		if parts.has(k):
			t += maxf(float(parts[k]), 0.0)
			mx += float(PART_MAX[k])
	return t / mx if mx > 0.0 else 1.0


func ammo_frac() -> float:
	var mg := float(rmag)
	var full := mg * float((0 if rifle_out(0) else 1 + spare_cap(0)) + (0 if rifle_out(1) else 1 + spare_cap(1)))  # (one gun carried: both hips' magazines, Weapons' rule)
	var left := float(ammo["rifle"][0] + ammo["rifle"][1]) + float(spare_mags[0] + spare_mags[1]) * mg
	for i in 2:
		if _mg_pylon(i):
			left += float(ammo["cannon"][i]) * 0.5  # (an 87-P's drum counts too: half, it's no hand gun)
			full += float(Weapons.T87_PINTLE["ammo"]) * 0.5
	return clampf(left / full, 0.0, 1.0)


func set_skill(d: Dictionary) -> void:
	sk = VETERAN.duplicate()
	for k in d:
		if sk.has(k):
			sk[k] = float(d[k])
	for k in own_skill:  # (the pilot's own keys over whatever class it's given: PilotRanks.own)
		if sk.has(k):
			sk[k] = float(own_skill[k])
	_sk_cone = deg_to_rad(float(sk["fire_cone"]))


## The pilot's own AI (PilotRanks.own: {"skill", "melee", "style"}): kept over its class from now on (set_skill), its blade
## block re-read at the next tick (MeleeAI.setup), its range and liking for the blade (fight_range, MeleeAI._wants_blade).
func set_own(o: Dictionary) -> void:
	own_skill = (o.get("skill", {}) as Dictionary).duplicate()
	own_melee = (o.get("melee", {}) as Dictionary).duplicate(true)
	var st: Dictionary = o.get("style", {})
	style_range = String(st.get("range", ""))
	style_blade = float(st.get("blade", -1.0))
	for k in own_skill:
		if sk.has(k):
			sk[k] = float(own_skill[k])
	_sk_cone = deg_to_rad(float(sk["fire_cone"]))
	_melee_cls = "?"  # (MeleeAI sets up again with the own block)


## Its fighting distance in the jump-mode fight: "close" | "mid" | "long" (RANGE_STANDOFF): its own style, else its flight's
## squad_style (the mission's), else mid.
func fight_range() -> String:
	if _style_test == null:
		_style_test = {}
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--wing-style="):  # (tests: --wing-style=2:close,3:long:0.9)
				for p in a.substr(13).split(",", false):
					var b := p.split(":")
					if b.size() >= 2:
						_style_test[int(b[0])] = [b[1], float(b[2]) if b.size() > 2 else -1.0]
	if not (_style_test as Dictionary).is_empty() and _style_test.has(slot) and style_range == "":
		style_range = String(_style_test[slot][0])
		style_blade = float(_style_test[slot][1])
	if style_range != "":
		return style_range
	var sq = squad_style.get(flight, "") if squad_style is Dictionary else (squad_style if flight == "wing" else "")
	return String(SQUAD_RANGE.get(str(sq), "mid"))


func _fit_guns(pl: String, shielded := false, side := "right", rifle := "") -> void:
	if pl == "cannon":
		pgun = ["cannon", "cannon"]
	else:  # (each pylon on its own, Livery.pylon_sides: a gun where there's one; a sword's or an empty pylon nothing to fire)
		var sd := Livery.pylon_sides(pl)
		pgun = [String(sd[0]) if sd[0] in ["t87", "ac57"] else "", String(sd[1]) if sd[1] in ["t87", "ac57"] else ""]
	for i in 2:
		ammo["cannon"][i] = int(pintle_gun(i).get("ammo", 0)) if pgun[i] != "" else 0
	_long_gun = WeaponMeshes.two_handed(rifle)
	_fit_rifle(String(model.livery.get("rifle", rifle)) if model != null else rifle)
	shield_arm = (0 if side == "left" else 1) if shielded else -1
	if shield_arm >= 0:
		ammo["rifle"][shield_arm] = 0
		spare_mags[shield_arm] = 0
		he[shield_arm] = 0
		if shield == null:
			shield = ShieldAI.new(self)
		if model != null:
			model._hands_state()  # (the shield's hand puts its gun away: set at the build, the rifles weren't told)
	if WeaponMeshes.two_handed(rifle):  # (the Type 87 Support: one gun, in both hands, fired from the right; no 120 mm)
		ammo["rifle"][0] = 0
		spare_mags[0] = 0
		he[0] = 0
		he[1] = 0
	for i in 2:
		spare_mags[i] = spare_cap(i)  # (a fresh fit: the hips full, both hips' for the one gun carried)
	_pool_hip_mags()


## The hand gun's own numbers (a mod's gun; the game's give none); its magazines loaded as it's first fitted.
func _fit_rifle(type: String) -> void:
	var st := Equipment.gun_stats(type)
	rgun = RIFLE
	if not st.is_empty():
		rgun = RIFLE.duplicate()
		rgun.merge(st, true)
		rgun["own"] = true
	var was := rmag
	rmag = int(st.get("mag", Weapons.MAG_ROUNDS["AR 36mm"]))
	rreload = float(st.get("reload", Weapons.RELOAD_TIME))
	rspares = int(st.get("spares", Weapons.HIP_MAGS))
	if rmag != was:
		for i in 2:
			if int(ammo["rifle"][i]) > 0:
				ammo["rifle"][i] = rmag


## Pylon i's gun as Weapons' stats ({} for nothing).
func pintle_gun(i: int) -> Dictionary:
	match String(pgun[i]):
		"ac57":
			return Weapons.AC57_PINTLE
		"t87":
			return Weapons.T87_PINTLE
		"cannon":
			return CANNON.merged({"ammo": 80})
	return {}


## Pylon i's full load (resupply.gd tops it up to this).
func pylon_full(i: int) -> int:
	return int(pintle_gun(i).get("ammo", 0)) if String(pgun[i]) != "" else 0


## A pylon that fires on the heavy ones (the 57 mm, the old 120 mm), with rounds and its mount still on.
func _heavy_pylon(i: int) -> bool:
	return String(pgun[i]) in ["ac57", "cannon"] and ammo["cannon"][i] > 0 and float(parts["l_pintle" if i == 0 else "r_pintle"]) > 0.0


func _mg_pylon(i: int) -> bool:
	return String(pgun[i]) == "t87" and ammo["cannon"][i] > 0 and float(parts["l_pintle" if i == 0 else "r_pintle"]) > 0.0


## A loadout (Livery.apply_loadout: "pylons", "shield", "shield_side", "hand_sword" or per hand "hands"; a
## debug scene's wing entry, a story's loadouts): the machine rebuilt with it, the pylons as refit_pylons.
func refit_loadout(lo: Dictionary) -> void:
	if model == null:
		return
	var liv := Livery.apply_loadout(model.livery, lo)
	refit_pylons(String(liv["pintle"]), liv)


## A different pintle load (Livery.PINTLE_LOADS: a debug scene's "pylons": "empty" the sword alone, "dualsword"
## one each side): the machine rebuilt with it (with_liv: the whole livery to build it from, refit_loadout).
func refit_pylons(pin: String, with_liv := {}) -> void:
	if model == null or not pin in Livery.PINTLE_LOADS:
		return
	var liv: Dictionary = model.livery.duplicate(true) if with_liv.is_empty() else with_liv.duplicate(true)
	liv["pintle"] = pin
	var old := model
	model = MechModel.new(_col, Color(0.17, 0.2, 0.28), false, liv, slot, old.style_id())  # (the same machine, refitted)
	model.catch_up_every = CATCH_UP_EVERY
	remove_child(old)
	old.queue_free()
	add_child(model)
	_fit_guns(pin, bool(liv.get("shield", false)), String(liv.get("shield_side", "right")), String(liv.get("rifle", "")))
	if melee != null:
		melee.refit()


func _log_mode() -> String:
	return ("fight" if _fight else "form") + ("/idle" if idle else "") + ("/settle" if _settle and idle else "")


## Countdowns that run whatever the pilot is doing.
func _timers(dt: float) -> void:
	_dz_dash_cd -= dt
	_hd_cd = maxf(_hd_cd - dt, 0.0)
	_dz_rising -= dt
	if go_delay > 0.0:
		go_delay -= dt  # (a paced order: the lead leads off first; this one carries on as it was meanwhile)
		if go_delay <= 0.0:
			OrderPace.took(go_ticket, callsign)
			go_ticket = {}
	if not _orders.is_empty():
		_orders_tick()
	if _sd_t > 0.0 and _sd_rescuable:
		_sd_abort_tick(dt)
	if _sd_t > LastResort.SD_ABORT_MIN and not _panic_forced and panic in ["sd", "sdeject"] and alive and phase == "mech" and _end_t < 0.0:
		_sd_free_tick(dt)
	if _sd_t > 0.0:
		_sd_t -= dt
		if _eject_at > 0.0 and _sd_t <= _eject_at and phase == "mech":
			_eject_at = -1.0
			_eject()
		if _sd_t <= 0.0:
			_detonate(true)
	if _doom_t > 0.0:
		_doom_t -= dt
		if _doom_t <= 0.0 and not _mech_dead:
			_detonate(false)
	if _end_t >= 0.0:
		_end_t -= dt
		if _end_t < 0.0:
			if _end_cause == "BREACHED":
				if Game.radio:
					Game.radio.cut(callsign)  # the scream stops dead: the bite
				if Game.gore:
					Game.gore.burst(pos + Vector3(0, 3.0, 0), 2.0, Color(0.55, 0.06, 0.05), 20, false)
				_die("BREACHED")
			elif _end_cause == "POD BREACHED":
				if Game.radio:
					Game.radio.cut(callsign)  # (out of the pod and into its mouth: the scream stops dead)
				if Game.gore:
					Game.gore.burst(pos + Vector3(0, 1.2, 0), 1.6, Color(0.55, 0.06, 0.05), 18, false)
				_pilot_die("POD BREACHED")
			elif _end_cause == "LASER STRIKE":
				if Game.radio:
					Game.radio.cut(callsign)  # the scream stops dead with the machine
				if not _lk:  # (LaserKill's outcome otherwise: the flames or the breakup, on every machine)
					Game.bombing.explosion(pos + Vector3(0, 6, 0), 0.6)
					Net.send_fx("boom", pos + Vector3(0, 6, 0), Vector3(0.6, 0, 0))
				_die("LASER STRIKE")
			elif _end_cause in ["GRAPPLER-CLASS", "DESTROYER-CLASS"]:
				# A story death in the machine: the cockpit block caves in and it goes up.
				if Game.gore:
					Game.gore.burst(pos + Vector3(0, 11.0, 0), 1.6, Color(0.55, 0.06, 0.05), 16, false)
				Game.bombing.explosion(pos + Vector3(0, 8, 0), 0.5)
				Net.send_fx("boom", pos + Vector3(0, 8, 0), Vector3(0.5, 0, 0))
				_die(_end_cause)
			else:
				if Game.gore:
					Game.gore.burst(pos + Vector3(0, 0.6, 0), 1.2, Color(0.55, 0.06, 0.05), 18, false)
				_pilot_die(_end_cause)


var _hold_solid := false  # (held by a building or a wall, not BETA: her charge runs off as behind a hill)
func _exposure(dt: float, lasers: LaserNet) -> void:
	if _climb_test.has(slot) and _t >= float(_climb_test[slot]) and story_alt < 0.0 and alive:
		story_alt = 150.0
		LogBatch.out("WINGCEIL %s TEST: climbing to 150 m (ceiling here %.1f m over the ground)" % [callsign, float(_ceil_res[0]) - Terrain.surface(pos.x, pos.z)])
	if not alive or scripted or phase != "mech" or panic == "escape" or (haf and noe) or _end_t >= 0.0:
		_expose_t = 0.0
		return
	var ground := Terrain.decked(pos, Terrain.surface(pos.x, pos.z))
	var seen := not lasers.sites.is_empty() and int(_ceil_res[4]) >= 0 and pos.y > float(_ceil_res[3])  # (the BURN ceiling: what really fires)
	# THE HOLD (wingman_state.gd): seen, but every line onto her runs through BETA: they hold their fire.
	_hold_t -= dt
	if not seen:
		_hold_t = 0.0
	elif _hold_t <= 0.0:
		_hold_t = HOLD_EVERY
		_hold_by = lasers.shooter_at(pos, LaserNet.body_top(model.stance), int(_ceil_res[4]), slot)
		_hold_solid = _hold_by < 0 and lasers.by_solid
	if _ceil_log:
		_ceil_log_t -= dt
		if _ceil_log_t <= 0.0:
			_ceil_log_t = 1.0
			if slot == 1 and ceil_n > 0:
				LogBatch.out("WINGCEILPERF %.1f us per check (%d checks)" % [float(ceil_us) / ceil_n, ceil_n])
			LogBatch.out("WINGCEIL %.1f %s agl %.1f ceil %s margin %s %s charge %.1f, at (%.0f, %.0f), nearest BETA %.0f m" % [_t, callsign, pos.y - ground,
				"inf" if is_inf(float(_ceil_res[0])) else "%.1f" % (float(_ceil_res[0]) - ground), "inf" if is_inf(float(_ceil_res[0])) else "%+.1f" % (float(_ceil_res[0]) - pos.y),
				("SEEN" if _hold_by >= 0 else "BLOCKED") if seen else "ok", _expose_t, pos.x, pos.z, _near_me])
	if not seen:
		_xover_t = 0.0
		_unseen_t += dt
		if _unseen_t > LaserNet.GRACE:
			_expose_t = maxf(_expose_t - dt * LaserNet.LOST_RATE, 0.0)
		return
	_unseen_t = 0.0
	if _hold_by < 0:
		_xcall_tick(false, dt)
		_expose_t = maxf(_expose_t - dt * (LaserNet.LOST_RATE if _hold_solid else LaserNet.MASK_BLEED), 0.0)
		return
	if _expose_t <= 0.0 and _ceil_log:
		LogBatch.out("WINGCEIL %s exposed: agl %.1f over a ceiling of %.1f (group %d)" % [callsign, pos.y - ground, float(_ceil_res[3]) - ground, int(_ceil_res[4])])
	_expose_t += dt
	if _xcall_tick(true, dt):
		# (one warning after XCALL_DELAY s over the ceiling, then the flight's XCALL_COOLDOWN; a laser death with none gets
		# its own call in LaserNet.fire_at_wingman: THE FAIR DEATH AUDIT, scripts/kill_pressure.gd; a generated pilot: the pool's warning)
		_say("st_sj_%s_kp_laser" % callsign, XCALL_T - 1.0)
	if chaff_loads > 0 and _expose_t >= float(sk["chaff_at"]) and Game.chaff != null and not _expose_nofire:
		_fire_chaff(lasers, int(_ceil_res[4]))
	if _expose_t < lasers.charge_need(_hold_by):
		return
	# The charge is complete: the sight line now (the sites move and recharge), and the beam.
	var both := lasers.feet_at(pos, LaserNet.body_top(model.stance), slot)
	var now := [both[3], both[4]]
	if int(now[1]) < 0 or pos.y <= float(now[0]):
		_expose_t = lasers.charge_need(_hold_by) * 0.5  # (ducked under at the last moment)
		return
	# ...and the last look down the line before the shot: BETA in it now, it's held.
	_hold_t = HOLD_EVERY
	_hold_by = lasers.shooter_at(pos, LaserNet.body_top(model.stance), int(now[1]), slot)
	if _hold_by < 0 or lasers.site_masked(_hold_by, pos + Vector3(0, 5, 0), slot, true):
		_hold_by = -1
		holds += 1
		if _ceil_log:
			LogBatch.out("WINGCEIL %s HELD: BETA in the line (%s)" % [callsign, lasers.mask_by])
		return
	_expose_t = 0.0
	if _expose_nofire:
		LogBatch.out("WINGCEIL %s WOULD FIRE: agl %.1f, ceiling %.1f (group %d)" % [callsign, pos.y - ground, float(now[0]) - ground, int(now[1])])
		return
	lasered_n += 1
	LogBatch.out("WINGCEIL %s LASERED: agl %.1f, ceiling %.1f (group %d)" % [callsign, pos.y - ground, float(now[0]) - ground, int(now[1])])
	lasers.fire_at_wingman(self, _hold_by, true)


func _fire_chaff(lasers: LaserNet, group: int) -> void:
	chaff_loads -= 1
	chaff_n += 1
	var yaw_c := yaw
	if group >= 0 and group < lasers.sites.size():
		var to: Vector3 = lasers.sites[group] - pos
		yaw_c = atan2(-to.x, -to.z)  # (the canisters toward the Laser-class: the cloud on the sight line)
	Game.chaff.launch(pos, vel, yaw_c)
	Net.send_chaff(slot, pos, vel, yaw_c)
	_say("chaff_%s" % callsign, 0.0)  # (chaff_01..03, chaff_KU: by callsign as every bark; a generated pilot: their chaff_out, PilotRadio)
	LogBatch.out("WINGCEIL %s CHAFF out (charge %.1f s, toward group %d)" % [callsign, _expose_t, group])


func _brk_think(swarm: Swarm) -> void:
	var can: bool = noe and not idle and not haf and not scripted and panic == "" and not going_home and rescue_role != "carry" and pic.weapons_free and not dry() and _near_me < WingWatch.IDLE_R and not _brk_off
	if not can or not _target.is_empty():
		_brk_w = 0.0
		if not can:
			_brk_t = 0.0
		return
	_brk_w += 0.3
	if _brk_t > 0.0 or _brk_w < lerpf(BRK_WAIT.x, BRK_WAIT.y, _dza_skill()):
		return
	var hv := Vector3(vel.x, 0.0, vel.z)
	var hd := hv.normalized() if hv.length() > 1.0 else Vector3(-sin(yaw), 0.0, -cos(yaw))
	# (the nearest it could see, of the BRK_LOOK nearest: one behind THE SEAWALL or a block of flats, the break only flew
	# it at the concrete and its guns still had nothing; none in sight: the nearest, as before, the turn opens the line)
	var near: Array = []
	for c in _pg_near(swarm, pos, WingWatch.IDLE_R):
		var cp: Vector3 = Swarm.bpos(c)
		var d := Vector3(cp.x - pos.x, 0.0, cp.z - pos.z)
		var dl := d.length()
		if dl > 1.0 and d.dot(hd) > -BRK_BEHIND * dl and (near.size() < BRK_LOOK or dl < float(near[-1][0])) and _real(c, swarm):
			var at := near.size()
			while at > 0 and float(near[at - 1][0]) > dl:
				at -= 1
			near.insert(at, [dl, c])  # (the BRK_LOOK nearest kept in order: a herd in reach is hundreds, no sort of them all)
			if near.size() > BRK_LOOK:
				near.pop_back()
	var best := INF
	var bp := Vector3.INF
	var eye := pos + Vector3(0, 6.0, 0)
	for k in mini(near.size(), BRK_LOOK):
		if _sight(eye, _aim_point(near[k][1])):
			best = float(near[k][0])
			bp = Swarm.bpos(near[k][1])
			break
	if bp == Vector3.INF and not near.is_empty():
		best = float(near[0][0])
		bp = Swarm.bpos(near[0][1])
	_brk_w = 0.0
	if bp == Vector3.INF:
		return
	_brk_dir = Vector3(bp.x - pos.x, 0.0, bp.z - pos.z).normalized()
	_brk_t = BRK_T
	_brk_hold = false
	_brk_shots = shots
	brk_n += 1
	if _pick_log:
		LogBatch.out("WINGBREAK %.2f %s (%s) breaks toward BETA %.0f m off, %.0f deg off its course" % [_t, callsign, pilot_class, best,
			rad_to_deg(hd.angle_to(_brk_dir))])


## THE WATCHDOG's IDLE in NOE formation flight (WingWatch): a live BETA within WingWatch.IDLE_R that isn't behind it
## (BREAK TO SHOOT's own pick: a fly-past's tail, BRK_BEHIND, is let go on purpose). Read only while it has no target.
func noe_reachable(swarm: Swarm) -> bool:
	if swarm == null:
		return false
	var hv := Vector3(vel.x, 0.0, vel.z)
	var hd := hv.normalized() if hv.length() > 1.0 else Vector3(-sin(yaw), 0.0, -cos(yaw))
	for c in _pg_near(swarm, pos, WingWatch.IDLE_R):
		var cp: Vector3 = Swarm.bpos(c)
		var d := Vector3(cp.x - pos.x, 0.0, cp.z - pos.z)
		var dl := d.length()
		if dl > 1.0 and d.dot(hd) > -BRK_BEHIND * dl and _real(c, swarm):
			return true
	return false


func _brk_steer(acc: Vector3, dt: float) -> Vector3:
	if _brk_t <= 0.0:
		return acc
	_brk_t -= dt
	var hv := Vector3(vel.x, 0.0, vel.z)
	if hv.length() < 1.0:
		return acc
	var hn := hv.normalized()
	if not _target.is_empty():
		# (its guns bear: held on it till it's fired, BRK_HOLD at most, not swung straight back to the slot and the target
		# out of the arc before a green pilot's reaction time is up; then the slot's pull again)
		if not _brk_hold:
			_brk_hold = true
			_brk_t = maxf(_brk_t, BRK_HOLD)
		if shots != _brk_shots:
			_brk_t = 0.0
			return acc
		var tp: Vector3 = Swarm.bpos_or(_target, pos)
		var td := Vector3(tp.x - pos.x, 0.0, tp.z - pos.z)
		if td.length() < 1.0:
			return acc
		_brk_dir = td.normalized()
		if hn.dot(_brk_dir) > BRK_ON:
			return acc - (acc - hn * acc.dot(hn))  # (on it: the slot's pull across held off, its course kept)
	var lat := _brk_dir - hn * _brk_dir.dot(hn)
	if lat.length() < 0.05:
		return acc
	lat = lat.normalized()
	acc -= lat * minf(acc.dot(lat), 0.0)  # (the slot's pull back across held off while it turns)
	return acc + lat * BRK_ACC * lerpf(0.8, 1.0, _dza_skill()) * _thrust()


## Its slot's way, when it lies behind it (a reversal): flat unit, or ZERO. (NOE formation flight only.)
func _want_reversal(leader, hv: Vector3) -> Vector3:
	# (a pod in its hand: it's going home, not to its slot. It kept burning round to the flight behind it, NDIV-6W)
	if not noe or _fight or panic != "" or going_home or rescue_role == "carry" or leader == null or not is_instance_valid(leader) or haf:
		return Vector3.ZERO
	var hs := hv.length()
	if hs < TB_V:
		return Vector3.ZERO
	var to: Vector3 = leader.pos + Basis(Vector3.UP, leader.yaw) * slot_offset - pos
	to.y = 0.0
	var d := to.length()
	if d < TB_SLOT_D:
		return Vector3.ZERO
	var want := Vector3(leader.vel.x, 0.0, leader.vel.z) + to / d * minf(d * 0.5, 100.0)
	if want.length() < 40.0 or hv.angle_to(want) < TB_REV:
		return Vector3.ZERO
	return want.normalized()
func _cavern_steer(dt: float, leader) -> void:
	if not DriftCavern.on or dt <= 0.0 or puppet != null or story_park or _crash_t >= 0.0 or jump_lost:
		return
	var goal := story_post
	if goal == Vector3.INF:
		if leader == null or not is_instance_valid(leader):
			return
		goal = leader.pos
	var wp := DriftCavern.guide(pos, goal)
	if wp == Vector3.INF:
		return
	var to := Vector3(wp.x - pos.x, 0.0, wp.z - pos.z)
	if to.length() < 2.0:
		return
	var hv := Vector3(vel.x, 0.0, vel.z)
	var want := to.normalized() * clampf(maxf(hv.length(), 70.0), 70.0, 170.0)
	var nv := hv.move_toward(want, 600.0 * dt)  # (its move aims straight at the goal every tick: the way round wins outright)
	pos.x += (nv.x - hv.x) * dt  # (the move step already moved it this tick: the difference)
	pos.z += (nv.z - hv.z) * dt
	_cav_slow = _cav_slow + dt if hv.length() < 15.0 else 0.0
	if _cav_slow > 1.5:  # (held there by its own move against the way round: carried along it outright, a pilot's own call)
		var push := to.normalized() * 45.0 * dt
		pos.x += push.x
		pos.z += push.z
	vel.x = nv.x
	vel.z = nv.z
	cav_steer_s += dt


## Per tick: stand easy, or not. One stopped (with hysteresis), nothing near or closing, and the
## pilot not otherwise busy (panic, clingers, crippled, the story's climb, HAF, a bombing run).
func _noe_slow(dt: float, leader) -> void:
	var hs := Vector2(vel.x, vel.z).length()
	var ls := Vector2(leader.vel.x, leader.vel.z).length()
	var can: bool = not _fight and not haf and not jump_lost and panic == "" and story_alt < 0.0 and not _bomb_hold \
		and latched == 0 and phase == "mech" and alive and puppet == null and leader.alive
	if _stance_log:
		_stance_log_t -= dt
		if _stance_log_t <= 0.0:
			_stance_log_t = 1.0
			LogBatch.out("STANCE %.1f %s speed %.1f m/s (One %.1f), agl %.1f: %s%s" % [_t, callsign, hs, ls, agl,
				"JUMP (NOE auto-cancelled)" if slow_jump else ("NOE" if noe else "JUMP"), " idle" if idle else ""])
	if slow_jump:
		if not can or ls > PilotMech.NOE_SLOW_V * 1.2 or hs > PilotMech.NOE_SLOW_V * 1.5:  # (hysteresis: no flicker)
			slow_jump = false
			if _stance_log:
				LogBatch.out("STANCE %.1f %s auto-cancel over: %s (One %.1f m/s, own %.1f m/s)" % [_t, callsign, "flying again, NOE" if can else "out of formation (fighting / ordered: its own mode)", ls, hs])
		return
	if not can:
		_sj_slow_t = 0.0
		_sj_still_t = 0.0
		return
	# (the player's rule, PilotMech._noe_still, on its own speed: braked to next to nothing in NOE, after a
	# moment it's in jump mode. The Developer 2026-10-19, report #11: "wingmates need the rule about zero motion
	# NOE switching to hover by default": it waited on One being slow too, and only went over high up (15 m+,
	# never at NOE height) or dead still: a wing creeping about at 10-17 m/s on the deck stayed in the glide.
	# Here: slow (NOE_SLOW_V) for NOE_SLOW_T at any height, with One not pulling away, is jump mode (upright
	# on the units where it flew, _vertical; still and low: down on its legs, as the player's still rule).
	var lead_off: bool = ls > PilotMech.NOE_SLOW_V * 1.5
	_sj_slow_t = _sj_slow_t + dt if hs < PilotMech.NOE_SLOW_V and not lead_off else 0.0
	_sj_still_t = _sj_still_t + dt if hs < PilotMech.NOE_STILL_V and not lead_off else 0.0
	if _sj_slow_t >= PilotMech.NOE_SLOW_T or (_sj_still_t >= PilotMech.NOE_STILL_T and agl < PilotMech.NOE_STILL_AGL):
		slow_jump = true
		slow_jumps += 1
		_slow_h = agl
		_sj_down = hs < PilotMech.NOE_STILL_V
		_sj_slow_t = 0.0
		_sj_still_t = 0.0
		if _stance_log:
			LogBatch.out("STANCE %.1f %s NOE auto-cancelled at %.1f m/s, %.1f m up: jump mode, %s" % [_t, callsign, hs, agl, "hovering" if agl >= PilotMech.NOE_STILL_AGL else "down on its legs"])


func _update_idle(leader) -> void:
	var ls := Vector2(leader.vel.x, leader.vel.z).length()
	if ls < LEAD_STOP:
		_lead_slow = true
	elif ls > LEAD_GO:
		_lead_slow = false
	var want: bool = (_calm or story_settle) and _lead_slow and leader.alive and panic == "" and latched == 0 and not jump_lost and rescue_role != "carry" \
		and not haf and struggle <= 0.0 and story_alt < 0.0 and not _destroyer_near \
		and not _bomb_hold and _fort == null and _rv == null and not _target.has("bb")  # (a mod's big BETA: they stood easy with their backs to it)
	if want and not idle:
		_idle_yaw = leader.yaw
		_settle = false
	idle = want
	if not idle:
		_shuffle_t = 0.0
		return
	if absf(angle_difference(_idle_yaw, leader.yaw)) > deg_to_rad(40.0):
		_idle_yaw = leader.yaw  # One has turned to face somewhere new: the slots swing round with it
	_idle_face = _idle_yaw if _threat_yaw == INF else _threat_yaw
	if story_post != Vector3.INF:
		_idle_face = story_face  # on a perimeter post: facing out


func _tunnel_move(dt: float, leader) -> bool:
	var sp = Terrain.interior
	if sp == null or sp.navmesh == null or leader == null or scripted or story_park or story_post != Vector3.INF:
		return false
	var led: bool = not leader is Story.Lead or leader.pos.y > Terrain.height(leader.pos.x, leader.pos.z) + 150.0
	var g: Vector3 = pos if not led else leader.pos + Basis(Vector3.UP, _frame_yaw(leader)) * (TUNNEL_SLOT.get(slot, Vector3(0, 0, 80)) as Vector3)
	g.y = sp.floor_at((leader.pos if led else pos) + Vector3(0, 2, 0))
	if led:
		if _tn_t <= dt:
			_tn_slot_look(leader)
		g = leader.pos + Basis(Vector3.UP, _frame_yaw(leader)) * (TUNNEL_SLOT.get(slot, Vector3(0, 0, 80)) as Vector3) * _tn_sk
		g.y = sp.floor_at(leader.pos + Vector3(0, 2, 0))
		var mine: float = pos.y - agl
		if g.y < mine - 45.0 and leader.pos.y > mine - 20.0:
			g = pos  # (it's hovering over a drop, still up at this level: it hasn't gone down there)
			g.y = mine
	var left := Vector2(g.x - pos.x, g.z - pos.z).length()
	_tn_left = left
	if _dz_step(dt):
		return true  # (dashing out of a charge's line)
	if rescue_role == "rescue" and rescue_t != null and is_instance_valid(rescue_t):
		if pos.distance_to(rescue_t.pos) < TUNNEL_SIGHT and not sp.ray(pos + Vector3(0, 8, 0), rescue_t.pos + Vector3(0, 8, 0)).is_finite():
			_move_rescue(dt)
		else:
			_tn_fly(dt, rescue_t.pos, 20.0, 110.0 * _legs())
		return true
	if rescue_role == "carry" and PodCarry.carrying(self):
		_tn_fly(dt, _tn_top(PodCarry.home.get(get_instance_id(), _home_pt)), 20.0, FORMATION_TOP * 0.6)
		return true
	if _fight and melee != null and melee.engaged:
		melee.move(dt)
		return true
	var lead := Vector2(leader.vel.x, leader.vel.z).length()
	_tn_fly(dt, g, TUNNEL_NEAR, clampf(lead * 1.05 + (left - TUNNEL_NEAR) * 0.4, 12.0, 210.0 if noe else (170.0 if left > 400.0 else (130.0 if left > 150.0 else 70.0))), float(leader.agl))
	_tn_stuck_tick(dt, leader if led else null, left)
	return true


## A Hive's passages to fly by (its navmesh)?
func _tn_on() -> bool:
	return Terrain.interior != null and Terrain.interior.navmesh != null and not scripted


## On toward g (its feet's place) by the passages, no nearer than `near` m, at most `top` m/s. True: there.
func _tn_fly(dt: float, g: Vector3, near: float, top: float, lead_agl := 0.0) -> bool:
	var sp = Terrain.interior
	_tn_t -= dt
	if _tn_t <= 0.0:
		_tn_t = 0.4 + 0.03 * slot
		_tn_keep -= 1
		if _tn_keep <= 0 or _tn_path.is_empty() or g.distance_squared_to(_tn_goal) > 9.0:  # (its place no further on: the way it has will do, for 2 s)
			_tn_keep = 5
			_tn_goal = g
			var gy: float = sp.floor_at(g + Vector3(0, 2, 0))
			if absf(gy - g.y) > 60.0:
				gy = g.y  # (no floor under it there: the map's bed, 3 km down)
			_tn_path = sp.navmesh.path(Vector3(pos.x, sp.floor_at(pos + Vector3(0, 2, 0)), pos.z), Vector3(g.x, gy, g.z))
			_tn_i = 1
	while _tn_i < _tn_path.size() - 1 and _tn_past(_tn_path[_tn_i], _tn_path[_tn_i + 1]):
		_tn_i += 1
	var want := Vector3.ZERO
	var there := Vector2(g.x - pos.x, g.z - pos.z).length() <= near and absf(g.y - (pos.y - agl)) < 40.0
	if _tn_i < _tn_path.size() and not there:
		var to := _tn_path[_tn_i] - pos
		to.y = 0.0
		if to.length() > 0.5:
			want = to.normalized() * minf(top, _tn_pace(lead_agl))
	if HiveDefences.live != null:
		want = HiveDefences.live.steer(pos, want)  # (round the pustules, short of the acid: never into what One set off)
	if _d_esc != Vector3.ZERO:
		want = _d_esc * D_JINK * maxf(_thrust(), 0.4)  # (a Destroyer-class's line: off it first)
	var dv := (want - Vector3(vel.x, 0, vel.z)).limit_length(70.0 * dt)
	vel.x += dv.x
	vel.z += dv.z
	pos.x += vel.x * dt
	pos.z += vel.z * dt
	_settle = want != Vector3.ZERO
	return there


## A home as a place to make for: where it is, if there's a floor under it there; else the surface over it (the rim: a story's has no height).
func _tn_top(p: Vector3) -> Vector3:
	if absf(Terrain.interior.floor_at(p + Vector3(0, 2, 0)) - p.y) < 30.0 and Terrain.interior.is_free(p + Vector3(0, 6, 0)):
		return p
	return Vector3(p.x, Terrain.ground_top(p.x, p.z), p.z)


## Its place by its lead, pulled in till no rock's between the two (it lay in the next passage: a long way round to it).
func _tn_slot_look(leader) -> void:
	var off := Basis(Vector3.UP, _frame_yaw(leader)) * (TUNNEL_SLOT.get(slot, Vector3(0, 0, 80)) as Vector3)
	var a: Vector3 = leader.pos + Vector3(0, 8, 0)
	for k: float in [1.0, 0.7, 0.45]:
		_tn_sk = k
		if not Terrain.interior.ray(a, a + off * k).is_finite():
			return


## Under this roof how high its feet may go (INF: the open sky, or no Hive): _vertical's, the jumps', the escape's.
func _tn_roof_look() -> void:
	_tn_roof = INF
	if Terrain.interior == null:
		return
	var a := pos + Vector3(0, 10, 0)
	var r: Vector3 = Terrain.interior.ray(a, a + Vector3(0, 120, 0))
	if r.is_finite():
		_tn_roof = maxf(r.y - LaserNet.body_top(model.stance) - 3.0, pos.y - agl)


## PULLED BACK (panic "retreat") inside a Hive: home for good by the passages (_go_home), or to its lead's side; its own guns still going.
func _tn_retreat(dt: float, swarm: Swarm, ldr) -> void:
	_panic_t += dt
	if going_home:
		if _home_lost_it():
			return
		if _tn_fly(dt, _tn_top(_home_pt), 60.0, RETREAT_V * (1.0 - HOME_WOBBLE * (0.5 + 0.5 * sin(_t * 1.7 + float(slot))))) and not home_safe:
			home_safe = true
			LogBatch.out("HOME %s: home, out of it (propellant %.0f%%)" % [callsign, propellant])
	else:
		var led: bool = ldr != null and is_instance_valid(ldr) and ldr.alive and not ldr is Story.Lead
		_tn_fly(dt, ldr.pos if led else pos, 30.0, RETREAT_V * 1.6)
		_retreat_clear = _retreat_clear + dt if TunnelSwarm.live == null or not TunnelSwarm.live.contact(pos, TUNNEL_CLEAR_R) else 0.0
		if _retreat_clear >= RETREAT_CLEAR_T and _armed() and not _dry_out:
			panic = ""
			stress = 40.0
			_decide_t = 0.0
			LogBatch.out("RETREAT OVER %s: clear, back to the fight" % callsign)
	if latched > 0 and fmod(_panic_t, 1.5) < dt:
		swarm.shake_off(slot, 1)


## STUCK (Hive review 2026-12-26: nothing brought one back): well short of its place and going nowhere for TUNNEL_STUCK s, off the fight:
## onto the floor of the passages again; the same again with nobody watching, up the way it should have come, behind its lead.
func _tn_stuck_tick(dt: float, leader, left: float) -> void:
	if leader == null or left < 60.0 or downed or pinned or pos.distance_to(_tn_was) > 12.0 or not leader.alive \
			or (TunnelSwarm.live != null and TunnelSwarm.live.contact(pos, 60.0)):
		_tn_was = pos if pos.distance_to(_tn_was) > 12.0 or not _tn_was.is_finite() else _tn_was
		_tn_still = 0.0
		return
	_tn_still += dt
	if _tn_still < TUNNEL_STUCK:
		return
	_tn_still = 0.0
	var sp = Terrain.interior
	var to: Vector3 = NavigationServer3D.map_get_closest_point(sp.navmesh.map, Vector3(pos.x, pos.y - agl, pos.z))
	if _tn_tries > 0 or to.distance_to(pos) < 3.0:
		var way: PackedVector3Array = sp.navmesh.path(leader.pos - Vector3(0, leader.agl, 0), to, true, true)
		var run := 0.0
		for i in range(1, way.size()):
			run += way[i].distance_to(way[i - 1])
			if run >= 150.0 and not _tn_seen(way[i]) and not _tn_seen(pos):
				to = way[i]
				_tn_tries = 0
				break
	_tn_tries += 1
	LogBatch.out("TUNNEL WING %s stuck at %s, %.0f m short: put back at %s" % [callsign, pos.round(), left, to.round()])
	pos = Vector3(to.x, sp.floor_at(to + Vector3(0, 2, 0)), to.z)
	vel = Vector3.ZERO
	_tn_ok = pos
	_tn_t = 0.0
	_tn_keep = 0


## In any player's sight?
func _tn_seen(p: Vector3) -> bool:
	for h in [Game.player] + Game.wing:
		if h != null and is_instance_valid(h) and (h is PilotMech or h is RemotePilot) and h.pos.distance_to(p) < 900.0 \
				and not Terrain.interior.ray(h.pos + Vector3(0, 14, 0), p + Vector3(0, 10, 0)).is_finite():
			return true
	return false


## By this point of the way: within TUNNEL_NEXT of it, or gone past it toward the one after (at 130 m/s it turns in 240 m: one missed
## by more than TUNNEL_NEXT was circled, 2026-12-24).
func _tn_past(at: Vector3, next: Vector3) -> bool:
	var off := Vector2(pos.x - at.x, pos.z - at.z)
	var d := off.length()
	return d < TUNNEL_NEXT or (d < TUNNEL_PAST and off.dot(Vector2(next.x - at.x, next.z - at.z)) > 0.0)


## The most speed the way ahead can be flown at (m/s): slowing for its corners, and for a drop it hasn't come down yet (it went over the
## tunnel's roof at the bottom of BLACK MARROW's ramps, back up on the surface, and round again, 2026-12-24).
func _tn_pace(lead_agl: float) -> float:
	var cap := TUNNEL_TOP
	var p := Vector2(pos.x, pos.z)
	var d := 0.0
	for i in range(_tn_i, _tn_path.size() - 1):
		var a := Vector2(_tn_path[i].x, _tn_path[i].z)
		var leg := a - p
		d += leg.length()
		if d > TUNNEL_LOOK:
			break
		var on := Vector2(_tn_path[i + 1].x, _tn_path[i + 1].z) - a
		if leg.length() > 3.0 and on.length() > 3.0:
			var v := lerpf(TUNNEL_TOP, TUNNEL_CORNER, clampf(absf(leg.angle_to(on)) / 1.4, 0.0, 1.0))
			cap = minf(cap, sqrt(v * v + 2.0 * TUNNEL_BRAKE * d))
		p = a
	var over := agl - maxf(26.0, lead_agl + 10.0)
	if over > 0.0:
		cap = maxf(cap * clampf(1.0 - over / 40.0, 0.25, 1.0), TUNNEL_CORNER)
	return cap


## THE WALL'S SLOTS (THE SEAWALL, the Developer 2026-12-05 #4: "my wingmates hovering behind rather than standing on the wall
## near me"; "he was hovering behind the wall on the city side, trying to stay near me, when he could just stand next to me"):
## its lead standing on the walkway (or the story's lead point there), slow, a formation / fight spot that falls off it (a
## slot behind the lead: the walkway is 40 m across, its land edge 20 m back of its middle, the slots 30-60 m back) is put on
## the walkway instead, along the wall on the side the slot was on (Two and Three either side of a slot dead behind), at
## least WALL_SLOT_GAP m off the lead and no more than WALL_SLOT_FAR, WALL_SLOT_EDGE m inside its edges. Off the walkway the
## spot ends up under its land face: the NOE terrain-follow saw the walkway ahead and climbed (Terrain.deck_ahead) while the
## face held it off, a hover behind the wall for good. Standing segments only (a breach there: the spot as it was).
## Its lead not on the walkway, a spot within WALL_SLOT_NEAR_YOU of the player standing on it goes the same way, on the player.
## _wall_goal: the walkway spot it was given (INF none): _vertical takes it up the face onto it in jump mode.
const WALL_SLOT_GAP := 32.0
const WALL_SLOT_FAR := 90.0
const WALL_SLOT_EDGE := 7.0
const WALL_SLOT_R := 220.0  # m: a spot further off its lead than this is its own business
const WALL_SLOT_LEAD_V := 20.0  # m/s: a lead faster than this is going somewhere, over the wall or along it
const WALL_SLOT_NEAR_YOU := 120.0  # m: (its lead not on the walkway) a spot this near the player standing on it


func _wall_slot(spot: Vector3, leader) -> Vector3:
	_wall_goal = Vector3.INF
	var sw = SeawallSite.current
	if _ws_off or sw == null or Terrain.deck == null or leader == null or sw.seg_a.is_empty():
		return spot
	var ref = leader
	var ltop := _walk_top(ref)
	if ltop == -INF or Vector2(spot.x - ref.pos.x, spot.z - ref.pos.z).length() > WALL_SLOT_R:
		# (its lead not on the walkway (off it, up over it, on its way): the player standing on it with the spot near them
		# all the same: the story's lead point elsewhere, its slot by the player, the hover under the face as before)
		ref = Game.player
		ltop = _walk_top(ref) if ref != leader else -INF
		if ltop == -INF or Vector2(spot.x - ref.pos.x, spot.z - ref.pos.z).length() > WALL_SLOT_NEAR_YOU:
			return spot
	var lp: Vector3 = ref.pos
	var stop: float = Terrain.deck.top_at(spot.x, spot.z)
	if stop > -INF and absf(stop - ltop) < 2.0:
		_wall_goal = Vector3(spot.x, stop, spot.z)
		return _wall_goal
	var lp2 := Vector2(lp.x, lp.z)
	if _ws_seg < 0 or _ws_seg >= sw.seg_a.size() or _seg_d(sw, _ws_seg, lp2) > float(sw._hw):
		var bd := INF
		for i in sw.seg_a.size():
			var d := _seg_d(sw, i, lp2)
			if d < bd:
				bd = d
				_ws_seg = i
	var a: Vector2 = sw.seg_a[_ws_seg]
	var dir: Vector2 = (sw.seg_b[_ws_seg] - a).normalized()
	var n: Vector2 = sw.seg_n[_ws_seg]
	var cl := a + dir * (lp2 - a).dot(dir)  # (the wall's middle line abreast of the lead)
	var s2 := Vector2(spot.x, spot.z)
	var along := (s2 - lp2).dot(dir)
	var side := signf(along) if absf(along) > 1.0 else (1.0 if slot % 2 == 0 else -1.0)
	var hw := float(sw._hw) - WALL_SLOT_EDGE
	var across := clampf((s2 - cl).dot(n), -hw, hw)
	for sd in [side, -side]:
		var p2: Vector2 = cl + dir * sd * clampf(absf(along), WALL_SLOT_GAP, WALL_SLOT_FAR) + n * across
		var top: float = Terrain.deck.top_at(p2.x, p2.y)
		if top > -INF and absf(top - ltop) < 2.0:
			_wall_goal = Vector3(p2.x, top, p2.y)
			return _wall_goal
	return spot  # (a breach either side of it, or the wall's end: as it was)


## The walkway's top under a machine standing (or the story's lead point resting) on it, slow; -INF otherwise.
static func _walk_top(w) -> float:
	if w == null or not is_instance_valid(w):
		return -INF
	var p: Vector3 = w.pos
	var top: float = Terrain.deck.top_at(p.x, p.z)
	if top == -INF or p.y > top + 12.0 or Vector2(w.vel.x, w.vel.z).length() > WALL_SLOT_LEAD_V:
		return -INF
	return top


static func _seg_d(sw, i: int, p: Vector2) -> float:
	var a: Vector2 = sw.seg_a[i]
	var ab: Vector2 = sw.seg_b[i] - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
	return p.distance_to(a + ab * t)


## Its spot on its lead in the jump-mode fight: the flight lead's order's (LeadOrders), else the mission's, else the pair's / the table's.
func _flank_spot() -> Vector3:
	if order_flank != Vector3.INF:
		return order_flank
	if order_mode == "split" and pair_flank != Vector3.INF:
		return pair_flank  # (SPLIT IN TWO: the pairs' own spots, whatever the mission's)
	return flank if flank != Vector3.INF else _flank_default()


func _flank_default() -> Vector3:
	if pair_flank != Vector3.INF:
		return pair_flank  # (THE PAIRS: loose on its lead, or Three on its own point: scripts/wing_pairs.gd)
	if flank_table.has(slot):
		return flank_table[slot]
	return FLANK.get(slot, Vector3(0, 0, 60)) as Vector3


## Every think: one walk of the live BETA for the nearest to it and to the lead (the calm check and
## the state machine both read it).
func _scan(leader, swarm: Swarm) -> void:
	var lp: Vector3 = leader.pos
	var grind := doctrine == "grind"
	# (THE WING'S BETA GRID: the nearest to her and to One by rings, CALM_R and a margin out (past that only "far"
	# is ever asked); the threat and the step back from those within ENGAGE_OUT of either)
	# (WINGPICK: the whole walk in one C++ pass, WingGrid.scan; --swarm=gd / --wing-pick=gd: _scan_gd)
	var r: PackedFloat64Array
	if _pk == null and not _pgn_tried:
		_pg_fresh(swarm)
	if _pk != null:
		_pg_fresh(swarm)
		r = _pk.scan(pos, lp, CALM_R + 100.0, ENGAGE_OUT, KITE_R, grind and kp_late <= 0.0)
	else:
		r = _scan_gd(lp, swarm, grind)
	var bm := r[0]
	var bl := r[1]
	var bpd := r[2]
	var bp := Vector3(r[3], r[4], r[5])
	var kite := Vector3(r[6], 0.0, r[7])
	_near_me = bm
	_near_lead = bl
	if grind and _near_n >= KITE_CROWD and _crowd_mid != Vector3.INF:
		var aw := Vector3(pos.x - _crowd_mid.x, 0.0, pos.z - _crowd_mid.z)
		kite += (aw.normalized() if aw.length() > 1.0 else Vector3(-sin(yaw), 0.0, -cos(yaw)) * -1.0) * KITE_R * 0.6
	_kite = kite.normalized() if kite.length() > 1.0 else Vector3.ZERO
	_threat_p = bp
	_near_threat = bpd


## _scan's walk in GDScript (WINGPICK's fallback): [nearest to her, nearest to One, the
## threat's distance, its x, y, z, the grind's kite x, z].
func _scan_gd(lp: Vector3, swarm: Swarm, grind: bool) -> PackedFloat64Array:
	var bp := Vector3.INF
	var bpd := INF
	var kite := Vector3.ZERO
	var bm := _pg_nearest(swarm, pos, CALM_R + 100.0)
	var bl := _pg_nearest(swarm, lp, CALM_R + 100.0)
	var scan: Array = _pg_near(swarm, pos, ENGAGE_OUT)
	if lp.distance_to(pos) > 1.0:
		scan.append_array(_pg_near(swarm, lp, ENGAGE_OUT))
	for c in scan:
		var cp: Vector3 = Swarm.bpos(c)
		var dm := cp.distance_to(pos)
		var dl := cp.distance_to(lp)
		if grind and kp_late <= 0.0 and dm < KITE_R and dm > 1.0 and (Swarm.bkind(c) == "grappler" or Swarm.bkind(c) == "destroyer"):
			kite += Vector3(pos.x - cp.x, 0.0, pos.z - cp.z) / dm * (KITE_R - dm)  # (the grind's step back: the nearer, the harder)
		var dd := minf(dm, dl)
		if dd < bpd and dd < ENGAGE_OUT and _real(c, swarm):
			bpd = dd
			bp = cp
	return PackedFloat64Array([bm, bl, bpd, bp.x, bp.y, bp.z, kite.x, kite.z])


## THE CREST: ROUND TO ITS FLANK (the rule, its numbers and its think: Wingman._cf_think, wingman.gd). Its state here,
## where _tac_think and _move_tac can read it: while _cf_c is set her spot (_tac_off_v) is the flank's, not replanned.
var _cf_c: Dictionary = {}  # the Destroyer-class she's working round ({}: none)
var _cf_side := 1.0  # which side of it (+1 its right, -1 its left)
var _cf_r := 0.0  # m off it she keeps
var _cf_t := 0.0  # s on the way round, then s on its flank
var _cf_shot := false  # round: on its flank, shooting
var _cf_cd := 0.0  # s till the next try
var _cf_seen: Dictionary = {}  # the nearest one not charging that the last pick passed over (_crest_waste)
var _cf_seen_d := INF
var _cf_last: Dictionary = {}  # the last one tried (not again for CF_SAME_GAP)
var _cf_last_t := -100.0
var cf_n := 0  # (tests) flank moves started
var cf_ok := 0  # (tests) ...that got her onto its flank


const BB_PUSH := 400.0  # m out of its spot at most, to get in under a big BETA's guns


func _tac_able() -> bool:
	return not _tac_off and _fight and (not scripted or tac_scripted) and story_post == Vector3.INF and panic == "" and not berserk \
		and not jump_lost and fight_hover <= 0.0 and not _bomb_hold and puppet == null and story_alt < 0.0 and not haf


## Every think (0.3 s): HOLD or ENGAGE, with hysteresis and dwell times (see ENGAGE_IN).
func _tac_think(leader) -> void:
	if not _fight:
		if tac != "":
			tac = ""
			_fly = false
		_tac_t = 0.0
		_tac_contact = 0.0
		_tac_quiet = 0.0
		return
	_tac_t += 0.3
	var nd := _near_threat
	var hot: bool = latched > 0 or not _target.is_empty() or nd < ENGAGE_IN
	var cold: bool = latched == 0 and _target.is_empty() and nd > ENGAGE_OUT
	_tac_contact = _tac_contact + 0.3 if hot else 0.0
	_tac_quiet = _tac_quiet + 0.3 if cold else 0.0
	var was := tac
	if tac == "":
		tac = "engage" if hot and not idle else "hold"
	elif tac == "hold":
		if not idle and (latched > 0 or nd < ENGAGE_NOW or (_tac_contact >= TAC_CONTACT and _tac_t >= TAC_MIN_HOLD)):
			tac = "engage"
	elif _tac_quiet >= TAC_QUIET and _tac_t >= TAC_MIN_ENGAGE:
		tac = "hold"
	if tac != was:
		if was != "":
			tac_switches += 1
			if _tac_log:
				LogBatch.out("WINGTAC %.1f %s %s -> %s (nearest %.0f m%s)" % [_t, callsign, was, tac, nd, ", target" if not _target.is_empty() else ""])
		_tac_t = 0.0
		_tac_yaw = _frame_yaw(leader)
		_tac_off_v = Vector3.INF
		_tac_face = INF
		_settle = false
	if absf(angle_difference(_tac_yaw, _frame_yaw(leader))) > TAC_TURN:
		_tac_yaw = _frame_yaw(leader)
		_tac_off_v = Vector3.INF
	# Holding: face the threat axis (the nearest formation, or the nearest one out of it), turning only
	# when it has moved past the deadband.
	var axis := _threat_yaw
	if _threat_p != Vector3.INF:
		axis = atan2(-(_threat_p.x - pos.x), -(_threat_p.z - pos.z))
	if axis == INF:
		axis = _tac_yaw
	if _tac_face == INF or absf(angle_difference(_tac_face, axis)) > TAC_FACE_DB:
		_tac_face = axis
	# The spot: planned now and then, kept unless the new one is well off it.
	_tac_plan_t -= 0.3
	if _tac_able() and (_tac_off_v == Vector3.INF or _tac_plan_t <= 0.0) and _cf_c.is_empty():  # (not while she works round a Destroyer-class: _cf_think)
		_tac_plan_t = ENGAGE_REPLAN
		var fl: Vector3 = _flank_spot()
		var off := Basis(Vector3.UP, _tac_yaw) * fl
		if tac == "engage":
			var tp: Vector3 = Swarm.bpos(_target) if not _target.is_empty() else _threat_p
			if tp != Vector3.INF:
				var base: Vector3 = leader.pos + off
				var to_t := Vector3(tp.x - base.x, 0, tp.z - base.z)
				var d := to_t.length()
				if d > 1.0:
					var rg := fight_range()  # (the pilot's range, list item 36: mid is the usual ENGAGE_STANDOFF / ENGAGE_PUSH)
					var back := RANGE_BACK if rg == "long" and doctrine != "grind" else 0.0
					var out := GRIND_PUSH_MAX + _fray() if doctrine == "grind" else float(RANGE_PUSH[rg])
					var off_d := float(RANGE_STANDOFF[rg])
					if _target.has("bb") and is_instance_valid(_target["bb"]) and _target["bb"] is BigCreature and not WingHazards.off:
						# (a big BETA: from where its weapon is weakest, as near or as far as that is)
						var band: Vector2 = (_target["bb"] as BigCreature).stand_off()
						if band.x > off_d:
							back = maxf(back, band.x - off_d)
						elif band.y < off_d:
							out = maxf(out, BB_PUSH)
						off_d = clampf(off_d, band.x, band.y)
					if order_push >= 0.0:  # (THE FLIGHT LEAD'S ORDER: no further out of its spot than this)
						back = minf(back, order_push)
						out = minf(out, order_push)
					off += to_t / d * clampf(d - off_d, -back, out)  # (the grind: the formation holds)
		if doctrine == "grind" and kp_back != Vector3.ZERO:
			off = kp_back * KP_BACK_D + Basis(Vector3.UP, _tac_yaw) * Vector3(float(slot - 2) * 50.0, 0.0, 0.0)  # (THE KILL PRESSURE: low on propellant, dropped back behind the lead)
		if _tac_off_v == Vector3.INF or off.distance_to(_tac_off_v) > ENGAGE_SNAP:
			_tac_off_v = off
	if _style_log and _t - _style_log_t >= 5.0:  # (--wingstyle-log: list item 36's check)
		_style_log_t = _t
		LogBatch.out("WINGSTYLE t=%.1f %s range %s tac %s nearest BETA %.0f m, spot %.0f m off the lead" % [_t, callsign, fight_range(), tac, _near_me,
			_tac_off_v.length() if _tac_off_v != Vector3.INF else -1.0])
	# Up on the units for a long way, the sky open there and at the spot, the tank able to pay for it.
	var ground := Terrain.decked(pos, Terrain.surface(pos.x, pos.z))
	_low_ceil = _ceiling - ground < FLY_ROOM
	if _tac_able() and _tac_off_v != Vector3.INF:
		var spot: Vector3 = leader.pos + _tac_off_v
		var dsp := Vector2(spot.x - pos.x, spot.z - pos.z).length()
		var can_fly: bool = not _low_ceil and propellant > FLY_FUEL and _thrust() > 0.6 and (latched == 0 or bool(call("_holds_up")))
		if not _fly and can_fly and dsp > FLY_MIN_D and Game.lasers != null:
			var at: Array = Game.lasers.feet_ceiling(spot.x, spot.z, LaserNet.body_top(model.stance))
			_fly = float(at[0]) - Terrain.surface(spot.x, spot.z) >= FLY_ROOM
		elif _fly and (not can_fly or dsp < 35.0):
			_fly = false  # (there, or the sky's closing or the tank's low: down onto the legs)
	else:
		_fly = false


## The move in HOLD / ENGAGE: to its spot in the player's modes, then planted (see ENGAGE_IN).
func _move_tac(dt: float, leader) -> void:
	if go_delay > 0.0 and _d_esc == Vector3.ZERO:
		# (a paced move order: the lead leads off first, this one carries on as it was; _timers counts it down)
		pos.x += vel.x * dt
		pos.z += vel.z * dt
		return
	var lead_vel: Vector3 = leader.vel
	var lv := Vector3(lead_vel.x, 0, lead_vel.z)
	if _tac_off_v == Vector3.INF:
		# (first ticks in the fight, before the next think plans it: its flank spot)
		var fl: Vector3 = _flank_spot()
		_tac_off_v = Basis(Vector3.UP, _tac_yaw if tac != "" else _frame_yaw(leader)) * fl
	var spot: Vector3 = _wall_slot(leader.pos + _tac_off_v + _dz_shift + _haz_shift + _look_shift, leader)  # (THE WALL'S SLOTS)
	if CityNav.on():
		var way := CityNav.route(slot, pos, spot)  # (THE CITY'S ROUTES)
		lv = CityNav.pace(slot, pos, spot, way, lv)
		spot = way
	var to := Vector3(spot.x - pos.x, 0, spot.z - pos.z)
	var d := to.length()
	var out := (TAC_OUT_ENG if tac == "engage" else TAC_OUT_HOLD) + 2.0 * maxf(float(sk["drift"]) - 1.0, 0.0)
	if not _settle and d > out:
		_settle = true
	elif _settle and d < TAC_IN:
		_settle = false
	var want := lv  # (inside the deadband: it rides with the lead, or stands dead)
	if _settle:
		var top: float
		if _fly:
			top = (PilotMech.HOVER_TOP if d > 350.0 and propellant > 45.0 else PilotMech.HOVER_SPEED) * maxf(_thrust(), 0.4)
		elif d > 140.0 and propellant > 10.0:
			top = PilotMech.SKIM_SPEED * _legs()  # (boost-skimming the ground: it costs, _burn_estimate)
		elif d < 25.0:
			top = PilotMech.WALK_SPEED * 1.5
		else:
			top = RUN_SPEED_AI * _legs()
		want = lv + to / maxf(d, 0.001) * minf(top, d * 0.9 + 2.0)
		var combined := top + lv.length()
		if want.length() > combined:
			want = want.normalized() * combined
	if _back_off != Vector3.ZERO:
		want += _back_off * 30.0  # a target too steep under the guns: open the range
	var kite_thrust := _thrust() if doctrine == "grind" and _kite != Vector3.ZERO else 0.0
	var kiting := kite_thrust > 0.2
	if kiting:
		want = _kite * KITE_V * maxf(kite_thrust, 0.5) + lv * 0.3  # (THE KILL DOCTRINE's grind: a step back from the big one, firing)
	if _stall > 0.0 and not kiting:
		want = _stall_dir  # a rookie's muddle: stopped dead, or off the wrong way
	if _d_esc != Vector3.ZERO:
		want = _d_esc * D_JINK * maxf(_thrust(), 0.4)  # off the Destroyer's line, flat out, before anything else
	want = _leg_speed_limit(want)
	var hv := Vector3(vel.x, 0, vel.z)
	var acc := (110.0 if _d_esc != Vector3.ZERO or kiting else (PilotMech.HOVER_ACCEL if _fly else 70.0)) * (0.5 if _crippled() else 1.0) * float(sk["fight_accel"])
	var dv := (want - hv).limit_length(acc * dt)
	vel.x += dv.x
	vel.z += dv.z
	if want == Vector3.ZERO and Vector2(vel.x, vel.z).length() < 0.3:
		vel.x = 0.0  # (stopped: stopped, not creeping)
		vel.z = 0.0
	pos.x += vel.x * dt
	pos.z += vel.z * dt


## --wingtac-log: once a minute a pilot, what it did in the fight (see ENGAGE_IN). HOLD figures only
## while the lead stands (a moving lead takes the spot with it).
func _tac_log_tick(dt: float, leader) -> void:
	if _tl.is_empty():
		_tl = {"t": 0.0, "hold": 0.0, "hold_m": 0.0, "hold_deg": 0.0, "eng": 0.0, "eng_m": 0.0, "sw0": tac_switches, "air": 0.0, "jumps": 0,
			"low": 0.0, "air_low": 0.0, "fight": 0.0, "yaw0": yaw, "pos0": pos, "was_air": false, "all": {}, "lead0": leader.pos, "lead_m": 0.0,
			"settles": 0, "was_settle": _settle, "adj_m": 0.0, "far": false}
	var L := _tl
	L["t"] += dt
	var moved := Vector2(pos.x - (L["pos0"] as Vector3).x, pos.z - (L["pos0"] as Vector3).z).length()
	var turned := absf(rad_to_deg(angle_difference(float(L["yaw0"]), yaw)))
	L["pos0"] = pos
	L["yaw0"] = yaw
	var lmoved := Vector2(leader.pos.x - (L["lead0"] as Vector3).x, leader.pos.z - (L["lead0"] as Vector3).z).length()
	L["lead0"] = leader.pos
	var held: bool = _fight and (tac == "hold" or idle) and _lead_slow and alive and phase == "mech"
	if held:
		L["hold"] += dt
		L["hold_m"] += moved
		L["hold_deg"] += turned
		L["lead_m"] += lmoved
		if _settle and not bool(L["was_settle"]) and not _tac_off:
			L["settles"] += 1  # (a walk back onto the spot started)
		var fl: Vector3 = _flank_spot()
		var sp: Vector3 = leader.pos + Basis(Vector3.UP, _tac_yaw) * fl
		if Vector2(sp.x - pos.x, sp.z - pos.z).length() < 40.0:
			L["adj_m"] += moved  # (small repositions: on or about its spot, not a walk of more than 40 m to it)
	L["was_settle"] = _settle
	if not held and _fight and tac == "engage":
		L["eng"] += dt
		L["eng_m"] += moved
	if _fight:
		L["fight"] += dt
		var air: bool = agl > 3.0
		if air:
			L["air"] += dt
			if _low_ceil:
				L["air_low"] += dt
		if air and not bool(L["was_air"]):
			L["jumps"] += 1
		L["was_air"] = air
		if _low_ceil:
			L["low"] += dt
	if float(L["t"]) < 60.0:
		return
	var all: Dictionary = L["all"]
	for k in ["t", "hold", "hold_m", "hold_deg", "eng", "eng_m", "air", "jumps", "low", "air_low", "fight", "lead_m", "settles", "adj_m"]:
		all[k] = float(all.get(k, 0.0)) + float(L[k])
	all["sw"] = tac_switches
	var hm := float(L["hold"]) / 60.0
	LogBatch.out("WINGTAC MIN %s hold %.0f s: %.1f m/min moved (small repositions %.1f m/min, %d walks back, the lead %.0f m), %.0f deg/min turned | engage %.0f s %.0f m | switches %d | fight %.0f s, air %.1f s, jumps %d, low ceiling %.0f s (air under it %.1f s) | fuel %.0f%%" % [callsign,
		L["hold"], float(L["hold_m"]) / maxf(hm, 0.001) if hm > 0.0 else 0.0, float(L["adj_m"]) / maxf(hm, 0.001) if hm > 0.0 else 0.0, int(L["settles"]), L["lead_m"], float(L["hold_deg"]) / maxf(hm, 0.001) if hm > 0.0 else 0.0,
		L["eng"], L["eng_m"], tac_switches - int(L["sw0"]), L["fight"], L["air"], int(L["jumps"]), L["low"], L["air_low"], propellant])
	var ah := float(all["hold"]) / 60.0
	LogBatch.out("WINGTAC TOTAL %s %.0f s: hold %.0f s %.1f m/min (small repositions %.1f m/min, walks back %.2f/min) %.0f deg/min | engage %.0f s | switches %d (%.2f/min of fight) | fight %.0f s air %.0f s (%.0f%%) jumps %d (%.2f/min) | low ceiling %.0f s, air under it %.1f s" % [callsign,
		all["t"], all["hold"], float(all["hold_m"]) / ah if ah > 0.0 else 0.0, float(all["adj_m"]) / ah if ah > 0.0 else 0.0, float(all["settles"]) / ah if ah > 0.0 else 0.0, float(all["hold_deg"]) / ah if ah > 0.0 else 0.0, all["eng"],
		tac_switches, float(tac_switches) / maxf(float(all["fight"]) / 60.0, 0.001), all["fight"], all["air"],
		100.0 * float(all["air"]) / maxf(float(all["fight"]), 0.001), int(all["jumps"]), float(all["jumps"]) / maxf(float(all["fight"]) / 60.0, 0.001), all["low"], all["air_low"]])
	var keep_all := all
	var sw := tac_switches
	_tl = {}
	_tac_log_tick(0.0, leader)
	_tl["all"] = keep_all
	_tl["sw0"] = sw


## What it could take a charge on now: "shield", "sword" or "".
func _brace_kit() -> String:
	if noe or agl > 8.0 or phase != "mech" or downed or pinned or panic != "" or jump_lost or latched >= (6 if brace_id >= 0 else 3) or model == null \
			or float(parts["l_leg"]) <= 0.0 or float(parts["r_leg"]) <= 0.0 or story_post != Vector3.INF and not is_zero_approx(story_hover):
		return ""
	if shield != null and model.shield_fitted and shield.broken_t <= 0.0:
		return "shield"
	if melee != null and melee.engaged and melee.drawn and melee.act != "draw" and (model.sword2_held or not model.sword_one_hand) \
			and float(parts["l_arm"]) > 0.0 and float(parts["r_arm"]) > 0.0:
		return "sword"
	return ""


## THE BRACE: charge `l` (Swarm.destroyer_lanes' row; `n` of them in its lane) met on its feet? The nerve's rolled once a charge,
## by the pilot's hand for the hard dash (sk hd: a ROOKIE hardly ever, an ACE nearly always); one at a time, unless the plates
## (each kills one outright) will do for the next. True: it's braced (_brace_tick from here).
func _brace_try(l: Dictionary, n: int, seen: Array) -> bool:
	if _brace_off or float(l["tti"]) > BRACE_SEE or _hd_k >= 0 or _dz_dash > 0.0 or melee != null and melee.g != null and melee.g.away():
		return false
	var kit := _brace_kit()
	if kit == "":
		return false
	if kit == "sword" and melee.g.wary() and melee.g.n_charge >= 3:
		return false  # (a herd of them: the next one has it from the side)
	if kit == "sword" and melee.g.committed() and float(l["tti"]) < (1.0 - melee.g.u) * melee._len + 0.35:
		return false  # (the cut won't be done in time for the guard)
	var plated: bool = kit == "shield" and shield.plates > 0 and not ShieldBlock.edged(model)
	if n > (mini(shield.plates, 2) if plated else 1):
		return false
	if seen.size() < 4:
		seen.append(randf() < float(sk["hd"]) + (0.15 if plated else 0.0))
	if not bool(seen[3]):
		return false
	var at: Vector3 = l["pos"]
	if absf(angle_difference(yaw, atan2(-(at.x - pos.x), -(at.z - pos.z)))) / BRACE_TURN + 0.15 > float(l["tti"]):
		return false  # (no time to come round onto it)
	brace_id = int(l["id"])
	if brace_id < 0:
		brace_id = TUN_BRACE + TunnelSwarm.BODY_ID - brace_id  # (a Hive's tunnels': TunnelSwarm.lanes)
	brace_kit = kit
	_brace_end = _t + float(l["tti"]) + 1.2
	braces[0] += 1
	_destroyer_near = false
	_d_esc = Vector3.ZERO
	if _dz_log:
		LogBatch.out("WINGBRACE t=%.1f %s (%s) braces for #%d on the %s (%.1f s out, %.0f m off its line)" % [_t, callsign, pilot_class, brace_id, kit, float(l["tti"]), (l["off"] as Vector3).length()])
	return true


const TUN_BRACE := 1000000  # brace_id from here up: the tunnels' own number


## The Destroyer-class `id` (a brace_id) is, {} gone.
func _brace_foe(id: int) -> Dictionary:
	if id >= TUN_BRACE:
		return TunnelSwarm.charger(id - TUN_BRACE)
	var sw: Swarm = Game.swarm
	return sw.creatures[id] if sw != null and id >= 0 and id < sw.creatures.size() else {}


## Each tick, in the movement's place: the slide of one caught on the blade, or set for one coming. True: that's its move.
func _brace_tick(dt: float) -> bool:
	if _ram_plan != Vector2.ZERO:
		_ram_age += dt
		var left := maxf(0.0, 1.0 - _ram_age / _ram_plan.y)
		if left <= 0.0 or downed or pinned:
			_ram_plan = Vector2.ZERO
			model.ram_load = 0.0
			return false
		model.ram_load = left
		model.ram_time = _ram_age
		model.ram_shield = false
		vel.x = _ram_dir.x * _ram_plan.x * left
		vel.z = _ram_dir.z * _ram_plan.x * left
		_dimp_t = maxf(_dimp_t, 0.15)
		while _ram_next <= _ram_age:  # (SwordCqb._brace_tick's pulses: the arms take it)
			var force := (_ram_plan.x / 40.0) * (1.0 - _ram_next / _ram_plan.y)
			_ram_next += SwordCqb.RAM_PULSE
			for arm in ["l_arm", "r_arm"]:
				parts[arm] = maxf(float(parts[arm]) - 2.0 * force, 1.0)
		pos.x += vel.x * dt
		pos.z += vel.z * dt
		return true
	if brace_id < 0:
		return false
	var c := _brace_foe(brace_id)
	var ok: bool = not c.is_empty() and _t < _brace_end and _brace_kit() == brace_kit
	if ok:
		var to := Vector3(Swarm.bpos(c).x - pos.x, 0.0, Swarm.bpos(c).z - pos.z)
		var cf := Vector3(-sin(float(Swarm.byaw(c))), 0.0, -cos(float(Swarm.byaw(c))))
		ok = bool(Swarm.balive(c)) and to.dot(cf) < 4.0 and (to - cf * to.dot(cf)).length() < BRACE_OFF + 8.0
		if ok:
			yaw = rotate_toward(yaw, atan2(-to.x, -to.z), BRACE_TURN * dt)
	if not ok:
		if _dz_log:
			LogBatch.out("WINGBRACE t=%.1f %s lets go of #%d (kit %s, %s, latched %d, %.1f s left, act %s)" % [_t, callsign, brace_id, _brace_kit(), brace_kit, latched, _brace_end - _t, melee.act if melee != null else "-"])
		brace_id = -1
		return false
	var hv := Vector3(vel.x, 0.0, vel.z).move_toward(Vector3.ZERO, 60.0 * dt)
	vel.x = hv.x
	vel.z = hv.z
	pos.x += vel.x * dt
	pos.z += vel.z * dt
	return true


## The blow (take_damage "destroyer_ram"): caught on the guard, the player's own rule (SwordCqb.brace_ram)? True: taken.
func _brace_ram(part: String) -> bool:
	var sw: Swarm = Game.swarm
	if sw == null or _ram_plan != Vector2.ZERO or _dimp_t > 0.0 or melee == null or not melee.drawn or _brace_kit() != "sword" \
			or not (melee.act == "guard" or melee.act == "parry" and melee.t / melee._len >= SwordMoves.PARRY_RISE):
		return false
	if _dz_log:
		LogBatch.out("WINGBRACE t=%.1f %s ram on the guard: %s" % [_t, callsign, part])
	var token := part.get_slice(",", 4) if part.count(",") >= 4 else ""
	var id := int(token) if token.is_valid_int() else -1
	if id < 0:  # (the tunnels': the blow doesn't name it; the one it's braced for, else the nearest)
		id = brace_id if brace_id >= TUN_BRACE else -1
		var bd := INF
		for r in TunnelSwarm.rammers(pos) if id < 0 else []:
			var rd := Swarm.bpos(r).distance_squared_to(pos)
			if rd < bd:
				bd = rd
				id = TUN_BRACE + int(r["tun"])
	var c := _brace_foe(id)
	if c.is_empty():
		return false
	if not bool(Swarm.balive(c)) or Swarm.bkind(c) != "destroyer":
		return false
	var to := (Swarm.bpos(c) - pos).slide(Vector3.UP)
	var path := Vector3(-sin(float(Swarm.byaw(c))), 0.0, -cos(float(Swarm.byaw(c))))
	var face := Basis(Vector3.UP, yaw) * Vector3.FORWARD
	if to.length() > 40.0 or face.dot(to.normalized()) < SwordCqb.RAM_FRONT or path.dot(-to.normalized()) < 0.55 or face.dot(-path) < 0.4:
		return false
	var speed := float(Swarm.bv_or(c, 0.0))
	var dual: bool = model.sword2_held
	if speed < DestroyerImpact.STILL_V or (not c.has("tun") and not sw.sword_brake(id, slot, dual, false, false, 0.0)):
		return false
	_ram_plan = SwordCqb.brake_plan(speed, dual, false, 0.0)
	_ram_dir = path
	_ram_age = 0.0
	_ram_next = 0.0
	brace_id = -1
	braces[1] += 1
	_hd_stop()
	melee._guard_until = melee._clock + _ram_plan.y
	melee._stat("braced")
	melee.g.caught(c)
	melee._sfx("sword_clang", 2.0)
	if _dz_log:
		LogBatch.out("WINGBRACE t=%.1f %s (%s) CAUGHT #%d on the blade at %.0f km/h" % [_t, callsign, pilot_class, id, speed * 3.6])
	return true


## No room over the tall ones' heads (a Laser-class's sight just above): everything's done low, round them.
func low_sky() -> bool:
	return _ceiling - (pos.y - agl) < LOW_ROOM + 4.0


## Every think: the Destroyer-class charges this pilot stands in the lane of (see DZ_LANE). Each one
## seen long enough (its reaction delay) shifts the fight spot sideways out of its lane; the nearest
## that's DZ_DODGE s or less away and still square on starts the dash.
func _dz_read(swarm: Swarm) -> void:
	_dz_shift = Vector3.ZERO
	var set_for := brace_id
	if _ram_plan != Vector2.ZERO or set_for >= 0 and not (melee != null and melee.g != null and melee.g.wary()):
		return  # (THE BRACE: its mind's made up)
	# (THE BREAK-OUT, up over their backs: a dash now would only bring it down short. A pilot with the tactics still watches them
	# from up there, and comes down knowing which is coming)
	var up: bool = melee != null and melee.g != null and melee.engaged and (melee.g.over_them() or melee.g.wary() and melee.g.away() and (not low_sky() or melee._clock - melee._hop_at < 0.5))
	if up and not melee.g.wary():
		return
	if not dz_on or phase != "mech":
		_dz_seen.clear()
		return
	var lanes: Array = swarm.destroyer_lanes(pos, DZ_SEE, DZ_LANE + 10.0)
	if TunnelSwarm.live != null:
		lanes = lanes + TunnelSwarm.lanes(pos, DZ_SEE, DZ_LANE + 10.0)
	var seen := {}
	var worst := {}
	var head := {}  # the soonest one it could brace for
	var n_in := 0
	# (a hard dash braking or getting its feet under it: a good hand cuts that short for the next one, as the player's next press does)
	var cut: bool = not _low_off and _hd_k >= 0 and (_hd_ph == HardDash.PHASE_BRAKE or _hd_ph == HardDash.PHASE_RECOVER) and float(sk["hd"]) >= (0.5 if _round_off else ROUND_HD)
	var k0 := _hd_k
	if cut:
		_hd_k = -1
	var able := _dz_able()  # (down or getting up it can't act, but it still watches them come)
	_hd_k = k0
	for l in lanes:
		var id := int(l["id"])
		var s: Array = _dz_seen.get(id, [_t, randf_range(DZ_REACT.x, DZ_REACT.y) * float(sk["react"]), randf() < float(sk["dash"])])
		seen[id] = s
		if not able or _t - float(s[0]) < float(s[1]):
			continue  # (not taken in yet)
		var off: Vector3 = l["off"]
		var lat := off.length()
		var f: Vector3 = l["fwd"]
		var out := off / lat if lat > 0.5 else Vector3(-f.z, 0, f.x) * (1.0 if slot % 2 == 0 else -1.0)
		_dz_shift += out * maxf(DZ_LANE + 10.0 - lat, 0.0)
		if lat < DZ_LANE and float(l["tti"]) < BRACE_SEE + 0.8:
			n_in += 1
			if lat < BRACE_OFF and (head.is_empty() or float(l["tti"]) < float(head["tti"])):
				head = l
		if lat < DZ_LANE and float(l["tti"]) < DZ_DODGE and (worst.is_empty() or float(l["tti"]) < float(worst["tti"])) and (s.size() < 3 or bool(s[2])):
			worst = l
	_dz_seen = seen
	_dz_shift = _dz_shift.limit_length(DZ_SHIFT_MAX)
	if up:
		return
	if cut and able and not worst.is_empty() and float(worst["tti"]) < 1.2:
		_hd_stop()
	if set_for < 0 and not head.is_empty() and _brace_try(head, n_in, seen[int(head["id"])]):
		return
	if _dz_log:
		for l in lanes:
			if float(l["tti"]) < 1.5 and (l["off"] as Vector3).length() < 20.0:
				var sn: Array = seen[int(l["id"])]
				LogBatch.out("WINGCHARGE %.1f %s #%d %.1f s out, %.0f m off, v %.0f: able %s, seen %.1f of %.1f s, nerve %s / %s, lanes %d, dash %.1f cd %.1f hd %d act %s %s" % [_t, callsign, int(l["id"]),
					float(l["tti"]), (l["off"] as Vector3).length(), float(l["v"]), able, _t - float(sn[0]), float(sn[1]), sn[2], sn[3] if sn.size() > 3 else "-", n_in, _dz_dash, _dz_dash_cd, _hd_k,
					melee.mode if melee != null else "", melee.act if melee != null else ""])
	if set_for >= 0:
		# (set for one: is another on its way in from elsewhere? Then it's no place to stand)
		var other := {}
		for l in lanes:
			if int(l["id"]) != set_for and (l["off"] as Vector3).length() < BRACE_OFF and float(l["tti"]) < 1.4 and _t - float(seen[int(l["id"])][0]) >= float(seen[int(l["id"])][1]):
				other = l
				break
		if other.is_empty() or set_for >= TUN_BRACE or _dz_dash_cd > 0.0:
			return
		brace_id = -1
		worst = other
	if worst.is_empty() or _hd_k >= 0 or _dz_dash > 0.0 or _dz_dash_cd > 0.0 or _thrust() <= 0.0 or propellant <= 1.0:
		return
	var ways := _dz_ways(lanes, worst)
	var pick: Vector3 = ways[1] if randf() < DZ_ERR * float(sk["react"]) else ways[0]  # (now and then the wrong read)
	_hd_tally("seen_destroyer")
	# (no time for the hard dash's crouch and its getting up to speed: the quick one's off at once. A pilot with the hands knows which:
	# 20 of about 50 bad hits by a Destroyer-class in the measure came as it was still winding up, 2026-12-27. --wing-round=off: either)
	var late: bool = not _round_off and float(sk["hd"]) >= ROUND_HD and float(worst["tti"]) < HD_LATE
	if not late and _hd_ready(true, true) and randf() < HardDash.ai_chance(float(sk["hd"]), 1.0) \
			and (_low_off or not low_sky() or _dash_clear(pick, HD_LOOK, _brace_foe(int(worst["id"]) if int(worst["id"]) >= 0 else TUN_BRACE + TunnelSwarm.BODY_ID - int(worst["id"])), HardDash.V[0])):
		_start_hd(pick, "destroyer")  # (a pilot who has it: the hard dash, well clear of the line and the next one's)
	else:
		_start_dash(pick)
	dz_dodges += 1
	if _dz_log:
		LogBatch.out("WINGDODGE t=%.1f %s dash from #%d (%.1f s out, %.0f m off its line, v %.0f)%s agl %.1f" % [_t, callsign, int(worst["id"]),
			float(worst["tti"]), (worst["off"] as Vector3).length(), float(worst["v"]), " MISREAD" if pick == ways[1] else "", agl])


## Combat quick-dashes (sk qd_combat, PILOT CLASS): in a fight with BETA within QD_R, now and then
## (an ace: all the time) it dashes out sideways and back from the nearest, and a chain carries on
## (alternating sides) while they're still close. Every think (0.3 s). Not while dashing or down.
func _qd_combat(swarm: Swarm) -> void:
	var qc := float(sk["qd_combat"])
	if brace_id >= 0 or qc <= 0.0 or not _fight or idle or not _dz_able() or _dz_dash > 0.0 or _dz_dash_cd > 0.0 or latched > 0 \
			or _thrust() <= 0.0 or propellant <= 10.0 or story_park or story_post != Vector3.INF:
		return
	var chain := _chain_n > 0 and _chain_n < int(sk["qd_chain"]) and _t - _last_dash_t < PilotMech.DASH_T + 0.5
	var c: Dictionary = swarm.nearest_active(pos, QD_R * (2.0 if chain else 1.0))
	if c.is_empty():
		return
	if not chain and randf() >= qc * 0.3:
		return
	var away := Vector3(pos.x - Swarm.bpos(c).x, 0, pos.z - Swarm.bpos(c).z)
	away = away.normalized() if away.length() > 0.5 else Vector3(sin(yaw), 0, cos(yaw))
	var side := Vector3(-away.z, 0, away.x)
	_qd_sgn = -_qd_sgn if chain else (1.0 if randf() < 0.5 else -1.0)
	var way := (side * _qd_sgn + away * 0.8).normalized()
	if not _dash_clear(way, DASH_LOOK):
		_qd_sgn = -_qd_sgn
		way = (side * _qd_sgn + away * 0.8).normalized()
		if not _dash_clear(way, DASH_LOOK):
			return  # (a body either way: it stays on its guns)
	_start_dash(way)
	qd_count += 1
	qd_n += 1
	if _dz_log:
		LogBatch.out("WINGQD t=%.1f %s %s quick-dash %d/%d from #%d (%.0f m, %s)" % [_t, callsign, pilot_class, _chain_n, int(sk["qd_chain"]), int(c["id"]),
			away.length(), String(Swarm.bkind_or(c, "?"))])


## Getting back up (PIN_RISE): main.gd's body contact leaves it be, as it does the player's.
## A tough story pilot's dash out from under the herd as it gets up counts as the rise too (it was
## getting up into them every few seconds, forever: a story pilot can't die, so the loop had no end).
func rising() -> bool:
	return dz_on and (_rise_t > 0.0 or (story_tough and _dz_rising > 0.0))


## The ways out of `main`'s line, best first: square off it to either side, or off it and a little
## along its heading (the closing speed drops, the gap opens). Each scored by how far it lands from
## the line of every charge in `lanes` (the stream's next one counts as much as this one), the side
## it already stands on a little better (no crossing in front of it). [best, second best].
func _dz_ways(lanes: Array, main: Dictionary) -> Array:
	var f: Vector3 = main["fwd"]
	var side := Vector3(-f.z, 0, f.x)
	var mine: float = (main["off"] as Vector3).dot(side)
	var reach := PilotMech.DASH_V * PilotMech.DASH_T + 10.0
	var mid := int(main["id"])
	if mid < 0:
		mid = TUN_BRACE + TunnelSwarm.BODY_ID - mid  # (a Hive's tunnels')
	var best := [Vector3.ZERO, -INF]
	var next := [Vector3.ZERO, -INF]
	for cand: Vector3 in [side, -side, (side + f * 0.6).normalized(), (-side + f * 0.6).normalized()]:
		var q := pos + cand * reach
		var clear := 200.0
		for l in lanes:
			var lf: Vector3 = l["fwd"]
			var d := Vector3(q.x - l["pos"].x, 0, q.z - l["pos"].z)
			var along := d.dot(lf)
			if along > -12.0:
				clear = minf(clear, (d - lf * along).length())
		var score := clear + (8.0 if cand.dot(side) * mine > 0.0 else 0.0)
		if not _dash_clear(cand, DASH_LOOK, _brace_foe(mid)):
			score -= 60.0  # (into another's body)
		if score > best[1]:
			next = best
			best = [cand, score]
		elif score > next[1]:
			next = [cand, score]
	return [best[0], next[0] if next[1] > -INF else best[0]]


## A quick dash out of a Grappler-class's slam or leap (MeleeAI._read), the clearest way across it: a brace is let go for it. False: it can't.
func _quick_out(from: Vector3) -> bool:
	if not _dz_able() or _hd_k >= 0 or _dz_dash > 0.0 or _dz_dash_cd > 0.0 or _thrust() <= 0.0 or propellant <= 4.0:
		return false
	var away := Vector3(pos.x - from.x, 0.0, pos.z - from.z)
	away = away.normalized() if away.length() > 0.5 else Basis(Vector3.UP, yaw).z
	var side := Vector3(-away.z, 0.0, away.x) * (1.0 if randf() < 0.5 else -1.0)
	var pick := Vector3.ZERO
	for d: Vector3 in [side + away * 0.6, away * 0.6 - side, away]:
		if _dash_clear(d.normalized(), DASH_LOOK):
			pick = d.normalized()
			break
	if pick == Vector3.ZERO:
		pick = (side + away * 0.6).normalized()
	brace_id = -1
	_start_dash(pick)
	if _dz_log:
		LogBatch.out("WINGOUT t=%.1f %s (%s) dashes out from under a Grappler-class" % [_t, callsign, pilot_class])
	return true


## May it pop up for a Laser-class now? (_vertical's own gate for the pop: jump mode, the cooldown done, not a slow jump,
## nothing on it, the charge on it short of POP_EXPOSE, no Destroyer-class line holding it up.)
func _pop_can() -> bool:
	if noe or _pop_cd > 0.0 or slow_jump or latched > 0 or (_destroyer_near and _expose_t > 0.0):
		return false
	return Game.lasers == null or _expose_t < POP_EXPOSE * Game.lasers.charge_need(_hold_by)


static func _half_heights() -> Dictionary:
	var out := {}
	for k in Swarm.KINDS:
		out[k] = float(Swarm.KINDS[k]["h"]) * 0.5
	return out


func peel_busy() -> bool:
	if int(latched) > 0:
		return true
	if _target.is_empty() or not bool(Swarm.balive_or(_target, false)):
		return false
	var big: bool = _target.has("fort") or _target.has("hl") or _target.has("rv") or _target.has("bb") or String(Swarm.bkind_or(_target, "")) in ["grappler", "destroyer", "laser"]
	return big and pos.distance_to(Swarm.bpos_or(_target, pos) as Vector3) < PEEL_BUSY_R


func _guard_peel() -> void:
	var eye := pos + Vector3(0, 8, 0)
	var best: Wingman = null
	var bd := RIFLE_R
	for w in Game.wing:
		if not (w is Wingman) or w == self or not w.alive or w.phase != "mech" or w.down_fatal or int(w.latched) <= 0:
			continue
		var at: Vector3 = w.pos + Vector3(0, 6, 0)
		var d := eye.distance_to(at)
		if d < bd and _sight(eye, at):
			bd = d
			best = w
	if best == null:
		return
	var aim: Vector3 = best.pos + Vector3(0, 6, 0)
	peel_shot(aim)
	if not peel_bears(aim):
		return  # (still turning onto them: the shot next time round)
	if Game.swarm.shake_off(best.slot, 1) > 0:
		Game.weapons.wingman_fire(eye, aim, 0.0, slot)
		guard_peels += 1


## May it pick a target this tick? (PICK_EMPTY_WAIT after an empty-handed pick; PICK_BUDGET a tick for the wing.)
func _pick_ok() -> bool:
	if _pick_old:
		return true
	if _pick_cd > 0.0 and (_target.is_empty() or not Swarm.balive(_target)):
		return false
	var f := Engine.get_physics_frames()
	if f != _pick_frame:
		_pick_frame = f
		_pick_n = 0
	if _pick_n >= PICK_BUDGET * (2 if Swarm.half_on else 1) and latched == 0:  # (--half-ai: the wing's ticks are every other one)
		return false  # (the wing's picks for this tick are spent: next tick)
	_pick_n += 1
	return true


func _ceil_ok() -> bool:
	if _think_old:
		return true
	var f := Engine.get_physics_frames()
	if f != _ceil_frame:
		_ceil_frame = f
		_ceil_n = 0
	if _ceil_n >= CEIL_BUDGET * (2 if Swarm.half_on else 1):
		return false
	_ceil_n += 1
	return true


## May it think this tick? (THINK_BUDGET a tick for the wing; one latched on thinks at once.)
func _think_ok() -> bool:
	if _think_old or latched > 0:
		return true
	var f := Engine.get_physics_frames()
	if f != _think_frame:
		_think_frame = f
		_think_n = 0
	if _think_n >= THINK_BUDGET * (2 if Swarm.half_on else 1):
		return false
	_think_n += 1
	return true


## Flown on rails (a story's puppet, the park, a scripted crash): no look for trees, and the trees it goes through only
## go over (main_combat._wing_strikes), as before.
func on_rails() -> bool:
	return puppet != null or story_park or _crash_t >= 0.0  # (as _move_limits: a puppet flies its own moves)


## THE TREES IN THE WAY (wingman_state.gd TREE_*), from the think: what's on its line, and what it does about it.
func _tree_think(hv: Vector3) -> void:
	_tree_y = -INF
	_tree_dir = Vector3.ZERO
	_tree_slow = false
	var s := hv.length()
	var pr = Game.props
	if pr == null or _tree_off or s < TREE_SAFE_V or agl > TREE_LOOK_AGL or haf or jump_lost or on_rails():
		return
	var d := hv / s
	var ahead := s * TREE_AHEAD_S + 15.0
	tree_looks += 1
	_tree_y = pr.lane_top(pos, d, ahead, TREE_HALF)
	if _tree_y == -INF:
		return
	tree_seen += 1
	var cap: float = _laser_cap(Terrain.height(pos.x, pos.z)) if Game.lasers != null else INF
	if _tree_y + Formation.HOP_MIN <= cap:
		return  # (over it: _vertical)
	tree_blocks += 1
	for a in TREE_LANES:
		var dd := d.rotated(Vector3.UP, float(a))
		if pr.lane_top(pos, dd, ahead, TREE_HALF) + Formation.HOP_MIN <= cap:
			_tree_dir = dd
			tree_lanes_n += 1
			return
	_tree_slow = true
	tree_slows += 1


## Rifles reloading, as pack_state bits (1 left, 2 right).
func reload_bits() -> int:
	return (1 if _reload[0] > 0.0 else 0) | (2 if _reload[1] > 0.0 else 0)


## The story's "all_up": a tough pilot that's down or pinned is up now, clingers thrown off (the
## pull-out: nobody's left lying there; a scripted death that needs it standing).
func story_raise() -> void:
	if not alive or phase != "mech" or not story_tough:
		return
	if downed:
		_tough_up()
	elif latched > 0:
		Game.swarm.shake_off(slot, latched)
	if pinned:
		_unpin()


## ORDER PACE: do f once `tk` is released and this pilot's stagger after it has gone by (at once with no
## ticket, or one already that far gone).
func order(tk: Dictionary, f: Callable) -> void:
	if tk.is_empty() or OrderPace.since(tk) >= order_stagger():
		f.call()
		return
	_orders.append([tk, f])


func _orders_tick() -> void:
	for i in range(_orders.size() - 1, -1, -1):
		var o: Array = _orders[i]
		if OrderPace.dead(o[0]):
			_orders.remove_at(i)
		elif OrderPace.since(o[0]) >= order_stagger():
			_orders.remove_at(i)
			OrderPace.took(o[0], callsign)
			(o[1] as Callable).call()


## A wingmate went down: it hits everyone.
func wingmate_lost() -> void:
	stress += 15.0


## The holed tank (fuel_real): vent, cough, flame out. Before the AI moves, so a cut is felt this frame.
func _fuel_tick(dt: float) -> void:
	if not fuel_real or flamed_out:
		return
	propellant = maxf(propellant - leak_rate * dt, 0.0)
	if fmod(_t, 2.0) < dt:
		LogBatch.out("FUEL %.1f %s %.1f%% venting %.2f%%/s, %s, agl %.1f, %.0f m/s" % [_t, callsign, propellant, leak_rate,
			"coughing (%d cuts)" % sputters if propellant < SPUTTER_AT else "units steady", agl, Vector2(vel.x, vel.z).length()])
	if propellant <= 0.0:
		flamed_out = true
		_sput_on = false
		noe = false
		haf = false
		model.units_dead = true
		Game.sfx.play("jet_retro", 0.0, 0.05, _ear_d(), 0.62)  # (the last cough: a choked bang, then nothing)
		LogBatch.out("FUEL %.1f %s FLAMED OUT at %.0f m agl, %.0f m/s (%d cut-outs on the way)" % [_t, callsign, agl, Vector2(vel.x, vel.z).length(), sputters])
		return
	if propellant >= SPUTTER_AT:
		return
	_sput_t -= dt
	if _sput_t > 0.0:
		return
	var k := 1.0 - propellant / SPUTTER_AT  # (0 first coughs, 1 nearly dry: the cuts longer, the lit spells shorter)
	_sput_on = not _sput_on
	if _sput_on:
		_sput_t = randf_range(1.4, 2.6) * (1.0 - 0.75 * k)
		Game.sfx.play("jet_burst", -4.0, 0.12, _ear_d(), 0.8)  # (relit: a ragged kick)
	else:
		_sput_t = randf_range(0.25, 0.45) + 0.6 * k
		sputters += 1
		Game.sfx.play("jet_retro", -8.0, 0.12, _ear_d(), 0.7)  # (a cough: the flame chokes)
	model.units_dead = not _sput_on


func _ear_d() -> float:
	return pos.distance_to(Game.player.pos) if Game.player != null else 0.0


## The clingers' weight on the AI's vertical speed (the player's rule, PilotMech.LOAD_G, with
## the units always on overdrive): the climb it can still make shrinks, and past what full boost
## holds it sinks at PilotMech.load_sink. Returns vy limited.
func _load_vy(vy: float) -> float:
	if latched <= 0:
		return vy
	var base := _thrust_base()
	var spare := PilotMech.lift_cap(latched, true, base) - PilotMech.G - PilotMech.LOAD_G * latched
	vy = minf(vy, 40.0 * clampf(spare / (PilotMech.JET_V - PilotMech.G), 0.0, 1.0))
	var sink := PilotMech.load_sink(latched, true, base)
	return minf(vy, -sink) if sink > 0.0 else vy


## Where the guns point relative to the hull: (pitch, yaw) radians, + yaw left (the model's arms).
## The aim as the model draws it: off the hull as drawn (a spin, a struggle's wallow).
func _aim_hull() -> Vector2:
	var l := hull_basis().inverse() * _aim
	return Vector2(asin(clampf(l.y, -1.0, 1.0)), atan2(-l.x, -l.z))


## `d` (world, unit) pulled inside the guns' reach off the hull (Weapons.arc_ok's limits): where the
## arms can actually point.
func _clamp_arc(d: Vector3) -> Vector3:
	var hb := hull_basis()
	var l := hb.inverse() * d
	var p := clampf(asin(clampf(l.y, -1.0, 1.0)), PilotMech.AIM_PITCH_LO, PilotMech.AIM_PITCH_HI)
	var y := clampf(atan2(-l.x, -l.z), -yaw_limit(), yaw_limit())
	return (hb * (Basis(Vector3.UP, y) * Basis(Vector3.RIGHT, p) * Vector3.FORWARD)).normalized()


## Jump mode: the hull turns onto _face at the player's rate (PilotMech.GROUND_TURN, easing in
## near it); a target far round (PIVOT_AT) gets the rotation burn, 180 degrees in PIVOT_T, as the
## player's Q+D.
func _turn_hull(dt: float) -> void:
	_pivot_cd -= dt
	var face := atan2(-_face.x, -_face.z)
	var laser_turn: bool = shield != null and not is_nan(shield.laser_face)
	if laser_turn:
		face = shield.laser_face  # (THE LASER TURN, ShieldAI: the raised Type-92 onto the Laser-class charging on it)
	var diff := angle_difference(yaw, face)
	if _pivot_t < 0.0 and absf(diff) > PIVOT_AT and _pivot_cd <= 0.0 and (not _target.is_empty() or laser_turn) and not jump_lost \
			and not _legless() and _spin_t < 0.0:
		_pivot_t = 0.0
		_pivot_dir = signf(diff)
		_pivot_cd = PIVOT_GAP + PilotMech.PIVOT_T
		pivots += 1
		# (the player's cost for it: no free AI-only manoeuvres, the Developer 2026-11-07)
		propellant = maxf(propellant - PilotMech.PIVOT_PROP * (Game.player.burn_scale if Game.player != null else 1.0), 0.0)
	if _pivot_t >= 0.0:
		_pivot_t += dt
		yaw = wrapf(yaw + _pivot_dir * PI / PilotMech.PIVOT_T * dt, -PI, PI)
		if _pivot_t >= PilotMech.PIVOT_T:
			_pivot_t = -1.0
		return
	var turn := PilotMech.GROUND_TURN * (0.55 if jump_lost else 1.0)
	yaw = rotate_toward(yaw, face, minf(turn, absf(diff) * 5.0) * dt)


func aim_rel() -> Vector2:
	var l := Basis(Vector3.UP, yaw).inverse() * _aim
	return Vector2(asin(clampf(l.y, -1.0, 1.0)), atan2(-l.x, -l.z))


func pack_state(t: float, leader) -> PackedFloat32Array:
	var am := aim_rel()
	return PackedFloat32Array([t, pos.x, pos.y, pos.z, vel.x, vel.y, vel.z, yaw, 0.0, model.stance, model.throttle,
		1.0 if alive else 0.0, 1.0 if noe else 0.0, agl, am.x, 1.0 if not noe and agl < 1.0 else 0.0,
		float(PilotMech.mask_of(parts) | (256 if downed else 0) | (512 if model.pintles_out else 0) | (1024 if model.crouch > 0.0 else 0) | (2048 if haf else 0) | (PilotMech.PINNED_BIT if pinned else 0)
			| (PilotMech.HD_BIT if _hd_k >= 0 and _hd_ph != HardDash.PHASE_RECOVER else 0)), float(["mech", "pod", "foot"].find(phase)), am.y, float(reload_bits()),
		float(PilotMech.pintle_bits_of(parts)), float(melee.code()) if melee != null else 0.0, melee.code_u() if melee != null else 0.0,
		float(MechModel.fall_code(model.fall_kind, model.fall_from) if downed or pinned else 0),
		# (docs/MP_AUDIT.md 2: an AI machine's Type-92 and its second sword as a guest sees them: the same slots as a pilot's
		# state, PilotMech.pack_state: the shield's state, the board's two (none), the second sword's code and progress)
		float(PilotMech.SHIELD_GONE if model.shield_gone else (PilotMech.SHIELD_BROKEN if model.shield_broken else (PilotMech.SHIELD_UP if model.shield_block else 0))), 0.0, 0.0,
		float(1 + 2 * maxi(SwordCqb.ACTS2.find(String(model.sword2_act)), 0) + 32 * (model.sword2_brace & 3) + 128 * (clampi(model.sword2_var, -4, 11) + 4)) if model.sword2_held else 0.0,  # (no count: SwordCqb.code2)
		model.sword2_u])


func _houses(dt: float) -> void:
	var pr = Game.props
	if pr == null or _houses_off or noe or agl > 2.0 or downed:
		return
	var hs := Vector2(vel.x, vel.z).length()
	if hs < 1.0 or panic != "" or _destroyer_near or latched > 0 or _fort_run != Vector3.ZERO or (melee != null and melee.engaged):
		return
	var push: Vector3 = pr.house_push(pos, HOUSE_R)
	if push == Vector3.ZERO:
		_house_clear += dt
		if _house_clear > 1.0:
			_house_t = 0.0
			_house_side = 0.0
		return
	_house_clear = 0.0
	_house_t += dt
	if _house_t > HOUSE_STUCK:
		return
	pos += push
	var n := push.normalized()
	var vn := vel.dot(n)
	if vn < 0.0:
		vel -= n * vn
	var along := Vector3(-n.z, 0.0, n.x)
	if _house_side == 0.0:
		var d := vel.dot(along)
		_house_side = signf(d) if absf(d) > 0.5 else (1.0 if slot % 2 == 0 else -1.0)
	pos += along * _house_side * hs * 0.8 * dt


func _speed_tear(dt: float) -> void:
	if latched <= 0 or not alive or phase != "mech" or downed or Game.swarm == null or not Game.swarm.authority:
		return
	_tear_t -= dt
	var kmh := vel.length() * 3.6
	if _tear_t > 0.0 or not (kmh > PilotMech.SPEED_TEAR_KMH or (not noe and agl < 0.5 and kmh > PilotMech.SPEED_TEAR_GROUND_KMH)):
		return
	_tear_t = PilotMech.SPEED_TEAR_EVERY
	if randf() < PilotMech.SPEED_TEAR_CHANCE:
		Game.swarm.shake_off(slot, 1)


## The hard props (buildings, a depot's tanks, walls and bunkers: Props.solids): pushed back out and
## sliding along them, never through. No damage (an AI pilot doesn't fly into a wall at speed; the
## push only stops it drifting through one).
func _solids() -> void:
	var pr = Game.props
	if pr == null or (pr.solids.is_empty() and (WingHazards.off or (BigCreature.all.is_empty() and FortClass.all.is_empty())) and Terrain.interior == null and not DriftCavern.on and pr.hive_spire == null):  # (the Hive's spire alone on a map: they flew through it, 2026-12-24)
		return
	if Terrain.interior != null:
		_solids_rock(pr)
		return
	var push: Vector3 = pr.collide(pos, 4.0, LaserNet.body_top(model.stance))
	if push.y < 0.0:
		pos.y += push.y  # (a roof over it: the drift's cavern; down under it, the climb gone)
		vel.y = minf(vel.y, 0.0)
		return
	if push.y > 0.0 and push.x == 0.0 and push.z == 0.0 and DriftCavern.on and DriftCavern.inside(pos):
		pos.y += push.y  # (the drift cavern's rough floor rising ahead: up onto it, not shoved back off it)
		vel.y = maxf(vel.y, 0.0)
		return
	if push == Vector3.ZERO or absf(push.y) > 0.0:
		return  # (over the top of something: _vertical's business)
	pos += push
	var n := push.normalized()
	var vn := vel.dot(n)
	if vn < 0.0:
		vel -= n * vn  # (the speed into it gone: it slides along)


## _solids in the Hive's tunnels: the rock's push is square to its face, so it leans up or down nearly everywhere. The rules above drop
## such a push or take only its height: they flew into the rock and fell to the level under it (2026-12-24). All of it here, as the
## player's (Main._props_collision). Into the rock all the same (a voxel map knows): back where it was last clear.
func _solids_rock(pr) -> void:
	var sp = Terrain.interior
	var top := LaserNet.body_top(model.stance)
	for _k in 2:
		var push: Vector3 = pr.collide(pos, 4.0, top)
		if push == Vector3.ZERO:
			break
		pos += push
		var n := push.normalized()
		var vn := vel.dot(n)
		if vn < 0.0:
			vel -= n * vn  # (the speed into it gone: it slides along)
	if sp.has_method("sdf"):
		if float(sp.sdf(pos + Vector3(0, 8, 0))) > 0.0:
			_tn_ok = pos
		elif _tn_ok.is_finite() and pos.distance_to(_tn_ok) < 12.0 + vel.length() * 0.3:  # (further: it was set down there)
			pos = _tn_ok
			vel = Vector3.ZERO
			_tn_t = 0.0  # (another look at the way)
			_tn_keep = 0
			tn_backs += 1
	var fl: float = sp.floor_at(pos)
	if pos.y < fl and fl - pos.y < 8.0:
		pos.y = fl
	agl = pos.y - fl


## Damage limits shared by tactical and free movement. Healthy legs
## never need the count of partially destroyed limbs.
func _leg_speed_limit(want: Vector3) -> Vector3:
	var left := float(parts["l_leg"])
	var right := float(parts["r_leg"])
	if left <= 0.0 and right <= 0.0:
		return want * 0.15
	if agl >= 2.5 or minf(left, right) > PilotMech.LEG_FLOOR + 0.01:
		return want
	var n := PilotMech.crippled_legs(parts)
	if n == 0:
		return want
	var one := n == 1 and left > 0.0 and right > 0.0
	return want.limit_length(PilotMech.RUN_SPEED * (PilotMech.CRIPPLE_ONE if one else PilotMech.CRIPPLE_BOTH))
