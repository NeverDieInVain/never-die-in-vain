extends SceneTree
## Placed TSFs' SKILL, LOADOUT, ARMOUR and ESSENTIAL (scripts/custom_missions/tsf_fit.gd): set through the builder's own rows, checked,
## compiled, saved and loaded. In a fight: tools/tsf_fit_test.tscn.
##   godot --headless --audio-driver Dummy --path . -s tools/tsf_fit_builder_test.gd -- --no-mods
const TMP := "user://tsf_fit_test.json"
var bad := 0


func _initialize() -> void:
	_run.call_deferred()


func ok(yes: bool, what: String) -> void:
	print("%s  %s" % ["PASS" if yes else "FAIL", what])
	if not yes:
		bad += 1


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
	var Fit = load("res://scripts/custom_missions/tsf_fit.gd")
	var Liv = load("res://scripts/livery.gd")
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
	for w in [["TSF FLIGHT", "flight"], ["ENEMY TSFs", "enemy_tsf"]]:
		ed.add_buttons[w[0]].pressed.emit()
		ed._placed(Vector2(0, -2000 if w[1] == "flight" else -3500))
		await process_frame
		var add: Dictionary = ed._place()["add"]
		var id := ""
		for k in add:
			if add[k]["kind"] == w[1]:
				id = k
		var it: Dictionary = add[id]
		ed.map.selected = id
		ed._picked(id)
		await process_frame
		ok(not it.has("loadout") and not it.has("armour") and not it.has("essential"), "%s: nothing in the file till it's asked for" % w[0])
		if w[1] == "flight":
			await press(ed.sel_box, "CALLSIGN")
			ok(it.get("callsign") == "TSURUGI", "CALLSIGN: %s" % it.get("callsign"))
			await press(ed.sel_box, "CALLSIGN", true)
			ok(not it.has("callsign"), "back to AUTOMATIC")
			await press(ed.sel_box, "CALLSIGN", true)
			ok(it.get("callsign") == load("res://scripts/op_flights.gd").names()[-1], "the last of %d: %s" % [load("res://scripts/op_flights.gd").names().size(), it.get("callsign")])
		await press(ed.sel_box, "SKILL")
		ok(it.get("class") in Place.TSF_CLASSES, "SKILL: %s" % it.get("class"))
		await press(ed.sel_box, "LOADOUT")
		ok(it.get("loadout") == Fit.names()[0], "LOADOUT: %s" % it.get("loadout"))
		await press(ed.sel_box, "LOADOUT", true)
		ok(not it.has("loadout"), "back to STANDARD")
		await press(ed.sel_box, "LOADOUT", true)
		ok(it.get("loadout") is Dictionary and not it["loadout"].has("main") and not it["loadout"].has("decals"), "YOUR OWN, no paint: %s" % str(it.get("loadout")))
		await press(ed.sel_box, "ARMOUR")
		await press(ed.sel_box, "ARMOUR")
		ok(it.get("armour") == 2.0, "ARMOUR: %s" % it.get("armour"))
		await press(ed.sel_box, "ESSENTIAL")
		ok(it.get("essential") == true, "ESSENTIAL")
		ok(Ops.check(ed.doc) == "", "the game takes it: %s" % Ops.check(ed.doc))
	ok(Audit.audit(ed.doc)["problems"].is_empty(), "its check finds nothing wrong: %s" % str(Audit.audit(ed.doc)["problems"]))
	var m: Dictionary = Ops.stock(ed.doc)
	Place.apply(m, ed.doc["changes"]["place"])
	for e in [m["op_flights"][0], m["story"]["tsf_fight"]["groups"][0]]:
		ok(e.get("essential") == true and e.get("armour") == 2.0 and e.get("loadout") is Dictionary, "in its mission: %s" % str(e).left(160))
	Ops.save_doc(ed.doc, TMP)
	var back: Dictionary = Ops.load_doc(TMP)
	ok(back == JSON.parse_string(JSON.stringify(ed.doc)) and Ops.check(back) == "", "saved and loaded the same: %s" % Ops.check(back))
	DirAccess.remove_absolute(TMP)
	# --- the fits themselves ---
	var std: Dictionary = Liv.normalize({})
	ok(Fit.fitted(std, {}) == std and Fit.fitted(std, {"loadout": "a_mods"}) == std, "no loadout, or one that isn't here: as it was")
	for k in Fit.names():
		ok(Liv.loadout_of(Fit.fitted(std, {"loadout": k})) != "", "%s: %s" % [k, Liv.fit_text(Fit.fitted(std, {"loadout": k}))])
	var both: Dictionary = Fit.fitted(std, {"loadout": {"hand_sword": "both", "pintle": "ac57"}})
	ok(Liv.hand_of(both, 0) == "sword" and Liv.hand_of(both, 1) == "sword" and both["pintle"] == "ac57" and both["main"] == std["main"], "a fit of the maker's: %s" % Liv.fit_text(both))
	# --- what's wrong with one ---
	for v in [["loadout", 5], ["loadout", {"main": "#fff"}], ["loadout", ""], ["armour", 0], ["armour", 50], ["armour", "2"], ["essential", 1]]:
		ok(Fit.check({v[0]: v[1]}) != "", "%s %s: %s" % [v[0], v[1], Fit.check({v[0]: v[1]})])
	var d: Dictionary = ed.doc.duplicate(true)
	for k in d["changes"]["place"]["add"]:
		d["changes"]["place"]["add"][k]["loadout"] = "a_mods"
		d["changes"]["place"]["add"][k].erase("essential")
	ok(Ops.check(d) == "" and str(Audit.audit(d)["warnings"]).contains("no loadout called"), "a loadout that isn't here: flown, with a warning")
	print("TSF FIT BUILDER TEST: %s" % ("PASS" if bad == 0 else "FAIL (%d)" % bad))
	quit(1 if bad > 0 else 0)
