extends Control
## THE CUTSCENE VIEWER (the main menu's CUTSCENES, SETTINGS > DEBUG SCENES > CINEMATIC > CUTSCENE VIEWER,
## or `-- --cutscene=<id>`): a cutscene (data/cutscenes/<id>.json, scripts/cutscene.gd) played in its own
## world (scripts/cutscene_stage.gd), with a timeline to scrub, frame stepping, and NOTES: pause on a
## frame, press N, write what should happen there ("turn the TSF 180 with a QD manoeuvre"); the note,
## the frame number and a still of it go to data/cutscenes/notes/<id>.json (scripts/cutscene_notes.gd),
## where Claude reads them, makes the change, and marks them done with a reply.
##
## Keys: Space play / pause; Left / Right one frame (Shift: 10); Home / End; [ / ] slower / faster;
## N a note at this frame; F the free camera (right-drag to look, WASD to fly, Q / E down / up, Shift fast;
## F again back on the director's camera); V the picture's filter (clean / VHS / gun camera); L the list
## of cutscenes; Esc back to the menu.
##
## Tests / renders (headless can't render: run these windowed, muted):
##   --cutscene=<id>              which one (default the first)
##   --cs-shots=<dir>             saves frames as <dir>/<id>_f<NNNN>.png, then quits
##   --cs-live=<s>                each shot played live over the s before it (flashes, blood, smoke), not seeked to
##   --cs-frames=0,45,90          ...those frames (default: every --cs-every= s, 0.5)
##   --cs-ui=off                  ...the picture alone, no timeline or panel
##   --cs-res=2560x1440           the clean picture rendered at that size (stills for thumbnails; pair with --resolution)
##   --cs-filter=vhs              start on that filter
##   --cs-play                    start playing
##   --cs-movie                   play once with no UI, then quit (with --write-movie <file.avi> --fixed-fps 30)

const FILTERS := ["clean", "vhs", "gun_cam", "broadcast"]
const FILTER_NAMES := {"clean": "CLEAN", "vhs": "VHS ARCHIVE", "gun_cam": "GUN CAMERA", "broadcast": "TV BROADCAST"}
const RES := {"clean": Vector2i(1280, 720), "vhs": Vector2i(400, 300), "gun_cam": Vector2i(320, 240), "broadcast": Vector2i(800, 500)}
const SPEEDS := [0.1, 0.25, 0.5, 1.0, 2.0]
const BAR_H := 132.0
const PANEL_W := 360.0
const AMBER := Color(1.0, 0.72, 0.28)
const CYAN := Color(0.45, 0.85, 1.0)
const DIM := Color(0.62, 0.68, 0.74)
const DONE := Color(0.45, 0.9, 0.5)
const BG := Color(0.04, 0.05, 0.07, 0.94)

var cs: Cutscene
var notes: CutsceneNotes
var stage: CutsceneStage
var vp: SubViewport
var pic: TextureRect
var _mat: ShaderMaterial
var over: Control
var bar: Control
var panel: VBoxContainer
var note_list: VBoxContainer
var _time_lbl: Label
var _play_btn: Button
var _speed_btn: Button
var _filter_btn: Button
var _cam_btn: Button
var _title_lbl: Label
var _dialog: Window
var _dialog_text: TextEdit
var _picker: Window
var playing := false
var speed_i := 3
var filter := "clean"
var _wall := 0.0
var _scrubbing := false
var _ui := true
var _shots := ""
var _shot_frames: Array = []
var _shot_i := 0
var _shot_wait := 0
var _res_clean := Vector2i.ZERO  # (--cs-res=WxH: the clean filter rendered at that size instead of 1280x720)
var _shot_live := 0.0  # (--cs-live=<s>: each still played live over the s before it: muzzle flashes, blood, smoke, as playing)
var _look_drag := false
var _fc_yaw := 0.0
var _fc_pitch := 0.0
var _leaving := false
var _hover_note := -1
var _filter_forced := false
var _movie := false


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var want := ""
	var every := 0.5
	var frames_arg := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--cutscene="):
			want = a.substr(11)
		elif a.begins_with("--cs-shots="):
			_shots = a.substr(11)
		elif a.begins_with("--cs-live="):
			_shot_live = float(a.substr(10))
		elif a.begins_with("--cs-frames="):
			frames_arg = a.substr(12)
		elif a.begins_with("--cs-every="):
			every = float(a.substr(11))
		elif a.begins_with("--cs-res="):
			var wh := a.substr(9).split("x")
			_res_clean = Vector2i(int(wh[0]), int(wh[1]))
		elif a == "--cs-ui=off":
			_ui = false
		elif a.begins_with("--cs-filter="):
			filter = a.substr(12)
			_filter_forced = true
		elif a == "--cs-play":
			playing = true
		elif a == "--cs-movie":  # (with --write-movie: plays it once, the picture alone, then quits)
			playing = true
			_ui = false
			_movie = true
	if not _ui and Game.fps_counter != null:
		Game.fps_counter.visible = false  # (the picture alone: the FPS counter setting stays out of renders and recordings)
	if want == "" and DebugScenes.current != "":
		want = String(DebugScenes.preset(DebugScenes.current).get("cutscene", ""))
	if want == "":
		var all := Cutscene.list()
		want = String(all[0]["id"]) if not all.is_empty() else ""
	_build_ui()
	_open(want)
	if _shots != "":
		DirAccess.make_dir_recursive_absolute(_shots)
		if frames_arg != "":
			for f in frames_arg.split(","):
				_shot_frames.append(int(f))
		else:
			var t := 0.0
			while t <= cs.length + 0.0001:
				_shot_frames.append(cs.frame_of(t))
				t += every
		sound_off()


