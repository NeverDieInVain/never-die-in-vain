extends "res://scripts/main_debrief.gd"
## Part of main.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 7 of 9: the rest of the sortie root: wingman creation, the demo mission, deaths and fx, heavy spawns, lobby return, input, views, livery, restore
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is main.gd, which extends the top layer.

func battle_cry() -> void:
	if swarm == null or player == null or swarm.nearest_active(player.pos, BATTLE_CRY_R).is_empty():
		return
	var id: String = ["me_melee", "me_melee2"][randi() % 2]
	if mission_t - float(_me_said.get("me_melee", -1.0e9)) < BATTLE_CRY_GAP:
		return
	_me_said["me_melee"] = mission_t
	radio.event(id, true, true)
	if shots_dir != "" or "--swordlog" in OS.get_cmdline_user_args():
		LogBatch.out("BATTLE CRY %s at %.2f" % [id, mission_t])
func _skel_setup() -> void:
	_skel_mi = MeshInstance3D.new()
	_skel_mi.mesh = ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.no_depth_test = true
	mat.vertex_color_use_as_albedo = true
	mat.render_priority = 100
	_skel_mi.material_override = mat
	_skel_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_skel_mi.top_level = true
	world_root.add_child(_skel_mi)  # (in the world's own viewport, with the machine)
	RenderingServer.frame_pre_draw.connect(_skel_draw)


func _skel_draw() -> void:
	if player_model == null or not is_instance_valid(player_model) or not player_model.visible:
		return
	var m := player_model
	var im := _skel_mi.mesh as ImmediateMesh
	im.clear_surfaces()
	var pts := []
	var bones := []
	var pelvis := m.hips.global_position
	var neck := m.torso.global_position + m.torso.global_basis * Vector3(0, 4.5, 0)
	pts.append_array([pelvis, neck, m.head.global_position])
	bones.append_array([[0, 1], [1, 2]])
	for i in 2:
		var hip := m.legs[i].global_position
		var knee := m.shins[i].global_position
		var ank := m.feet[i].global_position
		var fb := m.feet[i].global_basis
		var heel := ank + fb * Vector3(0, -m._ankle, 1.2)
		var toe := ank + fb * Vector3(0, -m._ankle, -2.6)
		var sh := m.arms[i].global_position
		var el := m.forearms[i].global_position
		var wr := el + m.forearms[i].global_basis * Vector3(0, -4.2, 0)
		var b := pts.size()
		pts.append_array([hip, knee, ank, heel, toe, sh, el, wr])
		bones.append_array([[0, b], [b, b + 1], [b + 1, b + 2], [b + 2, b + 3], [b + 3, b + 4], [b + 2, b + 4], [1, b + 5], [b + 5, b + 6], [b + 6, b + 7]])
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	for bn in bones:
		for k in 2:
			im.surface_set_color(Color.WHITE)
			im.surface_add_vertex(pts[bn[k]])
	for pt in pts:  # (a small red cross at each joint)
		for ax in [Vector3(0.35, 0, 0), Vector3(0, 0.35, 0), Vector3(0, 0, 0.35)]:
			im.surface_set_color(Color.RED)
			im.surface_add_vertex(pt - ax)
			im.surface_set_color(Color.RED)
			im.surface_add_vertex(pt + ax)
	im.surface_end()


## An AI wingman (host): in the world, on the wing, its radio calls and its death wired up.
func add_wingman(slot: int, callsign: String, off: Vector3, at: Vector3, col: Color, livery: Dictionary) -> Wingman:
	var wm := make_wingman(slot, callsign, off, at, col, livery)
	world_root.add_child(wm)
	Game.wing.append(wm)
	return wm


## A wingman built and wired up but not yet in the world or the wing (Story builds its
## reinforcements this way at the start and brings them in with add_wingman_built).
func make_wingman(slot: int, callsign: String, off: Vector3, at: Vector3, col: Color, livery: Dictionary) -> Wingman:
	var wm := Wingman.new()
	wm.slot = slot
	wm.radio_call.connect(func(id: String):
		var urgent := false
		for pre in ["onme", "down", "panic_", "lasered_", "impaled_", "sd_", "eject_", "bail_", "jam_", "eaten_", "crash_", "grappled_", "killed_", "breached_", "rescue_", "podgrab_"]:  # (rescue_: going in / calling it off, THE RESCUE)
			urgent = urgent or id.begins_with(pre)
		urgent = urgent or id.contains("_kp_")  # (THE KILL PRESSURE's calls: a sight line, a drag-down, a green pilot's mistake)
		radio.event(id, true, urgent)
		if Net.online() and Net.is_host():  # (the AI wing's own calls are the host's to make: every machine hears them, docs/MP_AUDIT.md 2)
			Net.send_sortie_ev("rad", {"id": id, "u": urgent}))
	wm.died.connect(func(s, why):
		Net.send_died(s, why)
		if _body_log:
			LogBatch.out("BODYLOG KIA %s (slot %d): %s at %.1f m agl, %.0f m/s" % [wm.callsign, s, why, wm.agl, wm.vel.length()])
		PilotGen.on_died(s, why)
		for other in Game.wing:
			if other is Wingman and other.slot != s:
				other.wingmate_lost()
		if not wm.hostile and (story == null or story.sortie):  # (a modular sortie flies the base's own wing: its grief as any sortie's)
			_wing_grief(wm, why)
			_me("me_wingdown", 120.0))
	wm.setup(callsign, off, at, col, livery)
	if Wingman._wing_log:  # (--wing-log: what each AI machine went out carrying, THE WING'S OWN LOADOUTS)
		LogBatch.out("WINGFIT slot %d %s: %s | shield arm %d, hand rounds %s, spare mags %s, pylon guns %s" % [slot, callsign, Livery.fit_text(livery), wm.shield_arm, wm.ammo["rifle"], wm.spare_mags, wm.pgun])
	return wm


## --wing-log, a test run's end (--quit): what each AI machine carries now and has left (the WINGFIT lines' other end: which
## guns fired, the shield's plates spent).
func _wing_fit_report() -> void:
	if not Wingman._wing_log:
		return
	for w in Game.wing:
		if w is Wingman and w.model != null:
			print("WINGFIT END slot %d %s%s: %s | hand rounds %s, spare mags %s, pylon rounds %s, plates %s, shots %d" % [w.slot, w.callsign, "" if w.alive else " (dead)", Livery.fit_text(w.model.livery),
				w.ammo["rifle"], w.spare_mags, w.ammo["cannon"], str(w.shield.plates) if w.shield != null and w.shield_arm >= 0 else "-", w.shots])


