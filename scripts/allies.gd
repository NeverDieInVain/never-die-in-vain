class_name Allies
extends "res://scripts/allies_net.gd"
## Allied ground forces: the shared registry of friendly units the BETA can hunt, and the army
## vehicles themselves (main battle tanks, infantry fighting vehicles, jeeps, cargo trucks,
## rocket launchers, towed and self-propelled howitzers) with their little crews. Game.allies.
##
## --- THE REGISTRY (shared with static defences: trenches, bunkers, gun pits) ---
## Anything the BETA should attack registers here: register(unit) -> its slot (SLOT_BASE + n).
## A unit is any Object with these (duck-typed, read by Swarm like a pilot):
##   var slot: int            set by register()
##   var pos: Vector3         world position, on the ground
##   var sim_pos: Vector3     what the BETA hunt (= pos for ground things)
##   var vel: Vector3         Tank-class lead their leaps with it
##   var agl: float           height above ground (0: warriors bite, grapplers swing, Destroyers trample)
##   var alive: bool
##   var radius: float        optional: how big it is (default 4)
##   func ally_hit(part: String, amount: float, kind: String) -> void   a BETA attack landed
##        (kind: "warrior" bite 6, "grappler" claw 60, "destroyer" trample 999 / "destroyer_clip",
##         "ram"; the clinging Tank-class gnaw is the owner's to apply, see ally_latched)
##   func ally_latched(count: int) -> void   optional: Tank-class clinging to it now
##   var exposed: bool        optional: if present, the unit is prey exactly when it's true (its
##                            system rations them itself: scripts/defences.gd has ~100 units)
## Each tick main.gd hands the swarm its pilots plus swarm_targets(): only the registered units
## in contact (a formation's edge within CONTACT_R, BETA clinging, or recently attacked), so the
## swarm's per-creature target loop stays short. Hits and latches come back through
## on_swarm_hit / on_swarm_latched (main.gd routes every slot >= SLOT_BASE here). When a unit
## dies the Tank-class on it let go alive (Swarm.release) and hunt on. unregister(unit) drops it.
## Host only: on a client the swarm is a puppet and nothing attacks anything.
##
## --- THE VEHICLES ---
## Types are data (data/allies.json: speed, hp, armour, weapons, range, crew, engine). A WALKER ("scene": a skinned
## glb, "scene_far" its far LOD: the A-6 Intruder TSA, the Developer 2026-11-04) is drawn as its own animated model
## instead of the MultiMeshes: walk / idle by its speed, its torso twisted and pitched to lay its guns (A6Aim: the
## "turret" and "gun"), every weapon fired from its own muzzles ("at": points in the gun frame, taken in turn);
## a weapon with "arc" (deg) also fires off the turret's lead while its aim is within that cone. Any weapon may
## carry "ammo" (rounds; out: it falls silent) and "pen" (an armour-piercing round, as Weapons). AMMO DISCIPLINE
## (the Developer 2026-11-04: "it doesnt need all guns to shoot at one tank, it can preserve ammo"): "prefer": "heavy"
## lays it on Grapplers, Destroyers (not a frontal frill: it waits for the flank) and Laser-class only, never the small
## ones; "burst_light": the burst it fires at one Tank-class or Warrior; "save_below": under that share of its ammo it
## only engages within half its range. A mission
## brings them with an "allies" list (spawn_mission), each entry a group:
##   {"type": "mbt", "at": "kamiyama" | [x, z], "count": 4, "orders": "hold",
##    "name": "1st tanks", "face": 0 (deg, 0 = north / -z), "offset": [x, z] (m, in the face frame),
##    "formation": "line" | "column" | "wedge", "spacing": 40,
##    "route": ["bravo", [x, z], ...] (drive these in column first, then form up at "at"),
##    "target": "nakamura" | [x, z] (fire_at), "rally": "base" | [x, z] (retreat), "distance": 500 (advance),
##    "speed": m/s (top speed cap: a base's traffic),
##    "wrecked": N (the first N start as burning wrecks)}
## Orders (order(group_name, what, target)): hold (stay, engage what comes), advance (move the
## group toward the threat, stopping short of it), retreat (fall back to the rally point or
## 800 m away from the threat, firing as they go), fire_at (artillery fires on a point; direct
## guns shell it if nothing else is in reach), patrol (drive the route round and round).
## Direct-fire guns aim at individual BETA (Swarm._active) with lead and a terrain sight check:
## machine guns and autocannon fire real traced rounds (Weapons._spawn); a tank's main gun fires a
## fast HE shell of its own that also bursts in a formation's mass at range. Howitzers and rocket
## launchers fire indirect at distant formations: arcing shells, ripple salvos with smoke
## trails; anything flying above a living Laser-class's ceiling can be burned out of the sky.
##
## --- COST ---
## Every vehicle part is an instance in one MultiMesh per type and part (hull / turret / gun);
## the crew are three MultiMeshes (standing, mid-stride, vehicle crew); smoke, dust and flashes are write-once
## ring buffers aged in the shader. Brains think at THINK_HZ, staggered across ticks; a parked
## vehicle isn't re-placed unless its turret moves. Nothing is allocated per tick (the traced
## rounds are Weapons' own). --prof prints an ALLIES line every 2 s.
##
## --- MULTIPLAYER (host authoritative) ---
## Mission groups spawn identically on every machine (same JSON, same order: same unit ids).
## The host runs every brain and settles all damage. It sends:
##   state  (unreliable, STATE_HZ, Net "allies"): u32 host ms, then per unit that changed (or
##          every REFRESH s): u16 id, u16 x, u16 z (0.5 m), u8 yaw, u8 turret, u8 gun, u8 speed
##          (0.25 m/s), u8 flags (alive, troops out, deployed, 3 bits clinging BETA, a walker downed, to its right; downed, "deployed" means onto its back) = 11 B.
##          Clients dead-reckon along the heading at that speed and ease onto it.
##   events (reliable, batched EVENT_HZ): fire (unit, weapon, aim point: the client replays the
##          burst / shell / salvo cosmetically, seeded), laser intercept (unit, salvo, rocket),
##          destroyed (unit).
## Clients never deal damage: the BETA they see die are the host's kills.
##
## SPLIT BY LAYER (tools/split_gd.py, plan tools/split_plans/allies.json; docs/architecture/README.md).
## This file is the top of an inheritance chain; each layer may only use what is below it:
##   allies_net.gd  multiplayer: state packets, events, client puppets' updates
##   allies_units.gd  the registry the BETA hunt, spawning, orders, brains, driving, guns, damage and wrecks
##   allies_mech.gd  the A-10 mech ally and the walkers (legs, falls, scrapes, wrecks, LOD), plus the aiming, laying and wreck helpers the units share with them
##   allies_ballistics.gd  shells, projectiles, AL rockets, impacts, hits on the BETA (active and in the mass)
##   allies_audio.gd  engine audio
##   allies_state.gd  every member variable, constant, enum, signal and inner class (Unit, Kit, Ring)
##   (engine base: Node3D)



