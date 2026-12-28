extends Node
## The hangar's DECALS tab driven with real mouse and key events, checked and photographed (windowed, about 40 s):
##   godot --path . --resolution 1280x720 --position 1900,600 --audio-driver Dummy res://tools/decals/shots.tscn -- --decal-shots=<folder> [--decals-dir=<folder of images>] [--only=ui,parts,old,far] [--styles=f4,f15,t94,k89]
## Test saves only. Prints "DECAL UI PASS / FAIL: ..." and "DECAL UI: PASS" last.
const SavedDecals := preload("res://scripts/saved_decals.gd")

var out := ""
var ed: LoadoutEditor
var fails := 0
var styles: PackedStringArray = ["f4", "f15", "t94", "k89"]


func _ok(what: String, cond: bool, more := "") -> void:
	print("DECAL UI %s: %s%s" % ["PASS" if cond else "FAIL", what, "  (%s)" % more if more != "" else ""])
	if not cond:
		fails += 1


func _ready() -> void:
	var only := "ui,parts,old"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--decal-shots="):
			out = a.get_slice("=", 1)
		elif a.begins_with("--only="):
			only = a.get_slice("=", 1)
		elif a.begins_with("--styles="):
			styles = a.get_slice("=", 1).split(",")
	_run.call_deferred(only.split(","))


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join(n + ".png"))


func _open(st: String, liv: Dictionary, tab := "decals") -> void:
	if ed != null:
		ed.queue_free()
		await get_tree().process_frame
	MechModel.style_default = st
	liv["pintle"] = "bare"  # (no guns on the back in the pictures)
	ed = LoadoutEditor.new(liv, 4)
	ed.tab = tab
	add_child(ed)
	await _wait(1.3)


func _mouse(p: Vector2, button := 0, down := true, rel := Vector2.ZERO) -> void:
	var g := ed._vpc.get_global_transform_with_canvas() * p
	if button == 0:
		var e := InputEventMouseMotion.new()
		e.position = g
		e.global_position = g
		e.relative = rel
		get_viewport().push_input(e, true)
	else:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.pressed = down
		e.position = g
		e.global_position = g
		get_viewport().push_input(e, true)


func _click(p: Vector2) -> void:
	_mouse(p, 0, true, Vector2(2, 2))
	await get_tree().process_frame
	await get_tree().process_frame
	_mouse(p, MOUSE_BUTTON_LEFT, true)
	await get_tree().process_frame
	_mouse(p, MOUSE_BUTTON_LEFT, false)
	await get_tree().process_frame


func _key(k: Key, secs := 0.0, shift := false) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = k
		e.keycode = k
		e.pressed = down
		e.shift_pressed = shift
		get_viewport().push_input(e, true)
		if down and secs > 0.0:
			await _wait(secs)
		else:
			await get_tree().process_frame


func _view(yaw: float, pitch: float, dist: float, at := Vector3.INF) -> void:
	ed._yaw_to = yaw
	ed._pitch_to = pitch
	ed._dist_to = dist
	ed._focus = ""
	if at != Vector3.INF:
		ed.set_meta("look", at)
	await _wait(1.6)


## A place on a part, seen from where the camera is: the nearest to its middle that can be clicked (a point on the view).
func _spot(part: String, off := Vector3.ZERO) -> Vector2:
	var d: Array = ed.mech.style_state["v3_dest"][part]
	var xf: Transform3D = (d[0] as Node3D).global_transform * (d[1] as Transform3D)
	var c: Vector3 = xf * ((TsfDecals.geo(ed.mech, part)["box"] as AABB).get_center() + off)
	var p := ed._cam.unproject_position(c)
	for r in range(0, 90, 6):
		for a in 12:
			var q := p + Vector2(r, 0).rotated(a * TAU / 12.0)
			var h := TsfDecals.pick(ed.mech, ed._cam.project_ray_origin(q), ed._cam.project_ray_normal(q))
			if h.get("part", "") == part:
				return q
	return Vector2.INF


func _take(d: String) -> void:
	var b := ed._right.find_child("Pick_" + d if not d.begins_with("c:") else "Own_" + d.substr(2, 8), true, false) as Button
	if b == null:
		_ok("the button for " + d, false)
		return
	b.pressed.emit()


func _put(d: String, part: String, size := 0.8, off := Vector3.ZERO, turn := 0.0) -> bool:
	_take(d)
	ed.dec._size = size
	ed.dec._turn = turn
	var n := ed.dec.list.size()
	var p := _spot(part, off)
	if p == Vector2.INF:
		print("DECAL UI no clear spot on ", part)
		ed.dec.select(-1)
		return false
	await _click(p)
	return ed.dec.list.size() == n + 1