## A wingmate is dead (host, not a story: a story scripts its own grief): the nearest living AI
## wingmate screams their name on the radio. Zero wing in their own slots: their recorded name
## screams (react_breach_<me>_to_<them>, or a wordless sob for a mate their takes can't name: a
## generated pilot or a human); a generated pilot: their own grief by name (PilotRadio). `dead`: a
## Wingman, or a RemotePilot (a human in the wing). A breach has its own
## (BreachScene's reactions, round the bite). Returns the line's id ("" if nobody could).
func _wing_grief(dead, why: String) -> String:
	if why in ["BREACHED", "POD BREACHED"] or radio == null or training != null or TsfFight.is_hostile(dead):  # (an enemy's: nobody mourns them; POD BREACHED: the pod's drag-out, BreachScene's reactions too)
		return ""
	var dcs := String(dead.callsign)
	var near: Array = Game.wing.filter(func(w): return w is Wingman and w != dead and w.alive and w.phase == "mech" 		and not Net.is_human(int(w.slot)) and radio.speaker_ok(String(w.callsign)))
	near.sort_custom(func(a, b): return a.pos.distance_squared_to(dead.pos) < b.pos.distance_squared_to(dead.pos))
	for w in near:
		var cs := String(w.callsign)
		if PilotGen.covers(cs):
			if PilotRadio.say_dead(int(w.slot), int(dead.slot)):
				return "pg_n_react_dead_%s" % cs
			continue
		var id := "react_breach_%s_to_%s" % [cs, dcs]
		if PilotGen.covers(dcs) or Net.is_human(int(dead.slot)) or not radio.EVENTS.has(id):
			id = "react_breach_%s_sob" % cs  # (her takes name only Zero wing)
		if radio.EVENTS.has(id):
			radio.event(id, true)
			return id
	return ""


## A wingman from make_wingman that has been waiting in the world, hidden and still: shown at
## `at`, and on the wing from now on (radar, roster, the swarm's targets).
func add_wingman_built(wm: Wingman, at: Vector3) -> void:
	wm.pos = at
	wm.position = at
	wm.visible = true
	wm.process_mode = Node.PROCESS_MODE_INHERIT
	wm.reset_physics_interpolation()
	Game.wing.append(wm)


func _mission(dt: float) -> void:
	if not player.alive or player.phase != "mech" or player.downed:
		hud.intercept = -1.0
		return
	var near: Array = swarm.nearest(player.pos)
	var dist: float = near[0]
	var speed := maxf(Vector2(player.vel.x, player.vel.z).length(), 1.0)
	if not _contact and dist < 8500.0:
		_contact = true
		radio.event("contact", false, true)
	if _contact and dist > 0.0 and _through_t < 0.0 and not bombing.active:
		hud.intercept = dist / speed
	else:
		hud.intercept = -1.0
	if dist < 2500.0:
		if not radio.event_said("close"):
			radio.event("close")
			_me("me_close", 9999.0)
	var hv := Vector3(player.vel.x, 0, player.vel.z)
	_dline_t -= dt
	if _dline_t <= 0.0:
		_dline_t = 0.5
		if hv.length() > 1.0 and swarm.destroyer_ahead(player.pos, hv.normalized(), 1400.0) < INF:
			radio.event("destroyers", false, true)
	# (the formation's ellipse isn't its BETA: a marching herd's is kilometres across, and "WE'RE IN THEM!" went out
	# with nothing near: the Developer 2026-10-26. In them = INSIDE_N+ BETA round the machine; out again once fewer
	# than OUTSIDE_N are within OUTSIDE_R, so one straggler doesn't flick it to "we're through" and back)
	_inside_t -= dt
	var inside := _was_inside
	if dist >= 0.0:
		inside = false
	elif _inside_t <= 0.0:
		_inside_t = 0.25  # (counted four times a second, not every tick)
		inside = int(swarm.near_all(player.pos, OUTSIDE_R if _was_inside else INSIDE_R)[0]) >= (OUTSIDE_N if _was_inside else INSIDE_N)
	if inside:
		radio.event("inside", false, true)
		cockpit.trauma = maxf(cockpit.trauma, 0.12)
	if _was_inside and not inside and _through_t < 0.0:
		_through_t = 0.0
		radio.event("through")
		radio.event("soundoff3")
		radio.event("soundoff4")
	_was_inside = inside
	# The ceiling calls wait out a short beat over the line (a brush of it isn't barked at at once), then
	# cut in over anything, CP included (Radio.EMERGENCY; the HUD shows it at once: the Developer 2026-10-16).
	_ceil_call_t = _ceil_call_t + dt if lasers.level >= 1 else 0.0
	if _ceil_call_t < CEIL_CALL_DELAY:
		pass
	elif lasers.level == 1 and lasers.in_sight:
		radio.event("in_sight", false, true)
	elif lasers.level == 1:
		radio.event("exposure", false, true)
	elif lasers.level == 2:
		radio.event("warning", false, true)
	if player.scraping > 0.8 and player.noe:
		radio.event("scrape")
	if absf(player.pos.z - Game.bridge_z) < 1500.0:
		radio.event("bridge")
	if operation != null:
		return  # the operation calls its own nests and sets the waypoint
	var herd: Dictionary = swarm.blobs[swarm.blobs.size() - 1]
	var hp: Vector3 = herd["pos"]
	if Vector2(player.pos.x - hp.x, player.pos.z - hp.z).length() < float(herd["rx"]) + 3000.0:
		if radio.event_said("main_herd"):
			radio.event("me_through")
		radio.event("main_herd", false, true)
	if swarm.lasers_alive() > 0:
		hud.waypoint = _laser_centre()


