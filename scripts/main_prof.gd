extends "res://scripts/main_state.gd"
## Part of main.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 2 of 9: the --prof profiler (_prof, marks, reports), warm-up, prop-mode logs
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is main.gd, which extends the top layer.



## The mission's first frame: every mesh and material it can draw, drawn once behind the start
## (the world's view, and the cockpit's), so no pipeline is built mid-fight. (Not headless: no
## renderer. --nowarm: off, for A/B.)
func _warmup() -> void:
	if not "--nowarm" in OS.get_cmdline_user_args():
		_warm_swords()
	if (DisplayServer.get_name() == "headless" and not "--warmtest" in OS.get_cmdline_user_args()) or "--nowarm" in OS.get_cmdline_user_args():
		return
	# (each part named for a freeze's report, Crash.note_step: NDIV-42, 2026-12-21, two freezes in LINE CULL's first frames)
	var w_t0 := Time.get_ticks_usec()
	XinbaMake.light_up(self)
	Crash.note_step("the first frame's warm-up: the pools")
	Warmup.held = []
	TsfDebris.mission()  # (a self-destruct's breakup: its pools made now, under the warm-up, not on the first blast's frame: 11.7 ms)
	LaserKill.mission()  # (a laser kill's sparks and lights: made now, under the warm-up)
	if weapons != null:
		weapons.warm_projectiles(player_model, remotes.values())  # (a mod's launcher fitted, mine or another human's: its projectiles' pass, smoke and model made now, swept below; not on the first salvo's tick: 33-44 ms)
	Crash.note_step("the first frame's warm-up: the systems' items")
	var extra: Array = swarm.warm_items() + LaserNet.warm_items()
	if Game.chaff != null:
		extra += Game.chaff.warm_items()
	if bombing != null:
		extra += bombing.warm_items()  # (the bombers and bombs: made only when the run comes in)
	extra += MechModel.scar_items() + PropDetail.warm_items()
	extra += LaserKill.warm_items(player_model)  # (a lased machine's holed armour, the sparks)
	if sword != null and MechModel.is_v3(player_model.style):  # (the CQB module's: the blade trail, the sword and the knife in the world)
		extra += SwordTrail.warm_items() + SwordCqb.warm_items() + [[MechV3.sword()[0], MechV3.sword()[1]], [MechV3.knife()[0], MechV3.knife()[1]]]
	extra += HeavyLaser.warm_items()  # (a held-back Heavy Laser-class, up mid-mission)
	extra += BreachScene.warm_items()  # (a breach's puppets, the cockpit camera's diorama, a bitten limb's stump)
	extra += Prologue.warm_items()  # (Prologue II's paint splats)
	extra += PlateBurst.warm_items() + ShieldHusk.warm_items()  # (a Type-92's plates going off, its husk)
	extra += EjectPod.warm_items()  # (an eject's pod, its bags and chute: the glb's meshes built now, not on the first bail)
	if hud != null and hud.dmg_holo != null and player_model is MechModel:
		Crash.note_step("the first frame's warm-up: the damage hologram")
		hud.dmg_holo.prebuild(player, player_model)  # (the damage box's hologram: built now, not on its first frame up)
	if story != null and story.rs != null:
		extra += story.rs.warm_items()  # (the supply convoy's reloading frame)
	Crash.note_step("the first frame's warm-up: a pilot figure")
	var fig := BreachScene.warm_figure()  # (and a pilot's figure: swept for its meshes and materials, then let go)
	Crash.note_step("the first frame's warm-up: the world's sweep")
	var n := Warmup.start(sensor_cam, [world_vp, fig], extra).n
	Crash.note_step("the first frame's warm-up: the flight recorder's picture")
	FlightReplay.warm(self, [world_vp], extra, env)
	fig.queue_free()  # (the flight recorder's picture: a framebuffer of its own)
	Crash.note_step("the first frame's warm-up: the 2D layers")
	Warmup.canvas(hud)
	CockpitDeath.warm_canvas(hud)  # (a death in the seat's full-screen layers)
	var cc := get_viewport().get_camera_3d()
	if cc != null:
		Crash.note_step("the first frame's warm-up: the cockpit's sweep")
		n += Warmup.start(cc, [self], CockpitDeath.warm_items()).n  # (and its plates, stinger, acid and sparks)
	Crash.note_step("the first frame's warm-up done")
	LogBatch.out("WARMUP first frame: %d combinations set up in %.0f ms (the world's and the cockpit's; drawn over the next %d frames)" % [
		n, (Time.get_ticks_usec() - w_t0) / 1000.0, Warmup.WARM_FRAMES])


