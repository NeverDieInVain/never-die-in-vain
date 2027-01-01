extends CanvasLayer
## (no class_name: preload("res://scripts/shader_notice.gd") where it's used, so no editor scan is needed for the class list)
## All temporal modes need motion vectors. Start the two common Forward+ variants
## after the menu opens or at the start of the mission. For a live switch, draw the previous mode
## until they are ready. An older template still uses Godot's first-use compiler.
const READ_T := 2.0  # Only for an unmodified template with no progress API.
const FILE := "user://shader_sets.cfg"
static var _cur: CanvasLayer = null
static var _forced := "--shader-notice" in OS.get_cmdline_user_args()  # (tests: as if never done, and not marked)


# Enable only the shared variants. Do not build a mission or wait for the
# compiler from a menu. Newly created materials still join the normal path.
static var _prime_start := -1
static var _prime_place := ""
static var _prime_progress := -1


static func prime(place: String) -> void:
	if _prime_start >= 0 or _forced or Game.vr_on or DisplayServer.get_name() == "headless":
		return
	if _mode().is_empty() or RenderingServer.get_current_rendering_method() != "forward_plus":
		return
	if not ClassDB.class_has_method("RenderingDevice", "world_prepare_motion_shaders"):
		return
	_prime_start = Time.get_ticks_msec()
	_prime_place = place
	_prime_progress = 0
	RenderingServer.call_on_render_thread(_prime_query)


static func _prime_query() -> void:
	var value := int(ClassDB.class_call_static("RenderingDevice", "world_prepare_motion_shaders"))
	_prime_update.call_deferred(value)


static func _prime_update(value: int) -> void:
	if not is_instance_valid(Game) or not Game.is_inside_tree():
		return
	_prime_progress = value
	var elapsed := Time.get_ticks_msec() - _prime_start
	if value < 0 or value >= 100 or elapsed >= 60000 or is_instance_valid(_cur):
		# The mission rechecks the complete set after creating its materials.
		# Only successful temporal draws can set the saved first-use flag.
		_prime_progress = -1
		print("NDIV SR prewarm ", JSON.stringify({"stage":_prime_place, "ms":elapsed, "progress":value, "ticks":Time.get_ticks_msec()}))
		return
	var timer := Game.get_tree().create_timer(0.125, true, false, true)
	timer.timeout.connect(func():
		if is_instance_valid(Game) and Game.is_inside_tree():
			RenderingServer.call_on_render_thread(_prime_query))


static func menu_progress() -> int:
	return _prime_progress if _prime_start >= 0 and Time.get_ticks_msec() - _prime_start >= 350 else -1


static func mission_started(m: Node) -> void:
	if DisplayServer.get_name() == "headless" or Game.vr_on or _mode().is_empty():
		return
	var start := Time.get_ticks_msec()
	prime("mission")
	var tr := m.get_tree()
	# The loading screen holds the first few world frames and then fades.
	# Report actual dismissal separately from the first SR evaluation.
	await tr.process_frame
	while is_instance_valid(m) and m.is_inside_tree() and (m.get("_building") or LoadingScreen.showing()):
		await tr.process_frame
	if is_instance_valid(m) and m.is_inside_tree():
		await RenderingServer.frame_post_draw
		if is_instance_valid(m) and m.is_inside_tree():
			print("NDIV SR ready ", JSON.stringify({"stage":_prime_place, "mission_ms":Time.get_ticks_msec() - start,
				"ticks":Time.get_ticks_msec(), "screen":bool(m.get("_loading")), "mode":_mode()}))


static func _key() -> String:
	return "motion-v2 %s %s" % [ProjectSettings.get_setting("application/config/version", "0"), RenderingServer.get_current_rendering_driver_name()]


static func due() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	if _forced:
		return true
	var cf := ConfigFile.new()
	return cf.load(FILE) != OK or not bool(cf.get_value("motion", _key(), false))


static func _mode() -> String:
	var id := Game.gfx_pick("res")
	match Game.Upscale.family(id):
		"dlss":
			return "DLAA" if id == "dlssaa" else "DLSS"
		"fsr31":
			return "FSR 3.1"
		"fsr2":
			return "FSR 2"
	return "TAA" if Game.gfx("aa").get("taa", false) else ""


static func _message(n: CanvasLayer, progress: int) -> void:
	var label: Label = n.get_meta("message")
	var mode := _mode()
	n.visible = not mode.is_empty() and progress != 100 and (progress >= 0 or _prime_start < 0)
	var suffix := "   %d%%" % progress if progress >= 0 else ""
	label.text = "PREPARING MOTION SHADERS FOR %s%s\nThe first use may take a moment. Compiled shaders are cached for later missions." % [mode, suffix]