func _on_died(cause: String) -> void:
	LogBatch.out("PLAYER DIED %.1f: %s (beat %s) at (%.0f, %.0f) %.0f m agl, %.0f m/s" % [mission_t, cause, String(story.beat.get("id", "-")) if story != null else "-",
		player.pos.x, player.pos.z, player.agl, player.vel.length()])  # (tests: tools/sortie/combos.py --survive)
	last_resort.on_died()
	if AudioLog.on:
		get_tree().create_timer(5.0).timeout.connect(func(): AudioLog.dump(get_tree(), "5 s after death (%s)" % cause))
	if training != null:
		training.on_died(cause)  # a simulator: the step restarts, nothing is recorded
		return
	Net.send_died(Net.my_slot, cause)
	if cause == Misconduct.CAUSE:
		# Relieved of command (scripts/misconduct.gd): no grief, no SIGNAL LOST: the machine stands
		# powered down, the MPs on their way. Alone: the mission's over (the debrief, RELIEVED OF
		# COMMAND); in co-op the others fight on (the after-action when the last of them is gone).
		if chase:
			_toggle_chase()
		if Net.is_host() and not other_humans_alive():
			if story == null:
				_results_t = 4.0
		return
	# The mission chatter stops. One wingmate screams for you; a while later CP calls it.
	radio.mourn()
	var mates: Array = []
	for w in Game.wing:
		if w.alive and not Net.is_human(w.slot):
			mates.append(w.callsign)
	mates = mates.filter(func(cs): return radio.EVENTS.has("grief_%sa" % cs) or radio.EVENTS.has("grief_%sb" % cs))
	if not mates.is_empty():
		var who: String = mates.pick_random()
		var ab: String = ["a", "b"].pick_random()
		if not radio.EVENTS.has("grief_%s%s" % [who, ab]):
			ab = "a" if ab == "b" else "b"
		var grief := "grief_%s%s" % [who, ab]
		if (HatchCam.inst != null and HatchCam.inst.swallowing()) or CockpitDeath.blacked():
			# Swallowed / crushed / gone up: the black and the silence first (HatchCam, CockpitDeath), then the wing.
			get_tree().create_timer(maxf(HatchCam.BLACK_T, CockpitDeath.BLACK_T) + 0.3, false).timeout.connect(func() -> void:
				BreachScene.blog("grief call %s queued (after the black)" % grief)
				radio.event(grief, true, true))
		else:
			radio.event(grief, true, true)
	_signal_lost_t = 5.0
	if chase:
		_toggle_chase()
	if Net.is_host() and not other_humans_alive() and not _sortie_over():
		AfterAction.trigger(self)  # (a sortie: the rest of it resolved, scripts/after_action.gd)


## (host) A human pilot died or left: was it the last? Then the after-action.
func _aa_check() -> void:
	if Net.is_host() and player != null and not player.alive and not other_humans_alive() and after_action == null and not _sortie_over():
		AfterAction.trigger(self)


## (host) A guest's machine went up at `at`: is that where it is? (Left standing when its pilot's out: the model stays there.)
func _blast_near(at: Vector3, slot: int) -> bool:
	var rp = remotes.get(slot)
	if not is_instance_valid(rp):
		return false
	var reach: float = Net.Guard.BLAST_REACH
	var ok: bool = at.distance_to(rp.pos) < reach
	if not ok and is_instance_valid(rp.model) and rp.get_parent() is Node3D:
		ok = at.distance_to((rp.get_parent() as Node3D).to_local(rp.model.global_position)) < reach
	if not ok:
		LogBatch.out("NET refused a blast from slot %d, %.0f m from its machine" % [slot, at.distance_to(rp.pos)])
	return ok


## Another machine's one-off event (see Net.send_fx).
func _on_fx(kind: String, a: Vector3, b: Vector3) -> void:
	if kind == "blast":
		if not Net.is_host() or _blast_near(a, int(b.y)):
			last_resort.blast(a, b.x, int(b.y), b.z, false)
	elif kind == "boom":
		Game.bombing.explosion(a, b.x)
	elif kind == "wear":  # (another machine's damage wear: Main._wear_in)
		call("_wear_in", a, b)  # (main_net.gd's, a layer up)
	elif kind == "splt":  # (another machine's reactive plate went off: ShieldBlock.on_fx)
		ShieldBlock.on_fx(a, b)
	elif kind == "scov":  # (my raised shield took a laser meant for a wingmate, on their machine: ShieldBlock.cover_laser)
		if int(a.x + 0.5) == Net.my_slot and get("shield") != null and shield != null:
			shield.laser_block(b, false)
	elif kind == "beam":
		lasers.beam(a, b)
	elif kind == "lk":
		LaserKill.on_fx(self, a, b)  # (NET_PROTOCOL 78: a TSF lased, its hole burned through and its outcome: flames or a breakup)
	elif kind == "refract":
		lasers.refract_fx(a, b)  # (a beam into another pilot's chaff: refracted at b, the cloud's edge)
	elif kind == "part":
		Game.bombing.explosion(a, 0.12, false)
	elif kind == "breach":
		BreachScene.on_fx(a, b)
	elif kind == "gride" or kind == "gridj":
		GroundRide.on_fx(self, kind, a)
	elif kind == "scar" or kind == "scag":
		SupportCarry.on_fx(self, kind, a, b)  # (THE SUPPORT CARRY in co-op; an older client knows neither and draws it from the states)
	elif kind == "dstr":
		Distress.on_fx(a)  # (THE DISTRESS BEACONS, NET_PROTOCOL 123: a pilot's own switch)
	elif kind == "podc" or kind == "podg":
		PodCarry.on_fx(kind, a, b)  # (THE POD CARRY in co-op, NET_PROTOCOL 92)
	elif kind == "rack":
		# (THE PYLON HOLSTER, NET_PROTOCOL 94: another pilot's rifle up onto a pylon (b.x 1) or a pylon's gun into an empty hand (0):
		# a = (their slot, the hand, the pylon); their machine here makes the same move, MechModel.rack_hand)
		var rs := int(a.x)
		var rh := int(a.y)
		var rp := int(a.z)
		if remotes.has(rs) and remotes[rs].model != null and rh >= 0 and rh <= 1 and rp >= 0 and rp <= 1:
			(remotes[rs].model as MechModel).rack_hand(rh, rp, b.x > 0.5, (remotes[rs].model as MechModel).visible)
	elif kind == "drop":
		# (NET_PROTOCOL 114: another pilot's hand let go of what it held: a = (their slot, the hand))
		var ds := int(a.x)
		if remotes.has(ds) and remotes[ds].model != null and int(a.y) in [0, 1]:
			MechV3.let_go(remotes[ds].model, int(a.y))
	elif kind == "hands":
		# (NET_PROTOCOL 114, the rack panel: another pilot's hands changed about: a = (their slot, the left's, the right's: SwordCqb.HAND_CODES))
		var hs := int(a.x)
		var hn := SwordCqb.HAND_CODES.size()
		if remotes.has(hs) and remotes[hs].model != null and int(a.y) >= 0 and int(a.y) < hn and int(a.z) >= 0 and int(a.z) < hn:
			MechV3.set_hands(remotes[hs].model, [SwordCqb.HAND_CODES[int(a.y)], SwordCqb.HAND_CODES[int(a.z)]])
	elif kind == "pylon":
		# (NET_PROTOCOL 114, the rack panel: a rifle off (0) or onto (1) another pilot's pylon: a = (their slot, the pylon, on), b.x 1 it falls)
		var ps := int(a.x)
		if remotes.has(ps) and remotes[ps].model != null and int(a.y) in [0, 1]:
			MechV3.pylon_rifle(remotes[ps].model, int(a.y), a.z > 0.5, b.x > 0.5)
	elif kind == "wpn":
		WeaponsOrder.from_net(a)
	elif kind == "lord":
		LeadOrders.from_net(a, b)  # (the flight lead's order, for the HUD: the host's word)
	elif kind == "spw":  # (a lost guest is watching this slot: a = (its slot, the watched one); _snap_at, main_net.gd's, a layer up)
		if Net.is_host():
			call("_guest_watching", int(a.x), int(a.y))
	elif kind == "sdab":
		_net_sd_abort(int(b.x), b.y > 0.5)
	elif kind == LastResort.NET_EJDOOR:
		# (EJECTION v2, NET_PROTOCOL 69: another pilot's eject door blew; the block follows by its pod state, or jams)
		if remotes.has(int(b.x)) and remotes[int(b.x)].model != null:
			remotes[int(b.x)].model.blow_back_panel(world_root)
	elif kind == "flt":
		FleetDamage.on_fx(a, b)  # (the fleet under fire: a ship lased, crippled, sinking: scripts/fleet_damage.gd)
	elif kind == "hl" or kind == "hlhit":
		HeavyLaser.on_fx(kind, a, b)  # (the Heavy Laser-class's state / a client's hit on it)
	elif kind == "ft" or kind == "fthit" or kind == "ftk" or kind == "fth":
		FortClass.on_fx(kind, a, b)  # (the Fort-class's state / a client's hit on it / its blow on this machine's pilot)
	elif kind == "hv":
		HiveTunnels.on_fx(a, b)  # (the Hive's tunnels: its defences, the Superior's tails, its gates)


