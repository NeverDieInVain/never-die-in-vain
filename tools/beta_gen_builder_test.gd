extends SceneTree
## The MISSION BUILDER's BETA GENERATOR (0.7.12): put down and set through the builder's own rows, switched by an event, taken by the
## game, saved and loaded; and what the check says of a wrong one. What it does in a fight: tools/beta_gen_test.gd.
##   godot --headless --audio-driver Dummy --path . -s tools/beta_gen_builder_test.gd -- --no-mods   (--shot=<png>, windowed: the page)
const TMP := "user://beta_gen_test.json"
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
	ed.add_buttons["BETA GENERATOR"].pressed.emit()
	ed._placed(Vector2(0, -2000))
	await process_frame
	var add: Dictionary = ed._place()["add"]
	var id := ""
	for k in add:
		if add[k]["kind"] == "generator":
			id = k
	ok(id != "" and Ops.check(ed.doc) == "", "put down, and the game takes it as it is: %s" % Ops.check(ed.doc))
	ed.map.selected = id
	ed._picked(id)
	await process_frame
	print("PANEL  ", words(ed.sel_box))
	await press(ed.sel_box, "KEEPS")
	ok(add[id]["count"] == 150, "KEEPS: %s" % add[id]["count"])
	await press(ed.sel_box, "RATE")
	ok(add[id]["rate"] == 90, "RATE: %s" % add[id]["rate"])
	await press(ed.sel_box, "GRAPPLERS")
	await press(ed.sel_box, "GRAPPLERS")
	ok(float(add[id].get("grappler", 0.0)) > 0.0, "GRAPPLER-CLASS: %s" % add[id].get("grappler"))
	await press(ed.sel_box, "RUNS OUT")
	ok(add[id].get("total") == 100, "RUNS OUT: %s" % add[id].get("total"))
	await press(ed.sel_box, "HOLE")
	ok(add[id].get("hole") == false, "HOLE: HIDDEN")
	await press(ed.sel_box, "STARTS")
	ok(add[id].get("off") == true, "STARTS: ON AN EVENT")
	print("PANEL  ", words(ed.sel_box))
	var au: Dictionary = Audit.audit(ed.doc)
	ok(str(au["warnings"]).contains("no event turns it on"), "the check says nothing turns it on")
	ed._page("events")
	await process_frame
	var ev = ed.events
	ev.new_at(120)
	await process_frame
	ev._set_do("waves", 0)
	await process_frame
	var c: Array = ev.list()[ev.editing]["do"][0]
	ok(c == ["waves", "op_" + id, "on"] or c == ["waves", "op_" + id, "off"], "SWITCH WAVES: %s" % str(c))
	c[2] = "on"
	print("EVENT  ", words(ev.box))
	print("HERE   ", ed.strip._act(c))
	au = Audit.audit(ed.doc)
	ok(Ops.check(ed.doc) == "" and au["problems"].is_empty() and not str(au["warnings"]).contains("no event turns it on"), "with the event it's all right: %s %s" % [Ops.check(ed.doc), au["problems"]])
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			ed._page("units")
			await process_frame
			ed.map.selected = id
			ed._picked(id)
			for i in 20:
				await process_frame
			root.get_texture().get_image().save_png(a.substr(7))
	var was = JSON.parse_string(JSON.stringify(ed.doc))
	Ops.save_doc(ed.doc, TMP)
	ok(Ops.load_doc(TMP) == was, "saved and loaded the same")
	DirAccess.remove_absolute(TMP)
	# --- wrong ones ---
	for w in [{"rate": 5}, {"count": 400}, {"total": 3}, {"grappler": 0.9}, {"hole": "no"}, {"off": 1}, {"mix": "heavy"}, {"at": null}, {"rate": null}]:
		var d: Dictionary = ed.doc.duplicate(true)
		var it: Dictionary = d["changes"]["place"]["add"][id]
		for k in w:
			if w[k] == null:
				it.erase(k)
			else:
				it[k] = w[k]
		var why: String = Ops.check(d)
		ok(why != "" and not Audit.audit(d)["problems"].is_empty(), "refused, %s: %s" % [w, why])
	var many: Dictionary = ed.doc.duplicate(true)
	for k in 8:
		many["changes"]["place"]["add"]["g%d" % k] = {"kind": "generator", "at": [k * 300, 0], "count": 20, "rate": 30}
	ok(Ops.check(many) != "", "nine: %s" % Ops.check(many))
	var lost: Dictionary = ed.doc.duplicate(true)
	lost["changes"]["events"].append({"id": "x", "when": {"reached": "deploy", "t": 5}, "do": [["release", "op_" + id]]})
	ok(Ops.check(lost) != "", "release of one: %s" % Ops.check(lost))
	print("BETA GENERATOR BUILDER TEST: %s" % ("PASS" if bad == 0 else "FAIL (%d)" % bad))
	quit(1 if bad > 0 else 0)
