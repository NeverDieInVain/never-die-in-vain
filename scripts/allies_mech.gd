extends "res://scripts/allies_ballistics.gd"
## Part of allies.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 4 of 6: the A-10 mech ally and the walkers (legs, falls, scrapes, wrecks, LOD), plus the aiming, laying and wreck helpers the units share with them
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is allies.gd, which extends the top layer.



func _new_mm(mesh: Mesh, count: int, mat: Material = null) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.physics_interpolation_quality = MultiMesh.INTERP_QUALITY_FAST
	mm.instance_count = count
	for i in count:
		mm.set_instance_transform(i, HIDDEN)
	var node := MultiMeshInstance3D.new()
	node.material_override = mat if mat != null else _veh_mat
	node.custom_aabb = AABB(Vector3(-40000, -12000, -40000), Vector3(80000, 24000, 80000))
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	if Engine.is_in_physics_frame() or not is_inside_tree():
		node.multimesh = mm
		mm.reset_instances_physics_interpolation()
	else:
		# A scene can create its traffic before the first physics tick.
		# Finish filling these batches before the renderer interpolates them.
		node.set_deferred("multimesh", mm)
		mm.call_deferred("reset_instances_physics_interpolation")
	return mm


## Placed with the hull (the model faces +z: turned round onto the hull's -z), its torso laid with the guns; swimming,
## pitched forward about its hips onto its jets.
func _walker_place(u: Unit) -> void:
	var x := u.xf
	if u.swim_k > 0.0:
		var hip := Vector3(0, float(u.def.get("swim_hip", 11.0)), 0)
		x = x * Transform3D(Basis.IDENTITY, hip) * Transform3D(Basis(Vector3.RIGHT, -deg_to_rad(float(u.def.get("swim_pitch", 35.0))) * u.swim_k), -hip)
	if u.anim_down:
		pass  # (its animations lay it down and get it up)
	elif u.down_t < 0.0 and u.down_t > -RISE_T - 0.01 and u.downed:
		x = _walker_rise_xf(u, x)
	elif u.down_t >= 0.0:
		# Falling (then lying) onto the side of its broken leg, rolled about the outer edge of that foot; or, knocked
		# flat by a charge, onto its back about its heels. Getting up: the same in reverse (down_t counting back).
		var k := clampf(u.down_t / FALL_T, 0.0, 1.0)
		var a := deg_to_rad(FALL_DEG) * k * k
		if u.knocked:
			a = deg_to_rad(FALL_DEG) * (1.0 - pow(1.0 - k, 3.0))  # (flung: fastest at the first instant)
			var sb := u.down_t - FALL_T  # (s since it landed)
			if sb > 0.0 and sb < 0.5:
				a -= deg_to_rad(KNOCK_BOUNCE) * sin(PI * sb / 0.5) * (1.0 - sb / 0.5)  # the bounce
		if u.down_side == 0.0:
			var pb := Vector3(0.0, 0.0, 3.5)
			x = x * Transform3D(Basis.IDENTITY, pb) * Transform3D(Basis(Vector3.RIGHT, a), -pb)
		else:
			var piv := Vector3(u.down_side * 4.6, 0.0, 0.0)
			x = x * Transform3D(Basis.IDENTITY, piv) * Transform3D(Basis(Vector3.BACK, -u.down_side * a), -piv)
	if u.def.has("mech"):  # (a MechModel faces -z as the hull does; up on its units when hovering)
		u.walker.transform = x * Transform3D(Basis.IDENTITY, Vector3(0, PilotMech.HOVER_HEIGHT * 1.5 * u.mech_hover + u.mech_lift, 0))
		return
	x = x * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	u.walker.transform = x
	if u.walker_far:
		u.walker_far.transform = x
	var arm := _mount_target(u, _arm_weapon(u))
	var pod := _mount_target(u, _mount_weapon(u, "pod"))
	for a in u.walk_aim:
		a.arm_at = arm  # (its arms laid on the wrist guns' target, roughly: A6Aim)
		a.pod_at = pod  # (its pods on their pylons on the 57 mm's)
	if u.downed:
		return  # (its torso stays as it was when it went over)
	for a in u.walk_aim:
		a.yaw = u.turret
		a.pitch = u.gun


## The walker's weapon whose arms lay it ("arm": the A-6's wrist guns), or -1.
static func _arm_weapon(u: Unit) -> int:
	return _mount_weapon(u, "arm")


## The walker's weapon on a mount of its own ("arm": the wrists; "pod": the pods on their pylons), or -1.
static func _mount_weapon(u: Unit, key: String) -> int:
	var ws: Array = u.def.get("weapons", [])
	for i in ws.size():
		if (ws[i] as Dictionary).get(key, false):
			return i
	return -1


## Where a mount lays weapon wi: the target it has, or has just been shooting at (a stale one lets it down); INF none.
func _mount_target(u: Unit, wi: int) -> Vector3:
	if wi < 0 or u.downed or u.ammo[wi] == 0 or u.baim[wi] == Vector3.INF:
		return Vector3.INF
	var wd: Dictionary = u.def["weapons"][wi]
	var hg := int(wd["heat"][0]) if wd.has("heat") else -1
	if u.baim[wi].distance_to(u.pos) < float(wd["range"]) or (hg >= 0 and _t - u.fired_t[hg] < 4.0):
		return u.baim[wi]
	return Vector3.INF


func _mech_model(def: Dictionary, livery: Variant) -> MechModel:
	var liv_name := String(livery) if livery is String and String(livery) != "" else String(def.get("livery", ""))
	var liv: Dictionary = livery if livery is Dictionary else (Livery.preset(liv_name) if liv_name != "" else Livery.normalize(Livery.DEFAULT))
	return MechModel.new(Livery.col(liv, "main"), Livery.col(liv, "trim"), true, Livery.as_ai(liv), 4, String(def["mech"]))  # (an AI's machine: Livery.AI_MARKINGS)


## A mission's later mech groups ("allies_later": THE SEAWALL's A-10s) built once in the load, not on the cue's frame (the Developer's 652 ms hitch
## at T+10:14, playtest 2026-11-08): the first machine of a style and livery bakes its part meshes. Their sounds are returned for the caller to hold,
## or they'd be unloaded again before the cue.
func prewarm_mechs(specs: Array) -> Array:
	var keep: Array = []
	var done := {}
	for spec in specs:
		if not spec is Dictionary or not defs.has(String(spec.get("type", ""))):
			continue
		var def: Dictionary = defs[String(spec["type"])]
		var liv: Variant = spec.get("livery", def.get("livery", ""))
		if def.has("scene"):
			# A WALKER (a glb: BEACHHEAD's A-6s, ashore 1 s in): read from disk and instanced on the cue's frame was 239 ms
			# (perf sweep 2026-11-13; the Developer's report 2026-11-12: 461 ms at T+0:01). Loaded now and held (keep), each
			# model and livery instanced once (its materials made) and let go.
			var sk := str(["scene", def["scene"], liv])
			if done.has(sk):
				continue
			done[sk] = true
			for f in ["scene", "scene_far"]:
				if def.has(f) and ResourceLoader.exists(String(def[f])):
					var ps := load(String(def[f])) as PackedScene
					keep.append(ps)
					var n := ps.instantiate() as Node3D
					A6Livery.apply(n, liv if String(liv) != "" else A6Livery.DEFAULT, f == "scene_far")
					n.free()
			continue
		if not def.has("mech"):
			# (a plain vehicle: its kit (the multimeshes) made now, not on its spawn's frame: ~15 ms a new type, HIVE BEACH: HORDE's
			# convoy, perf 2026-11-20)
			_kit(String(def.get("mesh", spec["type"])))
			continue
		var key := str([def["mech"], liv])
		if done.has(key):
			continue
		done[key] = true
		_mech_model(def, liv).free()
		for f in ["a10_brrt", "a10_spinup", "a10_whine"]:
			var path := "res://audio/sfx/%s.ogg" % f
			if ResourceLoader.exists(path):
				keep.append(load(path))
	return keep


func _mech_add(u: Unit) -> void:
	u.leg_hp = Vector2.ONE * float(u.def.get("leg_hp", 0.0))
	u.solid_r = float(u.def.get("solid_r", 0.0))
	_mech_ids.append(u.id)  # (stage 4: _clingers' walk; ids only go up)
	if u.solid_r > 0.0:
		_solid_ids.append(u.id)
	var m := _mech_model(u.def, u.livery)
	m.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	m.throttle = 0.0
	m.thrust_dir = Vector3.ZERO
	m.grounded = true
	add_child(m)
	m.set_unarmed(true)
	u.walker = m
	u.anim_down = true  # (MechModel's own knock-down poses: Allies._mech_fall)
	# its post, not where it was put down: one brought in along a route (THE SEAWALL's, from the town to the wall) holds there under
	# "hold", so the park that moves the home (a "go" arriving) never came: back from the trucks it flew to the town, and with nothing in
	# reach its leash walked it back there too (2026-11-14: a10_1 'back to (60, -7370)', its post (0, -8826))
	u.mech_home = u.dest if is_finite(u.dest.x) and not u.loop else u.pos
	u.mech_bus = _mech_bus_for(_mech_count)
	_mech_count += 1
	u.mech_loop = _mech_sound("res://audio/sfx/a10_brrt.ogg", u.mech_bus, true)
	u.mech_wind = _mech_sound("res://audio/sfx/a10_spinup.ogg", u.mech_bus, false)
	u.mech_whine = _mech_sound("res://audio/sfx/a10_whine.ogg", u.mech_bus, true)


func _a10_cam_tick(u: Unit, m: Node3D) -> void:
	if _a10_cam_mode == "":
		for ar in OS.get_cmdline_user_args():
			if ar.begins_with("--a10-cam="):
				_a10_cam_mode = ar.substr(10)
		if _a10_cam_mode == "":
			_a10_cam_mode = "-"
	if _a10_cam_mode == "-":
		return
	if _a10_cam_id < 0 or (_a10_cam_mode.begins_with("rl") and A10Reload.busy(m)):
		_a10_cam_id = u.id  # (the rl views: whichever one's changing its drums)
	if u.id != _a10_cam_id:
		return
	var xf := m.global_transform
	var fw := -Vector3(xf.basis.z.x, 0.0, xf.basis.z.z).normalized()
	var rt := Vector3(-fw.z, 0.0, fw.x)
	var off := fw * -45.0 + rt * 18.0 + Vector3.UP * 26.0
	var look := xf.origin + fw * 220.0 + Vector3.UP * 2.0
	if _a10_cam_mode == "side":
		off = fw * -10.0 + rt * 60.0 + Vector3.UP * 14.0
		look = xf.origin + fw * 120.0 + Vector3.UP * 8.0
	elif _a10_cam_mode == "front":
		off = fw * 46.0 + rt * 17.0 + Vector3.UP * 7.0
		look = xf.origin + Vector3.UP * 14.0
	elif _a10_cam_mode == "rl":  # (the machine itself and its reloading stand, from ahead and to its left: A10Reload)
		off = fw * 42.0 - rt * 34.0 + Vector3.UP * 17.0
		look = xf.origin + fw * 3.0 + Vector3.UP * 13.0
	elif _a10_cam_mode == "rl2":  # (side on, from its left, close: the arm's reach in profile)
		off = fw * 6.0 - rt * 40.0 + Vector3.UP * 15.0
		look = xf.origin + fw * 3.0 + Vector3.UP * 13.0
	elif _a10_cam_mode == "rl3":  # (from behind it, to its left and above: the drums' backs)
		off = -fw * 34.0 - rt * 30.0 + Vector3.UP * 30.0
		look = xf.origin + Vector3.UP * 15.0
	elif _a10_cam_mode == "high":
		off = fw * -70.0 + rt * 25.0 + Vector3.UP * 70.0
		look = xf.origin + fw * 260.0
	var at := xf.origin + off
	if _a10_cam == null:
		_a10_cam = Camera3D.new()
		_a10_cam.fov = 55.0
		_a10_cam.far = 6000.0
		add_child(_a10_cam)
		_a10_cam.global_position = at
	_a10_cam.current = true
	# a clean picture: every overlay see-through (the HUD, the radio, the scene's label; main.gd shows them again itself, so modulate, each tick)
	if Engine.get_physics_frames() % 30 == 0:
		_a10_cam_hide.clear()
		for cl in get_tree().root.find_children("*", "CanvasLayer", true, false):
			for ch in cl.get_children():
				if ch is CanvasItem and not (ch is TextureRect and (ch as TextureRect).texture is ViewportTexture):
					_a10_cam_hide.append(ch)  # (not the world's own picture)
	for ch in _a10_cam_hide:
		if is_instance_valid(ch):
			(ch as CanvasItem).modulate = Color(1, 1, 1, 0)
	_a10_cam.global_position = _a10_cam.global_position.lerp(at, 0.08)
	_a10_cam.look_at(look, Vector3.UP)


func _mech_bus_for(n: int) -> int:
	ExplosionAudio.ensure_buses()
	var bus := "AllyMech%d" % (n % MECH_BUSES)
	var bi := AudioServer.get_bus_index(bus)
	if bi == -1:
		AudioServer.add_bus()
		bi = AudioServer.bus_count - 1
		AudioServer.set_bus_name(bi, bus)
		AudioServer.set_bus_send(bi, "World")
		var lp := AudioEffectLowPassFilter.new()
		lp.cutoff_hz = 20000.0
		AudioServer.add_bus_effect(bi, lp)
		AudioServer.add_bus_effect(bi, AudioEffectPanner.new())
	return bi


func _mech_sound(path: String, bi: int, looped: bool) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	var s: AudioStream = load(path) if ResourceLoader.exists(path) else null
	if s is AudioStreamOggVorbis:
		s = s.duplicate()
		(s as AudioStreamOggVorbis).loop = looped
	p.stream = s
	p.bus = AudioServer.get_bus_name(bi)
	add_child(p)
	return p