func sound_off() -> void:
	if stage != null:
		stage.sound = false


func _open(p_id: String) -> void:
	var c := Cutscene.load_id(p_id)
	if c == null:
		_title_lbl.text = "NO CUTSCENE '%s' (data/cutscenes/)" % p_id
		return
	cs = c
	if not _filter_forced:
		filter = cs.filter
	notes = CutsceneNotes.load_for(cs.id)
	if stage != null:
		stage.get_parent().remove_child(stage)
		stage.queue_free()
	stage = CutsceneStage.new()
	vp.add_child(stage)
	stage.open(cs)
	if _shots != "":
		stage.sound = false
	_set_filter(filter)
	_title_lbl.text = "%s   [%s]" % [cs.title.to_upper(), cs.id]
	_fill_notes()
	_sync_cam_from_stage()


# --- The picture --------------------------------------------------------------------------------------------

func _build_ui() -> void:
	var bgr := ColorRect.new()
	bgr.color = Color.BLACK
	bgr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bgr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bgr)
	vp = SubViewport.new()
	vp.own_world_3d = true
	vp.size = _res_of("clean")
	vp.msaa_3d = Viewport.MSAA_2X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.audio_listener_enable_3d = true
	add_child(vp)
	pic = TextureRect.new()
	pic.texture = vp.get_texture()
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.mouse_filter = Control.MOUSE_FILTER_STOP
	pic.gui_input.connect(_pic_input)
	_mat = ShaderMaterial.new()
	_mat.shader = filter_shader()
	pic.material = _mat
	add_child(pic)
	over = Control.new()
	over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	over.draw.connect(_draw_over)
	add_child(over)
	# The bar: transport, the timeline.
	bar = Control.new()
	bar.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(bar)
	var bbg := ColorRect.new()
	bbg.color = BG
	bbg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bbg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(bbg)
	var row := HBoxContainer.new()
	row.position = Vector2(12, 8)
	row.add_theme_constant_override("separation", 6)
	bar.add_child(row)
	row.add_child(_btn("|<", func(): _seek_frame(0)))
	row.add_child(_btn("< F", func(): _step(-1)))
	_play_btn = _btn("PLAY", func(): _toggle_play())
	_play_btn.custom_minimum_size = Vector2(84, 0)
	row.add_child(_play_btn)
	row.add_child(_btn("F >", func(): _step(1)))
	row.add_child(_btn(">|", func(): _seek_frame(cs.frames())))
	_speed_btn = _btn("x1", func(): _set_speed((speed_i + 1) % SPEEDS.size()))
	_speed_btn.custom_minimum_size = Vector2(64, 0)
	row.add_child(_speed_btn)
	_filter_btn = _btn("CLEAN", func(): _set_filter(FILTERS[(FILTERS.find(filter) + 1) % FILTERS.size()]))
	_filter_btn.custom_minimum_size = Vector2(130, 0)
	row.add_child(_filter_btn)
	_cam_btn = _btn("DIRECTOR CAM", func(): _toggle_free_cam())
	_cam_btn.custom_minimum_size = Vector2(130, 0)
	row.add_child(_cam_btn)
	var nb := _btn("+ NOTE (N)", func(): _open_note())
	nb.add_theme_color_override("font_color", AMBER)
	row.add_child(nb)
	row.add_child(_btn("CUTSCENES (L)", func(): _open_picker()))
	row.add_child(_btn("MENU", func(): _back()))
	_time_lbl = Label.new()
	_time_lbl.add_theme_font_size_override("font_size", 15)
	_time_lbl.add_theme_color_override("font_color", CYAN)
	row.add_child(_time_lbl)
	var tl := Control.new()
	tl.name = "Timeline"
	tl.mouse_filter = Control.MOUSE_FILTER_STOP
	tl.draw.connect(_draw_timeline.bind(tl))
	tl.gui_input.connect(_timeline_input.bind(tl))
	tl.mouse_exited.connect(func(): _hover_note = -1; tl.queue_redraw())
	bar.add_child(tl)
	_title_lbl = Label.new()
	_title_lbl.add_theme_font_size_override("font_size", 14)
	_title_lbl.add_theme_color_override("font_color", AMBER)
	bar.add_child(_title_lbl)
	# The notes panel (right).
	var pbg := PanelContainer.new()
	pbg.name = "NotesPanel"
	var sb := StyleBoxFlat.new()
	sb.bg_color = BG
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	pbg.add_theme_stylebox_override("panel", sb)
	add_child(pbg)
	panel = VBoxContainer.new()
	pbg.add_child(panel)
	var hl := Label.new()
	hl.text = "NOTES"
	hl.add_theme_color_override("font_color", AMBER)
	hl.add_theme_font_size_override("font_size", 16)
	panel.add_child(hl)
	var hint := Label.new()
	hint.text = "Pause on a frame, press N and say what should happen. Click a note to jump to it."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_color_override("font_color", DIM)
	hint.add_theme_font_size_override("font_size", 12)
	panel.add_child(hint)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(sc)
	note_list = VBoxContainer.new()
	note_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	note_list.add_theme_constant_override("separation", 8)
	sc.add_child(note_list)
	resized.connect(_layout)
	_layout()


