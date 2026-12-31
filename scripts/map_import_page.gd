class_name MapImportPage
extends Control
## MAP IMPORT's page (0.8.1), over the menu (menu.gd open_map_import): MODS > MAP IMPORT, or the MISSION BUILDER's map list. A height
## picture on the left, seen from above; its heights, sea, forest, villages, towns and roads on the right. MAKE THE MAP bakes it into
## a mod of its own (scripts/map_import.gd has the how), and a restart loads it. Slow work runs on a worker, so the page never stops.
## Tests: --menu-test=DIR --map-import-page=DIR --mods-dir=<a test folder> opens it on a made-up island, bakes it (test mods folder only) and writes page_1..3.png there.

signal closed
signal restart

const M := preload("res://scripts/map_import.gd")
const CYAN := Color(0.45, 0.85, 1.0)
const AMBER := Color(1.0, 0.68, 0.2)
const DIM := Color(0.62, 0.8, 0.9)
const TEXT := Color(0.92, 0.95, 0.97)
const BAD := Color(1.0, 0.5, 0.4)
const BASE_H := 720.0
const COL_W := 320.0
const SNAP := 500.0  # a road's point this near a town or another road's end joins it (m)
const LIMIT := 13000.0  # the MISSION BUILDER places things this far out

const TOOLS := [["start", "START"], ["village", "VILLAGE"], ["town", "TOWN"], ["road", "ROAD"]]
const TOOL_TIPS := {"start": "Click where the wing starts. Leave it out and the game picks a flat, dry spot.",
	"village": "Click to place a village. Right-click one to remove it.",
	"town": "Click to place a small town. Right-click one to remove it.",
	"road": "Click along the road's line. Right-click to finish it. Away from a line being drawn, right-click a road to remove it."}

var heights := PackedByteArray()  # RAW16, as imported
var design := {}
var zone := ""  # (a map opened again, or made: MAKE writes the same one)
var mod := ""
var bits := 16
var tool := "start"
var line: Array = []  # the road being drawn
var _saved := ""  # the design as last made
var _made := false
var unsaved := false  # (opened from the MISSION BUILDER over a draft that isn't saved: RESTART NOW asks first)
var _said := ""
var _bad := false
var _leave := false  # (DONE pressed once with changes unmade)

var _ground := PackedFloat32Array()
var _busy := false  # a worker has the ground or the bake
var _baking := false
var _stale := false  # changed while it worked: again
var _due := -1.0
var _thread := -1

var _root: Control
var _map: TextureRect
var _over: Control
var _col: VBoxContainer
var _status: Label
var _tip: Label
var _dialogs := {}


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var back := ColorRect.new()
	back.color = Color(0.01, 0.025, 0.04)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	var title := _label("MAP IMPORT", 22, CYAN)
	title.position = Vector2(24, 12)
	_root.add_child(title)
	_map = TextureRect.new()
	_map.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_map.stretch_mode = TextureRect.STRETCH_SCALE
	_root.add_child(_map)
	_over = Control.new()
	_over.draw.connect(_draw_over)
	_over.gui_input.connect(_map_input)
	_root.add_child(_over)
	_tip = _label("", 12, DIM)
	_root.add_child(_tip)
	var sc := ScrollContainer.new()
	sc.name = "scroll"
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_root.add_child(sc)
	_col = VBoxContainer.new()
	_col.custom_minimum_size = Vector2(COL_W, 0)
	_col.add_theme_constant_override("separation", 6)
	sc.add_child(_col)
	_status = _label("", 13, AMBER)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(COL_W, 0)


func _ready() -> void:
	resized.connect(_layout)
	_layout()
	fill()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--map-import-page=") and Mods.testing:
			_run_test.call_deferred(a.get_slice("=", 1))


func _exit_tree() -> void:
	if _thread >= 0:
		WorkerThreadPool.wait_for_task_completion(_thread)
		_thread = -1
	_status.queue_free()