## A mission's Heavy Laser-class ("heavy_lasers": [{"at": "<terrain point>"} | {"x", "z"}, "yaw" (deg; default: facing
## the start)]), in the mission's order on every machine (HeavyLaser.idx: the Net fx's index).
func _spawn_heavy_lasers() -> void:
	var hs: Dictionary = mission_data.get("heavy_ship", {}) if mission_data.get("heavy_ship") is Dictionary else {}
	HeavyLaser.cool_ship = float(hs["cool"]) * (HeavyLaser.COOL_SHIP / HeavyLaser.COOL_SHIP_GAME) if hs.has("cool") else HeavyLaser.COOL_SHIP
	HeavyLaser.ship_hits = maxi(int(hs.get("hits", 1)), 1)
	HeavyLaser.ships_first = bool(hs.get("first", false))
	for d in mission_data.get("heavy_lasers", []):
		if float(d.get("first", 0.0)) > 9000.0:
			_hl_held.append(d)  # (held for the story's "heavy_go": not in the world till then: THE SEAWALL, "why is a HL on the cliff here")
			continue
		_spawn_heavy(d)
	# ("heavy_ship": the mission's Heavy Laser-class fire on ships, which OPERATION: BEACHHEAD's come up mid-mission on "heavy_raise": the Developer's 383 ms hitch at T+7:51, 2026-11-09)
	if (not _hl_held.is_empty() or mission_data.has("heavy_ship")) and not "--nohlwarm" in OS.get_cmdline_user_args():
		HeavyLaser.prewarm()  # (what the first one held back would otherwise read off the disk on "heavy_go"'s frame)
	_spawn_forts()


## The story's "heavy_go": those held back come up now.
func spawn_held_heavy() -> void:
	var held := _hl_held
	_hl_held = []
	for d in held:
		_spawn_heavy(d)


func _spawn_heavy(d: Dictionary) -> void:
	if true:
		var at := Vector3.ZERO
		if d.get("at") is String:
			var pt := Terrain.point(String(d["at"]))
			at = Vector3(float(pt.get("x", 0.0)), 0.0, float(pt.get("z", 0.0)))
		else:
			at = Vector3(float(d.get("x", 0.0)), 0.0, float(d.get("z", 0.0)))
		at = _strain_dry(at)
		var to := player.pos - at if player != null else Vector3.FORWARD
		var y := deg_to_rad(float(d["yaw"])) if d.has("yaw") else atan2(-to.x, -to.z)
		var hl := XinbaMake.heavy_laser(self, at, y)
		if d.has("first"):
			hl.cool = float(d["first"])  # (a sortie's: not before then, the flight's way in)
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--hl-first="):
				hl.cool = float(a.substr(11))  # (tests: its first charge sooner)
		if d.has("op"):
			hl.set_meta("op", String(d["op"]))  # (an operation's that comes again: OpStrains finds it by this)
		if d.has("own"):
			hl.set_meta("own", String(d["own"]))  # (a mission maker's: OpStrains.of_ref)
		world_root.add_child(hl)


## A mission's Reavers ("reavers": [{"x", "z", "yaw"}]; --reaver=m[,slot,attack], tests: one that far ahead of you, only after that slot, only that attack). The host's; a guest's come
## with its first word (Reaver.on_net).
func _spawn_reavers() -> void:
	if Reaver.held_back() or (Net.online() and not Net.is_host()) or (not mission_data.has("reavers") and not Array(OS.get_cmdline_user_args()).any(func(x): return String(x).begins_with("--reaver="))):
		return
	while player == null or mission_t <= 0.5:  # (made before the pilot is: it comes in once the sortie's under way)
		await get_tree().process_frame
	var list: Array = (mission_data.get("reavers", []) as Array).duplicate()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--reaver="):
			var f := player.pos + player.flat_forward() * float(a.substr(9).get_slice(",", 0))
			list.append({"x": f.x, "z": f.z, "prey": int(a.get_slice(",", 1)) if a.contains(",") else -1, "attack": a.get_slice(",", 2) if a.get_slice_count(",") > 2 else ""})
	for d in list:
		var at := _strain_dry(Vector3(float(d.get("x", 0.0)), 0.0, float(d.get("z", 0.0))))
		at.y = Terrain.height(at.x, at.z)
		var to := player.pos - at
		var r := Reaver.new(self, at, deg_to_rad(float(d["yaw"])) if d.has("yaw") else atan2(-to.x, -to.z))
		r.only_prey = int(d.get("prey", -1))
		r.only = String(d.get("attack", ""))
		world_root.add_child(r)