func _btn(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 14)
	b.pressed.connect(cb)
	return b


func _layout() -> void:
	var s := size
	var pw := PANEL_W if _ui else 0.0
	var bh := BAR_H if _ui else 0.0
	pic.position = Vector2.ZERO
	pic.size = Vector2(s.x - pw, s.y - bh)
	over.position = pic.position
	over.size = pic.size
	bar.visible = _ui
	bar.position = Vector2(0, s.y - bh)
	bar.size = Vector2(s.x, bh)
	var tl: Control = bar.get_node("Timeline")
	tl.position = Vector2(12, 48)
	tl.size = Vector2(s.x - 24, 56)
	_title_lbl.position = Vector2(14, bh - 24)
	var pp: Control = get_node("NotesPanel")
	pp.visible = _ui
	pp.position = Vector2(s.x - pw, 0)
	pp.size = Vector2(pw, s.y - bh)


## Where the picture actually is on screen (kept to its aspect inside pic's rect).
func pic_rect() -> Rect2:
	var vs := Vector2(vp.size)
	var r := Rect2(pic.position, pic.size)
	var k := minf(r.size.x / vs.x, r.size.y / vs.y)
	var sz := vs * k
	return Rect2(r.position + (r.size - sz) * 0.5, sz)


func _res_of(f: String) -> Vector2i:
	return _res_clean if f == "clean" and _res_clean != Vector2i.ZERO else RES[f]


func _set_filter(f: String) -> void:
	if not FILTERS.has(f):
		f = "clean"
	filter = f
	vp.size = _res_of(f)
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR if f == "vhs" else (CanvasItem.TEXTURE_FILTER_NEAREST if f == "gun_cam" else CanvasItem.TEXTURE_FILTER_LINEAR)
	vp.msaa_3d = Viewport.MSAA_2X if f == "clean" else Viewport.MSAA_DISABLED
	_mat.set_shader_parameter("mode", FILTERS.find(f))
	_mat.set_shader_parameter("res", Vector2(RES[f]))
	if _filter_btn != null:
		_filter_btn.text = FILTER_NAMES[f]


func _set_speed(i: int) -> void:
	speed_i = i
	_speed_btn.text = "x%s" % str(SPEEDS[i])


# --- The clock ----------------------------------------------------------------------------------------------

func frame() -> int:
	return cs.frame_of(stage.clock) if stage != null else 0


func _toggle_play() -> void:
	if cs == null:
		return
	if not playing and stage.clock >= cs.length - 0.0001:
		stage.seek(0.0)
	playing = not playing


func _seek_frame(f: int) -> void:
	if cs == null:
		return
	playing = false
	stage.seek(cs.t_of(clampi(f, 0, cs.frames())))


## One frame on (played: the muzzle flashes, the rounds) or back (a seek).
func _step(n: int) -> void:
	if cs == null:
		return
	playing = false
	var f := clampi(frame() + n, 0, cs.frames())
	if n == 1:
		stage.advance(cs.t_of(f) - stage.clock, true)
	else:
		stage.seek(cs.t_of(f))


func _process(dt: float) -> void:
	_wall += dt
	_mat.set_shader_parameter("t", _wall)
	if cs == null or stage == null:
		return
	if _shots != "":
		_shot_step()
		return
	if playing:
		stage.advance(dt * float(SPEEDS[speed_i]), true)
		if stage.clock >= cs.length - 0.0001:
			playing = false
			if _movie:
				get_tree().quit()
	else:
		stage.advance(0.0, false)
	if stage.free_cam:
		_fly(dt)
	_play_btn.text = "PAUSE" if playing else "PLAY"
	_time_lbl.text = "  FRAME %d / %d    %.2f s / %.2f s    %d fps" % [frame(), cs.frames(), stage.clock, cs.length, cs.fps]
	(bar.get_node("Timeline") as Control).queue_redraw()
	over.queue_redraw()