func _layout() -> void:
	var k := clampf(size.y / BASE_H, 0.6, 3.0)
	UiFrame.sharp(_root, k)
	_root.size = size / k
	var side := minf(_root.size.y - 56.0 - 44.0, _root.size.x - COL_W - 24.0 * 3.0 - 14.0)
	_map.position = Vector2(24, 52)
	_map.size = Vector2(side, side)
	_over.position = _map.position
	_over.size = _map.size
	_tip.position = Vector2(24, 52 + side + 8)
	var sc: ScrollContainer = _root.get_node("scroll")
	sc.position = Vector2(24 + side + 24, 52)
	sc.size = Vector2(COL_W + 14.0, _root.size.y - 52.0 - 16.0)


# ------------------------------------------------------------------ the column

func say(t: String, wrong := false) -> void:
	_said = t
	_bad = wrong
	_status.text = t
	_status.visible = t != ""
	_status.add_theme_color_override("font_color", BAD if wrong else AMBER)


func fill() -> void:
	for c in _col.get_children():
		_col.remove_child(c)
		if c != _status:
			c.queue_free()
	_tip.text = "" if design.is_empty() else String(TOOL_TIPS[tool])
	_tip.visible = not design.is_empty()
	_over.queue_redraw()
	_col.add_child(_status)
	say(_said, _bad)
	if design.is_empty():
		_fill_first()
		return
	if _made:
		_col.add_child(_chip("RESTART NOW", true, _restart))
	var nm := LineEdit.new()
	nm.placeholder_text = "the map's name"
	nm.max_length = 32
	nm.text = String(design["name"])
	nm.add_theme_font_size_override("font_size", 14)
	nm.text_changed.connect(func(t): design["name"] = M.clean_name(t))
	_col.add_child(nm)
	_col.add_child(_head("GROUND"))
	_slide("LOWEST POINT", "lo", -500, 1500, 10, "%d m", "How high the picture's black is.")
	_slide("HIGHEST POINT", "hi", -400, 3000, 10, "%d m", "How high the picture's white is.")
	_slide("EASE CLIFFS", "soften", 0, 60, 1, "%d°", "The steepest slope left. TSFs, tanks and BETA can't use a cliff. 0 leaves the ground as it is.")
	_slide("SMOOTH", "smooth", 0, 6, 1, "%d", "For ground that comes out in steps, as an 8-bit picture's does.")
	_col.add_child(_chip("SEA: ON" if design["sea"] else "SEA: OFF", design["sea"], func():
		design["sea"] = not design["sea"]
		if design["sea"] and float(design["water"]) <= float(design["lo"]):
			design["water"] = lerpf(design["lo"], design["hi"], 0.1)
		_changed()
		fill()))
	if design["sea"]:
		_slide("WATER LEVEL", "water", design["lo"], design["hi"], 1, "%d m", "Everything under this height is sea.")
	_col.add_child(_head("COVER"))
	_slide("FOREST", "forest", 0, 1, 0.05, "%d%%", "How much of the high ground is wooded. Drawn when the map is made.")
	_slide("FIELDS", "farm", 0, 1, 0.05, "%d%%", "How much of the flat ground is farmed. Drawn when the map is made.")
	_slide("TREE LINE", "treeline", 50, 2500, 10, "%d m", "No trees higher than this over the water or the low ground.")
	_col.add_child(_head("CLICK THE MAP TO PLACE"))
	var row := HBoxContainer.new()
	for t: Array in TOOLS:
		var b := _chip(t[1], tool == t[0], func():
			_end_line()
			tool = t[0]
			fill())
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
	_col.add_child(row)
	if not (design["start"] as Array).is_empty():
		_col.add_child(_chip("LET THE GAME PICK THE START", false, func():
			design["start"] = []
			fill()))
	for t: Dictionary in design["towns"]:
		_col.add_child(_town_row(t))
	var n := (design["roads"] as Array).size()
	if n > 0:
		_col.add_child(_chip("REMOVE THE LAST ROAD (%d ROAD%s)" % [n, "" if n == 1 else "S"], false, func():
			(design["roads"] as Array).pop_back()
			fill()))
	_col.add_child(_head("FINISH"))
	var make := _chip("MAKE THE MAP" if not _made else "MAKE IT AGAIN", not _made, make_map)
	make.disabled = _baking
	_col.add_child(make)
	_col.add_child(_chip("START ON ANOTHER", false, _drop))
	_col.add_child(_chip("DONE", false, _close))