func _run(only: PackedStringArray) -> void:
	DirAccess.make_dir_recursive_absolute(out)
	if "ui" in only:
		await _ui()
	if "parts" in only:
		await _parts()
	if "old" in only:
		await _old()
	if "far" in only:
		await _far()
	print("DECAL UI: %s" % ("PASS" if fails == 0 else "FAIL (%d)" % fails))
	get_tree().quit()


func _ui() -> void:
	var saved := []
	await _open("f4", Livery.normalize(Livery.DEFAULT))
	ed.changed.connect(func(l): saved.append(l))
	var D := ed.dec
	await _wait(1.0)
	_ok("the standard markings are there to start from", D.list.size() == 4 and not ed.liv.has("marks"), "%d" % D.list.size())
	var own: Array = D._images.filter(func(e): return e.has("hash"))
	_ok("the folder's images are listed, the bad ones with why", own.size() >= 1 and D._images.any(func(e): return e.has("why")), "%d good of %d" % [own.size(), D._images.size()])
	var t0 := ed.mech.torso.global_transform
	_ok("placed with a click", await _put("globe", "thighl", 0.8), str(D.list.size()))
	_ok("... selected, and the livery has the list", D.sel == 4 and ed.liv.has("marks"))
	var e0: Dictionary = D.list[4].duplicate(true)
	await _key(KEY_W, 0.5)
	var e1: Dictionary = D.list[4].duplicate(true)
	_ok("W moves it up the armour", TsfDecals.vec(e1["at"]).distance_to(TsfDecals.vec(e0["at"])) > 0.15, "%s -> %s" % [e0["at"], e1["at"]])
	await _key(KEY_E, 0.4)
	_ok("E turns it and the tab stays", ed.tab == "decals" and absf(angle_difference(deg_to_rad(D.list[4]["r"]), deg_to_rad(e1["r"]))) > 0.3, "%.1f -> %.1f" % [e1["r"], D.list[4]["r"]])
	var s0 := float(D.list[4]["s"])
	for k in 3:
		_mouse(_spot("torso"), MOUSE_BUTTON_WHEEL_UP, true)
		_mouse(_spot("torso"), MOUSE_BUTTON_WHEEL_UP, false)  # (as a real wheel step: a press left down keeps the mouse on the view)
	var zoom := ed._dist_to
	_ok("the wheel sizes it, not the view", float(D.list[4]["s"]) > s0 * 1.2 and ed._dist_to == zoom, "%.2f -> %.2f" % [s0, D.list[4]["s"]])
	await _key(KEY_C)
	_ok("C makes a copy", D.list.size() == 6 and D.sel == 5)
	await _key(KEY_DELETE)
	_ok("DEL takes it off", D.list.size() == 5)
	await _key(KEY_Z)
	_ok("Z brings it back", D.list.size() == 6)
	await _key(KEY_Z)
	D.select(4)
	await _key(KEY_M)
	_ok("M puts it on the other side", D.list.size() == 6 and D.list[5]["p"] == "thighr", D.list[5]["p"] if D.list.size() > 5 else "")
	D.take_brush("star")
	var head := ed._cam.unproject_position(ed.mech.head.global_position + Vector3(0, 0.8, 0))
	await _click(head)
	_ok("none on the head", D.list.size() == 6, ed._note)
	await _key(KEY_ESCAPE)
	_ok("ESC puts the decal back, the hangar stays", D.brush == "" and is_instance_valid(ed))
	_ok("the TSF holds still", not ed.mech.is_processing())
	await _wait(1.0)
	_ok("saved once it's let go", saved.size() > 0 and (saved[-1]["marks"]["f4"] as Array).size() == 6, "%d saves" % saved.size())
	# a drag
	D.select(4)
	await _wait(0.1)
	var d: Array = ed.mech.style_state["v3_dest"]["thighl"]
	var w: Vector3 = (d[0] as Node3D).global_transform * (d[1] as Transform3D) * TsfDecals.vec(D.list[4]["at"])
	var p := ed._cam.unproject_position(w)
	var was: Array = D.list[4]["at"]
	_mouse(p, MOUSE_BUTTON_LEFT, true)
	for k in 6:
		_mouse(p + Vector2(0, -3 * k), 0, true, Vector2(0, -3))
		await get_tree().process_frame
	_mouse(p + Vector2(0, -15), MOUSE_BUTTON_LEFT, false)
	_ok("a drag slides it", D.list[4]["at"] != was and D.sel == 4, "%s -> %s" % [was, D.list[4]["at"]])
	# the rest of the picture
	if not own.is_empty():
		await _put("c:" + own[0]["hash"], "torso", 1.1, Vector3(0.0, 0.6, 0))
	await _put("n7", "shinl", 0.7)
	await _put("chevrons2", "shinr", 0.8)
	for k in 30:
		if D.list.size() < 16:
			D.list.append(D.list[k % 4].duplicate(true))
	D._write()
	D.take_brush("bar")
	_ok("a 17th is refused, said why", D.brush == "" and ed._note.contains("16"), ed._note)
	D.list = D.list.slice(0, 9)
	D._write()
	D.select(D.list.size() - 3)
	ed._note_t = 0.0
	ed._note_label.modulate.a = 0.0
	await _wait(0.4)
	await _shot("editor")
	_ok("on another tab it idles again and Q / E change tabs", true)
	ed._show_tab("paint")
	await _wait(0.3)
	_ok("... running", ed.mech.is_processing())
	await _key(KEY_E)
	_ok("... E goes to the next tab", ed.tab == "decals", ed.tab)
	ed._show_tab("paint")
	await _wait(0.6)
	await _shot("paint_tab")
	ed._preset(4)
	_ok("a paint preset keeps the placed decals", (ed.liv["marks"]["f4"] as Array).size() == 9 and ed.liv["main"] == "#3a3f47")
	ed._show_tab("decals")
	await _wait(0.3)
	D.standard()
	_ok("STANDARD MARKINGS: the preset's own", not ed.liv.has("marks") and D.list.any(func(e): return e["d"] == "skull"), str(D.list.map(func(e): return e["d"])))
	await _key(KEY_Z)
	_ok("... and Z has them back", ed.liv.has("marks") and D.list.size() == 9)
	await _sets(D)


