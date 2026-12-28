extends SceneTree
## Integration smoke test. Use an isolated test profile as shown in docs/custom_missions.md.
var out = OS.get_environment("NDIV_CUSTOM_TEST")
var which = OS.get_environment("NDIV_CUSTOM_MODE")


func _initialize():
	if not out.is_absolute_path() or not DirAccess.dir_exists_absolute(out):
		push_error("Set NDIV_CUSTOM_TEST to a new test output directory before running.")
		quit(1)
		return
	_run.call_deferred()


func _run():
	create_timer(300.0).timeout.connect(func(): push_error("MISSION timeout"); quit(1))
	var custom = load("res://scripts/custom_missions/sortie.gd")
	if not custom or not custom.can_instantiate() or "SCRIPT ERROR:" in FileAccess.get_file_as_string(out.path_join("game.log")):
		quit(1)
		return
	root.get_node("Pilots")._slots_test = true
	change_scene_to_file("res://menu.tscn")
	await scene_changed
	var menu = current_scene
	var page = menu.get_node("CustomMissions")
	if menu.welcome.visible:
		menu.welcome.close()
	if menu.ac_panel.visible:
		menu.ac_panel.close()
	if root.get_node("Game").fps_counter:
		root.get_node("Game").fps_counter.set_mode(0)
	await create_timer(1.2).timeout
	for i in 10:
		await process_frame
	await shot("menu")
	for btn in menu._pages.main.get_children():
		if btn is Button and btn.text == "CUSTOM MISSIONS":
			btn.pressed.emit()
	if menu._page != "missions" or page.launch.disabled:
		push_error("Opening Custom Missions failed. " + page.details.text)
		quit(1)
		return
	await shot("select")
	for btn in page.page.get_children():
		if btn is Button and btn.text == "FIVE LANTERNS AT SAKAIGAWA":
			btn.pressed.emit()
	if page.launch.disabled or page.reader.plan.map != "sakaigawa" or page.reader.plan.title != "Five Lanterns at Sakaigawa":
		push_error("Bundled Five Lanterns mission missing or invalid. " + page.details.text)
		quit(1)
		return
	print("PASS Five Lanterns menu selection")
	page.select(page.EXAMPLES[0])
	var cases = {"invalid": "{", "duplicate": '{"a": 1,"a": 3}', "missing": '{}'}
	var valid = page.reader.plan.duplicate(true)
	for k in ["unit", "locked", "order", "timing", "schema", "heading", "id", "count", "marker", "shape"]:
		var p = valid.duplicate(true)
		match k:
			"unit": p.groups.steel.unit = "invalid"
			"locked": p.start.takeover = ["steel"]
			"order": p.groups.taka.orders = [{"do":"advance"}]
			"timing": p.groups.taka.arrival_s = -4
			"schema": p.script = "foo"
			"heading": p.groups.taka.heading_deg = "NaN"
			"id": p.groups["Bad ID"] = {}
			"count": p.groups.north.count = 10001
			"marker": p.groups.taka.orders[0].via = ["bad_marker"]
			"shape": p.groups.taka = 9
		cases[k] = JSON.stringify(p)
	for k in cases:
		var path = out.path_join("invalid_%s.json" % k)
		var file = FileAccess.open(path, FileAccess.WRITE)
		file.store_string(cases[k])
		file.close()
		page.picker.file_selected.emit(path)
		print("VALIDATION ", k, " ", page.reader.error)
		if not page.launch.disabled:
			quit(1)
			return
	page.select(page.EXAMPLES[1])
	if page.launch.disabled:
		push_error(page.details.text)
		quit(1)
		return
	var external = OS.get_environment("NDIV_CUSTOM_PLAN")
	if external.is_empty():
		external = page.EXAMPLES[1 if which.begins_with("fight") else 0]
	page.picker.file_selected.emit(external)
	if page.launch.disabled:
		push_error(page.details.text)
		quit(1)
		return
	print("PASS menu, both examples, validation and external JSON")
	if which == "menu":
		quit()
		return
	if which == "pilot":
		if not page.fly.visible:
			push_error("No cockpit launch button")
			quit(1)
			return
		page.fly.pressed.emit()
	else:
		page.launch.pressed.emit()
	await scene_changed
	var m = current_scene
	while m.get("director") == null or not m.director.running:
		await process_frame
	await exercise(m)


func shot(id):
	if DisplayServer.get_name() != "headless":
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join(id + ".png"))