## Its bus's level, low-pass and pan from where it is to the pilot's head (as _engine_audio does the engines).
func _mech_audio(u: Unit) -> void:
	var me = Game.player
	if me == null or u.mech_bus < 0 or u.mech_bus >= AudioServer.bus_count:
		return
	var to: Vector3 = u.pos - me.pos
	var d := to.length()
	AudioServer.set_bus_mute(u.mech_bus, _mute_audio)
	AudioServer.set_bus_volume_db(u.mech_bus, -20.0 * log(1.0 + d / MECH_SND_D) / log(10.0))
	(AudioServer.get_bus_effect(u.mech_bus, 0) as AudioEffectLowPassFilter).cutoff_hz = clampf(20000.0 * pow(0.5, d / 420.0), 1200.0, 20000.0)
	var yaw: float = me.yaw + (float(Game.gun_audio.cockpit.head_yaw) if Game.gun_audio and Game.gun_audio.cockpit else 0.0)
	to.y = 0.0
	var pan := 0.0
	if to.length_squared() > 4.0:
		pan = (Basis(Vector3.UP, yaw) * Vector3.RIGHT).dot(to.normalized()) * 0.75
	(AudioServer.get_bus_effect(u.mech_bus, 1) as AudioEffectPanner).pan = pan


## SWEEP: a pass across the group centred on c, from lateral lo to hi (m, side to side as it sees it) at depth dp (m beyond c), from whichever
## end is nearer where the guns lie now.
func _mech_sweep(u: Unit, g: int, c: Vector3, lo: float, hi: float, dp: float, mass: bool) -> void:
	var to := Vector3(c.x - u.pos.x, 0.0, c.z - u.pos.z)
	var d := to.length()
	if d < 30.0:
		return  # (right on top of it: singles)
	var fwd := to / d
	var s := Vector3(-fwd.z, 0.0, fwd.x)
	if hi - lo < MECH_SWEEP_MIN:
		var pad := (MECH_SWEEP_MIN - (hi - lo)) * 0.5
		lo -= pad
		hi += pad
	if hi - lo > MECH_SWEEP_MAX:
		var mid := (lo + hi) * 0.5
		lo = mid - MECH_SWEEP_MAX * 0.5
		hi = mid + MECH_SWEEP_MAX * 0.5
	var base := c + fwd * dp
	var a := base + s * lo
	var b := base + s * hi
	var now := u.baim[g] if u.baim[g] != Vector3.INF else u.aim
	if now != Vector3.INF and now.distance_squared_to(b) < now.distance_squared_to(a):
		var t := a
		a = b
		b = t
	u.sw_a[g] = a
	u.sw_b[g] = b
	u.sw_k[g] = 0.0
	var v := minf(MECH_SWEEP_V, (d + dp) * deg_to_rad(MECH_SWEEP_DEG))
	u.sw_rate[g] = v / (hi - lo)
	u.sw_t[g] = 1.0 / u.sw_rate[g]
	u.sw_mass[g] = 1 if mass else 0
	if u.mech_log:
		LogBatch.out("A10AI #%d %s rotary sweeps %s: %.0f m across at %.0f m, %.1f s" % [u.id, ["left", "right"][g], "the mass" if mass else "the group", hi - lo, d + dp, u.sw_t[g]])


## Where along its sweep rotary g's stream is now (slowing into each end, as a gunner reversing does).
func _sweep_at(u: Unit, g: int) -> Vector3:
	var k := 0.5 - 0.5 * cos(PI * u.sw_k[g])
	var p := u.sw_a[g].lerp(u.sw_b[g], k)
	p.y = Terrain.height(p.x, p.z) + 1.2
	return p


## Its body, its guns and its sound, each tick.
func _mech_tick(u: Unit, dt: float) -> void:
	var m := u.walker as MechModel
	if m == null or not is_instance_valid(m):
		return
	if u.mech_log and u.near_d < 250.0 and not u.mech_piled and _swarm != null:  # (--a10-pile=<n>: that many Tank-class put on it once they are near, a pile test)
		u.mech_piled = true
		for ar in OS.get_cmdline_user_args():
			if ar.begins_with("--a10-leg="):  # (and its right leg left at that much: a leg chewed through soon, to see the fall)
				u.leg_hp.y = float(ar.substr(10))
			if ar.begins_with("--a10-pile="):
				LogBatch.out("A10AI #%d piled on: %d" % [u.id, _swarm.test_latch(u, int(ar.substr(11)))])
	var dead := u.downed or not u.alive
	var ng := mini(u.def["weapons"].size(), 2)
	if not authority:
		for g in ng:  # (a client: no fire event from the host for a while, that rotary's done: it spins down, not on for good)
			if u.baim[g] != Vector3.INF and u.burst[g] <= 0 and _t - u.ev_t[g] > MECH_NET_IDLE:
				u.baim[g] = Vector3.INF
	if u.mech_redeploy and (dead or not is_finite(u.dest.x) or Vector2(u.dest.x - u.pos.x, u.dest.z - u.pos.z).length() < MECH_HOVER_D):
		u.mech_redeploy = false
	if not dead and not u.route.is_empty() and u.wi < u.route.size() and Vector2(u.route[u.wi].x - u.pos.x, u.route[u.wi].z - u.pos.z).length() > MECH_HOVER_D:
		u.mech_redeploy = true  # (the Developer's playtest 2026-11-09: "appears to be trying to spin up his guns" on the way in: cold till it's there)
	var aimed: bool = not dead and ng > 0 and not _hold_fire and u.order != "silent" and not u.mech_redeploy and u.mech_lift <= MECH_FIRE_LIFT and ((u.baim[0] != Vector3.INF and u.ammo[0] != 0) or (ng > 1 and u.baim[1] != Vector3.INF and u.ammo[1] != 0))
	# spin: up with something to shoot at, down when not; the guns speak at speed only (_weapons)
	var was := u.mech_spin
	# (each rotary spins up for work of its own (the Developer's playtest 2026-11-28 #9: "one a10 minigun is firing red hot the other is
	# spinning but doesnt appear to be firing"): one spin for the pair had the right one turning at speed with nothing to shoot (its drum
	# out, no mark of its own, its mark outside its arc) beside the left one firing; and the heat, smoke and roar went with the trigger,
	# not the rounds: a rotary held off its mark (_mech_off) or behind the wall (SeawallSite.blocks) glowed and smoked with nothing out.
	# Now each spins on its own mark and drum, and reads as firing only with its rounds going out: MECH_SHOT_WIN)
	var want_g: Array[bool] = [false, false]
	for g in ng:
		want_g[g] = aimed and u.baim[g] != Vector3.INF and u.ammo[g] != 0 and (g == 0 or not authority or u.m1_ok)
		u.mech_spin_g[g] = move_toward(u.mech_spin_g[g], 1.0 if want_g[g] else 0.0, dt / (A10Guns.SPINUP if want_g[g] else A10Guns.SPINDOWN))
	u.mech_spin = maxf(u.mech_spin_g[0], u.mech_spin_g[1] if ng > 1 else 0.0)
	var f0 := u.mech_spin_g[0] >= 1.0 and want_g[0] and _mech_gun_firing(u, 0) and _t - u.mech_shot_t[0] < MECH_SHOT_WIN
	var f1 := ng > 1 and u.mech_spin_g[1] >= 1.0 and want_g[1] and _mech_gun_firing(u, 1) and _t - u.mech_shot_t[1] < MECH_SHOT_WIN
	var firing := f0 or f1
	if u.mech_log and int(_t) != int(_t - dt) and int(_t) % 2 == 0:
		LogBatch.out(("A10AI #%d at (%.0f, %.0f) " % [u.id, u.pos.x, u.pos.z]) + "t %.0f order %s speed %.1f hover %.2f spin %.2f near %.0f ammo %d/%d hp %.0f legs %s beta alive %d mass hits %d held %d yaw %.0f gun yaw %.0f pitch %.0f right %.0f / %.0f latched %d%s" % [_t, u.order, u.speed, u.mech_hover, u.mech_spin, u.near_d, u.ammo[0], u.ammo[1] if ng > 1 else 0, u.hp, u.leg_hp, _mech_alive(), u.mech_mass_hits, u.mech_held, rad_to_deg(u.yaw), rad_to_deg(u.turret), rad_to_deg(u.gun), rad_to_deg(u.mt1), rad_to_deg(u.mg1), u.latched, " DOWN" if u.downed else ""])
	# the wind, the roar, the whine
	if aimed and was < 0.05 and u.mech_wind.stream != null:
		u.mech_wind.pitch_scale = u.mech_wind.stream.get_length() / A10Guns.SPINUP
		u.mech_wind.play()
	if firing != u.mech_loop.playing and u.mech_loop.stream != null:
		if firing:
			u.mech_loop.volume_db = 6.0
			u.mech_loop.play(randf() * 2.0)
		else:
			u.mech_loop.stop()
	var running := u.mech_spin > 0.01
	if running != u.mech_whine.playing and u.mech_whine.stream != null:
		if running:
			u.mech_whine.play()
		else:
			u.mech_whine.stop()
	if running:
		u.mech_whine.pitch_scale = lerpf(A10Guns.WHINE_PITCH.x, A10Guns.WHINE_PITCH.y, u.mech_spin)
		u.mech_whine.volume_db = lerpf(A10Guns.WHINE_DB.x, A10Guns.WHINE_DB.y, sqrt(u.mech_spin)) - (A10Guns.WHINE_FIRE_DUCK if firing else 0.0)
	if ng > 1 and not dead:
		_mech_lay2(u, dt)
	if ng > 1:
		A10Guns.ai_pose(m, u.turret, u.gun, u.mech_spin_g[0], f0, dt, u.mt1, u.mg1, 1 if f1 else 0, u.mech_spin_g[1])
	else:
		A10Guns.ai_pose(m, u.turret, u.gun, u.mech_spin, firing, dt)
	_mech_audio(u)
	_a10_cam_tick(u, m)
	_mech_reload(u, m, dt, dead)
	for g in ng:
		if u.sw_t[g] > 0.0:
			if dead or u.ammo[g] == 0:
				u.sw_t[g] = 0.0
			else:
				u.sw_t[g] -= dt
				if u.mech_spin_g[g] >= 1.0:  # (it doesn't start across till the gun is speaking)
					u.sw_k[g] = minf(u.sw_k[g] + u.sw_rate[g] * dt, 1.0)
				elif want_g[g]:
					u.sw_t[g] += dt  # (winding up for it: the sweep waits; a rotary that can't take it (outside its arc) lets it run out)
				var sp := _sweep_at(u, g)
				u.baim[g] = sp
				u.akind[g] = u.sw_mass[g]
				if g == 0:
					u.aim = sp
					u.aim_w = 0
					_lay(u)
	if firing and Game.weapons != null and (Game.weapons as Weapons).fx != null:
		u.mech_puff -= dt
		if u.mech_puff <= 0.0:
			u.mech_puff = 0.09
			for g in ng:
				if f0 if g == 0 else f1:
					(Game.weapons as Weapons).fx.muzzle_puff(_muzzle(u, g), _mech_dir(u, g), 1.5)
	var hurt := u.hp != u.mech_hp_seen
	u.mech_hp_seen = u.hp
	var still := mech_lod and not hurt and not dead and u.speed < 0.05 and not u.mech_turning and u.mech_hover <= 0.01 and u.latched == 0 and not m.down_active() and not A10Reload.busy(m)
	u.mech_still_t = u.mech_still_t + dt if still else 0.0
	if not still:
		u.mech_posed0 = m.posed_t
	# (held only once it's really been posed standing there: far off at the start (the silhouette, never posed) it was held in its
	# unposed rest, feet together, and stayed so when you came close - the Developer 2026-11-20, LASERJAGD - HORDE's line A-10s:
	# "seemed like they hadn't loaded their pose fully", "look at the feet, they are together touching")
	m.pose_hold = u.mech_still_t > MECH_HOLD_T and m.posed_t - u.mech_posed0 > MECH_HOLD_T
	if dead:
		m.throttle = 0.0
		m.grounded = true
		# (knocked down in the air, still alive: it comes down as a wreck does; on every machine)
		if u.alive and (u.mech_hover > 0.0 or u.mech_lift > 0.0 or u.mech_sea or u.mech_vy < 0.0):
			_mech_drop(u, dt)
		return
	# turn the body only onto what's beyond both gun arcs, and then well inside the front one, so it isn't forever shuffling
	# (2026-11-14: only with nowhere to go. With a goal well off its facing the drive turns it in place first (want 0 past 80 degrees), and
	# this turned it back onto its target every tick: sent to the trucks or a hole with BETA in reach it never turned, never moved: stood
	# at the walkway's edge, or up on its units hovered 65 m over the wall for good)
	var mgoal := u.route[u.wi] if not u.route.is_empty() and u.wi < u.route.size() else u.dest
	var going := is_finite(mgoal.x) and Vector2(mgoal.x - u.pos.x, mgoal.z - u.pos.z).length() > 3.0 and not u.parked
	if u.aim != Vector3.INF and u.speed < 1.0 and not going and not A10Reload.busy(m):
		var to := Vector3(u.aim.x - u.pos.x, 0, u.aim.z - u.pos.z)
		if to.length() > 5.0:
			var want := atan2(-to.x, -to.z)
			var err := angle_difference(u.yaw, want)
			if u.mech_out and not u.mech_turning:
				u.mech_turning = true
				u.mech_turn_rear = absf(err) > deg_to_rad(MECH_REAR_TURN)
			if u.mech_turn_rear:
				err = angle_difference(u.yaw, want + PI)
			if u.mech_turning and absf(err) < (deg_to_rad(MECH_REAR_TOL) * 0.5 if u.mech_turn_rear else u.trav * 0.5):
				u.mech_turning = false
			if u.mech_turning:
				var dy := clampf(err, -u.turn_rate * dt, u.turn_rate * dt)
				u.yaw += dy
				m.stride += absf(dy) * MECH_TURN_STEP / 7.0  # (the feet step round the turn, as a pilot's: MechModel reads the turn off its own yaw)
				u.dirty = true
				u.hull_dirty = true
	# where to go: orders first; holding, it may walk up to BETA out of reach, within its leash, and back
	if u.order == "hold" and u.route.is_empty() and not A10Reload.busy(m):
		var rng: float = float(u.def["weapons"][0]["range"]) * u.rk
		var home_d := Vector2(u.pos.x - u.mech_home.x, u.pos.z - u.mech_home.z).length()
		u.mech_think -= dt
		if u.mech_think <= 0.0:
			u.mech_think = 2.0
			if u.near_d > rng and u.near_d < rng * 1.5 and home_d < u.mech_leash and u.mech_leash > 0.0 and ZoneFleet.pad_top(u.mech_home.x, u.mech_home.z) == -INF and (Terrain.deck == null or Terrain.deck.top_at(u.mech_home.x, u.mech_home.z) == -INF):  # (up on THE SEAWALL's walkway: it stays put, never walks off the edge)
				var tp := _threat_point(u.pos)
				if is_finite(tp.x):
					var dir := Vector3(tp.x - u.mech_home.x, 0, tp.z - u.mech_home.z).limit_length(u.mech_leash)
					if Terrain.water_depth(u.mech_home.x + dir.x, u.mech_home.z + dir.z) <= MECH_SEA_D:  # (never out over the sea: the deck's edge, the strand's)
						u.dest = u.mech_home + dir
						u.parked = false
			elif u.near_d > rng * 1.5 and home_d > 8.0:
				u.dest = u.mech_home
				u.parked = false
			elif u.near_d <= rng and u.speed > 0.1:
				u.dest = u.pos  # (in reach: stop and shoot)
	# legs for short moves, the units for long ones (a low slow hover, still far quicker than its legs)
	var goal := u.dest
	if not u.route.is_empty() and u.wi < u.route.size():
		goal = u.route[u.wi]
	var far := is_finite(goal.x) and Vector2(goal.x - u.pos.x, goal.z - u.pos.z).length() > MECH_HOVER_D and not firing
	# (an A-10 up on THE SEAWALL's walkway sent somewhere off it (the trucks' stand, a hole to cover): on its units, firing or not. On its legs
	# the edge rule (MECH_EDGE) stops it at the edge, and with BETA always in reach at the wall it stood there shooting till it died: 2026-11-14,
	# a10_0 sent to the stand at T+84 stood 24 s at the edge until the Heavy Laser-class burned it out)
	if not far and is_finite(goal.x) and Terrain.deck != null and Vector2(goal.x - u.pos.x, goal.z - u.pos.z).length() > MECH_EDGE * 2.0 \
			and Terrain.deck.top_at(u.pos.x, u.pos.z, u.pos.y) > -INF and Terrain.deck.top_at(goal.x, goal.z, u.pos.y) == -INF:
		far = true
	# Over the sea it can't put down: up on its units the whole way across (the Developer 2026-11-07: "they can fly over the
	# water in, land"), its guns quiet; off a pad's deck the same (the drop to the water is under it)
	u.mech_sea = Terrain.has_sea() and Terrain.water_depth(u.pos.x, u.pos.z) > MECH_SEA_D and ZoneFleet.pad_top(u.pos.x, u.pos.z) == -INF
	if u.mech_sea:
		far = true
	if u.mech_lift > 1.5:
		far = true  # (the Developer's playtest 2026-11-09: "it started walking before landingo n the wall": on its units till it's down)
	# ("this a10 is hovering in place": a post it can't reach (its truck gone, a ledge): it stays where it is and fights)
	u.mech_stuck = u.mech_stuck + dt if far and not u.mech_sea and u.speed < 2.0 and u.mech_lift <= 1.5 else 0.0
	if u.mech_stuck > MECH_STUCK_S:
		u.mech_stuck = 0.0
		u.dest = u.pos
		u.route = []
		u.mech_home = u.pos
		u.mech_redeploy = false
		far = false
	u.top = PilotMech.TSA_SPEED if far else PilotMech.TSA_RUN
	if u.speed < 0.5 and not far:
		u.top = PilotMech.TSA_RUN
	u.mech_hover = move_toward(u.mech_hover, 1.0 if far else 0.0, dt * 0.5)
	# (the Developer's playtest 2026-11-09: "floating through buildings whilst approaching": up over the roofs ahead of it)
	var lift_to := 0.0
	# how far it still has to go: to its route's end, then on to its place
	var togo := 0.0
	var lfrom := Vector2(u.pos.x, u.pos.z)
	if not u.route.is_empty() and u.wi < u.route.size():
		var lp: Vector3 = u.route[u.route.size() - 1]
		togo = lfrom.distance_to(Vector2(lp.x, lp.z))
		lfrom = Vector2(lp.x, lp.z)
	if is_finite(u.dest.x):
		togo += lfrom.distance_to(Vector2(u.dest.x, u.dest.z))
	if u.mech_hover > 0.02 and not u.mech_sea:
		# ("a10s still floating throuhg buildings": Props' roofs are only the landable flats: a proper height the whole way, down as it comes to the end)
		lift_to = MECH_CRUISE_LIFT * clampf((togo - 50.0) / 220.0, 0.0, 1.0)
	if u.mech_hover > 0.02 and Game.props != null:
		# (the roofs ahead only as far as it still has to go (the Developer's playtest 2026-11-28 #15: "the other just hovering in the air"):
		# come to its place in Shiomi's streets facing a block, the roof 35 or 80 m on held it up over the street for good - up there it was
		# "far" (mech_lift > 1.5), never "stuck" (that rule wants it down), its guns quiet (MECH_FIRE_LIFT))
		var lfw := Vector3(-sin(u.yaw), 0.0, -cos(u.yaw))
		var reach := INF if u.mech_sea else togo + 10.0
		for ld in [0.0, 35.0, 80.0]:
			if ld > reach:
				break
			var rf: float = Game.props.roof_at(u.pos.x + lfw.x * ld, u.pos.z + lfw.z * ld, 1.0e4)
			if rf > -INF:
				lift_to = maxf(lift_to, rf + 10.0 - u.pos.y)
		# (its place on a building's footprint: set down beside it instead, in the open, and hold there)
		if authority and togo < 10.0 and u.mech_lift > 1.5 and not u.mech_sea and (_tick + u.id) % 15 == 0 and Game.props.roof_at(u.pos.x, u.pos.z, 1.0e4) > -INF:
			var clear := _mech_clear_spot(u.pos)
			if is_finite(clear.x):
				u.dest = clear
				u.route = PackedVector3Array()
				u.mech_home = clear
				u.parked = false
				if u.mech_log:
					LogBatch.out("A10AI #%d its place is on a roof: down beside it at (%.0f, %.0f)" % [u.id, clear.x, clear.z])
	u.mech_lift = move_toward(u.mech_lift, lift_to, dt * (35.0 if lift_to > u.mech_lift else 14.0))
	u.accel = lerpf(float(u.def.get("accel", 3.0)), PilotMech.TSA_ACCEL * 0.5, u.mech_hover)
	m.grounded = u.mech_hover < 0.05
	m.throttle = 0.25 + 0.5 * u.mech_hover if u.mech_hover > 0.02 else 0.0
	m.thrust_dir = Vector3(0, 0.3, -clampf(u.speed / 30.0, 0.0, 1.0) * 0.6) * u.mech_hover
	if m.grounded:
		m.stride += u.speed * dt / 7.0
	u.dirty = true