func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_INHERIT
	var raw = Mods.read_json(DEFS_PATH) if FileAccess.file_exists(DEFS_PATH) else null
	if raw is Dictionary:
		for k in raw:
			if not String(k).begins_with("_"):
				defs[k] = raw[k]
				for w in (raw[k] as Dictionary).get("weapons", []):
					# Cached once: what the per-tick code asks of a weapon.
					w["_k"] = {"direct": K_DIRECT, "shell": K_SHELL, "indirect": K_INDIRECT, "rocket": K_ROCKET}.get(String(w.get("kind", "direct")), K_DIRECT)
					w["_ind"] = String(w.get("mount", "")) == "mg"
					w["_tol"] = deg_to_rad(float(w.get("aim_tol", 2.0)))
					w["_gap"] = float(w.get("ripple", 0.3)) if int(w["_k"]) == K_ROCKET else 1.0 / float(w.get("burst_rate", 8.0))
					w["_n"] = int(w.get("salvo", w.get("burst", 1)))
					if w.has("arc"):
						w["_arc"] = cos(deg_to_rad(float(w["arc"])))
					if w.has("at"):
						var at := PackedVector3Array()
						for q in w["at"]:
							at.append(Vector3(float(q[0]), float(q[1]), float(q[2])))
						w["_at"] = at
				var reach := 0.0
				for w in (raw[k] as Dictionary).get("weapons", []):
					if int(w["_k"]) < K_INDIRECT:
						reach = maxf(reach, float(w["range"]))
				defs[k]["_reach"] = reach  # the furthest its direct-fire guns reach
	_veh_mat = ShaderMaterial.new()
	_veh_mat.shader = load("res://shaders/ally_vehicle.gdshader")
	_veh_mat.set_shader_parameter("detail_tex", PropDetail.tex("vehicle"))  # (GPT's armour steel, 3 m a tile: scripts/prop_detail.gd)
	_veh_mat.set_shader_parameter("mean", PropDetail.MEAN["vehicle"])
	_veh_mat.set_shader_parameter("tile", 3.0)
	_veh_mat.set_shader_parameter("noise_tex", load("res://assets/tsf/armour_noise.png"))
	_veh_mat.set_shader_parameter("atlas_tex", MeshLib.atlas())  # (the decals: numbers, marks, lamps, wheel faces)
	_veh_mat.set_shader_parameter("amount", 0.9)  # (the armour's welds and grime: stronger, the Developer 2026-11-20)
	var camo := "res://assets/allies/vehicle_camo.png"  # (the camouflage paint on the OLIVE faces: GPT's JGSDF two-tone, tools/make_vehicle_camo.py)
	if ResourceLoader.exists(camo):
		_veh_mat.set_shader_parameter("camo_tex", load(camo))
		_veh_mat.set_shader_parameter("camo_on", true)
	var crew_mat := _veh_mat.duplicate() as ShaderMaterial  # the crew: a fine cloth weave, no road dust
	crew_mat.set_shader_parameter("camo_on", false)
	crew_mat.set_shader_parameter("detail_tex", PropDetail.tex("rough"))
	crew_mat.set_shader_parameter("mean", PropDetail.MEAN["rough"])
	crew_mat.set_shader_parameter("tile", 0.35)
	crew_mat.set_shader_parameter("dust", 0.0)
	crew_mat.set_shader_parameter("detail_far", 120.0)
	var crew2 := MeshLib.crew_v2()  # (the vehicle crews v2, Blender's: [near, far]; [] the old figure)
	var cloth_mat: ShaderMaterial = null
	if not crew2.is_empty():
		cloth_mat = crew_mat.duplicate() as ShaderMaterial
		cloth_mat.set_shader_parameter("cloth", true)
		cloth_mat.set_shader_parameter("cloth_tex", load(MeshLib.crew_tex()))
	# THE DISMOUNTS AS LINE INFANTRY (Codex's scripts/squad_draw.gd, the Developer 2026-12-14: "Yes, both"): the troops on
	# foot from a vehicle were Allies' own old figure, two meshes swapped for a run. They are now the line infantry's
	# soldier (its GLB, texture and shader, the gait on the graphics card), near, mid and far, in three compact batches;
	# Allies still moves them and picks a level every Infantry.LOD_EVERY s. --squad-draw=off: the old figure.
	if not "--squad-draw=off" in OS.get_cmdline_user_args() and not MeshLib.v1:
		var pool := SquadDraw.new()
		if pool.setup(_new_mm):
			_squad_draw = pool
	for pose in 3:
		if _squad_draw != null and pose < 2:
			_crew_mm.append(MultiMesh.new())  # Keep the existing crew indices without legacy draw nodes.
			continue
		# standing, running (dismounts), vehicle crew
		var mm := _new_mm(crew2[0] if pose == 2 and cloth_mat != null else MeshLib.figure(pose), 0, cloth_mat if pose == 2 and cloth_mat != null else crew_mat)
		_crew_mm.append(mm)
	if cloth_mat != null and crew2[1] != null:
		_crew_mm.append(_new_mm(crew2[1], 0, cloth_mat))  # 3: the crew of a vehicle drawn with its far LOD
		_crew_far = 3
	var dot := BetaMeshes.soft_dot()
	_smoke = _new_ring("res://shaders/ally_puff.gdshader", SMOKE_N, dot)
	_glow = _new_ring("res://shaders/ally_glow.gdshader", GLOW_N, dot)
	var streak := BoxMesh.new()
	streak.size = Vector3(0.3, 0.3, 1.0)
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.albedo_color = Color(1.0, 0.85, 0.55)
	_streak_mm = _new_mm(streak, MAX_PROJ, smat)
	_rocket_mm = _new_mm(MeshLib.rocket(), MAX_PROJ)
	var plane := PlaneMesh.new()
	plane.size = Vector2(1, 1)
	var imat := ShaderMaterial.new()
	imat.shader = preload("res://shaders/shell_streak.gdshader")
	imat.set_shader_parameter("width", 0.35)
	imat.set_shader_parameter("tint", Color(1.0, 0.88, 0.72, 0.6))
	_ishell_mm = _new_mm(plane, MAX_PROJ, imat)
	var amat := ShaderMaterial.new()
	amat.shader = preload("res://shaders/shell_streak.gdshader")
	amat.set_shader_parameter("width", 3.0)  # (an AL round: a bright fast streak you can follow across the sky)
	amat.set_shader_parameter("tint", Color(1.0, 0.95, 0.85, 1.0))
	_alshell_mm = _new_mm(plane, AL_POOL, amat)
	for i in range(AL_POOL - 1, -1, -1):
		_al_free.append(i)
	_hfx = preload("res://scripts/defence_fx.gd").new()
	add_child(_hfx)
	for i in range(MAX_PROJ - 1, -1, -1):
		_streak_free.append(i)
		_rocket_free.append(i)
	_cling_mm = _new_mm(BetaMeshes.tank(), CLING_N, BetaMeshes.cling_material())  # (gripping and biting)
	_pp0.resize(MAX_PROJ)
	_pv0.resize(MAX_PROJ)
	_pt0.resize(MAX_PROJ)
	_pT.resize(MAX_PROJ)
	_pdmg.resize(MAX_PROJ)
	_psp.resize(MAX_PROJ)
	_ptr.resize(MAX_PROJ)
	_pk.resize(MAX_PROJ)
	_pchk.resize(MAX_PROJ)
	_pu.resize(MAX_PROJ)
	_ps.resize(MAX_PROJ)
	_pslot.resize(MAX_PROJ)
	if Net.online():
		authority = Net.is_host()
		Net.ally_state.connect(_apply_state)
		Net.ally_events.connect(_apply_events)
	_engine_audio_setup()