## The sword's clearance (MechV3.sword_obstacles: 12-14 ms a machine shape, once), made for every machine flying now, not on the frame the
## first of them takes a sword in both hands (perf 2026-12-22).
func _warm_swords() -> void:
	var ms: Array = [player_model]
	for w in Game.wing + remotes.values():
		if is_instance_valid(w):
			ms.append(w.get("model"))
	for x in ms:
		if x is MechModel and is_instance_valid(x) and MechModel.is_v3(x.style):
			MechV3.sword_obstacles(x)
	FarPose.warm(ms)  # (THE FAR POSE's tables: 0.4 s a machine shape the first time, read from disk after)


func _prof(key: String, t0: int) -> void:
	Crash.note_past(key)  # (the last part of the frame done: a freeze's report says main.gd got past it)
	Hitch.lap(key, t0)
	EventLog.frame_us[key] = int(EventLog.frame_us.get(key, 0)) + Time.get_ticks_usec() - t0  # (a hitch's report: EventLog)
	if _profiling:
		var us := Time.get_ticks_usec() - t0
		_prof_acc[key] = _prof_acc.get(key, 0) + us
		_prof_cur[key] = _prof_cur.get(key, 0) + us
	if _prof_live:
		_live_acc[key] = _live_acc.get(key, 0) + Time.get_ticks_usec() - t0


## (the FPS counter's DETAILED mode: the world view's GPU time as of its last refresh, read on the render thread: fps_counter.gd)
static var _world_gpu_ms := 0.0


## (on the render thread)
static func _read_world_gpu(vp: RID) -> void:
	_world_gpu_ms = RenderingServer.viewport_get_measured_render_time_gpu(vp)


func _beta_detail() -> String:
	return "BETA awake %d" % swarm.awake_count()


func _prof_detail() -> String:
	var n := maxi(_live_frames, 1)
	var keys := _live_acc.keys()
	keys.sort_custom(func(a, b): return _live_acc[a] > _live_acc[b])
	var parts := PackedStringArray()
	for i in mini(keys.size(), 8):
		parts.append("%s %.2f" % [keys[i], _live_acc[keys[i]] / 1000.0 / n])
	var out := ("MISSION ms/frame: " + "  ".join(parts)) if not parts.is_empty() else "MISSION (paused)"
	RenderingServer.call_on_render_thread(_read_world_gpu.bind(world_vp.get_viewport_rid()))
	out += "\nworld view GPU %.1f ms  %dx%d   %s" % [_world_gpu_ms,
		world_vp.size.x, world_vp.size.y, _beta_detail()]
	_live_acc.clear()
	_live_frames = 0
	return out


func _pipelines() -> int:
	return int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_CANVAS) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH)
		+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW)
		+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION))


## --fpslog (THE BETA STORE plan, stage 0): every 600 frames a FPSLOG line: the frames' mean / p50 / p99 / worst wall time,
## how many went over 16.7 ms, the story beat and the BETA broken off and fighting. Run headless with --fixed-fps 60 (a tick
## a frame: the time is the CPU's) on the sw_full debug scene for THE SEAWALL's whole mission, phase by phase.
static var _fpslog_on := "--fpslog" in OS.get_cmdline_user_args()
var _fpslog_t := 0
var _fpslog_ms := PackedFloat32Array()


func _fpslog_frame() -> void:
	var now := Time.get_ticks_usec()
	if _fpslog_t > 0:
		_fpslog_ms.append((now - _fpslog_t) / 1000.0)
	_fpslog_t = now
	if _fpslog_ms.size() < 600:
		return
	var s := _fpslog_ms.duplicate()
	s.sort()
	var sum := 0.0
	var over := 0
	for x in s:
		sum += x
		if x > 16.7:
			over += 1
	var bt := String(story.beat.get("id", "?")) if story != null and story.get("beat") is Dictionary else "?"
	LogBatch.out("FPSLOG t=%.0f beat %s | cpu mean %.1f p50 %.1f p99 %.1f max %.1f over16.7 %d/600 | active %d" % [mission_t, bt,
		sum / s.size(), s[300], s[594], s[599], over, swarm._active.size() if swarm != null else 0])
	_fpslog_ms.clear()