## A mission's Fort-class ("forts": [{"x", "z", "wake_r" (m: asleep till a pilot's this close; 0 awake), "yaw"}]: a sortie's
## STRAINS roll, data/sorties/strains.json), on every machine: each its place in the list as its net_id (FortClass.all).
func _spawn_forts() -> void:
	_spawn_reavers()
	BetaBig.from_args(self)
	if mission_data.has("big_beta"):
		BetaBig.spawn_all(self, mission_data["big_beta"] if mission_data["big_beta"] is Array else [])
	var fi := -1
	for d in mission_data.get("forts", []):
		fi += 1
		var beach := Vector3.INF
		if d.get("goal") is Array and float(d.get("surf", 0.0)) > 0.0:
			beach = Vector3(float(d["goal"][0]), 0.0, float(d["goal"][1]))  # (out of the sea at its goal: the beach on that side, not the shore by the flight's start)
		var at := _strain_dry(Vector3(float(d.get("x", 0.0)), 0.0, float(d.get("z", 0.0))), beach)
		at.y = Terrain.height(at.x, at.z)  # (on the ground from the start: asleep it never walks, so never snapped down; OPERATION: BEACHHEAD's far ones stood 95 m under the Hive's plain)
		var to := player.pos - at if player != null else Vector3.FORWARD
		var y := deg_to_rad(float(d["yaw"])) if d.has("yaw") else atan2(-to.x, -to.z)
		var f := XinbaMake.fort(self, at, y)
		f.net_id = fi
		f.wake_r = float(d.get("wake_r", 0.0))
		f.awake = f.wake_r <= 0.0
		if d.has("op"):
			f.set_meta("op", String(d["op"]))  # (an operation's that comes again: OpStrains finds it by this)
		if d.has("own"):
			f.set_meta("own", String(d["own"]))  # (a mission maker's: OpStrains.of_ref)
		if d.get("goal") is Array:  # (THE MARCH: REFUGEE (NEW)'s, marching on the story's "fort_go")
			f.goal = Vector3(float(d["goal"][0]), 0.0, float(d["goal"][1]))
			f.hunt_r = float(d.get("hunt_r", 450.0))
			f.surf = float(d.get("surf", 0.0))
			if f.surf > 0.0:
				f.submerge()  # (THE SEAWALL: under the sea until it's sent)
		world_root.add_child(f)


## Heavy Laser-class brought up mid-mission (the story's "heavy_raise", scripts/story_sortie.gd): [{"x", "z", "first" (s to
## its first charge), "fort": [x, z] (its Fort-class guard, awake) or none}], every machine in list order: the Net ids
## follow on from the mission's own (HeavyLaser.idx; each Fort-class's net_id after the highest so far). The raised list.
func spawn_heavy_late(list: Array) -> Array:
	var out: Array = []
	var fid := -1
	for f in FortClass.all:
		if is_instance_valid(f):
			fid = maxi(fid, f.net_id)
	for d in list:
		var at := _strain_dry(Vector3(float(d.get("x", 0.0)), 0.0, float(d.get("z", 0.0))))
		var to := player.pos - at if player != null else Vector3.FORWARD
		var hl := XinbaMake.heavy_laser(self, at, deg_to_rad(float(d["yaw"])) if d.has("yaw") else atan2(-to.x, -to.z))
		hl.cool = float(d.get("first", 2.0))
		hl.wall_first = bool(d.get("wall", false))
		if d.has("op"):
			hl.set_meta("op", String(d["op"]))
		if d.has("own"):
			hl.set_meta("own", String(d["own"]))
		world_root.add_child(hl)
		if float(d.get("rise", 0.0)) > 0.0:
			hl.rise(float(d["rise"]))
		out.append(hl)
		if d.get("fort") is Array:
			var fa := _strain_dry(Vector3(float(d["fort"][0]), 0.0, float(d["fort"][1])))
			fa.y = Terrain.height(fa.x, fa.z)
			var ft := player.pos - fa if player != null else Vector3.FORWARD
			var fc := XinbaMake.fort(self, fa, atan2(-ft.x, -ft.z))
			fid += 1
			fc.net_id = fid
			fc.wake_r = float(d.get("fort_wake", 1200.0))
			fc.awake = fc.wake_r <= 0.0
			world_root.add_child(fc)
	return out


## An operation's Fort-class up mid-mission (scripts/op_strains.gd: one that comes again, or arrives on an event), every
## machine on the host's word, with the host's net_id (past every one so far: the same on every machine whatever's been freed).
## d: as a "forts" entry ({"x", "z", "wake_r", "yaw", "op"}).
func spawn_fort_late(d: Dictionary, net_id: int) -> FortClass:
	var at := _strain_dry(Vector3(float(d.get("x", 0.0)), 0.0, float(d.get("z", 0.0))))
	at.y = Terrain.height(at.x, at.z)
	var to := player.pos - at if player != null else Vector3.FORWARD
	var f := XinbaMake.fort(self, at, deg_to_rad(float(d["yaw"])) if d.has("yaw") else atan2(-to.x, -to.z))
	f.net_id = net_id
	f.wake_r = float(d.get("wake_r", 0.0))
	f.awake = f.wake_r <= 0.0
	if d.has("op"):
		f.set_meta("op", String(d["op"]))
	if d.has("own"):
		f.set_meta("own", String(d["own"]))
	world_root.add_child(f)
	return f


## A strain's place on dry ground (the compile can't see the water: the lounge compiles before the map is loaded):
## walked back toward the flight's start 40 m at a time until it's out of the sea. "to": toward there instead (THE SEAWALL's
## Fort-class: its start is the hangar across the bay, and up to six of the 26 were put down at the foot of its mountain; a player on 0.7.11).
func _strain_dry(at: Vector3, to := Vector3.INF) -> Vector3:
	# (toward the story's start: the same on every machine, not this machine's own spawn)
	var sp = mission_data.get("story", {}).get("points", {}).get("start", null)
	var home := Vector3(float(sp[0]), 0.0, float(sp[1])) if sp is Array and (sp as Array).size() >= 2 else Vector3.ZERO
	if to != Vector3.INF:
		home = to
	for k in 200:
		if Terrain.water_depth(at.x, at.z) < 0.3:
			break
		var d := Vector3(home.x - at.x, 0, home.z - at.z)
		if d.length() < 40.0:
			break
		at += d.normalized() * 40.0
	return at


## Another machine's self-destruct stood down (Net fx "sdab": b.x = the slot, b.y = 1 for the host's
## AI wingman, 0 for a human's own G): a toast, and on a client the AI's own "they're off" call (the
## host's Wingman said it there; here it's a puppet). (An older build ignores the fx kind.)
func _net_sd_abort(slot: int, ai: bool) -> void:
	if slot == Net.my_slot or hud == null:
		return
	var cs: String = remotes[slot].callsign if remotes.has(slot) else "%02d" % slot
	var who := "KURENAI" if cs == "KU" else "%s-%d" % [radio._wing_id if radio else "ZERO", slot]
	hud.toast("%s SELF-DESTRUCT ABORTED" % who, 2.5)
	if ai and not Net.is_host() and radio != null:
		radio.event("sd_abort_%s" % cs, true, true)