func _shot_step() -> void:
	# (each frame: seek, let it render two frames, save)
	if _shot_i >= _shot_frames.size():
		LogBatch.out("CUTSCENE SHOTS: %d frames of %s in %s" % [_shot_frames.size(), cs.id, _shots])
		get_tree().quit()
		return
	var f: int = _shot_frames[_shot_i]
	if _shot_wait == 0:
		if _shot_live > 0.0:
			stage.seek(maxf(cs.t_of(f) - _shot_live, 0.0))
			stage.advance(cs.t_of(f) - stage.clock, true)
		else:
			stage.seek(cs.t_of(f))
		_shot_wait = 1
		over.queue_redraw()
		(bar.get_node("Timeline") as Control).queue_redraw()
		_time_lbl.text = "  FRAME %d / %d    %.2f s / %.2f s" % [f, cs.frames(), stage.clock, cs.length]
		return
	_shot_wait += 1
	if _shot_wait < 4:
		stage.advance(0.0, false)
		return
	var img := (vp.get_texture() if _res_clean != Vector2i.ZERO else get_viewport().get_texture()).get_image()  # (--cs-res: the picture at its own size, whatever the window)
	if img != null:
		img.save_png("%s/%s_f%04d.png" % [_shots, cs.id, f])
	_shot_wait = 0
	_shot_i += 1


# --- Input --------------------------------------------------------------------------------------------------

func _unhandled_input(e: InputEvent) -> void:
	if _leaving or (_dialog != null and _dialog.visible) or (_picker != null and _picker.visible):
		return
	if e is InputEventKey and e.pressed:
		var k := e as InputEventKey
		var big := 10 if k.shift_pressed else 1
		match k.keycode:
			KEY_SPACE:
				if not k.echo:
					_toggle_play()
			KEY_RIGHT, KEY_PERIOD:
				for i in big:
					_step(1)
			KEY_LEFT, KEY_COMMA:
				_step(-big)
			KEY_HOME:
				_seek_frame(0)
			KEY_END:
				_seek_frame(cs.frames())
			KEY_BRACKETLEFT:
				_set_speed(maxi(speed_i - 1, 0))
			KEY_BRACKETRIGHT:
				_set_speed(mini(speed_i + 1, SPEEDS.size() - 1))
			KEY_N:
				if not k.echo:
					_open_note()
			KEY_F:
				if not k.echo:
					_toggle_free_cam()
			KEY_V:
				if not k.echo:
					_set_filter(FILTERS[(FILTERS.find(filter) + 1) % FILTERS.size()])
			KEY_L:
				if not k.echo:
					_open_picker()
			KEY_H:
				if not k.echo:
					_ui = not _ui
					_layout()
			KEY_ESCAPE:
				_back()
		get_viewport().set_input_as_handled()


func _pic_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			_look_drag = mb.pressed
			if mb.pressed and not stage.free_cam:
				_toggle_free_cam()
		elif mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and not stage.free_cam:
			_toggle_play()
	elif e is InputEventMouseMotion and _look_drag and stage.free_cam:
		var mm := e as InputEventMouseMotion
		_fc_yaw -= mm.relative.x * 0.004
		_fc_pitch = clampf(_fc_pitch - mm.relative.y * 0.004, -1.5, 1.5)
		stage.cam.global_rotation = Vector3(_fc_pitch, _fc_yaw, 0)


func _toggle_free_cam() -> void:
	stage.free_cam = not stage.free_cam
	if stage.free_cam:
		_sync_cam_from_stage()
	_cam_btn.text = "FREE CAM (F)" if stage.free_cam else "DIRECTOR CAM"
	_cam_btn.add_theme_color_override("font_color", AMBER if stage.free_cam else Color.WHITE)


func _sync_cam_from_stage() -> void:
	if stage == null:
		return
	var r := stage.cam.global_rotation
	_fc_yaw = r.y
	_fc_pitch = r.x


func _fly(dt: float) -> void:
	var v := Vector3.ZERO
	if Input.is_key_pressed(KEY_W):
		v.z -= 1
	if Input.is_key_pressed(KEY_S):
		v.z += 1
	if Input.is_key_pressed(KEY_A):
		v.x -= 1
	if Input.is_key_pressed(KEY_D):
		v.x += 1
	if Input.is_key_pressed(KEY_E):
		v.y += 1
	if Input.is_key_pressed(KEY_Q):
		v.y -= 1
	if v == Vector3.ZERO:
		return
	var sp := 120.0 if Input.is_key_pressed(KEY_SHIFT) else 30.0
	var c := stage.cam
	c.global_position += (c.global_basis * Vector3(v.x, 0, v.z) + Vector3(0, v.y, 0)) * sp * dt


func _back() -> void:
	if _leaving:
		return
	_leaving = true
	DebugScenes.clear()
	get_tree().change_scene_to_file.call_deferred("res://menu.tscn")


# --- The timeline -------------------------------------------------------------------------------------------

func _t_x(tl: Control, t: float) -> float:
	return t / maxf(cs.length, 0.001) * tl.size.x