## The thickest BETA in reach for a weapon with "prefer": "swarm": a coarse count over the BETA nearby; a Destroyer's crest facing it is left alone;
## a lone Tank-class far off, with friends about who can deal with it, is left to them (the rounds kept). Empty: nothing worth it.
func _mech_target(u: Unit, wd: Dictionary, w: int, rng: float) -> Dictionary:
	var n := _ap.size()
	if n == 0:
		return {}
	var held: Dictionary = _rec(u.wcur[w])
	if not held.is_empty() and Swarm.balive(held) and not Swarm.blatched(held) and Swarm.bpos(held).distance_to(u.pos) < rng and u.mech_keep[w] > 0.0:
		return held
	var look := mini(n, MECH_LOOK)
	var start := (u.id * 37 + _tick) % n
	var own := w == 1  # (the right rotary: away from the left's group, and ahead in its own arc)
	var hq := Hitch.ts()  # (--cpuprof: ally.mt.*, the thick-of-it pick's parts)
	# (WINGPICK: the walk and the thickest cell in one C++ pass, AllyPick.mech_walk; --swarm=gd: _mech_walk_gd)
	var mr: PackedFloat64Array
	if _apk != null:
		var oa := Vector3.INF
		var ob := Vector3.INF
		if own:
			oa = u.sw_a[0] if u.sw_t[0] > 0.0 else u.baim[0]
			ob = u.sw_b[0] if u.sw_t[0] > 0.0 else u.baim[0]
		mr = _apk.mech_walk(_ap, _ak, _ai, start, look, PackedVector3Array([u.pos, oa, ob, Vector3(-sin(u.yaw), 0.0, -cos(u.yaw))]),
			PackedFloat64Array([rng, 1.0 if own else 0.0, cos(u.trav), MECH_SPLIT_R * MECH_SPLIT_R, 1.0 if oa != Vector3.INF else 0.0]), _swarm)
	else:
		mr = _mech_walk_gd(u, w, rng, n)
	hq = Hitch.lap2("ally.mt.walk", hq)
	if mr[0] < 0.0:
		return {}
	var pick := int(mr[0])
	var group_n := int(mr[1])
	var near_i := int(mr[4])
	var near_d2 := mr[5]
	u.mech_thick[w] = group_n
	# what's practically on top of it first, whatever the numbers
	if near_d2 < MECH_CLOSE * MECH_CLOSE and group_n < MECH_THICK:
		pick = near_i
		u.mech_thick[w] = int(mr[6])
	# (a lone Tank- or Warrior-class is shot too, not left to friends: never idle with BETA in reach - the Developer 2026-11-14)
	# (no group here, only the odd Tank- or Warrior-class: a swarm in reach, or the group the left rotary is on, comes first: the callers go to them on {})
	if group_n < MECH_THICK and _ak[pick] <= 1 and u.latched == 0 and authority:
		if own and u.sw_t[0] > 0.0:
			return {}
		var swarm_at := _mass_aim(u, wd, MECH_MASS_MIN)
		if swarm_at != Vector3.INF and swarm_at.distance_to(u.pos) <= MECH_OPEN_R:
			Hitch.lap_s("ally.mt.mass", hq)
			return {}
	hq = Hitch.lap2("ally.mt.mass", hq)
	var c0: Dictionary = _ac[pick]
	if not Swarm.balive(c0):
		return {}
	u.tk[w] = _ak[pick]
	var cid: int = c0["id"]
	if cid != u.mech_los_id[w] or u.mech_los_ok[w] == 0:  # (unseen: asked again next think, or a lone one is never seen)
		u.mech_los_id[w] = cid
		u.mech_los_ok[w] = 1 if _sight(_muzzle(u, w), Swarm.bpos(c0) + Vector3(0, 1.5, 0), true) else 0
	var seen := u.mech_los_ok[w] == 1
	hq = Hitch.lap2("ally.mt.sight", hq)
	u.wcur[w] = cid if seen else -1
	u.mech_keep[w] = 1.2
	if u.mech_log and not seen:
		LogBatch.out("A10AI #%d no sight of %s at %.0f m: muzzle %s target %s" % [u.id, Swarm.bkind_or(c0, "?"), sqrt(near_d2), _muzzle(u, w), Swarm.bpos(c0)])
	if u.mech_log and seen:
		LogBatch.out("A10AI #%d %s rotary on the thick of it: %d in the cell at %.0f m, %d rounds left" % [u.id, ["left", "right"][w], int(mr[2]), sqrt(mr[3]), u.ammo[w]])
	if seen and authority and u.mech_thick[w] >= MECH_THICK:
		# a group: its spread side to side as it sees it, over the same look, and a sweep across it
		var cp: Vector3 = Swarm.bpos(c0)
		var fwd := Vector3(cp.x - u.pos.x, 0.0, cp.z - u.pos.z).normalized()
		var sd := Vector3(-fwd.z, 0.0, fwd.x)
		var lo := 0.0
		var hi := 0.0
		var dsum := 0.0
		var dn := 0
		var rr := MECH_SWEEP_R * MECH_SWEEP_R
		for k in look:
			var i := start + k
			if i >= n:
				i -= n
			var q := _ap[i] - cp
			q.y = 0.0
			if q.length_squared() > rr:
				continue
			var l := q.dot(sd)
			lo = minf(lo, l)
			hi = maxf(hi, l)
			dsum += q.dot(fwd)
			dn += 1
		_mech_sweep(u, w, cp, lo, hi, dsum / maxf(float(dn), 1.0) * 0.5, false)
	Hitch.lap_s("ally.mt.sweep", hq)
	return c0 if seen else {}