func _prof_frame() -> void:
	if _fpslog_on:
		_fpslog_frame()
	if not _profiling:
		return
	if _prof_last_us == 0:
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
		RenderingServer.viewport_set_measure_render_time(world_vp.get_viewport_rid(), true)
	# (a separate render thread: each read waits for that thread to finish the frame, every frame (the run measured
	# at half its speed, 2026-12-01): no GPU times then, the CPU passes and sections still counted)
	if not RenderThread.separate:
		_prof_gpu += Vector2(RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()),
			RenderingServer.viewport_get_measured_render_time_gpu(world_vp.get_viewport_rid()))
	if _detail_ab:
		_detail_ab_tick(RenderingServer.viewport_get_measured_render_time_gpu(world_vp.get_viewport_rid()))
	var now := Time.get_ticks_usec()
	var phys := Engine.get_physics_frames()
	Hitch.pipes()
	var pipes := _pipelines()
	var dp := pipes - _prof_pipes
	_prof_pipes = pipes
	_prof_pipes_win += dp
	if Hitch.cpuprof and _cpu_n < 0 and mission_t >= Hitch.cpuprof_from:
		_cpu_n = 0  # (--cpuprof: the tally starts over, the load and warm-up left out)
		Hitch.cpu_restart()
		_prof_dts.clear()
		_prof_acc.clear()
		_prof_span = Vector3.ZERO
		_prof_t = 0.0
		_prof_frames = 0
	if _marks.size() == 4 and _marks[0].prev_t > 0:
		var ticked: bool = _marks[2].frame == Engine.get_process_frames()
		var span := Vector3(_marks[1].t - _marks[0].prev_t, (_marks[3].t - _marks[2].t0) if ticked else 0,
			(_marks[2].t0 if ticked else _marks[0].t) - _marks[1].t)
		_prof_span += span
		if _cpu_n >= 0:
			_cpu_span += span
			_cpu_n += 1
	if _prof_last_us > 0 and mission_t > 3.0:
		var fdt := now - _prof_last_us
		_prof_dts.append(fdt)
		if fdt > 17500:
			_prof_slow += 1
		if Hitch.hitchlog and fdt > 25000 and _marks.size() == 4:
			Hitch._out.append("HITCHFRAME %d %.2f %.1fms (process pass %.1f, physics %.1f, other %.1f)" % [phys, mission_t, fdt / 1000.0,
				(_marks[1].t - _marks[0].prev_t) / 1000.0, (_marks[3].t - _marks[2].t0) / 1000.0 if _marks[2].frame == Engine.get_process_frames() else 0.0,
				(((_marks[2].t0 if _marks[2].frame == Engine.get_process_frames() else _marks[0].t) - _marks[1].t) / 1000.0)])
		if fdt > _prof_worst_us:
			_prof_worst_us = fdt
			var keys := _prof_cur.keys()
			keys.sort_custom(func(a, b): return _prof_cur[a] > _prof_cur[b])
			var rid := get_viewport().get_viewport_rid()
			# Spans of the previous frame's process pass, this frame's physics ticks, and what's between
			# (rendering and the wait for the screen).
			var span := "process pass %.1f, physics %.1f, render+wait %.1f; " % [(_marks[1].t - _marks[0].prev_t) / 1000.0 if _marks.size() == 4 else 0.0,
				(_marks[3].t - _marks[2].t0) / 1000.0 if _marks.size() == 4 and _marks[2].frame == Engine.get_process_frames() else 0.0,
				(((_marks[2].t0 if _marks[2].frame == Engine.get_process_frames() else _marks[0].t) - _marks[1].t) / 1000.0) if _marks.size() == 4 else 0.0]
			_prof_worst = span + "%d ticks, %d pipelines, render cpu %.1f gpu %.1f (world %.1f), setup %.1fms:" % [phys - _prof_last_phys, dp,
				RenderingServer.viewport_get_measured_render_time_cpu(rid), RenderingServer.viewport_get_measured_render_time_gpu(rid),
				RenderingServer.viewport_get_measured_render_time_gpu(world_vp.get_viewport_rid()), RenderingServer.get_frame_setup_time_cpu()]
			for k in keys.slice(0, 5):
				_prof_worst += " %s %.1f" % [k, _prof_cur[k] / 1000.0]
	_prof_cur.clear()
	_prof_last_us = now
	_prof_last_phys = phys


func _prop_mode() -> String:
	var p := player
	if not p.alive or p.phase != "mech":
		return ""
	if p.downed:
		return "downed"
	if p.haf:
		return "haf"
	if p.noe:
		return "noe_boost" if p.boosting else "noe"
	if p.hover:
		return "hover_boost" if p.boosting else "hover"
	if not p.grounded:
		return "jets" if p.jets_lit else "legs_air"
	return "skate" if p.boosting else "walk"