func _draw_timeline(tl: Control) -> void:
	if cs == null:
		return
	var f: Font = Game.font if Game.font != null else ThemeDB.fallback_font
	var w := tl.size.x
	var h := tl.size.y
	tl.draw_rect(Rect2(0, 18, w, h - 18), Color(0.1, 0.12, 0.16))
	# Seconds and frames.
	for s in int(cs.length) + 1:
		var x := _t_x(tl, s)
		tl.draw_line(Vector2(x, 18), Vector2(x, h), Color(1, 1, 1, 0.25))
		tl.draw_string(f, Vector2(x + 2, h - 3), "%ds" % s, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, DIM)
	if w / cs.frames() > 3.0:
		for fr in cs.frames() + 1:
			var x := _t_x(tl, cs.t_of(fr))
			tl.draw_line(Vector2(x, 18), Vector2(x, 24), Color(1, 1, 1, 0.12))
	# The camera's shots (a cut starts one) and the events.
	for i in cs.camera.size():
		var k: Dictionary = cs.camera[i]
		if i == 0 or bool(k.get("cut", false)):
			var x := _t_x(tl, float(k["t"]))
			tl.draw_line(Vector2(x, 18), Vector2(x, h), Color(CYAN, 0.6), 2.0)
			tl.draw_string(f, Vector2(x + 3, 32), String(k.get("name", "SHOT")), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, CYAN)
	var cols := {"fire": Color(1, 0.8, 0.4), "kill": Color(1, 0.3, 0.3), "slam": Color(0.9, 0.5, 1), "swipe": Color(0.9, 0.5, 1),
		"boom": Color(1, 0.55, 0.2), "sub": Color(0.7, 0.9, 1), "card": Color(1, 1, 1), "boost": Color(0.5, 0.8, 1)}
	for e: Dictionary in cs.events:
		var x0 := _t_x(tl, float(e["t"]))
		var x1 := _t_x(tl, float(e["t"]) + float(e.get("dur", e.get("secs", 0.0))))
		var c: Color = cols.get(String(e.get("do", "")), Color.GRAY)
		tl.draw_rect(Rect2(x0, 38, maxf(x1 - x0, 2.0), 6), Color(c, 0.85))
	# The notes (amber open, green done) above the bar.
	for o: Dictionary in notes.notes:
		var x := _t_x(tl, float(o["t"]))
		var c := DONE if String(o.get("status", "open")) == "done" else AMBER
		var hov := int(o["n"]) == _hover_note
		tl.draw_colored_polygon(PackedVector2Array([Vector2(x - 6, 0), Vector2(x + 6, 0), Vector2(x, 12)]), c if not hov else Color.WHITE)
		tl.draw_line(Vector2(x, 12), Vector2(x, h), Color(c, 0.5), 1.0)
		if hov:
			var txt := "#%d  F%d: %s" % [o["n"], o["frame"], String(o["text"]).substr(0, 80)]
			var tw := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
			var tx := clampf(x - tw * 0.5, 0, w - tw)
			tl.draw_rect(Rect2(tx - 4, -22, tw + 8, 18), Color(0, 0, 0, 0.9))
			tl.draw_string(f, Vector2(tx, -8), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, c)
	# The playhead.
	var px := _t_x(tl, stage.clock)
	tl.draw_line(Vector2(px, 14), Vector2(px, h), Color.WHITE, 2.0)
	tl.draw_colored_polygon(PackedVector2Array([Vector2(px - 5, 12), Vector2(px + 5, 12), Vector2(px, 20)]), Color.WHITE)


func _timeline_input(e: InputEvent, tl: Control) -> void:
	if cs == null:
		return
	if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := e as InputEventMouseButton
		_scrubbing = mb.pressed
		if mb.pressed:
			# (on a note's marker: jump to its frame exactly)
			for o: Dictionary in notes.notes:
				if absf(_t_x(tl, float(o["t"])) - mb.position.x) < 7.0 and mb.position.y < 16.0:
					_seek_frame(int(o["frame"]))
					return
			_scrub(tl, mb.position.x)
	elif e is InputEventMouseMotion:
		var mm := e as InputEventMouseMotion
		if _scrubbing:
			_scrub(tl, mm.position.x)
		var hov := -1
		for o: Dictionary in notes.notes:
			if absf(_t_x(tl, float(o["t"])) - mm.position.x) < 7.0 and mm.position.y < 16.0:
				hov = int(o["n"])
		if hov != _hover_note:
			_hover_note = hov
			tl.queue_redraw()


func _scrub(tl: Control, x: float) -> void:
	_seek_frame(cs.frame_of(clampf(x / tl.size.x, 0.0, 1.0) * cs.length))


# --- What's drawn over the picture --------------------------------------------------------------------------