## _mech_target's walk of the cache in GDScript (WINGPICK's fallback): [the pick (-1: nothing in
## reach), its group's count, its cell's count, its distance squared, the nearest, its distance squared, its cell's count,
## the nearest crest, its distance squared, 1 with only crests in reach].
func _mech_walk_gd(u: Unit, w: int, rng: float, n: int) -> PackedFloat64Array:
	var counts := {}
	var groups := {}
	var look := mini(n, MECH_LOOK)
	var start := (u.id * 37 + _tick) % n
	var r2 := rng * rng
	var near_i := -1
	var near_d2 := INF
	var crest_i := -1
	var crest_d2 := INF
	# (the right rotary: away from the left's group, and ahead in its own arc)
	var own := w == 1
	var oa := Vector3.INF
	var ob := Vector3.INF
	if own:
		oa = u.sw_a[0] if u.sw_t[0] > 0.0 else u.baim[0]
		ob = u.sw_b[0] if u.sw_t[0] > 0.0 else u.baim[0]
	var afw := Vector3(-sin(u.yaw), 0.0, -cos(u.yaw))
	var acos := cos(u.trav)
	for k in look:
		var i := start + k
		if i >= n:
			i -= n
		var p := _ap[i]
		var dx := p.x - u.pos.x
		var dz := p.z - u.pos.z
		var d2 := dx * dx + dz * dz
		if d2 > r2:
			continue
		if own:
			if (dx * afw.x + dz * afw.z) < acos * sqrt(d2):
				continue
			if oa != Vector3.INF and _seg_d2(p, oa, ob) < MECH_SPLIT_R * MECH_SPLIT_R:
				continue
		var ki: int = _ak[i]
		if ki == 3 and Swarm.frontal(_ac[i], (p - u.pos).normalized()):
			if d2 < crest_d2:
				crest_d2 = d2
				crest_i = i
			continue  # (the crest: anything else first, but it's shot at rather than nothing)
		if d2 < near_d2:
			near_d2 = d2
			near_i = i
		var cell := int(floor(p.x / MECH_CELL)) * 65536 + int(floor(p.z / MECH_CELL))
		var gcell := int(floor(p.x / MECH_GROUP_CELL)) * 65536 + int(floor(p.z / MECH_GROUP_CELL))
		groups[gcell] = int(groups.get(gcell, 0)) + 1
		var e: Array = counts.get(cell, [0, -1, INF, gcell])
		e[0] += 1
		if d2 < float(e[2]):
			e[1] = i
			e[2] = d2
		counts[cell] = e
	var crest_only := false
	if counts.is_empty():
		if crest_i < 0:
			return PackedFloat64Array([-1.0])
		crest_only = true
		# (only Destroyer-class crests in reach: fire anyway, never sit idle - the Developer 2026-11-14)
		var cp := _ap[crest_i]
		var ccell := int(floor(cp.x / MECH_CELL)) * 65536 + int(floor(cp.z / MECH_CELL))
		counts[ccell] = [1, crest_i, crest_d2, 0]
		groups[0] = 1
		near_i = crest_i
		near_d2 = crest_d2
	var best: Array = []
	var bs := -1.0
	for c in counts.values():
		var sc := float(groups[c[3]]) + float(c[0]) * 0.1 + 0.05 * 40.0 / maxf(sqrt(float(c[2])), 40.0)  # (the biggest group, its thickest part, then nearer)
		if sc > bs:
			bs = sc
			best = c
	var near_n := 0
	if near_i >= 0:
		var np := _ap[near_i]
		near_n = int((counts.get(int(floor(np.x / MECH_CELL)) * 65536 + int(floor(np.z / MECH_CELL)), [0]) as Array)[0])
	return PackedFloat64Array([best[1], int(groups[best[3]]), best[0], best[2], near_i, near_d2, near_n, crest_i, crest_d2, 1.0 if crest_only else 0.0])


