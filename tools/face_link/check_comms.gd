extends "res://scripts/main.gd"
## PILOT COMMS (scripts/pilot_comms) checked in a flown mission: tools/face_link/check_comms.sh. --comms-check=<dir>: the cases,
## prints COMMS CHECK: PASS / FAIL. --comms-shots=<dir>: pictures (windowed) in the HUD of --gfx=hudstyle:. --comms-perf: frame
## times, off and on. A settings file of its own (--settings-file=), never the player's.
var _cc_bank: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/radio_lines.json"))["lines"]
var _cc_fails: Array = []
var _cc_n := 0


func _ready() -> void:
	await super._ready()
	if hud == null or radio == null:
		return
	if story != null:
		story.beat = story.beat.duplicate()
		story.beat["cues"] = []
	radio.SCRIPT.clear()
	radio.allowed = {}
	_cc_run.call_deferred()


func _cc_arg(n: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(n + "="):
			return a.get_slice("=", 1)
	return ""


func _cc_ok(good: bool, what: String) -> void:
	_cc_n += 1
	print("COMMS %s  %s" % ["ok  " if good else "FAIL", what])
	if not good:
		_cc_fails.append(what)


func _cc_frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _cc_quiet() -> void:
	radio.queue.clear()
	if not radio.current.is_empty():
		radio._end()
	await _cc_frames(2)


func _cc_say(id: String, urgent := false) -> void:
	radio.say(id, _cc_bank[id]["speaker"], _cc_bank[id]["en"], urgent, true, load("res://audio/radio/" + id + ".wav"))


func _cc_ready(who: String, most := 1500) -> bool:
	for i in most:
		if hud._comms.faces.has(who):
			await _cc_frames(2)
			return true
		await get_tree().process_frame
	return false


func _cc_run() -> void:
	while _building or mission_t < 2.0:
		await get_tree().process_frame
	if _cc_arg("--comms-check") != "":
		await _cc_check()
	elif _cc_arg("--comms-shots") != "":
		await _cc_shots(_cc_arg("--comms-shots"))
	else:
		await _cc_perf()
	Game.pilot_comms = Game.CommsMode.OFF
	await _cc_quiet()
	get_tree().quit(_cc_fails.size())


func _cc_check() -> void:
	await _cc_quiet()
	_cc_ok(Game.pilot_comms == Game.CommsMode.OFF and hud._comms == null, "a new player: OFF")
	_cc_ok(not ResourceLoader.has_cached(Game.PILOT_COMMS) and not ResourceLoader.has_cached("res://shaders/pilot_comms_face.gdshader"), "OFF: none of it loaded")
	_cc_say("st_s1_easy")
	await _cc_frames(3)
	_cc_ok(not radio.current.is_empty() and hud._comms == null, "OFF: a line plays, no window")
	Game.pilot_comms = Game.CommsMode.CAMERA
	await _cc_frames(3)
	var c = hud._comms
	_cc_ok(c != null and c.has_window("S1"), "switched on in the middle of a line: the window's up")
	_cc_ok(await _cc_ready("S1"), "S1's face made")
	await _cc_quiet()
	_cc_say("st_s1_easy")
	var open := 0.0
	for i in 90:
		await get_tree().process_frame
		open = maxf(open, c._feed._motion.x)
	_cc_ok(c._on and c._feed.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "S1 filmed")
	_cc_ok(open > 0.1, "the mouth follows the voice (%.2f)" % open)
	# Straight into the next speaker, cutting S1 off.
	_cc_say("st_s7_paddies", true)
	await _cc_quiet()
	_cc_say("st_s7_paddies")
	await _cc_frames(8)
	_cc_ok(c.speaker == "S7" and c.has_window("S7") and not c.has_window("S1"), "the next speaker straight after (%s, on air %s, filmed %s, blocked %s, corner %s)" % [c.speaker, radio.current.slice(0, 2), c._filmed, c._blocked, c._corner_taken(hud)])
	_cc_ok(await _cc_ready("S7"), "S7's face made")
	_cc_ok(c._feed.face == c.faces["S7"] and c.faces["S7"].model.visible and not c.faces["S1"].model.visible, "one face in the picture")
	radio.cut()
	await _cc_frames(3)
	_cc_ok(c.speaker == "" and c._feed.render_target_update_mode == SubViewport.UPDATE_DISABLED, "a line cut off: the window goes, nothing drawn")
	# Words with no clip.
	await _cc_quiet()
	radio.say("zz_none", "S1", "A line with no voice file at all, to be read and not heard.", false, true)
	open = 0.0
	for i in 40:
		await get_tree().process_frame
		open = maxf(open, c._feed._motion.x)
	_cc_ok(c._on and open > 0.05, "no voice file: the mouth moves while it types (%.2f)" % open)
	# Those who keep the still picture.
	for who in ["CP", "KU"]:
		await _cc_quiet()
		radio.say("zz_" + who, who, "Still picture.", false, true)
		await _cc_frames(3)
		_cc_ok(radio.current.is_empty() or not c.has_window(who), "%s keeps the still picture" % who)
	PortraitSwap.folder = Crash.test_path("comms_check_swaps")
	PortraitSwap._listed = true
	PortraitSwap._have = {"s1": true}
	PortraitSwap._faces["s1"] = ImageTexture.create_from_image(Image.create(8, 8, false, Image.FORMAT_RGBA8))
	_cc_ok(c.model_for(c.look_of("S1")) == "", "a picture chosen in the chat stays")
	PortraitSwap._have = {}
	PortraitSwap._faces.clear()
	_cc_ok(c.model_for(c.look_of("S1")) != "", "...and ORIGINAL brings the moving one back")
	var keep: Dictionary = Radio.CAST["S2"].duplicate()
	var lk: Dictionary = PilotFigure.look_for("S2").duplicate()
	for h in ["doge", "frog"]:
		var pet := lk.duplicate()
		pet["head"] = h
		Radio.CAST["S2"]["look"] = pet
		_cc_ok(Chibi.head_of(pet) == h and c.model_for(c.look_of("S2")) == "", "a %s's head keeps the still picture" % h)
	Radio.CAST["S2"] = keep
	for who in ["ME", "01", "02", "03", "S1", "S2", "S3", "S4", "S5", "S6", "S7", "S8"]:
		print("COMMS who   %s: %s" % [who, c.model_for(c.look_of(who)).get_file()])
	# Another screen in the corner.
	await _cc_quiet()
	_cc_say("st_s1_easy")
	await _cc_frames(3)
	var up: bool = c.has_window("S1")
	laser_cam.shown = true
	_cc_ok(up and not c.has_window("S1"), "the Laser-class camera up: the still picture")
	laser_cam.shown = false
	# Its place, in each layout and size: inside the screen, off the radar, the gauges, the objective and the weapon rows.
	var was := [hud.fan, hud.lore, hud.size]
	hud.set_process(false)
	for mode in [1, 2]:
		Game.pilot_comms = mode
		for sz in [Vector2(1280, 720), Vector2(1600, 900), Vector2(1920, 1080), Vector2(2560, 1080)]:
			hud.size = sz
			for lay in ["standard", "ring", "lore"]:
				hud.fan = lay != "standard"
				hud.lore = lay == "lore"
				DamageHolo.top = hud.fan
				DamageHolo.lore = hud.lore
				var r: Rect2 = c.window_rect(hud)
				var near := {"objective": hud._objective_rect(), "damage": DamageHolo.panel_rect(sz.x, sz.y), "roster": Rect2(30, hud.roster_top(), 200, hud._roster_step() * (hud._roster_n() + 1) - 6.0)}
				if lay == "standard":
					near["gauges"] = Rect2(40, sz.y * 0.5 - 70, 360, 280)
					near["radio log"] = Rect2(24, sz.y - 262, minf(560.0, sz.x * 0.45) + 12, 210)
					near["gun rows"] = Rect2(sz.x * 0.5 - 240, sz.y - 246, 480, 44)
				else:
					near["guns"] = HudLore.panel_rect(sz.x, sz.y, 0, 0) if hud.lore else HudFan.panel_rect(sz.x, sz.y, 0, 0)
					near["speed"] = Rect2(sz.x * 0.5 - (HudLore.tape_dx(sz.x) + 134 if hud.lore else HudFan.tape_dx(sz.x) + 134), sz.y * 0.5 - 30, 134, 90)
					if not hud.lore:
						near["mode figure"] = mode_rect(sz)
						near["right guns"] = HudFan.panel_rect(sz.x, sz.y, 1, 0)
						near["radio log"] = Rect2(24, sz.y - 262, minf(560.0, sz.x * 0.45) + 12, 210)
				var hits := near.keys().filter(func(k: String) -> bool: return r.intersects(near[k]))
				_cc_ok(hits.is_empty() and Rect2(Vector2.ZERO, sz).encloses(r) and r.size.y >= 95.0, "%s %s %s: %s %s" % [Game.COMMS_NAMES[mode], lay, sz, r, hits])
	hud.fan = was[0]
	hud.lore = was[1]
	hud.size = was[2]
	DamageHolo.top = hud.fan
	DamageHolo.lore = hud.lore
	hud.set_process(true)
	Game.pilot_comms = Game.CommsMode.CAMERA
	# The pause menu.
	await _cc_quiet()
	_cc_say("st_s1_c_south")
	await _cc_frames(20)
	get_tree().paused = true
	var age: float = c._age
	await _cc_frames(20)
	_cc_ok(c._age == age and c.speaker == "S1", "paused: held")
	get_tree().paused = false
	await _cc_frames(5)
	_cc_ok(c._age > age and c._on, "...and goes on")
	# Lost.
	player.alive = false
	await _cc_frames(3)
	_cc_ok(not c.has_window("S1") and not c._on, "lost: the still picture")
	player.alive = true
	await _cc_quiet()
	# The settings.
	var row := SettingsRows.row("pilot_comms")
	row["step"].call(1)
	_cc_ok(row["value"].call() == "VN LARGE" and int(Game.get_setting("display", "pilot_comms", -1)) == 2, "the row steps and saves")
	Game.pilot_comms = Game.CommsMode.OFF
	Game.load_settings()
	_cc_ok(Game.pilot_comms == Game.CommsMode.VN, "read back from the file")
	row["step"].call(1)
	await _cc_frames(3)
	_cc_ok(row["value"].call() == "OFF" and hud._comms == null, "OFF again: it's gone")
	Game.save_setting("display", "pilot_comms", 2)
	Game.load_settings()
	var cf := ConfigFile.new()
	cf.load(Game._settings_file)
	cf.erase_section("display")  # (RESET TO DEFAULTS, SettingsRows.reset_all)
	cf.save(Game._settings_file)
	Game.load_settings()
	await _cc_frames(3)
	_cc_ok(Game.pilot_comms == Game.CommsMode.OFF and hud._comms == null, "RESET TO DEFAULTS: OFF")
	print("COMMS CHECK: %s  %d checks %s" % ["PASS" if _cc_fails.is_empty() else "FAIL", _cc_n, str(_cc_fails)])


func _cc_shots(dir: String) -> void:
	for mode in 3:
		await _cc_quiet()
		Game.pilot_comms = mode
		await _cc_frames(3)
		for id in ["st_s1_easy", "st_s7_paddies"]:
			await _cc_quiet()
			_cc_say(id)
			if mode > 0:
				await _cc_ready(String(_cc_bank[id]["speaker"]))
			await get_tree().create_timer(1.3).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(dir.path_join("%s_%s_%s.png" % [_cc_arg("--shot-name"), ["off", "camera", "vn"][mode], _cc_bank[id]["speaker"]]))
			print("COMMS shot %s %s window %s" % [mode, id, str(hud._comms.window_rect(hud)) if mode > 0 else "-"])


func _cc_perf() -> void:
	const IDS := ["st_s1_easy", "st_s2_akita", "st_s7_paddies", "st_s5_quiet", "st_s1_c_south", "st_s7_keepcoming"]
	Game.pilot_comms = Game.CommsMode.OFF
	for pass_n in 4:
		var on := pass_n % 2 == 1
		await _cc_quiet()
		var rid := get_viewport().get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(rid, true)
		var t0 := Time.get_ticks_usec()
		if on:
			Game.pilot_comms = Game.CommsMode.VN
			print("COMMS PERF switched on in %.1f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
			RenderingServer.viewport_set_measure_render_time(hud._comms._feed.get_viewport_rid(), true)
		else:
			Game.pilot_comms = Game.CommsMode.OFF
		var all := PackedFloat32Array()
		var worst := []
		var cpu := 0.0
		var gpu := 0.0
		for id in IDS:
			await _cc_quiet()
			_cc_say(id)
			var last := Time.get_ticks_usec()
			var top := 0.0
			for i in 220:
				await get_tree().process_frame
				var now := Time.get_ticks_usec()
				all.append((now - last) / 1000.0)
				top = maxf(top, (now - last) / 1000.0)
				last = now
				if on:
					var fr: RID = hud._comms._feed.get_viewport_rid()
					cpu += RenderingServer.viewport_get_measured_render_time_cpu(fr)
					gpu += RenderingServer.viewport_get_measured_render_time_gpu(fr)
			worst.append("%s %.1f" % [_cc_bank[id]["speaker"], top])
		all.sort()
		var sum := 0.0
		for v in all:
			sum += v
		print("COMMS PERF %s  mean %.2f ms  median %.2f  p99 %.2f  max %.2f  window cpu %.3f gpu %.3f  worst by line %s  ram %.0f MB vram %.0f MB" % ["ON " if on else "OFF", sum / all.size(), all[all.size() / 2], all[int(all.size() * 0.99)], all[all.size() - 1],
			cpu / all.size(), gpu / all.size(), str(worst), OS.get_static_memory_usage() / 1048576.0, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])


func mode_rect(sz: Vector2) -> Rect2:
	var s := roundf(ModeFigure.BASE * clampf(sz.y / 720.0, 0.85, 1.6))
	return Rect2(56.0, sz.y * 0.5 + 62.0 - s, s, s)
