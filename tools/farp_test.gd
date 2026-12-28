extends SceneTree
## The MISSION BUILDER's FARP and SUPPLY CONTAINER (0.7.12): put down through the builder's own ADD list and rows, saved, loaded and
## copied as text, and files with bad or missing values refused with a reason. Headless; windowed with --farp-shots=<dir>: pictures.
##   godot --headless --path . -s tools/farp_test.gd -- --no-mods [--farp-shots=<dir>]
const TMP := "user://farp_test.json"
var bad := 0
var shots := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--farp-shots="):
			shots = a.substr(13)
	_run.call_deferred()


func ok(yes: bool, what: String) -> void:
	print("%s  %s" % ["PASS" if yes else "FAIL", what])
	if not yes:
		bad += 1


func shot(nm: String) -> void:
	for i in 12:
		await process_frame
	if shots != "" and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(shots.path_join(nm + ".png"))


## The row's button that steps it on (">"), pressed.
func press(ed, caption: String) -> void:
	for r in ed.sel_box.get_children():
		if r is HBoxContainer and r.get_child_count() == 4 and r.get_child(0) is Label and r.get_child(0).text == caption:
			r.get_child(3).pressed.emit()
			return
	ok(false, "a row %s" % caption)


func _run() -> void:
	root.get_node("Pilots")._slots_test = true
	if DisplayServer.get_name() == "headless":
		root.size = Vector2i(1280, 720)
	var Ops = load("res://scripts/custom_missions/variant.gd")
	var Audit = load("res://scripts/custom_missions/op_audit.gd")
	var Place = load("res://scripts/custom_missions/placements.gd")
	change_scene_to_file("res://menu.tscn")
	await scene_changed
	for i in 30:
		await process_frame
	var menu = current_scene
	var ops = null
	for c in menu.get_children():
		if c.get_script() != null and c.get_script().resource_path.ends_with("operations_page.gd"):
			ops = c
	ops.doc = Ops.new_doc("open_kitayama")
	ops.open()
	for i in 10:
		await process_frame
	var ed = ops.desk
	ed._page("units")
	var add := func() -> Dictionary: return ed._place()["add"]
	for e in [["FARP", Vector2(-250, 3000)], ["SUPPLY CONTAINER", Vector2(-120, 3060)]]:
		ed.add_buttons[e[0]].pressed.emit()
		if e[0] == "FARP":
			await shot("builder_add_list")
		ed._placed(e[1])
		await process_frame
	ok(add.call().has("farp_1") and add.call().has("supply_container_1"), "both go down off the ADD list")
	ok(add.call()["farp_1"]["service"] == "full" and add.call()["supply_container_1"]["refill_s"] == 180, "new ones: SERVICE on, REFILLS 3 min")
	await shot("builder_supply_container")
	for i in 3:
		press(ed, "HOLDS")
		await process_frame
	ok(add.call()["supply_container_1"]["load"] == "rifles", "HOLDS goes round its three loads")
	for i in 6:
		press(ed, "REFILLS")
		await process_frame
	ok(not add.call()["supply_container_1"].has("refill_s"), "REFILLS: 5, 8, 10, 15, 30 min, then NEVER (the key gone)")
	await shot("builder_supply_never")
	press(ed, "REFILLS")
	await process_frame
	ok(add.call()["supply_container_1"]["refill_s"] == 30, "then 30 s")
	ed.map.selected = "farp_1"
	ed._picked("farp_1")
	await shot("builder_farp")
	press(ed, "SERVICE")
	await process_frame
	ok(add.call()["farp_1"]["service"] == "none", "SERVICE: NONE")
	press(ed, "SERVICE")
	await process_frame
	press(ed, "IF LOST")
	await process_frame
	ok(ed._if_lost("farp_1") >= 0, "a FARP's IF LOST: YOU LOSE")
	ok(Ops.check(ed.doc) == "", "the game takes it: %s" % Ops.check(ed.doc))
	var au: Dictionary = Audit.audit(ed.doc)
	ok(au["problems"].is_empty(), "and its check finds nothing wrong: %s" % str(au["problems"]))
	var was: Dictionary = JSON.parse_string(JSON.stringify(ed.doc))
	Ops.save_doc(ed.doc, TMP)
	ok(Ops.load_doc(TMP) == was, "saved and loaded the same")
	DirAccess.remove_absolute(TMP)
	ok(Ops.check(JSON.parse_string(JSON.stringify(ed.doc, "\t"))) == "", "COPY AS TEXT's words are taken back")
	# --- what the mission gets ---
	var m := {"id": "t"}
	Place.apply(m, {"add": {"a": {"kind": "farp", "at": [0, 0]}, "b": {"kind": "farp", "at": [0, 0], "service": "none"},
		"c": {"kind": "supply", "at": [5, 6]}, "d": {"kind": "fcp", "at": [0, 0]}}})
	ok(m["fcp"].size() == 3 and m["fcp"][0].get("service") == true and m["fcp"][1].get("service") == false and not m["fcp"][2].has("farp"), "FARPs and a command post in the mission")
	ok(m["supply_pods"][0]["load"] == "rifles" and not m["supply_pods"][0].has("refill_s"), "a container with its values left out: rifles, used once")
	# --- bad files ---
	var try := func(what: String, it: Dictionary, n := 1) -> void:
		var d: Dictionary = Ops.new_doc("open_kitayama")
		var a := {}
		for i in n:
			a["x%d" % i] = it
		d["changes"]["place"] = {"add": a}
		var e: String = Ops.check(d)
		var p: Dictionary = Audit.audit(d)
		ok(e != "" and not p["problems"].is_empty(), "refused, %s: %s" % [what, e])
	try.call("no place", {"kind": "supply"})
	try.call("a place that's words", {"kind": "farp", "at": "here"})
	try.call("a load it hasn't", {"kind": "supply", "at": [0, 3000], "load": "nukes"})
	try.call("a load that's a number", {"kind": "supply", "at": [0, 3000], "load": 3})
	try.call("a cooldown of 0", {"kind": "supply", "at": [0, 3000], "refill_s": 0})
	try.call("a cooldown of 5 s", {"kind": "supply", "at": [0, 3000], "refill_s": 5})
	try.call("a cooldown of 2 h", {"kind": "supply", "at": [0, 3000], "refill_s": 7200})
	try.call("a cooldown that's words", {"kind": "supply", "at": [0, 3000], "refill_s": "often"})
	try.call("a cooldown of null", {"kind": "supply", "at": [0, 3000], "refill_s": null})
	try.call("a service it hasn't", {"kind": "farp", "at": [0, 3000], "service": "valet"})
	try.call("a field of another kind's", {"kind": "farp", "at": [0, 3000], "refill_s": 60})
	try.call("5 FARPs", {"kind": "farp", "at": [0, 3000]}, 5)
	try.call("9 containers", {"kind": "supply", "at": [0, 3000]}, 9)
	# --- files made before ---
	for f in DirAccess.get_files_at("res://tools/mission_kit/op_examples"):
		if f.ends_with(".json"):
			var d: Dictionary = Ops.load_doc("res://tools/mission_kit/op_examples/" + f)
			var why: String = Ops.check(d)
			var placed: bool = JSON.stringify(d["changes"]).contains("\"kind\":\"supply\"")  # (an example may place its own)
			ok(why == "" and Ops.apply(Ops.stock(d), d["changes"]).has("supply_pods") == placed, "%s as before %s" % [f, why])
	print("FARP TEST: %s" % ("PASS" if bad == 0 else "%d FAILED" % bad))
	quit(1 if bad else 0)