func _fill_first() -> void:
	_col.add_child(_small("Turn a height picture into a map for your missions. White is high, black is low, north is up. It covers 32 km a side."))
	_col.add_child(_small("Best: a 16-bit greyscale PNG or a RAW16 file, square, 1025 px or more. An 8-bit PNG works but comes out rougher."))
	_col.add_child(_chip("CHOOSE A PICTURE", true, func(): _ask("picture", "Choose a height picture", "*.png,*.raw,*.r16;Height pictures (PNG, RAW16)", FileDialog.FILE_MODE_OPEN_FILE, open_picture)))
	_col.add_child(_chip("OPEN MAP DATA (.json)", false, func(): _ask("data", "Choose a map's .json", "*.json;Map data", FileDialog.FILE_MODE_OPEN_FILE, open_data)))
	var mine: Array = M.mine()
	if not mine.is_empty():
		_col.add_child(_head("CHANGE ONE OF YOUR MAPS"))
		for e: Dictionary in mine:
			_col.add_child(_chip(String(e["name"]), false, _open_mine.bind(e)))
	_col.add_child(_head("EXPORT MAP DATA"))
	_col.add_child(_small("A map's heights, towns and roads as files other programs can read. Change them and open them here as a new map."))
	var pick := OptionButton.new()
	pick.add_theme_font_size_override("font_size", 13)
	pick.fit_to_longest_item = false
	var seen := {}
	for b in load("res://scripts/custom_missions/variant.gd").bases():
		for z in b.zones:
			if not seen.has(z.zone) and M.zone_of(String(z.zone)).has("heights"):
				seen[z.zone] = String(z.name)
	var ids := seen.keys()
	ids.sort_custom(func(x, y): return seen[x] < seen[y])
	for id in ids:
		pick.add_item(seen[id])
		pick.set_item_metadata(pick.item_count - 1, id)
	_col.add_child(pick)
	_col.add_child(_chip("EXPORT", false, func():
		if pick.selected >= 0:
			var id := String(pick.get_selected_metadata())
			_ask("export", "Save the map's data", "*.json;Map data", FileDialog.FILE_MODE_SAVE_FILE, func(p): _export(id, p), id + ".json")))
	_col.add_child(_chip("DONE", false, _close))


func _export(id: String, path: String) -> void:
	if path.get_extension().to_lower() != "json":
		path += ".json"
	var e: String = M.export_map(id, path)
	say("Couldn't export it: %s." % e if e != "" else "Saved %s and %s.r16." % [path.get_file(), path.get_file().get_basename()], e != "")


func _town_row(t: Dictionary) -> Control:
	var row := HBoxContainer.new()
	var nm := LineEdit.new()
	nm.text = String(t["name"])
	nm.max_length = 32
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.add_theme_font_size_override("font_size", 12)
	nm.text_changed.connect(func(x):
		if M.clean_name(x) != "":
			t["name"] = M.clean_name(x)
			_over.queue_redraw())
	row.add_child(nm)
	row.add_child(_chip(["SMALL", "MEDIUM", "LARGE"][t["size"]], false, func():
		t["size"] = (int(t["size"]) + 1) % 3
		fill()))
	row.add_child(_chip("X", false, func():
		(design["towns"] as Array).erase(t)
		fill()))
	return row


func _slide(title: String, key: String, lo: float, hi: float, step: float, fmt: String, tip: String) -> void:
	var top := HBoxContainer.new()
	var l := _label(title, 12, DIM)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(l)
	var part := fmt.contains("%%")
	var v := _label(fmt % (float(design[key]) * (100.0 if part else 1.0)), 12, TEXT)
	top.add_child(v)
	_col.add_child(top)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.focus_mode = Control.FOCUS_NONE
	s.custom_minimum_size = Vector2(COL_W, 16)
	s.tooltip_text = tip
	s.set_value_no_signal(design[key])
	s.value_changed.connect(func(x):
		design[key] = int(x) if key == "smooth" else x
		if key == "lo" and float(design["hi"]) < x + 10.0:
			design["hi"] = x + 10.0
		elif key == "hi" and float(design["lo"]) > x - 10.0:
			design["lo"] = x - 10.0
		v.text = fmt % (x * (100.0 if part else 1.0))
		if not key in ["forest", "farm", "treeline"]:
			_changed())
	_col.add_child(s)