static func _receive(id: int, value: int) -> void:
	if is_instance_valid(_cur) and _cur.get_instance_id() == id:
		_cur.set_meta("polling", false)
		_cur.set_meta("progress", value)
		_message(_cur, value)


static func _query(id: int) -> void:
	# Render thread. Never access the scene tree in this callback.
	var value := int(ClassDB.class_call_static("RenderingDevice", "world_prepare_motion_shaders"))
	_receive.call_deferred(id, value)


static func preparing(m: Node) -> bool:
	return is_instance_valid(_cur) and _cur.get_meta("owner_id", 0) == m.get_instance_id() and _cur.get_meta("preparing", false)


static func hold(m: Node, loading: bool) -> bool:
	if is_instance_valid(_cur):
		if _cur.get_meta("owner_id", 0) == m.get_instance_id():
			_message(_cur, int(_cur.get_meta("progress", -1)))
			return bool(_cur.get_meta("waiting", false))
		_cur.queue_free()
	if not due():
		return false
	_cur = (load("res://scripts/shader_notice.gd") as GDScript).new()
	m.get_tree().root.add_child.call_deferred(_cur)
	_cur.set_meta("owner_id", m.get_instance_id())
	_cur.set_meta("waiting", not loading)
	_message(_cur, -1)
	_run(m, _cur, loading)
	return not loading


static func _run(m: Node, n: CanvasLayer, loading: bool) -> void:
	var tr := m.get_tree()
	if RenderingServer.get_current_rendering_method() == "forward_plus" and ClassDB.class_has_method("RenderingDevice", "world_prepare_motion_shaders"):
		n.set_meta("preparing", true)
		var start := Time.get_ticks_msec()
		var polls := 0
		var frames := 0
		var last := start
		var next := start
		var longest := 0
		while is_instance_valid(m) and m.is_inside_tree() and is_instance_valid(n) and n == _cur:
			var value := int(n.get_meta("progress", 0))
			if value < 0 or value >= 100 or Time.get_ticks_msec() - start > 60000:
				break
			if last >= next and not n.get_meta("polling", false):
				next = last + 33
				n.set_meta("polling", true)
				RenderingServer.call_on_render_thread(_query.bind(n.get_instance_id()))
				polls += 1
			await tr.process_frame
			frames += 1
			var now := Time.get_ticks_msec()
			longest = maxi(longest, now - last)
			last = now
		if not is_instance_valid(n) or n != _cur:
			return
		n.set_meta("preparing", false)
		print("NDIV SR shaders ", JSON.stringify({"mode": _mode(), "loading": loading, "progress": n.get_meta("progress", -1),
			"ms": Time.get_ticks_msec() - start, "frames": frames, "polls": polls, "longest_step_ms": longest}))
	elif not loading:
		await tr.create_timer(READ_T, true, false, true).timeout
	if not is_instance_valid(n) or n != _cur:
		return
	if loading:
		while is_instance_valid(m) and m.is_inside_tree() and (m.get("_building") or LoadingScreen.active()):
			await tr.process_frame
	else:
		n.set_meta("waiting", false)
		if is_instance_valid(m) and m.is_inside_tree() and not _mode().is_empty():
			m._apply_quality()
	for i in 6:  # Mark only after the selected temporal mode draws.
		await RenderingServer.frame_post_draw
	var vp: SubViewport = m.get("world_vp") if is_instance_valid(m) and m.is_inside_tree() else null
	if is_instance_valid(n) and n == _cur and vp != null and not _forced and (vp.use_taa or vp.scaling_3d_mode == Viewport.SCALING_3D_MODE_FSR2):
		var cf := ConfigFile.new()
		cf.load(FILE)
		cf.set_value("motion", _key(), true)
		cf.save(FILE)
	_forced = false
	if is_instance_valid(n):
		n.queue_free()


func _init() -> void:
	layer = 121  # over the loading screen (120)
	process_mode = Node.PROCESS_MODE_ALWAYS
	var bg := ColorRect.new()
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.color = Color(0.02, 0.03, 0.05, 0.94)
	bg.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bg.offset_top = 60
	bg.offset_bottom = 190
	add_child(bg)
	var l := Label.new()
	set_meta("message", l)
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if Game.font != null:
		l.add_theme_font_override("font", Game.font)
	l.add_theme_font_size_override("font_size", 22)
	l.add_theme_color_override("font_color", Color(1.0, 0.86, 0.6))
	bg.add_child(l)