func exercise(m):
	print("CUSTOM STARTED ", m.name)
	var d = m.director
	while d.tick < 45:
		await physics_frame
	await shot("direct" if which=="pilot" else "watch")
	print("SPECTATOR ", d.tick, " owner ", d.owner_slot, " seats ", d.seats.size())
	if d.seats.is_empty() or which.begins_with("full"):
		while d.status == "running" and d.tick < d.hz * 181:
			await physics_frame
		print("WATCH ONLY ", d.status, " ", d.results, " tick ", d.tick)
		if d.status == "running" or d.owner_slot or not d.view.summary:
			quit(1)
			return
		d.finish()
		await scene_changed
		await create_timer(1.0).timeout
		_check_return()
		return
	if which.begins_with("fight"):
		while d.tick < 25 * d.hz:
			await physics_frame
		await shot("contact")
		print("AI SHOTS ", d.seats[1].shots)
	var s = d.seats[1]
	var identity = s.pilot.get_instance_id()
	if which=="pilot":
		if d.owner_slot!=1 or d.entered!=0 or m.player!=s.pilot or m.weapons!=s.weapons or not m.sensor_cam.current or not m.hud.visible or d.view.camera.current:
			push_error("Direct launch started in spectator or lost the native pilot")
			quit(1)
			return
		print("PASS native pilot at launch")
	else:
		if d.owner_slot:
			push_error("Watch Battle must start in spectator mode")
			quit(1)
			return
		key(KEY_T, true)
		await create_timer(1.0).timeout
		key(KEY_T, false)
	print("SEATED ", d.owner_slot, " input ", s.pilot.input_enabled, " cockpit ", m.sensor_cam.current)
	if d.owner_slot != 1 or not s.pilot.input_enabled or not m.sensor_cam.current:
		quit(1)
		return
	await shot("cockpit")
	var side = 1 if s.weapons.hand_gun_out(0) else 0
	var trigger = "fire_l" if side==0 else "fire_r"
	var gun = s.weapons.guns.arms[side]
	var before = gun.left
	Input.action_press(trigger)
	Input.action_press("fwd")
	for i in 30:
		await physics_frame
	Input.action_release(trigger)
	Input.action_release("fwd")
	print("FIRE ", before, " -> ", gun.left, " velocity ", s.pilot.vel)
	await shot("fire")
	key(KEY_T, true)
	key(KEY_T, false)
	await physics_frame
	var deployed = s.weapons.use_pintles
	key(KEY_T, true)
	key(KEY_T, false)
	key(KEY_R, true)
	key(KEY_R, false)
	await physics_frame
	print("PINTLES ", deployed, " RELOAD ", gun.reload)
	if gun.reload <= 0 or not deployed:
		quit(1)
		return
	s.pilot.take_damage("torso", 9.0, "tank")
	key(KEY_F3, true)
	key(KEY_F3, false)
	await process_frame
	print("CHASE ", m.chase)
	if not m.chase:
		quit(1)
		return
	key(KEY_BACKSPACE, true)
	key(KEY_BACKSPACE, false)
	for i in 3:
		await physics_frame
	print("RELEASE ", d.owner_slot, " AI ", s.pilot.auto)
	if d.owner_slot or s.pilot.auto.is_empty() or gun.left >= before or s.pilot.get_instance_id() != identity or s.pilot.parts.torso >= 150 or gun.reload <= 0:
		quit(1)
		return
	key(KEY_T, true)
	await create_timer(0.85).timeout
	key(KEY_T, false)
	print("RETAKE ", d.owner_slot, " HP ", m.player.parts.torso, " RELOAD ", gun.reload)
	if m.player != s.pilot or d.owner_slot != 1 or m.weapons != s.weapons:
		quit(1)
		return
	key(KEY_BACKSPACE, true)
	key(KEY_BACKSPACE, false)
	for i in 3:
		await physics_frame
	key(KEY_TAB, true)
	key(KEY_TAB, false)
	key(KEY_T, true)
	await create_timer(0.85).timeout
	key(KEY_T, false)
	print("SECOND ", d.owner_slot, " input ", m.player.input_enabled)
	await shot("second")
	if d.owner_slot != 2 or m.player != d.seats[2].pilot or not m.player.input_enabled:
		quit(1)
		return
	for seat in d.seats.values():
		print("MODEL ", seat.id, " ", seat.model.style)
		if seat.model.style != d.groups[seat.group].spec.unit:
			push_error("Wrong TSF model for " + seat.id)
			quit(1)
			return
	m.player.kill("SELF-DESTRUCT")
	for i in 3:
		await physics_frame
	print("DEATH ", d.owner_slot)
	if d.owner_slot:
		quit(1)
		return
	key(KEY_ESCAPE, true)
	key(KEY_ESCAPE, false)
	await process_frame
	print("PAUSED ", d.paused)
	if not d.paused:
		quit(1)
		return
	key(KEY_ENTER, true)
	key(KEY_ENTER, false)
	await scene_changed
	await create_timer(1.0).timeout
	_check_return()


func _check_return():
	var log_text = FileAccess.get_file_as_string(out.path_join("game.log"))
	if root.get_node("Game").has_meta("custom_rifle") or current_scene.scene_file_path != "res://menu.tscn" or "SCRIPT ERROR:" in log_text or "ERROR:" in log_text:
		push_error("Check the custom sortie log and return scene.")
		quit(1)
	else:
		print("PASS returned to ", current_scene.name)
		quit()


func key(code, down):
	var event = InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	root.push_input(event)