# ------------------------------------------------------------------ opening

func open_picture(path: String) -> void:
	var r: Dictionary = M.read_picture(path)
	if r.has("error"):
		say("Can't use %s: %s." % [path.get_file(), r["error"]], true)
		return
	bits = r["bits"]
	_begin(r["heights"], M.clean({"name": path.get_file().get_basename().replace("_", " "), "smooth": 2 if bits == 8 else 0, "source": path.get_file(), "seed": randi() % 100000}), "", "")
	var t := String(r["note"])
	if bits == 8:
		t += " It's an 8-bit picture, so the ground is smoothed to hide its steps."
	say(t.strip_edges())


func open_data(path: String) -> void:
	var r: Dictionary = M.read_data(path)
	if r.has("error"):
		say("Can't open %s: %s." % [path.get_file(), r["error"]], true)
		return
	bits = r["bits"]
	_begin(r["heights"], r["design"], "", "")
	say("Opened. MAKE THE MAP makes it a new map of your own.")


func _open_mine(e: Dictionary) -> void:
	var r: Dictionary = M.open_mine(e)
	if r.has("error"):
		say("Couldn't open it: %s." % r["error"], true)
		return
	_begin(r["heights"], r["design"], r["zone"], r["mod"])
	_saved = JSON.stringify(design)
	say("Missions already made on this map keep their places, so check them after a big change.")


func _begin(h: PackedByteArray, d: Dictionary, z: String, m: String) -> void:
	heights = h
	design = d
	zone = z
	mod = m
	_made = false
	_saved = ""
	line = []
	tool = "start"
	_ground = PackedFloat32Array()
	_map.texture = null
	_said = ""
	fill()
	_changed()


func _drop() -> void:
	if _unmade() and not _leave:
		_leave = true
		say("This map isn't made yet. Press it again to throw it away.", true)
		return
	if _busy:
		return
	_leave = false
	design = {}
	heights = PackedByteArray()
	_map.texture = null
	_said = ""
	fill()


func _unmade() -> bool:
	return not design.is_empty() and JSON.stringify(design) != _saved


func _restart() -> void:
	if unsaved:
		unsaved = false
		say("The mission you had open has unsaved changes. Press RESTART NOW again to lose them, or press DONE and save it first.", true)
		return
	restart.emit()


func _close() -> void:
	if _baking:
		return
	if _unmade() and not _leave:
		_leave = true
		say("This map isn't made yet. Press DONE again to leave it.", true)
		return
	closed.emit()


func _input(e: InputEvent) -> void:
	if not is_visible_in_tree() or not (e is InputEventKey and e.pressed and not e.echo and (e as InputEventKey).physical_keycode == KEY_ESCAPE):
		return
	get_viewport().set_input_as_handled()
	if not line.is_empty():
		line = []
		_over.queue_redraw()
	else:
		_close()


func _ask(kind: String, title: String, filter: String, mode: int, then: Callable, file := "") -> void:
	if not _dialogs.has(kind):
		var d := FileDialog.new()
		d.use_native_dialog = true
		d.access = FileDialog.ACCESS_FILESYSTEM
		d.file_mode = mode
		d.filters = PackedStringArray([filter])
		d.title = title
		d.file_selected.connect(func(p): (d.get_meta("then") as Callable).call(p))
		add_child(d)
		_dialogs[kind] = d
	_dialogs[kind].set_meta("then", then)
	if file != "":
		_dialogs[kind].current_file = file
	_dialogs[kind].popup_centered(Vector2i(900, 600))


# ------------------------------------------------------------------ the worker

func _changed() -> void:
	_leave = false
	_due = 0.25


func _process(dt: float) -> void:
	if _due >= 0.0 and not design.is_empty():
		_due -= dt
		if _due < 0.0:
			_look()