## Squared distance from p to the segment a-b, on the ground.
static func _seg_d2(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := Vector2(b.x - a.x, b.z - a.z)
	var ap := Vector2(p.x - a.x, p.z - a.z)
	var l2 := ab.length_squared()
	var t := clampf(ap.dot(ab) / l2, 0.0, 1.0) if l2 > 0.01 else 0.0
	return (ap - ab * t).length_squared()


## The nearest open ground round p (no building's footprint within MECH_CLEAR_R of it, not the sea), out to MECH_CLEAR_MAX m; INF none.
func _mech_clear_spot(p: Vector3) -> Vector3:
	var pr = Game.props
	if pr == null:
		return Vector3.INF
	var r := 15.0
	while r <= MECH_CLEAR_MAX:
		for k in 12:
			var a := TAU * k / 12.0
			var q := Vector3(p.x + cos(a) * r, 0.0, p.z + sin(a) * r)
			if Terrain.water_depth(q.x, q.z) > MECH_SEA_D:
				continue
			var ok := true
			for o: Vector2 in [Vector2.ZERO, Vector2(MECH_CLEAR_R, 0), Vector2(-MECH_CLEAR_R, 0), Vector2(0, MECH_CLEAR_R), Vector2(0, -MECH_CLEAR_R)]:
				if pr.roof_at(q.x + o.x, q.z + o.y, 1.0e4) > -INF:
					ok = false
					break
			if ok:
				q.y = _ground(q.x, q.z)
				return q
		r += 15.0
	return Vector3.INF


## THE RIGHT ROTARY's pick (think; MECH_PEEL_R / MECH_SPLIT_R / MECH_PAIR_D): a big one close, else a group of its own, else the left's with it.
func _mech_second(u: Unit, wd: Dictionary) -> void:
	# a big one close, its flank to us: this gun goes for it, the other keeps on the swarm
	var hi := _sc_heavy
	if hi >= 0 and _sc_heavy_d < MECH_PEEL_R and authority:
		var hc: Dictionary = _ac[hi]
		var hp := _ap[hi]
		if Swarm.balive(hc) and not Swarm.blatched(hc) and not (_ak[hi] == 3 and Swarm.frontal(hc, (hp - u.pos).normalized())) and _mech_arc_ok(u, hp):
			var cid: int = hc["id"]
			if cid != u.mech_los_id[1]:
				u.mech_los_id[1] = cid
				u.mech_los_ok[1] = 1 if _sight(_muzzle(u, 1), hp + Vector3(0, 1.5, 0), true) else 0
			if u.mech_los_ok[1] == 1:
				u.sw_t[1] = 0.0
				u.wcur[1] = cid
				u.tk[1] = _ak[hi]
				u.baim[1] = _lead(u, wd, hc)
				u.akind[1] = 0
				if u.mech_log and u.mech_peel != cid:
					u.mech_peel = cid
					LogBatch.out("A10AI #%d right rotary peels off for a %s at %.0f m" % [u.id, Swarm.bkind_or(hc, "?"), _sc_heavy_d])
				return
	if u.sw_t[1] > 0.0:
		u.baim[1] = _sweep_at(u, 1)  # (mid-sweep: _mech_tick walks it)
		u.akind[1] = u.sw_mass[1]
		return
	# a group of its own
	var c := _target_for(u, wd, 1)
	if not c.is_empty():
		if u.sw_t[1] > 0.0:
			u.baim[1] = _sweep_at(u, 1)
			u.akind[1] = u.sw_mass[1]
		else:
			u.baim[1] = _lead(u, wd, c)
			u.akind[1] = 0
		return
	# a formation of its own
	if authority:
		var oa := u.sw_a[0] if u.sw_t[0] > 0.0 else u.baim[0]
		var ob := u.sw_b[0] if u.sw_t[0] > 0.0 else u.baim[0]
		var mass := _mass_aim(u, wd, MECH_MASS_MIN, oa, ob, true)
		if mass != Vector3.INF and mass.distance_to(u.pos) <= MECH_OPEN_R:
			_mech_sweep(u, 1, mass, -MECH_SWEEP_MASS * 0.5, MECH_SWEEP_MASS * 0.5, 15.0, true)
			if u.sw_t[1] > 0.0:
				u.baim[1] = _sweep_at(u, 1)
				u.akind[1] = 1
				return
	# with the left: its line the other way round, a band deeper, over the time it has left; or its mark
	if u.sw_t[0] > 0.0 and authority:
		var mid := (u.sw_a[0] + u.sw_b[0]) * 0.5
		var fwd := Vector3(mid.x - u.pos.x, 0.0, mid.z - u.pos.z).normalized()
		u.sw_a[1] = u.sw_b[0] + fwd * MECH_PAIR_D
		u.sw_b[1] = u.sw_a[0] + fwd * MECH_PAIR_D
		u.sw_k[1] = u.sw_k[0]
		u.sw_t[1] = u.sw_t[0]
		u.sw_rate[1] = u.sw_rate[0]
		u.sw_mass[1] = u.sw_mass[0]
		u.tk[1] = u.tk[0]
		u.baim[1] = _sweep_at(u, 1)
		u.akind[1] = u.sw_mass[1]
		if u.mech_log:
			LogBatch.out("A10AI #%d right rotary crosses the left's sweep, %.0f m deeper" % [u.id, MECH_PAIR_D])
		return
	u.baim[1] = u.baim[0]
	u.akind[1] = u.akind[0]
	u.tk[1] = u.tk[0]


## A point inside the rotaries' arc ahead, as the body stands now.
func _mech_arc_ok(u: Unit, p: Vector3) -> bool:
	var to := u.xf.basis.inverse() * (p - u.xf * (u.kit.turret_at as Vector3))
	return absf(atan2(-to.x, -to.z)) <= u.trav


## The right rotary laid, each tick (host and clients alike, off its aim): ahead in its arc on its own mark, else it goes with the left
## (the swing over the shoulder, home), the same squaring-up below the swivel's floor as _aim_guns.
func _mech_lay2(u: Unit, dt: float) -> void:
	var wt := u.want_turret
	var wg := u.want_gun
	u.m1_ok = false
	if not authority:
		wt = u.net_t1  # (a client: where the host has it, bursts or not)
		wg = u.net_g1
	elif u.baim[1] != Vector3.INF:
		var to := u.xf.basis.inverse() * (u.baim[1] - u.xf * (u.kit.turret_at as Vector3))
		var ahead := atan2(-to.x, -to.z)
		if absf(ahead) <= u.trav + 0.02:
			var flat := Vector2(to.x, to.z).length()
			var tof := flat / float(u.def["weapons"][1].get("speed", BULLET))
			wt = clampf(ahead, -u.trav, u.trav)
			wg = clampf(atan2(to.y + 0.5 * GRAVITY * tof * tof, flat), -deg_to_rad(MECH_SWIVEL_DOWN), u.gmax)
			u.m1_ok = true
	var lim := -deg_to_rad(MECH_SWIVEL_DOWN)
	if wg < lim or u.mg1 < lim - 0.001:
		wt = 0.0
	if wg < lim and absf(u.mt1) > 0.01:
		wg = maxf(wg, lim)
	u.mwt1 = wt
	u.mwg1 = wg
	u.mt1 += clampf(angle_difference(u.mt1, wt), -u.tr_rate * dt, u.tr_rate * dt)
	u.mg1 += clampf(wg - u.mg1, -u.gun_rate * dt, u.gun_rate * dt)


func _mech_dir(u: Unit, g: int) -> Vector3:
	return -(_mech_basis(u, g) * Vector3.BACK).normalized()


## How far (rad) the mark `at` is off rotary g's barrel, the drop allowed for as the lay does.
func _mech_off(u: Unit, g: int, at: Vector3) -> float:
	var from := _muzzle(u, g)
	var flat := Vector2(at.x - from.x, at.z - from.z).length()
	var tof := flat / BULLET
	var dir := ((at - from).normalized() + Vector3(0, 0.5 * GRAVITY * tof * tof / maxf(flat, 1.0), 0)).normalized()
	return _mech_dir(u, g).angle_to(dir)


## Rotary g speaking now (a burst on, or the next one due and the trigger held).
func _mech_gun_firing(u: Unit, g: int) -> bool:
	return u.baim[g] != Vector3.INF and u.ammo[g] != 0 and (u.burst[g] > 0 or (u.cool[g] < 0.15 and _sustained(u, g, u.def["weapons"][g])))


func _mech_alive() -> int:
	var n := 0
	for b: Dictionary in _swarm.blobs:
		for c in b["creatures"]:
			if Swarm.balive(c):
				n += 1
	return n


## Someone nearby who can deal with a stray: another armed vehicle, or the pilot's machine.
func _mech_covered(u: Unit) -> bool:
	for o: Unit in vehicles:
		if o != u and o.alive and not o.downed and not o.def.get("weapons", []).is_empty() and o.pos.distance_squared_to(u.pos) < MECH_COVER_R * MECH_COVER_R:
			return true
	var w = Game.weapons
	if w != null and w.player != null and w.player.alive and (w.player.pos as Vector3).distance_squared_to(u.pos) < MECH_COVER_R * MECH_COVER_R:
		return true
	return false


func _walker_hit(u: Unit, amount: float, kind: String) -> void:
	var ld := 0.0
	match kind:
		"grappler":
			ld = amount
		"warrior":
			ld = amount * 0.5
		"ram", "ram_tank":
			if kind == "ram_tank" and u.def.get("tank_proof", false):
				return  # (the Developer 2026-11-07: "tank class cant topple it", "due to its weight")
			ld = amount
		"gnaw":
			# (the Developer 2026-11-07: "let tank class jump on it to max slots that just doesnt knock it over like normal TSF, they chew and
			# damage bits gradually": the pile never bowls it over, but they eat into its legs, slowly; a leg chewed through and it goes down)
			ld = amount * (0.25 if u.def.get("tank_proof", false) else 0.6)
		"destroyer", "destroyer_clip":
			# (the Developer 2026-11-04: "destroyer charge should one shot it into a knock down state, not fully destroyed
			# it can maybe get back up but its in big trouble"; "head on forcing destroyer to a stop, or a sideways glance
			# knocking it over and destroyer continues on": either way it goes over: onto its back head on (the
			# Destroyer stopped: Swarm._nx_d_hit), onto a side from a glancing one)
			if u.def.get("tank_proof", false):
				# (the A-10: the Developer 2026-11-07: "full speed destroyer should knock him over and not 1 shot but leave too damaged to do
				# anything else": square on at full tilt (Swarm._nx_d_hit), over onto its back and finished, guns silent, alive till the BETA
				# finish it; a glancing or slower one it takes standing, as a heavy blow)
				# (the A-6 the same, heavier now (the Developer 2026-11-14: "lore says its tall", "this dude is probably a lot heavier"): a
				# square charge at full tilt still throws it on its back, but it can get up; a glancing or slower one it takes standing, the
				# blow tearing at a leg (the scrape's sparks, plating and gouge: _walker_scrape))
				if kind == "destroyer" and not u.downed:
					if u.def.has("mech"):
						u.mech_wrecked = true
					_walker_knock(u, 0.0)
				elif kind == "destroyer_clip" and not u.downed and not u.def.has("mech"):
					var a := randf() * TAU
					var to := Vector3(cos(a), 0.0, sin(a))
					_walker_scrape(u, u.pos + to * 10.0, Vector3(-to.z, 0.0, to.x) * 14.0)
				return
			if not u.downed:
				_walker_knock(u, 0.0)  # (always onto its back: the Developer 2026-11-04 "re knockdowns only have it go backwards")
			return
	if ld <= 0.0 or u.downed:
		return
	var leg := randi() % 2
	if randf() < 0.6:
		leg = 0 if u.leg_hp.x < u.leg_hp.y else 1
	u.leg_hp[leg] -= ld
	if u.leg_hp[leg] <= 0.0:
		u.leg_hp[leg] = 0.0
		_walker_fall(u, leg)


## Knocked flat (a Destroyer's charge): down like a fall, but it may get up again (side 0: onto its back).
func _walker_knock(u: Unit, side: float) -> void:
	if u.downed:
		return
	_walker_fall(u, 1 if side > 0.0 else 0, "ram")
	u.down_side = side
	u.knocked = true
	for ap in u.walk_ap:
		if ap and u.anim_down:
			ap.play("knock_back" if side == 0.0 else ("knock_side_l" if side > 0.0 else "knock_side_r"), 0.05)  # (".L": the hull's +x)
			ap.queue("lie_back")
	var sd := u.xf.basis.z if side == 0.0 else u.xf.basis.x * side
	sd.y = 0.0
	u.shove_dir = sd.normalized()
	# The blow: sparks and torn plating off where it struck, dust blasted out round its feet, the crunch.
	var hit := u.pos + Vector3(0, 13.0, 0) - u.shove_dir * 6.0
	for i in 14:
		_glow.emit(hit + Vector3(randf_range(-3, 3), randf_range(-4, 4), randf_range(-3, 3)), _t, randf_range(0.1, 0.3), 1.0, 3.0, Color(1.0, 0.8, 0.45, 1.0))
	for i in 5:
		_smoke.emit(hit + Vector3(randf_range(-2, 2), randf_range(-3, 3), randf_range(-2, 2)), _t, 3.0, 3.0, 9.0, Color(0.3, 0.29, 0.28, 0.55))
	for i in 10:
		var a := TAU * i / 10.0
		_smoke.emit(u.pos + Vector3(cos(a) * 7.0, 1.0, sin(a) * 7.0), _t, 4.0, 4.0, 13.0, Color(0.52, 0.46, 0.36, 0.6))
	if Game.player != null and Game.sfx != null and not _mute_audio:
		var dd := u.pos.distance_to(Game.player.pos)
		Game.sfx.play("crush_metal", 8.0, 0.05, dd, 0.75, 300.0)
		Game.sfx.play("g_slam_hit", 6.0, 0.05, dd, 0.6, 300.0)
	_walker_jolt(u, 0.6)
	if _prof_on:
		LogBatch.out("ALLY KNOCKED DOWN #%d %s (%s) at %s, t %.1f, hp %.0f" % [u.id, u.type, "head on" if side == 0.0 else "a glancing charge", u.pos.round(), _t, u.hp])


## A pilot near a walker going down feels it (the cockpit shaken, by distance: out to ~300 m).
func _walker_jolt(u: Unit, strength: float) -> void:
	var ck = Game.gun_audio.cockpit if Game.gun_audio else null
	if ck == null or Game.player == null:
		return
	var k := clampf(1.0 - u.pos.distance_to(Game.player.pos) / 300.0, 0.0, 1.0)
	if k > 0.0:
		ck.jolt(strength * k * k)


## Back on its feet (knocked down, both legs still under it): the fall reversed, then walking and firing again.
func _walker_getup(u: Unit) -> void:
	u.knocked = false
	if u.mech_vy < 0.0:  # (a client told to get up before its own fall has landed)
		u.mech_vy = 0.0
		u.pos.y = _ground(u.pos.x, u.pos.z)
		u.sim_pos = u.pos
	if u.def.has("mech") and is_instance_valid(u.walker):
		(u.walker as MechModel).fallen = false  # (its get-up)
	u.down_t = -RISE_T  # (negative: rising; _walker_legs counts it up to 0)
	for ap in u.walk_ap:
		if ap and u.anim_down:
			ap.speed_scale = 1.0
			ap.play("getup_back", 0.3)
	if _prof_on:
		LogBatch.out("ALLY GETS UP #%d %s at %s, t %.1f, hp %.0f" % [u.id, u.type, u.pos.round(), _t, u.hp])


func _walker_fall(u: Unit, leg: int, why := "legs") -> void:
	if u.downed:
		u.knocked = false  # (already down: a leg gone too, it won't get up)
		if u.def.has("mech") and is_instance_valid(u.walker):
			(u.walker as MechModel).down_lethal = true
		return
	if u.def.has("mech"):
		_mech_fall(u, why, leg, why == "legs" or u.mech_wrecked)
	u.downed = true
	u.down_t = 0.0
	u.down_side = -1.0 if leg == 0 else 1.0
	u.top = 0.0
	u.speed = 0.0
	u.vel = Vector3.ZERO
	u.burst.fill(0)
	u.route = PackedVector3Array()
	u.turret = 0.0  # (the torso's twist let go: the animation has it)
	u.gun = 0.0
	for a in u.walk_aim:
		a.yaw = 0.0
		a.pitch = 0.0
	for ap in u.walk_ap:
		if ap == null:
			continue
		if u.anim_down:
			ap.speed_scale = 1.0
			ap.play("fall_r" if leg == 0 else "fall_l", 0.15)  # (the model's ".R" side is the hull's -x: leg 0)
		else:
			ap.pause()
	if _prof_on:
		LogBatch.out("ALLY FALLS #%d %s (its %s leg) at %s, t %.1f, hp %.0f" % [u.id, u.type, "left" if leg == 0 else "right", u.pos.round(), _t, u.hp])


## The A-10 going over on its own model's knock-down poses (the Developer 2026-11-07: "give it knock over anims for when legs go or its killed
## etc"): "legs" (a leg chewed or clawed through: onto a knee, over onto that side), "ram" (a Destroyer: thrown onto its back), "blow" (killed
## standing). lethal: it never gets up (struggles now and then).
func _mech_fall(u: Unit, why: String, leg: int, lethal: bool) -> void:
	var m := u.walker as MechModel
	if m == null or not is_instance_valid(m) or m.fallen:
		return
	m.fall_kind = why
	m.fall_from = Vector3(-6.0 if leg == 1 else 6.0, 8.0, 0.0) if why == "legs" else Vector3.ZERO  # (from the far side: over onto the broken leg's)
	m.down_lethal = lethal
	m.fallen = true


## Getting up: the lying pose eased back to standing (down_t -FALL_T x 1.4 .. 0).
func _walker_rise_xf(u: Unit, x: Transform3D) -> Transform3D:
	var k := clampf(-u.down_t / RISE_T, 0.0, 1.0)
	var a := deg_to_rad(FALL_DEG) * (k * k * (3.0 - 2.0 * k))
	if u.down_side == 0.0:
		var pb := Vector3(0.0, 0.0, 3.5)
		return x * Transform3D(Basis.IDENTITY, pb) * Transform3D(Basis(Vector3.RIGHT, a), -pb)
	var piv := Vector3(u.down_side * 4.6, 0.0, 0.0)
	return x * Transform3D(Basis.IDENTITY, piv) * Transform3D(Basis(Vector3.BACK, -u.down_side * a), -piv)


## A dead A-10 comes down (Discord 12-20, list item 18: "heavy support TSF wreck floats above the ground" on HIVE BEACH). Killed
## on its units, its hover and its lift over the roofs (MECH_CRUISE_LIFT, up to 65 m on a long move) were held where they were
## (_mech_tick stops at a death), and over the sea it sat on the surface: the wreck hung there. It falls now, onto the ground
## under it (a deck, a pad, the seabed), and lands with a thud and a wall of dust. One knocked down alive comes down the same
## way (_mech_tick); mech_vy keeps the fall's speed through a death half way down (_destroy zeroes vel).
func _mech_drop(u: Unit, dt: float) -> void:
	var y := u.pos.y + PilotMech.HOVER_HEIGHT * 1.5 * u.mech_hover + u.mech_lift
	u.mech_hover = 0.0
	u.mech_lift = 0.0
	u.mech_sea = false
	u.mech_vy -= GRAVITY * dt
	y += u.mech_vy * dt
	var g := _ground(u.pos.x, u.pos.z)
	if y <= g:
		y = g
		var hit := -u.mech_vy
		u.mech_vy = 0.0
		if hit > 4.0:
			for i in 6:
				_smoke.emit(Vector3(u.pos.x + randf_range(-8, 8), g + 1.0, u.pos.z + randf_range(-8, 8)), _t, 6.0, 5.0, 16.0, Color(0.5, 0.44, 0.34, 0.6))
			if Game.player != null and Game.sfx != null and not _mute_audio:
				Game.sfx.play("crash_impact", 6.0, 0.05, u.pos.distance_to(Game.player.pos), 0.7, 260.0)
	u.pos.y = y
	u.sim_pos = u.pos
	u.hull_dirty = true
	_place(u)


## The fall's motion, its landing, the smoke from a damaged leg (every machine).
func _walker_legs(u: Unit, dt: float) -> void:
	if u.knocked and u.down_t >= FALL_T:
		u.down_t += dt  # (every machine: the bounce's clock; the host decides the getting up)
		if authority and u.down_t >= FALL_T + GETUP_S and u.leg_hp.x > 0.0 and u.leg_hp.y > 0.0 and not u.mech_wrecked and u.mech_vy >= 0.0:
			_walker_getup(u)
	if u.downed and u.down_t < 0.0:  # (not -0.001: at 60 steps a second it stopped a rounding error short of 0, up but "downed" for good)
		# Rising: down_t from -FALL_T x 1.4 up to 0 (the pose: the fall's at k = -down_t / 1.4).
		u.down_t = minf(u.down_t + dt, 0.0)
		u.dirty = true
		if u.down_t >= 0.0:
			u.down_t = -1.0
			u.downed = false
			u.top = float(u.def.get("speed", 1.5))
			for ap in u.walk_ap:
				if ap and ap.active:
					ap.play("idle")
	if u.knocked and u.down_t >= FALL_T and u.down_t - FALL_T < 0.5:
		u.dirty = true  # (the bounce: _walker_place)
	if u.down_t >= 0.0 and u.down_t < FALL_T:
		var d0 := u.down_t
		u.down_t += dt * (FALL_T / KNOCK_T if u.knocked else 1.0)
		u.dirty = true
		if u.knocked and authority:
			# Flung: SHOVE m along the charge, eased out.
			var e0 := 1.0 - pow(1.0 - clampf(d0 / FALL_T, 0.0, 1.0), 2.0)
			var e1 := 1.0 - pow(1.0 - clampf(u.down_t / FALL_T, 0.0, 1.0), 2.0)
			var np := u.pos + u.shove_dir * SHOVE * (e1 - e0)
			np.y = _ground(np.x, np.z)
			if u.mech_vy < 0.0:
				np.y = maxf(np.y, u.pos.y)  # (still falling: the shove is flat)
			u.pos = np
			u.sim_pos = np
			u.hull_dirty = true
		if u.down_t >= FALL_T and u.mech_vy >= 0.0:  # (still in the air: _mech_drop's thud when it lands)
			if u.knocked:
				_walker_jolt(u, 0.9)
			# Down: the ground shakes, a wall of dust along it.
			var side := u.xf.basis * Vector3(u.down_side, 0, 0)
			for i in 9:
				var q := u.pos + side * (3.0 + i * 2.6) + Vector3(randf_range(-3, 3), 1.0, randf_range(-3, 3))
				_smoke.emit(q, _t, 6.0, 5.0, 16.0, Color(0.5, 0.44, 0.34, 0.6))
			if Game.player != null and Game.sfx != null and not _mute_audio:
				Game.sfx.play("crash_impact", 6.0, 0.05, u.pos.distance_to(Game.player.pos), 0.7, 260.0)
	if not authority or u.leg_hp == Vector2.ZERO and not u.downed:
		return
	u.leg_fx_t -= dt
	if u.leg_fx_t > 0.0:
		return
	u.leg_fx_t = 0.5
	var full := float(u.def.get("leg_hp", 1.0))
	for leg in 2:
		var f: float = u.leg_hp[leg] / full
		if f > 0.5 or u.downed:
			continue
		var kp: Vector3 = u.xf * (KNEE[leg] as Vector3)
		_smoke.emit(kp, _t, 5.0, 1.5, 6.0, Color(0.18, 0.17, 0.16, 0.5))
		if f < 0.25:
			_glow.emit(kp + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)), _t, 0.15, 0.6, 1.4, Color(1.0, 0.75, 0.35, 1.0))


func _walker_scrapes() -> void:
	if _hurt_test >= 0.0 or (_scrape_test >= 0.0 and _t >= _scrape_test):
		for u in vehicles:
			if u.alive and u.walker and not u.def.has("mech"):
				if _hurt_test >= 0.0:
					u.hp = u.hp_max * (1.0 - _hurt_test)
				elif _scrape_test >= 0.0:
					_walker_scrape(u, u.pos + u.xf.basis.x * 9.0, -u.xf.basis.z * 14.0)
					_scrape_test = -1.0
		_hurt_test = -1.0
	for u in vehicles:
		if not u.alive or not u.walker or u.def.has("mech") or not u.def.has("leg_hp"):
			continue
		if _t - u.scrape_t < 1.5 or _t - u.dhit_t < 2.5:
			continue  # (one scrape a pass; never on top of a real charge)
		# (the Developer 2026-11-08: "why does one destroyer still just bounce off and do nothing to the mech": the swarm holds a Destroyer
		# off at its solid_r + 0.7 x its 12 m radius, ~15 m, and the scrape looked inside 12.5 m: one sliding off its side never counted)
		var r := u.solid_r + float(Swarm._RADIUS["destroyer"]) * 0.7 + SCRAPE_R
		for j in _ac.size():
			if _ak[j] != 3:
				continue
			var p: Vector3 = _ap[j]
			var dx := p.x - u.pos.x
			var dz := p.z - u.pos.z
			if dx * dx + dz * dz > r * r:
				continue
			var v: Vector3 = _cvel[int(_ac[j]["id"])]
			if Vector2(v.x, v.z).length() < SCRAPE_V:
				continue
			_walker_scrape(u, p, v)
			break