func _prop_modes_tick(dt: float, prop0: float) -> void:
	var md := _prop_mode()
	if md == "":
		return
	var r: Array = _pm.get(md, [0.0, 0.0])
	r[0] += dt
	r[1] += maxf(prop0 - player.propellant, 0.0)
	_pm[md] = r
	_pm_t += dt
	if _pm_t >= 60.0:
		_pm_t = 0.0
		_prop_modes_summary()


func _prop_modes_summary() -> void:
	if not _proplog:
		return
	var out := ""
	var tt := 0.0
	var tb := 0.0
	for md in _pm:
		var r: Array = _pm[md]
		if md != "walk" and md != "downed":  # flying time (standing about doesn't count)
			tt += r[0]
		tb += r[1]
		out += "  %s %.0fs %.1f%% (%.1f/min)" % [md, r[0], r[1], r[1] / maxf(r[0] / 60.0, 0.001)]
	LogBatch.out("PROPMODES t=%.0f prop %.1f%% scale %.2f | flying %.0fs %.1f%% (%.2f/min, tank lasts %.1f min) |%s" % [mission_t, player.propellant, player.burn_scale, tt, tb, tb / maxf(tt / 60.0, 0.001), 100.0 / maxf(tb / maxf(tt / 60.0, 0.001), 0.001), out])


func _detail_ab_tick(gpu_ms: float) -> void:
	_dab_f += 1
	var on := (_dab_f / DAB_N) % 2 == 1
	if _dab_f % DAB_N == 0:
		RenderingServer.global_shader_parameter_set(_ab_param, 1.0 if on else 0.0)
	elif _dab_f % DAB_N >= 4 and mission_t > 3.0:
		var i := 2 if on else 0
		_dab[i] += gpu_ms
		_dab[i + 1] += 1


func _prof_summary() -> void:
	MechModel.census_report()  # (--pose-census)
	_summary_done = true
	Hitch.dump()
	if _cpu_n > 0:
		LogBatch.out("CPUPROF passes over %d frames: process %.3f  physics %.3f  render+wait %.3f ms/frame (from %.0f s in)" % [_cpu_n,
			_cpu_span.x / 1000.0 / _cpu_n, _cpu_span.y / 1000.0 / _cpu_n, _cpu_span.z / 1000.0 / _cpu_n, Hitch.cpuprof_from])
	_gfx_bench_summary()
	if _detail_ab and _dab[1] > 0 and _dab[3] > 0:
		var off_ms: float = _dab[0] / _dab[1]
		var on_ms: float = _dab[2] / _dab[3]
		LogBatch.out("DETAILAB (" + _ab_param + ") world GPU: detail off %.3f ms (%d frames)  on %.3f ms (%d frames)  cost %+.3f ms" % [off_ms, _dab[1], on_ms, _dab[3], on_ms - off_ms])
	if not _profiling or _prof_dts.size() < 10:
		return
	LogBatch.out("PERFMEM static %.0f MB  video %.0f MB (textures %.0f, buffers %.0f)  objects %d  nodes %d  resources %d" % [
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576.0,
		Performance.get_monitor(Performance.OBJECT_COUNT), Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)])
	var s := _prof_dts.duplicate()
	s.sort()
	var total := 0
	for v in s:
		total += v
	var n := s.size()
	var low1 := 0
	var k1 := maxi(n / 100, 1)
	for i in k1:
		low1 += s[n - 1 - i]
	var low01 := 0
	var k01 := maxi(n / 1000, 1)
	for i in k01:
		low01 += s[n - 1 - i]
	LogBatch.out("PERF frames %d  fps mean %.1f  1%% low %.1f  0.1%% low %.1f  min %.1f  median frame %.2fms  frames over 17.5ms %d (%.1f%%)  over 25ms %d  over 33ms %d  over 50ms %d" % [n,
		1e6 * n / total, 1e6 * k1 / low1, 1e6 * k01 / low01, 1e6 / s[n - 1], s[n / 2] / 1000.0, _count_over(s, 17500), 100.0 * _count_over(s, 17500) / n, _count_over(s, 25000),
		_count_over(s, 33333), _count_over(s, 50000)])


static func _count_over(s: PackedInt32Array, us: int) -> int:
	var c := 0
	for i in range(s.size() - 1, -1, -1):
		if s[i] <= us:
			break
		c += 1
	return c