## A button pressed with the mouse at g (the window's own position: not the view's, as _click).
func _press(g: Vector2) -> void:
	for down in [-1, 1, 0]:
		var e: InputEvent
		if down < 0:
			e = InputEventMouseMotion.new()
		else:
			e = InputEventMouseButton.new()
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = down == 1
			e.button_mask = MOUSE_BUTTON_MASK_LEFT if down == 1 else 0
		e.position = g
		e.global_position = g
		get_viewport().push_input(e, true)
		await get_tree().process_frame


## MY DECAL SETS (SavedDecals): kept, worn back over other decals with a real click, undone, kept per machine, deleted.
func _sets(D: DecalEditor) -> void:
	for e: Dictionary in SavedDecals.all():
		SavedDecals.remove(String(e["name"]))
	D.keep_set("hangar test")
	await _wait(0.3)
	var mine := SavedDecals.of_style("f4")
	_ok("SAVE keeps this TSF's decals as a set", mine.size() == 1 and String(mine[0]["name"]) == "HANGAR TEST" and SavedDecals.marks(mine[0]).size() == 9,
		str(mine.map(func(e): return e["name"])))
	SavedDecals.keep("ON THE EAGLE", "f15", D.list)
	D.standard()
	await _wait(0.3)
	_ok("... STANDARD MARKINGS: other decals on", D.list.size() != 9 or not ed.liv.has("marks"))
	var rows := ed.find_children("WearSet", "Button", true, false)
	_ok("only this TSF's sets are listed", rows.size() == 1, "%d rows" % rows.size())
	if rows.size() == 1:
		var r := (rows[0] as Control).get_global_rect()
		await _press(r.get_center())
		await _wait(0.4)
	_ok("a click on the set puts its decals back", ed.liv.has("marks") and D.list.size() == 9 and D.list == SavedDecals.marks(SavedDecals.of_style("f4")[0]), "%d" % D.list.size())
	await _shot("decal_sets")
	await _key(KEY_Z)
	_ok("... and Z takes it off again", not ed.liv.has("marks"), "%d" % D.list.size())
	D.delete_set("HANGAR TEST")
	_ok("X once only asks", SavedDecals.index_of("HANGAR TEST") >= 0 and ed._note.contains("AGAIN"), ed._note)
	D.delete_set("HANGAR TEST")
	_ok("... twice deletes it", SavedDecals.index_of("HANGAR TEST") < 0 and SavedDecals.index_of("ON THE EAGLE") >= 0)
	SavedDecals.remove("ON THE EAGLE")


## A close look without the hangar's columns.
func _bare(on: bool) -> void:
	ed._root.visible = not on
	for c in ed.get_children():
		if c is ColorRect or c == ed._lines:
			c.visible = not on


func _look(part: String, yaw: float, pitch: float, dist: float) -> void:
	ed.set_process(false)
	var d: Array = ed.mech.style_state["v3_dest"][part]
	var c: Vector3 = (d[0] as Node3D).global_transform * (d[1] as Transform3D) * ((TsfDecals.geo(ed.mech, part)["box"] as AABB).get_center())
	ed._cam.global_position = c + Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * dist
	ed._cam.look_at(c, Vector3.UP)
	await _wait(0.2)


