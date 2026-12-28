extends SceneTree
## The MISSION BUILDER's COMES IN (a herd's or Laser-class group's "height") and MOVE A HERD (an event's "teleport"), 0.7.12: set
## through the builder's own rows, read by the game, saved and loaded. What they do in a fight: tools/beta_drop_test.gd.
##   godot --headless --audio-driver Dummy --path . -s tools/beta_drop_builder_test.gd -- --no-mods
const TMP := "user://beta_drop_test.json"
var bad := 0


func _initialize() -> void:
	_run.call_deferred()


func ok(yes: bool, what: String) -> void:
	print("%s  %s" % ["PASS" if yes else "FAIL", what])
	if not yes:
		bad += 1


## A row's ">" (or "<") pressed, in this panel.
func press(box, caption: String, back := false) -> void:
	for r in box.get_children():
		if r is HBoxContainer and r.get_child_count() == 4 and r.get_child(0) is Label and r.get_child(0).text == caption:
			r.get_child(1 if back else 3).pressed.emit()
			await process_frame
			return
	ok(false, "a row %s" % caption)


func words(box) -> String:
	var out := PackedStringArray()
	for n in box.find_children("*", "", true, false):
		if n is Label or n is Button:
			out.append(n.text)
	return " | ".join(out)


func _run() -> void:
	root.get_node("Pilots")._slots_test = true
	root.size = Vector2i(1280, 720)
	var Ops = load("res://scripts/custom_missions/variant.gd")
	var Audit = load("res://scripts/custom_missions/op_audit.gd")
	change_scene_to_file("res://menu.tscn")
	await scene_changed
	for i in 30:
		await process_frame
	var ops = null
	for c in current_scene.get_children():
		if c.get_script() != null and c.get_script().resource_path.ends_with("operations_page.gd"):
			ops = c
	ops.doc = Ops.new_doc("open_kitayama")
	ops.open()
	for i in 10:
		await process_frame
	var ed = ops.desk
	ed._page("units")
	for e in [["BETA HERD", Vector2(0, -2000)], ["LASER-CLASS", Vector2(600, -2000)]]:
		ed.add_buttons[e[0]].pressed.emit()
		ed._placed(e[1])
		await process_frame
	var add: Dictionary = ed._place()["add"]
	var herd := ""
	var las := ""
	for id in add:
		if add[id]["kind"] == "herd":
			herd = id
		elif add[id]["kind"] == "laser":
			las = id
	ok(herd != "" and las != "" and not add[herd].has("height"), "a new herd and Laser-class group, on the ground")
	for id in [las, herd]:
		ed.map.selected = id
		ed._picked(id)
		await process_frame
		for i in 3:
			await press(ed.sel_box, "COMES IN")
		ok(add[id].get("height") == 200, "%s COMES IN: %s" % [id, add[id].get("height")])
	ok(words(ed.sel_box).contains("FALLS FROM 200 m"), "the row says FALLS FROM 200 m")
	for i in 3:
		await press(ed.sel_box, "COMES IN", true)
	ok(not add[herd].has("height"), "back to ON THE GROUND: the key's gone")
	await press(ed.sel_box, "COMES IN", true)
	ok(add[herd].get("height") == 2000, "and round to 2000 m")
	ed._page("events")
	await process_frame
	var ev = ed.events
	ev.new_at(120)
	await process_frame
	ev._set_do("teleport", 0)
	await process_frame
	var c: Array = ev.list()[ev.editing]["do"][0]
	ok(c[0] == "teleport" and c[2] is Array and c.size() == 3, "MOVE A HERD: %s" % str(c))
	await press(ev.box, "HERD")
	c = ev.list()[ev.editing]["do"][0]
	ok(c[1] == "op_" + las, "HERD steps to the next: %s" % str(c))
	await press(ev.box, "COMES IN")
	c = ev.list()[ev.editing]["do"][0]
	ok(c.size() == 4 and c[3] == 50, "COMES IN: %s" % str(c))
	print("EVENT  ", words(ev.box))
	print("HERE   ", ed.strip._act(c)[0])
	ok(Ops.check(ed.doc) == "", "the game takes it: %s" % Ops.check(ed.doc))
	var au: Dictionary = Audit.audit(ed.doc)
	ok(au["problems"].is_empty(), "and its check finds nothing wrong: %s" % str(au["problems"]))
	var was = JSON.parse_string(JSON.stringify(ed.doc))
	Ops.save_doc(ed.doc, TMP)
	ok(Ops.load_doc(TMP) == was, "saved and loaded the same")
	DirAccess.remove_absolute(TMP)
	# --- every example without a height or a move: taken, and nothing of this in its mission ---
	var old: GDScript = null  # (--old=<an older placements.gd>: the missions it makes against today's)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--old="):
			old = GDScript.new()
			old.source_code = FileAccess.get_file_as_string(a.substr(6))
			old.reload()
	var OpDirector = load("res://scripts/custom_missions/op_director.gd")
	for f in DirAccess.get_files_at("res://tools/mission_kit/op_examples"):
		var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tools/mission_kit/op_examples/" + f))
		var text := JSON.stringify(d["changes"])
		var m: Dictionary = Ops.stock(d)
		OpDirector.for_reserves(m, d["changes"].get("place", {}))
		var before: Dictionary = m.duplicate(true)
		load("res://scripts/custom_missions/placements.gd").apply(m, d["changes"].get("place", {}))
		if old != null:
			old.apply(before, d["changes"].get("place", {}))
			print("SAME AS THE OLD RULES  %s: %s" % [f, var_to_str(m) == var_to_str(before)])
		m["story"]["events"] = d["changes"].get("events", [])
		var uses := text.contains("\"height\"") or text.contains("\"teleport\"")
		ok(Ops.check(d) == "" and load("res://scripts/beta_drop.gd").wanted(m) == uses, "%s: %s%s" % [f, "falls and moves" if uses else "as before", "" if Ops.check(d) == "" else ", refused: " + Ops.check(d)])
	print("BETA DROP BUILDER TEST: %s" % ("PASS" if bad == 0 else "FAIL (%d)" % bad))
	quit(1 if bad > 0 else 0)
