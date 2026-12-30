extends CanvasLayer
## (no class_name: preload("res://scripts/shader_notice.gd") where it's used, so no editor scan is needed for the class list)
## THE FIRST FSR 2 / TAA (players on 0.7.13, 2026-12-29: "crash when switching graphics to FSR 2", NDIV-9M a freeze as a mission came up).
## Both want motion vectors, and the engine then makes a second set of shaders for every material in the mission, all in one frame:
## 71 s with nothing drawn in the built 0.8.0 here (DirectX 12, RTX 4090, 2026-12-29), 32 s on Vulkan, longer on a slow CPU. Kept on
## disk after that. Closed from Task Manager in the middle it isn't, and the next load stops the same way. The stop is the engine's;
## this says what it is, before it comes. Shown once for each version of the game and renderer: a finished one is marked in FILE.

const READ_T := 2.0  # s
const FILE := "user://shader_sets.cfg"
static var _cur: CanvasLayer = null
static var _forced := "--shader-notice" in OS.get_cmdline_user_args()  # (tests: as if never done, and not marked)


static func _key() -> String:
	return "%s %s" % [ProjectSettings.get_setting("application/config/version", "0"), RenderingServer.get_current_rendering_driver_name()]


static func due() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	if _forced:
		return true
	var cf := ConfigFile.new()
	return cf.load(FILE) != OK or not bool(cf.get_value("motion", _key(), false))


## main._apply_quality, FSR 2 or TAA picked: true if it's to wait, called again once the notice has been drawn. As a mission loads nothing
## waits: the notice stays over the loading screen until the first frames are done.
static func hold(m: Node, loading: bool) -> bool:
	if _cur != null and is_instance_valid(_cur):
		return bool(_cur.get_meta("waiting", false))
	if not due():
		return false
	_cur = (load("res://scripts/shader_notice.gd") as GDScript).new()
	m.get_tree().root.add_child.call_deferred(_cur)
	_cur.set_meta("waiting", not loading)
	_run(m, _cur, loading)
	return not loading


static func _run(m: Node, n: CanvasLayer, loading: bool) -> void:
	var tr := m.get_tree()
	if loading:
		while is_instance_valid(m) and (not m.is_inside_tree() or m.get("_building") or LoadingScreen.active()):
			await tr.process_frame
	else:
		await tr.create_timer(READ_T, true, false, true).timeout  # (time to read it; and stepped on past FSR 2 / TAA in the meantime, nothing stops)
		n.set_meta("waiting", false)
		if is_instance_valid(m) and m.is_inside_tree():
			m._apply_quality()
	for i in 6:  # (the new shaders' first frames: the stop's in these)
		await RenderingServer.frame_post_draw
	var vp: SubViewport = m.get("world_vp") if is_instance_valid(m) and m.is_inside_tree() else null
	if vp != null and not _forced and (vp.use_taa or vp.scaling_3d_mode == Viewport.SCALING_3D_MODE_FSR2):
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
	bg.color = Color(0.02, 0.03, 0.05, 0.94)
	bg.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bg.offset_top = 60
	bg.offset_bottom = 190
	add_child(bg)
	var l := Label.new()
	l.text = "PREPARING GRAPHICS FOR FSR 2 / TAA\nThe game can stop for a few minutes here, longer on a slow PC. It hasn't crashed: please don't close it.\nThis only happens the first time."
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if Game.font != null:
		l.add_theme_font_override("font", Game.font)
	l.add_theme_font_size_override("font_size", 22)
	l.add_theme_color_override("font_color", Color(1.0, 0.86, 0.6))
	bg.add_child(l)