func _prof_report(dt: float) -> void:
	if not _profiling:
		return
	_prof_t += dt
	_prof_frames += 1
	if _prof_t < 2.0:
		return
	if _cpu_quiet:  # (--cpuprof alone: nothing printed mid-run)
		_prof_acc.clear()
		_prof_span = Vector3.ZERO
		_prof_gpu = Vector2.ZERO
		_prof_t = 0.0
		_prof_frames = 0
		_prof_worst_us = 0
		_prof_slow = 0
		_prof_pipes_win = 0
		MechModel.prof_usec = 0
		Props.tree_calls = 0
		Props.prof_usec = 0
		Props.tree_usec = 0
		return
	var line := "PROF fps %d  draws %d  objs %d  prims %d  gpu world %.2f cockpit %.2fms  " % [Engine.get_frames_per_second(), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		RenderingServer.viewport_get_measured_render_time_gpu(world_vp.get_viewport_rid()), RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())]
	for k in _prof_acc:
		line += "%s %.2fms  " % [k, _prof_acc[k] / 1000.0 / _prof_frames]
	line += "models %.2fms  " % (MechModel.prof_usec / 1000.0 / _prof_frames)
	MechModel.prof_usec = 0
	line += "props %.3fms  trees %.3fms (%.1f traces)  " % [Props.prof_usec / 1000.0 / _prof_frames, Props.tree_usec / 1000.0 / _prof_frames, float(Props.tree_calls) / _prof_frames]
	Props.tree_calls = 0
	Props.prof_usec = 0
	Props.tree_usec = 0
	if Props.collapse_n > 0:
		line += "collapses %d (%.2fms each, worst %.2fms)  " % [Props.collapse_n, Props.collapse_usec / 1000.0 / Props.collapse_n, Props.collapse_worst / 1000.0]
		Props.collapse_n = 0
		Props.collapse_usec = 0
		Props.collapse_worst = 0
	line += "| latched on you %d " % ((swarm.latched.get(player.slot, []) as Array).size() if player else 0)  # (an --invuln test pilot piles them up: FPS A/B runs, 2026-11-18)
	line += "| awake %d actives %d tracers %d gibs %d nodes %d objects %d static %.0f MB video %.0f MB" % [swarm.awake_count(), swarm._active.size(), weapons._tracers.size(), Game.gore._gibs.size(),
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_COUNT), Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0]  # (the memory over the mission: leaks)
	line += " | gpu %.2f world %.2fms" % [_prof_gpu.x / _prof_frames, _prof_gpu.y / _prof_frames]
	_prof_gpu = Vector2.ZERO
	line += " | passes: process %.2f physics %.2f render+wait %.2fms" % [_prof_span.x / 1000.0 / _prof_frames, _prof_span.y / 1000.0 / _prof_frames, _prof_span.z / 1000.0 / _prof_frames]
	_prof_span = Vector3.ZERO
	line += " | t %.0f pipelines %d slow %d worst %.1fms (%s)" % [mission_t, _prof_pipes_win, _prof_slow, _prof_worst_us / 1000.0, _prof_worst]
	_prof_pipes_win = 0
	_prof_slow = 0
	_prof_worst_us = 0
	_prof_worst = ""
	for slot in remotes:
		if Net.is_human(slot):  # how far ahead of the drawn position the BETA AI judges them
			var rp: RemotePilot = remotes[slot]
			line += " | remote %d: delay %.0fms, sim %.1fm ahead at %.0f m/s" % [slot, rp.delay * 1000.0, rp.sim_pos.distance_to(rp.pos), rp.vel.length()]
	print(line)
	_prof_acc.clear()
	_prof_t = 0.0
	_prof_frames = 0


func _wing_debug() -> String:
	var out := ""
	for w in Game.wing:
		if w is Wingman:
			out += "%s:%s L%d T%d A%d/%d  " % [w.callsign, "ok" if w.alive else "DEAD", w.latched, w.parts["torso"], w.ammo["rifle"][0] + w.ammo["rifle"][1], w.ammo["cannon"][0] + w.ammo["cannon"][1]]
	return out


func _gfx_bench_summary() -> void:
	for q in _bench_dts:
		var d: Array = _bench_dts[q]
		if d.size() < 10:
			continue
		var sorted := d.duplicate()
		sorted.sort()
		var sum := 0
		for x in d:
			sum += x
		var mean := sum / 1000.0 / d.size()
		LogBatch.out("GFXBENCH %s: %d frames, mean %.2f ms (%.0f fps), p95 %.2f, p99 %.2f, worst %.2f ms" % [q, d.size(), mean, 1000.0 / mean,
			sorted[int(d.size() * 0.95)] / 1000.0, sorted[int(d.size() * 0.99)] / 1000.0, sorted[-1] / 1000.0])
	_bench_dts.clear()