func _walker_scrape(u: Unit, p: Vector3, v: Vector3) -> void:
	u.scrape_t = _t
	u.hit_t = _t
	u.contact_t = _t
	var to := Vector3(p.x - u.pos.x, 0.0, p.z - u.pos.z).normalized()
	var at := u.pos + to * 7.0 + Vector3(0.0, randf_range(5.0, 10.0), 0.0)  # (on its armour's face, not inside it: the hull hides them)
	var pass_ := Vector3(v.x, 0.0, v.z)
	for i in 22:  # (sparks: thrown out along its run and off the plate, falling)
		var sv := pass_ * randf_range(0.3, 0.8) + (to + Vector3(randf_range(-0.9, 0.9), randf_range(0.0, 1.2), randf_range(-0.9, 0.9))) * randf_range(5.0, 15.0)
		_glow.emit(at + Vector3(randf_range(-1.5, 1.5), randf_range(-2.0, 2.0), randf_range(-1.5, 1.5)), _t, randf_range(0.3, 0.7), 0.9, 0.3, Color(1.0, 0.75, 0.35, 1.0), sv)
	for i in 5:  # (the hot flash of the strike)
		_glow.emit(at + Vector3(randf_range(-1.5, 1.5), randf_range(-2.0, 2.0), randf_range(-1.5, 1.5)), _t, randf_range(0.08, 0.18), 1.0, 2.6, Color(1.0, 0.85, 0.55, 1.0))
	for i in 8:  # (torn plating: dark flakes flung off)
		_smoke.emit(at + Vector3(randf_range(-1.0, 1.0), randf_range(-1.5, 1.5), randf_range(-1.0, 1.0)), _t, randf_range(0.6, 1.1), 0.5, 0.35, Color(0.12, 0.12, 0.13, 0.95), (to + Vector3(randf_range(-0.7, 0.7), randf_range(0.2, 1.0), randf_range(-0.7, 0.7))) * randf_range(4.0, 9.0) + pass_ * 0.4)
	for i in 4:
		_smoke.emit(at + Vector3(randf_range(-2.0, 2.0), randf_range(-2.0, 2.0), randf_range(-2.0, 2.0)), _t, 3.0, 2.0, 7.0, Color(0.3, 0.29, 0.28, 0.5), pass_ * 0.3)
	if Game.player != null and Game.sfx != null and not _mute_audio:
		var dd := u.pos.distance_to(Game.player.pos)
		Game.sfx.play("crush_metal", 5.0, 0.08, dd, 0.9, 260.0)
	_walker_jolt(u, 0.3)
	if _prof_on:
		LogBatch.out("ALLY SCRAPED #%d %s by a Destroyer at %.1f m/s, t %.1f, hp %.0f" % [u.id, u.type, pass_.length(), _t, u.hp])
	if authority:
		_walker_hit(u, SCRAPE_LEG, "ram")  # (into a leg: the weaker one more often)
		u.hp -= SCRAPE_HP
		if u.hp <= 0.0:
			_destroy(u, "destroyer_clip")


## Its wear (the Developer 2026-11-07: "damage textures, sparking"): the armour scorched and scraped bare as it's hurt (A6Livery.set_damage:
## its body's hp, or its worse leg's), and past 45% sparks spitting off the torso and arms now and then, more often the worse it is; past
## 70% smoke too. Sent to the shader on a change only; the sparks and smoke up close only, standing.
func _walker_wear(u: Unit, dt: float) -> void:
	if u.def.has("mech") or not u.alive or u.walker == null:
		return
	var d := clampf(1.0 - u.hp / maxf(u.hp_max, 1.0), 0.0, 1.0)
	if u.leg_hp != Vector2.ZERO and u.def.has("leg_hp"):
		d = maxf(d, (1.0 - minf(u.leg_hp.x, u.leg_hp.y) / float(u.def["leg_hp"])) * 0.6)
	if absf(d - u.dmg_sent) > 0.02 or (d == 0.0 and u.dmg_sent != 0.0):
		u.dmg_sent = d
		A6Livery.set_damage(u.walker, d)
		if u.walker_far:
			A6Livery.set_damage(u.walker_far, d)
	if d < 0.45 or u.far or u.under or u.downed:
		return
	u.dfx_t -= dt
	if u.dfx_t > 0.0:
		return
	u.dfx_t = lerpf(1.6, 0.35, clampf((d - 0.45) / 0.45, 0.0, 1.0)) * randf_range(0.6, 1.4)
	var q: Vector3 = u.xf * (WEAR_AT[randi() % WEAR_AT.size()] as Vector3)
	var out := Vector3(q.x - u.pos.x, 0.0, q.z - u.pos.z)  # (out from its middle: the spark starts on the plate, not in it)
	out = out.normalized() if out.length_squared() > 0.01 else -u.xf.basis.z
	q += out * 1.8
	out += Vector3(0.0, 0.4, 0.0)
	for i in randi_range(4, 9):
		_glow.emit(q, _t, randf_range(0.25, 0.6), 0.7, 0.2, Color(1.0, 0.8, 0.45, 1.0), u.vel + (out + Vector3(randf_range(-0.6, 0.6), randf_range(-0.3, 0.6), randf_range(-0.6, 0.6))) * randf_range(3.0, 9.0))
	_glow.emit(q, _t, 0.1, 0.8, 2.0, Color(0.75, 0.85, 1.0, 1.0))  # (the short's blue-white blink)
	if d > 0.7:
		_smoke.emit(q, _t, 4.0, 1.5, 6.0, Color(0.16, 0.15, 0.14, 0.45), u.vel)


## Its barrels cool ("heat_cool" /s) and show it (sent to the shader on a change only).
func _walker_heat(u: Unit, dt: float) -> void:
	if u.def.has("mech"):
		_mech_tick(u, dt)
		return
	if u.walk_heat == Vector2.ZERO and u.heat_sent == Vector2.ZERO:
		return
	var cool := float(u.def.get("heat_cool", 0.06)) * dt
	u.walk_heat = Vector2(maxf(u.walk_heat.x - cool, 0.0), maxf(u.walk_heat.y - cool, 0.0))
	var show := u.walk_heat.clamp(Vector2.ZERO, Vector2.ONE)
	var dh := (show - u.heat_sent).abs()
	if maxf(dh.x, dh.y) > 0.01 or (show == Vector2.ZERO and u.heat_sent != Vector2.ZERO):
		u.heat_sent = show
		A6Livery.set_heat(u.walker, show.x, show.y)
		if u.walker_far:
			A6Livery.set_heat(u.walker_far, show.x, show.y)
	_walker_smoke(u, dt)


## The hot barrels smoke (the Developer 2026-11-07: "yes add the smoke and glow"; as the Type-87's and the A-10's): past about a third
## of the way to red hot each set of barrels trails grey wisps off one barrel at a time, thicker as it heats, and on until it's cooled,
## firing or not; past 0.7 a dull orange halo at the muzzle, so the heat reads from a distance. Up close only (its near model), not on
## its side or under the sea. Every machine, from its own replayed rounds. A wisp a barrel set every 0.1-0.4 s (the shared ring).
func _walker_smoke(u: Unit, dt: float) -> void:
	if u.far or u.downed or u.under:
		return
	for w: Dictionary in u.def["weapons"]:
		if not w.has("heat") or not w.has("_at"):
			continue
		var g := int(w["heat"][0])
		var h: float = u.walk_heat[g]
		if h < 0.3:
			continue
		u.heat_puff[g] -= dt
		if u.heat_puff[g] > 0.0:
			continue
		var k := clampf((h - 0.3) / 0.7, 0.0, 1.0)
		u.heat_puff[g] = lerpf(0.4, 0.1, k) * randf_range(0.8, 1.2)
		var at: PackedVector3Array = w["_at"]
		var mi := randi() % at.size()
		var m: Vector3 = at[mi]
		var big := 1.5 if g == 0 else 1.0  # (the 57 mm's barrels against the 36 mm's)
		var s0 := lerpf(0.35, 0.8, k) * big
		var mw := u.gxf * m
		if not u.walk_aim.is_empty():
			var now := _mount_now(u, w)
			if now.size() == at.size():
				mw = now[mi]  # (on the arms or the pods as they're drawn: A6Aim)
		# (at the muzzle, carried along with the machine for a moment: on a walk it used to stream straight back off the barrels)
		_smoke.emit(mw + u.gxf.basis * Vector3(randf_range(-0.12, 0.12), 0.15, randf_range(-0.3, 0.1)), _t, randf_range(2.2, 3.6), s0, s0 * 3.5, Color(0.6, 0.59, 0.57, lerpf(0.16, 0.42, k)), u.vel)
		if h > 0.7 and _t - u.fired_t[g] < 3.0:  # (the Developer 2026-11-07: "red hot barrels but dont seem to be firing": the halo only while the guns really are)
			_glow.emit(mw, _t, 0.3, 0.3 * big, 0.8 * big, Color(1.0, 0.4, 0.08, 0.55))


## Walk or idle by its speed (the walk's pace scaled to its own: "walk_speed" m/s, the cycle's); swimming, the legs
## trail (idle, slowed).
func _walker_anim(u: Unit) -> void:
	if u.downed:
		return  # (falling, lying, getting up: those animations run as set)
	var walking := u.speed > 0.08 and u.swim_k < 0.4
	var want := "walk" if walking else "idle"
	var sc := clampf(u.speed / float(u.def.get("walk_speed", 2.0)), 0.4, 1.5) if walking else (0.5 if u.swim_k >= 0.4 else 1.0)
	for ap in u.walk_ap:
		if ap == null or not ap.active:
			continue
		if ap.current_animation != want:
			ap.play(want, 0.8)
		ap.speed_scale = sc


## AN AMPHIBIOUS WALKER (a def's "swim_speed": the A-6 Intruder; the Developer 2026-11-04: "give them simulated swimming
## / jet behavior when underwater so they can move a bit faster"): deeper than "swim_depth" m it swims on its hydrojets at
## "swim_speed" ("swim_accel"), pitched forward ("swim_pitch" deg about "swim_hip"), its legs trailing; ashore its
## walking pace again. Its guns are silent while its torso is under. The water shows it: a boil of foam over it as it
## runs shallow, spray where its body breaks the surface, a wake behind. The host sets the pace; every machine poses
## and draws it from its own depth and speed.
func _walker_water(u: Unit, dt: float) -> void:
	var sw := float(u.def.get("swim_speed", 0.0))
	if sw <= 0.0 or not Terrain.has_sea():
		return
	var sea: float = Terrain.sea_level
	var depth := Terrain.water_depth(u.pos.x, u.pos.z)
	var swim := depth > float(u.def.get("swim_depth", 6.0))
	if authority and u.top > 0.0:
		u.top = sw if swim else float(u.def.get("speed", 1.5))
		u.accel = float(u.def.get("swim_accel", 1.2)) if swim else float(u.def.get("accel", 2.0))
	var want := clampf((depth - float(u.def.get("swim_depth", 6.0))) / 6.0, 0.0, 1.0) * clampf(u.speed / 3.0, 0.0, 1.0)
	var k := move_toward(u.swim_k, want, dt * 0.5)
	if absf(k - u.swim_k) > 0.0005:
		u.swim_k = k
		u.dirty = true
	var torso := (u.xf * (u.kit.turret_at as Vector3)).y
	var was := u.under
	u.under = torso < sea + 1.0
	if was and not u.under:
		LogBatch.out("ALLIES %.1f %s #%d surfaces at (%.0f, %.0f), %.1f m deep" % [_t, u.type, u.id, u.pos.x, u.pos.z, depth])
	# The water: nothing to draw from a hull wholly on land or lying still deep down.
	var top := u.pos.y + float(u.def.get("height", 25.0)) * (1.0 - 0.4 * u.swim_k)
	if depth <= 0.3 or u.pos.y > sea or (top < sea - 12.0) or u.speed < 0.3:
		return
	u.swim_fx -= dt
	if u.swim_fx > 0.0:
		return
	u.swim_fx = 0.12 if top > sea else 0.25
	var fwd := -u.xf.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var side := Vector3(-fwd.z, 0, fwd.x)
	var foam := Color(0.88, 0.93, 0.96, 0.55)
	if top > sea:
		# breaking the surface: spray round the body at the waterline, a wake off its back
		var a := randf() * TAU
		var r := u.radius * 0.7
		_smoke.emit(Vector3(u.pos.x, sea + 0.8, u.pos.z) + fwd * cos(a) * r + side * sin(a) * r, _t, 2.2, 3.0, 10.0, foam)
		_smoke.emit(Vector3(u.pos.x, sea + 0.4, u.pos.z) - fwd * (u.radius + randf() * 6.0) + side * randf_range(-3.0, 3.0), _t, 5.0, 4.0, 12.0, Color(foam, 0.4))
	else:
		# running shallow on its jets: the water boiling white over it, a streak of foam behind
		_smoke.emit(Vector3(u.pos.x, sea + 0.3, u.pos.z) + side * randf_range(-4.0, 4.0), _t, 4.0, 5.0, 14.0, Color(foam, 0.35))
		_smoke.emit(Vector3(u.pos.x, sea + 0.3, u.pos.z) - fwd * randf_range(8.0, 22.0), _t, 6.0, 4.0, 10.0, Color(foam, 0.25))


func _walker_lod(u: Unit, cam: Vector3) -> void:
	if u.def.has("mech"):
		var d := cam.distance_to(u.pos)
		var z = Game.zoom
		if z != null and z.shown:
			d /= maxf(float(z.magnification()), 1.0)  # (through the zoom it's as near as it looks)
		var h1 := -10.0 if u.mech_tier >= 1 else 10.0  # (hysteresis: out past the line + 10 m, back inside it - 10 m)
		var h2 := -10.0 if u.mech_tier >= 2 else 10.0
		u.mech_tier = (2 if d > MechModel.lod_far + h2 else (1 if d > MECH_CHEAP_D + h1 else 0)) if mech_lod else 0
		return
	if u.walker_far == null:
		return
	var want := cam.distance_to(u.pos) > WALKER_FAR_D + (-FAR_HYST if u.far else 0.0)
	if want == u.far:
		return
	u.far = want
	u.walker.visible = not want
	u.walker_far.visible = want
	if u.walk_ap.size() > 1:
		if u.walk_ap[0]:
			u.walk_ap[0].active = not want and u.alive
		if u.walk_ap[1]:
			u.walk_ap[1].active = want and u.alive
		var on := u.walk_ap[1 if want else 0]
		var off := u.walk_ap[0 if want else 1]
		if on and off and off.current_animation != "":
			on.play(off.current_animation)
			on.seek(off.current_animation_position, true)