## G (the "embark" key): while your own self-destruct counts, the abort (LastResort.abort_sd: it
## takes priority, G never disembarks then); by a landed pod, held, the pickup (PodPickup); otherwise out of the TSF / back in (Embark.press).
func g_key() -> void:
	if last_resort.scooter_key():
		return
	if CityTraffic.key(self):
		return  # (THE CITY'S TRAFFIC: on foot, into a car beside you / out of the one you're driving)
	if last_resort.sd_running() and player.phase == "mech":
		last_resort.abort_sd()
	elif PodPickup.press(self):
		return  # (THE POD PICKUP: by a landed pod, I held picks it up; a tap is still I's own: scripts/pod_pickup.gd)
	else:
		embark.press()


## A dead CLIENT in a co-op sortie may go back to the lobby (and enlist a new pilot) while the others fly
## on; the host can't (its game runs the sortie). Not once the debrief is up (then R / the host's RTB).
func can_return_to_lobby() -> bool:
	return Net.online() and Net.role == "client" and player != null and not player.alive and hud.results.is_empty() and training == null


## Backspace (dead client) or the Esc menu: the RETURN TO LOBBY confirm.
func ask_return_to_lobby() -> void:
	if not can_return_to_lobby():
		return
	pause_menu.open()
	pause_menu.ask_return_to_lobby()


## Backspace (the host): the after-action or the wind-down home, straight to the debrief. Its own key:
## R reloads while you still fly, and on the way home you still do (0.6.3 playtest).
func _skip_to_debrief() -> bool:
	if story != null and story.recovery != null and not story.recovery.on_deck() and player.alive and hud.results.is_empty():
		story.recovery.skip()  # (THE DECK LANDING: straight down into the hangar; the wind-down with it, the host's)
		if Net.is_host() and story.ss != null and story.ss.winding_down():
			story.ss.skip_winddown()
		return true
	if after_action != null and after_action.active:
		if Net.is_host():
			after_action.skip()
			return true
	elif Net.is_host() and story != null and story.ss != null and story.ss.winding_down() and hud.results.is_empty():  # (the host's call: a client's did nothing)
		story.ss.skip_winddown()
		return true
	return false


## The window losing focus (the Developer 2026-10-15: boost came back on by itself after an overheat):
## holding right Shift for 8 s sets off Windows' Filter Keys prompt, which takes the keyboard, and the
## game never hears Shift let go. Anything the game lost focus over is let go here, every action.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		for a in InputMap.get_actions():
			if Input.is_action_pressed(a):
				Input.action_release(a)


## Jump mode's terrain assist (X, or C held through it): say so under the heading tape.
func _on_assist_event(what: String) -> void:
	if hud:
		hud.toast({"on": "TERRAIN ASSIST ON   [%s]" % KeyBinds.short("assist"), "off": "TERRAIN ASSIST OFF   [%s]" % KeyBinds.short("assist"), "landing": "TERRAIN ASSIST OFF  -  LANDING"}.get(what, ""), 1.6)
	if sys_voice and what in ["on", "off"]:  # (a landing is an "off" first: said once)
		sys_voice.say("sys_assist_" + what, 1.0)  # "chikei tsuijuu, kidou / kaijo" (地形追従、起動 / 解除)
	if shots_dir != "":
		LogBatch.out("ASSIST %s at %.2f s (agl %.1f)" % [what, mission_t, player.agl])


## The jump units cut (C C) and relit burning down (C again: PilotMech.retro_relight): the toast, and the left
## hand on the pod's UNITS switch (off; on, the heavy throw).
func _on_units_event(what: String) -> void:
	if hud:
		hud.toast(("UNITS CUT  -  FREEFALL   [%s] RETRO-BURN" if what == "cut" else "RETRO-BURN  -  UNITS RELIT   [%s held] DOWN") % KeyBinds.short("descend"), 1.6)
	if cockpit:
		cockpit.gesture("units")


## Switch the view between the cockpit and the pilot's own eyes (ejected pod / on foot).
func set_outside(on: bool) -> void:
	if on == _outside:
		return
	_outside = on
	EnvFx.set_outside(env, on)
	if on:
		_chase_off()
	_apply_view()


## Embark's exterior shots (boarding, getting out) on / off.
func set_cinema(on: bool) -> void:
	cinema = on
	if on:
		_chase_off()
	_apply_view()


## Back to the cockpit view under an exterior shot or on foot: getting back in boots up in the seat, F3 / F4 after
## (the Developer 2026-11-17; _toggle_chase refuses while _outside / cinema, so a chase view used to survive the trip)
func _chase_off() -> void:
	chase = false
	_chase_front = false
	_chase_side = false
	_chase_high = false


## N: the sensor feed off (the operating screen, flying on instruments) or back on.
func _open_terminal() -> void:
	if terminal == null or terminal.is_open or not player.alive:
		return
	terminal.open()
	if cockpit != null and cockpit.lore:
		return  # (the LORE cockpit has no keyboard: the OS is the screen alone, the head stays where it is. The Developer 2026-12-22)
	if cockpit != null:
		cockpit.typing = true
	if cockpit != null and cockpit.dress != null:
		cockpit.dress.keyboard(true)


## The mission-start intro (standing on the ground at the start): "board" (the mission's
## "embark": true: the lift ride up, boarding, the boot) or "boot" ("embark": "boot": a field start,
## the start-up only), "" none. --embark / --noembark force it on / off (--embark=boot|board picks
## which); autopilot tests skip it unless asked.
func _want_intro() -> String:
	var args := OS.get_cmdline_user_args()
	var want = mission_data.get("embark", false)
	var kind := "boot" if (want is String and String(want) == "boot") else "board"
	if "--noembark" in args:
		return ""
	if "--embark" in args:
		return kind
	for a in args:
		if a.begins_with("--embark="):
			return "boot" if a.substr(9) == "boot" else "board"
	if auto_name != "":
		return ""
	if want is String:
		return kind if String(want) in ["boot", "board"] else ""
	return kind if bool(want) else ""