func _draw_over() -> void:
	if cs == null or stage == null:
		return
	var f: Font = Game.font if Game.font != null else ThemeDB.fallback_font
	var r := pic_rect()
	r.position -= over.position
	if r.size.y < 50.0:
		return
	var k := r.size.y / 720.0
	# The footage's own furniture.
	if filter == "vhs":
		over.draw_string(f, r.position + Vector2(28, 44) * k, "PLAY  >", HORIZONTAL_ALIGNMENT_LEFT, -1, int(26 * k), Color(1, 1, 1, 0.85))
		var secs := int(stage.clock) + int(cs.data.get("tape_clock", 0))
		var clk := "%02d:%02d:%02d" % [secs / 3600, (secs / 60) % 60, secs % 60]
		if cs.stamp != "":
			over.draw_string(f, r.position + Vector2(r.size.x - 260 * k, r.size.y - 70 * k), cs.stamp, HORIZONTAL_ALIGNMENT_LEFT, -1, int(24 * k), Color(1, 0.9, 0.5, 0.9))
		over.draw_string(f, r.position + Vector2(r.size.x - 260 * k, r.size.y - 40 * k), clk, HORIZONTAL_ALIGNMENT_LEFT, -1, int(24 * k), Color(1, 0.9, 0.5, 0.9))
	elif filter == "gun_cam":
		var c := r.get_center()
		var col := Color(0.75, 1.0, 0.75, 0.75)
		over.draw_line(c - Vector2(60, 0) * k, c - Vector2(14, 0) * k, col, 2.0)
		over.draw_line(c + Vector2(14, 0) * k, c + Vector2(60, 0) * k, col, 2.0)
		over.draw_line(c - Vector2(0, 40) * k, c - Vector2(0, 10) * k, col, 2.0)
		over.draw_line(c + Vector2(0, 10) * k, c + Vector2(0, 40) * k, col, 2.0)
		if int(_wall * 2.0) % 2 == 0:
			over.draw_circle(r.position + Vector2(40, 40) * k, 8 * k, Color(1, 0.2, 0.2, 0.9))
		over.draw_string(f, r.position + Vector2(56, 48) * k, "REC  " + String(cs.data.get("gun_cam_label", "GUN CAM")), HORIZONTAL_ALIGNMENT_LEFT, -1, int(22 * k), col)
		over.draw_string(f, r.position + Vector2(40, r.size.y - 36 * k), "T+%06.2f" % stage.clock, HORIZONTAL_ALIGNMENT_LEFT, -1, int(20 * k), col)
	# Notes pinned to this frame, on the picture (so the Developer sees what they asked for here).
	if _ui:
		var y := 16.0
		for n: Dictionary in notes.notes:
			if int(n["frame"]) == frame():
				var c := DONE if String(n.get("status", "open")) == "done" else AMBER
				var txt := "NOTE #%d: %s" % [n["n"], n["text"]]
				if n.has("reply") and String(n["reply"]) != "":
					txt += "   -> " + String(n["reply"])
				over.draw_rect(Rect2(r.position + Vector2(12, y - 2), Vector2(minf(f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 16, r.size.x - 24), 24)), Color(0, 0, 0, 0.7))
				over.draw_string(f, r.position + Vector2(20, y + 16), txt, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 40, 15, c)
				y += 28.0
		if stage.free_cam:
			over.draw_string(f, r.position + Vector2(r.size.x - 330, 28), "FREE CAMERA: right-drag look, WASD / Q E fly", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, AMBER)


# --- Notes --------------------------------------------------------------------------------------------------

func _fill_notes() -> void:
	for c in note_list.get_children():
		c.queue_free()
	if notes.notes.is_empty():
		var l := Label.new()
		l.text = "(no notes yet)"
		l.add_theme_color_override("font_color", DIM)
		note_list.add_child(l)
		return
	for o: Dictionary in notes.notes:
		var box := VBoxContainer.new()
		var done := String(o.get("status", "open")) == "done"
		var head := Button.new()
		head.text = "#%d   FRAME %d  (%.2f s)   %s" % [o["n"], o["frame"], float(o["t"]), "DONE" if done else "OPEN"]
		head.alignment = HORIZONTAL_ALIGNMENT_LEFT
		head.flat = true
		head.focus_mode = Control.FOCUS_NONE
		head.add_theme_color_override("font_color", DONE if done else AMBER)
		head.add_theme_font_size_override("font_size", 13)
		var fr := int(o["frame"])
		head.pressed.connect(func(): _seek_frame(fr))
		box.add_child(head)
		var body := Label.new()
		body.text = String(o["text"])
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.custom_minimum_size = Vector2(PANEL_W - 30, 0)
		body.add_theme_font_size_override("font_size", 13)
		box.add_child(body)
		if o.has("reply") and String(o["reply"]) != "":
			var rep := Label.new()
			rep.text = "Reply: " + String(o["reply"])
			rep.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			rep.custom_minimum_size = Vector2(PANEL_W - 30, 0)
			rep.add_theme_color_override("font_color", DONE)
			rep.add_theme_font_size_override("font_size", 12)
			box.add_child(rep)
		var row := HBoxContainer.new()
		var n := int(o["n"])
		var st := _btn("REOPEN" if done else "MARK DONE", func(): notes.set_status(n, "open" if done else "done"); _fill_notes())
		st.add_theme_font_size_override("font_size", 11)
		row.add_child(st)
		var dl := _btn("DELETE", func(): notes.remove(n); _fill_notes())
		dl.add_theme_font_size_override("font_size", 11)
		row.add_child(dl)
		box.add_child(row)
		var rule := ColorRect.new()
		rule.color = Color(1, 1, 1, 0.12)
		rule.custom_minimum_size = Vector2(0, 1)
		box.add_child(rule)
		note_list.add_child(box)