# ------------------------------------------------------------------------------------------
# The tick
# ------------------------------------------------------------------------------------------

## main.gd, every physics tick after the swarm.
func update(dt: float) -> void:
	if not _a10_test_done and OS.get_cmdline_user_args().has("--a10-ai-test") and Game.weapons != null and Game.weapons.player != null:
		_a10_test_done = true
		var pp: Vector3 = Game.weapons.player.pos
		var off := 45.0
		var spec := {"type": "a10", "orders": "hold", "face": 180, "count": 1, "name": "a10 test"}
		for ar in OS.get_cmdline_user_args():
			if ar.begins_with("--a10-ai-dist="):  # (how far from the pilot: a lone BETA by the pilot, with or without cover)
				off = float(ar.substr(14))
			if ar == "--a10-ai-go":  # (a long move: up on the units, down for the end of it)
				spec["route"] = [[pp.x + 45.0, pp.z - 600.0]]
		spec["at"] = [pp.x + off, pp.z - 10.0]
		spawn_group(spec)
	_t += dt
	_tick += 1
	if vehicles.is_empty() and _pn == 0:
		_cling_drawn(0)  # (no army in this mission)
		return
	var t0 := Time.get_ticks_usec()
	var aq := Hitch.ts()  # (--cpuprof: ally.cache / ally.lod / ally.drive / ally.crew / ally.misc; ally.aim, ally.weapons, ally.place, ally.walker below)
	_swarm = Game.swarm
	if authority and _swarm != null:
		_cache_t -= dt
		if _cache_t <= 0.0:
			_cache_t = 0.1
			_cache_beta()
			_walker_scrapes()
	aq = Hitch.lap2("ally.cache", aq)
	var think_every := maxi(roundi(Engine.physics_ticks_per_second / Engine.time_scale / THINK_HZ / (2.0 if Swarm.half_on else 1.0)), 1)  # (--half-ai: a tick here is two)
	if authority:
		_lod_tick(dt)
	_draw_lod(dt)
	aq = Hitch.lap2("ally.lod", aq)
	var p0 := Time.get_ticks_usec() if _prof_on else 0
	var dq_p := 0  # (--cpuprof: ally.dr.parked / ally.dr.move, the _drive calls of the parked and of the moving, of ally.drive)
	var dq_m := 0
	var cen := _census and authority
	var lp_n0 := vehicles.size()
	if _lp_new:
		# (stage 4 of docs/multicore_plan.md; allies_state.gd _lp_new) The vehicles with anything to do, in id order; a
		# parked one's _drive is its first lines, here.
		if _act_dirty:
			_act_rebuild()
		if _par:
			_act_check()
		if authority:
			for u in _act:
				if not u.alive:
					continue
				var cq := Time.get_ticks_usec() if cen else 0
				if (_tick + u.think_i) % think_every == 0:
					var ht := Hitch.ts()  # (--cpuprof: ally.think, of ally.drive; ally.th.* its parts)
					_think(u, dt * think_every)
					Hitch.lap_s("ally.think", ht)
					if cen:
						_census_add(u, 0, Time.get_ticks_usec() - cq)
						cq = Time.get_ticks_usec()
				if u.lod_n > 1 or u.lod_acc > 0.0:
					u.lod_acc += dt  # (this tick's time and the ticks it sat out: spent below, once it steps)
					if u.lod_n > 1 and (_tick + u.id) % u.lod_n != 0:
						continue
				if u.top <= 0.0 or u.parked:
					if _par:
						_par_parked(u, u.lod_acc if u.lod_acc > 0.0 else dt)
					elif u.top > 0.0:
						u.stopped_t += u.lod_acc if u.lod_acc > 0.0 else dt  # (_drive's "if u.parked": woken by new orders, _set_orders)
					if cen:
						_census_add(u, 2, Time.get_ticks_usec() - cq)
				elif aq > 0:
					var dq := Time.get_ticks_usec()
					_drive(u, u.lod_acc if u.lod_acc > 0.0 else dt)
					dq_m += Time.get_ticks_usec() - dq
					if cen:
						_census_add(u, 1, Time.get_ticks_usec() - cq)
				else:
					_drive(u, u.lod_acc if u.lod_acc > 0.0 else dt)
		else:
			for u in _act:
				if u.alive:
					_puppet(u, dt)
	else:
		for u in vehicles:
			if u.alive:
				if authority:
					if u.asleep:
						continue  # (OUT OF THE FIGHT: Allies._sleep_tick)
					var cq := Time.get_ticks_usec() if cen else 0
					if (_tick + u.think_i) % think_every == 0:
						var ht := Hitch.ts()  # (--cpuprof: ally.think, of ally.drive; ally.th.* its parts)
						_think(u, dt * think_every)
						Hitch.lap_s("ally.think", ht)
						if cen:
							_census_add(u, 0, Time.get_ticks_usec() - cq)
							cq = Time.get_ticks_usec()
					if u.lod_n > 1 or u.lod_acc > 0.0:
						u.lod_acc += dt  # (this tick's time and the ticks it sat out: spent below, once it steps)
						if u.lod_n > 1 and (_tick + u.id) % u.lod_n != 0:
							continue
					if aq > 0:
						var still := u.parked or u.top <= 0.0
						var dq := Time.get_ticks_usec()
						_drive(u, u.lod_acc if u.lod_acc > 0.0 else dt)
						if still:
							dq_p += Time.get_ticks_usec() - dq
						else:
							dq_m += Time.get_ticks_usec() - dq
						if cen:
							_census_add(u, 2 if still else 1, Time.get_ticks_usec() - cq)
					else:
						_drive(u, u.lod_acc if u.lod_acc > 0.0 else dt)
				else:
					_puppet(u, dt)
	if aq > 0:
		Hitch.add_s("ally.dr.parked", dq_p)
		Hitch.add_s("ally.dr.move", dq_m)
	aq = Hitch.lap2("ally.drive", aq)
	var p1 := Time.get_ticks_usec() if _prof_on else 0
	solids.clear()
	if _so_new:
		# (stage 4 of docs/multicore_plan.md) the vehicles with a solid_r (the walkers: set once, as each is added), not every vehicle
		for id in _solid_ids:
			var u: Unit = vehicles[id]
			if u.alive and u.solid_r > 0.0:
				solids.append(Vector3(u.pos.x, u.pos.z, u.solid_r))
		if _par:
			var want := PackedVector3Array()
			for u in vehicles:
				if u.alive and u.solid_r > 0.0:
					want.append(Vector3(u.pos.x, u.pos.z, u.solid_r))
			_par_note(3, want == solids, "old %d solids, new %d" % [want.size(), solids.size()])
	else:
		for u in vehicles:
			if u.alive and u.solid_r > 0.0:
				solids.append(Vector3(u.pos.x, u.pos.z, u.solid_r))
	aq = Hitch.lap2("ally.solids", aq)  # (--cpuprof: ally.solids; ally.guns the whole loop below, ally.wreck its dead ones)
	var wq_us := 0
	if _lp_new:
		if _par and vehicles.size() != lp_n0:
			_par_note(4, false, "%d vehicle(s) added during the first loop: their first tick's brain and drive missed" % (vehicles.size() - lp_n0))
		if _act_dirty:
			_act_rebuild()  # (one lost or added since the first loop: this loop meets it, as it did)
	var lp_list: Array[Unit] = _act if _lp_new else vehicles
	for u in lp_list:
		if u.alive:
			var udt := dt
			if authority:
				if u.asleep:
					continue
				if u.lod_n > 1 and (_tick + u.id) % u.lod_n != 0:
					continue
				if u.lod_acc > 0.0:
					udt = u.lod_acc
					u.lod_acc = 0.0
			if u.plain and _lp_new:
				# (no gun to lay, no weapon to fire, no legs: placed if it moved, as below)
				if _par:
					_par_plain(u, udt)
				if u.dirty:
					var pq := Hitch.ts()
					_place(u)
					Hitch.lap_s("ally.place", pq)
				continue
			var gq := Hitch.ts()  # (--cpuprof: ally.aim / ally.weapons, and a unit that took over 2 ms alone named in the log)
			_aim_guns(u, udt)
			var gq1 := Hitch.ts()
			_weapons(u, udt)
			if gq > 0:
				var gq2 := Time.get_ticks_usec()
				Hitch.add_s("ally.aim", gq1 - gq)
				Hitch.add_s("ally.weapons", gq2 - gq1)
				if gq2 - gq > 2000:
					LogBatch.out("ALLIES slow unit %.1f: %s (%s) aim %.2f weapons %.2f ms" % [_t, str(u.id), u.type, (gq1 - gq) / 1000.0, (gq2 - gq1) / 1000.0])
			var gq3 := Hitch.ts()
			if u.walker:
				_walker_water(u, udt)
			if u.dirty:
				_place(u)
			gq3 = Hitch.lap2("ally.place", gq3) if gq3 > 0 else 0
			if u.walker:
				_walker_anim(u)
				_walker_heat(u, udt)
				_walker_legs(u, udt)
				_walker_wear(u, udt)
				if gq3 > 0:
					Hitch.lap_s("ally.walker", gq3)
			if cen and gq > 0:
				_census_add(u, 3, Time.get_ticks_usec() - gq)
		elif aq > 0:
			var wq := Time.get_ticks_usec()
			_wreck_tick(u, dt)
			wq_us += Time.get_ticks_usec() - wq
		else:
			_wreck_tick(u, dt)
	if aq > 0:
		Hitch.add_s("ally.wreck", wq_us)
		Hitch.lap_s("ally.guns", aq)
	var p2 := Time.get_ticks_usec() if _prof_on else 0
	aq = Hitch.ts()
	if _squad_draw != null:
		_squad_draw.tick(dt, _camera_pos())
	_crew(dt)
	aq = Hitch.lap2("ally.crew", aq)
	var p3 := Time.get_ticks_usec() if _prof_on else 0
	var mq := aq  # (--cpuprof: ally.clingers / ally.al / ally.proj / ally.arty, of ally.misc)
	_clingers()
	mq = Hitch.lap2("ally.clingers", mq)
	var p35 := Time.get_ticks_usec() if _prof_on else 0
	_al_tick()
	mq = Hitch.lap2("ally.al", mq)
	_projectiles(dt)
	mq = Hitch.lap2("ally.proj", mq)
	_arty_tick()
	Hitch.lap_s("ally.arty", mq)
	Hitch.lap_s("ally.misc", aq)
	if _census:
		_census_tick(dt)
	var p4 := Time.get_ticks_usec() if _prof_on else 0
	if _prof_on and p4 - t0 > 4000:
		LogBatch.out("ALLIES slow tick %.1f: cache %.2f brains %.2f guns %.2f crew %.2f clingers %.2f projectiles %.2f ms" % [_t, (p0 - t0) / 1000.0,
			(p1 - p0) / 1000.0, (p2 - p1) / 1000.0, (p3 - p2) / 1000.0, (p35 - p3) / 1000.0, (p4 - p35) / 1000.0])
	if authority and Net.online():
		_net_send(dt)
	if _prof_on:
		_pfs[0] += p0 - t0
		_pfs[1] += p1 - p0
		_pfs[2] += p2 - p1
		_pfs[3] += p3 - p2
		_pfs[4] += p4 - p3
		_pfs[5] += Time.get_ticks_usec() - p4
		var us := Time.get_ticks_usec() - t0
		_pf_us += us
		_pf_n += 1
		_pf_worst = maxi(_pf_worst, us)
		_pf_t += dt
		if _pf_t >= 2.0:
			var alive_n := 0
			for u in vehicles:
				if u.alive:
					alive_n += 1
			var figs := 0
			for f in _fu.size():
				if _fshow[f] != 255:
					figs += 1
			var cl := 0
			for u in vehicles:
				cl += u.latched if u.alive else 0
			LogBatch.out("ALLIES %.3f ms/tick (worst %.2f)  vehicles %d/%d  crew shown %d  projectiles %d  shots %d  in contact %d  clinging %d | cache %.3f brains+drive %.3f guns+place %.3f crew %.3f fx %.3f net %.3f" % [
				_pf_us / 1000.0 / _pf_n, _pf_worst / 1000.0, alive_n, vehicles.size(), figs, _pn, _pf_shots, _contact_count(), cl,
				_pfs[0] / 1000.0 / _pf_n, _pfs[1] / 1000.0 / _pf_n, _pfs[2] / 1000.0 / _pf_n, _pfs[3] / 1000.0 / _pf_n, _pfs[4] / 1000.0 / _pf_n, _pfs[5] / 1000.0 / _pf_n])
			if _pf_shots > 0:
				LogBatch.out("ALLIES rounds: %d, %.1f us each" % [_pf_shots, float(_pf_round_us) / _pf_shots])
			if not _pf_hits.is_empty():
				LogBatch.out("ALLIES attacked: %s" % str(_pf_hits))
				_pf_hits.clear()
			_pf_round_us = 0
			_pfs.fill(0)
			_pf_us = 0
			_pf_n = 0
			_pf_worst = 0
			_pf_t = 0.0
			_pf_shots = 0