## The ground worked out again, and its picture.
func _look() -> void:
	if _busy:
		_stale = true
		return
	_busy = true
	_stale = false
	_over.queue_redraw()
	var d := M.clean(design)
	var h := heights
	_thread = WorkerThreadPool.add_task(func():
		var g: PackedFloat32Array = M.ground(h, d)
		var img: Image = M.picture(g, d, 640, PackedByteArray(), true)
		_looked.call_deferred(g, img))


func _looked(g: PackedFloat32Array, img: Image) -> void:
	_finish()
	if design.is_empty():
		return
	_ground = g
	_map.texture = ImageTexture.create_from_image(img)
	if _stale:
		_look()


func _finish() -> void:
	if _thread >= 0:
		WorkerThreadPool.wait_for_task_completion(_thread)
		_thread = -1
	_busy = false
	_over.queue_redraw()


func make_map() -> void:
	_end_line()
	if design["name"] == "":
		say("Give the map a name first.", true)
		return
	if _baking:
		return
	_baking = true
	say("Making the map...")
	fill()
	while _busy:
		await get_tree().process_frame
	if not is_inside_tree():
		return
	_busy = true
	if zone == "":
		zone = M.new_id(design["name"])
	var d := M.clean(design)
	var h := heights
	var z := zone
	_thread = WorkerThreadPool.add_task(func():
		var b: Dictionary = M.bake(h, d, z, func(t): say.call_deferred(t + "..."))
		var img: Image = M.picture(b["heights"], b["design"], 640, b["map"])
		_baked.call_deferred(b, img))


func _baked(b: Dictionary, img: Image) -> void:
	_finish()
	_baking = false
	_stale = false
	var r: Dictionary = M.save(b, mod)
	if r.has("error"):
		say("Couldn't save the map: %s." % r["error"], true)
		fill()
		return
	mod = r["mod"]
	_made = true
	_saved = JSON.stringify(design)
	_map.texture = ImageTexture.create_from_image(img)
	var t := "Made. RESTART NOW, then pick %s in the MISSION BUILDER's map list. It's the mod mods/%s: give that folder to anyone you play it with." % [design["name"], mod]
	for w in b["warnings"]:
		t += "\n" + w
	_said = t
	_bad = false
	LogBatch.out("MAP IMPORT made %s (%s): %d trees, %d towns, %d roads" % [zone, mod, b["trees"], (design["towns"] as Array).size(), (design["roads"] as Array).size()])
	fill()
	(_root.get_node("scroll") as ScrollContainer).scroll_vertical = 0


# ------------------------------------------------------------------ the map

func _to_px(p: Array) -> Vector2:
	return Vector2((float(p[0]) + M.HALF) / M.SIZE, (float(p[1]) + M.HALF) / M.SIZE) * _over.size


func _to_m(v: Vector2) -> Array:
	return [snappedf(v.x / _over.size.x * M.SIZE - M.HALF, 1.0), snappedf(v.y / _over.size.y * M.SIZE - M.HALF, 1.0)]