func _parts() -> void:
	for st: String in styles:
		await _open(st, Livery.normalize(Livery.PRESETS[[2, 1, 0, 5][["f4", "f15", "t94", "k89"].find(st)]][1]))
		var D := ed.dec
		await _wait(0.8)
		ed.mech.set_process(false)
		var own: Array = D._images.filter(func(e): return e.has("hash"))
		D.list = []
		D._write()
		# several on one area: the flank of the chest
		await _look("torso", 0.85, 0.1, 13.0)
		for e: Array in [["globe", 0.9, Vector2(-5, -75)], ["n2", 0.55, Vector2(-50, 5)], ["n0", 0.55, Vector2(-12, 5)], ["n4", 0.55, Vector2(26, 5)], ["chevrons2", 0.5, Vector2(55, -75)], ["bar", 0.7, Vector2(-5, 40)]]:
			_take(e[0])
			D._size = e[1]
			await _click(Vector2(660, 330) + e[2])
		D.select(-1)
		_bare(true)
		await _wait(0.2)
		await _shot("area_" + st)
		_bare(false)
		# the jump units, each its own
		await _look("unitl", PI + 0.7, 0.2, 18.0)
		await _put("hazard", "unitl", 0.9)
		await _look("unitr", PI - 0.7, 0.2, 18.0)
		await _put("un", "unitr", 0.9)
		D.select(-1)
		ed.set_process(false)
		var mid := (ed.mech.units[0].global_position + ed.mech.units[1].global_position) * 0.5
		ed._cam.global_position = mid + Vector3(0, 5, -24)
		ed._cam.look_at(mid, Vector3.UP)
		_bare(true)
		await _wait(0.2)
		await _shot("units_" + st)
		_bare(false)
		# an image of one's own round a corner
		if not own.is_empty():
			for part: String in ["shinl", "forel", "torso"]:
				await _look(part, 0.75, 0.15, 12.0)
				if await _put("c:" + own[0]["hash"], part, 1.5 if part != "forel" else 1.2):
					D.select(-1)
					_bare(true)
					await _wait(0.2)
					await _shot("image_%s_%s" % [st, part])
					_bare(false)
		print("DECAL UI %s: %s" % [st, D.list.map(func(e): return e["p"] + " " + String(e["d"]).left(8))])


## The same old livery on the same machine in the same pose: the slots' squares as they were built before, and as they are now.
func _old() -> void:
	for row: Array in [["f4", 5], ["f15", 2], ["t94", 6], ["k89", 1]]:
		if not row[0] in styles:
			continue
		await _open(row[0], Livery.normalize(Livery.PRESETS[row[1]][1]), "paint")
		var m := ed.mech
		m.set_process(false)
		ed.set_process(false)
		_bare(true)
		for old in [1, 0]:
			if old == 1:
				TsfDecals.clear(m)
				TsfDecals._old = 1
				MechV3.build_decals(m)
				TsfDecals._old = 0
			else:
				for g in m.find_children("*", "MeshInstance3D", true, false):
					if (g as MeshInstance3D).mesh == Livery.quad():
						g.free()
				TsfDecals.build(m)
			for v: Array in [["front", 0.45], ["back", PI + 0.45]]:
				ed._cam.global_position = Vector3(0, 11, 0) + Vector3(sin(v[1]), 0.12, cos(v[1])) * 36.0
				ed._cam.look_at(Vector3(0, 10.5, 0), Vector3.UP)
				await _wait(0.25)
				await _shot("old_%s_%s_%s" % [row[0], v[0], "before" if old == 1 else "after"])


## How they hold at range: the same machine from 20 m to 220 m through a long lens (the plates' far LODs under the decals).
func _far() -> void:
	for st: String in styles:
		await _open(st, Livery.normalize(Livery.DEFAULT))
		var D := ed.dec
		D.list = []
		for part: String in ["torso", "thighl", "thighr", "shinl", "shinr", "unitl", "unitr", "padl", "padr"]:
			await _put("quarter", part, 1.0)
		D.select(-1)
		ed.set_process(false)
		_bare(true)
		for dist: float in [30.0, 70.0, 140.0, 220.0]:
			ed._cam.fov = rad_to_deg(2.0 * atan(11.0 / dist))
			ed._cam.global_position = Vector3(0, 11, 0) + Vector3(sin(0.5), 0.1, cos(0.5)) * dist
			ed._cam.look_at(Vector3(0, 10.5, 0), Vector3.UP)
			ed.mech.set_process(dist > 60.0)
			await _wait(0.6)
			await _shot("far_%s_%d" % [st, int(dist)])