## --ally-census (tests; stage 4 of docs/multicore_plan.md): a unit's time this tick by its type. what: 0 its think, 1 its
## _drive moving, 2 its _drive parked, 3 its guns (aim, weapons, place, walker).
func _census_add(u: Unit, what: int, us: int) -> void:
	var key := u.type
	if u.def.has("_dz"):
		key += "@post"
	var a: PackedInt64Array = _cen_us.get(key, PackedInt64Array([0, 0, 0, 0, 0, 0, 0, 0]))
	a[what] += us
	a[4 + what] += 1
	_cen_us[key] = a


## --ally-census: every 20 s an ALLYCENSUS line (who is there, in what state) and ALLYCENSUS_T lines (each type's us a tick).
func _census_tick(dt: float) -> void:
	_cen_n += 1
	_cen_t -= dt
	for f in _fu.size():
		if _falive[f] != 0 and vehicles[_fu[f]].alive:
			_cen_fig += 1
	if _cen_t > 0.0:
		return
	_cen_t = 20.0
	var st := {"alive": 0, "wreck": 0, "wreck_burning": 0, "asleep": 0, "parked": 0, "moving": 0, "notop": 0, "lod1": 0, "lod2": 0, "lod3": 0, "latched": 0, "walker": 0, "contact": 0, "held_back": 0}
	var by := {}
	for u in vehicles:
		if not u.alive:
			st["wreck"] += 1
			if u.dead_t >= 0.0 and u.dead_t < BURN_TIME + 120.0:
				st["wreck_burning"] += 1
			continue
		st["alive"] += 1
		var key := u.type + ("@post" if u.def.has("_dz") else "")
		by[key] = int(by.get(key, 0)) + 1
		if u.asleep:
			st["asleep"] += 1
			continue
		if u.top <= 0.0:
			st["notop"] += 1
		elif u.parked:
			st["parked"] += 1
		else:
			st["moving"] += 1
		st["lod%d" % clampi(u.lod_n, 1, 3)] += 1
		if u.latched > 0:
			st["latched"] += 1
		if u.walker:
			st["walker"] += 1
		if u.contact_t > _t - 4.0:
			st["contact"] += 1
		if u.held_back:
			st["held_back"] += 1
	var reg := {"null": 0}
	for r in units:
		if r == null:
			reg["null"] += 1
			continue
		var cls := "Unit" if r is Unit else ("Crowd" if r is Evac.Crowd else "other")
		reg[cls] = int(reg.get(cls, 0)) + 1
		if not r.alive:
			reg[cls + "_dead"] = int(reg.get(cls + "_dead", 0)) + 1
		elif "exposed" in r and r.exposed:
			reg[cls + "_exposed"] = int(reg.get(cls + "_exposed", 0)) + 1
	var fa := 0
	for f in _fu.size():
		if _falive[f] != 0:
			fa += 1
	LogBatch.out("ALLYCENSUS t=%.0f vehicles %d %s | types %s | registry %d %s | figures %d alive %d on live vehicles %.0f a tick | projectiles %d | gen_contact %d claims %d" % [
		_t, vehicles.size(), str(st), str(by), units.size(), str(reg), _fu.size(), fa, float(_cen_fig) / maxf(_cen_n, 1.0), _pn, _gen_contact.size(), _claims.size()])
	for key in _cen_us:
		var a: PackedInt64Array = _cen_us[key]
		LogBatch.out("ALLYCENSUS_T t=%.0f %-16s us/tick think %.1f (%.2f calls) move %.1f (%.2f) parked %.1f (%.2f) guns %.1f (%.2f)" % [_t, key,
			float(a[0]) / _cen_n, float(a[4]) / _cen_n, float(a[1]) / _cen_n, float(a[5]) / _cen_n, float(a[2]) / _cen_n, float(a[6]) / _cen_n, float(a[3]) / _cen_n, float(a[7]) / _cen_n])
	_cen_us.clear()
	_cen_n = 0
	_cen_fig = 0


func _process(dt: float) -> void:
	var now := _t + (Engine.get_physics_interpolation_fraction() + (1.0 if Swarm.half_on and Engine.get_physics_frames() % 2 == 1 else 0.0)) * Engine.time_scale / float(Engine.physics_ticks_per_second)
	_smoke.mat.set_shader_parameter("now", now)
	_glow.mat.set_shader_parameter("now", now)
	_audio_t -= dt
	if _audio_t <= 0.0:
		_audio_t = 0.1
		_engine_audio()