func _draw_over() -> void:
	var f: Font = Game.font
	_over.draw_rect(Rect2(Vector2.ZERO, _over.size), Color(CYAN, 0.35), false, 1.0)
	if design.is_empty():
		_over.draw_string(f, Vector2(0, _over.size.y * 0.5), "No picture yet", HORIZONTAL_ALIGNMENT_CENTER, _over.size.x, 14, Color(DIM, 0.6))
		return
	var a := _to_px([-LIMIT, -LIMIT])
	_over.draw_rect(Rect2(a, _to_px([LIMIT, LIMIT]) - a), Color(AMBER, 0.35), false, 1.0)
	_over.draw_string(f, a + Vector2(6, 14), "missions stay inside this line", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(AMBER, 0.6))
	for r: Dictionary in design["roads"]:
		_road(r["pts"], Color(0.95, 0.93, 0.85))
	if not line.is_empty():
		_road(line, AMBER)
		for p in line:
			_over.draw_circle(_to_px(p), 3.0, AMBER)
	for t: Dictionary in design["towns"]:
		var c := _to_px(t["at"])
		_over.draw_arc(c, maxf(float(M.town_size(t)[0]) / M.SIZE * _over.size.x, 4.0), 0.0, TAU, 24, Color(1, 1, 1, 0.9), 2.0 if t["style"] == "town" else 1.0)
		_over.draw_string_outline(f, c + Vector2(10, 4), t["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 4, Color(0, 0, 0, 0.8))
		_over.draw_string(f, c + Vector2(10, 4), t["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, TEXT)
	if not (design["start"] as Array).is_empty():
		var c := _to_px(design["start"])
		_over.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -8), c + Vector2(6, 6), c + Vector2(-6, 6)]), Color(0.4, 1.0, 0.5))
		_over.draw_string_outline(f, c + Vector2(10, 4), "START", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 4, Color(0, 0, 0, 0.8))
		_over.draw_string(f, c + Vector2(10, 4), "START", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.4, 1.0, 0.5))
	if _busy:
		_over.draw_string(f, Vector2(8, _over.size.y - 8), "Working...", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, AMBER)
	elif not _made:
		_over.draw_string(f, Vector2(8, _over.size.y - 8), "Red is steeper than %d degrees" % int(M.STEEP), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1.0, 0.6, 0.5))


func _road(pts: Array, c: Color) -> void:
	var v := PackedVector2Array()
	for q in M.TerrainShape.road_curve({"pts": pts, "smooth": true}, 120.0):
		v.append(_to_px([q.x, q.y]))
	if v.size() >= 2:
		_over.draw_polyline(v, c, 1.5, true)


func _map_input(e: InputEvent) -> void:
	if design.is_empty() or _baking:
		return
	if e is InputEventMouseMotion and not _ground.is_empty():
		var q := _to_m(e.position)
		var y: float = M.at(_ground, q[0], q[1])
		_tip.text = "%s   %d m%s" % [TOOL_TIPS[tool], int(y), "  (sea)" if design["sea"] and y < 0.0 else ""]
		return
	if not (e is InputEventMouseButton and e.pressed):
		return
	_leave = false
	var p := _to_m(e.position)
	if e.button_index == MOUSE_BUTTON_RIGHT:
		if not line.is_empty():
			_end_line()
			fill()
		else:
			_remove_at(p)
	elif e.button_index == MOUSE_BUTTON_LEFT:
		_place(p)


func _place(p: Array) -> void:
	match tool:
		"start":
			design["start"] = [clampf(p[0], -M.REACH, M.REACH), clampf(p[1], -M.REACH, M.REACH)]
			fill()
		"village", "town":
			if (design["towns"] as Array).size() >= M.TOWNS_MAX:
				say("%d villages and towns is the most." % M.TOWNS_MAX, true)
				return
			var n := (design["towns"] as Array).filter(func(t): return t["style"] == tool).size() + 1
			(design["towns"] as Array).append({"name": "%s %d" % [tool.to_upper(), n], "at": [clampf(p[0], -14500.0, 14500.0), clampf(p[1], -14500.0, 14500.0)], "style": tool, "size": 1})
			fill()
		"road":
			if (design["roads"] as Array).size() >= M.ROADS_MAX:
				say("%d roads is the most." % M.ROADS_MAX, true)
				return
			var q := _snap(p)
			if line.is_empty() or _apart(q, line[-1]) > 60.0:
				line.append(q)
			if line.size() >= M.ROAD_PTS_MAX:
				_end_line()
				fill()
			_over.queue_redraw()


static func _apart(a: Array, b: Array) -> float:
	return Vector2(a[0], a[1]).distance_to(Vector2(b[0], b[1]))


func _snap(p: Array) -> Array:
	var best := SNAP
	var out := p
	for t: Dictionary in design["towns"]:
		if _apart(p, t["at"]) < best:
			best = _apart(p, t["at"])
			out = (t["at"] as Array).duplicate()
	for r: Dictionary in design["roads"]:
		for q: Array in r["pts"]:
			if _apart(p, q) < best:
				best = _apart(p, q)
				out = q.duplicate()
	return out