func _walker_wreck(u: Unit) -> void:
	if u.def.has("mech"):
		_mech_tick(u, 0.0)
		if not u.downed:
			_mech_fall(u, "blow", 0, true)
		(u.walker as MechModel).wreck(false)
		_walker_place(u)
		return
	for ap in u.walk_ap:
		if ap:
			ap.active = false
	A6Livery.apply(u.walker, "burnt", false)
	if u.walker_far:
		A6Livery.apply(u.walker_far, "burnt", true)
	_walker_place(u)


func _add_figure(owner: int, loc: Vector3, part: int, pose: int, yaw: float) -> void:
	var i := _fu.size()
	_fu.append(owner)
	_floc.append(loc)
	_fpart.append(part)
	_fpose.append(pose)
	_fyaw.append(yaw)
	_fph.append(randf() * TAU)
	_fshow.append(255 if _squad_draw != null else 0)
	_falive.append(1)
	_fgo.append(loc)
	_fturn.append(1)
	_figure_xf.append(HIDDEN)
	if _squad_draw != null and part == 2:
		return
	_mounted_dirty = true
	for mm in _crew_mm:
		if _squad_draw != null and (mm == _crew_mm[0] or mm == _crew_mm[1]):
			continue
		if mm.instance_count <= i:
			var old := mm.instance_count
			var level := _crew_mm.find(mm)
			mm.instance_count = maxi(i + 1, maxi(16, old * 2))
			# Transform rows and four zero custom values per slot. Initialise both
			# samples together, even when the pool grows between physics ticks.
			var initial := PackedFloat32Array()
			initial.resize(16 * mm.instance_count)
			for k in mm.instance_count:
				var xf := _figure_xf[k] if k < old and _fshow[k] == level else HIDDEN
				var j := 16 * k
				for row in 3:
					initial[j] = xf.basis.x[row]
					initial[j + 1] = xf.basis.y[row]
					initial[j + 2] = xf.basis.z[row]
					initial[j + 3] = xf.origin[row]
					j += 4
			mm.buffer = initial
			mm.reset_instances_physics_interpolation()


func _kit(mesh: String) -> Kit:
	if _kits.has(mesh):
		return _kits[mesh]
	var k := Kit.new()
	k.parts = MeshLib.build(mesh)
	k.hull = _new_mm(k.parts["hull"], 0)
	k.tur = _new_mm(k.parts["turret"], 0) if k.parts["turret"] != null else null
	k.gun = _new_mm(k.parts["gun"], 0) if k.parts["gun"] != null else null
	if k.parts.get("hull_far") != null:
		k.fhull = _new_mm(k.parts["hull_far"], 0)
		k.ftur = _new_mm(k.parts["turret_far"], 0) if k.parts.get("turret_far") != null else null
		k.fgun = _new_mm(k.parts["gun_far"], 0) if k.parts.get("gun_far") != null else null
	k.turret_at = k.parts["turret_at"]
	k.gun_at = k.parts["gun_at"]
	k.muzzle = k.parts["muzzle"]
	k.mg_at = k.parts.get("mg_at", k.parts["turret_at"])
	_kits[mesh] = k
	return k


func _grow(k: Kit, cap: int) -> void:
	k.cap = cap
	for mm in k.all():
		(mm as MultiMesh).instance_count = cap
		for i in cap:
			(mm as MultiMesh).set_instance_transform(i, HIDDEN)
			(mm as MultiMesh).set_instance_custom_data(i, Color(0, 0, 0, 0))
	for id in k.ids:
		vehicles[id].hull_dirty = true
		_place(vehicles[id])
		_wreck_tint(vehicles[id])
	for mm in k.all():
		(mm as MultiMesh).reset_instances_physics_interpolation()


func _reset_interp(u: Unit) -> void:
	for mm in (u.kit as Kit).all():
		(mm as MultiMesh).reset_instance_physics_interpolation(u.ki)


## The nearest awake formation's centre to a point (INF if none).
func _threat_point(p: Vector3) -> Vector3:
	if _swarm == null:
		_swarm = Game.swarm
	if _swarm == null:
		return Vector3.INF
	var best := INF
	var at := Vector3.INF
	for b in _swarm.blobs:
		if b.get("asleep", false):
			continue
		var bp: Vector3 = b["pos"]
		var d := Vector2(bp.x - p.x, bp.z - p.z).length()
		if d < best:
			best = d
			at = bp
	return at


## Within its focus cone (a walker with "focus"; any point for the rest, or with none settled).
func _in_focus(u: Unit, p: Vector3) -> bool:
	if not u.focus_on:
		return true
	var dx := p.x - u.pos.x
	var dz := p.z - u.pos.z
	var d := sqrt(dx * dx + dz * dz)
	return d < 1.0 or dx * u.focus_dir.x + dz * u.focus_dir.y >= u.focus_cos * d


## A direct-fire weapon's creature: its current one while that's still good (main guns stay
## on target), else the scan's pick for its kind, in its range and in sight.
func _target_for(u: Unit, wd: Dictionary, w: int) -> Dictionary:
	var rng: float = float(wd["range"]) * u.rk
	if u.ammo[w] >= 0 and float(u.ammo[w]) < float(wd.get("ammo", 1)) * float(wd.get("save_below", 0.0)):
		rng *= 0.5  # (running low: only what's close)
	var pref := String(wd.get("prefer", ""))
	if pref == "swarm":
		u.mech_keep[mini(w, 1)] -= 0.2
		return _mech_target(u, wd, w, minf(rng, MECH_OPEN_R))
	var big := pref == "big"
	var heavy := pref == "heavy"  # (the big kinds only: the small ones are left to the other guns, the rounds kept)
	if (big or heavy) and w == 0:
		var cur: Dictionary = _rec(u.target)
		if not cur.is_empty() and Swarm.balive(cur) and not Swarm.blatched(cur) and Swarm.bpos(cur).distance_to(u.pos) < rng and _in_focus(u, Swarm.bpos(cur)):
			return cur
	var i := _sc_heavy if heavy else (_sc_big if big else _sc_small)
	var d := _sc_heavy_d if heavy else (_sc_big_d if big else _sc_small_d)
	var held: Dictionary = _rec(u.wcur[w])
	var one: bool = not (big or heavy) and bool(u.def.get("one_each", false))
	if not held.is_empty() and not (big or heavy):  # (the main guns have their own keep, with the Destroyer frill check)
		var hd: float = Swarm.bpos(held).distance_to(u.pos)
		if Swarm.balive(held) and not Swarm.blatched(held) and hd < rng and (i < 0 or d > hd * STICK_K) and _in_focus(u, Swarm.bpos(held)) \
				and not (one and _claim_other(int(held["id"]), u.id)):
			if one and _claims.has(int(held["id"])):
				_claims[int(held["id"])] = [u.id, _t]
			return held
		u.wcur[w] = -1
	var careful := randf() >= FRILL_ANYWAY
	if careful and heavy and i >= 0 and _ak[i] == 3 and Swarm.frontal(_ac[i], (_ap[i] - u.pos).normalized()):
		return {}  # a Destroyer's frill faces us: AP wasted on it, wait for its flank
	if careful and big and i >= 0 and _ak[i] == 3 and Swarm.frontal(_ac[i], (_ap[i] - u.pos).normalized()) and _sc_small >= 0:
		i = _sc_small  # a Destroyer's frill faces us: HE into the small ones instead
		d = _sc_small_d
	if i < 0 or d > rng:
		return {}
	var c: Dictionary = _ac[i]
	if not Swarm.balive(c):
		return {}
	u.tk[w] = _ak[i]
	var cid: int = c["id"]
	if cid != u.los_id:
		# A new target: is it in sight? (Remembered, so the check isn't repeated every think.)
		u.los_id = cid
		u.los_ok = _sight(_muzzle(u, 0), Swarm.bpos(c) + Vector3(0, 1.5, 0), u.def.has("mech"))
	if one and u.los_ok and _ak[i] < 2:
		if _claims.size() > 1024:
			_claims.clear()
		_claims[cid] = [u.id, _t]
		if _claim_log:
			LogBatch.out("A6 %.1f unit %d takes small target %d at %.0f m (%d claims)" % [_t, u.id, cid, d, _claims.size()])
	u.wcur[w] = cid if u.los_ok else -1
	return c if u.los_ok else {}


## Has another unit got this small target (a live claim)?
func _claim_other(id: int, uid: int) -> bool:
	var e = _claims.get(id)
	return e != null and int(e[0]) != uid and _t - float(e[1]) < CLAIM_T


## Where to lay the gun on a creature: ahead by its speed over the round's flight time, and
## (traced rounds) up for the drop.
func _lead(u: Unit, wd: Dictionary, c: Dictionary) -> Vector3:
	var p: Vector3 = Swarm.bpos(c)
	p.y += 1.4
	var id: int = c["id"]
	var v := _cvel[id] if id < _cvel.size() else Vector3.ZERO
	var tof := p.distance_to(u.pos) / float(wd.get("speed", BULLET))
	return p + v * tof


## A tank's main gun on a formation still in its mass: a point on its near side, in range.
## avoid_a / avoid_b: a formation near that line passed over (the A-10's right rotary: the left's already on it); arc: and only inside its arc.
func _mass_aim(u: Unit, wd: Dictionary, min_n := 0, avoid_a := Vector3.INF, avoid_b := Vector3.INF, arc := false) -> Vector3:
	var rng: float = float(wd["range"]) * u.rk
	if u.fire_at != Vector3.INF and u.fire_at.distance_to(u.pos) < rng:
		return u.fire_at + Vector3(randf_range(-30, 30), 0, randf_range(-30, 30))
	var live_n := PackedInt32Array()  # (WINGPICK: every formation's live ones still in its mass, one C++ pass over the store: AllyPick.mass_counts)
	for bi in _swarm.blobs.size():
		if bi >= _bmass.size() or _bmass[bi] == 0:
			continue
		var b: Dictionary = _swarm.blobs[bi]
		if min_n > 0:  # (a real swarm only)
			var hq := Hitch.ts()  # (--cpuprof: ally.ma.*, the mass aim's parts)
			var enough := false
			if _apk != null:
				if live_n.is_empty():
					live_n = _apk.mass_counts(_swarm, _swarm.blobs.size())
				enough = live_n[bi] >= min_n
			else:
				enough = _mass_live_gd(b, min_n)
			Hitch.lap_s("ally.ma.live", hq)
			if not enough:
				continue
		var bp: Vector3 = b["pos"]
		var to := Vector3(u.pos.x - bp.x, 0, u.pos.z - bp.z)
		var d := to.length()
		var rx: float = b["rx"]
		var rz: float = b["rz"]
		if d - minf(rx, rz) > rng or d < 1.0:
			continue
		if avoid_a != Vector3.INF and _seg_d2(bp, avoid_a, avoid_b) < pow(MECH_SPLIT_R + maxf(rx, rz), 2.0):
			continue
		var dir := to / d
		var a := bp + Vector3(dir.x * rx * 0.75, 0, dir.z * rz * 0.75) + Vector3(randf_range(-0.3, 0.3) * rx, 0, randf_range(-0.3, 0.3) * rz)
		if min_n > 0:
			# (the A-10: its nearest live ones' place, not the formation's edge - its sweeps had cleared the front and went on beating
			# the empty ground there, ~400 rounds for nothing in a dense wave. A sample of ~MECH_MASS_LOOK, not all of them)
			var hq := Hitch.ts()
			var crs: Array = b["creatures"]
			var step := maxi(1, crs.size() / MECH_MASS_LOOK)
			var st := randi() % step
			var na: Vector3
			if _apk != null:
				na = _apk.mass_near(crs, st, step, bp, u.pos, _swarm)  # (WINGPICK: the sample's walk in C++)
			else:
				na = _mass_near_gd(crs, st, step, bp, u.pos)
			if na != Vector3.INF:
				a = na
			Hitch.lap_s("ally.ma.near", hq)
		if a.distance_to(u.pos) > rng or (arc and not _mech_arc_ok(u, a)):
			continue
		a.y = Terrain.height(a.x, a.z) + 1.5
		var hs := Hitch.ts()
		var seen_a := _sight(_muzzle(u, 0), a + Vector3(0, 3, 0), u.def.has("mech"))
		Hitch.lap_s("ally.ma.sight", hs)
		if seen_a:
			return a
	return Vector3.INF


## _mass_aim's "a real swarm only" in GDScript (WINGPICK's fallback): min_n or more of the
## formation alive and still in its mass.
func _mass_live_gd(b: Dictionary, min_n: int) -> bool:
	var live := 0
	for cr in b["creatures"]:
		if Swarm.balive(cr) and not Swarm.bdet(cr):
			live += 1
			if live >= min_n:
				return true
	return false


## _mass_aim's nearest live one of a formation's sample, in GDScript (the same): its place on the ground, INF none.
func _mass_near_gd(crs: Array, st: int, step: int, bp: Vector3, from: Vector3) -> Vector3:
	var a := Vector3.INF
	var nd := INF
	for ci in range(st, crs.size(), step):
		var cr: Dictionary = crs[ci]
		if Swarm.balive(cr) and not Swarm.bdet(cr):
			var off: Vector3 = Swarm.boff(cr)
			var dd := Vector2(bp.x + off.x - from.x, bp.z + off.z - from.z).length_squared()
			if dd < nd:
				nd = dd
				a = Vector3(bp.x + off.x, 0.0, bp.z + off.z)
	return a


## Terrain between two points? (8 samples; trees are ignored, and buildings unless bld: _bld_clear.)
func _sight(a: Vector3, b: Vector3, bld := false) -> bool:
	for k in range(1, 8):
		var t := k / 8.0
		var p := a.lerp(b, t)
		if Terrain.height(p.x, p.z) > p.y + 0.5:
			return false
	if SeawallSite.current != null and SeawallSite.current.blocks(a, b):
		return false  # (the Developer's playtest 2026-11-11: "ground army units still shooting through the concrete wall")
	if HiveSpireShape.hides(a, b):
		return false
	return not bld or _bld_clear(a, b)