func _open_note() -> void:
	if cs == null:
		return
	playing = false
	if _dialog == null:
		_dialog = Window.new()
		_dialog.title = "NOTE"
		_dialog.size = Vector2i(640, 260)
		_dialog.exclusive = true
		_dialog.transient = true
		_dialog.close_requested.connect(func(): _dialog.hide())
		var v := VBoxContainer.new()
		v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		v.offset_left = 12
		v.offset_right = -12
		v.offset_top = 10
		v.offset_bottom = -10
		_dialog.add_child(v)
		var l := Label.new()
		l.name = "Head"
		v.add_child(l)
		_dialog_text = TextEdit.new()
		_dialog_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_dialog_text.placeholder_text = "What should happen here? e.g. \"turn the TSF 180 with a QD manoeuvre\""
		_dialog_text.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
		_dialog_text.gui_input.connect(func(ev: InputEvent):
			if ev is InputEventKey and ev.pressed and ev.keycode == KEY_ENTER and ev.ctrl_pressed:
				_save_note()
				_dialog_text.accept_event()
			elif ev is InputEventKey and ev.pressed and ev.keycode == KEY_ESCAPE:
				_dialog.hide()
				_dialog_text.accept_event())
		v.add_child(_dialog_text)
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_END
		row.add_child(_btn("CANCEL (Esc)", func(): _dialog.hide()))
		var sv := _btn("SAVE NOTE (Ctrl+Enter)", func(): _save_note())
		sv.add_theme_color_override("font_color", AMBER)
		row.add_child(sv)
		v.add_child(row)
		add_child(_dialog)
	(_dialog.get_child(0).get_node("Head") as Label).text = "Note on FRAME %d (%.2f s)%s" % [frame(), stage.clock, "  - from the free camera" if stage.free_cam else ""]
	_dialog_text.text = ""
	_dialog.popup_centered()
	_dialog_text.grab_focus()


func _save_note() -> void:
	var txt := _dialog_text.text.strip_edges()
	_dialog.hide()
	if txt == "":
		return
	var img: Image = vp.get_texture().get_image()
	var camv = null
	if stage.free_cam:
		var c := stage.cam
		camv = [snappedf(c.global_position.x, 0.1), snappedf(c.global_position.y, 0.1), snappedf(c.global_position.z, 0.1),
			snappedf(rad_to_deg(c.global_rotation.y), 0.1), snappedf(rad_to_deg(c.global_rotation.x), 0.1)]
	notes.add(frame(), stage.clock, txt, img, camv)
	_fill_notes()


# --- The cutscene list --------------------------------------------------------------------------------------

func _open_picker() -> void:
	playing = false
	if _picker != null:
		_picker.queue_free()
	_picker = Window.new()
	_picker.title = "CUTSCENES"
	_picker.size = Vector2i(560, 420)
	_picker.exclusive = true
	_picker.transient = true
	_picker.close_requested.connect(func(): _picker.hide())
	var sc := ScrollContainer.new()
	sc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_picker.add_child(sc)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(v)
	for c: Dictionary in Cutscene.list():
		var id := String(c["id"])
		var b := _btn("%s   [%s]" % [c["title"], id], func(): _picker.hide(); _open(id))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		v.add_child(b)
		if String(c["about"]) != "":
			var l := Label.new()
			l.text = "    " + String(c["about"])
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.custom_minimum_size = Vector2(520, 0)
			l.add_theme_color_override("font_color", DIM)
			l.add_theme_font_size_override("font_size", 12)
			v.add_child(l)
	add_child(_picker)
	_picker.popup_centered()


# --- The filters --------------------------------------------------------------------------------------------

## The picture's look: 0 clean; 1 VHS archive footage (a 1990s tape of an older recording: low resolution,
## chroma bleed and offset, tape noise and a rolling tracking band, line jitter, washed colour, the head-switch
## noise along the bottom, a 4:3 frame); 2 a TSF's gun camera (monochrome green, hard contrast, grain, lines);
## 3 broadcast (an off-air show on a CRT: soft, a little bloom, faint lines; the lounge TV's cartoons).
## Public: a lounge TV or the briefing projector can put the same material on a cutscene's texture.
static var _sh: Shader