## My TSF's livery (the hangar terminal's paint job; --livery=<preset name> overrides it in tests,
## --rifle=type18 the rifle).
func my_livery() -> Dictionary:
	var liv := Pilots.sortie_livery()  # (no pilot: the last pilot's kept fit, else the defaults; NDIV-3P)
	if Pilots.persona.has("tsf"):
		liv = Livery.normalize(Pilots.persona["tsf"])  # (a story's premade pilot flies their flight's paint)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--livery="):
			liv = Livery.preset(a.substr(9))
		elif a == "--shield":  # (tests: the Type-92 fitted on the left arm)
			liv["shield"] = true
		elif a.begins_with("--shield-side="):  # (tests: --shield-side=left|right: which hand has the Type-92)
			liv["shield_side"] = a.substr(14)
		elif a.begins_with("--shieldkind="):  # (tests: which shield, Equipment "shields": --shieldkind=jian)
			liv["shield_kind"] = a.substr(13)
		elif a.begins_with("--pintle="):  # (tests: --pintle=empty)
			liv["pintle"] = a.substr(9) if a.substr(9) in Livery.PINTLE_LOADS else Livery.PINTLE_DEFAULT
		elif a.begins_with("--hand-sword="):  # (tests: --hand-sword=right|left|both|two: a Type-79 in the hand from the launch)
			liv["hand_sword"] = a.substr(13)
		elif a.begins_with("--hand-empty="):  # (tests: --hand-empty=left|right|both: that hand fitted EMPTY, Livery "hand_empty")
			liv["hand_empty"] = a.substr(13)
		elif a.begins_with("--rack="):  # (tests: --rack=<id>: a mod's pauldron rack fitted (Equipment "racks"; list item 32), --rack= none)
			liv["rack"] = a.substr(7)
		elif a.begins_with("--pylon-gun="):  # (tests: --pylon-gun=<id> both pylons, <left>,<right> each ("" the 87-P): THE PYLON GUNS, list item 6)
			var pgs := a.substr(12).split(",")
			liv["pylon_guns"] = [pgs[0], pgs[1] if pgs.size() > 1 else pgs[0]]
	if DebugScenes.current != "":  # (a debug / play-test scene flies your saved loadout, pylons too: the menu's LOADOUT, the Developer 2026-11-16 (till then every scene forced the generic pylons); a scene that names its own "pylons" gets them; --pintle= still wins)
		var pyl := String((DebugScenes.preset(DebugScenes.current).get("player", {}) as Dictionary).get("pylons", ""))
		var forced := false
		for a in OS.get_cmdline_user_args():
			forced = forced or a.begins_with("--pintle=")
		if pyl in Livery.PINTLE_LOADS and not forced:
			liv["pintle"] = pyl
		if DebugScenes.current == "cockpit_poser":  # (the COCKPIT POSER's PYLONS menu: the scene reloaded with them)
			if CockpitPoser.pylons != "":
				liv["pintle"] = CockpitPoser.pylons
			if CockpitPoser.sweep != "":
				liv["sweep"] = CockpitPoser.sweep
			liv["sweep_free"] = true  # (the picked layout, never forced overhead by a two-handed gun: MechV3.jian_mode)
			if CockpitPoser.hands != "":  # (the COCKPIT POSER's HANDS menu, the Developer 2026-11-15: "let me change weapon loadout in my main hands")
				liv = CockpitPoser.hands_livery(liv, CockpitPoser.hands)
		var swp := String((DebugScenes.preset(DebugScenes.current).get("player", {}) as Dictionary).get("sweep", ""))
		if swp != "":  # (the gun sweeper's layout: "overhead" / "forward", Livery "sweep")
			liv["sweep"] = swp
			liv["sweep_v"] = 2
	if bool((MechModel.RIGS.get(TsfCustom.base_of(my_tsf()), {}) as Dictionary).get("no_pintles", false)):
		liv["pintle"] = "bare"  # (a machine with no pylons, the F-4 for now: no pylon guns fitted at all)
	if DebugScenes.current != "" and bool((DebugScenes.preset(DebugScenes.current).get("player", {}) as Dictionary).get("shield", false)):
		liv["shield"] = true  # (a CQB scene with the Type-92 fitted)
		var dsk := String((DebugScenes.preset(DebugScenes.current).get("player", {}) as Dictionary).get("shield_kind", ""))
		if dsk != "":
			liv["shield_kind"] = dsk  # (the scene's shield: "t92" | "jian" | a modded id, Equipment "shields")
	if DebugScenes.current != "":  # (a scene's hand-carried Type-79: "hand_sword" or per hand "hands", Livery.apply_loadout)
		var dpl: Dictionary = DebugScenes.preset(DebugScenes.current).get("player", {})
		var lo := {}
		for k in ["hand_sword", "hands", "shield_side", "pylon_guns"]:  # (pylon_guns: a mod's gun on each gun pylon, list item 6)
			if dpl.has(k):
				lo[k] = dpl[k]
		if not lo.is_empty():
			liv = Livery.apply_loadout(liv, lo)
	liv = Livery.normalize(liv)  # (your hangar's fit, never a mission's slot loadout: the Developer 2026-10-27, "my hangar weapon choice is being overridden by the mission")  # (the shield and a hand-carried sword never in the same hand)
	liv["rifle"] = WeaponMeshes.player_type()
	var gun_l := WeaponMeshes.player_type(0)  # (the left hand's own gun, A GUN EACH HAND: list item 40)
	if gun_l != String(liv["rifle"]):
		liv["rifle_l"] = gun_l
	else:
		liv.erase("rifle_l")
	return _sim_fit(Livery.normalize(liv))


## The simulator's own fit over a livery (Training.fit_for: its programme's, whatever the hangar's), else as it was.
func _sim_fit(liv: Dictionary) -> Dictionary:
	var f := Training.fit_for(Game.mission_id)
	if f.is_empty():
		return liv
	var full := {"pylons": String(f.get("pylons", Livery.PINTLE_DEFAULT)), "shield": bool(f.get("shield", false)),
		"shield_side": String(f.get("shield_side", "left")), "hand_sword": String(f.get("hand_sword", "none"))}
	return Livery.normalize(Livery.apply_loadout(liv, full))


## Another wing slot's livery: a human's own (sent in the lounge), the AI wingmates' their own.
func livery_for(slot: int) -> Dictionary:
	if Net.is_human(slot):
		var liv := Livery.unpack(String(Net.liveries.get(slot, "")).get_slice("|", 0))
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--net-rifle="):  # (tests: a host and a guest with no lounge, so no liveries sent: the other one's hand gun)
				Livery.set_gun(liv, WeaponMeshes.parse_type(a.substr(12)))
		liv = liv if not liv.is_empty() else Livery.from_colours(SLOT_COLOUR[slot].lerp(Color(0.84, 0.83, 0.78), 0.55), Color(0.18, 0.22, 0.3))  # (a human flies their own hangar's fit)
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--net-rack="):  # (tests, the same: the other one's pauldron rack of a mod's, its missiles drawn here)
				liv["rack"] = a.substr(11)
		return _sim_fit(liv)  # (the simulator's fit: every pod's the same)
	return _slot_loadout(PilotGen.painted(Livery.ai(slot), slot), slot)  # (a roster pilot in a livery of the player's: WingLiveries)


## A slot's place in the flight (x right, z behind, on 01): the mission's "formation" "slots" (LASERJAGD - ANIME's
## two wings abreast, shields up front), else SLOT_OFFSET's diamond.
func slot_off(slot: int) -> Vector3:
	var fs = (mission_data.get("formation", {}) as Dictionary).get("slots", {}).get(str(slot))
	if fs is Array and (fs as Array).size() == 3:
		return Vector3(float(fs[0]), float(fs[1]), float(fs[2]))
	return SLOT_OFFSET.get(slot, Vector3(0, 0, 110))