## No standing building between a and b (Props.trace_building, as the wing's guns test theirs: Wingman, wingman_helpers), stopping
## MECH_BLD_END m short of b (the mark may stand right against a wall). The A-10's (the Developer's playtest 2026-11-28 #15: "a10s being
## silly, one firing thoruhg buildings"): behind the wall in Shiomi's streets its rotaries' sight was the ground's and the wall's only.
func _bld_clear(a: Vector3, b: Vector3) -> bool:
	if Game.props == null:
		return true
	var d := a.distance_to(b)
	return Game.props.trace_building(a, a.lerp(b, maxf(0.0, 1.0 - MECH_BLD_END / maxf(d, 0.1)))).is_empty()


## What a vehicle drives on: the ground, or a bridge's deck over it (scripts/landmarks.gd, when on).
func _ground(x: float, z: float) -> float:
	var h := Terrain.height(x, z)
	if not ZoneFleet.pads.is_empty():
		h = maxf(h, ZoneFleet.pad_top(x, z))  # (an allies' carrier's flight deck: BEACHHEAD's A-10s ride one in)
	if LandingCraft.deck_n > 0:  # (a beached landing craft's well deck and ramp: scripts/landing_craft.gd)
		h = maxf(h, LandingCraft.deck_top(x, z))
	if Terrain.deck != null:
		h = maxf(h, Terrain.deck.top_at(x, z))  # (THE SEAWALL's walkway: the A-10s up on the wall, 2026-11-08)
	var pr = Game.props
	if pr != null and pr.landmarks != null:
		return pr.landmarks.deck_y(x, z, h)
	return h


# --- guns ---

## Slew the turret and gun toward the aim point (or home when there's nothing).
## Lay the guns on the aim point: the turret's bearing and the gun's elevation it wants (at
## think time; the slew is per tick).
func _lay(u: Unit) -> void:
	if u.kit.gun == null:
		return
	if u.aim != Vector3.INF:
		var m := u.xf * (u.kit.turret_at as Vector3)
		var to := u.xf.basis.inverse() * (u.aim - m)
		if u.def.has("mech"):
			_lay_mech(u, to)
			return
		u.want_turret = clampf(atan2(-to.x, -to.z), -u.trav, u.trav) if u.trav < PI else atan2(-to.x, -to.z)
		var flat := Vector2(to.x, to.z).length()
		var w: Dictionary = u.def["weapons"][maxi(u.aim_w, 0)]
		if int(w["_k"]) >= K_INDIRECT:
			u.want_gun = _loft_angle(u, w, flat, to.y)
		else:
			var tof := flat / float(w.get("speed", BULLET))
			u.want_gun = atan2(to.y + 0.5 * GRAVITY * tof * tof, flat)
		u.want_gun = clampf(u.want_gun, u.gmin, u.gmax)
	else:
		u.want_turret = 0.0 if u.speed > 0.5 or u.near_d > 3000.0 else u.want_turret
		u.want_gun = 0.0


## The A-10's rotaries (the Developer 2026-11-07: "the guns in theory can go all the way 180 degrees behind the mech", "move laterally enough so its
## not constantly twisting and turning to aim"): an arc ahead, and the same arc behind, the mount swung down through the underside to -180 (never
## past it, so level or below). Between the two, MechModel's body turns (_mech_tick, off u.mech_out).
func _lay_mech(u: Unit, to: Vector3) -> void:
	var flat := Vector2(to.x, to.z).length()
	var ahead := atan2(-to.x, -to.z)
	var behind := atan2(to.x, to.z)
	var ahead_ok := absf(ahead) <= u.trav
	var behind_ok := false and absf(behind) <= deg_to_rad(MECH_REAR_TOL) and to.y <= 0.0  # (the AI never fires astern: MECH_REAR_TURN)
	u.mech_out = not ahead_ok and not behind_ok
	if not u.mech_out:
		u.mech_rear = behind_ok and not ahead_ok
	var tof := flat / float(u.def["weapons"][0].get("speed", BULLET))
	var el := atan2(to.y + 0.5 * GRAVITY * tof * tof, flat)
	if u.mech_rear:
		u.want_turret = 0.0
		u.want_gun = clampf(-PI - el, u.gmin, -deg_to_rad(MECH_SWIVEL_DOWN))
	else:
		u.want_turret = clampf(ahead, -u.trav, u.trav)
		u.want_gun = clampf(el, -deg_to_rad(MECH_SWIVEL_DOWN), u.gmax)


## The elevation for an arcing shot of the weapon's flight time over `flat` metres.
func _loft_angle(_u: Unit, w: Dictionary, flat: float, dy: float) -> float:
	var T := _flight_time(w, flat)
	var vy := (dy + 0.5 * GRAVITY * T * T) / T
	return atan2(vy, flat / T)


## SUSTAINED FIRE (the Developer 2026-11-04: "they can do sustained firing from their wrist guns when relevant"): a
## weapon with "sustain_rate" fires its full bursts back to back at that rate when it matters: the BETA within
## "sustain_r" m (a formation's edge or an individual), BETA clinging to it, or a big one in its sights (Grappler,
## Destroyer, Laser-class); otherwise its usual rate and, at a lone small one, its light burst. Its barrels heat.
func _sustained(u: Unit, w: int, wd: Dictionary) -> bool:
	if u.def.has("mech"):  # (the A-10, the Developer 2026-11-07: "burst fire options e.g. a second of fire to get loner dudes": the trigger held only on a swarm, a mass, a big one or BETA on it)
		var g := mini(w, 1)
		return u.sw_t[g] > 0.0 or u.latched > 0 or u.akind[w] == 1 or u.mech_thick[g] >= MECH_THICK or u.tk[w] >= 2
	if not wd.has("sustain_rate"):
		return false
	if u.latched > 0 or u.near_d < float(wd.get("sustain_r", 450.0)):
		return true
	return u.akind[w] == 0 and u.tk[w] >= 2


func _destroy(u: Unit, why: String) -> void:
	if not u.alive:
		return
	u.alive = false
	u.dead_t = 0.0
	_act_dirty = true
	u.speed = 0.0
	u.vel = Vector3.ZERO
	u.burst.fill(0)
	var freed := 0
	if authority and _swarm != null:
		freed = _swarm.release(u.slot, u.pos)
	u.latched = 0
	_wreck(u)
	if authority and Net.online():
		_evq_begin()
		_evq.put_u8(EV_DEAD)
		_evq.put_u16(u.id)
	if _prof_on:
		LogBatch.out("ALLY DOWN #%d %s (%s) at %s, t %.1f, %d clinging let go" % [u.id, u.type, why, u.pos.round(), _t, freed])
	unit_destroyed.emit(u)


## The vehicle goes up: the blast, the crew gone, the hull burnt black, the turret knocked askew
## (a tank's thrown off).
func _wreck(u: Unit) -> void:
	var big := u.top > 0.0 and bool(u.def.get("tracked", false))
	if Game.bombing:
		Game.bombing.explosion(u.pos + Vector3(0, 1.5, 0), 0.32 if big else 0.2, big)
	for f in range(u.crew0, u.crew0 + u.crew_n):
		_hide_figure(f)
	if u.troops_n > 0 and not u.troops_out:
		for f in range(u.troops0, u.troops0 + u.troops_n):
			_falive[f] = 0
			_hide_figure(f)
	u.turret += randf_range(-0.6, 0.6)
	u.gun = deg_to_rad(randf_range(-6.0, -2.0))
	u.recoil = 0.0
	u.up = (u.up + Vector3(randf_range(-0.12, 0.12), 0, randf_range(-0.12, 0.12))).normalized()
	u.hull_dirty = true
	_place(u)
	if u.walker:
		_walker_wreck(u)
	elif big and u.kit.tur != null:
		# Cook-off: the turret lifted off its ring and dropped down beside it.
		var tx := u.txf
		tx.origin += u.xf.basis * Vector3(randf_range(-1.2, 1.2), 0.5, randf_range(-1.0, 1.5))
		tx.basis = tx.basis * Basis(Vector3.FORWARD, randf_range(-0.35, 0.35))
		u.kit.t(u.far).set_instance_transform(u.ki, tx)
		u.txf = tx  # (as drawn: a LOD swap redraws it there)
		var gx := tx * Transform3D(Basis(Vector3.RIGHT, u.gun), u.kit.gun_at)
		if u.kit.gun:
			u.kit.g(u.far).set_instance_transform(u.ki, gx)
			u.gxf = gx
	_wreck_tint(u)


func _wreck_tint(u: Unit) -> void:
	var num := (float(u.id % 8) + 0.5) / 8.0  # (its stencil number: the vehicle shader's atlas)
	var d := Color(0, 0, num, 0) if u.alive else Color(1.0, clampf(1.0 - u.dead_t / BURN_TIME, 0.0, 1.0) * 0.8, num, 0)
	for mm in (u.kit as Kit).all():
		(mm as MultiMesh).set_instance_custom_data(u.ki, d)


# --- placing the vehicles ---

func _place(u: Unit) -> void:
	u.dirty = false
	u.placed_tick = _tick
	var k: Kit = u.kit
	var hx := u.xf
	if u.hull_dirty:
		u.hull_dirty = false
		var n := u.up
		var f := Vector3(-sin(u.yaw), 0, -cos(u.yaw))
		var fz := (f - n * f.dot(n)).normalized()
		var x := fz.cross(n)
		hx = Transform3D(Basis(x, n, -fz), u.pos)
		u.xf = hx
		k.h(u.far).set_instance_transform(u.ki, hx)
	var tx := hx * Transform3D(Basis(Vector3.UP, u.turret), k.turret_at)
	u.txf = tx
	if k.tur:
		k.t(u.far).set_instance_transform(u.ki, tx)
	if k.gun:
		var rc := u.recoil * (0.9 if u.type != "howitzer" else 1.1)
		var gx := tx * Transform3D(Basis(Vector3.RIGHT, u.gun), k.gun_at + Vector3(0, 0, rc))
		u.gxf = gx
		k.g(u.far).set_instance_transform(u.ki, gx)
	if u.walker:
		_walker_place(u)


# --- crew ---

func _hide_figure(f: int) -> void:
	if _fshow[f] == 255:
		return
	if _squad_draw != null and _fpart[f] == 2:
		_squad_draw.hide(f)
	else:
		if _fshow[f] >= 2:
			_mounted_dirty = true
		_crew_mm[_fshow[f]].set_instance_transform(f, HIDDEN)
		_crew_mm[_fshow[f]].reset_instance_physics_interpolation(f)
	_fshow[f] = 255
	if _fpart[f] == 2:
		vehicles[_fu[f]].troops_vis -= 1


func _mech_reload(u: Unit, m: MechModel, dt: float, dead: bool) -> void:
	if dead:
		if A10Reload.busy(m):
			A10Reload.stop(m)
		A10Reload.tick(m, dt)
		return
	var seated := A10Reload.tick(m, dt)
	var ws: Array = u.def.get("weapons", [])
	if seated >= 0 and authority and seated < mini(ws.size(), u.ammo.size()):
		u.ammo[seated] = int(int((ws[seated] as Dictionary).get("ammo", 0)) * maxf(float(groups[u.group].get("ammo_k", 1.0)), 1.0))
		if u.mech_log:
			LogBatch.out("A10AI #%d t %.1f %s drum seated: %d rounds" % [u.id, _t, ["left", "right"][seated], u.ammo[seated]])
	if A10Reload.busy(m):
		var rk = (m.style_state["a10_rl"] as Dictionary)["rack"]
		if rk != null and is_instance_valid(rk):
			var err := angle_difference(u.yaw, (rk as A10Rack).yaw)
			if absf(err) > 0.005:
				var dy := clampf(err, -u.turn_rate * dt, u.turn_rate * dt)
				u.yaw += dy
				m.stride += absf(dy) * MECH_TURN_STEP / 7.0
				u.dirty = true
				u.hull_dirty = true
		return
	if not authority:
		return
	u.mech_rl_t -= dt
	if u.mech_rl_t > 0.0:
		return
	u.mech_rl_t = 1.0
	if u.speed > 0.5 or u.mech_hover > 0.01 or u.latched > 0 or m.down_active():
		return
	var rack := A10Rack.near(u.pos)
	if rack != null:
		mech_reload_at(u, rack, MECH_RL_LOW, false)


## Host: change the drums of each rotary of A-10 `u` under `below` of its load at `rack` (Resupply: one sent to the convoy's stand,
## `restock`: the trucks filled the stand first, its drums all back). Returns whether a change started.
func mech_reload_at(u: Unit, rack: A10Rack, below: float, restock: bool) -> bool:
	var m := u.walker as MechModel
	if m == null or rack == null or A10Reload.busy(m):
		return false
	if restock:
		rack.restock()
	var ws: Array = u.def.get("weapons", [])
	var sides := []
	for g in mini(mini(ws.size(), u.ammo.size()), 2):
		var full := float((ws[g] as Dictionary).get("ammo", 0)) * maxf(float(groups[u.group].get("ammo_k", 1.0)), 1.0)  # (its load: THE SEAWALL's deeper drums)
		if full > 0.0 and u.ammo[g] < full * below and rack.has_drum(g):
			sides.append(g)
	if sides.is_empty():
		return false
	A10Reload.start(m, rack, sides)
	u.dest = rack.stand_spot()  # (onto its spot)
	u.parked = false
	_ev_a10rl(u, sides, restock)
	if u.mech_log:
		LogBatch.out("A10AI #%d t %.1f at a stand: changing the %s drum%s (rounds %d / %d)%s" % [u.id, _t, " and ".join(sides.map(func(s): return ["left", "right"][s])), "s" if sides.size() > 1 else "", u.ammo[0], u.ammo[1] if u.ammo.size() > 1 else 0, ", the stand restocked" if restock else ""])
	return true


func _ev_a10rl(u: Unit, sides: Array, restock := false) -> void:
	_evq_begin()
	_evq.put_u8(EV_A10RL)
	_evq.put_u16(u.id)
	var mask := 4 if restock else 0  # (bit 2: the stand restocked first)
	for s: int in sides:
		mask |= 1 << s
	_evq.put_u8(mask)