static func filter_shader() -> Shader:
	if _sh != null:
		return _sh
	_sh = Shader.new()
	_sh.code = """
shader_type canvas_item;
uniform int mode = 0;
uniform float t = 0.0;
uniform vec2 res = vec2(400.0, 300.0);
float h(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
#define TAP(p) texture(TEXTURE, clamp(p, vec2(0.001), vec2(0.999))).rgb
void fragment() {
	vec2 uv = UV;
	if (mode == 0) {
		COLOR = vec4(texture(TEXTURE, uv).rgb, 1.0);
	} else if (mode == 1) {
		float line = floor(uv.y * res.y);
		float fr = floor(t * 29.97);
		// tracking: a band of noise rolling slowly up the picture, the lines in it torn sideways
		float band = fract(t * 0.07);
		float bd = abs(uv.y - (1.0 - band));
		float tear = smoothstep(0.035, 0.0, bd);
		uv.x += (h(vec2(line, fr)) - 0.5) * (0.0025 + 0.03 * tear);
		uv.x += 0.004 * sin(uv.y * 9.0 + t * 1.3);
		// the head-switch noise along the bottom
		float hs = smoothstep(0.975, 0.995, uv.y);
		uv.x += hs * (h(vec2(line, fr * 1.7)) - 0.3) * 0.08;
		// chroma: smeared and offset from the luma
		float px = 1.0 / res.x;
		vec3 a = TAP(uv);
		vec3 b = TAP(uv + vec2(px * 1.5, 0.0));
		vec3 c = TAP(uv - vec2(px * 1.5, 0.0));
		vec3 sm = (a * 2.0 + b + c) / 4.0;
		float y = dot(sm, vec3(0.299, 0.587, 0.114));
		vec3 ch = (TAP(uv + vec2(px * 3.0, 0.0)) + TAP(uv + vec2(px * 6.0, 0.0))) * 0.5;
		vec3 chroma = ch - dot(ch, vec3(0.299, 0.587, 0.114));
		vec3 col = vec3(y) + chroma * 0.55;
		col = mix(col, col * vec3(1.06, 0.98, 0.86), 0.6);  // the tape's warm, faded cast
		col = (col - 0.5) * 0.88 + 0.52;  // crushed contrast, lifted blacks
		float n = h(floor(UV * res) + vec2(fr * 3.17, fr * 1.3));
		col += (n - 0.5) * 0.12;
		col += tear * (h(vec2(floor(UV.x * res.x * 0.5), fr + line)) - 0.4) * 0.5;
		col = mix(col, vec3(h(vec2(UV.x * 300.0, fr))), hs * 0.6);
		col *= 0.93 + 0.07 * step(0.5, fract(UV.y * res.y * 0.5));
		col *= 1.0 - 0.35 * pow(length(UV - 0.5) * 1.25, 2.4);
		col *= 0.96 + 0.04 * sin(t * 50.0);  // flicker
		COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
	} else if (mode == 3) {
		// broadcast: an off-air picture on a CRT (soft, a little bloom and bleed, faint lines, no tape)
		float px = 1.0 / res.x;
		vec3 a = TAP(uv);
		vec3 sm = (a * 2.0 + TAP(uv + vec2(px, 0.0)) + TAP(uv - vec2(px, 0.0))) / 4.0;
		vec3 glow = (TAP(uv + vec2(px * 3.0, 0.0)) + TAP(uv - vec2(px * 3.0, 0.0)) + TAP(uv + vec2(0.0, px * 3.0)) + TAP(uv - vec2(0.0, px * 3.0))) * 0.25;
		vec3 col = sm + max(glow - 0.55, 0.0) * 0.5;
		col = mix(vec3(dot(col, vec3(0.299, 0.587, 0.114))), col, 1.08);
		float n = h(floor(UV * res) + vec2(floor(t * 30.0) * 3.17, 0.0));
		col += (n - 0.5) * 0.03;
		col *= 0.94 + 0.06 * step(0.5, fract(UV.y * res.y * 0.5));
		col *= 1.0 - 0.3 * pow(length(UV - 0.5) * 1.25, 2.4);
		COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
	} else {
		float fr = floor(t * 24.0);
		float line = floor(uv.y * res.y);
		uv.x += (h(vec2(line, fr)) - 0.5) * 0.002;
		vec3 c = texture(TEXTURE, uv).rgb;
		float g = dot(c, vec3(0.3, 0.59, 0.11));
		g = clamp((g - 0.18) * 1.6, 0.0, 1.0);
		float n = h(floor(UV * res) + vec2(fr * 7.31, 0.0));
		g += (n - 0.5) * 0.16;
		g *= 0.88 + 0.12 * step(0.5, fract(UV.y * res.y * 0.5));
		g *= 1.0 - 0.45 * pow(length(UV - 0.5) * 1.3, 2.0);
		COLOR = vec4(vec3(0.55, 1.0, 0.6) * g + vec3(0.02, 0.05, 0.02), 1.0);
	}
}
"""
	return _sh
