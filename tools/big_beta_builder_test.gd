extends SceneTree
## The MISSION BUILDER's BIG BETA (a placed "big": BetaBig's prototypes), 0.7.12: put down and set through the builder's own rows,
## checked, mended, compiled, saved and loaded. What each does in a fight: its own tests (tools/big_tunneler_test.gd ...).
##   godot --headless --audio-driver Dummy --path . -s tools/big_beta_builder_test.gd -- --no-mods
const TMP := "user://big_beta_test.json"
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


func _run() -> void:
	root.get_node("Pilots")._slots_test = true
	root.size = Vector2i(1280, 720)
	var Ops = load("res://scripts/custom_missions/variant.gd")
	var Audit = load("res://scripts/custom_missions/op_audit.gd")
	var Place = load("res://scripts/custom_missions/placements.gd")
	var Big = load("res://scripts/beta_big.gd")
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
	ed.add_buttons["BIG BETA"].pressed.emit()
	ed._placed(Vector2(0, -2000))
	await process_frame
	var add: Dictionary = ed._place()["add"]
	var id := ""
	for k in add:
		if add[k]["kind"] == "big":
			id = k
	ok(id != "" and add[id].get("beta") == "tunneler", "a new BIG BETA: %s" % str(add.get(id)))
	ed.map.selected = id
	ed._picked(id)
	await process_frame
	var seen := []
	for i in Big.ids().size():
		await press(ed.sel_box, "TYPE")
		seen.append(add[id]["beta"])
	var want: Array = Big.ids().filter(func(k): return k != "reaver")
	ok(want.all(func(k): return k in seen) and not "reaver" in seen, "TYPE goes through %s" % str(want))
	await press(ed.sel_box, "FACING")
	await press(ed.sel_box, "FACING")
	ok(add[id].get("face") == 45, "FACING: %s" % add[id].get("face"))
	await press(ed.sel_box, "WAKES")
	ok(add[id].get("asleep") == true, "WAKES: when a pilot is near")
	ok(Ops.check(ed.doc) == "", "the game takes it: %s" % Ops.check(ed.doc))
	ok(Audit.audit(ed.doc)["problems"].is_empty(), "its check finds nothing wrong")
	var m: Dictionary = Ops.stock(ed.doc)
	Place.apply(m, ed.doc["changes"]["place"])
	ok(m.get("big_beta") is Array and Big.check(m["big_beta"]) == "" and m["big_beta"][0]["wake_r"] == 1200.0 and m["big_beta"][0]["yaw"] == -45.0, "in its mission: %s" % str(m.get("big_beta")))
	Ops.save_doc(ed.doc, TMP)
	ok(Ops.load_doc(TMP) == JSON.parse_string(JSON.stringify(ed.doc)), "saved and loaded the same")
	DirAccess.remove_absolute(TMP)
	# --- what's wrong with one, said and mended ---
	var d: Dictionary = ed.doc.duplicate(true)
	d["changes"]["place"]["add"][id]["beta"] = "tuneler"
	var au: Dictionary = Audit.audit(d)
	ok(Ops.check(d) != "" and str(au["problems"]).contains("tunneler"), "a misspelt one: %s" % str(au["problems"]))
	d = ed.doc.duplicate(true)
	d["changes"]["place"]["add"][id].erase("beta")
	ok(Ops.check(d).contains("needs \"beta\"") and not Audit.audit(d)["problems"].is_empty(), "none named: %s" % Ops.check(d))
	d = ed.doc.duplicate(true)
	for i in Big.MAX_PLACED:
		d["changes"]["place"]["add"]["more_%d" % i] = {"kind": "big", "beta": "spitter", "at": [100 * i, 0]}
	ok(Ops.check(d).contains("At most"), "one too many: %s" % Ops.check(d))
	# --- the examples: none has one, and none gets one ---
	for f in DirAccess.get_files_at("res://tools/mission_kit/op_examples"):
		var e: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tools/mission_kit/op_examples/" + f))
		var em: Dictionary = Ops.stock(e)
		load("res://scripts/custom_missions/op_director.gd").for_reserves(em, e["changes"].get("place", {}))
		Place.apply(em, e["changes"].get("place", {}))
		if Ops.check(e) != "" or em.has("big_beta"):
			ok(false, "%s: %s" % [f, Ops.check(e)])
	print("BIG BETA BUILDER TEST: %s" % ("PASS" if bad == 0 else "FAIL (%d)" % bad))
	quit(1 if bad > 0 else 0)