## The mission's flank spots ("formation" "flanks": {slot: [x, y, z]}) for the AI wing's fight (Wingman.flank_table), and
## its "squad_style" ("close" | "ranged", or {flight: style}: Wingman.squad_style).
func _formation_flanks() -> void:
	var t := {}
	var ff: Dictionary = (mission_data.get("formation", {}) as Dictionary).get("flanks", {})
	for k in ff:
		var a: Array = ff[k]
		t[int(k)] = Vector3(float(a[0]), float(a[1]), float(a[2]))
	Wingman.flank_table = t
	var sq = mission_data.get("squad_style", "")  # (the AI flight's fighting range, list item 36: Wingman.fight_range)
	Wingman.squad_style = sq if sq is Dictionary else str(sq).to_lower()
	var ws := float(mission_data.get("wing_speed", 0.0))  # (WINGMEN'S SPEED, a custom mission's: Wingman.wing_top)
	Wingman.wing_speed = ws if ws > 0.0 else INF


## A mission's loadout for an AI slot ("slot_loadouts": {"<slot>": loadout key}, data/loadouts.json; LASERJAGD - ANIME's
## front and rear liners) over the paint's weapons; the same on every machine (the mission's data). None: the slot's own
## fit by its position in the flight (THE WING'S OWN LOADOUTS, data/loadouts.json "wing_loadouts", the Developer 2026-11-27).
## A human slot keeps its own hangar's fit.
func _slot_loadout(liv: Dictionary, slot: int) -> Dictionary:
	if PilotGen.merc_at(slot):
		return Livery.with_loadout(liv, PilotGen.MERC_LOADOUT)  # (a MERC ACE flies its own fit: list item 39)
	var key := String((mission_data.get("slot_loadouts", {}) as Dictionary).get(str(slot), ""))
	return Livery.with_loadout(liv, key) if key != "" else Livery.with_wing_loadout(liv, slot)


## The pilot's own machine (THE TSF CHOICE: MechModel.player_style).
func my_tsf() -> String:
	return MechModel.player_style()


## The simulator gives the pilot a fresh machine after a self-destruct or ejection.
func restore_mech() -> void:
	last_resort.reset()
	set_outside(false)
	var liv := my_livery()
	player_model.queue_free()
	player_model = MechModel.new(Color.WHITE, Color.WHITE, true, liv, Net.my_slot, my_tsf())
	player.set_stats(player_model.style_id(), liv)  # (TSF STATS and THE AIR DRAG TRIAL's drag: the fresh machine's, as at the launch)
	player_model.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	player_model.visible = chase
	world_root.add_child(player_model)
	_make_fp_ghost(liv)
	if fp_arms != null:
		fp_arms.set_palette(player_model.style_state.get("v3_P", {}), player_model.held_cols, player_model.armour_material((Livery.materials(player_model.livery)["lt"] as StandardMaterial3D).albedo_texture, true), player_model.style_state.get("v3_parts", {}), player_model)  # (the camo too: without it the armour was its bare white; the machine's own arm parts, FpArms.OWN_ARMS)
	if cockpit != null and fp_arms != null:
		_apply_view()  # (the seat's arms back after a pod or a walk; THE TSF'S OWN BODY: the new machine seen from its own head)
	if sword != null:  # (the CQB module and its grab / stomp hold the machine: the new one, not the freed one, QA training)
		sword.model = player_model
		sword.grab.model = player_model
		sword.stomp.model = player_model
		sword.knife.model = player_model
		if sword.unarmed:
			sword.set_unarmed(true)
	if shield != null:
		shield.model = player_model  # (the new machine's Type-92, if it has one: the simulator's refit too)


## --footlog: the soles against the terrain (see _foot_log).
func _log_feet() -> void:
	var s := "FEET %.1f s  slope %.1f deg  grounded %s" % [mission_t, rad_to_deg(acos(Terrain.normal(player.pos.x, player.pos.z).y)), player.grounded]
	for i in 2:
		var f: Node3D = player_model.feet[i]
		var lo := 99.0
		var hi := -99.0
		for c in [Vector3(1.15, -1.2, -2.6), Vector3(-1.15, -1.2, -2.6), Vector3(1.15, -1.2, 1.4), Vector3(-1.15, -1.2, 1.4)]:
			var p: Vector3 = f.global_transform * c
			var d := p.y - _ground_at(p.x, p.z)
			lo = minf(lo, d)
			hi = maxf(hi, d)
		s += "  %s %+.2f..%+.2f m" % ["L" if i == 0 else "R", lo, hi]
	print(s)


## The terrain's height under a render-space point, render space (MechModel.ground_fn).
static func _ground_at(x: float, z: float) -> float:
	if Terrain.interior != null:  # (the Hive's tunnels: the floor of the level the player is on)
		var hy: float = Game.player.pos.y + 3.0 if Game.player != null else 1.0e6
		return Terrain.interior.floor_at(Vector3(x + Game.origin.x, hy, z + Game.origin.z)) - Game.origin.y
	if DriftCavern.on and Game.player != null:  # (BEACHHEAD's drift cavern: its floor while the player's down in it, the land's otherwise)
		var cf := DriftCavern.floor_at(x + Game.origin.x, z + Game.origin.z, Game.player.pos.y + 3.0)
		if cf > -INF:
			return cf - Game.origin.y
	return Terrain.ground_top(x + Game.origin.x, z + Game.origin.z) - Game.origin.y  # (a deck, THE SEAWALL's walkway: the feet on it)


## --qcam: the chase camera _qcam metres from the nearest BETA (of _qcam_kind), on the player's side.
func _qcam_frame() -> void:
	if _qcam_target.is_empty() or not Swarm.balive(_qcam_target):
		var best := INF
		for c in swarm.creatures:
			if not Swarm.balive(c) or (_qcam_kind != "" and Swarm.bkind(c) != _qcam_kind) or bool(swarm.blobs[Swarm.bblob(c)].get("asleep", false)):
				continue
			var d: float = Swarm.bpos(c).distance_squared_to(player.pos)
			if d < best:
				best = d
				_qcam_target = c
		if _qcam_target.is_empty():
			return
	var tp: Vector3 = Swarm.bpos(_qcam_target)
	var away := Vector3(player.pos.x - tp.x, 0.0, player.pos.z - tp.z)
	away = away.normalized() if away.length() > 1.0 else Vector3.BACK
	var cp := tp + away * _qcam
	cp.y = Terrain.height(cp.x, cp.z) + 17.0
	chase_cam.fov = sensor_cam.fov
	chase_cam.global_position = Game.to_render(cp)
	chase_cam.look_at(Game.to_render(tp + Vector3(0, 4, 0)))
