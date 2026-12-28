extends Node
## The MISSION BUILDER's SCALE TO PLAYERS, MINIMUM PLAYERS and FLY AS, driven as a maker would: RULES, a unit, a wave set, TEST, undo,
## SAVE and open again. --ps-shots: pictures of it into --ps-dir (windowed).

const Ops := preload("res://scripts/custom_missions/variant.gd")
var dir := ""
var args := {}
var bad := 0
var shots := ""


func ok(cond: bool, what: String) -> void:
	bad += 0 if cond else 1
	print("PSCALE TEST %s  %s" % ["ok" if cond else "WRONG", what])


func _ready() -> void:
	shots = dir if args.has("--ps-shots") else ""
	get_tree().change_scene_to_file("res://menu.tscn")
	_run()


func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _page():
	for n in get_tree().root.find_children("*", "", true, false):
		if n.get_script() != null and n.get_script().resource_path.ends_with("operations_page.gd"):
			return n
	return null


func shot(n: String) -> void:
	await wait(0.5)
	if shots != "":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [shots, n])
		print("PSCALE SHOT %s.png" % n)


## A row of the panel: [its value, its ">"].
func row(box: Node, caption: String) -> Array:
	for l in box.find_children("*", "Label", true, false):
		if l.text == caption and l.get_parent() is HBoxContainer and l.is_visible_in_tree():
			return [l.get_parent().get_child(2), l.get_parent().get_child(3), l.get_parent()]
	return []


func next(box: Node, caption: String, times := 1) -> String:
	for _i in times:
		var r := row(box, caption)
		if r.is_empty():
			ok(false, "no row '%s'" % caption)
			return ""
		r[1].pressed.emit()
	var r := row(box, caption)
	return "" if r.is_empty() else String(r[0].text)


func show_row(box: Node, caption: String) -> void:
	await wait(0.3)
	var r := row(box, caption)
	var p: Node = r[2] if not r.is_empty() else null
	while p != null and not p is ScrollContainer:
		p = p.get_parent()
	if p != null:
		(p as ScrollContainer).ensure_control_visible(r[2])


func _run() -> void:
	await wait(4.0)
	var p = _page()
	p.open()
	await wait(1.0)
	var ed = p.desk
	p._accept(p._fresh("open_kitayama", "kitayama"), "")
	await wait(1.0)
	var add: Dictionary = ed._place()["add"]
	add.merge({"herd_1": {"kind": "herd", "at": [-1500, -2500], "count": 1000}, "fort_1": {"kind": "fort", "at": [500, -3500], "count": 1},
		"fort_2": {"kind": "fort", "at": [2000, -3500], "count": 1}, "tanks_1": {"kind": "ally", "type": "mbt", "at": [200, 200], "count": 4},
		"spawn_1": {"kind": "spawn", "at": [0, -5000], "pace": ""}})
	p.doc.changes["events"] = [{"id": "e1", "when": {"kills": 800}, "do": [["objective", "KILL THE FORT-CLASS"]], "show": "KILLS"}, {"id": "e2", "after": ["e1"], "when": {"t": 30}, "do": [["win"]]}]
	ed.changed()
	await wait(1.0)
	var clean: Dictionary = p.doc.duplicate(true)
	# RULES
	ed._tab("rules")
	await wait(0.5)
	var rules: Node = p.pages[p.RULES]
	ok(String(row(rules, "SCALE TO PLAYERS")[0].text) == "OFF" and p.doc == clean, "off to begin with, and looking changes nothing")
	ok(next(rules, "SCALE TO PLAYERS", 4) == "BUILT FOR 4" and p.doc.changes["scale_players"] == 4, "built for 4")
	ok(p.rules_hint.visible and p.rules_hint.text.contains("1 player x0.5"), "it says what that does: " + p.rules_hint.text)
	await show_row(rules, "MODE")
	await shot("builder_rules")
	# UNITS
	ed._tab("units")
	await wait(0.3)
	ed._show_unit("fort_2")
	await wait(0.3)
	ok(String(row(ed.sel_box, "MINIMUM PLAYERS")[0].text) == "ALWAYS THERE", "a unit is always there to begin with")
	ok(next(ed.sel_box, "MINIMUM PLAYERS", 3) == "4 OR MORE" and add_of(p, "fort_2").get("min_players") == 4, "4 or more")
	ok(String(ed.map.item("fort_2")["sub"]).contains("4+ PLAYERS"), "the map says so: " + ed.map.item("fort_2")["sub"])
	await shot("builder_unit")
	ed._undo()
	await wait(0.2)
	ok(add_of(p, "fort_2").get("min_players") == 3, "undo takes one step back")
	ed._redo()
	for k in ["spawn_1", "tanks_1", "herd_1"]:
		ed._show_unit(k)
		await wait(0.2)
		ok(row(ed.sel_box, "MINIMUM PLAYERS").is_empty() == (k == "spawn_1"), "%s %s the row" % [k, "hasn't" if k == "spawn_1" else "has"])
	ed.map.selected = ""
	ed._refresh()
	await shot("builder_units_list")
	# WAVES
	ed._tab("waves")
	ed.waves._new()
	await wait(0.3)
	ok(next(ed.sel_box, "MINIMUM PLAYERS", 1) == "2 OR MORE" and p.doc.changes["director"]["sets"]["waves_1"]["min_players"] == 2, "a wave set for 2 or more")
	await show_row(ed.sel_box, "MINIMUM PLAYERS")
	await shot("builder_waves")
	# TEST
	await wait(0.8)
	ed._tab("test")
	await wait(0.8)
	var t: Node = p.pages[p.RESULT]
	ok(String(row(t, "FLY AS")[0].text) == "1 PLAYER", "FLY AS starts at 1")
	await shot("builder_test_1")
	ok(next(t, "FLY AS", 3) == "4 PLAYERS" and p.test_as == 4, "FLY AS 4")
	await shot("builder_test_4")
	ok(next(t, "FLY AS", 5) == "1 PLAYER", "and round again")
	p.test_as = 4
	# HELP
	p._help()
	await wait(0.5)
	for l in p.pages[p.HELP].find_children("*", "Label", true, false):
		if l.text.contains("MINIMUM PLAYERS"):
			var q: Node = l
			while q != null and not q is ScrollContainer:
				q = q.get_parent()
			if q != null:
				q.ensure_control_visible(l)
				q.scroll_vertical = maxi(0, int(l.position.y) - 40)
	await shot("builder_help")
	# SAVE and open
	var d: Dictionary = p.doc.duplicate(true)
	d.title = "PLAYERS PAGE"
	var path := Ops.save_doc(d)
	p._load(path)
	await wait(1.0)
	ok(Ops.check(p.doc) == "" and int(p.doc.changes["scale_players"]) == 4 and int(add_of(p, "fort_2")["min_players"]) == 4, "saved and opened again")
	ed = p.desk
	ed._show_unit("fort_2")
	await wait(0.3)
	ok(String(row(ed.sel_box, "MINIMUM PLAYERS")[0].text) == "4 OR MORE", "the row reads the file's number")
	ed._tab("rules")
	await wait(0.4)
	ok(String(row(p.pages[p.RULES], "SCALE TO PLAYERS")[0].text) == "BUILT FOR 4", "and so does the rule")
	print("PSCALE PAGE: %s" % ("PASS" if bad == 0 else "FAIL (%d)" % bad))
	get_tree().quit(1 if bad else 0)


func add_of(p, id: String) -> Dictionary:
	return p.doc.changes["place"]["add"][id]