func _end_line() -> void:
	if line.size() >= 2:
		(design["roads"] as Array).append({"pts": line.duplicate(true)})
	line = []


func _remove_at(p: Array) -> void:
	for t: Dictionary in design["towns"]:
		if _apart(p, t["at"]) < maxf(float(M.town_size(t)[0]), 350.0):
			(design["towns"] as Array).erase(t)
			fill()
			return
	var v := Vector2(p[0], p[1])
	for r: Dictionary in design["roads"]:
		var c: PackedVector2Array = M.TerrainShape.road_curve({"pts": r["pts"], "smooth": true}, 120.0)
		for i in c.size() - 1:
			if v.distance_to(Geometry2D.get_closest_point_to_segment(v, c[i], c[i + 1])) < 250.0:
				(design["roads"] as Array).erase(r)
				fill()
				return


# ------------------------------------------------------------------ makers

func _label(t: String, sz: int, col: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", Game.font)
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _small(t: String) -> Label:
	var l := _label(t, 12, Color(DIM, 0.85))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(COL_W, 0)
	return l


func _head(t: String) -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 5)
	v.add_child(gap)
	v.add_child(_label(t, 13, AMBER))
	var rule := ColorRect.new()
	rule.color = Color(CYAN, 0.25)
	rule.custom_minimum_size = Vector2(0, 1)
	v.add_child(rule)
	return v


func _chip(t: String, on: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", Game.font)
	b.add_theme_font_size_override("font_size", 13)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(AMBER, 0.14) if on else Color(0.02, 0.05, 0.075, 0.9)
	normal.border_color = AMBER if on else Color(CYAN, 0.3)
	normal.set_border_width_all(1)
	normal.set_content_margin_all(5)
	normal.content_margin_left = 8
	normal.content_margin_right = 8
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.06, 0.16, 0.22, 0.95)
	for k in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		b.add_theme_stylebox_override(k, normal if k in ["normal", "disabled"] else hover)
	b.add_theme_color_override("font_color", AMBER if on else DIM)
	b.add_theme_color_override("font_hover_color", TEXT)
	b.pressed.connect(cb)
	return b


# ------------------------------------------------------------------ the test

func _run_test(dir: String) -> void:
	var w := M.N
	var nz := FastNoiseLite.new()
	nz.seed = 11
	nz.frequency = 4.0 / w
	nz.fractal_octaves = 5
	var raw := PackedByteArray()
	raw.resize(w * w * 2)
	for j in w:
		for i in w:
			var p := Vector2(i, j) / w - Vector2(0.45, 0.55)
			raw.encode_u16((j * w + i) * 2, int(clampf(smoothstep(0.62, 0.1, p.length()) * (0.3 + 1.3 * maxf(nz.get_noise_2d(i, j) + 0.15, 0.0)), 0.0, 1.0) * 65535.0))
	DirAccess.make_dir_recursive_absolute(dir)
	var f := FileAccess.open(dir + "/green_island.r16", FileAccess.WRITE)
	f.store_buffer(raw)
	f.close()
	await _shot(dir + "/page_1.png")
	open_picture(dir + "/green_island.r16")
	design["sea"] = true
	design["lo"] = -60.0
	design["hi"] = 760.0
	design["water"] = 0.0
	fill()
	_changed()
	while _due >= 0.0 or _busy:
		await get_tree().process_frame
	tool = "town"
	_place([-1500, 5200])
	tool = "village"
	_place([-6500, 1500])
	_place([4200, 7200])
	tool = "road"
	for q in [[-1400, 5300], [-3800, 3900], [-6500, 1500]]:
		_place(q)
	_end_line()
	for q in [[-1500, 5200], [1500, 6600], [4200, 7200]]:
		_place(q)
	_end_line()
	fill()
	await _shot(dir + "/page_2.png")
	make_map()
	while _baking:
		await get_tree().process_frame
	await _shot(dir + "/page_3.png")
	print("MAP IMPORT PAGE TEST: %s zone %s mod %s: %s" % ["PASS" if _made else "FAIL", zone, mod, _said])
	get_tree().quit()


func _shot(path: String) -> void:
	for i in 12:
		await get_tree().process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(path)
